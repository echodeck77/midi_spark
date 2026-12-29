# CC PARTS — findings (step 1), from main `daf03714`, 2026-12-29

Ferry text: `Docs/ferry-cc-parts.md` (verbatim). Line numbers are main's at `daf03714`.

**Landed before the start:** OUT GRID (on main since `3e80925d`, rebased; `Docs/ferry-out-grid.md`), GATE ABS | REL (`feature/gate-modes`, an ancestor of main; `Docs/ferry-gate-relative.md`) and DRUM RATCH LANES (`afccae95`). All three are on main, so the branch is built on main alone.
The three ferries this one amends (`claude/ferry-cc-slots.md`, `claude/ferry-cc-page-v2.md`, `claude/ferry-stack-when.md`) are not in the repository; only their section numbers survive in code comments and `Docs/ferry-stack-when-findings.md`.

## (a) A CC slot as built
- `EmitterCC`, `Fourfold/Engine/Models.swift:3337`: `on` (false), `ccNumber` (74; 0…119), `valueMode` (`EmitterCCValueMode`: HITS, RIFF, PING-PONG, CLIMB; :3317), `high` (127), `low` (0), `hold` (25), `ramp` (50), `to` (REST | NEXT), `curve` (LIN | EXP, default EXP), `passes` (1; 1…16), `driverLane` (Int?, 1…4, nil = AUTO).
- An output has FOUR slots: `EmitterCCSet`, Models.swift:3400, a flat array of 16 (output × 4 + slot), default numbers 74 · 71 · 1 · 11.
- Decoding (`EmitterCC.init(from:)`, Models.swift:3371): keyed by `CodingKeys` (:3370), so a key it doesn't know is never looked at. A known key with an unreadable value keeps its default. `valueMode` with a string it doesn't know decodes as HITS (:3323–3326; "RAMP" is CLIMB). `EmitterCCSet` loads only a flat array of exactly 16 (:3407–3411), else all defaults.
- The released version (branch `release/1.1.0-18`) has the same decoder: a slot holding `part` or `walkValue` opens there with both keys ignored, and a slot saved here as VEL or GATE (stored `valueMode` HITS) plays as HITS, STACK-as-value (stored RIFF) as RIFF, all on the lane's own hits. It writes neither key back, so a session opened and saved there loses them. Proved in step 3 (test 2).

## (b) Where a slot takes its hits, its gap and its rank
- ONE site: `Router.swift:5255–5273`, inside the lane's hit block (`if isHit || secondActive || laneHeld || fillLandStep`, :4844), guarded by `isEuclideousRow, emitterCCAny, isHit` (:5260). Every ON slot whose driver (`euclideousCCDriver`, Derivations.swift:12643) is this lane calls `ccOnHit` (:819).
- Hit time: `sampleOf(musical: mTickBeat …)` (:5263): the step's own beat, swing in, OFFSET / TILT in. FEEL and NUDGE are NOT in it (they are added to the note in `strikeChord`, :3635).
- Time to the next hit: `nextHitGapBeats` (:4634) = `euclideousNextChainHitGapBeats`, the lane's next pattern hit.
- Rank: `ranks[playedStep]` (:5261), the riff grid's written rank at the column the lane's riff walk reads on this hit; the next hit's is `euclideousRiffColumn(ordinal: advOrd + 1 …)` (:5264). The riff's span is `emitterCCRiffSpan` (:5262; Snapshot.swift:221).
- Riff rests: RIFF sends no new value and plans nothing (`value` returns nil, Snapshot.swift:200; :823). HITS, PING and CLIMB send on a rest.
- SWAP / LAYER: nothing. The slot fires on the lane's hit whether the kit took it or not (the site reads `isHit` only). A kit note on a step that is NOT a lane hit (a MISSES pick, a DELAY landing on a rest) fires no slot.
- FILL: the hit test is the fill's (`rawIsHit`, :4540: ALL makes every step a hit, FLIP the rests), so a slot follows the fill's hits; the gap is still the lane's plain next hit. A DRUM lane's LAND step on a rest fires none.
- ALT: nothing (ALT is decided at :4959 and changes notes only).
- CHANCE, OFF (velocity or gate row 1 at OFF), PLAY RIFF / PLAY STACK, routing, a painted output cell: nothing; the slot fires.
- NUDGE and FEEL: the note moves, the slot's CC does not.
- A lane mute (the hidden per-lane cells) and a solo: nothing; the slot fires (`lanesSeqMuted` is read after the site).
- What DOES stop a slot today: a lane switched off (its tick never runs); lane velocity 0 (`guard velocity > 0`, :4852); a mask repeat hold (:4859) and mask PAUSE (:5048), both inert in production; LISTEN's delay grace (:4553); a fully muted OUTPUT (`ccOutputFullyMuted`, :851: LOW once, then nothing until the next hit after unmute).
- A gap stack fires no slot (comment :7210–7211).

## (c) PING, CLIMB and PASSES
- `EmitterCCCfg.value`, Snapshot.swift:195. Both read `advOrd`, the riff walk's ordinal: the lane's hits since its MELODY origin (steps under ADV STEP or inside a HITS fill region).
- PING: LOW on an even ordinal, HIGH on an odd one (:201).
- CLIMB: place `advOrd mod (passHits × passes)` in that span, LOW first, HIGH last (:202–206). `passHits` = `cycleHits`, the lane's hits in one pass of its pattern (Router.swift:4440).
- PASSES: 1…16 (`EmitterCC.maxPasses`, Models.swift:3350).

## (d) A slot's CC and a note due at the same moment
- Same sample only when the lane has no FEEL and no NUDGE (DRUM lanes have both): the CC is at the step, the note at step + FEEL + NUDGE.
- Order: the Router writes straight to the host in call order (`LiveMIDIEmitter.emit`, Kernel.swift:35; nothing sorts). The slot's CC is sent at :5271, before the lane's own strikes later in the same block, on its output's cable first and then on ALL (`ccSend`, :794). So it is ahead of ITS OWN lane's notes of that step.
- It is NOT ahead of notes of a lane processed earlier (lane 1 before lane 3) that start on the same sample on the same output, on the output or on ALL; and a positive NUDGE or FEEL puts the note after the CC by that much, a negative one before it.
- So slots do not already do what §4 asks. Per 4.3 only a slot that stores a part or a walkValue takes the new order; whether the others should is a DECISION for Paul.

## (e) The parts' functions
| | due to play | time to its next | velocity walk | gate walk |
|---|---|---|---|---|
| RIFF | the lane's hit (`isHit`); `EuclideousDueRule.Part.riff` | `euclideousPartGap` (Derivations.swift:16350) | `Router.euclideousMelWalkScaled` (:688) | `Router.euclideousGateLevel` (:542) |
| STACK | `euclideousNotesStepChosen` and `euclideousNotesPassIsUsed` (hit: Router.swift:5775; gap step: :7207–7218); its count `euclideousNotesKeptOrdinal` | `euclideousPartGap`, `.stack` | the same, `notes: true` | the same, `second: true` |
| DRUM | `euclideousDrumPartsDue(…).drum` (Derivations.swift:16738) | `euclideousPartGap`, `.drum` | `Router.euclideousDrumWalkVels` (:717) | `euclideousGateLevel` |
| KIT | `euclideousDrumPartsDue(…).kit`; the engine's own strike decides it inline (Router.swift:4555–4578) | `euclideousPartGap`, `.kit` | `euclideousDrumWalkVels` | `euclideousGateLevel`, `second: true` |
- Column and level, now and ahead: `euclideousVelWalkOrdinal` (Derivations.swift:15007) then `euclideousVelWalkColumn` (:15015), the level = the session grid at that column (`p.euclideousVelocityGrid`, `p.euclideousGateGrid`); FLIP is applied in `euclideousDrumVelocity` (:15055) and in the gate length. The displays read the same pair through `EuclideousDrumWalk.column`.
- GATE ABS | REL wrote `euclideousPartGap`, `EuclideousDueScan`, `EuclideousDueRule`, `euclideousDisplayPartGap`. DRUM RATCH LANES wrote `euclideousDrumPartsDue`, `EuclideousDrumDueLane`, `LaneRatchetCounter`.
- **Differs from the ferry (2.3):** a HIT walk does not count its part's own notes. Every part's HIT walk counts the LANE's hits: `velWalkHitOrd` = the lane's hits since the MELODY (KIT) origin, `velWalkHitOrdRhythm` since the RHYTHM origin for the DRUM row (Router.swift:4932–4938). So a KIT's HIT walk moves on every lane hit, not on every kit note. VEL and GATE read the walk as built (3.1: "the grid column that walk gives this hit").
- **Differs (2.2):** `euclideousDrumPartsDue` says the KIT is due on every lane hit while there is no second drum (for the ratchets). The ferry says a kit with SWAP | LAYER off has no hits, so the slot asks it with that case taken out.
- A MELODIC velocity walk at MIN 127 and MAX 127 is "inactive" in the engine (`EuclideousMelVelSnap.set`, Snapshot.swift:265) and pays for no hit count; its fields are baked all the same, so a slot can read its level.

## (f) A slot on RIFF in a DRUM session today
It fires on the DRUM lane's hits and sends the rank of the session's stored MELODIC riff grid (`p.euclideousLiveGrid`, Router.swift:5228–5237) at the column the lane's riff walk fields give (`riffDir`, `riffLength`, `riffRotate`, `riffStride`, EVERY: the lane's stored riff walk, which DRUM mode never shows), over that grid's own span. A column with no note sends nothing. Pinned in step 2.

## (g) The rows, the page, the trace and the picker
- Frames are pure: rows `euclideousCCRowRect` / `euclideousCCRowLayout` / `euclideousCCCellSplit` (`Engine/CCRows.swift`), the page `euclideousCCPageLayout(box:)` (Derivations.swift:12687): header 30 · gap 8 · trace 70 (52 when four grid rows don't fit) · gap 8 · VALUE 26 · gap 6 · a two-column grid, rows 26, 6 apart, columns 12 apart, 12 side padding. The measured frames at every layout are in the step 5 table.
- Header (`CCPanelViews.swift:400`): back 26 · power 34 · stepper (20 + "CC" + 34 + 20, padding 4) · spacer · "ON" · emitter tile (22 + 12) · "FROM" · driver tile (lane chip 24 × 20, 5, chevron 8; padding 6), spacing 6, height 30.
- VALUE: four equal segments, 3 apart, 26 tall (`valueRow`, :305).
- Picker (`pickerBody`, :348): four full-width lane rows INSIDE the trace's frame only (`euclideousCCPickerRows`), not the page. It opens from FROM (:468) and from the trace (:301); back closes it (:420).
- **The trace's bar (6.4):** it is not the bar that is playing. `ccLaneHits` (`EuclideousPage.swift:14723`) lays the lane's lap, with the riff columns of the pass now playing, end to end from beat 0 across one bar. It is the same picture whether stopped or playing, and for a lane whose lap isn't a bar it shows no real bar at all. Per 6.4 this is NOT changed for today's slots: only a slot that stores a part or a walkValue draws the playing bar. A question for Paul.
- The lane strips' faint CC curve (`EuclideousPage.swift:3654`) reads slot a of the lane's first output through the same trace.

## (h) Where a slot's fields are stored or copied
- Session: `PluginState.euclideousEmitterCCs` (Models.swift:5052), encoded by `EmitterCC.encode` (:3388).
- User presets and the host's `fullState`: the same `PluginState`. Factory presets: two set slots in code (`EuclideousPresetsExtended.swift:582`, :593).
- Scenes: `FourfoldSceneFields.ccs` (`FourfoldScenes.swift:104`, :125, :139; compared at :236).
- Undo: `EuclideousUndoSnapshot.emitterCCs` (`FourfoldScenes.swift:343`; restored `FourfoldRootView.swift:1224`, :1252).
- Snapshot: `EmitterCCCfg` / `EmitterCCSnap` (Snapshot.swift:170, :229), built at `SnapshotBuilder.swift:165`.
- Host parameters: slot a's ON, HIGH and LOW per output (`FourfoldParam.swift:101–108`). None is added.
- Random mode (`EuclideousRandom.swift`) never touches a CC slot, `driverLane` included: so it leaves both new fields alone.
- Compare: there is no A/B compare of a session in this code.
- The Controller shows no CC page (it mirrors the lanes' tabs and grids); the page model `FourfoldModel.emitterCCs` (`FourfoldRootView.swift:2137`) is whole-set, so both fields ride along.
- All of these copy the whole `EmitterCC` value, so two Optional fields on it reach every one; only `encode`, `init(from:)`, `normalized`, `EmitterCCCfg.init` name fields one by one.

## (i) A note preview while stopped
The page writes one packed word on the Kernel (`setEuclideousKitAudition`, Kernel.swift:77; `FourfoldAudioUnit.swift:346`, which also wakes the app's idle engine through `onKitPreview`); the render thread reads it each window and `Router.euclideousPlayKitAudition` (Router.swift:2715, called at :3182) strikes it on the lane's outputs, free-running, so it sounds while stopped. §5 uses the same hand-off: one word (slot and value), read each window.

## Plan
- Model: `part` and `walkValue` on `EmitterCC`, Optional, written only when set.
- A slot that stores neither runs today's code, unchanged, at today's site.
- A slot that stores either is a NEW-ORDER slot: its hit is taken where its part is due in the lane's own tick (the built due functions on the engine's own state), at the note's time (FEEL and NUDGE in, a deferred note's CC deferred with it), and its CC is put ahead of the notes of that sample on its output by a fixed-size stage the window's events pass through only while such a slot is on.
- The trace and the picker read the same pure functions on the walk mirror.

## After the build (2026-12-29)
- Main moved to `572498db` during the work (the two cures of 29 December). The branch has it merged in; the pins taken on `daf03714` play the same on `572498db` (run before any engine edit of this ferry), and the golden documents at 64, 256 and 1024 frames were taken from `572498db`.
- (d) held as found, with one addition seen on the wire: when a hit's value was moved ahead of an earlier lane's note, the last message of its shape (a sample before the hit) stayed behind it. The stage therefore moves a hit's group (the end of the shape, then the value) together.
- Test 19's "identical at 64, 256 and 1024" cannot be held to the sample: the built engine places a hit within one sample of its beat, the buffer's own start deciding which, and an early NUDGE at the buffer's start. The slots' values are held equal between sizes, read between their messages.
- The page as built does not fit the three narrowest Compact windows (see the pending list).
