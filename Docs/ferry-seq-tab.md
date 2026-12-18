# SEQ ferry 2 of 2: the SEQ tab, editing, the scene picker and previews (v2 feature, dev builds only)

(Received 2026-12-18. Findings and plan: `Docs/ferry-seq-tab-findings.md`.)

Paul ratified the design on the "Fourfold SCENES tab" canvas (SEQ artboard, Claude desktop, 17 Dec 2026). This replaces the first SEQ draft's §5–§7 and takes in Claude Code's two reviews. It needs ferry 1 (claude/ferry-seq-engine.md) built and on main first: the model, the walk, the loads and the small thumbnail all come from there. Same dev flag.

How to work: Plan Mode first. Report each with file:line before changing anything, and say where this ferry contradicts the code:
(a) the tab strip's label widths with five tabs at the real panel width;
(b) how SCENES draws its slot grid, and whether that view can be shown inside the SEQ tab taking taps only;
(c) how a scene lands today (always from a slot), and what landing from a temporary copy needs;
(d) every way the picker can be left: its own buttons, a tab change, the page closing, a preset or session load, the host saving state.
Do not guess; report. Sizes are for the panel at 390 × 332 pt; source wins; text never shrinks. Use the app's tokens so light mode works. Send the plan back before building.

Build order, committing at each green step: (1) the findings; (2) the tab and boxes (§1; test 1); (3) editing (§2; tests 2–5); (4) the picker and previews (§3; tests 6–10); (5) VoiceOver (§4). Then remove ferry 1's SEQ switch from the dev section; SEQ TEST stays.

## SUMMARY
- A fifth tab, SEQ, after SCENES: sixteen boxes in a 4 × 4.
- A box shows a map of which scene slot it plays, a small thumbnail of that scene, its bars, and where it goes next.
- The top row is the run button, three buttons that edit the selected box (scene, bars, next), and a clear button.
- A tap selects a box. A second tap on it while SEQ runs sets a waiting jump for the next bar line.
- Choosing a scene shows the SCENES selector in the grid: one tap previews, a second tap sets. A preview never changes what is saved.

## §1 THE TAB
1.1 Tab row: MUTE · RATCH · CC · SCENES · SEQ. Not in Compact; SEQ keeps running there (ferry 1, 4.12).
1.2 Layout as SCENES: 10 gap; a top row 30 tall; 8 gap; sixteen boxes, 4 × 4, 5 apart, radius 8, sharing the rest equally.
1.3 A filled box, inset 6:
 - top row: the box number (1–16) at the left, smallest label size, muted. At the right its next: a chevron in muted text for the following box; an arrow and the target's number in primary text, heavy, for a jump; "HOLD" for itself.
 - bottom row, left: a block (ground colour, radius 4, padding 3.5) holding a 4 × 4 map of the scene slots (squares 3.5, 1.5 apart, the box's slot in primary text, the others in static mark), 4 gap, then the small thumbnail (ferry 1, 1.7), 24 wide.
 - bottom row, right: the bars as a number, 15 pt heavy, with "BAR" beneath it in the smallest label size. If "BAR" can't fit, report it.
 - no lane colour anywhere except the small thumbnail.
1.4 A box whose slot is empty draws its map with no slot lit and no thumbnail. An empty box: no fill, 1 pt inner stroke (static mark), its number only.
1.5 Playing box: the selected look, with a 3 pt ink bar along its bottom edge growing over its bars, drawn from the host position. On a HOLD box the bar isn't drawn.
1.6 Selected box: a 1.5 pt inner ring, primary text (ink on the playing box).
1.7 Top row, 5 apart, every button always in its place so nothing shifts:
 - run, 42 wide: a play triangle when off; a stop square and the selected look when on. It sets fourfoldSeqOn. Not an undo step.
 - scene, bars, next: three equal buttons for the selected box. Scene shows a small filled square then the slot number, or a dash. Bars shows "4 BAR". Next shows an arrow and the target's number, or "HOLD". A button whose mode is open takes the selected look.
 - clear, 30 wide: a cross glyph.
 With no box selected, scene, bars, next and clear are dimmed and do nothing. Clear is also dimmed on an empty box.
1.8 No other text on the tab.

## §2 EDITING AND PLAYING
2.1 Tap a box: select it.
2.2 Tap the selected box again while SEQ runs and the transport plays: a waiting jump. The box blinks with the queued ring (capture ferry 4.10) and the walk takes it as its origin on the next bar line (ferry 1, 3.4).
 - A second tap on the waiting box cancels it. So do transport stop, loop and seek.
 - Selecting another box doesn't cancel it. Setting a waiting jump on another box replaces it.
 - Not an undo step.
2.3 Bars: steps 1, 2, 4, 8, 16 and wraps.
2.4 Next: the other boxes show a 1.5 pt dashed inner outline. Tap a box to set next to it; tapping the following box sets none; tapping the selected box sets HOLD. Tapping the button again cancels.
2.5 Clear: empties the selected box.
2.6 Each of 2.3–2.5, and setting a scene (3.3), is one undo step. Edits made while SEQ runs follow ferry 1, 3.4: the box now playing carries on.

## §3 THE SCENE PICKER AND PREVIEWS
3.1 Scene button: the boxes are replaced by the scene selector, drawn by the same view as SCENES (numbers and thumbnails v2). It takes taps only; no capture. The selected box's current slot has a 1.5 pt inner ring.
3.2 First tap on a filled slot: preview. That scene loads as a tap on SCENES does (NOW | BAR, RESTART | CARRY) and takes the selected look. Tapping another filled slot previews that one instead.
3.3 Second tap on the previewed slot: set it as the box's scene and leave the picker. On an empty box this creates it with 4 bars and next none.
3.4 Tapping the scene button again leaves the picker without changing the box.
3.5 The temporary copy. When the picker opens, keep a copy of every scene field, the active scene and the edited state. While a preview is showing, SEQ loads are held in the audio unit.
3.6 Leaving the picker, by any route in (d) except a preset or session load:
 - SEQ on and the transport playing: the box the walk gives for the current bar loads on the next bar line, and the copy is discarded.
 - Otherwise (SEQ off, or the transport stopped): the copy lands back, on the next bar line while playing and at once when stopped, and the active scene and edited state return to what they were. This needs a landing from a copy, not from a slot (c).
 Leaving by a tab change or by the page closing counts as 3.4.
3.7 A preset or session load while the picker is open replaces everything; the copy is discarded and the picker closes.
3.8 Saving. If the host saves state while a preview is showing, what is saved is the temporary copy, its active scene and its edited state, never the previewed scene.
3.9 Previews, and the copy landing back, are not undo steps, and are left alone by the undo rule of capture ferry 3.6.

## §4 VOICEOVER
4.1 Each box: "Step n", value "empty", or "scene s, b bars, then step t" (or "then hold"), plus ", playing", ", selected" and ", jump waiting". Custom action: "Jump here" while SEQ runs.
4.2 Run: "Sequence", value "on" or "off". Scene, bars and next read their values. Clear: "Clear step".
4.3 In the picker each slot reads as on SCENES, plus ", previewing".

## §5 UNCHANGED
Everything in ferry 1; the SCENES tab; every other tab; Compact's layout.

## §6 TESTS (macOS target; pure functions unless marked Router; each sets the flag through its parameter)
1. Layout: at every FULL size in the layout-sizes sweep nothing on the tab clips or truncates, every box is at least 44 pt in both dimensions or is flagged, and the top row's buttons have the same frames whatever is selected. In Compact there is no SEQ tab.
2. Jump: a second tap on the selected box sets a waiting jump; the walk's origin becomes that box on the next bar line; a further tap before the line cancels it; selecting another box leaves it; stop, loop and seek cancel it. No undo step is recorded.
3. Bars and next: each change is one undo step; tapping the following box sets none; tapping the selected box sets HOLD.
4. Clear: empties the box in one undo step; the button is dimmed with no box selected and on an empty box.
5. Edit while running (Router): changing an earlier box's bars from the tab leaves the playing box playing to its own end.
6. Preview and back out, SEQ off: opening the picker, previewing two scenes and leaving restores every scene field, the active scene and the edited state exactly, and records no undo step.
7. Preview with SEQ running (Router): no SEQ load lands while a preview shows; on leaving, the walk's box for that bar lands on the next bar line.
8. Set: a second tap sets the box's scene in one undo step; on an empty box it creates it with 4 bars.
9. Saving during a preview: the saved state equals the state before the picker opened. Loading it shows no trace of the preview.
10. Other exits: a tab change and a page close during a preview behave as test 6 or 7; a preset load during a preview leaves the preset's state exactly, with nothing of the copy.
