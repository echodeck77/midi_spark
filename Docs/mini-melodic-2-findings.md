# MINI MELODIC 2 — findings before anything is built (2026-12-29)

Branch `feature/mini-melodic-2`, cut from `daf03714`. Ferry: `Docs/ferry-mini-melodic-2.md` (word for word). Nothing in the code is changed yet.
"Page" is `Fourfold/UI/EuclideousPage.swift`, "D" `Fourfold/Engine/Derivations.swift`, "AU" `Fourfold/Engine/FourfoldAudioUnit.swift`, "PL" `Fourfold/Engine/PhoneLayout.swift`; files without a folder are in `Fourfold/Engine/`. Lines are `daf03714`'s. "Read" means read in the code, not run.

## (a) The commit, and what Paul changed since the Minis ferry
- The Minis on Paul's iPhone are Debug builds of `daf03714` (installed 2026-12-28). That commit is `feature/minis`, and `main`, and `origin/main`.
- Paul's own answers of 2026-12-28, all in that commit (`Docs/pending-tasks.md`, FOURFOLD MINIS):
  - The header: settings stands first, over the edit buttons, wherever the strips are SHORT (`euclideousPhoneSettingsLeads`, PL:110). This ferry's 2.5 makes that the one arrangement.
  - The key button shows the key and the playing chord at every width, on one line or the key small over the chord (`euclideousPhoneKeyFit`, PL:221–235; "The playing chord is essential").
  - No Bluetooth button in the transport row (PL:199).
  - LOAD lists only the Mini's own mode; ten more presets left out (`EuclideousPresets.notInAMini`, `EuclideousPresetsExtended.swift`:26).
- Nothing of his in the key panel, CHORDS or EUCLID since the Minis ferry: they are as that ferry built them.

## (b) The page, its readers, the product
- One function: `euclideousPhoneLayout(_:)` (PL:113), with `euclideousPhoneShape` (PL:68), `euclideousPhoneStripParts` (PL:176), `euclideousPhoneTabs` (PL:248), `euclideousPhoneChords` (PL:358), `euclideousPhoneKeyLayout` (PL:387), `euclideousPhoneLoad` (PL:469). Chosen by `fourfoldPageSizing(product:)` (`Fourfold/UI/FourfoldPageSizing.swift`:41).
- Readers of its frames: `EuclideousPage.phoneBody` and the functions under it (Page:15174–15421: header, key button, lanes panel, strip, box, grid view, lane body, tabs, pop-up areas, settings' area); the app's transport row (`Fourfold/App/FourfoldAppView.swift`:159, :173); LOAD (`Fourfold/Shared/FourfoldRootView.swift`:909–911); the key panel and CHORDS (`Fourfold/UI/HarmonyPage.swift`:456–585); settings (Page:2275–2291). `PhoneLayoutTests` sweeps them.
- The box's state: `EuclideousPhoneBox` (PL:318): a lane or a grid, and the key panel over either. The grid in view follows the panel's own tab (`phoneGrid`, Page:15333).
- The product is read in `FourfoldProduct.swift` alone (`FourfoldProduct.current`, :44); everything hidden asks `FourfoldFeatures` (:21). The page asks `onPhone` (Page:1198) for the Minis' page. A test holds the engine to never reading it.

## (c) EUCLID as the Mini draws it
One body, `euclidTabV2Body` (Page:4442), from one layout, `euclideousEuclidTabLayout(W:H:)` (D:5404).
| Control | View | Writes | Undo |
|---|---|---|---|
| HITS | `euclidV2Hits` (Page:4510), `EuclideousHitsStepper` | `euclideousSliderCommit(.hits)` (D:2782) through `edit(root)` | one step a gesture |
| STEPS | `euclidV2Steps` (Page:4531), picker from its value box | `editStep(root)`, `.steps` | one step |
| OFFSET | `euclidV2Offset` (Page:4546), `EuclideousSlider` | `.offset`: `rotate`, `offsetRequested`, `offsetFraction` | one step a drag |
| TILT | `euclidV2Tilt` (Page:4596) | `.tilt`: `tilt` and `tiltFine` | one step a drag |
| FROM | `euclidV2FromRow` (Page:4465) | `euclidFrom`, `euclidFromOffset` | one step |
| rates, feels | `euclidV2RowBTile` (Page:4625) | `rate` | one step |
| directions | `euclidV2DirTile` (Page:4659) | `chooseDirection` | one step |
| FLIP HITS | `euclidV2FlipTile` (Page:4673) → `flipHits` (Page:4067) | see (d) | one step |
| LET RING | `euclidV2RingTile` (Page:4685) | `notesRing` | one step |
- While a lane follows another, HITS and STEPS write the lane it follows, and OFFSET becomes the relative offset (Page:4513, :4535, :4549).
- **Where the extra height goes:** row A is `H − 84` (D:5406), rows B and C stay 36. So all of it goes to HITS, STEPS, OFFSET and TILT, and a rate key is `(W − 34) ÷ 9` wide: 34.7 × 36 at 346, as the screenshots show.

## (d) One lane's pattern
- **The order the engine builds it in is not the ferry's.** `euclideousHitPatternInto` (D:3880), the one builder behind the engine (`Router.swift`:4287), the page and the strip:
  1. hand edits if the lane has any (`customHits`, `Models.swift`:579), **otherwise** the Euclid hits and then TILT;
  2. OFFSET (`rotate`) turns the result;
  3. FLIP (`patternMiss`, `Models.swift`:344) toggles every step.
  So TILT does nothing on a hand-edited lane, and **OFFSET turns hand edits**: they are stored before OFFSET.
- **FROM** (`euclideousEffectiveEuclid`, D:2110; `Router.swift`:7633–7640): the follower takes STEPS, HITS, OFFSET, its fraction and the hand edits of the lane at the end of its chain, with every relative offset on the way added. TILT, FLIP, direction and rate stay its own.
- **The finished hits can be read** from `euclideousHitPatternInto` given those inputs; `euclideousBuildHitPatternInto` (D:3897) is the same for a lane that follows nothing.
- **A tap on the strip** (`euclideousToggleStepHit`, D:2859) stores the finished pattern turned back through FLIP and OFFSET, and sets `pulses` and `hitsRequested` to its count.
- **Requested values exist:** `hitsRequested`, `offsetRequested` (`Models.swift`:711–712). OFFSET is stored mirrored: shown offset = `(STEPS − rotate) mod STEPS`.
- **FLIP HITS is not a switch on an ordinary lane.** Since 2026-11-20 the button bakes the flipped pattern into hand edits and clears `patternMiss` (Page:4067–4085). `patternMiss` stays set only on a lane that follows another, in documents from before that date, and in two factory presets.
- **TILT set by the slider plays between the steps.** The slider writes `tiltFine` as well as `tilt` (D:2835), and a lane with `tiltFine` plays each tilted hit at its unrounded place inside a step (`euclidTiltPatternFine`, D:3842). Hand edits hold whole steps only. **So such a lane cannot be given "the hits it plays" exactly** (9.2). See "Where the text and the code disagree", 1.
- An OFFSET between steps (`offsetFraction`) delays every hit by the same part of a step. With FROM it is the followed lane's. It is part of OFFSET, which stays on screen.

## (e) LET RING
`notesRing` (`Models.swift`:675). The stack's notes last until the first hit of the riff's next walk cycle (`Router.swift`:5409); it overrides the stack's gate and ties entirely. The riff is untouched. On GATE the stack's column is dimmed and still works, its meter is full and its value reads "RING" (`gateRings`, Page:7611, :7606, :7619, :7889, :7919).

## (f) How a document reaches the Mini
Every road ends in `fourfoldTakeIn` (`FourfoldProduct.swift`:89), after the load normalisers:
- a new instance and NEW (AU:1298, :1490 through `fourfoldFitNewSession`);
- a factory preset (AU:1491);
- LOAD of a user preset or a file (AU:1594);
- the host's session or stored preset (AU:1821). There the host is given the session as it came until the user changes something (AU:1826).
The fold belongs in `fourfoldTakeIn`.

## (g) The output and octave rows — nothing else is in them
- RIFF: `riffOutputOctaveRow` (Page:6771), mounted at Page:7426. A to D on the left 55 %, OCT on the right. 38 tall, 6 above it (`euclideousRiffTabLayout`, D:8107: `outputRowHeight`).
- STACK: `emitOctRow` (Page:8986), mounted at Page:8507. A to D, a spacer, OCT.
- Both write through `euclideousPartOutToggle` and `euclideousPartOctWrite`.

## (h) The token and the OCT view
- The emitter token draws at three set sizes: 22, 28 and 36 (`EuclideousEmitterTokenSize`, `EmitterToken.swift`:15). **So 7.7's 31 becomes 28**, as the ferry allows.
- `EuclideousOctaveBoxes` (`Fourfold/UI/MixPanelV2Views.swift`:908) takes any size: five equal boxes across it, its touch area never under 44 tall.

## (i) Factory presets
- Mini Melodic lists 29 (`EuclideousPresets.listed`, `EuclideousPresetsExtended.swift`:19).
- Of Fourfold's 50 MELODIC ones, these use one of the four:
  | Preset | Uses | In the Mini's list now |
  |---|---|---|
  | TILT PHRASE | TILT −1 (rounded) | yes |
  | EARLY BLOOM | TILT −1 (rounded) | yes |
  | GAPPED GROOVE | FLIP HITS (stored) | yes |
  | EUCLID INTERLOCK | FROM and FLIP HITS | yes |
  | EUCLID FOLLOW | FROM | no (left out for FROM) |
  | EUCLID RATES | LET RING | yes |
  | FILL CLIMB | LET RING | yes |
  | STACK STRUM | LET RING | no (left out for its chords) |
- None uses a TILT that plays between steps. 9.7 would bring EUCLID FOLLOW back if it sounds the same; the harness decides in step (3).

## (j) Host parameters
None of the four is one. A lane's parameters are Play, Hits, Offset, Steps, Rate, and each part's Play, Gate, Octave and Velocity (`FourfoldParam.swift`:76–91).

## (k) info.json
There is none: no diagnostics bundle was built (the Minis ferry's 11.5 was reported so). The only measured size is the ferry's own, 370 × 689 with 18 at the bottom.

## Where the text and the code disagree
1. **9.2, TILT.** A TILT set by the slider plays hits between steps, which hand edits can't hold. What I'll build: such a lane keeps its TILT, hidden, and sounds exactly as saved; FROM and FLIP HITS are still folded on it. Every other TILT (rounded, at either end, or on a hand-edited lane) is folded as 9.2 says. DECISION for Paul: keep it so, or move those hits onto the steps, which changes how the lane sounds.
2. **(d), the order.** See above: hand edits or (Euclid, then TILT); then OFFSET; then FLIP.
3. **9.1, FLIP HITS.** It is a stored switch only on followers, old documents and two presets; the fold handles those.
4. **2.4, "the smallest UPRIGHT page is 343 wide".** That leaves a lane tab 319 wide. RIFF's STRIDE box needs 348 (the Minis findings, (j)): at 346, in AUM on Paul's phone, it is 54 wide against a floor of 56, and at 319 it would be 27. Looked at in step (4), with pictures.
5. **7.7.** The token is 28, not 31 (h).
6. **6.9.** The key's name ("C# MINOR", `euclideousKeyLabel`) is Fourfold's text too, so the sharp is changed in the Mini's header alone.
7. **4.1.** The long press on RIFF that opens the riff's menu (copy, paste, clear) is on the built tab row (Page:15398). I'll keep it on the RIFF button of the grid bar: it leads to nothing hidden.
