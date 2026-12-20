# FERRY: FILL TWO — the raw text (Paul, 2026-12-19, pasted into Claude Code 2026-12-20)

Kept verbatim so the build can be audited against it. Paul's three decisions of 2026-12-20 are at the foot. Findings and plan: `Docs/fill-two-findings.md`.

---

FERRY: FILL TWO: each lane gets a second fill. The bar picker becomes two rows (row 1 = fill 1, row 2 = fill 2) with one bar-number strip between them; the row labels 1 and 2 choose which fill the tab's controls edit; a bar lit in both rows alternates each loop, fill 1 first

Ratified by Paul, 2026-12-19, in chat, from board B ("B · TWO ROWS · row 1 is fill 1, row 2 is fill 2 · tap a bar in either row · 1 and 2 pick the fill the controls edit · bar 8 holds both") and its 16-bar board on the "Fourfold FILL · two fills" canvas (https://claude.ai/artifact/XfdgqF4suorXfDNy3jF9ct). The canvas's first two boards (one row of cells with a 1 | 2 tab) were not chosen. Build on main. Build it on top of FILL TAB V2 (claude/ferry-fill-tab-v2.md), FILL · DRUMS (claude/ferry-fill-drums.md) and FILL POOL (claude/ferry-fill-pool.md), as far as each has landed; report any that hasn't. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Sizes are in pt at FILL TAB V2's reference (FILL content area about 360 × 231, roll row 69.5 tall); the canvas draws at 2×. Where source disagrees about an existing value (a frame, a colour, a type size, a field name, how an existing control draws), source wins; report each difference. Paul also makes changes directly in Claude Code, so what you find in source is the starting point.

Paul's aims, from chat: he loves FILL and wants more than one per lane, so a small fill can sit on bar 4 and a bigger one on bar 8, and a bar that holds both plays one and then the other on alternate passes. Two rows were his idea: a bar is tapped straight in for either fill with nothing to switch first, and both fills are visible at once. Two is the limit. Which fill a shared bar plays must stay predictable: it follows the loop cycle, not a counter and not dice, so the roll always shows what will play. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text:
- FILL TAB V2 3.1–3.5 and 3.8 (the roll row's frames, cells, cell looks and the FILL tile): replaced by §3. 3.6 and 3.7 (notes and recompute) are amended by 3.6 and 3.10. 3.9 (LOOP) stands.
- FILL TAB V2 §1, §2 and 6.1: amended by §1 and §2.
- FILL TAB V2 §4–§5 (the control rows), and on DRUM lanes FILL · DRUMS §3 and FILL POOL §3–§4: frames and looks stand; they now show and write one of two fills (§4).
- FILL POOL §5 (bar cells on DRUM lanes): amended by 3.9.
MELODIC and DRUM lanes both get this. KIT lanes (legacy) follow MELODIC.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) Every per-lane fill field as built, and every path each travels: session, presets, lane copy, paste and compare, scenes capture, RANDOM, init or clear, undo, and host parameters if any.
(b) The roll row as built on MELODIC and DRUM lanes: its frames at both references and every device layout, the cell looks, the prediction path and its cost, and how the loop cycle and the current bar are derived from the host beat.
(c) The fill engine's entry: where a bar is decided to be a fill bar, where CHANCE is drawn and what seeds it, what seeds SHUFFLE, where LAND is scheduled, and the rejoin.
(d) On DRUM lanes: every place fillPoolLit, fillDrumOrder and LAND's on/off are read (engine, tiles, pop-up, bar cells).
(e) Whether any fill field is a host (AU) parameter.
Names here come from earlier ferries; search for them, don't trust them. Ask only if something here contradicts the code. Do not guess; report.

0.2 Don't migrate old sessions (Paul: no migration). Hide, don't delete; report anything you delete.

Build order, committing at each green step: (1) the findings; (2) the model and pure functions (§1, §2) with tests 1–8; (3) the engine; (4) the roll row (§3) with tests 9–12; (5) the controls (§4) with tests 13–15; (6) VoiceOver (§5).

SUMMARY
- Two fills per lane. FILL on/off and LOOP are shared; each fill has its own bars and its own settings.
- The roll row: FILL (narrow, full height) · the labels 1 and 2 · two rows of bar cells with one number strip between them · LOOP.
- A tap on a row 1 cell lights that bar for fill 1; on a row 2 cell, for fill 2. A bar tap never changes which fill the controls edit.
- The labels 1 and 2 choose which fill the control rows show and write.
- A bar lit in one row plays that fill every loop. A bar lit in both plays fill 1 on even loop cycles and fill 2 on odd ones.
- Fill 2 doesn't exist until first used; it is then created as a copy of fill 1. Old sessions and presets sound the same.
- DRUM lanes: the pool's notes and sources and the LAND note are shared; which slots are lit, ORDER and LAND's on/off are per fill.

§1 MODEL
1.1 Shared by both fills, unchanged: fillOn and fillLoop; on DRUM lanes fillPool, fillPoolSource, fillLandNote and fillLandSource.
1.2 A fill's settings, one set per fill: its bars (fillBars), SPEED, LENGTH, RUSH (fillCurve), ORDER, HITS, NOTES, RANKS and its shape, SWELL, ROLL, CHANCE, BREAK and LAND's on/off; on DRUM lanes also fillDrumOrder and fillPoolLit. Fill 1 keeps the built fields, untouched.
1.3 New, per lane, additive-Optional, saved with the session: fill2, one Optional block holding a second copy of every field in 1.2 [nil].
1.4 While fill2 is nil, fill 2 has no bars and plays nothing: every old session, preset and new lane sounds exactly as before, with row 2 empty.
1.5 Creation: the first tap on a row 2 cell, or on the 2 label, while fill2 is nil first writes fill2 as a copy of fill 1's settings at that moment with no bars lit; then the tap acts as usual. Creation is not an undo step of its own, and undoing that tap leaves the block in place. From then on the two fills are independent.
1.6 fillPoolLit is never all false, in either fill (FILL POOL 1.1).
1.7 fill2 travels every path fill 1's fields travel (0.1(a)), lane copy, paste and compare included. Where APPLY TO ALL is offered it doesn't copy fill fields (unchanged).
1.8 fillEdit: which fill the controls edit, 1 or 2 [1]. Per lane, view state only: not saved, not in presets, not copied, not an undo step; it reads 1 after a load.
1.9 Undo: each row 2 cell tap and each edit to a fill 2 control is one undo step, exactly as fill 1's are.
1.10 Host parameters: add none for fill 2 in this ferry. Report (e).
1.11 Render thread: fixed-size storage, no allocation, no locks.

§2 ENGINE (pure functions in Derivations.swift; amends FILL TAB V2 §2, and on DRUM lanes FILL POOL §2)
2.1 The loop cycle: c is the index of the loop cycle that holds the bar, counted from the host's first bar in steps of fillLoop bars (the cycle FILL TAB V2 3.2 uses for its cells; use the derivation 0.1(b) finds and report it).
2.2 Whose bar it is, per bar of the cycle:
 - Lit in neither row: no fill.
 - Lit in one row: that fill, every cycle.
 - Lit in both rows: fill 1 when c is even, fill 2 when c is odd.
 Nothing else decides it: no counter, no history, no randomness. After a transport jump the same host position gives the same fill.
2.3 The region then runs the fill engine as built, with every field of 1.2 read from that fill: CHANCE → timing → ORDER → HITS → content → RANKS → NOTES → SWELL → ROLL → BREAK → LAND on MELODIC lanes; FILL POOL §2 on DRUM lanes with that fill's fillPoolLit, fillDrumOrder and LAND on/off.
2.4 CHANCE is drawn once, for the fill whose bar it is, at that fill's CHANCE value, with the seed as built. A skipped bar plays as no fill: the other fill never takes its place, and the turn doesn't carry over to the next cycle.
2.5 SHUFFLE's seed is as built. If it doesn't depend on which fill plays, leave it so; report.
2.6 LAND after a region follows the fill that played the region.
2.7 Timing of edits (amends V2 6.1): every edit, in either fill, takes effect from the next region. Unlighting the cell of the fill now sounding, or turning FILL off, rejoins at once. Any other cell tap during a region changes nothing until the next region; the fill now sounding is never swapped for the other mid-region.
2.8 Neutral (FILL TAB V2 1.6; FILL POOL 1.4 on DRUM lanes) sounds as no fill in either row.
2.9 FILL · DRUMS 2.7–2.8 and FILL POOL 2.7 (the kit silent inside a region; counters and pass position as if no fill played) hold for both fills.
2.10 The roll's prediction uses these same pure functions with the same seeds.

§3 THE ROLL ROW (replaces FILL TAB V2 3.1–3.5 and 3.8; the row stays 69.5 tall and full width)
3.1 Columns, leading to trailing: FILL 28 wide; sp2; the row labels 22 wide; sp3; the cells strip (the rest, about 259); sp3; LOOP 43 (unchanged). FILL, the gap and the labels together take the built FILL tile's 52.
3.2 Rows, top to bottom: row 1, y 0–29; the number strip, y 30–39.5; row 2, y 40.5–69.5.
3.3 FILL: the value tiles' tile, 28 × 69.5. The built lamp (on and off looks) over "FILL" (6.5 pt heavy, 0.08 em), 4 apart, centred as a group. Tap toggles fillOn, as built.
3.4 The row labels: two buttons, each 22 × 29, beside rows 1 and 2, radius 4. "1" or "2" 10 pt heavy; 2.5 below it a mark 7 × 2.5, radius 1.25; the pair centred.
 - Editing (this fill is fillEdit): #4A4D57 fill, digit #F2F4F7.
 - Not editing: #2B2E35 fill, digit #8A909A.
 - The mark: lane100 when the fill has at least one bar lit inside the loop; #F2F4F7 while that fill's region is sounding; otherwise no fill and a 0.5 pt #4A4D57 inner stroke.
 - A tap sets fillEdit (creating fill2 first if 1.5 applies). The tile itself never takes lane colour.
3.5 Cells: each row holds fillLoop cells (4, 8 or 16) sharing the strip's width, 2 apart, 29 tall, radius 3.5 (about 30.6 wide at 8, 14.3 at 16). Each is one button.
 - A tap on a row 1 cell toggles that bar in fill 1's bars; on a row 2 cell, in fill 2's (creating fill2 first if 1.5 applies). One undo step.
 - A cell tap never changes fillEdit.
 - Hit areas: a row 1 cell's runs from its top down to the number strip's vertical centre; a row 2 cell's from that centre down to its bottom; each the cell's full width.
3.6 Inside a cell: the notes area is the cell inset 2.5 at top and bottom (24 tall). Notes as FILL TAB V2 3.6, with: row height at most 3, notes 0.5 shorter than their row, minimum 1.25 tall; one pitch scale shared by both rows and every cell. The region tint, BREAK hatch and playhead take the cell's full height; the playhead draws in both rows' cells of the current bar. No number chip and no progress line inside a cell.
 What a cell draws, predicted for the cycle that holds the host beat:
 - Unlit: the bar as no fill (#8A909A at 38%). If the bar before it fills with LAND on this cycle, the LAND note at lane100 100%. Both rows draw an unlit bar alike.
 - Lit, and it is this fill's bar this cycle (2.2): the bar as this fill plays it, as V2 3.6 (tint lane100 at 14%, fill notes lane100 by velocity, a CHANCE skip dashed with its notes as no fill).
 - Lit, waiting (lit in both rows and the other fill's cycle): the bar as this fill would play it with CHANCE taken as passed, its fill notes at half their V2 opacity, the region tint lane100 at 7%.
 - Lit with FILL off: the bar as no fill.
3.7 Cell looks:
 - Unlit: #26282D; on the current bar #30333A.
 - Lit, this fill's bar this cycle, FILL on: #2C2427 with a 1 pt lane100 inner border.
 - Lit, waiting, FILL on: the unlit fill with a 1 pt inner border of lane100 at 42%.
 - Lit, FILL off: the unlit fill with a 1 pt lane100 inner border.
 - Sounding (this fill's bar, current bar, CHANCE passed, the host beat inside the region): lane100 at 24%, with the border.
3.8 The number strip: fillLoop chips on the cells' columns (same x and width), 9.5 tall, radius 2.5; "1"–"16" 6 pt heavy, centred.
 - Lit in neither row: #33363D, number #8A909A; on the current bar #4A4D57, number #F2F4F7.
 - Lit in either row: number #F2F4F7; with FILL on, the chip lane100 at 30%.
 - The progress line, current bar only: 1.25 tall, radius 0.6, #F2F4F7, 0.5 above the chip's bottom, from 1.5 in, its width (chip width − 3) × the fraction of the bar elapsed, updated every display frame.
 The strip has no control of its own; 3.5's hit areas cover it.
3.9 DRUM lanes: each cell's notes area holds FILL POOL 5.1's six rows (LAND, slots 1–4, DRUM), 4 tall each, with its hairlines; each note 0.4 of its row's height, minimum 1.25. FILL POOL 5.2–5.4 stand, with 3.6's rules for lit, waiting and FILL off.
3.10 Recompute the notes as FILL TAB V2 3.7 (a setting on the tab changes, each bar line, the cycle moves), now for both rows. Never per frame; off the audio thread. Report the cost at 16 bars.
3.11 If the content area is shorter than the reference, V2 4.1's order stands (control rows shrink first, then the roll row to its minimum 52). When the roll row shrinks, the two rows shrink equally and the number strip keeps 9.5. Report every layout.
3.12 LOOP is unchanged (V2 3.9) and shared.

§4 THE CONTROLS
4.1 Every control row of FILL TAB V2 §4 (on DRUM lanes, FILL · DRUMS §3 as amended by FILL POOL §3) shows and writes the settings of the fill named by fillEdit. Frames, looks, hold-repeat and double-tap resets are unchanged.
4.2 V2 §5's lane-colour rule is unchanged and is judged on the shown fill's values.
4.3 Changing fillEdit redraws the rows at once, with no animation and no undo step.
4.4 DRUM lanes: the slot tiles' lit state is the shown fill's fillPoolLit; the LAND tile's on/off is the shown fill's LAND; the notes on the tiles are shared. In the POOL pop-up the row labels (1–4, LAND) toggle the shown fill's lit state and LAND; the DRUM | KIT switches and the note selectors are shared.
4.5 Nothing on the tab names the fill being edited other than the row labels (3.4).

§5 VOICEOVER (U+2019 for apostrophes)
5.1 Cells: buttons, "Fill 1, bar 4, on" or "off", plus ", current"; value "fill plays", "waiting" or "skipped" when lit.
5.2 Row labels: buttons, "Edit fill 1", "Edit fill 2", with the selected trait; value "in use" when the fill has a bar lit.
5.3 The number strip is hidden from VoiceOver.
5.4 Controls: as built, each label prefixed by the shown fill: "Fill 2 speed, times four", "Fill 2 break, on".
5.5 FILL and LOOP: as built.

§6 TESTS (macOS target; pure functions in Derivations.swift)
1. Old sessions: fill2 decodes nil; every factory preset matches its golden; 32 bars of any existing session equal the build before this ferry.
2. Creation: the first row 2 cell tap, or the first tap on 2, writes fill2 equal to fill 1's settings with no bars lit; undoing the cell tap unlights the bar and leaves fill2.
3. One row lit: fill 1 on bar 4 only plays fill 1 on bar 4 of every cycle; fill 2 on bar 6 only plays fill 2 on bar 6 of every cycle.
4. Both lit (fillLoop 8; fill 1 on bars 4 and 8, fill 2 on bar 8): cycle 0 plays fill 1 on bars 4 and 8; cycle 1 plays fill 1 on bar 4 and fill 2 on bar 8; cycle 2 as cycle 0. The same at fillLoop 4 and 16.
5. Transport: starting or jumping to any host bar gives the fill 2.2 names for that position, whatever played before.
6. CHANCE: with fill 1 at 25% and fill 2 at 100% on one bar, even cycles follow fill 1's draw and never play fill 2 on a skip; odd cycles always play fill 2.
7. LAND follows the fill that played: fill 1 LAND off and fill 2 LAND on, both on bar 8, lands only after odd cycles.
8. Timing: lighting or unlighting the other row's cell during a region changes nothing until the next region; unlighting the sounding fill's cell rejoins at once.
9. Frames: FILL 28, labels 22 × 29, rows at y 0–29 and 40.5–69.5, the strip at y 30–39.5, at both references; every frame inside the card at every device layout; 3.11's shrink.
10. Taps: a row 1 cell writes fill 1's bars and a row 2 cell fill 2's; neither changes fillEdit; the hit areas meet at the strip's centre; each tap is one undo step.
11. Looks: unlit, lit, waiting, FILL off and sounding cells per 3.7; number chips per 3.8; label marks per 3.4.
12. Prediction: each cell's notes equal the engine's for that bar and fill this cycle; a waiting cell's equal what the engine plays there on the next cycle with CHANCE passed; both rows draw an unlit bar alike.
13. Controls: with fillEdit 2, every control shows and writes fill2 and leaves fill 1 unchanged, and the reverse; fillEdit is not saved and reads 1 after a load.
14. DRUM lanes: fillPoolLit, fillDrumOrder and LAND on/off are per fill and can't be emptied in either; pool notes, sources and the LAND note are shared; tiles and pop-up labels follow fillEdit; six rows per cell.
15. Paths: lane copy, paste and compare, and every path in 0.1(a), carry fill2.
16. Threading: no locks or allocation on the render thread.
17. Existing tests pass.

§7 ACCEPTANCE (check each against this text before calling it done)
- The FILL tab shows FILL, the labels 1 and 2, two rows of bar cells with bar numbers between them, and LOOP; then the control rows as before. Nothing scrolls.
- Tapping a cell in row 1 or row 2 lights that bar for that fill at once, without touching 1 or 2 first.
- Tapping 1 or 2 switches every control row to that fill; bar taps never switch it.
- A bar lit in both rows plays fill 1 on one pass of the loop and fill 2 on the next, and the roll shows which is playing and which is waiting.
- An old session opens with row 2 empty and sounds the same.
- Fill 2 starts as fill 1 and then changes on its own.
- On a DRUM lane each fill has its own lit drums, ORDER and LAND, over one shared pool.
- Labels and values only.

§8 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md)
- Cells 29 tall are easy to hit in both rows at 16 bars (about 14 wide), and the strip between them doesn't cause mis-taps.
- The labels 1 and 2 (22 × 29) are easy to hit and read as the rows' names and as the edit switch.
- Half-height rolls still show a fill's shape: a RANKS climb, BUILD and RUSH read at 8 and 16 bars.
- DRUM lanes: six rows at 4 pt each read clearly, or need another treatment.
- The waiting cell reads as "next time", not as off or as an error.
- Alternating fills on one bar sound intended at 90 and 140 BPM.

§9 REPORT BACK (in your reply)
1. The findings (a)–(e), with file:line.
2. Every frame in the roll row at both references and every device layout, and any shrinking from 3.11.
3. How the loop cycle is derived (2.1) and what seeds CHANCE and SHUFFLE (2.4, 2.5).
4. The prediction's cost at 16 bars with two rows.
5. Every path fill2 now travels, and whether any fill field is a host parameter.
6. What you hid, and anything you deleted.
7. Anything in this spec that contradicted the code.
8. Main's last commit.

Out of scope: more than two fills; a bar tap that also switches the fill being edited; choosing several ORDER, HITS or NOTES options to vary per pass; a per-fill LOOP; per-fill pool notes, sources or LAND note; a copy fill 1 → fill 2 control; host parameters for fill 2; anything not named here. When done, update the status log and pending tasks and ship as usual.

---

## Paul's decisions, 2026-12-20 (in chat: "I'm happy to go with your recommendations")

- **A — §2.7, edit timing.** The engine remembers only which fill owns the bar now sounding. A cell tapped in the other row waits for the next region; unlighting the sounding fill's cell rejoins at once. An edit to a SETTING of the sounding fill is still heard at once, as before this ferry.
- **B — §1.9 / §3.5, undo.** Every bar-cell tap, in both rows, is its own undo step (before this ferry two taps under half a second apart undid together).
- **C — §3.6 against test 12.** A waiting cell draws the bar as its fill plays it on the NEXT cycle, CHANCE taken as passed.
