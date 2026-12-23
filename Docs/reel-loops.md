# REEL LOOPS — pick a loop, hear it, export it (2026-12-23)

Plan of record for the reel from this ferry on. Supersedes the PAGE GRID and the screen of
`Docs/reel-v3-paged-looper.md` (§0, §1.3–§1.6, §3); its live → loop behaviour (§1.1, §1.2, §1.7–§1.10)
stands unless a section here says otherwise. Built on the session tape (`SessionTape.swift`).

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

**The reel stays in Debug builds only** (`euclideousReelVisible`) until Paul has tried it. The TAPE records
in release builds too, so everything in §2 ships.

## §1 The loop

1. A **loop** is `(startBar, bars)`: whole bars of the tape, 1…64 long. It is the one thing the reel shows,
   plays and exports (`ReelLoop`).
2. **Default length** (`reelDefaultLoopBars`): once round the chord grid the lanes are playing —
   steps × rate; a RESTART every n BARS cuts it to n bars unless n is a whole number of rounds. Rounded UP to
   whole bars. Both grids in use ⇒ the longer. A grid that moves or restarts on a lane's LOOPS or RIFFS has no
   fixed length and is left out. Nothing left ⇒ 8 bars (the chord grid's own default: 8 steps, a bar each).
3. **The grid is the loop.** There is no separate page grid: the loops you can step to are the shown loop
   moved by whole loop lengths. From the first loop (bars 1–8) the next is 9–16, and so on.
   - **Step** ‹ › and **scrub** (a drag along the strip): whole loop lengths. Never before bar 1; never past
     the loop the tape is being recorded into (the LIVE loop).
   - **Nudge**: 1 bar. The grid moves with it: 2–9 steps to 10–17.
   - **/2, ×2**: the START stays where it is. An odd length halves UPWARDS (5 → 3): always whole bars.
     1 bar is the floor; ×2 stops at 64.
4. **Which loop it opens on**: the one being recorded, on a grid counted from the song position the host
   counts from (its bar 1) in the CURRENT run of the transport, so a loop starts where the chord progression
   does. In a session played once from the top that is bars 1–8, 9–16 …. After a stop and a restart the loops
   line up with the new run. A loop that would start before the tape does starts at bar 1.
   Stopped exactly at a loop's end ⇒ the loop just finished, not an empty one.
5. **PLAY pressed again while the reel shows the live loop** re-seats it on the new run by the same rule. A
   loop you are LOOPING stays put, and starts from its top.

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
5. The run's start marker carries its shift in bars, so §1.4 also works on a session restored from disk.

## §3 One loop, one content

`SessionTape.loopContent(from:to:)` (`ReelLoopContent.swift`) is the ONLY function that says what is in a loop. The
roll draws it, the engine plays it and the files are written from it, so what you see is what you hear is what you
export.

- Every note has a start and an end inside the loop. A note still sounding at the end stops there. (The file used
  to have a note-on with no note-off.)
- **A note already sounding when the loop starts** is struck at the loop's start if more than a 1/16 of it is
  left (a held pad); a shorter tail is dropped (a swung or legato note's overhang would be a stray attack). Notes
  are looked for up to 32 bars back.
- **A hit nudged early belongs to the bar it is meant for.** Negative FEEL or NUDGE sends a downbeat just before its
  bar line. The Router tags each strike with the beat it is meant for (`markOnset`, no change to the output), the
  recorder marks the ones that cross their bar line (`TapeEvent.isEarly`), and a loop starts with its own early
  downbeat, moved onto the line, and does not end with the next bar's.
- **A stop ends every note**, whether or not its note-off was filed (a reset, KEEP PLAYING and a killed app each lost
  some). After a jump or a new time signature notes ring on: the stop marker says which it was.
- **Controllers** are stated at the loop's start with the value they stood at, however long ago it was set (the
  engine sends one only when it changes), on the channels that play in the loop.
- Notes are paired per output, channel and pitch, in the order they were filed; the shortest is one tick (1/960
  beat). At one instant note-offs come first.

## §4 The engine (`ReelLooper.swift`)

1. **Hand-over.** The main thread hands the render thread a whole range and a request; two buffers change places
   under one atomic word. Nothing is copied or allocated on the render thread and a loop has no size limit. A newer
   request replaces one not taken yet, except that more of the same range (`fill`) keeps the request it came with.
   Requests: `arm` (live, loop at the range's end) · `show` (loop now, same place in the loop) · `slide` (the edges
   move, playback carries on from the same place on the tape) · `fill` · `leave`.
2. **Position** is host beat − anchor, never accumulated. Windows are cut at one shared number, so an event on the
   line between two is played once, however the host rounds.
3. **The seam** lets go of everything that rings, then strikes the new turn's first notes, on the same sample.
4. **`ReelWire`** is the last stop before the host for the live engine and the loop. It knows which keys the HOST has
   down, so a change-over ends exactly those, with real note-offs (no CC 120/123), and which keys the LIVE engine has
   down, so going back to live strikes again what it has been holding for a bar or more. Until a loop has played, it
   only watches: the stream is untouched.
5. **The live engine keeps running, unheard, and keeps its voices.** Nothing the reel does reaches the tape.
6. **Jumping into the middle of a loop** strikes at once what has a bar or more left to run (a pad, a drone);
   anything shorter waits for its next turn.
7. **The transport.** Stop lets go once. Resume in place carries on. PLAY from elsewhere starts the loop from its
   top, on the host's bar. A host that cycles whole bars is played straight through; any other jump goes on from the
   nearest place that is on the host's bars.
8. A silent stretch is silent. A PANIC reaches the host while a loop plays. An engine reset lets go and goes back to
   live; an open page asks again.
9. The page is level-triggered (`ReelPageModel.poll`): it compares what it wants with what the engine reports and asks
   again when they differ on two polls running.

## §5 Export

- Five independent toggles: A, B, C, D and MASTER. MASTER on and the outputs off by default. Each one that is on
  makes one file; all are exactly the loop's length. MASTER is always the full mix, whichever outputs are on.
- MASTER is written from the ALL output's own recording (every output on its own channel, one clean stream), not
  from the four outputs merged.
- An output with nothing in the loop makes no file: its toggle is dimmed and not counted. EXPORT shows the number
  of files and is off at 0.
- The toggles choose files. They do not mute anything.
- Files: `Fourfold <date time> bars 9–16 Master.mid` / `… A.mid`, 960 ticks a beat (the tape's own, so nothing is
  rounded), the tempo in force an eighth into the loop (a change on its first bar line is filed a buffer late), a
  time signature unless it is 4/4.

## §6 The page

Top to bottom: the **strip** (the whole session, faint activity per output, the loop as a window you drag) · the
**rolls**, one per output, sharing one ruler · the **keeps** row, only when there are keeps · the **controls**.

- A roll has its own pitch range. Left of it: the output's letter and its export toggle.
- An output that has played nothing all session is a thin row, so the others get the space. Judged on the session,
  not the loop: the layout must not jump while you scrub.
- Controls: ‹ › · /2 `8 BARS` ×2 · nudge −1 +1 · KEEP · MASTER · EXPORT n · LIVE/TAPE · ×. One row where it fits, else
  two.
- KEEP stores the exact loop; its chip brings back that exact loop.
- VoiceOver: every control is labelled and the strip is one adjustable value ("bars 9 to 16, looping"). While the reel is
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
- Runs recorded before this update keep the bar offset they were filed with.
- Controllers other than CCs (pitch bend) are not stated at a loop's start; Fourfold sends none.
