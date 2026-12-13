# LIGHT MODE PASS 1 — findings (2026-12-13, before any change)

The map the ferry asks for first. Line numbers are as of branch `feature/light-mode-spike` at `37c2c80d`.
Paths are under `Fourfold/`. "[U]" = compiled but nothing calls it.

## 1. How light mode is built today

- **Switch:** the settings sheet's CLOCK tab has an APPEARANCE row — DARK (default) · LIGHT · SYSTEM
  (`UI/EuclideousSettingsSheet.swift`, `@AppStorage("fourfold.appearance")`, `FourfoldAppearance` in
  `Engine/FourfoldTheme.swift`). `FourfoldAppearanceAnchor` (`UI/SharedUIHelpers.swift`) sets the window's
  `overrideUserInterfaceStyle`; `Shared/FourfoldRootView.swift` mounts it. The app and the AUv3 extension both have it;
  each keeps its own preference (no shared app group). The host has no say.
- **Values:** none by role. Every hex colour helper (`Color(hex:)`, eleven private `Color(h:)`, the `EuclideousRGB` and
  `FourfoldColor` inits) routes through `Color.fourfoldThemed` (`UI/SharedUIHelpers.swift`), which returns a colour that is
  the written hex in dark and `fourfoldLightHex(hex)` in light — an HSL lightness mirror with extra darkening for bright
  accents (`Engine/FourfoldTheme.swift`). No asset-catalog colours, no per-view conditionals.
- **Commits:** `cfbc4e2b` (the switch, the mirror, the setting), `37c2c80d` (window override). Neither is on main.

## 2. Colours that bypass the switch (the same in both modes)

About 95 sites. Main page, `UI/EuclideousPage.swift`: help bubble text and border 123/126/413/418 · disabled slider edge
302 · scrims `Color.black.opacity(0.55)` 2011/2041/2088/2108 · pop-up shadows 3051/5328/5488/8200/9048/12081 · MASK chip and
menu 8996–9047 [U?] · listen speed segment 9357 · riff tab menu 12063–12080 · riff grid cell border `white@12%` 13727 ·
14385. Painters: `MutePanelViews` 74/81/87/105/145 (hatch, dividers, grid lines, note cap, flash) · `MixPadPainter` 325 ·
`RiffArrowPainter` 69–70/85/120 · `DrumGridViews` 88–94/113 · `CCPanelViews` 140 · `RankChipPainter` 28/61/91 (rank labels
`white@…`) · `PolyRiffGridPainter` 13–14 · `StackGridViews` 74 · `EuclidLaneUI` 277–279 and 641–678 [U] · `AnswerViews` 199.
Pages over the main page: `PresetBrowser.swift` (entirely `Color.white` ink at 0.03–0.95, scrim black@0.82, 21/28/48/135) ·
`Shared/FourfoldReel.swift` 232/285/365/385/399 · shadows in `HarmonyPage` 556, `EuclideousSettingsSheet` 170,
`KitEditorViews` 57/407/424, `RestartEditorViews` 306, `NotesTabPainter` 118. The help page is a fixed light HTML page.

The grey `0%` under TILT is not a fallback: the value is `0xF2F4F7` (350) and the whole tile is dimmed to 42% when TILT
changes nothing (4295, `euclideousTiltIsInert`); the mirror then made a dark value at 42% over a mid-grey patch.

## 3. Lane colours

**Seven definitions of the same four hexes** (F25959 · 59BFF2 · F2BF40 · 8CD973): `EuclideousPage.swift:1902 laneAccents`
(the page's source; `lane100` 3997, `lane20` 3998 = 20%) · `FourfoldMark.swift:11 laneMark` · `FourfoldReel.swift:32` ·
`Derivations.swift:12398 FourfoldPalette.lane` · `:9485 euclideousLaneAccentComponents` · `:9606 euclideousLaneTokens` ·
`EuclideousPage.swift:3067` literal for HARMONY.

**Uses and roles** (live sites; nearly all are `accent.opacity(x)` on a `Color` passed down):

- **ink** — HITS number 4208 (stepper 704), STEPS value while following 4233, follow border 4218, FROM dot 4180, slider
  value lines 316/322/4263, PLAY triangles (`EuclidLaneUI` 302, `PartPlayButton` 230, page 3660), rails `EuclidLaneUI`
  234/237, lock outlines, strip bottom bars `LaneStripBandPainter` 154/313, riff rank marks 187, kit ring 371, hollow arrow
  stroke/label `RiffArrowPainter` 77/60, rail number 151, STACK borders/edges `StackGridViews` 37/62, MUTE roll notes
  `MutePanelViews` 99–102, CC traces `CCPanelViews` 163–237/299, rank chip text/ring/bar `RankChipPainter` 96–115, borders
  of lit tiles (page 3023, 5100, 6514, 7706, 8781, 9839…), numbers 7113/8298/8303, walk strip 6623–6690, MIX v2 frame/fork/
  toggle border/roll lines (`MixPanelV2Views` 387, 439, 571, 1047), settings output letter 351.
- **fill** — strip hit cells `LaneStripBandPainter` 145–150/298–302 (a gradient, see 6), riff chip 215, arrows
  `RiffArrowPainter` 49/53/128, STACK sounding cell `StackGridViews` 36 and header 85, drum puck `DrumGridViews` 110, ALT
  current cell `AltCardViews` 35, source tabs `PartPlayButton` 184 / page 6478, NOTES selected controls 7957/7994/8412/8382,
  RESETS ruler blocks 4989, riff mini-grid playing cell 6419, MIX v2 hit cells and lit stacks 402/459/568, CC lane tab 343,
  HARMONY lane squares 269/298/576.
- **fill 2** — no live use (the live strip has no beat groups; Paul 2026-12-13: the strip's gradient runs fill 2 → fill).
- **wash** — slider fills 315/321/4262, PLAY tile tint `PartPlayButton` 195, lane-tinted lit tiles (`lane20`: 3022, 5099,
  7705, 8780, 11918, fill pool `FillPoolViews` 53), scrub fills at 18% (4702, 8267, 10000, 10707), STACK selected-at-rest
  cell (50%), rails played/trail `RiffArrowPainter` 122/124, velocity band 7165, kit cells 9910, CC area/picker/power tiles
  227/363/430/465, restart editor 69/338/554, FILL v2 cells 28/31/49, chance LANE band 12547.
- **Fits no role (left as they are):** every glow and flare (`LaneStripBandPainter` 129/281, `RiffArrowPainter` 93/132,
  `StackGridViews` 33, `DrumGridViews` 112, `MixPanelV2Views` 406/459/872/894, `EmitterTokenView` 57, `RankChipPainter` 119,
  page 13301, `MutePanelViews` 143) · the stopped PLAY square at 40% (`EuclidLaneUI` 304) · the drum strip's top pitch chip,
  lane 25% under light text (`LaneStripBandPainter` 351) · `euclideousDrumPlayChipFill` (a lane mix over a fixed dark
  ground, `LaneStripBands.swift:601`).
- **The chance (%) mini grid has no lane colour:** idle, fired and dropped cells are ink `0x0D0F14` on the `0xDFE3EA`
  toggle (page 12455–12477, drum 12225–12245). It follows the selected look; not recoloured.

## 4. Maps and ramps

- `riffMapColour` — `Derivations.swift:9547–9645`: `RiffMapTuning` L 0.60 + (rank−1)·0.32/7, C 0.10, h 15° + 45°·(col−1),
  `euclideousRGBFromOKLab` (:9504; per-channel clamp, 8-bit round), 64-entry table built once; `riffMapFaint` = 20% over
  `emptyFill #28292C`. `stackRankColour` — `LaneStripBands.swift:275–311`: L 0.46 + (rank−1)·0.46/7, C 0;
  `stackRankInk` is a fixed split (ranks 5–8 dark `#16171A`, 1–4 light `#E4E6EA`).
- Every caller converts through `RiffMapPalette.swiftUIColour` / a private `Color(EuclideousRGB)` (riff grid 13718–13727,
  strip chips and rank marks `LaneStripBandPainter` 187/202/215/419, PLAY tile chips, STACK arrow `StackGridViews` 63/68,
  axis bars `RankChipPainter` 81, RANKS bars 8017, PASS chips 8347, stack dots 3490), so today light mode **mirrors the whole
  table**: riff ranks 5–8 come out darkest and the stack greys run backwards. That is the inversion in the screenshot.
- The riff grid's arrows do not read the map (lane colours). `StackRankPalette.inkColour` has no callers. PASS chips use a
  different ink split (`euclideousPassChipLook`, ranks 6–8 dark) from `stackRankInk` (5–8).

## 5. Sounding and "now" marks in `#F2F4F7` / white

Strip: rank bar while sounding `LaneStripBandPainter` 90, **double stroke** 433–438 (1 pt `soundStroke` then 1 pt `chipInk
#141518`, chips ≥ 12 pt), ALT hit outline 169, playhead tick 257/383, CC playhead dot 79, drum strip marks 313–373.
Grids and tiles: STACK cell stroke `StackGridViews` 41, RANKS tile double stroke page 8001–8005, drum rank ring 11288,
live-cell ring 11648, KIT playhead (`#FFFFFF`, `KitCardRows.swift:148`) 11120, velocity playhead 7316/7330, footer current
12928, RESETS ruler playhead 5020, fill playheads 5704/5721, rate box 6064/6073, current step number 14396, scrub marks
13324/13354. Panels: MUTE trail and playhead `MutePanelViews` 156/160, RATCH current slot 122/129, restart editor 551/552/
745, FILL v2 82/91, ANSWER phase bar 37, CC strip 395, random picture 445, drum puck border 110, MIX v2 mini-grid 589.
Static marks: slider ticks `0x4A4E57` (page 300), TILT zero line `0x3A3E47` (314), RATCH/VEL baseline `0x474D59` and rest
dot `0x5B616D`, MIX pad axes/ticks. Amber: `0xFFB454` at page 3563/6732 and `RandomModePainter` 265; `0xF5B54A` HARMONY 808.

## 6. Gradients, glows, shadows (all drawn by dark mode too)

**The lane strip's hit cells are a vertical gradient** in both modes: `stripHitMidColour` → `stripHitColour` (OKLCH L 0.46,
C 0.10, `Derivations.swift:9613–9635`), tint → mid at the playhead, then a flat 3 pt bottom bar in the lane colour and a
blurred glow under the playhead hit (`LaneStripBandPainter` 128–154, drum 280–313). Rest cells are ONE grey, `stepFill
#27292E` (`playheadStepFill #3A3D44` under the playhead) with a white 3% top highlight. **There are no beat groups A/B in
the live strip**: `restHexA #41454F` / `restHexB #30333A` and the 42%/30% hit alphas (`Derivations.swift:11053`) are read
only by `drawEuclideousStrip` [U]. Other gradients: riff arrows and rails, compact strip selection (page 2362), MUTE trail,
reel. Light mode draws none that dark does not.

## 7. Selected look

`FourfoldSelect` / `FourfoldStyle.selectedFill`+`selectedInk` have ~110 readers (80 in `EuclideousPage.swift`). **Literal
copies of the look** (`0xDFE3EA` fill, `0x0D0F14` ink): HOLD/LATCH page 2807–2809, `set` toggles 12219/12449/12568, header
help/settings ink 2936/2949, `RibbonSettingsViews` 20/87, `AnswerViews` 137, `RatchPanelPainter` 227/239/261,
`EuclideousSettingsSheet` 250/307/334, `HarmonyPage` 147–590, `RandomModePainter` 146/282/286, `KitEditorViews` 85/185,
`MixPanelV2Views` 811, `LockModePainter` and `LaneSoloPainter` `heldFill`, `DrumGridViews` 173 (`0xEDEFF3`), emitter token
literals (`Engine/EmitterToken.swift` `.live`/`.playing`, `EmitterTokenView` 27).

## 8. Tokens and second copies

`Engine/StyleTokens.swift`: card `17191E` · control `23262D` · controlPressed `2E323A` (no readers) · selectedFill
`DFE3EA` · selectedInk `0D0F14` · value `F2F4F7` · label `B4BAC4` · key `959BA6` · disabled `4A4E57` · hairline `23262D` ·
tapeDot `F0475B`. Literal uses of the same roles dwarf the token reads: `F2F4F7` 188 · `8A909A` 141 (the pre-style-pass key)
· `AAB0BA` 89 (pre-pass label) · `0D0F14` 88 · `2A2D34` 60 (pre-pass control) · `DFE3EA` 50 · `3A3E47` 35 · `4A4E57` 32.
Ten per-panel palettes repeat them (`EuclideousMutePalette`, `…NotesPalette`, `…LockPalette`, `…MixPalette`,
`EmitterRatchetPalette`, `…SoloPalette`, `…LanesPalette`, `…FXPalette`, `…StripPalette` [U], `FourfoldPalette` — of which only
the lane colours are read). **The page does draw a ground** (root `#111318` `FourfoldRootView.swift:144`, page `#0D0E12`
`EuclideousPage.swift:1981`, app bar `#111318`), though `StyleTokens.swift` says it does not.

## 9. Header and logo

Icons: `headerMuted`/`headerDim` = `FourfoldStyle.label`, disabled `FourfoldStyle.disabled` (page 2574–2616, 2927–2951);
tape dot `ReelHeaderIcon.swift:23`. The wordmark is live text (2604); the Tilt mark paints `FourfoldTiltMark.faces`
(`Derivations.swift:4798`) through `Color(hex:)`, so **today light mode mirrors its lit and shadow faces**.
Brand files: `Design/Brand/` holds a light-ground version only as the one-colour ink mark `fourfold-mark-mono.svg`
(its README: "On light grounds, use the icon tile or the ink one-colour mark"). Both lockups are for dark grounds.

## 10. Where the spec and the code disagree

1. **Beat groups A/B on the lane strip** do not exist (6). Paul (2026-12-13): the light strip keeps the gradient, running
   fill 2 → fill; rests take one tone (rest cell B), the rest under the playhead rest cell A.
2. **"TILT never dims (consistency pass 1 §5)"** — no such rule is in the repo (consistency pass 1 was logged 2026-11-18,
   reconstructed without a spec); the live rule is the opposite (EUCLID tab v2 §4, 42% when inert). Paul: keep the dim; the
   key and EARLY/LATE take key and the value takes value underneath it.
3. **The chance mini grid** draws no lane colour (3). Left as the selected look.
4. **Tests on the macOS target cannot capture or read views** (it compiles no UI file). Test 1 runs as a simulator UI test
   (`FourfoldAppearanceCaptureTests`, `Scripts/fourfold-harness/appearance-captures.sh` + `appearance-compare.py`); tests 5,
   6, 9, 10 are proven on the pure look/token functions plus pictures.
5. Stack ranks grey's double stroke uses `chipInk #141518`, not `#0D0F14`; `stackRankInk` is a fixed split, not a contrast
   pick; riff map faint mixes over `#28292C`.
6. `Docs/fourstep-design-tokens.md` is stale (pre style pass 1; says "dark-only").
