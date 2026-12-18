# SEQ ferry 1 of 2: findings and plan (thumbnails v2, scheduling in the audio unit, the SEQ engine)

**TL;DR.** The ferry can be built, with six corrections. The biggest: a scene can't be "kept ready" per slot, because a prepared scene is built for one start bar, so the audio unit must build each box's landing a little ahead. Nothing is built yet.

## Context

Ferry 1 replaces the slot thumbnails, moves all scene-load scheduling from the page into the audio unit, and adds a 16-box sequence that loads scenes on bar lines. Ferry 2 (the tab) is not part of this. Everything below was read on main at `3916c377`, which is two landings past the ferry's `22f125e8`: it includes amendment 3 (RESTART counts from the host's 4-bar line).

## Paul's decisions (18 Dec 2026)

1. **Chords restart at a box start under RESTART.** Still behind one switch in code.
2. **After a seek or loop while playing,** the old scene carries on for the few hundredths of a second the build takes.
3. **A scene tapped by hand inside a box** counts its lanes from the box's first bar, not the host's 4-bar line.
4. **While stopped, an edited scene is left alone.** The right box loads on the first bar after play. An unedited scene still follows the host position while stopped.

## Findings

**(a) Scheduling today**
- All three kinds are decided by the page: `FourfoldRootView.swift:151` (timer) → `fastPoll` `:1332` → `sceneTick` `:1232` → `FourfoldSceneDirector.tick` (`FourfoldScenes.swift:303`).
- The audio unit's own timer runs every 0.5 s (`FourfoldAudioUnit.swift:1061`). For scenes it only drops a dead start point and adopts a landing nobody wrote down (`:1071`, `adoptOrphanedLanding` `:522`).
- The director needs five things only the page has today:

| Input | Where it lives now | What the move needs |
|---|---|---|
| Finger held | Page → `setSceneHeld` (`:1225`) | Already reaches the audio unit |
| Edit still arriving ("settled") | Page clock (`:1246`) | Audio unit times its own `sceneRev` |
| Paused (random, lock, Compact) | Page (`:400`, `m.scenePaused`) | Page tells the audio unit; closed page = not paused |
| Solo masks, lock revisions | Page arguments to `stageScene` (`:1253`) | Audio unit keeps the last ones published |
| Undo history | Page (`sceneCommit` `:1264`) | Stays on the page; see (c) |

**(b) Preparing a slot**
- `stageScene` (`FourfoldAudioUnit.swift:463`) builds one whole `SnapshotBox` from the slot's fields.
- The box is built for one start bar: the restart schedule and both chord schedules take it (`SnapshotBuilder.swift:153`, `:223`), and the chord origins depend on what is playing at the landing (`landingStart` `:486`).
- **So a slot cannot be kept ready.** A landing is ready only for one scene on one bar line after one known predecessor.
- Only one landing can be staged at a time (`store.stage`), and the render thread only swaps to it (`Router.swift:249`).

**(c) Revert undo rule as built**
- A load is one undo step, marked (`sceneRecordStep` `:1284`). A revert is no step and rewrites the history so its edits can't come back (`fourfoldSceneRewriteHistory`, `FourfoldScenes.swift:284`).
- With the page away, the audio unit keeps one undo marker and one adopted landing (`sceneOrphanStep`, `sceneAdopted`, `:520`). That is enough for one landing, not for several of different kinds.
- The history itself lives in the page. If the page was never created, there is no history to repair.

**(d) Host bar count**
- The kernel reads the host's beat and time signature each render (`Kernel.swift:384–401`). A bar is beat ÷ bar length; the host's own bar number is not read. LOCK and RESTART use the same value (`restartBarBeats`, `FourfoldAudioUnit.swift:34`).
- Stop, loop or seek: `Router.swift:2862` kills the start point and moves `sceneRun`; a landing prepared before it is not landed (`:251`).
- A time-signature change mid-song moves every bar line, since bars are counted from beat 0.

**(e) What a scene holds per lane**
- **Mode:** `EuclidLine.laneMode` (`Models.swift:893`), per lane; `.kit` reads as drum (`:897`).
- **Melodic parts:** RIFF plays when `riffOn` (`:393`); STACK when `notesOn` (`:592`) and it has lit notes (`:441`).
- **Drum parts:** in code they are **DRUM** (the lane's riff part) and **SWAP** (the second drum, `swapOn` `:904`). The ferry's "kit" is SWAP. The header masters (`drumMaster`, `swapMaster`, `:5017`) are not in scenes.
- **Density:** RIFF and DRUM = `pulses ÷ steps`, as today (`ScenesPanelLayout.swift:28`). STACK is cheap: it sounds on hits, on rests or both (`notesWhen`, `:1419`). SWAP is cheap only when it counts HITS (`swapHits ÷ swapOf` of the lane's hits); for MISSES, PASSES or a custom pattern I'll use the same fraction and report it as approximate.

## Where the ferry contradicts the code

1. **4.1 "kept ready"** is not possible as (b) shows. I'll build each landing about a bar ahead instead.
2. **4.5 and tests 10–11 "at once".** Play from stopped is exact. After a seek or loop while playing, the box lands roughly 30–80 ms late (decision 2), so "nothing from the scene loaded before" can't hold there.
3. **4.4** changes per decision 4.
4. **4.9** changes per decision 3; it also overrides amendment 3 while SEQ runs.
5. **2.4 against 5.1.** `fourfoldSeqOn` is not an undo step, but SEQ TEST turns it on inside one. Undoing SEQ TEST will restore the boxes and leave SEQ on.
6. **4.6** says the chord restart is unconfirmed. Paul has now chosen it (decision 1), though not yet by ear.

## Approach

**Thumbnails (§1).** One pure function in `ScenesPanelLayout.swift` returns the marks for a scene at either size; `ScenesPanelViews.swift` only paints them. The track colour comes from the design tokens through `Color.fourfoldThemed`.

**Scheduling in the audio unit (4.1).**
- The director moves into `FourfoldAudioUnit`, driven by its own main-thread timer at about 30 Hz while the flag is on and something could land. The page keeps sending taps and settings, and reads the queue back.
- The audio unit commits its own landings. It keeps an ordered list of what landed while the page was away, replacing the single marker.
- On opening, the page replays that list through its existing `sceneCommit` logic, then refreshes as `sceneAdopt` does.

**Model and walk (§2, §3).** New engine file `FourfoldSeq.swift` (added to `project.yml`): the boxes, `fourfoldSeqOn`, and a pure walk that stores lead-in and cycle lengths. Reuses `fourfoldSceneStartBeat`'s bar arithmetic.

**SEQ loads (§4).**
- The director gains a third kind, `.seq`, staged for the next box start with the box's first bar as the start point. It is treated as a revert for undo.
- Chords: `fourfoldSceneChordsCarried` gets a "from the top" branch, used only for a box start under RESTART, behind one constant.
- After a stop, loop or seek the director stages the box at the new position, late landing allowed.
- SEQ follows the host's bars only. In KEEP PLAYING free-run it loads nothing.

**Main files:** `FourfoldScenes.swift`, `FourfoldSeq.swift` (new), `FourfoldAudioUnit.swift`, `Router.swift` (small), `ScenesPanelLayout.swift`, `ScenesPanelViews.swift`, `FourfoldRootView.swift`, `Models.swift`, `project.yml`.

## Build order

One landing on main per slice, each after its own checks.
1. Findings saved to `Docs/`, with the ferry.
2. Thumbnails v2 (test 1).
3. Scheduling in the audio unit for today's loads (tests 2–3). This is the riskiest slice.
4. Model and walk (tests 4–9).
5. SEQ loads (tests 10–17).
6. SEQ TEST button and switch in the cog.

**Estimate:** about four to five hours of my time across the slices, mostly builds and test runs. Slice 2 can be on the iPad within the first hour.

## Where this may differ from what you expect

- **Each box start discards uncaptured edits,** as a revert does (4.2).
- **A box start costs main-thread work** every time, even for the same scene. With one-bar boxes and complex restart chains this may be heavy; I'll measure it.
- **Tests 2, 3, 15 and 17** need a real audio unit or the app, so they go in `FourfoldScenesTests` and `FourfoldScenesUITests`, not pure-function tests.
- **Solo with the page never opened** is off, since solo isn't saved.
- **The small thumbnail** is built but not shown anywhere until ferry 2.
- **Hand taps outside SEQ** keep amendment 3's 4-bar line.

## Verification

- Ferry tests 1–17, with tests 10–11 reworded per contradiction 2.
- Existing `FourfoldScenesTests`, `FourfoldScenesRouterTests` and the six `FourfoldScenesUITests` must pass unchanged after slice 3, since behaviour with the page open must not move.
- Golden comparison against main after slices 3 and 5 (flag off and SEQ off must be identical).
- `CONFIG=Release … --alloc` at zero, with SEQ box changes added to its landings.
- Release build compiles and shows no SEQ controls.
- Full suite once before each landing; signed Debug build to EchoPad after slices 2, 3 and 6.

**For Paul on the iPad:** the new thumbnails; scene taps and REVERT with the plug-in window closed in AUM; then SEQ TEST with four scenes, including pressing play from mid-song and looping.
