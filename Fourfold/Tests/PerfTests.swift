//  PerfTests.swift — main-thread performance work (2026-11-20). Pure helpers behind the frame-rate relief valve etc.

import XCTest

final class PerfTests: XCTestCase {
    // P1: Reduce Motion clamps a TimelineView's frame rate to at most euclideousReduceMotionFPS; otherwise the base rate is kept.
    func testAnimIntervalRespectsReduceMotion() {
        // not reduce motion → untouched
        XCTAssertEqual(euclideousAnimInterval(1.0 / 60.0, reduceMotion: false), (1.0 / 60.0) * euclideousAnimFrameSlack, accuracy: 1e-12)
        XCTAssertEqual(euclideousAnimInterval(1.0 / 30.0, reduceMotion: false), (1.0 / 30.0) * euclideousAnimFrameSlack, accuracy: 1e-12)
        // reduce motion → 60/30 fps are clamped down to the 20 fps cap
        XCTAssertEqual(euclideousAnimInterval(1.0 / 60.0, reduceMotion: true), (1.0 / euclideousReduceMotionFPS) * euclideousAnimFrameSlack, accuracy: 1e-12)
        XCTAssertEqual(euclideousAnimInterval(1.0 / 30.0, reduceMotion: true), (1.0 / euclideousReduceMotionFPS) * euclideousAnimFrameSlack, accuracy: 1e-12)
        // already-slower animations keep their own (slower) interval even under reduce motion
        XCTAssertEqual(euclideousAnimInterval(1.0 / 4.0, reduceMotion: true), (1.0 / 4.0) * euclideousAnimFrameSlack, accuracy: 1e-12)
        XCTAssertEqual(euclideousAnimInterval(1.0 / 15.0, reduceMotion: true), (1.0 / 15.0) * euclideousAnimFrameSlack, accuracy: 1e-12)
        XCTAssertEqual(euclideousReduceMotionFPS, 20)
        // POWER SAVER (Paul 2026-12-31): in Low Power Mode, or with the iPad hot, the same cap with Reduce Motion off; slower animations keep their own rate; and it is off again afterwards
        XCTAssertFalse(FourfoldPowerSaver.on)
        FourfoldPowerSaver.on = true; defer { FourfoldPowerSaver.on = false }
        XCTAssertEqual(euclideousAnimInterval(1.0 / 60.0, reduceMotion: false), (1.0 / 20.0) * euclideousAnimFrameSlack, accuracy: 1e-12)
        XCTAssertEqual(euclideousAnimInterval(1.0 / 30.0, reduceMotion: false), (1.0 / 20.0) * euclideousAnimFrameSlack, accuracy: 1e-12)
        XCTAssertEqual(euclideousAnimInterval(1.0 / 4.0, reduceMotion: false), (1.0 / 4.0) * euclideousAnimFrameSlack, accuracy: 1e-12)
        XCTAssertTrue(FourfoldPowerSaver.wanted(lowPower: true, thermal: .nominal)); XCTAssertTrue(FourfoldPowerSaver.wanted(lowPower: false, thermal: .serious)); XCTAssertTrue(FourfoldPowerSaver.wanted(lowPower: false, thermal: .critical))
        XCTAssertFalse(FourfoldPowerSaver.wanted(lowPower: false, thermal: .nominal)); XCTAssertFalse(FourfoldPowerSaver.wanted(lowPower: false, thermal: .fair))
    }

    /// BUG HUNT 2026-12-12 (item 11): the walk config is built once per lane per set of inputs, and the generation moves exactly when an input does.
    func testWalkConfigHolderBuildsOncePerInputs() {
        let holder = EuclideousWalkConfigHolder()
        var lines = (0..<4).map { _ in EuclidLine() }
        func key(_ l: [EuclidLine], tempo: Double = 120) -> EuclideousWalkConfigHolder.Key {
            .init(lines: l, phases: [false, false, false, false], cyc: 4, resetSpanBars: 0, lanesSeq: EuclideousLanesSeq(), fx: EuclideousFX(),
                  swing: 50, stepBeats: 0.5, beatsPerBar: 4, tempo: tempo, columns: 8, poly: false, schedule: nil)
        }
        func ask(_ lane: Int, _ k: EuclideousWalkConfigHolder.Key, _ l: [EuclidLine]) -> EuclideousWalkLaneConfig? {
            holder.config(lane: lane, key: k, schedule: nil) { euclideousWalkLaneConfig(lane: lane, lines: l, cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8) }
        }
        let a = ask(0, key(lines), lines)
        for _ in 0..<50 { XCTAssertEqual(ask(0, key(lines), lines)?.buf, a?.buf) }
        XCTAssertEqual(holder.buildCount, 1)
        _ = ask(1, key(lines), lines); _ = ask(1, key(lines), lines)
        XCTAssertEqual(holder.buildCount, 2)
        let g = holder.generation
        lines[0].pulses += 2
        let b = ask(0, key(lines), lines)
        XCTAssertEqual(holder.buildCount, 3)
        XCTAssertEqual(holder.generation, g + 1)
        XCTAssertEqual(b?.buf, euclideousWalkLaneConfig(lane: 0, lines: lines, cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8)?.buf)
        _ = ask(0, key(lines, tempo: 90), lines)
        XCTAssertEqual(holder.generation, g + 2)
    }
}
