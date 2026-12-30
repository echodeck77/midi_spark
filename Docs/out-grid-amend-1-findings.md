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
4. **§4.3, "within one buffer".** A part solo has a live word and is heard in the next buffer. PLAY flags and output mutes reach the render thread only in a snapshot, so a held M, and an output's S, are heard as a mute tap is today: after the snapshot is rebuilt, one turn of the main queue later. Giving them live words would mean a second reading of mutes and PLAY flags all through the Router; not done, for THE RULE's sake. The time is measured and reported.
5. **§3.6 and sounding notes:** as (d). An output's M or S doesn't cut a ringing note; a half's S does; a half's M cuts only notes that hold until the next one.
6. **§3.6, "comes back in time":** a muted half or output keeps walking, as built. Two counters are not pure functions of the beat and can differ after a mute, today as after this ferry: an output's ratchet counts the hits that were struck, and a riff's CLIMB offset moves only while the riff plays.
7. **§3.4 lane copy and paste:** there is none (f).
8. **§2.8, "the label's line starts 15.75 above the bottom and the gate line 5 above it":** read as 5 above the bottom, which leaves the label 10.75 of height; 5 above the label's line would put it inside the slots.
9. **§6.3's sizes:** Mini Melodic's are no longer those three (g).
10. **The Controller** shows the new layout (g).
11. **§4.6:** in lock mode the panel takes no touches, so the keys take none; in random mode they work.
12. **A locked lane's M** does what its PLAY button does: no undo step, and it goes back at the next grid line.
