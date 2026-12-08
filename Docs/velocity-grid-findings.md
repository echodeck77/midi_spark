# VELOCITY GRID ferry — step 1 findings (2026-12-08)

Branch `feature/velocity-grid` = `origin/feature/drum-riff` 33dedd65 (DRUM VELOCITY TAB landed) + `origin/main` 599b2572 merged in
(10b2cd49). Pushed as a fast-forward to `feature/drum-riff`. Ferry text: `Docs/ferry-velocity-grid.md`.
Short names: M = Engine/Models.swift · D = Engine/Derivations.swift · R = Engine/Router.swift · SB = Engine/SnapshotBuilder.swift ·
S = Engine/Snapshot.swift · EP = UI/EuclideousPage.swift · RV = Shared/FourfoldRootView.swift · AU = Engine/FourfoldAudioUnit.swift.

## (a) DRUM VELOCITY TAB as landed
- **Fields (EuclidLine, additive Optionals):** `drumVelLevel` 70 · `drumVelAccent` 100 · `kitVelLevel` 60 · `kitVelAccent` 90
  (M:1002–1005; resolvers M:1049–1054 clamp 1…127, an inverted pair reads LEVEL = ACCENT = the lower). KIT walk `kitRiffDirection`
  · `kitRiffEvery` (S16) · `kitRiffLen` (8) · `kitRiffShift` (0) · `kitRiffStride` (1) · `kitRiffFlip` (M:1006–1063);
  `copyDrumWalkToKitWalk`/`ensureKitWalk` M:1068–1073 (decoder M:1863, session switch D:14755, APPLY TO ALL D:14444, CONVERT EP:9455/9643).
  DRUM walk EVERY `drumRiffEvery` M:993 (enum M:2037).
- **The DRUM walk borrows the riff's fields:** direction `riffDir` M:469 · LEN `riffLength` M:547 · SHIFT `riffRotate` M:455 ·
  STRIDE `riffStride` M:543 · FLIP `riffInvert` M:520. Read by `EuclidLine.drumWalk` D:15030; baked SB:564–573; direction/LEN reach
  `runEuclidLine` at R:6829/6832 (direction can come from a random-mode `riffRoll`, R:6829 — the UI reads the line's own field).
  The tab edits LEN/SHIFT through `euclideousSetRiffLength` D:5984 / `euclideousSetRiffShift` D:5991 (`euclideousDrumWalkApply` D:15226).
- **Pure functions (D, MARK DRUM VELOCITY TAB :14965):** column `euclideousDrumWalkColumn(positionSixteenths:unit16:direction:length:shift:stride:)`
  D:14973 (wraps `euclideousRiffColumn` D:1944) · velocity `euclideousDrumVelocity(rank:level:accent:flip:)` D:14981 =
  round(L + (r′−1)(A−L)/7), r′ = 9−r under FLIP, rank 0 ⇒ L · cycle `euclideousDrumWalkCycleUnits` D:14990 / readout D:14993 ·
  anchor `EuclideousDrumWalk.column(atMusicalBeat:…allChain:)` D:15085 (UI) and `euclideousAllRestartAtOrBeforeNoAlloc`
  (RestartSchedule.swift:77, engine) · MIX scale `euclideousDrumMixScaled` D:15059 = v·mix/127 · live `DrumLiveVelModel` D:15065.
- **Engine:** `EuclideousKitSnap` S:334/411–437 (4-entry arrays), filled SB:546–575. The ONE reader `Router.euclideousDrumWalkVels`
  R:432–447 → (drum, kit) before MIX; called R:5190 (hit) and R:6003 (ANSWER TRADE onto a DRUM lane). Paths: MAIN = DRUM walk ×
  `altRiffVel` ÷127 R:5229; SWAP/LAYER second = KIT walk × `altNotesVel` R:5234; MISSES R:5255; FILL MAIN/3RD R:5215/5219, FILL 2ND
  R:5216/5221; LAND R:5236; REPEAT R:5238. ALT VEL replaces MIX VEL in the product (R:4274/4283). RATCH reuses the scaled `pitchVel`.
- **Every reader of the riff on DRUM lanes:** engine ranks R:4525–4535 (`euclideousLiveGrid.ranksResolved`; POLY uses
  `polyRiff.topTriggerRank` R:4529 — the UI always reads MONO) → `euclideousDrumWalkVels` R:440/444; live strip EP:3186–3195 →
  EP:3231 → EuclidLaneUI.swift:580 → LaneStripBandPainter.swift:59/337; riff panel arrow EP:12114–12116 (`drumSeat`) and VoiceOver on
  the grid EP:11835; tab open grid EP:7132/7151/7173; tab tile EP:7305 (`euclideousRiffGlyph`); the unmounted old DRUM RIFF tab
  EP:7330/7429/7477. UI source `effectiveMonoRanks` EP:1114 (drum default shape 8 7 6 5 8 7 6 5, M:2257).
- **Tab views:** mount EP:4489; `drumVelTabContent` EP:6988, `drumVelBlock` 7025, `drumVelStripRow` 7039, `drumVelSlider` 7078,
  `drumWalkGrid` 7130, `drumWalkMoveBand` 7190, `drumWalkStepperRow` 7234, `drumWalkButton` 7273, `drumWalkTile` 7303. Layout
  `euclideousDrumVelTabLayout(width:height:)` D:15143 (struct D:15113): buttons row 40, track max(32, …) ≤ 44, strip 14, tile 52 × 32
  at (6, 4), name 49 · 8 · track · 8 · value 34. Pinned by `DrumVelocityTabLayoutTests` (DrumVelocityTabTests.swift:244–261).
  Landscape 360.67 × 233: blocks (0,0,W,91)/(0,96,W,91), LEVEL y 20.5 h 32, ACCENT y 55 h 32, track x 57 w 247.67, buttons y 193 h 40
  (177.83 wide, second x 182.83); grid well h 110, columns 38.96. Portrait 367 × 233.67: track w 254, columns 39.75, buttons y 193.67.
- **Undo:** sliders one step per drag (`onEditStep` RV:387–398, burst checkpoint); walk controls `onEdit` RV:345–359 with
  `gestureKey("euclideous.<lanes>")` — same-lane edits < 0.5 s apart coalesce (M:5355–5362).

## (b) What sets a MELODIC note's velocity today
- **Base = the part's MIX VEL, a fixed value:** riff notes `velocityAbsolute` (M:309, nil ⇒ 100) passed at R:6815; stack/NOTES
  notes `notesVelocity` (M:674; nil ⇒ riff MIX VEL + legacy `notesVelOffset`, M:1541) at R:6870. Every melodic `addPitch` passes the
  flat `altRiffVel`/`altNotesVel`: MONO riff R:4966, POLY R:4845, FILL NOTES voice R:4994/4998, SHADOW/ECHO follower R:4786; notes
  layer R:5076/5083. **No rank velocity, no ladder, no INTENSITY/VARIATION** — those are `kitOn`-gated (DRUM only).
- **The chain, in order:** (1) the legacy `velocity` scale's 0 guard R:4196 (MIX VEL itself is 1…127 — no "0% rule");
  (2) base MIX VEL; (3) ALT VEL replaces it on ALT hits R:4272–4294 (`EuclideousAltPart.velOn/vel`, M:2064/2076; seed EP:4739/4750);
  (4) `addPitch` dedup, louder wins R:4640–4684; (5) HOCKET/TRADE take the destination's MIX VEL (`hocketPassedVelocity` D:12090,
  R:5631, R:6013); (6) per-output RATCH ramp when not FLAT (`emitterStrikeVelShare` D:12891, R:5831); (7) `strikeChord` FILL SWELL
  (`euclideousFillSwellFactor` FillRegion.swift:221, ×0.35…1) and LAND ×1.3 (R:2584, 2610–2613), clamp 1…127; (8) `emitOneOutput`
  per-output VEL-tab offset R:2173–2179; (9) kit scale (skipped, `kitOn`) R:2180; (10) `openVoice` floor 1 R:1761/1774.
- The EUCLID MASK ACCENT/SWELL code exists (R:869–910) but the Euclideous row passes a disabled mask (R:6834–6843).
- Deferred echo-ring strikes skip the FILL SWELL/LAND factor (R:5817/5907/5959) — the known limit in pending tasks.
- **Where the DRUM path diverges:** the base pick R:6815/6870; the gather gates `!kitLane` (riff R:4861, POLY 4802, SHADOW 4775,
  stack 5038, TIE 5127); the DRUM PRODUCE block R:5155–5240 (`if kitLane …` R:5169). A melodic walk slots in at the `addPitch` vel
  arguments (riff and notes), using the same `euclideousDrumWalkVels`-style reader.
- **0.3:** by its terms the build does not stop. MELODIC velocity does not vary by rank, ladder or role ladder; it is a fixed per-part
  value plus the chain (ALT, FILL, RATCH, VEL tab), which DRUM lanes also run after their walk. **But** DRUM VELOCITY TAB 2.4 puts the
  walk BEFORE MIX VEL as `walk × MIX ÷ 127`; a melodic walk at the interim 100/100 with today's melodic MIX VEL default 100 plays 79
  — every melodic session quieter. This is the open decision for step 6 (see the reply).

## (c) The right-hand panel
- Box `euclideousPageLayout` D:5706: landscape 380.67 × 319 at (793.33, 64), portrait 387 × 319.67 (PageLayoutTests.swift:37/53).
- **Switch:** `EuclideousRiffPanelTab {riff, stack, drum}` StackGrid.swift:229 (`label(drum:)` :238 — RIFF→VELOCITY, STACK→KIT in a
  drum session; DRUM is DEBUG-only :242). View `riffModeRow` EP:11220–11263: equal segments, gap 2, inset 2, fill #23262D radius 8,
  segments radius 6, selected #DFE3EA/#0D0F14, unselected #B4BAC4, 9 pt heavy mono. Row 312.67 (landscape) / 319 (portrait) wide:
  2 tabs 153.33/156.5; 3 tabs 101.56/103.67. **Not remembered per mode** — one `@State riffPanelTab` EP:1742 shared by both modes.
- **Riff grid:** `euclideousRiffPanelLayout(box:)` D:5411 (metrics D:5354): rowH 25, cellW 35.58 (landscape) / 25.08, 36.38
  (portrait), gaps 4, rows top 34 step 29, columns x = 60 + 39.58c / 60 + 40.38c (RiffPanelTests.swift:18–33, 394–412).
  Cells `riffGridCell` EP:12666: **radius 3**, RiffMap colour, 1 pt white 12% stroke. Rank column `RiffGridRankAxisView`
  AnswerViews.swift:188: chips 48 × 25 with a box (#30343C, border #454A54, radius 6), numbers 15 pt heavy mono white 75 %.
  **No header row** on the MONO grid (lane chips exist only on STACK/KIT). Edit: one DragGesture EP:11872, `riffSetRank` EP:12500,
  undo `gestureKey("euclideousRiffs")` RV:404.
- **Four lane bars ("rails"):** `EuclideousRailsView` RiffArrowPainter.swift:107; one per lane, a segment per column (x = columnLeft,
  w = cellW), 8 tall, 3 apart, radius 4, at y 270/281/292/303 (landscape) — footer frame y 270, h 41. Show the played window, a
  3-column trail and the playing column with chevron/glow (`euclideousRailSpec` D:9681). Lane numbers in the left 48 column.
- **% control:** GRID CHANCE toggle `chanceToggle` EP:11556, frame (8, 270, 48, 41) (`euclideousRiffChanceToggleRect` D:9965), fill
  #2A2D34 (unset) / #DFE3EA (set), radius 6, drawn over the rails' lane numbers.
- **DRUM mode:** VELOCITY shows the same MONO riff grid (EP:11268); KIT is the STACK grid with kit note numbers (EP:12360).

## (d) The bottom-right VEL tab
- DEBUG-only (`euclideousVelocityTabVisible`, LaneViewStrip.swift:44–50). `EuclideousVelocityPanel` VelocityPanelPainter.swift:125:
  four per-OUTPUT cards (A–D) — on/off, a 16-slot Euclid strip, STEPS · HITS · OFFSET · HIT VEL · MISS VEL (±63).
- Reads and writes no EuclidLine field: `PluginState.euclideousEmitterVelocities` (M:4531, `EmitterVelocity` M:2731) via
  `onEditEmitterVelocity` RV:526. Engine: `EmitterVelocityCounter` D:13156, per hit R:5748–5771, applied last R:2175. Same on both
  lane types. Its future is out of scope.

## (e) The MELODIC tab strip
- `euclideousPageTabOrder` LaneViewStrip.swift:33, filtered :37. MELODIC 8: POOL · EUCLID · RIFF · STACK · RESETS · FILL · ALT · MIX;
  DRUM 8: POOL · EUCLID · VELOCITY · KIT · RESETS · FILL · ALT · MIX. Equal division (`euclideousLaneStripLayout` :123):
  8 tabs 84.29 (landscape) / 85.88 (portrait) in DEBUG, 92.79 / 94.38 release (LaneViewStripTests.swift:14–62); labels 10 pt heavy,
  no scale-down, truncate. 9 tabs: 74.59 / 76.00 DEBUG, 82.15 / 83.56 release; smaller iPads scale the reference page. VELOCITY
  ≈ 62.4 wide ⇒ **nine fit** everywhere.

## (f) The riff grid's storage
- `PluginState.riffs` + `activeRiff` (M:4458–4465; legacy `euclideousRiff` M:4446 that factory presets set, migrated by
  `euclideousRiffsMigrated` M:2270); `riffPoly`/`polyRiff` M:4462. `EuclideousRiff` M:2232 (steps, ranks 0…8).
- Saved with the document (synthesized Codable); folded at load by `normalizeRiffsAtLoad` (PolyRiff.swift:197; AU:818,
  PresetStore.swift:29). Factory presets via `applyFactoryDocument` AU:580. Undo snapshot fields M:5285/5305–5317, captured
  RV:929, restored RV:1019. Edits `onEditRiffs` RV:400 → `editDocument` → `publish()` → `FourfoldCompose` → SB:630–651 → Router R:4525.
- The velocity grid follows the same route as a new `PluginState` field (one document value, one undo snapshot field, baked into
  the snapshot as eight fixed bytes).

## Contradictions (spec vs code)
1. Branch: `feature/drum-riff` is checked out in another worktree; built on `feature/velocity-grid` and pushed onto it (ff).
2. 4.1 "the panel remembers its tab per mode as built" — it doesn't; one shared tab. Built: one remembered tab per mode.
3. 4.2 "the header row (lane chips or column numbers, as built)" — the MONO riff grid has no header row; none added.
4. 4.2 "the riff grid's [radius] is larger" — riff cells are radius 3; the velocity grid uses 4 as specified.
5. 4.4 eight bars at 5 tall need 60 of the footer's 41; even at 3 tall they need 44. Bars 3 tall with the gaps shrunk evenly.
6. DRUM VELOCITY TAB 2.4 "MIX VEL and the 0% rule": no 0% rule exists (MIX VEL is 1…127); MIX VEL scales after the walk (÷127).
7. 1.4/2.3 MELODIC defaults 100/100 under the ÷127 MIX scale make melodic sessions quieter (see (b)) — decision before step 6.
8. In POLY the DRUM engine read POLY ranks while the UI read MONO — moot once every walk reads the velocity grid.
