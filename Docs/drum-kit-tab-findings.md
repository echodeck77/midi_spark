# DRUM KIT TAB ferry — step 1 findings (2026-12-07)

Branch `feature/drum-kit-tab`, cut from `origin/main` bba23f17 (Paul chose option A: every prerequisite is on main; land each
green step). `feature/drum-riff` (f7c50c6b) is strictly behind main — its four DRUM RIFF AMD 1 commits are on main as af2112a5…6ff9365c.
Ferry text: `Docs/ferry-drum-kit-tab.md`.

## (a) The drum card on the POOL tab as built
- Layout `euclideousDrumKitCardLayout` — `Engine/Derivations.swift` (MARK DRUM KIT §3, ~:14780). Row A = TEMPLATE | DRUM selector,
  halves 8 apart, 40 · KIT drop-down half width, 32 · eight selectors full width, 2 × 4, 40 tall, 6 between rows, 8 across · OUT 32;
  rows 4 apart; natural 202 (the MODE row left with HEADER MODE). Shorter areas scale every row by one factor.
- Frames — reference landscape 360.67 × 229: template (0,0,176.3,40) · drum (184.3,0,176.3,40) · kit (0,44,176.3,32) ·
  cells 84.2 × 40 at y 80 / 126 · out (0,170,360.7,32) · 27 spare. Portrait 367 × 229.67: halves 179.5, cells 85.75 wide. No floor flags.
- Views (`UI/EuclideousPage.swift`): `drumKitCard` :9652 · `drumDropDown` :9753 (key "TEMPLATE"/"KIT" inside, 13 pt value, radius 10,
  40 % lane border when linked) · `drumMainSelector` :9776 ("DRUM" key inside, 1.5 lane border) · `drumKitCell` :9806 (lane-colour
  chevrons, grey when linked) · `drumPoolOutRow` :9937.
- Off-template look: 1 pt dashed #8A909A border + 0.6 opacity — kit cell :9858, `drumField` :9534, second drum :10108.

## (b) The header as built
- MELODIC | DRUM `headerModeSwitch` :2819 — leads the UTILITIES group before the masters; 96 × 24, radius 9, 9 pt labels. One tap =
  one undo step via `euclideousSetSessionMode` (every lane's `laneMode`; to DRUM turns riffOn/notesOn on; settles kit links).
- Masters `headerMasterButton` :2751 — 124 × 24 drawn in the 44 row, radius 9.
- Harmony status button + HOLD/LATCH `headerNotes` :2678 — drawn in both modes.
- Widths: UTILITIES 546 landscape; layout A needs a 1075.88 container (iPad mini 6 = 1101), B at 753.88.

## (c) The session-wide drum template
- Already removed from the UI by DRUM KIT step 5 (b4a3629f): HARMONY's strip / all-drum page (`HarmonyPage.swift:55` passes
  `hasDrums: false`; dead metrics left in `Engine/HarmonyLayout.swift:40–44, 77, 124–178`); the header segment
  (`pageGeometry` :2144 hard-codes it off).
- Still alive: field `PluginState.euclideousDrumTemplate` `Engine/Models.swift:4507`; load step `normalizeDrumTemplatesAtLoad` :4749;
  `SnapshotBuilder.swift:38, 69, 539`; page fallback `drumTemplate` `EuclideousPage.swift:900–905, 2830, 9689, 9796`; undo snapshot
  `Models.swift:5216`, `FourfoldUndoProbe.swift:41`; root `FourfoldRootView.swift:97, 206, 616–621, 861, 1005, 1031, 1239, 1407`;
  AU `FourfoldAudioUnit.swift:309`.
- Per-lane `drumTemplate` (DRUM KIT) has landed: `Models.swift:1001`, nil ⇒ GENERAL MIDI.

## (d) Tabs
- Strip in DRUM mode: POOL · EUCLID · VELOCITY · KIT · RESETS · FILL · ALT · MIX (`Engine/LaneViewStrip.swift:25–32`).
- Panel: VELOCITY · KIT, + DRUM in DEBUG only (`euclideousDrumGridVisible`, `Engine/StackGrid.swift:242–249`) — already hidden in release.

## (e) Following and linking
- `Engine/Derivations.swift:14625–14700`. Leader = lowest DRUM lane with kit or template touched. Untouched ⇒ reads the leader;
  LANE n link reads n (an untouched target is pinned when picked). Template and kit have separate touched/link flags.
  `euclideousDrumKitLabel`: LANE n / built-in kit name / CUSTOM. The kit is filtered by the lane's ONE template today.

## Contradictions (spec vs code)
1. Branch: superseded by Paul (option A).
2. Default template: spec ALL NOTES; code GENERAL MIDI (DRUM KIT D1, DRUM POOL §5.1). Built as the spec says.
3. KIT list: spec = templates + LANE n; code (8d783215) = template kits incl. named GM kits + RECENT + lanes. Built as the spec says.
4. §5 mostly done already; what remains is the readers above and the load step.
5. §4.4: the DRUM grid tab is already release-hidden; kept DEBUG-visible.
6. Header width: a masters-sized switch in MELODIC mode widens the header (reported with the frames in step 4).
7. Sizes: canvas card 682 vs app ≈ 361 ⇒ factor ≈ 0.53 on every canvas number.
