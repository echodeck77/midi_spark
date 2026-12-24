FERRY: FOURFOLD CONTROLLER, STEP 1: a second plug-in that finds the Fourfolds in the same host and plays the scenes of two of them

Asked for by Paul, 2026-12-24, in chat with Claude ("I" below). There is no mock-up: this is a plain first look for him to judge on a device. Read this text literally, and audit against it, not a plan paraphrase. I haven't seen the source. Names come from earlier ferries; search for them, don't trust them. Source and Paul's later decisions win; report each difference. Do not guess; report.

Paul's aims, from chat: Fourfold presents as two AUv3 plug-ins. Fourfold Controller finds the Fourfolds in the host and controls a melody one and a drums one from one window. Later it will also show riff, stack and perhaps the Euclid lanes. The first step is two selectors, each choosing an instance, and two scene grids showing what was chosen. He also wants to know whether Euclid and riff edits made this way would have latency he can feel; §5 measures it.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. With no Controller loaded, every session, preset and scene sounds and behaves exactly as now. Fourfold's own component type, subtype, manufacturer, name, ports and parameter addresses don't change. If anything below can't be built without breaking this, stop and report.

BRANCH
feature/controller. Branch from the newest branch that has SCENES with punch and lane chips (claude/ferry-scenes-punch.md); say which, and its commit. Push it; merge nothing and ship nothing until Paul says. Don't touch the 1.1.0 build in submission. feature/out-grid, fix/live-displays and the drum ratchet work may be under way: don't edit the bottom-right tab strip or the note feed here, and say where this will conflict with them.

MY CHOICES, NOT PAUL'S (build them; he may change them): EDIT isn't on the Controller (4.3); choosing an instance that is on the other side swaps the two (3.3); the starting choices (3.4); the CONTROL ports (1.4).

FIRST, FIND OUT (Plan Mode; report with file:line before changing anything)
(a) The extension: its principal class, how it creates the audio unit and its page, on which threads and in what order, and what it would take for one principal class to serve two components.
(b) Every static, singleton or shared value in the extension that assumes one kind of audio unit or one instance.
(c) Where a live session lives: the audio unit, the page, or both. List everything about SCENES (load, queue, punch, lane load, capture, REVERT, undo, "edited", the countdown) that works only while the instance's own page is open, or only once it has been opened. A host can load a session and never open that page.
(d) How the SCENES view reaches its model, and what it takes to show the same view for an instance whose page isn't open.
(e) The path of a scene load on NOW, a HITS change and a riff cell change, from touch to the render thread using it: every hop, timer, debounce and queue.
(f) What the host saves for an instance, and where a value can sit beside the session document without entering presets, saved sessions, scenes or undo.
(g) What the host passes as the audio unit's contextName, if anything.
(h) Whether SCENES is still behind a flag in release builds.
(i) What REVERT's pause in Compact reads when an instance's page is closed.

BUILD ORDER, committing at each green step
(1) The findings.
(2) §1, the second plug-in, and §2, the instance list, with a dev readout. STOP. Push it and give Paul §6's check. Go on only when he says it passed.
(3) §3, the selectors.
(4) §4, the scene grids.
(5) §5, the timings.
(6) §7, VoiceOver.
Run test 1 at every step.

SUMMARY
- A new plug-in, Fourfold Controller, in the host's MIDI list beside Fourfold. Same app, same extension.
- Two sides. Each has a selector and the chosen instance's scene grid.
- A touch on a grid does what the same touch does on that instance's own SCENES tab.
- The Controller holds no music. It saves only which two instances it was showing.

§1 THE SECOND PLUG-IN
1.1 A second entry in the existing extension's AudioComponents. Not a second extension: that would be another process, and the two could not see each other.
1.2 Type as Fourfold's (aumi), Fourfold's manufacturer, name "Fourfold Controller" in the built name's format. Propose a subtype. It can never change once released, so mark it provisional until Paul confirms it.
1.3 It has no engine: its render block sends nothing, allocates nothing and takes no lock. No parameters, no factory presets.
1.4 One MIDI input, which it ignores, and one MIDI output, "CONTROL", which stays silent. They are here so that adding them later doesn't disturb saved routings.
1.5 The standalone app is unchanged and doesn't offer the Controller.
1.6 Sources disagree on whether one extension may hold two audio units. If iOS, Xcode or the host refuses, stop and report. Don't work round it with a second extension, an app group, a network or MIDI. The fallback I'd put to Paul is Fourfold's own plug-in opening as a Controller by choice; it isn't in this ferry.

§2 FINDING THE INSTANCES
2.1 One list per process, of live Fourfold audio units, held weakly. Main thread only; the render thread never reads or writes it.
2.2 An instance joins when its audio unit is ready and leaves when it is released, whether or not its page has ever been opened. An instance the host makes only to look at, or has let go of, isn't listed: say how you tell.
2.3 Each instance has an ID, saved by the host with that instance, outside the session document ((f)). It is never in a preset, a saved session, a scene or an undo step. An old session has none: it gets one on load, and nothing else about it changes.
2.4 If an instance arrives with an ID already in the list (the host duplicated it), the newcomer takes a new one.
2.5 The list tells open Controllers at once when an instance joins, leaves or changes between MELODIC and DRUM. No polling.
2.6 Several Controllers may be open. Controllers are never in the list.
2.7 Dev readout, on the Controller and in Fourfold's dev section: PROCESS, the process id; INSTANCES, the count. Dev builds only.

§3 THE SELECTORS
3.1 Two, one at the top of each side, each as wide as its side and 44 tall, using the KIT tab's drop-down component.
3.2 An instance reads as its name, then MELODIC or DRUM. Its name is contextName if the host gives one, otherwise "FOURFOLD n", n being its place in the order they joined. Two that would read the same get a number after the name.
3.3 The menu lists every instance, the chosen one marked. Choosing the one on the other side swaps the sides.
3.4 A side that has never had a choice fills itself: the left with the first MELODIC instance, the right with the first DRUM one. If only one mode is present, the first two instances, left then right. Once filled, it counts as chosen, and a later mode change doesn't move it.
3.5 The host saves both chosen IDs with the Controller. On load, a side waits for its instance, which may arrive later, and connects when it does. It never takes another in its place.
3.6 A side with nothing connected reads "–". If its instance is removed it goes to "–", keeps the ID, and connects again if that instance returns.
3.7 Choosing an instance changes nothing in it, and is not an undo step there.

§4 THE SCENE GRIDS
4.1 Under each selector, the instance's SCENES content as built: the settings row, the lane chips and the sixteen slots, with every look (playing, part, edited, queued, punched, capture wash, countdown, lane ticks, thumbnails). Use the same view and the same model calls, given an instance. Don't copy the view, and don't keep a second copy of any scene or setting.
4.2 Every touch does what it does on that instance's own tab, with the same writers and undo steps: load, lane load, punch, capture on an empty slot, NOW | BAR, RESTART | CARRY and REVERT. An undo step belongs to the instance.
4.3 EDIT isn't shown; the lane chips take its width. Moving, deleting and capturing over stay on the instance.
4.4 It all works with the instance's page closed, and never opened since the session loaded. If (c) finds something that lives in the page, move it to the audio unit in its own commit, with Fourfold's behaviour unchanged, and report it. If that is large, stop and say how large before doing it.
4.5 With both windows open, a change in either shows in the other in the same frame.
4.6 The two sides are independent. Slots can be held on both at once, and each lift returns only its own side.
4.7 One punch per instance: while one is held, slot touches on that instance from any other window do nothing. A finger on the Controller counts as a finger down for REVERT's wait.
4.8 A punch ends, as a lift does, if the touch is cancelled, the Controller's window closes, that side chooses another instance, or the Controller or the instance is removed. A punch must never stick.
4.9 The lane chips are each window's own; lighting one on the Controller doesn't light it on the instance.
4.10 In random mode or lock mode the instance's side dims and takes no input, as its own tab does.
4.11 A side reading "–" draws sixteen empty slots at 32%, inert, with the two rows dimmed.
4.12 Layout: the sides are equal, 12 apart, 12 from the window's edges, and the slots share the height left. When side by side would put any slot or target under 44 pt, stack the sides, left above right. If that is still under 44 at a host size, report it. Text never shrinks.
4.13 The app's tokens, dark and light. Labels and values only: no title, no explanatory text.

§5 LATENCY
5.1 An edit from the Controller takes the same path as one from the instance's own page: no extra timer, debounce, copy or thread hop.
5.2 Measure, on a device, in dev builds: the time from the call to the first render that uses the change, for a scene load on NOW, a HITS change and a riff cell change. Make each 100 times through the instance's own page and 100 times through the Controller's route, on a throwaway session. HITS and riff have no control on the Controller yet, so send them from a dev action, TIME, in the readout. TIME puts every value back and leaves no undo step.
5.3 Report the median and the worst, at buffers of 256 and 1024, with: only the Controller open; the Controller and both instances open; and both sides playing dense sessions.
5.4 Target: through the Controller, no more than 2 ms slower at the median and 8 ms at the worst than the instance's own page. All the windows probably share one main thread, so if it misses, drawing is the first suspect: say what is busy.

§6 PAUL'S CHECK AFTER STEP (2), in AUM
Write this out for him with the build:
1. Fourfold Controller is in AUM's MIDI plug-in list, and Fourfold is still there and opens his saved sessions.
2. With two Fourfolds and a Controller loaded, PROCESS reads the same in all three and INSTANCES reads 2.
3. Adding a third makes it 3; removing it makes it 2.
4. After saving, force-quitting AUM and reopening the session, it still reads 2, without opening either Fourfold.
5. The Controller's CONTROL output shows in AUM's routing.
6. If he has a second host open with a Fourfold in it, that one isn't counted. If it is, report it: the list then needs keeping apart by host.
If you can run 1 to 4 in the simulator with a throwaway host first, do. AUM on the device decides.

§7 VOICEOVER
7.1 Selectors: "Left instance" and "Right instance", value the instance's name and mode, or "none".
7.2 The slots and rows as built, each side a group named by its instance.

§8 TESTS (macOS target; put the list, the naming, 3.3 to 3.6 and the frames in code the tests can reach)
1. NOTHING SAVED CHANGES: every golden is unmodified and identical at buffers of 64, 256 and 1024. Opening and saving an old session adds the ID and changes nothing else. A build without this ferry still opens a session saved with one.
2. The list: join, leave, a duplicated ID, 100 joins and leaves in random order, and nothing kept alive by the list.
3. Names: with and without contextName, two the same, and a mode change.
4. Choices: each case in 3.3 to 3.6, including a Controller loaded before, between and after its instances.
5. Scene actions: every action in 4.2, made through the Controller's route on an instance with no page, leaves the same document, undo stack and MIDI out as the same action on its own tab.
6. Two punches held at once on two instances, lifted in either order: each instance returns to exactly what it was playing.
7. Every ending in 4.8 leaves no punch held and no note stuck.
8. A punch held on the Controller across a revert line and a bar line behaves as one held on the instance.
9. Frames at every host size in the layout sweep, side by side and stacked: nothing clips, and every target is at least 44 pt or is flagged.
10. No locks or allocation on the render thread, in Fourfold or the Controller. Existing tests pass; list any you change, with why.

§9 ACCEPTANCE (check each against this text before calling it done)
- AUM lists two plug-ins, and Fourfold's saved sessions open as before.
- The Controller finds every Fourfold in the host, and after a reload finds the same two again.
- Each side shows its instance's scenes live, and a touch there is the same as a touch on the instance.
- It works with both Fourfold windows closed.
- Both hands can punch at once, and nothing sticks.
- Removing the Controller changes nothing in either instance.
- Labels and values only. Dark and light are both checked.
- The branch is pushed, not merged and not shipped.

§10 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- Punching on the Controller feels as tight as on the instance.
- Two hands, two sides, dense sessions: no dropped frames and no late notes.
- A host other than AUM lists and loads the Controller.

§11 REPORT BACK (in your reply)
1. After step (2): whether one extension holds both, and the process result.
2. The findings, with file:line, (c) first.
3. The timings from 5.3 as a table, and whether Euclid and riff edits would feel immediate.
4. The subtype you propose.
5. What moved from the page to the audio unit, and why.
6. Every frame that was flagged.
7. Anything here that contradicted the code, and the branch's last commit.

Out of scope: the riff, stack, velocity and kit grids; Euclid lanes; PLAY masters; firing both sides with one tap; MIDI in or out doing anything; pad controllers; more than two sides; the standalone app; EDIT on the Controller. When done, update the status log and pending tasks on the branch.
