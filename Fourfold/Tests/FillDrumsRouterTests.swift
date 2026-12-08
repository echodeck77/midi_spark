//  FillDrumsRouterTests.swift — FILL · DRUMS ferry (Paul 2026-12-04) §2 engine: the Router's drum-fill branch
//  (which drum sounds per slot, its routing + NORMAL(dyn) velocity, §2.6 LAND, §2.7 second-drum suppression).
//  Modelled on MixDrumsRouterTests' offline driver. No golden coverage exists for drum lanes, so this IS the engine proof.

import XCTest

private final class FDEmitter: MIDIEmitter {
    struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    private(set) var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2))
    }
    var ons: [Ev] { events.filter { $0.status == 0x90 && $0.vel > 0 } }
    func onsCable(_ cable: UInt8, before: Int64 = .max) -> [Ev] { ons.filter { $0.cable == cable && $0.sample < before }.sorted { $0.sample < $1.sample } }   // A=1, B=2, C=3, D=4; ALL=0
    // the time-ordered drum sequence across both parts (MAIN/THIRD on A, SECOND on C) — robust to the region's slot count. `before` caps to one bar (beat 4 ≈ 96000) so the next bar's region slot 0 isn't counted.
    func drumSeq(before: Int64 = .max) -> [UInt8] { ons.filter { ($0.cable == 1 || $0.cable == 3) && $0.sample < before }.sorted { $0.sample != $1.sample ? $0.sample < $1.sample : $0.cable < $1.cable }.map { $0.note } }
}

final class FillDrumsRouterTests: XCTestCase {

    // A DRUM lane with a full-bar fill armed. MAIN=36 (riff part), 2ND=38 (stack part), 3RD=49 (fill-only). The SWAP feature stays OFF
    // (the fill's 2ND is independent). `armed` selects which of the 8 bars fill. HITS ALL (the default) ⇒ every region slot sounds.
    private func drumFillLine(drums: EuclideousFillDrumSet, order: EuclideousFillDrumOrder,
                              hits: EuclideousFillHits = .all, land: Bool = false,
                              armed: [Bool] = [Bool](repeating: true, count: 8),
                              dyn: UInt8 = 0, velAbs: Int = 100,
                              riffMask: UInt8 = 0b0001, notesMask: UInt8 = 0b0100) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.swapNote = 38; l.drumPool = [UInt8](repeating: 38, count: 8); l.dyn = dyn   // DRUM POOL (ferry 2026-12-05): the 2ND drum's note is the lit pool rank now, not swapNote — fill the pool with 38 so the fill 2ND = the expected 38
        l.notesOn = true; l.velocityAbsolute = velAbs
        l.riffOutMask = riffMask; l.notesOutMask = notesMask
        l.fillOn = true; l.fillBars = armed                               // fillLength nil ⇒ BAR = whole-bar region (F = bar start, E = bar end)
        l.fillDrums = drums; l.fillDrumOrder = order; l.fillThird = 49
        l.fillHits = hits; l.fillLand = land
        return l
    }
    private func state(_ l: EuclidLine) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        return st
    }
    private func run(_ st: PluginState, beats: Double = 8, tempo: Double = 120, sr: Double = 48_000, frames: UInt32 = 2048) -> FDEmitter {
        let box = SnapshotBuilder.build(from: st)
        let e = FDEmitter(); let router = Router(); var diag = KernelDiag()
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        let empty = NotePool()
        while beatNow() < beats {
            router.process(box: box, pool: empty, playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: box, pool: empty, playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }

    // §2.3 RUN, all three lit, HITS ALL ⇒ THIRD… then SECOND… then MAIN… (monotonic across the region). MAIN(36)/THIRD(49) → RIFF
    // part (A, cable 1); 2ND(38) → STACK part (C, cable 3). Robust to the region's slot count N.
    func testRunAllThreeLitSplitsAcrossBar() {
        let e = run(state(drumFillLine(drums: [.main, .second, .third], order: .run)), beats: 4)   // one bar
        let seq = e.drumSeq(before: 96_000)
        XCTAssertEqual(seq.count, 8, "8 slots over the bar")
        XCTAssertEqual(seq.first, 49, "RUN starts on THIRD"); XCTAssertEqual(seq.last, 36, "RUN ends on MAIN")
        XCTAssertEqual(Set(seq), [36, 38, 49], "all three drums sound")
        // monotonic groups: once 38 appears no more 49; once 36 appears no more 49/38
        let rank: [UInt8: Int] = [49: 0, 38: 1, 36: 2]
        XCTAssertEqual(seq.map { rank[$0]! }, seq.map { rank[$0]! }.sorted(), "THIRD→SECOND→MAIN, never backwards")
        XCTAssertTrue(e.onsCable(1, before: 96_000).allSatisfy { $0.note == 49 || $0.note == 36 }, "riff part carries MAIN+THIRD only")
        XCTAssertTrue(e.onsCable(3, before: 96_000).allSatisfy { $0.note == 38 }, "stack part carries SECOND only")
        XCTAssertTrue(e.onsCable(2, before: 96_000).isEmpty && e.onsCable(4, before: 96_000).isEmpty, "nothing on B/D")
    }

    // §2.3 ALT, all three lit ⇒ the merged sequence cycles THIRD, SECOND, MAIN (k%3; lit order THIRD,SECOND,MAIN).
    func testAltAllThreeLitCycles() {
        let e = run(state(drumFillLine(drums: [.main, .second, .third], order: .alt)), beats: 4)
        let seq = e.drumSeq(before: 96_000); let cycle: [UInt8] = [49, 38, 36]
        XCTAssertEqual(seq.count, 8)
        for (i, n) in seq.enumerated() { XCTAssertEqual(n, cycle[i % 3], "ALT slot \(i)") }
    }

    // §2.3 MAIN only ⇒ every sounding slot is MAIN (36) on the riff part; nothing on the stack.
    func testMainOnlyRoll() {
        let e = run(state(drumFillLine(drums: [.main], order: .run)), beats: 4)
        let a = e.onsCable(1, before: 96_000)
        XCTAssertEqual(a.count, 8, "8 slots at 1/8 over a 4-beat bar, all sounding (HITS ALL)")
        XCTAssertTrue(a.allSatisfy { $0.note == 36 }, "all MAIN")
        XCTAssertTrue(e.onsCable(3, before: 96_000).isEmpty, "no SECOND ⇒ nothing on the stack part")
    }

    // FILL · DRUMS §2.5 as amended by DRUM VELOCITY TAB §2.4: a FILL MAIN plays the DRUM walk's velocity (× MIX VEL ÷ 127), not NORMAL(dyn);
    // DYN (the ladder) has no effect. Riff 1…8 ascending at 1/8 notes ⇒ each slot's own column.
    func testFillVelocityIsNormalDyn() {
        var l = drumFillLine(drums: [.main], order: .run, dyn: 60, velAbs: 127)
        l.drumVelLevel = 90; l.drumVelAccent = 90
        let e = run(state(l), beats: 4)
        XCTAssertFalse(e.onsCable(1, before: 96_000).isEmpty)
        XCTAssertTrue(e.onsCable(1, before: 96_000).allSatisfy { $0.vel == 90 }, "every fill drum at the DRUM walk's flat 90")
        var m = l; m.velocityAbsolute = 64
        XCTAssertTrue(run(state(m), beats: 4).onsCable(1, before: 96_000).allSatisfy { Int($0.vel) == euclideousDrumMixScaled(90, mix: 64) }, "MIX VEL trims after")
    }

    // §2.6 LAND — bar 0 armed+LAND, bar 1 ×1. The land rejoin (bar 1 downbeat) strikes the fill-only third drum (49) on the riff part,
    // which a MAIN-only fill would never otherwise produce.
    func testLandAddsThirdOnDownbeat() {
        let e = run(state(drumFillLine(drums: [.main], order: .run, land: true, armed: [true] + [Bool](repeating: false, count: 7))), beats: 8)
        let a = e.onsCable(1)
        XCTAssertTrue(a.contains { $0.note == 49 }, "LAND adds the third drum (49) on the downbeat")
        let third = a.first { $0.note == 49 }
        XCTAssertNotNil(third)
        if let third { XCTAssertGreaterThanOrEqual(third.sample, 90_000, "the third lands on the bar-1 downbeat (beat 4 ≈ 96000), not inside the bar-0 region") }
    }

    // §2.7 — inside a fill region the lane's own SWAP second drum does NOT sound separately; only the fill picks do.
    func testSecondDrumSuppressedInRegion() {
        var l = drumFillLine(drums: [.main], order: .run)
        l.swapOn = true; l.swapMode = .layer; l.swapHits = 8; l.swapOf = 8   // every hit would LAYER the second drum, but the fill owns the region
        let e = run(state(l), beats: 4)
        XCTAssertTrue(e.onsCable(3, before: 96_000).isEmpty, "§2.7: the lane's own second drum is suppressed inside the fill region")
        XCTAssertEqual(e.onsCable(1, before: 96_000).count, 8, "the MAIN fill still plays every slot")
    }
}
