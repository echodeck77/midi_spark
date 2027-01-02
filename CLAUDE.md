# MidiSpark / Euclideous → Fourfold — project briefing

AUv3 MIDI processor (`aumi`) for iPadOS. Two products: **8x8 State** (the full 8×8 grid — ON HOLD)
and **Fourfold** (older docs: "Euclideous", "FourStep"), a 4-lane Euclidean-rhythm sequencer shipped
as a standalone AUv3 *and* a standalone app (its own Xcode targets, its own forked engine). Primary
host: AUM.

> **This file is the brief — keep it short.** Per-area architecture lives in
> `Docs/fourfold-architecture.md`; history in `Docs/euclideous-status-log.md`; the old full text in
> `Docs/claude-md-archive-2026-12-06.md`. Search those before re-deriving.

## Scope
**Fourfold is the active goal. 8x8 State is ON HOLD** — no work there unless Paul explicitly asks
(its docs: `factory-scenes.md`, `ui-port-guide.md`, `migration-tree-routing.md`, the routing/rooms
parts of `midispark-spec-v2.8.md` + `v3.0-delta.md`; its vocabulary and build line are at the end of
`Docs/fourfold-architecture.md`).

Docs to read on demand (all in `Docs/`):
- `fourfold-architecture.md` — **read the entry for an area before changing it.**
- `what-is-fourstep.md` (pitch, vocabulary, v1 scope) · `SPEC-euclideous-rework.md` (UI/behaviour
  spec) · `standalone-plan.md` (plan of record + the three seam rules — load-bearing) ·
  `router-design.md` (pools/voice/PHASE formulas).
- `claude-playbook.md` (how to work on this codebase) · `fourstep-design-tokens.md` (read before
  picking a colour or gap) · `reel-loops.md` (read before touching the reel) ·
  `test-procedures.md` (device-test method).

## How I respond to Paul (apply to EVERY reply)
- **TL;DR FIRST.** Open every response with a one- or two-sentence TL;DR. (Hard rule.)
- **FLAG POSSIBLE MISMATCHES.** On every change, say where it might NOT match Paul's expectations —
  device-owed visuals/sound, judgment calls on an ambiguous ask, values I picked, interpretations.
- **SESSION SUMMARY at the end of every big job** (Paul 2026-12-14). A big job = a ferry, any
  multi-step task, or anything that lands code. The final reply ends with a section headed
  **Session summary**, covering everything since the last one, in plain words:
  1. **Asked** — each thing Paul asked for, one line.
  2. **Done** — what changed as a user would see it; the branch, and whether it is on main (quote
     the land script's output) or not.
  3. **Proven** — which tests and builds ran, and their results.
  4. **Not proven** — what only a device or Paul's ears can confirm.
  5. **My choices** — values and readings Paul has not confirmed.
  6. **Still open** — DECIDEs and next steps.

## Records to keep with every landed change (same commit)
- `Docs/euclideous-status-log.md` — append the history entry at the tail. Never put history in THIS file.
- `Docs/euclideous-device-verification-debt.md` — one line per thing only a device can confirm;
  delete the line when confirmed.
- `Docs/pending-tasks.md` — open DECIDEs and follow-ups.
- `Docs/release-changes.md` — **the deploy record** (Paul 2026-12-14): one plain line under "Not yet
  in a build" for anything a user could notice (feature, fix, look, sound, preset, default, saved
  data). Nothing for tests, docs or refactors. When a build is cut, follow the steps at the top of that file.
- `Docs/fourfold-architecture.md` — only when the architecture changes: a few lines (owning files,
  the ONE deciding function, the proofs).

## Pace and test runs — BE STRATEGIC
- **While iterating:** `sh Scripts/run-fourfold-quick.sh [fast|engine|stress|golden|layout|reel]`
  (`fast` ≈1.5 min plus the build), or only the reachable classes via
  `sh Scripts/run-fourfold-tests.sh -only-testing:FourfoldTests/<Class>`.
- **The FULL suite runs ONCE, right before landing, with nothing else running** (≈5 min after a
  ≈3 min clean build; ≈3,150 tests at `-O` on 6 workers). Never after a docs/comment/test-only edit.
  Run it to a log file or in the background — foreground output is cut off before the result line.
- **Engine change:** golden harness + `CONFIG=Release … --alloc` once at the end. **UI change:** build
  + the one relevant UI test on ONE iPad while iterating; other iPads and audits once, before landing.
- **Never idle-wait:** slow checks with `run_in_background`; shut down any simulator you booted.
- **Multi-step ferries land in slices.** Adversarial review agents are OPT-IN and run AFTER landing.
- **Give an estimate when starting and one status line per phase boundary.**

## Git workflow — several Claude instances, shared remote (hard rule)
Other sessions land on `main` concurrently, each from its own clone or worktree (`git worktree list`;
paths differ per machine). Never `cd` into another's.

**▶ When work is complete: commit → land on `main` → push — routinely, without asking.** "Complete" =
builds + tests green (device-only work: off-device checks pass; flag device verification owed).
1. **Branch per task off `main`**, commit as you go.
2. **Land with `sh Scripts/land-on-main.sh`** from the feature branch and **quote its output in the
   reply**. Never a bare push (it leaves local `main` and the build dirs behind). If it says
   "origin/main has advanced": `git rebase origin/main`, rebuild, rerun. In the append-only docs a
   rebase conflict keeps BOTH sides.
3. Don't leave `main` checked out in your worktree.

Partner-Claude inbox/outbox (`_dear_claude_code/`, `_dear_claude/`, gitignored, only when Paul says
"check incoming"): rules in the archive.

## Vocabulary (Fourfold — deliberately NOT 8x8 State's routing-graph language)
- **Lane** = one of 4 `EuclidLine` (`PluginState.euclideousLines`), with RHYTHM (K-of-N pattern,
  offset/tilt, direction, two restart chains), RIFF (a walk over the shared rank matrix), NOTES (an
  additive lit-note layer) and a per-lane MASK (inert in production).
- **Riff** = a stencil of *ranks* (not pitches). ONE riff per mode, shared by every lane. **MONO**
  (default) = 8 columns, one rank each; **POLY** = 16 columns, notes with a LENGTH that may overlap.
- **Pool / ranks** = each lane's 8-rank note pool built from its INPUTS (MIDI IN, CHORDS 1/2, PICK, KEY).
- **Outputs and parts:** five MIDI outputs — **All + A–D** (cable 0 = ALL, 1–4 = A–D). A note's
  identity is its **PART** (`bus = 2·lane + (notes ? 1 : 0)`, 0–7); each part has a 4-bit output mask
  (`riffOutMask`/`notesOutMask`; the lane's own output is stored as nil). Channels per OUTPUT:
  `PluginState.busChannels`.
- **Session mode:** DRUM | MELODIC, one header switch for all lanes.
- **Page tabs (the lane strip):** POOL · EUCLID · RIFF · STACK · VELOCITY · GATE · RESETS · FILL · ALT; in DRUM
  POOL · EUCLID · KIT · VELOCITY · GATE · RATCH · RESETS · FILL (`EuclideousPageTab`; the one list is
  `euclideousLaneStripOrder`). ANSWER, MIX and DRUM's ALT are hidden in every build. **Lower-right panel:** OUT (outputs A–D by lanes: routing, what is sent, a PLAY and an S for every lane half, an M and an S for every output, `Docs/ferry-out-grid-amend-1.md`) · RATCH · CC,
  all per OUTPUT · SCENES. In DRUM, ratchet is per LANE (the RATCH lane tab: a drum and a kit ratchet each) and the panel shows RATCH only while an output's ratchet is on (`Docs/ferry-drum-ratch-lanes.md`). The MUTE, SEQ and DRUM-grid tabs are hidden in every build since 2026-12-24, not deleted (`Docs/ferry-out-grid.md`).

## Architecture invariants (violating these = bug, regardless of tests passing)
1. **The render thread reads ONLY `SnapshotBox`** (immutable, atomically published). UI/document →
   `SnapshotBuilder` → `SnapshotStore.publish` (MAIN THREAD ONLY) → kernel `acquire()`. Plain live
   words on `Kernel` (solo, lock, pending rolls) are the sanctioned side channel — fixed-size values
   only, never a class-backed Array.
2. **Derived, never accumulated:** playhead, arp phase, swing — pure functions of host beat position.
   Sanctioned exceptions: the note tracker, the param-override table, the per-output emitter
   ratchet counters, the DRUM lanes' ratchet counters (`LaneRatchetCounter`), `EuclideousCanonHistory`, and the FILL owner memory
   (`EuclideousFillOwnerLatch`, Paul 2026-12-20) (each reset at transport edge / load / reset).
3. **No allocation / locks / ObjC dispatch on the render path.** Measured by
   `CONFIG=Release sh Scripts/fourfold-harness/run.sh --alloc` — must stay at ZERO.
4. **No stuck notes, ever:** every transition closes sounding notes; note-offs are reference-counted
   per emitted (cable, channel, note).
5. **Parameter addresses are STABLE forever.** Fourfold has host parameters again since 2026-11-16
   (the one table is `fourfoldParams()` in `Fourfold/Engine/FourfoldParam.swift`, in every public build):
   never change or reuse an address, only add new ones.
6. A host write must marshal onto main before touching the document, and its value provider must
   never wait on main (the 2026-10-11 deadlock).
7. **ONE pure function, shared by the engine and every display.** The recurring bug here is an
   indicator reading a different clock or formula than the engine. Never let a widget re-derive
   "what step is this"; painters only paint.

## Rules that bite (detail in `Docs/fourfold-architecture.md`)
- **Engine fixes go in `Fourfold/Engine` only.** `AUExtension/` and `Tests/` are 8x8 State's, FROZEN.
- **Walk and restart arithmetic** change in `euclideousLaneChainTick`/`Phase` and the restart
  schedule only; solo rules in `euclideousPartAudible`/`euclideousLaneMayStrike` only; what a lane half's PLAY shows and does, on the lane, on OUT and in the header, in `euclideousHalfShow`/`euclideousHalfTapKind` only; which OUTPUTS are heard (their mutes, their solos, a key under a finger) in `outOutputsHeard` only; lighting or putting out a latched solo in `OutSolos` only, and storing one that is no load through `writeSolos` only.
- **Page layout** comes from `euclideousPageLayout(size:headerKind:)` — never from screen/window size.
- **The extension's main-thread stack is 1 MB and nearly full:** page state stays in ONE
  `ObservableObject`; new page leaves are `AnyView`-returning functions.
- **Colours:** write the DARK hex through `Color.fourfoldThemed`; never check the mode in a view,
  never change a dark value, never `Color.white`/`Color.black` on the main page.
- **A write the page makes without the user** must run inside `au.stabiliseDocument { }`.
- **Factory presets are APPEND ONLY** (a host stores a preset by number).
- **Retired fields still decode and round-trip** — don't read them, don't delete their decode.
- **Ableton Link is compiled OUT until after release**; never commit `link-switch.sh on`. **Fourfold Controller is out of the extension too** (Paul 2027-01-02); never commit `controller-switch.sh on` without his word.
- **Trust a passing suite for the engine; the SwiftUI views have no unit-test reach** — layout,
  gesture feel and legibility need UI tests or the device, and go in the device-debt list.

## Build system
- The `.xcodeproj` is a BUILD ARTEFACT: `xcodegen generate` after ANY file add/remove or `project.yml`
  change. **`FourfoldTests` lists engine files by name in `project.yml`** — add a new
  `Fourfold/Engine/*.swift` there or the tests cannot see it.
- Every CLI build/test needs `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.
- Device install happens in Xcode; device testing is manual (Paul runs it in AUM). I cannot hear —
  say exactly what to check.
- `AU/Info.plist` files are HAND-MAINTAINED — never add an `info:` block to an AU target (XcodeGen
  silently guts the plist).
- **Targets:** `Fourfold` (app), `FourfoldAU` (extension), `FourfoldTests` (macOS), `FourfoldUITests`.
  **The Minis** (iPhone and iPad; not shipped): Mini Melodic `FourfoldMini[AU]`, Mini Drums `FourfoldMiniDrums[AU]`, from the same
  folders; their flags are read in `FourfoldProduct.swift` alone. What they leave out asks `FourfoldFeatures`: a new tab, settings row or
  preset is in the Minis too unless it asks. After a change to the page: `Scripts/fourfold-harness/mini-tests.sh`.
  Fourfold compiles ONLY `Fourfold/` (`Engine`, `UI`, `Shared`, `AU`, `App`, `Tests`).
- **Identity (the one-way door — never change):** `aumi` / `Frfd` / `PBrt`, bundle IDs
  `com.paulbarrett.Fourfold[.AU]`, team `U9LCUSTWSQ`. The AUM display name is free to change. The Minis' are
  FINAL too (Paul 2026-12-28): `Frfm`, `com.paulbarrett.FourfoldMini[.AU]` and `Frfk`, `com.paulbarrett.FourfoldMiniDrums[.AU]`.
- **Compile:** `DEVELOPER_DIR=… xcodebuild -project MidiSpark.xcodeproj -scheme Fourfold -destination
  'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build`.
- **Tests:** `sh Scripts/run-fourfold-tests.sh` (see "Pace"). Delete a test only when it exercises
  something the engine no longer has. **`PortsStressTests`** is the seeded fuzz of the outputs; new
  engine features that emit should extend it, drawing from their OWN RNG stream so the pinned
  fingerprints stay put.
- **Sound oracle:** `sh Scripts/fourfold-harness/run.sh --golden` then
  `diff Scripts/fourfold-harness/golden.txt build/fourfold-harness/golden.txt` — before AND after any
  engine change (`--dump` for event-by-event; also `--octaves-keep` vs `golden-keep.txt`). It has no
  MIDI input/transport edges/reel/lock/HOLD — the unit tests cover those, so run both.
- **Other harness tools** (`Scripts/fourfold-harness/`): `--alloc` (Release only; after any
  per-window/per-hit `Router`/`Derivations` change), `app-test.sh`, `soak.sh` (`SANITIZE=thread|address`),
  `screenshots.sh`, `ui-tests.sh`, `appearance-captures.sh`, `unreadable-test.sh`.
- **Minimum OS iOS 15.0.** No iOS 16+ SwiftUI without `#available` + fallback (notably `ViewThatFits`,
  `accessibilityActions { }`, container `.tracking`/`.kerning`). Check with
  `IPHONEOS_DEPLOYMENT_TARGET=15.0`; no simulator is older than iOS 17.5 (the iMac has 17.5, 18.6 and 26.5).
- **Release:** app + AU share `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` in `project.yml`; **run
  `sh Scripts/bump-build.sh` before every upload** and update `Docs/release-changes.md`. Both bundles
  have a `PrivacyInfo.xcprivacy` — a new required-reason API goes in BOTH.

## Style
- Swift, no external deps beyond apple/swift-atomics (SPM, already in project.yml).
- Comments cite spec sections (e.g. `// §3.2: stepped fields quantize`) — the spec is the contract.
