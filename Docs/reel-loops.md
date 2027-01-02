# REEL LOOPS — pick a loop, hear it, export it (2026-12-23, amended twice on 2026-12-24)

Plan of record for the reel from this ferry on. Supersedes `Docs/reel-v3-paged-looper.md` (what stands of it:
§1.7 and §1.8, closing and stopping). Built on the session tape (`SessionTape.swift`).

Brief (Paul, 2026-12-23):

> We need to allow the user to define the length of the loop that will be exported. By default it will
> be the same length as the default length of chord grid. The loop that will be exported will show as a
> piano roll per emitter and will take up most of the screen. The top of the screen will show the entire
> session in a strip, with the current selected loop position shown. The user can move the selected loop
> along the main timeline, scrubbing it. While doing this it will always be relative to the start and end
> of the first loop. […] the user will be able to define the loop length using "/2" and "x2" buttons […]
> We will also need a way to nudge the loop forward or backwards by a number of bars.

Agreed the same day: the default follows the current chord grid, rounded up to whole bars, and is 8 bars
when the grid has no fixed length · the nudge is 1 bar a tap · an export toggle on each of the four
emitters plus one for the master.

**Amendment 1 (Paul, 2026-12-24, after trying it on his iPad):**

> It seems to keep writing so the timeline keeps expanding. For the view, I think it would make sense to show
> some of the leading and trailing timeline, outside of the focus. The live and playback button […] I don't see
> the point. I believe it would make more sense to the user to load from the beginning of the session, maybe
> with a countdown from live to playback.

So: the tape stands still while a loop plays (§2.6) · the rolls show what is around the loop (§6) · no LIVE | TAPE
button: an open reel plays the loop, closing it is live · it opens on the session's first loop, counted in (§1.4,
§1.5). It replaces "opens on the loop being recorded, which comes round at its end" (REEL V3 §1.1, §1.2).

**Amendment 2 (the REEL PAGE ferry, `Docs/ferry-reel-page.md`; findings `Docs/reel-page-findings.md`; Paul, 2026-12-24):** the page
reopens where it was left (§1.6) · LOOP | FOLLOW (§1.7) · a status tile says what is being heard (§1.8) · export toggles that look like
choices, outputs neutral, notes in their lane's colour, no sentences on the page (§5, §6). It replaces "it opens on the session's first
loop, every time", the count over the rolls and the outputs' colours.

**The reel is in every build of Fourfold since 2027-01-01** (`euclideousReelVisible`; Paul: "Please put reel into the
release build"); until then it was in Debug builds only. The Minis have none. The TAPE records in all of them.

## §1 The loop

1. A **loop** is `(startBar, bars)`: whole bars of the tape, 1…1024 long (64 until 2027-01-02). It is the one thing the reel shows,
   plays and exports (`ReelLoop`).
2. **Default length** (`reelDefaultLoopBars`): once round the chord grid the lanes are playing —
   steps × rate; a RESTART every n BARS cuts it to n bars unless n is a whole number of rounds. Rounded UP to
   whole bars. Both grids in use ⇒ the longer. A grid that moves or restarts on a lane's LOOPS or RIFFS has no
   fixed length and is left out. Nothing left ⇒ 8 bars (the chord grid's own default: 8 steps, a bar each). Never more than 64 (`openBars`), however long the grid.
3. **The grid is the loop.** There is no separate page grid: the loops you can step to are the shown loop
   moved by whole loop lengths. From the first loop (bars 1–8) the next is 9–16, and so on.
   - **Step** ‹ › and **scrub** (a drag of the window along the strip): whole loop lengths from where it was. Never before the
     session's bar 1; never past the loop that holds its last recorded bar.
   - **A tap on the strip beside the window** puts the window's middle there, on whole bars and inside the recording. The grid moves with
     it, as it does for a nudge.
   - **Nudge**: 1 bar. The grid moves with it: 2–9 steps to 10–17.
   - **÷2, ×2**: the START stays where it is. An odd length halves UPWARDS (5 → 3): always whole bars.
     1 bar is the floor; ×2 stops at 1024, and at a window that holds the session's last bar already: more would only be silence.
   - **Held** (Paul, 2027-01-02): ‹ › −1 +1 go on moving, after 0.4 s ten times a second, until the finger lifts or there is nowhere left to go. Each move waits for
     the one before it (`ReelHeld`).
4. **It opens on the session's first loop** the first time, from the first bar with a note in it (`ReelSession.lead`: a host can run for minutes before anything sounds), in §2.7's newest session, and after that where it was left (§1.6).
   - Fewer bars recorded than that ⇒ the length is halved until the recording fills it (`reelOpeningBars`): no
     silent tail. A bar that was begun counts, and so do the bars still to come during the count.
   - Opened with nothing recorded: the page waits. From the first bar with a note in it a loop's length (8 bars at the most) goes
     by live and is recorded, then the loop is counted in.
5. **The count.** From the live engine a loop starts on the first bar line a whole bar away (`reelTakeover`; an
   eighth of a bar short of one still counts), from its top. Until then live is heard and recorded, and the
   status tile counts the beats. Picking another loop, or resizing, does not start the count again. STOP ends it:
   PLAY then starts the loop at once. A host that cycles or jumps carries on with what was left of it; one that cycles less than a bar may never
   come to a bar line, so after two bars' worth the loop starts where the host is in its bar. With the transport stopped there is no count.
6. **What the page remembers** (`ReelRemembered`, `PluginState.reelView`): the window's start and length, LOOP | FOLLOW and the export
   toggles. Saved with the session; in no preset (`PresetStore.save` drops it, a preset load keeps the one that is there), no scene and no
   undo step; written without a rebuild. With nothing remembered: §1.4, LOOP, MASTER on, every output off.
   - The start is a place on ONE tape (`SessionTape.id`; the app's is in its file's header). On another tape, and in AUM a reopened project
     always has another, everything comes back but the start.
   - A session begun since the window was left opens at its own start (the app: yesterday's bar 200 is not where today's music is).
   - Bars that are gone give way to the nearest that are left (`reelReopened`). No tape in use loses any today.
   - A tape too short for the length opens on a shorter window. That window is what comes back on this tape; the length that was chosen (`wanted`) is remembered beside it, for another.
   - **A new time signature** is not a new page: the same place on the tape is measured in the new bars, always from where the window was last put, so a single bar of 2/4 leaves it as it was.
7. **LOOP | FOLLOW.** LOOP repeats the bars in view, exactly as before FOLLOW was built (pinned, §7). FOLLOW plays on through the session and
   the window goes with it, by its own length, on the bar line; past the last recorded bar it goes round to the session's first with no
   gap, and from then on the pages count from there (22 bars, a window of 8 from bar 5: 5, 13, 21, 1, 9, 17, 1 …). One rule says which page
   playback is on: `reelPageStart`, asked by the player and by the page.
   - Notes ring across a page turn. The window's rolls and its files are what they are in LOOP: cut at its edges, a held note struck at its
     start.
   - **A move in FOLLOW** (any of §1.3, a kept section) takes effect on the next bar line (`reelNextLine`): until then the old page plays on.
   - **LOOP to FOLLOW** plays on from the playhead; **FOLLOW to LOOP** repeats the page in view, from the playhead. What sounds goes on
     sounding, and nothing is struck.
   - Stop, PLAY, a cycle and a jump are LOOP's (§4.7), with the window's first bar for the loop's top.
8. **What is being heard** (`ReelStatus`): LIVE, the count's own number, or REEL for as long as the reel has the outputs. Read from what the
   player reports, never from what it was asked. While the transport is stopped it says what PLAY will start: REEL, if the player has it or has it coming.

## §2 The tape: bars that line up

1. **A run of the transport sits on the tape shifted by WHOLE BARS only.** The tape clock used to continue at
   the very tick the last run stopped, so after a stop in mid-bar every later bar line was off. Now a run's
   tape position = host position + a whole number of bars: the smallest shift that does not go back over what is
   recorded. A stop in mid-bar leaves the rest of that bar silent. (`TapeRecorder.beginWindow`)
2. So bar lines on the tape are multiples of the bar from tick 0, everywhere, and a loop of N bars is always
   exactly N bars long.
3. Resuming where the host stopped leaves no gap (a resume up to 1/8 beat early is squeezed, not pushed a bar).
4. The bar is the HOST's (`beatsPerBar`), not 4/4. A new time signature starts a new run, placed on the new bar's
   grid. The reel reads the whole tape with the current signature: material from before a change is cut to the new
   bars (declared limit).
5. The run's start marker carries its shift in bars.
6. **The tape holds what the live engine was heard to play, and nothing else** (amendment 1). A loop takes over on a
   bar line and the run ends there; while it plays nothing is written; when live comes back a new run starts, at the
   same place in the tape's next bar. One rule says what is heard (`ReelHearing`): the wire sends by it and the
   recorder files by it. The new run begins with what the live engine has standing: the keys it holds and where its
   controllers are (`ReelWire.eachStanding`).
7. **A session is one sitting**: from the first PLAY after the app was opened, or the plug-in loaded, until it is
   closed. Its first run is marked on the tape (`TapeEvent.opensSession`) and starts in a bar of its own. The strip
   spans one session and bar numbers count from its first bar. In the app earlier sessions stay on the tape: the
   reel shows the last one until something is played (a transport that runs with nothing sounding is not yet), and a keep from an earlier one
   ("EARLIER 9–16") brings its session back with it. A loop that hangs over the end of its session has nothing there: the next one's music is not
   its own (`sessionEnd`). A tape from before 2026-12-24 has no marks and reads as one session.
8. **Stamps, not order.** Two lanes on one output can strike a key twice within a buffer, and the Router can send the later strike first. The recorder files the earlier one, and its end, before it (as `ReelWire` does, §4.4).
9. **The file** is the tape's, in its order. A write that fails (a full disk) is tried again every 10 s and whenever the app goes to the background, oldest chunk first, the unfinished one last; until then those chunks stay in memory. What the tape keeps besides its chunks is small: activity per beat, and where each
   controller stood every 128 beats.

## §3 One loop, one content

`SessionTape.loopContent(from:to:)` (`ReelLoopContent.swift`) is the ONLY function that says what is in a loop. The
roll draws it, the engine plays it and the files are written from it, so what you see is what you hear is what you
export. What the rolls show on either side of the loop is the same function over those bars (`notesAround`).

- Every note has a start and an end inside the loop. A note still sounding at the end stops there. (The file used
  to have a note-on with no note-off.)
- **A note already sounding when the loop starts** is struck at the loop's start if more than a 1/16 of it is
  left (a held pad); a shorter tail is dropped (a swung or legato note's overhang would be a stray attack). Notes
  are looked for up to 32 bars back.
- **A hit nudged early belongs to the bar it is meant for.** Negative FEEL or NUDGE sends a downbeat just before its
  bar line. The Router tags each strike with the beat it is meant for (`markOnset`, no change to the output), the
  recorder marks the ones that cross their bar line (`TapeEvent.isEarly`), and a loop starts with its own early
  downbeat, moved onto the line, and does not end with the next bar's. One that a stop cut off before its bar line came belongs to no bar.
- **A stop ends every note**, whether or not its note-off was filed (a reset, KEEP PLAYING and a killed app each lost
  some). After a jump or a new time signature notes ring on: the stop marker says which it was.
- **Controllers** are stated at the loop's start with the value they stood at, however long ago it was set in this session (the
  engine sends one only when it changes), on the channels that play in the loop. What an earlier session sent is not this one's, and ALL NOTES
  OFF and its like (120 and up) stand for nothing.
- Notes are paired per output, channel and pitch, in the order they were filed; the shortest is one tick (1/960
  beat). At one instant note-offs come first.

## §4 The engine (`ReelLooper.swift`)

1. **Hand-over.** The main thread hands the render thread a whole range and a request; two buffers change places
   under one atomic word. Nothing is copied or allocated on the render thread and a loop has no size limit. A newer
   request replaces one not taken yet, except that more of the same range (`fill`) keeps the request it came with.
   Requests: `show` (loop this: counted in from live, at once and at the same place in the loop from another loop,
   from its top at PLAY if stopped) · `slide` (the edges move, playback carries on from the same place on the tape) ·
   `fill` (more of the same range; in FOLLOW the next stretch of it) · `carry` (LOOP ↔ FOLLOW: the same place on the tape) · `leave`.
2. **Position** is host beat − anchor, never accumulated. Windows are cut at one shared number, so an event on the
   line between two is played once, however the host rounds.
3. **The seam** lets go of everything that rings, then strikes the new turn's first notes, on the same sample.
4. **`ReelWire`** is the last stop before the host for the live engine and the loop. It knows which keys the HOST has
   down, by the messages' stamps and not the order they are sent in, so a change-over ends exactly those, with real note-offs (no CC 120/123), and which keys the LIVE engine has
   down, so going back to live strikes again what it has been holding for a bar or more. It knows the same of the
   controllers: the live engine sends one only when it changes, so on the way back it restates those a loop has moved.
   Until something has been kept from the host it only watches: the stream is untouched.
5. **The live engine keeps running, unheard, and keeps its voices**, so coming back is seamless. The tape stands still
   meanwhile (§2.6).
6. **Jumping into the middle of a loop** puts the controllers where they stand there and strikes at once what has a bar or more left to run (a pad, a
   drone); anything shorter waits for its next turn. Wherever it is entered: another loop, a jump, PLAY from mid-bar, PLAY after something was picked while stopped.
7. **The transport.** Stop lets go once. Resume in place carries on. PLAY from elsewhere starts the loop from its
   top, on the host's bar, and so it does in place if another was picked meanwhile. A host that cycles whole bars is played straight through; any other jump goes on from the
   nearest place that is on the host's bars (just before the top is the end of the loop). After a new time signature a loop is laid on the new bars.
8. A silent stretch is silent. PANIC and ALL NOTES OFF reach the host while a loop plays. An engine reset lets go of everything and changes nothing else: a loop plays on, a count goes on (some hosts reset at every PLAY).
9. **FOLLOW is the same player on a longer loop**, the whole session, begun at the window: a range says where it begins over (`top`) and how
   long a page is (`page`). It is handed only the stretch ahead (`SessionTape.followContent`: a bar's worth before the window, the window, and
   128 beats beyond it, round the session's end), again at every page turn, so a session of any length costs the same. What a start at the
   window must strike and state besides (held notes, its early downbeat, controllers) comes with it as `entry`, and is used only when it
   begins over there. A move stays in the spare buffer until its bar line.
10. **No walk back is longer than 4096 events** (Paul, 2027-01-02: windows of 1024 bars). A start, a nudge and a change between LOOP and FOLLOW look at what came before the place
   they land on: what still rings, where each controller stands. That was every event from the loop's top, on the render thread: 0.5 ms at 1024 busy bars, more on a slow core.
   Now the main thread marks every 4096th event with the earlier ones that still matter there (`ReelLooper.mark`, `back(from:to:)`): 4.5 µs, and the same messages
   (`testTheMarksComeToWhatEveryEventBeforeItDoes`). The buffers of a long loop are given back a second after the page closes (`tidy`).
11. The page is level-triggered (`ReelPageModel.poll`): it compares what it wants with what the engine reports and asks
   again when they differ on two polls running, stopped or not. Closing is asked for until it is taken: no page is left to ask again.

## §5 Export

- Five independent toggles: A, B, C, D and MASTER. MASTER on and the outputs off by default. Each one that is on
  makes one file; all are exactly the loop's length. MASTER is the full mix of the outputs that are heard (§6, the letters), whichever export toggles are on.
- Every toggle wears the upload icon, lit when it is on (Paul, 2027-01-02: "Previously it showed as upload icons. I want these back (for both the
  emitters and master)"; it replaces the ring with a tick of 2026-12-24). An output's is beside its letter, at least 44 × 44. MASTER sits beside EXPORT.
- MASTER is written from the ALL output's own recording (every output on its own channel, one clean stream), not
  from the four outputs merged.
- An output with nothing in the loop makes no file: its toggle is dimmed and not counted. A loop with nothing in it at all makes none, MASTER
  included. EXPORT shows the number of files a tap writes; at 0 it is at 42 % and does nothing.
- The export toggles choose files. They do not mute anything; the letters do (§6).
- Files: `Fourfold <date time> bars 9–16 Master.mid` / `… A.mid`, 960 ticks a beat (the tape's own, so nothing is
  rounded), the tempo its first note was played at (read an eighth after it: a change on a bar line is filed a buffer late), a
  time signature unless it is 4/4.

## §6 The page

Top to bottom: the **strip** (the whole session, activity per output with its lanes stacked, the window) · the **status tile** (§1.8) in the
column of the letters, level with the bar numbers · the **rolls**, one per output, sharing one ruler · the **keeps** row, only when there are
keeps · the **controls**. Labels and values only: no sentences on it.

- **Outputs are neutral, lanes have colours.** A–D are the emitter token, live with notes in the window, else unused. Every note wears the
  colour of the lane that sent it, riff and stack alike; one the tape names no lane for is `#AAB0BA`.
- **The strip's window** is drawn at its true width, never under 10 pt, and can be taken hold of within 22 pt of its middle on either side.
- **Numbers over the rolls** are the bars' places on the tape, as between −1 and +1: `369 370 371 …` under `BAR 369` (Paul, 2027-01-02; they had
  counted the window's own bars from 1).
- **A session longer than 256 bars has its strip in two** (Paul, 2027-01-02: pick B of `Docs/reel-split-strip/`; `ReelSplitMetrics`, `reelStretch`), 18 pt taller, which the rolls give up. Above, 14 pt: the
  **whole session** and nothing past it, with the time played under it, whole minutes by the tempos on the tape (`reelMinutes`; from an hour on "1:30" is hours and minutes). Below, 42 pt: a **stretch** of 256 bars around
  the window, or of four windows when that is more, with bar numbers. A frame above shows where the stretch is, a bar of light in it where the window is.
  - A finger on either part does what it does on a short session's strip (§1.3: a drag moves by whole windows, a tap beside the window brings it there), at that part's own scale: on a wide iPad 4.6 pt a bar below.
  - The stretch stands still while the window stays clear of its ends by an eighth of it, then has the window in its middle again. Dragged above, the window stays in the stretch's middle; dragged below, the stretch stands still and
    the window stops at its ends (at the session's, as far as its last loop, which may hang past it: 2027-01-02). Which of them: `ReelStretchHold`. A window past the session's end is cut off there above, not moved (`reelWholeWindow`).
  - Of two fingers, one on each part, the last one down has the window; the other does nothing more until it is lifted (`ReelGrip`).
  - Below, one bar of colour is one bar of music (2, 4 … where that would be under 2.5 pt); a beat that lies in two bars counts in both, for its share. Each output is drawn against its own busiest bar on show, as on the whole strip.
  - Each part has a touch area of at least 44 pt. A window under 420 pt high gets 12 + 28 pt and no times.
- **Kept sections** of the session shown carry a 2 pt line along the strip's top edge, and KEEP's star is filled while the window is one of them.
  A keep knows its tape (`ReelKeep.tape`); one that came back with a session whose tape is gone marks nothing.
- **The controls wrap, they never shrink** (`reelControlRows`): one row from 1000 pt of window, two from 548, three from 410, four below. A
  window too short for everything at its own size scrolls.
- **A window longer than 64 bars** is drawn from boxes, not notes (`reelRollInk`): notes of one lane and pitch that touch at a point's width are one box, as bright as the hardest. Its bar
  lines are never closer than 6 pt (`reelBarLineEvery`). Up to 64 bars nothing changed. What sounds under the line is looked up, not searched for (`ReelRoll.sounding`).
- **The loop sits in the middle of the rolls**, between two bright edges, with a quarter of its length on either side,
  dim (`ReelView`, `aroundShare`): 2 bars each side of an 8-bar loop. It keeps its place and size on the page whatever
  its length. Before the session's first bar, and after its last, there is nothing.
- **During the count** the rolls wait behind a veil: what is heard is not yet what they show. The number is on the status tile and runs on the
  page's own clock between two reports of the engine (`reelNow`), so it changes on the beat. The page turns by the same clock.
- A roll has its own pitch range. Left of it, side by side: the output's letter and its export toggle.
- **A letter switches its output on and off in the reel** (Paul, 2027-01-02). Off: the token is dashed, its roll dim, and it is silent on its own
  cable and on ALL: what it holds ends at once, and it comes back with its next strike. Its controllers go on, so they stand right then. It is the
  reel's own switch: the live engine, the count and OUT's M are not touched, and it is remembered with the page (`ReelRemembered.silent`). The ALL
  cable does not say which output a note came from, so `reelTagOutputs` tells by its twin on the output's own cable when a range is read. The one
  rule of what is heard is `ReelLooper.Ev.heard`.
- An output that has played nothing all session is a thin row, so the others get the space. Judged on the session,
  not the loop: the layout must not jump while you scrub.
- Controls: ‹ › · ÷2 `8 BARS` ×2 · −1 `BAR 9` +1 · LOOP | FOLLOW · KEEP · MASTER EXPORT n · ×.
- KEEP stores the exact loop; its chip brings back that exact loop.
- VoiceOver: every control is labelled and the strip is one adjustable value ("bars 9 to 16, looping"; a split one is two, and "Whole session", "bar 2158 of 5400", moves a quarter of the stretch at a time), and so is the start bar, by one bar. The tile says "Live", "Reel in 2", "Playing reel". While the reel is
  open the main page underneath is not drawn and is out of VoiceOver's reach (`FourfoldRootView.underTheReel`); the app's
  transport bar stays.
- Pure layer: `ReelLoop.swift` (loop, moves, strip, layout, words) + `ReelPageModel` (what the page asks of the
  engine). The views paint and pass on taps.

## §7 Proofs

Listed with the results in `Docs/euclideous-status-log.md`.

## §8 The review of the reused code (2026-12-23, before building)

Two read-only reviewers over the replay engine and the tape (Paul's standing wish: review code before building on
it). 28 findings; every one that affects a loop or a file is fixed here, with a test (those of the player's
defects carry the finding's number: `review 7`).

**Fixed.** PLAY from the top while looping was silent for as long as the loop had been playing · at the seam the old
note's off came after the new one's on, so the first note of each turn was cut · a silent stretch let the live engine
through · a dense 64-bar loop lost its tail and hung notes · bar lines drifted after a stop, a jump or a relaunch · a
host cycle stranded ringing notes · events on a buffer edge were doubled or lost · a second request wiped out the
first · an engine reset stranded the loop's notes · held notes were missing from a loop and, for a whole session,
from the tape after each visit · CC 120/123 stood in for note-offs · a resize while stopped was lost · loops ran up to
12 samples early · a close heard late undid the next pick · exported notes with no end · notes with no end on the
tape · re-struck and doubled notes · early downbeats in the wrong bar · the whole session read again every second
(speed only: no test) · the wrong tempo header · missing controllers · no time signature · a full disk lost music already saved.

**Not fixed, on purpose or for later.**
- Keeps live in the document: loading a preset replaces them, and in a host they come back without their tape.
  → `Docs/pending-tasks.md`.
- A host that changes time signature in the middle of a song counts its bars from the change. The engine (and so the
  reel) counts bars from the song's start, everywhere.
- Runs recorded before 2026-12-23 keep the bar offset they were filed with.
- Controllers that come in from outside are passed straight on to the host and are not on the tape.
- Controllers other than CCs (pitch bend) are not stated at a loop's start; Fourfold sends none.

## §9 The review of the new code (2026-12-24, before it lands)

Asked for by Paul. Three independent reviewers, none of whom changed a file in the repo: the audio thread, the tape and what is saved, the page against its ferry. Each finding was checked against the code and shown to happen on it, by the reviewer's
probe or by a test that failed before the fix; the three marked * only by reading, or by forcing them. **In a release build with the reel hidden nothing that a host is sent changes** (250 random sessions, 7 million buffers), and no saved session, preset or scene opens or saves differently (128 documents, there and back through 1.1.0).

**The audio thread.** After one visit to the reel a key could stay down at the host for good, with two lanes on one output (§4.4) · the recorder cut such notes to a tick, release builds too (§2.8) · entered anywhere but on its first beat, a loop had the last
one's controllers (§4.6) · a new time signature left a loop off the host's bars · picked while stopped, its pads were not struck when PLAY resumed in place · near its top, a move by part of a bar was silence · a host cycling less than a
bar held the count up for ever · what FOLLOW owed from a stop outlived the page · a resize could leave a note ringing · FOLLOW could strike a key twice at its window · with KEEP PLAYING and the host stopped, held pads did not come back.
**The tape.** Yesterday's controllers in today's loops and files · a short session reopened on a longer window than it was left on · one failed write ended the tape's file for good · the controller index took up to 24 MB in eight hours · the tempo of the run
before, in a file · ALL NOTES OFF as a standing controller · an early downbeat cut off by a stop, in the next run's loop · one damaged keep cost the session, an enormous one crashed the page · a host saving at the very moment the page wrote could replace a session
that was being kept because it could not be read *.
**The page.** Bars of silence taken for the first loop, the player cut off for them · a reset went back to live while the tile said REEL · a bar of another time signature threw the window away · a drag the system took away spoiled the next tap · ALL NOTES OFF kept
from the host · TAPE EMPTY over yesterday's session · a page that closed at the wrong microsecond left the reel playing * · the letters A to D at 8 pt in low rows *.
**Found while fixing them:** a loop that hung over the end of an earlier session ran into the next · a host's cycle whose line is also a buffer's edge could strike the note there twice · in FOLLOW, moved back over the page's edge, controllers
stood where they had been later · picked while stopped, a loop did not start from its top when PLAY resumed in place · in FOLLOW, a kept section of another session stopped the line in the wrong place.
**Reading the fixes themselves once more:** one of them compared every held note with every other one, so a page turn in FOLLOW took the main thread up to 0.3 s on a very dense session; it is 11 ms again, as before the review · a note that ended on the very first
tick of the stretch FOLLOW is handed had no end there (four beats behind the page, where the player never is) · the last stretch of the tape, kept out of the file by a full disk, went in later only if something was played after it.

**Not fixed, on purpose or for later** (`Docs/pending-tasks.md`): the main page is still painted under the reel · the page's own state and the audio unit's reel calls have no unit tests of their own · in FOLLOW the window's early downbeat ends when it did, not that much
later as in LOOP and the file (20 ms at the most) · opened while the host is stopped and KEEP PLAYING runs the engine, the reel silences it.

## §10 The review of the switches, the long windows and the split strip (2027-01-02, after they landed)

Asked for by Paul. Three independent reviewers of this day's work (the third had OUT's drag: `Docs/euclideous-status-log.md`); each finding was shown to happen by their programs or by a test that failed before the fix.

**The player.** An output that came into the window by ×2, +1, FOLLOW or more of the same played with the live engine's controllers, for a turn of the loop, in FOLLOW until somebody moved them: a range has only the controllers of what plays in it, and only a start put them where they stand. Now every change of range does
(`goOn`, `owesControl`), when the host plays; nothing is sent that the host has already · put somewhere in FOLLOW while stopped, then LOOP, then PLAY in place: the pads and the filter of the new place did not come · moved by part of a bar to before the session's first bar, FOLLOW said 0 for where it was · closed while nothing renders, one of a long
loop's two buffers was kept (`tidyReel` asks again).
**The page.** The last notes before the takeover could stay cut off, in the loop and on the rolls: a report can come between the last beat and the note-offs that fall on the bar line, which move the tape's end no further. The tape is read once more as the reel takes over (`complete`) · the split strip drew a window that hangs past the session's end too far
left, and dragged along the lower part such a window moved the picture under the finger · a finger on each part pulled the window back and forth · bars that are not whole beats (7/8) were drawn in two heights.

**Known, not fixed** (`Docs/pending-tasks.md`): two outputs on ONE MIDI channel that play the same key, one of them switched off: on ALL and in MASTER the other's note can be cut short or ring on. The tape has one stream for ALL, and there the two are one note · a window of 1024 bars is read whole four times a second while the count runs, 10 to 29 ms on the iMac.
