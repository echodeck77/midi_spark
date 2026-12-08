# FERRY: DRUM VELOCITY TAB (raw text, ratified by Paul 2026-12-08)

Decisions in chat (Paul, 2026-12-08, during planning), recorded before the raw text:
- **Branch:** built literally: `feature/drum-riff`, pushed, nothing merged into main. The branch's own four AMD 1 commits were
  already on main under other hashes (main was 32 ahead), so `origin/main` was merged INTO the branch first (120ac497) to build
  "on top of DRUM KIT TAB … as far as each has landed".
- **Sizes: sliders first.** The canvas's 682-wide card scales ×0.53 to the app's 360.67 / 367 content, which would make the
  slider tracks ≈23 tall. Paul: 32-tall tracks, live-strip rows 14, the buttons row 40 (riff tile 52 × 32); each slider takes
  touches across its whole row; shrink the 92-wide name/key column if the tracks need the width; no text below 9 pt; report every
  frame that differs from the canvas; log finger accuracy as device-owed.
- **MIX VEL (contradiction: MIX VEL is the drum's BASE velocity as built, not a stage after it; there is no "0% rule" — MIX VEL is
  1…127):** "Scale after" — on DRUM lanes velocity × MIX VEL ÷ 127, clamped 1…127; both parts' MIX VEL default 127 on DRUM lanes,
  so an untouched lane plays exactly LEVEL → ACCENT.

---

```
FERRY: DRUM VELOCITY TAB: LEVEL and ACCENT sliders in real velocity for DRUM and KIT, a live velocity strip for each, and a riff grid button for each that opens its own walk

Ratified by Paul, 2026-12-08, in chat, from the "Fourfold drum visual pass" canvas (https://claude.ai/artifact/R8x3RcndVcerTiKff9ce6Z), board "VELOCITY tab · E · DRUM and KIT grids", with one instruction added at ratification: the riff grid on the two buttons is styled exactly as the riff tile on the MELODIC RIFF tab. Build it on the feature branch feature/drum-riff, with the same branch rules (DRUM RIFF 0.3): commit there, push, merge nothing into main, ship nothing. Build it on top of DRUM RIFF (claude/ferry-drum-riff.md) and its amendment 1, DRUM KIT TAB (claude/ferry-drum-kit-tab.md), DRUM POOL and its amendment 1, and the drum ladder as built (velocity only), as far as each has landed. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. Read it literally, and audit against this raw text, not a plan paraphrase. Sizes are given against the canvas's 682-wide card content; keep the proportions at the app's references and report every frame. Where source disagrees about an existing value, source wins; report each difference.

Paul's aims, from chat: the main job of this tab is setting how loud the drum and the kit play, so those controls must be big and easy, in real MIDI velocity, with the velocity actually playing visible on them. Each of DRUM and KIT gets two sliders, LEVEL and ACCENT, from 1 to 127: LEVEL is where the riff's lowest steps play, ACCENT where its highest steps play. Each slider moves only its own value; when the two meet they push each other, and setting them equal gives a flat level, so riff IN/OUT is no longer needed. The riff's settings move behind two buttons, one for DRUM and one for KIT, each showing the riff grid with that drum's playing position; tapping one opens a fuller view of that drum's walk: velocity bars, direction, EVERY, LEN, STRIDE, SHIFT and FLIP. DRUM and KIT read the same riff shape but walk it independently. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text:
- DRUM RIFF 1.1–1.2 and amendment 1 §1.2 (the rung ranges drumRungLo/Hi, swapRungLo/Hi): replaced by §1.1's velocity fields. The rung fields stay decodable and are no longer read or written.
- DRUM RIFF 2.4 and amendment 1 §2.1 (rung from rank): replaced by §2.2 (velocity from rank).
- DRUM RIFF 2.5: the note's velocity is §2.2's value; the ladder's role step isn't applied on DRUM lanes (§2.4).
- DRUM RIFF 2.2 and amendment 1 §2.2 (one walk per lane): replaced by §2.1 (a DRUM walk and a KIT walk, each with STRIDE).
- DRUM RIFF 1.1's drumRiffIn and 2.6 (riff OUT): no longer read; every DRUM lane plays §2 (§2.5).
- DRUM RIFF §3 and amendment 1 §3 (the tab's layout on DRUM lanes): replaced by §3.
- DRUM RIFF 4.1 (the strip's rung chips): amended by §4.1.
- DRUM RIFF 5.2–5.4 and amendment 1 §4: replaced by §5.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The VELOCITY tab (the RIFF tab on DRUM lanes) as built on the branch: every band's frame at both references and every device layout.
(b) The drum ladder as built after it was made velocity only: what it stores, every reader, and where its value enters the velocity chain (MIX VEL and the rest).
(c) The riff walk on DRUM lanes as built: the read order from direction, LEN and SHIFT, ping-pong's n, FLIP, and how STRIDE works on MELODIC lanes.
(d) The MELODIC RIFF tab's tile as built (riff tab v4 §2): cell sizes and gaps, radii, lit, unlit, playing and skipped looks, and how its playing cell follows the walk.
(e) Every path that plays a note on a DRUM lane and which range it takes today: main drum, swapped hit, layered second note, FILL (MAIN, 2ND, 3RD), ALT and RATCH strikes; and whether anything plays a kit drum while swapOn is false.
(f) Every place that shows a DRUM lane's riff column or a hit's rung: the walk, the strip's chips, the right-hand panel's riff grid.
(g) Whether the engine can publish each lane's last sent note-on velocity, per DRUM and KIT, to the UI without locks or allocation.

0.2 Don't migrate old sessions (Paul: no migration), apart from 1.3.

Build order, committing at each green step on the branch: (1) the findings; (2) the model and pure functions (§1, §2.1–2.3) with tests 1–6; (3) the engine (§2.4–2.6) with tests 7–9; (4) the tab (§3) with tests 10–14; (5) other displays (§4); (6) VoiceOver (§5).

SUMMARY
- Per DRUM lane: a DRUM walk and a KIT walk over the lane's one riff, each with direction, EVERY, LEN, STRIDE, SHIFT and FLIP; DRUM LEVEL and ACCENT, KIT LEVEL and ACCENT, each 1–127.
- Each note's velocity is the riff's rank at its walk's column, spread from LEVEL (rank 1) to ACCENT (rank 8). No rungs, no ladder roles on DRUM lanes.
- The tab: a DRUM block and a KIT block, each with a live velocity strip and two big sliders; under them, DRUM and KIT buttons showing the riff tile with that walk's playing cell; a tap opens that walk's grid in the blocks' place.

§1 MODEL
1.1 Per lane, additive-Optional, saved with the session:
- drumVelLevel, drumVelAccent, kitVelLevel, kitVelAccent (each 1–127).
- The KIT walk: kitRiffDirection (as the riff's direction values), kitRiffEvery (S16 · S8 · S4 · S2 · BAR), kitRiffLen, kitRiffShift, kitRiffStride (each with the riff's built ranges), kitRiffFlip (Bool).
- The DRUM walk keeps using the riff's own stored direction, LEN, SHIFT, STRIDE and FLIP NOTES, and drumRiffEvery (DRUM RIFF 1.3, amendment 1 §1.1), now with STRIDE read.
1.2 nil, and every new lane, preset and session: drumVelLevel 70, drumVelAccent 100; kitVelLevel 60, kitVelAccent 90; the KIT walk equal to the lane's DRUM walk at the time it's created (direction, EVERY, LEN, SHIFT, STRIDE, FLIP).
1.3 A session saved on the branch without these fields decodes to 1.2's values.
1.4 Always LEVEL ≤ ACCENT, for DRUM and for KIT (§3.4's pushing).
1.5 Undo, one step each: a slider drag (touch down to lift); a slider double-tap (§3.4); a direction, EVERY or FLIP tap; a stepper tap or hold. Opening and closing a grid isn't undoable and isn't saved.
1.6 The fields ride the snapshot in fixed-size storage. Render thread: no allocation, no locks.

§2 ENGINE (pure functions in Derivations.swift where marked)
2.1 Column, pure, for each walk (DRUM and KIT) separately. Inputs: p in sixteenths since the anchor (DRUM RIFF 2.3), the walk's unit u (DRUM RIFF 2.1), its read order R of length n from its direction, LEN and SHIFT (as built, 0.1(c)), and its STRIDE s. k = (floor(p ÷ u) × s) mod n; the column is R[k]. With s = 1 this is DRUM RIFF 2.2 unchanged. A hit uses its own grid time for p, as DRUM RIFF 2.2.
2.2 Velocity, pure. Inputs: the riff's rank r (1–8) at the column, LEVEL L, ACCENT A and FLIP. r′ = 9 − r with FLIP on, r with it off. velocity = round(L + (r′ − 1) × (A − L) ÷ 7), halves rounding up, in 1–127. A column with no rank plays L with FLIP off and A with it on. L equal to A gives L for every column.
2.3 Cycle, pure: a walk returns to its start after n ÷ gcd(n, s) units; t = that × u sixteenths, worded as DRUM RIFF 3.4 ("2 BEATS", "8 BARS", "3/16").
2.4 Which values each note takes, on every DRUM lane:
- The main drum's note, and FILL's MAIN and 3RD drums: the DRUM walk's column, 2.2 with drumVelLevel and drumVelAccent and the riff's FLIP NOTES.
- A swapped hit's note, a layered hit's second note, and FILL's 2ND drum: the KIT walk's column, 2.2 with kitVelLevel, kitVelAccent and kitRiffFlip.
- ALT and RATCH notes take the values of the drum they play, by the paths 0.1(e) found. Report each path and what it takes.
- This velocity takes the place in the velocity chain that the ladder's value had (0.1(b)); the chain after it (MIX VEL and the rest) and the 0% rule are unchanged. The ladder isn't read on DRUM lanes.
2.5 drumRiffIn, INTENSITY, VARIATION and the accent spread aren't read on DRUM lanes. Report every reader left alone and every one bypassed.
2.6 Live velocity: per DRUM lane, the engine publishes the velocity of the last note-on it sent for DRUM (main drum, FILL MAIN and 3RD) and for KIT (swap, layer, FILL 2ND), after the whole chain, by the lock-free path 0.1(g) found. If it can't, report it and publish 2.2's value for each walk's current column instead.

§3 THE VELOCITY TAB ON DRUM LANES (canvas board "VELOCITY tab · E · DRUM and KIT grids")
3.1 Top to bottom on the card: the strip (as built); 12; the body, 330 tall, holding either the two blocks (§3.2) or one open grid (§3.6); 12; the grid buttons row, 90 tall (§3.7). Report every frame at both references and every device layout.
3.2 The two blocks: DRUM above KIT, 10 apart, sharing the body's height. Each: fill #18191C, radius 14, padding 12 vertical and 14 horizontal, holding three rows spaced evenly: the live strip (§3.3), LEVEL, ACCENT.
3.3 Live strip row, 30 tall, 16 between its parts:
- A name column 92 wide: the drum's name ("DRUM" or "KIT", 17, heavy, 0.16 em, #F2F4F7) over its note as number and name ("38 D2", 11, bold, #A3A4AA). KIT's note is the kit drum that sounded last, or kit drum 1 before any has.
- The strip: 8 tall, radius 4, #26272C, filled from 1 to the live velocity (2.6) on the 1–127 scale. DRUM's fill: the lane colour. KIT's fill: the lane colour at 40% with a 2 inner border of the lane colour.
- The value: the live velocity, 24, heavy, the lane colour, trailing-aligned in 64.
3.4 LEVEL and ACCENT rows, 16 between their parts:
- The key, 92 wide: "LEVEL" or "ACCENT" (15, heavy, 0.12 em, #F2F4F7).
- The track: 44 tall, radius 10, #26272C, mapping 1–127 across its width. A band from LEVEL to ACCENT: the lane colour at 26% on DRUM, 16% on KIT, never narrower than 4. The thumb: 16 wide, 5 beyond the track above and below, radius 6, #F2F4F7, with a 3 halo of the card colour (#1C1D21), centred on the slider's value. Both rows draw the same band.
- The value: 28, heavy, #F2F4F7, trailing-aligned in 64.
- Gestures: a touch on the track moves the thumb to the touch, and a drag moves it, in steps of 1. Each slider moves only its own value, until LEVEL would pass ACCENT: dragging LEVEL above ACCENT raises ACCENT with it; dragging ACCENT below LEVEL lowers LEVEL with it; within 1–127, in the same undo step. Double-tap on either track sets that drum's pair to its 1.2 defaults.
3.5 With swapOn false: if 0.1(e) finds nothing plays a kit drum, the KIT block and the KIT button draw at 42% and stay live; otherwise they draw normally. Report which.
3.6 The open grid, in the body's place, for the walk whose button is open:
- A well (fill #18191C, radius 14, padding 10 top, 14 sides, 8 bottom) taking the spare height. Its header line: the drum's name (15, heavy, 0.16 em, #F2F4F7), its note (12, bold, #A3A4AA), and trailing, the range as LEVEL, an en dash, ACCENT ("64–104") in the steppers' key style. Below, eight columns 10 apart, in the walk's read order (R), each top to bottom: the column's velocity (2.2; 12, heavy; #F2F4F7 for the current column, #6E7480 for the rest), a bar from the bottom whose height is velocity ÷ 127 of the bar area (radius 5; DRUM: the lane colour, 100% current and 55% the rest; KIT: the lane colour at 45% or 25% with a 2 inner border of the lane colour), and the column number (11, bold, the same two colours).
- Below it, 10 apart, 64 tall: the MOVE band as built (DRUM RIFF 3.3: the direction control, then EVERY with its cycle readout, now 2.3's), writing this walk's fields.
- Below that, 10 apart, 62 tall: four equal cells, 8 apart: LEN, STRIDE and SHIFT, the RIFF tab's steppers as built (riff tab v4 §5), and FLIP, the FLIP NOTES tile as built (amendment 1 §3.2), each writing this walk's fields.
3.7 The grid buttons row: two equal buttons, 10 apart: DRUM (leading) and KIT (trailing). Each: fill #202125, radius 12, padding 0 14, 14 between parts:
- The riff tile, 112 × 66: the MELODIC RIFF tab's tile as built (0.1(d)), cell for cell: the same grid, cell radii, gaps in proportion, lit and unlit looks and playing-cell look, scaled into the frame, with no label. It shows the lane's riff as stored; its playing cell is this walk's current column (§2.1), moving live as the melodic tile's does. The DRUM and KIT tiles look the same apart from where their playing cells are.
- A column: the name ("DRUM" or "KIT", 16, heavy, 0.14 em, #F2F4F7) over a summary (12, bold, #8A909A): the direction as ←, ⇄ or →, a space and the EVERY value, then " · FLIP" when FLIP is on, then " · " and the value when LEVEL equals ACCENT ("→ 1/16", "← 1/4 · FLIP", "→ 1/16 · 84").
- Trailing, a chevron, 18, #A3A4AA: ⌄ closed, ⌃ open.
- Open look: fill #2C2D33 with a 2 inner border of the lane colour.
- A tap opens that walk's grid in the body; a tap on the open button closes it; a tap on the other button switches. Every lane opens closed.
3.8 Lane colour on the card is limited to the strip, the PLAY buttons, the live strips and their values, the slider bands, the open grid's bars, the riff tiles' lit looks as built and the open button's border.
3.9 Not drawn on DRUM lanes: the riff IN/OUT tile, the walk band, the LEN · SHIFT · FLIP row and the four range steppers of amendment 1, the A–D tokens, OCT, TRANS, ADVANCE EVERY and the riff source picker.
3.10 MELODIC lanes' RIFF tab is unchanged.

§4 OTHER DISPLAYS
4.1 Strip chips (DRUM RIFF 4.1): wherever a chip shows a hit's rung (0.1(f)), it shows that hit's velocity (2.4) instead. Chips that show notes are unchanged.
4.2 The right-hand panel's riff grid: wherever it shows a DRUM lane's current column, it shows the DRUM walk's. A KIT walk marker there is out of scope; report what the panel shows.

§5 VOICEOVER
5.1 Sliders: adjustable elements "Drum level", "Drum accent", "Kit level", "Kit accent", steps of 1, value the number; a custom action "Reset", one undo step.
5.2 Live strips: static text "Drum velocity 88", "Kit velocity 64"; not announced as they change.
5.3 Grid buttons: buttons "Drum riff, forward, every sixteenth" (or "Kit riff…", with ", flip" when on), the expanded state reported.
5.4 The open grid: LEN, SHIFT and FLIP as built; STRIDE as the RIFF tab's stepper; EVERY as DRUM RIFF 5.2; bar columns: "column 3, velocity 92".

§6 TESTS (macOS target)
1. Defaults: 1.2's values; branch sessions without the fields decode to them; the KIT walk copies the DRUM walk on creation.
2. Column with STRIDE: LEN 8, forward, S16, s 3: units 0–7 give k 0, 3, 6, 1, 4, 7, 2, 5. s 1 matches DRUM RIFF 2.2's results.
3. Velocity: L 60, A 116, FLIP off: r 1 → 60, r 5 → 92, r 8 → 116; FLIP on: r 1 → 116, r 8 → 60. L 84, A 84: every r → 84. Empty column: L, or A with FLIP on.
4. Cycle: LEN 8 forward, S16, s 1: "2 BEATS"; s 2: "1 BEAT"; s 3: "2 BEATS"; LEN 3 at S16: "3/16".
5. Pushing: LEVEL 100 dragged to 110 with ACCENT 104 gives 110–110; ACCENT 70 dragged to 50 with LEVEL 64 gives 50–50; one undo step each; never outside 1–127.
6. Independence: DRUM at S16 forward and KIT at S4 backward with FLIP read the same riff to their own columns at every unit over 8 bars.
7. Routing: main drum, FILL MAIN and 3RD by DRUM; swap, layer and FILL 2ND by KIT; ALT and RATCH as reported.
8. Chain: MIX VEL and the 0% rule apply after 2.2 as before; the ladder, drumRiffIn, INTENSITY and VARIATION have no effect on a DRUM lane.
9. Live velocity: after a note-on the strip shows its sent velocity (after MIX VEL); DRUM and KIT update separately.
10. Layout: strip, two blocks, buttons row; every frame inside the card at both references and every device layout; nothing clipped ("ACCENT", "127", "← 1/16 · FLIP · 127").
11. Sliders: touch jumps the thumb, drag in steps of 1, pushing as test 5, double-tap resets, one undo step per drag.
12. Grids: a tap opens that walk's grid in the body; tapping the other switches; tapping the open one closes; the card's height doesn't change; the grid's controls write only their walk's fields.
13. Riff tiles: match the MELODIC RIFF tab's tile look for look (capture both); the DRUM and KIT playing cells follow their own walks.
14. MELODIC lanes: the RIFF tab and riff engine behave exactly as before (capture before).
15. Threading: no locks or allocation on the render thread.
16. Existing tests pass.

§7 ACCEPTANCE (check each against this text before calling it done)
- A DRUM lane's VELOCITY tab shows DRUM and KIT blocks, each with a live velocity strip and big LEVEL and ACCENT sliders in real velocity, then DRUM and KIT buttons showing the riff tile with their own playing cells.
- Setting LEVEL equal to ACCENT plays a flat velocity; there is no riff IN/OUT.
- DRUM and KIT walk the same riff with their own direction, EVERY, LEN, STRIDE, SHIFT and FLIP.
- The strips show the velocity actually sent.
- The riff tiles look exactly like the MELODIC RIFF tab's tile.
- MELODIC lanes are unchanged.
- The work is on feature/drum-riff, pushed, and not on main.
- Labels and values only.

§8 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- The sliders are quick and accurate with a finger, including pushing and double-tap.
- The live strips read clearly while playing at 90 and 140 BPM.
- A kit on 1/4 backward under a drum on 1/16 sounds related, not random.
- The riff tiles' playing cells are easy to follow and match what's heard.

§9 REPORT BACK (in your reply)
1. The findings, with file:line, including the ladder's readers (0.1(b)) and every note path (0.1(e)).
2. Every frame on the tab at both references and every device layout.
3. How the live velocity was published (2.6), or the fallback used.
4. What 3.5 decided and why.
5. What the right-hand panel shows for a DRUM lane (4.2).
6. The branch's last commit.
7. Anything in this spec that contradicted the code.

Out of scope: per-kit-drum velocity trims (their own ferry, now in velocity units); a KIT walk marker on the right-hand panel; changes to the ladder itself or to MELODIC lanes; MIX; anything not named here. When done, update the status log and pending tasks on the branch, merge nothing and ship nothing.
```
