FERRY: VELOCITY TAB V2: two columns with vertical LEVEL and ACCENT sliders, a grid button under each that swaps its own column to that walk's controls, and STEP and HIT rates

(Raw text as pasted by Paul, 2026-12-08. Audit against this, not a paraphrase.)

Ratified by Paul, 2026-12-08, in chat, from the "Fourfold drum visual pass" canvas (https://claude.ai/artifact/R8x3RcndVcerTiKff9ce6Z), board "VELOCITY tab · I · walk controls replace the sliders", after his screenshot of the feature/drum-riff build's VELOCITY tab. Build it on the feature branch feature/drum-riff, with the same branch rules (DRUM RIFF 0.3): commit there, push, merge nothing into main, ship nothing. Build it on top of DRUM VELOCITY TAB (claude/ferry-drum-velocity-tab.md) and VELOCITY GRID (claude/ferry-velocity-grid.md) as far as each has landed; if VELOCITY GRID hasn't landed, report it and build this on what has. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. Read it literally, and audit against this raw text, not a plan paraphrase. Where source disagrees about an existing value, source wins; report each difference.

Paul's aims, from chat: the tab's job is setting LEVEL and ACCENT, so they get vertical sliders with as much height as the card allows, their numbers beside them, not under them. DRUM and KIT (RIFF and STACK on MELODIC lanes) sit side by side, each with its grid button centred beneath its own sliders: just the grid, no word, no rate text. Tapping a grid button swaps that column between its sliders and its walk's controls, so everything for one walk stays on its own side and the other side is untouched. The controls read upward from the grid button: direction nearest it, then the rates, then LEN, STRIDE, SHIFT and FLIP. The rates gain STEP (the lane's own step, which differs from the time rates whenever the lane runs dotted, triplet, 1/32 or 1/1) and HIT (advance on each note the walk plays). The drum's name appears once, in its column's header. No cycle readout. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text:
- DRUM VELOCITY TAB §3.1–3.7 (the blocks, the open grid in the body's place and the buttons row) and VELOCITY GRID §3.2–3.3's layout: replaced by §3. The bar well with its velocity numbers isn't drawn any more.
- DRUM VELOCITY TAB 2.3 and its cycle readout: no longer drawn anywhere on the tab; the function may stay for tests.
- DRUM VELOCITY TAB 1.1, VELOCITY GRID 1.2–1.3 (each walk's EVERY: S16 · S8 · S4 · S2 · BAR): gain STEP and HIT (§1.1).
- DRUM VELOCITY TAB 2.1 (column from time): amended by §2 for STEP and HIT.
- DRUM VELOCITY TAB §5 and VELOCITY GRID 5.4: replaced by §4.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The VELOCITY tab as built, on DRUM and MELODIC lanes: every frame at both references and every device layout, and the sizes chosen for the sliders, strips and buttons.
(b) Each walk's EVERY field and its readers, and the column function (DRUM VELOCITY TAB 2.1).
(c) The lane's effective rate function (recording fixes 1.3) and its step length for every ArpRate case, and how the engine knows a lane's step index at a given host time.
(d) Every path where a walk's note is sent (main, swap, layer, FILL, ALT, RATCH; riff and stack notes on MELODIC lanes), and which come after CHANCE, mutes and solo.
(e) How the melodic riff's hit-advanced walk handles transport start, locate, loop and resets, as built.

0.2 Don't migrate old sessions (Paul: no migration). Stored EVERY values keep their meaning.

Build order, committing at each green step on the branch: (1) the findings; (2) the model and pure functions (§1, §2) with tests 1–5; (3) the engine (§2.3–2.4) with tests 6–7; (4) the tab (§3) with tests 8–13; (5) VoiceOver (§4).

SUMMARY
- Each walk's EVERY gains STEP (one column per lane step at the lane's effective rate) and HIT (one column per note the walk sends).
- The tab: two columns, DRUM | KIT or RIFF | STACK. Each: a block with a header (name, note, live velocity) and either the two vertical sliders with a live meter, or that walk's controls; under it, a grid button that is only the velocity grid, centred, toggling the block between the two.
- The controls, bottom to top: direction, the rates (1/16 · 1/8 · 1/4 · 1/2 · BAR, then STEP · HIT), then LEN · STRIDE / SHIFT · FLIP.

§1 MODEL
1.1 Every walk's EVERY (drumRiffEvery, kitRiffEvery, riffVelEvery, stackVelEvery, as built) gains two cases, additive: STEP and HIT. Defaults unchanged.
1.2 Which view each column shows is UI state: per lane, per column, not saved, not undoable. Every lane opens with both columns on their sliders.
1.3 Undo, one step each, as DRUM VELOCITY TAB 1.5 (a rate tap is one step).
1.4 Fixed-size storage; no allocation or locks on the render thread.

§2 ENGINE (pure functions in Derivations.swift where marked)
2.1 STEP, pure: the walk's unit is the lane's effective step length (0.1(c)), in the same units as DRUM VELOCITY TAB 2.1's p. k = (floor(p ÷ stepLength) × s) mod n, from the same anchor (host song position; an ALL reset re-anchors). A hit uses its own grid time for p. If the lane's rate changes while playing, the walk counts from the anchor at the new step length; report how a change lands and whether the column jumps.
2.2 HIT: the walk keeps a count c of the notes it has sent. A note plays column R[(c × s) mod n], then c increases by 1. The notes counted: on DRUM lanes, the DRUM walk's notes (main drum, FILL MAIN and 3RD) and the KIT walk's notes (swap, layer second note, FILL 2ND); on MELODIC lanes, riff notes for RIFF and stack notes for STACK; ALT and RATCH as 0.1(d) found, reported. Only notes actually sent count (after CHANCE, mutes and solo); RATCH strikes after the first don't count. c returns to 0 on transport start, locate, loop jump and an ALL reset, as the melodic riff's hit walk does (0.1(e)); report any difference.
2.3 The column then feeds DRUM VELOCITY TAB 2.2 (velocity) unchanged. The time rates are unchanged.
2.4 Live velocity, the grid button's playhead and the panel footer's bars follow the column whichever rate is chosen.

§3 THE VELOCITY TAB (canvas board "VELOCITY tab · I"; sizes on the canvas's 682-wide card, scaled to the app's card as built (about 0.53), with these floors: no text under 9 pt; each slider's touch area is its track and its value column together; the grid button at least 40 tall. Report every frame at both references and every device layout.)
3.1 Below the strip, 12 apart, the body: two equal columns, 12 apart, each holding a block, then 10, then its grid button (76 tall). Leading column: DRUM (RIFF on MELODIC lanes); trailing: KIT (STACK).
3.2 The block: fill #18191C, radius 14, padding 12 top, 14 sides and bottom. While its controls show (3.5), a 2 inner border of the lane colour at 45%. Top to bottom, 10 apart: the header (3.3), then the sliders view (3.4) or the controls view (3.5), taking the rest of the height.
3.3 Header, 26 tall: the name ("DRUM", "KIT", "RIFF" or "STACK"; 17, heavy, 0.16 em, #F2F4F7), 10, the note as number and name (12, bold, #A3A4AA; as DRUM VELOCITY TAB 3.3 and VELOCITY GRID 3.2 choose it), and trailing, the live velocity (24, heavy, the lane colour). The name appears nowhere else in the column.
3.4 Sliders view: LEVEL, 16, ACCENT, 16, the live meter.
- Each slider: a vertical track taking the spare width and the full height (radius 10, #26272C), 1 at the bottom and 127 at the top; the band from LEVEL to ACCENT across the track's width (the lane colour at 26% on DRUM and RIFF, 16% on KIT and STACK, never shorter than 4); the thumb, 14 tall, 5 beyond the track at each side, radius 6, #F2F4F7, with a 3 halo of #18191C, centred on the slider's value. Then 10 and a value column 62 wide, top-aligned and leading-aligned: the key ("LEVEL" or "ACCENT"; 11, heavy, 0.12 em, #8A909A), 5, the value (26, heavy, #F2F4F7). Both tracks draw the same band.
- Gestures: as DRUM VELOCITY TAB 3.4, vertical: a touch jumps the thumb, a drag moves it in steps of 1, the pushing rules, double-tap resets the pair.
- The meter: 10 wide, the full height, radius 5, #26272C, filled from the bottom to the live velocity: the lane colour on DRUM and RIFF; the lane colour at 40% with a 2 inner border of the lane colour on KIT and STACK.
3.5 Controls view, for this column's walk, top to bottom, 10 apart:
- A 2 × 2 grid, 8 apart, taking the spare height: LEN, STRIDE / SHIFT, FLIP. LEN, STRIDE and SHIFT are the RIFF tab's steppers as built; FLIP the FLIP NOTES tile as built.
- The rates: a cell (fill control, radius 12, padding 6) with two rows 4 apart, each segment 38 tall, 2 apart, in the HIT | STEP segments' looks as built: 1/16 · 1/8 · 1/4 · 1/2 · BAR, then STEP · HIT (each half the width).
- Direction, 52 tall, the nearest the grid button: a cell (fill control, radius 12) with three equal buttons, 4 apart, 44 tall: ←, ⇄, →; the chosen one #ECECEE with ink #151518.
3.6 The grid button: the column's full width, 76 tall, fill #202125, radius 12, holding only the velocity grid tile (VELOCITY GRID 3.3: the grid in the panel's look with this walk's moving playhead), 112 × 56, centred. No name, rate or chevron. While its controls show: a 2 inner border of the lane colour. A tap swaps its own column between 3.4 and 3.5 and touches nothing else; both columns may show controls at once.
3.7 KIT and STACK columns follow DRUM VELOCITY TAB 3.5 and VELOCITY GRID 3.4 on dimming.
3.8 Not drawn: the cycle readout, the bar well with velocity numbers, the reduced sliders, the buttons' names, rate summaries and chevrons.
3.9 The MELODIC and DRUM tabs are the same frame for frame, apart from their labels. Every other tab is unchanged.

§4 VOICEOVER
4.1 Sliders: adjustable elements "Drum level", "Drum accent", "Kit level", "Kit accent" ("Riff…", "Stack…" on MELODIC lanes), steps of 1, value the number; a custom action "Reset".
4.2 Live velocity: static text "Drum velocity 88"; not announced as it changes.
4.3 Grid buttons: toggles "Drum walk" ("Kit walk", "Riff walk", "Stack walk"), with the expanded state while the controls show.
4.4 Rates: buttons "Every sixteenth", "Every eighth", "Every quarter", "Every half bar", "Every bar", "Every step", "Every hit", the chosen one selected. Direction: "Backward", "Ping-pong", "Forward". LEN, STRIDE, SHIFT and FLIP as built.

§5 TESTS (macOS target)
1. STEP: a lane at 1/16 gives the same columns as S16; at 1/8T (a step of 4/3 sixteenths), LEN 8, forward: the column advances every 4/3 sixteenths and returns to k 0 every 8 steps (32/3 sixteenths), exactly, over 8 bars.
2. STEP anchor: starting mid-song and locating give the same columns as playing through; an ALL reset puts every STEP walk at k 0.
3. HIT: four sent notes, LEN 8, forward, STRIDE 1 play columns 1, 2, 3, 4; STRIDE 3 plays 1, 4, 7, 2.
4. HIT counting: a CHANCE-skipped, muted or soloed-out note doesn't advance; RATCH strikes after the first don't; transport start, locate, loop jump and an ALL reset return c to 0.
5. Independence: DRUM on HIT and KIT on 1/4 on one lane read their own columns; DRUM on STEP on a 1/8T lane drifts against a 1/16 lane's STEP.
6. Live velocity, the grid button's playhead and the panel footer follow STEP and HIT walks.
7. Time rates: DRUM VELOCITY TAB's column tests still pass.
8. Layout: two columns; header, sliders or controls, grid button; every frame inside the card at both references and every device layout; nothing clipped ("ACCENT", "127", "STEP", "HIT", "1/16").
9. Sliders: vertical; touch jumps, drag in steps of 1, pushing, double-tap reset, one undo step per drag; the value column is part of the touch area.
10. Toggle: a grid button swaps only its own column; both can be open; the card's height never changes; the state isn't saved or undone.
11. Controls order: direction directly above the grid button, then the rates, then the 2 × 2.
12. Names: each column's name appears once (its header); the grid buttons show no text.
13. MELODIC lanes: the same tab with RIFF and STACK, frame for frame (capture both).
14. Threading: no locks or allocation on the render thread.
15. Existing tests pass.

§6 ACCEPTANCE (check each against this text before calling it done)
- Each column shows tall vertical LEVEL and ACCENT sliders with their numbers beside them and a live meter, under one header with the name, note and live velocity.
- A grid button, just the grid and centred, swaps its own column to that walk's controls and back; the other column is untouched.
- The controls run direction, rates, then LEN · STRIDE / SHIFT · FLIP, upward from the grid button.
- STEP and HIT rates work for every walk, on DRUM and MELODIC lanes.
- No cycle readout, no rate text on the buttons, no repeated names.
- The work is on feature/drum-riff, pushed, and not on main.
- Labels and values only.

§7 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- The vertical sliders are quick and accurate with a finger, including pushing and double-tap.
- Swapping a column to its controls and back feels obvious, and the other column never moves.
- STEP on a triplet lane and HIT on a sparse kit both sound musical and distinct from the time rates.
- The grid buttons read as buttons with no label.

§8 REPORT BACK (in your reply)
1. The findings, with file:line, including the step lengths per rate (0.1(c)) and the hit walk's resets (0.1(e)).
2. Every frame on the tab at both references and every device layout, and any floor that applied.
3. How a lane rate change lands on a STEP walk (2.1), and which paths HIT counts (2.2).
4. Whether VELOCITY GRID had landed.
5. The branch's last commit.
6. Anything in this spec that contradicted the code.

Out of scope: the right-hand panel and its footer (as VELOCITY GRID built them); per-kit-drum trims; other tabs; anything not named here. When done, update the status log and pending tasks on the branch, merge nothing and ship nothing.
