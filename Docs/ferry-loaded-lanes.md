# FERRY: LOADED LANES PLAY (raw text, from Paul 2026-12-24)

What was found, and where the text and the code disagree: `Docs/loaded-lanes-findings.md`. Branch `fix/load-silent-lane`, cut from `main` once OUT GRID was on it. Nothing in the text was changed.

---

```
FERRY: LOADED LANES PLAY: after a session reload, every lane that is on sounds from the first start, without waiting for a second stop and start

Bug report from Paul, 2026-12-24, in chat. This is a find-and-fix ferry: reproduce first, then fix. Names come from earlier ferries and may be old; search for them, don't trust them. Where source disagrees with this text, source wins; report each difference. Do not guess; report.

Branch: fix/load-silent-lane. The build in Paul's screenshot has the OUT tab, so branch from main if main has OUT GRID, otherwise from the branch that build came from; say which. Push it; merge nothing and ship nothing until Paul says. Don't touch the 1.1.0 build in submission, but find out whether it has this bug and put that first in your reply.
Can run beside PAGE HEIGHT (claude/ferry-load-page-height.md). They may both touch AudioUnitViewController; keep changes there small.

WHAT PAUL SAW
- An AUM session with two Fourfold instances, reloaded: one MELODIC, playing in the background; one DRUM, which he was using. He hadn't touched the MELODIC one since the reload.
- He pressed stop in AUM. When he started again, another of the melody lanes began to play.
- He believes the lane was right to play, because the interface shows it on. So the fault is the silence before the stop, not the note after it.

WHAT HIS SCREENSHOT SHOWS (the MELODIC instance, stopped at 6:4, after the restart)
- PLAY RIFF and PLAY STACK drawn on for all four lanes. HOLD and LATCH off.
- Lanes 1, 2, 3, 4 routed to outputs A, B, C, D, one each. All four lanes have the same pool (D4 F4 A4 live).
- So if things stood the same before the stop, neither a shared output nor an empty pool explains one lane being silent alone.

NOT KNOWN: which lane; riff, stack or both; whether that instance's view was open before the stop; whether AUM's transport was running during the reload. Cover every case.

THE CLUE: a stop and start cured it. Something is set or cleared at a transport edge that a session load leaves wrong. List that difference in full before reading anything else.

§1 FIND IT (report with file:line)
1.1 Every piece of engine and Kernel state that a transport stop or start sets, clears or rebuilds. Beside each: what a session load does to it, and what the first start after a load does.
1.2 Every step between the host setting fullState and the render thread playing the new document: order, threads, and what happens when fullState arrives before allocateRenderResources, after it, twice, or while running.
1.3 Leads, most likely first. Confirm or rule out each:
 (a) Runtime state left over or never set on a load: the scene start point, a scene queued on BAR, the REVERT baseline, RESETS chains and the ALL chain, HIT and pass counts, chord grids waiting to start, FILL and ALT state, ribbon holds, solo.
 (b) Work that only happens once the view exists or is on screen: publishing the snapshot, a poll, onAppear. A background instance may never open its view.
 (c) Host parameters: AUM may write its saved parameter values back after fullState. Pending tasks item 10 says the real load paths never resync the parameter tree; say whether that was ever fixed.
 (d) Anything the two instances share if they run in one process: a static, a singleton, UserDefaults. Paul was editing the DRUM instance at the time.
 (e) The view is wrong and the engine right. The saved document decides which.
1.4 Reproduce it as a failing test before changing anything. If §3 can't reproduce it, don't ship a guess: land the tests and §2.5, and report what you ruled out.

§2 THE FIX
2.1 The rule: after a session or preset load, what plays is decided by the loaded document and the host's position, and by nothing that happened before. The first start after a load plays exactly what every later start from the same position plays.
2.2 Loaded while running: every lane that is on plays from its next hit, at the position it would have had if the document had been there all along. Notes sounding from the old document get their note-offs.
2.3 Fix it in the load path or the engine, never in the view: it must hold for an instance whose view is never opened. If a load and a transport start need the same reset, give them one function.
2.4 Loading a scene is not a session load. Scene loads, REVERT and CARRY behave as built.
2.5 Diagnostics: on each session load and each transport start, log one line from the main thread: for each lane, PLAY RIFF and PLAY STACK (DRUM and KIT on drum lanes) in the document and in the snapshot the engine is using, plus a count of mismatches. Nothing new logs, allocates or locks on the render thread.
2.6 No stored field changes, no conversion on load, no interface change. The only sessions that may sound different are ones where a lane that is on was silent.

§3 TESTS (macOS; drive the real load path, headless, with no view. If the AU class can't be reached from the tests, report the smallest change that would allow it.)
Reference: a fresh engine holding document B, started at bar 1, 32 bars, as the goldens are made. Chance and other state-carrying features follow the existing exceptions table.
1. B loaded before allocateRenderResources, after it, and twice; then started. Each equals the reference.
2. Load, start, stop, start: the second run equals the first.
3. B loaded over a different document A that has been playing, with A's lanes off, soloed, muted, mid-fill, in ALT, latched, with a scene queued and with REVERT on. Then started: equals the reference.
4. B loaded while running, at several points in a bar: from the load on, equals the matching slice of the reference. Nothing is left sounding.
5. One part on at a time, each of the four lanes, riff and stack, drum and kit: it sounds on the first start.
6. Two instances in one process: one MELODIC, one DRUM. Each renders the same alone as it does while the other loads, plays, stops and has every control changed at random. Both ways round.
7. The view never created, created before the load, and created after the first start: the output is the same.
8. The host writes back its saved parameter values after fullState: nothing changes.
9. Tests 1 to 4 over at least 10,000 random pairs of documents. Failures print a seed that reproduces them.
10. Every golden is unmodified. Existing tests pass; list any you change, with why.

§4 ACCEPTANCE (check each against this text before calling it done)
- The cause is named, with the failing test that showed it, or §1.4's report is given instead.
- A reloaded session plays every lane that is on from the first start, with its view never opened.
- Nothing done in one instance changes what another plays.
- Every golden is unchanged.
- The branch is pushed, not merged and not shipped.

§5 DEVICE-OWED (one line in Docs/euclideous-device-verification-debt.md)
- In AUM: save a session with a MELODIC and a DRUM instance, all four melody lanes on. Close AUM, reopen it, press play without opening the MELODIC instance. All four lanes play. Stop and start: the same four play.

§6 REPORT BACK (in your reply)
1. Whether 1.1.0 has the bug, and how a user would meet it.
2. The cause, in two sentences, and the fix commit.
3. 1.1's table, and each lead in 1.3 confirmed or ruled out.
4. Any other state the tests found leaking across a load or between instances.
5. Anything in this spec that contradicted the code, and the branch's last commit.

Out of scope: scene loading; new controls; refactoring beyond the fix; anything not named here. When done, update the status log and pending tasks on the branch.
```
