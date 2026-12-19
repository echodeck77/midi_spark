# SEQ v2: an editor over the lanes and a SEQ tab for playing (v2 feature, dev builds only)

_Pasted by Paul 2026-12-19 (Claude desktop names it `claude/ferry-seq-editor-play.md`). Saved verbatim. Replies: `ferry-seq-v2-reply.md`, `ferry-seq-v2-ux-review.md`. Amended by `ferry-seq-v2-amend-1.md`. The build contract is `ferry-seq-v2-consolidated.md`._

```text

Paul ratified this from the "Fourfold SCENES tab" canvas (artboards "SEQ editor over the lanes" and "SEQ tab for playing", Claude desktop, 19 Dec 2026). It was ratified WITHOUT the row inspector that the mock-up shows in the riff grid's place: lane borrowing and per-row lane mutes are still being considered and are not in this ferry. The riff / STACK panel stays exactly as built.

It changes what claude/ferry-seq-engine.md and claude/ferry-seq-tab.md built. The SEQ tab's box grid, its top-row edit buttons and its in-tab scene picker go (hide, don't delete). The engine, the walk, the loads and the preview machinery stay, with the additions in §1. Same dev flag: a release build behaves exactly as today.

REPLY FIRST. Before building anything, write a reply addressed to Claude desktop, which Paul will carry back:
1. the findings below, with file:line;
2. every place this ferry contradicts the code or the built behaviour;
3. anything here that could lose a user's work, stall with the window closed, or drift out of time with the host;
4. questions that are Paul's to answer, each marked DECISION.
Build nothing until Paul returns with the answer.

Findings to report:
(a) what of ferry-seq-tab is built: the box grid, the picker, the temporary copy and its landing, the waiting jump;
(b) how HARMONY and MIX cover the lane area: how they open and close, what input they block beneath, and what the bottom-right panel does meanwhile;
(c) where a box's bars are limited to 1, 2, 4, 8, 16, and whether the walk's lead-in and cycle hold for any whole number of bars;
(d) how a scene tap is scheduled and landed in the audio unit, and where a take could read "scene n landed on bar b";
(e) how a lane's riff and stack (or drum and kit) are silenced today, and where a runtime mute could sit above the scene without writing a scene field;
(f) how host parameters are declared, and the cost of adding the commands in 1.6;
(g) the tab strip and panel frames at the real size.
Names come from earlier ferries; search for them, don't trust them. Do not guess; report. Use the app's tokens so light mode works. Sizes are for the reference frames named; source wins; text never shrinks.

Build order, once Paul answers, committing at each green step: (1) engine additions (§1; tests 1–8); (2) the SEQ tab for playing (§3; tests 9–12); (3) the editor (§2; tests 13–17); (4) VoiceOver (§4).

SUMMARY
- Two surfaces with one job each. The editor, a page over the four lanes, is where a sequence is built. The SEQ tab is where it is played.
- A sequence is still sixteen rows in fixed places (the sixteen boxes). A row is a scene, a length in bars and where to go next. Bars can now be any whole number from 1 to 64.
- Editor: sixteen rows in two columns, never scrolling; a ribbon showing the whole sequence by length; one set of controls for the selected row; scenes are assigned by tapping the SCENES tab beside it.
- Recording: arm it in the editor, tap scenes, and each scene change writes a row. Only scene changes are recorded.
- SEQ tab: what is playing now and what is next, run, HOLD, skip, sixteen jump pads, and four live lane mutes.

§1 ENGINE ADDITIONS
1.1 Bars: a box's bars is any whole number 1–64. Stored values decode unchanged. The walk's stored lead-in and cycle must hold for any lengths (c).
1.2 HOLD: a runtime latch, not saved, not an undo step. While on, when the playing row reaches its end it starts again (a load, as at any box start) and does not go to its next. When released, the row finishes its current pass and the walk carries on from it. The walk's origin follows 3.4 of the engine ferry: runtime, cleared on stop, loop and seek. HOLD itself stays on until turned off or a session loads.
1.3 Skip: a waiting jump to the row the walk would play next, landing on the next bar line. It uses the waiting jump as built, and turns HOLD off.
1.4 Live lane mutes: four runtime switches, lanes 1–4. While one is on, that lane's riff and stack (or drum and kit) don't sound, whatever scene loads. They sit above the scene (e): they write no scene field, are not captured, not reverted, not undo steps, don't make a scene "edited", and survive every load and row change. Notes sounding when a mute goes on finish their gate; when it comes off the lane sounds from its next hit. Cleared when a session or preset loads.
1.5 Recording a take. Runtime state, armed and disarmed from the editor (2.10). Only scene changes are recorded: nothing else the user does is stored.
 - Arming turns fourfoldSeqOn off. While armed, scene taps land on bar lines whatever NOW | BAR says.
 - Nothing changes until the first scene lands. On that bar line the take starts: all sixteen rows are cleared and row 1 becomes that scene.
 - Each time a different scene lands, the row being written is closed with bars = the whole bars since it began (1–64; a longer stretch stays at 64), and the next row begins with the new scene. Tapping the scene already playing writes nothing.
 - After row 16 has begun, further taps still play but are not recorded.
 - The take ends when it is disarmed, when the transport stops, or when the editor closes. The last row is closed the same way, rounded up to a whole bar. Every row's next is none.
 - On disarm with the transport playing, fourfoldSeqOn turns on and the walk starts from row 1 on the next bar line, so the take is heard back.
 - The whole take is one undo step, restoring the sequence as it was. A take in which no scene landed changes nothing. With the transport stopped nothing records.
1.6 Commands. Run, HOLD, skip, jump to row n, and live mute 1–4 are each one command with one state the page reads back. Proposed: expose them as host parameters (f), because Paul plans a separate controller later; report the cost before building it.
1.7 Everything else in the engine ferry stands: the walk, origins, box-start loads, priority, pauses, the audio unit owning the schedule.

§2 THE EDITOR
Reference: the lane area at 753 × 646 pt in the FULL layout. Use the real frame.
2.1 Opened by EDIT on the SEQ tab (3.5). It covers the lane area as HARMONY does (b) and is closed by its back arrow. The riff / STACK panel and the bottom-right panel stay live. Opening it selects the SCENES tab in the bottom-right panel; closing it selects SEQ. The engine keeps running underneath. Not in Compact.
2.2 Layout, padding 12: a header 44 tall; 10 gap; the ribbon 44 tall; 10 gap; the rows: two columns 8 apart, eight rows each, 6 apart, sharing the height. Rows 1–8 are the left column, 9–16 the right. Row n is always in the same place.
2.3 Header, left to right, 8 apart: back (44 wide); the label "SEQ"; run (60), which is fourfoldSeqOn; REC (60); a gap taking the spare width; a bars stepper (168: minus, "12 BAR", plus, hold to repeat); next (92); clear (48). All 44 tall, each always in its place. Bars, next and clear act on the selected row and are dimmed with no row selected or an empty one.
2.4 Ribbon: one block per filled row, in row order, 3 apart, widths in proportion to bars, never under 16. A block shows its row number and, if it has one, its jump ("↩3") or "∞" for a row whose next is itself. Playing: the selected look with a 3 pt ink bar growing along its bottom. Selected: a 2 pt inner ring. Tapping a block selects its row.
2.5 A filled row, left to right: its number (34 wide, muted); a block (ground colour, radius 6, padding 7 × 9) holding a 4 × 4 map of the scene slots with the row's slot lit, then the scene's thumbnail v2 at its large size (104 wide); the bars as a number, 22 pt heavy, with "BAR" in the smallest label size; at the right its next: nothing for the following row, "→ 3" for a jump, "HOLD" for itself. An empty row: no fill, 1 pt inner stroke, its number only.
2.6 Row states: playing, the selected look with a 3 pt ink progress bar; selected, a 2 pt inner ring (ink on the playing row). Tap a row to select it; tap it again to deselect. The editor never jumps the song.
2.7 Assigning a scene. With a row selected, the SCENES tab works as a picker:
 - the row's current slot has a 2 pt inner ring;
 - a first tap on a filled slot previews it; a tap on another filled slot previews that one;
 - a second tap on the previewed slot sets it as the row's scene. An empty row is created with 4 bars and next none.
 Previews use the temporary copy and its rules as built (ferry-seq-tab 3.5–3.9): safe to back out of, never saved, never an undo step. Selecting another row, deselecting, or closing the editor ends a preview as leaving the picker did. With no row selected the SCENES tab behaves exactly as it does today. Capture by long press works throughout.
2.8 Next: the other rows show a 2 pt dashed inner outline. Tap a row to set next to it; the following row sets none; the selected row sets HOLD. Tapping the button again cancels.
2.9 Clear empties the selected row and sets to none any next that pointed at it.
2.10 REC: a red dot; armed, a red fill with a square. While armed (1.5):
 - the filled slots on the SCENES tab, except the one playing, carry a 1.5 pt red inner ring;
 - the row being written has a 2 pt red ring and its bars count up as it plays;
 - run, row selection, bars, next and clear do nothing;
 - nothing else on the page changes colour.
 Tapping REC again disarms. So does the back arrow.
2.11 Undo: each change to a row's scene, bars or next, each clear, and each take is one undo step. Selection, pick modes and previews are view state.

§3 THE SEQ TAB, FOR PLAYING
Reference: the panel at 390 × 332 pt. Use the real frame. Nothing on this tab edits the sequence.
3.1 Layout below the tab strip (MUTE · RATCH · CC · SCENES · SEQ), 12 side padding: 10 gap; a now-and-next row 100 tall; 8 gap; a transport row 40 tall; 8 gap; the pads, filling the rest to 10 above the bottom edge.
3.2 Now tile, taking the spare width: the selected look, radius 8.
 - Top line: the row's number (muted ink); a 4 × 4 slot map on a ground-colour chip with the row's slot lit; at the right the bars left in the row as a number, 25 pt heavy, then "/ 12 BAR" in the smallest label size.
 - Below: four lane quarters in a 2 × 2, in lane-card positions, 4 apart. Each is a ground-colour tile, radius 5, showing that lane's two rows from thumbnail v2 at the large size.
 - A 3 pt ink bar along the bottom edge, growing over the row's bars.
3.3 Live mutes: a tap on a lane quarter toggles that lane's live mute (1.4). A muted quarter has no fill, a 1.5 pt ink inner ring and "M" in ink. Its hit area runs to the midpoint of the gaps around it. Report its size and flag it if under 44 pt.
3.4 Next tile, 143 wide, control fill: the row's number, its bars, and a block with its slot map and thumbnail as an editor row has. It shows, in this order: a waiting jump's row, with the queued ring blinking; the playing row itself, while HOLD is on or its next is itself; otherwise the row the walk plays next. A chevron sits between the two tiles.
3.5 Transport, four equal buttons 5 apart: run (a play triangle; a stop square and the selected look when on), which is fourfoldSeqOn; "HOLD" (1.2; the selected look when on); skip (a next-track glyph; 1.3); "EDIT", which opens the editor (2.1).
3.6 Pads: two rows of eight, 4 apart, numbered 1–16, one per row of the sequence in the same order.
 - Filled: control fill, the number 11 pt heavy, and under it a short bar whose width steps up with the row's bars.
 - Playing: the selected look. Waiting: the queued ring, blinking. Empty: no fill, 1 pt inner stroke, muted number, no action.
 - A tap on a filled pad that isn't playing sets a waiting jump to it on the next bar line, as built. A second tap cancels; a tap on another pad replaces it.
 Report the pad size and flag it if under 44 pt.
3.7 With SEQ off: the now tile is not in the selected look and shows the first playable row, with no bar count running; no pad is in the selected look. Proposed: a tap on a filled pad turns SEQ on with the walk starting from that row on the next bar line.
3.8 With no playable row: both tiles are empty and only EDIT acts.

§4 VOICEOVER
4.1 Editor rows: "Row n", value "empty" or "scene s, b bars, then row t" (or "then hold"), plus ", playing", ", selected", ", recording". Header controls read their values. REC: "Record scene changes", value "on" or "off".
4.2 SEQ tab: now tile "Playing row n, scene s, b bars left"; next tile "Next row n"; lane quarters "Lane n", value "sounding" or "muted"; pads "Jump to row n", value "playing", "waiting" or "empty".

§5 WHAT GOES
The SEQ tab's 4 × 4 box grid, its scene, bars, next and clear buttons, and its in-tab scene picker (ferry-seq-tab §1–§3). Hide, don't delete; report anything deleted. The waiting jump, the temporary copy and its landing stay and are reused by 2.7 and 3.6. SEQ TEST stays in the dev section.

§6 UNCHANGED
The SCENES tab apart from 2.7 and 2.10; the riff / STACK panel; capture, REVERT and hand loads; the walk and box-start loads apart from §1; Compact; the flag; every other tab.

§7 TESTS (macOS target; pure functions unless marked Router; each sets the flag through its parameter)
1. Bars: the walk's stored lead-in and cycle match stepping bar by bar for 500 random sequences with bars drawn from 1–64. A session saved before this ferry loads unchanged.
2. HOLD (Router): with HOLD on, the playing row loads again at each of its ends and no other row plays; released mid-pass, the row finishes and its next plays on that bar line.
3. Skip (Router): the walk's next row lands on the next bar line, and HOLD is off afterwards.
4. Live mutes (Router): with lane 2 muted, no note-on from lane 2's riff or stack is sent across three scene loads and two row changes; every note-on sent before the mute still gets its note-off; no scene field changes and no scene becomes edited.
5. Live mutes survive capture, REVERT and undo unchanged, and are off after a session load.
6. Take (Router): scenes 1, 2, 1, 3 landing at bars 4, 12, 18 and 21, disarmed at bar 27.5, give rows of 8, 6, 3 and 7 bars with those scenes and rows 5–16 empty. A repeat tap of the playing scene writes nothing. A stretch of 80 bars gives 64.
7. Take: a seventeenth scene change is played but not recorded. Arming and disarming with no scene landed leaves the sequence untouched. One undo restores the sequence as it was before the take.
8. Take with NOW selected: every recorded change lands on a bar line.
9. SEQ tab: the next tile shows the waiting row, then the playing row under HOLD, then the walk's next, in that order of precedence.
10. Pads: a tap sets a waiting jump; a second cancels; another pad replaces it; an empty pad does nothing.
11. SEQ off: the tiles and pads are as 3.7 and 3.8 say.
12. Layout: at every FULL size in the layout-sizes sweep nothing on the SEQ tab clips or truncates; pads and lane quarters under 44 pt are flagged with their sizes.
13. Editor layout: at every FULL size sixteen rows show without scrolling, each row at least 44 pt tall or flagged, and every header control keeps its frame whatever is selected.
14. Assign: with a row selected, one tap previews and a second sets, in one undo step; backing out restores every scene field, the active scene and the edited state exactly; with no row selected a tap on a scene behaves as it does today.
15. Ribbon: block widths are in proportion to bars with none under 16, and the blocks fit the ribbon's width for sixteen rows of any lengths.
16. Armed: run, selection, bars, next and clear do nothing; only the SCENES slots and the row being written show red; closing the editor ends the take.
17. Opening the editor selects SCENES in the bottom-right panel and closing it selects SEQ; the engine's output is identical with the editor open or closed.
```
