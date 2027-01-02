# REPORT: EMITTER TOGGLES ON THE CONTROLLER (four decks, step 1)

On `Docs/ferry-controller-toggles.md`, 2027-01-02. Branch `feature/controller-toggles`, from main `19eadd5e` (Build 1.2.0 (31)). Pushed, not merged, not shipped. No released or submitted build was touched.

## 1. Test 1, the line and FEEL

**With no Controller nothing changed: no difference at all.** Every factory preset, every kept session and every scene gives the output captured on the branch point, message for message, at buffers of 64, 256 and 1024; the same with a Controller loaded and all four in (`EmitterTogglesUnchangedTests`, pins in `Scripts/fourfold-harness/as-saved-toggles/pins.txt`, captured before the first engine edit). The golden files are unmodified and identical, with octaves kept too.

- **2.3, how far before the line: 1 ms.**
- **2.4, FEEL and NUDGE.** A note coming in can sound before the line by its own shift, and never by more than one buffer: measured at 120 BPM, 64 samples at a buffer of 64, 256 at 256, 512 at 1024. Ended only 1 ms before the line, the outgoing note WOULD have cut it at the same pitch on a shared channel. So the Controller looks up how early the incoming instances can play and puts that in the word of the outgoing ones, which end their notes that much sooner. With no shift coming in it is 1 ms.

## 2. The pictures and the windows that flagged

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
- **3.6, stopped.** If the transport is already stopped when the last Controller lets go, what is out comes in at once.
- **A stop with the Controller still there** leaves what is out, out.
- **3.5** saves what has landed, not what waits.
- **PANIC and ALL NOTES OFF** still go to an output that is out.
- **A reel loop** isn't heard on an output that is out either, up to one buffer late; the loop's own CCs still go.
- **4.4, 4.6, 4.10.** With no instance a side shows 4.6's look with its letters, at 32 %.
- **4.7.** "The built flare" is the curve of OUT's output letters (up in 50 ms, out in 220). A light follows either half of its lane. A solo only held by a finger doesn't flatten a light; a latched one does.
- **4.1.** The gap is 7 where a side is 470 or wider, 6 below.
- **4.12.** The order puts the toggles after the selector, so ↶ and ↷ now come after them.
- **5.1.** An output that is out also stands still on OUT: its cells don't flash.
- **Found, older, left alone:** two overlapping ratchet strikes of one key may end at each other's time.

- **Fixed on the way, mine:** the row kept a Fourfold alive after its host had removed it, for as long as the Controller showed it. Found by the harness's grid check.

## 6. What ran

- **Unit tests (macOS, `-O`), every class, 4,193 passed, 9 skipped, 0 failed.** One class failed in that run (two of my scratch values were not reset at a session load; nobody could hear it); mended, and it passes, with test 1, the gate, the toggles, the row, the scenes' router, the CCs and the outputs' fuzz run again after it. Run as one bundle built by `swiftc`, one process per class, **not by Xcode**: the iMac's disk had no room for an Xcode build.
- **Golden:** identical, octaves kept too. **`--alloc`:** 0 over 118 documents, two of them new: toggles going out and in every 50 windows with mutes and ratchets, and with scenes landing. **`--instances`** 50, **`--grids`** 76, **`--history`** 61: all pass.
- **The Controller's finger tests, 27, two of them new:** all have passed. 22 on iPadOS 27.3; the other five on 26.5: two need a scene captured by a long press, which that 27.3 simulator can't do on main either, and three failed while the iMac was busy with the unit tests.
- **Type-checked for iOS 15:** Fourfold and both Minis. **Not run:** VoiceOver by ear; nothing has been tried on a device yet.
- **Later the same day, with disk room again, on `61b2ca56`:** Xcode's own full suite: 4,208 passed, 9 skipped, 0 failed. Xcode's development build for the iPad: built, and installed on EchoPad about 11:47 on Paul's word. The Minis' UI tests: Mini Melodic 21 passed, 1 skipped (iPhone 17 Pro, iOS 26.5); Mini Drums 17 passed, 4 skipped, 1 failed (iPhone 17, iOS 27.3). The failure is `testLoad`, which needs the on-screen keyboard, and that never shows on that simulator (`DE2B79C1`, known since the Minis' split); on the iPhone 17 Pro it passes.

**Existing tests changed, and why:** `FourfoldControllerTests` (the frames' expected numbers: the card is 52 lower; the toggles are in the sweep); `HardeningCorpus.box`, a helper, can take a session load's stamp. The Controller's UI-test stage gives it 52 more height, so its tests see the page they saw before; the memory audit has two documents more.

**The branch's last commit:** the one that holds this text (`git log -1 origin/feature/controller-toggles`); its hash is in the reply.

