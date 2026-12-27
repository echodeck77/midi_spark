FERRY: FOURFOLD MINIS: Mini Melodic moves to its ratified layout, Mini Drums joins it, and both work upright, on their side and in a short, wide plug-in window, with no input and, in Mini Melodic, one chord grid for every lane

Ratified by Paul, 2026-12-27, in chat with Claude ("I" below), from the "Fourfold Minis" design canvas: 13 boards, both Minis in three shapes. This text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Paul may give you a PDF of the boards. Its notes, chords and settings are samples, its built views are my copies from earlier ferries, and where it disagrees with this text, this text wins. Sizes are in pt. Names come from earlier ferries; search for them, don't trust them. "As built" means Fourfold's source as it stands. Where source disagrees about something that already exists (a colour, a type size, how a view draws), source wins; report each difference. The layouts here are new, and source doesn't override them. Do not guess; report.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Nothing here changes what Fourfold's own app and plug-in show, play, save or load, at any size. If something below can't be built without breaking this, stop and report.

BRANCH: feature/minis, from the newest branch that has both the Mini and OUT GRID. Say which, and its commit. Push it; merge nothing and ship nothing until Paul says. Don't touch any submitted or released build.

READ THIS FIRST

1. What I can't see. I haven't seen the source, your commits, or anything Paul changed with you directly, and the status log I can read stops at 2026-10-14. Paul also says he may not have passed every ferry on to you. So don't take a ferry as received because it's named here. What this build needs from each is written out below.

2. What is there already, as far as I know. Fourfold 1.1.0 is on the App Store: iPad only, AUv3 and standalone, with MELODIC and DRUM modes. On 25 December I wrote FOURFOLD MINI MELODIC SEQUENCER 1 (claude/ferry-mini-melodic.md, branch feature/mini-melodic; "MINI 1" below): a second app and plug-in from Fourfold's sources, iPhone, portrait and MELODIC only. Paul now has a Mini on his iPhone. I don't know how closely it follows MINI 1. Everything in MINI 1 that still holds is repeated here, so you don't need it. Where they differ, this text wins.

3. What a Mini is. Four lane strips, always on screen, each with its two PLAY buttons and an edit button, and one box. The box shows the grids that all four lanes share. Tap a lane's edit button and it shows that lane's own tabs instead, in the lane's colour. It is cut down on purpose: its job is to lead people to Fourfold.

4. What Paul has decided since MINI 1 (27 December unless dated):
 - Two Minis, Fourfold Mini Melodic and Fourfold Mini Drums, as separate apps beside Fourfold.
 - Both work horizontally and vertically. MINI 1 was portrait only.
 - Random, lock, MIX, ALT, CC and all input are out of both. RATCH was already out (25 December).
 - Mini Melodic plays from one chord grid.
 - OUT stays in both.
 - In the short, wide window a lane's tabs run down one column.
 - He likes iPad owners being able to try a Mini cheaply, and wants a small view for hosts that don't give a plug-in the full screen. One of the ratified shapes is for that, so the Minis run on iPad too.
 - He has stopped Compact. Build nothing new on it, and never have Fourfold turn into a Mini at small sizes.
 - Labels and values only: no explanatory text anywhere in the interface.

5. The ferries this leans on. For each one, tell Paul first: in source (which commit), on a branch (which one, merged or not), or never received. He will send what's missing.
 NEEDED. If one is missing, stop and ask for it:
 - OUT GRID (24 Dec, claude/ferry-out-grid.md, feature/out-grid). The MUTE tab became OUT: outputs A to D down, lanes 1 to 4 across, two buttons in each cell.
 - VELOCITY TAB V2 and GATE TAB (8 and 9 Dec, claude/ferry-velocity-tab-v2.md, claude/ferry-gate-tab.md). The VELOCITY and GATE lane tabs, and one grid tab with GATE's 8 × 4 cells above VEL's. I think both are in 1.1.0.
 ON THE BOARDS, BUT NOT PART OF THIS BUILD. Each changes Fourfold too and has its own branch. If one is missing, build with the view as it stands and carry on. The Minis share those views, so the change arrives when it is merged:
 - LANE STRIP TIDY (26 Dec, claude/ferry-lane-strip-tidy.md, feature/lane-strip-tidy). The strip's look: no outline on the PLAY buttons, each button's rail as its own edge, a number on every chip, a line for the riff's rank and a dot for the stack's.
 - KIT ORDER BARS (27 Dec, claude/ferry-kit-order-bars.md, feature/kit-order-bars). Small bars in every KIT cell that show when it plays in the pass.
 SAME VIEWS. Say if one is unmerged, and where it will conflict:
 - LIVE DISPLAY FIXES (24 Dec, claude/ferry-live-display-fixes.md, fix/live-displays). What the strips, grids and OUT show while notes sound.
 - PAGE HEIGHT (24 Dec, claude/ferry-load-page-height.md, fix/page-height). The page takes its size from the view's bounds, and the keyboard never changes it. 3.1 holds the Minis to that either way.
 - DRUM RATCH LANES (24 Dec, claude/ferry-drum-ratch-lanes.md, feature/drum-ratch-lanes). A RATCH lane tab in DRUM mode. If it's in, Mini Drums hides it.
 - GATE ABS | REL (22 Dec, claude/ferry-gate-relative.md, feature/gate-modes). New controls on the GATE and VELOCITY tabs. The Minis show whichever version is in source.
 NOTHING HERE DEPENDS ON THESE. Say whether you have them anyway, so Paul knows what he missed: CC PARTS (27 Dec); CONTROLLER STEP 1, REEL PAGE and LOADED LANES PLAY (24 Dec); DRUM TEMPLATES V2 AMENDMENT 1 (22 Dec); SCENES PUNCH (21 Dec); SEQ MODE and FILL TWO AMENDMENT 1 (20 Dec).

MY CHOICES, NOT PAUL'S (build them; he may change them): the names under the icons (1.3); sizes on a full-screen iPad (3.8); where RESETS' ALL row goes (6.9); how a borrowed or coloured chord shows (7.6); what loading a document changes (8.3, 9.3); hidden settings that still play (9.2); which factory presets a Mini lists (9.5); where LOAD and settings open (10.2).

FIRST, FIND OUT (Plan Mode; report with file:line before changing anything)
(a) The Mini as built: its targets, bundle IDs, plug-in type, subtype and name, device family and orientations; how it differs from MINI 1; and anything in it that Paul changed on purpose.
(b) Its product switch and feature set, if it has them, and everything they hide.
(c) Its layout function, and every reader of its frames.
(d) Every control on MELODIC's POOL tab, and where else each can be reached. Mini Melodic drops that tab. If anything besides the sources and TEST can be reached only there, stop and tell Paul. Also what HARMONY still does in DRUM mode, if anything, because neither Mini has that page.
(e) A lane's sources: the fields, a new lane's defaults, every reader, and what a lane plays from chord grid 1 alone. What a new session's grid 1 holds.
(f) Chord grid 1 on the HARMONY page: its cells, STEPS, the TIME pill and its pop-over, their setters and undo, and how a borrowed or coloured column is stored.
(g) Every path by which arriving MIDI reaches anything: the pool, HOLD, LATCH, ROOT, the lamp, the reel, anything passed straight through.
(h) LOCK, REVERT, SEQ and MIX's solo: what each can do to a session while its controls can't be reached.
(i) Each factory preset: its mode, its sources, and anything in 2.4 it uses.
(j) Each lane tab's card body, without its lane strip: its smallest width and height. RESETS with and without the ALL row.
(k) LOAD and settings: what is on them now, and their smallest sizes.
(l) What the plug-in tells a host about its size (supportedViewConfigurations, preferredContentSize). The view sizes you can measure in AUM on an iPhone, and any in the diagnostics bundles.
(m) The parameter list: every parameter that belongs to something in 2.4. Report only.
(n) The apps' MIDI source names and unique IDs.
(o) Whether LAYOUT AT EVERY SIZE 1's render harness exists (21 Nov, claude/ferry-layout-sizes-1.md). If it doesn't, say how you'll give Paul pictures.

BUILD ORDER, committing at each green step
(1) The list in READ THIS FIRST 5, and the findings. Send both. Stop only if something marked NEEDED is missing.
(2) On the branch point, capture every golden document's output and Fourfold's harness pictures.
(3) The two products and what they hide (§1, §2) with tests 1 and 5.
(4) One chord grid, no input, and loading (§8, §9) with tests 2, 3, 4, 6 and 14.
(5) The page (§3) with tests 7 and 8.
(6) Header, lanes and box (§4 to §6) with tests 9, 10 and 13.
(7) CHORDS and the key (§7) with tests 11 and 12.
Then render both Minis in all three shapes, every grid tab and every lane tab, push, and STOP. Give Paul the pictures and wait for his word.
(8) LOAD and settings (§10).
(9) VoiceOver and light mode (§11), then the remaining tests.
Rerun test 1 at every step, and test 2 from (4) on.

§1 THE TWO PRODUCTS
1.1 Mini Melodic is the Mini that exists. Mini Drums is a new app and extension made the same way: Fourfold's source files, by target membership. No copies, no framework.
1.2 Mini Melodic keeps the bundle IDs and plug-in subtype it has, so the one on Paul's phone updates in place. Propose Mini Drums' in the same convention: type aumi, Fourfold's manufacturer, and a subtype that neither Fourfold nor Mini Melodic uses. All of them stay provisional until Paul confirms them, because they can never change once released.
1.3 Plug-in names: "Fourfold Mini Melodic" and "Fourfold Mini Drums", in Fourfold's built format. Under the icons: "Mini Melodic" and "Mini Drums". Each app's MIDI sources carry its own name and have their own unique IDs, so three apps on one iPad can be told apart.
1.4 iPhone and iPad, app and extension both. The apps turn with the device: upright and both sides on iPhone, every way up on iPad. iPad support can't be withdrawn once a version with it has shipped. Nothing ships from here, so that is still Paul's to confirm.
1.5 The extension accepts every size and view configuration a host offers. It holds one plug-in, with no Controller entry.
1.6 One value says which product is running: Fourfold, Mini Melodic or Mini Drums. It is set per target and read in one place, and everything a Mini hides is read from a feature set made from it. The render code never reads it.
1.7 The outputs (ALL, A to D), the parameter list and its addresses are Fourfold's.

§2 WHAT EACH MINI HAS
2.1 Grid tabs. Mini Melodic: CHORDS (§7), RIFF, STACK, the velocity and gate grid, OUT. Mini Drums: KIT, the velocity and gate grid, OUT.
2.2 Lane tabs. Mini Melodic: EUCLID, RIFF, STACK, VELOCITY, GATE, RESETS, FILL. Mini Drums: POOL, EUCLID, KIT, VELOCITY, GATE, RESETS, FILL. Built labels win, and the built order if it differs.
2.3 Mini Melodic has no POOL tab. Without sources, only each part's outputs and OCT were left on it. OUT has the outputs, and the RIFF and STACK tabs have both (check with (d)). Mini Drums keeps POOL, because its drum and kit notes are chosen there.
2.4 Hidden in both: MELODIC | DRUM, the logo, HARMONY, HOLD, LATCH, the MIDI lamp, random, lock, MIX, ALT, RATCH in both its places, CC, SCENES, SEQ, the reel, and lane copy and compare. Hide, don't delete.
2.5 Nothing in a Mini leads to anything hidden: no long press, menu, pop-up or VoiceOver action.

§3 THE PAGE
3.1 One function lays out a Mini at every size. It takes the view's current bounds less the real safe area ("the room"), the product, and whether this is the app or the plug-in. It gives a shape, a scale and every frame. The keyboard never changes the room. Fourfold never uses this function. Start from MINI 1's PHONE class if it was built.
3.2 Four blocks: the transport row (apps only, because a host has its own), the header, the lanes panel and the box.
3.3 Three shapes:
 - UPRIGHT, when the room is at least as tall as it is wide. One column: transport, header, lanes, box. 6 between blocks and 6 from the room's edges. The box takes what's left.
 - SIDE, when the room is wider than it is tall. Two equal columns, 6 apart. The leading one has the transport, header and lanes, and the lanes take what's left. The trailing one is the box, at full height. 6 from the room's top and bottom, and 6 from a side that has no safe-area inset.
 - STRIP, for a plug-in window in which SIDE would leave the box's view (6.2) under 250 tall. As SIDE, with these differences: 4 between blocks and at the edges, a leading column 18 wider than the trailing one, and the box's tabs in a column down its leading side. If that leaves the view under 360 wide, the leading column gives up width, down to 360.
3.4 The app never uses STRIP, which has no place for its transport row.
3.5 The 250 is my figure: eight rows at Fourfold's 24 floor, their gaps, and RIFF's rails. Check it against the tallest lane tab in (j), RESETS' ALL row aside, and use whichever is larger.
3.6 In UPRIGHT the strips are TALL (5.3) if the view keeps that height, otherwise SHORT (5.4). In SIDE and STRIP they are always SHORT. By my sums the app has TALL strips from 390 × 844 up, and SHORT ones on 375-wide phones.
3.7 Below a shape's smallest workable size, lay it out at that size and scale the whole page to fit, centred, never above 1×. Never shrink text or controls to make something fit.
3.8 A full-screen iPad isn't on the boards. There the page grows up to these limits: a column 600 wide, a strip 96 tall, the box 600 tall. Past them it sits centred on its ground colour. In SIDE the box is never taller than the leading column. Give Paul pictures before polishing it. Keep the transport row clear of iPad's window controls, as Fourfold's app does; if it doesn't, report it.
3.9 A change of size or shape moves the blocks and nothing else. The box's state, the tabs, the lane being edited, an open page, the document and undo all stay.
3.10 The three drawn sizes, to check your frames against (x, y, width × height):

                  UPRIGHT 402 × 874    SIDE 874 × 402       STRIP 1194 × 270
 safe area        62 top, 34 bottom    62 each side,        none
                                       20 top and bottom
 transport        6, 68, 390 × 44      62, 26, 372 × 44     none
 header           6, 118, 390 × 44     62, 76, 372 × 44     4, 4, 600 × 44
 lanes panel      6, 168, 390 × 313    62, 126, 372 × 250   4, 52, 600 × 214
 box              6, 487, 390 × 347    440, 26, 372 × 350   608, 4, 582 × 262
 each strip       74 tall              57.75 tall           49.25 tall
 a step, of 16    15.6 wide            12.7 wide            27.1 wide
 the box's view   378 × 289            360 × 292            480 × 250
 CHORDS, RIFF     39.6 × 28            37.4 × 28.4          52.4 × 24.3
 STACK, KIT       82.3 × 30.6          77.8 × 31            107.8 × 25.8
 VEL and GATE     39.6 × 28            37.4 × 28.4          52.4 × 24.1
 OUT buttons      39.5 × 61.3          37.3 × 62            52.3 × 51.5

§4 THE HEADER AND THE TRANSPORT ROW
4.1 The header is one row, 44 tall, 4 between items.
 - UPRIGHT: the PLAY RIFF master, undo, redo, the key button, LOAD, settings, the PLAY STACK master.
 - SIDE and STRIP: settings, the PLAY RIFF master, undo, redo, the key button, LOAD, the PLAY STACK master.
4.2 The masters' contents line up with the PLAY buttons below them. In UPRIGHT each master runs from the panel's edge to the inner edge of that column, 51 wide. In SIDE and STRIP settings stands over the edit buttons (30 and 29 wide), the leading master is 44 wide, and the trailing one runs out to the panel's edge (52 and 51).
4.3 A master shows the play triangle with the four lanes' pips in one row beside it, and its part's name below (RIFF and STACK, or DRUM and KIT). It works as Fourfold's header masters do (HEADER V2, 19 Nov): a gate over the lanes' own PLAY states, which it never writes.
4.4 undo, redo and LOAD are 36 wide, or 44 in STRIP. In UPRIGHT settings is 36 too. The key button takes the rest: 120, 114 and 320 at the drawn sizes.
4.5 The key button shows the key in full ("C MINOR"), a divider, the chord playing now, and a chevron. In STRIP it also shows the next chord, dimmed. If the key's name leaves too little room, the chord goes, never the key. No grid number and no lamp. It opens the key panel (7.7).
4.6 Mini Drums has no key button. Its undo, redo and LOAD, with settings in UPRIGHT, share the space equally, up to 76 each. Any left over goes before LOAD.
4.7 The transport row, leading to trailing: play 44, 4, stop 44, 10, the tempo with 44-wide − and + targets taking the rest, 10, the metronome 40, 10, then bar · beat over one pip per beat, 76. Each works as in Fourfold's app. No Link button.
4.8 Icons, colours and type as built. The boards use JetBrains Mono and Inter only because the canvas has them. Settings is the built gear. Targets in §4 and §5 that are under 44 wide or tall are as drawn: list them as FLOOR rows.

§5 THE LANES
5.1 The panel: fill #141518, radius 12, four strips 3 apart, lanes 1 to 4 from the top, padding 4 (5 in SIDE). A strip: fill #1D1E22, radius 10. The strips share the panel's height equally.
5.2 The strip is Fourfold's lane strip, the same view: hits, rests, chips, rails, rank marks, the playhead, the PLAY buttons and every gesture. It leaves out marks for what a Mini hides: the CC trace, RATCH ticks and the lock badge. Touching the steps never opens a lane.
5.3 TALL: 74, padding 3. The leading column, 44 wide: PLAY RIFF (or DRUM), 41 tall, at the top; 3; the edit button, 24 tall. The trailing column, 44 wide: the count, 24 tall; 3; PLAY STACK (or KIT), 41 tall, at the bottom. So each PLAY button touches its own rail. MINI 1 had the edit button on top. In a strip taller than 74 the PLAY buttons take the extra. The steps start 4.5 after the leading column and end 4 before the trailing one.
5.4 SHORT: 50 in UPRIGHT. Padding 2 above and below, 3 at the sides. From the leading edge: the edit button, 22 wide; 4; PLAY RIFF, 44; 4.5; the steps; 4; PLAY STACK, 44. All take the strip's full height. No count.
5.5 The edit button: the lane's number, 12 heavy, radius 7. Off: fill #2A2D34, the number in lane100. On: fill lane100, the number #111214. It can be hit over at least 44 × 30 in TALL, and 27 wide by the strip's height in SHORT.
5.6 The strip of the lane being edited: a gradient from lane100 at 18% at its leading edge to the strip's fill at 55% of its width, and a 1 pt inner stroke of lane100 at 55%. No strip has it while the box shows a grid or the key panel.
5.7 Rests are white at 7.5% over the strip, and 20% under the playhead. TIDY's #212329 all but disappears on this fill. Light mode: as built.
5.8 The count: hits, a slash, steps ("5/16"), 10 heavy, #AAB0BA, centred, live.

§6 THE BOX
6.1 The built panel fill, radius 12, padding 6. It shows one of three things: a grid, a lane's tab, or the key panel (Mini Melodic).
6.2 Its tabs are one container, control fill, radius 9. The selected tab is a tile inside it, radius 7. In UPRIGHT and SIDE the tabs are one row across the top, 40 tall. In STRIP they are one column down the leading side, 84 wide and the full height, with equal cells. Then 6, then the view, which takes the rest.
6.3 In the row, grid tabs are equal widths, 10 heavy. Lane tabs are 9 heavy, and each cell is as wide as its word plus the same padding for all, never under 44. In the column both are 10 heavy. The selected tile is #DFE3EA with dark ink for a grid, and lane100 with #111214 for a lane. No label truncates at 375 wide.
6.4 A tap on lane n's edit button shows lane n's tabs. A tap on it again goes back to the grid. Another lane's edit button changes the lane and keeps the tab. The four lanes share one selected tab.
6.5 First launch opens on CHORDS, or KIT in Mini Drums. The first lane tab shown is EUCLID, or KIT in Mini Drums. All of this is view state: not in the document and not in undo.
6.6 While it shows a lane, a 2 pt line in lane100 runs along the box's top edge, 12 in from each side.
6.7 Grids are as built, at the view's frame, and their ribbons, TUTTI, LOOP and CHANCE work. So that rows keep to 24: RIFF's % button and rails are 41 tall together, or 32 in a view 270 tall or less; the lane headers over STACK and KIT are 20; and the velocity and gate grid's two footers are 16.5, or 14.5 at 270 or less.
6.8 A lane tab is Fourfold's card for that tab, without the card's own lane strip. Where the view is bigger than the card's body (about 359 × 232 on iPad), buttons, sliders and gaps take the extra, and text stays its size. At the drawn sizes no control on a lane tab is under its Fourfold size. The KIT tab keeps MAX, which the boards leave out. Pop-ups (RANKS, the fill pool, template lists, value strips) open inside the view.
6.9 RESETS: the ALL row, 46 tall, goes at the top of the tab, then 6, then the lane's card. By my sums that needs a view of about 284: there is room at 402 × 874 and on SIDE, but not at 390 × 844 or 393 × 852, nor in STRIP. Where it doesn't fit, leave the ALL row out and report where, as a DECISION. Paul may cut RESETS down to ALL on its own.

§7 CHORDS AND THE KEY (Mini Melodic only)
7.1 CHORDS is a grid tab on exactly RIFF's frame: labels 36 wide, 4, then the columns; eight rows, 3 apart; a foot as tall as RIFF's. The rows are the key's seven chords in the built order, then REST. There are no borrowed rows and no colour rows: with the borrowed ones the rows would be under 20 tall.
7.2 One column for each of STEPS (1 to 16), sharing the width, 3 apart, or 2 with more than ten columns. Fewer STEPS hides columns without clearing them, as built.
7.3 It is Fourfold's chord grid 1: the same data, setters, undo and playing column. Only the view is new.
7.4 Cells: unlit, lit and playing as the built grid's colours. A lit cell carries its chord's name in dark ink, 12.5 heavy, or 9 in cells under 28 wide; a name that doesn't fit is left out. The lit cell that is playing also has a 1.5 pt #F2F4F7 edge. A lit REST cell is #5C626C with no name.
7.5 The foot is two tiles, 4 apart. The first shows ADVANCE as the built pill writes it ("TIME 1/1") with a chevron, and opens the built pop-over, with its ADVANCE and RESTART rows, inside the view. The second is − n STEPS +, with 44-wide targets.
7.6 A loaded column can hold a chord this grid has no row for. It plays as saved. A borrowed chord shows on the row with the same number (V on v, ♭VI on vi), as its name in the lit colour in a cell with no fill and a 1.5 pt edge of that colour. A coloured chord (7, 9, 6, ADD9, SUS2, SUS4) lights its row as usual, with its full name. A tap on any cell sets that row's plain chord and clears the rest, in one undo step.
7.7 The key panel opens in the box, with no tab selected. Two rows of six roots (C to F, then F♯ to B), 12, then two rows of four scales: MAJOR, MINOR, HARM MIN, MEL MIN; DORIAN, PHRYGIAN, LYDIAN, MIXOLYD. Built labels win. 4 between keys; a root row takes 27% of the height that's left and a scale row 23%. Looks as HARMONY's keys, with a dot on each note in the scale. They write what HARMONY's root and scale write, with the same undo, and the panel stays open after a tap.
7.8 Only seven-note scales are offered, because CHORDS needs seven chords. A loaded document in another scale plays as saved, the header names it, and no scale is lit.
7.9 A second tap on the key button closes the panel and brings back what the box showed before. A tab, an edit button, LOAD or settings closes it too.

§8 ONE CHORD GRID, NO INPUT
8.1 In Mini Melodic every lane's notes come from chord grid 1 and nothing else. There is no MIDI IN, PICK, KEY or grid 2, and nowhere to choose one.
8.2 A new session is Fourfold's, with every lane on grid 1 alone. If its grid 1 would play nothing, that is a DECISION.
8.3 As a document loads into Mini Melodic, every lane is set to grid 1 alone, in memory. It isn't an undo step, and the file isn't touched unless the user saves over it. So what CHORDS shows is what plays, and a preset saved in the Mini sounds the same in Fourfold.
8.4 In both Minis, MIDI that arrives does nothing: notes, pedal, CCs, all-notes-off. The plug-in keeps the MIDI input its type has, and the app opens none. If 8.3 leaves any path from (g) open, close it where MIDI comes in, not in the engine. Host transport, tempo and parameters work as in Fourfold.

§9 LOADED DOCUMENTS
9.1 The document format is Fourfold's. A preset or session saved in a Mini opens in Fourfold with no conversion.
9.2 Settings a Mini hides still play as saved, and are saved back unchanged: MIX (Paul, 25 December), and in the same way ALT, RATCH, CC, painted mutes, and borrowed and coloured chords.
9.3 Nothing hidden may undo what the user does on screen. As a document loads into a Mini, every lane is unlocked, REVERT is off and no sequence runs, on 8.3's terms. List anything else that could do this. A latched MIX solo is one: keep it as saved and report what the user sees.
9.4 Each Mini opens only its own mode, and LOAD lists only that mode's presets. A document in the other mode is refused and changes nothing. What the user sees then is a DECISION, unless Paul has already made it.
9.5 Factory presets: those in that mode that use nothing in 2.4 and sound the same in the Mini as in Fourfold with no keys held. Report both lists. Fewer than eight in either is a DECISION.

§10 LOAD AND SETTINGS
10.1 Neither is on the boards. Build them plainly, as built in Fourfold, and show Paul before polishing.
10.2 In UPRIGHT each fills the page below the header. In SIDE and STRIP each fills the box, so the lanes stay in view. One is open at a time, and the engine keeps running. If one doesn't fit, only its content scrolls.
10.3 Settings has no MIDI IN tab. As far as I know that leaves a MIDI channel for each output, ALL NOTES OFF, MIN NOTE, and what happens when the host stops. Keep whatever else is there now, unless it belongs to something in 2.4.
10.4 A text field stays visible while the user types in it.

§11 VOICEOVER, THEMES, DIAGNOSTICS
11.1 Reading order: transport, header, the lanes (a group "Lanes": per strip the edit button, the first PLAY, the steps, the count, the second PLAY), then the box, tabs first.
11.2 The edit button: "Edit lane 2", selected when on. The count: "5 of 16 hits". The box announces "Grids", "Lane 2" or "Key" when it changes.
11.3 CHORDS cells and the key panel read as HARMONY's grid cells, roots and scales do, without a grid number.
11.4 Everything new uses the app's colour tokens and works in light mode. The hex values here are dark mode's.
11.5 Development settings and the diagnostics bundle work as built. info.json also says which product wrote it, its shape and its scale. That is how Paul will get real host window sizes.

§12 TESTS (macOS target unless noted)
1. FOURFOLD IS UNTOUCHED: every golden document, preset and scene gives the same output through Fourfold's targets as in step (2), Fourfold's harness pictures are identical at both iPad references and in Compact, and opening and saving a document writes the same bytes.
2. THE MINIS PLAY FOURFOLD'S DOCUMENTS: every golden in a Mini's mode that 8.3 and 9.3 don't change gives the same output in that Mini as in Fourfold, and saves back byte-identical.
3. One chord grid: documents with lanes on MIDI IN, PICK, KEY and grid 2, alone and mixed, load into Mini Melodic with every lane playing grid 1. The file's bytes don't change, and loading adds no undo step. Saved from the Mini and opened in Fourfold, each sounds as it did in the Mini.
4. No input: notes, CC 64, CC 123 and pitch bend sent into each Mini change no output, no stored value and nothing on screen. Host play, stop, tempo and a parameter change still work.
5. Nothing hidden: from every view, gesture, menu and VoiceOver action in each Mini, nothing in 2.4 can be reached.
6. Nothing bites: documents with locked lanes, REVERT on and a running sequence load as 9.3 says, and an edit made on screen is still there 64 bars later.
7. Frames. As app and as plug-in: 375 × 667, 375 × 812, 390 × 844, 393 × 852, 402 × 874, 420 × 912 and 440 × 956, upright and on their side, with their real insets; 744 × 1133, 834 × 1194, 1194 × 834 and 1366 × 1024. As plug-in with no insets: 1194 × 270, 1080 × 270, 834 × 270, 1194 × 335, and every size from (l). Nothing overlaps or clips, the shape is the one 3.3 gives, and 3.10's table holds.
8. Shapes: UPRIGHT to SIDE and back, and SIDE to STRIP and back, end on the frames a fresh layout gives, with everything in 3.9 kept.
9. The masters line up with the strips' PLAY buttons in every shape.
10. The box: edit on, edit off, lane to lane, the kept tab, and the key panel closing back to what was there. None of it enters the document or undo.
11. CHORDS: a tap writes what the same tap on HARMONY's grid 1 writes, in one undo step. STEPS 8 to 5 to 8 keeps columns 6 to 8. A borrowed and a coloured chord show as 7.6, and a tap replaces each with a plain one.
12. The key panel writes what HARMONY's root and scale write. A document in a pentatonic scale opens, plays and shows as 7.8.
13. OUT and the RIFF and STACK tabs' outputs write one field and agree. In Mini Drums, OUT and POOL's.
14. A document in the other mode is refused, and the session doesn't change.
15. Text: the longest key name, all seven lane tabs at 375 wide, and three-character chord names at 16 STEPS. Nothing clips.
16. Pictures, dark and light: every grid tab, every lane tab, the key panel, LOAD and settings in all three shapes, both Minis, stopped and playing. Look at every one.
17. iOS: both Minis' and both of Fourfold's targets build. No locks or allocation on the render thread. Existing tests pass; list any you change, with why.

§13 ACCEPTANCE (check each against this text before calling it done)
- Both Minis install on an iPhone, and beside Fourfold on an iPad. Each appears in AUM as its own plug-in.
- Turn the phone and the box moves from under the lanes to beside them. Nothing else changes and nothing stops.
- In a 1194 × 270 window the whole Mini fits at 1×, with the tabs in one column.
- The four lanes are always on screen, and their gestures work, except while LOAD or settings covers them in UPRIGHT.
- Mini Melodic opens on CHORDS, and every lane follows it.
- Playing a keyboard into a Mini does nothing.
- There is no way into random, lock, MIX, ALT, RATCH, CC, SCENES, SEQ, the reel or HARMONY.
- A preset saved in a Mini sounds the same in Fourfold.
- Fourfold looks, plays, saves and loads exactly as before.
- Labels and values only.
- The work is on feature/minis, pushed, not merged and not shipped.

§14 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- On its side, 16 steps at under 13 wide: drags feel right, and one hit can be tapped on and off.
- The edit button is easy to hit without catching the PLAY button beside or above it.
- It is obvious which lane the box belongs to, and how to get back to the grids.
- The 36-tall tabs in STRIP are easy to hit.
- Settings, 30 wide, and the 36-wide header buttons are comfortable.
- The Minis in AUM on an iPhone, upright and on its side, and in Logic for iPad: read the real window size from info.json.
- Nothing sits under the Dynamic Island or the home indicator, either way round.
- Everything reads in light mode.

§15 REPORT BACK (in your reply)
1. READ THIS FIRST 5's list: every ferry there, and whether you have it.
2. Tests 1 and 2, with any difference at all.
3. The findings, with file:line.
4. Mini Drums' proposed bundle IDs and subtype, and both plug-in names as AUM lists them.
5. The smallest size of each shape, and the scale at every size in test 7.
6. Every difference from 3.10's table.
7. Both factory preset lists.
8. Every DECISION as a one-line question, shortest first, and every FLOOR row.
9. Where this will conflict with unmerged branches.
10. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: price, bundle, icons, App Store listing and screenshots; sharing presets between the apps; the Controller working with a Mini; SCENES in a Mini; a built-in sound; Ableton Link; removing parameters; cutting RESETS down; any change to Fourfold or to the engine; anything not named here. When done, update the status log and pending tasks on the branch.
