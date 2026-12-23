FERRY: GATE ABS | REL AND OFF (revision 4): new gate lengths in real time or as a share of the gap, notes that ring over different notes, and an OFF position that mutes the bottom row. Everything already saved sounds exactly as it does now

Ratified by Paul, 2026-12-22, in chat, without a mock-up. Revised the same day after Claude Code's reviews of revisions 2 and 3 against origin/main 275a7765 (1.1.0 build 16). Save this text as Docs/ferry-gate-relative.md; it is the only version. Read it literally, and audit against this raw text, not a plan paraphrase. "As built" means main as it stands, not any earlier ferry. Where source disagrees about an existing value, source wins; report each difference.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Every session, factory preset, user preset, scene, LOCK snapshot and copied lane saved before this ferry plays exactly as it does now, note for note, until the user changes that part's gate mode or sets an OFF. No conversion on load. "No migration" in earlier ferries never allows a change in sound. If anything below can't be built without breaking this, stop and report.

Branch: build on a new branch, feature/gate-modes, from main. Push it; merge nothing and ship nothing until Paul says.

Paul's aims, from chat: gate feels short much of the time. With one gate column tall and the rest on the lowest row, the tall column was still very short: LONG was NEXT, which ends at the part's next note, one step away on a dense lane. He wants notes to ring out over the notes that follow when those are different notes, on the lanes and columns he chooses. He wants length in real time (1 ms to 5 s) or following the rhythm. He wants gate and velocity to go down to nothing, to mute steps and beats: gate does little else on drums, and some keyboard sounds ignore velocity. LET RING stays. Labels and values only: no explanatory text anywhere in the interface.

Logged decisions this replaces (Paul, 2026-12-22):
- "DECISION — no milliseconds gate (Paul 2026-12-11) … Don't re-propose it": reversed. Paul asked for it himself.
- "default min to the minimum and max to the maximum" (2026-12-11): no longer applies to the gate of new lanes (1.4). It stands for velocity.
Record both in the status log.

Names: on screen the velocity sliders read MIN and MAX and the gate sliders SHORT and LONG; use whatever main draws. This text says MIN and MAX for velocity (LEVEL and ACCENT in earlier ferries and in field names).

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) SHORT and LONG as built: fields, how unset resolves, the length function, the gate grid's default.
(b) Every place that ends a held note: the part's next note-on, MONO, chord, pool and key changes, lifted keys, mutes, stop. How held notes are stored and how many, and how note-offs are scheduled (beats or samples) across render windows, tempo changes and host loops.
(c) LET RING (EUCLID tab): its field, exactly what it does today and for which parts.
(d) What happens today when two lanes or parts play the same pitch on the same channel and output, ALL included, and one ends first.
(e) The gap function (euclideousNextHitGapBeats or its successor): what it honours, its lookahead bound, and how SKIP, TIE and REPEAT rests enter it.
(f) What moves on and what doesn't when a note is withheld by grid CHANCE today (Docs/grid-chance-findings.md): the walks, counts, RESETS, CC, RATCH, and the POLY riff.
(g) What ALT's velocity and gate rows do to a note now.
(h) Every place the GATE and VELOCITY per-lane fields are stored or copied: sessions, scenes, LOCK, lane copy and paste, APPLY TO ALL, random mode, user and factory presets, host parameters.
(i) Every place a lane, session or plug-in instance is created with defaults, and whether that code is shared with decoding. Include every use of a bare EuclidLine(): the factory preset builders (EuclideousPresets.swift), LOCK and Derivations. Say which of these places the user reaches directly.
(j) The two tabs' frames at every layout, Compact included, and the real track height.
Do not guess; report.

Build order, committing at each green step: (1) the findings; (2) an adversarial review of the code this reuses (GATE TAB's length and ending engine, and the gap function), reported before building on it; (3) capture the output of every golden document, and of the old-lane fixtures in test 1, on unmodified main; (4) the model and pure functions (§1, 2.1–2.3) with tests 1–7 and 24; (5) lengths and endings (2.4–2.7) with tests 8–14, 25 and 26; (6) OFF (2.8–2.10) with tests 15–19; (7) the tabs (§3) with tests 20–22; (8) the strip (§4) with test 23; (9) VoiceOver (§5). Rerun test 1 at every step from (4).

SUMMARY
- Each part (RIFF, STACK, DRUM, KIT) on each lane is AS SAVED, ABS or REL. AS SAVED is every part saved before this ferry: built sliders, built engine, same sound.
- The ABS | REL switch shows neither side lit on an AS SAVED part. Tapping a side moves that part to the new system.
- ABS: SHORT and LONG in real time, 1 ms to 5 s. REL: 5% to 400% of the gap to the part's next note.
- In ABS and REL a note plays its full length over the notes that follow. Only the same pitch played again ends it early.
- SHORT (in ABS and REL) and velocity MIN (everywhere) gain an OFF position. With it, notes on the bottom row don't play. In a fill, they play as if one row up.
- New MELODIC lanes start on REL, 50% and 100%. New DRUM lanes start on ABS, 125 ms and 125 ms.

§1 MODEL
1.1 Per lane, per part, additive-Optional: <part>GateMode (ABS or REL; nil is AS SAVED); <part>GateShortMs (0–5000, 0 is OFF) and <part>GateLongMs (1–5000); <part>GateShortPct (0, or 5–400; 0 is OFF) and <part>GateLongPct (5–400).
1.2 AS SAVED: the part uses the built stop fields, unset values resolving as built, and the built length function, gap, endings, legato, TIE, RATCH and LET RING, all untouched. Its sliders work as built and write the built fields. The built engine path stays in the code for good.
1.3 Velocity OFF is a flag of its own, per lane, per part, additive-Optional: <part>VelOff; nil or false is not OFF. It works on every lane, AS SAVED ones included. The built MIN field keeps its range, its clamp and its meaning: a stored 0 still plays as 1. While OFF is set, the MIN field keeps the last value it had, held at or under MAX, so 1.1.0 reads a valid MIN. Dragging MIN out of OFF clears the flag and sets the value. MAX is unchanged. "MIN at OFF" below means this flag is set.
1.4 New lanes only: wherever (i) finds a new session, a new plug-in instance with no saved state, or a lane cleared or initialised by the user, write the mode and both pairs explicitly: REL for riff and stack, ABS for drum and kit; the REL pair 50 and 100, the ABS pair 125 and 125. A bare EuclidLine() is AS SAVED. These defaults don't live in its initialiser, and never reach a decode, the factory preset builders, LOCK or any neutral base. Only the places the user reaches directly write a mode.
 - A stored part without a mode is always AS SAVED. If creation and decoding share code, split them.
1.5 Leaving AS SAVED: the first tap on ABS or REL sets the mode and fills both pairs from the part's current values, once:
 - ABS: each stop's length at the current host tempo, to the nearest slider step (3.3), held within 1 ms–5 s; NEXT becomes the lane's average gap: STEPS × the step length ÷ the number of hits the pattern plays, or the whole of STEPS × the step length if it plays none.
 - REL: each stop as a percentage of that average gap, to the nearest slider step (3.4), held within 5–400; NEXT becomes 100.
 - Unset values count as what they resolve to today.
 - The lane's average gap is only an approximation for the stack and the kit, whose own notes fall differently. That is accepted.
 One undo step returns the part to AS SAVED exactly. No control sets AS SAVED; apart from undo, it comes back only with an old scene, LOCK snapshot, preset or pasted lane (1.8). Nothing announces the change.
1.6 Each mode keeps its own pair. Switching between ABS and REL changes neither.
1.7 SHORT ≤ LONG and MIN ≤ MAX, with the pushing as built. Dragging LONG or MAX down pushes SHORT or MIN to its lowest value (1 ms, 5%, 1), never to OFF; if it is already OFF, it stays OFF. LONG and MAX can't be OFF.
1.8 The new fields go everywhere (h) lists the old ones, and nil travels as nil: an old scene, LOCK snapshot or copied lane puts AS SAVED back on the parts it sets, with velocity OFF not set. Random mode never changes the mode and never sets OFF. Add no host parameters. If SHORT or LONG is one already, report it before changing its range. If MIN is one, its range doesn't change, and a host write to it leaves OFF as it is.
1.9 Undo: as built, plus 1.5. Fixed-size storage; no allocation or locks on the render thread.

§2 ENGINE (pure functions in Derivations.swift where marked). 2.1 and 2.3–2.7 apply only to parts in ABS or REL.
2.1 Length by row, pure. g′ is the gate walk's level after FLIP, 1–4; S and L are the pair of the mode in use.
 - ABS: S × (L ÷ S)^((g′ − 1) ÷ 3). REL: S + (g′ − 1) × (L − S) ÷ 3.
 - S at OFF, either mode: row 1 doesn't play (2.8); rows 2, 3 and 4 are L ÷ 3, 2L ÷ 3 and L.
2.2 Velocity by row, pure: as built. With MIN at OFF, row 1 doesn't play, and rows 2, 3 and 4 are a third, two thirds and all of MAX, never under 1.
2.3 The gap G for REL, pure: the time from this note to the next step on which the part is due to play, by its own rules (the lane's hits for the riff, WHEN and FIRST for the stack, the main drum's and the kit's own hits on DRUM lanes), honouring resets, direction, rate, and fills where (e) can see them. Extend the built function without changing what it returns to AS SAVED parts.
 - A riff rest on SKIP counts as a step that is due, so rests stay rests at 100%. A REPEAT is a note like any other.
 - CHANCE, mutes, solo and OFF are ignored: a note isn't lengthened because the next one doesn't sound.
 - If nothing is due within the lookahead bound, use the bound; report it.
 - TIE, with T the time from the note to the last step tied to it and G2 the gap from that step to the next one due: in REL the note lasts T + P% × G2, P being the row's percentage. In ABS it lasts max(length, T + min(length, G2)), length being the row's length.
2.4 When a note ends: at its length, fixed when it starts, never under minNoteMs. An ABS length becomes beats at the tempo of that moment and is then scheduled as any other; a tempo change while it sounds may stretch it, which is accepted. Host loop, locate and stop end it as built. The part's later notes don't end it.
2.5 The same pitch again: when a note-on has the same pitch, channel and output as a held note, the held note ends just before it, at the same sample, and the held note's scheduled end is dropped, so it can't cut the new one. This is judged per destination, ALL included, and covers any lane or part, provided at least one of the two notes is from a part in ABS or REL. Two AS SAVED notes behave as built.
2.6 Chord, key and pool changes don't end a sounding note. What happens when every key is lifted, or the pool empties, is as built; report it.
2.7 Others:
 - LET RING, while on, sets the length in place of SHORT and LONG for the parts it affects today: each note holds to the end of the pass, apart from 2.5.
 - RATCH: in REL, every strike but the last lasts min(P, 100)% of the time to the next strike. The last ends at the hit's start plus P% of G, or min(P, 100)% of one strike's spacing after it starts, whichever is later. In ABS, each strike has the row's length and the next strike ends it.
 - MONO wins: wherever MONO ends the previous note today, it still does. Report whether it removes the overlap.
 - If the held-note storage fills, end the oldest ABS or REL note first. Report the limit; it must hold at least 16 notes per part.
 - A change of mode, SHORT or LONG applies from the next note. Note-off integrity on stop, mute, solo, locate, loop, scene load and lane-mode change covers every ringing note.
2.8 OFF: a note whose gate row is 1 with SHORT at OFF, or whose velocity row is 1 with MIN at OFF, isn't sent. Either one is enough. It covers every note the part would send on that hit, POLY riff included, and all its ratchet strikes.
 - Everything else moves on as if the note had played: the melody, the stack's sequence, both walks, RESETS and CC, matching (f) wherever grid CHANCE already does this.
 - What it does to ringing notes: on an ABS or REL part, nothing; they end at their own lengths. On an AS SAVED part, at the moment the note would have started, it ends exactly the held notes that the note itself would have ended, and no others. So with LONG at NEXT an OFF step is silent, and the note before doesn't hold through it. This differs from grid CHANCE on purpose, and grid CHANCE itself doesn't change.
 - It applies per part: on a DRUM lane, muting the main drum leaves the kit's notes alone, and the reverse.
 - OFF is decided before MIN NOTE and LET RING, and neither brings the note back.
 - Notes the user plays by hand to hear them (previews, the KIT piano, drum pads) are never muted by it.
2.9 HIT walks count pattern hits, as built. Confirm that a note withheld by OFF still counts for both of its part's walks, and change nothing else there.
2.10 Fills: inside a fill region, and for LAND's note, row 1 with SHORT or MIN at OFF plays as row 2. The walks run on as built, so the mutes line up after the fill as if it hadn't happened.
2.11 Live values: as built for AS SAVED. For ABS and REL publish the last note's length in the mode's units, and LET RING while it holds the part. For every part publish "off" when its last due note was withheld by 2.8. Lock-free, as built.

§3 THE GATE AND VELOCITY TABS
Canvas units as the tabs were specified (a 682-wide card, about 0.53 to the app's), with the built floors. Use the app's colour and type tokens, so light mode works.
3.1 GATE tab: at the top of each column's sliders view, under the header, a two-segment switch, ABS | REL, the column's full width, 44 tall, in the HIT | STEP segments' looks. On an AS SAVED part neither side is lit. 10 below it, the sliders take the remaining height. Extend its touch area up over the header to reach 44 pt; it must not cover the sliders. The controls view, the grid button and the block's frame are unchanged.
3.2 AS SAVED parts: the gate sliders keep their built stops, labels, track mapping, band drag and double-tap, with no OFF zone.
3.3 ABS tracks: position is proportional to the logarithm of the time, 1 ms to 5 s. Steps: 1 ms up to 20, 5 ms up to 200, 25 ms up to 1000, then 0.1 s. Values read "30ms", "125ms", "1.5s", "5s".
3.4 REL tracks: the lower half runs evenly from 5% to 100% in steps of 5, the upper half from 100% to 400% in steps of 25. A line marks 100%: the track's full width, 1 pt, the key text's colour at 50%, under the band and thumbs. Values read "50%", "400%".
3.5 The OFF zone, on ABS and REL gate tracks and on every velocity track: the lowest 14 canvas units of the track, never under 16 pt on screen; the values above are mapped to the rest. Both tracks of a pair use the same mapping, so the band lines up; the LONG and MAX thumbs stop above the zone. SHORT or MIN released in the zone is OFF: the value reads "OFF", the thumb draws hollow (a 2 outline in its own colour), and the band runs from the track's bottom to LONG or MAX. The flat bar isn't drawn while OFF is set. If 16 pt is more than a fifth of the track at some layout, report it.
3.6 Dragging the band moves both thumbs as built, stops at the lowest value and never enters OFF. If SHORT or MIN is already OFF, it moves LONG or MAX only.
3.7 Double-tap: in ABS 125 and 125; in REL 50 and 100; velocity as built, which also clears OFF.
3.8 Values fit the value column without clipping, no smaller than 9 pt.
3.9 GATE header and meter in ABS and REL: the last note's length, the meter filled to its position on the track. On both tabs, after a note withheld by OFF, the live value reads "OFF" and the meter is empty until the part's next note.
3.10 In ABS and REL, while LET RING holds a part, its GATE header's live value reads "RING", its meter is full, and its sliders and switch draw at 42% and stay live.
3.11 Grid button tiles, both tabs: with SHORT or MIN at OFF, every column that plays row 1 for this walk (after FLIP) draws unlit. The right-hand panel's grids are unchanged, because every lane shares them.

§4 THE LANE STRIP
4.1 A part's note withheld by OFF draws its mark on the strip (the riff chip, the stack mark, the drum or kit mark) at 42%, for the current pass. The hit itself dims only when no part plays on it. 42% never stacks with another dim.
4.2 If a HIT walk's coming columns can't be worked out ahead, leave those marks undimmed and report it.

§5 VOICEOVER
5.1 The switch: "Riff gate length" ("Stack…", "Drum…", "Kit…"), buttons "Absolute" and "Relative", the chosen one selected; neither on an AS SAVED part.
5.2 Sliders: values "125 milliseconds", "1.5 seconds", "50 percent" or "off", one step at a time; OFF is one step below the lowest value. AS SAVED as built.
5.3 Live text: "Riff gate 83 percent", "Riff gate off", "Riff gate let ring", "Riff velocity off".

§6 TESTS (macOS target)
1. NOTHING SAVED CHANGES: every golden document passes with its golden file unmodified. Fixtures with no mode, covering unset and set stops, NEXT, LET RING, TIE and REPEAT rests, RATCH, FILL, ALT, MONO and POLY, HIT walks and shared pitches, on MELODIC and DRUM lanes, give note-for-note the output captured in step (3). The same for old scenes, LOCK snapshots, user presets and pasted lanes. No test may be edited to make this pass.
2. Opening and saving an old document writes no mode and no OFF, and changes none of its gate or velocity values. A bare EuclidLine() has no mode, and neither has any part of any factory preset as built. A stored MIN of 0 plays as 1, as today.
3. New: a new session, a new plug-in instance and an initialised lane store REL 50 and 100, and ABS 125 and 125 for drums. With the built default gate grid, a new melodic lane with no rests, no ties and no CHANCE plays as a new lane does today. At a SKIP rest or a note dropped by CHANCE, today's NEXT holds through and REL at 100% ends; on new lanes that difference is accepted.
4. Leaving AS SAVED: 1/16 and 1/4 at 100 BPM, tapped to ABS, give 150 ms and 600 ms. An unset part with 16 hits of 16 at 1/16 and 120 BPM gives ABS 20 ms and 125 ms, REL 15 and 100. A lane whose pattern plays no hits uses the length of its STEPS as the gap. One undo restores the part and its output exactly.
5. ABS rows: 30 ms and 2 s give 30, about 122, about 493, 2000. OFF and 150 give none, 50, 100, 150.
6. REL rows: 50 and 100 give 50, 66.7, 83.3, 100; 25 and 400 give 25, 150, 275, 400; OFF and 300 give none, 100, 200, 300. FLIP reverses each. Velocity OFF and 120 give none, 40, 80, 120; MAX 1 with OFF never sends 0.
7. Pushing and band drags never reach OFF; dragging LONG or MAX leaves an OFF where it is; LONG and MAX never go OFF; switching mode keeps both pairs.
8. Gap: E(5,16) at REL 100%, no repeated pitch: every note ends exactly at the next, across the wrap and a reset; a SKIP rest stays silent; TIE as 2.3 in both modes.
9. Ringing: different pitches at 200% overlap; each note lasts exactly twice its own gap.
10. Same pitch: it ends at the new note-on's sample, note-off first, and the old note's end never cuts the new one; also between two lanes, between riff and stack, between an AS SAVED part and a new one, and on ALL.
11. Paul's case: 16 hits of 16 at 1/16 and 120 BPM, gate walk forward, 1/16, LEN 8, STRIDE 1, column 3 at level 4 and the rest at 1, ABS 30 ms and 2 s: notes 3 and 11 last 2 s over the others unless their pitch plays again; every other note lasts 30 ms.
12. ABS length is the same at 60 and 180 BPM. After a tempo change mid-note, and across a host loop, nothing sticks. REL scales with tempo and rate. CHANCE dropping the next note changes no length.
13. A chord change during a 2 s note doesn't end it. LET RING ends at the pass's end; repeated pitches restrike.
14. RATCH strikes in both modes as 2.7; nothing under minNoteMs.
15. OFF by gate alone, by velocity alone and by both: no note-on, POLY riff included; the melody, stack sequence, RESETS and CC match the same lane without OFF. On an AS SAVED part with LONG at NEXT, the note before an OFF step ends where the OFF note would have started; on an ABS or REL part it keeps its own length. Velocity OFF, saved, loaded and cleared, gives back the MIN it had.
16. HIT walks, gate and velocity, cross an OFF column and carry on.
17. A gate walk at 1/4, LEN 4, column 4 at level 1, SHORT OFF mutes beat 4 of every 4/4 bar on a DRUM lane, and leaves the kit alone.
18. Fills: an OFF column plays as row 2 inside the region and for LAND; after the region the mutes fall where they would have without the fill.
19. LET RING and MIN NOTE never bring back an OFF note.
20. Layout: nothing clips at any layout ("125ms", "400%", "OFF", "RING", "ABS", "REL"); report the slider height before and after.
21. Tracks: 100% at the middle of the REL range; thumbs inside their tracks; SHORT and MIN reach OFF and come back by drag; an AS SAVED part's gate tracks are as built, with neither side of the switch lit.
22. Tiles: with OFF set, the columns that play row 1 draw unlit, FLIP included; the panel's grids don't change.
23. The strip dims only the withheld part's marks.
24. Undo, scenes, lane copy, LOCK and APPLY TO ALL carry the mode, both pairs, OFF and AS SAVED.
25. Stress: random changes of every control here, on a mix of AS SAVED, ABS and REL parts, with RATCH, MONO and POLY, LET RING, mutes, chord changes, scene loads, stop and locate leave nothing sounding; output is identical at buffer sizes 64, 256 and 1024.
26. No locks or allocation on the render thread. All existing tests pass unedited, with one exception: a test that asserts what a newly created lane stores or plays may be updated to 1.4. List each one. No golden file and no test of saved material is part of that exception.

§7 ACCEPTANCE (check each against this text before calling it done)
- Every session, preset and scene saved before this sounds the same, and no golden file has changed.
- An old part shows neither ABS nor REL lit, and works as it did until one is tapped.
- In REL above 100%, or with a long ABS time, tall columns plainly ring over the different notes that follow, and through chord changes.
- A repeated note is always heard again.
- With SHORT or MIN at OFF, the bottom row is silent for that part only, and the melody keeps its place. On an old part at NEXT, the note before doesn't hold through the gap.
- Fills play through the mutes.
- Labels and values only.
- The work is on feature/gate-modes, pushed, not merged and not shipped.

§8 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- A session saved in 1.1.0 sounds the same in this build, by ear, in a host.
- REL at 200% rings on a poly synth, and plays as legato or glide on a mono one.
- The ABS slider is accurate enough below 100 ms.
- OFF is easy to reach on purpose and hard to reach by accident.
- OFF notes at a third of MAX inside a drum fill sound like ghost notes, not weak ones.
- The ABS | REL switch is easy to hit, reads clearly with neither side lit, and the shorter sliders still work well.

§9 REPORT BACK (in your reply)
1. Test 1's result first: which documents and fixtures were compared, and any difference at all.
2. The findings, with file:line, and what the review of the reused code found.
3. How shared pitches work now (d) and with 2.5, the held-note limit, and what MONO does to overlap (2.7).
4. What the gap sees of fills, rests and the stack's rules (2.3), and what ALT does to a note's gate and velocity (g).
5. What version 1.1.0 does with a session saved by this build.
6. Every changed frame, at every layout.
7. Anything in this spec that contradicted the code, and the branch's last commit.

Out of scope: converting anything on load; a PASS length; running the gate grid once per pass; grids wider than eight columns; new host parameters; changing factory presets; the walks' own controls; anything not named here. When done, update the status log and pending tasks on the branch.

---

ADDENDUM A (Paul, 2026-12-22, answered in the Claude Code session after the findings; not part of the pasted text above)

A.1 SAME-NOTE GAP on ABS and REL parts. Keep the gap for true repeats, but judge it by pitch, not by "next note". On ABS and REL parts, with SAME-NOTE GAP on, whenever a coming note from the same part will strike a pitch that part is still holding, end only that held pitch early by the guard's usual gap. This applies even if other notes came in between, and to each shared pitch in a stack chord; the chord's other notes keep ringing. Never cut a note because a different pitch is coming. If a repeat can't be known in time, or comes from another lane or part, end it at the same sample as 2.5 says. A repeat withheld by OFF, CHANCE or a mute doesn't end the held note. AS SAVED parts stay exactly as built.

A.2 ALT GATE on ABS and REL parts: as built. On an ALT hit with ALT GATE on, the note takes ALT's percentage of the gap to the lane's next hit, exactly as today, in place of SHORT and LONG (the same kind of override as LET RING). OFF still mutes the note first.

ADDENDUM B (Paul, 2026-12-22, pasted into the Claude Code session after the step 2 review; verbatim)

Yes, carry on with step 3 on feature/gate-modes. The 2.5 limit is accepted: don't change how AS SAVED parts send, in any session.

1. Fills: inside a FILL region, the fallback gap for ABS and REL must be the spacing of the fill's own steps (after SPEED, RUSH and HITS), not the lane's normal gap. At REL 100% a note in a ×2 fill must not run past the fill's next note. If that spacing can't be worked out, stop and tell me what the fallback gives before building it. Add a test at ×2 and with RUSH.
2. In step 5, measure how often the 2.5 limit happens: one AS SAVED lane and one REL lane sharing an output and a pool, over 64 bars, at buffers of 64, 256 and 1024. Report the count. If it isn't rare, stop and ask.
3. Report what the lane-gap fallback does under ANSWER and with ribbon or live holds, with one worked example each.
4. Findings 1 to 6: log them as DECIDEs and fix none of them on this branch. Re-read finding 6 yourself and say whether it's real and how to reproduce it; I may want that one fixed separately.
5. Record these decisions, and my answers on SAME-NOTE GAP and ALT GATE, in Docs/ferry-gate-relative.md on the branch.

(The 2.5 limit, from Docs/gate-relative-findings.md C1: when the OLD note is from an AS SAVED part and its own note-off falls later in the same render buffer than a new ABS or REL note-on of the same pitch, channel and output, the old note's off was already sent and cuts the new note. Paul's answers on SAME-NOTE GAP and ALT GATE are Addendum A above.)

ADDENDUM C (Paul, 2026-12-22, in the Claude Code session, after the step 5 measurements)

The remaining 2.5 limit is accepted as measured: none in the ordinary set-ups at any buffer size; 4 to 7 % of the new notes at a 1024 buffer when an old lane on the same output and pitch ends a few milliseconds late. AS SAVED sending is not changed and new notes are not delayed to avoid it.

ADDENDUM D (Paul, 2026-12-22, in the Claude Code session): two existing tests may be edited, beyond §6.26's new-lane defaults

1. EffectiveParamsTests.testEveryStoredEuclidLineFieldSurvivesAnEncodeDecodeRoundTrip: the 24 new fields added to its list.
2. FourfoldRangeDragEndsUITests.testVelocityAtFullRangeTakesATapAndADragTowardTheFloor: its drag of MIN stops at the lowest value, above the OFF zone, and two later drags end or start 6 to 10 % of the track higher, for the same reason (every check is unchanged). A drag that ends at or below the bottom of the track is OFF, as 3.5 says. (An answer choosing the opposite behaviour was a misclick and was withdrawn.)

ADDENDUM E (Paul, 2026-12-22, after trying the build on the iPad; replaces the second sentence of 3.6)

"I touch the range and slide it up, expecting both sliders to move together, but the min slider range being moved upwards doesn't move the range, it moves the max up while the min is still fixed at the bottom."

Built as: with SHORT or MIN at OFF, dragging the band UP lifts both, OFF counting as the step just below the lowest value, so the bottom row plays again. Dragging it down still moves LONG or MAX only, and returning to where the finger began, in the same drag, is OFF again (Claude's reading). A band that doesn't start at OFF still never enters it.

Paul, the same day: "Dragging the handle from off should shorten the range, dragging range itself should move both min and max together. This was previously working well." So: the handle (a touch on the thumb) moves SHORT or MIN alone, as built; the band moves both.

ADDENDUM F (Paul, 2026-12-22, in the Claude Code session; replaces 1.6 and the drum half of 1.4's defaults)

"I want the defaults changed on drum mode for gate. It's important on drum mode in particular that it defaults to having gate 0. That's minimum, so what do you suggest for max and abs/rel? Also, when switching abs/rel, the sliders jump to a different default. Is there a graceful way to switch"

Agreed ("Yes please"):
1. New drum and kit parts start on ABS, SHORT at OFF, LONG 125 ms; double-tap gives the same. (Claude's choice: their REL pair is OFF and 100%.)
2. Switching ABS | REL converts the pair in use at the lane's average gap (1.5's) and the current tempo, to the nearest slider step, held within the slider. OFF stays OFF. Switching back with nothing edited, and the same tempo and pattern, returns the exact values. An edit clears the other mode's pair.
