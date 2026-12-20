# SEQ MODE: a row list and inspector over the lanes, SCENES in the riff grid's place (v2 feature, dev builds only)

_Pasted by Paul 2026-12-20. Saved verbatim. Amends `ferry-seq-v2.md`, `ferry-seq-v2-amend-1.md` and `ferry-seq-v2-consolidated.md`. Reply: `ferry-seq-mode-reply.md`. Nothing is built yet._

```text
FERRY: SEQ MODE: a scrolling row list with a row inspector over the lanes, SCENES in the riff grid's place, the SEQ tab kept in view (v2 feature, dev builds only)

Ratified by Paul, 2026-12-20, from the "SEQ mode" artboard on the "Fourfold SCENES tab" canvas (Claude desktop). The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase.

Build it on top of SEQ v2 as built: claude/ferry-seq-editor-play.md, claude/ferry-seq-editor-play-amend-1.md, Paul's eleven decisions (Docs/ferry-seq-v2-ux-review.md) and the consolidated ferry you wrote in Docs from them. Claude desktop has not seen the decisions or the code. This text amends all of those: where they disagree with it, this text wins, except that a decision of Paul's it contradicts without naming is reported, not overridden. Every part it doesn't name stands. Same flag, same branch rules, not in Compact.

Sizes are in pt at the reference frames: lane area 753 × 646, right column 390 wide, bottom-right panel 332 tall, 14 between the two right-hand panels. Source wins on every existing value; report each difference. Text never shrinks. Colours are named by the app's tokens (light mode exists): ground, card, control, text, key grey, static mark, the selected look, record red, lane100. Labels and values only: no explanatory text anywhere.

Paul's aims, from chat: REC or EDIT should take you into one sequencer mode: the editor over the lanes, the SEQ tab still in its place, and the scenes shown where the riff grid is. The editor's left side is a scrolling list of up to sixteen rows; its right side edits the selected row: its length, where it goes next, each lane's PLAY RIFF and PLAY STACK (or DRUM and KIT), and each part's outputs. These are the lane's own switches, not a second mute. He also wants a row to be able to take one lane from another scene, bringing its own riff, stack and chords, unless that has a cost or a risk (§6). It should look cool, less boxy and less confusing: every kind of number has one form, so a number never needs explaining.

REPLY FIRST, addressed to Claude desktop, for Paul to carry back, before building anything:
(a) every place this text contradicts the code, the consolidated ferry or a decision;
(b) §6.7's cost report;
(c) anything here that can lose work or land out of time;
(d) any question for Paul, marked DECISION.
Then build §1–§5 and §7–§8. Do not build §6 until Paul answers (b).

Replaced by this text:
- SEQ v2 §2's layout (two columns of eight rows, the header and row line, 2.7's use of the SCENES tab) and amendment 1 §C1–C2: replaced by §3. The behaviours in amendment 1 C3–C6 stand.
- Amendment 1 A1 (REC on the SCENES tab) and §D (the SCENES tab as a picker): replaced by §1.4 and §4. The SCENES tab is never a picker.
- Amendment 1 A2's editor looks, and E1: replaced by 3.4, 3.5 and 7.1.
- Amendment 1 E4's last sentence and the "live lane mute" of SEQ v2 1.4, as the decisions left them: replaced by §5.

How to work: Plan Mode first. Report with file:line before changing anything:
(a) the editor, the SEQ tab and the SCENES tab as built, with every frame;
(b) the riff/STACK grid panel's frame and what owns it, and the one-overlay-at-a-time rule;
(c) the lane's PLAY flags and each part's output mask: the fields, every writer, undo, and whether a mask may be all off (DRUM lanes: what the two play buttons read today, and the DRUM OUTPUT and KIT OUTPUT fields);
(d) the emitter token view and its routing looks;
(e) how a row start loads its scene, where a per-row write could join that load, and how REVERT and the "edited" dot take their baseline.

0.2 Don't migrate old sessions (Paul: no migration). Rows saved before this decode with no overrides and no FROM.

Build order, committing at each green step: (1) the findings and the reply; (2) §5's model and engine with its tests; (3) §1 and §4; (4) §3; (5) §7; (6) §8.

SUMMARY
- REC and EDIT live on the SEQ tab. Either opens the editor; REC also arms a take. REC leaves the SCENES tab.
- While the editor is open, the SCENES grid stands in the riff grid's panel and the bottom-right panel stays on SEQ.
- The editor is a scrolling list of sixteen rows beside an inspector for the selected row. Rows only select.
- A row stores, per lane and part, a PLAY state and an output mask. They are written to the lane's own switches when the row starts.
- Row numbers are always two grey digits; lengths always carry BAR; scenes and lanes never carry a number.
- FROM (one lane taken from another scene) is specified in §6 and waits for your cost report.

§1 SEQ MODE
1.1 SEQ mode is the editor being open. EDIT on the SEQ tab opens and closes it. REC on the SEQ tab (7.2) opens it and arms a take. BUILD does not open it.
1.2 While it is open: the editor covers the lane area (§3); the SCENES grid (§4) replaces the riff/STACK grid panel, in that panel's frame; the bottom-right panel shows the SEQ tab.
1.3 It closes on the editor's back button, on EDIT, or on a tap of MUTE, RATCH, CC or SCENES in the bottom-right strip, which also shows that tab. Closing deselects the row and ends any preview. The riff/STACK grid panel returns as it was.
1.4 Closing does not end a take (amendment 1 A5). With a take running and the editor closed, the SEQ tab's label keeps its red dot and the SCENES tab's slots keep amendment 1 A2's red rings, so a take can be played from the SCENES tab with the lanes in view. The SCENES tab's settings row loses its REC button and goes back to its three items.
1.5 The editor's own run button is removed; the SEQ tab's is in view.

§2 ONE FORM FOR EACH KIND OF NUMBER (in the editor, the SCENES grid of §4 and the SEQ tab)
2.1 Rows: two digits, 01 to 16. Medium weight in key grey; heavy in text colour when the row is playing or selected. After an arrow too: "→ 08".
2.2 Lengths: a heavy number followed by the key BAR.
2.3 Scenes: never a number. A scene is shown by its slot map (a 4 × 4 of squares with the slot's square lit) and its thumbnail (thumbnails v2).
2.4 Lanes: never a number. A lane is its colour.
2.5 Keys (ROW, BAR, LENGTH, NEXT, FROM, PLAY, SCENES): the app's key style, medium weight in key grey, 9 pt unless a size is given.
2.6 The SCENES tab keeps its slot numbers and its look as built.

§3 THE EDITOR (covers the lane area; card fill, radius 12, padding 12, no border)
3.1 Top line, 44 tall: back (a chevron, 44 × 44, no fill); the title "SEQ"; then the ribbon, taking the rest.
3.2 Ribbon: one segment per filled row, in order, 3 apart, widths in proportion to bars, never under 18. A segment is the row's digits (10 pt) over a bar 8 tall, radius 4, static mark. After the digits: "↩" if the row has a next that isn't the following row or itself, "∞" if its next is itself. Playing: the bar fills from the left in text colour with the row's progress. Selected: a 1.5 ring in text colour round the bar. Being written by a take: the bar is record red. A tap anywhere in the segment's 44-tall column selects that row and brings it into view in the list.
3.3 Below, 10 down: the row list, 312 wide; a 1 pt vertical hairline (control); the inspector, taking the rest, with 16 of leading padding.
3.4 Row list. Sixteen rows, always, each 59 tall with a 1 pt hairline (control) along its top. It scrolls vertically; the bottom 28 fade to the card. A tap selects a row, or deselects the selected one. Rows have no controls, no long-press, no swipe and no reordering.
 - Contents, left to right: the digits, right-aligned in 40; the slot map (squares 6, gaps 2); the thumbnail, 96 wide, bars 5 tall, drawn straight on the row with ground-tone tracks and no chip behind it; then, right-aligned, the length (17 pt), and under it in 10 pt "→ 03" for a next that isn't the following row, "HOLD" for a next that is itself, or nothing.
 - An empty row shows its digits only, dimmer.
 - The thumbnail shows the row as it will play: a part the row switches off draws empty (§5), and a lane taken FROM another scene draws that scene's lane (§6).
 - Playing: a 3 pt leading edge in text colour, the digits heavy in text colour, and a 2 pt line along the bottom that grows with the row's progress.
 - Selected: a control-tone band, leading corners radius 10, running to the hairline so it reads as joined to the inspector.
 - Being written by a take: the leading edge and digits in record red.
 - While choosing a next (3.6): every other row carries a 1.5 dashed outline in key grey.
 - Scrolling: selecting a row from the ribbon, the move after a scene is set (amendment 1 C6) and a take's new row bring that row fully into view. The list never moves while a finger is on it, and does not follow playback.
3.5 Inspector, line 1 (46 tall): the key ROW and the selected row's digits at 26 pt heavy ("--" with none). Trailing: four icon buttons, 44 × 44, no fill: play from here, insert, remove, clear. Behaviours as built (amendment 1 C4, C5; clear as SEQ v2).
3.6 Inspector, line 2 (6 below): two fields, each a key over a 44-tall pill (radius 22, control), 10 apart.
 - LENGTH, taking the spare width: ÷2 (48), minus (44), the value (the number at 17 pt and BAR), plus (44), ×2 (48). Behaviours as amendment 1 C3.
 - NEXT, 112 wide: "→ 08" (the row that will follow; the following row when none is set) or "HOLD". A tap starts choosing, as built: tap a row to set it, the row itself for HOLD, the following row for none. The pill takes the selected look while choosing.
3.7 Inspector, lanes block (12 below, the rest of the height): four equal strips, lanes 1 to 4 from the top, a 1 pt hairline (control) above each. In each strip: a rail 3 × 72 in lane100; 10; the FROM button's place, 56 × 72 (§6; see 6.8); 10; then the lane's two part lines, each 44 tall, 2 apart.
 - A MELODIC lane's lines are RIFF then STACK. A DRUM lane's are its two parts, named as its lane card's two play buttons name them today.
 - A line is the part's PLAY button, taking the spare width (about 131; flag anything under 120), then its four output tokens, each in a 44 × 44 target.
3.8 PLAY button: a pill 38 tall (radius 19) centred in the 44-tall line. Inside: a lamp 8 across; "PLAY" (8 pt key) over the part's name (11 pt heavy); then the part's density bar, 6 tall on a ground-tone track, in thumbnails v2's texture for that part, growing from the left for RIFF and DRUM and from the right for STACK and KIT.
 - On: control fill; lamp in lane100 with a soft glow; name in text colour.
 - Off: no fill; a 1.5 dashed border and a hollow lamp in the token's muted grey; name in key grey; the bar empty.
3.9 Output tokens: the emitter token view (EMITTER TOKEN ferry) at its 36 size, in its routing looks: routed, not routed, and the two muted-output looks. They are toggles. Under a token, a 4 pt dot in key grey marks an output the scene routes this part to, shown only while the row's mask for that part differs from the scene's.
3.10 With no row selected, or an empty row, the lanes block draws at 40% and is inert, and play from here, clear, LENGTH and NEXT are dimmed. During a take the whole inspector draws at 30% and is inert, no row can be selected, and the list follows the row being written.

§4 THE SCENES GRID IN SEQ MODE (the riff/STACK grid panel's frame, about 390 × 300; card fill, no border)
4.1 Top bar, 30 tall.
 - Nothing selected: the key SCENES (11 pt).
 - A row selected: a selected-look pill, radius 15: "ROW" and the row's digits; at its trailing end a cross with a 44-wide target, which deselects the row and ends any preview.
 - During a take: a 9 pt record-red dot and "REC" in record red; no cross.
4.2 Grid: 4 × 4, 6 apart, 8 below the bar, filling the panel. A filled slot is a tile, radius 10, ground tone, holding the scene's thumbnail (bars 5 tall) and no number. An empty slot is a 4 pt dot in static mark, and inert.
4.3 Marks on a tile:
 - the active scene: a 3 pt leading edge in text colour;
 - the selected row's scene: a 2 pt inner ring in text colour;
 - a previewed scene: amendment 1 D3's pulse (Reduce Motion: its ring);
 - during a take: every filled slot but the active one carries a 1.5 ring in record red.
4.4 Taps:
 - nothing selected, no take: a tap loads the scene exactly as a tap on the SCENES tab would, under the tab's NOW | BAR and RESTART | CARRY as set. Those settings and REVERT aren't shown here and keep working as set;
 - a row selected: the first tap previews, the second sets the row's scene and the selection moves on, by the rules built for the SCENES tab picker (SEQ v2 2.7, amendment 1 C6);
 - during a take: a tap loads the scene and the take records it.
 - A long press does nothing here: scenes are captured on the SCENES tab only.

§5 A ROW'S PLAY STATES AND OUTPUTS
5.1 Each row stores, for each lane and each of its two parts: a PLAY override (none, on or off) and an output override (none, or a mask of A–D).
5.2 These are the lane's own switches: the PLAY flags behind the lane card's two play buttons, and each part's A–D output mask. There is no separate mute.
5.3 When a row starts, in the same load as its scene and after it, every override that isn't none is written to its live field. The lane cards and the output rows then show the row's values. A part with no override keeps the scene's value.
5.4 What a row start loaded, overrides included, is the baseline: it does not light the "edited" dot, and REVERT returns to it.
5.5 A press on a lane card's play button, or an output toggle on any tab, while a row plays is a live change as it is today. It is not written into the row. The next row start sets its own values.
5.6 In the inspector, a PLAY button or a token shows the row's value: the override, or the scene's value when there is none. A tap toggles it; a value that matches the scene's is stored as none. One undo step per tap. If the row is the one playing, the same tap also writes the live field at once, so it is the same act as pressing the lane's own button.
5.7 Whether a mask may be all off follows the app's rule for that mask today.
5.8 A scene loaded by hand carries no overrides. A take writes rows with none; BUILD writes rows with none; insert, remove and clear move or drop them with their row.
5.9 Saved with the sequence. Report the field names you choose.
5.10 Render thread: no allocation, no locks.

§6 FROM: A LANE TAKEN FROM ANOTHER SCENE (do not build until Paul has answered 6.7)
6.1 A row may hold one FROM: a lane and a source scene slot. The lane it takes is the source scene's lane in the same position. Setting FROM on a second lane replaces the first. Choosing the row's own scene clears it.
6.2 The FROM button (56 × 72, radius 12, control): the source's slot map (the row's own scene when there is none) over the key FROM. With a FROM set: the selected look. A tap starts choosing: the button takes a 2 pt ring in text colour and pulses; the SCENES bar adds, after the row's digits, a 4 × 14 mark in the lane's colour and "FROM", and its cross ends the choosing and keeps the row selected; the tile ringed in the grid is the lane's current source. The first tap on a scene previews, the second sets.
6.3 What the lane brings from the source scene: every scene field that belongs to that lane, and, for that lane only, the source scene's riff grid, STACK grid, key, CHORDS switch, chord grid choice, and both chord grids with their ADVANCE, RESTART and HONOUR RESTARTS. The other three lanes play the row's scene. Everything shared stays the row's: the VELOCITY and GATE grids, MIN NOTE, the ALL reset chain, MONO/POLY and the emitter panel.
6.4 The borrowed lane's chord playheads start with the row and follow the chord rule the row follows (Docs/ferry-scenes-capture-amend-2.md and the box-start switch).
6.5 §5's overrides apply on top of the borrowed lane's values. A token's dot (3.9) then marks the source scene's outputs.
6.6 If the source slot is empty when the row starts, the row plays its own lane.
6.7 COST REPORT, in your reply, before any of §6 is built:
 (a) which of the riff grid, the STACK grid, the key, the chord grids and their playheads are single for the whole plug-in today, and what holding a second set for one lane costs in the engine, on the render thread and in saved data;
 (b) whether the way two chord grids already play at once for different lanes can carry it;
 (c) every display that reads those for a lane (the riff panel and its rails, the CHORDS page, the lane cards' NOW rows, the strips), and what each would show for a borrowed lane; note that the page shows the row's scene, so the borrowed lane's riff and chords can't be seen or edited there;
 (d) what it does to REVERT, the "edited" dot and undo;
 (e) the risk of notes landing out of time or sticking at a row boundary;
 (f) the cost of the smaller version, where the borrowed lane brings only its own lane fields and plays the row's riff, stack and chords;
 (g) your estimate of each version's size.
6.8 Until §6 is built, the FROM button isn't drawn and the part lines start 10 after the rail.

§7 THE SEQ TAB (changes only; the rest as built)
7.1 Transport row, 44 tall, 5 apart: run (a 44 circle; the selected look while running); HOLD (a pill, radius 22, taking the spare width, about 47; flag anything under 44); skip (44 × 44, no fill); BAR | END (104 wide, a radius-22 container with radius-19 segments); REC (a 44 circle); EDIT (a pill, 58 wide).
7.2 REC: control fill with a 14 pt record-red dot. Armed: record-red fill with a 14 pt ink square, radius 3. A tap opens the editor and arms a take (amendment 1 A3–A6); a second tap ends the take and leaves the editor open. The empty sequence's REC button does the same.
7.3 EDIT takes the selected look while the editor is open.
7.4 Now tile (radius 12): the row's digits and slot map; then the key BAR, the bar the row is on (counted from 1, 22 pt heavy) and "/ 12", its length. The lane quarters are display only and show the row as it is playing (§5, §6). During a take: a 2 pt inner ring in record red, the row being written, and its bars so far.
7.5 Next tile (radius 12): the key NEXT and the row's digits; its length with BAR; its slot map and thumbnail drawn on the tile with no chip.
7.6 Pads (radius 10): two digits over the slot map (amendment 1 E3). An empty pad is its digits alone, dim, with no outline, and inert.

§8 VOICEOVER (numbers are spoken plainly: "Row 7", never "zero seven")
8.1 A list row: "Row 7", value "scene 5, 8 bars, then row 8" (or "holds", or "empty"); the selected trait; "playing" added to the value while it plays.
8.2 Inspector: "Play from row 7", "Insert row", "Remove row", "Clear row"; "Length", adjustable, value "8 bars", with actions "Halve" and "Double"; "Next", value "row 8" or "hold".
8.3 A PLAY button: "Play riff, lane 1", a toggle, value "on" or "off". Its tokens: a group "Lane 1 riff outputs", four toggles "Output A" to "Output D".
8.4 SCENES grid: "Scene 5", with "active", "row 7's scene" or "previewing" in the value; an empty slot is "Scene 8, empty", not enabled. The bar: "Choosing a scene for row 7"; the cross: "Stop choosing".
8.5 FROM (with §6): "Lane 2 from", value "this scene" or "scene 7".

§9 TESTS (macOS target; pure functions in Derivations.swift; same conventions as SEQ v2)
1. Mode: EDIT opens the editor, shows the SCENES grid in the riff panel's frame and leaves the SEQ tab showing. EDIT, back, and a tap on each of MUTE, RATCH, CC and SCENES close it and restore the riff panel; the last four show their tab.
2. REC: from the SEQ tab with the editor closed, REC opens the editor and arms; a second tap disarms and the editor stays open. The SCENES tab has no REC.
3. Take with the editor closed: arm, close the editor, tap two scenes on the SCENES tab; both are recorded, and the SEQ label's dot and the slots' red rings show throughout.
4. Digits: rows 1, 9 and 16 draw "01", "09", "16" in the list, the ribbon, the pads and both tiles; a next reads "→ 03". No scene number and no lane number is drawn anywhere in §3, §4 or §7.
5. Ribbon: rows of 8, 6 and 4 bars in a 600-wide ribbon draw 264, 198 and 132 wide.
6. List: sixteen rows of 59 in the 568-tall view (content 944); a tap on row 12's ribbon segment brings row 12 fully into view; the list doesn't move during playback or while touched.
7. Row start: a row with RIFF off on lane 1 and STACK routed to B and C on lane 2 starts; the lane 1 riff PLAY flag is off and lane 2's stack mask is B and C at the row's first tick, in the same load as the scene (Router). The "edited" dot is off.
8. Next row: the following row, with no overrides, loads its scene's own values for those fields.
9. Live press: during the row in test 7, pressing lane 1's PLAY RIFF on the lane card turns it on; the row's stored override is still off; REVERT returns it to off.
10. Inspector on the playing row: toggling lane 3's first part off writes the live flag at once and stores the override; one undo restores both.
11. Inspector on another row: the same toggle stores the override and changes no live field.
12. None: toggling a part to the scene's own value stores none; re-capturing the scene with a different value then shows through in the row.
13. Tokens: the dot shows under the scene's outputs only while the row's mask differs.
14. SCENES grid: with nothing selected a tap loads the scene under the tab's settings; with a row selected, one tap previews and the second sets and moves on; a long press does nothing; an empty slot does nothing.
15. Old sessions: rows saved before this decode with every override none.
16. Layout: every frame in §3, §4 and §7 at every FULL size; nothing clipped ("PLAY", "STACK", "LENGTH", "→ 16", "64"); anything under 44 pt is flagged with its size.
17. Threading: no locks or allocation on the render thread.
18. Everything outside SEQ mode behaves exactly as before (capture before), the SCENES tab's REC aside.

§10 ACCEPTANCE (check each against this text before calling it done)
- REC and EDIT are on the SEQ tab; either opens the editor; the SCENES tab has no REC.
- With the editor open: a scrolling list of sixteen rows on the left, the inspector on the right, the SCENES grid in the riff panel's place, the SEQ tab below it.
- A row's PLAY buttons and tokens are the lane's own switches, written when the row starts and at once on the playing row.
- Rows are two digits, lengths carry BAR, and no scene or lane number appears.
- §6 is not built, and its cost report is in the reply.
- Dev builds only, behind the flag; labels and values only.

§11 REPORT BACK
1. The reply asked for under REPLY FIRST.
2. The findings, with file:line.
3. Every frame in §3, §4 and §7 at every FULL size, and anything flagged.
4. The fields added for §5, and how a row start writes them.
5. Each difference between this text and source.
6. The last commit.
```
