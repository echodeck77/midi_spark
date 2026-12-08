# VELOCITY TAB V2 — §0.1 findings (2026-12-08)

Ferry: `Docs/ferry-velocity-tab-v2.md`. Base: `feature/drum-riff` @ `a2947fd0`. Line numbers are taken at that commit. R: is
`Fourfold/Engine/Router.swift`, D: is `Fourfold/Engine/Derivations.swift`, EP: is `Fourfold/UI/EuclideousPage.swift`.

**VELOCITY GRID has landed.** All seven steps are on `feature/drum-riff`. Paul also asked for that branch to be merged to main
(2026-12-08), so **main == feature/drum-riff == `a2947fd0` today**. This ferry's work goes to `feature/drum-riff` only.

## (a) The VELOCITY tab as built
- One view serves both lane types: `drumVelTabContent` (EP:7004). It is mounted for `.riff` on DRUM lanes and for `.velocity` on
  MELODIC lanes. Names come from `euclideousVelPartName(drum:second:)`; the note from `drumVelNote` (EP:~7024).
- Frames: `euclideousDrumVelTabLayout(width:height:)` (D:15292), with k = 0.53. The layout is:
  - two full-width blocks, one above the other, 5 apart, padding 4 × 7;
  - a 14-tall strip row (name/note 9 pt, bar 4 tall, value 13 pt);
  - LEVEL and ACCENT horizontal rows (track 32 at the references, growing to 44, floor 20; thumb 9 wide; value 15 pt; key 9 pt);
  - 6 below the blocks, a buttons row 40 tall: two buttons, each with a 52 × 32 tile, the name, a rate summary and an 8-wide chevron;
  - an open grid that replaces the body: a well with eight bars and velocity numbers, MOVE 34, steppers 33 (four cells, 4 apart).
- Frames per layout (tab area W×H, then blocks, LEVEL/ACCENT track, buttons):

| layout | area | block | track | button |
|---|---|---|---|---|
| landscape ref 1190×726 | 360.7×233.0 | 360.7×91.0 | 247.7×32 | 177.8×40 |
| portrait ref 814×1102 | 367.0×233.7 | 367.0×91.3 | 254.0×32 | 181.0×40 |
| Pro 11 1210×834 | 367.3×287.0 | 367.3×118.0 | 254.3×44 | 181.2×40 |
| Air 13 1366×1024 | 419.3×382.0 | 419.3×165.5 | 306.3×44 | 207.2×40 |
| Pro 13 1376×1032 | 422.7×386.0 | 422.7×167.5 | 309.7×44 | 208.8×40 |
| Pro 11 portrait 834×1210 | 377.0×269.7 | 377.0×109.3 | 264.0×39.7 | 186.0×40 |
| Air 13 portrait 1024×1366 | 472.0×321.7 | 472.0×135.3 | 359.0×44 | 233.5×40 |
| Pro 13 portrait 1032×1376 | 476.0×325.0 | 476.0×137.0 | 363.0×44 | 235.5×40 |
| compact ref 730×594 | 456.0×239.0 | 456.0×94.0 | 343.0×32 | 225.5×40 |
| compact 1366×1024 | 709.0×669.0 | 709.0×309.0 | 596.0×44 | 352.0×40 |

- The tab area is already the area below the lane strip, at the card's existing gap. The card sizes come from
  `DrumKitTabCardTests.cardAreas()` (`Tests/DrumKitTabTests.swift:161`).

## (b) EVERY fields and the column function
- The type is `EuclideousDrumRiffEvery` (`Models.swift:2112`), cases S16 · S8 · S4 · S2 · BAR, with `unitSixteenths`.
- The fields:
  - `drumRiffEvery` (`Models.swift:993`; the DRUM walk's EVERY is still this field, not a drumVel* one);
  - `kitRiffEvery` (:1007);
  - `riffVelEvery` (:1027);
  - `stackVelEvery` (:1033).
- Readers:
  - snapshot bake (`SnapshotBuilder.swift:565`, `:580`; `Snapshot.swift:350`, `:424`, `:439`);
  - engine: `euclideousDrumWalkVels` (R:450) and `euclideousMelWalkScaled` (R:426);
  - UI: `drumWalkLiveColumn` (EP:7040), the EVERY segments (EP:7237), the cycle readout (EP:7223), EP:7358, EP:7564;
  - the footer (EP:12036 / 12052) and the strip's per-hit velocity (EP:3205).
- Column: `euclideousDrumWalkColumn(positionSixteenths:unit16:…)` (D:14975), k = floor(p ÷ unit) and then `euclideousRiffColumn`.
  `EuclideousDrumWalk.column(atMusicalBeat:…)` (D:15234) anchors at `euclideousAllRestartAtOrBefore`.

## (c) Effective rate, step length, step index
- No function is named "effective rate". The engine's step length is `sub` (R:3895):
  `(borrowing COPY/FILL ? sourceRate ÷ 2^SPEED : lane rate) ÷ drumRateMult`.
  - The lane rate is `L.rate?.beats ?? euclidRateBeats`.
  - `drumRateMult` = the DRUM RATE pad (×¼…×4) on DRUM lanes. It is quantized to a beat: `euclideousDrumRateApplied` is adopted when a
    window enters a new host beat (R:6733) and reset to 1 at a run start (R:2877).
  - Inside a FILL region the step is `sub × rateStepScale` = sub ÷ m (R:4208).
  - The UI's division rate is `euclideousStripDivisionRate` (D:11259); unset reads 1/16.
- Step lengths (`ArpRate.beats`, `Models.swift:3117`), in sixteenths:

| rate | 1/1 | 1/2 | 1/4 | 1/8 | 1/16 | 1/32 |
|---|---|---|---|---|---|---|
| plain | 16 | 8 | 4 | 2 | 1 | 0.5 |
| D | 24 | 12 | 6 | 3 | 1.5 | 0.75 |
| T | 32/3 | 16/3 | 8/3 | 4/3 | 2/3 | 1/3 |

- Step index: `iterateTicks` (R:2494) walks `tick = floor(musicalBeat ÷ sub)` (R:~2520), and a tick's beat is `tick × sub`
  (`mTickBeat`). The step index is therefore absolute from musical beat 0. The ALL reset and restarts move the walk origins
  (`euclideousLaneChainTick`, D:7261), not the tick grid.

## (d) Note paths and the gates (R: unless marked)
- In every path the velocity is fixed per hit BEFORE the output loop.
- Gates:
  - lane mute/solo `lanesSeqMuted`: decided at :4217, applied in `emitHit` at :5539;
  - part solo: `soloPartBits` (:4672), dropped at :5568–5600;
  - output mute: `emitOneOutput` :2187 returns -1, also flood at :2193 and kitVel 0 at :2205;
  - the live publish (:2211) comes after all of them.
- DRUM main: walk velocity at :5224–5226, `mainVel` :5271, note added at :5273. Drum CHANCE comes after (:5362–5370) and marks the
  pitch silent (:5442).
- DRUM swap / layer: KIT walk, :5276 (`hitSwapWholeNote` / `layerSwapNote` decided at :4133; SWAP suppresses the main, :5268).
- FILL (DRUM lanes, :5250): MAIN and 3RD take the DRUM walk, 2ND the KIT walk (:5257–5262); the LAND third outside a region takes
  `mainVel` (:5278). MELODIC FILL has no drum picks; its notes carry the RIFF/STACK walk through `altRiffVel`/`altNotesVel`.
- ALT (:4312–4328) changes only the MIX/ALT VEL multiplier, the note, the gate and the outputs, never which walk.
- Emitter RATCH: strikes at :5834–5885 copy `pitchVel` (k = 0 is the first strike). The counter is per OUTPUT (D:12970). The mask
  ratchet works the same way (:5888–5950).
- MELODIC riff: RIFF walk at :4333, before riff CHANCE (:4873 POLY / :4936 MONO).
- MELODIC stack: STACK walk at :4334, before stack CHANCE (:5097). The GAP path (:6449–6500) checks `lanesSeqMuted` before velocity
  and CHANCE per voice (:6490), then calls `strikeChord` directly: no `emitHit`, no RATCH, no part-solo check.
- NOTE mode: `hitVel` :6373; checks only `xf.muted` (no lane solo/part solo, pre-existing).
- ANSWER TRADE: the destination's walks at :6044 / :6052, then `emitHit(asLane:)` :6067.
- DRUM POOL HOLD (:5229–5238): cell 0 takes the DRUM walk, ranks 1–8 the KIT walk.
- "Actually sent" is known only per output per strike (`emitOneOutput`'s return, :2180). `emitArtic`/`strikeChord` return Void, so
  nothing reports back to the hit.
- Knowable before velocity: `lanesSeqMuted` and part solo (constant per window). CHANCE is deterministic, but riff/stack CHANCE needs
  the column chosen during the gather.

## (e) The melodic riff's hit-advanced walk
- It is DERIVED, not counted. `advOrd` comes from `localT = tick − originTick` and `chains.hitsBefore` (D:7247–7287): pattern hits
  since the origin (song position 0, a lane restart, an ALL reset).
- A locate or loop lands exactly on the closed-form value for the new position; nothing "returns to 0" except at a restart or ALL
  origin.
- Transport start resets only display state (R:2853).
- The existing stateful counters (ratchet, emitter velocity, CC, canon history, drum live) reset at:
  - the transport edge (R:2846–2883, `resetEmitterRatchetOrigin()` R:510);
  - a load (`sceneFlush`, R:2913–2921);
  - `reset()` (R:1608);
  - a locate/loop jump (R:2425: `abs(mStart − echoPrevMEnd) > S` → `resetEmitterRatchetOrigin()`).

## Where the spec meets the code (reported)
1. **§2.2 vs (e):**
   - "c returns to 0 on transport start, locate, loop jump and an ALL reset, as the melodic riff's hit walk does": the riff walk does
     NOT return to 0 on start, locate or loop. It is a pure function of the position (hits since its origin).
   - Counting only SENT notes (after CHANCE, mutes, solo) cannot be derived from time, so it has to be a stateful counter. That is a new
     sanctioned accumulator under invariant 2, reset with the ratchet counters.
   - **DECIDE (Paul).**
2. **"A note … then c increases by 1"**: a MELODIC hit can send several notes of one part at once (POLY riff, stack VOICES/chords),
   and they share one velocity today. **DECIDE: does c count per strike (one advance per hit) or per note?**
3. **§3.4 value column 62 × 0.53 = 33**: "ACCENT" at the 9 pt floor (11 × 0.53 = 5.8 → 9, heavy mono, 0.12 em) measures 40, so the
   value column is 40 (the floor applied). Every layout still fits:
   - landscape ref: track 26 × 156;
   - 2 × 2 controls cell 79.7 × 33;
   - rate segment 30.7 × 20 ("1/16" 23 wide).
4. **§2.1 STEP**: the engine's step is `sub`. Choices made, to report:
   - a DRUM lane's RATE pad scales the step at the next host beat, as the lane's own clock does;
   - FILL regions don't change the walk's step;
   - a borrowing lane uses its borrowed step.
   - A rate change recounts from the anchor at the new length, so the column JUMPS to floor((beat − anchor) ÷ newStep) × s mod n.
5. **(d)** The GAP-stack and NOTE-mode paths skip part solo, and NOTE mode skips lane solo (pre-existing). HIT counts what they
   actually send.
6. **§2.4**: a HIT walk's column can't be derived on the UI side, so the engine publishes each walk's column as a live word (8
   nibbles). The grid-button playhead, live velocity and the footer read it for HIT; STEP and the time rates keep the shared pure
   function.
