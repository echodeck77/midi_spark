# Euclideous — open device-verification debt

A running checklist, not a log. `Docs/euclideous-status-log.md` is full of "DEVICE-OWED" flags
(160+ of them as of 2026-10-14) scattered across hundreds of entries with no way to tell which
are still open versus quietly confirmed by a later entry — that's the actual problem this file
exists to fix. Historical backfill into this list is NOT done (deliberately — most of those 160+
are stale, superseded, or already implicitly confirmed by later work touching the same code, and
mining them accurately would mean re-reading the whole archived log). Starting fresh from here.

> **NINE PORTS (2026-10-27):** the header output rings, the MAIN OUT toggle, the RIFF/NOTES OUT circles/column, ALT routing,
> per-layer routing, default emitters and the per-output channel stepper NO LONGER EXIST. Any older line below that mentions
> them (rings, OUT circles, MAIN OUT, ALT, "fed by lanes…") is void — the status log keeps the history. The routing lines of the
> three ferries that built them were removed from the tail of this file; the open checks for what replaced them are the
> "Nine ports" lines at the end.

> **OUT GRID (2026-12-24, branch `feature/out-grid`):** the MUTE, SEQ and DRUM-grid tabs are hidden in every build. Any older line below about them is void while they are (SCENES' own lines stand). The open checks for
> what replaced MUTE are the "OUT tab" lines at the end.


## The rule going forward

When a ferry/fix ships with something that can only be confirmed on-device, add ONE line below
under the right subsystem — not a paragraph, not a re-explanation, just enough to know what to
go check next time the iPad is in hand. When Paul confirms something on-device, delete the line
(or move it to "confirmed this session" briefly, then delete on the next pass) — this list should
shrink as often as it grows. If it only ever grows, it's not doing its job.

## Open items

### SMALL WINDOW — the fallback is REMOVED (2026-10-26, Paul: "remove this")
- Shrink the plugin's AUM window below ~760x480 (landscape) or ~480x760 (portrait): you get the live page, no "RESIZE TO CONTINUE" screen — everything is tappable. At small sizes expect a cramped layout (text truncated or overlapping); report the smallest size at which it is still usable and what gets in the way.
- Known limit (seen in the simulator at 320x480, not at 480x320 or 440x700): when a lane card's box is smaller than its controls, the controls overflow it and can catch taps meant for the panel below (the RHYTHM RESTART tile of lane 4 swallowed the LANES tab). Say if you hit this in AUM — the fix would be to scale the whole page to fit (still interactive) rather than cram it.
- The standalone app in Split View / Slide Over / Stage Manager: `sizeRestrictions.minimumSize` (760x480) is still asked for and is only a preference; below it the page stays live.

### ▶ FOURFOLD — THE iPAD PASS (one ordered session; written 2026-10-24 — the per-step Fourfold lines further down stay as the detail)
Nothing in Fourfold has run on a device yet: everything so far is simulator + unit tests. Do these in order (an early failure makes the rest moot); report each as "step N.n: what I saw". Prefer a RELEASE build for judgement calls and a DEBUG run as a second opinion — Debug has crashed on the plugin's 1 MB main stack before (2026-10-21).

**1 · INSTALL**
- 1.1 Run the `Fourfold` scheme from Xcode onto the iPad (installs the app AND the plugin). Xcode must sign `com.outliermidi.Fourfold[.AU]` with the team in project.yml; if it complains about the team or bundle id, stop and report the message.
- 1.2 Home screen: the Canon icon shows and the four lanes read as four rows at 60 pt; at Spotlight / Settings sizes (29–40 pt) it still reads as staggered bars, not a smudge; 8x8 State's own icon is unchanged.
- 1.3 Launch it: the Fourfold page with the transport bar above it; rotate through all four orientations, nothing clipped.
- 1.7 FILES + BLUETOOTH MIDI (release hygiene, 2026-10-24): (a) Files app > On My iPad > Fourfold shows `Presets` (save one in the preset browser first) and `Reel exports` (export a pass range from the reel); (b) the antenna button in the transport bar opens Apple's Bluetooth MIDI screen, a Bluetooth MIDI controller pairs from it, and with the note source on MIDI IN it plays the lanes; (c) with the controller connected, background the app for a minute and play — if the connection drops, add the `bluetooth-central` background mode (not added yet); (d) the first TestFlight upload passes App Store Connect's privacy-manifest check and accepts the build number (run `sh Scripts/bump-build.sh` before each upload).
- 1.6 (OLDEST iPad you have — iPadOS 15 / 16 if possible) Minimum OS is now iOS 15.0 and has never run on it: install the app, then check (a) the standalone app launches and plays, (b) the AU loads in AUM and draws the whole page, (c) the animated parts (lane strips, arrows, pulse) hold frame rate, (d) the lane tab on a narrow lane reads "RHYTHM 5/…" instead of "RHY 5/16" on iOS 15 (known fallback), (e) nothing the audit flagged as iOS-version-dependent (SwiftUI layout / gesture differences) looks off. If it misbehaves, raise `deploymentTarget` for the Fourfold targets in `project.yml` back to 16.
- 1.5 VoiceOver (turn it on in Settings > Accessibility): in the riff grid, swiping through the 64 cells reads "Step 3, E♭3, off" and double-tap sets / clears that note (the grid used to be untouchable without a finger); the settings sheet's three tabs read "MIDI IN" / "MAIN OUT" / "CLOCK" (they all read "Settings" before) and the X reads "Close settings"; the preset browser's rows read "<NAME>, factory preset", with "Save preset" and "Close presets". Judge whether 64 swipes is usable or the grid needs a rotor / a shorter route — that is a design question the simulator cannot answer.
- 1.4 (iPad MINI only, or any view narrower than the base iPad) After the mini-legibility fix: TILT reads just "TILT … 0%" with the EARLY / LATE captions gone and nothing garbled; the MIX octave stepper shows "− 0 +" / "− +1 +" (portrait: no OCT caption; landscape: a small "OCT") and the number never turns into "…"; a lane tab with a long count reads "RHY 5/16". Simulator pictures looked right; the real glyph widths are the open question.

**2 · THE STANDALONE APP**
- 2.1 Launched stopped it plays NOTHING. PLAY starts from the top; STOP silences it with nothing stuck; BPM − / + / the slider change tempo with no jump.
- 2.2 In AUM (or a synth app) the sources **Fourfold All** and **Fourfold Out A–D** exist; route one to a synth: Out A carries the same notes as All; record a few bars somewhere and the notes sit exactly on the grid (the thing the simulator could not show).
- 2.3 Switch to another app while it plays: it keeps playing in the background.
- 2.4 MIDI IN: with the note source on MIDI IN, a keyboard (USB, Bluetooth or another app) plays into it; HOLD sustains after release, LATCH toggles notes in and out; no doubled notes (it must never hear its own output).
- 2.5 Change something audible (a lane, the key), force-quit, relaunch: the change is still there.
- 2.6 ABLETON LINK — **ON HOLD, Link is switched off until after release (2026-10-24); skip this line and the ABLETON LINK section below until `sh Scripts/link-switch.sh on`.** (2026-10-24 ferry) — see the dedicated section below for the full list; this needs Apple's multicast entitlement approved first (Paul's own step, not landable from a build).

**3 · THE PLUGIN IN AUM** (the first time the extension is ever loaded by a real host)
- 3.1 AUM lists **"Outlier MIDI: Fourfold"** as a MIDI processor, separate from "8x8 State"; adding it opens the REAL page (not a placeholder) at AUM's plugin window size; the AUM picker shows the Fourfold icon.
- 3.2 Play (MIDI-in, or the key / chords source): notes on Out A–D, All carries everything. Load a few of the 20 factory presets: each is heard at once.
- 3.3 AUM's transport start / stop: stop closes every note; the settings sheet's CLOCK tab KEEP PLAYING keeps going with the host stopped, STOP waits for the host.
- 3.4 Settings (gear): there is NO workbench link. Change a MAIN OUT channel while a note is held: no stranded note.
- 3.5 Lane lock (padlock, hold the big padlock 0.3 s to capture): edit a locked lane, it snaps back on its grid line. Dice: throw / tweak a roll and let it land.
- 3.6 Reel (tape icon between SWING and the gear): opens ABOVE the page; play a few passes, open one, CLOSE returns to live sound with nothing stuck; SAVE offers a share sheet and the files are named `Fourfold-*.mid`.
- 3.7 Mute or solo a lane while one of its notes is held: it ends cleanly.

**4 · 8x8 STATE STILL WORKS** (the Fourfold work edited its files and it has not been on the iPad since)
- 4.1 Still listed in AUM, separate from Fourfold, opens as before; play a preset, it sounds normal.
- 4.2 Open the Euclideous page from its header icon: the settings sheet still has the WORKBENCH link and it returns to the workbench.
- 4.3 Open the preset browser and the cell library; save and load one preset (those files were moved in Step 1).

If something fails: which step, what you saw, and for a crash the line Xcode prints. Don't try to fix it on the device.

### STACK, KIT and CHORDS: lit cells that didn't sound, chords that didn't light (2026-12-23, `fix/stack-and-chord-lights`)
- In AUM, playing, two STACK cells lit: press and hold one, and with the finger still down leave AUM (the app switcher, or a notification you open). Back in AUM both cells play again. The simulator proves it for the app being left; whether AUM takes a finger away in other ways too, only your iPad can say.
- The same, but close the plug-in's window in AUM with the finger still on the cell: both cells go on playing. Same for an iPadOS four- or five-finger gesture made while a cell is held.
- Two STACK cells lit with WHEN on REST only, then GAP on, then FIRST on: both sound in turn. Sessions that use these play their cells in a new order: say if one you like has changed for the worse.
- FIRST on, RHYTHM restarting every bar: one stack note at the start of each bar (it was silent).
- DRUM, a lane whose KIT counts HITS or PASSES, with the lane's own drum among the lit kit cells: that cell flashes on its turns.
- HARMONY, the chord grid: the four borrowed chords at the bottom light when set.

### 1.1.0 (17): TOUCH MARKS in a release build (2026-12-22)
- Settings, CLOCK: TOUCH MARKS reads OFF at first; ON shows a ring under each finger in the app and in AUM; OFF removes it at once. No SEQ tab.

### STACK LIGHTS (2027-01-01)
- STACK grid, two cells lit, one voice, riff playing: one cell flashes at a time, and where the riff passes over the other lit cell only its arrow moves there. On the RANKS tiles the same.

### STACK grid: a cell turned off goes dark at once (2026-12-22, `feature/gate-modes`)
- Playing, stack LONG at 200 % or more: tap a lit cell; it goes dark as the finger lifts, while the note may still be heard. Holding the STACK ribbon still lights the held rank.

### GATE / VELOCITY: a range dragged up from OFF (2026-12-22, `feature/gate-modes`)
- SHORT (then MIN) at the very bottom, LONG (MAX) half way: touch the band on either slider and drag up; both rise together, and leaving OFF feels right. Down moves LONG / MAX only.

### ABLETON LINK (2026-10-24 ferry — standalone Fourfold app only) — ON HOLD: switched OFF until after release; nothing here applies to the current build
- BLOCKED on Paul's own step first: real-device peer discovery needs Apple's `com.apple.developer.networking.multicast` entitlement, a RESTRICTED entitlement Apple must approve per App ID (developer.apple.com) — not something landable from a build. Builds and Simulator runs work without it; nothing below is checkable until it's granted.
- (2026-12-22: rewritten for the new behaviour. The same cases pass in the simulator against a second LinkKit instance in one process; these are what only two real apps can show. Use Ableton's LinkHut, which its test plan names, or Live / AUM.)
- Tap "Ableton Link" in the transport bar, switch Link on in Ableton's pane, allow the local network: the other app's "1 Link" notice appears in both, and the bar says Enabled.
- Opening Fourfold with Link already on, or switching it on, takes the other app's tempo and never changes it. A 120.5 shows as 120.5.
- PLAY while the other app plays: Fourfold waits for its next bar line and starts exactly on it. By ear, then recorded together: under 3 ms apart (the sound module Fourfold drives adds its own delay; if notes are late by a constant amount, that is the reading that decides whether an offset is needed).
- Change the tempo from either side while both play; then 20 and 999 from the other app: they stay in time.
- Start Stop Sync on in both: start and stop from either side, each lands on the bar; also with Fourfold in the background and stopped.
- Background: playing, or stopped with Start Stop Sync on, the other app still counts 1 app; stopped without it, 0, and 1 again on returning.
- With Link and Start Stop Sync both on, Fourfold holds its silent audio while stopped: check that YouTube and the like still sound clean beside it (the reason idle release exists).
- Headphones in and out while connected: still in time, no lost peer.
- Switch Link off while playing: Fourfold plays on without a jump, nothing stuck.

### GESTURE PREDICTABILITY (2026-10-24)
- LAUNCH the DEBUG build from Xcode into AUM first (`EuclideousSlider`'s tilt branch gained a new ephemeral `@State`; the EDITED chip overlay was removed — a changed leaf on the 1 MB main stack).
- TILT's live-drag feel: the thumb now starts at 0/centre every touch and RETURNS to 0 on release (no persistent −1…+1 readout any more) — the single part of this ferry Paul hasn't seen a concrete mock of. Confirm it reads as "a gesture that nudges the pattern" rather than "a broken/reset slider."
- TILT visibly reshaping an already HITS-edited (gap-filled) pattern, instead of being disabled/showing an EDITED chip — drag TILT on a lane whose HITS has been dragged away from its pure count and confirm the hits visibly bias toward one end.
- OFFSET's restored 1:1 whole-step drag feel (band-snapped again, no fractional creep) — confirm a drag tracks the finger exactly one step at a time, matching the pre-RHYTHM-POLISH feel Paul is asking to get back.
- HITS: dragging the count up and down should visibly keep existing hits in place (only the minimal add/remove), even on a lane that's never been hand-edited — confirm it doesn't "feel" like it still jumps.
- LANE LOCK: since HITS and TILT now share one representation (`customHits`), a lane locked then edited on EITHER control shows the dashed "differs from L" frame on BOTH the HITS and TILT tiles (the stored array alone can't say which gesture moved it) — confirm this doesn't read as a bug on-device; it's a disclosed, deliberate trade-off, not an oversight.
- Double-tap on HITS or TILT now reverts to pure Euclid (replacing the old TILT-only "EDITED chip" tap zone) — confirm the gesture is discoverable and feels like "reset," not accidental.
- Scope note: this ferry's fix lives ONLY in `AUExtension/` (MidiSpark/8x8 State's engine copy, which Euclideous's reserved row rides) — Fourfold's forked engine copy (`Fourfold/Engine`) was NOT touched and does not get this fix; port it there too if Fourfold should feel the same way.

### CHORDS GRID (2026-10-24 ferry — four tabs, borrowed/colour rows, playhead, pool strip)
- 18 rows at 16 columns: still comfortable to tap at the real card size (`EuclideousChordsPopupMetrics.labelW`/
  row heights are REASONED estimates, not measured — confirm the label column (36pt) actually fits "♭VII"/"ADD9"/
  "SUS4" without truncating, and that the title/steps-rate row heights (22/26) match what actually renders).
- The 6% column wash and the 3pt playhead bar: legible against both lit and unlit cells, moving cleanly in time
  with the engine (no visible lag against the audible chord change).
- The 22×12 chord-tab icon and the step count on a 20pt tab: legible at that size, and the icon's marks actually
  line up with which rows are lit on the real grid below it.
- Tapping a tab switches the chord progression AT ONCE, with no stuck or doubled notes at the switch instant —
  this is a deliberate simplification (Paul, 2026-10-24: manual-only switching, no queue-to-next-boundary), so
  an audible retrigger glitch right at the tap is accepted behaviour, not a bug; confirm it's not WORSE than that
  (e.g. no hang, no silence).
- The colour chords (7/9/6/ADD9/SUS2/SUS4) heard as named, through VOICING/SPREAD, on both diatonic and borrowed
  rows, in both a minor and a major KEY.
- The pool strip's "colour tone" dashed border (inferred as "any rank ≥ 4" — see the status log's judgment-call
  #4) actually lines up with the tones a colour added, not the plain triad.
- §7.3's column-hold preview (press a grid cell, the pool strip follows that column instead of the playing one):
  confirm the gesture doesn't fight the cell's own tap-to-set, and releases cleanly back to the playing column.

### LISTEN REBUILT (2026-10-23)
- LAUNCH the DEBUG build from Xcode into AUM first (`listenPausedOverlay`/the RHYTHM-tab rate-grid rewrite are new/changed leaves on the 1 MB main stack).
- The LISTEN tab's FOLLOW row chips, RHYTHM OWN/COPY/FILL row + its DELAY/FEEL/SPEED/DIRECTION panel, and PITCH OWN/SHADOW/ECHO/AVOID row + its INTERVAL/OCTAVE panel: legible and tappable at the real card width in all four lane colours; the panel's proportional shrink under pressure (down to its 30pt floor) actually looks acceptable rather than cramped.
- The paused-card overlay (link glyph, "X FOLLOWS LANE n", explanatory line, GO TO LISTEN / USE MY OWN) over a borrowed RHYTHM/RIFF/NOTES tab: legible over the 18%-dim content behind it, both buttons easy to hit, GO TO LISTEN actually switches tab and USE MY OWN actually restores control.
- The RHYTHM/RIFF/NOTES tab header's "← n" link glyph vs the normal count/glyph — reads clearly as "this is linked to another lane," not as a typo or a truncated number, at a narrow tab width.
- COPY vs FILL sounding correct by ear (FILL audibly plays the gaps, not the hits) at DELAY > 0, a non-zero FEEL, and each SPEED setting (¼ ½ 1 2 4), including PING-PONG DIRECTION against a source lane that's itself running BKW.
- ECHO sounding like a canon (the source's own line, played back in the source's own order) rather than a simple doubling — especially the handoff at a cycle boundary (does the last-completed cycle's tail audibly connect to the new cycle's head, or is there an audible gap/glitch?).
- AVOID dropping EVERY colliding pitch class (not just the lowest) when a chord is held — listen for a note that should have been muted but wasn't.
- VoiceOver: a RHYTHM/RIFF/NOTES tab reads "paused, following lane n" once (not duplicated); the LISTEN tab's mode buttons and SPEED/DIRECTION segments read their new labels correctly; the paused-card's two buttons are each individually reachable and actionable, not swallowed into one combined element.
- An OLD session (saved before this ferry) that used FOLLOW, WITH, GAPS, SHADOW, AVOID, DUCK, or ACCENT loads with the stated migration mapping and SOUNDS the same as before (bar FOLLOW's own multiplier/rate wording, and DUCK/ACCENT, which have no replacement and will sound different) — listen for anything that migrated silently wrong.

### FOURFOLD STEP 3 — the standalone app (2026-10-23)
- Install the `Fourfold` app. PLAY starts the page from the top; STOP silences it with nothing stuck; BPM − / + / slider changes tempo with no jump; the bar·beat readout follows. Launched stopped it plays NOTHING.
- Its MIDI outputs "Fourfold All / Out A–D" appear in another app (AUM, a synth app, a DAW) and the notes land ON the grid — record a few bars and look at the spacing; this is the one thing the simulator could not show (it reports packet timestamps as "now"). Compare Out A against All: same notes.
- MIDI IN: a keyboard (USB, Bluetooth or another app) plays into Fourfold with the source set to MIDI IN; HOLD / LATCH work; the app never feeds its own output back in.
- Background: with PLAY running, switch to another app / lock the screen — it keeps playing and sending MIDI (UIBackgroundModes audio). Another app's audio is not ducked or stopped.
- Interruptions: a phone call / Siri / unplugging headphones — the app recovers by itself and the bar position carries on rather than jumping.
- Quit and relaunch: the lanes, riffs, FX, key — your session — come back; the tempo too.
- Settings (gear) → CLOCK: no "WHEN THE HOST STOPS" row (only STRIKE PULSE).
- The extension still works in AUM as before (the app and the extension are separate; the app does not touch AUM's).

### FOURFOLD STEP 2 — the page in the extension (2026-10-23)
- LAUNCH the DEBUG build from Xcode into AUM FIRST (the root view's frames were measured, not run on the iPad: `pageView` 214 → 9.7 KB, `slowPoll` 36.9 KB; the old 1 MB-stack crash was on a Debug launch).
- "Outlier MIDI: Fourfold" in AUM opens the real page (not the placeholder), in AUM's plugin window size; edit a lane, play: notes on the routed Out A–D ports (All carries everything); the 20 factory presets load AND are heard at once (`publish()` after load).
- Settings sheet (gear): the footer has NO WORKBENCH link; 8x8 State's Fourfold settings sheet still has it and still returns to the workbench.
- REEL: tap the tape icon → the browser opens above the page (landscape; portrait shows the rotate prompt), passes appear after a few bars of the host playing, tap a pass to hear it, SAVE opens the share sheet over the browser (the sheet is now presented by the browser itself, not by a hidden workbench view — check it appears), CLOSE resumes live.
- Undo / redo, lane LOCK, SOLO, RANDOM, the key pop-up, SWING, the output rings: all copied code — exercise each once.
- The pulse level starts at FULL (a new storage key), and the settings sheet's STRIKE PULSE row still changes it.

### FOURFOLD STEP 1 — targets (2026-10-23)
- Install the `Fourfold` scheme from Xcode: AUM lists "Outlier MIDI: Fourfold" as a MIDI processor (separately from "8x8 State"), it opens to the placeholder, and its MIDI outputs are named All / Out A–D. 8x8 State must still be listed and unchanged.

### FOURFOLD REEL LINK (2026-10-23)
- LAUNCH the DEBUG build from Xcode into AUM first (`headerUtilities` gained a child; `Scripts/debug-frame-sizes.py` against the FX-ferry build: its closure 3264 → 3344 B (+80 B) with the reel button as its own `AnyView` leaf (inline it was +624 B); the icon's own TimelineView body closure is 2.8 KB at render — the 1 MB stack only really answers on the iPad).
- The tape icon sits between SWING and the gear; it reads dim when stopped and RED, breathing, with a pulsing dot while the host plays (and stays still under Reduce Motion). Tapping it opens the pass browser ABOVE the Fourfold page (not behind it), landscape.
- Header at your iPad's real width: still ONE row at 1190; check any narrower window (below a 1134-wide view the header goes to two rows — an iPad mini 6 at full width is 0.86 pt short).
- Play a Fourfold session in AUM for a few passes, open REEL: passes are filed; tap one — it replays Fourfold's output (the live output is replaced while browsing); the roll's A–D bands match the lanes' MAIN OUT routing; CLOSE returns to the page and the live output resumes with nothing stuck.
- The DOWNBEAT: a pass that starts on a hit shows that hit at the START of its own roll (it used to sit at the end of the previous pass's roll). Export a two-pass range and open it in a DAW — no doubled note-on at the first beat, no orphan note-off.
- SAVE → share sheet appears over Fourfold (anchor is the workbench header's hidden view under the page); the lane (A–D) selection exports only those outputs.
- The sidebar line `1 PASS = n BEATS` matches your clock (8 steps of the 8×8 step rate — Fourfold's lanes have their own rates, so a pass is a slice of time, not a lap); RESTORE SETUP is absent; the wording says "output".
- Portrait: the browser shows ROTATE TO LANDSCAPE (as the 8×8 always did) — say if you want a portrait layout.
- A very busy Fourfold session (four lanes at 1/32, chords, RATCH 3–4): does a pass keep its tail? (past ≈ 8k events a pass drops the end).

### FX REVIEW FIXES (2026-10-23)
- LAUNCH the DEBUG build from Xcode into AUM first (`EuclideousFXPanel.strip` gained a RATCH branch with a stepper; the lane buttons' modifiers changed).
- RATCH at fast steps: a 1/32 lane with RATCH 4 at 1024 / 2048 buffers plays all four strikes, evenly spaced, every time; a 1/16 lane at 160+ BPM too — listen for dropouts that used to be there.
- RATCH on a default session (scene step 1/2): a 1/16 lane with RATCH 3 / 4 plays 3 / 4 strikes (it played 2); a 1/16T or 1/32 lane ratchets (it did not).
- RATCH SHAPE: ACCENT / FADE / RAMP read as a roll with a shape, not as noise; RAMP into the next step feels like a crescendo, FADE like a decay; the numbers (65 %, 45 %) are a first guess.
- Four lanes on one output with RATCH 4 at 1/16 — no missing notes (they lost a quarter before).
- NOTE row with a melody restart: the LANES roll's bars match what plays (a melody [2] returns the ladder with the riff); a melody [1] lane's NOTE row climbs a rung per lap.
- The FX tab for a lane whose riff is off or that SHADOWs: its lane buttons and rail dots read as dimmed, and a VoiceOver swipe on a VEL / CC cell moves 4.

### FLOORS ferry (2026-10-23)
- RIFF tab on a small/windowed AUM panel: the WALK strip actually disappearing (not just shrinking) when the direction row would otherwise be under 32pt, and the direction row's chevron/"Invert melody" buttons at their real, now-variable height.
- RHYTHM tab: TILT's/OFFSET's "EARLY"/"LATE" end-labels dropping cleanly (no half-clipped text) below the new 28pt threshold, slider still fully usable without them.
- MIX tab at a cramped panel size: the OCT stepper and OUT row visibly shrinking together (18pt/14pt) rather than the pad alone looking squeezed; "OCT +1" still legible at the compact stepper height.
- Riff grid panel at a cramped box: the tab row (RIFF 1-4 selector) at its 14pt compact height — tap targets and the mini pattern icon still legible/hittable; the note-label column at its 20pt compact width — note names ("A♭3" etc.) not visibly colliding with the grid.
- FX tab at a cramped panel: the hint row actually disappearing (not just truncating) once the six rows would otherwise hit their hard 24pt clamp; confirm the panel no longer visibly overflows its own bottom edge in the case that used to.
- All five: confirm none of the new compact-floor NUMBERS (my own picks, chosen smaller than the existing floor so they bite only in genuinely cramped cases) look wrong on a real iPad at the sizes they're meant for — easy to retune once seen.

### CLARITY PASS (2026-10-23)
- LAUNCH the DEBUG build from Xcode into AUM first (the lane tab row and the MIX tab were rebuilt; the DEBUG frames were compared against the previous build and the strip's draw closure is +16 bytes, `mixCell` −1.6 KB); the RHYTHM tab row and the MIX tab must come up on all four lanes.
- Beat shading reads as countable blocks without looking busy at 8, 12 and 16 steps and under a triplet (groups of 3): #41454F / #30333A rests on the card ground, a 0-hit lane still showing every step.
- Hit columns at 42 % / 30 % in all four lane colours: clearly hits, clearly lane, and the chips still read on them (computed: the white chip stays ≥ 2.8:1 and ΔE ≥ 38 from the lane column).
- The current chip vs a 42 % lane column (spec 1.4): no border was added; the worst case is the red lane, group A, at the chip's top (2.79:1) — if it is not distinct enough on the iPad add the 1 pt #F2F4F7 inner border to the current chip only.
- The 9 pt glyphs: square vs bar distinguishable at a glance beside the label; the 40 % off state reads as off, not broken; LISTEN's circle in the source lane's colour (and the four-colour circle for AVOID + ANY).
- "RHYTHM n/m" at real tab widths — it truncates the count, not the label, on a narrow tab or a locked lane.
- MIX lane panels (6 % tint, 35 % border) group the pads without adding clutter; the panels' 2×2 positions match the lane cards.
- "VEL 100" / "90%" and the pad labels legible over the pad fill in all four lane colours; the label and the puck/extension lines crossing when VEL is high and GATE mid (label top-left, puck near it).
- An OFF pad: the dashed outline, "OFF", the label and glyph (outline) legible; a tap does nothing; its stepper at 50 % still edits.
- Solo a lane: the other lanes' whole MIX panels (tint, border, pads, steppers, OUT row) dim once to 42 %; and "OCT +1" with the 21 pt buttons at the real width.
- A FOLLOW lane: its RHYTHM tab shows the PARTNER's hits/steps (and its strip shades in the partner's division), not its own sliders' numbers; a WITH / GAPS lane still shows its own.
- Switch a layer off right after it struck (a riff or notes pad mid-pattern): the OFF pad must show no ripple / flash / knob afterwards.
- VoiceOver on the lane tab row and the MIX panels (never exercised): each tab reads its §4.1 sentence and a double-tap switches tab; the panels read lane by lane (riff pad, notes pad, OUT row); an OFF pad reads "Lane N riff, off" and offers no adjust.
- "RHYTHM 10/16" … "16/16" (87.6 pt vs an 87.2 pt tab) truncates its last digit landscape; a locked lane truncates earlier. Look for whether that reads acceptably.

### RESTART TILES (2026-10-22)
- LAUNCH the DEBUG build from Xcode into AUM first (new leaves `restartEditorStrip`, `restartTileLayer`, 2.8–3.3 KB each on the 1 MB main stack); the RHYTHM tab and the restart editor must come up on all four lanes.
- Repeat strikes on one MELODY cell read as "the same note again", not as noise, with four lanes running (EVERY 2, ADV STEP, REPEAT on rest).
- Clear and refill reads cleanly at the walk's wrap (the first cell lighting in the same frame the others clear), including at a melody restart.
- Ghost cells (the dashed notes this walk cycle won't reach) legible at 6 pt in all four lane colours; the track's eight cells at 160.75 pt.
- The restart editor's live strips at real size: sweep and track under each chain row, following a tapped link / + / FREE at once; no timeline, "BAR 1–16" or hint line left.
- Dashed rests restored on the lane strip in all four lane colours (a rest column present beside the 24 %-fill hit columns, never a dot), at OFFSET 0 and with a fractional OFFSET.

### RANDOM MODE animation/timing review (2026-10-24)
- STRIKE FEEDBACK (new): with a lane playing in random mode, each picture flashes on a hit — the RHYTHM picture's playhead ring gets a lane-colour halo + a thicker ring, the RIFF picture's walk path brightens/thickens, the NOTES picture's lit keys glow — all velocity-scaled and fading on the SAME PULSE curve as the rest of the page. Confirm it reads as "a hit sounded," is in time with what's heard (at 64 and 1024 buffers), and isn't distractingly busy on a dense pattern; also confirm the glows fade out over ~1.5 s after STOP rather than freezing or vanishing instantly.
- THE WAITING BORDER MARCHES (changed): after THROW or TWEAK (while it's queued to land), that button's dashed border now scrolls ("marching ants") at the same rate as the dice's own ring, instead of sitting static — confirm the two read as the same "pending" signal and the motion isn't jittery at the button's small size.
- THE HOLD NOW HAS A 0.3 s THRESHOLD (changed): hearing the original by holding the picture now requires holding ~0.3 s (matching the output rings / SOLO / lock-capture), not a bare touch-down — confirm it feels deliberate (a quick tap on the picture does nothing), the switch to the original is crisp once it fires, and releasing returns to the new one cleanly with nothing stuck.

### RHYTHM POLISH (2026-10-22)
- LAUNCH the DEBUG build from Xcode into AUM first (the 1 MB main-thread stack: the slider body closure grew ~0.9 KB, four new leaves of 1.3–3.5 KB); the RHYTHM tab must come up on all four lanes.
- The 36 pt HITS number and its clamp, in all four lane colours: centred on the filled part, the "OF n" caption legible in the pale lane colour, 0 hits fully inside the tile (block at y 51–99 of 124), FOLLOW lane (42 %) still reads.
- OFFSET and TILT at 38.67 tall: the drag feel, the 0.08-step and 3 % detents (do they feel like a magnet or a snag?), and EARLY / LATE fitting under the "TILT" label and the value (the line boxes overlap 4.3 pt, the ink should not touch).
- FLIP HITS legible at 8 pt in a 38.8 pt button, on and off; the direction row's four buttons even.
- The sweep: smooth at 60 and 120 Hz, the hard drop at the restart reading clearly, and not noisy with four lanes running; the border/fill of a set vs FREE tile.
- The rhythm ghosts (dashed) and the melody ticks legible at 6 pt; a 3-link chain's label truncating to "MELODY RE…" reads acceptably.
- A fractional OFFSET sounding as a clean shift (5 → 5.25: every hit a quarter of a step later), including under BKW (earlier) and PING-PONG, and the hit that wraps to the start of its pass; TILT unrounded (drag through a few %) with no zipper noise, and a locked lane snapping a fractional offset back.
### RIFF tab labels + ADVANCE EVERY cap (2026-10-22)
- The WALK strip's readout line reads cleanly without "LINES UP EVERY n PASSES" — confirm it doesn't now look like something's missing where that text used to anchor the line.
- EVERY pips (one dot per hit/step) at 8 don't look cramped or run together at a narrow card's column width (they're 2pt circles, 1pt apart — 8 of them is noticeably more than the old max of 4).
- "Invert melody" at 10pt actually fits (or truncates acceptably) at the riff tab's real card width, now that the direction row is 4-way split instead of 5-way.
- The three chevron buttons ("<"/"><"/">") on the riff tab read clearly as directions without the word labels, matching how the RHYTHM tab's own chevrons already read.
- EVERY 5-8 sounds correct in AUM (no stuck notes, no doubled/dropped hits) — these values were reachable before only via a corrupt/out-of-range stored document; now they're a normal, UI-reachable setting.

### RANDOM MODE lane-box buttons (2026-10-22)
- The dice's marching-ants dashed ring reads as "this is on" without being distracting at the header's small scale, in both header layouts (A/B/C).
- The new PLAY/SOLO row on a picture-mode card looks and behaves exactly like normal mode's — tapping PLAY actually starts/stops that lane while rolling, tapping SOLO latches/holds exactly as it does outside random mode, and the row doesn't visually collide with the RHYTHM/RIFF/NOTES selector just below it.
- The picture's own height (now 50pt shorter) still fits each of the three pictures comfortably at the card's real frame.
- With the riff grid and MIX/LANES/FX fully interactive during random mode now, confirm nothing about editing them while a roll is queued or held causes a visual/audio glitch (this was never exercised before, since those panels used to be blocked).
- The riff grid's new "RANDOM" badge + border reads clearly without obscuring the grid's own labels/arrows, in all four lane colours' arrows underneath it.
- Confirm tapping the riff grid or MIX/LANES/FX no longer accidentally finishes random mode (it shouldn't — only the dice does now) and that nothing on those panels now misinterprets input while a hold/landing is active.

### LANE LOCK (2026-10-21/22)
- (review 2026-10-22) The comet bar's dashed outline (drawn round the bar only, radius 8) reads clearly beside the SOLO button and doesn't clip at the card's top edge; with VoiceOver on, each outlined control (incl. direction, INV, rate cells, riff card, notes keys) ends its value with "will snap back"; with SWING above 0 on a quarter-note page step, a BEAT-grid snap at an odd beat may land a swing-width off the line (known limit).
- LAUNCH the DEBUG build from Xcode into AUM first (the 1 MB main-thread stack; the page must come up), open lock mode with the padlock, then tap off the cards to finish: the finish never presses something underneath.
- Snaps on the bar line sound clean in AUM at 64 and 1024 buffers — no doubled or dropped hit, no stuck notes — including the hit ON the downbeat after the line (the fill: lock a lane on 4 BARS, push HITS up and flip REV in bar 4, hear it return on bar 5's downbeat).
- The BEAT grid's momentary buttons feel immediate (hold REV: reversed while the finger is down, back on the first beat after the lift); drags (OFFSET, HITS) move while dragging and snap back cleanly on the beat after the lift.
- Snapping on a 2- or 4-bar line reads as "on the phrase"; the badge's count-in (a number of bars, then dots per beat in the last bar) is easy to follow by eye.
- The badge's countdown and the dashed outlines read as "this will come back" without hiding values, in all four lane colours.
- The tab row with the badge: tab labels still read, and the 34 pt badge (44 pt touch target) is comfortable to tap (unlock) and hold (lock what's playing, at 300 ms).
- The lock card reads at a glance at ≈381 × 319 and ≈387 × 320 (summary rows, the SNAP BACK selector, the tick strip).
- The header with the padlock: BRAND is 52 pt wider — the output rings now sit flush against it, right of the lane gutter (see pending-tasks) — and the header ladder (A / B / C) still fits at AUM's real window sizes.
- Undo never moves a locked lane; save and reload brings the locks and their states back; a locked lane saved while deviated reopens at its locked state.
- The stopped page: editing a locked lane with the transport stopped puts it straight back on release.
### LANE STRIP readability (2026-10-22)
- Hits countable at a glance at 16 and 8 steps in all four lane colours (24% fill, 70% border, floor bar).
- The 2 pt rest dot reads as "rest, present" without competing with the hits.
- The riff contour still reads as the melody with ranks 2 pt apart.
- The current chip separates from its lane-tinted column in all four lane colours.
- The playhead band at 14% still reads as "now" over lane-tinted hit columns; tune its fill and edge alphas if not.
- A 42%-dimmed strip reads as greyed out, distinct from a live lane, in all four lane colours.
- Whether any real layout puts a column under 6 pt wide (the floor bar's full-width fallback) — not confirmed either way during source mapping, only on device.

### RANDOM MODE (2026-10-21)
- Landings sound clean — no doubled or dropped hit — in AUM at 64 and 1024 buffers; also judge whether the ~150 ms safety margin before a bar/beat line feels too eager or too laggy.
- The hold's switch on the beat feels immediate enough to compare by ear (touch-down → original, release → current).
- The three pictures (RHYTHM circle, RIFF path, NOTES pattern) read at a glance at a lane card's real frame (≈381×319 landscape, ≈387×320 portrait).
- The THROW/TWEAK/BACK/KEEP buttons (two-up and four-up) are comfortable to hit at their real card width.
- `die.face.4` actually renders (SF Symbols availability unverified at this deployment target — no compile-time signal either way if it's missing).
- The simplified §7.3 return highlight (a ring fade + "KEPT · UNDO TO GO BACK" tag, not the full per-control glow the spec also names) reads as "these moved" without hiding the values.
- Tapping off the lane cards (header, margins, gutters, the dimmed riff/bottom panels) reliably finishes and never also presses something underneath.
- The riff panel + bottom-right panel's dim wash (rgba(12,14,18,0.62)) reads as "inert" without looking broken, in all four lane colours' pictures on top of it.

### RANDOM MODE adversarial-review fixes (2026-10-22)
- The RHYTHM picture's new live playhead ring (a FREE-pattern-phase approximation — it ignores restart chains) tracks believably against what's actually heard, at 64 and 1024 buffers.
- The NOTES picture's new 3-state dot (sounds / CHANCE-dropped at 35% / never-in-pattern at 4pt) reads as three states, not two, in all four lane colours; the ROLL/RUN dot spreading (3pt/6pt per strike place) doesn't look like visual noise at 8 ranks.
- The new §3.4 hint row ("HOLD THE PICTURE TO HEAR THE ORIGINAL" / "PLAYING THE ORIGINAL · LET GO FOR THE NEW ONE") is legible at 7.5pt beside the caption above it, and the two never collide.
- The selector pill now spanning the full row width (instead of shrinking to its content) still looks balanced at the card's real width, not stretched.
- VoiceOver: the picture's spoken label (per tab) and the "Play the original"/"Play the new one" custom actions actually surface in the rotor and behave like the touch hold (switches on activation, not after a delay).
- The §6.8 external-write-decides-the-roll path (host automation/MIDI learn touching a field mid-roll) — no real device trigger exists yet for these specific fields, so this is logic-only verified; flag if a future ferry adds host automation to RHYTHM/RIFF/NOTES fields and this needs a real exercise.

### Restart tiles — labels and flash (2026-10-21)
- The RHYTHM tab's two tiles read "RHYTHM RESTART" / "MELODY RESTART" and are legible at 8 pt; on a narrow card they fall back to "RHYTHM" / "MELODY".
- The flash reads as "stylish" and in time: each tile flashes on the chain restarts you set and — on FREE — at the pattern's natural restart (RHYTHM: every pass; MELODY: the riff coming back to its first step, which is NOT every pass), in all four lane colours; the sweep, the rim glow and the spinning ↻ don't feel busy at fast rates (1/16 passes every ~1 s).
- It stops when the lane stops or the transport does, honours PULSE OFF / SUBTLE and Reduce Motion, and the tiles still open the restart editor on a tap.

### Lane SOLO (2026-10-21)
- LAUNCH the DEBUG build from Xcode into AUM first (the 1 MB main-thread stack; the page must come up), then: 300 ms tap versus hold on the SOLO button feels right, and solo engages on touch-down with no lag (the snapshot path: one run-loop turn + the next window — judge the hold).
- "SOLO" legible at 44 × 44 in all four lane colours; the latched (lane colour) and held (#DFE3EA) looks read as different; the OFF border shows.
- A whole card at 42 % reads as "greyed out", not "disabled" or "broken", in all four lane colours — and the SOLO button beside it reads as the way back in.
- Two-handed play: holding two SOLO buttons at once in AUM, and a latched lane plus a held one.
- Solo in and out mid-phrase sounds clean: no clicks, no stuck notes (legato / TIE / ratchet lanes especially), lanes back in time.
- The 0.15 s ease: the card, MIX, LANES, riff arrows / rails, FX dots and ring quarters all ease (and the existing LANES-mute dims now do too); a quarter of a ring and a shared riff cell's blend snap by design.
- Preset load: a factory preset clears solo; a user preset saved while a lane was latched restores it (decide if that is wanted).

### RHYTHM tab fixes — restart-engine edges, STEPS, layout fallbacks, accessibility (2026-10-21 ferry)
- The restart editor below 192pt: it should keep drawing (chain rows + editor), losing only the
  timeline under 156pt and the hint line under 128pt too, instead of refusing to render at all.
  Check all three bands in both orientations on a small split-screen AUM window.
- OUT button (MIX), restart-editor close ×, steps-picker close × — the widened touch targets (24pt
  tall now, drawn size unchanged) should feel easier to hit without any false taps on the OCT
  stepper directly below OUT.
- VoiceOver: the restart editor's close button now reads "Close restarts"; a STEPS swipe (±1) should
  record its OWN undo step — two swipes then two undos should land back where you started, one step
  at a time, not jump back two steps on the first undo.
- An AUTO-lane ramp that changes STEPS, then a manual HITS/OFFSET edit afterward: the edit should
  land on the fresh default pattern, not resurface whatever HITS/OFFSET was asked for before the
  ramp (this was the stale-request-field bug; fixed, but only test-covered, never heard).

### DEBUG-build launch (2026-10-21)
- Run the DEBUG build from Xcode into AUM and open the page: it must come up (the 2026-10-21 DYNAMICS ferry crashed it at launch — `Thread stack size exceeded`, fixed by `fix/dynamics-stack-depth`). Then open the RHYTHM tab on each of the four lanes (the right half is two rows again, OFFSET and TILT — both must drag as before) and switch RHYTHM → RIFF → RHYTHM: none may crash. This is the ONLY check the stack fix has had (frame sizes were measured off the binary, the page was not run).

### Riff grid — only a running lane has an arrow (2026-10-21)
- Switch a lane's PLAY off while the others run: its arrow leaves the grid and its rail shows only the played columns; switch it back on: no arrow until its first hit lands, then it follows.
- Take a lane to 0 HITS: same. Stop the transport: every arrow goes (as before); start: arrows appear lane by lane at each lane's first hit.
- The RIFF tab's thumbnail: no highlighted current column and no "now on step" while its lane is stopped (the WALK strip's ring already behaved so).
- A lane muted by the LANES grid still shows its arrow, dimmed to 42%.

### Lane strip — the riff contour over the notes keys, in place of the comet (2026-10-21 ferry — §11)
- The riff contour reads as the riff's melody at 8 and 16 steps (ranks ≈ 2.6 pt apart; columns at 16 steps are 11.2 / 13.6 / 17.1 wide on a 10.2" / 11" / 12.9" iPad landscape, so chips are 7 / 10 / 13 wide and carry a label from ≈ 345 pt cards up; key labels begin at 12 steps, and "G3+2" truncates to "G3…" at ≈ 16 pt).
- Chip labels at 7 pt on the light chip and on the lane gradient (current chip), in all four lane colours; the chip is #DCDCDD and the cell #28292D (the riff grid's real composites), not the ferry's #DFE3EA / #24262C.
- Key labels at 7 pt and the 2 pt bar at 14 pt tall; the CHANCE ring reads as "may skip"; the key glow (clipped at the strip's bottom edge) and the chip glow (clipped at rank 8's top edge).
- The playhead band reads as "now" without the comet, glides smoothly over the 7 pt group gaps, and slides off the end cleanly; 60 fps while a lane runs — watch the iPad with four strips + the riff overlay (the per-frame work is pure and tiny, the Canvas text/shadow draw cost is unmeasured).
- The strip's key and the NOTES tab's key feel like ONE event (the tab key's shadow radius is 10, the strip's 5 — the codebase's half-a-CSS-blur convention; say if the strip should match the tab).
- Velocity still reads without the level mark (chip glow/dip and key ring/glow strength).
- The current chip follows the arrow on the riff grid, including TIE's stay-put and REPEAT's hollow chip; ADVANCE EVERY 2-4: the chip numbers now agree with the engine (they did not before this ferry).
- A PING-PONG lane: the strip flips to the way-back chips and keys when the playhead turns at the end (the up sweep and the way back read different notes); the current chip follows the arrow on both.
- A SHADOW lane: no chips, the partner-colour band over the key row; a FOLLOW lane: no partner-coloured cells any more (the count box's dot still says who it follows), the playhead runs at the partner's rate.
- Mute a lane on the LANES grid: the whole strip dims to 42% and nothing strikes; PULSE OFF and Reduce Motion as §4.5 says; VoiceOver reads the strip as one element ("Lane 1 step strip").

### NOTES tab rebuilt — keys, WHEN, PLAY AS, CHANCE, RECEIVED; FILL leaves ON REST (2026-10-20 ferry — §15)
- The 27.85pt keys at real size: labels, the 3pt bar, the hollow bar, the 8.5pt place numbers and the riff dot, in all four lane colours, on received and copy keys; TOP 2's lower-note-plus-"+" label (it keeps its PAIR) and its "2–3" place number.
- The PLAY AS button's 19.6 × 30 preview columns and the picker's 47pt previews: legible, with RUN's split bars and ROLL's offsets readable.
- The picker's cells (106 × 85 and 79 × 85) and its 30 × 18 close button are comfortable to hit; the picker closes on a tab switch.
- The pips on 8- and 16-step lanes, and the grey footers with the riff off (WHEN one-sided); a rest hit where the notes strike flashes solid.
- ROLL's 25ms spacing sounds like a strum, and RUN sounds like a quick figure, at slow and fast tempos (and at a large host buffer — a note inside the current window is struck directly).
- CYCLE, BOUNCE, SPLIT and BUILD follow the lit order and restart cleanly at a melody restart.
- RECEIVED: lit ranks join in as the held chord grows (the hollow bars fill in).
- A tied rest with RESTS on sounds like the notes striking under a held riff note (and never re-strikes the held pitch).
- The 42% dim while the notes are off (right of the strip only).
- An old session with the riff on and ON REST SKIP/TIE loads PLAYS-only (sounds as before); one on FILL loads SKIP with PLAYS+RESTS (sounds as before). Check one of each by ear.
- With nothing held every key shows an en dash and the copy look (the ferry said rank numbers; kept the grid's own look).
- VoiceOver reads and operates every control, the picker included.

### FX GATE row: legato removed; LISTEN SHADOW/AVOID follow the partner's real walk (2026-10-20)
- FX GATE row: the top cell reads 95 (it was 100 / "LEG"); the strip says only "REPLACES THE LANE'S GATE"; a repeated pitch under a GATE cell re-strikes. A session saved with a GATE 100 cell loads it as 95.
- LISTEN: give a lane EVERY 2 (or a MELODY restart chain, or a RHYTHM chain that cuts a pass short), put a second lane on FOLLOW + SHADOW (unison) of it — the second lane now sounds the same notes as the first, hit for hit
  (it used to follow a different column). AVOID/MUTE of such a partner mutes the colliding hits.

### Header: output rings at 75%, HOLD/LATCH buttons (2026-10-20)
- The four MAIN OUT rings' actual on-screen size at 0.75× — the `.scaleEffect`+reclaiming-`.frame` technique
  (same idiom as the Settings Sheet's existing 0.8× mini rings) is untested on a real render; confirm the ring,
  its tap target, and the flare/pulse animations all still read cleanly at the smaller size, in both the full
  and compact header layouts.
- HOLD/LATCH chips beside the key pill: legible at 48/54pt wide, selected-state fill reads clearly, dim to ~40%
  and stop responding to taps the moment the source control leaves MIDI IN (tap CHORDS/KEY while one is
  engaged — does it visibly go inert, not just silently no-op?).
- HOLD against real MIDI input: play a chord, release every key — does the engine actually keep sounding the
  last chord (not just pass the off-device unit tests)? Then play something new — does it cleanly replace,
  with no overlap/double-sounding of the old chord's notes?
- LATCH against real MIDI input: tap a note on, release it (it should keep sounding), tap the SAME note again
  (it should stop) — does the toggle feel immediate, or is there audible lag from the render-tick granularity?
- Switching HOLD ⇄ LATCH ⇄ off mid-performance: any audible glitch/double-note from the reset, or clean?
- Undo/redo (↶/↷) across a HOLD/LATCH change — does it restore the prior mode cleanly, including the sounding
  state?

### Riff panel — arrows, rails, compact tabs (2026-10-19 ferry — §12)
- The 31 × 17 arrows and their numbers in all four lane colours and in every blend (2 / 3 / 4 lanes), on the light note cells — the single-lane fill is the comet tile's 95 → 55% alpha, so its bottom reads paler (one constant if you want the mock's × 0.86).
- Hollow dashed on-rest arrows on the dark rest cells (SKIP, FILL and REPEAT all draw them; TIE keeps the solid arrow on the tied note).
- The 8pt rails, their chevrons (› ‹ •) and the 8.5pt numbers, landscape and portrait; the current segment's glow.
- The 21.7 × 12.8 tab icon, filled and empty, and the 5 × 6 triangle on the active tab (it did not exist in the restored row — check it reads as "playing").
- 25pt rows still comfortable to tap and paint (24.4 / 24.7 if the page really is 9pt short).
- The flare and its 1.06 scale: in time with the lane's comet bar, not jumpy at fast rates; a lane routed to no enabled MAIN OUT never flares (no strike event).
- A blend reads as two lanes, not a fifth colour (blue into amber for 2·3).
- The arrow now JUMPS to the latest hit's cell (the tag's flight and flip are gone) — does PEND/PING read as turning at each end without the flip?
- VoiceOver: a cell with an arrow reads "Step 3, E♭, lane 1 heading right"; each rail reads as one element ("Lane 1: plays columns 1 and 3 to 8, on 4, heading right").

### Page layout — six equal boxes (2026-10-19 ferry)
- Both orientations in AUM on the 11-inch iPad Pro: six equal boxes (landscape 3 × 2, portrait 2 × 3), 8pt apart, 16pt margins, nothing clipped, the header's gear visible in portrait, MIX | LANES | FX all showing.
- THE 885 CHECK: run a DEBUG build from Xcode in portrait and read the console — `EUCLIDEOUS root view size` (AUVC) and `EUCLIDEOUS page size … box …` (page) should both say ≈814 wide. If the root says 885 the cause is above DiagView (AUM's container), not the ZStack — say so and the fix moves.
- THE 9PT BOTTOM (Paul's ruling 2026-10-19): run a DEBUG build and read `EUCLIDEOUS root view size … safeAreaInsets …` and `EUCLIDEOUS page size … bottomInset …`. If the root's bottom inset is ≈ 9 the page now lays out on the full height with a 16pt margin (boxes 319 / 319.67, ending 16 above the bottom); an inset of 20 would give a 20 margin. If the inset is 0, the 9pt is something else — send me the lines.
- MIX in portrait: all eight pads, the OCT steppers and the four OUT rows; pads ≈ 87 × 82 (landscape) and 89 × 82 (portrait), OUT buttons ≈ 42 wide, comfortable to use; the VEL strip reads "VEL".
- Riff cells ≈ 38 × 30 comfortable to tap and paint, with the walk-tag markers still legible (their glyph scales to ≈0.89× at this width).
- LANES cells ≈ 18 wide comfortable to tap and drag-paint; blocks ≈ 55 tall.
- FX in portrait: columns sit exactly under the riff grid's (same width, same offset); the strip's descriptions and the hint row truncate (a few letters) but stay readable; rows ≈ 32 tall.
- Rotate the iPad / resize AUM's plugin window: the page re-lays at once, nothing clipped.
- Any other size you can try (an iPad mini, a windowed AUM panel): note which floors the DEBUG `page size` line lists.

### Legato removed from a lane's gate (2026-10-19)
- The MIX pad's gate axis stops at 99% (far right) and its strip never says LEGATO; every hit re-strikes, including a repeated pitch. A session saved with a lane at 100% loads at 99%.
- Nothing else about the pad changed: puck, ticks, double-tap reset (90%), the VoiceOver "longer gate" step (now stops at 99%).

### CHORDS source — hits on a chord change (2026-10-19 fix)
- With the CHORDS source and a chord that changes on the bar line, a lane with a hit ON the bar line plays the NEW chord's note there (it used to play the old chord's, or — on a
  GATE-100 lane — nothing). Re-check the yellow-lane video setup: step 5 should now sound the new chord's root; step 3 stays silent under GATE 100 (same pitch, held).

### RIFF tab rebuilt / WALK strip (2026-10-19 ferry — §13)
- The WALK strip at real size: 13.4pt slots with their numbers, dashes, EVERY pips, ring and 42% dims, in all four lane colours.
- The readout's longest kind ("LINES UP EVERY 1312 PASSES · 4 NEVER PLAY") shortens as §3.2 says and stays legible, in landscape and portrait.
- The 5.6pt mini-grid cells and their 32% dims on all four lane colours.
- The 45.7 × 40 direction buttons and the 76 × 38 EVERY stepper are comfortable to hit.
- The header row and tab row hold still when switching between RHYTHM and RIFF (the real contentAreaH-derived row-A height is 76pt, not the ferry's own assumed 82 — confirm this doesn't read as a visible height jump against RHYTHM's own zones).
- EVERY 2-4 sounds like the riff holding each note for 2-4 hits (or steps), and a melody restart regroups cleanly.
- REPEAT sounds like the riff's previous note again, and at GATE 100% like one held note.
- The strip's ring keeps pace with the riff, and agrees with the riff-grid marker under ADV HIT.
- A long PING tie (test 6: 56 hits at EVERY 4) holds as one note.
- The TIE lookahead's wider bound (P × EVERY, up to 64 hits, vs the old ≤8/4-laps) doesn't audibly change any of the 20 factory presets beyond what the golden diff already predicts.

### RHYTHM tab rebuilt / restart chains (2026-10-19 ferry — §16)
- The STEPS stepper: the 81 × 36 +/− buttons, and tap versus drag on the value box at 12pt per step.
- The picker's 4.6 × 6 preview bars at real size, in all four lane colours.
- Restart tiles: the 8pt name and unit, and a four-link chain without its unit.
- Restart editor: the 49 × 38 link buttons, the 7pt axis label, the 14.5pt timeline cells and their marks, and every hint line fitting.
- TILT's EARLY and LATE end labels: legible, and the slider still feels the same.
- MIX at padH 76: pad legibility, VEL (not VELOCITY — confirm the word choice reads right, not just that it fits), the 24pt OCT buttons, and the 46 × 20 OUT buttons being comfortable to hit.
- The dashed OUT button on MIX reads as "routed, main out off" (same look `laneOutRow` used to draw as a circle, now a rounded rect).
- The pulse and trace rings on the MIX OUT buttons and the MIX tab: noticeable without being noisy; a ring on an OUT button and the tab's own selected-state underline don't visually clash.
- Restarts sound as the footers and timelines predict, including TIE across a melody restart (DRUNK/RAND don't apply to Euclideous's own riff walk — confirmed hard-mapped to FWD at the model layer).
- The 42% dim of a cut-short pass (a rhythm restart about to cut a lap) reads as "this lap won't get here."
- The restart editor's "current bar/pass" ring on its timeline: confirm it doesn't visibly lag behind the real beat (it updates on the page's existing re-render cadence, not a dedicated timer).

### FX tab (2026-10-18 ferry — six fixed effect rows on the riff's steps)
- 29pt rows and 24pt strip controls are comfortable to tap, paint and drag inside AUM.
- The 8pt axis lock separates painting from value drags reliably, and the step sizes (RATCH 18, GATE 5, VEL 2, NOTE 14, CC 2 pt/step) feel right.
- The 320 ms double-tap window doesn't misfire on quick taps (it runs lift → touch-down), and a double-tap undoes as ONE step.
- FX columns sit under the riff grid's columns in landscape (portrait has no FX tab: its panel sits beside the grid and is 248pt tall).
- RATCH, GATE 100 and TIE sound as described at fast and slow lane rates (incl. RATCH after a GATE-100 hit, a TIE after a ratchet, TIE as the first hit after a start).
- NOTE passes on a FREE 3-hit lane and on a LOCK lane sound as the strip's preview says (C4 › E♭4 › G4 › C5 with a C minor triad), and a melody restart sends them back.
- CCs arrive at their notes' sample, ahead of the note-ons, on the right channel, on a hardware synth and in AUM's MIDI monitor (and FOURFOLD ALL's cable 0).
- The firing flash keeps up at fast rates and reads in all four lane colours (TIE cells never flash; two hits in one poll flash only the later).
- The four strip descriptions and the hint row fit at the smallest supported width; the NOTE preview truncates by design and still reads when cut.
- RATCH ticks (2.5 × 12, 4pt gaps), the GATE/VEL/CC bar, the tie arc and the bubble with its notch read at real size; a rest column and a lane-less row dim to 42%.
- The legato re-strike now closes at the hit's own sample: a lane at 80% with GATE 100 on one hit, then a different pitch, then the same pitch, never overlaps a pitch with itself.
- VoiceOver reads the rails, cells, lane buttons and steppers as §14 says (the tab is read "FX").

### MIX tab (2026-10-18 ferry — gate, velocity and octave for every layer)
- NOTES layer on/off follows the selection: a fresh lane's NOTES strip is grey, its card dot is hollow and its MIX notes pad/stepper are grey;
  select one key (or TOP / TOP 2) and all three come on together; de-select the last one and all three go grey again. With the switch itself
  off but notes remembered, selecting a note switches it back on.
- The MIX pads' turned label reads "VELOCITY" and doesn't touch the velocity number at the reference size; on a short (portrait) pad it
  truncates to "VELO…". Say if you want it lower-case.
- Pad legibility at 96 × 96: the 8pt names, the 11pt values, the puck and lines. (The portrait panel's pads are only ~66 tall — check those too.)
- Touch-to-value feel: the puck sits under the finger, no stray edits from a plain tap, and two pads dragged at once stay independent.
- The 28pt OCT buttons are comfortable, and the end button dims at −2 / +2.
- The grey off state reads as "off, still editable" (turn the riff card / NOTES off and drag its pad; tapping a notes OCT button on an off layer switches it on).
- Per-layer gate and legato against a real synth: riff at 60% while notes sit at 100% (and the reverse) — held vs retriggered, no stuck notes.
- The tab row without its readout or the ring beside LANES: MIX / LANES split it evenly and nothing else sits in it.
- One undo per touch: drag a pad, lift, drag another, undo twice; double-tap a pad and undo once returns it to before the first tap.
- The RHYTHM tab's GATE/VEL follow the riff pad; the NOTES VEL bar follows the notes pad's velocity; dragging a notes pad never moves its riff pad.
- A lane's VEL now survives closing and reopening a session (it used to reset to 100).

### Four riff tabs restored, loop dropped (2026-10-18 ferry — DROPS the looper tabs entry below entirely; its own device checks never happened before the feature was retired)
- The 4 riff tabs (over the shared grid, in the standalone riff panel) read clearly at real size: the
  selected tab's flat fill, each tab's `riffMiniIcon` glyph legible across all 4 lane colours.
- Tap a tab switches which riff is both edited and sounding, audibly, with no gap.
- Long-press a tab opens COPY/PASTE/CLEAR; the card is readable and doesn't block unrelated page gestures.
- HOLD NOTES TO PLAY over the grid still reads as a message, not clutter (unchanged, but re-check with the
  loop row gone from above it).

### Timing — the "odd timing" / gate investigation (2026-10-18)
- **The buffer-size test.** Set a lane to 16 hits on 16 steps at 1/16, record, then repeat at different AUM buffer
  sizes. The engine is proven sample-accurate off-device (`RouterTests.testEuclideousOnsetsAreSampleAccurate…`), and
  every displacement measured so far is a whole number of render blocks, so the limp should shrink in proportion to
  the buffer: 2048 → 4,3,3,3,3 · 1024 → 7,6,7,6,6 · 512 → 13,13,13,13,12 · 256 → inaudible. If it shrinks, it is the
  host's MIDI delivery granularity and nothing in the plugin can fix it. **If it does not change with buffer size,
  the whole diagnosis is wrong and this reopens.**
- Whether the same limp is audible when the plugin drives a synth INSIDE AUM vs routed to another app (different
  MIDI paths, possibly different timestamp handling).

### LANES tab (2026-10-18 ferry — per-lane mute grid, live roll, rhythm + melody restart rows)
_(Replaces the old "Sequencer panel" items — the hold-RESET gesture, the presets popover, "TAP = RESTART" and the step grid are gone.)_
- 20 × 24pt restart cells and 20 × 50pt mute cells are comfortable to tap and drag-paint on the real panel inside AUM (the stroke starts on the
  cell you touch and paints its opposite; dragging down a column across both RESTART rows sets or clears the pair; a plain tap toggles).
- The roll's legibility at 45% on the RESTART tab behind the marks, run outlines and dashed "tap here" slots, in all four lane colours; on MUTE the
  bars (lane colour when audible, grey when muted) read over both sounding and muted cells.
- Playhead speed and position agree with what is heard, for each unit (STEP / 4STP / PASS / 2PASS) and on all four lanes; tap a lane's RATE box
  through the units and confirm the cells keep their pattern while the roll rescales and the playhead speeds up or slows down.
- The 2pt gaps and the playhead's jump over them look right at real size.
- The legend and the hint text fit without truncating at the smallest supported width (the hint is allowed to truncate; the two legend labels are not).
- RHYTHM-only restart: set a mark on cell 8 of the top row — the hits re-phase there while the riff's pitches carry straight on. MELODY-only: every hit
  stays put and the riff goes back to its first rank at the mark. Both on one cell: exactly the old single restart. (Engine-proven; wants an ear.)
- A mark on a MUTED cell still restarts the lane; the next audible hit is a fresh restart there.
- A lane going muted closes its held (100% gate) note at ITS OWN cell boundary, with two lanes on different cell sizes.
- A muted lane's card dims at that beat (cells, comet and hit flashes stop, the riff-grid tag dims to 42%) and the header ring does not flare for it.
- The comet and hit flashes on a lane card follow a RHYTHM restart (they used to ignore restarts); the lane footer's predicted riff steps stay right
  after a MELODY restart (they cannot foresee a restart inside the lap — that is by design).
- A pre-feature session (sequencer ON, a reset) loads with the same sound: its migrated cells/units/marks appear on the tab, and a lane whose lap is
  not a bar sounds slightly different (nearest unit, see the status log). A NEW instance now has no restarts: the riff counts straight through.
- VoiceOver reads "Lane 1 cell 5, sounding", "Lane 2 cell 3 rhythm restart, set", "Lane 3 cell size PASS" (action "Next size"), and the sub-tab chips announce
  selected state.
- Portrait panels: the lane blocks scale to the height the 248pt panel leaves (≈37pt); check the cells are still comfortable.

### LISTEN remembers its partner (2026-10-16)
- On each LISTEN row (RHYTHM / PITCH / LEVEL): pick a partner, tap the lit mode off, tap a mode on again — the same partner is
  back with no re-choosing; swapping FOLLOW → WITH → GAPS (and SHADOW ↔ AVOID, DUCK ↔ ACCENT) keeps it too.
- PITCH: choose AVOID + ANY, switch to SHADOW (it shadows the lane you had picked before ANY), switch back (ANY returns).
- A remembered partner that has since become illegal (it now follows something, or lighting it would close a loop) falls back to
  the next valid lane instead of lighting something broken.

### FOLLOW lanes look and feel like their partner (2026-10-16)
- The follower's lit cells are the PARTNER's colour at 75% — faded enough to read as "borrowed", not so faded they look off;
  the comet head is still the follower's own colour; a strike's flash still reads against the faded fill.
- The comet's speed matches what you hear for a follower at ×1/×2/÷2 and against a partner at a different rate; the 4-vs-3
  step grouping follows the partner's feel.
- Dragging a follower's bar moves the PARTNER (hits up/down, offset left/right, pinch for steps), the readout says
  "LANE n · FOLLOWED", and both lanes' bars update together. A two-finger ALL-lanes OFFSET drag moves every lane once.
- The follower's OFFSET *slider* still shifts only the follower (a shifted copy of the partner) — confirm that split feels right.

### Walk tags — GAPS/WITH threads and the footer fix (2026-10-15 follow-ups)
- A GAPS lane (and a WITH lane) now shows a thread to its next SOUNDING hit and the tag departs early, like any other lane;
  it should never fly to a step that then doesn't sound. Check with a partner whose hits overlap the lane's.
- The lane footer under LOCK + ADV STEP on a ROTATED pattern (first hit not on step 1) names the same riff steps the lane
  actually plays.
- A hand-placed restart mark (LANES tab, RESTART sub-tab): the tag still threads and departs early instead of falling back to a static tag.
- A FOLLOW lane's step bar now shows the PARTNER's hits (not the lane's own idle pattern) under the colour wash, with one cell
  per partner step (check a partner whose step count differs from the follower's own), the footer bands sit inside the right
  cells, and the lit cells line up with what you hear. The comet's speed on a FOLLOW lane is still the lane's own rate, so
  expect it to look wrong against a partner at a different rate (known, see the status log).

### Header (Fourfold: BRAND / OUTPUTS / NOTES / UTILITIES) — 2026-10-15 ferry
- SWING icon (2026-10-17, UTILITIES' 3rd icon): the popover anchors correctly under the metronome icon in all three
  layouts (A/B/C), at both the smallest and largest panel widths; the tint change at swing≠50 reads clearly at 18pt;
  dragging the slider to 50 reads as "STRAIGHT" not a bare "50"; the wider UTILITIES group didn't visibly crowd NOTES
  or the output rings on a real device at the layouts this ferry only checked by formula.
- Header fit in AUM, full-screen and windowed, both orientations: A, B and C switch cleanly with nothing clipped;
  C (floor: page width 373) fits a 375pt-wide windowed panel.
- The header rows are now 44 tall with a 9pt top margin (keeps the spec's 31pt centre line): the lane cards below
  haven't been squeezed, and 44pt targets don't collide in the two-row layouts.
- 300ms tap vs hold on the output rings: a hold never toggles; a cancelled touch (system gesture, app backgrounded)
  never leaves three lanes dimmed.
- Lit vs unlit quarters at 36pt for all four lane colours; the dashed OFF state reads as off.
- Pulse and trace rings noticeable without being noisy; the RHYTHM-tab ring reads as "your OUT toggles are in here";
  the OUT-circle ring (≈6pt outside) overlapping its neighbours at the 3pt circle gap looks acceptable.
- Sounding flares stay in step with the comet bars (they use real strike events, so under swing they can differ by up
  to a quarter step), lit-notes-only lanes flare too, at no noticeable CPU cost.
- The FOURFOLD mark and wordmark at real size.
- Key pop-up anchored under the pill and chord grid anchored under the CHORDS segment: position and clamping in both
  orientations; the chord card fits below the header at 375pt.
- C's 36pt icon targets are still comfortable.
- Holding an OFF ring: the light disc with dashed quarters and an ink letter reads clearly (macOS render looked right;
  confirm at 36pt on the iPad).
- The OUT-circle pulse ring is no longer painted over by its neighbour, and expanding over the 3pt gaps still looks tidy;
  tapping two rings with two fingers toggles both.
- Ring flare vs the comet bar: the ring follows REAL strike events (not the comet bar's pattern+clock), so under SWING
  they can differ by up to a quarter step, and AUTO-rate lanes use the comet bar's `rate ?? 1/16` step. Compare them with
  swing at 75% and with a lane left on AUTO rate at a non-1/16 machine rate; if they visibly disagree, calibrate or share
  one feed.
- VoiceOver on a ring (iOS 17+ speaks "toggle"; iOS 16 speaks "button"): "Main out A, on, fed by lanes 1 and 4" is read
  once, with no trailing duplicate "on".
- A FRESH instance now plays immediately (no ON chip; free-run is always on; default lanes 1–2 use the KEY source,
  which needs no input) — is that acceptable, or should defaults ship with lanes stopped?

### Settings sheet (gear, MIDI IN / MAIN OUT / CLOCK tabs) — 2026-10-15 ferry, "Fourfold settings"
- Sheet fit and position in AUM, full-screen and windowed, both orientations, including a window short
  enough that only the tab content scrolls.
- 32pt channel buttons (MIDI IN) and stepper chevrons (MAIN OUT) are comfortable to hit.
- The 42% dim on the page below the sheet reads as "still playing behind," not "off."
- The 32pt mini output rings (0.8 scale of the header ring) read as the same objects as the header's own.
- A real MIDI controller on one channel, filtered by LISTEN ON; a multitimbral synth fed per-output channels.
- ALL NOTES OFF against a genuinely stuck synth note.
- KEEP PLAYING vs STOP against AUM's own transport, including the disclosed edge case where an 8×8-
  workbench free-run reason (ddSolo/staging/play) is active at the same moment STOP is selected.
- The footer's WORKBENCH link.

## Subsystem headings to file new items under

- Sequencer panel (MIX / LANES tabs; LANES = MUTE + RESTART sub-tabs)
- Riff grid + riff capture
- Per-lane mask
- Rhythm sliders / gestures
- Layout (portrait/landscape sizing, real panel width)
- Header (Fourfold: BRAND/OUTPUTS/NOTES/UTILITIES)
- Settings sheet (gear, MIDI IN/MAIN OUT/CLOCK tabs)
- Presets
- Engine/audio (anything that passed its tests but needs an ear, not an eye)
- **Fourfold Step 4 (engine copy-and-trim, 2026-10-24):** the Fourfold AU in AUM and the standalone app on the iPad must sound EXACTLY as before the trim — the golden proves 21 documents byte-identical, but it has no MIDI input, host transport edges, reel, lane lock or HOLD/LATCH: play a chord through MIDI IN, start/stop the host, toggle HOLD and LATCH, lock a lane, record + replay a reel pass, change a MAIN OUT channel mid-note and mute a lane mid-hold, and listen for a stuck or missing note.
- **Fourfold identity change (2026-10-24):** the app and extension now carry `com.outliermidi.Fourfold[.AU]` and the AU manufacturer `OutM`. A build installed under the OLD ids (`com.paulbarrett.Fourfold`) is a different app — delete it from the iPad, and re-add the plugin in AUM (it appears as "Outlier MIDI: Fourfold"). Confirm Xcode can sign the new ids with the team in project.yml.
- **App icon (Canon, 2026-10-24):** the Fourfold icon shows on the iPad home screen, and the four lanes read as four separate rows at 60 pt.
- **App icon (Canon):** at Settings / Spotlight sizes (29–40 pt) the icon still reads as staggered bars, not a smudge.
- **App icon (Canon):** AUM's AUv3 picker shows the Fourfold icon for the "Outlier MIDI: Fourfold" extension (the extension has no icon of its own, so it should inherit the app's).
- **App icon (Canon):** 8x8 State's icon is unchanged on the home screen (it has its own catalog, `App/Assets.xcassets`, untouched).
- **Session tape (reel phase 1a+1b, 2026-10-25):** nothing visible changed, so there is nothing to look at — but on the iPad in AUM, play a busy preset for 5+ minutes and confirm no hiccup or crackle every half second (the tape's main-thread drain runs on a 0.5 s timer; the render thread only appends). If the Diagnostics panel is open, `panics` should not climb faster than before this build (the stuck-note net's note-offs now also pass through the reel tap, same bytes).
- **Reel replay keeps the engine running (reel phase 1c, 2026-10-25):** in AUM or the standalone app, play a busy preset, open the reel, tap a pass (you hear that pass loop; the live material is silent), tap it again or CLOSE: live material comes back WITHOUT restarting from bar one and with no hung note. Do it with the transport stopped mid-replay too (a stop must end the replayed notes). Also: the reel now lists every pass played whole since the app started, not just the newest 64 — leave a loop running 10+ minutes (at 1/8 steps a pass is 4 beats), open the reel, and check pass 1 is still there and the PAGE counter says 2+ pages.
- **Reel session on disk (reel phase 1d, 2026-10-25):** standalone app on the iPad: play a few minutes, force-quit, relaunch, open the reel — the passes from before are there and playing again adds after them. In AUM there is no persistence yet (REEL-13): after reopening an AUM project the reel starts empty — that is expected for now, not a regression. In AUM, leave a dense preset running for an hour and watch the extension's memory (Xcode memory gauge / Instruments): it should plateau near 10 MiB for the tape rather than climb.
- **Undo fixes (2026-10-25):** (a) tap a lane's STEPS + three times, then ↶ three times: one step each time. (b) change HITS on lane 1, then OFFSET on lane 1, then HITS on lane 3: three ↶ undo them one at a time. (c) in AUM: edit something, then change the preset from AUM's own preset menu (or reload the project): ↶ must do nothing (it used to put the previous project's lanes back). (d) load a preset that stops some lanes, ↶: those lanes play again; ↷: they stop again. (e) random mode: THROW, then ↶ before it lands: nothing lands afterwards. (f) ↶, then any control you don't actually change: ↷ still works.
- **Stack overflow #3 (2026-10-25):** launch the DEBUG build from Xcode, put all four lanes on NOTES, drag a MIX pad for ~20 s (that was the crash), rotate, then open the settings sheet, the chords pop-up and the preset browser. No crash; if one comes back, send the `.ips` and run `FourfoldStackBudgetTests`.
- **SOURCES STACK — the three lights (§11):** the playing / waiting / off looks read at a glance in AUM, both orientations (playing = filled, waiting = outline, off = dim). Playing a note lights MIDI IN; letting go returns it to its outline (never off).
- **SOURCES STACK — RELEASE GRACE (§11):** at 50 ms, real legato chord changes don't let a NO-MIDI layer blip in between chords; it doesn't feel laggy (too long) or blip (too short).
- **SOURCES STACK — the pop-up (§11):** tapping the header opens SOURCES under it (the control gains its outline, the page keeps playing); tap again or outside to close. It fits and positions right in each layout, including a 343-wide (375 pt) panel where it spans the container and nothing clips.
- **SOURCES STACK — ALLOW vs DROP (§11, dev build only):** in a DEBUG build the MIDI IN tab shows CLASHES; DROP thins the key notes that sit a semitone from chord tones, judged by ear over a running progression; the sheet does not scroll with the block present. A release build has no CLASHES block.
- **SOURCES STACK — chips & ghosts (§11):** the MIDI note chips and their ghosts (last-held, until the next note-on) read at a glance while playing; "+n" shows when they don't fit. (Judgment call: ghosts are only captured while the pop-up is open; the chord-name NOW is derived per-render, not in a TimelineView — confirm both feel live enough.)
- **SOURCES STACK — old sessions with a controller (§11, the §1.3 change):** an old CHORDS or KEY session with a controller plugged in now stacks held notes onto the progression/scale (it used to ignore them); hold a chord → your notes lead the pool strip and the progression fills beneath; let go → the progression carries on alone, no blip between legato chords. And with MIDI always listening, HOLD/LATCH apply continuously (not only under a MIDI source) — confirm that feels right.
- **Nine ports — AUM (2026-10-27):** add Fourfold to AUM: the MIDI output list shows exactly `All`, `Emit Riff A`, `Emit Notes A`, `Emit Riff B`, `Emit Notes B`, `Emit Riff C`, `Emit Notes C`, `Emit Riff D`, `Emit Notes D` (note AUM may sort them alphabetically, putting the Notes ports before the Riff ports — if so, say whether the names or the order should change). Wire Riff A and Notes A to two different synths: lane 1's riff plays on one and its lit notes on the other; lane 2 is on Riff B / Notes B; `All` carries everything.
- **Nine ports — channels (2026-10-27):** Settings > PORTS has eight steppers (RIFF/NOTES for each lane A–D), 32 pt, comfortable to hit; a fresh instance reads 1…8; changing one while that port's note is held strands nothing. On a session saved before this, the four lane numbers appear on both of each lane's rows. Feed `All` into a multi-timbral synth: riff and notes of one lane are told apart by their channels.
- **Nine ports — the page (2026-10-27):** with the OUT columns gone, the RIFF and NOTES tabs have their old widths back (NOTES keys, WALK slots); the header has three groups only — BRAND on the left, UTILITIES on the right, an empty middle in two-row layouts B/C — and a one-row layout A now fits from 929.88 pt of container width (an iPad mini 6 in landscape gets one row); nothing looks stranded where the rings used to be. Both hand-checks are visual and unseen.
- **Nine ports — independent streams (2026-10-27):** a lit note on the same pitch as the riff's now sounds on BOTH ports (Riff A and Notes A) — turn the lit notes on and play with TIE on rests: the notes layer strikes under the held riff note, including its pitch. Confirm that reads as intended on a real patch (and that the doubled pitch on `All` — two channels — sounds right).
- **Nine ports — the reel (2026-10-27):** each of the four roll rows shows the lane's riff in its colour and its notes lighter; the two small port tags per row (and a tap on the row for both) are easy to hit; SAVE writes `Fourfold-Riff A.mid` … `Fourfold-Notes D.mid` (or one `Fourfold-All.mid`), only for ticked ports with notes, and says which port is empty.
- **FX CC on both ports (2026-10-27):** set an FX CC row cell on lane 1 and play with riff + lit notes: the controller arrives on the lane's Riff port AND its Notes port (each on its own channel, once per hit, ahead of the note-on) — a synth patched to either one hears the sweep. On `All` it appears once per channel; if Riff A and Notes A share a channel, `All` carries a single copy.
- **Nine ports — an AUM project saved BEFORE the change (adversarial review 2026-10-27):** open an old AUM session that had Fourfold with its five outputs patched: the plugin now has nine outputs and the order changed (index 2 was "Out B", is now "Emit Notes A"), so old routings land on different streams. Re-patch once; check nothing is left patched to a silent port.
- **Nine ports — controllers (review 2026-10-27):** turn a mod wheel / send CC from a controller into Fourfold: it arrives on every one of the eight ports, re-stamped with each port's own channel (the Kernel forward has no automated test). In the standalone app, the nine "Fourfold …" sources appear in another app's MIDI list.
- **Nine ports — narrow settings sheet and short reel (review 2026-10-27):** in a small windowed host (card under ~310 pt) each PORTS lane row shows RIFF over NOTES (indented) instead of clipping; on a small reel popup the two port tags sit side by side in each one-cell lane row instead of overlapping. Neither was seen.
- **Nine ports — header layout A (review 2026-10-27, seen in a simulator screenshot):** with the rings gone there is a wide empty band between BRAND and NOTES (NOTES still pins to the riff panel's leading edge; the band grows on wider iPads). Decide whether that reads fine or the header should rebalance.
- **Nine ports — an old reel (review 2026-10-27):** after updating the standalone app, the first launch starts a fresh reel (the old `session.tape` is discarded on purpose: its cables meant outputs A–D).
- **HOCKET — the button (2026-10-27):** the pill sits first in the header's utilities group, before PRESETS, and fits in every layout; it reads as off (dark, "HOCKET"), on ("HOCKET · n", lit) and open (the on look plus the open ring). Its width (92 pt) is an ESTIMATE from the page's monospaced advance, not a measurement: the utilities group grew by 100 pt, so layout A now needs 1029.88 pt of container width (was 929.88), B 587.88 (was 487.88) and compact C 433 (was 333) — **a 1024-wide landscape window (container 992) now takes the two-row header B where it used to take one row.** Check an iPad mini, an iPad 11" and a 12.9" in both orientations for a stranded or clipped pill.
- **HOCKET — the glyphs (2026-10-27):** on the 9 pt RIFF / NOTES / LISTEN tab glyphs (lane tabs AND the MIX pad labels) a RESTING part reads as waiting, not off (outline at full strength; an off part keeps the clarity pass's 40 % look); the 7 pt away disc (in the destination lane's colour, centred 3 pt right / 1 pt below the glyph's corner — my reading of the spec's placement) and the carrying ring read in all four lane colours, alone and together (a crossing). Seen only in simulator screenshots on an iPad Pro 11.
- **HOCKET — the strip (2026-10-27):** an AWAY layer's strike flashes in the DESTINATION lane's colour (chip / key + glow only) and reads as "this went there"; a RESTING layer's chips / keys are hollow 1.5 pt outlines, never flash, and read as rests — at slow and at fast tempos, in all four lane colours; a lane that is muted or solo-silenced keeps its 42 % dim on top.
- **HOCKET — a passed line's level (2026-10-27):** a PASSED line plays at the RECEIVING pad's MIX VEL (re-based: the destination pad replaces the source pad in the velocity formula; an FX-VEL accent travels as its absolute value) with the SENDER's gate and per-hit shape. Listen to RED NOTES' line on BLUE NOTES' synth at a very different MIX VEL and judge it against that synth's own part.
- **HOCKET — the chips, tags and badges (2026-10-27):** the 44 pt output chips, the R-tags on chips another rule holds and the order badges on a group of two or more read at a glance in all four lane colours; a chip taken by another rule reads as UNAVAILABLE (dimmed with its tag), not off.
- **HOCKET — the live displays (2026-10-27):** the pop-up's chips and bars and the cycle strip's ring, and the strip's / glyph's turn changes on the lane cards, make the turns obvious at slow (60 BPM) and fast (180 BPM) tempos; they follow the engine's own count (sampled at the START of the last render window, polled at 30 Hz, → `hocketTurn`), so a chip or glyph can trail the sound by a window (≈ 11–93 ms at 512–4096 frames) plus the poll — judge it at your usual buffer size. Stopped transport ⇒ nothing lit, every on part playing.
- **HOCKET — how it sounds (2026-10-27):** SWAP with HITS 1/1 across two synths sounds like a hocket (alternate hits); a BARS crossing sounds like two parts trading instruments; REPLACE and MERGE sound as their notes in the pop-up say; a fan-in (two lines to one output) and two lines on the same pitch (one note-on, held to the longer end) sound right on a real patch. Rule edits during held notes strand nothing (mid-note safety is tested, not heard).
- **HOCKET — the pop-up on a short window (2026-10-27):** the header (title, close) and the rule row stay fixed and the body scrolls under them when the window is short; the card is right-aligned like the settings sheet (width min(420, container)), NOT centred under the HOCKET button; at a 300 pt host the rule row wraps (four rules) and the chips / stepper values truncate — see `HocketLooksTests.testAtTheNarrowestContainer…` for what truncates. Also: VoiceOver on the button, the pop-up (modal, Close, tabs with the Delete-rule action, chips with their position / taken wording, adjustable steppers, the cycle strip as one element) and the lane tabs / MIX pads' appended state ("Notes, on, away on the blue lane") has been audited in the simulator only.
- **HOCKET — large buffers and repeated notes (adversarial review 2026-10-27):** with a rule lit, a note that ends inside a render window has its note-off sent at the END of that window (each message keeps its own sample time). Check in AUM at a 1024- and 2048-frame buffer that a lit output playing the SAME pitch on consecutive hits (a one-note riff, 1/16 at 99 % gate) still retriggers cleanly and never cuts a note short; if a host executes events in emission order instead of by time, this is where it would show.
- **HOCKET — the pop-up with VoiceOver on (review 2026-10-27):** swipe through the pop-up and confirm the reading order is header → rule row → mode → MAIN → SWAP EVERY → ALT → routes → footer (the accessibility tree is in that order; the real swipe order was not verified), that "Rule 1" tab and the RULE ON toggle are distinguishable, and that header taps (Undo, presets, gear) act while the pop-up stays open with VoiceOver's touch exploration.
- **HOCKET — the 44 pt hit areas (review 2026-10-27):** the rule tabs, add, RULE ON and the mode / unit / ALT / REPLACE-MERGE segments now take taps up to 44 pt tall (the drawn size is unchanged); confirm on the iPad that a finger on the gap between two segments rows picks the nearer one and nothing fires twice.
- **HOCKET — the device report fixes (2026-10-27):** on the iPad / in AUM with a fresh document (every NOTES layer off), PASS THE LINE with RED RIFF in MAIN and BLUE RIFF + BLUE NOTES in ALT must now come out of BOTH `Emit Riff B` and `Emit Notes B` on ALT turns (and `Emit Riff A` goes silent then), and RED RIFF → BLUE NOTES alone must sound on `Emit Notes B`. With ROTATE the line must visit one ALT output a turn. A fan-out to three or more outputs uses more of the 9-notes-a-hit limit — a hit with a big NOTES chord fanned to several outputs may lose its last copies; say if you ever hear that.

- **CARD BACKS — the switch (2026-10-28):** the PATTERN | MIX switch sits after the lock tile in the one-row header (and at the leading edge of row 2 in the two-row layouts), is 116 pt wide with 44 pt touch targets, and reads as a segmented control in both orientations; the 1180 / 1176 / 1133 / 1113 pt windows now get the two-row header (Paul's width decision) — check that is acceptable on the iPad and in AUM.
- **CARD BACKS — the flip (2026-10-28):** tapping the switch turns all four cards over (280 ms each, lane n starting n × 70 ms late, scale 1 → 0 → 1, swapping at the midpoint); it feels like one gesture, not a stutter; touches during a turn do nothing; with Reduce Motion on it is a 150 ms crossfade of all four at once; open lock or random mode while on MIX and the cards show PATTERN with the switch dimmed.
- **CARD BACKS — the back's layout (2026-10-28):** on every iPad size and in all four orientations the strip, both rows, the VEL/GATE pad, PITCH pad (CARD BACKS v2 replaced the OCT stepper), roll and jack strip are all there with nothing clipped (the floors: pads ≥ 44 wide and 60 tall, roll ≥ 40 tall, jack target ≥ 44 wide — any card under a floor is drawn at the formula and listed); the MIX strip's top is 60 pt (the source), not the ferry's 62.
- **CARD BACKS — the XY pad and OCT (2026-10-28):** the pad edits exactly what the retired MIX pad did (X = GATE, Y = VEL, double-tap resets to GATE 90 / VEL 100, one undo step per touch burst), the crosshair and fill read at a glance, and an OFF part's pad is inert and dimmed (judgment call: 42 %); OCT's − / + zones are easy to hit and the value reads in the lane colour when non-zero.
- **CARD BACKS — the roll (2026-10-28):** a part's notes scroll left over two bars of the page clock with the newest at the right edge, the pitch span grows at once for a new note and eases back over 300 ms, sounding notes glow by velocity, ended notes are dimmer, a silent note (a part routed nowhere) is a hollow outline, the playhead is lane-coloured while the part is audible; with the transport stopped it holds still; check it against what you hear and at 60 / 180 BPM and with a ratcheting lane.
- **CARD BACKS — the jacks (2026-10-28):** tapping a jack plugs / unplugs that output for that part (one undo step each); the plugged look, the light and the cell warm toward the lane colour on each note through that output and fall back over 220 ms; the seam between roll and jacks glows with the part; unplug all four and the part's roll still draws its notes hollow while nothing sounds on any output; AUM / the other app shows the note on exactly the outputs that are plugged.
- **CARD BACKS — the label pill and the invitations (2026-10-28):** the RIFF / NOTES pill is the part's on/off switch (its HOCKET glyph state included); an off part dims its roll (v2: there is no turn-on button — the label is the switch); a lane with no hits offers ADD HITS, which flips the cards to PATTERN and opens that lane's RHYTHM tab; the notes part's switch is the NOTES tab's (on = switch AND a lit note).
- **CARD BACKS — AUM (2026-10-28):** the plugin lists exactly `All`, `A`, `B`, `C`, `D` (second port change in two days — an AUM session saved with the nine-port wiring must be re-patched); with every part on its lane's own output two synths on A and B play exactly what they did before the nine ports; route the riff to A and C and the notes to B and check the three synths; the ALL output carries every note on the channel its output stamps.
- **CARD BACKS — channels and the PORTS tab (2026-10-28):** Settings > PORTS has four steppers (A–D), a fresh instance reads 1…4; changing one while a note is held on that output strands nothing; a document saved with the nine ports reads its riff-port channels for A–D.
- **CARD BACKS — the reel (2026-10-28):** the reel shows four lanes again (one tag per output, a tap on the row toggles it), SAVE writes `Fourfold-A.mid` … per selected output; the first launch after the update starts a fresh reel (the old `session.tape` is discarded on purpose).
- **CARD BACKS — VoiceOver (2026-10-28):** with VoiceOver on, the switch reads as two buttons in a "Card side" group with the selected one announced; each back is a "Lane n mix" group (play, SOLO, the riff row, the notes row); the label reads "Riff, on", the XY pad "Riff velocity 24, gate 38%" (adjustable: velocity ±4, plus Longer / Shorter gate and Reset), OCT "Riff octave, plus 1", the roll "Riff playing" / "Riff silent", each jack "Riff to output A, plugged in" / "empty"; the order inside a card is what a player would expect (the code puts the rows in layout order; this has NOT been listened to).
- **CARD BACKS — hocket (2026-10-28):** with a rule lit the part labels' glyphs show the same playing / resting / away states as the lane tabs, and a passed line shows on the RECEIVING part's roll and lights the receiving part's jacks.
- **CARD BACKS — small text and the narrow roll (2026-10-28):** Apple's accessibility audit lists "contrast" findings on the back's 8–10 pt texts (VEL 100, 90 %, OCT, the RIFF / NOTES labels) — they sit on the allow-list's accepted contrast class like the old MIX pad's did, but read them on the iPad in daylight; on the iPad mini in portrait the TURN ON NOTES invitation sits right against the NOTES label pill (touching, not overlapping — screenshot `8-back-1-portrait` on the mini) — say if you want it moved to the right edge of the roll.
- **CARD BACKS — the third header row (review 2026-10-28):** in a window under ~580 pt wide (Split View half, a small AUM window, the iPad in portrait Split View) the header takes THREE rows — brand and utilities, then the PATTERN | MIX switch alone, then NOTES with HOLD / LATCH — and the boxes start 48 pt lower (159 instead of 111); check HOLD / LATCH are reachable and the cards are still usable there.
- **CARD BACKS — TURN ON NOTES (review 2026-10-28):** on a lane with no lit note, TURN ON NOTES (and the NOTES label) lights the lowest note and turns the part on in one step; check that is what you want (the NOTES tab's own switch still does nothing without a lit note).

- **CARD BACKS v2 — the PITCH pad (2026-10-28):** drag a part's PITCH pad up one row and right two columns: it should read OCT +1 / TRANS +2 and the next notes should arrive an octave and two scale steps higher in the roll AND in AUM (the other part unmoved); double-tap puts both back to 0. Check the pad is playable live: the detents land where the finger expects, and a mostly-vertical drag for the octave does not slip a transpose step too often (if it does, that is the axis-lock follow-up the ferry puts out of scope). The two names are separate settings: this pad's TRANS is NOT the RIFF tab's TRANS.
- **CARD BACKS v2 — transpose follows the KEY pill (2026-10-28):** out-transpose steps are steps of the key pill's scale in every source mode (MIDI IN, CHORDS, KEY); change the key and check the shifted part stays in it. A note outside the scale moves as the scale note below it does and keeps its offset; at the ends of the keyboard a shifted note is PINNED to 0 / 127 (LISTEN folds by octave instead).
- **CARD BACKS v2 — the redrawn back (2026-10-28):** the 72 + 72 pt pads, the 32 pt jack strip with the lettered plugs (each note makes its plug flash and the seam glow; unplugged sockets are identifiable by position), the 50 × 44 jack targets reaching 12 pt over the roll (easy to hit, never catching a touch meant for the roll's label), the back's own fill + lane-coloured border on the card (reads as a different side at a glance). The roll is 56 pt NARROWER than before at the same card width: look at the 1133 pt mini, 1113 pt and portrait 744 pt layouts.
- **CARD BACKS v2 — pads live while a part is off (2026-10-28):** with a part switched off its pads draw at 42 % and still take touches (velocity, gate, octave, transpose are set before the part is switched on); a touch never turns the part on. The NOTES label with no note lit still lights the lowest note (the earlier review fix).
- **CARD BACKS — VoiceOver order within a row (review 2026-10-28):** the row's reading order is now set with `accessibilitySortPriority` (label, VEL/GATE pad, PITCH pad, roll, jacks, ADD HITS); the simulator cannot show it (its element tree follows view order), so LISTEN with VoiceOver on a back: the label first, then the two pads, the roll, the four jacks; the pitch pad should read "Riff pitch" then "octave +1, transpose +2" once.
- **CARD BACKS — a touch the system cancels (review 2026-10-28):** start a drag on either pad and interrupt it (Control Center swipe, a notification banner pulled down); the next drag on the pad must be its own undo step and must not behave like a double-tap reset.
- **RATCH tab — the cards in AUM (2026-10-28):** open the RATCH tab (the third tab, after FX) in landscape and portrait, including the narrowest portrait frame (iPad mini): four cards A–D, each a toggle disc, a 16-slot strip and the STEPS · HITS · OFFSET · CHANCE · STRIKES cells. The ferry's numbers are scaled to the REAL panel (380 × 319 at the 1190 × 726 reference, not 410 × 303: card width = panel − 16, heights and gaps as the ferry) — check nothing clips and the 7 pt cell labels are legible at real size (the accessibility audit will likely flag their contrast, #8A909A on #1B1D23: a look decision).
- **RATCH tab — 16 / 16 / ×4 (2026-10-28):** set an emitter to STEPS 16, HITS 16, STRIKES 4: all sixteen slots show four 2 pt bars (11 pt wide in a 17 pt slot, 14 / 12 / 10 / 8 tall) — do the bars stay readable at real size, and does the current slot (#2A2D34 against #20232A) stay visible?
- **RATCH tab — dragging the value cells (2026-10-28):** 10 pt per step for STEPS / HITS / OFFSET, 5 per 3 pt for CHANCE, 1 per 18 pt for STRIKES, recognised after 6 pt of movement; the first step lands at 10 pt of travel from touch-down (my reading of "starting once the touch has moved 6 pt"). Does it feel right with a finger, and is a double-tap reset easy to land without a stray drag?
- **RATCH tab — the toggle flare (2026-10-28):** a RATCHED hit thickens the toggle's ring 2 → 3 pt in the striking lane's colour over a 6 pt glow and washes the disc; the strip's current slot lights its bars in the lane colour (35 % on a MISSED hit, no toggle flare). It uses the PULSE flash timing (τ 0.16 s, 1.5 s afterglow) the deleted emitter circles used — does it read as the same object, and is the slot right when two hits arrive inside one 33 ms poll (both flare the later index)?
- **RATCH tab — counting HITS vs STEPS by ear (2026-10-28):** in a dev build open the settings sheet's CLOCK tab (FX COUNTS · HITS / STEPS), feed one output from two lanes and listen to which hits ratchet; the Router counts in processing order (lane, then time) within a window, so two lanes on one output whose hits land in ONE host buffer out of lane order (a few milliseconds apart is enough; polyrhythmic lanes on one output do this constantly) can differ with the host buffer size — try 64 and 1024 frames in AUM and listen for which lane's note ratchets (a hit on the same sample counts once and shares the decision).
- **RATCH tab — ratchets on one output against a single note on another (2026-10-28):** route one part to A and B, ratchet A: A must strike n times and B once; check with two synths that the ALL cable's channel stamping keeps the copies apart; check the one known limit — a pitch held LEGATO on several outputs whose copy on one of them ratchets is not carried on (unreachable from the UI: gates top out at 99).
- **RATCH tab — the iPad mini (adversarial review 2026-10-29):** the cells are 55–57 pt wide there, so each cell's LABEL truncates ("CHAN… 100%": the value always reads whole — fixed after the review caught "10…"); check how the truncated labels read at real size, and that the cards on the mini in LANDSCAPE (the standalone app's transport bar leaves ≈ 50 pt cards, under the §4.8 floor of 52; `.ratchRows` flags it) are still comfortable to use.
- **RATCH tab — a cancelled touch (adversarial review 2026-10-29):** start a value drag and interrupt it (Control Center swipe, a notification pulled down); the cell must return to normal, and the next drag must be its own undo step and start from the value on screen. A drag that returns to where it began must leave no undo step (↶ must not appear to do nothing).
- **RATCH tab — VoiceOver double-tap (adversarial review 2026-10-29):** on a value cell a VoiceOver double-tap is the activation, which now resets the value to its default (it never fires the touch double-tap); swipe up / down still steps the value.
- **RATCH tab — tapping a jack mid-hit and looping (engine review 2026-10-29):** with an output ratcheting a long step (a slow lane, STRIKES 4), tap one of the part's jacks off while its strikes are still to come: the pending strikes on that output stop at once (an output's own ratchet strikes and the ordinary ones of the same note alike). In a host that loops, the ratchet phase should repeat every loop instead of drifting (the count restarts at the loop jump); with a free-run (host stopped, keys held) that is handed back to a starting host the phase restarts too.
- **An untouched lane (2026-10-29):** load a factory preset (STRIDE WALK, MIRROR WALK, …), switch on its spare lane 3 or 4 (PLAY) and give it a few hits without touching anything else: it must play its RIFF (the riff pad and tab show ON) and the NOTES tab must stay off and silent. Before the fix it played one low note from the NOTES layer and the riff was silent. Also open an older saved session whose lanes pre-date the riff/notes fields and check the same.
- **TAB STRIP — "what the cards show" (2026-10-29):** the strip above the lane cards must read as the thing that chooses what the four cards show — distinct from the riff panel's 1–4 tabs and the bottom-right panel's LANES | FX | RATCH tabs beside it. Does the selected segment (#DFE3EA fill) stand out enough on the dark container?
- **TAB STRIP — the 6 pt glyphs (2026-10-29):** do the four per-lane glyphs on RIFF / NOTES / LISTEN read as on / off at a glance, in all four lane colours, on BOTH the light (selected) and the dark segments? The off outline is 1 pt (#8A909A selected / #4A4E57 unselected) — is it visible? With a HOCKET rule lit the glyphs draw resting / away / carrying at 2/3 scale (ring 1 pt, disc 4.7 pt) — do they still tell apart?
- **TAB STRIP — the 28 pt dice and padlock (2026-10-29):** plates are 28 × 28 (was 36), glyph 16, targets 36 × 44 (the two 4 pt apart: they overlap by 4, the padlock wins) — comfortable to hit? The dice's marching-ants ring is 32.
- **TAB STRIP — the flip (2026-10-29):** front tab → MIX and back still turns all four cards in lane order (280 ms, 70 ms apart); does it still feel quick now that the strip sits above the cards? Starting random / lock mode while MIX is showing swaps in the faces without a turn; finishing brings the backs back the same way.
- **TAB STRIP — the header (2026-10-29):** the centred middle group (source control, key pill, HOLD, LATCH) between the logo group and the HOCKET pill: balanced, nothing stranded? BRAND is the logo, FOURFOLD, undo and redo only. At 500-wide windows the header is two rows (NOTES alone on row 2) and the strip's clusters are hidden below a 553-wide lane area.
- **TAB STRIP — the lock badge (2026-10-29):** a locked lane's badge now sits in the card's top row before SOLO and the comet strip is 36 pt narrower (260.67 → 224.67). Not jarring? At 16 steps the columns are 12.3 pt.
- **TAB STRIP — the shorter cards (2026-10-29):** the cards are 301 pt tall (were 319) with a 145 pt RHYTHM upper zone (131 before): the RHYTHM / RIFF / NOTES / LISTEN bodies and the random and lock-mode faces at the new height — the lock card's rows and the random card's picture budget were designed for 319.
- **TAB STRIP — random mode (2026-10-29):** a tap on a strip tab while random mode is on FINISHES it and does nothing else (this reverses 2026-10-22 for the strip only; the riff grid and the bottom-right panel are still live while rolling).
- **SOURCES PANEL v2 — the colours (2026-10-28, §11):** the four source colours (srcMidi #F2F4F7, srcChords #B9A8FF, srcPick #F2A7CF, srcKey #8D95A3) and the three pip looks (playing fill+border / waiting border / off #3A3E47) read at a glance in AUM in both orientations; lilac (CHORDS) against slate (KEY) in the POOL block is legible.
- **SOURCES PANEL v2 — ADD / REPLACE (2026-10-28, §11):** the MIDI row's MODE segment reads without explanation (ADD stacks, REPLACE steps the others aside while MIDI plays); 35 % while MIDI off but still tappable.
- **SOURCES PANEL v2 — the keys under a finger (2026-10-28, §11):** the PICK keys and the KEY-editor ROOT buttons (≈ 21.6 pt wide at a 448 panel, not the spec's "about 24" — my derived formula; reported) are tappable without mis-hits; the octave stepper's ‹ / › at 26 pt.
- **SOURCES PANEL v2 — the CHORDS page (2026-10-28, §6/§11):** the page's push-in from the trailing edge (220 ms; Reduce Motion a 150 ms crossfade), the panel's frame MORPH from the 448 SOURCES width to the chord-grid frame, "‹ SOURCES" going back, and the lilac lit cells; the POOL block at the bottom is 52 tall vs the old strip's 32 — check it isn't clipped (the chord frame may want ~20 pt more).
- **SOURCES PANEL v2 — the POOL preview (2026-10-28, §7.4):** a finger down on a CHORDS-page grid cell shows THAT column's stacked pool with "COL n"; on lift it returns to the live pool. By ear/eye it matches what that column would play.
- **SOURCES PANEL v2 — REPLACE with real legato (2026-10-28, §11):** holding a chord with CHORDS/PICK/KEY on + REPLACE drops them to rings and the POOL is all white; letting go, they return with no blip between legato chords (the 50 ms RELEASE GRACE).
- **SOURCES PANEL v2 — 343 with the KEY editor open (2026-10-28, §5.2/§11):** at a 375-pt-wide panel (343 container) nothing clips and the region below the title scrolls when the KEY editor is open.

- **TAB STRIP review — the hocket glyphs (2026-10-29):** with a HOCKET rule lit, the strip's RIFF / NOTES glyphs draw their states at 2/3 scale on a 4 pt pitch; the screenshots show the carried rings of lanes 1 and 2 touching and lane 2's away disc overlapping lane 3's square. Read at arm's length on the iPad: still tell the four lanes apart?
- **TAB STRIP review — the lock face on the short cards (2026-10-29):** the lock card now drops its bottom hint line on cards under 276 tall (it crossed the tick strip). Check the lock face on the smallest windowed sizes, and that a 34 × 44 touch on the lane badge hits it.
- **POLY RIFF — the cells (2026-10-29):** the POLY grid's cells are ≈ 18.8 × 25 pt (MONO's are 37.8 × 25). Is a finger accurate enough to land on the cell it means, and to stretch a note across columns without catching the next column? Are the lane arrows (sized from the cell) readable at ≈ 12 pt?
- **POLY RIFF — the drag (2026-10-29):** touch an empty cell, drag sideways: does the note follow the finger both ways? Touching a long note and dragging — does the near end move as expected? Does lifting without moving (removing a note) ever happen by accident while trying to start a drag?
- **POLY RIFF — the control (2026-10-29):** the MONO | POLY control fills the row the four boxes had (20 pt tall, 14 compact). Easy to hit? Is the long-press CLEAR discoverable enough (there is no visible CLEAR any more)?
- **POLY RIFF review — long notes and PLAY (2026-10-29):** a POLY note of length 8+ on a lane with a sparse rhythm and a restart chain should ring to its last hit (not a fraction); switching a lane's PLAY off while a long POLY note rings should silence it at once; with ADV STEP and a melody restart the note ends at the restart. All three are off-device-proven (engine tests) — listen once in AUM.
- **POLY RIFF — reverse + chord arrows (2026-10-30):** set the riff direction to REV with a note held across most of the grid (say columns 2–15): it should strike when the arrow reaches the RIGHT end and sound exactly as long as it does forward. A chord (several notes on one column) should show an arrow on every one of its notes while it sounds — check the arrows are legible two or three stacked in an 18.8 pt column, that lane numbers on them don't collide, and that the tint under each flares. PENDULUM / PING-PONG still strike a held note at its left end only.
- **POLY RIFF — PENDULUM / PING-PONG ends (2026-10-30):** hold a note across most of the grid and set a lane to PING-PONG (`><`): it should strike when the walk reaches the note's LEFT end going up and again at its RIGHT end coming back — never silent for half a cycle; the chord arrows follow (a chord's arrows stack on the notes it strikes at that end). PENDULUM only arrives from a loaded document or a random-mode throw (its turn strikes both ends' notes).
- **CHORD CANON — the sound (2026-10-31):** CHORDS on with a four-chord progression; give lane 2 a DELAY of 1 BAR and lane 3 a DELAY of 2: the same chords should arrive one and two bars late (suspensions against lane 1), and a single lane at a long delay with the rest at 0 should read as a harmonic echo. Then UNIT = PASSES with lanes of different STEPS (5 / 7 / 11 / 16): the chord changes should phase against each other. SLIP 10–20 %: a loose, human drift where a lane now and then holds the old chord one chord step longer and is back at the next change.
- **CHORD CANON — ENTRY (2026-10-31, debug build only):** in the settings sheet's CLOCK tab, CANON ENTRY: WRAP (a delayed lane opens on the end of the progression), CHORD 1 (it holds the first chord until its turn), WAIT (silent until its turn). Play from beat 0 each time. Which is musical? Release builds are fixed at WRAP until you say.
- **CHORD CANON — the row (2026-10-31):** the CANON row on the LISTEN tab (DELAY · SLIP · UNIT) — are the three steppers' ‹ › zones (30 × 36 pt, inside each stepper) comfortable, and with a RHYTHM or PITCH sub-panel open (rows squeezed to ~30 pt)? Do the existing PITCH-panel steppers (INTERVAL / OCTAVE) take a tap on their right-hand ›? Does the half-strength dim read as "no effect" when CHORDS is off or PITCH is SHADOW / ECHO, and is the missing reason line a problem? Does the footer still fit on the 301 pt card with no sub-panel open?
- **CHORD CANON — incoming MIDI (2026-10-31 follow-up):** MIDI IN only (CHORDS / KEY / PICK off). Hold a chord on lane 1 and give lane 2 a DELAY of 1 BAR: play C, then F a few bars later — lane 2 should play C until a bar after you changed, then F, and keep playing F for a bar after you let go. Try UNIT = STEPS with a small delay (a flam-like echo of what you hold), and SLIP 10–20 %. With CHORDS and MIDI both on (ADD) a delayed lane mixes the chord a bar late with the notes you hold now.
- **CHORD CANON — the note names (2026-10-31):** the riff panel's note-name column shows the live pool; a delayed lane's ranks name different pitches. Is that confusing in use?
- **SAME-NOTE GAP GUARD (2026-10-31):** default ON, toggle on the settings sheet's CLOCK tab ("SAME-NOTE GAP", ON/OFF). (1) The engine is proven to only SHORTEN a MONO riff note whose next hit repeats the same pitch, and only when the host buffer is large enough to need it — but LISTEN on-device in AUM at a large buffer: a riff with two of the same note in a row (or EVERY > 1 holding one note over consecutive hits) should no longer clip/stick that note downstream with the guard ON, and should sound identical to before with it OFF at a small buffer. (2) Check the toggle's look/feel on every iPad (segmented ON/OFF, VoiceOver "Same-note gap … on/off") — zero macOS test reach. (3) Confirm it is kept across a preset load. KNOWN LIMIT (not engine-fixable): a DIFFERENT-pitch note hanging from coarse host MIDI delivery is NOT addressed — that is the general host-buffer case (lower AUM's buffer); only the same-pitch collision is guardable engine-side.
- **GENERATOR SILENCE-LEAK FIX (2026-10-31):** the Kernel's PLAYING silence-leak watchdog (`playingSilenceLeak`, reason 2) used to force-close every Euclideous voice via `allNotesOff` once per debounce (≈ 2 bars at 120 BPM) for a KEY/CHORDS/PICK document with NO live MIDI held — it assumed every voice descends from live input, but Euclideous GENERATES. Symptom (Paul's reel): the first note of every other bar rang ~2 bars (the off landed before the next on, so it never closed), and the reel tape baked in a spurious off at the window boundary. FIXED: the Router now publishes `euclideousSourcePresent` (its own per-window source guard) and the Kernel counts that as input present, so the empty-input clock never runs out for a generator. Off-device proven: the sim repro (real Kernel) now closes zero voices via the watchdog and the tape records every gate-off at its true time; golden byte-identical; alloc PASS; RouterTests + the new `PlayingSilenceLeakTests` green. **On-device: LISTEN in AUM — a KEY or CHORDS Euclideous patch with NOTHING played in (host PLAYING) must hold steady for many bars with no periodic note cut / long note (previously the glitch recurred every ~2 bars, always at the same pattern point). Try a few step rates (the debounce = max(1 s, 4 × step columns), so the old cut period moved with the rate).** Also re-record a reel pass of such a patch and confirm no 2-bar-long notes in the pass browser / export.
- **RATE grid on a fresh session (2026-11-01):** on a NEW session lanes 3 and 4's RHYTHM tab must light 1/16 · straight (they used to light 1/2), and lanes 1–2 their own 1/8 and 1/16; tap a division on lane 3 and confirm it keeps the straight feel. Open the LOCK card for lane 3 and confirm its summary row reads 1/16.
- **POOL HOLD (FREEZE, 2026-11-01):** a new per-lane FREEZE stepper under the CANON row's DELAY on the LISTEN tab (0…8 bars or LOCK). Engine proven off-device (golden byte-identical with every FREEZE 0, alloc PASS, `PoolHoldTests` + the PortsStress canon+FREEZE fuzz). Device-owed: (1) FREEZE 2 and 4 by ear over a live chord-per-bar progression — the lane's slower harmonic rhythm feels intended, and a take at a bar boundary never clicks or sticks. (2) The draining bar reads at a glance in AUM, both orientations, in all four lane colours; the value dims to 60 % while a hold runs and the lock glyph is legible. (3) Dragging the ‹/› through 8 into the lock and back under a finger; a tap on the lock → 0; a long-press setting all four lanes (and one undo returning all four). (4) The LISTEN rows now draw ≈40 pt (was 44) to fit the 6th row — confirm nothing feels cramped on the smallest iPad, in both orientations. (5) Reduce Motion: the draining bar reads the 30 Hz poll in both cases; the ferry's "once per beat under Reduce Motion" throttle is NOT implemented (a minor follow-up, flagged).
- **POOL HOLD (FREEZE) — adversarial review follow-ups (2026-11-01):** (a) FIXED before this note: a long-press on a ‹/› zone used to also step that lane (`.simultaneousGesture` + per-zone `.onTapGesture` double-fired) and the centre LOCK→0 tap area was 0-wide — now one EXCLUSIVE long-press/tap per zone and a flexible centre; device-check that a quick ‹/› tap steps, a 0.3 s press anywhere sets all four (one undo), and a tap on the lock reads 0. (b) KNOWN LIMIT (shared with CHORD CANON's bar clock): a time-signature change mid-hold skews the bar count (`boundariesSinceTake` is counted on the host bar clock from the take bar, not re-anchored on a meter change) — rare; not fixed. (c) OPEN FOR PAUL: FREEZE on a SHADOW/ECHO-pitch lane (or with no source on) is inert — the CANON row above it dims + captions for that case, FREEZE does not; the ferry says "no explanatory text", so a silent dim (no caption) is the only consistent option — left undone pending Paul's call.
- **MIDI IN — OCTAVES IGNORE by ear (2026-11-01):** with a keyboard, play a chord high, then the same chord two octaves lower, then inversions: the grid's register should feel like the lane's own (KEY's C3 octave), the POOL block should read the same notes (E G C → "E3 G3 C4"), and an inversion played high must not make the pool jump. Switch OCTAVES to KEEP in the new MIDI IN editor (tap the MIDI IN content) and confirm it sounds exactly as before. The chips read "E G C" under IGNORE, "E4 G4 C5" under KEEP.
- **MIDI IN — ROOT (2026-11-01):** over a running CHORDS (+ KEY) progression play a bass line under it, and separately feed one note per bar from a host sequencer: the whole pool should follow the lowest held note (C3 = 0, D3 = +2, a low G2 = −5, a C an octave up = +12 — RAW, also under IGNORE: a high D5 is +26), latch when you let go, and chord changes land without clicks. Check COUNT reads the signed number and the one root chip lights while a note is held. MIDI IN off or MODE back to ADD/REPLACE must return the pool to 0 at once; a preset load too.
- **MIDI IN — row at 343 and the chips (2026-11-01):** MODE is now ADD · REPLACE · ROOT (148 pt wide): at the narrow layout the MIDI row's CONTENT is 31 pt, so the chips hide and only the chevron shows — confirm nothing clips or overlaps the MODE container and the chevron is still tappable; at the 448 pt panel three chips (30 pt each) fit the 100 pt, and the new 30 pt chip reads fine with "C♯4"-length names.
- **MIDI IN — "+n" overflow and the editor (2026-11-01):** play 5–7 notes under IGNORE/KEEP and check "+n" sits where the next chip would be; open the MIDI IN editor (2 above / 6 below, OCTAVES label column, IGNORE | KEEP) then PICK then KEY — only one open at a time, the chevron turns, the open border shows; with the editor open the panel is 4 pt taller than before for every editor (the layout now counts the VStack gap).
- **AU host icon (2026-11-01):** in AUM's plugin list "Outlier MIDI: Fourfold" shows the Canon icon (dark square, four coloured lane rows). The extension now carries the icon itself (before, it had none and relied on inheriting the app's — never confirmed). If it still looks wrong: (1) look for a SECOND app called "Fourfold" on the iPad — the pre-rename build (bundle `com.paulbarrett.Fourfold`, no icon) — and delete it; AUM lists it as "Fourfold: Fourfold" and an AUM session saved against it loads IT, not the new plugin; (2) quit AUM completely and relaunch (it caches plugin info); (3) otherwise note exactly what AUM shows (blank / generic / the old icon / cropped) and at which list.
- **AU host icon (2026-11-01):** a TestFlight / App Store upload validates with the icon inside the app extension (the extension's `Assets.car` is new) — confirm no icon-related validation error on the next archive.
- **LISTEN AVOID — the hole punch by ear (2026-11-01):** AVOID is now a TIME-based mute, not a pitch filter. On the LISTEN tab set a lane's PITCH to AVOID pointing at a source lane, then run both: the AVOID lane should go SILENT on exactly the hits where the source strikes at the same instant and play normally on its other hits (try two lanes at the same rate/pattern → fully silent; different patterns/rates → only the coincident hits drop). Confirm pitch no longer matters (transpose either lane — the holes stay where the TIMES coincide). Mute/solo the SOURCE lane → the holes should disappear (a silenced source isn't "sounding"). KNOWN v1 gaps to eyeball: (1) a source hit on a riff REST (SKIP) still punches a hole; (2) the LANES roll / lane strip still DRAW the muted hit (no hole shown) — the sound is right, the picture isn't. UI: the AVOID button hint now reads "MUTE ON SAME HIT".
- **Output names (2026-11-01):** in AUM the Fourfold MIDI outputs list as All, Out_A, Out_B, Out_C, Out_D (in that order) — and a session saved with the old names (A, All, B, C, D) still routes each output to the same place, or needs re-connecting (note which). In another app's MIDI source list the standalone app's ports read "Fourfold All", "Fourfold Out_A" … and a connection you had made to "Fourfold A" is still there under its new name. VoiceOver on the PORTS tab reads "Out A, channel n".
- **ANSWER — fit (2026-11-02):** the ANSWER tab and the POOL tab fit the lane card with nothing clipped in both orientations, on the iPad mini and a Pro: FOLLOW, RHYTHM, PITCH, TRADE (+ the INTERVAL / OCTAVE panel and the CYCLE row) — the worst case is rows at the 30 pt floor and the panel at 39, which leaves the two-line mode buttons (name + caption) tight; read "MUTE ON SAME HIT", "TAKE ITS SETUP" and "TRADE PLACES" at the narrowest card. The RHYTHM strip (DELAY · FEEL · SPEED · DIRECTION in one 38 pt row, captions dropped) and the 103 pt upper zone under it (was 145): HITS / STEPS / OFFSET / TILT still readable and draggable; the STEPS picker and the restart editor cover the strip. **Short windows:** the worst case needs a 228 pt body (the reference card has 229); the standalone app on an iPad mini landscape sits under its transport bar and leaves ≈193, so with the INTERVAL / OCTAVE panel AND a CYCLE row showing the body does not fit — it then SCROLLS (rows are never squeezed below 30 pt, ferry §3) and the CYCLE row is one swipe up. Check the swipe feels right and nothing else in the card steals it; in AUM the plugin window is taller.
- **ANSWER — the switches (2026-11-02):** the pill switch reads as ON and OFF, not as a mode, in all four lane colours (the on track at 35 %, the knob at the trailing end); an OFF row's remembered mode keeps its faint border and a tap on any mode button of an off row switches it on; the CYCLE button's "repeat" glyph reads as a loop. The WITH stepper's ‹ › are 28 pt zones (not 44): check they are easy to hit beside BORROW.
- **ANSWER — CYCLE and TRADE by ear (2026-11-02, AUM):** a PITCH SHADOW lane with CYCLE (2 bars) doubles its source for two bars, then plays its own walk, from where the walk would be; a RHYTHM COPY with CYCLE alternates the source's hits and its own; PASSES count the borrowed pattern's laps (lane 2 COPY lane 1, EACH 2 PASSES). BORROW: lane 4 plays lane 2's line through its OWN synth, octave and velocity every other pair of bars; SWAP between two DIFFERENT synths feels like trading — the two instruments exchange lines on the bar; no clicks, no stuck notes at the boundary (long gates, TIE, ratchets, ROLL / RUN, a trade switched on and off mid-note), including with a host buffer at 1024 / 2048 and with HOCKET lit on the traded outputs.
- **ANSWER — the phase bar (2026-11-02):** it reads at a glance mid-performance (half A in the source's colour for a cycling row, half B in the WITH lane's colour for TRADE), the white playhead sweeps smoothly and restarts every cycle; with Reduce Motion it moves in quarter-unit steps; transport stopped: at 0. A SWAP pair shows the same phase on both cards.
- **ANSWER — the RHYTHM strip over the card (2026-11-02):** while RHYTHM is COPY / FILL (no CYCLE) the strip on top plus the dimmed controls and the centred "RHYTHM FOLLOWS LANE n" card reads as "following, adjustable", not "broken"; DELAY 2 gives a two-step answer; USE MY OWN switches RHYTHM off; with CYCLE on the body is live and edits the lane's own rhythm.
- **ANSWER — the lane strip during a trade (2026-11-02):** while a lane trades (phase B) its header strip draws the WITH lane's chips and keys (what it emits); the riff panel's arrows keep each lane's own walk — check that reads fine, or whether the arrows should follow too.
- **POOL — NOW as rank chips (2026-11-02, supersedes the line above):** eight chips, ranks 1–8 left to right, the notes the lane is using (received bright, octave copies dark, the corner rank number, the lit bar on the ranks its last hit struck); they draw at 60 % while FREEZE runs or KEEP holds with the pedal down; an idle lane (no hits) shows its pool through its own sources; while the transport is STOPPED they hold the last pool. Check the corner numbers read at a glance at the iPad mini's NOW height (on a short body the number is dropped, never the label).
- **POOL — a real sustain pedal on KEEP and STACK lanes (2026-11-02, AUM):** with SUSTAIN on lane 2 = KEEP and lane 4 = STACK over a running CHORDS progression: pedal down during a chord — lane 2 stays on it through the changes (PEDAL lit, NOW dimmed), pedal up — it rejoins from its next note; lane 4's NOW fills with the union of every chord while the pedal is down and drops back to the current chord on the up edge. The edges feel immediate; nothing clicks or sticks; a note sounding across an edge ends at its own pitch. Also: the pedal still reaches the synths downstream exactly as before (CC64 is forwarded unchanged).
- **POOL — STACK over a running progression for 8 bars (2026-11-02):** hold the pedal for eight bars of a changing CHORDS (+ KEY) progression and listen to the lane's pool grow; the cap is 128 notes, so the "oldest notes leave first" rule cannot be heard in practice — confirm that is fine, or whether STACK should cap at fewer notes (the pure function takes the cap as a parameter).
- **POOL — per-lane SOURCES with REPLACE while playing live (2026-11-02):** panel: MIDI IN in REPLACE, CHORDS and KEY on; lane 3's MIDI IN toggle off: play the keyboard — lanes 1, 2 and 4 follow the keys, lane 3 stays on its chords and key, through the release and with nothing held. A toggle switched off in the sources panel dims on every lane at 40 % but still toggles.
- **POOL — the rank chips and the picker in all three places (2026-11-02):** the NOTES keys, NOW and the riff grid's labels read as the same chip in both orientations on the mini and a Pro; the label column is 48 wide now (the grid's cells are 2.25 pt narrower, POLY's 1.1) — check the grid still feels as before; the picker's 2 × 2 dots (7 pt, reaching down over the gap under the MONO | POLY row) are legible and a tap anywhere in their blank steps lane 1 → 4 → 1 — and that the MONO | POLY control, now starting at the grid's left edge, is still easy to hit. The grid's label no longer glows per strike from any lane (the lit bar follows the picked lane).
- **POOL — SUSTAIN's "TAKE NOTHING NEW" (2026-11-02):** 16 characters in a 92 pt button at the reference width truncate ("TAKE NOTHING N…") like ANSWER's "MUTE ON SAME HIT" — read it at the narrowest card.
- **MUTE TAB — the rename + per-output mute (2026-11-02; UI device-owed, engine proven off-device):** the bottom-right panel's first tab now reads **MUTE** (was LANES), and its four blocks are OUTPUTS **A · B · C · D** (top→bottom, each in its output's accent). (1) **By ear:** mute an output's cells and confirm EVERYTHING routed there goes silent at those times — including a part re-routed in from another lane (card-back routing) — while its other routed outputs keep sounding and ALL carries only the unmuted outputs. (2) **The ◀ / ▶ pass rail** (left of each block, in the old RATE-box frame, 38 pt wide): the output letter sits over a ◀ N ▶ stepper with a "PASS" caption — **N (1…8) is how many passes the 16 cells SPAN** (Paul 2026-11-02: the cells divide the window, so at 1 pass each cell is a 16th of a pass, at 8 passes each is half a pass); ◀ disabled at 1, ▶ at 8; one tap = one undo step; check the arrows are hittable and nothing clips at the narrowest lane height (34 pt) or on an iPad-mini-width panel — **the rail layout and arrow fit are a disclosed judgment call, no design given.** (3) **The roll** behind the cells is the REAL MIDI that left on that output (pitch-positioned, fixed 36…96 range → block height, DEVICE-OWED look) — confirm it matches what you hear per output and that a muted cell shows up as the gap it creates. The window is now `passes × the home-lane pass` (≤ 8 passes), so it fits the roll's ~64-beat history for a normal lane; a SLOW lane at a high pass count (e.g. a 16-step lane at 1/4, 8 passes ≈ 128 beats) can still outrun it — the older cells draw empty and it refills at the window boundary. Confirm that edge is acceptable. (4) **Old per-lane mutes are NOT migrated** (the 16 cells now divide a 1…8-pass window, a different thing from the old per-lane cell size): load an OLD session/preset that used the per-lane mute — it keeps SOUNDING (the per-lane strike gate is still live) but does NOT appear in the new per-output MUTE tab; re-set it there. Confirm that's acceptable (nothing is silently silenced; it's just not shown). (5) **Known limit (Paul's call, flagged):** a note already sounding when an output's cell mutes mid-note is NOT cut — it rings to its natural end (the old per-lane mute cut it); rare. VoiceOver: a cell reads "Output A cell 3, sounding/muted"; the rail reads "Output A showing N passes".
- **TWO CHORD GRIDS — the SOURCES row's five toggles (2026-11-03):** POOL tab, every lane card, both orientations, the mini and a Pro: MIDI IN · CHORD 1 · CHORD 2 · PICK · KEY fit with no truncation ("CHORD 1" at the narrowest card scales down slightly rather than clipping), CHORD 1 and CHORD 2 are never lit together, tapping the lit one puts chords out for the lane, and a source switched off in the sources panel dims BOTH chord toggles to 40 %.
- **TWO CHORD GRIDS — by ear (2026-11-03):** write two different progressions (CHORDS popup tabs 1 and 2, ideally different step counts and rates), put lane 1 on CHORD 1 and lane 3 on CHORD 2: each lane follows its own progression on its own clock; add a CANON delay, FREEZE and SUSTAIN to the CHORD 2 lane and confirm they act on grid 2's chords. Load an old session that had four progressions and confirm it sounds as it did (the playing one is now tab 1) and that tabs 3–4 are gone.
- **TWO CHORD GRIDS — the CHORDS popup (2026-11-03):** two tabs, no play triangle; the selected tab only means "editing"; long-press COPY on tab 1 / PASTE on tab 2 makes a variation.
- **RATCH TAB REDESIGN (2026-11-03; UI device-owed, engine proven off-device):** the bottom-right panel's RATCH tab was redesigned for step-count clarity and gained a per-emitter RESTART. (1) **The strip ("too gray" fix, all colours/sizes device-owed):** the active steps now carry a baseline ruler under exactly the STEPS length, beat-group shading in fours, a brighter current step and a 3 pt rest dot — confirm at a glance you can tell how long each emitter's pattern is, at every iPad width and on the mini, and that the shading/ruler aren't noisy. (2) **The six stacked cells (STEPS · HITS · OFFSET · CHANCE · STRIKES · RESTART):** label over a 12 pt value; confirm nothing clips at the narrowest card (iPad mini) and the long labels ("RESTART", "STRIKES", "CHANCE") truncate — never the value — and the 12 pt number is legible. The landscape card is only ~28 pt tall for the readout row, so confirm the stacked label+value+progress don't collide. (3) **RESTART by ear:** set an emitter ON with CHANCE below 100 and a RESTART of e.g. 2 bars — the ratchet pattern should repeat exactly every 2 bars (a loop), and FREE (0) should run on endlessly as before; confirm the strip's current-step highlight jumps back to step 0 on each N-bar line. (4) **RATCH UI tests** (`FourfoldStackBudgetTests`, `FourfoldAccessibilityTests`, `FourfoldTapTests`) need a run on the simulator before landing — no edits were needed (they address cells by their unchanged accessibility labels), but the extra cell per card and the stacked layout are unverified against the 1 MB stack budget and the accessibility audit.
- **MIX ROWS — signal flow at a glance (2026-11-03):** MIX reads as pool → rhythm → part → shape → emitters, left to right, and four lanes' values compare by scanning down a column (VEL / GATE / TRANS / OCT, the A–D circles). Nothing else on the page should need explaining.
- **MIX ROWS — the rhythm strips (2026-11-03):** each strip reads as the same Euclid lane as on the card (same hits, same current step), and calm — no flicker at fast tempos. NOTE the hit numbers are the card's riff-column numbers, so they step up each pass; say if you want plain 1, 2, 3 (a one-line switch, `EuclideousMixStripLabelMode`).
- **MIX ROWS — the pool chips (2026-11-03):** the eight chips at about 10.5 pt tall are legible (rank 7 pt left, note name 7 pt right), and the lit chip follows the note sounding — including ratchets, rolls and runs.
- **MIX ROWS — the sliders (2026-11-03):** on 62 pt tiles a horizontal drag is easy to start without touching the neighbour; the value moves relative to where the finger went down; TRANS and OCT snap cleanly; a double tap resets; a vertical swipe does nothing.
- **MIX ROWS — the A–D toggles (2026-11-03):** four 30 × 44 targets side by side are easy to hit (the audit's hit-region rule is the accepted type).
- **MIX ROWS — lines and emitters (2026-11-03):** a line brightens while a note passes and an emitter fills while any note leaves through it, without being noisy at fast tempos; where lines cross (lane 1 riff → C and lane 3 → C) the picture is still clear.
- **MIX ROWS — performance (2026-11-03):** four lanes running, the rolls and lines stay smooth (one 60 fps Canvas per band plus one for the lines) at no noticeable CPU cost; the page is paused 1.5 s after a stop.
- **MIX ROWS — MIX STRIP (2026-11-03):** Settings → CLOCK (a dev build): FIT against ALIGNED — Paul to choose the default.
- **MIX ROWS AMENDMENT 1 — staccato lines (2026-11-04):** with staccato hits (GATE about 30 %), the lines pulse visibly with each note and settle back between notes.
- **MIX ROWS AMENDMENT 1 — sounding-rank rows (2026-11-04):** the tinted rank rows (lane100 @ 10 %) make a lit chip easy to find in the rolls without looking like notes. While lane 1's riff plays F3 (rank 4), row 4 of its riff roll is tinted as chip 4 lights.
- **MIX ROWS AMENDMENT 1 — calm strips (2026-11-04):** the no-number MIX strips (#25272D empty, #2E3138 current-empty) read as calm and still as the same Euclid lanes as on the cards; a lane with no hits dims everything below its top row to 42 % and recovers with its first hit; the emitters show no light.
- **MIX ROWS AMENDMENT 1 — pool chip text (2026-11-04):** chip text at 8 pt (rank 5.5 raised 2, left-aligned 5 in) reads cleanly, flats included, and matches the riff grid's labels in style; the lower-right panel shows no instructions on any tab.
- **RESTART UNITS — touch targets (2026-11-04):** the 18 × 24 source squares and the 40 × 24 unit chips in the restart editor are comfortable to hit with a finger (the audit lists the squares at 16 × 21 and the close button at 25 × 18 as under 44 pt — accepted type, the spec's sizes).
- **RESTART UNITS — switch and WITH RHYTHM (2026-11-04):** the 34 × 20 switch and the 52 × 32 WITH RHYTHM button read clearly at size (off / on / dimmed-with-links-kept states).
- **RESTART UNITS — tile marks (2026-11-04):** the 7 × 7 source square and the link glyph on the RHYTHM / MELODY tiles are legible in all four lane colours, and the tile name still reads on a narrow card (it truncates after the unit drops).
- **RESTART UNITS — riff-first and isorhythm (2026-11-04):** a RIFF-counting rhythm chain (riff first) and a melody chain whose length differs from the rhythm's (isorhythm) sound as the tiles' strips and the riff footers predict.
- **RESTART UNITS — a cross-lane RIFF restart (2026-11-04):** lane 1's rhythm counting lane 2's riff completions restarts cleanly even when the completion falls inside a step (no click, no doubled or dropped hit).
- **RESTART UNITS — schedule rebuilds (2026-11-04):** editing a restart (unit, source, link, switch, WITH RHYTHM) or a pattern during playback causes no glitch, stall or stuck note — the schedule is rebuilt on the main thread (up to ≈ 0.5 s in Debug for a document with no short period). Also: on an iPad mini in portrait (744 wide) the editor's top row is 6 pt short of its 262 pt — check nothing overlaps.
- **CHORDS PAGE — the full-screen page layout (2026-11-04):** the page over the four lane cards at each iPad and orientation — both grids (GRID 1 / GRID 2) side by side reading clearly, the 36×26 unit / 25×26 rate / 18×26 lane-square chips and the lane strip's 22×19 (28×32 hit) "1"/"2" buttons comfortable to hit, 18 rows at 16 columns (≈18.9 pt cells) still tappable, the step strip reading as a playhead. No macOS test reach; `ChordsPageLayoutTests` pins the geometry only.
- **CHORDS PAGE — RIFF / LOOP advance by ear (2026-11-04):** ADVANCE RIFF on a riff-first lane changes the chord in phase with that riff; ADVANCE LOOP on a bar-restarting lane changes on the bar line (not half a beat before); RESTART BAR 4 on a 6-step grid plays columns 1–4 and goes back — all with no stuck or doubled note at the change.
- **CHORDS PAGE — the lane strip chord name (2026-11-04):** each card shows the chord its lane hears now, and tapping 1 / 2 lights the matching POOL-tab chip. KNOWN: the name does not yet apply the lane's pool DELAY (a follow-up in `Docs/pending-tasks.md`).
- **RESTART UNITS REVIEW — headless meter (2026-11-04):** with the plugin UI CLOSED in AUM on a 3/4 (or 7/8) song, a lane counting riffs / another lane's passes / hits restarts at the right moments (the AU's own timer hands the schedule the host's bar length); a document left running past ≈ 30 minutes (bar 1024 at 120 BPM) keeps its restarts.
- **RESTART UNITS REVIEW — triplets (2026-11-04):** a lane at a triplet rate (1/8T, 1/16T) with RIFF-first or an isorhythm HIT chain never loses the first step of a new pass — listen to its downbeat across several restarts.
- **RESTART UNITS REVIEW — lock + restarts (2026-11-04):** with LANE LOCK on one lane and another lane on a new restart unit, the snap-back of the locked lane does not make the other lane's restarts vanish for a moment.
- **RESTART UNITS FIX 1 — WITH RHYTHM with the rhythm off (2026-11-04):** on E(3,8) at 1/8 with WITH RHYTHM on and the RHYTHM restart off, the riff plays 1 2 3 every pass (not 1 2 3 | 4 5 6 | 7 8 1), the melody tile dashes columns 4–8 and its outer fill runs to the next loop; on a 7-step lane the riff restarts every 3.5 beats in step with the loop, and a loop never lands a beat late or early against the lane's own pass start.
- **RATCH EXPAND — collapsed cards (2026-11-04):** the RATCH tab's four cards now read STEPS · HITS · OFFSET · STRIKES with a sliders "config" button on each right edge; the strikes cell shows "×3" (FIX), "×2–4" (RANGE) or "×VAR" (HIT); on an iPad mini the four cells + the config button still read clearly and the strip is not cramped. The collapsed STRIKES cell is a master drag (FIX moves the count, RANGE slides the MIN…MAX window, HIT is inert).
- **RATCH EXPAND — the expanded editor (2026-11-04):** tapping a config button fills the panel with that one emitter — the A–D disc column (tap to switch), a big strip, the value row (STEPS · HITS · OFFSET · CHANCE · RESTART + a collapse button), the STRIKES block (FIX · RANGE · HIT segmented; FIX a count cell, RANGE MIN/MAX +/− steppers, HIT a per-hit hint) and the GAP block (FIT · 1/8 · 1/16 · 1/16T · 1/32). Check the segmented pills, the MIN/MAX steppers (26 pt glyphs) and the collapse button are comfortable to hit, and the blocks don't clip at the mini's height. (CUT · SPILL is hidden — §0.2, SPILL falls back to CUT this build.)
- **RATCH EXPAND — HIT per-hit counts (2026-11-04):** in HIT mode, tapping a hit on the expanded big strip cycles its count 1 → 2 → 3 → 4 and the bars under that slot grow; confirm the tap lands on the right slot and the audible strike count follows. (A per-slot drag — set the count by vertical travel — is a possible refinement; this build uses tap-to-cycle.)
- **RHYTHM direction arrows (2026-11-05):** the RHYTHM tab's backward / ping-pong / forward buttons now draw the same arrow icons as the RIFF tab — confirm they read clearly in all four lane colours, selected and not, and match the RIFF tab's look.
- **RIFF v2 — the arrow buttons (2026-11-05):** the 38.67 × 44 backward / ping-pong / forward icons are comfortable to hit and read clearly in all four lane colours, selected and not.
- **RIFF v2 — the mini-grid on the toggle (2026-11-05):** the 5.4 pt 8×8 grid in the wide riff toggle reads on all four lane colours (lit notes, the 32 % past-LEN / never-played dim).
- **RIFF v2 — the ADVANCE EVERY key (2026-11-05):** "ADVANCE EVERY" fits on the stepper's key line at both references (report truncation rather than shrinking).
- **RIFF v2 — the two bands (2026-11-05):** the MOVE and NOTES bands read as two groups at a glance, on and off; turning the riff off dims everything but the toggle to 42 %, bands' frames included.
- **RIFF v2 — FLIP NOTES (2026-11-05):** the mirror icon + two-line "FLIP"/"NOTES" label reads and matches FLIP HITS closely enough; NOTE the label is §5.2's 11 pt / leading, not FLIP HITS's actual 8 pt / centred (a reported discrepancy — tell me if it should instead copy FLIP HITS exactly).
- **POLY RIFF debug-only (2026-11-05):** on a RELEASE / TestFlight build the riff panel's mode control shows MONO only (no POLY segment) and MONO's long-press still offers CLEAR; on a debug build MONO | POLY both show and toggle. (The simulator only ever runs Debug here, so the release-hidden state is a real-build check.)
- **RATCH EXPAND — strike GAP and variable strikes by ear (2026-11-04):** FIT sounds exactly as before; a fixed GAP (1/8…1/32) spaces the strikes evenly at that musical unit (shorter steps drop the overflow — CUT); RANGE gives a different count each ratcheted hit (seeded, replay-exact); HIT plays each hit's own count. Defaults (FIX ×3, GAP FIT) are bit-identical to today (golden unchanged).
- **MIX v2 — riff vs notes (2026-11-05):** the two rows of a part read apart at a glance from the lighter / darker plates and the fork alone — no labels, no colour difference between the parts.
- **MIX v2 — stacks (2026-11-05):** the eight-rank stacks read as "the pool, filtered" and do not look like menu icons; a lit cell (4.25 pt tall at the reference, lane100 with a 4 pt glow) is visible from arm's length, and a silent note's 1 pt outline is readable; the unlit cells (#2A2C33 on the riff plate #1E2025) are not lost against it.
- **MIX v2 — the strip (2026-11-05):** the framed rhythm strip is the most prominent thing in each band; HITS and STEPS read clearly at 12 and 6 pt over the A–D column; the play tile (56 × 30) reads as the card's play button.
- **MIX v2 — palette and toggles (2026-11-05):** the panel feels calmer than the MIX rows build (lane colour only on the strips, toggles, stacks, slider markers, A–D rings and lines); FILLED against OUTLINE toggles (dev Settings → MIX TOGGLES) — Paul to choose; the dot grid / lit-note bars read in a 48 × 41 tile; a lit hocket glyph in the toggle's corner is legible.
- **MIX v2 — small targets in performance (2026-11-05):** S 26 wide, the OCT boxes 22 wide on MIX (19–28 wide on the RIFF / NOTES tabs), A–D 26 wide, the TRANS halves 23.5 tall — hittable with a performing thumb without catching a neighbour.
- **MIX v2 — TRANS (2026-11-05):** the half-tile taps feel natural; the hold repeat (400 ms, then every 150 ms) is not too fast; a double tap on the left part ends at 0 (it steps twice first).
- **MIX v2 — OCT (2026-11-05):** a drag across the five boxes is quick and does not catch the neighbouring controls; with OCT +1 the NEXT note sounds an octave up and a sounding note ends at its starting pitch (by ear, on the RIFF tab and NOTES tab too); the boxes agree across MIX, the RIFF tab and the NOTES tab.
- **MIX v2 — per-part solo (2026-11-05):** tap and hold on an S feel the same as the lane SOLO tile; a latched part solo silences every other part within one buffer and returns in time on release; a part solo and a lane solo together hear the union.
- **MIX v2 — VEL / GATE tiles (2026-11-05):** the label (10 pt) and value (13 pt) fit at the mini's V ≈ 102 / 108 and fall back to 7 / 11 pt on a narrower tile; the neutral fill and the nine ticks read; the marker is readable against the fill.
- **MIX v2 — type (2026-11-05):** 6–8 pt text (OCT, TRANS, HITS / STEPS captions, the pool chips) is legible on the iPad.
- **ONE SOLO (2026-11-05):** the lane SOLO tile's half-lit look (lane colour at 32 %, light label) reads as "one part of this lane is soloed" and is distinguishable from both off and fully lit at a glance in all four lane colours; tapping a half-lit SOLO completing it (not clearing it) feels right; soloing a lane on RHYTHM and watching both S buttons light on MIX (and the reverse) feels like one control.
- **RIFF GRID LABELS FOLLOW OCT (2026-11-05):** with lane 1's riff at OCT −2 the grid's label column reads C1…, with +2 C5…; switching the lane picker shows that lane's register; it reads naturally next to the OCT boxes and the pool chips (which stay pre-OCT) do not confuse.
- **AVOID, step-based (2026-11-06):** a lane that AVOIDs a 16-of-16 lane is silent by ear (at straight, triplet and dotted pairings, and with the source ratcheting); AVOID against a sparse source still lets the lane through in the source's gaps; the button's new hint "MUTE ON ITS HITS" reads sensibly and fits the narrow card.
- **RESTARTS EDITOR V2 — the whole editor is UNRUN this session (2026-11-06):** NO iOS simulator runtime is installed, so NOTHING below ran — the `FourfoldTapTests` restart flow, the `FourfoldScreenshotTests` restart screenshots, the `FourfoldAccessibilityTests` restart audit and `FourfoldStackBudgetTests` (which walks the editor) are all owed on the device/simulator. The pure frames, edit core, timeline and VoiceOver strings ARE covered by `RestartEditorUITests` (macOS, 18 green); the items below are the parts no off-device check reaches.
- **RESTARTS EDITOR V2 — layout/looks (2026-11-06):** the FREE pill (40×24, lit when inactive), the link ROW between the sections (the 34×20 link button in the label column + the tie line that lights the lane colour with WITH RHYTHM on), the count chips (44×28, #343841 over the 1pt #121318 drop edge, 15pt value) and the 28pt + box, the reordered unit chips (RHYTHM PASS·BAR·RIFF / MELODY HIT·PASS·BAR), the lane-colour-@30%-no-outline selected chip, the brighter timeline (34%/16% shades, white mark + ring) with its unit-only axis, and the 42% FREE dim — all read correctly and legibly at the sizes the page gives the editor, in both orientations, on the mini.
- **RESTARTS EDITOR V2 — gestures (2026-11-06):** a count-chip TAP steps the value and wraps 8→1; a vertical DRAG sets it live (6pt to begin, 12pt a step, up increases) and feels right and wins over any page gesture behind it; a LONG PRESS (≈0.5s) removes a link but never the only one; the whole drag is ONE undo step. Every FREE-row edit (unit, source, count-chip tap/drag, +) turns the chain live in one step and the FREE pill unlights.
- **RESTARTS EDITOR V2 — §1 engine by ear (2026-11-06):** a WITH RHYTHM lane re-aligns as test 26 pins — e.g. E(5,8) rhythm BAR[2] melody HIT[3] WITH RHYTHM has every even bar begin the melody fresh (pass 2 sounds like pass 0). Proven even by the unit tests and golden byte-identity, but confirm it sounds right in AUM.
- **RESTARTS EDITOR V2 — VoiceOver (2026-11-06):** the FREE pill reads "Rhythm free, on/off" and toggles; the count chip is ADJUSTABLE (swipe up/down steps the ladder, clamped) and offers a "Remove link" action; the link row reads "Melody restarts with the rhythm, on"; the old switch / WITH RHYTHM button are gone from the rotor.
- **INPUTS + HARMONY — HARMONY at a glance (2026-11-06):** the key reads as the first thing to touch (a 24 pt title, twelve large root keys, one row of scales); the page does not feel busy with both grids, the pills and the bottom band.
- **HARMONY — root keys and scale chips (2026-11-06):** both are comfortable under a finger in portrait and landscape; the 7.5 pt scale labels (HARM MIN, CHROMATIC …) read at 53.95 pt wide; where the scales would wrap (a block narrower than 640) the two rows of 7 + 6 look right.
- **HARMONY — pills and popovers (2026-11-06):** a pill is easy to open and obvious to close; the popover reads over the grid; a tap on the other pill switching popovers and a tap on EDIT closing a pill popover both feel right; the rate chips at 24.4 pt and the lane squares at 17.7 pt in the popover are not cramped; the popover's shadow shows against the grid.
- **HARMONY — grid cells (2026-11-06):** CHORDS rows (20.8 pt) and COLOUR rows (45.5 pt) at 8 and 16 steps are easy to hit; the five extra points above REST read as a separation; the playing column's wash and the lit-in-playing-column colour are visible.
- **INPUTS — per-lane MIDI by ear (2026-11-06):** with a keyboard over a running progression: lane in ADD takes the held notes, lane in REPLACE plays only them and its chord returns after the release grace, lane in ROOT moves up by the lowest held note ("+2" in its readout) and stays moved after release; no clicks at mode changes; a lane with MIDI IN switched off is untouched.
- **INPUTS — NOW pips (2026-11-06):** the 5 × 5 source pips on the rank chips are legible in all four lane colours and distinguishable per source (MIDI, CHORDS, PICK, KEY).

- **MIX — TRANS removed (2026-11-07):** each part row reads S · toggle · stack · VEL · GATE · OCT · A–D with VEL and GATE visibly wider (≈131 pt landscape); the sliders still drag comfortably and their captions/values are not cramped or cut; the row looks balanced rather than empty-ended.
- **FX tab retired (2026-11-07):** the lower-right panel reads MUTE | RATCH | VEL with MUTE wide and RATCH / VEL their usual 80 pt; the tab row looks intentional (not a gap where FX was) in both orientations on the real iPad.

- **EMITTER TOKEN — the socket cue (2026-11-07):** the key notch at 12 o'clock reads as a socket cue, not a glitch or a chipped ring, at all three sizes (22 MIX A–D, 28 RATCH / RIFF / NOTES OUT, 36 MIX emitter) on the real iPad.
- **EMITTER TOKEN — MIX and RATCH match (2026-11-07):** the four MIX emitter cards and the four RATCH toggles read as the SAME four emitters (same disc, ring-with-gap, key, letter) — not two different objects.
- **EMITTER TOKEN — muted reads as muted (2026-11-07):** a muted output is distinguishable at a glance from an unused one (dashed grey ring + grey key + grey letter, no disc, vs a solid grey ring) on MIX, RATCH, the RIFF/NOTES OUT circles and — for a routed part — the dashed lane ring; no lane colour on any emitter except while it is playing.
- **EMITTER TOKEN — the wires read right (2026-11-07):** a wire into a muted emitter reads as "wired, not sounding" (dashed, faint lane colour, stopping 8 pt short of the inlet) and distinct from a live wire; a token flares in the playing lane's colour with its inlet, no white fills.
- **EMITTER TOKEN — tap vs hold on a 52 pt card (2026-11-07):** in performance, a tap reliably mutes/unmutes an emitter and a hold reliably traces (dims the other cards, the un-routed rows and the other wires, restoring at once on release) without the hold catching a nearby row or a scroll; a slide-off still resolves by its duration.
- **EMITTER TOKEN — the narrower bands (2026-11-07):** with the emitter column at 92 pt (bandW 16 shorter, V ≈ 122.67 landscape / 129 portrait), VEL and GATE are still comfortable to drag and the band does not read as cramped.

- **PLAY RIFF / PLAY STACK — legibility (2026-11-07):** PLAY RIFF and PLAY STACK read at a glance at 44 × 44; "STACK" fits without truncating.
- **PLAY RIFF / PLAY STACK — the lamp (2026-11-07):** the triangle lamp reads as on and off in all four lane colours, and the off state reads as off, not disabled.
- **PLAY RIFF / PLAY STACK — the flash (2026-11-07):** the lamp flash reads as "this part is playing" without getting busy at fast tempos; a part whose notes go nowhere stays lit without flashing.
- **PLAY RIFF / PLAY STACK — calm (2026-11-07):** with neutral buttons and lane colour mostly on the comet strip, the cards feel calmer than with the play and SOLO tiles; losing lane SOLO and lane stop on the cards isn't missed in performance.
- **PLAY RIFF / PLAY STACK — VoiceOver order (2026-11-07):** VoiceOver reads and operates both buttons, in the order Play riff · comet · lock badge · Play stack · tab body.

- **FX / out-transpose / PENDULUM retired in the engine (2026-11-07):** a saved session that had FX cells, an out-transpose or a PENDULUM walk now plays without the first two and as a PING-PONG walk for the third — load one if you have it and confirm nothing sounds wrong (stuck notes, missing notes) and that the riff panel's direction row lights PING-PONG for the old pendulum lane.

- **MIX strip gestures + HUD removed (2026-11-08):** on the MIX tab a one-finger drag on a lane's rhythm strip adds/removes hits (up/down) and moves the offset (left/right, one cell's width per step), two fingers do it on every lane, pinch changes STEPS — the same feel as the lane cards' strip — and no readout floats under the finger on either page. Check the horizontal step distance feels right on the thinner MIX strip (it follows the MIX cells' pitch), and that a locked lane's badge still takes its own tap/hold.
- **ANSWER v2 — the four RHYTHM columns (2026-11-08):** COPY · FILL · MEET · AVOID read at a glance in both orientations, subtitles (TAKE ITS HITS / TAKE ITS GAPS / KEEP SHARED / KEEP APART) unclipped at the reference card size.
- **ANSWER v2 — the CYCLE button (2026-11-08):** the 20×14 loop button beside each switch can be hit by finger without hitting the switch (the two hit areas are ≥44 tall but only 28 / 22 wide — the 50 pt column can't give both 44 wide).
- **ANSWER v2 — the answerer cell (2026-11-08):** the dashed "LANE n / SWAPS WITH YOU" cell reads as a state, not a button.
- **ANSWER v2 — TRADE dim (2026-11-08):** RHYTHM and PITCH at 32 % under TRADE read as paused, not broken; a tap on a dimmed control turns TRADE off and acts.
- **ANSWER v2 — MEET / MIRROR / DODGE by ear (2026-11-08):** in AUM, no clicks or stuck notes; MEET keeps only shared hits, MIRROR falls against a rising source line, DODGE never plays the source's note in any octave.
- **ANSWER v2 — the card reads as a sentence (2026-11-08):** WITH lane · RHYTHM mode · PITCH mode · EVERY n units, top to bottom.

- **Tap a step (2026-11-08):** a single tap on a step of a lane's strip — on the cards and on the MIX tab — toggles that step's hit and the HITS number (slider, tab count, MIX box) follows; a drag still changes hits / offset and never also toggles. Check: the tap lands on the step you touched at 16 steps on the iPad mini (columns are ~20 pt), a quick double tap toggles twice, a lane locked to BEAT behaves, and that FLIP HITS lanes read right (the HITS number counts the pattern BEFORE the flip, as the slider always has, so adding a sounding hit lowers it). A fine-TILT lane loses its in-step positions on the first tap (hand-edited patterns have none).

- **PLAY buttons amendment 1 — the top row (2026-11-08):** the top row reads as one even band across all four cards (buttons, strip and gaps) — and note that the strip's cells are 27 of the 44 pt it reserves, so with NOTES off or no hits the buttons still stand ≈ 17 pt below the cells (`Docs/pending-tasks.md`, DECIDE).
- **PLAY buttons amendment 1 — padding (2026-11-08):** the padding feels even all round (10 on every side, 4 between every item and under the row), in landscape and portrait, standalone and in AUM; the RIFF tab's controls (4 pt in from the content box) don't look misaligned under the buttons.
- **PLAY buttons amendment 1 — off state (2026-11-08):** an off PLAY RIFF / PLAY STACK reads as OFF at a glance on all four lanes — the same tile, grey text (#6E737C / #8A909A), an outline lamp — and not as disabled.
- **PLAY buttons amendment 1 — type (2026-11-08):** RIFF / STACK at 9.5 pt heavy with PLAY at 6 pt and the lamp 6.5 × 6 reads bold and clear without crowding the 44 pt tile in every layout, including the mini and a scaled portrait AUM window (STACK needs ≈ 31 pt of the tile's 42).
- **PLAY buttons amendment 1 — ANSWER line (2026-11-08):** a lane answering another lane's pitch (ANSWER PITCH · SHADOW) shows a thin 2 pt line in the source lane's colour (70 %) along the bottom of its strip — noticeable without shouting; the strip no longer grows a solid band.

- **STACK grid (2026-11-08):** the riff panel's STACK view works as an instrument — taps on a lane's cells light and unlight its NOTES keys at once (and back), cells are big enough to hit cleanly at 20 pt rows on the mini, the dimmed off-cell names are still readable, the axis (rank numbers in the chip's 15 pt label type) doesn't crowd the 20 pt rows; TOP−1 / TOP−2 behave sensibly while the lane's pool changes size (they are the pool ranks n−1 / n−2 and stay on the rank they were written to when the pool grows or shrinks).
- **INPUTS TEST — the audition by ear (2026-11-08):** tapping TEST on a lane plays its pool note by note across the lane's emitters (A–D, overriding their output), loops until tapped again, and works with the transport stopped AND playing (default KEEP PLAYING mode). In AUM: no clicks, no stuck notes; stopping the transport or tapping TEST again ends it cleanly; a lane routed to no emitter shows TEST disabled (40 %) and does nothing.
- **INPUTS TEST — NOW two rows (2026-11-08):** each NOW chip reads as the rank number over the assigned note, legible at 16 steps on the iPad mini, in both orientations; an empty rank shows the number over "–".
- **INPUTS TEST — SOURCES row fit (2026-11-08):** MIDI IN · CHORDS · [1|2] · PICK · KEY and a separated TEST button all fit and read on the narrow lane card (landscape and portrait, standalone and in AUM); the 1|2 chooser dims when CHORDS is off and the CHORDS toggle + chooser behave (off clears both, 1/2 picks the grid and turns chords on).

- **MUTE tab neutral (2026-11-08):** with the four blocks in one neutral (#DFE3EA at the old opacities) the muted vs sounding cells, the live roll and the ◀ / ▶ zoom arrows still read clearly, the arrows' 90 % outline isn't too loud now it is white, and A–D are easy to tell apart by position alone (the RATCH and VEL tabs still use lane colours per output).

- **PLAY AS SEQUENCE — the six new modes by ear (2026-11-08):** in AUM, REVERSE (top down), ALTERNATE (high/low inward), OUTLINE (edges first inward), PAIRS (two at a time), RANDOM (shuffled, same every replay) and DRONE (lowest held, every hit) each sound as their subtitle says; no clicks or stuck notes.
- **PLAY AS SEQUENCE — advances by hits, loops, resets on melody restart (2026-11-08):** a 2+-chip lane plays each mode for its HIT count then the next; after the last it loops; at a melody restart (e.g. MELODY [1]) the sequence returns to the first mode and every count resets. (Proven off-device by PlayAsSequenceTests + RestartScheduleTests, but confirm by ear.)
- **PLAY AS SEQUENCE — the chip row + pop-up (2026-11-08):** the NOTES card with no rank selector reflows cleanly (WHEN / PLAY AS / EMIT+OCT, no empty gap) in both orientations; the chip row's modes and ‹ N › count arrows read and are tappable on the narrow card (it scrolls horizontally when there are several); the [+] appends and opens the pop-up; the 13-tile pop-up reads, the current mode is outlined, choosing one updates the chip and keeps its count. EMIT/OCT look identical to the other tabs.
- **PLAY AS SEQUENCE — stack budget (2026-11-08):** `FourfoldStackBudgetTests` (simulator) still passes with the chip row + the page-level pop-up (couldn't run it this session — no simulator).

- **PLAY AS SEQUENCE — random mode × a sequence lane (2026-11-08, review):** on a lane with a multi-chip PLAY AS sequence, the dice randomises its rhythm / riff / lit order / WHEN / CHANCE but leaves the sequence intact (by design — the dice can't carry a sequence). Confirm in AUM: throwing/keeping/BACK on a sequenced lane never loses the sequence and never sticks a note; the brief in-flight preview may show a single mode before the sequence resumes on landing.

- **CC tab — the CC by ear (Nov 2026):** enable a CC emitter in AUM and confirm on a receiving synth: a CC fires on each hit; FIXED holds a level; RIFF tracks the riff rank (rank 1 → LOW, rank 8 → HIGH; inverted when LOW > HIGH); it carries the riff even with PLAY RIFF off (notes silent, CC moving). STEP steps on hits; GLIDE ramps smoothly toward the next value; FALL falls to LOW then holds. No clicks, no stuck controllers; ramps aren't flooding (≈1/24-beat rate limit). A MUTE-tab-muted output sends muteValue once; transport stop leaves the last value (no reset).
- **CC tab — the collapsed rows (Nov 2026):** four rows A–D fill the panel; each reads token · on-switch (tap the token toggles) · CC number · trace · value-mode/travel labels · chevron; off rows dim; tapping anywhere but the token opens the page. The emitter token is neutral (never a lane colour).
- **CC tab — the expanded page (Nov 2026):** the header (token · on · CC ‹ › stepper · close ×), the trace (~84 pt), VALUE/TRAVEL segmented and the five bar sliders (LEVEL dims in RIFF) all fit and read in both orientations; dragging a bar sets the value anywhere along it; each gesture is one undo step; LEVEL/HIGH/LOW/TIME/MUTE map 0–127 (TIME 1–100).
- **CC tab — the live trace (Nov 2026; replaced 2026-11-08):** the trace is now a one-bar curve with grid, hit ticks and dots (expanded page), a playhead and a ring on the live value while playing. Check: the ring rides the curve (if it floats off, the drawing and the engine disagree), the playhead crosses the bar in step with the lane, GLIDE / FALL read as ramps, FIXED + FALL as a sawtooth, and the collapsed rows are legible at their height. (Old note:  the trace currently shows only a current-value line (DECIDE/follow-up: the full one-bar curve with the step grid and per-hit ticks is not built — confirm the simple line is acceptable for v1 or prioritise the full curve).)
- **CC tab slice D — the merged gap and the all-silent mute (2026-11-08):** route two lanes to one emitter (e.g. lane 2's RIFF/NOTES jack onto A as well), set its TRAVEL to GLIDE or FALL with TIME 100 and a hit pattern where the lanes interleave: the ramp should now arrive at the NEXT hit on that emitter (whichever lane), not at the firing lane's own next hit; with RIFF values, GLIDE should aim at the value the other lane's hit will read. Then PLAY-off (or LANES-mute, or solo elsewhere) every lane routed to a CC-on emitter: it sends its MUTE value once, then nothing, and resumes at the next hit when a lane comes back. Check by ear/eye that a MUTE-tab cell opening exactly on a hit lets that hit's CC through (and closing on a hit blocks it).
- **CC tab — PING-PONG, lane colours and the dimmed sliders (2026-11-09):** set an emitter to PING-PONG: each hit of a lane routed to it should alternate HIGH / LOW by ear on the receiving synth (STEP = a square, GLIDE = a triangle, FALL = a saw) whatever the riff ranks are. The trace dots wear the colour of their lane (collapsed rows too), the playhead and the live-value ring take the colour of the lane whose hit is current — route two lanes to one emitter (MIX tab) and watch the colour change as the other lane's hit takes over; the ring should ride the curve, including the glide into the next bar with an odd hit count. LEVEL / HIGH / LOW / TIME dim exactly when they change nothing (FIXED: HIGH and — unless FALL — LOW; RIFF and PING-PONG: LEVEL; STEP: TIME). Check the PING-PONG label fits its segment and the collapsed dots are not noise at your row height.
- **CC tab — SINE (2026-11-09):** set an emitter to SINE with a lane routed to it (no hits needed): the receiving synth's parameter should sweep smoothly LOW → HIGH → LOW once a bar (BARS 1), starting at LOW on each bar line; BARS ⅛ … 16 changes the period; LOW above HIGH inverts it. Listen for stepping on the fastest settings (⅛ bar is ≈48 messages a second by design) and on a coarse destination. PLAY off / mute / solo-away on every lane routed to it: it sends its MUTE value once and stops, and picks up again at once when a lane comes back; STOP sends nothing. The trace's sine, playhead and ring should agree with what you hear (a 4-bar cycle should show the right quarter of the curve); the collapsed row's "1 BAR" label and the dimmed TRAVEL / LEVEL / TIME are legible.


- **STACK grid — TOP rows gone (2026-11-09):** the STACK grid shows 8 rows (ranks 8 … 1), no TOP / TOP−1 / TOP−2; the taller rows read cleanly at every page size. (An old document that had a TOP note lit still plays it — there is just no cell for it.)
- **Riff grid — rank-number axis (2026-11-09):** the riff grid's left axis shows only the rank numbers 8 … 1 (no note names, no lane picker); the MONO | POLY control still sits aligned over the grid where the picker's blank was.
- **CC tab — RIFF spans the riff's range (2026-11-09):** with RIFF mode, HIGH 127 and LOW 0, the CC on the receiving synth should now reach 127 on the riff's HIGHEST note and 0 on its LOWEST whatever ranks the riff sits on (the factory riff `1 2 3 5 4 3 2 1` peaks on rank 5 → 127; before, 73). A riff of two notes should swing the whole window. Editing the riff grid while it plays re-scales the CC at the next hit; check that jump is acceptable, and that a riff with a single distinct note (no range) still sits at its literal height.
- **CC tab — the ring matches the dots, sliders act at once (2026-11-09):** play a GLIDE or FALL emitter, open its page and drag HIGH / LOW / LEVEL / TIME while it plays: the ring should stay on the redrawn curve (no heading off toward the old target) and the synth's parameter should follow the slider at once rather than at the next hit. Watch the ring cross each static dot: it should sit on it as the playhead arrives, in RIFF, PING-PONG and SINE. Judge by ear that the CC follows the dots, not just the ring.
- **Host parameters removed (2026-11-09):** in AUM the Fourfold AU's parameter list is now EMPTY (it was Step Rate, Swing, 16 Transposes, 8 Macros). Check: AUM shows no parameters for it and nothing errors; the page's SWING popover still moves the swing (hear it on a 1/8 pattern) and a preset load / session restore still comes back with its swing; an old AUM session that had automation or MIDI-learn bound to a Fourfold parameter loads without complaint (the binding is simply gone).
- **CC tab — FIXED, LEVEL and SINE removed (2026-11-09):** the VALUE control is RIFF | PING and the sliders are HIGH · LOW · TIME · MUTE. The earlier "SINE" device line above is moot. A saved session that used FIXED should come back as a PING-PONG with HIGH = LOW (the same constant CC); one that used SINE comes back as RIFF.
- **CC tab — PING-PONG starts on LOW (2026-11-09):** with PING-PONG on, a lane's first hit after the transport starts (or after its melody restarts) should send LOW, the second HIGH, the third LOW…; with GLIDE the CC rises from LOW first. To start on the high note, put LOW above HIGH.
- **CC tab — RAMP and PASSES (2026-11-09):** VALUE RAMP: a lane's first hit sends LOW, then each hit steps up an equal amount, the last hit of the span sends HIGH, then it starts again; with PASSES 2–16 the climb is spread over that many laps of the rhythm (HIGH lands on the last hit of the last lap); LOW above HIGH descends. GLIDE glides toward the next rung (and back down after the last hit); the trace and ring follow. Check by ear on a filter, and that the dimmed PASSES slider is still draggable in RIFF / PING.
- **CC tab — amendment 1: HITS and the hold-then-ramp shape (2026-11-09):** VALUE HITS: with ONE lane routed every hit is HIGH; with two lanes routed, a step only one hits sends the middle (a share of the range), a step both hit sends HIGH — and one CC message for that step, not two. Shapes by ear on a filter: a gate (HOLD 50 · RAMP 0 · REST), a pluck (HOLD 0 · RAMP 20 · REST · EXP), a stab with a tail (HOLD 25 · RAMP 50), a sidechain pump (HIGH 0 · LOW 127 · HOLD 0 · RAMP 80 · LIN), steps (RIFF · HOLD 100), a riff glide (RIFF · HOLD 50 · RAMP 50 · NEXT · LIN). Check the dimming (RAMP and TO under HOLD 100, CURVE under RAMP 0) and that RAMP's readout shows the effective value (lower HOLD and the stored ramp comes back). Drag HOLD and RAMP while it plays: the CC follows at once. Old sessions open with the default shape (no migration).


- **MUTE TAB EMITTER ROLL (2026-11-09):** the whole rebuilt MUTE tab is device-owed — four emitter rows, the divided strip (hairlines, 135° hatch on muted cells, C guides), the roll reading RIGHT (each note at its real outgoing pitch, in the SENDING lane's colour, a row fed by two lanes showing both; played solid, upcoming dim ghosts, a muted-cell ghost as a grey outline), the per-row pitch axis easing, the playhead + trail, the token flaring in the sounding lane's colour, the §6 bloom + white note-on flash (shadow-based, iOS 15), the tile-tap unit cycle and the cell tap/drag paint feel. Confirm the recording's three bugs are gone: no doubled bars at wrong heights, nothing drawn past cell 16, rows at one unit sweeping at the same speed. Also the simulator `FourfoldStackBudgetTests` (the panel is behind `EuclideousStackBreak`) and VoiceOver (the strip summary + the cell/tile buttons). The upcoming ghosts are timing-only (no pitch) until the follow-up prediction ferry.

- **RIFF MAP (2026-11-10):** (1) the 64 colours on the real iPad — the eight hues read as eight columns and the lightness as the rank, with the twelve clipped cells at ranks 6 – 8 still telling their neighbours apart; (2) the faint cells (20 % of the map over #28292C) — empty cells must stay clearly empty and the rest-column of a riff must read as a column of faint cells, not a gap; (3) the lane strip's 7 pt ink label on every chip colour at the real strip size; (4) the current chip's 1.5 pt lane-colour ring outside a 9 pt chip — whether rank 8's ring is clipped at the strip canvas's top edge, and whether a ring on a bright map colour reads in all four lane colours; (5) a REPEAT hollow chip's map-coloured dashed stroke on the strip's lane-tinted column; (6) an arrow and its PULSE flare over a map note cell (the flare overlay still covers the cell in the lane colour while it fires).

- **STACK GRID LIVE (2026-11-10):** device-owed — (a) a selected cell at rest still reads as selected at 50 % in all four lane colours, and #F2F4F7 labels are legible on it (yellow and green included); (b) sounding cells read as playing at fast tempos without the grid getting busy; (c) the ghost ring separates from a sounding cell and from a neighbouring column's ring (the column gap is 4 pt, so same-rank rings in adjacent columns touch — judge whether that reads); (d) riff and stack clashes/complements can be seen at a glance; (e) the lane STRIP now shows its current ring on REPEAT hits too (the §3.2 one-state change) — confirm it reads right; (f) the simulator `FourfoldStackBudgetTests` (the grid's 60 fps layer builds 32 cells/frame behind `EuclideousStackBreak`; `stackCell` frame ≈ 10 KB, transient per call).

- **CC TAB POLISH (2026-11-10):** device-owed — (a) the slide on the CC number feels right under a finger (3 pt a step: one sweep covers 0…119; single steps still by the chevrons) and the plate's ▲▼ hint reads as draggable; (b) the light close pill is prominent without being mistaken for an "on" state; (c) the 28 pt chevrons are easy to hit; (d) leaving CC for another tab and coming back always shows the four rows.

- **PLAY AS ROWS (2026-11-11):** device-owed — **by ear:** (1) the chord→arpeggio change — the 5 factory presets (KOTEKAN, FIVE AGAINST EIGHT, HELD BREATH, GAPPED GROOVE) and any notes-on lane now arpeggiate instead of playing chords; confirm it's musical (and re-author those presets' chains if a chord was wanted); (2) AGAIN vs LATER on one rank (A B B C vs A B C B), and 3× LATER·AGAIN vs AGAIN·LATER; (3) DRIFT +1 against a 4-hit lane walks the start once per pass, in time; (4) two-chip ORDER and VOICES rows cycling against each other over 16 bars; (5) STRUM and RUN sound like the old ROLL and RUN; (6) **the TIE change** — notes under TIE now carry to the next tied rest they strike (longer ring than the old untied gate); confirm it's wanted (revert the notes-extension if not). **By eye/touch:** (7) the seven rows at both references (232 of 233 pt — no clipping); (8) the × grid and its 2ND/3RD dot cells are easy to hit on glass, and what hides in × mode (BASS, EMIT) reads as expected; (9) the four pop-ups' tile pictures read, and the ‹ › / REMOVE footer works; (10) the §6.3 sounding ring + glow on the RANKS tiles tracks at fast tempos; (11) the simulator `FourfoldStackBudgetTests` (no iPad simulator was provisioned here — static frames are < 8 KB, but run it on device/sim to confirm).

- **RATE speed override (2026-11-12):** device-owed — (a) the boxes (~18 × 36 pt) are comfortable to tap; (b) the current-box ring + progress line read clearly in all four lane colours and at the 42 % FREE dim; (c) a ×2 (or ×4) bar on a polymetric lane sounds like a fill, not a glitch — note any click or doubled note at a rejoin; (d) in AUM the current box moves at the bar line in time with the audio. ALSO deferred (NOT a device check): the display mirrors (comet / lane strip / footer / STACK ghost ring / MIX strips) do NOT yet follow the lane during a run — they show the ×1 position; the audio is correct (slice 4 follow-up, `Docs/pending-tasks.md`).

## LANE STRIP BANDS ferry (2026-11-12) — all visual, device-owed (§12)
- The joined shapes make RIFF-top and STACK-bottom obvious at a glance in every layout (the track plates read as the buttons' extensions even with the g gap unfilled).
- Steps and hits read instantly without the old strike flash, in all four lane colours; the playhead reads as the current cell.
- Rank outlines at the ~1.4 pt T-44 slot (the §4.5 filled-bar fallback) read as height at 8 and 16 steps; so do the 6 pt header/footer chips.
- Riff and stack outlines on the same rank are told apart (stack inset inside the riff's).
- The faint CC trace is visible when looked for and unnoticed otherwise; its bar↔pass phase looks right when a lane's pass starts on a bar line.
- "STACK" fits the computed button width w at every layout without crowding, and the lock badge still sits clear.
- Frame cost is acceptable with four cards running at 16 steps with CC traces (measure on device; the strip retired its 60 fps pulse resolve, so it should be lighter than before).

LANE STRIP amendment 1 (2026-11-12), device-owed (§B9 + the landed slices):
- Every chip sits directly above/below its own hit on every lane at 8, 12 and 16 steps (§B1 slot fix) — including a long-gate / TIE / ratchet / delayed-pool note staying in its hit's slot.
- 7 pt labels are legible inside the 10 pt (hH at T=44) chips at 16 steps, and the chips fill their bands with nothing spilling.
- A sounding chip reads at 100 % with its 1 pt #F2F4F7 inner stroke (no outside ring) in all four lane colours and every riff-map colour; resting chips at 78 % read as resting.
- 1.5-ish pt filled rank bars (max(1, slot−0.5) ≈ 1.6 at T=44) read as height, and riff (inset 2) vs stack (inset 4) bars are told apart with the stack over the riff.
- A lane with its riff OFF shows grey outline chips above every hit (lane 2 was empty before); an upcoming footer hit shows an outline until it fills.
- (§B5, deferred) the joined PLAY-button + bridge + track shape — to verify when the on-device one-shape pass is done.
- CC direction (2026-11-12): on a BKW and a ping-pong lane, the strip overlay's faint CC curve now runs WITH the direction-aware playhead (reversed for BKW, bouncing over the full 2n cycle for ping-pong) and the hit dots sit where the playhead strikes them. (The CC tab stays the time-based output view — Paul's call — where the trajectory already reverses for a backwards lane.)

## STACK GRID RIFF ARROW ferry (2026-11-12) — all visual, device-owed (§10)
- The arrow reads as the riff, not as a stack state, at a glance (the whole point of the ferry).
- An arrow can be matched to its strip chip and its riff grid cell by colour + number without hunting.
- On a sounding cell of the same lane colour, the lane100 edge merges with the fill — check the map-colour body still separates the arrow from the cell in all four lane colours (first fallback: an ink gap inside the edge).
- The 7 pt column number is legible on the darkest (rank 1) and lightest (rank 8) map colours at 23 × 17 pt.
- The 22 pt name inset doesn't make names look off-centre in cells with no arrow; and the arrow (cell x 3…26) vs the name region (x 22…) 4 pt overlap never clips a centred name. The fixed 23 × 17 arrow fits every cell height (rowH ≈ 18–27 at the references). Render tests §7 5-8 have no view-test reach.

## FILL ferry (2026-11-13) — §10 device-owed
- The 20 × 25 bar tiles and 41 × 25 value tiles are comfortable to tap; the value tiles' tap-halves are findable; a drag on a ~41 pt tile is controllable.
- The current bar's progress line (1.5 pt, #F2F4F7) reads clearly in all four lane colours, lit and unlit.
- The FILL block reads as part of the card (loose tiles, no box/ring), aligned with the ♩ ♩. ♩3 rows — not a separate panel.
- A ×2, ½, REVERSE, RANKS +3, SWELL +2 fill sounds like a fill building into the downbeat, not a glitch — note any click or doubled note at F or E.

## PLAY AS ROWS Amendment 1 (2026-11-13) — §A14 device-owed
- The REPEAT pop-up's cells (32 tall) are easy to hit on glass, and the PASS row reads at a glance; the pop-up sits
  cleanly over the tapped lane's tab body (below the top row) with nothing under it shifting.
- Four NOTES tabs side by side read calmer than before (one selection colour, slim chips), and the playing chip is easy
  to spot (its lane outline); the WHEN and BASS segmented controls read as one choice each.
- The 26 pt rank tiles and the 23 pt chips are comfortable to tap; a long ORDER value ("OUTSIDE IN") truncates rather than
  overspilling, and the + and SHIFT badge stay reachable; confirm the truncation is legible enough or tell me to hard-cap at 3.

## Standalone-app crackle fix — IDLE RELEASE (2026-11-13) — device-owed
- The system-wide crackle is GONE: with Fourfold open but STOPPED, other apps (YouTube) play cleanly; pressing PLAY in Fourfold takes the hardware; STOP hands it back after ~2 s. (The off-device app-test + soak only prove no stuck notes / that MIDI still flows — they cannot reproduce the shared-hardware degradation, which needs a real device + a second audio app.)
- First PLAY after launch (or after a >2 s stop) has a small engine-start cost — confirm the downbeat isn't audibly late.

## CC SLOTS ferry (2026-11-12) — §9 device-owed
- CC numbers read at a glance on the 20 pt bands, in performance, across the four lane colours.
- Three traces per row read as three distinct CCs (not noise), in red/blue/yellow/green.
- The 20 pt bands are comfortable to tap without catching a neighbour.
- The lane-picker rows (~19.5 pt) are comfortable to tap; the fade in/out reads cleanly.

## CC SLOTS — FOUR slots + spread (2026-11-13) §device-owed
- The FOUR big CC numbers spread across one emitter row read at a glance in performance, in each lane colour.
- The big numbers never collide or truncate on the iPad-mini-width panel (the font floor is 14 pt).
- Four traces per row still read as four distinct CCs, not noise.
- The cells (now ~¼-row-width each) are comfortable to tap without catching a neighbour.

## CC SLOTS — lane picker rebuilt (2026-11-13) §device-owed
- The 2×2 grid of Euclid-ring lane pictures fills the panel and reads clearly at ~¼-body size each.
- The currently-selected lane is unmistakable (colour wash + thick border + full strength vs the dimmed others).
- The circular RHYTHM picture is the right "real representation" here (vs the horizontal lane strip) — Paul's call.
- The live playhead rings on the four pictures animate and stop with the transport.

## CC SLOTS — picker now horizontal step strips (2026-11-13; supersedes the circular-picture line above)
- The four stacked horizontal Euclid step strips read as "the existing lanes" and the selected one is unmistakable.
- The step cells + playhead match the lane cards closely enough to feel familiar at the picker's row height.
## RING (2026-11-13) — device-owed
- A RING lane's stack notes build up through the pass (sustain-pedal) and all release cleanly at the walk-cycle boundary — no lingering/stuck notes, no click at the clear. Confirm by ear on device.
- The FLIP HITS + RING buttons side by side in the EUCLID tab's lower-right are comfortable to tap and read; RING's on/off state is obvious.

## RESETS TAB — controls onto the lane cards (2026-11-13) §device-owed
- Four cards of restart controls read clearly at a glance and don't feel crowded (RHYTHM half over MELODY half, each tile + FREE/units/counts).
- A count-chip vertical drag in a card doesn't fight the page or the tab strip (the drag is a highPriorityGesture, but confirm by touch).
- The WITH RHYTHM link row reads as the joint between the RHYTHM and MELODY halves (the tie line lights lane100 @ 60% when on).
- `FourfoldStackBudgetTests` (simulator UI test) — the new resets content is wrapped in `EuclideousStackBreak`, but the budget wasn't run here (only the iOS 26.5 sim runtime is available); run it before the device install. §1.7's smaller controls never apply at the reference body, so they're untested.

## ALT TAB — a per-lane alternate state (2026-11-14) §device-owed
- The 31 × 22 override pills are easy to hit, and on vs off read at a glance in all four lane colours.
- Pips and the slider tick read as the main value, and stay legible on dimmed controls and on a white OCT box.
- An unset control (dim) is clearly different from an empty emitter set (bright, none lit) — the §5.8 distinction.
- The cycle strip's cells (main vs alt vs the live current cell) read clearly; the two count steppers and the UNIT segments are comfortable at the shrunk 9-tab card.
- HIT 3/1 with alt VEL and an octave jump sounds like an accented bassline; BAR 3/1 with another emitter sounds like a call and response (by ear).
- SLICE 6 (built): the §5.9 white outline on alt-state hit cells + the §5.3 LIVE current cycle cell — confirm on device they read clearly and track the beat; §5.1's band-shrink (B 233 < 236) means bands 81.5 / 82.4 at the reference, confirm it doesn't feel cramped.
- Sim `FourfoldStackBudgetTests` (the new ALT tab body is wrapped in EuclideousStackBreak; not run off-device here).
## RIFF TAB v3 ferry (2026-11-14) §11 device-owed
- The 5.6 pt cells read as the riff at a glance in all four lane colours, on and off, and the white playing cell is obvious.
- The walk's 8 rows read as continuing the tile's rows (identical row-y).
- At 16 steps the ~14 pt columns and 9 pt numbers are legible.
- Played, upcoming and skipped can be told apart in all four lane colours, including yellow and green.
- The reset tick is noticed without being distracting at fast tempos; an aliased fast wrap isn't mis-flashed as a reset.
- The 49-tall bands still give comfortable touch targets, and the key-over-value steppers never truncate on device.

- **FILL TAB ferry (2026-11-15):** the whole-card FILL tab is landed (bar row + loop chip, 12 control tiles, a region-timeline preview) — ALL looks/feel device-owed: the 3×4 grid at the landscape and iPad-mini widths, the curve/shape mini-chips (tap cycles the mode, the rest of the tile drags the value — the notched hit area), the LOOP chip (4/8/16), the §4.3 bipolar value edges reading faint at 0. By EAR: RUSH (the fill rate rising into the downbeat), ORDER REV/BOUNCE/SHUFFLE, RANKS ARCH/SHIFT, ROLL (the ratchet thickening toward the bar line, device-only — unheard here), LAND (the rejoin accent, vel×1.3 + 2× gate). HITS is shown DISABLED (ALL/FLIP deferred). Neutral fills are byte-identical (golden) so an existing fill sounds unchanged.

- **HEADER STATUS BUTTON ferry (2026-11-15) §11:** the four source pips are gone; the header button is content-hugging (KEY · grid tokens · MIDI lamp + ROOT readout · chevron). ALL looks/feel device-owed:
  - the header reads "in key" vs "on chords" at a glance (is a grid token's presence / absence clear?);
  - the 44×14 progression icon reads as a progression + a moving playhead at both 8 and 16 steps (marks per column, the lit column washed full-height) — legible, not a smear;
  - the lavender live-token colour (#D6CBFB name, #7C828D marks) vs the grey idle (#AAB0BA / #5C626C) is distinguishable on the #2A2D34 button;
  - the MIDI lamp (34×18 "MIDI") catches a generator's short note-ons (0.15 s hold) without nervous flicker, and the ROOT readout's signed `t` (true minus) is legible at 24 pt;
  - the widest 7-glyph chord names (E♭madd9-class, ≈42 pt) truncate in the 40 pt slot — confirm the abbreviation still reads, or the slot needs widening;
  - the widest landscape button (13-char key + two grid tokens + lamp + readout) leaves HOLD / LATCH and the UTILITIES group (HOCKET/presets/SWING/REEL/settings) comfortable, and the B/C fallback (token names hidden, then icons) kicks in at a sensible width without the button feeling cramped;
  - VoiceOver reads the button value sensibly ("C major, grid 1, C, grid 2 waiting, D minor, MIDI in, playing, root, plus 2") — and §6.2's "no announcements while playing" is only partially honoured (the value changes per chord boundary, not at 30 Hz, but SwiftUI still announces on change — device-owed whether it's distracting under a running transport).

- **STACK RANKS GREY ferry (2026-11-15) §11:** the stack is now neutral grey (dark rank 1 → light rank 8), riff keeps the map colours, and white marks "sounding now". ALL by eye on device:
  - neighbouring ranks' greys (e.g. #7E7E7E vs #919191) are told apart in 9 pt footer chips at 16 steps;
  - the grey stack chips read as a separate thing from the colour riff chips at a glance (riff = colour, stack = grey, lane colour = identity);
  - the white-and-ink sounding double-stroke reads on both rank 1 (#585858, dark) and rank 8 (#E4E4E4, light) chips;
  - the grey stack bars separate from the lane-colour hit fill in all four lane colours (red, blue, yellow, green);
  - the RANKS button's white inside ring reads at fast tempos without the row getting busy, and the grey bar + number + (2×/3×) repeat pips all fit the 26 pt tile without clipping;
  - the STACK-grid cell's 2 pt white stroke reads on yellow and green sounding cells (the brightest fills).

- **RATCH v2 ferry (2026-11-15):** the whole RATCH tab is redrawn — collapsed (the readable STEPS-wide strip + the ×2 ×3 ×4 chips) and expanded (the strip card, STRIKES chips + PER HIT, SPREAD LENGTH ½·1 + BEND, VEL FLAT/FADE/SWELL + DEPTH) — ALL device-owed: landscape + portrait in AUM (incl. the narrowest portrait frame, §7.1/§7.2 stop-before conditions), the strip at 16/16 ×4 reading at real size + marks at minW visible, the chips easy to hit at 22 pt, the BEND (10/10 pt) and DEPTH (5/3 pt) drag feel, and by EAR: a COUNTS {2,4} mix of 2 and 4 strikes, RUSH (bouncing-ball) vs DRAG, FADE/SWELL at DEPTH 50 and 100. §0.2: LENGTH is ½ and 1 only (2/3/4 hidden — per-output choke not buildable with today's echo tails). A stored non-FIT GAP now plays at LENGTH 1 (a deliberate timing change).
- **PLAY AS ROWS, AMENDMENT 2 (2026-11-15) §B8:** REPEAT is now roles (ONCE · DOUBLE · RETURN · PEDAL). By eye / by ear on device:
  - a root PEDAL over three ranks sounds like a pedal figure under UP, BOUNCE and SHUFFLE (the line keeps returning to the root);
  - DOUBLE and RETURN on the same lane are told apart by ear (a straight-away double vs a note that comes back after the others);
  - the role marks (DOUBLE two dots 1 apart · RETURN two dots 5 apart · PEDAL a 10×1.5 bar) read on the 26 pt RANKS tiles in all four lane colours — and, with the STACK-GREY grey bar also under the number, the lit non-ONCE tile isn't too crowded (content ~29 pt in a 26 pt tile — confirm the marks aren't clipped);
  - the REPEAT pop-up's 26 pt grid cells are easy to hit on glass, and the 5-row grid + PASS band sit comfortably in the tab body at both references (214 of 221 pt).

- **RATCH LENGTH ferry (2026-11-15) — the always-sounds default + LENGTH/choke (Fourfold):**
  - the ALWAYS-SOUNDS DEFAULT: turn a ratchet ON on a fast lane (1/16+) and confirm it is an AUDIBLE roll/triplet, not a flam — this is the whole point (Paul's count-2 capture was inaudible). Tune `emitterStrikeAutoFloorSeconds` (0.075 s) and the default FADE depth (40) by ear if the strikes still fuse or sound too sparse;
  - AUTO across rates: a slow lane (1/4) should resolve tight (½), a fast lane wide (2/3/4), each clearly separated — sweep the lane rate and listen;
  - LENGTH 2/3/4 on a DENSE lane: the spill should choke cleanly on the next hit on that output (no doubled/colliding strikes); on a SPARSE lane the full spread should ring out;
  - the 6-segment LENGTH control (AUTO · ½ · 1 · 2 · 3 · 4, 168 pt) is legible and tappable at both references and on the mini; the expanded STRIKES ×2 ×3 ×4 chips now render (were 0-width) — confirm they show and toggle;
  - whether a staccato strike-gate is still wanted (deferred) — i.e. do same-pitch strikes separate enough by spacing + the FADE ramp alone.

- **INPUTS v2 (2026-11-15) §8:** the calmed INPUTS card — by eye on device, both orientations, all four lane colours:
  - the card reads calmer at a glance and each row's state reads true (neutral selected chips with a small lane lamp; lane colour only on the lamps + APPLY TO ALL's outline);
  - the SOURCES lamps are legible at arm's length in AUM (filled on vs a thin ring off), and the CHORDS + 1|2 group reads as one control;
  - APPLY TO ALL is easy to find (its lane outline) yet hard to hit by accident; the MIDI control is clearly dim + outline-only while MIDI IN is off, and "ROOT +2" shows with no fourth box;
  - the two-line DELAY CHORD label fits its 50 pt column at the narrowest layout, and UNIT reads as dim while BY is 0.

- **EUCLID tab v2 (2026-11-15; display-only; golden byte-identical, alloc 0).** On an iPad in AUM, confirm:
  - HITS as a stepper (not a fader) feels right next to STEPS — the +/−/drag and the 32 pt hero number read and respond as expected; the fader's "feel" isn't missed;
  - the Row-B/C tiles (≈37 × 36 at the reference) are comfortable to hit; EVEN/DOT/TRIP and LET RING don't truncate at the narrowest layout (g < 34 floor);
  - the three direction playhead icons read as direction and are NOT confused with the RIFF tab's arrows;
  - the neutral #DFE3EA/#0D0F14 selected tiles read clearly as "on" beside the lane-coloured HITS + OFFSET/TILT, and the row doesn't look dead;
  - OFFSET/TILT at 42 % (inert) read as "does nothing right now" (e.g. HITS 0 or 8, or a hand-edited lane), not as broken/disabled;
  - EDITED is gone: a hand-edited lane shows TILT's value (dimmed), and a STEPS change still returns it to pure Euclid (the in-place double-tap revert is gone by design);
  - the 32 pt HITS/STEPS heroes fit their value box at the REAL body height (~233, not the 229 reference) without clipping, and the whole tab fits when the ANSWER strip is shown (A drops below the 132 floor — it's drawn at the formula's values, listed, never squeezed).

- **RESETS V2 ferry (2026-11-15) — the ruler tiles + controls (Fourfold, RESETS tab; display-only):**
  - the ruler reads at a glance: passes / riff cycles as blocks against the host bar lines, the 135° hatching on a cut block visible in all four lane colours;
  - FREE drift (block edges moving against the bar lines bar to bar) is easy to see and doesn't distract;
  - the ratios ("7:8", "12:16") are legible and their meaning (part vs one bar, in steps) is clear without any label;
  - the 60% FREE dim reads as available, not disabled; a linked MELODY's dimmed FREE pill reads as "borrowing", still live;
  - the lane numbers (1–4) in the 12 pt source squares are legible;
  - the running-link progress bar tracks the playhead and sits on the right chip as the chain advances (BAR [2,1,1]: chip 1 for bars 1–2, chip 2 for bar 3, chip 3 for bar 4);
  - `FourfoldStackBudgetTests` (simulator-only) still passes — the RESETS SectionView gained one TimelineView (the running-bar); confirm the page's debug main-thread stack hasn't regressed.

- **PLAY AS ROWS amend 3 (2026-11-15) — RANKS pop-up + role-shaped bar (Fourfold, NOTES/STACK tab; display-only):**
  - the ONCE / DOUBLE / RETURN / PEDAL grey-bar shapes are told apart at a glance on every rank's grey ramp, including rank 1's dark grey;
  - lighting a rank AND setting its role in one tap in the RANKS pop-up feels natural, and tap-again-to-turn-off isn't hit by accident;
  - the RANKS button (in the label column) reads as a button and its ≥44 tap target doesn't swallow taps meant for the WHEN row below it;
  - the widened rank tiles (~35 pt) and the two WHEN toggles are legible at both references and on the mini.

- **CC page v2 + amendment 1 (2026-11-15; UI rebuild + MUTE→LOW).** On an iPad in AUM, confirm:
  - the power button reads as enable/disable at a glance in both states (lit lane colour on / grey outline off);
  - the back arrow (no tile) is easy to find and hit;
  - the two-column sliders (~171 pt wide) are comfortable to drag; the §4.2 bar (14 tall) + 44/26 label/value read cleanly;
  - the reflow reads as calm, not jumpy, while dragging HOLD to/from 100 and RAMP to/from 0 (controls leave/return in place);
  - a hidden control's value returns unchanged when it reappears; nothing ever draws below the panel or scrolls;
  - the lane picker, now compressed into the 70 pt trace frame (four rows), is still usable; the dashed-grey off-trace reads as "off";
  - the header reads back · power · CC ‹ n › · ON (A) FROM (n), with no close tile / OFF pill / left token;
  - MUTE behaviour: muting output A mid-ramp makes the synth jump to that CC's LOW and stay there (not freeze mid-ramp).

- **Scrub ferry (2026-11-16) — the hold-to-override gesture (Fourfold, riff panel + STACK grid):**
  - the column ribbon is easy to find + hold over the 8 pt rails in both orientations; a thumb can drag the 30-ish pt axis without touching cells; scrubbing at fast tempos feels immediate;
  - the 70% white held mark isn't mistaken for the sounding-white; four lane arrows gathering into one blended arrow on the held cell reads as unison; the rails keep showing each lane's own position;
  - holding a column makes all four lanes' riffs play that note in their own rhythms, holding a riff/stack rank makes every part play that one rank, sliding scrubs, release returns each lane exactly where it would have been (slip);
  - (DEFERRED, when §6 ships) audition while stopped works in AUM + the standalone app.

- **RESETS V2 draft 3 (2026-11-16; "N OF M" value, resolve count, count-chip up/down + − box).** On an iPad in AUM, confirm:
  - "N OF M" is legible and its meaning reads without labels; it truncates (never shrinks) at the narrowest card;
  - the resolve count "N OF P" at the link row's end reads as belonging to the whole lane (not either half) and isn't confused with the tiles' values; its bar steps line up with what's heard when a long cycle comes round; grey "1 OF 1" / ">99" / "—" read right;
  - top-half vs bottom-half taps on the 44×28 chips land where intended; the up/down chevrons are visible but quiet;
  - the − box isn't hit by mistake when reaching for +; it appears at 2+ links and removes the last one;
  - the ruler still reads at a glance (already shipped) alongside the new value/count.

- **RIFF GRID STACK DOTS (2026-11-16, display-only):** on device, confirm —
  - a sounding stack note shows a small grey dot in the riff grid cell of (its lane's riff column at the START hit, the rank it played) — and a SUSTAINED note (RING / long gate) keeps its dot in the START cell as the arrow walks on, not under the moving arrow;
  - the 3 pt dot + 0.5 pt dark ring is legible and reads as grey-by-rank (the stack ramp), distinct from the lane-coloured arrow it sits above in the top-right corner (the §2.5 gap holds);
  - several lanes' dots in one cell step right-to-left (lane 1 rightmost) without piling up;
  - the 160 ms ease-out fade on note-off reads as a fade, not a flicker or a stuck dot; a hard cut (fade 0) looks clean;
  - no dots appear while stopped, on a muted / solo-silenced lane, or with PLAY STACK off.

- **HOST PARAMETERS (2026-11-16, slice 2 — the real test is on device/in AUM):** confirm —
  - the 70 params appear in AUM and read well in the flat alphabetical list: `Key Root` · `Key Scale` → `Lane 1…4 …` → `Out a…d …` (no interleaving, `a`<`b`<`c`<`d`, the `Riff …`/`Stack …` sub-clusters inside each lane);
  - HOST AUTOMATION actually moves the plugin's controls — record/playback a few (Lane 1 Hits, Lane 2 Play, Key Root, Out a Mute) and watch the page follow — with NO deadlock / SIGKILL (the off-main provider must never block);
  - a PAGE edit updates the host's displayed parameter value; a FACTORY / USER preset load and a host SESSION restore push the new values into the host's tree;
  - a session SAVED BY AN OLDER BUILD (the removed 8x8 param payload) restores WITHOUT the 2026-11-13 deserialize crash (the `super.fullState` skip is kept);
  - the enum params (Key Scale, Lane n Rate) show their names (value-strings), and the stepped ranges feel right;
  - the three simplifications read as intended: Stack Play turning on needs a lit note; Out Mute mutes the whole output; CC On/High/Low drive slot 1 of the output's 4-slot CC emitter.

- **PLAY BUTTONS, RAIL and NOTE (2026-11-16, §11 — display-only, the real test is on device/in AUM):** confirm —
  - a 1.5 pt lane-colour RAIL reads clearly in all four lane colours at the portrait-AUM size, and reads as joining the button to its row (riff along the top, stack along the bottom);
  - the §2.2 tile corner-squaring + omitted rail-edge stroke look right (the rail IS the edge) in all four colours — the `addArc(tangent1End:…)` path was built BLIND;
  - the NOTE CHIP is legible inside the 44 pt tile (its §4.2 frame: 3 pt right of the triangle, leading lamp, filling to 3 pt inside the right edge), and a SPLIT stack chip's voices are told apart there; 7 pt labels still read in the ~9 pt tile chip;
  - the chip states read right: sounding (100 % + strokes), held after note-off (78 %), and PLAY returns on transport stop; after a STOP→restart the chip may briefly show the last hit until the first new note-on (the §4.6 "since transport start" nuance is approximated) — check it isn't jarring;
  - OFF tiles read as AVAILABLE buttons (outlined #C9CDD4, no fill) against the card, not disabled; the pressed #2B2D33 fill reads on touch-down;
  - the triangle's 55 % → 100 % change is visible at fast tempos (it follows the held set, not the playhead);
  - the 0.12 s collapse doesn't distract when parts are toggled in time; a stopped part leaves NO empty boxes and its hits grow; both-parts-off dims the hit cells (not the rails/tiles/rest cells) to 42 %;
  - the §5 predicted stack chips show a real chip on every upcoming hit like the riff (MONO); a POLY lane / a predicted-silent hit shows the flat #2B2D33 placeholder; a lane with its OWN sources predicts against the global pool (a known limit).
- 2026-11-17 FILL TAB V2 (§10, `Docs/fill-tab-v2-findings.md`): the bar cells read as buttons and stay tappable at 16 bars (≈14.3 pt wide); the grey normal notes are visible without competing with the fill; the 19 pt segments + 20/22 pt stepper buttons are comfortable and the NOTES labels (6.5 pt) fit; FLAT / PEDAL / OCT / CHORD / BUILD / STUTTER by ear (note any click or doubled note); the lit-but-skipped dashed region reads; the shrunk layouts (rows 30 / roll 52) on the mini; the AMEND-1 default change on any old session with lit bars (×2 KEEP → ×1 ALL — intended, but listen).
- 2026-11-17 RIBBON SETTINGS ferry (§15, `Docs/ribbon-settings-ferry-spec.md` + `ribbon-settings-findings.md`). Engine (TUTTI FIRING / LOOP / CONTINUE) is proven off-device (golden byte-identical + both pinned `PortsStressTests` fingerprints unchanged + alloc 0 + real-engine `RibbonTuttiRouterTests` / `RibbonLoopRouterTests`), so the DEVICE debt is the UI/feel at portrait-AUM:
  - the SETTINGS button sits in the RIFF-view bottom-left free space (sliders icon) and the tab replaces the grid/rails with the header kept; the rows (TOUCH / RELEASE / LATCH / PARTS) read and the lane tiles' on/off + 35 % part-off dim are clear;
  - TUTTI marking: a touch-down on a rail / rank axis marks it (one per touch, no drag); every UNMARKED column (all four rails) / rank box (both axes) fades to 30 % while a mark exists; marked ones stay full; cells/arrows/dots/lane-numbers never fade;
  - TUTTI firing BY EAR: when included lanes hit together and one reads a marked column / plays a marked rank, the others play the fire rank on that step (lowest lane wins); verify no stuck note and it only moves same-beat hits;
  - LOOP: a one-finger drag on the rails sets the span (anchor fixed, drag min…max); the rounded rect draws over the span in all four rails; every included lane's riff loops the span (and the stack plays the loop column's rank); the rank axes still set a rank hold during a loop;
  - RELEASE: SLIP snaps the riff walk back on release; CONTINUE carries it on from the last looped/held column (subtle — listen across a release); offsets reset at a melody restart / transport stop;
  - LATCH: a hold/loop stays after lift when ON; a < 250 ms tap on the already-latched value (or inside the latched loop) clears it; LATCH-off and a TOUCH-mode change clear it; a latched value survives a tab change;
  - KNOWN / deferred: STACK CONTINUE (§7.3) is not built (riff only); the TUTTI capture uses the lane's resolved riff/PLAY-AS params so TUTTI-under-random-mode-roll, POLY (read as 8 columns), per-lane LANES mute (only SOLO silences a trigger) and a chord stack's lowest rank as representative are limits; the rails' marked STEPS aren't individually announced to VoiceOver (the rank boxes are, ", tutti"); the ribbons' touch actions stay VoiceOver-unavailable (as the scrub ferry).
- STYLE PASS 1 (2026-11-17): cards separate from the ground WITHOUT outlines, in AUM, in daylight (card #17191E on the host dark).
- STYLE PASS 1: controls read as pressable without borders — especially off pills, off tiles and the borderless ALT override pills.
- STYLE PASS 1: the neutral #DFE3EA selected look is as quick to find as the lane-colour one was, on all four cards at once; the riff mono tile no longer lights in the lane colour (the pass's most visible conversion).
- STYLE PASS 1: medium-weight keys (#959BA6) are legible at their smallest sizes (5.5 pt CANON "BY"/"UNIT", 6 pt FILL tile labels; the RESETS tile names over the ruler lost their brighter #C4C9D1).
- STYLE PASS 1: dimmed ALT controls still read as "following main", not as missing (the band panels no longer draw).
- STYLE PASS 1: the tape's 5 pt #F0475B dot is noticed when recording (the red glyph + glow are gone); the SWING-away-from-50 cyan tint was removed — check the loss on device.
- 2026-11-17 LANE STRIP CLARITY (§11): 4 pt colour bars still tie each hit to its riff grid column at 16 steps; resting bars read as a contour without making the cells busy at 8 and 16 steps; white sounding bars read on all four hit colours and riff/stack are told apart by width; the 2 pt tick is easy to follow at fast tempos and on a lane with no hits; lanes with different band heights on one screen don't look inconsistent; the even hit colours still read as each lane's own colour.
- 2026-11-17 RIBBON SETTINGS REMOVED + HELD RIBBON HIGHLIGHT: the settings button is gone from the riff panel and nothing else moved; holding the column ribbon fades every other column (rails + grid cells), holding a rank ribbon fades the other rank rows (axis + cells), the stack ribbon likewise on the STACK grid; the crossing cell stays full under both holds; the 30 % fade reads as "everything else is not playing" without hiding the grid.
- 2026-11-18 AU ICON PROBE: RAN — ICON NO (the device registers no icon for our component). 2026-11-19 follow-up: reinstall the new build (full-size AU icon set), re-run the probe v2 (our lines + the CONTROLS line), and check AUM; report all lines verbatim.
- 2026-11-18 RATCH + VEL STRIP GESTURES: on the RATCH and VEL panels' four output strips, a vertical drag changes HITS (up adds, down thins), a horizontal drag OFFSET, a pinch STEPS, a tap toggles a step (hand-edit) — verify the touch FEEL (drag sensitivity ≈ one slot per step, tap-vs-drag disambiguation on the ~20 pt strip, pinch to change step count), that a hand-edited pattern reads clearly on the strip and the HITS readout follows it, and that a hits/offset/steps drag visibly REGENERATES the Euclidean pattern (clearing the hand-edit — the "Simpler" model). CC is deliberately untouched.
- 2026-11-20 RIFF TAB V4 (§12): the dark tile still reads as "riff on" next to "riff off" in all four lane colours; the lane-colour PLAYING note in the tile is visible at tempo, including yellow and green; skipped walk cells (1 pt lane@0.32, number #4A4E57) are still noticed without competing with the upcoming cells; unlit walk cells (#1D1F24) are faint enough not to texture the card but still give the ranks a scale; the direction segmented control is as easy to hit as three separate buttons and the selected arrow is now clearly ink on the #DFE3EA pill (also check the RHYTHM-tab directions + FLIP NOTES got the same fix); the half-tile stepper tap targets feel right and don't cause mis-taps, and every stepper's chevrons now sit the same ±18 from its value. IMPLEMENTATION-OWED (I could not see these): the reset tick now draws as an UN-CLIPPED overlay in the 8 pt tile↔walk gap (confirm it is not clipped away on device — if it is, it must move up to riffRowA); STRIDE fills the band's full height with NO background beside ADVANCE EVERY's filled tile (confirm that reads as a sibling, not unfinished); the RIFF OCT key at 10 pt doesn't truncate/overlap the boxes on the narrow iPad-mini width; the cell height now grows with the body (6.4 at the real A=79, up to 8.0) — confirm the taller cells + any spare height under the walk look right on a tall iPad.
- 2026-11-19 HEADER v2: (§13) the PLAY RIFF / PLAY STACK masters read as performance buttons and on-vs-off is unmistakable at a glance; the four pips read as "which lanes" and the 30%-filled pip reads as "will return"; a faded (40%) lane-card PLAY button reads as held-by-the-header, not broken; the dimmed next chord (#5C626C) is readable but clearly secondary to the current chord (#D6CBFB/#AAB0BA); hitting the masters in AUM during play feels immediate, and mapping "Play riff"/"Play stack" to a controller in AUM toggles the header button; the amber (#F5B54A) MIDI lamp reads clearly as a lit lamp and is plainly a lamp (outline) when unlit; the key always reads in full ("C MINOR", never "C MIN…") at every window width; ■-twice (return to 1·1) is discoverable enough and nobody hits it by accident mid-set; the ▶/■ split reads right (▶ cyan while playing, ■ square active while playing); the bar·beat readout + beat pips track the transport.
- 2026-11-19 HEADER v2 §3.6 FIT (DEVICE-OWED, NOT YET BUILT AS A LAYOUT STEP): the pure `euclideousHeaderFit` ladder (none→drop next-chord→drop wordmark→masters-to-own-row) is tested, but the LIVE header still uses the existing A/B/C reflow (masters sized into the UTILITIES group, so it fits and does not clip). To confirm on device and decide the exact realization: in AUM landscape (~1140) with both grids in use nothing is clipped; in PORTRAIT whether the masters should move to their OWN row (step c) — NOT built yet (would split the masters out of the UTILITIES group / add a third row; and the standalone §3.6(c) "masters to the trailing end of the transport row" is likewise unbuilt). Paul to confirm the portrait behaviour on device before the structural layout change is made.
- 2026-11-20 AU UI CPU WHEN HIDDEN: an AUv3 left PLAYING with its UI non-frontmost pegged a core at 93% (SwiftUI TimelineView animations never pausing — FourfoldAU.cpu_resource report 2026-11-17). Fix: `pulseLive` (and so every `TimelineView(.animation)`) now ANDs in `fourfoldViewAppeared = uiAppeared && appActive`, driven by the AU view controller's `viewWillAppear`/`viewDidDisappear` (AUv3) and `scenePhase` (app). DEVICE-OWED: in AUM, with the plugin PLAYING, (a) hide the plugin UI / switch to another app and confirm the CPU drops (was ~93%); (b) re-open it and confirm the animations resume and the UI isn't frozen/stale; (c) confirm audio/MIDI keeps playing throughout (the render thread is untouched). Re-run the cpu_resource scenario on the current build to confirm the watchdog no longer trips.

---

## ENGINE HARDENING 1 (2026-11-22) — items now covered off-device, and the one new device-owed item

**NEW device-owed [engine-behaviour / host-compat]:** **BOUNDARY-STAMPED EVENTS.** ~1,410 note events across
30/32 corpus documents are emitted stamped at exactly a render window's exclusive end (buffer offset ==
frameCount in a real AU). Off-device this is proven harmless — the absolute sample is musically correct
(determinism + block-size 64–4096 + sample-rate 44.1/48/96 kHz invariance all confirm the sample) — but whether
a strict host clamps, defers to the next buffer, or doubles such an event is host-specific. **Check in ≥2 hosts
other than AUM** (e.g. Logic/AUM/Cubasis/Loopy): record the All output over a doc with hits on bar lines (e.g.
a 1/4 lane) and confirm no bar-line hit is dropped or doubled. `FourfoldTests/RenderInvariantTests/
testReportBoundaryStampedEventCount` prints the current count.

**Now covered OFF-DEVICE by this ferry (previously device-owed [engine-behaviour] items — downgrade/close):**
- Buffer-size timing displacement (the "odd timing" investigation, L436–444): the engine is block-size
  invariant to within one sample across 64–4096 + per-window-varying blocks (RenderInvariantTests). Any audible
  wobble is NOT engine block-size dependence — it is downstream (confirms the earlier timing-wobble diagnosis).
- ADVANCE EVERY 5–8 (L204–209): fuzzed (HardeningFuzzTests draws 1…8) with no stuck/doubled/dropped hit.
- RESTART UNITS cross-lane / schedule rebuild mid-play / odd bars (L142–151): exercised by the corpus +
  transport fuzz under the invariants (still DEVICE-owed for the UI-closed headless-meter path specifically).
- CHORDS hit-on-chord-change, SAME-NOTE GAP GUARD, GENERATOR SILENCE-LEAK, LANES/MUTE off-clamp, CHORD CANON
  delay (L369–371, L96–97, L456–459, L91–96): rendered across the corpus + Kernel host with balance/stuck
  invariants green; the live-MIDI-canon-by-ear remains device-owed (feel, not correctness).
- HOLD/LATCH continuous apply, note-off-without-on, 100 held notes, CC120/123, sustain, notes-while-stopped
  (L334–341 + raw-MIDI edges): KernelHostTests, all clean under the stuck trap.
- Transport edges / panic / all-notes-off / document-replace / reset leave no stuck note (the whole stuck-note
  class): KernelHostTests + the transport fuzz, under the DEBUG stuck trap. By-ear "no click" at the edge stays
  device-owed (feel).
- Concurrent render/publish/poll has no data race (AU UI CPU / publish safety): TSan clean.

## STACK WHEN ferry (2026-11-22) — NOTE/REST/GAP + FIRST, CHANCE gone
- GAP on a sparse lane sounds like the lane answering itself, not clutter (§10).
- FIRST reads as phrase marks (a chord per phrase) at slow and fast tempos (§10).
- The four WHEN toggles are comfortable to tap at 23 tall, and FIRST's 10 pt gap reads as a separate control (§10).
- A gap-step footer mark under an empty step reads clearly, and the step keeps its gap look (§10, §6.1).
- v1 tradeoffs owed (engineering, not just feel): a GAP-on lane's RING cycle phase is still hit-based (doesn't count
  gaps); a gap stack uses the normal notes gate (no RING length); the footer's GAP-on stack snap set is every step, so
  a jittered hit-stack note is placed on its rounded step rather than corrected to its authored hit; gap stacks don't
  yet trigger the PULSE strike animation (they are in the roll/grid/RANKS/MUTE-roll, which read NoteRollRing); and the
  GAP-on render path isn't in the --alloc corpus (alloc-free by construction — same primitives as the hit path).

These stay DEVICE-owed (feel/audibility, not correctness): every "no click / by ear / sounds right" item, reel
paging groove, random-mode landing feel, the live-MIDI-canon timbre, and the iPad pass itself.

- RIFF SOURCE ferry (2026-11-22): the tile reads as a selector (RIFF + source tab + chevron) and its tab is legible in all four lane
  colours; the source's colour on the tile and on PLAY RIFF is noticed at a glance; the picker's contours are distinct enough to choose
  by and its rows are easy to hit; FOLLOWS YOU is legible at 8 pt; the dimmed borrowed controls read as "someone else's", not broken;
  a reader's walk strip (the root's walk in the reader's colour) is not confusing; setting lane 3 to read lane 2 SOUNDS like lane 2's
  line in lane 3's rhythm (unison / parallel at TRANS / mirrored at FLIP); muting lane 2 leaves lane 3 playing; back-to-own restores.
- RIFF SOURCE §9 lane-strip + mute-roll (2026-11-22): on a READER's lane CARD, the riff chips sit at the borrowed ranks (what actually
  sounds, matching the source's line) AND are drawn in the SOURCE lane's colour — it reads clearly as "this lane is playing lane X's
  line", the source colour is distinguishable from the reader's own, and the current-chip ring (the reader's own colour) still tracks.
  On the MUTE tab, a reader's upcoming GHOSTS now land on the borrowed pitch (so the predicted roll matches what the output emits). The
  nil-borrow gap (before the source's first hit) draws as a no-chip rhythm hit, not a wrong note. POLY readers keep the own-walk look.
- **GRID CHANCE (ferry 2026-11-22):** the two `%` toggles are easy to hit without catching the rails / rank 1 / rank 8 /
  lane 1's header (the STACK toggle is 48×20, under the 22 pt floor by Paul's call — check it is still tappable). Sliders
  are easy to drag on 8 rows and 4 lanes at the portrait-AUM size without catching neighbours. CLR reads as a button, not
  a value, and clearing the whole axis does not surprise. The inert (30 %) ladder reads as unavailable, not broken (it is
  drawn as a card-tinted scrim — confirm it looks dimmed, not blanked). Thinning by rank/position/lane sounds intended at
  20–60 %. The outside-tap close does not eat taps meant elsewhere in the panel. POLY riff is NOT gated (no creation UI) —
  confirm the toggle on a POLY document is not misleading. The stack-cell 35 % dim also dims that cell's sounding glow.
- EUCLID FROM §12 + AMENDMENT §7 (2026-11-23): the FROM row's chips are comfortable to TAP at the ~36 pt row height in
  AUM, both orientations; the shortened OFFSET/TILT (~50.5 pt) are still comfortable to DRAG; source-coloured HITS/STEPS
  numbers + the 50 % root-colour box border read as "borrowed" at a glance in all four lane colours (and the locked chip's
  dashed/dimmed look reads as "can't pick — would loop"); the ×2 / ×½ / ×3/2 speed line on the selected rate button is
  legible at the 36 pt tile height (STOP + report if it clips); the cross-card edit PULSE (root card + edited follower's
  HITS/STEPS boxes go 2 pt full, fade 0.3 s) is noticeable across the 2×2 cards but not distracting during a performance;
  editing through a follower feels like reaching the source, not a bug; and tapping the lit FROM chip restores the
  follower's own untouched pattern. Deferred/approximate (flag if wrong): the pulse's instant-on vs 0.3 s-fade is a single
  eased transition both ways; the root card's STRIP top-line pulse and the MIX strip's hits/steps DRAG write-through are
  NOT done (the MIX strip TAP does write through); RESETS tiles on a follower still read the follower's own pattern.
- EUCLID FROM adopted-colour (2026-11-23, Paul): a FOLLOWING lane's comet strip draws its LIT (hit) cells in the lane it
  adopted (the ROOT's colour), full strength — confirm it reads clearly as "playing lane X" on every tab and in all four
  lane colours, and that the comet head staying the lane's OWN colour isn't confusing. (The step COUNT already shows the
  source's — e.g. 16 for an 8-native follower of a 16-step lane — proven by `EuclidFromTests.testFollowerOfA16StepSourceShowsSixteen`;
  if a reloaded session still shows the native count, it predates the slice-7 decoder fix and the FROM link must be re-made.)

- **GRID CHANCE amendment 1 (Paul 2026-11-24) — reverted to per-box CLR (supersedes the 2026-11-23 single-button ladder):** confirm on the iPad in AUM — (A1) no title/caption anywhere in the chance editor (the "POSITION CHANCE" ribbon over the RIFF|STACK switch is gone); (A2) the rank axis shows its per-box numbers, with a 10 pt "CLR" box only on ranks under 100, and a tap on any CLR clears the whole axis; (A3) the unchosen ladder — the rails when RANK is chosen, the rank column when POSITION/LANE is — reads as dimmed (~30 %) and takes no touches; (A4) the slider value sits at the END of its fill (inside it in dark ink, or just past it in light), never pinned to the track's far end; (A5) the riff arrows + stack dots stay visible, full-strength, ABOVE the opaque sliders while an axis is chosen, and the cells beneath read at ~35 %; (A6) the "%" toggle is lit (filled) whenever the grid has any value under 100, open or closed — confirm it is NOT dark when values are set (reported already-correct in source); (A7) rank sliders are horizontal, position/lane sliders vertical. All at the portrait-AUM size on 8 rank rows / 8 columns / 4 lanes; a tap outside the grid still closes.
- **GRID CHANCE amendment 2 (Paul 2026-11-24) — the `%` toggle shows chance in action (§8):** confirm on the iPad in AUM — (1) the SOLID (fired) and HOLLOW-outline (dropped) flashes are easy to tell apart at 1× on the riff toggle's very thin cells (40 × 2.81 pt each at the landscape reference; 3.69 × 34 pt for the stack rank cells); (2) at fast tempos the flashes read as activity, not flicker; (3) the riff toggle's top-to-bottom cell order (rank 8 at the top → rank 1 at the bottom) reads sensibly, and the stack toggle's left-to-right order (rank 1 / lane 1 at the left). Also: with chance set the cell strip replaces the `%` and lines up with what's heard; with nothing set the plain `%` returns.

- **KIT SOURCE (ferry 2026-11-23, on `feature/kit-source`, not yet landed):** a per-lane KIT source — the lane's pool is
  exactly 8 fixed drum notes (rank 1→8, stored order), no pitch change reaching them, each rank with its own velocity
  (0–100 %). Off-device checks done: golden BYTE-IDENTICAL (kit paths gated off for every non-kit doc), `KitSourceTests`
  + `KitSourceRouterTests` green, alloc audit (pending at time of writing — see below). Device-owed:
  - **Sound** (can't hear it): a KIT lane plays its 8 drum notes with NO key/octave/transpose/ALT movement; each rank
    at its own velocity (0 % sends nothing yet the walk still advances); duplicate ranks hitting one output sound once
    at the higher velocity; turning KIT off restores the lane's held-MIDI/chord/key pool.
  - **POOL headphone** on a KIT lane auditions the kit at the per-rank velocities (not a flat 100).
  - **SOURCES row look** (§5): the KIT chip in PICK's old slot (today's chip + lamp); with KIT on, the MIDI IN / CHORDS /
    KEY chips, the MIDI row and DELAY CHORD dim to 42 % and do nothing (a tap on a dimmed chip turns KIT off AND toggles
    that chip). POOL cells show rank · name · note with a lane-colour velocity fill.
  - **Kit editor** (§4): the overlay opens on a POOL-cell tap, closes on × / outside tap; the 8 rank cells, NAME field
    (keyboard entry on an AUv3 in a host is the unknown — confirm the text field is usable or needs a different control),
    the VEL fill tile, the two-octave keyboard (keys ≥ 22 pt, legible labels), octave ‹ / › stops, RESET GM. A key tap
    assigns the note + GM name + sounds it; the previous-note mark shows; every action is one undo step.
  - Layout legibility of the editor at both AUM sizes (portrait + landscape) — all frames are from the pure
    `euclideousKitEditorLayout`, device-owed for feel.

- **DRUM MODE (ferry 2026-11-23, on `feature/kit-source`, not landed):** one drum per lane, a velocity ramp across the ranks (§8):
  - The KIT | DRUM switch reads as two choices at its real width (switch ≈ plainW+48 ≈ 108 pt at the 1190 reference; MIDI IN / KEY narrowed to ≈ plainW−24 ≈ 36 pt — confirm "MIDI IN" is still legible at that width).
  - A 40–100 ramp under a riff walk sounds like accents, not random loudness, on a GM drum app and on one analogue-style machine; DOWN reverses it.
  - The VEL two-thumb slider's thumbs are easy to grab apart when they're close together (each half of the row goes to the nearer thumb).
  - The four default drums are right on a GM drum app from fresh (lane 1 KICK 36, lane 2 SNR 38, lane 3 CH 42, lane 4 CLAP 39), rank 8 loudest.
  - The DRUM row (name + note + chevron, the ramp UP/DOWN four-bar icons) and the POOL cells' ramp-velocity readout are legible at both AUM sizes; the drum picker (taller keyboard, no ranks/NAME) and the kit editor's DRUM button read correctly.

- **INPUTS MODE (ferry 2026-11-24, on `feature/kit-source`, not landed):** MELODIC · DRUM · KIT first; drum lanes dim what they can't use (§9):
  - MODE reads as the card's first choice at real size in all four lane colours (the three-segment control under the Euclid strip).
  - The DRUM and KIT cards (fewer rows) don't feel empty or unbalanced beside a MELODIC card.
  - Half-step notes (gate 0.5) sound right on a GM drum app and on a sampler in gate mode; ratchets sound as before (RATCH spacing is step-based, unchanged — only the note length shortened).
  - The dimmed controls on MIX (OCT, GATE) and ALT (OCT, GATE pills) and STACK (VOICES/SPREAD/BASS on DRUM) read as inactive, not broken.
  - SOURCES (MELODIC) shows MIDI IN · CHORDS 1 2 · KEY untruncated at the new widths (w ≈ (fullWidth−50−15)/3.5 for MIDI IN / KEY, 1.5× for CHORDS).

- **KIT EDITOR V2 (ferry 2026-11-24, on `feature/kit-editor-v2`, not landed):** amends the kit/drum/inputs-mode device list — the half-step-gate item is SUPERSEDED (gate is now live everywhere). §8:
  - The taller keys and their names, numbers and rank badges are legible at real size (black-key number/name especially — narrow).
  - OCT moves a GM kit onto a device that places the kick at 24 or 48, and the names still read right (they don't become the new notes' GM names).
  - The open-hat kit (TO KIT from CH, then rank 7 → OH, ▲) sounds like accents opening the hat.
  - MIX's gate on a DRUM lane audibly shortens and lengthens notes on a sampler in gate mode, and changes nothing on a one-shot drum app (§1.4).
  - The kit editor header (KIT · OCT · SEMI · DRUM · RESET GM · close) fits inside the overlay at both AUM sizes without overlap; the title no longer escapes to the screen edge.

- **FILL STEP FLASH (STEP DISPLAY part 2, ferry 2026-11-25, LANDED):** the lane card step grid holds a hit-changing fill's set while it plays. On the device:
  - An ALL fill lights every step box in the lane colour for the fill; a FLIP fill flips which boxes are lit; the boxes snap back to the standard pattern the instant the fill ends (no stuck-lit box).
  - A standard hit the fill silences (FLIP, BREAK) reads clearly as a rest box; a standard rest the fill plays reads clearly as a lit hit box.
  - A reorder/retime-only fill (SPEED, REVERSE, RUSH with hits KEEP) leaves the boxes looking exactly like the standard pattern (no flash) — only the comet moves.
  - The lit boxes line up with the comet/playhead as it sweeps the fill.
  - A CHANCE<100 or SHUFFLE fill: the comet and the lit boxes agree with what actually sounds (the plan-lane fix).
  - Legibility of the box recolour vs the riff/stack chips still showing the standard pass (the chips are NOT recoloured — confirm it reads clearly or decide the chips should follow).

- **KIT TEMPLATES (ferry 2026-11-25, LANDED):** a device template picker in the kit editor. §9:
  - Each VERIFIED/SECONDARY hardware template plays the right voice on every rank, on the device, from a fresh KIT lane: TR-8S, RD-6, RD-8, RD-9, Volca Beats, Drumlogue, MPC, Circuit Rhythm (the emitter must send on channel 16).
  - Volca Beats rank 8 + keys 67 and 75 play crash, agogo and claves (the three `*` notes are the GM guesses — check Korg's full chart).
  - Ruismaker in AUM plays KICK (rank 1) through OH (rank 8) with its default keymap; the key names match its channels.
  - Microtonic for iPad answers 36–43 as the desktop manual says.
  - Each COMMUNITY row before it leaves the DEBUG flag: Gadget (one drum gadget), Koala (pad order on the default grid), DigiStix.
  - The picker rows are easy to hit and read at real size; the header template button truncates (not widens) a long name at both AUM sizes.
  - NOTE (reversal to confirm): §4.2 makes a key tap NAME the rank again (device/GM name) — this undoes the KIT SOURCE "keep the label on note-pick" fix. Confirm this is wanted now that names are device-aware.
  - **DRAFT 2 (2026-11-25, not ratified):** the expanded chart (17 apps / 16 hardware) and the maps/rows split need a device pass across the new rows — the TR family (TR-06/707/8/8S/09/909/1000) sharing one map, the chromatic-from-36 apps (BeatHawk, FAC Drumkit, GR-16, Koala, Gadget, Microtonic, Ableton), AR-909, EG Pulse/EGDR808, Hammerhead, MV-08, Ruismaker FM, VA-Drum SM/2, MPC Classic, SP-404MKII (community). Confirm each device's actual keymap against the charts. The picker now opens scrolled to the current row with a fixed GM row + section labels — check the scroll lands and the fixed rows read at both AUM sizes.

- **RESETS V3 (ferry 2026-11-24) — the ALL reset + the reworked RESETS tab (landing in slices):**
  - Engine (A/B/C) is verified off-device (goldens/alloc/tests); ALL can't be set yet (the ALL row is slice F), so there is nothing audible to check until F. When F ships: confirm an ALL restart is HEARD where the ALL ruler shows it, and that every lane resets together on its bar lines.
  - Slice D (the tile): the two block rows read as rhythm (passes) above and melody (riff cycles) below against ONE time; cut ticks are visible in all four lane colours and don't read as playheads; a free lane reads as free (grey, no cut); the host-bar/beat grid density reads sensibly at both AUM sizes; the two "N OF M" values don't truncate at the portrait-AUM width. KNOWN transitional: the old controls (two sections + link row) still render below the new tile with a blank gap where the old melody tile was — slice E tidies the layout.
  - Slice E (the controls): a LINKED lane reads as one compact part (one units row + one counts row); a SPLIT lane clearly labels RHYTHM then MELODY; the link button's on/off is obvious and splitting reads as revealing MELODY; the card's `−` isn't hit while reaching for `+`; "2,1,1" enters in four taps, any count steps down with a tap/drag, and `−` empties the row (deactivating the chain at the last link); the §3.1 content height fits at both AUM sizes.
  - Slice F (the ALL row): the row reads as sitting ABOVE / governing the four lanes (the cards visibly shrink to make room when RESETS is selected); the count chips' drag-to-step / tap-halves / long-press-to-remove feel is comfortable at the row height; the `+` default (4 bars) is sensible; the live "bar N of M" + mini ruler track the heard reset; and — the one audible check the whole ferry gates on — an ALL restart is HEARD where the row's ruler shows it, with every lane returning to its transport-origin state together on the chain's bar lines. Fit at both AUM sizes (the row + the shrunk cards).
  - Slice C-toggle (HARMONY "Honour restarts"): the HONOUR row reads clearly as a third row under ADVANCE / RESTART in each grid's popover, and the 3-row popover fits at both AUM sizes without clipping the grid beneath; with the toggle ON and an ALL chain set, a LOOP / RIFF-advance grid is HEARD stepping on each ALL reset (OFF, it ignores ALL — the default). One audible A/B: the same grid + ALL chain should sound different with the toggle on vs off only if the grid uses LOOP/RIFF advance or restart.

- **COMPACT LAYOUT + LANE STRIP STYLE (ferry 2026-11-26) — the new lane-strip look + the Compact layout (landing in slices):**
  - Slice 2 (the lane strip style, §4; everywhere the strip is drawn — the 2×2 lane cards, the MIX card back, random/lock cards): the restyled strip reads well and loses nothing it showed before (§4.8). Specifically — the HITS stay readable on a lane playing riff AND stack at once (both chip rows present); the PLAY RIFF/PLAY STACK buttons (filled #25272C, lane tint while running, filled triangle) read as part switches and the running vs stopped states are obvious; the §4.7 playhead glow (10 pt blur, lane100 @ 40 %) reads as THE PLAYHEAD and not as a selected/edited step, in all four lane colours; the 0.15 s rail fade when a part starts/stops isn't distracting while performing; the names RIFF/STACK (10/9 pt, leading-aligned, 7/6 inset) don't truncate at the card's play-button width.
  - §4.4 DECISION (device-owed legibility): the stack-chip number uses a FIXED ink split (#E4E6EA on dark ranks 1–4, #16171A on light ranks 5–8), which drops the mid-dark ranks' contrast below the old 4.5:1 (rank 3 ≈ 3.25:1, rank 4 ≈ 2.52:1). Confirm the digits on ranks 3–4 are still readable on device; if not, Paul may revert to the WCAG per-rank pick.
  - §4.5 DECISION (kept as-built, flag): the rank line inside a hit was KEPT showing the per-voice resting colour / white-when-sounding (not flattened to the spec's "2 pt white @ 60 %"), to preserve the per-voice information §4.8 protects. Confirm this is the wanted look vs the flat-white version.
  - The rail-edge corner squaring was dropped with the button's outline (the 2 pt rail now sits on the tile's r7 rounded corner) — confirm the rail meets the tile cleanly.
  - Slice 4 (the Compact layout, §2/§3; force it with the dev COMPACT = ALWAYS toggle, or a host window below 1190×726 landscape): every control in Compact is at its FULL size or larger (nothing scaled until the window is below 730×594). Specifically — the lane CHIP is easy to hit without catching PLAY RIFF; which lane the card belongs to is obvious at a glance (the chip highlight + the card's 2 pt lane-colour top line); every tab's card is whole at 900×600 (the dense MODE / INPUTS card especially); the right 6-tab panel reads clearly and the body-only grid/emitter panels don't show an awkward reserved-tab-row gap; the overall proportions/spacing of the left column (strips panel + card) and the right column read well at AUM's / Loopy Pro's / Drambo's usual plug-in sizes.
  - §2.6: MIX / HARMONY / KIT scaled into the ~476-wide Compact left region — confirm they're legible at scale (or decide they want the full body width).
  - Below 730×594 Compact scales uniformly — confirm the scaled-down Compact still reads (it should be rare; most windows are above it).

- **RESETS V3 AMEND 1 (ferry 2026-11-27) — the value-strip / ALL-row / notch rework (§9):**
  - The FREE ALL row reads as free AND as an invitation to pick a length (the eight slots + a grey "FREE"); a slot tap obviously turns it on.
  - The value strip's value buttons are easy to hit at their narrowest (the 26 pt floor; a strip that reports `under26` is too tight); the ⌫ isn't hit by mistake when reaching for the last value.
  - The strip under a card's counts reads as belonging to the RINGED chip (the 1.5 pt ring + the strip directly below it); the melody section moving down under it isn't jarring.
  - The notches read as CUTS at a glance in all four lane colours (the 3.5×5 track-colour cut-out at the trailing-top corner, leading corners still rounded) — distinct from the white bar/beat grid lines; confirm a run of close cuts drops its crowded notches cleanly (the <3 pt rule).
  - JUDGMENT CALLS to confirm: the ALL restart glyph reuses `arrow.clockwise` (no glyph existed in the built label) — confirm the mark; the split-row labels are drawn CENTRED in [x10,x64] to line up with the tile's centred labels — confirm they read as one column; "N OF M" / the chips / the ruler truncate rather than shrink on a narrow AUM width — confirm nothing important is lost.
  - A MELODY-chip value strip can push a short card's content past its box (drawn, not clipped) — confirm it doesn't collide badly at AUM's smaller heights; if it does, a floor/relayout is owed.

- **DRUM SWAP (ferry 2026-11-29):**
  - "Every seventh open hat" (SWAP on, 46, 1 of 7) against a 9-of-16 closed hat sounds like a drifting open hat, not a mistake, on a GM drum app.
  - The swap pattern's cells are easy to tap at 7, 16 and 32 cells, and the drags (vertical = hits, horizontal = offset) don't toggle cells by accident.
  - The hollow swapped hits read clearly on the lane strip in all four lane colours.
  - Losing the card's velocity controls (the old VEL section / ramp / headphone, now gone) doesn't block anyone in beta — note what testers ask for.
  - The simplified DRUM card (MODE · DRUM · SWAP · pattern · GRID + APPLY) is legible at AUM's smaller heights; the GRID placeholder reads as "coming", not broken.

- **DRUM SWAP AMENDMENT 1 — LAYER (ferry 2026-11-29):**
  - A clap layered on 1 of 4 snares (LAYER, 39, 1 of 4) sounds like one doubled hit, not a flam, on a GM drum app and over MIDI to hardware.
  - The two pills (SWAP above LAYER) are easy to tell apart and to hit at real size.
  - Layered hits (filled + white outline) and swapped hits (hollow) are distinguishable on the lane strip in all four lane colours.
- **RESETS V3 AMEND 2 (ferry 2026-11-29) — the three reset buttons (§7):**
  - The three buttons (RESET LANE · RHYTHM · MELODY) read as "what this lane resets" at a glance, and lit vs unlit is obvious in all four lane colours (lit = lane100 @ 20 % + a 1.5 pt lane100 ring + white text).
  - Lighting a button and picking a count in the strip it opens feels like ONE action (the strip opens on the new chip; ⌫ cancels the add).
  - A card with RHYTHM and MELODY both lit (two labelled rows, + a strip) stays readable and fits — §3.4's content height is 274 pt; confirm it isn't clipped at AUM's smaller lane-card heights (it's drawn at the formula's values, never shrunk).
  - "RESET MELODY" doesn't truncate at the real plug-in widths (the label-width floor is an estimate, ~86 pt per button ⇒ TW ≳ 270).

- **DRUM LADDER (ferry 2026-11-29):**
  - The default ladder (ghost·ghost·normal·normal·accent·accent·flam·roll) sounds musical with no setup on a GM drum app and one hardware drum machine.
  - Flams sound like flams (the forward-only fallback: quiet grace at the hit, loud main 20 ms later), not doubled notes or late hits, at 90 and 140 BPM.
  - A riff walk over stack-chosen ranks sounds like a build and a breakdown, not noise.
  - The role glyphs are readable at real size, especially FLAM and ROLL; the LADDER row + DYN are legible at AUM heights.

- **DRUM LADDER AMENDMENT 1 (ferry 2026-11-30):** the DRUM card fits without scrolling in AUM's plugin window at its default size and full screen, and in the standalone app (all 4 lanes in DRUM); SWAP off reads as off across the selector, boxes and pattern.

- **DRUM SWAP VISUAL (ferry 2026-11-30):**
  - The white second-drum flash is noticeable in peripheral vision while watching another lane, at 90 and 140 BPM.
  - "+46" (LAYER) chips are legible at 16 steps at real size, without touching their neighbours.
  - Hollow second-drum notes are distinguishable from filled main-drum notes in the MUTE roll in all four lane colours.
- **DRUM LADDER AMENDMENT 2 (ferry 2026-11-30):**
  - Rolls now sound tight at any hit gap (the fixed 1/32 spacing) — the "hanging roll on sparse lanes" is gone.
  - Rolls rise audibly (60 → 100 %) at various tempi and step rates.
  - A flam/roll on an isolated hit (> 2 steps clear) now reads as a clean accent, not a mistimed roll.
  - §3's next-hit lookahead ignores FILL/ALT extra hits — check a FILL region doesn't wrongly demote a roll that is actually dense once filled.
- **DRUM LANE STRIP (ferry 2026-12-01):**
  - The role glyphs on the strip's top row are legible at 16 steps at real size (ghost dot / short bar / tall bar / small+tall / three bars, scaled to the small header band).
  - PLAY SWAP muting the open hats on a hat lane is quick and obvious during playback (the right button reads SWAP/LAYER, dims + inert with swapOn off).
  - The drum hit looks read in all four lane colours — normal (lane fill), hollow SWAP, lane+white-border LAYER, white flash while a second drum sounds.
  - The §3.4 dims read: PLAY DRUM off ⇒ the top glyphs + normal hits at 42 %; PLAY SWAP off ⇒ the bottom chips + second-drum hits at 42 %.
  - The §4.2 VISUAL dims NOT yet applied (functionally inert already — the engine ignores a drum lane's riff/stack): the riff-panel STACK grid column/ranks, the ribbon toggles, the stack emitter toggles and grid CHANCE for a drum lane. And the MIX riff-row "DRUM" text label (no row text slot in MIX v2).

- DRUM GRID AMENDMENT 1 (2026-12-01): the DRUM tab + its FOOT row (LINK · LATCH · gear) read correctly in AUM's compact layout and full screen and in the standalone app; opening settings replaces only the pads (never covers the tab strip or foot); the SWAP-off pattern reads as off (42 %, lit borders included) and the strip's role glyphs are tell-apart-able at the compact band height (the ≥9 pt box, taken from the hits).
- DRUM GRID FEEL + RATE follow-ups (2026-12-01): FEEL ±3 now a clear, full 1/32 of swing at any host buffer (test at 90 and 140 BPM, small and large buffers — the earlier and later shifts should sound symmetric now, not converge at small buffers); a RATE change (×1↔×2↔×½) lands cleanly on the next host beat with no skipped/doubled step or drift when the pad is moved mid-bar.
- DRUM COUNT (2026-12-02): offbeat hats from a four-on-the-floor kick lane (LAYER, DELAY 2) sit tight on the grid with swing on and off, at 90 and 140 BPM, on a GM drum app and over MIDI to hardware. MISSES at GHOST velocity sits UNDER the main pattern rather than fighting it. Dragging the lane's hits up/down while MISSES or DELAY is set feels musical, not chaotic (note any position that sounds wrong). The four SWAP boxes (HITS·OF·OFFSET·DELAY) and the COUNT segments (HITS·MISSES·PASSES + FIRST·LAST) are easy to hit at real size; the DRUM card fits without scrolling (COUNT replaced LADDER, −14 pt). The strip's dashed rest marks + the moved-hit (#24262B dashed) marks read clearly in all four lane colours; the pattern-row playhead tracks the right cell under MISSES/PASSES.
- FIRST NOTE AT HOST START (2026-12-02): in AUM, step 0 lit on all four lanes, tempo 20 bpm, start the transport FROM STOPPED — the first note must now sound (the previously-dropped beat-0 hit). Re-check at a normal tempo (120+) and with a MIDI-held source as well as CHORDS; confirm the first downbeat is never silent on start, and that a host count-in (if the host has one) still begins sounding at bar 1, not during the count-in.
- DRUM COUNT AMENDMENT 1 (2026-12-02): a MID fill bar every N passes (4-hit snare lane, PASSES 1-of-4, MID, LAYER toms on hits 2 & 3) sounds like a deliberate turnaround/fill on a GM drum app, not a glitch; FIRST+LAST and all-three read musically. The three FIRST · MID · LAST toggles are easy to tell apart and to hit at real size (incl. on the iPad mini where each is ~40 pt before scaling); the lit/unlit states are legible in all four lane colours; the pattern-row VoiceOver value names the picks correctly.
- DRUM GRID AMENDMENT 2 (2026-12-03): each pad's two corner LABELS (Y top-left, X bottom-right) are easy to tap to open the axis picker WITHOUT catching the puck, and the puck still drags into either corner without opening a picker; the picker's 2-col choices are legible and hittable at every layout incl. the iPad mini. LOCK's snap-back is clear on release and the dashed lane-colour rings read as "where the puck returns"; LATCH ⇄ LOCK are never both lit; a double tap returns a puck to neutral. The % toggle's 4×2 cells read as the four pads at 1× and flash on each sub-100 roll; the two vertical DRUM/SWAP sliders are easy to set to the nearest 5 at the compact layout, and a second-drum-off pad's right slider reads as inert at 30 %. By ear: drumChance / secondChance thin each drum without shifting the groove's timing or the other counters. Compact-width note: at a narrow DRUM tab the LOCK tile and the % toggle can crowd (foot layout clamps the % flush-right) — confirm they don't overlap on the mini.
- MIX DRUMS (ferry 2026-12-03, slices 1–5 landed): on a DRUM lane MIX shows two live rows (DRUM / SECOND DRUM) — S · pitch tile · stack · VEL · GATE · NUDGE · A–D, no pool/fork/OCT. Device-owed (no simulator this session, no macOS reach for the views): the pitch tiles read at a glance as the drum each row plays AND as toggles (number over "C2"-style name); the dashed second-drum tile + "+" for LAYER are clear in all four lane colours; a band's two rows read as ONE lane from the plates alone (no fork); ±20 ms NUDGE is enough range for laid-back snares / pushed hats and 1 ms steps are easy to land; a negative NUDGE sounds tight (no self-flamming) on a GM drum app and over MIDI to hardware; the wider VEL/GATE feel better than the old widths. Also confirm: routing lane 3's second drum to D sends open hats to D and closed hats stay on C; a MODE-tab scrub updates the MIX pitch tile live; a MELODIC lane among drums keeps its old band and its A–D column lines up. LIMIT (reported): NUDGE has no negative lookahead — a −ms shift on a step within ~one render buffer of the window start clamps to the window start (never earlier); the DRUM REPEAT division stream is not nudged. STILL TO BUILD (slices 6–7): the MIX strip's drum hit-looks (swap hollow / layer white border / rest dashed / moved dashed / 2nd-drum flash) and the per-row lines are plain for now; VoiceOver strings are basic.
- DRUM GRID AMENDMENT 2 fix (2026-12-03): the picker now actually SELECTS — tapping a choice (RATE/REPEAT/FEEL, INTENSITY/VARIATION) or the axis letter changes/closes the mode (the earlier build's choice buttons had their tap target at the pad's top-left, un-offset — a gesture-after-`.offset` bug — so modes couldn't be changed). Confirm every choice selects on device. The puck now SWELLS + glows (lane colour) on each of its lane's hits via the shared STRIKE PULSE feed — confirm it pulses accurately in time (and decays) at 90/140 BPM, respects the device PULSE level (off/subtle/full) and Reduce Motion, and that the four pads pulse independently per lane.
- ALT tab on DRUM lanes (2026-12-04): on a drum lane the ALT bands read DRUM / SWAP and the OCT slot is a NOTE override. Confirm on device: the §8 case (a closed-hat lane, NOTE set to an open hat on ALT, UNIT HIT, MAIN 3 / ALT 1) plays the open hat every 4th hit; a GATE override audibly shortens/lengthens the drum note on an instrument that responds to note length; the NOTE control reads and behaves EXACTLY like the MODE tab's drum-note control (number + note name, chevrons, drag-scrub) at both references + the iPad mini (it sits in the ~121-wide OCT slot — check the field + chevrons aren't cramped); with the second drum off the SWAP band is dimmed + inert and its SWAP/LAYER tag is legible; turning the second drum on restores its saved overrides; MELODIC lanes' ALT tab is unchanged. §6 consistency: screenshot a DRUM lane on MODE · MIX · ALT and confirm the drum-note display, pills, dimming and spacing match (no drum launch-arg/UI-test exists to automate this; the controls are the shared components so drift should be nil).
- FILL · DRUMS (ferry 2026-12-04, slices `18ddaaaf`/`6f3e04e4`/`4ae8df00`): on a DRUM lane the FILL tab is ORDER=RUN/ALT/GAPS/SHUF/STUT · HITS · DRUMS (MAIN/2ND/3RD toggles) · 3RD note · LAND "+note", and the fill plays those drums (NORMAL(dyn)×SWELL, no ladder role). Engine proven off-device (golden 36 docs identical, alloc 0, FillDrumsRouterTests). Device-owed: BY EAR — GAPS/RUN/ALT/SHUFFLE/STUTTER each sound distinct and musical; a fill drum is at NORMAL velocity (quieter than an accented main) and SWELL ramps it; LAND lands MAIN+THIRD on the downbeat; §2.7 the lane's own 2nd drum goes quiet inside a fill and returns after. LAYOUT — the five ORDER text segments (SHUF/STUT abbreviated) are legible; the three DRUMS toggles read as on/off AND show the right note names (MAIN=drum, 2ND=swap, 3RD=fill-only); the 3RD note field (shared with the MODE editor) isn't cramped in the 36 pt row at both references + the iPad mini; the LAND "+C#2" label fits; the roll row's three drum rows (THIRD/SECOND/MAIN) with hairlines read clearly and a note sits in its row. KNOWN: the LAND third rides the main's velocity not a flat ACCENT; GAPS wants HITS ALL; the roll's plain span shows only MAIN (normal 2nd-drum not mirrored); a flam scheduled just before a region can leak in.

- DRUM TEMPLATES v2 + DRUM TEMPLATE ON HARMONY (2026-12-04): the three new templates (IELECTRIBE in the iOS list; GADGET GLADSTONE/TOKYO only in a DEBUG build) appear + choosing one assigns its notes. On the HARMONY page: with ≥1 MELODIC lane a DRUMS strip reads correctly below PICK/MIDI (band shifted up, not clipped) with the template button + note tiles; with every lane DRUM the page hides key/scale/CHORDS/PICK/MIDI, titles itself with the template, shows the note tiles (8/row) + the inline picker (ALL NOTES | GENERAL MIDI, IOS/HARDWARE grids, white selected), and switching one lane back to MELODIC restores everything. Choosing a template filters the DRUM card / second drum / FILL 3RD / MIX tile to its notes ascending; an off-template note reads dashed + dimmed and the first drag snaps by direction (37↑38 / 37↓36 on IELECTRIBE); "GENERAL MIDI" (never "GM") is legible in the kit picker, the header and the page; the all-drum header shows the template name (dim for ALL NOTES). KNOWN GAPS (not built): the MIXED header template segment, the kit-editor keyboard off-template look, fuller VoiceOver.
- DRUM PITCH READOUTS (ferry 2026-12-04, slices `705f9d0d` + slice 2): a drum lane now shows its drums' pitch numbers in two places. (1) PLAY BUTTONS — the PLAY DRUM / PLAY SWAP buttons show the drum's LIVE emitted pitch (from the roll feed, so post ALT-NOTE / SWAP / LAYER / VARIATION) in the same chip the RIFF/STACK buttons use, travel-coloured with the comet afterglow (the lane tint brightening on each strike via the STRIKE PULSE feed). Confirm on device: the number is LEGIBLE at the dim idle floor (brightness is in the fill, not opacity — if the dark ink is hard to read at the floor, raise the floor from 0.55 or lighten the ink); it brightens in time with each hit and decays; respects the device PULSE level (off/subtle/full) and Reduce Motion; a stopped / solo-silenced / VARIATION-dropped part falls back to the word DRUM / SWAP / LAYER; MELODIC lanes' RIFF/STACK chips are unchanged. (2) LANE FOOT — the bottom row now shows BOTH drums' numbers: the second-drum number on its swap-target cells (as before) and the MAIN drum number on every other sounding main-hit cell, same 7 pt chip + white flash. Confirm: both numbers read clearly and flash live with the playhead; a SWAP-replaced / LAYER-doubled / vacated cell shows the swap number only (never two in one cell); an ALT NOTE override changes the shown number on ALT steps (DRUM=altRiff, SWAP=altNotes). KNOWN: the foot number is the per-step PATTERN value (ALT-aware), not the instantaneous roll pitch (that's the play-button box); the main drum number is not yet in the VoiceOver phrase (the role glyph + swap are); FILL's extra in-region firings and PING-PONG's two legs share one lapStartTick (the same approximation the ALT outline carries).
- DRUM RIFF (ferry 2026-12-05, feature/drum-riff — NOT on main until Paul tests): on a DRUM lane the RIFF tab is the host-clock dynamics editor (tile IN/OUT, velocity-bar walk with the range shown, EVERY + cycle readout, DRUM + SWAP/LAYER range wells, LEN beside A–D). Engine proven off-device (golden + golden-keep IDENTICAL, alloc 0/65 Release, DrumRiffTests/DrumEngineTests green). Device-owed, BY EAR: the default (1/16, 3–6) sounds like an accent pattern, not random velocity, on a GM drum app; hats on 1/16 and a kick on BAR reading the same riff sound related; narrowing a range makes accents shallower and MIN above MAX flips them; turning a lane OUT puts it back to exactly how it played before; INTENSITY/VARIATION do nothing while IN. BY FINGER: the range wells are easy to set (the nearer-of-lo/hi pick, dragging past to flip, double-tap → 3–6); the EVERY segments and the tile IN/OUT read and hit at both references + the iPad mini; "1/16", "8 BARS" and "LAYER" never truncate. TIMING: rung changes land exactly on their column boundaries at 90 and 140 BPM, in AUM and standalone. KNOWN/approximations: the DISPLAY (tile / walk / strip chips) anchors the clock at song position 0 and assumes 4/4 for the BAR unit — the ENGINE re-anchors at the latest ALL reset and uses the host meter, so a brief post-ALL-reset or odd-meter display lag is expected (engine is exact); the riff-grid arrows and the STACK-grid arrow stay inert on a drum lane (no moving current-column there), as before; MELODIC lanes' RIFF tab is unchanged.
- DRUM POOL AMENDMENT 1 (ferry 2026-12-06, feature/drum-riff — NOT on main): fixes four recorded faults, all display-only (golden/alloc untouched — no engine change). Device-owed: (§1) a DRUM lane's STACK grid + RANKS row light ONLY its lit pool ranks (from drumPoolLit) and take the sounding ring ONLY for the SECOND drum, on the pool rank it played (keyed by the note's pitch, not the ladder rung) — a no-second-drum lane's column stays static while the pool is edited; lane 2 (LAYER) lights the rank actually playing, not the main-drum rungs. KNOWN: two lit ranks sharing one pool note both light (pitch can't disambiguate; default pools are unique). (§2) the OUT row fits every card with nothing clipped — no "OUT" label, DRUM+4 leading / STACK+4 trailing; the tokens are ~27.8/28.6 pt at the references (below the ferry's 32 target on a ~360 card — confirm the discs/letters are still legible + tappable at the iPad mini). (§3) the strip's bottom row shows only second-drum chips ("+56"/"56"), where they sound; the main drum's note is gone from the bottom row. (§4) grid drum cells show the note name after the number and a lane-colour (35%) unlit border.

## DRUM RIFF AMENDMENT 1 (2026-12-06; branch feature/drum-riff, not on main)
- SHIFT on a 1/16 hat lane audibly moves its accents off the beat while the kick (another lane) stays put.
- The four range steppers (DRUM LOW/HIGH, SWAP/LAYER LOW/HIGH) are quicker and clearer to set than the two wells were, and reading LEN · SHIFT · FLIP is legible at both references + on every iPad.

## DRUM LANE HEADER = MAIN DRUM PITCH (2026-12-06; branch fix/drum-lane-header-pitch; display-only)
- Paul: on a DRUM lane's strip the header + foot should both show the drum PITCH NUMBER; the header was showing the riff RANK (the rung 1–8). On a riff-IN drum lane the rung only scales VELOCITY (the velocity-only riff) and the main drum has ONE pitch, so the rung on the header read as a misleading "pitch". Fix (`drawDrumLaneStrip`, LaneStripBandPainter): the top chip now draws the MAIN drum's pitch (`drumChip`, ALT-aware — the same number the foot shows for the SECOND drum); the rung still gates which cells carry a chip. This restores the main-drum readout that DRUM POOL AMD 1 §3 removed from the foot.
- Device-owed (no macOS reach / no simulator this session): the header number reads as a drum PITCH matching what sounds (and the foot's second-drum number), not a 1–8 rank; a 2-digit pitch (e.g. "46") sits centred in the chip with no clipping at both references + the iPad mini, and a rare 3-digit pitch (≥100) widens the chip without overrunning its neighbours on a dense 16-step strip; the sounding white-flash + dim (PLAY DRUM off ⇒ 42 %) still read; riff-OUT lanes still show the role glyph (unchanged).
## DRUM KIT (2026-12-06; branch feature/drum-kit, not on main)
- Setting a kit on lane 1 and hearing lanes 2–4 follow is obvious, not surprising, in AUM.
- The compact kit selectors (≈54 × 48) are easy to scrub and step at real size; ‹ › (14 wide) are hittable.
- The TEMPLATE and KIT drop-downs are quick to use with a finger; the template list (≈50 rows) is easy to scan.
- HARMONY reads cleanly without its drum section; the header button is the right width with no template segment.
## HEADER MODE (2026-12-06; branch feature/drum-header-mode, not on main)
- The header MELODIC | DRUM switch (96 × 24, 9 pt) reads clearly and is easy to hit; "MELODIC" isn't squeezed by its minimum scale.
- Switching to DRUM and back in AUM sounds right on all four lanes with no stuck notes, and is ONE undo step.
- VELOCITY / KIT read well in the page strip and the grid header (VELOCITY is the longest strip label) on every iPad.
- The DRUM card without its MODE row and the melodic POOL card with the reclaimed height look balanced.
- 2026-12-07 DEBUG RENDER-STACK FIX: Debug device build plays in AUM in DRUM and MELODIC sessions without the render-thread stack crash (Paul to confirm).
- 2026-12-07 MISSES INNER/OUTER count fix: on a 16-step lane (e.g. 4 of 16), MISSES + OUTER only, pattern 2 of 3 — the tail's three rests play second drum, rest, second drum every bar (was irregular); the OF ring on the strip steps once per OUTER rest only.
- 2026-12-07 DRUM KIT TAB: the DRUM and KIT sections read as two different things at a glance; the dimmed off-template notes are noticed without looking broken; MELODIC | DRUM (now after undo/redo, 124 × 24, 9 pt labels) is found and hit easily in AUM and standalone; card type at k ≈ 0.53 (9 pt floor) is legible on every iPad.
- 2026-12-07 DRUM velocity defaults: a fresh DRUM session (riff never edited) shows the VELOCITY grid as 8 7 6 5 8 7 6 5 and plays loud→soft per beat (127 · 111 · 95 · 79); DRUM and SWAP ranges read 1–8; switching to MELODIC shows the ascending riff again; editing one cell in DRUM keeps the other seven.
- 2026-12-08 DRUM VELOCITY TAB (§8, branch `feature/drum-riff`): the 32-tall LEVEL/ACCENT sliders are quick and accurate with a finger anywhere on the row, including pushing and double-tap reset (one undo step).
- 2026-12-08 DRUM VELOCITY TAB: the live strips (DRUM, KIT) read clearly while playing at 90 and 140 BPM, and show the velocity actually sent (MIX VEL 64 halves them).
- 2026-12-08 DRUM VELOCITY TAB: a KIT walk on 1/4 backward under a DRUM walk on 1/16 sounds related, not random.
- 2026-12-08 DRUM VELOCITY TAB (review fixes): a drag interrupted by a second finger or a host hiding the plugin, then a new drag on the same slider, makes its own undo step; the DRUM/KIT name over its note fits the strip row without touching LEVEL.
- 2026-12-08 DRUM VELOCITY TAB: the riff tiles' playing cells (and the riff panel's DRUM-lane arrow) are easy to follow and match what's heard, including after an ALL reset and in 3/4.
- 2026-12-08 DRUM DEFAULT OUTPUT A: in a DRUM session all four lanes' DRUM and KIT parts sound on output A (and ALL) out of the box; switching to MELODIC puts them back on A–D.
- 2026-12-08 VELOCITY GRID: RIFF and VELOCITY are told apart at a glance on the panel (and, after step 6, on the tabs); the white-bar grid reads as dynamics, not pitch.
- 2026-12-08 VELOCITY GRID: the eight footer bars (3 tall, gaps 1.7/3.4 — shrunk from the canvas's 5/2/4) read as four lanes of two walks at real size.
- 2026-12-08 VELOCITY GRID: painting the velocity grid with a finger (touch sets, drag paints across columns) is quick and accurate; one undo undoes the whole stroke.
- 2026-12-08 VELOCITY GRID: a DRUM session sounds on the default grid 8 3 5 3 7 3 5 3 (was the riff 8 7 6 5 …) and an old DRUM session keeps its walk's direction/LEN/SHIFT/STRIDE/FLIP after reload; the VELOCITY buttons' tile playhead follows each walk.
- 2026-12-08 DRUM POOL HOLD: holding a POOL cell (DRUM or 1-8) while playing sounds that pitch on every hit of the lane, on that part's outputs, and stops clean on lift; the KIT grid no longer previews on touch.
- 2026-12-08 VELOCITY GRID: a melody with its velocity walk at a different LEN and EVERY sounds musical, not random; a fresh MELODIC session sounds exactly as before (walks at 127/127).
- 2026-12-08 VELOCITY GRID: the MELODIC VELOCITY tab (ninth strip tab) — its RIFF / STACK blocks show the last note sent ("64 E4") and its velocity while playing; LEVEL/ACCENT drags change the riff/stack dynamics; VELOCITY's label is legible (not "VELOC…") on a 1024×768 iPad and the DEBUG build.
- 2026-12-09 POOL OUTPUTS: the MELODIC POOL tab's RIFF and STACK rows read as the riff's and the stack's at a glance, in AUM and standalone.
- 2026-12-09 POOL OUTPUTS: the POOL tab's A–D tokens (28 pt) and OCT boxes (30 × 44) are easy to hit at real size.
- 2026-12-09 VELOCITY TAB V2: the vertical LEVEL / ACCENT sliders are quick and accurate with a finger, including pushing and double-tap (the value column takes the touch too).
- 2026-12-09 VELOCITY TAB V2: swapping a column to its controls and back (its grid button) feels obvious, and the other column never moves.
- 2026-12-09 VELOCITY TAB V2: STEP on a triplet lane and HIT on a sparse kit both sound musical and distinct from the time rates.
- 2026-12-09 VELOCITY TAB V2: the grid buttons read as buttons with no label; the 20-tall rate segments and 23-tall direction buttons are hittable.
- 2026-12-09 GATE TAB: short DRUM hits now sound on a GM drum app and a sampler in gate mode at 1/32 and 140 BPM (MIN NOTE 10 ms floor; raise it on the settings CLOCK tab if a sampler still drops them).
- 2026-12-09 GATE TAB: NEXT on a single lit hit sustains a melodic note for the whole pass and releases cleanly at the next hit (and at stop, solo, mute and a lane-mode change).
- 2026-12-09 GATE TAB: the panel's GATE and VEL halves (VEL · GATE tab) are told apart at a glance and both feel tappable at real size.
- 2026-12-09 GATE TAB: a gate walk drifting against the velocity walk sounds like phrasing, not randomness.
- 2026-12-09 RELEASE TABS (every build since 2026-12-24): the strip reads POOL · EUCLID · RIFF · STACK · VELOCITY · GATE · RESETS · FILL · ALT (MELODIC) and POOL · EUCLID · KIT · VELOCITY · GATE · RESETS · FILL (DRUM); switching to DRUM while on ALT lands on POOL.
- 2026-12-09 STRIP OUTPUT: on a DRUM lane, DRUM (bar + top chip), KIT (dotted ring + bottom chip), BOTH and NEITHER read apart at a glance; a kit on misses reads as sounding but not selected; the dotted ring survives slim cells; the white flash reads as transitory; the trail (last pass) is not confusing after an edit or a stop.
- 2026-12-10 VEL · GATE panel touch fix: the drag now reads panel space (named coordinate space); check on iPad that a touch sets the cell under the finger in both halves, top row and left column included.
- 2026-12-10 MASTER FOLLOWS LANE: with the header DRUM / KIT / RIFF / STACK master off, a lane's play button for that part turns the master back on (DRUM session: DRUM / KIT; MELODIC: RIFF / STACK) — check each on iPad.
- 2026-12-10 STRIP OUTPUT review fixes: on a DRUM lane with RATCH 3 strikes, each ratcheted hit shows 2 dots (DRUM filled / KIT hollow) at any tempo and swing; NUDGE +10 ms adds no dot; an OFFSET 0.6 LAYER hit keeps bar + ring in one cell; Stop clears the marks; no blink as the playhead passes a mark.
- 2026-12-10 VEL/GATE DEFAULTS: the VELOCITY tab reads MIN / MAX (fits at the 9 pt floor); a fresh DRUM session plays every hit at 127; both grids open on the top row; the walk controls show STEP.
- 2026-12-10 STRIP ACCURACY: (a) DRUM lane, hits on steps 1·3·5·7, KIT LAYER: step 1 shows the DRUM pitch chip + its KIT chip every pass and the last step (a rest) shows no KIT ring (the 1045ea17 build filed step 1's strikes onto steps 7/8 — fixed on main by 56715fc4); (b) MELODIC lane, a dense pattern on BKW and on PING-PONG: each riff ring / stack chip sits in the box the playhead is on as it sounds, and a pass's first note rings step 1, not the last step.
- 2026-12-10 ONE WALK OPEN: on VELOCITY and GATE, opening a walk (tap a grid button) closes any other open walk on any lane; tapping the open one closes it; leaving the tab and coming back shows every lane on its levels, no walk open.
- 2026-12-10 MUTE ROLL DRUMS: in a DRUM session, each MUTE row's upcoming (dim) notes sit on the same pitch lines the played notes then land on — the DRUM note on every hit, the KIT drums hollow where KIT COUNT picks (incl. MISSES on rests, SWAP replacing the main); no long dim lines running to the row's end; the row's pitch range no longer jumps when notes go from upcoming to played.
- 2026-12-10 RANGE DRAG: on VELOCITY and GATE, drag the band between the thumbs — both values move together and stop at the top/bottom; the thumb grab (11 pt) still feels right on the smallest iPad; the grid buttons' tile reads as the 8 × 4 grid (wider) and fits the button.
- 2026-12-10 DRUM HOLD AND KIT TRIM: choosing a kit drum by holding its selector in the groove is quicker than auditioning it stopped — on a GM drum app and one hardware machine.
- 2026-12-10 DRUM HOLD AND KIT TRIM: a crash at +20 and a rim at −20 in one kit sit right without touching the host mixer.
- 2026-12-10 DRUM HOLD AND KIT TRIM: no hung notes on a sampler in gate mode while scrubbing held selectors (main and kit), including at lift.
- 2026-12-10 DRUM HOLD AND KIT TRIM: NOTE | VEL reads at the 9 pt floor on the reference iPads; the trim scrub (12 pt per step) and double-tap feel right; the held kit cell's lane-colour border is visible while playing.
- 2026-12-11 VEL/GATE LAST: the grid header reads RIFF · STACK · VEL/GATE (KIT · VEL/GATE in DRUM); "VEL/GATE" fits its segment at 9 pt; VEL grid on top, GATE below, and a touch on each half edits that half.
- 2026-12-11 HEADER FULL NAMES: in AUM landscape the header shows "F LYDIAN" in full, the playing chord (grid 1 / 2) and the MIDI lamp, on one row; portrait shows the key, chord and next chord uncut ("Fmaj7", "C♯m9♭5"); the header doesn't jump while playing.
- 2026-12-11 GATE FULL RANGE: a fresh session plays legato on every lane (melodic: notes join; drum lanes: a gate-mode sampler holds each hit to the next); the GATE tab opens SHORT at 1/64T and LONG at NEXT; double-tap returns them there; lowering LONG or the grid shortens notes as expected.
- 2026-12-11 KIT CARD AND RANK ROLES (by ear): on a DRUM lane with a PASSES pattern, closed hat REPEAT ×3 then open hat ONCE sounds like a drummer, not a sequencer stepping.
- 2026-12-11 KIT CARD AND RANK ROLES: PEDAL on a low tom under ORDER UP and under SHUFFLE (the pedal opens each pass under UP; SHUFFLE reseeds each pass).
- 2026-12-11 KIT CARD AND RANK ROLES: the REPEAT ×2 / ×3 / ×4 bar shapes (18 % / 12 % / 9 % bars, 1.5 pt apart) are told apart at a glance on every grey, rank 1's included.
- 2026-12-11 KIT CARD AND RANK ROLES: in the RANKS pop-up, tapping REPEAT ×2 → ×3 → ×4 then the tap that turns the rank off doesn't turn ranks off by accident (each tap is one undo step).
- 2026-12-11 KIT CARD AND RANK ROLES: the PICK box's two numbers ("5 / 7") are easy to grab separately on glass (the touch split is at the slash).
- RANKS BUTTON (2026-12-11): the "RANKS ›" outlined chip on the NOTES tab (melodic) and the KIT tab (drum) opens the RANKS pop-up with one tap; chip legible and inside its label column at both references.
- KIT GRID STARTS KIT (2026-12-11): on a DRUM lane with PLAY KIT off, tapping a kit-grid cell (and a RANKS tile / pop-up cell) lights PLAY KIT and the kit drum sounds on the next second-drum hit; one undo removes both.
- 2026-12-11 KIT HOLD EVERY HIT: holding a KIT card selector (main or kit) while running plays that note on every hit of the lane and silences everything else; the kit selectors flash in the lane colour when their note sounds, and the flash is easy to follow at fast tempos.
- 2026-12-11 KIT HOLD EVERY STEP: on a lane with rests, holding a KIT card selector while running strikes the held drum on every step (rests included), and the selectors flash on each.
- RESETS IN DRUM MODE (2026-12-11): DRUM session, hat ×3 + open hat on the KIT, 7-step pattern, RESET KIT every 2 bars — by ear the phrase restarts on the bar while the pattern keeps rolling; RESET RHYTHM every bar — the pattern restarts, the phrase runs on.
- RESETS IN DRUM MODE (2026-12-11): DRUM ↔ MELODIC header switch — each mode keeps its own resets (set different ones in each, switch twice, both survive); a pre-ferry drum session opens with its resets unchanged (a RIFF one shows as BAR).
- RESETS IN DRUM MODE (2026-12-11): RESETS tab on a DRUM lane reads RESET LANE · RESET RHYTHM · RESET KIT; RHYTHM shows PASS · BAR only; the tile's KIT row draws kit passes (cut ones marked) with "N OF M" kit notes.
- RESETS IN DRUM MODE (2026-12-11): VELOCITY/GATE tabs on a DRUM lane with RESET RHYTHM set — the DRUM row's playing cell restarts with the pattern, the KIT row's with RESET KIT; tiles/footers track the sound.
- ONE MUTED RULE (2026-12-12): clear ONE MUTE cell on output A — MIX emitter A, RATCH disc A and every A routing circle stay live (no dashes) and A flares only while a note leaves; clear all 16 — all go dashed together (MUTE, MIX, RATCH, CC, lane cards). Tap MIX emitter A on a partial pattern → fully muted; tap again → fully sounding; undo restores the pattern.
- FILL POOL (2026-12-12): RUN, GAPS and ALT over the default toms (50 48 45 41, PLAY KIT on) sound like a drummer's fills on a General MIDI drum app at 90 and 140 BPM, swing on and off.
- FILL POOL (2026-12-12): a pool split across two machines (kit toms on one output, a DRUM-side crash on another) lands on the downbeat with no flam, over MIDI to hardware.
- FILL POOL (2026-12-12): the slot tiles and LAND are easy to hit at real size, and their numbers read at a glance (9.5 pt / 8.5 pt numbers; the lit lane20 look beside ORDER's white selection).
- FILL POOL (2026-12-12): the pop-up's selectors are comfortable to step and drag on glass (16 pt per note; double-tap resets; a held chevron repeats); the audition sounds on both outputs, as built.
- FILL POOL (2026-12-12): six-row bar cells read clearly at 16 bars (notes about 3.3 pt tall in 8.2 pt rows at the reference).
- FILL POOL (2026-12-12, KIT OFF): with PLAY KIT off a fresh DRUM lane's fill plays its own drum on every fill slot (a one-drum fill with SWELL / ROLL / HITS) and turns into the pool's toms when PLAY KIT goes on — check it sounds like a fill, not a stuck drum, and that LAND with a rest on the downbeat lands on the crash alone.
- FILL POOL (2026-12-12): on a tall card (13-inch, Compact) the pop-up's five rows sit in the top 226 pt of the body with the rest empty — check it looks right, or say how the rows should grow.
- KIT GRID PLAY (2026-12-12): tapping drums in on the KIT grid at MAX 3 and MAX 1 on a running groove feels like playing, not editing (the oldest drops on the tap; tapping a lit cell only turns it off).
- KIT GRID PLAY (2026-12-12): the faded next-to-drop cell (lit fill/border at 55 %) reads as "leaving next" on every lane colour, without looking unlit — KIT grid and RANKS tiles.
- KIT GRID PLAY (2026-12-12): the matching outline (1.5 pt white at 45 %) is visible but clearly quieter than the sounding look, on lit and unlit cells; only the rank that played lights.
- KIT GRID PLAY (2026-12-12): a closed hat in three ranks with an open hat in one, spread through the kit, sounds like a drummer under UP and SHUFFLE (each lit copy = one note per pass).
- USER GUIDE — DRUM MODE (2026-12-12): open the guide from the header's ? on an iPad (app and AUv3): the new pictures are simulator captures (11-inch iPad Air, Release) — check they match the device, read clearly at the sheet's width, and that the Drum mode section says what Paul means by "with or against".
- USER GUIDE — 1.1 (2026-12-23, first in the build after 1.1.0 (18)): open ? on an iPad (app and AUv3): the Scenes chapter reads well at the sheet's width, its links jump to the right place, and the new pictures (four tabs on the output panel, ABS | REL, OFF, the two fill rows, seven scenes) look like the device. Paul also to read the new text for wording.
- USER GUIDE — OUT and RATCH (2026-12-26): open ? on an iPad (app and AUv3): the OUT picture and its text match what the panel does, the two RATCH pictures in the drum chapter read at the sheet's width, and the reference's new RATCH entry says what each control does on the device. Paul also to read the new text for wording.
- DRUM CARD TWEAKS (2026-12-12): on the KIT tab's DRUM card, check on a real iPad that ALL NOTES is the first row of every lane's DRUM template list; that the DRUM OUT / KIT OUT tokens (now about 25–30 % bigger) are comfortable to tap and nothing below them is clipped; and that the main drum's number and name read well on one line, including the dashed off-template line under the number.
- BUG HUNT (2026-12-12, slices A + B): on a 60 Hz iPad (and an older one, iPadOS 15 if available) check the FILL tab, lane strip and riff arrows still animate smoothly (timelines now ask for 0.9 × the frame interval); a NOTES lane with GAP and long PLAY AS ROWS chains sounds as before after several minutes of play and after jumping the host's position; holding a POOL pop-up chevron then tapping another tab stops the repeat; the app autosaves after an edit and restores it on relaunch; the lock ring's flash still shows on LOCK.
- BUG HUNT (2026-12-12, slice C): FILL tab while playing — the playhead moves smoothly through the current bar's cell, the other cells and all controls respond to taps at once; change a lane's EUCLID hits or its KIT notes and return to FILL: the cells show the new notes; with the plugin window closed in AUM and reopened, the dice ring / random-mode border resume; with VoiceOver on, the MIX stack still speaks the playing ranks.
- BRAND — TILT ICON (2026-12-12): after installing a build with the new icon, check on a real iPad that the Tilt mark (four folded pockets) shows on the home screen, in Settings and Spotlight, AND as Fourfold's icon in AUM's plug-in list (the extension has its own 13-size set; iOS caches icons, so restart the iPad if the old rows-of-pills icon lingers). Judge whether the cyan and green pockets read clearly at home-screen and AUM sizes, and how the icon looks in iOS 26's Dark, Clear and Tinted modes (no Icon Composer file exists; the system treats the flat image itself).
- OPENING VIEW (2026-12-12): on a real iPad (app and AUv3 in AUM) check a new instance shows the POOL tab and the RIFF grid; that tapping DRUM shows POOL and the KIT grid whatever tab and grid were open, and tapping MELODIC shows POOL and the RIFF grid; that UNDO of a mode switch does the same; and that jumping to POOL on a switch is what Paul wants while PLAYING (the switch used to leave the open tab alone, and each mode used to come back on the grid it was left on).
- MAX SELECTOR (2026-12-12): on a real iPad, KIT tab of a DRUM session — check the eight MAX segments (1 … 7, ALL; about 22 pt wide) are easy to hit with a finger and that the lit one reads clearly; a new lane shows 3; tapping a lower number drops the oldest lit ranks at once (one UNDO restores them); the fourth rank lit under MAX 3 drops the oldest. Set a SHIFT in the ORDER pop-up and check the small "SHIFT n" tag under the ORDER label is readable and opens the pop-up. Open a session saved before this change with more than 3 kit ranks lit on a lane: its MAX should read ALL.
- FRESH DEFAULTS (2026-12-12): on a real iPad, a new Fourfold instance opens MELODIC with the grid on RIFF; switch it to DRUM and check each lane's KIT tab shows LAYER lit, the pattern at 3 of 7, and that the KIT grid is empty (no drum lit, kit silent) until a drum is tapped in, after which the layered kit sounds right on all four lanes.
- FILL POOL FOLLOWS THE KIT (2026-12-12): on a DRUM lane on a real iPad, the FILL tab's four POOL tiles show the kit's lowest four different notes; change a kit drum on the POOL tab and the tiles (and the fill you hear) follow; set one fill note by hand in the POOL pop-up, then change the kit again: all four fill notes stay; double-tap that note to reset it and the fill follows the kit again.
- FILL POOL HOLD (2026-12-12): playing, open a DRUM lane's POOL pop-up and hold a row's ‹ or › (or drag its value box): that row's note sounds on every step and every other lane and part goes quiet; it follows the note as it changes; on lift (and when the pop-up closes under the finger) the instrument comes straight back. Check a DRUM-side row leaves DRUM OUT and a KIT-side row leaves KIT OUT, and that a quick single tap on a chevron doesn't cause an audible dropout that bothers.
- TILT MARK IN THE HEADER (2026-12-12): on a real iPad (app and AUv3) look at the small mark left of FOURFOLD in the header — it is the Tilt mark now (four folded pockets, about 16 × 13 pt), not four squares. Check it reads as the same shape as the app icon at that size, that its dark cyan and green faces are not lost on the header's ground, and that it does not crowd the F of FOURFOLD (about 5 pt between them).
- KIT LIST ONE ROW + HIDDEN ROWS SHOWN (2026-12-12): on a DRUM lane's KIT card open the KIT drop-down — each template appears once (no "1–8" / "9–16"); choosing TR-909 loads 36 37 38 39 42 43 46 49 and each rank's selector still reaches the device's other notes (47, 50, 51). Open a session saved with a "9–16" kit: it plays the same notes and the drop-down reads CUSTOM. In a release / TestFlight build both drop-downs list AR-909, GADGET GLADSTONE, GADGET TOKYO and CIRCUIT. **Owed against the real apps / hardware:** Gadget Gladstone (36–45) and Tokyo (36–39) play the named drums; AR-909's eleven notes; the original Circuit's 67 / 69 / 71 / 82 sound at all (remove any that don't).
- KEEP UNREADABLE STATE (2026-12-13): the plug-in half is not reachable off-device (the simulator script only drives the standalone app). In AUM on a real iPad: there is no easy way to make an unreadable session by hand, so check the ordinary path did not move — save an AUM session with Fourfold edited, reopen it, the edits are there and NO "This session could not be opened" message appears; do the same in the standalone app (quit from the app switcher, relaunch). If a build is ever at hand that writes a document this one cannot read: open its AUM session here — the message appears once, the page shows the empty session, and saving the AUM session WITHOUT touching Fourfold then reopening it in the newer build brings the work back.
- CRASH-TRAP TRACE + HOST VALUE GUARD (2026-12-13): in a host (AUM, and Logic / GarageBand if to hand) — (1) move Key Root, Key Scale, a lane's Hits / Steps / Rate and an output's CC High from the HOST's parameter list and from a MIDI-mapped control: each lands as before (the guard only touches values that are not numbers or are out of range); (2) draw or record AUTOMATION for Key Root in a host that schedules it sample-accurately: nothing changes in the timing (a scheduled parameter event is ignored — it never reached the document before either); (3) use the HOST's own preset menu: save a user preset, select it, delete it, select a factory preset — no hang, no crash (this path has never been run on a device); (4) save the host session WHILE dragging a control in Fourfold several times — the open `fullState` race (pending-tasks) would show as a crash of the extension here. Standalone app: press PLAY, swipe the app away in the App Switcher while it plays, reopen — no crash report in Settings → Privacy → Analytics.
- PRESET NEW (2026-12-13): standalone app and AUv3 — open PRESETS: the FACTORY list starts with "NEW  empty session". Change some lanes (or load a factory preset), tap NEW: the page is the fresh session again (as after a first install), the browser closes, UNDO brings back what was there. Check the tempo and the settings page's MIDI choices are unchanged, and that in AUM the host's preset name no longer shows a preset after NEW.
- MUTE ROLL LIVE (2026-12-13): on a real iPad (app and AUv3), play a DRUM preset and open the MUTE tab — every hit gets the same short white flash as the playhead passes it (no white line hopping between hits); a note turns from dim to solid right at the playhead with no blink in between; at the end of the 16 cells the notes flip with the playhead. Do it on the oldest iPad to hand, with the screen recorder running: the page and the other animations stay as smooth as before (the roll now refreshes at 30 Hz while playing).
- SUSPEND LOCK FIX (2026-12-13): the AUv3 was killed by iPadOS (0xdead10cc) when suspended. Repro on the CURRENT TestFlight build first if you can: in AUM load Fourfold, press PLAY for a few seconds, STOP, then switch to another app (with AUM's own background audio not keeping it awake — stopped transport, no other audio), wait 5–10 minutes, go back to AUM: the plug-in has crashed (AUM shows it as crashed / reloading). With this fix: the same steps leave Fourfold alive with its state. Same for the standalone app: play, stop, background it for 10 minutes, return — no relaunch from scratch. Afterwards Organizer → Crashes should show no new 0xdead10cc reports for builds with this fix.
- HOST SAVE RACE (2026-12-14): in AUM, with Fourfold playing, save the AUM session several times WHILE dragging Fourfold controls (hits, a velocity walk) and while choosing presets from AUM's own preset menu; reopen the session — it opens with the last state and nothing crashed. Same in Logic / GarageBand if to hand (they save on a background thread too).
- [ ] DARK DEFAULT (2026-12-14): iPad in LIGHT mode (Settings ▸ Display), Fourfold in AUM — rename a preset (the alert + keyboard), long-press a kit note (context menu), share a reel: all dark. Same in the standalone app.
- [ ] STACK GROWTH FIX (2026-12-14): every lane tab and the RIFF tab's rows now build behind their own stack break — on the iPad, switch tabs on every lane in both modes, open the RIFF source picker (it fades in over the RIFF tab), and check nothing flickers or resets mid-gesture.
- LIGHT MODE PASS 1 (2026-12-13): settings (cog) → CLOCK → APPEARANCE → LIGHT, in the standalone app AND in AUM (each keeps its own setting). Check, in daylight beside AUM's dark chrome: (1) cards separate from the ground and white controls read as raised (the 1 pt lip); (2) the slate selected look is as quick to find as dark mode's light pill, and nothing is black; (3) the four lanes' hit cells look equally prominent — lane 2 no louder than the others; (4) lane 3's numbers read gold rather than brown, lane 4's green rather than olive; (5) neighbouring riff-map ranks are told apart and rank 8 cells separate from white controls; (6) the chance mini grid and the MUTE roll's notes are readable; (7) ink sounding marks read at tempo on rank-1 and rank-8 chips; (8) no frame-rate drop while playing in LIGHT (the lip is a shadow on about 56 controls — if it stutters, say where); (9) DARK looks exactly as it did before, on every tab; (10) SYSTEM follows the iPad's own appearance.
- [ ] RENDER→MAIN HAND-OFFS (2026-12-14): playing, the NOTE VIEW boxes, the riff position markers / cycle footers, the HARMONY MIDI IN strip and the POOL NOW notes all still move with the music (they now read fixed buffers).
- [ ] DARK DEFAULT RECONCILED (2026-12-14): in AUM and the app, APPEARANCE = DARK with the iPad in LIGHT mode — the rename alert, keyboard and share sheet are dark; APPEARANCE = LIGHT — they are light; SYSTEM — they follow the iPad.
- CHANCE LANE BAND (2026-12-15): on the KIT / STACK grid tap % — the four faint lane tiles must sit exactly over the four lane columns, inside the panel, not covering the rank-8 row; check in AUM, DRUM and MELODIC, landscape and portrait.
- KIT EUCLID DEFAULTS (2026-12-15): NEW session → DRUM → KIT tab: lane 1 reads 7 of 7 MISSES, lane 2 3 of 7 HITS; light a kit drum on lane 1 and confirm it sounds on every rest.
- NO NOTE AT THE TOUCH (2026-12-17, replaces FIRST TOUCH SOUNDS): running, touch and hold a kit selector (field, ‹, ›) and the main drum selector — nothing sounds at the touch; the held note plays on every step from the next one, including a step that comes right after the touch (no gap, no flam). Stopped, a ‹ › tap still sounds the new note once.
- RELEASE IS DARK ONLY (2026-12-16): on a RELEASE build (TestFlight, or Release from Xcode), with the iPad in LIGHT mode, in the app AND in AUM: settings (cog) has no APPEARANCE row; the page, the launch screen, the rename alert, keyboard and share sheet are all dark — also on an iPad where a Debug build was earlier set to LIGHT (the stored setting must be ignored).
- 13-INCH LAYOUT (2026-12-16): on a real 13-inch iPad, in the app AND full-screen in AUM, landscape and portrait: the page fills the screen, text is sharp, and dragging hits / offset on a lane strip, the riff grid and the sliders tracks the finger. Resize the AUM window slowly across the point where it starts to scale up (one visible jump in size is expected there).
- RATCH / ALT NUMBERS (2026-12-16): RATCH tab STEPS / HITS / OFFSET and ALT tab VEL / GATE — the bar sits under the number, not through it (11- and 13-inch).

- **41 PRESETS (2026-12-14):** PRESETS now lists 63 factory presets (the 22, then 28 melodic and 13 drum named by control family). None of the 41 has been heard. For each: load it, press Play, and check (1) it sounds finished enough to be worth keeping, (2) the control its name points at is the thing you hear (the recipe is the comment above its builder in `EuclideousPresetsExtended.swift`), (3) the tab it names shows the values lit. Drum presets: main drums leave on output A, kits on output B, General MIDI notes — check against a GM kit. Melodic presets with a bass lane put it on output C. Also: YOUR PRESETS now sits below 63 factory rows — say if the list needs sections or the user's presets first.

- SCENES CAPTURE TAB (2026-12-17, DEBUG build): bottom-right panel → SCENES. (1) Hold a slot: 0.6 s feels deliberate, the wash is visible on a dark AND on the lit slot, a tap never captures. (2) Playing, tap another slot on BAR: the ring blinks, the change is exactly on the bar, no gap, no doubled or cut note; then NOW. (3) RESTART and CARRY sound like their names for the LANES — NOW + RESTART mid-bar changes at once and stays in time with the host, also on a lane with a dotted rate (it starts on its first step after the line). The CHORDS go on from the chord number playing on every load and revert; between scenes whose chords move at different speeds, or by TIME in one and LOOP / RIFF in the other, does that sound right? (4) REVERT 1 and 4 bars: edits snap back on the line, never under a finger; the bar along the slot reads as a countdown. (5) Light mode. (6) A busy session in AUM, small buffer: no crackle at a landing; close the plug-in window just after tapping a slot — it still lands, and a saved session has it.
- SCENES AMENDMENT 3 (2026-12-18, DEBUG build): RESTART on, patterns of 2 and 4 bars, host playing a 4-bar phrase. Tap scenes in bars 2, 3 and 4 of the phrase, NOW and BAR: the pattern should sit on the phrase (bar 3 of it in bar 3), not start over at the tap. Does a fixed 4 bars feel right, or is a setting needed?
- DEMO MODE (2026-12-18): settings → CLOCK (MIDI IN until 2026-12-22) → TOUCH MARKS ON. (1) In AUM, record the screen (iOS screen recording): a tap, a lane drag, a ribbon scrub, a value-cell drag and a five-finger touch each show a ring (and a trail on a drag); a quick tap shows its lift. (2) Marks over a pop-up, the settings sheet, the HARMONY page and the CC page; the share sheet is not covered (expected). (3) Every control as with marks off: scene capture's 0.6 s hold, 6 pt drag starts, double-taps, multi-touch on the grids. (4) The same in the standalone app. (5) Dark and light (APPEARANCE): readable over an unlit area, a lit cell and the riff map; say if the outer hairline is too faint. (6) Ten minutes, five fingers moving, transport running: no dropped frames (Instruments: no per-frame allocation from the marks, apart from UIKit's coalesced-touch array), no change in sound. (7) RANDOM FIXED: load a session, three dice presses, record; load the same session again, three presses — the same three results. Two recordings from a stopped transport sound the same (with FREE too: the engine's chance was always position-derived). (8) TOUCH MARKS OFF: marks gone at once.
- SEQ FERRY 1 thumbnails (2026-12-18, DEBUG build): SCENES slots show a 2 × 2 of lanes, two rows each. Capture scenes with a riff only, riff + stack, a drum lane with and without its second drum, sparse and dense: are the marks readable, the right way round (top row from the left, bottom row from the right), and is the track too faint or too strong?
- SEQ FERRY 1 scheduling (2026-12-18, DEBUG build, in AUM): with the plug-in window CLOSED — (1) tap a scene with BAR, close the window before the line: it still lands; (2) REVERT on, change a scene field by host automation: it is taken back on the line; (3) reopen: the slot shows the right scene, not "edited", and undo steps back sensibly. Also with the window open: taps, NOW / BAR, REVERT and undo behave as before.
- SEQ FERRY 1 the sequence (2026-12-18, DEBUG build): capture 2–4 scenes, cog → scroll to SEQ TEST → BUILD. (1) Each slot plays 4 bars in slot order, then round again, changing exactly on the bar line. (2) Stop, move the host to mid-song, play: the right scene from the first note. (3) Seek or loop while playing: a note or two of the old scene may sound (~60 ms) — acceptable? (4) RESTART: every box opens on the same chord and the same lane positions; CARRY: both run on. (5) Tap a scene by hand inside a box: it lands on the next bar line and the next box takes over. (6) Window closed in AUM: the sequence keeps going. (7) Random / lock mode: it waits; Compact: it carries on.
- SEQ REVIEW FIXES (2026-12-18, DEBUG build): with SEQ TEST running — (1) tap another scene (BAR) right on or just before a box change: the box's scene should arrive on the line, never the tapped one first; (2) stop, tap a scene: it should stay until you press play, then the sequence takes over; (3) host stopped at the start, SEQ on, edit a lane, hold a key with KEEP PLAYING: the edit must stay; (4) tap a scene (BAR), stop before the line, play again: no surprise load a bar later.
- SEQ FERRY 2 the tab (2026-12-18, DEBUG build): bottom-right panel → SEQ. After SEQ TEST → BUILD: each box shows its number, a 4 × 4 slot map with one square lit, a small thumbnail, the bars and a chevron. Check it reads at arm's length, that "16" does not touch the thumbnail in landscape (1.3 pt clear by the numbers), the playing box's light fill and growing bar, the selected ring, the dashed outlines while choosing NEXT, and light mode.
- SEQ FERRY 2 the jump (2026-12-18, DEBUG build): SEQ running, tap a box, tap it again: its ring blinks and it starts exactly on the next bar line; the sequence goes on from there. Tap the blinking box again: cancelled. Stop while one waits: cancelled.
- SEQ FERRY 2 the picker (2026-12-18, DEBUG build, in AUM): select a box → scene button. (1) Tap a scene: it plays (NOW or BAR as set) and the lane cards show it; tap another; tap the scene button again: what you had comes back on the next bar line (at once when stopped), edits and all. (2) Tap a scene twice: the box takes it. With SEQ off the old scene then comes back — check that is not surprising. (3) With SEQ running: no box change while previewing; on leaving, the sequence's box arrives on the next bar line. (4) Save the AUM session DURING a preview, reload: no trace of the preview. (5) Close the plug-in window during a preview: the old scene comes back. (6) Undo and redo are dim while the picker is open.
- SEQ FERRY 2 VoiceOver (2026-12-18, DEBUG build): with VoiceOver on, the SEQ tab's boxes read "Step n, scene s, b bars, then step t" with playing / selected / jump waiting; the rotor offers "Jump here" while SEQ runs; the run button reads "Sequence, on/off"; the picker's slots add "previewing".
- RANGE DRAG AT THE ENDS (2026-12-18): VELOCITY and GATE tabs. (1) MIN 1 · MAX 127 (GATE: SHORT to the bottom, LONG to the top): a tap anywhere on either track moves that slider at once. (2) MIN 1 · MAX ~90: drag down from inside the band on MAX — MAX comes down, MIN stays; drag up — the whole range moves. (3) A floating range: a tap inside the band moves that thumb when you lift; a drag moves the range as before. (4) Nothing feels late or sticky.
- SEQ REVIEW 2 (2026-12-19, DEBUG build, in AUM at 1024 and 2048 buffers): SEQ TEST running — each box change is ONE clean switch on the bar line (it could flick new → old → new just after the downbeat); the same for a jump. Then: press run with no boxes, pick a scene for box 1 and back out: what you had comes back. Preview a scene, load a preset from the browser: undo returns exactly what was there before the preview.
- SOUND FOLLOWS THE DOCUMENT (2026-12-19, in AUM): (1) save a session whose four lanes all play and differ from a new session's; quit AUM, reopen, load it, press play and do NOT open the Fourfold window: every lane plays as saved from the first bar; opening the window changes nothing you can hear. (2) With the window closed, pick a factory preset from AUM's own preset menu: the sound changes at once. (3) With the window closed, map an AUM control to a lane's Play (or Hits) and move it: you hear it at once. (4) Save a session with one part soloed, reload, window closed: only that part plays. (5) Add a new Fourfold, hold a chord, press play, window never opened: lanes A and B play the starting session. (6, review) Lock a lane, close the window, and move an AUM control mapped to that lane's Hits several times over a few bars: every move is heard until the lane's next lock line, then the lane is back at its locked rhythm — not only the first move. (7, review) The same with the window OPEN: the page shows each move and the snap back; the lane never sticks on the locked rhythm while the page shows the moved value. (8, review) Open the window, close it, reload a session saved with a different solo, press play without opening: the reloaded session's solo is what plays.
- (SEQ v2 slice 3, 2026-12-20) The SEQ tab for playing on the iPad: the now tile's bars-left figure and lane quarters read at arm's length; the pads' 4 × 4 slot maps tell rows apart (41 pt wide in landscape); the waiting ring's blink on a pad and on the next tile; BAR | END by ear (END lands at the row's end; with HOLD on, at the end of the pass); HOLD holds and releases cleanly; skip; a tap on the playing pad restarts it.
- (SEQ v2 slice 3) REC on the SCENES tab: the 44 × 30 button is comfortable to hit and hard to hit by accident; arming over an unedited scene restarts it on the next bar line (lanes and chords, under RESTART) — does that sound right?; a take plays back as it was played, row lengths included; ending a take on REC, on stop and by entering random or lock mode; arming with uncaptured edits waits for the first tap and keeps the edits; undo after a take restores the old sequence; a take with the window closed (AUM), ended by stopping the host.
- (SEQ v2 slice 3) Light mode: the SEQ tab's tiles, quarters and pads, and the red of REC, its rings and the tab's dot.
- (SEQ v2 slice 3) VoiceOver by ear: the now and next tiles, the pads ("Jump to row n"), REC ("Record scene changes", on / off / full).
- (SEQ v2 slice 4, 2026-12-20) The editor on the iPad: rows, the ribbon and the row line read and hit well (landscape and portrait); minus and plus repeat at a usable speed when held; the 2 pt ring on the selected row is clear on the playing (light) row; NEXT's dashed outlines; building a run of rows by double-tapping scenes (the selection moving on) feels right; play from here by ear; insert and remove under a playing sequence by ear.
- (SEQ v2 slice 4) The picker on the iPad: the "ROW 5" bar is unmistakable; the pulse of the previewed slot (and the ring under Reduce Motion); a long press during a preview does nothing; the cross puts the scene back on the next bar line.
- (SEQ v2 slice 4) Light mode and VoiceOver by ear for the editor and the picker bar.
- (SEQ v2, REC opens the editor, 2026-12-20) On the iPad: tapping REC (SCENES tab, or the empty SEQ tab) shows the editor over the lanes in the same tap, and the take's rows fill there as scenes are tapped; the lane cards are covered while recording — is that what is wanted, or should the back arrow be used more than expected?
- (SEQ v2 review fixes, 2026-12-20) On the iPad: the editor's row line with no row selected reads as dimmed, not gone (38%); a second tap on a previewed slot as the bar line passes still sets the row; REC is dimmed for the rest of the bar after the picker's cross; a long press on a slot in that bar captures nothing; hold minus, lift off the screen edge or take a system gesture — the bars stop; ÷2 on the playing row with HOLD on restarts the same row on the next bar line; a take ended by stopping AUM leaves the scene on screen where it was.
- (FILL crashes fixed, 2026-12-20) In a host with a count-in (Logic, Cubasis): a lane with FILL on, every bar lit, ORDER SHUFFLE — record or play from a count-in: no dropout, no crash. In AUM: a lane with FILL on, RUSH on, SPEED ×½, LENGTH ¼ on a 1/8 lane, several bars lit: it plays through the fill bars with no dropout. (Both crashed the render thread in the simulator before the fix; never tried on a device.)
- (FILL TWO §8, 2026-12-20) On the iPad, FILL tab: (1) cells 29 tall are easy to hit in both rows at LOOP 16 (about 14 wide), and the number strip between them does not cause mis-taps. (2) (replaced by AMENDMENT 1's lines below: the labels are now full-width tabs.) (3) The half-height rolls still show a fill's shape: a RANKS climb, BUILD and RUSH read at 8 and 16 bars. (4) DRUM lanes: six rows of 4 pt each read clearly, or need another treatment. (5) The waiting cell (dimmer border, fainter notes) reads as "next time", not as off or as an error. (6) Alternating fills on one bar sound intended at 90 and 140 BPM. (7) Light mode: the two rows, the strip and the labels. (8) VoiceOver by ear: "Fill 1, bar 4, on", value "waiting"; "Edit fill 2"; "Fill 2 speed, times four".
- (SEQ MODE, 2026-12-20) On the iPad, landscape and portrait, dark and light: the editor reads well — the row list (digits, slot map, thumbnail, length), the selected band joined to the inspector, the playing edge and its 2 pt progress line; the list scrolls freely and its bottom fades; a row tapped in the ribbon comes fully into view.
- (SEQ MODE) The inspector: a PLAY button's four looks (on with its lamp and density bar; off, dashed with a hollow lamp; nothing to play, faint with no lamp; held by the header at 40%); the tokens at 36 with the dot under the scene's own output; every target takes a finger.
- (SEQ MODE) By ear: a row that switches a lane's part off or routes it elsewhere does so exactly on the row's first beat; a tap on the PLAYING row's PLAY or token is heard at once and the lane card's own button follows; the next row plays its scene's own values.
- (SEQ MODE) By ear: capture during a row with overrides — the captured scene keeps its own value for a switch the row set, and what sounds does not change.
- (FILL TWO · AMENDMENT 1 §8, 2026-12-20) The tabs 1 and 2 (52 × 29) are comfortable to hit and read at a glance as the switch for the controls below.
- (FILL TWO · AMENDMENT 1 §8, as changed 2026-12-21) The edited row's OUTLINE (1.5 pt, the selected pill's colour at 90 %, no wash) is visible without fighting lit bars' lane-colour borders, in dark and light mode; in LIGHT mode the lane-colour mark on the dark selected tab is low in contrast (simulator only).
- (FILL TWO, 2026-12-21) The row that is not edited is at half strength: (1) it is enough to tell the rows apart at a glance — on unlit cells in dark mode the step is small; (2) it does not read as "muted" (that fill still plays); (3) its predicted notes still read; (4) while playing, a dimmed row's cell coming up to full strength as its fill sounds reads as "playing", not as a flicker.
- (FILL TWO · AMENDMENT 1 §8) Bar taps switching the edited fill feel natural when removing a bar from the other fill.
- (FILL TWO · AMENDMENT 1 §8) FILL above LOOP is easy to find and hit at 33.5 tall; "LOOP" at 5 pt and "FILL" at 7 pt read.
- (FILL TWO · AMENDMENT 1 §5) VoiceOver by ear, FILL tab: the order is tab 1, row 1's bars, tab 2, row 2's bars, FILL, LOOP, then the controls; activating a bar moves "selected" to its row's tab with no extra announcement.
- (SEQ MODE) The SCENES grid in the riff panel's place: tiles with no numbers are told apart; the active edge, the selected row's ring, the preview's pulse, the red rings of a take, and the panel's ring while a row is selected.
- (SEQ MODE) The SEQ tab: the round run and REC buttons, HOLD's width (45.7 at the reference), the now tile counting up ("BAR 3 / 12"), the next tile, the pads' digits; EDIT's selected look while the editor is open.
- (SEQ MODE) A take played from the SCENES tab with the editor closed: the SEQ label's red dot and the slots' red rings show throughout, and REC on the SEQ tab ends it.
- (SEQ MODE) 13-inch iPad in portrait: the list shows almost exactly ten rows, so it may not read as scrolling.
- (SEQ MODE) VoiceOver by ear: rows ("Row 7", "scene 5, 8 bars, then row 8"), the inspector, the PLAY buttons and tokens, the grid; and whether the lane cards under the editor are a nuisance.
- (SEQ MODE, FROM, 2026-12-20) By ear: a row that takes a lane FROM another scene plays that lane's rhythm, stack and octaves over the row's own riff, key and chords, from the row's first beat; a DRUM lane taken into a MELODIC scene (and the other way round) sounds right; the full version is to be judged against this.
- (SEQ MODE, FROM) On the iPad: the FROM button reads (the slot map, the selected look when set, the ring and pulse while choosing); the grid's bar with the lane's mark and "FROM"; the first tap previews and the second sets; the cross ends the choosing and keeps the row.
- (SCENES, REVERT's countdown bar, 2026-12-21) On the iPad: with REVERT on and a scene playing, the 3 pt bar along the bottom of the REVERT button fills in step with the playing slot's and starts again on the revert line; it is readable on the light button; it is gone when stopped, with REVERT off, and in random / lock mode.
- (SCENES IN RELEASE, build 15, 2026-12-21) In the RELEASE build on the iPad, standalone AND in AUM: the SCENES tab is there beside MUTE · RATCH · CC and there is NO SEQ tab; capture, load on the bar and REVERT work as in the Debug build; a session saved with SEQ ON (from a Debug build or build 13) opens with its scenes, plays the scene that was active and does NOT step through the sequence — and a scene tap loads that scene on the bar; a session with scenes saved from the Debug build opens with its scenes; the plug-in window opens and closes in AUM without a crash (the extension's 1 MB main-thread stack, now with the scenes views in a release build).
- (SEQ MODE review fixes, 2026-12-21) On the iPad: a tap on a ribbon segment brings that row into the list, clear of the bottom fade (try rows 12 and 16, then 1), and goes on doing so after the list has been dragged by hand and after many requests (it stopped for good after the first one on iOS 18+ before the fix); during a take past row 9 each new row is fully readable; the editor opened in the middle of a take shows the row being written; the list scrolled to its end rests with row 16 above the fade, and that does not look wrong.
- (SEQ MODE review fixes) By ear: on a row with a lane FROM another scene, the inspector's PLAY and tokens for that lane do what they show; undo and redo of a PLAY, token or FROM on the PLAYING row are heard at once (within a beat, with no click or hung note); undoing a scene change on the playing row loads the row again on the next bar line.
- (SEQ MODE review fixes) VoiceOver by ear: a part's tokens are read as a group ("Lane 1 riff outputs") of "Output A" to "Output D"; tokens read as dimmed with no row selected; while choosing a FROM the ringed tile is "lane 2's source".

## GATE ABS | REL AND OFF (2026-12-22; branch `feature/gate-modes`, not on main)
- A session saved in 1.1.0 sounds the same in this build, by ear, in a host.
- REL at 200% rings on a poly synth, and plays as legato or glide on a mono one.
- The ABS slider is accurate enough below 100 ms.
- OFF is easy to reach on purpose and hard to reach by accident.
- OFF notes at a third of MAX inside a drum fill sound like ghost notes, not weak ones.
- The ABS | REL switch is easy to hit, reads clearly with neither side lit, and the shorter sliders still work well.
- New drum lanes start with SHORT at OFF: a gate column at the bottom is silent, one row up plays 42 ms and triggers the drum app reliably. ABS | REL while playing: the notes keep about the same length, no jump.
- New drum lanes at ABS, LONG 125 ms, suit a GM drum app and a gated sampler (no gap at all is left between ratchet strikes at REL 100%).
### Held key across STOP, standalone app (2026-12-22)
- A lane on MIDI IN: hold a chord, press STOP, wait a few seconds, let go, press PLAY: that lane is silent. Again, but keep the chord down through STOP and PLAY: it plays.
- (HANGING NOTES, 2026-12-22) On the iPad in AUM: lane 1 with only its MIDI chip lit, lane 2 with only KEY; play keys, let go — lane 1's last note stops at its next hit and lane 2 plays on.
### Reel page (2026-12-24; in the Release build since 1.1.0 (27), `Docs/ferry-reel-page.md` §10)
- Page turns in FOLLOW land with the sound and aren't distracting.
- The strip's window is easy to grab on a tape of several hundred bars.
- The share sheet still presents from the AUv3 in AUM.
- The status tile reads clearly in light and dark.
- With the reel open in AUM, STOP then PLAY: the reel starts at once, with no bars of live first (a host that resets its plug-ins at PLAY used to get two). The same after plugging headphones in while the app is stopped.

### Reel loops (2026-12-23, amended 2026-12-24; in the Release build since 1.1.0 (27), `Docs/reel-loops.md`)
- Open the reel while playing: the live music goes on, the count runs down on the beat, and bars 1–8 start on the bar line with no click, gap or doubled downbeat.
- While a loop plays the strip does not grow. Close the reel, play on, open it again: what you played live is there, and nothing of the loop.
- The rolls: the music before and after the loop helps, and the loop still reads as the main thing, in bright light too. On the session's first loop the left side is empty.
- Drag the window along the strip: it follows the finger in whole loops, the groove holds, pads come in at once, and it does not feel jumpy. The same with ‹ ›, −1 +1, ÷2 and ×2 while it plays.
- STOP and PLAY while a loop plays: it starts from its top. Close the reel: the live session is there, a long pad or drone included.
- With a CC slot moving a filter: loop the start of the session, close the reel: the filter is where live has it.
- Export MASTER + A + B, drop the files into a DAW: same length, line up on the bar, every note ends, the first beat is there. Again with a drum lane at NUDGE −20 ms.
- Stop in mid-bar a few times, play on, open the reel: every bar line is on a downbeat.
- In AUM, close the plug-in's window with a loop playing: the loop plays on. Open it: the reel is still there.
- The standalone app, opened again after some playing: PLAY, then the reel: the strip is about this session only, from bar 1.
- With VoiceOver on, swipe through the reel: only the reel and the app's transport bar are read, never the page underneath. Close it: the page is back.
- The rolls read well at four outputs in portrait and landscape and in AUM's small window; the export toggles do not look like mutes; the strip is still usable after an hour of play.

### HOLD at the release (2026-12-23, build 18)
- On a real keyboard, HOLD on, playing: hold a three-note chord and lift your hand normally, ten times. All three notes keep playing every time. Lift one finger well before the others: that note stops.
- Play chords legato, one running into the next, then let go: only the last chord is held. The same from a host clip.
- The same in the standalone app with a USB or Bluetooth keyboard (its notes are dated to the audio buffer, not to the moment).

### OUT tab (2026-12-24; on main, in no build yet)
- 38-wide buttons are easy to hit while playing, and a stray tap is rare.
- (Paul on the calm cells and the quicker answer, build `410b3b4b`, 2026-12-24: "Much better, thanks.") The four output tokens still light with their notes: too much, or right?
- The bars are in time with the sound at a fast tempo.
- In AUM, close Fourfold's window with a finger still on an OUT button: nothing is switched, and the button works when the window is back.
- In AUM, with Fourfold's window closed and the song playing, pick another preset from AUM's own menu, then open the window: OUT names no note of the preset before.
- Four busy outputs drop no frames. (Simulator: OUT takes 2 to 4 % of a core more than RATCH.)
- Everything reads in light mode.
- With VoiceOver on, an output with painted cells offers "Clear painted mutes" in the rotor's actions (load FILL BREAK STUTTER: output B), and one without them doesn't.
- In AUM, automate a parameter (Lane 1 Riff Velocity, say) with the OUT tab open: the labels stay while it moves.

- In a new session with long gates (REL 200%), playing: a bar, and its gate line, goes out with its note, also where the same pitch comes straight back.
- Playing, with scenes that differ in their mutes: tap an output in OUT just as another scene lands. Only that output changes; the new scene's other mutes stay.

### PAGE HEIGHT (2026-12-24; on main)
- In AUM: rename or search for a session with the on-screen keyboard, load it, open Fourfold. The page fills the view. Repeat ten times.
- Open Fourfold in a small AUM window, go full screen and back, and rotate with the plug-in closed and open: the page fills the view each time.
- In AUM, with Fourfold's window open, raise AUM's keyboard (rename the session): the page keeps its size under the keyboard.
- In Fourfold, open the presets and type a name, in landscape and portrait, in AUM and in the app: the name field stays above the keyboard and the page behind does not move.
- If the page is ever squashed again, the iPad's console (Xcode or Console.app, any build) has a line starting `FOURFOLD page size MISMATCH` with both sizes and the insets: send it.
- AUM not started since Fourfold was loaded, KEEP PLAYING on, HOLD on: play a chord and lift. It goes on playing until HOLD is switched off, or the next chord. The same with LATCH.
- 100 BPM, a busy session, AUM's buffer at 256 and at 64: no step sounds doubled or louder than its neighbours.

### DRUM RATCH on the lanes (2026-12-24; on main since 2026-12-25, in no build)
- Snare rolls and hat ratchets sound right on a General MIDI drum app and one hardware machine at 90 and 140 BPM.
- Drum and kit ratcheting against each other is musical, not a mess.
- The closed card's values and chips are easy to change while playing.
- The slim strip is easy to toggle.
- The ticks can be read at a glance and don't distract.
- Everything reads in light mode (the toggle's off look, #1D1F24 / #33373F / #9299A4, and the strip's hit fill take the theme's mirrored light values: nobody has looked at them).
- A long SPREAD (2, 3, 4) on a busy drum: only that drum's own next hit cuts the roll, at any buffer size in AUM.
- In a DRUM session saved before this build with an output's ratchet on: the bottom-right RATCH tab is there, works, and stays after the last one is turned off until another session is loaded.

### FOURFOLD CONTROLLER (2026-12-24; on main since 2026-12-25)
- **It is out of every build since 2027-01-02 (`Scripts/controller-switch.sh`); what is owed below waits until it is back.** Owed now: AUM lists Fourfold alone (restart AUM if the old list shows), and a project that had the Controller in it opens with its Fourfolds as they were.
Step 2's check in AUM (ferry §6) passed on 25 December (Paul: "Testing successful"; build `449a7fcf`). On EchoPad since 25 December: without the tabs from 06:41 (build `1e949352`), with them from 08:41 (`8934f1f8`; not yet with the fix for pages that are away, `1da4fe96`, nor anything of 26 December: capture, ↶ ↷, LANES, VEL/GATE and what the reviews found). AUM calls an instance by its place: "m1:1", "m5:1". Still to be seen on the iPad:
- The selectors in AUM: both sides find the same two again after AUM was force-quit and the session opened.
- **…and without force-quitting: open the saved session again, or another one saved from it, while AUM is running. Both sides show their instances, not "–".** (They used to lose them; the new rule is proven with the real extension under a host of my own, `two-plugins.sh`; in what order AUM closes and opens is not known.)
- A long press on a slot of the Controller captures the scene as it sounds; ↶ beside the selector takes it back, and a scene loaded from there too, also when that Fourfold's window has not been opened since the session was loaded.
- LANES on the Controller, AUM playing: the strips run smoothly on both sides (the heaviest of the tabs: with both on LANES and a Fourfold window open as well, too); a tap on a step, a stroke up or down, PLAY RIFF and PLAY STACK (held: that part alone) are heard as from the page; at 760 × 480 a lane's number opens its card, another number goes to that lane, the lit one brings the four back.
- The lane tabs on the Controller, POOL to ALT, in a DRUM session with KIT and RATCH: in AUM's window the names and the smallest controls can be read and hit (at 760 × 480 every card but EUCLID's is drawn at 85 %, RESETS' at 81); a change is heard as from the page; POOL's TEST, a held drum on POOL and in FILL's POOL let go with the finger, also when the Controller's window is closed under it.
- OUT on the Controller (OUT, RATCH and CC under it), AUM playing: in AUM's window the names and the smallest controls can be read and hit (at 760 × 480 it is drawn at 95 %, and the side's own tabs read SCENES · LANES · RIFF · STACK · VEL · OUT); a part routed to another output, an output or a lane muted, an output's ratchet and a CC slot switched there are heard as from the page; OUT's bars and RATCH's steps run smoothly on both sides, with both Fourfold windows closed and with one open on the same tab; a button held as the Controller's window closes changes nothing.
- Two hands: a control on one lane in a Fourfold's own window and one on another lane on the Controller, both at once: two ↶ take both back.
- RATCH (Fourfold's own page too): with scenes on BAR, queue a scene whose output A has another ratchet, and drag A's STEPS while it lands: A has the new scene's HITS, OFFSET and on/off, and STEPS where the finger is. And with two fingers on STEPS and HITS of one output at once, both move.
- On a ratchet's page drag BEND, and on a CC slot's page drag HIGH, and pull Control Center down with the finger still on it; the next drag there starts from the value that shows, without a jump, and one ↶ takes just that drag back.
- The scenes: a tap on the Controller loads the scene in that instance, with its window open and with it closed; what either window changes shows in the other at once.
- RIFF, STACK, KIT and VEL/GATE on the Controller, both Fourfold windows closed, AUM playing: the arrows and lights run smoothly on both sides, a tap or a stroke is heard from the lane's next step, a held STACK cell or ribbon plays as on the page and lets go with the finger, also when the Controller's window is closed under it.
- **The Controller open, AUM playing: open one Fourfold's window and close it again. The Controller moves and answers as quickly as before.** (If it turns slow then, AUM hides windows without telling the plug-in: `Docs/pending-tasks.md`.)
- The same with one Fourfold's window open: both windows show an edit at once, and its ↶ takes an edit made on the Controller back.
- Both sides on a grid, dense sessions, buffer 256: no crackle and no stutter (in a simulator a grid costs the main thread about what a Fourfold window does).
- A scene loaded from the Controller comes back with the instance's own undo button: its window open, and also with a session just loaded and its window not touched yet (AUM shows it once, hidden, as it loads).
- A finger resting on a side holds that instance's REVERT off (not one on a ribbon or on a cell to hear it alone: as on the page); lifted, it comes on the next bar line. Closing the Controller's window with a finger on it leaves nothing held, and closing one Fourfold's window lets go of nothing that is held on the Controller.
- Light mode: the two selectors, the arrows beside them and the lanes' numbers read as controls. The settings row takes a finger 7 pt above and below what is drawn.
- TIME, the table of `Docs/pending-tasks.md` (step 5): through the Controller no more than 2 ms slower at the median and 8 ms at the worst.
- A host other than AUM lists and loads the Controller.
- Later, with punch (ferry §10): punching on the Controller feels as tight as on the instance · two hands, two sides, dense sessions: no dropped frames and no late notes.

### GRIDS OVER THE LANES, Mini Melodic (2026-12-30; Paul's ask of that day; in no build)
- In AUM on the phone (370 × 689) the lanes are 209 tall, so the riff grid over them has cells about 30 × 18 and the STACK grid rows 19 tall: can a cell be hit while playing? (In the app on the same phone they are 34 × 25 and 26.) The VEL and GATE grids alone have cells about 30 × 43.
- The riff picture on the RIFF tab is taken for a button, and its tap is not mistaken for the "RIFF 2" line under it, which still opens the source picker.
- STACK's grid button at the end of the BASS row is found, and its picture (the grid bar's, dim where no rank is lit) reads as the STACK grid.
- The 1 pt line of the lane colour around the control that opened the grid is enough to say which one it was.
- With the grid over the lanes the PLAY RIFF and PLAY STACK buttons of the four lanes are covered; the header's two masters are not. Is that missed while a grid is up?
- VELOCITY and GATE: opening a walk now always brings the grid. Is that wanted every time, or does the grid get in the way of watching the strips?
- On its side, and as a strip in a wide plug-in window, the grid is over the lanes beside the box: seen in no picture (the UI test ran upright only, unless the log says otherwise).

### MINI SPLIT (2026-12-31; on main; ferry `Docs/ferry-mini-split.md` §12)
- Six tabs across a phone, 59.7 × 50 in AUM, are easy to hit under the header (upright) and at the top right (on its side), and a wrong hit on the header's buttons is rare.
- In a short wide AUM window the tabs are over the grid at the top right (97 × 44 each at 1194 × 270), and the grids under them, 48 shorter than before, are still easy to hit (RIFF and STACK rows most of all).
- In that window EUCLID's − and + are at the sides of HITS and STEPS, not under and over them: is it read at once, and are the keys comfortable?
- With a lane open, it's obvious which lane it is and how to get the four back.
- The other lanes' numbers lighting up reads as those lanes playing, not as a selection.
- In an open lane on a phone, RIFF's direction keys (26.8 wide in AUM) and ADVANCE EVERY (143), and a walk's LEN, STRIDE, SHIFT and FLIP (24 tall), are still comfortable.
- The source label under PLAY RIFF ("RIFF 2 ⌄", 44 × 20) is found and easy to hit.
- VEL and GATE can be told apart at a glance.
- A fill is easy to follow on the lane's strip, and the change back to the pattern isn't jumpy.

### MINI SPLIT, Mini Drums (2027-01-01; Paul's pick "B"; in no build)
- Seven tabs across a phone, about 51 × 50 in AUM, are easy to hit; EUCLID, the longest word, nearly fills its lit tile.
- PLAY KIT at the end of the SWAP | LAYER row is found, and its triangle moves with the kit's notes; going to a tab with the four lanes for PLAY DRUM isn't a nuisance.
- The triangles beside DRUM and KIT on VEL and GATE follow the same switches as the strips' PLAY buttons.
- In a short wide AUM window (270 tall): a POOL cell's rank, note and name on one line read well, and its ‹ and › can be hit; EUCLID's − and + beside the numbers; FILL's rows 30 tall.
- A saved session with resets sounds as it did.

### MINI MELODIC 2 (on main since 2026-12-29, step 7 too; in no uploaded build; ferry `Docs/ferry-mini-melodic-2.md` §13)
- The rate on the edit buttons can be read at arm's length (8 pt at every length on the 34-wide button since LANE BUTTONS, 2026-12-30; "1/16." and "1/16T" were 7).
- LANE BUTTONS (2026-12-30): the 34-wide edit buttons are easy to hit with a thumb, upright and on its side; the steps, 12 narrower in all, still take a tap on one step at 16 STEPS (11.2 wide in AUM on a 402-wide phone, was 12); in AUM undo, redo and LOAD at 33 wide are still easy to hit.
- The grid bar is easy to hit without setting off the home gesture.
- The RIFF grid's button isn't taken for a lane's RIFF tab.
- With the key and chords open, it's obvious how to get back to the lanes.
- TIME and STEPS, now in the key block, still read as the chords' own.
- OFFSET, 42 tall, still drags well.
- OCT boxes at 27.6 wide and outputs at 34.5 wide are easy to hit while playing.
- FILL and RESETS are comfortable at 284.
- In AUM: the plug-in's real view size on the phone, upright and on its side (the ferry has 370 × 689 with 18 at the bottom from Paul's screenshots; nothing here measures it).
- A session made in Fourfold with FROM, FLIP HITS or TILT, opened in Mini Melodic in AUM: it sounds as it did, and HITS counts what the strip shows.
- LET RING in a loaded session: the stack's notes ring on, GATE reads RING, and the first change on GATE ends it.
- VoiceOver on the phone goes through Mini Melodic's page in the order the test has (transport, header, lanes, box with its tabs first, grid bar), says each lane's rate on its edit button, and announces "Riff grid", "Lane 2" and "Key and chords" when the page changes (the test reads the app's own list, not the phone's speech).

### FOURFOLD MINIS (on main since 2026-12-28, in no build; ferry `Docs/ferry-minis.md` §14)
- On its side, 16 steps at under 13 wide: drags feel right, and one hit can be tapped on and off.
- The edit button is easy to hit without catching the PLAY button beside or above it.
- It is obvious which lane the box belongs to, and how to get back to the grids.
- The 36-tall tabs in STRIP are easy to hit.
- Settings, 30 wide, and the 36-wide header buttons are comfortable.
- The Minis in AUM on an iPhone, upright and on its side, and in Logic for iPad: write down the real window size (there is no info.json yet). (AUM on EchoPad lists the present, iPhone-only Mini: Paul, 27 December, passed on by the lane-strip session; not said whether it was loaded.)
- Nothing sits under the Dynamic Island or the home indicator, either way round.
- Everything reads in light mode.
- The playing chord, small under the key on a narrow phone, reads at arm's length while it changes.
- Settings on an iPad fill the box: PORTS and CLOCK are not stretched too thin to read across.
- The Minis on an iPad, full screen and in a window: iPadOS' window controls are clear of the transport row.
- Dragging on the BPM number changes the tempo at a comfortable pace (3 pt a beat, right or up).
- CHORDS at 16 STEPS on the narrowest phone: a cell can be hit, and a drag draws along a row.
- LOAD on a real phone: the name field and SAVE stay in sight over the keyboard, in the app and in a host.
- VoiceOver: the order (transport row, header, lanes, box), and "Lane 2", "Grids" or "Key" as the box changes.
- A DRUM session saved in Fourfold and opened in Mini Melodic in AUM (and a MELODIC one in Mini Drums): the alert, and the session still whole in Fourfold afterwards.

### A window opened while nothing plays (2026-12-26; on main, in no build)
- In AUM, with Fourfold's window closed: play, stop in another bar, open the window. The numbers on the lane strips and the chord in the header are those of where the song now stands, and every strip ends just before its PLAY STACK button. The same when the window is closed and opened again with nothing played in between.

### A stopped song that is moved, and a KIT drag as another app opens (2026-12-26; on main, in no build)
- In AUM, stopped, with Fourfold's window open: take the song back to the start, and move it to another bar in whatever other ways AUM has. The numbers on the lane strips and the chord in the header follow within half a second, and no PLAY button's triangle is bright.
- In a DRUM session in AUM, KIT tab: drag DELAY to +3 and, with the finger still on it, let another app come forward (a tap on a notification with the other hand, or the app switcher). Back in AUM, DELAY reads +3. The same with the KIT card's NOTE and its VEL trims.

### A ratchet's value cells on iPadOS before 18 (2026-12-26; on main, in no build)
- On an iPad with iPadOS 15, 16 or 17 (none here: EchoPad runs 26, and the oldest simulator is 17.5): on RATCH, drag STEPS, HITS or OFFSET of an output a finger's width up or down. The value follows from the start, one step for every 10 points, with no jump; a double tap puts it back. The same for CHANCE and RESTART on the ratchet's own page, and for a DRUM lane's on its RATCH tab.
- On EchoPad (iPadOS 26), the same cells: a drag still begins after 6 points, a double tap still resets, and two short drags one right after the other do NOT reset the value (the cell's double tap now comes after its drag; no test tool here makes two touches that fast).
- The same on the ALT tab (2026-12-27): drag VEL once, which switches the slider on, then drag it a finger's width. On an iPad with iPadOS 15, 16 or 17 it follows from the start, with no jump. The same for GATE.
- On EchoPad (iPadOS 26), ALT tab, a slider that is on: a double tap still puts it back to the lane's own value, also with a finger that is not quite still; and two short drags one right after the other do not put it back (its double tap comes after its drag now, with no priority over it).
- On an iPad with iPadOS 15, 16 or 17 (none here), EUCLID tab: rest a finger on a lane's strip for a second, until the lane grows a little, then drag up. HITS follows (2026-12-27; it did nothing there before).
- On EchoPad, on a ratchet's own page: flick BEND up a little twice, quickly, as fast as a double tap. Does it end at 0? Then its double tap takes two short drags for itself (`Docs/pending-tasks.md`, the reviews of 2026-12-24); the same on DEPTH.

### SCENE PICTURES (2026-12-26; on main, in no build)
- SCENES with several scenes on the iPad: the four quarters of a slot can be read at arm's length, and sixteen-step lanes show their pattern (a step is about 1.5 pt wide there, 3 px with a 1 px gap).
- The line above a lane's steps (its riff plays) and the line below (its stack plays) are seen at once, on a stored slot and on the playing (light) one.
- A drum session's slots read the same way: DRUM above, KIT below.
- Fourfold Controller: the same pictures in both sides' scene grids, in a small and a large window.
- Light mode (Debug builds): the block, the rest cells and the lines. Nobody has looked at them.
- Under ? the SCENES picture and its two texts say what the tab shows.

### Every other drag, ■ and the PLAY triangle (2026-12-27; on main, in no build)
- In AUM: drag HITS up on the EUCLID tab and, with the finger still on it, let another app come forward (a tap on a notification with the other hand, or the app switcher). Back in AUM, HITS is what the finger had made it, one ↶ takes it back, and the next drag goes on from there. The same with VELOCITY's MIN and with a stroke over the RIFF grid. (All other drags are the same code.)
- The app, playing: rest a finger on the tempo slider and let another app come forward. The music keeps that tempo, and the slider's thumb is where the number says.
- The app: PLAY, stop, wait five seconds, ■. The bar and beat, the strips' numbers and the chord are those of the start at once, and music playing in another app isn't touched by it.
- The app, and AUM: after a stop no PLAY button's triangle stays bright.

### LANE STRIP TIDY (2026-12-27; on main, in no uploaded build; a Debug build of it went to EchoPad the same day)
- **The rails' fade (Paul's pick "D", 2026-12-27, evening; not on EchoPad yet):** each rail reads as coming out of its PLAY button (bright beside it, the row's dimmer colour from two fifths of the way on), on all four lanes, on a card and in the Controller's rows, dark and light. In light the bright end is the lane's dark ink: check that it is not too heavy. With a part switched off and on again the rail still fades in and out as before.
- At arm's length, resting rank marks read on all four lanes, and the dimmed rails still say which parts are on.
- The playing hit is easy to follow at fast tempos, now that resting hits are brighter.
- Light mode reads in daylight.
- A PLAY button's band and its rail meet with no step or seam at the iPad's own pixels, on a card, in Compact, on the phone's TALL strip (where PLAY RIFF stands under the edit button) and in the Controller's LANES.
- A DRUM lane with PLAY KIT or SWAP | LAYER off, and one with PLAY DRUM off: the row is gone, the hits fill the space, and the change as a part goes on or off is not a jolt.
- A chip of three voices at 12 steps on a card, and on a PLAY button: the three digits read, at rest and with the ring.
- On the phone (the Mini), a TALL strip: PLAY RIFF's band, under the edit button, reads as the button's own edge though its rail starts at the steps.

### KIT previews after a stop, KIT boxes, the strip under a resting finger (2026-12-27; on main, in no build)
- The Fourfold app, DRUM, connected to a sound app: PLAY, stop, wait five seconds, tap a drum on the KIT tab, and a few quickly. Each is heard at once and ends, music from another app goes on untouched, and none of them comes out with the next PLAY or with ■.
- KIT: touch DELAY without moving: ↶ stays as it was. Make a pattern by hand, touch PICK without moving: the pattern stays.
- On EchoPad (iPadOS 26): rest a finger on a lane's strip until the lane grows, then drag, pinch and tap steps: all as before, the first and the last step too.

### LOADED LANES PLAY (2026-12-24; on main since 2026-12-27, in no build)
- In AUM: save a session with a MELODIC and a DRUM instance, all four melody lanes on. Close AUM, reopen it, press play without opening the MELODIC instance. All four lanes play. Stop and start: the same four play.

### The fill region is a lane's own; HOLD and LATCH after a host stop (2026-12-29; on main, in no build)
- DRUM session in AUM, lane 1 with a FILL bar lit (bar 2, speed ×3), lane 2 with a lane ratchet (RATCH tab, STRIKES 3 on every second hit) and no FILL bar: in bar 2 lane 2 still ratchets, as in bars 1 and 3. Try AUM's buffer at 256 and 1024: the same.
- The same with lane 2's GATE (or VELOCITY) at OFF on some steps instead of a ratchet: those steps stay silent in bar 2 as well.
- AUM, HOLD on (then LATCH), KEEP PLAYING on, Fourfold's window opened once and closed: hold a chord, play, stop AUM with the keys still down, lift. Fourfold is silent within half a second, and stays so.
- The other way round still holds: KEEP PLAYING on, the host not yet started, window open: a chord kept by HOLD or LATCH plays on after the fingers lift.

### UNSEEN WINDOWS (2026-12-29; on main, in no build)
- AUM, a saved session with two or more Fourfolds, playing. Open the first Fourfold's window: its lights move at once. A minute later open the second one's: its lights move at once too, at the right place in the bar, with no finger on it. Close and open each again: the same.
- The same with a Fourfold added to a session that is already playing: its window opens with its lights moving.

### PAGE BUILDS and FRAME PACE (2026-12-31; in no build)
- Fourfold playing in AUM, four busy lanes: the lane strips' playheads, note rings and predicted notes, the RIFF grid's arrows and dots, the RIFF tab's small grids and walks, STACK's ORDER / VOICES / SPREAD chips, and in DRUM the KIT's order and RATCH's ticks all move with the sound, for some minutes, with no finger on the page.
- The same while AUM loops a few bars, and after a jump of the song: the lights are at the right place at once.
- The CC tab with a CC following a lane: its traces keep up.
- A Controller showing a Fourfold's page: its lights move too.
- The busiest session you have, or an older iPad: do the animations become coarser after two or three seconds, and does the page answer a finger better for it? Do they stay put, or go to and fro?

### CHEAP READS: the audio thread's cost (2026-12-31; in build 1.1.0 (24) and the Minis of that afternoon)
- The same AUM session on build 23 and on the newer one, several Fourfolds or Minis playing, their windows CLOSED, AUM's buffer small (128 or 64): is the DSP meter lower, and is the crackle gone? (Measured on the iMac only: 36 µs a buffer became 15, whatever the buffer's size.)

### POWER SAVER (2026-12-31; in build 1.1.0 (23) and the Minis of that day)
- Low Power Mode on (Settings > Battery), Fourfold playing in AUM: the lane strips' playheads and the lights move in coarser steps (20 a second). Acceptable to look at? And is AUM's DSP meter, and the feel of the interface, better than the same session was in Low Power Mode before?
- Low Power Mode off again, the page still open: within a second the motion is smooth again, with nothing touched.
- The same in a Mini.

### BIG ROOMS: the Minis in a window bigger than a phone (2026-12-30; in the Minis on the devices since that evening)
- Mini Melodic in AUM on the iPad, upright, the window at its largest (your second screenshot): the page fills the window's width, the lanes and the box are the phone's page, larger. Is it the size you want, or too large? (It is 1.36 times life size there.)
- The same window with AUM's own rows showing, a little wider than tall (your first screenshot): one column now, filling the height. Better than the two short columns?
- The iPad on its side in AUM: two columns, about 1.76 times life size, filling the window. Right, or should it be laid out wider and less enlarged?
- Is everything sharp at the larger size (the lanes' steps, the grids, small captions)? The simulator's pictures are; an iPad's screen is the judge.
- Touch at the larger size: a drag on a lane's steps, a grid cell, a slider on GATE. Each should follow the finger exactly (the page is scaled, as it always was when smaller).
- LOAD with the keyboard up in AUM, at the larger size: the list ends above the keyboard and its cross is in reach.
- Mini Drums in the same windows.
- A Mini's own app on the iPad, full screen and as a window: the page reaches the screen's edges now (it was a 600-wide column in the middle). Is the PLAY button at the top left clear of iPadOS's window controls? (The Minis ferry's 3.8 asks for that; the simulator's pictures show no controls to judge by.)

### A pop-up's cross on a small page (2026-12-30)
- Only if an iPad on iPadOS 18 or older is at hand: Fourfold in AUM with its window made as small as it goes, a MELODIC lane's STACK tab, tap RANKS, then tap the cross of the pop-up at its right edge, and in its middle. Does each close it? (On the iPadOS 18.6 simulator at that size, 0.64, the last twentieth of the cross takes no touch; on a page at 0.44, smaller than AUM goes, its middle and right take none. iPadOS 26.5 is right.)
- With VoiceOver on the POOL tab: is anything missing without a spoken "sources" over the chips, does "Add, lane 1" tell enough that it is the MIDI mode, and does the audition button say only "Audition pool, lane 1" (a UI test's tree shows an image "Audiobook" inside it)?

### CC PARTS (2026-12-29; on main the same day, in no uploaded build)
- On a hardware drum machine over MIDI (a hat's decay on a CC, the slot FROM the lane's DRUM with VALUE GATE): each hat takes its own decay and not the last hit's.
- In AUM, MIDI learn catches a slot while HIGH is dragged with the transport stopped (and LOW the same); nothing is sent while AUM plays.
- The eight tiles of the picker are easy to read and hit while playing; the playing step is clear on each tile's bar.
- Six VALUE segments (HITS · RIFF · VEL · GATE · PING · CLIMB) read and tap well at the smallest layout.
- GATE on a decay sounds like phrasing on a drum synth app.
- A kit that plays one pass in four opens a send (FROM its KIT, HITS) for its own notes and the send is closed again within the pass.
- Light mode: the picker's tiles, the trace's faint level lines and the rows' STACK / KIT word read well; the eight rank lines behind RIFF and STACK are fainter than the four level lines and still visible (#CACED6 on the tile's #D5D8DF, amendment 1).
- (The graph on the grid, 2026-12-30) iPad on its side, VEL/GATE grids above a slot's page: each point of the graph sits at the leading edge of the grid column it reads (a lane of eight steps to the bar), the playhead runs under the grid's lit column, and the graph's tile, which now ends 2 pt from the panel's edge, doesn't look cramped there.
- (Amendment 1, Paul's own check) Volca FM: CC 41 from 1 RIFF, VALUE on VEL, HOLD at 100, one tall VEL column. The accent lands on its own note, not on the note after it.
- (Amendment 1, Paul's own check) A reverb send in AUM from a KIT: learnt by dragging HIGH while stopped; in a fill it opens on the fill's KIT-side drums only, and on a KIT-side LAND.
- (Amendment 1) The header at the released size: every gap is 5 pt there and the stepper 86.7 wide; back, power, the stepper's ‹ and › and FROM are each easy to hit.
- (Amendment 1) A host window 730 to 834 wide (COMPACT): the CC page's header is on two lines; at 730 VALUE is in two rows of three and each control's name is above its bar. All of it reads and taps well, and the trace under it is still worth having.
- (Amendment 1) Every slot's trace shows the bar that is playing and steps on at the bar line, also for a slot that was on before; stopped, it shows the first bar and nothing moves.

## OUT GRID, AMENDMENT 1: the M and S keys (2026-12-30, on main the same day on Paul's word, in no build; ferry `Docs/ferry-out-grid-amend-1.md` §11)
- (ONE PLAY, 2027-01-01) The same triangle on the lane, on OUT and as the header's pip reads as one control; the four looks (filled, outline, dim, faded) are told apart at arm's length, in dark and light, in Fourfold and both Minis.
- (ONE PLAY) CHORD ARP: lane 4 shows stopped; one tap on its PLAY, on the lane or on OUT, plays its riff alone. With RIFF off in the header, one tap on lane 2's PLAY leaves lane 2 alone playing.
- (ONE PLAY) A new session: PLAY STACK on lane 1 lights the lowest rung and is heard; the first hit drawn on a stopped lane is heard; taking a rung off a stopped stack stays silent.
- (ONE PLAY) Holding a PLAY on OUT drops that half out, or brings an empty stack's lowest rung in, for as long as the finger is down, with no stuck note.
- (OUT keys) Playing the eight lane PLAYs without looking, and without catching an S.
- (OUT keys) The keys beside A to D are easy enough to hit, and so are the lane keys, which are as tall since Paul's word of 30 December: 34 × 25.7 and 35.6 × 25.7 at the smallest panel. (On the glass they are smaller where the page is drawn scaled down: 23.3 tall on a 10.2-inch iPad on its side, 23.6 on an iPad mini upright.)
- (OUT keys) A tap and a hold are told apart without thinking, on M and on S.
- (OUT keys) Without headers: RIFF and STACK are told apart by someone new to the app, and so are the red and green lanes by someone who confuses those colours.
- (OUT keys) A solo left on is noticed after leaving the OUT tab.
- (OUT keys) Everything reads in light mode.
- (OUT keys, mine) A held M or S is heard at once. A part solo has a live word; a PLAY flag, an output's mute and an output's solo wait for the next snapshot, as a mute tap does today.
- (OUT keys, mine) The routing buttons at their new height (52 where they were 59, on the smallest panels): still easy to hit, and their names and gate lines still read.
- (OUT keys, Paul's red and yellow) A red M beside the red lane, and a yellow S beside the yellow lane, are still told from the lane's own colour: the lane is the band over its two Ms.
- (OUT keys in the Minis, 2026-12-31; in no build) On the iPhone the M and S keys, about 33 × 31 over the lanes and 34 × 31 beside the outputs, are easy to hit with a thumb, on its side too (31 tall) and in AUM's short window (23 tall); and an M is not caught where the lane numbers used to be.
- (OUT keys, the review of 2026-12-31; in no build) CHORD ARP's stopped lane 4 on OUT: both Ms lit, one tap on its RIFF's M starts the riff alone. And a scene change on the bar line with a finger lifting off PLAY RIFF just before it: the new scene's downbeat is whole.
- (OUT keys, Paul's two changes of the evening of 2026-12-30; in no build) A new session reads as "nothing muted, stacks empty": no M lit, the stack columns lit in their lane's colour with no ranks. And a half switched off by M reads differently enough from an empty one. The same on the Minis' OUT grid, where a lane's header is the mute.
- (OUT keys, revised 2026-12-30) Going from a lane's solo to an output's feels like one move: one tap on the other edge's S, and the first one is out.
- (OUT keys, revised) A scene with a solo in it lands on its bar line with no blip of the other lanes before or after the line, in AUM with the page open and with it closed.
- (OUT keys, revised) With REVERT on, a solo or a mute made by hand ends at the next revert line and nothing hangs.
- (OUT keys, revised, mine) An old session: scenes captured before this leave the solos alone until an S is first used, then bring back what was soloed just before. That this is what Paul expects of his own old sessions.

### LANE HOLD COUNT (Paul 2027-01-02; `feature/lane-hold-label`; in no build)
- Hold, drag and pinch a lane with a real finger (Fourfold in AUM, and a Mini on the iPhone): "8 of 16" comes after the lane has grown, feels neither late nor early, follows the fingers, goes with the last one; a tap on a step never flashes it. Is it seen past the hand?
- (OUT, the sweep) A drag along a row or a column of OUT, in AUM: it starts easily, also fast and not quite straight, keeps to its line under a finger that wanders, and never begins by accident from a quick tap. On an iPhone, a drag down a column of a Mini does not move or close the host's window.
- **The reel's outputs (2027-01-02):** in AUM, play a busy session, open the reel. Tap A: it goes silent at once, on its own port and on All, no note hangs, the rest plays on; tap it again and it is back. The same with two outputs on one MIDI channel, in LOOP and in FOLLOW. Close the reel: the live sound has every output. Export with one off: MASTER is without it.
- **Reel, long windows (2027-01-02):** with ten minutes or more recorded, ×2 up to 256 and on: the reel plays on with no click at each tap, also with −1 or +1 held near the end of the window, in AUM with a small buffer and in Low Power Mode; the rolls follow without a stutter; EXPORT of a long window opens in a DAW at its full length. Hold ‹ › −1 +1: they go on moving and stop with the finger.
- **Reel, an output's filter (2027-01-02):** with a CC on an output that rests in the looped bars and plays in the next ones: press ×2 or +1, or FOLLOW. Its first notes have the filter they were recorded with, not the one the live session has now.
- **Reel, the split strip (2027-01-02):** after nine minutes or more at 120 BPM the reel's strip is in two. Each part is easy to hit with a finger and never takes the other's touch; a drag below picks out a few bars, a drag above goes anywhere in the session, and neither stutters in a session of an hour or more; the times and bar numbers can be read; light mode too. In AUM, in a small window, all of it has room.

### EMITTER TOGGLES ON THE CONTROLLER (2027-01-02; branch `feature/controller-toggles`, in no build; steps in `Docs/ferry-controller-toggles-report.md`, 4a and 4b)
- Two Fourfolds on two synths, one emitter cued out and one in for the same bar: they swap on the line with no gap; the same on one synth and one channel: nothing cut short after it, nothing hanging.
- A long chord cued out stops at the bar; a drum kit on A comes in on one tap; a scene change moves no toggle.
- Controller removed: no sound appears; the grey output's M lets it in and stays unlit. And the Fourfold that a Controller showed, removed from AUM, really goes.
- Saved, AUM force-quit and reopened: the same emitters are out, with no blip from them at the start. The same session opened again WITHOUT quitting AUM: the same emitters are out, and still after saving and opening once more.
- A Fourfold with a CC on an output, its toggle brought in on a bar: the filter moves from the first hit. A reel loop playing while an output goes out and comes in: no downbeat too many, none missing.
- The table: TIME, and BUSY with the lights on and off, SCENES and LANES, with AUM's DSP figure.
- The row by eye and by finger on the iPad: the letters read at arm's length, the lights follow the sound, a cued toggle is plainly waiting, light mode.
