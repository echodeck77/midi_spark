# FERRY: DRUM HOLD AND KIT TRIM (raw text, from Paul 2026-12-09; started 2026-12-10)

Decisions recorded before the raw text:
- Base: main `f12142c7` (the feature/drum-riff velocity and gate work is on main). Built on `feature/drum-hold-kit-trim`, each
  green step landed with `Scripts/land-on-main.sh` ("commit and ship as usual").
- Plan approved by Paul 2026-12-10. Judgement calls are listed in `Docs/drum-hold-kit-trim-findings.md` ("Decisions").

---

```
FERRY: DRUM HOLD AND KIT TRIM: holding a drum selector plays that drum on the lane's hits, live; each kit drum gets a velocity trim, set from a NOTE | VEL switch on the KIT tab

Requested by Paul, 2026-12-09, in chat: bring back DRUM CARD V2's live selector (claude/ferry-drum-card-v2.md 2.2 and 2.4) for the KIT tab's selectors, without its headphone rank preview (§4, removed by DRUM SWAP 6.1, stays removed), and build the per-kit-drum velocity trims that DRUM VELOCITY TAB left out of scope ("their own ferry, now in velocity units"), from the "Fourfold drum visual pass" canvas (https://claude.ai/artifact/R8x3RcndVcerTiKff9ce6Z), board "KIT tab · NOTE | VEL kit trims" (KitTrim), ratified with the VELOCITY tab design on 2026-12-08. Build it on main once the feature/drum-riff merge (velocity and gate) has landed there; commit and ship as usual. If the merge isn't on main yet, report what is and wait. Build it on top of DRUM KIT TAB (claude/ferry-drum-kit-tab.md), DRUM KIT (claude/ferry-drum-kit.md), DRUM POOL and its amendment 1, DRUM VELOCITY TAB, VELOCITY TAB V2 and its amendment 1, GATE TAB and DRUM CARD V2's note-off integrity (2.3) as built. This text amends them: where they disagree, this text wins, and every section it doesn't name stands. Read it literally, and audit against this raw text, not a plan paraphrase. Sizes are given against the 682-wide card content used by DRUM KIT TAB; keep the proportions at the app's references and report every frame. Where source disagrees about an existing value, source wins; report each difference.

Paul's aims, from chat: choosing a drum should be done by ear, in the groove. While a finger is on a drum selector and the transport runs, the lane plays that drum on its hits, changing as the finger scrubs, and goes back to normal on lift. Stopped, each new note sounds once. The kit shares one velocity curve, which is right for phrasing, but kit drums have different jobs: a crash wants to sit loud, a rim quiet. So each of the eight kit drums gets a trim, added to the KIT walk's velocity, so every drum still follows the curve at its own level. No headphone preview. Labels and values only: no explanatory text anywhere in the interface.

Replaced or amended by this text:
- DRUM KIT TAB 3.3 (the KIT section's empty trailing half beside the KIT drop-down): gains the NOTE | VEL switch (§3.1).
- DRUM KIT TAB 3.3's eight selectors: show trims while VEL is lit (§3.2).
- DRUM VELOCITY TAB 2.4 (the KIT walk's velocity for swap, layer and FILL 2ND): the trim is added (§2.1).
- DRUM CARD V2 2.2 and 2.4 (live note and stopped audition): reinstated for the KIT tab's main drum selector and extended to the eight kit selectors (§1). DRUM CARD V2 §4 (the rank preview) is not reinstated.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The KIT tab's card on DRUM lanes as built: every frame at both references and every device layout, the main drum's selector and the eight kit selectors (scrub, steppers, hold-repeat, audition, filtering, off-template looks).
(b) Whether DRUM CARD V2 2.2 (each drumNote change reaching the snapshot at once, so the next hit plays it) and 2.4 (stopped audition) survived into the KIT tab's main drum selector, and what the eight kit selectors do on change today, running and stopped.
(c) Note-off integrity as built (DRUM CARD V2 2.3): every path it covers, and whether swap, layer, FILL and audition notes are covered.
(d) Every path that plays a note on a DRUM lane (main drum, swap, layer, FILL MAIN, 2ND and 3RD, ALT, RATCH strikes) and the velocity each takes from DRUM VELOCITY TAB 2.4, including where in the chain MIX VEL and the 0% rule apply.
(e) Kit following and linking as built (DRUM KIT 2.2–2.6, DRUM KIT TAB 2.5): how a follower's or linked lane's kit notes are read, and what an edit on such a lane copies.
(f) The audition path and its note length.

0.2 Don't migrate old sessions (Paul: no migration), apart from 1.2's nil rule.

Build order, committing at each green step: (1) the findings; (2) the model and pure functions (§1.1–1.3, §2.1) with tests 1–4; (3) the engine: hold and trim (§1.4–1.8, §2) with tests 5–9; (4) the card (§3) with tests 10–12; (5) VoiceOver (§4).

SUMMARY
- Holding the main drum's selector while the transport runs: the lane's main-drum hits play the note under the finger, live (DRUM CARD V2 2.2).
- Holding a kit selector while the transport runs: the lane's main-drum hits play that kit drum instead, at the kit's velocity with its trim, until lift.
- Stopped: each note change on any selector sounds once.
- Each kit drum has a trim, −40 to +40 velocity, default 0, added to the KIT walk's velocity.
- The KIT section's empty half holds NOTE | VEL; VEL turns the eight selectors into trim selectors, the note shown small under each trim.
- No headphone, no rank preview.

§1 MODEL AND HOLD
1.1 Per lane, additive-Optional, saved with the session: kitTrim (8 × −40…+40, integer), one per kit rank.
1.2 nil, and every new lane, preset and session: kitTrim all 0.
1.3 The trims belong to the kit: they ride with drumPool wherever the kit's notes do. A lane following the leader or linked to LANE n reads that lane's trims with its notes, live. Editing a trim on such a lane copies the kit (notes and trims) to the lane first and sets kitTouched, as a note edit does (DRUM KIT 2.4, 0.1(e)). Choosing a template in KIT resets the lane's eight trims to 0, in the same undo step as the load. A trim edit doesn't make the KIT drop-down read CUSTOM; a note edit still does.
1.4 Hold, transient (not saved, not in undo): per lane, the selector being touched (none, MAIN, or kit rank 1–8) and its current note. It starts at touch-down on a selector's field or either stepper, follows every note change while the touch lasts (scrub, stepper tap, stepper hold), and ends at lift or touch cancel. Only one hold per lane; a second touch on another selector of the same lane is ignored until the first lifts. Holds on different lanes run at once. It resets on session load, mode change and tab change.
1.5 While VEL is lit (§3.1) the eight selectors edit trims; touching them sets no hold.
1.6 Undo, one step each, as the selectors as built: a scrub drag that ends on a different value (back to its start), a stepper tap, a stepper hold. A drag or hold that ends where it began records nothing. The hold itself is never undoable.
1.7 kitTrim and the hold ride the snapshot in fixed-size storage, reaching the engine at once on every change, not on release. Render thread: no allocation, no locks.
1.8 MELODIC lanes are unchanged.

§2 ENGINE (pure functions in Derivations.swift where marked)
2.1 Kit velocity, pure: for a note played from kit rank k, velocity = clamp(v + kitTrim[k], 1, 127), where v is DRUM VELOCITY TAB 2.2's value with kitVelLevel, kitVelAccent and the KIT walk. This replaces v in the chain at the same point (0.1(d)); MIX VEL and the rest of the chain, and the 0% rule, follow it unchanged. It applies to every note played from a kit rank: swapped hits, layered second notes, FILL's 2ND drum, and ALT and RATCH notes that play a kit drum. The main drum and FILL's 3RD take no trim.
2.2 Main hold, transport running: the lane's main-drum notes (every path that plays drumNote: riff hits, ratchet strikes, FILL MAIN, ALT) play the held note. Since the selector writes drumNote live, this is DRUM CARD V2 2.2: make sure each change reaches the next hit (0.1(b)) and report what was missing.
2.3 Kit hold, transport running: while kit rank k's selector is held, every note the lane would send as its main drum plays kit rank k's current note instead, at 2.1's velocity for rank k (the KIT walk's column at that hit, plus kitTrim[k]), with the main drum's gate and outputs (the riff mask). Swapped hits, layered second notes and FILL's 2ND drum carry on as normal; a layered hit plays the held drum and its second note. Nothing extra is sent: the held drum only takes the place of main-drum notes that would have sounded.
2.4 Slip: a hold changes only which note sounds and, under 2.3, its velocity. Walk positions, the stack step s (DRUM POOL 2.2), SWAP and COUNT counters, FILL, RESETS and everything else advance exactly as without it. At lift, the next hit plays exactly what it would have played had there been no hold.
2.5 Transport stopped: each change of a selector's note (main or kit, scrub or stepper) sends the new note once through the audition path (0.1(f)), first ending any audition note still sounding from this lane, at the audition length as built. Main drum: at drumVelAccent. Kit rank k: at clamp(kitVelAccent + kitTrim[k], 1, 127). A trim change while stopped sends rank k's note once at that velocity. While running, changes send no audition notes (2.2–2.3 are what you hear).
2.6 Note-offs: every note-off carries the note its note-on carried, whatever the selectors or holds have done since (DRUM CARD V2 2.3). A held note sounding at lift ends at its own note-off. Report every path changed (0.1(c)).
2.7 Muted lanes, PLAY DRUM off, and soloed-out lanes send nothing under a hold.

§3 THE KIT TAB (board "KIT tab · NOTE | VEL kit trims")
3.1 NOTE | VEL: in the KIT section's trailing half, beside the KIT drop-down, 64 tall: a well (fill #202125, radius 12, padding 4), two equal segments 4 apart, radius 9, labels 17, heavy, 0.1 em; lit #ECECEE with ink #151518; unlit no fill, #C9CAD0. NOTE is lit to start. View state per lane: not saved, not undoable, back to NOTE when the tab or mode changes.
3.2 With VEL lit, each of the eight selectors keeps its frame, fill, radius and ‹ › (#6E7480) and shows, in its centred column: the rank number (9, heavy, #55565C); the trim as the big value (20, heavy): "0" in #6E7480, otherwise "+3" or "−2" (a true minus sign) in #F2F4F7; under it the rank's note number and name together ("49 C♯2", 10, bold, #A3A4AA). No off-template treatment in VEL.
3.3 Trim gestures, as the note selectors' as built: ‹ and › step 1, a stepper hold repeats, a vertical drag on the field scrubs (one step per the note scrub's distance, up raises), clamped to −40…+40; ‹ at −40 and › at +40 draw at 42% and do nothing. Double-tap on the field sets the trim to 0, one undo step.
3.4 With NOTE lit, the selectors are as built, with the hold of §1.4.
3.5 Held look: while a selector holds (§1.4) with the transport running, it takes a 2 inner border of the lane colour, and the lane strip's hits show as built (the held drum is a main-drum hit). Gone at lift.
3.6 Lane colour on the card stays as DRUM KIT TAB 3.6 lists, plus 3.5's border.
3.7 The VELOCITY tab's KIT live strip and the strip chips show the velocity actually sent, so they include the trim; nothing else changes there.
3.8 Report every frame at both references and every device layout; nothing clipped ("−40", "127 G9").

§4 VOICEOVER
4.1 NOTE | VEL: two buttons, "Kit notes" and "Kit velocities", the selected trait on the lit one.
4.2 In VEL, each selector: an adjustable element "Kit drum 8 velocity trim", value "plus 3, note 49, C sharp 2", steps of 1; a custom action "Reset".
4.3 In NOTE, the selectors as built. Holds are not announced.

§5 TESTS (macOS target)
1. Defaults: kitTrim all 0; old sessions decode to 0.
2. Kit velocity: kitVelLevel 60, kitVelAccent 100, a column at rank 8 with trim +10 gives 110; with trim +40 at 100 gives 127; a column at L 1 with trim −40 gives 1; trim 0 matches DRUM VELOCITY TAB 2.2 exactly.
3. Ownership: a follower or LANE n lane reads the leader's trims live; editing a trim there copies notes and trims, sets kitTouched and stops following; choosing a template resets the trims in the load's undo step; a trim edit doesn't show CUSTOM.
4. Chain: MIX VEL and the 0% rule apply after the trim; the main drum and FILL 3RD are untouched by trims.
5. Main hold: running, scrubbing the main selector across five notes makes each next main-drum hit (riff, ratchet strike, FILL MAIN, ALT) play the note under the finger; no extra notes.
6. Kit hold: running, holding kit rank 5 makes every main-drum hit play rank 5's note at its KIT velocity plus trim, on the riff mask's outputs; swapped hits carry on; a layered hit plays rank 5 and its second note; at lift the next hit is exactly as without the hold.
7. Slip: a 4-bar hold on any selector leaves the walks, s, SWAP and COUNT counters and FILL where they'd be without it.
8. Stopped: each note change sends one audition note at the velocity in 2.5 and ends the previous one; a trim change sends one note; running, no audition notes.
9. Note-offs: no hung notes after scrubbing ten notes during long gates (NEXT and 100%) on main and kit holds, including at lift.
10. Card: NOTE | VEL in the KIT section's trailing half; VEL shows trims, notes small under them; NOTE restores the note view; view resets to NOTE on tab change.
11. Trim gestures: step, hold-repeat, scrub and double-tap; clamps at ±40 with dimmed steppers; one undo step each; VEL touches set no hold.
12. Layout: every frame inside the card at both references and every device layout; nothing clipped.
13. MELODIC lanes: unchanged (capture before).
14. Threading: no locks or allocation on the render thread.
15. Existing tests pass.

§6 ACCEPTANCE (check each against this text before calling it done)
- While playing, holding the main drum's selector and scrubbing changes the lane's drum live; letting go leaves it on the new note.
- While playing, holding a kit drum's selector plays that kit drum on the lane's hits, by its kit velocity and trim, until lift; then the lane is exactly as before.
- Stopped, every note change sounds once.
- Each kit drum's trim shifts its level by velocity units and it still follows the kit's curve.
- No headphone or rank preview anywhere.
- Labels and values only.

§7 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md)
- Choosing a kit drum by holding its selector in the groove is quicker than auditioning it stopped, on a GM drum app and one hardware machine.
- A crash at +20 and a rim at −20 in one kit sit right without touching the host mixer.
- No hung notes on a sampler in gate mode while scrubbing held selectors.

§8 REPORT BACK (in your reply)
1. The findings, with file:line, including what 0.1(b) found had been lost from DRUM CARD V2 2.2 and 2.4.
2. Every frame on the KIT tab at both references and every device layout.
3. Every note path given the trim (2.1), and every note-off path changed (2.6).
4. The last commit.
5. Anything in this spec that contradicted the code.

Out of scope: the headphone and rank preview (DRUM CARD V2 §4); a FIXED option ignoring the curve; trims on the main drum or FILL's 3RD; per-drum gate or articulation; holds on MELODIC lanes; MIX; anything not named here. When done, update the status log and pending tasks and ship as usual.
```
