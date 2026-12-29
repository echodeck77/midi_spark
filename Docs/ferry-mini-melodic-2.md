FERRY: MINI MELODIC 2: the grids' buttons are always on the page, the key and the chords open together over the whole page, and EUCLID sets up a whole lane: rhythm, rate, direction, octave and outputs

Ratified by Paul, 2026-12-29, in chat with Claude ("I" below), from the "Mini Melodic 2" page of the "Fourfold Minis" design canvas, after he used the built Mini in AUM on his iPhone. After ratifying it he asked for the key and the chords to cover the lanes and use the full screen; §6 is my layout for that. This text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Paul may give you a PDF of the boards. Its notes, chords and settings are samples, its built views are my copies from earlier ferries, and where it disagrees with this text, this text wins. Sizes are in pt. Names come from earlier ferries; search for them, don't trust them. "As built" means the source as it stands. Where source disagrees about something that already exists (a colour, a type size, how a view draws), source wins; report each difference. The layouts here are new, and source doesn't override them. Do not guess; report.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Nothing here changes what Fourfold's own app and plug-in show, play, save or load, at any size. If something below can't be built without breaking this, stop and report.

MINI DRUMS DOESN'T CHANGE EITHER. Paul hasn't seen this on it. Write the new frames so that it can take them later with its own grids and tabs, but don't give it them now.

BRANCH: feature/mini-melodic-2, from the commit the Mini on Paul's phone was built from (feature/minis, as far as I know). Say which commit. Push it; merge nothing and ship nothing until Paul says.

BUILDS ON: FOURFOLD MINIS (27 December, claude/ferry-minis.md; "the Minis ferry"). All of it stands except, for Mini Melodic, what this text replaces:
- 2.1: CHORDS is no longer a grid tab (§6).
- 2.3: outputs and OCT move from the RIFF and STACK tabs to EUCLID (§7, §8).
- 3.2, 3.3, 3.6, 3.10: the blocks, where they go and how they share the height (§2).
- 4.1, 4.2: one header arrangement in every shape (2.5).
- 5.1, 5.3 to 5.5, 5.8: one strip arrangement and one padding at every height, with the rate on the edit button (2.5, §3).
- 6.1 to 6.5: the grids' tabs leave the box, and a second tap on an edit button does nothing (§3 to §5).
- 7.1, 7.5, 7.7, 7.9: the key panel and CHORDS open together and cover the lanes (§6).
- 10.2: LOAD and settings leave the grid bar in view (4.5).
- 11.1 to 11.3: reading order and labels (§10).
- §13's line that the four lanes are always on screen: the key and chords now cover them too.

WHAT PAUL ASKED FOR, after using it:
- The key and the chords on one overlay, opened from the header button wherever he is. It covers the lanes and uses the full screen.
- The grid buttons always visible.
- The rate more prominent.
- The riff's and the stack's octave on EUCLID, with their outputs under them.
- TILT, FROM, FLIP HITS and LET RING out, and the direction keys where TILT was.
- Labels and values only: no explanatory text anywhere in the interface.

WHAT HIS SCREENSHOTS SHOW (a 390 × 844 phone, in AUM): the plug-in's view is 370 × 689, with 18 of safe area at the bottom. Strips are 50 tall. Under its tabs the box has 346 × 330, against about 359 × 232 for the iPad's card. On EUCLID the extra height all went to HITS, STEPS, OFFSET and TILT, and the rate keys stayed 35 × 36.

MY CHOICES, NOT PAUL'S (build them; he may change them): how other phone sizes share the height (2.4); the app's strips losing the TALL arrangement and the count (3.1); how the rate is written on the edit button (3.3); the grid bar staying in view over LOAD and settings (4.5); what stays with the key and the chords open, and how they share the page (§6); the dim on a part that's off (7.8); how folded hits are stored (9.3).

FIRST, FIND OUT (Plan Mode; report with file:line before changing anything)
(a) The commit on Paul's phone, and anything in the Mini that Paul changed with you since the Minis ferry, above all in the header, the key panel, CHORDS and EUCLID.
(b) The Mini's page function, every reader of its frames, and where the product is read.
(c) EUCLID as the Mini draws it: each control's view, writer and undo, and where the extra height goes.
(d) One lane's pattern, in the order the engine builds it: FROM, the Euclid hits, OFFSET, hand edits, TILT, FLIP HITS. Where the finished hits can be read. How hand-edited hits are stored, and whether OFFSET turns them. Any remembered "requested" HITS or OFFSET.
(e) LET RING: what it holds, and what GATE shows while it's on.
(f) Every path by which a document reaches the Mini: LOAD, a file, host state, a factory preset, anything else.
(g) The row with A to D and OCT on the RIFF tab, and the one on the STACK tab (EMIT and OCT): their frames, and anything else in them.
(h) The emitter token's view and the five-box OCT view: the sizes they can take.
(i) The factory presets the Mini lists now, and which of Fourfold's MELODIC ones use TILT, FROM, FLIP HITS or LET RING.
(j) Which of those four are host parameters.
(k) The view sizes in any info.json you have from the Mini.

BUILD ORDER, committing at each green step
(1) The findings. Send them. Stop only if (g) finds something else in those rows.
(2) On the branch point, capture every golden document's output from Fourfold and both Minis, and the harness pictures of all three.
(3) Loading (§9) with tests 3 to 6.
(4) The page, the strips, the grid bar and the box (§1 to §5) with tests 7 to 10.
(5) The key and the chords (§6) with test 11.
(6) EUCLID, RIFF and STACK (§7, §8) with tests 12 and 13.
Then render the pictures in test 15, push, and STOP. Give Paul the pictures, and a build if you can, and wait for his word.
(7) VoiceOver and light mode (§10), then the remaining tests.
Rerun tests 1 and 2 at every step.

SUMMARY
- RIFF, STACK, VEL/GATE and OUT sit in a bar that is always on the page, each with a small picture of its grid.
- The header's key button opens the key, the scale and the chords from anywhere. They cover the lanes and the box, and only the header, the app's transport row and the grid bar stay.
- A lane's edit button shows its number and its rate, and opens that lane's tabs.
- EUCLID: rate keys more than twice the size, the direction keys beside OFFSET, and each part's octave and outputs under them.
- TILT, FROM, FLIP HITS and LET RING are hidden. A loaded lane that uses the first three is given the hits it already plays, so it sounds the same.
- No engine change and no new stored field.

§1 THE PRODUCT SWITCH
1.1 The feature set (the Minis ferry's 1.6) gains: the CHORDS tab, TILT, FROM, FLIP HITS and LET RING on EUCLID, and the octave and output row on the RIFF and STACK tabs. Mini Melodic turns all of them off. Fourfold and Mini Drums keep whatever they show now. Hide, don't delete.
1.2 Nothing in Mini Melodic leads to a hidden control: no long press, menu, pop-up or VoiceOver action.
1.3 The render code never reads the product, and the engine doesn't change.

§2 THE PAGE
2.1 Five blocks: the transport row (app only), the header, the lanes panel, the box, and the grid bar.
2.2 UPRIGHT, one column from the top: transport, header, lanes, box, grid bar. 6 between blocks and 6 from the room's edges. The bar is 38 tall.
2.3 SIDE and STRIP choose themselves, and set their columns and edges, as the Minis ferry's 3.3. In SIDE the bar, 38 tall, goes under the lanes in the leading column, and the box has the trailing column at full height. In STRIP the trailing column is the box, 4, then the bar as a column 66 wide and full height at the far edge. In STRIP a lane tab's view and the leading column may each go down to 346 wide, not 360.
2.4 Sharing the height.
 - UPRIGHT: the box is 342, which gives a grid 330 and a lane tab 284. The lanes take the rest, 50 to 96 a strip. If a strip would be under 50, it stays 50 and the box gives up height, down to 308. If it would be over 96, it stays 96 and the box takes the rest, up to 600.
 - SIDE and STRIP: the lanes take what the other blocks in their column leave. A strip is never under 44.
 - The smallest UPRIGHT page is 343 wide. Below a shape's smallest size, scale as the Minis ferry's 3.7.
2.5 The lanes panel's padding is 4 in every shape. The header has one arrangement in every shape: settings over the edit buttons, the PLAY RIFF master, undo, redo, the key button, LOAD, the PLAY STACK master, lined up as the Minis ferry's 4.2 has SIDE and STRIP. It's what AUM shows on Paul's phone.
2.6 The drawn sizes, to check your frames against (x, y, width × height):

                  UPRIGHT in AUM     UPRIGHT, app       SIDE, app           STRIP
                  370 × 689          402 × 874          874 × 402           1194 × 270
 safe area        18 bottom          62 top, 34 bottom  62 each side,       none
                                                        20 top and bottom
 transport        none               6, 68, 390 × 44    62, 26, 372 × 44    none
 header           6, 6, 358 × 44     6, 118, 390 × 44   62, 76, 372 × 44    4, 4, 600 × 44
 lanes panel      6, 56, 358 × 217   6, 168, 390 × 274  62, 126, 372 × 206  4, 52, 600 × 214
 box              6, 279, 358 × 342  6, 448, 390 × 342  440, 26, 372 × 350  608, 4, 512 × 262
 grid bar         6, 627, 358 × 38   6, 796, 390 × 38   62, 338, 372 × 38   1124, 4, 66 × 262
 each strip       50 tall            64.25 tall         47.25 tall          49.25 tall
 a step, of 16    12 wide            14 wide            12.8 wide           27.1 wide
 a grid's view    346 × 330          378 × 330          360 × 338           500 × 250
 a lane tab's     346 × 284          378 × 284          360 × 292           410 × 250
 a RIFF cell      35.6 × 33.1        39.6 × 33.1        37.4 × 34.1         54.9 × 24.3
 with the key and chords open (§6):
 the key block    346 × 205          378 × 262          360 × 194           588 × 202
 a root key       54.3 × 40          59.7 × 52.6        56.7 × 37.6         94.7 × 39.3
 a scale key      83.5 × 32          91.5 × 42.1        87 × 30.1           144 × 31.5
 TIME, STEPS      171 × 37           187 × 48.6         178 × 34.8          292 × 36.4
 a chord cell     35.6 × 38.6        39.6 × 38.6        37.4 × 39.6         54.9 × 28.6

2.7 A change of size or shape moves the blocks and nothing else (the Minis ferry's 3.9).

§3 THE LANE STRIPS
3.1 One arrangement at every height: the Minis ferry's SHORT strip (5.4), with everything in it taking the strip's height. The TALL one (5.3) isn't used, so there's no count.
3.2 The edit button is 22 wide. It holds the lane's number, 13 heavy, and under it the lane's rate, 8 bold, both centred across the button and the pair centred down it, their centres 15.5 apart.
3.3 The rate is the division, with a full stop for DOT and a T for TRIP: "1/16", "1/16.", "1/16T". Where it would be wider than 20 it is 7, not 8. It follows the lane's rate, whatever changes it.
3.4 Off: the built fill, the number in lane100, the rate #AAB0BA. On: lane100, with both in #111214.
3.5 A tap shows that lane's tabs. A second tap does nothing, because the grid bar is the way back. It can be hit over 27 wide by the strip's height.
3.6 Everything else on a strip is as built.

§4 THE GRID BAR
4.1 Four buttons: RIFF, STACK, the velocity and gate grid under its built label, and OUT. One container, control fill, radius 9. The lit button is a #DFE3EA tile in it, radius 7, 2.5 in from its edges, with its label and picture in #111214. The others are #AAB0BA with no tile.
4.2 In a row, each button is as wide as its word plus the same amount for all. Its picture, 6, and its label (9.6 heavy) are centred together. In STRIP the four are equal, with the picture above the label (9 heavy).
4.3 The pictures, about 17 × 14, in the label's colour, drawn from the grids' own data:
 - RIFF: eight columns 2.2 apart, each with one mark, 1.7 × 1.8, at its rank, 1.75 a rank. A rest has none.
 - STACK: four lanes 4.5 apart, each with eight lines, 3.6 × 1.2, 1.75 apart. Lit ranks at full strength, the rest at 22%.
 - Velocity and gate: eight bars 1.7 wide, 2.2 apart, 3.5 tall for each level of the velocity grid.
 - OUT: the emitter token's ring, 12 across, with its notch and no letter.
 They redraw when the data changes, and never move with playback.
4.4 A tap shows that grid and closes whatever else is open. On the lit button it does nothing.
4.5 Nothing covers the bar. In UPRIGHT, LOAD and settings now end above it instead of at the foot of the page. While one of them is open, no grid button or edit button is lit, and a tap on one closes it and shows that grid or lane.

§5 THE BOX
5.1 It shows one thing at a time: a grid or a lane's tab. That one's button, a grid button or an edit button, is the only one lit.
5.2 A grid has no tabs: its view is the whole inside of the box. A lane's tabs, their looks, the 2 pt line and the one tab all four lanes share are as built.
5.3 First launch opens on RIFF. What the box shows is view state: not in the document and not in undo.

§6 THE KEY AND THE CHORDS
6.1 The header's key button opens the key, the scale and the chords together, whatever else is showing. They take the whole page between the header and the grid bar: the key block goes where the lanes are, and the chord grid where the box is. No block changes size, so this works the same way in every shape.
6.2 The lanes underneath aren't drawn, take no touches and aren't read by VoiceOver. The engine keeps running.
6.3 While they're open, the key button has its built open look and is the only thing lit. A second tap closes them and brings back the lanes and what the box was showing: a grid, or a lane and its tab. A grid button closes them and shows that grid. LOAD or settings closes them too.
6.4 These are the built controls, moved: the roots and scales from the key panel, and the grid, TIME and STEPS from CHORDS, with the same setters, undo and looks. Both blocks stay open after any tap in them.
6.5 Both blocks are drawn as the box is: its fill, radius 12, padding 6.
6.6 The key block, from the top, at its full width:
 - Two rows of six roots, C to F, then F♯ to B.
 - 8, then two rows of four scales, in the built order.
 - 8, then TIME and STEPS, two equal tiles.
 4 between keys, tiles and the two rows of each. The height less those gaps is shared 40 : 40 : 32 : 32 : 37.
6.7 The chord grid has the whole of the box's view, with nothing under it: row labels 36 wide, 4, the columns, and eight equal rows, 3 apart.
6.8 Columns, names, cells, and borrowed or coloured chords stay as the Minis ferry's 7.2 to 7.4, 7.6 and 7.8. TIME's pop-over opens over the chord grid, inside the box.
6.9 The build's header writes C# where its chords write C♯. In Mini Melodic use ♯ and ♭ in both. If Fourfold shares that text, leave Fourfold's as it is.

§7 EUCLID
7.1 W × H is the view. Four rows, A to D, 6 apart, at the full width. Two halves, 4 apart: half = (W − 4) ÷ 2.
7.2 At H 284: B is 42, C 36, D 40, and the keys in A's top and bottom lines 36. All of them scale by H ÷ 284, held between 0.85 and 1.25. A takes the rest.
7.3 Row A, first half: HITS, 4, STEPS, equal widths. Each from the top: +, 4, the value, 4, −. The numbers, drags, STEPS' picker and colours are as built.
7.4 Row A, second half: three equal columns, 4 apart, and three lines, 4 apart: 1/1 1/2 1/4, then 1/8 1/16 1/32, then EVEN DOT TRIP level with the − keys. The rates are 17 heavy in the numbers' face, the feels 10 heavy. Looks, writers and undo as built.
7.5 Row B, first half: OFFSET, as built, its label and its value on one line. Second half: backward, both ways and forward, in the rate's three columns, as built except for their frames, with the icons 1.15 times their built size.
7.6 Row C: RIFF OCT in the first half and STACK OCT in the second. Each is a label 33 wide (the part, 8.6 heavy, over OCT, 8 bold), then the built five-box OCT view.
7.7 Row D: RIFF OUT and STACK OUT, the same way: the label, then A to D in four equal targets the row's height, each with the built emitter token centred, 31 across. If the token only takes set sizes, use 28 and say so.
7.8 Rows C and D write the same four fields as OCT and A to D on Fourfold's RIFF and STACK tabs, with the same undo, all-off rule, muted look and sounding flare, and OUT always agrees. While a part's PLAY is off, its boxes and tokens draw at 50% and still work.
7.9 TILT, FROM, FLIP HITS and LET RING aren't drawn (§9).
7.10 To check against:

 at W × H          346 × 284    378 × 284    360 × 292    410 × 250
 row A             148          148          152.7        128.1
 HITS, STEPS       83.5 wide    91.5         87           99.5
 a rate key        54.3 × 52    59.7 × 52    56.7 × 53.8  65 × 44.2
 a direction key   54.3 × 42    59.7 × 42    56.7 × 43.2  65 × 37
 an OCT box        27.6 × 36    30.8 × 36    29 × 37      34 × 31.7
 an output         34.5 × 40    38.5 × 40    36.3 × 41.1  42.5 × 35.2

 In STRIP the 36 keys come out at 31.7, under their Fourfold size: list them as FLOOR rows.

§8 THE OTHER LANE TABS
8.1 The row with A to D and OCT isn't drawn on RIFF, nor EMIT and OCT on STACK. The rows above share its height. In AUM on Paul's phone these tabs lose 46 to the grid bar and get about 44 back.
8.2 VELOCITY, GATE, RESETS and FILL also go from 330 to 284 there. Tracks and gaps give up the height; text keeps its size, and no control goes under its Fourfold size. RESETS as the Minis ferry's 6.9: by my sums 284 is just enough for its ALL row.

§9 LOADED DOCUMENTS
9.1 A document made in Fourfold, or in the Mini so far, can have TILT, FROM, FLIP HITS or LET RING set. Left alone, FLIP HITS would make + on HITS take a hit away, FROM would send edits to another lane, and LET RING would override GATE, with nothing on screen to undo any of it.
9.2 THE FOLD. As a document loads into Mini Melodic, by every path in (f), each lane that uses FROM, FLIP HITS or TILT is given the hits it plays as its own. Then FROM goes to none, its relative offset to 0, FLIP HITS off and TILT to 0. It sounds exactly as it did, HITS counts what the strip shows, and an edit changes that lane alone.
9.3 Work out all four lanes from the document as saved before changing any of them. A lane's hits are the ones the engine plays after FROM (through its whole chain), OFFSET, hand edits, TILT and FLIP HITS, before FILL and RESETS. STEPS is the one it plays (with FROM, the source's), and HITS is their count. If a plain Euclid pattern with that HITS and STEPS matches at some OFFSET, store that OFFSET (the lane's own if it matches, otherwise the lowest) and no hand edits. If none does, store the hits as hand edits (customHits), as taps on the strip would. Any "requested" HITS or OFFSET (hitsRequested, offsetRequested) takes the new value. One pure, tested function, off the render thread.
9.4 Rate, feel, direction and everything else on the lane stay as saved.
9.5 On the terms of the Minis ferry's 8.3: in memory, not an undo step, and the file isn't touched unless the user saves over it. A preset saved in the Mini sounds the same in Fourfold.
9.6 LET RING plays as saved, and GATE shows it as built. The first change the user makes on that lane's GATE tab turns it off, in the same undo step.
9.7 Factory presets as the Minis ferry's 9.5. Using any of these four doesn't rule a preset out, because it still sounds the same.
9.8 Host parameters as the Minis ferry's 1.7.

§10 VOICEOVER AND THEMES
10.1 Reading order: transport, header, the lanes, the box (its tabs first), the grid bar. With the key and chords open, the key block and the chord grid take the lanes' and the box's places.
10.2 The edit button: "Edit lane 2", value "1/16 triplet", selected when on.
10.3 The grid bar is a tab bar, "Grids", with the selected trait on the lit one. The pictures are hidden from VoiceOver.
10.4 The key button: "Key and chords", value the key and the chord playing, expanded or collapsed. Roots, scales and cells read as built. The page announces what it changed to: "Riff grid", "Lane 2", "Key and chords".
10.5 Rows C and D are groups, "Riff octave", "Stack octave", "Riff outputs" and "Stack outputs". What's in them reads as on Fourfold's RIFF and STACK tabs.
10.6 Everything new uses the app's colour tokens and works in light mode. The hex values here are dark mode's.

§11 TESTS (macOS target unless noted)
1. FOURFOLD AND MINI DRUMS ARE UNTOUCHED: every golden document, preset and scene gives the output captured in step (2), their harness pictures are identical, and opening and saving a document writes the same bytes.
2. MINI MELODIC PLAYS THE SAME: every golden that uses none of the four gives the output captured in step (2), and saves the same bytes as it did then.
3. THE FOLD SOUNDS THE SAME: FROM (plain, with a relative offset, a chain of three, from a hand-edited lane, from a lane with its own TILT and FLIP HITS), FLIP HITS, TILT early and late, each with hand edits, and all together; at 2, 7, 16 and the most STEPS; with no hits, one and every step; in all three directions; with FILL and RESETS on. Use documents that the Minis ferry's 8.3 and 9.3 don't change. Each plays 64 bars exactly as Fourfold plays the same document.
4. THE FOLD LEAVES PLAIN LANES: afterwards FROM, FLIP HITS and TILT are clear, HITS equals the hits the strip shows, + adds one and − takes one away, and an edit changes no other lane. By my sums FROM and FLIP HITS, without TILT or hand edits, always give a plain Euclid pattern; report any that don't. The file's bytes don't change and there is no undo step.
5. LET RING plays as saved. One change on that lane's GATE tab turns it off, one undo brings both back, and no other lane changes.
6. A folded document saved from the Mini and opened in Fourfold sounds as it did in the Mini.
7. Frames: 2.6 and 7.10 hold. At every size in the Minis ferry's test 7, and at 370 × 689 and 355 × 657 with 18 at the bottom, nothing overlaps or clips and the shape is the right one.
8. Shapes: UPRIGHT to SIDE and back, and SIDE to STRIP and back, end on the frames a fresh layout gives, with the box's state kept.
9. From every state to every other, only one thing is lit: a grid button, an edit button or the key button (none of them while LOAD or settings is open). The key and chords close back to the grid, or to the lane and tab, they opened over. A second tap on an edit button changes nothing. None of it enters the document or undo.
10. The grid bar's pictures match the grids after an edit, an undo and a load, and don't redraw while playing.
11. The key and chords: each tap writes what the same tap on the built key panel and CHORDS wrote, with the same undo. In every shape a touch where the lanes were never reaches a strip, and the header and the grid bar still work.
12. EUCLID's octaves and outputs write Fourfold's fields with one undo step each, and OUT agrees at once.
13. Nothing hidden: from every view, gesture, menu and VoiceOver action, none of 1.1 can be reached.
14. Text: "1/32T" on an edit button, the longest key name, all seven lane tabs on a 343-wide page, and three-character chord names at 16 STEPS. Nothing clips.
15. Pictures, dark and light: every grid, every lane tab, EUCLID with a part off, the key and chords, LOAD and settings, in all three shapes, stopped and playing. Look at every one.
16. iOS: every target builds. No locks or allocation on the render thread. Existing tests pass; list any you change, with why.

§12 ACCEPTANCE (check each against this text before calling it done)
- RIFF, STACK, VEL/GATE and OUT are on the page whatever is open, and one tap reaches any of them.
- One tap on a lane's number reaches its tabs, and all four lanes' rates can be read without opening anything.
- The key button opens the key and the chords together from anywhere. They cover the lanes and fill the page between the header and the grid bar, and a second tap goes back.
- On EUCLID the rate is as prominent as HITS and STEPS.
- A lane's rhythm, rate, direction, octave and outputs can all be set without leaving EUCLID.
- TILT, FROM, FLIP HITS and LET RING are nowhere in Mini Melodic, and presets that use them sound the same.
- Turn the phone and nothing changes but where the blocks are.
- Fourfold and Mini Drums look, play, save and load exactly as before.
- Labels and values only.
- The work is on feature/mini-melodic-2, pushed, not merged and not shipped.

§13 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- The rate on the edit buttons can be read at arm's length.
- The grid bar is easy to hit without setting off the home gesture.
- The RIFF grid's button isn't taken for a lane's RIFF tab.
- With the key and chords open, it's obvious how to get back to the lanes.
- TIME and STEPS, now in the key block, still read as the chords' own.
- OFFSET, 42 tall, still drags well.
- OCT boxes at 27.6 wide and outputs at 34.5 wide are easy to hit while playing.
- FILL and RESETS are comfortable at 284.

§14 REPORT BACK (in your reply)
1. The commit you branched from, then tests 1 and 2 with any difference at all.
2. The findings, with file:line.
3. Any document the fold can't store exactly, and why.
4. The smallest size of each shape, and every difference from 2.6 and 7.10.
5. The Mini's factory presets now, and which of them use one of the four.
6. Every DECISION as a one-line question, shortest first, and every FLOOR row.
7. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: Mini Drums; any change to Fourfold or the engine; the insides of LOAD and settings; TIME's pop-over; merging any lane tabs; removing parameters; price, bundle, icons and the App Store listing; anything not named here. When done, update the status log and pending tasks on the branch.
