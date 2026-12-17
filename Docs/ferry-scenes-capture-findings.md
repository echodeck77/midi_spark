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
