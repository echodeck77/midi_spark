//  DrumEngineTests.swift — the DRUM lane on the real euclideous-row path (DRUM MODE §6 + the audition §4.8).
//  (Formerly KitSourceRouterTests; the KIT-pool cases were removed with KIT mode by the DRUM SWAP ferry 2026-11-29.
//  A DRUM lane's pool is drumNote ×8, scaled per rank by the velocity ramp; a same-pitch stack keeps the loudest rank.)

import XCTest

private final class DrumEmitter: MIDIEmitter {
    struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    private(set) var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2))
    }
    var ons: [Ev] { events.filter { $0.status == 0x90 && $0.vel > 0 } }
    func laneNotes(_ lane: Int) -> [Int] { ons.filter { Int($0.cable) == lane + 1 }.sorted { $0.sample < $1.sample }.map { Int($0.note) } }
    func laneOns(_ lane: Int) -> [Ev] { ons.filter { Int($0.cable) == lane + 1 }.sorted { $0.sample < $1.sample } }
}

final class DrumEngineTests: XCTestCase {

    private let pool: [UInt8] = [48, 50, 52, 53, 55, 57, 59, 60]   // a held MIDI chord — a DRUM lane must IGNORE it

    private func drumLine(note: UInt8, low: UInt8 = 40, high: UInt8 = 100, ramp: EuclideousDrumRamp = .up) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)
        l.gate = 0.5; l.laneMode = .drum; l.drumNote = note; l.drumLow = low; l.drumHigh = high; l.drumRamp = ramp
        return l
    }
    private func state(_ lines: [EuclidLine]) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = lines + (lines.count < 4 ? (lines.count..<4).map { _ in EuclidLine(enabled: false) } : [])
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        return st
    }
    private func held() -> NotePool { let p = NotePool(); for n in pool { p.noteOn(n, velocity: 100, channel: 0) }; return p }
    private func run(_ st: PluginState, beats: Double) -> DrumEmitter {
        var d = st; var pl = d.sourcePlanResolved; pl.midiOctaves = .keep; d.euclideousSourcePlan = pl
        let box = SnapshotBuilder.build(from: d)
        let e = DrumEmitter(); let router = Router(); var diag = KernelDiag()
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 2048
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < beats {
            router.process(box: box, pool: held(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: box, pool: held(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }

    // §6.3 — a DRUM lane's pool is drumNote eight times (every rank plays the one note); the held chord never leaks in.
    func testDrumPoolIsOneNote() {
        let notes = run(state([drumLine(note: 38)]), beats: 24).laneNotes(0)
        XCTAssertFalse(notes.isEmpty)
        XCTAssertTrue(notes.allSatisfy { $0 == 38 }, "every rank plays the one drum note")
        XCTAssertFalse(notes.contains(48), "the held chord never leaks in")
    }

    // §6.4 — the ramp velocity feeds the velocity scale; a 0 % rank sends nothing but the walk continues.
    func testDrumRampVelocity() {
        let e = run(state([drumLine(note: 38, low: 0, high: 100, ramp: .up)]), beats: 48)
        let ons = e.laneOns(0)
        XCTAssertFalse(ons.isEmpty)
        XCTAssertTrue(ons.allSatisfy { $0.note == 38 })
        XCTAssertTrue(ons.contains { $0.vel == 100 }, "rank 8 at 100 %")
        XCTAssertTrue(ons.allSatisfy { $0.vel >= 1 }, "no on carries velocity 0")
        let down = run(state([drumLine(note: 38, low: 0, high: 100, ramp: .down)]), beats: 48).laneOns(0)
        XCTAssertTrue(down.contains { $0.vel == 100 })
    }

    // §6.5 — a stack event choosing ranks 2, 5 and 7 sends ONE note at rank 7's (loudest) velocity (UP). Guards the
    // addPitch effective-velocity dedup (DRUM SWAP ferry: a base-only compare lost the loudest ramp rank).
    func testDrumSamePitchHighestRank() {
        var l = drumLine(note: 42, low: 40, high: 100, ramp: .up)
        l.riffOn = false; l.notesOn = true; l.setLitOrder(.derived(litNotes: 0b0101_0010, top: false, top2: false))   // ranks 2, 5, 7
        l.notesGate = 0.3; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)]   // VOICES ALL ⇒ all three in one hit
        let ons = run(state([l]), beats: 16).laneOns(0).filter { $0.note == 42 }
        XCTAssertFalse(ons.isEmpty)
        XCTAssertTrue(ons.allSatisfy { $0.vel == 91 }, "the same-pitch collapse keeps the loudest chosen rank (7 ⇒ 91), not 2 or 5")
    }

    // DRUM SWAP AMENDMENT 1 §6.3 — LAYER sounds BOTH drums on a picked hit, the same drum alone on an unpicked hit, and once when equal.
    func testLayerSoundsBothDrums() {
        var l = drumLine(note: 38, low: 100, high: 100, ramp: .up)   // flat velocity so both notes read at the same vel
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 50; l.swapOf = 2; l.swapHits = 1; l.swapOffset = 0   // cell 0 ⇒ every other hit is picked
        let ons = run(state([l]), beats: 24).laneOns(0)
        XCTAssertFalse(ons.isEmpty)
        // group ons by sample (one hit); a picked hit has {38,50}, an unpicked hit {38}.
        var bySample: [Int64: Set<UInt8>] = [:]; var velBySample: [Int64: Set<UInt8>] = [:]
        for e in ons { bySample[e.sample, default: []].insert(e.note); velBySample[e.sample, default: []].insert(e.vel) }
        let layered = bySample.values.filter { $0 == [38, 50] }.count
        let soloHits = bySample.values.filter { $0 == [38] }.count
        XCTAssertGreaterThan(layered, 0, "some hits layer 38 + 50")
        XCTAssertGreaterThan(soloHits, 0, "some hits play 38 alone")
        XCTAssertTrue(bySample.values.allSatisfy { $0 == [38] || $0 == [38, 50] }, "every hit is 38 or 38+50 — swapNote never sounds alone")
        for (s, notes) in bySample where notes == [38, 50] { XCTAssertEqual(velBySample[s]?.count, 1, "layered notes share one velocity") }
        // every 50 has its own note-off
        let on50 = run(state([l]), beats: 24).events.filter { $0.note == 50 && $0.status == 0x90 && $0.vel > 0 }.count
        let off50 = run(state([l]), beats: 24).events.filter { $0.note == 50 && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }.count
        XCTAssertEqual(on50, off50, "every layered swap note gets its own note-off")
    }

    // AMENDMENT 1 §2.2 — LAYER with swapNote == drumNote sounds once (the same-pitch rule).
    func testLayerEqualNoteSoundsOnce() {
        var l = drumLine(note: 42, low: 100, high: 100, ramp: .up)
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 42; l.swapOf = 1; l.swapHits = 1   // every hit picked, swap == drum
        let ons = run(state([l]), beats: 16).laneOns(0)
        var bySample: [Int64: Int] = [:]; for e in ons where e.note == 42 { bySample[e.sample, default: 0] += 1 }
        XCTAssertFalse(bySample.isEmpty)
        XCTAssertTrue(bySample.values.allSatisfy { $0 == 1 }, "an equal layer note sounds once per hit")
    }

    // §4.8 — the one-shot editor/scrub audition fires a note-on + its note-off even while STOPPED (the DRUM/SWAP note preview).
    func testAuditionSoundsWhileStopped() {
        let st = state([drumLine(note: 42)])
        var d = st; var pl = d.sourcePlanResolved; pl.midiOctaves = .keep; d.euclideousSourcePlan = pl
        let box = SnapshotBuilder.build(from: d)
        let e = DrumEmitter(); let router = Router(); var diag = KernelDiag()
        let sr = 48_000.0, frames: UInt32 = 2048
        let word: UInt32 = (UInt32(1) << 16) | (UInt32(0) << 14) | (UInt32(100) << 7) | UInt32(60)   // lane 0, note 60, vel 100, seq 1
        var ts = 0.0
        for _ in 0..<12 { router.process(box: box, pool: NotePool(), playing: false, beatPos: 0, tempo: 120, sampleRate: sr, timestampSample: ts, frameCount: frames, euclideousKitAudWord: word, out: e, diag: &diag); ts += Double(frames) }
        let ons = e.ons.filter { $0.note == 60 && $0.cable == 1 }
        XCTAssertEqual(ons.count, 1, "fires exactly once (seq unchanged) while stopped")
        XCTAssertEqual(ons.first?.vel, 100, "at the velocity passed in")
        let offs = e.events.filter { $0.note == 60 && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }
        XCTAssertFalse(offs.isEmpty, "and its note-off is sent (no stuck preview note) while stopped")
    }
}
