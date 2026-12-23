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

`SessionTape.loopContent(from:to:)` is the ONLY function that says what is in a loop. The roll draws it, the
engine replays it and the files are written from it, so what you see is what you hear is what you export.

- Every note has a start and an end inside the loop. A note still sounding at the end stops there. (The file used
  to have a note-on with no note-off.)
- **A note already sounding when the loop starts** is struck at the loop's start if more than a 1/16 of it is
  left (a held pad); a shorter tail is dropped (a swung or legato note's overhang would be a stray attack). Notes
  are looked for up to 32 bars back.
- Notes are paired per output, channel and pitch; the shortest is one tick (1/960 beat).
- At one instant note-offs come before note-ons.

## §4 The engine

Filled in after the review of the reused code (§8).

## §5 Export

- Five independent toggles: A, B, C, D and MASTER. MASTER on and the outputs off by default. Each one that is on
  makes one file; all are exactly the loop's length. MASTER is always the full mix, whichever outputs are on.
- MASTER is written from the ALL output's own recording (every output on its own channel).
- An output with nothing in the loop makes no file: its toggle is dimmed and not counted. EXPORT shows the number
  of files and is off at 0.
- The toggles choose files. They do not mute anything.
- Files: `Fourfold <date time> bars 9–16 Master.mid` / `… A.mid`, 960 ticks a beat (the tape's own, so nothing is
  rounded), the tempo in force at the loop's start.

## §6 The page

Top to bottom: the **strip** (the whole session, faint activity per output, the loop as a window you drag) · the
**rolls**, one per output, sharing one ruler · the **keeps** row, only when there are keeps · the **controls**.

- A roll has its own pitch range. Left of it: the output's letter and its export toggle.
- An output that has played nothing all session is a thin row, so the others get the space. Judged on the session,
  not the loop: the layout must not jump while you scrub.
- Controls: ‹ › · /2 `8 BARS` ×2 · nudge −1 +1 · KEEP · MASTER · EXPORT n · LIVE/TAPE · ×. One row where it fits, else
  two.
- KEEP stores the exact loop; its chip brings back that exact loop.
- Pure layer: `ReelLoop.swift` (loop, moves, strip, layout, words) + `ReelPageModel` (what the page asks of the
  engine). The views paint and pass on taps.

## §7 Proofs

Listed with the results in `Docs/euclideous-status-log.md`.

## §8 The review of the reused code (2026-12-23, before building)

Filled in when it reports.
