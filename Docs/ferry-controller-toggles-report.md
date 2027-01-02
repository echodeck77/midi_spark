# REPORT: EMITTER TOGGLES ON THE CONTROLLER (four decks, step 1)

On `Docs/ferry-controller-toggles.md`, 2027-01-02. Branch `feature/controller-toggles`, from main `19eadd5e` (Build 1.2.0 (31)). Merged into main the same day on Paul's word, with one rule changed (3.6: what a side leaves out stays out); the Controller is switched off there, so nothing is shipped. The checks of the merge are in the status log. No released or submitted build was touched.

## 1. Test 1, the line and FEEL

**With no Controller nothing changed: no difference at all.** Every factory preset and every kept session, played for four bars on its own and again with another of them landing as a scene on bar 3, gives the output captured on the branch point, message for message, at buffers of 64, 256 and 1024 (`EmitterTogglesUnchangedTests`, pins in `Scripts/fourfold-harness/as-saved-toggles/pins.txt`, captured before the first engine edit; the engine's Router at 120 BPM, 48 kHz, 4/4). With a Controller that has the instance and all four in, a cue taken back among them, every second one of these documents sends what it sends without (`EmitterTogglesTests`). The golden files are unmodified and identical, with octaves kept too.

- **2.3, how far before the line: 1 ms.**
- **2.4, FEEL and NUDGE.** A note coming in can sound before the line by its own shift, and never by more than one buffer: measured at 120 BPM, 64 samples at a buffer of 64, 256 at 256, 512 at 1024 (where that line fell in the middle of the buffer; the most is one buffer). Ended only 1 ms before the line, the outgoing note WOULD have cut it at the same pitch on a shared channel. So the Controller looks up how early the incoming instances can play and puts that in the word of the outgoing ones, which end their notes that much sooner. With no shift coming in it is 1 ms.

## 2. The pictures and the windows that flagged

In `Docs/controller-toggles/`: `dark-looks.png`, `light-looks.png`, `fourfold-out-light.png`, and one for each smaller window (`window-760s`, `l` and `o` are SCENES, LANES and OUT).

**Light mode (4.11), what I used.** In: the lane's fill; letter, mark and lights in value, `#15171C`, the lights at 30 % until a hit. Out: control, `#FFFFFF`, with its lip; letter and mark in label, `#3F444D`; lights in the lane's fill, its ink on a hit. Nothing routed: card, `#EBEDF0`, no lip, key, `#626873`. Cued: a border in sounding, `#15171C`. No instance: the lot at 32 %.

Nothing but the card gave way: it starts 52 lower in every window. A toggle is never under 44 in any size a host gives.

| Window | What flags |
|---|---|
| 1190 × 726 | nothing. Lane rows on LANES 44 tall (68 before), scene slots 134 × 121, riff cells 60 × 58 |
| 760 × 480, side by side | LANES: the lane's own row above its card is gone, the card at 0.85. OUT at 0.92 (0.95 before) |
| 700 × 900 and 600 × 900, stacked | LANES: the card at 0.79 |
| 500 × 900, stacked | LANES |
| 480 × 760, stacked | the smallest stacked one: scene slots 36 tall, their drawings small; LANES 0.56, OUT 0.59 |
| 640 × 480 | the settings row, the tabs, LANES and the panel, as before the toggles |
| 300 × 700 | many, as before |

Lanes at 480 × 760 is the one I would call too small to work with. Paul's to say.

## 3. A host that loads the Controller last (3.5)

The Fourfolds start with every emitter in and sound so until the Controller's session arrives; then what was saved as out goes out at once. Loaded first, they are out from the first buffer. The first can only be cured by Fourfold saving something itself, which the ferry rules out.

**A session of this build in 1.2.0:** it opens with the same instances on the same sides, ignores the new keys, and drops them when saved again. With all four in, this build writes exactly what 1.2.0 wrote.

## 4a. THE iPAD TABLE, for Paul (§8, about half an hour)

It needs a development build on the iPad: the measuring rows aren't in a released one. Use a throwaway AUM session. In AUM: four Fourfolds with busy sessions, each into a synth, and one Controller. Host playing throughout.

**A. Timings (20 minutes).** In the Controller, tap either selector: under the instances is TIME. Run it in each case and note the median and the worst.

| Buffer | Only the Controller open | Controller and both Fourfolds open | The same, both sides busy |
|---|---|---|---|
| 256 | | | |
| 1024 | | | |

Good: the median no more than 2 ms slower through the Controller than by the page's own button, the worst no more than 8 ms.

**B. The lights (10 minutes).** Same menu: LIGHTS turns them on and off; BUSY waits 3 seconds, then measures the interface for 10. Close the menu as soon as you have tapped BUSY. Read AUM's DSP figure at the same time.

| Both sides on | Lights | BUSY median | BUSY worst second | AUM DSP |
|---|---|---|---|---|
| SCENES | on | | | |
| SCENES | off | | | |
| LANES | on | | | |
| LANES | off | | | |

If "on" costs clearly more than "off", the lights go. If table A is bad, step 2 waits for it. All figures are also written to `controller-times.txt`; a photo of the tables is enough.

## 4b. PAUL'S CHECK, in AUM (§9)

1. Two melodic Fourfolds on two synths, one on each side of the Controller, playing. In the same bar, tap a lit letter on the left and an unlit one on the right (put it out first). Both blink, then **swap on the bar with no gap**.
2. The same with both Fourfolds into one synth on one channel: **nothing cut short after the bar, nothing left hanging**.
3. Hold a long chord on one output and tap its letter: it **stops at the bar**; only the synth's own release rings on.
4. A drum Fourfold with its whole kit on A: put A out, then **one tap brings in the kit**.
5. With a letter out, change scene on that side: **it stays out**.
6. With a letter out, remove the Controller: **no sound appears**. Open that Fourfold's OUT, tap the grey letter's M: it **comes back, and M stays unlit**.
7. Put a letter out, save, force-quit AUM, reopen: **the same letters are out**.
8. Open a few of your own saved sessions with no Controller: **they sound as they did**.

## 5. Where the text and the code differ, and how I read it

- **The word names what is OUT**, where 2.1 says "open". The same information; empty then means "nothing out", which is the state with no Controller.
- **`claude/ferry-controller-step-1.md` isn't in the repo.** Its 5.2 and 5.3 are `Docs/ferry-controller.md` §5.2 and §5.3; I used those.
- **1.2 against 3.6.** "An instance put on a side starts with all four in" and "emitters that are out stay out until the transport stops" meet when an instance is chosen again while still out: it keeps what is out, so that nothing jumps.
- **3.6, changed by Paul (2 January 2027: "Don't keep the output rule. I want to prepare two fourfolds").** When a side chooses another instance, what is out on the first stays out, playing or stopped and over every stop, while that Controller is loaded. A tap on its M, or choosing it again, brings it in. When the Controller itself goes 3.6 stands: at the next stop, or at once if stopped.
- **A stop with the Controller still there** leaves what is out, out.
- **3.5** saves what has landed, not what waits. A session opened again in the same host while the old one is still loaded gets a new ID for a moment: the Controller keeps what was out and brings it over when the instance has its ID back. Until then all its outputs are in.
- **A jump (3.3)** is a move of more than two buffers. A clock put right by less, or a buffer left out, isn't one: the cue waits for its line.
- **5.3, an output left out that is also muted:** one tap on its M lets it in and unmutes it.
- **PANIC and ALL NOTES OFF** still go to an output that is out.
- **A reel loop** isn't heard on an output that is out either, and changes side on the same line; the loop's own CCs still go.
- **4.4, 4.6, 4.10.** With no instance a side shows 4.6's look with its letters, at 32 %.
- **4.7.** "The built flare" is the curve of OUT's output letters (up in 50 ms, out in 220). A light follows either half of its lane. A solo only held by a finger doesn't flatten a light; a latched one does.
- **4.1.** The gap is 7 where a side is 470 or wider, 6 below.
- **4.12.** The order puts the toggles after the selector, so ↶ and ↷ now come after them.
- **5.1.** An output that is out also stands still on OUT: its cells don't flash.
- **Found, older, left alone:** two overlapping ratchet strikes of one key may end at each other's time.

- **Fixed on the way, mine:** the row kept a Fourfold alive after its host had removed it, for as long as the Controller showed it. Found by the harness's grid check.

## 6. What ran

On the reviewed code, rebased onto main `c85d83b6` (2 January, afternoon):

- **Xcode's full suite:** 4,228 passed, 9 skipped, 0 failed.
- **Golden:** identical, octaves kept too (139 lines each). **`--alloc`** (Release): 0 over 118 documents. **`--instances`** 50, **`--grids`** 76, **`--history`** 61: all pass.
- **The Controller's finger tests:** 27 of 27, in one run, on an iPad Pro 11 with iPadOS 26.5; two of them are this ferry's.
- **Type-checked for iOS 15:** Fourfold and both Minis.
- **Not run since the review:** the Minis' finger tests (before it, on `61b2ca56`: Mini Melodic 21 passed, 1 skipped; Mini Drums 17 passed, 4 skipped, and `testLoad` only on the iPhone 17 Pro, as the keyboard never shows on the iPhone 17 simulator). VoiceOver by ear. Nothing has been checked by eye or ear on a device; EchoPad has the build of `61b2ca56`, from before the review.

## 7. The adversarial review (2 January, afterwards)

Three reviewers, on the engine, the state and the tests. No stuck note was found. **Found and mended. 1 to 8 each have a unit test that fails without the cure:**

1. **Serious: a session opened again with the old one still loaded came up with everything in, and the next save lost what was out.**
2. An output with a CC, brought in where the line fell exactly on a buffer's edge, had its first ramp wiped: the filter stood at HIGH for a beat.
3. A reel loop changed side up to a buffer off the line: a downbeat too many, or one missing.
4. A CC slot switched off and on while its output was out sent a LOW over the next hit's value.
5. A scene that mutes an output going out on the same line sent LOW on the line.
6. A clock put right by a hair, or one buffer left out, counted as a jump and landed the cue in mid-bar.
7. Two outputs of ONE Fourfold swapped into one synth: an early drum could be cut.
8. A cue that had landed by a loop could be taken back by a tap on the other side within some 30 ms.
9. M needed two taps on an output left out that was muted too; VoiceOver never said that an output is out, and could act on old knowledge once the Controller was gone. (The M is covered by a finger test; the two VoiceOver points have no test.)

**The tests.** They excused any note missing for 85 ms after the line; no test heard a cue on the real audio unit; no late note ever crossed the line in them. 14 faults were put into a copy on purpose, and each is caught now.

**Left alone:** a Controller removed while a Fourfold runs on its own clock, the host stopped, lets its outputs in. With buffers of 3,000 samples and more at 199 BPM, 2 of 512 documents end one note at a slightly wrong time. Not tested: Compact's 5.3, VoiceOver's order, and solos of a lane or part under test 3.

**For Paul:** outputs put out while stopped come back in at once when that side chooses another instance. That is 3.6 to the letter, but it means that outs can't be prepared on one Fourfold and then another from the same side.

**Existing tests changed, and why:** `FourfoldControllerTests` (the frames' expected numbers: the card is 52 lower; the toggles are in the sweep); `HardeningCorpus.box`, a helper, can take a session load's stamp. The Controller's UI-test stage gives it 52 more height, so its tests see the page they saw before; the memory audit has two documents more.

**The branch's last commit:** the one that holds this text (`git log -1 origin/feature/controller-toggles`); its hash is in the reply.

