# DRUM RATCH ON THE LANES — step 1 findings (2026-12-24)

Branch `feature/drum-ratch-lanes`, cut from `origin/main` c06ea1ab. Ferry text and Paul's approved readings: `Docs/ferry-drum-ratch-lanes.md`.
R = `Fourfold/Engine/Router.swift`, D = `Fourfold/Engine/Derivations.swift`, M = `Fourfold/Engine/Models.swift`, S = `Fourfold/Engine/Snapshot.swift`, page = `Fourfold/UI/EuclideousPage.swift`, RP = `Fourfold/UI/RatchPanelPainter.swift`, EU = `Fourfold/Engine/EmitterRatchetUI.swift`. Line numbers are those of c06ea1ab. Nothing was run for these findings; they are read from the source.

## (a) The emitter ratchet

**Type.** `struct EmitterRatchet: Equatable` M:3039–3140, Codable M:3141–3183.

| field | type | clamp (`normalized()` M:3118) | default |
|---|---|---|---|
| `on` | Bool | | false |
| `steps` | Int | 2…16 | 8 |
| `hits` | Int | 0…steps | 3 |
| `offset` | Int | 0…steps−1 | 0 |
| `chance` | Int | 0…100, snapped to 5 | 100 |
| `strikes` | Int | 2…4 | 3 |
| `restartBars` | Int | 0…16, 0 = FREE | 0 |
| `mode` | `EmitterStrikeMode` FIX/RANGE/HIT M:3011 | | .fix |
| `rangeMin`, `rangeMax` | Int | 1…4, 2…4, MIN ≤ MAX | 2, 4 |
| `hitCountBits` | UInt32 | 16 counts × 2 bits (1…4), by the hit's place in the un-offset pattern | all 3 |
| `gap` | `EmitterStrikeGap` M:3015 | inert: the Router never reads it | .fit |
| `end` | `EmitterStrikeEnd` M:3021 | inert | .cut |
| `countsBits` | UInt8? | set over {2,3,4}; empty becomes nil | nil = derived M:3073 |
| `perHit` | Bool? | | nil = `mode == .hit` M:3083 |
| `length` | `EmitterStrikeLength?` AUTO ½ 1 2 3 4 M:3026 | | nil = 1 step M:3102 |
| `bend` | Int? | −100…100, snapped to 10 | nil = 0 |
| `vel` | `EmitterStrikeVel?` FLAT/FADE/SWELL | | nil = FLAT |
| `depth` | Int? | 0…100, snapped to 5 | nil = 50 |
| `customMask` | UInt16? | the STEPS low bits | nil = the Euclid pattern |

- Decode never throws on content (every key `try?`, M:3144–3171) and ends in `normalized()`. Encode always writes the 13 non-optional keys (M:3172–3182): **a stored default value writes a whole object; only nil writes nothing.**
- `toggledOn()` M:3095: turning ON a ratchet whose SPREAD was never touched stamps length AUTO, vel FADE, depth 40.
- The four: `EmitterRatchetSet` M:3186–3208, `PluginState.euclideousEmitterRatchets` M:5022. In scenes (`FourfoldScenes.swift`:50, 125, 139, 343) and undo (M:5832). Not in LOCK, not a host parameter.
- Render form: `EmitterRatchetCfg` S:98–137 (pattern masks built on main, S:127–129), `EmitterRatchetSnap` S:138–155 (`anyOn`, `spillAny`), `SnapParams.emitterRatchets` S:533, built `SnapshotBuilder.swift`:164, read R:7362.

**Decision.** `emitterRatchetDecide(_ cfg:, output:, v:) -> EmitterRatchetDecision` D:12767–12789, pure. `index = v mod steps`; hit = bit of `patternMask`; CHANCE roll `emitterRatchetRoll` D:12646 = `splitmix64Mix(salt ^ ((output+1)·0x9E3779B97F4A7C15) ^ v) % 100`, salt "EMITRTCH". Strikes: PER HIT = the hit's own count by un-offset ordinal (D:12662); else COUNTS, several members rolled with salt "RATCHRNG" (D:12654). `ratchets = passes && strikes ≥ 2`; `missed = on && hit && !passes`.

**Counter and RESTART.** `EmitterRatchetCounter` D:12795–12843, owned by the Router (R:500): one Int64 count per output, a same-sample cache (32 per output per window) so simultaneous notes count once, a restart key per output. RESTART: 0 = FREE; 1…16 = restart every N **host bars** (`rk = floor(beat / (N·beatsPerBar))`, R:6400). A hit on output X = a processed lane hit with a valid pitch routed to X (R:6380–6414). Not counted: lane mute, lane solo (R:6253), part solo (R:6290), PLAY off (R:5944, 5948), AVOID, silent hit. Counted: pitches silenced by per-drum CHANCE or OFF (R:6030–6051), and a muted output. Reset by `resetEmitterRatchetOrigin()` R:760, called from `performReset` R:1876, a beat jump (locate, loop) R:2717, a transport edge R:3189, `sceneFlush` (session or preset load) R:3235. Not reset by a lane's restarts, the ALL chain, a SCENES landing or a pattern edit.

**Strikes.** Closure `emitterRatchetStrikes()` R:6433–6493, called at R:6567 and R:6626.
- Step: `subAtHit = sub * rateStepScale` R:4566.
- **AUTO** (`emitterStrikeResolveLength` D:12749): the first of ½, 1, 2, 3, 4 steps for which `L·stepBeats / max(2, maxCount)` is at least 0.075 s; 4 if none. It reads step, tempo and count; never a next hit.
- Cap `emitterStrikeCappedCount` D:12729: n is lowered until the shortest slot is 10 ms.
- Timing D:12699–12716: span = length × step; BEND curve p = 1 + |BEND|/50 (RUSH `1−(1−u)^p`, DRAG `u^p`); strike k starts at `f(k/n)·span`.
- Velocity share D:12718: FLAT 1; FADE `1 − d·k/(n−1)`; SWELL `1 − d·(n−1−k)/(n−1)`.
- Strikes play on X only (`outsOverride`, `outsOnly`); the same pitch plays once on its other outputs (R:6417–6425).

**Pending strikes and the choke.** `EchoTail` R:1738 in a fixed ring of 256 (R:1764), pushed by `pushEchoTail` R:1805, fired by `drainEchoTails` R:2713; each strike opens a voice with its own scheduled off. Tagged `emitterOut`, `emitterHitBeat`. `chokeEmitterTails(output:hitBeat:)` R:1830 runs at each new emitter hit on X and drops that output's not-yet-started strikes from earlier hits. All tails are cleared at a transport edge R:3202, a beat jump R:2717, panic R:3211, scene flush R:3238, `performReset` R:1888; a lane's by lane solo R:478, mode change R:7378, hold change R:3151; part solo removes the part R:469. **Not** cleared by ALL NOTES OFF (R:3223) or a lane mute; an output mute drops each strike as it falls due (R:2446).

**Feed.** Index: `Router.emitterIndexLive` R:502 → `Kernel.emitterIndexPacked()` `Kernel.swift`:141 → `pollEmitterIndexPacked` `FourfoldAudioUnit.swift`:371 → the 30 Hz poll `FourfoldRootView.swift`:1621 → `EmitterRatchetLive`. Ratcheted and missed: `emitMasks` (low nibble ratcheted outputs, high nibble missed) on each NOTE VIEW event R:6494, `EuclideousPulseStrike.emitMasks` D:11136. The strike count is not published.

## (b) The RATCH tab's views

Mounted by `ratchTab` page:14449.

| view | where | reusable with other data? |
|---|---|---|
| strip `EmitterRatchetStripV2View` | RP:106, geometry `euclideousRatchetStripV2` EU:35 | yes: takes an `EmitterRatchet`, index, flare, accent |
| gesture pad `EmitterStripGesturePad` | RP:153 | yes: closures |
| chips `EmitterRatchetChipGroup` | RP:212 | yes (`output` only names it for VoiceOver) |
| PER HIT switch | RP:253 | yes |
| BEND / DEPTH `EmitterRatchetValueDragCell` | RP:270 | yes |
| value cell `EmitterRatchetCell` | RP:304 | **no**: private, writes `EmitterRatchetSet[output]` |
| settings button `EmitterRatchetConfigButton` | RP:379 | yes |
| segmented `EmitterRatchetSegmented` | RP:515 | yes |
| panel, expanded view | RP:403, RP:574 | no: per output |
| flare `emitterRatchetFlare` | EU:284 | no: reads output masks |

- Strip: slots 2 apart, 3 more before slots 4, 8, 12; hit #383C46, rest #1F2228; current slot 1.5 outline #F2F4F7; marks past the smallest lit count at 0.3; spilled marks ×0.45.
- PER HIT's counts: a tap on a hit in the expanded strip cycles 1→2→3→4→1 (RP:652–669). **Not a drag.**
- Cells: drag after 6 pt, 1 per 10 pt (CHANCE 5 per 3 pt), double-tap resets.
- Flare: envelope τ 0.16 s, gone after 1.5 s (D:11058, 11079); missed look = marks at 0.35.
- Edits: `onEditEmitterRatchet` `FourfoldRootView.swift`:559 (checkpoint, one undo step per gesture). The per-lane funnel is `editStep` page:1956.
- VoiceOver words: EU:242–263 ("Ratchet on emitter A", "Emitter A pattern, 3 of 8, offset 0, strikes 3, length 1 step, even", "Configure emitter A").

## (c) DRUM lanes: the notes, and when a part is due

- Mode per lane in the engine: `euclideousKit.kitOn(lane)` S:424. DRUM part = riff bus, KIT part = notes bus.
- Paths, all through the DRUM PRODUCE block R:5844–5963 and then `emitHit` R:6148: held selector on the lane's steps R:5871; POOL hold R:5891; FILL pool R:5906; normal hit, main R:5944 and second drum R:5948 (chosen at the target tick R:4470–4498); LAND R:5953; ALT overrides R:4854. Outside it: pad REPEAT R:4373, kit audition R:2653, INPUTS TEST R:2622 (never ratcheted).
- HIT walk ordinals R:4844–4853: DRUM row = pattern hits since the RHYTHM origin; KIT row = pattern hits since the KIT origin. **Both count lane pattern hits** (Paul 2026-12-09, `Docs/pending-tasks.md`:211–213).
- A per-part due rule exists: `EuclideousDueRule` `.drum` / `.kit` in `euclideousPartGap` D:16182–16264. Kit: `target || (!swapOn && isHit)`; drum: `isHit` unless a SWAP target or source takes it; a fill step = the fill's hits; LAND by its side.
- Every withheld note still moves the HIT walk (CHANCE R:6034, OFF R:6044, mute and solo R:6253, PLAY R:5944, muted output R:2446): the walk is worked out from the pattern.

## (d) What resets the HIT walks
Derived from host position (D:7470–7494, D:14852). 0 at song position 0, the lane's RHYTHM restarts (DRUM row) or KIT restarts (KIT row), an ALL restart (`RestartSchedule.swift`:685), a SCENES start point (`RestartSchedule.swift`:164). A locate lands on the position's value.

## (e) A strike's length and velocity
Gate modes: AS SAVED, ABS, REL (`EuclideousGateMode` D:15828), and OFF (`partOff` R:642).
- AS SAVED: `max(MIN NOTE, min(gate walk length, slot))` R:6449, 6475. ALT GATE: `slot × pitchGate`. ABS/REL: `euclideousGateModeStrikeBeats` D:16273. TIE's last strike runs through `nextHitGapBeats` (the lane's next pattern hit) R:6450.
- OFF: no strikes (R:6441). LET RING: not read by strikes. MIN NOTE: the floor of every strike. NUDGE and FEEL: move every strike (R:3552, R:1817). MONO: none on drum lanes.
- Velocity: `pitchVel × share`, 1…127.
- Order on a hit: velocity and gate, CHANCE, OFF, FEEL/NUDGE, `emitHit` (mute, solo), emitter decision and choke R:6390, ordinary strikes R:6623, emitter strikes R:6626, `emitOneOutput` R:2439 (output mute, own cable plus ALL).

## (f) Where the GATE fields travel
Fields M:1038–1100, decoded M:2185–2241 (tolerant), no custom encode.
- Session (`fullState` `FourfoldAudioUnit.swift`:1641–1680), scenes (`FourfoldScenes.swift`:88, 163–172), undo (M:5804), presets: by copying the whole lane.
- LOCK: `LaneLockFields` `EuclideousLock.swift`:99–241 is a closed list without GATE.
- Lane copy, paste, compare, APPLY TO ALL: do not exist. Random: `EuclideousRandom.swift`:779 writes rhythm, riff, notes only. Host parameters: none.
- Snapshot: baked apart from the lane, `EuclideousGateSnap` S:263, `SnapshotBuilder.swift`:653. `euclideousProbeDescription` S:709 must name any new bake.
- Tests that enumerate lane fields: `EffectiveParamsTests`:804–907, `FourfoldScenesTests`:75–115, `LaneLockTests`:51–74, `PresetRoundTripTests`, `GateModesModelTests`:10–31.

## (g) The lane tab strip
- `EuclideousPageTab` and `euclideousLaneStripOrder` `LaneViewStrip.swift`:14, :57. DRUM shows **seven**: POOL · EUCLID · KIT · VELOCITY · GATE · RESETS · FILL (ALT and MIX hidden: `LaneViewStrip.swift`:53–54).
- Width: `segW = (controlW − 6 − 3(n−1))/n` (`LaneViewStrip.swift`:158). With eight tabs: 92.8 at 1190×726, 94.4 at 814×1102, 93.1 and 96.9 on 11-inch, 100.1 on 13-inch portrait. Labels are 10 heavy mono, about 7.8 per character; "VELOCITY" 62.4, "RATCH" 39.
- The chosen tab is one `@State` for the page (page:1159), not saved. A mode change opens POOL (page:2011).
- A new tab adds a case to `EuclideousPageTab`, `EuclideousTabKind` D:6242 and `EuclideousLaneTab` page:797.

## (h) The lane strip
Row `laneCometRow` page:3411, painter `LaneStripBandPainter.swift`:269. Card 380.67 × 301; PLAY 44 wide at x 10 and 326.67; strip 58–322.67 (D:5242–5270). Bands `laneStripBandFrames` `LaneStripBands.swift`:220: header y 3–12, cells 13–31, footer 32–41.
- Above the cells: empty when stopped; drum pitch chips while playing.
- Below: empty when stopped; kit pitch chips while playing.
- **These chips give way to the ticks on the RATCH tab.**

## (i) The bottom-right panel
`EuclideousSeqTab.visible` D:6728: OUT · RATCH · CC · SCENES in both modes. OUT GRID has landed. Remembered tab: `@State sequencerTab` page:1139; an absent one resolves through `euclideousShownSeqTab` `ScenesPanelLayout.swift`:212.

## (j) Random and lock
The dice and padlock are dev-only (`euclideousStripTilesVisible` `LaneViewStrip.swift`:149). On GATE the dice opens random mode on RHYTHM; the padlock shows the lock card. Neither touches GATE fields.

## 1.1.0
Build 18 (`release/1.1.0-18`, 18836fe9) has the same keyed lane decoder and no custom encode: it ignores `drumRatch` / `kitRatch` when opening and drops them when it saves again.

## Where docs and source disagree
- `Docs/fourfold-architecture.md`:107 puts the emitter strikes in `emitOneOutput`; they are in `emitHit`.
- R:6432 says lengths are ½ or 1 and nothing spills; 2, 3, 4 and AUTO spill and are choked.
- `Docs/pending-tasks.md`:264 says FILL ROLL is inert on drum lanes; `emitHit` reads it for every lane (R:6498). Not run.
- `LaneViewStripPainter.swift`:49 says DRUM has 8 tabs; it has 7.
