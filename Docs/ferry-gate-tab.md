FERRY: GATE TAB: gate gets its own walks and an 8 × 4 grid beside velocity's, in fixed musical lengths that end at the part's next note; velocity's grid drops to four levels; per-step VEL and GATE overrides go

Ratified by Paul, 2026-12-09, in chat, from the "Fourfold drum visual pass" canvas (https://claude.ai/artifact/R8x3RcndVcerTiKff9ce6Z), boards "Panel · VEL and GATE split grid · v2" (column numbers removed) and "GATE tab · drum · SHORT and LONG" (with the v2 tiles). Build it on the feature branch feature/drum-riff, with the same branch rules (DRUM RIFF 0.3): commit there, push, merge nothing into main, ship nothing. Build it on top of DRUM VELOCITY TAB (claude/ferry-drum-velocity-tab.md), VELOCITY GRID (claude/ferry-velocity-grid.md) and VELOCITY TAB V2 (claude/ferry-velocity-tab-v2.md), as far as each has landed; report what had. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. Read it literally, and audit against this raw text, not a plan paraphrase. Where source disagrees about an existing value, source wins; report each difference. Sizes are on the canvas (the panel 560 wide; the tab's card 682 wide), scaled to the app as built, with VELOCITY TAB V2's floors; report every frame.

Paul's aims, from chat: short gates on DRUM lanes were cutting notes off, and gate deserves the same treatment as velocity. Velocity only needs four levels, and so does gate, so the panel's grid becomes two 8 × 4 halves: GATE above VEL. Gate gets its own walks, separate from velocity's, because phrasing drifting against accents is the musical point and one walk edited from two tabs would be confusing. The GATE tab is the VELOCITY tab with SHORT and LONG in place of LEVEL and ACCENT. A note's length is a fixed musical length, not a share of the step, so it doesn't change with the lane's rate, spacing or fills; a part's previous note always ends when that part plays again, so lengths never overlap and the top setting, NEXT, holds a note until the part's next note (one lit hit with NEXT sustains the whole pass); and a minimum length in milliseconds stops fast lanes producing notes too short to sound. Per-step VEL and GATE overrides are dropped: both are per lane now. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text:
- VELOCITY GRID 1.1 and 2.1 (velocityGrid, levels 1–8): levels 1–4 (§1.1); DRUM VELOCITY TAB 2.2's velocity function: r in 1–4 (§2.1).
- VELOCITY GRID §4 (the panel's VELOCITY tab, its looks and its eight-bar footer): replaced by §4.
- VELOCITY GRID 3.3 and VELOCITY TAB V2 3.6 (the grid button's tile): the VEL half only, 8 × 4 (§3.3).
- The bottom-right panel's per-step VEL and GATE rows (FX tab ferry 11.9) and any per-step VEL or GATE override (0.1(d)): removed from the interface and no longer read (§5).
- Every gate control that sets note length today (0.1(c)), MIX's GATE included: replaced by the GATE tab (§2.3, §5.2).

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) What has landed of DRUM VELOCITY TAB, VELOCITY GRID and VELOCITY TAB V2: fields, functions, the panel and both tabs, with frames.
(b) velocityGrid's storage and every reader.
(c) Every path that sets a note's length today, per lane mode and part (riff, stack, main drum, swap, layer, FILL, ALT, RATCH): MIX's GATE, per-step GATE, ties, legato, and the note-off scheduling, including how note-off integrity works on stop, mute, solo and mode changes.
(d) Every per-step VEL and GATE override and where it's drawn and read (the FX tab's rows, the bottom-right VEL tab, anything else).
(e) The tab strip in both modes and whether ten tabs fit every layout.
(f) The settings page: where a new setting would go.

0.2 Don't migrate old sessions (Paul: no migration), apart from 1.2.
0.3 If 0.1(e) finds the MELODIC strip can't fit ten tabs at some layout, stop after the findings and report the widths.

Build order, committing at each green step on the branch: (1) the findings; (2) the model and pure functions (§1, §2.1–2.2) with tests 1–6; (3) note lengths in the engine (§2.3–2.5) with tests 7–11; (4) the panel (§4) with tests 12–14; (5) the GATE tab and the VELOCITY tab's tile (§3) with tests 15–17; (6) removals (§5); (7) VoiceOver (§6).

SUMMARY
- Session: velocityGrid and gateGrid, eight columns each, levels 1–4.
- Every part (DRUM, KIT, RIFF, STACK) has a velocity walk (as built) and a gate walk of its own, each with direction, EVERY (with STEP and HIT), LEN, STRIDE, SHIFT and FLIP; plus SHORT and LONG lengths.
- A note's length: the gate walk's level spread from SHORT (level 1) to LONG (level 4), in musical lengths at the host tempo; ended early by the part's next note; never shorter than the minimum.
- The panel's VEL · GATE tab: GATE above VEL, each 8 × 4 with its own four-bar footer.
- The GATE tab: VELOCITY TAB V2 frame for frame, with SHORT and LONG.

§1 MODEL
1.1 Session, additive-Optional: gateGrid, eight levels 1–4; nil and every new session and preset: 4, 2, 3, 2, 4, 2, 3, 2. velocityGrid's levels become 1–4; nil and new: 4, 2, 3, 2, 4, 2, 3, 2. Both copied with presets as the riff grid is.
1.2 A stored velocityGrid level v from 1–8 decodes as ceil(v ÷ 2).
1.3 Per lane, additive-Optional, for each part (drum, kit on DRUM lanes; riff, stack on MELODIC lanes): <part>GateShort and <part>GateLong (each a stop from §2.2's list; Short ≤ Long, with VELOCITY TAB V2's pushing); and a gate walk: <part>GateDirection, <part>GateEvery, <part>GateLen, <part>GateShift, <part>GateStride, <part>GateFlip, with the velocity walks' ranges and values.
1.4 Defaults: Short and Long 1/16 on every part; each gate walk a copy of its part's velocity walk at the time the lane is created (a copy, not a link).
1.5 Session setting, additive-Optional: minNoteMs, 1–50, default 10.
1.6 Undo: one step per slider drag, double-tap, grid gesture, walk control tap or hold, and setting change. Which view each column shows stays unsaved UI state (VELOCITY TAB V2 1.2).
1.7 Fixed-size storage; no allocation or locks on the render thread.

§2 ENGINE (pure functions in Derivations.swift where marked)
2.1 Velocity, pure: r is velocityGrid's level (1–4) at the velocity walk's column; r′ = 5 − r with FLIP on, r with it off; velocity = round(L + (r′ − 1) × (A − L) ÷ 3), halves up, in 1–127. Columns and walks as built (VELOCITY TAB V2 §2).
2.2 Length stops, in order, shortest first, each with its label: 1/64T, 1/64, 1/64., 1/32T, 1/32, 1/32., 1/16T, 1/16, 1/16., 1/8T, 1/8, 1/8., 1/4T, 1/4, 1/4., 1/2T, 1/2, 1/2., BAR, NEXT. Lengths are note values at the host tempo (BAR is the host bar; report what the engine knows of meter, else 4/4). NEXT is unlimited (2.4 ends it).
2.3 Length, pure: g is gateGrid's level (1–4) at the gate walk's column (same column rules as velocity, its own fields); g′ = 5 − g with the gate walk's FLIP on, g with it off. S and L are the lengths of Short and Long; while Long is NEXT, L for levels 1–3 is BAR's length. Length = S × (L ÷ S)^((g′ − 1) ÷ 3) (an even spread on a log scale), except that g′ = 4 with Long at NEXT is unlimited. Short equal to Long gives one length.
2.4 Ending, per part: before a part sends a note-on, it ends every note it still holds (riff notes for the riff, stack notes for the stack, the main drum's notes for DRUM, kit notes for KIT; FILL and ALT notes count as the part whose drum or notes they play, reported). Otherwise a note ends after its length. Note-off integrity on stop, mute, solo and mode change as built.
2.5 Floor: no note is shorter than minNoteMs. RATCH strikes keep their built spacing; each strike's length is the shorter of 2.3's length and the time to the next strike, never under minNoteMs; report the built strike lengths.
2.6 Live values: per part, the engine publishes the last note's velocity (as built) and its length as the nearest stop label, or NEXT, lock-free as DRUM VELOCITY TAB 2.6.

§3 THE GATE TAB AND THE VELOCITY TAB'S TILE
3.1 Tab strip: GATE right after VELOCITY in both modes (DRUM: POOL · EUCLID · VELOCITY · GATE · KIT · RESETS · FILL · ALT · MIX, labels as built otherwise; MELODIC: VELOCITY · GATE after RIFF), subject to 0.3.
3.2 The GATE tab: VELOCITY TAB V2 §3 frame for frame, both lane types, with:
- Keys "SHORT" and "LONG"; values the stop labels ("1/16", "1/8.", "BAR", "NEXT"), in the value column at a size that fits "1/64T" and "NEXT" without clipping (no smaller than 9 pt; report it).
- Tracks with the twenty stops evenly spaced, 1/64T at the bottom and NEXT at the top; a drag snaps to stops. The band from SHORT to LONG in the gate tint (3.4) at 26% on DRUM and RIFF, 16% on KIT and STACK.
- The header's live value: the playing length's label (2.6), in the lane colour.
- The meter: filled to the playing length's stop position, in VELOCITY TAB V2's looks.
- The controls view and its walk controls write the gate walk's fields.
- The grid button's tile: the GATE half, 8 × 4, in §4.3's looks, with this gate walk's playhead (VELOCITY GRID 3.3's playhead).
3.3 The VELOCITY tab's grid button tile: the VEL half, 8 × 4, in §4.2's looks, with the velocity walk's playhead.
3.4 Gate tint: #C4B8FF.

§4 THE RIGHT-HAND PANEL
4.1 Tabs: DRUM VEL · GATE · KIT, two equal tabs reading "VEL · GATE" and "KIT"; MELODIC RIFF · VEL · GATE · STACK, three equal tabs reading "RIFF", "VEL · GATE", "STACK". The header row holds the tabs only, with the 64-wide box at the leading edge; no column numbers.
4.2 The VEL · GATE view, in the riff grid's frames as built, top to bottom: the GATE half, 6, its footer, 10, the VEL half, 6, its footer. Each half: a 64-wide label box (#26272C, radius 10, "GATE" or "VEL", 13, heavy, 0.12 em, #C9CAD0), 10, eight columns by four rows, 6 apart, rows 4 at the top, cell radius 5. The two halves share the height left after the footers equally. VEL cells, by column level v: rows above v #222327 with a 1 inner border #2C2D33; row v #F2F4F7; rows below v #F2F4F7 at 14% + 50% × row ÷ 4.
4.3 GATE cells, by column level g: rows above g as VEL's unlit; row g the gate tint at 85%; rows below g the gate tint at 16% + 12% × row. Every lit GATE cell holds a length line: 5 tall, radius 3, 6 in from the cell's leading edge, vertically centred, row × 25% of the cell's inner width long; #151518 on row g, #F2F4F7 at 85% below it.
4.4 Each half's footer: 34 tall, the 64 column empty, then four bars (lane 1 at the top), 5 tall, 3 apart, centred, each in eight segments the grid's column gap apart, radius 2. For the half's two walks of each lane (VEL: the lane's velocity walks; GATE: its gate walks): the first walk's column (DRUM or RIFF) the lane colour at 100%; the second walk's column (KIT or STACK) at 50%; both on one column: 100% with a 1 inner border #F2F4F7; other segments 14%.
4.5 Editing: a touch on a cell sets that half's column level to the cell's row; dragging sets every column crossed in that half. One undo step per gesture.
4.6 RIFF, STACK and KIT: as built.

§5 REMOVALS
5.1 Per-step VEL and GATE overrides (0.1(d)): not drawn and not read. Their stored values stay decodable. The bottom-right panel's strip loses the VEL tab if 0.1(d) finds it is a per-step override; report what it was.
5.2 MIX's GATE and every other note-length control 0.1(c) found: not drawn and not read; note length comes only from §2.3–2.5. Report each. MIX's VEL is unchanged.
5.3 The settings page gains MIN NOTE (minNoteMs), a stepper 1–50 ms in the page's looks (0.1(f)).

§6 VOICEOVER
6.1 GATE tab: as VELOCITY TAB V2 §4 with "Drum short", "Drum long" ("Kit…", "Riff…", "Stack…"), values the stop names ("one sixteenth dotted", "bar", "next"), steps of one stop; live text "Drum gate one sixteenth"; grid buttons "Drum gate walk" etc.
6.2 Panel: eight adjustable elements per half, "Gate column 3" and "Velocity column 3", value "level 2"; each footer one element per lane, "Lane 1, gate, drum column 1, kit column 4".
6.3 MIN NOTE: an adjustable element "Minimum note length", value "10 milliseconds".

§7 TESTS (macOS target)
1. Defaults: both grids 4, 2, 3, 2, 4, 2, 3, 2; Short and Long 1/16; gate walks equal to the velocity walks on new lanes; minNoteMs 10.
2. Decode: a stored velocityGrid 8, 1, 5, 2 opens as 4, 1, 3, 1.
3. Velocity: L 60, A 120: r 1 → 60, 2 → 80, 3 → 100, 4 → 120; FLIP reverses it.
4. Length: Short 1/16, Long 1/4 at 120 BPM (125 ms and 500 ms): g 1 → 125, 2 → about 198, 3 → about 315, 4 → 500 ms. Long NEXT: g 4 unlimited, g 1–3 spread to BAR. Short equal to Long: one length.
5. Stops: twenty in 2.2's order; a drag snaps; Short never above Long, with pushing.
6. Gate walks: columns from their own fields, independent of the velocity walks; a gate walk created as a copy doesn't follow later velocity changes.
7. Ending: a part's next note-on ends its held notes first; one lit hit with Long NEXT sustains the whole pass and ends at the next pass's hit; riff and stack end only their own notes.
8. Rate independence: a note at 1/8 is the same length on a 1/16 lane and a 1/32 lane, and during a fill.
9. Floor: at 1/64T and 200 BPM no note is under minNoteMs; changing minNoteMs takes effect on the next note.
10. RATCH: strikes keep their spacing; each strike ends before the next and is never under minNoteMs.
11. Note-off integrity: stop, mute, solo and mode change end held notes, NEXT ones included.
12. Panel: VEL · GATE tab; GATE half above VEL half, each with its four-bar footer; no column numbers; looks as 4.2–4.4; every frame inside the panel at both references and every device layout.
13. Footer: each bar shows both walks of its lane for its half, with the both-on-one-column look.
14. Editing: gestures set only their own half.
15. GATE tab: frames match the VELOCITY tab's; keys SHORT and LONG; stop labels unclipped; live label and meter follow 2.6.
16. Tiles: the VELOCITY tab's buttons show the VEL half, the GATE tab's the GATE half, each with its own walk's playhead.
17. Tab strip: GATE after VELOCITY in both modes; nothing truncated (or 0.3 stopped the build).
18. Removals: no per-step VEL or GATE anywhere; MIX shows no GATE; MIX VEL still scales velocity.
19. Threading: no locks or allocation on the render thread.
20. Existing tests pass.

§8 ACCEPTANCE (check each against this text before calling it done)
- The panel's VEL · GATE tab shows GATE above VEL, each 8 × 4 with its own footer, gate cells tinted with length lines.
- The GATE tab matches the VELOCITY tab with SHORT and LONG in musical lengths up to NEXT.
- Note lengths don't change with the lane's rate; a part's next note always ends its last; nothing is shorter than MIN NOTE.
- One lit hit with LONG at NEXT sustains the whole pass.
- No per-step VEL or GATE overrides, and no second gate control on MIX.
- The work is on feature/drum-riff, pushed, and not on main.
- Labels and values only.

§9 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- Short DRUM hits now sound on a GM drum app and a sampler in gate mode at 1/32 and 140 BPM.
- NEXT on a single lit hit sustains a melodic note for the whole pass and releases cleanly at the next hit.
- GATE and VEL halves are told apart at a glance and both feel tappable at real size.
- A gate walk drifting against the velocity walk sounds like phrasing, not randomness.

§10 REPORT BACK (in your reply)
1. The findings, with file:line, including every note-length path (0.1(c)) and override (0.1(d)).
2. Every frame on the panel and the GATE tab at both references and every device layout.
3. How 2.4's ending and 2.5's floor were built, and the RATCH strike lengths before and after.
4. What the meter knows (2.2).
5. The tab strip widths (0.3).
6. The branch's last commit.
7. Anything in this spec that contradicted the code.

Out of scope: per-kit-drum trims; per-lane grids; more than four levels; changes to the riff, stack, KIT or other tabs apart from those named; anything not named here. When done, update the status log and pending tasks on the branch, merge nothing and ship nothing.
