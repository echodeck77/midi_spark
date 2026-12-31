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

    // MARK: FRAME PACE (Paul 2026-12-31: "Let the page slow itself down")

    private func run(_ p: inout FourfoldFramePacer, _ busy: Double, _ seconds: Int) -> Int { var l = p.level; for _ in 0..<seconds { l = p.look(busy: busy) }; return l }

    func testThePaceStaysFullWhileThePageKeepsUp() {
        var p = FourfoldFramePacer()
        XCTAssertEqual(run(&p, 0.55, 600), 0); XCTAssertEqual(run(&p, 0.74, 600), 0, "busy, but it keeps up")
        for _ in 0..<100 { XCTAssertEqual(p.look(busy: 0.98), 0, "one bad second (a window opening, a scene) is no reason"); XCTAssertEqual(p.look(busy: 0.5), 0) }
    }
    /// Awake is not the same as working (the simulator, 2026-12-31: awake 85 %, working 40 %): waiting for the graphics driver is no reason, a thread that never sleeps is.
    func testThePaceGoesByTheWorkAndNotByTheWaiting() {
        var p = FourfoldFramePacer()
        for _ in 0..<300 { XCTAssertEqual(p.look(busy: 0.40, awake: 0.89), 0) }
        XCTAssertEqual(p.look(busy: 0.40, awake: 0.99), 0); XCTAssertEqual(p.look(busy: 0.40, awake: 0.99), 1)
        for _ in 0..<FourfoldFramePacer.firstPatience { _ = p.look(busy: 0.36, awake: 0.60) }
        XCTAssertEqual(p.level, 0, "a session like DENSE comes back")
    }
    func testThePaceGoesTo30ThenTo20AndNoFurther() {
        var p = FourfoldFramePacer()
        XCTAssertEqual(run(&p, 0.88, 1), 0); XCTAssertEqual(run(&p, 0.88, 1), 1, "two seconds too busy: 30 a second")
        XCTAssertEqual(run(&p, 0.88, 1), 1); XCTAssertEqual(run(&p, 0.88, 1), 2, "still too busy at 30: 20 a second"); XCTAssertEqual(run(&p, 1, 60), 2)
    }
    func testThePaceComesBackOnlyWithRoomToSpare() {
        var p = FourfoldFramePacer(); _ = run(&p, 0.9, 2)
        XCTAssertEqual(run(&p, 0.62, 300), 1, "no room: it stays at 30")
        XCTAssertEqual(run(&p, 0.30, FourfoldFramePacer.firstPatience - 1), 1); XCTAssertEqual(run(&p, 0.30, 1), 0, "eight seconds with room: the full rate")
        XCTAssertEqual(run(&p, 0.30, FourfoldFramePacer.trial + 1), 0, "it lasts")
        XCTAssertEqual(run(&p, 0.9, 4), 2); XCTAssertEqual(run(&p, 0.2, FourfoldFramePacer.firstPatience), 1, "from 20, by way of 30")
    }
    /// A load the reading takes for lighter than it is: each step up that doesn't last doubles the wait, to two minutes, and one that lasts sets it back.
    func testThePaceDoesNotGoToAndFro() {
        var p = FourfoldFramePacer(), changes = 0, last = 0
        for _ in 0..<1800 { let l = p.look(busy: p.level == 0 ? 0.9 : 0.3); if l != last { changes += 1; last = l } }
        XCTAssertLessThanOrEqual(changes, 40, "half an hour of the worst case"); XCTAssertEqual(p.patience, FourfoldFramePacer.mostPatience)
        _ = run(&p, 0.3, 400); XCTAssertEqual(p.level, 0); XCTAssertEqual(p.patience, FourfoldFramePacer.firstPatience)
    }
    func testThePaceSetsTheAnimationsRateAndThePowerSaverGoesBeforeIt() {
        defer { FourfoldPowerSaver.pace = 0; FourfoldPowerSaver.on = false }
        func fps(_ base: Double, reduceMotion: Bool = false) -> Double { euclideousAnimFrameSlack / euclideousAnimInterval(1 / base, reduceMotion: reduceMotion) }
        for (pace, from60, from30) in [(0, 60.0, 30.0), (1, 30, 30), (2, 20, 20)] {
            FourfoldPowerSaver.pace = pace
            XCTAssertEqual(fps(60), from60, accuracy: 1e-9); XCTAssertEqual(fps(30), from30, accuracy: 1e-9); XCTAssertEqual(fps(4), 4, accuracy: 1e-9); XCTAssertEqual(fps(60, reduceMotion: true), 20, accuracy: 1e-9)
        }
        FourfoldPowerSaver.pace = 1; FourfoldPowerSaver.on = true; XCTAssertEqual(FourfoldPowerSaver.level, 2); FourfoldPowerSaver.on = false; XCTAssertEqual(FourfoldPowerSaver.level, 1)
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

    /// CHEAP READS (2026-12-31): the render thread reads a snapshot's kit and its lanes' row in place, with no copy and no lock, so what it reads is shared and must never be written to after it is published.
    func testWhatTheRenderThreadSharesIsNeverWrittenTo() {
        let docs = EuclideousPresets.all.map { $0.make() } + (UInt64(1)...24).map { SessionDocs.random($0) }
        var kits = 0
        for d in docs {
            let box = FreshEngine.box(d), cell = box.cells[Snap.euclideousRow]
            guard let p = box.euclideousParams?.value, let own = cell.procs.first else { return XCTFail("a session has its lanes' row") }
            XCTAssertTrue(p.kitSnap === own.kitSnap); XCTAssertEqual(p.euclidLines, own.euclidLines, "the shared row is the cell's own")
            XCTAssertEqual(box.heads.count, box.cells.count)
            for (c, h) in zip(box.cells, box.heads) { XCTAssertEqual(h != nil, c.machineIndex >= 0); if let h { XCTAssertTrue(h.value.kitSnap === c.proc.kitSnap) } }
            // a session with a DRUM lane has a kit of its own; every other shares the one empty kit
            XCTAssertEqual(p.kitSnap !== EuclideousKitSnap.none, p.kitSnap.anyOn); if p.kitSnap.anyOn { kits += 1 }
        }
        XCTAssertGreaterThan(kits, 5); XCTAssertLessThan(kits, docs.count)
        let none = EuclideousKitSnap.none, fresh = EuclideousKitSnap()
        XCTAssertFalse(none.anyOn); XCTAssertTrue(none.notes.isEmpty && none.vel.isEmpty && none.roles.isEmpty && none.kitTrim.isEmpty)
        XCTAssertEqual(String(describing: Mirror(reflecting: none).children.map { "\($0.label ?? "")=\($0.value)" }), String(describing: Mirror(reflecting: fresh).children.map { "\($0.label ?? "")=\($0.value)" }), "nobody has written to the empty kit")
    }
}
