# FERRY: DRUM KIT TAB (raw text, ratified by Paul 2026-12-07)

Decisions in chat (Paul, 2026-12-07), recorded before the raw text:
- **Branch (the ferry's "feature/drum-riff, merge nothing into main"):** superseded — option A. Every prerequisite (DRUM KIT,
  DRUM POOL, DRUM RIFF + amendments, HEADER MODE) was already on `main`, so this ferry is built on `feature/drum-kit-tab`
  cut from `main` bba23f17 and each green step lands on `main` with `Scripts/land-on-main.sh`.
- Unanswered, built literally from the text (flagged in the report): both templates default ALL NOTES (§1.2, was GENERAL MIDI);
  the KIT list is §2.1's (templates + LANE n — no RECENT, no named kits); the panel's DRUM grid tab stays DEBUG-only (§4.4).

---

```
FERRY: DRUM KIT TAB: a DRUM section and a KIT section with a template each, outputs labelled, the global drum template gone, the header's mode switch promoted, and the drum tabs renamed KIT and SWAP

Ratified by Paul, 2026-12-07, in chat, from the "Fourfold drum visual pass" canvas (https://claude.ai/artifact/R8x3RcndVcerTiKff9ce6Z), board "KIT tab · A · stacked templates" (header, tab strip and two lane cards), drawn from his screenshot of the feature/drum-riff build with every lane in DRUM mode. Build it on the feature branch feature/drum-riff, with the same branch rules (DRUM RIFF 0.3): commit there, push, merge nothing into main, ship nothing. Build it on top of DRUM KIT (claude/ferry-drum-kit.md), DRUM POOL and its amendment 1, DRUM RIFF and its amendment 1, the HARMONY drum template ferry (claude/ferry-drum-template-harmony.md) and the header as built, as far as each has landed. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. Read it literally, and audit against this raw text, not a plan paraphrase. Sizes are given against the canvas's 682-wide card content; keep the proportions at the app's references and report every frame. Where source disagrees about an existing value, source wins; report each difference.

Paul's aims, from chat: the tab's job is, in order: choose the main drum's template, pick the drum, then choose the same or a different template for the kit of accompanying drums. The main drum and the kit must be told apart at a glance: today the first drop-down reads TEMPLATE and the kit looks like part of it. So the card gets two labelled sections, DRUM and KIT, each with its own template drop-down at half width, stacked; the main drum's pitch selector sits beside the DRUM template; the kit's eight drums sit in their own inset well below the KIT drop-down. The outputs read DRUM OUTPUT and KIT OUTPUT. The session-wide drum template goes: templates live on the cards only. In the header, the MELODIC | DRUM switch was too small and sat among the play masters; it moves left and matches the masters. The drum tabs are renamed so KIT means one thing. Labels and values only: no explanatory text anywhere in the interface; "GM" is never written.

Replaced or amended by this text:
- HARMONY ferry, the session-wide template (its "The setting", the DRUMS strip, the all-drum page's title, tiles and picker, and the header's template segment): removed (§5). DRUM KIT §5 (HARMONY sets every lane's template) is withdrawn with it.
- DRUM KIT §2.1 and §4.2 (built-in kits and the KIT list): replaced by §2. The kit gets its own template, kitTemplate, which filters the kit's eight selectors; drumTemplate filters the main drum's selector only.
- DRUM KIT §3 (the card layout): replaced by §3.
- DRUM POOL AMENDMENT 1 §2 (the OUT row): replaced by §3.5.
- The header's MELODIC | DRUM switch as built: moved and restyled by §4.1.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The drum card on the POOL tab as built: rows, frames at both references and every device layout, the template and kit drop-downs, the DRUM selector, the eight selectors, their off-template looks, and the OUT row.
(b) The header as built: the MELODIC | DRUM switch (what it changes, its frame and looks), the harmony status button, HOLD, LATCH, the masters, and how each behaves in DRUM mode.
(c) The session-wide drum template: its field, readers, the HARMONY page's drum controls and the header segment; and whether drumTemplate per lane from DRUM KIT has landed.
(d) The tab strip's labels per mode, and the right-hand panel's tabs (whether the drum grid's DRUM tab still shows).
(e) DRUM KIT's following and linking as built (leader, effective template and kit, LANE n).

0.2 Don't migrate old sessions (Paul: no migration), apart from 1.3.

Build order, committing at each green step on the branch: (1) the findings; (2) the model and pure functions (§1, §2) with tests 1–5; (3) the card (§3) with tests 6–8; (4) the header and tabs (§4) with tests 9–10; (5) removing the global template (§5); (6) VoiceOver (§6).

SUMMARY
- Per DRUM lane: drumTemplate (filters the main drum) and kitTemplate (filters the kit), each ALL NOTES, GENERAL MIDI or a device.
- The card: a DRUM section (DRUM template | the main drum's pitch selector), a KIT section in an inset well (KIT template drop-down, then the eight drums), then DRUM OUTPUT and KIT OUTPUT.
- The KIT drop-down lists templates and other lanes' kits; choosing a template loads its kit; editing a drum shows CUSTOM.
- No session-wide drum template. In DRUM mode the header loses the harmony button, HOLD and LATCH; MELODIC | DRUM sits after undo and redo at the masters' size.
- Drum-mode tabs: KIT · EUCLID · VELOCITY · SWAP · RESETS · FILL · ALT · MIX.

§1 MODEL
1.1 Per lane, additive-Optional, saved with the session: kitTemplate (a template id: ALL NOTES, GENERAL MIDI or a table row). drumTemplate, kitSource, kitTouched, templateTouched, drumPool and drumPoolLit stay as DRUM KIT and DRUM POOL.
1.2 nil, and every new lane, preset and session: kitTemplate ALL NOTES; kitSource the lane's own default kit (DRUM POOL 1.2's notes); drumTemplate ALL NOTES.
1.3 A session saved on the branch with no kitTemplate decodes with kitTemplate equal to the lane's drumTemplate.
1.4 Undo, one step each: a DRUM template choice; a KIT choice; a kit note change (as DRUM KIT 1.5).
1.5 The session-wide drum template field stays decodable and is no longer read or written.

§2 TEMPLATES, KITS AND FOLLOWING (pure functions in Derivations.swift)
2.1 The KIT list, in order: ALL NOTES and GENERAL MIDI, then the IOS and HARDWARE templates (as the template picker lists them, DEBUG-only rows hidden in release); a device with more than eight notes appears twice, "NAME 1–8" and "NAME 9–16"; then a divider and "LANE n" for each lane DRUM KIT 2.6 allows.
2.2 Choosing a template in KIT sets kitTemplate and loads its kit into drumPool, kitSource BUILTIN: ALL NOTES or GENERAL MIDI load the lane's own default kit (DRUM POOL 1.2); a device loads its first eight notes ascending (or its next eight for "9–16"), repeating the last note if it has fewer than eight. Choosing LANE n links as DRUM KIT 2.5 and the lane takes n's effective kitTemplate with the notes.
2.3 The KIT drop-down's value: the kit template's name while the loaded kit is untouched; "CUSTOM" after any of its eight notes is edited (kitSource CUSTOM; kitTemplate unchanged and still filtering); "LANE n" while linked or following.
2.4 Filtering and off-template judgement: the main drum's selector by the lane's effective drumTemplate; the eight kit selectors by its effective kitTemplate. Off-template rules as the HARMONY ferry (never remap; the first drag snaps by direction), with §3.4's looks.
2.5 Following (DRUM KIT 2.2–2.3) covers both templates: an untouched lane takes the leader's effective drumTemplate, kitTemplate and kit notes, live. Choosing a DRUM template sets templateTouched; choosing or editing in KIT sets kitTouched, as DRUM KIT 1.3.
2.6 Changing drumTemplate never touches the kit, and changing kitTemplate never touches the main drum.

§3 THE KIT TAB'S CARD IN DRUM MODE (board "KIT tab · A · stacked templates")
3.1 No label column. Top to bottom: the strip (as built); the DRUM section (§3.2); the KIT section (§3.3); the outputs row (§3.5); then spare height. Gaps 12 on the 682 card. Report every frame at both references and every device layout.
3.2 DRUM section: the label "DRUM" (the label face, 11 on the canvas, heavy, 0.18 em, #8A909A), 6 above a row of two equal halves, 10 apart, 64 tall:
- Leading half: the DRUM template drop-down: fill control (#202125), radius 12, the effective drumTemplate's name (18, heavy, 0.04 em, #F2F4F7, an ellipsis only if it can't fit), a chevron (#A3A4AA) at the trailing edge. No key inside. While following the leader: "L" and the leader's number (12, heavy, lane colour) before the chevron, and a 1.5 inner border of the lane colour at 40%. A tap opens the template picker for this lane (DRUM KIT 4.1).
- Trailing half: the main drum's pitch selector as built (scrub, steppers, audition, filtering), restyled: fill control, radius 12, a 2 inner border of the lane colour; ‹ and › in the lane colour; the note number (34, heavy, #F2F4F7) and its name (17, bold, #A3A4AA) centred, with no key inside.
3.3 KIT section: an inset well, fill #18191C, radius 14, padding 12, holding, top to bottom 10 apart:
- The label "KIT" in 3.2's label face.
- A row of two equal halves, 10 apart, 64 tall: the KIT drop-down in the leading half, in 3.2's drop-down looks, with §2.3's value (and the 40% lane-colour border while linked or following; no L mark). The trailing half is empty. A tap opens §2.1's list as a popover under it (DRUM KIT 4.2's behaviour).
- The eight kit selectors, full width of the well, two rows of four, 8 apart, each 66 tall: fill #202125, radius 10; ‹ and › at the edges, #6E7480 always (never lane colour), 24 wide by 50 tall; centred column: the rank number (9, heavy, #55565C), the note number (20, heavy, #F2F4F7), the note name (10, bold, #A3A4AA). Behaviour as DRUM KIT 3.4, filtered by kitTemplate.
3.4 Off-template kit notes: no dashed border. The note number #6E7480 and its name #55565C, with a 24-wide, 1.5 dashed #6E7480 line between them under the number. The main drum's selector uses the same treatment for its number when off-template.
3.5 Outputs row, the full content width: leading, "DRUM OUTPUT" (3.2's label face, #F2F4F7), 10 gap, the four A–D tokens writing the lane's riff mask; trailing, "KIT OUTPUT" and four tokens writing its stack mask. Tokens 40 across, 6 apart, in the built token looks. Never clipped: shrink the tokens (not below 32) and report if a layout needs it.
3.6 Lane colour on the card is limited to the strip, the PLAY buttons, the pitch selector's border and chevrons, the L mark and the 40% following borders.
3.7 MELODIC mode's cards are unchanged.

§4 HEADER AND TABS
4.1 MELODIC | DRUM: placed right after undo and redo (before anything else in the header), with 12 before it. Container fill control, radius 14, 4 inset, the masters' height; two segments, MELODIC 150 and DRUM 130 wide on the canvas, radius 10; labels 18, heavy, 0.1 em; selected #ECECEE with ink #151518; unselected no fill, #C9CAD0. Behaviour, undo and what it switches as built (0.1(b)).
4.2 In DRUM mode the header shows: the logo, undo, redo, MELODIC | DRUM, space, the masters, the icon buttons. The harmony status button, HOLD and LATCH aren't drawn; their state is kept. In MELODIC mode the header is as built apart from 4.1.
4.3 The tab strip in DRUM mode: KIT · EUCLID · VELOCITY · SWAP · RESETS · FILL · ALT · MIX (POOL becomes KIT; the tab built as KIT, the stack's tab, becomes SWAP). MELODIC mode's labels as built.
4.4 The right-hand panel in DRUM mode: VELOCITY · KIT. The drum grid's DRUM tab isn't drawn while the drum grid is out of the release (report if it's already hidden and how).

§5 THE SESSION-WIDE DRUM TEMPLATE GOES
5.1 Remove from the HARMONY page the DRUMS strip and, for all-drum sessions, the template title, tiles and inline picker; from the header, the template segment. The template picker itself stays, opened from a card's DRUM template (DRUM KIT 4.1).
5.2 No reader of the session-wide template remains (0.1(c)); report each removed.
5.3 HARMONY in MELODIC mode is as built apart from 5.1.

§6 VOICEOVER
6.1 DRUM template: a button "Drum template, HAMMERHEAD", adding ", following lane 1" when following; it opens a list. KIT: a button "Kit template, HAMMERHEAD" or "Kit, custom" or "Kit, lane 1"; it opens a list.
6.2 The section labels are headings: "Drum", "Kit".
6.3 Outputs: groups "Drum output" and "Kit output", four toggles each, "Output A", the selected trait when on.
6.4 MELODIC | DRUM: two buttons with the selected trait, as built.

§7 TESTS (macOS target)
1. Defaults: kitTemplate and drumTemplate ALL NOTES; each lane on its own default kit; old branch sessions without kitTemplate take the lane's drumTemplate.
2. KIT list: templates in picker order, a 10-note device listed as 1–8 and 9–16, then LANE n as DRUM KIT 2.6; DEBUG-only rows hidden in release.
3. Loading: GENERAL MIDI loads the lane's own default kit; a device loads its notes ascending; a 6-note device repeats its last note; the value reads the template; one note edit reads CUSTOM and the kit still filters by kitTemplate.
4. Separation: changing drumTemplate filters only the main drum and never changes the kit; changing kitTemplate filters only the eight and never changes the main drum.
5. Following: an untouched lane follows the leader's drumTemplate, kitTemplate and kit, live; a choice in either drop-down on that lane stops it following in that drop-down only.
6. Card: DRUM label, the half-width DRUM template with the pitch selector beside it, the KIT well with its half-width drop-down and eight selectors, the outputs row; no label column; every frame inside the card at both references and every device layout; nothing clipped ("DRUM OUTPUT", "KIT OUTPUT", "CUSTOM", long template names with an ellipsis).
7. Off-template looks: no dashed borders; dimmed number and name with the dashed line under the number; first drag snaps by direction.
8. Colour: kit chevrons #6E7480 in every state; lane colour only where 3.6 lists.
9. Header: MELODIC | DRUM right after undo and redo, at the masters' height; in DRUM mode no harmony button, HOLD or LATCH; switching back to MELODIC restores them with their state.
10. Tabs: DRUM mode reads KIT · EUCLID · VELOCITY · SWAP · RESETS · FILL · ALT · MIX; the panel reads VELOCITY · KIT; MELODIC labels unchanged.
11. Global template: no HARMONY drum controls, no header template segment, no reader of the session-wide field.
12. MELODIC mode: cards, HARMONY and header behave exactly as before apart from 4.1 (capture before).
13. Threading: no locks or allocation on the render thread.
14. Existing tests pass.

§8 ACCEPTANCE (check each against this text before calling it done)
- A drum lane's KIT tab reads top to bottom: DRUM (template, then the drum), KIT (template, then its eight drums), DRUM OUTPUT and KIT OUTPUT.
- The main drum and the kit can be on different templates, each filtering only its own selectors.
- There is no session-wide drum template anywhere.
- The header's MELODIC | DRUM sits after undo and redo at the masters' size; DRUM mode shows no harmony button, HOLD or LATCH.
- KIT means the kit's tab and the panel's grid; the stack's tab reads SWAP.
- "GM" appears nowhere.
- The work is on feature/drum-riff, pushed, and not on main.
- Labels and values only.

§9 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- The DRUM and KIT sections read as two different things at a glance.
- The dimmed off-template notes are noticed without looking broken.
- MELODIC | DRUM is found and hit easily in AUM and standalone.

§10 REPORT BACK (in your reply)
1. The findings, with file:line, including what MELODIC | DRUM switches and every reader of the session-wide template removed.
2. Every frame on the card and the header at both references and every device layout, and any floor that flagged.
3. How kitTemplate and following were wired, and how old branch sessions decoded.
4. Whether the panel's DRUM tab was already hidden.
5. The branch's last commit.
6. Anything in this spec that contradicted the code.

Out of scope: drum names; user-saved kits; per-drum articulation; MELODIC mode's cards; the SWAP, VELOCITY and other drum tabs' contents; anything not named here. When done, update the status log and pending tasks on the branch, merge nothing and ship nothing.
```
