# SCENES capture, amendment 2: the chords play on through every landing
Agreed with Paul in conversation, 2026-12-17. Replaces amendment 1's §2.3 for RESTART. Dev builds only, like the rest of SCENES.

1. **A revert never moves the chords.** The lanes restart from the line and every edit, chord edits included, snaps back; both chord grids carry on from where they are. So the whole progression plays however short REVERT is. An abridged progression is made with STEPS or the grid's own RESTART, before the capture.
2. **A load never restarts them either.** The new scene's grids drop in where the progression has got to, the same chords or not: from the landing they are where they would be had they been playing all along. Tapping the active scene again restarts the lanes, not the chords.
   - Heard and rejected by Paul the same evening: every load restarting the chords ("not the behaviour I want"). Built and taken out unheard: restarting only when the two progressions differ.
3. **PLAYHEADS** (RESTART / CARRY) is therefore about the lanes only. The chords start again on stop, loop or seek, or by the grid's own RESTART.
4. **How a grid carries on.** TIME (and RESTART by BAR): it keeps its own start, so it is where it would be had nothing been touched. LOOP / RIFF: the lanes' own count begins again at the landing, so the grid adds it to the count it had reached. A loop cut short by the landing is not counted.
5. Stop, loop and seek still clear everything: counting from beat 0.

Consequences to know:
- A scene with another progression can open on any of its chords, not its first.
- A grid on ADVANCE LOOP whose lane's loop is longer than REVERT does not advance while every revert cuts the loop short: the lane never completes one.
- A delayed lane whose grid counts LOOP / RIFF events holds the chord of the landing until its delay has passed.
