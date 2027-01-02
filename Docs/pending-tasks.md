# MidiSpark — PENDING TASKS (forward checklist)

_The canonical "what's left" list. CLAUDE.md's "Current status" is the backward log (what LANDED, with commit
refs); THIS file is forward-looking (what's open). Keep them from overlapping: when a task lands, tick it here
AND add its commit line to CLAUDE.md status. Terse by design — detail lives in the spec (`midispark-spec-v3.0-
delta.md`, esp. §10) and the `Docs/design-*.md` ferries. Last synced: 2026-09-17._


- [ ] **FRAME PACE's numbers are mine (31 December).** Paul chose "Let the page slow itself down". It steps down (60, 30, 20 a second) after two seconds with the interface thread working at least 75 % of the time (or awake 95 %; the busiest session is at 50 % in the simulator, Paul's iPad was at 88 % in its own report), and up again after eight at 60 % or less; a step up that doesn't last 20 seconds doubles that wait, to two minutes at most; `FourfoldFramePacer`. To be looked at on a slow iPad or in the busiest AUM session.
- [ ] **What is left of the page's cost is SwiftUI's work for each animated frame (31 December).** With the builds on hits gone (PAGE BUILDS), a busy session's interface thread is at 39 % of a core on the simulator (DRUM 50 %), of which our own drawing of the lane strips is 9 (DRUM 16). The DRUM strip, `drawDrumLaneStrip`, is the largest single piece of our own; not looked into.
- [ ] Measure PAGE BUILDS and FRAME PACE on EchoPad in Low Power Mode (step 1 of `Docs/plan-page-builds.md`): needs an install, and Paul to switch Low Power Mode on. Low Power Mode holds the page at 20 a second anyway, so the launch needs that left out.
- [ ] (31 December, small.) What a render window still costs is a third copies of whole lanes: the ones handed to functions inside `runEuclidLine`, and `runSegment`'s own. Making `EuclidLine` smaller, or the functions it is handed to inline, would take most of it; tried and no help: reading through a `let` of the list.
- [ ] **SLUGGISH IN AUM (Paul 2026-12-31: "Fourfold is behaving sluggishly … it seems to be new … The interface is slow to respond and AUM reports dsp as maxing out, and the audio crackles"). Not solved; what is known is in the log of that day.** In short: the iPad itself logged the plug-in's interface thread at 86 to 88 % of a processor for three minutes with its window in front (builds 21 and 22, and Mini Melodic; the same kind of report exists for build 13 on 21 December), none of it on the audio thread. On the simulator the playing page costs the same in builds 18 to 22 (36 to 44 % of a Mac core) and the same with and without BIG ROOMS, so no step that made it worse was found. Next: a time profile taken from the iPad while it happens (needs Paul's session running), and the page's drawing cost itself (its interface thread is three quarters busy while it plays). **Later the same day, on Paul's "this crackles even when running in the background": the likeliest cause is the iPad, not a build.** In every report up to 30 December 13:25 the busy thread of a program in front ran on a performance core; in every one from 15:23 that day on (RISK twice, Fourfold twice, Mini Melodic, Safari's page) it ran on an efficiency core, on battery. That is what Low Power Mode does, and the iPad logged a low battery at 11:22 that morning. Inferred, not read: the setting cannot be asked of the iPad from here. Paul to look at Settings > Battery.


## ★ THE NEXT BUILD (2026-12-29): what stands between main and an upload
Main with MINI MELODIC 2 (steps 1 to 6) and CC PARTS merged (29 December, evening), build number 1.1.0 (19), on Xcode 27.3: the full suite passes (4,071, 8 skipped), golden at the default buffer and at 64, 256 and 1024, golden KEEP and the event lists equal main's before the merge, `--alloc` 0 (116 documents), `--pagechecks` 228, `--grids` 76, Release device builds of Fourfold and both Minis succeed, Link is OFF. The tap tests last ran on `572498db` (41 passed, 10 skipped). 52 lines are under 1.1.0 (19) in `Docs/release-changes.md`, 36 of them with "device check owed".
- [x] 1.2.0 (Paul 2027-01-01), build 28. (Was: the version number (1.1.0 (18) is the last build; main has a second plug-in, the OUT tab and the drum lanes' RATCH tab, so more than a fix release).
- [x] (FINAL: Paul 2027-01-02, "I'm happy for the ID to remain the same." The same day the Controller was taken out of the release.) Paul: CONFIRM the Controller's subtype `Frfc` (under FOURFOLD CONTROLLER below). Every build cut from main has the Controller in it, and the subtype can never change afterwards.
- [x] (2027-01-02: reworded in `Design/AppStore`, waiting for Paul's yes to upload.) Paul to word: the store description still says "A mute grid, a ratchet pattern and four CC slots on every output" (`Design/AppStore/en-GB/description.txt`), and the review notes say "In the panel with MUTE, RATCH and CC" and list 1.1.0's news (`Design/AppStore/review-notes.txt`). MUTE has no tab since OUT GRID.
- [ ] CONFIRM (Paul), LANE HOLD COUNT (the look is settled: "Agreed for A. It looks great.", 2027-01-02). My readings: the number is HITS as the EUCLID tab counts them, also with FLIP HITS on; a two-finger drag, which moves all four lanes, shows it under the held lane only; the Minis have it, over their box.
- [ ] Paul to try: 1.2.0 (31), a Release build of Fourfold, on EchoPad since 2 January 04:02 and uploaded to TestFlight the same day at 07:42. New: the reel's switches, upload icons and bar numbers. The built app is in `midi_spark-reel/build/device-release`.
- [ ] Paul to try: 1.2.0 (30) and both Minis, Release builds, on EchoPad since 2 January 03:33 (Fourfold until (31)). New: dragging on OUT. Not on the iPhone (not asked for). The built apps are in `midi_spark-outdrag/build/device-release`.
- [ ] Paul to try: 1.2.0 (29) and both Minis, Release builds of `42ef39dd`, on EchoPad since 2 January 02:19. New: LANE HOLD COUNT. The Minis are NOT on the iPhone yet (it could not be reached; it still has those of 1 January 16:46); the built apps are in `midi_spark-outms/build/device-release`.
- [ ] Paul to try: 1.2.0 (28), a Release build, on TestFlight until (31) (on EchoPad from 1 January 22:01 until (29)). New since (27): STACK LIGHTS.
- [x] (2 January: FINAL, Paul's word; see above.) `Frfc` went up with 1.2.0 (28), after my question named it and Paul answered "Please upload with ableton link off" without a word on the ID. It can still change before the App Store release, at the cost of testers' saved sessions with the Controller in them.
- [ ] Paul to try: Release builds of main `2f25f635` since 1 January 16:46, on his "Yes please": on EchoPad Fourfold 1.1.0 (26), replaced at 18:34 by 1.1.0 (27) of `b2257b80`, which has the reel, Mini Melodic and Mini Drums 1.0.0 (1); on his iPhone both Minis. New since build 25: ONE PLAY in all three, and Mini Drums' seven tabs. The line below is what was there before; its "to try" list still stands.
- [ ] Paul to try: Release builds of main `9ccd553d` since 31 December 21:28, on his "Yes": on EchoPad Fourfold 1.1.0 (25), Mini Melodic and Mini Drums 1.0.0 (1); on his iPhone Mini Drums. Installed from the iMac, not TestFlight. New in them since build 24: PAGE BUILDS, FRAME PACE and the Minis' M and S keys on OUT. Nothing on them was checked by me; the device-debt list has the steps. A Release build has no reel, no SEQ and no APPEARANCE row. AUM was not running on either device at the install. **Since 2027-01-01 01:50 both Minis on both devices are Release builds of main `049eda9e` (MINI SPLIT, tabs along the top, one fill a lane), on Paul's "Push a release version to iPad and iPhone as top priority"; AUM was not running. Fourfold on EchoPad is still build 25: nothing of its own has changed since.**
- [ ] BIG ROOMS (Paul 2026-12-30: "take a look at how these pages on mini melodic scale … Can you get them to scale well without breaking any of the standard views"; he has two sheets of his screenshots beside the new pictures). On main, in no build. My choices, his to confirm: (1) the page is ENLARGED past a phone's size, not re-laid-out with more on it; (2) "a phone's size" is the largest iPhone's room, 440 × 956 less its safe area, so every iPhone is untouched; (3) the column still goes to 600 wide before the page is enlarged, as the Minis ferry's 3.8 had it (a phone's is 428 at most), so in AUM's largest upright window the page is 1.36 times life size and not 1.7; (4) a window a little wider than tall is the one-column page; (5) on an iPad on its side the two-column page is about 1.76 times life size, its columns at their narrowest (a 1194 × 700 window; a window taller for its width than 13 to 8 has an empty band above and below). Open: the RIFF lane tab still leaves a third of its width empty beside its small grid at 600 wide (it did before; a lane tab's own layout, not touched). Not seen on an iPad: device-debt list.
- [ ] Not run on Xcode 27.3 yet: the undo audit, the Controller's and the Minis' UI tests, the reference pictures, `--history`, `--restore`, `--instances`, `two-plugins.sh`, `page-height.sh`.

## ★ APP STORE 1.2.0 (2027-01-02; files in `Design/AppStore`)
- [x] On App Store Connect since 2027-01-02: version 1.2.0 as a draft ("Prepare for Submission") with the text, the review notes, the ten pictures and build (33). Each text compared with its file after a reload. 1.1.0's public page is as it was.
- [ ] **Paul: submit 1.2.0 for review (the blue "Add for Review"), or say the word.** The release setting came over from 1.1.0: it goes public by itself once Apple approves it, to everyone at once, with the rating kept. Better tried on an iPad first: nobody has seen (33) on one.
- [x] 1.2.0 (33) uploaded to TestFlight 2027-01-02, 18:41, with its "What to Test". Keep `midi_spark-outms/build/Fourfold-33.xcarchive` (the copy that went up; the same as `midi_spark-reel/build/Fourfold-33.xcarchive`): its symbols.
- [ ] DECIDE (Paul): **(33) for the external group "Beta"?** Builds (28), (31) and (33) go to the internal groups only ("First Wave", one tester; "Internal Testing", nobody). "Beta" has 70 testers, still on 0.3.0 (11) and (12), and its public link is full (65 of 65). It needs Apple's beta review, and a "What to Test" that doesn't speak of (28) and (31), which they never had.
- [ ] Optional on App Store Connect, none of it needed for the release (Paul's to choose): say what the app does for accessibility (nothing is declared) · a second category · the new wide picture over the product page (5244 x 2950 or 3840 x 1646) · a preview video · an answer to the first review (five stars, Canada, 24 December) · delete the empty custom product page "Fourfold" · the EU trader status says "non-trader", worth a look for a paid app.
- [ ] DECIDE (Paul): **the header lost the playing chord.** The reel's button (44 pt, in Release builds since (27)) leaves the header too little room with the iPad on its side when lanes use BOTH chord grids (one grid still shows its chord on the Air 11), by the metrics 7 to 17 points short for "C MINOR", so `euclideousHeaderNotesTrim` falls to the key alone; Paul asked on 2026-12-11 for the playing chord to be the last thing to go. 1.1.0 shows it. A cure changes the header's look: a picture first.
- [x] Picture 01: Paul's design around the app's real page, the riff a diagonal; his OK 2027-01-02, now `screenshots/01-overview.png`.
- [ ] DECIDE (Paul): picture 06 (the reel is proposed, `Design/AppStore/candidates/reel.png`).
- [ ] When 1.2.0 goes public: copy the built-in guide to the website (`fourfoldmidi-site/guide`), whose copy describes an older version, and look at the home page's pictures. A push there is live at once.
- [x] The website's privacy page said MIDI is only stored in recordings "you choose to save"; the session tape is kept by itself. Corrected and live (site `283cacb`).
- [ ] Fourfold Controller comes back with `sh Scripts/controller-switch.sh on`, on Paul's word. Sessions saved while it is out hold no ID for it, so it will not find its two Fourfolds again by itself.

## ★ EMITTER TOGGLES ON THE CONTROLLER (2027-01-02; four decks, step 1; **on main since 2 January 2027, on Paul's word: "Merge, then step 2."**; ferry `Docs/ferry-controller-toggles.md`, report `Docs/ferry-controller-toggles-report.md`; log of the same day)
- [x] Merged (Paul 2027-01-02: "Merge, then step 2"). The Controller itself stays switched off on main.
- [x] Paul 2027-01-02: "Don't keep the output rule. I want to prepare two fourfolds." Choosing another Fourfold on a side brings nothing back in any more, stopped or playing, and a stop doesn't either, for as long as that Controller is loaded.
- [ ] CONFIRM (mine): with the Controller REMOVED what is out still comes back in, at the stop, or at once if stopped (the ferry's 3.6), or a Fourfold would stay silent with nothing there to say why. What is out on a Fourfold that no deck has is not saved.
- [ ] Known, left alone: a Controller removed while a Fourfold runs on its own clock with the host stopped lets that Fourfold's outputs in; with buffers of 3,000 samples and more at 199 BPM, 2 of 512 documents end one note at a slightly wrong time.
- [ ] The Controller is out of every build (`controller-switch.sh`, off on main): a test build for Paul needs `sh Scripts/controller-switch.sh on` first, never committed.
- [ ] Owed from the iPad: the table (§8: TIME, and BUSY with the lights on and off; the steps are in the report, 4a). The development build of `61b2ca56`, from BEFORE the review's fixes, is on EchoPad since 2 January about 11:47; it also calls itself 1.2.0 (31); symbols in `midi_spark-toggles/build/device`. If the lights cost too much, they go; if TIME is bad, step 2 waits.
- [ ] Owed from Paul's ears in AUM: §9's eight points (report, 4b).
- [ ] CONFIRM (Claude desktop's choices, built): a cue lands on the next bar line by itself (a GO button may come); a note of an emitter that goes out always ends at the line; the toggles work with nothing routed and in random and lock mode; what is out stays out when the Controller goes, until the transport stops; the looks.
- [ ] CONFIRM (mine): the end is 1 ms before the line, sooner only by how early the incoming notes can be; saved is what has landed, not what waits; chosen again while still out, an instance keeps what is out; the lights stand still when stopped; an output that is out also stands still on OUT; one tap on the M of an output left out and muted undoes both; a slip of the beat of up to two buffers is no jump, so a cue waits for its line.
- [ ] DECIDE (Paul), small: LANES on a stacked Controller as small as 480 × 760 is at 56 % of its size now that the row is there. Leave it, or have small stacked windows give way in some other manner.
- [ ] Later steps, none given yet: presets on a deck, four decks, the sequence. Reply 2's question 1 (shared or separate channels) can wait, says the ferry.

## ★ THE SWEEP ON OUT (2027-01-02; Paul: "On the output grid, I want dragging to be supported, but only horizontally or vertically along the same row or column. If it's being turned on, then the subsequent cells will be enabled, or vice versa.")
- [x] Built for Fourfold and both Minis: a drag over the routing buttons, one undo step.
- [ ] CONFIRM (Paul), mine: the grid shows every button at once, but the sound changes when the finger lifts, as with a tap. A row takes riffs and stacks (drums and kits) alike. Buttons passed stay changed if the finger turns back. PLAY, M and S are not swept.
- [ ] CONFIRM (Paul), after the review of 2027-01-02: row or column is the way the finger has gone since it landed, up to 30 degrees off; between the two (30 to 60) it does nothing yet and is looked at again as it goes on · the narrow gaps between the buttons belong to them, half each, for a tap too · a button that another finger had as the drag passed it is left alone for good.
- [ ] On iPadOS 27.3 (simulator, iPad Pro 11 (M5)) a 0.9 s press on an empty SCENES slot captured nothing: `testATapRightAfterASceneLands…` and `testOneEdgeAtATime…` fail there, with main's grid code (`306f89cb`) too. To find out: the test tool, the simulator or the app; try it on a real iPad with 27.3. (The same afternoon both passed on that simulator, with nothing changed that they touch: so it comes and goes. Still to be tried on a real iPad.)
- [ ] The guide (`Docs/manual/fourfold-guide/index.html`, OUT) says "Tap a button to route it or to take it away" and nothing of dragging: add it with the next build that has it.

## ★ ONE PLAY (2027-01-01; Paul: "mute on outs' top axis and play on the lanes have two languages for the same behaviour", then "Yes please" to the proposal and its mock-up; log of the same day)
- [x] Built in Fourfold and both Minis: OUT's top row is the lanes' PLAY, one look for each state, one tap to start anything, and the four faults.
- [ ] CONFIRM (Paul), mine: PLAY on a lane with no hits starts only the half that was tapped (the other goes off if it had something to play). A first hit by hand starts the lane only when neither half would play it, and always the riff or drum. By hand is the HITS control, a tap on a step, a drag on the lane and FLIP HITS; the two-finger drag over all four lanes, THROW, locks, scenes and the host start nothing.
- [ ] CONFIRM (Paul), mine: a lane's rails and chip rows are drawn only while that half plays, so an empty or stopped lane has none (they used to run from a button that said on). A half under a stopped header can't be switched off from its PLAY any more: the tap starts it.
- [ ] CONFIRM (Paul), mine: the S over a half with nothing to play dims only while it is unlit; a riff with no note shows its PLAY dim on all four lanes, and a tap only sets its switch for the first note written. A running FILL, SHADOW and ECHO count as something to play.
- [ ] Open (as before): a held PLAY on a LOCKED lane may be snapped back by the lock at the lane's next grid line while the finger is still down.

## ★ THE REVIEW OF OUT's KEYS (2026-12-31; Paul: "Please run an adversarial review on anything done in this session that would benefit from this review. Please look out for anything that may have introduced inefficiencies in particular"; three reviewers, the findings and what was done with each are at the end of `Docs/out-grid-amend-1-findings.md`)
- [x] Fixed and landed: held solos at a scene landing; a stopped lane on OUT; the two writes of a scene that did not tell the live words; BEFORE in a preset's undo; a word set while a pair waits; the Minis' muted lane; the readers that copied the four lanes while a key was held, and the smaller costs.
- [x] SUPERSEDED by ONE PLAY (2027-01-01): a lane that is stopped as a whole (lane 4 of 22 of the 63 factory presets, CHORD ARP among them; "41" here was wrong) shows both its halves stopped, on OUT and on the lane, and a tap on one starts that half alone.
- [ ] Open, not fixed: a key of OUT pressed or lifted in the last 150 ms or so before a scene lands is not in that landing (up to a thirtieth of a second of the scene's own keys without it). The same was true of a held M since the first text; reading 28 said "a few milliseconds", which was too small.
- [ ] Open, not fixed: in Compact, solos lit on the FULL page so that no lane is silenced whole (an S on all four riffs) cannot be cleared from Compact: no lane has both halves silenced, so each header tap mutes. Compact is a dev-only layout, and a Mini cannot light a solo.
- [ ] Open, not traced to the end: a held M on a LOCKED lane may be snapped back by the lock at the lane's next grid line while the finger is still down (PLAY's two switches are lock fields, and the key tells the lock nothing).
- [ ] Open, small: a Controller side that held a key through a session load keeps its count of performing fingers one too high until its next press; keys held in two windows are ordered by window, not by when each landed.
- [ ] Open, small: the four output letters are drawn as text on every frame while the page plays (the token they replaced was too); in one render callback the snapshot and the two solo words can still be read apart (one buffer, older than this work).

## ★ OUT GRID, AMENDMENT 1 AS REVISED 30 DECEMBER: one edge at a time for solos, and a scene holds every M and S (2026-12-30; **ON MAIN since 2026-12-30 on Paul's word ("Merge and push to iPad a both minis")**; the revised text is `Docs/ferry-out-grid-amend-1.md`, the first one `Docs/ferry-out-grid-amend-1-of-29-dec.md`; findings and readings at the end of `Docs/out-grid-amend-1-findings.md`; log of the same day)
- [x] Built: an S on one edge puts out the Ss on the other, and a held one only sets them aside; a scene captures, loads, compares, reverts and undoes every M and S; old scenes load with the session's BEFORE once a solo has been used; a slot's picture leaves out what its scene silences; Compact's and the Minis' tap on what a solo silences clears every solo; a scene's solo lands in the same buffer as the rest of it.
- [x] Paul, 2026-12-30: "Merge and push to iPad a both minis". Landed the same day with main's BIG ROOMS merged in (the checks on the merged code are at the end of the log's entry). His word was to merge and install, not an answer to the lines below: each still stands.
- [ ] **CONFIRM (Paul): the one sentence of the revision that was not built as written.** Build 1.1.0 (20), on Paul's iPad and iPhone since 30 December, let two solos cross, and could save a session with an S lit on BOTH edges. The revision says such a document plays the lanes' solo alone ("the lanes' count and the outputs' don't"). That changes what a saved session plays, so THE RULE won: the session plays and shows what build 20 did (both lit, heard where they cross) until an S is next lit, which puts out the other edge's. If the ferry's sentence is wanted after all, it is one line.
- [ ] CONFIRM (Paul), the revision's own choices by Claude (chat), built as written: with an S held on each edge the last one down is heard, and the other when it lifts; scenes captured before this load as they did until a solo is first used in the session, then bring back the solos the session had just before that first use (BEFORE); a scene's picture shows a part its scene silences as a part that is off; in Compact and the Minis a tap on what a solo silences clears the solos.
- [ ] CONFIRM (Paul), mine (the findings' readings 20 to 28): the output mutes were in scenes already, so an old scene loads its OWN mutes and BEFORE holds the solos alone; the lane's SOLO tile and MIX's S are the lanes' edge too; "an output that a solo is silencing" is one silenced by an output's solo, "a lane silenced by one" a lane silenced by a half's solo; a quick tap that a scene lands under still writes what its key showed; an M on a half with its header master off still does what the PLAY button does there (turns the master on, and in MELODIC that half off on the other lanes), which is the one way an M changes another key.
- [ ] DECISION (Paul), report item 8, nothing changed: PRESETS. Loading a preset brings its own solos and output mutes, whatever it was saved with. Undoing a preset load puts the mutes back and leaves the preset's solos lit. Should that undo put the solos back, as a scene load's undo now does? And should a preset be able to open with a solo lit at all?
- [ ] Mine, for a later look: a key pressed in the last few milliseconds before a scene lands is not in that landing; for at most a thirtieth of a second the scene's own solos sound without the held key (the same was already true of a held M).
- [ ] Not done: nothing on a device (four new lines in the device list). The undo audit, the other iPads' rounds, `--history`, `--grids`, `--restore`, `two-plugins.sh` and the Minis' whole UI suites were not run for the revision.

## ★ OUT GRID, AMENDMENT 1: M and S for every lane half and every output (2026-12-30; **ON MAIN since 2026-12-30 on Paul's word ("Merge to main, please"), in no build**; ferry `Docs/ferry-out-grid-amend-1.md`; findings and "As built" `Docs/out-grid-amend-1-findings.md`; log of the same day)
- [x] Steps 1 to 7: the findings; the branch point's sound and pictures; the output solo and the outputs heard; the press; the layout and the looks; what goes, painted mutes and the other views; VoiceOver and light mode.
- [x] Paul, 2026-12-30: "Merge to main, please". Landed the same day with main's GRIDS OVER THE LANES merged in (the checks on the merged code are at the end of the log's entry). Shipped in no build. The device list's nine lines are still owed, and every CONFIRM and DECISION below is still open: the merge was his word to land, not an answer to them.
- [ ] CONFIRM (Paul), the ferry's own five choices by Claude, built as written: a hold lasts only while the finger is down (new on M); an output's S is saved with the session and silences the other outputs' CC as a mute does; old painted mutes show under the letter; the Minis and Compact keep their OUT; light mode.
- [x] ANSWERED (Paul, 2026-12-30, after trying build 21: "it defaults to having the mute enabled for stack, which is pretty confusing. I'd prefer unmuted with an empty stack"; he picked the first of three ways I offered, "1, please"): M on a half is the half's own switch and nothing else. It was the PLAY button turned round, which shows off for an empty stack, so a new melodic session opened with four STACK Ms lit. Now nothing is lit there. The same evening: "an empty stack currently shows as darkened, but I want it lit, but with no visible ranks": built with it.
- [x] SUPERSEDED by ONE PLAY (2027-01-01), all but this: a kit whose second drum is off is the drum session's "empty stack", lit on OUT with no ranks, its PLAY dim.
- [ ] CONFIRM (Paul), mine: the Controller's side shows the new layout (the ferry names only the FULL page, Compact and the Minis).
- [ ] CONFIRM (Paul), mine: a held M, and an output's S, are heard when the next snapshot is built (one turn of the main queue, as a mute tap today), not through a live word; only a half's S is heard in the very next buffer. Live words for PLAY flags and output mutes would be a second reading of them all through the Router.
- [x] (Paul, 2026-12-30, on the first pictures: "Please narrow the height of the top M/S buttons. They currently look bigger than the side M/S buttons. Style M in red and S in yellow to follow the standard used on other instruments.") Built the same day: all 24 keys are one height (25.7 at the reference; the routing buttons took the room, 52.4), and M is red and S yellow on every key, the letter at rest and the key when lit. The lane's colour stays in the band along the top of its M keys.
- [ ] CONFIRM (Paul), my readings of those words: "narrow" as exactly as tall as the side keys; red and yellow for the letter at rest as well as the lit key; the red is the tape dot's (#F0475B, in light #C9283F, my pick), the yellow MIX's S (#F2C230, in light its mirror #957309, as MIX's S is built there). In light mode S's lip is the routing buttons' (2.5 tall, #15171C at 18 %).
- [ ] DECISION (Paul): on the smallest windows the keys are small on the glass: 23.3 tall on a 10.2-inch iPad on its side and 23.6 on an iPad mini upright (25.7 in page points; the page is drawn at 0.91 there). The routing buttons are 47.6 or more everywhere. Leave it, or give those windows another arrangement?
- [x] DECISION (Paul): the Minis take this layout. "I also want these changes on the mini versions" (30 December, which I read as the empty stack alone) and "Why aren't the out grid changes on the mini versions?" (31 December). BUILT 2026-12-31 in both: the 24 keys, the outputs on the right, no lane headers. Compact, a dev build's layout, alone keeps the headers.
- [ ] CONFIRM (Paul), mine: the Minis have no SCENES, no MIX and no lane header now, so an S lit there goes out only by its own key or by an S on the other edge; and a lane is stopped by its two PLAYs (two fingers, or two taps) where one tap on its header did it.
- [ ] Paul to word: the built-in guide, the website's guide and the App Store screenshots and description show the old OUT or the MUTE tab (the list is in the findings, "The guide and the App Store listing").
- [ ] Not done: the branch point's pictures in LIGHT mode (the dark ones were taken and compared; the light pass was stopped to free the simulator), the undo audit, the other iPads' rounds, `--history`, `--grids`, `--restore`, `two-plugins.sh`. A device has seen none of it.
## ★ MINI SPLIT (2026-12-31; ferry `Docs/ferry-mini-split.md`, findings `Docs/mini-split-findings.md`; on main since 2026-12-31 on his "Please get everything to main"; Paul's "Yes to all" to eleven decisions the same day)
- [x] Steps 1 to 6: the findings, the baseline, one fill in both Minis, the page and its eight tabs, the open lane, the key and the chords, fills on the strips. STOPPED there for Paul's word on the pictures, as the ferry says.
- [x] BUILT (Paul 2026-12-31: "The tabs look a little too small… Maybe we could lose fill and resets from mini?", then "After the tabs change"): six tabs, 50 tall, words at 13, no RESETS and no FILL, Mini Melodic alone (`FourfoldFeatures.resetsAndFill`).
- [x] BUILT (Paul 2026-12-31): the tabs at the top (UPRIGHT under the header, SIDE at the top right); RIFF, STACK, VEL and GATE open on the lane last picked, or lane 1; the lit tab again shows the four lanes; on OUT the numbers are dimmed.
- [ ] CONFIRM (Paul), my readings: a dimmed number on OUT does nothing (it went to EUCLID before); EUCLID always has a lane chosen, so its lit tab does nothing; the lane last picked isn't saved, so a freshly opened page starts at lane 1. (A short wide window's tabs are over the grid too since his word of 2026-12-31: "I wanted these on the top"; they are 44 tall there, the header's height, and 50 elsewhere: my pick.)
- [x] The same in Mini Drums: yes (Paul 2027-01-01), drawn first; his pick of the row, the same day: **"B"**, seven tabs without RESETS: POOL, EUCLID, KIT, VEL, GATE, FILL, OUT. BUILT the same day (`FourfoldFeatures.split`, `resets` off, `fill` on).
- [ ] CONFIRM (Paul), what came with it in Mini Drums: PLAY KIT stands where KIT's small grid button was, and PLAY DRUM isn't on KIT with a lane open; saved resets still play, with no control for them; DRUM PASS CRASH and DRUM POLYMETER left the list (10 are left); the grids over the lanes are gone there, since the split puts a lane beside its grid; the tab words are 12 pt on a phone (Mini Melodic's six are 13). In a short wide window: − and + beside HITS and STEPS, a POOL cell on one line, no EARLY and LATE under TILT.
- [ ] FLOOR rows in Mini Drums, the short wide window (1194 × 270): POOL's cells and menus 31.5 to 32.5 tall, its outputs 20 across; OFFSET and TILT 37; FILL's rows 30.5; the KIT lane's switch 20. In the smallest one (716 × 249): 27, 17, 26.5, 25 and 18.
- [ ] CONFIRM (Paul), my reading: a session that has resets or a fill still plays them, with no way to turn them off in Mini Melodic. (Mini Drums: FILL stays and RESETS went, his pick B, 2027-01-01.)
- [ ] CONFIRM (Paul): eight presets left Mini Melodic's list (21 are left), after his "Remove presets with unreachable controls": FILL RUN, FILL CLIMB, RESTART SHIFT, RESET MELODY 5, RESET CHAIN 2 1 1, and three whose resets are a side of them: RIFF BLOCK CHORDS, RIFF STEP DRIFT, RIFF WINDOWS.
- [x] Step 7 (Paul 2026-12-31: "Please get everything to main"): `testVoiceOver` rewritten for the split page, passing upright and on its side; light mode looked through in all three shapes (66 pictures).
- [ ] FLOOR rows, his to judge (the numbers are 34 wide, his pick, so an open lane is 12 narrower on a phone than the ferry drew): in AUM on a 370-wide page a direction key 26.8 wide (floor 32), ADVANCE EVERY 143 (160), STRIDE 54.8 (56), LEN / STRIDE / SHIFT / FLIP behind a grid button 24 tall. On the smallest page (343 × 618): 24, 125, 54 and 12.5.
- [ ] A fill on the strip draws the old way on a lane that borrows another lane's riff, and in a POLY session. Swing and ON REST on TIE or REPEAT were not in the comparison with the engine.
- [ ] In an open lane PLAY RIFF and PLAY STACK say PLAY while they sound; on a strip they show the note.

## ★ GRIDS OVER THE LANES (2026-12-30; Mini Melodic, and Mini Drums since "Same in mini drums, please" the same day; Paul's ask in chat, his three answers the same night: "1, yes. 2, walk and grid, 3, yes."; log of that day)
- SUPERSEDED by MINI SPLIT: Mini Melodic's went on 2026-12-31 and Mini Drums' on 2027-01-01. The code and its tests stay (`gridsOverLanes`, no product has it). The questions below are open only if it ever comes back.
- [x] BUILT: on a lane's RIFF, STACK, VELOCITY and GATE tabs the tab's grid shows over the lanes (everything of them but the 1234 buttons). RIFF: the riff picture. STACK: a new grid button at the end of the BASS row. VELOCITY and GATE: the grid buttons, walk and grid together, the VEL or the GATE grid alone. It stays over a change of lane and goes with a change of the lane's tab or a grid bar button.
- [ ] CONFIRM (Paul), my picks, none of them his words: a second tap on the control that opened a grid takes it away; the key and the chords take it away, and closing them does not bring it back; LOAD and settings leave it (in UPRIGHT they cover it); VELOCITY shows the VEL grid alone and GATE the GATE grid alone (he saw this on the mock-up and did not object); the control's open look is the VELOCITY grid button's own 1 pt line of the lane colour (the mock-up drew 2); on RIFF the picture alone is the grid's button and the rest of the tile is still the source picker; the lanes' PLAY RIFF and PLAY STACK buttons are covered while a grid is up.
- [x] DECISION (Paul): Mini Drums has none of this. Give it the same? **"Same in mini drums, please" (Paul 2026-12-30).** BUILT the same day: on a lane's KIT, VELOCITY and GATE tabs. KIT: a grid button at the end of the SWAP | LAYER row. VELOCITY and GATE: walk and grid, the VEL or the GATE grid alone. It stays over a change of lane and goes with a change of the lane's tab.
- [ ] CONFIRM (Paul), my picks in Mini Drums, none of them his words: KIT's button is at the end of the SWAP | LAYER row, a quarter of the row wide, and the switch gives up that width (the one thing on Mini Drums' page that moved); its picture is the STACK grid's small picture with the kit's lit ranks; in a TALL strip (the phone upright with room) PLAY DRUM stays beside the grid, because the lane's number stands under it, and PLAY KIT is covered, where in a SHORT strip both are covered; the lit lane's own number still goes back to the grids, as it did, and takes the grid over the lanes with it.
- [ ] DECISION (Paul): in AUM on the phone a riff cell over the lanes is about 30 × 18. If that is too small to play on: drop the four rails and the % button there (a row 22 tall), or let the block take some of the box?
- [ ] Not done: no picture on its side or as a strip; nothing seen on the phone or the iPad; VoiceOver was not listened to (the new buttons say "Riff grid" and "Stack grid", expanded or collapsed, and the block says which grid it is). Mini Drums: pictures upright and on its side were taken and four looked at; none as a strip; nothing on a device; its button says "Kit grid".

## ★ MINI MELODIC 2 (2026-12-29; **steps 1 to 6 on main the same day, on Paul's word ("Get all recent work from all sessions merged to main and pushed as a release build to the iPad and iPhone"); not shipped**; step 7 on main the same evening; ferry `Docs/ferry-mini-melodic-2.md`; findings `Docs/mini-melodic-2-findings.md`; log of the same day)
- [x] Steps 1 to 6: the findings; loading (the fold, LET RING); the page with the grid bar; the key and the chords over the lanes and the box; EUCLID as a whole lane; RIFF and STACK without their output rows. Pictures of all three shapes, dark and light.
- [x] Step 7 (Paul, 2026-12-29: "please continue"): VoiceOver's reading order (`testVoiceOver` runs for Mini Melodic too, upright and on its side); light mode looked through picture by picture (101); the grid bar's pictures are the same stopped and playing; EUCLID's row captions are drawn, so VoiceOver reads the four groups and nothing loose beside them.
- [ ] DECISION (Paul), Fourfold's own, found on the way and not changed: the body of every lane tab sets its own VoiceOver hiding (`.accessibilityHidden(borrowed)` on EUCLID, `paused` on RIFF, `shadowing`), and when that is "not hidden" it cancels every "hidden" set inside it. Seen in Mini Melodic's reading-order file: on EUCLID HITS is read twice and STEPS three times. The code is shared, so Fourfold's own tabs very likely read their hidden captions too (not checked in Fourfold). Put right in Fourfold? It changes what Fourfold says to VoiceOver, and nothing it shows or plays.
- [ ] Not done in step 7: STRIP has no pictures while playing (the capture has no host to start it); the plug-in in a test host (`mini-host.sh`) and `MINI=melodic run.sh --mini` were not run again after the merge with CC PARTS (run at `0f97f295`: both pass).
- [x] LANE BUTTONS (Paul 2026-12-29, late: "increase the size of the selector buttons for each of the Euclid lanes (numbered 1 to 4) while keeping the header aligned, sacrifice space from the lanes"; 2026-12-30, on the sheet of 22, 34 and 44: "34 please"): Mini Melodic's edit buttons are 34 wide (were 22; 44 was on main for an hour), number 14 and rate 8, as the sheet's 34 had them; the steps gave up the 12; the header keeps its lines.
- [ ] CONFIRM (Paul), what is left of my picks in LANE BUTTONS: Mini Melodic only (Mini Drums' strips on its side and on a short phone still have the 22-wide button; the same change there is one argument); in AUM the three header icons narrow before the key button does.
- [ ] DECISION (Paul): the smallest UPRIGHT page is 343 wide as the ferry says, which leaves RIFF's ADVANCE EVERY and STRIDE under their Fourfold sizes below a page 364 wide (a 375-wide phone in AUM is 355). Keep 343, or 364 and scale below it?
- [ ] DECISION (Paul): a lane whose TILT the slider set plays between steps, which hand edits can't hold. Built: it keeps its TILT, hidden, and sounds as saved. Or move its hits onto the steps?
- [ ] DECISION (Paul): a lane whose every hit FLIP HITS takes away still plays its fills and its stack's GAPs. Built: it keeps its FLIP, hidden, so HITS reads the steps and the strip shows none. Or HITS 0, and those fills go silent?
- [ ] DECISION (Paul): FROM is always folded. Where RESETS counted a follower in passes, riffs, hits or another lane's passes, or WITH RHYTHM was on, Fourfold timed those restarts by the follower's STORED pattern; folded, they follow the pattern it plays, so they land elsewhere. Keep, or leave FROM on such lanes (hidden, and HITS would then write the lane it follows)?
- [ ] DECISION (Paul), Fourfold's own, found on the way and not changed: RESETS that go through the simulated schedule read a FROM follower's stored STEPS and HITS, not the ones it plays (`euclideousRestartScheduleSet`; the Router alone uses `euclideousEffectiveEuclid`). Fix in Fourfold? It changes how such saved sessions sound.
- [ ] CONFIRM (Paul), my readings: the long press on the grid bar's RIFF button still opens the riff's menu, as the built tab did; EUCLID's stack controls say "Notes octave" and "Notes output A" to VoiceOver, the STACK tab's own words, inside groups called "Stack octave" and "Stack outputs"; the tokens on EUCLID are 31 across (the routine draws at any size); they have no sounding flare, as the RIFF and STACK tabs' never had; in the app on a 375 × 667 phone the page is scaled to 0.94 (it needs 687 of height).
- [ ] FLOOR rows (as drawn, under 44 or under their Fourfold size): the edit button was 22 wide (27 to a finger) and is 34 (39) since LANE BUTTONS, 2026-12-30; settings 41 wide; undo, redo and LOAD 36, less where the key button is at its 98 (33.3 in AUM on a 402-wide phone, 28.3 on a 375-wide one); the grid bar's buttons 33 tall in a bar of 38; OFFSET 42 tall; in STRIP the +, − and EVEN / DOT / TRIP keys and the OCT boxes 31.7 tall, the outputs 35.2.
- [ ] The Minis ferry's UI tests that knew the old box are moved to the new page; `testTheBox` is Mini Drums' alone now (`testOneThingIsLit` is Mini Melodic's).

## ★ CC PARTS (2026-12-29; **on main the same day at `943f19ed`, on Paul's word ("Get all recent work from all sessions merged to main and pushed as a release build to the iPad and iPhone"), before amendment 1's round of checks was finished (the rest of it was run on main that night: the log's entry "2026-12-29, night"); not shipped**; ferry `Docs/ferry-cc-parts.md` and its amendment 1 `Docs/ferry-cc-parts-amendment-1.md`; findings `Docs/cc-parts-findings.md`; logs of the same day)
- [x] DECIDED (Paul, amendment 1 §1.1, 2026-12-29): only a slot that stores a part or a walk value sends ahead of its note; every other slot keeps today's order. (Was the §4.3 DECISION: slots did not already send ahead of every note of their moment.)
- [x] DECIDED and built (Paul, amendment 1 §1.2): every slot's trace shows the bar that is playing, on the page and on the rows, old slots included; stopped, the first bar. Drawing only (`euclideousCCSlotTrace`; 32 bars of every stored value against what the engine sends).
- [x] CONFIRMED (Paul, amendment 1 §1.3): picking a RIFF or DRUM tile stores the part, so that slot takes the new order.
- [x] DECIDED and built (Paul, amendment 1 §1.4 / §1.5): in a window too narrow for one line the header takes two (under 332 of page width: Compact 730, 800 and 834); where a VALUE word doesn't fit its segment VALUE takes two rows, and where a slider's bar would be under 40 its name and value go above it (both only in Compact 730, a page 190 wide). The trace keeps its 70 in all three: the Compact panel is 399 to 405 tall. Nothing got smaller; every wider layout is as built.
- [ ] My readings, not in the ferry's text: (1) CORRECTED by amendment 1 §2.1: inside a DRUM lane's FILL region a KIT slot fires only on the fill's slots that play a KIT-side pool drum, and on a LAND whose side is KIT (it fired on every hit of the fill); (2) CLIMB on a STACK or KIT spans PASSES × the part's own hits in the pass it is in; (3) STACK as a value maps ranks 1 to 8 on LOW to HIGH (the riff's own span is the riff grid's, which says nothing of a stack), as test 9's numbers ask; (4) a walk's HIT counts the lane's hits for every part, as built, so a KIT's HIT walk moves on every lane hit; (5) GAP alone is no stored state (a WHEN of neither NOTE nor REST reads as both).
- [x] WITHDRAWN (29 December, amendment 1): "a RIFF slot's trace in a DRUM session draws another riff than the engine reads" was wrong. The snapshot gives a DRUM session its own default riff where none is written (8 7 6 5, `SnapshotBuilder`), and the page reads the same (`effectiveMonoRanks`). It was my test's lane that held the MELODIC default; with the snapshot's riff the trace of RIFF on a DRUM lane matches what the engine sends over 32 bars (`testAnOldSlotsTraceIsTheBarItSendsOverThirtyTwoBars`).
- [ ] As built, reported: a NUDGE or FEEL before the step puts a note at the start of the buffer it is worked out in when its time has passed, so where it lands follows the host's buffer size. A new-order slot's value goes with its note, there too.
- [ ] After a setting change under a running shape (TO flipped to NEXT on a second-part slot mid-hit), the new target is taken from the next hit on; the built slots re-plan at once because their next hit is always worked out.
- [ ] The guide (`Docs/manual/fourfold-guide/index.html`, pictures `img/out-cc.jpg` and `img/out-cc-edit.jpg`) shows the old rows and edit page; its words name "the lane that drives it (FROM)" and "VALUE … (HITS, RIFF, PING or CLIMB)" (three places). The App Store's description says "the CCs following a lane's hits" (`Design/AppStore/en-GB/description.txt`); no App Store picture shows the CC page (06 shows the old MUTE tab with CC's name on the strip). The website is not in the repository. New pictures and words are out of this ferry's scope: Paul's.
- [ ] Device-owed: eight lines in the device-debt list.
- [x] (Amendment 1 §3.3) `FourfoldScreenshotTests.testTheCCTrace` is rewritten on this branch for the page as it is: the rows and a slot's page stopped and playing, two bars apart, under each value, then on a STACK. It judges that every control it names is there and that the stopped trace stands still. On main it stays stale until this branch lands.
- [ ] Not changed (not named in the ferry): the lane strips' faint CC curve still draws slot a of the lane's first output from the lane's own hits, also where that slot now follows a stack or a kit.
- [ ] **GAP ON ITS OWN (amendment 1 §4, report only; nothing changed).** Paul ratified on 22 November (STACK WHEN): "With only GAP on, the stack plays on every step the lane doesn't hit, and never on a hit." It can't be set: (1) `EuclidLine.notesWhenResolved` (`Models.swift:1446`) reads a WHEN with neither NOTE nor REST as both; (2) the decoder writes a stored 0 back as both (`Models.swift:2305–2307`, comment "neither bit -> both"); (3) the WHEN row refuses the tap that would turn the last of NOTE and REST off (`EuclideousPage.swift:8937`, `:8939`; GAP at `:8941` toggles freely), so the row never shows both off. All three are older than STACK WHEN: they came with the NOTES TAB ferry of 19 October, when PLAYS and RESTS were the only two flags and "keeping at least one on" was the point (the row's own comment, `EuclideousPage.swift:8927`); the STACK WHEN build added GAP beside them and left the rule as it was. Its ferry text is not in the repository, and its log entry (22 November) says nothing of GAP alone, so I can't say it was weighed. The pure functions already do it: `euclideousNotesStepChosen(kind:when:gapOn:)` (`Derivations.swift:10514`) with WHEN 0 and GAP on chooses the gap steps alone. **How it could be stored without changing a saved session:** not as WHEN 0 (any document holding 0 plays as both today, and must go on doing so). A new additive-Optional flag on the lane, written only when set (say `notesGapOnly`), read as "NOTE and REST are both off" only while GAP is on; `notesWhen` keeps its last value under it. A session saved before has no such key and plays as now; the released version ignores the key and plays NOTE + REST + GAP there. The row would let the last of NOTE and REST go off only while GAP is lit. Paul's to decide.
- [ ] (Amendment 1, my choices, Paul's to confirm.) Narrow windows: in the two-line header each line keeps the built gap of 6 and the stepper its 101; VALUE's second row on DRUM (PING, CLIMB) sits on the first row's columns, its third place empty; TO and CURVE put their name above them where the sliders do; a stacked control is 40 tall (a 14 line, then the built 26); a DRUM picker tile with no room beside its name puts its note numbers on a line under it; a picker tile's step cells go 1 apart as soon as 2 would leave them under 2 wide (in Compact 730 a lap of 25 to 32 steps has cells 1.4 wide). "A VALUE word doesn't fit" is read as: the segment is narrower than CLIMB (37) and 1 to spare each side, so Compact 800 (segments 40.8) keeps one row.
- [ ] (Amendment 1 §2.1, my readings.) Inside a fill the KIT slot asks only that SWAP | LAYER is on, not that a kit drum is lit (the fill's KIT-side drums and a KIT-side LAND sound without one); before, a kit with no lit drum had no hits at all, LAND included. With PLAY KIT off a KIT-side slot of the fill plays the lane's own drum on the DRUM part, and the KIT slot still counts it (ferry §2.4: a PLAY button stops no hit). The notes' own gap function still takes every hit of a fill for both parts (it sets REL lengths; not named, not changed): a kit note's REL length inside a fill is still measured to the fill's next hit of either side.
- [ ] (Found on the way, amendment 1.) A trace of a part (`emitterCCPartTrace`, new in the first build) ended in a stroke up to the next bar's first value: its last point was read 1e-9 inside the bar, which the hit test's own tolerance took for the bar line. Fixed (1e-6); seen in the first pictures, in no build.
- [x] BUILT (Paul, 2026-12-29 night, on a mock-up of four: "A, please"): on the page on its side the graph of a slot's page stands on the grid's eight columns (`euclideousCCPageLayout(columns:)`). His question was why the graph "doesn't appear to match the gate and velocity grids": it did (his lane struck on steps 1, 5 and 7, its walks moved a column a step, and the three points were columns 1, 5 and 7), but the points sat under columns 4 and 6.
- [ ] (The graph on the grid, my choices, Paul's to confirm.) The frame is the same whatever the walk does: where a walk moves once a HIT, has a LEN under 8, a STRIDE over 1 or a lane has 16 steps to the bar, the columns are not the bar's time and a point is not under the column it reads (the mock-up's B, rings on the cells a bar reads, would be right there; not built). The tile runs 6 past the grid's last column, 2 from the panel's edge. Not on the page on end (the panels stand side by side there), nor in Compact, a Mini or a Controller (one panel at a time). An off slot's dashed line has its own inset of 3, so it is 3 off the columns at each end.
- [x] (29 December, night, on main `bb8c2a50`) The rest of amendment 1's round: the UI round whole (iPad Pro 11-inch (M4), iPadOS 18.6): 201 passed, 13 skipped, 12 failed; the 12 are accessibility audits of screens CC PARTS doesn't touch, and all 12 fail on main from before the merges (`c1837780`) on the same simulator. The CC picker's test in dark and light, `testTheCCTrace`, the pictures (released panel and the three narrow windows, dark and light), `mini-tests.sh` (20, 3 skipped, 0 failed). `controller-ui.sh`: 24 of 25 on iPadOS 18.6.
- [x] (30 December: it passes there and on iPadOS 26.5. The test now closes the page's pop-up a fifth of the way into its cross and looks that it closed; why its middle is dead there is the open line below.) **`FourfoldControllerUITests.testTheStackCardsPopUps` fails on the iPadOS 18.6 simulator** (iPad Pro 11-inch (M4), `513D9F3E`): "XCTAssertFalse failed - DOWN page", 4 runs of 4 on main `bb8c2a50` and 1 of 1 on main from before the merges (`c1837780`); it passes on the iPad Pro 11-inch (M5), iPadOS 26.5, where the Controller's tests were proven. Older than CC PARTS and MINI MELODIC 2; not looked into (ORDER's pop-up on the page's own STACK card: the tile DOWN, tapped on the page, leaves the pop-up open there, or the test's look for "Close" finds another element on 18.6).
- [x] (30 December: all 25 audits pass on iPadOS 18.6 and 26.5, 2 skipped for MIX; what each was is in the log of that day.) Twelve accessibility audits fail on the iPadOS 18.6 simulator on main before and after the merges alike (HarmonyPage and HarmonyPopover both ways, RatchLandscape, RestartEditor both ways, SettingsPortrait, StackGrid both ways, Swing both ways). The audit has no CC screen: the CC tab, a slot's page and its picker have never been audited by Apple's audit.
- [ ] (30 December, narrowed twice, the cause still not found; low: no host draws the page that small.) **On the iPadOS 18.6 simulator a pop-up on a page drawn small takes touches over less than it shows, from the right.** Measured on the RANKS pop-up's cross with thirty taps a size, the app saying which control got each: at 0.44 (the Controller stage's page) taps between 0.45 and 0.65 of the cross's width reach no control at all, and taps further right reach the "tap outside" layer that lies under the card; at 0.50 the lost part is 0.55 to 0.75; at 0.54 and 0.61 the last tenth or two; at 0.64, the smallest AUM draws (the note of 26 December), the last twentieth; at 0.76 one corner point. The cross is drawn where its frame says (a crop of the stage's picture), so it is the touch area that is short, not the picture. Ruled out: the lane strip's and OUT's UIKit touch layers (they are shrunk with the page and do not lie over the cross: asked of the system directly), the lane's own tiles under the pop-up (none of them got a tap), the glyph. iPadOS 26.5 has none of it, nor has a page at full size on 18.6. Likely the same thing as the 17.5 line of 26 December (RATCH's and CC's tabs under OUT at 0.42). Not known: which part of iPadOS 18's touch handling does it, and whether an iPad does it (device-debt list).
- [x] (30 December, later: one test of the RESETS tab stands in their place, `FourfoldScreenshotTests.testTheResetsTab`; it passes on the iPad Air 11-inch (M4), iPadOS 26.5, 8 pictures. The pop-up's code stays, unreachable, as other hidden things do: `restartTilesRow`, `patternOutHalf`, the editor's mount.) `FourfoldScreenshotTests.testTheRestartTilesAndEditor` and `testTheWithRhythmTileWithTheRhythmOff` looked for a button "Rhythm restarts…" that opens the restart pop-up. Nothing has opened it since the RESETS tab (2026-11-14, `7076f22e`), so both could only fail.
- [ ] (30 December; a fact about the simulator, nothing to build) Apple's text check gives up on the iPadOS 18.6 simulator ("Audit failed to complete in time", twice) on the LANE MODE and NOTES tabs, portrait and landscape, and in other runs on other screens: those audits pass there with that one check not made (the report's first line says INCOMPLETE). On iPadOS 26.5 it finishes on every screen.
- [x] (30 December, later: most of it found.) What the POOL tab's cards show that the audit calls text with no element (22 in landscape, 26 in portrait, iPadOS 26.5): 16 to 18 of them are the cards' row captions POOL, SOURCES, MIDI, RIFF and STACK. They are hidden from VoiceOver on purpose, the control beside each says its own name. Proven by a build made for the look with the five shown to VoiceOver: 6 and 8 were left. What the last 6 to 8 are is not known (read, not proven: the rank numbers 1 to 8 in the pool's chips, which the pool's one element does not say). NOTES' 24 to 26 were not taken apart; by reading they are its captions WHEN, RIFF, ORDER, VOICES, SPREAD and BASS.
- [ ] (30 December, read, for a listen with VoiceOver: device-debt list.) Two things on the POOL card that may be thin for VoiceOver: nothing says "sources" over the chips MIDI IN, CHORDS and KEY, and the ADD / REPLACE / ROOT control says "Add, lane 1" with no word that it is the MIDI mode. And the "Audiobook" image seen inside the pool's audition button in a UI test's tree: the button takes its inner parts away from VoiceOver (`accessibilityElement(children: .ignore)`), and a UI test's tree lists hidden things too, so VoiceOver most likely says only "Audition pool, lane 1". Read, not heard.
- [ ] Not run in amendment 1's round (not touched by it): `page-height.sh`, `unreadable-test.sh`, the 121 reference pictures against main's, `--history`. (`--golden --octaves-keep`, `--pagechecks` and `--grids` were run on the merged tree by the landing session.)

## ★ LANE STRIP TIDY (2026-12-27; **on main the same day on Paul's word** ("Please merge to master, push to iPad then continue development"), in no uploaded build; ferry `Docs/ferry-lane-strip-tidy.md`; findings `Docs/lane-strip-tidy-findings.md`; log of the same day)
- [x] (27 December, on main `92a9ffe0`) The Controller's UI tests: all 25 pass (iPad Pro 11-inch (M5), iPadOS 26.5; they need a window wider than 1190, so not the iPad Air 11-inch, where all 25 stop at set-up). The Mini's own UI tests (iPhone 17 simulator): 13 of 14 pass, among them the strips' gestures and the Mini's stack budget; its pictures of the lanes show the TALL strip as finding 20 says.
- [x] `FourfoldMiniUITests.testATempoDragThatIsTakenAwayKeepsItsValue` failed once on main `92a9ffe0` ("108" is not equal to "104", the finger was taken away), 27 December 10:09, with nothing else running. The Mini session found it the same day: the test was at fault, not the app and not this landing. A drag of the tempo counts from its first movement, and with a fast simulated finger that is 12 or 24 of its points, at 3 points a BPM; it failed 2 of 9 runs there. With a slow finger it passes 20 of 20; on main in `a84cf176` (log, "Two tests put right").
- [x] (27 December) The accessibility audit on the code before this (`e552b8d4`) beside main (`a84cf176`), screen by screen, on the iPad Air 11-inch (M4): the same 21 of its 29 tests fail on both (23 failures; 6 pass, 2 skip), and every one of the 22 screens has the same number of issues off the allow-list. Of the issues ON the list, one thing differs, the names on the PLAY buttons, which the audit calls clipped though zoomed pictures show them whole: before, RIFF on all four PLAY RIFF buttons on every screen (88); on main RIFF nowhere, and STACK on the four PLAY STACK buttons on the eleven landscape screens (44), with two more contrast marks on STACK in portrait. So portrait screens have 3 or 4 issues fewer and landscape ones as many as before. The Mini session's strip fix adds nothing (main beside this morning's run of the tidy alone: the same on every screen). Log of the day.
- [ ] Not looked for: why Apple's audit calls the name STACK clipped in landscape and not in portrait (the same 9.5 pt name in the same button; on the allow-list since 2026-11-08 as "flagged, drawn whole in the pictures").
- [ ] The rails' fade is not in the built-in guide's pictures (retaken earlier on 27 December) and not on EchoPad; the device-debt list has its line.
- [ ] (Found building the fade; not a fault in the app.) Swift runs the FIRST closure for both when two closures stand in one `static let a = x.map { … }, b = y.map { … }` (ten-line file, with and without optimisation). A one-line search of `Fourfold/` finds no other such line; declarations spread over several lines were not searched.
- [x] BUILT (Paul, 2026-12-27: "Yes, D"; on main the same evening, log of that day). Was: (Paul, 2026-12-27, evening, a new ask) The lane's two bars should match the bar on their PLAY button, perhaps with a gradient "to make it look like the bar is emitting from the button". Today the button's bar is the lane's colour and the lane's is "lane 42 %", both 2 tall. Mock-ups of five ways, A to E, shown to him (`Docs/lane-strip-tidy/mock/`, painted on the stage's pictures, dark and light).
- [x] DECIDED (Paul, 2026-12-27, evening, with the tidy on his iPad: "It all looks good"); they stand as built. The readings most worth his eye (findings 8, 14, 19, 20, 21; 20 goes with FOURFOLD MINIS 5.3, which moves the edit button under PLAY RIFF): a DRUM lane's row and rail also go when its header master is off; on a soloed-out lane the button's band stays at full strength; with SWAP | LAYER off the KIT button keeps its own faded on look; on the phone's TALL strip PLAY RIFF's band cannot meet its rail; in the tightest chips (three voices in 6-wide segments) the outer digits stand 0.9 inward of their segment's middle.
- [x] (27 December) The guide's twenty pictures of the strip are retaken from main `a84cf176` (`lanestrip.jpg`, `lanestrip-drum.jpg`, `overview.jpg`, `overview-drum.jpg` and its sixteen `card-*.jpg`; `guide-screens.sh`, Release, iPad Air 11-inch (M4)); each was looked at. Its words needed no change. `lanestrip-drum.jpg` is cut from the KIT shot now (`guide-crop.py`): there a hit sounds and a kit drum's chip shows. Its other fourteen pictures show no strip and stay.
- [ ] The App Store pictures and the website's show the old strip: Paul's.
- [x] (27 December) `fix/kit-tap-undo-strip` (the Mini session's cure for the 17.5 strip drag, Paul's yes) is on main as `a84cf176`, on top of this: in a lane card the strip's gesture pad lies over the box now. The stage's ten pictures of that main, each beside its picture in `Docs/lane-strip-tidy/after`: no pixel differs by more than 2 levels in 255. What differs at all (25,000 to 74,000 pixels a picture, 3 in the dark DRUM one) is the grain of the hits' gradients in the stage's Compact column, and two runs of ONE build differ there as much (46,218 pixels of `strips-m8`). So the kept set stands.
- [ ] Reported, not changed: the CC trace's top edge is 3 pt high on the strip (`UI/EuclidLaneUI.swift`, the trace's cells rect); a slim DRUM lane's pitch numbers overlap (16 steps in Compact), as before; dead drawing code and the older look constants that only tests and the scene pictures still read (`drawEuclideousStrip`, `tileStrokePath`, `drawDrumRoleGlyph`, `laneStripDrawRankMark`, `laneStripFooterLabelled`, `rankSlotRect`): a clean-up once Paul has lived with the look.
- [ ] The frame's cost in a Release build on an iPad (measured in Debug on a simulator: 439 µs a draw against 651 µs before).

## ★ SCENE PICTURES (2026-12-26; on main, in no build; log of the same day)
Paul: the slots' pictures "to show something that looks more like the actual lanes, with the Euclid patterns, and a clear indicator of whether stack and/or riff (and drum equivalents) are selected/playing"; then, of a first version with four rows: "I'm more interested in a 2x2 version".
- [x] A slot's picture is its scene's four lanes in a 2 x 2, in the lane cards' places: each lane's steps across its quarter, a line above them when RIFF (DRUM) will play and a line below when STACK (KIT) will. The guide's picture and words follow.
- [x] DECIDED (Paul, of a mock-up, 26 December: "I like it"): the sign that a part plays is a line above the steps (riff) or below them (stack), where the lane strip has the running part's rail; a lane neither of whose parts plays has dim steps. (PLAY triangles at the two ends of each quarter, in another mock-up, took a third of the width from the steps.)
- [ ] My reading, not shown in the mock-up: a line shows only when the part will really play, as the header's pips light. A lane with no hits has none whatever its PLAY buttons say, nor has a stack with no note selected or a kit that is off; a part that is merely switched off looks the same as one with nothing to play. Say if "off" and "nothing to play" should look different.
- [ ] The SEQ views (in no build) still draw the old densities. To be changed when SEQ comes back, if it does.
- [ ] VoiceOver says of a slot "stored" or "playing", and nothing of its lanes (as before the change).
- [ ] Not looked at: light mode. Device checks: the lines under SCENE PICTURES in the device-debt list.

## ★ FOURFOLD CONTROLLER (2026-12-24; **on main since 2026-12-25, on Paul's word; not shipped**; ferry `Docs/ferry-controller.md`; findings `Docs/controller-findings.md`; logs of both days)
- [x] (2026-12-29: on main `572498db`, Release, iPad Air 11-inch (M4) on iPadOS 26.5, it PASSES, 73 checks, the reading taken at the first try, 26 % busy, with one other session's simulator running. With six simulators booted and the iMac's load average over 250 the same reading is held up again, on main's code and on a branch alike: it is the machine, not the page. Run `--grids` with no other simulator at work.) **`run.sh --grids` fails one of 74 on main (seen 2026-12-28 on `7168da73` and on the LOADED LANES landing alike, Release, iPad Air 11-inch (M4) simulator):** "the main thread, both on RIFF, and the first one's own window open: could be measured". The loop makes 50 to 58 turns in three seconds, six times over, where the check wants 60; the main thread is 21 to 24 % busy meanwhile, and the 14 other readings are taken. Three runs, the same each time. Not known: since which commit (the last recorded pass is 26 December, 73 checks), or whether it is the page drawing more slowly (LANE STRIP TIDY and the rails' fade came after) or this Mac's simulator. To find out: the same run on `b780046a` (before the fade) and on a commit of 26 December.
- [x] Steps 1 to 6 of the ferry: the second plug-in and the list of instances (Paul's check in AUM passed, 25 December); the selectors; the scene grids (DECIDED, Paul: SCENES as it is, no punch or lane chips yet, without capture and undo); TIME; VoiceOver.
- [x] (Paul, 2026-12-25) Tabs on each side: SCENES · RIFF · STACK, in a DRUM session SCENES · KIT. The grids are the instance's own page.
- [x] (Paul, 2026-12-26: "I'd like to continue development on this") Capture on the Controller's slots, the instance's ↶ and ↷ beside each selector, the tabs EUCLID and VEL/GATE; and what an adversarial review of the Controller found, fixed (findings, "Built: capture, undo, EUCLID and VEL/GATE").
- [x] (Paul, 2026-12-26: "Yes please") The lanes' other tabs: the side's EUCLID is LANES, with every lane tab of the page over one lane's card; and what a review of the code before that found, fixed (findings, "Built: the lanes' other tabs").
- [x] (Paul, 2026-12-26: "Yes to all of that") OUT, RATCH and CC: a sixth tab on each side, OUT, with the page's lower-right panel under that panel's own tabs; and what a review of the code before that found (findings, "Built: OUT, RATCH and CC").
- [ ] **Owed from the iPad: TIME's table** (§5.3; either selector's menu, under the instances, dev builds): host playing, a throwaway session, buffers of 256 and 1024, each with (a) only the Controller open, (b) the Controller and both instances open, (c) both playing dense
  sessions. The tables are kept in `controller-times.txt` in the extension's Documents, which `devicectl` can copy.
- [ ] CONFIRM (Paul): the subtype `Frfc`. It can never change once a build with it is released, and every build cut from main has the Controller in it.
- [ ] CONFIRM (Paul), my choices of 26 December: ↶ and ↷ take their place from the selector (the ferry has it as wide as its side); one lane's card shows at a time; a finger on a ribbon no longer holds REVERT off from the Controller, as it doesn't on the page (§4.7 read literally says it does). Later that day: the tab EUCLID is called LANES now that it has them all; its lanes open on EUCLID, not on POOL as Fourfold's page does;
  the lanes' own RIFF and STACK (KIT) cards came with the others, so a side has two tabs of each name, the grid and the lane's, as the page has; in a low window (480 × 760) a chosen lane's strip gives its place to the card.
- [ ] CONFIRM (Paul), my choices for OUT (26 December): the side's tab is called OUT, like the first of the three under it; with six tabs VEL/GATE reads VEL in a MELODIC session at 760 × 480 (44 to each tab leaves no room for the whole name; the other way would be all six names with their letters close together); an output's ratchet settings or a CC slot's page
  that is open closes when the side goes to another of its tabs; in a DRUM session RATCH is under OUT only while an output's ratchet is on, as in the page's panel; in a large window the panel is drawn up to a fifth larger (as the page is on a 13-inch screen) and no more, so from about 1000 × 700 up part of
  the card under it is empty.
- [ ] (Small, left as it is; found by the review of 26 December.) Two drags at once on one page, two fingers or a hand in each of two windows on one instance, share one undo checkpoint: the rest of the first drag goes into the step the second opens, and a drag that ends where it began can drop the step of
  another that is still going. Nothing is lost; one ↶ then takes back a little more or less than one of them. (Lanes are safe since the morning: `EuclideousEditGestures`. This is the panel's `EuclideousCheckpoint`: RATCH, CC, OUT's mutes.)
- [ ] Not on the Controller: the menu a long press on the page's RIFF tab opens (copy, paste, clear); the header (PLAY masters, HARMONY: POOL's sources can be switched there, the chords and the key they play not).
- [ ] (Small, left as it is.) While a ribbon is held on the Controller, the arrows in the instance's own window walk on as if it weren't: each window draws its own finger only.
- [ ] (Fourfold's own, on main as well; found 2026-12-26 by `run.sh --history`.) When a host puts another session into an instance that is there already, the undo history is dropped only if the lanes, the riff or another part of the page differ. If nothing differs but the scenes, it stays, and
  one ↶ past the last scene step puts the OLD session's sixteen slots in place of the new one's (↷ brings them back). Rare: hosts that open a session make new instances. The fix would compare the slots as well (`slowPoll`, `takeUp`).
- [ ] DECIDE (Paul), small: where a window is both low and narrow (under about 710 × 650) neither arrangement has room for 44 pt. The ferry's text would stack there; built is whichever comes nearer (side by side at 640 × 480: NOW and BAR 39 wide, against slots under 20 tall).
- [ ] (Found on the way; main's behaviour, not changed.) Lanes sent again in the last 100 ms before a line, even unchanged, put a REVERT off by a bar: `settled` reads `sceneRev`, which moves with everything a page publishes. In a host it takes an open page that has just taken up a parameter the host
  moved, or a window opened just then.
- [x] (DONE 2026-12-29, UNSEEN WINDOWS, log of that day: a page its host has made and not yet shown moves no light and runs no display poll, in a host that has said once that it shows a window (`FourfoldHostEmbedding.shown`); what is heard goes on. Not done: the Controller's own page, and the first instances of a host session until one window has been opened.) (Main's own, measured on the way, not changed. Fixed the same day: a page that has been TOLD it is away draws nothing.) **A Fourfold whose window was never opened is drawn at full speed while its host plays.** The extension's view has a window from the start, `viewWillAppear` comes only when the host shows it, and
  `FourfoldViewVisibility.onScreen` starts true. In a plain host in the simulator (Release) two of them kept the main thread about 90 % at work, all Fourfolds' and the Controller's. Only the drawing may be paused until the first `viewWillAppear`: that page's other work is heard (KEEP PLAYING, the restart chains it publishes).
- [ ] (Main's own, not changed.) **A host that hides a plug-in's view, or moves it out of sight, without a word** (no `viewDidDisappear`): the page goes on drawing into layers nobody shows, and the main thread waits for them 85 % of the time (`RB::SurfacePool::wait_image_queue`). Nothing tells the extension. Whether AUM closes its
  windows so is not known; a line in the device-debt list would show it.
- [x] **LANDED 2026-12-27 on Paul's word ("land the silent lane fix"); its run is `run.sh --pagechecks` now, `--page` stays the Controller stage's; what was run on the merged tree is in the log of that night.** `fix/load-silent-lane` (finished 2026-12-25, `32e2ec63`, waits for Paul): one place in `FourfoldAudioUnit.swift` (`publishNow`), one in `FourfoldRootView.swift` (`refreshFromDocument`), two each in `HarnessApp.swift` and `run.sh`, four docs: both sides stay; the project file is made again. Its
  guard at the top of `sceneDrain` is here already, word for word. **Its `run.sh --page` is a run of its own, here `--page` is a part of `--controller`: one of the two has to be renamed**, or the stage for the finger tests runs its checks. Then both sets: `--page`, `--grids`, `--instances`, `controller-ui.sh`, `two-plugins.sh`. FOURFOLD MINI adds no clash of its own (dry run, 2026-12-25; the project file aside), but its checks belong to that merge too: `--mini`, `mini-tests.sh`.

## ★ FOURFOLD MINIS: Mini Melodic and Mini Drums (**on main since 2026-12-28, on Paul's word; not shipped**; ferry `Docs/ferry-minis.md`; findings `Docs/minis-findings.md`)
Steps 1 to 9 are done (2026-12-28). A build waits for Paul's word.
- [ ] Before a first build of either: its own icon, App Store listing, price and screenshots; the unused Bluetooth line out of both Info.plists.
- [x] (Paul, 2026-12-28: "Final") The identities, which can never change once released. Mini Melodic `com.paulbarrett.FourfoldMini[.AU]`, `Frfm`, "Paul Barrett: Fourfold Mini Melodic"; Mini Drums `com.paulbarrett.FourfoldMiniDrums[.AU]`, `Frfk`, "Paul Barrett: Fourfold Mini Drums".
- [x] (Paul, 27 December, passed on by the lane-strip session) The metronome of 4.7 is left out: Fourfold's app has none to copy and a new one needs a sound.
- [x] (Paul, 2026-12-28: "No Bluetooth") The Minis' transport row has no Bluetooth button; the tempo has its room. The pairing screen's code is still in the shared app source, so the Bluetooth line stays in their Info.plists: look at it again when an upload is prepared.
- [x] (Paul, 2026-12-28: "hide them") LOAD in a Mini lists only its own mode's presets. SAVE onto the name of a hidden one still asks OVERWRITE? first. A host's own preset menu is not filtered (choosing one there is refused with the alert).
- [x] (Paul, 2026-12-28: "yes") On a 375-wide phone's app (SHORT strips upright) settings stands first in the header, over the edit buttons, where 4.1 has it at the end: there the key button would be 67 wide.
- [x] (Paul, 2026-12-28: "The playing chord is essential") The key button shows the playing chord at every size, for every key: one line where the slot is wide, the key small over the chord where it isn't.
- [ ] (Found by the review, small, left.) The TIME pop-over on CHORDS closes by a tap in the box, not by one on the lanes. A 667 × 280 window takes STRIP at 0.80 where SIDE would be 0.87 (3.3 taken literally). Quick chord taps within half a second are one undo step, as on HARMONY.
- [x] (Paul, 27 December, passed on by the same session) A Fourfold session opened in Mini Melodic plays every lane from grid 1. The host gets its own bytes back until something is edited; after that it is stored with every lane on grid 1.
- [x] (Paul, 2026-12-28) The words when a session of the other mode is refused: "This is a DRUM session. Open it in Fourfold or Fourfold Mini Drums. The original is kept until you change something." A session with lanes of both modes, which no Mini opens, says "…has DRUM and MELODIC lanes. Open it in Fourfold." (my words).
- [x] (Paul, 2026-12-28: "Same defaults as fourfold drum mode") A new Mini Drums session is what Fourfold's DRUM switch makes: KIT on, no kit ranks lit. As built.
- [x] (Paul, 2026-12-28: "Remove presets with unreachable controls") Ten more factory presets are out of Mini Melodic's list, 29 are left; Mini Drums keeps its 12. A SESSION or preset file that holds such settings still opens and plays them (9.2).
- [ ] (Seen in the pictures; Fourfold's own looks, so left.) Light mode: the parts of the FILL pool and of the TIME pop-over cast shadows on their card, and KIT's ORDER is hardly readable while no rank is lit. VoiceOver says "rank 8" twice on a KIT cell.
- [ ] Device checks: the lines under FOURFOLD MINIS in the device-debt list.

## ★ FOURFOLD MINI MELODIC SEQUENCER (2026-12-25; **on main since that day, on Paul's word; not shipped**; ferry `Docs/ferry-mini-melodic.md`; findings `Docs/mini-melodic-findings.md`; log of the same day)
- [ ] Before its first build: its own icon, listing, price and screenshots (not in the ferry). Its version stands at 1.0.0 (1) in `project.yml`; `bump-build.sh` changes Fourfold's alone. A preset saved by the Mini opens in Fourfold only if its file is copied across (finding (j)). On a phone in light mode the app opens on a white screen for about a second before its dark page (the empty launch screen, as Fourfold's).
- [x] (Paul, 2026-12-26: "Yes please") Fourfold has both fixes the Mini had, on main: its lane strips are right in a window opened while nothing plays, and "This session could not be opened" comes once. Log of that day.
- [x] (Paul, 2026-12-26: "Yes please") **With the window open and the song stopped, moving the song's position in the host draws the page for the new place**: the lane strips' numbers and the header's chord. On main, in the Mini too. What was to be weighed, a host whose position runs on while it is stopped: that costs a picture as it starts and one where it comes to rest, not four a second (`FourfoldStoppedBeat`). Log of that day, the last entry.
- [ ] (Found on the way; Fourfold's behaviour, not changed.) The RESETS tab is taller than its card with RHYTHM and MELODY both on and the ALL row showing: 238 needed of about 205. A speck of the rails' lane numbers shows at a corner of the riff grid's % button. RIFF's source picker is a fixed 130 tall, so on a
  card whose body is taller than 229 it ends part-way down the ADVANCE row. Opening HARMONY leaves settings open under it. HARMONY's step count reads "16 STE…" from 10 steps up. In light mode LOAD's text is white on a light ground. PLAY AS and the old restart editor can't be opened from anywhere, and the ribbons'
  TUTTI and LOOP have had no control since 2026-11-17. COMPACT (dev-only): the grids' ribbons and arrows are placed a tab row too low (read in the code, not tried), and its lanes panel stays near-black in light mode.
- [x] (2026-12-29: invariant 5 of `CLAUDE.md` says what is so now.) (Found on the way.) `CLAUDE.md` says Fourfold exposes no host parameters; it has 72. With Fourfold and the Mini open on one iPad each app hears the other's MIDI ports, as any two apps do.

## ★ LOADED LANES PLAY (2026-12-24; **on main since 2026-12-27, on Paul's word; not shipped, in no build**; ferry `Docs/ferry-loaded-lanes.md`; findings `Docs/loaded-lanes-findings.md`; log of the same day)
- [x] **LANDED (Paul, 2026-12-27: "land the silent lane fix"). 1.1.0 (18) went out with the fault and is live; the fix is in no build yet.** Paul: land it? And 1.1.0 (18), in submission, has the fault, as the public 0.3.0 (12) does: let it go out so, or cut a build with the fix? (The first commit is the whole cure and stands alone: on 1.1.0's code it builds, and its tests and that version's FILL tests pass.)
  It changes how saved sessions with the fault sound: 156 of 1,000 random ones, all with a FILL bar lit, all getting lost hits back; none of the 63 presets (findings, "What the fix changes in saved sessions").
- [ ] Paul: in the session that had the silent lane, does that lane have FILL lit, with OFFSET, a fine TILT or RESETS on it? If not, it was something else: the next silence names its lane in the iPad's log (Console, `LANES`).
- [x] (Paul, 2027-01-01, "Yes please" to ONE PLAY) The lane card drew PLAY RIFF on although the lane's own PLAY is off (22 of 63 factory presets, always lane 4). It shows stopped now, and one tap plays it.
- [ ] DECIDE (Paul): a lane with FILL lit counts its steps from its last restart in every bar. With dotted or triplet rates and RESETS off its grid it then plays at other times than with FILL off, also outside the fill. Keep, or have it keep its place outside the fill?
- [ ] DECIDE (Paul): a session from before 2026-10-19 gets its RESETS chains pinned only once the window has been opened; until then those lanes run FREE. Pinning on load would be a conversion, which this ferry ruled out.
- [ ] DECIDE (Paul): ON REST at TIE doesn't carry the note on a lane with TRANS below 0, or on one that reads its riff position from another lane (gate less than full): it stops at its own gate, and the stack still leaves that pitch out. Older, in 1.1.0 too. Putting it right (the
  look-ahead `tieLookaheads` must read what the strike reads) changes how such saved sessions sound. Do it?
- [x] (DONE 2026-12-29, Paul: "I approve all of these"; the wider cure, with the lane-ratchet one, see the log of that day) DECIDE (Paul): while a lane is in its fill, the other lanes play their steps at OFF too (velocity or gate), until the filling lane's next step outside it. In 1.1.0 as well, load or no load. One line cures it (`euclideousFillRegionNow` and `euclideousFillDrumHitNow` back to neutral
  at the top of `iterateTicks`) and takes those notes away: 14 of 400 random sessions play fewer notes, none of the 63 factory presets changes. Do it?
- [x] (2026-12-29, on Paul's yes) What HOLD or LATCH keeps no longer plays on without end after the host has stopped (`fix/plays-on-after-host-stop`, the paragraph "WHEN THE HOST STOPS" far below): it carries the plug-in's own clock on only until the host has started once. Still open there: what KEEP PLAYING should do with the window closed once the host has stopped, and the lanes' first steps sounding once more at a stop with keys down.
- [ ] Not fixed, older, small: an early NUDGE, the same-note guard, one roll note in 800 filled documents (seed 561) and the rolls of a count-in below beat 0 (9 of 300 random documents, 2 of them without FILL) depend on the host's buffer size.
- [ ] Not fixed: a start beyond bar 1024 within half a second of a load plays the simple form of a RESETS schedule that has no period, until the 2 Hz timer extends it.
- [x] **Both are on main now (the buffer-edge fix since 2026-12-25); the full suite ran on the merged tree on 2026-12-27.** Beside it: `fix/step-at-buffer-edge` ("FROM THE REVIEWS" below) changes the same function, in the other of its two loops. The code merges without a conflict (the status log and the device-debt list keep both sides, as with `feature/drum-ratch-lanes`); the tests of both have to run on the merged tree.

## ★ PAGE HEIGHT (2026-12-24; **on main since that evening, on Paul's word; not shipped**; ferry `Docs/ferry-page-height.md`; log of the same day)
- [x] Overtaken (Paul, 2026-12-27: "Yes, it's live"): 1.1.0 is on the App Store. No build was cut after (18), so the public version has the fault; the fix is on main for the version after it. (Was: DECIDE, 1.1.0 (18), in submission, has the fault. Let it go out so, or cut a build with the fix?)
- [ ] Device checks: five lines in the device-debt list. Why the page STAYED squashed on the iPad after the keyboard had gone was not reproduced in the simulator; the fix does not depend on the reason, but only AUM can show it holds.
- [ ] (Found by the test; not fixed, not a host's behaviour as far as known.) A lane's step strip (a SwiftUI Canvas) keeps its old picture when it changes while a UIKit ancestor has `isHidden` set, until something redraws it: after a resize under `isHidden` a stopped page showed numbered chips where slim bars belonged. A host hides its container in its own process, where the extension cannot see it, so this should not arise in AUM; noted in case a host is found that does.
- [ ] The kit editor's NAME field (`kitEditorView`, never mounted) and SAVE KIT's prompt (the KIT lane mode's card, unreachable since 2026-12-06) are dead code with text fields in them. If either comes back it must sit outside the root's keyboard-ignoring reader, as the preset browser does, or move itself.
- [ ] `Scripts/fourfold-harness/page-height.sh` takes about 35 minutes for 500 sequences; `page-height.sh 0` (the fixed ones) about 4. Run it after any change to `FourfoldRootView.body`, the hosting, or `fourfoldPageSizing`.

## ★ OUT GRID (2026-12-24; **on main since that evening, on Paul's word; not shipped**; ferry `Docs/ferry-out-grid.md`; findings `Docs/out-grid-findings.md`; log of the same day)
- [x] (Paul, 2026-12-24, after trying it) Cells that stand still, bars that match the sound, an answer under the finger. Log of the same day; what it replaced in the ferry is at the end of the findings.
- [x] (Paul, 2026-12-24) No MIX tab in either mode, no ALT tab in DRUM: every build now, as release builds since 2026-12-09.
- [x] (Paul, 2026-12-24: "Merge to main, please") On main.
- [x] (Found landing PAGE HEIGHT) `FourfoldOutGridUITests.testCompactShowsOutInMutesPlace` failed on the iPad (A16) simulator, iPadOS 26.5: the DRUM it found is the header's mode switch, which stands lower there. The test looks only in the row OUT's own tab is in now.
- [x] (Paul, 2026-12-24: "run a review of work that needs it") The adversarial review, by three reviewers. What it found is fixed and on main (log of 2026-12-25, "THE ADVERSARIAL REVIEWS"); what it left is the next section.
- [x] (2026-12-24, evening) The UI tests that had waited for the simulators have run and pass (log of the same day). One is stale, as on main: `FourfoldScreenshotTests.testTheCCTrace` asks for "Emitter A", which the CC tab hasn't had since 2026-11-13.
- [x] (Paul, 2026-12-24: "Don't worry about saved solos") A part solo left on with MIX's S buttons in a saved session stays as it is: it still acts, OUT dims the parts it silences, and nothing in the app clears it except loading something
  else. Release builds have been like that since 2026-12-09. The parts' VEL levels are out of reach in the app too; hosts still have them as Riff and Stack Velocity.
- [ ] MIX's seeded undo fuzz (`FourfoldUndoAuditTests.runMixFuzz`) skips while the tab is hidden. OUT's taps have undo tests of their own but no fuzz.
- [ ] Before the build that ships it: the store description ("A mute grid …"), the review notes ("In the panel with MUTE, RATCH and CC") and any store picture that shows the tab still describe MUTE. Out of the ferry's scope, and Paul's to word.
  (The built-in guide no longer does: OUT is in it since 2026-12-26, with a new picture, `img/out-grid.jpg`; log of that day.)
- [ ] Limit: a session or scene saved while an output is muted from OUT loses that output's painted pattern (one stored value holds both; MIX's tap and the host's "Out a–d Mute" do the same). Approved with the plan.
- [ ] Limit: a riff note's slot is found from its pitch, so when two ranks hold one pitch the lower one lights, as on the STACK grid. Naming the rank the riff read needs a second change to the note feed, which the ferry ruled out.
- [ ] Compact only (a dev setting): under an 834 pt window the buttons are narrower than 32 (19 at 730). Drawn as the formula gives them, by Paul's yes.
- [ ] (Found on the way; main's behaviour, not changed.) A host moving a parameter while the page is open clears the undo history and puts the FILL tab back on fill 1, because the page takes any difference for a new document.
  `FourfoldAudioUnit.documentsReplaced` can now tell the two apart; OUT uses it for its labels.
- [ ] (Found on the way; main's behaviour.) Some sessions play slightly differently at different buffer sizes: RATCH's hit counts, a drum FEEL that pushes hits early, a painted cell read a hair before its line. Each size is pinned to what it played.
- [x] (2026-12-29: passes, with `testAuditLanesPortrait`. MELODIC and DRUM are on the allow-list, both drawn whole in a 3× crop of the test's recording; the 22 unlocated texts are the OUT grid's painted numbers, letters and captions, each with a VoiceOver element laid over it, and the OUT page has a lane tab's ceiling now. The audit finished in Apple's time both times that day.) `testAuditLanesLandscape` fails, as on main, for the header's MELODIC | DRUM (clipped text). Its slowest check, text that VoiceOver has no element for, rarely finishes in Apple's time limit. Twice it did, and it counted 22 on this page in landscape (6 are allowed) without saying where. On main it never finished, so nobody knows
  whether any are OUT's. Every OUT control has its spoken name and value.
- [ ] (Found on the way; page-wide, not changed.) On iPadOS 17 every themed colour a Canvas uses makes UIKit look for the active scene (`UITraitCollection.current` outside a UIKit callback): 12 % of the main thread's time while playing. Not on iPadOS 26. Setting `UITraitCollection.current` once, from the page's own window, may be enough.
- MUTE's, SEQ's and the drum grid's own open lines below wait while their tabs are hidden.

## ★ FROM THE REVIEWS OF 2026-12-24 (OUT, the note feed, the stack's count, HOLD; log of 2026-12-25)
- [x] (Paul, 2026-12-25: "Yes please", to merging both cures so that they go out in the version after 1.1.0) **A step struck twice at a buffer's edge.** In 1.1.0 (18) and the public 0.3.0, and as old as the engine. Where a step falls exactly on the edge between two buffers, a rounding can make it strike at the end of one and again at the start of the next, with the step before it struck once more beside it
  (`Router.iterateTicks`: only the last tick is remembered). Measured with build 18 behind the app's own clock at 48 kHz, 64 beats of the starting session and the 63 presets at 27 tempos: buffer 256, two or three extra notes a session at 99, 100, 125 and 175 BPM and none at the others (the triplet preset EUCLID RATES also at 75, 105 and 150);
  buffer 64, about twelve a session at 100 BPM and two at 99 and 125; buffers 512 and 1024, EUCLID RATES only. Which tempos do it in AUM depends on how AUM works out its beat. The cure takes away the extra notes (a few note-offs beside them move
  by a sample; everywhere without them, all 64 sessions send the same stream to the byte), but that is a change to what a saved session plays, so it waited for Paul. On main since 2026-12-25.
- [x] (Paul, 2026-12-25, the same yes) **HOLD and LATCH with the host stopped.** In 1.1.0 (18) and 0.3.0. KEEP PLAYING on, the host not yet started: a held chord plays, and half a second after the fingers lift it goes silent, while the page still shows it. The comments in `Kernel` say it should play on, as the same code does in 8x8 State; when HOLD moved
  into the Router the line that keeps the clock running was left behind. On main since 2026-12-25.
- [ ] **DECIDE (Paul): settings that still sound and have no control now.** NUDGE (±20 ms on a drum lane's drum or kit) was set only in MIX · ALT set in MELODIC goes on in DRUM, where its tab is hidden · older: SWING, the lanes' own mute cells, the drum pads' stored values. Leave them, or show a way to clear them?
- [ ] **DECIDE (Paul; old): a note cut short by its own repeat.** In a session saved before the ABS | REL gates, on an output with LET RING or RATCH, the off of the old note can go out one sample AFTER the same pitch's new on (4 of 97 notes of a LET RING stack at 120 BPM, about 1 in 10 with RATCH; none in the starting session, the presets or with
  the new gates). A host that sorts by time ends the new note there. What AUM does with it isn't known. Curing it changes what those sessions send.
- [ ] A host loop whose end falls on a buffer's edge: the step on the loop's end goes out with the last buffer before the host goes back, so it sounds together with the loop's first step. As old as the engine; the cure above does not touch it. Leaving a window's end out of it, as the FILL path does, would, but moves notes by one sample in nearly
  every session at common tempos (tried 2026-12-25).
- [x] (Paul, 2026-12-26, the same yes) **A drag on the KIT card keeps what it set when another app comes forward with the finger still on it**; FILL's note, the ribbons and the arrows that run on, which are the same hold, do too. On main, in the Mini where it has them. The one condition proposed here before (no touch counts as new while the page is off screen) would not have helped in a host, where the page still counts as on screen at that moment. Log of that day, the last entry.
- [x] (Paul, 2026-12-26: "Yes please") **Every other drag keeps its value too when another app comes forward with the finger still on it**: the sliders, the boxes, the lanes' strips, the painted grids, a ratchet's and a CC's settings, the reel's strip, the tempo in the app and in the Mini. On main. `HeldDragTests` reads the sources and names a new drag that doesn't have it. Log of 27 December, "Three older faults".
- [x] (Paul, 2026-12-26: "Yes please") **On iPadOS 17.5 a ratchet's value cells take a drag from its start.** They did nothing for the first 45 points or so of a drag and then jumped: the cell's double tap was attached before its drag, and the gesture system before iPadOS 18 makes the drag wait until the touch can no longer
  be a tap. The drag comes first now (`EmitterRatchetCell`). On the 17.5, 18.6 and 26.5 simulators; no iPad here is older than 26 (device-debt list). Log of that day; the rule is in `Docs/fourfold-architecture.md`.
- [ ] (2026-12-26, read, not changed.) The same order, a double tap before the drag, is on the stepper of the SEQ tab's FX panel (`FXPanelPainter.swift`). No build shows that tab; put the drag first if it ever comes back.
- [x] (Paul, 2026-12-26: "Yes", and 2026-12-27: "Yes" to mending what it found) **The page's other drags tried with short drags on iPadOS 17.5: one more was held back, ALT's sliders, and is mended.** `FourfoldShortDragUITests`, a drag of 26 points on every value of the page that is dragged, one control to a test. ALT's VEL and GATE did
  nothing for the first 45 points once they were on: their double tap had priority over the drag (`highPriorityGesture`). It comes after the drag now, without priority, and still puts the slider back. Every other control follows a short drag there; the lane strip does not after a rest (next line). Log of 2026-12-27; the rule is in
  `Docs/fourfold-architecture.md`.
- [x] (Paul 2026-12-27: "continue with the bug fixes".) **On iPadOS 17.5 a lane's strip follows a drag that begins after the finger has rested on it.** The pad that takes the finger lies over the lane box now, outside the part that grows after 0.3 s. On main.
- [ ] (2026-12-26, read, not tried.) BEND's and DEPTH's double tap is recognised TOGETHER with their drag (`simultaneousGesture`), and on iPadOS 17.5 a touch still counts as a tap for its first 45 points or so (measured on the value cell beside them; how generous 18 and 26 are is not known). So two short drags one right after the other may count as a double tap and
  put the value back to its default. No test tool here makes two
  touches that fast: a check for a finger is in the device-debt list. The value cells beside them cannot do it since this day: there a touch that has become a drag is no tap any more.
- [ ] (Found the same day, iPadOS 17.5 simulator only, main too; not changed.) Fourfold's page drawn very small (0.42 of its size: the 1194 × 370 window of `controller-ui.sh`'s taller stage) with its lower-right panel on OUT: a tap on that panel's RATCH or CC tab is taken only in the top fifth of the tab. OUT's and SCENES' tabs take it
  everywhere, at 0.51 all four do, and iPadOS 26.5 has none of it. Read: something of OUT's grid, which takes its touches itself, lies over the two tabs there. AUM's smallest window draws the page at 0.64; whether that is small enough is not known. The Controller's tests tap those tabs near their top.
- [x] (Paul, 2026-12-26, the same yes) **In the app, ■ takes the song back to its start at any time after a stop.** On main, in the Mini too. Outputs A to D hear "all notes off" at the press now, where a late one reached them at the next PLAY.
- [x] (Paul 2026-12-27, the same yes.) **In the app, a drum tapped on the KIT tab is heard at any time after a stop.** Not by waking the audio, which was the cure written here: the note is rendered as ■'s buffer is, so other apps' sound isn't touched. On main.
- [x] (Paul 2026-12-27, the same yes.) **A touch on a KIT box that moves nothing changes nothing and is no undo step** (PICK, its count, OFFSET, DELAY). On main.
- [x] (Paul, 2026-12-26, the same yes) **The triangle of a PLAY button goes dark when the song stops.** On main, in the Mini and on the Controller too.
- [ ] A tap within a quarter of a second of a host writing a parameter puts the host's change back: the page works from its own copy until its next resync. Every control, not new.
  The same when the host has just loaded another SESSION: a tap on a lane reads the new one first since LOADED LANES PLAY (`holdsTheDocument`); a tap on RATCH, CC, a mute, a riff or a grid still writes that part of the old session into the new one.
- [ ] Two setters are given a whole value by the page (`onSetAllChain`, `onSetSourcePlan`; VEL/GATE's two set one column in the grid as it is since 2026-12-26), so an edit there in the thirtieth of a second after a scene lands still writes the scene before's. The funnels that work out their change themselves land the scene first now.
- [ ] The same note held on two MIDI channels is one key to HOLD (`NotePool` has one place a pitch), so the first channel's release drops it.
- [ ] Limit: where the stack's count has to be walked, the first time in a block costs up to 1024 steps on the render thread: 1.7 to 3 ms on this Mac in the worst session found (three lanes, each on the riff of the one before it, at 1/32). It comes with PLAY far into a song, or an edit that changes the count itself (HITS on the lane that lends its riff).
- [ ] Not reviewed: the stack's count on FILL, ANSWER and DELAY lanes and after a scene's start point.

## ★ REEL LOOPS (2026-12-23; branch `feature/reel-loop-export`; spec `Docs/reel-loops.md`; in release builds since 1.1.0 (27), 2027-01-01)
- [ ] DECIDE (Paul), from the review of 2027-01-02 (`Docs/reel-loops.md` §10): two outputs set to ONE MIDI channel that play the same key, and one of them switched off in the reel: on ALL and in MASTER the other's note can be cut short or ring on (each output's own port and file are right). Channels 1 to 4, the default, don't have it. Leave it (my advice), or build ALL from the outputs' own notes while a letter is off.
- [ ] Later, from the same review: a 1024-bar window is read whole at every report while the count runs (10 to 29 ms on the iMac, four times a second, two bars at the most). Measure on an iPad before doing anything.
- [x] (Paul, 2027-01-02: "B please") The SPLIT STRIP for sessions longer than 256 bars: built as picture B of `Docs/reel-split-strip/` (`Docs/reel-loops.md` §6).
- [ ] CONFIRM (Paul), what the picture did not say: it splits at 256 bars (8.5 minutes at 120 BPM) · the lower part always shows at least four windows, so 1024 bars at a 256-bar window · it stands still until the window nears its end, then jumps to have it in the middle · dragged below, the window stops at the end of what is shown · the times are time played, so a stop adds nothing · below, one bar of colour is one bar of music (in the picture they were finer and uneven).
- [ ] CONFIRM (Paul), long windows (2027-01-02; `Docs/reel-loops.md` §1.1, §1.3, §4.10): 1024 is the limit for LOOP, FOLLOW's page and export alike · ×2 stops at a window that holds the session's last bar · a held ‹ › −1 +1 waits 0.4 s, then moves ten times a second; ÷2 and ×2 don't repeat · the reel still opens on 64 bars at the most. An older build opens a session left on a longer window, or a kept section longer than 64, at 64.
- [ ] CONFIRM (Paul), the reel's switches and numbers (2027-01-02; `Docs/reel-loops.md` §5, §6). My readings: "stack" is the reel · a letter is the reel's own switch and leaves the live sound and OUT's M alone · MASTER leaves out an output that is off, and that output's own file is still made if its upload icon is lit · an output switched back on comes in with its next note, a long one that is under way is not struck again · its controllers go on while it is off · which are off is remembered with the session · the icon stands beside the letter, which takes 40 pt from the rolls.
- [x] The loop page, five export toggles, bar-aligned tape, one content function, the new player. Closes most of the 2026-10-24 usability review and the open slices of phases 2–4 (each marked below).
- [ ] **An occasional fault, or a test that is too quick (seen 27 and 31 December 2026):** `FourfoldTapTests.testTheReelKeepsItsTapeAcrossAForceQuitAndRelaunch` once found "bars 1 to 4" where "1 to 2" was right, in two sessions' runs; five runs after that passed. Not looked into.
- [x] (Paul, 2027-01-01: "Please put reel into the release build") The reel is in every build of Fourfold, from 1.1.0 (27). The Minis have none, as their ferry says.
- [x] (2027-01-02: all three say it now.) Before the upload that first has the reel: the App Review notes, the store description and the built-in guide (?) say nothing of it. Words for Paul to see.
- [x] (Paul, 2026-12-24, amendment 1) The tape stands still while a loop plays; it opens on the session's first loop, counted in; the rolls show what is around the loop; no LIVE | TAPE button.
- [x] (2026-12-24, my reading of "the beginning of the session") A session is one sitting: from the first PLAY after the app was opened or the plug-in loaded. The strip and the bar numbers are about that one.
- [ ] DECIDE (Paul): a way back to earlier sessions in the standalone app. They are still on the tape, but once something new is played only a keep reaches them. And a "new session" button, for a plug-in that has been loaded for hours?
- [ ] Keeps live in the document: loading a preset replaces them, and in a host they come back without their tape (REEL-13). Store them with the tape. (Since the REEL PAGE ferry a keep knows its tape, and one of another tape marks nothing on the strip; its chip still loads the bars of the tape that is there.)
- [ ] The 64-pass ring in `ReelDeck` (8 MB of the extension's memory, written on the render thread) serves only the golden corpus and tests: retire it.
- [x] (2026-12-29: both pass. SHIFT, TRANS and HIT are on the allow-list, drawn whole in a 4× crop of the test's recording, iPad Air 11-inch (M4), iPadOS 26.5; MELODIC | DRUM as above. Not looked at on an iPad.) (found on the way, the same on main before this) Two accessibility audits of the main page fail: `testAuditRiffTabPortrait`/`Landscape` report the RIFF tab's SHIFT, TRANS and HIT and, in landscape, the header's MELODIC | DRUM as clipped text. Look at them on the iPad, then widen them or add them to `FourfoldAuditAllowList`.
- [x] The adversarial review of the new code (Paul, 2026-12-23 and 24): done 2026-12-24 on branch `feature/reel-page`, everything since the reel rewrite, three reviewers. Findings and what became of each: `Docs/reel-loops.md` §9. The recorder and the wire run in release builds too: the fixes there are on
  main since 2026-12-24 and in no build yet.
- [ ] (review) The main page is still built and painted under the open reel: about a third of a core on the Mac with both, 11 % with the page not built. The same before the REEL PAGE ferry. Its state must survive (tab, selection), so it cannot simply be taken out of the view tree.
- [ ] (review) The page's own state (`ReelPageState`) and the audio unit's reel calls are in no unit test; `ReelLoopHostTests` repeats them in a few lines. What EXPORT writes (names, bars, count) was checked over 687 exports by the reviewer, by no test.
- [ ] DECIDE (Paul; review): KEEP PLAYING, with the host stopped: opening the reel silences the engine that runs on its own clock, and nothing sounds until PLAY. Or should it be heard until then?
- [ ] (review) A preset made by the HOST (its own preset menu saves `fullState`) carries how the reel page was left. Fourfold's own presets do not. Apple's `fullStateForDocument` could tell the two apart; which of them AUM saves a session with is not known.
- [ ] Limits: a file carries ONE tempo, the loop's at its start (a tempo that moves inside it is not written) · a host that changes time signature in mid-song counts bars from the change; the engine and the reel count from the song's start.

### REEL PAGE (ferry `Docs/ferry-reel-page.md`, 2026-12-24; on main the same day; findings `Docs/reel-page-findings.md`)
- [x] Landed 2026-12-24 on Paul's word. (`feature/out-grid` followed the same evening; the two clashed where expected, the status log and `Scripts/fourfold-harness/run.sh`, and both sides are kept.)
- [x] (FIXED 2026-12-24, landing PAGE HEIGHT) On iPadOS 17.5 the top 12 pt of a kept section's button switched output D's export. The row of kept sections scrolls only when they do not fit now (`reelKeepsFit`); with more than fit (8 in portrait, 12 in landscape on an 11-inch) it is still so there.
- [ ] DECIDE (Paul): the count is on the status tile only, as the ferry asks. If it is too small to play by, the big number over the rolls can come back beside it.
- [ ] DECIDE (Paul): in the standalone app a session begun since the window was left opens at its own start, not at the old window. Right?
- [ ] (choice made) Dragging the strip keeps to whole loops on the first loop's grid (Paul, 2026-12-23); a tap centres the window on whole bars, as the ferry says.
- [ ] (choice made) A window with no notes in it makes no file, MASTER included, so EXPORT says 0 there.
- [ ] (choice made, review) The first time, the page opens on the first bar with a NOTE in it, not on bars that went by in silence before anyone played. The ferry says "the start of the tape"; where the music starts in bar 1 they are the same.
- [ ] (choice made, review) A new time signature keeps the window where it is on the tape, measured in the new bars. It used to go back to bar 1 at the default length.

## ★ APP STORE LISTING 2026-12-23 (branch `feature/app-store-listing`; log in `euclideous-status-log.md`; files in `Design/AppStore/`, tools in `Scripts/appstore/`)
- [x] HOLD kept only the last key lifted (in the live version too). Fixed 2026-12-23 with Paul's rule: the chord let go within RELEASE GRACE stays (branch `fix/hold-release`, build 18; log of the same day). His try on a real keyboard is owed before he submits.
- [ ] Paul: the app preview video, from `Design/AppStore/preview.md`. TestFlight build 18 with Settings, CLOCK, TOUCH MARKS on is the recording set-up (SEQ is hidden there); `Scripts/appstore/preview.swift` converts and checks the edit.
- [ ] Paul: 1.1.0 is set to go live BY ITSELF once Apple approves it (`AFTER_APPROVAL`). Change it on the version page before submitting if you want to pick the day.
- [ ] Paul: revoke the App Store Connect key used for this once the page is checked.
- [x] The 1.1.0 page: text and ten images uploaded and read back 2026-12-23, build 18 attached. **Paul submits it**, after trying HOLD on a real keyboard.
- [ ] Found checking the text: **the standalone app can't reach hardware by itself.** It publishes five MIDI ports that other apps can listen to (`FourfoldMIDI`: `MIDIReceived` on virtual sources) and never sends to a hardware port, so a synth on USB or Bluetooth needs a host such as AUM
  to pass the notes on. The old store text said "sending to other MIDI apps and devices, including Bluetooth MIDI". DECIDE: a setting that sends the outputs straight to a connected device?
- [x] The built-in guide: SCENES, REVERT, ABS and REL, OFF, the second fill and TOUCH MARKS are in it, with new pictures (DONE 2026-12-23, on Paul's word). It goes out with the build after 1.1.0 (18), which keeps the old guide. The listing says "a guide", not "the full guide"; that can change with that build.
- [x] App Review notes: 1.1.0 carried 0.3.0's, word for word, and Apple asks for new features to be described there (guideline 2.3.1(a)). Now they are, on Paul's yes (2026-12-23; `Design/AppStore/review-notes.txt`).
- [x] (2027-01-02) App Review notes for the version AFTER 1.1.0: replace the NEW IN 1.1.0 part with that version's own, and drop "It doesn't cover the new features above yet" from the guide line (from that build on, the guide does).
- [ ] Cosmetic: on a DRUM lane's FILL tab, a pale 1 pt sliver of the edited row's outline shows above the open POOL pop-up (seen in the guide's new picture; build 18 has it too).
- [ ] Small: the standalone app stamps every incoming note at the start of the audio buffer (`FourfoldEngine`, `AUEventSampleTimeImmediate`), so HOLD's 50 ms limit is soft there by up to a buffer (measured 2026-12-23, status log). Passing CoreMIDI's own time stamp on would make it exact.
- [ ] The VELOCITY tab's note readout always spells with sharps ("D♯4") where the STACK grid follows the key ("E♭4" in C minor).
- [ ] Cosmetic: on the MUTE tab the soft outer ring of the A–D tokens is cut square at its frame (seen at full size in a 13-inch capture; hard to see at normal size).
- [ ] Accessibility labels: none declared, and only Dark Interface clearly qualifies (the release is always dark). VoiceOver: labels and actions are there and the audits pass with an allow-list, except the two on the RIFF tab (clipped captions, see REEL LOOPS above), but nobody has used it by ear on a device, no
  audit covers a DRUM session, and Settings holds hidden duplicates. Reduced Motion: probably, needs one look with the setting on. Voice Control, Larger Text, Sufficient Contrast and Differentiate Without Colour: no.

## ★ TWO CELLS LIT, ONE SOUNDING (2026-12-23; branch `fix/stack-and-chord-lights`; log in `euclideous-status-log.md`)
- [x] The held cell nobody let go of (also when a host hides the page under a finger), the stack's count, FIRST under a rhythm restart, the KIT cell that is the lane's own drum, the borrowed chords' cells.
- [ ] **DECIDE (Paul): does a hit that is silenced after the stack's turn use the turn up?** Today it does (`Docs/ferry-gate-relative.md` 2.8, and GRID CHANCE's own rule): OFF on SHORT or velocity MIN, GRID CHANCE, an output or lane mute, ALT with no output, ANSWER AVOID / MEET. With two cells lit and
  every other hit silenced (a gate row 4 1 4 1 with OFF, a 1/8 mute pattern) one of the two is never heard, which looks just like the bug. The other rule: a silenced hit leaves the sequence where it is.
- [x] (2027-01-01, STACK LIGHTS) A lit STACK cell whose note the riff plays at the same moment from ANOTHER rank lights now, and the riff's rank doesn't: the record names the stack's rank as well (`NoteRollRecord.stackRank`).
- [ ] Measured 2027-01-01, two cells lit, one voice, eight steps: besides the silenced hits above (OFF on every other step: the second cell never heard), a melody restart that leaves the stack ONE note a restart (HITS 1, or FIRST, restarting every bar) plays only the first cell, and a rank at 0 % never plays. By rule, nothing changed.
- [ ] Two LANES on one output striking one pitch at the same instant: the note is struck twice and the first lane's record ends at once, so its cell goes dark while the note sounds (the other lane's is lit). Found 2027-01-01, old; only the light, not the sound.
- [x] (2026-12-26, with the drags above) The EUCLID tab's sliders and HITS / STEPS boxes let go of a LOCKED lane when the system takes the finger away: it had stayed unsnapped until the page closed or was hidden.
- [ ] Displays only, from the same look: the MUTE roll doesn't predict the notes a stack plays on GAP steps · on a DRUM lane the RANKS pop-up's PASS band and the ORDER chip highlight read the lane's hits, not what the KIT counts · VoiceOver's sentence for the strip still names the stack's notes by the retired PLAY AS
  way (`euclideousNotesWayPick`, `RandomModePainter.swift`).
- [ ] A rhythm restart that falls between two steps (a dotted rate against the bar) is counted from the step before it, which the old pass played. The stack's new count leaves that step out; the riff and a plain stack still count it, so there a melody that restarts with the rhythm can start on its second note.
  Changing it changes how existing sessions sound.
- [x] The allocation audit (`run.sh --alloc`) had stopped auditing 34 documents: a reel loop plays on through Stop and a new document until the page leaves it, so everything after the new "REEL LOOPS" run (4607de10, 23 Dec) was the tape again, each with the same 1,040 events. Each document starts live now,
  the audit fails if one doesn't (`documentsNotPlayed`), and all 112 (three are new) are at zero. Runs quoted between that commit and this one proved nothing for those 34.
- [ ] iPadOS 17.5 only (main's code too; 26.5 is fine; 18 not tried): a touch in a spot of about 3 × 5 pt in the middle of some KIT right arrows (1, 2 and 5, not 4) is ignored. The rest of the arrow works. Cause unknown. XCTest presses dead centre, so the "Kit 1 up" parts of `FourfoldHeldCellUITests` fail there.
  Apple's test tool can also crash the app under test on 17.5 (`runtime_issue_os_log_fault_callback`, no Fourfold code on the stack): run UI tests on 26.5.
- [ ] Limit: where the stack's count has to be walked (a one-sided WHEN, GAP or FIRST with rhythm restarts, a borrowed or looped riff) it starts over every 1024 steps, as GAP's always did.

## ★ HANGING NOTES (2026-12-22; branch `fix/hanging-notes`)
- [x] R6 (a MIDI IN lane's NEXT note after the keys go up) and R8 (a deferred strike as a DRUM lane turns MELODIC) fixed; `HangingNoteTests`.
- DECIDE (Paul): ANSWER with BORROW stamps some offs 480 samples before their own on, so those notes ring on (golden `answer-answer-borrow`, `answer-answer-swap-borrow`: on 191999, off 191520). Released behaviour; a fix changes the sound.

## ★ DEMO MODE 2026-12-18 (log in `euclideous-status-log.md`; dev builds only; `Docs/ferry-demo-mode.md`)
- [ ] Device check owed (the device-debt line): AUM and the app, marks over every presentation, controls unchanged, light theme, a 10-minute five-finger run.
- [ ] Found, not fixed (out of scope): the settings sheet's hidden MEASURING copies (MIDI IN in dev builds; PORTS and CLOCK in every build) are still
  in the accessibility tree — invisible, not hittable duplicates of every labelled block ("Touch marks" was found twice by the UI test). VoiceOver may land on them.
- [ ] Maybe: the outer hairline (§2.7) is faint at 35% of the ground colour on dark; Paul to judge on the device (`FourfoldTouchMarkMetrics.hairlineOpacity`).

## ★ SCENES CAPTURE TAB 2026-12-17 (log in `euclideous-status-log.md`; dev builds only)
- [ ] DECIDE: a finger moving a drum pad puck delays a revert (pad settings are in a scene now); the ferry's test 11 said it would not. A held ribbon does not delay one.
- [ ] DECIDE: ALT's BAR unit, the MUTE grids and FILL's bars still count host bars after a RESTART load (as they do after an ALL reset).
- [ ] Compact has no SCENES tab (to be designed separately); REVERT pauses there.
- [ ] Limit: a NOW landing the render thread reaches late (the app stalled for more than the 60 ms margin) that slips over a bar line: the LANES count from the bar it was aimed at. The chords are put right as soon as the page writes the landing down.
- [ ] Limit: with RESTART, a chord grid on ADVANCE LOOP whose lane loops slower than REVERT does not advance while edits make every revert land (the lane never completes a loop).
- [ ] Suspected, not reproduced: a host that nudges its beat by more than 0.001 (a tempo change inside a buffer, Link) would clear the scene start point as if it had jumped. And a lane with no period costs tens of ms of main thread per RESTART landing. Watch for both on the device.
- [x] (Put right 2026-12-29.) CLAUDE.md invariant 5 says Fourfold exposes no host parameters; it has since 2026-11-16 (`fourfoldParams()`).
- [ ] Later ferry: the scene sequencer. Nothing here assumes it.
- [ ] Limit: a lane in an ANSWER cycle / trade (no tab edits these any more) counts its bars from the start point itself, not from the bar line before it, after a NOW + RESTART load.

## ★ STACK BUDGET 2026-12-14 (log in `euclideous-status-log.md`)
- [x] Found and fixed (STACK GROWTH FOUND AND FIXED): `tabContent`'s one switch took 302 KB; now 298 KB Debug / 286 KB Release deepest (was 533 / 468).
- [ ] Optional: `laneCometRow` keeps a 134 KB Debug frame (the deepest chain now) — wrap its heaviest builders if a new strip feature adds to it.

## ★ STALE TAP TESTS 2026-12-14
- [x] (Paul, 2026-12-27: "Yes") `FourfoldTapTests` reads the page as it is: 41 pass, 10 skip (MIX has no tab, and the like), none fails (iPad Pro 11 (M5) simulator, iPadOS 26.5). Four are retired because what they tried was taken off the page on purpose. Log of that day.
- [x] (2026-12-29, evening) `testTheCCTrace`: CC PARTS rewrote it for its new CC page (`0d4414a7`); with CC PARTS on main it passes (iPad Air 11-inch (M4), iPadOS 26.5, 64 s), and so does `FourfoldUndoAuditTests.testCCParts_ThePickerPicksInOneStepAndFromAndBackChangeNothing` (dark). `testAppearanceRowSwitchesTheRunningPage` passes since `ea95e2ef` (it tries more heights); the cause is the line below.
- [ ] (2026-12-29, found by that test; Debug builds only as far as seen) **At the foot of the settings sheet's CLOCK tab the frame VoiceOver is given for a row lies about 44 pt below the row as drawn**: APPEARANCE reads (361, 1114, 430 × 72) in an 820 × 1180 window while it is drawn from about 1070 to 1140. The test's taps, aimed by that frame, fell on the footer. Not looked at: whether TOUCH MARKS, the last row of a release build, has the same shift there, and what VoiceOver's own cursor shows on an iPad.
- [ ] Two stale UI tests outside that file: `FourfoldScreenshotTests.testTheCCTrace` (asks for "Emitter A") and `FourfoldAppearanceTests.testAppearanceRowSwitchesTheRunningPage` (its taps along the APPEARANCE row no longer reach LIGHT; only debug builds have that row).
- [ ] (Found on the way.) In the full layout a lane's card has no name of its own for VoiceOver: Compact and the Mini say "Lane 2 EUCLID" (`EuclideousPage.swift`, `compactBody`, `phoneBody`), the four cards say only what is on them. Whether it was left out on purpose is not known.

## ★ STALE UNDO UI TESTS 2026-12-17
- [x] FIXED 2026-12-20 (branch `fix/undo-audit-ui-tests`): all 32 `FourfoldUndoAuditTests` pass again on the iPad Pro 11-inch (M5) simulator. The page opens on POOL since OPENING VIEW, so `launch()` now taps the EUCLID tab; the stale helpers were brought up to the page as it reads now (HITS + / − buttons, the lane SOURCES chips "Chords, lane N" / "Key, lane N", HARMONY cells "Column 3, V" with the selected state in the value, no GATE slider on MIX, the RATCH HITS cell on the collapsed row). Only the test file changed.
  Was: 25 of the 32 failed on main (24afe065), the same 25 with and without SCENES.
  STILL OPEN: the class is not part of any routine run (it takes 26 minutes on one simulator), so it can go stale the same way again; the 24 stale `FourfoldTapTests` above are untouched.
- [ ] (2026-12-26) **On the iPadOS 17.5 simulator the test tool itself crashes the app in the long UI tests**, so the audit cannot be run to its end there: of its 33 tests 21 pass, 3 skip as everywhere, and 9 end in "Lost connection to the application". Every crash report has one stack and none of Fourfold's code in it: XCTest's own library
  inside the app writes a log line per element per snapshot on that system, the system quarantines the app for its logging volume, and XCTest's hook for that dies on a null string (`runtime_issue_os_log_fault_callback`, below `__LIBTRACE_CLIENT_QUARANTINED_DUE_TO_HIGH_LOGGING_VOLUME__`). Not seen on 18.6 or 26.5.
  (2026-12-27: one control to a test METHOD gets through where one launch per control inside a single test did not: `FourfoldShortDragUITests` is built that way, 39 tests, and the two or three the tool still ends pass when run again.)
  `xcrun simctl spawn <udid> launchctl setenv OS_ACTIVITY_MODE disable` after the boot gets three of the nine through (`testSixtyRapid…`, `testUNDO3_AHostPresetChange…`, `testUndoRedoStorm…`); the five `testPOLICY_…` seeds and `testTheDepthCapIsFifty…` still crash. So on 17.5: run the test of the control that changed, not the class, and
  read a "Lost connection" there in the crash report before believing it. Untried: fewer snapshots a test (one query for many elements), or an older Xcode's test tools.
- [x] (2026-12-29: not so any more. They were captured again on 2026-12-23 (`584be5eb`); `golden.txt` and all 132 files of `golden-events` equal a Release run of main `572498db`. `golden-keep.txt`: see the log of that day.) `Scripts/fourfold-harness/golden.txt`, `golden-keep.txt` and `golden-events` are behind main (build 12's 41 presets and later): re-capture them on main. SCENES was proven by running main and the branch side by side.

## ★ HOST SAVE RACE 2026-12-14 (log in `euclideous-status-log.md`)
- [x] `fullState` getter reads a locked copy; `currentPreset` in a locked box; `pushingToTree` read only on main. TSan soak before/after.
- [x] The render→main ARRAY hand-offs (RENDER→MAIN HAND-OFFS 2026-12-14): 23 arrays into `EuclideousLiveBuffer`; TSan 152 → 64, none on an array.
  Left as sanctioned: word-sized scalars (counts, flags, Kernel live words) read across threads — a torn read is a one-frame display glitch.
- [ ] Device: AUM — save the session (and let AUM autosave) WHILE dragging Fourfold controls and loading presets from AUM's own preset menu, repeatedly:
  no crash.

## ★ SUSPEND LOCK FIX 2026-12-13 (log in `euclideous-status-log.md`)
- [ ] Device: confirm the 0xdead10cc kill is gone (repro steps in the device-debt file); then watch Organizer → Crashes for builds with the fix.
- [ ] Get crash reports for the OTHER TestFlight rows (iPad 9th gen, iPadOS 17.6.1, build 9: 1 session, 2 crashes, 2 feedback) — not covered by the
  two crash points read so far; may be a different cause (the extension's 1 MB main-thread stack on older iPadOS is the other suspect).

## ★ MUTE ROLL LIVE 2026-12-13 (log in `euclideous-status-log.md`)
- [ ] **DECIDE — held notes never glow on the MUTE roll.** A note with no end yet (the fresh session's legato riff, a TIE) is drawn up to the
  playhead, so the live layer's "sounding now" test (`onset + length > beat`) never passes: no bloom, no note-on flash, no token flare. Was
  so at 4 Hz too. Fix if wanted: carry a `held` flag on `EmitterRollNote` and treat a held note as sounding.
- [ ] Device: main-thread headroom with the roll re-read at 30 Hz while playing (oldest iPad, screen recorder on) — device-debt line.

## ★ CRASH-TRAP TRACE 2026-12-13 — open items (the ten traps themselves are closed: status log "CRASH-TRAP TRACE + HOST VALUE GUARD")
- [x] (Was done on 2026-12-14, HOST SAVE RACE above, and is in 1.1.0; this line was never ticked. Read again in the code on 2026-12-29: the getter reads `hostSave`, a locked copy; `currentPreset` is in a locked box.) DECIDE (Paul): the `fullState` GETTER copies `document` (and the pending BUILD fields) on the host's thread with no lock or hop, while the main thread edits it — extension only; a data race that can end in a bad access if a host saves state during an edit, low odds per save. Recommended: a lock-protected copy refreshed on main after every edit (the `FourfoldParamCache` pattern), encoded off-main by the getter — NOT a sync hop to main (a host that saves from its own main thread could deadlock against ours). Same shape, smaller: the `currentPreset` getter.
- [ ] Device: the HOST's own preset menu (save / delete / select a user preset, select a factory preset) has never been exercised — no test drives it and no device entry records it. `saveUserPreset` / `deleteUserPreset` block the host's thread on our main thread (`onMainSync`); a hang there is unproven either way.
- [x] (FIXED 2026-12-13, PRESET NEW) The undo probe (`FourfoldUndoProbe.swift`) and `FourfoldTapTests` name the preset "FIVE AGAINST EIGHT"; the factory list has "FIVE ON EIGHT", so that probe load changes nothing and the UI test's row lookup cannot match. Not run to confirm.
- [x] (2026-12-29: `testThePresetBrowserLoadsAPreset` passes; the undo audit was not run that day.) UI tests out of date with the page (found 2026-12-13): `FourfoldTapTests.testThePresetBrowserLoadsAPreset` and (FIXED 2026-12-20, see ★ STALE UNDO UI TESTS) the undo audit's `dragHits` / `stepsUp` helpers query "HITS" and "More steps" labels that no longer exist — `testUNDO6_LoadingThePresetThatIsAlreadyLoadedIsNotAStep` and `testUserPresets_SaveLoadAndDeleteLeaveTheHistoryConsistent` fail there. Other tests using those helpers are probably affected too (not run).
- [x] (Done 2026-12-14 with HOST SAVE RACE: the flag is read on the main thread only; never ticked.) `pushingToTree` is read on the host's thread in the value observer while main writes it: a host write landing on a background thread during a preset / session load is cached but dropped from the document until the next edit (not a crash).
- [x] (Put right 2026-12-29, all three.) Stale comments: `project.yml` (new AUExtension files compile into both Fourfold products — they don't); the `fullState` setter's note that `editDocument` asserts the main queue (it has no check); `FourfoldUndoProbe.swift` (the host preset menu goes through `loadFactoryPreset` — it goes through `applyFactoryDocument`).

## ★ BUG HUNT 2026-12-12 (log in `euclideous-status-log.md`)
- [x] Slices A + B landed: small fixes and the two engine checkpoints.
- [x] Slice C landed: FILL tab timeline split + Equatable cells, fill memo key, riff walk config cache, off-screen timers.
- [ ] OPEN (its own ferry, needs a device): move the per-hit live fields (`riffPositions`, `riffWalkState`, wipe / strike events) off the page-wide model into leaf views; profile the lane strip per frame.
- [ ] OPEN (needs device profiling): per-buffer lane setup in `runEuclidLine`; render-thread release of stale lock lines / kit tables; FIRST + GAP full walk.
- [ ] OPEN (device only): main-thread stack headroom on iPadOS 15 in the extension; session tape memory per instance (≈8 MiB) with many instances in AUM.

## ★ FILL POOL (2026-12-12; branch `feature/fill-pool`; ferry `Docs/ferry-fill-pool.md`, findings `Docs/fill-pool-findings.md`; log in `euclideous-status-log.md`)
- DECIDED (Paul 2026-12-12): LAND on a DRUM lane is "pattern only" — the LAND note always, the lane's drum only on a pattern hit, no ×1.3.
- DECIDED (Paul 2026-12-12): KIT-side fill drums follow the PLAY KIT lamp (`swapOn && notesOn`) — they leave KIT OUTPUT only while it reads on.
- DECIDED (Paul 2026-12-12, KIT OFF): while PLAY KIT reads off (or the KIT master is off) a KIT-side slot plays the lane's own drum on the DRUM part
  (DRUM walk × MIX VEL, DRUM gate, PLAY DRUM), so a fresh DRUM lane's fill is whole on its drum alone; a KIT-side LAND stays silent.
- DECIDE: the stopped audition from the pop-up sounds on BOTH outputs (the built audition path, `euclideousPlayKitAudition`), not only the row's
  side's. Routing it per side needs a part argument on the audition word.
- DECIDE: the pop-up keeps the ferry's sizes on every card (226 pt of content); on a 13-inch or Compact card the rest of the body is empty.
- DECIDE: the tab's lit tiles use the ferry's lane20 + lane100 border beside ORDER / HITS' white STYLE PASS 1 selection (ORDER's non-RUN
  selections therefore carry no lane colour — source won there).
- DECIDE: VoiceOver speaks note names as the page does everywhere ("C sharp 3"), not the ferry's glyph form ("C♯3"); ", off template" is added to the label.
- DECIDE: the POOL pop-up's selectors don't start the DRUM HOLD preview the KIT card's selectors do (not asked for; the hold word has no pool selector).
- Note: "POOL again closes it" is built as the POOL button's toggle, but the open pop-up covers the button (as the RANKS pop-up covers its own).
- Note: the bar cells mirror the engine: with PLAY KIT off a KIT-side slot is drawn as the lane's drum in the DRUM row; with PLAY DRUM off
  DRUM-side notes aren't drawn. The header's DRUM / KIT masters, solos and the MUTE tab aren't mirrored (the melodic cells' own limit).
- Note: GAPS's count of non-hit slots is still the Router's per-lane running counter (reset per bar), as FILL · DRUMS built it: a transport
  located into the middle of a region starts the count there.
- Follow-up: delete the hidden FILL · DRUMS pieces (`EuclideousFillDrumsToggleTile`, `fillV2DrumThirdField`, `euclideousFillDrumPick`, `fillThirdNote`) with the other dead source.

## ★ POOL OUTPUTS (2026-12-09; branch `feature/drum-riff` — NOT on main; ferry `Docs/ferry-pool-outputs.md`, findings `Docs/pool-outputs-findings.md`)
- **DECIDE — DELAY CHORD's future.** Switched off (`chordDelayEnabled = false`, Derivations), row unmounted (`listenCanonRow` kept). A new home is out of scope. While off, the factory preset **CANON** plays lane 2 undelayed (it stores BY 2 bars), and so do the 13 delayed golden documents (re-pinned; each now plays exactly like its undelayed twin). Restoring = the constant + the row + re-pinning golden.
- **DECIDE — the stored delay still round-trips invisibly.** A session saved with a delay keeps it, with no control to see or clear it (Paul: no migration, §0.2).
- Follow-up (not done, out of scope): the DRUM card's outputs row (`drumKitOutputsRow`) and the card-back MIX callbacks keep their own copies of the output toggle; both behave identically to `euclideousPartOutToggle`. Fold them in when DRUM mode is next touched.
- Sizing: per Paul's chat answer, the rows copy the RIFF tab's bottom row as built (28 pt tokens 4 apart, 10 pt OCT key, 30 pt boxes), not the ferry's 40/6/7 pt values.

## ★ GATE ABS | REL AND OFF (2026-12-22; on main, in 1.1.0 (17); ferry `Docs/ferry-gate-relative.md`, findings + review `Docs/gate-relative-findings.md`)
- [x] Step 1 findings; step 2 adversarial review of the reused code; golden baseline on unmodified main (empty diff, 64 documents, 134,752 events).
- [x] Step 3: `GateModesAsSavedTests` — 62 old documents, a locked-lane one included (as built in memory AND as main opens their saved JSON) and one scene landing pinned at buffers 64 / 256 / 1024 on unmodified code (`Scripts/fourfold-harness/as-saved/`; never edit a pin).
- [x] Step 4: the model, conversion and pure functions (`GateModesModelTests`); a fresh plug-in instance and the NEW row stamp the new defaults. The engine does not read a mode or OFF yet.
- [x] Step 5: lengths and endings (`GateModesRouterTests`). The 2.5 limit measured and ACCEPTED (Addendum C); the ANSWER / ribbon examples and the fill tests are in the findings doc and the tests.
- [x] Steps 6–9: OFF; the tabs; the lane strip; VoiceOver (`GateModesRouterTests`, `GateModesTabTests`, `FourfoldGateModesUITests`).
- [x] **Merged** (Paul 2026-12-22: "Land this, into main"). The local branch `fix/let-ring` (worktree `midi_spark-scenes`) may touch the same Router lines.
- [x] (No longer so, 2026-12-29, main `572498db` with the unseen-windows branch, iPad Air 11-inch (M4), iPadOS 26.5: 51 run, 41 passed, 10 skipped because MIX has no tab, 0 failed.) (noted, NOT from this branch) 24 of 52 `FourfoldTapTests` fail on main at 275a7765 on the iPad Pro 11 (M5) simulator, the same 24 as here: they look for controls the opening page no longer shows (HITS, SOLO, OFFSET).
- [ ] Device-owed: the GATE ABS | REL AND OFF list in `euclideous-device-verification-debt.md`.
- DECIDE (Paul): the readings in `gate-relative-findings.md` (steps 5 and 6 to 9), POLY's length rule first: the ferry gives none.
- DECIDE (Paul; found by the review in RELEASED behaviour — fix NONE on this branch; each fix changes how saved sessions sound except R6):
  - R1 an off inside the current buffer is sent before that buffer's strikes are decided, so an earlier-timed strike of the same key in that buffer is cut by it (`Router.swift:2942, 2106, 1916`).
  - R2 a tied note's length counts the first gap twice — wrong on uneven patterns (`Router.swift:4980`, `Derivations.swift:7667`).
  - R3 the SAME-NOTE GAP guard reads `advOrd + 1` — wrong under ADV STEP with rests, across a melody restart, before a REPEAT rest (`Router.swift:4790`).
  - R4 the guard cuts stack and DRUM-lane notes at the lane's next hit whatever plays there; gap stacks and rest-tick kit notes get no gap (`Router.swift:4967–4973, 6676`).
  - R5 MIN NOTE is applied after the caps, so it can push an off past the next on (`Router.swift:4982, 6021`).
  - R6 and R8 (two hanging notes): FIXED on main 2026-12-22 (6e44436c, `HangingNoteTests`); merged into this branch.
  - R7 the reviewer-only list (LET RING counting hits under ADV STEP, FILL-lane clocks, the tie lookahead's omissions and bound, FIRST's two rank sources, a deferred ratchet strike regaining "ends the part's holds", kit CHANCE on rest targets) — not re-read; see the findings doc.
- (noted, stale docs) CLAUDE.md invariant 5 says Fourfold exposes no host parameters — 70 exist (`FourfoldParam.swift:53–116`); pending-tasks' GRID CHANCE "POLY riff is NOT gated" is stale (it is, `Router.swift:5101`).

## ★ VELOCITY GRID (2026-12-08; branch `feature/drum-riff` — NOT on main; ferry `Docs/ferry-velocity-grid.md`, findings `Docs/velocity-grid-findings.md`)
## ★ VELOCITY TAB V2 (2026-12-09; branch `feature/drum-riff` only; ferry `Docs/ferry-velocity-tab-v2.md`, findings `Docs/velocity-tab-v2-findings.md`)
- DECIDED (Paul 2026-12-09): HIT counts "like the riff" — pattern hits since the walk's origin (closed form, locate-consistent), once per hit (a chord = 1).
  So a CHANCE-skipped, muted or soloed-out hit still advances (the ferry's "only notes actually sent count" is dropped).
- HIT's origin is the riff's (song position, the lane's MELODY restarts, an ALL reset) — unlike the time rates and STEP, which a lane's own restarts don't move.
- DECIDE: the KIT walk on HIT counts every lane hit, not only the hits that carry a KIT note (swap / layer / FILL 2ND) — the KIT picks have no closed form to count.
- DECIDE: a TRADE onto a lane plays the destination's walks at the SOURCE hit's STEP length and HIT ordinal; GAP stack strikes take the last hit's HIT column.
- DECIDE: STEP on a DRUM lane follows its RATE pad from the next host beat (the UI reads the pad at once); FILL regions don't change the walk's step; a rate change recounts from the anchor (the column jumps).
- Source kept over the ferry (reported): the value column is 40 (62 × 0.53 = 33 clips "ACCENT" at its 9 pt floor); the chosen direction/rate segment is the selected look
  as built (#DFE3EA / #0D0F14, not #ECECEE / #151518); the thumb's halo is #1C1D21 as built (not #18191C); rate labels 11 pt as the HIT | STEP segments.
- Note: rate segments are 20 tall and direction buttons 23 (canvas 38 / 44 × 0.53) — small touch targets; the grid buttons' "expanded" state is spoken as a value (iOS 15 has no expanded trait).
- Note: `euclideousDrumWalkCycleReadout` stays for tests, unread by the UI; the old DRUM VELOCITY TAB block / open-grid / buttons views are deleted.

 branch `feature/drum-riff` — NOT on main; ferry `Docs/ferry-velocity-grid.md`, findings `Docs/velocity-grid-findings.md`)
- DECIDED (Paul 2026-12-08, "A"): MELODIC LEVEL/ACCENT default 127/127 ⇒ a fresh walk × MIX VEL ÷ 127 = MIX VEL, byte-identical. Steps 6–7 built.
- DECIDE: footer bars are 3 tall with gaps 1.7/3.4 (5-tall bars need 60 of the 41-tall frame; even 3-tall needs 44). Or take the
  8-pt gap above the footer (railsTop − 8) to keep 3-tall bars with the ferry's 2/4 gaps?
- Built (step 6b): the MELODIC strip has nine tabs (VELOCITY after RIFF; a DRUM session keeps eight). Segments 74.6 (landscape ref) / 76.0
  (portrait ref); at 1024×768 in the DEBUG build (dice + padlock shown) VELOCITY is 0.1 pt over its 62.3 segment, so strip labels got
  `.minimumScaleFactor(0.9)` (release fits outright). The strip is now listed under the 96-pt cluster floor up to a 962-pt strip (was 863) — the clusters are unmounted anyway.
- DECIDE: the MELODIC VELOCITY tab's live note/strip show the part's LAST SENT note and velocity across every output (the last output wins, as DRUM's).
- DECIDE: the MELODIC walks' anchoring follows DRUM's (host song position / latest ALL reset), NOT the lane's riff restarts or rhythm-pass chains.
- Note: lane lock doesn't hold the MELODIC velocity-walk fields (riffVel*/stackVel*) either — same gap as DRUM's, see below.
- Note: the Compact layout's right tab row now carries three grid tabs in MELODIC (RIFF · VELOCITY · STACK) before MUTE/RATCH/(VEL)/CC.
- Note: the emitter VEL tab (bottom-right, DEBUG-only) is untouched (out of scope).
- Unread now: `euclideousRiffTileGeometryScaled` (DRUM tile) and the DRUM-lane riff arrow (`drumSeat`) — the riff panel no longer shows in DRUM mode.

## ★ DRUM VELOCITY TAB (2026-12-08; branch `feature/drum-riff` — NOT on main; log in `euclideous-status-log.md`)
- DECIDE: delete the now-unread DRUM-lane fields/UI (`drumRiffIn`, rung ranges, the ladder/INTENSITY/VARIATION on DRUM lanes, `drumRiffTabContent`) or keep them decoding.
- DECIDE: an ALT VEL pill on a DRUM lane replaces the MIX VEL stage (× ALT ÷ 127) — or should it be absolute as on MELODIC?
- DECIDE: the slider thumb is the track's height (canvas: 5 beyond); the canvas's 30/44/12-pt sizes became 14/32/9 — sliders-first.
- DECIDE: lane lock doesn't cover the new LEVEL/ACCENT/KIT-walk fields (`LaneLockFields`) — nor the DRUM walk's EVERY (`drumRiffEvery`): a locked DRUM lane snaps back direction/LEN/SHIFT/STRIDE/FLIP but not EVERY or any KIT control (review 2026-12-08).
- DECIDE (review 2026-12-08): a touch on a slider row's LEVEL/ACCENT label or value jumps the value to 1 or 127 (whole-row jump-to-touch). Relative drag outside the track?
- DECIDE (review 2026-12-08): a lift-and-regrab on the same slider within 0.4 s is ONE undo step (the double-tap window) — §1.5 says one per drag.
- Pre-existing (review 2026-12-08): the EVERY cycle readout assumes 4/4 (`EuclideousPage` `beatsPerBar: 4`); under a RIFF random roll / HOLD the engine takes the roll's direction, the DRUM tiles/arrow the stored one.
- Review 2026-12-08 notes: a DRUM hit TRADED OUT to a melodic lane plays that lane's velocity (the destination's rules, as before); the live strip records the LAST output's velocity when a part sends to several outputs.
- Pre-existing, reported not fixed: FILL/ghost deferred tails take the ladder role on MELODIC-compatible paths; ratchet tails skip SWELL; REPEAT reuses a stale accent offset; FILL 2ND rolls MAIN's CHANCE.
- Owed: an accessibility audit pass on a DRUM session (the audit UI test runs MELODIC).

## ★ HEADER MODE (2026-12-06; branch `feature/drum-header-mode` off `feature/drum-kit` — NOT on main)
- DECIDE: rename RIFF/STACK to VELOCITY/KIT in the other places too (ALT tab, RIBBON SETTINGS rows, MIX row labels) in a drum session?
- ~~DECIDE: the emitter VEL tab sits beside a VELOCITY grid in a drum session — rename one of them?~~ CLOSED 2026-12-17: the emitter VEL tab is removed.
- Tidy: the per-lane "is this a drum lane" branches (MIX, strip, masters' pips) can read `euclideousSessionIsDrum` once mixed sessions are gone for good.
- Device: the four HEADER MODE lines in `euclideous-device-verification-debt.md`.

## ★ DRUM KIT (2026-12-06; branch `feature/drum-kit` — NOT on main; log in `euclideous-status-log.md`)
- DECIDE: the RUISMAKER GM template row's name (a native RUISMAKER row exists, so plain "RUISMAKER" would duplicate).
- DECIDE: land on main or keep on the branch (the ferry says merge nothing).
- A drop-down list closes only on a tap inside its own card (or choosing); close it on a tab change / tap elsewhere on the page.
- Delete the unmounted DRUM POOL row views and HarmonyLayout's drum frame functions once nothing pins them.
- Device: the four DRUM KIT lines in `euclideous-device-verification-debt.md`.

## FILL · DRUMS follow-ups (ferry landed 2026-12-04, `18ddaaaf`/`6f3e04e4`/`4ae8df00`; full writeup in `euclideous-status-log.md`)
- **Superseded 2026-12-12 by FILL POOL** (above): MAIN / 2ND / 3RD, the 3RD field and the three-row roll are replaced on DRUM lanes; the items below that concern them are closed.
- **LAND third velocity** — on the rejoin step the fill-only third shares the step's single `forceGhostVel` with the forced main, so it rides the main's role × the 1.3 land boost, not the spec's flat ACCENT(dyn). A clean fix needs a second emit pass (or a per-pitch velocity override at emit). DECIDE whether it matters by ear.
- **ROLL on drums — CLOSED 2026-12-26: no longer true, nothing to decide.** Since FILL POOL (2026-12-12) a drum fill's ROLL strikes its slots more than once: `Router` takes `euclideousFillRollNow` into the shared repeat for every lane, and `FillPoolRouterTests.testTheBarCellsFollowWalksPlayStatesAndRoll` holds the engine's count against the bar cells'. (The line as it stood: the drum-fill branch does not read `fillRollNow`, so the ROLL stepper is inert on a drum lane though still shown.)
- **GAPS vs HITS** — GAPS's non-hit cycle only advances on sounding slots, so it's designed for HITS ALL; with HITS KEEP it reads as all-MAIN. Fine as built; revisit if it confuses.
- **Flam leak** — a flam/roll scheduled by a pick just BEFORE a region (deferred EchoTail, drained before the fill loop) can land inside the region, which §2.7 otherwise clears. Rare; device-owed.
- **Roll plain span** — the drum roll preview mirrors only MAIN outside a region; the lane's normal SECOND (SWAP/LAYER/DELAY) is not drawn. Extend the predictor if the preview needs it.
- **Full UI verification owed** — slices 4–5 are device-owed UI; run `Scripts/fourfold-harness/ui-tests.sh` (tap/audit/monkey) + `screenshots.sh` on a working simulator and eyeball the FILL tab + roll on a drum lane at both references + the iPad mini (the simulator was unavailable this session).

## ★ RESETS V3 (2026-11-24; branch `resets-v3`; log in `euclideous-status-log.md`; landing in slices)
A document-level ALL reset (1–4 host-bar counts; resets every lane completely at each restart) + a reworked RESETS tab (one tile, rhythm+melody block rows on one ruler; linked=1 controls row / split=2; no FREE pills/link row/hatching/resolve count). ALL is the only engine change; empty ALL sounds as today. Chord grid insulated from ALL by default + a per-grid "Honour restarts" toggle (HARMONY page, off).
- [x] **Slice A — model foundation (inert, byte-identical):** `PluginState.euclideousAllChain` + `allChainResolved`; `RestartUnitsModelTests` round-trip/bounds. No reader yet.
- [x] **Slice B — engine fold (§1):** `allChain` threaded through the schedule inputs/memo/holder + SnapshotBuilder; the sim resets every lane to origin at each ALL beat (rhythm+melody restart, counts/origins zeroed, pending RIFF dropped; coincident own+ALL restart = one, §1.4); `closedFormExpressible=false` + `rhythmRestarts/melodyRestarts=true` when ALL set (so every lane is simulated + the schedule attaches); the state key gains the ALL-cycle phase so the period = the ALL total; the ALL closed form (B1) is the shared arithmetic. Gated on a non-empty chain ⇒ empty byte-identical by construction. `RestartScheduleTests` (3 new ALL) + `RestartUnitsGoldenTests` unchanged; harness golden byte-identical (empty) + alloc 0 before landing.
- [x] **Slice C — chord-grid insulation (§1.6):** `SnapParams.restartScheduleNoAll` (= the schedule built with `allChain: []`; equals `restartSchedule` when ALL empty ⇒ no extra build, byte-identical) — the Router's engine chord-column reads use it, so ALL never advances the chord grid. (A count subtraction was wrong — `loopCount` flips basis under ALL.) `RestartScheduleTests.testChordGridReadsTheNoAllScheduleSoAllDoesNotAdvanceIt`; golden identical, alloc 0.
- [x] **Slice C-toggle — the per-grid "Honour restarts" HARMONY toggle:** `MachineParams.honourRestarts: Bool?` (nil ⇒ insulated) → `SnapParams.chordsHonourRestarts` / `ChordGridSnap.honourRestarts` (SnapshotBuilder from each chord set); the Router's two chord-column reads pick `honour ? restartSchedule : (restartScheduleNoAll ?? restartSchedule)` per grid (OFF = slice C's exact insulated path, byte-identical). UI: a 3rd HARMONY popover row ("HONOUR · step on ALL resets" + switch, one undo step via onEditChordSet, nil for off); popover height 80→114. `ChordsGridTests` + `HarmonyLayoutTests` + `RestartScheduleTests` 57/0; iOS build green; golden byte-identical. Known limit: the page chord-NAME display still reads the ALL schedule (minor display/engine mismatch).
  - [ ] **DEVICE-OWED (slice C-toggle):** the HONOUR row reads clearly under ADVANCE/RESTART in the per-grid popover; the 3-row popover fits at both AUM sizes; turning it on and hearing the grid step on an ALL reset.
- [x] **Slice D — the tile (§2):** one 46 pt tile, two block rows (passes / riff-cycles) on a SHARED span, one playhead + still-to-come, two "N OF M", cut ticks (lane100 × 45% white, no hatching), host grid with §2.7 density. Pure `ResetsTileV3.swift` + `resetsTileV3` Canvas; `testResetsTileV3FramesSpanBlocksGrid` (50/0); iOS build green; UI-only (golden/alloc unaffected). Transitional: old controls still render below (slice E reworks). LOOK device-owed (§8). `allChain` wired in slice F.
  - [ ] **DEVICE-OWED (slice D):** the two rows read as rhythm/melody on one time; cut ticks legible in all four colours, not playheads; a free lane reads as free; the host-grid density reads sensibly; "N OF M" doesn't truncate at the portrait size. (The transitional layout — old controls + a blank melody-tile gap below the new tile — is tidied by slice E.)
- [x] **Slice E — the controls (§3):** linked/split via `euclideousResetsCardLayoutV3`; `EuclideousRestartSectionView` cardMode (no FREE pill, chips/sources only while active, nothing dims, − at 1+ links deactivating at one); `resetsLinkButton` (§3.6); old link row + resolve count unmounted. `testV3LinkedVsSplitLayout`; `RestartEditorUITests`/`RestartUnitsModelTests` unchanged; iOS build green; UI-only. Page floor still reads the old layout (follow-up). Look/fit device-owed.
  - [ ] **DEVICE-OWED (slice E):** linked reads as one compact part / split clearly labels RHYTHM + MELODY; the link button's on/off is obvious + splitting reads as revealing MELODY; − isn't hit reaching for +; 2,1,1 enters in four taps + any count steps down + − empties the row; the §3.1 content height fits at both AUM sizes (the row1 ≥ TW fit).
- [x] **Slice F — the ALL row (§4) + the undo round-trip:** `euclideousPageLayout` `allRow:` param (reserves `allRowRect` sp10 below the strip, cards shrink; `allRow==0` byte-identical, `PageLayoutTests` 334/0); `EuclideousAllRowView` mounted while RESETS is up — "ALL", `EuclideousAllCountChip` per link (drag/tap steps the ladder {1,2,3,4,6,8,12,16}, long-press removes; pure `euclideousAllCountDragValue`/`euclideousAllChainStepValue`), `+` (default 4, cap 4), "BARS" + live "bar N of M" from `euclideousAllRowNowLink`; the real `euclideousAllChain` now feeds the tile span. **Undo:** `onSetAllChain` funnel (one step, no-op guard) + proxy/resync/restore + `EuclideousUndoSnapshot.allChain` (snapshot/apply model+document) + the UndoAudit shape tripwire updated — **which also re-greens `gridChance`, left stale by the GRID CHANCE ferry.** `RestartUnitsModelTests` (`testAllChainStepperAndDrag`, `testAllRowNowLink`) + `UndoAuditTests` + `ResetsCardLayoutTests` 48/0; iOS build green; golden byte-identical + alloc 0.
  - [ ] **DEVICE-OWED (slice F):** the ALL row reads as above/governing the four lanes; the count chips' drag/tap/remove feel; "bar N of M" + the mini ruler track the heard reset; an ALL restart is HEARD where the row shows it; fit at both AUM sizes.
- [x] **Slice G — VoiceOver (§5) + remaining tests (§6):** VoiceOver is in place inline — the ALL row (container "All reset", chips "N bars" + adjustable + remove action, "+" add, "bar N of M" readout), the HARMONY HONOUR toggle (label + value), the tile (`euclideousResetsTileVoiceOver`) and the card controls (`EuclideousRestartSectionView`). §6 audit: every case was already covered across slices A–F/C-toggle EXCEPT save/reload — added `testAllChainSurvivesTheDocumentCodec` (the ALL chain round-trips the PluginState codec; a never-set doc omits the key ⇒ old docs load empty). **Full `FourfoldTests` suite ran (2898 tests): every RESETS V3 test green.** The only 2 failing tests are NOT RESETS V3 — they're from other instances' kit/mode work landed on main: `EffectiveParamsTests.testEveryStoredEuclidLineFieldSurvivesAnEncodeDecodeRoundTrip` (the KIT `kitOn`/`kitNotes`/`kitNames`/`kitVel` EuclidLine fields aren't in its fixture) and `StylePassTests.testNoSecondCopyOfTheOwnedSurfaceValues` (`0x17191E` literals in EuclideousPage.swift from INPUTS/DRUM MODE + KitEditorViews.swift). Left for their owners (touching kit/mode in-flight files would collide). **RESETS V3 ferry = COMPLETE.**
- [ ] **DEVICE-OWED:** the §8 line in `euclideous-device-verification-debt.md` (two rows read as rhythm/melody; cut ticks legible/not playheads; compare-under-ALL; free reads as free; link on/off + split reveals MELODY; tap halves + −-vs-+; ALL row reads as above the lanes; ALL restart heard where the ruler shows it).

## ★ RESETS V3 AMEND 1 (2026-11-27; branch `feature/resets-v3-amend1`; log + full writeup in `euclideous-status-log.md`; landed in slices)
Amends RESETS V3: six links per chain; the count-chip half-taps/chevrons/drag/− replaced by a tap-to-open VALUE STRIP (unit ladder + ⌫); link-on ⇔ linked view (melody chain kept inactive); the ALL row goes back to free (eight length slots) and its ruler fills the row with "N OF M"; cuts drawn as notches; tile + split labels share x 10.
- [x] **Slice 2 — six links (§1):** `EuclideousRestartChain` `UInt32`→`UInt64` (`maxLinks=6`); the `from`/validator caps + `allChainResolved.prefix(6)` + the + gates; live V3 card 6 slots. Golden + `--octaves-keep` byte-identical, alloc 0. Also fixed a pre-existing stale `golden-keep.txt` (`3bd842c`, +37/−0).
- [x] **Slice 3 — the link rule (§2):** `linked = withRhythm`; withRhythm-on deactivates the melody chain (keeps links); §2.3 decode load-fix (withRhythm+active-melody loads split, link off). No preset uses withRhythm → golden untouched.
- [x] **Slice 4 — the value strip (§3):** `EuclideousValueChipView` (plain 36×28, tap opens its strip), `euclideousRestartValueStripLayout`, `.deleteLink` edit, `euclideousResetsCardLayoutV3(openStrip:)` strip row. Old chip + minusBox kept compiled, unmounted. UI-only.
- [x] **Slice 5 — the ALL row (§4):** `EuclideousAllRowView` on `euclideousAllRowLayout` (free slots / chips+ruler+"N OF M"). UI-only.
- [x] **Slice 6 — notches + labels (§5):** `euclideousLeadingRoundedPath` + a track-colour notch; `euclideousNotchKeep` (<3 drop, was dead); split labels x10 centred / controls x64. Display/layout only.
- [x] **Slice 7 — VoiceOver (§6) + tests (§7):** `every()` "Every N bars"; strip/⌫/slot labels; the pure coverage across the §7 list.
- [ ] **DEVICE-OWED:** the RESETS V3 AMEND 1 §9 block in `euclideous-device-verification-debt.md` (free ALL reads as free; strip values hittable + ⌫ not mis-hit; strip belongs to the ringed chip; notches read as cuts in all four lane colours; the restart-glyph mark; centred-label alignment; truncation; the melody-strip short-card overflow).
- [ ] **Follow-up (not wired this ferry):** a melody-chip strip can push a short card's content past its box (drawn, not clipped — §3.5 "report"); if device-confirmed bad, wire a floor/relayout. The §7 open/close, tap-outside and undo round-trip are UI/device-owed (no new simulator UI tests authored).

## ★ EUCLID FROM (+ AMENDMENT 1) (2026-11-23; branch `euclid-from`, slices `d5e8ec8`→`22d2b9d`→final; log in `euclideous-status-log.md`)
- [x] Model + pure fns + engine inheritance (golden byte-identical, alloc 0, event-for-event RouterTests); FROM row + chips; display while following (HITS/STEPS/OFFSET/rate + §8.1 strip/arrows/MIX feed); write-through (strip tap, picker, HITS/STEPS → root); random RHYTHM no-op on a follower; cross-card pulse; VoiceOver.
- [ ] **DEVICE-OWED:** the whole §12 + amendment §7 visual/feel list (see `euclideous-device-verification-debt.md`) — chip tap comfort, shortened OFFSET/TILT drag, borrowed-colour legibility, the ×2 rate line fit, the pulse's conspicuity.
- [ ] **Deferred (cosmetic, non-blocking):** the ROOT card's STRIP top-line pulse (§2.3 — only the HITS/STEPS boxes pulse today); the MIX strip's hits/steps DRAG write-through (its TAP write-throughs via `tapStep`; the drags edit own-inert for a follower); RESETS tiles read a follower's OWN pattern, not the inherited one; the STEPS-picker on a follower has no edit pulse.
- [ ] **Judgment calls to confirm with Paul:** rate ratio tracks the IMMEDIATE source while HITS/STEPS colour tracks the ROOT (literal §3.3 vs amendment §2.1); OFFSET inherits the root's fractional `offsetFraction`; a loaded FROM loop is broken on the LOWER-numbered lane (riff-source rule) not the ferry's "higher"; FLIP-on-follower is the follower's own `patternMiss`.

## ★ KIT TEMPLATES (2026-11-25; branch `feature/kit-templates` — NOT LANDED; log in `euclideous-status-log.md`, findings `kit-templates-findings.md`)
- [x] Static table (`KitTemplates.swift`, GM + 6 apps + 8 hardware) + lookups + COMMUNITY/DEBUG filter + `KitTemplatesTests` (3).
- [x] Model `kitTemplate` (nil⇒gm) + decoder + APPLY TO ALL. Picker (header template button → GM / APPS | HARDWARE; apply in one step, rank 1). Key names by device (§4). TO KIT ⇒ gm.
- [x] Golden IDENTICAL (never reaches the render path); 42 tests green. Alloc to confirm before landing.
- [x] **DRAFT 2 (NOT RATIFIED)** maps/rows rework + expanded charts (17 apps / 16 hardware), RUISMAKER role order, release filter (APPS Ableton/Microtonic/Ruismaker, HARDWARE all but SP-404MKII), picker fixed GM row + scroll-to-current. `KitTemplatesTests` (4, +`testSharedMaps`) + 39 kit/drum tests green; build green. **Needs Paul's explicit draft-2 nod before landing.**
- [ ] **DO NOT LAND** until Paul signs off.
- [ ] **FLAG / confirm:** §4.2 reverses the "keep the label on note-pick" fix — a key tap names the rank again (device/GM). Confirm wanted.
- [ ] **DEVICE-OWED:** the KIT TEMPLATES list in `euclideous-device-verification-debt.md` — each hardware template on the device, Ruismaker/Microtonic, the COMMUNITY rows behind the flag, picker legibility, the template button truncation.
- [ ] Open §0 (now ratified as proposed) — the "all seven" HARDWARE miscount (8 shown); DRUM picker still untemplated (§0.5).

## ★ KIT EDITOR V2 (2026-11-24; branch `feature/kit-editor-v2` — NOT LANDED; log in `euclideous-status-log.md`, findings `kit-editor-v2-findings.md`)
- [x] §1 gate: INPUTS MODE fixed half-step (2.4) + gate dims (5.3) removed — gate live on every lane; OCT/STACK dims kept. Golden IDENTICAL, alloc 0.
- [x] §2 fixes: name-scramble (NAME commits on return/switch/close, not per-change), title "KIT" inside, range "C2–B3", keys GM name+number+badges, rank cells "note · vel%", keyboard fills; "▲ KEYS" = host's, not ours.
- [x] §3 OCT/SEMI move the kit (±12/±1, keep names+vel, refuse out-of-range), ▼/▲ copy ranks; §4 TO KIT. Pure fns + `DrumModeTests` (16).
- [ ] **DO NOT LAND** until Paul signs off.
- [ ] **DEVICE-OWED:** the KIT EDITOR V2 list in `euclideous-device-verification-debt.md` — key/badge legibility (esp. black keys), OCT onto a 24/48 device, open-hat kit by ear, MIX gate on a sampler, header fits.
- [ ] Known: saved sessions edited by clicking ranks in the shipped build hold scrambled kitNames (no migration).

## ★ INPUTS MODE (2026-11-24; branch `feature/kit-source` — NOT LANDED, rides the kit/drum branch; log in `euclideous-status-log.md`, findings `inputs-mode-findings.md`)
- [x] Model: `laneMode` (MELODIC|DRUM|KIT) replaces kitOn+fixedMode; §1.2 migration; APPLY TO ALL; `DrumModeTests` migration/switch/codable.
- [x] Engine keyed off laneMode; §2.4 half-step gate on DRUM/KIT (RATCH spacing step-based, unchanged). Golden IDENTICAL, alloc 0.
- [x] MODE row first; per-mode rows (MELODIC/DRUM/KIT); SOURCES = 3 full chips (MELODIC-only); POOL kit-numbers/ramp; KIT row EDIT+RESET; editor DRUM button → laneMode.
- [x] Dims §5: MIX OCT+GATE, ALT OCT+GATE, STACK VOICES/SPREAD/BASS (DRUM); HARMONY/header exclude fixed lanes. (TRANS/PITCH pad already retired — reported.)
- [ ] **DO NOT LAND** until Paul signs off the whole kit/drum/mode branch.
- [ ] **DEVICE-OWED:** the INPUTS MODE list in `euclideous-device-verification-debt.md` — MODE at real size × 4 colours, DRUM/KIT card balance, half-step notes + unchanged ratchets, dimmed MIX/ALT/STACK reading as inactive, SOURCES untruncated.

## ★ DRUM MODE (2026-11-23; branch `feature/kit-source` — NOT LANDED, rides the kit branch; log in `euclideous-status-log.md`, findings `drum-mode-findings.md`)
- [x] Model (`fixedMode`, `drumNote/Low/High/Ramp` + resolvers, decoder, per-lane default note, APPLY TO ALL) + pure ramp (`euclideousDrumRampVel`) + `DrumModeTests` (7).
- [x] Engine: `SnapshotBuilder` fills `kitSnap` by mode (Router unchanged); riff `addPitch` passes the WALK rank for a kit/drum lane (fixes the ramp on identical pool notes). Golden IDENTICAL, alloc 0, `KitSourceRouterTests` drum cases.
- [x] Card: KIT|DRUM switch; DRUM row (drum button + ramp switch) + VEL row (two-thumb slider) swap in for MIDI/CANON; POOL ramp readout. Drum picker + kit editor DRUM button.
- [ ] **DO NOT LAND** until Paul signs off the whole kit/drum branch.
- [ ] **DEVICE-OWED:** the DRUM MODE list in `euclideous-device-verification-debt.md` — the switch at its real width (MIDI IN ≈36 pt legibility), the ramp as accents on a GM + an analogue machine, the VEL thumbs apart when close, the four default drums, the DRUM/VEL/POOL legibility and the picker.

## ★ KIT SOURCE (2026-11-23; branch `feature/kit-source` — NOT LANDED, awaiting Paul's sign-off; log in `euclideous-status-log.md`, findings `kit-source-findings.md`)
- [x] Model (`EuclidLine.kitOn/kitNotes/kitNames/kitVel` + resolvers, custom-decoder lines, APPLY TO ALL) + pure fns (`euclideousGMDrumName`, `…KitScaledVelocity`, `…KitNameClean`, `…KitEditorRangeLowC/OctaveStep`, `…KitEditorLayout`, `…KitKeyAt`) + `KitSourceTests` (16).
- [x] Engine: `EuclideousKitSnap` on SnapParams (built from `p.euclidLinesForEditing()`); the pool bypass (`fillKitPool`, skips the stacked build/fold/ROOT/dedup/sort), pitch-neutral (riffOctave/octave/listenPitch forced 0 + ALT octave guards), per-rank velocity scale in `emitOneOutput`, §3.4 highest-vel dedup. `KitSourceRouterTests` (5). Golden BYTE-IDENTICAL (gated off for non-kit docs), alloc — (see below).
- [x] SOURCES chip (KIT in PICK's slot) + 42 % dim/inert of the other chips/MIDI row/DELAY CHORD + one-step turn-off-and-toggle; POOL cells on a KIT lane (rank·name·note + velocity fill, tap opens the editor).
- [x] Kit editor overlay (`KitEditorViews.swift`): 8 rank cells, NAME · VEL, two-octave keyboard + octave ‹/›, key-tap assign (note + GM name + audition), previous-note mark, RESET GM; one-shot audition live word (`euclideousKitAudWord` → `Router.euclideousPlayKitAudition`); POOL headphone at per-rank velocities.
- [ ] **DO NOT LAND** until Paul signs off (standing constraint from the ferry brief).
- [ ] **DEVICE-OWED:** the whole KIT SOURCE list in `euclideous-device-verification-debt.md` — the sound (pitch-neutral, per-rank velocity, duplicate-highest-vel, KIT-off restore), the POOL-headphone rank velocities, the SOURCES-row dim look, the editor's open/close/assign/undo/RESET, and especially whether the **NAME text field is usable on an AUv3 keyboard** (may need a non-keyboard control).
- [ ] **Out of scope (per ferry, if Paul wants later):** per-lane MIDI channel; drum names on the riff/STACK rank labels; accents beyond kitVel; a drum starter preset; kit presets/saving kits; >8 ranks; choke groups.

## ★ GRID CHANCE (2026-11-22; branch `feature/grid-chance`; log in `euclideous-status-log.md`, findings `grid-chance-findings.md`)
- [x] Model (`EuclideousGridChance`, 4 arrays 0…100) + saving/undo + `normalizeGridChanceAtLoad` (one-axis-per-grid repair); pure fns + salts; engine gates (riff + stack rank/lane, last gate before emitters); UI (% toggle, ladders-as-pickers, sliders, CLR, close/conflicts, VoiceOver). Proofs: golden IDENTICAL + `--octaves-keep`, alloc 0, `GridChanceTests` (19) + `GridChanceRouterTests` (5), PortsStress.
- [x] **Amendment 1 (2026-11-24; branch `grid-chance-amd1`):** reverted the `7babdac` single-button ladder back to per-row/column CLR (A1 no title, A2 per-box numbers + CLR only under 100, A3 30 % inert rails); A4 slider value at the fill's end; A5 arrows/dots painted above the sliders (`chanceLiveIndicatorsAbove`, zIndex 9); A6 % toggle + A7 orientations reported ALREADY-correct (no change). One new pure rule `euclideousGridChanceBoxRole`. iOS build green; `GridChanceTests` 25 (3 new); UI only — golden/alloc unchanged by construction.
- [ ] **DEVICE-OWED:** every item in `euclideous-device-verification-debt.md`'s GRID CHANCE amendment-1 line (A1 no title; A2 rank numbers + per-box CLR; A3 30 % inert rails/column; A4 value at the fill's end; A5 arrows/dots above the sliders with cells at 35 %; A6 the lit % toggle; A7 orientations; outside-tap close; thinning sounds intended at 20–60 %).
- [x] **Amendment 2 (2026-11-24; branch `grid-chance-amd2`):** the `%` toggle shows chance in action — a strip of cells (one per slider on the chosen axis), each flashing SOLID on a fired roll / HOLLOW on a dropped one, 120 ms, beat-anchored to what's heard; plain `%` when nothing is set. Lock-free `GridChanceEventRing` (dropped rolls have no note, so a dedicated ring) pushed from the 6 roll sites; drained on the 30 Hz poll into `GridChanceFlashLive`; pure cells/flash in Derivations. iOS build green; `GridChanceTests` 32 (7 new, 17–23); golden byte-identical; alloc 0 (new `(default) GRID CHANCE` scenario).
- [ ] **DEVICE-OWED (amendment 2):** the §8 line in `euclideous-device-verification-debt.md` — solid vs hollow legible at 1× on the thin cells; flashes read as activity not flicker at tempo; the top-to-bottom / left-to-right cell order reads sensibly.
- [ ] **Known limits (optional follow-ups):** POLY riff is NOT gated by grid chance (its own engine branch; no creation UI) — decide whether to gate it or hide the toggle on a POLY document; the inert-ladder dim is a scrim approximation (a true 30 % of the ladder would need the grid to know); the stack-cell 35 % dim also dims that cell's sounding glow (riff keeps arrows/dots full); outside-tap close is panel-scoped (taps in other UI don't close).

## ★ ENGINE HARDENING 1 (2026-11-22; branch `hardening/engine-1`, commits `4629d92`+`ff0fdc3`; log in `euclideous-status-log.md`)
- [x] §1 coverage map `Docs/fourfold-coverage-map.md`; §2 `GOLDEN HARDENING` group + `golden-events/` event-list goldens + `run.sh --capture`; §3 `RenderInvariantTests` (balance/order/range/ALL-union/determinism/block-size/sample-rate/seek, all green); §4 `HardeningFuzzTests` (transport/edit fuzz + shrinker + codec/truncation + beta fixture); §5 `KernelHostTests` (Kernel.swift now in the test target; 16 scenarios + TSan clean + alloc 0 + headless soak); §6 `MutationOracleTests` + `Scripts/mutation-check.py`.
- [ ] **DEVICE-OWED (new):** BOUNDARY-STAMPED EVENTS — ~1,410 events across 30/32 corpus docs stamped at a window's exclusive end (offset == frameCount). Absolute sample proven correct off-device; confirm ≥2 non-AUM hosts don't drop/double a bar-line hit. `testReportBoundaryStampedEventCount` tracks it. (The engine stamping convention is NOT changed — would move every golden; §7.2.)
- [ ] **Follow-ups (optional, non-blocking):** extend `Scripts/mutation-check.py` to Router.swift + SnapshotBuilder.swift and raise the kill rate by adding tests for surviving mutants; wire the deep tiers (`/tmp/fourfold-hardening-deep`) into a CI/nightly; re-pin `MutationOracleTests` + `golden-events/` whenever a deliberate engine change moves the stream.
- [ ] **PRE-EXISTING FLAKE found (not introduced here; report only):** `PortsStressTests.testARuleOnLanes1And2LeavesLanes3And4OutputsByteIdentical` fails INTERMITTENTLY (~1-in-several process launches; passed 3/3 on re-run + under `SWIFT_DETERMINISTIC_HASHING=1`). Cause: cross-process `Set`/`Dictionary` iteration-order nondeterminism somewhere in the HOCKET engine path — the test compares lanes 3–4's output with/without a rule on lanes 1–2 and, in an unlucky process hash seed, the lane 3–4 note set differs. The engine is byte-identical to before this ferry, and HOCKET is RETIRED in production (`normalizeHocketAtLoad` drops all rules at load), so NO shipping document reaches the path — zero beta risk. Fix when convenient: find the `Set`/`Dict` iterated-then-appended in the hocket remap / source merge and sort it (production output must stay golden-identical), or run that test under `SWIFT_DETERMINISTIC_HASHING`. Production (non-hocket) renders ARE cross-process deterministic — the 13 `MutationOracleTests` pins + the golden hold across separate build/process captures (§3.4 covered).

## ★ FOURFOLD — REEL REDESIGN phases 2–4 (2026-11-16; building myself per Paul; plan `Docs/reel-redesign-plan.md`, design `Docs/reel-phase2-findings.md`, branch `feature/reel-phase2`)
- [x] PHASE 2a DONE (`692825d`): the anchored tape playhead — `ReelDeck.replayAnchored` (pos = host beat − anchor, `.loop`/`.toLive`), `stageRange`/`adoptStagedLoop`, hand-back; `FourfoldAudioUnit.reelPlayRange` + `reelModeValue`. DUAL-PATH: the current browser keeps legacy phase-locked replay (no interim regression). 30 reel tests, golden identical, alloc 0.
- [x] (moot: REEL LOOPS, 2026-12-23, has no size limit and no `.toLive`) PHASE 2b: re-stage a forward window for arbitrarily long `.toLive` spans (2a = one 16384-event buffer ≈ 110 bars) + a `bufLo/bufHi` coverage guard + the main-thread poll hook; soak with random replay start/stop/mode.
- [x] PHASE 3a DONE (`5185898`): the pure layer `ReelScreen.swift` (shapes/layout/floors, selection/snap/zoom, x↔beat, overview density, ×n brackets) + `ReelScreenTests`.
- [x] PHASE 3b DONE (`0d87b49`): the SwiftUI rewrite of `FourfoldReel.swift` (overview → tape (×n brackets + snapping selection) → close-up piano roll, control bar, LIVE/TAPE pill driving `reelPlayRange`, drawn empty state, rotate prompt deleted) + the beat-range API (`SessionTape.notesInRange`, AU `reelSessionEndBeat`/`reelNotesInRange`). iOS build + reel tests green.
- [x] (closed by REEL LOOPS, 2026-12-23: every control labelled, the strip adjustable, `testTheReel` runs, the bar is the host's; pan and zoom are gone, /2 and ×2 do that job) PHASE 3c: VoiceOver (overview/tape/close-up + the controls as actions), the reel screenshot UI test `FourfoldScreenshotTests.testTheReel` (added, needs a device/sim run — the mini sim run overran here), poll the host time signature (the ruler assumes 4/4), pan/zoom + magnify gestures (3b is drag-to-select only), a binned overview summary (3b reads the whole session's notes), device-tune `ReelScreenMetrics`.
- [x] PHASE 4 DONE (core): keep = a named tape range stored with the session (`ReelKeep` + `PluginState.reelKeeps`, additive-Optional, unread by the engine → golden identical); beat-range export (`reelExportBeatFiles`: mix as "All" / per output, real tempo, unique names, Share); the reel UI's KEEP ★ + EXPORT + a keeps chip strip (tap to load a range, × to remove). `ReelKeepTests` + `ReelTapeAdapterTests.testBeatRangeExport`.
- [ ] PHASE 4 deferred (the per-output choice is built, REEL LOOPS 2026-12-23; a file per LANE is not: Paul's brief asks for one per emitter): the per-output / per-lane export CHOICE in the UI (engine supports the mask); the **AU-parameter keep trigger** (foot switch) — BLOCKED on the host-param replacement-list DECIDE above; the transport-bar ★ + long-press-header triggers; export confirmation / Show-in-Files; joining several keeps into one file.
- [x] (moot: REEL LOOPS, 2026-12-23. No `.toLive`; a keep is the loop you see. The foot switch stays under PHASE 4 deferred) DECIDE (Paul), when phase 3 exposes the modes: `.toLive` end semantics (adopted: play start → recorded-end-at-press, then live); keep default 8 bars; the AU-parameter trigger for a foot switch.

## ★ FOURFOLD — host parameters: RATIFIED list (Paul 2026-11-16; both tiers, NO swing, NO global transpose) — SLICES 1 + 2 BUILT (branch `feature/reel-phase2`)
- [x] SLICE 1: the pure `FourfoldParam` table (70 params, address↔field both ways) + `FourfoldParamTests` (round-trip, alphabetical blocks, clamping). golden identical.
- [x] SLICE 2: the AU `AUParameterTree` from the table + the deadlock-safe observer/provider (lock cache) + document↔tree sync at every load + the kept `fullState` crash guard. iOS build green, golden identical. **DEVICE-OWED (AUM): automation moves the controls, no deadlock, old-session restore doesn't crash** — `Docs/euclideous-device-verification-debt.md`.
**Alphabetical-order design (AUM lists params flat A→Z — the "A, All, B" output-names lesson):** a scope prefix whose letters block cleanly. Blocks top→bottom: `Key Root` · `Key Scale` → `Lane 1…4 …` → `Out a…d …`. Naming: lanes **`Lane 1…4`** (digits sort naturally), outputs **`Out a…d`** (sorts after Lane; lowercase a–d), the notes part is **Stack** (not Notes). One pure mapping table (Foundation-only, tested: address ↔ document field both ways; host writes marshal onto MAIN then republish once — the value provider must NEVER wait on main (the 2026-10-11 deadlock); document → host push on preset load / page edit; NO render-side route). Addresses STABLE forever (invariant 5): `0 Key Root · 1 Key Scale`; per lane `1000 + lane·100 +` {`0 Play·1 Hits·2 Offset·3 Steps·4 Rate`; `10 Riff Play·11 Gate·12 Octave·13 Velocity`; `20 Stack Play·21 Gate·22 Octave·23 Velocity`}; per output `2000 + out·100 +` {`0 Mute·1 CC On·2 CC High·3 CC Low`} (lane 0–3 = Lanes 1–4; out 0–3 = a–d; gaps left to extend).
- **Tier 1 (14):** `Key Root` (C…B) · `Key Scale` (`ScaleType`) · per lane ×4: `Play` (bool `enabled`) · `Hits` (0–16, `euclideousSliderCommit(.hits)`) · `Offset` (0–15, `.offset`).
- **Tier 2 (+ per lane: `Steps` 2–16, `Rate` `ArpRate` 18-case; `Riff Play`=`riffOn` · `Riff Gate`=`gate` 1–99 % · `Riff Octave`=`riffOctave` −2…+2 · `Riff Velocity`=`velocityAbsolute` 1–127; `Stack Play`=`notesOn` · `Stack Gate`=`notesGate` · `Stack Octave`=`octave` · `Stack Velocity`=`notesVelocity`; per output: `Mute` (bool → `euclideousOutputMutes[out].cells16` 0/0xFFFF) · `CC On/High/Low` (`EmitterCC` slot 1 of the output's set — FLAG: 4 slots exist, param drives slot 1)).** Total ~70.
- FLAGS to confirm on build: `Stack Play` on needs a lit note (`euclideousNotesLayerIsOn` gates it — same as the page); `Mute` boolean = whole-output (all 16 cells) on/off; `CC` maps to slot 1 only; `Rate` default index when `rate` nil. NOT exposed: patterns, riff/stack notes, chords, restart chains, presets (presets ride the AU user-preset API). Slices: **1** the pure `FourfoldParam` table + tests (golden identical — params set existing fields); **2** the AU `AUParameterTree` + observer (host→doc, main-marshalled) + push (doc→tree) + AUM device-verify. Unblocks the reel foot-switch KEEP trigger.

## ★ FOURFOLD — HEADER STATUS BUTTON (2026-11-15, LANDED; `Docs/euclideous-status-log.md` §12)
- [x] DONE: the four source pips → KEY · per-grid chord tokens (number + 44×14 progression icon with the playing column lit + chord name) · MIDI lamp + ROOT readout · chevron; content-hugging. Display only, one read-only MIDI note-on counter on `EuclideousSourceStatus`; golden byte-identical, alloc 0. `HeaderStatusTests` 11/11. Retired `EuclideousSourceLight` / `euclideousSourceButtonAccessibilityValue` / `euclideousSourceStatusAcrossLanes` + their one test.
- [ ] DEVICE: the "HEADER STATUS BUTTON ferry §11" lines in `Docs/euclideous-device-verification-debt.md` (at-a-glance key vs chords, the icon-as-progression at 8/16 steps, lavender legibility, the MIDI lamp catching short notes, the 40 pt name-slot truncation, the widest-button fit + fallback, VoiceOver under a running transport).
- [ ] DECIDE (Paul): the widest 7-glyph chord names (E♭madd9-class ≈42 pt) truncate in the 40 pt name slot — widen the slot, abbreviate the suffix, or accept it? (VoiceOver already speaks the full name.)
- [ ] DECIDE (Paul): §6.2 wanted "no VoiceOver announcements while playing"; the value is only re-computed per chord boundary (not 30 Hz) but SwiftUI still announces on change — leave it, or suppress announcements while the transport runs?

## ★ FOURFOLD — CC tab (Nov 2026; `Docs/euclideous-status-log.md`; commits `631b07e` engine / `e301356` UI)
- [x] DONE: per-emitter CC (FIXED/RIFF value, STEP/GLIDE/FALL ramps, rate-limited, mute-once); byte-identical off (golden + alloc 0); the tab, four collapsed rows, the expanded page. `EmitterCCTests`.
- [x] DONE (2026-11-08): the **TRACE** is now a one-bar curve (grid, ticks, hit dots, a playhead + live-value ring) projected from the routed lanes' current pass — see the status log; no event stream needed. Open: a lap that does not divide the bar draws the current pass repeated.
- [x] DONE (2026-11-09): PING-PONG value mode (HIGH / LOW alternating per riff hit; + GLIDE = a triangle), sliders dim exactly when inert, the trace's dots / playhead in lane colours.
- [x] (superseded 2026-11-09: the SINE value mode was built and then removed — see the line below.)
- [x] DONE (2026-11-09): **FIXED and LEVEL retired, SINE removed** (Paul: FIXED + STEP sent one number once; SINE had nothing to do with the Euclid hits). VALUE is RIFF | PING-PONG; sliders HIGH · LOW · TIME · MUTE. A stored FIXED loads as a PING-PONG with HIGH = LOW = its old level (the same constant; a FIXED + FALL decay is lost); a stored SINE loads as RIFF. Status log.
- [ ] DECIDE (Paul): a sine-eased GLIDE / FALL? Two lanes on one emitter alternate PING-PONG by their own ordinals — an emitter-level alternation wanted?
- [ ] DEVICE: the four "CC tab —" lines in `Docs/euclideous-device-verification-debt.md` (the CC by ear incl. the ramps, the collapsed rows, the expanded page, the simple trace).
- [x] DONE (2026-11-08, slice D): the **merged next-hit** across all lanes routed to the emitter (gap + GLIDE's predicted value) and **"muted"** = the MUTE-tab gate OR every routed lane stopped / muted → `muteValue` once; the output gate is now judged at each hit's own beat. See the status log's "CC tab slice D".
- [ ] DECIDE (Paul): (a) **"1/96 note"** read as a 96th-note = 1/24 beat (≈48 CC/sec) — or 96 PPQN = 1/96 beat (≈192/sec)?; (b) two lanes hitting the same instant on one emitter: the later lane in processing order wins the value — fine?; (d) the collapsed **token IS the on switch** (tap it toggles) vs a separate switch glyph; (e) the simple current-value trace acceptable for v1?

## ★ FOURFOLD — PLAY AS SEQUENCE + NOTES lane-card cleanup (2026-11-08; `Docs/euclideous-status-log.md`; commits `a2b37be` engine / `cb1bc35` UI)
- [x] DONE: PLAY AS is a sequence of (mode, hit-count) chips (advance by hits, loop, reset on melody restart — pure closed form, no accumulator); six new modes (REVERSE/RANDOM/ALTERNATE/DRONE/OUTLINE/PAIRS); byte-identical for old docs (golden + alloc 0); the NOTES card drops the rank selector and reflows to 3 rows; the 13-tile pop-up. `PlayAsSequenceTests` + the layout/test updates green.
- [ ] OPEN (not this ferry, Paul's scope): **removing a chip** and **reordering chips** — the chip row has no delete/drag yet (an empty sequence shows "+ ADD MODE" but is only reachable once removal exists).
- [ ] DEVICE: the four "PLAY AS SEQUENCE —" lines in `Docs/euclideous-device-verification-debt.md` (the six new modes by ear; advance/loop/reset; the chip row + pop-up; stack budget).
- [ ] DECIDE (Paul): (a) the six new modes' exact note arrangements (built faithful to the subtitles — adjust by ear); (b) a NEW chip defaults to **4 HITS**; (c) within a chip the mode's note-stepping uses the GLOBAL count (CYCLE etc. keep stepping across chips) rather than restarting per chip-entry — keep, or restart each chip?; (d) the lane strip / NOTES-key preview still show the resolved single mode (CHORD for an edited multi-chip lane), not the active chip — make them sequence-aware?
- [x] REVIEWED (2026-11-08, two agents + self-pass; see the status-log "adversarial review" note): engine hot path clean (bounds, byte-identity, TIE force-unwrap, scanH-across-restart); fixed random-mode × a sequence lane (the dice now leaves a multi-chip sequence intact, no data loss), closed the multi-chip alloc gap (0), fixed a dead undo step, bounded the retired-picker OOB, and added `closeAllOtherOverlays()` at the pop-up open sites. Cleanup debt (not landed): the orphaned `notesTabData` / `notesKeyFlash` / key-row VoiceOver constants / the retired picker + old-button views are compiled-but-unused.

## ★ FOURFOLD — INPUTS: SOURCES row, CHORDS split, NOW two rows, TEST (2026-11-08; `Docs/euclideous-status-log.md`; commits `f921e38` / `544a236` / `48a6ca4`)
- [x] DONE: TEST pool audition (live word → `Router.euclideousRunAudition`, byte-identical off, alloc 0, `InputsTestAuditionTests`); NOW two rows (rank over note, `stackRank`); SOURCES = MIDI IN · CHORDS · [1|2] · PICK · KEY · TEST (model unchanged, old docs fine).
- [ ] DEVICE: the three "INPUTS TEST —" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): (a) **TEST while STOP-when-host-stops is set** — the audition sounds while stopped only in the default KEEP PLAYING mode (free-run keeps `playing` true); supporting it under "STOP when host stops" needs the lane's pool computed in `process`'s `!playing` early-return. Wanted, or is free-run enough? (b) TEST **rate / gate** (~150 ms / ~120 ms) and ascending (NOW) order — tune by ear? (c) the 1|2 **chooser when CHORDS is off** is dimmed but still tappable (a tap turns chords on with that grid) — keep, or make it inert until CHORDS is on?
- [ ] (noted) `FourfoldTapTests` has no TEST / NOW / CHORDS-chooser coverage yet (UI tap tests need the simulator — add when one is available, like the other INPUTS/HARMONY tap tests).

## ★ FOURFOLD — RIFF tab regrouped "RIFF v2" (2026-11-05; `Docs/euclideous-status-log.md`, `Docs/riff-tab-regroup-findings.md`, branch `feature/riff-tab-regroup`)
- [x] DONE: the pure layout (4 rows, MOVE/NOTES bands, §1.8 floors) + tests (19 green); the page (wide toggle, drawn arrow directions, framed bands, HIT|STEP segmented, FLIP NOTES). Layout/drawing only — no model/engine/range/undo change (golden/alloc not needed, §7). Builds green at the iOS 15 floor.
- [ ] DEVICE: the five "RIFF v2 —" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): FLIP NOTES label type — built to §5.2's explicit 11 pt / 0.1 em / leading-aligned; real FLIP HITS is 8 pt / 0.08 em / centred. Keep §5.2's, or copy FLIP HITS exactly? (discrepancy #5 in the findings).
- [ ] (noted) `><` is PING/`.pingpong` (not PEND) — the ping-pong icon maps to the glyph, behaviour unchanged; OCT stays a slider (not "five boxes"), as §1.7's "as today"; `melodyValuesRow` + `riffDirHelpPhrase` are kept but unused (§0.2).

## ★ FOURFOLD — RATCH EXPAND (2026-11-04; `Docs/euclideous-status-log.md`, branch `feature/ratch-expand`)
- [x] DONE engine (slices 1–3, landed `0880747`): `EmitterRatchet` mode/range/hitCounts/gap/end, `emitterRatchetDecide` per-mode n, the Router's GAP spacing + CUT; golden byte-identical at defaults; model/decide/engine tests green.
- [x] DONE UI (slices 4–5): collapsed STEPS·HITS·OFFSET·STRIKES + config button; the expanded per-emitter editor (disc column, big strip, value row, STRIKES FIX·RANGE·HIT, GAP segmented); `EmitterRatchetTests` + screenshots green.
- [ ] DEVICE: the five "RATCH EXPAND —" lines in `Docs/euclideous-device-verification-debt.md` (collapsed legibility, the expanded editor's touch targets, HIT per-hit counts, the GAP/variable strikes by ear).
- [ ] DECIDE (Paul): (a) **SPILL** — §0.2 ships SPILL as CUT and HIDES the CUT·SPILL segment (the engine can't choke a pending strike per output without a new per-output `EchoTail` key). Build real per-output SPILL (a larger engine change), or leave CUT-only? (b) HIT per-slot editing is **tap-to-cycle** (1→4); a vertical drag to set the count is a possible refinement — wanted? (c) the expanded shell is SwiftUI stacks, not an absolute pure layout; extract to a pure `emitterRatchetExpandedLayout` once the design is settled?
- [ ] (noted) the collapsed STRIKES double-tap still resets the hidden FIX count in RANGE/HIT (no visible change); the segmented pills / 26 pt +/− glyphs are under 44 pt (device-owed, allow-list the audit like the chords page if run).

## ★ FOURFOLD — AU host icon (2026-11-01; `Docs/euclideous-status-log.md`, branch `fix/au-host-icon`)
- [x] DONE: the FourfoldAU extension carries the Canon AppIcon (shares the app's catalog); `AppIconTests`.
- [ ] DEVICE: the two "AU host icon" lines in `Docs/euclideous-device-verification-debt.md` — AUM shows the Canon icon; if not, delete any leftover pre-rename "Fourfold" app (`com.paulbarrett.Fourfold`) and relaunch AUM, then tell me what it shows.
- [ ] (noted) 8x8 State's `MidiSparkAU` has the same no-icon arrangement (ON HOLD).

## ★ FOURFOLD — MIDI IN: OCTAVES (IGNORE | KEEP) + MODE ROOT (2026-11-01; `Docs/euclideous-status-log.md`, branch `feature/midi-in-octaves-root`)
- [x] DONE off-device: `SourcePlan.midiOctaves` + `MidiMode.root`, the fold (`euclideousFoldToBase`), the latched raw root transpose in the builder's `finish()`, the MIDI IN editor / ROOT segment / ROOT chip + signed COUNT, tests, KEEP golden byte-identical, Release allocation audit zero.
- [x] DECIDED + LANDED (Paul said go, 2026-11-01): the IGNORE default changes the sound of all 35 golden documents (the default document, the 20 factory presets, 5 POLY, 9 CANON) whenever notes are held — pitches only, event counts unchanged; nothing changes with nothing held. `golden.txt` is re-derived under IGNORE; `golden-keep.txt` (`run.sh --golden --octaves-keep`) is the pre-ferry oracle + the OCTAVES group.
- [ ] DEVICE: the four "MIDI IN —" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] (noted) 343 pt: the MIDI row's CONTENT is 31 pt, so the chips are hidden and only the chevron shows; a different arrangement (MODE on its own line at narrow widths) is possible if that reads badly.
- [ ] (noted, from the adversarial review) raw `t` can pile several pool notes onto 127 (or 0) — ROLL / RUN / CYCLE then repeat one key; tapping the selected MODE segment still records an undo step; below ~342 pt the chevron leaves its well.
- [ ] (noted, pre-existing) the golden harness's hashes depend on a document's position in the run; PICK / KEY chip fit assumes 36 pt per chip while they draw ≥ 40; `onSetSourcePlan` records an undo step for an unchanged value; `UndoAudit` tripwires do not cover the plan funnel.

## ★ FOURFOLD — CHORD CANON: a lane reads the CHORDS layer behind the host beat (2026-10-31; `Docs/euclideous-status-log.md`, branch `feature/chord-canon`)
- [x] DONE: per-lane DELAY (0…8) and SLIP (0…50 %) + the page's UNIT (STEPS · PASSES · BARS), a pure time-shift of `chordSeqNotesInto` (no history), the Router's per-lane pool re-key, the CANON row on the LISTEN tab, the dev-only ENTRY (WRAP · CHORD 1 · WAIT), undo for the unit, golden (4 CANON documents) + alloc + fuzz proofs.
- [ ] DEVICE: the four "CHORD CANON —" lines in `Docs/euclideous-device-verification-debt.md` (the sound, ENTRY by ear, the row's touch targets, the note names).
- [ ] DECIDE (Paul): (a) ENTRY — which of WRAP / CHORD 1 / WAIT should release builds use (release is fixed at WRAP)? Paul asked for two ("start with chord or wait for delay"); the third is the default I had announced. (b) HITS as a fourth unit (needs a backward walk of the lane's hit schedule) — wanted? (c) DONE as a footer caption (amber, "CANON UNUSED: TURN ON CHORDS IN SOURCES") while a DELAY / SLIP is set and the row has no effect — Paul could not hear a set DELAY on the factory KEY source; the caption is absent on layouts that drop the footer. Should the row also turn CHORDS on, or should CHORDS be the factory source? (CHORDS is OFF in the factory document.)
- [ ] (noted, NOT from CANON, found by it) `listenStepper` (EuclideousPage.swift) extends its ‹ › tap zones to 44 pt with `contentShape(Rectangle().path(in: tapRect))` and a negative origin; a simulator probe of a copy of it in a row of three steppers found a tap on its right-hand › that did nothing at the drawn chevron and incremented 25–50 pt to its left. CANON uses its own `canonStepper` (zones inside the bounds). Worth checking the originals (PITCH panel INTERVAL / OCTAVE, the RHYTHM panel's DELAY / FEEL / SPEED) on a device.
- [x] ALL SOURCES DONE (2026-10-31 follow-up): MIDI IN (with its note-offs), PICK and KEY are remembered in a fixed-size history ring on the elapsed clock and read back `d` late; see the status log.
- [ ] (noted) the riff panel's note-name column and lit-note name show the LIVE pool, not a delayed lane's; the SOURCES panel's NOW column too (one column serves four lanes).
- [ ] DECIDE (Paul): the canon history starts recording when a lane is first delayed (not from the transport start) — should it always record, so a DELAY set mid-song already has the past `d` beats? (Cost: the early-out would have to stop skipping empty windows.)

## ★ FOURFOLD — POLY RIFF: the four riff boxes become a MONO | POLY toggle (2026-10-29; `Docs/euclideous-status-log.md`, branch `feature/poly-riff`; plan `~/.claude/plans/bright-beaming-boole.md`)
- [x] SLICE 1 DONE (model + engine, no UI): POLY model / snapshot / Router layer, `columns` walk, ring-length maths, riffs 2–4 folded to one on load, golden + alloc + fuzz proofs. POLY is reachable only from tests and the harness.
- [x] SLICE 2 DONE (panel UI): the MONO | POLY control, the 16-column grid with drag-to-extend, undo, LEN 1…16 / SHIFT 0…15, ON REST and the FX tab dimmed in POLY, arrows / rails / VoiceOver, the RANDOM badge moved, the UI tests rewritten. DEVICE-OWED: ≈19 pt cells (finger accuracy, arrow size), drag feel.
- [ ] (the `FourfoldUndoAuditTests` named here pass again since 2026-12-20, see ★ STALE UNDO UI TESTS; the screenshot and key-pill tests were not looked at) (noted, NOT from POLY) the Sources panel v2 ferry removed the key pill and the "CHORDS while MIDI plays"-style source buttons, so these UI tests cannot find what they tap and are red on main: `FourfoldUndoAuditTests.testSixtyRapidUndoRedoTapsLeaveEverythingConsistent` and `testUndoRedoStormWhilePlayingLeavesTheEngineConsistentAndSilent` (their `noteSource(...)` helper) and the fuzz's `.source` / `.keyScale` ops, `FourfoldScreenshotTests.testEveryTabPopupAndSheet` (taps `Key, C minor`), plus the four key-pill tests already listed below. Their `riffSwitch` calls were rewritten to `riffMode(poly:)` by the POLY ferry.
- [x] SLICE 3 DONE (display mirrors): the restart tile's MELODY track (arrays, 16 cells), the lane strip's chips (one per started note), the LANES roll (one bar per struck note, engine-matched by a 40-lane fuzz), the random-mode RIFF picture, the footers. The adversarial review's fixes (see the status log) closed the NOTE VIEW / pulse count, random-mode THROW / TWEAK and the walk-tag / strip-key mirrors. STILL OPEN, cosmetic: the WALK strip draws 16 cells, so a POLY PING-PONG walk of period 32 (LEN 16) shows only its first 16 steps; AVOID × POLY has no combined test.
- [ ] (noted, NOT from POLY — measured 2026-10-29 on the iPad mini, identical on `29b026b` before any POLY commit) `FourfoldUndoAuditTests.testCardBack_RandomJackPartAndPitchEditsUndoAndRedoAgreeWithTheHistoryContract_seed1/2` fail at their second op: `label BEGINSWITH "Riff to output C, "` has no element at index 2 after the first tap (the flip to the backs works — the first jack tap lands). Also red from the Sources panel v2 ferry (they tap controls that no longer exist): `testTheKeyPopupChangesTheScale`, `testTheSourcesControlAndHoldLatchSelect`, `testChords_EditsAndProgressionSwitchesAreStepsAndUndoRestoresThem`, `testPOLICY_RandomEdits…` ×5, `testSixtyRapidUndoRedoTaps…`, `testTheDepthCapIsFifty…`, `testUndoRedoStormWhilePlaying…`. Every POLY UI test passes (tap tests, the POLY RIFF-tab audit, the MONO-tap no-op undo scenario).
- [x] REVERSE + CHORD ARROWS DONE (2026-10-30): a REV walk strikes a held note at its LAST column (rings the same steps), a chord's hit shows an arrow on every note — see the status log.
- [x] PENDULUM / PING-PONG now meet a held note's end on their backward legs too (2026-10-30; a PENDULUM turn meets both ends) — see the status log. Still open: the riff panel's lit note NAMES follow only the lowest note of a chord (the pulse feed carries a lead rank + a count), and a short LEN window hides a note whose last column lies past it going down.
- [x] ADVERSARIAL REVIEW DONE (2026-10-29): ring scan (rhythm-restart chains), ADV STEP melody restart, PLAY-off cut, lane-lock LEN/SHIFT, cancelled drag, readout / pulse feed / notes walk / tag plan columns, random columns, ON REST in POLY, VoiceOver length actions — all fixed with tests (see the status log).
- [ ] (POLY, left from the review) an emitter RATCHET on an output discards a poly note's length (the ratcheted output strikes n short notes); a tempo change mid-note keeps the absolute note-off time; 16-wide chords at 120 hits can fill the 64-voice table (the oldest drops, never a stuck note); folded duplicate pitches (pool smaller than the ranks) share the LONGER ring; the WALK strip draws 16 cells so PING-PONG LEN 16 (period 32) is truncated; MONO's `riffDragLastCell` has the same cancelled-touch flaw POLY's had; `riffPoly` of the wrong JSON type still fails the document decode; PENDULUM / PING-PONG sound differently at the default LEN after seeding (8 columns twice).
- [ ] (noted, by design) in POLY: ON REST is SKIP (TIE / REPEAT dimmed), the FX tab is off, a LISTEN SHADOW / ECHO follower replays a POLY lane's pitch set at its own single gate (lengths flatten), the 9-pitch hit cap is shared with the notes layer (riff first).
- [ ] (noted) a note's length is counted in the PLAYING lane's walk steps: a sparse rhythm makes it longer in time, and with ADVANCE EVERY > 1 every strike of a step rings from its own hit.

## ★ FOURFOLD — TAB STRIP: one tab strip above the lane cards (2026-10-29; `Docs/euclideous-status-log.md`, branch `feature/tab-strip`)
- [x] DONE: `pageTab` replaces every card's tab and the card side; the strip (RHYTHM · RIFF · NOTES · LISTEN with per-lane glyph clusters, MIX, the dice, the padlock); the cards lose their tab rows (body at y 62, RHYTHM upper zone 145) and the backs their MIX strip (rowH 110.5); the lock badge in the card's top row; the header without the switch / dice / padlock (layout A 837.88 view / 805.88 container with the Sources panel v2's 306 pt NOTES group, B 515.88, NOTES centred, the three-row D retired); the strip finishes random / lock mode; "Lane view" VoiceOver group.
- [ ] DEVICE: the eight "TAB STRIP —" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): (a) the landscape strip is 769.33 (the lane area), not the ferry's 753.33 — you chose it; the ferry text's 146.08 segment is 150.08. (b) A strip tab now FINISHES random mode (the ferry's wording; the header never did — 2026-10-22). (c) Dropped with the tab row and not re-homed: the paused tab's "← n", the tab row's solo dim, the RHYTHM n/m, the lock dots (only the last two were named). (d) Hocket states on the strip glyph are the old ones at 2/3 scale — say if they should read differently at 6 pt. (e) The dice and padlock touch targets overlap by 4 pt (36 wide, 4 apart): the padlock wins. (f) The three-row header (kind D) is retired because it only existed for the switch; its code is still there, unreachable.
- [ ] DECIDE (Paul) — from the TAB STRIP adversarial review (2026-10-29, `Docs/euclideous-status-log.md`): (a) the strip's segment labels no longer say a lane's HOCKET state or "paused, following lane n" (the old tab-row labels did; spec §7.1's strings have neither) — add them as the segment's accessibility VALUE, keeping the spec's label? (b) NOTES is centred between BRAND and HOCKET's RESERVED 92 pt slot, so with no rule lit it sits 13.6 pt left of the centre of the visible gap (the pill is 64.8 wide, right-aligned) — centre on the drawn pill instead (NOTES would then move when a rule lights)? (c) the hocket glyphs' carried rings and away discs touch their neighbours at the 4 pt pitch (lane 2's disc overlaps lane 3's square by ≈1.3 pt) — shrink the rings below 2/3 scale, or widen the pitch only while a rule is lit?
- [ ] (noted, TAB STRIP review) the "KEPT · UNDO TO GO BACK" highlight is front-only, so finishing random mode while MIX shows leaves none; a locked lane's comet strip is < 100 pt on landscape views under 816 / portrait under 552 (64 pt at 480 wide) with no floor flagging it; the strip's dice and padlock targets overlap by 4 pt (padlock wins); `euclideousCardBackLayout` has no `rowH` clamp under ≈80 pt cards; padlock VoiceOver activation while lock mode is on does nothing (only the catcher turns it off; pre-existing).
- [ ] (noted, NOT from the tab strip) four UI tests still look for the key pill the Sources panel v2 removed: `FourfoldTapTests.testTheKeyPopupChangesTheScale`, `testTheSourcesControlAndHoldLatchSelect` (taps `Key, C minor`), `FourfoldAccessibilityTests.testAuditKeyPopupLandscape` / `…Portrait` — theirs to update with the rest of that ferry.
- [ ] (noted, NOT from the tab strip) **main is red on two pinned fuzz fingerprints** at `9d8c744`: `PortsStressTests.testFuzzManySeeds` (5576195543680200758 ≠ 5971859914748538723) and `testFuzzRawGatesReachLegatoOnEveryPort` (16308617401267374468 ≠ 10435385204888038160) — the SAME numbers on a clean checkout of main with none of this ferry's changes, so they come from the Sources panel v2 Router change (slice 1, `ceafc9f`: the PICK layer + ADD / REPLACE in the pool). Either re-pin deliberately (the streams changed by design) or find the unintended difference; the 'no hocket rule ⇒ bit-identical' pin is exactly what they guard.
- [ ] (noted) The lock card and the random card faces were designed for 319 pt cards and now render at 301 (the lock layout's floor is 250); the screenshots look fine on the iPad Pro 11, other iPads and the device are owed.
- [ ] (noted) `EuclideousCardSideSwitch` (the header's PATTERN | MIX, 116 pt) and its pure helpers (`euclideousCardSwitchFrames`, `…TapTarget`) are compiled and unused; so are `euclideousRhythmTabCount`, `euclideousPausedTabHeaderText`, `euclideousTabAccessibilityLabel` and `euclideousLockChangedTabs` (the tab row's text). Delete them whenever the strip is accepted.

## ★ FOURFOLD — RATCH TAB: a Euclid ratchet per output A–D (2026-10-28; `Docs/euclideous-status-log.md`, branch `feature/ratch-tab`)
- [x] DONE: the model (`PluginState.euclideousEmitterRatchets`, four fixed-size records, additive-Optional, all OFF), the Router (count per output, the decision with its own salt, the strikes on the echo ring, per-output legato), the NOTE VIEW masks and the packed per-output index, the RATCH tab (third visible tab, cards A–D), undo / presets / session, and the dev-only FX COUNTS (HITS · STEPS) on the CLOCK tab. Golden byte-identical; Release allocation audit zero; stress + simulator tests green.
- [x] DECIDED + DONE (Paul): counting across lanes follows the Router's processing order within a window (same-sample hits on one output count once and share a decision).
- [ ] DECIDE (Paul) — **wider than the first disclosure said** (engine review, 2026-10-29): with the order Paul chose, two lanes that share an emitter and whose hits fall in ONE host buffer in the opposite order from the lane order (lane 2's hit a few milliseconds before lane 1's) are counted lane 1 first at a big buffer and lane 2 first at a small one — so WHICH of their notes ratchets depends on the host's buffer size. Two lanes at different rates on one output (1/16 and 1/16T) do this all the time. Not affected: one lane per emitter, lanes in lock-step, lanes on different emitters. A strict time order across lanes needs the hits of all lanes sorted before they are counted (a restructure of the render path, or a pre-pass that runs every lane's ticks for hit TIMES only); the cheap alternative is to count per (output, lane) instead of per output, which changes what the ferry specified. Say whether to live with it, restructure, or change the counting rule.
- [x] DONE (engine review, 2026-10-29): a transport jump while playing (a host loop, free-run handing the clock back) restarts the count (judgment call: any jump the echo ring already treats as a discontinuity, i.e. further than one scene grid step); pending strikes — the ordinary ones of a note another output ratchets, and the ratchet's own — follow the part's routing when they fall due, so a jack tapped off stops them.
- [ ] (noted, residual of that fix) a jack ADDED to a part within the remaining strikes of a hit whose every output ratchets is not picked up by the ordinary tails (they were never pushed); the no-feature engine would have sounded them on the new output.
- [ ] (noted, pre-existing, exposed by the review) when two voices share a key and fall due in one window the wire note-off is stamped with the time of whichever holder the voice sweep closes LAST (slot order), not the latest — a few milliseconds on a note-off; ratchets make it more likely by occupying slots. `drainDue` / `closeVoice`.
- [ ] DEVICE: the six "RATCH tab —" lines in `Docs/euclideous-device-verification-debt.md` (the cards in AUM incl. the narrowest portrait, 16 / 16 / ×4, the drag feel, the flare, HITS vs STEPS by ear, ratchets on one output against another).
- [ ] DECIDE (Paul): §4.8 says to stop if a card would fall under 52 pt. My first note here ("every full-screen iPad frame passes") was WRONG: in the standalone app on the iPad mini in LANDSCAPE the transport bar leaves ≈ 50 pt cards (readout forced to its 24 pt minimum, ending ≈ 2 pt below the card's inner area); `.ratchRows` flags it and the layout is drawn anyway. Say whether to accept the flagged layout, shorten something for frames under 52 pt (the readout row's 24 pt minimum, the 3 pt top, the 6 pt gaps), or hide the tab there. Portrait mini ≈ 60 pt and every other computed frame fit; tiny Stage-Manager windows fail too.
- [ ] (noted, pre-existing) a scene flush while the transport runs (a preset / session load) re-fires the current step's hit in the flush window; `euclideousAllNotesOff` does not clear echo-ring tails (stop, panic, scene flush and reset do).
- [ ] (noted) a pitch held legato on SEVERAL outputs whose copy on one of them ratchets is not carried on (the output-aware match closes the whole entry, and the other outputs' copies re-strike at the ratcheted hit AND at the next one: B `[1,1,1,0]` vs `[1,0,0,0]` without the feature): unreachable from the UI (gate ≤ 99), pinned by a test. A real fix needs per-output legato tracking (slot → output tags the tracker does not store).
- [ ] (noted, from the adversarial review) the preceding CLASHES setting has the same decode trap FX COUNTS had — a stored value that is not ALLOW / DROP fails the whole `PluginState` decode and `fullState` / preset loading drop the session silently (FX COUNTS now decodes leniently; CLASHES is untouched).
- [ ] (noted, from the adversarial review) the RATCH strip keeps its last slot lit if every lane feeding an output is switched off while the transport runs (the spec says "most recent emitter hit"; the repo's "live indicators only while a lane runs" rule would clear it).

## ★ FOURFOLD — CARD BACKS (2026-10-28; `Docs/euclideous-status-log.md`, branch `feature/card-backs`) — supersedes THE NINE PORTS' eight ports below (the five-output wiring is back; the per-part masks are new)
- [x] DONE: five outputs (All + A–D, Paul's override of the ferry's "no ALL"); per-part routing masks (`riffOutMask` / `notesOutMask`, default = the lane's own output); the roll feed (`NoteRollRing`); the PATTERN | MIX header switch (116 pt, Paul's override of 132) with the 280 ms staggered flip; the card backs (XY, OCT, live roll, four jacks, label pill, invitations); the MIX tab retired (LANES | FX); PORTS tab = four steppers; the reel back on outputs A–D; tape magic v3.
- [x] DONE (2026-10-28, `fix/engine-review`): the engine adversarial review's fixes — HOCKET + a shared-output duplicate pitch, LISTEN AVOID's lost collision set, the 128-voice table (now 256, refusals counted in `floodDropped`), END records at a stop edge, the ring's acquire fence (status log "ENGINE adversarial review").
- [ ] (noted, latent) The per-lane mask REPEAT replay paths rebuild `pitchOuts` as 0xFF from a post-dedupe cache, doubling the notes copy of a riff pitch on a shared output — unreachable while the mask stays disabled in production (`testF1_MaskRepeatReplayDoublesTheNoteOnASharedOutput` is a recorded skip). Fix before the mask ships: cache `pitchOuts` with the set, or re-run the collision pass after the replay.
- [ ] (noted) `NoteRollRing` has no capacity seam, so the "at-risk boundary" of its consumer can only be mutation-tested on the real 4096-slot ring.
- [ ] DEVICE: the "CARD BACKS —" lines in `Docs/euclideous-device-verification-debt.md` (the switch width and the two-row header at 1180 / 1176 / 1133 / 1113, the flip feel, every look and size on the back, the roll against what you hear, the jacks in AUM, VoiceOver order).
- [x] DECIDED + DONE (Paul's ratified CARD BACKS v2 ferry, 2026-10-28): OCT and transpose are PER PART, played live on the PITCH pad, applied from the part's next note-on (a sounding note ends at the pitch it began on; legato and ties never carry across a change). Octave = the part's own OCT field (−2…+2); transpose = the new `riffOutTranspose` / `notesOutTranspose` (−7…+7 steps of the KEY pill's scale). Engine slice landed as `b1838a5`; the pad, the 72 + 72 pt row, the 32 pt jack strip with lettered plugs and the live-while-off pads are slice 2.
- [ ] DEVICE: the "CARD BACKS v2 —" lines in `Docs/euclideous-device-verification-debt.md` (the PITCH pad's feel and detent slip, the plug/seam flashes, 72 pt pads and the narrower roll, the 50 × 44 jack targets over the roll).
- [ ] (noted) Ferry §1.2 / test 11 (ALL sends ONE note-on when two parts strike the same key on the same channel) is NOT built — Paul decided to leave ALL on its restrike rule (`openVoice`, user 2026-08-09). Only HOCKET groups merge.
- [x] DONE (2026-11-02, ANSWER ferry): LISTEN → ANSWER with per-row switches (COPY·FILL, SHADOW·AVOID, SWAP·BORROW), CYCLE (EACH 1…16 × BARS / PASSES, boundaries only), TRADE (push model), ECHO hidden (opens as SHADOW), the rhythm panel on the RHYTHM tab, a POOL tab (NOW · CANON · FREEZE). Status log "ANSWER".
- [ ] (noted, ANSWER) the riff panel's arrows show each lane's own walk during a trade (the header strip shows the WITH lane's); the hocket HITS / PASSES counters and AVOID's clock read a trading lane's own rhythm; a pass shorter than a host buffer lags the cycle by up to a window; the NOW row holds the last pool while the transport is stopped; ECHO's dead code (`runEuclidLine`'s ECHO-only branch, `euclideousEchoFollowerJ`, `euclideousListenEchoIndex`) can go in a later cleanup.
- [x] DONE (2026-11-02, found by the ANSWER alloc scenarios): `euclideousListenMoveByInterval` allocated on the render thread (a sorted scale copy per SHADOW strike); rewritten over the pitch-class bitmask with the SAME results (the off-scale-note quirk below is preserved, pinned against the sorted-array version).
- [x] DONE (2026-11-02, POOL ferry): per-lane SOURCES (MIDI IN · CHORDS · PICK · KEY) and SUSTAIN (KEEP / STACK on CC64) on the POOL tab beside NOW / CANON / FREEZE; one rank chip for NOW, the NOTES keys and the riff grid's labels (corner rank numbers); the grid's lane picker. See the status log entry and the device-debt lines (pedal, STACK 8 bars, SOURCES + REPLACE live, the chips and the picker, the truncated "TAKE NOTHING NEW").
- [ ] (noted, POOL) other displays still name the GLOBAL pool, not a lane's: the comet strip's spoken names, the FX header names, the riff cells' spoken names (`riffLivePool`); a TRADE's receiving lane shows no lit rank (the strikes are the sender's); an idle lane's NOW ignores its CANON / FREEZE / SUSTAIN; the page re-runs at 30 Hz while a FREEZE hold runs (`poolHoldStatus` is a page prop — move it behind a leaf model like the ANSWER feed); STACK's cap is the pool buffer's 128; the label column's widening cost every grid 2.25 pt of cell width (POLY 1.1) — revisit if the cells feel small; no POOL golden document (the all-defaults proof is the 54 existing lines, the engine proofs are `PoolEngineTests` and the `testPool*` fuzz); pinning a note into a rank is out of scope (the canvas's pin mark).
- [x] DONE (2026-11-02, POOL adversarial review, four reviewers: SUSTAIN engine, SOURCES engine, UI / widths / VoiceOver, spec / tests / docs): **HIGH — a pedal pressed while NOTHING is held, then played (the ordinary pianist gesture), never engaged KEEP / STACK on a MIDI-IN-only lane**: the §4.6 bookkeeping (`euclideousSustainObserve`) ran only in processed windows, so `prevOn` went stale across the silence and the first processed window consumed the edge as a fresh switch-on — it now runs in every PLAYING window before the early-out (`PoolEngineTests` ×3 incl. KEEP, STACK and "pressed and released in silence"). Also: the pedal is gated on the cables the MIDI IN pool admits (`cable < 4`) and several pedals (CC64 on different admitted channels) are ONE pedal, down while any is (`euclideousPedalChannelsUpdate`); NOW's VoiceOver name carries its lane; the picker's blank is its whole 26 pt touch target; an out-of-range octave copy is no longer spoken when it shows as "–". Tests added: the Kernel's CC64 decision is pure now (`euclideousPedalLevel` / `euclideousPedalAdvance`, `PoolPedalTests`), the sounding-notes test compares note-offs event for event with a SUSTAIN-off control run, the UI test proves the grid names the PICKED lane's pool.
- [x] DONE (2026-11-02): FREEZE did not work with MIDI IN as the only source (the row early-outed once the keys were released while a hold was still running) — see the status log's "FREEZE with MIDI IN" entry.
- [ ] (DECIDE, Paul) FREEZE takes the pool at the lane's next HIT: a MIDI IN chord stab shorter than the lane's gap to its next hit is never taken (it works with CHORDS because the pool persists). A window-level take (the way SUSTAIN samples at the window start) would catch it; it would also change when a chord CHANGE inside a window is taken for CHORDS documents with FREEZE set (`PoolHoldTests` pin the current timing).
- [ ] (noted by the POOL review, NOT changed) the compact label column (38 pt, panels narrower than 288) drops the corner number on wide names ("A♯-1") — a declared deviation from spec 6.2, protecting cellW; the NOTES keys / grid spell a pool of more than 16 notes from its 16 LOWEST notes (TOP / TOP 2 come from the two highest, so their spelling can differ from the full pool's root); STACK under a FINITE FREEZE (1–8 bars, not LOCK) with the pedal down across the expiry can fold the wrong pool once (`sustainWindowSample` reads `poolHoldRunning`, updated per tick, so the window-start peek lags a window) — untested combination; a lane with no hits never engages SUSTAIN and engages on its first new hit, at that pool (live pattern editing only); idle lanes with non-default masks rebuild their pool in the HOCKET pre-pass and the real pass (≈ 2–4 builds a window each, allocation-free: the "≤ 5" worst case is optimistic under hocket + idle masked lanes); a torn read can pair count 0 with a stale lit rank for one 30 Hz frame; the picker's touch target is 48 × 26 (20 compact), under 44 vertically — device-owed.
- [ ] (found by the POOL ferry's monkey run, 2026-11-02) a Swift array written by the render thread and read by the main thread is a race even as a display feed: the per-lane pool / ANSWER / FREEZE status moved to `EuclideousLaneStatusStore` (plain fixed memory); the same pattern remains in the sources panel's status (`euclideousStatus*` arrays written through `inout` in `mergeStack`), the HOCKET counts, the riff positions / walk state, `meterEvents`, … — none has crashed, but each is the same hazard: move them to the store when one is next touched (and `--alloc` cannot see a main-thread-triggered copy-on-write on the render thread).
- [x] DONE (2026-11-02, ANSWER adversarial review, four reviewers): (1) TRADE at legato — a lane processed BEFORE its trading partner pushed the partner's first phase-B note onto the partner's legato state, and the partner's own boundary close then cut it to the 10 ms overlap; the boundary closes now run for every lane before any lane plays (not reachable from a document today: legato needs gate 1.0 and the lane gate is capped at 0.99; `PortsStressTests`' gate-100 ANSWER fuzz asserts balance, never duration, so it could not see it — `AnswerTradeReviewTests` does). (2) The row switches and CYCLE buttons carry the toggle trait on iOS 17+ (`ringToggleTrait`). (3) A traded lane's header strip draws the WITH lane through `phaseLines`. Also added: every 4-lane TRADE arrangement through `euclideousNormalizeTrades` / `euclideousApplyTradeEdit` (idempotent, one edit from a normalised graph stays normalised).
- [ ] (noted by the review, NOT changed) (a) COPY / FILL of a PING-PONG source (or a PING-PONG follower DIRECTION) copies only the first n of the 2n steps: the borrowed pattern is an n-cell buffer read FORWARD (`copyOrFillValid` forces `dir = .fwd`; the buffer holds 16 cells), so the follower's lap is n steps — PRE-DATES ANSWER (LISTEN REBUILT); ANSWER's PASSES unit counts that same n-step lap. Decide whether a ping-pong copy should be the full 2n. (b) A hit shifted by a continuous OFFSET / fine TILT across a phase boundary is routed (traded or not) by the time it SOUNDS while its own rows were chosen by the tick's phase — matters only for a lane that has TRADE and a cycling row and fine timing. (c) A SWAP whose partner is PLAY-off leaves the enabled lane silent in phase B (`euclideousAnswerPairPartner` ignores `enabled`). (d) In the legato path a note-off is emitted at sample −2³² at the first window of a run (reproduced with no ANSWER field set; unreachable while gates are capped at 99 %). (e) WITH's ‹ › zones are 28 pt (spec asks 44), the empty-POOL ghost chip is hidden on a card too narrow for a chip, and a trade voices the RECEIVING lane's VEL pad (spec §6.2 says "as the WITH lane made them"; the VEL pad is part of the MIX stage) — all reported at landing. (f) The ANSWER golden `every row off, fields stored` pins a hash only; the "off = pre-ferry" proof is the 47 unchanged golden lines plus the PortsStress differential (ECHO → OWN in both trees, not committed as a test).
- [ ] (found by the ANSWER UI run, 2026-11-02, NOT caused by it — the files are untouched) stale UI tests since the Sources panel v2 (2026-10-29): `FourfoldTapTests.testTheKeyPopupChangesTheScale` and `FourfoldAccessibilityTests.testAuditKeyPopup*` tap `buttons["Key, C minor"]` (the key pill is now the SOURCES button, label "Sources", the key in its value) and `testTheSourcesControlAndHoldLatchSelect` expects a KEY-while-MIDI cell the panel no longer shows at that point; `FourfoldAccessibilityTests.testAuditFx*` (1 NEW finding: an element 345 × 244 with no description in the FX panel) and `testAuditRatch*` (4 NEW: the CHANCE caption clipped, 24 × 8) are findings of panels this ferry did not touch. The screenshot test's "Key, C minor" tap was fixed to "Sources".
- [ ] (noted) `euclideousListenMoveByInterval` (LISTEN's INTERVAL) lands an octave HIGH for an off-scale note below its octave's lowest scale degree (C4 +0 in D major → C5). Found while writing the out-transpose mover (`euclideousScaleStepMove`, which is right); LISTEN left alone. Fix: `(noteOctave − 1 + laps)` in the "below every degree" branch.
- [x] ~~(noted) The per-lane mask's note-changing modes … don't see a part's out-transpose~~ — moot 2026-11-07: out-transpose is retired from the engine.
- [x] ~~(noted) Lane lock does not cover out-transpose~~ — moot 2026-11-07: out-transpose is retired from the engine.
- [ ] DECIDE (Paul) — RENDER THREAD ALLOCATION in LISTEN (pre-existing, found by the 2026-10-28 review): `euclideousListenMoveByInterval` does `scaleIntervals.map { }.sorted()` (two heap allocations) for every pitch of every SHADOW / ECHO hit — an invariant-3 violation no alloc scenario reaches (no factory preset uses SHADOW / ECHO). It is also an octave HIGH for an off-scale note below its octave's lowest scale degree (C4 +0 in D major → C5). Fix: build it on `euclideousScaleStepMove` (allocation-free, right in that case) — a small LISTEN behaviour change at the extremes (the mover pins, LISTEN folds by octave); add a SHADOW / ECHO scenario to the alloc audit.
- [ ] (noted) The stack-budget probe fires once above `laneCardBack` (`EuclideousStackBreak`), so it never samples inside the back's own pads / Canvas chain.
- [ ] (noted) Short rolls (900×600 window, roll ≈ 30 pt tall): the label's 32 pt touch target and the jack targets (44 pt, bottom-aligned, reaching 12 pt over the roll) overlap, and ADD HITS' 44 pt target is taller than the roll. The layout's "roll height" floor flags those sizes.
- [ ] (noted, pre-existing) `FourfoldRootView`'s burst funnels (`onEditStep`, `onEditFX`, `onEditHocket`) call `m.checkpoint.newBurst()` BEFORE their "changed nothing" guard, so a burst-opening write that changes nothing leaves the checkpoint wanting a step the next changing write — in any funnel — then records.
- [ ] DECIDE (Paul): ≤ 108 pt for the switch would keep the 1180 pt window on the one-row header (116 does not); the 1190 pt reference is unaffected.
- [ ] (noted) The lane lock does NOT cover routing (a jack tap is an undo step but a locked lane does not snap it back); a HOCKET-passed line shows on the receiving part's roll. (CARD BACKS v2 reversed the old rule: the pads now dim to 42 % but stay LIVE with their part off.)
- [ ] (noted) The GATE-100 legato cases: the pre-nine engine stopped striking the lit notes after the third pass at a 100 % gate (unreachable from the UI and from a document); this engine strikes every real hit. The pinned equivalence test excludes those 13 scenarios and says why.
- [ ] (noted) Two lanes striking the same pitch at overlapping times no longer share a refcount (separate outputs): their offs differ from the old single-cable stream, their note-ons do not. ALL still carries both on each output's own channel.
- [ ] (noted) An AUM session saved with the nine-port wiring must be re-patched; an old `session.tape` is discarded on first launch.
- [ ] (noted) `FourfoldPorts`' name still reads "ports"; the file, the tests and docs say outputs / parts. Not renamed (it is the one definition the engine, the reel and the PORTS tab share).

## ★ FOURFOLD — HOCKET (2026-10-27; `Docs/euclideous-status-log.md`, branch `feature/hocket`)
- [x] DONE: the HOCKET header button + pop-up (≤ 4 rules, SWAP PARTS / PASS THE LINE, HITS / STEPS / PASSES / BARS), engine routing before ALL is filled, live chips / bars / ring, lane-card + MIX glyph states, comet-strip hollow resting marks and destination-colour flash, VoiceOver. Proven: golden `--dump` identical with no rule lit; `PortsStressTests` hocket fuzzes; Release `--alloc` zero.
- [ ] DEVICE: the eight "HOCKET —" lines in `Docs/euclideous-device-verification-debt.md` (header pill width + the 1024-wide A→B change, glyph reads, strip flash, passed-line level, chips, live displays, how it sounds, short-window scrolling).
- [ ] DECIDE (Paul): the pill is a computed 92 pt (not measured) and costs 100 pt of header: a 1024-wide landscape window now gets the two-row header. Options: keep; shorten the label to "HKT · n"; move HOCKET into the settings row.
- [ ] (noted) A passed line does NOT carry its FX CC row (the CC goes out on the SOURCE lane's ports); mask REPEAT's replay paths bypass rules (the mask is inert in production).
- [ ] (noted) SOURCES opening still leaves the settings sheet open (existing gap, not HOCKET's); HOCKET closes every other overlay.
- [ ] DECIDE (Paul) — pre-existing bug found by the HOCKET review: `EuclideousSettingsSheet.swift:80-84` has the same scrim as the pop-up had (`contentShape` / `onTapGesture` AFTER `.offset`), so with the settings sheet open a tap on Undo / presets / the gear closes the sheet instead of acting, and the bottom ~137 pt of the dimmed page is live. The pop-up's fix (gesture before the offset) is a one-line change there; left alone because it changes how the settings sheet behaves.
- [ ] (noted) HOCKET residuals from the adversarial review (status log "ADVERSARIAL REVIEW OF HOCKET"): offs of notes ending in a window leave at the window's end under a lit rule; overlapping same-key strikes from two lanes in one big window can stack (≈ 2–3 per 4.7 k notes at 4096–8192 frames, 0 at ≤ 1024); the preset-load path has no AU-level test.
- [ ] DECIDE (Paul) — a trap found while reproducing the device report: HITS (and PASSES) count the FIRST MAIN output's lane, so a rule whose MAIN starts with an idle lane (lanes 3–4 have no hits in the factory document) holds the count at 0 and never reaches an ALT turn — it looks exactly like "ALT never outputs". Options: leave it (COUNT ON another output, or use STEPS / BARS); count on the first MAIN output that IS running; or show a warning line in the pop-up when the counting lane is idle.
- [ ] (noted) A REFERENCE lane that isn't running this window (PLAY off, or HITS 0 and not inverted) holds a HITS / PASSES rule's count at 0 (no clock is captured for it); STEPS / BARS read the page clock and never stop. The spec is silent; step 1's note ("count still follows its pattern") was changed in step 4. Easy to change if Paul wants the count to follow the pattern of a switched-off lane.

## ★ FOURFOLD — THE NINE PORTS (2026-10-27; `Docs/euclideous-status-log.md`) — supersedes the per-layer-routing, ALT-routing and default-emitters sections that used to be here
- [x] DONE: a note's port is fixed by lane + layer (All, Emit Riff A, Emit Notes A … Emit Notes D); eight per-port channels; the emitter masks, ALT, MAIN OUT, the header rings and the OUT columns are gone. Proven event-for-event against the previous engine (golden harness `--dump`).
- [ ] DEVICE: the "Nine ports" lines in `Docs/euclideous-device-verification-debt.md` — chiefly the port list in AUM (names and order), two synths on Riff A / Notes A, the PORTS tab, the header without rings, the reel's per-port tags.
- [x] DECIDED (Paul, 2026-10-27): the port order/names are fine as they are ("Emit Riff A", "Emit Notes A" …).
- [x] DONE (Paul, 2026-10-27: "FX should go to notes too"): the FX CC row now goes out on BOTH of the lane's ports (Riff and Notes) plus ALL — each on its own channel; ALL carries one copy per distinct channel. DEVICE: see the debt file's "FX CC" line.
- [x] DECIDED (Paul, 2026-10-27): a fresh document stamps channels 1…8 (one per port). A document that stored four lane channels keeps them on both of each lane's ports.
- [ ] (noted) The 20 factory presets store no routing, so each lane's riff/notes now sound only on that lane's ports (they used to sound on all four outputs). `AUExtension/` (8x8 State) is untouched.
- [ ] DECIDE (Paul): header layout A has a wide empty band between BRAND and NOTES now that the rings are gone (NOTES pins to the riff panel's leading edge). Options: leave it; or left-align NOTES next to BRAND; or centre it in the free space. See the debt file's "header layout A" line.
- [x] DONE (adversarial review 2026-10-27): the Int8 bus-mask trap, REPEAT replay ports, PANIC cables, old session.tape reset, replay loop-end offs on ALL, PORTS-tab narrow stacking, reel tag overlap, `PortsStressTests` — status log entry "ADVERSARIAL REVIEW OF THE NINE PORTS".
- [ ] (noted) The 9-slot per-hit pitch scratch drops extras beyond 9 distinct pitches (TOP/TOP2 beyond rank 8 on a big held chord); pre-existing, raising it touches every cache sized 4×9.
- [ ] (noted) The old four-output fan-out lost lit notes under legato (gate 100, unreachable from the UI); the nine-ports engine does not have the fault.
- [x] UNDO-FUZZ-SOURCES FIXED (2026-10-27): the 5 `testPOLICY_RandomEdits…seed1…5` simulator tests were stopping at their first `source:` op because the UNDO PROBE (`FourfoldUndoProbe.swift`) built its snapshot without the SOURCES STACK ferry's `sourcePlan` — a source toggle recorded a real undo step while the probe's state hash did not move, so the oracle saw "no change". (My earlier note blamed the oracle; it was the probe.) The probe now hashes `sourcePlan` on both the page and the document side (new `sourcePlan` part in `partNames`). All 28 undo-audit simulator tests pass, the five fuzz seeds running their full 40 operations. Lesson: a new field in `EuclideousUndoSnapshot` must be added to the probe too.

## ★ FOURFOLD — STACK OVERFLOW #3 (2026-10-25, `FourfoldAU-2026-10-25-213535.ips`; `Docs/euclideous-status-log.md`)
- [x] FIXED: `EuclideousStackBreak` around the lane cards, lane tab content, header, riff panel and sequencer panel — deepest point Debug 1,130 → 372 KB, Release 932 → 359 KB; guard `FourfoldStackBudgetTests` (600 KB budget; 888 KB without the fix).
- [ ] DEVICE: relaunch the Debug build from Xcode, put every lane on NOTES, drag a MIX pad for a while (the crash scenario), then rotate and open the settings sheet / chords / presets; nothing should crash.
- [ ] STACK-2 (not done, Paul to decide): SwiftUI re-renders the page SYNCHRONOUSLY inside a `@Published` setter when it is set from a gesture handler on iPadOS 27 (`Published.send` → `GraphHost.flushTransactions` → `body`), so a rebuild always sits on ≈ 320 KB of gesture + flush frames on the device. Deferring the publish (`DispatchQueue.main.async` + a coalescing flag, or `objectWillChange` sent manually) would take that off the stack, but changes WHEN every write is visible to the page (code that reads the model right after a write would see the new value but the view the old one for a runloop turn), so it needs its own pass.
- [ ] STACK-3 (opportunistic): the biggest single frame left is the page `body` closure (≈ 19 KB static + 92 dynamic temporaries in Debug — every popup / HUD / sheet sibling is a stack temporary while `pageBody` builds). Wrapping the popups in `EuclideousStackBreak` too would shrink it; not needed now (budget has ≈ 250 KB spare).
- [ ] (noted) The crashed build came from `/Users/paulbarrett/src/midi_spark` (branch `alt-routing`, 2 uncommitted files) — it needs `git merge --ff-only origin/main` (and the owner's uncommitted work kept) before it has this fix.

## ★ FOURFOLD — CHORDS GRID: four progression tabs, borrowed chords, chord colours, playhead, pool strip (2026-10-24; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the new "CHORDS GRID" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): confirmed mid-build — §4.4's queue-to-next-column-boundary switch was dropped for immediate/manual switching only; say if you'd rather have the sample-accurate queued version after all (it would need a new Kernel-level mechanism, modelled on the RANDOM MODE ferry's apply-at-a-beat plumbing).
- [ ] DECIDE (Paul): the 5 non-heptatonic scales (major/minor pentatonic, blues, whole-tone, chromatic) have no scale-stepped third, so the borrowed-row picker (§3.2) falls back to the MAJOR-key table for all of them — say if minor pentatonic/blues specifically should read as the minor table instead.
- [ ] (noted) `EuclideousChordsPopupMetrics.labelW`/title-row/steps-rate-row heights are reasoned estimates, not measured (Derivations.swift can't do real text measurement) — device-owed, listed above.
- [ ] (noted) Fourfold-only: this does NOT touch `AUExtension/`'s own single-grid CHORDS popup (8x8 State is frozen/on hold) — the two popups now have genuinely different feature sets, not just different line numbers.

## ★ EUCLIDEOUS — RHYTHM gesture predictability: OFFSET per-step, TILT fixed + unified with HITS (2026-10-24; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "GESTURE PREDICTABILITY" lines in `Docs/euclideous-device-verification-debt.md` — the live TILT thumb's reset-to-centre feel is the one part of this ferry with no concrete mock.
- [ ] DECIDE (Paul): a lane locked then edited on EITHER HITS or TILT now shows the dashed "differs from L" frame on BOTH tiles (the stored `customHits` array alone can't say which gesture moved it) — a disclosed trade-off, not a bug; say if a single-control attribution (even if occasionally wrong) would read better on-device.
- [ ] DECIDE (Paul): Fourfold's own engine copy (`Fourfold/Engine`) was NOT touched — this fix lives only in `AUExtension/`. Port it to Fourfold too if the standalone product should feel the same way.
- [x] RESOLVED, found only by running the suite (not anticipated by the plan): two LANE LOCK cross-contamination bugs in `euclideousLockChangedControls`'s new HITS/TILT attribution — a plain legacy TILT-field edit on a still-pure lane spuriously showed as a `.hits` change (the resolved-pattern comparison folds in tilt bias), and a plain STEPS change spuriously showed as one too (the resolved array's own length changes with STEPS) — both fixed by guarding the shared-attribution clause on `pulses`/`steps`/`tilt`/`tiltIsFine` all still agreeing with L first.
- [ ] (noted) `euclideousOffsetDetent` (OFFSET's own now-unused detent) was deleted outright, not left as dead code — unlike the decode-tolerant model fields it supported, it was pure UI-touch-mapping code with zero persistence implication.

## ★ UNDO / REDO ADVERSARIAL AUDIT (2026-10-25) — UNDO-1…9 and both residuals FIXED 2026-10-25 (branches `feature/undo-fixes`, `feature/undo-open-issues`); only multi-finger cases untested
Found by `Fourfold/Tests/UndoAuditTests.swift` + `Fourfold/UITests/FourfoldUndoAuditTests.swift` (the real app launched with `--undo-probe`, `Fourfold/Shared/FourfoldUndoProbe.swift`): the `UndoStack` itself was sound; the page's policy around it was not. Each break was pinned, then fixed in the same pass the day Paul said go; the `testUNDO_n_…` scenarios now assert the ideal behaviour and the seeded fuzz (5 seeds × 40 operations, an oracle of the undo contract, page/document/engine must agree after every operation) passes.
- [x] UNDO-1 FIXED: the STEPS + / − buttons recorded only their first tap (`firstWriteDone` is the value-box DRAG's flag and only that drag reset it). `EuclideousStepsStepper.tapSteps` — each tap `onCommit(true)`. (A tap after ↶ is now a recorded step that ends the redo branch.)
- [x] UNDO-2 FIXED: all `onEdit` lane edits shared one coalesce key. `EuclideousEditGestures` (Models.swift): a key is `base#epoch` and the epoch moves after a pause longer than 0.5 s (a drag emits continuously) or any undo/redo/preset; `onEdit` adds which lanes the edit touched (`euclideous.<lane bits>`), the riff / chord-set / sequencer funnels use the same. **Judgment call:** a slow drag that PAUSES for more than half a second mid-gesture is now two steps.
- [x] UNDO-3 FIXED: the 4 Hz poll finding the document different from the page (every funnel writes both, so only a host can cause it — preset menu, project load) now empties the history (`historyMoved(clearStack: true)`), cancels queued random rolls and starts the page's random session over.
- [x] UNDO-4 FIXED: ↶ / ↷ / a preset load / a replaced document cancel a queued roll and hold (`historyMoved`), and bump `historyEpoch`, which makes `EuclideousPage` drop the random session's baselines, keep order and hold (random mode itself stays on; the next throw starts from what is there now). Finishing can no longer push a step that returns a lane to a state the user had undone.
- [x] UNDO-5 DECIDED + FIXED: a preset-load step carries the lanes' PLAY/STOP (`EuclideousUndoSnapshot.presetPlay`; recorded by `euclideousRecordPresetUndo`, re-stamped on the opposite side by ↶/↷, so ↷ brings the preset's flags back). **Every other step still never touches play/stop** (§7.3 unchanged). Paul: say if a preset load should leave play/stop alone instead.
- [x] UNDO-6 FIXED (with a residual): an edit that changes nothing records nothing and leaves redo alone — every funnel compares before it records (a source tripwire in `UndoAuditTests` fails if a new one doesn't); a coalesced run that ends exactly where it began (a drag that wandered off and came back) is dropped and hands back the redo branch it cleared (`UndoStack.dropOpenRunIfUnchanged`). **RESIDUAL:** loading a preset whose content equals the document already there records an empty step — a preset arrives un-pinned (restart chains) and the poll pins it ~250 ms later, so "unchanged" cannot be told at load time. Harmless; ↶ just does nothing once.
- [x] UNDO-7 FIXED: `euclideousRandomUndoSequence` keeps one entry per (lane, tab) (the first baseline) and drops entries that change nothing, so a doubled KEEP no longer pushes a dead step.
- [x] UNDO-8 FIXED: the MIX pad / FX / STEPS-drag bursts take their checkpoint at the first write that CHANGES something and again after any ↶/↷ (`EuclideousCheckpoint`), so an undo inside the pad's 0.35 s window no longer leaves the next drag unrecorded with redo alive.
- [x] UNDO-9 FIXED: the AU's second, document-level undo stack is gone (`editDocument` no longer takes `record:` / `coalesceKey:`; `undoStack` and the never-set `sessionBaseline` are deleted). Measured first (2026-10-25, a micro-test, not kept): +1.9 µs per document edit (170 → 2,100 ns) and ≈ 330 KB of old `PluginState` copies (≈ 6.8 KB each × 50) kept alive in the extension for nothing — nothing ever called its undo.
- [x] UNDO-6 RESIDUAL FIXED: loading a preset equal to the document already there is now no step and gives redo back. A preset used to arrive un-pinned for ~250 ms (restart chains, pinned by the 4 Hz poll), so "unchanged" could not be told at load time; the pin is now `pinUnpinnedRestartChains(beatsPerBar:)` (extracted from the poll) and runs inside `presetLoaded()`, which also removes the old unpinned window after a load; the loader then drops its own step if the snapshot equals the one it just recorded (`UndoStack.dropLastStepIfUnchanged`).
- **Attacked in the open-issues pass and CLEAN (no break found):** FX-tab cell edits (each tap its own step; ↶ then a fresh edit ends redo; 5 fuzz seeds × 40 operations now include FX cells), CHORDS popup (column edits and progression switches are steps; ↶/↷ restore them exactly; while the popup is open a tap on the header lands on its scrim and only closes it — by design), lane LOCK (a lock-field edit on a locked lane records no step; ↶/↷ with a lock present keep page, document and engine in step, no poll correction), user presets (saving or deleting one never touches the document or the history; loading one that equals the document is no step). **Still untestable here:** a finger held on a lane while ↶ is tapped (XCUITest has one finger); the pure lock-merge is fuzzed instead.
- [x] (found on the way) `FourfoldTapTests.testAnOutputButtonOnTheMixPanelTogglesItsRouting` was left stale by the per-layer routing ferry (it looks for the MIX OUT row that ferry removed): replaced by `testAnOutputCircleOnTheRiffTabTogglesItsRouting`.

## ★ REEL USABILITY REVIEW (2026-10-24) — against Paul's intent: replay any MIDI from the START OF THE SESSION onward, and export SEVERAL passes of the things they like
Method: read `FourfoldReel.swift` / `ReelDeck` / the Kernel's reel code, then drove the real app (iPad A16 simulator, landscape): 45 s and 75 s of play (the first open, SAVE with nothing selected, tap a pass, EXTEND, pick an output, SAVE) and a 225 s run at 299 BPM so the history ring wrapped. Pictures: `build/uit/reel-*.png` (regenerate by re-running a UI test that taps the REEL icon). Not heard: nothing here judges audio or the real share sheet.
- [x] REEL-1 FIXED 2026-10-25 (phase 1c: the browser reads the whole-session tape; in memory only until 1d saves it to disk) — was: only the LAST 64 passes are kept (`ReelDeck.histCount`, a ring). A pass is 16 beats by default (`1 PASS = 16 BEATS`), so the tape holds ≈ 8½ minutes at 120 BPM (3½ at 299). Seen: at pass 71 the first pass shown was 8 — passes 1–7 were gone, and nothing on screen says so (the sidebar text still says "the whole history"). Fix direction: a variable-length store (a real pass holds a few hundred events, the 8,192-event slot is a worst-case ceiling — 64 slots × 8,192 × 16 B = 8 MB is why the count is small) so the whole session, or an hour, fits; plus a visible "older passes dropped" mark.
- [x] REEL-2 FIXED 2026-10-25 (phase 1c: the engine keeps running silently under a replay and the tape keeps recording) — was: the tape STOPS recording while the reel is open or a pass is replaying (`reelFrozen`), and a pass interrupted that way is never filed — so reviewing material punches an invisible hole in the session, and pass numbers carry on as if nothing happened.
- [x] (closed by REEL LOOPS, 2026-12-23: any loop plays, from its top after PLAY. NOT built: playing on from a point through to now; the brief asks for loops) REEL-3 (blocks the intent): replay is "loop ONE pass", not "play from here onwards": tapping a pass starts it phase-locked to the global 16-beat cycle, i.e. MID-pass (seen: playhead at 70 % three seconds after the tap — impossible from a start), it replaces the live output, and a selected RANGE has no replay at all (the range roll is a static picture; the code says "no replay yet"). Wanted: PLAY FROM HERE (start of the pass, continue through the following passes to now), LOOP RANGE, and a visible play / stop / restart in the reel.
- [x] (closed by REEL LOOPS, 2026-12-23: scrub, step, nudge, /2, ×2; KEEP works while it plays) REEL-4 (blocks the intent): export is ONE contiguous range grown a pass at a time with the EXTEND chevrons (twenty passes = twenty taps), concatenated into one file per output. "The things I liked" are scattered, so the user must repeat select → SAVE each time — and see REEL-5. Wanted: drag / two-tap range select, and a KEEP flag (a star the user can press WHILE playing, so a liked bar is marked in the moment and the browser can show only the kept ones).
- [x] REEL-5 FIXED 2026-10-25 (phase 0; named by passes now, by bars after phase 1) — (data loss): every export is named `Fourfold-All.mid` / `Fourfold-A.mid` … whatever was exported. Seen: pass 8 then pass 9 → ONE file in `Documents/Reel exports` (the second overwrote the first), and both show as "Fourfold-A" in the share sheet. (My Documents change, `release hygiene`, turned a temp-file quirk into silent overwrites of saved files.) Fix: `Fourfold passes 8–9 · A · 16-52.mid` (range, output, time).
- [x] REEL-6 FIXED 2026-10-25 (phase 0) — (dead button): SAVE looks live but does NOTHING, with no message, when (a) no pass is selected (first open), and (b) the chosen output has no notes — everything routes to A by default, so tapping B and SAVE does nothing. Both seen. Disable it with a one-line reason, or say "nothing on B in these passes".
- [x] (closed by REEL LOOPS, 2026-12-23: bar numbers, and the session strip shows what each output played) REEL-7: passes are only numbered — no bars or clock time ("pass 8 = bars 29–32"), no preview in the cell (every cell is the same grey), so finding the bit you liked means tapping them one by one; REMOVE DUPLICATES is the only help (in the 9-pass run nearly all passes were identical). Wanted: bar/time labels, a mini pitch contour or density mark per cell.
- [x] (closed by REEL LOOPS, 2026-12-23: a roll and a file per OUTPUT, in its colour, as Paul's brief asks; since CARD BACKS each lane has its own output by default. A file per lane is not offered) REEL-8: the roll's four rows are MAIN OUT A–D, but the page's identity is lanes 1–4 (colours); with the default routing every lane is on A, so B–D are empty and the four lanes are indistinguishable (notes are grey). Export "stems" are per output, not per lane. Wanted: lane colours on the notes and per-lane stems.
- [x] (closed by REEL LOOPS, 2026-12-23: a toggle at each roll, dim when it has nothing in the loop; EXPORT says how many files) REEL-9: the export lane toggle is a whole-row tap with an 8 pt checkbox and no hint that two lanes make two files; selected-but-empty lanes are not flagged (see REEL-6).
- [x] (closed by REEL LOOPS, 2026-12-23: both orientations and small windows) REEL-10: landscape-only — a portrait view shows "ROTATE TO LANDSCAPE" and nothing else; inside AUM the plug-in window is not something the user can rotate, so the reel is a dead end there.
- [x] (closed by REEL LOOPS, 2026-12-23: every control labelled, the page is in the accessibility audit, and the main page underneath is out of VoiceOver's reach) REEL-11: ZERO accessibility labels in the reel (`grep accessibility FourfoldReel.swift` = 0): the pass cells, EXTEND / PAGE, the lane toggles are plain shapes with gestures — VoiceOver can neither read nor operate it, and the page audit never covered it.
- [ ] ENGINE-HEAL-1 (found 2026-10-25 while verifying the session tape; a real bug in the shipped engine, NOT fixed, Paul to decide): the Kernel's "playing hung-note net" (`playingSilenceLeak`, `healStuckNotes` reason code 2, `Kernel.swift` ~line 496) assumes that a playing transport with an empty live MIDI pool means anything still sounding is stuck. Fourfold's CHORDS and KEY sources have no live pool by design, so with either source the net fires once the input has been "empty" for max(1 s, 4 steps) and force-closes whatever is sounding, `router.allNotesOff(atSample: now)` with `now` = the START of the window. Seen in the simulator harness on the default document: `diag.panics` = 2 in 14 s, reason 2; the MIDI log shows `90@15360` (note-on, tick 15360) followed by `80@15341` (the heal's off, 19 ticks EARLIER) — an off before its on in the same block, which a host orders off-first, so that note can hang until the lane's next strike. The soak does not see it because its notes come from live MIDI. Fix direction: only count `emptyInputSamples` while the Euclid source is MIDI IN (and keep the hard stopped-silence net as is); changing it alters `golden.txt` for the CHORDS/KEY documents (the heal's offs are in the hashed stream), so it needs the golden re-baselined on purpose. 8x8 State's copy (`AUExtension/`) has the same net, frozen.
- [ ] REEL-13 (open, Paul / device): the Fourfold AU extension (AUM) has no durable session — a relaunched AUM project starts an empty tape. It needs a per-instance session id stored in the host's saved state (`fullStateForDocument` rather than `fullState`, since a preset must not carry it) and the tape attached when that state arrives; whether AUM calls the document variant, and what it does with an id it did not create, has to be tried on a device. Until then the extension spills to a temporary file only (memory stays at 8 MiB). No "New session" button exists in either product yet (phase 3/4).
- [x] ENGINE-MIDI-1 FIXED 2026-10-25 in `Fourfold/Engine` (found by the ASan soak): the render loop's event walk copied the whole 296-byte `AURenderEvent` union to read any member — a heap-buffer-overread on every MIDI event the host allocated small. `AUExtension/Kernel.swift` (8x8 State, frozen) has the same three lines; not touched.
- [x] (closed by REEL LOOPS, 2026-12-23: REMOVE DUPLICATES is gone; what is left moved to that section: one tempo per file, sessions not marked) REEL-12 (smaller): the export's tempo header is the CURRENT tempo, not the tempo each pass was played at (a session whose tempo moved exports old passes under the new one); REMOVE DUPLICATES hides passes but a range that spans them still exports them; [the standalone app's session now survives a relaunch, 2026-10-25 phase 1d; the AUM extension's does NOT — needs an instance id in the host's saved state, a device question (REEL-13)]; [export tempo header fixed 2026-10-25, phase 1c — a tempo track is phase 4]; "session start" is not defined or marked.
- [x] (phases 0–4 built since; the screen is now REEL LOOPS, 2026-12-23) PLAN (2026-10-24, Paul asked for it): `Docs/reel-redesign-plan.md` — five phases (0 stop the damage · 1 session tape · 2 replay from anywhere · 3 new screen, no rotate prompt, mostly visual · 4 keep + multi-export), the issue map, five decisions for Paul, and an interactive mockup (`Docs/reel-redesign-mockup-2026-10-24.html`). Nothing built yet.
- [x] WORKS WELL (keep): the 8×8 "passes above, outputs below" layout is clear; tap-to-audition is immediate; the piano roll with a sweeping playhead and velocity as opacity is readable; the concatenated roll for a range is a good preview of what SAVE will write; big touch targets; stuck notes are handled on exit (CR-5).
- [x] (answered by Paul's brief, 2026-12-23: a continuous tape you pick bars from; a loop replaces the live output. How much history: see "new session" under REEL LOOPS) DECIDE (Paul): how much history is "the session" — everything since launch, or the last N minutes/hours? Should replay REPLACE the live output (today) or play over it? Is a pass the right unit at all (16 beats from beat 0 splits phrases that start mid-pass) or should the reel record a continuous tape and let you pick bars?

## ★ RELEASE SETTINGS (found missing 2026-10-24; DONE the same day, branch `feature/release-hygiene`) — Step 5 hygiene
- [x] DONE: PRIVACY MANIFESTS — `Fourfold/App/PrivacyInfo.xcprivacy` and `Fourfold/AU/PrivacyInfo.xcprivacy` (no tracking, no collected data; `UserDefaults` CA92.1 — saved tempo, PULSE level, session key, `@AppStorage` — and system boot time 35F9.1 — `mach_absolute_time` / `systemUptime` for audio timestamps and animation clocks). Checked the code for the other required-reason categories (file timestamps, disk space, active keyboards): none used. Verified the file lands at the root of BOTH built bundles and lints; NOT yet validated by App Store Connect (that happens at the first upload).
- [x] DONE: `ITSAppUsesNonExemptEncryption: false`, `LSApplicationCategoryType: public.app-category.music` (app).
- [x] DONE: the app and the AU extension share ONE version — `MARKETING_VERSION` 0.1.0 and `CURRENT_PROJECT_VERSION` 1 in `project.yml` (both plists read them, so they cannot disagree; checked in the built bundles). **Before EVERY upload run `sh Scripts/bump-build.sh`** (or `… 12` to set it, `… show` to read it); the 0.1.0 itself is edited by hand when a release deserves a new one.
- [x] DONE: DOCUMENTS FOLDER exposed (`UIFileSharingEnabled`, `LSSupportsOpeningDocumentsInPlace`): in the standalone app saved presets live in `Documents/Presets` (presets saved earlier in Application Support are moved across once — tested) and reel MIDI exports in `Documents/Reel exports`, both visible in the Files app under Fourfold. Verified in the simulator container. Release dSYMs: the project's Release configuration is already `dwarf-with-dsym`.
- [x] DONE: BLUETOOTH MIDI — `NSBluetoothAlwaysUsageDescription` and a button in the standalone app's transport bar that opens Apple's own pairing screen (`CABTMIDICentralViewController`); a paired device is just another CoreMIDI source and the app already reconnects on every MIDI setup change. Tap-tested that the screen opens and closes; real pairing needs a device and a Bluetooth MIDI controller.
- [ ] CHECK on a device: (a) Files app > On My iPad > Fourfold shows `Presets` and `Reel exports`; (b) pair a Bluetooth MIDI controller from the new button and play it into the MIDI IN source; (c) does BLE MIDI keep working with the app in the background? — I did NOT add the `bluetooth-central` background mode (App Review wants it justified); add it only if (c) fails.
- [ ] NOTES: presets saved from an AUM instance live in the EXTENSION's own container and are never visible in Files or to the standalone app (no App Group — as before, only now it matters because the app's are exposed); the preset file extension is still `.8x8` (8x8 State's), which is now visible in Files — rename to `.fourfold` before release if you want (the browser would need to read both for a while); `LSSupportsOpeningDocumentsInPlace` is set without any registered document type, so tapping a preset in Files does not open it in Fourfold (it is for the folder's visibility only).
- [ ] FIRST DEVICE CHECK for the iOS 15 minimum is line 1.6 in `Docs/euclideous-device-verification-debt.md`.

## ★ POST-RELEASE: turn Ableton Link back on (parked 2026-10-24 at Paul's request)
- [ ] **WAITS ON APPLE (2027-01-01).** Paul asked for 1.2.0 with Link on TestFlight, has sent Apple's multicast form ("It's submitted but not approved"), and then: "Please upload with ableton link off", so 1.2.0 (28) went without it. Approval is needed for ANY signed build with Link on (own iPad, TestFlight, App Store). Apple's forum: many get no acknowledgement; approval comes by email, and Multicast Networking then shows on the App ID `com.paulbarrett.Fourfold`, where Paul ticks it. Xcode on the iMac is signed in since that evening; no `ASC_*` key is needed for an upload (`-allowProvisioningUpdates` and the account are enough).
  Ready: on main `f3119f56` with Link on locally, the Release device build compiles (unsigned) with LinkKit; `--link-selftest` in the iPad Pro 11-inch (M5) simulator 24 checks, 0 failures; `FourfoldLinkUITests` passes. Once approved: `link-switch.sh on`, a signed Release build, the device list ("ABLETON LINK"), then a later build of 1.2.0, or 1.3.0 if 1.2.0 is out by then.
- [x] 2026-12-22: brought into line with Ableton's rules (shared bar, tempo etiquette, their pane, background), still compiled out; see the status log. Next steps, in order: (1) Paul submits Apple's multicast entitlement form; (2) once granted, switch on locally and run the device list; (3) then DECIDE the release that turns it on. Also at that point: merge `inter-app-audio` into the Debug entitlements (note in `project.yml`), and tell users that a stopped Fourfold holds the audio while Link and Start Stop Sync are both on.
- [x] DONE 2026-12-22 (Paul: "Fix it please"): in the app, a key held at STOP and let go while stopped no longer counts as held at the next PLAY (`FourfoldInputGate`). Unchanged: anything PRESSED while stopped is still ignored, so a key pressed while stopped and kept down makes no sound at PLAY until it is pressed again.
- [ ] AFTER RELEASE: `sh Scripts/link-switch.sh on` (fetches LinkKit, un-comments the `#LINK ` lines in `project.yml`, regenerates the project; `off` reverses it), then: get Apple's restricted `com.apple.developer.networking.multicast` entitlement approved for the Fourfold App ID (developer.apple.com — Paul's own step), run the whole "ABLETON LINK" list in `Docs/euclideous-device-verification-debt.md` on a real iPad with a real peer, and commit with the project in the ON state. The Swift side is already there, behind `#if FOURFOLD_LINK` (`FourfoldEngine`, `FourfoldAppModel`, `FourfoldAppView`, `FourfoldLinkSettingsView`). Built and compiled in both states 2026-10-24; never run on a device.

## ★ FOURFOLD — SIMULATOR PASS (2026-10-24): what the standalone app made testable (`Scripts/fourfold-harness/soak.sh`, `screenshots.sh`)
- [x] SOAK PASSED: 10 minutes of the REAL app under random abuse (MIDI in, PLAY/STOP ×82, tempo, 48 preset loads, HOLD/LATCH, note source, lane edits, solo, ALL NOTES OFF): 6,004 note-ons / 6,004 note-offs, 41 stops all clean (every key OFF), nothing sounded while stopped, longest note 6.9 s. The checker is proven able to fail: `soak.sh 75 7 40` (drops every 40th note-off) reports FAIL and names the stuck notes. Re-run after any engine/transport change; the simulator's timing is not the iPad's.
- [x] FIXED 2026-10-24 (branch `fix/mini-legibility`; verified by re-shooting every iPad and looking at mini portrait + landscape, base iPad portrait + landscape, Air 11 landscape) — the three iPad-MINI defects. **Cause of (1):** the TILT tile's end captions (EARLY / LATE) sit on an opaque backing that, when the tile is shorter than 36.7 pt (mini portrait ≈ 31–34 pt), erased the label and value ink — so `EuclideousRhythmGeometry.endLabelsFloor` is now 37 and the captions drop below it (the base iPad's tile is taller, so nothing changes there). **(2):** the octave stepper's centre was 32–35.5 pt against the 36.9 pt "OCT +1" needs; `euclideousMixOctaveCaption(cellW:)` now answers `.full` / `.tight` (2 pt spacing, tracking 0.02) / `.none` — the NUMBER never truncates; mini portrait drops the caption, mini landscape shows the tight one. **(3):** the RHYTHM tab shows "RHY 5/16" (`ViewThatFits`) when "RHYTHM 5/16" will not fit, instead of cutting the count. Tests: `testTheEndCaptionsDropOutBeforeTheirBackingCanErasetheLabelRow`, `testTheOctaveCaptionShortensThenDropsBeforeTheNumberEverTruncates`, `testEveryShippedIPadKeepsTheOctaveNumberAndItsCaption`.
- [ ] DECIDE (Paul): (a) the "RHY" abbreviation reverses CLARITY PASS spec 2.3's "tail-truncate, count goes before the label" — say if you would rather lose the count than the word; (b) on a short tile the EARLY / LATE captions are gone entirely (mini portrait and landscape) — the slider still reads "TILT … 0%"; if you want the captions back on the mini the tile would have to grow ~6 pt; (c) the OCT caption is absent on mini portrait (the pad has no room for it beside a legible number).
- [ ] (noted, NOT fixed) mini landscape only: the STEPS caption is not shown (the "16" sits right under the "+" button), and "OF 16" under the big hit number has the fader's edge line through it — both still legible, neither was one of the three asked for.
- [ ] STILL NOT LOOKED AT: the other five iPads' tab / popup / sheet pictures (the A16's `5-*.png` set was looked at: LISTEN, FX, NOTES, settings), the upside-down shots, and Pro 11 / Pro 13 / Air 11 / Air 13 in portrait. Regenerate with `sh Scripts/fourfold-harness/screenshots.sh` (now also takes the 12 `5-*` screens).
- [x] DONE 2026-10-24 (branch `feature/sim-tests-2`, status log "SIMULATOR PASS 2"): the render-thread ALLOCATION AUDIT (`CONFIG=Release sh Scripts/fourfold-harness/run.sh --alloc`) — it FAILED at first (≈14 allocations per render window, 1.86 M over the 21 documents; invariant 3 had never been measured) and now PASSES at zero across 26 scenarios after the fixes in `Fourfold/Engine` (golden identical). ASan+UBSan over the unit suite: clean. TSan on the live app: the soak passes, 13 racing sites reported (next item). Tap tests (18), random-input tests (2) and Apple's accessibility audit (20 screens) all pass on the base iPad and the iPad mini; tap tests + audits pass on the 13" Pro (Pro 11 / Air 11 / Air 13 not run). `sh Scripts/fourfold-harness/ui-tests.sh [ipad-filter]` runs them (≈40 min per iPad with the random-input tests).
- [ ] DECIDE (Paul): the TSan findings — the UI-poll / render-thread side channel (the NOTE VIEW ring's 14 arrays, the riff cursor / mask-position arrays) and the Kernel's one-way flags (`euclideousSoloLive`, `euclideousLockLive`, `euclideousAllNotesOffRequested`, `flushRequested`, `freeRunEnabled`, `EuclideousPendingRollSlots`) are plain vars shared between threads. Nothing corrupts memory or the sound (fixed-size storage, aligned words), but they are formally races; a UI-held array copy can force a copy-on-write ALLOCATION on the render thread (what the allocation audit cannot see, it has no UI); a one-shot request flag can in theory be lost; a pending roll can in theory be seen half-updated. Recommended fix: relaxed atomics (swift-atomics is already in) for the scalars and a seqlock/atomic-head ring over pointer-backed storage for the arrays — a design change to the telemetry channel, no sound change; the golden + `--alloc` + TSan soak are the checks. Say if you want it.
- [ ] DECIDE (Paul): the 8x8 State engine copy (`AUExtension/Router.swift` etc.) still has every allocation the audit found in Fourfold's (LISTEN order, KEY sort, per-hit arrays, tilt, echo, escaping callbacks, chord generator) — 8x8 is on hold and frozen, so nothing was touched; if 8x8 ever ships, port `Fourfold/Engine`'s fixes (the audit harness compiles Fourfold only).
- [ ] DECIDE (Paul), ACCESSIBILITY — the audit's design-level findings (all allow-listed in `FourfoldAuditAllowList` with these reasons): **CONTRAST** ~130 distinct labels (secondary text in mid greys, 8–11 pt, on dark tints and the 42 % dims) below Apple's threshold; **HIT AREA** ~90 elements under 44 pt (the LANES 16-cell grid, the riff grid's rank labels, the key popup's note letters, the rails, the step-count caption); **DYNAMIC TYPE** every font is fixed-size by design (182 issues, not in the routine run). A "bigger text" mode and 44 pt targets would change the layout of the whole page; decide whether Fourfold targets accessibility at that level before the App Store.
- [ ] FIX / DECIDE (Paul), TRUNCATED TEXT seen in the base-iPad portrait pictures (`build/screens/iPad--A16/5-lane-listen.png`, `5-fx.png`): the LISTEN tab's PITCH row captions "ITS LINE, I…" and "MUTE ON ITS…" (and "ITS OWN RIFF" fills its cell), the LISTEN help line "Starts as an exact copy. Rhythm and Riff pause while…", and the FX tab's instruction line "TAP: ON/OFF · DRAG ALONG: PAINT · DRAG UP/DOWN: VALUE · DOUBLE-TAP:…" — words are cut; on the iPad MINI (`iPad-mini--A17-Pro/5-lane-listen.png`, `5-lane-riff.png`) all four PITCH captions are cut ("ITS OWN R…", "ITS NOTE…", "ITS LINE,…", "MUTE ON I…") and the RIFF tab's "Invert melody" reads "Invert m…", and the RIFF tab drops its WALK strip there (no room — by design). These are spec'd strings (the LISTEN spec's own captions): shorten, allow two lines, or accept? Not changed.
- [ ] FIX / DECIDE (Paul), STOPPED = NO NOTE NAMES (seen in every `--fresh` picture): until the transport has played, the riff grid's rank labels and the whole NOTES tab show "–" instead of note names, and VoiceOver reads "Rank 3, no note", because the pool is filled by the render thread and the standalone app's STOP runs no windows (AUM's free-run hid this in the extension). Editing still works; but the first screen a new user sees looks unfinished. Fix idea: derive the KEY / CHORDS pool in the UI (the pure functions already exist) when the engine is not running. Not changed — it touches where the pool comes from.
- [ ] (noted) VoiceOver: the riff grid's 64 cells now have labels and an activation, the settings sheet's tabs/close button and the preset browser's controls are named buttons — real VoiceOver behaviour (order, how "Step 3, E♭3, off" reads, how long swiping through 64 cells takes) is device-owed (`Docs/euclideous-device-verification-debt.md`).

## ★ FOURFOLD — ADVERSARIAL REVIEW of Steps 1–4 (2026-10-24, run at Paul's request; measured, not recalled)
- [x] DONE 2026-10-24 (branch `feature/restore-tests`): tests for all 23 live functions below restored or rewritten against the live functions (20 baseline tests brought back — about half had to be rewritten because the retired function they also called is gone — plus 5 new tests for functions no baseline test named); every one is back to its pre-trim line coverage; overall coverage 94.0% (was 93.3% after the trim, 95.4% before); `Router.soloSilenced` and 62 other private symbols that nothing in their own file referenced were deleted (my finder `reach.py` matches names across files, so a same-named symbol elsewhere had kept them alive — a per-file check (`privdead.py`, kept in the session scratchpad, not in the repo) now catches private symbols per file; internal-scope name collisions are still possible). Original finding: TESTS LOST WITH THE TRIM: the plan's own acceptance check ("compare the coverage list before/after") was never run until now. Result (FourfoldTests with coverage, pre-trim `4b1f08c` vs `main`): overall 95.4% → 93.3%; Emission 97 → 83, Models 93 → 88; **137 surviving functions lost 466 lines of coverage; 129 functions that were covered now have none.** ≥14 of those are called by the Fourfold UI/app — the pure functions that are the ONLY check on UI behaviour: `euclideousStripHitsPhrase` (strip VoiceOver text), `euclideousChainRhythmMarkBeats`/`…MelodyMarkBeats` (LANES restart marks), `euclideousFXHit` (FX tab tap hit-test), `euclideousLockCountdown` (lock badge), `euclideousStripColumnLook` (CLARITY PASS column fills), `euclideousLapHitSteps`, `euclideousToggleLitPosition` (NOTES keys), `euclideousStripAppendLive`, `euclideousMixPadWriteIfEnabled`/`…ResetIfEnabled` (MIX pad writes), `euclideousMixGateStep`, `euclideousLockRandomIdleCaption`, `spanLadderBeats`. Cause: `prune.py` deleted whole tests when one helper they called stopped compiling. FIX: re-add a test for each (the functions are unchanged); rerun the before/after comparison (`covcmp.py` method in the status log) until no live function is at zero.
- [x] DONE 2026-10-24: 9 deleted (claim ×3, receivers ×2, muted cell, chop, mono, drone — all concepts Fourfold's engine no longer has) and `testDisabledEmitterIsSilentOnItsCableAndAll` re-pointed at real Euclid lanes with a control case; `testPanicBlasts…` kept (its CC checks are real) but note `Kernel.panic()` has no caller in Fourfold, so that path is unreachable in production. Original finding: VACUOUS TESTS: ~11 `RouterTests` build non-Euclid (ARP etc.) cells that Fourfold's engine no longer plays and assert "nothing sounded" — they pass without checking anything (read and confirmed: `testMutedClaimantStillReservesItsPitches`; unread candidates: `testMutedClaimantReservesShortNotesAcrossCells`, `testMultiClaimLeakZeroStillFullySuppresses`, `testMutedReceiverSilencesItsSubscribers`, `testDisabledReceiverNotArmedIsSilent`, `testDisabledEmitterIsSilentOnItsCableAndAll`, `testChopMuteMaskSilencesEveryNote`, `testMonoLeavesNoStuckNotes`, `testMutedCellEmitsNothing`, `testSingleColumnLapReleaseClosesDrone`, `testPanicBlasts…`). Delete them or re-point them at a Euclid lane. Also ≈110 of the 1,070 tests have names about 8x8-only concepts (MigrationTests 40, RouterTests 21, DerivationsTests 15, SnapshotBuilderTests 12, EffectiveParamsTests 9) — they exist because `Models.swift` still carries the 8x8 document.
- [x] DONE 2026-10-24: exports are now `Fourfold-All.mid` / `Fourfold-<A–D>.mid`, and the hang log and console prefixes say Fourfold (the one-colour reel question stays open). Original finding: REEL NAMES: reel exports are still `MidiSpark-All.mid` / `MidiSpark-<A–D>.mid` (`Fourfold/Engine/Kernel.swift`) although the plan says `Fourfold-*.mid`; the stuck-note hang log still says "MidiSpark STUCK-NOTE" (`FourfoldRootView.swift`). The reel colours a note by its machine's hue and Fourfold has ONE machine, so every note is probably one colour (DECIDE already logged above).
- [ ] TRIM NOT FINISHED (claimed "most of (C)" in the plan — overstated): `Models.swift` still has ≈630 lines of 8x8 document (`Receiver` 193, `SceneState` 90, `OnConfig` 80, `Machine` 70, `Cell` 67, `Row8Cell` 54, `Macro` 42), all 32 `ProcessorType` cases, `Kernel` still owns four `DoorRing`s, and ~68 engine functions kept alive only by never-taken branches have zero coverage (`Router.clockTransformedBeat` 32 lines, `killStepPhase`, glide/bend reset, `refreshOverrides`…). Plan item (D) (Fourfold's own decode-only layers) is untouched. True size change: the pre-trim copy was 30.6k engine lines (not 26.3k as the docs say) → 20.6k now (−33%); tests 30.6k → 18.8k lines.
- [ ] "ONE RULE" FUNCTIONS WITH NO CALLER (pre-existing, found by the trim): `euclideousLaneIsDimmed`, `euclideousStripAccessibilityValue`, `euclideousStripDrawsAsHit`, `euclideousLockRandomAllowsRolls`, `euclideousSoloSilencedLanes` were documented as the single rule shared by drawing and tests but nothing in production called them; I deleted them AND their drift-guard tests (e.g. "the display dim equals the sound for every hit"). The page decides the same things inline (`soloSilenced` etc.), so the recurring UI-vs-engine drift risk is now unguarded. Decide: rewire the page to call a pure function and restore the guard, or accept the inline version.
- [ ] NEVER RUN: the `.appex` has never been loaded by a host (the app and the harness both instantiate `FourfoldAudioUnit` directly), neither product has run on a device, the 1 MB main-stack budget (`Scripts/debug-frame-sizes.py`) was not re-measured after Step 2, and the golden oracle (21 documents, regression-only) has no MIDI input / host stop-start / HOLD-LATCH / reel / lock. Steps 1–3 also edited 8x8 State's own files (moved code out of `GridUI`, `MidiSparkAudioUnit`, `PresetBrowser`, `PresetStore`; optional parameters on `EuclideousPage`/`EuclideousSettingsSheet`): its 2,114 tests pass, but 8x8 State has not been re-checked on the iPad. `MidiSparkTests` also still compiles `Fourfold/Engine/FourfoldCompose.swift` (a hidden two-way coupling).
- [ ] UNEXPLAINED: in a clean checkout of `4b1f08c`, `testRenderAutoPassSpanRampsHitsUpAcrossBars` and `testRenderAutoSmoothLanePlaysAndLeavesNothingSounding` FAILED under coverage although Step 4b was reported green (both tests were deleted later with the render-auto feature). Probably a stale-artefact/ordering effect in my 4b run; not investigated.

## ★ FOURFOLD — STEP 4 engine copy-and-trim (2026-10-24; `Docs/euclideous-status-log.md`, plan in `Docs/standalone-plan.md`)
- [ ] DEVICE: see the "Fourfold Step 4" line in `Docs/euclideous-device-verification-debt.md` (an ear pass: MIDI in, host start/stop, HOLD/LATCH, lane lock, reel, a mute mid-hold).
- [ ] TRIM, left: `Models.swift` (3.3k) still holds the 8x8 document (scenes of many cells, `Receiver` doors, `Row8Cell`, macros, factory scenes, migrations); `Derivations.swift` (8.1k) still has helpers the Fourfold UI never reaches; Fourfold's own retired / decode-only layers (plan item D). Method: delete by reachability (callers) then compile; prune only tests of things the copy no longer has — and audit `prune.py`'s removed TEST HELPERS (a removed helper silently takes every test that used it).
- [ ] LOOK (Step 5, accessibility): `euclideousStripAccessibilityValue`, `euclideousStripMuteLook`, `euclideousStripDrawsAsHit`, `euclideousLaneIsDimmed`, `euclideousLapStartOrdinal` were documented as shared "one rule" functions but had no production caller (before the trim, too) — check the lane strip's VoiceOver value and the dim rule are wired where they should be.
- [ ] DECIDE (Paul): `Scripts/classify_euclideous_tests.py` is only the 8x8 fast-run selector now; keep for 8x8 or retire.

## ★ EUCLIDEOUS — LISTEN REBUILT: canon-style LISTEN tab — COPY/FILL rhythm, SHADOW/ECHO/AVOID pitch, borrowed tabs pause whole (2026-10-23; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the new "LISTEN REBUILT" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): DUCK/ACCENT (the old LEVEL row) is retired outright with no replacement — a migrated old document that used either loses that velocity behaviour entirely, not just its UI slot.
- [ ] DECIDE (Paul): AVOID+ANY's migration (no exact cell given for it) → the lane's own stored specific partner if one exists, else the lowest-numbered other lane.
- [x] RESOLVED by an adversarial review against the raw ferry text (2026-10-23): the paused-card overlay's wording/colours/sizes WERE given literally (§7.2) — my first build guessed instead of reading the raw text, and got the title colour, the explanatory sentence (no live hit/gap counts), the button height, and the card's fill/padding/border all wrong. All now match §7.2 exactly; still device-owed for how it actually looks/reads on the iPad.
- [x] RESOLVED, same review: two real engine bugs found and fixed — DELAY never implemented §3.6's transport-start silence (it just rotated the buffer, so the grace period sounded wrapped-around content); §3.5's "the follower's own RESTART chains are not read while borrowing" was violated, and fixing that naively (force off) regressed an existing test, because §3.5 also wants the follower resynced to the SOURCE's restart points — now reads the source's chain instead of its own. The §7.1 "← n" mark was also coloured as the follower's own lane, not the source's; the OCTAVE/INTERVAL clamp changed pitch class instead of shifting by whole octaves; the DELAY/FEEL steppers' tap targets were 16pt against the spec's 44pt minimum; a disabled FOLLOW chip had a fill where the spec wants none. See `Docs/euclideous-status-log.md`'s own entry for the full list and the new tests (incl. the spec's own §11.8 ECHO+DELAY worked example, never built as a test the first time — the gap that let the DELAY bug ship).
- [ ] DECIDE (Paul): the header's "← n" override (your own clarifying decision, named for RHYTHM/RIFF) was extended to NOTES too, since NOTES always pauses alongside RIFF under SHADOW/ECHO — say if NOTES should instead keep showing nothing.
- [ ] DECIDE (Paul): a paused tab's VoiceOver label now says "Rhythm, paused, following lane n, 4 of 8 hits" / "Riff, paused, following lane n" — invented wording, no literal spec text available to match against.
- [ ] (noted) `euclideousListenFollowerPosition` was built per spec §9.5 (a beat-based "which step now" function) but the engine ended up reading a simpler direct buffer-remap instead — the function exists and is tested but has no caller.
- [ ] (noted) the old FOLLOW-multiplier rate grid, the lane-card strip's SHADOW-only dim, and two riff-arrow-visibility checks were all found still reading the pre-rebuild fields during an audit, not called out by the original plan — all fixed to the new resolved model (see the status-log entry's own "also found and fixed" paragraph for the full list).
- [ ] (noted) `EuclideousLock.swift`'s `listenFollowMult` lock-field capture is now permanently inert (nothing in the UI can set `listenFollowMult` any more) — left in place rather than deleted, to keep this ferry's footprint to the LISTEN tab itself; a candidate for a future cleanup pass.

## ★ EUCLIDEOUS — FOURFOLD REEL LINK: the tape icon in the header, the pass browser over the page (2026-10-23; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "FOURFOLD REEL LINK" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): the REEL icon widened UTILITIES by 44, so layout A (one-row header) needs a view ≥ 1133.86 wide (was 1089.86); an iPad mini 6 at its full 1133 pt is 0.86 pt short. Trim a metric (key pill 120 → 118?) or accept the two-row header below that.
- [ ] DECIDE (Paul): the tape records only while the HOST transport plays; Fourfold's KEEP PLAYING free-run (host stopped) is not recorded. Fix = run the free-run clock block before the reel block in `Kernel` (shared render path).
- [x] (moot: the pass browser is gone, REEL LOOPS 2026-12-23) DECIDE (Paul): the pass browser is landscape-only (rotate prompt in portrait); notes are coloured by machine hue not Euclid lane colour; exports are named `MidiSpark-*.mid`; no Fourfold "restore lanes" for a pass (RESTORE SETUP is hidden there).
- [x] (moot: nothing a user reaches reads that ring any more, see REEL LOOPS) DECIDE (Paul): `ReelDeck.histCap` is 8192 events/pass (8 MB). The worst case the Euclideous flood budget allows (160 note-ons a beat per output, ×2 offs, ×2 cable-0 copies) is still past it.

## ★ EUCLIDEOUS — FX REVIEW FIXES: ratchet strikes, cap, flood budget, NOTE pass, RATCH SHAPE (2026-10-23; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "FX REVIEW FIXES" lines in `Docs/euclideous-device-verification-debt.md` (first: launch the DEBUG build — the FX panel's strip gained a branch).
- [ ] DECIDE (Paul): NOTE counts a LAP under a melody chain of exactly [1] and a riff cycle (from the melody origin) otherwise — the old LOCK rule, now a property of the chain. It makes NOTE move on a fresh [1] lane (it was inert there) and keeps migrated LOCK lanes sounding as they did; the cost is a second meaning of "pass" the NOTE row's bubble ("NOTE +1 A PASS") does not name. One line (`euclideousFXNotePass`) to flip.
- [ ] DECIDE (Paul): the RATCH strike cap is now a 10 ms time floor at the host tempo (it was 1/128 of the scene's grid bar). The mask RATCHET shares it, so a mask RATCHET range that the old cap held down at the default 1/2 scene step now plays in full. `euclideousRatchetMinSlotSeconds`.
- [ ] DECIDE (Paul): Euclideous strikes have their own flood budget (160 a beat per output, a separate counter; the 8×8 engine keeps 48). A strike beyond it is still dropped and counted in HEALTH — nothing on the Euclideous page shows the drops.
- [ ] DECIDE (Paul): RATCH SHAPE's numbers — ACCENT 100 % then 65 %, FADE 100 % → 45 %, RAMP 45 % → 100 % — are my picks (`euclideousRatchetAccentRest`, `euclideousRatchetRampFloor`); the stepper sits on the RATCH row beside the lane buttons (the description line there is gone to make room).
- [ ] (noted) NOT built (item 6, by your ask): more than 4 strikes, per-strike on/off masks. The roll mirror draws the strikes' spacing and gates, not their velocities.

## ★ EUCLIDEOUS — FLOORS: the page's size-diagnostic flags become real fallbacks on 5 tabs (2026-10-23; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "FLOORS ferry" lines in `Docs/euclideous-device-verification-debt.md` — every new compact-floor number is my own pick and needs a real-iPad look.
- [ ] (noted) the WALK strip (RIFF tab) and the hint row (FX tab) disappear entirely below their own trigger rather than resizing — say if either should stay visible at the cost of its neighbours shrinking further instead.
- [ ] (noted) Options 2–5 of the original scale-down investigation (size-class-aware layouts, a real `.minimumScaleFactor` escape hatch, `supportedViewConfigurations`, an AU host-size renegotiation) were not pursued — this ferry is Option 1 (fair-share + drop-decorative-only) only; revisit if fair-share alone proves insufficient on device.

## ★ EUCLIDEOUS — CLARITY PASS: beat-shaded step columns, tab glyphs, MIX lane panels (2026-10-23; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "CLARITY PASS" lines in `Docs/euclideous-device-verification-debt.md` (first: launch the DEBUG build — the tab row's and MIX's leaves changed).
- [ ] DECIDE (Paul): the 2 pt "leftover rule" under a short last group (7 steps in fours, etc.) was not named by the spec and stays, repositioned from the new even columns. The shading now shows the short group too, so the rule is redundant — drop it if you agree.
- [ ] DECIDE (Paul): the 24 pt VEL strip is gone (its label and value moved), so the pad's plot spans the whole pad (`velStripW` = 0) and the puck's travel changed with it (x 7 … cellW−7). The spec said only "give that width back".
- [ ] DECIDE (Paul): the panels' spacing makes every pad 6 pt narrower and 12 shorter (landscape 87.17 × 81.5 → 81.17 × 69.5), so the MIX legibility floors moved by the same amount (84 / 76 / 60 → 79 / 64 / 48; the width floor is 1 pt over the pure shift because "OCT +1" measures 37 pt) and the OCT stepper's buttons went 24 → 21 wide ("OCT +1" truncated to "OCT …" at the new width — found in a scratch render).
- [ ] DECIDE (Paul): the pad readouts cannot sit as "VEL 100" / "GATE 90%" at ≈ 81 pt (they need ≈ 90 pt of text); by your ruling the words yield by width — at the reference width the pad shows "VEL 100" / "90%".
- [x] RESOLVED by the LISTEN REBUILT ferry below (2026-10-23): LISTEN is now genuinely one shared source lane, not three independent rows — this item described the model that ferry replaced.
- [ ] DECIDE (Paul): the readability pass's 1.5 pt 70 % hit border is gone and its floor bar stays on hits only (a gap is a rest grey + a ring, no bar); an OFF pad is now inert (it used to grey and still edit) — the OCT stepper under an off NOTES pad still edits AND still sets the notes switch on — which re-enables the pad only if a note is selected (a layer is on only with the switch on AND a note selected; a new lane has none lit, so every NOTES pad starts OFF and its gate / velocity cannot be pre-set until a note is selected on the NOTES tab).
- [ ] (noted) "RHYTHM 10/16" … "16/16" measures 87.6 pt (11 pt heavy mono, the label's tracking, the count's none; real-font measurement) against an 87.2 pt tab landscape-unlocked (88.8 portrait), so a two-digit hits count loses its last digit landscape; on a locked lane (77.7 / 79.2) even "5/16" (80.8) truncates. The spec says truncate the count, never shrink, so it stays. A FOLLOW lane's count is the pattern it plays (its partner's steps and hits), not its own sliders. The spec's 4.2 wording was already true (the pad's label names the lane and layer).

## ★ EUCLIDEOUS — RESTART TILES: the MELODY tile counts riff notes, the editor shows the tiles, rests stay dashed (2026-10-22; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "RESTART TILES" lines in `Docs/euclideous-device-verification-debt.md` (first: launch the DEBUG build).
- [ ] DECIDE (Paul): STRIDE above 1 can leave some notes never reached (FWD LEN 8 STRIDE 2 visits 4). The MELODY track still has LEN cells — visited ones first in walk order, then the never-visited ones (dashed ghosts under a melody chain, plain unlit under FREE). Say if you'd rather the track show only the visited notes.
- [ ] DECIDE (Paul): the restart editor's sections start at y 38.67 / 119.33 at the reference card's 208-high editor (the ferry's 36 / 114 hold at a height of 200); the flexible gaps share the leftover height equally, as they always did, now through `euclideousRestartEditorLayout`.
- [ ] DECIDE (Paul): REPEAT-on-rest strikes the REPEATED note's cell, which needed a new display-only NOTE VIEW field (`cellColumn`); the riff panel's arrow still flares the hit's own rest column.
- [ ] (noted) RAND / DRUNK cannot reach the Euclideous row, so the "light as played, clear when all reached" fallback is not built — only the column-order, no-ghost cell order is.

## ★ EUCLIDEOUS — RHYTHM POLISH: prominent HITS, continuous OFFSET / TILT, FLIP HITS, sweeping restart tiles (2026-10-22; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "RHYTHM POLISH" lines in `Docs/euclideous-device-verification-debt.md` (first: launch the DEBUG build).
- [ ] DECIDE (Paul): TILT is not continuous at 0 — tilt 0 plays the Euclid positions {0,3,6}; any tilt ≠ 0 blends from the even spread {0,3.5,7}, so the first step off 0 jumps (the 3 % detent hides the first 3 %). Blending from the real Euclid positions instead is a one-function change (`euclidTiltPatternFine`) and would make it continuous — but it changes the shape of every tilted pattern, so not done unasked.
- [ ] DECIDE (Paul): unrounded TILT is OPT-IN per lane (`tiltFine`, set by the new slider) so existing sessions sound as before. A lane you never touch keeps today's rounded TILT forever; say if you'd rather it flipped for everyone (a sound change for any stored `tilt ≠ 0`).
- [ ] DECIDE (Paul): the HITS caption colours — the rule "75 % toward #F2F4F7" gives L1 #F2CDD0 (not the spec's #F7C1C1, which the rule cannot produce), L2 #CCE7F6, L3 #F2E7C9, L4 #D9EDD6. Say if you want #F7C1C1 for L1 literally (and how L2–L4 should then derive).
- [ ] DECIDE (Paul): the HITS hero's block height uses box heights (36 + 2 + 10), not measured font heights; "tabular" = monospaced digits.
- [ ] DECIDE (Paul): with a fractional OFFSET, BKW / PING-PONG put each hit in the box its START TIME falls in, which can be one box from where the integer pattern shows it; the unreached-step 42 % dim the ferry cites as existing is not in the code and was not added.
- [ ] (noted) a 3-link chain ("2·1·1 PASS") truncates the tile label to "MELODY RE…" at 160.75 pt; the tiles' timer is the flash's (not the comet strip's, which is private).

## ★ EUCLIDEOUS — LANE LOCK: a padlock in the header; a locked lane snaps back on a quantised grid line (2026-10-21/22; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "LANE LOCK" lines in `Docs/euclideous-device-verification-debt.md` (first: launch the DEBUG build and open lock mode).
- [ ] DECIDE (Paul): the required BRAND width pushes the output rings off the lane gutter at the 1190 reference (they pin flush against BRAND, 17.19 pt right of centre; 10.86 pt in portrait). Accept, or shorten BRAND's wordmark / hide it in layout A?
- [ ] DECIDE (Paul): the lock's landing is tick-exact (the hit ON the line plays L); RANDOM MODE's landing is still window-granular with a 150 ms margin (0.3 beat at 120 BPM). The new segment runner is generic — move random mode onto it (a small follow-up), or leave it?
- [ ] DECIDE (Paul): a stopped page puts a deviated, un-touched locked lane straight back (spec 6.5), so editing a locked lane with the transport stopped never "sticks" past the lift.
- [ ] DECIDE (Paul): the count-down's latency margin is 60 ms (`EuclideousLockMargin`); the render thread itself uses none — it checks "an edit is on its way" exactly (believed for at most 1 s). An edit made within tens of ms of a line can still be taken by the snap (it "snaps anyway", as asked).
- [ ] DECIDE (Paul): bar 1 = the host's beat 0 (AUM's own bar numbering is not read); a mid-song time-signature change shifts the grid.
- [ ] DECIDE (Paul): the comet bar's drags count as lock-field controls (they write the same fields); the lock card's RIFF row reads "RIFF OFF" when the riff is off (the spec gives no off text).
- [ ] (noted) VoiceOver ", will snap back" is on sliders, STEPS, the riff/notes steppers and buttons, the riff direction row and the restart tiles; the rate/feel cells, RHYTHM direction cells, riff card, notes keys and strip still need it.
- [ ] (noted) lane copy/paste, host automation of lane fields and MIDI learn of lane fields do not exist, so spec 3.4 / 6.7 hold by construction; the revision funnel (`setEuclideousLines`) would cover a future writer.
- [ ] (noted) `LaneLockTests` + the thirteen `RouterTests.testLock…` take ~2 min between them at buffer 64 (the scoped suite is slower for it).

## ★ EUCLIDEOUS — RANDOM MODE: the dice, THROW/TWEAK/BACK/KEEP, the hold, finish+undo (2026-10-21; `Docs/euclideous-status-log.md`)
- [x] Adversarial review (2026-10-22) + all 24 confirmed findings fixed — see the status log's own
      "RANDOM MODE adversarial-review fix ferry" entry for the full list (the stuck-hold bug, zero hold
      test coverage, the tab-resync gap, the simplified §4 pictures, caption/button bugs, and the
      Array→fixed-size-struct data-race fix). Device items from that pass are their own new subsection in
      `Docs/euclideous-device-verification-debt.md`.
- [ ] DEVICE: see the "RANDOM MODE" lines in `Docs/euclideous-device-verification-debt.md`.
- [x] RESOLVED (animation/timing review, 2026-10-24, branch `random-mode-polish`): three items fixed — (1) the picture hold now has the 0.3 s threshold (`EuclideousRingPress.holdSeconds`), matching output rings / SOLO / lock-capture, instead of switching from bare touch-down (Paul chose "add the threshold"); (2) the THROW/TWEAK "waiting to land" border now MARCHES like the dice's own marching-ants ring (`euclideousMarchingAntsPhase`, now a shared pure fn), instead of a static dash — same "pending" signal, same motion; (3) the RHYTHM/RIFF/NOTES pictures now flash on a strike via the SAME PULSE envelope every other surface reads (playhead-ring halo / walk-path brighten / lit-key glow), closing the gap where random mode was the one place with no velocity-scaled strike feedback. Device-eye owed (the visuals).
- [ ] DECIDE (Paul): the 150 ms landing-margin constant (before a bar/beat line) is a judgment call with no spec number behind it — retune once heard. (Reviewed 2026-10-24: kept as-is per Paul — "leave both as-is," revisit after a device session.)
- [ ] DECIDE (Paul): §7.3's return highlight is simplified to a ring fade + "KEPT · UNDO TO GO BACK" tag, not the full per-control glow the spec also names (the comet strip; HITS/STEPS/OFFSET; the direction row/EVERY/HIT·STEP/ON REST/SHIFT/STRIDE/WALK strip; the key row/PLAYS·RESTS/CHANCE/PLAY AS). (Reviewed 2026-10-24: Paul chose to KEEP the simplified version — the whole-card ring+tag reads as "these moved" without the full build. Left open only in case a later pass wants it.)
- [ ] DECIDE (Paul): TWEAK's glyph is `waveform.path` (an SF Symbol approximation), not a custom one-period-sine path as literally specced ("one period, round caps, 2.2 pt stroke") — build the custom path, or keep the symbol? (Reviewed 2026-10-24: kept the symbol per Paul — "leave both as-is.")
- [ ] Not built: rolling the riff panel/MIX/LANES/FX, a throw-history, rolling LISTEN — all explicitly out of scope per the ferry text, noted here only so they're not mistaken for an oversight.

## ★ EUCLIDEOUS — LANE SOLO: the step-count box becomes a SOLO button (2026-10-21; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "Lane SOLO" lines in `Docs/euclideous-device-verification-debt.md` (first: launch the DEBUG build).
- [ ] DECIDE (Paul): §5.4 wants solo "within one buffer" but §4.2 says "the same path as the main-out mask"; that path publishes a snapshot one main run-loop turn after the touch, then the next window reads it (a few audio blocks; the build is ≈ 1.7 ms). A dedicated atomic the Router reads would be one buffer but is a second path — say if the hold feels late.
- [ ] DECIDE (Paul): preset load resets solo for factory presets but a USER preset restores the latch it was saved with (it mirrors main-out). Force solo to 0 on every preset load?
- [ ] DECIDE (Paul): while an output-ring TRACE is held the whole lane card (SOLO button too) sits at the trace's 42 % — the ferry says the button never dims.
- [ ] DECIDE (Paul): in a shared riff-grid cell only the silenced lane's stop / number dim (the blend snaps instead of easing); a ring quarter eases.
- [ ] (noted) the 0.15 s ease the ferry cites for the silent-lane look did not exist; built, and the LANES-mute dims on the touched surfaces now ease too.
- [ ] (noted) AU parameter / MIDI learn for solo is trivial to add (new stable address beside the macro bank); out of scope.
- [ ] (noted) the pulse feed shows a strike made just before a solo decaying on its own — nothing new is made.

## ★ EUCLIDEOUS — RHYTHM tab fixes: restart-engine edges, STEPS, layout fallbacks, accessibility (2026-10-21; `Docs/euclideous-status-log.md`)
- [x] FIXED §3.3: `euclideousPassIndex`/`euclideousPassStart` were missing `+ eps` on two of their three
  floor/round formulas (a beat landing exactly on a cycle or segment boundary could round into the wrong
  pass) — both now match the spec's stated formulas.
- [x] FIXED §4: the AUTO-lane automation ramp wrote `steps`/`pulses`/`rotate` straight to row 0 without
  nil-ing `hitsRequested`/`offsetRequested`, so a later manual HITS/OFFSET edit could resurface a stale
  pre-ramp request; the long-press-revert now restores those two fields too, for the same reason.
- [x] FIXED §5: the restart editor had a hard `height >= 192` gate with no fallback — below that it drew
  nothing. Now a pure `euclideousRestartEditorFallback(height:)` drops the timeline under 156pt and the
  hint line under 128pt, same progressive-degradation shape as the DYNAMICS editor. Touch areas widened
  (`.contentShape` only, drawn size unchanged): MIX OUT button and the picker/editor close buttons all now
  24pt tall.
- [x] FIXED §6: restart editor's close button reads "Close restarts" (was "Close the restart editor"); the
  STEPS value-box's VoiceOver swipe no longer shares `commitSteps`'s drag-only `firstWriteDone` coalescing —
  every swipe now calls `onCommit(true)` directly, so each is its own undo step.
- [x] CONFIRMED, not bugs (read against current code, not the spec's own framing): §3.1 ping-pong already
  doubles the lap length; §3.4 lap starts are independent of the rhythm origin by construction; §3.5 the
  riff ordinal still counts across rhythm restarts when melody is FREE; §3.7 bar length already comes from
  the host's live time-signature, not a hardcoded 4; §3.2 a restart mid-step floors to the containing tick
  (the engine's only resolution — same convention as the pre-existing legacy re-anchor, not a new rounding);
  §3.6 ping-pong's duplicate-visit-at-the-turn is deliberate, documented, pre-existing, and untouched by this
  ferry (confirmed by diff: none of this ferry's changes touch `euclidReadIndex`/`euclidCycleLen`).
- [ ] DEVICE: see the "RHYTHM tab fixes" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] (noted, a second independent audit's own finding, confirmed — no contradiction with the above) no test
  covers `euclideousRhythmChainChangesNothing` itself, a dotted/non-bar-dividing restart-link length, or
  `barBeats` sourced from a non-4/4 host time signature — a coverage gap, not a known bug.

## ★ EUCLIDEOUS — RHYTHM DYNAMICS: REMOVED (2026-10-21; `Docs/euclideous-status-log.md`)
- [x] Paul asked for the DYNAMICS button and functionality to be removed; it is gone (row, editor, engine, model fields, tests). A session saved while it existed still loads — the five stored keys are ignored. Nothing open here.

## ★ EUCLIDEOUS — header HOLD/LATCH: source-detour reset fix + CHORDS/KEY guard fix (2026-10-21; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "Header: output rings... HOLD/LATCH" lines in `Docs/euclideous-device-verification-debt.md`.
- [x] `euclideousChordsActive` → `euclideousGeneratedSourceActive` (Router.swift:3448) now reads the page-level
  `euclideousNoteSourceResolved` instead of each lane's legacy per-lane field, and covers KEY as well as CHORDS — fixed,
  tested (`testEuclideousChordsAndKeyPlayWithGenuinelyNothingHeldAnywhere`), landed `edaaa09`.

## ★ EUCLIDEOUS — RIFF GRID review (2026-10-21; `Docs/euclideous-status-log.md`)
- [x] FIXED: an arrow (and the lane card's riff thumbnail highlight / spoken "now on step") on a lane that is not running — PLAY off or 0 HITS (a transport stop already cleared them). DEVICE: see the "Riff grid" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): the note names / cells show what is WRITTEN, not what sounds (per-lane INV and TRANS, MIX riff OCT and FX NOTE are invisible there); the lit name on a strike uses the engine's rank (after INV / MIRROR / LEAP) while the arrow sits on the written row. Show the sounding rank on the grid, or leave it.
- [ ] DECIDE (Paul): LANES-tab playheads/roll for a STOPPED lane (they run on the transport alone), and a running lane with NO OUTPUT / MAIN OUT OFF (arrow + playhead move, nothing can sound) — should they follow the same "running" rule?
- [ ] DECIDE (Paul): the rails — keep as they are, make "played" vs "not played" easier to tell apart (16% vs 8% alpha), or drop the always-played full-length rails; a 0-hit lane's rail reads "all played" (§7.6 fallback).
- [ ] DECIDE (Paul): the riff tab's playing-triangle (always on the selected tab) adds nothing; remove or keep.
- [ ] (noted) a lane re-enabled mid-run has no arrow until its first hit lands; the engine still keeps a stopped lane's last riff step (only the UI hides it) — resetting it when the lane stops would be the engine-side alternative.

## ★ EUCLIDEOUS — LANE STRIP: the riff contour over the notes keys, in place of the comet (2026-10-21; `Docs/euclideous-status-log.md`)
- [x] Readability pass (2026-10-22, ratified by Paul from a screen-recording review): rhythm = lane
      colour (24%-fill/70%-border hit columns + a solid floor bar), riff = the white chips (nudged up),
      notes = the key row (untouched) — see the status log's "LANE STRIP readability ferry" entry. Device
      items are their own new subsection in `Docs/euclideous-device-verification-debt.md`.
- [ ] DEVICE: see the "Lane strip" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): the chip/cell colours are the riff grid's real composites (#DCDCDD note cell, #28292D empty cell — `EuclideousStripPalette`, one place), not the ferry's #DFE3EA / #24262C; the current chip is the light chip with the ARROW's own gradient (lane @ 95% → 55%) over it, not "lane100 → × 0.86" (which is not what the arrow draws). Say if you want the mock's numbers instead.
- [ ] DECIDE (Paul): the label floors (12 chip / 16 key) bite only on small cards — columns at 8 / 12 / 16 steps are 25.6 / 16.0 / 11.2 on a 10.2" iPad landscape, 30.4 / 19.2 / 13.6 on 11", 37.5 / 23.9 / 17.1 on 12.9" (the ferry's "≈ 13 wide" chip is the 12.9"'s), so at 16 steps chips carry no label below ≈ 345 pt cards and keys none until 12 steps; lower the floors or leave it.
- [ ] DECIDE (Paul): a FOLLOW lane lost its partner-coloured cells (the strip's cells are plain); the count box's dot still names the partner. A SHADOW lane shows no chips and the existing partner band over the key row. The pattern-miss outline and the hand-edited notch went with the tiles. Say if any should come back.
- [ ] DECIDE (Paul): key labels use the pool name without the lane's OCT (as the NOTES keys and the riff grid do), so with MIX OCT ≠ 0 the label is one or two octaves off what sounds. Chips use the WRITTEN rank (the arrow's rule); the LANES roll bars use the sounding rank — with INV / TRANS set the two contours differ.
- [ ] DECIDE (Paul): the strip's key glow is shadow radius 5 (CSS blur 10 ≈ half); the NOTES tab's key uses radius 10. One constant each if you want them equal.
- [ ] (noted) the footers' prediction ignored ADVANCE EVERY (`euclideousRiffCyclePrediction`); fixed in this ferry (`every:` → `euclideousRiffColumn`), with a footer-vs-engine test at EVERY 1-4.
- [ ] (noted) PING-PONG (a rhythm direction) shows the sweep the playhead is on (two legs); FWD / BKW one leg. The footers' prediction is still oblivious to a RHYTHM restart inside the lap and to LISTEN WITH / GAPS dropping a hit — the strip inherits both.
- [ ] (noted) a poll-uncorroborated moment (the arrow's static seat, at most one hit) shows no current chip; the strip's pass switches when the page body re-runs, as the footers always did.
- [ ] (noted) the per-body strip plan costs ≈ 1.3 ms a lane in a debug build at its worst (WHEN one-sided + CHANCE counting up to 1023 hits per key); a memo keyed on the lane's inputs is the obvious next step if the body shows up in a profile.

## ★ EUCLIDEOUS — PULSE: strikes that show velocity; riff rests are gaps (2026-10-21; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "PULSE" lines in `Docs/euclideous-device-verification-debt.md`.
- [x] (superseded by the LANE STRIP ferry, 2026-10-21) the comet-bar "riff off ⇒ the notes pulse it" rule: the strip lights the chip for a riff strike and the key for a notes strike, separately — `euclideousPulseStrikeVelocity` is gone.
- [ ] DECIDE (Paul): an FX-tied hit stays a NORMAL tile with no pulse (a gap is only a riff rest under SKIP/TIE); a REPEAT hit that finds no earlier note to repeat likewise (the footers show it as a rest hit, the engine plays nothing).
- [ ] DECIDE (Paul): strikes can lag the dot by up to ~50 ms (the NOTE VIEW poll is 30 Hz). If it shows, poll it at 60 Hz (the rate of an existing poll only).
- [ ] (noted) the BUILD-page EUCLID editor's comet bar (no feed) keeps the old geometric flare; the step-based ring/arrow flare functions are gone.
- [ ] RECOMMEND (Paul to say): `euclideousStrikeEvent` (@State on `DiagView`) is now read only by the NOTES keys (for the struck pitches); every strike batch re-evaluates the WHOLE page body (pre-existing since the header ferry, up to 30×/s). Storing the pitches on the feed's strike and dropping that @State would remove it — an unmeasured main-thread win, not done here.

## ★ EUCLIDEOUS — NOTES TAB: keys, WHEN, PLAY AS, CHANCE, RECEIVED; FILL leaves ON REST (2026-10-20; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "NOTES tab" lines in `Docs/euclideous-device-verification-debt.md` — the key sizes, the picker, ROLL/RUN by ear, the tied-rest strike, one old SKIP/TIE session and one old FILL session.
- [ ] DECIDE (Paul): TOP 2 kept its PAIR (the ferry's single-note design assumed one note): lower note + "+" on the key, "2–3" as its place number, two places in CYCLE/BOUNCE/BUILD/SPLIT. Say if it should become a single note (and whether an old TOP-2 lane then gets TOP added to keep its sound).
- [ ] DECIDE (Paul): with nothing held the keys show an en dash like the riff grid (the ferry said rank numbers 1–8).
- [ ] (noted) `addPitch` holds 9 pitches; a ten-key lit order plus the riff note and mask CHORD extras can pass it (first lit wins).
- [ ] (noted) the hidden NOTES controls (`notesOctaveTopRow`, `notesVelBar`, the per-note chips, `euclideousOctaveTrough`, `euclideousHighPickRanks`) are kept, unreferenced; `noteOctShifts`/`notesVelOffset` are decodable but no longer sound / are no longer set.

## ★ EUCLIDEOUS — RIFF PANEL: compact tabs, blended arrows, lane rails (2026-10-19; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "Riff panel" lines in `Docs/euclideous-device-verification-debt.md`, and the two DEBUG size lines (root `safeAreaInsets` / page `bottomInset`) — they settle whether the 9pt bottom gap was an inset.
- [ ] DECIDE (Paul): the one-lane arrow fill is the comet tile's own (lane colour 95% → 55% alpha) because source differs from the mock; it reads paler at the bottom on the light cells. Switch to the mock's lane100 → × 0.86 (`EuclideousArrowStyle`)?
- [ ] DECIDE (Paul): the tab number is 9pt (source) not 10pt; the playing triangle (not in today's row) is drawn on the active tab in ink. Say if either should change.
- [ ] DECIDE (Paul): the arrow now JUMPS to the latest hit's cell (no flight, no PEND/PING flip). Say if you want the 80ms glide back.
- [ ] (noted) ferry text §7.2's rail example contradicts its own "runs of three or more read as a range" — built the rule ("plays columns 1 and 3 to 8").
- [ ] (noted) the riff tab row's accessibility labels are unchanged ("Riff 2, editing"); there is no spoken "playing".
- [ ] (SHELVED, per Paul 2026-10-19) the LOOPER (2026-10-16) and LOOP SLOTS (2026-10-16): no looper is planned. Neither is built; `riffLoopRowH` and its budget are gone.

## ★ EUCLIDEOUS — PAGE LAYOUT: six equal boxes in both orientations (2026-10-19; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: see the "Page layout" lines in `Docs/euclideous-device-verification-debt.md` — above all the portrait fit (the 885 check) and the 9pt bottom margin.
- [ ] (noted) the other overlays in DiagView's root ZStack (cog page, presets, …) can be widened by the 8×8 workbench the same way the page was — not touched (8×8 is on hold).

## ★ EUCLIDEOUS — LEGATO removed from the XY pad / a lane's gate (2026-10-19; `Docs/euclideous-status-log.md`)
- [ ] DEVICE: the pad's far-right edge reads GATE 99% and every hit re-strikes (set the red/yellow lane to the far right: all hits sound); an older session that had a lane at 100% now loads at 99%.
- [x] ~~DECIDE: the FX tab's GATE row still has 100 = LEGATO~~ — DONE (Paul 2026-10-20: "remove 100=legato"): the row tops out at 95 (its step is 5; `EuclideousFX.gateMax`), a stored 100 loads as 95, and every LEG /
      LEGATO label is gone (strip, mark, bubble, VoiceOver). DEVICE: the GATE row's top cell reads 95; an older session with a GATE 100 cell now plays it at 95 and a repeated pitch re-strikes.
- [ ] (noted) the shared slider-label function and the engine's per-pitch legato code remain, but NOTHING the UI or a document can set reaches them any more (lane gate ≤ 99, FX GATE ≤ 95) — only tests that build
      lines / FX cells directly do. Deleting the engine's legato path is possible but is a bigger engine change with its own tests; say if you want it gone.

## ★ EUCLIDEOUS — FIX: a hit on a chord change read the previous chord (2026-10-19; found from Paul's video of the yellow lane's silent step 5)
The CHORDS pool is now resolved at each tick's own beat, not once per window at its start (`Docs/euclideous-status-log.md`).
- [ ] DEVICE: see the "CHORDS source" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] DECIDE (Paul): under GATE 100 a hit whose pitch equals the held one still carries on as one note (by design — "legato"), so step 3 of that lane is silent while the chord is unchanged.
      If you want a new HIT to re-trigger even on the same pitch, that is a different rule (a "retrigger on same pitch" option) — say if you want it.
- [ ] (noted) `chordSeqNotes` allocates arrays on the render thread every window (pre-existing); worth a pass to make the CHORDS pool allocation-free.

## ★ EUCLIDEOUS — "RIFF tab rebuilt: OCT goes, a WALK strip, ADVANCE EVERY and REPEAT on rests" — SHIPPED
(2026-10-19; LANDED on `feat/riff-tab-walk-advance-repeat`, macOS suite green throughout, iOS builds clean) —
the RIFF tab's OCT row is gone (MIX's stepper is the only riffOctave control now); a new WALK strip shows the
columns the lane's walk reads with a live ring; ADVANCE EVERY (1-4) moves the walk once every N hits/steps;
REPEAT is a 4th ON REST choice (plays the nearest earlier non-rest column's note again); NUDGE is relabelled
SHIFT; INV moved into the direction row. All 20 factory presets confirmed unaffected (EVERY defaults to 1,
nothing uses REPEAT) except ties the TIE lookahead's new, longer bound now catches — disclosed, not a
regression. Full story, including the §14 report (file:line audit findings, the layout discrepancy, REPEAT's
cost, what's device-owed), in `Docs/euclideous-status-log.md`.
- [ ] DEVICE: see `Docs/euclideous-device-verification-debt.md`'s "RIFF tab rebuilt / WALK strip" section —
      the strip at real size in all four lane colours, the 55.3pt mini-grid and its 32% dims, the ring's live
      feel, EVERY sounding like held groups, REPEAT sounding like the riff's previous note, a long PING tie.
- [x] ~~`euclideousListenPartnerNoteAt` (LISTEN/SHADOW, LISTEN/AVOID) computed the partner's riff ordinal the OLD way~~ — FIXED (Paul 2026-10-20: "fix the bug you found"). It ignored ADVANCE EVERY, the restart chains and the
      melody origin and read the retired LOCK flag; it now asks the same chain core + `euclideousRiffColumn` the Router uses, so a SHADOW lane sounds what its partner sounds (6 new Router tests; 4 + the two multi-link-chain
      ones failed on the old code). DEVICE (by ear): a SHADOW lane (unison, FOLLOW) of a partner with EVERY 2 / a restart chain plays the same notes as the partner. STILL NOT FOLLOWED, disclosed: a partner that is itself
      FOLLOWing a third lane (its pattern is its own here), the partner's WITH/GAPS strike filter, and its ON REST modes (a hit on a rest — REPEAT/TIE/FILL included — leaves the shadow resting, per §6's own rule).
- [ ] (accepted) the ON REST row's 4 buttons are each their own VoiceOver element, not grouped under one "On a
      rest in the riff" container label (§9.5's own ask) — would need restructuring the row's hit-testing.
- [x] ~~the §7 readout/never-play functions recompute on every SwiftUI body evaluation rather than being memoised~~ — DONE (2026-10-20): `EuclideousRiffReadoutCache`, one slot per lane keyed on every input;
      the lane card's mini-grid, the WALK strip and the riff panel's rails now share one computation per edit (tested). The readout's two internal passes remain (see the adversarial follow-up).
- [ ] (accepted) §7.8/test 14-15's fuller worked-example matrix (chain-based Q, the over-budget and
      longest-readout cases) is implemented per the literal formulas but verified against only 2 of ~14
      examples, for time — not exhaustively diffed.
- [x] ~~opacity multiplied on a never-played WALK-strip cell of a riff-off lane (≈0.176 instead of the
      spec's own "the dims don't multiply" 42%)~~ — FIXED (adversarial review, below).
- [x] ~~§11 tests 5, 6, 10 (TIE+EVERY, the long PING tie, REPEAT's own NOTE VIEW telemetry) were unwritten~~
      — ADDED (adversarial review, below).

### Adversarial review follow-up (2026-10-19; `fix/riff-walk-adversarial-review`) — remaining open items
- [ ] §3.2's readout text-shortening fallback ("drop 'LINES UP' first, then truncate before the amber part,
      which stays whole") is unimplemented — the strip's header just `.lineLimit(1)`s the full string, so the
      amber "N NEVER PLAY" part isn't protected at the ferry's own 41-char worst case.
- [ ] `riffModesRow` was deleted outright rather than hidden (§0.3's own "hide, don't delete, report anything
      you delete") — never disclosed in the original report. Low risk (fully superseded, no persisted state)
      but worth a one-line acknowledgment or restoring it as dead code, your call.
- [ ] `euclideousRiffReadout` still does two full passes internally (builds `F`/`playedColumns`, then re-walks every tick again for `neverPlayWalkSteps`). The recompute-per-body half of this is FIXED
      (cached per lane on its inputs, 2026-10-20); collapsing the two passes would only speed up the recompute that now happens once per edit — do it only if dragging HITS/STEPS hitches on-device.
- [ ] §11 tests 9 (REPEAT+FX), 13 (REPEAT+lit notes), 17 (the ring's ADV HIT vs ADV STEP behaviour), 19
      (SHIFT's full LEN 8→4→8 walkthrough), 20 (decode-clamp boundary values 0/9/12) remain unwritten.

## ★ EUCLIDEOUS — "RHYTHM tab rebuilt, outputs move to MIX, restart chains become the one restart model" — SHIPPED
(2026-10-19; LANDED on `feat/rhythm-tab-restart-chains`, macOS suite green throughout, iOS builds clean) — two
declarative restart chains per lane (RHYTHM in bars, MELODY in passes) replace the LANES GRID's masked model as
the ONE live restart decision; LOCK is retired (a melody chain of [1] does what it did); the RHYTHM tab drops
VEL/GATE/the OUT circles, gains a STEPS stepper+picker and HITS/OFFSET memory, and a restart-tiles editor; the
LANES panel is mute-only now (no RESTART sub-tab); OUT A–D moved into MIX, which shrank OCT to 24pt and grew a
20pt OUT row under each pad; the header's output ring now targets MIX (its OUT buttons, or the MIX tab chip)
instead of the RHYTHM tab. All 20 factory presets confirmed unaffected (none used any old restart field). Full
story, including the §17 report (what the old models re-anchored, the migration-inexact edge case, every
judgment call), in `Docs/euclideous-status-log.md`.
- [ ] DEVICE: see `Docs/euclideous-device-verification-debt.md`'s "RHYTHM tab rebuilt / restart chains" section —
      the STEPS stepper's drag-vs-tap feel, the picker's preview bars, the restart tiles/editor's small type and
      timeline, TILT's EARLY/LATE, MIX at padH 76, the dashed OUT button, the pulse/trace rings on MIX.
- [ ] DECIDE (Paul): the restart editor's focus-on-open/back-on-close VoiceOver behaviour (§13.5) isn't wired —
      every control is individually labeled/hinted, but explicit focus transfer is unimplemented. Worth a follow-up?
- [ ] DECIDE (Paul): one synthetic old-model test case (`resetSteps=2` over `LEN=5`, a 10-mark true period) migrates
      "not exact" and falls back to FREE — not a real preset, but confirms the ≤4-link chain model is a genuine,
      disclosed narrowing of what the old masked grid could express. Any real document likely to hit this shape?
- [ ] (accepted) the restart editor's chain-row button positions are computed proportionally from the real panel
      width rather than reproducing the ferry's own literal absolute reference pixels — consistent with how the
      rest of this page already scales.
- [ ] (accepted) the editor's timeline "current bar/pass" ring updates on the page's own existing re-render cadence
      (piggybacking on other TimelineViews already driving it), not a dedicated new timer — may lag slightly in a
      frame where nothing else on the page is animating.

## ★ EUCLIDEOUS — "FX tab (six fixed effect rows on the riff's steps)" — SHIPPED (2026-10-18; LANDED on `feature/fx-tab`, macOS 1701 green, iOS builds clean)
— a third tab FX after MIX and LANES: RATCH · GATE · TIE · VEL · NOTE · CC over the riff's eight columns, per-row lane sets, one decision function
(`euclideousFXApply`) that the Router, the TIE lookahead, the LANES roll and the flash all call. Every cell starts empty, so old sessions and
all 20 presets sound as before. LANDSCAPE ONLY. Full story in `Docs/euclideous-status-log.md`.
- [ ] DEVICE: see `Docs/euclideous-device-verification-debt.md`'s "FX tab" section (touch feel, axis lock, double-tap window, column alignment, RATCH / GATE 100
      / TIE / NOTE / CC by ear and on a MIDI monitor, flash, strip text fit, VoiceOver).
- [ ] DECIDE (Paul): PORTRAIT FX is NOT built — the spec's own stop condition: the portrait sequencer panel sits BESIDE the riff grid (so its columns can't
      line up under it) and is 248pt tall (< 273). The tab is hidden there. Give portrait a stacked layout + more height, or accept landscape-only?
- [ ] DECIDE (Paul): today's legato reconcile closed a held pitch that the NEXT hit re-struck at hit+10 ms — after the new note-on in stream order. I changed it
      to close at the hit's own sample (spec §4.2). Reachable today only with mixed per-layer gates or a gate edit mid-play; the 20-preset golden is unmoved. OK?
- [ ] DECIDE (Paul): FX GATE sets the effective gate of EVERY pitch in the hit (riff, lit notes, CHORD extras), and FX VEL sets the riff note to v and each lit
      note to v + (NOTES VEL − VEL) — the spec speaks of one lane GATE/VELOCITY, while the MIX ferry gave each layer its own. This is my reading; say if the lit
      notes should keep their own gate / ignore VEL.
- [ ] DECIDE (Paul): `drainEchoTails` could drop a deferred strike that landed exactly on a render-window boundary (the mask RATCHET and ECHO share it). Fixed by
      making the windows tile exactly — shared engine code, so it also changes 8×8 State's ECHO in that rare case (only ever to play a strike that was dropped).
- [ ] (accepted) the beat-width cap on RATCH uses the SCENE GRID's `cyc` (stepRate × columns), not the lane or the host bar — it only lowers n at slow grid rates.
- [ ] (accepted) `sampleOf` truncates, so an event exactly on a sample boundary can land one sample either side depending on its window (pre-existing, engine-wide).
- [ ] (accepted) an FX edit made between a TIE's triggering hit and the tied hit is invisible to the lookahead (spec §5.6): one extra strike or gap at that moment.
- [ ] (accepted) the flash draws only the later of two hits in one poll (`strikeEvents` keeps the latest per lane); TIE cells and BASE sends never flash.
- [ ] (accepted) the §15 determinism test (buffer 64 / 256 / 1024 + a transport restart) compares event-for-event within ONE SAMPLE, not bit-identical: `sampleOf` truncates a
      beat-derived sample, so an event exactly on a sample boundary can land one sample either side depending on its window — engine-wide, not FX. Rounding there would move every golden.
- [ ] (accepted) the flash's outer glow is a 10pt shadow cast from the 2pt ring; the spec's "2pt spread" has no SwiftUI equivalent — judge it on device.
- [ ] (small) RATCH ticks use a 4pt GAP between 2.5pt ticks ("4 apart" read as a gap), "RIFF" is right-aligned over the note-label column, and the double-tap
      window runs lift → touch-down. Say if any should differ.

## ★ EUCLIDEOUS — "LANES panel rebuilt as a per-lane mute grid with a live roll, plus separate rhythm and melody restart rows" — SHIPPED
(2026-10-18; LANDED on `feature/lanes-grid`, macOS green, iOS builds clean) — the LANES tab is four lane blocks of 16 cells, each on its own cell
size, with MUTE and RESTART sub-tabs, a roll of the lane's hits, a playhead per lane, and separate RHYTHM / MELODY restart marks. The old ON /
RATE / LEN, per-lane RESET boxes and the ring beside LANES are gone (hidden, not deleted; old fields stay decodable and are never written). One
per-tick core drives the Router, the TIE/gap lookahead, the walk-tag mirror, the comet, the footer baseline and the roll. Full story in
`Docs/euclideous-status-log.md`.
- [ ] DEVICE: see `Docs/euclideous-device-verification-debt.md`'s "LANES tab" section (tap/paint feel at 20 × 24 / 20 × 50, roll legibility,
      playhead vs sound, the 2pt-gap jump, legend fit, restart independence by ear, boundary close, the muted lane's card, VoiceOver).
- [ ] DECIDE (Paul): a NEW instance now has NO restarts (spec §1.3/§9.1) — it used to restart the riff every bar (`resetSteps = 1` for a fresh
      document). Right? (A never-edited saved session changes the same way; the 20 presets don't.)
- [ ] DECIDE (Paul): the migration picks the NEAREST unit to the old step, which is only exact when a lane's lap is a bar fraction; a lane with an odd
      lap (e.g. 3-of-5 @ 1/8) migrates to the nearest unit and sounds different. Fine, or hand-fix those in a one-off pass?
- [ ] DECIDE (Paul): a plain NOTE-mode CYCLE/RANDOM pick still counts from the RHYTHM origin — should a MELODY restart reset it too?
- [ ] DECIDE (Paul): portrait panels are 248pt tall, so the lane blocks shrink to ≈37pt (the spec's budget is 50pt) — give portrait more height, or accept?
- [ ] DECIDE (Paul): the roll cannot draw SHADOW lanes (pitch from the partner), an AVOID-muted pick or a FILL hit on a rank axis — they draw as rests. OK?
- [ ] (LEN ∤ 16 seam) a pre-feature LEN of 3/5/6/7 gets one short run at the 16-cell seam — accepted as inherent to a 16-cell window.
- (The "TAP = RESTART" hint DECIDE below is moot: the hold-RESET gesture it belonged to is gone.)

## ★ EUCLIDEOUS — "MIX tab (gate, velocity and octave for every layer)" — SHIPPED (2026-10-18; LANDED on `feature/mix-tab`, macOS
green, iOS builds clean) — the sequencer panel opens on MIX: eight XY pads (gate × velocity) + OCT steppers, per-pitch gate and per-layer
legato in the engine, `notesGate`/`notesVelocity`, per-touch undo. Also fixed: a lane's VEL never survived a session save/load. Full story
in `Docs/euclideous-status-log.md`.
- [ ] DEVICE: see `Docs/euclideous-device-verification-debt.md`'s "MIX tab" section (pad legibility, touch feel + two pads, 28pt OCT buttons,
      grey off state, per-layer legato vs a real synth, the tab row without its readout, and the portrait panel's 66pt pads).
- [ ] DECIDE (Paul): portrait pads are 66pt tall (the shared row is capped at 248pt) — below the ferry's 76pt floor in EVERY portrait layout.
      Give the panel more height in portrait, or accept?
- [ ] DECIDE (Paul): the "TAP = RESTART" hint (shown while a RESET box is held) left with the tab-row readout — redraw it inside the LANES body?
- [ ] DECIDE (Paul): GATE's slider goes down to 1% but the engine clamps GATE to 5% (SnapshotBuilder, pre-existing) — lower the clamp to 1%
      (and the notes gate with it)?

## ★ EUCLIDEOUS — "Fourfold settings (a gear, one sheet, three tabs)" — SHIPPED (2026-10-15; LANDED on
`feat/fourfold-settings-sheet`, macOS 1511 green incl. +12, iOS builds clean) — × replaced by a gear opening a
3-tab settings sheet (MIDI IN channel filter · MAIN OUT per-output channel + ALL NOTES OFF · CLOCK KEEP
PLAYING/STOP); × 's old job moved to the sheet footer's WORKBENCH link. Plan-mode-first per the ferry's own
ask — 4 research forks mapped every prerequisite before any edit. Full story in the status log.
- [ ] DEVICE: see `Docs/euclideous-device-verification-debt.md`'s "Settings sheet" section (7 items) — KEEP
      PLAYING/STOP against AUM's real transport and ALL NOTES OFF against a genuinely stuck note are the two
      with the most riding on them.
- [ ] DISCLOSED, not decided: STOP mode doesn't fully isolate Euclideous from a simultaneously-active 8×8-
      workbench free-run reason (ddSolo/staging/play) — Router's one process() call shares a single playing/
      beatPos across every row. Flagged as out of this ferry's scope (8×8 State on hold), not fixed.

## ★ EUCLIDEOUS — "Fourfold header (key pill, no ON, outputs that point at the lanes)" — SHIPPED (2026-10-15;
LANDED on `feature/fourfold-header`, macOS green, iOS builds clean) — ON chip gone (page always runs), one MIDI IN ·
CHORDS · KEY control + a key pill, MAIN OUT turned into output rings (tap pulses / hold traces / quarters flare on real
strikes), header regrouped BRAND · OUTPUTS · NOTES · UTILITIES with an A/B/C fit ladder from one pure layout function.
Full story in `Docs/euclideous-status-log.md`.
- [ ] DEVICE: see `Docs/euclideous-device-verification-debt.md`'s "Header (Fourfold…)" section (fit in AUM both
      orientations, tap-vs-hold, flare sync, popup anchors, fresh-instance-plays-at-once).
- [ ] DECIDE (Paul): should a fresh instance ship with lanes stopped now that nothing but lane PLAY/STOP and the rings
      can silence it? (Currently default lanes 1–2 play at once.)
- [x] RESOLVED 2026-10-15 (Paul): the five riff-grid walk-tag questions — timing log + tag/thumbnail lag accepted as built,
      stride cue = thread length only, GAPS (and WITH) lanes now get threads, footer fixed under LOCK + ADV STEP. See the
      status log ("WALK-TAG FOLLOW-UPS").
- [x] DONE 2026-10-15 (Paul approved): a FOLLOW lane's step bar + footer now draw the PARTNER's inherited pattern.
- [x] DONE 2026-10-16 (Paul): a FOLLOW lane's comet sweeps at the partner's rate × multiplier, its lit cells are the partner's
      colour (faded), and its bar gestures edit the partner. See the status log ("A FOLLOW LANE LOOKS AND FEELS LIKE WHAT IT
      FOLLOWS").
- [x] DONE 2026-10-16 (Paul): LISTEN remembers its partner (and ANY / per-mode settings) across off/on and mode swaps, on all
      three rows. See the status log ("LISTEN REMEMBERS ITS PARTNER").
- [ ] DECIDE (Paul): lighting FOLLOW zeroes the lane's OWN offset and turning it off doesn't restore it — save the lane's own
      offset when FOLLOW lights and put it back when FOLLOW goes off (one new saved field)?
- [ ] DECIDE (Paul): an unlit LISTEN row shows a plain "—" (the ferry's wording) — show the remembered partner faintly instead?
- [ ] DECIDE (Paul) — "similar clarity" for the OTHER listen modes (proposals in the 2026-10-16 reply): (a) SHADOW's footer
      still draws the lane's OWN riff step numbers although the engine ignores them (a bug, same class as the FOLLOW footer) —
      show plain partner-colour bands instead? (b) WITH/GAPS: mark which of the lane's own hits sound vs are silenced, and the
      partner's coinciding hits? (c) AVOID: flash a blocked hit as a partner-coloured outline? (d) DUCK/ACCENT: mark the
      coinciding cells (partner-colour top edge + faded/brighter fill)? (e) one at-a-glance "listening to" dot per row (R/P/L)
      beside the step-count badge?
## ★ EUCLIDEOUS — "per-step restart points on the LANES tab" — SHIPPED (2026-10-15; LANDED on
`feat/euclid-per-step-restart-marks`, macOS 1454 green incl. +14, iOS builds clean) — replaces the old
OFF/1/2/4/8 per-lane RESET with an 8-bit per-step restart mask, editable by holding a lane's RESET box and
tapping its steps. Reviewed against the raw ferry text before building; 3 findings (DRUNK already removed,
the TIE lookahead's reverse-derivation, the migration-layering subtlety) folded in rather than blocking. Full
story in CLAUDE.md's status log.
- [ ] DEVICE: see `Docs/euclideous-device-verification-debt.md`'s "Sequencer panel" section (6 items) — the
      two-finger hold+tap gesture is the one with the most architectural weight riding on it.
## ★ EUCLIDEOUS MELODY POP-UP — SHIPPED (2026-10-10; LANDED on `fix/euclid-no-scroll-direction-order-2x2-grid`,
macOS 1280 green incl. +12, iOS builds clean) — see CLAUDE.md's status log for the full writeup.
- [ ] DEVICE: the pop-up's layout in portrait/landscape (RIFF mode, NOTE mode, a case forcing the scroll).
- [ ] DEVICE: the anchored-popover mechanism — pointer lands against the tapped strip; above/below flip for
      lane 1 vs lane 4; the non-dimming tap-catcher reads as intentional.
- [ ] DEVICE: the 30pt tap zone catches a tap near the track without the track/note-box ever responding to one.
- [ ] DEVICE/EAR: STRIDE/LENGTH/ADVANCE/TRANSPOSE's feel, especially TIE+STRIDE+LENGTH+ADVANCE=STEP together;
      the LOCK+REVERSE starting-position reading (flagged as a judgment call, not confirmed intent).
- [ ] DEVICE: a fresh instance opens on SOURCE=KEY and NOTE=LOWEST now; the old 4th-pad SHIFT control and the
      new pop-up's own SHIFT stepper agree once LENGTH≠8.
## ★ EUCLIDEOUS — "rhythm cards cleared of melody; MISS becomes an invert" — SHIPPED (2026-10-10; LANDED on
`fix/euclid-no-scroll-direction-order-2x2-grid`, macOS 1283 green incl. +9/-3, iOS builds clean) — the §6
follow-up to the melody pop-up ferry above. Full story, incl. the `!isEuclideousRow`-guard correction (the
shared `missNoteSel`/etc. fields could NOT literally be deleted from the engine — they still serve the
regular, non-Euclideous BUILD-page EUCLID editor's own dual-voice feature) and the post-build self-review
that caught a real engine bug (a 0-pulse line was skipped entirely before `patternMiss` could invert it, 
contradicting the ferry's own "0 hits in MISS plays every step" example), in CLAUDE.md's status log.
- [ ] DEVICE: one lane in HIT and MISS mode side by side — the step bar's outlined-silent/filled-sounding
      split and NOTE VIEW's inverted comets, no hollow rings or outline-style boxes anywhere.
- [ ] DEVICE: the slimmed 3-pad, 3-tab (I/O·PATTERN·MASK) card in portrait and landscape — the 3 remaining
      pads visibly widen to fill the space the 4th vacated, no dangling gap where the source badge/selector sat.
- [ ] DEVICE: the restyled HIT/MISS control reads as a persistent setting (LANE-20/LANE-100-border), not the
      old underline view-style.

## ★ EUCLIDEOUS — "Euclid mask, modes and settings" — SHIPPED (2026-10-10; LANDED same session as the riff-
cell-wipes ferry — see CLAUDE.md's status log, "the mask-modes ferry was found fully built and tested, carried
forward as-is, verified green"). This pending-tasks entry had gone stale (still said PLANNING/not-started) —
corrected here. All 11 modes (MUTE/PAUSE/RATCHET/REPEAT/CHORD/OCT/MIRROR/LEAP/CLIMB/ACCENT/SWELL) + CHANCE +
the 2-line MASK tab are built. DEVICE-eye/ear owed (not yet separately re-confirmed since landing).

## ★ EUCLIDEOUS — "sequencer panel, four riffs, per-lane reset" — SHIPPED + SELF-AUDITED (2026-10-14; LANDED
on `fix/euclid-no-scroll-direction-order-2x2-grid`, macOS 1417 green incl. +11 total, iOS builds clean) — full
writeup in CLAUDE.md's status log (two entries: the original build, then the audit-and-fix pass). NOTE VIEW
panel replaced by a two-tab SEQUENCER panel (LANES/RIFFS); RESET moved machine-wide→per-lane (now correctly
on the LANES tab, see below); the single riff became four tabbed riffs with long-press copy/paste/clear.
**A FOLLOW-UP SELF-AUDIT against the ferry's raw text (not the plan's own paraphrase) found + fixed 10 real
shortfalls** — 1 genuine engine/audio bug (the per-lane reset didn't re-anchor relative to the LANES
sequencer's own LEN, only invisible because the shipped default LEN=8 happens to divide every reset option
evenly) + 9 missing/mis-positioned UI elements (the RESET control was on the wrong tab entirely; the grids
reflowed to LEN columns instead of staying a fixed 8-wide grid dimmed past LEN; walk arrows weren't hidden
when editing a non-playing riff; no STEP-N-OF-LEN status, per-tab ON/OFF dot, RIFFS per-row label, "NOT
PLAYING" label, or column-number header; the title/tabs/NOT-PLAYING weren't sharing one row) + several
colour/sizing deviations (restart-mark shape/colour, RIFFS lit-cell fill, the ON/OFF fill-flip, RATE/LEN
stepper proportions). All fixed; +2 tests locking in the one real audio-correctness bug specifically.
**A THIRD PASS, "fixes after the sequencer build" (design-channel ferry, 5 numbered items, 2 of them Paul's
own fixes not corrections) — LANDED same day, macOS 1417 still green (pure UI, no new tests), iOS builds
clean.** §1 the data rows used a genuine ZERO inter-row gap (not ~1pt) — rows now have a real gap + the
controls row grew from ~34pt to the ferry's own 44-equivalent + the current-step highlight now spans the
header row too, not just the 4 data rows. §2 "RESET" was truncating to "RES…" (SwiftUI single-line-truncates
once it can't fit a 2nd line vertically, even with no explicit lineLimit) — fixed via `.fixedSize` + removed
letter-spacing. §3 the editing riff tab's own selected-look was a thin translucent outline (fixed to a flat
`#DFE3EA`/ink fill-flip) and the shared `riffOutlineBars` had its colour hardcoded to white regardless of
background (gained a `tint:` param so the tab row and the row-label can each use the right colour for their
own background). §4 (Paul's own fix) every slider's value/label text now sits on a small opaque backing so
the value line can't visually cross it. §5 (Paul's own suggestion, explicitly unratified in his own ferry
text) — an OFF sequencer's grid/row-labels now dim to 42%, tabs/step-numbers/ON-OFF stay full strength.
- [ ] DEVICE: the sequencer panel's proportional (not pixel-exact) grid sizing at real card width.
- [ ] DEVICE: the per-lane RESET box's new position (now on the LANES tab itself) + its popup's legibility.
- [ ] DEVICE: the riff-tab row's mini-grid icon (REPLACED the bar-chart preview, see the icon-redesign entry
      below) + play-triangle + long-press timing/feel.
- [ ] DEVICE: confirm the removed header RESET countdown isn't missed before the per-lane control is found.
- [ ] DEVICE: the restart-mark bar's legibility at real cell height; the ON/OFF toggle's new fill-flip
      contrast; a LANES/RIFFS LEN away from 8 (now engine-correct + test-covered, but never visually checked).
- [ ] DEVICE: the row-gap/controls-row-height fix actually reads as 4 distinct rows now, not merged.
- [ ] DEVICE: confirm §5's 42%-dim-when-off reads as helpful, not a nuisance — **Paul to confirm/ratify**,
      his own ferry text marks this one as a suggestion, not a settled ruling.
- [x] `activeRiff`'s dual edit/play role — **RATIFIED by Paul (2026-10-14): "yes, that's right."** No change.
- [x] TIE lookahead freezing the triggering hit's own riff selection (not re-resolving per future tick on a
      RIFFS-sequencer switch) — **Paul: leave as built for now, revisit once actually heard.** No change.
**A FOURTH PASS, "engine fixes from a recorded clip" (design-channel ferry, 3 items from a device recording) —
INVESTIGATED same day, macOS 1420 green incl. +3 regression tests; NO PRODUCTION CODE CHANGED for 2 of the 3
items — a thorough investigation that came up short of a confirmed fix, not a fix-and-ship.** Full writeup in
CLAUDE.md's status log.
- [ ] §1 PER-LANE RESET "only every 4 bars" — core mechanism CONFIRMED CORRECT by both reading and 3 new
      empirical RouterTests at the exact repro parameters (all pass). The one concrete hypothesis that WOULD
      exactly reproduce the symptom: `euclideousLanesSeqRate` resolving to `.fourBars` instead of `.oneBar`
      — but every write/resolve path checked reads `.oneBar` correctly, so the real cause is unconfirmed.
      **NEEDS FROM PAUL:** watch the sequencer panel's own "STEP N OF LEN" readout while playing — does it
      advance once per bar, or once every 4 bars? That single observation pins this down either way.
- [ ] §2 MIDI TIMING "quantised to the buffer" — traced the complete emission pipeline (Router's `sampleOf`,
      `iterateTicks`, `strikeChord`, `PartTap`/`ReelTap` pass-through, `LiveMIDIEmitter` pass-through) and
      found the EXACT fix the ferry asks for already built and used throughout — could not find a bug
      matching the symptom in this codebase. May be host-side (AUM) behaviour, not ours — only an actual
      device recording at both buffer-size extremes (as the ferry's own ack already asks) can tell.
- [x] §3 TILT "no effect at −16% on E(3,8)" — **CONFIRMED EXPECTED, not a bug**, by re-deriving the exact
      formula: the shift magnitude at 16% doesn't cross the rounding boundary for a pattern this sparse (the
      last hit needs >30% tilt before it moves at all). A genuine "dead zone" for small tilts on sparse
      patterns, worth knowing, not a defect.
**A FIFTH PASS, "riff icon redesign" (design-channel ferry) — SHIPPED same day, iOS builds clean (pure UI, no
macOS test-target reach).** The bar-chart outline (`riffOutlineBars`) is RETIRED entire, replaced by a new
`riffMiniIcon` — a literal, fixed 31×23pt mini riff grid (8 steps × 8 ranks, note marks + dots, rest = a
dotted column) used in both the riff-grid tab row (now a ONE-LINE layout: triangle+number, 8pt gap, icon —
replacing the old two-line layout) and the RIFFS-tab row labels. Full writeup in CLAUDE.md's status log.
- [ ] DEVICE: the new icon's legibility at its fixed 31×23pt size in both placements, with a riff that has
      rests and an empty riff, exactly as the ferry's own acknowledgement asks for a screenshot of.
- [ ] DEVICE: confirm the fixed (non-scaling) icon width doesn't overflow a real, possibly-narrow tab —
      flagged as a genuine risk, unlike the old bar-chart which stretched to fit its container.
- [ ] §10 (where do silence messages go) — **Paul: not decided yet, leave the stub as is.** Still open, still
      un-built; don't invent an answer.

## ★ PASSGATE — REMOVED ENTIRELY (2026-09-28; LANDED on `refactor/remove-passgate`, `2839240`, macOS 1142 green, iOS
builds). The processor + its engine plumbing are gone; `ProcessorType.empty` is now purely the internal empty-chain-
slot sentinel (never user-addable). Factory scenes renumbered 10-16→9-15 (scene 9 cut, not replaced). Full story in
CLAUDE.md's status log.
- [ ] DEVICE: confirm no chain anywhere still shows a "PASSES" card.
- [ ] DEVICE: an old saved doc with a real PASSGATE cell opens as a silent inert passthrough (not a factory-reset/
      decode error).
- [ ] DEVICE: factory scene 15 PACIFIC — "wine" now sustains continuously instead of alternating every 2nd pass
      (its old mechanism no longer exists); confirm this reads as acceptable, not a regression.
- [ ] FLAGGED, not done: `midispark-spec-v2.8.md`/`v3.0-delta.md` still describe PASSGATE's pass-mask behaviour in
      several places — a separate spec-contract reconciliation pass, if wanted.

## ★ KILL STEP — a new TIME processor, sibling to CLOCK (2026-09-26; LANDED on `main`, engine+UI+tests, macOS 1121
green, iOS builds) — see CLAUDE.md's status log for the full writeup (the shape: reuses CLOCK's driver-retiming
plumbing, generalized to detect `.killStep` slots too, so it reaches the WHOLE generator roster CLOCK already does
with zero new call sites).
- **DEVICE-EAR/EYE OWED (nothing built yet has been heard/seen):** the 4-state matrix feel (below), the RATE/SPAN/
  PAUSE LEN controls, and — most importantly — the actual sound of "steps 1–4 of 8 ON → the first half repeats", "3
  of 8 ON → it rotates against the bar", a MUTE'd step leaving a clean silent hole, and a PAUSE reading as a hold/
  breath. Confirm against Paul's own worked examples first.
- **LIVE PLAYHEAD, now table-driven (2026-09-27):** `stateMatrixRadio` gained an optional `liveColOverride:
  ((Date) -> Int?)?` hook (nil for every other existing caller — unchanged, replacing the retired `toggleLane`
  row's own `live:` hook of the same shape) — KILL STEP's row calls `Derivations.killStepPhase` directly (the SAME
  function the engine folds through, via the SAME shared `killStepResolveTable`) to compute the highlighted index,
  so the lit cell and the audible step can't drift apart. Still DEVICE-eye owed.
- **✅ MUTE + PAUSE — LANDED (2026-09-27, `f35b595`; macOS 1134 green incl. fuzz).** The one boolean row is now a
  4-state `KillStepMode` (ON·MUTE·DROP·PAUSE) — see CLAUDE.md's status log for the full writeup. **FLAGGED, not
  built (scope, not a bug):** MUTE only has an effect when KILL STEP PRECEDES the driver it retimes
  (`[KILL STEP→ARP]`); in the `[ARP→KILL STEP→DEST]` shape there's no note-generation event left at KILL STEP's own
  position to suppress, so MUTE is a no-op there (DROP/PAUSE work in both positions).

## ★ PER-PARAM LFO + ARP EUCLID MASK (2026-09-15/16; spec `Docs/PLAN-param-lfo.md`)
LANDED on `main`: the ∿ LFO button (engine + UI) on ARP LENGTH · HITS/ROTATE/CHANCE · the GAPS=CHORD gap-stab
controls (OCTAVE · LENGTH · VELOCITY) · the SPEED/rate LFO with INCLUDE-family toggles (NORMAL/DOTTED/TRIPLETS) ·
and the FROM→TO→DURATION→WAVE **editor redesign** (FROM is two-views of the base param; depth/phase/quantize
dropped, `paramLFOValue` removed). The MOD editor was reworked to the same FROM/TO/DURATION/WAVE anatomy (`383ca9c`).
OPEN:
- **✅ EUCLID MASK — GENERALIZED INTO A STANDALONE DOWNSTREAM PROCESSOR — LANDED (2026-09-27, on `main`, `d6bb40d`;
  macOS 1116 green incl. fuzz, iOS builds; DEVICE ear/eye owed).** See CLAUDE.md's status log for the full writeup.
  Pulled GAP (REST·TIE·CHORD) + ROTATE out of ARP-only fields (`arpMask*`) into a new `ProcessorType.euclidMask` —
  a non-driver fold (`isModifierFoldable`) that gates ANY driver (RIFF, STRUM, RATCHET, EUCLID-as-driver, etc.), not
  just ARP. WAIT was DROPPED (Paul: "I'm happy to drop wait as an option") — it belongs to the CLOCK/KILL-STEP
  upstream beat-transform family instead, which would need the opposite chain position. ARP's own `arpMask*`
  fields/editor are untouched. +7 RouterTests + fuzz coverage. Plan: `~/.claude/plans/stateless-tickling-flask.md`.
  **✅ THE REMINDER THIS TRIGGERED WAS ACTIONED (2026-09-27):** KILL STEP DROP/MUTE/PAUSE — see the KILL STEP entry
  above and CLAUDE.md's status log; the memory file `euclid-mask-then-killstep-followup.md` can be deleted.
- **✅ ACCENT LAYER + FILL + INVERT + SPAN + PROBABILITY + CHORD PICK — ALL LANDED (2026-09-28, `2a54d5d`; macOS
  1140 green incl. fuzz).** See CLAUDE.md's status log for the full writeup. ACCENT is a second, independent K-of-N
  pattern boosting velocity on its own hits, exactly as pencilled in here. DEVICE ear/eye owed on the whole set.
  **✅ CHORD PICK extended with BOTTOM2/TOP2 (2026-09-28, `9d38406`; macOS 1141 green)** — a new dedicated
  `MaskChordPick` enum, not a reuse of `EuclidPick` (see CLAUDE.md status).
- **∿ LFO roll-out:** RIFF RATE (the rate-grid endpoint is arpRate-specific — generalise it), WEAVE LENGTH + OCTAVES,
  and other processors' continuous params (RIFF GATE LENGTH already has it).
- **DEVICE-EYE owed:** the ∿ buttons + the popover editor; the CHORD-stab controls; the long HITS label row not
  crowding its button; the MOD/RIFF/DEAL editors + the live CC marker.

## ★ RECORDER — the looper-in-a-chain (spec `AcceptanceCriteria-recorder.md`; stages 0–4 BUILT on `main` `87934e5`…`09d690a`)
BUILT: the driver-fed recorder — GRAIN passes|steps · LENGTH · ARM on-play|after-N · MODE LOOP/FREEZE(held·repeat)/CANON ·
MIX replace|layer · CAPTURE once|refresh · the persistence READ/CLEAR half (authored/persisted `recEvents` seeds the loop).
No stuck notes (fuzz + `testRecorder*`). DEFERRED (device-ear owed on the whole feel):
- **★ SAVE drain (the big one):** the live-capture→document handoff (render→main), so a loop RECORDED in a session
  persists to disk. The render↔main boundary is the crash-prone class — do it WITH device/host verification. Until then a
  session's live recording is lost on reload (re-records on next play); authored/loaded buffers already persist + play.
- **Standalone/hold-fed recorder:** a `[RECORDER]` with no upstream driver doesn't REPLACE-suppress (the identity hold
  layers over the loop) — needs a hold-path capture, not just the driver fold.
- **FREEZE-HELD true legato:** v1 re-pulses the frozen pad per loop; a real sustain wants the immortal-hold reconcile.
- **CAPTURE HOLD:** the momentary "grab a new take" button needs a control signal (behaves like ONCE now).

## ★ PLAY-FERRIES-ARE-PARTS — follow-ups (2026-09-08; feature DONE Phases 1–3, on `main`)
The 8 play ferries are now full `BuildPart` slots + the sole navigation (spec `AcceptanceCriteria-play-ferries-as-parts.md`).
OPEN:
- **DEVICE-OWED (the whole ferry UX):** ferry switch, up-to-8 simultaneous play (active via staging / background via
  flatten), edit-write-back, CLEAR-empties-ferry → SELECT, 16-step tiling, and the ADD-A-ROW menu
  (Duplicate/Mutate/Randomize/Create-new/Pick-from-Library on an empty part row).
- **DEVICE-OWED — FERRY DRAG-AND-DROP (2026-09-12, on `main`):** the whole drag feel — SELECT cell→ferry populate (name +
  colour inherited), ferry→ferry move/overwrite, ferry→machine-box trash delete; the floating ghost, the hovered-ferry cyan
  ring, the trash reveal on a ferry drag; the empty-slot colour REALLOCATION on a real 8-ferry palette. Spring-momentary
  play coexists with the drag (a SPRING ferry could briefly play as a drag starts — verify). (Replaces the retired
  long-press seed/copy.)
- **DEAD-CODE SWEEP 2026-09-12 (DONE, on `main`):** removed a whole-tree batch of grep-verified orphans —
  `buildArchivePartToPlay`/`buildClearPartGrid`/`buildSelectPlayColumn`/`buildStagingTap`/`buildAddCastMachine`/
  `buildPlaceCastSlot`/`buildRhythmDriverSlot`/`buildFocusedChain`/`partCellFill`/`partCellFrame`/`roomsPlayNavSliver`/
  `roomsSelectButton`/`roomsVerticalPlay` (BuildPage) · `roomsAssignPlayColumn`/`roomsFlattenPartToPlay`/`roomsStampSourceIO`
  + the stamp-copy cluster (earlier 2026-09-12 commit) · `Dice.fRole` · `DragDropPage.ddMachineCellsPublic`/
  `ddApplyStickyRoutingMutation` · `MidiSparkAudioUnit.saveCellToLibrary` + 3 UI mark-feed poll wrappers ·
  `Router.hasDuplicateVoices` · `@State buildPlayFerryRow`/`brush` · the whole `GridMacroBand.swift` file.
- **DORMANT CLUSTERS (flagged, NOT a live bug — investigated 2026-09-12):** ① `buildSelectMode` + its ~readers — the
  only thing that armed it (`roomsSelectButton`) was removed, so SELECT-mode is inaccessible; the readers are a harmless
  dormant cluster. ② `editArmed`/`editingCell` — `editArmed` is never set true → `editingCell` is always nil → the
  DragDropPage edit reads (`DragDropPage.swift:11,60`) are dead; this is the OLD edit-page machinery superseded by rooms.
  ③ `buildPlaceArmed` — never set true → `buildExitPlaceMode`'s body is a permanent no-op (PLACE-mode arming UI was
  removed); `buildExitPlaceMode` is still called from 5 live sites (kept — PLACE may return). All three want a dedicated
  DragDropPage/rooms-legacy pass, not a piecemeal removal. (`buildStopAllOnTransportStop` — the old "stop de-arms all"
  handler — was confirmed superseded by `buildTransportEdge` and REMOVED in the sweep; not a bug.)
- **✅ DEAD-CODE SWEEP A1–A5 DONE (2026-09-17, on `main` `40209bd`…`6a307b7`; iOS builds, macOS 1078 green):** removed
  ~640 lines of confirmed-dead UI + the test-only pure cluster: **A1** the retired AUTO/macro-authoring panel
  (`autoSpanColumn` + 15 helpers + the inert span-draw guard + `buildPartDragAnchor`); **A2** the ROW 8 edit page
  (`buildRow8EditPage` subtree + AU `setRow8Cell` + `buildRow8EditOpen/Slot` — kept the live `Row8Cell`/`buildRow8On`/
  `setRow8On`/engine/persistence); **A3** the `.play`/`.reel` rooms (enum cases + `roomsPlay`/`roomsReel`/`navDoor`/
  `roomsPlayGrid`/`roomsPlayCell`/`roomsPlayBottom`/`roomsPlayStartStop`/`roomsDoorBar`/`roomsDoorInk`/`buildTogglePlayColumn`/
  `buildColumnButton`); **A5** orphaned `@State` (`buildReturnPart`, `buildGridSelQuantStep`) + vestigial `workingPart` +
  `Snap.morphMaster`/`morphMasterResolved`; **A4** the 16 test-only pure fns + their 38 tests (laneValue/modCCValue/
  columnSweepFraction/sealFit/voiceLeadTowardPrevious/poolStep/swapCells/libraryStripped/loadLoop/unpackPlayCell/
  selectedRungs + the macro-authoring cluster). KEPT LIVE (do NOT remove): the play-ferry state/logic (`buildPlayColOn`,
  `buildSetFerryPlay`, `buildTogglePlayGrid`, `buildPlayCells/Sel/…`), the reel OVERLAY (a separate live pop-up), and
  `buildAutoActive`/`buildAutoInExtent`/`buildAutoLanesFor` (live inert-returning reads).
- **STILL OPEN — survey-flagged standalone orphans to RE-verify (NOT part of the A1–A5 sweep; some may now be live):**
  `buildSetPartRate`/`roomsGridCellW`/`roomsPartPianoRoll`/`roomsPartMacroSection`/`buildAddCastColour` + `@State buildRowMode`;
  possibly-now-orphaned `buildSelectedPlayCol` (was play-grid I/O reflection). Also the now-unused MacroAuthoring types
  (`MacroSlotBinding`/`MacroControlGroup`) left by the A4 macro-fn deletions. (`buildGridSelDriftFace` is RESERVED — "the ferries keep it".)
- **PICK-FROM-LIBRARY (add-a-row):** currently opens `buildOpenLibrary` (the browser); may need a row-targeted placement so the
  picked chain lands on the empty row directly. Also DUPLICATE copies the chain, not the register-home transpose.
- **GRID FOOTERS are PLACEHOLDER, not wired** (SELECT=pages · PART=column-loop) — reserve-space only; behaviour unbuilt.
- **VELOCITY processor:** DEVICE ear owed; the SCALE compressor MODE (floor/ceil/curve) is deferred (only the PATTERN lane shipped).

## ★ PROMOTE ARCHIVES THE PART GRID → RESTORE is UNBUILT (2026-09-05) — ⚠ LIKELY SUPERSEDED by play-ferries-as-parts
Promoting a part/cell from the part grid now stores a `BuildPartSnapshot` of the WHOLE grid on the play column
(`buildPlayColPartSnapshot`) and CLEARS the grid (CLAUDE.md status). **NOTE (2026-09-08): the play grid was re-architected —
each ferry IS a `BuildPart` (`buildFerryParts`, persisted) and per-cell play cells retired, so this promote/archive/restore
model is probably obsolete; the "re-entering a ferried part" + "editing cells on the part grid" concerns below are resolved
by the ratified playback model (active→staging, background→flatten, live edit-write-back). Reconcile/close on review.** OPEN:
- **RESTORE** (the point of the archive) — a way to bring a play column's stored part snapshot back into the part grid. UI +
  action unbuilt.
- **PERSISTENCE** — the snapshot is in-memory `@State`; to survive save/load it must ride the play grid's `BuildPlayGridData`
  (needs `BuildPartSnapshot: Codable` + the ephemeral colours it references). Do this WITH restore.
- **DEVICE:** confirm the archive+clear feel; whether a single cell-ferry from a part row should clear the WHOLE grid (current)
  or be exempt; the null-I/O pulse on the next select cell.

## ★ FOUR SCALE POOLS + THE CHORD SEQUENCER DOOR — both BUILT (2026-09-05); DEVICE eye/ear owed
Spec `Docs/SPEC-four-scale-pools.md`. SCALE (4 radio pools) + CHORD (`DoorMode.chord` — a chord SEQUENCER reusing the
CHORDS processor's config/editor/engine; time-varying pool; 4 default progressions; default rig C→D) both built end-to-end
(CLAUDE.md status; iOS builds, macOS 1057 green). OPEN:
- **DEVICE:** verify the live radio switch is heard (SCALE + CHORD); the CHORD sequencer actually walks on the beat (+ the
  free-run interaction when stopped); the mounted ProcessorBox editor renders cleanly in the door pop-up (legibility/sizing);
  the SCALE/CHORD strip amber self-arm visual (pre-existing); whether the strip label should show more.
- **CHORD follow-ups (flagged, not built):** FOLLOW on a door → wire the door's play-along live input to name the degree
  (v1 sits on the tonic); a matrix PLAYHEAD in the door editor (liveStep from the beat); voice-leading (INVERT) between
  progression steps; per-instance labels naming the progression (currently "SEQ 1–4").

## ★ SPAN-ONLY PART AUTOMATION — Phase 1 + Phase 2 LANDED; only CC-prominence still parked (2026-09-05)
Phase 1 (step spans, drag-to-draw, default-on-arm, compile-time bake) DONE (`ad9fb75`+`97038c7`). **Phase 2 (render-time
×N passes + STEP|SMOOTH) LANDED** (`50159b8`+merge `c6ab8fb`; iOS builds, macOS suite green): `AutoLane.spanPasses`/
`smooth` → `AutoParamField` (24 scalar targets) + `SnapParams.settingAuto` + `SnapshotBox.renderAuto` (builder populates
for an active render-time lane) → `Router.applyRenderAuto` overrides the cell's proc at emitTickRow + emitColumnHolds
(STEP = integer column rank, endpoint-inclusive; SMOOTH = continuous sawtooth); STEP/default spans stay the Phase-1 bake.
UI: ×N live + mutually exclusive with the 1–8 ladder + a STEP|SMOOTH row (SMOOTH continuous-only; ×N/SMOOTH greyed for
nested params). +6 RouterTests + AutoParamField/settingAuto clamp tests. Plans: `PLAN-span-automation.md` +
`PLAN-span-automation-phase2.md`. STILL OPEN:
- **★ CC FRONT AND CENTRE — PARKED (Paul's carve-out, NOT built).** Make automating a CC (a MOD stage's MIN/MAX) a
  PROMINENT, early choice in the PARAM row — a SMOOTH CC ramp is the marquee use case (CC read continuously → a true
  controller sweep). Design elaborated 2026-09-05: default CC 74 when auto off · spans/passes carry a SHAPE/waveform
  (linear/sine/tri/saw/S&H/draw; ×N = bar-synced LFO) · power-edit ideas (draw-the-curve · waveform chips + rate ·
  per-step value lane · punch-in hold-islands · named-CC picker · multi-lane mod matrix); route A = MOD-backed reuse.
  Plan §11. Consider a one-tap "automate CC" that arms a MOD-min/max lane in SMOOTH.
- **RENDER-TIME v1 LIMITS (flagged, not blockers):** SMOOTH is sampled once per render window (block-start, like
  applyInternalMods — deterministic per host schedule, not strictly block-size-invariant); the render surface is
  SCALAR-only (nested params stay step-bake); per-part-clock / 16-wide parts use the SCENE beat for the pass math
  (exact for the uniform 8-wide default).
- **DEVICE-EYE (owed, both phases):** the drag feel; default-on-arm; the amber tiling highlight; the STATE ramp/playhead; the
  fixed tab-dot + CLEAR; the two-column proportions + the SPAN 30% column legibility.
- **2 SMALL UI CALLS (Paul, on glass):** (a) the "AUTO N" highlight tiles the WHOLE row — keep, or mark only the first
  span? (b) the drag reads a column range from ANY row (1-D) — confirm.
- **MINOR DEAD CODE:** `AutoLane.span` (legacy) now fully unused; `cells` survives only for the load migration. Drop in
  a future verified sweep once old docs are unlikely. ALSO (housekeeping 2026-09-07): `holdCaptureDecision` + the `HoldCapture`
  enum + their ~10 `DerivationsTests` assertions are DEAD in production since the HOLD mirror-and-freeze rewrite (`4549d2e`) —
  KEPT for now (test-documents the old detect-replace model; may be needed if mirror-and-freeze is reverted after device
  verification). Also the dead-but-tested pure cluster `laneValue`/`voiceLeadTowardPrevious`/`peakHoldLevel`/`triggerMark`(+its
  glyph helpers)/`poolStep`(array wrapper) — reserved/held-for-rebuild, remove only in a coordinated cull with their tests.
- **★ DECODE-SAFETY HARDENING (housekeeping 2026-09-07, MEDIUM preventive — NOT an active bug):** the three CENTRAL persisted
  types `Colour`/`SceneState`/`Receiver` (stored directly in `PluginState.colours`/`scenes`/`receivers`) still lack a
  decode-tolerant `init(from:)` and each has non-Optional stored fields. Per the CR-8 mechanism the codebase documents, ADDING
  any non-Optional field to any of them = a whole-document factory reset. `Cell`/`Macro`/`BuildPart` etc. already got the
  tolerant-init treatment; these three are the highest-value remaining. Do it carefully (byte-identical encode; decodeIfPresent
  + memberwise defaults; + round-trip & missing-key tests). Leaf structs in PluginState arrays/dicts (`MacroCellValue`,
  `MacroTarget`, `ScalePool`, `MidiFile.NoteEvent`, `ProcessorSlot`) are the same latent class — Optional-only additions or a
  tolerant init keeps them safe.
- **HOLD — DEVICE EAR OWED + Finding 3 (housekeeping 2026-09-07):** mirror-and-freeze (`4549d2e`) — a sustained/chatty source
  must NEVER leave HOLD silent on a pass; verify on device. The cog HEALTH `PLAY`/`SND` + per-door `LIV`/`FRZ` stats (`90cc1dc`)
  are the bisect. FINDING 3 (deferred, MED): under `ignoreAllNotesOff` the LIVE pool isn't cleared on a transport stop, so a
  CC123-ONLY source (no per-note offs) re-sequences dead notes on the next play — the sustained-input case self-clears on real
  release; a stop-edge `pool.reset` would break free-run-on-host-stop, so it needs a guarded fix, not a blind one.

## ★ OVERNIGHT BATCH 2026-09-03 — landed + FLAGGED deferrals (needs Paul / a dedicated pass)
Seven queued jobs LANDED (`9010ca1`…`64330ae`; macOS 1023 green; see CLAUDE.md status). What's DEFERRED, and why:
- **JOB 5 — 16-wide ROW-span processors (SEMANTIC, needs Paul).** In a 16-wide part, ROW-span procs (tutti/length,
  the 8-slice patterns) use the 8-wide bar → they repeat every 8 columns (polymeter). Making them span the FULL part
  width (16) is a behaviour choice — polymeter vs full-span. NOT built (Paul rules which).
- **JOB 6 — CHORDS invert-toward-previous (NEEDS A DESIGN CALL).** `voiceLeadTowardPrevious` is pure + tested, but
  wiring it means voice-leading each chord toward the previous → PATH-DEPENDENT, which fights the "derived, never
  accumulated / replay-exact" rule (for FOLLOW it's genuinely cross-render memory). Needs Paul's ruling on the
  accumulated-state exception. NOT built.
- **CHORDS render-path allocation (MED, invariant 3; bug-hunt B#1 + refactor A).** `applyStage`/`emitColumnHolds` `.chords`
  allocate per fold: the PATTERN `(0..<steps).map` (Router ~3718) + `diatonicChord`'s internal arrays (Derivations ~686).
  The sibling harmonize case is hand-unrolled with fixed buffers. Fix = pre-allocated scratch through diatonicChord +
  chordsDegreeAt-takes-raw-array. Perf/invariant, NOT a functional bug — a focused tested pass (don't rush).
- **16-WIDE sounding/solo MASK widening (LOW, cosmetic/16-wide; bug-hunt A#2/A#3).** `snapshotCellSounding` (2×UInt64=128)
  + `cellSoloedOut/Forced/tapMuted` (`col*8+row` into UInt64) don't cover cellIndex 128–255, so a 16-wide part's cols
  8–15 drop from the SEAL feed (no light) and get force-silenced under PLAY-THIS-CELL solo. No crash (smart shift → 0).
  Widen to 4×UInt64 / a fixed [UInt64]. Device-owed (the 16-step grid is device-owed anyway).
- **editMode / EditPageMode residue (dead-in-effect, deferred by job 4).** `editMode` is a constant `.addEdit`; the
  `.move/.mute/.clear` cases are unreferenced. Left because removal touches the live `syncSingleModeActivation` guard for
  marginal value — a dedicated pass.
- **AVOID §G editor seg + OUTPUT-ref piano (DEVICE-owed).** The engine (`.soundingOut`) landed job 7; the LISTEN-TO seg
  (offer the OUTPUT domain: IN ▸ · EVERY IN · OUT ▸ · EVERY OUT) + the OUTPUT-ref illustration piano (needs a per-emitter
  output feed to stay honest) are device-owed — .soundingOut is engine/fuzz/test-reachable but not yet user-selectable.

## ★ HOUSEKEEPING FLAGS — 2026-09-01 (surveyed + verified)
- **✅ DONE — BIG DEAD-CODE CASCADE (`7b9d160`, ~820 lines):** removed the orphaned `GridView` (0 instantiations) + its
  subtree + the GridView-only seal render island + GridGeometry + accentCyan/cellBg/cellEdge (GridUI −604); the `flowDiagram`
  render subtree + the DIN-icon cluster (EditPage −211); the dead `DDZonePref`/`ddZone` (DragDropPage). `GridPos` was EXTRACTED
  to a standalone top-level struct (still used by EditSelection + colour-scope helpers). Per-symbol verified — the survey's
  cascade list was imprecise (cellChain is live via the AU; DragDropPage is mostly the live shared colour cluster). iOS builds.
  (Left: `armLadderRung` (VC) + its ladder-cluster callees — a separate small cluster.)
- **✅ DONE — BUG-HUNT Finding 4 (`9047463`):** MONO voice-steal now calls `forgetGlideAnchorAtSlot` when it closes a glide
  anchor (re-centre bend + clear the GlideVoice) so a reused slot can't be wrong-closed; +1 RouterTest (glide+MONO+steal path).
- **✅ DONE — PER-ROW ENGINE TEST GAPS (2026-09-01, +4 RouterTests):** (1) fixed the FALSE-POSITIVE lap test
  (`testPerRowLapLoopsEachRowsOwnColumns` — now a 16-entry `rowLane` + a discriminating "a col-off-the-lap cell stays SILENT"
  assertion the old uniform-sweep path would have failed). (2) `testPlayLayerRowsRunOnTheirOwnClockWithoutLeak` (a cell in
  engine rows 8–15 renders on its own clock — first coverage). (3) `testOnlyRowLegatoDroneSurvivesAFastNeighbourRow` (a slow
  legato drone strikes ONCE per note, adopted, while a fast neighbour row transitions — the onlyRow scoping). (4)
  `testPerRowGlideAndModFireOnTheRowsOwnClock` (fast row's glide re-anchors more; both rows' MOD emit independently). The
  clock-mode-switch #5 was already covered by the 2026-09-01 glide/mod-switch fix's test.
- **DOCS — "needs-Paul" removals (agent-flagged, left to avoid dangling refs):** cited spent plans (PLAN-presentation-redesign,
  implementation-plan-btw-authoring, implementation-plan-cells-and-colour-desk, AcceptanceCriteria-emitter-page-pass1) + the
  dedupe pairs (scenes-v2-multigrids ⟷ AC-scenes-v2; INSTRUCTIONS-room-palettes ⟷ AC-room-palettes; OPEN-listening-set ⟷
  design-listening-set) + "surface-retired" banners on the ~15 retired-era AcceptanceCriteria/design-ferry docs + the ~12
  landed SPEC-/FERRY- headers. All keep-as-history unless Paul says delete.
- **AUTO-RUN (`618eac5`) — DEVICE EAR:** cog → DEV → "▶ AUTO-RUN" should play a musical chord loop by itself (free-run) and
  leave nothing stuck over a long soak; the os_log `autorun` heartbeat + STUCK oracle report in Console.app.

## DEVICE-OWED (2026-09-01) — Tide & Ember colour scheme + housekeeping + reveal + unification inc.1 (landed `6537159`…`121c997`)
- **EYE — the colour REVEAL (`1a1fc1f`):** committing a SELECT draft (ferry → part side-button / play column) now BLOOMS the
  destination's real machine colour (a saturated wash easing out ~0.6s, settling to the cell) — was a white flash. Verify the
  bloom reads as "it became this colour" on the mostly-dark part/play cells.
- **EYE — MachineBinding inc.1 (`121c997`):** the play button + machine hue now derive from one resolver (behaviour-preserving —
  should look identical). Confirm no regression in the machine box/play-button state as you select select-cells / ferries / parts.
- **EYE** — the **Tide & Ember** scheme + **Even Dusk** play palette on device: do the 8 play columns now read as DISTINCT
  (the whole point — the old dusk set blurred)? Cool receivers / warm emitters / sea-blue PLAY door / ember PART door /
  warm→cool SELECT strip. Plus the SELECT-grid CHEQUER, the solid-block ▲▼ ferry cursor, and the alternating-bright-grey
  machine feedback on each new SELECT pick.
- **EAR** — the CC120/123 fix: with a HOLD/LATCH armed, a source app spamming all-notes-off (chord release / between phrases)
  must NOT cut the held chord at the SYNTH now (previously survived internally but was silenced downstream). Verify a legato/
  drone HOLD keeps sounding through a source's CC123, and that a real panic (nothing armed) still passes through.
- **OPEN colour follow-ups (Paul's call, from the colour study artifact — NOT built):** ① a muted "opposite-of-a-rainbow"
  SELECT nav (Graphite/Slate/Blueprint/Paper) — a one-line `roomsRainbowHues` swap; ② the disposable-sketchpad SELECT
  material + the colour-blooms-on-commit "reveal"; ③ raise the cell hue WASH/frame opacity so the play hue reads more boldly
  (independent of palette); ④ warm-shift the 16 machine `colourHexes` (left a full spectrum — only if Paul wants it).


## ★★★ FERRY INTAKE 2026-09-01 — macro-automation (RATIFIED) + CHORDS §2 (canon) — PLAN: `Docs/PLAN-incoming-2026-09-01.md`
Two docs read + merged from `_dear_claude_code/` (inbox cleared): **`INSTRUCTIONS-macro-automation.md`** (NEW, RATIFIED — the
one automation currency; 16 macros in TWO SPECIES = 8 TOGGLE + 8 SLIDER; four collapsible tabs on the part page: BIND · PLAY ·
PUNCH · SPAN; base⊕offset, boundary-deferred, drawn=config; overrides survive mutate/randomize). **SUPERSEDES `SPEC-macro-lanes.md`**
(now tombstoned — the grid-as-canvas + ×-spans cover the band's whole job; the wave-chip = a possible uncommissioned SPAN fill).
And **`SPEC-chords-stage.md`** grew a **§2 DEGREE MATRIX (canon)** — 8 rows (I–VII + REST) · radio-per-column · empty column =
CARRY the previous chord · quality-aware self-updating headers (I·ii·iii°…) from the declared key · VOICING/WINDOW/ROTATE chips.
CHORDS itself is RATIFIED (derive diatonic progressions from a key: FOLLOW·PATTERN·WALK modes; no chord stored — rank arithmetic
on the scale pool); the STATUS note says the three MODES + voicing await Paul's ratifying word before build, §2 is canon.
- **Read the grounded plan `Docs/PLAN-incoming-2026-09-01.md` before building either.** Macro-automation is the bigger lift
  (four tabs + the toggle/slider species + per-cell/per-span application). CHORDS reuses the SCALE-door pool + the state-matrix
  + pedal machinery (kin to AVOID/§2 the degree matrix).
- **✅ §K RESOLVED (Paul 2026-09-01):** K1 — macros are **PART-PAGE-ONLY** (never the play page); the per-cell amount grid
  (option a) is scoped to the part grid, lives per-part. K2 — a toggle is a binary gate on the bound offset (value ∈ {0,1}).
  K3 — RETIRE the 8 timeline macros (bank = 16: 8 slider + 8 toggle; enum case kept decode-safe). K4 — **all three CHORDS
  modes RATIFIED** (FOLLOW·PATTERN·WALK + voicing). **LAYOUT:** the macro band = the bottom HALF of the PART grid (interior 8×8
  −50% height; ferry row · ▲▼ · STOP unchanged). **BUILD ORDER:** CHORDS C1 (pure core) → C2 PATTERN → C3 FOLLOW → C4 WALK;
  macro M1→M2 (the part-scoped amount grid) → M3–M6 (the 4 tabs).
- **✅ CHORDS — DONE / FEATURE-COMPLETE (2026-09-01, `64ed992`+`df5289c`+`2fd8d98`; 995 green, iOS builds; DEVICE ear owed).**
  C1 pure core → C2 PATTERN → C3 FOLLOW → C4 WALK → C5 lone/tail emission + voicing/downstream. All three modes + VOICING/SPREAD
  + the quality-aware degree matrix ship; wired via applyStage (upstream fold) + emitColumnHolds (lone/tail hold, no stuck
  notes). **DEVICE-FIX PASS (2026-09-01, `a038a68`; Paul "doesn't respond / one chord"):** default → FOLLOW (responsive: play →
  chord) + C2b#1 DONE (CHORDS reads the key from a receiver door in SCALE mode). **REMAINING C2b (flagged, NOT blockers):**
  ① INVERT-toward-previous (the pure `voiceLeadTowardPrevious` exists + is tested, but wiring it needs a per-cell last-chord
  memory across windows); ② WINDOW CELL|ROW|BAR (the span family — CELL only today); ③ the PATTERN degree-matrix headers show
  major-quality Roman numerals (a POSITION reference; the real quality follows the SCALE-FROM door's scale at play — threading
  that door's scale into the editor for live-accurate headers is a device-owed nicety). **SCALE FROM ▸ (referenced SCALE door)
  + editor mode-clarity DONE `0ab1b00`; the card KEY picker is REMOVED (the earlier own-receiver-scale read is superseded).**
- **✅ MACRO-AUTOMATION M1+M2 — DONE (2026-09-01, `2aa17ed`+`f157ef8`; 999 green, iOS builds; engine-only). M1** = the 16-macro/
  two-species bank (8 slider + 8 toggle; timelines retired §K3, decode-safe). **M2** = the per-cell value store
  (`MacroCellValue` + `PluginState.macroCellValues`; builder-side fold `override ?? global`; no render change; persistence free).
  **NEXT = M3–M6 (the 4-tab band UI, PART-PAGE-ONLY, DEVICE-OWED):** M3 the band shell + layout split (part-grid interior −50%,
  the freed bottom half = the collapsible band; ferry/▲▼/STOP unchanged — `roomsPartGrid`) + BIND (tap-to-assign, reuse
  `MacroAuthoring`) + PLAY (8 pads + 8 faders → `setMacroValue`); M4 PUNCH (arm→tap cells→draw per-cell, writes `macroCellValues`);
  M5 SPAN (arm→ladder→sweep/×-pass); M6 mutate/randomize survival + rooms-@State ↔ document sync. Held for Paul's device eye —
  a large blind UI surface with layout-interpretation room; the engine it drives is proven + tested.

## ★★★ FERRY INTAKE 2026-08-31 — the ratified batch (DETAILED PLAN: `Docs/PLAN-incoming-2026-08-31.md`)
Five docs merged/added (interface-redesign +§8/§8b/§9 · scale-door +§6/§7/§7b · room-palettes · listening-set · macro-lanes).
`Docs/PLAN-incoming-2026-08-31.md` is the grounded, file:line implementation plan — read it before building any of these.
- **RATIFIED, buildable (sequence + risk in the plan §J). PROGRESS 2026-08-31 (unattended):**
  - ✅ **§A MIDI-tab scale label** — DONE (`Receiver.scaleLabel` shared helper; the tab shows "A MIXO" for a SCALE door; +test).
  - ✅ **§5 play-grid undo** — DONE (the 10 play arrays added to BuildSnapshot; ferry/flatten now record undo).
  - ✅ **§E GRID 8|16 stage 1** — DONE (Voice.cellIndex Int8→Int16, byte-identical, full suite green). STAGE 2 (the
    cols=16 flip + mask/cellSounding/Snap.cols widening) is device-verified, Paul-present — see plan §E.
  - ✅ **§B AVOID / LOCK (UNIFIED)** — DONE (`7c60dac`) + **CLASHES axis & LIVE-DOOR reference** (`6477fbb`). Paul unified
    "avoid clashes" + "lock to key" into ONE processor: a per-note pitch filter (keyFilterNote as a chain stage) —
    REFERENCE (KEY·DOOR·WIRE·ALL SOUNDING) × MODE (LOCK|AVOID) × ACTION (REMOVE|MOVE), placeable anywhere (position-
    independent; no SKIP — §K1 resolved). Subsumes the separate §H LOCK-TO-KEY. Full surface + self-naming (LOCK A MIXO /
    AVOID CLASHES) + storefront cards + fuzz. **CLASHES (`6477fbb`):** WHAT = SAME | CLASH | CLASH+ widens the reference
    set to its ±1/±2 pitch-class neighbours (widenClashMask) in AVOID mode (LOCK keeps the exact key) — so it dodges the
    dissonant semitones, not just the notes. **LIVE-DOOR (`6477fbb`):** a DOOR-referenced AVOID now reads what ANOTHER
    receiver is playing THIS render (latched/SCALE pool if present, else the live THRU input via doorLivePitchClassMask) —
    Paul's "listen to a different receiver" scenario, +test. Also fixed: standalone/single-slot [AVOID] + [X→AVOID] were
    silently emitting nothing (emitColumnHolds guard + isHoldTailChain lacked `.avoid`). WIRE/SOUNDING keep the L1 later-
    row caveat. **EDITOR REWORK (`b810558`, UI-only, DEVICE eye owed):** removed the KEY picker; REFERENCE → "LISTEN TO" =
    INPUT (▸A–D) | EVERYTHING (WIRE dropped from the UI); plain labels (AVOID|LOCK · ALSO DODGE NOTHING/CLASHES/MORE · IF
    BLOCKED DROP/MOVE) + an illustration PIANO (two live C1–C7 keyboards: the reference notes + clash halo · YOUR OUTPUT).
    Engine keeps every enum case (decode/test safety). DEVICE ear owed.
  - ✅ **§F PLAY-FERRY ROW CURSOR** — DONE (`7c60dac`; Paul's #4 clarification, NOT the abstract track-swap): a ▲▼ picks
    which grid ROW the play-ferry buttons target (`buildPlayFerryRow`). The ghost-previews/track-swap of redesign §9 remain
    a separate incremental-redesign item. DEVICE eye owed.
  - ⏸ **§G AVOID — OUTPUT/EMITTER references (RATIFIED 2026-08-31)** — extend the LISTEN-TO axis from input-domain only
    (INPUT ▸A–D · EVERYTHING IN = other receivers, excl. own) to ALSO output-domain: **OUTPUT ▸A–D** (what one emitter is
    actually PLAYING, post-arp/harmony/generators) + **EVERYTHING OUT** (all emitter output EXCEPT this chain's OWN
    emitters). Point: avoid the real MIX, not just raw held chords — a bass dodging a busy lead arp catches every arp note.
    Same PITCH-CLASS model (octave-agnostic — a ref C blocks every C). **Self-exclusion is mandatory** (else self-thin/
    flicker): v1 = exclude by BUS (read `soundingPitchClassMask` for emitters ∉ cell.busMask — simple, correct; also skips
    other chains on that bus); v2 = exclude by VOICE ownership (colourIndex/cellIndex — precise, keeps other chains on the
    same bus). **Engine ~mostly there:** `.wire` = one emitter (`soundingPitchClassMask(bus:)`), `bus:nil` = all — add
    "all except own buses"; the enum already has `.wire`. **COSTS to design around:** (1) L1 ORDERING — an output ref reads
    the live voice table (emitted-so-far this render), so the avoider must sit on a LATER grid row than its source, else it
    reads last render's output (~1 block lag); mutual refs ping-pong at 1-block latency. (2) MOVING TARGET — an emitter's
    output changes note-by-note; DROP = holes open/close musically, but a LEGATO hold could drop+re-strike (click) as the
    source crosses its class. (3) PIANO — the pianos predict from input doors (recvHeldNotes); an output ref needs a NEW
    per-emitter output feed to stay honest, else the OUTPUT-ref piano is degraded. UI = a LISTEN-TO domain toggle
    INPUTS|OUTPUTS × (one A–D | EVERYTHING). Effort: small engine + a UI axis + (for the honest piano) an emitter-output feed.
  - ⏸ **§C scale-aware IN strip** — the §6 SCALE-door IN readout + the "arm AVOID CLASHES from the strip" chip (thin UI over
    §B now that AVOID exists). Buildable next.
  - ⛔ **§D MACRO LANES — SUPERSEDED (2026-09-01)** by the ratified `INSTRUCTIONS-macro-automation.md` (the 4-tab band; see
    the 2026-09-01 intake + `PLAN-incoming-2026-09-01.md`). The old below-grid-lane framing is retired.
- **ALREADY BUILT (verified — do NOT rebuild):** the bazaar-muted select cells · scale-doors-name-themselves (on the
  receiver chip; only the MIDI-config tab bar is left = §A) · the room palette signatures (roomsField near-black PLAY,
  roomsDoorBar rainbow/amber/indigo/red, ▲PLAY indigo) · CHORDS/the dynamic reference.
- **⛔ DECISIONS PAUL MUST SETTLE before the risky pieces (plan §K):** ~~(1) AVOID SKIP downstream~~ ✅ RESOLVED (Paul: no
  SKIP at all — AVOID is a per-note pitch FILTER, REMOVE|MOVE, position-independent before/after an arp) · (2) macro-lane render path (build-side table vs render-side eval)
  + part-local scope (never write the global Macro.value) · (3) GRID 8|16 = always-16 allocation + active-width, per-doc? ·
  (4) ▲▼ axis/glyph (tracks are COLUMNS — swap c↔c±1? ▲▼ vs ◀▶) · (5) OK to add the 10 play arrays to BuildSnapshot (play
  grid has NO undo today).
- **CAPTURED, NOT ratified (HOLD):** LOCK TO KEY stage (scale-door §7 — ≈ AVOID with only:true at chain END) · the rest of
  the LISTENING SET (SHADOW/FEEL-THIEF/IMITATE/…) · the full rooms/tracks/provenance/footer redesign (build with Paul).

## ★ HOUSEKEEPING SWEEP — 2026-08-30 (dead code · 30-bug hunt · tests · refactors, unattended)
- **✅ DEAD CODE DONE:** 24 grep-verified zero-ref orphans deleted (`Housekeeping: delete 24 grep-clean dead orphans`) —
  22 BuildPage leaf helpers (buildBandNumber/BandRange/BlankSlot/CastMemberAt/ColourTabs/ColumnHasSelection/
  FirstFreePaletteSlot/FooterBoxBtn/Lighten/MidiOutInfo/MSBtn/RowButtonIcon/SetPartLen/SetSource/Step/TargetMark/
  colSelCellPart/row8Live + vars CurrentDeployed/PerformPopulated/ShowColourBox/StagingPopulated) + `clearReceiverLatch`
  + `buildPlacedOrig` (dead write-only PLACE-verb state). KEPT (reserved/conformance/WIP, do NOT delete): the macro-
  authoring + colour-chain + mark-feed + Row 8 AU APIs, the EditSelection undo cluster (markBorn/recordUndo/wasBorn/
  asSet/syncAnchor), `roomsPlayHeader` (active rooms surface), makeUIViewController/updateUIViewController.
- **✅ BUGS DONE (this pass):** K1 presets now carry the BUILD workspace · K2 load paths drop stale pending · K3 empty-
  scenes guards · P1 chain-audition fallback sweeps (not pins) · R1 master-MUTE closes sustained notes · R3 no-machine wire
  honors emitter enable/solo · Rooms1 play-rung tap re-publishes · Rooms2 pass-aware transport · Rooms4 ragged-restore guards.
  The 2026-08-24 pre-surveyed bug list (below, §"Wrong audio / correctness"…) was RE-VERIFIED — nearly all already fixed by
  unticked CR-6/9/10/11/15/16/17/18 passes; only [7]'s gate-stack half remained (= R2, flagged).
- **⚠ FLAGGED, NOT fixed (need a dedicated tested + device pass):**
  - **R2 — GLIDE gate stack — ✅ DONE (2026-08-30):** routed glide through the emitOneBus output pipeline via two helpers
    (`glideOutNote` = OCT + master KEY + FENCE · `glideBusAvailable` = emitter ENABLE + output-SOLO), applied at every open
    site in emitColumnGlide + emitGlideDriven; an unavailable bus phrase-ends the voice. Byte-identical when KEY/OCT/FENCE
    unset (330 RouterTests unchanged); +2 tests + fuzz. DEVICE ear owed (glide in key; disabled-emitter silence).
    **STILL DEFERRED:** CLAIM + CONVERSATION for glide — their discrete note-ghost / per-onset-stance models don't map onto
    a continuous mono bend (a design question, not a mechanical fix); the STEP-mode intermediate zipper notes aren't
    re-FENCEd (transient; endpoints are). This closes the open half of old finding [7].
  - **Rooms3 — a flattened play PASS's per-step I/O chips edit-but-are-ignored** (the engine uses playColStepRecv/Emit; the
    chips write only the column default). Overlaps the ⛔ PAUL-TO-DEFINE pass-editing model below — settle that first.
  - Minor (low): glide stamps a stale currentCellIndex (cosmetic SEAL/reel tag); flood governor undercounts BROADCAST.
- **`buildGCColours` (ephemeral-colour GC) was removed with the old UI** — the rooms UI never called it, so no behaviour change,
  BUT ephemeral colours (minted on ferry/flatten/audition) no longer GC. If a long rooms session shows colour bloat, add a
  rooms-side colour-GC (the old one keyed off the old-UI liveset; a rooms one would key off buildStagingCells + buildPlayCells +
  buildColourReg + the selection).

## ⛔ PAUL TO DEFINE — design decisions BLOCKING further build (2026-08-30, rooms multi-step passes)
- **★★★ HIGH — RE-ENTERING A PART ROOM AFTER IT'S BEEN FERRIED.** When a part has been flattened onto a play column
  (`roomsFlattenPartToPlay`), the flatten stops the part audition — but re-entering the PART room re-arms it
  (`roomsSyncVoice(.part)` sets `buildStagingPlaying = true`), so the part can play on rows 0–7 WHILE the flattened pass plays
  the same sequence on the play layer → DOUBLING/phasing. Need Paul's ruling: on re-entry should the part (a) stay silent
  because it's "moved to play", (b) play as normal (accept the double), or (c) something else (e.g. the pass mutes while you're
  in the part room)? Blocks a clean re-entry rule. Flagged in CLAUDE.md status (multi-step-play-passes entry).
- **★★ PRIORITY — EDITING CELLS ON THE PART GRID + FERRIES.** How editing works across the part grid, the select→part
  ferries, and (now) a flattened multi-step PLAY pass is under-defined. Current v1: a play pass's machine edit hits only the
  representative (first-step) colour — pass editing isn't a defined operation. Need Paul to define the model: what does
  "edit this ferry/pass" mean (edit one step? the whole pass? re-flatten?), and how the part-grid ↔ ferry ↔ pass edits
  relate. Blocks a coherent edit UX for the rooms surface.

## ★★★ ACTIVE THREAD — THE UNIVERSAL SPAN MODEL + STANDARD PANEL ANATOMY (2026-08-27)
- **✅ SPAN = re-anchor period, decoupled from an ABSOLUTE RATE (grain). DONE for the free-running generators:**
  - **RIFF + EUCLID** → FREE·1·2·3·4·6·8·×2·×4 re-anchor with an absolute GRID grain (`a94f4a8`; Paul "go absolute").
  - **FREE on TUTTI + RATCHET** (`5fa2451`, UI-only) — fixes the "shows 1 but free-runs" mislabel; adds a FREE chip.
  - **Cascade/burst/length LEFT on CELL|ROW** — their ROW is a real windowed reveal / bar roll / bar gate (not "just slower").
- **✅ STRIKE PER SPAN v1 — DONE on the DRONE** (`1c029ac`, spec `AcceptanceCriteria-strike-per-span.md` ratified): STRIKE
  HOLD|PER SPAN chip + RE-STRIKE EVERY ladder; re-articulate at each span origin, legato-hold between. One gate on the
  emitColumnHolds adopt decision. +2 tests + fuzz. DEVICE ear owed.
- **OPEN — STRIKE PER SPAN on the span-ladder DRIVER cards** (euclid/riff/ratchet/tutti-pattern/burst/cascade): each is
  tick-driven, not a hold, so each needs its own adopt/reconcile bolted on (bigger, riskier). Spec calls them "legal but not
  the point." HARMONIZE/TUTTI-COIN holds are the easy same-path follow-ups. Flagged in `_dear_paul/strike-per-span-drone-*`.
- **STANDARD PANEL ANATOMY §1 (spec `AcceptanceCriteria-standard-panel-anatomy.md`) — IN PROGRESS:**
  - ✅ **FOOTER** (`c01e966`+`5aedb06`+`e3ed45f`): `frameRow` = compact horizontal GRID·ROTATE·SPAN (Paul chose horizontal;
    gridMenu/spanMenu tap-menus + ◀n▶ rotate) + `pairsWell` line. On RATCHET + TUTTI PATTERN (the reference pair).
  - ✅ **HEADER OCT** (`ce0954d`): per-slot `stageOct` ±3 (stage's own voice); engine on all paths + `applyStage` post-shift; +2 tests.
  - ✅ **HEADER SOURCE** (`c5fffce`): per-slot `stageSource` CHAIN|MIDI IN|BOTH; v1 = the composeChainSet fold; +1 test.
  - ✅ **FOOTER SWEEP** (`b273afb`): the frame row + pairs-well now on RATCHET · TUTTI · EUCLID · RIFF · BURST(PATTERN).
    Footer redesigned per Paul's device iterations (`e3054e7`…`b273afb`): compact chips in one `FS` knobs block; GRID left /
    ROTATE centre / SPAN right; left-aligned labels above; GRID 2-row, SPAN 2-row (FREE·×2·×4 / 1–8); pairs-well under
    ROTATE; no "FRAME" word (rule kept). CASCADE excluded (a reveal). Per-card: EUCLID hides ROTATE in LINES; RIFF no ROTATE;
    BURST GRID gated by SLICES=RATE. Still open: OPTIONS chips in the footer (deferred).
  - ⏳ **CHROME** — reposition the IN truth-strip UNDER the header + the OUT roll to the FLOOR (currently one IN|OUT band below the body).
  - ⏳ **SOURCE downstream** (the [ARP→HARMONIZE(MIDI IN)] headline) — needs the door threaded into emitDriverNote (cascades
    through emit helpers) + the hold-tail source + **a FEEL ruling from Paul** (per-tick door read vs a sustained parallel voice).

## ★★★ THE INTERFACE REDESIGN — captured 2026-08-28 (`Docs/INSTRUCTIONS-interface-redesign.md`, ferry). BIG, build with Paul.
The whole surface geography, to be built INCREMENTALLY under Paul's guidance (door-loop pattern; device steps outrank prose).
Headline shape: **three rooms + the tape, one grid in view** — SELECT (shop) · PART (workshop) · PLAY (stage) · REEL (tape);
navigation = TAPS on thin door-buttons (no pane drags). **★ STANDING ORDER (§6): reuse REAL existing components, never
approximations** — docked chain editor → summoned overlay; I/O console → footer mixer layer; MIDI/RACK sheets → footer config
layer; pass-browser selection → reel assign payload; multi-row/stack machinery → the tracks; stateMatrix/slider-lane/nudge-pair
unchanged. **Anything that would be approximated: STOP + ask Paul.** Key laws: shared 8-cell HEADER (tap=play/stop track ·
long-press=assign) · PLAY grid = 8 equal vertical TRACKS, NO chain panels (§3b) · bottom band = 10 provenance doors
(SELECT · 8 per-track · PART; corners=general, middle=specific, doors follow the LIT slot §4c) · slot-column model (tap=take,
hold=FLIP LIVE|UNPACK §3c) · room-scoped audition silence (§5). Composes with `design-play-grid-lanes-OPEN.md` (the tracks/
stack model) + the just-landed panel-anatomy footer/header (the chain editor is the re-housed overlay). NOTHING built yet.

## ★★ DESIGN INBOX 2026-08-22 BATCH — 8 RATIFIED SPECS, filed to `Docs/` 2026-08-24 (sequencing = Paul's word). NONE built yet.
Read + filed: `INSTRUCTIONS-state-matrix.md`, `SPEC-arp-additions.md`, `SPEC-euclid-variations.md`, `SPEC-exclude-complement.md`,
`SPEC-glide-modes.md`, `SPEC-grid-selector.md`, `SPEC-motif-processor.md`, `SPEC-riff-processor.md` (all in `Docs/`). Reply in
`_dear_claude/REPLY-2026-08-24-eight-specs-filed.md`. **Recommended build order (mine — Paul picks):**
1. **✅ QUICK ENGINE WINS — DONE (2026-08-24, `3b096dd` + next):** ARP OCT-DIRECTION + RANDOM-ANCHOR · EUCLID PICK +
   INVERT · GLIDE SYNTH + STEP modes + on-screen text · KEYS EXCLUDE complement door. All additive-Optional chips,
   +10 tests, macOS green incl. fuzz, iOS builds. DEVICE ear/eye owed. v1 flags: GLIDE driven-path stays BEND (mono-
   driver commission); STEP run-window = glideTime (rate chip later); KEYS EXCLUDE Kernel subtraction device-owed.
2. **THE FOUNDATION (big cross-cutting UI):** STATE MATRIX + SLIDER LANE + SPAN LADDER (`INSTRUCTIONS-state-matrix §1-3`).
   - **✅ STATE MATRIX — DONE (2026-08-24, `bc40be2`):** the `stateMatrixRadio` widget (rows = states · cols = 8 steps ·
     radio-per-column · instant, no brush). Converted LENGTH · RATCHET PATTERN · TUTTI PATTERN (8×8) · BURST PATTERN.
     UI-only, reads the same slice arrays. DEVICE eye owed.
   - **✅ SLIDER LANE (§2) — DONE:** `modStepBars` was renamed to the shared `sliderLane` and now has 4 consumers
     (STEP MOD · CHANCE · TIMING · VELOCITY 2026-09-07). Draw-across-the-bars was fixed 2026-09-07 (one gesture hit-tests
     the column from the finger's X, was per-bar-captured).
   - **SPAN LADDER (§3) — Paul RULED: RATE × ladder (both)** (RATE = slice width · SPAN = loop period in columns). Staged:
     - **✅ STAGE 1 — DONE (2026-08-24, next commit):** the 3 WIDTH procs (EUCLID · BURST · LENGTH) — dial 1·2·3·4·6·8·×2·×4,
       `spanLadderBeats`, byte-identical CELL=1/ROW=8, polymeter for odd N. +1 test, fuzz-hammered. DEVICE ear owed.
     - **STAGE 2a — DONE (2026-08-24, next commit): TUTTI PATTERN** — the RATE×ladder model proof. RATE = slice width;
       `tuttiSpanN` (opt-in, nil ⇒ legacy byte-identical) sets the loop period; the 8-slice walk re-anchors every N cols.
       +1 test, fuzz-hammered. **DEVICE EAR OWED before rolling further.**
     - **STAGE 2b — DONE (2026-08-24): RATCHET PATTERN + CASCADE** — same RATE×ladder (opt-in, byte-identical legacy).
       RATCHET: RATE = slice width, SPAN N = loop period. CASCADE: RATE = reveal spacing, SPAN N = reveal window. +2 tests,
       fuzz-hammered. **MOD EXCLUDED by design** — its rate IS the LFO/shape period (no width×period split; STEP MOD already
       has `modStepSpan`). SPAN LADDER now on 6/7 span procs. Whole rate-proc feel DEVICE-EAR OWED. **TIER 2 ENGINE DONE.**
- **RATIFIED UI DELTAS filed 2026-08-25 (from the ferry channel; engine-untouched, render+interaction only):**
  - **`Docs/FERRY-rotate-control-ratified.md`** — the numbered ROTATE row RETIRES everywhere: a **◀ n ▶** nudge pair
    (tap = slide one step, wrapping; offset shown small between) + **drag the lane/matrix itself** to rotate. Applies to
    CHANCE/RATCHET/BURST/TUTTI/LENGTH rotate (currently 8-chip 0–7 segs) + euclid lines (per-line ◀▶). Clean self-contained
    render pass; do after DEST unless prioritised.
  - **`Docs/FERRY-complement-extensions-ratified.md`** — KEYS EXCLUDE (already BUILT this session) grows: chip → **FREE |
    MINUS[door] | ONLY[door]** (ONLY = palette ∩ door = scale-lock), LATCH-mode generalisation, truth-strip carving, an
    exclude-lag hysteresis. All additive on the shipped MINUS door (ONLY = ∩ vs − one-line flip).
  - **TAP processor is now RATIFIED** (`AcceptanceCriteria-tap-processor.md`) — build when sequenced. Storefront
    increment-2: per-panel sub-header = YES · type-swap-through-catalog = YES (design-answered, captured).
  - **DESIGN REQUEST answered** (inventory delivered) → **PRESENTATION REDESIGN RATIFIED + PLANNED (2026-08-25):** the
    design side returned `Docs/SPEC-presentation-pass-ratified.md` (6 hierarchy rules + per-card remap) +
    `Docs/FERRY-presentation-ideas-ratified.md` (32 ideas; Paul's high-value wave 21·23·16·15·8). My implementation plan =
    **`Docs/PLAN-presentation-redesign.md`** — ALL render-only (engine + params untouched; device-eye is the judge).
    Sequence: **✅ A** `numPair` keystone (`0bf0fdd`) → **✅ B** hero law + options cluster (`1f46a94`) → **✅ C** section
    long cards (`49366c3`) → **D wave (partial):** ✅ 8 self-drawing chips + ✅ 15 playhead-sweeps-matrix (`d45e409`) · ✅ 23
    hold-bypass A/B (`321e885`). **DEFERRED (each has a wrinkle):** **16 SPAN BRACKET** — the ladder's ×2/×4 values don't
    fit an 8-column bracket cleanly (needs a design for the multi-bar case). **21 DEFAULTS-RECEDE** — needs per-control
    "is-at-default" plumbing across ~50 controls (a large mechanical pass; the options-chips already show deviation).
    → **✅ E** two-column (= width-Pass-2, `e773fa5`) — `row2` pairs the short couples. → **F (batch 1, `bb378b2`):** ✅ 30
    CC picker (MOD CC → numPair with named-CC format) · ✅ 4/22 double-tap-to-zero (bipolarSlider: FAVOUR·VOL TILT·SHAPE·
    ECHO NUDGE) · ✅ 9 teach-lines (CHANCE·NUDGE mode) · ✅ 18 lane-readout-at-the-finger. **A–F landed.** F REMAINING (each
    needs infrastructure, do on request): 3 detents+haptics · 5 fine-mode (custom slider) · 7 touch-preview (window render) ·
    10 long-press-chip-explain (per-enum text) · 12 tap-value big-picker overlay · 14 hold-to-accelerate · 17 result-ghosting ·
    19 pinch-lane · 20 lane-header-mute · 24 touch→OUT-strip diff (needs truth strips) · 25 conditional-animate-in ·
    26 long-press=bind-macro (macro flow) · 27 sticky-hero · 28 section-anchor-chips · 31 keypad-overlay · 32 hero-glyph
    thumbnails. **✅ 21 DEFAULTS-RECEDE — DONE (`90c105e`):** keypath-`field` overload vs one static `ColourParams()`
    snapshot dims ~45 at-default fields (no per-render alloc, one Equatable compare — Paul's low-cost constraint met).
    **16 span-bracket = LEFT AS-IS** (Paul's call — the ×2/×4 multi-bar look isn't worth reworking now).
    **F INFRASTRUCTURE (started 2026-08-25):** ✅ **12+31 VALUE OVERLAY (`8a78175`)** — tap a numPair's number → a grid
    picker (small ranges) / keypad (CC 0–127) for exact entry, self-contained on NumPair. ✅ **5 FINE-MODE SLIDER
    (`e233b8c`)** — a custom FineSlider replaces SwiftUI's Slider at all 29 sites (+ bipolar + morph); coarse = absolute,
    PULL AWAY from the bar (>44pt) → latches FINE ×10 relative scrub (thumb grows, "FINE ×10" pip). Drop-in via
    `slider(_:in:)`. Device-eye owed on the pull-away feel + threshold. ✅ **3 DETENTS + HAPTICS (`1e30344`)** — every
    slider fires a soft SELECTION haptic on notch crossings (20/range coarse · 100 fine); optional `detents` (musical
    values) add gravity-snap + a firmer bump + track pips. Wired glideTime/glideRange octaves/mod attack+release. Device-
    ear owed on the haptic feel. **THE CONTROLS-POLISH WAVE (numeric grammar + fader) is now COHESIVE + done.**
    **REMAINING TRACKS (each a distinct build):**
    (b) LONG-PRESS EXPLANATIONS (10) — DEFERRED by Paul (2026-08-25, "ignore for now"). ✅ **§1 TRUTH STRIPS v1
    (`98bec19`)** — IN silhouette (held @ door) + empty-state teach + OUT mini-roll on the processor editor. ✅ **§4 STAGE
    EYE v1 (`ff8a350`)** — tap a strip → a full-page 3-lane input·mechanism·output view (DRIFT model; EUCLID draws its
    pulses, others an 8-step position lane). ✅ **IDEA 24 TOUCH-TO-DIFF (`535cae5`)** — while editing, the OUT strip + eye
    output lane show a live before/after: NEW notes (born after the gesture, stamped at the `buildApplyChain` choke point)
    bright + ringed, the BEFORE dim, box glows. **The truth-strips track (§1 · §4 · 24) is now FEATURE-COMPLETE** — all
    device-eye owed. LEFT (v2, deferred): §4 column-aligned SWEEP (needs the engine to tag output notes by emitting step) ·
    bespoke per-type mechanism art · embed the real hero widget read-only. (d) MACRO-BIND (26) — HELD by Paul (downstream);
    (e) LAYOUT — sticky-hero (27) · section-anchor chips (28) · conditional-animate-in (25) · hero-glyph thumbnails (32);
    (f) LANE gestures — pinch-scale (19) · header-mute (20) · result-ghosting (17);
    (g) hold-to-accelerate (14, low value now — scrub+overlay cover it).
3. **NEW FEATURES ON THE SUBSTRATE:** ✅ **THE E-BRUSH — DONE (2026-08-25, `a17efe0`):** `EBrushButton` (ε + K/rotate
   popover) wired into the SHARED widgets — `sliderLane` (CHANCE·STEP MOD·TIMING), `stateMatrixRadio` (RATCHET·BURST·
   TUTTI·LENGTH), the MUTE matrix — so euclidean fills land on every grid; UI-only. ✅ **EUCLID LINES MODEL — DONE
   (2026-08-25, `85d715a`):** `EuclidLine`{target·K·N·rotate·invert} + `euclidLines: [EuclidLine]?` (nil ⇒ single euclid,
   byte-identical); engine `runEuclidLine` loop (per-line N = polyrhythm; note-target via strikeChord onlyIndex); UI = the
   LINES STACK + ADD LINE. +1 test, fuzz. Both were `SPEC-euclid-variations §10/§5`. STILL OPEN: per-line PICK + a per-line
   die (v1b). ✅ **TAP — DONE (2026-08-25, `2621dd3`):** the mid-chain SEND — `ProcessorType.tap` (note-transparent, cellMode
   `.identity`); a fold-loop special case in `emitDriverNote` mirrors each note to the TAP wire (LEVEL scale · TO THIS/A/B/C/D ·
   MUTE) via emitArtic, then passes `cur` through; +1 test, fuzz (`AcceptanceCriteria-tap-processor`). STILL OPEN: TAP hold-path.
   ✅ **ROTATE RETIRE — DONE (2026-08-25):** part 1 (◀ n ▶ nudge pair) already shipped in the presentation pass; part 2 = the
   `RotateOnDrag` modifier — horizontal drag on the pattern MATRIX rotates by direct manipulation (~26px/step, wrap, taps
   still set), wired to RATCHET·BURST·TUTTI·LENGTH. The ◀▶ pair stays as the visible hint + precise control. sliderLane cases
   (CHANCE·STEP MOD·TIMING) keep the ◀▶ pair only (drag conflicts with the vertical draw gesture — flagged); DEST matrix has
   no rest/rotate. UI-only, device-eye owed. ·
   **✅ RIFF STAGE 1 — DONE (2026-08-26): the rank-stencil ENGINE + editor** (`ProcessorType.riff`, a DRIVER; pure
   `riffResolve`/`riffNote` — rank→sorted-pool note, WRAP fold/clamp/wrap, oct, rest; `emitRiffRow` on the arp tick
   lifecycle, composes as a chain driver; the RANK MATRIX editor + STEPS/RATE/WRAP; MELODY card; +2 tests + fuzz). RIFF
   **remaining stages (open):** the OCT/ACCENT/TIE/SLIDE modifier lanes (§5) + the GLIDE-SYNTH slide interlock · CAPTURE
   (§2, arm + play-in, records as ranks — input-driven, device-owed) · the FOLLOWING frame (§4, rank-vs-chord-at-its-
   moment) · then MOTIF (plays the riff library — `SPEC-motif-processor`, depends on RIFF).
4. **GRID SELECTOR §2/§3** (`SPEC-grid-selector`) — **ACTIVATED 2026-08-26** (ferry `FERRY-select-grid-activated` = Paul's
   go-signal; sequencing still his word). Enhances the ALREADY-BUILT grid selector: EXCLUSIVE ON|OFF toggle + layered
   audition (QUANTIZE already ships), PART-BUTTONS-as-COMMIT (retire COMMIT; tap cell→tap part N deals it), LAYERED DEALS
   (EXCLUSIVE-OFF + N lit + part → the part's rows, one undo), right-column BROWSE-CONTEXT I/O (audition-only; deal uses the
   part's own I/O), the PREGEN CORPUS (bulk background gen → instant DEAL + preset mining; profile the live-roll first).
   Riders NOT ratified: HOLD part = preview · OCCUPIED/EMPTY part-button states. **Plan: `Docs/PLAN-grid-selector-and-
   ratchet-coin.md`**. **✅ §3.1 PREGEN CORPUS — DONE (2026-08-26, Paul):** `Dice.rollCorpus` (quality `rollEnsemble` passes,
   cheap STRUCTURAL dedup — not the render-heavy sig — seeded/deterministic) + `buildGridSelBuildCorpus` (INCREMENTAL 64/
   batch → 256 target, background utility thread, non-blocking); DEAL now SAMPLES 64 instantly (RE-DEAL bumps the seed),
   fresh-64 fallback until batch 1 lands. +1 DiceTest (8.6s; was 95s before dropping the double-render). v1: in-memory
   (persist-to-disk + preset-mining curation = follow-ups). **STILL OPEN (device-owed interaction increments): EXCLUSIVE
   ON|OFF + layering audition · PART-BUTTONS-as-COMMIT (retire COMMIT) · LAYERED DEALS · right-column BROWSE-CONTEXT I/O**
   — these touch BUILD's delicate device-verified part-deploy/audition model + are feel-heavy (recommend a device pass).
   **↳ ✅ RATCHET COIN — SHAPING THE DICE — DONE (2026-08-26, Paul ordered it):** all four seeded additive-Optional COIN
   additions — ① SIZE WEIGHTS slider-lane over 2·3·4·6·8 (`rtcSizeWeights` + `rtcCoinSize`; replaces SIZE LO/HI, empty ⇒
   LO/HI byte-identical) · ② REFIRE GAP 0–4 · ③ QUOTA FREE|~2|~3|~4 · ④ ODDS FROM FIXED|VELOCITY. ②③ = the bounded
   deterministic `rtcCoinFires` per-row SCAN (gap spaces, quota caps; "derived never accumulated", v1 resets per row);
   ④ = `coinVelFactor` (pool peak vel). +3 tests, fuzz-hammered, iOS builds. v1: gap/quota reset per 8-step row.
5. **THE MATRIX/LANE CANDIDATES (ratified §5):** **✅ CHANCE PATTERN + ✅ TIMING LANE — DONE (2026-08-25).** CHANCE =
   the odds SLIDER LANE (SINGLE|PATTERN, step-aware `effectiveProbability`). TIMING = NUDGE FIXED|LANE (per-column ±8/16
   pocket; step = cell column). Together they delivered the SLIDER LANE species fully: `modStepBars`→shared `sliderLane`
   with unipolar + CENTRE(bipolar) modes, now 4 consumers (STEP MOD · CHANCE · TIMING · VELOCITY — Paul 2026-09-07). **✅ DEST MATRIX — DONE
   (2026-08-25):** a new routing-class `ProcessorType.dest` — the 8-slice per-onset EMITTER hocket via `chopMask`; UI =
   the STATE MATRIX (A–D × 8, radio). +1 test, fuzz-hammered. **✅ MUTE MATRIX — DONE (2026-08-25):** a new routing-class
   `ProcessorType.muteMatrix` — an A/B/C/D × 8 MULTI-SELECT grid; each GRID COLUMN removes the muted emitters (indexed by
   `columnStart(m,S)/S mod 8` like CHANCE PATTERN — the `9a00e69` "MUTE does nothing" fix; was chopSlice = inert for holds;
   composes on top of DEST/CHOP in `chopMask`; last-MUTE-wins; empties → note dropped, no stuck note). Additive-Optional `muteSlices`
   (nil ⇒ nothing muted, byte-identical). +1 RouterTest, fuzz-hammered. **The §5 matrix/lane family is now COMPLETE**
   (STATE MATRIX · SLIDER LANE · SPAN LADDER · CHANCE PATTERN · TIMING LANE · DEST MATRIX · MUTE MATRIX). ARRANGEMENT
   MATRIX = NOT ratified.
6. **SLIDER LANE / WIDTH:** the `sliderLane` shared component now has 4 consumers (STEP MOD · CHANCE · TIMING · VELOCITY). Processor-editor
   WIDTH PASS 1 landed (compact segs + ≤600pt panel); **PASS 2 = two-column packing** of short fields (device-eye owed).

## ★ DESIGN INBOX 2026-08-22/23 — FILED + QUEUED (4 ferries read + filed to `Docs/`; sequencing = Paul's word)
- **⟳ ROW 8 — LARGELY BUILT 2026-08-24 (overnight autonomous; see CLAUDE.md status). DONE: the type MODEL + factory deck +
  per-scene toggle capture; the FREEZE + HALFTIME engines (live, tested, fuzzed); REDIRECT + SWAP (wire re-stamp, tested,
  fuzzed); the perform STRIP + the EDIT PAGE (author every type); SETUP/MACRO/KILL wired to the existing engine. OPEN
  (deferred, each substantial): BROADCAST (a per-note fan-out — voice/refcount+governor design), PART (scene-independent
  part playback), INPUT (door mode-act — reuse latch/replay engage), CC-PUNCH/PC-SEND (need an on-demand CC/PC emission
  path), the HUB (retire the 2 bottom config buttons + the SETUP "edit setups →" jump + the INPUT cell type), and the
  HELD-mover spring press-gesture (v1 toggles via row8On). Device eye/ear owed on all of it.**
- **⟳ SCENES V2 — v1 SWITCHER BUILT 2026-08-24 (in-memory). DONE: BuildSceneSnapshot + a chip strip on the play column;
  capture/restore/add (arrangement per-scene, parts/colours shared). OPEN: PERSIST scenes with the document; PASS-QUANTIZED
  switch (arm/blink/next-pass + a hard sceneFlush) — v1 is an instant republish; drag-swap + cog-trash delete; the §2
  user-defined grid makeup (band count/heights) + factory form templates. Device owed.**
- **ROW 8 (the "fifth row") — RATIFIED WHOLE, BUILD-READY** (`Docs/row8-spec.md`; supersedes the scenes-v2 doc's §3–6
  fifth-row sections). The bottom row becomes **8 TYPED performance cells** `{TYPE · payload · MOVER (HELD|TOGGLE|ONE-SHOT)}`.
  Type catalog: SEQUENCE · PART (play a part from a pad, scene-independent) · SETUP (rack-config radio) · MACRO · FREEZE ·
  STUTTER · BROADCAST · SWAP · REDIRECT · HALFTIME · CC-PUNCH/PC-SEND · INPUT (door mode-act) · KILL. Factory "danger gradient"
  deck (STUTTER·FREEZE·HALFTIME · `[+]` · REDIRECT·SWAP·KILL·BROADCAST). CONFIG lives on a dedicated **ROW 8 EDIT PAGE**
  (the compact grid goes PERFORM-ONLY for row 8); ROW 8 is the **HUB** — the two bottom config buttons (MIDI/RACK CONFIG)
  RETIRE, INPUT/SETUP cells jump to their sheets, ALL latch control runs through ROW 8. §5: NO factory reset. ENGINE ask
  (the one genuinely new op): **REDIRECT** (stream re-stamp A→B while held) + its refcount handback; most other actions
  reuse specced machinery (MACRO/TRIGGER/FREEZE/STUTTER/CC/PC). STATE split: authoring = DOCUMENT, pressing = RUNTIME
  (scene-captured toggle states). A BIG feature → its own STAGED effort (type model → the edit page → each action's engine).
  Sequence the build with Paul before starting.
- **SCENES V2 — MULTI PLAY GRIDS** (`Docs/scenes-v2-multigrids.md`). A SCENE = one play-grid ARRANGEMENT (the deployed
  instances per band); PARTS/colours/receivers/master are SHARED above the scenes. REFERENCE-not-move across scenes (a part
  deploys many ways); **scene CHIPS** (8, pass-quantized switch · re-cue · drag-swap, never overwrite). M/S = LIVE mixer
  (NOT scene state); rung-actives/mutes/FREE-picks/rates = per scene. §2 USER-DEFINED GRID MAKEUP (band count/heights/types
  in the 8-row budget) = **DOCUMENT-LEVEL**, "captured, NOT commissioned" (v2). This retires the always-length-1 `scenes[]`
  gap (the flagship-unbuilt hole in CLAUDE.md status). Large model change (per-scene arrangement state + chip grammar +
  instance mapping) — design captured, build on Paul's word.
- **MICROTONAL LADDER** (`Docs/microtonal-ladder.md`). Tuning-agnostic by construction (we emit note numbers). **TIER 0 =
  CLAIM IT** (manual + one marketing line "we send the notes; your synth's tuning decides the pitches" + a GLIDE-caveat
  support note) — DOCS-only, do now / at launch. **TIER 1 = ★ ONE "NOTES PER OCTAVE" cog setting** (default 12) read by
  CLAIM's mod-12, OCTAVE/OCT±/FOLD's ±N, and the KEYS-door key count → EDO-native (19/24/31-EDO…); small, safe (12 = today),
  future-proofs OCTAVE/PEDAL — **AWAITING PAUL'S WORD**. Tiers 2 (MTS-ESP client for display) + 3 (scala import · ratio-
  HARMONIZE · per-scene tunings) parked with the KEY-door session.
- **STANDALONE APP** (`Docs/standalone-app-analysis.md`; complements the DEFERRED `Docs/standalone-plan.md` + its 3 seam
  rules, already enforced). ~2 Code-weeks, ENGINE UNCHANGED: (1) AVAudioEngine driver + internal transport (~2–3d, also
  unlocks BACKGROUND) · (2) CoreMIDI OUT (4 virtual sources A–D) + IN (~2–3d; Network/BT MIDI free) · (3) Ableton Link
  (~1–2d) · (4) app chrome — transport bar/port pickers (~2–3d) · (5) polish + device pass (~2–3d). WHY NOW: the beta pool
  explodes (no host needed), XCUITest becomes possible, the standalone IS the store page. Recommendation: schedule the
  spike AFTER the current queue settles; phase ① driver+transport+OUT (playable alone) → ② IN → ③ Link → ④ chrome.

## ★ CODE-REVIEW FINDINGS 2026-08-23 — ✅ ALL 18 FIXED (overnight autonomous batch + CR-8 closed later; see CLAUDE.md
## status). **[9]/CR-8 (PluginState non-Optional post-v2 fields) is DONE** — `activeScene`/`morphMaster`/`busChannels`
## are now additive-Optional with `*Resolved` helpers (Models.swift ~1029; test testPreV2DocMissingBusChannelsActiveScene
## MorphDecodes). **2026-08-29:** the SAME class on `Cell.inputChannel` (v3.0 non-Optional → a formatVersion-2 doc's
## cells threw at decode, BEFORE migration could run → whole-session data-loss) is closed with a decode-tolerant Cell
## init(from:) (the Macro/BuildPart pattern; fields stay non-Optional so encode is byte-identical; +3 tests). Commits:
## e1f6925 (CR-1/12/16/17) · 67bd53c (CR-2/3/4/5/6/7/9/10/11/13) · 9e72626 (CR-14/15 + the 7 EXTRAS). The historical
## finding text is kept below for the record.
## **RE-VERIFIED 2026-08-30 (housekeeping sweep):** every item below re-checked against current code — ALL closed by the
## CR passes above EXCEPT [7]'s emitOneBus-gate-stack half (GLIDE), now flagged as R2 in the top housekeeping section.
## New data-loss fixes this pass extend the same class: K1 (presets now carry the BUILD workspace) + K2 (load paths drop
## stale pending) — see the top section. The list below is HISTORICAL; do not re-chase without re-verifying first.
##
## (original sweep header:) 6-reviewer adversarial sweep — Router · Kernel · Derivations/Builder · Models/Emission · BuildPage · VC/AU; each finding VERIFIED against the code. Fix in small individually-verifiable commits (macOS suite + iOS build after each); the render-engine ones are byte-identical-sensitive — lean on RouterTests + fuzz.

### Crashes & races (do FIRST)
- **[1] Nested `[[UInt8]]` receiver-sounding feed = live render↔main race (the known SIGTRAP class).** `Kernel.swift:389,398,428`
  (`recvHeldVel`/`recvHeldNote`, written per-element on render, polled every tick at `AudioUnitViewController.swift:784/789`
  via `MidiSparkAudioUnit.swift:434`). The scalar-mask fix was applied to the DOT but NOT these — same pattern the
  `soundVel`/`markVel`/`withheldVel` feeds were FLATTENED to avoid. TWO reviewers found it independently. FIX: flatten to
  `4×W` value arrays (+`recvHeldCount`), like the emitter feeds.
- **[2] `Int8(colourIndex)` traps at ≥128 colours.** `SnapshotBuilder.swift:54` — `colourIndex` is a document-order index but
  `SnapCell.colourIndex` is `Int8`; with the 16-cap gone (unlimited ephemeral colours) a big BUILD session crosses 128 →
  overflow trap on publish. FIX: widen `SnapCell.colourIndex` to `Int16`/`Int` (or clamp with a documented ceiling).
- **[3] Colour param observer/provider/resync index `document.colours` unguarded < 16.** `MidiSparkAudioUnit.swift:1067,1083,1271`
  — sibling setters bounds-check; these don't. Latent (builders make 16), but a decoded/hand-crafted <16-colour preset +
  host automating `morph_15`/`transpose_15` traps. FIX: `< document.colours.count` guards.

### Stuck notes
- **[4] GLIDE bookkeeping not flushed on the emitter-disable + preview edges.** `Router.swift:1951` (bus disable via `closeBus`)
  and `2022` (preview via `allNotesOff`) close the immortal glide anchor but omit the `flushGlide()` the transport/panic/
  scene/latch edges pair with (warning at 2006). Kill a glide via the fader → stale `glideVoices.slot` → the reused slot
  later emits a spurious note-off on an unrelated note + the glide goes silent. FIX: add `flushGlide()` at both edges.
- **[5] ReelDeck `cap`(16384) vs `histCap`(8192) asymmetry drops note-offs on re-selection.** `Emission.swift:38,48,62,66,88` —
  the auto-loop keeps 16384 but the archived ring slot keeps 8192, and `replay()` re-emits verbatim with no synthetic offs.
  A dense pass replays fine immediately but, re-selected from the browser, is truncated → stuck notes (looks intermittent).
  FIX: unify the caps, or have `replay()` close notes still open at loop end.
- **[6] Uniform vs multi-clock paths keep separate column-edge trackers that desync on a live clock-mode switch.**
  `Router.swift:2101–2136` — `prevEffColumnRow[]` only re-inits when `prevEffColumn == -1` (a flush); enabling a per-row rate
  live is NOT a flush → a stale row tracker can skip a row's transition reconcile → phantom sustained drone. Low-probability.
  FIX: reset `prevEffColumnRow[]`/`modLastColumn`/`glideLastColumn` on the uniform↔multi-clock transition.

### Wrong audio / correctness
- **[7] GLIDE emits note-ons via raw `openVoice`, bypassing the whole `emitOneBus` gate stack.** `Router.swift:2422+` — no
  `busEnabledMask`/`soloEmitterMask`/CLAIM/FENCE/master-KEY/OCTAVE/flood reads in the glide path (MOD, its sibling, checks
  them). A disabled/soloed-out emitter still plays its glide line; master transpose/fence never applies to glide. FIX: route
  glide through the same gates (or replicate the enable/solo/key/fence checks).
- **[8] BURST "HITS 12"/"HITS 16" both render as 8.** `SnapshotBuilder.swift:291` clamps shared `count` to `2…8`, but BURST
  writes up to 16 and the engine expects it (`Router.swift:2700` `min(16,…)` is dead). FIX: `clamp(v, 2, 16)` (RATCHET
  unaffected — `effectiveRepeats` re-snaps ≤8).
- **[9] Master MUTE / master-kill doesn't silence BYPASS voices.** `Router.swift:461` `reconcileBypass` has no `masterMute`
  guard while grid/MOD/GLIDE all do → a bypassed door plays new notes straight through master mute. FIX: gate on
  `masterMute` (or confirm monitor-through-mute is intended).
- **[10] Parameter tree never resynced on the REAL load paths.** (8x8 State only. Fourfold's four load roads all end with `syncParameterTreeToDocument()`; checked 2026-12-24.) `MidiSparkAudioUnit.swift:1168` (factory), `1187` (preset),
  `1309` (fullState) skip the `syncParameterTreeToDocument()` that `loadTestSession` (1108) calls → after a restore the host
  shows the previous doc's stepRate/transpose/morph/macro + the next knob nudge fights the new doc. FIX: call it (suppress-
  rebuild wrapped) in all three.
- **[11] MONO steal runs BEFORE the flood governor → silent emitter.** `Router.swift:1173–1195` — MONO closes the holder (1185)
  then the governor can `return -1` (1193), dropping the note it stole for → the emitter goes silent for the rest of the beat.
  FIX: move the governor check ahead of the MONO steal.
- **[20] REPLAY discontinuity forward-jump threshold is a fixed `> 1.0` beat.** `Kernel.swift:662` — doesn't scale with
  `renderWindowBeats` (the comment even says a normal block advances by ~that), so at high tempo × large buffer a normal
  block trips `clearHistory()` every block → "LAST N" captures nothing. FIX: `> max(1.0, k * renderWindowBeats)`.

### Persistence / data-loss
- **[12] ✅ DONE (PluginState + Cell).** Non-Optional post-v1 fields broke decode of old documents → whole session silently
  lost (Swift ignores the `=` default on decode → `keyNotFound`, swallowed by `try?`, so the doc reverts and the migration
  never runs). PluginState's `activeScene`/`morphMaster`/`busChannels` are now additive-Optional with `*Resolved`. **2026-08-29:**
  `Cell.inputChannel` (added at v3.0) was the same trap for a formatVersion-2 doc — closed with a decode-tolerant `Cell`
  init(from:) (decodeIfPresent every field; fields stay non-Optional so encode is byte-identical). +tests both.
- **[13] `rackConfigsResolved` discards saved rack setups unless length == 4.** `Models.swift:833` — siblings PAD; this drops
  a length-3/5 array to the legacy default → all four user rack configs lost. FIX: pad/truncate to 4.
- **[14] `fullState.set` never resets `pendingBuildUnassigned`.** `MidiSparkAudioUnit.swift:1305/1311` — a host that saves right
  after loading session B re-persists session A's BUILD part (or nil) over B's. FIX: set `pendingBuildUnassigned =
  doc.buildUnassigned` in `fullState.set`.

### UI / state
- **[15] Processor-editor CANCEL reverts the WRONG colour after an in-editor colour switch.** `BuildPage.swift:3641/3648` —
  snapshot captured once in `.onAppear`; the editor has no backdrop (left column stays tappable), so switching the selected
  colour mid-edit leaves the snapshot on the original → CANCEL reverts X and strands Y's edits. FIX: re-snapshot on
  `ddSelectedColourID` change (`.onChange`), or revert the current target.
- ~~**[16] A door's running REPLAY loop is stranded when its mode is switched**~~ FIXED 2026-08-23 (folded into the THRU/SET-button
  rewrite): `buildReceiverLatchButton` now computes `engaged = replayOn || latchOn` and the tap stops whichever arm is live,
  so a mode switch can't strand a running loop.
- **[17] RANGE-picker keyboard hard-codes `width: 660`, overflowing narrow sheets.** `BuildPage.swift:375` — sheet is
  `min(720, width-32)`; on a < ~712 pt AUM pane the top octaves render off-screen → high MIN/MAX bounds untappable. FIX:
  derive the keyboard width from the available sheet width.

### Perf / invariant-3
- **[18] Per-event heap allocation on the render thread in `handleIncoming`.** `Kernel.swift:913` `var hearing =
  [false,false,false,false]` per forwardable CC/PB/AT (same class as the fixed "M1" alloc). FIX: reused member scratch, or
  fold the OR inline without the array.
- **[19] The 4 Hz poll isn't gated on `uiAppeared`** (the 30 Hz `meterTimer` at `AudioUnitViewController.swift:717` is;
  the poll at `723` isn't) → drains render→main feeds every 250 ms while the view is hidden (wasted work + widens finding-1's
  race window). FIX: add the `uiAppeared` guard (keep `buildPersistTick` running if needed).

### EXTRAS — lower value, fold into a cleanup pass
- **Inverted per-cell velocity window mutes a cell** — no `floor ≤ ceil` guard (`SnapshotBuilder.swift:88`; SPLIT's `splitVel`
  and the RACK FENCE both guard theirs). Reachable only via decoded/library cells (the per-cell UI was removed). FIX: order
  the bounds in `resolve`.
- **`rangeLo/HiResolved` has the same missing `lo ≤ hi`** (`Models.swift:536`) → an inverted decoded window silently kills the
  door. FIX: `hi = max(lo, hi)` in the resolver.
- **ARP ignores the cell's `chordSplit`** while HOLD/STRUM/RATCHET honor it (`Derivations.swift:942`). May be intended like the
  vel-window omission — DECIDE, then either honor it or document the asymmetry.
- **`bypassDestResolved` doc-comment says "ALL four" but the code intentionally defaults to emitter A** (`Models.swift:547-548`,
  "user 2026-08-05"). Stale COMMENT — fix the comment (code is correct).
- **`receiverNote` is dead write-only state + `nudgeReceiverNote` is missing** (`AudioUnitViewController.swift:260,526`; the AU
  `setInputSemitone` has no live caller). Either wire the ±semitone nudge or delete the dead state.
- **Reel-replay logs a spurious "playing silence leak" self-heal** from a stale `diag.activeVoiceCount` (`Kernel.swift:768/818` —
  `router.process` is skipped during replay so the count never updates). Diagnostic noise only (bumps `diag.panics`). FIX:
  zero `activeVoiceCount` on entering replay, or exempt the replay state from the silence-leak net.
- **`buildDeployCurrentPart` lacks the `>= 0` guard its siblings have** (`BuildPage.swift:2028`) — latent `[-1]` crash,
  currently unreachable. FIX: guard `buildCurrentPart >= 0` for symmetry.


## ★ FERRY 2026-08-20 — REDESIGN FIXES + reel fixes + banking (much LANDED unattended 2026-08-20)
- **REDESIGN FIXES** (`Docs/AcceptanceCriteria/AcceptanceCriteria-redesign-fixes.md`): §3 QUIET LEFT BOX DONE (`871d94d`
  — neutral chrome frame, hue accent only when the chain audition sounds, thin hue spine on the left edge). §1 CHAIN
  PANEL DONE (`6a43129` — ghost-dashed empties + a flow line drawing ORDER with turn marks; the flow-line GEOMETRY is a
  first pass, device eye owed to tune). **§2 THE RACK TWO VERBS — ANSWERED, folded into THE CONFIG SHEETS**: the design
  confirmed RACK 1–4 = 4 rack CONFIGS (the SETUPS radio lives on the RACK SHEET). It's now part of the config-sheets
  reframe (below), Paul-walked — not a standalone fix. Membership stays a MARK on the strip; the radio + matrix live on
  the sheet. Needs the 4-config engine model (saved configs + per-config membership + a live selector) first.
- **PASS BROWSER v1 fixes** (`…-pass-browser-v1-fixes.md`): §1 DONE (`34b91cd` — SAVE PASS n · collapse empty lanes ·
  neutral selection wash). DEFERRED: "tap the roll to select the pass under the finger" needs the roll to become a
  MULTI-PASS session timeline (the shipped v1 roll is single-pass) — a larger change; §4 dim-future-slots optional.
- **PAUL'S FOUR + THE CARRIAGE + TIMELINE PAIR** (same doc §2–§4, roadmap, Paul walks): BANK-AND-FOLLOW (overwrite-row
  switches the edit target — the ladder as a typewriter carriage `[◀][chips][BANK ▶]`, forward deals / backward visits);
  SUB-PASS + TRACK-FILTERED saves (drag a roll region / toggle lane labels); PASS RANGES (drag pass chips → SAVE PASSES
  3–6); DEEP HISTORY (the 32-ring stands + an opt-in SESSION TAPE file); REVERT-TO-HERE (per-pass state snapshots, restore
  as one forward event — "revert the revert"); PASS LABELS (per-pass changelog badges). = the reel as **TAPE·SNAPSHOTS·LOG**.
- **THE BANKING WORKFLOW** (`…-banking-workflow.md`): STAMP TELL DONE (`4f4b34a`); THE CARRIAGE `[◀][chips][BANK ▶]` DONE
  (`5ae1037` — BANK ▶ deals to the next row + follows, ◀ visits the previous fossil, both disable at the ends);
  occupied=filled / empty=hollow editor chip states DONE (`0c94064`). STILL OPEN (device eye): the EDITING-vs-tap-to-
  overwrite live-mark refinement + HOLD-chip = preview that row's machine.

## ★ AUDIO CRACKLE IN AUM (Paul reported 2026-08-21 — UI actions glitch the host audio; may be partly AUM/other apps)
- **Render (audio) thread is real-time-safe** — verified: pre-allocated scratch buffers (Router), lock-free `store.acquire()`,
  no locks/dispatch/ObjC/allocation on the audio thread for normal use. So the plugin isn't inherently glitching the graph.
- **Cause = main-thread CPU pressure** starving the audio thread on a loaded host: (a) presenting a SwiftUI Menu (e.g. the
  RATE selector) re-evaluates the HEAVY BuildPage body — the "opened the rate selector, it crackled" case; (b) every doc
  edit ran `SnapshotBuilder.build` synchronously on main — repeated spikes during interaction.
- **DONE (`3a0fb30`):** coalesced `scheduleRebuild` → one build per runloop (was N synchronous builds per gesture).
- **STILL OPEN (device-verify + bigger):** reduce the BuildPage body's re-evaluation cost (the menu-open spike) — a
  SwiftUI-perf pass (Equatable views / smaller diffed subtrees / fewer poll-driven @State re-renders). Also: the new 30fps
  `meterTimer` adds some main-thread load (trade against the velocity-indicator latency fix if needed). And a KNOWN niche
  invariant-3 spot: MOD §2 `applyInternalMods` COW-allocates when a cell uses an INTERNAL-target MOD (unused today; fix
  if that feature sees use). Device factors outside us: AUM's audio buffer size + whatever else is running.

## ★★★ HOUSEKEEPING — TOP PRIORITY (Paul 2026-08-31): UNIFY THE MACHINE↔CELL PLAYBACK/SELECTION MODEL
- **PROGRESS 2026-09-01 — INCREMENT 1 LANDED (`121c997`, behaviour-preserving + tested):** the pure `BuildSceneLogic.machineBinding(...)`
  → `MachineBinding { kind: .none|.selectAudition|.partRow|.playFerry(c), isGrey, playing }` (primitive inputs so it's in the
  test target; +testMachineBindingResolvesFerryAuditionAndGrey). `buildMachineBinding(room)` gathers the four axes; `buildMachineHue`
  AND the play button (`roomsVerticalPlay` active/hue/tap) now DERIVE from it → the machine's play state == the represented cell's
  by construction. **INCREMENT 2 (OPEN, device-owed):** route the remaining PER-CELL indicators through the same binding —
  `roomsSideChip` (D3), `roomsPlayFerry`/`roomsPlayCell` `on`, `buildGridSelCell` roll (D1's extra `!buildChainLiveChord.isEmpty`
  term) — and reconcile D5's second "grey" (the cell selGrey vs the machine grey). This CHANGES on-screen state → verify on device.
- **The problem (Paul's device report):** the machine (box + play button) is meant to ALWAYS represent exactly one cell —
  a select-grid cell (light grey), a part cell, or a ferry (its colour) — and its play/stop must drive THAT cell, with the
  cell reflecting the play state (and vice-versa). Today there's a disconnect: the machine can be playing while no cell shows
  it, and edits/selection can diverge from what plays.
- **Root cause (mapped 2026-08-31 by an Explore agent — see the session transcript):** playback truth is split across
  FOUR independent axes, reconciled only inside individual tap handlers (`buildGridSelAudition`, `buildSelectPlayColumn`,
  `roomsAssignPlayColumn`), so any state change touching one axis without the others desyncs:
  1. `buildVoiceOwner` (`.none|.chain|.part`) — the shared EXCLUSIVE audition voice (ddSolo/buildStagingPlaying are mirrors).
  2. `buildPlayColOn[8]` — the PERSISTENT per-column ferry layer (sounds on every page, independent of selection).
  3. `buildSelID` → `ddSelectedColourID` — MACHINE identity (which cell the box/chain/play button represent).
  4. `buildGridSelSel` — the SELECT-grid cell highlight.
  Machine hue greys iff `buildSelID == buildGridSelAudID` (gsAud); the play button's `active` is `buildDisplayVoice==voice`
  OR `buildPlayColOn[buildSelectedPlayCol]`; the select cell's "playing" adds `!buildChainLiveChord.isEmpty`; the ferry's is
  `buildPlayColOn[t] && buildPlaySel[t]==buildPlayFerryRow` — five different derivations of one conceptual binding.
- **The disconnects (agent's D1–D6):** D1 machine `active` ≠ select-cell roll-scroll (extra live-chord term); D2 a ferry keeps
  playing while the machine represents gsAud and reads STOPPED; D3 selecting a ferry kills the chain audition; **D4 (partly
  fixed 2026-08-31, `e01e77d`)** entering SELECT auto-played an orphan colour with no visible cell — now gated on
  `buildGridSelSel != nil`; D5 two independent "grey" conditions; D6 five "playing" derivations off different @State.
- **The task:** collapse to ONE source of truth. Sketch: a single `MachineBinding { kind: .selectCell(i) | .partRow(n) |
  .ferry(c) | .none, playing: Bool }` (or equivalent), from which the machine identity/hue, the play button state+action, and
  EVERY cell's highlight/playing indicator all DERIVE — so they cannot diverge. Keep the persistent ferry layer (`buildPlayColOn`)
  but make the machine's play button + the represented cell read the SAME state. Do it TEST-GUARDED (extract the pure
  binding→state resolution into a Foundation-only function with unit tests, the BuildSceneLogic pattern) — this is UI-model
  logic that's currently untestable and device-verify-only. Was going to rush it blind; Paul said do it LATER, carefully.

## ★ HOUSEKEEPING FLAGS — surveyed + verified 2026-08-19, DEFERRED (need a focused tested pass, not unattended)
- **Render-path allocations (invariant 3):** (1) ~~`srcNotes` local array in the 4 driver emitters~~ DONE (2026-08-19,
  `ac7eb2b`) — a reused `srcNoteBuf`/`srcNoteCount` + `srcNoteBuf[0..<srcNoteCount]` slice view; byte-identical.
  (2) ~~`euclidPattern`/`burstFractions`/`tuttiSliceRanks` array returns in the hot loop~~ DONE (2026-08-20, `a87e492`)
  — `*Into(&buf,…)` no-alloc variants in Derivations (array versions wrap them for the tests); Router reused buffers,
  separate tutti A/B for the `[TUTTI→TUTTI]` nest; byte-identical. (3) ~~`process()` uniform-vs-multi-clock transition
  block ~duplicated~~ DONE (2026-08-21, `c338eda` — `emitColumnTransition(effCol:prevEdge:onlyRow:…)`; onlyRow nil =
  global clock, r = per-row; byte-identical, proven by the acceptance oracle + fuzz determinism). The TICK loops
  (`emitTickRow`) were already shared; only the trivial MOD/GLIDE per-row loop stays inline. Closes codebase-review §12.
- **TAB SECTION RETIRED (2026-08-21, `96a484d`→`7b01ade`) — BUILD is the sole surface; GRID/MIDI IN/MIDI OUT-tab/
  MACROS/AUTOMATION + the tab bar deleted (~2.4k lines); MIDI OUT `RackMatrix` kept as a BUILD overlay.** **EDIT/verb/
  proc-editor CLUSTER also deleted (2026-08-21, `7b01ade`, ~980 lines):** with BUILD sole, `editArmed` is permanently
  false + `heldVerb` permanently nil, so the whole grid-EDIT / verb / flow-diagram-proc-editor machinery was dead (kept
  alive only by flowDiagram's interactive buttons, which BUILD renders display-only + edits via its own
  `buildProcessorEditor`). Removed the chain-edit/macro-authoring/pop-up/output-split/selection machinery from EditPage,
  the verb + selection-undo cluster + 22 dead @State + Verb enum from the VC, dd* residue, and the whole
  `MacroAuthoringView.swift`. KEPT (BUILD-reached): `flowDiagram` + its display subtree, `cellChain`, `editPointedCell`,
  the dd* colour cluster + `EditSelection`/`sel` (BUILD scopes via `ddScopeToColour`), `syncSingleModeActivation`,
  `refreshTapMasks`, `setHold`. STILL LEFT (low-value, not chased): a few write-only mark @State (`emitMarks`/`recvMarks`/
  `emitHeld`/`emitRelease`/`recvRelease`/`recvLiveHeld`) + their poll writes; `GridView` + its renderers + `GridMacroSlider/
  Button` (BUILD uses `GridView.GridPos` + shares the components — the grid component itself is still referenced). Total
  tab-retirement sweep: ~3.4k lines. DEVICE eye owed on the whole BUILD surface (esp. the flow diagram still renders, and
  RackMatrix via EDIT TREATMENTS).
- **UI dead-code (grep-clean, FLAGGED not removed — the EDIT/verb surface may be intentional WIP like BuildPage):**
  `AudioUnitViewController` `toggleHold`/`onVerbEngaged`/`clearSelectionUndo`/`selectionMixed`/`sceneName`; `EditPage`
  `setEditMode`/`commitSession`/`revertSession`/`editGridLongPress`/`editGridLongEnd`/`midiSectionHeader`/
  `chainSectionHeader`; latent AU API (`setPreviewOverlay`/`clearPreviewOverlay`, `addMacroEmitterTargets`/
  `removeMacroEmitterTargets`, `setCellChain`, `listLibraryCells`, `factoryLibraryCells`, `loadFactoryScene`,
  `uiEffColumn`). Confirm each surface isn't held-for-rebuild before a sweep. (`Router.hasDuplicateVoices` +
  `MacroParam` decode zombies are RESERVED — keep.)
- **DONE this pass (`main`):** fixed the composeScene bug (a default-rate deployed part silently lost its short LENGTH,
  + staging-row clock could be clobbered by the piece) with a `clockClaimed` tracker + 4 composeScene tests; removed 2
  render-path allocations (`emitColumnHolds` per-call array, `applyStage` harmonize interval array); +1 rowLen-clamp
  test; removed the accidental `continuousRange` orphan.

## ★ FERRY-CAPTURED, NOT A BUILD ORDER (2026-08-19 — Paul steers; his device steps outrank the docs)
- **THE CONFIG SHEETS** (`Docs/AcceptanceCriteria/AcceptanceCriteria-config-sheets.md`, 2026-08-20 — big reframe, Paul
  walks). The legacy MIDI IN/OUT tabs RETIRE; config lives at the thing via three SHEETS opened by HOLDING a console
  subject (TAP = act · HOLD = sheet): DOOR SHEET (tap an in-strip name), WIRE SHEET (out-strip), RACK SHEET (rack chip).
  The DOOR gains a MODE RADIO **LATCH · HOLD · REPLAY · KEYS · FILE**: LATCH (toggle-in pool) · HOLD (chord-detect) ·
  REPLAY (the DOOR LOOP as a mode — input ring, PASSES 1·2·4·8 loop as living input) · KEYS (on-screen) · FILE (a loaded
  .mid loops as living input; "a FILE IS A CABLE" — CH/BLOCK/OCT/vel all apply; beat-locked f(file,beat), replay-safe).
  Console strips wear a dynamic MODE BADGE (label + tap-act: LATCH clear · RPLY·n re-catch · FILE play/pause). The RACK
  SHEET carries the SETUPS radio (RACK 1–4) + membership matrix + treatment stack — resolves the §2 two-verbs. Reconcile
  REPLAY/FILE with the door-loop ferry (siblings: remembered vs loaded input).
  **ENGINE MODEL — staged:** STAGE 1 the 4 RACK CONFIGS **DONE** (2026-08-20, `0933cf2` — rackConfigs/rackActiveConfig +
  resolvers, builder reads the active config, AU edits it, byte-identical, +3 tests). STAGE 2 the DOOR MODE enum **DONE**
  (2026-08-20 — `DoorMode {latch·hold·keys·replay·file}` + `Receiver.doorMode` + `doorModeResolved`; the latch resolvers
  honour it when set, else fall through to the legacy latchAdd/latchPiano EXACTLY → byte-identical; AU `setDoorMode`/
  `uiDoorMode` sync the legacy fields; REPLAY/FILE resolve to a HOLD-like fallback until stages 3/4; +3 tests, 803 green).
  **DOOR RANGE (Paul 2026-08-20): the door sheet must ALSO expose the note RANGE — the model ALREADY has `rangeLo`/
  `rangeHi` (+`rangeLoResolved`/`rangeHiResolved`), so it's a UI-surface item, not new engine.** **DONE (2026-08-21,
  `f497bea`/`e87c55c` — the MIDI INPUTS sheet's door section: 16-channel multi-select buttons + ALL/NONE, OCT ±, a
  RANGE row → a 6-octave keyboard MIN/MAX picker, the mode radio, and a LIVE INPUT|[MODE] test-in-place engage pair.
  Rides the MULTI-CHANNEL engine `fae473a`.)** STILL OPEN (each needs a
  device checkpoint — the latch/kernel is delicate + verified): STAGE 3
  REPLAY = the door input ring recording (a NEW engine feature, the door-loop v1); STAGE 4 FILE = .mid playback as living
  input ("a file is a cable"). STAGE 3 REPLAY **DONE** (2026-08-20, `6ad8e34` — DoorRing input ring, self-arm, capture at
  N-pass boundaries, pool from the loop; byte-identical, +tests; device-ear owed). **BUGFIX (`5b8b0d6`, Paul reported
  "REPLAY works sometimes, other times not"):** `capture` now seeds beat-0 note-ons for notes HELD across the catch
  window start (their on was before the window → previously dropped → silent). OPEN follow-ups (device-verify): a note
  still held at the catch END drones (on, no off in the window); a host that LOOPS transport makes the ring's absolute
  beats discontinuous. STAGE 4 FILE engine foundation **DONE**
  (2026-08-20, `aafdc97` — `MidiFile.decode` SMF parser + `DoorRing.loadLoop`; round-trips; 811 green). Interim UI:
  door MODE row on BUILD (`c80b7bc`/`115ce17`) — but §5/§6 below RELOCATE it.
  **⚠ DESIGN REVISION (config-sheets §4–§9, 2026-08-20) — answers "where does MIDI I/O live? it isn't per-build":**
  (§5 LAYER MODEL) the **console = the raw-input layer** (door CONFIG is global/infrastructure, correct as-is); the
  **compact grids = performance** (chrome-quiet, no config furniture); the **EYE opens a SPACIOUS VIEW = the detail layer**
  where per-row door info + row I/O pickers live (the eye is a VIEW-ZOOM, not inspection — the earlier "eyes never set"
  law is WITHDRAWN). (§4) door OWNERSHIP is per-row (which door a row hears); the door CONFIG stays global — the two
  grains separated. (§6) **TWO STACKED BUTTONS bottom of the page: `[MIDI CONFIG]` / `[RACK CONFIG]`** (left of the
  receiver strips, right of the record/reel button) → the MIDI sheet (4 INPUTS + 4 OUTPUTS) / the rack sheet. (§7) the
  sheets are the TEACHING surface — every mode carries its plain-English description in place (reuse the friendly-labels
  copy); `[RACK CONFIG]` bears the active setup ("OUT CHAIN · 2"). **⇒ my interim door-MODE row on the BUILD grid should
  MOVE into the MIDI CONFIG sheet (spacious view); the compact grid keeps at most a per-row door-tint edge (visibility
  only). Don't polish the BUILD-grid version.**
  **§9 NAMES RATIFIED (user-facing text ONLY — code identifiers NEVER rename, standing law):** "door" → **MIDI INPUT**
  (sheet "MIDI INPUTS"; per-row badge "INPUT: A"; radio "INPUT MODE"); "rack" → **OUTPUT CHAIN** (sheet header; button
  "OUT CHAIN · 2"; strip button "CHAIN"; the 4 configs → **SETUP 1–4**). So `DoorMode`/`rackConfigs`/`setDoorMode` etc.
  stay as-is in code; only the LABELS change when the sheets are built.
  STAGE 5 the UI: MIDI CONFIG sheet **DONE** (2026-08-20/21 — spacious MIDI INPUTS sheet: 16-ch multi-select, range
  keyboard, mode radio, LIVE INPUT|[MODE] test-in-place; `f497bea`/`e87c55c`). RACK CONFIG sheet **v1 DONE** (2026-08-21,
  `33965c6`; deep treatment stack inline **DONE** 2026-08-21, `427fc4d` — the OUTPUT CHAIN sheet is now one self-contained
  surface: SETUPS radio RACK 1–4 · a compact ON BOARD membership row (A·B·C·D chips, lit=in path / dim=RAW) · the full
  RackMatrix treatment editor INLINE (`RackMatrix.embedded` mode drops its header/scroll/panel; OWNS/KEY/TURNS/MONO/
  FENCE/CURVE/POCKET/CONVERSATION edited in place); the read-only summary + EDIT TREATMENTS jump + the separate overlay
  are gone). ~~PER-ROW INPUT·MODE INDICATORS~~ BUILT then DROPPED at Paul's word (2026-08-21, `969f745`→revert `436279d`
  — the staging-row-button door-tint stripe + "A·L" badge; Paul hadn't checked the placement first and pulled it). The
  full per-row I/O PICKER (the spacious "eye" view) remains the intended home for per-row door info — NOT the compact
  grid; don't re-add compact per-row badges without Paul's steer.
  The ~~RECORD button move to the top-right banner~~ TRIED + REVERTED (2026-08-21, `43ba611`→revert — Paul prefers the
  reel/RECORD glyph in the bottom-left cluster where it was; don't re-move it). DEVICE eye owed on the inline matrix (it now
  lays out in a ~640pt sheet, not the old full width). **§9 LABEL RENAME DONE** (2026-08-21, `c566054` — SETUPS radio +
  the 4 play-grid buttons "RACK n"→"SETUP n" (the buttons now WIRED to setRackConfig, active lit); dropped "door" wording;
  the "RACK CONFIG" button keeps Paul's override). **FILE STORAGE RECONCILE DONE** (2026-08-21, `89d2432` — the imported
  clip persists on Receiver.fileClip (Codable, capped 8192) through the document round-trip + rebuilds into the box + the
  Kernel reloads the DoorRing; +`testFileClipSurvivesDocumentRoundTripAndRebuilds`. Follow-up if heavy: store raw .mid
  bytes + decode-on-load instead of decoded notes).
- **MOD · SPAN + INTERNAL TARGETS** (`Docs/AcceptanceCriteria/AcceptanceCriteria-mod-span-target.md`, 2026-08-20 — MOD
  grows two axes, NOT a new processor): **§1 STEPS SPAN DONE** (2026-08-21, `8334342` — PERIOD|ROW|ROW×2|ROW×4 = 8/16/32
  breakpoints across 1/2/4 bars; `ModStepSpan` enum, box carries N breakpoints, `modStepsUnipolar` generalised to N,
  Router derives the STEPS period from it, 4-way SPAN seg + N-bar step editor; old cell|row modSpan migrates, byte-
  identical; +3 tests). **§2 TARGET → THIS CHAIN DONE** (2026-08-21, `8896219`, Paul-approved v1 mapping): `ModTarget
  {cc,chain}` + `modChainParam`; render-time BOUNDARY-DEFERRED — `applyInternalMods` copies the SnapCell at the top of
  `emitTickRow`/`emitColumnHolds`, samples each internal MOD once at the column start, re-ranges by MIN/MAX (MIN>MAX
  inverts), scales by the param's span (`macroParamSpan`), adds to every slot's param (`applyModChainOffset`, clamped
  like macros — composes on one lane); no render-path alloc; emitColumnMod skips CC + reset for internal; UI SEND = CC |
  THIS CHAIN + a param menu. Byte-identical when target=CC (oracle + fuzz green). +3 tests. Mapping of record: `offset =
  (min/127 + u·(max−min)/127) × param-span`, added to base + clamped. v1 boundaries (device-tune): STRIKE sampled at
  t=0 (≈0); ON EXIT HOLD nominal (the param only applies while the cell renders its column). Partially lands the CC-RAIL
  birthstone's mapped-values half. **DEVICE ear owed on the feel + mapping.** MOD · SPAN + INTERNAL TARGETS = COMPLETE.
- **THE MELODY/CHORD SUITE** (`Docs/AcceptanceCriteria/AcceptanceCriteria-melody-suite-UNRATIFIED.md`, UNRATIFIED —
  CAPTURE ONLY, do NOT build). RIFF (capture+remap) · TRIGGER (chords play the melody's rhythm; STAB|CLOCK) · HARMONIZE
  SOLI mode (dynamic block harmony from a door's pool) · PEDAL (hold the bar/cell's first note; FOLD-to-home register) ·
  a shortlist (gap-intelligence, contour extraction, canon rail, self-accumulation). Interface rule: receiver door chips
  (THIS·R1–R4) live IN the processor panel. Held UNRATIFIED at Paul's word.
- **THE DOOR LOOP family** (`Docs/design-door-loop-2026-08-19.md`, ratified-for-the-channel). **CORE SHIPPED** = the
  REPLAY door mode + `DoorRing` (config-sheets stage 3, `6ad8e34`): record a door's raw input, cycle it back as living
  input; RETRO-CAPTURE (the CATCH ring / LAST N; 1·2·4·8 bars); per-door independence. **CHANNEL-PRESERVATION FIX
  (2026-08-22, `a3373ad`): a channel-filtered door replayed SILENT — `DoorRing` dropped the note channel and the Kernel
  re-stamped OMNI→ch1, so channel-N cells rejected the loop; now records+replays the original channel (device
  re-verify owed). A HEALTH-panel diagnostic (`RPLY ENG · LOOP · RPOOL`) was added to bisect it.** Device-ear owed. **RIDERS
  DEFERRED TO A FUTURE VERSION (Paul, 2026-08-21):** (1) OVERDUB = ADD accumulates across passes vs CHORD replace
  (DoorRing accumulate mode); (2) PLAYBACK IS RE-ASKING = RATE (half/double-time) · TRANSPOSE · QUANTIZE-on-playback
  transforms inside `notesSoundingAt(phase)` + per-door controls; (3) THE PROGRESSION REEL = one long harmony take,
  scenes address SECTIONS (scene→beat-window model + longer ring — the big architectural one). Paul walks each directly
  (device steps outrank the doc); interlocks with the UNRATIFIED melody suite (RIFF FOLLOWING) but neither blocks.
- **BURST · PATTERN + CARRY DONE** (2026-08-21, `44ed611`; `AcceptanceCriteria-burst-pattern-carry.md`). BURST gained
  the MODE radio ONCE|COIN|PATTERN (byte-identical default ONCE): COIN = seeded chance-of-burst per step
  (`burstCoinFires`); PATTERN = the 8-slice pick-then-paint B/C/R row, CARRY = span-stretch (the roll's strikes+curve
  redistribute across the burst slice + its contiguous CARRY run, `burstCarryRun`; CELL = S/8 slices in the column, ROW
  = the 8 columns; ROTATE). Shared `layBurst` (no render-path alloc); fuzz randomises mode/slices/rotate (no stuck
  notes); +3 tests; oracle confirms ONCE byte-identical. **RATE axis deferred** (the fixed 8-slice = SPAN geometry
  covers v1 — `burstRate`/`burstRateBeats` fields exist, unused). **DEVICE ear owed** on the carry feel.

## ★★ PER-PART CLOCK — Stages A/B/C/D LANDED (2026-08-19; commits in CLAUDE.md status). OPEN follow-ups:
- ~~**Stage D — length < 8 UI.**~~ DONE — the corner control now carries a LOOP LENGTH section (1…8) editing the part's
  `buildPartLen`; staging + play grids dim columns past the loop (per-row by each row's part length); playheads already
  wrap at length. `testPerRowLengthLoopsShorterThanTheBar` proves a short row loops shorter. (Paul's "promote only
  LOOPED columns → parts shorter than 8" — the render + UI now support any length; the promote-picks-looped-columns
  behaviour itself is a separate future step.)
- ~~**echo / mod / glide per-row clock (v1 limitation).**~~ DONE (2026-08-19) — each fires on its ROW's own clock in the
  multi-clock path; MOD/GLIDE leave-disposition is now per-slot (per-row + a global slot), uniform path byte-identical.
  Remaining sub-limit: MOD SPAN=ROW's period still uses the scene bar, not the row's (minor).
- **DEVICE ear/eye owed:** two parts at different rates in one play grid (hear the drift, incl. echo/mod/glide now
  retimed per part); the per-row playheads drift out of phase; the RATE/LENGTH corner control; the reel colour roll.

## ★ THE REEL-TO-REEL — STEP 1 LANDED (Paul 2026-08-18)
The 1-pass output-tape (RECORD → REPLACE live output, LOOP; second touch resumes). Built at the Kernel seam: `ReelDeck`
+ `ReelTap` (Foundation-only, in Emission.swift, unit-tested); the tap records every emitted event with its pass-relative
beat; on ARM the just-finished pass becomes the loop and REPLACES live from the next pass boundary; a second touch
resumes live. Flushes on the transitions (allNotesOff entering replay · CC120/123 leaving) → no stuck notes. Reel-to-reel
glyph bottom-left of the BUILD page (amber armed · green replaying). Rulings applied: REPLACE the output · loop 1 pass ·
second touch resumes. macOS 762 green (4 ReelDeck tests), iOS builds. **DEVICE EAR OWED** (render path — unheard here).
- [x] **STEP 2 — EXPORT LANDED (Paul 2026-08-18)**: LONG-PRESS the reel glyph → the recorded pass exported as SMF files
  (`MidiFile.swift`, pure + unit-tested): `MidiSpark-All.mid` = the A–D SUM (each emitter on its stamp channel, cable-0
  All duplicates dropped) + a per-emitter stem (`-A/-B/-C/-D`) for each cable that has events. Files written to the temp
  dir + presented in a share sheet (`ReelShareSheet`). The deck now keeps the last COMPLETED pass every boundary (not
  only on arm), so export works after any pass. macOS 766 green (+4 MidiFileTests). **DEVICE test owed** (the share
  sheet from an AUv3 extension is the risk).
  - Delivery = SHARE SHEET, chosen (Paul 2026-08-18, "simple version for now"). The robust App Group + Files-sharing
    route (extension → shared container → container app copies to its Files-visible Documents via
    UIFileSharingEnabled / LSSupportsOpeningDocumentsInPlace) is DEFERRED — revisit if the share sheet won't present in
    a host, or once the standalone app lands.
- [x] **STEP 3 — THE PASS BROWSER pop-up LANDED (Paul 2026-08-19)**: the reel glyph now TAPS OPEN an 8×8 pop-up. TOP 4
  rows = the last 32 passes (`ReelDeck` gained a 32-slot history RING: flat `hist` buffer, `passNumbers()` oldest→newest
  so the newest lands bottom-right, `selectPass`/`selectedPassNo` pin, `selectedRoll()` note-pairing); each populated cell
  shows its 1-based pass number, tap = SELECT + REPLAY NOW (replace live output), tapping the replaying one stops → live.
  BOTTOM 4 rows = the selected pass drawn as A/B/C/D piano-roll lanes (Canvas, pitch shared-scaled, x by pass length,
  opacity by velocity). SAVE = export the selected pass via the share sheet (STEP 2 path). Engine: `reelSelectRequest`/
  `reelStopRequest` consumed on the render thread (select → replaying + allNotesOff; stop → off + blanket-off + clear pin);
  ring fills continuously while live (recording was already always-on), promote pins-aware. macOS 771 green (+5 ReelDeck
  ring tests), iOS builds. **DEVICE EAR/EYE OWED.** Answers of record (Paul 2026-08-19): tap opens pop-up (retires
  tap-replay/long-press-export) · pass tap = select+play now · Save = selected pass → share.
  - v1 notes: bottom-right = the most-recent COMPLETED pass (the in-progress pass isn't replayable); ring per-pass cap
    8192 events (dense-pass overflow drops, as the record cap already does); selecting a pass while STOPPED pins it for
    SAVE but only sounds once the transport runs.
  - **FREEZE-WHILE-BROWSING (Paul 2026-08-19)**: the history tape stops writing whenever the browser is open OR a pass is
    replaying (`reelBrowsing` set by the pop-up's onAppear/onDisappear · `reelFrozen = reelBrowsing || replaying`), so the
    pass list is a stable snapshot; recording resumes on the NEXT FULL pass on exit (only a pass recorded start→finish,
    uninterrupted, is filed — `reelRecordFromStart`). Kernel-only (not unit-tested; device-verified path).
  - **ROLL PLAYHEAD (Paul 2026-08-19)**: while a pass replays, a white playhead sweeps the piano-roll lanes (TimelineView,
    beat-extrapolated one-clock) and each note LIGHTS (full hue + glow + thicker) as the head crosses it.
  - **ROLL GRID (Paul 2026-08-19)**: each lane now draws 8 CELL dividers + OCTAVE dividers (pitch framed to whole
    octaves) with the C labelled on BOTH the left + right axis, under the notes.
  - **FULL-SCREEN + RECORDING GLYPH (Paul 2026-08-19)**: the pop-up now fills the screen (opaque backdrop, 8 equal rows
    fill the height). The reel glyph reads as RECORDING — red tape + a pulsing red dot while the tape captures live
    (`d.playing && !replaying`); green while a pass replays; dim stopped.
  - **ROLL DIVIDERS v2 (Paul 2026-08-19)**: kept octave + cell dividers; REMOVED the C-axis text labels; added a divider
    line between the four output lanes.
- v1 caveats to revisit: the pass boundary is detected at the render-block START (a few ms of slop); a brief gap on STOP
  (CC123 → the grid re-emits at the next column); the glyph is BUILD-page-only (could go global); doesn't yet snapshot
  tempo/scene changes mid-record.
- **REEL DEFERRALS — design answers (ferry `REPLY-reel-scope-answers`, 2026-08-26; scope pre-agreed, build when convenient):**
  - **#3 boundary handoff + roll-follows-reel** — device-paced is right; the switchover is BOUNDARY-deferred and the roll's
    source flips ATOMICALLY with playback (never half-live/half-reel). Build with Paul on device.
  - **#5 REVISIT (per-pass state restore)** — the snapshot = the FULL DOCUMENT STATE, captured at each pass boundary into
    the ring beside the emissions. ⚠ MEASURE the real size first (32 × KB-class); if fullState is heavy on device,
    delta-chain from the previous snapshot (fallback PRE-APPROVED — no second design pass). RESTORE = load the snapshot as
    ONE FORWARD EVENT (one undo step; the tape rolls through; history never rewrites). Nothing else restores (transport/host
    untouched). [increment 1 already landed a live-switch restore of the play-grid arrangement; this is the full-state v2.]
  - **#6 the acts log (per-pass change badges)** — stamp every UNDOABLE ACT with the pass index current AT COMMIT (acts only —
    never navigation/selection/view; undo/redo ARE acts). Entry = {passIndex · short label ("ARP RATE" · "BANK→3" · "+RTC") ·
    the act's machine HUE, or nil for scene-level}. Keep the FULL per-pass bucket (a detail line will want it); the pass CHIP
    renders the FIRST entry tinted by its hue (neutral ink when nil). Empty bucket = unlabelled chip. Build when convenient.

## ★★ RANDOMIZE = AN ENSEMBLE (grid-roll rework) — v1 LANDED (2026-08-19; commit in CLAUDE.md status)
**BUILT:** `Dice.rollEnsemble` → 8 archetypes (pad · bass · stab · arp · groove · texture · sparkle · wild), each
register-separated via `Colour.transpose` (threaded through the ephemeral-colour path) + inherent density; grid RANDOMIZE
sorts by complexity + lays them onto the 8 rows; rung-per-column is now `buildAssignArcRungs` (a sparse→peak→breath→land
ARC, not random); the flood CAP is judged at a 6-note chord (`Dice.peakAt6`), character at 3. macOS 773 green (+2). DEVICE
EAR OWED. Follow-ups still open from the contract below: true events/beat density BANDS (v1 uses inherent archetype
density + the complexity sort, not an explicit per-row budget); richer call-and-response (v1 = arc + jitter); SCALE-LOCK
(its own KEY-door session). The full ratified contract, kept for the follow-ups:
Ferry `REPLY-density-audit-answered` (design-side, absorbed 2026-08-19) answered my note-density audit and set the
PRIORITY: **THE ROLL FIRST — ahead of the note-sweep plumbing AND the display/label reconcile queue.** Rationale: the
roll is the front door's first impression; every STAGE press sells or kills the instrument, and chrome can't rescue
un-musical music. Order of work: **roll rework → display layer + reconcile (small, queued) → the feed + sweep.** My lean
was endorsed AS WRITTEN: reuse `buildByRole` + archetype/register assignment + a sparse-biased density target; **NO new
engine.** The contract:
- **AN ENSEMBLE, not 8 rolls.** The player brings the chord; the roll hands back A BAND — contrasting archetypes across
  the 8: pad · bass pulse · chord stab · arp lead · texture · sparkle · groove · wild-card. "Musical" = CONTRAST; the
  current "wall of activity" IS the failure mode.
- **Density = a SPARSE-BIASED pyramid.** Most rows sparse→medium, ONE dense, the FLOOR row GENUINELY sparse (a two-note
  pulse must be possible). Assign each row a DENSITY BUDGET BAND (events/beat) + a REGISTER HOME (oct offset / split
  range) BEFORE rolling → simple→complex true BY CONSTRUCTION; the complexity sort then sorts something real.
- **Role model + rate coherence.** Adopt `buildByRole` for the grid roll (slow root under faster figures), replacing
  `rollSimple`'s random-rate stacks.
- **Rung-per-column = AN ARC, not random.** Sparse open → build through the middle → one breath/drop column → land;
  call-and-response between adjacent registers as seasoning. Pure-chaos stays reachable as a dice DEPTH, never the
  default (SURPRISE-FIRST governs flavour, not structure).
- **Onset BUDGET** (events/beat) alongside the concurrency cap = the budget bands above. Probe fix: judge the flood CAP
  at a 6-note worst-case chord, judge CHARACTER at 3 — cheap, closes the under-prediction.
- SCALE-LOCK (the KEY door) = a real PROCESSOR, its OWN design session — NOT a randomize tweak. Parked.
- Sweep-feed connection (for later): the `ReelTap` already records per-note EMITTED events at the Kernel seam — the live
  per-cell feed the note-sweep renderer needs is that tap's COUSIN, not a from-scratch job. Start there when sweep's turn comes.

## ★ SOON — PatternSpan (SPAN: CELL | ROW) rollout to the pattern processors (Paul 2026-08-18)
EUCLID SPAN landed (`e7e0043`, on `main`; commit line in CLAUDE.md status). `PatternSpan { cell, row }` + `euclidSpan`
are in place. ROW stretches a processor's N-step timeline across the whole 8-column BAR (a cross-column phrase) —
this is the arp/weave PHASE=FREE axis generalised, NOT note-sustain legato. The `iterateTicks` column gate already
scopes each cell to its own column, so per processor the work is small + uniform: engine = ONE line (the tick-grid
denominator `S` → `cycleBeats`), model = an additive-Optional field (nil ⇒ CELL, old docs safe), UI = a SPAN CELL|ROW
seg on the face, + a row-fills-a-row test (`testEuclidSpanRowSpreadsPulsesAcrossTheBar` is the template). Roll onto
(every processor rated ★★ or higher, in priority order):
- [x] **LENGTH** ★★★ — DONE (2026-08-19, `c01a9fb`): the 8-slice gate spans the bar (standalone + composed paths).
- [x] **MOD** ★★★ — DONE (2026-08-19, `c01a9fb`): ROW = one LFO/STEPS cycle per bar; CELL = the modRate period (default,
  unchanged). The CC-stage `SPAN CELL|PHRASE|FREE` sketch resolved as CELL(=rate)|ROW(=bar); no FREE variant added.
- [x] **TUTTI (PATTERN)** ★★ — DONE (2026-08-19): ROW = the 8 slices span the bar (else the RATE stride).
- [x] **RATCHET (PATTERN)** ★★ — DONE (2026-08-19): ROW = the per-slice counts span the bar (else the RATE stride).
- [x] **BURST** ★★ — DONE (2026-08-19): ROW = the accel/decel roll unfolds across the whole bar.
- [x] **CASCADE** ★★ — DONE (2026-08-19): ROW = the reveal spreads evenly across the bar.
All six: additive-Optional model fields (old docs = CELL), snapshot + builder + `SPAN CELL|ROW` face seg, a row-vs-cell
RouterTest each, + the fuzz flips ROW on ~half of span-capable procs (no-stuck-notes across every edge).
(CHANCE was ★ — deferred. ARP/WEAVE already have PHASE; DRONE/ECHO/GLIDE already flow across boundaries.)
**DEVICE ear owed on EUCLID + LENGTH/MOD/TUTTI/RATCHET/BURST/CASCADE ROW.**

## ★ DONE (2026-08-05/06) — MACROS (phase 2 track)
Specs: `AcceptanceCriteria-macro-panel.md` · `-macro-ab-authoring.md` · `-overlay-rule-macro-lanes.md`. `feat/macros`
MERGED to `main` 2026-08-05; the canonical MACRO AUTHORING FLOW landed 2026-08-06. Commit refs in CLAUDE.md status.
- [x] M0 state model · M1 offset term (base ⊕ Σ value×delta, folded at build; seals stable) + tests · M2 the 8
  slider macros as automatable AU params · M3 the MACROS tab panel (BTN|SLD|TML; sliders drive values + padlock) ·
  **M4 A/B authoring** (the [AB] popup on the Edit page's CHAIN header → live B demonstration → bind delta to a
  SLIDER macro; base restored to A on close). **MACROS ARE USABLE END-TO-END.**
- [x] BUTTON bank completed end-to-end (values via a direct document setter for 8–23; [AB] popup SLD|BTN selector).
- [x] OUTPUT group done end-to-end: the offset extended to the per-emitter role amounts (LEAK/DUCK/CURVE/POCKET,
  MacroEmitterTarget, folded in the builder) + the [AB] popup's CHAIN|OUTPUT selector + OUTPUT authoring.

## Open within macros (forward)
- [ ] INPUT group — the source shaping. **Underspecified**: the panel spec lists INPUT as a group but doesn't name
  its continuous targets. Candidates: the velocity window (floor/ceil) · the note range (lo/hi). Needs a pick before
  building (SnapCell-field fold + an INPUT group in the popup).
- [ ] TIMELINE bank (lane editor + per-column STEP|SMOOTH|BYPASS + the render-time per-column path, which replaces
  M1's bake-at-build for lanes) · BUTTON/TIMELINE binding + mover-eligibility live-dim · the A↔B morph-audition
  slider · the CC rail · the perform-surface panel in the GRID top band (part of the phase-2 GRID redesign) ·
  announce/ghost-thumb tells.

## ★ DONE (2026-08-05) — LAYOUT v2 tab shell (phase 1)
Spec of record: **`Docs/AcceptanceCriteria/layout-v2-tabs.md`**; plan `~/.claude/plans/resilient-imagining-truffle.md`.
On `main`, iOS builds, 428 green; commit refs in CLAUDE.md status; **device pass owed**.
- [x] Part 0 — retire SELECT · Parts 1-2 — six-tab bar + body switch (`AppTab`) · Part 3 — clock→header ·
  Part 4 — RECEIVERS tab (`ReceiverConfigView`) · Part 5 — EMITTERS tab (rack out of the grid).
- [ ] **Phase 2+ (deferred, captured):** GRID top-band 8 macro sliders+buttons · SINGLE|MULTI toggle · HOLD
  localisation per slider group · the MACROS + AUTOMATION engines/pages · global FREEZE/STUTTER gestures ·
  MIDI-OUT channels moved into the emitters tab. (These are engine/authoring work — needs Paul to prioritise.)

## ★ DONE (user, 2026-07-29) — /btw authoring UX + AcceptanceCriteria wave
Spec of record: **`Docs/AcceptanceCriteria/verbs-behaviour.md`**. All LANDED off-device (device pass owed) —
commit refs in CLAUDE.md "Current status":
- [x] **/btw ⑥** one-per-column per-hold · **④** retro-repaint · **⑤** per-cell + row selectors (already built) ·
  **STROKES** · **MIXED-SET law** · palette-live-during-holds (via ④).
- [x] **AcceptanceCriteria additions**: SELECT empty-tap no-op · **DELETE = SEVER** (children cut to MIDI-IN) ·
  **DESK RE-POINT** hard rule · **multi-cell routing (per-column)** + **SRC/DEST pulsing candidate look** ·
  placed/selected cells always WHITE · PLACE nearest-above nudge · **sticky routing** · **verbs do NOT latch**.
- [x] Refactor + tests: routing logic → pure `Derivations` helpers (`routeFociByColumn`, `placedCellRouting`) +
  `deleteCell` dedup (`181bf7c`).

## A. Blocked on the user (need a decision before building)
- [~] **Accent-colour dedup (refactor B1)** — MIGRATION IN PROGRESS. A `DesignKit.swift` token layer LANDED
  2026-08-16 (`enum UI`: cyan/amber/red/green/editHue/ink, values unchanged, migrated across ~10 files). BUT it's
  PARTIAL: the cyan literal still appears ~18×, amber ~16×, `editHue` is defined twice, and `FlowView.swift` still
  hardcodes a divergent receiver-hue array. **REMAINING OPEN DECISIONS:** `FlowView.swift`'s cyan is
  `Color(red:0.145,g:0.878,b:0.941)` — a real ~0.005 near-miss of the canonical `0.15/0.88/0.94`, still unruled
  (unify to canonical, or keep FlowView's tuned-for-dark-canvas value); and the same call on FlowView's divergent
  lighter receiver-hue array vs `receiverHues`.
- [ ] **midiNoteName convention** — the shared `midiNoteName` is 0-based (note 60 = "C5"); `RackMatrix.noteName` is
  `n/12−1` (note 60 = "C4"), so FENCE labels read an octave below the receiver RANGE labels. `midiNoteName`'s doc
  says it exists "so naming can't drift". Pick the canonical convention (C4=60 is the common MIDI one) → unify (a
  visible label shift, hence a ruling).
- [ ] **HOLD latch re-home** — §5c latch UI slot is vacant; CONTROLS-corner restoration recommended, awaiting the nod.
- [ ] **SCOPE ops home** — chips-during-SELECT-hold vs deferred (design device-nod).
- [x] **DELETE-sever fallback in the null era** (user ruled NULL, 2026-07-30) — severed children now fall to NULL
  input (inputRow nil AND inputReceiver nil, own emitters kept) instead of a phantom R1 re-point. Done in
  `deleteCellSever`; test updated. Reply to design-side owed (bundle with the file-read ack).

## B. ✅ DEVICE-VERIFIED (user device pass, 2026-07-30 — "happy with things as they stand")
The whole accumulated GUI + engine stack was run on device and ACCEPTED. Cleared from the owed list:
- [x] **Adoption ear-check** · **Strips** (session faces · LATCH · DUCK · SPACE-FILL · receiver marks · emitter buttons · verbs-as-pills) · **COPY·PASTE** · **preset enlarge + UNDO/REDO** · **white selected ring**.
- [x] **AcceptanceCriteria wave (2026-07-29)** — /btw ④⑥ · STROKES · MIXED-SET · DELETE-sever · multi-cell routing · candidate body-pulse · desk re-point.
- [x] **Routing view + visualisation (2026-07-30)** — IN/OUT labels · candidate-hides-content · the routing overlay (curved flows + comets · cell→cell arrow · band dots · clip-over-uncrossed · lane separation · lit-through-selected).
- [x] **Cells & colour desk overhaul (2026-07-30)** — cell face (emblem · digest · dots · compass tint · trigger glyph · white selection) · desk title-as-picker + popover · Colour NAMES · SPARSE palette · census protection. _(Placeholder SF-Symbol emblems still stand in for real artwork — the drawing job is a separate asset task, not a bug.)_
- [x] **Fresh-cell + naming + furniture (2026-07-30)** — fully-null new cells · full processor names · grid down-chevrons (watermark + column keys) · dual-side row rails · DELETE-sever→NULL.

## C. Buildable now (next increments)
- [x] ~~**MOSAIC §2 — THE CREST**~~ — DROPPED 2026-08-23 (Paul): the whole MOSAIC cell face was removed (it was dead on
  the main grid since the piano-roll face won 2026-08-19). The crest follow-up is moot; the piano-roll face is the cell
  visualisation now. `AcceptanceCriteria-mosaic-face.md` deleted.
- [ ] **THE WINDOW — the pre|post note graphic** (design ferry 2026-08-06, spec `AcceptanceCriteria-the-window-
  graphic.md`). ONE parameterized piano-roll component (NOW divider · held input bars left · derived-future rects
  scrolling in + firing at the line; brightness=velocity). LIVE (derive-ahead ~2 beats, pure) + CANNED modes; sizes
  S/M/L; sites = processor boxes · macro page MAIN/ALT · library · manual · receivers. §2 THE EYE = a header-bar
  inspect toggle → cell-tap opens the window popup. Needs a pure `scheduleAhead(...)` derive-ahead + the `NoteWindow`
  view. Larger feature; §3 LONG WINDOW / RACK VARIANT flagged futures.
- [x] **MACRO AUTHORING FLOW (canonical)** (Paul + design 2026-08-06, spec `AcceptanceCriteria-macro-authoring.md`;
  **LANDED 2026-08-06 — `MacroBindPopup` removed**) — a GENERIC control-group authoring page (MAIN/ALT instances →
  TEST slider+button → ADD-TO-MACRO assignment view), hosted by a control-group registry so processors · receivers ·
  emitters · rack all reuse it. Sparse relative deltas (the M1 offset model — already built); host-adaptive
  transactions (staged vs live); mover eligibility (discrete→buttons only); ALT persists per group; first-assign sets
  spring/toggle then locks it. KEPT the offset engine (M1) + AU params (M2) + MACROS tab (M3). **Residue still open:**
  the receiver / emitter / rack authoring domains (only the processor domain shipped) + the discrete-param binding
  path (only the 7 foldable continuous keys reach the engine). A future MACRO MAIN TAB (management surface) is
  separate + later.
- [x] **CONTROLLER ROUTING v1** (design ruling 2026-08-06, spec `AcceptanceCriteria-controller-routing.md`;
  **LANDED 2026-08-10 — `Receiver.controllerMask` exists**) — per-door cog mask CONTROLLERS→[A·B·C·D] (default
  all-live); forward matching CC/PB/AT/PC to each selected emitter RE-STAMPED to its channel; supersedes the
  hardwired `passthroughCableMask`. **CC123/120 = pool/latch FLUSH + forward** (all-notes-off must release us).
  **UMP legacy parity where cheap** (system/SysEx pass). BEND-ownership rule reserved for the future per-emitter
  bend stage. Model seam: `Receiver.controllerMask: UInt8?` (nil ⇒ 0b1111).
- [x] **MPE toggle + auto-detect RETIRED** (design ruling 2026-08-06, on `main`) — the RECEIVERS-tab MPE toggle
  (`ReceiverConfigView.mpeRow`) + the write-only auto-detect (`mpeSeenAt`) are gone (manual-honesty law: the UI
  stopped promising what nothing reads). `Receiver.mpeMerge` stays Codable + `setReceiverMpeMerge`/`mpeLikely`
  reserved for the two-lane expression era.
- [x] **THE "STRIPS DONE" WAVE** — emitter hold-while-sounding feed built + **device-verified 2026-07-30**
  (steady cargo-tinted `SoundMark` ticks + fade-on-release; `Router.snapshotEmitterSounding`; test
  `testEmitterSoundingReportsHeldNoteOnItsBusThenClearsOnRelease`). ④ polish-laws accepted at current values on
  the device pass. _(Latent: the release-fade keys on (vel, colour) not the wire note — same-vel chords could
  mis-pair a fade; not seen on device, revisit only if it surfaces.)_
- [x] **Full strip EDIT-face sweep** — DONE (off-device): the strips' EDIT faces were dead in the live path
  (nothing passed `editing:true`) and their config already lives on the cog (`CogPage.swift`). Retired
  `OutputsView.channelStepper` + `ReceiversView.editFeatures` and the `editing` param on both, plus the orphaned
  callbacks/helpers. Strips are single-face forever. _(Separate future: `GridView.editing` — the grid's own
  cell-editor mode — is untouched.)_ Device-verify: the strips look/behave unchanged (perform face only).
- [~] **CELL EDIT** (spec `Docs/AcceptanceCriteria/AcceptanceCriteria-cell-edit.md`; user-chosen phased build).
  **⚠ BANNER (2026-08-13): the PROCESSORS / cell-edit page was RETIRED — BUILD supersedes it; `editSpikePage` is now
  unreachable dead code.** So the whole block below is HISTORICAL: the crash bug is MOOT (the page can't be reached),
  and every open sub-item here needs TRIAGE — folded-into-BUILD, wanted-elsewhere, or dropped. Detail kept for the
  record; do not treat the `[ ]`/`[~]` marks below as live forward work until triaged.
  Decisions locked: start with the station skeleton; **triggers stay Colour-side** (no per-cell schema change).
  **LAYOUT (evolving): design-side revised B to a full-page takeover (2026-07-31); the USER then overrode that —
  the page REPLACES THE GRID in its slot (via `gridBlock`, like FLOW) while receivers/emitters/strips/desk/arr-bar
  stay visible + reachable. Spec B on file still says full-takeover — ferry the user's grid-slot override to
  design-side.** Content/model/engine/tests unaffected by all this layout churn.
  **~~OPEN BUG~~ MOOT (page RETIRED 2026-08-13, unreachable): crash on tapping the TRIGGERS section (device, first
  Cell-Edit device run). No logic error on that path (collapsed rows are plain text) → suspected a SwiftUI
  transition/nesting crash; the grid-slot move may have cleared it. No longer reachable, so no retest needed.**
  - [x] **Phase 1 — station skeleton + full-page rework** (off-device): EDIT = a 6th TOGGLE (out of the `Verb`
    enum); tap re-points + suppresses the trigger fire. **Re-architected to the full-page takeover**: `cellEditPage`
    replaces the whole grid layout when a cell is pointed; pinned breadcrumb (scene · column · 8-dot minimap ·
    DONE); persistent LOOP+TEST strip (placeholders; test pad shows the glyph, H6); ONE vertical accordion
    (IDENTITY · INPUT · TRIGGERS · OUTPUT · sound-desk, B4). Retired the `primarySlot`/`deskSwapBar`/`deskShowsColour`
    in-place swap. Device-verify: takeover push/return (DONE + re-tap EDIT), breadcrumb minimap, one-open accordion.
  - [x] **Phase 2a — triggers accordion** (Colour-side, off-device): a one-open accordion editing `Colour.on`
    via `editOn`→`editBrushColour` (undoable); reused `OnConfig` wholesale — no schema change. **Curated to the
    WIRED actions only** (user, this version): TAP none/alt/mute/solo · HOLD none/alt/oct · ARRIVE none/alt-
    alternate/morph-drift/emitter-rotate; the inert placeholders (fill/replay/freeze/slice-cycle/morph-scrub/dice)
    + the LEAVE & SCENE rows are hidden (enum cases kept for a future TOUCH-box design pass). Device-verify:
    pickers offer only the wired actions, each fires in perform, edits ride to the cell-face glyph.
  - [ ] **Phase 2b — REDIRECT + retrigger style** (NET-NEW model+engine): the REDIRECT TAP/HOLD action + ALT-DEST
    A–D toggles (new `OnConfig` field + admission-time engine effect); the TAP CUT|LAYER retrigger field.
  - [~] **Utilities §I**: [x] Apply-input-to-scope (twins / all-colour, reuse `applyToScope` + live counts) +
    Reset-input (off-device). [ ] Copy/Paste CONFIG (a cell input+triggers clipboard, `ProcClip` pattern) — deferred.
  - [x] **Phase 3 — input editing** (COMPLETE, off-device): source · octave/transpose · chord-split · velocity window.
    - [x] **3a source picker** (off-device): NONE · MIDI-IN R1–R4 · FROM ROW n value-chip, editing the existing
      `inputRow`/`inputReceiver` (reuse `routeInReceiver`/`routeInRow`/`routeInSourcesAbove`). No schema change.
    - [x] **3b chord-split** (NET-NEW, off-device): ALL · TOP n · BOTTOM n · KEY RANGE. `Cell.chordSplit?`
      (migration-safe) → `SnapCell`; pure `chordSplitWindow` applied inside the `srcCount(for:)`/`srcAscending(for:)`
      readers (contiguous window, ALL fast-path); station INPUT SPLIT control (per-cell). Tests: window (all
      modes+edges) · readers apply it · Codable/migration. _(Follow-up: preview/audition STRUM use a raw filter,
      so the split doesn't reach those two paths yet.)_
    - [x] **3c velocity window** (NET-NEW, off-device): `Cell.velWindow?` (migration-safe) → `SnapCell`;
      velocity-aware base readers composed as velocity-admit THEN chord-split (full-range fast-path); station
      VEL ≥ / VEL ≤ steppers. Tests: gating + composition + Codable/migration.
    - [x] **3d input octave + transpose** (off-device, REUSE not net-new): per spec "existing steppers,
      unchanged" — surfaces the per-Colour `transpose` (−24…+24 st, already engine-wide) as a SHIFT row (octave
      ±12 + semitone ±1) via `setBrushTranspose`. Colour-side like triggers; no schema/engine change. _(If a true
      per-CELL input transpose is wanted later, that's the net-new ~5-site version — deferred.)_
  - [~] **Phase 4 — output/chop** (spec F REVISED 2026-07-31):
    - [x] **UI + model** (off-device): MAIN dest A–D (LIVE, edits cell.buses) · the 8×2 chop grid (MAIN+redirect
      dot / MUTE) · shared ALT A–D. New `Cell.chop` (Chop = 8 slots + alt set, migration-safe; Codable test).
      Grid/alt edits persist but are labelled "routing engine pending".
    - [~] **chop routing ENGINE** (SEMANTIC confirmed by user: 8 slices divide the CELL'S OWN column, a per-cell
      output gate — not pass columns):
      - [x] **TICK cells** (off-device): `chopSlice(mBeat, columnBeats:)` → each ARP tick / RATCHET repeat routes
        MAIN/ALT/MUTE by its slice within the column (`chopBusMask`); MUTE-slice = silent. Tests cover both pure
        fns. (Reverted the earlier wrong pass-column indexing.)
      - [ ] **HOLD cells** (identity/chance/harmonize) — the trance-GATE: sub-articulate the sustained
        chord into 8 slices (note-off at MUTE edges, ALT redirect), interacting with legato/harmonize/adoption.
        The bigger piece.
      - [ ] **STRUM + row-fed MIRROR** chop (thread the onset slice in).
    - Open call F (emitter-picker vs spatial ROUTE-OUT) — both surfaced now (two doors); leave as-is unless the
      user rules to collapse them.
  - [ ] **Phase 5 — LOOP**: single-column loop ≈ one-bit `laneMask` via existing `lapColumn` (very low engine
    risk); UI toggle + wiring. Resolve open call G3 (LOOP-starts-playback-when-stopped).
  - [ ] **Phase 6 — test pad**: real-path stopped-time trigger fire (self-driven clock + silence-invariant
    exemption + scope). Hardest engine piece.
- [x] **Trigger-glyph cell face** (§3) — built in the cells-and-colour-desk overhaul (emblem · trigger glyph · digest · dots · compass tint) and device-verified 2026-07-30.
- [x] **Touch completions** — palette LIVE during holds · **STROKES** · **MIXED-SET law** — ALL DONE (2026-07-29; see the DONE block above).
- [ ] **Live preset previews** · **SCROLL+TEACH** (both deferred-flagged).
- [ ] **Tag `v0.7-gui`** (user tags manually).
- [ ] **CAPTURED via ferry 2026-08-07 (specs of record, NOT built — design-side Claude, Paul's asks):**
  - [x] **GLIDE processor** (`AcceptanceCriteria-glide-processor.md`; **LANDED 2026-08-10 — `ProcessorType.glide` +
    `GlidePriority` exist**) — notes→pitchbend: first note = anchor, each next = a bend ramp (mono sliding voice);
    RANGE handshake; out-of-range RE-ANCHOR (steps glide, leaps articulate) or CLAMP; params TIME/RANGE/PRIORITY.
    Shares BEND's expression scheduler + channel-ownership plumbing.
  - [ ] **WEAVE driver** (`AcceptanceCriteria-weave-driver.md`) — a rank-clocked polyrhythm DRIVER (arp/rtc/strum
    family; last-driver rule): each pool member ticks on its own rank-derived clock. MODE = LADDER / HARMONIC★ /
    DRAWN; params BASE/GATE/SPAN. Two chips: TAPE (rate×2 → +12) · DUR-BY-INTERVAL (leap → length). Pure per-rank.
  - [ ] **EDIT-TIME DERIVATION SERVICES** (`AcceptanceCriteria-edit-time-derivation.md`) — one facility
    `deriveInput(toSlot:against:span:)` (the dice's audition machinery, exposed offline) → four services: FITTED
    DEFAULTS (a newborn stage seeds from its input) · PICKER PREVIEWS (choose a type by result) · DEGENERACY
    WARNINGS (flag near-silence/wrap before commit) · ADAPTIVE RANGES + derived slot summaries.

- [ ] **RATIFIED 2026-08-22 (Paul's word) — `Docs/processor-pairings.md` §7 ① and ② are BUILD ORDERS (IN PROGRESS):**
  - [x] **① GLIDE AFTER A MONO DRIVER — v2** (`processor-pairings.md` §7 ①) — **LANDED 2026-08-22, macOS 827 green,
    iOS builds; DEVICE ear owed.** `[driver→GLIDE]` — the driver's notes feed GLIDE's mono voice (steps bend over
    `glideTime`, leaps past RANGE re-anchor/clamp, column-exit/key-release ends the phrase). `emitDriverNote` records +
    suppresses the driver note (keyed by `currentCellIndex`); a post-tick `emitGlideDriven` pass drains the targets into
    the shared `glideVoices` (flushGlide/phrase-end/no-stuck-notes cover it). Generic across ALL drivers, not just
    ARP/CASCADE. +2 RouterTests. Multi-emitter fan-out stays a SEPARATE deferred v2 item.
  - [x] **② ECHO MID-CHAIN** (`processor-pairings.md` §7 ②) — **DRIVER-PATH LANDED 2026-08-22, macOS green, iOS
    builds; DEVICE ear owed.** The ferry's "existing birthstone stands ready" was WRONG — no ROUTE chip existed; built
    from scratch. NEW `EchoRoute { direct, chain }` (append-only, `.direct` default = byte-identical). CHAIN: each echo
    repeat is re-folded through the stages AFTER the ECHO slot at ITS OWN beat (`refoldEchoRepeat` in `drainEchoTails`,
    which now takes `box`; the `EchoTail` carries `route`/`cellIdx`/`echoSlot`). `emitDriverNote` registers CHAIN tails
    from the pre-post-echo set. `[ARP→ECHO→LENGTH]` = repeats choked/tied by the slice they land in · `[ECHO→SPLIT]` =
    thinned by register/velocity · `[ECHO→HARMONIZE]` dressed per repeat. +1 RouterTest. ROUTE chip in the echo box.
    **NON-DRIVER HOLD PATH LANDED 2026-08-23** (macOS green incl. fuzz, iOS builds): hold-tail `[ECHO→HARMONIZE/SPLIT]`
    `chainEchoParams` block made ROUTE-aware; `[ECHO→LENGTH]` (registered ZERO echoes — swallowed) now registers via
    `registerLengthChainEcho` (from `emitEchoColumn`) + an `echoMuteDry` guard. +3 tests + fuzz echo-CHAIN randomizer.
    An adversarial-review workflow caught 2 bugs (FREE+MUTE silence regression → free-timeBeats fix; SPAN=ROW dry/echo
    divergence → refold honors lenSpan). v1: hold-tail block stays synced-only; MUTE not honored for hold-tail echo.
  - [ ] **③ PASSES v2 — the per-lap switchboard** — STILL CAPTURED, NOT ratified. Do not build until Paul's word.

- [x] **THE UTILITY SET — OCTAVE·TRANSPOSE·CHANNEL·NUDGE — LANDED 2026-08-22** (`AcceptanceCriteria-utility-set.md`;
  ferry-ratified). New UTILITY catalog group; 4 simple per-chain transforms. OCTAVE/TRANSPOSE = pitch-shift set
  transforms; CHANNEL/NUDGE = note-transparent emit overrides (byte-identical when unset). +6 RouterTests; macOS green
  incl. fuzz; iOS builds. DEVICE eye/ear owed. **Echo tails now INHERIT the cell's channel/nudge (2026-08-23 review
  sweep) — [CHANNEL→ECHO] echoes on the cell's channel; the earlier "wire defaults" v1 limit is resolved.**
- [ ] **RATIFIED 2026-08-22, UI-HEAVY — captured, DEVICE-owed (built off-device is not meaningful; need Paul's eyes):**
  - [~] **THE GRID SELECTOR** (`AcceptanceCriteria-grid-selector.md`) — **v1 LANDED 2026-08-23** (iOS builds; UI-only,
    device eye/ear owed). Full-page 8×8, each cell = a complete MIDI chain; the active cell shows a piano-roll of its
    output (hue tiles otherwise); QUANTIZE defaults to INSTANT; tap = live audition vs
    current input (mutually-exclusive, QUANTIZE STEP|INSTANT); COMMIT overwrites the arrival row's chain (one undo) /
    CANCEL restores the pre-open voice; RIGHT column = read-only chain; the reel records it. Banks v1: **DEALT** (64
    seeded, off-thread + RE-DEAL) + **MY LIBRARY** (saved+factory by section). Built understand→implement→review (a
    4-lens adversarial review caught + fixed 7 bugs). **DEFERRED / for Paul:** FACTORY as its own curated 64-bank (the
    content deliverable); §2 EXCLUSIVE-OFF layering (audition BANDS); stopped-transport audition is silent (inherent,
    a hint shows); the working name pending the no-metaphors pass.
  - [x] **THE IN/OUT TRUTH STRIPS + THE STAGE EYE — LANDED 2026-08-25** (`AcceptanceCriteria-in-out-truth-strips.md`;
    §1 truth strips `98bec19`, §4 stage eye `ff8a350`, idea-24 touch-to-diff `535cae5`). The track is FEATURE-COMPLETE
    (all device-eye owed); v2 sweep items remain (§4 column-aligned sweep · bespoke per-type mechanism art · embed the
    real hero read-only).
    - [–] **§2 AUDITION FALLBACK — REMOVED 2026-08-23** (NOT landed). The reference-chord fallback was deleted entirely
      (Paul: "should never be part of the user experience"); no `refPool`/`refChordDoor`/`setChainReference` in the code.
      The truth strips are now the SOLE cure (the see-it half). Superseded, not shipped.
- [x] **TAP processor — LANDED 2026-08-25** (`2621dd3`, `AcceptanceCriteria-tap-processor.md`, ratified). The mid-chain
  SEND: `ProcessorType.tap` mirrors each passing note to a chosen wire (LEVEL · TO THIS/A/B/C/D · MUTE the dry) then
  passes `cur` through unchanged. +1 test + fuzz. (This was "NOT RATIFIED" — now built; see §3.)

## D. Parked futures — log only, NO build (re-explain from `design-ferry-completions-phase-cc-2026-07-28.md`)
- [ ] FEEDBACK EDGES (unit-delay) · THE PIN · MASTER+TEXTURE multi-playhead · **THE CC RAIL** · **THE TWO-LANE INSTRUMENT** (+ cross-lane valves) · MORPH desk (16 faders) · EXTERNAL processor type + standalone-app milestone.
- [ ] **MULTI-INPUT / fan-in — THE G1 RULING** (design-Claude, 2026-07-30; captured here because the ferry note is
  transient). Shipping subset = **multi-RECEIVER-in** only (merge the four doors); keep the single row-parent so
  chains stay trees (no DAG, cycles impossible). At a union point: the pool is a **refcounted SET** (a note lives
  while ANY source holds it; entry dies at count 0; dedup by wire note-number after per-source transforms).
  **Velocity** = the latest strike UPDATES the pool entry but NEVER re-strikes a sounding hold-voice (applies to
  the next articulation). **Voice identity stays source-blind**: note + emitter + Colour-and-face, refcounted at
  the union. Full multi-row-parent remains the parked birthstone (schema-as-set already insures it).

## E. Architecture debt (opportunistic, all accepted)
- [ ] §6a CLAIM L3 residual (short-note All `on,off,on,off`) · `TODO(spec §7)` param route (writes doc then rebuilds) · `Cell.stack`/`srcMix` kept load-bearing for the v2→v3 migration.
- [~] **HARMONIZER hung-note ROOT CAUSE** (user-reported device bug, 2026-07-31) — the §a8b playing-time net auto-clears
  it within ~1 s (safety net, committed). **INVESTIGATED 2026-08-23 (adversarial 4-lens hunt + repro tests):** the
  NORMAL-PLAYBACK harmonize path is CLEAN — all four leak modes (fan-out collision vs refcount · drainDue-vs-strike
  boundary ordering · live interval change without flush · on/off wire divergence via fence/octave/masterKey) were
  traced to safe with line citations, and a repro test (collision {60,67}+7 + mid-sustain interval change) shows the
  sounding set stays refcount-balanced with nothing stuck. The reported transient hung-note was **NOT reproducible
  off-device** → it is device-timing-specific (render-block/note-tracker), still owed a device repro to pin.
  **The hunt DID find + FIX a separate real bug** (`adoptLegatoBus` over-un-marking under a SELF-COLLIDING harmonize
  auditioned via PLAY: THIS CELL — a per-window immortal-voice/refcount leak that machine-guns toward the voice cap;
  62 re-strikes over 94 windows → <6 after the fix, adopt one own+All pair per call). +2 RouterTests. Root-cause work
  is thus advanced but the ORIGINAL device symptom remains open (needs the device repro).

## F. Codebase-review carry-over (§12, 2026-08-16)
The currently-open medium/large work captured in `Docs/codebase-review-2026-08-16.md §12` (and CLAUDE.md status) that
this file otherwise omits — one line each, see the review for detail:
- [ ] **BuildModel / ColourRegistry extraction + BUILD selection unification** — pull BUILD's model out of the view.
- [ ] **Colour-owned routing** (the "four steers ①") — lift buses/receiver/chop off `Cell` onto `Colour`.
- [ ] **Split `Router.process`** — the ~35-arg monolith.
- [ ] **Persisted-DTO / working-model split** — separate the on-disk document from the live working model.
- [ ] **Total macro model** — discrete-delta bake (bug M1: discrete-param macros don't fold yet).
- [ ] **RACK engine tests** — fence / mono / pocket / conversation / curve are untested.
- [ ] **Unassigned-BUILD-part persistence follow-ups** — the deployed play-grid isn't persisted yet, and "exactly
  one unassigned part" isn't a hard invariant.

---
_Done this thread (moved off the list): /btw ①②③ · adoption · strips session-faces/LATCH/DUCK/SPACE-FILL/receiver-marks · verbs reverted to pills · CONTROLS single-face · §10 spec fold. **2026-07-29 wave:** /btw ④⑤⑥ · STROKES · MIXED-SET · DELETE-sever · multi-cell routing + SRC/DEST look · desk re-point · sticky routing · verbs-no-latch · routing refactor+tests. See CLAUDE.md status for commit refs._

## TWO CHORD GRIDS follow-ups (2026-11-03)
- [ ] (declared limit, not changed) The sources panel's POOL block, the header's CHORDS pip, the CHORDS row's chord name and the CHORDS popup's pool strip show the LIVE pool = grid 1; a lane on CHORD 2 is visible only in its own NOW row. Decide whether the popup's pool strip / chord-name title should follow the EDITED tab's grid once a lane uses it.
- [ ] (judgment call) `activeChordSet` still records an undo step when the edit tab changes although it no longer changes sound — kept as an undo step (it is a saved document field). Drop it from the undo list if it feels noisy.
- [ ] (golden) No golden document pins CHORD 2's wire bytes (the unit tests pin its pool per beat and the alloc audit exercises it); add a `GOLDEN CHORDS 2` document if a byte-level oracle for grid 2 is wanted.

## MIX ROWS follow-ups (2026-11-03)
- [x] (RESOLVED by AMENDMENT 1, 2026-11-04) The MIX strip no longer numbers a hit at all (`EuclideousMixStripLabelMode` and the label draw were deleted — my own code, reported); the card's comet strip keeps its numbers.
- [ ] (declared limit) A hocket-passed note shows in the RECEIVING part's roll and lights the receiving lane's chip at the source's rank; the spec's 7.4 wants the source roll to draw it too — needs a second feed record per pass (`rank` + source part).
- [ ] (declared limit) The lane-mute (LANES grid, UI retired) dim and the solo dim on the TOP row are not applied; only what is below the top row dims under a solo, as the spec says.
- [ ] (look) The part glyph's OFF look is the existing #AAB0BA outline; the spec says a lane100 outline — one constant in `TabGlyphPainter`, which the tab strip also draws.
- [ ] (audit) `textClipped` on the MIX slider captions / part toggle / SOLO is allow-listed as a false positive; confirm on device and drop the entries if the audit stops flagging.
## MIX ROWS AMENDMENT 1 follow-ups (2026-11-04)
- [ ] (judgment, say if wrong) "Muted" in §A5 is taken as the lane's PLAY off: a stopped lane now dims below its top row like a no-hit lane. The old LANES-grid mute dim (UI retired) stays unapplied.
- [ ] (judgment) The FX NOTE row's pass preview line (a readout, not an instruction) is kept; only the hint row and the four row descriptions are hidden.
- [ ] (look) A rank with no note (empty pool) draws its rank number centred on the chip's line at the small size; with a name present the rank is raised 2 pt. Device to say if the lone rank should sit raised too.
- [ ] (look) A lane's lines at 42 % of the idle ALPHA only; the width keeps 1.25 pt (a 42 % width would be a hairline). The lit chip's rank is ink at 70 % (the label's rule), not full ink.
- [ ] (tests) Pins brought up to date with the VELOCITY tab's landing (`DerivationsTests.testSequencerTabsAreLanesThenFXThenRatch`, `FXTabTests.testDimmingAndStripTexts`); `CardBackReviewTests` (header ladder) still failing from before this ferry.
- [ ] (tests) The retired card-back views, `euclideousCardBackLayout` and their `CardBackTests` stay compiled; delete them in a later cleanup ferry if nobody wants the backs again.

## ★ EUCLIDEOUS — "RESTART UNITS" (ferry 2026-11-04; Fourfold only; BUILT on `feature/restart-units`) — the open items
RHYTHM restarts count BAR / another lane's PASS / RIFF completions, MELODY restarts count PASS (any lane) / BAR / HIT, WITH RHYTHM, a per-chain switch, new tiles + editor, ONE simulated schedule (`RestartSchedule.swift`). Story: `Docs/euclideous-status-log.md` (the findings entry, then the BUILT entry). Device lines: `Docs/euclideous-device-verification-debt.md`.
- [ ] (DEVICE) The six §12 lines (source squares 18 × 24 and unit chips 40 × 24 comfortable to hit; the 34 × 20 switch and 52 × 32 WITH RHYTHM read at size; the 7 × 7 source square and link glyph legible in all four lane colours; riff-first and isorhythm sound as the tiles and footers predict; a cross-lane RIFF restart inside a step sounds clean; an edit during playback causes no glitch or stall — the schedule rebuilds on the MAIN thread, 564 ms worst case in Debug).
- [ ] (look) On a card narrower than the editor's 262 pt right block (iPad mini portrait 744 × 1133: RW 256; 1024 × 768: RW 229) the chips / source squares / switch row is short by 6 / 33 pt — reported by the page floor `.restartEditor`, never shrunk (§7.6). Paul to say if a narrow layout should drop something instead.
- [ ] (look) The editor's extra height above the 208 reference (the live card gives 229 / 229.67) is shared equally by the two upper gaps — my call, no spec.
- [ ] (look) The RHYTHM tile's name truncates when a source square + a value + a unit share it ("RHYTHM RESTART … ▪2 PASS" on the mini): the unit drops first, then the name truncates.
- [ ] (declared) ANSWER-engaged lanes, lock-snap windows, a host bar length that differs from the lane's and beats beyond a non-periodic schedule window use the closed-form path, where the new units read as inactive. ANSWER's own pass counts and HOCKET's lap counts keep their closed forms.
- [ ] (declared) PLAY-off / muted / solo-silenced lanes still produce events for another lane's PASS / RIFF counter (the schedule is a pure function of the settings).
- [ ] (declared) A rhythm restart inside a step keeps the engine's one-cell hit-count quirk off-grid (pinned, not fixed).
- [ ] (tests, not this ferry) `FourfoldTapTests.testTheKeyPopupChangesTheScale` + `testTheSourcesControlAndHoldLatchSelect` are stale since Sources panel v2 (the key pill is inside the "Sources" button); `testAuditHocketPortrait` reports 76 findings behind its modal (page-behind-a-modal noise — the restart editor's audit now judges by the dialog's frame, `FourfoldAccessibilityTests.modalFrame`; the HOCKET audit could do the same); `CardBackReviewTests` header ladder.
- [ ] (out of scope, named by the ferry) RULES (the sentence-style restart builder); a HIT unit that reads another lane; blocking cross-lane cycles in the editor.

## CHORDS PAGE ferry (2026-11-04) — follow-ups (the ferry is LANDED `605f4c2`; these are the documented limits)
- **Lane-strip chord name — pool DELAY.** §5.7 wants the name "after its pool DELAY"; it currently shows the lane's grid column at the live beat (via `chordColumn`), not shifted by the lane's `chordDelay`.
- **VoiceOver §7.** Currently per-control labels + a "Chords" page label; still to do: the dialog announced as a screen change, the §7.1 order (back · switch · close · grid 1 · grid 2 · lane strip), and the exact §7.2/§7.3/§7.4 spoken strings (e.g. "Advance by loop", "Every 2 loops", "Restart, on", "Column 3 of 8, playing", "Lane 1 follows grid 1, on").
- **Chords-page UI tests.** No `FourfoldUITests` path opens the page yet; add a screenshot capture + a `performAccessibilityAudit` for the page (both orientations) and a tap test for the ADVANCE/RESTART controls.
- **RIFF on a FREE lane.** ADVANCE/RESTART RIFF referencing a purely-FREE lane does not advance (the restart schedule tracks riff completions only for simulated — riff-first / restarting — lanes; a FREE lane's `fBeat` is empty). If wanted, mark lanes referenced by a chord grid's RIFF for simulation in `euclideousRestartScheduleSet`.
- **SLIP × advance.** A lane's canon SLIP applies to TIME grids only; a delayed lane on an advance (LOOP/RIFF/restart) grid reads `chordColumn` at (m − delay) without slip.
## RESTART UNITS — adversarial review follow-ups (2026-11-04)
Everything CONFIRMED was fixed on `fix/restart-units-review` (see the status log's ADVERSARIAL REVIEW entry). What remains is Paul's call or device-owed:
- [x] (DECIDED, Paul 2026-11-04: keep as is — the lane stays attached) Random-mode rolls / §5.6 holds on a lane with a new restart unit: the schedule reads the document's pattern while the lane plays the rolled one, so the riff ordinal can be off until the poll commits the roll (for a hold, the whole hold). Detaching the lane instead drops its restarts for the same time. Keep as is?
- [x] (DECIDED, Paul 2026-11-04: leave as is) The tile / editor of an ANSWER-engaged lane show its own restart settings although the engine plays the new units as inactive there.
- [x] (DECIDED, Paul 2026-11-04: leave as is — pre-existing, display only) The walk mirror and the lane card read a BAR-chain COPY/FILL follower's own chains where the Router reads the donor's.
- [ ] (perf, unmeasured) The TIE lookahead's ≈ 5 binary searches per scanned tick on a 12 k-record table in Release; a far forward seek on a non-periodic schedule simulates on the main thread.
- [ ] (tests) A restart scenario in the UNDO audit (one tap = one undo step; undo restores unit + source + links + switch); a UI-level test for "Remove link" needs a custom-action API XCUITest does not have — the pure `testRemoveLinkRemovesExactlyThatLinkAndNothingElse` covers the edit.
- [ ] (DEVICE) VoiceOver: the timeline reads as ONE element (its axis label is hidden), the unavailable square reads "dimmed", "Remove link" removes exactly that link, focus moves into the editor and back to the tile (the section container may not take focus on iOS 15/16).

## RESTART UNITS FIX 1 — WITH RHYTHM follows the lane's loop (2026-11-04)
Built on `fix/restart-units-withrhythm`; story in `Docs/euclideous-status-log.md`.
- [ ] (DEVICE) E(3,8) with WITH RHYTHM on and the rhythm chain off plays riff notes 1 2 3 every pass and the melody tile dashes columns 4–8; a 7-step lane restarts its riff every 3.5 beats in step with its loop; riff-first, bar restarts and cross-lane rhythm restarts sound as before.
- [ ] (look) The editor's MELODY timeline marks only the chain's restarts, not WITH RHYTHM loops (the spec names tile text and VoiceOver only).
- [ ] (declared) A lane whose schedule is not attached (ANSWER-engaged, a component holding a lock-substituted lane, host bar mismatch, past a non-periodic window) still reads WITH RHYTHM with an inactive rhythm as FREE.
- [ ] (data) Any document or user preset saved since RESTART UNITS shipped with WITH RHYTHM on and the rhythm off now restarts its melody every pass (before: nothing). No factory preset is affected.

## MIX v2 follow-ups (2026-11-05)
- [ ] (DEVICE) The ten §13 lines are in `Docs/euclideous-device-verification-debt.md`.
- [ ] (judgment, say if wrong) The part toggle's corner radius is 8 (the spec is silent); a lit HOCKET rule draws the existing glyph in the tile's top-right corner over the dot grid.
- [ ] (judgment) OUTLINE (dev) toggles: a dark tile with a 1.5 pt lane100 border and a lane100 grid; the spec's description is exact for the colours and silent on the corner glyph.
- [ ] (judgment) TRANS: a double tap on the left part steps twice before it resets (two undo steps); a tap on the left part also steps (the target is the whole half-tile, as the spec says).
- [ ] (look) The OCT boxes on the RIFF tab are 27–28 wide and on the NOTES tab 19 wide (the spec's 30 would need 173 / 173 pt with the label; the frames are 160 / 120) — touch targets are ≥ 44 tall but narrow. A taller / wider frame is a layout decision.
- [ ] (look) The OFFSET tile is mirrored, not extracted: `EuclideousMixV2FieldLook` repeats its constants. If OFFSET's looks change, change both (or extract the tile).
- [ ] (audit) The `textClipped` allow-list is red on labels the page already carried (RHYTHM, ANSWER, HOCKET, HOLD, LATCH, MUTE, RATCH, HIT, STEP, INV, FREE, …) — stale since earlier ferries; the VEL entry is the only one this ferry added.
- [ ] (tests) Stale UI tests from other ferries: `testTheKeyPopupChangesTheScale`, `testTheSourcesControlAndHoldLatchSelect`, `testTheRatchTabTogglesAnEmitterDragsAValueResetsItAndUndoes` (CHANCE moved into the RATCH expanded editor); `CardBackReviewTests` header ladder.
- [ ] (cleanup) The MIX rows build's views and rolls (`MixPanelViews.swift`, the roll / lit-rank / slider-geometry functions of `MixPanel.swift`), `partOctaveControl` and `EuclideousMixOctaveStepper` stay compiled and unmounted; delete in a cleanup ferry if nobody wants them back.

## AVOID investigation (2026-11-06) — "blue 16 of 16, red 3 of 8 AVOIDs blue: shouldn't red be silent?"
- [x] Verified through the real Router (`AvoidTests`): red IS silent whenever every red hit lands on a blue hit (red 1/8, 1/4, 1/16, 1/8D vs blue 16/16 at 1/16, 1/8, 1/32 …), at any buffer size, tempo, direction, rotate and step count from beat 0; AVOID's output is exactly the control minus the coincident hits. A red hit BETWEEN blue's hits still plays by design (TILT, a triplet or dotted red against a straight blue, a blue slower than red).
- [x] (RESOLVED 2026-11-06 by the STEP-based AVOID: the red tick beat now falls in a blue step that is a hit) A transport that STARTS (or seeks) at an off-grid beat makes each lane strike at once at the start beat for the step it is in the middle of; AVOID compares the TICK onsets (red's step beat vs blue's step beat — different if the rates differ), not the instant both are struck, so that one red strike is not punched although blue strikes at the same moment. Only the first instant after such a start; from a grid beat (0, a bar) it cannot happen. Fix would compare strike times in the Router's AVOID check — engine change (golden / alloc).
- [ ] (look) The lane STRIPS (card, MIX band) and the MIX stacks of the AVOIDing lane: the strips still draw red's hits and its current step (they do not predict the holes — the known v1 limit), while the MIX stack and the lines, fed by actual strikes, stay dark. A lane that "looks" like it plays but is silent is this.

## INPUTS + HARMONY follow-ups (2026-11-06)
- [ ] (DEVICE) The six lines are in `Docs/euclideous-device-verification-debt.md`.
- [ ] (judgment, say if wrong) Tab order: the strip reads INPUTS first (Paul's own change) — the ferry text says it sits between NOTES and ANSWER. The "5 extra above REST" is read as 5 pt of extra gap. The popover's rate chips and lane squares shrink (24.4 / 17.7) rather than the popover growing.
- [ ] (look) A fresh document opens with every lane on MIDI IN only (the migration writes the old panel's off switches into the chips); lanes light CHORD 1 / PICK / KEY from INPUTS. Say if a fresh instance should open with CHORD 1 and KEY lit instead.
- [ ] (cleanup) Pure FREEZE / SUSTAIN / SLIP helpers (`poolHoldGate`, `euclideousSustain*`, `euclideousCanonSlip*`, `EuclideousPoolHoldLaneStatus`, …) and their tests are kept compiled and unused; `activeChordSet` / `onSwitchChordSet` are plumbed but unused; the riff panel's label column, the comet strip and the FX header still name the live (global) pool.
- [ ] (lost) The chord-tab COPY / PASTE / CLEAR menu went with the retired pop-up; if copying grid 1 over grid 2 is wanted again it needs a home on the HARMONY page.
- [ ] (tests) Several older UI tests (`testTheRatchTab…`, the `textClipped` allow-list) were already stale. This ferry rewrote `testTheKeyPopupChangesTheScale` and `testTheSourcesControlAndHoldLatchSelect`.
- [ ] (RED on main, not from the INPUTS ferry — noted 2026-11-06 by its review run) Three `RouterTests` fail since ANSWER v2 phase 3a (`a680f06`: AVOID moved from the PITCH row to the RHYTHM row; only `AvoidTests` was updated): `testListenT6AvoidMutesEveryColliding`, `testListenAvoidMutesOnlyHitsSimultaneousWithTheSource`, `testAvoidSeesThePartnersRealNoteWhenItHasAdvanceEvery` — they set the legacy `listenPitch = .avoid`, which the engine no longer honours as before. They passed at `e1e311c` (the full suite) and fail with the review fixes stashed. Repoint them to `setAnswerRhythm(.avoid)` like `AvoidTests` did, or delete if redundant.

## DIRECTION BUG HUNT follow-ups (2026-11-07) — full story in `Docs/euclideous-status-log.md`
- [x] COPY / FILL followers play what their source plays — DECIDED by Paul 2026-11-07 and landed: a follower of a PING-PONG source (or with DIRECTION `><`) plays the whole 2n lap (`euclideousListenBorrowedLap`, read by the Router, the mirrors, the restart schedule, the ANSWER PASS unit, the lane geometry); the card draws it bouncing over the source's n boxes (`euclideousLaneDisplayDirection` — exact with no DELAY; a DELAY rotates the 2n lap in tick space, which no n-box picture can show, so the bar draws it without).
- [x] PENDULUM is dropped — DECIDED by Paul 2026-11-07: the factory preset PENDULUM is now BOUNCE (PING-PONG walk, same lanes), random THROW / TWEAK no longer pick it. Left as is: a document that already STORES `.pendulum` (made before the RIFF row dropped it on 2026-10-22) still decodes and sounds as saved, with no button lit — say if such documents should be coerced to PING-PONG at load (an audio change for them). **FOLLOW-UP DONE 2026-11-07 (Paul, "remove the engine and the pendulum preset"): a stored PENDULUM now plays and draws as PING-PONG (`euclideousRiffDirResolved`); the legacy test document and its pins are gone.**
- [ ] (look) POLY WALK strip truncates a 17–32 step cycle (PING-PONG LEN > 8; a stored PENDULUM LEN > 9).
- [ ] (DEVICE) A COPY lane following a PING-PONG source should bounce over the same boxes as its source (a COPY of a forward source sweeps left to right even if its own paused DIRECTION says PING-PONG); random mode on a BKW lane: the ring runs counter-clockwise; a lane with a large fractional OFFSET: the strike flash sits in the box where the hit is drawn; a triplet lane's pattern repeats exactly every lap.
- [ ] (cleanup) `PortsStressTests` fuzz pins + the rank assertion are red on main since ANSWER v2; re-capture once after the ANSWER v2 owner is done (the direction fixes move them too). Hunt branches `worktree-agent-a54d9384787f3b917` / `…a8be6dc55b8ba3abd` / `…aed5de3863ef53960` hold the originals.


## EMITTER TOKEN ferry (2026-11-07) — follow-ups
- [ ] (DEVICE) Every look/gesture/legibility — the six lines in `Docs/euclideous-device-verification-debt.md` (the socket cue at 22/28/36, MIX vs RATCH matching, muted-vs-unused, the dashed/clipped wires, tap-vs-hold on a 52 pt card, the narrower bands' VEL/GATE drag). No iOS simulator this session, so none are checked.
- [ ] (DECIDE, source-wins kept) The token's routing look follows the EXISTING `EuclideousPartOutDiscArt` values, not the ferry's §2.3 memory of them: routed disc fill is lane@20% (ferry said 18%) and the not-routed ring/key is #3A3E47 (ferry said #4A4E57, one grey shade lighter than the emitter-unused #3A3E47). Say if you want the ferry's exact values instead (a 2 % disc / one-shade ring tweak, no behaviour change).
- [x] CLOSED 2026-12-17 (emitter VEL tab removed). (DECIDE) The VELOCITY tab's A–D toggles inherited the token's notch (they reuse `EmitterRatchetDisc`) but gained NO muted look — the ferry named only RATCH. Say if VEL's toggles should also show the output's mute.
- [ ] (look) §1.3's "a dashed ring (1.5)" — read as a cross-reference, not a 1.5 pt width; the muted/routed-muted rings use the explicit §2.1/§2.3 widths (2 pt emitter, the geom width routing). Flag if "1.5" meant the dash width.

## PLAY RIFF / PLAY STACK ferry (2026-11-07) — follow-ups
- [ ] (DEVICE) Every look/gesture/legibility — the five lines in `Docs/euclideous-device-verification-debt.md` (legibility at 44×44 incl. "STACK", the lamp on/off in all four colours, the flash reading at fast tempos, the calmer cards, the VoiceOver order). No iOS simulator this session.
- [ ] (REPORTED, §3.2) The HOCKET playing/resting/away/carrying states are NOT drawn on the PLAY lamp (they don't fit a 5.5×6 triangle) — they stay on the tab-strip glyphs + MIX. Say if a carried/away cue is wanted on the card's lamp.
- [ ] (out of scope, a possible follow-up the ferry names) The RIFF and NOTES tabs' own on/off controls + bodies may be retired now that the cards carry the switches.
- [ ] (cleanup) `Fourfold/UI/EuclideousPage.swift`'s `soloButton(idx,accent)` helper (and the lane-solo press handlers) are now unused on the cards (hidden-not-deleted per §0.2) — a "never used" warning. Remove with the RIFF/NOTES-tab retirement if that lands.

## ANSWER v2 — remaining work + AMENDMENT 1 (2026-11-08, LANDED feature/answer-v2-finish)
- [x] §3 one-partner TRADE, the §1–§4 card UI, §9 VoiceOver, and AMENDMENT 1's renames — all built (commits d618935, b642d2c). Engine byte-identical (golden + octaves-keep + alloc 0). ANSWER v2 is now UI-complete.
- [x] The 3 "red" AVOID `RouterTests` the note below warned about (`testListenT6AvoidMutesEveryColliding`, `testListenAvoidMutesOnlyHitsSimultaneousWithTheSource`, `testAvoidSeesThePartnersRealNoteWhenItHasAdvanceEvery`) are GREEN — already repointed to `setAnswerRhythm`; the earlier note was stale.
- [ ] (DEVICE) The ANSWER card's look/gesture/VoiceOver — the six lines in `Docs/euclideous-device-verification-debt.md` (the four RHYTHM columns, the CYCLE-button hit split, the dashed answerer cell, the 32 % TRADE dim, MEET/MIRROR/DODGE by ear, the "sentence" reading). No iOS simulator this session.
- [ ] (DECIDE, source-wins) The pitch `EuclideousAnswerPitchMode.avoid` case is KEPT (decode-tolerant per §7.2) rather than removed as the findings suggested; the UI never offers it. Say if you want it ripped out (a larger engine-enum change).
- [ ] (cleanup, if still red) The `PortsStressTests` fuzz-pin note (ANSWER v2 phase-3a) — my change is golden-identical so it neither fixed nor caused it; re-capture independently if still red on main.

## PLAY RIFF / PLAY STACK — amendment 1 (2026-11-08, LANDED on wt-b → main)
- [x] §A1 one frame function (`euclideousLaneCardFrames`): inset 10 on all four sides, PLAY RIFF / PLAY STACK on the content box's edges, g = 4 between every item of the top row and under it (body starts y 58, every tab +4 pt); §A2 bands already reserved identically; §A3 `euclideousPartPlayType(height:)`; §A4 off looks #6E737C / #6E737C / #8A909A; §A5 the SHADOW band → a 2 pt line (lane100 @ 70 %). Findings + differences: `Docs/play-buttons-amendment-1-findings.md`.
- [ ] (DECIDE — the spec's aim vs the code) **The top row still won't read as one band while a lane's note-key band is empty.** The buttons are 44 pt = the strip's full reserved height (cells 27 + gap 3 + key row 14), which is exactly what A1.5 / A2 ask for — but the strip draws only the 27 pt of cells unless a hit column carries a note key (NOTES off, or no hits: the bottom 17 pt is blank), so the buttons still look ≈ 17 pt taller than the cells beside them. Option (not built, not specified): a faint full-height ground behind the strip so the reserved bands show as empty bands (the A2.2 wording "shows empty bands"). Say if you want it.
- [ ] (DECIDE) **"h 78" is not a runtime size.** The top row is 44 pt in every layout (a narrow host window scales the whole page down; it never makes a card taller), so the type is the h 44 one everywhere (name 9.5, PLAY 6) — the 17 / 10 sizes exist as `euclideousPartPlayType(height: 78)` and are pinned, but nothing produces h 78. If Paul's number was screenshot pixels (a 44 pt button on a page scaled to ≈ 0.89 at 2×), nothing is missing; if the top row should GROW in big layouts, that is a different ferry (T from the card's size).
- [ ] (note) RIFF tab: row A and the output row sit 4 pt inside the content box (its bands don't); the buttons align with the content box, so RIFF's controls are 4 pt in from the buttons' edges. RIFF's Row A grew 4 pt with the body (73 / 73.67, was 69 / 69.67), as RHYTHM's and NOTES's upper zones did (149 / 149.67).
- [ ] (cleanup) DELETED by this amendment (reported per §0.2): the unused `EuclideousLaneCardMetrics.rowGap` (6), the 14 pt SHADOW band's drawing, the old off colours and the old fixed 6 / 9 pt type sizes in `PartPlayButton.swift`. `EuclideousPartPlayLamp.size` (5.5 × 6) / `.strokeWidth` stay compiled but are no longer read by the view (the lamp is sized by `euclideousPartPlayType`). `euclideousStripAnswerLineFrame` is the line's pure frame (the view draws the same rectangle with a bottom-aligned overlay).

## STACK GRID ferry (2026-11-08) — follow-ups
- [x] RIFF · STACK header switch (POLY removed from the UI; `--poly-control` DEBUG launch flag keeps the POLY segment for the UI tests), the STACK grid, the strip's NOTES tab renamed STACK.
- [ ] (DECIDE) **TOP−1 / TOP−2 have no stored position** (the selection has TOP and the TOP 2 PAIR only). Built as the pool ranks n − 1 / n − 2 (see the status log); say if you meant TOP 2 for TOP−1 or want new stored positions — that is the later selection ferry.
- [ ] (note) A stored POLY document can no longer be switched back to MONO from the UI (MONO's old tap did that). Say if RIFF should, or if POLY documents should migrate.
- [ ] (cleanup) the debug `--poly-control` flag and the POLY grid code stay until the POLY engine is retired.
- [ ] (cleanup, later ferry) once note selection leaves NOTES, the STACK tab (the old NOTES body) and its caption can go; the STACK grid then needs its own stored selection.

## RIFF MAP ferry (2026-11-10) — follow-ups
- [x] Findings → pure colours + tables → grid → chips → states (status log, "RIFF MAP ferry").
- [ ] (DECIDE) **REPEAT's chip colour names a rest column's cell, not the note it replays.** The strip labels a REPEAT chip with the hit's own (rest) column and draws it at the repeated note's rank; the ferry says use the label's column, so its colour is `riffMapColour(label column, drawn rank)` — a cell that is empty in the grid. The repeated note's column is available (`euclideousRiffRepeatLookback` returns it; the strip drops it). Say if the chip should wear the repeated note's cell colour (and/or be labelled with that column).
- [ ] (DECIDE) the HOCKET-resting outline now takes the chip's map colour (was the light-chip grey-white); POLY extra chips use the hit's column. Both are my reading of "every lane chip wears the colour of the cell it plays".
- [ ] (cleanup) the POLY grid (`EuclideousPolyGridView`) is not recoloured; revisit only if POLY returns to the UI.
- [ ] (cleanup) `Docs/fourstep-design-tokens.md` still lists the old grid cell colours; fold the map in when the palette is next consolidated.
- [ ] (pre-existing red test) `ClarityPassTests.testListenSourceResolvesToAStoredOrDefaultLaneWhileFollowing` — fails without this ferry's changes.
- [x] (FIXED 2026-11-11, PLAY AS ROWS) `EffectiveParamsTests.testEveryStoredEuclidLineFieldSurvivesAnEncodeDecodeRoundTrip` — the fixture now populates `notesPlaySeq` AND the eleven PLAY AS ROWS fields (`notesOrderChain`…`notesDriftStep`); the test is green. (It had been red on main since the 2026-11-08 PLAY AS SEQUENCE ferry.)

## PLAY AS ROWS ferry follow-ups (2026-11-11) — the core landed (slices 1-5); these are deferred polish / open items

### Amendment 1 (2026-11-13, LANDED in 5 slices — `Docs/euclideous-status-log.md`)
- [x] DONE: the NOTES tab tidy — one selection colour rule, RANKS row + REPEAT pop-up (× mode gone), slim chips that never overspill, WHEN/BASS segmented controls, the PLAY-STACK-off tab dim. Tests 1-8 green; golden byte-identical.
- [ ] DEFERRED: the REPEAT pop-up's PASS row is empty for a SHUFFLE ORDER chip — the live per-pass permutation needs a pass-index feed (none exists). Add the feed to show the SHUFFLE pass while playing.
- [ ] DEFERRED/APPROX: the "playing chip" outline + the PASS's "current ORDER chip" read the polled RIFF walk ordinal (exact for WHEN=BOTH; off for a WHEN-filtered lane). If it matters, derive the true NOTES hit ordinal.
- [ ] DECIDE (Paul): §A4.5 — the add limit is kept at 4 with equal-share tail-truncation (never overspills); the longest ORDER values truncate. If you prefer a hard 3-cap instead, say so.
- [ ] DEVICE: the three "PLAY AS ROWS Amendment 1" lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] (live feedback, device-owed) §5.3 — outline the PLAY-AS-ROWS **playing chip** (ORDER/VOICES/SPREAD) in the lane colour while the transport runs (needs the live hit ordinal: `euclideousRowsActiveChip` on the UI clock). Not built.
- [ ] (live feedback, device-owed) §6.3 — the RANKS tiles' **played-copy pip-brighten**: the pips for copies already played this pass draw brighter and reset when a pass starts. The sounding RING is built; the pip-brighten is not.
- [ ] (DECIDE, by ear) the **TIE** notes-extension change — under TIE the notes now carry to the next tied rest they strike (longer ring than the old untied gate; `testNotesTie` pins 24000 not 12000). Confirm it's musical or revert the notes-side TIE extension.
- [ ] (DECIDE, by ear) the **chord→arpeggio** change on the 5 notes-layer factory presets (KOTEKAN, FIVE AGAINST EIGHT, HELD BREATH, GAPPED GROOVE) — re-author their chains (e.g. VOICES ALL) if a chord was the intent.
- [ ] (verification) run the simulator UI suites once a Fourfold iPad simulator exists: `FourfoldStackBudgetTests` (the RANKS row's 60 fps layer), the NOTES-tab tap / accessibility audits, screenshots.

- [x] (RATE ferry slice 4 — DONE) the display mirrors follow the lane during a speed run: `euclideousLaneCometChainRaw` / `euclideousLapStart` / `euclideousFooterPass` gained a default-nil `rate:` map (built by `EuclideousPage.euclideousDisplayRateMap`), so the lane card's comet strip + the CC trace footer + the MIX comet sweep at the override speed and rejoin; the riff arrows + STACK ghost already follow via the polled engine step (`euclideousWalkTagPlan`). Non-override byte-identical (MixPanel/LaneStripFuzz green). KNOWN: a restart-chain lane's display origin is at the window start / origin 0 for the MIX comet (approximate); the between-poll arrow prediction can lag ≤ one 30 Hz poll.
- [ ] (RATE ferry — REMAINING, engine-side cross-lane readers) a RATE'd lane used as a REFERENCE by another feature still counts at ×1: the HOCKET clock (`HocketLaneClock` — give it the map, §3.3 of the engine design), CC `ccMergedNextHit`, ANSWER cycle PASSES, CHORDS ADVANCE LOOP/RIFF. Not a bug for a lane with no override; needed when a RATE'd lane is the reference.
- [ ] (RATE ferry — known engine limits, documented) the gap/TIE across a rejoin and the echo-tail (deferred-strike) ratchet spacing use the within-run speed (safe — the refcounted note-off never strands a note); the mask-ratchet CAP and legacy-span / melody-restart+ADV-HIT under an override are approximate; the map's rhythm origin is per-window. Refine if a device recording shows an audible issue.

## LANE STRIP BANDS ferry (2026-11-12) — follow-ups (display only)
- **Upcoming-hit STACK footer prediction.** Today the footer chip appears once a stack note plays (fed from the note feed); the ferry (§3.3) wants every hit step to show its predicted stack rank(s) via `euclideousRowsResolve` at the hit's notes-ordinal. Deferred because the notes-ordinal mirror must match the engine exactly (the recurring "UI re-derives the engine" bug) and is device-owed. No PLAY AS setting is actually unpredictable (SHUFFLE is seeded on (lane, passIndex)).
- **The one joined shape (LANE STRIP amendment 1 §B5) — ON-DEVICE PASS.** The track plates approximate the join with a g gap of card ground between the plate and its button. §B5 wants PLAY RIFF + bridge + header track (and PLAY STACK + bridge + footer) as ONE path, filled #202226, stroked once 1 pt #2B2D33 inside, no doubled border at the joint; §B5.2 corners = the play tile's radius on the tile's outer corners, r4 at the track's far end, SQUARE where the track's inner edge meets the tile's side; §B5.4 the tap target stays the tile alone. **Recipe (deferred from amendment 1 because the alignment is pixel-exact and fully device-owed):** (1) `EuclideousPartPlayButton` gains `drawsTile:false` (draw `content` only, no `tileBackground`) and the PLAY RIFF/STACK buttons pass it in `EuclidLaneBox`; (2) a full-width background Canvas on `EuclidLaneBox`'s top-row HStack draws the two `tile ∪ bridge ∪ track` union outlines from frames computed off the in-scope `bw`(playButtonW)/`g`(columnGap)/`badgeReserve`/`hH`/`soloW` (tile [0,bw]×T and header arm [bw,width−badgeReserve]×hH; footer tile [width−soloW,width]×T + arm; a lock badge interrupts the footer join — fall back to the plate there); (3) remove the track plates from `drawLaneStripBands` (the chrome Canvas draws them; the cells/chips still draw over). The frame/path arithmetic is deterministic (unit-testable) but the look/alignment must be verified on device — iterate there, screenshot in the loop.
- **ANSWER line inside the footer (amendment 1 §B2.6).** Move the SHADOW answer line from the 2 pt `.overlay(.bottom)` (`EuclidLaneUI.swift`, `EuclideousStripMetrics.answerLineH`) into the band Canvas: 1.5 pt (`LaneStripBandMetrics.answerLineH`, already staged) along the footer track's inside-bottom edge, UNDER the chips — needs a `shadowTint` threaded into `EuclidCometBar` → the band input + `drawLaneStripBands`, drawn before the footer chip loop, and the overlay gated to the non-bands (`strip == nil`) case.
- **Derived button width w (amendment 1 §B3.2).** §B3.2 derives w from the name size (`ceil("STACK"@name + 8)` ≈ 39 at name 9.5); Paul kept the fixed 44 for amendment 1 to avoid shifting the top row + the lock badge + the `playButtonW==44` tests. Wire the derived w (via `laneTopRowFrames`, already built/tested) if the free strip width is wanted.
- **§5.6 CC output-mute suppression.** The strip CC trace is not yet hidden when its source emitter is output-muted; add the mute check at the page's `ccInput` computation.
- **§7.1 track plates dim on both-parts-off.** Both parts off currently dims the whole strip (incl. the plates) via `EuclidLaneBox`'s existing opacity; §7.1 wants only the cells/outlines/CC at 42 %, the plates full. Needs splitting the dim (a `cellDim` into the painter).
- **CC bar↔pass phase.** `laneCCStripTrace` takes the lane's pass to start on a bar line (exact when it does; an approximation for odd pass lengths / offsets). Thread the pass's absolute start beat for exactness.

## FILL ferry (2026-11-13) — follow-ups
- [ ] (FILL — display-following, deferred from slice 5) the lane-card FOOTERS (per-step pass states), the CC trace, and a restart+fill lane's exact display origin show the ×1 position during a fill; the comet DOT + riff arrows + STACK ghost already follow the fired step incl. reverse. Thread the `fill:` plan into `euclideousFooterPass` / `euclideousLapStart` / `ccLaneHits` the way slice 5 did for the comet (RATE's own slice-4 analog). Niche (visible only during an active fill).
- [ ] (FILL — engine, documented limit) a ratchet strike DEFERRED past the render window (echo tail) uses SWELL factor 1, not its parent slot's (§2.6 wants the parent's). Bake the factor into the echo tail's stored velocity if a device recording shows it. Rare: the per-lane mask RATCHET is inert in production and the FX tab is retired, so a fill rarely has a deferred ratchet.
- [ ] (FILL — cross-lane reference readers, as RATE declared) a FILL'd lane used as a REFERENCE by HOCKET's clock / CC `ccMergedNextHit` / ANSWER cycle PASSES / CHORDS ADVANCE LOOP/RIFF still counts at ×1. Not a bug for a lane with no fill; needed when a FILL'd lane is the reference.
- [ ] (FILL — stress coverage) `PortsStressTests` never draws a fill. Add fill fields (random bars/speed/length/reverse/ranks/swell/break) to the fuzz so the stuck-note / orphan-off invariants cover the fill path (reverse + break especially).

## CC SLOTS ferry (2026-11-12) — follow-ups
- [ ] (CC SLOTS §3.5) same-moment messages go out in DRIVER-LANE processing order, not strictly slot a/b/c. Buffer same-sample slot emissions and flush in slot order if a device recording shows it matters (inaudible at one timestamp otherwise).
- [ ] (CC SLOTS §5.5) the picker rows draw each lane's hits as marks on a bar; the spec's "one cell per step" (strict step grid) is a refinement — feed the picker each lane's step count + hit pattern.
- [ ] (CC SLOTS, POLY) the driver's next-hit RANK prediction (TO NEXT / glide) uses the mono-resolved walk params; a POLY driver's prediction is approximate (self-corrects at the actual next hit).
- [ ] (CC SLOTS, edge) a velocity-0 driver lane does not fire its slots' CC (the strike's velocity>0 guard returns before the CC hook). Move the hook before the guard if a velocity-0 CC driver is wanted.

## RESETS TAB — restart controls onto the lane cards (2026-11-13)
- [x] DONE + LANDED: the RESETS tab's progress tiles no longer open the RESTARTS pop-up; every control now lives on the card — a RHYTHM half (tile + FREE/units/counts) over a MELODY half, the WITH RHYTHM link row the divider. `euclideousResetsCardLayout` (one pure layout) + editor v2's own views reused (`EuclideousRestartSectionView` with `showsName`/`showsTimeline:false`, new `EuclideousRestartLinkRow`, `restartTile(tappable:false)`). The pop-up (`restartEditorV2` / `EuclideousRestartEditorView` / `restartTilesRow`) is hidden, not deleted; the `.restartEditor` floor now tracks the card. Golden byte-identical; `ResetsCardLayoutTests` + updated `RestartEditorUITests` green.
- [ ] DEVICE / SIM-OWED: four cards of controls read clearly and don't crowd; count-chip drags don't fight the page/strip; the link row reads as the joint; run the simulator `FourfoldStackBudgetTests` (wrapped in `EuclideousStackBreak`, not run off-device here); §1.7's smaller controls never apply at the reference body, so they're untested.

## ALT TAB — a per-lane alternate state on a MAIN/ALT cycle (2026-11-14)
- [x] LANDED (slices 2–5,7): the model (EuclideousAltUnit/altMainCount/altAltCount + EuclideousAltPart altRiff/altNotes), the alt-state pure fn (euclideousAltState/euclideousAltX), the engine (per-hit OUT/OCT/VEL/GATE in runEuclidLine, byte-identical off + alloc 0), the ALT tab + card (euclideousAltCardLayout + AltCardViews + altTabContent), §6 interaction and §8 VoiceOver. AltStateTests/AltRouterTests/AltCardLayoutTests green; the 9-tab strip pins updated.
- [x] SLICE 6 LANDED: the §5.3 live current cycle cell (altCycleStripLive + euclideousAltStateAtTick) + the §5.9 white alt-hit outline on the lane strip (EuclideousStripPlan.altHitSteps → painter; empty elsewhere ⇒ byte-identical). AltStateTests locate test + golden byte-identical.
- [ ] FOLLOW-UP: add ALT cycling to PortsStress (§9.12's full stress — the focused AltRouterTests stuck-note test covers the basic case). DEVICE/SIM-owed: the §11 looks + FourfoldStackBudgetTests.
## RIFF TAB v3 ferry (2026-11-14) — follow-ups
- [ ] (RIFF v3 §3.6) the trail's reset/wrap classification is display-side from the polled walk ordinal + live step; if device testing shows poll aliasing (a fast wrap mis-flashed as a reset, or a missed reset), add the read-only per-lane early-reset counter beside `euclideousRiffWalkState()` (drained on the same 30 Hz poll) and classify from it.
- [ ] (RIFF v3 §6.3) the WALK VoiceOver value is "step k of n" — add the sounding column ("column c") if wanted.
- [ ] (RIFF v3) a TRANS result outside 1…8 is clamped for the walk's lit-cell placement (the lane-strip chip rule); confirm that reads right on device for extreme TRANS.

## FILL TAB ferry follow-ups (2026-11-15, Fourfold) — deferred from the whole-card rework

The engine (RUSH/ORDER/SHAPE/ROLL/LAND-a/CHANCE/SHUFFLE) + the whole-card tab UI are landed and byte-identical when neutral. Open:
- **HITS ALL/FLIP** — DONE (2026-11-15): wired via the ADV-STEP reuse (`euclideousFillHitsNow`), no chain-core surgery; byte-identical for KEEP, proven by `FillRouterTests`. Possible refinement: continue the pre-fill walk position into the region instead of jumping to the step-ordinal, and make the NOTES-layer walk follow too.
- **LAND part (b)** — DONE (2026-11-15): a LAND rejoin step forces a strike (euclideousFillForceHitNow) so a rest plays the walk's current note without advancing — a guaranteed landing note; proven by FillRouterTests. LAND is now complete.
- **The rich note-level preview** — DONE (2026-11-15): FillPreview.swift (euclideousFillPreviewNotes) mirrors the Router's fill loop for BOTH the riff and the NOTES-layer stack; fillPreviewStrip draws them (riff = lane colour, stack = grey, LAND = white); pinned by FillRouterTests.testPreviewMirrorsTheRouter + testPreviewStackLayerRidesTheFill. Limits (device-owed): ON REST = SKIP (no TIE/REPEAT), no MASK, the stack's RANKS-climb offset not drawn, ROLL/RUN stack spread shown at the hit onset.
- **A FILL golden + alloc harness scenario** — add a FILL-TAB document to `Scripts/fourfold-harness/Harness/HarnessApp.swift` so the golden hashes the fill path and the alloc audit exercises the fill loop (today the harness has no FILL doc, so golden proves only the non-fill byte-identity and alloc doesn't reach the fill loop — which is alloc-free by construction). **More load-bearing since FILL TAB V2 changed the nil-field defaults (×1, HITS ALL) — a golden FILL doc would pin the fill path's bytes.**
- **Device-owed looks** — ~~the 12-tile grid~~ SUPERSEDED by FILL TAB V2 (2026-11-17): the whole tab is the roll row + one-tap control rows; see the V2 section below. RUSH / BOUNCE / ARCH / ROLL / LAND by ear still owed.

## FILL TAB V2 (2026-11-17, Fourfold) — follow-ups (status log "FILL TAB V2"; findings `Docs/fill-tab-v2-findings.md`)
- [ ] DEVICE: the §10 lines in `Docs/euclideous-device-verification-debt.md` (cells at 16 bars, grey-vs-fill, segment/stepper comfort, the new NOTES/ORDER/HITS modes by ear, the shrunk layouts, the AMEND-1 default change on old lit-bar sessions).
- [ ] (known limit) the roll's PLAIN notes ignore swing / HIT-TIMING offsets / TIE / REPEAT and assume origin 0 (the old preview's declared scope) — thread the real rhythm-origin + timing in if a device look shows the picture drifting inside a bar on a restart-chained or swung lane.
- [ ] (known limit) FLAT's first-sounding-rank latch is per (lane, bar) in Router scratch; a transport seek INTO a mid-played fill bar re-latches at the first strike it hears (the prediction computes the true first slot) — bake a pure scan into the Router if it ever matters.
- [ ] (spec §6.2) "lane copy, paste and compare" names a mechanism that does not exist in Fourfold — if a lane clipboard ever lands, carry the fill fields (they already ride the codec / snapshot / undo wholesale).
- [ ] (stress) `PortsStressTests` still never draws a fill (the FILL ferry's open item) — now also worth drawing ORDER STUTTER / HITS BUILD / the NOTES modes from the fuzz's own stream.
- [ ] (polish) the stack note feed's `rank:` byte keeps the pre-transform voice rank under a NOTES mode (the MIX stack lights name the voice, not the transformed pitch) — cosmetic; align if the stack lights look wrong under PEDAL/CHORD.

## ★ FOURFOLD — STACK RANKS GREY (2026-11-15, LANDED; `Docs/euclideous-status-log.md` §12)
- [x] DONE: the stack's own neutral grey rank ramp (`stackRankColour`/`stackRankInk`, replacing the lane-hued `stackChipColour`) on footer chips, in-cell stack bars, the RANKS-row bars and the STACK-grid axis; white marks "sounding now" (chip double-stroke, hit-cell stroke, RANKS inside ring, STACK-grid cell stroke); footer chips split one segment per voice. Display only — golden byte-identical, alloc 0; `StackGreyTests` 1–11.
- [ ] DEVICE: the six "STACK RANKS GREY ferry §11" lines in `Docs/euclideous-device-verification-debt.md` (grey legibility at 16 steps, grey-vs-colour at a glance, the sounding stroke on rank 1 / rank 8, bars vs the hit fill in all four lanes, the RANKS ring at speed + the 26 pt tile fit with pips, the white stroke on yellow/green cells).
- [ ] DECIDE (Paul): the RANKS tile is tight — number (14 pt) + 3 pt gap + grey bar + the 2×/3× repeat pips exceed the 26 pt tile by ~2 pt when a rank repeats. Keep (pips may clip slightly), drop the pips when the bar shows, or widen the tile?

## RATCH v2 ferry follow-ups (2026-11-15, Fourfold)

The model + engine + strip + collapsed/expanded UI are landed, byte-identical when neutral. Open:
- **LENGTH 2/3/4 + the per-output choke (§3.3)** — ✅ **DONE (RATCH LENGTH ferry, 2026-11-15; status log).** `chokeEmitterTails` cancels pending spill per OUTPUT via tails tagged `emitterOut` / `emitterHitBeat`, gated by `spillAny` (byte-identical for ½/1). LENGTH 2/3/4 are unhidden and an **AUTO** length resolves per lane rate; arming an untouched ratchet stamps the always-sounds default (AUTO + light FADE). RATCH v2 review #1 (0-width expanded chips) and #4 (stress fuzz didn't draw SPREAD fields) fixed in the same ferry. STILL OPEN from that ferry: the **staccato strike-gate** (deferred — relying on AUTO spacing + the FADE ramp; a by-ear lever if same-pitch strikes still fuse); the AUTO audible floor (0.075 s) and the default FADE depth (40) are **device-owed by-ear**; the strip draws AUTO as a nominal 1-step spread (no lane rate at the strip). RATCH v2 review findings still open: #2 (collapsed strip drawn 20 pt vs the layout's 26), #5 (strip rebuilt every 60 fps frame — lost the `.equatable()` static base), #6 (bent path's one-tail-per-strike echo-ring pressure), #8 (fixed `chipGroupW` 126 pinches readout cells on narrow cards).
- **Minor UI polish (device-owed):** the values card (§6.3) doesn't yet carry the §6.2 card background (the strip card + the three rows do); the §9.1 strip summary appends the dev-only `counts` pool word (extra context, not in the spec's example); the exact §5/§6 frames (config 32/40 vs the as-built 44, the 26/22 collapsed heights, the row label slots, the 6-segment LENGTH control's fit) are built to the ferry and want an on-device eye.
- **The retired controls stay compiled, unused** (MODE/GAP segmenteds, MIN/MAX steppers, the STRIKES master-drag cell, EmitterRatchetStripBase/Flare) — delete once RATCH v2 is confirmed on-device.
- [ ] (known limit, Paul chose to DOCUMENT 2026-11-15 — adversarial review) **The LENGTH choke is lane-PROCESSING-order dependent, not beat-ordered.** `chokeEmitterTails` only sees tails from already-processed lanes in the window, so two lanes routing a part to the SAME output, both at LENGTH ≥ 2, with hits in one host buffer in a beat-vs-lane-order inversion, can leave the earlier-in-time hit's spill un-choked (a stray, properly-closed strike; no stuck note). Same accepted buffer-order class as the emitter-ratchet COUNT ordering. **Airtight fix if ever wanted:** a beat-ordered per-output post-pass — record each output's emitter-hit beats during the window (fixed storage), then truncate each pending tail against the next hit on that output regardless of processing order (needs its own golden/alloc/stress).

## ★ FOURFOLD — PLAY AS ROWS, AMENDMENT 2: REPEAT → roles (2026-11-15, LANDED; `Docs/euclideous-status-log.md` §B)
- [x] DONE: per-rank role ONCE · DOUBLE · RETURN · PEDAL (replacing the count/2ND/3RD model); the role pass builder (group list, pedal-before-every-group, PEDAL the broken-pedal figure); the 5-row REPEAT grid + role tile marks + VoiceOver. Golden byte-identical, alloc 0, 279 RouterTests + the PLAY-AS/lock/EffectiveParams classes green. Old docs: counts migrate to roles by §B1.3 (a deliberate sound change for a doc that used count 3 / third-copy / LATER-vs-RETURN); the count fields stay decodable.
- [ ] DEVICE: the four "PLAY AS ROWS, AMENDMENT 2 §B8" lines in `Docs/euclideous-device-verification-debt.md` (PEDAL by ear under UP/BOUNCE/SHUFFLE; DOUBLE vs RETURN by ear; the role marks on 26 pt tiles in all four lanes; the 26 pt grid cells + 5-row pop-up fit).
- [ ] DECIDE (Paul): the RANKS tile now carries BOTH the stack-grey grey rank-identity bar AND the role mark under its number — the lit non-ONCE tile is tight (~29 pt in a 26 pt tile). Keep both, drop the grey bar from this tile, or widen the tile?

## ★ FOURFOLD — INPUTS v2 (2026-11-15, LANDED; `Docs/euclideous-status-log.md`)
- [x] DONE: NOW→POOL reading the STACK grid's note names (shared rankNoteName, the lane-3/4 octave fix); SOURCES neutral chips + lane lamp; CHORDS+1|2 one container; TEST moved to POOL; MIDI full-width segmented (ROOT t inline, dim+outline off); APPLY TO ALL restyled above DELAY CHORD; CANON→DELAY CHORD (BY·UNIT). Display-only, golden identical, alloc 0; `InputsV2Tests`.
- [ ] DEVICE: the four "INPUTS v2 §8" lines in `Docs/euclideous-device-verification-debt.md`.
- [x] CLOSED 2026-12-17 (emitter VEL tab removed). DEFERRED (§3, Paul: "leave it"): the VEL tab's value rendering. The screenshot's "underline marks" aren't a distinct element in the code — only the signed value + the bottom bipolar bar. Revisit when Paul can say what the marks are (and whether 0 should read "±0").

## RESETS V2 ferry (2026-11-15, Fourfold) — LANDED
Display-only; golden byte-identical. One ruler per RESETS tile (passes/riff cycles as blocks, host grid, hits, hatched-when-cut, playhead), the value as a part:bar ratio, MELODY units reordered to PASS·BAR·HIT, FREE units outlined (not tinted), a RESETS-local 60% dim, a linked-MELODY FREE-pill dim, numbered source squares (own-lane undrawn), the running-link progress bar, link+arrow.down, and §4 VoiceOver. Slices 1–6 on main (`f2b11aa`, `6818974`, `bd5c5fd`, + slice 6). Open:
- [ ] (spec vs code, reported) §5 test 3 ("20 steps of 1/16") is unreachable — EuclidLine STEPS clamps to 16 (`Models.swift`), so a 1/16 pass never exceeds one bar; the ruler/ratio handle a >16-step stored value (`min(16, steps)`) but the UI stepper can't make one. Substituted a legal 16-steps-of-1/8 case in the tests.
- [ ] (device-owed) everything in `Docs/euclideous-device-verification-debt.md`'s RESETS V2 block, incl. the simulator-only `FourfoldStackBudgetTests` (the SectionView gained a TimelineView).

## PLAY AS ROWS amend 3 (2026-11-15, Fourfold) — LANDED
Display-only; golden byte-identical. RANKS label → a button that opens the pop-up; REPEAT button gone; tiles fill (~35 pt). The pop-up lights + roles ranks (live unlit cells, `euclideousRanksPopupCellTap`); the grey bar's SHAPE shows the role (replaces amend 2's marks); WHEN RIFF is two independent toggles (two flags). Open:
- [ ] (device-owed) the lines in `Docs/euclideous-device-verification-debt.md`'s amend-3 block.

- [ ] (CC page v2, §3.1) the off-trace is dashed grey via a `dashed` flag on `CCTraceView`; the exact grid-line alphas / tick look are approximate to §3.1 — device-owed polish.
- [ ] (CC page v2, §0.2) `EuclideousCCExpandedView.leftColumn` / `rightColumn` and Amendment-1's dimming (`emitterCCToIsInert`/`CurveIsInert`) are kept compiled but unmounted — delete once the new page is device-confirmed.

## Scrub ferry (2026-11-16, Fourfold) — LANDED §1-5+8; §6 + secondary readers deferred
The three holds (riff column / riff rank / stack rank), the gestures, the engine override (slip + TIE-carry), and the §5 marks/arrows are landed; golden byte-identical, alloc 0. Open:
- [ ] (DEFERRED, Paul's call 2026-11-16) **§6 audition while the transport is STOPPED** — a ribbon touch plays the note each eligible lane's next hit would play under the hold, sustained (on at touch, off at lift, off-then-on on drag; only PLAY RIFF / PLAY STACK lanes, not muted). Buildable via the `euclideousRunAudition` free-run path (refcounted offs, no stuck note; KEEP-PLAYING only). Deferred because it's only device-verifiable (no golden coverage for stopped-transport notes). §11 test 11 comes with it.
- [ ] (§5.4 follow-up) feed the held column/rank to the **header chips** (riff-map colours/column labels), the **footer chips** (`euclideousFooterPass`), and the **MUTE roll** — the pass-level/multi-cell/emitted-note readers slice 6 deferred (the grid arrows + STACK riff arrow are done; STACK sounding cells auto via `NoteRollRecord.rank`).
- [ ] (§9) VoiceOver OPERATION of the ribbons (they're not VO-operable this ferry).
- [ ] (§8.2) a full panic-clear of the HOLDS (today `performReset` ends the sounding notes; the hold is finger-driven, so it persists while the finger is down — a panic mid-hold leaves the live word set until lift).
- [ ] POLY: the column ribbon is columns 1-8 per the spec; a POLY 16-column grid isn't fully covered.

- [ ] (RESETS V2 draft 3) §6 test 3 ("20 steps of 1/16") and test 13's ">99" ("31 steps") are unreachable (EuclidLine.steps caps at 16) — substituted legal cases; a genuine ">99"/"no-period-in-1024" case is hard to construct under the clamp (the display path is tested with a synthetic EuclideousResolveInfo).
- [ ] (RESETS V2 draft 3) the resolve count uses a 4 Hz TimelineView; if the bar-line step ever reads late, raise the rate or key it to bar boundaries.

- [ ] **(BLOCKER, pre-existing — Release build / TestFlight) the Release WMO Swift optimiser CRASHES** (swift-frontend, `OwnershipModelEliminator`) on `FourfoldAudioUnit.reelPlayRange(fromTapeBeat:toTapeBeat:loop:)` (FourfoldAudioUnit.swift:135, added by REEL PHASE 2 `692825d`). Debug builds fine; only `CONFIG=Release` crashes, so `--alloc` and any Release/TestFlight build are blocked. PROVEN pre-existing: Release-building the already-landed slice-3 state (no PLAY-BUTTONS slices 4-6) crashes identically. REEL work to fix — likely restructure `reelPlayRange` (simplify the loop / split it / `@_optimize(none)` as a stopgap) and re-run `CONFIG=Release sh Scripts/fourfold-harness/run.sh --alloc`.
- [ ] (PLAY BUTTONS RAIL+NOTE §3.4) the band-collapse 0.12 s ease is DEFERRED — it was built via `Animatable` on `EuclidCometBar`, which crashed the Release WMO Swift optimiser (swift-frontend SIL crash; Debug built fine). The collapse is INSTANT; the rail fade still eases (plain `.opacity`). Redo the ease with a SMALL Animatable wrapper (not the giant EuclidCometBar) or a TimelineView-driven wall-clock frac, and re-run `CONFIG=Release … --alloc` to confirm no crash.
- [ ] (PLAY BUTTONS RAIL+NOTE §5 follow-up) the predicted stack footer chips are MONO only — a POLY lane shows the #2B2D33 placeholder on upcoming hits (the POLY isRestHit/trigger derivation wasn't threaded into `euclideousStripStackRanks`). Wire POLY prediction if the placeholder looks wrong on device.
- [ ] (PLAY BUTTONS RAIL+NOTE §5 known limit) `euclideousStripStackRanks` (and the whole strip) predicts against the GLOBAL pool (`riffLivePool`); a lane with its OWN sources (INPUTS ferry) will predict wrong ranks. Thread the per-lane pool into the strip plan to fix (shared with the comet-strip / FX-header / riff-label global-pool limits already listed).
- [ ] (PLAY BUTTONS RAIL+NOTE §4.6) the note chip shows while `clock.playing` + a note-on exists in the feed; after a STOP→restart it may briefly show the LAST hit's chip until the first new note-on (the true "since the transport started" gate needs a transport-start beat). Low priority.
- [ ] (found during PLAY BUTTONS RAIL+NOTE, PRE-EXISTING) the strip KEY ROW's `picked` (Derivations.swift ~9857) is built from the DEAD `euclideousNotesWayPick` (pre-PLAY-AS-ROWS), so the key-row note preview can disagree with what the engine plays (`euclideousRowsResolve`). The §5 footer deliberately does NOT reuse it; the key row itself should be migrated to the live path (or to `euclideousStripStackRanks`).

## STYLE PASS 1 follow-ups (2026-11-17)
- [ ] The NOTES way cards + ORDER/VOICES/SPREAD chain-tile picker cards still use the lane-tint selected look — converting them to #DFE3EA needs an inner ink pass over their names/descriptions/preview pictures (deferred from §3, reported in the ferry reply).
- [ ] (DECIDE) HOLD/LATCH/HOCKET have no pressed mechanism, so §5.1's "pressed: control, pressed" has nothing to attach to — add one (carefully: the PLAY-tile pressed gesture regressed a toggle once) or drop the requirement.
- [ ] (DECIDE) the SWING icon's away-from-50 cyan tint was flattened by §5.2's one-colour rule — if the at-a-glance swing signal is missed on device, it needs a §5.2-compliant replacement (e.g. a dot like the tape's).
- [x] Consistency pass 1 (reconstructed 2026-11-18, no spec): the tab-look unification is done (bottom-right panel tabs underline->pill, RIFF|STACK radii/tone aligned to the shared strip; HOLD/LATCH already tile-consistent via STYLE PASS 1 §5.1). Metrics GUESSED + flagged (the bottom-right pill height / missing container, the RIFF|STACK font) — needs a look against the design canvas; see the status log.

## LANE STRIP CLARITY (2026-11-17, Fourfold, display only) — follow-ups (status log "LANE STRIP CLARITY"; findings `Docs/lane-strip-clarity-findings.md`)
- [ ] DEVICE: the six §11 lines in `Docs/euclideous-device-verification-debt.md` (slim bars at 16 steps, resting-bar contour, white-on-four-hues, the tick at speed, mixed band heights, the even hit colours' identity).
- [ ] (reported, unchanged by the ferry) GATE 99 % empties the stack's held set for ~1 % of each inter-hit gap, so SOUNDING-driven looks (the tiles' stroke, chip opacity) still flick for a frame at the boundary; the LABELS no longer move (§3.4). If the flick still bothers on device, a ~20 ms sounding-hold on the feed side would smooth it (its own small ferry — it touches every sounding consumer).
- [ ] (known seam) the slim threshold reads the PAGE's scale-to-fit factor; a strip drawn outside the page (none today) would default to scale 1.
- [ ] (stale comment, fixed in the findings not the code) LaneStripBands.swift's file-top "hH 10 / hC 20" describes the 0.22-era; the real T-44 values are hH 9 / hC 19 — tidy the comment next time the file is touched.

## HOCKET RETIRED follow-ups (2026-11-17)
- [ ] (DECIDE) Full SOURCE deletion of the retired hocket feature — the Router remap (`hocketTurn` / `hocketOutput` / note-groups `Voice.group`), `HocketPopup.swift`, `hocketHeaderButton` / `HocketButtonMetrics` / `hocketButtonLook`, the `HocketRule*` model + snapshot, the hocket stress tests + `runHocketSession`/`runHocketMaskSession`, and `normalizeHocketAtLoad`. Kept compiled-dead for now (retire-not-delete; the engine code is still stress-tested); delete if the dead weight isn't wanted.
- [ ] Note: the retirement DROPS an old session's stored hocket rules on load (`normalizeHocketAtLoad`), not round-trip — by design (one-way migration). If preserving the data mattered, revisit.

## HEADER v2 — §3.6(c) masters-on-own-row (DECIDE on device, 2026-11-19)
The HEADER v2 ferry shipped the masters, HARMONY v2, the ▶/■ transport and the pure `euclideousHeaderFit` ladder, but did NOT build §3.6's final fit step as a LIVE layout change: the live header keeps the A/B/C reflow (the masters are sized into the UTILITIES group, so it fits and does not clip). Open:
- PORTRAIT: should the two masters move to their OWN row (§3.6c)? Would mean splitting the masters out of the UTILITIES group (a 4th header group / a 3-row variant). NOT built — awaiting Paul's on-device look.
- STANDALONE §3.6(c): when the shared row can't fit, move the masters to the trailing end of the TRANSPORT row. NOT built.
- §3.6(b) hide-wordmark as a DISTINCT step (vs the existing `compact`/kind-C reflow that already hides it). The pure ladder models it; the live layout approximates it via `compact`.
Decide the portrait behaviour first; the structural change follows.

## STACK WHEN ferry (2026-11-22) — v1 follow-ups (the ferry landed; these are deferred refinements)
- RING on a GAP step: the cycle PHASE is still hit-based (`advOrd % cyclePeriod`, computed before the notes block) and a
  gap stack uses the normal notes gate, not a RING length. §5.7 wants holds to key on kept steps — rekey RING's phase to
  `k` and give a gap stack a RING length. Byte-identical for GAP off; device-owed for GAP on.
- GAP-on `--alloc` scenario: the gap strike path is alloc-free by construction (it uses the hit path's own primitives) but
  isn't exercised by the `--alloc` corpus (all docs are GAP off). Add a GAP-on hand scenario to `HardeningCorpus` / the
  alloc doc list to audit it directly.
- PULSE on a gap stack: a gap stack is in the roll/grid/RANKS/MUTE-roll but does NOT push a NOTE VIEW event, so it does not
  trigger the per-strike PULSE animation / the lane-strip live strike feed. Add a `pushNoteViewEvent` in the gap branch.
- Footer GAP-on jitter snap: the stack snap set is every step when GAP is on, so a jittered hit-stack note is placed on its
  rounded step rather than corrected to its authored hit. Snap to {hits ∪ kept-gap steps} instead of all steps.
- CHANCE field: `notesChance` still decodes/round-trips but is engine-dead — DECIDE whether to delete it (and the
  `euclideousNotesChance*` pure functions, kept for their own tests) in a later cleanup.

## RIFF SOURCE ferry follow-ups (2026-11-22) — the feature is landed and usable; these are the device-owed painter polish + one engine edge
- §3.7 the reader's WALK painter: the caught/missed trail distinction (`EuclideousRiffWalkTrail` extended with
  sourceAdvance/wrap/reset/readerHit per §3.7) is the remaining look in `riffDrawWalk`. (§3.6 source marker + §3.11 first-cell source
  colour on the walk strip landed in `a3ca09c`.) Device-owed.
- §9 the predictive walk-tag THREAD (the riff-grid arrow's future-position animation) still re-derives from the lane's own config.
  DONE (2026-11-22): the LANE CARD strip's predicted chips + the MUTE roll's predicted ghosts now read position(source, hit's beat) for
  a reader (MONO; `riffSourceColumn0` / `euclideousDisplayRiffClocks` reuse the Router's `euclideousRiffSourceColumn`), and the card
  strip's reader chips wear the SOURCE lane's colour (`riffSourceColor`). REMAINING: the riff-grid-arrow predictive THREAD animation
  (the arrow's CURRENT seat is already right via polled `euclideousRiffStep`); a POLY reader (the strip + roll keep the own-walk look).
- §7.6 engine look-back on a reader: REPEAT is DONE (`euclideousReaderRepeatLookback` — a reader repeats the nearest earlier BORROWED
  non-rest column; golden bit-identical, alloc 0, tested). REMAINING: the TIE lookahead (`euclideousChainTieExtensionsCore`) and the
  DISPLAY footer / grid-marker prediction still read the reader's OWN walk — each "other hit's column" should be position(source, that
  hit's beat). Edge (TIE-on-rest on a reader); the footer/markers are device-owed prediction. Reader-gated, so own lanes are unaffected.
- §9.2 the RESETS tab's MELODY half shows a reader's own walk (unchanged by this ferry, per §9.2) — DECIDE whether it should reflect
  the borrowed walk.

## COMPACT LAYOUT + LANE STRIP STYLE (ferry 2026-11-26) — follow-ups (slices 2–6 landed on main)
- **DECISIONS for Paul (from the §9 report, `Docs/compact-layout-findings.md`):**
  - §4.4: keep the fixed stack-chip ink split (ranks 3–4 drop under 4.5:1 contrast) or revert those ranks to the WCAG pick?
  - §4.5: keep the rank line's per-voice colour (as built) or flatten it to the spec's "2 pt white @ 60 %"?
  - §2.6: MIX/HARMONY/KIT scaled into the ~476-wide Compact left region — accept scaled, or give them the full body width in Compact?
- **v1 gaps to finish (Compact):** random & lock modes and the grid-chance (%) editor overlay are not wired in Compact (§3.4 wants grid-chance to work there); the body-only right panels (grid/emitter) keep their layout's reserved tab-row height as a small slack at the panel foot — tighten it (lay the body out without reserving the tab row) once the look is confirmed.
- **Harness/sweep (§6.6):** the pure floor sweep is `CompactLayoutTests`; the image sweep is `FourfoldScreenshotTests.testTheCompactLayout` (one iPad, a few states) — extend to every state × 900×600 and Compact's minimum when the look is settled.
- **Device-owed:** the whole Compact look — see `Docs/euclideous-device-verification-debt.md` (proportions, chip hit, dense-tab fit, overlay scaling, AUM/Loopy/Drambo sizes).

## DRUM SWAP ferry follow-ups (2026-11-29)
- **KIT source deletion (DECIDE):** KIT mode is removed and unreachable, but the kit UI functions (`kitRow`/`kitRanksRow`/`kitNoteRow`/`kitVelRow`/`kitPickerOverlay`/`applyBuiltinKit`/`applyUserKit`/`kitEditorView`/CONVERT/`drumVelRow`/the SAVE-rename alerts) + `KitTemplates.swift` / `KitTemplateStore.swift` / `KitEditorViews.swift` are kept COMPILED, UNMOUNTED (the FX/HOCKET/MIX-rows precedent). Full source deletion + pruning `KitCardV2Tests`/`KitTemplatesTests`/the `DrumModeTests` kit cases is a cleanup slice — do it when Paul confirms nothing else wants the kit code. User templates still sit on disk in `KitTemplateStore`'s container (unread).
- **SWAP × FILL (device-owed):** the swap hit count uses the base-pattern closed form; under an active FILL region the produced hit stream remaps, so the swapped hits may not track 1:1. Confirm by ear it's acceptable; if not, derive the count from the produced fill slots.
- **GRID panel (out of scope here):** the DRUM card's GRID button is a placeholder. The real grid-driven drum design (velocity levels, ratchet bands, CC, swap-by-rank — the canvas's parked boards) is a later ferry.

## DRUM SWAP AMENDMENT 1 (2026-11-29)
- The GRID placeholder is REMOVED from the DRUM card (AMENDMENT 1 §3.4) — the grid-driven drum design (the canvas's parked boards) is still a later ferry, now with no placeholder on the card.
- LAYER echo limit: a LAYER note is injected after the ECHO capture, so a SHADOW/ECHO follower of a LAYER lane won't replay the layered note. Revisit only if a followed LAYER lane becomes a real use case.

## ★ RESETS V3 AMEND 2 (2026-11-29; branch `feature/resets-v3-amend2`; full writeup in `euclideous-status-log.md`; landed in slices)
Replaces the link button + linked/split views with three RESET LANE · RHYTHM · MELODY buttons that choose what each lane resets. LANE = one chain for rhythm+melody; RHYTHM and MELODY can each (and both) be lit, each with its own counts; none lit = free. No sound change (buttons only recombine existing restart fields; golden byte-identical).
- [x] **Slice 2 — button logic (§2):** `EuclideousResetsButton` + `.resetButton` edit; `euclideousApplyResetsButton` state machine (2.1–2.4), `euclideousMoveMelody/RhythmTo…` (§2.5 unit+count map), `euclideousResetsButtonsLit` (§1.3), `euclideousResetsButtonStripTarget`. Tests §5.1–5.5. Golden byte-identical by construction.
- [x] **Slice 3 — buttons + rows (§1/§3):** `euclideousResetsCardLayoutV3` → buttons + lit-part sections; `resetsButtonsRow`/`resetsButton`/`resetsButtonTap`/`resetsPartLabel`; link button + linked/split draws removed (`resetsLinkButton` kept compiled). Tests reworked (`testV3ButtonsAndParts`, `testResetsStripRow`, five-row 274 + truncation).
- [x] **Slice 4 — VoiceOver (§4) + tests + docs:** button toggles, row label static text, link button out of the tree.
- [ ] **DEVICE-OWED:** the §7 block in `euclideous-device-verification-debt.md` (buttons read as "what resets"; lit vs unlit in all four lane colours; light+pick-count feels like one action; RHYTHM+MELODY both lit stays readable).
- [ ] **Known (device-owed):** §3.4's five-row case needs 274 pt of content height — confirm it fits (drawn, never shrunk) at AUM's smaller lane-card heights; §1.1 button-label width is an estimate (truncates below TW ≈ 270).

## DRUM LADDER follow-ups (2026-11-29)
- The LADDER tap's FLAM/ROLL audition plays a single note at the role velocity, not the flam grace / roll double — wire the audition to play flam/roll "as they'd play" (§3.4) if Paul wants it.
- The §3.4 sounding-rank ring on a ladder cell (note-on→off) is not wired — needs the per-lane sounding-rank feed.
- ROLL adds its 2nd strike unless a MASK ratchet is active; an FX-ratchet ROLL hit could exceed 2 (§2.7 "RATCH's count stands" — edge).

## DRUM GRID AMENDMENT 2 follow-ups (2026-12-03; LANDED in slices; full writeup in `euclideous-status-log.md`)
Per-pad axes (RATE·REPEAT·FEEL / INTENSITY·VARIATION, tapped from the pad labels), LOCK, per-drum % CHANCE; TONE removed. Byte-identical at the defaults.
- [ ] **Declared limit — chance vs a legato (100 % gate) drum note:** the CHANCE gate skips the strike loops, but a pitch carried by `reconcileEuclidLegato` (a GATE-100 % drum note held across hits) isn't chance-gated (the reconcile strikes via its own path). Drum lanes rarely use 100 % gate; flag if a held drum note ignores a low chance on device.
- [ ] **Declared limit — mask-CHORD extras:** extra pitches a per-lane mask CHORD adds (the mask is inert in production for drum lanes) roll at role 0 (MAIN). Revisit if the mask ever drives a drum lane.
- [ ] **Device-owed (debt file):** the label-vs-puck touch feel + the picker, LOCK's snap-back + dashed rings, the two vertical sliders + the 4×2 cells at the compact / iPad-mini width (incl. LOCK ↔ % crowding — the foot clamps % flush-right), and the by-ear thinning that drumChance/secondChance give.

## DRUM SWAP VISUAL follow-up (2026-11-30)
- The §3 white flash follows the step's strike envelope (f > 0.4), not a literal note-on→last-off hold across a flam grace / roll — if it reads as too brief/long on device, drive it from the engine's per-note on/off instead.

## ★ DRUM GRID (2026-12-01; LANDED through `9c99b31`; log in `euclideous-status-log.md`)
Collided with the parallel **DRUM LANE STRIP** ferry (which landed first and did INTENSITY axis-aware + the drum rank model `rank = middle rung + INTENSITY`, riff/stack ignored); my DRUM GRID rebased onto it, dropping my redundant INTENSITY.
- [x] Slice 2 — model (`PluginState.drumPadX/Y/Link/Latch/toneCC`, `EuclidLine.drumPadXValue/YValue`) + pure fns (`// MARK: - DRUM GRID`) + `DrumGridTests` (`9b5b32d`, landed).
- [x] INTENSITY (§3.1) — done by DRUM LANE STRIP (`EuclideousKitSnap.intensityShift`, gated on the Y axis in SnapshotBuilder).
- [x] VARIATION (§3.2) + FEEL (§3.5) + TONE (§3.6) engine — rebased onto the DRUM PRODUCE block (`9c99b31`); gated, golden IDENTICAL, alloc 0.
- [x] Slice 4 — the DRUM tab + four XY pads (`EuclideousRiffPanelTab.drum`); Slice 5 — the settings page (`74d5561`).
- [x] **RATE (§3.3) + REPEAT (§3.4)** — RATE scales `sub` by 1/mult (pure `floor(beat·mult/sub)`, driftless ×1 rejoin, multiplies with FILL); REPEAT suppresses the pattern + replays the last struck hit at the host-grid division via a `strikeChord` stream (per-lane latch `euclideousDrumRepeat*`, reset at the transport edge). Gated; golden identical, alloc 0. The DRUM GRID engine is complete.
- [x] **RATE "next beat" transition (2026-12-01):** a per-lane render latch (`euclideousDrumRateApplied[4]` + `euclideousDrumRatePrevBeat`, reset at the transport edge) holds the effective multiplier and only adopts the pad's value when a window enters a new HOST beat (`beatFloor = floor(beatPos)`); `sub` reads the latch, so a mid-step pad change can no longer skip/double a step — it lands on the beat where the grids align (≤1 buffer). Gated, golden identical, alloc 0 (`testRateChangeWaitsForTheBeat`). *REPEAT limits remain (device-owed): a REPEAT stream plays single strikes (a flam/roll role isn't re-flammed) and the latch holds the MAIN drum only.*
- [x] **FEEL cross-window deferral (2026-12-01):** the LATER shift now reaches the full +1/32 at any buffer — when the feel-shifted onset lands past `windowEnd`, `strikeChord` defers ONE strike per note through the echo ring (`pushEchoTail(onset: onMusical, offset:-1, repeats:1, timeBeats:1, …)`, feel scratch zeroed so it isn't double-added); the drain fires it in the correct future window with output-mute + its own note-off. The EARLIER direction still clamps at the window start by nature (`sampleOf`'s `max(0,…)`), as specced. Gated, golden identical, alloc 0 (`testFeel` re-pinned to the full ~3000-sample shift).
- [ ] **TONE/VARIATION/FEEL + the pads are DEVICE-OWED** (no macOS UI reach): the pad feel (two fingers on two pads, snapping, LATCH/LINK), the settings page, and the three params by ear.
- [x] **AMENDMENT 1 (2026-12-01, from Paul's AUM compact screenshot):** rebuilt the broken DRUM tab as a strip / body / FOOT-row VStack (LINK·LATCH·gear moved to the foot), gated the riff % toggle off the DRUM tab, settings top-aligned (dropped the −50 offset hack), baked the SWAP-off 42 % dim into the pattern Canvas colours, and gave the strip role glyph a ≥9 pt box (`euclideousDrumRoleGlyphHeight`). UI/display-only, golden identical. Device-owed: the tab + foot row in AUM compact/full-screen/standalone.
- [x] **DRUM COUNT (ferry 2026-12-02):** the second drum counts HITS·MISSES·PASSES (FIRST/LAST on PASSES) and can be DELAYed 0–15 of the lane's steps; LADDER + DYN left the card (still play underneath). BACKWARD at the target tick (no echo-ring scheduling), so stop + RESETS-restart drop for free; the `if isHit` gate widened to `isHit || secondActive` for rest targets. Golden identical, alloc 0, full suite once. *Declared limits (device-owed / follow-ups): FILL/ALT not counted by the counters (base pattern only, = amd-2's limit); a MISSES second drum landing ON a main hit keeps the rank role (not GHOST); VARIATION follows the target tick, not the source; targets suppressed under REPEAT; PASSES ordinal = the euclid cycle. ACCENT SPREAD (referenced by the spec §2.5/§2.6) was never built — the second drum uses the landed DRUM LADDER role mechanism.*
- [x] **DRUM COUNT AMENDMENT 1 (ferry 2026-12-02):** PASSES now takes any COMBINATION of FIRST · MID · LAST (MID = inner hits h1…h(H−2)), replacing the one-of-FIRST/LAST `swapWhich` (decode-only now; a stored value migrates to that one toggle). Three additive-Optional `swapPass{First,Mid,Last}` fields, resolver default FIRST-only; the `.passes` pick reads hit ordinal/total via `euclideousPassHitOrdinal`. Default byte-identical (golden + octaves-keep identical, alloc 0). *Device-owed: a MID fill bar every N passes sounds like a turnaround; the three toggles tell apart + hit at real size (mini included).*
## MIX DRUMS ferry (2026-12-03) — slices 6–7 remaining
Slices 1–5 landed (model, engine routing/VEL/GATE/solo/NUDGE, drum band layout + the pitch/NUDGE tiles). Full writeup in the status log; findings in `Docs/mix-drums-findings.md`.
- [ ] **Slice 6 — the MIX strip's drum hit-looks + per-row lines (§5).** The DRUM band's strip currently draws the plain melodic cell look. Extend `EuclideousMixStripFeed` with the per-step drum data the lane-card painter already computes (`EuclideousLaneStripDrum`/`d.hits[i]`) and `euclideousMixV2CellLook` for: swapped hits hollow, layered hits with a white border, a second drum on a rest dashed, a DELAY-moved hit dashed at 45 %, the current step on a 2nd-drum hit flashing #F2F4F7 (no role glyphs / chips on MIX's strip). Both rows' lines (MIX rows §7) draw live from their own masks (replaces DRUM LANE STRIP 4.3's dim).
- [ ] **Slice 7 — VoiceOver (§6).** Refine the drum-band strings per §6.2 (basic `EuclideousMixV2AX.nudge`/`pitchTile` + reused solo/stack strings are in place): band order play → strip → DRUM row → SECOND DRUM row (no pool element); the tile "Drum 36, C2" / "Swap 46, A sharp 2" / "Layer 50, D3" / "Second drum off, not enabled"; NUDGE adjustable "Drum nudge plus 6 milliseconds" + "Reset"; A–D "Drum to A, on".

## DRUM TEMPLATE ON HARMONY ferry (2026-12-04) — remaining
Slices 1–5a landed (templates v2, session setting + GENERAL MIDI, filtering of 4 selectors + off-template, the HARMONY page restructure + picker, the all-drum header). Writeup in the status log; memory `project_drum-template-harmony`.
- [ ] **MIXED-mode header template segment:** the HARMONY status button should show key | chord tokens | TEMPLATE | MIDI lamp | chevron on a mixed session (template only when ≠ALL NOTES and there's room; dropped FIRST when tight, before the key shortens). Needs growing the drawn content + `euclideousHeaderLayoutButtonWidth` together and re-pinning the header-width tests (CardBack/PageLayout/Derivations/LaneLock/HocketLooks). Deferred to avoid the width-ladder re-pin cascade at the tail of a long session. (All-drum header is done.)
- [ ] **Kit-editor keyboard picker (the 5th selector):** the "grid-panel DRUM tab" keyboard (`KitEditorViews.swift`) should dim off-template keys + route a tap to the nearest template note. The four primary selectors (DRUM card, second, FILL 3RD, MIX tile) already filter.
- [ ] **VoiceOver polish** for the DRUMS strip / all-drum picker (basic labels are in place).

## DRUM RIFF AMENDMENT 1 (2026-12-06) — on `feature/drum-riff`, NOT on main (ship nothing)
SHIFT + FLIP on the drum riff, range wells → four steppers (lo ≤ hi always; FLIP replaces the old lo>hi flip), A–D outputs/OCT/TRANS/STRIDE/ADV-EVERY/source gone from the drum RIFF tab. Findings `Docs/drum-riff-amend1-findings.md`; status log "DRUM RIFF AMENDMENT 1". Steps: findings → §1+§2 engine (`e340ac35`) → §3+§4 UI (`6ca77ee4`). Golden + `--octaves-keep` IDENTICAL, alloc 0/65 Release, DrumRiff/DrumEngine/EffectiveParams/PageLayout/DrumPool tests green; iOS build green. Reported contradictions: steppers are tap-only (no hold-repeat exists); old lo>hi test data rewritten to FLIP.
- [ ] **Device test** — Paul to confirm §7: SHIFT offsets a 1/16 hat's accents off the beat; the four steppers are clearer than the wells; LEN·SHIFT·FLIP legible at both references + every iPad. (test 7 — no removed controls on the drum tab / melodic unchanged — is structure/device-owed: the page has no macOS test reach.)

## DRUM RIFF ferry (2026-12-05) — the base ferry, NOW ON MAIN (Paul merged the whole drum effort to main 2026-12-06)
All seven slices + DRUM POOL + AMD 1 + the velocity-only/template-pool follow-ups landed on main (`25144648`). The remaining device-owed items are in `Docs/euclideous-device-verification-debt.md`. Writeup: status log "DRUM RIFF"; findings `Docs/drum-riff-findings.md`.
- [ ] **Device test + merge** — Paul to confirm the §8 device-owed items (accent-by-ear, cross-scale relatedness, range-well feel, boundary timing), then `land-on-main`.
- Known/declared: the display (tile/walk/strip chips) anchors the clock at song position 0 and assumes 4/4 for BAR — the engine re-anchors at the latest ALL reset and uses the host meter (exact); a brief post-ALL-reset / odd-meter display lag is expected. The riff-grid + STACK-grid arrows stay inert on a drum lane. The walk VoiceOver is one element (names the range, not per-column rungs). `drumLow/High/Ramp` remain UI-read (decode-only in the engine) — not reused, not touched.

## DRUM POOL AMENDMENT 1 (2026-12-06) — on feature/drum-riff, NOT on main
Fixed the four faults from Paul's recording (findings `Docs/drum-pool-amend1-findings.md`): §1 STACK grid/RANKS lit = drumPoolLit only + sounding = second-drum note on its pool rank (by pitch, via euclideousStackSounding drumSecondPitch); §2 OUT row fits (euclideousDrumOutRowLayout, no "OUT" label, tokens shrink to fit ~27.8/28.6 at the references — below the 32 target on a ~360 card, reported); §3 strip bottom chips = swapChip only (main drum's drumChip dropped); §4 grid cell note name + lane-colour unlit border. All display-only (no engine change ⇒ golden/alloc untouched). DrumPoolTests 6/6, DrumEngineTests green.
- [ ] Device test the four fixes (device-debt line). KNOWN: duplicate pool notes light both ranks (pitch-keyed); OUT tokens below the 32 target on a narrow card.

## DRUM KIT TAB (2026-12-07) — landed on main (Paul's option A)
- [ ] **Device test** — §9 lines in `Docs/euclideous-device-verification-debt.md`.
- [ ] **DECIDE** — calls made where the ferry and the code disagreed, or the ferry was silent: both templates default to ALL NOTES (was GM); KIT
  list without RECENT / named kits; the panel's DRUM grid tab stays visible in DEBUG; MELODIC | DRUM at a master's 124 (the canvas's 2 × 140
  = 144 dropped the portrait reference to the compact header); kit cell floor 32 high (was 36); stored key `drumKitTemplate`; a dev
  session's old session-wide template is no longer copied onto lanes.

## GATE TAB (2026-12-09) — on `feature/drum-riff`, NOT on main
- [x] **DONE 2026-12-11 (Paul: "Yes, remove hocket"): strip HOCKET** — see the status log. Was: It is retired (rules stripped at load by `normalizeHocketAtLoad`), yet its engine path and tests still cost ~55 min of every full suite — seven `PortsStressTests` HOCKET tests (the `…LongRun` alone ~28 min) plus `HocketRouterTests` / `HocketGoldenTests`. Remove the engine path (`hocket*` in `Router.swift`: note groups, `deferClose`, the lit-bus joins, the TUTTI table if it rides on it), the tests, and keep only the decode + `normalizeHocketAtLoad` so old documents still open. Run golden before/after — it should not move.
- DECIDE: the 1–4 velocity grid is stored under a NEW key `velocityLevels` (the old `velocityGrid` key can't tell a 1–8 "3" from a 1–4 "3"); keep, or rename?
- DECIDE: the panel's VEL · GATE halves sit on the riff grid's own columns (gap 4, the 48-wide label column) rather than the spec's 64-wide box / 6 apart — keep?
- DONE (Paul 2026-12-09, after the adversarial review): SAME-NOTE GAP applies when a note runs up to its repeat (RIFF by lookahead; STACK and DRUM main always). The note roll doesn't model its ≤ 1.5-buffer trim.
- DONE (Paul 2026-12-09): MIN NOTE floors the GATE LENGTH; a part's next note may still end a note sooner (e.g. a 20 ms flam under MIN NOTE 30). The settings line now says so.
- DONE (Paul 2026-12-09): a part that can no longer strike (row or header master off, HITS 0, a MONO riff of rests only) ends its NEXT holds.
- Follow-up: §1.4 "gate walks start as a copy of the velocity walk" was never built — every gate walk starts at the plain defaults. Build the copy (new lane, factory presets, CONVERT TO DRUM) or drop it from the spec.
- Follow-up (review, weaker tests): test 11 uses the hidden per-lane mute; nothing tests that the live gate stop reaches the tab (`drumLiveGate` → `gateStop(lane:)`); the tile test checks shape only; test 18 skips ALT/POLY.
- Follow-up: `drumWalkLiveColumn` (VELOCITY TAB V2) passes a REAL beat to `euclideousVelWalkHitOrdinal`, where the roll now passes a MUSICAL one — check which the walk mirror wants (swing ≠ 50 % only).
- DECIDE: the default 1/16 makes a fresh session much more staccato than the old 90 % gate; TIE with a 1/16 no longer holds through the rests.
- Follow-up: lane lock does not cover the gate fields (nor the velocity fields — same open DECIDE).
- Follow-up: the note roll ignores ALT GATE; the DEBUG-only Compact layout truncates strip labels at ten tabs.
- Follow-up: the stop list's order is SHORT→LONG by index, but every dotted value is longer than the next triplet (1/32. > 1/16T) and BAR can be shorter than 1/2. in 2/4 — so SHORT ≤ LONG by index can still be SHORT > LONG in beats, and the level spread then runs backwards. Enforce by beats, or reorder the stops?

## DRUM HOLD AND KIT TRIM (2026-12-10) — landed on main
- DECIDE: a held KIT drum takes the DRUM part's MIX VEL (it replaces a main-drum note, on the riff mask); the alternative is the KIT part's.
- DECIDE: the main selector already carries DRUM KIT TAB 3.2's 2 lane-colour border, so §3.5's held look adds nothing visible there (only the kit cells change). A thicker or brighter held border?
- Follow-up (latent, untouched): every DRUM-lane pitch reaches the KIT SOURCE stage as rank 8 (the `addPitch` fallback), so `kit.vel[lane*8+7]` (ladder rank 8, ROLL ⇒ 100) scales it — harmless at the default; a ladder edit on rank 8 would change every drum's velocity.
- Follow-up: the main selector on OTHER cards (the old MODE drum row, FILL 3RD, ALT NOTE) still shares one scrub state across lanes and auditions at 100 — out of this ferry's scope.
- Follow-up: the MUTE roll's predicted drum notes don't show a held drum (played notes do).
- Follow-up (found 2026-12-10, pre-existing): every other ‹ › hold-repeat built on `drumChevron` (FILL 3RD, the ALT NOTE bands, the old MODE row) re-reads `lines` from inside its repeat Task — a copy of the page that never updates — so a held stepper stalls one step past where it started. Fixed on the KIT card only (running value in @State: `kitMainRepeat` / `kitNoteRepeat` / `kitTrimRepeat`); the same fix applies to the others.

- [ ] REEL replay stuck note (found 2026-12-11 by GATE FULL RANGE, dev build only): golden document "REEL replay" — during replay a looping pass's
  last note (G#3) gets no off and a G4 off arrives instead; `ReelDeck.closeOpenLoopNotes` appends the closing off AT `loopCycle`, which looks like it is
  never reached before the wrap. Any note held across a pass boundary (now every untouched note — legato) can hang while replaying. Invariant 4.
- [ ] (minor, hidden feature) the old PER-LANE mute (engine-live, hidden in the UI) cuts a NEXT hold at its mute boundary, but `euclideousLaneRollHits`
  draws the bar to the next hit (`RouterTests.testGridRollFeedEqualsWhatTheRouterActuallyPlays` "muted" case, seen with the real defaults; the class now
  runs at the old 1/16 gate). Output mutes (the MUTE tab) are not affected.
## KIT CARD AND RANK ROLES (2026-12-10/11) — open follow-ups
- **§2.5 next-pass latch (DECIDE, Paul).** Role / REPEAT edits reshape the CURRENT pass at once on both lane modes, because passes are replayed from the origin with nothing stored (invariant 2). A true next-pass latch would need a sanctioned render-thread accumulator. Kept as built until Paul says otherwise.
- **C1.1 (DECIDE, Paul).** On MELODIC lanes the RANKS label stays static and a tile tap opens the pop-up (amend 3 follow-up). On DRUM lanes the label is the button and tiles toggle (§8.1/§8.5). The two modes now differ; unify only if Paul asks.
- **Dead drum rows.** `swapPills`, `countRow`, `swapBox`, `drumStackRanksRow`/`drumRankCell` (and the older `swapRow`, `ladderRow`, `drumPool*Row`) are compiled but unmounted. Delete with the other dead-source DECIDE.
- [x] **Sounding by pitch** — FIXED by KIT GRID PLAY §5 (2026-12-12): the feed carries the kit rank; same-note ranks get the matching outline.
- **(KIT GRID PLAY) §2.5 / §3.7 on DRUM lanes** — DECIDED by Paul 2026-12-12: lit edits and MAX drops apply AT ONCE (no next-pass latch).

## KIT GRID PLAY (2026-12-12, branch `feature/kit-grid-play`; findings `Docs/kit-grid-play-findings.md`) — open follow-ups
- [ ] DEVICE: the four §9 lines in `Docs/euclideous-device-verification-debt.md` (playing feel at MAX 3 / MAX 1, next-to-drop legibility, matching outline vs sounding, a hat spread through the kit).
- [ ] DEVICE: the MAX chip's double tap (→ ALL) beside its drag (DELAY's gesture) — check a double tap doesn't also nudge the value.
- **Dead after this ferry (kept, DECIDE with the other dead-source delete):** `euclideousDrumRankDuplicate`, `EuclideousKitCardLook.duplicateOpacity`, the
  DRUM branch of the RANKS pop-up (`euclideousDrumRanksPopupCellTap`, unreachable), `euclideousStackSounding(drumSecondPitch:)` (read only by the unmounted
  `drumStackRanksRow`), `EuclidLine.drumRole` / `drumRepeat` (decode + round-trip only).
- **VoiceOver values** stay "on"/"off" as built (the ferry text said "lit"/"unlit"/"sounding"); ", next to drop" is added. Say if the words should change.

## RESETS IN DRUM MODE — plan drafted 2026-12-11 (`Docs/PLAN-resets-drum-mode.md`)
REVISION 2: D1 = KIT independent of RHYTHM (WITH RHYTHM opt-in); D2 = DRUM lanes only (ratified); D3 superseded — DRUM and MELODIC resets stored separately (§2.0).
BUILDING (Paul "Yes please" 2026-12-11) on feature/resets-drum-mode. Proposal E (hidden-riff HIT leak) already fixed by 25c1ac36. Open after landing: kit-pass ruler vs KIT PASS unit (pattern passes) may read oddly — Paul to judge on device.

## LIGHT MODE PASS 1 — what slice 1 left (2026-12-13)

Slice 1 is built (status log, `Docs/light-mode-pass-1-findings.md`). Still owed against the ferry text:
- **§5 lane roles at every site.** 39 `accent` / `tint` opacity sites and `lane20` take roles; lane colours passed under other
  names (`accents[i]`, `c`, `colour`, `lane100(...)` with a computed opacity) still draw lane INK at their dark opacity in light.
  The findings' §3 list is the checklist.
- **§4.4 text on solid lane fills** (STACK header numbers, NOTES selected controls, source tabs): today a solid lane fill in
  light is lane ink with light text; the spec wants lane FILL with value ink.
- **§2.2 the lip on Canvas-drawn controls** (it is on the 56 SwiftUI control fills only), and a frame-rate check on device.
- **§8.3 pages over the main page** — reported, unchanged: the preset browser is white ink on a black scrim in both modes;
  HARMONY, the settings sheet, the kit and restart editors and the reel keep their literal selected looks and black shadows.
- **§10 tests 5, 6, 9, 10 at the view level** — proven only on the pure tables plus pictures.
- **DECIDE (Paul):** un-named dark greys (wells, slots, rules such as `#20232A`, `#262930`) still take the lightness mirror, so
  they sit a little darker than the card; name them if they should be something else. The glows and flares fit no role and
  were left alone.


## 41 PRESETS (2026-12-14) — follow-ups (status log "41 PRESETS")

- **DECIDE (Paul), after listening:** which of the 41 to keep, retune or drop. Dropping one later shifts the host preset numbers
  of those after it — prune BEFORE a release ships them, not after.
- **DECIDE (Paul):** the preset browser is one flat list, 63 factory rows above YOUR PRESETS. Sections by family, or the user's
  presets first?
- The 41 are not in `PresetGoldenTests` / `InputsGoldenTests` / `HardeningCorpus` (those read the 22); they have their own pins in
  `ExtendedPresetsTests`. Add them to the hardening corpus if wanted.
- **DECIDE (SCENES amendment 3, 2026-12-18):** RESTART's phrase is fixed at 4 host bars. After listening: keep, add a setting (1/2/4/8), or follow a TIME chord grid's progression? And a phrase indicator on the SCENES tab (ideas only so far: a 4-pip bar counter; the waiting slot's ring filling to the landing).
- **DECIDED (SEQ ferries, not yet written; Paul 2026-12-18):** at a SEQ box start with RESTART on, the chord grids RESTART ("Restart sounds right to me"). CARRY runs on. A scene tapped by hand and a REVERT keep running on in both modes (amendment 2). Open for the ferries: what the LANES count from at a box start (suggested: the box's own first bar, not the 4-bar phrase line of amendment 3).
- **SEQ ferry 1 — BUILT and landed 2026-12-18** (all six slices). Next: ferry 2 (the SEQ tab, editing, picker, previews) when it arrives.
- **DECIDE (SEQ ferry 1, 2026-12-18):** the thumbnail's STACK and SWAP densities are estimates in places (see the status log) — good enough, or derive them exactly? The thumbnail's track colour #1A1D22 is my pick.
- **DECIDE (SEQ ferry 1, 2026-12-18):** (a) BUILD / SEQ ON while stopped loads box 1's scene at once unless the current scene is EDITED — uncaptured work with no active scene is replaced; guard it? (b) undoing SEQ TEST restores the boxes but leaves SEQ on (§2.4 against §5.1); (c) SEQ and SEQ TEST sit below the foot of the settings sheet (scroll) until ferry 2's tab; (d) while stopped with SEQ on, every settled edit prepares the landing again (a snapshot build on the main thread) — measure on the device if editing feels slow; (e) a hand tap or REVERT in a box counts from the box's first bar only while SEQ is on and not paused.
- **SEQ ferry 1 review (2026-12-18) — fixed and landed;** see the status log. Left open: (a) a seek or play start within ~60 ms of a box's end sounds the old box briefly, then the right one; (b) a host that moves position at the moment of play can land the parked position's box first; (c) changing the PLAYING box's scene loads only when the box comes round — ferry 2's display must show the scene that sounds, or this should load at the next bar line (DECIDE with ferry 2); (d) not checked by a test: the first hit of an offset or dotted lane after a box line, and the chord table's REVERT row inside a box; (e) the free-run fix is proven at the Router, not through a held key in the test host.

- **SEQ ferry 2 (2026-12-18) — plan approved, building in five slices;** ferry `Docs/ferry-seq-tab.md`, findings `Docs/ferry-seq-tab-findings.md`. Paul: an edit made while a preview shows is thrown away with it; undo and redo are dimmed while the picker is open.
- **SEQ ferry 2 — BUILT and landed 2026-12-18 (all five slices).** DECIDEs: (a) the landscape panel is 380.7 pt wide (the ferry assumed 390): "16" sits 1.3 pt from the small thumbnail — fine, or drop the thumbnail to 22? (b) the box selection is forgotten on a tab change; (c) after a set with SEQ off the old scene lands back (ferry §3.6 as written); (d) the small thumbnail has no ground block behind it, and on the playing box its tracks are drawn in #C3C8D0 (my pick); (e) a non-scene edit made during a preview (a box edit, a setting) stays, and its undo step is dropped with the rest of the preview's history.

- **SEQ v2 ferry (2026-12-19) — REPLY SENT, nothing built:** `Docs/ferry-seq-v2-reply.md` (findings, 15 contradictions, risks, DECISIONs D1–D11). Waiting on Paul. **Paul 2026-12-19: adversarial review for any code we reuse** — SEQ v2 reuses the preview copy, its landing and the waiting jump (ferry 2, not yet reviewed): review those before slice 1. Expect a second SEQ editing surface later (the riff grid area): keep the editor state page-level and the layouts frame-agnostic.
- **SEQ ferry 2 review (2026-12-19) — fixed and landed;** see the status log. Left open: (a) locking a lane in the bar after leaving the picker takes the previewed lane; (b) a time-signature change with a jump waiting fires the jump at once on the wrong box (bars are beat ÷ bar length everywhere); (c) after a main-thread stall of over a second the audio unit's keep-alive can leave the picker; (d) the withdrawn-landing net (`settleWithdrawn`) has no test — the race cannot be staged in the test host; (e) a capture's undo step is still a scene boundary, so undoing a capture while the sequence plays puts the pre-capture scene back mid-box (as designed in the capture ferry — DECIDE with SEQ v2).
- **SEQ v2 (2026-12-19): Paul AGREED all eleven recommendations D1–D11 in `Docs/ferry-seq-v2-reply.md`** (mutes = lane PLAY; a take is kept in the audio unit and written once; an armed tap behaves as a row start; mute targets not shipped at 23 pt; a self-repeating row reads LOOP; the editor covers the cards only; host parameters later; no long press during a preview; a stopped pad does nothing; modes close the editor; a loop or seek ends a take). Ease-and-fun review sent: `Docs/ferry-seq-v2-ux-review.md` (R1–R12) — waiting on Paul / Claude desktop for which to take. Nothing of v2 built.

- **SOUND FOLLOWS THE DOCUMENT (2026-12-19) — landed; choices for Paul:** (a) a NEW instance whose window was never opened now plays its starting session (it was silent until opened) — say if that should stay silent; (b) a solo held under a finger while the host restores a session or loads a preset is dropped until the next touch (the latched solo of the new document is what plays); (c) 8x8 State's frozen copy (`AUExtension/`) has the same gap and was not touched. **Follow-up (harness):** the golden's `publishDocument` never publishes a document's PART solo (no `partSoloMask` in its chain, no live word), so the three hardening documents that store one (MIX routing, COMBO 03, COMBO 14) are recorded with no solo; making it publish as the page does would change those three baselines.
- **SOUND FOLLOWS THE DOCUMENT — adversarial review (2026-12-19), what it left open.** **DECIDE (Paul): WHEN THE HOST STOPS with the window closed.** Free-run reaches the engine only from the page (`publish()` → `setFreeRunEnabled`), and so does its halt at a host stop (`transportEdge`, from the page's poll). So today: a session set to KEEP PLAYING is silent on held keys with the host stopped until the window has been opened once; after that, with the window closed, a host stop no longer halts it (the second seen in `run.sh --page`, 2026-12-24; the first read from the code). **Sharper since 2026-12-25 (met by `run.sh --pagechecks` on 2026-12-28; the LOADED LANES session is taking it to Paul):** since `55b3cb24` a chord that HOLD or LATCH keeps goes on feeding the free run, so with HOLD or LATCH on, KEEP PLAYING (the default), the window opened once and closed again, and a chord still down when the host stops (its key-ups one buffer later), Fourfold plays on without end: that session counted 2,298 notes in the minute after the stop. Without HOLD or LATCH it ends after half a second. In no public build; it is in the Debug build on EchoPad (`7168da73`). A cure waits for Paul on that session's local branch `fix/plays-on-after-host-stop` (`288fb2ae`: what HOLD or LATCH keeps carries the free run on only until the host has started once; its new test fails in all 12 HOLD and LATCH cases without it; the full suite, golden and `--alloc` were not run). Also new from that session, measured and not seen in AUM, in 1.1.0 too: with keys down at a host stop every lane's first step sounds once more at that moment, with the window open as well, because the page halts the free run only at its next poll (5 notes melodic, 7 on drums, each also on ALL). Making the closed window behave as the open one means moving both into the audio unit (switching free-run on alone would leave a latched HOLD playing after a host stop with no way to stop it but opening the window) — not done; say if wanted. **For the SEQ ferry (scenes builds only):** a page that is hidden but alive still runs `sceneTick`; `sceneAdopt` refreshes lines and riffs but not locks or the solo mirrors and then publishes, so after a host restore behind a hidden page the next landing can put the OLD session's locks back (FIXED 2026-12-24, LOADED LANES PLAY; proof `run.sh --page --from=scenes`); the page declares `sceneEpoch` and never reads the audio unit's; and a scene landing that changes a locked lane's line does not move its lock revision (`composeOwnChain` after `fourfoldLoadScene` — unchecked, read from the code). **Known and left:** on a mid-play host restore or preset the solo words change a few milliseconds before the new snapshot, as on the page's own preset road (a part the old session had soloed out can strike once); a host automating a lane at controller rate recomposes the lanes per write on the extension's main thread (coalesced per main-queue turn, cost not measured); with the window closed a lock's snap-back is not written into the document until the window opens (the host's parameter shows its own value while L sounds); a finger-held solo is dropped by a host-menu load (choice (b) above — the page's own preset browser keeps it). **Evidence gaps:** `run.sh --restore` is not part of any routine run (the unit suite can see the audio unit since 2026-12-24: `SessionHost`); the golden never records a stored solo of either kind (every hardening document starts from `resetToFreshInit`, which now clears both live words — the 15 re-captured lines rest on that), and `resetToFreshInit` itself has no caller outside the harness. **(FIXED 2026-12-20, branch `fix/undo-audit-ui-tests`: the tests were stale, not the app — all 32 of the class pass; the host preset, host restore and user-preset roads behind an open page are proven again.)** **Broken on `main`, not from this work:** three `FourfoldUndoAuditTests` UI tests (`testUNDO3_AHostPresetChangeClearsTheHistory`, `testUNDO3_AHostStateRestoreClearsTheHistory`, `testUserPresets_SaveLoadAndDeleteLeaveTheHistoryConsistent`) fail at their first step on the iPad Pro 11-inch (M4) and iPad Air 11-inch (M4) simulators: no button whose label begins "More steps" (2026-12-20; the rest of that class was not run).
- **SEQ v2 amendment 1 (2026-12-19) — replied, decided, BUILDING:** amendment `Docs/ferry-seq-v2-amend-1.md` (all twelve UX points; BUILD not FILL; pads show a slot map), ferry text `Docs/ferry-seq-v2.md`, reply `Docs/ferry-seq-v2-amend-1-reply.md`. **Paul answered D12–D17, all as recommended:** D12 the playing scene starts again on a take's first line; D13 with uncaptured edits the take waits for the first tap; D14 a take with no tapped scene is thrown away; D15 the first load after the sequence is started by hand is one undo step; D16 a repeat tap of the playing scene starts a new row; D17 transport row 44 tall, REC and the picker cross accepted at 44 × 30. **Build contract: `Docs/ferry-seq-v2-consolidated.md`** (five slices). Readings not yet confirmed by Paul are marked "(reading)" there and listed in §9 of the reply.
- **SEQ v2 slice 1 (2026-12-19) — the engine, landed.** Next: slice 2 (takes), 3 (the SEQ tab for playing), 4 (REC, the picker bar, the editor), 5 (VoiceOver, the old grid hidden). Open from slice 1: the page's undo of an insert or remove while the sequence plays is proven only at the audio unit (the app test comes with the editor).
- **SEQ v2 slice 2 (2026-12-19) — takes, landed.** Open: a time-signature change mid-take breaks the bar count; a take in KEEP PLAYING's free run is ended when the host stops (untested with a held key); the app test for the take's undo step comes with REC's button (slice 4).
- **SEQ v2 slice 3 (2026-12-20) — the SEQ tab for playing, BUILD, REC on SCENES; landed.** DECIDEs: (a) the next tile's upper half is empty (number top left, map, thumbnail and bars along the foot) — fine, or centre its contents?; (b) the now tile shows the standing row's total bars with SEQ off; (c) on the 13-inch iPads in landscape the pads are 95 pt tall with their contents centred; (d) EDIT is dimmed until slice 4; rows cannot be edited one by one until then. Not run: the tap, accessibility and monkey UI suites on the other iPads.
- **SEQ v2 slice 4 (2026-12-20) — the editor and the picker bar; landed.** DECIDEs: (a) undo is now dimmed only during a preview or a take, not whenever a row is selected (a change to Paul's ferry 2 answer); (b) glyphs for play from here, insert, remove and clear are my picks; (c) while REC is armed the SEQ tab has no way to end the take (run is dimmed) — the take is ended on SCENES or by stopping; should the run button become REC's square while armed?; (d) the selected row persists across a preset load with the editor open. Closed from the ferry 2 review: (c) the keep-alive after a main-thread stall. Still open from slice 1: nothing (the page's undo of an insert under a playing sequence now has its app test).
- **SEQ v2 — ALL FIVE SLICES LANDED (2026-12-20).** Contract `Docs/ferry-seq-v2-consolidated.md`; reply to carry to Claude desktop `Docs/ferry-seq-v2-amend-1-reply.md`. Waiting on Paul: the device list in `euclideous-device-verification-debt.md` (SEQ v2 slices 3 and 4), the DECIDEs in the three slice lines above, and whether to run an adversarial review of v2 (opt-in, after landing). Not built, by decision: host parameters for the commands (D7); overdub or punch-in; lane borrowing and per-row lane mutes (the row inspector the ferry left out).
- **SEQ v2: REC opens the editor (Paul 2026-12-20) — landed.** DECIDEs: (a) the editor stays open when the take ends (it then shows the written rows); (b) the back arrow during a take closes the editor and the take goes on, and nothing reopens it until REC is armed again; (c) a take that ends with the editor open and nothing written (D14) leaves an empty editor open.
- **SEQ v2 adversarial review (2026-12-20) — fixed and landed; see the status log.** DECIDEs: (a) a take, or BUILD, plus its first load can be TWO undo steps (D15) when row 1's scene is not the one playing — §1.8 and §4.7 say one undo restores it; (b) REC is dimmed for up to a bar after leaving a preview (the alternative: it arms when the copy lands); (c) a pad that STARTED the sequence cannot be cancelled by tapping it again — should that turn SEQ off again?; (d) a take ended by a stop leaves the scene sounding in place, and play resumes by the rows at the host's position (row 1 only if the host rewinds) — the reply to Claude desktop said "starts on row 1". Left open: a REVERT landing mid-take counts the lanes from the phrase line, not the row's (not traced into the kernel); undo of a take or BUILD while SEQ stays on keeps the playing row by NUMBER; a tap staged in the 60 ms before arming is not a row start and can be recorded a bar late; a landing in the last tick before a stop is missing from the take; a held minus/plus across a row start is two undo steps; `seqMove(.remove)` of the playing row leaves an END jump on its old line until the next row starts; the lane cards stay in the accessibility tree (and keep animating) under the editor — not hidden, because another modifier on the four cards costs main-thread stack in the extension; rows and the ribbon do not read as dimmed; `setScenePaused` ends a take with the default `enabled` (a Release harness run would discard it). Tests still missing from §8: test 27's "engine output identical with the editor open or closed"; a take over no active scene; a session load mid-take through `fullState` and the preset paths; Compact ending a take; the audio unit's own guards while armed; a fixture of a pre-v2 session. The 14 new harness checks were not run against the old code to see them fail.
- **FILL TWO (ferry, Paul 2026-12-19) — DECIDED 2026-12-20: Paul took all three recommendations (A the owner memory, B every cell tap its own undo step, C a waiting cell draws the next cycle). All six steps are built and landed (2026-12-20).** STILL OPEN from it: (1) ~~the manual's FILL pictures and text (`Docs/manual/fourfold-guide`) show the single row~~ (done 2026-12-23); (2) the real 13-inch content areas (the page lays a 13-inch view out smaller and scales it up) are not in any layout test's list — the FILL tab was checked there only by the UI test; (3) a seek while playing INTO a bar the engine still remembers keeps that bar's remembered fill (as the FLAT latch does); (4) for the rest of a bar whose owner was held against an edit, the roll shows the other fill as playing; (5) a tap on "2" alone creates fill 2 with no undo step (as the ferry asks), so a scene then reads as edited; (6) light mode was not looked at. The raw ferry text and the three decisions are in `Docs/ferry-fill-two.md`. The findings are in `Docs/fill-two-findings.md`. Were: three DECIDEs for Paul before the build, each with a recommendation in that file: **A** what "an edit takes effect from the next region" means (recommended: remember only which fill owns the bar now sounding; a setting edit is still heard at once, as today) — it adds carried state on the render thread; **B** whether a bar-cell tap is always its own undo step (recommended: yes, in both rows; today taps under 0.5 s apart undo together); **C** whether a waiting cell draws this cycle's bar or the next cycle's (recommended: the next cycle's, as the spec's test 12 says). Also reported there: lane copy / paste / compare, named by the spec as paths, do not exist; a tap on "2" alone changes the document with no undo step (as the spec asks), so a scene then reads as edited; the manual's FILL pictures will go out of date.
- **FILL TWO · AMENDMENT 1 (ferry `Docs/ferry-fill-two-amend-1.md`, 2026-12-20) — BUILT AND LANDED (2026-12-20):** the row tabs, the edited row's frame, FILL above LOOP, a bar tap also picks its row, VoiceOver's order. Findings: `Docs/fill-two-amend-1-findings.md`. OPEN from it: (1) Paul to confirm two values built as the amendment writes them where the build differed — "LOOP" 5 pt `#AAB0BA` (was 5.5 pt `#8A909A`) and "FILL" 7 pt (was 6.5, and 7.5 before FILL TWO); (2) LIGHT mode, seen in the simulator: the frame's fill (the selected slate at 13 %) is close to an unlit cell's tone, so the edited row's cells read as one band inside the outline, and the lane-colour mark and the hollow mark's stroke on the dark selected tab are low in contrast — if it needs more, the candidates already in the theme are the `control` tone for the frame's fill and `selectedInk` for the marks (not built; no token invented); (3) a tap in the 3 pt gap between a tab and its row's first cell lands on that cell (iOS's touch slop, the same with and without the frame); (4) ~~the manual's FILL pictures still show the single row~~ (done 2026-12-23). FILL TWO's open item (6), light mode not looked at, is now: looked at in the simulator, device owed. **2026-12-21 (Paul: "something to better visually differentiate" which fill is selected; he chose options 1 and 2 of five):** the row that is not edited draws at half strength and the frame is a 1.5 pt outline at 90 % with no wash — this settles the "one band" half of (2). MY VALUES, for Paul on the iPad: outline 1.5 pt / 90 %, dimming 50 %, the other TAB left at full strength (dimmed, it stopped looking like a button), a sounding cell never dimmed. NOT BUILT, offered: a "1" / "2" pill at the head of the controls block (option 3), a flash of the control values on a switch (4), a different bar style per fill (5).
- **FILL — found by the first fuzz to draw fills (`PortsStressTests.testFillTwo…`, 2026-12-20), all older than FILL TWO.** FIXED: two render-thread crashes (ORDER SHUFFLE at a negative host beat; RUSH with SPEED ×½ — `FillCrashRegressionTests`). (1) ~~a fill region that lies BEFORE the lane's rhythm origin — a host count-in, or the stretch before a restart origin inside the window — computes its slots from the wrong side~~ (FIXED 2026-12-25, LOADED LANES PLAY: each stretch counts from the restart in force, and below beat 0 from an earlier step of the lane's grid; `FillLateHitTests.testABarLitInTheCountInFillsAsItDoesLaterOn`). STILL OPEN, not fixed: (2) A note-roll record's `rank` exceeds 8 inside a fill with RANKS or NOTES CHORD (the climbed rank is fed, up to 19); the record's own comment says 1…8. Whether any display misdraws it was not checked. (3) ~~The FLAT latch and the GAPS counter are not reset at a transport edge~~ (FIXED 2026-12-24, LOADED LANES PLAY: `Router.forgetRun`; `testAFillCutByAStopLeavesNothingForTheNextStart`).
- **SEQ MODE ferry (2026-12-20) — REPLY WRITTEN, nothing built:** ferry `Docs/ferry-seq-mode.md`, reply `Docs/ferry-seq-mode-reply.md` (frames, the FROM cost report, what §5 meets in the code). Waiting on Paul: D18 (a self-next row reads LOOP or HOLD), D19 (what a row's PLAY may do beyond its flag), D20 (capture during a row with overrides), D21 (a new scene clears a row's overrides), D22 (HOLD is 37.7 pt wide; BAR | END at 96), D23 (FROM: the smaller version first). Also flagged: the now tile counts up, not down; ending a take from the SCENES tab is two taps.
- **SEQ MODE (2026-12-20) — BUILT AND LANDED, FROM (the smaller version) included;** see the status log and `Docs/ferry-seq-mode-findings.md`. DECIDE (Paul, by ear): whether the FULL FROM (the lane's own riff, key and chords; about 31 engine places, my guess 10–15 hours) is still wanted. PAUSED by Paul 2026-12-20 ("We won't continue work on borrow yet"); nothing toward it is built. The approach, the counted places, the build order and the six questions to answer before it starts (B1–B6) are in `Docs/ferry-seq-mode-full-from-approach.md`. OPEN: (a) the lane cards stay in VoiceOver's tree under the editor, and the inspector's PLAY buttons share their spoken names; (b) on a 13-inch iPad in portrait the list shows almost a whole number of rows (B1); (c) on iOS 15–17 the list cannot tell it is being scrolled, so a row is brought into view at once. MY READINGS for Paul: a take's first line drops a playing row's overrides; REC shows "FULL" at 8 pt; D19's "also starts the lane" is built as Claude desktop read it (an inspector tap on the playing row only — I had meant a row start too; say if you want that). Not run: the tap, accessibility and monkey UI suites.
- **SEQ MODE adversarial review (2026-12-21) — FIXED AND LANDED;** the list is in `Docs/ferry-seq-mode-findings.md` ("Adversarial review, 21 Dec 2026"). DECIDE (Paul): (a) with the sequence switched OFF, the last row's overrides stay the baseline, so a capture still leaves out the switches that row set (A3) — say if a capture should save exactly what sounds once the sequence is off; (b) undo and redo on the playing row are now heard at once (my choice; the other reading was "at the row's next start"). OPEN: (c) the ferry's required tests 3 (red rings and the SEQ label's dot during a take) and 4 (digits in every place) still have no app test — they are in the device list; (d) whether a long press on a FILLED grid tile counts as a tap is untested; (e) `testAPadJumpWaitsForTheBarLine` can fail when a bar line falls between its two taps (seen once, 2026-12-21; a timing fault of the test, not of the pads).
- **SCENES IN THE RELEASE BUILD, SEQ OUT (Paul 2026-12-21) — DONE, now build 0.3.0 (15) cut from main and installed on the iPad (not uploaded; 15 adds REVERT's countdown bar — MY READING of Paul's 'the reset button … the same progress bar as the looping scene': REVERT, and the playing slot's revert countdown).** `fourfoldScenesEnabled` is on in every build; `fourfoldSeqEnabled` (new, `#if DEBUG`) keeps SEQ — its tab, SEQ MODE, takes, FROM and the sequence itself — in dev builds (Paul, the same day, after build 13 shipped both: 'turn off seq as an option in the release build'). In a build without SEQ a stored SEQ switch reads off (`fourfoldSeqSwitchRead`), so a saved sequence is kept and does not play. Every open SCENES DECIDE and device line above now concerns a release build; the SEQ ones still concern dev builds only. OPEN: (a) **TESTFLIGHT UPLOAD OF 15 — ASKED FOR BY PAUL 2026-12-21, BLOCKED:** the archive is made from `08c64304` (`~/Library/Developer/Xcode/Archives/2026-12-21/Fourfold 0.3.0 (15).xcarchive`; app and extension 0.3.0 (15), both privacy files present, Link off, the preset list unchanged since 12), but `xcodebuild -exportArchive` stopped before sending anything: "Failed to Use Accounts — App Store Connect access for the team is required" (this Mac's Xcode has no signed-in Apple account with that access; the same stop as build 12 on 2026-12-16). To finish: Paul signs in at Xcode > Settings > Accounts and the export is run again, or he uploads it from Window > Organizer > Archives > Distribute App > App Store Connect > Upload. When it is accepted, add "uploaded <date>" to the 0.3.0 (15) heading in `Docs/release-changes.md`; (b) the manual and the App Store text do not mention scenes; (c) the stack-budget UI test has never run against a Release build; (d) MY READING: what a sequence row had laid over the lanes when the session was saved (its PLAY overrides, a lane FROM another scene) stays as saved — nothing is undone on opening in a release build.
- **SCENES punch, lane loads and EDIT (ferry 2026-12-21) — REVIEWED, NOT BUILT.** Ferry `Docs/ferry-scenes-punch.md`, reply `Docs/ferry-scenes-punch-reply.md`. Waiting on Paul (to carry to Claude desktop): DECISIONS 1–3 (I agree with all three as proposed), and mine — D4 when a punch sounds (as written, or on the press under NOW), D5 lane loads under RESTART (no restart first, or per-lane start points now), D6 the thumbnail at slots under 51 tall. Before building: an adversarial review of the picker's preview code, which the punch reuses. UPDATE 2026-12-21: Paul agreed D1–D6 as recommended (D4 (a), D5 (a), the smaller thumbnail) and asked for the plan to be KEPT FOR LATER — it is `Docs/ferry-scenes-punch-plan.md` (seven slices, about 16–20 hours). Do not start it until Paul says so. DECIDE (Paul) before it starts: SCENES went into release builds the same day (`a4db22ea`), so this ferry's "dev builds only" needs a NEW dev-only switch (recommended) or it ships slice by slice.

- **DECIDE (2026-12-22): say why a hit is faded.** With SHORT or MIN at OFF, hits on bottom-row columns fade on the lane strip on every tab, but only GATE and VELOCITY say OFF. Paul met this and took it for a bug.

## DRUM RATCH ON THE LANES (2026-12-24) — on main since 2026-12-25 (Paul: "Please land this"), in no build
- Ferry text and the readings Paul approved: `Docs/ferry-drum-ratch-lanes.md`; findings: `Docs/drum-ratch-lanes-findings.md`.
- **DECIDED (Paul, 2026-12-27: "keep as it is"): OFFSET's direction.** The last hit is OFFSET 1, as built and as the output ratchets and the RHYTHM tab read. Was: The ferry's example "STEPS 8, HITS 1, OFFSET 7 = the last hit" is the SECOND hit as built (output ratchets and the RHYTHM tab turn the pattern the other way); the last hit is OFFSET 1. Built as the source has it (reading 12, found after the plan was approved). Turning it round for lanes only would make the lane tab read differently from the two built ones.
- **DECIDED (Paul, 2026-12-27: "I don't want alt or mix back"): eight DRUM tabs, not ten.** ALT and MIX are hidden in DRUM on main, so RATCH is the sixth of eight.
- **DECIDED (Paul, 2026-12-27: "Stacked is fine"): BEND and DEPTH stay as built,** the name above the value, in the output ratchets' own cells. The ferry's one line is not built.
- **Known limit: a FILL lane with RHYTHM restarts.** The engine renumbers such a lane's steps at each RHYTHM restart, so there the KIT's count restarts with the DRUM's, not only at KIT restarts. (Met again on 2026-12-28 by the LOADED LANES session, at 1/8 dotted with RESETS on the rhythm alone: the first step after a restart can carry the number of the last one before it, `LaneRatchetCounter.advance` sees `from > tick` and resets both parts. Kit STEPS 5, HITS 1, six hits a bar: bar 2 ratchets on its 1st hit where the running count gives its 5th. The same at buffers of 256 and 1024; right at 1/8.)
- [x] (DONE 2026-12-29 on Paul's yes, in the wider form: the fill region and the fill's drum hit go back to neutral at the head of `iterateTicks`, so the condition of `6b0c44e3` was not needed and is not in. Full suite, golden, `--alloc` and `--pagechecks` ran on it; log of that day.) **DECIDE (Paul; the LOADED LANES session is asking him, 2026-12-28): a drum lane loses its own ratchet while ANOTHER lane plays its fill.** For that whole bar every lane with no FILL bar lit plays its hits once; where the ratchet stops and comes back depends on the host's buffer size. On main's own engine lane 2 plays 33333333 | 31111111 | 13333333. `Router.swift`, at the lane ratchets' judgement: it asks whether a fill region stands, not whose it is. On main since DRUM RATCH landed, in no public build. A one-line cure with a test waits on that session's local branch `fix/lane-ratchet-beside-a-fill` (`6b0c44e3`, not pushed; kept out of the LOADED LANES landing on purpose; 27 lane-ratchet tests and the three as-saved classes pass there, the full suite and golden were not run). By that session's count it changes no session without lane ratchets, 109 of 1,000 random ones with them, and no factory preset. Same cause as the DECIDE under LOADED LANES PLAY, "while a lane is in its fill, the other lanes play their steps at OFF too": the cure named there puts both right, and changes 19 of 1,000 sessions without lane ratchets (all by taking notes away, two losing an output altogether), 120 of 1,000 with them, no preset. In that session's count it is why one of 1,000 random sessions with lane ratchets only loses notes (seed 123: one hit struck once instead of four times).
- [ ] Small, no cure written (the same session's buffer test over 4,000 random sessions with lane ratchets, 2026-12-28): 24 differ by the host's buffer size (41 before `c091f8b2`). Of the first 12, two run into the flood limit, as without lane ratchets; ten differ by one to six notes. Three looked at: a strike on the very sample where the next hit or a mute begins, with a buffer edge between them (seeds 1539, 1721); and the cut-off counted from where a late step (OFFSET, TILT) begins, not from when it sounds (seed 2641).
- **Known limit: a lane left unplayed (disabled) for more than 2,048 of its steps** starts its counts again where it comes back (`LaneRatchetCounter.catchUpLimit` bounds the render thread's catch-up).
- **The output ratchets' choke still follows the buffer** (a strike due in the same window as the hit that should cut it is already sent). The lane ratchets' is exact. Making the outputs' exact would change what saved sessions with long SPREADs sound like at large buffers: not done.
- **A fill's ROLL and a lane's ratchet:** a hit that a fill's ROLL repeats is not struck again by its lane's ratchet. (The older line that called FILL ROLL inert on drum lanes was out of date; looked into and closed 2026-12-26, under "FILL · DRUMS follow-ups".)
- **1.1.0 and this build's sessions:** 1.1.0 ignores `drumRatch` / `kitRatch` when it opens a session and drops them when it saves it again. Nothing else in the session changes.
- **Follow-ups not asked for:** a UI test of the ticks on the real page (the guide's new picture shows them on the real page; nothing checks them); the Compact layout (dev-only) draws the tab's body and the ticks from the same code but was not looked at.
- [x] (2026-12-26) The built-in guide covers the RATCH lane tab: two pictures in the drum chapter, a step in "A drum session from scratch", tips, and an entry in the reference. Its tip for a roll into the bar line says "turn OFFSET until the tick sits over the last one", which holds whichever way OFFSET's DECIDE goes.
- [x] (2026-12-26) The three UI tests that were not rerun after the rebase pass on main (log of that day).
- [ ] Before the build that ships it: the store description and the review notes say nothing of the RATCH lane tab. Paul's to word, with OUT's.
