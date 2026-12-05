# DRUM RIFF ferry — findings (map of the code before any edit)

Ratified by Paul 2026-12-05 ("Fourfold RIFF · drums" canvas). Feature branch `feature/drum-riff`
off main `82b72956`. This file is the §0 pre-build map the ferry asks for; it audits against the
raw ferry text. Fourfold only; `AUExtension/` (8×8 State) is frozen.

## Summary of the feature
On a DRUM lane the riff becomes a **dynamics / accent track** (a 909 Total Accent with 8 levels).
Each lane reads the one shared riff on the **host clock** at its own note division (EVERY =
1/16·1/8·1/4·1/2·BAR). The riff's rank (1–8) at the current column sets the hit's ladder rung,
scaled into a per-drum MIN–MAX range; MIN above MAX flips the shape. The second drum (SWAP/LAYER)
has its own range. Each lane opts IN/OUT. Direction and LEN reuse the riff's own fields.

---

## (a) The RIFF tab as built on DRUM lanes today
- Entry: `Fourfold/UI/EuclideousPage.swift:4433` `case .riff → riffTabContent`.
- **DRUM GATE** `EuclideousPage.swift:4442-4444`: the whole tab is `.opacity(0.42)`
  (`EuclideousLaneDimStyle.opacity`, `Derivations.swift:11411`) + `.allowsHitTesting(false)` for
  `laneModeResolved == .drum`. Nothing is hidden or individually dimmed — the entire melodic tab is
  drawn and globally inert. The riff-source picker overlay (`:4436-4440`) is inert too.
- Body `riffTabContent` `EuclideousPage.swift:6898`: a `VStack(spacing: rowGap)` of four rows
  (`:6909-6918`) — `riffRowA` (tile + WALK), `riffMoveBand`, `riffNotesBand`, `riffOutputOctaveRow`.
- Pure layout `euclideousRiffTabLayout` `Derivations.swift:7741` (struct `:7704`, floors `:7693`).

### Frames — SOURCE WINS over the ferry's 229
Runtime body is **360.67 × 233** (landscape) / **367 × 233.67** (portrait); the ferry's
360.67×229 / 367×229.67 is the stale RIFF-v2 number (`Tests/PageLayoutTests.swift:244`). Chrome 68.
- `rowAHeight = H − 154` → **79** (L) / **79.67** (P); `bandHeight = 49` (MOVE and NOTES each);
  `outputRowHeight = 38`; `rowGap = 6` (×3); `contentInset = 4`.
- Shared grid geometry (`:7755-7760`): `gridGap 1.4`, `gridTop 4`, `gridCell =
  clamp((rowAH−4−2−10−2−7·1.4)/8, 5.6, 8.0)` → **6.4** @ A=79; `gridSize = 8c+7·1.4` → **61**;
  `labelTop = gridTop+gridSize+2` → **67**; `labelHeight 10`.
- Band tops body-local (`:7787-7788`): `moveBandTop = 85`, `notesBandTop = 140`, `outputRowTop = 195`.

Band-by-band (current tree):
- **Tile** `riffCard` `EuclideousPage.swift:6357`; frame `tileWidth × rowAHeight` = **71 × 79**
  (`T = max(67, gridSize+10)`), x 4..75; mini-grid **61 × 61** at `.padding(.top, 4)`; fill
  `cornerRadius 10` control tone `#23262D`; never the selected look, never dims on riff-off. The
  **tap OPENS THE SOURCE PICKER** (`:6373`), not a riff toggle. No IN/OUT or mono toggle on the tile
  (MONO/POLY is the page-level `riffPoly`, toggled on the STACK/riff panel).
- **WALK** `riffWalkStrip` `EuclideousPage.swift:6481` (draw `riffDrawWalk` `:6530`); frame
  `walkWidth × rowAHeight` = **273.67 × 79** (L) / **279.33 × 79** (P); x starts `walkX = 83`.
  Display-only; column widths via `euclideousRiffWalkGrid` (n=16→14.76, n=8→32.02, n≤5 capped 34).
- **MOVE band** `riffMoveBand` `EuclideousPage.swift:6745` (frame `riffBandFrame` `:6680`); height
  **49**, y 85..134; 4 pt inset. Direction control `riffDirectionControl` `:6714` ONE segmented
  control `.frame(width: 108)` x 4..112 — **writes `riffOn`** (`:6737`). gap 4 → ADVANCE EVERY tile
  `riffAdvanceEveryTile` `:6769` width **168** @ x116 (EVERY stepper 1…8 + HIT|STEP). gap 4 →
  STRIDE `melodyStepper` `:6759` width **68.67** (L) / **75** (P) @ x288, range 1…7, height 41.
- **NOTES band** `riffNotesBand` `EuclideousPage.swift:6812`; height **49**, y 140..189; HStack(4) of
  four cells each **85.17** (L) / **86.75** (P): LEN (`euclideousSetRiffLength` `Derivations.swift:5975`),
  SHIFT (`euclideousSetRiffShift` `:5982`), TRANS (`melodyTranspose` −7…7), FLIP NOTES
  (`riffFlipNotesButton` `:6842` → `riffInvert`).
- **OUTPUT row** `riffOutputOctaveRow` `EuclideousPage.swift:6256`; height **38**, y 195..233;
  `.opacity(riffOnResolved ? 1 : 0.42)`. A–D `partOutputToggles` `:7107` (`riffOutMask`,
  width 0.55); OCT `partOctaveBoxes` `:6266` (`riffOctave`).
- NB: in v4 the ferry's "bottom row" (LEN/OCT/SHIFT/TRANS/FLIP) is split across the NOTES band
  (LEN/SHIFT/TRANS/FLIP) + the output row (A–D/OCT); STRIDE lives in the MOVE band.

## (b) The riff TILE's stored flag — STALE PREMISE
- Stored flag is `riffOn` (`Models.swift:384`, resolver `riffOnResolved :435`).
- **The riff tile no longer writes it.** The tile tap opens the lane-source picker
  (`EuclideousPage.swift:6373`). `riffOn` is written by `cardBackToggle(_:_:)` `:3710-3714`
  (= PLAY RIFF melodic / **PLAY DRUM** drum, `partPlayButton :3801`, action `:3845`) and by the
  three direction segments (`:6737`). Header `riffMaster` gates all lanes, separate.
- So §3.1 is clean (PLAY DRUM writes `riffOn`; the new tile writes `drumRiffIn`), but the ferry's
  framing that the melodic tile is an IN/OUT-style toggle is wrong.

## (c) How a lane's riff position advances today
- **A pure function of the host beat, not an accumulated counter.** `euclideousLaneChainTick`
  (`Derivations.swift:7250`) returns `advOrd`; `euclideousRiffColumn(ordinal:every:direction:length:
  stride:shift:columns:)` (`Derivations.swift:1944`) maps ordinal → column. Used
  `Router.swift:4369/4440`.
- STRIDE multiplies the walk step (`:1946`); LEN is the window modulus (`riffStepAt`); ADVANCE EVERY
  floor-divides the ordinal (`euclideousRiffWalkStep :1927`); ADV STEP/HIT switches `advOrd`
  (`:7265/7271`); direction via `riffStepAt :1878` (FWD `fwd`, REV `n−1−fwd`, PENDULUM period
  `2(n−1)`, PINGPONG period `2n`); `riffDir` coerces DRUNK/RANDOM→FWD, PENDULUM→PINGPONG
  (`Models.swift:1381`); riff SOURCE `euclideousRiffSourceColumn` (`Derivations.swift:2120`); ribbon
  SCRUB/LOOP/CONTINUE live holds (`Router.swift:2653/4408/4412`).
- Walk read order / cycle length: `euclideousFXWalkPeriod(dir,length,stride)` (`Derivations.swift:8674`)
  — FWD/REV `length/gcd(length,stride)`, **PINGPONG `2·length`**, PENDULUM `2·length−2`;
  `euclideousRiffCycleOrder` (`:11590`) builds the ordered list R.
- Resets that re-base a position: transport edge (`Router.swift:2781`, re-anchors via the beat
  origin); per-lane MELODY restart (re-bases `originTickM` `Derivations.swift:7230`); RESETS schedule
  (`RestartSchedule.swift`); **ALL reset** sends the riff ordinal to origin at a precise beat
  (`RestartSchedule.swift:721`, closed form `:20-75`); scene flush / document load
  (`Router.swift:2845`).

## (d) Host timeline on the render thread
- Engine sees **host beat (quarter-note PPQ)** + sample time; no bar index. `Kernel.swift:354-362`:
  `beatPos`, `tempo`, `beatsPerBar = tsNum*4/tsDen` (default 4.0 `:349`). Threaded to `Router.process`
  (`:2632`), stored `self.beatsPerBar` (`:600/2665`). Beat↔sample `Router.swift:2722`.
- Transport edge `Router.swift:2781` (`wasPlaying != playing`); start stamp `:2784`.
- **Seek / loop / tempo-jump are INFERRED** from a beat discontinuity in `drainEchoTails`
  (`Router.swift:2369`, threshold one step) — no host callback for either.
- Meter: only `beatsPerBar` in quarters. **BAR in sixteenths must be DERIVED = `beatsPerBar × 4`**
  (16 in 4/4). The host never supplies bar-length-in-sixteenths (see the 2026-10-14 note
  `Kernel.swift:340-348`).
- RESETS-tab ALL reset = a **precise-beat closed-form schedule** (`RestartSchedule.swift:20-75`,
  `euclideousAllRestartAtOrBefore :57`, `euclideousNextAllRestart :75`), fed by
  `FourfoldAudioUnit.swift:279 uiAllChain()`. NOT a one-shot flag. (The separate
  `euclideousAllNotesOff` IS a one-shot MIDI panic, consumed the same render `Kernel.swift:594` —
  do NOT confuse the two.)

## (e) Where a DRUM hit's rung is chosen today — ONE site
Since the DRUM LANE STRIP ferry (2026-12-01) a drum lane no longer derives its rung from the riff/
stack walk. **Every drum pitch — main, swap, layer, fill, alt, ratchet — is struck at ONE rank `rk`
computed once per tick.** This single site is what §2.5's riff rung replaces.
- `Router.swift:5121` `let drumRank = euclideousDrumPlayedRank(intensityShift:
  euclideousKit.intensityShift(lineIndex))` → `:5122` `let rk = UInt8(drumRank)`.
  (`euclideousDrumPlayedRank` `Derivations.swift:13715` = `4 + shift`, clamp 8, `<1 ⇒ nil ⇒ hit
  drops`; shift `euclideousDrumIntensityShift :13710 = step − 3`; baked `SnapshotBuilder.swift:567`.)
- MAIN emit `Router.swift:5148 rank: rk` (gated `riffOn && isHit && !mainReplaced`).
- SWAP / LAYER second emit `:5151 rank: rk` (NOTE chosen backward `:4049-4065`; no own rung).
- FILL main/third/second `:5139/5140/5141` + LAND third `:5153`, all `rank: rk`; velocity bypasses
  the role via `euclideousFillDrumHitNow` → `forceGhostVel=100` (`:5906`).
- ALT main/second `:5148/5151` (`AltCard` overrides NOTE/VEL/GATE/OUT only, no rung).
- RATCH / flam / roll deferred via `pushEchoTail(rank: pitchRank[j]=rk)` `:5287`
  (sig `:1492`, `EchoTail :1437`; echo re-scales by role vel `:2157-2159`).
- VARIATION per-hit re-roll `:5159-5170` (`euclideousDrumVariationDecision Derivations.swift:13726`);
  neighbour-rule demotion `:5279` (`euclideousDrumRoleSounds Derivations.swift:13637`);
  role → velocity at emit `euclideousKit.vel(lane,rank)` (`Snapshot.swift:391`, baked
  `SnapshotBuilder.swift:550`).

## (f) Every place that shows a lane's current riff column
Authority = the polled array `riffPositions[idx]` (`EuclideousPage.swift:839`) → the pure walk fns.
1. **Tile mini-grid playing cell** — `riffGlyph :6308` (`curStep :6313 = riffPositions[idx]`),
   consumed `riffMiniGrid :6332`.
2. **WALK strip current cell** — `riffWalkStrip :6481`: `liveCur = riffWalkCurrentStep(…)` (`:6496`,
   fn `:6626` using `euclideousRiffWalkStep :6637`); per-column `euclideousRiffColumn :6554`.
3. **Riff-grid arrows + rails** (`RiffArrowPainter.swift`): `euclideousLaneArrowState`
   (`Derivations.swift:9552`) via `riffArrowCells :11034` from `euclideousWalkTagPlan :11021`.
   **DRUM gate** `:11015-11016` forces `running=false` ⇒ a drum lane's riff grid shows a static rail,
   no moving arrow. Rails `euclideousRailWalk Derivations.swift:9589`.
4. **STACK-grid riff arrow** (`StackGridViews.swift`/`Engine/StackGrid.swift`): `riffGhost
   :3211` (`euclideousWalkTagPlan`+`euclideousLaneArrowState`+`euclideousStripCurrentStep`,
   `riffPositions[idx] :3226`), gated `plan.riffPlays`. The stack grid is not a drum-lane surface.
5. **Lane STRIP top chips** (`LaneStripPainter.swift`): `euclideousStripHits Derivations.swift:10904`,
   current `euclideousStripCurrentStep :11029`; drawn `LaneStripPainter.swift:205`. On a DRUM lane the
   strip draws ROLE GLYPHS (`drawDrumLaneStrip`), not riff chips.
- Column primitives: `euclideousRiffColumn`, `euclideousRiffWalkStep`, `euclideousWalkTagPlan`,
  `euclideousLaneArrowState`, `euclideousRailWalk`.

## (g) drumLow / drumHigh / drumRamp — engine-dead, UI-LIVE (contradicts §0.1(g))
- **Engine render path reads NONE** (SnapshotBuilder/Router zero refs — replaced by `ladderRoles`→
  `kit.vel`, `SnapshotBuilder.swift:546`). Decode/round-trip only (`Models.swift:876-882`, decode
  `:1613-1615`).
- **Still read in the UI**: `EuclideousPage.swift:8803` audition velocity uses `drumHigh`;
  `:9785/9798` `drumRampSwitch` (orphaned?), `:9809/9815/9827-9833` velocity-ladder read/write all
  three, `:9865/9876` `drumRampSwitchVertical`; `euclideousKitFromDrum Derivations.swift:14099` at
  `:9781`; propagate copy `:14314-14315`. **Will NOT reuse them** (§0.1(g)).

## Field-threading pattern (for the new §1 fields)
Worked example `swapNote`: declare `var X: T? = nil` (`Models.swift:896`) + `XResolved` lane-aware
default (`:920/927`) + one `decodeIfPresent` line (`:1619`; encode & CodingKeys are synthesised) +
bake into `EuclideousKitSnap` in the `SnapshotBuilder.swift` DRUM case (`:573-575`) + accessor on
`Snapshot.swift`. Drum-lane test = `euclideousKit.kitOn(lane)` / `laneModeResolved == .drum`.
**Trap:** any new `EuclidLine` Optional must be populated in the `EffectiveParamsTests` Mirror
fixture or the full suite fails.

---

## Contradictions found in the code vs the ferry (reported per §9.7)
1. **DRUM ACCENT SPREAD §1 was never built.** §2.5 says the riff rung "replaces the accent spread's
   rank (DRUM ACCENT SPREAD §1)"; §2.6/§4.1 cite accent spread. There is NO accent-spread function —
   the rank is the landed DRUM LADDER mechanism `euclideousDrumPlayedRank = 4 + INTENSITY`
   (`Router.swift:5121`), confirmed by `Docs/pending-tasks.md` ("ACCENT SPREAD … was never built").
   This plan replaces THAT one `rk`. All §9 "accent spread" references map to the INTENSITY/ladder
   path.
2. **The melodic riff tile is not a flag toggle** (finding b) — it opens the source picker. §3.1's
   "the flag PLAY DRUM writes" = `riffOn`, correct; the melodic-tile framing is stale.
3. **drumLow/High/Ramp are still UI-read** (finding g), contrary to §0.1(g). Not reused.
4. **Frame numbers:** the body is 233/233.67, not the ferry's 229/229.67 (source wins).
5. **BAR unit** can only be DERIVED (`beatsPerBar × 4`); the host never gives bar-in-sixteenths.
6. **ALL-reset re-anchor** (§2.3) uses the closed-form ALL schedule; feasible on the render thread if
   the ALL chain reaches the snapshot — else fall back to transport origin and report (ferry permits).
