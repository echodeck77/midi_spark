# FERRY: FOURFOLD MINI MELODIC SEQUENCER 1 (raw text, from Paul 2026-12-25)

Read against the code before anything was changed: `Docs/mini-melodic-findings.md`. Paul approved the plan on 2026-12-25, and with it these answers and readings, where the text leaves a choice or the text and the code disagree:

1. **The transport row** (§3.3) is wider than any iPhone as built. In the Mini it is one slim row, 44 tall, without the tempo slider; a drag on the BPM number changes the tempo (a new gesture), and − and + step by 1.
2. **Random and lock are left out** (§6.4, §6.8). In Fourfold they are in test builds only, and with the 74 pt strips neither card fits the box. The tenth cell stays empty.
3. **HOLD and LATCH are left out.** The text doesn't name them and the header has no room. The engine still plays a document saved with one on, and the Mini can't switch it off.
4. **A DRUM document** (§2.6): in LOAD it is listed greyed, with DRUM after its name, and a tap does nothing. From a host it opens as a new session with an alert, and the original data is kept until something is changed.
5. **LAYOUT AT EVERY SIZE 1 never landed.** Its scale-to-fit exists and is used (§3.5); test 12's list of states is written here.
6. **TALL's PLAY buttons are 41 tall** (§5.2's own sums), under Fourfold's 44: built as written, a FLOOR row.
7. **There is no info.json and no diagnostics bundle** in Fourfold, so that half of §8.5 has nothing to attach to.
8. The bundle IDs, the subtype `Frfm` and the names are PROVISIONAL until Paul confirms them (§1.3).
9. After the stop at step 5 Paul wrote (2026-12-25): "Please continue on. I'm away from my iPad and desktop for a few days so please do as much as possible in my absence, including getting it on main." So steps 6 to 8 were made and the branch landed on main; shipping still waits.

---

```
FERRY: FOURFOLD MINI MELODIC SEQUENCER 1 — a second product from the same sources: an iPhone app and AUv3, portrait, MELODIC only, with the four Euclid lane strips over one box that switches between the grids and one lane's tabs

From Paul, 2026-12-25, requested in chat. Mock-ups: the "Portrait · grids" and "Portrait · lane tabs" boards on the "Fourfold iPhone · lanes and grid" design canvas (not shared with you). They show the idea but are behind this text (no header, five lane tabs, no OUT), so this text is the whole spec. Read it literally, and audit against this raw text, not a plan paraphrase. Sizes are in pt at the phone reference: a 402 × 874 screen in portrait. Names come from earlier ferries; search for them, don't trust them. Where source disagrees about an existing value (a frame, a colour token, a type size, how an existing view draws), source wins; report each difference.

THE RULE ABOVE ALL OTHERS (Paul): Fourfold is released. Nothing here changes what Fourfold's own app and plug-in show, play, save or load, at any size. Every session, preset and scene saved before this ferry sounds exactly as it does now. If anything below can't be built without breaking this, stop and report.

Branch: feature/mini-melodic. It needs OUT GRID (claude/ferry-out-grid.md). If OUT GRID is on main, branch from main. If it is only on feature/out-grid, stop after the findings and ask Paul where to branch from. Push; merge nothing and ship nothing until Paul says.

Paul's aims, from chat: more people should be able to get Fourfold for less, starting on iPhone, with a way up to the full app later. The Mini is the melodic instrument only. It is not the iPad page made smaller: it keeps the four Euclid lanes and their gestures always in view, with play buttons either side, and shows one box under them. That box shows the grids by default; a lane's edit button swaps it for that lane's tabs in the lane's colour. Portrait. No explanatory text anywhere in the interface: labels and values only.

Builds on: LAYOUT AT EVERY SIZE 1 (harness, floors, scale-to-fit), COMPACT LAYOUT (its lane strips panel, lane chip and restyled strip), the shared tab strip, HEADER V2 and HEADER STATUS, the velocity and gate grid ferries, OUT GRID. Paul also changes things directly in Claude Code, so what you find in source is the starting point.

How to work: Plan Mode first. Before changing anything, report with file:line:
(a) Fourfold's app and extension targets: bundle IDs, the audio unit's type, subtype, manufacturer and name, device family, deployment target, orientations, and how sources are shared with the other product in this repo.
(b) The page layout function: its size classes, design minimums, scale-to-fit path, and every reader of its frames.
(c) MELODIC mode's lane tabs as built, in order, and each tab's card body: its minimum width and height with the card's own lane strip left out, at the 2×2 layout.
(d) The grid panel's tabs as built in MELODIC mode (RIFF, STACK, the velocity and gate grid and its tab label) and each view's minimum size.
(e) OUT as built: its frame function and floors.
(f) The header as built: every control, its width at each fit step, and the standalone transport row.
(g) Every page or overlay that covers the 2×2 area or the whole page: HARMONY, MIX, settings, LOAD, the reel, help, lane copy or compare, anything else. Name each, with its minimum size.
(h) Random mode and lock mode: what each does when only one lane card is on screen.
(i) Where MELODIC or DRUM is stored, every way a document can arrive (LOAD, file import, host state, scenes), and which factory presets are DRUM.
(j) Where user presets and sessions are stored, whether the app and the extension share them, and what it would take for a file saved by the Mini to open in Fourfold on an iPad. Report only; don't build it.
(k) The reel: whether its recording can be left off without touching the engine.
(l) The plug-in view's size on an iPhone in AUM, and in any other host you can run, in portrait and landscape. If you can't run one, say so.
Do not guess; report.

Build order, committing at each green step: (1) the findings; (2) capture every golden document's output and the harness images at both iPad references and Compact, on the branch point; (3) the product switch and feature set (§1, §2) with tests 1–4; (4) the PHONE layout function (§3) with tests 5–7; (5) the shell: header, lanes panel, box, both tab groups (§4–§6). Render it in the harness, push, and STOP: give Paul the images and wait for his word; (6) the pages (§7); (7) VoiceOver and light mode (§8); (8) the sweep and the remaining tests. Rerun tests 1 and 2 at every step.

SUMMARY
- Two new targets, the Mini's app and its AUv3 extension, sharing Fourfold's sources by target membership. iPhone only. The app is portrait only.
- One switch says which product is running. A feature set read from it hides DRUM mode, MIX, RATCH, CC, SCENES, the reel and the Controller in the Mini. The engine is whole and unchanged.
- A new PHONE size class, used only by the Mini: header, four lane strips, one box.
- The box has two states. GRIDS: RIFF · STACK · the velocity and gate grid · OUT. LANE: that lane's nine tabs in two rows, with random and lock in the tenth cell.
- HARMONY, settings and LOAD open below the header and fill the page.
- Fourfold's own targets build and behave exactly as before.

§1 THE PRODUCT
1.1 New app and extension targets pointing at the same source files as Fourfold's. No copies, no framework.
1.2 Product name: "Fourfold Mini Melodic Sequencer". Home-screen name: "Fourfold Mini". The audio unit's name in Fourfold's built format with the product name; report how it reads in AUM's list.
1.3 Bundle IDs in Fourfold's convention. Audio unit: type aumi, Fourfold's manufacturer, a new subtype. Propose the IDs and the subtype and mark them provisional until Paul confirms: they can never change once released. Never reuse Fourfold's subtype.
1.4 iPhone only (device family 1), Fourfold's deployment target. The app supports portrait only. The extension takes whatever size the host gives it (§3).
1.5 The extension offers one plug-in. No Controller entry.
1.6 MIDI: the same outputs (ALL, A–D) and input as Fourfold. The parameter tree is Fourfold's, unchanged, addresses included.
1.7 App icon, listing, price and screenshots are not in this ferry. Use Fourfold's icon set under its own name so it can be replaced.

§2 THE FEATURE SET
2.1 One value says which product is running (Fourfold or Mini Melodic), set per target at build time and read in one place. Everything below reads a feature set derived from it: drumMode, mix, ratch, cc, scenes, reel. All true in Fourfold; all false in the Mini.
2.2 The Mini never shows: the MELODIC | DRUM switch or anything of DRUM mode; the MIX tab and page; the RATCH, CC and SCENES tabs; the reel button and page; HARMONY's drum template; lane copy or compare if (g) finds they need the other cards. Hide, don't delete.
2.3 The engine doesn't read the feature set. A document that holds MIX values, ratchets, CCs, scenes or painted mutes plays them exactly as Fourfold does, and saves every field back unchanged.
2.4 The document format is Fourfold's, byte for byte. A preset or session saved by the Mini decodes in Fourfold with no conversion.
2.5 Factory presets: Fourfold's MELODIC ones. No DRUM preset is listed.
2.6 A DRUM document is not loaded in the Mini, and nothing changes when one is refused. Report every path (i) finds by which one could still arrive, and what the user sees on each; that is a DECISION for Paul, not something to invent.
2.7 The reel: if (k) says recording can be left off outside the engine, leave it off in the Mini. Otherwise leave it running and report.

§3 THE PHONE SIZE CLASS
3.1 A new class, PHONE, in the page layout function. The Mini uses PHONE at every size. Fourfold never uses it. FULL and COMPACT are untouched.
3.2 Safe-area insets come from the system. In a host there may be none.
3.3 Page: padding 6 leading and trailing, 6 below the top inset, 6 above the bottom inset; blocks 6 apart, top to bottom: the standalone transport row as built (app only); the header (§4); the lanes panel (§5); the box (§6), filling the rest.
3.4 Two variants by height. TALL: lane strips 74 tall. SHORT: Compact's 50 pt strips. Use TALL when the view is tall enough for every tab's card body and every grid to be whole in TALL; otherwise SHORT. Find both minimums with the harness sweep, as LAYOUT AT EVERY SIZE 1 does for FULL, and report them.
3.5 Below SHORT's minimum height, or below the narrowest width at which everything is whole, lay out at that minimum and scale to fit, centred, never above 1×, by layout-sizes 5.2's rule. A view wider than it is tall gets the same treatment. Report the scale at every size in test 5.
3.6 Widths from 375 to 440 flex: the lanes panel and the box take the page width, and views inside lay out at the frame they are given. If a built view's minimum is wider than the box at 375, report it as a DECISION; don't shrink text or controls.
3.7 Switching variant on a resize keeps the box's state, the selected tabs and the lane being edited.

§4 THE HEADER
4.1 One row, 44 tall, at the page width, contents 4 apart, left to right: the PLAY RIFF master, 44 wide; undo, 36; redo, 36; the status button (key, playing chord, MIDI lamp), taking the rest; LOAD, 36; settings, 36; the PLAY STACK master, 44.
4.2 The PLAY RIFF master's leading and trailing edges match the strips' PLAY RIFF buttons below it, and the PLAY STACK master's match the PLAY STACK buttons, in both variants.
4.3 Every control looks and behaves as built in HEADER V2 and HEADER STATUS. The status button drops its parts by its built fit steps; the key always shows. No logo. No MELODIC | DRUM switch. No reel.
4.4 The 36-wide targets are under the 44 floor in width: list them as FLOOR rows.

§5 THE LANES PANEL
5.1 Fill #141518, radius 12, four strips 3 apart, lanes 1–4 top to bottom. The strip is the restyled lane strip as built (COMPACT LAYOUT §4) and shows everything it shows there: hits, rests, riff and stack chip rows and lines, the rank line, the playhead, RATCH ticks and the CC trace if built.
5.2 TALL: panel padding 4. Strip 74 tall, radius 10, padding 3, contents 4 apart: a leading column 44 wide (the edit button, 24 tall; 3 below it, PLAY RIFF filling the rest); the steps, taking the remaining width; a trailing column 44 wide (the count, 24 tall; 3 below it, PLAY STACK filling the rest).
5.3 The count: hits, a slash, steps ("7/16"), 10 pt heavy, #AAB0BA, centred. Live.
5.4 SHORT: Compact §2.3's panel and strip exactly. Its lane chip is the edit button. No count.
5.5 Edit button: the lane number, 12 pt heavy, radius 7. Off: fill #25272C, number lane100. On: fill lane100, number #111214. A real button; its hit area is its column's width by at least 30 tall.
5.6 A strip whose lane is being edited takes Compact's selected look (the lane100 gradient and 1 pt inner stroke). No strip has it in GRIDS.
5.7 Everything else on a strip is as built: taps and drags on the steps, long presses, the PLAY buttons. Touching the steps never opens a lane.

§6 THE BOX
6.1 The built panel fill, radius 12, padding 6. Two states: GRIDS (the default, and the state on first launch) and LANE n.
6.2 A tap on lane n's edit button, when off, shows LANE n. A tap on the edit button that is on returns to GRIDS. One lane at most is being edited.
6.3 GRIDS. A tab row 40 tall: RIFF, STACK, the velocity and gate grid under its built label, OUT; equal widths, 3 apart, the built tab strip's look. Then 6, then the selected view at the full remaining frame:
 - RIFF and STACK as Compact §3.3 lays them out (rank labels, eight columns, eight rows, the % button and the rails), with ribbons, TUTTI, LOOP and CHANCE working as built.
 - The velocity and gate grid as built, with its footers.
 - OUT as OUT GRID §1–§5 at this frame. Its own panel's tab strip isn't drawn.
 The row must take a fifth tab later without a redesign.
6.4 LANE n. A 2 pt line in lane100 along the box's top inner edge. A tab strip of two rows, each 40 tall, 3 apart, five equal cells per row, 3 apart: row 1 POOL, EUCLID, RIFF, STACK, VELOCITY; row 2 GATE, RESETS, FILL, ALT, and a tenth cell holding the random and lock buttons side by side, 3 apart. If (c) finds a different set or order of MELODIC lane tabs, use the built set without MIX, in the built order, and report.
6.5 Tab looks: the built strip's, except the selected tab, which fills lane100 with its label #111214. Labels never shrink; truncate, and report the narrowest label's spare width at 375.
6.6 Below the strip, 6, then lane n's card body for the selected tab as built for the 2×2 layout, without the card's own lane strip, at the remaining frame. Pop-ups a card opens (RANKS, FILL POOL and the like) open inside the box as built.
6.7 The lane tab is shared by all four lanes, as the shared tab strip's is today. A tap on another lane's edit button keeps the tab and changes the lane.
6.8 Random and lock work on the card in view as they do on that card in Fourfold. Report what (h) found; if either needs the other three cards, that is a DECISION.
6.9 Which state the box is in, the lane being edited and the GRIDS tab are view state: not in the document, not in undo, kept across variant switches and across pages opening and closing.

§7 PAGES
7.1 HARMONY, settings and LOAD open as they do today (from the status button, the settings button and LOAD). In PHONE each fills the page below the header. One at a time, as built. The engine keeps running.
7.2 HARMONY: its sections as built, without the drum template, in one column at the page width. If they don't fit the height, split them with a segmented control at the top: KEY (with the MIDI IN strips), CHORDS 1, CHORDS 2. Never scroll. Report every frame, and chord grid cells against their floor.
7.3 Settings: its tabs and rows as built, at the page width.
7.4 LOAD: as built, at the page width, with LOAD PAGE HEIGHT's keyboard rules. Every text field stays visible while typing.
7.5 Any other page from (g): report whether it fits; hide it in the Mini if it doesn't. Don't redesign it here.

§8 VOICEOVER AND THEMES
8.1 Reading order: transport row, header, the lanes panel (a group "Lanes"; per strip the edit button, PLAY RIFF, the steps, the count, PLAY STACK), the box (its tab row, then its content).
8.2 Edit button: "Edit lane 2", with the selected trait when on. The count: "7 of 16 hits".
8.3 The box announces its state: "Grids" or "Lane 2". Tabs are a tab bar.
8.4 Every new view uses the app's colour tokens and reads in light mode. The hex values here are the dark theme's.
8.5 Demo mode's touch marks and the diagnostics bundle work as built; info.json says which product wrote it.

§9 TESTS (macOS target unless noted)
1. NOTHING SAVED CHANGES: every golden document, preset and scene gives the output captured in step (2), through Fourfold's targets and through the Mini's.
2. Fourfold's harness images at both references and in Compact are identical before and after.
3. Feature set: Fourfold has every feature; the Mini has none of §2.1's. No view in the Mini reaches a hidden feature.
4. Round trip: documents holding MIX values, ratchets, CCs, scenes and painted mutes load in the Mini, play as in Fourfold and save back byte-identical. A document saved by the Mini decodes in Fourfold.
5. PHONE frames at widths 375, 390, 393, 402, 430 and 440 by heights 667, 812, 844, 852, 874, 932 and 956, with and without insets, and at every host size (l) found: nothing overlaps or clips; TALL and SHORT are chosen as 3.4 says; the scale as 3.5.
6. The header's masters line up with the strips' PLAY columns in both variants.
7. A resize round trip TALL → SHORT → TALL lays out identically to a fresh TALL, with the box's state kept.
8. The box: edit on, edit off, lane to lane, tab memory, and state kept while a page opens and closes. None of it enters the document or undo.
9. Every MELODIC lane tab's card body and every GRIDS view is whole in TALL and SHORT at their minimums, or the exception is a DECISION row.
10. OUT in the box writes the same routing field as the POOL tab's outputs, with one undo step.
11. A DRUM document is refused without changing the session.
12. Harness: every state in layout-sizes 1.2 that exists in the Mini, in TALL at 402 × 874 and SHORT at 375 × 667, dark and light. Look at every image; findings rows as layout-sizes §3.
13. iOS: both Mini targets build; both Fourfold targets build. Existing tests pass; list any you change, with why.

§10 ACCEPTANCE (check each against this text before calling it done)
- The Mini installs on an iPhone as its own app and appears in AUM as its own plug-in.
- Four lane strips are always on screen, with PLAY RIFF on the left and PLAY STACK on the right, and their gestures work.
- The box opens on the grids: RIFF, STACK, velocity and gate, OUT.
- A lane's edit button shows that lane's nine tabs in its colour; the same button returns to the grids.
- Nothing of DRUM, MIX, RATCH, CC, SCENES or the reel can be reached.
- Every control is at its Fourfold size or larger until the view is below SHORT's minimum.
- A Fourfold melodic preset sounds the same in the Mini.
- Fourfold itself looks, plays, saves and loads exactly as before.
- Labels and values only.
- The work is on feature/mini-melodic, pushed, not merged and not shipped.

§11 DEVICE-OWED (one line each in Docs/euclideous-device-verification-debt.md, on the branch)
- Steps about 15 pt wide at 16 steps: drags feel right, and a single hit can be tapped on and off.
- The edit button is easy to hit without catching PLAY RIFF, in TALL and SHORT.
- It is obvious which lane the box belongs to, and how to get back to the grids.
- The header's 36-wide buttons are comfortable.
- OUT's buttons while playing.
- The Mini in AUM and one other host on an iPhone, at their usual plug-in sizes, and on a 375 × 667 phone.
- The app on a phone with a Dynamic Island: nothing under it or under the home indicator.

§12 REPORT BACK (in your reply)
1. Tests 1 and 2 first, with any difference at all.
2. The findings, with file:line.
3. The proposed bundle IDs, subtype and plug-in name, marked provisional.
4. TALL's and SHORT's minimums, and the scale at every size in test 5.
5. Every tab's and grid's size against its box in both variants.
6. Every DECISION as a one-line question, shortest first; every FLOOR row.
7. What (j) and (l) found.
8. Anything in this spec that contradicted the code, and the branch's last commit.

Out of scope: DRUM mode and a drums Mini; MIX, RATCH, CC, SCENES, the reel and the Controller on the phone; landscape layouts; iPad layouts for the Mini; moving presets between the Mini and Fourfold; any purchase, bundle or unlock; a built-in sound; Ableton Link; the App Store listing, icon, price and screenshots; any change to the engine or to Fourfold's own layouts; anything not named here. When done, update the status log and pending tasks on the branch.
```
