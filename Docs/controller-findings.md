# FOURFOLD CONTROLLER, step 1: the findings (2026-12-24)

Ferry `Docs/ferry-controller.md`. Read on main `3e80925d` before anything was changed. Branch `feature/controller` starts there.
Files are in `Fourfold/Engine` unless named: AU = `FourfoldAudioUnit.swift`, FS = `FourfoldScenes.swift`, SL = `ScenesPanelLayout.swift`,
ROOT = `Shared/FourfoldRootView.swift`, PAGE = `UI/EuclideousPage.swift`, SV = `UI/ScenesPanelViews.swift`, VC = `AU/FourfoldViewController.swift`.
"Read" means read in the code, not run.

## The base: SCENES has no punch and no lane chips, in any branch

The ferry says to branch from the newest branch with SCENES punch and lane chips. There is none: `Docs/ferry-scenes-punch-plan.md:3` says
"Nothing is built", `Docs/pending-tasks.md` the same, and no code in any branch names them. Not there either: lane loads, EDIT, the "part"
look, lane ticks. So this branch starts from main. Steps 1 to 3 don't need them. **DECIDE (Paul), before step 4:** the grids with SCENES as it is
(punch then appears in both windows the day it is built, because it is one view), or punch first (16 to 20 hours by its own plan).

## Can one extension hold two plug-ins? (§1.6) In the simulator, yes

A throwaway app with one extension and two `AudioComponents` entries, one principal class, iPadOS 26.5:
- `AVAudioUnitComponentManager` lists both. Two players and a controller, loaded as a host does (out of process), have ONE process id, not the host's.
- The controller sees 2 players; 3 after a third is made; 2 after one is let go, 1.5 s later.
- `createAudioUnit(with:)` runs OFF the main thread, and each unit gets a principal object of its own.
- The view can be loaded before `createAudioUnit` has run (the controller's page was sized as a player's), so the page has to be chosen when the unit is there.
- `contextName`, set by the host, arrives in the extension. A key of our own in `fullState` comes back to the host with the rest.
- A second host app gets a second extension process: each controller counted only its own host's players (§6.6).

Not known from this: AUM, and anything on the iPad. The list of plug-ins a host shows may be an old one until it, or the iPad, is restarted.

## (c) Where a live session lives

The document, the sound and every landing are the audio unit's. The page keeps mirrors, the undo history and what fingers do.

| SCENES | State | Code | Page closed | Page never opened |
|---|---|---|---|---|
| Load on NOW and BAR, the queue | director in the unit, AU:548 | tap AU:961, prepared AU:488, swapped on the render thread, written down by the unit's own 30 Hz clock AU:837 | works, unless "paused" stuck (below) | works |
| RESTART / CARRY; NOW / BAR; REVERT's bars | document, FS:198-200 | read by the unit | works | works |
| REVERT | director, FS:580 | the unit's clock; the render thread decides last | works, unless stuck | works |
| Playing, edited, thumbnails | derived from the document, AU:480, SL:101, FS:241 | – | readable | readable |
| Queued | AU:830 | the view blinks its ring, SV:192 | readable | readable |
| Countdown | computed, FS:602, SL:168. REVERT's only: a queued scene has none | the view | computable from `kernelDiagnostics()` | same |
| Capture, 0.6 s, on filled slots too | document | **page only**, ROOT:1419. It writes down a landed scene and a lane's snap back to its lock first, then records the undo step | **no** | **no** |
| Undo, redo | **the page's model**, ROOT:1895, 50 steps, in memory | page | **no way to undo**; a load's step waits in the unit's log (AU:832, 32 at most) for the page | **none; the log is dropped when the page first opens**, ROOT:1361 |
| "A finger is down" (REVERT waits) | counted in the page, ROOT:1321, sent to the unit at every tick | page | cleared, ROOT:1217 | none |
| Random mode, lock mode, Compact ("paused") | view state in the page, told to the unit, AU:549 | page | **the last word stays**: nothing takes it back when the page goes (ROOT:1205), and the unit then refuses taps without a word (AU:963) and holds REVERT off | off |
| MELODIC / DRUM | each lane's mode in the document; lane 1 decides | – | readable; a scene load can change it | same |

Two traps for a capture with no page (read, not run): lanes a page has never opened can lack their restart chains, which only the page fills in
(ROOT:900), so the slot could read "edited" for good; and a capture that leaves no undo step is lost when an older step is undone (FS:327).

**Large (§4.4).** Undo and capture have to move into the unit: 46 places in the page record steps, from the page's own mirrors. About 3 to 4 hours
with its tests, in a commit of its own, before the grids. To be asked again after step 2.

## (a) The extension

- `Fourfold/AU/Info.plist` holds one entry: `aumi`, `Frfd`, `PBrt`, "Paul Barrett: Fourfold Euclidean Sequencer", version 65536. The plist is kept by hand (`project.yml:211`).
- Principal class `AudioUnitViewController` (VC:9). `createAudioUnit` never looks at the component it is asked for (VC:16): a second entry without a code change
  would give a host a whole Fourfold under the Controller's name.
- Order: the unit is made on the caller's thread, document and first snapshot included (AU:1199); then on main the unit composes its own sound (AU:1225) and the page is made and
  attached (VC:19, 38), whether or not a window is ever opened. If the view is loaded first it stays empty until then.
- Serving two needs: a branch on the subtype, a page chosen when the unit is there, an embedding that takes any page (`Shared/FourfoldHostEmbedding.swift`), a size asked for per page.
- A unit has no `deinit`. `deallocateRenderResources` stops its two timers (AU:1732). Page references are weak; the view controller holds the unit.

## (b) Shared by every instance in the process

- **The main thread:** per instance 30 Hz + 2 Hz timers once it is prepared for playing; per page another 30 Hz + 4 Hz and its drawing. Its stack is 1 MB; a page rebuild has used about 320 KB of it.
- **The restart-schedule memo** (`RestartSchedule.swift:1062`): 16 entries, sized for one instance. Several push each other out; a rebuild can take tens of milliseconds. Answers stay right.
- **Settings** (`UserDefaults`), the preset folder and list, the kit templates: one for all.
- **Debug only:** a stuck note stops the process on purpose (`Kernel.swift:209`), and with it every instance and any Controller.
- Per instance: 8 MiB for the pass ring and up to 8 MiB of tape.
- There is no list of live instances.

## (d) The SCENES view

`FourfoldScenesPanel` (SV:9) takes values and closures, no unit and no model. For an instance without a page: its state is `uiSceneTab()` plus `sceneQueued`, read again when `sceneRev` moves; the beat
comes from `kernelDiagnostics()`; a tap is `sceneTap`; the three settings are plain document edits. Missing: "paused" can't be read from outside (AU:549 is private), and capture (above).
Two WHOLE pages on one unit would fight (one-reader queues, live words written by the last), so the Controller must only read, tap and set. That touches none of it.

## (e) From a touch to the render that uses it

- **Scene on NOW:** the tap acts as the finger lifts. The scene is built on main at once (about 2 ms on the Mac) and lands 60 ms after the last rendered buffer's beat, to the sample. The 30 Hz clock is not in that road; it only writes the landing down afterwards.
- **HITS** (PAGE:714 → ROOT:436 → AU:67): undo step, mirror, document, then ONE turn of the main queue (AU:1154), a build, an atomic store; the render thread takes it at the start of its next buffer. No timer, no debounce. Heard from the lane's next step.
- **A riff cell:** the same road (ROOT:500). MONO travels in the composed chain, POLY in the document.
- For the Controller: scene loads are already the unit's own calls. HITS has a road without a page (host parameter 1001 + 100 × lane, AU:1306). A MONO riff cell has none yet.
- **A lane changed from outside empties an open page's undo history** at its next 4 Hz look (ROOT:1782) and can be written over by a page edit until then (ROOT:448). Scene loads are logged and are not affected. This is for the ferry that brings Euclid and riff.
- Nothing measures the time from an edit to the first render today.

## (f) What the host saves, and where the ID goes

- `fullState` is Apple's own dictionary plus one key, `com.paulbarrett.fourfold.document` (AU:1641). The getter can run on any thread and reads a locked copy. The setter reads that one key and nothing else (AU:1666).
- `fullStateForDocument` is not overridden, so it is the same. Presets of our own, scenes, undo and kit templates never pass through `fullState`. The app's `session.state` does: the app must not have an ID.
- So: a second key beside the document. Not in the document, where every replacement would have to carry it along. Builds 9 to 18 ignore an unknown key on load and drop it on save: a session that has been through one gets a new ID, and only the Controller's link is lost.
- A preset the HOST makes from `fullState` carries the ID. So an instance takes an ID from the host once only, the first time a session is given to it.
- Looking or using: a host that only looks at a plug-in never calls `allocateRenderResources`. The page is no sign, it is made for every unit.

## (g) (h) (i)

- **(g)** `contextName` is used nowhere in Fourfold. AUM puts an instance's place in it, "m1:1" for the first slot of the first MIDI strip (Paul, 25 December, from the readout).
- **(h)** SCENES is in every build since 21 December (`FourfoldScenes.swift:12`). SEQ is in none.
- **(i)** Compact is a page setting of dev builds, told to the unit as "paused". Closed in Compact, REVERT stays off; an instance never opened reads "not paused". "A finger down" reads no once the page is closed.

## Built: steps 3 to 5 (25 December)

**From the page to the audio unit** (§11.5): the three settings' writers (`sceneSetSwitch`, `sceneSetPlayheads`, `sceneSetRevert`), so that both windows use one; "a finger is down", counted per window and gone
with its window; "paused", readable. Not moved, on Paul's word of 25 December: capture and the undo history. So the Controller cannot capture (a long press there does nothing, and does not load either), and a scene it loads in an
instance whose window has never been opened leaves no undo step there. With that window open, or opened once since the session was loaded, the step is there. (AUM's guide says that it shows each plug-in's window once, hidden, as it loads a session. So in AUM the step should be there with the window never touched; to be seen on the iPad.)

**What a side is.** The view of Fourfold's own tab, told by the instance and reading it as it draws. Nothing of a scene is kept twice. Cost of one look: 0.3 ms in a debug build on the Mac, 0.04 in a Release one.

**Random mode, lock mode and Compact** (dev builds) dim the side and take its input, whether the instance's window is open or was closed in that mode. Nothing is refused without a sign any more; leaving the mode takes the
instance's own window, as before. The ferry names the first two; Compact is there because the instance itself refuses scenes in it.

**Frames** (§4.12, test 9). Side by side, or stacked where that would put a slot, NOW, BAR or another part of the row under 44 pt. The settings row is 30 tall as drawn and 44 to a finger. At the project's 18 page sizes and AUM's 760 × 480 one is
flagged: **300 × 700**, stacked, NOW and BAR 35 wide. In windows both low and narrow (under about 710 × 650) neither way has room for 44: there the nearer one is used, side by side at 640 × 480 (NOW and BAR 39 wide), where the ferry's text
would stack (slots 23 tall).

**The timings** (§5). TIME sends 100 of each edit down the page's own closures and 100 down the Controller's road, mixed, and takes the time from the call to the start of the first render that uses it (`FourfoldRenderTimes`, dev builds only).
HITS and riff go the way a host's parameter goes until the Controller has controls for them. From the simulator, debug build, the Mac under heavy load, so only the difference between the roads says anything (ms, median and worst):

| | page | Controller |
|---|---|---|
| scene on NOW, buffer 512 | 48.6 / 54.0 | 47.8 / 53.8 |
| HITS, 512 | 51.6 / 120.5 | 15.2 / 90.3 |
| riff cell, 512 | 49.7 / 114.7 | 13.7 / 70.6 |

A scene waits for its 60 ms by design on both. What is busy for HITS and riff is the main thread (another run, medians): the call 0.7 ms, then until the new snapshot is ready 56 ms from the page and 13 from the Controller, then 5 ms to the
next buffer. The page draws itself anew before the queue's next turn, and the edit waits for that turn; nothing in the Controller's road does. TIME shows the same three parts. **The iPad's table is owed** (§5.3).

**The dev readout** stands under the instances in either menu: the scenes left it no room in the window, and the window is now the same in every build.

## Built: RIFF, STACK and KIT (25 December, Paul: "add riff, stack, kit tabs to controller")

**Whose they are.** The grids are 1,500 lines of Fourfold's page, tied to its state. Neither a copy nor a second page on the same instance would do (section (d): one-reader queues, live words written by the last). So the page's state now belongs to the instance, and any window can show it:
the Controller's grid IS the instance's page, drawing one panel. That settles finding (e)'s warning too: an edit from here is one of the page's own, with its undo step, and no page finds itself out of step with its document.

**The tabs** are SCENES · RIFF · STACK, in a DRUM session SCENES · KIT, in the place of the page's own row and 44 to a finger. They go with their instance when the sides swap. The window opens on SCENES and keeps its tabs while the plug-in is loaded; like the page's own they are not saved. Not there:
VEL/GATE, and the menu a long press on the page's RIFF tab opens.

**What changes in Fourfold without a Controller:** nothing it plays, saves or shows. The page's state is kept by the audio unit instead of the view, and a page counts the windows it is in: one.

**Frames.** The tabs take 36 pt of a side's height from the slots: at 760 × 480 these are 80 × 73, at 480 × 760 (stacked) 104 × 49. **300 × 700** is still the one host size that is flagged (NOW and BAR 35 wide, slots 42 tall). A grid's cells are what the page's own rule makes of the space: RIFF 60 × 60 and STACK
124 × 69 at 1190 × 726, 33 × 33 and 70 × 38 at 760 × 480 (on an 11-inch page RIFF is 31 × 22). In a tall window the sides stand side by side by the ferry's rule, so the grids are narrow there: RIFF 37 × 37 at 834 × 1210. The cells' names keep the page's size, 11 pt at most.

**Cost** (Release, simulator, the share of the main thread while everything plays): both sides on SCENES 9 %, one on RIFF 26, both 28, both on STACK 36, both on RIFF with one Fourfold's own window open about 50.
A Fourfold whose window is closed is not drawn for the grid beside it, and since the same day a page that is away draws nothing at all. On main its lane strips and some other lights went on: 17 % of the main thread, and in a host that hides the view instead of taking it away 85 % of it spent WAITING, because drawing
into a layer nobody shows waits for pictures to be taken that nobody takes. All Fourfolds and the Controller share that thread, so the Controller beside a closed Fourfold ran at about four frames a second (measured with the real extension under a host of its own).

## Built: capture, undo, EUCLID and VEL/GATE (26 December, Paul: "I'd like to continue development on this")

**Capture, ↶ and ↷.** A long press on a slot captures there, as on the instance's own tab. Beside each selector stand the instance's own ↶ and ↷, 44 each; they take their place from the selector, which §3.1 has as wide as its side. What leaves an undo step is asked of the
instance's page (`FourfoldRootView.ask`): its own functions on its one state, with nothing mounted or drawn. If no window shows the page it first takes up its document, as it does when its window opens, and gives the lanes their restart chains (the trap of finding (c)). So a scene
loaded from the Controller is an undo step now even in an instance whose window has never been open, and what ↶ brings back is what played just before the scene, also when the host has moved parameters behind a closed window. The large move of section (c), "46 places in the page
record steps", was not needed: the page's state belongs to the instance since the 25th.

**EUCLID** shows the lanes themselves: the page's own strips with all their gestures (a tap on a step, a stroke up or down for HITS, sideways for OFFSET, a pinch for STEPS, PLAY RIFF and PLAY STACK, held: that part alone), each beside its number and what it plays, "7/16"; and one
lane's EUCLID card, HITS to LET RING. Where there is room the card stands under the four strips. Where there isn't, as in the 760 × 480 the extension asks a host for, the strips have the space until a number is tapped; then that lane's strip and card stand beside the numbers, which stay where
they are: one tap goes to another lane, and the lit number brings the four strips back. The lane is remembered per side, like the tab. The strips are narrower there than any card's: 16 steps are 10.5 apart, and a DRUM lane's pitch number is 16 wide. So a number shows only where it has room,
and is a small bar otherwise, as a melodic lane's chip is on narrow steps (`drumNumbersNeedRoom`; the page's own strips are as they were).

**VEL/GATE** is the third grid of the page's panel, with nothing of its own.

**The tabs** are SCENES · EUCLID · RIFF · STACK · VEL/GATE, in a DRUM session SCENES · EUCLID · KIT · VEL/GATE, in the order the page has them. Five don't fit in equal parts beside the axis at 760 × 480: there each is as wide as its word asks, none under 44; in a narrower window VEL/GATE reads VEL.

**Frames.** The four strips and the card stand together from about 900 × 600 up (card 416 × 253 there, 561 × 283 at 1190 × 726), and in every window as tall as an iPad on end. At 760 × 480 the rows are 68 tall, a lane's card 295 × 268 beside the numbers, with "1/16" and "1/32" a tenth
smaller than the page draws them. Flagged, of the project's sizes: **300 × 700** (as before; the tabs are 41 wide too, and the lane's card is drawn at 72 %), **640 × 480** (NOW and BAR 39 wide as before; the card at 81 %, VEL/GATE reads VEL) and **480 × 760** (the card at 92 %: the side is too low for it).

**What they cost** (`run.sh --grids`, Release, simulator, everything playing, both sides on the same tab): SCENES 9 % of the main thread, VEL/GATE 23, RIFF 28, STACK 36, EUCLID 43. EUCLID is eight running strips, as two open Fourfold windows have; if anything stutters on the iPad, it is there.

**The adversarial review** (two reviewers, before anything was built on the tabs; each finding was checked in the code). Fixed the same day:
1. A session opened again in a host that is still running: the new instances came while the old ones still had their IDs, and got new ones; a moment later both sides read "–", and the next save kept it so. Now an ID goes to the instance it was brought to as soon as its holder is let go
   (within a minute), or at once if that had only just been stopped. One that is merely stopped keeps its ID and its place from a copy; and if one that had just been stopped comes back all the same, its ID was only lent, and is its own again (a host that renders a track with another
   instance, two sessions made from one and played in turn, everything stopped to make a copy). `FourfoldInstanceList`; `two-plugins.sh` opens a session again with the real extension.
2. A side that had filled itself while a session was opening could be left with an ID that nobody would ever have.
3. A window that closed let go of what a finger held in ANOTHER window on the same instance, and two windows overwrote each other's holds. Each view counts by itself now (`FourfoldHolds`), and the Controller's sides let go as their window leaves, whether or not SwiftUI updates them.
4. Looking at a grid switched KEEP PLAYING on in an instance whose own window had never been open (§3.7). Only its own window does that.
5. A page put away on OUT, RATCH, CC or ANSWER had parts of it drawn again, unseen, by a grid of it on the Controller. (Followed in the code. In the test app it costs too little to measure.)
6. A finger on a ribbon, or on a cell to hear it alone, held REVERT off here and not on the page. Now neither does.
7. In random or lock mode the grids of the side took touches though the page's own didn't; and nothing says any more to VoiceOver that a dimmed side can be used.
8. Smaller: a name was read while its host could be changing it; MELODIC could stand over a DRUM session after a quick stop and start; two long names lost the numbers that told them apart (now they lose their middle); a capture could land in the instance that had come to the side during the press;
   a session that could not be opened could be written over from here before its own window had said so.
Left as it is: while a ribbon is held on the Controller, the arrows in the instance's own window walk on as if it weren't.

## Built: the lanes' other tabs (26 December, Paul: "Yes please" to "the lanes' other tabs … next")

**LANES** is what the tab EUCLID was: the four strips beside their numbers, and one lane's card, now under the page's own lane tabs: POOL · EUCLID · RIFF · STACK · VELOCITY · GATE · RESETS · FILL · ALT, in a DRUM session POOL · EUCLID · KIT · VELOCITY · GATE · RATCH · RESETS · FILL. RIFF and STACK are
the lane's own cards, as on the page; the side's tabs of those names are the grids. A side opens on EUCLID and keeps its lane and that lane's tab, as it keeps its own; they go with their instance when the sides swap. In a session of the other mode a side shows the same tab under its name there, RIFF
as KIT, and EUCLID where that mode has none (ALT, RATCH).

**The cards** are the page's, drawn by its own views as the Mini draws them (`phoneLaneBody`), so what they do is what they do there, undo and all. What a card opens over the page on Fourfold's own window (RANKS, ORDER · VOICES · SPREAD, FILL's POOL) stands over the card here and nowhere else; a tap
beside it closes it. RESETS has the ALL row at its foot, always. Nothing scrolls that doesn't on the page.

**Frames.** None of them depends on the tab: a tap on another moves nothing but the card's inside. The tabs are in one row where every name has room beside its neighbours with 44 to each (from 462 wide, MELODIC; 415, DRUM), in two rows where not, in three in the narrowest windows; a row is 35 tall and
44 and 43 to a finger. RIFF's card needs 348 in width and STACK's 226 in height, so a card is laid out in no less than that and drawn into what there is; EUCLID does with 290 × 216.

| window | what a side shows | EUCLID | the other cards |
|---|---|---|---|
| 1190 × 726, a whole 11-inch screen, and from 1024 × 768 up | four strips, the tabs in one row, the card | 1 | 1 (RESETS from 0.9) |
| 900 × 600 | four strips; or one, the tabs in two rows, the card | 1 | 1 |
| 760 × 480, what the extension asks a host for | the same | 1 | 0.85 (RESETS 0.81) |
| 834 × 1210, on end | four strips, two rows, the card | 1 | 1 |
| 480 × 760, one side over the other | four strips; or two rows and the card, **without the lane's strip** | 0.82 | 0.79 (RESETS 0.66) |
| 640 × 480 | four strips; or one, three rows, the card | 0.81 | 0.68 |
| 300 × 700 | four strips; or three rows and the card, without the strip | 0.51 | 0.49 |

The last three are flagged. (Fourfold's own page is drawn at 0.64, 0.58, 0.54 and 0.36 in windows of 760, 480, 640 and 300.) A lane's strip is left out only where the card would be under three quarters of its size with it and is larger without: its number says what it plays, "7/16", and the lit one brings the
four strips back.

**What they cost** (`run.sh --grids`, Release, simulator, everything playing, both sides alike): the four strips alone 40 % of the main thread, with a lane's card open under them 37 to 43 %, whichever tab it is on. (SCENES 8, VEL/GATE 22, RIFF 27, STACK 34 in the same run.)

**The adversarial review.** By Paul's rule, one reviewer read the code of the morning before this was built on it. Nine findings, each followed in the code before anything was changed; all are put right:
1. A session that can't be opened, arriving while the Controller shows that instance's lanes: the side went on taking touches until something else drew it again, and the first one ended the hold on the original. And opened beside a part of its page, the instance's own window never said that there was
   something to say.
2. A stroke over VEL/GATE wrote all eight columns as they were when it began: over a scene that landed under it, or over what another window had painted since. (Fourfold's own page too.) It sets the column under the finger now, in the grid as it is.
3. Two hands on two lanes at once, on one page or in two windows, made every movement an undo step, and a second of that emptied the history. (Fourfold's own page too.) Two hands are two steps now.
4. A STACK cell held while a scene turned its lane to DRUM stayed the lane's only cell. (Fourfold's own page too.)
5. A strip taken away under a finger, because another finger opened another lane, left a locked lane held, and the next stroke on it began from the old one's values.
6. Another tab of the side left what was open in a grid or a card as it was: the chance editor, the STEPS picker.
7. KEEP PLAYING stayed off when an instance's window was opened for the first time beside a part of its page.
8. TEST held in two windows at once: the first lane's could stay on with no finger on it.
9. What only the whole page did, and the new tabs need: POOL's notes and RATCH's steps moving, the pop-ups, what an undo or a landing closes, RATCH's marks on the strip, the ALL row.

## Built: OUT, RATCH and CC (26 December, Paul: "Yes to all of that", to "add them to the Controller next, together in one new tab on each side")

**OUT** is a side's sixth tab: what the page's lower-right panel has beside its SCENES, which are a side's first tab. Under the panel's own tabs, OUT · RATCH · CC, stands the one that shows, drawn by the page's own view of it: OUT's grid of outputs by lanes, RATCH's four cards, CC's four rows, and
what each opens over itself (an output's ratchet settings, a CC slot's page). An edit there is one of the page's own, with its undo step. A side's OUT opens on OUT and keeps its tab, which goes with the instance when the sides swap. In a DRUM session RATCH is there only while an output's ratchet is on,
as in the page's panel: a DRUM session ratchets on its lanes (LANES, RATCH).

**What closes.** Leaving CC closes a slot's page and leaves RATCH's settings open, both as on the page; another tab of the side closes whatever is open.

**Frames.** The panel's tabs are one row across the side, 35 tall and 44 to a finger, in the look of the lanes' own. The body under them is laid out in no less than the page gives it at its own size, 365 × 279, and drawn into what there is: smaller in a small side, and in a large one larger, by a fifth
at the most, which is as far as the page itself goes on a 13-inch screen (`EuclideousScaleToFit.growMax`). A taller side gives it more height, up to 350, and RATCH's four cards share that height, as on a page on end.

| window | the body is laid out in | drawn at | in |
|---|---|---|---|
| 1190 × 726, a whole 11-inch screen | 468 × 350 | 1.2 | 561 × 420 |
| 900 × 600 | 365 × 350 | 1.14 | 416 × 399 |
| 760 × 480, what the extension asks a host for | 365 × 327 | 0.95 | 346 × 310 |
| 834 × 1210, on end (768 × 1024: 0.96; 744 × 1133: 0.93) | 365 × 350 | 1.05 | 383 × 368 |
| 480 × 760, one side over the other | 568 × 279 | 0.77 | 440 × 216 |
| 640 × 480 | 365 × 395 | 0.78 | 286 × 310 |
| 300 × 700 | 390 × 279 | 0.67 | 260 × 186 |

The last three are flagged, as they are for LANES. Up to about 900 × 600 the body reaches the card's foot. In a larger window it does not: a whole 11-inch screen leaves 136 of the card's 556 empty under it, and a window on end most of the card. (LANES' card does the same from a 13-inch screen up.)

**Six tabs.** In the 760 × 480 a host is asked for, six tabs have 44 each only with VEL/GATE as VEL; a DRUM session's five have room for the whole name. At 640 wide six are under 44 (flagged): SCENES, LANES and STACK as wide as their words, RIFF, VEL and OUT 34.

**Each view by itself.** OUT's names and RATCH's steps move by themselves, not through the page's body, and the page kept one set of each for its one window. Each view of a page has its own now (`FourfoldPagePlace`), as the lane tabs' lights have since the morning: they move for the views that are on screen, and
a page that is away is told nothing, so nothing draws it. A finger on an OUT button darkens it at once in the view it is in, and in no other.

**What it costs** (`run.sh --grids`, Release, simulator, everything playing, both sides alike): OUT 18 % of the main thread, RATCH 27, CC 17. (In the same run: SCENES 9, VEL/GATE 20, RIFF 28, STACK 33, LANES 40.)

**The adversarial review.** By Paul's rule one reviewer read the code this is built on before the checks: the morning's LANES code, the page's OUT, RATCH and CC, which a second window shows now for the first time, and the new change. Each finding was followed in the code, and tried where it could be.
1. **A drag on a value cell of RATCH (STEPS, HITS, OFFSET, CHANCE, RESTART; an output's, and a DRUM lane's on its RATCH tab) wrote the whole ratchet as it was when the drag began**, with its one value moved. So a scene that landed under the finger came back as the scene before it at the finger's next
   move, and a tap in another window, or a second finger on the cell beside it, was taken back. (Fourfold's own page too, and in 1.1.0: the same kind as the morning's stroke over VEL/GATE.) The cell's own value goes into the ratchet as it is now, and the drag counts on from that; alone on its ratchet a
   drag writes what it always wrote (`EmitterRatchetCellDrag`, `EmitterRatchetTests.testACellDragLeavesWhatElseHasChanged`).
2. **A drag along a bar of a CC slot's page (HIGH, LOW, HOLD, RAMP, PASSES) opened no undo step.** It went back together with whatever had been done before it, and as the first thing done in a session that a host had just opened it could not be taken back at all (`EuclideousCheckpoint` takes a step only when one is asked for). (Fourfold's own page, and in 1.1.0. The two tests of that page in `FourfoldTapTests`
   are stale, so nothing had tried it; `FourfoldUndoAuditTests.testCC_EditsAreStepsAndUndoRedoRetraceThem` failed on it and passes now.)
3. **BEND, DEPTH and the CC bars kept a drag's start when the system took the touch away** (Control Center, a window closing under the finger: more likely now that a second window shows them). The next drag began from the old value, so the value jumped, and it had no undo step. (Fourfold's own page too.)
4. In the new change: a tap on OUT while it stood in for a RATCH that a DRUM session doesn't show did not count as a choice of OUT, so the side went to RATCH by itself when that came back.
5. Unfounded: the reviewer thought a dimmed side (random or lock mode, a session that can't be opened) would still take touches on OUT's grid and the lanes' strips, which handle their touches themselves. It takes none, on iPadOS 17.5 and 26.5 (`testADimmedSideTakesNoTouch`, written for it and passed without any change).
Left as they are (`Docs/pending-tasks.md`): two drags at once on one page, two fingers or a hand in each of two windows, share one undo checkpoint, so a step can hold the end of one with the other; and which window looks at the engine for all still depends on a hidden page hearing that it is hidden, which only AUM can
show (the device-debt list has had the check since the 25th).

**On iPadOS 17.5** (everything else ran on 26.5): five of the new finger tests, all pass, and the CC bars' undo test. Two things of Fourfold's own page showed there that main has too and that were not changed (`Docs/pending-tasks.md`): a drag on a ratchet's value cell does nothing, which is a DECIDE, and on the smallest test
stage the page's own RATCH and CC tabs take a tap only near their top.

## Where the ferry and the code differ

1. No punch, lane chips, lane loads, EDIT, part look or lane ticks (above). 4.3 has nothing to hide, and 4.6 to 4.9 and tests 6 to 8 wait for them.
2. Capture works on filled slots too, on the tab and on the Controller.
3. Only REVERT has a countdown.
4. `feature/out-grid` is on main. No branch is called `fix/live-displays`.
5. The KIT tab's drop-down is not a component but part of the page (PAGE:10789). To be lifted out unchanged for step 3.
6. The settings row is 30 pt tall as built, under 44.

## Conflicts

`fix/load-silent-lane` (finished 25 December, waits for Paul) changes AU, ROOT and the harness in the same places, a few lines each: what to keep is in `Docs/pending-tasks.md`. `feature/drum-ratch-lanes` and `fix/out-grid-review` don't. The note feed is not touched here. Of the bottom-right tabs, since OUT on the Controller (26 December): the names and the off-watch of OUT's grid and RATCH's steps are each view's own (`OutGridNames`, `FourfoldPagePlace`); their views, their taps and what they write are as they were.
