# KIT CARD AND RANK ROLES — findings (§0.1 a–g), 2026-12-10

Ferry: boards J ("KIT tab · J · lane card revision") + K ("RANKS pop-up · K"), ratified by Paul 2026-12-10.
Taken on main `f12142c7`, branch `feature/kit-card-rank-roles`, before any code change.
EP = `Fourfold/UI/EuclideousPage.swift`, DV = `Fourfold/Engine/Derivations.swift`, MD = `Fourfold/Engine/Models.swift`,
RV = `Fourfold/Shared/FourfoldRootView.swift`. Line numbers are as of `f12142c7`.

## Prerequisites
These have all landed on main, per `Docs/euclideous-status-log.md`:
- PLAY AS ROWS and amendments 1–3
- STACK RANKS GREY
- DRUM POOL and amendment 1
- DRUM SWAP and amendment 1
- DRUM COUNT and amendments 1 and 2
- DRUM SWAP VISUAL

## (a) Where the second-drum rows are
On a DRUM lane they sit on the KIT tab. The KIT tab is `.notes`; it's labelled KIT on drum lanes (`StackGrid.swift:239`).
EP:4506-4513 mounts `drumStackTabContent` (EP:10416) in place of `notesTabContent`. That function is DRUM POOL §3, 2026-12-05.

**Row heights.** They're set in the view, not in an Engine layout function:
- `natural = [48, 50, 42, 34, 30]`, total 204, for RANKS · SWAP · pattern · COUNT · ORDER (EP:10418).
- `VStack(spacing: 0)`: there are no gaps between rows.
- If the body is shorter than 204, every row scales by one factor `k`. Otherwise a Spacer takes the slack.
- No test pins these heights.

**Label column.**
- 50 (`EuclideousPoolTabMetrics.labelColumn`, DV:14102).
- The ORDER row uses `EuclideousPlayAsRowsLayout.labelW` = 55 (`PlayAsRowsUI.swift:11`).

**References.** Card body = card − 20 wide, card − 68 tall (`EuclideousLaneCardMetrics`, DV:5126).

| Reference | Card | Body | Spare at 204 |
|---|---|---|---|
| 1190 × 726 landscape | 380.67 × 301 | 360.67 × 233 | 29 |
| 814 × 1102 portrait | 387 × 301.67 | 367 × 233.67 | 29.67 |

### Each row as built

**RANKS** — `drumStackRanksRow` EP:10433, `drumRankCell` EP:10453. DRUM POOL §3.2, amendment 1 §1.6.
- "RANKS" in 10 pt medium monospaced, `FourfoldStyle.key` (#959BA6).
- 8 tiles, 6 apart, full row height (48), radius 10.
- Tile contents: rank number 7 pt, note 15 pt, name 8 pt.
- Lit: lane fill. Sounding: a 1.5 pt #F2F4F7 ring.
- 42 % when the second drum is off; still live.
- Widths: 33.58 (landscape) / 34.38 (portrait).

**SWAP / LAYER pills** — `swapPills` EP:10510. DRUM SWAP amendment 1 §3.
- In the label column: 44 × 19, radius 5, 3 apart.
- Lit: #EDEFF3 fill and a 5 × 5 lane-colour dot.

**HITS · OF · OFFSET · DELAY** — `swapBox` EP:10615. DRUM COUNT §3.3.
- Four equal boxes, 3 apart, 42 tall, radius 8, fill #1E2026, 1 pt #33363E border.
- Label 6.5 pt semibold #8A909A; value 15 pt heavy #F2F4F7.
- Widths: 75.4 / 77.

**Pattern** — `swapPatternRow` EP:10738. DRUM COUNT §3.4.
- Empty 50 pt label column; cells min(34, h) tall, 2 apart, radius 3.
- Lane colour:
  - SWAP: lane border + 22 % ring.
  - LAYER: lane 85 % fill + white border.
  - MISSES: dashed lane border.
- Playhead: 2 pt #F2F4F7.

**COUNT** — `countRow` EP:10658. DRUM COUNT §3.5–3.7 and amendments 1/2.
- Label: 9 pt, #8A909A.
- Units HITS 50 · MISSES 60 · PASSES 60, 24 tall, 4 apart, radius 7.
  - Selected: #EDEFF3 fill, #0D0F14 ink.
  - Unselected: 1 pt #2C2F36 border.
- Sub-toggles: max 20 tall, 3 apart, radius 6, 8.5 pt; lit #2A2D34 with a 1 pt lane border.
- Inert when the second drum is off.

**ORDER** — `notesChainRow(kind: .order)` EP:8167. DRUM POOL §3.4 / PLAY AS ROWS §A4.
- 28 tall in a 30 slot.
- Chips 23 tall, fill #24262C, "›" between them.
- The chip playing now gets a 1 pt lane outline.
- "+" is 23 × 23, dashed #3A3D44.
- 42 % unless the second drum is on and more than one rank is lit (EP:10428).

### Dead and other notes
Not mounted anywhere:
- Views: `swapRow` (EP:10493), `ladderRow`, `drumPoolRow`, `drumPoolSelectorRow`, `drumPoolOutRow`.
- Pure functions called only from tests: `euclideousSwapRowFrames` (DV:13739), `euclideousDrumRowHeights` (DV:13625), `euclideousDrumPoolRowHeights` (DV:13637).

`euclideousDrumKitCardLayout` (DV:14551) belongs to the KIT *editor* (the template and kit well). That's a different surface.

## (b) INNER and OUTER
**Added by** DRUM COUNT AMENDMENT 2, commit `29346b36` (2026-12-06). Fix `755e13e7` (2026-12-07) made a one-region pick count only that region's rests. The status log has no entry; the device-debt file has one (line 1288).

**What they do.** In the MISSES branch of `euclideousSwapSourcePicked`:
- A rest is INNER when it's strictly between the cycle's first and last hit.
- Everything else is OUTER: the lead-in and the tail. An empty pattern is all OUTER.
- The gate is `(missInner && isInner) || (missOuter && !isInner)`.
- OF counts only the chosen region's rests (`euclideousChainRegionMissesBefore`).

**Storage.**
- `swapMissInner` / `swapMissOuter: Bool?` (MD:920-921).
- Both nil means both on, which is every rest, the same as before the amendment.
- Decode MD:1834; snapshot `swapMissInner/Outer[4]`; baked in SnapshotBuilder:615.

**They combine** like FIRST · MID · LAST: `miss()` (EP:10699-10719).
- A tap toggles one of the two.
- Tapping the only lit one is ignored.
- If both would end up off, INNER is forced back on.
- They only respond while COUNT is MISSES.

## (c) The second-drum note at step s
**Router.** Router.swift:4204-4228, gated on swap active and at least one lit kit rank.
1. `srcTick = tick − DELAY`.
2. `euclideousSwapSourcePicked`, the backward lookup at the target tick, decides whether this tick is picked.
3. `s = euclideousDrumStackStep(srcTick:originTick:…)` (DV:13442).
4. `euclideousDrumStackNote(lit:pool:orderChain:shiftStart:driftOn:driftStep:lane:step: s)` (DV:13470).
5. The result goes to `layerSwapNote` (LAYER) or `hitSwapWholeNote` (SWAP).

**What s is.**
- A closed-form count of picked source ticks in [rhythm origin, srcTick).
- One per second-drum note; it resets at transport start and at a rhythm restart.
- Not stored: recounted at every target.
- It also counts picks that never sound: a CHANCE drop, the PLAY SWAP master off, ticks a FILL replaces.

**The note.**
- The lit kit ranks in RANK order go into `euclideousRowsResolve` with `roles: 0`, VOICES nil (= 1), and no SPREAD or BASS; the result is `pool[rank − 1]`. So on drum lanes AS ADDED gives the same order as UP.
- Roles are ignored, which is DRUM POOL 2.3.

**ORDER, SHIFT and DRIFT** (melodic semantics; `PlayAsRows.swift`).
- The ORDER chain's chip counts count second-drum notes (s); a chip change starts a new pass.
- SHIFT rotates each pass left by `(shiftStart + driftStep × passIndex) mod len`; it doesn't apply to SHUFFLE.
- DRIFT steps once per pass; SHUFFLE is reseeded per pass.
- Once s reaches 2048, the run block wraps.

**FILL's 2ND drum** (Router.swift:5389) is always step 0.

## (d) The pass builder and the role field
**Builder:** `euclideousRowsBuildPass` (`PlayAsRows.swift:109`), roles 2 bits per rank: 0 ONCE · 1 DOUBLE · 2 RETURN · 3 PEDAL.
1. The pedal is the first in-play rank with role 3.
2. Key order K.
3. Round 1: one group per non-pedal rank, DOUBLE = 2 copies.
4. Round 2: one [r] per RETURN, in K order.
5. BOUNCE mirrors the group list without its ends, never splitting a group.
6. The pedal goes before every group.
7. SHIFT, then DRIFT, unless SHUFFLE.

Buffers: the pass is a SIMD64 and the groups a SIMD32. REPEAT ×4's worst case (7 ranks × 4, a pedal and BOUNCE) is 60 entries, so both fit.

**Callers.**
- `euclideousRowsResolve` (`PlayAsRows.swift:185`), called by:
  - Router TUTTI (Router.swift:2361)
  - the notes layer (5212)
  - TIE look-ahead (5306)
  - gap stacks (6632)
  - the prediction twin `euclideousNotesHitPitches` (DV:10395)
  - the drum note (DV:13475)
- `euclideousRowsDisplayPass` (`PlayAsRowsUI.swift:171`): the PASS chips, with SHIFT and DRIFT off.
- Tests: `PlayAsRolesTests`, `PlayAsRowsEngineTests`, `PlayAsRowsAmendment1Tests`.

**The role field.**
- Storage: `EuclidLine.notesRankRoles: UInt16?` (MD:840).
- Enum: `EuclideousRankRole` (MD:2058).
- Decode: MD:1797.
- Resolver: `notesRankRolesResolved` (MD:1392) derives a role once from the retired count/second fields. Its comment says "nothing ⇒ PEDAL", but the code never produces PEDAL — a stale comment.
- `setNotesRankRole` (MD:1406) keeps one PEDAL per lane.
- Snapshot: the literal at SnapshotBuilder:532; the Router reads `L.notesRankRolesResolved` at Router:7103.
- Lock: `EuclideousLock.swift:132, 188, 213, 236, 262, 283`.
- Writer: only `euclideousRanksPopupCellTap` (DV:6249).
- Readers: the tile bar (EP:7921), the PASS pedal (EP:7978), the pop-up cells (EP:8017).

The pass is never stored: every call replays it from the melody origin.

## (e) The RANKS label and pop-up
**The "RANKS button" (C1.1)** is a *static label* on melodic lanes (`notesRanksButton` EP:7968): no tap, hidden from VoiceOver.
- A tap on a rank **tile** opens the pop-up (EP:7952).
- Tiles no longer toggle; the pop-up's cells do. That was the 2026-11-16 follow-up.

**The pop-up** is `notesRepeatPopupCard` (EP:7988).
- Presentation: a page-level overlay (EP:2062) over the lane's tab body, with a clear catcher to close it. State is `notesRepeatPopup: Int?` (EP:1236).
- Layout: `euclideousRepeatPopupLayout` (`PlayAsRowsUI.swift:61`).
  - Title 30.
  - Header and four role rows at 26 + 4.
  - Divider at 184; PASS at 188–214.
  - Columns `(cw − 80) / 8` from x 52.
  - Room inside: body − 12 = 221 / 221.67.
- Cells:
  - Selected: the lane fill (A1.1).
  - Unselected in a lit column: #24262C.
  - Unlit column: #1E2025, still tappable.
- Header: the rank number, lane colour when lit, #5A5E66 when unlit.
- PASS chips: 20 × 20, the lane colour at 0.2 fill and 0.85 ink. The pedal chip is #24262C / #AAB0BA.

**Undo.** Taps go `edit()` → `onEdit` → `gestureKey` (RV:391). Two taps on one lane within 0.5 s **merge into one undo step**.

**Drum lanes can't reach it.** EP:4509 mounts the drum card, and only `notesRankTile` opens the pop-up.

## (f) The boxes
`swapBox` EP:10615, `swapApplyBox` EP:10644.

| Box | Range | Notes |
|---|---|---|
| HITS | 1…OF | Clears `swapCustom`. |
| OF | 1…32 (default 7) | Then `swapClamp`. |
| OFFSET | 0…OF−1 | Clamps, doesn't wrap. It doesn't rotate a custom pattern (the pattern row's drag does). |
| DELAY | 0…15 | VoiceOver reads "n steps". |

**Gesture.** Vertical drag, `DragGesture(minimumDistance: 0)`, 1 step per 16 pt (truncated); up raises. No tap. VoiceOver adjusts by ±1.

**Undo.** `editStep(idx, !swapBoxDragWrote)` → `onEditStep` with `m.checkpoint` (RV:425-436). One undo step per drag.

**Note.** `.allowsHitTesting(on)` is applied *before* `.gesture` (EP:10627-10629). The boxes may still take drags while the second drum is off.

## (g) The rank bar and the sounding ring
**The rank bar** is `euclideousRankBarSegments(role:lit:width:)` (DV:6231).
- Constants: `EuclideousRankBarShape` (DV:6227).

  | Shape | Bars | Width each | Gap |
  |---|---|---|---|
  | ONCE | 1 | .40 | — |
  | PEDAL | 1 | .70 | — |
  | DOUBLE | 2 | .18 | 1.5 pt |
  | RETURN | 2 | .14 | .12 of tile width |

- An unlit tile draws the ONCE shape.
- Drawn 3 pt tall in `StackRankPalette.colour(rank)`, which is `stackRankColour` (`LaneStripBands.swift:305`).
- Only the melodic tiles draw it (`notesRankBar` EP:7960). DRUM tiles have none.

**Sounding.**
- Melodic tiles: an outer 1.5 pt #F2F4F7 ring and an inner 1 pt #0D0F14 ring (EP:7943-7950).
- DRUM tiles: only the 1.5 pt #F2F4F7 ring (EP:10464).
- Both come from `euclideousStackSounding` (`StackGrid.swift:158`), fed by `NoteRollLive` at 60/30 Hz and gated on the transport.
- On a DRUM lane it matches by the second drum's **pitch**, so duplicate kit notes light both tiles.

## Stale comments found
- EP:7902 says a tile tap toggles; it opens the pop-up.
- EP:7915 says the RANKS label is a button; it's a static label.
- EP:7929-7933 still describe §B4 dots.
- EP:8035 and `PlayAsRowsUI.swift:92` say unlit columns are "dead #131518"; they're #1E2025 and tappable.
- EP:7968 says #8A909A; the code uses #959BA6.
- MD:1391 says "nothing ⇒ PEDAL"; it never does.
- DV:7397 says OF counting is "UNCHANGED"; since `755e13e7` it counts one region.
