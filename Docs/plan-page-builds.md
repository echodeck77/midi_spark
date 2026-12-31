# PLAN: build the page when it changes, not on every hit

Asked by Paul, 2026-12-31: "tell me if the page redraw is likely to be expensive, especially for low spec iPads? If so then please plan the fix". **Built the same day, on his word ("Let the page slow itself down"; "Yes, start, please"): the status log's entry PAGE BUILDS says what was done, what was left out and what it came to. What follows is the plan as it was written.** The numbers are the simulator's on the iMac (M4), Release, from the log of that day; line numbers are of main `0a50cb40`.

## What it costs

- A hit changes a published value (`fastPoll`, 30 a second), and any published value of `FourfoldModel` builds the whole page again: 4.4 times a second in a new session, 9 with four lanes of sixteenths at 120; the poll allows 30.
- One build is about 14 ms of the interface thread. Worked out, not timed: with every animation off, 4.4 builds a second took 13.7 % of a core and 9.1 took 20.5. A frame at 60 Hz is 16.7 ms, so on the iMac a build takes most of one. An older iPad's processor is slower, so there each should cost one or more frames. Not measured on any iPad.
- What it is not: the larger part. In the dense session about 53 % of a core goes on the interface thread; the builds are about 13 of that and the animations about 33. This plan takes the stutter on each hit and most of the 13. The rest is the frame rate (step 5).

## Why it can't just be turned off

These are read WHILE the page is built, so they are right today only because it is built on every hit:

| What | Where |
|---|---|
| the strips' predicted notes, both parts (8 plans a build: 4 lane cards, 4 for the riff grid's stack dots) | `laneStripPlan` 3415, `stackDotInput` 3788 |
| the held-note rings and rank outlines on the strips, and the dots' held notes | `laneHeldNotes`, passed in at 3743 and 3790 |
| the arrow's current step and hit count (asked frame by frame, but of the page as it was built) | `stripCurrentStep` 3614, `riffLaneFrames` 13766 |
| RIFF tab: the small grid's lit column, and the walk strip's trail | `riffGlyph` 6897, `updateWalkTrails` 7211 |
| STACK tab: the playing chip of ORDER, VOICES and SPREAD; the RANKS pop-up's pass row; DRUM's KIT order | `stackPlace` 9120, `activeChainChip` 9136 |
| the CC traces' hits | `ccLaneHits` 14880 |
| VoiceOver's words for arrows, rails and strips | 13400 on, `euclideousStripHitsPhrase` |

The strips' prediction does not need every hit: where the lane has a walk, it is counted from the lane's lap start (`euclideousFooterPass`), so it changes when the lane starts a new pass.

## The steps (each lands by itself, with its checks)

1. **Measure, and keep the meter.** A launch switch that counts the page's builds and times them, and what each part of a build takes. Baseline: a new session, the dense one, a DRUM one; Fourfold, both Minis. Try one run on EchoPad in Low Power Mode, where its slow cores stand in for an older iPad.
2. **Make a build cheaper; no change to when.** Remember each lane's strip plan and use it again while its inputs are the same (the lane, its partners, the riff, the pool, the lap start). Stop publishing what no view reads: `maskPositions`, `lanesSeqStep`, `strikeEvents` (its one reader, `notesKeyFlash`, has no caller), and `wipeEvents` outside Debug builds. Helps edits and drags too. Lowest risk, so first.
3. **Let the moving parts read live.** The riff steps, hit counts and held notes go into one object that is not published, as `rollLive` and `meters` are. The animated views read it at each frame. The parts in the table that have no animation of their own get a small view that watches only what it shows. The page is still built on each hit, so nothing can go stale yet, and each part can be compared with what it showed before.
4. **Stop building on hits.** The page is built for an edit, a chord or pool change, the transport, and a lane's new pass. For four 16-step lanes of sixteenths at 120 that is once every two seconds in place of nine times a second; short lanes start passes oftener. This is the step with the risk, and by then it is a small change that is easy to take back.
5. **The frame rate, Paul's to decide.** The animations are the larger cost. Options: as now; always 30 a second (measured: about a sixth less); or let the page notice that it can't keep up and drop to 30, then 20, by itself, as the power saver does in Low Power Mode. The last is what I would pick for older iPads: nothing changes on a fast one.

## How it is proven

- The lights must match the sound (Paul, 24 December). For steps 3 and 4 a Debug check compares, at each frame, what each part shows with what a fresh build would show, over random sessions, playing, in MELODIC and DRUM; any difference is a failure.
- Unit tests for the remembered plan: the same as a fresh one over the lane-strip fuzz's documents.
- UI tests: taps, taken drags, undo audit, OUT grid, scenes, Controller (it shows parts of the page in another window), the stack budget, both Minis; the reference pictures; Apple's audit.
- The meter before and after each step. Target for the dense session: under 2 builds a second, and no slower to answer an edit.

## What could go wrong

- A light that nobody listed goes stale. The table came from reading the code, so step 3's comparison has to run before step 4.
- VoiceOver's words for the arrows would be renewed once a pass and not on each hit. I think that is better for a listener, but it is a change.
- The page's state stays in one object, and new parts are `AnyView`-returning functions: the plug-in's 1 MB stack.
