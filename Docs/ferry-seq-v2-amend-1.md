# SEQ v2, amendment 1: the twelve changes from the UX review (v2 feature, dev builds only)

_Pasted by Paul 2026-12-19. Saved verbatim. Amends `ferry-seq-v2.md`. Reply: `ferry-seq-v2-amend-1-reply.md`. The build contract is `ferry-seq-v2-consolidated.md`._

```text
Amends claude/ferry-seq-editor-play.md. Paul ratified these on the "Fourfold SCENES tab" canvas (artboards "SEQ editor over the lanes", "SEQ tab for playing" and "SEQ tab with no sequence", Claude desktop, 19 Dec 2026). They take in all twelve points of Docs/ferry-seq-v2-ux-review.md, with two differences: the start button is named BUILD, not FILL (FILL already means lane fills), and pads show a slot map, not a thumbnail.

Paul's eleven decisions recorded with that review (main, a948edad) stand. Claude desktop has not seen them. Where the ferry or this amendment disagrees with a decision, the decision wins.

REPLY FIRST, addressed to Claude desktop, for Paul to carry back: every place this amendment contradicts a decision or the code; anything in it that can lose work or land out of time; and any question for Paul, marked DECISION. Then write one consolidated ferry in Docs from the ferry, the decisions and this amendment, and build from that.

Sizes are for the reference frames (lane area 753 × 646, panel 390 × 332). Source wins. Text never shrinks.

§A RECORDING
A1 REC moves to the SCENES tab, so a take can be played with the lanes in view. It is a button at the end of the SCENES settings row, 44 wide; the other three items share the rest (2 : 3 : 1.5). It works with the editor open or closed. The editor's header has no REC (replaces 2.3 and 2.10).
A2 Armed look: a red fill with a square. While armed, the filled slots except the one playing carry a 1.5 pt red inner ring, and the SEQ tab's label carries a red dot. If the editor is open, the row being written has a 2 pt red ring with its bars counting up, and the editor's run button, row line and row selection are dimmed and do nothing. Nothing else on the page changes colour.
A3 A take starts with what is already playing (replaces the second and third points of 1.5). On the next bar line after arming, all sixteen rows are cleared and row 1 becomes the active scene. If no scene is active, the take starts when the first scene lands, as before. Row 1 holds the captured scene, not any edits made on top of it.
A4 So arming alone now replaces the sequence. The take is still one undo step, restoring the sequence as it was. Arming and disarming before a bar line has passed changes nothing.
A5 A take ends when REC is tapped again or the transport stops. Closing the editor no longer ends it.
A6 Take full: once row 16 has begun, further scene changes play but aren't recorded. Proposed: the red rings on the slots drop away at that moment, while REC stays armed until tapped. Say if there is a clearer mark.

§B AN EMPTY SEQUENCE (replaces 3.8)
B1 With no playable row, the SEQ tab's now-and-next row is two equal buttons: BUILD and REC.
B2 BUILD does what SEQ TEST does: one row per filled scene slot, in slot order, 4 bars each, next none, and SEQ on. One undo step. Dimmed with no filled slot. SEQ TEST leaves the dev section.
B3 REC arms a take (A1–A6).
B4 Run, HOLD, skip and BAR | END are dimmed; the pads are outlined and dimmed; EDIT acts.

§C THE EDITOR
C1 Two lines above the rows (replaces 2.2 and 2.3). Padding 12; line one 44 tall; 10; the row line 44 tall; 10; the rows as before.
 - Line one, 8 apart: back (44); "SEQ"; run (60); then the ribbon (2.4) taking the rest of the line.
 - Row line, 6 apart: a ROW chip (76); play from here (52); a gap; the bars group (÷2 46, minus 44, the value 78, plus 44, ×2 46, one tile); next (92); a gap; insert (48); remove (48); clear (48). The two gaps share the spare width.
C2 Every control keeps its place. With no row selected the chip reads "ROW" and the line is dimmed. With a row selected the chip reads "ROW 5" in the selected look. Play, bars, next and clear are dimmed on an empty row; insert is dimmed when row 16 is filled.
C3 ÷2 halves the bars, rounded to the nearest whole bar, never under 1. ×2 doubles, never over 64. Minus and plus repeat while held. Each press is one undo step; a held run is one step.
C4 Play from here: a waiting jump to the selected row on the next bar line, turning SEQ on if it is off. This replaces "the editor never jumps the song" in 2.6. Not an undo step.
C5 Insert puts an empty row at the selected place and moves that row and those below it down one. Remove deletes the selected row and moves those below it up one, leaving row 16 empty. Every next follows the row it pointed at; a next that pointed at a removed row becomes none. The playing row and a waiting jump follow their rows, by the edit-while-running rule of the engine ferry (3.4). One undo step each.
C6 After a second tap sets a row's scene (2.7), the selection moves to the following row. At row 16 it stays.

§D SCENES AS A PICKER (adds to 2.7)
D1 The SCENES tab is a picker only while the editor is open and a row is selected.
D2 While it is, the settings row is replaced by a picker bar in the selected look: "ROW 5" at the left, a cross at the right with a 44-wide target. The cross deselects the row and ends any preview. The settings keep their values while hidden.
D3 The previewed slot pulses (opacity 1 to 0.3 and back, 0.7 s). Reduce Motion: a 2 pt ring instead.

§E THE SEQ TAB
E1 Transport row (replaces 3.5), 4 apart: run (56); "HOLD", taking the spare width; skip (56); a BAR | END switch (115); "EDIT" (61).
E2 BAR | END decides when a waiting jump from a pad or from skip lands. BAR: the next bar line, as built. END: the bar line where the playing row ends; with HOLD on, or on a row whose next is itself, the end of its current pass. Default BAR. Saved with the session; not an undo step. Play from here (C4) always uses the next bar line.
E3 Pads (replaces the length bar in 3.6): under its number each filled pad shows a 4 × 4 slot map, squares 3.5 with 1.5 between, the row's slot lit. A tap on the playing pad sets a waiting jump to itself, so the row restarts.
E4 The now tile's lane quarters show each lane's state and take no taps (replaces 3.3). Lanes are muted from the lane cards, as the review's point 11 and Paul's decisions have it. Confirm in your reply that a lane muted this way stays muted when the next row loads.
E5 Pads are dimmed to 40% and do nothing while the host is stopped.

§F TESTS (added to the ferry's; same target and conventions)
1. REC arms and disarms from the SCENES tab with the editor closed, and the take is written.
2. Take start: armed at bar 5.5 with scene 2 active, row 1 is scene 2 from bar 6. With no active scene the take starts at the first landing.
3. Arm and disarm inside one bar: the sequence is unchanged. After the line, one undo restores the previous sequence.
4. Closing the editor during a take doesn't end it.
5. BUILD: with scenes in slots 1, 2 and 5, rows 1–3 hold them at 4 bars each and SEQ is on; one undo restores the empty sequence. BUILD is dimmed with no filled slot.
6. Bars: ÷2 takes 12 to 6, 3 to 2 and 1 to 1; ×2 takes 4 to 8 and 48 to 64.
7. Insert at row 3 with a jump from row 8 to row 3: the jump now reads row 9 to row 4, and row 3 is empty. Insert is refused when row 16 is filled.
8. Remove row 3 with that same jump: it reads row 7 to none. The playing row carries on to its own end in both cases (Router).
9. Play from here: the walk's origin is the selected row on the next bar line, and SEQ is on.
10. Auto-advance: setting row 4's scene selects row 5; setting row 16's leaves row 16 selected.
11. Picker: with the editor closed, or open with no row selected, a scene tap behaves as it does today and the settings row shows. With a row selected the picker bar shows; the cross deselects and restores the previous state exactly.
12. END (Router): a pad tapped on bar 2 of an 8-bar row lands at that row's end, not at bar 3. With HOLD on it lands at the end of the current pass.
13. A tap on the playing pad restarts that row on its line. Pads do nothing with the host stopped.
14. Layout: the row line and the transport row keep every frame whatever is selected, at every FULL size; anything under 44 pt is flagged with its size.
```
