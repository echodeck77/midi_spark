# DRUM POOL AMENDMENT 1 — findings (code map before any edit)

Ratified Paul 2026-12-06 from a screen recording of the `feature/drum-riff` build (4 DRUM lanes; lane 2 LAYER; lanes 1/3/4 no second drum). Amends DRUM POOL. Fourfold only; same branch. Audited against the raw ferry text.

## (a) A DRUM column's cell state on the STACK grid — `stackCell` (`EuclideousPage.swift:11717`)
- **Lit** (`on`, `:11730`): `isDrum ? drumPoolLitResolved(lane)[r-1] : euclideousStackCellIsOn(...)`. Already `drumPoolLit` ONLY — the melodic selection / ORDER chain / ranks-pop-up roles / riff / ladder / MODE do NOT reach a drum column's `on`. (§1.1 already holds for `on`.)
- **Sounding** (`:11739`): `euclideousStackSounding(notesPart: rollLive.model.parts[2·lane+1], riffPart: [] — gated off for drum by `stackPlays = … && laneModeResolved != .drum`, rank: r)`. **THE BUG (§1.2):** it matches the feed's `rank`, which for the drum second drum = `rkSecond` (the SWAP-range ladder RUNG, default 3–6), NOT the lit pool rank. So lane 2 lights ranks 3–6 (the rungs) while the stack actually plays note 56 = pool rank 7.
- Arrow gated `!isDrum` (`:11749`), TOP rows inert (`drumInertTop`) — §4.3/§4.4 already hold.
- **RANKS row** on the STACK tab — `drumStackRanksRow` (`EuclideousPage.swift:~9790`): lit = `drumPoolLitResolved` only (good); **no sounding ring drawn yet** — §1.6/§3.2 want the second-drum sounding ring.

## (b) Writers of `drumPoolLit` / the melodic stack selection
- The ONLY writer of `drumPoolLit` is `drumRankToggle` (`EuclideousPage.swift:9814`), called from the RANKS-tab tap and the STACK-grid drum-cell tap — user taps only.
- The MODE POOL row/selector do NOT write `drumPoolLit` or `litOrder`: `drumPoolPick` sets the view-state `drumPoolPicked` (no undo, not saved); the selector's `writeNote` sets `drumNote`/`drumPool` only. **So a pool edit cannot change lit state.**
- Therefore the recording's lane-3 change is the SOUNDING look, not lit. A lane with no second drum (`swapActiveLane`/`swapOn` false) emits nothing on the notes part (the second-drum emit is gated on `swapActiveLane`, `Router.swift:4049`; the melodic riff/notes gathers are `!kitLane`-skipped and `euclideousNotesLayerIsOn` is false on a drum lane, `Router.swift:2212`/`:4151`). Once sounding is gated to real second-drum records, a no-second-drum column is static.
- §1.4 "remove the MODE write" ⇒ nothing to remove (confirmed); the sounding gate (§1.2) is the fix.

## (c) The note feed (`NoteRollRing` → `rollLive.model.parts`)
- `NoteRollRecord` (`NoteRollRing.swift:14`): `part` = 2·lane + (notes?1:0); `rank` = `euclideousStrikeRank` (the ladder RUNG for the drum second drum, `Router.swift:2066/2071/2127`); `flags` with `secondDrumFlag` 0x40 (`:26`); `isSecondDrum` (`:30`). `NoteRollNote` (`:90`) has `rank` + `secondDrum`.
- **The pool rank is NOT in the feed — only the rung.** §1.2's escape applies: add the pool rank to the feed event. Velocity uses `euclideousStrikeRank` at emit (`:2158`), independent of the feed's display `rank`, so recording a separate pool-rank value is safe.

## (d) The strip's bottom-row chips — `drawDrumLaneStrip` (`LaneStripBandPainter.swift:342`)
- `let t = d.hits[i].swapChip ?? d.hits[i].drumChip` — the MAIN drum's note (`drumChip`, from DRUM PITCH READOUTS slice 2) draws under every sounding main-hit cell. §3 wants ONLY `swapChip` (the second drum, "+56"/"56"); the main drum's note must not appear in the bottom row. The top-row rung chips (DRUM RIFF §4.1) are separate and unchanged (§3.3).

## (e) The OUT row — `drumPoolOutRow` (`EuclideousPage.swift:~9690`)
- Fixed content: `"OUT"`(labelColumn 50) + `"DRUM"`(46) + `partOutputToggles` (4×`partOutputDisc`, art `EuclideousPartOutDiscArt(diameter:28)`, HStack spacing 4, + a trailing `Spacer`) + `"STACK"`(52) + `partOutputToggles`(…). Fixed ≈ 50+46+124+52+124 = 396 + two expanding Spacers, vs a card content width ≈ 360 ⇒ overflow: "OUT" clipped to "T" at the leading edge, STACK's D clipped at the trailing edge. The disc art is fixed 28, so the current row can't shrink.

## Root cause of the two grid faults
1. Lane 2 lights the wrong ranks — sounding matches the feed `rank` = the second drum's SWAP-range RUNG (3–6), not the lit POOL rank (7). Fix: carry the pool rank in the feed; match it, filtered to `isSecondDrum`.
2. Lane 3 (no second drum) "changes" — the sounding look (not lit; no MODE writer of `drumPoolLit`). A no-second-drum lane emits no second-drum records; gating sounding to `isSecondDrum` records keeps the column static (only `drumPoolLit` lit).

## Contradictions / notes
- §2.2's 32-px token floor may still overflow a ~360-px card with 8 tokens + two labels; I'll shrink to the real fit and report the numbers (honouring "never clip").
- §1.1's "lit from drumPoolLit only" already holds for the grid `on`; the fault was entirely the sounding look.
