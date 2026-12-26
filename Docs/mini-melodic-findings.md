# FOURFOLD MINI MELODIC SEQUENCER 1 — findings (2026-12-25)

Branch `feature/mini-melodic`, cut from `origin/main` afccae95 (OUT GRID is on main: `c06ea1ab`, then `4efec651`). Ferry text and Paul's answers: `Docs/ferry-mini-melodic.md`.
"Page" is `Fourfold/UI/EuclideousPage.swift`, "D" is `Fourfold/Engine/Derivations.swift`, "AU" is `Fourfold/Engine/FourfoldAudioUnit.swift`; other files without a folder are in `Fourfold/Engine/`. Line numbers are those of afccae95.
Main moved on while steps 6 to 8 were made (26594df6, the FOURFOLD CONTROLLER). The branch stands on that now; what it changed here is under "On the new main".
Sizes marked *sums* were worked out from the layout functions by hand; the numbers the tests found replace them (last section).

## (a) Fourfold's targets
- `project.yml`: the shared template `FourfoldEngine` :20-60 (sources `Fourfold/Engine`, `Fourfold/UI`, `Fourfold/Shared`, the guide folder; flag `FOURFOLD` :35; device family 2 :41; version 1.1.0 (18) :44-45; Debug at `-O` :53), the app `Fourfold` :111-201, the extension `FourfoldAU` :202-217, the tests :254-374, the schemes :376-425.
- App: `com.paulbarrett.Fourfold`, iPad only, iOS 15.0, all four orientations, home-screen name "Fourfold", file sharing and open-in-place on, background audio. Extension: `com.paulbarrett.Fourfold.AU`. Team `U9LCUSTWSQ`.
- Audio unit (`Fourfold/AU/Info.plist`, hand-maintained): type `aumi`, subtype `Frfd`, manufacturer `PBrt`, name "Paul Barrett: Fourfold Euclidean Sequencer", version 65536. `Frfc` is taken by "Paul Barrett: Fourfold Controller" on `origin/feature/controller` (not on main).
- The app makes its own audio unit from `FourfoldAudioUnit.componentDescription` (AU:1196, subtype hard-coded) at `Fourfold/App/FourfoldEngine.swift`:110. The app's five virtual MIDI sources and one destination are named "Fourfold …" with fixed unique ids from `FRFD` (`Fourfold/App/FourfoldMIDI.swift`:10-11, :34).
- 8x8 State (`MidiSpark`, `MidiSparkAU`; `App/`, `AUExtension/`) shares no source file with Fourfold, only the Atomics package.

## (b) The page layout
- One size decides everything: `fourfoldPageSizing(view:bottomInset:compactMode:)` (`Fourfold/UI/FourfoldPageSizing.swift`:35) gives the size class and the scale. Classes FULL and COMPACT (D:5934, :5949); Compact is a dev-only setting, off in release (page:1792-1800).
- Frames: `euclideousPageLayout` D:5822 (and :5858), floors `euclideousPageFloors` D:5767, scale-to-fit `euclideousScaleToFit` D:5908 with the references 1190 × 726, 814 × 1102 and 730 × 594 (D:5887), Compact `euclideousCompactLayout` D:5999, its strip `euclideousCompactStripParts` D:6032.
- Readers of the frames: page:2004 (sizing), :2041 (which body), :2160 (settings), :2227 (`pageGeometry`), :2243 (`pageBody`), :2351 (`compactBody`), :2523 (Compact's overlays), :8397 (RANKS), :8458 (FILL POOL), :8912 (ORDER / VOICES / SPREAD); `Fourfold/Shared/FourfoldRootView.swift`:165-230 (measures the view) and :1337 (the header's foot); `Fourfold/App/FourfoldPageHeightTest.swift`:208.
- **LAYOUT AT EVERY SIZE 1 never landed** (`Docs/compact-layout-findings.md`:61, `Docs/euclideous-status-log.md`:12677). Only its scale-to-fit exists.

## (c) MELODIC's lane tabs
- `euclideousLaneStripOrder` (`LaneViewStrip.swift`:58): POOL · EUCLID · RIFF · STACK · VELOCITY · GATE · RESETS · FILL · ALT: the ferry's nine, in its order. MIX is hidden (:54), ANSWER hidden (:39). The strip is 28 tall, 10 pt heavy.
- A card body is `tabContent` page:4589. At Fourfold's two references it is 360.7 × 233 (landscape) and 367 × 233.7 (portrait).

| Tab | Smallest whole body (height) | Width | Where |
|---|---|---|---|
| POOL | 210 (its rows squeeze from 248 to 224; below 210 it scrolls) | 352 for full discs | D:14268, :14309; page:9935 |
| EUCLID | 216 | 340 | D:5373 |
| RIFF | 225 | **348** | D:8027 |
| STACK | **226** (seven rows of 28, 6 apart) | | `PlayAsRowsUI.swift` |
| VELOCITY | no floor in code (cells 29.5 tall at 226; 33 at the reference) | | D:15422; page:7250 |
| GATE | as VELOCITY, less a 28 pt switch | | D:16120 |
| RESETS | 166 one part on · **238** RHYTHM and MELODY both on · 202 / **274** with a value strip open | 330 | `RestartEditorUI.swift`:303 |
| FILL | 190 (rows squeeze 36 → 30 at 207, then the roll) | | `FillTabV2.swift`:57 |
| ALT | 220 | | `AltCard.swift`:34 |

- **RESETS already overflows in Fourfold.** With RESETS open the page also shows the 46 pt ALL row above the cards (page:2222), and the card bodies shrink to about 205. RHYTHM and MELODY both on needs 238 there. The log says the same of an open value strip ("drawn, not clipped", RESETS V3 AMEND 1, `Docs/euclideous-status-log.md`). Reported, not changed.

## (d) The grid panel
- Tabs `euclideousRiffPanelTabs` (`StackGrid.swift`:313): RIFF · STACK · VEL/GATE in MELODIC, VEL/GATE always last.
- Bare views (without the panel's own padding and tab row): the riff grid needs **269** tall (eight rows of 24, D:5470); the stack grid's rows are (H − 41) ÷ 8 (28.5 at 269); the velocity and gate grid's cells are 17.9 tall at 269 (18.9 at Fourfold's landscape reference).

## (e) OUT
- `outGridFrames(panel:tabRow:)` after `OutGridFrames` D:16567; the view is `Fourfold/UI/OutGridViews.swift`, mounted by `sequencerPanel` page:14148. Header row 28, four equal rows 4 apart, lead tile 36, no button under 32 × 44.
- At a 351-wide box with 269 to fill: about 36 × 56 per button (*sums*).

## (f) The header and the transport row
- `fourfoldHeader` page:2620: mark and FOURFOLD, undo, redo, MELODIC | DRUM (:2931), the status button (`headerSourceButton` :2797, drawn by `EuclideousHarmonyHeaderButton` in `Fourfold/UI/HarmonyPage.swift`:742), HOLD and LATCH (:2836), the PLAY masters (`headerMasterButton` :2863, fixed 124 × 24), LOAD, REEL (:2975, dev only), "?", settings.
- Fit steps `EuclideousHeaderNotesTrim` D:4935, :5180: full → no next chord → no lamp → key only. The key text is never cut in Fourfold.
- Transport row `FourfoldAppView.transportBar` (`Fourfold/App/FourfoldAppView.swift`:67): 52 tall, 464 pt + the tempo slider. − and + step by whole BPM.

## (g) Everything that covers the lanes or the page
| View | Where | Smallest size as built | In the Mini |
|---|---|---|---|
| HARMONY | `Fourfold/UI/HarmonyPage.swift`:27, mounted page:3113 | block 769 × 610 | step 6, split into KEY · CHORDS 1 · CHORDS 2 |
| Settings | `Fourfold/UI/EuclideousSettingsSheet.swift`, width D:4709 | 448 wide, narrower as it's given; a ScrollView | step 6 |
| LOAD | `Fourfold/UI/PresetBrowser.swift` (`presetsOverlay` RootView:864) | 460 × 520 | step 6 |
| HELP | `Fourfold/Shared/FourfoldHelpView.swift`, page:2114 | a web page | hidden: no button in §4.1 |
| Reel | `FourfoldReelBrowser`, RootView:857 | | hidden (dev only in Fourfold too) |
| MIX, KIT picker, FILL POOL | page:2282, :2311, :2131 | | hidden with DRUM and MIX; FILL POOL opens on DRUM lanes only |
| RANKS, ORDER / VOICES / SPREAD, riff CLEAR menu | page:2128, :2138, :2076 | card-sized | inside the box |
| RESTART, PLAY AS | page:2063, :2123 | card-sized | can't be opened, as in Fourfold: nothing mounts the row that opens PLAY AS (`playAsSequenceRow`) any more, and the RESETS tab took RESTART's place |
| Lane copy or compare | none exists | | |

## (h) Random and lock
- Dice and padlock are shown in test builds only (`euclideousStripTilesVisible`, `LaneViewStrip.swift`:151). Random works on one lane and needs no other card; its card has 204 of fixed height plus a picture. Lock needs 252 (hint from 276, `EuclideousLock.swift`:482) and ends with a tap "off the lane cards". Left out of the Mini, as Paul chose.

## (i) DRUM, and how a document arrives
- Stored per lane (`EuclidLine.laneMode`, `Models.swift`:895); the session's mode is lane 1's (D:14637). A document with lanes in different modes is from before 2026-12-06.
- DRUM factory presets: the 13 in `EuclideousPresetsExtended.swift`:32, at the end of the roster (numbers 50–62): the 50 MELODIC ones keep Fourfold's numbers.
- Three MELODIC factory presets use what the Mini hides: RATCH ROLLS, CC RIFF FILTER, CC HIT RAMP. They are listed; they sound as in Fourfold.

| Road | Where | In the Mini |
|---|---|---|
| LOAD, a user preset | `loadPreset` AU:1518 → `applyPresetDocument` :1466 | refused: greyed in the list, nothing changes |
| LOAD, a factory preset | `loadFactoryPreset` AU:1435 | no DRUM preset in the list |
| The host's preset menu | `currentPreset` AU:1543 | refused: the document stays, the host's choice is put back |
| The host's session | `fullState` setter AU:1652 (getter :1642) | refused: a new session, the data kept (the hold of KEEP UNREADABLE STATE), an alert |
| The app's own session file | `FourfoldAppModel.restoreState` | the same road |
| A preset file copied into Documents/Presets | `PresetStore` | listed by LOAD, so greyed |
| A scene that comes back by itself (REVERT, SCENES §3) | `FourfoldSceneDirector` | skipped |
| Undo / redo | the page's history | nothing DRUM can get in |

No document type is registered and nothing opens files (`onOpenURL` is not used).

## (j) Where presets and sessions live
- App: `Documents/Presets/*.fourfold` (visible in Files; reads the older `.8x8`), its session in `Application Support/Fourfold/session.state`. Extension: `Application Support/Presets` in its own container. They share nothing (no App Group).
- A preset saved by the Mini app opens in Fourfold on an iPad when the file is copied into Fourfold's Presets folder: same format, same extension. From the plug-in a file can't get out. Making it easy needs a registered `.fourfold` file type with an open handler in both apps, and an App Group (or iCloud) so app and plug-in share. Not built.

## (k) The reel
- Recording can't be left off outside the engine: `reelSetBrowsing` (AU:225, `Kernel.swift`:297) stops the old deck only; the session tape writes in every render window with no switch (`Kernel.swift`:269-283, `tapeRecorder` :546), in release builds too. Left running. It is capped at 96 MB plus one `.previous`, in the app's and the extension's own container.

## (l) The plug-in's size on an iPhone
- Not measured. AUM doesn't run in the simulator and no iPhone is attached to this Mac. The page logs its size in Debug, so the first device build says it.
- The plug-in asks for 402 × 712, just enough for TALL to be whole (`FourfoldProduct.plugInSize`). A host may ignore that. (Fourfold asks for 760 × 480, the size its window has in AUM.)

## What the text and the code disagree about
1. LAYOUT AT EVERY SIZE 1's text (1.2, 3, 5.2) isn't in the repo: the list of states for test 12 is written in this file (below), and §3.5 uses `euclideousScaleToFit`'s rule.
2. TALL's PLAY buttons are 41 tall by §5.2's own sums (74 − 6 − 24 − 3), under Fourfold's 44.
3. Built tab strips are 28 tall; the Mini's are 40.
4. The masters are 124 × 24 as built; §4.1 wants them 44 wide.
5. No info.json and no diagnostics bundle exist (`Docs/euclideous-status-log.md`:15313).
6. `CLAUDE.md` says Fourfold exposes no host parameters; it has 72 (`fourfoldParams()`, `FourfoldParam.swift`:53). The Mini keeps them, addresses included.
7. The RESETS ALL row has no place in the text; HOLD, LATCH and HELP have no control in §4.1's header.
8. §6.3 names TUTTI and LOOP. They are touch modes of the ribbons whose settings button Fourfold took away on 2026-11-17 (page:12544); nothing in Fourfold turns them on now. The Mini's ribbons are the same code and do what Fourfold's do.
9. §6.6 names FILL POOL among the pop-ups: it belongs to DRUM lanes, so the Mini never opens it.

## The baselines (step 2, on the branch point)
- **Sound:** `run.sh --golden` on unmodified afccae95 gives `Scripts/fourfold-harness/golden.txt` line for line (139) and all 132 event files: main's own record is the baseline.
- **Pictures:** 100 of Fourfold, dark, transport stopped: 1190 × 726, 814 × 1102 and Compact at 900 × 600, on every tab, MELODIC and DRUM (`FourfoldReferenceCaptureTests`, `Scripts/fourfold-harness/reference-captures.sh`). A picture is taken when two in a row are equal.
- Two runs of the SAME build still differ in 11 of the 100: antialiased tiles on the VELOCITY and GATE grids land one of two ways (at most 3,357 pixels, about ten levels). So `reference-compare.py` calls a pixel different only when it is more than 2 levels from what EVERY run of the untouched build shows there, and leaves out the system's home indicator.
- **After step 5: 0 of 100 differ.** Three runs of the untouched app left six pictures open (four with VELOCITY and GATE tiles, two with 4 pixels at the end of TILT's centre line). Those six were taken 8 times more with each build, from fresh launches (`ONLY=… TIMES=8`): every tile and edge flips between two looks, and the untouched app shows both by itself.

## The states test 12 looks at
Each in TALL at 402 × 874 and in SHORT at 375 × 667, dark and light:
1. GRIDS: RIFF, STACK, VEL/GATE, OUT, stopped and playing · the % editor on RIFF and on STACK · a ribbon held.
2. LANE n: the nine tabs, one lane colour each at least once · RESETS with one part on, both on, and a value strip open · RIFF's source picker · the STEPS picker · a lane with no input.
3. Pop-ups: RANKS, ORDER, VOICES, SPREAD, the RIFF tab's CLEAR.
4. Pages: HARMONY (each of its parts), settings (each tab), LOAD (the list, a DRUM preset greyed, a name being typed).
5. The alerts for a DRUM session and a DRUM preset · solo held on a PLAY button and on a master · a long key name.

## The sweep (step 4, `PhoneLayoutTests`; replaces the *sums* above)
**The smallest whole page:** TALL 708 tall, SHORT 614 tall, both 372 wide. In the app add 50 (the slim transport row and the 6 above it): 758 and 664 of screen between the status bar and the home indicator. One point less breaks STACK and the three grids (height) or RIFF (width).

| Screen height | App, with insets | App, without | Plug-in, with insets | Plug-in, without |
|---|---|---|---|---|
| 667 (SE) | SHORT × 0.97 | SHORT × 1 | SHORT × 1 | SHORT × 1 |
| 812 (13 mini) | SHORT × 1 | TALL × 1 | TALL × 1 | TALL × 1 |
| 844 · 852 · 874 · 932 · 956 | TALL × 1 | TALL × 1 | TALL × 1 | TALL × 1 |

The same at every width from 375 to 440. 844 has 5 pt to spare in the app, 852 has 1. Insets used (top, bottom): 667 20, 0 · 812 50, 34 · 844 47, 34 · 852 and 932 59, 34 · 874 and 956 62, 34.

**Host windows** (guesses; AUM's sizes are finding (l)): 402 × 712, what the plug-in asks for, TALL × 1 · 402 × 700 SHORT × 1 · 402 × 640 SHORT × 1 · 390 × 560 SHORT × 0.91 · 375 × 480 SHORT × 0.78 (344 wide, centred) · 320 × 568 SHORT × 0.86 · 390 × 300 SHORT × 0.49 · 844 × 390 SHORT × 0.64 · 932 × 430 SHORT × 0.7 · 667 × 375 SHORT × 0.61 · 768 × 1024 TALL × 1, 440 wide, centred.

**Each view against its box.** The box's inside at the two minimums: a grid gets 269 tall, a lane tab 226, both 351 wide at 375.

| Lane tab | Whole from | | Grid | Whole from |
|---|---|---|---|---|
| POOL | 210 | | RIFF | 269 |
| EUCLID | 216 | | STACK | 259 (its lane headers 42 tall, step 5) |
| RIFF | 225 | | VEL/GATE | 269 |
| STACK | 226 | | OUT | 220 |
| VELOCITY | 215 | | | |
| GATE | 165 | | | |
| RESETS | 218 (its rows 4 apart, not 8) | | | |
| FILL | 190 | | | |
| ALT | 220 | | | |

- VEL/GATE shares the riff grid's frame function, which shrinks its tab row below 269; its own rows would go on smaller.
- At 375 the lane tabs' cells are 66.6 wide: VELOCITY has 4.2 to spare. The grids' are 84: VEL/GATE has 21.6.
- POOL's output discs are 27 at 375 (28 from 376): Fourfold's own rule for a row under 352.
- The status button's slot: 120 at 402, 108 at 390, 93 at 375 in TALL; 65 at 375 in SHORT.

## The shell (step 5)
`EuclideousPage.phoneBody` and what it calls (header, lanes panel, box, both tab groups) and `FourfoldAppView.phoneTransportBar`. Every frame comes from `PhoneLayout.swift`; everything drawn is a view the page already had.

**The transport row** (the app alone, 44 tall, no slider): play 52 × 40 · stop 52 × 40 · − 36 × 36 · tempo 48 to 56 · + 36 × 36 · Bluetooth 44 × 36 · position 76 to 84. Buttons are Fourfold's sizes at every width from 375; the gaps come down first. A drag on the tempo is one beat a minute for every 3 pt right or up.

**What had to give way in the box, each in PHONE alone:**
- STACK's % button is 48 × 42 in Fourfold because it stands beside the panel's tab row AND the lane headers. The box's tab row is a row of its own, so STACK's lane headers are 42 tall instead of 16 (`euclideousStackGridLayout(phone:)`); the % editor's LANE band is that row.
- RIFF's source picker ends where the LEN row begins, not at a fixed 130, which is measured on Fourfold's card and cuts the ADVANCE row in half in TALL's taller body.
- RESETS: rows 4 apart. The ALL row stands along the BOTTOM edge where there is room (at the top it would push every row down each time it came or went); with RHYTHM and MELODY both on there is room from a 268 pt body. A value strip that doesn't fit takes its own PASS · BAR row's place until it closes. The ALL row's eight lengths are 26 × 28 at 375 (FLOOR).
- The status button drops its chevron, then half its padding, after the last built fit step; only then is the scale's name cut. The root is always whole.
- The rails' lane numbers aren't drawn (they stand behind the % button; Fourfold shows a speck of them at its corner).

**The pop-ups** (RANKS, ORDER, VOICES, SPREAD) stand exactly on the lane's body; the RIFF tab's CLEAR is centred on the box; the STEPS picker fills the body.

**The app itself, on both simulators** (`Fourfold/MiniUITests/FourfoldMiniUITests.swift`, `Scripts/fourfold-harness/mini-tests.sh`): the box's two states, tab memory and that none of it touches the document or undo (test 8, but for pages opening and closing, step 6) · taps, a drag and the PLAY buttons on all four strips, in GRIDS and with a lane open, never open a lane (§5.7) · OUT and the POOL tab write one field, one undo step each (test 10) · no label of anything left out is on the page in any state of the box (test 3) · the ribbons and a STACK cell hold what they should in the engine and let go when the page goes away under a finger; the four % sliders lie on their rows and columns and write one undo step a drag · the tempo drag and the masters · the stack budget (271 KB of the 600 allowed, Debug).

## The pages (step 6)
HARMONY, settings and LOAD fill the page below the header: 390 × 666 in the app at 402 × 874, 363 × 552 at SHORT's minimum on a 375 phone. One at a time. The header stays in use: its own button closes a page, another page's button opens that one instead, undo and the masters work. The lanes and the box are hidden from VoiceOver under a page and are as they were when it closes; pages put nothing in the document or in undo (`testThePages`).

**HARMONY** in one column needs 1,130 pt, so it is in three parts under a segmented control: KEY (name, roots, scales, PICK, MIDI IN) · CHORDS 1 · CHORDS 2. It opens on the part last open. No scrolling. Every frame, inside the page's 6 pt padding (x, y · width × height):

| | app at 402 × 874 | 375 wide, SHORT's minimum |
|---|---|---|
| segmented control · close target | 0, 0 · 330 × 40 · · 334, −2 · 44 × 44 | 0, 0 · 303 × 40 · · 307, −2 · 44 × 44 |
| KEY: name | 0, 48 · 378 × 36 | 0, 48 · 351 × 36 |
| roots, two rows of six | y 96 and 152 · 378 × 52 | y 96 and 152 · 351 × 52 |
| scales, three rows of five | y 208, 241, 274 · 378 × 30 | y 208, 241, 274 · 351 × 30 |
| PICK's editor (when open) | 0, 496 · 378 × 72 | 0, 382 · 351 × 72 |
| PICK · MIDI IN | y 574 · y 618 · 378 × 36 each | y 460 · y 504 · 351 × 36 each |
| CHORDS 1, 2: heading | 0, 48 · 378 × 24 | 0, 48 · 351 × 24 |
| the grid's column | 0, 80 · 378 × 574 | 0, 80 · 351 × 460 |
| its cells | from y 50 of the column, 524 tall | from y 50 of the column, 410 tall |
| timing popover | 0, 112 · 378 × 114 | 0, 112 · 351 × 114 |

| Against Fourfold's | Fourfold, 1190 × 726 | 375 | 390 | 402 |
|---|---|---|---|---|
| Root key | 57.8 × 52 | **55.2** × 52 | **57.7** × 52 | 59.7 × 52 |
| Scale chip | 54 × 30 | 67.8 × 30 | 70.8 × 30 | 73.2 × 30 |
| Chord cell at 8 steps | 38 × 20.8 | **36.8** × 31 to 40.5 | 38.6 × 33.8 to 40.5 | 40.1 × 33.8 to 40.5 |
| Chord cell at 16 steps | 17.5 × 20.8 | **16.9** × 31 to 40.5 | 17.8 × 33.8 to 40.5 | 18.6 × 33.8 to 40.5 |
| Popover: rate chip · lane square | 25 · 18 | **22.8** · **15.3** (RESTART 14) | 25 · 18 | 25 · 18 |
| PICK key | 18 × 52 | **17.2** × 52 | 18.4 × 52 | 19.4 × 52 |

Bold = narrower than in Fourfold (FLOOR). Changed on the phone alone: the grid's number isn't drawn before its lane squares (the control above says CHORDS 1) and "16 STEPS" has the 2 pt it lacks; HONOUR's words are ALL RESETS, a label, not "step on ALL resets".

**Settings:** its three tabs and rows as built, each block at the page's width, without the descriptions ("labels and values only"). MIDI IN and PORTS are whole everywhere; CLOCK scrolls in a debug build, and in the plug-in in SHORT (WHEN THE HOST STOPS makes it about 472 of 416). LISTEN ON's sixteen channel buttons are 31 × 32 at 375 (Fourfold 42 × 32, FLOOR). Three rows of test builds aren't shown (RANDOM, COMPACT, FX COUNTS): the Mini has nothing they act on.

**LOAD:** as built at the page's width, the explanations gone (prompt NAME, empty list NONE). It is mounted outside the page, by the reader that still sees the keyboard (PAGE HEIGHT §2.3), and ends 6 above it; the name field, SAVE and the page behind stand still. The page's ground stands behind it down to the bottom of the screen. A DRUM preset is greyed with DRUM after its name, a tap on it does nothing, and it can still be deleted. The user's own presets come after the 50 factory ones, as in Fourfold. Rows are 31 tall and SAVE 29, Fourfold's sizes.

**Seen in Fourfold on the way, not changed:** opening HARMONY leaves settings open under it, and a grid of 10 to 16 steps reads "16 STE…" (42 pt for 42.6).

## On the new main (26594df6, after step 6)
The FOURFOLD CONTROLLER landed on main while step 6 was made, so the branch was moved onto it and every check below was made there. What it changed for the Mini:
- `FourfoldMiniAU` compiles `Fourfold/Controller` as well: one principal class makes both plug-ins (`Fourfold/AU/FourfoldViewController.swift`). The Mini's `Info.plist` lists one (§1.5), so no host can ask it for the other.
- `FourfoldProduct.hasController` is true in Fourfold alone. A Mini's instances join no list of instances (`au.joinsInstances`), so a Controller next to them never shows a Mini, and settings' debug block CONTROLLER isn't in the Mini.
- The plug-in icon probe counts Fourfold's components without the Mini's, so that it can't take a Mini for a stale Fourfold.
- Test 2's "before" pictures were taken again, from 26594df6 untouched, with four to seven more states at each size (HARMONY's timing and PICK, LOAD with presets of one's own, settings' other tabs).
- **The final code against 26594df6: 0 of 121 pictures differ.** Six runs of untouched main left three pictures open (one VELOCITY tile, 4 pixels at the end of TILT's centre line, 2 on the RIFF tab). Those three were taken 8 times more with untouched main: every pixel of mine is one that main draws too. The process number in settings' CLOCK (debug builds) is left out.
- **The sound, on the final code:** `golden.txt` line for line (139) and all 132 event files, through Fourfold's build and through the Mini's; 41 documents play and save alike in both (`run.sh --mini`).
- Test 1's record is the same file on both (main's `golden.txt` didn't change).

## VoiceOver, light mode, touch marks (step 7)
**The order VoiceOver reads in** is written by the app itself in debug builds (`FourfoldUndoProbeHost.writeReadingOrder`: a UI test's own list of elements isn't in that order and holds hidden ones). `testVoiceOver` reads it in GRIDS, with a lane open and under each page, on both phones:
- transport row → header → the group "Lanes" (for each strip: the edit button, PLAY RIFF, the steps, the count, PLAY STACK) → the box, a group called "Grids" or "Lane 2", its tab bar first.
- Two faults it found, put right: the lanes and the box were read before the header, and the header before the transport row.
- Under a page the lanes and the box aren't read. The page's group follows the header: "Harmony", "Settings" or "Presets".
- "Edit lane 2" is selected while its lane is open; the count says "7 of 16 hits"; an edit button also says "Lane 2" or "Grids" as it changes the box.
- Labels and values only, spoken as well: the NO INPUT flag says "No input", and the lit direction button on the RIFF tab says "Forward", without the sentence that Fourfold adds; a lane's tabs say their names alone (the built strip's words are about all four lanes: "Stack, all off"); LOAD's name field is "Preset name". The hints are Fourfold's (VoiceOver has a switch for them).
- The tab rows are tab bars from iOS 17; before that, groups of buttons that can be selected.

**Light mode** is in debug builds only (release is dark only, Paul 2026-12-16). Every state below was looked at in light on both phones. Three things put right on the phone alone: LOAD's text was white on a themed ground, so nearly invisible (Fourfold's list still has it, in light) · settings threw a shadow over the page's edge · RIFF's source picker showed a sliver of the walk at its corner. HARMONY's lit chord cells turn navy, by the rule that mirrors every colour without a role; the same in Fourfold.

**Touch marks** work over the Mini as built (picture 74). There is no diagnostics bundle in the code, so nothing says which product wrote it (difference 5 above).

## The extension in a host (`Scripts/fourfold-harness/mini-host.sh`)
A small host on an iPhone simulator, which knows nothing of Fourfold's code, finds the Mini in the system's list and loads it out of process as AUM does. On both phones:
- It lists one plug-in: `aumi`, `Frfm`, "Paul Barrett: Fourfold Mini Melodic Sequencer" (§1.5), with Fourfold's five outputs, its 72 host parameters and the 50 melodic factory presets under Fourfold's numbers.
- It asks for a window of 402 × 712, and the host hears it.
- Its page at the sizes a host may give (the script's pictures, looked at): 710 tall TALL · 620 SHORT · 480 scaled to fit · 844 × 320 scaled, whole and small · 700 × 720 TALL, 440 wide, centred.
- Played, it sends as many notes on All as on A to D together, and leaves none sounding when the host stops. With its window closed it plays on.
- **A fault it found, put right:** in a window opened while nothing plays, a lane strip could stay as it was first drawn, at the size the page has before the host gives it its own, or with the ranks of the last time (5 openings of 8; a strip that plays is drawn again at once). The Mini's page is now drawn again 0.25, 1 and 2 seconds after it appears (`FourfoldRootView.drawAgainSoon`): 0 of 24. The script opens it four times, stopped, and compares each with a forced redraw. Fourfold's own window had the same fault (6 of 8 under the same host on an iPad simulator; in build 18 the sizes are right and only the ranks can be old). Since 2026-12-26 it has the same fix, and both read the song's position as the window opens: the log of that day.
- A session saved with a factory preset on opens in a second instance with the same document (read a moment later: both products take a session in on their main thread, so a host that asks in the same instant still gets the new instance's own). A DRUM session gives the alert and a new session in its place, and the host gets the DRUM session's own bytes back when it saves.

## The picture sweep (test 12)
`mini-tests.sh pictures <folder> dark|light`: 68 pictures in each of four sets (402 × 874 TALL, 375 × 667 SHORT, dark, light). Every one was looked at.

| States | Pictures | What there is to say |
|---|---|---|
| GRIDS stopped: RIFF, STACK, VEL/GATE, OUT | 01 to 04, 19 | whole in both |
| GRIDS playing, first session and a fuller one | 05, 40 | whole; lights follow the notes |
| the % editor on RIFF (all, a rank, a position) and STACK (all, a rank, a lane) | 20, 21 | whole; the sliders lie on their rows and columns |
| a ribbon, the rails and a STACK cell held; solo held on a lane and on a master | 70 to 73 | whole |
| the nine lane tabs, each lane's colour | 10 to 18 | whole; POOL's discs 27 at 375 (FLOOR) |
| a lane open while playing | 25, 41 | whole |
| RESETS off, one part, both, a value strip open | 22 to 24, 60, 61 | whole; the ALL row leaves when there is no room; its lengths 26 × 28 (FLOOR) |
| STEPS, RIFF's source, a lane with no input | 30, 31, 62 | whole; NO INPUT lies over the pool row, as on Fourfold's card |
| RANKS, ORDER, VOICES, SPREAD, CLEAR | 32 to 36 | whole; CLEAR dims the page but not the app's transport row, as in Fourfold |
| HARMONY: KEY, PICK open, CHORDS 1 and 2, COLOUR, the timing pop-up, 16 steps, playing | 50 to 53 | whole; keys, cells and chips under Fourfold's width are in the table above (FLOOR) |
| settings: MIDI IN, PORTS, CLOCK | 54 | CLOCK scrolls (debug rows) |
| LOAD: the list, typing, a DRUM preset greyed | 55 to 57 | the name and SAVE stay in sight over the keyboard |
| a long key name | 63 | whole at 402 (G♯ CHROMATIC); cut at 375 |
| the alerts for a DRUM session and a DRUM preset | 64, 65 | whole |
| touch marks | 74 | as built |

## More phones, and older iOS (after it landed)
The sweep above is two phones on iOS 26.5. The same 13 UI tests and 68 pictures were run on five more simulators, every picture looked at:

| Phone | Screen | iOS | Strips | Tests |
|---|---|---|---|---|
| iPhone 15 | 393 × 852 | 17.5 | TALL, 1 pt to spare | 13 pass |
| iPhone 14 | 390 × 844 | 18.6 | TALL, 5 to spare | 13 pass |
| iPhone 17 Pro Max | 440 × 956 | 26.5 | TALL | 13 pass |
| iPhone 13 mini | 375 × 812 | 26.5 | SHORT × 1 | 13 pass (at first 12: the other found the second fault below) |
| iPhone 15 Plus | 430 × 932 | 18.6 | TALL | 13 pass |

- Whole on all of them. On the two largest the box has 70 to 80 pt more than it needs: the grids grow with it, EUCLID's and RIFF's tiles too, and POOL, STACK, FILL and ALT end above its foot, as Fourfold's cards do in a taller view.
- **A fault they showed, put right:** while a name was typed in LOAD, a line of the page showed between the list and the keyboard (the tops of the box's tabs at 393), and the grid through the keyboard's glass on iOS 26. LOAD now brings the page's ground with it (`FourfoldRootView.phonePresets`). `testLoad` looks at that line of the screen: colours 242 levels apart before, one plain colour now.
- **A second fault, put right:** the alert for a DRUM session came back once after OK. SwiftUI can update the view that raises it again before the notice has been cleared (a change of the window's appearance does it), and each update sent the notice on. Rare: once, on a phone that had just started, and in none of 40 more openings. It is Fourfold's own presenter, unchanged since 2026-12-13: the Mini now shows a notice once, and since 2026-12-26 Fourfold does too. `notice-test.sh` makes it happen: one notice sent twice made two alerts, and makes one now.
- Tests 1 and 2 were run again on the code with both fixes: 139 lines and 132 event files identical through both products, 121 pictures of Fourfold, none differs.
- iOS 15 and 16 can't be run here: 17.5 is the oldest simulator on this Mac. The build is for iOS 15.0, and the compiler checks every call against that.
