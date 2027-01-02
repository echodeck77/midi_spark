# Fourfold architecture — one entry per live area

> Moved out of `CLAUDE.md` on 2026-12-14 to keep the brief short. **Read the entry for an area before changing it**, and update the entry
> (a few lines: owning files, the ONE deciding function, the proofs) only when the architecture changes. History goes in
> `Docs/euclideous-status-log.md`, never here.

One entry per live area: where it lives, the ONE function that decides, the proofs to re-run.
Detail and history: the archive and the status log.

- **Pipeline.** The Euclideous row is composed by `FourfoldCompose` (one `.euclid` cell) and runs
  through the ordinary Router/Kernel/SnapshotBox path. `Router.runEuclidLine` is the per-lane engine;
  `Derivations.swift` holds the Foundation-only pure functions both the Router and every display call.
  **The lanes, riff, locks and solo reach the render thread in that cell's chain, not from the document** — so whoever changes the
  document must compose the chain. The page does it in `publish()`; a document that arrives by any other road (a new instance, the host's
  `fullState`, a preset, `resetToFreshInit`, a host parameter write, a scene landing) is composed by the audio unit in
  `FourfoldAudioUnit.composeOffPage` / `composeOwnChain` (SOUND FOLLOWS THE DOCUMENT, 2026-12-19). **A new road that writes the document
  without the page must end in `composeOffPage`,** or the old chain (or none) sounds until the window opens. A road that changes a LOCKED lane's
  line must also move that lane's lock revision, as `applyParamValue` does (a landed snap is released only by a revision that differs); the page
  takes the audio unit's revisions up through `takeOffPageLockRevs` before its own resync bumps. **Still the page's alone (not carried by
  `composeOffPage`): free-run (WHEN THE HOST STOPS) and its halt at a host stop** — `Docs/pending-tasks.md`. Proof:
  `sh Scripts/fourfold-harness/run.sh --restore` (26 checks: a new instance, `fullState`, factory and user presets, a reset, host parameters,
  both solo words, a locked lane; writes from a background thread; a session saved while its sequence ran). It is run by hand, has no page and counts note-ons per output.
- **What a load leaves behind: nothing (LOADED LANES PLAY, 2026-12-24;** ferry `Docs/ferry-loaded-lanes.md`, findings with the full table of state `Docs/loaded-lanes-findings.md`). `Router.forgetRun` is THE reset, for a host start or stop and for a session or
  preset load. **New per-run state in the Router is reset there.** A load is met in the first window that reads the new document's snapshot: `SnapshotBox.documentLoad` is the audio unit's `documentsReplaced`. In a running host each lane joins on its next hit; a hit already past
  isn't struck late (`loadJoinBeat`), and the number of the last one is worked out from the position (`euclideousLastHitOrd`). The keys, and the chord HOLD or LATCH keeps, are the player's: a load doesn't touch them. `composeOffPage(replaced:)` also lets go of what a finger held.
  The page writes nothing of its own accord from copies older than the document: `FourfoldModel.documentSeen`, set BEFORE the page reads, and `holdsTheDocument()`.
  Each load and each host start logs one line (`FourfoldLaneLog`: subsystem com.paulbarrett.Fourfold, category lanes): every PLAY button in the document and in the engine, the mismatches, and a part that was on through the run before and never heard. Written by the 2 Hz timer; the render thread only copies words.
  Proofs: the unit suite compiles the REAL audio unit (`AudioUnitTestShim`, `SessionHost`): `SessionLoadTests`, `SessionLoadStateTests` (`testALoadLeavesNothingOfTheOldRunInTheEngine` reads the engine's memory and names whatever `forgetRun` misses), `SessionLoadPairTests` (random pairs; its
  header says how to run thousands, or one seed), `SessionNeighbourTests`, `SessionLongPlayTests`, `SessionLogTests`. With the real page: `sh Scripts/fourfold-harness/run.sh --pagechecks`.
- **Session mode (DRUM | MELODIC, branch `feature/drum-header-mode`).** One header switch writes every lane
  (`euclideousSetSessionMode`); `euclideousSessionIsDrum` (lane 1) decides the VELOCITY/KIT names and the masters. The
  engine still reads each lane's `laneMode`. Proof: `DrumKitTests.testSessionModeSwitch`.
- **ONE per-tick core.** `euclideousLaneChainTick`/`euclideousLaneChainPhase` decide pattern phase and
  riff ordinal (`advOrd`) from the restart chains' origins. The Router, TIE lookahead, next-hit gap,
  walk mirror (`euclideousWalkTick`), lane strip and rolls all call it — change walk arithmetic THERE.
  `RouterTests.testWalkTag*` and `LaneStripFuzzTests` compare the mirror to the real router.
- **Restarts (RESTART UNITS).** Two chains per lane (`restartRhythmBars`/`restartMelodyPasses`, ≤ 4
  links) with units RHYTHM BAR·PASS·RIFF, MELODY PASS·BAR·HIT, a FREE switch and WITH RHYTHM.
  Resolved only by `euclideousRestartSettings`; non-closed-form lanes read a main-thread-built
  schedule (`RestartSchedule.swift`) through the reader layer `extension EuclideousLaneRestartChains`
  in Derivations — change restart arithmetic there or in the schedule only. Editor
  `UI/RestartEditorViews.swift`. Proofs: `RestartUnitsGoldenTests`, `RestartScheduleTests`,
  `RestartEditorUITests`.
- **Hit timing.** OFFSET/TILT are continuous (`offsetFraction`, `tiltFine`); `euclideousHitLayoutInto`
  is the one buffer→tick mapping; readers of a hit's TIME use `EuclideousHitTiming`. A lane with neither
  never reaches it (byte-identical).
- **Riff.** Walk FWD/REV/PING-PONG (PENDULUM, DRUNK, RANDOM coerce — `euclideousRiffDirResolved`),
  ADVANCE EVERY via `euclideousRiffWalkStep`/`Column` (the one ordinal→column pair), ON REST
  SKIP/TIE/REPEAT. **POLY** (`PluginState.riffPoly`/`polyRiff`, `PolyRiff.swift`, `PolyRiffEdit.swift`,
  `PolyRiffSnap`): note length in riff steps (`euclideousPolyRingBeats`); which end a walk meets is
  `euclideousPolyTrigger` (one function for engine and every picture); per-key refcount keeps a pitch on
  until its last holder ends. Proofs: `PolyRiffTests`, `PolyRiffRouterTests`, golden POLY group.
  Grid colours: `riffMapColour` (RIFF MAP, `RiffMapTuning`).
- **NOTES layer.** One stored lit order (`notesLitOrder`), WHEN (NOTE · REST · GAP) and FIRST, RECEIVED (CHANCE is retired: stored, never read).
  Played through PLAY AS ROWS — ORDER · VOICES · SPREAD chains — `euclideousRowsResolve`
  (`PlayAsRows.swift`); tab `PlayAsRowsUI.swift`. `notesPlayAs` is decode-only.
  **Its place in the sequence (2026-12-23) is ONE count, `euclideousNotesKeptOrdinal`:** the steps the stack has KEPT since the melody
  origin, whatever WHEN, GAP and FIRST left out (`EuclideousNotesRule`; FIRST is `euclideousNotesPassIsUsed`; whose riff a hit reads is
  `EuclideousNotesColumns`). The hit, the GAP step, the look-aheads, TUTTI, the strip, the MUTE roll and the chip highlight all ask it: never hand
  `euclideousRowsResolve` a hit's own number, or two lit cells can fall in step with the pattern and one never sounds. A lane that plays
  every hit gets the hit's number back unchanged. Silences decided later (OFF, GRID CHANCE, mutes, ANSWER) do take a turn. A pass of the pattern is named by the RESET it counts from AND its first step (`EuclideousPassStart`): a RESET that
  falls between two steps can begin a pass on the very step the old one ended on. Where the count is walked it keeps 32 marks a block (`EuclideousKeptMemo`), good for its own inputs and nothing else, so an edit elsewhere or a host loop walks
  nothing again: a new input of the count goes into the memo's key, or into `EuclideousNotesColumns.key` when it is a lending lane's. Proof: `StackCountTests` (each input changed alone).
- **STACK and KIT grid cells.** What lights one is `euclideousStackSounding` / `euclideousKitRankSounding` (`StackGrid.swift`), read from the roll's records. A STACK cell lights for what the STACK struck and nothing else (Paul 2027-01-01): a riff note lights one only where it is the stack's too, and then the cell in `stackRank`, which `Router.addPitch` packs over the pool rank where it merges the two (`hitPitchRank`, high four bits; mask it to read the pool rank). Proof: `StackCountTests.testACellLightsForWhatTheStackStrikesAndNothingElse`. A KIT note the lane's own drum
  plays too, on the same output, is ONE note in the DRUM part's record (it still names its kit rank), so the KIT reads both parts. Proof: `KitGridPlayTests`.
- **On a view that has a drag and a tap, the drag is attached FIRST, and the tap gets no priority over it** (2026-12-26 and 27). A tap attached before the drag (`.onTapGesture`, or a `TapGesture` as `simultaneousGesture`), or after it as a `highPriorityGesture`, holds the drag back on iPadOS 17.5 until the touch can no longer be a
  tap, and the gesture system before iPadOS 18 decides that only at about 45 pt of travel: a shorter drag gets `onEnded` and never `onChanged`, a longer one begins with a jump. iPadOS 18.6 and 26.5 take any of these, so only a 17.5 simulator shows it (no iPad here is that old). The six value cells of a ratchet had it
  (`EmitterRatchetCell`), and ALT's sliders once they were on (`EuclideousAltSliderTile`: a tap that is there only in one state of the control hides from a test of a new session); the stepper of the hidden SEQ tab still has (`FXPanelPainter.swift`).
  Proofs: `EmitterRatchetTests.testTheValueCellsDragIsAttachedBeforeItsDoubleTap`, `HeldDragTests.testNoTapStandsBeforeADragOnTheSameView` and `…testNoTapIsGivenPriorityOverAViewsOtherGestures` (they read the sources, for every drag of the page). What a finger says: `FourfoldShortDragUITests` on the 17.5 simulator, a drag of
  26 points on every value of the page that is dragged, one control to a test. Run it there after any change to a gesture of the page, and give a new dragged control a test in it.
- **A drag writes its own value, into the thing as it is when the write is made** (2026-12-26, two reviews). Never the whole of what it took a copy of when it began: a scene can land under the finger, and another window or another finger can change the same lane, grid or ratchet meanwhile, and the copy
  brings all of that back. VEL/GATE's stroke sets the column under the finger in the grid as it is (`setVelGate`); a ratchet's value cell counts from the ratchet it began on only for as long as nothing else has touched it (`EmitterRatchetCellDrag`: its own value into the ratchet as it is, and on from there).
  And the first write of a drag that opens its undo step is remembered in a `@State` of the control (`burstOpen`), never asked of the `@GestureState` that the same event sets: `CCBarSlider` did, and no bar's drag ever had a step. Proofs: `EmitterRatchetTests.testACellDragLeavesWhatElseHasChanged`,
  `FourfoldUndoAuditTests.testCC_EditsAreStepsAndUndoRedoRetraceThem`, `run.sh --history` (the stroke under a landing scene).
- **A press that HOLDS something** (a rank or a drum heard alone, a stepper that repeats) never ends on `onEnded` alone: SwiftUI doesn't call it when the system takes the touch away (another app comes forward, a call, a host's
  gesture), and the lane then goes on playing that one note. Use `EuclideousHoldDrag` (`LockModePainter.swift`; every drag of a value too, below) or a `@GestureState` of the control's own, as
  `EuclideousLaneTap` (STACK cells, headphones) and the solo, lock and part buttons do. Nor does it end on `.onDisappear` alone: a host may only HIDE the page. `FourfoldRootView.pageHasGone` runs for both, the two modifiers read
  `fourfoldViewAppeared` (`EuclideousHoldDrag` also ends when its control goes: another tab, another lane mode), and the view controller calls `FourfoldAudioUnit.letGoOfHeldFingers` itself: a new live word a finger holds goes in there. Proof: `FourfoldHeldCellUITests`, which leaves the app, and hides the page, in the middle of
  a press; the probe's `held=` is what the engine still holds (`Kernel.heldForProbe`).
  **As the app, or the host that shows the plug-in, stops being in front, SwiftUI tells every running drag of one more move, at the finger's place in the WINDOW's coordinates, and then takes the touch away** (2026-12-26): a value under the finger jumps. In a host the page still counts as on screen at that moment. `EuclideousHoldDrag`
  leaves out whatever comes after `UIApplication.willResignActiveNotification` (`EuclideousFront`; the system says it 70 to 250 ms earlier, in the plug-in too). A plain `DragGesture` does not. **So every drag that takes a value from the finger's place is an `EuclideousHoldDrag`**, in the page, the app and the Controller, with
  `minimum:` where the drag waits for a move first and `space:` where it reads a named space. `onEnd(nil)` means the touch was taken away: let go of what the drag kept for itself (its start, its base value, whether its undo step is open) and do nothing that a tap would. The rule, pure: `EuclideousFrontWatch` (`Derivations.swift`); a drag that waits for a move could
  begin WITH the move that isn't one, so it is deaf for the two seconds in which the app is leaving. UIKit's recognisers get that move too, as one more `.changed`: the pan and the pinch of `EuclidGesturePad` (the lanes' strips, the ratchets') ask `EuclideousFront` themselves. So does the system's own `Slider`, the app's tempo, and nobody sees its touches: its setter is not heard while the app is leaving (`EuclideousFront.leaving`;
  `onEditingChanged` is no use for it, on iPadOS 26 it comes in the wrong order from the second drag on).
  Proofs: `HeldDragTests` (the rule, and it reads the sources: a new plain `DragGesture` that isn't on its lists fails, and so does a `.changed` or a `Slider` that doesn't ask), `FourfoldTakenDragUITests` (each control, dragged as another app comes forward), `FourfoldHeldCellUITests` (the KIT card), and in a host `DRAG=3 PRODUCT=Fourfold … mini-host.sh`.
- **INPUTS (pools).** Each lane's pool = `euclideousBuildSourceStack` over
  `euclideousLaneSourcePlan(plan, mask:, mode:)`: its chips (`poolSrcMask` bits 0 MIDI · 1 CHORD 1 ·
  2 PICK · 3 KEY · 4 CHORD 2; CHORD 1/2 exclusive) and its MIDI mode (`EuclidLine.midiMode`
  ADD·REPLACE·ROOT, resolved by `euclideousLaneMidiMode`). Lanes sharing (mask, mode) share one build
  (`euclideousLaneKey`). MIDI OCTAVES IGNORE folds held notes (`euclideousFoldToBase`); ROOT's latched
  `t` is one document value cleared only by a load. **CANON:** per-lane DELAY + page UNIT; CHORDS is a
  pure time-shift, live layers read `EuclideousCanonHistory` (`CanonHistory.swift`). Global source
  switches are folded into chips at load (`normalizeSourcesAtLoad`). Fresh document: MIDI IN + CHORDS 1
  per lane; factory presets use KEY. Proofs: `InputsGoldenTests` (≈2 min), `InputsRouterTests`,
  `PoolEngineTests`, `ChordCanon*Tests`, `MidiInOctavesTests`, golden CANON/INPUTS groups.
- **HARMONY page** (`UI/HarmonyPage.swift`, frames `Engine/HarmonyLayout.swift`): key, scale, the two
  chord grids (CHORDS/COLOUR), ADVANCE/RESTART popover, PICK and MIDI IN band. A grid's column is
  `chordColumn(ChordsAdvanceConfig, …)`; a plain-TIME grid takes the pre-ferry path (byte-identical).
  Which schedule it counts LOOP / RIFF events in is `chordsScheduleAsk` (engine and page): ALL only if the
  grid honours restarts; a lane whose riffs are counted is named in `riffLanes` so it is simulated.
  Proofs: `HarmonyLayoutTests`, `ChordColumn*Tests`, `ChordsGridMigrationTests`.
- **ANSWER** (`AnswerTab.swift`): per-lane RHYTHM (copy/fill), PITCH (shadow/avoid), TRADE
  (swap/borrow) rows with cycles; `planAnswer` latches phases at unit boundaries; TRADE is a push via
  `emitHit(asLane:)`. AVOID silences a hit when the source's step holds a rhythm hit
  (`euclideousLaneClockStepIsHit`). Proofs: `AnswerRouterTests`, `AnswerTabTests`, `PortsStressTests.testAnswer*`.
- **MIX panel (MIX v2)** (`MixPanelV2Views.swift`, pure `Engine/MixPanelV2.swift`): per lane a pool
  fork into RIFF and NOTES rows — S (part solo) · toggle · rank stack · VEL · GATE · OCT (five boxes,
  `EuclideousOctaveBoxes`, used on every surface) · A–D. The note feed (`NoteRollRing`, each record
  carrying its pool rank) drives stacks/lines. Proofs: `MixPanelV2Tests`, `NoteRollRankTests`.
  **No build has its tab since 2026-12-24** (`euclideousMixTabVisible`, `LaneViewStrip.swift`; DRUM's ALT the same, `euclideousDrumAltTabVisible`): hidden, not deleted, and what a session
  saved there still acts. OUT, POOL and GATE do the rest of its work. Two things have no other control in the app: a latched part solo (S), and the parts' VEL levels, which are also host parameters.
- **Solo.** ONE latched solo = the eight PART bits (`euclideousPartSoloMask`) + a held UI mask; lane
  SOLO sets both of its lane's bits. Decisions: `euclideousPartAudible` / `euclideousLaneMayStrike`
  (change the rule only there). Live word on Kernel ⇒ ≤ one buffer latency; silencing cuts sounding
  voices. Displays dim via `euclideousLaneIsDimmed` (one 42 %). Proofs: `PartSoloTests`.
- **OUT tab (2026-12-24, ferry `Docs/ferry-out-grid.md`, findings `Docs/out-grid-findings.md`):** outputs A–D by lanes, a riff | stack (drum | kit) button each. `Engine/OutGrid.swift` = what it shows (`outGridState`,
  `outButtonKind`, `outButtonLook`), what a tap writes (`outHeaderTap`, `outTileTap`, `outClearCells`; a button is `euclideousPartOutToggle`, as everywhere) and its own live model (`OutGridLive`, seconds not beats, so a host
  loop doesn't wipe it); the frames, the lights and the gate line are at the end of `Derivations.swift`. It saves nothing: what a second tap puts back is `OutGridTaps`, which every undo step carries (`EuclideousUndoSnapshot.outTaps`).
  `UI/OutGridViews.swift` paints three layers: keys and names stand still (redrawn on a change), and only bars, gate lines and tokens are on the timeline. A button's colour never depends on a note. One UIKit view takes every finger; while one is down the
  grid shows `OutGridState.showing(OutGridLive.want(…))`, the tap's own function on a copy, and `OutGridOffWatch` keeps a button that was switched off dark while its note rings. `outLight` = a bar's light, `outGlow` = a token's.
  The fingers are `OutGridFingers` (plain values); a lift leaves what the grid showed since the touch, and writes nothing where that has come about by itself (`tapButton`, `tapHeader`, `tapTile`).
  A drag along a row or a column (the SWEEP, 2027-01-02) is decided there too: `take` shows a button as the first one will be (`OutGridWant.carried`), and the lift writes all of them in one edit (`OutGridLive.sweep`), one undo step.
  An output's mute and its painted cells are ONE value, so OUT remembers a painted pattern while it covers it. The feed names what a mute held back (`NoteRollRecord.mutedOuts`); every other reader skips a record that left
  nowhere (`isMutedOnly`). A note's END is always the engine's word: `Router.closeVoice` sends one whenever the note ends before the end its START record gave (`Voice.rollPlan`), an ABS or REL note whose pitch came back included. One that only a
  painted cell brought names its output in `mutedOuts` (`isCellCut`), and the older views, with one length for all of a note's outputs, skip it. Which tab the panel shows: `euclideousShownSeqTab`, only there. The page's resync can't tell a new document from a host parameter; `FourfoldAudioUnit.documentsReplaced` can,
  and wherever the page takes a document up (`slowPoll`; `refreshFromDocument`, where a page that was hidden does so without a word) it tells `OutGridLive.tookUp`, which forgets the old one's notes and taps. A finger that is down
  as the host hides the page is let go: its lift is no tap.
  **Every page funnel that works a change out from the page's copy calls `applyLandedScene()` (lanes: `applyLandedLockSnaps()`) FIRST:** `euclideousRecordUndo` lands a waiting scene too, but by then the change was made from the scene before.
  `UndoAuditTests` reads the source for it.
  Proofs: `OutGridAsSavedTests` (pins from unmodified main in `Scripts/fourfold-harness/as-saved-out/`: never edit one), `OutGridTests`, `FourfoldOutGridUITests`, `run.sh --restore`.
- **ONE PLAY (Paul 2027-01-01): a lane half has ONE play control, in three places:** the lane's PLAY button, the key over the half on OUT, and its pip in the header's master. All in `Engine/OutKeys.swift`. What a half shows
  is `euclideousHalfShow` (`playing`, `stopped`, `held` by its header, `empty`: no HITS, no rung, no kit rank, a riff with no note), what a tap does is `euclideousHalfTapKind` with `euclideousHalfStart` / `euclideousHalfStop`, and nothing else may
  decide either: the button and OUT's key both tap through the page's `cardBackToggle`, the pips are `euclideousHalfPip`, the strip's rows and rails run only while the half shows `playing`. `playing` is exactly "the engine sounds it" (a solo and
  an output's mute aside). One tap starts a silent half whatever had stopped it, adding what it needs (the lowest rung or rank, one hit, the header's master), and never the other half. Lighting a rung
  (`euclideousSecondHalfStarts`) and a silent lane's first hit by hand (`euclideousFirstHitStarts`) start a half too, a stopped lane included, never a stopped header; taking a rung away starts nothing. An M is an output's alone.
  The keys' layout is the FULL page's, the Controller's side's and both Minis' (`outTab(keys: showTabRow || onPhone)`); the headers' is Compact's alone. A half's ROUTING buttons darken only when it is stopped
  (`outHalfNotMuted`: its switch, its header's master, its lane's retired switch); one with nothing to play is lit and shows no ranks. Proofs: `OnePlayTests` (600 random lanes: shows `playing` if and only if heard), `OutKeysTests`.
- **OUT's keys, revised 2026-12-30 (on main the same day; the same ferry file, revised):** (1) ONE EDGE AT A TIME for solos: `OutSolos` (`Engine/OutKeys.swift`) is the three latched masks and the one place a
  solo is lit or put out; lighting an S on one edge clears the other's. The rule is in the WRITES only: a document can hold both (build 1.1.0 (20) let two solos cross and saved them) and then plays and shows both, as it was
  saved, until an S is next lit (THE RULE outranks the ferry's "the lanes' count"). Every write of a solo that is no load goes through `PluginState.writeSolos`, which also writes BEFORE (`euclideousSolosBefore`) once. (2) A SCENE HOLDS EVERY
  M AND S: `FourfoldSceneFields.solos` (`FourfoldSceneSolos`, nil in a slot captured before it, which then loads, compares and reverts with BEFORE, or leaves the solos alone when there is none). A scene LOAD's undo step carries
  the solos before it (`FourfoldSceneStep.forLoad`); no other step and no undo snapshot holds a solo. (3) A scene's solos LAND WITH IT: a half's solo reaches the engine by a live word that outranks the snapshot, so
  `FourfoldStagedScene` carries the scene's own LATCHED solos as two words, and `Router.processScenes` plays them from the landing's line until the live box holds the landing, with what fingers hold NOW laid over them
  (`Kernel.setEuclideousSoloHeldLive`; the review of 2026-12-31: the words used to carry the holds as they were when the landing was prepared). `FourfoldAudioUnit.soloFollowsDocument` sets the kernel's words as it writes
  the landing down. A lane whose retired switch is off reads as both halves stopped (`outHalfIsMuted`), and a tap starts it silent first (`outLaneStartMuted`, no undo step) so that undo is silent again. Proofs: `OutKeysTests` (tests 5 to 11, 17, 18 of the revised §9), `OutScenesAsSavedTests` (main's own saved sessions with every scene loaded in turn; pins never edited).
- **OUT's M and S keys (2026-12-30, on main; ferry `Docs/ferry-out-grid-amend-1.md`, findings `Docs/out-grid-amend-1-findings.md`):** an M and an S for each lane half and each output, 24 keys, all in `Engine/OutKeys.swift`.
  The key over a half is its PLAY (ONE PLAY, above); S on a half is the part solo's latched mask; M on an output is the output mute; S on an output is the one new
  stored field, `PluginState.euclideousOutputSoloMask` (no undo, no scene, no host parameter). **THE one function for "which outputs are heard" is `outOutputsHeard(mutes, solo:, held:)`:** an output a solo silences comes out of it with all sixteen cells clear, as
  its own mute would leave it, and `SnapshotBuilder` hands the engine that, so the Router has no second rule and soloing A is muting B, C and D everywhere (`OutKeysTests.testSoloIsMuteOnEveryGolden`). Every view that shows an output as muted reads it too (`outputsHeard` on the page);
  only what edits a mute reads the stored value (OUT's own keys and painted cells, the hidden MUTE tab, the host parameter, scenes, undo).
  **A key under a finger stores nothing** (`OutKeysHeld`, in `FourfoldHolds.Held.outKeys`, so a page that goes and a load let it go as they do every other finger): every snapshot is built from the document as the keys show it, `outKeysRenderDoc`, in the three places a snapshot's
  document is put together: the page's `publish()` (the lanes), `FourfoldAudioUnit.renderDoc()` and `chainInput()` (the masters, the mutes, the solo; and the lanes with no page), and `stageScene` (so a key held across a scene load or a REVERT stays as it shows).
  The press is `OutKeyFingers`: a lift before 300 ms keeps what the key shows (the tap's own writer then stores it, in the same turn that lets the key go), a later one stores nothing. Two layouts from the one view (`OutGridFrames.Layout`): `.keys` on the FULL page
  and the Controller's side (`outKeyFrames`), `.headers`, the first ferry's, in Compact and the Minis, where a tap on an output a solo silences clears the output solos. Proofs: `OutKeysTests`, `FourfoldOutGridUITests`, the as-saved classes; pictures: `run.sh --outkeys`.
- **MUTE tab (hidden in every build since 2026-12-24, not deleted; OUT has its place)** (`MutePanelViews.swift`): per-OUTPUT 16-cell strips in a host-relative unit
  (`EuclideousOutputMute`, `PluginState.euclideousOutputMutes`); the Router gates in `emitOneOutput` on
  the strike's musical beat and clamps offs at the first muted boundary. The cells still work; OUT shows and clears them. The old per-lane mute is
  still live in the engine but hidden.
- **RATCH tab** (`EmitterRatchetUI.swift`/`RatchPanelPainter.swift`): per-output Euclid patterns counting the hits
  that send on that output (`EmitterRatchetCounter`); the strikes are laid out in `emitHit` (`ratchetStrikes`), not `emitOneOutput`. All-off ⇒ byte-identical.
- **DRUM RATCH on the lanes** (2026-12-24, `Docs/ferry-drum-ratch-lanes.md`): each DRUM lane's two ratchets,
  `EuclidLine.drumRatch` / `kitRatch` (the output ratchet's own type; nil writes no key), baked into `LaneRatchetSnap` (slot = lane·2 + part).
  The ONE due rule is `euclideousDrumPartsDue` (also what `euclideousPartGap` reads); the ONE count is `LaneRatchetCounter.advance` (plain steps only,
  judged before mutes / solo / CHANCE / OFF / PLAY; reset with the output counters and at the part's HIT-walk origin); the ONE decision is
  `ratchetDecide` (outputs and lanes, own salts); the ONE layout is `ratchetStrikes` in `emitHit`. Lane tails are tagged `emitterOut` 8 + slot and
  drained at the END of the window (`drainEchoTails(lanePass:)`) so the choke is exact. Displays: `laneRatchetForecast` / `laneRatchetStripTicks`
  run a copy of the engine's counter (published one word a lane, `laneRatchetStateLive`) forward. UI: `LaneRatchetUI.swift` (frames, ticks),
  `LaneRatchetTab.swift` (places the RATCH tab's built views). Proofs: `DrumRatchAsSavedTests` (1,729 pins from main c06ea1ab),
  `LaneRatchetModelTests`, `LaneRatchetRouterTests`, `LaneRatchetTabTests`, alloc audit "LANE RATCHETS".
  (The emitter VEL tab beside it was REMOVED 2026-12-17 — per-lane VELOCITY replaces it; see Retired.)
- **Drum selector hold (2026-12-15; the touch's own note removed 2026-12-17).** A touch on the main drum selector or a kit selector begins the
  lane's hold (`drumHoldBegin`, `EuclideousPage`; the Kernel's `euclideousDrumHoldLive` word; the Router's hold branch in the DRUM block plays the
  held note on every step). The touch itself sends no note; stopped, a note change sounds once through the one-shot audition
  (`euclideousPlayKitAudition`). Audition voices are exempt from lane / part cuts. Proofs: `DrumHoldEngineTests`.
- **HOLD / LATCH (the header's; HOLD's release rule 2026-12-23).** One frozen pool, `Router.euclideousHoldLatchPool`, filled per window by `fillMidiLayer`. HOLD copies the live keys (through LISTEN ON) while any is down,
  so one chord replaces another. When the last key comes up, `NotePool.captureReleased` — the ONE deciding function — freezes that key plus every note that came up less than `EuclideousSourceStack.releaseGraceSeconds`
  before it and was down with it. Times are the events' own (`Kernel.handleIncoming` clamps them into the window and counts them in frames the kernel has rendered, because a host's sample clock may go back) and "down with it" is the order of the
  key edges, so the buffer size does not matter. A release is
  read once, and forgotten at a transport edge and while HOLD is off. LATCH reads only presses. While KEEP PLAYING runs the kernel's own clock (the host not yet started), what either keeps counts as held for it (`effHeld`, `Router.euclideousHoldKept`) until the
  switch goes off; it never starts that clock. Proofs: `HoldReleaseTests`, `RouterTests.testEuclideousHold…` / `…Latch…`.
- **DEMO MODE (2026-12-18; TOUCH MARKS in every build since 2026-12-22, RANDOM FIXED dev builds only; `Docs/ferry-demo-mode.md`).** Two device settings in UserDefaults (not the document):
  TOUCH MARKS and RANDOM FIXED, read through `fourfoldDemoTouchMarksOn` / `fourfoldDemoRandomFixed` (Engine/DemoMode.swift), RANDOM
  always FREE in a release build; TOUCH MARKS is on the settings' CLOCK tab, OFF by default. Marks: `FourfoldTouchMarks.swift` (Shared) — one passive recogniser on the
  WINDOW (the SCENES touch watcher's pattern) and one CALayer on the window's layer at zPosition 1e6, one controller per window;
  every number in `FourfoldTouchMarkMetrics`, the shape in `fourfoldTouchArriveLook` / `fourfoldTouchLiftLook` / `fourfoldTouchTrailStyle`.
  FIXED: the dice's ONE seam `euclideousRandomNextSeed` (EuclideousPage) draws from `FourfoldDemoRandom` (reseeded on switch-on and
  on every load: `presetLoaded`, the host resync). The engine is untouched — its chance is already position-derived. Proofs: `DemoModeTests`,
  `FourfoldDemoModeUITests`.
- **Two fills per lane (FILL TWO, 2026-12-20).** Fill 1 is the lane's built `fill…` fields; fill 2 is one
  Optional block, `EuclidLine.fill2` (`EuclideousFill2`), nil until first used. `fillOn`, `fillLoop`, the pool's notes and sides and the LAND note are
  shared. Both fills resolve through ONE set of resolvers (`EuclideousFillOwnFields`, Models.swift) into `EuclideousFillSet`; `EuclideousFillPlan`
  carries both. ONE deciding function: `euclideousFillOwner(bar:loop:armed1:armed2:)` (Derivations, `// MARK: - FILL TWO`) — lit in one row ⇒ that
  fill; lit in both ⇒ fill 1 on even loop cycles (`euclideousFillCycle`, floored), fill 2 on odd. `plan.region(bar:)` is the owner's region (its own
  neutral test and CHANCE draw); the roll, the comet and the step flash build the same plan. The Router alone adds a memory of which fill owns the
  bar now sounding (`EuclideousFillOwnerLatch`, per lane, reset at a transport edge — a named exception to "derived, never accumulated"): a cell
  tapped in the other row waits for the next region, unlighting the sounding fill's cell rejoins at once, and LAND follows the fill that played
  (`regionPlayed`). The controls edit a fill through `EuclidLine.fillProjected(_:)` / `fillEditing(_:_:)`; `fillCreate2()` makes fill 2 as a copy of
  fill 1 with no bars. Proofs: `FillTwoTests`, `FillTwoRouterTests`, `PortsStressTests.testFillTwo…`, alloc documents "FILL TWO" / "DRUM FILL TWO".
  **The walk of a lane with a bar lit** (the second loop of `Router.iterateTicks`, in every bar, filled or not): each stretch counts from the rhythm restart in force and ends at the next; a lane whose hits can sound late (OFFSET, fine TILT) looks back one step, so
  a hit is struck in the window it sounds in. Below beat 0 (a count-in) the restart is still to come, so it counts from an earlier step of the lane's grid. Where the host's buffers fall decides nothing.
  Proof: `FillLateHitTests` (2026-12-24: without that, such a lane could be silent from one start and play from the next).
  **The tab** (as amended 2026-12-20, `Docs/ferry-fill-two-amend-1.md`): the roll row is the row tabs 1 and 2 (the whole leading column; the edited one
  wears the tab strip's selected-pill tokens, and an outline runs from it around its row — `rowOutlines`, drawn last; the other row's cells draw at
  `rowDimAlpha` by `euclideousFillTwoCellDim`, 2026-12-21) · two rows of cells with one number strip between · FILL over
  LOOP — frames, hit areas, looks, spoken strings and VoiceOver's order are pure (`euclideousFillTabV2Layout`, `euclideousFillCellLook` / `ChipLook` /
  `euclideousFillTabLook`, `euclideousFillTwoAXPriority`, `FillTabV2.swift`), drawn by `EuclideousFillTwoCellView` / `ChipView` / `TabView` /
  `RowFrameView`. A bar tap also makes its row the edited fill (`fillTwoCellTap`). A cell's picture is `euclideousFillRollBar(… as:)`: `.engine` for the bar's owner, `.plain` for an
  unlit cell, `.fill(f)` at the NEXT cycle's bar for a waiting cell. Which fill a lane's tab edits is page view state (`fillEdit`, reset by
  `FourfoldModel.loadEpoch`, which moves on a load and never on undo). Proofs: `FillTwoTabTests`, `FourfoldFillTwoUITests`.
  Findings and plan: `Docs/fill-two-findings.md`.
- **FILL on DRUM lanes (FILL POOL, 2026-12-12).** A fill plays from the lane's pool — four slots and a LAND note, each a note and a side
  (DRUM | KIT) that decides its template, part and output (`fillPool…` / `fillLand…` on `EuclidLine`). ONE pick: `euclideousFillPoolPick`
  (Derivations, `// MARK: - FILL POOL`), called by the Router's DRUM PRODUCE fill branch and by the bar cells' prediction
  (`euclideousFillDrumRollBar`). KIT-side notes leave KIT OUTPUT only while PLAY KIT reads on (`swapOn && notesOn`); while it
  reads off a KIT-side slot plays the lane's own drum on the DRUM part (KIT OFF). Tab/pop-up frames and looks:
  `Engine/FillPoolUI.swift`. A held pop-up note selector previews its row on every step with the rest muted (the KIT card's hold, selector codes
  9 / 10 — `euclideousDrumHoldSelectorIsKitPart`). Proofs: `FillPoolTests`, `FillPoolRouterTests`, `FillPoolTabTests`. Ferry: `Docs/ferry-fill-pool.md`.
- **Lane lock** (`EuclideousLock.swift`): `LaneLockFields` is the ONE list of what a lock holds;
  `PluginState.euclideousLocks`; snap-back lands tick-exact in `Router.planLocks`; edits to locked
  fields record no undo step.
- **SCENES (2026-12-17; dev builds only until 2026-12-21 — `fourfoldScenesEnabled` is now on in every build; SEQ is behind `fourfoldSeqEnabled`, on in no build since 2026-12-24 (OUT GRID §6.4): only `run.sh --seq` compiles it in, with `FOURFOLD_SEQ`, which no app target may define. Every reader of the SEQ switch goes through `fourfoldSeqSwitchRead`)** (`FourfoldScenes.swift`, `ScenesPanelLayout.swift`, `UI/ScenesPanelViews.swift`, `Shared/FourfoldTouchWatcher.swift`): `FourfoldSceneFields` is the ONE
  list of what a scene holds — **a new stored field must be placed in `fourfoldSceneDocumentFields`** (a test fails otherwise). A landing is a prepared `SnapshotBox` the Router swaps to inside one
  window (`processScenes`: two `process` calls split at the line; `sceneTickBefore` / `sceneFreshLanes`). The RESTART start point is the HOST 4-BAR PHRASE LINE at or before the landing (`fourfoldSceneStartBeat`, amendment 3; it was the bar line); it lives in the
  restart schedule (`startBeat`), in `euclideousAllAnchor`, the one anchor for everything that reads the ALL chain, and, for the chord grids, in their OWN origins (`SnapshotBox.sceneChords`, `FourfoldChordOrigin`, read by `chordsPosition`): every
  landing stores the column playing and the next grid goes on from it (`chordsOriginAtLanding`). A landing made is always written down by the audio unit (`FourfoldSceneDirector.settle`, run by its clock, before every tap and — through `sceneSettle()` — before every page write), else later edits are not heard; one prepared before a stop, loop or seek is not made (`Router.sceneRun`). A slot with no `chords` (captured before
  amendment 1) leaves the grids alone. `FourfoldSceneDirector` decides when — since SEQ ferry 1 it runs in the AUDIO UNIT (`sceneClockTick`, 30 Hz; `sceneTap`), which commits every landing itself, composes the chain (`composeOwnChain`) and logs it (`sceneLog`) for the page to put in its undo history (`sceneDrain`). The sequence is `FourfoldSeq.swift` (`FourfoldSeqWalk.at(bar:)` is the ONE answer to which box plays); thumbnails: `fourfoldSceneThumbMarks`. SEQ loads: a box start is `Kind.seq`; what is due is `fourfoldSeqNeed` (the ONE function), handed to the director as `Page.seq`; its start point is the box's first bar line (`Stage.startBeat`), its chords from the top under RESTART (`fourfoldSeqChordsRestartAtBox`). Proof without a page: `Scripts/fourfold-harness/run.sh --seq`. Proofs: `FourfoldScenesTests`, `FourfoldScenesRouterTests`, `FourfoldScenesUITests`.
- **The lane strip's look (LANE STRIP TIDY, 2026-12-27).** One chain draws every strip, in every layout: `laneCometRow` → `EuclidLaneBox` (the rails) → `EuclidCometBar` → `drawLaneStripBands` /
  `drawDrumLaneStrip` (`UI/LaneStripBandPainter.swift`), with `EuclideousPartPlayButton` (`UI/PartPlayButton.swift`) at either end. Every number and colour of the look is in `Engine/LaneStripTidy.swift`: the mixed colours on a
  ground (a card, or #1D1E22 for Compact, the phone and the Controller's LANES; the page passes it down), the ONE digit-ink function by contrast (`digits(on:)`), where a segment's digit stands, the hit's gradient, the radius by
  step width, the rank marks' rects, which rows a DRUM lane shows (`drumRows`), and every colour as a dark and light PAIR (`Pair`, drawn by `Color(tidy:)`), so no view asks its mode and nothing falls back to the lightness mirror.
  The frames are NOT its business: `LaneStripTidyFramesTests` pins them from the main before the ferry (`Scripts/fourfold-harness/as-saved-strip/frames.txt`, never edited). The painter keeps a frame cheap by SHARING fills (the
  plain rests, the resting hits, the resting marks by their place in a hit) and by one `LaneStripFrameMemo` a draw (each digit resolved once); a new mark or cell look belongs in a shared fill only if it is the same for every
  hit it is drawn on. Pictures of set states come from the harness stage (`Scripts/fourfold-harness/Harness/StripStage.swift`, `run.sh --strips <page> [--light]`, which mounts the real views with a clock at tempo 0 and writes
  its own picture; `--strips cost --strip-probe` times the painter). Proofs: `LaneStripTidyTests`, `LaneStripTidyFramesTests`, `LightModeTests`; `Docs/lane-strip-tidy/before` and `…/after`.
- **A slot's picture (SCENE PICTURES, 2026-12-26).** Owning files: `Engine/ScenesPanelLayout.swift` (the look, the frames, the marks) and `UI/ScenesPanelViews.swift` (paints the marks, decides nothing). A lane's quarter is
  `FourfoldSceneLaneLook`: the boxes of the lane's strip, `euclideousLaneStripBoxes` (on `euclideousLaneStripHitSteps`, the ONE choice among the strip's three pattern reads, which the page's `laneStripPlan` makes too), and whether
  each of its two parts will play, `euclideousLanePartPips` (on `euclideousHalfShow`, which the header's masters read for their pips). The ONE drawing function is
  `fourfoldScenePictureMarks` (a 2 x 2 of quarters: a rail, the steps, a rail); the block's place is `FourfoldScenesLayout.picture(in:)`. A slot's four looks are kept by the audio unit while its scene stands
  (`FourfoldScenePictureMemo`, in `uiSceneTab`): the page asks at every edit. The SEQ views (no build) keep SEQ ferry 1's densities (`fourfoldSceneThumbMarks`). Proofs: `FourfoldScenesTests.testAScenePictureIsATwoByTwoOfLaneStrips`,
  `testAScenePicturesPartsAreTheMastersPips`, `testAScenePicturesBoxesAreTheLaneStrips`.
- **Random mode** (`EuclideousRandom.swift`, `RandomModePainter.swift`): THROW/TWEAK queue an
  apply-at-a-beat roll (`EuclideousPendingRollSlots`, tuple-backed — never an Array, see invariant 1);
  the AU's main-thread loop commits landed rolls. Only the dice (or a strip tab) ends the mode.
- **The Controller is OUT of every build since 2027-01-02 (Paul).** `Scripts/controller-switch.sh on|off` changes the two places together: its entry in `Fourfold/AU/Info.plist` and `fourfoldControllerShips` (`FourfoldProduct.swift`, read by `hasController`). Its code is still compiled, and its checks still run in the harness, except `two-plugins.sh`, which needs it on.
- **Two plug-ins in one extension (FOURFOLD CONTROLLER, 2026-12-24).** `Fourfold/AU/Info.plist` lists Fourfold (`Frfd`)
  and the Controller (`Frfc`, provisional); `AudioUnitViewController` makes the one it is asked for, and the page is chosen once the unit is there (a host may load the
  view first). `Fourfold/Controller/` is in the extension only. All the plug-ins one host loads share a process, so `FourfoldInstanceList.shared`
  (`Engine/FourfoldInstances.swift`; main thread, weak, no polling) finds every Fourfold of that host: it joins in `allocateRenderResources`, and leaves as it is let go or
  a second after a stop. Its ID is saved by the host beside the session (`com.paulbarrett.fourfold.instance` in `fullState`), never in the document. Only the extension
  switches this on (`joinsInstances`). **Whose an ID is depends on when instances come and go (2026-12-26): a session opened again in a running host brings IDs that the old instances still have, and so does a copy.** The list decides (`settle`): the ID goes to the newcomer once
  its holder is let go within a minute, or at once if that had just been stopped; one that is only stopped keeps its ID and its place, and one that comes back has the ID again that it had lent (`lent`). Every session a host gives goes through `given`, what a Controller is given to
  show through `asked`.
  **Apple's `-[AUAudioUnit dealloc]` calls `deallocateRenderResources`: a weak reference to `self` made in there stops the process.** `contextName` is `nonatomic` and set on the host's threads: read `hostName`.
  Proofs: `FourfoldInstancesTests`, `run.sh --instances` (the real unit), `two-plugins.sh` (the real extension under a host).
- **One page in several windows (FOURFOLD CONTROLLER, Paul 2026-12-25: "add riff, stack, kit tabs").** The page's state (`FourfoldModel`: the mirrors, the undo history, the meters) belongs to the INSTANCE: `FourfoldModel.of(au)`, kept in `FourfoldAudioUnit.page`, made by whichever
  window comes first. Every `FourfoldRootView` of an instance draws that one state, so an edit, its undo step and its publish are the page's own wherever the finger is. A Controller's RIFF, STACK, KIT and VEL/GATE are the page itself: `FourfoldRootView(au:alone:)` →
  `EuclideousPage.gridAlone`, the riff panel with its ribbons and chance editor and nothing else (the row of tabs is the Controller's; `onAloneCover`: the STACK chance editor needs its place); so is LANES, `lanesAlone`: the cards' own strips, the page's lane tabs and one lane's card
  (`phoneLaneBody`, the Mini's: every tab, MELODIC and DRUM), with frames of its own (`EuclideousLanesAlone`; which lane and which tab are the Controller's to remember, `onAloneLane`, `onAloneTab`; `pageTab` reads it). **A lane tab that opens something over the page must open it here too:** the page mounts its
  pop-ups in `wholePage`, a part of it has only `alonePopup` (RANKS, ORDER / VOICES / SPREAD, FILL's POOL) and what a card opens inside itself; and what a tab change, an undo or a load closes on the page, `partAlone` closes for the parts. A tab's card must be whole in `EuclideousLanesAlone.least(_:)`.
  And OUT (2026-12-26), `panelAlone`: what the lower-right panel has beside its SCENES, under that panel's own tabs, by the page's own `outTab`, `ratchTab` and `ccTab` (frames: `EuclideousPanelAlone`, the body in no less than the page's own; which of the three shows is the Controller's to remember, `onAlonePanel`; `sequencerTab` reads it).
  `FourfoldPageWindows` (`Engine/ControllerModel.swift`, pure) says which of the views are on
  screen and which ONE polls the engine for all (`looks`): the first; its queues have one reader. Each view counts by itself (`FourfoldPagePlace`), not by its window: when the Controller's sides swap, SwiftUI puts a grid on one side before it takes it from the other.
  **What fingers hold is counted for each view by itself (`FourfoldHolds`, 2026-12-26), and the engine is told what all of them hold together (`hold`, `tellHolds`): a window that goes takes only its own with it.** A new live word that a finger holds goes in there and in
  `FourfoldAudioUnit.setHeldFingers`. A view that is away is not drawn again while another moves the state (`whileShown`). A view its host has made and not yet shown (`FourfoldViewVisibility.hostHasShown`, decided in `FourfoldHostEmbedding.shown` alone, and only in a host that has sent a `viewWillAppear`) moves no light and runs no display poll (`FourfoldRootView.drawn`), as while the host is in the background; its work that is heard goes on. Proof: `run.sh --grids` (three checks) and `--pagechecks`. Leaf views that look at their feeds themselves need more than that: what the lane tabs and the lower-right panel look at (POOL's notes, the lanes' and the outputs' RATCH steps, OUT's names and the buttons a view has seen go off) every view of the page has for itself,
  moving while that one is on screen (`FourfoldPagePlace`; `OutGridLive.tell`), and what only the whole page shows is kept moving only while the whole page is on screen (`FourfoldPageWindows.whole`). **A new feed that a leaf view observes goes into `FourfoldPagePlace`, not into `FourfoldTelemetry`.** A new `@Published` in the model is seen by every window; page-local `@State` (open tab, a drag) is each view's own. Only the page's own window decides about KEEP PLAYING (`everShown`).
  **A window that does not show the page asks it with `FourfoldRootView.ask(au) { $0.… }`**: the page's own functions on its state, brought up to date first if nobody shows it. Never keep that value, or use `place` in what it calls: nothing is mounted.
  **A window that opens has no news of its own to draw:** the state is still there from the last one, and what is drawn while the window opens can be lost on its way to the screen. So `pageIsBack` reads the song's position itself and has the page drawn again as the window settles
  (`drawAgainSoon`, 2026-12-26; `mini-host.sh` opens windows with nothing playing and counts the wrong ones).
  **Nor has a stopped song that is moved:** the 4 Hz look takes the new position into `FourfoldTelemetry`, which draws nothing. `syncBeat` says when the page has to be drawn for it, and `slowPoll` has the model say so to every view of the page. The rule, pure, is `FourfoldStoppedBeat` (`Engine/Diag.swift`): at the look that finds the song moved and once
  more where it comes to rest, never at every look on the way. The roll is emptied first: what was struck where the song stood before sounds nowhere now. Proof: `testAStoppedSongThatIsMovedIsDrawn`, `mini-host.sh` (moves the song with the window open, both products).
  Proofs: `FourfoldControllerTests`, `run.sh --grids`, `run.sh --history`, `controller-ui.sh`.
- **EMITTER TOGGLES (2027-01-02, ferry `Docs/ferry-controller-toggles.md`).** A Controller puts an instance's outputs A to D in or out on a bar line. It is the INSTANCE's (`FourfoldEmitters`), never the document's: no scene, Who keeps them out: a Controller that has the instance on a side (`holders`), or the one that chose another in its place (`keeper`, until it is unloaded); with neither they come in at the stop.
  REVERT or preset moves it, and Fourfold saves nothing of it (the Controller does: `leftOut`, `rightOut`). Main thread: `EmitterToggles.swift`, `FourfoldEmitterDesk` is the ONE place that changes a toggle (taps, lines, who has the instance). Render thread: one
  packed word on `Kernel` (`FourfoldEmitterWord`: out before the line, out after it, the line), read by the Router's gate (`gateBegin` … `gateSweep`); with the word 0 nothing of it runs. A note belongs to the side of the line its own beat is on; what an
  outgoing output holds ends 1 ms before the line (`closeVoice` clamps every road to an end). **`outOutputsIn` is the one function that lays outputs that are out over the mutes, for the engine and every display.** The row: `EmitterRow.swift` (frames, colours,
  lights, words) and `ControllerEmitters.swift` (paint); its lights read the note feed with a place of their own (`NoteRollRing.read`), so they take nothing from the page. The reel looper plays before the Router and asks the same gate (`gateForReel`), event by event.
  A word belongs to one unbroken stretch of playing, `Router.gateRun`: not `sceneRun`, which a slip of a thousandth of a beat ends. A session opened again while its old instance is loaded has another ID for a while: `FourfoldControllerState.last` holds what a side's instance had out until an
  object with that ID has been given it, so it is never saved as nothing. Proofs: `EmitterTogglesUnchangedTests` (with no Controller, every byte as before),
  `EmitterGateTests`, `EmitterTogglesTests`, `EmitterRowTests`.
- **The render thread reads big values in place (CHEAP READS, 2026-12-31).** A copy of a Swift struct counts a reference for every array in it, and the render thread copied `SnapParams`, the kit and whole `EuclidLine`s several times a window to read a field or two: two thirds of what a playing window cost, whatever the music did and whatever the buffer's size. So: `EuclideousKitSnap` is a class (made and filled by `SnapshotBuilder`, NEVER written to once it is in a snapshot; `.none` is everybody's), a `SnapshotBox` keeps the lanes' row and each cell's head behind `SnapShared` (`euclideousParams`, `heads`), and per-window code reads `lines[i].field`, not `let L = lines[i]`. On the render path don't put a whole `SnapParams`, `SnapMachine` or `EuclidLine` in a `let` to read two fields of it. Still copied, once a lane a window: the line in `runSegment`, and those handed to a function inside `runEuclidLine` (a third of the cost that is left). Proof that it plays the same: the golden harness; that what is shared is not written to: `PerfTests.testWhatTheRenderThreadSharesIsNeverWrittenTo`.
- **Power saver (Paul 2026-12-31).** While iPadOS is in Low Power Mode, or says the device is hot (thermal state serious or critical), every `TimelineView` of the page runs at Reduce Motion's rate, 20 a second, and nothing else changes. The ONE function is `euclideousAnimInterval` (`Engine/Derivations.swift`), which every animation of the page already asks for its interval; `FourfoldPowerSaver.on` is the word it reads, written by the root view's slow poll (`FourfoldRootView.slowPoll`, four times a second; the root model's published `paceLevel` makes the page lay its animations out again). So a NEW animation takes part by asking `euclideousAnimInterval`, as the others do. Why 20: on the simulator the playing page's main thread is busy 36 % of the time with it and 71 % without, and the app uses a third less of a core; half of the main thread's time at 60 a second is SwiftUI's own bookkeeping, not our drawing. Proofs: `PerfTests.testAnimIntervalRespectsReduceMotion`; the launch argument `--power-saver` holds it on for a measurement (`ps` and `sample` on the simulator's app: memory note and the log of 2026-12-31).
- **Frame pace (Paul 2026-12-31: "Let the page slow itself down").** The same function takes the lower of two answers: the power saver's, and `FourfoldPowerSaver.pace` (0 full, 1 at most 30 a second, 2 at most 20). `FourfoldFramePace` (`Shared/`) measures the main thread's processor time in each second, only while a page on screen plays; `FourfoldFramePacer` (`Engine/Derivations.swift`, pure) decides. It goes by the work and not by how long the thread is awake, which takes in waiting (in the simulator a third of the time, for the graphics driver and the compositor); only a thread that is awake all but always is judged by that. One pace for all of a host's instances: they share the thread. Proofs: `PerfTests.testThePace…`, `FourfoldLiveCheckTests.testAPageThatCannotKeepUpSlowsItsAnimationsDown` (`--slow-main=<per cent>,<seconds>` makes a slow iPad of a fast Mac).
- **A hit does not build the page (PAGE BUILDS, 2026-12-31).** The lanes' riff steps and hit counts are in `EuclideousWalkLive` (held by `FourfoldTelemetry`), which nothing publishes. So whatever follows the music must read it at each frame (inside a `TimelineView` or a Canvas), or be put in an `EuclideousLiveLeaf` (`UI/PageLiveViews.swift`): on `ticks.hits` if it changes with each hit, on `ticks.passes` if with a lane's new pass (`lookForPasses`). What depends on both must be told of both: a pass's first hit can be told before the page's clock is in that pass (RATCH's strips, which stood a hit behind in 3 runs of 8 until they were). Read while the page is built, it shows what was so then, and stays wrong until something else builds the page. The page is still built for an edit, the transport, a pool, a new beat anchor or bar length while playing (`jumped`), and at every hit while VoiceOver or Switch Control runs (`EuclideousWalkLive.buildsPage`), because their words are worked out in the build; `--page-on-hits` holds it so for the UI tests that read them. A NEW part that follows the music: add it to `checkLiveParts`; `FourfoldLiveCheckTests` compares what each shows with what it should. How often it is built, and why: `Scripts/fourfold-harness/build-meter.sh`.
- **A page that is away draws NOTHING (UI-CPU, 2026-11-20; the last ones 2026-12-25).** Every `TimelineView(.animation)` of the page has `viewAppeared` in its `paused:`, or `pulseLive`, which contains it; asking only whether the music plays is not enough. It is more than battery: a Canvas drawn into a layer nobody shows
  waits for a free picture, and the main thread, which all Fourfolds and the Controller of a host share, waits with it (four turns a second). Proof: `FourfoldControllerUITests.testAPagePutAwayCostsNothing` leaves the page on every tab in turn, tells it that it is away, and reads the main thread's load.
- **The Controller's window, and two windows on one instance's scenes (FOURFOLD CONTROLLER steps 3 to 5, 2026-12-25).** Which two instances it shows:
  `FourfoldControllerState` (the Controller's audio unit owns it, so it is chosen, kept and saved with the window closed); the rules, names, frames and TIME's arithmetic
  are pure, in `Engine/ControllerModel.swift`. A side at work: `FourfoldControllerScenes` (one per side, the window owns it). It KEEPS NO COPY of a scene or a setting: the
  instance tells it that something may have moved (`FourfoldAudioUnit.watchScenes`) and it reads the instance as it draws, by the calls the page reads (`uiSceneTab`,
  `sceneQueued`, `uiSceneClock`, `scenesPaused`). The view is Fourfold's own `FourfoldScenesPanel`, the selector the KIT tab's `FourfoldDropDown`. Every touch is a call the
  page makes too: the three settings directly, and what leaves an undo step (a scene, a capture, ↶ and ↷) through `FourfoldRootView.ask`. A finger in ANY window holds REVERT, less those that only perform (`setSceneHeld(_:by:)`, weak: a window that is
  gone holds nothing). An open page is told of what another window does (`scenesMoved` → `sceneTick`), so both change in one frame. **With no Controller watching an instance,
  nobody is told anything.** Every reference from the Controller to an instance is weak: its host alone decides how long it lives. **And an instance is
  known by its saved ID, by its place in memory only while it is on the list: a host's next one is made just where the last one was (5 times in 5, `run.sh --instances`).**
  Proofs: `FourfoldControllerTests`, `run.sh --grids` (real units, byte for byte against the tab's own calls), `run.sh --history` (capture, undo and redo against the page's own, step for step), `controller-ui.sh` (real
  fingers on both windows), `run.sh --controller` (a picture).
- **Page size (PAGE HEIGHT, 2026-12-24).** ONE size: `fourfoldPageSizing(view:bottomInset:compactMode:)`
  (`Fourfold/UI/FourfoldPageSizing.swift`) gives the size class, the scale and the render size. The root view (`FourfoldRootView.body`) reads the
  view from a `GeometryReader` that IGNORES THE KEYBOARD and hands it to the page as `pageViewSize`; the page's own reader is not read for a size.
  The bottom margin's inset is `fourfoldPageBottomInset` (never more than UIKit measured). Anything with a text field goes OUTSIDE that reader
  (the preset browser), so only it moves for the keyboard. Hosting: `FourfoldHostEmbedding`. Proofs: `PageSizingTests`,
  `Scripts/fourfold-harness/page-height.sh` (simulator), `FourfoldPageHeightUITests`.
- **Page display.** Layout = `euclideousPageLayout(size:headerKind:)` (six boxes; floors listed, never
  shrunk) — never frame the page from screen/window size. Header = `euclideousHeaderLayout`. Lane strip
  (`LaneStripPainter.swift`, `euclideousStrip*`), riff arrows/rails (`RiffArrowPainter.swift`,
  `euclideousWalkTagPlan`), PULSE strike envelope (`euclideousPulse*`, level in settings), clarity
  look (`euclideousStripColumnLook`, `euclideousTabGlyph`). All decisions are pure functions; painters
  only paint.
- **Light mode (LIGHT MODE PASS 1, 2026-12-13).** Every colour is written as its DARK hex and goes through ONE switch,
  `Color.fourfoldThemed` (`UI/SharedUIHelpers.swift`); its light value is named in `fourfoldLightTable` (`Engine/FourfoldTheme.swift`:
  the `FourfoldStyle.Tone` tokens, lane ink, strip tones, riff map and stack ramp) or, failing that, its lightness mirror. A hex whose
  role differs from the table's reads a tone explicitly (`Color(tone:)`); a lane colour reads a role (`accent.lane(.wash, dark: 0.2)`);
  never `Color.white` / `Color.black` on the main page (`Color.fourfoldOverlay` / `fourfoldShade`). Never check the mode in a view, and
  never change a dark value. Switched by the settings sheet's APPEARANCE row (`FourfoldAppearanceAnchor`). Proofs: `LightModeTests`,
  `sh Scripts/fourfold-harness/appearance-captures.sh` + `appearance-compare.py` (dark before/after; the simulator is noisy — see the status log).
- **Unreadable sessions (KEEP UNREADABLE STATE, 2026-12-13).** A session `fullState`'s setter cannot decode is kept, never replaced by the empty
  document: `FourfoldAudioUnit.keepUnreadableState` holds the bytes (the getter writes them back while the document is untouched —
  `UnreadableStateHold.bytes(savingOver:)`), copies them to `Unreadable sessions` (`UnreadableStateStore`) and queues one message. **A write the page
  makes without the user (today only the restart-chain pin) must run inside `au.stabiliseDocument { }`**, or opening the page alone releases the hold.
  Proofs: `UnreadableStateTests`, `sh Scripts/fourfold-harness/unreadable-test.sh` (simulator, ≈2 min).
- **Settings sheet** (`EuclideousSettingsSheet.swift`): MIDI IN channel mask, ALL-NOTES-OFF policy,
  output channels, host-stop behaviour; preserved across preset loads. **Presets:** 63 factory presets (the 22 in `EuclideousPresets.all`, then the 41 in `Engine/EuclideousPresetsExtended.swift`; `EuclideousPresets.roster` is the AU's list, APPEND ONLY)
  via the page's PRESETS button.
- **Retired — fields still decode and round-trip, nothing reads them; code compiled but unmounted
  unless noted:** HOCKET (engine, displays and tests REMOVED 2026-12-11; only the `hocketRules` decode + `normalizeHocketAtLoad` strip remain) ·
  FX tab and its engine path (`euclideousFXResolved` is always empty) · out-transpose
  (`riff/notesOutTranspose`) · CARD BACKS interface, MIX ROWS panel, the old LANES/MIX sequencer tabs ·
  the CHORDS page, SOURCES panel and global source switches · FREEZE (`poolHold`), SUSTAIN, SLIP
  (`chordSlip`) · old LISTEN fields (migrated once by `migratedListen`/`migratedAnswer`) · riffs 2–4
  (`normalizeRiffsAtLoad`) · chord sets 3–4 (`normalizeChordSetsAtLoad`) · restart masks/`riffLock`
  (read only by migration) · `notesPlayAs`, `noteOctShifts`, `notesVelOffset` · the restart flash ·
  PENDULUM/DRUNK/RANDOM walks · emitter VEL (engine, tab, panel and tests REMOVED 2026-12-17; only the
  `euclideousEmitterVelocities` decode remains — it round-trips, nothing reads it; `EmitterVelocity`/`EmitterVelocitySet` in Models). Deleting the dead source is a DECIDE in `Docs/pending-tasks.md`.
- **Recurring bug class, worth knowing before touching playhead/indicator code:** a UI indicator
  reading a DIFFERENT clock/formula than the one the engine uses to decide what sounds. The fix is
  always the same: share ONE pure function between the draw code and the engine; never let a widget
  re-derive "what step is this."
- **Test coverage split:** the engine half (`Router.swift`, `Derivations.swift`, the pure `Engine/*`
  layout files) is thoroughly covered — trust a passing suite. The SwiftUI views have no unit-test
  reach; UI tests and device checks are the only verification for layout, gesture feel and legibility.
  Log what's unconfirmed in `Docs/euclideous-device-verification-debt.md`.
- **Session tape** (`Fourfold/Engine/SessionTape.swift`, `TapeStore.swift`): records every output
  message on a 960-tick clock; the render thread only appends (never allocates), the main thread drains.
  Bump the file magic if a recorded field's meaning changes. Run `--alloc` after touching it. A run of the
  transport lies on the tape at its host position plus whole BARS, so bar lines match (`TapeRecorder.placeRun`).
- **The reel** (spec `Docs/reel-loops.md`; every build of Fourfold since 2027-01-01, `euclideousReelVisible`; not the Minis): `SessionTape.loopContent` is the ONE answer to
  what is in a loop (rolls, playback and MIDI files all read it); `ReelLooper` counts it in and plays it;
  `ReelWire`, the last stop before the host, knows which keys the host has down and where its controllers stand;
  `ReelHearing` is the ONE rule for how much of the live engine is heard: the wire sends by it and `TapeRecorder`
  records by it, so the tape stands still under a loop; `reelTakeover` says where a loop takes over;
  `ReelPageModel` decides what the page asks for. FOLLOW is the same player on a longer loop, the session, begun at the
  window: `SessionTape.followContent` hands over the stretch ahead at every page turn, `reelPageStart` is the ONE rule for
  which page playback is on (player and page), `reelNextLine` for when a move takes effect. LOOP's own output is pinned
  (`testLoopPlaysWhatItPlayedBeforeFollow`, `testLoopAndItsFilesAreWhatTheyWereBeforeFollow`). What the page remembers
  is `PluginState.reelView` (view state: no undo, preset or scene; written without a rebuild), its start tied to
  `SessionTape.id`. What the status tile says (`ReelPageModel.status`) comes from the player's report. What the Router
  sends within a buffer is NOT in time order: the wire and the recorder go by the stamps (`stampedBefore`). An engine
  reset does not take the output from a reel.
  Proofs: `ReelLoopTests`, `ReelLoopContentTests`, `ReelLooperTests`, `ReelLoopHostTests` (through a real Kernel).
- **Undo/redo** (audit in `Docs/pending-tasks.md` "UNDO / REDO ADVERSARIAL AUDIT"): every recording
  funnel in `FourfoldRootView` compares before it records (a tripwire in `UndoAuditTests` checks);
  coalesce keys come from `gestureKey(…)`, never a fixed string; burst funnels use `m.checkpoint`;
  anything that moves history or replaces the document calls `historyMoved(clearStack:)`. Run
  `UndoAuditTests` + `FourfoldUITests/FourfoldUndoAuditTests` after touching undo.
- **Page wiring** is `Fourfold/Shared/FourfoldRootView.swift` — state in ONE `ObservableObject` on
  purpose (a big @State struct copied into 60 closures blew the extension's 1 MB main-thread stack).
  Keep new page leaves `AnyView`-returning functions; `Scripts/debug-frame-sizes.py` measures frames.
- **LANE HOLD COUNT (2027-01-02).** "8 of 16" over the settings under a strip that a finger holds, drags or pinches: `EuclideousPage.laneHoldCount` (a card's own lane; all four strips over the small window's card, the Minis' box and the Controller's
  card), on the same state that makes the strip grow (`singleTouchedLanes`, set by `euclidStripTouchHold` after 0.3 s), faded in 0.12 s later. What it says: `euclideousLaneHoldCount` only (the EUCLID tab's numbers; a follower's are its root's); its sizes and times:
  `EuclideousLaneHoldCountMetrics`. Proofs: `TapStepTests` (two), `FourfoldLaneHoldCountUITests`.
- **What takes the finger is never inside what grows under it** (2026-12-27). Before iPadOS 18 a UIKit pan goes deaf when a `.scaleEffect` round it changes during the touch. A lane's strip grows 7 % after 0.3 s, so `EuclidLaneBox` lays the bar's pad (`EuclidCometBar.gesturePad`) over the box after the scale. Proof: `HeldDragTests`,
  `FourfoldShortDragUITests.testTheLaneStripAfterARest` (on 17.5).
- **A KIT box is written by `EuclidLine.setSwapBox` alone** (PICK, its count, OFFSET, DELAY), and not when it shows that value already: an unset field and its default look the same but are two documents, and two documents are an undo step.
- **The app renders nothing while it is stopped** (IDLE RELEASE): two seconds after a stop `FourfoldEngine` stops the audio engine and lets the session go, so whatever the audio thread was asked for waits until the next PLAY. What has to happen at once goes through `renderStopped()`, one stopped buffer rendered on the main thread by the audio
  thread's own code (`renderBuffer`); ■ does (2026-12-26). It starts no hardware and makes no session active: other apps' sound isn't touched. Proof: `--return-test`, in `app-test.sh`.
  A drum previewed on the KIT tab does too (2026-12-27): `FourfoldAudioUnit.onKitPreview`, which only the app sets, → `FourfoldEngine.preview()`: one buffer that starts the note and, 0.12 s later, the run of buffers up to its end (`endPreview`; earlier when PLAY or the release comes first). That run has no gap: the kernel's silence net takes a note that ended in a gap for a stuck one. Inside the two seconds the audio thread plays it and the two seconds start again.
- **Ableton Link is compiled OUT until after release** (`#if FOURFOLD_LINK`). `sh Scripts/link-switch.sh
  on|off` toggles it; never commit the `on` state before release. Details in the archive. With Link enabled the ONE deciding
  function for the beat is `FourfoldTransportClock.follow` (+ `beginLink`), called from `FourfoldEngine.pumpLink`; session tempo
  mapping `FourfoldLinkTempo`, who holds audio/network `FourfoldLinkPresence`. Proofs: `FourfoldLinkClockTests`; with Link on
  locally, `--link-selftest` (`FourfoldLinkSelfTest.swift`) against a real second peer. Invariant: user actions write to the
  session, differences never do.

## Detail trimmed from the brief (2026-12-14) — the fuller wording of lines CLAUDE.md now gives in short

- **Outputs and parts:** five MIDI outputs — **All + A–D** (cable 0 = ALL, 1–4 = A–D; host-visible
  names `All`, `Out_A`…`Out_D`, `FourfoldPorts`). A note's identity is its **PART**
  (`bus = 2·lane + (notes ? 1 : 0)`, 0–7); each part has a 4-bit output mask
  (`riffOutMask`/`notesOutMask`, default = the lane's own output; the own-output mask is stored as nil).
  Per output a part opens one own-cable voice + one ALL voice on the OUTPUT's channel
  (`PluginState.busChannels`, 4 entries).
- (DRUM RATCH ON THE LANES: in a DRUM session the panel shows RATCH only while an output's ratchet is on, then until the next load — `euclideousPanelRatchShown`.)
- **Lower-right panel tabs:** MUTE (per-OUTPUT mute strips + emitter roll) · RATCH (per-output
  ratchet) · CC (per-output CC emitters) · SCENES (dev only). FX, MIX and the emitter VEL tab there are retired.
- **While iterating:** `sh Scripts/run-fourfold-quick.sh [fast|engine|stress|golden|layout|reel]`
  (default `fast` ≈1.5 min of tests plus the build; `layout` ≈5 s, `reel` ≈6 s), or only the reachable classes via
  `sh Scripts/run-fourfold-tests.sh -only-testing:FourfoldTests/<Class>`: engine/Router →
  `RouterTests`, `PortsStressTests`, `NoteRollTests`; layout → `PageLayoutTests`, `DerivationsTests`;
  a model field → `EffectiveParamsTests`, `SnapshotBuilderTests`.
- **Tests:** `sh Scripts/run-fourfold-tests.sh` (see "Pace"). Test membership is by file. Delete a test
  only when it exercises something the engine no longer has — read it by name first.
  **`PortsStressTests`** = seeded fuzz of the outputs (600 seeds + 600 with RAW gates): no stuck note, no
  orphan off, right channel per output, ALL = union of A–D, lane isolation, every note-on has a roll
  record. New engine features that emit should extend it, drawing from their OWN RNG stream so the
  pinned fingerprints stay put.
- **Other harness tools** (`Scripts/fourfold-harness/`): `--alloc` (Release only — Debug allocates
  through unspecialised generics and means nothing; `alloc-sites.py` resolves stacks) — run after any
  per-window/per-hit `Router`/`Derivations` change; `app-test.sh` (real app + MIDI self-test);
  `soak.sh [secs] [seed] [lose-offs]` (stuck-note soak; `SANITIZE=thread|address` for TSan/ASan);
  `screenshots.sh` (all iPads × orientations → `build/screens/`, for a person to look at);
  `ui-tests.sh` (`FourfoldTapTests`, `FourfoldAccessibilityTests` judged against
  `FourfoldAuditAllowList`, `FourfoldMonkeyTests`).
- **Release:** app + AU share `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` in `project.yml`;
  **run `sh Scripts/bump-build.sh` before every TestFlight/App Store upload**. Both bundles have a
  `PrivacyInfo.xcprivacy` — adding a required-reason API (file timestamps, disk space, …) means adding
  its category to BOTH. The app stores presets in `Documents/Presets` and reel exports in
  `Documents/Reel exports` (file sharing on); the extension uses Application Support.

## 8x8 State (frozen, ON HOLD)

**8x8 State** (for on-hold work only): Machine (never "preset"), Cell, Preset (= host fullState only),
Emitter (bus A–D). Display name "8x8 State"; code identity stays `MidiSpark`, bundle IDs
`com.paulbarrett.MidiSpark[.AU]`, component `aumi`/`MSpk`/`MSPK` — never change these.
Full rules in the archive.

**8x8 State (frozen)** — compile with `-scheme MidiSpark`; tests `-scheme MidiSparkTests -destination
'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData` (the pinned DerivedData path is
required — the default one serves stale bundles). Extension bundle ID must be prefixed by the app's.

### The SEQ tab and the scene picker (SEQ ferry 2, 2026-12-18; hidden in every build since 2026-12-24)
- **Owning files:** `Engine/SeqPanelLayout.swift` (the tab's ONE value `FourfoldSeqTabState`, frames, taps, words) · `UI/SeqPanelViews.swift` (paints; the picker reuses `FourfoldSceneSlotView`) · `Engine/FourfoldSeq.swift`
  (`fourfoldSeqApply` — the edits; `fourfoldSeqJumpTap` — the waiting jump) · `Engine/FourfoldScenes.swift` (`FourfoldScenePreview` — the picker's kept copy; director kinds `.preview` / `.restore`) · `FourfoldAudioUnit`
  (`uiSeqTab`, `seqJumpTap`, `previewTap`, `previewLeave`) · `FourfoldRootView.seqAction` (the page's one entry).
- **The deciding functions:** which box plays — still `FourfoldSeqWalk.at(bar:)` (the tab is handed the walk's own position; `fourfoldSeqProgress` only scales it). What is due — still `fourfoldSeqNeed` (now with the jump).
  What a save holds during a preview, and what leaving lands — `FourfoldScenePreview.restored`, read by `encodeDocument` and by the `.restore` landing.
- **Rules:** a preview is a real load into the document (the lanes show it) that is no undo step; the copy is taken at the first preview; SEQ loads are held while the copy exists; the page's history is put back when the preview
  is over. A box edit is one undo step; the run button and a jump are none.
- **Proofs:** `FourfoldSeqTabTests`, `run.sh --seq` (67 checks), `FourfoldScenesUITests` (`testTheSeqTabShowsAndEditsTheBoxes`, `testAJumpWaitsForTheBarLine`, `testThePickerPreviewsAndSets`).
- **After the review of 2026-12-19:** a landing written down ahead of the clock is "nothing due" (`fourfoldSeqNeed`); the picker's copy gives way to the sequence only when the walk has a box for the next bar
  line, and is kept until that box is in (`seqCanTakeOver`, `previewForSeq`); the page's undo history is never replaced after a preview — `fourfoldPreviewHistory` settles the steps recorded during it; a box
  edit's undo step is `FourfoldSceneStep.boxesOnly` (no scene boundary); a landing nobody holds is written down by `settleWithdrawn`.

### SEQ MODE: the row list, the inspector, per-row PLAY and outputs (2026-12-20; hidden in every build since 2026-12-24) — ferry `Docs/ferry-seq-mode.md`, findings `Docs/ferry-seq-mode-findings.md`
- **Owning files:** `Engine/FourfoldSeq.swift` (`FourfoldSeqPlay`, the part helpers), `Engine/SeqModeLayout.swift` (every frame, word and decision of the editor and of the SCENES grid in the riff panel's place),
  `UI/SeqModeViews.swift` (they only paint), `Engine/SeqPlayLayout.swift` + `UI/SeqPlayViews.swift` (the SEQ tab). SEQ v2's editor views and the SCENES tab's picker stay compiled and are not mounted.
- **The ONE write a row start makes:** `fourfoldSeqRowFields(box, scene:)` — the row's scene with its overrides laid over the lanes (the part's own flag and mask only). `stageScene` uses it for a `.seq` stage, so the values
  are in the same prepared snapshot as the scene; `commitScene` writes the same fields. Nothing new runs on the render thread.
- **The baseline:** `PluginState.fourfoldSeqBase` = the overrides the last row start wrote. It rides in `FourfoldSceneFields.seqBase` (never in a slot — `fourfoldCaptureScene` strips it, and applies D20's rule), so every load,
  the picker's kept copy and `withSceneFields` carry it. "Edited" (`fourfoldSceneDiffers`) and REVERT (`stageScene`, kind `.revert`) read `slot.baseline(base)`. A `FourfoldSceneStep` carries it for undo.
- **The inspector's tap:** `fourfoldSeqPartTapped(box, bank:, part:, output:)` — worked out against the row as it will play (`fourfoldSeqRowScene`, the FROM lane laid over), the value the inspector draws; a value
  equal to that scene's is stored as none → the page's `seqRowPlay` (one row-edit undo step) → `FourfoldAudioUnit.seqSetPlay`.
- **THE ONE WRITE of a loaded row's changes onto the lanes (review 2026-12-21):** `fourfoldSeqRowFollowed(&document, box:, wasPlay:, wasFrom:, starts:)` — the parts whose override changed, a lane whose FROM changed
  (loaded again whole), and the baseline part by part (`FourfoldSeqPlay.following`; never the whole row's overrides: a capture may have dropped some). Its four callers: `seqSetPlay` on the playing row (`seqRowLive`)
  and on the row standing at the host's place while stopped (`seqStoppedBox`), in the same document edit as the rows; `seqRowCaughtUp` just after a row's line; `seqRowFollow` in the tick, when an undo or a redo
  changed the loaded row (its own record of the rows, `seqFollowSeen`; a changed SCENE marks the row to load again). Do not write a row's switches to the lanes anywhere else.
- **SEQ mode on the page:** `seqModeOpen` (`EuclideousPage`) — the editor's one page-level `open` flag. While true the riff panel's leaf is `seqSceneGrid`, its chance overlay and second indicator layer are unmounted, and
  the bottom-right panel stays on SEQ; a change of that tab closes the editor. What a grid tap does: `fourfoldSeqGridTap`. What acts: `fourfoldSeqModeCan`.
- **FROM (the smaller version):** `FourfoldSeqFrom` on the row. THE one composition of a row's load, the baseline and REVERT is `FourfoldSceneFields.baseline(play, from:, bank:)` (the scene, the source slot's lane
  over it, the overrides over that); `fourfoldSeqRowScene` is the same without the overrides ("the scene's own value" for a row). `PluginState.fourfoldSeqBaseFrom` rides beside `fourfoldSeqBase`. Choosing: the page's
  `choosingFrom` (a lane) → `fourfoldSeqGridTap` → `previewTap(slot, from:)`, whose landing is composed by `previewComposed` and keeps the row's own scene active.
- **Test host:** its checks run inside one main-queue block, so `scheduleRebuild`'s publish never gets its turn there — a check that must HEAR a document edit calls `publishNowForTests()`.
- **Test host, the lanes:** a lane edit reaches the render thread in the composed chain, so `publishNowForTests()` composes it first.
- **Proofs:** `FourfoldSeqModeTests` (20), `FourfoldSeqModeLayoutTests` (6), `run.sh --seq` (173 checks; the SEQ MODE ones follow "SEQ MODE §5", the review's follow "Review 2026-12-21"), `FourfoldScenesUITests` (21).

### SEQ v2: the editor, the playing tab and takes (2026-12-19; hidden in every build since 2026-12-24) — contract `Docs/ferry-seq-v2-consolidated.md`
- **Slice 1, the engine (no surface yet).** Owning files: `Engine/FourfoldSeq.swift` (bars 1–64; `FourfoldSeqJumpWhen`; `FourfoldSeqWalk.passEnd` / `.moved`; `fourfoldSeqEndLine`; `fourfoldSeqSkipTarget`;
  `FourfoldSeqMove` and `fourfoldSeqMoved`; the bars helpers) · `FourfoldAudioUnit` (the one command set: `seqSetOn(_:from:)`, `seqSetHold`, `seqJumpTap`, `seqSkip`, `seqPlayFrom`, `seqSetJumpWhen`, `seqMove`).
- **The deciding functions:** where an END jump or HOLD lands — `fourfoldSeqEndLine` (the playing row's pass end; too late for it, the end of the row that then begins). What is due — still `fourfoldSeqNeed`;
  it is handed whichever of the hand's jump and HOLD's standing jump is due on the next bar line (the hand's wins a shared line). Where rows go in an insert or remove — `FourfoldSeqMove.map`.
- **Rules:** HOLD is a standing jump back to the playing row, made again each tick and left alone once inside the margin of its line. An END jump's line is made again each tick from the walk, so it follows an
  edit to its row. An insert or remove (and the undo of either, `FourfoldSceneStep.seqMove`) goes through `seqMove`, which renumbers the walk, the landed row, the jump and HOLD in the same turn — never through
  `FourfoldSeqWalk.edited`, which keeps the playing row by its number. The first load after `seqSetOn(true)` is logged as a load with `seqSwitch = false` in its marker (D15). A step with `seqSwitch` puts the
  switch back; when the switch comes on through the document (undo, redo) the audio unit starts row 1 on the next bar line (`seqOffSeen`), never mid-bar.
- **Proofs:** `FourfoldSeqV2Tests` (9), `FourfoldSeqTests` (the stored walk against stepping, bars 1–64), `run.sh --seq` (106 checks; the 27 new ones are headed "SEQ v2").
- **Slice 2, takes.** Owning files: `Engine/FourfoldSeqTake.swift` (`FourfoldSeqTake` — the take's rows; `FourfoldSeqRecState` — what the page reads back) · `Engine/FourfoldScenes.swift` (director kind `.rec` and
  `recStart`: a take's first line waits as a tap does; `.take`: how a finished take is logged) · `FourfoldAudioUnit` (`seqRecArm`, `seqRecEnd`, `recTick`, `recLanded`).
- **The deciding functions:** what a take holds — `FourfoldSeqTake.landed` / `.begin`; what is shown while it runs and what is written when it ends — `FourfoldSeqTake.shown(bar:)` and `.written(bar:)`, the same rows
  (the row being written runs to the end of the bar the take ends in, which is the bar line where playback starts).
- **Rules:** the take lives in the audio unit and is written once (D2); the saved switch is not written while armed (the sequence is held as in a pause). A landing made while armed is staged with `rowStart`
  (counts from its own line; chords restart under RESTART). The take's first line is its own landing kind, no undo step; with uncaptured edits or no active scene none is staged (D13). `recLanded` is called from
  both places a landing is written down (`.commit` and `settleWithdrawn`). A stop, loop, seek or mode ends the take from `recTick` / `setScenePaused`; a whole-document load discards it (`resetSceneRuntime`).
  The finished take is logged as `.take` with a boxes-only marker carrying the switch, so the page records its one undo step whenever it next looks.
- **Proofs:** `FourfoldSeqV2Tests` (14: the take's rows, its first line, full, the director's `recStart`, the log), `run.sh --seq` (134 checks; the 28 take checks follow "SEQ v2 §1.8").
- **Slice 3, the SEQ tab for playing, and REC on SCENES.** Owning files: `Engine/SeqPlayLayout.swift` (`FourfoldSeqPlayLayout` — every frame from the tab body's size; what the tiles and pads show; what acts;
  the words) · `UI/SeqPlayViews.swift` (`FourfoldSeqPlayPanel`, `FourfoldRecButton` — paint only) · `Engine/ScenesPanelLayout.swift` (the settings row with REC; `fourfoldSceneThumbLaneMarks`, one lane's
  rows at any width) · `FourfoldAudioUnit.uiSeqTab` (`hostPlaying`, `first`, `standing`, `nextRow`; a sequence about to start shows its first row as a waiting jump) · `FourfoldRootView.seqAction` (still the
  page's one entry). Ferry 2's box grid (`FourfoldSeqPanel`, `FourfoldSeqLayout`) stays compiled and is not mounted; the new views reuse its slot-map and bars frames.
- **The deciding functions:** `fourfoldSeqNowShown`, `fourfoldSeqNextShown` (a waiting jump, then the playing row under HOLD or LOOP, then the walk's next), `fourfoldSeqPadLook`, `fourfoldSeqPlayCan` (what acts:
  a control that would do nothing is dimmed), `fourfoldSeqShowsBuild`. The bar count and the progress bar read the walk's own position through `fourfoldSeqBarsLeft` / `fourfoldSeqPassProgress`; a take's row
  shows `FourfoldSeqTake.shown`, the same rows it will write.
- **Proofs:** `FourfoldSeqPlayTests` (7: frames at every FULL size, the settings row with REC, the next tile's order, what shows and acts, the bar count, one lane's rows, the words); `FourfoldScenesUITests`
  (12: `testBuildPlaysTheScenesInTurn`, `testThePlayingTab`, `testAPadJumpWaitsForTheBarLine`, `testATakeFromTheScenesTab`, `testPortraitSeqShots` are new).
- **Slice 4, the editor and the picker bar.** Owning files: `Engine/SeqEditorLayout.swift` (`FourfoldSeqEditorState` — open, the selected row, NEXT's pick mode; `FourfoldSeqEditorLayout` — every frame from
  the size it is given; `FourfoldSeqRibbon`; the tap reducer; what acts; the picker's look; the words) · `UI/SeqEditorViews.swift` (`FourfoldSeqEditor`, `FourfoldScenePickerBar`, `FourfoldScenePulse` —
  paint only) · `UI/ScenesPanelViews.swift` (the tab as a picker) · `EuclideousPage` (mounted over the lane cards' block beside HARMONY, FULL layout only) · `FourfoldRootView` (`m.seqEditor`; `seqAction`
  is still the one entry).
- **The deciding functions:** a tap on a row — `fourfoldSeqEditorRowTap`; what acts — `fourfoldSeqEditorCan`; when SCENES is a picker — `fourfoldScenePickerLook` (the editor open, a row selected, REC not
  armed); the ribbon's widths — `FourfoldSeqRibbon.blocks`.
- **Rules:** the editor's state lives in the page model, not in the overlay, so a second surface can show the same selection. The audio unit's picker flag is open exactly while a row is selected: the page
  opens it on select, says so each tick, re-opens it if the audio unit closed it, and leaves it otherwise (`sceneTick`). A set keeps the picker open and moves the selection on
  (`previewLeave(keepPicker:)`). Undo waits only while a preview shows or REC is armed — no longer whenever the picker is open. A held run of minus or plus is one undo run (`seqBarsRun` keys it).
  Review 2026-12-20: `seqHandStart` (D15) is cleared by `seqHistoryApplied()` when the page undoes or redoes a step that carries the switch, and set by `seqHandStarted()` for BUILD; `seqHistoryStart`
  marks a switch that came on by undo or redo (a step only when edits would be lost). A hand start over a waiting picker copy logs `.restore` then `.load` from the COPY. What REC and a long press may do
  while a preview is about: `fourfoldSeqRecCan`, `fourfoldSceneCaptureHeld`. The row line's dim: `FourfoldSeqEditorDim`. `FourfoldScenePulse` must keep ONE structure (an `if` there drops touches).
  Arming REC opens the editor (`seqRecToggle`, only on the step from not armed to armed). Opening the editor closes the other overlays and shows SCENES; closing it shows SEQ unless REC is armed; random mode, lock mode, Compact, a lane-tab tap and any other overlay close it.
- **Proofs:** `FourfoldSeqEditorTests` (6: frames at every FULL size, the ribbon for 300 random sequences, taps, what acts, when SCENES is a picker, the words); `FourfoldScenesUITests` (16:
  `testTheEditorEditsTheRows`, `testThePickerPreviewsAndSets`, `testPlayFromHereAndATakeWithTheEditorOpen`, `testInsertingAboveThePlayingRowAndUndoingIt` are new).
- **Slice 5, VoiceOver.** Every word is in the layout files (`FourfoldSeqPlayAX`, `FourfoldSeqEditorAX`); the views only attach them. The now tile's four lane quarters are their own elements over the tile
  (`seq.lane.n`: "Lane n", "sounding" or "muted"). The app tests read these labels and values, so they are the proof of the wiring.

## GATE MODES — ABS | REL and OFF (2026-12-22, branch `feature/gate-modes`)
- **Model:** per part `…GateMode` (nil = AS SAVED: the stops and the built engine path, kept for good), two pairs, `…VelOff`; one table, `EuclideousGateModeKeys` (Derivations). A mode is written only by `stampNewSessionGates()` (fresh instance, NEW row) and by the switch.
- **Engine:** ABS and REL notes live in voice slots 256…511 and end after the window's strikes (`drainModeVoices`); `takePitch` hands a repeated pitch over. The ONE gap is `euclideousPartGap` over `EuclideousDueScan` (the rolls use it through `euclideousDisplayPartGap`); the ONE OFF decision is `Router.partOff` (the page mirrors it as `partIsOff` on the same walk columns). `predictRepeat` places SAME-NOTE GAP by pitch.
- **ABS ↔ REL** converts the pair in use (`euclideousGateSetMode` / `euclideousGateModeConverted`, ferry Addendum F); an edit clears the other pair. The page's tempo is `euclideousPageTempo` (the engine reports 0 until its first render).
- **Tabs:** `EuclideousPairScale` maps every slider that has an OFF zone; `euclideousGateModeLayout` places the switch.
- **Proofs:** `GateModesAsSavedTests` (pins from unmodified main in `Scripts/fourfold-harness/as-saved/` — never edit one), `GateModesModelTests`, `GateModesRouterTests`, `GateModesTabTests`, golden unchanged, `--alloc` GATE MODES documents.

## CC PARTS — a slot follows a part, and reads its walks (2026-12-29, branch `feature/cc-parts`; ferry `Docs/ferry-cc-parts.md`, findings `Docs/cc-parts-findings.md`)
- **Model:** two Optional fields on `EmitterCC`, `part` (FIRST | SECOND) and `walkValue` (VEL | GATE); nil writes no key. A slot that stores either is a NEW-ORDER slot (`isNewOrder`, `EmitterCCCfg.newOrder`); one that stores neither runs the built code at the built site, untouched (`CCPartsAsSavedTests`: pins from unmodified main in `Scripts/fourfold-harness/as-saved-cc/`, never edit one). `valueMode` has no new case: VEL and GATE are stored as HITS, STACK-as-a-value as RIFF, so the released version opens the session. The ONE reading of what a slot's value is: `euclideousCCValueKind`.
- **A part's hits:** the lane's hit (RIFF, DRUM); `euclideousCCStackDue` (`euclideousNotesStepChosen` + FIRST's `euclideousNotesPassIsUsed`); `euclideousCCKitDue` (`euclideousDrumPartsDue`, and none with SWAP | LAYER off). Its time to the next: `euclideousPartGap` (which also names the due step's tick), cut to one pass for a second part (`euclideousCCPartGap`). Its levels: the notes' own walk reads (`Router.ccWalkLevel` on `euclideousMelWalkRank` / `euclideousDrumWalkRanks` / `euclideousGateLevel`, lifted out of the velocity functions; on the page `EuclideousCCLane.level`).
- **Engine:** `ccNewOrderHits` in the lane's tick (called at the built CC site for hit ticks and kit notes on rests, and before the hit block for a GAP step) → `ccPartHit` (the note's time: FEEL and NUDGE in; a hit whose note is deferred waits in `ccPending` and is taken by `ccDrainPending` beside the echo drain) → `ccOnHit(part: true)`. `ccValue` / `ccTo` are the one place a recorded hit becomes a value, for both orders.
- **The CC goes first:** `CCFirstStage` (`Emission.swift`). While a new-order slot is on, `Router.process` sends the window through it; a hit's group (the end of its shape, then its value) is moved ahead of the note-ons staged before it for its sample and its output. Nothing else moves, and no slot of the old order is ever staged ahead. Declared first in `process`, so it is handed on after every other `defer`.
- **Stopped preview (§5):** one word, `Kernel.setEuclideousCCPreview` → `process(euclideousCCPreviewWord:)`, the kit audition's road; 10 ms apart, the last value always.
- **The page:** every frame and word is pure (`Engine/CCRows.swift`: `euclideousCCHeaderLayout`, `euclideousCCPartPicker`, `euclideousCCValueChoices`, `euclideousCCCellSplit(word:)`, the AX strings). EVERY slot's trace is the bar that is playing, the first while stopped (amendment 1, `Docs/ferry-cc-parts-amendment-1.md`): `EuclideousCCBarClock` → `ccPartTrace` → the ONE function `euclideousCCSlotTrace` (`EmitterCCTrace.swift`: a slot of the old order reads its lane's hits at the step's own time, a new-order one its part's at their note's) → `euclideousCCPartHits` → `emitterCCPartTrace`. The trace's still part (`CCTraceStill`, compared by value) is drawn when it changes; only the playhead every frame. The picker's bars are `EuclideousCCTileBars` (worked out once a pass).
- **Amendment 1 (2026-12-29):** a narrow page (`euclideousCCPageLayout(box:drum:)`): the header on two lines where one doesn't hold it (`euclideousCCHeaderLayout`, under 332 wide), VALUE in two rows where a word doesn't fit its segment (`euclideousCCValueRows`), a control's name and value above it where a slider's bar would be under 40 (`euclideousCCControlsStacked`); their height comes from the trace (52 to 70). A page none of the three touches is as built. **A KIT slot inside a drum fill** fires only on the fill's slots that play a KIT-side pool drum (`euclideousCCFillSlotIsKit`, the strike's own `euclideousFillPoolPick`) and on a KIT-side LAND; the time to its next hit is `euclideousCCKitGap` on a lane with fills (`euclideousPartGap`, which serves the notes' lengths and takes every hit of a fill, is not changed). The rank lines' light value is written out (`EuclideousCCPartsMetrics.lineLight`). The stopped preview's pacing is `EuclideousCCPreviewPacer`.
- **The graph on the grid (Paul 2026-12-29/30, "A, please"):** on the page on its side, where the grid panel is right above the lower panel at its width, the open page's graph draws its bar across the grid's eight columns (RIFF's, VEL's and GATE's are the same ones): `euclideousCCGridColumns(panel:)` → `euclideousCCPageLayout(box:drum:columns:)` moves the graph's tile alone (its bar is the tile less `EuclideousCCPartsMetrics.traceInset`, which the view's own inset reads). `sequencerPanel` gives the columns only there (`showTabRow && !portrait`); on end, in Compact, in a Mini and in a Controller the page is as built. Drawing only. Proofs: `CCPartsPageTests.testTheGraphsBarSpansTheGridsEightColumnsOnThePageOnItsSide`, `FourfoldUndoAuditTests.testCCGraphOnTheGrid_Picture`.
- **Proofs:** `CCPartsAsSavedTests` (test 1), `CCPartsModelTests` (the pure functions against the engine's own notes), `CCPartsRouterTests` (the engine's stream against the pure functions; the order; the preview; the stress), `CCPartsPageTests` (frames at every layout), `FourfoldUndoAuditTests.testCCParts_…` (the picker on the real page), alloc audit "CC PARTS MELODIC" / "CC PARTS DRUM", and the released sources' own run of a session saved here (status log).
## FOURFOLD MINIS: Mini Melodic and Mini Drums (2026-12-27) — ferry `Docs/ferry-minis.md`, findings `Docs/minis-findings.md` (the first Mini's: `Docs/ferry-mini-melodic.md`)
- **One set of sources, three products.** Each Mini's app and extension compile Fourfold's own folders with `FOURFOLD_MINI_MELODIC` or `FOURFOLD_MINI_DRUMS`, which `FourfoldProduct.current` alone reads (`Engine/FourfoldProduct.swift`). What a product hides comes from its `features`; hidden, never deleted. **So a new lane tab, panel tab, settings row or factory preset of Fourfold's is in a Mini too unless it asks `FourfoldFeatures`;** a new header button or page is not (theirs is `phoneHeader`). `Fourfold/Controller` is compiled in because one principal class serves all, but a Mini's `Info.plist` lists one plug-in and its instances join no list (`hasController`). **The sound engine never reads the product.**
- **Documents:** `fourfoldOpens` is the one question every road asks (a user preset, a host session, the host's menu, the app's session file): each Mini opens its own mode. `fourfoldTakeIn` is what a Mini changes in memory as it opens one (every lane on chord grid 1, locks off, REVERT and SEQ off): no undo step, and the host gets its own bytes back until something is edited (`shown` in `FourfoldAudioUnit`). Everything else hidden plays and saves back as in Fourfold. A Mini has no MIDI input: its render block is given no events, and its app opens no port.
- **The page** is the size class PHONE at every size (`fourfoldPageSizing`; Fourfold never gets it). The ONE layout function is `euclideousPhoneLayout(_ room:)` (`Engine/PhoneLayout.swift`): the shape (UPRIGHT, SIDE, STRIP), the scale and every frame; `EuclideousPage.phoneBody` draws them, and the app's transport row lies over the page from the same layout (`FourfoldAppView.phoneWindow`). The grids are laid out for a panel larger than their frame and moved (`euclideousPhoneGridPanel`). A lane tab's own layout function takes `grow:` (Minis only): height the tab doesn't need goes to its rows.
- **CHORDS and the key panel** are HARMONY's own data, setters and looks (`HarmonyPage(phone:)`), with frames of their own (`euclideousPhoneChords`, `euclideousPhoneKeyLayout`). A tap writes a row's plain chord (`euclideousPhoneSetChord`).
- **The box's state** is `EuclideousPhoneBox` (a grid, a lane's tab, or the key over either), view state only. The lane tab is the page's shared `pageTab`.
- **Big rooms (Paul 2026-12-30, in place of the Minis ferry's 3.8).** A room past the largest iPhone's (UPRIGHT 612 × 860, SIDE 1218 × 420: `euclideousPhoneFullSize`) has the page of that room, drawn larger: the ONE function is `euclideousPhoneScale` (the scale and the room in the page's points; `euclideousPhoneZoom` is the part above 1). It makes the page fill the room's width or its height, whichever asks for more, and never leaves the room under the shape's smallest size; both layout functions lay out in no more than the full height and centre in the rest. So no iPhone room changes, and the box is never stretched (it went to 600). A room a little wider than tall is UPRIGHT where that covers more of it (`euclideousPhoneCover`); STRIP is never enlarged. The page raises `displayScale` by the same factor so that its canvases are painted at the pixels they are shown at (`EuclideousPage`, beside its `scaleEffect`; Fourfold's page is never above 1). Proofs: `PhoneLayoutTests.testBigRooms` and both `testNoSizeBreaksAnything` sweeps; pictures with `FOURFOLD_MINI_ARGS="--as-plug-in --window-size=834x1100"` on an iPad simulator (`FourfoldMiniCaptureTests`, any part).
- **Pages:** settings and LOAD are Fourfold's views told that they are in a Mini, in `EuclideousPhoneLayout.page`. LOAD is mounted outside the page, by the reader that still sees the keyboard (`FourfoldRootView.phonePresets`). It lists only the presets the Mini opens (`listPresets`, read off the main thread); SAVE still asks before it writes over the name of a hidden one. A refused session or preset says where it does open (`UnreadableStateNotice`, `drum`, `mixed`).
- **The key button** always shows the playing chord (`euclideousPhoneKeyFit`): one line where the slot holds the longest key beside the longest chord name, else the key small over the chord. Which of the two depends on the slot alone. The app's transport row has no Bluetooth button.
- **A factory preset is listed only if a Mini's controls reach everything it uses** (`notInAMini`; `testAListedPresetUsesNothingAMiniCantReach` fails on a new one that doesn't). Sessions and preset files with such settings still open and play them.
- **VoiceOver's order** is set by three `accessibilitySortPriority` values: the app's transport row 3, the header 2, 1 inside the lanes and the box. The app writes the real order (`FourfoldUndoProbeHost.writeReadingOrder`, debug builds; `testVoiceOver` reads it).
- **The Minis' split (MINI SPLIT, 2026-12-31; Mini Drums 2027-01-01).** `FourfoldFeatures.split`. The tabs are `EuclideousPhoneTab.list(_:)`: Mini Melodic's six, Mini Drums' seven; `resets` and `fill` turn those two off (the engine plays them as saved). Every test of "is this half on" is `euclideousPartPlayIsOn`, which knows a drum lane. In a short box Mini Drums asks `euclideousPhoneEuclidSideways`, `euclideousPhonePoolCellShort` and `euclideousPhoneTiltEnds`. Frames: `euclideousPhoneSplitLayout` (every shape; `EuclideousPhoneSplitMetrics`), the tab bar `euclideousPhoneSplitTabs` (at the top: over the lanes in UPRIGHT, over the box in SIDE and STRIP). What the page shows, and every tap's result: `EuclideousPhoneSplit` (tab, chosen lane, open, key; view state). `splitBody` draws it; `splitSync` sends `pageTab`, `riffPanelTab` and `sequencerTab` after it, since the lane bodies and the grids are the page's own views. An open lane's frames: `euclideousSplitRiffLayout`, `euclideousPlayAsRowsSplitLayout`, `euclideousVelTabV2Layout(split:)`. The grid picks out the open lane by `EuclideousOpenLaneMarks` (`gridOpenLane`; nil in Fourfold). **One fill in the Minis:** `FourfoldFeatures.secondFill`; `fourfoldTakeIn` clears `fill2`; `euclideousFillTabOneLayout`. **A fill on the strips:** `Engine/FillStrip.swift` (`euclideousFillStripBars` predicts a bar's turns from the engine's own functions, `euclideousFillStripHits` picks what each step shows at a beat), handed to the painter as `EuclideousStripPlan.fillAt`. Proofs: `MiniSplitLayoutTests`, `MiniSplitOneFillTests`, `FillStripTests` (every turn against a real Router), `testTheSplit`, `mini-tests.sh pictures` with `PART=split`, `run.sh --mini` (its "second fill" documents).
- **Grids over the lanes (Paul 2026-12-30; in no product since the split, 2027-01-01; code and tests kept).** On RIFF, STACK, VELOCITY and GATE a lane's tab can put its grid over the lanes: `EuclideousPhoneOver` (which grid, which panel tab, which half) and `EuclideousPhoneBox.over` with its rules (`setOver`, `tapOver`, `overShown(tab:)`: another lane's button leaves it; a grid bar button, the key and the chords, and any other tab take it away; `phoneBody` also clears it when `pageTab` changes). The frame is `EuclideousPhoneLayout.overPanel` (from the end of the edit buttons' touch to the strips' far edge), and what is drawn there is the grid panel's own view (`phoneGridPanel`, the same call as the box's grids; `phoneSetOver` sends `riffPanelTab` to it), so a touch is an edit. VELOCITY and GATE have one half alone: `EuclideousVelGatePanelLayout.only` / `halves` (a Mini's layout only; Fourfold's panel ignores `only`). Under the block a strip draws its ground and its edit button and nothing else. The controls: `riffTileGrid` (the riff tile's picture; the rest of the tile is still the source picker), `stackGridButton` (frame: `euclideousPhoneStackGridButton`), and `velGridButton`'s tap, which sets the grid by whether the tap left a walk open. Proofs: `MiniGridOverLanesTests`, `FourfoldMiniUITests.testTheGridOverTheLanes`, pictures by `mini-tests.sh pictures <dir>` with `PART=over`. **Mini Drums too** ("Same in mini drums, please", the same day): what has it is `FourfoldFeatures.gridsOverLanes` (both Minis; `EuclideousPhoneBox.overs`, the page's `phoneOvers`), no longer the grid bar. Its tabs are KIT (`.stack`, read "Kit grid"), VELOCITY and GATE; KIT's button is `stackGridButton(drum:)` at `EuclideousKitCardLayout.gridButton` (`euclideousPhoneKitGridButton`, the end of the switch's row; `euclideousKitCardLayout(gridButton:)` narrows the switch, a Mini Drums layout only). `overPanel` asks the page's own strip parts, so in a TALL strip it begins after the leading column and the strip draws that column alone under it (`compactStripLead`: PLAY DRUM over the edit button). Its page has no grid bar: the lit lane's own button goes back to the grids (`tapEdit`) and clears it. Proofs: the Mini Drums tests of `MiniGridOverLanesTests`, `FourfoldMiniUITests.testTheGridOverTheLanesInMiniDrums` (`PRODUCT=drums`), pictures with `PRODUCT=drums PART=over`.
- **Proofs:** `FourfoldProductTests`, `PhoneLayoutTests` (macOS); `run.sh --mini [--as=…]`, `--mini-presets` and `mini-golden.sh` (what each Mini plays, refuses and saves, against Fourfold); `mini-tests.sh` (the apps in a simulator; `shapes` for the pictures; `PRODUCT=drums`, `SHAPE=side`); `mini-host.sh` (the real extension in a small host; `PRODUCT=FourfoldMiniDrums`; with `PRODUCT=Fourfold` Fourfold's own); `notice-test.sh`; `reference-captures.sh` + `reference-compare.py` (Fourfold's own pictures, before and after).
