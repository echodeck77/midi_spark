# Fourfold — release changes (the deploy record)

What has changed since the last build, in words a user of the app would recognise. Read it when
cutting a build; it is also the source for TestFlight's "What to Test" text. Started 2026-12-14
(Paul); earlier history is in `Docs/euclideous-status-log.md`.

**Adding a line (with every landed change, same commit):** one plain line under "Not yet in a
build" for anything a user could notice — a feature, a fix, a changed look, sound, preset, default
or saved data. Add "(device check owed)" if nobody has seen or heard it on an iPad. Nothing for
tests, docs or refactors.

**Cutting a build:**
1. Read "Check before upload" and settle each line.
2. `sh Scripts/bump-build.sh`.
3. Rename "Not yet in a build" to `## <version> (<build>) — <date>, cut from <branch>`, and start a
   new empty "Not yet in a build" above it. If the build is cut from a release branch that leaves
   some of main out, move only the lines that are in it.
4. Once the upload is accepted, add "uploaded <date>" to that heading.

## Check before upload
- Ableton Link must be off (`sh Scripts/link-switch.sh` says which state it is in).
- Factory presets are stored by hosts as a number: add, drop or reorder them only BEFORE the build
  that first ships them.
- The notes for App Review describe the version's new features (Apple's guideline 2.3.1(a)); a new version starts with a copy
  of the last one's. Edit `Design/AppStore/review-notes.txt`, show Paul, then `ruby Scripts/appstore/listing.rb notes <version> --yes`.

## Not yet in a build (on main after 1.1.0 (24))
- (Both Minis only; Paul 2026-12-31: "Why aren't the out grid changes on the mini versions?") New: the Minis' OUT grid is Fourfold's now. Over each lane an M and an S for each of its halves (RIFF and STACK, or DRUM and KIT); at the right the outputs A to D as plain letters, each with its own M and S. A tap stays, a hold lasts as long as the finger; a solo over a lane puts out the solos beside the outputs, and the other way round. The numbered lane headers over the grid and the round A to D buttons at its left are gone, and with them the one tap that muted a whole lane: its two Ms do that. Saved sessions sound the same. (device check owed)

## 1.1.0 (24) — 2026-12-31, cut from `main`; a Release build for Paul's iPad Pro 11 (EchoPad) the same day, installed from the iMac (Paul: "Yes please" to my question whether to build and install). Not uploaded. Both Minis were built from the same main.
- (Fourfold and both Minis; CHEAP READS, 2026-12-31.) Changed: while it plays, each Fourfold or Mini now asks less than half as much of the audio processor as before, with its window open or closed, and it keeps 8 MB less in memory. What is played is the same, note for note. (device check owed: AUM's DSP meter)

## 1.1.0 (23) — 2026-12-31, cut from `main`; a Release build for Paul's iPad Pro 11 (EchoPad) the same day, installed from the iMac (Paul: "Yes" to my question whether to build and install). Not uploaded. Both Minis were built from the same main.
- (Fourfold and both Minis; POWER SAVER, Paul 2026-12-31.) New: while the iPad or iPhone is in Low Power Mode (the yellow battery), or is running hot, the page draws its moving parts 20 times a second instead of 60. The playheads and lights step a little more coarsely; what is played does not change. It roughly halves the work the page asks of the device, which matters most exactly then: Low Power Mode keeps everything on the slower cores, and a busy page made the whole session sluggish. It ends by itself when Low Power Mode does. (device check owed)
- (OUT's keys; the review of 2026-12-31.) Fixed: a lane that is stopped as a whole (lane 4 in 41 of the factory presets, CHORD ARP among them) showed dark on the OUT tab with no M lit, and it took two taps on an M to start it. Both its Ms are lit now, and one tap on one starts that half alone; undoing the tap mutes it again. Fixed: a held solo (a finger on PLAY RIFF or PLAY STACK in the header) that was pressed or lifted in the last tenth of a second or so before a scene landed was heard wrongly for a moment after the line: the new scene's first hits could be missing on the other lanes, or sound when they should not. Fixed (the Minis and Compact): with a lane's PLAY RIFF off its header read muted beside a lit empty stack; a muted lane is dark throughout again. (device check owed)

## 1.1.0 (22) — 2026-12-30, cut from `main`; a Release build for Paul's iPad Pro 11 (EchoPad) the same night, installed from the iMac (Paul: "Yes" to my question whether to build and install). Not uploaded. Its one line is in the Minis' Release builds of the same night too (their part of it: the empty stack).
- (OUT's M on a half; Paul 2026-12-30, after trying build 21.) Changed: the M over a lane's RIFF or STACK (DRUM or KIT) is lit only when that half has been switched off, by M or by its PLAY button. An empty stack, or a kit whose second drum is off, is no longer shown as muted, so a new session opens with no M lit. A tap on M now flips the half's switch and nothing else: it no longer lights the first stack note, turns a header PLAY button back on or stops the same half on the other lanes. Changed: an empty stack's buttons on the OUT tab are lit in the lane's colour with no ranks; before they were darkened like a muted half's. Only a mute darkens them now (the half's M or PLAY button, PLAY RIFF or PLAY STACK in the header). The same on the Minis' OUT grid (Paul the same evening: "I also want these changes on the mini versions"), which has no M over a half: there a lane's header mutes it, and both its halves darken. Saved sessions sound the same. (device check owed)

## 1.1.0 (21) — 2026-12-30, cut from `main`; a Release build for Paul's iPad Pro 11 (EchoPad) the same day, installed from the iMac (Paul: "Merge and push to iPad a both minis"). Not uploaded. The lines marked "Both Minis" and "Mini Drums only" are in the Minis' Release builds of the same day, not in Fourfold.
- (Both Minis; BIG ROOMS, Paul 2026-12-30 on screenshots of Mini Melodic in AUM on his iPad.) Changed: in a window bigger than an iPhone's screen (a plug-in window on an iPad, or the app on an iPad) the page is now drawn larger so that it fills the window. Before, it stopped growing at a column 600 wide, sat in the middle with empty space round it, and stretched the lower box to 600 tall, which left the lane tabs sparse. A window a little wider than tall (AUM's window on an upright iPad with AUM's own rows showing) now has the one-column page where it had two short columns with a third of the height empty. Nothing changes on an iPhone. (device check owed)
- (OUT GRID amendment 1 as revised 2026-12-30; on main the same day on Paul's word, "Merge and push to iPad".) Changed, on the OUT tab's M and S keys: a solo on one edge now replaces a solo on the other. Lighting an S over a lane puts out every S beside A to D, and the other way round; two on the same edge still add up, and mutes still add up everywhere. Held, an S only sets the other edge's solos aside until the finger lifts. New: a scene holds every M and S. Capturing a scene keeps the solos with the mutes, loading it brings them back on the same line as the rest, the edited dot counts them, REVERT ends a solo made since, and undoing a scene load puts the solos back. A scene captured before this has no solos of its own: until a solo is first used in the session it leaves them alone as it always did, and from then on it brings back the solos the session had just before that first use. A scene's picture shows a part that the scene's own mutes and solos silence as a part that is off. In Compact, which has no S, a tap on an output that a solo silences, or on a lane a solo silences, clears every solo. A session from build 1.1.0 (20) saved with a solo lit on BOTH edges still plays as it did (only where the two cross, both lit) until an S is next lit. (device check owed)
- (Mini Drums only; GRIDS OVER THE LANES, "Same in mini drums, please", Paul 2026-12-30.) New: the same on a lane's KIT, VELOCITY and GATE tabs. KIT: a new grid button at the end of the SWAP | LAYER row (the switch is that much narrower) shows the KIT grid over the lanes. VELOCITY and GATE: the grid buttons at the foot open the walk's controls as before and now the VEL grid, or the GATE grid, with them, alone. The grid covers the lanes but not their numbered buttons (where these stand under PLAY DRUM, that stays too); another lane's button leaves it where it is; a change of the lane's tab, a second tap on what opened it, or the lit lane's own button (which goes back to the grids, as before) takes it away. The grid is the real one: it is edited there. (device check owed)

## 1.1.0 (20) — 2026-12-30, cut from `main`; a Release build for Paul's iPad Pro 11 (EchoPad) the same day, installed from the iMac (Paul: "Yes please"). Not uploaded. The two lines marked "Mini Melodic only" are in the Mini's Release build of the same day, not in Fourfold.
- (Mini Melodic only; GRIDS OVER THE LANES, Paul 2026-12-30.) New: on a lane's RIFF, STACK, VELOCITY and GATE tabs the tab's grid can be shown over the lanes, so that the grid and the lane's own controls are on the page together. RIFF: tap the small picture of the riff (the "RIFF 2" line under it still picks the riff's source). STACK: a new grid button at the end of the BASS row. VELOCITY and GATE: the grid buttons at the foot, which open the walk's controls as before and now the VEL grid, or the GATE grid, with them, alone and with cells more than twice as tall as in the VEL/GATE grid. The grid covers the four lanes but not their numbered buttons; another lane's button leaves it where it is, and a change of the lane's tab, a button of the grid bar, or the key and the chords takes it away, as does a second tap on what opened it. The grid is the real one: it is edited there. (device check owed)
- (OUT GRID amendment 1; on main since 2026-12-30 on Paul's word.) New: on the OUT tab every lane half (RIFF and STACK, or DRUM and KIT) and every output has its own M and S key. A tap stays; a hold lasts as long as the finger. M is red and S yellow, as on other instruments. M on a half is its PLAY button, S on a half is a solo of that half, M on an output is its mute, and S on an output is new and is saved with the session. The outputs are on the right, as plain letters A to D that light white while a note leaves; the lane headers and the round output tiles are gone. Old painted mutes show under their output's letter, and a tap on the letter clears them. Compact and the two Minis keep the OUT tab they had. (device check owed)
- Changed: with the iPad on its side, the graph on a CC slot's page now stands on the eight columns of the grid above it (RIFF, VEL and GATE). Its bar begins at column 1 and ends at column 8, so with a lane of eight steps to the bar each point sits at the edge of the column it reads, and the graph's playhead runs under the grid's. The graph is about a twentieth narrower and no longer starts at the page's left edge. Nothing else on the page moves; upright, in Compact, in the Minis and in the Controller the page is as it was. What is sent is unchanged.
- (Mini Melodic only; LANE BUTTONS, Paul 2026-12-29 and his pick of 34 on 2026-12-30.) Changed: the button at the head of each lane (its number and rate, the one that opens the lane's tabs) is 34 wide; it was 22. Its number is a little larger (14, was 13) and its rate is 8 at every length (the longest ones were 7). The steps are 12 narrower in all, and the header still lines up: settings over these buttons, the RIFF master over PLAY RIFF. In AUM on a phone the key button is at its least (98) and undo, redo and LOAD are a little narrower: 33 on a 402-wide phone, 28 on a 375-wide one (were 36 and 32). Fourfold and Mini Drums are unchanged. Not in the Release builds put on EchoPad and the iPhone on 2026-12-29.

## 1.1.0 (19) — 2026-12-29, cut from `main` (with MINI MELODIC 2's steps 1 to 6 and CC PARTS); a Release build for Paul's iPad Pro 11 (EchoPad) the same day, installed from the iMac. Not uploaded: the version number, the Controller's subtype and the store's words are still Paul's to settle before an upload, and the number may change then
- (CC PARTS, on main since 2026-12-29.) New: a CC slot can follow one part of a lane. FROM now picks a lane and a part (RIFF or STACK; DRUM or KIT in a DRUM session) from eight tiles, and a slot on a stack or a kit says so on its row. VALUE gains VEL and GATE: the slot's value is the level the part's own velocity or gate walk gives each hit, spread from LOW to HIGH, so an accent can change a drum's tone and a long gate can send a long decay. Such a slot's value goes out just ahead of the note it belongs to. With the transport stopped, dragging HIGH or LOW sends that value, for MIDI learn. Every slot saved before this sends what it sent. (device check owed) (Amendment 1, the same branch:) every CC slot's trace now shows the bar that is playing, and the first bar when stopped; inside a drum fill a slot on a KIT follows only the fill's KIT-side drums; in a narrow host window (730 to 834 wide) the CC page's header takes two lines, and at the narrowest VALUE takes two rows and each control's name sits above its bar.
- Fixed: in the Fourfold app, a drum tapped on the KIT tab more than two seconds after a stop was silent, and came out with the next PLAY. It is heard at once now, and other apps' sound isn't touched by it. (1.1.0 has this too; device check owed)
- Fixed: touching a KIT box that was never set (PICK, its count, OFFSET or DELAY) without moving it added an undo step that showed nothing, and a touch on PICK threw away a pattern made by hand. (1.1.0 has this too)
- Fixed: on iPadOS 17, a lane's strip did nothing for a drag that began after the finger had rested on it for a third of a second. (1.1.0 has the same code; seen on the iPadOS 17.5 simulator only, no such iPad here)
- New: a second plug-in, Fourfold Controller, beside Fourfold in the host's MIDI list. It finds the Fourfolds loaded in the same host and shows two of them side by side: their scenes to play and capture, their four lanes with all the lanes' tabs, POOL to ALT, their RIFF, STACK, KIT and VEL/GATE grids, and their outputs (OUT, RATCH and CC), each with its own undo and redo, and with their own windows closed. (device check owed)
- Fixed: on iPadOS 17 and older, an ALT slider (VEL or GATE on the ALT tab) that was switched on did nothing for a short drag, and began a longer one with a jump: once on, it only started to follow after the finger had gone about 45 points. It now follows from the start, and its double tap still puts it back. (1.1.0 has this too; seen on the iPadOS 17.5 simulator only, no such iPad here)
- Fixed: on iPadOS 17 and older, a short drag on a value of a ratchet (STEPS, HITS, OFFSET, CHANCE, STRIKES or RESTART; an output's on RATCH, or a drum lane's) did nothing, and a longer one began with a jump: the value only started to follow once the finger had gone about 45 points. It now follows from the start, as on iPadOS 18 and 26. (1.1.0 has this too; seen on the iPadOS 17.5 simulator only, no such iPad here)
- Fixed: dragging HIGH, LOW, HOLD, RAMP or PASSES on a CC slot's page left no undo step of its own. Undo took the drag back together with the edit before it, and when the drag was the first thing done after the host opened a session, it could not be undone at all. (1.1.0 has this too.)
- Fixed: a scene that landed while a finger was dragging STEPS, HITS, OFFSET, CHANCE or RESTART of a ratchet (an output's on RATCH, or a drum lane's) lost that ratchet's other settings: the finger's next move put back the ones of the scene before. (1.1.0 has this too; device check owed)
- Fixed: after iPadOS took a finger away from BEND or DEPTH on a ratchet's page, or from a bar on a CC slot's page (Control Center, another app coming forward), the next drag there began from the old value, so the value jumped. (1.1.0 has this too; device check owed)
- Fixed: a Fourfold whose window was closed while the music played could go on drawing its moving lights unseen, which used battery and could make the other open Fourfold windows slow. (1.1.0 has this too; device check owed)
- Fixed: a lane with a FILL bar lit could lose hits, or stay silent until the transport was stopped and started, when it also had an OFFSET between steps, a fine TILT, or RESETS that don't meet its steps. Its hits now play wherever they fall, and a restart inside a filled bar takes effect on its beat. A filled bar in a host's count-in plays in time too; it came out as a burst. Lanes set up like that can sound notes they left out before; no factory preset is. (1.1.0 has this too; device check owed)
- Fixed: nothing of the session, preset or run before carries over into the one you load. A session or preset loaded while the host plays comes in with each lane's next hit; it used to strike the step already under way late. (device check owed)
- Fixed: a session loaded while Fourfold's window was closed, or in the quarter second after a locked lane had snapped back, could get the old session's locked lanes. (device check owed)
- Fixed: stopping in the middle of a fill no longer changes the start of the next run.
- Fixed: a SHUFFLE fill on a lane whose RESETS restart it inside the fill plays the same notes every time; what another lane's fill had played could change them. (1.1.0 has this too)
- Fixed: when a host's audio clock starts over, lanes on MIDI IN · REPLACE no longer wait in silence for it to catch up.
- Fixed: if the iPad ran out of storage while Fourfold was loaded, its memory use went on growing from then on, even once there was room again. (1.1.0 has this too.)
- Fixed: the page could open squashed into the top third of its window, with everything overlapping and the rest empty, after the on-screen keyboard had been up (naming or searching for a session in AUM, typing a preset name). The keyboard no longer changes the page's size; the preset list still moves up for it. 1.1.0 (18) has the fault. (device check owed)
- Fixed: a STACK cell could stay "held" after iPadOS took the finger away (another app coming forward, a call) or the plug-in's window closed under it, so it was the only one of the lane's lit cells to sound until the next press. The ribbons, the KIT tab's note selectors and FILL's drums did the same, and a ‹ › or − + held at that moment ran on by itself to the end of its range. (device check owed)
- Fixed: a stack with WHEN on NOTE or REST only, or with GAP or FIRST on, could keep playing the same one of two lit cells. Its order now moves on once for each note the stack plays, so every lit cell gets its turn. Sessions that use these settings, and the factory preset STACK ANSWERS, play their cells in a new order; a stack that plays on every hit sounds as before. (device check owed)
- Fixed: FIRST was silent on a lane whose rhythm restarts every pass.
- Fixed: on the KIT grid, the cell that is the lane's own drum lights on its turns. (device check owed)
- Fixed: on the chord grid, the borrowed chords at the bottom light when they are set. They sounded but stayed dark. (device check owed)
- New: the OUT tab, in MUTE's place at the bottom right. Outputs A–D down the side, lanes across the top, two buttons a lane: riff and stack, or drum and kit. A coloured button is routed there; tap to route or unroute. As a note leaves, its rank's bar lights for as long as the note lasts, and the button shows the last note and its length. (device check owed)
- OUT mutes too: tap an output or a lane's number, and tap it again to put back exactly what was playing. Mutes painted on the old MUTE tab still play; OUT shows them under their output, and a tap there clears them. (device check owed)
- The MUTE tab is gone. Saved sessions, presets and scenes sound as they did.
- Fixed: an edit made in the moment a scene landed could bring settings of the scene before back with it (all four outputs' mutes, for one tap). (device check owed)
- Fixed: painting over VEL/GATE while a scene landed wrote the old scene's values over the new one's. (1.1.0 has this too; device check owed)
- Fixed: turning a control on two lanes at the same time, with two fingers, filled the undo list with tiny steps and pushed everything before them out. It is two steps now. (1.1.0 has this too; device check owed)
- Fixed: a STACK cell held while a scene switched the lane to DRUM stayed held, so that the lane played only that cell once it was MELODIC again. (1.1.0 has this too; device check owed)
- Fixed: after the host had loaded another session with Fourfold's window closed, ↶ could put the old session's lanes into the new one.
- Fixed: in sessions with ABS or REL gates, which is every new one, the lane strip and the grids could show a note for seconds after it had ended. (device check owed)
- Fixed: on the KIT tab, a ‹ or › still held while the tab changed ran on to the end of the set, and the lane's ‹ › didn't answer afterwards. And after iPadOS had taken a finger off PICK, OF, OFFSET, DELAY or the pattern, the next drag jumped back to the old value.
- Fixed: HOLD could bring back a note let go long before, if the song had been moved back in between.
- Fixed: with KEEP PLAYING on and the host not yet started, a chord kept by HOLD or LATCH plays on after your fingers lift. It went silent after half a second, though the page still showed it. (device check owed)
- Fixed: at some tempos a step could sound twice at once, with the step before it again beside it. Sessions at those tempos lose the extra notes; nothing else about them changes. (device check owed)
- The built-in guide (?) covers what 1.1 added: a chapter on SCENES and REVERT, ABS | REL gate lengths, OFF, the second fill and TOUCH MARKS, with new pictures. Lines that were wrong are put right: mutes and ratchets have patterns of their own, the factory presets include drum sessions, and a drum fill's four drums come from the lane's kit (the guide said toms). (1.1.0 ships with the old guide: Paul 2026-12-23.)
- New: in DRUM mode each lane has a RATCH tab after GATE, with one ratchet for the drum and one for the kit. Each counts only its own hits, and only its own next hit cuts off its roll. Small ticks on the lane strip show which hits will ratchet this pass. (device check owed)
- Changed: in a DRUM session the bottom-right panel has no RATCH tab unless an output's ratchet is on in the session (then it stays until another session or preset is loaded). MELODIC is unchanged. (device check owed)
- Saved data: a session saved with a lane ratchet set carries two new lane fields. 1.1.0 opens such a session, plays it without the lane ratchets, and drops them if it saves it again. Sessions, presets and scenes saved before this build play and save exactly as before. (device check owed)
- Fixed: a Fourfold window opened while nothing plays could show the numbers on the lane strips, and the chord in the header, of the place where the song had stopped the time before. They stayed until something played or changed. (1.1.0 has this too; device check owed)
- Fixed: the message that a session could not be opened could come back once after OK. (1.1.0 has this too.)
- Fixed: moving the song's position in the host while it is stopped, with Fourfold's window open, left the numbers on the lane strips and the chord in the header as they were until something played or was touched. (1.1.0 has this too; device check owed)
- Fixed: a value being dragged could jump, or a painted grid get a cell you hadn't touched, when another app came forward with the finger still on it (HITS or DELAY back to 0, for one), and the next drag went on from the old value. Every slider, box, strip and grid keeps what the finger had set now; so does the app's tempo slider, which ran towards 300 BPM. (1.1.0 has this too; device check owed)
- Fixed in the app: ■ pressed more than two seconds after a stop takes the song back to its start at once. It waited for the next PLAY. (1.1.0 has this too; device check owed)
- Fixed: after a stop, the triangle on a PLAY button could stay bright as if its part still sounded. (1.1.0 has this too; device check owed)
- The built-in guide (?) describes the OUT tab and the drum lanes' RATCH tab, with new pictures, and no longer describes the MUTE tab. (device check owed)
- Changed: the small picture on a SCENES slot now shows the scene's four lanes as the lane strips show them, laid out like the lane cards (lane 1 top left): each lane's steps with its hits lit, a line above them when the lane's riff plays and a line below when its stack plays. In a drum session the lines are its drum and its kit. It replaces the bars and dots that showed how busy each lane was. Fourfold Controller's scene grids show the same pictures, and the built-in guide (?) describes them, with a new picture. (device check owed)
- Changed (LANE STRIP TIDY, on main 2026-12-27): the lane strips look tidier. A PLAY button that is on has no outline: it is filled in its lane's colour, with its rail as its own top or bottom edge, and the rail is dimmer along the row, so the hits are the strongest colour. (From 2026-12-27, evening: each rail leaves its button in the button's own bright colour and fades to the dimmer one within the first two fifths of the row, so that it looks as if it comes out of the button; device check owed.) Every chip has a number that can be read, stack chips on gaps included. Resting hits are brighter and have no bar along the bottom; inside a hit the riff's rank is a line and the stack's a dot. On a drum lane a part that is off leaves no rail and no row, and a hit shows a white band along its bottom only while it sounds. Light mode has the same look in its own colours. Nothing sounds different and nothing has moved. The built-in guide's pictures show the new strips. (device check owed)
- Fixed: while one lane played its fill, steps set to OFF on the other lanes (in VELOCITY or GATE) could sound, until the filling lane's next step outside its fill. They stay silent now. A session with OFF steps beside another lane's fill plays fewer notes than it did; no factory preset changes. (1.1.0 has this too; device check owed)
- Fixed: in a host that makes a plug-in's window before it is opened, a Fourfold whose window had never been opened drew its moving lights unseen while the music played, which used battery and could make open Fourfold windows slow. It waits now until its window is first shown. (1.1.0 has this too; device check owed)

## The Minis, two separate apps: in no uploaded build yet (on main since 2026-12-28; their IDs are final, Paul 2026-12-28). Release builds of main, both 1.0.0 (1), for EchoPad and Paul's iPhone on 2026-12-29, installed from the iMac (and again on 2026-12-30, from the main that build 1.1.0 (20) of Fourfold was cut from: MINI MELODIC 2's step 7, the lane buttons at 34 and the grids over the lanes are in those; and once more that afternoon on EchoPad and then the iPhone, from the main that build 1.1.0 (21) was cut from: BIG ROOMS, Mini Drums' grids over the lanes and OUT's revised solos are in those; and again that night on both, from the main that build 1.1.0 (22) was cut from: the empty stack lit with no ranks)
- (MINI MELODIC 2, steps 1 to 6, on main since 2026-12-29.) Mini Melodic: RIFF, STACK, VEL/GATE and OUT are buttons in a bar that is always on the page; the key button opens the key and the chords together over the lanes and the box; each lane's edit button shows its rate; EUCLID has larger rate keys, the directions beside OFFSET, and each part's octave and outputs. TILT, FROM, FLIP HITS and LET RING have no control: a session that uses the first three is given the hits it plays as it opens, and LET RING plays on until the lane's GATE is changed. Mini Drums and Fourfold are unchanged.
- (MINI MELODIC 2, step 7.) Mini Melodic with VoiceOver: on EUCLID the octave and output rows are read as four groups, without the loose words RIFF, STACK, OCT and OUT before them. Nothing looks or sounds different. Not in the Release builds put on EchoPad and the iPhone on 2026-12-29 (those are main before this).
- New: Fourfold Mini Melodic, an app and a plug-in for iPhone and iPad. Fourfold's four melodic lanes stay on screen, with their PLAY RIFF and PLAY STACK buttons, beside one box: the CHORDS, RIFF, STACK, VEL/GATE and OUT grids, or one lane's seven tabs. Every lane plays the one chord grid; it takes no MIDI in. (device check owed)
- New: Fourfold Mini Drums, the same for drum sessions: KIT, VEL/GATE and OUT, or one lane's POOL, EUCLID, KIT, VELOCITY, GATE, RESETS and FILL. (device check owed)
- Both work upright, on their side and in a short wide plug-in window. Neither has MIX, RATCH, CC, ALT, SCENES or the reel. Fourfold itself doesn't change.
- The chord that is playing always shows beside or under the key in Mini Melodic's header. (device check owed)
- LOAD lists only the presets the Mini can open: Fourfold's own that use nothing the Mini hides (29 in Mini Melodic, 12 in Mini Drums), and the user's in its mode. A session of the other mode isn't opened: a message says which app opens it, and the original is kept. (device check owed)
- Their version is 1.0.0 (1) in `project.yml`; `bump-build.sh` changes Fourfold's alone.

## 1.1.0 (18) — 2026-12-23, cut from `release/1.1.0-18` (build 17's code and the HOLD fix; the REEL LOOPS work that was on main by then is not in it); uploaded 2026-12-23; live on the App Store (Paul said so on 2026-12-27; the day it went live is not recorded here)
- Fixed: HOLD keeps the whole chord when your fingers lift at slightly different times (up to 50 ms apart). It used to keep only the last note or two. (device check owed)
- HOLD also catches a chord so short that it starts and ends inside one audio buffer.

## 1.1.0 (17) — 2026-12-23, cut from `main`; uploaded 2026-12-23
- The version is 1.1.0 (Paul 2026-12-21). App Store Connect refused build 15 because the 0.3.0 version is closed to new uploads: 0.3.0 was the first public release, which Paul counts as 1.0.0, so the release that adds SCENES is 1.1.0. Build 15's changes below ship under 1.1.0. Build 16 went to Paul's iPad only.
- GATE tab: each part has an ABS | REL switch. ABS sets note lengths in real time (1 ms to 5 s), REL as 5% to 400% of the gap to the part's next note, and those notes ring over the different notes that follow. Parts saved before show neither side lit and play exactly as they did until one is tapped.
- OFF at the bottom of SHORT and of velocity MIN: notes on the bottom row don't play. Fills play through it.
- New sessions start on REL 50% and 100% (riff, stack), and ABS with SHORT at OFF and LONG at 125 ms (drum, kit): a drum gate column at the bottom is silent.
- Switching a part between ABS and REL converts its values, so the notes keep about the same length; OFF stays OFF.
- STACK grid: a cell you turn off while playing goes dark at once and is not played again by a hit landing as you lift.
- Every velocity slider has a small OFF zone at its foot, so the values sit slightly higher on the track.
- Fixed, app only: a key held when you press STOP and let go while stopped no longer counts as held at the next PLAY. (device check owed)
- Fixed: a note could hang on a lane playing only MIDI IN after you let go of the keys, while another lane kept playing. It now ends at that lane's next hit.
- Fixed: a drum could hang when a drum lane with RATCH on was switched to MELODIC (or a scene did it) at the moment a ratchet repeat sounded.
- GATE and VELOCITY: with SHORT or MIN at OFF, dragging the shaded range up lifts both sliders together; dragging the handle up still moves it alone.
- Settings, CLOCK: TOUCH MARKS (off until switched on) shows a ring under each finger and a trail behind a drag, for screen recordings.
- The scene sequencer (SEQ) is still hidden in release builds.

## 0.3.0 (15) — 2026-12-21, cut from `main`; a Release build installed on Paul's iPad Pro 11 the same day (not uploaded). Builds 13 (with SEQ in it) and 14 (without the REVERT bar), cut earlier the same day, went to the iPad only and are superseded.
- SCENES is now in release builds (until build 12 it was in development builds only): a new tab beside MUTE · RATCH · CC with sixteen slots —
  capture what is playing into a slot, tap a slot to load it (at once or on the next bar), REVERT to snap your edits back to the scene every 1, 2, 4 or 8 bars. A session saved
  by an older release build opens the same; one that holds scenes now shows and plays them. The scene sequencer (SEQ) stays in development builds:
  a release build has no SEQ tab, and a sequence saved in a session by a development build (or by build 13) is kept in the session but does not
  play. (device check owed: never run in a Release build on an iPad)
- SCENES: while a revert is counting (REVERT on, a scene playing, the host running), the REVERT button shows the same thin bar as the playing
  slot, filling toward the next revert line. (device check owed)
- Fixed: a chord grid set to ADVANCE or RESTART by RIFF now follows its lane even when nothing resets that lane; it used to stay on one chord. A session that had such a grid will start changing chords.
- Fixed: with HONOUR RESTARTS on and an ALL reset set, the chord shown in the header and on HARMONY is the one playing.
- Touching a drum or kit note selector (the field or ‹ ›) no longer sounds its note at the touch (build 12 added that); holding still plays it on
  every step, and stopped, a ‹ › tap or a scrub still sounds the new note once. (device check owed)
- Fixed: the VELOCITY and GATE sliders at their ends. With MIN at 1 and MAX at 127 (or GATE's shortest to longest) a touch did nothing; it now
  moves the slider. With one end at its limit, a drag toward that end moves the slider (dragging the other way still moves the whole range), and a
  tap inside the shaded range moves the slider when you lift. (device check owed)
- Fixed: a session restored by the host (AUM, Logic) plays its own lanes straight away. It used to play the lanes of an empty new session — or
  nothing — until the plug-in window was opened. The same for a preset chosen in the host's own preset menu and for a lane parameter the host
  automates (Play, Hits, Steps, Offset, Rate …) while the window is closed, and a saved solo now comes back with the session. A new instance
  whose window has never been opened now plays its starting session too. (device check owed)
- FILL: each lane has a second fill. The bar picker is two rows — row 1 lights bars for fill 1, row 2 for fill 2 — with the bar numbers between them;
  the tabs 1 and 2 at the left of the rows choose which fill the controls below edit — the edited one is the selected pill, with a clear outline around
  its row and the other row's bars drawn fainter — and tapping a bar also switches the controls to that bar's fill. A bar lit in both rows plays fill 1 on one pass of the loop and fill 2 on the next.
  Fill 2 starts as a copy of fill 1. On a DRUM lane each fill has its own lit drums, ORDER and LAND over the one shared pool. Older sessions and
  presets open with row 2 empty and sound the same. FILL now sits above LOOP at the right of the rows. (device check owed)
- Fixed: a crash (the plug-in went silent or closed) when a lane with a FILL set to ORDER SHUFFLE played a fill bar during a host count-in
  (a negative bar position), and another when a FILL had RUSH on with SPEED ×½. (device check owed)

## 0.3.0 (12) — 2026-12-16, cut from `release/0.3.0-12` (main + the 13-inch layout + the preset rename + the 41 presets); installed on Paul's iPad Pro 11 the same day: "It's all good"
- 41 new factory presets (28 melodic, 13 drum), each named for the control it shows off; the list is now 63. (device check owed: none has been heard)
- Presets are saved as `.fourfold` files; presets saved by earlier builds (`.8x8`) are still listed and load. A build older than 12 does not
  see presets saved by this one. (device check owed)
- Still always dark, with no APPEARANCE setting: the unfinished light mode is in Debug builds only
  (2026-12-16), so nothing about it reaches a release build. (device check owed)
- A new session's KIT pattern: lane 1 starts at 7 of 7 counted in MISSES (the kit drum on every rest), lane 2 at 3 of 7 in HITS. Saved
  sessions and presets are unchanged. (device check owed)
- Touching a drum or kit note selector (the field or ‹ ›) now sounds its note at once, running or stopped; holding still previews it on
  every step. (device check owed)
- Fix: with the % editor open on the KIT / STACK grid, the strip of four lane tiles now sits exactly on the grid (it was drawn
  8 pt right and down, leaving the box and covering the top row). (device check owed)
- 13-inch iPads: the page is about 15% larger, so the controls fill the screen instead of leaving gaps under them. 11-inch is unchanged.
  (device check owed)
- Fix: on the RATCH panel and the ALT tab, the bars no longer cut through the numbers. (device check owed)

## 0.3.0 (11) — cut 2026-12-14 from `release/0.3.0-11`, dark only (upload not recorded here)
- Fix: iPadOS could kill the plug-in while its host was suspended (a file lock held by the session tape).
- Fix: a host saving its session reads a safe copy of the plug-in's state, never the one being edited.
- Fix: the plug-in's page could run out of stack on older iPadOS (each lane tab and the RIFF rows
  now build separately).
- Fix: the page's live displays no longer share memory with the audio thread (removes an audio-thread
  allocation and a possible crash).
- MUTE panel: every played hit now gets its flash.
- Always dark; no APPEARANCE setting.

## 0.3.0 (10) — never uploaded, superseded by 11

## 0.3.0 (9) — uploaded 2026-12-13
- Not itemised; see the status log.
