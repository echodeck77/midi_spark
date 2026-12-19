# SEQ v2: a second read for ease and fun

From Claude Code, 19 Dec 2026, for Paul to carry to Claude desktop with `Docs/ferry-seq-v2-reply.md`.
Paul has agreed all eleven recommendations in that reply (D1–D11). This note assumes them.

**Short version.** The playing side is close to fun already. The building side is correct but slow, and the most playful feature, recording a take, is two levels down and hides the lanes while you use it. Twelve changes below; the first five matter most.

## What is already right
- One job per surface: build in the editor, play on the tab.
- The now tile: bars left, in big figures, is the thing a player looks for.
- Whole-bar rows and bar-line jumps: nothing a player does can land out of time.
- A take that plays itself back the moment REC is released.
- Previews that never touch what is saved.

## The five that matter most

**R1. Put REC where you play.**
As written you arm REC in the editor, which covers the lane cards, then perform on the SCENES tab. So you record a jam without seeing the lanes play.
Proposed: a REC dot on the SCENES tab's top row. It works with the editor closed, and the take no longer ends because the editor closes. The editor keeps its REC button as a second way in.

**R2. A take starts with what is already playing.**
As written nothing is recorded until the first tap, so the section you were on when you armed is lost, and tapping it writes nothing.
Proposed: if a captured, unedited scene is playing when you arm, row 1 is that scene from the next bar line. Otherwise the take waits for the first tap, as written.

**R3. An empty sequence offers a way to start.**
As written, with no playable row the tab shows two empty tiles and only EDIT acts.
Proposed: the tab then shows two buttons in the tiles' place: FILL (one row per captured scene, 4 bars each, which is today's SEQ TEST) and REC. One tap gives a playing song.

**R4. Setting a scene moves on to the next row.**
As written, building eight rows is: tap a row, tap a scene twice, tap the next row, and so on.
Proposed: after a set, the selection moves to the following row. Tap row 1 once, then double-tap scenes in order.

**R5. Make picker mode impossible to miss, and tie it to the editor.**
The SCENES tab changes meaning when a row is selected: a tap previews and snaps back, and a double tap overwrites a row. A player who forgets a row is selected will think scene loading is broken.
Proposed:
- While it is a picker, the SCENES tab's top row is replaced by one line, "ROW 5", with a cross that deselects.
- The previewed slot's ring pulses until it is set.
- SCENES is a picker only while the editor is open. Closing the editor always returns it to normal.

## Seven smaller ones

**R6. Hear a row from the editor.** "The editor never jumps the song" means that to check row 7 you close the editor, change tab, tap a pad and reopen. Proposed: a play-from-here button in the header, which is the waiting jump to the selected row.

**R7. Pads say which scene they are.** A number and a length bar don't tell row 9 from row 10 mid-song. Proposed: each filled pad carries the small thumbnail under its number. And a tap on the playing pad restarts it on the next bar line (the engine already does this).

**R8. "After this row".** A pad tap always cuts in on the next bar line. The commonest live move is "finish this section, then go there". Proposed: a two-way switch beside the pads, BAR | END, like SCENES' NOW | BAR. END waits for the playing row's last bar. It defaults to BAR.

**R9. Insert and remove rows.** Sixteen fixed places with no insert means adding a section in the middle is done with jumps, which is a puzzle. Proposed: INSERT (rows below move down while row 16 is empty) and a clear that closes the gap, with every next renumbered to follow.

**R10. Bars in musical steps.** From 4 to 32 is twenty-eight presses, or a hold. Proposed: minus and plus step by one, and two more buttons halve and double.

**R11. Leave the mutes on the lanes.** With D1 the live mute is each lane's PLAY switch, which is already on every lane card, at full size. Proposed: the now tile's lane quarters show the state (dimmed when a lane is off) but take no taps. That removes the 23 pt targets.

**R12. Show what will not act.**
- While REC is armed, dim run, bars, next and clear. The ferry says nothing else changes colour, but a button that silently ignores a tap reads as broken.
- While the host is stopped, dim the pads.
- When row 16 has begun, REC shows that the take is full.

## What I would leave alone
- Two taps to set a scene. The preview earns the extra tap.
- Whole bars only.
- No overdub or punch-in in this version.
- The ribbon in row order.

## Cost
All twelve are small except R8 and R9, which are medium. None needs new engine machinery: R6, R7 and R8 ride the waiting jump, R3 is the existing SEQ TEST, and R1 and R2 only change where and when a take starts.
