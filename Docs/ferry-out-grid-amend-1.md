FERRY: OUT GRID, AMENDMENT 1: M and S for every lane half and every output, the outputs on the right as plain letters, and no lane headers

Ratified by Paul, 2026-12-29, in chat with Claude ("I" below), from the "Fourfold OUT grid" canvas, page "No headers", boards "D · no headers, no circles" and "D · melodic". The canvas isn't shared with you, so this text is the whole spec. Paul can give you a picture of board D set into his own screenshot; its notes and routing are samples, and where it disagrees with this text, this text wins. Read it literally, and audit against this raw text, not a plan paraphrase. It amends OUT GRID (claude/ferry-out-grid.md, "OUT" below): where they disagree this text wins, and every section it doesn't name stands. Names come from earlier ferries; search for them, don't trust them. "As built" means source as it stands. Where source disagrees about something that already exists, source wins; report each difference. New values here are new, and source doesn't override them. Do not guess; report.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Every session, preset and scene saved before this sounds exactly as it does now, until the user changes something. Nothing is converted on load. If anything below can't be built without breaking this, stop and report.

BRANCH: feature/out-mute-solo, from the branch Paul's build of 29 December came from. On screen that build has OUT, the split VEL/GATE grid and a RATCH lane tab in DRUM mode. Say which branch it was, and its commit. LIVE DISPLAY FIXES (claude/ferry-live-display-fixes.md) changes what OUT lights and for how long: say whether it is in, under way or unmerged. Push your branch; merge nothing and ship nothing until Paul says. Don't touch any submitted or released build.

PAUL'S AIMS, from chat: it isn't clear that A to D are outputs, so they move to the right, where the signal leaves. Each lane's riff and stack (DRUM and KIT on drums) and each output get their own mute and solo, on the edges of the grid. With an M beside it, an output no longer needs a circle to tap. The lane headers can go, as long as the lane's colour stays. Colour always means a lane; grey and white mean an output. Labels and values only: no explanatory text anywhere in the interface.

MY CHOICES, NOT PAUL'S (build them; he may change them)
- Holding a key lasts only while the finger is down (§4). MIX's S already does this. M doing it is new.
- An output's S is saved with the session, as a half's S is, and it silences the other outputs' CC as well, as a mute does (3.4, 3.6).
- Where old painted mutes show now (5.3).
- The Minis and Compact keep the OUT they have (§6).
- Light mode (§8), which wasn't drawn.

FIRST, FIND OUT (Plan Mode; report with file:line before changing anything)
(a) OUT as built: its frame function, its frames at every FULL layout, and every difference from OUT's text, including anything Paul changed on purpose.
(b) The PLAY flags: fields, writers, undo, host parameters. Whether a new MELODIC session starts with any of the eight off.
(c) MIX's part solo (MIX V2 §7): its masks, its handoff, who can still set or clear it in this build, and what a session saved with one does today. Paul's screenshot shows no MIX tab: is MIX hidden on purpose?
(d) The output mute: field, undo, and every reader (the Router, ALL, CC, ratchets, the emitter tokens, anything else). What a sounding note does when its output is muted, and when its PLAY flag goes off.
(e) The 300 ms tap-and-hold behind MIX's S, and whether it can be shared.
(f) Whether scenes, REVERT, LOCK or random mode hold or write any of these.
(g) Everything else that draws OUT's views: Compact, the Minis, anything more.

BUILD ORDER, committing at each green step
(1) The findings. Send them, and carry on unless something contradicts THE RULE.
(2) On the branch point, capture every golden document's output and the harness pictures of Fourfold, Compact and the Minis.
(3) The pure functions and the output solo (§3) with tests 2, 3 and 11.
(4) The press (§4) with tests 4 to 10.
(5) The layout and the looks (§1, §2) with tests 12 and 13.
(6) What goes, painted mutes and the other views (§5, §6) with tests 14 and 15.
(7) VoiceOver and light mode (§7, §8).
Rerun test 1 at every step.

SUMMARY
- Over each lane's two columns: an M and an S for each half, in the lane's colour. No headers.
- At the right: OUT with an arrow, then for each row an M, an S and the plain letter A, B, C or D.
- M on a half is that half's PLAY button. S on a half is MIX's S. M on an output is the output mute there is today.
- S on an output is new: it acts exactly like muting the outputs that aren't soloed.
- A tap stays on. A hold lasts as long as the finger.
- The routing buttons work, light and look as they do now, at a new size.

§1 LAYOUT (pt; FULL layouts, both modes)
The numbers are for the panel in Paul's screenshot, 380.5 × 319, whose content below the tab strip is 364.5 × 279, from x 8, y 32. The real frame wins; use the rules to get there.
1.1 The OUT column is at the trailing edge, 53 wide. The grid takes the rest, 5 before it: 306.5.
1.2 Four lane columns share the grid, 4 apart (73.6 each). Each holds two halves, 2.5 apart (35.6 each): RIFF then STACK, or DRUM then KIT, as now.
1.3 The lane keys, at the top: in each half an M, 1, then an S, each 36 tall and the half's full width. 73 in all.
1.4 5 below them, four equal rows, 4 apart, share the remaining height: 47.25 each. In each half, the routing button for that output, at the half's width and the row's height.
1.5 In the OUT column, each row has an M over an S, 34 wide, 1 apart, sharing the row's height (23.1 each); then 1; then the output's letter, centred in the last 18.
1.6 The corner over the OUT column, 53 × 73, holds "OUT" and an arrow (2.6).
1.7 A ground for the OUT column: from 2.5 before it to the panel's trailing edge, from the top of the lane keys to the bottom of the last row, radius 8 on its two leading corners.
1.8 A key's touch area reaches halfway across each gap beside it.
1.9 The tab strip is as built.
1.10 Floors: a routing button 32 wide and 44 tall; a lane key 32 wide and 28 tall; an output key 28 wide and 20 tall; the letter's column 14. If height is short, the lane keys give first, down to 28. If width is short, the output keys give first, down to 28, then the letter's column. If a layout is still under a floor, don't shrink anything else: report it with a picture. An iPad mini inside a host may be one.
1.11 This replaces OUT 1.1 to 1.5. The old frame function stays for §6.

§2 LOOKS (dark mode's hex; use the app's tokens where one exists)
2.1 A lane key: fill #25282F. Its letter, M or S, 12.5 heavy, in lane100 mixed 15% with white (#F47272, #72C9F4, #F4C95D, #9DDF88). Along M's top edge, inside its shape, a band 3 tall in lane100. Along S's bottom edge, the raised-key lip the routing buttons have. A lane's four keys read as one block: its four outer corners have radius 6, every other corner 2.
2.2 An output key: the same, except that its letter is 11 heavy in #A3AAB5, and M has a 1 pt highlight along its top (white at 10%) in place of the band. No lane colour anywhere on it.
2.3 Lit. M: fill #DFE3EA, letter #0D0F14. S: fill #F2C230, letter #0D0F14, as MIX's S when latched. The band and the lip stay. A key looks the same tapped or held. MIX's light grey held look isn't used here, because it would read as a lit M.
2.4 No key ever dims, whatever else does.
2.5 The letters A to D: 16 heavy, #AAB0BA. While a note leaves there the letter goes to white with a soft glow (white at 42%, radius 7), on the light the A–D tokens follow here now. It never takes a lane's colour. With no half routed there, or muted: #6A717C and no glow. While another output is soloed and this one isn't: 42%. It is a label and takes no touches, except in 5.3.
2.6 The corner: "OUT", 13 heavy, #DFE3EA; 4; a right arrow 10 long and 7 tall, 1.75 stroke, round ends, the same colour. Centred. It takes no touches.
2.7 The OUT column's ground: #1E2026.
2.8 The routing buttons keep their built looks, light and taps. Inside one: the rank slots start 4 from the top at a pitch of (height − 19.25) ÷ 8 (3.5 here), each 83% of the pitch tall and 4.5 in from each side. The main drum's recess starts at 4.5 and ends 16.25 above the bottom. The label's line starts 15.75 above the bottom and the gate line 5 above it. Type sizes as built.
2.9 A button that can't sound because of a mute goes grey as built. One silenced by a solo, a half's or an output's, draws at 42% with no light. The two never stack. The slots, labels and gate lines keep moving as they do now.

§3 WHAT THE KEYS DO
3.1 M on a half is that half's PLAY flag (PLAY RIFF, STACK, DRUM or KIT), and is lit when the flag is off, however it went off. It writes the same field, in the same undo step, as the PLAY button. The header's masters light no M. If a new session starts with a half off (b), its M is lit from the start: build that and tell Paul.
3.2 S on a half is MIX's part solo: the same latched mask, with no undo step.
3.3 M on an output is the output mute: the field, writer and undo the A–D tile has today.
3.4 S on an output is one new field: a mask of the four outputs, additive-Optional, with nil and 0 meaning none. It is stored, saved and handed to the render thread as the part solo mask is. No undo step, no host parameter, not a scene field, not in lane copy and paste, never changed by random mode.
3.5 A note is heard on an output when all of these hold: it is sent there (by its half's routing, or by ALT); its half's M isn't lit; nothing else that mutes it today does (the header's masters, painted mutes); the output's M isn't lit; its half is soloed, or no half is; the output is soloed, or none is. So a half's solo and an output's solo together leave only where they cross, and M always beats S.
3.6 One pure function turns the output mutes, the output solos and any finger that is down into the outputs that are heard. Everything that reads the output mute (d) reads that instead: the Router, ALL, CC, ratchets, sounding notes, the tokens in other views. So soloing A is the same, everywhere, as muting B, C and D. There is no second rule. A silenced half or output keeps walking, and comes back in time.
3.7 With no output soloed and no finger down, the engine's output is bit-identical to the branch point's.
3.8 M and S work on every half, including one with nothing to play (no ranks lit, SWAP | LAYER off).

§4 THE PRESS (all 24 keys)
4.1 A key flips as the finger lands, in sound and in look, whichever way it was, and stays there while the finger is down, whatever changes underneath. Lifted before 300 ms, it keeps what it is showing. Lifted later, it goes back to what is stored.
4.2 Nothing is stored while the finger is down. A tap writes once, on lift, in the same snapshot that lets the key go, so nothing changes in sound at that moment. A hold writes nothing: no undo step, no host parameter change, no edited mark on a scene.
4.3 Which keys are held, and which way, is view state and never saved. The render thread gets the result within one buffer.
4.4 Any number of keys at once, each settled by its own finger. Two fingers on a lane's two Ms mute the lane.
4.5 A finger that slides off still belongs to its key. A held key doesn't delay a REVERT or a scene load, and neither lets it go. These end every press at once and store nothing: a touch the system cancels, a tab change, a page opening over the panel, a session or preset loading, the app going to the background.
4.6 In random mode and lock mode the keys do what the panel does there now.
4.7 MIX's own S is unchanged.

§5 WHAT GOES (hide, don't delete)
5.1 The lane headers and their tap, with laneMuteTap and the flags it remembers (OUT 1.3, 4.3).
5.2 The A–D tiles, their tokens and their tap (OUT 1.4, 3.5, 4.2). The token stays everywhere else in the app.
5.3 Painted mutes (OUT §5) keep playing as saved, and must stay visible and clearable. An output that has any shows them under its letter: the same 16 segments and colours, in two rows of eight, 16 wide, each row 2.5 tall and 1 apart, 3 below the letter, the pair centred in the row. Only then is its letter a button, covering its column, the space beside it to the panel's edge, and the row's height: a tap clears that output's cells, in one undo step.

§6 OTHER VIEWS
6.1 Emitter tokens elsewhere (CC's rows, POOL's outputs, MIX) take their muted look for an output that a solo silences. Nothing else changes there.
6.2 Compact and the two Minis keep the OUT they have, headers, tiles and taps included. They have no S on an output, so there, a tap on an output that a solo is silencing clears the output solos instead of muting it. If the Minis aren't on this branch, tell Paul what they will need when they meet.
6.3 For Paul to decide later whether the Minis take this layout: give him a picture of it at their three view sizes, 378 × 289, 360 × 292 and 480 × 250. Don't build it in.

§7 VOICEOVER
7.1 Keys are toggles, "Mute lane 2 kit", "Solo lane 2 kit", "Mute output A", "Solo output A", with the value "on" or "off". A double tap is a tap. No hints.
7.2 Order: the lane keys, lane by lane, each half's M then S; then row by row, its eight routing buttons, its M, its S and its letter.
7.3 The letter is static text, "Output A". With painted mutes it is a button, "Output A, clear painted mutes". The corner is hidden from VoiceOver.

§8 LIGHT MODE (LIGHT MODE §1's tokens; tell Paul what you used)
Keys: control, with the light mode lip on S. A lane key's letter and band: the lane's ink. An output key's letter: label. Lit M: selected fill and ink. Lit S: as MIX's S is built in light mode. The OUT column's ground: halfway between card and ground. A to D: label at rest, sounding with no glow while a note leaves, disabled when unused or muted. OUT and its arrow: label.

§9 TESTS (macOS target)
1. NOTHING SAVED CHANGES: every golden document, preset and scene gives the output captured in step (2), golden files unmodified, including fixtures with muted outputs, latched part solos, PLAY flags off and painted mutes. Opening and saving an old document writes no output solo and changes no value.
2. The outputs heard: for every set of mutes, solos and held keys, an output is heard exactly when its M isn't lit and it is soloed or none is.
3. SOLO IS MUTE: every golden rendered with each set of outputs soloed equals the same render with the other outputs muted, event for event, on A to D and ALL, notes and CC.
4. The press, as a pure function: from lit and unlit, lifted at 0, 299, 300 and 5,000 ms.
5. While a finger is down the document and the undo stack don't change. A tap on a half's M adds the undo step its PLAY button adds, a tap on an output's M the one the tile adds, a tap on any S none, a hold none.
6. A tap changes what is heard once, at touch-down, and not again on lift.
7. A half's M and its PLAY button always agree, whichever is used, and after a scene, session or preset load and an undo. A half's S and MIX's S agree.
8. Lane 1's KIT and output C soloed: only lane 1's kit is heard, on C only. A half with M and S both lit is silent.
9. Two Ms landing 10 ms apart both mute, and both come back when the holds end. Eight keys held at once settle one by one. An M held across a REVERT and a scene load stays muted until the finger lifts, then shows what the scene holds.
10. Everything that ends a press in 4.5 stores nothing. Over 10,000 random presses with long gates, ties, ratchets, fills, ALT and scene loads, every note-on has its note-off, nothing is left sounding, and a silenced half comes back on the hit it would have reached.
11. The output solo saves and loads, and undoing something else leaves it alone. A document without it opens with none. Version 1.1.0 opens a document that has it and plays it unsoloed; report if not. Held keys are never encoded. Scenes don't hold it.
12. Frames: §1's numbers at the reference, and every FULL layout. Nothing overlaps or clips ("E♭3", "127"). List every layout where 1.10 gave way, and every one still under a floor.
13. Pictures, dark and light, both modes: at rest and playing; M on a half, on both halves of a lane, on an output; S on a half, on two, on an output, on a half and an output; an output with nothing routed; painted mutes. Look at every one. Give them to Paul.
14. Painted mutes show only where there are some; a tap on that letter clears that output alone, and undo brings them back; any other letter ignores touches.
15. Compact's and both Minis' pictures are identical to step (2)'s with no output soloed. With one soloed, 6.2's tap clears it.
16. No locks or allocation on the render thread. Output is identical at buffer sizes 64, 256 and 1024. Four busy outputs cost no more to draw than before. Existing tests pass; list any you change, with why.

§10 ACCEPTANCE (check each against this text before calling it done)
- Every lane half and every output has its own M and S, and each does what 3.1 to 3.4 say, in both modes.
- The outputs are on the right: OUT, then A, B, C, D as plain letters that light white, never in a lane's colour.
- No lane headers and no circles. Each lane's keys carry its colour; the outputs' keys carry none.
- A tap stays; a hold ends with the finger; two fingers mute a lane.
- With anything soloed, only what is heard is bright.
- Old sessions sound the same, and their painted mutes can be seen and cleared.
- Compact and the Minis look as they did.
- Labels and values only. Dark and light are both checked.
- The work is on feature/out-mute-solo, pushed, not merged and not shipped.

§11 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- Playing the eight lane Ms without looking, and without catching an S.
- The keys beside A to D, 34 × 23, are easy enough to hit.
- A tap and a hold are told apart without thinking, on M and on S.
- Without headers: RIFF and STACK are told apart by someone new to the app, and so are the red and green lanes by someone who confuses those colours.
- A solo left on is noticed after leaving the OUT tab.
- Everything reads in light mode.

§12 REPORT BACK (in your reply)
1. Tests 1 and 3 first, with any difference at all.
2. The findings, (a) to (g), with file:line. Put (b)'s new-session answer and (c)'s MIX answer at the top: Paul is waiting for both.
3. The pictures from test 13 and 6.3, and the lists from test 12.
4. What you hid, and anything you deleted.
5. The light values you used.
6. Which pictures and text in Fourfold's guide and App Store listing show the old OUT or MUTE tab.
7. Where this will conflict with unmerged branches, the Minis' and LIVE DISPLAY FIXES' above all.
8. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: moving A to D on CC, RATCH or anywhere else; the KIT and STACK grids' headers; the PLAY buttons; bringing MIX back; mute or solo for each routing button; exclusive solo; a key that clears every solo; host parameters or MIDI learn for M and S; the Minis' and Compact's layouts; anything not named here. When done, update the status log and pending tasks on the branch.
