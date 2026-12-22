# GATE ABS | REL AND OFF — findings (step 1)

Ferry: `Docs/ferry-gate-relative.md` (revision 4 + Addendum A). Read on `feature/gate-modes` at 275a7765
(= origin/main, 1.1.0 build 16), 2026-12-22. Nothing was built or run for this file. Paths are under
`Fourfold/` (`Engine/`, `UI/`, `Shared/`, `Tests/`). Line numbers were spot-checked on the branch.

## What the findings change in the build (read this first)

1. **New-lane defaults cannot live in `makeInit()` or `euclideousDefaultLine`.** That path also feeds an
   untouched saved session (its `euclideousLines` is nil and resolves lazily), the 41 extended factory
   presets and every harness golden document. The mode is stamped only at the two places a user reaches:
   a fresh plug-in instance with no saved state, and the NEW row. See (i).
2. **Lane copy/paste and APPLY TO ALL do not exist; no action clears or initialises a lane; LOCK does not
   hold gate or velocity fields.** 1.8 and test 24 have nothing to do there. See (h).
3. **Host parameters exist (70); CLAUDE.md invariant 5 is stale.** None maps the per-part gate fields or
   velocity MIN. See (h).
4. **The gap is per lane, not per part, and does not see FILL or ALT pattern overrides.** See (e).
5. **Shared pitches: the wire note lasts until the LAST off.** 2.5 is new engine code. See (d).
6. **SAME-NOTE GAP cuts every stack and drum note that reaches the lane's next hit.** Ruled on by Paul
   (Addendum A.1). See (d).
7. **A full voice table drops the NEW note.** 2.7 asks for the oldest ABS/REL note to end instead. See (b).
8. **Note-offs are absolute samples**, so an ABS length is exact through a tempo change. See (b).
9. **A SCENES slot landing does not end sounding notes.** See (b).
10. **There is no "flat bar" on the two tabs** (3.5 names one). See (j).
11. **A gate double-tap resets one slider today; velocity resets both** (3.7 reads as pairs). See (a).
12. **ALT GATE is still read by the engine.** Ruled on by Paul (Addendum A.2). See (g).

## (a) SHORT and LONG as built

- Fields, all Optional, nil by default, `Engine/Models.swift:1042–1073`: per part (`drum`, `kit`, `riff`,
  `stack`) `…GateShort`, `…GateLong` (`EuclideousGateStop?`), `…GateDirection`, `…GateEvery`, `…GateLen`,
  `…GateShift`, `…GateStride`, `…GateFlip`. The comment at :1040 ("nil ⇒ 1/16, 1/16") is stale.
- Decode is tolerant (`Models.swift:2157–2189`, an unknown stop decodes nil); encode is synthesised.
- `EuclideousGateStop` (`Engine/Derivations.swift:15447`): twenty stops, raw value the label; NEXT is
  `.infinity`; `euclideousGateStopBeats(index:beatsPerBar:)` :15505.
- Unset resolves to **SHORT 1/64T, LONG NEXT**: `euclideousGateShortDefault` / `LongDefault` :15487–15488,
  `euclideousGateUnsetStop(long:)` :15497 (DEBUG tests can force 1/16 through
  `euclideousGateLegacyDefaultsForTests` :15494). The only resolver is `gateWalk(_:)` :15566–15574
  (`sh = min(short, long)`, so an inverted pair reads as the lower value twice). Key table
  `EuclideousGateKeys.all` :15587–15592; `EuclideousGatePart` :15551.
- Length: `euclideousGateLengthBeatsRaw(level:flip:shortBeats:longBeats:barBeats:)` :15520–15528;
  `S·(L/S)^((g′−1)/3)`; LONG NEXT gives ∞ at g′ = 4 and spreads rows 1–3 to BAR.
- Engine: `EuclideousGateSnap` (`Engine/Snapshot.swift:262–278`, beats, BAR = −1, NEXT = +∞), filled at
  `Engine/SnapshotBuilder.swift:654–656`; the one reader `Router.euclideousGateLenBeats`
  (`Engine/Router.swift:514–527`), called at :4216, :4539–4540, :6677.
- Gate grid default: `[4,4,4,4,4,4,4,4]` (`Derivations.swift:14857`), stored `PluginState.gateGrid`
  (`Models.swift:5089`; the comment at :5088 is stale). With unset stops every untouched note is legato.
- MIN NOTE: `PluginState.minNoteMs` (`Models.swift:5092`), default 10, 1…50 (`Derivations.swift:15541–15548`);
  the floor is `minGateBeats5ms` (`Router.swift:4380`), applied at :4980, :4982, :4393, :4447, :4457, :6021,
  :6047, :6111, :6160, :6173–6174, :6677, :4216.
- Pushing: `euclideousGateSetShort/Long` :15537–15538; `euclideousGateApply` :15607; range drag
  `euclideousGateSetRange` :15690.
- Double-tap: gate `euclideousGateReset` :15616 sets **only the tapped slider** to nil; velocity
  `euclideousDrumVelReset` :15382 sets **both** MIN and MAX to nil.
- Velocity: fields `Models.swift:1002–1005, 1022–1025` (`…VelLevel` = MIN, `…VelAccent` = MAX); defaults 1
  and 127 (`Derivations.swift:14862–14863`); resolvers `Models.swift:1168–1173, 1196–1199` and
  `euclideousVelResolved` (`Derivations.swift:14917`) clamp to 1…127, so **a stored 0 plays as 1**. By row:
  `euclideousDrumVelocity(rank:level:accent:flip:)` :14790–14796. A melodic walk is skipped only when
  MIN = MAX = 127 (`Snapshot.swift:251–255`).

## (b) What ends a held note; storage; scheduling

Storage (`Engine/Router.swift`):
- One global voice table, `voices` × 256 (:97; `struct Voice` :47–96). Each strike opens **two voices per
  output**: the output's cable and cable 0 (ALL) (:2358, :2362). `offSample` is an absolute host sample;
  `.max` is a hold with no planned end. `endsOnNext` (:86) marks a plain note its part's next note-on ends.
- Table full: `openVoice` refuses the NEW note and counts it (`floodDropped`, :1905). The comment at :1890
  says 128.
- Deferred strikes (ratchet repeats, rolls): `echoTails` × 256 (:1656–1657); when full the oldest is
  overwritten (:1702–1705).
- The old 100 %-gate legato tracker (:911–920) is dormant: lane gates cap at 99 %.

Scheduling:
- Planned in beats, stored in samples: `strikeChord` :3383, `sampleOf` :2201, at this window's tempo. NEXT is
  `Int64.max` (:3401). Offs past the window are closed by `drainDue` (:2106–2111) at the top of every
  `process()` (:2943), playing or not.
- Tempo change: nothing re-dates a pending off. Host loop or locate while playing: no voice handling; finite
  offs fire at their sample, NEXT holds carry on to the part's next note-on, echo tails are dropped
  (:2553–2556).

Enders:
1. The part's own next note-on: `euclideousEndPartHolds` (:529–535) from `emitOneBus` (:2291); same lane and
   same part only; not for ratchet strikes 2…n (:6026, :6053, :2568). `gateBeatsOf` (:4974–4983) exempts RING,
   POLY, TIE, and an ALT GATE with a tie; RUN/STRUM at :6175.
2. Part can no longer strike: `euclideousEndPartNextHolds` (:538–541, called :6875–6876), NEXT holds only.
3. MONO: rule 1. POLY: exempt; lengths from `PolyRiff.swift:237, 261`.
4. **Chord, pool, key, ROOT changes: nothing ends a sounding note.**
5. Lifted keys / empty pool: the strike is skipped (:6268), so a NEXT hold stays until the kernel's leak net
   (`Engine/Kernel.swift:673–702`, ≥ 1 s, then all notes off). No dedicated closer.
6. Lane mute: `closeLegatoVoices` (:992–1003) → `euclideousEndNextHolds` (:543–546); finite notes ring out.
7. Output mute: offs clamped to the mute boundary at strike time (:2346–2357); no sweep on a later edit.
8. Solo: `cutSoloSilencedLanes` (:455–465).
9. Transport edge: `allNotesOff` (:3004–3038, :2116). Panic :3040–3047.
10. Session/preset load: `kernel.flushVoices()` (`Engine/FourfoldAudioUnit.swift:1343, 1396, 1438, 1657`).
    **A SCENES slot landing does not flush** (`processScenes` :224–270).
11. Lane disable :6801–6810; lane-mode change :6921–6930; audition and hold edges :2970–2995.

RATCH strike lengths: even `max(min, min(gateLenOf(j), span/n))` :6021; bent :6047; mask/FILL roll :6111;
drum roll cap `0.8 × rollSpace` :5683.

## (c) LET RING

- `EuclidLine.notesRing` (`Models.swift:675`, resolved :1677, decoded :1940); snapshot
  `SnapshotBuilder.swift:486`.
- Engine `Router.swift:4949–4955`: length = the gap to the first hit of the next riff-walk cycle
  (`hitsAhead`); applied at :4975 to pitches of the second layer only — **the stack** (and the KIT part if the
  flag is set on a DRUM lane; the guard does not exclude kit lanes). It overrides the stack's gate, NEXT, TIE
  and the SAME-NOTE cap, and clears `endsOnNext`.
- Ratcheted strikes bypass it (:6021, :6047, :6111); RUN uses its slot (:6173); STRUM does ring.
- It works as described; GATE TAB did not stop it. Test: `Tests/RouterTests.swift:364–394`.
- A local branch `fix/let-ring` is checked out in the worktree `midi_spark-scenes`, at main's tip with no
  changes. Whatever that session lands may touch the same lines.

## (d) Two notes on one pitch, channel and output

- One count per (cable, channel, note): `refcount` (`Router.swift:488`, index :1334–1336). The comment at :484
  says "bus"; the index uses the cable.
- A second note-on sends a note-off then the note-on and raises the count (:1916–1925). `closeVoice`
  (:2094–2101) sends the wire off only when the count reaches 0. So the earlier note's off cannot cut the later
  note, but **the wire note lasts until the last of the two offs**.
- ALL (cable 0): every output's strike also opens a voice there with that output's channel (:2362), so two
  parts on different outputs sharing a channel meet on ALL.
- Inside one lane, a stack pitch the riff already plays on the same outputs is absorbed (:4911–4920).
- SAME-NOTE GAP (`euclideousSameNoteGuardGapBeats`, `Derivations.swift:3775–3789`; on by default,
  `Models.swift:5098–5099`): about 1.5 render windows, at most half the gap. Riff (MONO): only when the next
  rank is the same (:4786–4797). **Stack and a DRUM lane's main part: any note reaching the next hit is cut**
  (:4971–4972).
- `refcount` is `UInt8` with a checked `+= 1` (:1925): 256 voices on one key would trap. Not reachable today
  that I can see; relevant if the table grows.

## (e) The gap function

- `euclideousNextHitGapBeats` is gone; the function is `euclideousNextChainHitGapBeats(buf:n:dir:cycleLen:sub:
  tick:cap:chains:legacySpanBeats:timing:hitsAhead:)` (`Derivations.swift:7457–7474`).
- Honours: the rhythm restart chains and legacy span, direction, rate (`sub`; a FILL region's rate through
  `rateStepScale`, `Router.swift:4390, 4980`), fractional OFFSET and tilt (`timing`). Not swing (applied when
  beats become samples). **Not FILL or ALT pattern overrides** (`Derivations.swift:7479`, `Router.swift:5689`).
- Bound: `cap` ticks, `cycleLen × 4` from the engine (:4374–4376); returns `cap × sub` when nothing is found.
- **One gap per lane per tick**, shared by every part. The stack's WHEN/FIRST rules, the main drum's and the
  kit's own hits have no gap of their own.
- Rests (`Router.swift:5198–5226`): SKIP ends the hit silent; TIE strikes nothing and the sounding note carries
  on; REPEAT replays the nearest earlier column (`euclideousRiffRepeatLookback`, `Derivations.swift:7680`).
  The tied span: `euclideousChainTieExtensionsCore` (:7619–7671), bound `min(64, walkPeriod × EVERY)` hits.
  A tied note lasts `gap + min(gate length, tied span)` (`Router.swift:4980`).
- NEXT is never ended by the gap; rule (b)1 ends it. STRUM falls back to the gap for an infinite length (:6160).

## (f) A note withheld by grid CHANCE

- Grid CHANCE is session-wide (`PluginState.euclideousGridChance`, `Models.swift:4983`), **melodic lanes only**
  (`!kitLane`, `Router.swift:5071, 5130, 5307`). DRUM lanes have `drumChance` / `secondChance`
  (`Models.swift:975–976`, rolled `Router.swift:5639–5646`).
- Roll sites: POLY riff :5101 (**POLY is gated**; `Docs/pending-tasks.md:240` is stale), MONO riff :5164, stack
  on a hit :5325, gap stack :6684.
- Moves on: the riff melody (`advOrd`, :4491), the stack sequence (`notesK` :5308), both walks (pure functions
  of position; HIT reads the riff walk's ordinal, :4499–4503, :567), RESETS (:4140), CC (:4803–4815).
- Does not: hit-count ratchet counters when nothing is sent on that output (:5964–5975); the strip's note feed
  (no entry); the stack's FILL-FLAT latch (the roll returns first, :5327 — the riff's latch does advance).
- **A withheld note does not end the part's NEXT holds.** They wait for the next note that sounds.

## (g) ALT

- `EuclideousAltPart` (`Models.swift:2489–2507`): `velOn/vel` 1…127, `gateOn/gate` 1…99 %.
- Gate: decided per hit (`Router.swift:4513–4529`); a note with an ALT gate bypasses the GATE tab and lasts
  `max(min note, share × lane gap)` (:4958, :4978; `euclideousPitchGateBeats`, `Derivations.swift:6050`); the
  same in RUN/STRUM and gap stacks.
- Velocity: ALT VEL replaces MIX VEL as the scale on the walk's velocity (:4534–4535, :562–573; DRUM :5494,
  :5537).
- Possible built inconsistency, not checked against tests: some DRUM-lane `addPitch` sites pass `gate:` and not
  `altRiffGate ?? gate` (:5478–5482, :5494, :5497, :5520–5529).

## (h) Where the fields are stored or copied

- `EuclidLine` Codable: encode synthesised; decode hand-written (`Models.swift:1852–2241`). **A new field needs
  a `decodeIfPresent` line or it is lost on load.**
- Render snapshot: none of the per-part fields ride the fresh `EuclidLine` literal
  (`SnapshotBuilder.swift:401–552`); they are baked into `EuclideousMelVelSnap`, `EuclideousGateSnap`,
  `EuclideousKitSnap` (`Snapshot.swift:241–394`, built `SnapshotBuilder.swift:600–656`). New fields need new
  snap entries.
- Scenes store whole `EuclidLine`s (`Engine/FourfoldScenes.swift:88, 120, 134`): automatic, nil travels as nil.
- Undo: `EuclideousUndoSnapshot.lines` (`Models.swift:5751`): automatic.
- LOCK: an opt-in field list (`Engine/EuclideousLock.swift:99–289`); gate and velocity are deliberately not in
  it. Nothing to add.
- Lane copy/paste: none (only an unreachable riff clipboard, `UI/EuclideousPage.swift:1792`). APPLY TO ALL:
  removed (`Derivations.swift:14077`).
- Random: touches named rhythm/riff/notes fields only (`Engine/EuclideousRandom.swift:779–866`); it cannot
  reach the new fields.
- User presets and AU full state: one JSON codec (`PresetStore.swift:28–45`,
  `FourfoldAudioUnit.swift:1607–1660`).
- Factory presets: the old 22 set only the legacy `gate`; the 41 extended write through the page's own writers
  (`EuclideousPresetsExtended.swift:111–127` and uses).
- Host parameters: 70 (`Engine/FourfoldParam.swift:53–116`, tree `FourfoldAudioUnit.swift:1196–1245`). "Riff
  Gate" / "Stack Gate" write the legacy `gate` / `notesGate`; "Riff Velocity" / "Stack Velocity" write
  `velocityAbsolute` / `notesVelocity`. None is SHORT, LONG or MIN.
- Load-time migrations touch the velocity walks (`copyRiffToDrumVelWalk`, `ensureKitWalk`,
  `Models.swift:2239–2240, 1188–1216`); they must not write a mode.

## (i) Where lanes and documents are created

- A new session is built in code: `PluginState.makeInit()` (`Models.swift:5633–5653`) leaves `euclideousLines`
  nil; lanes come from `euclideousLinesResolved` (:4851–4876) → `euclideousDefaultLine(i)` (:4802–4840).
- **User-reached:** a fresh plug-in instance with no saved state (`FourfoldAudioUnit.swift:1176–1184`; the
  standalone app with no saved file is the same) and the NEW row (`PresetBrowser.swift:66, 95–97` →
  `FourfoldRootView.swift:978` → `loadNewSession`, `FourfoldAudioUnit.swift:1387`). Loading a factory preset
  (:1401) is user-reached but must stay AS SAVED.
- **Not user-reached:** `resetToFreshInit` (:1394, harness only); bare `EuclidLine()` — 168 in the factory
  preset builders (`EuclideousPresets.swift:77…`), LOCK bases (`EuclideousLock.swift:269, 449, 454, 461`),
  out-of-range fallbacks (`Derivations.swift:2128, 6240, 6248, 6271, 8655, 6435`; `Router.swift:192–193`;
  `EuclideousRandom.swift:868–869`; `UI/EuclideousPage.swift:908, 4777, 4808, 9341, 14364`;
  `UI/CCPanelViews.swift:361`); seeded variants (`EuclidLine(noteSel: .all)` etc.) in UI fallbacks and
  `euclidLinesForEditing` padding (`Models.swift:3753`).
- No action resets or clears a lane ("RESET LANE", `EuclideousPage.swift:5128`, is a RESETS control).
- Creation and decoding do not share code, but **an untouched saved session and a new one resolve through the
  same `euclideousDefaultLine`**, which is why the mode has to be written into the document at creation.
- Harness golden documents are all built in code from `resetToFreshInit()` or `loadFactoryPreset`
  (`Scripts/fourfold-harness/Harness/HarnessApp.swift:168–180, 243, 313, 371, 463, 511`). They stay AS SAVED.

## (j) The tabs' frames

- One layout for both tabs: `euclideousVelTabV2Layout(width:height:)` (`Derivations.swift:15289–15334`, struct
  :15254–15288), mounted at `UI/EuclideousPage.swift:4550–4556`, called :7165. Header 14 tall; view starts 5
  below it and is `blockH − 32` tall; value column 40; grid button 40; track height = the view's height.
- Track height today (computed from the pure function; the tests pin only bounds):

| Layout | Track W × H, pt |
|---|---|
| Landscape reference 1190×726 | 26 × 156 |
| Portrait reference 814×1102 | 28 × 157 |
| Pro 11 landscape 1210×834 | 28 × 210 |
| Pro 11 portrait 834×1210 | 30 × 193 |
| 13-inch landscape (grown ×1.15) | about 30 × 275 |
| 13-inch portrait (grown ×1.2) | about 40 × 205 |
| Compact reference 730×594, real header | about 50 × 115 |

- With a 44-canvas switch (23 pt) and 10 (5 pt) under it the track loses about 28 pt: 128 at the landscape
  reference, about 87 in Compact. A 16 pt OFF zone is 12.5 % and about 18 % of those: under a fifth everywhere.
- Sliders: `velSlider` `EuclideousPage.swift:7299–7371`, `gateSlider` :7520–7596; mapping
  `Derivations.swift:15350–15359` (velocity) and :15622–15629 (gate, 20 stops); band :15361, :15698 (2 pt
  minimum — **there is no "flat bar"**; that name exists only on the lane strip); range drag :15633–15690.
- HIT | STEP segment: `riffHitStepSegment` `EuclideousPage.swift:7030–7041`, container :7019–7029; on the tabs
  :7412–7420 (20 tall, radius 6).
- Live values: one byte per part in `Router.drumLiveGate` (`Router.swift:511`, written :2335–2345; the stop
  index + 1), read through `Kernel.drumLiveGatePacked()` (`Kernel.swift:135–136`) and polled at 30 Hz
  (`Shared/FourfoldRootView.swift:134`) into `DrumLiveVelModel` (`Derivations.swift:15168–15216`).
- Tile: `drumWalkTile` `EuclideousPage.swift:7468–7491`; lit/unlit `euclideousVelGateCellLook`
  (`Derivations.swift:15064–15069`).
- Strip: `EuclideousStripHit` (`Derivations.swift:11271–11291`) and `LaneStripDrumOutput`
  (`Engine/LaneStripBands.swift:645–654`) carry no velocity, gate or withheld state; painters
  `UI/LaneStripBandPainter.swift:97, 265`; the 0.42 dim token `EuclideousLaneDimStyle` (`Derivations.swift:11829`).
- VoiceOver: sliders `EuclideousPage.swift:7360–7370, 7585–7595`; live text :7260–7263.
- Undo: sliders use `editStep`, taps use `edit` (`EuclideousPage.swift:1950, 1954`).
- Layout tests: `Tests/VelocityTabV2Tests.swift:105–137`, `Tests/GateTabTests.swift:16–36`, ten sizes from
  `Tests/DrumKitTabTests.swift:171–186`.

## Where the ferry contradicts the code

- 1.4 "a lane cleared or initialised by the user": no such action exists.
- 1.8 and test 24 "LOCK, lane copy, APPLY TO ALL carry the mode": LOCK does not hold these fields; the other
  two do not exist.
- 1.8 "If SHORT or LONG is a host parameter": neither is, nor is MIN.
- 2.3 "extend the built function": the built gap has no notion of a part.
- 2.4 "a tempo change may stretch it": it will not; offs are absolute samples.
- 2.7 "note-off integrity on … scene load": a SCENES slot landing ends nothing today; notes run to their own
  ends. Kept as built.
- 2.7 "LET RING … each note": ratcheted stack strikes bypass LET RING today. Kept as built.
- 3.5 "the flat bar": does not exist on these tabs.
- 3.7: a gate double-tap resets one slider today. ABS and REL reset the pair, as 3.7 says; AS SAVED is as built.
- Test 15 "cleared, gives back the MIN it had": no control clears OFF without setting a value; only undo does.
- (f): POLY riff is gated by grid CHANCE today; pending-tasks says otherwise.

---

# Step 2 — adversarial review of the code this ferry reuses (2026-12-22)

Two independent read-only reviewers: one on note lengths, endings and the voice table, one on the gap and tie
functions and on whether each part's next due step can be computed ahead. Nothing was built or run. "Confirmed"
means I re-read the cited lines myself; "read by the reviewer" means I did not.

**Baseline (step 3, first half).** The golden oracle on unmodified `feature/gate-modes` (= main 275a7765):
`diff Scripts/fourfold-harness/golden.txt build/fourfold-harness/golden.txt` is empty; 64 documents, 134,752
events, hash 89f6bced08314779.

## Bugs in released behaviour (AS SAVED keeps every one of them; each is a DECIDE for Paul)

R1. **An off inside the current buffer is put on the wire before that buffer's strikes are decided.** Confirmed:
`drainDue` runs first in `process()` (`Router.swift:2942`) and closes every voice whose off falls in the window,
sending the off with its future time and lowering the count (:2106–2111, :2094–2101); `emitOneOutput` does the
same for a note that starts and ends in one window (:2361, :2365). A later strike of the same key at an EARLIER
sample in that window then finds the count at 0 and sends a bare note-on (:1916). On the wire: on, then the old
note's off — the new note is cut short. Needs two notes on one key (cable, channel, pitch) with the old off and
the new on inside one buffer: two lanes or parts sharing an output, or ratchets when MIN NOTE exceeds the slot.
**This is the hardest case for 2.5 and cannot be fixed by "drop the old note's end": the end is already sent.**

R2. **A tied note's length counts the first gap twice** (`Router.swift:4980`, `Derivations.swift:7667–7670`;
the ALT GATE form `Derivations.swift:6051`). Confirmed by arithmetic: length = gap to the next hit + min(gate,
distance to the last tied hit). Right only on even spacing. Hits at 0 (note), 3 (tied rest), 4 (note) with a
long gate: 6 steps, 2 over the next note, and nothing ends it. Hits at 0, 1 (tied), 4: 2 steps, 2 short.

R3. **The SAME-NOTE GAP guard's one-hit lookahead reads `advOrd + 1`** (`Router.swift:4790`). Confirmed. Wrong
when the riff advances per STEP with rests between hits, across a melody restart, and when the next hit is a
REPEAT rest (rank 0 "never matches", :4785, but REPEAT re-strikes the same note). The CC lookahead (:4807) shares
it (read by the reviewer). It also ignores ALT OCT and the FILL rank climb.

R4. **The guard's horizon is the lane's next pattern hit for the stack and for DRUM lanes** (:4967–4973).
Confirmed for the cut itself (finding (d)); read by the reviewer: gap stacks (`strikeGap`, :6676–6694) and
rest-tick kit notes get no gap at all, and a stack note is cut at a lane hit on which the stack does not play.

R5. **MIN NOTE is applied after the caps** (:4982, :6021, :6047, :6111). Confirmed: `max(min, capped)`. A 50 ms
MIN NOTE on a 45 ms gap puts the off 5 ms after the next on; with R1 the next note can last 5 ms.

R6. **A NEXT hold on a lane whose own pool empties while another lane keeps the row alive is not ended**
(:5576, :6268; read by the reviewer). The whole-session case is healed by the kernel's leak net after ≥ 1 s
(`Kernel.swift:673–683`, confirmed); the reviewer's "until stop" holds only for the per-lane case.

R7. Read by the reviewer, not re-read by me: LET RING counts rhythm hits where it should count walk positions
when the riff advances per STEP (:4951–4954); on a FILL lane the gap, tie lookahead and stack ordinal use a
synthetic tick where the strike uses the host beat (:4375, :5003, :5301); the tie lookahead omits the FILL-HITS
advance, RIFF SOURCE and the stack's FIRST rule (:5005, :5399–5418); its bound assumes HIT advance (:5007); hit
stacks and gap stacks read FIRST from different rank sources (:5302 vs :6644); a ratchet strike 2…n deferred by
FEEL/NUDGE regains "ends the part's holds" (:6026, :3407, :2568); kit CHANCE on rest targets repeats one roll
(:5565, :5642).

## What the reviewers found correct

Refcount decrement is guarded and cannot underflow; a refused strike sends nothing; own and ALL voices carry the
same tags so every sweep closes both; the output-mute clamp cannot give a zero or negative length; channel and
mask changes close on the stored cable and channel; transport edge, panic and session flushes close everything;
`euclideousNextChainHitGapBeats` is right across restarts, the wrap, BKW and PING-PONG, with OFFSET and tilt, and
for `hitsAhead`; swing is applied to on and off alike.

## Consequences for the build (none threatens the rule)

C1. **ABS/REL voices are not pre-closed.** A voice from an ABS or REL part gets a flag; `drainDue` at the top of
the window skips it, and a second drain after the window's strikes (and on every early return of `process()`)
closes it. So while the window's strikes are decided, an ABS/REL voice is still open and 2.5 can end it at the
new note-on and drop its end. AS SAVED voices keep the built drain, byte for byte. **Limit, reported:** when the
OLD note is AS SAVED and its own off falls later in the same buffer than a new ABS/REL note-on of that key, R1
still applies (the off was sent before the new note existed). Fixing that means changing AS SAVED's emission.

C2. **Nothing from R2 or R3 is reused.** ABS/REL ties use 2.3's T and G2, computed by a fresh forward scan;
Addendum A.1's pitch prediction uses the real next ordinal and the pure CHANCE functions
(`euclideousRiffGridChancePasses`, `Derivations.swift:10185`; stack :10199, :10206; drum :10172).

C3. **Per-part due steps: computable on a plain lane** by a tick scan over `euclideousLaneChainTick`
(`Derivations.swift:7431`) with a per-part test — riff: a lane hit (SKIP counts, TIE does not strike, REPEAT
strikes); stack: `euclideousNotesStepChosen`, FIRST, gap stacks on rest ticks (:10425–10519); main drum: a hit
that is not a swap source or target (`euclideousSwapSourcePicked`, :7555); kit: `euclideousDrumKitStep`
(`DrumKitPhrase.swift:91`). **Not computable ahead:** FILL regions (the owner latch and its counters), ANSWER
(AVOID, MEET, TRADE, SHADOW, ECHO), ribbon LOOP/CONTINUE and live holds, RIFF SOURCE readers. There the part
uses the lane gap, as 2.3 allows for fills; each case goes in the report.

C4. **ABS/REL notes never use `Int64.max`**, so R6 cannot strand one: every new-mode note has its own finite end.

C5. **The voice table: 512, with the count widened to UInt16** (a `UInt8` count would trap at 256 voices on one
key). An AS SAVED strike is still refused at 256 voices in use, so a session with no ABS/REL part behaves as
built at the limit.

C6. MIN NOTE for ABS/REL is applied before the pitch-repeat gap of Addendum A.1 is taken, and the gap is never
allowed to push a length under MIN NOTE (the repeat then ends at the same sample, 2.5), so R5 is not inherited.

## Addendum B.1 — the gap inside a FILL region CAN be worked out (read 2026-12-22, before step 5; not built yet)

`iterateTicks` holds everything the fill's own spacing needs at the moment a slot strikes, all from pure functions of the region in force (`FillRegion.swift`): slot k's host
beat with SPEED and RUSH applied (`euclideousFillSlotHostBeat`), how many slots there are (`euclideousFillCount`), which step each plays under ORDER (`euclideousFillSourceStep`,
SHUFFLE's permutation already in scratch), which BREAK drops (`euclideousFillBreakDrops`), and HITS per slot (ALL, FLIP, KEEP, BUILD: `Router.swift:2749–2756`). So G inside a
region = the host beat of the next slot after k that is a hit under HITS and isn't dropped, less this slot's; after the last such slot, the first due hit of the lane at or after
the region's end E. There is therefore no fall back to the lane's normal gap in a fill, and no smear at ×2. Still not seen: a NEXT region (one that begins after this note, when
the note starts on the ×1 lane before it) — G there runs to the lane's next ×1 hit or the region's start slot, whichever is first; its owner is only latched when it begins.

## Step 4 notes — readings of the text (each is mine, for Paul to check)

- **A finite SHORT over a NEXT LONG.** Stored SHORT 1/4 with LONG NEXT on a dense lane converts to SHORT over LONG (500 ms over a 125 ms gap). SHORT is held at LONG: the part's
  next note already ended that note there.
- **The average gap** uses the pattern the lane plays: COPY / FILL and EUCLID FROM, a custom pattern and a DRUM lane's RATE pad are included.
- **A new session stamps all four parts of all four lanes**, so its DRUM and KIT parts are ABS when the session is switched to DRUM.
- **A tie between two slider steps goes up.**

---

# Step 5 — lengths and endings (2026-12-22)

## How often the 2.5 limit happens (Addendum B.2)

One AS SAVED lane (E(5,8)) and one REL lane (E(7,16), 50 and 100) on one output, channel and pool, 64 bars, SAME-NOTE GAP on, at 93, 120, 123 and 141 BPM. A new note counts as cut when its key goes silent more than
2 samples before both its own length and its key's next strike (`testHowOftenThe25LimitHappens`).

| Old lane | 64 frames | 256 | 1024 |
|---|---|---|---|
| NEXT (the default) | 0 of 488 | 0 | 0 |
| 1/16 stops, on the grid | 0 of 488 | 0 | 0 |
| 1/16. stops, 27 % of a step late | 0 of 448 | 0 | 0 |
| **Aimed at the limit:** 1/16 stops, 5 % of a step late (4 to 8 ms) | 0 of 448 | 0 | **19 to 32 of 448 (4 to 7 %)** |

The worst cut took 475 ms off a note. On the grid it first measured 10 of 488 (120 BPM, 64 frames): an old off meant for the very instant a new note starts rounded one sample after it. The ABS / REL note now starts
at that off (at most 2 samples later); what the AS SAVED part sends is unchanged.

## The lane-gap fallback, worked through (Addendum B.3)

- **ANSWER.** Lane 2 hits every 1/16 (125 ms at 120 BPM) and AVOIDs lane 1, which hits every other 1/16. Lane 2 sounds every 250 ms. Its gap is 125 ms, to its own next PATTERN hit, though AVOID silences that hit: at
  REL 100 % a note lasts 125 ms and leaves 125 ms of silence. It does not stretch over the avoided hit (as for CHANCE and mutes, §2.3).
- **Ribbon hold.** E(5,8) at 1/16, a finger on riff column 5: every hit plays that column, at gaps of 2, 1, 2, 1, 2 steps. At REL 100 % each note ends at the next hit. TIE rests are not looked for under the finger.
- **A held drum pad** plays every step whatever the pattern: its gap is one step, so REL 50 % is half a step.

## R8 — a second hanging note in RELEASED behaviour (found by the stress run; logged, NOT fixed)

A DRUM lane with the RATCH tab on: a deferred ratchet strike sounds in the same buffer in which the lane turns MELODIC (the DRUM | MELODIC switch, or a scene). The mode change ends the lane's notes stamped at the buffer's
START (`cutLaneVoices(li, atSample: windowStart)`), so the strike's off is stamped before its on and the drum hangs until that note plays again or the transport stops. `testR8AnOffStampedBeforeItsOn`. ABS and REL notes never
end before they begin, so they cannot.

## Readings and limits (mine, for Paul to check)

- **POLY riff**: the text gives no rule. A note keeps its drawn LENGTH, then the row's share of the gap after it (a tie's rule).
- **RUN** keeps its slot (the shorter of the row's length and the slot). **Pad REPEAT**: each strike is one of a run, min(P, 100) % of the division or the row's time.
- **Two lanes on one key at one instant**: onsets can round a sample apart; within 2 samples they are one instant and the later lane's length holds, so the result does not depend on the buffer.
- **A repeat known only across a chord change** (CHORDS on), in a fill that moves ranks, under a mask, ANSWER, STRUM or RUN, or on a held pad has no early gap; it ends at the same sample (Addendum A.1's "can't be known").
- **Ratchet strikes** follow §2.7 exactly: at REL 100 % one strike ends at the next one's sample, with no guard gap.
- **MONO**: there is no mono output in Fourfold; "MONO ends the last note" was the GATE TAB rule itself, which ABS and REL replace. Overlap stands.
- **The held-note limit**: 256 slots for ABS and REL notes beside the built 256 for AS SAVED ones. A note takes two slots per output (its own and ALL), so all eight parts hold 16 notes each on one output; a part sent to
  all four outputs uses eight per note. Full: the oldest ABS or REL note ends.
- **At a one-sample boundary**: an earlier strike of another lane decided after a later one on the same key ends one sample before it.
- **What strikes is unchanged**: 40 random documents struck exactly the same notes with every part in ABS or REL as AS SAVED, at 64, 256 and 1024 frames. In the BUILT engine half of those documents already strike
  differently at different buffer sizes; where strikes agree, note ends agree to one sample (20,880 compared).

---

# Steps 6 to 9 — OFF, the tabs, the strip, VoiceOver (2026-12-22)

## Readings and limits (mine, for Paul to check)

- **An OFF step on an AS SAVED part ends that PART's own held notes**, at the moment the note would have started (with its FEEL / NUDGE). Read literally, "exactly the held notes that the note itself would have ended" could also take
  in another part's ABS or REL note on the same pitch (2.5); a silent step doesn't end another part's note here. It ends nothing where the note wouldn't have gone out anyway: a muted lane, a hit AVOID / MEET silences, a traded hit,
  a failed CHANCE.
- **RATCH hit counts**: a melodic OFF hit that sends nothing doesn't count, as a failed grid CHANCE doesn't; a DRUM lane's does, as its drum CHANCE does.
- **A held STACK cell, a held drum pad and the pool audition** are the user's own notes: never muted, and they play as row 2. A ribbon hold is performance, so OFF applies.
- **LAND on a DRUM lane**: only LAND's own note is exempt; the lane's own drum on that step follows its mute.
- **HIT walks** already count pattern hits, so nothing changed there (2.9 confirmed by test).
- **MIN after a drag into OFF** keeps the value the drag began at, not the 1 it passed on the way.
- **Dragging the band while SHORT or MIN is OFF** moves LONG or MAX alone, from either track.
- **The velocity meter** now uses the sliders' own scale, so it still lines up with the thumbs above the OFF zone.
- **The rolls' coming notes** (MUTE tab) draw ABS and REL lengths from the engine's own gap function and leave out withheld notes. Not predicted there: fills (as before), and a POLY note above 100 % (drawn no longer than its last gap).
- **The strip** marks HIT walks too, so nothing was left undimmed (4.2). Steps inside a fill region are never dimmed.
- **3.5's "flat bar"** doesn't exist on these tabs; nothing to remove.

## Frames

Only the GATE tab's sliders view changed: the switch (the view's width × 23, touch 44 up over the header), 5, then the sliders. Blocks, headers, controls, grid buttons and the whole VELOCITY tab keep their frames; every velocity track
gains the 16 pt OFF zone inside its built frame. Zone share: 12.5 % at the references, 18.4 % at worst (Compact with its real header): under a fifth everywhere.

| Layout | GATE slider height, before → after (pt) |
|---|---|
| Landscape and portrait references | 156 → 128 |
| Pro 11 landscape / portrait | 210 → 182 / 192 → 164 |
| Air 13 landscape / portrait | 305 → 277 / 244 → 216 |
| Pro 13 landscape / portrait | 309 → 281 / 248 → 220 |
| Compact reference / with its real header / 1366×1024 | 162 → 134 / 115 → 87 / 592 → 564 |

(13-inch sizes are the raw layout's, before the page's own scaling.)

## What 1.1.0 does with a session saved by this build (§9.5, from the decoder; not tried on a device)

It opens. 1.1.0 ignores the new fields, so an ABS or REL part plays its built stops: a new session's are unset, so its notes run to the next one (NEXT). A part at velocity OFF plays its stored MIN; a gate OFF row plays. If 1.1.0 then
saves the session, the new fields are gone and this build opens those parts AS SAVED.

---

# R6 and R8 fixed on main (2026-12-22, 6e44436c), merged here

R6 needs a lane that reads MIDI IN ALONE (its SOURCES chips): with KEY also feeding it, as in this branch's first test, the lane simply plays on. That test did not show the bug and is gone; `HangingNoteTests` does. The rest of step 2's list is unchanged
(R1 to R5, R7: logged, not fixed), and one more is logged on main: ANSWER with BORROW stamps some offs 480 samples before their own on.
