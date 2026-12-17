# SCENES capture tab — findings and decisions (2026-12-17, read on main `24afe065`)

Spec: `ferry-scenes-capture.md`. § numbers are its own.

## Paul's decisions
1. A scene also holds the PICK keys and input source plan, the per-lane drum pad settings and the default kit.
2. Random mode: only SCENES dims and takes no input. MUTE, RATCH, VEL and CC stay live there, as today (the ferry thought they dimmed).
3. A lane whose step doesn't divide the bar keeps its step grid on a RESTART: its step 1 is its first step at or after the line.

## Findings
- (a) Dev flags: `#if DEBUG` constants in `Engine/LaneViewStrip.swift`, passed as default parameters so tests check both builds.
- (b) Panel: 380.67 × 319 landscape, 387 × 319.67 portrait (reference in the ferry: 390 × 332). Tab row 20 tall, panel padding 8.
- (c) LOCK's grid arithmetic (`euclideousLockLineIn`, `euclideousLockNextLine`) is pure and is called as it stands.
- (d) Stored fields: the table is code — `fourfoldSceneDocumentFields` in `Engine/FourfoldScenes.swift` (in a scene) and `FourfoldScenesTests.notSceneFields` (not), with `fourfoldSceneLineFieldsKeptLive` for the two lane fields left out. A test fails if a stored field is in neither.
- (e) Lanes count from host beat 0, moved by their own chains or the ALL chain. Readers: `EuclideousLaneRestartChains` over the simulated schedule (`RestartSchedule.swift`). The velocity / gate / drum walks also anchor on the ALL chain directly.
- (f) Undo steps are whole-page snapshots. A step "changed only scene fields" when it equals its neighbour with the scene fields taken out.
- (g) The panel dims in lock mode only (`euclideousRandomPanelDim`, despite its name).

## Where the build differs from the ferry
- **Test 11, drum pads:** pad settings are scene fields (decision 1), so a finger moving a pad puck delays a revert. A held ribbon does not.
- **Test 6:** "first step on the line" is "first step at or after the line" (decision 3).
- **2.4 margin:** a BAR tap within about 60 ms of a line lands on the next one.

---

# Amendment 1 — findings and decisions (2026-12-17, read on main `36ecd1ab`)

Spec: `ferry-scenes-capture-amend-1.md`. § numbers are its own.

## Paul's decisions
1. A revert that changed something restarts the chord grids too (2.3 as written). With REVERT shorter than the progression, the later chords do not play while editing goes on; CARRY is the way to keep it moving.
2. A scene holds everything stored for a chord grid: also steps, the TIME rate, voicing, spread and rotation (the last three have no control, presets set the voicing).
3. A slot with no chords, loaded with RESTART, still restarts the grids' POSITION; chords and settings stay.
4. The stuck RIFF grid (below) is fixed in the same work, release builds included.

## Findings
- (a) The start point is runtime only: `FourfoldAudioUnit.sceneStart`, carried in `SnapshotBox.sceneStartBeat`. Set to the LANDING beat by `stageScene` (the mid-bar fault), kept by `commitScene` / `adoptOrphanedLanding`; cleared by the render thread on stop, loop and seek (`Router.sceneStartDeadToken`) and by a preset or session load. Lanes read it through the simulated schedule, the closed forms (`EuclideousLaneRestartChains.startBeat`) and `euclideousAllAnchor`.
- (b) HARMONY's fields: key, scale, PICK and the MIDI IN settings were scene fields already; both grids' stored fields are new; `activeChordSet` is view state; `euclideousChords` is decode-only.
- (c) A grid's column is `chordColumn`, counted from beat 0; a plain TIME grid takes `floor(beat / rate)`. The Router handed grids a schedule without the start point.
- (d) The riff grid, the STACK notes (in the lanes) and both chance sets do restore: `testCaptureThenLoadRestoresEverySceneFieldAndNothingElse`.

## Where the build differs from the amendment
- **Test 2** contradicts 2.3 once chords restart on a BAR load or a revert. It ran over every document after §1, and stays as a test for lanes that do not play chords.

## Found on the way
- A LOOP grid would have frozen under a start point: a lane with no resets then reported restarts only. The page's own column already did.
- A grid on ADVANCE / RESTART RIFF never moved when the lane it follows had no resets and there was no ALL reset: nothing simulated that lane.

> **Amendment 2 replaces decisions 1 and 3 above for the chord grids** (`ferry-scenes-capture-amend-2.md`): no revert and no load, of an old slot or a new one, restarts the chords.
