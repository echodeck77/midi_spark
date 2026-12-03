# MIX DRUMS ferry — findings (§0.1 map + §10 report)

Ratified Paul 2026-12-03. On a DRUM lane MIX's riff row becomes the DRUM row and the stack row the
SECOND DRUM row, both live: S · pitch tile · stack · VEL · GATE · NUDGE · A–D; no pool, no fork, no
OCT. NUDGE is a new ±20 ms per-part timing offset. MELODIC bands unchanged. Source is the starting
point; where the spec disagrees with source, source wins and the difference is reported here.

## (a) + (g) — the MIX panel as built
Pure layout `Fourfold/Engine/MixPanelV2.swift`; views `Fourfold/UI/MixPanelV2Views.swift`;
mount/feed/funnels `Fourfold/UI/EuclideousPage.swift`. The lane-CARD drum strip painters
(`LaneStripBandPainter.swift`, `LaneStripPainter.swift`) are a SEPARATE system, not shared.

- `euclideousMixV2Layout(size:)` `MixPanelV2.swift:86`; metrics enum 10–38. Top formulas 88–95:
  `bandW = W − 92`, `bandH = (H − 18)/4`, `innerW = bandW − 12`, `innerH = bandH − 12`,
  `blockW = innerW − 70`, `rowH = (innerH − 42)/2`, `tileH = rowH − 6`,
  `v = (blockW − 6 − 344)/2`, `chipH = (innerH − 50)/8`.
- Values @ refs: landscape 753.33×610 → innerW 649.33, rowH 47, tileH 41, v 114.665;
  portrait 782×611.33 → innerW 678, rowH 47.166, tileH 41.166, v 129.
- Band = pool (8 never-lit chips, x0 y36 w56) + fork (two cubics pool→plates) + two plates
  RIFF #1E2025 / NOTES #131418 radius 8 (`MixPanelV2Views.swift:218-220`).
- Part row order (`MixPanelV2.swift:97-122`), band-inner x: S 22 (target 26×rowH) · sp4 · toggle 48 ·
  sp6 · stack 30 · sp6 · VEL v · sp4 · GATE v · sp4 · OCT 110 (five boxes `EuclideousOctaveBoxes`) ·
  sp6 · A–D 104 (4×26, disc 22). `rowFixed=344`. **TRANS already removed** (comment `:21`).
  A–D right edge = plate inner right (innerW−3) on every band.
- Floors `:161-164`: `.slider` v<72, `.row` rowH<44, `.band` bandH<140 — reported, none fire at refs.
- Drum mode read ONLY in views, one place `MixPanelV2Views.swift:222-224` — on a drum lane the whole
  NOTES row is dimmed 42 % + inert. No DRUM/SECOND-DRUM labels today. OCT also dims on a fixed lane
  (`:178/:204`); GATE stays live.
- MIX strip: `euclideousMixV2CellLook(isHit:isCurrent:)` `:197-205`; canvas `MixPanelV2Views.swift:276-317`.
  Carries NO drum/swap data — feed `EuclideousMixStripFeed` `MixPanelViews.swift:16-26` has no
  swapped/layer/role fields. Drum hit looks live only on the lane-CARD painters.
- VEL/GATE field: `EuclideousMixV2FieldLook` `:440-446`, geom `:455-460`, view
  `EuclideousMixV2FieldTile` `MixPanelV2Views.swift:498-583` (relative `DragGesture(min 4)`, axis-locked,
  double-tap reset, `EuclideousPadUndoBurst`→`onEditStep`).
- S button `EuclideousMixV2SoloButton` `MixPanelV2Views.swift:399-429`. Toggle→play funnel
  `EuclideousMixV2Toggle` `:433-494` → `cardBackToggle` `EuclideousPage.swift:3591-3627` (drum-aware).

## (b) stored fields MIX edits (`Models.swift`)
RIFF VEL `velocityAbsolute:Int?` `:309` (resolved `:310`, nil⇒100); NOTES VEL `notesVelocity:Int?` `:665`
(resolved `:1406`). RIFF GATE `gate:Double?` `:288` (`:1322`, nil⇒0.9); NOTES GATE `notesGate:Double?` `:664`
(`:1401`, nil⇒gate). OCT `octave:Int?` `:289`. Masks `riffOutMask:UInt8?` `:347` / `notesOutMask:UInt8?` `:348`
(resolvers `:350/:352`, default = lane one-hot). Flags `riffOn` `:384` / `notesOn` `:583`.
`PluginState.partSoloMask` `:2951` → `SnapParams.partSoloMask` `Snapshot.swift:407`.
Router reads: `partOut` built `Router.swift:2645`; VEL/GATE/OCT `:6638-6639`; flags `:6686/:6693`.

## (c) DRUM VEL/GATE/emitters TODAY — DRUM PRODUCE block `Router.swift:5074-5095`
MAIN `:5090` `if riffOn, isHit, !mainReplaced { addPitch(drumNote, vel: drumBase, gate: gate, rank: rk) }`;
SECOND `:5091` `if let sn = secondNote, notesOn, sn >= 0 { …addPitch(sn, vel: drumBase, gate: gate, rank: rk) }`.
Both use `drumBase = velocityAbsolute` (RIFF VEL `:5083`), `gate` (RIFF GATE), RIFF bus (`addPitch`
default `notesLayer:false` → `addRiffBus` `:4559/:4566`) — so BOTH drums ride `riffOutMask` and ignore
`notesVelocity`/`notesGate`/`notesOutMask`. Riff+stack gathers `!kitLane`-skipped (`:4721/:4780/:4957/:5046`).
Role velocity applied LAST at emit (`emitOneOutput` `:2134-2136` via `euclideousKit.vel`, baked
`SnapshotBuilder.swift:546`). 0 % rule: `euclideousKitScaledVelocity` nil when kitVel≤0 → note not sent
(`Derivations.swift:14114`, `Router.swift:2136`). DRUM COUNT 2.7's rest-gate = `secondDrumSourceGap`
(`:3965/4024/5211`) feeding the gate-length math, not a different scalar. `addPitch` has a `notesLayer:` param.

## (d) partAudible / solo muting (Derivations.swift)
`euclideousPartSoloSilences` `:11283`, `euclideousLaneSilencedBySolo` `:11289`, `euclideousLaneMayStrike` `:11234`,
`euclideousPartAudible` `:11293`, `euclideousSoloSilencedPartBits` `:11297`. Router: `lanesSeqMuted` `:4106`;
`dropSoloSilencedPitches` `:5375` tests `pitchBus[j]` vs `soloPartBits` `:4550` (called `:5400`, post-HOCKET `:5515`);
`cutPartVoices` `:359`. **Both drums on the riff bus today ⇒ the NOTES solo bit silences nothing on a drum
lane; moving the 2nd drum to the notes bus (§1.2) makes §1.4 fall out for free.**

## (e) scheduling / lookahead / transport / note-off
ONE converter `sampleOf(musical:…)` `Router.swift:2018-2022` with a `max(0,…)` hard clamp to `windowStart`
— a strike can never land before the current window start; no negative offset exists. **FEEL is the exact
precedent for NUDGE:** `strikeChord` `:3125-3174` does `onMusical = tau + euclideousStrikeFeelBeats` (`:3129`),
`offT = sampleOf(onMusical + gateBeats)` (`:3140`) — a signed per-hit on+off beat shift, gate preserved;
window-end overflow deferred to the echo ring (`:3147-3155`, drained before the ticks `:2924`); `pushEchoTail`
bakes feel into the tail onset (`:1481`). Drums strike PER-PITCH (`strikeChord(…rank: pitchRank[j])` `:5282`),
`secondDrumPitchIdx` marks the 2nd-drum slot ⇒ per-pitch nudge is feasible. Flam grace `0.020·(tempo/60)`
`:5202`, forward-only. Transport stop/panic/scene → `allNotesOff`+`clearEchoTails` (`:2753/2779/2788/2819`).
RESETS restart guards the 2nd-drum lookup (`srcTick >= originTickO` `:4020`). Note-offs refcounted per
`(cable,chan,note)` (`:378`, inc `:1717`, dec `:1904-1910`); on/off shift together ⇒ a nudged off stays
balanced; same-pitch dedup is at the STEP level, unaffected by nudge.

**Lookahead limit (reporting §2.3):** the engine has NO negative lookahead — the earliest a strike can land
is the current render window start (the `max(0,…)` clamp). A −20 ms NUDGE only reaches back to the window
start; a step within ~one buffer of the window start clamps there. Never moved later to compensate.

## (f) note feed on drum lanes
`NoteRollRecord` `NoteRollRing.swift:14-32`: `part` (2·lane + notes?1:0), `flags` bit6 `secondDrumFlag 0x40`
(`isSecondDrum` `:30`), `rank` 1…8. TODAY both drums on the riff bus ⇒ feed `part == 2·lane` for both; they
differ ONLY by `secondDrumFlag`. After §1.2 routing (2nd drum → notes bus) the feed `part` separates them
(main 2·lane, second 2·lane+1) — the MIX stack row's per-part reader tells them apart with no feed change.
`rank = clamp(4 + INTENSITY)` (`euclideousDrumPlayedRank` `Derivations.swift:13683`), not affected by
VARIATION/accent-spread/neighbour (VARIATION not wired — a known engine limit, matched here).

## Persistence + the memberwise-literal trap
Codable `EuclidLine.init(from:)` `Models.swift:1418` (all `decodeIfPresent`). The memberwise-literal rebuild
`SnapshotBuilder.swift:387-528` ends at `euclidFromOffset:` and **deliberately omits kit/drum fields** (engine
reads `out.kitSnap`). So drum-only values (`riffNudge`/`stackNudge`) ride `EuclideousKitSnap` (`Snapshot.swift:334`)
filled in the DRUM case `SnapshotBuilder.swift:540-576`, NOT the memberwise literal. `LaneLockFields`
(`EuclideousLock.swift:99/197/219`) excludes all drum/VEL/GATE/OUT fields → the nudge fields match that
precedent (omit from lane-lock). Lane copy/paste carries the whole `EuclidLine`.

## §10 REPORT — spec vs source differences (source wins)
1. **§3.4 reference innerW/V are wrong.** Spec: landscape innerW 665.33 → V 166.67, portrait 694 → V 181.
   Source: emitter column is 92 (`EuclideousMixV2Metrics.emitterColumnW`), so `innerW = (W−92)−12` =
   **649.33 / 678**, and `V = (innerW − 6 − 326)/2` = **158.665 / 173**. The spec assumed a 76 pt emitter
   column. The ferry's FORMULA (fixed 326, floor V 120) is kept; only the resulting numbers follow source.
   No floor fires at either reference.
2. **TRANS already removed** from the MIX v2 row (Paul's direct edit) — confirmed absent; spec notes it.
3. **MIX strip has no drum data today** — the §5.1 drum hit looks (swap hollow, layer white border, rest
   dashed, DELAY-moved dashed 45 %, current-step 2nd-drum flash #F2F4F7) exist only on the lane-CARD
   painters; §5.1 requires extending `EuclideousMixStripFeed` + `euclideousMixV2CellLook`.
4. **§4.3 "second-drum notes only"** is satisfied by the §1.2 routing (feed `part` separates main/second);
   no `secondDrumFlag`-based filter is needed in the panel.
