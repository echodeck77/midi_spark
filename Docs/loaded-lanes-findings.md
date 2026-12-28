# LOADED LANES PLAY — what was found (2026-12-24)

Ferry text: `Docs/ferry-loaded-lanes.md`. Branch `fix/load-silent-lane`. Line numbers are those of `main` at `c06ea1ab`, before the fix; "Router", "Kernel" and "AU" are `Router.swift`, `Kernel.swift` and `FourfoldAudioUnit.swift` in `Fourfold/Engine/`, "page" is `Fourfold/Shared/FourfoldRootView.swift`.

## The cause
A lane with FILL on and at least one bar lit is walked by a loop of its own (Router:2853–2925), in the filled bars and in all the others, and that loop lost hits by where the lane's steps fell in the host's buffers. So such a lane could be silent from one
start and play from the next, with nothing in the session to explain it. Four ways, all since `612ce463` (2026-11-12), all in 1.1.0 (18), whose loop is `main`'s line for line, and in the public 0.3.0 (12), whose loop has the same lines (read, not run):
1. **Hits that sound late in their step** (OFFSET between two steps, a fine TILT). The loop looked only at steps that BEGIN in the window (`ceil`, Router:2881) and left a hit that falls after the window for a later one (Router:2899), which never looked back.
2. **The first step after a RESETS (or ALL chain) restart** that falls between two of the lane's own steps (dotted and triplet rates, odd lengths). The origin was read once per window (Router:2853), so a window that began before the restart counted to its end from
   the one before; the new first step was struck only when a window happened to begin on it.
3. **A rhythm that restarts on every step:** each step had the same number, so the dedup (Router:2903) took it for the one just struck, for the rest of the bar.
4. **Below beat 0,** where a host counts in: the restart it counted from was beat 0, still to come, so the slots of a filled bar fell in the wrong places, many at one instant.

The failing tests: `FillLateHitTests` (seven; all seven fail with `main`'s Router: hits missing from 94 of 120 count-ins, 10 of 30 filled bars in one wrong, the other five as below), and for a fault beside it `testAShuffledFillRestartedInTheMiddleReadsNoOtherLanesOrder` (the SHUFFLE row in the table below; 1.1.0's own code fails it too). On 1.1.0 (18)'s own code, before the two count-in tests were written: late hits lost in 34 of 36 cases (OFFSET 0.02 in 64-frame buffers: 0 notes of 30), bars before the fill changed in 72 of 72, the first step after a restart missing in 24 of 30, 7 notes of 24 when the rhythm
restarts on every step, and 4 of 16 random documents changed with the buffer layout.
A blind search found the same thing: 4,000 random sessions on 1.1.0 (18)'s own code, each loaded by the real audio unit with no window, started, stopped and started again. In eight of them an output stayed silent until the second start, as Paul saw it, and in all eight it was a lane with
FILL lit (rough hosts 7160, 10319, 11089, 11541, 11910, 12259, 12397, 12976 of `SessionLoadPairTests`; in 11089 the lane plays nothing from the first start and five notes from the second). None of the eight happens on this branch.
**The FILL walk alone is the cause of all eight:** 1.1.0's code with nothing but that loop changed plays every one of them from the first start.

**It is not proven that this is what Paul heard.** Nobody has looked at that session's FILL, OFFSET, TILT or RESETS. No factory preset meets the fault (63 presets, four buffer layouts, two tempos), so it takes a lane someone set up. If it was something else, the new log line names the lane next time.
The one other road found from a stop to a lane that begins to play: a lane whose rows are at OFF, silent as set, sounded after a stop in the middle of another lane's fill, until that fill was over. A stop leaves nothing of a fill now (`testAFillCutByAStopLeavesNothingForTheNextStart`).

## What the fix changes in saved sessions
1,000 random sessions played from the top for 32 beats, on `main`'s engine and with the first commit, note by note: **156 play differently, every one with a FILL bar lit,** and every one gains hits it used to lose. In 22 of them an output was silent the whole time and is heard now. In 127 nothing else changes.
In the other 29 the hits that are back also change notes round them: RATCH counts its output's hits (22), ANSWER (hidden) follows a lane that plays now (3), a RESETS restart inside a filled bar comes on its beat (3), one single note (1). No session only loses notes.
The other 844 (605 of them with a FILL bar lit) and all 63 factory presets (three buffer sizes, 32 bars) are the same note for note.

## §1.1 What a transport edge resets, and what a load did
"Edge" = a host start or stop (Router:3170–3204). "Load" = a session or preset load as it was (`sceneFlush`, Router:3231–3240, asked for by `flushVoices()`, Kernel:157). "First start" = the first start after a load, which is an edge too. Now: a load does all an edge does
(`Router.forgetRun`, one function for both), and what is marked below.

| State | Edge | Load, before | First start after it, before | Now |
|---|---|---|---|---|
| Sounding notes, the column, canon clock and history, loop origins, the CONTINUE offset | reset | reset | reset | reset |
| RATCH counters and CC (`resetEmitterCC`), CC of the legato part, echo tails, drum live strips | reset | reset | reset | reset |
| Which step each lane struck last (`lastTick`), strum, last generated step | reset | **kept** | reset | reset by a load too |
| The melody's step and last hit number, MASK, the last sounded note, the held riff note | reset | **kept** | reset | reset by a load too |
| LOCK override · ANSWER's run · listened strikes · FILL's owner of the bar · DRUM REPEAT note · DRUM RATE · NOTE VIEW queue | reset | **kept** (LOCK let go by its bumped revision) | reset | reset by a load too |
| The chord HOLD or LATCH keeps, a chord just let go | reset | **kept** | reset | kept by a load: it is the player's |
| The fill a lane is in, FLAT's rank, GAPS' count, a filled drum hit's velocity flag (Router:2907, 5623, 5918, 1074) | **kept** | **kept** | **the old run's** | reset by both |
| The beat a DRUM lane's velocity and gate rows count from (Router:627) | **kept** | **kept** | **the old run's**, for a note ANSWER's TRADE (hidden) hands the lane before its own first step | reset by both |
| The order a SHUFFLE fill drew, in a scratch all lanes share (Router:1044) | **kept** | **kept** | **read past its end** after a RESETS restart inside the fill, where an older or longer fill of any lane had left its own | never read past its end (`euclideousFillSourceStep`) |
| MIDI IN ROOT's transpose | **kept**, by design | reset | 0 | as before |
| MIDI IN's release time (Router:3378), 50 ms on the host's sample clock | **kept** | **kept** | kept | dropped when that clock has gone back |
| The flood limit's count for the beat (Router:3265) | **kept** (new each beat) | **kept** | the old document's, for one beat | reset by a load |
| What was last sent for each controller (Router:1438) | **kept** | **kept** | kept: a repeat isn't sent again | as before |
| Held fingers: TEST, STACK and KIT cells, ribbons, the loop span (Kernel:70–112) | **kept** | **kept** | **still held** | let go by a load |
| Solo, pending rolls, hold overrides (Kernel) | — | set from the new document | the new document's | as before |
| Scenes: start point, queued scene, REVERT baseline, sequence (`resetSceneRuntime`, AU:543) | dropped by the scene clock | reset | reset | as before |
| Free-run (Kernel:553–583): own clock from beat 0, ends half a second after the last key | ends at a start | kept | ends | as before |

## §1.2 From `fullState` to the render thread
1. Host's thread: decode, then twelve steps that bring older sessions up to date (AU:1667–1683).
2. Main (`onMain`, AU:1296: at once on the main thread, else the next turn): the document is replaced, pending edits dropped, `flushVoices()`, `composeOffPage(replaced: true)` (AU:1126: live words, lock revisions, the lane chain), parameters pushed into the tree.
3. One main-queue turn later: `publishNow()` builds and publishes the snapshot (AU:1164).
4. The next render reads it.

- **Before `allocateRenderResources`, after it, or twice:** the same document plays. The box is there before the first render, and the last load wins.
- **While running:** `flushVoices()` was spent by the next render, which could still read the OLD snapshot, so the reset came a window too early or not in the new document at all. Now the snapshot itself says which load it belongs to (`SnapshotBox.documentLoad`), and the reset happens
  in the very window that first reads it.

## §1.3 The leads
- **(a) Leftover runtime state: confirmed as leaks, not as the silence.** Everything marked in the table; all fixed. Scenes, REVERT, RESETS chains, HIT and pass counts, chord grids and ALT come from the position or were reset already.
- **(b) Work that needs the window: ruled out for the silence, with one fault found.** The same notes with the window never made, never opened, open, closed, opened mid-run, and opened and closed mid-run (`run.sh --pagechecks`, called `--page` until it landed). But a page that is only hidden, or open and a quarter of a second behind, wrote the OLD session's
  lanes into the new one: when an old locked lane came back to its state just before the load, and when a scene landed after it. Fixed in the page, since it is the page's own write (§2.3 asks for the engine; nothing there could tell).
  Still the page's alone: free-run (WHEN THE HOST STOPS), and pinning the restart chains of sessions from before 2026-10-19.
- **(c) Host parameters: ruled out.** Item [10] of the pending tasks is about 8x8 State's file. In Fourfold every load road ends with `syncParameterTreeToDocument()` (AU:1410, 1430, 1496, 1692). A host writing the saved values back did rewrite the document (same sound); a value that is already there is no edit now.
- **(d) Shared between instances: ruled out.** By reading (no mutable static on the way; UserDefaults holds page settings only), and by `SessionNeighbourTests`, both ways round.
- **(e) The view wrong and the engine right: not this, but there is a gap.** A lane has a PLAY of its own (`EuclidLine.enabled`, only in the hidden MIX tab). The lane card draws PLAY RIFF and PLAY STACK on although that one is off; OUT draws the lane muted. 22 of the 63 factory presets have such a lane, always lane 4.

## Found and not fixed (outside §2.6 or older than this)
- **In any run, load or no load: while a lane is in its fill, the other lanes sound their steps at OFF too,** until the filling lane's next step outside it; and a filled drum hit that nobody hears leaves the next drum at full velocity. In 1.1.0 as well. One line cures both (`euclideousFillRegionNow` and
  `euclideousFillDrumHitNow` back to neutral at the top of `iterateTicks`). Tried in a copy: 14 of 400 random sessions play fewer notes and nothing else changes; none of the 63 factory presets does (none has a row at OFF). Left alone, because no lane was silent there (§2.6).
- A note struck twice at the same instant when a buffer begins a rounding error before a step (3 of 2,000 random documents, in one odd buffer layout). The reviews of the same day found it too and measured it; its cure waits for Paul on `fix/step-at-buffer-edge`. Its code merges with this branch's without a conflict; two append-only records keep both sides.
- Below beat 0 a roll can repeat a note or not by the host's buffer size: 9 of 300 random documents played through a count-in in two buffer layouts, 2 of them without FILL (those 2 on `main` too, where 33 with FILL differed). Not looked into.
- **ON REST at TIE doesn't carry the note** on a lane with TRANS below 0, or on one that reads its riff position from another lane, when the gate is less than full: the note stops at its own gate, because the look-ahead (`tieLookaheads`) reads the ranks as written and walks the lane's
  own position, and the strike does neither. The stack goes on leaving that pitch out, so until the riff's next note nobody plays it. No load is involved. Run on 1.1.0's own code: the same there.
- What still depends on the host's buffer size: a NUDGE that pulls early, the same-note guard, ANSWER's TRADE and RHYTHM (hidden), and one roll note in 800 documents with fills.
- A lane with FILL lit counts its steps from its last restart, also outside the fill. With dotted or triplet rates and restarts off its grid, that isn't where it plays with FILL off (141 of 800 random documents).
- With a window that was opened once and closed, a host stop doesn't halt the plug-in while keys are held (KEEP PLAYING is switched by the page).
- A start beyond bar 1024 within half a second of a load plays the simple form of a RESETS schedule that has no period, until the audio unit's timer extends it.

## What §3's tests leave out, and why
- The repeats still to come (ROLL, STRUM) of a hit struck before the load aren't there: a lane plays from its next hit. Allowed for one step of the longest lane, two in a fill at ×½; under ANSWER's RHYTHM (hidden) the source lane's steps count.
- Rows at OFF in a session with a FILL, for the leak above: a mid-run load plays them at the lowest value instead.
- RATCH counts from a load and CC glides from the last hit, by their own ferries: a mid-run load begins them instead of joining. ANSWER's PITCH hasn't heard its source yet. FLAT and GAPS can differ until the end of a fill joined halfway; from the next bar on they are right
  (`testAFillJoinedHalfwayIsRightFromTheNextBar`). ROOT keeps the last root across a stop, so a second start is compared with a run that heard the same keys.
- ALT counting HITs, on a stack that plays in the gaps of a lane with FILL lit: a gap follows the last hit struck, and a fill strikes others than the rhythm. After a load in the middle of a run such a gap can be on the other side of ALT until the lane's next
  hit (`testAGapStackInAFillIsOnTheRightSideOfAltFromTheNextHit`). Working that out from the position means walking back through the fills on the render thread; not worth its risk.
- A pitch the riff's TIE has carried on since before the load: the loaded session has struck no such note, so its stack plays the pitch itself, as at a start, until the lane's riff strikes one of its own. Allowed for exactly that long, read from what the engine itself counts as
  carried (`testUnderATiedNoteFromBeforeTheLoadTheStackPlaysThePitchItself`). A STRUM or RUN closes up round the pitch that is left out, which moves its other notes too, so a mid-run load plays stacks under TIE at TOGETHER.
- A lane that borrows a stack for ANSWER's TRADE (hidden) doesn't get the note TIE carries for the lender, so TRADE is left out where a stack plays under TIE. Also on DRUM lanes: a note handed over before the lane's own first step after a mid-run load counts its velocity row from beat 0, not from the lane's last restart.
- A long POLY riff can fill the engine's table of 256 sounding notes, and the reference then refuses notes the freshly loaded session has room for: compared up to the first window with 224.
- Where the flood limit held notes back, a mid-run load is compared from the first window of the next beat.

## Where the text and the code differ
- OUT GRID wasn't on `main` when the work began; it is since the evening, and the branch was moved there. `claude/ferry-load-page-height.md` isn't in the repository. `AudioUnitViewController` is in `Fourfold/AU/FourfoldViewController.swift`; no change was needed there.
- The exceptions table is `RenderInvariantTests.seekExactnessExceptions`. It names CANON, REHARMONIZE and ROOT FOLLOW.
- RESETS chains, the ALL chain, HIT and pass counts and chord grids hold no state: they are worked out from the beat.
- `CLAUDE.md` says Fourfold has no host parameters; the code has 70 (since 2026-11-16).
- `FillRegion.swift` calls a restart inside a fill "deferred"; it took effect at the next buffer. Now it does at its own beat, in the fill as outside it.
