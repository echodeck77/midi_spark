//  VelocityTabV2Tests.swift — VELOCITY TAB V2 ferry (2026-12-09) §5 tests 1–5: the STEP and HIT rates as pure functions (`euclideousVelWalkOrdinal`,
//  `euclideousVelWalkColumn`, `euclideousVelWalkStepBeats`). HIT counts like the riff (Paul 2026-12-09): pattern hits since the walk origin, once per hit.

import XCTest

final class VelocityTabV2Tests: XCTestCase {
    private func walk(_ every: EuclideousDrumRiffEvery, len: Int = 8, stride: Int = 1, dir: RiffDir = .forward) -> EuclideousDrumWalk {
        EuclideousDrumWalk(direction: dir, every: every, length: len, shift: 0, stride: stride, flip: false, level: 40, accent: 120)
    }

    // 1. STEP: a 1/16 lane = S16; a 1/8T lane (4/3 sixteenths) advances every 4/3 and is back at k 0 every 8 steps (32/3 sixteenths), exactly, over 8 bars.
    func testStepRate() {
        let step = walk(.step), s16 = walk(.s16)
        var p = 0.0
        while p < 128 { XCTAssertEqual(step.column(positionSixteenths: p, beatsPerBar: 4, stepSixteenths: 1), s16.column(positionSixteenths: p, beatsPerBar: 4), "p \(p)"); p += 0.25 }
        let trip = ArpRate.r1_8t.beats * 4
        XCTAssertEqual(trip, 4.0 / 3.0, accuracy: 1e-12)
        for i in 0..<96 {   // 96 triplet-eighth steps = 128 sixteenths = 8 bars
            let start = Double(i) * trip
            XCTAssertEqual(step.column(positionSixteenths: start, beatsPerBar: 4, stepSixteenths: trip), i % 8, "step \(i) starts on column \(i % 8)")
            XCTAssertEqual(step.column(positionSixteenths: start + trip * 0.999, beatsPerBar: 4, stepSixteenths: trip), i % 8, "…and holds it to the next step")
        }
        XCTAssertEqual(step.column(positionSixteenths: 32.0 / 3.0, beatsPerBar: 4, stepSixteenths: trip), 0, "k 0 again after 8 steps (32/3 sixteenths)")
        // the lane's step as the engine runs it: rate, a borrowed step ÷ 2^SPEED, a DRUM lane's RATE pad
        var a = EuclidLine(); a.rate = .r1_8t
        XCTAssertEqual(euclideousVelWalkStepBeats(lane: 0, lines: [a]), 1.0 / 3.0, accuracy: 1e-12)
        XCTAssertEqual(euclideousVelWalkStepBeats(lane: 0, lines: [EuclidLine()]), 0.25, accuracy: 1e-12, "unset reads 1/16")
        var d = EuclidLine(); d.rate = .r1_16; d.laneMode = .drum; d.drumPadXParam = .rate
        for step in 0..<9 {
            d.drumPadXValue = step
            XCTAssertEqual(euclideousVelWalkStepBeats(lane: 0, lines: [d]), 0.25 / euclideousDrumRateMultiplier(step: step), accuracy: 1e-12, "RATE pad step \(step)")
        }
    }

    // 2. STEP anchor: the column is a pure function of the position (mid-song start and a locate = playing through); an ALL reset re-anchors at k 0.
    func testStepAnchor() {
        let w = walk(.step, len: 5, stride: 2)
        let stepB = 1.0 / 3.0
        var through: [Int] = []
        var b = 0.0
        while b < 32 { through.append(w.column(atMusicalBeat: b, beatsPerBar: 4, allChain: [], stepBeats: stepB)); b += 0.125 }
        for (i, start) in [97, 3, 200, 41].enumerated() {   // jump in anywhere, in any order
            XCTAssertEqual(w.column(atMusicalBeat: Double(start) * 0.125, beatsPerBar: 4, allChain: [], stepBeats: stepB), through[start], "locate \(i)")
        }
        let chain: [UInt8] = [2]   // an ALL reset every 2 bars
        for bar in [2, 4, 6, 8] { XCTAssertEqual(w.column(atMusicalBeat: Double(bar) * 4, beatsPerBar: 4, allChain: chain, stepBeats: stepB), 0, "ALL reset at bar \(bar) ⇒ k 0") }
        XCTAssertEqual(walk(.step).column(atMusicalBeat: 9 * stepB + 0.01, beatsPerBar: 4, allChain: chain, stepBeats: stepB), 1, "step 9 after the anchor at 0 ⇒ column 1 (9 mod 8)")
    }

    // 3. HIT: four hits, LEN 8, forward: STRIDE 1 plays columns 1, 2, 3, 4; STRIDE 3 plays 1, 4, 7, 2 (1-based).
    func testHitRate() {
        let s1 = walk(.hit), s3 = walk(.hit, stride: 3)
        XCTAssertEqual((0..<4).map { s1.column(positionSixteenths: 999, beatsPerBar: 4, hitOrdinal: Int64($0)) + 1 }, [1, 2, 3, 4])
        XCTAssertEqual((0..<4).map { s3.column(positionSixteenths: 999, beatsPerBar: 4, hitOrdinal: Int64($0)) + 1 }, [1, 4, 7, 2])
        XCTAssertEqual(s1.column(positionSixteenths: 0, beatsPerBar: 4, hitOrdinal: 3), s1.column(positionSixteenths: 77.5, beatsPerBar: 4, hitOrdinal: 3), "HIT ignores time")
    }

    // 4. HIT counting (Paul 2026-12-09, "like the riff"): the ordinal is the lane's pattern hits since its walk origin, from the ONE per-tick core —
    // once per hit (rests don't count), the same on a locate as playing through, and independent of the riff's own HIT|STEP advance.
    func testHitCountsPatternHitsLikeTheRiff() {
        let buf: [Bool] = [true, false, false, true, false, true, false, false]   // 3 of 8
        let sub = 0.25
        func hitOrd(_ tick: Int64, advanceStep: Bool = false) -> Int64 {
            euclideousLaneChainTick(buf: buf, n: 8, dir: .fwd, cycleLen: euclidCycleLen(.fwd, n: 8), sub: sub, tick: tick, chains: .off, legacySpanBeats: 0, advanceStep: advanceStep).advOrd
        }
        var expected: Int64 = 0, ords: [Int64] = []
        for t in Int64(0)..<64 where buf[Int(t % 8)] { ords.append(hitOrd(t)); XCTAssertEqual(hitOrd(t), expected, "hit at tick \(t)"); expected += 1 }
        XCTAssertEqual(ords.count, 24, "3 hits × 8 cycles, one count per hit")
        XCTAssertEqual(hitOrd(45), ords[17], "a locate to tick 45 lands where playing through does (cycle 5, its 3rd hit)"); XCTAssertEqual(hitOrd(45), 17)
        XCTAssertNotEqual(hitOrd(45, advanceStep: true), hitOrd(45), "the riff's STEP advance counts steps — the velocity HIT walk always counts hits")
    }

    // 5. Independence: DRUM on HIT and KIT on 1/4 read their own columns; a STEP walk on a 1/8T lane drifts against a 1/16 lane's.
    func testIndependence() {
        let drum = walk(.hit), kit = walk(.s4)
        // one lane, sixteenth hits: at hit h (time h sixteenths) the DRUM walk is at h mod 8, the KIT walk at floor(h / 4) mod 8
        for h in 0..<32 {
            XCTAssertEqual(drum.column(positionSixteenths: Double(h), beatsPerBar: 4, hitOrdinal: Int64(h)), h % 8)
            XCTAssertEqual(kit.column(positionSixteenths: Double(h), beatsPerBar: 4, hitOrdinal: Int64(h)), (h / 4) % 8)
        }
        let st = walk(.step)
        var differ = 0
        for i in 0..<64 {
            let p = Double(i) * 0.5
            if st.column(positionSixteenths: p, beatsPerBar: 4, stepSixteenths: 4.0 / 3.0) != st.column(positionSixteenths: p, beatsPerBar: 4, stepSixteenths: 1) { differ += 1 }
        }
        XCTAssertGreaterThan(differ, 40, "the triplet lane's STEP walk drifts against the 1/16 lane's")
        XCTAssertEqual(st.column(positionSixteenths: 32, beatsPerBar: 4, stepSixteenths: 4.0 / 3.0), 0, "…and the two meet again at the bar of 32 sixteenths (24 triplet steps, 32 sixteenth steps, both ≡ 0 mod 8)")
        XCTAssertEqual(st.column(positionSixteenths: 32, beatsPerBar: 4, stepSixteenths: 1), 0)
    }
}
