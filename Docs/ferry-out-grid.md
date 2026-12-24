# FERRY: OUT GRID (raw text, ratified by Paul 2026-12-24)

Read against the code before anything was changed: `Docs/out-grid-findings.md`. Paul approved the plan on 2026-12-24, and with it these readings, where the text and the code disagree:

1. **An output's mute and its painted cells are one stored value** (§4.2, §5). A mute tap overwrites a painted pattern, as MIX's emitter tap does; OUT remembers the pattern while the page is open, so a second tap puts it back. Saved while muted, the pattern is lost. §5.2's strip shows when
   some cells are muted, not all sixteen.
2. **Compact's buttons are under 32 wide** in windows narrower than 834 pt (§1.5). Compact is a dev-only setting: drawn at the formula's size, nothing shrunk.
3. **The lane's own PLAY switch in MIX (`enabled`)** isn't in the text. A lane stopped by it shows as muted, and a tap on its header starts it, as turning on PLAY RIFF does. Undo skips that switch, as before.
4. **A part whose PLAY or master is off makes no notes** (§4.6), so its buttons are grey and still. Notes held back by an output mute or a painted cell light grey: one new byte on the note feed, the only engine change.

---

```
FERRY: OUT GRID: the MUTE tab becomes OUT, a grid of outputs by lanes that routes, mutes and shows what is sent, in MELODIC and DRUM modes; the DRUM and SEQ tabs go

Ratified by Paul, 2026-12-24, from the "Fourfold OUT grid" canvas (boards "Melodic · all four outputs", "Drums · all four outputs", "Drums · default, all on A"). The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Names come from earlier ferries; search for them, don't trust them. Where source disagrees about an existing value, source wins; report each difference.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Every session, preset and scene saved before this ferry sounds exactly as it does now, until the user changes something. Nothing is converted on load. If anything below can't be built without breaking this, stop and report.

Branch: feature/out-grid, from main. Push it; merge nothing and ship nothing until Paul says. It must not touch the 1.1.0 build in submission.

Paul's aims, from chat: the MUTE grid has little value now that velocity and gate can silence hits, and none on drums, where all four lanes usually leave on one output. He wants its place used to show what each output is sending: outputs down the side, lanes across the top, each button lighting with the rank that plays while still looking like something to press, and routing by tapping. Mutes sit on the edges of the grid. Solo was considered and left out of this version. Nothing should flash harshly. It must have room when all four outputs are in use, and work the same in both modes. Lanes are never mixed: a session is all MELODIC or all DRUM. Labels and values only: no explanatory text anywhere in the interface.

Replaced by this text: MUTE ROLL's tab (claude/ferry-mute-roll.md §4–§7) and consistency pass 1 §4 (its cells). MUTE ROLL §1–§2, the stored mute cells and their engine, stand (§5). The SEQ ferries' tab, editor and entry points are withdrawn (§6). EMITTER TOKEN's drawing and looks are reused as built.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The bottom-right panel: its frame at every layout, its tab strip in release and dev builds, its tabs in both modes, how the chosen tab is remembered, and Compact's combined strip.
(b) Every tab labelled DRUM and every tab labelled SEQ in the two right-hand panels, and which builds show them (§6).
(c) Each part's output mask (riff and stack; on DRUM lanes drum and kit): fields, writers, undo, whether a mask may be empty, and what a sounding note does when its output is switched off.
(d) The PLAY flags and the header's part masters: fields, writers, undo.
(e) The output mute: its field, writers, undo, and what it does to ALL.
(f) MIX's part solo: its audibility function, and how other views dim for it.
(g) The note feed the MUTE roll, KIT grid and STACK grid listen to: whether each event carries lane, part, rank, note, velocity actually sent, note-on, note-off and the outputs it left on; and what it carries for notes that were silenced.
(h) The stored mute cells: field, unit, engine path, and every place they are copied (scenes, presets, undo, host parameters).
(i) The STACK and KIT grids' coloured lane header view and their cell looks, in dark and light.
(j) Where ALT, FILL, RATCH and MONO send notes, and whether any path ignores the part's mask.
Do not guess; report.

Build order, committing at each green step: (1) the findings; (2) capture every golden document's output on unmodified main; (3) the pure functions (§7) with tests 2–4; (4) the grid (§1–§4) with tests 5–9; (5) painted mutes (§5) with test 10; (6) the tabs (§6) with tests 11–13; (7) VoiceOver (§8). Rerun test 1 at every step.

SUMMARY
- The panel's tabs: OUT · RATCH · CC · SCENES, in both modes. MUTE, DRUM and SEQ are gone.
- OUT: rows are outputs A–D, columns are lanes 1–4. Each cell is two buttons: riff | stack, or drum | kit.
- A button lit in the lane's colour is routed. A tap routes or unroutes. As a note leaves there, its rank's slot lights and the button glows for exactly the gate.
- Edges: tap an output or a lane header to mute it.
- No new stored field, and no change to what the engine plays.

§1 LAYOUT (pt, at the panel's 390 × 332 reference; the real frame wins)
1.1 Below the tab strip: a header row 28 tall, then four equal rows sharing the remaining height, 4 between all rows. Leading column 36 wide, then four lane columns sharing the rest, 4 apart. In each column two buttons, equal width, 2.5 apart. Expect rows of about 58 and buttons of about 38 × 58.
1.2 All four rows are always the same height, whatever is routed.
1.3 Lane headers: the STACK and KIT grids' coloured header block (0.1(i)), the same view, 28 tall over its two buttons, showing the lane number only.
1.4 Leading column: per output, a tile the row's height (radius 8, the MUTE tile's fill) with the emitter token at 28, centred.
1.5 Report every frame at every layout. No button under 32 wide or 44 tall; if a layout goes under, report it before shrinking anything. Text never shrinks below 9.
1.6 Compact: OUT takes MUTE's place in the combined strip and fills the panel.

§2 THE BUTTONS
2.1 Hex values are the dark mock-up's. Use the app's tokens, the KIT grid's lit and unlit cell looks as the base in both themes, and report the light values.
2.2 Every button is a raised key, radius 6: a 1 pt highlight along the top inner edge (white at 14%, 6% when not routed) and a 2.5 pt darker lip along the bottom (black at 32%). While pressed it moves down 1.5.
2.3 Not routed: fill #212429, a 1 pt inner border of lane100 at 22%, nothing inside.
2.4 Routed, at rest: fill #1D1F24 mixed 27% towards lane100.
2.5 Slots: one per rank in play, a recess (black at 30%, radius 1.5) 5 in from each side, 3.75 tall at a 4.5 pitch, rank 8 at the top, starting 4.5 from the button's top. Ranks in play: riff, the ranks its walk can read; stack, the lit ranks; kit, the lit kit ranks. A note on any other rank draws its slot while it sounds.
2.6 The main drum has no rank: one recess in the slots' place, 33.5 tall, radius 3.5.
2.7 Label, centred below the slots: the last note that part sent, 10 pt heavy: note name on MELODIC ("E♭3"), note number on DRUM ("36"). For a chord, its highest note. Before any note, blank. #D3D6DC at rest, #FFFFFF lit.
2.8 Gate line, 1.5 above the lip, leading-aligned with the slots: 2 tall, its length the label's note's gate on a log scale from 10 ms to 5 s over the slots' width, never under 2. While the note sounds it grows with it, #F2F4F7; after, it keeps its length at white 34%.
2.9 Slots that repeat a pitch light by rank only, never by matching note numbers.

§3 LIGHT
3.1 A button lights for a note only if that note left on that output from that part. Velocity is the velocity sent.
3.2 The sounding slot fills to velocity ÷ 127 of its width: riff and drum from the leading edge, stack and kit from the trailing edge. Fill: lane100 mixed 45% with white; for the main drum, lane100 at 80%.
3.3 The whole button moves towards lane100 by up to 42%, with a 7 pt glow of lane100 at 40%, both times the light below.
3.4 Light: from note-on it rises over 50 ms, settles from 100% to 72% (time constant 150 ms) while the note is held, and fades to nothing over 220 ms after note-off. No white flash. The gate line, not the fade, marks the exact end.
3.5 The output's token takes its playing look as built, on the same light, for the latest unsilenced note leaving there.
3.6 ALT or any other path that sends a note to an output the part isn't routed to (0.1(j)): the dark button lights that note's slot and label while it sounds, then goes dark again. It stays "not routed".
3.7 Transport stopped: no light; labels and gate lines stay. One Canvas and one timeline for the whole grid. No new polling.

§4 ROUTING AND MUTE
4.1 A tap on a button (on release inside it) toggles that output in that part's mask: the same field, writer and undo step as the A–D tokens on the lane tabs and MIX. Every other view of it updates. A mask may be empty if it may today (0.1(c)). A sounding note does what it does today when its output is switched off.
4.2 A tap on an output's tile (on release inside it) toggles the output mute: 0.1(e)'s field and undo.
4.3 A tap on a lane header (on release inside it) mutes the lane: both its PLAY flags off, in one undo step. Tapped again, it restores the flags the tap turned off; if it doesn't know them (after a load, say), both on. A lane counts as muted when both flags are off, however that happened. Remembering the flags is view state, never saved.
4.4 Holding a button, a tile or a header does nothing extra: it is still one tap, on release. No solo here; MIX's part solo is unchanged.
4.5 Nothing in this section changes the Router. It only writes fields that already exist. The one engine addition allowed is the silenced flag in 4.6, on the feed.
4.6 Looks:
 - Muted output: the token's muted look. Muted lane header: fill #212429, a 1 pt inner border of lane100 at 50%, the number #8A909A.
 - A routed button that can't sound (output muted, its part or its master off): fill #2C2F36, label #959BA6. The notes it would have sent light their slots #7A808A at 50%, no glow. If the feed has no silenced notes (0.1(g)), add a silenced flag to it if a part that is off still walks; otherwise draw it at rest and report.
 - A part silenced by MIX's solo: its buttons at 42%, as other views dim for it, never stacking, and no light.

§5 PAINTED MUTES FROM THE OLD TAB
5.1 Stored mute cells and their unit keep working exactly as they do now, and still travel with sessions, presets and scenes. No new session has any, and nothing in OUT paints them.
5.2 An output with any muted cell shows its pattern under its token: 16 segments across 28, 3 tall, 4 below the token; sounding #AAB0BA, muted #3A3E47, the current one #F2F4F7. The token moves up to keep the pair centred. An output with none shows nothing.
5.3 A tap on the bottom 20 of that tile clears that output's cells, in one undo step. The rest of the tile keeps 4.2.
5.4 A note silenced by a painted cell lights grey as 4.6.

§6 TABS
6.1 The bottom-right strip: OUT · RATCH · CC · SCENES, in both modes, in the built strip's look. SCENES stays as it ships.
6.2 MUTE: replaced by OUT. Hide the old view, don't delete it.
6.3 DRUM: remove the DRUM tab (the drum grid) from whichever right-hand panel 0.1(b) finds it in, in every build. This is not the header's MELODIC | DRUM switch, nor any lane tab. Drum pad values stored in a session keep sounding as they do now. If you find no such tab, or more than one, report before removing.
6.4 SEQ: remove the SEQ tab in every build, and with it every way in: REC, EDIT, BUILD, the editor, its pads and its marks on SCENES. The sequence never runs and never loads a scene: a stored running state reads as stopped. Its stored fields still decode and are written back unchanged. Hide, don't delete. SCENES' capture, load, REVERT and punch are unchanged. If any SEQ control is a host parameter, keep its address, make it do nothing, and report it.
6.5 A remembered MUTE, DRUM or SEQ tab opens OUT in the bottom-right panel; in the grid panel, a remembered DRUM opens its first tab.

§7 PURE FUNCTIONS (Derivations.swift, test-covered, allocation-free)
7.1 laneMuteTap(flags, remembered) → (flags, remembered) (4.3).
7.2 outLight(age, gate) → 0–1 (3.4). Gate line length from a gate in ms (2.8).
7.3 outGridFrames(panel size) → every frame in §1.

§8 VOICEOVER
8.1 Buttons: toggles, "Lane 2 riff to output B", value "on" or "off" ("stack", "drum", "kit").
8.2 Output tiles: "Output A", value "muted" or "not muted"; with a custom action "Clear painted mutes" when 5.2 shows. Lane headers: "Lane 2", value "muted" or "not muted".
8.3 Notes and light aren't announced.

§9 TESTS (macOS target)
1. NOTHING SAVED CHANGES: every golden document, preset and scene gives the output captured in step (2), golden files unmodified, including fixtures with painted mutes at each unit, muted outputs, empty masks, latched MIX solos and stored drum pad values. Opening and saving an old document changes no value.
2. laneMuteTap: riff on, stack off → tap → both off → tap → riff on, stack off. Both off with nothing remembered → both on.
3. outLight: 0 before note-on, never above 1, 0 from 220 ms after note-off; a 1 ms gate still shows.
4. Gate line: 10 ms and 5 s at the ends, clamped outside.
5. Frames at every layout, Compact included: nothing overlaps or clips ("E♭3", "127").
6. Routing: a tap writes the field the lane tab's token writes, with one undo step, and both views agree, in both modes.
7. Light: a note on A and C lights both buttons and no others; a two-output split of drum and kit lights each only where it leaves; an ALT note lights a button that isn't routed and leaves its mask alone.
8. Slots by rank: the same kit note at two ranks lights only the rank that played.
9. Looks: muted, silenced, unrouted and MIX-soloed as 4.6; dims never stack; a long press gives one tap and nothing else.
10. Painted mutes: the strip shows only where cells are muted; clearing one output leaves the others, and undo restores it.
11. Strip: OUT · RATCH · CC · SCENES in both modes and in release and dev builds; remembered tabs as 6.5.
12. SEQ: a session saved with a running sequence opens stopped, loads no scene by itself, and saves its SEQ fields unchanged.
13. SCENES: capture, load, REVERT and punch pass their tests unedited.
14. No locks or allocation on the render thread. Output is identical at buffer sizes 64, 256 and 1024. Existing tests pass; list any you change, with why.

§10 ACCEPTANCE (check each against this text before calling it done)
- OUT looks and works the same in MELODIC and DRUM, with one output in use or four.
- Every button reads as pressable, and routed ones light with the rank that plays, softly, for as long as it sounds.
- Tapping a button changes the same routing the lane tabs show.
- A tap on an output or a lane header mutes it, and a second tap puts back exactly what was playing.
- No MUTE, DRUM or SEQ tab anywhere, and no way into SEQ.
- Old sessions sound the same, painted mutes included, and those can be seen and cleared.
- Labels and values only.
- The work is on feature/out-grid, pushed, not merged and not shipped.

§11 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- 38-wide buttons are easy to hit while playing, and a stray tap is rare.
- The light reads as the note being heard, without distracting from the lanes.
- Four busy outputs drop no frames.
- Everything reads in light mode.

§12 REPORT BACK (in your reply)
1. Test 1's result first, with any difference at all.
2. The findings, with file:line.
3. Which DRUM and SEQ tabs you removed, from which builds, and what is hidden rather than deleted.
4. Every frame at every layout, and the light-mode values.
5. What draws for silenced notes (4.6).
6. Anything in this spec that contradicted the code, and the branch's last commit.

Out of scope: RATCH and CC themselves; MIX; any solo on OUT; new host parameters; renaming outputs; deleting the MUTE, drum grid or SEQ code; anything not named here. When done, update the status log and pending tasks on the branch.
```
