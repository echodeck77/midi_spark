# FILL TWO · AMENDMENT 1 — findings before any code (2026-12-20)

Ferry text: `Docs/ferry-fill-two-amend-1.md`. Read on `main` at `b9006d25` (SEQ MODE had landed on top of FILL TWO; it touched
`EuclideousPage.swift` but not the FILL section). Short names: FT = `Fourfold/Engine/FillTabV2.swift`, FV = `Fourfold/UI/FillTabV2Views.swift`,
EP = `Fourfold/UI/EuclideousPage.swift`.

## (a) The roll row as built for FILL TWO

One pure function, `euclideousFillTabV2Layout(box:loop:drum:)` FT:43–103; metrics FT:10–22.

| Piece | Frame (x from the leading edge of the content area) | Source |
|---|---|---|
| FILL tile | x 0, y 0, 28 × 69.5 | FT:69 |
| Labels 1 and 2 | x 30, 22 × 29, at y 0 and y 40.5 | FT:70–71 |
| Cells strip | x 55, width = area width − 101; row 1 y 0–29, row 2 y 40.5–69.5 | FT:73–80 |
| Number strip | y 30–39.5, on the cells' columns | FT:81 |
| Hit areas | a row 1 cell's from y 0 to the strip's centre (34.75), a row 2 cell's from there to 69.5 | FT:82–83 |
| LOOP | x = width − 43, y 0, 43 × 69.5 | FT:72 |

Both references (360.67 × 233 landscape, 367 × 233.67 portrait) and every device layout (the ten content areas in
`Docs/fill-two-findings.md:88–99`, 360.67 × 233 up to 709 × 669) are at least 231 tall, so nothing shrinks: the roll row is 69.5 at all of
them and only the cells strip's width differs (area width − 101).

Views: the label `EuclideousFillTwoLabelView` FV:121–147; LOOP `EuclideousFillV2LoopTile` FV:489–507 ("LOOP" 5.5 pt `#8A909A` over the value
8.5 pt `#F2F4F7`); the FILL tile `fillV2FillTile` EP:6009–6020 (the lamp over "FILL" 6.5 pt, stacked); the row is assembled in `fillV2Layers`
EP:5910–5955 (cells, chips and labels in the 30 fps part; FILL and LOOP in the static part).

## (b) The build's selected look

- **The tab strip (POOL … MIX):** a selected segment is `FourfoldStyle.selectedFill` with text `FourfoldStyle.selectedInk`, radius 6
  (`EuclideousLaneStripMetrics.segmentRadius`) — `Fourfold/Engine/LaneViewStrip.swift:107, 124`; drawn at
  `Fourfold/UI/LaneViewStripPainter.swift:73, 87`. An unlit glyph on it is outlined `#8A909A` on the selected segment and `#4A4E57` on an
  unselected one (`LaneViewStrip.swift:125`).
- **Selected segments on the FILL tab:** `EuclideousFillV2SegBack` FV:285–294 — the same `selectedFill`, radius 3
  (`EuclideousFillV2Metrics.segRadius`); text `EuclideousFillV2Look.segSelectedText = FourfoldStyle.selectedInk` FV:243. The whole-tile toggles
  (RUSH, BREAK, LAND) use `FourfoldSelect.switchFill` / `switchInk` FV:476–479.
- **Tokens** (`Fourfold/Engine/StyleTokens.swift:17–18, 67–68`): `selectedFill` dark `#DFE3EA`, light `#474C56`; `selectedInk` dark `#0D0F14`,
  light `#F7F8FA`. Every `Color(hex:)` goes through the one theme switch (`Fourfold/UI/SharedUIHelpers.swift:12`), which reads
  `fourfoldLightTable` (`Fourfold/Engine/FourfoldTheme.swift:75–110`).
- **The value tiles' tile:** fill `EuclideousMixV2FieldLook.groundHex` `#22252C` (light: the control tone, white), label `#AAB0BA` (light
  `#3F444D`), value `#F2F4F7` (light `#15171C`) — `Fourfold/Engine/MixPanelV2.swift:516, 520`.

## (c) The taps

- A bar cell's tap: `fillTwoCellTap` EP:6041–6044, wired at EP:5938; the view's gesture is `onTapGesture` at FV:87.
- `fillEdit` is `@State` at EP:1835 and is written in two places only: the load reset EP:2006 and the label tap `fillTwoLabelTap` EP:6046–6049.
- There is no drag-to-paint (taps only), so §4.4 is taps only.

## Where the spec and the code differ

1. **Selected pill.** Spec `#F2F4F7` with `#16181C` text; the build's tokens are `#DFE3EA` and `#0D0F14`. The tokens are used (§2.2 asks for them).
2. **Value-tile fill.** Spec `#2B2E35`; source `#22252C`. Source.
3. **LOOP and FILL text.** LOOP's label is built 5.5 pt `#8A909A`; FILL's word is 6.5 pt (7.5 pt before FILL TWO). §3 replaces those sections,
   so its values are built as written (LOOP 5 pt `#AAB0BA`; FILL 7 pt). Paul was shown this in the plan.
4. **Row 1's frame starts 1.5 above the content area** (y −1.5). It sits in the 8 pt gap under the lane header, inside the card (the card's
   inset is 10). The "inside the card" test measures the frame against the content area grown by 1.5.
5. **VoiceOver order.** As built nothing sets an order (it follows position), which would read FILL before tab 2. §5.3's order needs explicit
   sort priorities, scoped to the FILL block.
6. **File name.** The spec's `claude/ferry-fill-two.md` is `Docs/ferry-fill-two.md` here.
7. **The hollow mark's stroke on the other tab.** Spec `#4A4D57`; the tab strip's own outline is `#4A4E57`. The built label already draws
   `#4A4D57`, so that stays.

## Plan (as approved)

1. These findings and the raw text (docs only).
2. Frames and looks (§1–§3): the layout function, a pure tab look, the tab and row-frame views, FILL above LOOP; unit tests.
3. The bar tap (§4): `fillTwoCellTap` also sets `fillEdit`; the app tests amended and extended.
4. VoiceOver (§5): the FILL block as one container with explicit order.
