# DRUM RIFF AMENDMENT 1 — findings (code map + contradictions)

Ratified by Paul 2026-12-06 (`claude/ferry-drum-riff-amend-1.md`). Branch `feature/drum-riff`,
DRUM RIFF 0.3 rules: commit + push, merge nothing into main, ship nothing. Audited against the raw
ferry text. File:line are as built on the branch at `25144648`.

## (a) The drum RIFF tab as built — ferry §0.1(a)
`drumRiffTabContent` `Fourfold/UI/EuclideousPage.swift:6971`. Four rows laid out by
`euclideousRiffTabLayout` (`Fourfold/Engine/Derivations.swift:7704` struct / `:7741` fn):
- Row A — tile + walk, `rowAHeight = H − 154` (`H` = contentAreaH; `H − 3·rowGap − (2·bandHeight + outputRowHeight)`).
- MOVE band — direction + EVERY, `bandHeight 49`.
- **RANGE band** — `drumRiffRangeBand` `:7134`, two 8-cell wells `drumRiffRangeWell` `:7146` (DRUM + SWAP/LAYER), `bandHeight 49`.
- **Bottom row** — `drumRiffBottomRow` `:7199`, `outputRowHeight 38`: the **A–D output tokens** (`partOutputToggles` `:7203`, 55 % width) **+ LEN** (`melodyStepper` `:7208`, 45 % width).

So on a DRUM lane the A–D tokens **do** draw and **LEN** draws (bottom row); OCT/TRANS/STRIDE/ADV-EVERY/source do **not**.
`contentInset 4`, `rowGap 6`, `innerW = W − 8`, `notesCellWidth = (innerW − 12)/4`. The range wells show `lo–hi` lo-first even when lo>hi (`:7147`) and flip via lo>hi; a drag moves the nearer of lo/hi (`euclideousDrumRiffRangeTouch`), double-tap resets 3–6.

## (b) Riff SHIFT + FLIP fields, and the walk's read order — ferry §0.1(b)
- **SHIFT** = `EuclidLine.riffRotate` (`Models.swift:451`; `riffRotateResolved`), written by `euclideousSetRiffShift(_:_:columns:)` (`Derivations.swift:5982`).
- **FLIP NOTES** = `EuclidLine.riffInvert` (`Models.swift:516`; `riffInvertResolved`).
- **Read order**: `euclideousRiffColumn(ordinal:every:direction:length:stride:shift:columns:)` (`Derivations.swift:1944`) reads `length` columns starting at `shift`, wrapping at `columns`, in `direction`.
- The drum column fn `euclideousDrumRiffColumn(positionSixteenths:unit16:direction:length:columns:)` (`DrumRiff.swift:27`) currently calls it with **`shift: 0`, `every: 1`, `stride: 1`** — LEN + direction only (its doc comment even says "STRIDE/SHIFT/EVERY not read").
- Rung fn `euclideousDrumRiffRung(rank:lo:hi:)` (`DrumRiff.swift:37`) — no FLIP.
- Both consumed in the Router DRUM-riff branch `Router.swift:5142-5147` (`rkMain`/`rkSecond`; empty column `r<1` → `lo`). The velocity-only change reads the rung via `euclideousDrumRiffVelocity(rung:vel:)` (`DrumRiff.swift:49`) — unaffected (takes the final rung).

## (c) The melodic steppers + FLIP tile (riff tab v4 §5) — ferry §0.1(c)
- NOTES band `riffNotesBand` `EuclideousPage.swift:6843`: LEN · SHIFT · TRANS (`melodyStepper`) + `riffFlipNotesButton` `:6873`, each `notesCellWidth` wide, 4 apart.
- `melodyStepper` `:6157`: `keyOverValue` = key on its own line, value centred, chevrons at **±18** (`arrowZone`), height 34. Taps = two `Color.clear` hit-halves wired to `EuclideousLaneTap` (`LockModePainter.swift:303`); each half fires `action` **once per tap**; `wraps` flag wraps at the ends; one `edit(idx){}` = one undo step.
- `riffFlipNotesButton`: icon `RiffFlipNotesContours`/`RiffFlipNotesAxis` (20×22) + two-line "FLIP"/"NOTES" (11 pt), `melodyButton` on-look (`FourfoldSelect.switchFill`), writes `riffInvert` via `EuclideousLaneTap` (one undo step), lane-lock aware.

## Contradictions (ferry §8.5)
1. **No hold-repeat exists.** The ferry (§3.2/§3.3, test 6, §1.4 "a stepper hold") assumes the built steppers hold-repeat. `melodyStepper`/`EuclideousLaneTap` are **tap-only** (no 400→150 ms repeat; that behaviour is only on the MIX v2 TRANS press `EuclideousMixV2TransPress`). "Reuse the built steppers" ⇒ the drum steppers are tap-only; §1.4's "stepper hold" edit and every "hold-repeat" clause describe a feature the component lacks. Nothing to implement there; test 6 reduces to tap-halves + undo.
2. **A test relies on `lo > hi`** (§1.3/§8.3): `Fourfold/Tests/EffectiveParamsTests.swift:866` sets `swapRungLo = 5; swapRungHi = 1` ("swap lo>hi for the flip case"), set in-memory (bypasses decode) → rewritten to the new representation (`swapRungLo 1, swapRungHi 5, riffInvert true`). `DrumRiffTests.testRung` `:69-76` asserts the old `lo:6, hi:2` flip → rewritten by test 1. No factory preset or real session sets `lo > hi` (default 3–6).
3. **Frames**: source stands — `bandHeight 49`, `outputRowHeight 38`, `rowAHeight H−154`; no disagreement with the ferry's riff-tab-v4 references.
