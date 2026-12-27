# FOURFOLD MINIS — findings before anything is built (2026-12-27)

Branch `feature/minis`, cut from `origin/main` aca63cc3, the newest commit that has both the Mini and OUT GRID. Ferry: `Docs/ferry-minis.md` (word for word). Nothing in the code is changed yet.
"Page" is `Fourfold/UI/EuclideousPage.swift`, "D" `Fourfold/Engine/Derivations.swift`, "AU" `Fourfold/Engine/FourfoldAudioUnit.swift`; files without a folder are in `Fourfold/Engine/`. Lines are aca63cc3's.
The first Mini's findings (`Docs/mini-melodic-findings.md`) still hold where this file points to them; their line numbers are older. "Read" means read in the code, not run.

## The ferries it leans on
| Ferry | State |
|---|---|
| OUT GRID · VELOCITY TAB V2 · GATE TAB (NEEDED) | on main |
| LANE STRIP TIDY · PAGE HEIGHT · DRUM RATCH LANES · GATE ABS/REL | on main |
| KIT ORDER BARS | never received |
| LIVE DISPLAY FIXES | not in the repo under that name (OUT's own lights were reworked with Paul on 2026-12-24) |
| CONTROLLER STEP 1 · REEL PAGE · SEQ MODE · FILL TWO AMENDMENT 1 | on main |
| SCENES PUNCH | text, plan and reply are in Docs; how much was built is not checked |
| LOADED LANES | `fix/load-silent-lane`, not merged |
| CC PARTS · DRUM TEMPLATES V2 AMENDMENT 1 | no trace (DRUM TEMPLATES V2 itself is in the log) |

## (a), (b) The Mini as built
- Targets `FourfoldMini`, `FourfoldMiniAU` (`project.yml`:56, :240, :278); `com.paulbarrett.FourfoldMini[.AU]`; `aumi` / `Frfm` / `PBrt`; "Paul Barrett: Fourfold Mini Melodic Sequencer"; home screen "Fourfold Mini"; iPhone only, portrait; 1.0.0 (1).
- Product switch: `FourfoldProduct` and `FourfoldFeatures` (`FourfoldProduct.swift`). The flag is read there alone and a test holds it to that. Features: drumMode, mix, ratch, cc, scenes, reel. ALT, HARMONY, HOLD, LATCH, sources and the lamp have no feature yet.
- Paul's own choices in it (2026-12-25): the slim transport row, no random or lock, no HOLD or LATCH, DRUM documents greyed in LOAD and an alert for host sessions.
- It is on Paul's iPad, not on the iPhone.
- The largest differences from this ferry: it has POOL, ALT and HARMONY, three chord sources, one shape in two heights, two rows of lane tabs, the edit button above PLAY, and Bluetooth in the transport row.

## (c) The layout function
`euclideousPhoneLayout`, `euclideousPhoneFit`, `euclideousPhoneStripParts`, `euclideousPhoneTransport` (`PhoneLayout.swift`), chosen by `fourfoldPageSizing(product:)`. `EuclideousPage.phoneBody` draws from it, and so do LOAD (`euclideousPhoneLoad`) and `FourfoldAppView.phoneTransportBar`. `PhoneLayoutTests` sweeps it.

## (d) What only MELODIC's POOL tab has (page:10161)
Rows: POOL (eight rank chips and TEST), SOURCES, MIDI (ADD, REPLACE, ROOT), RIFF outputs and OCT, STACK outputs and OCT.
- The outputs and OCT are on the RIFF and STACK tabs and write through the same functions; OUT has the outputs too.
- The rank chips are a display, not a control. The STACK grid's cells name the same notes.
- So no control besides the sources, the MIDI mode and TEST is lost. The MIDI mode means nothing without MIDI.
- HARMONY has nothing of DRUM's any more (`HarmonyPage.swift`:68, :118): in DRUM mode it is only the key, chords, PICK and MIDI IN page.

## (e) A lane's sources
- `EuclidLine.poolSrcMask` (`Models.swift`:767, :1357): bit 0 MIDI IN, 1 grid 1, 2 PICK, 3 KEY, 4 grid 2. Unset means the first four are on. Grids 1 and 2 exclude each other.
- "Grid 1 alone" is the mask `euclideousPoolSrcChords1` on all four lanes. The page's own switch for CHORDS is already true after `normalizeSourcesAtLoad` (:5363).
- Readers: `SnapshotBuilder.swift`:516, `Router.swift`:3424, :3909, :3945, :4027, :4277, and D:13189–13267, :14427, :14465.
- A new session's grid 1 plays: eight steps, i i VI VI iv iv v v (`Models.swift`:3781). So 8.2 needs no DECISION on that count.
- A lane that leaned on KEY has fewer notes in its pool on grid 1 alone. Its high ranks then fold back into the chord. How that sounds is for test 3 and Paul's ear.

## (f) Chord grid 1
`MachineParams.chordsDegrees` holds 0–6 for the seven chords, 7 REST, 8–11 the four borrowed rows, −1 "carry"; `chordsColours` 0–6; `chordsSteps` 1–16 (`Models.swift`:3735–3800). Grid 1 is entry 0 of `euclideousChordSetsResolved` (:5264), written by `setEuclideousChordSet`. Steps past STEPS are kept (`chordsDegreesResolved16`).
- **"Carry" (−1) has no row either.** 7.6 names borrowed and coloured chords only. I'd show such a column empty, and it plays on as saved.

## (g) Where MIDI arrives
- **Plug-in:** the host's events reach `Kernel.render` as one list (`Kernel.swift`:446) and go to `handleIncoming` (:729). Notes fill the pool; **every controller, pitch bend, pressure and program change is passed on to all four outputs** (:762–790), whatever the lanes' sources are. So 8.3 alone does not close the input, as 8.4 foresees.
- The list also carries parameter events, which the kernel does not use there: the host's parameters come in through the parameter tree (AU:1360).
- **App:** `FourfoldMIDI` opens an input port on every source and the destination "Fourfold Mini In" (`Fourfold/App/FourfoldMIDI.swift`:43–47).
- **HOLD and LATCH** (`Router.swift`:3955–3976) keep only what the pool received. With no input they keep nothing.
- The way to close it that leaves the engine alone: the audio unit hands the kernel no events in a Mini, and the app makes neither the port nor the destination.

## (h) What could undo an edit while it is out of sight
- **LOCK:** a session opens at its locked states (`normalizeLocksAtLoad`, AU:1795) and a lock snaps an edited lane back.
- **REVERT:** `fourfoldSceneRevert` (`FourfoldScenes.swift`:200), run by the scene clock (AU:925).
- **SEQ:** `fourfoldSeqOn`; SEQ is in no build now (`fourfoldSeqEnabled`), so a stored sequence does not run.
- **MIX's solo** stays as saved: the parts it silences are dimmed on OUT, and nothing in a Mini clears it. The same is true of Fourfold's own release builds (Paul, 2026-12-24: "Don't worry about saved solos").
- **The host's parameters** reach mutes and CC as well as the lanes. Not hidden: the host's user set them.

## (i) Factory presets
50 MELODIC, 13 DRUM. Read in the builders (`EuclideousPresets.swift`, `EuclideousPresetsExtended.swift`):
- Using something in 2.4: EUCLID FOLLOW, ALT OCTAVE BARS (ALT), ALT ECHO OUTPUT (ALT and RATCH), RATCH ROLLS, CC RIFF FILTER, CC HIT RAMP, DRUM RATCH HATS.
- Not on grid 1 alone by design: EUCLID OFFSETS and PARALLEL FIFTH (KEY), CHORD 4 AGAINST 3 (grid 2), MIDI SOLO LANE (lane 4 plays only held notes).
- Many of the rest leave KEY on beside the chords, so whether each sounds the same on grid 1 alone can't be read off. The harness decides it in step (4): each preset's output against the same preset on grid 1 alone, no keys held.

## (j), (k) Smallest sizes
As the first Mini's sweep found them (`Docs/mini-melodic-findings.md`, "Each view against its box"): the tallest grid 269 (RIFF), the tallest lane tab without the ALL row 226 (STACK), RESETS 218 at gaps of 4, widest 348 (RIFF). DRUM's own tabs are not measured yet; that comes with the sweep of step (5).
- **3.5's 250 is under both the riff grid's 269 as built and 6.7's own sums at 24 pt rows** (8 × 24 + 7 × 3 + 32 = 245 at best, 254 with 41 of rails). It works only with 6.7's shorter rails.
- LOAD 460 × 520 as built, 363 × 552 in the Mini; settings 448 wide, scrolling.

## (l) Host sizes
`preferredContentSize` is set (`Fourfold/AU/FourfoldViewController.swift`:41); `supportedViewConfigurations` is not implemented anywhere, so 1.5 is new code. AUM's sizes on an iPhone are not known. No diagnostics bundle and no info.json exist.

## (m) Parameters that belong to 2.4
Of the 72: Out a–d CC On, CC High, CC Low (12), and Out a–d Mute (4), which write the painted mutes. The two PLAY masters and the lanes' 48 belong to what the Minis show. Key Root and Key Scale have no control in Mini Drums.

## (n) MIDI names and ids
"Fourfold Mini All", "Fourfold Mini Out_A" …, ids from 0x46524D00; Fourfold's from 0x46524644 (`FourfoldProduct.swift`). Mini Drums needs a range of its own.

## (o) Pictures
LAYOUT AT EVERY SIZE 1's harness does not exist. `Scripts/fourfold-harness/mini-tests.sh pictures` takes the Mini's pictures in the simulator, and `mini-host.sh` those of the plug-in at any window size.

## Where the text and the code disagree
1. Paul has the Mini on the iPad, not on the iPhone (1.2, READ FIRST 2).
2. 11.5: there is no info.json and no diagnostics bundle to add to.
3. 8.3: "the file isn't touched unless the user saves over it" holds for presets. A host saves its session by itself, so **a Fourfold session opened in Mini Melodic and saved by the host is stored with every lane on grid 1**. DECISION.
4. 1.2 and 1.3: Mini Melodic keeps its subtype but its plug-in name changes, from "Fourfold Mini Melodic Sequencer" to "Fourfold Mini Melodic".
5. 2.2: MIXOLYDIAN's built label is "MIXO" (`Models.swift`:4306).
6. 7.6 does not name the "carry" column, see (f).
7. **4.7 asks for a metronome that works "as in Fourfold's app": Fourfold's app has none** (searched in App, Shared, UI and Engine; only a removed swing button used that picture). A new one would need a sound of its own, and "a built-in sound" is out of scope. The built row's Bluetooth button isn't in 4.7. DECISION.
