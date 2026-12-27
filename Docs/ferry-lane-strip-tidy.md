FERRY: LANE STRIP TIDY: each PLAY button loses its outline and takes its rail as its own edge, the rail dims along the row, every chip gets a number you can read, and hits and rank marks stand out more, on MELODIC and DRUM lanes, dark and light

Chosen by Paul, 2026-12-26, in chat: look A on the "Fourfold lane strips" canvas, after his screen recording of the POOL tab (MELODIC, dark, iPad in AUM). DRUM lanes (§7) and light mode (§8) were drawn in the same look after he chose. The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Names come from earlier ferries; search for them, don't trust them. "As built" means main as it stands. What I say is there today I measured from the recording and from the guide's drum pictures, not from source: where source disagrees about an existing value, source wins; report each difference. The new values here are new, and source doesn't override them.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. This is drawing only. Every MIDI event out, from every document, is the same before and after. No stored field, default, gesture, touch area or undo step changes, no step moves, and nothing is converted on load.

Paul's aims, from chat: make the PLAY buttons and the Euclid lanes look better without compromising function or clarity. What the recording shows in the way: the rails carry two to six times as much lane colour as the hits; each running button is an outlined box, with a notch where its rail crosses the rounded corners; a resting hit's rank lines almost vanish; some chip numbers are dark on dark (down to 2.8:1), and stack chips on gaps have none. Labels and values only: no explanatory text anywhere in the interface.

Branch: feature/lane-strip-tidy, from main. Push it; merge nothing and ship nothing until Paul says. Don't touch any submitted or released build. LIVE DISPLAY FIXES (claude/ferry-live-display-fixes.md), DRUM RATCH LANES (claude/ferry-drum-ratch-lanes.md) and MINI MELODIC (claude/ferry-mini-melodic.md) draw this same strip: if any of them is under way or unmerged, say so before you start, and which branch you would build on. What the chips and marks show, and when, is theirs. This ferry changes only how they look.

Replaces, where they disagree:
- COMPACT LAYOUT (claude/ferry-compact-layout.md) 4.2 to 4.7: the buttons, the rails' colour, the chips' ink, hits, rests and the rank line.
- PLAY RAIL NOTE (claude/ferry-play-rail-note.md) §1, §2 and 4.2 to 4.4: the look of the tile, the rail and the note chip.
- LANE STRIP CLARITY (claude/ferry-lane-strip-clarity.md) 1.4, §3 and §4: slim chips' looks, stack numbers only where the rank changes, the rank bars' look.
- LIGHT MODE (claude/ferry-light-mode.md) 5.1 and 7.3, for this strip and its buttons only.
- DRUM LANE STRIP (claude/ferry-drum-lane-strip.md) 3.3 with SWAP | LAYER off, and DRUM RIFF (claude/ferry-drum-riff.md) 4.1's pill behind the number: §7.
Everything else in those ferries stands.

HOW TO WORK
Plan Mode first. Before changing anything, report with file:line:
(a) Every place that draws the lane strip or its PLAY buttons (the FULL cards, Compact, portrait, anything else), and which of them share one view.
(b) Every value in source that differs from what this text says is there today.
(c) Everything the strip can draw that this text doesn't name: the CC trace, the ANSWER line, ALT's outlines, fill marks, the lock badge, RATCH ticks, REPEAT and TIE chips, unpredicted stack slots, held drums, the look while dragged.
(d) On DRUM lanes: what draws with PLAY DRUM off, with PLAY KIT off and with SWAP | LAYER off, and how a kit drum on a rest is drawn.
Build order, committing at each green step: (1) the findings, and pictures of today's strip in test 5's states; (2) §1 to §3; (3) §4; (4) §5 and §6; (5) §7; (6) §8.

SIZES AND COLOURS
Sizes are in pt for a strip 44 tall. At another height keep the built rows, give the hits the rest, and centre each button's two lines as built. "Lane 20%" means 20% lane100 and 80% the ground the strip sits on, mixed and opaque: the card, or in Compact the strip's own fill (#1D1E22, selected or not). Hex values are dark mode's, on the card, for lanes 1 to 4. Light mode is §8. Make every number here a named constant.

§1 ROWS
1.1 As built. With both parts on, top to bottom: rail 2, gap 1, chips 9, gap 1, hits 18, gap 1, chips 9, gap 1, rail 2. Steps keep their x and width.
1.2 A part that is off has no rail and no chips, and the hits run right to that edge of the strip. MELODIC lanes do this today; DRUM lanes now do too (7.4).

§2 THE PLAY BUTTONS
2.1 On: fill lane 20% (#43262A #243A48 #433A25 #2E3F2F) and no outline. A lane100 band 2 tall runs the button's full width along its rail's edge: the top for RIFF and DRUM, the bottom for STACK and KIT. The two corners on that edge are square. The other two have radius 8.
2.2 Off: as built, with no outline and radius 8 on all four corners.
2.3 The note chip: 20 × 10, ending 6.5 before the button's trailing edge (it was 24 × 9), centred on the triangle's height, so both margins match. Digits 9 pt heavy, or 8 pt for three voices or more. §4 draws it.
2.4 RIFF, STACK, DRUM and KIT: all 9.5 pt heavy, 0.02 em, on today's line, starting 7 from the leading edge, under the triangle.
2.5 The triangle, the word PLAY, the pressed look and the touch area: as built.

§3 THE RAILS
3.1 Along the row, a part's rail is 2 tall, lane 42% (#733437 #335F77 #735F2C #486A42), square ended. RIFF and DRUM: from the button's inner edge to the last step's far edge. STACK and KIT: from the first step's near edge to the button's inner edge.
3.2 It meets the button's band with no gap. It shows that the part is on, running or stopped, as built.

§4 CHIPS (the rows' and the buttons')
4.1 Colours as built: the riff map, the grey ramp, and the DRUM and KIT buttons' own.
4.2 At rest: that colour mixed 26% towards the ground, opaque (it was 78% opacity). Sounding: the full colour, with the built 1 pt #F2F4F7 ring inside its edge.
4.3 Digits: #0D0F14 or #F2F4F7, whichever contrasts more with the chip as it is drawn at that moment. One function for every chip.
4.4 Every stack chip carries its number, on hits and on gaps, whatever the chip before it shows. A slot that can't be predicted stays blank until it plays, as built.
4.5 Several voices: one segment each, 1 apart, as built, with one ring round the whole chip. Space the digits inside the ring so none touches it. No digits where a segment is under 5.5 wide.
4.6 Radius 3, and 8 pt digits in the rows, as built.
4.7 Slim lanes (steps under 12 wide): chips 4 tall with no digits, as built, in 4.2's two looks, ring included.

§5 HITS, RESTS AND THE PLAYHEAD
5.1 A hit at rest: a vertical gradient from lane100 × 0.76 to lane100 × 0.62, each 8-bit channel: #B84444 to #963737, #4491B8 to #377696, #B89131 to #967628, #6AA557 to #578747.
5.2 The playing hit keeps its built fill and glow.
5.3 The 3 pt lane bar along the bottom of each hit goes, and the rank marks use the whole hit. DRUM lanes: 7.2.
5.4 Hits and rests: radius 24% of the step's width, at least 2 and at most 4.
5.5 Rests #212329 with no highlight; under the playhead #3B3F49. The 2 pt white cap as built.

§6 RANK MARKS (MELODIC lanes)
6.1 The same ranks at the same times as built, at every hit height (CLARITY 4.5's outlines go). Only the look changes: the riff's mark is a line and the stack's a dot, so shape tells them apart.
6.2 The centre of rank k's mark is 4 + (8.5 − k) × (h − 6.5) ÷ 8 below the hit's top, h being the hit's height. Round each mark's top edge to the nearest 0.5.
6.3 Riff: a line 2 tall, 2.5 in from each side of the hit (0 on slim lanes), round ended.
6.4 Stack, centred across the hit: a 4 × 4 dot for one voice, or a 5 × 2 bar for each of several. On slim lanes 3 × 3, or 3 × 2.
6.5 At rest #0D0F14 at 50%. While its note sounds, #FFFFFF.
6.6 Where a stack mark's centre is within 3.2 of the riff line's, a ring of the hit's mid colour, 1 wide (0.5 on slim lanes), separates them. The stack's mark draws on top.
6.7 If the CC trace is drawn on the strip, its dots become 2 across, so they can't be taken for stack marks.

§7 DRUM LANES
7.1 §1 to §5 apply, with DRUM for RIFF and KIT for STACK. There are no rank marks.
7.2 While a hit sounds, main drum or kit, it has a #F2F4F7 band 3 tall along its bottom, inside its rounded corners: today's white bar. At rest it has none.
7.3 The main drum's number over each hit: digits and colours as built. Its pill: radius 3 and 20 wide, but never wider than the step plus 1. On steps under 18 wide the digits are 10 pt. A playing number then sits inside its white pill.
7.4 With PLAY KIT or SWAP | LAYER off, the KIT rail and row go and the hits take the space, as 1.2. Today the rail stays and the row is empty (the guide's drum picture, lane 2). PLAY DRUM off does the same at the top.
7.5 A hit that won't sound because its part is off: 42%, as built.
7.6 Kit drums as built: the dotted edge on the hits they take, the outlined number under them, their sounding look, and a kit drum on a rest.

§8 LIGHT MODE (lanes 1 to 4; the named colours are LIGHT MODE §1's tokens)
8.1 The same shapes, sizes and rules, with these colours.
8.2 A button that is on: fill 2, with its band in ink. Off: as built.
8.3 The rail along the row: fill.
8.4 Hits at rest: #FCA29C to #EF8F89, #71CAF8 to #55BAEC, #DDB968 to #CFA84D, #9BCF8A to #88C075. Playing: #E97873 to #D76964, #19ACE7 to #009CD6, #C59711 to #B58700, #71B259 to #62A34A, with no glow. Today's fill 2 to fill is at most 1.1:1 against the rests. These are 1.5:1 or more.
8.5 Rests: rest cell B; under the playhead #B9BEC8. The cap, the ring, sounding marks and 7.2's band: sounding.
8.6 Rank marks at rest: the lane's ink at 72%.
8.7 Chips: the light riff map and grey ramp, by §4.

§9 STATES AND NEIGHBOURS
9.1 As built: stopped, cleared, both parts off, a muted or soloed-out lane, the change when a part goes on or off, Reduce Motion, VoiceOver.
9.2 Everything (c) finds draws as built over the new looks. If one can't be read on them, report it with a picture. Don't redesign it.
9.3 The header's PLAY masters, MIX's own strip, SEQ's row buttons, the grids and the reel don't change.

§10 TESTS (macOS target)
1. NOTHING SOUNDS DIFFERENT: every golden is unmodified, and opening and saving a document writes the same bytes as before.
2. Frames: every step, button and touch area equals its frame before, in every layout. Only the note chip (2.3), the hits' height with a part off (1.2) and DRUM lanes' rows (7.4) differ.
3. Digits: over all 64 riff colours, the 8 greys and the DRUM and KIT buttons' colours, at rest and sounding, dark and light, none is under 4.1:1. In dark mode at rest, the riff's ranks 1 and 2 and the stack's 1 to 4 take #F2F4F7, and the rest #0D0F14.
4. Marks in an 18-tall hit, measured from its top: the riff's line spans 3.5 to 5.5 at rank 8 and 14 to 16 at rank 1; the stack's dot 2.5 to 6.5 and 13 to 17. In hits 18 and 31 tall no mark touches the cap or leaves the hit.
5. Pictures, dark and light, FULL and Compact, at 8, 12 and 16 steps and slim: both parts, each alone, neither; stopped; the playhead on a hit and on a rest; one, two and three voices; a stack on NOTE and GAP; DRUM lanes on LAYER, on SWAP, with a kit drum on a rest, with PLAY KIT off and with PLAY DRUM off. Look at every one. Save them on the branch and say where.
6. A lane on NOTE and GAP with ranks 5 and 7 shows 5 7 5 7, with no blank stack chip.
7. Frame cost with four lanes at 16 steps is no higher than before.
8. Existing tests pass; list any you change, with why.

§11 ACCEPTANCE (check each against this text before calling it done)
- No PLAY button has an outline. A running button's rail is its own edge, with square corners there and no notch.
- The hits are the strongest colour on the row, and the rails still show which parts are on.
- Every riff and stack chip has a number you can read, gaps included, except on slim lanes and where 4.4 or 4.5 leaves one blank.
- Riff and stack marks can be told apart, at rest and sounding.
- DRUM lanes show everything they showed before, and a part that is off leaves no rail.
- No step, button or gesture has moved. Everything sounds the same.
- Dark and light are both checked. Labels and values only.
- The branch is pushed, not merged and not shipped.

§12 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- At arm's length, resting rank marks read on all four lanes, and the dimmed rails still say which parts are on.
- The playing hit is easy to follow at fast tempos, now that resting hits are brighter.
- Light mode reads in daylight.

§13 REPORT BACK (in your reply)
1. The findings, (a) to (d).
2. Where test 5's pictures are, and anything 9.2 found.
3. Which guide pictures show the strip and are now out of date.
4. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: what the chips and marks show, or when; the swell while a strip is dragged (LIVE DISPLAY FIXES §10); any control, label or setting; the website's, guide's and App Store pictures; anything not named here. When done, update the status log and pending tasks on the branch.
