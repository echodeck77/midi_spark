# LANE STRIP TIDY — findings and plan

Ferry: `Docs/ferry-lane-strip-tidy.md` (Paul, 2026-12-26; pasted 2026-12-27). Branch `feature/lane-strip-tidy`, from main `cbb9acb5`. Read on main as it stood that night; paths are under `Fourfold/`. Short names: LSB = `Engine/LaneStripBands.swift`, LSBP = `UI/LaneStripBandPainter.swift`, PPB = `UI/PartPlayButton.swift`, DER = `Engine/Derivations.swift`, ELU = `UI/EuclidLaneUI.swift`, PAGE = `UI/EuclideousPage.swift`.

Paul approved the plan at the foot of this file on 2026-12-27, with its readings.

## Before starting (the ferry asks)

- **LIVE DISPLAY FIXES** is not in this repo: no text, no branch, no log entry.
- **DRUM RATCH LANES** is on main, nothing unmerged.
- **MINI MELODIC** is on main. Its session's `fix/drags-stop-and-light` was pushed and not yet landed: it touches PAGE (drags, one line in `partPlayButton`), ELU (+7) and DER (+20). This branch is built on main and rebased onto that one when it lands.
- **The SCENES slots' pictures** (on main since 2026-12-26, after the ferry was written) borrow the strip's rest colour through a test (`FourfoldScenesTests`, `LaneStripBandMetrics.stepFill`). They are not named in the ferry and keep their look, with a constant of their own.

## (a) Where the strip and its PLAY buttons are drawn

One chain serves every layout:

`laneCometRow` (PAGE:3629) → `laneCometRowBody` (:3632) builds `EuclidLaneBox` (:3675; ELU:175-253) with `partPlayButton` as `leadTile` (:3720) and `soloButton` (:3719) → `EuclidCometBar` (ELU:325) → `drawLaneStripBands` (LSBP:105), which hands a DRUM lane to `drawDrumLaneStrip` (LSBP:274).

- **The rails** are an overlay of `EuclidLaneBox` (ELU:230-252), `railH` 2: RIFF's along the top from `riffRailX` to `width − badgeReserve`, STACK's along the bottom from `leadReserve` to the right edge. A DRUM lane reads `playDrumOn` / `playSwapOn` (:235-236). They fade over 0.15 s and dim to 42 % on a solo-silenced lane.
- **The strip's frames:** `laneStripIsSlim` (ELU:547), `laneStripBandFrames` (ELU:549; LSB:220) → `LaneStripBandFrames` (LSB:204). `riffBandFrac` / `stackBandFrac` (ELU:207) are 0 or 1 from the plan's `riffPartOn` / `notesPartOn`.
- **The painter's input** is built inline (ELU:587; struct LSBP:22). MELODIC order (LSBP): glow :131, cells :140-165, ALT :175, CC :183, rank marks :190-214 (`laneStripDrawRankMark` :94), riff chips :220-229 (`laneStripDrawChip` :478), stack chips :234-257 (`laneStripDrawFooterChip` :442), the cap :262. The sounding ring is `laneStripDrawSoundStroke` :467.
- **The button:** `partPlayButton` (PAGE:4193-4245) works out on, sounding, the note chip (`partNoteChip` :4248, `drumPlayChip` :4268) and the name ("DRUM" / "KIT" by `nameOverride` :4201), in a 30 Hz `TimelineView`. `EuclideousPartPlayButton` (PPB:28): tile :189-199, pressed :196, the triangle `EuclideousPartPlayLampShape` (:10, :226-239), text :171-180, chips :147/:163 (they reuse the strip's two chip functions), touch area :61-95.

| Layout | Entry | Notes |
|---|---|---|
| FULL cards, landscape and portrait | `laneCard` PAGE:3800 → :3834 | row 44 |
| Compact | `compactStripRow` PAGE:2618 | same views; ground #1D1E22 with a lane gradient under the selected lane (:2577-2590) |
| Mini (iPhone) | `phoneLaneStrip` PAGE:15233 → `compactStripRow(tall:)` | SHORT = Compact's parts; TALL: strip 74, PLAY buttons 44 × 41 in `phoneStripColumn` (:15265); `riffRailX` (ELU:172, PAGE:3743) |
| Fourfold Controller, LANES | `aloneLane` PAGE:2148 → :2163 | rows 44 or 68 (`EuclideousLanesAlone`, `Engine/ControllerModel.swift:145`) |
| MIX card back (hidden) | PAGE:4047 | same row |
| Random mode cards (dev) | PAGE:4788-4789 | the two buttons only, `rail: false` (`UI/RandomModePainter.swift:61-94`) |

Separate copies, untouched (ferry 9.3): MIX v2's `EuclideousMixV2BandCanvas` (`UI/MixPanelV2Views.swift:354`) and v1's (`UI/MixPanelViews.swift:161`); SEQ's `FourfoldSeqModePlay` (`UI/SeqModeViews.swift:341`); the scene pictures (`Engine/ScenesPanelLayout.swift`, `fourfoldScenePictureMarks`). The lock card and the reel draw no strip.

Dead code met: `drawEuclideousStrip` (`UI/LaneStripPainter.swift:135`, no callers; `euclideousStripChipPaint` DER:11458 serves only it), `tileStrokePath` (PPB:203), the `railEdge` argument (passed PAGE:4238, never read), `laneTopRowFrames` (LSB:175, tests only), `stripHitColour(atPlayhead: true)`, `drawDrumRoleGlyph` (LSBP:422), `M.answerLineH`, `M.hitAlpha`, `M.tileFill` / `tileBorder`, `M.trackCornerRadius`, the grey off-chip branch (LSBP:497-499).

Pure sizes and colours: `LaneStripBandMetrics` (LSB:18-95), `laneStripBandHeights` (:103), `laneStripIsSlim` (:115), chip helpers (:233-272), `StackRankTuning` (:275), `stackRankColour` (:312), `stackRankLightColour` (:309), `stackRankInk` (:315), `rankSlotRect` (:327), `stripCellLook` (:349), `LaneRankBarTuning` (:357), `laneStripTickRect` (:369), `EuclideousPartNoteChip` (:559), `EuclideousDrumPlayChip` (:588), `euclideousDrumPlayChipFill` (:608). In DER: `EuclideousLaneCardMetrics` (:5273; `playButtonW` 44, `cometRowH` 44), `EuclideousCompactMetrics` (:5991), `euclideousCompactStripParts` (:6062), `EuclideousPartPlayLook` (:6194-6210), `euclideousPartPlayType` (:6219-6238), `stripHitColour` (:9805), `stripHitMidColour` (:9814), `riffMapColour` (:9816). `Engine/PhoneLayout.swift`: `EuclideousPhoneMetrics` (:15), `euclideousPhoneStripParts` (:114). `EuclideousStripPlan` is in `UI/LaneStripPainter.swift:42`.

## (b) Values in source that differ from the ferry's "today"

The same: strip 44 (`cometRowH`, DER:5274); rows 2 / 1 / 9 / 1 / 18 / 1 / 9 / 1 / 2 (LSB:91-108); MELODIC hits 31 with one part off and 44 with both (LSB:108, :223); chips at rest 78 % (`chipRestOpacity`), radius 3, 8 pt digits; the sounding ring 1 pt #F2F4F7 inset 0.5; slim under 12 wide on screen with chips 4 tall; a hit's gradient with a 3 pt lane bar; rests #27292E with a 1 pt white 3 % highlight; #3A3D44 under the playhead; a 2 pt #F2F4F7 cap; CC line 1, hit dots 3, playhead dot 4; stack numbers only where the rank set changes (LSB:127-138).

Different:

1. **Button on:** lane colour at 14 % (`runFillAlpha`) over the card and a 1 pt inner stroke at 50 % (`runStrokeAlpha`), inset 0.5, radius 7 (`tileRadius`) (PPB:195-197, DER:6201/6207). **Off:** #25272C (`tileRestFillHex`), no stroke. Pressed: #2B2D33 laid over.
2. **Note chip:** 24 × 9 on RIFF / DRUM, 25 × 9 on STACK / KIT (width = 44 − inset − triangle 7 − gap 3 − right margin 3; PPB:138-148). It stands in place of the word PLAY, right of the triangle. Digits 8 pt. It shows while the part is on, heard, the transport runs and a note-on has reached an output (PAGE:4249, :4269).
3. **Labels:** RIFF and DRUM 10 pt, 0.08 em; STACK and KIT 9 pt, 0.05 em; leading inset 7 (riff) and 6 (stack); #F2F4F7 on and off. PLAY: 7 pt, 0.84, #AAB0BA. Triangle 7 × 7.5; on: lane colour, 100 % while a note sounds, else 55 %; off: a 1.1 pt #AAB0BA outline (DER:6231-6236, PPB:229-235).
4. **Rails:** lane colour at 100 %. RIFF's runs from the button's OUTER edge, over the button, to the last step's far edge; STACK's from x = 48 through the STACK button's outer edge (ELU:238-243). Hence the notch.
5. **Chip digits:** riff always #141518 (`chipInk`); stack #16171A on ranks 5 to 8 and #E4E6EA on 1 to 4 (`stackRankInk`, LSB:315-318); a REPEAT chip's digits take the chip's colour.
6. **Several voices:** a segment under 4 wide collapses to one chip at the lowest rank (LSB:261-267).
7. **Slim chips:** 60 % / 100 % opacity, radius 1, no ring (LSB:47-50).
8. **Hits:** corner radius a constant 5 (`cellRadius`). Colours are OKLCH: dark L 0.46, C 0.10 at the lane's hue; mid a 50 % OKLCH mix of the lane colour and dark (DER:9777-9814). The playing hit: lane colour → mid, with a glow of the lane colour at 40 %, blurred 10.
9. **Rank marks:** slot (hit − 5) ÷ 8 = 1.625 in an 18-tall hit; a filled bar max(1, slot − 0.5) tall, radius 0.5; riff inset 2 a side (1 under 12 wide), stack inset 4 (3); at rest the part's colour at 50 %, #F2F4F7 while sounding. CLARITY 4.5's outlines need a slot of 4, that is a hit 37 tall; the tallest possible is 36, so they never draw.
10. **DRUM lanes:** rows stay reserved whatever is off (`riffPartOn` / `notesPartOn` forced true, PAGE:3535-3536); only the rails follow the PLAY states, and the KIT rail follows PLAY KIT, not SWAP | LAYER. The main drum's pill: lane 25 %, radius 4, width max(16, 7 a digit), 11 pt digits, #F2F4F7 ink (they overflow the 9 pt row); playing: #F2F4F7 with #0D0F14 digits (LSBP:371-388). The bottom bar: the lane's colour on steps the drum was sent this pass, #F2F4F7 while it sounds, none otherwise (LSBP:326-329).
11. **Light mode today:** button on = ink at 14 % plus an ink stroke (`accent.opacity`, not a role); rails, bottom bars and the glow ink; hits fill 2 → fill; the playing hit ink → fill 2; rests rest B (#DFE2E7); under the playhead rest A (#D3D6DC); cap and ring #15171C. Tokens: `FourfoldLaneTone.light` (`Engine/StyleTokens.swift:107-112`), ink / fill / fill 2 / wash: red AB4140 / FDB1AB / FFC7C3 / FFDFDD; blue 0073A2 / 8AD2F9 / ADE0FC / D2EDFC; yellow 8C6000 / E1C482 / EBD5A7 / F2E7CE; green 3A7B20 / AAD69D / C3E2B9 / DDEED8.

Comments out of date: LSB:101 ("hC 19 / 31.5") and LSB:10 ("hH 10 / hC 20, slot 1.375").

`LaneStripBandMetrics` today: headerRatio 0.2; rowGap 1; railH 2; chipRadius 3; chipLabel 8; chipLabelAdvance 0.6; chipRestOpacity 0.78; chipInk #141518; soundStroke #F2F4F7; inkStrokeMinH 12; chipLabelCapRatio 0.72; slimCellW 12; slimBandH 4; slimChipRadius 1; slimRestOpacity 0.6; tickH 2; offChipStroke #3A3D44; offChipLabel #5A5E66; emptySlotFill #2B2D33; stepFill #27292E; playheadStepFill #3A3D44; bottomBarH 3; cellRadius 5; restHighlight #FFFFFF at 0.03, 1 tall; glowBlur 10; glowAlpha 0.40; slotPad 1; outlineStroke 1; outlineRadius 1.5; slotInsetTB 0.4; riffInset 2; stackInset 4; riffInsetNarrow 1; stackInsetNarrow 3; narrowCell 12; slotFallback 4; barMinH 1; barRadius 0.5; ccLineAlpha 0.20; ccHitDotAlpha 0.35; ccPlayheadDotAlpha 0.55; ccHitDot 3; ccPlayheadDot 4; ccSamplesPerStep 8; ccInk #F2F4F7.

Literals still unnamed in the painters: LSBP:81 (CC line 1), :178 (ALT outline), :279-281 (0.42), :332-336 (kit ring), :343-349 (strike dots), :372-385 (drum pill), :396-407 (kit chip), :469-471 (ring insets), :490 (hollow dash); LSB:336, :610; PPB:96, :134-140, :183-184, :197; DER:6231-6236; ELU:241/245.

## (c) What else the strip draws (kept as built, ferry 9.2)

- **Playhead glow** (LSBP:131-139; drum :284-292).
- **CC trace** (`laneStripDrawCC`, LSBP:76-89): shows with STRIP CC on and a lane that can emit (PAGE:3650-3670).
- **ALT:** a 1.5 pt #F2F4F7 inner outline on alt hits while running (LSBP:175-180).
- **FILL:** only the playhead cell changes (`fillPlayheadFlash`, LSBP:122-128); no region mark.
- **GATE OFF:** 42 % on a withheld riff chip and mark, a played stack chip hidden and its predicted one dimmed; the hit dims only when no part plays on it (LSBP:153, :198-251).
- **The three dims:** solo-silenced (strip and rails 42 %, ELU:217/:248), muted (canvas 42 %, ELU:717), both parts off (hits only, `cellDim`, ELU:575).
- **REPEAT:** a hollow chip with a 1 pt dash [3,2] and a label in the map colour (LSBP:489-491). **TIE** draws as a plain hit; there is no tie mark.
- **Unpredicted stack slot:** a flat #2B2D33 rect, radius 3 (1 slim), no label (LSBP:252-253).
- **A reader lane's source colour** on its chips and riff marks (LSBP:196, :224). **POLY:** extra riff marks in the cell. **PING-PONG:** one leg at a time.
- **Lock** (dev): a dashed outline and a 34 × 34 badge between the strip and the STACK button (ELU:215/:221). **ANSWER** (hidden): a 2 pt line in the source lane's colour along the bottom (ELU:216).
- **The hold swell:** the row at 1.07× after 0.3 s (ELU:264-266). Untouched (LIVE DISPLAY FIXES §10).
- **DRUM lanes:** RATCH's ticks in the two chip rows on the RATCH tab (LSBP:358-369; `Engine/LaneRatchetUI.swift:82-87`); extra-strike dots along a cell's top (LSBP:341-351); the Controller's slim bar for a number too wide (LSBP:379-382). Held drum selectors have no look of their own.

Possible fault met, not changed: the CC trace's top edge is set at y = 10 where the hits start at y = 13, and it ignores `cellsY` (ELU:568).

## (d) DRUM lanes today

The drum strip paints what was SENT (STRIP OUTPUT, 2026-12-09), in three layers (LSBP:294-299): the pattern's cells, what each part sent this pass (`drumOut`), what sounds now.

- **PLAY DRUM off:** `drumDim` 42 % on the bar and the top number, but nothing is sent, so neither shows; the top rail fades; the row stays reserved; the cells keep full strength unless both parts are off.
- **PLAY KIT off:** `swapDim` 42 % on the ring and the kit's number, in practice absent; bottom rail hidden; row reserved.
- **SWAP | LAYER off:** no kit notes; the KIT button inert at 42 % (PPB:96); the rail still follows PLAY KIT; row reserved and empty.
- **A kit drum on a rest or on a hit it takes:** the same dotted ring, 1.5 pt (1.25 slim), white at 80 %, dash [0.01, 3.25], solid white while it sounds (LSBP:331-337). Its number below: a chip with #2A2D34 fill and a 1 pt lane ring at 60 %, radius 2, 7 pt (LSBP:390-409, `euclideousSwapChipFrames` DER:13807).
- **Not painted any more:** SWAP's hollow hit, LAYER's white border, the vacated hit, the role glyphs, the predicted `drumChip` / `swapChip`. They are still computed (DER:11481-11595).
- **Lingering marks:** a part switched off keeps its sent marks for a pass and a step (LSB:675-690).

## Where the text and the code disagree, and what is built (approved)

1. **7.2:** white band while the hit sounds, main drum or kit; none at rest. The lane-coloured "sent this pass" bar goes; the number over the hit still says it.
2. **7.6:** "kit drums as built" is the sent-note look of (d). Kept exactly.
3. **4.5:** the built collapse under 4 wide stays, with "no digits under 5.5" added.
4. **2.3:** the note chip keeps its place beside the triangle, at 20 × 10, 6.5 from the trailing edge, the same on both buttons.
5. **Random mode's buttons** (dev) show the band too: it is part of an on button.
6. **Test 3's rank split** is what the contrast function must give; another split is reported, the function kept.
7. **Test 7:** nothing measures frame cost today; a DEBUG-only timer round the strip's draw call, read on the picture stage.
8. **7.4 and the masters:** a MELODIC lane's row and rail also go when its header master is off (PAGE:3536). DRUM lanes do the same with the DRUM and KIT masters.
9. **Test 5:** nothing in the app can hold a beat (the playhead is `anchor + elapsed × tempo ÷ 60`, ELU:485), so a playing strip never shows the same frame twice. The pictures come from a stage with hand-made states, plus stopped shots of the real page.

10. **8.4's "1.5:1 or more against the rests"** (found while building, 2026-12-27): by WCAG's measure each resting gradient's LOWER colour is 1.5:1 or more against rest cell B (#DFE2E7), and so are the playing hits; the UPPER colours are 1.50, 1.41, 1.44 and 1.38:1 (lanes 1 to 4). The ferry's values are built as written; `LaneStripTidyTests.testLightMode` holds them and says so.
11. **A reader lane's riff marks** carried its source lane's colour (RIFF SOURCE §9). By 6.5 a resting mark is #0D0F14 at 50 % whatever the lane, so that colour now shows on the reader's chips only.
12. **6.7 "its dots become 2 across":** both of the CC trace's dots, the one at each hit (it was 3) and the one at the playhead (it was 4).

13. **2.3 "so both margins match"** (found on re-reading the built code against the text, 2026-12-27): in source the triangle's centre is 15.2 below a 44-tall button's top (15.7 on STACK and KIT), so a 10-tall chip centred on it has 10.2 above it, not the 6.5 it has at the trailing edge. Built as the text's own numbers say: 20 × 10, ending 6.5 before the trailing edge, centred on the triangle's height. The triangle, PLAY and each name's line stay exactly where they are.
14. **A soloed-out lane** (9.1, as built): the strip and the rails along the row dim to 42 %, as they did. The band is the button's own edge and the buttons never dim (COMPACT 4.2), so the band stays at full strength; before, the stretch of rail over the button dimmed with the rest.
15. **2.3 against the built fit rule** (the first pictures, 2026-12-27): a chip hid a digit wherever it was "narrower than the label + 2", which left a PLAY button's chip of three voices blank in its 6-wide segments, though 2.3 gives it 8 pt digits. A segment's digit now follows 4.5 alone: none under 5.5 wide. A chip of one voice keeps the built rule (it never bit: such a chip is 10 wide or more off a slim lane).
16. **7.2 against 7.6:** "while a hit sounds, main drum or kit" is taken as a HIT's band. A kit drum on a rest keeps its built look alone (its edge turns solid while it sounds), with no band.
17. **5.2 "keeps its built fill and glow":** the playing hit's top colour and its glow are the card's own tint, as built, and not the lane's colour written as a hex (they differ by less than one level of a channel, since the tint is given as fractions).
18. **6.6 "the hit's mid colour":** the middle of the hit as it is drawn at that moment: the playing hit's own on the playhead, and dimmed over its ground on a hit no part plays. On a resting hit it is lane100 × 0.69.
19. **SWAP | LAYER off, or the header's master off, with the lane's own PLAY on:** the row and the rail go (7.4, and the plan's reading 8); the button keeps its own on look, fill and band, faded as built (42 % inert, 40 % under an off master).
20. **A TALL strip on the phone (the Mini):** PLAY RIFF stands under the edit button, so its band is on the button's own top edge, 27 below the strip's, and the riff's rail starts at the steps as it did. They cannot meet there. PLAY STACK's band and rail meet as everywhere else.
21. **4.5 "space the digits inside the ring so none touches it":** a digit is centred on its own segment, unless that would bring it to the ring; then it moves inward until its box is half a point inside the ring's inner edge (`LaneStripTidy.digitCentre`). It bites only in the tightest chips (three voices in 6-wide segments: a PLAY button's chip, and a row's at 12 steps on a card), where the two outer digits move by 0.9. The same at rest, so a digit does not move as its chip starts to sound.
22. **Test 7, the frame's cost.** Nothing measured it; the stage's `cost` page does (four lanes at 16 steps on a card and four in Compact, both parts, two voices, the clock running; a DEBUG timer round the painter; Debug build, iPad Air 11-inch (M4) simulator; three runs of 20 s, about 9,600 draws each). Today's look: 651 µs a draw (650.7, 655.3, 646.9). The branch as first built: 720 µs (711.0, 729.7, 719.8), higher, because 4.4 puts a number on every stack chip (sixteen more texts a frame). After the cure: **439 µs** (441.2, 440.2, 435.3). The cure: the plain rests are one fill and the resting hits one fill; a hit whose marks all rest gives them to fills shared with the other such hits; one draw resolves each (digit, size, ink) once. The picture is the same but for the antialiased pixels on curved edges (under 6 % of a strip row's hit pixels, by at most 34 levels of 255).
23. **Test 5's pictures are the stage's own.** A simulator's screenshot of the landscape harness app on an upright iPad is scaled to 1.39 pixels a point, too coarse to judge half a point by; the first BEFORE set was taken so and is replaced. The stage now writes its window at the screen's own pixels (two a point, sRGB), and both sets are taken that way.
24. **A slim DRUM lane's numbers** (16 steps in Compact) overlap each other and their hits, as they did before: 7.3 leaves the digits as built and a slim lane's rows are 4 tall. Not changed.
25. **Not this ferry's, found beside it (the Controller session, 27 December):** on iPadOS 17.5 a lane strip follows no drag that begins after the finger has rested on it for 0.3 s; the cause is the 1.07 swell on the box that holds the gesture pad. That is a gesture and LIVE DISPLAY FIXES §10's swell, both out of this ferry's scope, so the branch leaves it. It is Paul's DECIDE in `Docs/pending-tasks.md`.
26. **3.1 amended by Paul after the landing (27 December, evening):** "it would be nice to have the bottom and top bars of the Euclid lanes to match the bar on the button … Maybe some gradient could make it look like the bar is emitting from the button." Of five mock-ups (`Docs/lane-strip-tidy/mock/`) he picked D. A rail now begins in its button's band colour (lane100; in light the band's own light colour) and eases to "lane 42 %" (light: fill) within the first 40 % of its length, fastest beside the button (1 − (1 − u)², laid out in eight straight pieces); from there on it is as 3.1 says. `LaneStripTidy.railStops` gives the colours, `EuclidLaneBox`'s rail overlay draws them as a gradient. The 40 % is of the rail's own length, so the bright stretch is shorter in a narrow row. Frames, the on and off fade and the soloed-out dim are as they were; rows that draw the old rails (no ground given) keep them.

Also: the scene pictures keep their look; the CC trace's top edge and the dead code are reported, not changed; "lane N %" mixes are per 8-bit channel, rounded, so the ferry's hexes are the tests' expected values.

## How it is built

- **A pure look layer,** `Engine/LaneStripTidy.swift`: every new number a named constant; "lane 20 %" and "lane 42 %" on a given ground; a chip at rest (26 % towards its ground); ONE digit-ink function by contrast for every chip (`digits(on:)`, and `lightDigits(on:)` in light); the hit's gradient; the radius by step width; the rank marks' rects and when a ring separates them; where a segment's digit stands; a DRUM lane's rows (`drumRows`); the main drum's pill and digits. Painters only fill what these return. Proofs: `LaneStripTidyTests`.
- **Ground:** the page tells the row which ground it sits on (`laneCometRow(… ground:)`): a card (#17191E), or #1D1E22 for a Compact strip, the phone's and the Controller's LANES. The mixes are computed solids, so each ground has its own hexes.
- **Light mode:** every tidy colour is a PAIR, dark and light, with its strength in each (`LaneStripTidy.Pair`, drawn by `Color(tidy:)`, which is `Color.fourfoldThemed(dark:light:)`). Nothing falls back to the lightness mirror and no view asks its mode. (The plan had meant table entries in `fourfoldLightTable`; pairs need no entry and cannot collide with a hex another role owns.) The playing hit's top colour and glow are the card's own tint, as built, with the ferry's light value beside it (`Color.fourfoldLaneThemed(_:light:)`).
- **DRUM rows:** `EuclideousPage.laneStripPlan` gives a DRUM lane's `riffPartOn` / `notesPartOn` from `LaneStripTidy.drumRows(line, drumMaster:, kitMaster:)` where it forced `true`; the bands collapse as a MELODIC lane's do, the rails read the same two flags, and the drum painter's numbers and RATCH ticks ask whether their row is there.
- **The buttons:** `EuclideousPartPlayButton(lane:ground:)`; with a lane it draws the tidy tile (`EuclideousTidyTile`: square corners on the part's edge), the band, one name size and the 20 × 10 chip. Without (no caller today) it is as built.
- **The frame's cost:** `LaneStripFrameMemo` (one per draw of a strip: resolved digits, chip colours) and the shared fills in `drawLaneStripBands`; `LaneStripTidy.chipPairs` is a table.
- **Pictures:** the harness stage `Scripts/fourfold-harness/Harness/StripStage.swift` (`run.sh --strips m8|m12|m16|drum|x [--light]`; `--strips cost --strip-probe` for test 7) mounts the real `EuclidLaneBox` and PLAY buttons with hand-made plans, notes and a clock at tempo 0, and writes its own picture.

## Tests and tooling met

- **Pinned yesterday's looks; none needed changing** (test 8): `LaneStripBandsTests`, `LaneStripClarityTests`, `PartPlayButtonTests`, `PlayButtonsAmendmentTests` and `LightModeTests` read constants and pure functions that still stand (`LaneStripBandMetrics`' older values, `rankSlotRect`, `stripCellLook`, `laneStripFooterLabelled`, `euclideousPartPlayType`, the light table's strip entries); the strip no longer draws from them, and the scene pictures still do (their rest colour). They say what the look WAS; the new look's own tests are `LaneStripTidyTests`. The one existing test changed is `FourfoldReferenceCaptureTests`: it gains `<layout>-<mode>-parts-off`, taken last.
- **Pin frames and must not change:** `PlayButtonsAmendmentTests` (`testTheFramesAtEveryLayout` :26, `testTheReferenceNumbers` :70, `testTheStripReservesTheSameBandsEverywhere` :86), `LaneStripBandsTests` (`testBandHeights` :12, `testPartAwareCollapseAndBandPositions` :27, `testTopRowFramesAndChipSlotsMatchCells` :75), `CompactLayoutTests.testStripParts` :70, `PhoneLayoutTests` (:145-160, `testTheMastersStandOverThePlayColumns` :224), `FourfoldControllerTests` (`testTheLanesFrames` :240, `testEveryFrameAtEveryHostSize` :409), `LaneRatchetTabTests` :134.
- **Nothing sounds different:** `run.sh --golden` and the diff; `PresetGoldenTests.testEveryDocumentRendersTheSameMessageStreamAtEveryWindowSize` :135; the as-saved pins `OutGridAsSavedTests` :201/:212, `DrumRatchAsSavedTests` :179, `GateModesAsSavedTests` :197-221.
- **Pictures:** `reference-captures.sh <dir> [dark|light]` (`FourfoldReferenceCaptureTests`: 1190 × 726, 814 × 1102, Compact 900 × 600 by `-fourfold.compactMode always`; stopped; `ONLY=`, `TIMES=`); `appearance-captures.sh`; `screenshots.sh` (`--autoplay`); the harness app's Controller stage (`Scripts/fourfold-harness/Harness/ControllerStage.swift:3-9`, `run.sh:116-119`). The app takes `--fresh`, `--autoplay`, `--window-size=WxH`, `-fourfold.appearance 0/1/2`, `-fourfold.compactMode off/auto/always`; no argument names a document or a beat. A prepared session works only as `Library/Application Support/Fourfold/session.state` (`Scripts/appstore/capture.sh:26-32`).
- **The seam for a stage:** the playhead, the note feed and the plan are plain parameters of `EuclidLaneBox` (ELU:76, :93-97); `EuclidLiveClock(tempo: 0, playing: true, anchor: (k + 0.5) × sub)` holds the playhead on step k. `EuclideousStripPlan` needs five fields (`UI/LaneStripPainter.swift:42-86`); `EuclideousStripHit` is all defaults (DER:11466-11487).
- **Frame cost:** no signposts, no XCTest `measure`, no harness option.
- **Guide pictures that show a strip:** `lanestrip.jpg`, `lanestrip-drum.jpg`, `overview.jpg`, `overview-drum.jpg`, and every `card-*.jpg` (the card's top row). Out of the ferry's scope; retaken on 27 December, after the landing (log of that day).

## Build order

1. This file and the ferry text; frames pinned from unmodified main; the picture stage; pictures of today's strip in test 5's states.
2. §1 to §3: rows, buttons, rails.
3. §4: chips.
4. §5 and §6: hits, rests, the playhead, rank marks, CC dots.
5. §7: DRUM lanes.
6. §8: light mode. Then the records on the branch.

Before the last push: the full unit suite once, the golden diff, the Mini's and the Controller's UI tests, the stack-budget test. One build at a time on this Mac.
