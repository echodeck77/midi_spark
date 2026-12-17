# SCENES capture, amendment 2: the chords play on through every landing
Agreed with Paul in conversation, 2026-12-17. Replaces amendment 1's §2.3 for RESTART. Dev builds only, like the rest of SCENES.

1. **A revert never moves the chords.** The lanes restart from the line and every edit, chord edits included, snaps back; both chord grids carry on from where they are. So the whole progression plays however short REVERT is. An abridged progression is made with STEPS or the grid's own RESTART, before the capture.
2. **A load never restarts them either.** The new scene's grid goes on from the chord number playing (its COLUMN), then moves at its own pace: on chord 5, the new grid's chord 5, wrapped round when it has fewer STEPS. The same rule for RESTART, CARRY and reverts, and whatever the two grids' ADVANCE, RESTART, rate or ROTATE. Tapping the active scene again restarts the lanes, not the chords.
   - Heard and rejected by Paul, 2026-12-17: every load restarting the chords ("not the behaviour I want"). The first build after that placed a new grid "where it would be had it been playing all along"; the review the same evening showed that this loses the place whenever two scenes' grids count different things, and Paul agreed to the rule above.
3. **PLAYHEADS** (RESTART / CARRY) is therefore about the lanes only. The chords start again on stop, loop or seek, or by the grid's own RESTART.
4. **How a grid carries on** (`FourfoldChordOrigin`, taken at every landing by `chordsOriginAtLanding`). TIME at the same rate keeps its own changes; at another rate it changes on the host's multiples of it. LOOP / RIFF: events are counted from the landing on, on top of how far through the chord it was; a loop cut short by the landing is not counted. The count towards a grid's own RESTART waits while a scene without such a restart plays. A grid's own RESTART by BAR that falls on the landing still happens.
5. Stop, loop and seek still clear everything: counting from beat 0. A landing prepared before such a jump is not made; it is prepared again.

Consequences to know:
- A scene with another progression can open on any of its chords, not its first.
- A grid on ADVANCE LOOP whose lane's loop is longer than REVERT does not advance while every revert cuts the loop short: the lane never completes one.
- A delayed lane whose grid counts LOOP / RIFF events holds the chord of the landing until its delay has passed.
