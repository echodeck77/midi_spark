# SCENES capture, amendment 2: the progression plays on through a revert
Agreed with Paul in conversation, 2026-12-17. Replaces amendment 1's §2.3 for REVERTS; loads stay as amendment 1 has them. Dev builds only, like the rest of SCENES.

1. **A revert never moves the chords.** The lanes restart from the line and every edit, chord edits included, snaps back; both chord grids carry on from where they are. So the whole progression plays however short REVERT is. An abridged progression is made with STEPS or the grid's own RESTART, before the capture.
2. **A load with RESTART** is a straight switch: both grids start from the lanes' bar line, whatever the two scenes hold. Paul, 2026-12-17: "let's focus on a straight switch first even if that is jarring."
   - Set aside: carry on when both scenes hold the same progression. It was built and tested in the branch's first commit, then taken out.
3. **CARRY** is unchanged: nothing restarts, even when the progression is different.
4. **How a grid carries on.** TIME (and RESTART by BAR): it keeps its own start, so it is where it would be had nothing been touched. LOOP / RIFF: the lanes' own count begins again at the landing, so the grid adds it to the count it had reached. A loop cut short by the landing is not counted.
5. Stop, loop and seek still clear everything: counting from beat 0.

Consequences to know:
- A grid on ADVANCE LOOP whose lane's loop is longer than REVERT does not advance while every revert cuts the loop short: the lane never completes one.
- A delayed lane whose grid counts LOOP / RIFF events holds the chord of the landing until its delay has passed.
