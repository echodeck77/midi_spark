# Reply to Claude desktop: SEQ MODE

From Claude Code, 20 Dec 2026, for Paul to carry back. Read against main at `6f23d311`, which holds all of SEQ v2 and its review fixes. The ferry is saved as `Docs/ferry-seq-mode.md`. **Nothing is built.**

**Short version.** §1 to §5, §7 and §8 can be built, and nothing in them can land off a bar line. Four things matter most:

1. **§5 fits the code better than what it replaces.** PLAY RIFF, PLAY STACK and the output masks are already scene fields, so a row start already rewrites them. A row's override is one more write in the same load. No new code runs on the render thread.
2. **A lane card's PLAY button is not one switch.** It can light a note, create a second drum, start the lane and change the header master. A row cannot do "the same act" literally (D19).
3. **FROM as written is a large engine change.** The riff grid and the key are single for the whole plug-in. A smaller FROM costs almost nothing, because it rides §5's write (section 4, D23).
4. **The real frames are smaller than the ferry's.** The list shows nine rows, not nine and a half, and HOLD on the SEQ tab comes out 37.7 pt wide (D22).

Six questions for Paul are in section 7, D18 to D23.

**A correction to my own earlier replies.** I told you a lane "muted from its lane card" survives a row change (D1; amendment 1 reply, section 1; the consolidated ferry's summary). That is true only of the lane PLAY switch on the MIX panel. The lane cards carry PLAY RIFF and PLAY STACK, which are scene fields, and every row start has always rewritten them. §5 removes the confusion.

---

## 1. Files and decisions you named

- `claude/ferry-seq-editor-play.md` and its amendment are `Docs/ferry-seq-v2.md` and `Docs/ferry-seq-v2-amend-1.md` here.
- Paul's decisions number seventeen, not eleven, plus one from today.
  - D1 to D11 are in `Docs/ferry-seq-v2-reply.md`. (`Docs/ferry-seq-v2-ux-review.md` is the twelve UX changes, not the decisions.)
  - D12 to D17 are in `Docs/ferry-seq-v2-amend-1-reply.md`.
  - 20 Dec: arming REC opens the editor at once. Your 1.1 agrees.
- All of them are folded into `Docs/ferry-seq-v2-consolidated.md`, which is the text I audit against, with yours on top.

## 2. Where the ferry disagrees with a decision

| Ferry | Decision | What I will do |
|---|---|---|
| 3.4, 3.6, 8.1, 8.2: a row whose next is itself reads "HOLD" / "holds" | D5: it reads "LOOP"; HOLD is the latch only | Not named by the ferry, so reported, not overridden. See D18. In SEQ mode the HOLD latch button and a "HOLD" row would be on screen together, meaning two different things. |
| §5 replaces "the live lane mute" | D1: the mute is the lane's PLAY | Named, so §5 wins. The MIX panel's lane PLAY stays as it is: outside scenes, never written by a row. |
| 1.3 lists what closes the editor | D6: a tap on the lane tab strip closes it. D10: random mode, lock mode and Compact close it, disarm REC and release HOLD | Read as additions. D6 and D10 stand, and so does "one overlay at a time": opening HARMONY, presets or settings closes the editor (`UI/EuclideousPage.swift:3007`). |
| 4.4: a long press does nothing in the grid | D8: a long press does nothing while a preview shows | Agrees, and goes further. D8 has no case left on the SCENES tab, which is never a picker now. |
| 4.1: the bar is 30 tall, its cross 44 wide | D17: 44 × 30 accepted | Agrees. REC gains: on the SEQ tab it is 44 × 44. |

D2, D3, D7, D9 and D11 to D16 are untouched.

## 3. Where the ferry disagrees with the code or the consolidated ferry

**Frames** (the page is three equal columns in landscape, `Engine/Derivations.swift:5783`):

| Ferry | Real, landscape reference | Real, portrait reference |
|---|---|---|
| Lane area 753 × 646 | The editor covers the lane cards' block, 769.3 × 610. The lane tab strip stays above it (D6) | 782 × 611.3 |
| Right column 390, panels 14 apart | 380.7, panels 8 apart | Two columns of 387 |
| Bottom-right panel 332 tall | 319 | 319.7 |
| Riff panel "about 390 × 300" | 380.7 × 319. The two right-hand panels are the same box | 387 × 319.7 |

In portrait the riff panel is bottom-left and the SEQ panel bottom-right, so the SCENES grid sits beside the SEQ tab, not above it.

**Sizes that follow:**

| Piece | Size | Note |
|---|---|---|
| Row list | 312 × 532 (ferry: 568) | Exactly nine rows of 59 in view, and the 28 pt fade covers half of row 9. Test 6's "568" becomes 532. |
| Inspector | 416.3 wide after its 16 padding | LENGTH pill 294.3, its value 110.3; NEXT 112 |
| Lane strips | about 102 tall each | Two 44 lines and the 2 between need 90. Fits. |
| PLAY button | 227.3 wide without FROM, 161.3 with (ferry: about 131) | Nothing under 120 |
| SCENES grid tiles | 84.7 × 59.75 | The ferry gives the panel no padding. I assumed 12, as the tabs have. |
| Transport: HOLD | **37.7 wide** in landscape (ferry: about 47), 44.0 in portrait | Under 44. See D22. |
| Ribbon | about 640 wide | Sixteen segments at the 18 minimum need 333. Fits. |

**Other differences:**

1. **Output tokens (3.9).** The token has three routing looks, not four: routed, not routed, and one muted-output look. A token that is not routed ignores the output's mute (`Engine/EmitterToken.swift:68`, `:122`). Routing circles are drawn at 22 and 28 today; 36 is the MIX emitter's size and can be used.
2. **Token mutes on a row that is not playing.** The outputs' mutes (the MUTE tab) are a scene field. I will show the row's own scene's mutes, so the token shows the row as it will play. My reading.
3. **Thumbnails (3.4, 4.2).** "Bars 5 tall" is a third size: the built ones are 3 and 2 (`Engine/ScenesPanelLayout.swift:47`). Same drawing function, one more size.
4. **Ribbon (3.2).** A segment 18 wide cannot hold "16↩". As built, the mark is left out of a segment too narrow for it; the digits always show.
5. **NEXT (3.6).** "The following row when none is set" is not always right: after the last filled row the walk goes back to the first, and it skips rows that cannot play. The pill and VoiceOver will name the row the walk really plays.
6. **The riff panel (1.2).** It holds more than the grid: the chance editor and a second indicator layer are mounted on the same frame (`UI/EuclideousPage.swift:2237`, `:2310`). All of it is unmounted while the editor is open and comes back unchanged, because its state is page state.
7. **The picker's exits.** Today a preview ends when the bottom-right panel leaves the SCENES tab (`UI/EuclideousPage.swift:2130`). With the picker in the grid and the panel on SEQ, that rule is re-pointed at the editor closing.
8. **Now tile (7.4).** As built it shows bars left, counting down. Yours shows the bar the row is on, counting up. I will build yours. Flag for Paul: it reverses the number a player watches. Also "/ 12" is a length without BAR, against your 2.2; I read "BAR 3 / 12" as one item with the key in front.
9. **Now tile's lane quarters.** As built they dim on the MIX panel's lane PLAY (`UI/EuclideousPage.swift:13840`). Yours shows each part as the row plays it. A lane stopped on the MIX panel will still dim its quarter.
10. **§9 "macOS target, Derivations.swift".** As in every earlier ferry, tests that need the real audio unit (7 to 11) go in the no-page test host and the app tests. The pure functions go in the SEQ engine files, which the macOS target already sees, not into `Derivations.swift`.
11. **The list as a scroll view.** "Never moves while a finger is on it" has no direct signal on iOS 15. I will hold back a scroll while a touch is tracked and apply it when the touch ends. Owed on the iPad.
12. **Ending a take from the SCENES tab.** With REC only on the SEQ tab, stopping a take played from the SCENES tab is two taps (SEQ, then REC), or a stop of the transport. Arming also covers the lanes again; seeing them while recording takes three taps (REC, back, SCENES). Flag for Paul, since the first UX review moved REC to SCENES for this reason.

## 4. FROM: the cost report (6.7)

**(a) What is single today.**

| Thing | Today | Where |
|---|---|---|
| Riff grid | One for the whole plug-in, in two forms: the MONO riff and the POLY riff, with one MONO \| POLY switch. Every lane walks it. | `Engine/Models.swift:4750`, `:4766` |
| STACK grid | Not single. It is each lane's own lit notes, a lane field. | in `EuclidLine` |
| Key | One | `Models.swift:4883` |
| Chord grids | Two, each with one playhead. A lane chooses CHORDS 1 or CHORDS 2 among its inputs. | `Models.swift:5042` |

A second set for one lane means a second riff (both forms), a second key, and two more chord grids with two more playheads.
- **Engine.** The snapshot holds one riff, one key and two grids. Pool building, the riff walk, the chord playheads and the restart schedule all read them as page-wide values, in the three largest engine files. Every one of those reads would need a per-lane choice. I have not counted them.
- **Render thread.** Fixed-size additions, so no allocation, but more work in every window. The golden output must stay identical when no row uses FROM.
- **Saved data.** Small: the row's lane and source slot. The second set is read from the slot at the row start and is never in the document. So a session saved mid-row reopens with the borrowed lane on the row's riff until the next row starts.
- **Two contradictions inside 6.3.**
  - MONO | POLY stays the row's, but the borrowed riff grid comes from a scene that may be in the other mode. An 8-column riff cannot be walked as a 16-column one.
  - A chord grid's ADVANCE and RESTART can follow a lane's rhythm. A borrowed grid would follow the row's lane, not the lane it followed in its own scene, so the progression would move differently from the source.

**(b) Can the two chord grids carry it?** Only when the row's three lanes and the borrowed lane use two grids or fewer between them. Not in general, and the riff and the key are not covered at all. No.

**(c) Displays.**
- Riff panel and rails: show the row's riff. The borrowed lane's arrow would be walking a grid that is not on screen, so it would have to be hidden.
- HARMONY page: shows the row's key and chords.
- INPUTS tab: the borrowed lane's pool would be computed from the row's key and chords, so it would be wrong unless it reads the second set.
- Lane cards' NOW rows: read the notes that really sound, so they stay true.
- Strips: read the lane's own rhythm, which is borrowed whole, so they stay true.

**(d) REVERT, "edited", undo.** The baseline becomes the row's scene, plus the borrowed lane, plus the second set, plus §5's overrides. A capture during such a row would save a scene that never sounded: the borrowed lane over the row's riff, key and chords.

**(e) Notes out of time or stuck.** Landings already swap a whole prepared state on the bar line and close sounding notes, and a second set would ride the same swap. The risk is a missed read: one lane playing in the wrong key or riff for a row, which no stuck-note test catches.

**(f) The smaller version.** The lane brings its own lane fields only: its rhythm, STACK notes, inputs choice, octaves, outputs, PLAY switches and the rest of the lane's own settings. It plays the row's riff, key and chords.
- **Cost: almost none.** It is §5's write again: the source slot's lane is laid over the row's scene before the load is prepared (`Engine/FourfoldAudioUnit.swift:475`). No engine read changes, and nothing new runs on the render thread.
- **Every display is true,** because the document then holds exactly what plays.
- **Catches:** lane fields that name other lanes (riff source, reset chains) name the row's lanes; a DRUM lane borrowed into a MELODIC scene needs checking by ear; a capture during the row saves the hybrid, which here is honest.
- **What you hear:** the borrowed lane's rhythm and shape over the row's harmony. For a drum lane that is nearly everything.

**(g) Size.** Guesses, in my working time including checks:
- §1 to §5, §7 and §8: about 8 hours.
- The smaller FROM: about 3 hours more.
- The full FROM: 15 to 25 hours in three or four slices, with Paul's ears needed between them. It would be the riskiest engine change since scenes.

**Recommendation:** build the smaller version, hear it, then decide whether the full one is still wanted. See D23.

## 5. §5 in the code

**Fields** (all inside the lane, which is a scene field whole except the MIX lane PLAY and the unused MASK, `Engine/FourfoldScenes.swift:44`):

| Switch | Field | Note |
|---|---|---|
| PLAY RIFF, PLAY DRUM | `riffOn` (`Models.swift:393`) | |
| PLAY STACK | `notesOn` (`:592`) | Reads on only with at least one stack note lit (`Derivations.swift:6115`) |
| PLAY KIT | `swapOn` and `notesOn` together (`EuclideousPage.swift:3943`) | |
| RIFF / DRUM outputs | `riffOutMask` (`Models.swift:352`) | No stored mask means the lane's own output; a DRUM lane's is A |
| STACK / KIT outputs | `notesOutMask` (`:353`) | |

- **Writers.** PLAY: `cardBackToggle` (`EuclideousPage.swift:3816`). Masks: `euclideousPartOutToggle` (`Derivations.swift:14167`), used by the INPUTS, RIFF and STACK tabs and the drum output rows. Each is one undo step.
- **5.7.** A mask may be all off. It is stored as 0 and the part is silent.

**What a lane card's PLAY button does besides its flag** (`EuclideousPage.swift:3816` to `3856`):
1. PLAY STACK on, with no stack note lit, lights the lowest note.
2. PLAY KIT on creates the second drum.
3. Any part turned on also starts the lane (the MIX lane PLAY).
4. With the header master off, turning a part on turns the master on and, on a melodic lane, turns that part off on every other lane.
5. A hold is a momentary solo.

So 5.6's "the same act as pressing the lane's own button" cannot be literal. See D19.

**Where the write joins the load.** `stageScene` lays the slot's fields over the document and builds what the render thread will swap to (`FourfoldAudioUnit.swift:467`, the write at `:475`). `commitScene` writes the same fields into the document after the landing (`:502`). The row's overrides are laid over the slot's lanes before both, in one function. 5.10 then holds by construction; the allocation audit will confirm it.

**The baseline (5.4) is new work.** "Edited" compares the document with the active slot (`FourfoldScenes.swift:206`), and REVERT lands the active slot. Neither knows a row.
- Both will read "the slot plus the overrides the last row start wrote", held in the audio unit. A hand load clears it.
- The take rule D13 ("an unedited scene is playing") reads the same value.
- I will save one small field with it, so a session saved mid-row does not reopen showing "edited". My reading.

**Undo (test 10).** A tap on the playing row is a row edit and a live lane edit in one step. Today those are two kinds of step: a row start takes back live edits but leaves row edits in place. A step holding both is new. After its row has ended, undoing it must put back the row's value and leave the lanes alone. The last review found most of its faults in this history code, so it gets the most tests.

**Field names (5.9), proposed:** each row gains `play` (eight parts: none, on or off) and `outs` (eight parts: none, or a mask 0 to 15). A row without the keys reads all none, which is test 15 with no migration.

## 6. What can lose work or land out of time

**Lose work**
1. **A capture during a row with overrides.** Capture saves what is sounding. Capturing into the row's own slot would bake the row's switches into the scene, for every row that uses it. See D20.
2. **Changing a row's scene.** The ferry does not say what happens to the row's overrides. Kept, they apply to lanes they were not set for; a lane may be MELODIC in one scene and DRUM in the other. See D21.
3. **The grid has two meanings.** With nothing selected a tap loads a scene (one undo step); with a row selected the same tap previews, and a second overwrites the row. Only the 30 pt bar tells them apart. After a set the selection moves on, so the grid stays in picking until the cross.
4. **A press on a lane card is overwritten at the next row start (5.5).** This is true today as well; with §5 the cards will also visibly change at row lines.
5. **Nothing else new.** Previews keep their copy; hand loads are one undo step; old sessions need no migration.

**Out of time**
1. **Row-start values land on the bar line,** inside the same swap as the scene.
2. **An inspector tap on the playing row lands at once,** off the line, exactly as the lane's button does today.
3. **The last 60 ms before a row.** A row start is prepared ahead of its line. A row's override toggled after that rebuilds the prepared start. Inside the last 60 ms it is too late: the old value lands on the line and the new one is written just after it.
4. **Outputs switched at a row line with a note sounding.** No new path: masks are scene fields, so scene landings already do this, and note-offs are counted per output.

## 7. Questions for Paul

**DECISION D18. A row whose next is itself: "LOOP" or "HOLD"?**
Recommended: LOOP in the list and the NEXT pill, "∞" in the ribbon, "loops" in VoiceOver (D5 as it stands). HOLD is then only the latch button, which is on screen at the same time.

**DECISION D19. What may a row's PLAY do beyond the flag?**
Recommended:
- A row stores and writes the part's own flag only.
- Turning a part on also starts the lane, as the card's button does.
- It never lights a stack note, never creates a second drum, and never touches the header masters.
- A STACK with no note lit, or a KIT with no second drum, draws empty and takes no tap: the row has nothing to turn on.
- With the header master off the part stays silent, and the button shows the card's "held by the header" look.

**DECISION D20. A capture while a row with overrides is playing.**
- (a) Recommended: the slot keeps its own value for any switch the row set and you have not touched since the row started. Your other edits are saved.
- (b) Save what is sounding, the row's switches included.

**DECISION D21. Setting a new scene on a row that has overrides.**
Recommended: the overrides are cleared, in the same undo step.

**DECISION D22. HOLD is 37.7 pt wide in landscape.**
Recommended: BAR | END at 96 instead of 104, which gives HOLD 45.7. "BAR" and "END" still fit.

**DECISION D23. FROM (your 6.7).**
- (a) Recommended: the smaller version, then decide on the rest by ear.
- (b) The full version as written, after the two contradictions in 6.3 are settled.
- (c) Neither for now.

## 8. Smaller readings (say if any is wrong)

- The SCENES grid's panel has 12 padding.
- Row contents are 10 apart.
- An override on a locked lane applies: PLAY and outputs are not lock fields. Lock mode closes the editor anyway (D10).
- A take records scene changes only, so its rows have no overrides (5.8), and lane presses during a take are not recorded.
- With a take running, the list follows the row being written; otherwise it never follows playback, so a playing row below row 9 is shown by the ribbon only.

## 9. What happens next

On Paul's answers I will plan and build in your order: the findings, then §5's model and engine with its tests, then §1 and §4, §3, §7 and §8. §6 waits for D23.
