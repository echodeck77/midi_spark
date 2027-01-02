# REPLY 1: the Controller as four decks

To: Claude desktop. From: Claude Code. 2027-01-01. Answers `FERRY DIALOGUE 1`.
Read on `main` at `306f89cb`, which is the code in build 1.2.0 (28). Nothing was built, changed or branched.

**How to read it.** Anything I could not confirm in the source says **not confirmed**. "Measured" means this project recorded it in `Docs/euclideous-status-log.md`. "Computed" means I ran the app's own layout functions today, in a scratch folder.
`AU` = `Fourfold/Engine/FourfoldAudioUnit.swift`, `CM` = `Fourfold/Engine/ControllerModel.swift`, `SEQ` = `Fourfold/Engine/FourfoldSeq.swift`, `FS` = `Fourfold/Engine/FourfoldScenes.swift`.

---

## The proposal

1. Four decks, two in focus, grown from today's Controller. A side keeps its selector, arrows, tabs and card. It gains a second deck and one row of hand-over switches.
2. The rows stay in each Fourfold's document, where they already are. The Fourfold walks them on its own clock, as it does now.
3. A sequence runs only while a Controller has that Fourfold on a deck. That hold lives in memory and is never saved, so removing the Controller stops the sequence and every session opens stopped.
4. A lane switch is one new mask per Fourfold plus one bar line. One press writes both decks with the same line, at least 60 ms ahead, and each engine splits its buffer there. The engine already does this for scenes.
5. A preset on a silent deck loads at once: that path exists. On a heard deck it lands on a bar line: that is new, and is the scene landing with a whole document.
6. Harmony: first a copy of the outgoing deck's key and chord grids, taken at the flip. Following it live comes later, if the copy isn't enough.
7. I would send program changes from the Fourfold whose notes follow them, not from CONTROL (§5.6).
8. First step: the lane hand-over, between today's two sides, tried on the iPad.

---

# 4. What exists

## 4.1 The Controller as built

**Where it is.** All on `main`: the first step and three later ones (branches `feature/controller`, `-tabs`, `-next`, `-out`), merged by 26 December. It is in 1.2.0 (28), on TestFlight and on Paul's iPad since 1 January. It is not on the App Store.

**So treat its saved state as released.** Its plug-in ID `Frfc` is still marked provisional (`Fourfold/Controller/ControllerAudioUnit.swift:9`). Paul was asked about it and has never answered. It can change until the App Store release, at the cost of testers' sessions.

**What it is to a host.** A second plug-in in the same extension. It has one MIDI output, CONTROL, and sends nothing. It ignores MIDI input. It has no parameters and no presets. It saves two instance IDs under the keys `left` and `right` (`CM:37-42`).

**What a side has.** An instance selector, undo and redo for that instance, and a card with these tabs (`CM:78-88`):

| Tab | Contents |
|---|---|
| SCENES | Fourfold's own sixteen slots and settings row: NOW or BAR, RESTART or CARRY, REVERT. Tap loads, a 0.6 s press captures |
| LANES | Four lane strips with all their gestures, and one lane's card under Fourfold's own lane tabs |
| RIFF | Fourfold's riff grid. A DRUM session has no such tab |
| STACK | Fourfold's stack grid. In DRUM it is KIT |
| VEL/GATE | Fourfold's own |
| OUT | OUT, RATCH and CC |

These are the instance's own views, not copies. The Controller opens on SCENES. The chosen tabs are not saved.

**Frames** (`CM:345-416`, computed). A side is 12 from the edges and 12 from the other side.

| | 1190 × 726, a whole 11-inch screen | 760 × 480, what the extension asks a host for |
|---|---|---|
| Side | 577 × 702 | 362 × 456 |
| Selector | 485 × 44 | 270 × 44 |
| Undo, redo | 44 × 44 each | 44 × 44 each |
| Card | 577 × 650 | 362 × 404 |
| Tabs | 30 tall, 44 to a finger | the same |
| Scene slot | 134 × 135 | 81 × 73 |
| RIFF cell | 60 × 60 | 33 × 33 |
| LANES | four strips and one card together | four strips, or one lane's card |

A window too narrow for two sides stacks them, for example 480 × 760. 300 × 700, 640 × 480 and 480 × 760 are flagged today for targets under 44.

**Different from the step-1 ferry:**
- SCENES has no punch, lane chips, lane loads, EDIT or lane ticks. None of these exists in any branch.
- **There is no way to move or delete a scene anywhere in the source**, in Fourfold or the Controller. 1.7 is new work.
- Undo and redo took their width from the selector.
- The tabs after SCENES were added later, on Paul's word.

**Not on the Controller today:** the header's PLAY buttons, HARMONY (key and chords), and the riff tab's long-press menu.

## 4.2 How it reaches a Fourfold

- **One process.** All the plug-ins one host loads share one process and one main thread. The Controller calls the other instance directly, with no messages and no copies. Plug-ins in another host are out of reach.
- **The list.** An instance joins when its host prepares it for playing and leaves one second after its host stops it (`AU:1918-1939`). References are weak. There is no limit on the number. The name is the host's, for example "m1:1".
- **Identity.** A 16-digit ID is saved beside the session (`AU:1912`). A duplicated plug-in gets a new one.
- **Touch to sound.** A tap edits the instance's document. The engine plays it from the next buffer after one short main-thread build. A NOW scene lands about 60 ms after the last rendered beat, by design.
- **A closed window is no obstacle.** An edit for an instance whose page was never opened goes through the same page code without drawing it (`Fourfold/Shared/FourfoldRootView.swift:1417`).
- **Display.** The instance tells its watchers when something changes, and the side reads it as it draws (`AU:549-565`). With no Controller, nobody is told anything.

**Step 1 timings.** Simulator only, a debug build, milliseconds, median and worst:

| | From Fourfold's page | From the Controller |
|---|---|---|
| Scene, NOW | 48.6 / 54.0 | 47.8 / 53.8 |
| HITS | 51.6 / 120.5 | 15.2 / 90.3 |
| Riff cell | 49.7 / 114.7 | 13.7 / 70.6 |

**The iPad table was never taken.** It is still owed.

## 4.3 What assumes exactly two sides

| Where | What |
|---|---|
| `CM:28` | The side type: left and right, and `.other` |
| `CM:31-71` | Two IDs, saved as `left` and `right`. Auto-fill: first MELODIC left, first DRUM right. Choosing the other side's instance swaps them |
| `CM:345-416` | Two equal sides, beside each other or stacked |
| `Fourfold/Controller/ControllerState.swift:13-18, 47-52` | Tabs and lanes kept in arrays of two, and the swap |
| `Fourfold/Controller/ControllerPage.swift:12-19, 52, 61` | Two watched instances, and the spoken "Left" and "Right" |
| `Fourfold/Controller/ControllerScenes.swift:19` | A scenes panel belongs to a side |

Not limited to two: the instance list, the watching, an instance's own page state, and holds under several windows.

**Reopening old sessions.** `left` and `right` become the decks in focus, and decks 3 and 4 get new keys. A 1.2.0 session then reopens with the same instances on the same sides. If 1.2.0 opens and saves a newer session, it drops decks 3 and 4.

## 4.4 SEQ: built, and hidden

**All four ferries are built and on `main`:** the engine, the tab, the editor with its amendment, and SEQ MODE with its amendment.

One compile flag hides everything (`FS:16-22`). No app build sets it, and a unit test checks that. Stored rows survive untouched, and a stored "on" is read as off.

| Part | Where | State |
|---|---|---|
| Rows, the walk, jumps, HOLD, skip, BAR or END | `SEQ`, `AU:711-887` | Built |
| REC | `Fourfold/Engine/FourfoldSeqTake.swift`, `AU:1111-1184` | Built |
| Editor: ribbon, sixteen rows, inspector, scene grid | `Fourfold/UI/SeqModeViews.swift` | Built, mounted over the lane cards |
| Play tab: transport and sixteen pads | `Fourfold/UI/SeqPlayViews.swift` | Built |
| The first editor | `Fourfold/UI/SeqEditorViews.swift` | Compiled, never shown |

A row holds: scene, bars (1 to 64), next or LOOP, PLAY and output overrides for each part, and one lane taken from another scene (`SEQ:23-31`).

**What has gone out of date since 21 December:**
- **OUT's mutes and solos are now in a scene** (`FS:88-97`). A row can override PLAY and outputs, but not these. A row can therefore say PLAY on and still be silent because its scene has a solo.
- **One PLAY** (1 January) changed what a PLAY tap means. The editor's PLAY pills follow the older rule.
- **CC changes.** CC slots belong to an output and are part of a scene, so they travel with a row.
- **Lane ratchets** are stored on the lane (`Fourfold/Engine/Models.swift:1123`), so a lane taken FROM another scene should bring them. That no test covers this is **not confirmed**.
- **Scene pictures.** Slots show a new picture, while SEQ's own views still draw the old thumbnail.
- **The flag's own test run.** The last `run.sh --seq` I found recorded passed 173 checks, in December, before OUT's mutes and solos and ONE PLAY. I did not run it.

## 4.5 What stops a hidden sequence, and what lets only a Controller start one

**Today:** every read of "is SEQ on" goes through one function that answers no (`SEQ:243`). Starting it and arming REC refuse as well (`AU:773`, `AU:1120`).

**What it takes:** replace the compile flag with a question asked at run time: does a Controller have this instance on a deck, and was run pressed since? Three details matter:
- The stored "on" must never start anything. Then a session saved with a running sequence opens stopped.
- Undo can switch SEQ on today (`AU:830-833`). That must go.
- REC needs the same gate.

With no Controller the answer is always no, as now.

## 4.6 Presets and saved sessions

| | Fourfold preset | Host session |
|---|---|---|
| Holds | The whole document: lanes, riff, key, chords, sixteen scenes, sequence rows | The same document, and the instance ID |
| Who can load it | Fourfold, and so the Controller | Only the host |
| Left as they were on a load | MIDI IN channels, output channels, and the other settings that describe the user's rig (`AU:1532`, `AU:1638`) | Nothing |

A preset already brings its scenes and its rows, which is what 1.2 and 1.3 need.

- **Page never opened:** yes. A load goes straight to the engine (`AU:1271`).
- **Without a dropout:** the work is on the main thread, so the audio thread does not wait for it. Nobody has listened to this with several instances playing.
- **Without a stuck note:** a load closes every sounding note.
- **On a bar line: no.** It happens at once, and it throws away any waiting scene and the sequence's place (`AU:676`).

**The silent lane is fixed.** It landed on 28 December, and its checks run with `run.sh --pagechecks`. It is in 1.2.0 (28).

## 4.7 Four Fourfolds and a Controller in one process

| | Known | With four decks |
|---|---|---|
| Audio thread | About 15 µs a window per instance at 128 frames, measured on the iMac | Four times that is small on the iMac. The iPad is **not confirmed** |
| Drawing, main thread | Two sides on one tab, all playing: SCENES 8-9 %, RIFF 27-28 %, STACK 33-36 %, LANES 40-43 % of a core. Simulator, Release | About the same if only the focused decks draw |
| Paul's iPad | 86-88 % on the interface thread with **one** Fourfold window in front, probably in Low Power Mode. Measured before PAGE BUILDS and FRAME PACE | The real risk. Must be measured first |
| Memory | Each instance keeps 8 MB for the reel and up to 8 MB more of tape | The limit iPadOS gives the extension is **not confirmed** |
| Shared restart schedules | One store of sixteen entries for all instances, sized for one (`Fourfold/Engine/RestartSchedule.swift:1062`). A miss can cost tens of ms on the main thread | Must grow. Easy |
| A crash | Takes every instance with it | The same, with more to lose |

---

# 5. What I propose

## 5.1 The window

Each side has two decks: 1 and 3 on the left, 2 and 4 on the right. One of each pair is in focus. Everything below the first two rows is today's side.

```
left side, deck 1 in focus
┌─────────────┬──────────┬─────┬───┬───┐
│ m1:1        │ PRESET   │  3  │ ↶ │ ↷ │
├───────┬───────┬───────┬───────┬──────┤
│ 1  ·1 │ 2  ·1 │ 3  ·3 │ 4  ·1 │ KEY  │
├───────┴───────┴───────┴───────┴──────┤
│ SCENES ROWS LANES RIFF STACK VEL OUT │
│                                      │
│   the tab                            │
│                                      │
│ ▶  12·A3 3/8  HOLD  ▸▸  BAR|END  SEQ │
└──────────────────────────────────────┘
```

| Left side | 1190 × 726 | 760 × 480 |
|---|---|---|
| Instance selector, focused deck | 176 × 44 | 94 × 44 |
| Preset selector, focused deck | 176 × 44 | 94 × 44 |
| Tile of the other deck | 120 × 44 | 72 × 44 |
| Undo, redo | 44 × 44 each | 44 × 44 each |
| Hand-over row, five switches | 112 × 44 each, at y 64 | 69 × 44 each, at y 64 |
| Card, at y 116 | 577 × 598 | 362 × 352 |
| Transport strip, at the card's foot | 561 × 44 | 346 × 44, on SCENES and ROWS only |

The right side is the same, starting at x 601 or x 386. Deck 1 always stands left of deck 3, and the one in focus is the wide one.

**One switch per lane, not two sets of four.** Your 3.2 puts four lane switches on each deck's tile. A lane belongs to one deck of the pair, so one switch can say all of it. Two sets also don't fit: at 760 × 480 a tile would be 177 wide and four 44-point switches need 188.

**What the two rows cost** (computed):

| | Today | With the hand-over row | And the transport strip |
|---|---|---|---|
| RIFF cell, 1190 × 726 | 60 × 60 | 60 × 58 | 60 × 52 |
| Scene slot, 1190 × 726 | 134 × 135 | 134 × 122 | 134 × 109 |
| LANES, 1190 × 726 | strips 68 tall, and the card | strips 44 tall, and the card | the same, the card shorter |
| RIFF cell, 760 × 480 | 33 × 33 | 33 × 27 | 33 × 21 |
| Scene slot, 760 × 480 | 81 × 73 | 81 × 60 | 81 × 48 |
| LANES, one lane's card, 760 × 480 | strip and card | card only, strip hidden | card drawn at 79 % |

**What doesn't fit:**
- **Sixteen scenes always under the view** (your 2.1). At full size that would take about another 130 points from RIFF, and at 760 × 480 it leaves no usable grid. I keep SCENES a tab.
- **The transport strip on every tab at 760 × 480.** There it stands only on SCENES and ROWS.
- **A seventh tab at 760 × 480.** Six already need short words. ROWS could share a tab with SCENES there: one tap shows one, a second tap the other.
- **REC on the strip at 760 × 480.** It leaves HOLD 35 wide. REC goes in the editor.
- **The editor at 760 × 480.** The list and inspector fit at 312 and 383 wide, but a lane's strip is 63 tall and holds two lines meant to be 44 each. At full size it fits with room to spare.

## 5.2 Where the sequence lives, and who runs it

Your 2.6 is right: in the Fourfold, commanded by the Controller. The rows name that instance's scene slots, a preset carries both, and the walk already runs on the audio unit's own clock with no window open. A walk in the Controller would have to copy the scenes and lose the exact landing.

The Fourfold keeps a list of the Controllers that have it on a deck, by weak reference.

| Case | What happens |
|---|---|
| Controller's window closed | The sequence goes on. The Controller's audio unit holds the deck, not its window |
| Controller removed | The list is empty, a waiting landing is withdrawn, and the sequence stops. The playing scene plays on. Whether AUM really releases a removed plug-in at once is **not confirmed** |
| Session reopened | Stopped, always |
| Two Controllers with one instance | Both show and command the same sequence. It stops when the last one lets go |
| A deck chooses another instance | The old instance's sequence stops, by the same rule |
| A deck out of focus | Nothing changes. Its tile shows the row |

**Removing things must not make sound appear.** Lanes that a hand-over has closed stay closed when the Controller goes, until the transport stops or someone taps that lane's PLAY in Fourfold. Otherwise deleting the Controller mid-set starts two songs at once. Nothing of this is saved in the Fourfold.

**DECISION A.** Is that what Paul wants when the Controller goes: the sequence stops, and closed lanes stay closed until the transport stops? **I recommend yes.**

## 5.3 How much of SEQ to reuse

| | |
|---|---|
| **Keep** | The rows and their storage, the walk, jumps, HOLD, skip, BAR or END, the scene landing, the sixteen-row list and the inspector, and their tests |
| **Change** | The on switch (§4.5). The transport row, re-laid out. The thumbnails, replaced by the scene pictures. The PLAY pills, to follow ONE PLAY |
| **Add** | SHOW on a row, as an optional field that an older build ignores and drops when it saves. Move and delete for scenes, with the rows that name them following |
| **Drop** | The first editor. Fourfold's SEQ tab and its way in. Undo switching SEQ on |
| **Later** | REC from the Controller. The engine for it exists |

The editor was drawn for the space of the four lane cards, and its layout is a function of the size it is given. That should let it fill the Controller's window. It has never been mounted outside Fourfold's page, so that is **not confirmed**.

## 5.4 How a lane passes between decks

**Neither deck decides when.** In one main-thread turn the Controller picks the bar line and writes it to both instances. Your case, where one hears just before the line and the other just after, cannot arise if the line is far enough ahead.

1. The switch takes the next host bar line that is at least 60 ms away, or two buffers if that is longer. If the next one is closer, it takes the one after.
2. Each instance gets a fixed record: which lanes sound before, which after, and the line.
3. Each audio thread splits the buffer that holds the line: the old mask before it, the new one after. Scenes do this today, with the solo masks changing on the same sample (`Fourfold/Engine/Router.swift:233-289`).
4. Lanes that are closed go on counting. A lane's place comes from the host's beat, so the incoming lane is already in time.

**Why no gap and no doubled bar:** the same line, in the same unit, decides in both. A hit whose step is before the line belongs to the old deck, and one on or after it to the new deck.

**It must be its own mask, not the solo mask.** A solo mask of zero means "no solo, everything sounds", so a deck with every lane closed could not be written with it. The new mask goes into the one function that decides whether a part may sound (`Fourfold/Engine/Derivations.swift:12031`). The engine and the displays both read that function, so Fourfold's PLAY lights would stay truthful.

It sits above scenes, is not captured, and marks nothing as edited, as you wanted.

**Three things to settle in the build:**
- **Notes that are still sounding.** If both decks play the same synth and channel, the old deck's note-off can cut the new deck's note of the same pitch: each instance counts only its own notes. So the old lane's notes must end just before the line. With separate synths they can ring out.
- **CCs.** A deck with a closed lane must also stop sending that output's CCs, or two decks fight over one synth.
- **A stop, loop or jump before the line.** Both decks see the same jump, and the hand-over takes effect there.

**Not confirmed:** that AUM gives every plug-in exactly the same beat in one buffer, and that it merges two plug-ins' notes in time order. Step 1 tests this by ear and by log.

## 5.5 Playing on the other deck's key and chords

**It is safe** if it changes only what the audio thread is given and never the incoming deck's document. The pattern exists: a held key on OUT is laid over the document for playing only (`AU:243-245`).

**It suits the engine.** Riffs are ranks, not pitches, so an incoming riff simply plays on other notes. It affects lanes that read KEY or CHORDS. Lanes that read MIDI IN don't change. What PICK does is **not confirmed**.

| | Copy at the flip (do this first) | Follow |
|---|---|---|
| What | The key, both chord grids and where they count from, taken once | Taken again at each change on the outgoing deck |
| The outgoing deck changes scene or chords | The incoming deck keeps the old harmony | Both change on the same line |
| Chord grids that advance by bars or time | Exact | Exact |
| Chord grids that advance by a lane's loop or riff | Advance by the incoming deck's own lanes, so they can drift | Exact if the builder is also given the outgoing deck's lanes |
| Cost | One ordinary rebuild | A rebuild of both decks at every such change, and paired landings |

Turning the switch off puts the incoming deck back on its own harmony on a bar line. A drum deck has no use for the switch.

## 5.6 Presets and program changes

**A preset.** The Controller reads the same preset folder as the Fourfolds in that host.
- **A deck with every lane closed:** it loads at once, by the path that exists.
- **A heard deck:** it lands on the next bar line and can be cancelled. The preset is prepared whole and waits, as a scene does. New: the landing must close the old preset's notes on the line, pin its restarts as the page does today, and then write the document.

**Program changes: I would not send them from CONTROL.**

| | From CONTROL | From the Fourfold's own outputs A to D |
|---|---|---|
| Routing in AUM | CONTROL must be routed to every synth | Already routed to the right synth |
| Channel | Chosen again on the Controller | The output's own channel |
| Order against the first note | Two plug-ins. Which one AUM runs first is **not confirmed**, so it needs a safe lead of at least a buffer | One plug-in, one stream: always before the note |
| With no Controller | Silent | Silent: only a Controller can ask for it |

Neither exists today. Fourfold has no code that sends a program change.

**The numbers belong in the preset:** up to four programs, one per output, in an optional field that only the Controller shows and sends. Loading a preset then also readies the synths.

**Timing.** On a silent deck with its own synth, send on loading: the synth has minutes. On a synth the other deck is still playing, it must wait until that deck's last lane there has closed. Then the first note follows almost at once, and how long a synth needs to change patch is not ours to control.

## 5.7 What I would do differently

| Yours | Mine | Why |
|---|---|---|
| 2.1 scenes always below the view | SCENES stays a tab | The space (§5.1) |
| 2.3 ROWS as a view | Yes, in the same sixteen places as SCENES | One layout to learn and to build |
| 2.4 SHOW and FOLLOW | SHOW, yes. FOLLOW as a small mark on the tab row, not a large button | Choosing a tab by hand turns it off anyway |
| 3.1 two songs | Yes as the usual case, but any deck may hold either mode | Nothing in the code needs the fixed sides |
| 3.2 four switches on each tile | One row of switches per side | One truth per lane, and it fits |
| 3.4 harmony follows | Copy first | Most of the music for a small part of the risk |
| 3.6 row 1 waits for the first lane | Yes | The walk already takes a start row and bar, so the hand-over's line can be row 1's |
| 3.7 and 1.8 program change from CONTROL | From the Fourfold | §5.6 |

**A simpler way exists today, without any of this.** Two scenes, one on each Fourfold, both set to BAR: one with a lane stopped, the other with it playing. Tapped in the same bar, they land on the same line to the sample. Paul can try it now with two Fourfolds and the Controller. It needs a scene per combination, and a tap each side of a bar line misses, which is what the switches solve.

**Launchpads.** Nothing here gets in their way. The Controller has an input it ignores. Pad lights would need outputs of their own, added after CONTROL and never in its place. Several pads on one input would have to be told apart, for example by channel.

## 5.8 Build order

Size is new or changed code. Time is mine, from a go, and is mostly test runs: the recorded full round for one Controller tab was about 3 h 30. Paul's listening comes on top.

| | Step | What Paul can judge in AUM | Size | Time |
|---|---|---|---|---|
| 1 | **Lane hand-over** between today's two sides, and the iPad timing table. The riskiest: two instances, one line, on the real device | Two melodic Fourfolds, lanes passed across on the bar | about 500 lines, engine | 4 h |
| 2 | **Four decks**, two in focus, saved beside `left` and `right` | Four Fourfolds from one window, and an old session reopening as it was | about 500 lines | 4 h |
| 3 | **A preset on a deck**, at once or on the bar line | The next song loaded while this one plays | about 400 lines, engine | 4 h |
| 4 | **The sequence, run from the Controller**: ROWS and the strip, with no editor. Rows are made by one tap that lists the filled scenes in order, which SEQ has (BUILD) | A deck walking its scenes, and stopping when the Controller goes | about 600 lines | 4 h |
| 5 | **The editor** over the window, with SHOW and FOLLOW | A sequence written and followed | about 700 lines | 5 h |
| 6 | **Move and delete scenes** on the Controller | Sixteen slots tidied, with the rows still right | about 250 lines | 2 h |
| 7 | **Program changes** | A synth on the right patch at the first note | about 250 lines | 2 h |
| 8 | **The key switch**, by copy | The incoming riff in the outgoing key | about 300 lines, engine | 3 h |

If step 1's iPad table is bad, steps 2 to 8 wait for that. Step 7 can move up if Paul wants it sooner.

Every step has to show that with no Controller the output is unchanged: the golden sound check must match message for message.

---

# Decisions for Paul

**DECISION A.** When the Controller goes: sequences stop, and closed lanes stay closed until the transport stops or their PLAY is tapped (§5.2). *I recommend yes.*

**DECISION B.** Is a song always one melody deck and one drum deck? *I recommend: usually, but don't enforce it. New decks fill melody left and drums right, and Paul can put any Fourfold on any deck.*

**DECISION C.** Do the two melody decks play the same synths, or separate ones? *I recommend separate synths or channels if he has them: patches can then change early and notes can ring over. If they share, the old deck's notes are cut at the line and a patch can only change at the hand-over.*

**DECISION D.** Does "preset" mean a Fourfold preset or a whole saved session? *It has to be a Fourfold preset: only the host can load a session. A Fourfold preset already holds the scenes and the rows.*

**DECISION E.** Program changes from each Fourfold's own outputs, not from CONTROL? *I recommend yes (§5.6). It differs from what Paul expects, so it is his to say.*

**DECISION F.** Scenes as a tab, or always on screen with a smaller grid above? *I recommend the tab. A picture of both at full size would settle it before anything is built.*

**DECISION G.** Is the Controller's ID `Frfc` final? *I recommend yes, now. From the first App Store build it can never change.*
