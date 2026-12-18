# SCENES capture, amendment 3: RESTART counts from the host's 4-bar phrase (2026-12-18)

Paul, jamming on the device: with RESTART on, a scene often came in "mid" where he expected it on the count.

**Cause.** Amendment 1 made RESTART count from the host bar line at or before the landing. The position inside the bar came from the host,
but the bar of the tap became bar 1 of every pattern, so a pattern longer than a bar sat wherever in the phrase the tap fell.

**Rule now.** RESTART counts from the host PHRASE line at or before the landing: every 4 bars from where the host started
(`fourfoldScenePhraseBars`, `fourfoldSceneStartBeat` in `RestartSchedule.swift` - the one function). A tap in bar 3 of a phrase gives bar 3 of
the pattern. The landing itself (NOW / BAR) is unchanged; CARRY, REVERT timing and the chord grids (amendment 2: they run on) are unchanged.

- Fixed at 4 bars, no setting (Paul: "see if I can get away with not having a setting").
- In the first phrase the start point is 0, as in the first bar before.
- A pattern longer than 4 bars restarts at each phrase line it is loaded in; one that does not divide 4 bars is cut at the phrase line.
- Chords-as-phrase (count from the progression's start) was discussed and left for later.
- No indicator of the phrase yet (talked through, not planned).

Proof: `FourfoldScenesRouterTests.testNowWithRestartCountsFromTheHostPhraseLine`.
