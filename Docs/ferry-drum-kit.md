FERRY: DRUM KIT: the drum MODE card gets per-lane TEMPLATE and KIT drop-downs, the main drum's selector and eight compact kit selectors; untouched lanes follow the first lane you set up; HARMONY loses every drum control

Ratified by Paul, 2026-12-06, in chat, from the "Fourfold MODE + STACK · drum pool" canvas (https://claude.ai/artifact/NjTfjFM6XHd4XN7zsxxTGb), board "MODE tab · TEMPLATE and KIT", amended the same day in chat (revision 2: drum controls removed from HARMONY; the template picker becomes a simple drop-down that also offers other lanes). Build it on the feature branch feature/drum-riff, after DRUM RIFF, its amendment 1, DRUM POOL and its amendment 1, with the same branch rules (DRUM RIFF 0.3): commit there, push, merge nothing into main, ship nothing. Build it on top of those, the HARMONY drum template ferry (claude/ferry-drum-template-harmony.md) and the drum templates v2 data (claude/ferry-drum-templates-v2.md), DRUM CARD V2 (claude/ferry-drum-card-v2.md) and MIX DRUMS (claude/ferry-mix-drums.md), as far as each has landed. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. Read it literally, and audit against this raw text, not a plan paraphrase. Where source disagrees about an existing value, source wins; report each difference.

Paul's aims, from chat: the drum MODE card is hard to set up, and a custom configuration means editing four cards. The pool is now called KIT. The card should be simple: a TEMPLATE drop-down for the device, the existing pitch selector for the main drum, a KIT drop-down, and eight note selectors. Once a lane's template or kit has been changed, the other lanes can pick it by name ("LANE 1") instead of rebuilding it, and lanes you haven't touched follow it by default, so a setup is made once. The template list is a short drop-down, much simpler than the HARMONY page's template controls. Drum machines have nothing to do with HARMONY any more: everything drum-related leaves the HARMONY page and its header button. The label column goes, to give the controls room. Labels and values only: no explanatory text anywhere in the interface; "GM" is never written, always GENERAL MIDI (HARMONY ferry).

Replaced or amended by this text:
- HARMONY ferry, "The setting": the drum template becomes per lane (§1.1).
- HARMONY ferry, every drum control on the HARMONY page and in its header button: REMOVED (§5) — the DRUMS strip and its button, the template picker on the HARMONY page, the all-drum page with its title and tiles, and the header's template segment. The HARMONY ferry's off-template rules (dashed and dimmed looks, snapping by direction) stand: they belong to the selectors, not to the page.
- HARMONY ferry, the template picker (ALL NOTES | GENERAL MIDI, IOS and HARDWARE groups): replaced on the drum card by the drop-down in §4.1.
- DRUM POOL §5 (a template change remaps notes): withdrawn. A lane's template change follows the HARMONY ferry's off-template rules (never remap; off-template notes dashed and dimmed; the first drag snaps by direction), per lane.
- DRUM POOL 1.4–1.6 (the DRUM row's retargeting selector and the POOL row) and its label column: replaced by §3. drumPool keeps its name in the model; on screen it is the KIT.
- DRUM POOL 1.2's defaults: kept, now named as built-in kits (§2.1).
- DRUM POOL AMENDMENT 1 §2 (the OUT row): kept as it is, at the card's foot.

Decisions after the first findings (Paul, 2026-12-06, in chat) — these win over anything below:
- D1. GENERAL MIDI is the default template (as built, DRUM POOL §5.1). ALL NOTES must stay available as an option in the TEMPLATE list.
- D2. Kits are in ascending order: a lane's default kit is its effective template's own eight notes, lowest to highest (as built, a9bb9b9e) — the same palette for every lane. Any named built-in kit offered in KIT lists its notes in ascending order too.
- D3. The old KIT lane mode (kitTemplate, kitFollowsDefault, the session default kit, user-saved kits, its picker) was dropped. Build nothing on it and read nothing from it.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The drum MODE card as built on the branch: rows, frames at both references and on the device layouts, the DRUM selector (scrub, steppers, ladder, audition, template filtering, off-template looks and snapping) and the POOL row.
(b) The drum template as built: where it's stored, its default, the picker (HARMONY page, overlay and all-drum page), the header segment, every drum-related element on the HARMONY page and in its header button (all of these go, §5), and every reader of the template (every filtered selector).
(c) drumPool, drumPoolLit and every reader of drumPool (engine, STACK tab, STACK grid, MIX, FILL, VoiceOver).
(d) The template table: each template's notes in order (for §2.1).

0.2 Don't migrate old sessions (Paul: no migration), apart from 1.4.

Build order, committing at each green step on the branch: (1) the findings; (2) the model and the pure follow, link and kit functions (§1, §2) with tests 1–6; (3) the card (§3); (4) the drop-downs (§4); (5) removing the drum controls from HARMONY and its header button (§5); (6) VoiceOver (§6).

SUMMARY
- Per DRUM lane: a TEMPLATE (ALL NOTES, GENERAL MIDI, a device, or another lane's template) and a KIT (a built-in kit, another lane's kit, or CUSTOM) holding eight notes.
- A lane whose TEMPLATE and KIT you've never set follows the lowest-numbered lane you have set: its template and its kit, live.
- Choosing "LANE n" in TEMPLATE or KIT links to that lane's template or kit; editing any of the eight notes makes the kit CUSTOM.
- The card: MODE; TEMPLATE beside the main DRUM selector; KIT beside eight compact selectors; OUT.
- HARMONY has no drum controls at all.

§1 MODEL
1.1 Per lane, additive-Optional, saved with the session: drumTemplate (a template id: ALL NOTES, GENERAL MIDI or a table row), templateSource (OWN | LANE n), kitSource (BUILTIN id | LANE n | CUSTOM), kitTouched (Bool) and templateTouched (Bool). drumPool (8 notes) and drumPoolLit stay as DRUM POOL §1.
1.2 nil, and every new lane, preset and session: drumTemplate GENERAL MIDI (D1); templateSource OWN; kitSource BUILTIN, the lane's own kit (§2.1); kitTouched false; templateTouched false.
1.3 Writes that set the flags: choosing a template or a LANE in TEMPLATE sets templateTouched; choosing a built-in kit or a LANE in KIT, or editing any of the eight notes, sets kitTouched. Nothing ever clears them except a new lane, preset or session. Changing the main drum note sets neither (the main drum is the limb's own and never follows).
1.4 A session saved on the branch with a single session-wide drum template decodes with every lane's drumTemplate set to it, templateSource OWN and templateTouched false.
1.5 Undo, one step each: a template choice; a kit choice; a kit note change (scrub, stepper tap or hold), including the copy it makes from a linked kit (§2.4).
1.6 The fields ride the snapshot in fixed-size storage. Render thread: no allocation, no locks.

§2 FOLLOWING, LINKS AND KITS (pure functions in Derivations.swift)
2.1 Built-in kits:
- Under ALL NOTES and GENERAL MIDI, four kits, the DRUM POOL 1.2 defaults: "KICK · TOMS" (35, 41, 43, 45, 47, 48, 50, 49), "SNARE · PERC" (37, 75, 76, 40, 39, 54, 56, 55), "HATS · CYMBALS" (44, 46, 51, 59, 53, 55, 49, 57), "HAND PERC" (38, 70, 69, 54, 60, 61, 63, 64). Each kit's notes are stored in ascending order (D2). A lane's own (default) kit is NOT one of these: it is "PADS 1–8" of its effective template (D2).
- Under every template (ALL NOTES ⇒ GENERAL MIDI's notes; D2): "PADS 1–8", the template's first eight notes in ascending order, and, if it has more than eight, "PADS 9–16", the next eight. A template with fewer than eight notes fills the rest by repeating its last note.
2.2 The leader: the lowest-numbered DRUM lane with kitTouched or templateTouched set. None: there is no leader.
2.3 Effective values, per DRUM lane, computed live:
- Template: if templateTouched, the lane's own choice (templateSource OWN: its drumTemplate; LANE n: lane n's effective template); if not, and there's a leader other than this lane, the leader's effective template; otherwise the lane's drumTemplate.
- Kit: if kitTouched, the lane's own kitSource (a LANE n source reads lane n's effective kit notes live); if not, and there's a leader other than this lane, the leader's effective kit notes; otherwise the lane's own built-in kit.
- MELODIC lanes never lead and never follow.
2.4 Editing a note on a lane whose kit is linked (LANE n, or following the leader): copy the effective eight notes into drumPool, apply the edit, set kitSource CUSTOM and kitTouched, in one undo step.
2.5 Choosing a built-in kit writes its notes into drumPool and sets kitSource BUILTIN. Choosing LANE n in KIT sets kitSource LANE n (drumPool is left as it was; the lane reads n's notes until it's edited). Choosing a template in TEMPLATE writes drumTemplate and sets templateSource OWN; choosing LANE n there sets templateSource LANE n (drumTemplate is left as it was).
2.6 A LANE n source is offered only for DRUM lanes that are themselves set and not linked — in KIT: kitTouched with kitSource BUILTIN or CUSTOM; in TEMPLATE: templateTouched with templateSource OWN — and never the lane itself, so links never chain or loop. If lane n later links elsewhere or switches to MELODIC, lanes linked to it keep the last value they read, as their own (kit: CUSTOM with those notes; template: OWN with that template); report how this is done without a write on the render thread.
2.7 Off-template notes: as the HARMONY ferry, judged against the lane's effective template.
2.8 drumPoolLit, the main drum note and everything the STACK and RIFF tabs store are untouched by template and kit changes.

§3 THE DRUM CARD ON MODE (canvas board "MODE tab · TEMPLATE and KIT")
3.1 No label column. Rows, top to bottom: the strip, MODE, row A (TEMPLATE and DRUM), row B (KIT and the eight selectors), OUT, then spare height. Gaps as the card's built row gap. Report every frame at both references and every device layout.
3.2 MODE: MELODIC · DRUM, full width, in the built segmented looks, about 0.55 of today's height (the canvas draws it at 34 of a 682-wide card).
3.3 Row A, in the canvas's proportions (64 tall on the 682-wide card):
- Leading, the TEMPLATE drop-down, 0.31 of the content width: fill control, radius as the card's selectors; a key "TEMPLATE" (the label face, small, #8A909A) over the value (the effective template's name, heavy, #F2F4F7, truncating with an ellipsis only if it can't fit at its size); trailing, a chevron (#A3A4AA). On a lane following the leader's template, or linked to a lane's (LANE n): the value is "LANE n" and the drop-down has a 1.5 pt inner border of the lane colour at 40%.
- Then, filling the row, the DRUM selector as built (DRUM CARD V2 3.3, its template filtering and off-template looks), with the key "DRUM" before the number, inside the field. It edits drumNote only.
3.4 Row B (124 tall on the canvas's card):
- Leading, the KIT drop-down, the TEMPLATE drop-down's width, the row's full height: the key "KIT" over the value, top-aligned, wrapping to two lines if needed; the chevron at the trailing top. Values: the built-in kit's name, "LANE n", or "CUSTOM". On a lane following the leader, the value is "LANE n" (the leader) with the same 40% lane-colour border as 3.3; on an explicit LANE n link, the same.
- Then, filling the row, eight compact selectors in two rows of four, 8 apart on the canvas's card: fill #202125, radius 10; the rank number top-left (small, #6E7480); ‹ and › at the edges in the lane colour (#55565C while the kit is linked or following); the note number (heavy, #F2F4F7) over its note name (small, #A3A4AA). Each behaves as the DRUM selector: a vertical drag scrubs, ‹ › step through the lane's effective template's notes, each change sounds once with the transport stopped, off-template looks and snapping as the HARMONY ferry. An edit on a linked or following kit runs §2.4 first.
- Floors: a compact selector at least 44 wide with its chevrons 14 wide, and the note readable at 10 pt; if a layout can't meet them, report it and build at the floor, letting the card's spare height go first.
3.5 OUT: as DRUM POOL AMENDMENT 1 §2.
3.6 MELODIC lanes' MODE card is unchanged.

§4 THE DROP-DOWNS (both the same simple control)
4.1 TEMPLATE: a tap opens a short list as a popover anchored under the drop-down, inside the lane area — not the HARMONY page's picker, and nothing like its grouped layout. One plain column of rows, scrolling if it runs past the lane area: ALL NOTES, GENERAL MIDI, then every device template in one alphabetical run (no IOS / HARDWARE groups or headings; DEBUG-only rows hidden in release), then a divider, then "LANE n" for each lane §2.6 allows. The lane's current choice is shown selected (a following lane shows its leader's LANE n row selected). Choosing applies §2.5 and §1.3 and closes. A tap outside closes it.
4.2 KIT: the same control: the built-in kits for the lane's effective template (§2.1), then a divider, then "LANE n" for each lane §2.6 allows. The current choice is shown selected. Choosing applies §2.5 and closes. A tap outside closes it.
4.3 Rows are names only: no tiles, no previews, no counts, no descriptions. Both use the app's built popover and selected looks; report what was reused.

§5 HARMONY AND ITS HEADER BUTTON
5.1 Remove every drum control from the HARMONY page: the DRUMS strip and its button, the drum template picker and its overlay, and the all-drum page with its title and tiles. The page lays out as it would with no drum section; report its frames at both references.
5.2 Remove the drum template segment from the HARMONY header button. The button keeps everything else the HARMONY ferry gives it; report its width and the header layout that results.
5.3 Delete the removed views' code, or leave it compiled and unmounted if anything else reads it; report which, and why.
5.4 Nothing on the HARMONY page or its header reads or writes a drum template any more. Everything else in the HARMONY ferry stands.

§6 VOICEOVER
6.1 TEMPLATE: a button "Template, BEATHAWK", or "Template, lane 1" when linked or following; it opens a list.
6.2 DRUM selector: as built.
6.3 KIT: a button "Kit, lane 1" or "Kit, hats and cymbals" or "Kit, custom"; it opens a list.
6.4 Compact selectors: adjustable elements "Kit 3, 43, G2", steps through the template's notes; ‹ and ›: "Kit 3 down", "Kit 3 up".
6.5 The drop-down lists: each row a button with its name, the current one with the selected trait.

§7 TESTS (macOS target; pure functions in Derivations.swift)
1. Defaults: each lane on its own built-in kit and the session's default template; no leader.
2. Following: set lane 1's kit to CUSTOM: lanes 2–4 (untouched) read lane 1's notes and template live; edit lane 1 again: they update; set lane 3's kit: lanes 2 and 4 still follow lane 1; set lane 1 back to MELODIC: lane 3 leads.
3. Linking kits: lane 2 chooses LANE 3: it reads lane 3's notes live; a note edit on lane 2 copies lane 3's notes, applies the edit and shows CUSTOM in one undo step; undo restores the link.
4. Linking templates: lane 2 chooses LANE 1 in TEMPLATE: its effective template is lane 1's, live; lane 1 changes template: lane 2 follows; lane 1 links elsewhere or goes MELODIC: lane 2 keeps the last template as its own.
5. Offers: LANE n appears in either list only for set, unlinked DRUM lanes, never for the lane itself; no chain or loop can be built in either list.
6. Built-in kits: GENERAL MIDI and ALL NOTES offer the four named kits; a 10-note device template offers PADS 1–8 and PADS 9–16; a 6-note template's PADS 1–8 repeats its last note.
7. Templates: a lane's template change never changes a note; off-template notes show dashed and the first drag snaps by direction, judged per lane.
8. The TEMPLATE list: ALL NOTES, GENERAL MIDI, then devices in one alphabetical run with no group headings, DEBUG rows absent in release, then the allowed LANE n rows.
9. Card: no label column; MODE, row A, row B and OUT fit at both references and every device layout; nothing truncates except a long template or kit name with an ellipsis; floors in 3.4 met or reported.
10. HARMONY: no drum control on the page or in its header button; nothing there reads or writes a drum template; the rest of HARMONY (keys, scales, chords, PICK, MIDI IN) unchanged (capture before).
11. Unaffected: drumPoolLit, drumNote and the STACK and RIFF settings don't change with any template or kit change; MELODIC lanes are unchanged (capture before).
12. Threading: no locks or allocation on the render thread.
13. Existing tests pass (tests of removed HARMONY drum controls are deleted, each named in the report).

§8 ACCEPTANCE (check each against this text before calling it done)
- A drum lane's MODE card shows MODE, TEMPLATE beside the DRUM selector, KIT beside eight compact selectors, and OUT, with no label column.
- Setting up lane 1's template and kit makes every untouched drum lane use them, live.
- Choosing LANE 1 in another lane's TEMPLATE or KIT shares lane 1's; editing a kit note there makes the kit CUSTOM.
- The TEMPLATE drop-down is one short plain list, far simpler than the old HARMONY picker.
- Templates filter every selector per lane and never change an assigned note.
- HARMONY and its header button have no drum controls.
- "GM" appears nowhere.
- The work is on feature/drum-riff, pushed, and not on main.
- Labels and values only.

§9 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- Setting a kit on lane 1 and hearing lanes 2–4 follow is obvious, not surprising, in AUM.
- The compact selectors are easy to scrub and step at real size.
- The TEMPLATE and KIT drop-downs are quick to use with a finger, and the template list is easy to scan at its length.
- HARMONY reads cleanly without its drum section.

§10 REPORT BACK (in your reply)
1. The findings, with file:line, including every reader of the template and of drumPool, and every HARMONY drum element removed.
2. Every frame on the drum MODE card at both references and every device layout, and any floor that flagged; the HARMONY page and header frames after the removal.
3. How following and linking are computed without writes on the render thread (2.3, 2.6).
4. What the drop-downs reused (4.3).
5. The branch's last commit.
6. Anything in this spec that contradicted the code.

Out of scope: drum names; user-saved kits; articulation (flam, roll, ratchet) per drum; templates per output; any new HARMONY feature; MELODIC changes; anything not named here. When done, update the status log and pending tasks on the branch, merge nothing and ship nothing.
