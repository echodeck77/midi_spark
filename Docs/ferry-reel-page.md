FERRY: REEL PAGE: reopens where you left it, LOOP or FOLLOW, clearer export toggles, and a plain sign that you're hearing the reel

Requested by Paul, 2026-12-24, in chat, from a screenshot of the reel page you built (AUM, iPad, 8-bar window). There is no earlier spec for this page, so what you built stands except where this text changes it. Items marked (P) are Paul's own requests. The rest come from a review he has read; if one contradicts something he told you directly, his word to you wins, and report it. Names here are read off the screenshot; search for them, don't trust them.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Every saved session, preset and scene sounds exactly as it does now. New fields are optional and default to today's behaviour.

Branch: feature/reel-page, from wherever the current reel page lives. Push it; merge nothing and ship nothing until Paul says. It must not touch the 1.1.0 build in submission.

Labels and values only: no explanatory text anywhere on the page.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) The tape: what each event stores (output, source lane, part, channel, velocity, gate), its cap, what happens at the cap, whether it is saved with the session, and whether it records while this page is open or while replaying.
(b) Playback: what starts and stops it, the countdown, how its position follows the host, what happens on a host stop, loop or seek, what moving the window does while it plays, and whether it carries on after the page closes.
(c) What replay sends on A–D and on ALL, and whether live output reaches any of them meanwhile.
(d) KEEP: what it stores, where, for how long, and whether anything shows it.
(e) Export: what the MASTER file and each output's file contain (channels, tempo, length), and any duplicate removal it already does.
(f) Where the window's start and length, and the export toggles, are held now.
(g) How the notes are coloured: by output, or by the lane that sent them.
Do not guess; report.

Build order, committing at each green step: (1) the findings; (2) §1; (3) §2; (4) §4; (5) §5–§6; (6) VoiceOver.

SUMMARY
- The page reopens on the window you left. The first time, it opens at the start of the tape, as now.
- LOOP repeats the bars in view. FOLLOW plays on through the tape and the page turns with it.
- MASTER and the output buttons look like toggles; only EXPORT looks like an export.
- The page always shows whether you're hearing the reel or live.

§1 REOPENING (P)
1.1 Remember the window's start bar and length, LOOP | FOLLOW and the export toggles. Closing and reopening the page brings all of them back.
1.2 They are saved with the session as optional fields. They are view state: no undo step, never in presets or scenes, and changing them never marks a scene as edited.
1.3 The start bar only means something for the tape it was set on. If the tape isn't saved with the session (0(a)), a session opened with a new tape restores everything except the start bar, and opens at the start of the tape.
1.4 If the cap has dropped the remembered bars, open on the nearest bars that still exist, at the same length where the tape allows.
1.5 With nothing remembered: the start of the tape, LOOP, MASTER on and every output off.
1.6 In FOLLOW, the window remembered is the one showing when the page closed.

§2 LOOP | FOLLOW (P)
2.1 One segmented control, LOOP | FOLLOW, in the app's segmented look, in the free space in the bottom row after the start-bar control.
2.2 LOOP: the bars in view repeat, and the window stays where it is. This is today's playback, unchanged.
2.3 FOLLOW: playback starts at the window's first bar and runs on past its last. As the playhead reaches the window's right edge, the window moves on by its own length: a page turn on the bar line, not a scroll. The strip's window moves with it.
2.4 The last page may be shorter than the window. Playback ends at the last recorded bar, then goes round to the tape's first bar with no gap, and the window goes with it.
2.5 Switching during playback never jumps or drops out: LOOP to FOLLOW plays on from the playhead; FOLLOW to LOOP repeats the page now in view, carrying on from the playhead.
2.6 If the user moves or resizes the window during FOLLOW, playback goes to the new window's first bar on the next bar line, then follows from there. During LOOP it does what it does today.
2.7 The position comes from the host beat, as today's loop does, never from a timer or an accumulated count. Host stop, loop and seek behave as 0(b) finds for today's loop.
2.8 Every page turn, loop, switch and jump leaves no stuck note.

§3 WITHDRAWN (Paul, 2026-12-24): there is no DEDUPE control. Build nothing for this section.

§4 EXPORT TOGGLES
4.1 The share glyph on MASTER and on each output's button makes a toggle look like an export. Replace it on all of them with one toggle glyph: a ring when off, a ring with a tick when on. On: the app's selected look. Off: the control look.
4.2 EXPORT is the only control on the page with an export glyph. It runs the export, as now.
4.3 Its number is the count of files a tap would write: MASTER counts as one, and an output counts only if its toggle is on and it has notes in the window. At 0 the button is at 42% and does nothing.
4.4 The output buttons are drawn about 28 pt wide now. Give each a touch area of at least 44 × 44 without covering the notes.
4.5 MASTER sits directly beside EXPORT, with a wider gap between them and KEEP, so choosing and exporting read as one group.
4.6 EXPORT writes the window in view at the moment of the tap, in LOOP and in FOLLOW.

§5 HEARING THE REEL
5.1 (P) The countdown helps, but it ends when playback starts, and after that only the moving playhead says that the reel is sounding. The page must say so for as long as the reel replaces the live output.
5.2 One status tile in the leading column, level with the bar numbers, with three states: LIVE, neutral; the countdown's own number while it counts; REEL, in the reel glyph's replaying look, while the reel sounds. Move the countdown here if it isn't tied to another control; if it is, leave it, show it here too, and report.
5.3 The state comes from what is really being sent (0(c)), not from which button was tapped.
5.4 If replay carries on after the page closes, the header's tape icon keeps the replaying look until live output returns.

§6 READING THE PAGE
6.1 Outputs are neutral. The row letters A–D use the emitter token as built, in its live or unused look, with no lane colours. Notes take the colour of the lane that sent them, riff and stack alike, in the rows and in the strip. Where one bar of the strip holds several lanes, stack their colours in lane order. If the tape doesn't store the lane, add it for new recordings; bars without it draw in #AAB0BA. Report which.
6.2 Bar numbers over the rows count within the window: 1 to its length. Bars outside the window have no number.
6.3 The word NUDGE between −1 and +1 is replaced by the window's first bar on the tape, "BAR 369", in the look of "8 BARS". It follows every move of the window, page turns included.
6.4 "/2" becomes "÷2".
6.5 The strip's window is drawn at its true width, never under 10 pt, but can be grabbed within 22 pt of its centre on either side. A tap elsewhere on the strip centres the window on that bar, snapped to whole bars and kept inside the tape.
6.6 If KEEP stores a section (0(d)), mark each one on the strip: a 2 pt line along its top edge across its bars, #DFE3EA, and show KEEP's star filled while the window matches a kept section exactly. If KEEP does anything else, build none of 6.6 and report what it does.
6.7 The bottom row must fit at every size this page can open at. If it doesn't, report the widths before shrinking anything. Text never shrinks below 9 pt. No button's touch area goes under 44 tall.

§7 VOICEOVER
7.1 Toggles: "Export output A" and "Export master", value "on" or "off". EXPORT: "Export, 2 files".
7.2 LOOP | FOLLOW reads its name and state. The start bar: "Start bar", adjustable by one bar, value "369".
7.3 The status tile reads "Live", "Reel in 2" or "Playing reel".

§8 TESTS (macOS target; pure functions where possible)
1. Nothing saved changes: every golden session, preset and scene gives the same output as before this ferry, golden files unmodified. A session without the new fields opens as 1.5.
2. Reopening: set the window, LOOP | FOLLOW and the toggles, close and reopen: all restored. Save and load: as 1.3 for this tape's storage. Bars lost to the cap: as 1.4.
3. LOOP: output identical to today's.
4. FOLLOW: over a 22-bar tape with an 8-bar window starting at bar 5, bars 5 to 22 then 1 play in order with no gap, and the window turns at bars 13, 21 and 1. The two-bar page (21 and 22) adds no silence.
5. Switching LOOP and FOLLOW at random points: the position never jumps, and every note-on has its note-off.
6. Withdrawn with §3.
7. What is heard is what is exported: for the same window and settings, the notes replay sends on each output equal those in its file, and ALL's equal MASTER's.
8. EXPORT's number equals the files written, for every combination of toggles, with and without notes in the window.
9. Status: follows the real output through start, countdown, replay, stop, host stop and page close.
10. Strip: hit areas and tap-to-centre at the shortest and longest tape and window.
11. No locks or allocation on the render thread. Existing tests pass; list any you change, with why.

§9 ACCEPTANCE (check each against this text before calling it done)
- Move to bar 200, close the page, reopen it: it's at bar 200.
- LOOP repeats the page. FOLLOW turns it on the bar line, all the way through the tape.
- At a glance, MASTER and the output buttons are choices and EXPORT is the action.
- With the sound off, you can still tell whether the reel or live is playing.
- No lane colour on any output letter.
- Labels and values only.

§10 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- Page turns in FOLLOW land with the sound and aren't distracting.
- The strip's window is easy to grab on a tape of several hundred bars.
- The share sheet still presents from the AUv3 in AUM.
- The status tile reads clearly in light and dark.

§11 REPORT BACK (in your reply)
1. Test 1's result first, with any difference at all.
2. The findings (a) to (g), with file:line.
3. What KEEP does, and whether 6.6 was built.
4. Whether the tape survives saving and reopening a session, and what that means for 1.3.
5. The bottom row's widths at every size.
6. Anything here that contradicted the code or something Paul told you, and the branch's last commit.

Out of scope: saving the tape with the session if it isn't already; removing doubled notes or repeated bars; editing notes on the page; changing what live playing sends to ALL; anything not named here. When done, update the status log and pending tasks on the branch.
