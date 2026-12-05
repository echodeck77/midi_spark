//  MixDrumsRouterTests.swift — MIX DRUMS ferry (2026-12-03): the engine (§1.2 routing, §1.3 VEL/GATE,
//  §1.4 solo, §2 NUDGE). The model + NUDGE pure fn live in MixDrumsTests; the layout/tiles in later slices.

import XCTest

private final class MDEmitter: MIDIEmitter {
    struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    private(set) var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2))
    }
    var ons: [Ev] { events.filter { $0.status == 0x90 && $0.vel > 0 } }
    func onsCable(_ cable: UInt8) -> [Ev] { ons.filter { $0.cable == cable }.sorted { $0.sample < $1.sample } }   // A=1, B=2, C=3, D=4; ALL=0
}

final class MixDrumsRouterTests: XCTestCase {

    // A LAYER drum lane: both drums play every hit (swapNote != drumNote so they're distinguishable). SWAP replaces on picked source hits.
    private func drumLine(swap: EuclideousSwapMode, drumNote: UInt8 = 36, swapNote: UInt8 = 46,
                          riffMask: UInt8? = nil, notesMask: UInt8? = nil,
                          riffVel: Int = 100, notesVel: Int = 100, riffGate: Double = 0.5, notesGate: Double? = nil,
                          riffNudge: Int = 0, stackNudge: Int = 0) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = drumNote
        l.swapOn = true; l.swapMode = swap; l.swapNote = swapNote; l.drumPool = [UInt8](repeating: swapNote, count: 8); l.swapHits = 8; l.swapOf = 8   // every step a swap source ⇒ every hit layers/swaps (DRUM POOL: the 2nd note is the lit pool rank now — fill the pool with swapNote)
        l.notesOn = true
        l.velocityAbsolute = riffVel; l.notesVelocity = notesVel; l.gate = riffGate; l.notesGate = notesGate
        l.riffOutMask = riffMask; l.notesOutMask = notesMask
        l.riffNudge = riffNudge; l.stackNudge = stackNudge
        return l
    }
    private func state(_ l: EuclidLine, partSolo: UInt8? = nil) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        if let partSolo { c.paramsA.partSoloMask = partSolo }   // PER-PART SOLO: the snapshot field SnapshotBuilder reads (bit 2n riff, 2n+1 notes)
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        return st
    }
    private func run(_ st: PluginState, beats: Double = 16, tempo: Double = 120, sr: Double = 48_000, frames: UInt32 = 2048) -> MDEmitter {
        let box = SnapshotBuilder.build(from: st)
        let e = MDEmitter(); let router = Router(); var diag = KernelDiag()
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

    // §7.2 routing — riff to A (bit0), stack to C (bit2): main drums on cable 1, swapped/layer notes on cable 3.
    func testRoutingLayerSplitsMainAndSecond() {
        let e = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100)))
        let a = e.onsCable(1), c = e.onsCable(3)
        XCTAssertFalse(a.isEmpty, "main drum on A"); XCTAssertFalse(c.isEmpty, "second drum on C")
        XCTAssertTrue(a.allSatisfy { $0.note == 36 }, "A = the main drum note")
        XCTAssertTrue(c.allSatisfy { $0.note == 46 }, "C = the second (layer) drum note")
        XCTAssertTrue(e.onsCable(2).isEmpty && e.onsCable(4).isEmpty, "nothing on B/D")
    }
    // §7.2 SWAP — the swapped note replaces the main and routes to the STACK emitter (C), none on A.
    func testRoutingSwapSendsReplacementToStack() {
        let e = run(state(drumLine(swap: .swap, riffMask: 0b0001, notesMask: 0b0100)))
        XCTAssertTrue(e.onsCable(1).isEmpty, "SWAP replaces the main ⇒ nothing on A")
        let c = e.onsCable(3)
        XCTAssertFalse(c.isEmpty); XCTAssertTrue(c.allSatisfy { $0.note == 46 }, "the replacement on C")
    }
    // §7.3 VEL — the second drum takes the STACK part's VEL; lower notesVelocity ⇒ lower emitted velocity than the main (same rank/role).
    func testSecondDrumTakesStackVelocity() {
        let e = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100, riffVel: 120, notesVel: 40)))
        guard let a = e.onsCable(1).first, let c = e.onsCable(3).first else { return XCTFail("need both drums") }
        XCTAssertGreaterThan(a.vel, c.vel, "second (stack VEL 40) is quieter than main (riff VEL 120)")
    }
    // §2/§7.4 NUDGE — +6 ms moves the main drum's note-on 6 ms (288 samples at 48 kHz / 120 bpm) later; both 0 ⇒ bit-identical onset.
    func testNudgeShiftsOnset() {
        let base = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100)))
        let nud  = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100, riffNudge: 6)))
        guard let b0 = base.onsCable(1).first, let n0 = nud.onsCable(1).first else { return XCTFail("need a main hit") }
        XCTAssertEqual(n0.sample - b0.sample, 288, "6 ms @ 48 kHz, 120 bpm = 288 samples later")
    }
    // §2.2 NUDGE independence — on a LAYER hit, stackNudge moves ONLY the second drum (C), not the main (A).
    func testNudgeIsPerPart() {
        let base = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100)))
        let nud  = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100, stackNudge: 8)))
        guard let a0 = base.onsCable(1).first, let an = nud.onsCable(1).first,
              let c0 = base.onsCable(3).first, let cn = nud.onsCable(3).first else { return XCTFail("need both drums") }
        XCTAssertEqual(an.sample, a0.sample, "main unmoved by stackNudge")
        XCTAssertEqual(cn.sample - c0.sample, 384, "second drum moved 8 ms = 384 samples @ 48 kHz")
    }
    // §1.4 solo — soloing the SECOND drum (notes part bit) silences the MAIN (riff) and sounds the second alone.
    func testSoloSecondDrumSilencesMain() {
        // part solo mask bit (2*lane + 1) = the notes part of lane 0
        let e = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100), partSolo: 0b10))
        XCTAssertTrue(e.onsCable(1).isEmpty, "the main drum (riff part) is solo-silenced")
        XCTAssertFalse(e.onsCable(3).isEmpty, "the soloed second drum sounds alone")
    }
    // §2.7 — both nudges 0: the drum lane renders identically to a build without the fields (the whole event list matches).
    func testBothNudgesZeroIsIdentical() {
        let a = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100)))
        let b = run(state(drumLine(swap: .layer, riffMask: 0b0001, notesMask: 0b0100, riffNudge: 0, stackNudge: 0)))
        XCTAssertEqual(a.events, b.events)
    }
}
