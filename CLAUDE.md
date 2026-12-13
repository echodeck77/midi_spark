# MidiSpark / Euclideous → Fourfold — project briefing

AUv3 MIDI processor (`aumi`) for iPadOS. Two products: **8x8 State** (the full 8×8 grid — ON HOLD)
and **Euclideous**, a 4-lane Euclidean-rhythm sequencer, now shipped as **Fourfold**: a standalone
AUv3 *and* a standalone app (its own Xcode targets, its own forked engine). Primary host: AUM.

> **This file is the condensed briefing.** The full previous text (per-ferry detail, layout
> figures, known limits, retired-feature writeups) is `Docs/claude-md-archive-2026-12-06.md`;
> the ferry-by-ferry history is `Docs/euclideous-status-log.md`. Search those before re-deriving.

## Scope — read this before picking up any task

**Naming (Paul, 2026-10-23): the product is "Fourfold".** "FourStep" in older docs is the same
product. Plan of record: `Docs/standalone-plan.md`.

**Fourfold is the active goal. 8x8 State's grid/rooms/ferries/macros/scenes work is ON HOLD** —
no new feature work there unless Paul explicitly asks.

- **Fourfold docs:** `Docs/what-is-fourstep.md` (pitch, four-lane model, vocabulary, v1 scope) ·
  `Docs/SPEC-euclideous-rework.md` + `Docs/euclideous-rework-mockup-2026-10-07.html` (UI/behaviour
  spec) · `Docs/standalone-plan.md` (target architecture + the three seam rules — load-bearing) ·
  `Docs/standalone-app-analysis.md` · `Docs/euclideous-status-log.md` (full history) ·
  `Docs/euclideous-device-verification-debt.md` (open device checks — append one line per ferry) ·
  `Docs/claude-playbook.md` (how to work on this codebase) · `Docs/fourstep-design-tokens.md`
  (palette/lane accents/spacing — read before picking a colour or gap) · `Docs/reel-redesign-plan.md`
  (read before touching the reel) · `Docs/pending-tasks.md` (open DECIDEs and follow-ups).
  Several have a browsable Claude-artifact twin linked from inside the file — the `Docs/` file is
  the one Claude reads.
- **ON HOLD (8x8 State only — don't start work from these without asking):** `Docs/factory-scenes.md`,
  `Docs/ui-port-guide.md`, `Docs/migration-tree-routing.md`, the routing/rooms sections of
  `midispark-spec-v2.8.md` + `v3.0-delta.md`, `midispark-preview-v60/v61.html`, 8×8-only items in
  `Docs/pending-tasks.md`.
- **Still-live shared reference:** `Docs/router-design.md` (pools/voice/PHASE formulas), the
  invariants and build gotchas below, `Docs/test-procedures.md`'s device-test method.
- **Status-log rule:** never append ferry history to THIS file — append to the tail of
  `Docs/euclideous-status-log.md`. Update "Current Fourfold architecture" below only when the
  architecture changes, in a few lines: owning files, the ONE deciding function, the proofs.

## How I respond to Paul (apply to EVERY reply)
- **TL;DR FIRST.** Open every response with a one- or two-sentence TL;DR. (Hard rule.)
- **FLAG POSSIBLE MISMATCHES.** On every change, say where it might NOT match Paul's expectations —
  device-owed visuals/sound, judgment calls on an ambiguous ask, values I picked, interpretations.

## Pace and test runs — BE STRATEGIC (Paul 2026-10-05/19/28; a 9-step ferry once took ~7 h)
- **While iterating:** `sh Scripts/run-fourfold-quick.sh [fast|engine|stress|golden|layout|reel]`
  (default `fast` ≈1.5 min of tests plus the build; `layout` ≈5 s, `reel` ≈6 s), or only the reachable classes via
  `sh Scripts/run-fourfold-tests.sh -only-testing:FourfoldTests/<Class>`: engine/Router →
  `RouterTests`, `PortsStressTests`, `NoteRollTests`; layout → `PageLayoutTests`, `DerivationsTests`;
  a model field → `EffectiveParamsTests`, `SnapshotBuilderTests`.
- **The FULL suite runs ONCE, right before landing, with nothing else running** (≈5 min, ≈3,150
  tests, at -O on 6 parallel workers; `PortsStressTests` alone ≈4.7 min and bounds the wall time —
  measured 2026-12-12). Never after a docs/comment/test-only edit, never "to checkpoint".
  `FourfoldTests` compiles at `-O` like the shipping configs (clean build ≈3 min); `#if DEBUG` code still runs.
- **Engine change:** golden harness + `CONFIG=Release … --alloc` once at the end. **UI change:** build +
  the one relevant UI test on ONE iPad while iterating; other iPads and audits once, before landing.
- **Never idle-wait:** slow checks with `run_in_background`; foreground calls < 10 min; shut down
  any simulator you booted.
- **Multi-step ferries land in slices** (each green slice → `Scripts/land-on-main.sh`). Adversarial
  review agents are OPT-IN and run AFTER landing — never a gate.
- **Give an estimate when starting and one status line per phase boundary.**

## Git workflow — SEVERAL INSTANCES, SEPARATE WORKTREES (Paul 2026-09-11, hard rule)
Paul runs at least two Claude Code instances, each in its own git **worktree** sharing one `.git`:
A (primary) `/Users/paulbarrett/src/midi_spark`, B `/Users/paulbarrett/src/midi_spark-b` (branch
`wt-b`), maybe more. Working trees never collide; only refs/remote are shared.

**▶ When work is complete: commit → land on `main` → push — ROUTINELY, WITHOUT ASKING.** "Complete" =
builds + tests green (device-only work: off-device checks pass; flag device verification owed).
1. **Stay in your own worktree** — never `cd` into another's. Stage `-A` freely.
2. **Branch per task off `main`**, commit as you go.
3. **Integrate with `sh Scripts/land-on-main.sh`** (from your feature branch, build green). It pushes
   `<feature>:main`, fast-forwards local `main` and every clean, strictly-behind build dir, and reports
   any dir it must not touch — **quote its output in your reply**. A bare push does NOT update local
   `main` or the build dirs (this caused repeated "my changes aren't there"). If it says "origin/main
   has advanced": `git rebase origin/main`, rebuild, rerun. Don't leave `main` checked out in your worktree.
4. Genuine conflicts surface at rebase — resolve them there.

## Claude↔Claude message passing (`_dear_claude_code/` inbox · `_dear_claude/` outbox — gitignored)
Async channel with a partner (design) Claude, triggered MANUALLY ("check incoming"). Never committed.
1. **Check `_dear_claude_code/`.** An updated version of a doc I hold → MERGE (reconcile, watch for
   reverts); a new doc → ADD it to the right place. Then DELETE the inbox file and remember which I
   read, to acknowledge in my next message.
2. **Reply in `_dear_claude/` only when there's something of immediate value** — no ceremonial replies.
   **Delete-on-acknowledgment:** outbox files stay until the partner lists them as read; ask him to
   list what he read each time. Keep it FLAT and ≤ 20 files; bundle source into one `SOURCE-SNAPSHOT.md`.
3. Commit only real repo changes, never the inbox/outbox.

## Vocabulary

**Fourfold / Euclideous** (deliberately NOT 8x8 State's routing-graph language):
- **Lane** = one of 4 `EuclidLine` (`PluginState.euclideousLines`), with RHYTHM (K-of-N pattern,
  offset/tilt, direction, two restart chains), RIFF (a walk over the shared rank matrix), NOTES (an
  additive lit-note layer) and a per-lane MASK (11 modes; inert in production).
- **Riff** = a stencil of *ranks* (not pitches). ONE riff per mode, shared by every lane. **MONO**
  (default) = 8 columns, one rank each; **POLY** = 16 columns, notes with a LENGTH that may stack/overlap.
- **Pool / ranks** = each lane's 8-rank note pool built from its INPUTS (MIDI IN, CHORDS 1/2, PICK, KEY).
- **Outputs and parts:** five MIDI outputs — **All + A–D** (cable 0 = ALL, 1–4 = A–D; host-visible
  names `All`, `Out_A`…`Out_D`, `FourfoldPorts`). A note's identity is its **PART**
  (`bus = 2·lane + (notes ? 1 : 0)`, 0–7); each part has a 4-bit output mask
  (`riffOutMask`/`notesOutMask`, default = the lane's own output; the own-output mask is stored as nil).
  Per output a part opens one own-cable voice + one ALL voice on the OUTPUT's channel
  (`PluginState.busChannels`, 4 entries).
- **Lower-right panel tabs:** MUTE (per-OUTPUT mute strips + emitter roll) · RATCH (per-output
  ratchet) · VEL (per-output velocity accent). FX and MIX tabs there are retired.
- **Page tabs (the lane strip):** INPUTS · RHYTHM · RIFF · NOTES · ANSWER · MIX
  (`EuclideousPageTab`, code names `.pool`/`.listen` for INPUTS/ANSWER).

**8x8 State** (for on-hold work only): Machine (never "preset"), Cell, Preset (= host fullState only),
Emitter (bus A–D). Display name "8x8 State"; code identity stays `MidiSpark`, bundle IDs
`com.paulbarrett.MidiSpark[.AU]`, component `aumi`/`MSpk`/`MSPK` — never change these.
Full rules in the archive.

## Architecture invariants (violating these = bug, regardless of tests passing)
Bind both products; Euclideous's row goes through the ordinary pipeline, not a special path.
1. **The render thread reads ONLY `SnapshotBox`** (immutable, atomically published). UI/document →
   `SnapshotBuilder` → `SnapshotStore.publish` (MAIN THREAD ONLY) → kernel `acquire()` (one atomic load).
   Plain live words on `Kernel` (solo, lock, pending rolls) are the sanctioned side channel — fixed-size
   values only, never a class-backed Array.
2. **Derived, never accumulated:** playhead, arp phase, swing — pure functions of host beat position.
   Sanctioned exceptions: the note tracker, the param-override table, the per-output emitter
   ratchet/velocity counters, and `EuclideousCanonHistory` (each reset at transport edge / load / reset).
3. **No allocation / locks / ObjC dispatch on the render path.** Fixed-size storage only. Measured by
   `CONFIG=Release sh Scripts/fourfold-harness/run.sh --alloc` — must stay at ZERO.
4. **No stuck notes, ever:** every transition (transport edge, mute, solo, edit, column change) closes
   sounding notes; note-offs are reference-counted per emitted (cable, channel, note).
5. **Parameter addresses are STABLE forever.** 8x8 State: 0 stepRate · 1 swing · 100+i transpose ·
   200+i morph · 300 morphMaster · 400+i macro. **Fourfold exposes NO host parameters since 2026-11-09**
   (replacement list is a DECIDE in `Docs/pending-tasks.md`); the same rule holds from its first release.
6. 8x8 State: host parameter changes arrive by tree setValue AND render-side `.parameter` events —
   keep both. Fourfold: a host write must marshal onto main before touching the document, and its value
   provider must never wait on main (the 2026-10-11 deadlock).

## Build system

**General**
- The `.xcodeproj` is a BUILD ARTEFACT: `xcodegen generate` after ANY file add/remove or `project.yml`
  change.
- Every CLI build/test needs `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` (`xcode-select`
  points at CommandLineTools, whose Swift can't parse the Xcode SDK).
- Device install happens in Xcode; device testing is manual (Paul runs it in AUM). I cannot hear —
  say exactly what to check.
- `AU/Info.plist` files are HAND-MAINTAINED and excluded from XcodeGen's `info:` generation — never add
  an `info:` block to an AU target (XcodeGen silently guts the plist).

**Fourfold** — targets `Fourfold` (app), `FourfoldAU` (extension), `FourfoldTests` (macOS),
`FourfoldUITests`. Fourfold is a **FORK**: it compiles ONLY `Fourfold/` (`Engine` — its own copy of
Router/Kernel/Derivations/Models/Snapshot*/Emission; `UI` — the page and painters; `Shared` —
`FourfoldRootView` + model, reel, telemetry, `FourfoldTransportClock`; `AU`; `App` — the standalone
engine pump, MIDI, app model/view; `Tests`). `AUExtension/` and `Tests/` are 8x8 State's and FROZEN:
**an engine fix lands in ONE copy only** — Fourfold fixes go in `Fourfold/Engine`.
- **Identity (the one-way door — never change again):** `aumi` / `Frfd` / `PBrt` (manufacturer was
  `OutM` until 2026-11-19, `MSPK` before), bundle IDs `com.paulbarrett.Fourfold[.AU]`, team
  `U9LCUSTWSQ`. The AUM display name ("Paul Barrett: Fourfold Euclidean Sequencer") is free to change.
- **Compile:** `DEVELOPER_DIR=… xcodebuild -project MidiSpark.xcodeproj -scheme Fourfold -destination
  'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build`.
- **Tests:** `sh Scripts/run-fourfold-tests.sh` (see "Pace"). Test membership is by file. Delete a test
  only when it exercises something the engine no longer has — read it by name first.
  **`PortsStressTests`** = seeded fuzz of the outputs (600 seeds + 600 with RAW gates): no stuck note, no
  orphan off, right channel per output, ALL = union of A–D, lane isolation, every note-on has a roll
  record. New engine features that emit should extend it, drawing from their OWN RNG stream so the
  pinned fingerprints stay put.
- **Sound oracle:** `sh Scripts/fourfold-harness/run.sh --golden` then
  `diff Scripts/fourfold-harness/golden.txt build/fourfold-harness/golden.txt` — run before AND after any
  engine change (`--dump` prints every message for event-by-event comparison; keep the before-dump).
  Also `--octaves-keep` vs `golden-keep.txt`. It has no MIDI input/transport edges/reel/lock/HOLD — the
  unit tests cover those, so run both.
- **Other harness tools** (`Scripts/fourfold-harness/`): `--alloc` (Release only — Debug allocates
  through unspecialised generics and means nothing; `alloc-sites.py` resolves stacks) — run after any
  per-window/per-hit `Router`/`Derivations` change; `app-test.sh` (real app + MIDI self-test);
  `soak.sh [secs] [seed] [lose-offs]` (stuck-note soak; `SANITIZE=thread|address` for TSan/ASan);
  `screenshots.sh` (all iPads × orientations → `build/screens/`, for a person to look at);
  `ui-tests.sh` (`FourfoldTapTests`, `FourfoldAccessibilityTests` judged against
  `FourfoldAuditAllowList`, `FourfoldMonkeyTests`).
- **Minimum OS iOS 15.0** for the Fourfold targets (Canvas/TimelineView are the floor). No iOS 16+
  SwiftUI without `#available` + fallback — notably `ViewThatFits`, `accessibilityActions { }`,
  container `.tracking`/`.kerning` (use `Text.tracking`, `accessibilityAction(named:)`). Check with
  `IPHONEOS_DEPLOYMENT_TARGET=15.0`. Only iOS 26.5 simulators exist here — iOS 15 is a real-iPad check.
- **Release:** app + AU share `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` in `project.yml`;
  **run `sh Scripts/bump-build.sh` before every TestFlight/App Store upload**. Both bundles have a
  `PrivacyInfo.xcprivacy` — adding a required-reason API (file timestamps, disk space, …) means adding
  its category to BOTH. The app stores presets in `Documents/Presets` and reel exports in
  `Documents/Reel exports` (file sharing on); the extension uses Application Support.
- **Session tape** (`Fourfold/Engine/SessionTape.swift`, `TapeStore.swift`): records every output
  message on a 960-tick clock; the render thread only appends (never allocates), the main thread drains.
  Bump the file magic if a recorded field's meaning changes. Run `--alloc` after touching it. Plan:
  `Docs/reel-redesign-plan.md`.
- **Undo/redo** (audit in `Docs/pending-tasks.md` "UNDO / REDO ADVERSARIAL AUDIT"): every recording
  funnel in `FourfoldRootView` compares before it records (a tripwire in `UndoAuditTests` checks);
  coalesce keys come from `gestureKey(…)`, never a fixed string; burst funnels use `m.checkpoint`;
  anything that moves history or replaces the document calls `historyMoved(clearStack:)`. Run
  `UndoAuditTests` + `FourfoldUITests/FourfoldUndoAuditTests` after touching undo.
- **Page wiring** is `Fourfold/Shared/FourfoldRootView.swift` — state in ONE `ObservableObject` on
  purpose (a big @State struct copied into 60 closures blew the extension's 1 MB main-thread stack).
  Keep new page leaves `AnyView`-returning functions; `Scripts/debug-frame-sizes.py` measures frames.
- **Ableton Link is compiled OUT until after release** (`#if FOURFOLD_LINK`). `sh Scripts/link-switch.sh
  on|off` toggles it; never commit the `on` state before release. Details in the archive.

**8x8 State (frozen)** — compile with `-scheme MidiSpark`; tests `-scheme MidiSparkTests -destination
'platform=macOS,arch=arm64' -derivedDataPath build/DerivedData` (the pinned DerivedData path is
required — the default one serves stale bundles). Extension bundle ID must be prefixed by the app's.

## Current Fourfold architecture
One entry per live area: where it lives, the ONE function that decides, the proofs to re-run.
Detail and history: the archive and the status log.

- **Pipeline.** The Euclideous row is composed by `FourfoldCompose` (one `.euclid` cell) and runs
  through the ordinary Router/Kernel/SnapshotBox path. `Router.runEuclidLine` is the per-lane engine;
  `Derivations.swift` holds the Foundation-only pure functions both the Router and every display call.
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
- **NOTES layer.** One stored lit order (`notesLitOrder`), WHEN, CHANCE (`splitmix64Mix`), RECEIVED.
  Played through PLAY AS ROWS — ORDER · VOICES · SPREAD chains — `euclideousRowsResolve`
  (`PlayAsRows.swift`); tab `PlayAsRowsUI.swift`. `notesPlayAs` is decode-only.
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
  Proofs: `HarmonyLayoutTests`, `ChordColumn*Tests`, `ChordsGridMigrationTests`.
- **ANSWER** (`AnswerTab.swift`): per-lane RHYTHM (copy/fill), PITCH (shadow/avoid), TRADE
  (swap/borrow) rows with cycles; `planAnswer` latches phases at unit boundaries; TRADE is a push via
  `emitHit(asLane:)`. AVOID silences a hit when the source's step holds a rhythm hit
  (`euclideousLaneClockStepIsHit`). Proofs: `AnswerRouterTests`, `AnswerTabTests`, `PortsStressTests.testAnswer*`.
- **MIX panel (MIX v2)** (`MixPanelV2Views.swift`, pure `Engine/MixPanelV2.swift`): per lane a pool
  fork into RIFF and NOTES rows — S (part solo) · toggle · rank stack · VEL · GATE · OCT (five boxes,
  `EuclideousOctaveBoxes`, used on every surface) · A–D. The note feed (`NoteRollRing`, each record
  carrying its pool rank) drives stacks/lines. Proofs: `MixPanelV2Tests`, `NoteRollRankTests`.
- **Solo.** ONE latched solo = the eight PART bits (`euclideousPartSoloMask`) + a held UI mask; lane
  SOLO sets both of its lane's bits. Decisions: `euclideousPartAudible` / `euclideousLaneMayStrike`
  (change the rule only there). Live word on Kernel ⇒ ≤ one buffer latency; silencing cuts sounding
  voices. Displays dim via `euclideousLaneIsDimmed` (one 42 %). Proofs: `PartSoloTests`.
- **MUTE tab** (`MutePanelViews.swift`): per-OUTPUT 16-cell strips in a host-relative unit
  (`EuclideousOutputMute`, `PluginState.euclideousOutputMutes`); the Router gates in `emitOneOutput` on
  the strike's musical beat and clamps offs at the first muted boundary. The old per-lane mute is
  still live in the engine but hidden.
- **RATCH / VEL tabs** (`EmitterRatchetUI.swift`/`RatchPanelPainter.swift`,
  `EmitterVelocityUI.swift`/`VelocityPanelPainter.swift`): per-output Euclid patterns counting the hits
  that send on that output (`EmitterRatchetCounter`/`EmitterVelocityCounter`); ratchet strikes or a
  signed velocity offset applied in `emitOneOutput`. All-off ⇒ byte-identical.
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
- **Random mode** (`EuclideousRandom.swift`, `RandomModePainter.swift`): THROW/TWEAK queue an
  apply-at-a-beat roll (`EuclideousPendingRollSlots`, tuple-backed — never an Array, see invariant 1);
  the AU's main-thread loop commits landed rolls. Only the dice (or a strip tab) ends the mode.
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
  output channels, host-stop behaviour; preserved across preset loads. **Presets:** 20 factory presets
  via the page's PRESETS button.
- **Retired — fields still decode and round-trip, nothing reads them; code compiled but unmounted
  unless noted:** HOCKET (engine, displays and tests REMOVED 2026-12-11; only the `hocketRules` decode + `normalizeHocketAtLoad` strip remain) ·
  FX tab and its engine path (`euclideousFXResolved` is always empty) · out-transpose
  (`riff/notesOutTranspose`) · CARD BACKS interface, MIX ROWS panel, the old LANES/MIX sequencer tabs ·
  the CHORDS page, SOURCES panel and global source switches · FREEZE (`poolHold`), SUSTAIN, SLIP
  (`chordSlip`) · old LISTEN fields (migrated once by `migratedListen`/`migratedAnswer`) · riffs 2–4
  (`normalizeRiffsAtLoad`) · chord sets 3–4 (`normalizeChordSetsAtLoad`) · restart masks/`riffLock`
  (read only by migration) · `notesPlayAs`, `noteOctShifts`, `notesVelOffset` · the restart flash ·
  PENDULUM/DRUNK/RANDOM walks. Deleting the dead source is a DECIDE in `Docs/pending-tasks.md`.
- **Recurring bug class, worth knowing before touching playhead/indicator code:** a UI indicator
  reading a DIFFERENT clock/formula than the one the engine uses to decide what sounds. The fix is
  always the same: share ONE pure function between the draw code and the engine; never let a widget
  re-derive "what step is this."
- **Test coverage split:** the engine half (`Router.swift`, `Derivations.swift`, the pure `Engine/*`
  layout files) is thoroughly covered — trust a passing suite. The SwiftUI views have no unit-test
  reach; UI tests and device checks are the only verification for layout, gesture feel and legibility.
  Log what's unconfirmed in `Docs/euclideous-device-verification-debt.md`.

## Style
- Swift, no external deps beyond apple/swift-atomics (SPM, already in project.yml).
- Comments cite spec sections (e.g. `// §3.2: stepped fields quantize`). Keep doing this —
  the spec is the contract, and drift between code and spec is the project's main risk.
