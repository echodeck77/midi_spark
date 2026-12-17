# Ferry — SCENES capture, amendment 1 (approved 2026-12-17)

> §2.3's RESTART holds for loads; for reverts `ferry-scenes-capture-amend-2.md` replaces it: the chords play on.

Paul's decisions and the findings: the end of `ferry-scenes-capture-findings.md`.

```
SCENES capture, amendment 1: RESTART locked to the host, chord grids in the scene

Amends claude/ferry-scenes-capture.md, as built. Paul has played the first build (17 Dec 2026) and found two things: on NOW, a scene change restarts the playheads mid-bar and leaves the lanes out of sync with the host; and a scene restores the key but not the chord grids. Still dev builds only; the flag and everything not named here stay as built.

How to work: Plan Mode first. Report each with file:line before changing anything:
(a) the start point 2.6 added: where it is stored, what sets and clears it, and how each lane's rhythm and melody position is derived from it;
(b) every stored field behind the HARMONY page: both chord grids' contents, each grid's ADVANCE, RESTART and HONOUR RESTARTS, and anything else there;
(c) how each chord grid's position is derived and what it counts from;
(d) a check that the riff grid and the STACK grid do restore on a load today. Paul's report is about the chord grids, but confirm it.
Do not guess; report. Any field in (b) that §2 doesn't place is a DECISION for Paul; leave it out until he answers.

Build order, committing at each green step: (1) the findings; (2) §1 (tests 1–2); (3) §2 (tests 3–7).

SUMMARY
- RESTART counts from the host bar line at or before the load, so a NOW change lands at once and stays in time with the host.
- Both chord grids, with their ADVANCE and RESTART settings, are stored in the scene alongside the key.
- Chord grids follow the scene's playheads setting: RESTART starts them from the same bar line as the lanes; CARRY leaves them where they are.
- A chord edit now shows the edited dot and is reverted by REVERT.

§1 RESTART LOCKED TO THE HOST
1.1 Replaces the first sentence of 2.6's RESTART. The start point is the host bar line at or before the line the load lands on, using the bar length LOCK's grid uses. Every lane's rhythm and melody count from it.
1.2 NOW, mid-bar: the scene lands at once, and each lane plays from the position it would have reached had it started on that bar line. No hit that falls before the landing is sounded; the first hit is the next one at or after it.
1.3 BAR, and every revert, already land on a bar line: their behaviour doesn't change.
1.4 The start point is still cleared on transport stop, loop and seek, and bar-counting chains still count from it. With the transport stopped, nothing changes from the build.

§2 CHORD GRIDS IN THE SCENE
2.1 Scene fields gain: the contents of both chord grids, and each grid's ADVANCE, RESTART and HONOUR RESTARTS settings. They leave 1.3's list of fields that aren't scene fields. The key is already a scene field. MIDI setup stays out.
2.2 Capture, load, the edited comparison, REVERT and the undo rules (3.6) treat these exactly as they treat every other scene field. A control that edits a chord grid, or its ADVANCE or RESTART, counts as a control that writes a scene field for 3.4.
2.3 Replaces 2.7. Chord grid playheads on a load, or on a revert that changed at least one field:
 - RESTART: each chord grid counts from the same start point as the lanes (1.1), whatever its HONOUR RESTARTS setting.
 - CARRY: each grid keeps its position. If the loaded progression is shorter, the position wraps as it does after a hand edit.
 - A grid that follows a lane's LOOP or RIFF follows that lane, as it does today.
2.4 Notes sounding when the chords change finish their gate; notes that start at or after the landing use the loaded chords, as after a hand edit.
2.5 Slots captured before this amendment hold no chord grids. Loading one leaves the chord grids and their settings as they are, and the edited comparison ignores them for that slot. Capturing into it again stores them. No migration.
2.6 The slot thumbnail is unchanged. The header's chord display follows the loaded grids as it follows any edit.

§3 UNCHANGED
The flag; the tab, its settings row and its slots; NOW | BAR; CARRY for lanes; REVERT's lines and its pauses; LOCK wins; Compact; everything else in the capture ferry.

§4 TESTS (macOS target; Router unless marked; the capture ferry's tests still pass, with its test 3's table updated for 2.1)
1. NOW with RESTART: for loads landing 0.25, 1.5 and 3.9 beats into a bar, with bar lengths of 3, 4 and 7 beats, each lane's step and riff position after the landing equal those of the same scene started on that bar line. No hit timed before the landing is sounded. At the next bar line every lane is where that reference is.
2. BAR with RESTART, and reverts: output is identical to the build before this amendment.
3. Chord fields (pure): capture; change every chord in both grids and each grid's ADVANCE, RESTART and HONOUR RESTARTS; load. Every one is restored.
4. Chord playheads: with RESTART, both grids' positions after a load equal those of grids started on the start point's bar line, with HONOUR RESTARTS on and off. With CARRY, their positions are unchanged across the load.
5. Edited and REVERT: one chord edit sets edited; it reverts exactly on the next revert line; a finger held on a chord cell across the line delays it to the first bar line after the lift.
6. Old slot: a slot with no chord data loads without changing either grid or its settings, and edited is false afterwards. After a recapture, test 3 passes on it.
7. Undo: after a chord edit and a revert, neither undo nor redo brings the chord edit back.
```
