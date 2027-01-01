# OUT GRID, AMENDMENT 1 — step 1 findings (2026-12-30)

Ferry text: `Docs/ferry-out-grid-amend-1.md` (raw, as Paul sent it). Read against source before anything was changed.
"Page" is `Fourfold/UI/EuclideousPage.swift`, "Root" `Fourfold/Shared/FourfoldRootView.swift`, "AU" `Fourfold/Engine/FourfoldAudioUnit.swift`, "D" `Fourfold/Engine/Derivations.swift`; other files without a folder are in `Fourfold/Engine/`. Line numbers are those of the branch point.

## The branch
- **Paul's build of 29 December is 1.1.0 (19), cut from `main` at `e084dc15`** (19:38). The branch `feature/out-mute-solo` is cut from `main`'s tip of 30 December, `400456cf`, which adds two things that build doesn't have: the CC graph on the grid's columns and the Minis' lane buttons at 34.
- **LIVE DISPLAY FIXES is not in the repo:** no ferry text, no `fix/live-displays` branch, local or remote, and no log entry; four older findings say the same (`Docs/lane-strip-tidy-findings.md`:9, `Docs/minis-findings.md`:13). What OUT lights and for how long is what Paul and Claude Code reworked on 2026-12-24 (`Docs/out-grid-findings.md`, "After Paul tried it"). If that ferry is built later it meets this branch in `OutGrid.swift` and `UI/OutGridViews.swift`.

## The two answers Paul is waiting for
- **(b) A new MELODIC session shows all four PLAY STACK buttons off.** The flag itself is on: `notesOn` is nil, which reads true (`Models.swift`:1710). The button is off because no stack note is lit (`euclideousNotesLayerIsOn`, D:6190; `euclideousDefaultLine`, `Models.swift`:4927). The four PLAY RIFFs are on. A new DRUM session (and Mini Drums) has all eight on.
  So with "M is the PLAY button" the four STACK Ms of a new melodic session are lit from the start, and **a tap on one does what a tap on PLAY STACK does there: it lights rank 1** (Page:4131), since otherwise the stack would have nothing to play. Built that way, as the ferry says; see "Readings" below.
- **(c) MIX is hidden on purpose,** in every build since 2026-12-24 and in release builds since 2026-12-09: `let euclideousMixTabVisible = false` (`LaneViewStrip.swift`:55). Paul, 2026-12-27: "I don't want alt or mix back" (`Docs/pending-tasks.md`:3096).
  **So today nothing in the app can latch or clear a part solo.** The only latching control is MIX's S (Page:3984 → Root:786–801). What is left only holds: a hold on a lane's PLAY button (Page:4232) and on a header PLAY button (Page:3107 → Root:375) solo for as long as the finger is down. A session saved with a latched solo opens soloed and stays so until something else is loaded; the silenced parts draw at 42 %. Paul, 2026-12-24: "Don't worry about saved solos" (`Docs/pending-tasks.md`:168). The S keys of this ferry are the first way back to that mask.

## (a) OUT as built
- One view, `OutGridView` (`UI/OutGridViews.swift`:9), built in one place, `outTab(panel:tabRow:)` (Page:14499), from `outGridFrames(panel:tabRow:)` (D:16750; `OutGridFrames` D:16707).
- Frames at every FULL layout, as `OutGridTests.testFramesAtEveryLayout` prints them (the list of layouts is `OutGridTests.layouts`, `Tests/OutGridTests.swift`:85). Grid = panel − 16 wide, − 40 tall.

| iPad | Landscape panel | Portrait panel | Page drawn at (L / P) |
|---|---|---|---|
| mini | 380.7 × 319 | 387 × 319.7 | 0.952 / 0.914 |
| 10.2-inch | 380.7 × 319 | 387 × 319.7 | 0.908 / 0.98 |
| Air 11 | 380.7 × 319 | 390 × 345.7 | 0.992 / 1 |
| Pro 11 | 382 × 373 | 397 × 350.3 | 1 / 1 |
| Pro 11 M4 | 387.3 × 373 | 397 × 355.7 | 1 / 1 |
| Air 13 | 380.7 × 402 | 406.7 × 331.8 | 1.148 / 1.2 |
| Pro 13 | 380.7 × 402.2 | 410 × 334.6 | 1.156 / 1.2 |

  The ferry's reference, 380.5 × 319 with a content of 364.5 × 279, is the mini's, 10.2-inch's and Air 11's landscape panel, which the code has as 380.7 × 319 (content 364.7 × 279). **No FULL layout is smaller than the reference in either direction,** so §1.10's floors are reached in none of them (the list from test 12 will say so with numbers).
- **Differences from OUT's text, all Paul's own of 2026-12-24** (`Docs/out-grid-findings.md`, "After Paul tried it"): a button's colour never follows a note (no light on the whole button, no glow); the label keeps its resting colour; a bar is full from its first frame and out 80 ms after the note; three layers and not one Canvas; the grid shows what a lift will write from the moment the finger lands; a button switched off is dark at once. The four readings Paul approved are at the top of `Docs/ferry-out-grid.md`.
- §2.5 of this ferry says the letters light "on the light the A–D tokens follow here now": that is `outGlow` (D:16692), up over 50 ms, down to 72 %, out over 220 ms, for the latest note that left there unsilenced (`OutGridModel.token`, `OutGrid.swift`:239).

## (b) The PLAY flags
- **Fields:** `riffOn` (`Models.swift`:393; RIFF or DRUM) and `notesOn` (:592; STACK or KIT). KIT also needs `swapOn` (:904), STACK a lit note. Each lane has a third switch, `enabled` (:291), MIX's PLAY tile, which no visible control turns off any more.
- **The one rule a PLAY button shows:** `euclideousPartPlayIsOn` (`OutGrid.swift`:14).
- **The PLAY button's tap:** `cardBackToggle` (Page:4092), called at Page:4252. Off → on also writes `enabled = true`. KIT on writes `swapOn` and `notesOn`; KIT off only `notesOn`. STACK on with nothing lit lights rank 1 (:4131). **With that half's header master off, a tap that turns a half on turns the master on, and in MELODIC turns the same half off on the other three lanes** (`onEnableLanePartSolo`, Root:383).
- **Undo:** `edit` (Page:1993) → `onEdit` (Root:466) → `euclideousRecordUndo(coalesceKey: gestureKey(…))` (:475). Two taps on the same lane less than 0.5 s apart make one undo step. (OUT's own taps use `editStep`, Root:509, one step a tap.) Undo never brings `enabled` back (Root:1211).
- **Host parameters** (`FourfoldParam.swift`): "Lane n Play" → `enabled` (:77), "Riff Play" → `riffOn` (:83), "Stack Play" → `notesOn` (:88), at 1000, 1010, 1020 + 100 a lane; "Play riff" and "Play stack" (2 and 3) → two of the four masters. A host write makes no undo step (AU:1381–1418). "Stack Play" reads the flag alone, so it can say 1 while PLAY STACK is off for want of a note.
- **Other writers of the flags:** OUT's lane header (`outHeaderTap`, `OutGrid.swift`:79), the STACK and KIT grids and the RIFF direction buttons (they only turn a half on), the DRUM conversion, LOCK, scenes, undo, presets.
- **Masters:** `riffMaster`, `stackMaster`, `drumMaster`, `swapMaster` (`Models.swift`:5273–5284), written at Root:343–371; the one gate is `laneSounds` (D:11998).
- **Factory presets:** almost every melodic one ships with a half off (mostly a STACK with nothing lit; five set `riffOn = false`, one `notesOn = false`); none of the thirteen drum ones.

## (c) MIX's part solo
- **Mask:** `PluginState.euclideousPartSoloMask` (`Models.swift`:5353), bit 2n = lane n's riff or drum, 2n + 1 = its stack or kit. The older four-bit lane mask is folded into it on load (`normalizeSoloAtLoad`, :5357).
- **Rule:** `euclideousPartSoloSilences` (D:11972), asked by the engine through `euclideousPartAudible` and `euclideousLaneMayStrike`.
- **Handoff:** a live word on the kernel, `0x100 | mask` (`Kernel.swift`:71; `Router.swift`:170), and the snapshot's `partSoloMask` as the fallback (`FourfoldCompose.swift`:38 → `SnapshotBuilder.swift`:709). What is heard is latched OR held (`euclideousPartSoloEffective`, D:11932).
- **A silenced part keeps walking** (`Router.swift`:4764; `PartSoloTests`:112), and **its sounding notes are cut at the start of the next buffer** (`cutSoloSilencedLanes`, `Router.swift`:462).
- **Saved** with sessions and user presets by `saveSoloMasks` (Root:949), with no undo step; it is not in the undo snapshot and not a scene field. A load replaces it (AU:1225).
- Who can set it today, and what a saved one does: above.

## (d) The output mute
- **Field:** `PluginState.euclideousOutputMutes` (`Models.swift`:5103): per output sixteen cells and their unit (`OutputMute.swift`). "Muted" is all sixteen clear (`isFullyMuted`); a painted pattern is the same value, partly clear.
- **Writer and undo:** `onEditOutputMute` (Root:664): one undo step a tap. Callers: OUT's tile and strip (Page:14508–14509), hidden MIX and the hidden MUTE tab. Host parameters "Out a…d Mute" (`FourfoldParam.swift`:98) write 0 or all sixteen.
- **It reaches the render thread only in the snapshot** (`SnapshotBuilder.swift`:166 → `Snapshot.swift`:598 → `Router.swift`:3233–3244). There is no live word for it.
- **Every reader:**

| Reader | Where | Reads after this ferry |
|---|---|---|
| The strike gate | `Router.swift`:2587 (`emitOneOutput`) | the outputs heard |
| ALL | no rule of its own: each output opens its own voice on ALL after the gate (:2638) | follows |
| The cut at a painted cell | `Router.swift`:2621–2627 | the outputs heard |
| CC: LOW once, then nothing; hits refused | `Router.swift`:948–951, :869; the stopped preview :3281 | the outputs heard |
| A repeat's look-ahead | `Router.swift`:4895 | the outputs heard |
| The note feed's "held back" byte | `Router.swift`:2573 | follows the gate |
| Output ratchets | none: the counters count from routing (`Router.swift`:6757) | — |
| A kit pad held | ignores mutes (`Router.swift`:6247) | still ignores them |
| Routing discs on the lane tabs, POOL's rows, the DRUM and KIT cards | Page:4507, 8502, 10292, 11037, 11513 | the outputs heard |
| RATCH's tokens, CC's tokens and rows | Page:14773, 14779; 14917, 14922 | the outputs heard |
| MIX (hidden) | Page:3964 | the outputs heard |
| OUT: which buttons are grey | `OutGrid.swift`:405 | the outputs heard |
| OUT: is M lit, the painted cells, what a tap writes | `OutGrid.swift`:36, :305; Page:14503–14504 | the stored value |
| The hidden MUTE tab | Page:14549–14638 | the stored value |
| Host parameter, scenes (capture, "edited"), undo | `FourfoldParam.swift`:98; `FourfoldScenes.swift`:125, 235 | the stored value |

- **A sounding note is not cut when its output is muted.** The gate is read when a note is struck; one already sounding rings to its planned end (`Router.swift`:2369). One that holds until the part's next note ends at that next strike, muted or not (:2560).
- **Nor when its PLAY flag goes off:** a note with a length rings to its end; one held until the next note is cut at the start of the next buffer (`Router.swift`:7724–7725).
- **A half that is off still walks** while its lane is on (the walk runs before the gate, `Router.swift`:5864, :6037). This corrects the first OUT findings, which said such a part "is not computed at all": that is only true of a lane stopped by `enabled` (:7911).
- **So a held M or S on an output leaves its ringing notes alone, as a mute tap does today, while a solo on a half cuts them at once, as MIX's S does.** Both as built.

## (e) The 300 ms tap-and-hold
- The rule is a pure machine, `EuclideousSoloPress` (D:12105), with `holdSeconds = 0.3` (D:4812), tested in `LaneSoloTests`:29. Its view is `EuclideousSoloPressable` (`UI/LaneSoloPainter.swift`:56), one SwiftUI drag gesture per button.
- **The rule can be shared; the view and the mask can't, as they are.** MIX's held solo is OR'd onto the latched one, so holding an S that is already lit changes nothing, where §4.1 wants the key to flip "whichever way it was". And OUT takes all its fingers in one UIKit view, because its 32 buttons must each take their own finger at once.
- So the press here is its own small pure function with the same 300 ms and the same rule (a lift by duration, a slide-off never cancels, a cancelled touch stores nothing), and MIX's S is left exactly as it is (§4.7).

## (f) Scenes, REVERT, LOCK, random mode
- **Scenes hold** `riffOn`, `notesOn`, `swapOn` (in their lanes) and the output mutes (`FourfoldScenes.swift`:50, :163). **They don't hold** `enabled`, the four masters or either solo mask. A change to a PLAY flag or an output mute marks a scene edited (`fourfoldSceneDiffers`, :224); a solo never does.
- **REVERT** fires only when the scene is edited, and waits while a finger that edits is down (`setSceneHeld`); fingers that only perform (held solos, pads, ribbons) don't hold it off (`FourfoldHolds.Held.performing`, `ControllerModel.swift`:300).
- **LOCK holds `riffOn` and `notesOn`** (`EuclideousLock.swift`:115, :124). On a locked lane a PLAY change makes no undo step and goes back at the next grid line. In lock mode the whole lower-right panel is dimmed and takes no touches; a tap there ends the mode (Page:2452, :2737).
- **Random mode** never writes a PLAY flag, a mute or a solo, and OUT works as usual in it (Page:14396).
- **There is no lane copy and paste** in the app.

## (g) Everything that draws OUT
| Where | Panel | Layout after this ferry |
|---|---|---|
| The FULL page, both orientations (Page:2450) | the panel, with its tab strip | **new** |
| Compact, a dev-only setting (Page:2698) | the right panel, no strip of its own | as it is |
| Both Minis (`phoneGridView`, Page:15492) | the view + 16 each way | as it is |
| **The Controller's side panel** (`panelAlone`, Page:2064) | never smaller than the FULL page's landscape panel | **new: my choice, the ferry doesn't name it** |

- The Minis' three sizes in the ferry (378 × 289, 360 × 292, 480 × 250) are `Docs/ferry-minis.md`:114's, which `PhoneLayoutTests.testTheThreeDrawnSizes` holds. They are still Mini Drums'. **Mini Melodic's have changed since** (MINI MELODIC 2 gave it a grid bar): 346 × 330, 378 × 330, 360 × 338 and 500 × 250 (`Docs/ferry-mini-melodic-2.md`:94). The pictures for §6.3 are drawn at all seven.

## Readings, where the text and the code disagree or the text leaves a choice
1. **§3.1, "M is that half's PLAY flag … the same field, in the same undo step, as the PLAY button".** A PLAY button is more than one field (above). Built as the SUMMARY says, "M on a half is that half's PLAY button": M is lit exactly when the PLAY button shows off, and a tap on M runs the PLAY button's own function. So a tap on a lit M can also light rank 1 of an empty stack, turn SWAP | LAYER on, start a lane MIX had stopped, and turn a header master back on. Test 7 (M and PLAY always agree) holds by construction. The other reading, M lit only when the stored flag is off, would leave M unlit beside a PLAY STACK that shows off, in every new melodic session.
2. **§3.1, "the same undo step":** the PLAY button's, which merges two taps on one lane within 0.5 s. A tap on an output's M makes OUT's own step, one a tap.
3. **§4.1 while a key is held, the engine plays what the tap would write,** worked out by the tap's own function on a copy of the session (the way OUT already shows a finger that is down). Nothing is stored until the lift.
4. **§4.3, "within one buffer".** A part solo has a live word and is heard in the next buffer. PLAY flags and output mutes reach the render thread only in a snapshot, so a held M, and an output's S, are heard as a mute tap is today: after the snapshot is rebuilt, one turn of the main queue later. Giving them live words would mean a second reading of mutes and PLAY flags all through the Router; not done, for THE RULE's sake. How long that turn takes on an iPad was not timed: it is in the device list.
5. **§3.6 and sounding notes:** as (d). An output's M or S doesn't cut a ringing note; a half's S does; a half's M cuts only notes that hold until the next one.
6. **§3.6, "comes back in time":** a muted half or output keeps walking, as built. Two counters are not pure functions of the beat and can differ after a mute, today as after this ferry: an output's ratchet counts the hits that were struck, and a riff's CLIMB offset moves only while the riff plays.
7. **§3.4 lane copy and paste:** there is none (f).
8. **§2.8, "the label's line starts 15.75 above the bottom and the gate line 5 above it":** read as 5 above the bottom, which leaves the label 10.75 of height; 5 above the label's line would put it inside the slots.
9. **§6.3's sizes:** Mini Melodic's are no longer those three (g).
10. **The Controller** shows the new layout (g).
11. **§4.6:** in lock mode the panel takes no touches, so the keys take none; in random mode they work.
12. **A locked lane's M** does what its PLAY button does: no undo step, and it goes back at the next grid line.

## As built (2026-12-30)

### Paul's two changes to the ferry, the same day, on seeing the first pictures
"Please narrow the height of the top M/S buttons. They currently look bigger than the side M/S buttons. Style M in red and S in yellow to follow the standard used on other instruments."

| Ferry | Now |
|---|---|
| §1.3 the lane keys are 36 tall | **all 24 keys are one height:** a lane key is exactly as tall as an output's key, (content height − 22) ÷ 10, never over 36. At the reference 25.7, where the lane keys were 36 and the outputs' 23.1 |
| §1.4 the rows are 47.25 at the reference | 52.4: the rows took the room the lane keys gave up (a row is two output keys and 1) |
| §1.6 the corner is 53 × 73 | 53 × 52.4, as tall as the lane keys |
| §1.10 "if height is short, the lane keys give first, down to 28" | gone: the keys follow the height at once; the lane key's floor is the outputs', 20. The width half of 1.10 stands |
| §2.1 a lane key's letter is its lane's colour; §2.2 an output key's is grey | **M is red and S is yellow, on every key** |
| §2.3 lit, M is light grey and S yellow | lit, M is red and S yellow, both with dark ink |
| §2.1 the lane's colour on its four keys | it stays in the band along the top of the lane's two M keys, and nowhere else on the keys |

My readings of his words, to confirm: "narrow" as "as tall as the side keys"; "in red and in yellow" as the letter at rest and the whole key when lit; the red is the tape dot's #F0475B (the app's one red that isn't a lane's), the yellow MIX's #F2C230.

### Every frame (page points; `OutKeysTests.testTheFramesAtEveryFullLayout` prints them into `build/out-keys-report.txt`)
The OUT column is 53 (output key 34, 1, letter 18), 5 after the grid; lane columns 4 apart, a lane's halves 2.5; the lane keys M, 1, S; the rows begin 5 below them and are 4 apart; a row is an output's M, 1, its S.

| Layout | Panel | Content | Lane key | Routing button | Output key | Page drawn at | On the glass: routing button; any key's height |
|---|---|---|---|---|---|---|---|
| mini landscape | 380.7 × 319 | 364.7 × 279 | 35.6 × 25.7 | 35.6 × 52.4 | 34 × 25.7 | 0.952 | 33.9 × 49.9; 24.5 |
| mini portrait | 387 × 319.7 | 371 × 279.7 | 36.4 × 25.8 | 36.4 × 52.5 | 34 × 25.8 | 0.914 | 33.2 × 48.0; 23.6 |
| 10.2-inch landscape | 380.7 × 319 | 364.7 × 279 | 35.6 × 25.7 | 35.6 × 52.4 | 34 × 25.7 | 0.908 | 32.3 × 47.6; 23.3 |
| 10.2-inch portrait | 387 × 319.7 | 371 × 279.7 | 36.4 × 25.8 | 36.4 × 52.5 | 34 × 25.8 | 0.98 | 35.6 × 51.5; 25.3 |
| Air 11 landscape | 380.7 × 319 | 364.7 × 279 | 35.6 × 25.7 | 35.6 × 52.4 | 34 × 25.7 | 0.992 | 35.3 × 52.0; 25.5 |
| Air 11 portrait | 390 × 345.7 | 374 × 305.7 | 36.8 × 28.4 | 36.8 × 57.7 | 34 × 28.4 | 1 | the same |
| Pro 11 landscape | 382 × 373 | 366 × 333 | 35.8 × 31.1 | 35.8 × 63.2 | 34 × 31.1 | 1 | the same |
| Pro 11 portrait | 397 × 350.3 | 381 × 310.3 | 37.6 × 28.8 | 37.6 × 58.7 | 34 × 28.8 | 1 | the same |
| Pro 11 M4 landscape | 387.3 × 373 | 371.3 × 333 | 36.4 × 31.1 | 36.4 × 63.2 | 34 × 31.1 | 1 | the same |
| Pro 11 M4 portrait | 397 × 355.7 | 381 × 315.7 | 37.6 × 29.4 | 37.6 × 59.7 | 34 × 29.4 | 1 | the same |
| Air 13 landscape | 380.7 × 402 | 364.7 × 362 | 35.6 × 34 | 35.6 × 69 | 34 × 34 | 1.148 | 40.8 × 79.2; 39.0 |
| Air 13 portrait | 406.7 × 331.8 | 390.7 × 291.8 | 38.8 × 27 | 38.8 × 55 | 34 × 27 | 1.2 | 46.6 × 65.9; 32.4 |
| Pro 13 landscape | 380.7 × 402.2 | 364.7 × 362.2 | 35.6 × 34 | 35.6 × 69 | 34 × 34 | 1.156 | 41.1 × 79.8; 39.3 |
| Pro 13 portrait | 410 × 334.6 | 394 × 294.6 | 39.2 × 27.3 | 39.2 × 55.5 | 34 × 27.3 | 1.2 | 47.1 × 66.6; 32.7 |

- **§1.10's width rule gave way in no FULL layout, and none is under a floor**, in page points or on the glass (the routing buttons are 47.6 tall at their smallest on the glass; with the ferry's 36-tall lane keys they were 42.9 there). Nothing overlaps, nothing leaves the panel, a key's touch area never reaches another's or a routing button, and "E♭3", "127" and "B♭-1" fit inside the slots' width everywhere.
- **The keys are small on the glass on the smallest windows:** 23.3 tall on a 10.2-inch iPad on its side, 23.6 on an iPad mini upright. That is in the device list.
- The Controller's side is never smaller than the FULL page's landscape panel, so it is inside this table.

### The layout at the Minis' view sizes (§6.3: pictures only, built into neither Mini)
| View | Lane key | Routing button | Output key |
|---|---|---|---|
| Mini Drums upright, 378 × 289 | 37.2 × 26.7 | 37.2 × 54.4 | 34 × 26.7 |
| Mini Drums on its side, 360 × 292 | 35 × 27 | 35 × 55 | 34 × 27 |
| Mini Drums strip, 480 × 250 | 50 × 22.8 | 50 × 46.6 | 34 × 22.8 |
| Mini Melodic upright, 346 × 330 | 33.2 × 30.8 | 33.2 × 62.6 | 34 × 30.8 |
| Mini Melodic upright (wide), 378 × 330 | 37.2 × 30.8 | 37.2 × 62.6 | 34 × 30.8 |
| Mini Melodic on its side, 360 × 338 | 35 × 31.6 | 35 × 64.2 | 34 × 31.6 |
| Mini Melodic strip, 500 × 250 | 52.5 × 22.8 | 52.5 × 46.6 | 34 × 22.8 |

None is under a floor, and 1.10 gives way in none. On a phone the Minis draw at 1, so these are the sizes on the glass. A view lower than 237 would put the rows under 44.

### Light-mode values (§8; dark is the ferry's own, but for the keys' red and yellow, which are Paul's of 30 December)
| What | Dark | Light | From |
|---|---|---|---|
| A key | #25282F | #FFFFFF | control |
| M: its letter at rest, its fill when lit | #F0475B | #C9283F | the tape dot's red; darkened for light so that it reads on a white key (my pick) |
| S: its letter at rest, its fill when lit | #F2C230 | #957309 | MIX's latched S; in light its lightness mirror, as MIX's S is built there (the yellow has no light value of its own) |
| A lit key's letter | #0D0F14 | #F7F8FA | selected ink |
| A lane M's band | the lane | #AB4140, #0073A2, #8C6000, #3A7B20 | the lane's ink |
| An output M's highlight | white 10 % | white 10 % (it doesn't show on white) | — |
| S's lip | black 32 % | #15171C at 18 % | the lip the routing buttons have in light, 2.5 tall. (LIGHT MODE's own 1 pt lip under a control is another reading of "the light mode lip"; this one keeps the panel's keys alike.) |
| The OUT column's ground | #1E2026 | #E2E5E9 | halfway between card (#EBEDF0) and ground (#D9DCE1) |
| A to D at rest | #AAB0BA | #3F444D | label |
| A to D while a note leaves | white, with a glow (white 42 %, radius 7) | #15171C, no glow | the sounding ink |
| A to D, nothing routed or muted | #6A717C | #A7ACB5 | disabled |
| OUT and its arrow | #DFE3EA | #3F444D | label |

### What was hidden, and what was deleted
- **Hidden on the FULL page and the Controller's side, kept in Compact and the Minis, nothing deleted:** the lane headers and their tap (`outHeaderTap`, `laneMuteTap`, the flags it remembers in `OutGridTaps.lanes`); the A–D tiles, their tokens and their tap (`outTileTap` is what an output's M now runs). `outGridFrames`, the old frame function, stays for them (§1.11).
- **Deleted: nothing.** `cardBackToggle`'s own lines are now two shared functions, `euclideousPartPlayTapKind` and `euclideousPartPlayToggle` (`OutKeys.swift`), which it calls: the same edits in the same order, so that M on a half is the very same tap.

### Where this meets other work
- **The Minis** are on this branch and keep their OUT. Their code path changed in two places: a tile's muted look and a button's grey read the outputs heard (the same as before while nothing is soloed), and a tap on a tile that a solo silences clears the output solos (§6.2). A solo can only reach a Mini in a session saved by Fourfold.
- **LIVE DISPLAY FIXES** isn't in the repo. If it changes what OUT lights, it meets this branch in `OutGridLights` (`UI/OutGridViews.swift`: the letters draw on `OutGridModel.token`'s light, the bars are untouched) and in `OutGrid.swift`.
- **Unmerged branches that touch the same files** (`EuclideousPage.swift`, `FourfoldRootView.swift`, `Derivations.swift`, `Router.swift`): `origin/fix/drags-stop-and-light` (27 Dec), `fix/lane-ratchet-beside-a-fill` (28 Dec, two lines of the Router), and older ones (`feature/controller`, `fix/load-silent-lane`, `origin/fix/step-at-buffer-edge`, `fix/page-height`, `origin/feature/out-grid`, of 24 and 25 Dec, most of whose commits are on main already). None touches `OutGrid.swift` or `OutGridViews.swift` except the last two, which are OUT's own first ferry.
- **Main** moved on while this was built only if another session landed: rebase before landing, `Docs/` conflicts keep both sides.

### The guide and the App Store listing (§12.6; nothing of them was changed)
- **The built-in guide** (`Docs/manual/fourfold-guide/index.html`) describes the OUT tab with headers and tiles: lines 195 to 199 ("Outputs A–D run down the side and the lanes across the top"), 260 to 271 ("tap a lane's number or an output's letter to mute it"), 351, 361, 475 to 478, 845 to 855 ("Lane number", "Painted mutes"). Its pictures `out-grid.jpg`, `overview.jpg` and `overview-drum.jpg` show the old OUT.
- **The website's guide** (`fourfoldmidi-site/guide/index.html`) still describes the MUTE tab (lines 214, 449 to 451, 772 to 777; pictures `guide/img/out-mute.jpg`, `assets/overview.jpg`).
- **The App Store screenshots** (`fourfold-appstore/screenshots`) show the MUTE panel open in 01, 03, 04 and 05 and its tab in 02, 06, 07 and 08; none shows OUT. `text/description.txt`:25–26 says "Mutes, ratchets and four CC slots on every output".

### What the text and the code disagreed on, beyond "Readings" above
13. **A held key and the PLAY buttons on the lane cards.** While a finger holds an M, OUT and the engine show the half muted; its PLAY button on the lane card still shows what is stored, and moves only on a tap. (Test 7's "always agree" holds for what is stored.)
14. **§4.5, "a page opening over the panel":** counted as such: the settings, HARMONY, the guide, the kit editor, the presets and the reel. The small pop-ups (key, chords, a tab's menus) aren't.
15. **§2.9 in the keys' layout:** a button made grey by a mute isn't dimmed as well when a solo also silences it; a button that isn't routed dims with its half, not with its output.
16. **Compact and the Minis with an output soloed** (a session from Fourfold): the silenced outputs look muted there, since that layout has no other look for it, and a tap on one clears every output solo (§6.2).
17. **A kit pad held down** sounds through an output's solo, as it does through an output's mute today (`Router.swift`:6247).
18. **Seen and not looked into:** on a drum session where two lanes send the same drum to one output, muting the other outputs shifts a few of that output's own notes by a buffer (the same-pitch notes meet). That is the mute as built, on main too; a solo does exactly the same, event for event.
19. **§4.2, "a tap writes once, on lift":** it writes what the key showed, not a blind toggle. Where a scene, an undo or the host has already brought that about under the finger, nothing is written (an M on a half: `cardBackToggle(…, want:)`; an M on an output: `tapTile(…, shown:)`; an S: the page's own check). The PLAY button's own tap is unchanged.

### What the checks say (2026-12-30; the numbers are in the status log's entry of the same day)
- **Tests 1 and 3: no difference at all.** The as-saved pins of unmodified main, never edited, hold at the branch point and at the end; golden and its event lists are identical; SOLO IS MUTE compared 2,685 pairs of renders of 179 documents, and none differs by one event.
- **Test 15, the pictures:** Compact's 41 are the branch point's to the pixel (within 2 levels of 255, which one build differs from itself by). The Minis' stopped pictures are too, once the status bar's clock is left out, but for 136 pixels of a glyph and a text cursor that have nothing to do with OUT.
- **Test 16:** no allocation on the render thread (Release, 116 documents). Buffer sizes: main itself doesn't play every document alike at 64, 256 and 1024 (the first OUT findings, 11), so each size is held to what main played at that size, and all three hold. Drawing costs less than before.
- **Pictures for Paul** are in `build/out-keys-pictures/` of the worktree (not in the repo): `stage/` (the twelve states, dark and light, both modes, and the Minis' sizes), `page/` (the real page, four sheets and each picture singly), `controller/`.


---

# THE REVISION OF 30 DECEMBER (a solo on one edge replaces the other's; a scene holds every M and S)

The ferry's text was replaced on 30 December (`Docs/ferry-out-grid-amend-1.md`; the text of 29 December is kept as `Docs/ferry-out-grid-amend-1-of-29-dec.md`). Everything above this line is the first text's findings and build, as they were. What follows is the revision's.

## Where it was built
- **The first text was already on main** when the revision arrived: Paul said "Merge to main, please" on 30 December (`2be932ad`), and **build 1.1.0 (20), which is on his iPad and iPhone, was cut from main `343516de` with it inside**. So the revision is built on top of it, on `feature/out-mute-solo` again, cut from main's tip `26008af6`. It is pushed and **not merged**: the ferry's own rule holds for the revision.
- **One thing follows from build 20 being out, and it is the one sentence of the revision that was NOT built as written.** In build 20 two solos could cross, and a session saved with an S lit on both edges plays only where they cross. The revision says of such a document "the lanes' count and the outputs' don't". That would change what a saved session plays, and THE RULE is above all others. So such a session **plays and shows what build 20 played and showed** (both Ss lit, heard only where they cross) until an S is next lit; that S puts out the other edge's, and from then on it is one edge at a time. Nothing is converted on load. `OutKeysTests.testADocumentThatHoldsBothEdgesPlaysAsItWasSaved`, and the "both-edges" sessions of `OutScenesAsSavedTests`, which are main's own bytes. If Paul wants the ferry's sentence instead, it is one line (`PluginState.euclideousOutputSoloMaskResolved`).

## (f) SCENES as built, revised
- **The one list of scene fields** is `fourfoldSceneDocumentFields` (`FourfoldScenes.swift`:49), with `FourfoldSceneFields` (:112) as the one value that captures, loads, compares and reverts. Every other stored field is named in `FourfoldScenesTests.notSceneFields`, and a test fails if a field is in neither.
- **The output mutes were already on the list** (`euclideousOutputMutes`; `FourfoldSceneFields.outputMutes`). So were the PLAY flags, which are in the lanes. **So the Ms needed nothing; only the solos were missing**: the older lane mask, the part mask and the output mask.
- **A slot captured before a field existed:** the one precedent is the chord grids (`chords`, :123; SCENES AMENDMENT 1, 2.5). The field is Optional in the slot; nil means "captured before it"; loading leaves the live value alone, and the edited dot never counts it.
- **A scene load's undo step** is the page's whole undo snapshot (lanes, riffs, output mutes and the rest: `EuclideousUndoSnapshot`) with a `FourfoldSceneStep` beside it (:332: the sixteen slots, the active scene, the default kit, SEQ's rows). Neither held a solo. Undo has no place for a solo at all.
- **REVERT** lands the active scene's fields on the next revert line while the scene is edited, so it reverted PLAY flags and output mutes and never a solo.
- **LOCK** holds a locked lane's `riffOn` and `notesOn` (`EuclideousLock.swift`:115, :124) through a scene load too (`fourfoldSceneLines`). It holds no mute and no solo.
- **Random mode** writes none of these fields.
- **Loading a preset** replaces the whole session with the preset's own, solos and output mutes included (`loadPreset`, `FourfoldRootView.swift`:1151). Its undo step puts the lanes, PLAY flags, output mutes and scenes back, and **not the solos**: after undoing a preset load the preset's solos stay. See the DECISION below.

## Readings, revised (20 on; the numbers go on from the first build's)
20. **"Unless (f) finds them there": it finds them.** The output mutes were scene fields already, so only the three solo masks join the list, and BEFORE (3.13) holds the solos alone. An old scene loads its OWN captured output mutes, as it always did. Test 18's words still hold for a session whose scenes were captured with D muted.
21. **"Lighting an S puts out every S on the other edge" is also true of the lane's SOLO tile and MIX's S** (4.8 names MIX's). They write through the same function now (`OutSolos.setParts`). Holding a header's PLAY RIFF or PLAY STACK (a held solo of every lane's half, older than OUT) is no S and puts nothing out.
22. **"If a document ever holds both, the lanes' count and the outputs' don't": not built, because of THE RULE** (see "Where it was built"). Such a document can only come from build 1.1.0 (20). It keeps both solos, sounding and lit, until an S is next lit.
23. **3.14 names the thumbnail of SEQ's ferry; the slots draw SCENE PICTURES since 26 December.** A part its scene silences draws there as a part that is off: its PLAY pip empty, and its lane dimmed when both halves are. SEQ's own thumbnail, which no build shows, got the same.
24. **6.2, "an output that a solo is silencing" and "a lane with both halves silenced by one":** read as an output silenced by an output's solo, and a lane silenced by a half's solo. A lane that is only unheard because its outputs are not soloed still mutes on a tap. Either tap clears every solo on both edges.
25. **4.6, "on the lift it shows what the scene holds":** true of a hold. A tap (under 300 ms) that a scene lands under still writes what its key showed, by 4.1.
26. **Test 8, "an M changes no other key":** true with the header's masters on. With a master off, an M that turns a half on is the PLAY button's tap that turns the master back on, and in MELODIC that turns the same half off on the other lanes. That is 3.1 ("the same field, in the same undo step, as the PLAY button") against test 8; the PLAY button won, as on 29 December.
27. **"They land in the same buffer":** a half's solo reaches the engine through a live word, which outranks the snapshot. A prepared scene now carries its own solo words, and the render thread plays them from the landing's line on, until the main thread next speaks. See "As built".
28. **A key pressed in the last few milliseconds before a scene lands** (inside the margin in which a landing is no longer prepared again) is not in that landing: for at most one turn of the page (a thirtieth of a second) the scene's stored solos sound without the held key. The same was already true of a held M.

## DECISION for Paul: presets (report item 8; nothing was changed)
- **Today:** loading a preset brings the whole preset, with whatever solos and output mutes it was saved with. A user preset saved with an S left on comes back with that S on. That part is "the whole preset back" already.
- **What is not whole is undo:** undoing a preset load puts back the lanes, the PLAY flags, the output mutes and the scenes, and leaves the preset's solos lit. A scene load's undo now puts the solos back (3.12); a preset load's doesn't.
- **And a preset's BEFORE comes with it:** BEFORE is saved in the session, so a preset saved after a key was used carries its own.
- **To decide:** should undoing a preset load put the solos back as a scene load's undo does? And should saving a preset with a solo lit be allowed to bring it back silently, or should a preset always open with no solo?

## What the checks say, for the revision (2026-12-30; the numbers are in the status log's entry "AS REVISED 30 DECEMBER")
- **Test 1, NOTHING SAVED CHANGES:** no difference. Twelve sessions saved by main's own code (`26008af6`), with every scene of each loaded in turn: 228 pins, none edited (`OutScenesAsSavedTests`). The older as-saved classes and the factory presets: their pins untouched, all pass. Golden: identical, 139 documents.
- **Test 3, SOLO IS MUTE:** no difference, on every golden with each set of outputs soloed (179 documents, 2,685 pairs of renders).
- **Tests 5, 6, 8, 9, 11, 17, 18:** `OutKeysTests`, 38 tests, all pass. Test 15: Compact's 41 pictures and the Minis' stopped pictures are the same as main's; the clearing taps pass on the real page in Compact.
- **Test 12, frames:** unchanged by the revision; the lists are above ("Every frame").
- **Test 13, pictures:** eight sheets of the twelve states (melodic and drum, dark and light), in `build/out-keys-pictures/stage-revised/`, and the real page's own in `build/out-keys-pictures/page-revised/`. Looked at; sent to Paul.
- **Test 16:** 0 allocations over 116 documents in Release; the same output at 64, 256 and 1024 frames (the pins); four busy outputs cost 373 µs a frame to draw, where the headers' layout cost 470.
- **Existing tests changed, and why:** `FourfoldScenesTests` (the three solo masks moved from "not a scene's" to the scene's list; a solo is now an edit of a scene; one picture test clears the fixture's new solos). `OutKeysTests`: "a half's and an output's solo leave only where they cross" became "a document that holds both plays as it was saved"; "scenes don't hold the output solo" became the scene tests; the source pins of the lift follow its new signature. `FourfoldOutGridUITests`: the solo test no longer expects an S on both edges to stay lit, and the picture list has no such state.
- **Full unit suite:** 4,124 passed, 9 skipped, 0 failed.

---

# PAUL'S TWO CHANGES AFTER TRYING BUILD 21 (30 December, evening)

- **"Right now it defaults to having the mute enabled for stack, which is pretty confusing. I'd prefer unmuted with an empty stack."** Readings 2 and 26 above ("M on a half is its PLAY button") are withdrawn. M on a half is the half's own switch: `riffOn` for RIFF and DRUM, `notesOn` for STACK and KIT. A new session has every switch on, so no M is lit. A tap flips the switch and nothing else. Where a half has something to play, M and the lane's PLAY button still say the same, whichever is used.
- **"An empty stack currently shows as darkened, but I want it lit, but with no visible ranks."** In the keys' layout a half's routing buttons darken only for a mute: its own M, PLAY RIFF or PLAY STACK off in the header, the lane's old switch. A half with nothing to play is lit in its lane's colour and shows no ranks.
- **"While that's running, I also want these changes on the mini versions."** The Minis' OUT has no M over a half (a lane's header mutes it). What applies there is the empty stack: lit with no ranks, in the same function (`outHalfNotMuted`, both layouts). Compact draws with the Minis' layout and changed with them.
- **Mine:** a kit whose second drum is off counts as the drum session's empty stack (a new drum session's kit is on, so this is seen only in older sessions). Nothing saved changes sound: all of it is what is shown, and what a tap on M writes.

---

# THE ADVERSARIAL REVIEW OF 31 DECEMBER (Paul asked for it, with inefficiencies in particular)

Three reviewers read the session's commits without building anything: the engine and scenes, the page's logic, and cost alone. Each finding was then checked against the code before anything was changed.

## Fixed
1. **Held solos at a landing (important; the engine reviewer).** A prepared scene carried the solos as they would sound when it was prepared, holds included, and the render thread played those from the line until the main thread wrote the landing down. So a finger lifted off PLAY RIFF (or the lane's SOLO tile, or MIX's S) in the last 130 to 160 ms before the line was still "held" for up to a tick after it: the other lanes' downbeat was refused and their ringing notes cut. Before this session the kernel's live word always won there. Now the prepared scene carries its LATCHED solos alone and the kernel has a third word, what is held, which the render thread lays over them at the line (`setEuclideousSoloHeldLive`, `Router.processScenes`). The "words seen at the landing" rule is gone with it, and with it the small window in which a newer word that equalled the old one lost.
2. **A stopped lane on OUT (important; the page reviewer).** Twenty-two factory presets (CHORD ARP and the others of the first file; this said forty-one until 2027-01-01) ship lane 4 with its own old switch off. Its halves were dark with no M lit, the first tap on an M only lit it, the second started the WHOLE lane, and undoing both left it playing. Now both Ms are lit, one tap starts that half alone, and the page first turns the stopped lane into a started one with both halves off (no undo step, no change in sound) so that undo goes back to silence.
3. **Two writes of a scene's fields did not tell the live words** (a SEQ row loaded while stopped, and a preview abandoned): with no page alive the old solos played on. Both call `soloFollowsDocument` now.
4. **Undoing a preset load** brought the old scenes back without the session's BEFORE. A preset's undo step carries it now; no other step touches it.
5. **A word set by itself while a pair waited for its snapshot** dropped the pair, and the pair's other word was never written. It joins the pair now. A session that arrives while a pair waits drops the pair.
6. **The Minis and Compact:** with PLAY RIFF off, a lane's header read muted beside a lit empty stack. A lane that reads muted is dark throughout again.
7. **`was` was taken before a landed scene had been followed** in a key's down and lift, so the waiting word could be skipped. It is taken after.

## Inefficiencies: what was found, and what was done
None on the render thread (two more integers a window; with a scene landed and not yet written down, two field reads and two ORs), none per snapshot build worth the name, none per tick. With nothing held and nothing soloed the page did no new work.
- **While a key was held, the page laid the held keys over the session again at every reading**, 100 to 200 times a pass, and with an M on a half held each reading copied all four lanes (16 to 40 copies a pass, up to a thousand a second while playing). Now it is worked out once a pass by the root and handed to the page (`OutKeysSeen`), from a doc with no lanes in it.
- **With an output's solo latched, each routed button asked "is my output silenced" on every frame**, and each asking worked out all four outputs twice (up to 72 times a frame). It is two bit tests now, proven equal to the one function (`testTheStatesOwnShortAnswersAreTheOneFunctions`).
- **Every edit of the page** copied a whole lane 128 times to draw the scene slots' pictures. Read in place now.
- **Per snapshot and per landing:** one whole-document copy with no key held, and a full doc built to read two bytes. Both gone. With a key held the lanes are read only for an M on a half.
- **Per touch:** the two solo words were each worked out twice; opening the presets or the reel with nothing held re-ran the whole page. Fixed.
- **The slowest new test** (every golden with each set of outputs soloed) built two event lists as text for each of 2,685 pairs; it compares hashes now and writes the text only where they differ.
- **A bug of my own in these fixes, caught by the existing tests:** the doc without lanes also dropped the header's masters, and laying it back wrote them on. Fixed before it left the branch.

## Not changed, and why (in the pending list)
- A key of OUT pressed or lifted just before a landing is not in it (the outputs' side travels in the snapshot, which is prepared ahead). Reading 28 understated the window.
- Compact cannot clear a half's solo unless a lane is silenced whole. Dev-only layout.
- A held M on a locked lane and the lock: plausible, not traced to the end.
- A Controller side's count after a session load; the order of keys held in two windows.
- The four output letters drawn as text each frame; a torn read of snapshot and words inside one render callback (older than this work).
- An M tap composes the chain twice (the key's own publish, then the edit's): one snapshot results, and separating them would move the order the tap's sound depends on.

---

# THE MINIS TAKE THE KEYS (31 December)

Paul: "Why aren't the out grid changes on the mini versions?" Because the ferry kept the Minis on the old grid until he decided (6.2, 6.3), and because I read his "I also want these changes on the mini versions" of the evening before as the empty stack alone. Both Minis have the keys' layout now, by the one switch in `outTab`; Compact alone keeps the headers. The sizes are the ones in "The layout at the Minis' view sizes" above; `PhoneLayoutTests` now holds the keys to every floor of 1.10 at every room it tests.

---

# ONE PLAY (1 January 2027)

Paul: "My biggest problem is that mute on outs' top axis and play on the lanes have two languages for the same behaviour." The M over a half is gone: the key is the lane's PLAY button (`OutKey.halfPlay`, ids `out.key.p.1` to `8`). Every place above that says "M on a half" is history. What a half shows and what a tap does: `Docs/fourfold-architecture.md`, "ONE PLAY".
