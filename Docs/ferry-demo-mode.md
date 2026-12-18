# FERRY: DEMO MODE — touch marks over the whole app for screen recording; a fixed random seed so takes repeat (2026-12-18)

Requested by Paul, 2026-12-18, for filming demo videos from a screen recording. Dev builds only. Implemented on branch
`feature/demo-mode`; the history entry is in `Docs/euclideous-status-log.md`.

## Resolutions (Paul, 2026-12-18, two contradictions with the code, asked before building)
- **§0.2 storage.** CLASHES is stored INSIDE the document (a `PluginState` rig field the host saves), so "store them where CLASHES
  is" contradicted "neither is part of the document". Paul chose: **device settings in UserDefaults**, like APPEARANCE
  (`fourfold.demo.touchMarks`, `fourfold.demo.randomFixed`). The app and the AUv3 each keep their own value.
- **§3.2 engine seeding.** The engine has no generator to seed: every chance is a stateless hash of lane / step / bar and the
  session's own stored seeds, so the same session from the same position already plays the same notes. Paul chose: **FIXED covers
  the UI's randomness only** (THROW / TWEAK), and tests prove the engine repeats (two takes; a stop and restart mid-run).

## The text as given

Requested by Paul, 2026-12-18, in chat, for filming demo videos from a screen recording. With both settings off, nothing in Fourfold
changes: not what it plays, not what it draws. Where source disagrees with this text about an existing name or path, source wins;
report each difference.

Paul's aims, from chat: a screen recording alone shows what his fingers are doing, so the app fills the frame with no hands over it;
the marks look like part of Fourfold, not a debug overlay; and a retake plays the same notes as the take before, so cuts between takes
match. No explanatory text anywhere in the interface: labels and values only.

How to work: first map what exists and reuse it. Search, don't trust these names: (a) where dev flags live, and how CLASHES and FX
COUNTS are gated and stored (b) the root view of the AUv3 view controller and of the standalone app, and every way the app presents
something above it: pop-ups, overlays, the settings sheet, the HARMONY page, the CC page, the share sheet (c) every source of
randomness, engine and UI: chance in all its forms (grid, FILL, RATCH), RANDOM order, the random button, anything else. Report it as
a table: source · thread · generator · where it is seeded today (d) the theme tokens, dark and light. Ask only if something here
contradicts the code. Do not guess; report.

§0 RELEASE PROTECTION
0.1 Both settings are dev builds only, gated the way CLASHES is. Release builds don't show them and behave as OFF and FREE.
0.2 Neither is part of the document, a preset, a scene or a host parameter. Store them where CLASHES stores its value.
0.3 TOUCH MARKS off: no observer is attached and no layer exists. RANDOM free: every generator is seeded exactly as today.

§1 TOUCH MARKS: OBSERVING
1.1 Every touch inside Fourfold's own view is observed, in AUv3 and standalone, without changing what any control receives. Nothing
is delayed, cancelled or swallowed: every existing gesture, drag threshold, hold timer and multi-touch behaviour is identical with marks on.
1.2 Route: whichever of these works in both targets, reported in §7: a recogniser on the root view that never recognises, with
cancelsTouchesInView and both delays off; or a sendEvent override where the app owns the window. One route for both targets if possible.
1.3 The marks draw in one layer above everything Fourfold presents itself (b). It takes no touches and is hidden from VoiceOver.
System UI such as the share sheet is not covered; that is expected.
1.4 Up to 10 touches at once, each with its own mark. Use coalesced touches for the trail so fast drags stay smooth.
1.5 Drawing happens on the main thread only and touches nothing on the render thread. It holds 60 fps, and 120 on ProMotion, during
a five-finger drag with the transport running. No per-frame allocation that Instruments can see.

§2 TOUCH MARKS: LOOK
2.1 Ink: one neutral colour, the theme's text colour (#F2F4F7 on dark; the light theme's ink on light). Never a lane colour, never the riff map.
2.2 Down: a ring, 44 pt across, 1.5 pt stroke at 90%, filled at 8%. It arrives over 0.12 s, growing from 60% to full size with an ease-out.
2.3 Held: the ring stays, centred on the finger, and moves with it with no lag or smoothing.
2.4 Drag: a trail behind the ring showing the last 0.35 s of travel. It tapers from 3 pt at the ring to 0 at the tail, and from 60%
opacity to 0. A still finger has no trail.
2.5 Lift: the ring grows to 64 pt and fades to 0 over 0.30 s; the stroke thins to 0.5 pt as it goes. The trail finishes fading where it is.
2.6 Cancelled touches end as a lift.
2.7 A thin shadow or outer hairline in the theme's ground colour at 35% so the ring stays readable over lit cells and the riff map.
Report which was used.
2.8 No text, no numbers, no finger count.
2.9 Put 2.2 to 2.7's sizes, times and opacities in one place as named constants so Paul can tune them in one edit.

§3 RANDOM: FIXED
3.1 One constant seed, 0x464F5552464F4C44, defined once.
3.2 Engine: with FIXED on, every engine source in (c) draws from generators seeded from 3.1, and they are reseeded each time the
transport goes from stopped to running. The same session, started from the same position, plays the same notes every time.
3.3 Reseeding on the render thread is a plain state write: no allocation, lock or log.
3.4 UI: with FIXED on, the random button and any other UI-side random action draw from a second generator seeded from 3.1. It is
reseeded when FIXED is switched on and on every session or preset load. The same load followed by the same taps gives the same results.
3.5 With FREE, every source is seeded exactly as it is today and output is byte-identical to before this ferry for the existing
engine tests and fuzz.
3.6 If any source in (c) can't be given a seed without changing what it plays under FREE, don't change it: leave it out and report it.

§4 SETTINGS (dev builds only)
4.1 Two blocks beside CLASHES on the settings sheet, inside #if DEBUG, in the settings ferry's 2.8 shape: label "TOUCH MARKS",
segmented OFF · ON, default OFF; label "RANDOM", segmented FREE · FIXED, default FREE.
4.2 No description lines. This overrides settings ferry 2.7 for these blocks only.
4.3 Each takes effect at once, without a restart. Switching TOUCH MARKS off removes any marks on screen immediately.
4.4 Recompute the sheet's fixed height with the blocks; report whether that tab becomes the tallest in dev builds. The release sheet is unchanged.
4.5 VoiceOver: "Touch marks", "Random", each with its selected state.

§5 TESTS (macOS target; pure functions where possible)
1. Trail: given timestamped points, the derived trail holds only points newer than 0.35 s, with width and opacity at the 2.4 values at both ends.
2. Lift: the ring's size, stroke and opacity at 0, 0.15 and 0.30 s match 2.5.
3. FIXED: a session with grid chance, FILL chance and RATCH chance set, run for 16 bars twice from a stopped transport, gives identical output both times.
4. FIXED: stopping and restarting mid-run gives the same output as the first run from that position.
5. FIXED: the random button tapped three times after a load gives the same three results after the same load again.
6. FREE: output is byte-identical to before for the existing engine tests and fuzz.
7. Both off in a release configuration: no observer attached, no marks layer in the hierarchy.

§6 ACCEPTANCE — in AUM on a device with TOUCH MARKS on: a tap, a lane drag, a ribbon scrub, a value-cell drag and a five-finger touch
each show marks as §2 describes, in an iOS screen recording. Marks appear over a pop-up, the settings sheet, the HARMONY page and the
CC page. Every control behaves exactly as with marks off: hold timers (scene capture's 0.6 s), 6 pt drag starts, double-taps and
multi-touch on the grids. The same in the standalone app. Marks read clearly on the dark theme and the light theme, over an unlit
area, a lit cell and the riff map. With RANDOM fixed: two screen recordings of the same session from a stopped transport sound the
same. A 10-minute run with marks on and five fingers moving shows no dropped UI frames worth reporting and no change on the render
thread. No new text in the interface other than the two labels and their segment names, and those only in dev builds.

§7 REPORT BACK — the randomness table; the touch-observing route; what the marks can't draw over; shadow or hairline; where the two
blocks went and the sheet-height result; anything in the spec that contradicted the code.

Out of scope: recording or replaying gestures; captions or control names on screen; a demo start session; hiding diagnostics or the
tape icon; changing pop-up timing; any release-build setting; anything not named here.
