FERRY: CC PARTS: a CC slot can follow one part of a lane (RIFF or STACK, DRUM or KIT), and can take its value from that part's VEL or GATE walk

Ratified by Paul, 2026-12-27, in chat, from the "Fourfold CC · drums and melodic" canvas. The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Names come from earlier ferries; search for them, don't trust them. "As built" means main as it stands. What I say is there today comes from earlier ferries and screenshots of the released app, not from source: where source disagrees about an existing value, source wins; report each difference. The new values here are new, and source doesn't override them.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Every session, preset and scene saved before this ferry sends exactly the MIDI it sends now, notes and CC, in the same order, until the user changes something. Nothing is converted on load. If anything below can't be built without breaking this, stop and report.

Branch: feature/cc-parts, from main. Push it; merge nothing and ship nothing until Paul says. Don't touch any submitted or released build. OUT GRID (the tab strip), GATE ABS | REL (the time to a part's next note) and DRUM RATCH LANES (a part's hits) all touch code this uses. Say which have landed before you start, and which branch you would build on if one hasn't.

The aim, agreed with Paul in chat: CC does less for drums than for melodic lanes. HITS sends the same value every time, RIFF needs the riff grid, which DRUM mode doesn't have, and a slot follows only the lane's own hits, so a kit or a stack can't drive one. With VEL and GATE as values, an accent can change a drum's tone as well as its volume, and a long gate can send a long decay, even to a machine that ignores note length. With FROM picking a part, a kit can open a reverb for its own notes, and a stack in the gaps can move its own filter. CC numbers stay numbers: Paul doesn't want names for them. Labels and values only: no explanatory text anywhere in the interface.

Paul hasn't seen four parts of this: the one-pass limit (2.5), the CC going out before its note (§4), HIGH and LOW sending while stopped (§5), and light mode (6.7).

Amends CC SLOTS (claude/ferry-cc-slots.md) 1.1, 3.1 to 3.3 and 5.5; CC PAGE V2 (claude/ferry-cc-page-v2.md) 2.4, 3.2, 4.1 and 4.3; and STACK WHEN (claude/ferry-stack-when.md) 5.1, for slots set to a stack and nothing else. Everything else in them stands.

HOW TO WORK
Plan Mode first. Before changing anything, report with file:line:
(a) A CC slot as built: every field, how many slots an output has, and what the released version does when it decodes a slot holding a field or a value it doesn't know.
(b) Where a slot takes its lane's hits, its time to the next hit and its rank, and what riff rests, SWAP, FILL, ALT, CHANCE, OFF, NUDGE, a lane mute and a solo do to them today.
(c) PING, CLIMB and PASSES: what each one counts, and PASSES' range.
(d) When a slot's CC and a note are due at the same moment: are they at the same sample, and which goes out first, on one output and on ALL?
(e) For each part (RIFF, STACK, DRUM, KIT): the function that says when it is due to play, the one that gives the time to its next, and the ones that give its velocity and gate walks' column and level, now and ahead. Say which of these GATE ABS | REL or DRUM RATCH LANES already wrote.
(f) What a slot on RIFF sends in a DRUM session today.
(g) The CC rows, the edit page, the trace and the lane picker as built: every frame in every layout, and which bar the trace shows.
(h) Everywhere a slot's fields are stored or copied: session, presets, scenes, compare, undo, random mode, the Controller, snapshot.
(i) How a note preview reaches an output while the transport is stopped.
Do not guess; report.
Build order, committing at each green step: (1) the findings; (2) on unmodified main, capture the full MIDI out, CC included, of every golden document and of test 1's fixtures; (3) the model and pure functions (§1 to §3) with tests 2 to 10; (4) the engine (§4, §5) with tests 11 to 14; (5) the page (§6) with tests 15 to 18; (6) VoiceOver (§7). Rerun test 1 at every step from (3).

SUMMARY
- FROM picks a lane and a part: RIFF or STACK on MELODIC, DRUM or KIT on DRUM.
- RIFF and DRUM are the lane's own hits, as every slot follows today. STACK and KIT are that part's own notes.
- VALUE gains VEL and GATE: the level, 1 to 4, that the part's own velocity or gate walk gives the hit, spread from LOW to HIGH.
- A slot's CC goes out before the note it belongs to.
- With the transport stopped, dragging HIGH or LOW sends the value.
- Every slot saved before this sends what it sends now.

§1 MODEL
1.1 Per slot, additive-Optional, beside driverLane: part, FIRST or SECOND. FIRST is RIFF or DRUM and SECOND is STACK or KIT, by the session's mode, so a slot keeps its side when the mode changes. nil is FIRST.
1.2 Per slot, additive-Optional: walkValue, VEL or GATE. nil means valueMode decides, as today. Choosing VEL or GATE sets it, and sets valueMode to HITS. Choosing any other value clears it. Don't add cases to valueMode: the released version must still open the session.
1.3 STACK as a value is the stored RIFF. Only its label follows the part.
1.4 Defaults don't change, and a new slot stores neither field. Auto FROM (driverLane nil) is always FIRST. Picking a tile stores the lane and the part together.
1.5 Both fields go everywhere (h) lists the slot's others. Random mode treats them as it treats driverLane. No new host parameters. If Fourfold Mini has landed, it plays them and still has no CC page.
1.6 Undo: one step for each pick and each VALUE tap, as today. Fixed-size storage; no locks or allocation on the render thread.

§2 A PART'S HITS (pure, in Derivations.swift; the engine, the trace and the picker all call the same functions)
2.1 RIFF and DRUM: the lane's hits exactly as a slot follows them today, including hits on a riff rest and hits the kit has swapped.
2.2 STACK and KIT: each moment that part is due to play by its own rules, at the step where it sounds. All the notes it plays at that moment are one hit.
 - STACK: WHEN and FIRST, gap stacks included.
 - KIT: SWAP or LAYER, ON with its sub-options, PICK, OFFSET and DELAY. With SWAP | LAYER off, it has no hits. The slot sends its one CC number whichever of the kit's drums plays.
2.3 Use the function the part's own HIT walks use (e). DRUM RATCH LANES 2.1 is the same idea. Don't write another.
2.4 A hit counts whether or not it sounds, as for a slot today: CHANCE, OFF, a mute, a solo, a PLAY button or no output don't stop it. If (b) finds that one of these does stop a slot today, it stops STACK and KIT too; report it. Ratchet strikes after the first don't count.
2.5 HOLD and RAMP are shares of the time to the next hit. For RIFF and DRUM that is as built. For STACK and KIT it is the time to that part's own next hit, or one pass of the lane if that is shorter. Without the limit, a kit that plays one pass in four would hold its CC open for bars. HOLD at 100 still holds until the part's next hit, however far off.
2.6 PING, CLIMB and PASSES count what they count today (c). Where that is hits, they are the part's own.

§3 VALUES (pure)
3.1 VEL reads the part's own velocity walk and GATE its own gate walk: the level, 1 to 4, of the grid column that walk gives this hit, after FLIP. Where the part has no note on the hit (a riff rest, a swapped hit), it is the level a note there would have.
3.2 value = LOW + (level − 1) ÷ 3 × (HIGH − LOW), rounded as RIFF rounds. Level 1 is LOW and level 4 is HIGH. LOW may be above HIGH.
3.3 Only the level counts. MIN, MAX, SHORT, LONG, OFF, ABS, REL, AS SAVED, LET RING, MIX VEL and the kit's trims change no CC, so a drum can keep one volume while its CC moves. Level 1 is LOW even where OFF silences the note, and inside a fill.
3.4 RIFF with FROM on a stack: the highest rank the stack strikes on that hit, through the built RIFF formula. If it strikes none, there is no new value, as with an empty riff column today.
3.5 TO at NEXT goes to the part's own next hit, its value worked out ahead by these same functions. If the hit lands with a different value, jump to it, as built. If the next hit is more than one pass away, the ramp is finished within the pass (2.5) and waits there.
3.6 Everything else about the shape, the rate limit and the output is as built. TO shows for VEL and GATE as it does for RIFF.
3.7 DRUM mode has no RIFF value.
 - A slot already on RIFF in a DRUM session keeps sending what it sends today (f) until another value is tapped.
 - A slot on STACK whose session switches to DRUM plays and shows as HITS from the KIT. Its stored value isn't touched, so switching back restores it.

§4 THE CC GOES FIRST
4.1 On a hit, the slot's new value goes out ahead of every note that starts at that moment on the same output, so the note starts with it.
4.2 The value goes out when the hit's note does. Swing, DELAY and NUDGE move the two together.
4.3 If (d) finds that slots already do this, change nothing. If not, only a slot that stores a part or a walkValue takes the new order, and every other slot keeps today's. Then it is a DECISION for Paul whether the others should change too.

§5 HIGH AND LOW WHILE STOPPED
5.1 With the transport stopped, dragging HIGH or LOW sends that slider's value on the slot's output, channel and CC number as it changes, so the range can be heard and a host's MIDI learn can catch it. At most one message every 10 ms, and always the last value. Use the path note previews use (i).
5.2 Only while the slot is on and its output isn't muted. No other control sends anything, nothing is sent on lift beyond the last value, and nothing changes while the transport runs.

§6 THE PAGE (pt, from the released app's CC page, a panel of 379 × 318.5; the real frame wins)
6.1 Everything not named here keeps its built frame, look and gesture: the tab strip, back, power, the stepper, the emitter tile, the sliders, TO, CURVE and PASSES.
6.2 FROM's tile holds the built lane chip, then 5, the part's name (RIFF, STACK, DRUM or KIT, 11.5 heavy, #F2F4F7), and the built chevron at its trailing edge. It is 91 wide for all four names, so nothing moves when the part changes. The room comes from the space between the stepper and ON, then from the header's gaps, never under 5. If a layout needs more, narrow the stepper, never under 78. Don't shrink any text.
6.3 VALUE: equal segments across the built row, with the built gap and looks.
 - MELODIC: HITS · RIFF · VEL · GATE · PING · CLIMB. The second reads STACK while FROM is on a stack.
 - DRUM: HITS · VEL · GATE · PING · CLIMB. A slot still on RIFF (3.7) lights none of them.
6.4 The trace, as built, for the part's hits, with these changes:
 - It shows the bar that is playing, because a walk or a kit can change from bar to bar; when stopped, the first bar. If it does something else today, tell me before changing it for today's slots.
 - Behind the line, faint lines the width of the trace, 1 thick, at the values the levels give: four for VEL and GATE, #373B44; eight for RIFF and STACK, #2A2D34. None for HITS, PING and CLIMB.
 - On a KIT, the note number of the drum that plays (9 bold, #B4BAC4) stands centred under each hit in place of its tick. A number that would touch the one before it isn't drawn, and that hit keeps its tick.
6.5 The picker opens from FROM or from the trace, as built. It now fills the page under the header, down to 12 above the panel's bottom edge, in place of the trace, VALUE and every control.
 - Eight tiles in two columns, 5 apart, about 168 × 55: lanes 1 to 4 downwards, RIFF or DRUM on the left, STACK or KIT on the right. Radius 8, inset 8.
 - At the top of a tile: the built lane chip, 6, the part's name (12 heavy, #F2F4F7). In DRUM mode, at the trailing edge (10 bold, #B4BAC4): the main drum's note number, or the kit's lit ones from the lowest rank up, each number once. If they don't all fit: as many as fit, then "+" and how many are left.
 - Along its foot, the same bar as the trace, one cell for each of the lane's steps, 9 tall, radius 2, 2 apart (1 above 24 steps): the part's hits in lane100 at 80%, other steps #2C2F36. The step that is playing is #F2F4F7 on a hit and #4A4E57 on any other.
 - The tile in use: lane100 at 18%, with a 1.5 inner ring of lane100. The others: #20232A, no ring.
 - A tap picks that lane and part, and closes the picker. FROM or back closes it and changes nothing. A part with no hits in the bar still shows and can be picked.
6.6 The rows: a slot on a stack or a kit shows STACK or KIT under its number (9 bold, #B4BAC4, or #8A909A when the slot is off). RIFF and DRUM add nothing. If the word needs room, lower the top of the trace by the same amount in all sixteen cells.
6.7 Light mode: use the app's tokens and report the light values. The colours above are the dark ones.
6.8 Every layout has the same structure. Nothing is under 9 pt, clips, overlaps or scrolls.

§7 VOICEOVER
7.1 FROM and the trace: "From lane 3 kit". Picker tiles: buttons, "Lane 3 kit", the one in use selected.
7.2 VALUE: "Velocity" and "Gate" for VEL and GATE, and "Stack" where it reads STACK.
7.3 Rows: as built, with the part: "Output A, CC 91, lane 4 kit, on".

§8 TESTS (macOS target)
1. NOTHING SAVED CHANGES: every golden document, preset and scene gives the output captured in step (2), CC and notes, in the same order, at buffer sizes 64, 256 and 1024, golden files unmodified. The fixtures have every slot on, with every value, auto and picked FROM, on MELODIC and DRUM, RIFF on a DRUM session included, across riff rests, SWAP and LAYER, gap stacks, CHANCE, OFF, FILL, ALT, NUDGE and mutes. Opening and saving an old document writes neither new field.
2. The released version opens a session whose slots use VEL, GATE, STACK and KIT, and plays those slots as HITS or RIFF on the lane's own hits. Say how you checked.
3. Levels: LOW 12 and HIGH 118 give 12, 47, 83 and 118. LOW 118 and HIGH 12 give 118, 83, 47 and 12. FLIP reverses either. LOW equal to HIGH gives one value.
4. A gate grid of 1, 2, 1, 4, 1, 1, 3, 1, the DRUM gate walk forward on HIT with LEN 8, a lane of 11 hits in 16 steps, GATE, HOLD 100, LOW 12, HIGH 118: the first bar's hits are at 12, 47, 12, 118, 12, 12, 83, 12, 12, 47, 12.
5. Own walks: VEL from the RIFF and VEL from the STACK of one lane each follow their own walk's direction, EVERY, LEN, STRIDE and SHIFT over 8 bars. The same for GATE, and for DRUM and KIT.
6. The level is the note's: outside fills, for every note a part sends in 32 bars, the slot's value comes from the grid row that set that note's velocity (or its length). Changing anything 3.3 lists changes no CC.
7. KIT hits: SWAP and LAYER, each choice of ON, PICK 2 of 5, OFFSET 1 and DELAY 3. The slot fires where the kit's note is due and nowhere else, and never with SWAP | LAYER off.
8. STACK hits: NOTE, REST and GAP, alone and together, with and without FIRST. The slot fires on the stack's steps and nowhere else, and a slot on the same lane's RIFF doesn't change.
9. STACK as a value: LOW 30 and HIGH 116 give 55, 79 and 116 for ranks 3, 5 and 8. A chord of ranks 3 and 8 gives 116.
10. The one-pass limit: a kit on the first hit of one pass in four, 16 steps, HITS, HIGH 112, LOW 10, HOLD 25, RAMP 50, LIN. The value is 112 for 4 steps, reaches 10 at 12 steps, and stays there until the kit plays again. At HOLD 100 it stays 112.
11. The CC goes first: for every part and value, on one output and on ALL, with swing, DELAY and NUDGE at −20 and +20, at 64, 256 and 1024. (For slots in 4.3's old order, test 1 instead.)
12. The trace equals the engine: 32 bars, every slot on random settings; each value and time drawn is what was sent. Failures print a seed.
13. TO at NEXT arrives at the part's next value on its next hit, with HIT walks too, or within one pass if that is sooner.
14. Stopped: dragging HIGH, then LOW, sends their values to the slot's output, channel and number, the last one included. Nothing is sent with the slot off, the output muted or the transport running, or from any other control.
15. Page frames at every layout, in both modes, with all four part names, three-digit CC numbers and a kit of eight different notes.
16. Picker: opens from FROM and from the trace; the tile in use is lit, auto included; a pick is one undo step; FROM and back change nothing.
17. MELODIC to DRUM and back keeps every slot's lane, part and value.
18. Rows: STACK and KIT show under the number, on and off, and all sixteen traces share one height.
19. Stress: random changes of every control here with scene loads, mode changes, stop, locate and mutes. After a mute, every slot that was on has sent its LOW. Output is identical at 64, 256 and 1024. No locks or allocation on the render thread.
20. Existing tests pass; list any you change, with why.

§9 ACCEPTANCE (check each against this text before calling it done)
- Every session, preset and scene saved before this sends the same MIDI.
- A hat keeps one volume while its decay follows the GATE grid, and each hit already has its own decay when it starts.
- A kit that plays now and then opens a send for its own notes, and the send is closed again within a pass.
- A stack in the gaps moves its own filter while the riff's slot does something else.
- FROM says which part drives a slot, on the page and on the rows.
- Painting the VEL · GATE grid changes the CC at once.
- CC numbers are numbers, with no names. Labels and values only. Dark and light are both checked.
- The branch is pushed, not merged and not shipped.

§10 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- On a hardware drum machine over MIDI, each hat takes its own decay and not the last hit's.
- In AUM, MIDI learn catches a slot while HIGH is dragged with the transport stopped.
- The eight tiles are easy to read and hit while playing.
- Six VALUE segments read and tap well at the smallest layout.
- GATE on a decay sounds like phrasing on a drum synth app.

§11 REPORT BACK (in your reply)
1. Test 1's result first, with any difference at all.
2. The findings, (a) to (i).
3. What (d) found, and 4.3's DECISION if there is one.
4. What the released version does with a session saved by this build.
5. Every changed frame at every layout, the space left in the header, and the light values.
6. Which guide, website and App Store pictures show the CC page, and which of their words need to change.
7. Anything in this text that contradicted the code, and the branch's last commit.

Out of scope: names for CC numbers; more slots; CC on a lane tab; a slot's own output or channel; CC from a note's final velocity or length; ratchet strikes on CC; a slot that opens only during FILL; host parameters; the walks, the grids, the stack and the kit themselves; new guide, website or App Store pictures; anything not named here. When done, update the status log and pending tasks on the branch.
