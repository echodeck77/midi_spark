I'll check how scenes, their thumbnails and the Minis handle solos first, so the new rules fit what's already specified.

The rules hold together when I run them through every order of taps and holds. Writing them into the ferry now.

The ferry is updated, below and in the project at `claude/ferry-out-grid-amend-1.md`. It replaces yesterday's and lists what changed near the top, in case Claude Code already has the old one.

I had to settle a few details, so check these:

- **An S held on each axis:** you hear the last one down. When it lifts, the other comes back.
- **Scenes you've already captured:** they load as they do now until you first use a solo or a side mute in that session. After that, they bring back whatever solos and side mutes the session was saved with.
- **Scene thumbnails:** a part that's muted or soloed out in a scene shows as empty, as a part that's off does now.
- **Minis and Compact:** they have no S keys, so tapping a silenced output or lane there clears the solos.

Presets may have the same problem as scenes if you load one with a solo left on. The ferry asks Claude Code to report what happens today, without changing it, so you can decide.

```
FERRY: OUT GRID, AMENDMENT 1: M and S for every lane half and every output, the outputs on the right as plain letters, no lane headers, and every M and S saved with the scene

Ratified by Paul, 2026-12-29, in chat with Claude ("I" below), from the "Fourfold OUT grid" canvas, page "No headers", boards "D · no headers, no circles" and "D · melodic". Revised with Paul, 2026-12-30: a solo on one edge now replaces a solo on the other, and scenes hold every M and S. This text replaces the one of 29 December; if you have started on that, read WHAT CHANGED first. The canvas isn't shared with you, so this text is the whole spec. Paul can give you a picture of board D set into his own screenshot; its notes and routing are samples, and where it disagrees with this text, this text wins. Read it literally, and audit against this raw text, not a plan paraphrase. It amends OUT GRID (claude/ferry-out-grid.md, "OUT" below) and SCENES (claude/ferry-scenes-capture.md, with its amendments): where they disagree this text wins, and every section it doesn't name stands. Names come from earlier ferries; search for them, don't trust them. "As built" means source as it stands. Where source disagrees about something that already exists, source wins; report each difference. New values here are new, and source doesn't override them. Do not guess; report.

WHAT CHANGED ON 30 DECEMBER: §3 from 3.4 on, §4, 6.2, finding (f), the build order, and tests 1, 5, 6, 8, 9, 11, 13, 15, 17 and 18, and the lists in §10 to §12 that follow from them. The layout, the looks and the branch are the same.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Every session, preset and scene saved before this sounds exactly as it does now, until the user changes something. Nothing is converted on load. If anything below can't be built without breaking this, stop and report.

BRANCH: feature/out-mute-solo, from the branch Paul's build of 29 December came from. On screen that build has OUT, the split VEL/GATE grid and a RATCH lane tab in DRUM mode. Say which branch it was, and its commit. LIVE DISPLAY FIXES (claude/ferry-live-display-fixes.md) changes what OUT lights and for how long: say whether it is in, under way or unmerged. Push your branch; merge nothing and ship nothing until Paul says. Don't touch any submitted or released build.

PAUL'S AIMS, from chat: it isn't clear that A to D are outputs, so they move to the right, where the signal leaves. Each lane's riff and stack (DRUM and KIT on drums) and each output get their own mute and solo, on the edges of the grid. With an M beside it, an output no longer needs a circle to tap. The lane headers can go, as long as the lane's colour stays. Colour always means a lane; grey and white mean an output. A solo on both edges at once isn't useful, but one replacing the other is a performance move. Mutes add up. M and S behave alike with scenes, and a scene always comes back whole. Mutes and solos that hold across scenes may come later, on the Controller. Labels and values only: no explanatory text anywhere in the interface.

MY CHOICES, NOT PAUL'S (build them; he may change them)
- Holding a key lasts only while the finger is down (§4). MIX's S already does this. M doing it is new.
- An output's S silences the other outputs' CC as well, as a mute does (3.7).
- How scenes captured before this get their Ms and Ss (3.13).
- A slot's thumbnail leaves out a part that its own scene silences (3.14).
- Where old painted mutes show now (5.3).
- The Minis and Compact keep the OUT they have, with a way to clear a solo (§6).
- Light mode (§8), which wasn't drawn.

FIRST, FIND OUT (Plan Mode; report with file:line before changing anything)
(a) OUT as built: its frame function, its frames at every FULL layout, and every difference from OUT's text, including anything Paul changed on purpose.
(b) The PLAY flags: fields, writers, undo, host parameters. Whether a new MELODIC session starts with any of the eight off.
(c) MIX's part solo (MIX V2 §7): its masks, its handoff, who can still set or clear it in this build, and what a session saved with one does today. Paul's screenshot shows no MIX tab: is MIX hidden on purpose?
(d) The output mute: field, undo, and every reader (the Router, ALL, CC, ratchets, the emitter tokens, anything else). What a sounding note does when its output is muted, and when its PLAY flag goes off.
(e) The 300 ms tap-and-hold behind MIX's S, and whether it can be shared.
(f) SCENES as built: the one list of scene fields, and whether the output mutes are on it; what a slot captured before a field existed does on load; what a scene load's undo step holds. What REVERT, LOCK, random mode and loading a preset do to each of these fields.
(g) Everything else that draws OUT's views: Compact, the Minis, anything more.

BUILD ORDER, committing at each green step
(1) The findings. Send them, and carry on unless something contradicts THE RULE.
(2) On the branch point, capture every golden document's output, with each of its scenes loaded in turn, and the harness pictures of Fourfold, Compact and the Minis.
(3) The pure functions and the output solo (3.1 to 3.9) with tests 2, 3 and 11.
(4) The press (§4) with tests 4 to 10.
(5) Scenes (3.10 to 3.14) with tests 17 and 18.
(6) The layout and the looks (§1, §2) with tests 12 and 13.
(7) What goes, painted mutes and the other views (§5, §6) with tests 14 and 15.
(8) VoiceOver and light mode (§7, §8).
Rerun test 1 at every step.

SUMMARY
- Over each lane's two columns: an M and an S for each half, in the lane's colour. No headers.
- At the right: OUT with an arrow, then for each row an M, an S and the plain letter A, B, C or D.
- M on a half is that half's PLAY button. S on a half is MIX's S. M on an output is the output mute there is today.
- S on an output is new: it acts exactly like muting the outputs that aren't soloed.
- An S on one edge puts out the Ss on the other. Ms add up, and change no other key.
- A tap stays on. A hold lasts as long as the finger.
- A scene holds every M and S, so it always comes back whole.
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
3.2 S on a half is MIX's part solo: the same latched mask.
3.3 M on an output is the output mute: the field, writer and undo the A–D tile has today.
3.4 S on an output is one new field: a mask of the four outputs, additive-Optional, with nil and 0 meaning none. It is stored, saved and handed to the render thread as the part solo mask is. No host parameter, not in lane copy and paste, never changed by random mode. A tap on any S is no undo step, as on MIX.
3.5 ONE EDGE AT A TIME, for solos only. Lighting an S on one edge puts out every S on the other, in the same write and the same buffer. On its own edge it joins the ones already lit. Putting an S out changes no other key. An M changes no other key, and no key changes an M, so mutes add up across both edges. At most one edge has an S lit; if a document ever holds both, the lanes' count and the outputs' don't.
3.6 A note is heard on an output when all of these hold: it is sent there (by its half's routing, or by ALT); its half's M isn't lit; nothing else that mutes it today does (the header's masters, painted mutes); the output's M isn't lit; and, if any S is lit, its half's or the output's is. M always beats S.
3.7 One pure function turns the output mutes, the output solos and any finger that is down into the outputs that are heard. Everything that reads the output mute (d) reads that instead: the Router, ALL, CC, ratchets, sounding notes, the tokens in other views. So soloing A is the same, everywhere, as muting B, C and D. There is no second rule. A silenced half or output keeps walking, and comes back in time.
3.8 With no output soloed and no finger down, the engine's output is bit-identical to the branch point's.
3.9 M and S work on every half, including one with nothing to play (no ranks lit, SWAP | LAYER off).
3.10 A SCENE HOLDS EVERY M AND S. It holds the PLAY flags already. The part solos, the output solos and, unless (f) finds them there, the output mutes join the one list of scene fields (SCENES 1.2; they leave 1.3). Capture, load, the edited dot and REVERT treat them as they treat the rest, and they land in the same buffer. So a scene always comes back whole: a tap on the playing scene puts every key back as it was captured, on the bar line if BAR is set, and with REVERT on, a solo or a mute ends at the next revert line. The playheads then do what RESTART | CARRY has them do after any other edit.
3.11 Capture takes what is stored, never a key that is being held. A finger on one of these keys doesn't delay a REVERT or a scene load: the exception to SCENES 3.4.
3.12 Undoing a scene load puts the solos and the output mutes back as they were before it. Undoing anything else does to them what it does today, and to the output solos what it does to the part solos.
3.13 OLD SCENES. A scene captured before this lacks the new fields. While nobody has touched a key, THE RULE wants it to load as it does now and leave them alone. Once the keys are in use, Paul wants the whole scene back. So the session keeps one more additive-Optional value, BEFORE: those fields as they were just before the first write, from anywhere but a load, that changes any of them. It is written once, in that same write, whether or not a scene needs it, and never changes again. A scene without the fields loads, compares and reverts with BEFORE's values. If there is no BEFORE, it leaves them alone and the edited dot ignores them, as SCENES AMENDMENT 1, 2.5 does for the chord grids. No scene is rewritten; capturing over one gives it its own.
3.14 A slot's thumbnail (claude/ferry-seq-engine.md §1) draws only the track for a part that its own scene's Ms and Ss leave silent on every output, as it does for a part that is off.

§4 THE PRESS (all 24 keys)
4.1 A key flips as the finger lands, in sound and in look, whichever way it was, and stays there while the finger is down, whatever changes underneath (4.5 has the one exception). Lifted before 300 ms, it is a tap and keeps what it showed. Lifted later, it is a hold and goes back to what is stored.
4.2 An S that lights takes the other edge's solos out with it (3.5). On a tap they are gone. On a hold they are only set aside, and come back on the lift.
4.3 Nothing is stored while the finger is down. A tap writes once, on lift, in the same snapshot that lets the key go, so nothing changes in sound at that moment. It writes its own change as if no other key were down, so of two Ss tapped together on the two edges, the one lifted last stays. A hold writes nothing: no undo step, no host parameter change, no edited mark on a scene.
4.4 Which keys are down, which way and in what order, is view state and never saved. What shows and sounds is what is stored, with the keys that are down laid over it, oldest first. The render thread gets the result within one buffer.
4.5 Any number of keys at once, each settled by its own finger. Two fingers on a lane's two Ms mute the lane. With an S held on each edge, the one that landed last shows and sounds; when it lifts, the other does.
4.6 A finger that slides off still belongs to its key. A held key doesn't let go when a REVERT or a scene lands; on the lift it shows what the scene holds. These end every press at once and store nothing: a touch the system cancels, a tab change, a page opening over the panel, a session or preset loading, the app going to the background.
4.7 In random mode and lock mode the keys do what the panel does there now.
4.8 MIX's S is unchanged, except that it counts as the lanes' edge (3.5) and joins scenes (3.10).

§5 WHAT GOES (hide, don't delete)
5.1 The lane headers and their tap, with laneMuteTap and the flags it remembers (OUT 1.3, 4.3).
5.2 The A–D tiles, their tokens and their tap (OUT 1.4, 3.5, 4.2). The token stays everywhere else in the app.
5.3 Painted mutes (OUT §5) keep playing as saved, and must stay visible and clearable. An output that has any shows them under its letter: the same 16 segments and colours, in two rows of eight, 16 wide, each row 2.5 tall and 1 apart, 3 below the letter, the pair centred in the row. Only then is its letter a button, covering its column, the space beside it to the panel's edge, and the row's height: a tap clears that output's cells, in one undo step.

§6 OTHER VIEWS
6.1 Emitter tokens elsewhere (CC's rows, POOL's outputs, MIX) take their muted look for an output that a solo silences. Nothing else changes there.
6.2 Compact and the two Minis keep the OUT they have, headers, tiles and taps included. They have no S, so there, a tap on an output that a solo is silencing, or on a lane with both halves silenced by one, clears every solo instead of muting. If the Minis aren't on this branch, tell Paul what they will need when they meet.
6.3 For Paul to decide later whether the Minis take this layout: give him a picture of it at their three view sizes, 378 × 289, 360 × 292 and 480 × 250. Don't build it in.

§7 VOICEOVER
7.1 Keys are toggles, "Mute lane 2 kit", "Solo lane 2 kit", "Mute output A", "Solo output A", with the value "on" or "off". A double tap is a tap. No hints.
7.2 Order: the lane keys, lane by lane, each half's M then S; then row by row, its eight routing buttons, its M, its S and its letter.
7.3 The letter is static text, "Output A". With painted mutes it is a button, "Output A, clear painted mutes". The corner is hidden from VoiceOver.

§8 LIGHT MODE (LIGHT MODE §1's tokens; tell Paul what you used)
Keys: control, with the light mode lip on S. A lane key's letter and band: the lane's ink. An output key's letter: label. Lit M: selected fill and ink. Lit S: as MIX's S is built in light mode. The OUT column's ground: halfway between card and ground. A to D: label at rest, sounding with no glow while a note leaves, disabled when unused or muted. OUT and its arrow: label.

§9 TESTS (macOS target)
1. NOTHING SAVED CHANGES: every golden document, preset and scene gives the output captured in step (2), golden files unmodified, including fixtures with muted outputs, latched part solos, PLAY flags off and painted mutes, and with every scene of each session loaded in turn and no key touched. Opening and saving an old document writes none of the new fields and changes no value.
2. The outputs heard: for every set of mutes, solos and held keys, an output is heard exactly when its M isn't lit and it is soloed or none is.
3. SOLO IS MUTE: every golden rendered with each set of outputs soloed equals the same render with the other outputs muted, event for event, on A to D and ALL, notes and CC.
4. The press, as a pure function: from lit and unlit, lifted at 0, 299, 300 and 5,000 ms.
5. While a finger is down the document and the undo stack don't change. A tap on a half's M adds the undo step its PLAY button adds, a tap on an output's M the one the tile adds, a tap on any S none, a hold none. A tap that puts other solos out is one write.
6. With no other key down, a tap changes what is heard once, at touch-down, and not again on lift.
7. A half's M and its PLAY button always agree, whichever is used, and after a scene, session or preset load and an undo. A half's S and MIX's S agree.
8. ONE EDGE AT A TIME: with lane 1's KIT soloed, a tap on output C's S leaves only C heard, from every half, and lane 1's S out. A tap on lane 1's KIT S then leaves only lane 1's kit, on every output it is routed to. Held instead of tapped, each comes back on the lift. Two Ss on one edge both stay lit. For each of the 24 keys, from 1,000 random states: an M changes no other key, and an S changes only Ss on the other edge. A half with M and S both lit is silent.
9. Two Ms landing 10 ms apart both mute, and both come back when the holds end. Eight keys held at once settle one by one. An S on each edge, landing and lifting in every order, as taps and as holds, gives 4.3 and 4.5 and never shows both edges lit. An M or an S held across a REVERT and a scene load keeps its state until the finger lifts, then shows what the scene holds.
10. Everything that ends a press in 4.6 stores nothing. Over 10,000 random presses with long gates, ties, ratchets, fills, ALT and scene loads, every note-on has its note-off, nothing is left sounding, and a silenced half comes back on the hit it would have reached.
11. The output solo saves and loads, and a document without it opens with none. Undoing an edit does to it what it does to a part solo. Version 1.1.0 opens a document that has the new fields, in the session and in its scenes, and plays it as if no output were soloed; report if not. Held keys are never encoded.
12. Frames: §1's numbers at the reference, and every FULL layout. Nothing overlaps or clips ("E♭3", "127"). List every layout where 1.10 gave way, and every one still under a floor.
13. Pictures, dark and light, both modes: at rest and playing; M on a half, on both halves of a lane, on an output, on a half and an output; S on a half, on two, on an output; S on an output with M on a half; an output with nothing routed; painted mutes. Look at every one. Give them to Paul.
14. Painted mutes show only where there are some; a tap on that letter clears that output alone, and undo brings them back; any other letter ignores touches.
15. Compact's and both Minis' pictures are identical to step (2)'s with nothing soloed. With a solo lit on either edge, 6.2's taps clear it.
16. No locks or allocation on the render thread. Output is identical at buffer sizes 64, 256 and 1024. Four busy outputs cost no more to draw than before. Existing tests pass; list any you change, with why.
17. SCENES: for 200 random sets of keys that 3.5 allows, capture then load brings back exactly that set, in the same buffer as the rest of the scene. One tap on any key lights the edited dot. REVERT, and a tap on the playing scene on NOW and on BAR, put the set back when they land. Undoing a load brings back the keys as they were before it. Each thumbnail is 3.14's.
18. OLD SCENES: an old session with four scenes, output D muted and lane 1's RIFF soloed. After a tap on output B's M, each old scene loads with D muted, lane 1's RIFF soloed and B not muted, and a scene captured with B's M lit keeps it. Undoing a capture over an old scene leaves it loading the same way. In an old session with nothing muted or soloed, an S lit since goes out when any of its scenes loads.

§10 ACCEPTANCE (check each against this text before calling it done)
- Every lane half and every output has its own M and S, and each does what 3.1 to 3.4 say, in both modes.
- An S on one edge puts out the Ss on the other. No key changes another's M.
- Every scene brings back its own Ms and Ss, and once a key has been used, so do old scenes.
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
- Going from a lane's solo to an output's feels like one move.
- Without headers: RIFF and STACK are told apart by someone new to the app, and so are the red and green lanes by someone who confuses those colours.
- A solo left on is noticed after leaving the OUT tab.
- Everything reads in light mode.

§12 REPORT BACK (in your reply)
1. Tests 1 and 3 first, with any difference at all.
2. The findings, (a) to (g), with file:line. At the top, because Paul is waiting for them: (b)'s new-session answer, (c)'s MIX answer, and whether scenes already held the output mutes (f).
3. The pictures from test 13 and 6.3, and the lists from test 12.
4. What you hid, and anything you deleted.
5. The light values you used.
6. Which pictures and text in Fourfold's guide and App Store listing show the old OUT or MUTE tab.
7. Where this will conflict with unmerged branches, the Minis' and LIVE DISPLAY FIXES' above all.
8. A DECISION for Paul: what loading a preset does to solos and output mutes today, and whether it should bring the whole preset back, as a scene now does. Don't change it.
9. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: moving A to D on CC, RATCH or anywhere else; the KIT and STACK grids' headers; the PLAY buttons; bringing MIX back; mute or solo for each routing button; solos that replace each other on the same edge; Ms and Ss that hold across scenes; a key that clears every solo; host parameters or MIDI learn for M and S; the Minis' and Compact's layouts; anything not named here. When done, update the status log and pending tasks on the branch.
```

Board D on the canvas still lets two solos cross.

Want me to change board D so that an S on one axis clears the other, for you to try before it's built?
