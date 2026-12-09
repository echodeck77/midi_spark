# GATE TAB — findings (§0.1, step 1)

Ferry text: `Docs/ferry-gate-tab.md`. Branch `feature/drum-riff` at `1cb84f94` (= main). Paul's answers in chat 2026-12-09 are recorded under "Paul's answers".

**Paul's answers (chat, 2026-12-09):**
1. **POLY lengths, ON REST = TIE, RING and RUN/STRUM keep their built lengths.** Wherever their built formula uses the old gate share × a segment, it becomes `min(gate length, segment)`. RING has no gate share and stays exactly as built. These notes are exempt from the "next note ends the last" rule. Plain hits follow §2.3–2.5.
2. **ALT's GATE stays.** An ALT hit with GATE on keeps its built length, `altGate × gap to the next hit`, floored at MIN NOTE. Everything else that sets length follows §5.2.

## Findings (step 1 → `Docs/gate-tab-findings.md`, committed with the ferry text)
Paths: M = Engine/Models.swift, D = Engine/Derivations.swift, R = Engine/Router.swift, EP = UI/EuclideousPage.swift, RV = Shared/FourfoldRootView.swift.

**(a) What has landed: all three ferries are built.**
- **Velocity fields:**
  - DRUM: `drumVel*`, `kitVel*`, `kitRiff*`, `drumRiffEvery` (M:993–1019).
  - MELODIC: `riffVel*`, `stackVel*` (M:1022–1037).
  - Resolvers: D:15168–15175.
  - Pushing: `euclideousDrumVelSetLevel` / `SetAccent` (D:15092–15096).
  - Walk edits: `euclideousDrumWalkApply` / `euclideousMelodicWalkApply` (D:15483 / 15495).
  - New-lane defaults: `storeDefaultDrumVelWalk` / `ensureKitWalk` (M:1101 / 1119).
- **Velocity function and walk maths:**
  - Velocity: `euclideousDrumVelocity` (D:15075), currently `/7`, r 1–8.
  - Walks: `euclideousVelWalkOrdinal` / `Column` / `StepBeats` / `HitOrdinal` (D:15027–15062).
- **Engine readers:** `euclideousDrumWalkVels` (R:459) and `euclideousMelWalkScaled` (R:431).
- **Snapshots:** `EuclideousKitSnap` / `EuclideousMelVelSnap` (S:357 / 337).
- **Live words:** `drumLiveVel` (R:447), then `Kernel.drumLiveVelPacked`, then `DrumLiveVelModel`.
- **VELOCITY tab:** `drumVelTabContent` (EP:6997), laid out by `euclideousVelTabV2Layout` (D:15392). Frames come from `VelocityTabV2Tests` over `cardAreas()`.
- **Panel:**
  - Tabs: `EuclideousRiffPanelTab` (StackGrid.swift:229). DRUM shows `[.velocity, .stack]`, MELODIC shows `[.riff, .velocity, .stack]`.
  - View: `velocityGridView` (EP:11877) uses an 8-row grid with a 48-wide level-number column and no 64 box.
  - Footer: `velocityFooter` (EP:11961). Layout: `euclideousRiffPanelLayout` (D:5411).
  - Landscape box 380.67×319: columns at x = 60 + 39.58c, cellW 35.58, gridTop 34.
- **Not built:**
  - Lane lock doesn't cover velocity fields (an open DECIDE).
  - The DRUM-lane riff arrow ignores STEP/HIT, but that path can't be reached.

**(b) velocityGrid**
- Storage: `PluginState.velocityGrid: [UInt8]?` (M:4724), default `[8,3,5,3,7,3,5,3]` (D:15140), with resolve / set / stored / snap helpers at D:15142–15160.
- It travels with the whole document, so presets carry it; factory presets leave it nil.
- Readers:
  - Engine: SB:157, then R:4348/4349/5234/6060/6071/6388/6496.
  - AU: :279. Root view: RV:57/202–210/891/957/1030/1057/1269/1392.
  - Undo: `FourfoldUndoProbe` :43/47.
  - Page: EP:877, 3201, 7248, 11880–11929, 12191.
  - Tests: VelocityGrid*, VelocityTabV2Engine, DrumVelocityTab, AnswerRouter, UndoAudit.

**(c) Note length today**
- **The off is decided once, at strike time:** `offT = sampleOf(onMusical + gateBeats)` (R:3248).
  - Voices: 256 fixed slots (R:47–96), each carrying its part `bus` (0–7) and `euclideousLane`.
  - Refcount per (cable, channel, note) at R:392. `drainDue` (R:1991) sends due offs.
- **Shared rule:** `euclideousPitchGateBeats` (D:5959) gives `max(5 ms, gate × gap to the next hit)`, ×1/m inside a FILL and ×2 on LAND (R:4215, 2609, 2644).
- **Inputs:** `gate` (M:288, default 0.9) and `notesGate` (M:673), clamped to 0.99 at load.
- **MIX GATE:** `MixPanel.swift:173`, shown on tiles at `MixPanelV2Views.swift:214` (MELODIC) and :340 (DRUM).
- **Per part:**
  - MELODIC riff: R:5021 (same-note guard at 4596).
  - POLY: `PolyRiff.swift:236/259`.
  - Stack: R:5132/5139; RING at 4759; GAP at 6505; RUN/STRUM at 5994–6008.
  - DRUM MAIN / SWAP / LAYER / FILL / LAND / POOL HOLD: R:5255–5293.
  - DRUM REPEAT: `div × 0.9` (R:4054).
  - ALT: `altRiffGate` / `altNotesGate` (R:4324–4337, 6484).
  - TIE: R:4788–4805 and 5183–5210.
  - Legato (gate ≥ 1.0): `reconcileEuclidLegato` (R:3308), unreachable now that gates are capped.
  - Mask REPEAT / RATCHET: R:4271, 5942.
- **RATCH (per output):** `emitterRatchetStrikes` (R:5849–5901). Built strike length is `max(5 ms, spacing × part gate)`; with BEND it's `slot × gate`; a tied last strike is longer.
- **Edges:**
  - Stop/start: `allNotesOff` (R:2853).
  - Solo: `cutLaneVoices` / `cutPartVoices` (R:361–382).
  - Output mute: the off is clamped at strike time (R:2234).
  - Lane mute: finite notes ring out; legato holds are closed (R:6652–6692).
  - **Lane-mode change: no flush at all** (UI writes at EP:9402/9590/10817).
  - Kernel leak net: Kernel.swift:620–645.
- **Meter:** the Kernel reads the host time signature, `beatsPerBar = num × 4 / den` with a default of 4 (Kernel.swift:359–367). It doesn't know where the host's downbeat falls: bars count from beat 0.

**(d) Per-step overrides**
- **The FX tab's per-step GATE / VEL rows (§11.9) are already dead.**
  - `euclideousFXResolved` is always empty (M:4604) and the Router never reads it (R:4773).
  - `FXPanelPainter` is wired up (EP:12820) but in no visible tab list (D:6515).
  - Step 6 removes the wiring and the painter mount.
- **The bottom-right VEL tab is not a per-step override.** It is a per-output Euclid accent (`EmitterVelocity`), shown in DEBUG builds only, and its engine is live. It stays (§5.1 only removes the tab if it were a per-step override).
- No other per-step VEL or GATE exists.

**(e) The tab strip**
- Tabs have equal widths: `(control − 6 − 3(n−1)) / n`.
- Font: 10 heavy mono, tracking 1.2, scale 0.9. VELOCITY needs 62.4 pt.
- Every rendered layout scales to the reference size. The tightest is the landscape reference in DEBUG: 74.59 pt per tab at 9 tabs, **66.83 at 10** (release 73.63). So **ten tabs fit and §0.3 doesn't stop the build.**
- Catches:
  - `VelocityGridMelodicTests.testStripFitsNineTabs` lays out at the raw 1024×768 size (55.77 < 56.16). It moves to a reference-size basis.
  - The DEBUG-only Compact layout already truncates at 8–9 tabs. That is reported, not fixed.

**(f) Settings sheet**
- `EuclideousSettingsSheet.swift`, CLOCK tab. MIN NOTE goes right after SAME-NOTE GAP (:397–407), using the `block` row and a generalised copy of `portsStepper` (:356).
- Release sheet height is measured from PORTS only (:98–102). I'll add CLOCK to that measurement so the new row doesn't scroll unnoticed.
- Settings are kept across preset loads by the keep-lists in `applyFactoryDocument` / `applyPresetDocument` (FourfoldAudioUnit.swift:593–616, 666–684).

## Decisions and differences to report (spec ↔ code)
1. **Stored grid levels.** `velocityGrid` keeps its key, but a stored level of 3 can't tell whether it came from the old 1–8 scale or the new 1–4. So the new grid is stored under a new key, `velocityLevels`, which is 1–4 and written from now on. The old `velocityGrid` key still decodes and becomes ceil(v/2), used only when `velocityLevels` is absent (§1.2). `gateGrid` is 1–4 from the start.
2. **Panel frames.** "In the riff grid's frames as built" conflicts with "64-wide box, columns 6 apart". The source wins: columns sit on the riff grid's own x positions (60 + 39.58c, gap 4) so switching tabs doesn't shift them. The label box fills the existing 48-wide label column. I'll report every frame.
3. **Lane-mode change.** It currently ends no notes, but test 11 requires it to. I'll add a `cutLaneVoices` where the Router already notices a mode change (R:6749–6756), which also covers NEXT holds.
4. **Lane mute.** Finite notes ring out as built. NEXT holds are closed where legato holds are closed today (R:6652–6692), so they can't hang.
5. **SAME-NOTE GAP** (a rig setting for hosts that drop a same-sample off/on) stays, applied after the gate length. I'll report it as a length path I kept.
   - **Correction (adversarial review, 2026-12-09):** as first built it did NOT apply to plain gate-walk notes (only under ALT GATE). Fixed: a plain note whose length reaches the next hit ends the guard's gap early when the next note repeats the key — the RIFF by its one-hit lookahead, the STACK and a DRUM lane's main part always (Paul 2026-12-09).
6. **DRUM REPEAT stream and the inert MASK repeat / ratchet** use the same rule as RATCH: `min(gate length, time to the next strike)`, floored at MIN NOTE.
7. **MIN NOTE** is undoable (§1.6) and kept across preset loads like the other settings-page values.
8. **Gate-walk defaults.** A new lane copies the velocity walk at creation: new session, factory preset build, and `euclideousSetSessionMode` / CONVERT TO DRUM, alongside `ensureKitWalk`. A nil field resolves to the plain defaults (FWD, S16, 8, 0, 1, off), never by reading the velocity walk, so there's no link. Old sessions aren't migrated (§0.2).
   - **Correction (adversarial review, 2026-12-09):** the copy was never written. Every gate walk resolves to the plain defaults (FWD, S16, 8, 0, 1, off); test 1 passes only because both walks are unset. Open follow-up in `Docs/pending-tasks.md`.
9. **Every pinned sound fingerprint changes.** That covers golden, golden-keep, golden-events, HocketGolden, InputsGolden, RouterTests' preset fingerprints and the PortsStress fingerprints, because lengths and velocities change everywhere.
   - I re-pin them once after step 3, with the step 2 velocity change included.
   - Before re-pinning, I check that note-on counts are unchanged in every document and that PortsStress's no-stuck-note, ALL = union and channel checks pass.

