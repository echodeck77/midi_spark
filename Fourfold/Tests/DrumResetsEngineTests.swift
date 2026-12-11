//  DrumResetsEngineTests.swift — RESETS IN DRUM MODE (Paul 2026-12-11, plan rev 2 §A / D1 / D2): the KIT drum's phrase position counts from the KIT
//  origin (the lane's second chain) ACROSS rhythm restarts; RHYTHM restarts the pattern and the pick rule only. `euclideousDrumPicksBefore` must equal a
//  brute-force count of the engine's own pick decision (`euclideousSwapSourcePicked`) over every tick, for every count mode, with no restarts, the RHYTHM BAR
//  closed form and the schedule.

import XCTest

final class DrumResetsEngineTests: XCTestCase {
    private struct Rng { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; return s >> 33 }
        mutating func int(_ n: Int) -> Int { Int(next() % UInt64(max(1, n))) } }

    func testSwapActiveCountIsTheBruteForceCount() {
        var r = Rng(s: 7)
        for _ in 0..<400 {
            let of = 1 + r.int(32), mask = UInt32(truncatingIfNeeded: r.next() | (r.next() << 31)), m = Int64(r.int(300))
            var brute: Int64 = 0
            for i in 0..<m where euclideousSwapActive(index: i, on: true, mask: mask, of: of) { brute += 1 }
            XCTAssertEqual(euclideousSwapActiveCount(below: m, mask: mask, of: of), brute, "of \(of) mask \(mask) m \(m)")
        }
    }

    /// A random pattern + pick shape; `chains` decides the restarts. Brute force: count the engine's picks over [0, t).
    private func brute(_ t: Int64, _ k: EuclideousDrumPickShape, buf: [Bool], n: Int, dir: EuclidDir, cl: Int, ch: Int, sub: Double, chains: EuclideousLaneRestartChains) -> Int64 {
        var c: Int64 = 0, x: Int64 = 0
        while x < t {
            if euclideousSwapSourcePicked(sourceTick: x, count: k.count, first: k.first, mid: k.mid, last: k.last, missInner: k.missInner, missOuter: k.missOuter,
                                          mask: k.mask, of: k.of, buf: buf, n: n, dir: dir, cycleLen: cl, cycleHits: ch, sub: sub, chains: chains).picked { c += 1 }
            x += 1
        }
        return c
    }
    private func randomCase(_ r: inout Rng) -> (EuclideousDrumPickShape, [Bool], Int, EuclidDir) {
        let n = 3 + r.int(14), hits = 1 + r.int(n)
        let buf = euclideousNoteViewPattern(pulses: hits, steps: n, rotate: r.int(n), tilt: 0)
        let dir: EuclidDir = [.fwd, .bkw, .pingpong][r.int(3)]
        var k = EuclideousDrumPickShape()
        k.count = [.hits, .misses, .passes][r.int(3)]
        k.first = r.int(2) == 0; k.mid = r.int(2) == 0; k.last = r.int(2) == 0; if !(k.first || k.mid || k.last) { k.first = true }
        k.missInner = r.int(3) != 0; k.missOuter = r.int(3) != 0; if !(k.missInner || k.missOuter) { k.missInner = true }
        k.of = 1 + r.int(7); k.mask = UInt32(1 + r.int((1 << k.of) - 1))
        return (k, buf, n, dir)
    }

    func testPicksBeforeWithNoRestartsIsTheBruteForceCount() {
        var r = Rng(s: 11)
        for c in 0..<150 {
            let (k, buf, n, dir) = randomCase(&r)
            let cl = euclidCycleLen(dir, n: n); var ch = 0; for s in 0..<cl where buf[euclidReadIndex(s, n: n, dir: dir)] { ch += 1 }
            let t = Int64(r.int(400))
            XCTAssertEqual(euclideousDrumPicksBefore(t, shape: k, buf: buf, n: n, dir: dir, cycleLen: cl, cycleHits: ch, sub: 0.25, chains: .off),
                           brute(t, k, buf: buf, n: n, dir: dir, cl: cl, ch: ch, sub: 0.25, chains: .off), "case \(c) \(k)")
        }
    }

    func testPicksBeforeAcrossRhythmBarRestartsIsTheBruteForceCount() {
        var r = Rng(s: 23)
        for c in 0..<150 {
            let (k, buf, n, dir) = randomCase(&r)
            let cl = euclidCycleLen(dir, n: n); var ch = 0; for s in 0..<cl where buf[euclidReadIndex(s, n: n, dir: dir)] { ch += 1 }
            let sub = [0.25, 0.5, 1.0 / 3.0][r.int(3)]
            var chains = EuclideousLaneRestartChains.off
            chains.rhythm = .from([[1], [2], [1, 2], [3], [1, 1, 2]][r.int(5)], hit: false); chains.barBeats = 4; chains.lapBeats = Double(cl) * sub
            let t = Int64(r.int(500))
            XCTAssertEqual(euclideousDrumPicksBefore(t, shape: k, buf: buf, n: n, dir: dir, cycleLen: cl, cycleHits: ch, sub: sub, chains: chains),
                           brute(t, k, buf: buf, n: n, dir: dir, cl: cl, ch: ch, sub: sub, chains: chains), "case \(c) \(k) sub \(sub)")
        }
    }

    /// The schedule path: a DRUM lane whose KIT chain counts BAR (not a closed form ⇒ a schedule is attached) and whose RHYTHM restarts every 1–3 bars.
    func testPicksBeforeThroughTheScheduleIsTheBruteForceCount() {
        var r = Rng(s: 31)
        for c in 0..<40 {
            let (k, _, _, _) = randomCase(&r)
            var l = EuclidLine(target: 0, pulses: 2 + r.int(5), steps: 9 + r.int(7), octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
            l.laneMode = .drum; l.swapOn = true; l.swapCount = k.count; l.swapPassFirst = k.first; l.swapPassMid = k.mid; l.swapPassLast = k.last
            l.swapMissInner = k.missInner; l.swapMissOuter = k.missOuter; l.swapOf = UInt8(k.of); l.swapCustom = (0..<k.of).map { (k.mask >> UInt32($0)) & 1 == 1 }
            l.restartRhythmBars = [UInt8(1 + r.int(3))]; l.restartRhythmOn = true
            l.restartMelodyPasses = [UInt8([1, 2, 4][r.int(3)])]; l.restartMelodyUnit = .bar; l.restartMelodyOn = true
            let lines = [l, EuclidLine(enabled: false), EuclidLine(enabled: false), EuclidLine(enabled: false)]
            let set = euclideousRestartScheduleSet(lines: lines, barBeats: 4, defaultRateBeats: 0.5, riffColumns: 8)
            guard let cfg = euclideousWalkLaneConfig(lane: 0, lines: lines, cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8, defaultRateBeats: 0.5, beatsPerBar: 4, scheduleSet: set) else { XCTFail(); continue }
            XCTAssertNotNil(cfg.chains.schedule, "case \(c): the KIT BAR chain puts this lane on the schedule")
            let shape = euclideousDrumPickShape(l)
            let cl = euclidCycleLen(cfg.dir, n: cfg.n); var ch = 0; for s in 0..<cl where cfg.buf[euclidReadIndex(s, n: cfg.n, dir: cfg.dir)] { ch += 1 }
            for t in stride(from: Int64(0), to: 300, by: 7) {
                XCTAssertEqual(euclideousDrumPicksBefore(t, shape: shape, buf: cfg.buf, n: cfg.n, dir: cfg.dir, cycleLen: cl, cycleHits: ch, sub: cfg.sub, chains: cfg.chains),
                               brute(t, shape, buf: cfg.buf, n: cfg.n, dir: cfg.dir, cl: cl, ch: ch, sub: cfg.sub, chains: cfg.chains), "case \(c) t \(t) \(shape)")
            }
        }
    }
}
