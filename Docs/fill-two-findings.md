# FILL TWO — findings before any code (§0.1 a–e) and the build plan

2026-12-20, read on `main` at `850105d7`. Nothing is built yet. Line numbers are as of that commit.
File key: **MD** `Fourfold/Engine/Models.swift` · **FR** `Fourfold/Engine/FillRegion.swift` · **FP** `Fourfold/Engine/FillPreview.swift` ·
**FT** `Fourfold/Engine/FillTabV2.swift` · **FV** `Fourfold/UI/FillTabV2Views.swift` · **PU** `Fourfold/Engine/FillPoolUI.swift` ·
**PV** `Fourfold/UI/FillPoolViews.swift` · **RT** `Fourfold/Engine/Router.swift` · **DV** `Fourfold/Engine/Derivations.swift` ·
**SB** `Fourfold/Engine/SnapshotBuilder.swift` · **SN** `Fourfold/Engine/Snapshot.swift` · **EP** `Fourfold/UI/EuclideousPage.swift` ·
**RV** `Fourfold/Shared/FourfoldRootView.swift`.

How this was gathered: three read-only passes over the source, then spot checks by hand of FR:83–102, RT:2688–2694, RT:4144–4148,
EP:5807–5812, EP:5968–5973, FT:40–66, RV:1024–1046 and MD:811–837 / 1111–1160 / 1252–1319. Two unit classes were run for the measured
numbers (`FillPoolTabTests`, `FillTabV2Tests`: 16 tests, 0 failures). Everything else is read from code, not run.

**Earlier ferries:** FILL TAB V2, FILL · DRUMS and FILL POOL have all landed (status log lines 12116, 12935, 13501). Only FILL POOL's raw
text is in the repo (`Docs/ferry-fill-pool.md`); `claude/ferry-fill-tab-v2.md` and `claude/ferry-fill-drums.md` are not, so V2 §3.6, §3.7,
§4.1, §5 and §6.1 are known here only from the code and the status log.

## (a) Every per-lane fill field, and every path it travels

All on `EuclidLine` (`struct EuclidLine: Codable, Equatable`, MD:266). The encoder is synthesized; **the decoder is hand-written**
(MD:1715–2104), one line per field — a field it does not read is dropped.

| Field | Decl | Type | Default (resolver) | Per fill or shared (spec §1) |
|---|---|---|---|---|
| `fillOn` | MD:811 | `Bool?` | true (MD:1297) | shared |
| `fillBars` | MD:812 | `[Bool]?` | all false, 16 entries (MD:1299) | per fill |
| `fillSpeed` | MD:813 | `UInt8?` | ×1 (MD:1302; the field comment says ×2 — stale) | per fill |
| `fillLength` | MD:814 | `UInt8?` | BAR (MD:1306) | per fill |
| `fillReverse` | MD:815 | `Bool?` | retired, decode-only; feeds `fillOrderResolved` (MD:1275) | (see note 1) |
| `fillRanks` | MD:816 | `Int8?` | 0 (MD:1311) | per fill |
| `fillSwell` | MD:817 | `Int8?` | 0 (MD:1312) | per fill |
| `fillBreak` | MD:818 | `Bool?` | false (MD:1313) | per fill |
| `fillLoop` | MD:829 | `UInt8?` | 8 (MD:1272) | shared |
| `fillCurve` (RUSH) | MD:830 | enum? | STEADY (MD:1273) | per fill |
| `fillOrder` | MD:831 | enum? | FWD (MD:1275) | per fill |
| `fillShape` | MD:832 | enum? | CLIMB (MD:1276) | per fill |
| `fillHits` | MD:833 | enum? | ALL (MD:1277; the field comment says KEEP — stale) | per fill |
| `fillRoll` | MD:834 | `UInt8?` | 0 (MD:1278) | per fill |
| `fillChance` | MD:835 | `UInt8?` | 100 (MD:1279) | per fill |
| `fillLand` | MD:836 | `Bool?` | false (MD:1280) | per fill |
| `fillNotes` | MD:837 | enum? | RIFF (MD:1281) | per fill |
| `fillDrums` | MD:985 | set? | retired (still copied into the plan, FR:75) | not copied |
| `fillDrumOrder` | MD:986 | enum? | RUN (MD:1130) | per fill |
| `fillThird` | MD:987 | `UInt8?` | retired (still baked into the kit snap, SB:579) | not copied |
| `fillPool` | MD:1111 | `[UInt8]?` | follows the kit while nil (MD:1137–1142) | shared |
| `fillPoolSource` | MD:1112 | array? | KIT × 4 (MD:1143) | shared |
| `fillPoolLit` | MD:1113 | `[Bool]?` | all true, never all false (MD:1144–1151) | per fill |
| `fillLandNote` | MD:1114 | `UInt8?` | 49 (MD:1159) | shared |
| `fillLandSource` | MD:1115 | enum? | KIT (MD:1160) | shared |

Note 1: a lane saved before `fillOrder` existed can have `fillOrder == nil` and `fillReverse == true`. The copy that creates fill 2 must
take the **resolved** order, or fill 2 would start FWD where fill 1 plays REV.

Helpers that read the fields directly and so need a per-fill form: `fillDrumNeutral` MD:1252 · `fillRuns(isDrum:)` MD:1255 ·
`fillAnyBarLit` MD:1301 · `fillNeutral` MD:1315 · `usesFill` MD:1317 · `fillArmed(bar:)` MD:1319 · `fillPoolLitBits` MD:1146.

**Paths.** "Whole lane" means the path copies the `EuclidLine` value, so a new Optional field rides along with no change.

| Path | Where | How |
|---|---|---|
| Session save / load | `FourfoldAudioUnit.swift:1510`, `:1530`; lanes at MD:4649 | whole lane, **through the hand-written decoder — needs one decode line** |
| User presets | `PresetStore.swift:28–30` | whole lane (same decoder) |
| Factory presets | `EuclideousPresets.swift:290–293`, `EuclideousPresetsExtended.swift:129–134, 446–473, 678–698` | built in code; none will set fill 2 (APPEND ONLY, untouched) |
| Scenes capture / apply / "edited" | `FourfoldScenes.swift:79, 106, 119, 137–146, 182–188` | whole lane, except `enabled` and `mask`; the edited check is a whole-struct `!=` |
| Compose for the render thread | `FourfoldCompose.swift:18, 34` | whole lanes |
| Snapshot | SN:434 holds whole lanes; **SB:401–551 rebuilds each lane as a fresh memberwise literal — a field not threaded there resets every render** | needs one argument |
| Undo | `EuclideousUndoSnapshot.lines` MD:5611; funnels `edit` EP:1945, `editStep` EP:1949 → RV:410–425, RV:453–464 | whole lanes |
| Init / new session / reset | `FourfoldAudioUnit.swift:1283–1299`; `euclideousDefaultLine` MD:4665 | whole document; sets no fill field |
| RANDOM | `EuclideousRandom.swift:843–861` | writes **no** fill field (rhythm, riff and notes only) |
| Lane lock | `EuclideousLock.swift:99–135` | **no** fill field is a lock field |
| Host (AU) parameters | `FourfoldParam.swift:53–117` | **none** for any fill field (the file never mentions fill) |
| Lane copy / paste / compare | — | **does not exist** (see Contradictions 1) |

Tests a new field must join: the Mirror-guarded round trip `EffectiveParamsTests.swift:804` (fails if an Optional field is left unset);
the preset control table `PresetRoundTripTests.swift:530–545, 644–650` (optional, but it is the per-control save/load proof);
`EuclideousFillModelTests.swift:78` (the snapshot literal — covers only the first eight fill fields today).

## (b) The roll row as built

**Layout:** one pure function, `euclideousFillTabV2Layout(box:loop:drum:)` FT:40–88; metrics FT:10–19. Roll row 69.5 tall (minimum 52);
FILL tile 52 wide; LOOP 43; gaps 3; cells 2 apart; control rows 36 (minimum 30); 4 below the roll, 4.5 between rows.
Shrink (FT:43–54): the layout needs 231; below that the control rows shrink to 30 first, then the roll row to 52.
Mounted by `fillBlockV2` EP:5788 on the full card and on Compact.

**Content areas, measured** (`FillPoolTabTests`, the list in `DrumKitTabTests.swift:171–186`). Every one is at least 233 tall, so
**nothing shrinks at any listed layout, today or after this ferry** (the roll row stays 69.5). The new cells strip is the width − 101.

| Layout | Content area | Cells strip | Cell at 4 / 8 / 16 bars |
|---|---|---|---|
| Landscape reference 1190×726 | 360.67 × 233 | 259.67 | 63.42 / 30.71 / 14.35 |
| Portrait reference 814×1102 | 367 × 233.67 | 266 | 65 / 31.5 / 14.75 |
| Pro 11 landscape | 367.33 × 287 | 266.33 | 65.08 / 31.54 / 14.77 |
| Pro 11 portrait | 377 × 269.67 | 276 | 67.5 / 32.75 / 15.38 |
| Air 13 landscape | 419.33 × 382 | 318.33 | 78.08 / 38.04 / 18.02 |
| Pro 13 landscape | 422.67 × 386 | 321.67 | 78.92 / 38.46 / 18.23 |
| Air 13 portrait | 472 × 321.67 | 371 | 91.25 / 44.63 / 21.31 |
| Pro 13 portrait | 476 × 325 | 375 | 92.25 / 45.13 / 21.56 |
| Compact reference 730×594 | 456 × 239 | 355 | 87.25 / 42.63 / 20.31 |
| Compact 1366×1024 | 709 × 669 | 608 | 150.5 / 74.25 / 36.13 |

Caveat: since 13-INCH LAYOUT the page lays out a 13-inch view smaller and scales it up (DV:5858–5861), but the test list feeds the raw
13-inch sizes in. The real 13-inch content areas are not pinned by any test; the build must add them.

**New frames at the references** (spec §3.1–3.2, x from the leading edge): FILL 0–28 · gap 2 · labels 30–52 (22 × 29, at y 0 and y 40.5) ·
gap 3 · cells from 55 · gap 3 · LOOP the last 43. Row 1 y 0–29, number strip y 30–39.5, row 2 y 40.5–69.5. FILL + gap + labels = 52,
the built FILL tile's width, so the strip and LOOP do not move.

**Cells as built** (`EuclideousFillV2CellView` FV:18–101, Equatable; mounted EP:5968):
- Looks FV:28–32: unlit `#26282D`; current bar `#30333A`; lit with FILL on `#2C2427` + 1 pt lane border; lit with FILL off = the unlit
  ground + the border; sounding = lane at 24 % + the border. These match spec §3.7.
- Inside FV:38–93: region tint lane 14 %; CHANCE skip a dashed outline (lane 60 %, 0.75 wide, dash 2/2) with plain notes; BREAK hatch;
  notes radius 0.75, fill notes lane at `0.35 + 0.65·vel/127`, plain notes `#8A909A` 38 %, LAND note lane 100 %; playhead 1 pt `#F2F4F7` 90 %;
  a number chip (12 tall, 6.5 pt) and a progress line **inside** the cell (FT:93–102) — both move to the new number strip.
- Cell radius is a literal 4 (FV:36–37); spec §3.5 says 3.5. Melodic note rows are at most 4 tall (FV:71–79); spec §3.6 says 3.
- DRUM cells: six rows (LAND, slots 1–4, DRUM; FP:238), hairlines 0.5 pt `#F2F4F7` 5 % (FV:61–69), note `max(2, 0.4 × row)` (PU:159–164).

**FILL tile** `fillV2FillTile` EP:5954–5966: lamp 11 × 11 beside "FILL" 7.5 pt heavy in a row; tap `edit(idx) { $0.fillOn = !on }`.
**LOOP** `EuclideousFillV2LoopTile` FV:353–371; tap cycles 4 → 8 → 16 (EP:5898–5900).

**Taps:** a cell tap is `self.edit(idx) { $0.fillBars = self.fillBarsToggled($0, i) }` (EP:5972) → `onEdit` RV:410–425, which records undo under
`gestureKey(...)` (RV:1028; `EuclideousEditGestures.gap = 0.5`, MD:5686). **Two cell taps on one lane less than 0.5 s apart are ONE undo
step today** (Contradictions 4). The slot tiles and the pop-up labels use `editStep(idx, true)`, which is always its own step.

**Prediction:** `euclideousFillRollBar` FP:58 (DRUM: `euclideousFillDrumRollBar` FP:239), called by `fillV2Entry` EP:5858–5876, which
predicts all `loop` bars of the cycle and memoises them in `EuclideousFillV2RollMemo` (FV:10–13, **one entry per lane**). The key
(`fillV2StaticKey` EP:5827–5857) folds every fill field, the walk generation, the pool and — last — the cycle start. So the notes are
recomputed when a setting changes and when the cycle moves, **not at each bar line** (the memo already holds the whole cycle), and never per
frame. It runs on the main thread inside a 30 fps `TimelineView` (EP:5799); only the current cell redraws per frame.
**Cost, measured:** 16 bars = 0.07 ms on the iMac (576 notes; the test's ceiling is 50 ms). Two rows are at most 32 predictions per recompute.

**The loop cycle and the current bar, for the display** (EP:5807–5812): `beat` = the page clock's un-swung host beat;
`barNow = max(0, floor(beat / beatsPerBar))`; `cycleStart = barNow / loop * loop`; in-bar progress from `euclideousRateBarProgress`
(`RateTile.swift:52`). **The engine has no cycle at all** — see (c).

**Control rows:** every control reads the one `line: EuclidLine` handed down `fillBlockV2 → fillV2Layers` (EP:5877–5952) and writes its
field by name through the page's generic `edit` / `editStep`. Exceptions that read `lines[lane]` themselves: the POOL pop-up
(EP:8262–8341) and the prediction (`laneKitLine(idx)`, EP:5864).
**Lane colour (V2 §5) as built:** only the steppers (RANKS, SWELL, ROLL, CHANCE) still take lane colour off their default (EP:6012–6023).
Segments use the one selected look `#DFE3EA` since STYLE PASS (FV:151–161); the toggles use the switch look (FV:340–343).

**VoiceOver as built:** cells "Fill bar N, on|off[, current][, fill plays|, skipped]" (FT:266–270); FILL "Fill, on|off";
LOOP "Fill loop, N bars"; segments "Speed, times two" (no "Fill"); toggles "Fill break, on"; steppers "Fill ranks, plus three";
DRUM ORDER "Fill order, run"; slot tiles "Fill drum 1, 50, D3" value on/off; LAND "Fill land, 49, C sharp 3" (FT:271–285, 322; PU:170–189).
UI tests tap `'Fill bar 2'`, `'Fill bar 4'`, `'Fill bar 8'` (`FourfoldScreenshotTests.swift:273–283`, `FourfoldGuideScreenshotTests.swift:109–112`).

## (c) The fill engine's entry

- **Plan:** rebuilt per lane per render window from the snapshot (RT:4144–4148), only if `fillRuns(isDrum:)` — FILL on, any bar lit, not neutral.
- **Is bar n a fill bar:** `EuclideousFillPlan.region(bar:)` FR:83–94 — the bit `n mod loop` of the 16-bit `armed` mask (built in place
  from `fillBars`, FR:71), then CHANCE. The bar is `floor(segStart / beatsPerBar)` (RT:2691), counted from host beat 0.
- **Loop cycle:** the engine has none. `c = floor(n / loop)` is new; it must floor for a negative bar (pre-roll), where the display clamps to 0.
- **CHANCE:** `euclideousFillChancePlays` FR:98–102, seeded by **(lane, absolute bar)** only, so it already differs per cycle. The draw is
  nested (a bar that plays at 25 % also plays at 50 %). A skipped bar returns no region: it plays as no fill and no LAND follows.
- **SHUFFLE:** `euclideousFillShuffle` FR:104–110, seeded by **(lane, absolute bar)**; it does not depend on which fill plays. The DRUM
  ORDER shuffle has its own draw from (lane, bar, slot), FR:336–340. Neither needs to change (spec §2.5).
- **LAND:** RT:2769–2778, on the first ×1 step of the next bar, by re-evaluating `region(bar: b − 1)` — no carried state. So LAND follows
  whichever fill bar b − 1 used as long as `region(bar:)` picks the fill from that bar's own cycle. DRUM lanes strike the kit snap's LAND
  note on its side (RT:5543–5547); the note and side stay shared, so the kit snap does not change.
- **Rejoin:** the step at the region's end belongs to ×1 and the lane re-seeds from the host grid (RT:2680; `testRejoinMatchesNoFill`).
- **No latch exists.** Every window re-derives the region from the snapshot. Today an edit — a setting, a bar, FILL off — takes effect
  within one render window, mid-region included (Contradictions 3).
- **Neutral** (MD:1252, 1315) is a whole-lane gate today (no plan is built). With two fills it must become a per-fill test inside
  `region(bar:)`, so one neutral fill does not silence the other.
- **Render-thread storage:** the snapshot holds whole lanes; the plan and region are fixed-size structs; bars and pool-lit are read in
  place into bit masks. A second set read the same way allocates nothing (by reading; `--alloc` will measure it).
- **Order of processing as built:** arm + CHANCE (FR:84–85) → timing (RT:2697–2721) → BREAK (RT:2723) → ORDER (RT:2725) → HITS (RT:4274)
  → content (RT:4485) → RANKS → NOTES (RT:5238–5341) or the DRUM pool pick (RT:5496–5526) → ROLL (RT:6063) → SWELL (RT:3402) → LAND.
  BREAK is applied early, not late as spec §2.3 lists it; the result is the same and nothing here needs it moved.
- **Display mirrors that build a plan** and so follow automatically once the plan reads both fills: the comet (DV:8842–8856), the step
  flash (FR:275; `EuclidLaneUI.swift:460, 578`), EP:3628.

## (d) DRUM lanes: where the per-fill fields are read

| Field | Engine | Tiles and pop-up | Bar cells |
|---|---|---|---|
| `fillPoolLit` | MD:1146 → FR:78 → the region (FR:92) → RT:2760, 5496, 5509, 5659 | slot tiles EP:5922–5926; pop-up rows EP:8266–8272, 8305 (`euclideousFillPoolToggle`, DV:15807) | FP:257, 288–291 |
| `fillDrumOrder` | MD:1130 → FR:75, 91 → RT:2761, 2763, 5509; in `fillDrumNeutral` MD:1252 | ORDER tile FV:228, EP:5918 | FP:303 |
| LAND on/off (`fillLand`) | MD:1280 → FR:74, 90 → RT:2770, 2778 | LAND tile EP:5927–5930; pop-up LAND row (`euclideousFillPoolToggle(row: 4)`) | FP:273, 281 |

Shared and unchanged: pool notes and sides and the LAND note and side are baked into the kit snap on the main thread (SB:581–585; SN:343–350)
and read at RT:5516–5517, 5544–5545. The kit is silent inside a region because the fill branch replaces the normal production (RT:5496 / 5527);
the counters are closed forms of the tick, so nothing needs advancing (`testTheKitIsSilentInsideAFillAndLinesUpAfter`).

## (e) Host parameters

No fill field is a host (AU) parameter (`FourfoldParam.swift:53–117`). None is added for fill 2.

## Contradictions between the spec and the code

1. **Lane copy, paste and compare (§1.7, test 15) do not exist.** The only clipboard is the riff's, and its controls are unreachable
   (EP:1789, 12114). APPLY TO ALL remains only for rhythm (EP:9000, 9007). Test 15 can cover the paths that exist.
2. **"Pure functions in Derivations.swift" (§2, §6).** The fill's pure functions live in `FillRegion.swift`; only the pool pick is in
   Derivations (`// MARK: - FILL POOL`, DV:15747). Plan: the new cycle and owner functions go in Derivations as written; the plan struct
   they serve stays where it is.
3. **Timing of edits (§2.7).** The engine has no "next region" rule and no memory of which fill is sounding. See DECIDE A.
4. **"One tap, one undo step" (§1.9, §3.5, test 10).** Cell taps coalesce inside 0.5 s today. See DECIDE B.
5. **A waiting cell (§3.6 against test 12).** §3.6 draws it "predicted for the cycle that holds the host beat"; test 12 says it equals
   "what the engine plays there on the next cycle". These differ whenever the bar's content depends on the absolute bar (SHUFFLE, a riff
   whose walk does not repeat every loop). See DECIDE C.
6. **Recompute "each bar line" (§3.10).** The built memo holds the whole cycle, so a bar line recomputes nothing. Kept as built.
7. **"Reads 1 after a load" (§1.8).** There is no load-only signal: `historyEpoch` also moves on every undo and redo (RV:1037–1044,
   called from RV:976, 1120, 1322, 1643). Resetting on it would flip the controls back to fill 1 at each undo. Plan: a new load-only counter.
8. **Lane colour (§4.2).** "V2 §5's rule is unchanged" — as built only the steppers still follow it. Kept as built, judged on the shown fill.
9. **VoiceOver prefixes (§5.4).** Built labels are not uniform ("Speed, …" against "Fill break, …"). Plan: drop a leading "Fill", then
   prefix "Fill N" — "Fill 2 speed, times four", "Fill 2 break, on", "Fill 2 drum 1, 50, D3".
10. **Creating fill 2 changes the document with no undo step (§1.5).** A lane whose `fill2` is a copy of fill 1 with no bars is not
    equal to one where it is nil, so a tap on "2" alone makes a scene read as edited and marks the lane changed for undo coalescing.
    It sounds identical. Built as written; reported.
11. **Values §3 replaces** (the spec wins, as §3 replaces V2 3.1–3.5): cell radius 4 → 3.5; number 6.5 pt in a 12-tall chip → 6 pt in a
    9.5-tall chip; "FILL" 7.5 pt beside the lamp → 6.5 pt under it; melodic note rows 4 → 3; DRUM note minimum 2 → 1.25.

## DECIDEs for Paul — all three decided 2026-12-20: the recommendation in each case

- **A — what "takes effect from the next region" should mean.** Recommended: a small per-lane memory of *which fill owns the bar now
  sounding*, set when its region starts and cleared when the bar ends or the transport jumps. It stops a swap mid-region and makes
  unlighting the sounding fill's cell rejoin at once (test 8). Edits to a *setting* of the sounding fill would still be heard at once, as
  today. The strict reading — every setting frozen for the length of the region — needs the whole settings set latched on the render
  thread and would change how FILL feels with one fill too. Either is new carried state on the render thread, which invariant 2 allows only
  by name; the FLAT latch and the GAPS counter (RT:944, 967) are the precedents. The roll cannot see the latch, so for the rest of that
  one bar it may show the other fill as playing.
- **B — cell taps and undo.** Recommended: make every cell tap, in both rows, its own undo step (`editStep(idx, true)`), so the spec's
  sentence is true. The alternative is "exactly as fill 1's are today": taps inside half a second undo together.
- **C — what a waiting cell draws.** Recommended: test 12's reading — the bar as the engine will play it on the **next** cycle, CHANCE
  taken as passed — because that is what "waiting" means and it can be checked against the engine.

## Build plan (the spec's order; one commit per green step)

1. **Findings** — this file.
2. **Model and pure functions (§1, §2; tests 1–8, 13–15 at the pure level).**
   - `struct EuclideousFill2: Codable, Equatable` (the per-fill fields of §1.2) and `var fill2: EuclideousFill2?` declared last on
     `EuclidLine`; the decode line; the SnapshotBuilder argument; the round-trip fixture.
   - One fixed-size resolved view of a fill's settings (bars and pool-lit as bit masks), built in place for fill 1 or fill 2, so the plan,
     the neutral tests and the prediction read one shape.
   - Derivations `// MARK: - FILL TWO`: `euclideousFillCycle(bar:loop:)` (floored) and `euclideousFillOwner(...)` → none / 1 / 2 (§2.2).
   - The editing pair the page will use: a lane **projected** onto a fill (fill 2's settings swapped into the built fields) and the
     write-back (per-fill fields into `fill2`, shared fields onto the lane). Creation (§1.5) is one pure function.
3. **Engine.** `EuclideousFillPlan` carries both settings sets; `region(bar:)` picks the owner by cycle, tests neutral per fill, then draws
   CHANCE at the owner's value; the owner memory of DECIDE A in the fill loop (RT:2693). Proof: golden and KEEP golden identical
   (no document has a fill 2), Release `--alloc` at zero with a new two-fill DRUM and MELODIC document, `PortsStressTests` extended from its own RNG stream.
4. **Roll row (§3; tests 9–12).** The layout function gains the labels, two cell rows, the hit rects and the number strip; the cell view
   loses its chip and progress line; a strip view; the memo holds both rows; the three predictions (owner, waiting, no fill).
5. **Controls (§4; tests 13–15).** `fillEdit` as page view state beside `kitTrimLit` (EP:1830), reset by a new load-only counter; the
   projected lane handed to every control and to the POOL pop-up; every write through the write-back.
6. **VoiceOver (§5)**, and the three UI tests that tap `'Fill bar N'`.

Checks before landing each engine or page slice: the reachable unit classes while iterating; once at the end the full suite, golden + KEEP,
Release `--alloc`, the FILL screenshot UI test on one iPad, and `FourfoldStackBudgetTests` (the lane struct grows; MD:5159 warns it once
nearly filled the extension's stack).

Not in the spec, found on the way: the manual's FILL pictures (`Docs/manual/fourfold-guide/img/card-fill-pool.jpg` and the guide's FILL
page) will be out of date after this ferry.
