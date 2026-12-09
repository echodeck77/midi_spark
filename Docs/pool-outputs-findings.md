# POOL OUTPUTS — findings

Ferry: `Docs/ferry-pool-outputs.md`. Sizing decision (Paul, chat): copy the RIFF tab's bottom row as built.

## Findings (step 1, committed as `Docs/pool-outputs-findings.md` plus the ferry text as `Docs/ferry-pool-outputs.md`)
Paths: EP = UI/EuclideousPage.swift, DV = Engine/Derivations.swift.

**(a) MELODIC POOL card**
- `poolTabContent` EP:9276. DRUM lanes return `drumKitCard` (EP:9282); the KIT branch can't be reached.
- Rows (VStack, spacing `layout.gap`):
  - `poolNowRow` EP:9347 (POOL plus TEST, 44)
  - `poolSourcesRow` EP:9501 (30)
  - `inputsMidiRow` EP:11079 (30)
  - `listenCanonRow` EP:9245 (DELAY CHORD 44, BY/UNIT steppers; hard-coded labelW 50)
  - a Spacer
  - `inputsApplyAllButton` EP:9336 (30)
- Heights: `euclideousInputsTabLayout` DV:14469, metrics DV:14455:
  - gap 14, then 8 at minimum
  - ideal 44 / 30 / 30 / 44, floor 30
  - labelColumn 50
- The layout is fed `contentAreaH − 44`.
- Label face: 10 pt medium monospaced, `FourfoldStyle.key` #959BA6.
- Content area (`EuclideousLaneCardMetrics` DV:5126): 360.67×233 landscape, 367×233.67 portrait.
- **Existing overflow:** the Spacer adds a 5th gap, so the total is 148 + 5×13 + 30 = 243 > 233, about 10 pt clipped or overflowing. This goes away with the button.
- The "strip" in §1.1 is the card's comet row (chrome above the body), already there.

**(b) Outputs and OCT on the other surfaces**
- RIFF tab: `riffOutputOctaveRow` EP:6328, built from `partOutputToggles` EP:7770 (28 pt discs 4 apart, `editStep(idx,true)` = one undo step per tap) and `partOctaveBoxes` EP:7788 (via `euclideousOctRowLayout` MixPanelV2.swift:564).
- STACK tab: `emitOctRow` EP:8109.
- MIX: MixPanelV2Views.swift:188/241.
- Fields:
  - `riffOutMask` / `notesOutMask` (Models:352)
  - `riffOctave` (Models:463, −2…2)
  - the stack octave is `octave` (Models:289; legacy ±3, clamped −2…2 in views)
- Toggling uses `euclideousJackToggle` (CardBack.swift:504), a plain XOR. **A mask may become all off** (0 is stored, which means silent). The own-output mask is stored as nil. The tabs store octave 0 as nil; MIX stores 0.
- OCT: tap or drag through `EuclideousOctaveTouch`, one undo step per gesture. No engine code cuts notes on an octave change: the octave is read at note resolution, so a change applies from the next note-on and nothing sticks.

**(c) DELAY CHORD**
- Fields: `chordDelay` (Models:745, decode :1712) and `chordDelayResolved` (:1293). Unit: `euclideousCanonUnit` (:4706).
- Snapshot: SnapshotBuilder:497.
- Engine reads, all in the Router:
  - :3059 `canonAnyLane` keeps the row running
  - :3632 records the history
  - :3894 the per-lane delay, leading to `refreshCanonStack` / `mergeCanonStack`
- Display reader: `euclideousPoolGlyphLit` DV:14497 (the INPUTS pip).
- Factory presets with a delay: **only "CANON"** (EuclideousPresets.swift:102, lane 2 at BY 2 bars). It now plays lane 2 undelayed.

**(d) APPLY TO ALL**
- `inputsApplyToAll` EP:9322 calls `euclideousApplyInputsToAll` DV:14436 (inputs, kit, drum, lane mode, swap and ladder fields; never `chordDelay`).
- **No other caller.**
- Tests that use it:
  - InputsV2Tests:49
  - DrumSwapTests:156, :164
  - KitSourceTests:121
  - DrumModeTests:177, :191
  - DrumLadderTests:63
  - part of DrumVelocityTabTests:444
- No "INPUTS MODE test 7" exists under that name.

**Spec ↔ code differences to report:**
- The "as the RIFF tab's" sizes differ (resolved above).
- The MIDI row's built height is 30, so §1.4's "never under 44" makes RIFF and STACK 44.
- The strip is chrome, not a body row.
- The ferry file isn't at `claude/ferry-pool-outputs.md` in either worktree (I'll save it under Docs/).
- The STACK tab's VoiceOver says "Notes", not "Stack". It stays unchanged (§3.2).

