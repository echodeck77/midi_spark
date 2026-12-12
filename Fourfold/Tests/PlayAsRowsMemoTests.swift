//  PlayAsRowsMemoTests.swift — BUG HUNT 2026-12-12: the PLAY AS ROWS resolver's checkpoints (`EuclideousRowsMemo`) are a pure optimisation:
//  a walk resumed from a checkpoint is the walk from the origin, whatever order the hit ordinals are asked in and however the inputs change.

import XCTest

final class PlayAsRowsMemoTests: XCTestCase {
    private struct RNG { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s >> 33 }
                         mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) } }
    private struct Inputs {
        var order: [EuclideousOrderChip]?, voices: [EuclideousVoicesChip]?, spread: [EuclideousSpreadChip]?
        var lit = EuclideousLitOrder(), roles: UInt16 = 0, repeats: UInt16 = 0
        var bassOn = false, bassMode = EuclideousBassMode.allCases[0], shiftStart = 0, driftOn = false, driftStep = 1, lane = 0
    }
    private func random(_ r: inout RNG) -> Inputs {
        var i = Inputs()
        if r.int(4) > 0 { i.order = (0..<(1 + r.int(4))).map { _ in EuclideousOrderChip(value: EuclideousOrderMode.allCases[r.int(EuclideousOrderMode.allCases.count)], hits: 1 + r.int(9)) } }
        if r.int(4) > 0 { i.voices = (0..<(1 + r.int(4))).map { _ in EuclideousVoicesChip(value: EuclideousVoicesMode.allCases[r.int(EuclideousVoicesMode.allCases.count)], hits: 1 + r.int(9)) } }
        if r.int(3) > 0 { i.spread = (0..<(1 + r.int(3))).map { _ in EuclideousSpreadChip(value: EuclideousSpreadMode.allCases[r.int(EuclideousSpreadMode.allCases.count)], hits: 1 + r.int(9)) } }
        var ranks = Array(0..<8); for k in stride(from: 7, to: 0, by: -1) { ranks.swapAt(k, r.int(k + 1)) }
        for k in ranks.prefix(1 + r.int(8)) { i.lit.append(k) }
        i.roles = UInt16(truncatingIfNeeded: r.next()); i.repeats = UInt16(truncatingIfNeeded: r.next())
        i.bassOn = r.int(3) == 0; i.bassMode = EuclideousBassMode.allCases[r.int(EuclideousBassMode.allCases.count)]
        i.shiftStart = r.int(8); i.driftOn = r.int(2) == 0; i.driftStep = 1 + r.int(3); i.lane = r.int(4)
        return i
    }
    private func resolve(_ i: Inputs, _ h: Int64, _ memo: UnsafeMutablePointer<EuclideousRowsMemo>?) -> EuclideousRowsHit {
        euclideousRowsResolve(orderChain: i.order, voicesChain: i.voices, spreadChain: i.spread, litOrder: i.lit, roles: i.roles, repeats: i.repeats,
                              bassOn: i.bassOn, bassMode: i.bassMode, shiftStart: i.shiftStart, driftOn: i.driftOn, driftStep: i.driftStep, lane: i.lane, hitOrdinal: h, memo: memo)
    }

    // every ordinal, in playing order with TIE-style look-aheads, jumps back (a restart), far jumps (past the run block) and edits mid-run
    func testAResumedWalkIsTheWalkFromTheOrigin() {
        let memo = UnsafeMutablePointer<EuclideousRowsMemo>.allocate(capacity: 1); memo.initialize(to: EuclideousRowsMemo()); defer { memo.deallocate() }
        var r = RNG(s: 0xF0F0_1212)
        var checked = 0
        for _ in 0..<60 {
            var inp = random(&r)
            var h: Int64 = Int64(r.int(3)) * 900
            for _ in 0..<260 {
                switch r.int(40) {
                case 0: h = Int64(r.int(50))                        // a melody restart
                case 1: h += Int64(500 + r.int(4000))               // a long skip (crosses the run block)
                case 2: inp = random(&r)                            // an edit: every input may change
                case 3: inp.lit = random(&r).lit                    // …or only the lit order
                default: h += Int64(1 + r.int(3))                   // the next hit (some hits don't resolve)
                }
                XCTAssertEqual(resolve(inp, h, memo), resolve(inp, h, nil), "hit \(h)"); checked += 1
                if r.int(3) == 0 {                                  // a look-ahead over the next few hits, then back to the playing hit
                    for k in 1...Int64(1 + r.int(80)) { XCTAssertEqual(resolve(inp, h + k, memo), resolve(inp, h + k, nil), "look-ahead \(h + k)"); checked += 1 }
                    XCTAssertEqual(resolve(inp, h, memo), resolve(inp, h, nil), "back at \(h)")
                }
            }
        }
        XCTAssertGreaterThan(checked, 20_000)
    }

    // two lanes' inputs sharing one memo never read each other's state (the key covers the inputs; the Router keeps one memo per lane anyway)
    func testASharedMemoNeverMixesInputs() {
        let memo = UnsafeMutablePointer<EuclideousRowsMemo>.allocate(capacity: 1); memo.initialize(to: EuclideousRowsMemo()); defer { memo.deallocate() }
        var r = RNG(s: 77)
        let a = random(&r), b = random(&r)
        for h in stride(from: Int64(0), to: 1500, by: 7) {
            XCTAssertEqual(resolve(a, h, memo), resolve(a, h, nil)); XCTAssertEqual(resolve(b, h + 3, memo), resolve(b, h + 3, nil))
        }
    }

    // the point of it: a far-out hit costs a checkpoint span, not the whole run
    func testTheMemoHoldsACheckpointNearThePlayingHit() {
        let memo = UnsafeMutablePointer<EuclideousRowsMemo>.allocate(capacity: 1); memo.initialize(to: EuclideousRowsMemo()); defer { memo.deallocate() }
        var r = RNG(s: 5); let inp = random(&r)
        for h in Int64(0)...1000 { _ = resolve(inp, h, memo) }
        let best = max(memo.pointee.a.valid ? memo.pointee.a.at : -1, memo.pointee.b.valid ? memo.pointee.b.at : -1)
        XCTAssertEqual(best, 960, "the newest checkpoint sits on the last multiple of \(euclideousRowsCheckpointEvery) at or before the playing hit")
    }
}
