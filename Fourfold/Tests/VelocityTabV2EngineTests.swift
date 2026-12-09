//  VelocityTabV2EngineTests.swift — VELOCITY TAB V2 ferry (2026-12-09) §5 tests 6–7 on the real Router: STEP and HIT walks on DRUM and MELODIC lanes play
//  the columns the pure functions give, the UI's walk mirror (the grid button's playhead and the footer read it) agrees, and live velocity follows.

import XCTest

private final class V2Emitter: MIDIEmitter {
    struct Ev { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2)) }
    var ons: [Ev] { events.filter { $0.status == 0x90 && $0.vel > 0 }.sorted { $0.sample < $1.sample } }
}

final class VelocityTabV2EngineTests: XCTestCase {
    private let grid = [4, 2, 3, 2, 4, 2, 3, 2]
    private func state(_ lines: [EuclidLine]) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = lines + (lines.count..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        var pl = st.sourcePlanResolved; pl.midiOctaves = .keep; st.euclideousSourcePlan = pl
        st.velocityLevels = grid.map { UInt8($0) }
        return st
    }
    private func run(_ st: PluginState, beats: Double = 8, probe: ((Router, V2Emitter) -> Void)? = nil) -> V2Emitter {
        let box = SnapshotBuilder.build(from: st)
        let e = V2Emitter(), router = Router(); var diag = KernelDiag()
        let np = NotePool(); for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 512
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < beats {
            router.process(box: box, pool: np, playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            probe?(router, e)
            ts += Double(frames)
        }
        router.process(box: box, pool: np, playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }
    private func beatOf(_ s: Int64) -> Double { ((Double(s) + 2) / 24_000 * 1000).rounded() / 1000 }   // 120 BPM at 48 kHz: a beat is 24 000 samples
    private func drumLine(pulses: Int = 3) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: pulses, steps: 8, velocityAbsolute: 127, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.drumPool = [UInt8](repeating: 41, count: 8); l.notesOn = true; l.notesVelocity = 127; l.gate = 0.4
        l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1   // a KIT note (41) on every hit, beside the main drum (36)
        l.drumVelLevel = 20; l.drumVelAccent = 120; l.kitVelLevel = 10; l.kitVelAccent = 110
        return l
    }

    // 6. DRUM on HIT and KIT on STEP (and a MELODIC RIFF on HIT): each note's velocity is its walk at the column the pure functions give; the walk mirror
    // (what the grid button's playhead and the footer read) gives the same HIT ordinal at each hit; the live word carries what was sent.
    func testStepAndHitWalksOnTheWire() {
        var l = drumLine()
        l.drumRiffEvery = .hit; l.kitRiffEvery = .step; l.kitRiffStride = 3
        var liveChecked = 0
        let e = run(state([l]), beats: 24) { router, ev in
            if let last = ev.ons.last(where: { $0.note == 36 }) { XCTAssertEqual(Int(router.drumLiveVel & 0xFF), Int(last.vel), "live DRUM byte = the last sent main"); liveChecked += 1 }
        }
        let mains = e.ons.filter { $0.note == 36 && $0.cable == 1 }, kits = e.ons.filter { $0.note == 41 && $0.cable == 1 }
        XCTAssertGreaterThanOrEqual(mains.count, 17); XCTAssertEqual(mains.count, kits.count)
        let dw = l.drumWalk, kw = l.kitWalk
        let cfg = euclideousWalkLaneConfig(lane: 0, lines: [l], cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8)!
        for (h, ev) in mains.enumerated() {
            XCTAssertEqual(Int(ev.vel), dw.velocity(column: dw.column(positionSixteenths: 0, beatsPerBar: 4, hitOrdinal: Int64(h)), ranks: grid), "DRUM hit \(h) plays HIT column \(h % 8)")
            XCTAssertEqual(euclideousVelWalkHitOrdinal(cfg, beat: beatOf(ev.sample) + 0.01), Int64(h), "the mirror's HIT ordinal at hit \(h)")
        }
        for ev in kits {
            let step = Int((beatOf(ev.sample) / 0.5).rounded())   // a 1/8 lane: one step per half beat
            XCTAssertEqual(Int(ev.vel), kw.velocity(column: kw.column(positionSixteenths: beatOf(ev.sample) * 4, beatsPerBar: 4, stepSixteenths: 2), ranks: grid), "KIT on STEP at step \(step)")
            XCTAssertEqual(kw.column(positionSixteenths: beatOf(ev.sample) * 4, beatsPerBar: 4, stepSixteenths: 2), (step * 3) % 8)
        }
        XCTAssertGreaterThan(liveChecked, 100)
        // MELODIC: the RIFF walk on HIT follows the lane's hits, not time
        var m = EuclidLine(target: 0, pulses: 3, steps: 8, velocityAbsolute: 127, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        m.gate = 0.4; m.riffOutMask = 0b0001; m.riffVelLevel = 30; m.riffVelAccent = 120; m.riffVelEvery = .hit
        let mOns = run(state([m]), beats: 24).ons.filter { $0.cable == 1 }
        XCTAssertGreaterThanOrEqual(mOns.count, 10)
        for (h, ev) in mOns.enumerated() { XCTAssertEqual(Int(ev.vel), m.riffVelWalk.velocity(column: m.riffVelWalk.column(positionSixteenths: 0, beatsPerBar: 4, hitOrdinal: Int64(h)), ranks: grid), "riff hit \(h)") }
    }

    // 6b. HIT on a lane whose riff counts STEPS: the velocity walk still counts hits (its own ordinal, not the riff's).
    func testHitIgnoresTheRiffsStepAdvance() {
        var m = EuclidLine(target: 0, pulses: 3, steps: 8, velocityAbsolute: 127, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        m.gate = 0.4; m.riffOutMask = 0b0001; m.riffVelLevel = 30; m.riffVelAccent = 120; m.riffVelEvery = .hit; m.riffAdvanceStep = true
        for (h, ev) in run(state([m])).ons.filter({ $0.cable == 1 }).enumerated() {
            XCTAssertEqual(Int(ev.vel), m.riffVelWalk.velocity(column: h % 8, ranks: grid), "riff hit \(h) under STEP advance")
        }
    }

    // 7. Time rates unchanged: a DRUM walk at S8 plays the S8 column at each hit's time (DRUM VELOCITY TAB's own column tests run alongside).
    func testTimeRatesUnchanged() {
        var l = drumLine(pulses: 8); l.drumRiffEvery = .s8
        for ev in run(state([l])).ons where ev.note == 36 {
            let p = beatOf(ev.sample) * 4
            XCTAssertEqual(Int(ev.vel), l.drumWalk.velocity(column: euclideousDrumWalkColumn(positionSixteenths: p, unit16: 2, direction: .forward, length: 8, shift: 0, stride: 1), ranks: grid))
        }
    }
}
