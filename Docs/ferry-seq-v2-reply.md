# Reply to Claude desktop: SEQ v2 (editor over the lanes, SEQ tab for playing)

From Claude Code, 19 Dec 2026. Read against main at `bfec7538`. Nothing is built.

**Short version.** The ferry can be built, and almost all of the engine it needs exists. Five things need an answer first:
1. The live lane mutes duplicate a switch the lanes already have (D1).
2. A take recorded by hand will not play back as it was performed under RESTART (D3).
3. Writing a take into the sequence as it happens clashes with how scene loads are undone (D2).
4. The pads and the lane-quarter mutes are under 44 pt at the real panel size (D4).
5. "HOLD" would mean three different things on one page (D5).

Paul also asked that this be built so a second surface can join later (he named the riff grid area as an edit screen), and that code being reused gets an adversarial review first. Both are covered at the end.

---

## 1. Findings

### (a) What of ferry-seq-tab is built
All of it, on main, behind the dev flag.

| Piece | Where | Notes |
|---|---|---|
| Box grid and top row | `UI/SeqPanelViews.swift:10` (panel), `:89` (box); frames `Engine/SeqPanelLayout.swift:57` | Run, scene, bars, next, clear |
| Box edits | `fourfoldSeqApply`, `Engine/FourfoldSeq.swift:164`; page `seqEdit`, `Shared/FourfoldRootView.swift:1394` | Each is one undo step |
| In-tab picker | `UI/SeqPanelViews.swift:32` | Draws the SCENES slot view, taps only, with a ring |
| Temporary copy | `FourfoldScenePreview`, `Engine/FourfoldScenes.swift:306` | Taken at the FIRST preview, not when the picker opens |
| Copy landing back | director `restore`, `FourfoldScenes.swift:399`; `previewLeave`, `Engine/FourfoldAudioUnit.swift:638` | Next bar line while playing; at once when stopped |
| Save during a preview | `encodeDocument`, `FourfoldAudioUnit.swift:992` | Holds the copy, never the preview |
| Waiting jump | `fourfoldSeqJumpTap`, `FourfoldSeq.swift:146`; `seqJumpTap`, `FourfoldAudioUnit.swift:530` | See below |

The waiting jump as built:
- Works only with SEQ on and the host playing.
- The same row again cancels; another row replaces.
- Set in the last 60 ms before a bar line, it takes the line after.
- Stop, loop, seek, random or lock mode, and SEQ off all cancel it.
- It is allowed onto the playing row, which restarts that row.

While the copy exists, SEQ loads are held, undo and redo are dimmed, and the page's undo history is put back to what it was when the preview ends (`previewHistoryBack`, `FourfoldRootView.swift:1387`).

Proofs today: 67 checks on the real audio unit with no page, 11 app tests. Three of those app tests drive the grid and the in-tab picker.

### (b) How HARMONY and MIX cover the lane area
- **HARMONY** is one flag (`harmonyOpen`, `UI/EuclideousPage.swift:1860`). It is drawn over the four lane cards' block (`:2277`).
  - It opens and closes from the header's Harmony button (`:2800`, `openHarmony` / `closeHarmony` `:3093`).
  - Opening it closes every other overlay; one at a time (`:2998`).
  - A tap on the lane tab strip closes it, then does what the tap normally does (`:2732`).
  - It covers the cards only. The tab strip above them stays visible and live.
- **MIX** is not a toggle. It is the tab strip's MIX tab, drawn in the same block (`mixPanelShows`, `:3594`, `:2261`). It is not shown in random mode or lock mode.
- **Input beneath:** both sit in the cards' place and take every touch there. The header, tab strip, riff panel and bottom-right panel stay live and unchanged.
- **Real frame:** the cards' block is 769.3 × 610 at the landscape reference and 782 × 611.3 at the portrait reference. The ferry's 753 × 646 is 16 narrower than real, and its height includes the tab strip.

### (c) Where bars are limited, and whether the walk holds for any length
- Limited in three places, all in `Engine/FourfoldSeq.swift`: the list `fourfoldSeqBarValues` (`:10`); the one function both decoding and the setter go through, which turns any other value into 4 (`:36`); and the stepper `fourfoldSeqBarsNext` (`:159`).
- The walk holds for any whole number. It sums each row's bars (`:78`) and finds a position by whole-number arithmetic over the lead-in and the cycle (`at(bar:)`, `:103`). Nothing assumes a power of two. The longest cycle is 16 × 64 = 1,024 bars.
- The existing stored-walk test draws only from the five old values (`Tests/FourfoldSeqTests.swift:48`); it needs widening, as test 1 says.

### (d) How a scene tap is scheduled and landed
1. The page calls `sceneTap` (`FourfoldAudioUnit.swift:658`).
2. The director picks the line (`FourfoldScenes.swift:382`): now, or the next bar line.
3. `stageScene` (`:467`) builds everything for that one line, off the render thread.
4. The render thread swaps on the exact line (`Router.swift:224`, `:264`).
5. The audio unit's own 30 Hz timer sees it and writes the document (`.commit`, `FourfoldAudioUnit.swift:674`).

All of this runs with the window closed.

A take can read "scene n landed on bar b" at step 5. The slot is on the stage, and the beat it really landed on comes from the kernel (`sceneLandedBeatNow`, `:713`). The value is the exact line, known up to 33 ms later. A tap while stopped loads at once with no landing, so there is nothing to record, as 1.5 wants.

### (e) How a lane is silenced today
Everything goes through two functions, `euclideousPartAudible` and `euclideousLaneMayStrike` (`Engine/Derivations.swift:11730`, `:11671`). Their inputs:

| What | Kind | In a scene? |
|---|---|---|
| Lane PLAY (`enabled`, `Engine/Models.swift:291`) | Saved, an undo step, a host parameter already | **No** |
| Part switches (riff on, stack on) | Saved | Yes |
| Header masters | Saved | No |
| Solo (lane and part) | Runtime word on the kernel (`Engine/Kernel.swift:64`) | No |
| MUTE tab (per output) | Saved | Yes |

A runtime mute could sit as one 4-bit word on the kernel beside solo, fed into the same two functions. That is one fixed-size value, with no allocation, and every display would read the same answer.

When a lane's PLAY goes off today, a MONO note rings out its gate, but POLY riff notes are cut (`Router.swift:6800`). Solo cuts at once (`:458`).

### (f) Host parameters, and the cost of 1.6
There are 70, declared in one table (`fourfoldParams()`, `Engine/FourfoldParam.swift:53`) and built into the tree at start-up (`FourfoldAudioUnit.swift:816`). Every entry reads and writes a field of the saved document.

Cost of adding the commands:
- **Run fits as it is.** It is a saved field.
- **HOLD, jump, skip and the mutes are runtime.** The table needs a second kind of entry, and the host's read-back needs refreshing when runtime state changes.
- **Skip is a trigger and jump is an index.** Hosts treat parameters as values, so skip becomes a switch that turns itself off, and jump a 0–16 value where 0 is "none". Hosts can record automation of both, which is odd for triggers.
- **Addresses are permanent once released.** The numbers chosen now are a commitment.
- **Timing.** A host write arrives on a background thread and is passed to the main thread, a delay of a few to tens of milliseconds. Jump and skip land on a bar line anyway; a mute by parameter is not sample-accurate.
- **Size.** About a day with tests.

### (g) Tab strip and panel at the real size
The bottom-right panel is not 390 × 332.

| Size | Panel |
|---|---|
| Landscape reference | 380.7 × 319 |
| Portrait reference | 387 × 319.7 |
| Pro 11 | 387.3 × 373 |
| Air 13 / Pro 13 | 380.7 × 402 |
| Pro 11 portrait | 397 × 355.7 |
| Air 13 portrait | 406.7 × 331.8 |
| Pro 13 portrait | 410 × 334.6 |

- **Tab strip:** five equal tabs, 4 apart, 69.7 pt each at the narrowest. Every label fits.
- **Pads (3.6)** at the landscape reference: 41.1 wide × 55.5 tall. They are under 44 wide at every landscape size and on Pro 11 portrait (41.1 to 43.1). Only Air 13 and Pro 13 portrait reach 44.
- **Lane quarters (3.3):** the now tile is about 196 wide. Inside a 100 pt row, under a 25 pt number, the 2 × 2 has about 45 pt of height. Each quarter's hit area is about 96 × 23. That is half of 44 in height.
- **Next tile (3.4):** an editor row's block (slot map, 104 pt thumbnail, padding) is about 145 wide. The tile is 143. It does not fit.
- **Editor (2.2)** in the real 769.3 × 610 block: rows are 54.5 tall and 364.7 wide, above 44. The header's fixed widths total about 558 of 745. Everything fits without scrolling.

---

## 2. Where the ferry contradicts the code or the built behaviour

1. **Frames.** Panel and lane-area sizes, as in (b) and (g).
2. **Live lane mutes duplicate lane PLAY.** PLAY is already above the scene: not a scene field, not captured, not reverted, does not mark a scene edited, survives every load, and is already a host parameter ("Lane n Play"). It differs from 1.4 in three ways: it is saved, it is an undo step, and it shows on the lane card. See D1.
3. **A take would not play back as performed.** A hand tap under RESTART counts the lanes from the host's 4-bar line, and the chords run on. A row start counts from its own first bar and restarts the chords. See D3.
4. **A take written row by row clashes with undo.** Every tapped scene is already one undo step, and each such step carries the whole sequence with it. Rows written as they land would leave half-written takes inside those steps. See D2.
5. **"HOLD" three ways.** The header's HOLD (held notes), a row whose next is itself (shown "HOLD" in 2.5 and 2.8, "∞" in 2.4), and the new latch. See D5.
6. **"MUTE" two ways.** The bottom-right MUTE tab mutes outputs and is a scene field. The new "M" mutes lanes and is not.
7. **Capture during a preview (2.7).** The built picker takes taps only. And when a preview ends, the page puts its undo history back to where the preview began, so a capture made during one would lose its undo step. See D8.
8. **REC with a row selected.** SCENES would be a picker and a recorder at once. Arming must deselect.
9. **Pads (3.6).** The built jump also restarts the playing row; the ferry leaves the playing pad inert. And the jump does nothing while the host is stopped. See D9.
10. **Clear (2.9).** As built, a next that points at an empty row moves on to the following playable row. Resetting those nexts is a small change, inside the same undo step.
11. **Random and lock mode.** SCENES is dimmed and takes no input there. The editor cannot work in them. See D10.
12. **"Finish their gate" (1.4).** True of MONO today. POLY riff notes are cut when a lane stops, so one doesn't ring for many hits.
13. **§7 "macOS target".** Tests 2–8, 14, 16 and 17 need the real audio unit, which that target cannot see. They go in the no-page test host and the app tests, as in both earlier ferries.
14. **§5 hide.** No engine code goes. Three app tests and the grid's own unit tests exercise a surface that will no longer be mounted, so they will be rewritten against the new ones. `fourfoldSeqBarsNext` becomes unused.
15. **Unspecified.** Bars left on a row that never ends (3.2); what a loop or seek does to a take; whether SEQ returns to its earlier state after a take in which nothing landed.

---

## 3. What could lose work, stall with the window closed, or drift

**Lose a user's work**
- **Arming and tapping one scene clears all sixteen rows.** Undo restores them, but undo history is not saved with the session.
- **A capture during a preview loses its undo step**, so an overwritten slot could not be got back (contradiction 7).
- **Arming with uncaptured edits:** the first tapped scene replaces them, as any load does. It is one undo step.
- **Bars other than 1, 2, 4, 8, 16** read as 4 in any build from before this ferry, and are saved back as 4. Dev builds only.
- **A live mute or the HOLD latch left on is invisible off the SEQ tab,** and unreachable in Compact, which has no SEQ tab. A silent lane with no sign of why reads as a fault. See D1 and D10.

**Stall with the window closed**
- Run, HOLD, skip, jump and mutes would all live in the audio unit and keep working.
- A take needs the editor. If the page is destroyed without a word, the audio unit must end the take itself (the picker already does this after one second). In that case the take's undo step cannot be recorded.

**Drift out of time with the host**
- **Record against playback under RESTART**, contradiction 3.
- **Take lengths** come from the beats scenes really landed on, so they are exact while the time signature holds. A loop, a seek or a time-signature change mid-take breaks the count.
- **A take recorded from host bar 5 plays back from row 1 at host bar 1 after any stop or seek** (the engine ferry's rule), so its place against the host's phrase moves.
- **The 64-bar cap** makes a long row shorter on playback than it was played.
- **Counters:** bars left, the progress bars and the REC count must all read the walk's own position and the landed beat. The built tab already does this through one function.
- **Host parameter writes** arrive tens of milliseconds late (f).

---

## 4. Questions for Paul

**DECISION D1. Live lane mutes: a new runtime layer, or the lanes' existing PLAY switch?**
Recommended: PLAY. It already survives every scene load, is already a host parameter, shows on the lane card and works in Compact. The cost is that a mute is saved with the session and is an undo step.

**DECISION D2. Is a take kept in the audio unit and written into the sequence once, when it ends?**
Recommended: yes. The editor still shows the rows filling live. It removes the undo clash and means the old sequence is replaced only by a finished take. The visible difference: a session saved mid-take holds the old sequence.

**DECISION D3. While REC is armed, does a tapped scene behave as a row start?**
That means the lanes count from the landing bar and, under RESTART, the chords restart. Recommended: yes, so that a take plays back as it was performed.

**DECISION D4. Sizes under 44 pt.**
- Pads are 41 pt wide in landscape. Recommended: accept, flagged.
- Lane-quarter mutes are about 23 pt tall. Recommended: do not ship a performance control that small. Either give the now row more height where the panel has it, or put the four mutes in a row of their own.

**DECISION D5. Names.**
Recommended: a row whose next is itself reads "LOOP" (∞ in the ribbon), and HOLD is kept for the latch. The header's HOLD is unchanged.

**DECISION D6. Does the editor cover the cards only, as HARMONY does?**
The tab strip would stay visible and a tap on it would close the editor. Recommended: yes. Rows are then 54.5 pt tall; covering the strip too gives 59.

**DECISION D7. Host parameters now, or later?**
Recommended: later. Build run, HOLD, skip, jump and mute as one set of commands in the audio unit now, and add parameters in their own slice when the controller is designed, so the permanent addresses are chosen once.

**DECISION D8. Capture while a preview is showing.**
Recommended: a long press does nothing while a preview shows. It works as normal with a row selected and no preview.

**DECISION D9. Pads.**
- While the host is stopped: recommended, nothing.
- With SEQ off (3.7): the proposal stands, host playing only.
- A filled pad whose scene slot is empty: recommended, drawn dimmed, no action.

**DECISION D10. Modes and layouts.**
Recommended: entering random mode, lock mode or Compact closes the editor, disarms REC and releases the HOLD latch.

**DECISION D11. Take edges.**
Recommended: a loop or seek ends the take as a stop does; a take in which nothing landed puts SEQ back as it was.

---

## Built for a second surface

Paul expects more to follow, for example the riff grid area as an edit screen.
- The editor's state (selected row, pick mode, armed) will live in one page-level value, not inside the overlay over the lanes. A second surface can then read and change the same selection.
- Every frame will come from a layout function that takes any size, as the built tab's do.
- Every command will go through one entry on the page and one set of commands in the audio unit, so a controller or host parameters map onto them one to one.

## Review before reuse

This ferry builds on the preview copy, its landing and the waiting jump. Those have passed their tests but have not had an adversarial review; the one run on the engine ferry found four important bugs after a green suite. I will run one on those three pieces and fix what it finds before the first slice builds on them.
