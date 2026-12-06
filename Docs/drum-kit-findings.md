# DRUM KIT ferry — step 1 findings (2026-12-06)

Branch `feature/drum-kit`, cut from `origin/main` 536318cf (main holds all of `feature/drum-riff` plus DRUM COUNT AMD 2).
No DRUM KIT work exists on any local or remote branch, stash or inbox (checked 2026-12-06).
Decisions D1–D3 (Paul, in chat) are recorded at the top of `Docs/ferry-drum-kit.md`.

## (a) The drum MODE card as built
- Composed in `poolTabContent` — `Fourfold/UI/EuclideousPage.swift:8889`; the DRUM branch at :8897–8909:
  MODE · DRUM selector · POOL · OUT, no inter-row gap, a Spacer below OUT.
- Heights: `euclideousDrumPoolRowHeights` — `Engine/Derivations.swift:13944`: natural `[34, 48, 64, 38]` = 184; scaled
  down proportionally when the area is shorter (flag `below36`).
- Content area: `EuclideousLaneCardMetrics.contentAreaH` = card height − 72 (`EuclideousPage.swift:3451`) =
  **229 landscape / 229.67 portrait**; content width **360.67 / 367** (the widths `DrumPoolTests.testOutRowFits` pins).
  Compact layout: `contentAreaH = card.height − 2 × inset` (:2350).
- MODE row `modeRow`; DRUM selector `drumPoolSelectorRow` :9668 — edits the PICKED pool cell, else `drumNote` (:9671–9678);
  field `drumField` :9540 (scrub :9555 via `euclideousDrumScrubNote`, off-template dashed + 0.6 :9549–9550),
  chevrons `drumChevron` :9567 → `euclideousDrumStepInSet` (:9600, :9678), audition `drumAudition` :9634.
- POOL row `drumPoolRow` :9697, cell `drumPoolCell` :9718, pick `drumPoolPick` :9714. Label column
  `EuclideousPoolTabMetrics.labelColumn`.
- OUT row `drumPoolOutRow` :9736 (layout `euclideousDrumOutRowLayout`), kept by the ferry.

## (b) The drum template as built
- Stored session-wide: `PluginState.euclideousDrumTemplate: String?` — `Engine/Models.swift:4487`; resolved
  `?? "gm"` (:4488) — **default GENERAL MIDI** (DRUM POOL §5.1; D1 keeps it). ALL NOTES = id `"all"`
  (`Engine/KitTemplates.swift:218`).
- Undo/mirror: `FourfoldRootView.swift` :97, :206, :616–620 (`onSetDrumTemplate`, one step), :861, :1005, :1031, :1239,
  :1407 (`@Published … = "all"` — the mirror's pre-load value disagrees with the "gm" default; harmless after resync, worth
  fixing); `EuclideousUndoSnapshot.drumTemplate` (Models.swift:5186); probe `FourfoldUndoProbe.swift:41,45`; AU accessor
  `FourfoldAudioUnit.swift:309`.
- Sound: `SnapshotBuilder.swift:38, 69, 318, 570–571` bake `drumPoolResolved(lane:template:)` with the session template.
- Filter set: `euclideousDrumTemplateNotes(id:)` KitTemplates.swift:222 (the template's full `keys`, sorted; nil for ALL NOTES).
- Every filtered selector / template reader in the UI:
  DRUM field + chevrons `EuclideousPage.swift:9549–9609`, pool selector :9671–9678, STACK ranks :9698/:9769/:9782/:9820,
  second drum `swapField` :9907–9951, FILL 3RD (shares `drumField`) :9606, FILL toggle :5766 + roll :5713, comet chip
  :3106, STACK grid :11755–11820, MIX pitch tiles `MixPanelV2Views.swift:42–44, 327–332` (fed :3584–3585),
  FILL `FillTabV2Views.swift:173–183`.
- HARMONY (all of this goes, §5): `HarmonyPage.swift:47–60` (props), :141–162 (DRUMS strip button), :176–227
  (all-drum page + picker items), header button :891–935 (template segment, all-drum value);
  page wiring `EuclideousPage.swift:2121–2141` (`pageGeometry` reserves the header segment width,
  `euclideousHeaderDrumTemplateWidth` Derivations.swift:5071), :2514–2711, :3004; picker items
  `euclideousDrumTemplatePickerItems` KitTemplates.swift:230; layout `HarmonyLayout.swift`
  (`hasDrums:`, `euclideousHarmonyDrumLayout`).

## (c) drumPool / drumPoolLit
- Model `EuclidLine.drumPool` / `drumPoolLit` — `Models.swift:996–997`; resolvers :1014, :1018 (template param, nil ⇒ GM).
- Defaults `euclideousDrumPoolDefault` / `…LitDefault` — `Derivations.swift:13727, 13733`: the template's 8 `ranks`
  SORTED ASCENDING, same for every lane; lit = the slot nearest [35, 37, 46, 38] per lane (D2 keeps this).
- Engine: baked on the main thread into `kit.drumPool` / `drumPoolLit` (`Snapshot.swift:396–397`,
  `SnapshotBuilder.swift:570–571`); the render thread reads only the baked arrays. `StackGrid.swift` 1 reader.
- UI readers: the 17 `EuclideousPage.swift` sites listed under (b).

## (d) The template table
- `Engine/KitTemplates.swift`: **52 rows**, each a curated 8-note `ranks` plus a fuller `keys` set (GM keys = 35…81).
  Groups GM / APPS / HARDWARE; `.community` rows only in DEBUG (`euclideousKitTemplatesForPicker`).
  Examples: GENERAL MIDI ranks 36 37 38 39 42 44 46 49; BEATHAWK (chromatic 36) ranks = PAD 1–8, keys PAD 1–16;
  VOLCA BEATS ranks 36 43 38 39 42 50 46 49, keys 10 notes.
- The old KIT mode (D3, dropped) still has code: `kitTemplate` / `kitFollowsDefault` (Models.swift:862–873), the
  picker `kitPickerOverlay` EuclideousPage.swift:9424, user kits `KitTemplateStore.swift`, `.kit` decodes as DRUM
  (Models.swift:893). Not read or touched by this ferry.

## Contradictions / decisions needed
1. **§2.1 "PADS 1–8 = the template's first eight notes".** Each template already has a curated 8-note `ranks`, and
   the as-built default kit (D2) is those ranks ascending. "First eight of `keys`" differs: GENERAL MIDI's first eight
   keys are 35–42 (no hats past 42, no crash). **Proposal:** a template's built-in kits are
   (i) its `ranks`, ascending, named after the template (e.g. "BEATHAWK", "GENERAL MIDI") — this is also every lane's
   default kit; (ii) "PADS 9–16" only where `keys` holds notes beyond the ranks in a pad layout (chromatic 16-pad maps);
   (iii) under GENERAL MIDI and ALL NOTES also the four named GM kits, ascending.
2. **§3 heights "in the canvas's proportions".** The canvas card is 682 wide; the real content is 360.67 / 367. Scaled by
   width that gives MODE 18, row A 34, row B 66 (two selector rows ≈ 29 each) — too small to touch or read. The area
   is 229, so **proposal:** absolute heights MODE 24 · row A 44 · row B 104 (2 × 48 + 8) · OUT 38, gaps 6 → 228.
   Compact selectors: KIT 0.31 × 360.67 = 112 wide, leaving 4 × 54 (≥ the 44 floor, chevrons 14).
3. **§1.2 default ALL NOTES** — overruled by D1 (GENERAL MIDI); ferry text updated.
4. **§2.1 per-lane named default kits** — overruled by D2 (template ranks ascending, same on every lane); ferry updated.
