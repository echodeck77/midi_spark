FERRY: POOL OUTPUTS: on MELODIC lanes the POOL tab loses DELAY CHORD and APPLY TO ALL and gains a RIFF row and a STACK row, each with its A–D outputs and OCT

(Raw text as passed in chat, 2026-12-09. Paul's chat answer during planning: the new rows COPY THE RIFF TAB'S BOTTOM ROW AS BUILT — 28 pt discs 4 apart, OCT 10 pt medium #959BA6 — not the 40 / 6 / 7 pt values in §1.2.)

Requested by Paul, 2026-12-09, in chat, from his screenshots of the feature/drum-riff build (POOL and RIFF tabs, MELODIC mode); no mock-up. Build it on the feature branch feature/drum-riff, with the same branch rules (DRUM RIFF 0.3): commit there, push, merge nothing into main, ship nothing. Build it on top of INPUTS MODE (claude/ferry-inputs-mode.md, -amend-1), the POOL tab as built, DRUM KIT TAB (claude/ferry-drum-kit-tab.md), RIFF TAB V4 (claude/ferry-riff-tab-v4.md), the STACK tab as built, MIX V2 §5 (the five-box OCT) and EMITTER TOKEN (claude/ferry-emitter-token.md), as far as each has landed. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. Read it literally, and audit against this raw text, not a plan paraphrase. Sizes are given against the 682-wide card content used by DRUM KIT TAB; keep the proportions at the app's references and report every frame. Where source disagrees about an existing value, source wins; report each difference.

Paul's aims, from chat: on DRUM lanes the outputs already sit on the first tab (KIT, in the POOL tab's place), so routing is set where the lane's sound is chosen. MELODIC lanes should match: each part's outputs and octave on the POOL tab, beside where its notes come from. To make room, DELAY CHORD and APPLY TO ALL go. DELAY CHORD's code stays for now; only its row goes. The RIFF and STACK tabs keep their own outputs and OCT; every place writes the same values. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text:
- INPUTS MODE §8's MELODIC row list (POOL, SOURCES, MIDI, APPLY TO ALL, DELAY CHORD) and the POOL tab's DELAY CHORD and APPLY TO ALL rows as built: replaced by §1.
- INPUTS MODE test 7 and every other APPLY TO ALL test: removed with the button (§2.2).

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The MELODIC POOL card as built: rows, label column width, label face, row gaps, frames at both references and every device layout, including DELAY CHORD (BY, UNIT), APPLY TO ALL and the spare height below.
(b) The RIFF tab's A–D tokens and OCT, and the STACK tab's: the views, sizes, the fields each writes (riff mask, stack mask, riff octave, stack octave), undo, and whether a mask may be all off.
(c) DELAY CHORD's path: its fields, where the engine reads them, and every factory preset with a non-zero delay.
(d) APPLY TO ALL: what it copies, and every caller of its copy function besides the button (COPY, long-press, host parameters, anything else).

0.2 Don't migrate old sessions (Paul: no migration).

Build order, committing at each green step on the branch: (1) the findings; (2) §2 with tests 4–5; (3) §1 with tests 1–3 and 6; (4) VoiceOver (§4).

SUMMARY
- MELODIC POOL card: strip, POOL (with TEST), SOURCES, MIDI, RIFF, STACK, spare height.
- RIFF row: the riff's A–D tokens, then OCT trailing. STACK row: the same for the stack.
- DELAY CHORD and APPLY TO ALL aren't drawn. DELAY CHORD's code stays, switched off.
- DRUM mode, the RIFF and STACK tabs and MIX are unchanged.

§1 THE POOL TAB'S CARD ON MELODIC LANES
1.1 Rows, top to bottom: the strip, POOL (with the TEST button), SOURCES, MIDI, RIFF, STACK, then spare height. Label column, label face and row gaps as built for POOL, SOURCES and MIDI (0.1(a)).
1.2 RIFF row: the label "RIFF" in the label column. In the content area:
- Leading: the four A–D tokens, the RIFF tab's as built (EMITTER TOKEN), 40 across, 6 apart, vertically centred, writing the lane's riff mask.
- Trailing: "OCT" (as the RIFF tab's: 7 pt heavy, 0.2 em, #AAB0BA), 6 gap, then the five-box OCT view (MIX V2 §5.6) with boxes 30 wide and the row's height, trailing-aligned to the content's edge, writing the lane's riff octave.
1.3 STACK row: as 1.2 with the label "STACK", writing the lane's stack mask and stack octave.
1.4 Height: each row the MIDI row's built height, never under 44. The gap between MIDI and RIFF, and between RIFF and STACK, is the card's built row gap. Report both rows' frames at both references and every device layout.
1.5 Never clipped: if a layout can't fit a row, shrink the tokens (not below 32), then the OCT boxes (not below 24 wide), and report the layout and sizes.
1.6 Behaviour, as on the RIFF and STACK tabs as built: a token tap toggles that output, one undo step; the all-off rule as built (0.1(b)). OCT: tap and drag as MIX V2 §5.3, one undo step per tap or drag, taking effect from the part's next note-on, no stuck notes.
1.7 One value, many places: the POOL tab, the RIFF tab, the STACK tab and MIX write the same four fields. A change in any shows in all at once.
1.8 The TEST button, POOL, SOURCES and MIDI are unchanged.

§2 REMOVED FROM THE MELODIC POOL CARD
2.1 DELAY CHORD: the row isn't drawn. Its fields, their encode and decode, and its engine code stay. Add one named constant, chordDelayEnabled = false. While it's false the engine applies no chord delay, whatever is stored; stored values are kept and saved unchanged. Restoring it later is the constant plus the row. Report every preset 0.1(c) found that now sounds different.
2.2 APPLY TO ALL: the button and its tests are removed. Remove its copy function too, unless 0.1(d) found another caller; then leave the function and report the caller.

§3 UNCHANGED
3.1 DRUM mode: the KIT tab's card, its DRUM OUTPUT and KIT OUTPUT row, and everything else.
3.2 The RIFF tab's A–D tokens and OCT, the STACK tab's A–D tokens and OCT, and MIX's A–D toggles and OCT.

§4 VOICEOVER
4.1 RIFF row: a group "Riff outputs", four toggles "Output A" to "Output D", the selected trait when on; then "Riff octave", the built OCT view's VoiceOver.
4.2 STACK row: "Stack outputs" and "Stack octave", the same.

§5 TESTS (macOS target; pure functions in Derivations.swift)
1. Card: MELODIC POOL reads strip, POOL, SOURCES, MIDI, RIFF, STACK; no DELAY CHORD or APPLY TO ALL; every frame inside the card at both references and every device layout; nothing clipped ("STACK", "OCT", "+2").
2. Sync: a token tap or OCT change on the POOL tab shows on the RIFF or STACK tab and MIX, and the reverse; one undo step each.
3. OCT timing: a change mid-note takes effect from the next note-on; no stuck notes.
4. Chord delay: with chordDelayEnabled false, a session stored with BY 2 plays as BY 0, and saves BY 2 unchanged.
5. APPLY TO ALL: no button; any other caller from 0.1(d) still works.
6. DRUM mode and the RIFF, STACK and MIX tabs behave exactly as before (capture before).
7. Threading: no locks or allocation on the render thread.
8. Existing tests pass, less those removed by 2.2.

§6 ACCEPTANCE (check each against this text before calling it done)
- A MELODIC lane's POOL tab reads POOL, SOURCES, MIDI, RIFF, STACK.
- RIFF and STACK each show four A–D tokens and a five-box OCT, and change the same values as the RIFF and STACK tabs.
- No DELAY CHORD or APPLY TO ALL on the card; DELAY CHORD's code is still in the source, switched off.
- DRUM mode is unchanged.
- The work is on feature/drum-riff, pushed, and not on main.
- Labels and values only.

§7 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- The RIFF and STACK rows read as the riff's and the stack's at a glance, in AUM and standalone.
- Tokens and OCT boxes are easy to hit at real size.

§8 REPORT BACK (in your reply)
1. The findings, with file:line.
2. Every frame on the card at both references and every device layout, and any shrink 1.5 needed.
3. Where chordDelayEnabled lives and every engine read it gates.
4. What happened to APPLY TO ALL's copy function, and any other caller.
5. The branch's last commit.
6. Anything in this spec that contradicted the code.

Out of scope: removing outputs or OCT from the RIFF or STACK tabs; a new home for DELAY CHORD; a new copy-to-lanes control; TRANS on the POOL tab; DRUM mode; anything not named here. When done, update the status log and pending tasks on the branch, merge nothing and ship nothing.
