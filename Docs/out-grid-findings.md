# OUT GRID ferry — step 1 findings (2026-12-24)

Branch `feature/out-grid`, cut from `origin/main` 3755a3c7. Ferry text and Paul's approved readings: `Docs/ferry-out-grid.md`.
"Page" is `Fourfold/UI/EuclideousPage.swift`; files without a folder are in `Fourfold/Engine/`. Line numbers are those of 3755a3c7.

## (a) The bottom-right panel
- `sequencerPanel(maxWidth:maxHeight:fxAvailable:portrait:showTabRow:)` page:14096. Mounted at page:2251 (every full layout, in `page.seq`) and page:2503 (Compact, `showTabRow: false`). Card radius 12, padding 8.
- The strip is `sequencerTabRow` page:14149, 20 tall, pills (selected #DFE3EA), widths from `euclideousSeqTabWidths` (`EmitterRatchetUI.swift`:15), ids `emitterTab.<case>`.
- Tabs come from `EuclideousSeqTab.visible(fxAvailable:scenesVisible:seqVisible:)` (`Derivations.swift`:6728): MUTE · RATCH · CC · SCENES in a release build, and SEQ after them in a dev build. The same in MELODIC and DRUM.
- The chosen tab is `@State sequencerTab` page:1138, view state only: never saved, opens on MUTE. `sceneReturnTab` page:1139 is where Compact goes back to from SCENES.
- Compact has one combined strip, `compactRightTabRow` page:2461: the grid panel's tabs, then MUTE · RATCH · CC. No SCENES there.
- The body below the strip is `euclideousSeqTabBodySize` (`Derivations.swift`:5744) = panel − 16 wide, − 40 tall. It subtracts the strip even in Compact, which has none, so OUT takes its own height there (panel − 16) to fill the panel (§1.6).

### Frames (page points; button = one of a cell's two)
| iPad | Landscape panel | Button | Portrait panel | Button |
|---|---|---|---|---|
| mini, 10.2-inch | 380.7 × 319 | 37.8 × 58.8 | 387 × 319.7 | 38.6 × 58.9 |
| Air 11 | 380.7 × 319 | 37.8 × 58.8 | 390 × 345.7 | 39.0 × 65.4 |
| Pro 11 | 382 × 373 | 38.0 × 72.3 | 397 × 350.3 | 39.9 × 66.6 |
| Pro 11 M4 | 387.3 × 373 | 38.7 × 72.3 | 397 × 355.7 | 39.9 × 67.9 |
| Air 13 | 380.7 × 402 | 37.8 × 79.5 | 406.7 × 331.8 | 41.1 × 61.9 |
| Pro 13 | 380.7 × 402.2 | 37.8 × 79.6 | 410 × 334.6 | 41.5 × 62.6 |

| Compact window width | 730 | 800 | 834 | 900 |
|---|---|---|---|---|
| Panel width | 230 | 300 | 334 | 399 |
| Button width (95 or more tall) | **19.0** | **27.8** | 32.0 | 40.1 |

Compact goes under §1.5's 32 below an 834 pt window (it is a dev-only setting, off by default). The other layouts pass 32 × 44 in page points; the whole page scales down in a small window, so the smallest button on a screen is 34.3 × 53.3 (10.2-inch, landscape).

## (b) The DRUM and SEQ tabs
- **One DRUM tab:** the grid panel's `EuclideousRiffPanelTab.drum` (`StackGrid.swift`:284), shown while `euclideousDrumGridVisible` (`StackGrid.swift`:307) is true: dev builds only, in both modes. Its view is `drumGridView`.
- **One SEQ tab:** the bottom-right strip's `.seq`, shown while `fourfoldSeqEnabled` (`FourfoldScenes.swift`:16) is true: dev builds only. The same flag gates the editor (page:2134, :2292, :3110), REC (`FourfoldAudioUnit.swift`:955), the switch (:618) and the stored running state (`fourfoldSeqSwitchRead`, `FourfoldScenes.swift`:22). REC is on the SEQ tab only.
- **A release build shows neither already.** §6.3 and §6.4 therefore change dev builds only, and a release build already reads a stored running sequence as stopped.
- Of the drum grid's stored values, RATE, FEEL and REPEAT are heard. INTENSITY and VARIATION have been silent since 2026-12-08 (`Router.swift`:5834). Pinned as they are.
- **No SEQ control is a host parameter,** and neither is a drum pad or a tab. (Corrected 2026-12-24: this line first said Fourfold has no host parameters, as `CLAUDE.md` does. It has 70, `fourfoldParams()` in `FourfoldParam.swift`:53.)

## (c) Each part's output mask
- `EuclidLine.riffOutMask` / `notesOutMask` (`Models.swift`:352–353), four bits each, nil = the part's own output (MELODIC: output n for lane n; DRUM: A). The drum uses the first, the kit the second. Read through `riffOutMaskResolved(lane:)` / `notesOutMaskResolved(lane:)`.
- One writer, `euclideousPartOutToggle` (`Derivations.swift`:14276): RIFF tab page:6530, STACK tab :8703, MIX :3748, the POOL row. The two DRUM tabs do the same sum inline (page:10693, :11193). One undo step each, through `editStep`.
- **A mask may be empty** (stored as 0, a silent part).
- A sounding note is not touched when its output is switched off: the mask is read when a note is struck (`Router.swift`:3037, :2413), so it rings to its planned end. A legato hold ends at the lane's next hit.

## (d) The PLAY flags and the masters
- `riffOn` (`Models.swift`:393) and `notesOn` (:592), nil = on. Written by `cardBackToggle` (page:3859), one undo step. KIT needs `swapOn` (:904) as well; STACK also needs a lit note.
- Masters `riffMaster`, `stackMaster`, `drumMaster`, `swapMaster` (`Models.swift`:5198), nil = on. Written in `Fourfold/Shared/FourfoldRootView.swift`:271–302, one undo step each. The one gate is `laneSounds(lanePlay, master)` (`Derivations.swift`:11856).
- **Not in the ferry: each lane has a third switch,** `enabled` (`Models.swift`:1631), the PLAY tile in MIX (page:3738). The factory presets ship lane 4 stopped by it. Turning a part's PLAY on turns it on too (page:3890). Undo and scenes leave it alone.
- A part that is off, or whose master is off, or whose lane is stopped, is not computed at all: it walks no notes, so it has none to report as silenced.

## (e) and (h) The output mute and the painted cells are ONE stored value
- `PluginState.euclideousOutputMutes` (`Models.swift`:5030): per output `EuclideousOutputMute` (`OutputMute.swift`), sixteen cells (`cells16`, 1 = sounds) and their unit (`muteUnit` 0–3 = 1/16, 1/8, 1/4, BAR).
- **"Muted" is not a field.** An output shows as muted when all sixteen cells are clear (`isFullyMuted`, Paul's one rule of 2026-12-12).
- Writers, all through `onEditOutputMute` (`Fourfold/Shared/FourfoldRootView.swift`:579, one undo step per tap or stroke): MIX's emitter tap page:3754 (`toggledFull`: anything sounding → all clear; all clear → all sounding), and the MUTE tab's cells and unit page:14205–14208.
- Engine: `Router.swift`:2439 refuses the strike before either cable is written, so **a muted output takes the note off ALL as well**, unless another unmuted output carries it. A note already sounding is cut at the first muted cell (`euclideousLaneMuteStart`, :2474). A kit hold's preview ignores it.
- Copied by scenes (`FourfoldScenes.swift`:50), three factory presets (`EuclideousPresetsExtended.swift`:477, :552, :722), undo (`Models.swift`:5832), and the resync after a host restore.
- **Host parameters** (corrected 2026-12-24, as in (b); the plan Paul approved said there were none): "Out a…d Mute" (addresses 2000, 2100, 2200, 2300; `FourfoldParam.swift`:97) reads "all sixteen cells clear" and writes 0 or
  all sixteen, so a host that mutes and unmutes an output wipes its painted pattern, as MIX does. The units and single cells have none. For §4.3, "Lane n Play", "Riff Play" and "Stack Play" (1000, 1010, 1020, then +100 a
  lane; :77, :83, :88) write the lane's three switches, and "Play riff" and "Play stack" (2 and 3) two of the four masters. OUT writes the same fields and adds no parameter.
- An older per-lane mute (`EuclidLine.muteCells16`) is still live in the engine for old sessions and has no view. Not touched.

## (f) MIX's part solo
`euclideousPartSoloSilences(lane:part:soloMask:partMask:)` (`Derivations.swift`:11830), which the engine asks through `euclideousPartAudible`. The page asks it through `partSoloSilenced(_:part:)` (page:3953). Views dim to `EuclideousLaneDimStyle.opacity` (42 %), eased over `easeSeconds`, once.

## (g) The note feed
`NoteRollRing.swift`: one `NoteRollRecord` per struck note, drained at 30 Hz (`Fourfold/Shared/FourfoldRootView.swift`:1615) into `NoteRollLive`, which the MUTE roll, the STACK and KIT grids and MIX read.
- **It carries:** part (so lane), note, velocity, start beat, planned length, the outputs the note left on (bits 0–3), rank 1–8, kit rank 1–8, second-drum mark, and an END record when a note is cut before its planned end.
- **It doesn't carry silenced notes.** Every output muted → no record at all. Some muted → the record lists only the others. Part or master off, solo, CHANCE, OFF → nothing.
- Velocity is the one sent, FILL swell, MIX VEL and each output's ratchet shape included. One exception: a DRUM lane scales the wire velocity once more by its retired ladder's eighth role (`Router.swift`:2449), which is 100 % unless a session from before 2026-12-08 changed it.
- The length doesn't know about the cut at a painted cell. OUT works that out from the same function the engine uses.
- A MELODIC riff note's rank is found from its pitch (`euclideousPoolRankOf`, `Derivations.swift`:13273): the lowest rank when two hold the same note. The stack and the kit pass their ranks.
- A stack note equal to the riff's note is one MIDI note, on the riff part. The same goes for a kit note equal to the lane's drum.
- The live model is cleared at every start and at every jump back, which includes each pass of a host loop. Labels must survive that, so OUT keeps a model of its own.

## (i) The lane header and the cells
- `EuclideousStackHeaderView` (`Fourfold/UI/StackGridViews.swift`): the lane's colour, radius 5, the number in ink #0D0F14, 16 tall today.
- `EuclideousStackCellView`, dark: unlit #1F2127 with a 1 pt lane border (30 %; on a drum lane 1.5 pt at 35 %); lit at rest the lane at 50 %, text #F2F4F7; sounding the lane at 100 %, a 2 pt #F2F4F7 edge, ink text, a 4 pt glow.
- The same cells, light: unlit #D8DAE0; lit the lane's ink at 50 %; sounding the lane's ink at 100 % with a #15171C edge and #F7F8FA text. The light values come from `FourfoldTheme.swift`: named where a colour has a role, else its lightness mirrored.

## (j) Where ALT, FILL, RATCH and MONO send notes
- **ALT ignores the part's mask:** its OUT, when on, replaces the mask for that hit (`Router.swift`:4854, :5265). 0 is a rest.
- **RATCH** is per output and repeats only where the note already leaves (:6384).
- **FILL** uses the parts' own masks.
- **ANSWER TRADE** plays a lane's hits through its partner's part and mask (:6144).
- **Pad and TEST auditions** go straight to the outputs and make no record, so OUT can't light for them.
- **MONO** is only the riff's MONO | POLY mode here. It routes nothing.

## Where the spec and the code disagree
1. §4.2, §5: the mute and the painted cells are one value (e). Approved: OUT remembers a painted pattern while the page is open.
2. §4.6's silenced notes: a part that is off doesn't walk, so its buttons are drawn at rest in grey. Notes held back at an output (its mute, or a painted cell) can be flagged, and §5.4 needs it: one byte on the record.
3. §6.3, §6.4: neither tab is in a release build today (b).
4. §1: the panel is 380.7 × 319 in landscape and 387 × 319.7 in portrait at the reference sizes, not 390 × 332.
5. §1.5: Compact is under 32 wide below an 834 pt window.
6. §2.9: a riff slot is named by pitch, as above. Passing the riff's own rank would be a second engine change, which §4.5 doesn't allow.
7. §5.3: on rows taller than 69 the strip starts above the tile's bottom 20, so the area that clears it grows just enough to hold it.
8. `enabled`, the lane's PLAY tile in MIX, isn't in the text (d).
9. The built-in guide (`Docs/manual/fourfold-guide`) describes the MUTE tab. Not in this ferry's scope.
10. §6.4, §9 test 13: SCENES has no punch. Its ferry (2026-12-21) was reviewed and not built, so there is nothing to keep and no test of it.
11. §9 test 14: output is not identical at 64, 256 and 1024 samples on main either. RATCH's hit counts, a drum FEEL that pushes hits early and a painted cell read a hair before its line follow the buffer, and the same-note guard ends a note a buffer and a half before the next one, by design. Each size is pinned to what main played at that size.

## As built (2026-12-24)
### Every frame (page points; printed by `OutGridTests.testFramesAtEveryLayout`)
Rows and columns are 4 apart, a cell's two buttons 2.5. The token is 28 across in the middle of its tile; with a painted pattern the strip is 28 × 3, 4 below it, and the pair is centred.

| Layout | Panel | Grid | Lane header (28 tall) | Row, and the tile (36 wide) | Button | Page drawn at |
|---|---|---|---|---|---|---|
| mini landscape | 380.7 × 319 | 364.7 × 279 | 78.2 | 58.8 | 37.8 × 58.8 | 0.952 |
| mini portrait | 387 × 319.7 | 371 × 279.7 | 79.8 | 58.9 | 38.6 × 58.9 | 0.914 |
| 10.2-inch landscape | 380.7 × 319 | 364.7 × 279 | 78.2 | 58.8 | 37.8 × 58.8 | 0.908 |
| 10.2-inch portrait | 387 × 319.7 | 371 × 279.7 | 79.8 | 58.9 | 38.6 × 58.9 | 0.98 |
| Air 11 landscape | 380.7 × 319 | 364.7 × 279 | 78.2 | 58.8 | 37.8 × 58.8 | 0.992 |
| Air 11 portrait | 390 × 345.7 | 374 × 305.7 | 80.5 | 65.4 | 39 × 65.4 | 1 |
| Pro 11 landscape | 382 × 373 | 366 × 333 | 78.5 | 72.2 | 38 × 72.2 | 1 |
| Pro 11 portrait | 397 × 350.3 | 381 × 310.3 | 82.2 | 66.6 | 39.9 × 66.6 | 1 |
| Pro 11 M4 landscape | 387.3 × 373 | 371.3 × 333 | 79.8 | 72.2 | 38.7 × 72.2 | 1 |
| Pro 11 M4 portrait | 397 × 355.7 | 381 × 315.7 | 82.2 | 67.9 | 39.9 × 67.9 | 1 |
| Air 13 landscape | 380.7 × 402 | 364.7 × 362 | 78.2 | 79.5 | 37.8 × 79.5 | 1.148 |
| Air 13 portrait | 406.7 × 331.8 | 390.7 × 291.8 | 84.7 | 61.9 | 41.1 × 61.9 | 1.2 |
| Pro 13 landscape | 380.7 × 402.2 | 364.7 × 362.2 | 78.2 | 79.6 | 37.8 × 79.6 | 1.156 |
| Pro 13 portrait | 410 × 334.6 | 394 × 294.6 | 85.5 | 62.6 | 41.5 × 62.6 | 1.2 |
| Compact 730 | 230 × 439 | 214 × 423 | 40.5 | 94.8 | **19 × 94.8** | 1 |
| Compact 800 | 300 × 445 | 284 × 429 | 58 | 96.2 | **27.8 × 96.2** | 1 |
| Compact 834 | 334 × 445 | 318 × 429 | 66.5 | 96.2 | 32 × 96.2 | 1 |
| Compact 900 | 399 × 445 | 383 × 429 | 82.8 | 96.2 | 40.1 × 96.2 | 1 |
| Compact 1024 | 456 × 613 | 440 × 597 | 97 | 138.2 | 47.2 × 138.2 | 1 |
| Compact 1194 | 534 × 726 | 518 × 710 | 116.5 | 166.5 | 57 × 166.5 | 1 |

In bold: under §1.5's 32 wide. Compact is a dev-only setting; nothing in it was shrunk. No other layout goes under 32 × 44, in page points or on the screen.

### Light-mode values (dark is the ferry's own)
| What | Dark | Light |
|---|---|---|
| Button, not routed | #212429, border lane 22 % | #D6D9DE, border lane ink 22 % |
| Button, routed | #1D1F24 mixed 27 % to the lane | #EBEDF0 mixed 27 % to the lane's ink |
| Button that can't sound, its label | #2C2F36, #959BA6 | #C9CCD3, #626873 |
| Highlight, routed / not | white 14 % / 6 % | white 70 % / 40 % |
| Lip, recess | black 32 %, 30 % | #15171C at 18 %, 12 % |
| Label | #D3D6DC | #3F444D |
| Gate line | white 34 % | #15171C at 34 % |
| Sounding slot; the main drum's | lane mixed 45 % with white; lane 80 % | lane ink; lane ink 80 % |
| A note held back | #7A808A at 50 % | #626873 at 50 % |
| Muted lane header, its number | #212429, border lane 50 %, #8A909A | #D6D9DE, border lane ink 50 %, #626873 |
| Painted cell: sounds / muted / now | #AAB0BA / #3A3E47 / #F2F4F7 | #3F444D / #A3A8B1 / #15171C |
| Output tile | #1D1F24 | #EBEDF0, the panel's own fill, so the tile has no visible edge (as on the MUTE tab) |

The lanes' inks in light mode: #AB4140, #0073A2, #8C6000, #3A7B20.

### What draws for silenced notes (§4.6)
- **An output mute or a painted cell held the note back:** its slot lights grey. The note feed carries one new byte for this, `NoteRollRecord.mutedOuts`.
- **The part's PLAY, its master or its lane is off:** the button is grey and still. The engine doesn't walk such a part, so there is no note to draw.
- **MIX's solo silences the part:** the button is at 42 % and still.

### After Paul tried it (2026-12-24)
"Toggling cells on and off results in huge latency [on the visuals]. The cells also flash too much. Could we have the colour and brightness of the cell static and only have the bars flash? Also, can you check the accuracy of the flashes to make sure they reflect the sound?" What that replaced in the ferry:

| Ferry | Now |
|---|---|
| 2.7 the label turns white while lit | it keeps its resting colour; only the name changes |
| 2.8 the gate line is #F2F4F7 while the note sounds | it grows with the note at the brightness it keeps |
| 3.3 the button's light and its 7 pt glow | gone: a button's colour says only how it is routed, muted or stopped |
| 3.4 the light: up over 50 ms, out over 220 | a bar's: full from its first frame, settling to 72 % while held, out over 80 ms. A token keeps the ferry's |
| 3.6 an ALT note on a button that isn't routed lights its slot and its label | its slot only |
| 3.7 one Canvas for the whole grid | three layers; one timeline still, and only what moves is on it |
| 4.1 nothing changes until the finger lifts | the grid shows what the lift will write from the moment the finger lands. The write is still one, on the lift |
| — | a button switched off is dark at once, though its last note rings on (the STACK grid's rule) |

**The notes against the sound:** 110 documents (the pinned ones that stay on one scene, and every factory preset), 18,890 notes compared with each output's own cable: none missing, none extra, every velocity right, every start exact, every end within 0.02 ms. (The end of a note that shares its pitch with another part on one output can't be told from the cable.)
**One gap in the bars:** a drum FILL's kit notes lit none, because the feed names no rank for them (701 notes, in six of the documents). They light the slot that holds the drum they play now; a fill's drum from outside the kit (picked by hand, or LAND's) takes the whole recess, as the main drum does.
**In the running app** (simulator, two runs of iPadOS): the page's clock is 1 to 10 ms ahead of the sound and moved 2.4 ms in ten minutes; a bar is first drawn 1 to 38 ms after its note begins, about 20 as a rule: the feed is read 30 times a second, and then there is the frame.
