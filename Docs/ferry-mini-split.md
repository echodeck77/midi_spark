FERRY: MINI SPLIT: in Mini Melodic one row of eight tabs replaces the grid buttons and the lane tabs, and a lane's number puts that lane's settings next to the grid they belong to. In both Minis each lane has one fill

Ratified by Paul, 2026-12-31, in chat with Claude ("I" below), from the "New split" page of the "Fourfold Minis" design canvas, after he used the built MINI MELODIC 2 in an AUM window on his iPad. This text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Paul may give you a PDF of the boards. Its notes, chords and settings are samples, its built views are my copies from earlier ferries, and where it disagrees with this text, this text wins. Sizes are in pt. Names come from earlier ferries; search for them, don't trust them. "As built" means the source as it stands. Where source disagrees about something that already exists (a colour, a label, a type size, how a view draws), source wins; report each difference. The layouts here are new, and source doesn't override them. Do not guess; report.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Nothing here changes what Fourfold's own app and plug-in show, play, save or load, at any size. If something below can't be built without breaking this, stop and report.

MINI DRUMS CHANGES IN ONE PLACE: each lane has one fill (§8). Everything else on it stays as it is, because Paul hasn't seen this split on it. Write the page so that it can take the split later with its own tabs, but don't give it that now.

BRANCH: feature/mini-split, from the commit the Mini in Paul's 30 December screenshot was built from (feature/mini-melodic-2, as far as I know). Say which commit. If part of MINI MELODIC 2 isn't built there yet (its VoiceOver, its light mode, its last tests), don't build it in its old form. Build it here, as this text has it. Push the branch; merge nothing and ship nothing until Paul says.

BUILDS ON: FOURFOLD MINIS (27 December, claude/ferry-minis.md; "the Minis ferry") and MINI MELODIC 2 (29 December, claude/ferry-mini-melodic-2.md; "MM2"). Both stand except, for Mini Melodic, what this text replaces:
- MM2 2.1 to 2.4 and 2.6: the blocks, where they go, how they share the height, and the table (§2).
- MM2 3.4 and 3.5: a number's looks and taps (§3).
- MM2 §4 and §5: the grid bar, its pictures and the box (§2 to §4).
- MM2 6.1 and 6.3: only what they say about the grid bar and the box (§7).
- MM2 7.10: the sizes on EUCLID (§5).
- MM2 8.2: the other lane tabs' sizes (§4, §5, §8). 8.1 stands: outputs and OCT stay off RIFF and STACK.
- MM2 10.1 to 10.4 (§9), and its tests 7 to 10, 14 and 15 (§10).
In what stands, read "tab bar" for "grid bar" and "tab" for "grid button". In both Minis, FILL TWO and its amendment 1 (19 and 20 December) no longer apply (§8).

WHAT PAUL ASKED FOR
- The screen split differently (30 December): the lanes with the EUCLID tab, the riff grid with the RIFF tab, the stack grid with the STACK tab. He had first wanted the lanes and the riff in view together, and the stack too. He found that RESETS and FILL map less well.
- One fill per lane, in both Minis (31 December). He knows a preset with a second fill will sound different in a Mini.
- Labels and values only: no explanatory text anywhere in the interface.

WHAT HIS SCREENSHOT SHOWS (30 December, AUM on his iPad): the plug-in's view is 522 × 782, with no safe area. Strips are about 74 tall. The lane numbers are 34 wide, not 22, with the rate under them. A line in lane 2's colour runs under its last three steps, although that lane's stack is off.

MY CHOICES, NOT PAUL'S (build them; he may change them): how the lanes and the box share the height (2.3); SIDE's tabs under the box (2.4); a number on OUT going to EUCLID (3.2); the other lanes' numbers lighting while a lane is open (3.5); where each part's PLAY goes in an open lane (§4); how a grid picks out the open lane (4.8); how a fill shows on the strips (§6); the sizes on FILL (§8).

FIRST, FIND OUT (Plan Mode; report with file:line before changing anything)
(a) The commit, which parts of MM2 are built there, and anything Paul changed with you since, above all the numbers' width.
(b) The page function, every reader of its frames, and what Mini Drums shares with Mini Melodic in it.
(c) The RIFF, STACK, VELOCITY and GATE lane tabs as the Mini draws them: every control on each and its smallest size, and every pop-up they open and its size. If one has a control that §4 doesn't name, keep it and say where you'd put it (a DECISION).
(d) The riff, stack, velocity, gate and OUT grids: what each draws for each lane, and how a view could be told which lane is open.
(e) What the strips show of a fill today: hits, chips, rank marks and the playhead inside a fill, for each ORDER and HITS. Then what the line in Paul's screenshot is.
(f) The FILL tab in both Minis; the roll's prediction, its seeds and its cost; and every reader of the second fill (fill2) and of fillEdit.
(g) Every path by which a document reaches a Mini (MM2's (f)).
(h) The factory presets each Mini lists now, and which of Fourfold's use a second fill.

BUILD ORDER, committing at each green step
(1) The findings. Send them. Stop only for a DECISION from (c).
(2) On the branch point, capture every golden document's output from Fourfold and both Minis, and the harness pictures of all three.
(3) One fill in both Minis (§1, §8) with tests 3 to 5.
(4) The page, the tab bar, and what each tab shows (§2, §5) with tests 6 and 7.
(5) The numbers and the open lane (§3, §4) with tests 8 to 11.
(6) The key and the chords (§7) with MM2's test 11, then fills on the strips (§6) with test 12.
Then render the pictures in test 15, push, and STOP. Give Paul the pictures, and a build if you can, and wait for his word.
(7) VoiceOver and light mode (§9), then the remaining tests.
Rerun tests 1 and 2 at every step.

SUMMARY
- Mini Melodic has one row of eight tabs at the foot of the page: EUCLID · RIFF · STACK · VEL · GATE · RESETS · FILL · OUT. The grid buttons and the lane tabs' own row both go.
- The box shows the tab. The lanes panel shows the four lanes.
- On RIFF, STACK, VEL and GATE the box is that grid. A lane's number opens the lane: its settings for that grid take the lanes panel, joined to its number, and the grid stays where it is. The number again, or the lit tab, brings the four lanes back.
- On EUCLID, RESETS and FILL the box is one lane's settings, and a number chooses the lane.
- The strips show a fill as it's played.
- In both Minis each lane has one fill. A second one saved in Fourfold is cleared as the document loads.
- No engine change and no new stored field.

§1 THE PRODUCT SWITCH
1.1 The feature set (the Minis ferry's 1.6) gains two things: this split, which only Mini Melodic has, and the second fill, which only Fourfold has. Hide, don't delete.
1.2 Nothing in a Mini leads to anything hidden: no long press, menu, pop-up or VoiceOver action.
1.3 The render code never reads the product, and the engine doesn't change.
1.4 Where a shared view draws differently here (the grids in 4.8, the strips in §6, the FILL tab in §8), pass it a display setting. Fourfold always passes the one that draws what it draws now. Mini Drums does too, except on FILL.

§2 THE PAGE
2.1 Five blocks: the transport row (app only), the header, the lanes panel, the box and the tab bar. The header, the panel's padding and the strips stay as MM2's 2.5 and §3. The box's padding is 6, and "the box's view" is what's inside it.
2.2 UPRIGHT: one column from the top, in that order, 6 between blocks and 6 from the room's edges. The tab bar is 38 tall.
2.3 In UPRIGHT the lanes panel and the box share the height that's left, 3 to 4. Round the panel to a whole point. It's never over 401 (four strips of 96), and the box is never over 600.
2.4 SIDE: two equal columns, as the Minis ferry's 3.3. The leading one has the transport, the header and the lanes panel, which takes the rest of its height. The trailing one has the box, 6, then the tab bar along its foot, 38 tall.
2.5 STRIP: a plug-in window in which SIDE would leave the box's view under 250 tall (or the figure you settled on for the Minis ferry's 3.5). Its columns and edges are the Minis ferry's 3.3. The trailing column is the box, 4, then the tab bar as a column 66 wide and full height at the far edge. If the box's view would be under 346 wide, the leading column gives up width, down to 346.
2.6 The smallest sizes. A strip: 50 tall in UPRIGHT, 44 in SIDE and STRIP. UPRIGHT: a column 343 wide in a room 618 tall, or 668 in the app. SIDE: columns 324 wide in a room 318 tall. STRIP: a room 786 × 249, though under 268 tall the riff grid's rows are below Fourfold's 24 (list them as FLOOR rows). Below its shape's smallest, scale the page as the Minis ferry's 3.7. A full-screen iPad follows that ferry's 3.8; in SIDE the box and the tab bar together are never taller than the leading column.
2.7 The tab bar is one container, control fill, radius 9, with eight equal cells: EUCLID, RIFF, STACK, VEL, GATE, RESETS, FILL, OUT, from the leading end, or from the top in STRIP. The lit one is a #DFE3EA tile in its cell, radius 7, 1.5 in from the cell's sides and 2.5 from its top and bottom, with its label in #111214. The others have #AAB0BA labels and no tile. Labels are 9 heavy, or 10 in a cell over 56 wide. No pictures. The whole cell takes the tap.
2.8 What each tab shows:

 tab       in the lanes panel                              in the box
 EUCLID    the four lanes, the chosen one picked out       the chosen lane's EUCLID
 RIFF      the four lanes, or the open lane's RIFF         the riff grid
 STACK     the four lanes, or the open lane's STACK        the stack grid
 VEL       the four lanes, or the open lane's VELOCITY     the velocity grid
 GATE      the four lanes, or the open lane's GATE         the gate grid
 RESETS    the four lanes, the chosen one picked out       the chosen lane's RESETS
 FILL      the four lanes, the chosen one picked out       the chosen lane's FILL
 OUT       the four lanes                                  the OUT grid

2.9 The grids are as built (the Minis ferry's 6.7), each with the whole of the box's view. VEL and GATE are the two halves of the built velocity and gate grid, one on each tab, with these changes. The four rows are 3 apart and share the height above the footer, which is 5 below them: four bars, 4 tall and 2.5 apart. In place of the tall VEL or GATE box, each row has its level beside it, 4 to 1, 36 wide, in the rank boxes' look, and the footer has VEL or GATE beside it, 9 heavy.
2.10 A tap on a tab shows it. A tap on the lit tab closes an open lane, and does nothing if none is open.
2.11 LOAD and settings end above the tab bar in UPRIGHT and fill the box in SIDE and STRIP, with the four lanes beside them. While one is open, no tab is lit and no lane is open or picked out. A tap on a tab or a number closes it, then does what it would have done without it.
2.12 First launch opens on RIFF with the four lanes, lane 1 chosen. The tab, the chosen lane and whether it's open are view state: not in the document and not in undo.
2.13 A change of size or shape moves the blocks and nothing else (the Minis ferry's 3.9). An open lane stays open.
2.14 The drawn sizes, to check your frames against (x, y, width × height). The numbers are 22 wide in them, and 34 where the lanes panel is over 450 wide.

                     UPRIGHT in AUM      UPRIGHT in AUM      UPRIGHT, app        SIDE, app            STRIP
                     370 × 689           522 × 782           402 × 874           874 × 402            1194 × 270
 safe area           18 bottom           none                62 top, 34 bottom   62 each side,        none
                                                                                 20 top and bottom
 transport           none                none                6, 68, 390 × 44     62, 26, 372 × 44     none
 header              6, 6, 358 × 44      6, 6, 510 × 44      6, 118, 390 × 44    62, 76, 372 × 44     4, 4, 600 × 44
 lanes panel         6, 56, 358 × 240    6, 56, 510 × 287    6, 168, 390 × 264   62, 126, 372 × 250   4, 52, 600 × 214
 box                 6, 302, 358 × 319   6, 349, 510 × 383   6, 438, 390 × 352   440, 26, 372 × 306   608, 4, 512 × 262
 tab bar             6, 627, 358 × 38    6, 738, 510 × 38    6, 796, 390 × 38    440, 338, 372 × 38   1124, 4, 66 × 262
 one tab             44.75 × 38          63.75 × 38          48.75 × 38          46.5 × 38            66 × 32.75
 a strip             55.75 tall          67.5 tall           61.75 tall          58.25 tall           49.25 tall
 a step, of 16       12 wide             20.7 wide           14 wide             12.8 wide            26.3 wide
 an open lane's view 308 × 220           448 × 267           340 × 244           322 × 230            538 × 194
 the box's view      346 × 307           498 × 371           378 × 340           360 × 294            500 × 250
 a RIFF cell         35.6 × 30.3         54.6 × 38.3         39.6 × 34.4         37.4 × 28.6          54.9 × 24.3
 a STACK cell        74.3 × 32.9         112.3 × 40.9        82.3 × 37           77.8 × 31.3          112.8 × 25.8
 a VEL or GATE cell  35.6 × 67.4         54.6 × 83.4         39.6 × 75.6         37.4 × 64.1          54.9 × 53.1
 an OUT button       35.5 × 65.8         54.5 × 81.8         39.5 × 74           37.3 × 62.5          54.8 × 51.5
 with the key and the chords open (§7):
 a root key          54.3 × 45.1         79.7 × 55.5         59.7 × 50.4         56.7 × 47.3          94.7 × 39.3
 a scale key         83.5 × 36.1         121.5 × 44.4        91.5 × 40.3         87 × 37.8            144 × 31.5
 TIME, STEPS         171 × 41.7          247 × 51.3          187 × 46.6          178 × 43.8           292 × 36.4
 a chord cell        35.6 × 35.8         54.6 × 43.8         39.6 × 39.9         37.4 × 34.1          54.9 × 28.6

§3 THE LANES' NUMBERS
3.1 One lane is the chosen one, and every tab uses it. The numbers keep their built size and type, with the rate under each (MM2's 3.2 and 3.3), and they never move. Each can be hit over at least 27 wide by its strip's height, whether a lane is open or not.
3.2 A tap on a number:
 - On EUCLID, RESETS or FILL, it chooses that lane. On the chosen lane's own number it does nothing.
 - On RIFF, STACK, VEL or GATE, it opens that lane, and that lane becomes the chosen one. On the open lane's own number it closes it.
 - On OUT, it goes to EUCLID with that lane chosen, because its outputs and octaves are there.
3.3 "Open" is one value for RIFF, STACK, VEL and GATE, so a lane stays open from one to another. The other four tabs don't show it and don't change it: go back to one of the first four and the chosen lane is open again.
3.4 The open lane's number, and the chosen lane's on EUCLID, RESETS and FILL, is lit: lane100, with both lines in #111214. The rest have the built fill, the number in lane100 and the rate in #AAB0BA. The chosen strip's look (the Minis ferry's 5.6) is drawn on EUCLID, RESETS and FILL only.
3.5 With a lane open, the other three strips are out of sight. Each of those lanes' numbers fills with lane100 at 30% while either of its parts is sounding a note.

§4 AN OPEN LANE
4.1 It takes the lanes panel, from 5 after the numbers to the panel's padding on the other three sides. Radius 10, padding 6. Its fill and stroke are the chosen strip's. Its number runs 5.5 wider, with square trailing corners, so that the two are one shape. No strip is drawn or takes a touch. It opens and closes at once, with no animation.
4.2 Its view, W × H, holds that lane's built tab for the grid in the box: RIFF, STACK, VELOCITY or GATE. Every control the tab has in Mini Melodic now is kept, with its writer, its undo and its gestures. Only the frames are new.
4.3 RIFF: three rows, 5 apart. The last two are each 23.5% of H, held between 42 and 60, and the first takes the rest.
 - First, PLAY RIFF, 44 wide, in place of the RIFF tile. Then 8, then the walk: its columns up to 40 wide, their cells 1.6 apart, their numbers in the bottom 14.
 - Second, the direction keys, 30.5% of W and up to 118; 4; ADVANCE EVERY; 4; STRIDE, 18.5% of W and at least 54.
 - Third, LEN, SHIFT, TRANS and FLIP NOTES, equal, 4 apart.
4.4 STACK: six equal rows, 5 apart, in the built order: RANKS, WHEN, ORDER, VOICES, SPREAD, BASS. Each row's label is 52 wide, then 4. PLAY STACK, 44 wide, stands at the trailing end of the last three, 6 from them and as tall as all three. A row with more chips than fit scrolls, and its + stays in view.
4.5 VEL and GATE: the built two columns, RIFF and STACK, 6 apart. In each, the block, 6, then its grid button, 44 tall. Both of the block's views stay: the sliders, and the walk's controls behind the grid button. If the build has ABS | REL, it stays above the gate sliders. The strip's play triangle goes before the name in the block's header, and the two together are that part's PLAY, 26 tall and up to 90 wide to the touch.
4.6 PLAY RIFF and PLAY STACK here are the strip's own buttons and write what they write. So does PLAY in 4.5.
4.7 What opens from these tabs:
 - A walk's controls open in their block, as built. In AUM on Paul's phone LEN, STRIDE, SHIFT and FLIP come out about 23 tall there by my sums: build them so and list them as FLOOR rows. In STRIP they don't fit, so there they open in the box, covering the grid.
 - Pop-ups (RANKS and any others in (c)) open inside the open lane if their controls keep their Fourfold sizes there, and in the box, covering the grid, if not. They close as built, and when the lane closes.
4.8 While a lane is open, the grid picks it out:
 - RIFF: the other lanes' arrows draw at 50% and their rails at 55%. An arrow the open lane shares takes the open lane's colour.
 - STACK: the other lanes' headers are lane100 at 20%, with the number in lane100.
 - VEL and GATE: the other lanes' bars in the footer draw at 50%.
 The cells don't change, and the whole grid still takes edits.
4.9 To check against, in 2.14's columns:

 at W × H            308 × 220     448 × 267     340 × 244     322 × 230     538 × 194
 RIFF
 PLAY RIFF           44 × 106.6    44 × 137      44 × 119.3    44 × 111.9    44 × 92.8
 a walk cell         29.8 × 9.9    40 × 13.7     33.8 × 11.5   31.6 × 10.6   40 × 8.2
 a direction key     28 × 45.7     36 × 54       31.2 × 51.3   29.4 × 48.1   36 × 39.6
 ADVANCE EVERY       149.1 wide    239.1 wide    165.4 wide    156.2 wide    312.5 wide
 STRIDE              57 wide       82.9 wide     62.9 wide     59.6 wide     99.5 wide
 LEN to FLIP NOTES   74 × 51.7     109 × 60      82 × 57.3     77.5 × 54.1   131.5 × 45.6
 STACK
 a row               32.5 tall     40.3 tall     36.5 tall     34.2 tall     28.2 tall
 a rank              28.9 wide     46.4 wide     32.9 wide     30.6 wide     57.6 wide
 VOICES, SPREAD      202 wide      342 wide      234 wide      216 wide      432 wide
 VEL, GATE
 a column            151 wide      221 wide      167 wide      158 wide      266 wide

 Fourfold's floors are 32 for a direction key, 160 for ADVANCE EVERY and 56 for STRIDE. Where a size here is under one, build it as it is and list it as a FLOOR row.

§5 EUCLID, RESETS AND OUT
5.1 EUCLID is MM2's §7 in the box's view, W × H, with the heights MM2's 7.2 gives. In STRIP its shortest keys are 31.7 tall, as in MM2 (FLOOR rows). To check against, in 2.14's columns:

 at W × H         346 × 307     498 × 371     378 × 340     360 × 294     500 × 250
 row A            161.4         205.5         180.7         153.9         128.1
 HITS, STEPS      83.5 wide     121.5 wide    91.5 wide     87 wide       122 wide
 a rate key       54.3 × 57.3   79.7 × 76.3   59.7 × 64.8   56.7 × 54.3   80 × 44.2
 a direction key  54.3 × 45.4   79.7 × 52.5   59.7 × 50.3   56.7 × 43.5   80 × 37
 an OCT box       27.6 × 38.9   42.8 × 45     30.8 × 43.1   29 × 37.3     43 × 31.7
 an output        34.5 × 43.2   53.5 × 50     38.5 × 47.9   36.3 × 41.4   53.8 × 35.2

5.2 RESETS is as the Minis ferry's 6.9. By my sums its ALL row now fits at every size in 2.14 except STRIP.
5.3 OUT is as built, apart from 3.2.
5.4 The 2 pt lane line along the box's top edge (the Minis ferry's 6.6) is drawn on EUCLID, RESETS and FILL, and on no other tab.

§6 A FILL ON THE STRIPS (Mini Melodic only)
6.1 On FILL a lane's bars and its strip are in view together, so the strip should show what the fill does. It does so on every tab that shows the strips. This is drawing only: nothing that plays changes, and outside a fill the strips draw as built.
6.2 A step whose time is inside a fill's region draws as the fill plays it, not as the pattern has it.
 - A fill can play a step more than once, or not at all. Go by the last of its turns to have started, or the first one coming if none has.
 - If that turn sounds, the step is a hit, with the chips and rank marks of the notes that turn plays. If it doesn't sound, or no turn plays the step, it's a rest.
 - A step that LAND plays is a hit, whatever the pattern has there.
 - A lit bar that CHANCE skips draws as the pattern has it.
6.3 The pass the strip shows is the one holding the step now playing, so a ×2 or ×4 fill can run through several.
6.4 Read it from the functions and seeds the FILL tab's roll uses, off the render thread, worked out once for each fill and not on every frame.
6.5 Keep whatever mark the build already has for a fill. If this can't be done without touching the engine, leave the strips as built and tell Paul.

§7 THE KEY AND THE CHORDS
7.1 As MM2's §6, in the new frames: the key block takes the lanes panel and the chord grid takes the box, in every shape. The tab bar stays.
7.2 While they're open, no tab is lit. A second tap on the key button brings back the tab, and the four lanes or the open lane, as they were. A tap on a tab closes them and shows that tab. LOAD or settings closes them too.

§8 ONE FILL PER LANE (both Minis)
8.1 A lane's fill is Fourfold's fill 1. The tabs 1 and 2, the second row of bars, the number strip and the row's frame aren't drawn. fillEdit is always 1, and nothing in a Mini creates fill2.
8.2 As a document loads into a Mini, by every path in (g), fill2 is cleared on every lane. This is on the terms of the Minis ferry's 8.3: in memory, not an undo step, and the file isn't touched unless the user saves over it. A bar lit only for fill 2 then has no fill, and a bar lit for both plays fill 1 every time. On a DRUM lane the lit drums, ORDER and LAND are fill 1's.
8.3 Factory presets as the Minis ferry's 9.5: one with a second fill doesn't sound the same, so it isn't listed.
8.4 The roll row is FILL TAB V2's again (3.1 to 3.9): FILL, one button for each bar with its number chip, LOOP. Its height is 22% of the view's, held between 56 and 84. FILL is 44 wide, its lamp above its word; 3; the bars, 3 apart, or 2 at LOOP 16; 3; LOOP, 38 wide.
8.5 Notes in a bar are as V2's 3.6, with a rank up to 5.5 tall. A note is 0.6 shorter than its rank, and never under 2.2 tall or 1.8 wide. A DRUM lane's bar has FILL POOL §5's six rows.
8.6 The control rows are as built, four equal rows sharing the rest, 6 apart and 6 below the bars, with 4 between tiles. A tile's keys run from 18 below its top to 4 above its foot. LENGTH takes 62% of its half and RUSH the rest, so that LENGTH's keys are as wide as SPEED's. A DRUM lane keeps its own rows (FILL · DRUMS and FILL POOL).
8.7 To check against, in Mini Melodic and 2.14's columns:

 at W × H         346 × 307     498 × 371     378 × 340     360 × 294     500 × 250
 FILL             44 × 67.5     44 × 81.6     44 × 74.8     44 × 64.7     44 × 56
 a bar, LOOP 8    29.6 × 67.5   48.6 × 81.6   33.6 × 74.8   31.4 × 64.7   48.9 × 56
 a bar, LOOP 16   14.3 × 67.5   23.8 × 81.6   16.3 × 74.8   15.1 × 64.7   23.9 × 56
 a control row    53.9 tall     66.3 tall     60.3 tall     51.3 tall     42.5 tall
 a SPEED key      31 × 31.9     46.2 × 44.3   34.2 × 38.3   32.4 × 29.3   46.4 × 20.5

 Mini Drums' views don't change size: at 378 × 289 the roll row is 63.6 tall and a control row 50.4.

§9 VOICEOVER AND THEMES
9.1 Reading order: transport, header, the lanes, the box, the tab bar. With a lane open, the four numbers and then its settings take the lanes' place. With the key and the chords open, as MM2's 10.1.
9.2 A number: "Lane 2", value "1/16 triplet". On EUCLID, RESETS and FILL the chosen one has the selected trait. On RIFF, STACK, VEL and GATE each reads expanded or collapsed.
9.3 The tabs are a tab bar, with the selected trait on the lit one: "Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill", "Outputs".
9.4 The page announces what it changed to: "Riff grid", "Lane 2, riff", "Lane 2, Euclid", "Outputs", "Key and chords".
9.5 The bars on FILL read as FILL TAB V2's 8.1. The key button is as MM2's 10.4.
9.6 Everything new uses the app's colour tokens and works in light mode. The hex values here are dark mode's.

§10 TESTS (macOS target unless noted)
1. FOURFOLD IS UNTOUCHED: every golden document, preset and scene gives the output captured in step (2), its harness pictures are identical, and opening and saving a document writes the same bytes.
2. THE MINIS PLAY THE SAME: every golden with no second fill gives the output captured in step (2) in each Mini, and saves the same bytes as it did then.
3. A SECOND FILL IS CLEARED: documents with bars lit for fill 1 only, fill 2 only and both; at LOOP 4, 8 and 16; with CHANCE, LAND and LENGTH set differently in the two; and on DRUM lanes with different lit drums and ORDER. By every path in (g), each plays 64 bars in the Mini exactly as Fourfold plays the same document with fill2 taken out. The file's bytes don't change and there's no undo step. Saved from the Mini and opened in Fourfold, it sounds as it did in the Mini. Use documents that the Minis' other loading rules don't change.
4. ONE ROW OF BARS: each bar's notes are what the engine plays there (FILL TAB V2's test 9, and FILL POOL's test 15 on DRUM lanes). A tap lights that bar and is one undo step. No view, gesture, menu, undo or VoiceOver action reaches a second fill.
5. MINI DRUMS: its pictures are identical to step (2)'s, except on FILL.
6. FRAMES: the tables in 2.14, 4.9, 5.1 and 8.7 hold. At every size in the Minis ferry's test 7, at 370 × 689 and 355 × 657 with 18 at the bottom, and at 522 × 782, 800 × 318 and 1194 × 250 with no safe area, nothing overlaps or clips and the shape is the right one.
7. SHAPES: UPRIGHT to SIDE and back, and SIDE to STRIP and back, on every tab, with a lane open and with the key and chords open, end on the frames a fresh layout gives, with everything in 2.13 kept.
8. NOTHING MOVES: opening, changing and closing a lane on each of the four grid tabs leaves the header, the box, the tab bar and the numbers' frames where they were.
9. EVERY WAY IN AND OUT: from every tab, with a lane open and not, tap every tab, every number, the key button, LOAD and settings. Each ends where 2.10, 2.11, 3.2, 3.3 and 7.2 say. None of it enters the document or undo.
10. THE OPEN LANE'S CONTROLS: each writes the field the built tab's control writes, with the same undo. PLAY there, on the strip and on another tab agree at once.
11. TOUCHES: with a lane open, no touch in the lanes panel reaches a strip, and the grid takes edits as usual.
12. FILLS ON THE STRIPS: for every SPEED, LENGTH, ORDER and HITS, with RUSH, NOTES, RANKS, BREAK and LAND, on bars that CHANCE plays and skips, each step in the region is a hit or a rest with the ranks the engine plays on the turn 6.2 names. Fourfold's strips and Mini Drums' don't change.
13. NOTHING HIDDEN: in each Mini, no view, gesture, menu or VoiceOver action reaches the second fill, or anything else the Minis ferry and MM2 hide.
14. TEXT: eight tabs on a 343-wide page and in STRIP's column, "1/32T" under a number, the longest key name, three-character chord names at 16 STEPS, and the longest gate values. Nothing clips.
15. PICTURES, dark and light: every tab in all three shapes, with four lanes and, on the four grid tabs, with a lane open; each walk's controls; the key and the chords; LOAD and settings; a fill playing; and Mini Drums' FILL in all three shapes. Stopped and playing. Look at every one.
16. iOS: every target builds. No locks or allocation on the render thread. Existing tests pass; list any you change, with why.

§11 ACCEPTANCE (check each against this text before calling it done)
- One row of eight tabs is on the page whatever is open, and one tap reaches any of them.
- The four lanes and the riff grid are in view together, and so are the lanes and each other grid.
- On RIFF, STACK, VEL and GATE a lane's number puts its settings where the lanes were. The grid and the numbers don't move. The number again, or the lit tab, brings the lanes back.
- With lane 2 open on RIFF, a tap on STACK shows lane 2's stack settings with the stack grid.
- On EUCLID, RESETS and FILL the four lanes stay in view with one lane's settings, and a number changes which lane.
- FILL has one row of bars in both Minis, and what's lit there is what plays.
- Turn the phone and nothing changes but where the blocks are.
- Fourfold looks, plays, saves and loads exactly as before. So does Mini Drums, except for its one fill.
- Labels and values only.
- The work is on feature/mini-split, pushed, not merged and not shipped.

§12 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- Eight tabs across a phone, 44.75 × 38 in AUM, are easy to hit without setting off the home gesture.
- With a lane open, it's obvious which lane it is and how to get the four back.
- The other lanes' numbers lighting up reads as those lanes playing, not as a selection.
- In an open lane on a phone, RIFF's direction keys and ADVANCE EVERY, and a walk's LEN, STRIDE, SHIFT and FLIP, are still comfortable.
- VEL and GATE can be told apart at a glance.
- A fill is easy to follow on the lane's strip, and the change back to the pattern isn't jumpy.
- FILL's bars are easy to hit at LOOP 16, about 14 wide.

§13 REPORT BACK (in your reply)
1. The commit you branched from, then tests 1 to 3 with any difference at all.
2. The findings, with file:line, and what the line in Paul's screenshot is.
3. Any control on those four lane tabs that §4 doesn't name, and where it went.
4. The smallest size of each shape, and every difference from the four tables.
5. What the strips now show of a fill, and what that costs in a frame.
6. Each Mini's factory presets now, and which went because of a second fill.
7. Every DECISION as a one-line question, shortest first, and every FLOOR row.
8. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: this split in Mini Drums; any change to Fourfold or the engine; cutting RESETS down; the insides of LOAD and settings; TIME's pop-over; price, bundle, icons and the App Store listing; anything not named here. When done, update the status log and pending tasks on the branch.
