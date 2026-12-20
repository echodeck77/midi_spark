# FERRY: FILL TWO · AMENDMENT 1 — the raw text (Paul, 2026-12-20, pasted into Claude Code 2026-12-20)

Kept verbatim so the build can be audited against it. It amends `Docs/ferry-fill-two.md`. Findings and plan: `Docs/fill-two-amend-1-findings.md`.

---

FERRY: FILL TWO · AMENDMENT 1: the 1 and 2 labels become full-width row tabs in the build's selected-pill look, the edited row gets a frame joined to its tab, FILL moves above LOOP, and a bar tap also picks its row for editing

Ratified by Paul, 2026-12-20, in chat, from board C ("C · ROW TABS · 1 and 2 fill the left column, white when edited, its row lit behind · FILL moves above LOOP · a bar tap also picks its row") on the "Fourfold FILL · two fills" canvas (https://claude.ai/artifact/XfdgqF4suorXfDNy3jF9ct), with the board's "bar tap selects row" tweak on. Build on main, on top of FILL TWO (claude/ferry-fill-two.md) as built; Paul's iPad screenshot of 2026-12-20 shows it landed. This text amends FILL TWO: where they disagree, this text wins, and every section it doesn't name stands. The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Sizes are in pt at FILL TAB V2's reference (FILL content area about 360 × 231, roll row 69.5 tall); the canvas draws at 2×. Where source disagrees about an existing value, source wins; report each difference. Paul also makes changes directly in Claude Code, so what you find in source is the starting point.

Paul's aims, from chat and his screenshot: the built 1 and 2 buttons feel small, and it isn't obvious that they act as tabs for the controls below. With both fills at their defaults, switching changes nothing on the tab but a small grey tile, and grey isn't how the build marks a selection. So: the tabs take the whole left column, the edited one wears the same selected look as the tab strip and every selected control, its row is visibly the selected row, and touching a fill's bars is enough to start editing that fill. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text:
- FILL TWO 3.1 (columns), 3.3 (FILL), 3.4 (row labels) and 3.12 (LOOP): replaced by §1–§3.
- FILL TWO 3.5's "A cell tap never changes fillEdit", its SUMMARY's third bullet, test 10's "neither changes fillEdit", §7's third bullet and the Out of scope item "a bar tap that also switches the fill being edited": replaced by §4.
- FILL TWO 4.5: the fill being edited is now shown by its tab and its row's frame.
- FILL TWO 3.2 (rows), 3.5's cells and hit areas, 3.6–3.10, §1, §2, §4 otherwise and §5: stand.
MELODIC, DRUM and KIT (legacy) lanes alike.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The roll row as built for FILL TWO: the frames of the FILL tile, the 1 and 2 labels, both rows, the number strip and LOOP, at both references and every device layout.
(b) The build's selected look as the tab strip (POOL … MIX) and the selected segments on this tab draw it: fill, text colour, radius, and the theme tokens behind them in dark and light mode.
(c) Where a bar cell's tap is handled, and where fillEdit is written.
Names here come from earlier ferries; search for them, don't trust them. Ask only if something here contradicts the code. Do not guess; report.

0.2 No model, engine or session change: nothing here is saved. Hide, don't delete; report anything you delete.

Build order, committing at each green step: (1) the findings; (2) the frames (§1–§3) with tests 1–4; (3) the bar tap (§4) with tests 5–6; (4) VoiceOver (§5).

SUMMARY
- Roll row, leading to trailing: the tabs 1 and 2 (52 wide, one beside each row) · the two rows of cells with the number strip between them · FILL over LOOP (43 wide).
- The edited fill's tab is a white pill (the build's selected look); the other is a plain tile.
- A light frame runs from the edited tab along its whole row.
- A tap on a bar toggles that bar and also makes its row the edited fill.
- Nothing else on the tab changes.

§1 COLUMNS (replaces FILL TWO 3.1; the row stays 69.5 tall and full width)
1.1 Leading to trailing: the tabs 52 wide; sp3; the cells strip (the rest, about 259: unchanged in x and width); sp3; the right column 43 wide.
1.2 Rows are FILL TWO 3.2's: row 1 y 0–29, the number strip y 30–39.5, row 2 y 40.5–69.5.

§2 THE TABS (replaces FILL TWO 3.4)
2.1 Two buttons, each 52 × 29, one at row 1's y and one at row 2's, radius 5. "1" or "2" 14 pt heavy, line height 1; 3 below it a mark 11 × 2.5, radius 1.25; the pair centred in the tab.
2.2 Looks. Use the theme tokens 0.1(b) finds for the tab strip's selected pill and its text, so light mode follows; the values here are the dark theme's.
 - Editing (this fill is fillEdit): the selected pill's fill (#F2F4F7), digit in the selected pill's text colour (#16181C).
 - Not editing: the value tiles' fill (#2B2E35), digit #AAB0BA.
 Neither takes lane colour on the tile.
2.3 The mark:
 - The fill has at least one bar lit inside the loop: lane100.
 - While that fill's region is sounding: the digit's colour on the editing tab (#16181C), #F2F4F7 on the other.
 - No bars lit: no fill, a 0.5 pt inner stroke, #8A909A on the editing tab and #4A4D57 on the other.
2.4 A tap sets fillEdit, creating fill2 first if FILL TWO 1.5 applies. No undo step, no animation.
2.5 The row frame: one rounded rectangle behind the edited row, drawn under the tab, the cells and the number strip, taking no touches.
 - x from the tab's horizontal centre (26) to 1.5 past the cells strip's trailing edge; y from 1.5 above the row to 1.5 below it (32 tall); radius 6.
 - Fill: the selected pill's fill at 13%. A 0.75 pt inner stroke of the same colour at 34%.
 - It moves with fillEdit at once, with no animation.
 Report how it reads in light mode; if the pill's colour at those strengths doesn't show there, say so and propose the token, don't invent one.

§3 THE RIGHT COLUMN (replaces FILL TWO 3.3 and 3.12)
3.1 FILL: the value tiles' tile, 43 × 33.5, at y 0. The built lamp (on and off looks), sp3.5, "FILL" 7 pt heavy 0.08 em, in one line, centred as a group. Tap toggles fillOn, as built.
3.2 LOOP: the value tiles' tile, 43 × 33.5, at y 36. "LOOP" 5 pt heavy 0.14 em #AAB0BA over the value 8.5 pt heavy #F2F4F7, 1 apart, centred. Neutral in every state. A tap cycles 4 → 8 → 16 → 4, one undo step, as built.
3.3 Nothing remains in the leading column but the tabs: the narrow FILL tile goes (hide, don't delete).
3.4 If the roll row shrinks (FILL TWO 3.11), the tabs follow their rows' heights and FILL and LOOP share the right column equally, 2.5 apart. Report every layout.

§4 THE BAR TAP (replaces FILL TWO 3.5's rule)
4.1 A tap on a cell toggles that bar in its row's fill, as built, and also sets fillEdit to that row.
4.2 The bar toggle is one undo step, as built. The change of fillEdit is not part of it: undoing the tap restores the bar and leaves fillEdit where it is.
4.3 Hit areas, fill2's creation, and the timing of edits (FILL TWO 3.5, 1.5, 2.7) are unchanged.
4.4 If the grid supports drag-to-paint across cells today, a drag sets fillEdit once, at its first cell. If it doesn't, taps only.

§5 VOICEOVER (amends FILL TWO §5)
5.1 Tabs: buttons "Edit fill 1" and "Edit fill 2" with the selected trait, value "in use" when the fill has a bar lit (unchanged).
5.2 Cells: labels and values unchanged. A cell's activation also moves the selected trait to its row's tab; no extra announcement.
5.3 FILL and LOOP: as built, in their new frames. Order: tab 1, row 1's cells, tab 2, row 2's cells, FILL, LOOP, then the control rows.

§6 TESTS (macOS target)
1. Frames: tabs 52 × 29 at rows 1 and 2; the cells strip's x and width unchanged from FILL TWO; FILL 43 × 33.5 at y 0 and LOOP 43 × 33.5 at y 36; at both references; every frame inside the card at every device layout; 3.4's shrink.
2. Looks: the editing tab draws the tab strip's selected fill and text tokens; the other the tile fill; the mark's three states per 2.3 on each.
3. Row frame: present behind the edited row only, in 2.5's frame, under the tab, cells and number strip; it takes no touches (a tap on it between cells reaches nothing new).
4. Light mode: tabs and frame resolve from the same tokens; report a screenshot's worth of values.
5. Bar tap: a row 2 cell tap with fillEdit 1 toggles fill 2's bar and sets fillEdit 2, and the reverse; the control rows then show that fill.
6. Undo: undoing that tap restores the bar and leaves fillEdit; redo likewise.
7. Tab tap: sets fillEdit with no undo step and no change to any bar.
8. FILL toggles fillOn and LOOP cycles from their new frames; each as built.
9. Nothing saved changes: sessions and presets round-trip byte-for-byte against the build before this amendment; every factory preset matches its golden.
10. Existing tests pass, with FILL TWO's test 10 amended to expect fillEdit to follow the tapped row.

§7 ACCEPTANCE (check each against this text before calling it done)
- The roll row shows two wide tabs, 1 and 2, at the left of their rows; FILL sits above LOOP at the right; no narrow FILL tile remains.
- The edited fill's tab is a white pill like the selected tab in the tab strip, and a light frame runs from it along its row.
- Tapping a tab switches the controls to that fill; tapping any bar switches to that bar's fill as well as toggling the bar.
- Light mode shows the same relationships.
- The cells, the number strip, the control rows and everything the fills play are unchanged.
- Labels and values only.

§8 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md)
- The tabs are comfortable to hit and read at a glance as the switch for the controls below.
- The row frame is visible without fighting lit bars' lane-colour borders, in dark and light mode.
- Bar taps switching the edited fill feel natural when removing a bar from the other fill.
- FILL above LOOP is easy to find and hit at 33.5 tall.

§9 REPORT BACK (in your reply)
1. The findings (a)–(c), with file:line.
2. Every frame in the roll row at both references and every device layout.
3. The tokens used for the tabs and the frame, and how the frame reads in light mode.
4. What you hid, and anything you deleted.
5. Anything in this spec that contradicted the code.
6. Main's last commit.

Out of scope: any change to the control rows' looks (board C drew them from Paul's screenshot for context; they are not a spec); a cue for a freshly copied fill 2 that looks the same as fill 1; more than two fills; anything not named here. When done, update the status log and pending tasks and ship as usual.
