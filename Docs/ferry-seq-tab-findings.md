# SEQ ferry 2 of 2: findings and plan (approved by Paul 2026-12-18)

**TL;DR.** The ferry can be built as written, with eight small corrections. The one real piece of new engine work is landing a scene from a kept copy instead of a slot. Nothing is built yet.

## Context

Ferry 1 (the model, the walk, the loads, the small thumbnail) and its review fixes are on main at `f52c05f7`. Ferry 2 adds the fifth tab that edits and plays the sixteen boxes, and a scene picker that previews scenes without changing what is saved. Dev builds only, same flag.

## Paul's decisions (18 Dec 2026)

1. **An edit made while a preview shows is thrown away** with the preview.
2. **Undo and redo are dimmed** while the picker is open.

## Findings

**(a) Tab strip with five tabs**
- Tabs are equal widths, 4 apart (`euclideousSeqTabWidths`, `EmitterRatchetUI.swift:15`; drawn at `EuclideousPage.swift:13855`).
- At the 390 pt panel the row is 374 wide, so each of five tabs is 71.6 pt. The widest label, "SCENES" at 12 pt heavy mono, is about 45 pt. It fits with room.
- The tab list is `EuclideousSeqTab.visible` (`Derivations.swift:6689`). Compact's row passes `scenesVisible: false` (`EuclideousPage.swift:2451`), so SEQ is left out the same way.

**(b) The SCENES slot grid**
- `FourfoldScenesPanel` (`ScenesPanelViews.swift:9`) lays out the three settings and sixteen `FourfoldSceneSlotView`s from `FourfoldScenesLayout` (`ScenesPanelLayout.swift:109`).
- The slot view is `private` and always wires the 0.6 s capture press (`ScenesPanelViews.swift:153`).
- It can be reused: make it internal, make capture optional (none = plain tap), and add an optional ring for the box's current slot. The picker then draws slots with the same view, at the SEQ tab's box frames.

**(c) How a scene lands today**
- Always from a slot. `Stage.slot` (`FourfoldScenes.swift:321`) → `stageScene` reads `document.fourfoldScenesResolved[s.slot]` (`FourfoldAudioUnit.swift:466`) → `commitScene` writes the fields and sets the active scene to that slot (`:505`).
- Landing from a copy needs three things: a stage whose fields come from the kept copy; a commit that sets the active scene to the copy's (which may be none); and a log entry the page reads as "no undo step, no history rewrite".
- The edited state needs nothing extra. It is derived by comparing the document with the active slot (`fourfoldSceneEdited`, `FourfoldScenes.swift:206`), so restoring the fields and the active scene restores it.

**(d) Every way out of the picker**

| Route | Where | Treated as |
|---|---|---|
| Scene button again | new | 3.4 |
| Second tap on the previewed slot | new | 3.3, then 3.6 |
| Tab change | `EuclideousPage.swift:13867` | 3.4 |
| Layout goes Compact | `:13797` (falls back to another tab) | 3.4 |
| Random or lock mode entered | pause closures, `FourfoldRootView.swift:400` | 3.4 |
| Page closes, or the host stops its timers | `onDisappear`, `FourfoldRootView.swift:160` | 3.4 |
| Page destroyed with no goodbye | none today | 3.4, by a keep-alive (below) |
| Preset or session load | `resetSceneRuntime`, `FourfoldAudioUnit.swift:514` | 3.7 |
| Host or preset save | `encodeDocument`, `:916` (the one place both go through) | 3.8 |

## Where the ferry contradicts the code

1. **3.5 "when the picker opens, keep a copy".** A box can load between opening and the first preview, which would make the copy stale. I'll take the copy at the first preview instead. The result is the same.
2. **§6 "macOS target, pure functions".** Tests 6, 7, 9 and 10 need the real audio unit, which the macOS test target cannot see. Their pure halves go there; the rest go in the no-page test host (`run.sh --seq`) and the app tests, as in ferry 1.
3. **3.6 with the page gone.** A page can be destroyed without telling anyone. The audio unit will leave the picker itself if the page has been silent for a second.
4. **2.2 on an empty or unplayable box.** The walk cannot start there. A second tap does nothing.
5. **2.2 near the line.** A jump set in the last 60 ms before a bar line takes the line after, as BAR taps do.
6. **3.2 under BAR.** A preview can still be waiting for its bar line when the second tap comes. I'll treat the second tap as "set" either way.
7. **3.6 after a set with SEQ off.** By the ferry's rule the old state lands back, so the scene you just chose stops sounding. This is as written; flagged because it may surprise.
8. **Ferry 1's app test** reads the SEQ switch in the cog, which this ferry removes. It will read the run button instead.

## Approach

**The tab (§1).**
- New case `EuclideousSeqTab.seq`, after `.scenes`; the Compact fallback covers both.
- New pure layout `FourfoldSeqLayout` and looks in a new engine file `SeqPanelLayout.swift` (added to `project.yml`): top row, sixteen boxes, the in-box frames, floors as flags.
- New view file `SeqPanelViews.swift` that only paints, mounted as an `AnyView` leaf like the SCENES panel.
- One value, `FourfoldSeqTabState` (boxes, slot looks, on, playing box with its start and end bar, waiting jump, preview), refreshed in `sceneTick` and published only on change.
- The playing bar's progress is one pure function of the walk's position and the host beat, drawn in a `TimelineView` like the revert countdown.

**Editing (§2).**
- Bars, next, clear and set-scene go through one root function that writes the boxes inside one undo step. `FourfoldSceneStep.seqBoxes` already carries them.
- The waiting jump lives in the audio unit: `seqJump(box)` stores the box and its bar line. `fourfoldSeqNeed` gains the jump, so the box start is staged for that line; when the line arrives the walk takes the box as its origin. Stop, loop and seek clear it. A pure function in `FourfoldSeq.swift` decides set, replace and cancel.

**Picker and previews (§3).**
- A pure value `FourfoldScenePreview` in `FourfoldScenes.swift`: the kept fields, the active scene, and the slot previewing. Pure functions give the document to save and the document to restore.
- Audio unit: `previewTap(slot)`, `previewLeave(set:)`, `previewKeepAlive`.
  - A preview is a tap as today, logged with a new kind the page adopts with no undo step and no rewrite.
  - While a preview shows, SEQ loads are held (a third reason beside random and lock).
  - Leaving with SEQ on and playing: discard the copy and mark the walk out of step, so the walk's box loads on the next bar line. This reuses what leaving a pause already does.
  - Leaving otherwise: a new director kind, restore. Staged from the copy for the next bar line while playing, applied at once when stopped.
  - `encodeDocument` saves the copy while a preview shows.
  - `resetSceneRuntime` discards the copy and closes the picker.
- Page: the picker's open state is read from the audio unit, so every exit in (d) is one call. Undo and redo are dimmed while it is open.

**VoiceOver (§4)** as written, words in the layout file.

**Main files:** `Derivations.swift` (the tab case), `FourfoldSeq.swift`, `FourfoldScenes.swift`, `FourfoldAudioUnit.swift`, `ScenesPanelViews.swift`, `ScenesPanelLayout.swift`, new `SeqPanelLayout.swift` and `SeqPanelViews.swift`, `EuclideousPage.swift`, `FourfoldRootView.swift`, `EuclideousSettingsSheet.swift`, `project.yml`.

## Build order

One landing on main per slice.
1. Findings saved to `Docs/`, with the ferry.
2. The tab and boxes (test 1). On the iPad after this slice.
3. Editing and the waiting jump (tests 2–5).
4. The picker and previews (tests 6–10). The riskiest slice.
5. VoiceOver; then remove the SEQ switch from the cog (SEQ TEST stays).

**Estimate:** about five hours of my time, mostly builds and test runs.

## Where this may differ from what you expect

- **Box contents are tight.** At 390 × 332 a box is about 88 × 58 pt. By my estimate "BAR" fits under the number with about 3 pt to spare. I'll measure at every size in the sweep and report any that fail, not shrink the text.
- **The lane cards change during a preview,** since a preview loads the scene for real until you leave.
- **REVERT keeps running during a preview,** on the previewed scene.
- **The box selection is forgotten when you change tabs.** The ferry doesn't say; say if it should be kept.
- **The copy landing back follows RESTART | CARRY** like any tap, so under RESTART the lanes recount from the 4-bar line.
- **Changing the playing box's scene** (the review's open item) is settled by 3.6: the new scene loads on the next bar line when you leave the picker.

## Verification

- Ferry tests 1–10, split as in contradiction 2.
- Existing scene and sequence tests, the 45 no-page checks and the eight app tests must still pass.
- New app tests: preview and back out; set a box's scene; a waiting jump.
- Golden comparison (SEQ off must be identical) and Release `--alloc` at zero, after slices 3 and 4.
- Release build shows no SEQ tab.
- Full suite once before each landing; signed Debug build to EchoPad after slices 2, 3 and 4, before the long checks.

**For Paul on the iPad:** how the boxes read at arm's length; the jump blink and its timing; previewing by ear under NOW and BAR; leaving the picker with SEQ on and off; saving in AUM during a preview and reloading.
