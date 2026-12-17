# Ferry — SCENES capture tab (fourth draft, ratified 2026-12-17)

Paul's decisions on the open points, and where the build differs: `ferry-scenes-capture-findings.md`.

```
SCENES: capture tab (v2 feature, dev builds only)

Paul ratified this from the "Fourfold SCENES tab" mock-up (Claude desktop, 17 Dec 2026). This is the fourth draft and takes in Claude Code's three reviews; all read a checkout 6 commits behind main, so re-check their findings on main. It is a v2 feature: build it complete, but keep it out of release builds (§0). The scene sequencer is a later ferry; nothing here should assume it.

How to work: Plan Mode first. Map before editing, and report each with file:line before changing anything:
(a) how a dev-only control or tab is hidden from release builds today, and where the flag lives;
(b) the bottom-right emitter panel: its frame and its tab row (MUTE · RATCH · VEL · CC);
(c) LOCK's grid arithmetic (1, 2, 4, 8 bars from host beat 0) and whether it can be called as it stands;
(d) every stored field in the session document, grouped as §1.2 and §1.3 group them;
(e) every start point or origin the engine counts a lane's rhythm and melody from, what sets each and what clears it, and how the lanes' restart chains and the ALL chain count from them;
(f) how undo steps are stored, and whether a step can be told apart as "changed only scene fields";
(g) how the bottom-right panel dims in random mode and lock mode.
Names here come from earlier ferries; search for them, don't trust them. Do not guess; report. Use the app's colour and type tokens wherever one exists, so light mode works; hex values below are from the dark mock-up and source wins.

Build order, committing at each green step: (1) the findings; (2) the flag (§0); (3) the model and the scene-field list (§1; tests 1–3); (4) capture and load (§2; tests 4–8); (5) REVERT (§3; tests 9–14); (6) the tab (§4; test 15); (7) VoiceOver (§5).

SUMMARY
- A fifth tab, SCENES, after CC in the bottom-right panel. Sixteen slots in a 4 × 4.
- Long press a slot: capture what's playing into it. Tap a filled slot: play it.
- One row of settings above the slots, no labels: NOW | BAR (when a tapped scene takes over), RESTART | CARRY (what the playheads do), and a REVERT button (OFF, 1, 2, 4, 8 bars).
- The playing slot shows a dot once anything has been edited since it loaded. Tapping it reloads it.
- With REVERT on, edits snap back to the playing scene every n bars, so the user can jam without destroying anything.
- Dev builds only. A release build shows no SCENES tab and behaves exactly as today.

§0 RELEASE PROTECTION
0.1 One flag, where (a) finds dev flags: on in dev builds, off in release builds. It is read through a parameter that tests can set, because the test target is a debug build.
0.2 Flag off: no SCENES tab; no scene is ever applied; REVERT never runs; the engine's output is identical to today's (test 1).
0.3 Flag off: scene fields in a session still decode, and are written back unchanged on save, so a session made in a dev build survives a release build.
0.4 No host parameter, program change or factory preset touches scenes in this ferry.

§1 MODEL
1.1 Session-level, additive-Optional, decode-tolerant, each with a *Resolved helper. The document already has fields named scenes and activeScene, left over from 8x8 State, with swing written through them: leave those exactly as they are and use new names.
 - fourfoldScenes: 16 slots, each empty or one scene (a copy of the scene fields, 1.2). Default all empty.
 - fourfoldSceneSwitch: NOW or BAR. Default BAR.
 - fourfoldScenePlayheads: RESTART or CARRY. Default RESTART.
 - fourfoldSceneRevert: 0, 1, 2, 4 or 8 bars; 0 is OFF. Default 0.
 - fourfoldActiveScene: a slot index or none. Default none.
1.2 Scene fields (what a scene holds). One list, defined once, used by capture, load, compare and the tests:
 - every stored per-lane field on every lane tab (EUCLID, RIFF, STACK, INPUTS including MODE and the drum note and kit, VELOCITY, GATE, FILL, ALT, RESETS);
 - each lane's PLAY RIFF and PLAY STACK state;
 - each lane's A–D output choice for riff and for stack;
 - each lane's CHORDS toggle and 1|2 grid choice;
 - the riff grid and the STACK grid, with their chance values;
 - the session-wide VELOCITY and GATE grids, MIN NOTE, the ALL reset chain and MONO/POLY;
 - the emitter panel: MUTE, RATCH, VEL, CC;
 - the key.
1.3 Not scene fields: the header's four masters (riff, stack, drum and swap); lane and part solo; the chord grids' contents and their ADVANCE and RESTART; MIDI setup; each emitter's MIDI destination and channel; held performance state (ribbons, TUTTI marks, HOLD, LATCH, drum pads); lock state (on/off, grid and saved state); tempo, swing and transport; view state; 1.1's own fields.
1.4 Report the full list from (d) as a table: field · scene field or not. Any field these rules don't place is a DECISION for Paul; leave it out of the scene until he answers.
1.5 edited is derived, never stored: fourfoldActiveScene is set and any scene field differs from that slot's copy. The fields LOCK holds for a lane that is locked are left out of the comparison (2.9).
1.6 Preset and session load replace 1.1's fields with the document's (factory presets have none). Lane copy and paste, APPLY TO ALL and random mode are ordinary edits: they don't touch slots.

§2 CAPTURE AND LOAD
2.1 Capture: a finger held 0.6 s on any slot, empty or filled, without moving more than 10 pt. It fires at 0.6 s, not on lift. The slot takes a copy of the scene fields as they are now; fourfoldActiveScene becomes that slot. One undo step, restoring the slot's previous contents and the previous active scene. Nothing about what's sounding changes.
2.2 Tap a filled slot: load it. Tap an empty slot: nothing.
2.3 Landing a scene is new engine work; LOCK's swap covers lane settings only and can't be reused for it. The whole scene (lanes, both grids, the session-wide fields, the emitter panel, the key) lands together on one line, prepared off the render thread. Nothing on the render path allocates.
2.4 NOW: the load lands at once, within the engine's margin. BAR: the slot is queued and the load lands on the next host bar line. Tapping another filled slot replaces the queue. Tapping the queued slot again cancels it. With the transport stopped, BAR behaves as NOW.
2.5 A load sets every scene field from the slot's copy and sets fourfoldActiveScene. A manual load is one undo step, restoring the fields and the active scene as they were. Tapping the active slot is a load like any other (it reloads the scene).
2.6 Playheads on a load.
 - RESTART: every lane's rhythm and melody start again from the line the load lands on. RESET LANE can't do this (it sets up a restart chain), so add one stored start point for all four lanes, set by the load. It is cleared on transport stop, loop and seek. Proposed: the lanes' restart chains and the ALL chain count from it while it is set; report what they would do otherwise. Chains that count bars count from the host bar line at or before the load, so their resets stay on bar lines.
 - CARRY: positions carry on, behaving exactly as they do when the same fields are edited by hand.
2.7 A load or revert never restarts a chord grid, and chord grids ignore the new start point, even with HONOUR RESTARTS on. A grid that follows a lane's LOOP or RIFF responds to the lane's new settings as it would to a hand edit.
2.8 Sounding notes finish their gate; nothing is cut and nothing sticks (test 7).
2.9 LOCK wins: a load or revert leaves a locked lane's held fields as they are.
2.10 The panel dims and takes no input in random mode and lock mode, as its other tabs do. A scene already queued when either mode opens still lands on its line.

§3 REVERT
3.1 Runs only while the transport runs, an active scene is set and fourfoldSceneRevert is not OFF. It is paused in random mode, in lock mode and in Compact: no revert runs and no countdown draws; it resumes from the next revert line after that ends.
3.2 Revert lines: every nth host bar line, from LOCK's grid arithmetic (c). The lines never depend on when a scene was loaded or an edit made.
3.3 On a revert line, if edited: every scene field returns to the active slot's copy, landing as a load does (2.3), exactly on the line.
3.4 A revert never moves a control under a finger. While a finger is down on a slot, or on any control that writes a scene field, or such an edit is still on its way to the render thread, the revert waits. It lands on the first bar line after that clears.
3.5 Playheads: a revert that changed at least one field follows fourfoldScenePlayheads as a load does (2.6). A revert line with nothing edited does nothing at all: no field is written and no playhead moves.
3.6 Undo: a revert is not an undo step. When a revert lands, it works through the undo steps back to the most recent capture, scene load, preset load or earlier revert, and through the redo steps forward to the next capture, scene load or preset load. Within that span it drops every step that changed only scene fields; in the steps that stay, the scene fields are set to the active slot's copy. The capture or load steps themselves, and everything beyond them, are left untouched. Report from (f) whether steps can be classified this way; if not, stop and report.
3.7 Changing fourfoldSceneRevert takes effect from the next line of the new grid.

§4 THE TAB
Reference: the panel at 390 × 332 pt including its tab strip. Use the real frame; widths follow it; text never shrinks. Report the real numbers and any touch target under 44 pt.
4.1 Tab row: MUTE · RATCH · VEL · CC · SCENES, the built strip's look. Report the narrowest label's spare width.
4.2 Compact: SCENES is not in Compact in this ferry (its 230 pt column can't hold the tab or the settings row; to be designed separately). Compact's tab row is unchanged. If the layout becomes Compact while SCENES is selected, show the tab that was selected before it. Scenes and the active scene stay as set, and a queued scene still lands; REVERT is paused (3.1).
4.3 Below the strip, 12 side padding: 10 gap; the settings row, 30 tall; 8 gap; the slots, filling the rest to 10 above the panel's bottom edge.
4.4 Settings row, three items 5 apart, widths in the ratio 2 : 3 : 1.7, no labels:
 - NOW | BAR and RESTART | CARRY: the app's segmented control and selected look.
 - REVERT: one button, a revert glyph (an anticlockwise arrow, 14 pt, stroke 2, round caps) then the value: "OFF", "1 BAR", "2 BAR", "4 BAR", "8 BAR". A tap steps to the next value and wraps. OFF: control fill, muted text. Otherwise the selected look.
 None of the three is an undo step.
4.5 Slots: 4 × 4, 5 apart, sharing the width and height equally, radius 8, numbered 1–16 left to right, top to bottom. The number sits top-left, 12 pt heavy, inset 6.
4.6 Empty: no fill, 1 pt inner stroke (static mark), number muted.
4.7 Filled: control fill, number in primary text, and a thumbnail along the bottom, inset 6: a block (ground colour, radius 4, padding 4) holding four bars, lanes 1–4 top to bottom, each 3 tall, 2 apart. Each bar's track is the control fill; its filled part is that lane's lane100, as wide as the captured hits ÷ steps of that lane.
4.8 Active: the selected look (light fill, ink number). The thumbnail keeps its dark block.
4.9 Edited (1.5): a 6 pt ink dot at the active slot's top-right, inset 6.
4.10 Queued (2.4): a 1.5 pt inner ring, blinking on a 0.45 s period until the load lands. Reduce Motion: a steady ring. The ring is primary text on an empty or filled slot and ink on the active slot.
4.11 Capturing: while the finger is down, a wash grows from the slot's left edge to its right over 0.6 s; lifting early clears it. The wash is primary text at 28%, and ink at 28% on the active slot.
4.12 Countdown: with REVERT running (3.1), a 3 pt ink bar along the active slot's bottom edge, growing left to right from one revert line to the next. Drawn from the host position, not a timer.
4.13 No text anywhere on the tab beyond the tab name, the five control values and the slot numbers.

§5 VOICEOVER
5.1 Each slot: "Scene n", value "empty", "stored" or "playing", plus ", edited" and ", queued" when true. Custom actions: "Capture" (2.1) on every slot and "Play" on a filled one.
5.2 Segments read their values. REVERT: "Revert", value "off" or "every n bars".

§6 UNCHANGED
Every other tab and its frames; Compact; the engine with the flag off; presets; the header; the legacy scenes and activeScene fields; LOCK and random mode apart from 2.9, 2.10 and 3.1.

§7 TESTS (macOS target; pure functions unless marked Router; each sets the flag through 0.1's parameter)
1. Flag off (Router): for every factory preset, output is identical to today's; no SCENES tab.
2. Round trip: a session with all 16 slots filled and non-default settings saves and loads unchanged, with the flag on and with it off. The legacy scenes and activeScene fields, and swing, are unchanged by it.
3. Scene-field list: every stored field appears in 1.4's table exactly once; capture then load restores each scene field to a non-default value set beforehand, and leaves every non-scene field alone.
4. Capture: fires at 0.6 s; a lift at 0.5 s or a 12 pt move captures nothing; one undo restores the slot and the active scene.
5. Load timing (Router): NOW lands within the margin; BAR lands exactly on the next bar line; a second tap replaces the queue; tapping the queued slot cancels; transport stopped lands at once.
6. Playheads (Router): RESTART puts every lane at its first step on the line, and the start point clears on stop, loop and seek; after a NOW load mid-bar with RESTART, BAR and ALL resets still fall on host bar lines; CARRY matches a hand edit of the same fields at the same moment.
7. Notes (Router): across 200 random loads and reverts, every note-on has its note-off and no note is cut before its gate. The render path allocates nothing during a landing.
8. Manual load is one undo step; undo restores the fields and the active scene.
9. Revert lines: for n = 1, 2, 4, 8 and bar lengths 3, 4 and 7 beats, the lines match LOCK's grid lines for the same n.
10. Revert (Router): edited fields return exactly on the line and playheads follow the setting; with nothing edited, no field is written and no playhead moves, for RESTART and for CARRY.
11. Held finger: with a finger down on a slot, or on a control that writes a scene field, across a line, nothing reverts; it lands on the first bar line after the lift. A capture held across a revert line stores the edited state. A held ribbon or drum pad does not delay a revert.
12. Undo after a revert: after scene-field edits and a revert, neither undo nor redo brings any of those edits back; an edit to a non-scene field made in the same span is still undone, and undoing or redoing it leaves every scene field at the active slot's copy. After a preset load, an edit and a revert, undoing the preset load restores the previous session exactly. After undoing a scene load and a revert, redo restores the loaded scene exactly.
13. edited: false after capture and after load; true after any single scene-field edit; false again after that edit is undone. With a locked lane whose held fields differ from the slot, edited is false after a load.
14. Random mode, lock mode and Compact: no revert lands while any is on; one lands on the first revert line after it ends, if edited. A scene queued before random or lock mode opens lands on its line.
15. Layout: at every FULL size in the layout-sizes sweep, nothing on the tab clips or truncates and every slot is at least 44 pt in both dimensions, or is flagged. In Compact there is no SCENES tab, and entering Compact with SCENES selected shows the tab selected before it.
```
