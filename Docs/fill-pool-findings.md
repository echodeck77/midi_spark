# FILL POOL — findings (§0.1 a–g), 2026-12-12

Ferry: "FERRY: FILL POOL" (board C, "Fourfold FILL · drums" canvas), ratified by Paul 2026-12-12. Taken on main `96744a08`, branch
`feature/fill-pool`, before any code change. Line numbers are as of `96744a08`.

Abbreviations: EP `Fourfold/UI/EuclideousPage.swift`, RT `Engine/Router.swift`, DV `Engine/Derivations.swift`, MD `Engine/Models.swift`,
FT `Engine/FillTabV2.swift`, FV `UI/FillTabV2Views.swift`, FR `Engine/FillRegion.swift`, FP `Engine/FillPreview.swift`, SN `Engine/Snapshot.swift`,
SB `Engine/SnapshotBuilder.swift`.

**Prerequisites.** All have landed on main: FILL · DRUMS, DRUM KIT TAB, DRUM VELOCITY TAB, VELOCITY TAB V2, the GATE tab, KIT CARD AND RANK ROLES, plus DRUM HOLD AND KIT TRIM (the kit-drum trim). Not found: any status-log entry named "VELOCITY TAB V2 amendment 1" (the later changes to that tab are VEL/GATE DEFAULTS, ONE WALK OPEN and VEL/GATE TAB LAST). `claude/ferry-fill-drums.md` and `claude/ferry-kit-card-roles.md` aren't in the repo; I worked from the code and the status log.

## Findings (§0.1)

### (a) The FILL tab on DRUM lanes
- Mount: `fillTabContent` EP:4552 → `fillBlockV2` EP:5737 → `fillV2Layers` EP:5794. Frames: `euclideousFillTabV2Layout` FT:37.
- DRUM branch EP:5830–5840: ORDER = `EuclideousFillDrumOrderTile` FV:130 (RUN ALT GAPS SHUF STUT; dimmed 42 % and inert under two lit drums, FV:153/160, `euclideousFillDrumOrderInert` FT:289). Row 3: DRUMS = `EuclideousFillDrumsToggleTile` FV:166 in `L.notes`; 3RD = `fillV2DrumThirdField` EP:10118 in `L.ranks`. Row 4: SWELL, ROLL, CHANCE (EP:5846–5848), BREAK EP:5849, LAND EP:5854–5859 (reads "+C♯3" when on).
- **The "•••".** The 3RD field reuses the main drum's one-line field (`drumField` EP:10038–10042): the number at 24 pt heavy, 7 pt gap, the name at 13 pt bold. It sits in an `HStack(spacing: 1)` with two chevrons that each take an equal third (EP:10123–10130). At the landscape reference the tile is 178.08 wide, so the field gets (178.08 − 6 − 2) ÷ 3 = 56.7 pt. "49" needs about 29.7, "C♯3" about 24.1, plus 7: 60.8. The name fits its share, the number doesn't, and a two-digit number can't shorten, so SwiftUI draws it as an ellipsis; at 24 pt heavy that is the "•••". It happens with any three-character name (every sharp, the default 49 included) on cards under about 190 pt per half row: both references and the 11-inch iPads; a 13-inch card (207 pt) fits. This is from the code and arithmetic, not reproduced on a device.
- Frames as built. Rows are 36 tall at y 73.5 · 114 · 154.5 · 195 in every layout (every content area is at least 233 tall; the layout needs 231).

| | landscape ref 360.67 × 233 | portrait ref 367 × 233.67 |
|---|---|---|
| column | 86.79 | 88.38 |
| DRUMS (row 3) | x 0, 178.08; three toggles 55.36 × 19 | x 0, 181.25; 56.42 × 19 |
| 3RD (row 3) | x 182.58, 178.08 | x 185.75, 181.25 |
| SWELL · ROLL · CHANCE | x 0 · 91.29 · 182.58, 86.79 each | x 0 · 92.88 · 185.75, 88.38 each |
| BREAK · LAND | x 273.88 · 318.52, 42.15 each | x 278.63 · 324.06, 42.94 each |

  Other layouts (content widths 367.33, 377, 419.33, 422.67, 456, 472, 476, 709): the same formula, column = (W − 13.5) ÷ 4; nothing shrinks.

### (b) The fill engine on DRUM lanes
- Plan and region: `EuclideousFillPlan` FR:44 (armed by `fillRuns(isDrum:)` MD:1199, `fillDrumNeutral` MD:1196), built at RT:4036–4038. The fill loop sets per-slot scalars at RT:2671–2676 and the LAND flag at RT:2680–2687.
- The pick: `euclideousFillDrumPick` FR:311, lit order THIRD, SECOND, MAIN. Branches: RUN lit[⌊k·n/N⌋] · ALT lit[k mod n] · GAPS a rhythm hit plays the last lit drum, the rest cycle the others · SHUFFLE lit[⌊r·n⌋], r from `euclideousFillDrumShuffleDraw` FR:328 (its own per-slot draw of lane, bar, slot) · STUTTER lit[0]. One lit drum plays every slot.
- Notes, RT:5379–5399: MAIN → `drumNote`, DRUM part; 3RD → `fillThird`, DRUM part; 2ND → the kit's pass at **step 0** (`euclideousDrumStackNoteRanked(… step: 0)` RT:5393), KIT part. So 2ND always plays the first note of the kit's pass, whatever ranks the kit is walking, and is silent when no kit rank is lit.
- GAPS's non-hit counter is a per-lane running count reset per bar (RT:885, 5383, 5397).
- The melodic ORDER (`fillOrder`) is still read on DRUM lanes (FR:70, RT:2638): a lane that stored REV or BOUNCE before the session became DRUM has its fill steps remapped by a control it can no longer see.

### (c) Velocity and gate for fill notes
- Velocity, RT:5388–5394: MAIN and 3RD take the DRUM walk (`euclideousDrumWalkVels` RT:519) × the DRUM part's MIX VEL ÷ 127 (`euclideousDrumMixScaled` DV:15010). 2ND takes the KIT walk **plus the trim of the kit slot it read** (`euclideousKitTrimmedVelocity` DV:14276), × the KIT part's MIX VEL ÷ 127. All at rank 0, so no ladder.
- HIT count: the walk's HIT ordinal is the lane pattern's hits up to the fill's content step (RT:4381–4386, closed form). Fill strikes on rests don't add to it.
- SWELL multiplies every note of the slot in `strikeChord` (RT:3300, factor set at RT:2654). ROLL adds ratchet strikes (RT:5924).
- LAND as built: the rejoin step is forced to strike even on a rest (RT:2685, 4164), every note of that hit is × 1.3 (RT:2683), and the third drum is added on the DRUM part at the main drum's velocity (RT:5412). So it is the DRUM walk × 1.3, not an ACCENT value. LAND's gate × 2 (RT:2684) only reaches an ALT GATE hit now.
- Gate: DRUM-part notes take the DRUM gate walk, KIT-part notes the KIT gate walk (`euclideousGateLenBeats` RT:440, read at RT:4421–4422, applied in `gateBeatsOf` RT:4856), floored at MIN NOTE.

### (d) Routing and muting
- Parts: `addPitch(… notesLayer:)` RT:4769 files a note under the DRUM part (bus 2·lane) or the KIT part (2·lane + 1). Outputs: `partOut` RT:691 from `riffOutMask` / `notesOutMask`. PLAY DRUM = `riffOn` × the DRUM master (RT:6972); PLAY KIT = `notesOn` × the KIT master (RT:6979). Part solo RT:4760; MUTE tab per output RT:2223; NUDGE per part RT:5514–5516.
- Same-pitch rule (RT:4777–4803): a pitch repeated on one part sounds once at the louder velocity; a KIT-part pitch the DRUM part also strikes leaves only on outputs the DRUM part doesn't use.
- **PLAY KIT's lamp and its gate differ.** The button reads on only when `swapOn && notesOn` (EP:3889); turning it off writes `notesOn = false` (EP:3780). FILL 2ND is gated by `notesOn` alone. A fresh DRUM lane has `notesOn` true and `swapOn` false, so its lamp reads off while FILL 2ND sounds.

### (e) Templates and the KIT tab's selector
- Effective templates: `euclideousDrumEffectiveTemplate` DV:14230 and `euclideousDrumEffectiveKitTemplate` DV:14285 (following the leader and LANE n). Names `euclideousDrumTemplateName` DV:14172. Note list `euclideousDrumTemplateNotes` KitTemplates.swift:219 (nil = ALL NOTES). Off-template `euclideousDrumNoteOffTemplate` DV:13655. Page helpers EP:905–911.
- Selector, `kitNoteCellBody` EP:10483: chevron steps `euclideousDrumStepInSet` DV:13649 (clamped, snaps by direction); hold repeats after 400 ms every 80 ms (EP:10506–10508); vertical drag `euclideousDrumScrubNote` DV:13635 at **12 pt per note**; stopped audition `onKitAudition` (EP:10413), which plays on **both** parts' outputs (RT:2403); off-template look `drumNoteStack` EP:10609 (#6E7480, #55565C, dashed line). **No double-tap** on the note selector (only the trim has one). A touch also starts the DRUM HOLD preview (EP:10503).

### (f) The RANKS pop-up
- State `notesRepeatPopup` EP:1235; opened by `ranksPopupButton` EP:8041; mounted as a page overlay EP:2081–2083 over a clear full-page catcher that closes it. Card `notesRepeatPopupCard` EP:8069.
- Frame: the whole card body, x = card + 10, y = card + 58, 360.67 × 233 / 367 × 233.67 (EP:8073–8076, 8117). Padding 6, radius 12, fill `FourfoldStyle.card`, 1 pt #33363D, **no shadow**. Closes on ✕ (EP:8090) or a tap outside. It covers its own RANKS button, so "RANKS again" can't be tapped. Each tap is one undo step (`editStep(lane, true)` EP:8151).

### (g) The kit's pass position and counters in a fill
- The pass position is closed form: `euclideousDrumKitStep` (DrumKitPhrase.swift, called RT:4192) counts picks from the KIT origin to the source tick on the lane's own pattern. Nothing is stored between hits.
- Inside a region the fill branch replaces the lane's production (RT:5379), so the kit's swap, layer, ON picks and DELAY targets don't sound. After the region the lane rejoins the host grid (RT:2624), so the count is what it would be with FILL off. 2.7's added requirement already holds; test 8 will prove it.

## What contradicts the spec

1. **Lit look (3.3).** "V2's selected look" is no longer lane20 with a lane100 border: STYLE PASS 1 made every V2 selection #DFE3EA with dark ink (FV:68–71). I'll build the new tiles to the spec's own values (lane20, 1 pt lane100, #F2F4F7 / #C9CDD5), which matches the KIT card's lit rank tiles. ORDER's segments keep the built look, so ORDER's non-RUN selections carry no lane colour.
2. **PLAY KIT (2.4, test 6).** See (d). **Paul's answer: follow the lamp.** KIT-source slots and a KIT LAND sound only while PLAY KIT reads on (`swapOn && notesOn`, and the KIT master). A fresh DRUM lane's default fill is therefore silent until PLAY KIT is tapped on, so §8's "with the defaults, RUN plays toms" holds only with PLAY KIT on.
3. **LAND (2.6).** As built LAND forces the lane's drum on a rest and boosts the hit × 1.3. **Paul's answer: pattern only.** On DRUM lanes the LAND note always sounds; the lane's drum sounds only where its pattern has a hit, at its normal velocity, with no forced strike and no boost. MELODIC lanes keep LAND as built.
4. **Kit trim (2.5).** The built FILL 2ND path applies a kit trim; pool notes won't.
5. **Drag (4.4).** The KIT selector scrubs at 12 pt per note; the pop-up will use the spec's 16.
6. **Double-tap (4.4).** New: the KIT note selector has none.
7. **Audition (4.4).** As built it sounds on both outputs, not only the row's source's. Kept as built.
8. **ACCENT (2.5).** The slider is labelled MAX since VEL/GATE DEFAULTS (fields `drumVelAccent` / `kitVelAccent`).
9. **Pop-up (4.1).** The RANKS pop-up has no shadow; I'll use the page's other pop-ups' (black 50 %, radius 20, y 8; EP:8883). It covers the POOL button, so "POOL again" is built as a toggle but can't be reached by touch.
10. **Neutral (1.4).** With ORDER GAPS and HITS KEEP the plan doesn't arm, so neutral is exactly no fill, velocity and gate included.
11. **Hidden melodic ORDER.** On DRUM lanes I'll read the fill's step order as forward, so 2.2's "forward step i" holds. A DRUM lane with a stored REV or BOUNCE changes.

## Decided by Paul (2026-12-12, in chat, before the build)
- LAND on DRUM lanes: pattern only (no forced drum, no × 1.3).
- KIT-source fill drums follow the PLAY KIT lamp (`swapOn && notesOn`).
