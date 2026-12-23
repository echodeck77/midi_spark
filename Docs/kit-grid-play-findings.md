# KIT GRID PLAY — findings (ferry ratified by Paul 2026-12-12)

Branch `feature/kit-grid-play`, built on main c39799bc. Line numbers are as of that commit. The ferry text is the chat message of 2026-12-12; this file
is step (1) of its build order. Reproduction of (d): `KitGridPlayTests.testSameNoteRanksLightTogetherBeforeTheFerry` pins the OLD pitch-keyed
decision (`euclideousStackSounding(drumSecondPitch:)`): with 58 at ranks 2 and 4 and only rank 4 lit, a second-drum 58 reports BOTH cells sounding.

## Findings 0.1 (a)–(g)

**Prior ferries.**
- All four have landed: KIT CARD AND RANK ROLES, DRUM POOL + amendment 1 (merged via `feature/drum-riff`), DRUM KIT TAB, DRUM HOLD AND KIT TRIM.
- The ferry texts are NOT under `claude/`:
  - `Docs/ferry-drum-kit-tab.md` and `Docs/ferry-drum-hold-kit-trim.md` exist (copies are also in `_dear_claude_code/`).
  - KIT CARD AND RANK ROLES and DRUM POOL have only findings files (`Docs/kit-card-rank-roles-findings.md`, `Docs/drum-pool*-findings.md`) plus status-log entries. Their ferry texts are not in the repo.

**(a) The DRUM pass.**
- One builder: `euclideousDrumStackNoteRanked` (Derivations.swift:13323). It is `euclideousRowsResolve` over the lit ranks in rank order, with VOICES 1 and `roles:`/`repeats:`.
- `drumRole`/`drumRepeat` (Models.swift:1103–1104; decode at 2009–2010; accessors at 1432–1438) are read in these places:
  - The snapshot bake `kit.drumRoleWord/drumRepeatWord` (SnapshotBuilder.swift:593, Snapshot.swift:383–386).
  - The Router's second drum (Router.swift:4195) and FILL 2ND (Router.swift:5393).
  - The mute-roll ghost kit (Derivations.swift:8284).
  - The display note (Derivations.swift:13343).
  - The pop-up pass display (KitCardRows.swift:247).
  - The tile role bar and VoiceOver (EuclideousPage.swift:10972).
- They are written only by the pop-up's `euclideousDrumRanksPopupCellTap` (Derivations.swift:6311).

**(b) Writers of `drumPoolLit`.**
- There is ONE: `euclideousDrumToggleLit` (Derivations.swift:6297), plus decode (Models.swift:1994).
- Every UI path goes through that toggle:
  - KIT grid cell → `drumRankToggle` (EuclideousPage.swift:13235 → 11061).
  - RANKS tile → `drumRankToggle` (EuclideousPage.swift:10984).
  - The retired RANKS row → `drumRankToggle` (EuclideousPage.swift:11055).
  - The pop-up → `euclideousDrumRanksPopupCellTap` → the toggle.
- No bulk writer exists:
  - APPLY TO ALL was removed (Derivations.swift:13948).
  - LANE n links and templates write `drumPool` only (Derivations.swift:14322–14427); lit is "the lane's own".
  - No preset stores `drumPoolLit`; random mode and the lane lock don't touch it.
  - Undo restores the whole line.

**(c) The KIT grid.**
- The right-panel KIT grid is the STACK grid on a DRUM column: `stackCell` (EuclideousPage.swift:13176), drawn by `EuclideousStackCellView` (StackGridViews.swift:10).
- Looks:
  - Lit: lane fill at `restFillAlpha`, no border.
  - Unlit: #1F2127 with a 1.5 pt lane border at 35 %.
  - Sounding: fill 1, a 2 pt #F2F4F7 inner stroke and the glow.
- Frames are as built (stack grid layout); this ferry doesn't change them.

**(d) Sounding today, and the root cause.**
- Both the grid (EuclideousPage.swift:13207) and the RANKS tiles (EuclideousPage.swift:10961) call `euclideousStackSounding(…, drumSecondPitch: note)` (StackGrid.swift:160).
- That function marks a cell for ANY second-drum feed note whose PITCH equals the cell's kit note.
- **Root cause:** DRUM POOL amd 1 §1 keyed the look on pitch, because the feed's `rank` holds the ladder rung, not the kit rank. So every rank holding 58 lights whenever any 58 plays.
- Slice 1 reproduces it with a unit test (kit with 58 at ranks 2 and 4, only 4 lit → both report sounding).

**(e) The feed.**
- `NoteRollRecord.rank` holds the ladder rung (`rkSecond`, 0 on riff-IN lanes). No kit rank is carried.
- `secondDrum` is inferred in `rollNoteStruck` (Router.swift:2153).
- `secondDrumSlot` (the kit slot, Router.swift:4199) feeds only the trims.
- The record has 3 padding bytes at offset 17 (stride 24), so a `kitRank: UInt8` fits without changing the stride.

**(f) The ORDER row and the DELAY box.**
- ORDER row (`kitOrderRow`, EuclideousPage.swift:10992):
  - Chip at x 50, width 22 % of W; "+" 23×23, 6 after.
  - **The SHIFT badge (70 wide) already sits at the row's trailing edge**, at `row.width − 70`.
  - Free width after "+" ≈ 202 pt at 360.67 and ≈ 207 pt at 367.
- DELAY box: a vertical drag at 1 step per 16 pt, up raises, one undo step per drag (`kitBoxDrag`), range 0–15 (`swapApplyBox`), VoiceOver adjustable ±1. It has no double tap.

**(g) Duplicate notes.**
- The kit allows them. The KIT selector writes `pool[p] = nn` with no check (EuclideousPage.swift:10631), and some templates repeat a voice.
- Nothing de-duplicates between the lit ranks and the pass.
- The only same-pitch merge is `addPitch`'s per-bus merge within ONE hit (Router.swift:4777). Main (riff bus) and second (notes bus) never merge, so nothing needs removing.
  **Wrong, corrected 2026-12-23:** on a shared output `addPitch` also folds a second-drum note into the main drum's when the pitch is the same (§2.5, HIGHEST VELOCITY WINS). The sound is right; the kit cell that is the lane's own drum never lit, because the lights read the KIT part alone.

**Other differences from the ferry text (source wins, to report):**
- The VoiceOver values are "on"/"off" today, not "lit"/"unlit"/"sounding"; I'll add ", next to drop".
- The KIT trims are keyed per kit slot, so two ranks with the same note keep their own trims (§1.5 holds as built).
- The lane strip's `drumRole` (an `EuclideousDrumRole` ladder glyph) is a different thing and is untouched.

## Paul's decisions (2026-12-12, in plan mode)
- **§3.7 stays as built:** lit edits and MAX drops take effect at once. Test 9 checks note-off integrity on a mid-pass cap drop, not a delay.
- **SHIFT badge goes left of MAX,** 6 pt apart; MAX sits at the trailing edge.

