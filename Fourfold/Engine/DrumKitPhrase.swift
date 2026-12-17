//  DrumKitPhrase.swift — RESETS IN DRUM MODE (Paul 2026-12-11, `Docs/PLAN-resets-drum-mode.md` §A, revision 2): the KIT drum's phrase
//  position is counted from the lane's KIT origin (its second restart chain — MELODY on a melodic lane), independently of RHYTHM restarts.
//
//  `s` = the second-drum sources picked in [kitOrigin, srcTick), counted ACROSS rhythm restarts (Foundation only, allocation-free):
//    HITS            — a picked hit's ordinal is the lane's CUMULATIVE hit index (`chains.hitsBefore`), so picks before t = the active
//                      indices below hitsBefore(t): a closed form that spans restarts by itself.
//    MISSES, PASSES  — the ordinal restarts with the pattern (segment-local), so picks before t = Σ over rhythm segments of `g(len)`, the
//                      picks in a segment of `len` ticks from its origin. No restarts ⇒ g(t); RHYTHM BAR closed form ⇒ the
//                      `euclideousChainHitsBefore` shape with g for the pattern count; a schedule ⇒ its precomputed table (`rPicks`).
//  With no rhythm restart between the two origins this is exactly the old `euclideousDrumStackStep` (tests pin it).

import Foundation

/// The second drum's pick rule as one value — what the schedule's segment table needs (Hashable: part of the schedule memo key).
struct EuclideousDrumPickShape: Hashable {
    var count: EuclideousSwapCount = .hits
    var first = true, mid = false, last = false
    var missInner = true, missOuter = true
    var mask: UInt32 = 1
    var of = 1
}

/// How many indices in [0, m) are active in the OF pattern (`euclideousSwapActive`'s rule: cell = i mod of). Closed form.
@inline(__always) func euclideousSwapActiveCount(below m: Int64, mask: UInt32, of: Int) -> Int64 {
    guard of > 0, m > 0 else { return 0 }
    let o = Int64(of)
    let cellMask: UInt32 = of >= 32 ? ~0 : ((UInt32(1) << UInt32(of)) - 1)
    let full = Int64((mask & cellMask).nonzeroBitCount)
    let r = Int(m % o)
    let part = r == 0 ? 0 : Int64((mask & ((UInt32(1) << UInt32(r)) - 1)).nonzeroBitCount)
    return (m / o) * full + part
}

/// g(len): the sources picked in the first `len` ticks of ONE rhythm segment (MISSES / PASSES — both count from the segment's origin). The pattern is read
/// as the engine reads it (`buf`, `n`, `dir`); one fixed scan of the cycle, no allocation.
func euclideousDrumSegmentPicks(len: Int64, shape k: EuclideousDrumPickShape, buf: [Bool], n: Int, dir: EuclidDir, cycleLen: Int) -> Int64 {
    guard len > 0 else { return 0 }
    if k.count == .misses, !k.missInner, !k.missOuter { return 0 }   // the never-stored both-off: the engine's region guard picks nothing
    let cl = max(1, cycleLen)
    let c = len / Int64(cl), r = Int(len % Int64(cl))
    switch k.count {
    case .hits:
        return 0   // not segment-local — `euclideousDrumPicksBefore` never asks
    case .misses:
        // the region's rests per cycle and before raw r (`euclideousChainRegionMissesBefore`'s scan); both regions = every rest
        let firstLit = euclideousFirstLitCycleIndex(buf: buf, n: n, dir: dir, cycleLen: cl)
        let lastLit = euclideousLastLitCycleIndex(buf: buf, n: n, dir: dir, cycleLen: cl)
        var per: Int64 = 0, before: Int64 = 0
        for st in 0..<cl {
            let ri = euclidReadIndex(st, n: n, dir: dir)
            guard ri >= 0, ri < buf.count, !buf[ri] else { continue }
            if k.missInner != k.missOuter {
                let isInner = firstLit >= 0 && st > firstLit && st < lastLit
                guard isInner == k.missInner else { continue }
            }
            per += 1; if st < r { before += 1 }
        }
        return euclideousSwapActiveCount(below: c * per + before, mask: k.mask, of: k.of)
    case .passes:
        // a lit pass (cycle index active) picks its FIRST / MID / LAST hits; k per pass, kBefore among raws < r
        var hitsInCycle = 0
        for st in 0..<cl { let ri = euclidReadIndex(st, n: n, dir: dir); if ri >= 0, ri < buf.count, buf[ri] { hitsInCycle += 1 } }
        guard hitsInCycle > 0 else { return 0 }
        var per: Int64 = 0, before: Int64 = 0, o = 0
        for st in 0..<cl {
            let ri = euclidReadIndex(st, n: n, dir: dir)
            guard ri >= 0, ri < buf.count, buf[ri] else { continue }
            let isFirst = o == 0, isLast = o == hitsInCycle - 1, isMid = o >= 1 && o <= hitsInCycle - 2
            if (k.first && isFirst) || (k.mid && isMid) || (k.last && isLast) { per += 1; if st < r { before += 1 } }
            o += 1
        }
        let lit = euclideousSwapActiveCount(below: c, mask: k.mask, of: k.of)
        let curLit = euclideousSwapActive(index: c, on: true, mask: k.mask, of: k.of)
        return lit * per + (curLit ? before : 0)
    }
}

/// The sources picked in [0, t), counted across rhythm restarts — the ONE count the kit phrase reads (Router, MUTE roll ghosts, tests).
func euclideousDrumPicksBefore(_ t: Int64, shape k: EuclideousDrumPickShape, buf: [Bool], n: Int, dir: EuclidDir, cycleLen: Int, cycleHits: Int,
                               sub: Double, chains: EuclideousLaneRestartChains) -> Int64 {
    guard t > 0 else { return 0 }
    if k.count == .hits {   // the picked hit's ordinal is the cumulative hit index ⇒ the active indices below hitsBefore(t)
        return euclideousSwapActiveCount(below: chains.hitsBefore(t, sub: sub, buf: buf, n: n, dir: dir, cycleLen: cycleLen, cycleHits: cycleHits), mask: k.mask, of: k.of)
    }
    return chains.segmentSumBefore(t, sub: sub) { euclideousDrumSegmentPicks(len: $0, shape: k, buf: buf, n: n, dir: dir, cycleLen: cycleLen) }
}

/// §A / D1 (rev 2): the kit phrase position `s` of the second drum whose SOURCE is `srcTick` — the picks in [kitOrigin, srcTick). `kitOrigin` is the lane's
/// KIT (second-chain) origin tick (`ph.originTickM`; 0 when the KIT chain never restarts). RHYTHM restarts don't touch it; WITH RHYTHM restarts the KIT
/// chain with them, so the phrase restarts too. Replaces `euclideousDrumStackStep` (which counted from the RHYTHM origin) at every caller.
func euclideousDrumKitStep(srcTick: Int64, kitOrigin: Int64, shape k: EuclideousDrumPickShape, buf: [Bool], n: Int, dir: EuclidDir, cycleLen: Int, cycleHits: Int,
                           sub: Double, chains: EuclideousLaneRestartChains) -> Int64 {
    guard srcTick > kitOrigin else { return 0 }
    return euclideousDrumPicksBefore(srcTick, shape: k, buf: buf, n: n, dir: dir, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
         - euclideousDrumPicksBefore(kitOrigin, shape: k, buf: buf, n: n, dir: dir, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
}

/// A line's pick shape, resolved exactly as the kit snapshot bakes it (`SnapshotBuilder`'s `kit.swap…` fields).
func euclideousDrumPickShape(_ l: EuclidLine) -> EuclideousDrumPickShape {
    EuclideousDrumPickShape(count: l.swapCountResolved, first: l.swapPassFirstResolved, mid: l.swapPassMidResolved, last: l.swapPassLastResolved,
                            missInner: l.swapMissInnerResolved, missOuter: l.swapMissOuterResolved,
                            mask: euclideousSwapPattern(hits: l.swapHitsResolved, of: l.swapOfResolved, offset: l.swapOffsetResolved, custom: l.swapCustomResolved),
                            of: l.swapOfResolved)
}

extension EuclideousLaneRestartChains {
    /// Σ over the rhythm segments before tick `m` of `g(segment length)`, plus `g` of the segment in progress — for a count that restarts with the pattern
    /// (MISSES, PASSES). No rhythm restarts ⇒ g(m). A schedule (not on the closed form) ⇒ its precomputed table; else the RHYTHM BAR closed form, shaped
    /// exactly like `euclideousChainHitsBefore` (the same fixed-tick cycle model, so it agrees with the hit count the engine plays).
    func segmentSumBefore(_ m: Int64, sub: Double, g: (Int64) -> Int64) -> Int64 {
        if let s = schedule, s.covers(Double(m) * sub), !s.data.hitsViaClosedForm, s.data.rhythmRestarts {
            return s.segmentSumBefore(tick: m, g: g)
        }
        let rh = schedule.map { $0.data.hitsViaClosedForm ? $0.data.closedRhythm : rhythm } ?? rhythm
        let m = m - startTick   // SCENES §2.6: the closed form counts from the stored start point (0 ⇒ unchanged)
        guard !rh.isFree, sub > 0, barBeats > 0 else { return g(max(0, m)) }
        let cycleBeats = Double(rh.total) * barBeats
        let cycleTicks = euclideousOriginTick(cycleBeats, sub: sub)
        guard cycleTicks > 0 else { return g(max(0, m)) }
        func inCycle(_ r: Int64) -> Int64 {
            guard r > 0 else { return 0 }
            var total: Int64 = 0, i = 0
            while i < rh.count {
                let segStartTick = euclideousOriginTick(Double(rh.runningTotal(i)) * barBeats, sub: sub)
                if segStartTick >= r { break }
                let segEndBeat = i + 1 < rh.count ? Double(rh.runningTotal(i + 1)) * barBeats : cycleBeats
                let hi = min(euclideousOriginTick(segEndBeat, sub: sub), r)
                total += g(hi - segStartTick)
                i += 1
            }
            return total
        }
        let q = floorDiv(m, cycleTicks)
        return q * inCycle(cycleTicks) + inCycle(m - q * cycleTicks)
    }
}

// MARK: - D2 (Paul 2026-12-11): a DRUM lane's velocity / gate walks follow their own row's chain

/// The latest restart of a DRUM lane's walk row at musical `beat`: the DRUM row follows RHYTHM, the KIT row follows KIT (the second chain); 0 when that chain
/// never restarts. The walk's anchor is the later of this and the ALL reset. A MELODIC lane never reads it (its walks still anchor on ALL only).
func euclideousDrumWalkRowOrigin(chains: EuclideousLaneRestartChains, beat: Double, kitRow: Bool) -> Double {
    guard chains.isActive, beat.isFinite else { return 0 }
    if kitRow { return chains.hasMelodyRestarts ? chains.melodyOriginBeat(beat) : 0 }
    return chains.hasRhythmRestarts ? chains.rhythmOriginBeat(beat) : 0
}
/// The HIT ordinal of a DRUM-row walk: the hits since the RHYTHM origin (the KIT row's is the riff's `advOrd`, hits since the KIT origin).
func euclideousDrumRowHitOrdinal(_ c: EuclideousWalkLaneConfig, tick t: Int64) -> Int64 {
    max(0, euclideousLaneChainTick(buf: c.buf, n: c.n, dir: c.dir, cycleLen: euclidCycleLen(c.dir, n: c.n), sub: c.sub, tick: t,
                                   chains: c.chains, legacySpanBeats: c.spanBeats, advanceStep: false).ord)
}
func euclideousDrumRowHitOrdinal(_ c: EuclideousWalkLaneConfig, beat: Double) -> Int64? {
    guard let t = euclideousWalkScanHits(c, beat: beat, back: 1, ahead: 0).prev.first else { return nil }
    return euclideousDrumRowHitOrdinal(c, tick: t)
}

// MARK: - §C (plan rev 2): the RESETS tile's KIT row on a DRUM lane — kit passes, "N OF M" kit notes

/// The kit pass length: one run through the lit kit ranks, each ONCE (KIT GRID PLAY §1.1 — no DRUM roles), under the ORDER chain's first mode.
/// 0 when no rank is lit.
func euclideousKitPassLength(_ k: EuclideousDrumGhostKit, lane: Int) -> Int {
    var o = EuclideousLitOrder()
    for r in 0..<min(8, k.lit.count) where k.lit[r] { o.append(r) }
    guard o.count > 0 else { return 0 }
    let order = k.orderChain?.first?.value ?? .up
    return euclideousRowsDisplayPass(litOrder: o, bassOn: false, order: order, roles: 0, repeats: 0, lane: lane, passIndex: 0).array.count
}

/// One second-drum target on the lane's tick grid: the target tick (source + DELAY) and its phrase position `s`. nil when no source is picked there.
private func euclideousKitTarget(_ c: EuclideousWalkLaneConfig, _ k: EuclideousDrumGhostKit, tick: Int64, cycleLen: Int, cycleHits: Int) -> Int64? {
    let src = tick - Int64(k.delay)
    let ph = euclideousLaneChainPhase(buf: c.buf, n: c.n, dir: c.dir, cycleLen: cycleLen, sub: c.sub, tick: tick, chains: c.chains, legacySpanBeats: c.spanBeats)
    guard src >= ph.originTickO else { return nil }
    let p = euclideousSwapSourcePicked(sourceTick: src, count: k.count, first: k.first, mid: k.mid, last: k.last, missInner: k.missInner, missOuter: k.missOuter,
                                       mask: k.mask, of: k.of, buf: c.buf, n: c.n, dir: c.dir, cycleLen: cycleLen, cycleHits: cycleHits, sub: c.sub, chains: c.chains)
    guard p.picked else { return nil }
    let shape = EuclideousDrumPickShape(count: k.count, first: k.first, mid: k.mid, last: k.last, missInner: k.missInner, missOuter: k.missOuter, mask: k.mask, of: k.of)
    return euclideousDrumKitStep(srcTick: src, kitOrigin: ph.originTickM, shape: shape, buf: c.buf, n: c.n, dir: c.dir, cycleLen: cycleLen, cycleHits: cycleHits, sub: c.sub, chains: c.chains)
}

/// The KIT row's blocks over the display window: a block starts at each target whose phrase position is a multiple of the pass length (a new kit pass) and
/// runs to the next one; it is CUT when a KIT restart (or the window's last restart) ends it before its pass completed. Bounded scan (≤ 4096 ticks); main thread.
func euclideousResetsKitBlocks(cfg c: EuclideousWalkLaneConfig, kit k: EuclideousDrumGhostKit, lane: Int, displayStart: Double, displayLen: Double) -> [EuclideousRestartRulerBlock] {
    let eps = 1e-9
    let P = Int64(euclideousKitPassLength(k, lane: lane))
    guard c.sub > 0, c.n > 0, displayLen > eps, P > 0 else { return [] }
    let cycleLen = euclidCycleLen(c.dir, n: c.n)
    var cycleHits = 0
    for s in 0..<cycleLen where c.buf[euclidReadIndex(s, n: c.n, dir: c.dir)] { cycleHits += 1 }
    let displayEnd = displayStart + displayLen
    // walk back from the window's start to the pass start in progress (bounded)
    var t = Int64((displayStart / c.sub + eps).rounded(.down)), back = 0
    var starts: [(tick: Int64, s: Int64)] = []
    while back < 4096, t >= 0 {
        if let s = euclideousKitTarget(c, k, tick: t, cycleLen: cycleLen, cycleHits: cycleHits), s % P == 0 { starts.append((t, s)); break }
        t -= 1; back += 1
    }
    // forward through the window: every target that starts a pass (s a multiple of P)
    let firstTick = Int64((displayStart / c.sub + eps).rounded(.down))
    var x = (starts.first?.tick ?? (firstTick - 1)) + 1
    let endTick = Int64((displayEnd / c.sub + eps).rounded(.up))
    while x <= endTick, x - firstTick < 4096 {
        if let s = euclideousKitTarget(c, k, tick: x, cycleLen: cycleLen, cycleHits: cycleHits), s % P == 0 { starts.append((x, s)) }
        x += 1
    }
    var out: [EuclideousRestartRulerBlock] = []
    for (i, st) in starts.enumerated() {
        let b = Double(st.tick) * c.sub
        let last = i + 1 >= starts.count
        let e = last ? max(displayEnd, b + c.sub) : Double(starts[i + 1].tick) * c.sub
        let cut = !last && starts[i + 1].s != st.s + P   // the next pass did not follow on: a KIT (or ALL) restart ended this one early
        if e > displayStart + eps, b < displayEnd - eps { out.append(.init(start: b, end: e, cut: cut)) }
    }
    return out
}

/// "N OF M" for the KIT row: the kit note the phrase played last (1-based within its pass) of the pass length. nil before the first target / no lit rank.
func euclideousResetsKitNOfM(cfg c: EuclideousWalkLaneConfig, kit k: EuclideousDrumGhostKit, lane: Int, beat: Double) -> (n: Int, m: Int)? {
    let P = Int64(euclideousKitPassLength(k, lane: lane))
    guard c.sub > 0, c.n > 0, P > 0 else { return nil }
    let cycleLen = euclidCycleLen(c.dir, n: c.n)
    var cycleHits = 0
    for s in 0..<cycleLen where c.buf[euclidReadIndex(s, n: c.n, dir: c.dir)] { cycleHits += 1 }
    var t = Int64((beat / c.sub + 1e-9).rounded(.down)), back = 0
    while back < 4096, t >= 0 {
        if let s = euclideousKitTarget(c, k, tick: t, cycleLen: cycleLen, cycleHits: cycleHits) { return (Int(s % P) + 1, Int(P)) }
        t -= 1; back += 1
    }
    return nil
}
