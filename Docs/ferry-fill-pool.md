# FERRY: FILL POOL (raw text, Paul 2026-12-12)

The raw ferry text as Paul sent it, kept verbatim so the build can be audited against it. Findings: `Docs/fill-pool-findings.md`.
Two answers Paul gave in chat on 2026-12-12 before the build amend it (they are at the foot of this file).

---

FERRY: FILL POOL: on DRUM lanes the FILL tab's DRUMS and 3RD give way to a pool of four fill drums and a LAND drum, each taking its note and output from the lane's DRUM or KIT template; a POOL pop-up edits them

Ratified by Paul, 2026-12-12, in chat, from board C ("C · FILL POOL · tiles toggle · POOL opens the editor · DRUM | KIT per slot and LAND") on the "Fourfold FILL · drums" canvas (https://claude.ai/artifact/CLhyQK1ha4vrQFVHfP5z4Z). Build on main. Build it on top of FILL · DRUMS (claude/ferry-fill-drums.md), DRUM KIT TAB (claude/ferry-drum-kit-tab.md), DRUM VELOCITY TAB and VELOCITY TAB V2 with its amendment 1, the GATE tab (claude/ferry-gate-tab.md) and KIT CARD AND RANK ROLES (claude/ferry-kit-card-roles.md), as far as each has landed; report any that hasn't. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. The canvas isn't shared with you, so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Sizes are in pt at FILL TAB V2's reference (FILL content area about 360 × 231); the canvas draws at 2×. Where source disagrees about an existing value, source wins; report each difference.

Paul's aims, from chat: a drummer fills mostly round the toms, high to low, often from the snare, with the hats stopped and sometimes the kick underneath, and lands on a crash with the kick. So a fill gets its own small set of drums, a pool, plus a separate landing drum. The lane has two templates, DRUM and KIT, which may point at different outputs, so every fill note is chosen from one of those two templates and goes out through that side's output: never a merged list, never a raw 0–127 pitch with no output. The pool's notes are set in a pop-up with full-size selectors; the tab itself shows plain tiles that toggle live. The kit's own walk doesn't play inside a fill, as a drummer's hands leave the hats. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text, on DRUM lanes only:
- FILL · DRUMS §1.1 fillDrums and fillThird, and 1.4 (neutral): replaced by §1. Both fields stay stored and decodable and are no longer read or written.
- FILL · DRUMS 2.3 (DRUM), 2.4 (pitch), 2.5 (velocity, gate, routing) and 2.6 (LAND): replaced by §2.
- FILL · DRUMS 3.1's dimming of ORDER, 3.3 (DRUMS), 3.4 (3RD), 3.5 (LAND) and 3.7 (lane colour): replaced by §3.
- FILL · DRUMS §4 (the roll row's three rows): replaced by §5.
- FILL · DRUMS 5.2–5.4 (VoiceOver for DRUMS, 3RD, LAND): replaced by §6.
- FILL · DRUMS 2.7 (the kit silent in a fill region) and 2.8 (counting as if no fill) stand, extended by 2.7 here.
MELODIC lanes and their FILL tab are unchanged.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The FILL tab as built on DRUM lanes: rows 3 and 4, DRUMS, 3RD (including why its value draws as "•••" before the note name on Paul's iPad screenshot of 2026-12-11), LAND, and every frame at both references and every device layout.
(b) The fill engine on DRUM lanes as built: how MAIN, 2ND and 3RD resolve to notes today (what 2ND plays now the kit walks several lit ranks), and ORDER's five branches.
(c) Velocity and gate for fill notes as built: how FILL MAIN and 3RD take the DRUM walk and FILL 2ND the KIT walk (DRUM VELOCITY TAB test 7, VELOCITY TAB V2 2.2's HIT count), where SWELL applies, where LAND's third drum takes its velocity, and which GATE tab gate each uses.
(d) Routing and muting: the PLAY DRUM and PLAY KIT parts, DRUM OUTPUT and KIT OUTPUT masks, solos, MIX mutes and NUDGE, and the same-pitch rule per part.
(e) Templates: the effective drumTemplate and kitTemplate (following and LANE n included), each template's note list, the off-template helper, and the KIT tab's note selector (steps, hold-repeat, vertical drag, audition, double-tap).
(f) The RANKS pop-up as built (KIT CARD AND RANK ROLES §10): its frame over the card, how it opens and closes, and dismissal by tapping outside.
(g) The kit's pass position (KIT CARD AND RANK ROLES 2.4) and the second-drum counters inside a fill region as built.
Names here come from earlier ferries; search for them, don't trust them. Ask only if something here contradicts the code. Do not guess; report.

0.2 Don't migrate old sessions (Paul: no migration). Hide, don't delete; report anything you delete.

Build order, committing at each green step: (1) the findings; (2) the model and pure functions (§1, §2) with tests 1–8; (3) the engine; (4) the tab (§3) with tests 9–11; (5) the pop-up (§4) with tests 12–14; (6) the bar cells (§5) with test 15; (7) VoiceOver (§6).

SUMMARY
- Per DRUM lane: a fill pool of four slots, each a note, a source (DRUM or KIT) and on/off; and a LAND note with its own source.
- A slot's source decides which template filters its note and which part (PLAY DRUM or PLAY KIT) and output it plays through.
- The FILL tab's row 3: a POOL button and four tiles (tap toggles a slot), and a LAND tile (tap toggles LAND). Row 4: BREAK takes the whole of column 4.
- POOL opens a pop-up with five rows (1, 2, 3, 4, LAND): an on/off label, a DRUM | KIT switch with the template's name under it, and a full-size note selector.
- ORDER walks the lit slots 1 → 4; GAPS keeps the lane's own drum on its hits. ORDER never dims.
- Defaults: 50 48 45 41, all lit, source KIT; LAND 49, source KIT, on as built.

§1 MODEL
1.1 Per lane, additive-Optional, saved with the session:
- fillPool: 4 × MIDI note 0–127 [50, 48, 45, 41].
- fillPoolSource: 4 × DRUM | KIT [KIT ×4].
- fillPoolLit: 4 × Bool [all true]; never all false.
- fillLandNote: MIDI note 0–127 [49].
- fillLandSource: DRUM | KIT [KIT].
LAND's on/off stays the built field.
1.2 nil, and every new lane, preset and session, decode to the defaults. Decode an all-false fillPoolLit as all true. Old DRUM sessions therefore fill with the pool's defaults, not with their old MAIN/2ND/3RD choice: report the change (test 1).
1.3 Changing a template never changes a stored pool or LAND note (the HARMONY ferry's never-remap rule). Changing a slot's source never changes its note.
1.4 Neutral (FILL TAB V2 1.6) on DRUM lanes: ORDER GAPS and HITS KEEP, with V2's other neutral values and LAND off. It sounds as no fill apart from 2.5's velocity and gate. The pool's fields aren't part of neutral.
1.5 The fields travel every path FILL §1.3 lists, including lane copy, paste and compare (FILL TAB V2 6.2). Where APPLY TO ALL is offered it doesn't copy fill fields (unchanged).
1.6 Undo, one step each: a tile or pop-up label toggle that changes fillPoolLit; a LAND toggle; a source change; a chevron tap; a held chevron (one step per hold); a drag; a double-tap reset.
1.7 fillPool, fillPoolSource, fillPoolLit, fillLandNote and fillLandSource stay stored on MELODIC lanes and do nothing there.
1.8 Render thread: fixed-size storage, no allocation, no locks.

§2 ENGINE (pure functions in Derivations.swift; DRUM lanes only)
Order per region as FILL · DRUMS §2, with DRUM replaced by POOL (2.2). k is a slot's index in time order, N the region's slot count, i = k the forward step.
2.1 Let lit be the lit pool slots in slot order 1 → 4, and n its length (1–4).
2.2 POOL, per sounding slot:
- RUN: lit[⌊k × n / N⌋] (k over every slot, sounding or not), so the region splits into n even blocks, slot 1 first.
- ALT: lit[k mod n].
- GAPS: if forward step i is a hit of the lane's rhythm (as the lane would play it without the fill: custom steps and ALT included), the lane's own drum; otherwise lit[g mod n], where g counts the region's sounding non-hit slots from 0 in time order.
- SHUFFLE: lit[⌊r × n⌋], r ∈ [0, 1) from FILL TAB 2.2's SHUFFLE seed at the same sequence position as before.
- STUTTER: lit[0].
Canvas check (E(3,8), HITS ALL, ×1, BAR, so N 8; pool 50 48 45 41 all lit; lane drum 36): RUN 50 50 48 48 45 45 41 41; ALT 50 48 45 41 50 48 45 41; GAPS 36 50 48 36 45 41 36 50; STUTTER 50 ×8.
2.3 Pitch: a pool slot plays its fillPool note. GAPS's hit slots play the lane's drum note.
2.4 Routing and muting: a slot with source DRUM, GAPS's drum notes, and LAND with source DRUM go as the PLAY DRUM part (DRUM OUTPUT, its PLAY button, solos, MIX mutes, NUDGE); a slot or LAND with source KIT goes as the PLAY KIT part (KIT OUTPUT and the same). Use the paths 0.1(d) found. The same-pitch rule applies within each part as built.
2.5 Velocity and gate: DRUM-source notes (pool slots, GAPS's drum notes) take velocity and gate exactly as FILL MAIN and 3RD do as built; KIT-source notes exactly as FILL 2ND does as built (0.1(c)), including whether each counts in its walk's HIT count and where SWELL applies. ROLL strikes are the fill's own, as built. The LAND note takes its source side's ACCENT value (the VELOCITY tab's DRUM or KIT ACCENT slider) and that side's gate. Pool notes take no kit-drum trim, even where a pool note equals a kit rank's note; report if the built path would apply one.
2.6 LAND on DRUM lanes: as built (the downbeat after the region), plus fillLandNote once at that bar's first step, through its source's part (2.4), at 2.5's velocity, with the lane's drum if the lane has a hit there (that hit unchanged). With LAND off nothing extra sounds.
2.7 FILL · DRUMS 2.7 and 2.8 stand: inside a fill region the kit's own notes (swap, layer, ON picks, DELAY) don't sound; the kit's counters and the accent spread count as if no fill played. Add: the kit's pass position (KIT CARD AND RANK ROLES 2.4) also advances as if no fill played, so the kit's walk lines up the same after a fill as with FILL off. Report how this was done.
2.8 BREAK, CHANCE, RUSH, SPEED, LENGTH, LOOP, HITS, SWELL, ROLL, the bar picks, the rejoin and FILL TAB V2 6.1 are unchanged. With the transport stopped nothing here sounds.

§3 THE TAB ON DRUM LANES (canvas board C; looks as FILL TAB V2 §4–§5 unless named)
3.1 Row 2, ORDER: as FILL · DRUMS 3.1, but always live and never dimmed (GAPS is useful with one slot). RUN keeps the neutral look.
3.2 Row 3 holds two tiles, 4.5 apart, in V2's tile looks: POOL (the row's width less LAND and the gap; 294.5 on the canvas's 359.5) and LAND (60.5). Report both at every reference and layout. No tile labels ("POOL" and "LAND" are inside the controls).
3.3 The POOL tile: inset 4, gap 3, the full inner height:
- The POOL button, 48 wide: fill #33363D, radius as V2's segments, "POOL" 6.5 pt heavy 0.12 em #F2F4F7, sp3, a down chevron drawn as a stroke (1.4 pt, round caps, 6 pt) #AAB0BA; the group centred. A tap opens the pop-up (§4).
- Four slot tiles, equal widths, radius as V2's segments, each centred top to bottom: the note number 9.5 pt heavy, sp1, its name 6 pt bold (name format as the KIT tab).
  - Lit: V2's selected look (lane20 fill, 1 pt lane100 inner border); number #F2F4F7, name #C9CDD5.
  - Unlit: #22242A; number #8A909A, name #6B707A.
  - Off-template (the note isn't in its source's effective template): the KIT tab's off-template treatment (DRUM KIT TAB 3.4: number #6E7480, name #55565C, the dashed line under the number), over either look.
- A tap toggles that slot in fillPoolLit. Tapping the only lit slot does nothing (no undo step).
3.4 The LAND tile: inset 4, one toggle filling it: "LAND" 5 pt heavy 0.12 em, sp1, fillLandNote 8.5 pt heavy, centred as a group; on: V2's selected look, label #C9CDD5, note #F2F4F7; off: #22242A, label #6B707A, note #8A909A; off-template as 3.3. A tap toggles LAND. It replaces row 4's LAND toggle.
3.5 Row 4: SWELL, ROLL, CHANCE as built; BREAK takes the whole of column 4.
3.6 Rows 1–2, the FILL tile, the bar cells' frames and LOOP are unchanged.
3.7 Lane colour on DRUM lanes: lit slot tiles, LAND on, ORDER's non-RUN selections, and everything V2 already lists. A fresh DRUM lane shows it on its four lit tiles and LAND (if on).
3.8 Nothing on the tab shows a source, a template or an output.

§4 THE POOL POP-UP
4.1 It opens over the lane card in the frame the RANKS pop-up uses (0.1(f)); on the canvas it covers the whole card body below the strip (359.5 × 231). Fill #2B2E35, radius 7, a 0.5 pt #3A3D44 border and the built pop-up shadow. It closes on the close button, on a tap outside it, or on POOL again, as the RANKS pop-up does. Report its frame at every reference and layout.
4.2 Inside, inset 8, top to bottom 5 apart: a header, 20 tall: "POOL" 7.5 pt heavy 0.14 em #F2F4F7 leading; a close button trailing, 24 × 20, #22242A, an × drawn as strokes (1.3 pt, round caps) #C9CDD5. Then five rows, each 33 tall: 1, 2, 3, 4, LAND.
4.3 Each row, left to right, 5 apart:
- The label, 38 wide: a toggle showing "1"–"4" or "LAND", 7 pt heavy 0.08 em, in 3.3's lit and unlit looks (lane colour when on). A tap toggles that slot (as 3.3, never all off) or LAND.
- The source, 84 wide: a DRUM | KIT segmented control in KIT CARD AND RANK ROLES 3.4's neutral style, 6 pt heavy labels, taking the row's height less 9; under it, 2 apart, the effective template's name for the chosen side (5.5 pt bold 0.1 em #8A909A, centred, an ellipsis if it can't fit; never "CUSTOM", never "GM"). A tap writes fillPoolSource (or fillLandSource).
- The note selector, the rest of the width: a "‹" segment 32 wide, the value box, a "›" segment 32 wide, 2 apart, each #22242A; chevrons drawn as strokes (1.3 pt, round caps, 11 pt) #C9CDD5. The value box: the note number 14 pt heavy #F2F4F7 and, sp5, its name 7 pt bold #8A909A, on one baseline, centred; off-template as 3.3.
4.4 The selector's behaviour, as the KIT tab's note selector as built (0.1(e)), filtered by the row's source's effective template: a chevron tap steps one template note (ALL NOTES: one semitone), clamped, no wrap; holding repeats; a vertical drag on the value box scrubs one template note per 16 pt, up raises; audition as built. An off-template note's first step or drag snaps to the nearest template note in that direction. Double-tap resets to the row's default (50, 48, 45, 41, 49); if the default is off-template it shows as such.
4.5 Changing a row's source keeps its note (1.3) and shows it off-template if the new template lacks it.
4.6 Edits in the pop-up take effect live, as the tab's controls do (FILL TAB V2 6.1).

§5 THE BAR CELLS ON DRUM LANES (amends FILL TAB V2 3.6)
5.1 The notes area holds six fixed rows of equal height, top to bottom: LAND, slot 1, slot 2, slot 3, slot 4, DRUM, with a 0.5 pt #F2F4F7 hairline at 5% between them. Each note sits centred in its row, 0.4 of the row's height (minimum 2 pt), radius 0.75; x and width as V2.
5.2 Normal notes (outside a fill region): the lane's drum hits in DRUM, #8A909A at 38%. The kit's notes aren't drawn.
5.3 Fill notes: lane100 at 0.35 + 0.65 × (velocity ÷ 127), in their slot's row; GAPS's drum notes in DRUM. LAND: the LAND note in LAND and the drum's hit (if any) in DRUM, lane100 100%.
5.4 Region tint, BREAK hatch, CHANCE dashes, playhead and progress line as V2. The prediction uses §2's pure functions with the same seeds; recompute as V2 3.7.

§6 VOICEOVER (U+2019 for apostrophes)
6.1 POOL button: "Fill pool", hint none; it opens the pop-up as a modal with the focus on its header.
6.2 Slot tiles and pop-up labels: toggles "Fill drum 1, 50, D3", value "on" or "off", adding ", off template" when it is.
6.3 LAND tile and pop-up label: a toggle "Fill land, 49, C♯3", value "on" or "off".
6.4 Source: a group "Fill drum 1 source" ("Fill land source"), buttons "Drum" and "Kit" with the selected trait, then static text the template's name.
6.5 Selector: an adjustable element "Fill drum 1 note" ("Fill land note"), value "50, D3"; swipe up or down steps one template note. Chevrons: buttons "Fill drum 1 down", "Fill drum 1 up".
6.6 Close: a button "Close".
6.7 ORDER, HITS and the rest: as FILL · DRUMS §5 and V2.

§7 TESTS (macOS target; pure functions in Derivations.swift)
1. Defaults: new DRUM lanes and old sessions read 50 48 45 41, all lit, KIT ×4, LAND 49 KIT; report what an old DRUM session with MAIN only and LAND on now plays.
2. ORDER: the canvas check in 2.2 for RUN, ALT, GAPS and STUTTER; SHUFFLE matches its seed and repeats for the same bar.
3. GAPS with one lit slot plays the lane's drum on its hits and that slot on every other sounding slot; HITS KEEP gives the drum only; FLIP gives the slot only.
4. Neutral (1.4) equals no fill for 32 bars, apart from 2.5.
5. Lit: fillPoolLit can't be emptied from the tile or the pop-up; each change is one undo step.
6. Routing: muting PLAY KIT silences KIT-source slots and a KIT LAND only; muting PLAY DRUM silences DRUM-source slots, GAPS's drum notes and a DRUM LAND; with DRUM OUTPUT A and KIT OUTPUT B, each note leaves on its source's output.
7. Velocity and gate: DRUM-source and KIT-source notes match FILL MAIN and FILL 2ND as built, note for note, with SWELL; LAND takes its side's ACCENT; no kit trim on pool notes.
8. Kit in a region: no kit notes sound inside; over a 4-bar loop with one ×4 BUILD fill bar, the kit's notes, counters and pass position in the bars after equal those with FILL off.
9. Tab: row 3 is POOL button, four tiles and LAND; row 4's BREAK fills column 4; no DRUMS, 3RD or row-4 LAND remains; every frame inside the card at both references and every device layout.
10. Looks: lit, unlit and off-template tiles per 3.3; LAND per 3.4; lane colour only where 3.7 lists; ORDER never dims.
11. Templates: a slot's note, stepped, visits only its source's effective template notes; switching the template never changes a note; an off-template note's first step snaps by direction.
12. Pop-up: opens from POOL, closes on close, outside tap and POOL; five rows; template names follow the lane's effective templates (following and LANE n included); fits its frame at every reference and layout.
13. Selector: steps, hold-repeat, drag one template note per 16 pt, audition, double-tap to the row's default; each one undo step.
14. Source: switching keeps the note and moves its routing (test 6) from the next note on.
15. Bar cells: six rows; notes in their rows; no kit notes; the predicted notes equal the engine's for every ORDER, HITS, lit set, source, CURVE and CHANCE.
16. MELODIC lanes: the FILL tab and engine are unchanged; every factory preset matches its golden.
17. Threading: no locks or allocation on the render thread.
18. Existing tests pass.

§8 ACCEPTANCE (check each against this text before calling it done)
- A DRUM lane's FILL tab shows ORDER and HITS, then POOL with four note tiles and LAND, then SWELL, ROLL, CHANCE and BREAK.
- Tapping a tile turns a fill drum on or off; tapping POOL opens full-size selectors where each drum chooses DRUM or KIT and a note from that template.
- With the defaults, RUN plays toms high to low and lands on a crash with the kick; GAPS keeps the kick on its hits with toms between.
- A KIT-source fill drum plays out of KIT OUTPUT, a DRUM-source one out of DRUM OUTPUT.
- No fill note is ever chosen outside its side's template unless it was set before the template changed, and then it shows as off-template.
- The kit's own pattern is silent inside a fill and lines up after it.
- MELODIC lanes are unchanged.
- Labels and values only.

§9 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md)
- RUN, GAPS and ALT over the default toms sound like a drummer's fills on a General MIDI drum app at 90 and 140 BPM, swing on and off.
- A pool split across two machines (kit toms on one output, a DRUM-source crash on another) lands on the downbeat with no flam, over MIDI to hardware.
- The slot tiles and LAND are easy to hit at real size, and their numbers read at a glance.
- The pop-up's selectors are comfortable to step and drag on glass.
- Six-row bar cells read clearly at 16 bars.

§10 REPORT BACK (in your reply)
1. The findings (a)–(g), with file:line, including the cause of the "•••".
2. Every frame on row 3, row 4 and the pop-up, at both references and every device layout.
3. How 2.5 and 2.7 were done, and what changed for existing DRUM sessions (test 1).
4. The routing used for each source (2.4).
5. Anything in this spec that contradicted the code.
6. Main's last commit.

Out of scope: more than four pool slots; per-slot velocity, gate or chance; the kit's walk inside a fill; a CLEAR option that thins other lanes during a fill; KIT lanes (legacy); MELODIC lanes; anything not named here. When done, update the status log and pending tasks and ship as usual.

---

## Paul's two answers (2026-12-12, in chat, before the build)

1. **LAND on a DRUM lane (2.6): pattern only.** The LAND note always sounds. The lane's drum sounds only if its pattern has a hit on that
   step, at its normal velocity — no forced strike on a rest, no × 1.3 boost (both of which LAND did as built). MELODIC lanes keep LAND as built.
2. **KIT-source fill drums follow the PLAY KIT lamp (2.4).** They sound only while PLAY KIT reads on (`swapOn && notesOn`, and the KIT
   master) — not on `notesOn` alone, as FILL 2ND was gated. A fresh DRUM lane's default fill is silent until PLAY KIT is tapped on.
