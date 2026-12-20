# SEQ v2, consolidated: an editor over the lanes and a SEQ tab for playing

Written by Claude Code, 19 Dec 2026. **This is the build contract.** Dev builds only, same flag (`fourfoldScenesEnabled`); a release build behaves exactly as today.

It is made from, in rising order of authority:
1. the ferry, `Docs/ferry-seq-v2.md`;
2. amendment 1, `Docs/ferry-seq-v2-amend-1.md`;
3. Paul's decisions D1–D11 (`Docs/ferry-seq-v2-reply.md`) and D12–D17 (`Docs/ferry-seq-v2-amend-1-reply.md`);
4. the source: real frames win over drawn ones, and text never shrinks.

A rule marked **(reading)** is Claude Code's, not yet confirmed by Paul.

**Review, 20 Dec 2026 (after landing):** an adversarial review found and fixed faults in undo around previews and takes, END and HOLD when the playing row is cut short, and several looks; see the status log. Four readings came out of it: arming REC releases HOLD; a take ended by a stop leaves the scene sounding in place; REC is dimmed while a preview shows or its copy is on its way back; and a take, or BUILD, plus its first load can be two undo steps (D15).

**Correction, 20 Dec 2026:** the summary and 1.5 say lanes are muted "from their own lane cards". The switch 1.5 means is the lane PLAY on the MIX panel (`enabled`), the only one kept through a load. The lane cards carry PLAY RIFF and PLAY STACK, which are scene fields: every row start rewrites them. The SEQ MODE ferry (`Docs/ferry-seq-mode.md`, §5) replaces 1.5; see `Docs/ferry-seq-mode-reply.md`.

**As built, one rule here changed:** §3.2 and ferry 2 had undo and redo dimmed whenever the picker is open. A row is selected most of the time in the editor, so they are dimmed only while a preview shows or REC is armed.

## Summary
- Two surfaces. The **editor**, a page over the four lane cards, is where a sequence is built. The **SEQ tab** is where it is played.
- A sequence is sixteen rows in fixed places. A row is a scene, a length of 1–64 bars, and where to go next.
- Scenes are assigned from the SCENES tab, which becomes a picker while a row is selected.
- **REC** is on the SCENES tab. A take records scene changes as rows and plays itself back.
- Lanes are muted from their own lane cards (the PLAY switch). Nothing new is built for mutes.

---

## §1 Engine

**1.1 Bars.** A row's bars is any whole number 1–64. Stored values decode unchanged; anything else reads as 4. The walk's stored lead-in and cycle hold for any lengths.

**1.2 Names.** A row whose next is itself is a **LOOP** row (D5): it loads once and never ends. **HOLD** is the latch in 1.3 only.

**1.3 HOLD.** A runtime latch: not saved, not an undo step.
- While on, when the playing row reaches the end of a pass it loads again and does not go to its next. A LOOP row under HOLD also loads again at each pass end, counted from the bar it started on.
- Released, the row finishes its current pass and the walk carries on from it.
- It stays on until turned off, skip is pressed, a session or preset loads, or random mode, lock mode or Compact is entered (D10).
- A waiting jump wins over HOLD; HOLD then holds the row jumped to.

**1.4 Jumps.** One waiting jump at a time, as built, with these additions.
- **When it lands** is BAR or END, a saved setting (default BAR; not an undo step).
  - BAR: the next bar line.
  - END: the bar line where the playing row ends. On a LOOP row, or with HOLD on, the end of its current pass. With no row playing, the next bar line.
  - An END jump follows its row: if the row's bars are edited while it waits, its line moves with the row's end.
  - Too late for its line (inside the 60 ms margin): BAR takes the line after; END takes the end of the row that then begins **(reading)**.
- **A pad tap** sets a jump to that row, by BAR | END. The same pad again cancels; another pad replaces. A tap on the playing pad jumps to itself: under BAR the row restarts on the next bar line, under END it plays once more.
- **Skip** sets a jump by BAR | END and turns HOLD off. Its target is the row's next when that is another row; otherwise the following playable row **(reading)**.
- **Play from here** (editor) sets a jump to the selected row on the next bar line, always BAR. It ends a preview without setting it.
- **With SEQ off**, a pad tap or play from here turns SEQ on with the walk starting from that row on the next bar line.
- **All jumps need the host playing** (D9). A row that is empty, or whose scene slot is empty, takes no jump.
- Stop, loop, seek, SEQ off, random mode and lock mode cancel a waiting jump, as built.
- No jump is an undo step.

**1.5 Lane mutes (D1).** A live lane mute is the lane's existing PLAY switch. It is not a scene field, so it survives every load, row change, REVERT and capture. Nothing is built.

**1.6 Starting the sequence by hand (D15).** When SEQ is turned on by run, BUILD, play from here, a pad, or the end of a take, the first load that follows is one undo step, as a hand-tapped scene is. Every later row change is as built (no step).

**1.7 Insert and remove.**
- **Insert** at row n puts an empty row there and moves row n and those below down one. It needs row 16 empty; the empty row 16 is pushed off.
- **Remove** row n deletes it and moves those below up one, leaving row 16 empty. It acts on an empty row too.
- Every next follows the row it pointed at. A next that pointed at a removed row (or at the row 16 pushed off) becomes none.
- The playing row, a waiting jump and HOLD move with their rows. Removing the playing row: the row that takes its place starts on the next bar line.
- One undo step each. Undo and redo move the playing row, jump and HOLD back the same way.
- Insert, remove and their undo go through ONE audio-unit command, never through the plain edit rule.

**1.8 Recording a take.** Runtime state in the audio unit (D2). Only scene changes are recorded.

*Arming.* REC on the SCENES tab or on the empty SEQ tab arms it. **Arming opens the editor at once** (Paul, 20 Dec 2026), so the take is seen being written; it stays open when the take ends.
- While armed the sequence does not run, and run reads off. The saved SEQ switch is not written until the take ends.
- Scene taps land on bar lines whatever NOW | BAR says, and each starts as a row does (D3): the lanes count from the landing bar and, under RESTART, the chords restart. Each is still one undo step, as today.
- Undo and redo are dimmed **(reading)**.
- Arming while stopped is allowed; the take then starts after play.

*The take starts* on the first of these:
- With a captured, unedited scene playing: the next bar line after arming. That scene starts again on that line as a row does (D12) and is row 1. This restart is not an undo step.
- With an edited scene (D13), or no active scene: the bar line where the first tapped scene lands. That scene is row 1.
- Arming and disarming before the take starts changes nothing.

*While it runs.*
- Each scene that lands closes the row being written, with bars = the whole bars since it began (1–64; longer stays 64), and begins the next row. A repeat tap of the playing scene does the same (D16).
- When a scene lands while row 16 is being written, row 16 closes and the take is **full**: further changes play and are not recorded. REC stays armed.

*The take ends* when REC is tapped, the transport stops, the host loops or seeks (D11), or random mode, lock mode or Compact is entered (D10). Closing the editor does not end it. All of these disarm REC.
- The row being written is closed the same way, rounded up to a whole bar. Every row's next is none.
- **If no tapped scene landed during it, nothing changes** (D14, D11): the sequence and SEQ are as they were.
- Otherwise the sixteen rows are replaced by the take, in one write and one undo step that restores the sequence and the SEQ switch as they were. SEQ turns on. If the host is playing, the walk starts from row 1 on the next bar line (1.6 applies).
- A session or preset load discards a take. It is never written into what loads.
- A take runs and ends with the window closed. Its undo step is recorded when the page next looks, if that page still holds its history.

**1.9 Commands.** Run, HOLD, skip, jump to row n, BAR | END, play from row n, insert, remove and REC are one set of commands in the audio unit, each with one state the page reads back. No host parameters yet (D7).

**1.10 Unchanged.** The walk, origins, row-start loads, priority, pauses, the preview copy and its landing, and the audio unit owning the schedule.

---

## §2 The editor

Real frame: the lane cards' block, 769.3 × 610 at the landscape reference. Layout comes from one function of any size.

**2.1 Opening and closing.**
- Opened by EDIT on the SEQ tab. It covers the lane cards as HARMONY does (D6): the lane tab strip stays visible, and a tap on it closes the editor. One overlay at a time.
- Closed by its back arrow. Random mode, lock mode and Compact close it (D10).
- Opening it shows the SCENES tab in the bottom-right panel. Closing it shows SEQ, unless REC is armed, when SCENES stays **(reading)**.
- The riff / STACK panel and the bottom-right panel stay live. The engine keeps running underneath.
- Its state (open, selected row, next-pick mode) is page-level, so a second surface can share it.

**2.2 Layout.** Padding 12; line one 44 tall; 10; the row line 44 tall; 10; the rows: two columns 8 apart, eight rows each, 6 apart, sharing the height. Rows 1–8 left, 9–16 right. A row never moves.

**2.3 Line one,** 8 apart: back (44); "SEQ"; run (60), which is the SEQ switch; the ribbon taking the rest.

**2.4 Ribbon.** One block per filled row, in row order, 3 apart, widths in proportion to bars, never under 16.
- A block shows its row number and, where it fits, its jump ("↩3") or "∞" for a LOOP row. The mark is left out of a block too narrow for it.
- Playing: the selected look with a 3 pt ink bar growing along its bottom. Selected: a 2 pt inner ring.
- A tap selects the row.

**2.5 Row line,** 6 apart: ROW chip (76); play from here (52); a gap; the bars group as one tile (÷2 46, minus 44, the value 78, plus 44, ×2 46); next (92); a gap; insert (48); remove (48); clear (48). The two gaps share the spare width.
- Every control keeps its place.
- No row selected: the chip reads "ROW" and the line is dimmed.
- A row selected: the chip reads "ROW 5" in the selected look.
- On an empty row, play, bars, next and clear are dimmed. Insert is dimmed when row 16 is filled. Play from here is also dimmed while the host is stopped, and on a row whose scene slot is empty.

**2.6 Bars.** Minus and plus step by one and repeat while held. ÷2 halves, rounded half up, never under 1. ×2 doubles, never over 64. Each press is one undo step; a held run is one step.

**2.7 A filled row,** left to right: its number (34 wide, muted); a block (ground colour, radius 6, padding 7 × 9) holding a 4 × 4 map of the scene slots with the row's slot lit, then the scene's large thumbnail (104 wide); the bars as a number, 22 pt heavy, with "BAR" in the smallest label size; at the right its next: nothing for the following row, "→ 3" for a jump, "LOOP" for itself. An empty row: no fill, 1 pt inner stroke, its number only.

**2.8 Row states.** Playing: the selected look with a 3 pt ink progress bar. Selected: a 2 pt inner ring (ink on the playing row). Tap a row to select it; tap it again to deselect.

**2.9 Next.** Pressing next puts the other rows in a 2 pt dashed inner outline. Tap a row to set next to it; the following row sets none; the selected row sets LOOP. Pressing next again cancels.

**2.10 Clear** empties the selected row and sets to none any next that pointed at it. **Insert** and **remove** are 1.7. After either, the same row number stays selected.

**2.11 While REC is armed** the editor shows the take: its rows as they fill, the row being written with a 2 pt red ring and its bars counting up. Run, the row line, row selection and the ribbon's taps are dimmed and do nothing.

**2.12 Undo.** Each change to a row's scene, bars or next, each clear, insert, remove, BUILD and take is one undo step. Selection, pick modes and previews are view state.

---

## §3 The SCENES tab

Unchanged except for REC and the picker.

**3.1 REC.** A button at the end of the settings row, 44 wide, the row's height (30, accepted under 44: D17). The other three items share the rest, 2 : 3 : 1.5, 5 apart.
- Idle: a red dot. Armed: a red fill with a square. Full: the square is replaced by "FULL".
- While armed, the filled slots except the one playing carry a 1.5 pt red inner ring, until the take is full. The SEQ tab's label carries a red dot. NOW | BAR shows BAR, dimmed; its saved value is kept. Nothing else on the page changes colour.
- Dimmed in random mode and lock mode, as the tab is.

**3.2 The picker.** The tab is a picker only while the editor is open and a row is selected.
- The settings row is replaced by a picker bar in the selected look: "ROW 5" at the left, a cross at the right with a 44-wide target. The settings keep their values. REC is not on screen.
- The row's current slot has a 2 pt inner ring.
- A first tap on a filled slot previews it; a tap on another previews that one. A second tap on the previewed slot sets it as the row's scene, and the selection moves to the following row (at row 16 it stays). An empty row is created with 4 bars and next none.
- A preview waiting for its bar line blinks as a queued scene does. Once it lands, the slot pulses (opacity 1 to 0.3 and back, 0.7 s). Reduce Motion: a 2 pt ring.
- The cross, selecting another row, deselecting, closing the editor, play from here, and every exit built in ferry 2 end a preview without setting it.
- Previews use the kept copy and its rules as built: never saved, never an undo step.
- A long press does nothing while a preview shows (D8). With a row selected and no preview it captures as normal.
- With the editor closed, or open with no row selected, the tab behaves exactly as today.

---

## §4 The SEQ tab

Real frame: the bottom-right panel, 380.7 × 319 at its smallest. Nothing on this tab edits the sequence except BUILD and REC.

**4.1 Layout,** 12 side padding: 10; a now-and-next row 100 tall; 8; a transport row 44 tall (D17); 8; the pads, filling the rest to 10 above the bottom edge.

**4.2 Now tile,** taking the spare width, the selected look, radius 8.
- Top line: the row's number (muted ink); a 4 × 4 slot map on a ground-colour chip with the row's slot lit; at the right the bars left in the row, 25 pt heavy, then "/ 12 BAR" in the smallest label size. A LOOP row shows the bars left in its pass.
- Below: four lane quarters in a 2 × 2, in lane-card positions, 4 apart. Each is a ground-colour tile, radius 5, showing that lane's two rows from the large thumbnail. A quarter is dimmed while its lane's PLAY is off. Quarters take no taps.
- A 3 pt ink bar along the bottom edge, growing over the row's bars.

**4.3 Next tile,** 143 wide, control fill: the row's number, its bars, its slot map and the scene's thumbnail (the large marks, drawn 60 wide). It shows, in this order: a waiting jump's row, with the queued ring blinking; the playing row itself, while HOLD is on or it is a LOOP row; otherwise the row the walk plays next. A chevron sits between the two tiles.

**4.4 Transport,** 4 apart: run (56); "HOLD", taking the spare width; skip (56); BAR | END (115); "EDIT" (61).

**4.5 Pads.** Two rows of eight, 4 apart, numbered 1–16, one per row in the same order (41 pt wide accepted: D4).
- Filled: control fill, the number 11 pt heavy, and under it a 4 × 4 slot map, squares 3.5 with 1.5 between, the row's slot lit.
- Playing: the selected look. Waiting: the queued ring, blinking. Empty: no fill, 1 pt inner stroke, muted number, no action. Filled with an empty scene slot: dimmed, no action (D9).
- Taps are 1.4.
- While the host is stopped, pads and skip are dimmed to 40% and do nothing.

**4.6 SEQ off.** The now tile is not in the selected look and shows the first playable row, with no bar count running. No pad is in the selected look. A pad tap turns SEQ on (1.4).

**4.7 No playable row.** The now-and-next row is two equal buttons, BUILD and REC.
- BUILD: one row per filled scene slot, in slot order, 4 bars each, next none, and SEQ on. One undo step, which also puts SEQ back. Dimmed with no filled slot.
- REC arms a take and shows the SCENES tab **(reading)**.
- Run, HOLD, skip and BAR | END are dimmed; the pads are outlined and dimmed; EDIT acts.

**4.8 While REC is armed** the tab shows the take: the now tile is the row being written, its bars counting up; the next tile is empty. Run, HOLD, skip, BAR | END, the pads and BUILD are dimmed and do nothing. EDIT acts.

---

## §5 VoiceOver

- Editor rows: "Row n", value "empty" or "scene s, b bars, then row t" (or "then loop"), plus ", playing", ", selected", ", recording".
- Line one and the row line read their values: "Sequence", "on" or "off"; "Play from row n"; "Bars", "b"; "Halve bars"; "Double bars"; "Next"; "Insert a row"; "Remove row n"; "Clear row n".
- REC: "Record scene changes", value "on", "off" or "full".
- Picker bar: "Choosing a scene for row n". Cross: "Stop choosing".
- SEQ tab: now tile "Playing row n, scene s, b bars left"; next tile "Next row n"; lane quarters "Lane n", value "sounding" or "muted"; pads "Jump to row n", value "playing", "waiting", "empty" or "no scene".
- BAR | END: "Jump on", value "next bar" or "end of row". BUILD: "Build a sequence from the scenes".

## §6 What goes

The SEQ tab's 4 × 4 box grid, its scene, bars, next and clear buttons, and its in-tab scene picker (ferry-seq-tab §1–§3). Hide, don't delete; report anything deleted. SEQ TEST leaves the dev section (BUILD replaces it). The waiting jump, the kept copy and its landing stay and are reused.

## §7 Unchanged

The riff / STACK panel; capture, REVERT and hand loads outside a take; the walk and row-start loads apart from §1; Compact; the flag; every other tab.

---

## §8 Tests

Pure functions go in the macOS target. Tests that need the real audio unit (marked AU) go in the no-page test host (`run.sh --seq`) or the app tests, because the macOS target cannot see the audio unit. Layout tests run at every FULL size in the layout-sizes sweep.

**Engine**
1. Bars: the walk's stored lead-in and cycle match stepping bar by bar for 500 random sequences with bars drawn from 1–64. A session saved before this ferry loads unchanged.
2. HOLD (AU): with HOLD on, the playing row loads again at each of its ends and no other row plays; released mid-pass, the row finishes and its next plays on that bar line.
3. Skip (AU): the target row lands on the next bar line, and HOLD is off afterwards. From a LOOP row it is the following playable row.
4. END: a pad tapped on bar 2 of an 8-bar row lands at that row's end, not at bar 3. With HOLD on it lands at the end of the current pass. Shortening the row while the jump waits moves its line.
5. A tap on the playing pad restarts that row on its line. Jumps do nothing with the host stopped (AU).
6. Bars: ÷2 takes 12 to 6, 3 to 2 and 1 to 1; ×2 takes 4 to 8 and 48 to 64.
7. Insert at row 3 with a jump from row 8 to row 3: it reads row 9 to row 4, and row 3 is empty. Insert is refused when row 16 is filled.
8. Remove row 3 with that same jump: it reads row 7 to none. In both cases the playing row carries on to its own end (AU), and undoing puts the playing row back with its rows.
9. Play from here (AU): the walk's origin is the selected row on the next bar line, and SEQ is on.
10. Starting by hand (AU): with uncaptured edits, run on records one undo step that brings the edits back; the second row change records none.

**Takes** (AU unless pure)
11. Scenes 1, 2, 1, 3 landing at bars 4, 12, 18 and 21, disarmed at bar 27.5, give rows of 8, 6, 3 and 7 bars and rows 5–16 empty (pure). A stretch of 80 bars gives 64.
12. Take start: armed at bar 5.5 with scene 2 active and unedited, row 1 is scene 2 from bar 6 and scene 2 lands again on bar 6. With an edited scene, or none, the take starts at the first landing.
13. Arm and disarm inside one bar: unchanged. Arm, pass a line, disarm with no tap: unchanged, SEQ as it was. With one tap: the take is written and one undo restores the previous sequence and SEQ.
14. A repeat tap of the playing scene starts a new row. A seventeenth change is played and not recorded, and the take reads full.
15. With NOW selected, every recorded change lands on a bar line.
16. A stop, a loop and a seek each end the take and disarm. A session load discards it.
17. REC arms and disarms from the SCENES tab; arming opens the editor at once (Paul, 20 Dec 2026), and closing the editor during a take does not end it (app).

**SEQ tab**
18. The next tile shows the waiting row, then the playing row under HOLD, then the walk's next, in that order.
19. Pads: a tap sets a waiting jump; a second cancels; another pad replaces it; an empty pad does nothing.
20. SEQ off and no playable row are as 4.6 and 4.7. BUILD with scenes in slots 1, 2 and 5 gives rows 1–3 at 4 bars and SEQ on; one undo restores the empty sequence and SEQ off; BUILD is dimmed with no filled slot.
21. Layout: nothing clips or truncates; the transport row keeps every frame whatever is selected; anything under 44 pt is flagged with its size.

**Editor and picker**
22. Layout: sixteen rows show without scrolling, each at least 44 tall or flagged; line one and the row line keep every frame whatever is selected.
23. Ribbon: widths in proportion to bars, none under 16, fitting the ribbon's width for sixteen rows of any lengths.
24. Assign (app): with a row selected, one tap previews and a second sets, in one undo step, and the selection moves on (row 4 to row 5; row 16 stays). Backing out restores every scene field, the active scene and the edited state.
25. Picker: with the editor closed, or open with no row selected, a scene tap behaves as today and the settings row shows. With a row selected the picker bar shows; the cross deselects and restores the previous state.
26. Armed: run, selection and the row line do nothing; only the SCENES slots and the row being written show red.
27. Opening the editor shows SCENES and closing it shows SEQ (SCENES while armed); the engine's output is identical with the editor open or closed.

## §9 Build order

One landing on main per slice, each after the full suite; golden and Release `--alloc` after the engine slices.
1. Engine A: bars 1–64, HOLD, BAR | END jumps, skip, play from here, starting by hand, insert and remove (tests 1–10). **Landed.**
2. Engine B: takes (tests 11–16). **Landed.**
3. The SEQ tab for playing, with BUILD and REC; REC on the SCENES tab (tests 17–21). The old grid is no longer mounted and SEQ TEST is out of the dev section. (As built: REC on SCENES moved here from slice 4, so that a take can be made and ended as soon as the tab exists.) **Landed.**
4. The editor, and the picker bar on the SCENES tab (tests 22–27). **Landed.**
5. VoiceOver pass; clean-up. **Landed.**

**All five slices are on main (20 Dec 2026).** What was built where this text and the build differ, and every choice not yet confirmed by Paul, is in `Docs/euclideous-status-log.md` (the five "SEQ v2, slice n of 5" entries) and `Docs/pending-tasks.md`.

## §10 Built for a second surface

Paul expects more to follow, for example the riff grid area as an edit screen.
- Editor state lives in one page-level value.
- Every frame comes from a layout function of any size.
- Every action goes through one entry on the page and the one command set in the audio unit.
