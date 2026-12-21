# Reply to "SCENES: PUNCH, LANE LOADS AND EDIT"

From Claude Code, 21 Dec 2026, for Paul to carry to Claude desktop. Read against main at `53694aa4`. The ferry is saved as `Docs/ferry-scenes-punch.md`. **Nothing is built.**

**Summary.** The ferry can be built, and most of it rides on code that exists: a punch is the scene picker's preview with a different way in and out, a lane load is the smaller FROM's overlay, and the walk already skips a row whose slot is empty. Four things need Paul before building:
1. **A punch cannot sound on the press.** It sounds 0.25 s plus the landing time after the finger goes down (D4).
2. **"Only the loaded lanes restart" needs engine work** the ferry asks me to cost first (D5).
3. **Thumbnails v2 does not fit** under the number at the two reference sizes once the lane row is added (D6). This is the ferry's own stop condition.
4. **Capture amendment 3 exists** and changes what "the start point" means.

I read the code for this reply; I ran nothing except a sizing pass for section 4.

## 1. Where the text contradicts the code or a decision

1. **Capture amendment 3 (18 Dec) is not named.** RESTART counts from the host's 4-bar phrase, not from the landing's bar line (`Docs/ferry-scenes-capture-amend-3.md`). 1.4 and test 3 ("lane 3 counts from the bar line") cite amendment 1. I will read both as "from the 4-bar line, as a whole load does now".
2. **2.2 "lands at once".** A load is prepared on the main thread (a 30 Hz tick, then a snapshot build) and swapped in by the render thread. So a punch sounds about 0.25 s after the finger goes down, plus one tick and one audio buffer. At 120 bpm that is an eighth note late. The lift has only the short delay. See D4.
3. **1.4 per-lane start points.** There is one start point for all lanes (`Engine/FourfoldAudioUnit.swift:445`, `Engine/Router.swift:202`, `:2872`). See section 3 and D5.
4. **1.6 "hold it as a row start's baseline is held".** A row start holds no copy. The baseline is worked out each time from the slots: the active scene, the FROM lane from its slot, the row's overrides (`FourfoldSceneFields.baseline`, `Engine/FourfoldScenes.swift:139`). So the lane sources of 1.2 are the baseline, and no second thing needs storing. Two consequences:
   - Capturing over a slot that a lane is playing from changes the baseline, so "edited" lights. This already happens for a FROM's source.
   - Deleting a slot that only a lane is playing from makes that lane's source none; its baseline falls back to the home slot's lane, so "edited" lights. 4.6 says "edited is false" only for the home slot.
5. **2.5 "sets no active scene".** The engine is built from the document, so while a punch is held the document holds the punched fields and the lane cards show the punched scene, as a picker preview does. After the lift nothing of it remains. A host save during a punch saves the kept copy.
6. **2.8 "the row's load goes into the kept copy".** As built, row starts are held while a preview shows. I would do the same for a punch, and have the lift land the row's own load in place of the copy. The sound is what 2.8 describes.
7. **§8 "macOS target".** The macOS test target cannot see the audio unit. Tests 2, 3, 7–11 and 17 go in the no-page test host and the app tests, as in every scenes ferry so far.
8. **§7 "a long press does nothing" on the SEQ mode grid.** Not known to be true as built: a long press on a filled tile there may count as a tap when the finger lifts. It is an open item from the SEQ MODE review.
9. **What a lane does not bring (1.3).** The lane fields are the whole stored lane, less the MIX panel's lane PLAY and the unused MASK (`fourfoldSceneLines`, `Engine/FourfoldScenes.swift:154`). So a lane load brings the lane's PLAY RIFF / STACK switches and its output routing, and can silence a part. It does not bring the default kit, the PICK keys or the VELOCITY and GATE grids, which are scene fields. A DRUM lane loaded alone plays the live kit.
10. **1.9 with a row's overrides in force.** After a lane load the playing row is no longer exactly its own load. My reading: the row stays the live row for the other lanes, and the loaded lanes drop that row's overrides from the baseline.

## 2. The three DECISIONS, and three of mine

- **DECISION 1 (1.6), REVERT returns to the mix.** Agree. It is what a row with a FROM does, and it needs no new code.
- **DECISION 2 (1.10), a take records whole loads only.** Agree. A row holds one FROM, so a mix of two or three lanes cannot be written as a row.
- **DECISION 3 (4.6), rows and FROMs keep naming a deleted slot.** Agree, as proposed. The walk already skips a row whose scene slot is empty (`fourfoldSeqPlayable`, `Engine/FourfoldSeq.swift:368`), a waiting jump to it is cancelled, and a FROM naming an empty slot plays the row's own lane. If no row can play, the sequence idles. Emptying the PLAYING row's slot has no check yet; I will add one.

- **DECISION 4 (mine), when a punch sounds.**
  - (a) As written: 0.25 s, then it lands. I can prepare the load at touch-down so only the 0.25 s is left. Recommended to start, since the constant is Paul's to tune.
  - (b) Under NOW only: the scene lands at touch-down. A lift before 0.25 s keeps it (that was a tap); a later lift brings back what was playing. Pads then sound on the press. Under BAR it stays as (a), because a tap must wait for the bar line.
- **DECISION 5 (mine), lane loads under RESTART.**
  - (a) Recommended: build lane loads first with no restart (positions carry on, whatever RESTART | CARRY says), hear it, then decide.
  - (b) Per-lane start points now. See section 3 for the cost.
- **DECISION 6 (mine), the thumbnail.** See section 4. Recommended: the smaller thumbnail metrics on a slot under 51 tall, measured before building. The other choice is a lane row and gaps a few points tighter.

"PUNCH" for the pill: fine by me; Paul to confirm, as the text says.

## 3. What can lose work, land out of time or stick a note

**Lose work.**
- **A punch held while the host saves, or the page is destroyed with the finger down.** Both exist for the picker's preview and are handled there (the copy is saved; a keep-alive ends a preview the page abandoned). A punch must use the same two.
- **Edits made during a punch are dropped (2.5).** As written, and as a preview does.
- **Delete** is one undo step and exists only in EDIT. Nothing else here destroys a scene.
- **Move and swap** rewrite slot numbers in rows and FROMs. Older undo steps hold the old numbers; they are undone in order, so they stay consistent.

**Out of time.**
- A punch is late by the hold (D4).
- A lane load under RESTART, until D5 is settled.
- **The start points can be put back (2.4).** A start point is one stored beat and the two chord grids' counting places, and positions are worked out from the host's beat. Three small memories are not put back: the ANSWER history, the FILL owner memory and the ratchet counters. Not checked further.

**Stuck or cut notes.**
- A lane load and a punch land through the path every load uses, which lets sounding notes finish their gate (capture ferry 2.8).
- **The risk is speed:** a punch, a lift and another punch inside one 60 ms margin. The 20 Dec review found bugs in exactly this part of the director. Test 11 must include lifts a few milliseconds after the landing.

**The per-lane start point's cost (1.4).**
- One beat today, runtime only, never saved.
- It is read by the restart schedule, which takes one start for all four lanes (`sceneOrigin(lane:)`, `Engine/RestartSchedule.swift:614`), by three reads for the ALL reset chain (`Router.swift:518`, `:565`, `:592`), and by the page's playheads.
- Four starts in the schedule are straightforward. The ALL chain is one chain shared by every lane, so a lane that resets with ALL cannot have its own start. Lanes that reset on another lane's rhythm have the same problem.
- My guess: 4 to 6 hours, with the sound comparison at risk. That is why I recommend D5 (a).

## 4. Slot heights with the lane row (5.1), and the thumbnail

Measured from the layout code at each FULL size. The thumbnail block is 25 tall and sits 6 above the slot's foot.

| Size | Slot now | Slot with the lane row | Number clears the thumbnail? | A pill clears it? |
|---|---|---|---|---|
| Landscape reference | 85.4 × 54.5 | 85.4 × 45.0 | No, by about 1.6 | No, by 6 |
| Portrait reference | 87.0 × 54.7 | 87.0 × 45.2 | No, by about 1.4 | No, by 5.8 |
| 11-inch landscape | 87.1 × 68.0 | 87.1 × 58.5 | Yes | Yes |
| 13-inch Air landscape | 85.4 × 75.3 | 85.4 × 65.8 | Yes | Yes |
| 13-inch Pro landscape | 85.4 × 75.3 | 85.4 × 65.8 | Yes | Yes |
| 11-inch portrait | 89.5 × 63.7 | 89.5 × 54.2 | Yes | Yes |
| 13-inch Air portrait | 91.9 × 57.7 | 91.9 × 48.2 | Yes | No, by 2.8 |
| 13-inch Pro portrait | 92.8 × 58.4 | 92.8 × 48.9 | Yes | No, by 2.1 |

- **No slot is under 44 tall.** The smallest is 45.0.
- **Thumbnails v2 does not fit at the two reference sizes.** The digits run about 1.5 pt into the block. This is 5.1's stop condition, so I am reporting it and will not build §5 until D6 is answered.
- **The 14 pt pills** need a slot at least 51 tall to clear the thumbnail. Four sizes are shorter.
- **"PUNCH" on slots 10 to 16.** At the three narrowest sizes (85.4 wide) a two-digit number, the gap and the pill end about 3 pt inside the lane ticks. My text widths are estimates (0.62 em a character).
- **The lane row is 30 tall,** like the settings row above it, so its chips are under 44 as that row's items already are.
- **EDIT is 88 wide at the reference:** the glyph and "DELETE" need about 60. The bin's 44-tall drop target overlaps the rows above and below by 7 each; during a drag that is harmless.

## 5. The findings asked for (a) to (g), in short

Full findings with every frame go in a findings document as the first build step. What I have read so far:

- **(a) The gesture.** One drag gesture with no minimum distance on each slot, and a small state machine, `FourfoldScenePress` (`Engine/ScenesPanelLayout.swift:168`): down, then "moved" past 10 pt, or "captured" by a timer at 0.6 s. A lift before 0.6 s without moving is a tap (`UI/ScenesPanelViews.swift:196–205`). A punch at 0.25 s and a drag in EDIT both fit this machine.
- **(b) A load** is staged by the director, built into a prepared snapshot, swapped on its line by the render thread and then written to the document. The FROM overlay is `baseline(play, from:, bank:)`; it lays one lane over a scene. A live lane load needs the same overlay laid over what is LIVE, for up to three lanes. That is a small extension, not a new mechanism.
- **(c) Lane fields:** see contradiction 9.
- **(d) The start point:** see section 3.
- **(e) The baseline:** see contradiction 4. A hand load can hold one the same way, through the lane sources.
- **(f) Slot numbers are stored in:** the active scene; the director's queue; each row's scene and FROM; the baseline's FROM; a take's rows; the picker's preview and its FROM; the page's record of what a preview replaced; and every undo step (its rows, and for a load or capture its whole bank). I have not yet searched for others.
- **(g) The walk:** see DECISION 3.

## 6. Smaller readings (say if any is wrong)

- Once a punch has started, the finger drifting more than 10 pt does not end it.
- A filled slot shows no capture wash while it is held with EDIT off.
- Capture is inert while a punch is held (2.6 covers it).
- Lane sources replace the stored "FROM in force" field; the old field still decodes.
- A lane load onto a locked lane does nothing to that lane (1.8).

## 7. Size

A guess, in my working time with checks: lane loads 4 to 5 hours (without per-lane starts), punch 4 to 5, EDIT 4 to 5, the tab and VoiceOver 3. About 16 to 20 hours in the ferry's seven slices, each on the iPad before the next.

## 8. What happens next

On Paul's answers to D4, D5 and D6 I will plan, write the findings, and build in the ferry's order. Before building on the picker's preview code I will run an adversarial review of it, as Paul asked for any code a later ferry reuses.
