# DRUM VELOCITY TAB — step 1 findings (2026-12-08)

Branch `feature/drum-riff` at 120ac497 (= origin/main 8bf86c78's tree, merged in). Ferry: `Docs/ferry-drum-velocity-tab.md`.
Paths: EP = Fourfold/UI/EuclideousPage.swift, R = Fourfold/Engine/Router.swift, D = Fourfold/Engine/Derivations.swift,
DR = Fourfold/Engine/DrumRiff.swift (line numbers at 120ac497).

## Findings
Paths: EP = UI/EuclideousPage.swift, R = Engine/Router.swift, D = Engine/Derivations.swift, DR = Engine/DrumRiff.swift.

**(a) The tab as built** (`drumRiffTabContent` EP:6994). Content area 360.67×233 / 367×233.67 (`EuclideousLaneCardMetrics` D:5125: chrome 68, not 72; the 229 figure in the ferry is stale). Compact layout: H−20. Rows (`euclideousRiffTabLayout` D:7778), 6 apart:
- row A, H−154 = 79: riff tile ≈71 wide + walk ≈274
- MOVE band 49
- LEN·SHIFT·FLIP 49
- range steppers 38

The "strip (as built)" is the card's comet row: 44 + gap 4, outside the content area.

**(b) Ladder.** Stored as `ladderRoles`/`dyn` (Models:949-955), baked into `kit.vel/roles/dyn` (SnapshotBuilder:550-556). It enters the chain last, in `emitOneOutput` (R:2157-2161: × kitVel/100). Other readers:
- loudest-wins compare R:4616
- flam/roll R:5312
- FILL NORMAL(dyn) R:5170
- ghost R:5944
- UI: LADDER row EP:10440, strip glyph EP:3172
- FillPreview:245
- APPLY TO ALL D:14449

The chain to the wire:
1. base (MIX VEL)
2. ALT VEL
3. riff rung (IN)
4. flam/roll split
5. `strikeChord` × velScale × FILL SWELL, clamp
6. per-output VEL accent
7. ladder kitVel

**There is no "0% rule":** MIX VEL is 1…127 (MixPanel:114). MIX VEL is the base, not a stage after the riff, which contradicts the ferry; resolved by decision 2.

**(c) Walk.**
- `euclideousDrumRiffColumn` DR:28 calls `euclideousRiffColumn(stride: 1, shift:)` (D:1944).
- Unit `euclideousDrumRiffUnitSixteenths` DR:12.
- n = `euclideousFXWalkPeriod` D:8711: FWD/REV L, PING-PONG 2L−2, PONG 2L.
- FLIP: rung 9−r (DR:38).
- DRUM walk fields: `riffDir`, `riffLength` (≤8), `riffRotate` (SHIFT), `riffInvert` (FLIP), `drumRiffEvery`.
- STRIDE `riffStride` (Models:539, 1…7) is used only by MELODIC (raw = w·stride, period d/gcd).
- Readout `euclideousDrumRiffCycleReadout` DR:86.

**(d) Melodic tile** (`riffCard` EP:6411, `riffMiniGrid` EP:6375):
- cells: gridTop 4, gap 1.4, radius 1, cell h clamp((A−27.8)/8, 5.6, 8)
- colours `euclideousRiffTileCellColour` D:7905: ON note B4BAC4 / empty 30343C, OFF 3E424A / 2A2D33
- playing cell: the lane accent
- no "skipped" look exists
- it follows the polled engine step `riffPositions[idx]`, not a TimelineView

**(e) Note paths and their velocity:**
- MAIN `mainVel` R:5183
- SWAP/LAYER `altNotesVel` with the ladder role (R:5188)
- MISSES rest second: GHOST(dyn) R:5209
- FILL MAIN/3RD/2ND: NORMAL(dyn)×SWELL, ignoring MIX/ALT VEL (R:5170-5175)
- LAND third `mainVel`×1.3 (R:5190)
- RATCH `pitchVel` (R:5746-5803)
- REPEAT latched `mainVel` (R:5192)
- flam/roll R:5305

FILL 2ND plays a kit drum while `swapOn` is false (R:5175, gated only by `notesOn` + a lit pool), so §3.5 means KIT draws normally.

Pre-existing faults found (reported, not fixed):
- fill and ghost deferred tails take the ladder role (R:2379)
- ratchet tails skip SWELL
- REPEAT reuses a stale accent offset
- FILL 2ND rolls against MAIN's CHANCE

**(f) Displays.**
- Tile and walk column: `drumRiffDisplayColumn` EP:6986.
- Strip chips `drumRiffRungs` EP:3177: the chip text is the pitch, and the rung only picks which cells get a chip.
- Right-hand panel `riffLaneFrames` EP:11758 forces `!isDrum`, so it shows no current column for DRUM lanes.
- **Display bug:** the UI ignores SHIFT and FLIP and anchors at 0, while the engine applies both and anchors at the last ALL reset (EP:3185, 6988, 7141).

**(g) Live velocity.** `NoteRollRing` is lock-free and carries velocity per part, but it records the value before the accent and kitVel stages. The cheapest path is a fixed `UInt64` live word on Router packing lane×{DRUM, KIT} bytes, written in `emitOneOutput` once `velOn` is final, read through Kernel → AU poll → `fastPoll` (the `emitterVelIndexLive` pattern, R:421/5725, Kernel:120, FourfoldAudioUnit:335, FourfoldRootView:1169).


## Contradictions with the code (§9.7)
1. The content area is 360.67 × 233 / 367 × 233.67 (chrome 68), not 229; the canvas's 444-tall stack scaled ×0.53 can't hold 44-pt targets — Paul chose "sliders first" (ferry header).
2. MIX VEL is the drum's base velocity, not a later stage, and there is no "0% rule" (MIX VEL is 1…127) — Paul chose "scale after".
3. `claude/ferry-drum-riff.md`, the amendment 1 ferry and "riff tab v4" are not in the repo (only `Docs/drum-riff-findings.md`, `Docs/drum-riff-amend1-findings.md`); "as built" is read from source.
4. The melodic tile has no "skipped" look; its playing cell follows the polled engine step, not a clock.
5. The DRUM walk's SHIFT is `riffRotate` and FLIP is `riffInvert` (no separate drumRiffShift/Flip lane fields; those names are the snapshot arrays).
6. The drum UI ignores SHIFT/FLIP and anchors at 0 while the engine applies both and anchors at the last ALL reset — fixed by §4 using the shared pure column function.
