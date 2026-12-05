# DRUM POOL ferry — findings (code map before any edit)

Ratified by Paul 2026-12-05 ("Fourfold MODE + STACK · drum pool" canvas). Branch `feature/drum-riff`,
after DRUM RIFF. Fourfold only; `AUExtension/` frozen. No migration (§0.2). Audited against the raw
ferry text.

## Summary
Each DRUM lane gets a pool of 8 drums (set up on MODE beside the main drum). The STACK tab LIGHTS which
of them play; the second drum's rules (SWAP/LAYER, Euclid, DELAY, COUNT) move from MODE to STACK; ORDER
picks which lit rank each second-drum hit plays (ONE voice only). The STACK grid's drum columns become a
live punch-in. Both outputs move to MODE (DRUM A–D = riff mask, STACK A–D = stack mask). Pools default to
GM by lane; the session template default flips to GM.

## Two decisions the mapping forced
1. **§5.2 template remap CANNOT be built.** The template table (`EuclideousKitTemplate` /
   `EuclideousKitRank`, `KitTemplates.swift:13-26`) stores only `(note, name)` per pad plus a device
   `keys: [(note,name)]` list. Names are abbreviated/reused device labels ("SYN1", "PAD 1", duplicate
   "KICK"); there is **no canonical GM-drum identity per pad** and no `gmNote`/role field. So a device→
   device remap via GM has no basis. Per the ferry's own **§5.3**: build everything else, skip §5.2,
   report. A lane created under a non-GM template therefore gets the raw GM §1.2 pool (the §1.2
   "remapped as §5 does" clause is a no-op without §5.2).
2. **§2.2 "stack step s" is CLOSED-FORM.** The second drum has NO running counter today — DRUM COUNT
   decides every note backward at its target tick from `euclideousSwapSourcePicked`, with resets implicit
   via `originTickO`. So `s` = the count of fired second-drum targets since the lane's rhythm origin
   (`originTickO`), computed closed-form like `euclideousChainHitsBefore`. This gives §2.2 exactly
   (delayed / two-source-one-target counted once; reset at transport start + RESETS rhythm restart fall
   out of the origin) with **no new render-thread state**, honouring invariant 2.

## (a) MODE drum card
- `poolTabContent` `EuclideousPage.swift:8892`; DRUM branch `:8898` (fixed rows, no scroll).
- Row heights: `euclideousDrumRowHeights(contentAreaH:)` `Derivations.swift:13850` — natural
  `[34,48,50,42,34]` = MODE·DRUM·SWAP·swapPattern·COUNT (sum 208), scaled by `k=contentAreaH/208` when
  shorter; one fn for both references.
- DRUM selector = `drumField` `:9543` + `drumChevron` `:9570` + stopped audition `drumAudition` `:9637`
  → `onKitAudition`. Template stepping `euclideousDrumStepInSet` `Derivations.swift:14008`, scrub
  `euclideousDrumScrubNote` `:13994`, snap `euclideousSnapInDirection` `:13986`, off-template
  `euclideousDrumNoteOffTemplate` `:14014`. Note name `euclideousNoteViewName`.
- Second-drum block to MOVE to STACK: `swapRow` `:9669` (pills `swapPills :9686`; **swapSelector `:9706`
  REMOVED**; 4 `swapBox` HITS·OF·OFFSET·DELAY `:9795`), `swapPatternRow` `:9883`
  (`euclideousSwapPatternCells`), `countRow` `:9834` (HITS 50·MISSES 60·PASSES 60 + FIRST/MID/LAST).

## (b) Second drum — fields, engine, every swapNote reader
- Fields/resolvers `Models.swift:895-933`; `swapNoteResolved(lane:)` `:920`, default `[35,37,46,38]`
  `:927`. Snapshot `EuclideousKitSnap.swapNote[]` `Snapshot.swift:340`, baked `SnapshotBuilder.swift:567`
  (unconditional) + `:584`.
- Engine: decision `Router.swift:4049-4067` (note chosen `:4057` `euclideousKit.swapNote[lineIndex]`);
  `secondActive :4146`; normal emit `:5175` (`addPitch(altNotesNote ?? Int(sn), notesLayer:true,
  rank: rkSecond)`, `secondDrumPitchIdx` set here); FILL second emit `:5165`. Closed-form picker
  `euclideousSwapSourcePicked` `Derivations.swift:7347`; `euclideousChainMissesBefore :7299`,
  `euclideousChainPassIndexAt :7305`, `euclideousPassHitOrdinal :7327`. No running counter; the RESETS
  guard is `srcTick >= ph.originTickO` `:4056`.
- **Every `swapNote` reader** (→ §6 replaces the display/sound note with the §2.3 pool note):
  - SOUND: `Router.swift:4057` (chosen note), `:5165` (FILL second), `:5175` (emit). Bake
    `SnapshotBuilder.swift:567/584`; store `Snapshot.swift:340`. Model copy `Derivations.swift:14318`.
  - DISPLAY: strip chips `EuclideousPage.swift:3105` → `euclideousStripHits`/`Legs`
    (`Derivations.swift:10906/10975/11005/11016`); MIX tile `MixPanelV2Views.swift:325/330`; FILL 2ND
    `FillTabV2.swift:299`, preview `FillPreview.swift:247`; ALT seed `EuclideousPage.swift:4582/4703/
    4714/4721`, chip override `:3177/3185`; VoiceOver `:9757`.
  - CONTROL (REMOVED with the MODE selector): `EuclideousPage.swift:9707/9746/9748/9779/9781` + audition
    `:9785`. Fill-memo cache key `:5697`.
  - (`HocketText.swapNote` `Derivations.swift:12355` is an unrelated String constant — excluded.)

## (g) FILL / ALT note paths
- FILL: `.main`→drumNote, `.third`→`fillThird` (`Snapshot.swift:386`), `.second`→`swapNote`
  (`Router.swift:5163-5165`, gated `notesOn`). 2ND = swapNote → §2.3; 3RD keeps its own `fillThird`.
- ALT: `altNotesNote` override (`Router.swift:4236/4250`), applied `:5175` (`altNotesNote ?? sn`). No
  `AltCard.swift` file; ALT UI = `AltCardViews.swift` + `EuclideousPage.swift:4578` (pill seeds from
  `swapNoteResolved` at `:4703/4714/4721`).

## (f) Harmony drum template
- `PluginState.euclideousDrumTemplate: String?` `Models.swift:4448`, resolver `?? "all"` `:4449`.
  **Default today = ALL NOTES** (`nil⇒"all"`) — §5.1 flips this to GM (Paul confirmed). Picker
  `euclideousDrumTemplatePickerItems` `KitTemplates.swift:166` (ALL NOTES, GENERAL MIDI, then APPS +
  HARDWARE device rows). Setter `onSetDrumTemplate` `FourfoldRootView.swift:616` writes the id only,
  **leaves lane notes unchanged** (filter-only). Filter set `euclideousDrumTemplateNotes`
  `KitTemplates.swift:158` (the device's full `keys`). **Table has no GM-drum-per-pad → §5.3.**

## (c)(d)(e) STACK tab / grid / routing
- ORDER resolver `euclideousRowsResolve(…litOrder:…hitOrdinal:)` `PlayAsRows.swift:185` — alloc-free.
  §2.3 = run with `orderChain: notesOrderChainResolved`, `voicesChain: nil` (VOICES 1), `spreadChain:
  nil`, `roles: 0`, `bassOn: false`, shift/drift as stored, `litOrder` = the lit ranks, `hitOrdinal: s`;
  take `out[0]` → `drumPool[rank-1]`. Not on drum: VOICES, SPREAD, BASS, WHEN RIFF, repeat roles.
- STACK tab: `notesTabContent` `EuclideousPage.swift:7446` (layout `euclideousPlayAsRowsLayout`;
  `lay.orderRow`/`lay.ranks`/`lay.content`). ORDER row `notesChainRow(kind:.order)` `:7456` (SHIFT badge
  `euclideousShiftBadgeShown` `:7758`). Drum dim/inert gate in the `.notes` dispatch
  `EuclideousPage.swift:4446-4449` — remove for drum, build the drum STACK.
- STACK grid: `EuclideousStackGridRow` `StackGrid.swift:35` (ranks 1-8 + TOP/TOP-1/TOP-2 conditional;
  TOP 2 has no row). Layout `euclideousStackGridLayout(box:)` `:199`; look `euclideousStackCellLook`
  `:169`.
- **Routing §2.6 ALREADY HOLDS:** second drum → notes part `2·lane+1` (`partOut` SIMD8 `Router.swift:575`)
  → `notesOutMask` (`:2677`); main → riff part → `riffOutMask`. OUT's STACK A-D writes `notesOutMask`,
  DRUM A-D writes `riffOutMask` — what MIX's A-D discs (`euclideousJackToggle`) already write. No engine
  change for §2.6.

## Contradictions reported (§11.7)
1. §5.2 remap unbuildable (no GM-drum-per-pad) → §5.3.
2. §2.2's "running counter" → closed-form `s` (better fit; no new state).
3. §2.6 routing already correct (second drum already on the notes mask) — a no-op engine-wise.
4. §5.1 default→GM reverses today's ALL NOTES default for every session (Paul confirmed GM).
5. §1.2's "remapped as §5 does" for non-GM-session lane-create is a no-op without §5.2 (raw GM pool).
