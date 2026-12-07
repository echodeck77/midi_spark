//  DrumCountTests.swift — DRUM COUNT ferry (2026-12-02): the pure counters + the picked-source predicate (§2.1/§2.2).
//  The engine (§2.5–2.10 target emission) rides DrumEngineTests; this file pins the closed forms.

import XCTest

final class DrumCountTests: XCTestCase {
    // A 2-of-8 lane: hits at steps 0 and 4, rests at 1,2,3,5,6,7. fwd, no restart chain, 1 beat/step.
    private let buf: [Bool] = [true, false, false, false, true, false, false, false]
    private let n = 8, cycleLen = 8, cycleHits = 2, sub = 1.0
    private var chains: EuclideousLaneRestartChains { .off }

    // §2.1 — MISSES before a tick = steps since the rhythm origin that are not hits.
    func testMissesBefore() {
        func misses(_ t: Int64) -> Int64 { euclideousChainMissesBefore(t, chains: chains, sub: sub, buf: buf, n: n, dir: .fwd, cycleLen: cycleLen, cycleHits: cycleHits) }
        XCTAssertEqual(misses(0), 0)
        XCTAssertEqual(misses(1), 0, "tick 1 is after the hit at 0, 0 rests yet")
        XCTAssertEqual(misses(2), 1, "the rest at step 1 counted")
        XCTAssertEqual(misses(8), 6, "one full pass: 8 steps − 2 hits = 6 rests")
        XCTAssertEqual(misses(16), 12, "two passes")
    }

    // §2.1/§2.2 — the pass ordinal (one euclid cycle = one pass).
    func testPassIndex() {
        func p(_ t: Int64) -> Int64 { euclideousChainPassIndexAt(t, chains: chains, sub: sub, buf: buf, n: n, dir: .fwd, cycleLen: cycleLen) }
        XCTAssertEqual(p(0), 0); XCTAssertEqual(p(7), 0)
        XCTAssertEqual(p(8), 1); XCTAssertEqual(p(15), 1)
        XCTAssertEqual(p(32), 4)
    }

    // §3 — the first / last lit step of a cycle (raw cycle index).
    func testFirstLastLit() {
        XCTAssertEqual(euclideousFirstLitCycleIndex(buf: buf, n: n, dir: .fwd, cycleLen: cycleLen), 0)
        XCTAssertEqual(euclideousLastLitCycleIndex(buf: buf, n: n, dir: .fwd, cycleLen: cycleLen), 4)
        let empty = [Bool](repeating: false, count: 8)
        XCTAssertEqual(euclideousFirstLitCycleIndex(buf: empty, n: 8, dir: .fwd, cycleLen: 8), -1)
        XCTAssertEqual(euclideousLastLitCycleIndex(buf: empty, n: 8, dir: .fwd, cycleLen: 8), -1)
    }

    private func pick(_ count: EuclideousSwapCount, first: Bool = true, mid: Bool = false, last: Bool = false, mask: UInt32, of: Int, at s: Int64) -> EuclideousSwapSource {
        euclideousSwapSourcePicked(sourceTick: s, count: count, first: first, mid: mid, last: last, mask: mask, of: of, buf: buf, n: n, dir: .fwd, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
    }

    // §2.2 HITS — a hit with hit-count i picked when cell (i mod OF) lit. (= today's second drum.)
    func testPickHits() {
        let r0 = pick(.hits, mask: 0b01, of: 2, at: 0)   // hit 0, cell 0 lit
        XCTAssertTrue(r0.picked); XCTAssertFalse(r0.isRest)
        XCTAssertFalse(pick(.hits, mask: 0b01, of: 2, at: 4).picked, "hit 1 → cell 1 unlit")
        XCTAssertFalse(pick(.hits, mask: 0b11, of: 2, at: 1).picked, "a REST is never a HITS source")
    }

    // §2.2 MISSES — a rest with miss-count i picked when cell lit; a hit is never a miss source.
    func testPickMisses() {
        // of 3, cell 0 lit ⇒ picks miss 0 (step 1) and miss 3 (step 5).
        let a = pick(.misses, mask: 0b001, of: 3, at: 1); XCTAssertTrue(a.picked); XCTAssertTrue(a.isRest)
        XCTAssertTrue(pick(.misses, mask: 0b001, of: 3, at: 5).picked, "miss 3 (step 5) wraps to cell 0")
        XCTAssertFalse(pick(.misses, mask: 0b001, of: 3, at: 2).picked, "miss 1 → cell 1 unlit")
        XCTAssertFalse(pick(.misses, mask: 0b001, of: 3, at: 0).picked, "a HIT is never a MISSES source")
    }

    // §2.2 PASSES — the pass's FIRST or LAST hit of a picked pass (this 2-hit lane has no MID).
    func testPickPasses() {
        // of 1, every pass picked. FIRST = the hit at step 0; LAST = the hit at step 4.
        XCTAssertTrue(pick(.passes, first: true, mask: 0b1, of: 1, at: 0).picked, "pass 0 first hit")
        XCTAssertFalse(pick(.passes, first: true, mask: 0b1, of: 1, at: 4).picked, "step 4 is not the first hit")
        XCTAssertTrue(pick(.passes, first: true, mask: 0b1, of: 1, at: 8).picked, "pass 1 first hit")
        XCTAssertTrue(pick(.passes, first: false, last: true, mask: 0b1, of: 1, at: 4).picked, "pass 0 last hit")
        XCTAssertFalse(pick(.passes, first: false, last: true, mask: 0b1, of: 1, at: 0).picked, "step 0 is not the last hit")
        // of 4, cell 0 ⇒ passes 0, 4, 8.
        XCTAssertTrue(pick(.passes, first: true, mask: 0b0001, of: 4, at: 0).picked)
        XCTAssertFalse(pick(.passes, first: true, mask: 0b0001, of: 4, at: 8).picked, "pass 1 not picked (cell 1 unlit)")
        XCTAssertTrue(pick(.passes, first: true, mask: 0b0001, of: 4, at: 32).picked, "pass 4 picked")
    }

    // §2.2 PASSES — a pass with no hits picks nothing.
    func testPickPassesEmptyPattern() {
        let empty = [Bool](repeating: false, count: 8)
        let r = euclideousSwapSourcePicked(sourceTick: 0, count: .passes, first: true, mask: 0b1, of: 1, buf: empty, n: 8, dir: .fwd, cycleLen: 8, cycleHits: 0, sub: 1.0, chains: .off)
        XCTAssertFalse(r.picked, "cycleHits 0 ⇒ nothing")
    }

    // DRUM COUNT AMENDMENT 1 §2.1 — the hit ordinal + total of a cycle (play order).
    func testPassHitOrdinal() {
        // 4-hit lane: steps 0,2,4,6 all hit.
        let four: [Bool] = [true, false, true, false, true, false, true, false]
        func o(_ s: Int) -> (ordinal: Int, total: Int) { euclideousPassHitOrdinal(rawStep: s, buf: four, n: 8, dir: .fwd, cycleLen: 8) }
        XCTAssertEqual(o(0).ordinal, 0); XCTAssertEqual(o(0).total, 4)
        XCTAssertEqual(o(2).ordinal, 1); XCTAssertEqual(o(4).ordinal, 2); XCTAssertEqual(o(6).ordinal, 3)
        XCTAssertEqual(o(1).ordinal, -1, "a rest step has no ordinal")
    }

    // DRUM COUNT AMENDMENT 1 §2.1 / §5.2 — FIRST · MID · LAST on a 4-hit lane, combinable.
    func testPickPassesFirstMidLast() {
        // 4-of-8 lane, hits at 0,2,4,6; of 1 ⇒ every pass picked.
        let four: [Bool] = [true, false, true, false, true, false, true, false]
        func p(first: Bool, mid: Bool, last: Bool, at s: Int64) -> Bool {
            euclideousSwapSourcePicked(sourceTick: s, count: .passes, first: first, mid: mid, last: last, mask: 0b1, of: 1, buf: four, n: 8, dir: .fwd, cycleLen: 8, cycleHits: 4, sub: 1.0, chains: .off).picked
        }
        // FIRST → hit 1 (step 0) only
        XCTAssertEqual([0, 2, 4, 6].map { p(first: true, mid: false, last: false, at: Int64($0)) }, [true, false, false, false])
        // MID → hits 2 & 3 (steps 2, 4)
        XCTAssertEqual([0, 2, 4, 6].map { p(first: false, mid: true, last: false, at: Int64($0)) }, [false, true, true, false])
        // LAST → hit 4 (step 6)
        XCTAssertEqual([0, 2, 4, 6].map { p(first: false, mid: false, last: true, at: Int64($0)) }, [false, false, false, true])
        // FIRST + LAST → the ends
        XCTAssertEqual([0, 2, 4, 6].map { p(first: true, mid: false, last: true, at: Int64($0)) }, [true, false, false, true])
        // all three → the whole pass
        XCTAssertEqual([0, 2, 4, 6].map { p(first: true, mid: true, last: true, at: Int64($0)) }, [true, true, true, true])
        // an unpicked pass (of 2, cell 1 unlit for pass 1) picks nothing
        XCTAssertFalse(euclideousSwapSourcePicked(sourceTick: 8, count: .passes, first: true, mid: true, last: true, mask: 0b01, of: 2, buf: four, n: 8, dir: .fwd, cycleLen: 8, cycleHits: 4, sub: 1.0, chains: .off).picked, "pass 1 unpicked")
    }

    // DRUM COUNT AMENDMENT 1 §2.1 — edges: H 1 (first==last, mid none); H 2 (mid none).
    func testPickPassesEdges() {
        // H 1: a single hit at step 0.
        let one: [Bool] = [true, false, false, false, false, false, false, false]
        func p1(first: Bool, mid: Bool, last: Bool) -> Bool {
            euclideousSwapSourcePicked(sourceTick: 0, count: .passes, first: first, mid: mid, last: last, mask: 0b1, of: 1, buf: one, n: 8, dir: .fwd, cycleLen: 8, cycleHits: 1, sub: 1.0, chains: .off).picked
        }
        XCTAssertTrue(p1(first: true, mid: false, last: false), "H1: FIRST takes the only hit")
        XCTAssertTrue(p1(first: false, mid: false, last: true), "H1: LAST takes the only hit")
        XCTAssertFalse(p1(first: false, mid: true, last: false), "H1: MID picks nothing")
        // H 2: hits at 0 and 4 (the class `buf`). MID picks nothing.
        XCTAssertFalse(pick(.passes, first: false, mid: true, last: false, mask: 0b1, of: 1, at: 0).picked, "H2: MID picks nothing at step 0")
        XCTAssertFalse(pick(.passes, first: false, mid: true, last: false, mask: 0b1, of: 1, at: 4).picked, "H2: MID picks nothing at step 4")
        XCTAssertTrue(pick(.passes, first: true, mid: true, last: true, mask: 0b1, of: 1, at: 0).picked, "H2: first")
        XCTAssertTrue(pick(.passes, first: true, mid: true, last: true, mask: 0b1, of: 1, at: 4).picked, "H2: last")
    }

    private func pickMiss(inner: Bool, outer: Bool, mask: UInt32, of: Int, at s: Int64) -> EuclideousSwapSource {
        euclideousSwapSourcePicked(sourceTick: s, count: .misses, missInner: inner, missOuter: outer, mask: mask, of: of, buf: buf, n: n, dir: .fwd, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
    }

    // DRUM COUNT AMENDMENT 2 §2.2 — MISSES regions. The class buf has hits at 0 & 4, so firstLit 0 / lastLit 4:
    // INNER rests = steps 1,2,3 (between the hits); OUTER rests = steps 5,6,7 (after the last hit, the tail). of 1 ⇒ every rest's cell lit.
    func testPickMissesInnerOuter() {
        let inner: [Int64] = [1, 2, 3], outer: [Int64] = [5, 6, 7]
        for s in inner { XCTAssertTrue(pickMiss(inner: true, outer: false, mask: 0b1, of: 1, at: s).picked, "INNER keeps interior rest \(s)") }
        for s in outer { XCTAssertFalse(pickMiss(inner: true, outer: false, mask: 0b1, of: 1, at: s).picked, "INNER drops tail rest \(s)") }
        for s in inner { XCTAssertFalse(pickMiss(inner: false, outer: true, mask: 0b1, of: 1, at: s).picked, "OUTER drops interior rest \(s)") }
        for s in outer { XCTAssertTrue(pickMiss(inner: false, outer: true, mask: 0b1, of: 1, at: s).picked, "OUTER keeps tail rest \(s)") }
        // BOTH regions == today's MISSES (every rest) — the default-arg path and the both-on path agree.
        for s in inner + outer {
            XCTAssertTrue(pickMiss(inner: true, outer: true, mask: 0b1, of: 1, at: s).picked)
            XCTAssertEqual(pickMiss(inner: true, outer: true, mask: 0b1, of: 1, at: s).picked, pick(.misses, mask: 0b1, of: 1, at: s).picked, "both regions == default MISSES at \(s)")
        }
        XCTAssertFalse(pickMiss(inner: true, outer: true, mask: 0b1, of: 1, at: 0).picked, "a HIT is never a MISSES source, any region")
        // Paul 2026-12-07: with ONE region on, the OF pattern counts only that region's rests. of 3 / cell 0: INNER rests 1,2,3 are
        // its misses 0,1,2 ⇒ step 1 only; next cycle 9,10,11 are 3,4,5 ⇒ step 9. OUTER rests 5,6,7 are its misses 0,1,2 ⇒ step 5.
        XCTAssertTrue(pickMiss(inner: true, outer: false, mask: 0b001, of: 3, at: 1).picked)
        XCTAssertFalse(pickMiss(inner: true, outer: false, mask: 0b001, of: 3, at: 2).picked, "INNER miss 1 → cell 1 unlit")
        XCTAssertTrue(pickMiss(inner: true, outer: false, mask: 0b001, of: 3, at: 9).picked, "INNER miss 3 → cell 0")
        XCTAssertTrue(pickMiss(inner: false, outer: true, mask: 0b001, of: 3, at: 5).picked, "OUTER miss 0 → cell 0")
        XCTAssertFalse(pickMiss(inner: false, outer: true, mask: 0b001, of: 3, at: 6).picked)
    }

    // DRUM COUNT AMENDMENT 2 §2.2 — an empty cycle has no phrase span ⇒ every rest is OUTER (INNER picks nothing).
    func testPickMissesInnerOuterEmptyPattern() {
        let empty = [Bool](repeating: false, count: 8)
        func m(inner: Bool, outer: Bool, at s: Int64) -> Bool {
            euclideousSwapSourcePicked(sourceTick: s, count: .misses, missInner: inner, missOuter: outer, mask: 0b1, of: 1, buf: empty, n: 8, dir: .fwd, cycleLen: 8, cycleHits: 0, sub: 1.0, chains: .off).picked
        }
        for s: Int64 in 0..<8 {
            XCTAssertTrue(m(inner: false, outer: true, at: s), "every step is a rest and OUTER (no hits)")
            XCTAssertFalse(m(inner: true, outer: false, at: s), "no phrase span ⇒ INNER empty")
        }
    }

    // Paul 2026-12-07 (device): OUTER / INNER on lanes longer or shorter than 8 — the OF pattern walks the region's rests in order, with
    // none skipped (4/16 OUTER, 2 of 3 used to play the tail O.O and drop its middle step), and the strip's live cell agrees.
    func testMissRegionCountsOnlyItsOwnRests() {
        for (k, n) in [(3, 5), (3, 8), (5, 12), (4, 16), (5, 16), (7, 16), (9, 24)] {
            let b = (0..<n).map { ($0 * k) % n < k }
            let first = b.firstIndex(of: true)!, last = b.lastIndex(of: true)!
            for (inner, outer) in [(false, true), (true, false)] {
                for (h, of) in [(1, 1), (2, 3), (1, 7), (3, 5)] {
                    let mask = euclideousSwapPattern(hits: h, of: of, offset: 0, custom: nil)
                    var ord: Int64 = 0
                    for t in 0..<Int64(3 * n) {
                        let st = Int(t) % n
                        let p = euclideousSwapSourcePicked(sourceTick: t, count: .misses, missInner: inner, missOuter: outer, mask: mask, of: of,
                                                           buf: b, n: n, dir: .fwd, cycleLen: n, cycleHits: k, sub: 0.25, chains: .off).picked
                        let inRegion = !b[st] && ((st > first && st < last) == inner)
                        XCTAssertEqual(p, inRegion && euclideousSwapActive(index: ord, on: true, mask: mask, of: of),
                                       "\(k)/\(n) \(inner ? "INNER" : "OUTER") \(h) of \(of) at \(t)")
                        if inRegion {
                            XCTAssertEqual(euclideousSwapLiveCell(beat: Double(t) * 0.25, playing: true, chains: .off, buf: b, n: n, dir: .fwd, sub: 0.25, of: of,
                                                                  count: .misses, missInner: inner, missOuter: outer), Int(ord % Int64(of)), "live cell \(k)/\(n) at \(t)")
                            ord += 1
                        }
                    }
                }
            }
        }
    }
}
