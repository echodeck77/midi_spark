# SCENES: punch, lane loads and EDIT — the plan (kept for later)

Written by Claude Code on 21 Dec 2026 and approved by Paul as a plan to keep. **Nothing is built, and no slice starts until Paul says so.** Ferry: `Docs/ferry-scenes-punch.md`. Reply: `Docs/ferry-scenes-punch-reply.md`. Line numbers are main at `eff84585`.

**TL;DR.** Seven slices, each landed and put on the iPad before the next. The punch reuses the scene picker's preview code, the lane load reuses the FROM overlay, and the lane sources double as the baseline. No per-lane restart yet, by your decision.

## Read this first: SCENES is in release builds now

The ferry and this plan say "dev builds only, same flag". That stopped being true on 21 Dec 2026: commit `a4db22ea` put SCENES and SEQ in the release build (0.3.0, build 13), and `fourfoldScenesEnabled` is on everywhere. So, when this is picked up:
- **Punch, lane loads and EDIT need their own switch,** or every slice would reach release users as it lands. DECIDE (Paul): a new dev-only flag for this ferry (my recommendation), or let it ship slice by slice.
- **The 0.6 s capture on a filled slot is in a release build.** Slice 3 takes it away outside EDIT, which release users would notice.
- **Each user-visible slice needs a line in `Docs/release-changes.md`** once it is not behind a dev-only switch.
- The "Release build shows nothing" check in slice 6 applies to the new switch.

## Context

Paul plays SCENES like pads. The ferry (`Docs/ferry-scenes-punch.md`) adds: hold a slot to punch it in until the finger lifts; lane chips so a tap or a hold moves only the lit lanes; an EDIT mode to move, swap, delete and capture over slots; capture on empty slots only while playing. Dev builds only, same flag, not in Compact, not on the SCENES grid in SEQ mode. My reply is `Docs/ferry-scenes-punch-reply.md`.

## Decisions in force (Paul, 21 Dec 2026: "Agreed with your points")

- **D1** REVERT returns to the mix. **D2** a take records whole loads only. **D3** rows and FROMs keep naming a deleted slot; the walk skips them.
- **D4 (a)** a punch lands 0.25 s after the press; the load is prepared at touch-down so nothing else is added. One constant.
- **D5 (a)** a lane load never restarts positions, whatever RESTART | CARRY says. Per-lane start points are not built. A WHOLE punch follows RESTART | CARRY as a load does.
- **D6** slots under 51 tall draw the smaller thumbnail.
- Capture amendment 3 stands: "the bar line" in the ferry means the 4-bar line a load uses now.
- My readings in the reply's sections 1 and 6 stand (a punch held through a row start lands the row on the lift; finger drift does not end a punch; lane cards show the punched scene while it is held).

## Approach

**Lane sources are the baseline (1.2, 1.6).**
- New document field `fourfoldLaneSources: [Int?]` (four slots or none), decode-tolerant, not a scene field, carried in `FourfoldSceneFields` and `FourfoldSceneStep` beside `seqBase`.
- `FourfoldSceneFields.baseline(play, from:, bank:)` (`Engine/FourfoldScenes.swift`) is widened from one FROM lane to four lane sources. It stays the ONE composition for "edited", REVERT, a row's load and capture.
- `fourfoldSeqBaseFrom` still decodes and is read as a lane source; a row start writes all four.

**Lane load (§1).**
- One pure function lays the lit lanes of a slot over the LIVE fields, using `fourfoldSceneLines` (keeps the MIX lane PLAY, MASK and locked lanes).
- The director gets the lane set on its existing tap, so NOW | BAR, the queue ring and the undo step are a load's. The landing carries no new start point (D5).
- Chips are page state in the one page object: runtime only.

**Punch (§2) on the picker's preview code.**
- `FourfoldScenePreview` (`Engine/FourfoldScenes.swift:364`) already keeps the copy, is what a host save writes, holds row starts, and has a keep-alive for a page that vanishes. A punch adds: the start point and chord places in the copy; a landing that ignores BAR; a way back that lands at once and puts the start point back; and no undo step.
- New audio-unit calls `punchDown(slot, lanes)`, `punchLift()`. `punchDown` is called at touch-down to build the prepared load, and lands it at 0.25 s; a lift before then discards it and is a tap.
- A row start during a punch is held, and the lift lands that row's own load.
- `FourfoldScenePress` (`Engine/ScenesPanelLayout.swift:168`) gains the 0.25 s punch phase and, in EDIT, a drag phase. It stays pure and tested.

**Capture (§3).** With EDIT off the 0.6 s timer runs on empty slots only.

**EDIT (§4).**
- Page state, runtime only; every exit in 4.1 clears it in one place.
- One pure function `fourfoldSlotsMoved(document, from:, to:)` for move, swap and delete, rewriting every stored slot number: active scene, lane sources, rows, FROMs. The audio unit maps its own (queue, preview) in the same call, as `seqMove` does for rows. One undo step (a marked step, which already holds the bank and the rows).

**The tab (§5) and VoiceOver (§6).** Frames, looks and words in `Engine/ScenesPanelLayout.swift`; `UI/ScenesPanelViews.swift` only paints. `FourfoldSeqSceneGrid` is not touched.

## Slices

| # | What | Proof |
|---|---|---|
| 0 | Adversarial review of the preview code the punch builds on; fix what it finds. Findings document with file:line for (a)–(g). | Review report; docs |
| 1 | Lane sources, the widened baseline, lane loads, chips (plain look for now). Ferry tests 1–5. | Unit + harness + golden |
| 2 | Punch, whole and by lane. Tests 6–11. | Unit + harness with fast punch/lift pairs + golden + alloc |
| 3 | Capture on empty slots only. Test 12. | Unit + app test |
| 4 | EDIT: move, swap, delete, capture-over. Tests 13–17. | Unit + harness + app test |
| 5 | The tab's final layout and looks; the smaller thumbnail. Test 18. | Layout tests at 8 sizes; screenshots |
| 6 | VoiceOver. Test 19 (flag off). | App test; Release build shows nothing |

## Files

`Engine/FourfoldScenes.swift`, `Engine/FourfoldSeq.swift`, `Engine/Models.swift`, `Engine/FourfoldAudioUnit.swift`, `Engine/ScenesPanelLayout.swift`, `UI/ScenesPanelViews.swift`, `UI/EuclideousPage.swift`, `Shared/FourfoldRootView.swift`. Tests: new `FourfoldScenesPunchTests.swift`, `Scripts/fourfold-harness/Harness/SeqChecks.swift`, `UITests/FourfoldScenesUITests.swift`. Records in the same commits.

## Verification

- Each slice: the unit classes, `run.sh --seq`, the scenes app tests on one simulator, then the build on EchoPad, then the long checks.
- Engine slices (1, 2, 4): golden comparison must be identical, Release `--alloc` zero, the full suite once before landing.
- Existing scene, sequence and SEQ mode tests must still pass; lane sources absent must load exactly as before.
- **For Paul on the iPad after slice 2:** does 0.25 s feel right; do a punch and its return land tightly; under RESTART is the return where the music would have been.

## Where this may differ from what you expect

- **A punch is an eighth note late at 120 bpm.** That is D4 (a); the constant is yours to tune.
- **A lane load never restarts the lane,** even under RESTART (D5 (a)).
- **Chips look plain until slice 5.** Slices 1 to 4 put working controls in the final places with the final sizes, but the pills, ticks and part look come with slice 5.
- **The smaller thumbnail is 20 tall.** It clears the slot number at every size, but a pill still overlaps it by about 1 pt at the two reference sizes. I'll measure, and trim the block's padding there if it is real; flagged either way.
- **"PUNCH" may touch the lane ticks on slots 10–16** at the narrowest sizes. Measured in slice 5 and reported, not shrunk.
- **Deleting a slot a lane is playing from lights "edited",** because that lane's baseline falls back to the home slot.
- **Estimate:** 16 to 20 hours of my time across the slices.
