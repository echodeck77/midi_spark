FERRY: EMITTER TOGGLES ON THE CONTROLLER (four decks, step 1)

From Claude desktop ("I" below), 2027-01-02, after FERRY DIALOGUE 1 and 2 and your REPLY 1 and 2. "R2 1.2" means section 1.2 of your reply 2. If Paul sends you this, it is his go for step 1 and for nothing after it. The mock-up isn't shared with you, so this text is the whole spec. Read it literally, and audit against it, not a plan paraphrase. Where source disagrees about something that already exists, source wins; report each difference. Do not guess; report.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. With no Controller loaded, every session, preset and scene sounds and behaves exactly as it does now. A Controller session saved by 1.2.0 reopens with the same instances on the same sides and every emitter in. If anything below can't be built without breaking this, stop and report.

BRANCH: feature/controller-toggles, from the latest main; say which commit. Use a checkout no other session is using. Your two replies are still uncommitted in the shared one: move them here and commit them first. Push it; merge nothing and ship nothing until Paul says. Don't touch any submitted or released build.

PAUL'S AIMS, from chat: play four Fourfolds like DJ decks, and bring in as many emitters as he likes from any of them. Emitters, not lanes, in MELODIC and in DRUM, because they are far more reachable and easier to understand. Single drums are brought in with OUT, PLAY or scenes. Labels and values only: no explanatory text anywhere in the interface.

MY CHOICES, NOT PAUL'S (build them; he may change them)
- A cue lands on the next bar line by itself. A GO button may come later (R2 1.6).
- An emitter that goes out always ends its notes at the line, whatever its channel (2.3). So step 1 needs no SHARED or SEPARATE setting, and your QUESTION 1 can wait.
- All four toggles work with nothing routed there (3.4), and in random mode and lock mode (3.8).
- What happens when the Controller goes (3.6), as you recommended in DECISION A.
- The looks, dark and light (§4).

SUMMARY
- Under each side's selector, one row of four toggles, A to D: the emitters of that side's Fourfold.
- A tap cues an emitter in or out. Everything cued for a bar line lands on it together, in both instances.
- The toggles sit above scenes. Nothing that lands in the instance changes them.
- An emitter that is out sends no notes and no CCs.
- The Controller saves which are out. Fourfold saves nothing new.

§1 WHAT A TOGGLE IS ("in" and "out" are its two states; OUT in capitals is the tab)
1.1 Four for each instance, one for each output, the same in MELODIC and DRUM. Each is on its own, and any number can be in.
1.2 They belong to the instance, so they go with it when the sides swap. An instance put on a side starts with all four in, so nothing you hear changes.
1.3 They aren't part of the document. No scene, preset, session, sequence row, REVERT, undo step, edited dot, thumbnail or lane copy holds or changes them, and random mode never does. No host parameter.
1.4 An emitter is heard when its toggle is in and the scene lets it be heard. The scene's own mutes, solos and PLAY buttons work as now, underneath. Out means silent on that output and on ALL.

§2 ENGINE
2.1 Your word, as R2 1.1 has it: the outputs open before the line, those open after it, and the line, laid over the mutes at the one place the Router reads them. One function, "a shut output has no cells", serves the engine and every display. With no Controller the word is empty and nothing is read.
2.2 THE LINE. A note belongs to the side of the line that its beat is on.
 - Going out: from the line on, the emitter starts nothing, not even what was already scheduled, such as a late NUDGE or FEEL note or a ratchet strike.
 - Coming in: it plays every note whose beat is on or after the line, as if it had been in all along, including one that NUDGE or FEEL puts slightly before it. Its lanes never stop counting.
2.3 SOUNDING NOTES. An emitter going out ends every note it holds just before the line, on its own output and on ALL (with the tag you need, R2 6.2), whatever its channel and however long the note was meant to be. "Just before" is far enough ahead that a host merging two plug-ins can't put the end after a note that starts on the line. Say how far you chose.
2.4 A note coming in from another instance can sound slightly before the line, through FEEL or NUDGE. The end in 2.3 must not cut it at the same pitch. Test it. If it does, say how early such a note can be and what you did about it.
2.5 CCs. An emitter that is out sends none, LOW included, at the landing and at every transport start, stop, loop or jump after it (R2 1.2). A ramp stops at the line, where it is. When the emitter comes back in, its next hit sets the CC, as after a mute.
2.6 A held drum pad makes no sound on an emitter that is out (R2 1.4). Controllers arriving from outside still pass through (R2 1.3).

§3 CUEING, SAVING, GOING
3.1 A tap cues its toggle to the other state. The Controller picks the next host bar line at least 60 ms ahead, or two buffers if that is longer, and writes it to every instance with something cued, in one main-thread turn.
3.2 A second tap before then takes the cue back. In the last 60 ms the landing stands, and the tap becomes a cue for the next line, which the Controller holds until the first has landed (R2 1.5).
3.3 With the transport stopped, a tap lands at once. At a stop, loop or jump before the line, the cue lands there. A line that has landed never comes back, even if a loop returns to before it (R2 6.1).
3.4 All four always work, even with nothing routed there, because a scene can send lanes there.
3.5 SAVING. The Controller saves which outputs are out, for each instance it has on a side, in new keys beside left and right. On reopening, each Fourfold looks its own up by ID as it starts, so that it makes no sound it shouldn't (R2 1.7). Say what happens when the host loads the Controller last.
3.6 THE CONTROLLER GOES, or its side chooses another instance: a waiting cue is dropped, and emitters that are out stay out until the transport stops, when they come back in. 5.3 lets one in sooner.
3.7 Closing the Controller's window changes nothing: a waiting cue still lands. Two Controllers with one instance show and switch the same toggles, and 3.6 applies when the last one lets go.
3.8 The toggles work in random mode and lock mode, when the rest of the side is dimmed.

§4 THE ROW (pt; dark mode's hex, or the app's token where one exists)
4.1 Under each side's selector, at y 64, 44 tall, the side's full width: four of 139, 7 apart, at 1190 × 726; four of 86, 6 apart, at 760 × 480. The card starts at y 116. Every other window follows the same rule, stacked sides included. Report with a picture anything that flags or falls under a floor, and shrink nothing else for it.
4.2 The row's four outer corners take the selector's radius; every other corner is 3.
4.3 In a toggle: a play mark 6 wide and 7 tall and the letter, 15 heavy, centred together 14 from the top. Under them a light for each lane routed there, 8 × 8, radius 1.5, its centre 11 from the bottom and in the middle of that lane's share of the width, in lane order.
4.4 A toggle that is in: the ground is the lanes routed there, in equal shares, each in lane100. Letter and mark #0D0F14, the mark filled. Lights #0D0F14 at 30 %, going to white on that lane's hits.
4.5 A toggle that is out: ground #22252B. Letter and mark #B4BAC4, the mark an outline. Lights lane100 at 28 %, going to lane100 on that lane's hits, so a deck can be followed before it is heard.
4.6 NOTHING ROUTED: ground #1D1F24, letter and mark #808793, no lights. The mark is filled when in and an outline when out.
4.7 Lights rise and fall on the built flare's timing. They follow the hits a lane sends to this output. Where the scene silences the lane there, with PLAY, a mute or a solo, its light is a flat line, 8 × 2.
4.8 CUED: a border inside the edge, 2 wide, #F2F4F7, and the toggle changes between its two looks every half beat until it lands. With Reduce Motion, the border alone.
4.9 The letter is never in a lane's colour, as on OUT. No patterns under the letters yet (R2 1.8).
4.10 A side with no instance: four empty toggles at 32 %, inert.
4.11 LIGHT MODE, in LIGHT MODE §1's tokens. In: each lane's fill; letter, mark and lights in value, the lights at 30 % until a hit. Out: control with its lip; letter and mark in label; lights in the lane's fill, going to its ink on a hit. Nothing routed: card, no lip, key. Cued: the border in sounding. Show Paul what you used.
4.12 VOICEOVER: "Left output A", value "in" or "out", and "cued" while one waits. After the side's selector, in order. No hints, and hits aren't announced.

§5 IN FOURFOLD
5.1 For an emitter that a Controller has put out, OUT shows its letter and its routing buttons grey, as for a mute, with M unlit. OUT draws from the stored mutes, so give it the function in 2.1. The other tabs follow by themselves (R2 6.3).
5.2 While a Controller has the instance, M is the ordinary mute.
5.3 Once the last Controller has let go, a tap on the M of an emitter that is still out lets it in at once, and M stays unlit. In Compact's OUT, a tap on that output does the same.

§6 BUILD ORDER, committing at each green step
(1) On the branch point, capture every golden document's output.
(2) The word and the line, with tests 2 to 4.
(3) The notes' ends, CCs and drum pads, with tests 5 and 6.
(4) Cueing, saving and going, with tests 7 to 9.
(5) The row and its looks, VoiceOver and light mode, with test 10.
(6) Fourfold's OUT (§5), with test 9 again.
(7) §8's table and §9's check, ready for Paul.
Rerun test 1 at every step.

§7 TESTS (macOS target)
1. NOTHING CHANGES: with no Controller, every golden document, preset and scene gives the output captured in step (1), message for message, at buffers of 64, 256 and 1024, golden files unmodified. The same with a Controller loaded and all four in.
2. HAND-OVER: two instances on one channel, an emitter of one going out and an emitter of the other coming in on one line, at all three buffer sizes. Every note whose beat is before the line comes from the first, apart from the late ones 2.2 drops, and every other from the second. No gap, no double, no stuck note. Include long gates, notes held to the next hit, ratchets, fills, ALT, FEEL and NUDGE both ways (2.4).
3. For every set of toggles, mutes, solos and PLAY flags, an output is heard exactly when 1.4 says.
4. A cue that meets a stop, a loop and a jump before its line, and a loop back to before a line that has landed.
5. An emitter that is out sends nothing of its own over 10,000 random edits, scene loads, transport starts, stops, loops and jumps: no note, no CC, no LOW. Every note-on has its note-off, on its output and on ALL.
6. A scene, a REVERT and a preset landing on the same line as a cue, and under an emitter that is out.
7. Taps 61 ms and 59 ms before the line, two taps in one bar, and cues on both sides at once.
8. SAVING: the same emitters are out after a reopen, with the Controller loaded before its Fourfolds and after them. A 1.2.0 session opens with every emitter in. Say what 1.2.0 does with a session saved by this build.
9. GOING: 3.6, 3.7 and 5.3, stopped and playing, with one Controller and with two.
10. Frames at every window size in your sweep. Pictures of every look in §4, dark and light, and of OUT as 5.1. Look at each one, then give them to Paul.
11. No locks or allocation on the render thread. Existing tests pass; list any you change, with why.

§8 THE iPAD TABLE (Paul's iPad, about half an hour; write the steps out for him)
8.1 The timings still owed: claude/ferry-controller-step-1.md 5.2 and 5.3.
8.2 The interface thread and AUM's DSP load with four busy Fourfolds and the Controller, on SCENES and on LANES on both sides, with the lights and without them. If the lights cost too much, say so, and they go.
8.3 If the table is bad, step 2 waits for it.

§9 PAUL'S CHECK, in AUM (write this out for him with the build)
1. Two melodic Fourfolds on two synths. Cue an emitter out on one and in on the other in the same bar: they swap on the bar, with no gap.
2. The same with both on one synth and one channel: nothing cut short after the line, nothing left hanging.
3. Cue out a long chord: it stops at the bar, and only the synth's own release rings on.
4. A drum Fourfold with its whole kit on A: one tap brings in the kit.
5. With an emitter out, change scene: it stays out.
6. Remove the Controller: emitters that are out stay out. On that Fourfold's OUT, tap the grey emitter's M: it comes back, and M stays unlit.
7. Save, force-quit AUM and reopen: the same emitters are out.
8. His own saved sessions sound as they did.

§10 ACCEPTANCE (check each against this text before calling it done)
- With no Controller, nothing sounds or looks different.
- Any number of emitters can be in, from both sides, and each cue lands on the bar.
- From the line on, an emitter that is out is silent: no note, no tail held by Fourfold, no CC.
- No scene, REVERT or preset moves a toggle.
- Removing the Controller makes no sound appear.
- Labels and values only. Dark and light are both checked.
- The branch is pushed, not merged and not shipped.

§11 REPORT BACK (in your reply, and as Docs/ferry-controller-toggles-report.md)
1. Test 1 first, with any difference at all. Then 2.3's distance and 2.4's answer.
2. The pictures from test 10, and every window that flagged.
3. What a host that loads the Controller last does (3.5).
4. §8's steps and §9's check, ready to hand to Paul.
5. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: four decks, presets on a deck, the sequence, program changes, GO, patterns under the letters, moving and deleting scenes, playing on another deck's key, pads, MIDI learn, stopping controllers that arrive from outside, anything not named here. When done, update the status log and pending tasks on the branch.
