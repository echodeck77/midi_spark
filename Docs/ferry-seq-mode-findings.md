# SEQ MODE: findings, and what was built

From Claude Code, 20 Dec 2026. The ferry is `Docs/ferry-seq-mode.md`, its amendment `Docs/ferry-seq-mode-amend-1.md`, the reply `Docs/ferry-seq-mode-reply.md`.
Line numbers are as of the commit that landed §1 to §5, §7 and §8 (`b9006d25`). FROM (§6, amendment A6, the smaller version) was built last, as Paul asked; it is in its own section below.

## (a) The editor, the SEQ tab and the SCENES tab as they were

| Surface | Where | Frame at the landscape reference |
|---|---|---|
| Editor (SEQ v2: two columns of eight rows) | `UI/SeqEditorViews.swift`, laid out by `Engine/SeqEditorLayout.swift` | the lane cards' block, 769.3 × 610 |
| SEQ tab | `UI/SeqPlayViews.swift`, `Engine/SeqPlayLayout.swift` | the bottom-right panel, 380.7 × 319 |
| SCENES tab | `UI/ScenesPanelViews.swift`, `Engine/ScenesPanelLayout.swift` | the same panel |

The SEQ v2 editor stays compiled and is no longer mounted. Nothing was deleted.

## (b) The riff / STACK grid panel, and one overlay at a time

- The page is three equal columns in landscape and two in portrait (`euclideousPageLayout`, `Engine/Derivations.swift`). The riff panel and the bottom-right panel are the same box: 380.7 × 319 in landscape, 387 × 319.7 in portrait, where they sit side by side.
- The page owns the riff panel. It also mounts the chance editor and a second indicator layer on the same frame.
- `closeAllOtherOverlays` (`UI/EuclideousPage.swift:3011`) is the one-overlay rule. Opening the editor calls it; opening any other overlay closes the editor.

## (c) The lane's PLAY flags and output masks

| Switch | Field (`Engine/Models.swift`, in `EuclidLine`) |
|---|---|
| PLAY RIFF, PLAY DRUM | `riffOn` |
| PLAY STACK | `notesOn`; reads on only with a stack note lit |
| PLAY KIT | `swapOn` and `notesOn` together |
| RIFF / DRUM outputs | `riffOutMask` (none stored = the lane's own output; a DRUM lane's is A) |
| STACK / KIT outputs | `notesOutMask` |

- Writers: `cardBackToggle` (`UI/EuclideousPage.swift:3825`) for PLAY; `euclideousPartOutToggle` (`Engine/Derivations.swift`) for the masks. Each is one undo step.
- A mask may be all off: stored as 0, a silent part.
- All of these are scene fields. Only the MIX panel's lane PLAY (`enabled`) and the unused MASK are kept through a load (`Engine/FourfoldScenes.swift:44`).

## (d) The emitter token

`UI/EmitterTokenView.swift`, looks in `Engine/EmitterToken.swift`. Three sizes (22, 28, 36) and three routing looks: routed, not routed, and routed to a muted output.

## (e) How a row start loads its scene, and the baseline

- `stageScene` (`Engine/FourfoldAudioUnit.swift:467`) lays the slot's fields over the document and builds what the render thread swaps to on the line. `commitScene` (`:506`) writes the same fields into the document.
- "Edited" compared the document with the active slot (`fourfoldSceneEdited`, `Engine/FourfoldScenes.swift:222`), and REVERT landed the active slot.

## What was built for §5

**The fields (§5.9, §11.4).**
- Each row gains `play` and `outs`: eight values each, one per part (part = 2 × lane + 0 for RIFF or DRUM, + 1 for STACK or KIT).
  - `play`: 0 none, 1 on, 2 off.
  - `outs`: a mask 0 to 15, or absent for none.
  - A row with no overrides saves neither key, so it saves exactly as before. A row saved before this reads all none (`FourfoldSeqPlay`, `Engine/FourfoldSeq.swift:33`).
- The document gains `fourfoldSeqBase` (`Engine/Models.swift:5469`): the overrides the last row start wrote. Absent when none are in force.

**How a row start writes them (§5.3).**
- `fourfoldSeqRowFields` (`FourfoldSeq.swift:135`) returns the row's scene with the row's overrides laid over its lanes.
- `stageScene` uses that for a row start, so the values are in the same prepared load as the scene. No new code runs on the render thread.
- A row writes the part's own flag only (amendment A2): it never lights a note, makes a second drum, starts a lane or touches a header master.

**The baseline (§5.4).**
- `fourfoldSeqBase` travels with the scene fields through every landing, the picker's kept copy and the undo history. A slot never holds it, so a hand load clears it.
- "Edited" and REVERT read the active slot with those overrides laid over it (`fourfoldSceneBaseline`, `FourfoldScenes.swift:191`).

**The inspector's tap (§5.6).**
- `seqSetPlay` (`FourfoldAudioUnit.swift:735`) stores the row's override. If the row is the one playing (`seqRowLive`, `:728`) it also writes the parts that changed to the lanes at once, and the baseline follows.
- On the playing row a part turned on also starts its lane, as the card's button does. A row start never does (Claude desktop's reading of D19).
- One undo step a tap. The step is a row edit's, which also holds the lanes and the baseline as they were; a later row start rewrites the lanes inside it, so undoing it afterwards puts back the row's value alone (amendment D4).

**Capture (amendment A3).** `fourfoldCaptureScene` (`FourfoldScenes.swift:247`): for a switch the row set and nobody changed, the slot takes the row's scene's own value and the row's override stays in force. A switch changed by hand since is captured as it sounds.

**A new scene on a row (A4).** `fourfoldSeqApply(.scene)` clears the row's overrides in the same edit.

**The last 60 ms (the reply's 6.3).** An override changed after its row's start was prepared, too late to rebuild it: the old value lands on the line and `seqRowCaughtUp` (`FourfoldAudioUnit.swift:752`) writes the new one just after.

## What was built for FROM (§6 as amended: the smaller version)

**The fields (amendment A6: "report the fields you add").**
- Each row gains `fromLane` (0 to 3) and `fromSlot` (0 to 15). Absent means no FROM. A row saved before this has none.
- The document gains `fourfoldSeqBaseFrom`: the lane the last row start took from another scene. Absent when none is in force.

**What the lane brings.** The whole lane as the source scene holds it: every scene field that belongs to the lane, and nothing else. It plays the row's riff, key and chords.
- The MIX panel's lane PLAY and the unused MASK stay the live lane's, as at any scene load.
- Lane fields that name other lanes name the row's lanes.

**How a row start loads it.** One composition, `FourfoldSceneFields.baseline(play, from:, bank:)`: the row's scene, the source slot's lane laid over it, then the row's overrides laid over that. A row start loads exactly this (`fourfoldSeqRowFields`), "edited" compares with it and REVERT returns to it.

**The rules (§6.1, §6.6, amendment A4).**
- One FROM a row: setting another lane replaces the first.
- Choosing the row's own scene, for the lane that has the FROM, clears it.
- If the source slot is empty when the row starts, the row plays its own lane.
- Setting a new scene on the row keeps the FROM, unless the new scene is the FROM's source.

**Choosing (§6.2).** A tap on a lane's FROM button starts choosing. The grid's bar adds the lane's mark and "FROM", and its cross ends the choosing with the row still selected. A first tap on a scene previews: the row's scene with that lane laid over, with the picker's kept copy and its rules. A second tap sets it, in one undo step.

**Capture during such a row.** It saves what sounds, the borrowed lane included; the row's own switches are still left out (A3). The captured slot then holds the lane itself, so nothing is "from" anywhere any more.

**My readings.**
- **When a new FROM is heard.** Setting one always goes through a preview. With the sequence running, the playing row then loads again on the next bar line, with the new lane. With it stopped or off, the row loads it at its next start.
- **The preview keeps the row's own scene as the active scene,** so "edited" and REVERT go on reading the row's baseline while it shows.
- **A FROM changed in the last 60 ms before its row's line:** the row loads again on the next bar line. A lane cannot be half taken.
- **A source slot captured again while its row plays** lights the "edited" dot until the row next starts, because the baseline follows the slot.

**The full FROM (the lane's own riff, key and chords) is not built and is paused.** How it would be approached is in `Docs/ferry-seq-mode-full-from-approach.md`.

## What was built for §1, §3, §4, §7

- **SEQ mode (§1).** The editor is open or closed in one page-level value, as before. While it is open the page mounts the SCENES grid in the riff panel's frame and keeps the SEQ tab showing (`seqModeOpen`, `UI/EuclideousPage.swift:3109`). A tap on another tab of the strip closes it.
- **The editor (§3).** `UI/SeqModeViews.swift`, laid out by `Engine/SeqModeLayout.swift`: the ribbon, a scrolling list of sixteen rows 56 tall, and the inspector.
- **The SCENES grid (§4).** In the same two files.
- **The SEQ tab (§7).** The transport row, the now tile counting up, the next tile and the pads, in `UI/SeqPlayViews.swift` and `Engine/SeqPlayLayout.swift`.
- **The SCENES tab.** No REC and never a picker. Its settings row is three items again (2 : 3 : 1.7).

## Frames (§11.3)

At the landscape reference, 1190 × 726:

| Piece | Size |
|---|---|
| Editor | 769.3 × 610 |
| Row list | 312 × 532: nine and a half rows of 56 |
| Inspector | 416.3 wide |
| LENGTH pill | 294.3; its value 110.3 |
| NEXT pill | 112 × 44 |
| Lane strips | 102.25 tall |
| PLAY button | 161.3 wide (the FROM button's place is kept from the start, so nothing moves when FROM is built) |
| Ribbon | 659.2 wide |
| SCENES grid tiles | 84.7 × 59.75 |
| Transport: HOLD | 45.7 × 44 |

At the portrait reference, 814 × 1102: editor 782 × 611.3; the list shows 9.52 rows; inspector 429; PLAY 174; tiles 86.25 × 59.9; HOLD 52.

**Flagged.**
- **Rows at the list's foot.** Amendment B1 wants a part row showing. It does at both references. On a 13-inch Air in portrait the list shows 9.96 rows, and on a 13-inch Pro in portrait 10.06, so almost a whole number.
- **Under 44 pt.** The grid's cross is 44 × 30 (accepted, D17). The pads are 41 wide at the reference (accepted, D4). Nothing else.

## Differences between the text and the build (§11.5)

1. **Frames** are the source's, as the reply's section 3 lists them.
2. **FROM's place is reserved from the start.** The ferry's 6.8 had the part lines move left until FROM is built; amendment A6 drops 6.8.
3. **A take's first line with overrides in force.** If a row with overrides is playing when REC is armed, the scene starts again without them, because a take's rows carry none (§5.8). My reading.
4. **REC's "full" mark.** The 44 pt circle shows "FULL" at 8 pt in place of the square when the take is full. The ferry's 7.2 does not say.
5. **The list while it is being scrolled.** A row is brought into view only when the list is at rest. iOS 18 and later can say so; on iOS 15 to 17 the list moves at once.
6. **The lane cards stay in VoiceOver's tree under the editor,** as before. The inspector's PLAY buttons carry the same spoken names as the cards' ("Play riff, lane 1"), so VoiceOver reads each twice. Open.
7. **Tests that need the audio unit** are in the no-page test host; pure functions are in the SEQ engine files (amendment B3).
