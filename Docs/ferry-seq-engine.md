# SEQ ferry 1 of 2: scene thumbnails v2 and the SEQ engine (v2 feature, dev builds only)

Received 2026-12-18. Findings, Paul's decisions and the corrections to this text: `ferry-seq-engine-findings.md` (it wins where the two disagree).

Paul ratified the design on the "Fourfold SCENES tab" canvas (Claude desktop, 17 Dec 2026). This ferry takes in Claude Code's two reviews of the first SEQ draft and replaces that draft's §1–§4. Write against main at 22f125e8. Docs/ferry-scenes-capture-amend-2.md holds the current chord rule and wins over anything here that disagrees with it, except 4.6. Same dev flag as SCENES: a release build behaves exactly as today. The SEQ tab, its editing, the scene picker and previews are ferry 2 (claude/ferry-seq-tab.md); build nothing from it here.

Where this ferry says "a load", it means a scene load exactly as built (landing, playheads, LOCK wins).

How to work: Plan Mode first. Report each with file:line before changing anything, and say where this ferry contradicts the code:
(a) how scene loads, REVERT and waiting BAR loads are scheduled today (the page timer at FourfoldRootView.swift:151), and what moving all three into the audio unit needs;
(b) how a slot is prepared for landing, and whether every filled slot can be kept ready so the audio unit can land one without the page;
(c) the revert undo rule (capture ferry 3.6) as built, and how the page could apply it for loads that landed while it was closed;
(d) how the engine knows the host bar count, and what it does on stop, loop and seek;
(e) per lane, what a scene holds that says: melodic or drum; whether each of its two parts plays; and each part's density. Say what the drum lane's two parts are called in code.
Do not guess; report. Send the plan back before building.

Build order, committing at each green step: (1) the findings; (2) thumbnails v2 (§1; test 1); (3) scheduling in the audio unit for the loads that exist today (4.1; tests 2–3); (4) the SEQ model and walk (§2, §3; tests 4–9); (5) SEQ loads (§4; tests 10–17); (6) the test sequence (§5).

## SUMMARY
- Scene thumbnails on SCENES become a 2 × 2 of the four lanes, showing for each lane whether it is melodic or drum, which of its two parts play, and how dense each is.
- Scene loads, REVERT and waiting loads are scheduled by the audio unit, so they keep working with the plug-in window closed.
- A sequence is sixteen boxes. Each box sets a scene, a length in bars, and where to go next. With SEQ on, each box loads its scene on a bar line.
- Pressing play, seeking and looping all start on the right scene from the first bar.
- There is no tab yet: a dev button builds a test sequence so Paul can hear it.

## §1 SCENE THUMBNAILS V2
1.1 Replaces the four density bars on SCENES slots (capture ferry 4.7). The block keeps its place, fill, radius and inset; padding 4.
1.2 Inside: a 2 × 2 of lane quarters in the lane cards' positions (lane 1 top-left, 2 top-right, 3 bottom-left, 4 bottom-right), 4 between columns, 3 between rows.
1.3 Each quarter: two rows, each 3 tall, 1 apart, each with a faint track (one step darker than the control fill, radius 1.5).
 - Top row: the lane's riff, or its drum on a drum lane. Its mark grows from the left edge.
 - Bottom row: the lane's stack, or its kit on a drum lane. Its mark grows from the right edge.
1.4 Marks, all in the lane's lane100: riff, a solid bar, radius 1.5; stack, blocks 3 wide, 1.5 apart; drum, dots 3 across, 1.5 apart; kit, dots 1.6 across on the same 4.5 pitch.
1.5 Length: the part's density × the quarter's width. Blocks and dots snap to whole pitches. A part that plays with any hits shows at least one block or dot (riff: 2 pt). A part that doesn't play, or has no hits, shows only its track. The header's PLAY masters are not stored in scenes and are ignored.
1.6 Density, from (e): riff and drum = the lane's captured hits ÷ steps. Stack and kit = the share of steps on which that part sounds. If that isn't cheaply derived, use hits ÷ steps and report it.
1.7 One drawing function at two sizes. The small size is for ferry 2: rows 2 tall, 1 apart; quarters 3 and 2 apart; pitch 3; stack blocks 2 wide; drum dots 2 across; kit dots 1.2. It shows little more than low, medium or high per part; that is accepted.

## §2 SEQ MODEL
2.1 Session-level, additive-Optional, decode-tolerant, with *Resolved helpers, saved with the session and in presets (factory presets have none):
 - fourfoldSeqBoxes: 16 boxes. Each is empty, or holds scene (a slot index 0–15), bars (1, 2, 4, 8 or 16; default 4) and next (none, or a box index 0–15; default none).
 - fourfoldSeqOn: Bool, default false.
2.2 next none means the following box; box 16 is followed by box 1. next equal to the box's own index means HOLD.
2.3 A box points at a slot, not at a copy: recapturing the slot changes every box that uses it.
2.4 These are not scene fields. Each edit to a box is one undo step. fourfoldSeqOn is not an undo step.
2.5 Flag off: the fields decode and are written back unchanged; SEQ never loads anything.

## §3 THE WALK (pure functions; nothing on the render path allocates)
3.1 A box is playable when it isn't empty and its slot holds a scene. A box that isn't playable takes no time: the walk passes straight through it to the following box (2.2), whatever its next says.
3.2 The walk has an origin: a box and the bar line it starts on. A playable box lasts its bars, then the walk goes to its next. A HOLD box never ends.
3.3 The plain origin is box 1 on host bar 0. It applies whenever no other origin is set, and always after transport stop, loop and seek.
3.4 Other origins, all runtime state, never saved:
 - SEQ turned on while playing: box 1 on the next bar line.
 - A jump (ferry 2): the chosen box on the bar line the jump lands on.
 - An edit to the boxes while SEQ runs: the box now playing, on the bar line it started on. So an edit never throws the song to another box; it only changes what comes next. If the edit leaves that box unplayable, or shorter than the bars already played, the walk moves on at the next bar line.
3.5 The box playing at any host bar is the result of the walk from the origin. Compute it without stepping bar by bar: the walk is a lead-in then a cycle (or a hold), so store those lengths when the boxes or the origin change.
3.6 If the walk passes through 16 boxes without finding a playable one, SEQ plays nothing and loads nothing.
3.7 Bars are host bars, from the same source LOCK's grid uses.

## §4 SEQ LOADS
4.1 Scheduling moves into the audio unit for all three kinds of load: SEQ loads, REVERT, and waiting BAR loads from scene taps. None may depend on the page's timers. They keep working with the page hidden, paused by the host, or never opened since the session loaded. When the page opens or reopens it catches up: the active scene, the edited state, and the undo handling of capture ferry 3.6 for every load that landed while it was away.
4.2 While fourfoldSeqOn and the transport runs: at the bar line where a box starts, its scene loads. This happens at every box start, including when the box's scene is the one already active.
4.3 SEQ loads always land on the bar line, whatever NOW | BAR says. They set fourfoldActiveScene. A HOLD box loads once, at its start.
4.4 Transport stopped, SEQ on: the scene of the box at the current host position is loaded, so the first bar after play is already right. The same on a session load with SEQ on.
4.5 Seek and loop while playing: the box at the new position loads at once, and the lanes count from the bar line where that box began, not from the landing.
4.6 Playheads and chords at a box start follow RESTART | CARRY:
 - RESTART: every lane, and both chord grids, count from the box's starting bar line.
 - CARRY: lanes behave as after a hand edit, and chords run on.
 Chords at a scene tapped by hand, and at a REVERT, run on in both settings, as amend-2 has it. The chord restart at a box start is Claude desktop's and Claude Code's shared recommendation, not yet confirmed by Paul by ear: put it behind one switch in code so it can be flipped in a line.
4.7 Turning SEQ on while playing: 3.4's origin, so box 1 loads on the next bar line. Turning SEQ off loads nothing and leaves the current scene playing.
4.8 Two loads due on one bar line: a SEQ load wins over a waiting scene tap, which is dropped; both win over a REVERT, which is skipped on that line. A finger on a control never delays a SEQ load.
4.9 A scene tapped by hand while SEQ runs loads as it does today; the next box start then loads its own scene. REVERT keeps working inside a box, as built.
4.10 Undo: a SEQ load is not an undo step and is treated exactly as a revert is in capture ferry 3.6.
4.11 A capture held across a box start stores the fields as they are when it fires.
4.12 SEQ loads are paused in random mode and lock mode, as REVERT is. On leaving, the box the walk gives for the current bar loads on the next bar line. SEQ is not paused in Compact: it keeps running there with no tab.

## §5 TEST SEQUENCE (dev section of the cog; stays dev-only)
5.1 SEQ TEST: one button. It fills the boxes from the filled scene slots in slot order, one box each, 4 bars, next none, clears the rest, and turns fourfoldSeqOn on. One undo step.
5.2 SEQ: a switch for fourfoldSeqOn, until ferry 2's run button replaces it.

## §6 UNCHANGED
The SCENES tab apart from its thumbnails; capture, hand loads and REVERT apart from who schedules them (4.1) and 4.8; the chord rule of amend-2 apart from 4.6; the flag; Compact's layout; the engine with the flag off or SEQ off.

## §7 TESTS (macOS target; pure functions unless marked Router; each sets the flag through its parameter)
1. Thumbnails: for a melodic lane and a drum lane, each with both parts on, one on and none on, the drawing function gives 1.4's marks on the sides 1.3 says, at lengths per 1.5, at both sizes; the header masters change nothing.
2. No page (Router): with the page never created, a waiting BAR load and a REVERT each land on their bar lines.
3. Catch-up: after loads land with the page closed, opening it shows the right active scene and edited state, and undo behaves as capture ferry test 12 requires.
4. Walk: with boxes of 4, 4 and 8 bars and box 3's next set to box 2, the box at bars 0, 3, 4, 8, 15, 16, 19 and 20 is 1, 1, 2, 3, 3, 2, 2 and 3.
5. Walk: an empty box, and a box whose slot is empty, are passed through; box 16 is followed by box 1; a HOLD box never ends; sixteen unplayable boxes play nothing.
6. Walk: the stored lead-in and cycle give the same box as stepping bar by bar, for 500 random sequences and origins over 2,000 bars.
7. Round trip: a sequence with jumps and a HOLD saves and loads unchanged, flag on and off.
8. Origins: SEQ turned on at bar 21.5 gives box 1 from bar 22. After a stop or a seek the plain walk applies.
9. Edit while running: with box 3 playing since bar 8, changing box 1 from 4 bars to 8 leaves box 3 playing until its own end, and the walk from there uses the edited boxes. Clearing box 3 moves on at the next bar line.
10. Play from stopped (Router): with SEQ on and the host at bar 0, then at bar 37, the first bar after play sounds that position's box, with nothing from the scene loaded before.
11. Seek and loop (Router): after a seek into the middle of a box, and across a host loop, that box's scene is sounding at once and each lane's position equals that of the same scene started on the box's starting bar line.
12. Box starts (Router): each box's scene lands exactly on its starting bar line, with NOW selected too. Two boxes in a row with the same scene load twice. With RESTART, each lane's position after the landing equals that of the scene started on that bar line (a lane with an offset or a dotted rate sounds its first hit after the line, not on it).
13. Chords: the table of 4.6 holds for a box start, a hand tap and a REVERT, with RESTART and with CARRY. With RESTART, starting the host at bar 37 gives the same chords as playing up to it.
14. Priority (Router): with a SEQ load, a waiting tap and a REVERT due on one line, only the SEQ load lands; with a tap and a REVERT, only the tap.
15. No page (Router): with the page never created, a four-box sequence plays through twice and every load lands on its line.
16. Notes (Router): across 200 box changes every note-on has its note-off. The allocation half of this goes in the Release allocation check, not the macOS tests: no allocation on the render path during a landing.
17. Undo and pauses: after a scene-field edit and a box change, neither undo nor redo brings the edit back. No SEQ load lands in random mode or lock mode, and on leaving, the walk's box lands on the next bar line. In Compact every load lands as normal.
