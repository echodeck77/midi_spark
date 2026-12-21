# FERRY: SCENES: PUNCH, LANE LOADS AND EDIT (v2 feature, dev builds only)

Saved verbatim as Paul pasted it on 2026-12-21. The reply is `Docs/ferry-scenes-punch-reply.md`. Nothing is built.

---

FERRY: SCENES: PUNCH, LANE LOADS AND EDIT (v2 feature, dev builds only)

Ratified by Paul, 2026-12-21, from the "SCENES · capture, punch, edit" artboard on the "Fourfold SCENES tab" canvas (Claude desktop). The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase.

Build it on the SCENES tab as built: claude/ferry-scenes-capture.md, its amendments 1 and 2, thumbnails v2, and SEQ mode (claude/ferry-seq-mode.md and its amendment 1). Claude desktop has not seen the code or Docs/ferry-scenes-capture-amend-2.md. Where this text contradicts a decision of Paul's that it doesn't name, report it; don't override. Every part it doesn't name stands. Same flag, same branch rules, not in Compact.

Paul's aims, from chat: he uses SCENES as a performance tool more than for replay, and wants to play it like pads. Holding a scene should punch it in, and letting go should bring back what was playing. One lane should be able to jump to another scene while the others carry on. He wants to delete and move slots. Capturing must stay quick, but a tap must never fill a slot. Nothing that can destroy a scene should be reachable while playing. None of this is wanted on the SCENES grid in SEQ mode.

Sizes are pt at the reference panel, 390 × 332 with its tab strip. Source wins on every existing value; report each difference. Text never shrinks. Colours are named by the app's tokens (light mode exists). Labels and values only: no explanatory text anywhere.

REPLY FIRST, addressed to Claude desktop, for Paul to carry back, before building anything:
(a) every place this text contradicts the code or a decision;
(b) the three DECISIONS below (1.6, 1.10, 4.6), each with your recommendation;
(c) anything here that can lose work, land out of time or leave a note stuck;
(d) the slot height that 5.1 gives at every FULL size, and whether thumbnails v2 still fits.
Then build.

How to work: Plan Mode first. Report with file:line before changing anything:
(a) the SCENES tab as built: every frame, the slot's gesture handling, and how the tap and the 0.6 s hold are told apart;
(b) how a load is prepared and landed, and whether the smaller FROM's lane overlay (SEQ mode amendment 1, A6) can be called for a live load;
(c) the lane field list that overlay uses (4(f) of your SEQ mode reply);
(d) the start point: where it is stored, and whether it can be kept per lane, saved and put back;
(e) the baseline a row start holds for REVERT and the "edited" dot (D3), and whether a hand load can hold one the same way;
(f) every place a slot index is stored: the active scene, a queue, rows, FROM sources, a take, previews;
(g) what the walk does with a row whose scene slot is empty. Until now a filled slot could never become empty.
Do not guess; report.

Build order, committing at each green step: (1) the findings and the reply; (2) §1 (tests 1–5); (3) §2 (tests 6–11); (4) §3 (test 12); (5) §4 (tests 13–17); (6) §5 (test 18); (7) §6.

SUMMARY
- A new row between the settings row and the slots: four lane chips and an EDIT button.
- Tap a filled slot: load it, as now. Hold it: punch it in until the finger lifts.
- With lane chips lit, a tap or a hold moves only those lanes. Each slot shows which lanes are playing from it.
- Capture stays a 0.6 s hold, but while playing it works on an empty slot only.
- EDIT: drag a slot to move it, swap it, or drop it on the bin to delete it; hold one to capture over it. No touch plays a scene in EDIT.
- The SCENES grid in SEQ mode is unchanged.

§1 LANE LOADS
1.1 Lane chips: four toggles, lanes 1 to 4, any combination. Runtime state: not saved, not an undo step, all off when a session or preset loads. None lit and all four lit mean the same thing: the whole scene.
1.2 Lane sources (new): for each lane, the slot its lane fields were last loaded from, or none. Session-level, stored and decoded by the rules of the capture ferry's 1.1. A whole load or a capture sets all four to that slot. A lane load sets the lit lanes. A row start sets all four to the row's scene, and a FROM lane's to the FROM's slot. Hand edits don't change them.
1.3 A lane load is a tap on a filled slot with one to three chips lit. The slot's lane fields for the lit lanes, as (c) lists them, are laid over what is live and land together as a load does, under NOW | BAR as set. Nothing else changes: the riff and STACK grids, the key, the chord grids, the session-wide fields and the emitter panel stay as they are. Lane fields that name other lanes name the live lanes. Build it on the FROM overlay if (b) allows; report if not.
1.4 Playheads. RESTART: only the loaded lanes count from the start point of capture amendment 1, 1.1; the other lanes keep theirs. That needs a start point per lane: report its cost before building it. CARRY: nothing moves. A lane load never moves a chord grid.
1.5 fourfoldActiveScene is not changed by a lane load. It stays the slot last loaded whole or captured: the home slot, whose copy holds everything a lane doesn't own.
1.6 Baseline. After a lane load, the baseline for "edited" and REVERT is the baseline before it with those lanes' fields replaced by the slot's. Hold it as a row start's baseline is held (e). A lane load doesn't light the "edited" dot, and REVERT returns to the mix. A whole load or a capture sets the baseline back to that slot's copy.
 DECISION 1: Paul hasn't said whether REVERT should return to the mix or to the home scene. This text takes the mix, as a row start with a FROM already does.
1.7 A lane load is one undo step, restoring the fields, the lane sources and the baseline.
1.8 LOCK wins, as the capture ferry's 2.9.
1.9 With a sequence running, a lane load is a live change, as SEQ mode 5.5: it isn't written to the row, and the next row start loads its own scene.
1.10 DECISION 2: a take records whole loads only. Lane loads and punches play but write nothing. Say if a lane load should instead be written as a row with a FROM.

§2 PUNCH
2.1 A finger held 0.25 s on a filled slot, without moving more than 10 pt, starts a punch. A lift before 0.25 s is a tap: a load (capture ferry 2.2) or a lane load (1.3). Keep 0.25 s as one constant; Paul will tune it by hand.
2.2 The punch lands at once, within the engine's margin, whatever NOW | BAR says. No chips lit, or all four: the whole scene lands, as a load lands. One to three lit: those lanes, as a lane load lands. Playheads follow RESTART | CARRY as those do.
2.3 On landing, keep a copy of everything it replaced: every scene field as it was sounding, hand edits included; the start points; the chord grids' positions. Prepare it off the render thread.
2.4 Lift: the copy lands at once, as a load lands. Under RESTART the start points go back to what they were, so each lane and chord grid is where it would have been had the punch never happened. Under CARRY positions carry on. Report if the start points can't be put back this way.
2.5 A punch is not a load for the model. It sets no active scene, lane source or baseline, never lights the "edited" dot, and is not an undo step. Edits made to scene fields while it is held are dropped on the lift, and their undo steps are dropped by the capture ferry's 3.6.
2.6 One punch at a time. While it is held, every other slot, the chips, the settings row and EDIT take no touch.
2.7 Starting a punch cancels a queued scene. REVERT waits while the finger is down, as the capture ferry's 3.4 already says.
2.8 If a row starts while a punch is held, the row's load goes into the kept copy and not to what is sounding. The lift lands the row's state.
2.9 Random mode or lock mode opening, the tab leaving view, or the touch being cancelled ends the punch as a lift does. With the transport stopped a punch behaves the same.
2.10 Sounding notes finish their gate at both ends; nothing is cut and nothing sticks.

§3 CAPTURE
3.1 With EDIT off, the 0.6 s hold captures on an empty slot only. This replaces "any slot, empty or filled" in the capture ferry's 2.1; on a filled slot the hold is a punch. The rest of 2.1 stands. A capture also sets all four lane sources and the baseline (1.2, 1.6).
3.2 A capture stores what is sounding, a lane mix included. SEQ mode amendment 1, A3 still applies.
3.3 A tap on an empty slot does nothing. Empty slots draw as built.

§4 EDIT
4.1 EDIT is a toggle on the lane row. Runtime state: not saved, not an undo step. It turns off when it is tapped again, another tab is chosen, SEQ mode opens, random or lock mode opens, or the layout becomes Compact. During a take it is dimmed and inert.
4.2 While it is on, no touch loads or punches. A queued scene still lands, a running sequence carries on and REVERT keeps running.
4.3 Delete: while a filled slot is being dragged, the EDIT button becomes the bin (5.4). Dropping the slot on it empties the slot. One undo step, restoring everything 4.6 changed. There is no other way to delete, and no badge on the slots.
4.4 Capture: a 0.6 s hold on any slot, empty or filled, exactly as the capture ferry's 2.1.
4.5 Move: a drag from a filled slot, moving more than 10 pt before 0.6 s. Dropped on an empty slot, the scene moves there. Dropped on a filled slot, the two swap. Dropped on the bin, 4.3. Dropped on itself or anywhere else, nothing happens. One undo step. Nothing about what is sounding changes.
4.6 Slot indexes. Every index (f) finds follows a move or a swap: the active scene, the lane sources, the baseline, a queue, every row's scene and every FROM. On a delete: an active scene or lane source that names the slot becomes none, the music carries on, REVERT rests for want of an active scene and "edited" is false; a queue for the slot is cancelled.
 DECISION 3: rows and FROMs that name a deleted slot. Proposed: they keep naming it. A row whose scene slot is empty is skipped by the walk, or does whatever (g) finds if that is safer; a FROM naming an empty slot plays the row's own lane (SEQ mode 6.6). Capturing into the slot again brings them back.
4.7 A tap on a slot in EDIT does nothing.

§5 THE TAB
5.1 Below the strip, 12 side padding: 10 gap; the settings row, 30 tall, as built; 8 gap; the lane row, 30 tall; 8 gap; the slots, to 10 above the panel's bottom edge. If any slot is under 44 tall at any FULL size, or thumbnails v2 no longer fits under the slot number, stop and report.
5.2 Lane row, two items 5 apart: the chips' container, as wide as NOW | BAR and RESTART | CARRY with the gap between them; EDIT, as wide as REVERT and under it.
5.3 Chips: the app's segmented container, four equal segments. Each holds a bar 10 × 3 (radius 1.5) then the lane's number, 11 pt heavy. Off: no fill, a 1 pt inner stroke (static mark), the bar in lane100, the number in text colour. On: lane100 fill, bar and number in ink.
5.4 EDIT: a pencil glyph (14 pt, stroke 2, round caps) then "EDIT"; control fill, text colour. On: the selected look, and it reads "DONE". The bin: from the moment a filled slot's drag begins until it ends, the button draws a record-red fill, a bin glyph (14 pt, stroke 2, round caps) and "DELETE", both in ink. With the finger over it, it adds a 2 pt ring in text colour, 2 outside it. Its drop target is its frame, grown to at least 44 tall. Dragging an empty slot does nothing and shows no bin.
5.5 Lane ticks: on every filled slot, top-right, inset 6: four squares 4 × 4 (radius 1), 2 apart, lanes 1 to 4 from the left. A tick is lane100 when that lane's source is the slot, and static mark otherwise. They stay in EDIT. Never drawn on the SCENES grid in SEQ mode.
5.6 Slot looks, replacing the capture ferry's 4.8 and 4.9 where they differ:
 - Whole (all four lane sources are the slot): the selected look.
 - Part (one to three sources are the slot, or it is the home slot with fewer than four): a fill one step up from the control fill, number in text colour. Report the token you use; if there is none, propose one.
 - The "edited" dot moves to sit straight after the slot number, 5 from it, on the home slot. The countdown bar stays on the home slot.
 - Punched: a 2 pt ring in text colour round the slot and the pill "PUNCH" after the number. No "edited" dot is drawn during a punch. (The artboard's pill read HOLD. D18 keeps HOLD for the latch button, so this text uses PUNCH; Paul to confirm.)
 - A slot the lift will give lanes back to: the pill "BACK".
 - Pills: 8 pt heavy, 14 tall, radius 7, side padding 5. PUNCH, MOVE and SWAP: ink on text colour. BACK: ink on key grey.
5.7 EDIT looks. The settings row and the chips draw at 32% and are inert. A 1 pt key-grey outline runs round the slot grid, 2 outside it. Filled slots otherwise draw as they do while playing. While dragging: the dragged slot draws at 35%; the slot under the finger takes a 2 pt inner ring in text colour and the pill "MOVE" (empty) or "SWAP" (filled); the bin is 5.4. The capture wash is as built.
5.8 The queued ring, the capture wash, the countdown and a take's red rings are as built. A queued lane load uses the queued ring.
5.9 Text on the tab beyond what is built: the four lane numbers, EDIT / DONE / DELETE, and the pills PUNCH, BACK, MOVE and SWAP. Nothing else.

§6 VOICEOVER
6.1 Chips: "Lane 1 only", a toggle. EDIT: "Edit scenes", a toggle.
6.2 A slot's value says "playing" only when whole, and adds ", lanes 1 and 3" when part. Actions: "Play" on a filled slot (a load, or a lane load with chips lit); "Capture" on an empty slot. In EDIT: "Capture", "Delete", and "Move left", "Move right", "Move up", "Move down" (a move or swap with that neighbour).
6.3 Punch has no VoiceOver action in this ferry. Report how held controls (ribbons, drum pads) are offered, if they are.

§7 UNCHANGED
The SCENES grid in SEQ mode: a tap loads the whole scene whatever the chips say, a long press does nothing, and it shows no ticks, chips, EDIT or pills. The SEQ tab and the editor. NOW | BAR, RESTART | CARRY, REVERT's lines and its pauses. The flag. Compact. Out of scope: scene repeat, cycling between two held scenes, levels across the pads, morphing between scenes, moving a punch from slot to slot.

§8 TESTS (macOS target; pure functions unless marked Router; each sets the flag through its parameter)
1. Chips: with none lit and with all four lit, a tap loads the whole scene and the output is identical to a load before this ferry.
2. Lane load (Router): live on scene 3 with chip 3 lit, a tap on slot 5 leaves lane 3's lane fields equal to slot 5's and lanes 1, 2 and 4 as they were; the grids, key, chord grids, session-wide fields and emitter panel are unchanged; it lands as one load. Lane sources read 3, 3, 5, 3 and the active scene is 3.
3. Lane load timing (Router): NOW lands within the margin; BAR on the next bar line. RESTART: lane 3 counts from the bar line and the other lanes match a run with no load. CARRY: no position moves. Chord grids never move.
4. Baseline: after test 2 "edited" is false; one edit to lane 1 sets it; the next revert line returns lane 1 and leaves lane 3 as slot 5 has it.
5. Undo: one undo after a lane load restores the fields, the lane sources and the baseline.
6. Gesture: a lift at 0.2 s is a tap; a hold reaches 0.25 s and the punch lands; a 12 pt move does neither.
7. Whole punch (Router): lands within the margin under NOW and under BAR. After the lift every scene field, hand edits made before the punch included, equals its value before; the active scene, lane sources, baseline and undo stack are unchanged.
8. Punch playheads (Router): under RESTART, after the lift every lane's position and both chord grids' equal a run with no punch. Under CARRY they carry on.
9. Lane punch (Router): with chip 2 lit, a hold on slot 7 changes lane 2's lane fields only; the lift restores them.
10. Edits during a punch: a scene-field edit made while holding is gone after the lift, and neither undo nor redo brings it back.
11. Notes (Router): across 200 random punches and lane loads every note-on has its note-off and none is cut before its gate. The render path allocates nothing.
12. Capture: with EDIT off, 0.6 s on an empty slot captures and 0.6 s on a filled slot never does. A captured lane mix reloads as the mix, with all four lane sources on that slot.
13. EDIT: no tap loads and no hold punches; it turns off on each event in 4.1; it is inert during a take.
14. Delete: the bin shows only while a filled slot is dragged; a drop on it empties the slot and one undo restores it; a drop anywhere outside the slots and the bin does nothing. Deleting the home slot leaves the output unchanged, the active scene none, REVERT resting and "edited" false.
15. Move and swap: every index from (f) follows; the output is unchanged; one undo restores.
16. Rows: a row whose scene was deleted behaves as DECISION 3 is answered, and plays again once the slot is recaptured.
17. SEQ (Router): a lane load during a running sequence isn't written to the row and the next row start loads its own scene; a take records whole loads only; a row start during a punch lands on the lift.
18. Layout: at every FULL size nothing on the tab clips or truncates ("RESTART", "DELETE", "PUNCH", "SWAP") and every slot and target is at least 44 pt, or is flagged with its size. The SCENES grid in SEQ mode is unchanged.
19. Flag off: output and UI identical to before; lane sources round-trip with the flag on and off.

§9 ACCEPTANCE (check each against this text before calling it done)
- Holding a filled slot punches it in and the lift brings back exactly what was playing, in time.
- With chips lit, a tap or a hold moves only those lanes, and the ticks show where each lane is playing from.
- While playing, a hold captures only on an empty slot and a tap never fills one.
- Delete, move, swap and capture-over exist only in EDIT. A drag does the first three; delete is a drop on the bin.
- The SCENES grid in SEQ mode is untouched.
- Dev builds only, behind the flag; labels and values only.

§10 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md)
- 0.25 s feels right as the line between a tap and a punch.
- A punch and its return land tightly enough to play by hand.
- Lit chips are noticed before the next tap.

§11 REPORT BACK
1. The reply asked for under REPLY FIRST.
2. The findings, with file:line.
3. Every frame in §5 at every FULL size, and anything flagged.
4. The fields added for 1.2 and 1.6, and how the per-lane start point was done.
5. Each difference between this text and source.
6. The last commit.
