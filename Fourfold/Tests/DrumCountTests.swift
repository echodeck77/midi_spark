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

    private func pick(_ count: EuclideousSwapCount, which: EuclideousSwapWhich = .first, mask: UInt32, of: Int, at s: Int64) -> EuclideousSwapSource {
        euclideousSwapSourcePicked(sourceTick: s, count: count, which: which, mask: mask, of: of, buf: buf, n: n, dir: .fwd, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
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

    // §2.2 PASSES — the pass's FIRST or LAST hit of a picked pass.
    func testPickPasses() {
        // of 1, every pass picked. FIRST = the hit at step 0; LAST = the hit at step 4.
        XCTAssertTrue(pick(.passes, which: .first, mask: 0b1, of: 1, at: 0).picked, "pass 0 first hit")
        XCTAssertFalse(pick(.passes, which: .first, mask: 0b1, of: 1, at: 4).picked, "step 4 is not the first hit")
        XCTAssertTrue(pick(.passes, which: .first, mask: 0b1, of: 1, at: 8).picked, "pass 1 first hit")
        XCTAssertTrue(pick(.passes, which: .last, mask: 0b1, of: 1, at: 4).picked, "pass 0 last hit")
        XCTAssertFalse(pick(.passes, which: .last, mask: 0b1, of: 1, at: 0).picked, "step 0 is not the last hit")
        // of 4, cell 0 ⇒ passes 0, 4, 8.
        XCTAssertTrue(pick(.passes, which: .first, mask: 0b0001, of: 4, at: 0).picked)
        XCTAssertFalse(pick(.passes, which: .first, mask: 0b0001, of: 4, at: 8).picked, "pass 1 not picked (cell 1 unlit)")
        XCTAssertTrue(pick(.passes, which: .first, mask: 0b0001, of: 4, at: 32).picked, "pass 4 picked")
    }

    // §2.2 PASSES — a pass with no hits picks nothing.
    func testPickPassesEmptyPattern() {
        let empty = [Bool](repeating: false, count: 8)
        let r = euclideousSwapSourcePicked(sourceTick: 0, count: .passes, which: .first, mask: 0b1, of: 1, buf: empty, n: 8, dir: .fwd, cycleLen: 8, cycleHits: 0, sub: 1.0, chains: .off)
        XCTAssertFalse(r.picked, "cycleHits 0 ⇒ nothing")
    }
}
