# PLAN — RESETS IN DRUM MODE (draft for Paul, 2026-12-11)

Status: **REVISION 2 (Paul 2026-12-11): D2 = (b) ratified. D1 → (b), independent. D3 is replaced by §2.0: DRUM and MELODIC resets are stored separately.** **BUILT 2026-12-11 (Paul: "Yes please")** — see the status log entry "RESETS IN DRUM MODE".

**As built, differences from this plan:** §2.0 is stored as ACTIVE set + `restartStash` (the other mode's set) swapped by one mode writer, rather than a second set of fields read through the resolver — same behaviour, every existing reader unchanged. The schedule table is `rPicks` (MISSES/PASSES only; HITS has a closed form). A pre-existing MISSES-ordinal bug after a rhythm restart was fixed on the way (§A).
Main at planning time: `69125da0`.

## 0. TL;DR
In a DRUM session, **RESET RHYTHM** restarts nearly everything: the pattern, the KIT drum's picks and its ORDER/roles
position, FILL and ALT. **RESET MELODY** restarts almost nothing you can hear: only velocity/gate walks counted per HIT.
Its ruler also draws a melodic riff that drum mode hides.

The plan:
1. **MELODY becomes KIT** on drum lanes. It restarts the kit phrase (for example "hat hat hat, open hat"). RHYTHM still
   restarts it too.
2. **The tab speaks drum.** It shows RESET LANE · RHYTHM · KIT, and the lower ruler draws kit passes.
3. **The meaningless RIFF unit is hidden.**
4. **Optionally, the drum velocity/gate STEP/BAR walks follow the lane's own resets** (D2).

Melodic lanes don't change, and no golden document has a DRUM lane, so golden output should stay identical.

## 1. What each reset moves on a DRUM lane today (code read on 69125da0)

| Driven by | Restarts with | Where |
|---|---|---|
| Pattern (which steps hit) | RHYTHM | `Derivations.swift` `euclideousLaneChainPhase` → `originTickO` |
| KIT drum picks (HITS / MISSES / PASSES counts) | RHYTHM | `Router.swift` ≈4140 `euclideousSwapSourcePicked` |
| KIT drum ORDER / roles position `s`, and SHIFT / DRIFT | RHYTHM | `Router.swift:4150` `euclideousDrumStackStep(originTick: ph.originTickO)`; display twin `Derivations.swift:8308` (mute-roll ghost kit) |
| FILL bars, ALT cycles | RHYTHM | `Router.swift` FILL origin, ALT `cy` |
| VELOCITY / GATE walks set to advance per HIT | MELODY | `Router.swift:4335` `velWalkHitOrd` = `advOrd`, hits since the melody origin |
| VELOCITY / GATE walks set to advance per STEP / BAR (DRUM and KIT rows) | **only the page's ALL reset** (or song start) | `Router.swift:435, 474, 500–508` `euclideousAllRestartAtOrBeforeNoAlloc` |
| Main DRUM note | nothing (fixed) | — |

On DRUM lanes, how the MELODY and RHYTHM units are counted:
- **MELODY PASS** counts the source lane's **pattern** passes (`lapBeats = cycleLen × sub`), not riff laps. That stays
  meaningful on a drum lane.
- **MELODY HIT** counts the lane's own hits. Also meaningful.
- **RHYTHM RIFF** counts riff completions. A DRUM session has no melodic lane (the header switch sets every lane), so
  this counts a riff nobody can see or edit. **Meaningless.**
- **The tile's lower ruler and its "N OF M"** are drawn from `riffWalkConfig` (riff cycles). On a drum lane that's the
  hidden riff. **Misleading.**
- **The tab itself:** `resetsTabContent` (`EuclideousPage.swift:4870`) has no drum check. Its labels are LANE · RHYTHM ·
  MELODY (`resetsPartLabel`, :5044).

**Proposal E is already done.** VELOCITY TAB V2 (25c1ac36) made the HIT ordinal count hits since the melody origin,
regardless of the riff's advance-on-step setting. The hidden-riff leak is gone, so E is dropped.

## 2. Proposals

### 2.0 Revision 2 (Paul 2026-12-11): separate DRUM and MELODIC resets
Paul: "Shouldn't all the resets be completely independent between drum and melody?" Yes. This follows the precedent of
KIT CARD AND RANK ROLES §2, where DRUM lanes got their own `drumRole`/`drumRepeat` instead of sharing the melodic roles.
- **New stored fields.** Each lane gets its own DRUM restart fields beside the melodic ones (additive-Optional). They are
  `drumRestartRhythm{Links,Unit,Source,On}`, `drumRestartKit{Links,Unit,Source,On}` and `drumRestartKitWithRhythm`.
- **One resolver.** `euclideousRestartSettings(line:lane:)` reads the DRUM fields when `laneModeResolved == .drum`, and
  the melodic fields otherwise.
  - Everything downstream (the closed forms, `RestartSchedule`, the editor) is unchanged, because it already reads the
    resolved settings.
  - Switching session mode never carries one mode's resets into the other.
- **Drum units only.**
  - RHYTHM offers BAR · PASS; there's no RIFF, so the old D3 question can't arise.
  - KIT offers PASS · BAR · HIT.
- **ALL stays one document-level reset** shared by both modes, as it is today.
- **Undo, lock, snapshot and presets:**
  - the snapshot literal, decode and the EffectiveParams fixture get the new fields;
  - `LaneLockFields` holds the DRUM chains alongside the melodic ones;
  - the RESETS editor's `restartEdit` writes the mode's own fields.
- **Existing sessions.** A lane already in DRUM mode with nil DRUM fields gets **one copy** of its current chains into
  the DRUM fields at load, so it keeps its sound.
  - A RIFF unit has no drum meaning, so it's copied as BAR with the same counts. That is the one sound change.
  - From then on the two sets are independent.
  - Fresh documents start with both sets empty.

### A. MELODY → KIT: the kit phrase restarts with the lane's second chain (engine)
- **Rule (A1).** On a DRUM lane the second drum's ORDER/roles position `s` counts from the **later** of the RHYTHM
  origin and the MELODY origin: `kitOrigin = max(ph.originTickO, ph.originTickM)`. So:
  - RESET RHYTHM still restarts the kit phrase, as it does today;
  - RESET KIT restarts it alone, without moving the pattern.
- **Byte-identical where unused.** A lane with no MELODY chain has `originTickM = 0` (`euclideousLaneChainPhase`), so
  `max` = today's origin. Every existing drum session without a MELODY reset sounds the same.
- **What stays on RHYTHM:** which source steps are picked (HITS/MISSES/PASSES counting, FIRST/MID/LAST, INNER/OUTER), and
  the `srcTick >= originTickO` guard (§2.8).
- **Why the arithmetic is safe.** `euclideousDrumStackStep`'s period arithmetic relies on there being no rhythm restart
  inside [origin, srcTick). That still holds: `kitOrigin ≥ originTickO`. No new state, no allocation (invariants 2–3).
- **Sites to change, all reading ONE new pure helper `euclideousDrumKitOriginTick(ph)`:**
  - `Router.swift:4150`;
  - the mute-roll ghost kit, `Derivations.swift:8308`;
  - any lane-strip or KIT-card display that predicts the second drum. These must match the engine; that's the recurring
    "widget re-derives the step" bug class.

**D1 → (b), ratified in revision 2.** KIT owns the kit phrase; RHYTHM doesn't restart it. This matches melodic lanes,
where the riff walk keeps going across rhythm restarts. The existing WITH RHYTHM switch (on the KIT chain) is the opt-in
to weld them together.

That replaces A1's `max` rule. `s` = picked sources since the KIT origin, counted across rhythm segments. The schedule
keeps a cumulative picked-source count at each rhythm restart, the way it keeps cumulative hits for the riff
(`hitsBefore`). That's built on the main thread, with no render-thread state.

Sound change: a DRUM lane with a RHYTHM reset and **no** KIT reset used to restart its kit phrase at every rhythm
restart. Now the phrase runs on. The §2.0 copy can't preserve this unless WITH RHYTHM is set on those lanes at load.
**Recommended: no such migration**, because DRUM mode is a week old and pre-release. Flagged for Paul.

~~Original D1 text, kept for the record:~~
- **Recommended (a): yes, the later of the two.** It's simple, closed-form and free.
- **(b): no, KIT alone owns it.** The phrase would carry across pattern restarts. That needs picked-source counts across
  rhythm segments, i.e. a new per-lane table in `RestartSchedule` (main-thread sim). It's about a day more, plus a
  schedule fuzz test.

### B. Units that mean something on drum lanes (UI and resolver)
- **RHYTHM RIFF:** hidden from the unit picker in DRUM mode.
- **A lane that already stores RIFF** keeps playing exactly as stored. Its chip shows dimmed with a "RIFF (hidden riff)"
  VoiceOver hint until the user changes it.
- **KIT keeps PASS · BAR · HIT.** On a drum lane these mean pattern passes, bars, and the lane's hits.
- **A "KIT PASS" unit (one run of the kit phrase) is not proposed.** The kit phrase is periodic in its own passes, so
  restarting it every N kit passes changes nothing apart from SHIFT/DRIFT. Say if you want it anyway, for the
  SHIFT/DRIFT reset.

**~~DECIDE D3~~ — superseded by §2.0** (drum resets never offer RIFF). Original text: The RIFF unit counts the hidden melodic riff.
- **Recommended (a):** keep it as stored, dimmed.
- **(b):** convert it to PASS at load. That changes sound for those documents.

### C. The RESETS tab speaks drum (UI only)
- **Buttons and section labels:** RESET LANE · RESET RHYTHM · **RESET KIT**. VoiceOver says "kit reset".
- **Tile, lower row:** draws **kit passes** instead of riff cycles. One block per run through the lit ranks with their
  roles. The worked example from KIT CARD AND RANK ROLES §1.6 is 6 notes long. The block widths come from the ticks where
  `s` wraps.
- **Tile, "N OF M":** N is the kit note in the current pass, M the pass length.
- **The pure functions:**
  - `euclideousResetsKitBlocks(…)` in a pure Engine file, sharing `euclideousDrumKitOriginTick` and
    `euclideousDrumStackStep` with the engine.
  - The painter only paints.

### D. Walks and the lane's resets
Today STEP/BAR velocity/gate walks restart only at ALL, on both melodic and drum lanes. HIT walks follow MELODY, which
becomes KIT after A.

**D2 = (b), ratified by Paul 2026-12-11.**
- **(b): on DRUM lanes only, each STEP/BAR walk row follows its own chain.**
  - The DRUM row's walk follows RHYTHM.
  - The KIT row's walk follows KIT.
  - ALL still restarts both.
  - Effect: a drummer's accent pattern stays locked to the phrase it decorates.
  - Melodic lanes don't change, so golden output stays identical.
  - Anchor: `max(allAnchor, laneOriginBeat)` at `Router.swift:500–508`. The VELOCITY/GATE tab playheads read the same
    helper.
- **(a) Leave it:** only ALL restarts STEP/BAR walks.
- **(c) The same as (b) on melodic lanes too.** The riff's walk would follow MELODY and the stack's RHYTHM. This changes
  melodic sound and re-baselines golden.

## 3. Slices (each lands with `Scripts/land-on-main.sh`)

| # | Content | Proof | Estimate |
|---|---|---|---|
| 1 | Findings check on the then-current main (one page, appended here) | — | 20 min |
| 2a | **§2.0 storage**: DRUM restart fields, resolver switch by lane mode, load-time copy, lock/snapshot/undo | `EffectiveParamsTests`, `SnapshotBuilderTests`, new `DrumResetsStorageTests` (mode switch keeps each set; copy-once; RIFF→BAR), `UndoAuditTests`; golden identical | 2 h |
| 2b | **A (D1 b) + D2 (b)**: engine. Schedule's cumulative picked-source table, `s` from the KIT origin across rhythm restarts; drum STEP/BAR walks anchored on their row's chain; Router, ghost-kit and display sites | `DrumResetsTests`: RESET KIT restarts `s` not the pattern; RHYTHM restarts the pattern not `s`; WITH RHYTHM welds them; Router-vs-display agreement over seeds; `RestartScheduleTests` fuzz. Golden + keep identical; Release `--alloc` 0; **full suite once (≈5.5 h, background)** | 1 day + suite |
| 3 | **B + C**: RESETS tab in DRUM mode (labels, RIFF hidden or dimmed, kit-pass ruler, N OF M) | `ResetsDrumModeTests` on the pure block/label functions; iOS build; `RestartEditorUITests`; `FourfoldStackBudgetTests` | 2 h |
| 4 | VoiceOver strings and device-debt lines; status log | Pure string tests | 30 min |

Total ≈ 1.5–2 days of work plus one full-suite run.

## 4. Where this might not match what you expect
- **The KIT chain's PASS unit counts pattern passes, not kit passes.** The new lower ruler draws kit passes, so a KIT
  chain "PASS 2" won't line up with two blocks on that ruler. If that reads wrong, the ruler could draw pattern passes
  for the KIT row instead.
- **Saved drum sessions that already use a MELODY reset change sound with A.** Their kit phrase starts restarting at it.
  Sessions without one are unchanged.
- **The RIFF unit:** stored RIFF chains keep counting the hidden riff (D3 (a)). Audible but invisible.
- **Device-owed:** I can't hear the restarts. The by-ear check is hat ×3 + open hat with RESET KIT every 2 bars and a
  7-step pattern. The phrase should restart on the bar while the pattern keeps rolling.
