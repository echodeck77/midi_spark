import Foundation

// DRUM RIFF ferry (2026-12-05, Fourfold only) — the pure §2.1–§2.4 maths. On a DRUM lane the shared riff becomes a
// dynamics / accent track read on the HOST CLOCK: one column per EVERY, the column's riff rank scaled into a per-drum
// rung range. Foundation-only, allocation-free, no Date()/random — safe on the render thread and unit-testable. The
// column mapping reuses the walk's own `euclideousRiffColumn` / `euclideousFXWalkPeriod` (Derivations.swift) so a drum
// riff can never disagree with the melodic walk about where a column lives; direction + length are the riff's own fields
// (§1.3), STRIDE / SHIFT / ADVANCE EVERY are NOT read (every = 1, stride = 1, shift = 0).

/// §2.1: the unit in sixteenths for a division. Thin free wrapper over the enum (so the Router and the tab share one call).
/// S16 1 · S8 2 · S4 4 · S2 8 · BAR `beatsPerBar·4` (16 in 4/4; the engine only knows `beatsPerBar` in quarter-notes).
@inline(__always) func euclideousDrumRiffUnitSixteenths(_ every: EuclideousDrumRiffEvery, beatsPerBar: Double) -> Int {
    every.unitSixteenths(beatsPerBar: beatsPerBar)
}

/// §2.2: the walk's read-order length n for a drum lane — FWD/REV `length`, PING-PONG `2·length` (stride 1, so no reduction).
/// Used by the cycle readout (§3.4) and the `mod n` the ferry's tests name; the column itself wraps internally.
@inline(__always) func euclideousDrumRiffCycleLength(direction dir: RiffDir, length: Int) -> Int {
    euclideousFXWalkPeriod(dir: dir, length: max(1, length), stride: 1)
}

/// §2.2 (AMD 1): the riff COLUMN (0-based, 0…columns−1) a drum lane plays at a host position.
/// `positionSixteenths` = sixteenths since the lane's anchor (§2.3: host song position 0, re-anchored at an ALL reset).
/// `k = floor(p ÷ u)`; the column is the walk's k-th entry (`euclideousRiffColumn` wraps by the walk period, so passing the
/// un-modded ordinal is equivalent to `R[k mod n]`). AMD 1 §2.2: SHIFT is now read (the riff's own `riffRotate`), so a DRUM
/// lane reads LEN columns STARTING AT `shift`, wrapping at the grid width, as the melodic walk does; STRIDE/EVERY still not
/// read (every 1, stride 1). A hit uses its OWN grid time for `positionSixteenths`, so swing / NUDGE / FEEL never move it.
@inline(__always) func euclideousDrumRiffColumn(positionSixteenths p: Double, unit16 u: Int, direction dir: RiffDir, length: Int, shift: Int = 0, columns: Int = 8) -> Int {
    let uu = max(1, u)
    let k = Int64((p + 1e-9) / Double(uu))   // floor for p ≥ 0 (the anchor is never ahead of the hit)
    return euclideousRiffColumn(ordinal: max(0, k), every: 1, direction: dir, length: max(1, length), stride: 1, shift: shift, columns: columns)
}

/// §2.1 (AMD 1): the ladder rung (1…8) for a riff rank. `r` is the riff's written rank (1…8) at the column; `lo`/`hi` the
/// drum's range — `lo` is the rung for rank 1, `hi` the rung for rank 8, with `lo ≤ hi` ALWAYS now (the old lo>hi flip is
/// replaced by `flip`). `flip` (= the riff's FLIP NOTES) turns the shape upside down: `r′ = 9 − r`. `lo == hi` gives one flat
/// rung either way. The caller handles the empty column (`lo` with FLIP off, `hi` with it on). Halves round UP.
@inline(__always) func euclideousDrumRiffRung(rank r: Int, lo: Int, hi: Int, flip: Bool = false) -> Int {
    let rc = max(1, min(8, r)), rr = flip ? 9 - rc : rc
    let lc = max(1, min(8, lo)), hc = max(1, min(8, hi))
    let v = Double(lc) + Double(rr - 1) * Double(hc - lc) / 7.0
    let rung = Int((v + 0.5).rounded(.down))
    return max(1, min(8, rung))
}

/// VELOCITY-ONLY (Paul 2026-12-05): a DRUM lane's riff is a pure dynamics track — the rung (1…8) scales the drum's base
/// velocity, nothing else. No ladder role, so NO flam/roll/ghost character comes from the riff (the "flam on the top rank"
/// was the default ladder's rung-7 FLAM / rung-8 ROLL; those only apply with the riff OUT now). Eight even levels: rung 8 =
/// the full base VEL, rung 1 = 1/8 of it; a narrow DRUM/SWAP range therefore gives a shallow accent, a wide range the full
/// quiet→loud span. Clamped 1…127 (never silent). Pure, allocation-free — safe on the render thread.
@inline(__always) func euclideousDrumRiffVelocity(rung: Int, vel: Int) -> Int {
    let r = max(1, min(8, rung))
    let v = (Double(max(1, min(127, vel))) * Double(r) / 8.0).rounded()
    return max(1, min(127, Int(v)))
}

/// AMD 1 §1.2: the four range steppers keep `lo ≤ hi` by PUSHING. Setting LOW to `v` raises HIGH with it if `v` passes it;
/// setting HIGH to `v` lowers LOW with it if `v` passes it. Both clamp 1…8. One `(lo, hi)` result ⇒ one undo step at the call site.
@inline(__always) func euclideousDrumRungSetLow(_ v: Int, lo: Int, hi: Int) -> (lo: Int, hi: Int) {
    let l = max(1, min(8, v)); return (l, max(hi, l))
}
@inline(__always) func euclideousDrumRungSetHigh(_ v: Int, lo: Int, hi: Int) -> (lo: Int, hi: Int) {
    let h = max(1, min(8, v)); return (min(lo, h), h)
}

/// §3.5: a range-well touch — moving whichever of `lo`/`hi` is NEARER the touched rung cell (a tie moves `hi`), to that cell.
/// `cell` is the 1-based rung (1…8) the finger is on. Returns the new (lo, hi) — either may end up above the other (the flip, §2.4).
func euclideousDrumRiffRangeTouch(cell: Int, lo: Int, hi: Int) -> (lo: Int, hi: Int) {
    let c = max(1, min(8, cell))
    let dLo = abs(c - lo), dHi = abs(c - hi)
    if dLo < dHi { return (c, hi) }     // lo strictly nearer ⇒ move lo
    return (lo, c)                       // hi nearer, or a tie ⇒ move hi
}

/// DRUM POOL AMENDMENT 1 (2026-12-06) §2 — the OUT row's layout, full card width, no "OUT" label: DRUM + 4 tokens leading,
/// STACK + 4 tokens trailing-aligned. Tokens target 40 wide, 6 apart, 10 after each label; shrink to fit (never clip). The
/// ferry's 32 floor is a target — on a narrow card (~360) 8 tokens + two labels can't reach 32, so `token` is the real fit and
/// `meetsFloor` reports whether it hit 32. The disc art shrinks with the token when below 28.
struct EuclideousDrumOutLayout: Equatable {
    var token: CGFloat; var disc: CGFloat; var drumLabelW: CGFloat; var stackLabelW: CGFloat; var labelGap: CGFloat; var tokenGap: CGFloat; var meetsFloor: Bool
}
func euclideousDrumOutRowLayout(fullWidth: CGFloat) -> EuclideousDrumOutLayout {
    let drumLabelW: CGFloat = 38, stackLabelW: CGFloat = 44, labelGap: CGFloat = 10, tokenGap: CGFloat = 6
    let fixed = drumLabelW + stackLabelW + 2 * labelGap + 2 * (3 * tokenGap)   // the two labels, their gaps, and the within-group token gaps (no middle spare needed)
    let maxToken = (max(1, fullWidth) - fixed) / 8                             // 8 tokens share the rest
    let token = min(40, max(16, maxToken))                                     // §2.2 target 40; shrink to fit, never below a usable 16
    return EuclideousDrumOutLayout(token: token, disc: min(28, token - 2), drumLabelW: drumLabelW, stackLabelW: stackLabelW, labelGap: labelGap, tokenGap: tokenGap, meetsFloor: token >= 32)
}

/// §3.4: the cycle readout for the EVERY band — the walk's whole duration `t = n × u` sixteenths.
/// A multiple of the bar ⇒ "N BAR(S)"; else a multiple of 4 ⇒ "N BEAT(S)"; else "N/16".
func euclideousDrumRiffCycleReadout(n: Int, unit16 u: Int, beatsPerBar: Double) -> String {
    let t = max(1, n) * max(1, u)
    let barSix = max(1, Int((beatsPerBar * 4).rounded()))
    if t % barSix == 0 { let b = t / barSix; return b == 1 ? "1 BAR" : "\(b) BARS" }
    if t % 4 == 0 { let b = t / 4; return b == 1 ? "1 BEAT" : "\(b) BEATS" }
    return "\(t)/16"
}
