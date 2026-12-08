# FERRY: VELOCITY GRID (raw text, ratified by Paul 2026-12-08)

Notes on how it was taken up (2026-12-08):
- **Where the text lives:** the hand-over said `claude/ferry-velocity-grid.md`; no `claude/` folder exists in the repo, so the raw
  text is kept here beside `Docs/ferry-drum-velocity-tab.md`.
- **Branch:** `feature/drum-riff` is checked out in another worktree (`midi_spark-land`), so the work is committed on
  `feature/velocity-grid`, cut from `origin/feature/drum-riff` (33dedd65, DRUM VELOCITY TAB landed), and pushed as a fast-forward
  to `origin/feature/drum-riff`. Nothing is merged into main. `origin/main` (599b2572: drum tab names POOL/KIT, play buttons
  DRUM/KIT, DRUM lanes default to output A) was merged INTO the branch first (10b2cd49), as DRUM VELOCITY TAB did with 120ac497.
- The hand-over's own summary of the calls the design Claude made: 0.3 stops before MELODIC velocity if MELODIC notes already
  vary their velocity; the DRUM walk gets its own fields copied from the riff once; the grid starts 8 3 5 3 7 3 5 3 and travels
  with presets; tap/drag sets column levels; the bottom-right VEL tab is report-only; nine tabs that don't fit stop the build.

---

FERRY: VELOCITY GRID: velocity gets its own shared grid, the right-hand panel gets a VELOCITY tab in both modes, and MELODIC lanes get the VELOCITY tab with RIFF and STACK walks

Ratified by Paul, 2026-12-08, in chat, from the "Fourfold drum visual pass" canvas (https://claude.ai/artifact/R8x3RcndVcerTiKff9ce6Z), boards "Panel · RIFF and VELOCITY grids" (with its footers as revised: the four lane bars kept on RIFF, eight bars in the same height on VELOCITY, no dots) and "VELOCITY tab · melodic · RIFF and STACK". Build it on the feature branch feature/drum-riff, after DRUM VELOCITY TAB (claude/ferry-drum-velocity-tab.md) has landed there, with the same branch rules (DRUM RIFF 0.3): commit there, push, merge nothing into main, ship nothing. This text amends DRUM VELOCITY TAB and the ferries it amends: where they disagree, this text wins, and every section it doesn't name stands. Read it literally, and audit against this raw text, not a plan paraphrase. Where source disagrees about an existing value, source wins; report each difference. Sizes on the VELOCITY tab follow DRUM VELOCITY TAB as built (including the sizing Paul chose for it: 32-tall slider tracks taking touches across their whole row, live strip rows 14, buttons row 40, riff tile 52 × 32, no text under 9 pt); report every frame.

Paul's aims, from chat: velocity reused the riff grid, so one grid was doing two jobs. Velocity gets its own grid, shared by every lane like the riff, drawn as bars so it can't be mistaken for the riff: the riff is pitch, the velocity grid is dynamics. That frees velocity to work on MELODIC lanes too, where it could be powerful: a melody and its accents can now walk at different lengths and rates and drift against each other. MELODIC lanes get the same VELOCITY tab as DRUM lanes, with RIFF and STACK in place of DRUM and KIT. The RIFF and VELOCITY tabs and grids must look clearly different. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text:
- DRUM VELOCITY TAB 2.1–2.2 and 2.4 (the walks read the lane's riff): every velocity walk now reads the velocity grid (§2.1). DRUM lanes no longer read the riff at all.
- DRUM VELOCITY TAB 1.1 (the DRUM walk uses the riff's own direction, LEN, SHIFT, STRIDE and FLIP NOTES): replaced by its own fields (§1.2).
- DRUM VELOCITY TAB 3.7 (the buttons show the MELODIC RIFF tab's tile): replaced by §3.3 (the velocity grid's tile).
- DRUM KIT TAB 4.4 (the panel in DRUM mode reads VELOCITY · KIT, VELOCITY showing the riff): VELOCITY now shows the velocity grid (§4).
- The right-hand panel's RIFF | STACK switch in MELODIC mode: becomes RIFF · VELOCITY · STACK (§4.1).

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) DRUM VELOCITY TAB as landed: the walk fields, the velocity function, the tab's frames, and every reader of the riff on DRUM lanes.
(b) Everything that sets a MELODIC note's velocity today, for riff notes, stack notes, FILL, ALT and RATCH: any rank or role velocity, the ladder if MELODIC lanes read it, VEL fields, MIX VEL and the rest of the chain.
(c) The right-hand panel as built: the riff grid's frames, cell looks and radius, the RIFF | STACK switch, the four lane bars under the grid (what they show and how they're drawn), the % control, and the panel in DRUM mode.
(d) The bottom-right panel's VEL tab on MELODIC lanes: what it shows and edits, and every field it reads or writes.
(e) The MELODIC tab strip as built: its labels, order and widths at both references and every device layout.
(f) Where the session stores the riff grid, and how it's saved, undone and copied with presets.

0.2 Don't migrate old sessions (Paul: no migration), apart from 1.4.
0.3 Decision point: if 0.1(b) finds that MELODIC lanes today vary velocity by rank, role, a ladder or anything else apart from fixed values and the chain after them, stop after the findings and report before building §2.3. Paul decides what the VELOCITY tab replaces.

Build order, committing at each green step on the branch: (1) the findings; (2) the model and pure functions (§1, §2.1–2.2) with tests 1–5; (3) DRUM lanes reading the velocity grid (§2.3 for DRUM) with tests 6–7; (4) the panel (§4) with tests 8–10; (5) the tab's buttons (§3.3); (6) MELODIC lanes: engine (§2.3) and tab (§3) with tests 11–15; (7) VoiceOver (§5).

SUMMARY
- One velocity grid per session: eight columns, each with a level 1–8, shared by every lane, edited on the right-hand panel's VELOCITY tab, drawn as bars.
- Every lane has two velocity walks over it, each with direction, EVERY, LEN, STRIDE, SHIFT and FLIP and a LEVEL and ACCENT in real velocity: DRUM and KIT on DRUM lanes, RIFF and STACK on MELODIC lanes.
- The VELOCITY tab is the same on both lane types apart from its labels; its two buttons show the velocity grid with that walk's playing column.
- The panel: MELODIC RIFF · VELOCITY · STACK; DRUM VELOCITY · KIT. The VELOCITY grid's footer has eight lane bars, two per lane, in the height the RIFF grid's four take.

§1 MODEL
1.1 Session, additive-Optional, saved with the session: velocityGrid, eight levels (each 1–8). nil, and every new session and preset: 8, 3, 5, 3, 7, 3, 5, 3. Copied with presets as the riff grid is (0.1(f)).
1.2 DRUM lanes: the DRUM walk gets its own fields, drumVelDirection, drumVelLen, drumVelShift, drumVelStride, drumVelFlip, beside drumRiffEvery; the KIT walk keeps DRUM VELOCITY TAB's kitRiff* fields. drumVelLevel, drumVelAccent, kitVelLevel and kitVelAccent are unchanged.
1.3 MELODIC lanes, additive-Optional: riffVelLevel, riffVelAccent, stackVelLevel, stackVelAccent (each 1–127); the RIFF walk: riffVelDirection, riffVelEvery, riffVelLen, riffVelShift, riffVelStride, riffVelFlip; the STACK walk: stackVelDirection, stackVelEvery, stackVelLen, stackVelShift, stackVelStride, stackVelFlip. Ranges and values as DRUM VELOCITY TAB's walks.
1.4 Defaults and decoding: a DRUM lane without §1.2's fields takes them from the riff's direction, LEN, SHIFT, STRIDE and FLIP NOTES once, on decode; every new lane: forward, LEN 8, SHIFT 0, STRIDE 1, FLIP off. MELODIC: every walk forward, S16, LEN 8, SHIFT 0, STRIDE 1, FLIP off; LEVEL and ACCENT as 0.3 decides (until then, 100 and 100).
1.5 LEVEL ≤ ACCENT always, with DRUM VELOCITY TAB 3.4's pushing, for all four pairs on both lane types.
1.6 Undo, one step each: a velocity grid gesture (§4.3, touch down to lift); every tab control as DRUM VELOCITY TAB 1.5.
1.7 Fixed-size storage; no allocation or locks on the render thread.

§2 ENGINE (pure functions in Derivations.swift where marked)
2.1 Column: DRUM VELOCITY TAB 2.1 unchanged, for each walk with its own fields. The rank r at the column is velocityGrid's level for that column (always 1–8; no empty columns).
2.2 Velocity: DRUM VELOCITY TAB 2.2 unchanged, with r from 2.1. Cycle: 2.3 unchanged.
2.3 Which walk each note takes:
- DRUM lanes: as DRUM VELOCITY TAB 2.4, now reading the velocity grid.
- MELODIC lanes: riff notes by the RIFF walk with riffVelLevel and riffVelAccent; stack notes by the STACK walk with stackVelLevel and stackVelAccent. FILL, ALT and RATCH notes take the walk of the part they play, by the paths 0.1(b) found; report each.
- The value takes the chain's place as DRUM VELOCITY TAB 2.4 says (MIX VEL and the 0% rule after it), subject to 0.3 on MELODIC lanes.
2.4 Anchor and resets: every walk uses DRUM RIFF 2.3's anchor (host song position; an ALL reset re-anchors). MELODIC lanes' own resets and MELODY restarts don't move their velocity walks.
2.5 MELODIC lanes' riff and stack themselves (pitch, walks by hits, stack rules) are unchanged.
2.6 Live velocity: DRUM VELOCITY TAB 2.6 for all four walks.

§3 THE VELOCITY TAB
3.1 DRUM lanes: as DRUM VELOCITY TAB §3 as built, apart from 3.3.
3.2 MELODIC lanes: the same tab, frame for frame, with these labels: the blocks and buttons "RIFF" and "STACK" for "DRUM" and "KIT"; RIFF's note is the riff note that sounded last, STACK's the stack note that sounded last (number and name, "64 E4"); STACK takes KIT's looks. The tab strip in MELODIC mode gets VELOCITY after RIFF, the other labels as built (0.1(e)); report its widths, and if nine tabs don't fit a layout, stop and report.
3.3 The grid buttons' tile (both lane types), 52 × 32 at the chosen sizing: the velocity grid in the panel's look (§4.2), cell for cell, scaled, with no labels or footer. This walk's current column carries a playhead: a column-wide box 3 taller than the tile, radius 4, fill #F2F4F7 at 18% with a 2 inner border of #F2F4F7 at 75%, moving to each new column as the walk moves (by STRIDE, both ways on ping-pong).
3.4 With a MELODIC lane's stack silent or empty, its STACK block and button stay live and draw normally.

§4 THE RIGHT-HAND PANEL
4.1 Tabs: MELODIC RIFF · VELOCITY · STACK, three equal tabs in the shared tab look; DRUM VELOCITY · KIT. The panel remembers its tab per mode as built.
4.2 VELOCITY, in the riff grid's frames as built (0.1(c)): eight columns, eight rows (8 at the top).
- The left column shows the level numbers 8 to 1 in the riff grid's rank-number type, #55565C, with no box fill.
- Cell looks, by column level v: rows above v #222327; row v #F2F4F7; rows below v #F2F4F7 at 14% + 50% × row ÷ 8 (row 1 at 20%, row 7 at 58%). Cell radius 4 (the riff grid's is larger, as built).
- The header row (lane chips or column numbers, as built) is unchanged.
4.3 Editing: a touch on a cell sets its column's level to that cell's row; dragging sets every column the finger crosses to the row under it. One undo step per gesture. Every lane's walks read the new levels at once.
4.4 VELOCITY's footer, in the frame of the RIFF grid's four lane bars and the % control:
- The left box: the % control's box and fill, empty, inert.
- Eight bars in the four bars' height, two per lane, lane 1 at the top: first the lane's DRUM or RIFF walk, then its KIT or STACK walk. Each bar spans the eight columns in segments, the grid's column gap apart, radius 2, 5 tall. First walk: the lane colour at 100% on its current column, 22% on the others. Second walk: 60% on its current column, 10% on the others. 2 between a lane's two bars, 4 between lanes, the group centred in the footer's height. If the footer can't hold 5-tall bars, shrink them evenly (not below 3) and report.
4.5 RIFF: the riff grid, its four lane bars and % control as built (MELODIC only; DRUM mode doesn't show the riff).
4.6 STACK and KIT: as built.

§5 VOICEOVER
5.1 Panel tabs: as built, with "Velocity" added.
5.2 Velocity grid: eight adjustable elements, "Velocity column 3", steps of 1, value "level 5".
5.3 Footer: one static element per lane, "Lane 1, riff column 2, stack column 6" (or "drum", "kit").
5.4 MELODIC VELOCITY tab: as DRUM VELOCITY TAB §5 with "Riff" and "Stack" for "Drum" and "Kit".

§6 TESTS (macOS target)
1. Defaults: velocityGrid 8, 3, 5, 3, 7, 3, 5, 3; walks as 1.4; DRUM lanes without §1.2's fields take the riff's values once.
2. Grid: levels stay in 1–8; presets carry the grid; one undo step per gesture.
3. Column and velocity: DRUM VELOCITY TAB tests 2–4 pass with r from velocityGrid.
4. Shared grid: one edit changes the next velocity of every walk reading that column, on every lane.
5. Independence: a MELODIC lane's RIFF walk at S16 and STACK walk at S4 backward read their own columns over 8 bars; the riff's pitch walk is unchanged.
6. DRUM lanes: editing the riff grid changes no DRUM velocity; editing the velocity grid does.
7. DRUM regression: everything DRUM VELOCITY TAB tests apart from the riff source.
8. Panel tabs: MELODIC RIFF · VELOCITY · STACK, DRUM VELOCITY · KIT; RIFF and STACK as before (capture before).
9. Velocity grid looks: 4.2's colours per row and level; radius 4; no box on the level numbers.
10. Footer: eight bars in the four bars' frame; each lane's two bars light their own walks' columns; nothing clipped.
11. MELODIC routing: riff notes by RIFF, stack notes by STACK, FILL, ALT and RATCH as reported.
12. MELODIC chain: MIX VEL and the 0% rule after 2.2; with LEVEL equal to ACCENT a lane plays one velocity.
13. MELODIC tab: frames match the DRUM tab's at every layout; labels RIFF and STACK; notes as 3.2.
14. Tab strip: VELOCITY after RIFF in MELODIC mode; widths reported; nothing truncated.
15. Buttons: the tile matches the panel's look; the playhead follows each walk, STRIDE and ping-pong included.
16. Threading: no locks or allocation on the render thread.
17. Existing tests pass.

§7 ACCEPTANCE (check each against this text before calling it done)
- One velocity grid, drawn as white bars, shared by every lane and edited on the panel's VELOCITY tab; the RIFF grid looks as it did.
- DRUM lanes read velocity from the velocity grid, never the riff.
- MELODIC lanes have the VELOCITY tab with RIFF and STACK, each with its own walk, LEVEL and ACCENT.
- The VELOCITY footer shows eight bars, two per lane, in the height of the RIFF grid's four.
- The VELOCITY tab's buttons show the velocity grid with a moving playhead.
- The work is on feature/drum-riff, pushed, and not on main.
- Labels and values only.

§8 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- RIFF and VELOCITY are told apart at a glance on the panel and on the tabs.
- The eight footer bars read as four lanes of two walks at real size.
- Painting the velocity grid with a finger is quick and accurate.
- A melody with its velocity walk at a different LEN and EVERY sounds musical, not random.

§9 REPORT BACK (in your reply)
1. The findings, with file:line, including everything that sets MELODIC velocity today (0.1(b)) and what the bottom-right VEL tab does (0.1(d)).
2. If 0.3 stopped the build: what MELODIC velocity does today and the options.
3. Every frame on the panel and both tabs at both references and every device layout.
4. The MELODIC tab strip's widths.
5. The branch's last commit.
6. Anything in this spec that contradicted the code.

Out of scope: the bottom-right VEL tab's future (report only); per-kit-drum trims; per-lane velocity grids; more than eight columns; changes to the riff, stack or their tabs apart from §4.1's panel tabs; anything not named here. When done, update the status log and pending tasks on the branch, merge nothing and ship nothing.
