# FERRY: DRUM RATCH ON THE LANES (raw text, ratified by Paul 2026-12-24)

Read against the code before anything was changed: `Docs/drum-ratch-lanes-findings.md`. Paul approved the plan on 2026-12-24, and with it these readings, where the text and the code disagree:

1. **DRUM has eight lane tabs, not ten.** Main hides ALT and MIX in DRUM, so the strip is POOL · EUCLID · KIT · VELOCITY · GATE · RATCH · RESETS · FILL. Test 18 checks eight.
2. **No strike looks at a next hit when it is laid out** (§2.5, §3.3). As built, strikes are laid out from the step, tempo and count, and cut afterwards by the choke. A lane ratchet is cut by its own part's next sent note. Only TIE's last strike looks ahead; for a lane ratchet it uses the part's own next due hit.
3. **Main's KIT HIT walk counts every lane hit**; §2.1 wants the kit's own. Ratchets follow §2.1; the walks are untouched.
4. **Locate and loop put the count at 0** (test 7), as the emitter's counter does, though the HIT walks land on the position's value.
5. **A lane ratchet counts under mute, solo and PLAY off** (§2.2); the emitter's counter does not.
6. **PER HIT's counts are tapped** (1 → 2 → 3 → 4 → 1), not dragged. Kept as built.
7. **The random and lock buttons are dev-only** (§4.10): nothing shows in a release build.
8. **#33373F, #2B2E36 and #9299A4 are new to the source.** Their light values come from the theme's mirror.
9. **LOCK does not hold the ratchets**, as it does not hold GATE.
10. **A due hit inside a fill region still moves the count** (§3.5).
11. The repo holds no `ferry-ratch-*` texts: "as built" is the source alone.
12. **OFFSET turns the other way** (tests 3 and 6, §8). As built, for the output ratchets and the RHYTHM tab alike, step i plays what step i + OFFSET held: STEPS 8, HITS 1, OFFSET 7 is the pass's SECOND hit, and the LAST hit is OFFSET 1. The lane ratchets use the built pattern; the tests check "the last hit" with OFFSET 1. (Found at step 3, after the plan was approved: not yet confirmed by Paul.)

---

FERRY: DRUM RATCH ON THE LANES: in DRUM mode ratchet moves from the outputs to the lanes, as a RATCH tab after GATE, with one ratchet for the drum and one for the kit

Ratified by Paul, 2026-12-24, in chat, from the "Fourfold RATCH · drums" canvas, page "Lane tab" (boards "RATCH lane tab" and "Lane 2 · DRUM settings open"). The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Names come from earlier ferries; search for them, don't trust them. "As built" means main as it stands, not any earlier ferry. Where source disagrees about an existing value, source wins; report each difference.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Every session, preset and scene saved before this ferry sounds exactly as it does now, note for note, until the user changes something. Nothing is converted on load. If anything below can't be built without breaking this, stop and report.

Branch: feature/drum-ratch-lanes, from main. Push it; merge nothing and ship nothing until Paul says. It must not touch the 1.1.0 build in submission.

Paul's aims, from chat: ratchet on the outputs works well in MELODIC mode and poorly in DRUM mode. By default all four drum lanes leave on one output, so that output counts every lane's hits together, drums ratchet at each other's mercy, and one drum's next note cuts off another's strikes. In DRUM mode, and only there, ratchet belongs on the Euclid lane, in the tab strip after VELOCITY and GATE, with one ratchet for the drum and another for the kit. MELODIC mode keeps ratchet on the outputs, unchanged. Lanes are never mixed: a session is all MELODIC or all DRUM. Labels and values only: no explanatory text anywhere in the interface.

Amends: RATCH TAB, RATCH EXPAND and RATCH V2 (claude/ferry-ratch-tab.md, -expand, -v2) in DRUM mode only; the GATE TAB's DRUM tab order (3.1); OUT GRID 6.1 in DRUM mode only (§5). Everything they say about the emitter ratchets' engine stands.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The emitter ratchet as built: its data type and every field; the decision function; the strike function, including what SPREAD's AUTO does (no ferry names it); RESTART's values, what it counts and what resets it; the choke; how pending strikes are keyed and cancelled.
(b) The RATCH tab's views as built: strip, value cells, chips, PER HIT, SPREAD, BEND, VEL, DEPTH, the settings button, the flares; and which can be reused with a different source of data.
(c) On DRUM lanes, every path that sends a main-drum note and a kit note, and how each part's "due to play" is worked out for its HIT walks (GATE and VELOCITY), including swapped and layered hits, MISSES, PASSES, DELAY, FILL, LAND and ALT.
(d) What resets the HIT walks' counts.
(e) A strike's length and velocity as built, whatever gate mode main has, and what LET RING, MIN NOTE, NUDGE and MONO do to strikes.
(f) Every place the per-lane, per-part GATE fields are stored or copied: sessions, scenes and lane loads, LOCK, lane copy and paste, compare, presets, undo, host parameters, snapshot.
(g) The lane tab strip in DRUM mode at every layout, its label widths with ten tabs, how the chosen tab is remembered, and what a remembered tab does when the mode lacks it.
(h) What the Euclid lane strip draws in the space above its cells and in the space below them on DRUM lanes, stopped and playing.
(i) The bottom-right panel's strip in both modes, and whether OUT GRID has landed.
(j) The random and lock buttons on tabs that have no random or lock content of their own.
Do not guess; report.

Build order, committing at each green step: (1) the findings; (2) capture every golden document's output, and the fixtures in test 1, on unmodified main; (3) the model and pure functions (§1, §2) with tests 2–9; (4) the engine (§3) with tests 10–17; (5) the tab (§4) with tests 18–23; (6) the panel (§5) with test 24; (7) VoiceOver (§6). Rerun test 1 at every step from (3).

SUMMARY
- DRUM mode's lane tabs: POOL · EUCLID · KIT · VELOCITY · GATE · RATCH · RESETS · FILL · ALT · MIX.
- Each lane card shows two ratchets, DRUM above KIT, each with its own on/off, Euclid pattern and strikes.
- Each ratchet counts only its own part's hits, and only its own next hit cuts off its strikes.
- The settings button opens RESTART, PER HIT, SPREAD and VEL in place; the other part shrinks to a slim strip that still works.
- On the RATCH tab, small ticks on the lane strip show which hits will ratchet this pass.
- In DRUM mode the bottom-right RATCH tab goes, except in a session where an output's ratchet is on.
- Every new ratchet starts off.

§1 MODEL
1.1 Per lane, additive-Optional: drumRatch and kitRatch, each the emitter ratchet's data type as built (0.1(a)): ON, STEPS, HITS, OFFSET, CHANCE, RESTART, COUNTS, PER HIT and its sixteen counts, SPREAD's length (AUTO included), BEND, VEL, DEPTH, with the same ranges, clamps and defaults. nil decodes as off, at the defaults. Don't write a second type; if the built one can't be reused, report why.
1.2 They travel everywhere (f) lists the per-part GATE fields: undo, session, presets, scenes (scene fields, and lane fields for a lane load), LOCK, lane copy, paste and compare, snapshot. nil travels as nil. Where APPLY TO ALL is offered it doesn't copy them. Random mode never changes them. No new host parameters.
1.3 They stay stored in a MELODIC session and do nothing there.
1.4 The four emitter ratchets keep their fields, meaning and engine in both modes. Nothing copies them to lanes.
1.5 Which part's settings are open is view state, per lane: DRUM, KIT or neither. Not saved, not undoable; it survives tab changes while the app runs and starts at neither.
1.6 Undo: one step for each toggle, chip, segment, drag and double-tap, as the emitter ratchets.
1.7 Fixed-size storage; no allocation or locks on the render thread.

§2 COUNTING AND DECIDING (pure, in Derivations.swift; the engine and every display call the same functions, never a second derivation)
2.1 A part's hit is one moment at which that part is due to play by its own rules, exactly as its HIT walks judge it (0.1(c)). All the notes it plays at that moment are one hit. The drum and the kit count separately, and no lane counts another's.
2.2 A hit counts whether or not it sounds: notes withheld by CHANCE, grid CHANCE, a gate or velocity OFF, a mute, a solo, a PLAY button or a muted output still move the count. So muting a part and bringing it back never shifts its ratchets. If the HIT walks on main differ from this on any point, report it and follow this text for ratchets only.
2.3 Count origin: the count returns to 0 whenever the HIT walks' counts do (0.1(d)), and on session or preset load. RESTART works as built, on the part's own count. FREE is the default.
2.4 The hit's index, the pattern check, CHANCE, the number of strikes and PER HIT: the emitter decision function as built, seeded by lane and part with a salt of its own. Replay-exact.
2.5 Strike starts, slots and velocity shares: the strike function as built, stepBeats being the lane's step for that hit. Where the built function looks at the output's next hit, a lane ratchet looks at the part's own next hit.

§3 ENGINE (DRUM mode only)
3.1 When a part's ratchet strikes a hit n times, every note that part sends on that hit sounds n times, on every output it leaves on, ALL included.
3.2 The choke: when a part next sends a note, that part's pending strikes that haven't started are dropped first. Nothing else drops them: not the lane's other part, not another lane, not another note on the same output. Key pending strikes by lane and part.
3.3 Order: velocity, gate, OFF, mutes and routing are decided once, for the hit, before it is struck. An OFF or muted hit has no strikes. A strike's length and velocity follow what main does for strikes today (0.1(e)), with the part's own next hit where it uses a next hit. NUDGE moves all of a hit's strikes together.
3.4 Strikes after the first don't count as hits for any walk, count, RESET or CC.
3.5 Fills: a lane ratchet doesn't strike notes played inside a fill region, nor LAND's note: a fill has its own ROLL. The counts run on as if no fill had played, so the pattern falls in the same place after it.
3.6 ALT: a part's hits in its ALT state ratchet as usual, wherever ALT sends them.
3.7 A held drum selector that plays live on the lane's hits is struck as the main drum is. A one-off preview is never struck.
3.8 Emitter ratchets still work in DRUM mode, for saved sessions. If output X's ratchet strikes a hit, its strikes replace the lane's on X, and the lane's still play on the other outputs. If X's ratchet lets that hit pass, the lane's strikes play on X. With every lane ratchet off, the output is identical to main's.
3.9 Stop, locate, loop, scene load, mode change, mute, solo and ALL NOTES OFF cancel pending lane strikes as they cancel an emitter's. Turning a ratchet off drops its pending strikes. No stuck notes.
3.10 The hit feed carries, for each part's hit, whether it ratcheted, whether CHANCE stopped it, and its strike count; each part's current index is readable by the UI as the emitters' is. Extend the built feed; no second stream.

§4 THE RATCH TAB (pt, at the 380.67 × 301 card; x and y from the card's top-left corner; the real frame wins)
4.1 The tab: RATCH, after GATE, before RESETS, in DRUM mode only. MELODIC's strip is unchanged. A remembered RATCH opens as any tab the mode lacks does today. Report the ten tabs' widths at every layout; nothing truncates.
4.2 The Euclid lane strip and its PLAY buttons at the top of the card are as built, plus 4.9.
4.3 Reuse the RATCH tab's built views (0.1(b)) for the strip, cells, chips, segments and settings button, with their gestures, resets, drag looks and type sizes. The sizes below are the new frames only.
4.4 Two parts, stacked: DRUM above KIT, x 10, 360.5 wide, never side by side. Neither open: DRUM at y 65, KIT at y 183, each 102 tall.
4.5 A closed part, x from its own leading edge:
 - The toggle: x 0, 44 × 102, radius 6.5, "DRUM" or "KIT", 10 heavy, centred. It sits under PLAY DRUM. On: fill the card's inner fill mixed 30% towards lane100, a 1 inner border of lane100, text #F2F4F7. Off: fill #1D1F24, a 1 inner border #33373F, text #9299A4. A tap turns that ratchet on or off.
 - The pattern strip: x 48, 264.5 × 64, starting and ending with the lane strip's steps.
 - The settings button: x 316.5, 44 × 102, radius 6.5, under PLAY KIT, the built icon and looks.
 - Under the strip, at y 70, 32 tall: STEPS, HITS, OFFSET, CHANCE in four equal cells, x 48, 136.5 wide; then the chips ×2 ×3 ×4, x 190.5, 122 wide, 3 apart. With PER HIT on, one lit chip, PER HIT, fills the chips' place and opens the settings.
4.6 The pattern strip draws as the RATCH strip as built (slots across the full width, the extra gap every four, strike marks at their time, width and velocity, spill, random counts fainter), except: a hit slot's fill is #2B2E36 mixed 24% towards lane100; side padding is 4.5, or 2.5 above 12 steps; top and bottom padding is 5. The current slot keeps its white outline. It takes no touches except PER HIT's, with the settings open.
4.7 Settings open on a part: a tap on its settings button opens it, and again closes it. Opening one closes the lane's other. The card's height never changes, and other lanes are untouched.
 - The open part is 184 tall: DRUM at y 65, or KIT at y 101. The other becomes slim, 26 tall: KIT at y 261, or DRUM at y 65.
 - Slim: the toggle, the strip and the settings button, each 26 tall, at the same x and widths. No values or chips. All three stay live. Extend their touch areas into the free space around them, never over another control.
 - Open, y from the part's top: the toggle, strip and settings button, each 56 tall. At y 61, 32 tall, x 48 to the trailing edge: STEPS, HITS, OFFSET, CHANCE, RESTART, five equal cells. Then three rows, 26 tall, at y 98, 128 and 158, each with its key at x 0, its segments at x 48, 208 wide, 2.5 apart, and one control at x 262 to the trailing edge: STRIKES (×2 ×3 ×4; PER HIT), SPREAD (AUTO ½ 1 2 3 4; BEND), VEL (FLAT FADE SWELL; DEPTH). BEND and DEPTH show key and value on one line. PER HIT's counts sit in the open strip, dragged as built.
4.8 States:
 - Ratchet off: strip, values and chips at 42%, still editable; toggle and settings button at full strength.
 - A hit that ratchets: its marks light in lane100 and the toggle's fill lifts towards lane100, on the built flare's timing. A hit CHANCE stopped: the built missed look, no lift. A hit that sends no note doesn't light, but the current slot still moves.
4.9 Ticks, on the RATCH tab only: over each lane-strip step on which the drum will ratchet this pass, n ticks for n strikes, centred on the step, in the space above the cells; for the kit, the same in the space below them. Each 2 wide, 5 tall, 1.5 apart, radius 0.5, lane100, #F2F4F7 while its hit sounds.
 - They come from §2's functions, CHANCE and random counts included, for the lane's current pass; when stopped, for the pass that play would start on. Redraw them when a value changes and at each pass.
 - None for a ratchet that is off, a hit that plays once, a hit inside a fill, or a part that can't sound.
 - A kit hit that falls between lane hits gets its ticks under its own step.
 - If the strip already draws something in either space (0.1(h)), the ticks take that space on this tab only, and it draws as built on every other tab. Report what gives way.
4.10 The random and lock buttons do here what they do on GATE.
4.11 Light mode: use the app's tokens and report the light values. Colours above are the dark ones.
4.12 Every layout: the same structure. If a card is shorter, take height from the pattern strips first, closed never under 36 and open never under 40; report any layout that still doesn't fit before shrinking anything else. Compact: the card's body as here, and while RATCH is selected each of the four lane strips above it draws its own ticks.

§5 THE BOTTOM-RIGHT PANEL IN DRUM MODE
5.1 No RATCH tab: the strip is as built without it (OUT · CC · SCENES once OUT GRID lands). Hide, don't delete.
5.2 Except: it shows, in its built place and working as built, whenever any emitter ratchet is on in the live document, however that came about (a saved session, a preset, a scene, a session switched from MELODIC). Once shown it stays until another session or preset loads, so turning the last one off doesn't pull the tab from under the finger. A ratchet that is sounding always has a visible control.
5.3 A remembered RATCH tab that isn't shown opens the strip's first tab.
5.4 MELODIC mode's panel is unchanged.

§6 VOICEOVER
6.1 Toggles: "Lane 2 drum ratchet", "Lane 2 kit ratchet", value "on" or "off".
6.2 Pattern strip: one static element, worded as the emitter's, with "Lane 2 drum" for "Emitter A".
6.3 Values, chips, PER HIT, SPREAD, BEND, VEL, DEPTH: as built, with the same change of name.
6.4 Settings button: "Lane 2 drum ratchet settings", with the expanded state.
6.5 The lane strip's steps add "drum ratchets 4 times" or "kit ratchets 2 times" where ticks show. Hits aren't announced as they play.

§7 TESTS (macOS target)
1. NOTHING SAVED CHANGES: every golden document, preset and scene gives the output captured in step (2), golden files unmodified. Include DRUM fixtures with each emitter ratchet on, over one output and four, with fills, ALT, swapped and layered kit hits, CHANCE, and every gate mode main has. Opening and saving an old document writes no lane ratchet.
2. Defaults: a new DRUM lane has both ratchets off, at the emitter's defaults.
3. Counting: a snare lane with 8 hits a pass at STEPS 8, HITS 1, OFFSET 7 ratchets the last hit of every pass and no other, whatever the other lanes play. Changing lane 3's HITS changes nothing on lane 2.
4. The kit's count moves only on the kit's own hits; the drum's only on its own.
5. Muting, soloing, CHANCE, OFF and PLAY off never shift the pattern (2.2).
6. FREE: a 4-hit lane at STEPS 8, HITS 1, OFFSET 7 ratchets on every second pass. RESTART as built, on the part's count.
7. Origin: transport start, locate, loop and an ALL reset put every count at 0; two renders from one start match.
8. PER HIT, random counts and CHANCE are replay-exact and differ between lanes and between parts with the same settings.
9. The ticks' prediction equals what the engine then plays, over 32 passes, with CHANCE 50 and counts {2, 4}.
10. Kick and hat on one step and one output: the hat ratchets, the kick plays once.
11. Choke: a snare hit at LENGTH 3 with hat notes on the same output loses no strikes to the hat or to its own lane's kit; the snare's own next hit drops the rest.
12. Drum and kit of one lane ratcheting the same hit keep their own counts, SPREAD and VEL.
13. A drum routed to A and C is struck on both.
14. Fills: no lane strikes inside a region or on LAND; the pattern after the region matches the same lane with FILL off.
15. Emitter and lane both on: the emitter's strikes win on its output for the hits it strikes; the lane's play elsewhere, and there on the hits the emitter passes.
16. Strike lengths and velocities match an emitter ratchet with the same settings on a session with one lane and one output, in every gate mode.
17. Stress: random changes of every control here with scene loads, stop, locate, mutes and mode changes leave nothing sounding. Output is identical at buffer sizes 64, 256 and 1024. No allocation or locks on the render thread.
18. Tab strip: ten tabs in 4.1's order in DRUM, MELODIC's unchanged, nothing truncated at any layout.
19. Frames: 4.4–4.7 at both references and every layout, with neither, DRUM or KIT open; nothing overlaps or leaves the card; "100%", "RESTART", "RUSH 100" and "SWELL" don't clip.
20. The pattern strips line up with the lane strip's first and last step.
21. Opening a part closes the lane's other, changes no data and adds no undo step; the slim part's toggle works.
22. Looks: off, on, ratcheted, missed and silent as 4.8; dims never stack.
23. Ticks: on RATCH only; drum above, kit below; none for a hit that plays once.
24. Panel: a new DRUM session has no RATCH there; a saved one with an emitter ratchet on has it, and keeps it after the ratchet is turned off, until the next load; loading a scene with one on shows it; MELODIC always has it.
25. Undo, scenes, lane loads, LOCK, lane copy and paste and presets carry both ratchets.
26. Existing tests pass; list any you change, with why.

§8 ACCEPTANCE (check each against this text before calling it done)
- Every session, preset and scene saved before this sounds the same.
- In DRUM mode each lane has a RATCH tab after GATE with a ratchet for the drum and one for the kit.
- "The last snare hit of the pass rolls" takes one lane, one toggle and three values, and stays true whatever the other lanes do.
- No drum's ratchet is moved or cut off by another drum.
- The ticks show what is about to ratchet, and they are right.
- MELODIC mode looks and works as before.
- Labels and values only.
- The work is on feature/drum-ratch-lanes, pushed, not merged and not shipped.

§9 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- Snare rolls and hat ratchets sound right on a General MIDI drum app and one hardware machine at 90 and 140 BPM.
- Drum and kit ratcheting against each other is musical, not a mess.
- The closed card's values and chips are easy to change while playing.
- The slim strip is easy to toggle.
- The ticks can be read at a glance and don't distract.
- Everything reads in light mode.

§10 REPORT BACK (in your reply)
1. Test 1's result first, with any difference at all.
2. The findings, with file:line, including what AUTO and RESTART do.
3. Where the HIT walks' idea of a hit differs from 2.1 and 2.2.
4. Every frame at every layout, the ten tab widths, and the light-mode values.
5. What gives way to the ticks (4.9).
6. What version 1.1.0 does with a session saved by this build.
7. Anything in this spec that contradicted the code, and the branch's last commit.

Out of scope: ratchet in MELODIC mode; ratchet per kit drum; flams; a pitch per strike; copying emitter ratchets to lanes; FILL's ROLL; host parameters; ticks on other tabs; anything not named here. When done, update the status log and pending tasks on the branch.
