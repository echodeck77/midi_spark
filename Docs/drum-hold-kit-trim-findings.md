# DRUM HOLD AND KIT TRIM — §0.1 findings (2026-12-10)

Ferry: `Docs/ferry-drum-hold-kit-trim.md`. Base: main `f12142c7`. R = Fourfold/Engine/Router.swift, D = Engine/Derivations.swift, M = Engine/Models.swift, EP = UI/EuclideousPage.swift, RV = Shared/FourfoldRootView.swift, K = Engine/Kernel.swift, SB = Engine/SnapshotBuilder.swift, S = Engine/Snapshot.swift. Line numbers at `f12142c7`.


**(a) The card as built**
- **Which tab:** the card is the tab labelled **POOL** in DRUM mode (`poolTabContent` → `drumKitCard`, EP:9311/10053). The KIT label is the stack tab (`LaneViewStrip.swift:25-29`; the POOL→KIT rename was undone on 2026-12-08). The ferry's "KIT tab" means this card.
- **Layout:** `euclideousDrumKitCardLayout` (D:14551), with k = W/682. Inputs are W and H only, and one vertical factor scales every row.
- **Landscape frames (360.67×233):**
  - template (0,14.17,177.69,33.85); drum (182.98,…)
  - well (0,54.37,360.67,142.15)
  - kit (6.35,77,171.34,33.85)
  - **empty trailing half (182.98,77,171.34,33.85)**, which has no frame of its own today
  - cells 83.82×34.90 at y 116.13 and 155.27
  - out y 202.86, h 21.15; spare 8.98
- **Portrait (367×233.67):** the same shape, with cells 85.29×35.52 and spare 6.11.
- **Test reference sizes are stale:** `DrumKitTabTests.swift:204` uses 360.67×229 and 367×229.67, which are 4 pt short. Its 8 device layouts plus the 2 compact layouts come from `cardAreas()` (:161). The test prints frames but asserts no frame values.
- **Main selector** (`drumMainSelector` EP:10217, `drumField` :9938):
  - Scrub: 12 pt per template member (`euclideousDrumScrubNote` D:13781). ‹ › hold-repeat waits 400 ms, then repeats every 80 ms (`drumChevron` :9953).
  - It writes `drumNote` live on every change (`editStep`, one undo step per burst).
  - Filtering: `laneTemplateSet`. The first step snaps in the drag direction (`euclideousSnapInDirection`).
- **Kit cells** (`drumKitCell` :10246, `drumKitWrite` :10235 → `euclideousDrumEditKitNote` D:14507):
  - The same gestures, filtered by `laneKitTemplateSet`.
  - **Bug:** the ‹ › step has no "unchanged note" guard. At a set's end, a repeat on a following or linked lane still switches it to CUSTOM and records a step.
- **No double-tap** on any selector. The transient @State is `drumScrub*`, `kitCellScrub` and `kitCellTask` (EP:1177-1181, 1806-1808).

**(b) DRUM CARD V2 2.2 and 2.4: both survived, but 2.4 is incomplete**
- **2.2:** `drumNote` is written on every scrub step and reaches the next snapshot. That takes at most one window, because there is no live word.
- **2.4:** the stopped audition survives for main and kit. It is gated `!clock.playing` (EP:10225/9989/10241) and sent through `onKitAudition` → `euclideousKitAudWord` (K:73) → `euclideousPlayKitAudition` (R:2440).
  - **Lost or missing:** it doesn't end the lane's previous audition note; it always plays at velocity 100, not the ACCENT (now MAX) value.
- **Running:** kit-cell changes send nothing. The new note sounds only if a swap, layer or FILL 2ND hit picks that rank.

**(c) Note-off integrity:** intact. `openVoice` stores the pitch (R:1866), and `closeVoice` uses the stored `voices[i].note` (R:2007). Echo, ratchet and flam tails, legato, NEXT holds, part, mute and solo sweeps, mode change, TIE and REPEAT replays all close by slot or stored pitch.
- **Covered:** swap, layer, FILL and audition notes all go through `openVoice`.
- **Gap:** audition notes are covered, but they are never ended early. (R:2452 keeps only the last off-sample.)

**(d) Note paths on DRUM lanes**
- **Pitch:** the pool holds `drumNote` ×8 (`fillKitPool` R:3742).
- **Velocity:** `euclideousDrumWalkVels` (R:503) gives `dVel` (DRUM walk) and `kVel` (KIT walk). They are combined by `euclideousDrumMixScaled(v, mix)` (D:15073), which multiplies by MIX VEL and divides by 127, clamped 1…127; MIX can't silence.
- **Path by path:**
  - **MAIN** (R:5355/5398): `drumNote`, `mix(dVel, altRiffVel)`. An ALT NOTE overrides the pitch.
  - **SWAP / LAYER** second (R:4204-4228 → 5403): `euclideousDrumStackNote` (D:13470) computes rank k inside and discards it. Velocity is `mix(kVel, altNotesVel)`.
  - **FILL MAIN and 3RD** (R:5387-5388): `dVel`.
  - **FILL 2ND** (R:5389): stack note at step 0, `kVel`.
  - **LAND:** the MAIN path ×1.3.
  - **POOL HOLD:** c≥1 plays `pool[c-1]` with `kVel` (R:5365-5371); this is the only place rank k is known.
  - **REPEAT:** the latched main note and velocity (R:4122/5407).
  - **RATCH (emitter and mask), ROLL, RUN:** copy `pitches` / `pitchVel`, so they inherit whatever was set at `addPitch`.
  - **ANSWER TRADE:** `xVels` (R:6200), not a kit rank.
- **Rest of the chain** after `addPitch`:
  - FILL SWELL / LAND factor (R:3331);
  - EMITTER VEL offset (R:2267);
  - **the KIT SOURCE stage, the only "0%" rule**: kitVel 0 → no note (R:2273, D:13970);
  - the live publish (R:2281).
- **Latent problem, left alone:** drum pitches reach the KIT SOURCE stage as rank 8 (the `addPitch` fallback, R:4822). The pitch rank must not be reused as the kit rank.

**(e) Following and linking** (D:14311-14515)
- `euclideousDrumKitSourceLane` (:14364) applies an explicit `drumKitLink`, or the leader for an untouched lane. `euclideousDrumEffectiveKit` (:14383) reads up to 4 deep.
- A note edit on a following or linked lane goes through `euclideousDrumEditKitNote`: it copies the effective notes and sets `drumKitID "custom"`, link nil and touched.
- Choosing a template is `euclideousDrumChooseKitTemplate` (:14480); choosing a link is `…ChooseKitLink` (:14489).
- `euclideousDrumLinksSettled` (:14424) writes a broken link's last-read kit as CUSTOM.
- The snapshot bakes the effective kit at SB:587.

**(f) Audition:** `euclideousPlayKitAudition` (R:2440-2458).
- Length 120 ms. Velocity as passed, with no kit scaling. Outputs riff|notes mask; output mute applies. It plays while stopped.
- It also writes the lane's DRUM live-velocity byte.
- POOL HOLD (`euclideousDrumAuditionLive`, K:97) is a separate, running-only word that cuts the lane's voices on change.

**Spec ↔ code differences to report**
1. "KIT tab" = the POOL-labelled tab (KIT is the stack tab).
2. The fields named `kitVelLevel` / `kitVelAccent` are labelled MIN / MAX in the UI since VEL/GATE DEFAULTS.
3. Code names: kitSource = `drumKitID` / `drumKitLink`, kitTouched = `drumKitTouched`, kitTemplate = `drumKitTemplate`.
4. "Each drumNote change reaching the snapshot at once" goes through the document → snapshot. The hold adds a live word so the next hit is exact even before the rebuild.
5. 1.7 says the hold "rides the snapshot". It's transient (not in the document), so it rides a Kernel live word instead (the sanctioned fixed-size side channel). The trims do ride the snapshot.
6. 1.6's "a drag that ends where it began records nothing" isn't how the selectors work today: any change records a step.
7. The strip's chips show pitches from the note feed since STRIP OUTPUT, not velocities. They show what was sent, so a held drum appears as a main-drum hit with no change. The VELOCITY tab's KIT live strip already reads the sent value.
8. Existing bug: the kit ‹ › no-op on a linked lane switches it to CUSTOM. I'll fix it, because 1.6 requires a no-op to record nothing.

## Decisions (built this way and reported)
- **Kit-hold MIX VEL:** a held kit drum replaces a *main-drum* note, so it takes the DRUM part's MIX VEL (`altRiffVel`, including ALT VEL), its gate and the riff mask. Velocity = `mix(clamp(kVel_at_hit + trim[k]), altRiffVel)`.
- **ALT NOTE override:** wins over a hold, because that hit doesn't play `drumNote`. The FILL 3RD, swap, layer and FILL 2ND aren't touched by a hold.
- **Layered hit where the held note equals its second note:** the existing same-pitch merge in `addPitch` applies, so one note is sent. Reported.
- **ANSWER TRADE notes on a drum lane:** not a kit rank, so no trim.
- **REPEAT replays:** replay what the last main hit actually sent (the held drum, if held). They stop at the next hit, as built.


## Found while building (reported)
9. Note naming: the app names 60 C4 (DRUM CARD V2 §2.1, `euclideousNoteViewName`), so note 49 reads "49 C♯3", not the spec's "49 C♯2"; "127 G9" matches.
   VoiceOver says "C sharp 3" accordingly.
10. §3.5's held look (a 2 inner lane-colour border) is what the main selector already draws at all times (DRUM KIT TAB 3.2), so holding the main
    selector shows no change; the kit cells gain the border while held and running.
11. Spec test 2's "rank 8" is the old 8-level scale; since VELOCITY TAB V2 the grid has 4 levels, so the top column is level 4.
12. Spec test 9's "100%" gate no longer exists (GATE TAB replaced gate % with SHORT / LONG stops); tested with NEXT and BAR.
13. Pre-existing: a ‹ › hold-repeat re-read `lines` from inside its Task (a frozen copy of the page) and stalled after one step; fixed on the KIT
    card, logged in pending tasks for the other steppers.
14. The Release `--alloc` audit has no DRUM-lane document; the new path is allocation-free by construction only.
