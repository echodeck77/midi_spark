//  DrumMastersTests.swift — DRUM MASTERS (Paul 2026-12-03): the PLAY DRUM / PLAY SWAP global masters gate a DRUM lane's two
//  drums (main / second) through the real engine, separately from the melodic riff/stack masters. The regression that prompted
//  this test: the Router must decide drum-ness by `euclideousKit.kitOn` (the snapshot's kitSnap) — NOT the snapshot line's
//  `laneMode`, which is not threaded into the lane literal, so a master toggle read as melodic and never muted.

import XCTest

final class DrumMastersTests: XCTestCase {
    /// A four-drum-lane document (LAYER: every hit sounds the main drum AND a distinct second drum) with the two drum masters set.
    private func drumState(drumMaster: Bool, swapMaster: Bool) -> PluginState {
        var d = EuclidLine(target: 0, pulses: 8, steps: 8, velocityAbsolute: 100, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)
        d.gate = 0.5; d.laneMode = .drum; d.drumNote = 38; d.notesOn = true
        d.swapOn = true; d.swapMode = .layer; d.swapNote = 50; d.swapOf = 1; d.swapHits = 1
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = [d, d, d, d]
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi; st.euclideousSourcePlan = SourcePlan(midiOctaves: .keep)
        st.drumMaster = drumMaster ? nil : false      // nil = default ON; false = OFF
        st.swapMaster = swapMaster ? nil : false
        return st
    }
    private func noteOns(_ st: PluginState) -> Int {
        let box = SnapshotBuilder.build(from: st)
        let router = Router(); var diag = KernelDiag()
        final class E: MIDIEmitter { var ons = 0; func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { if (b0 & 0xF0) == 0x90 && b2 > 0 { ons += 1 } } }
        let e = E(); let pool = NotePool(); for n in [UInt8]([48, 50, 52, 53, 55, 57, 59, 60]) { pool.noteOn(n, velocity: 100, channel: 0) }
        var ts = 0.0
        while ts * 120.0 / 60.0 / 48000.0 < 6 {
            router.process(box: box, pool: pool, playing: true, beatPos: ts * 120.0 / 60.0 / 48000.0, tempo: 120, sampleRate: 48000, timestampSample: ts, frameCount: 480, out: e, diag: &diag)
            ts += 480
        }
        return e.ons
    }
    func testTheSnapshotCarriesTheDrumMasters() {
        let p = SnapshotBuilder.build(from: drumState(drumMaster: false, swapMaster: true)).cells[Snap.euclideousRow].procs[0]
        XCTAssertFalse(p.drumMaster); XCTAssertTrue(p.swapMaster)
    }
    func testPlayDrumAndPlaySwapMastersEachMuteTheirOwnDrum() {
        let bothOn = noteOns(drumState(drumMaster: true, swapMaster: true))
        XCTAssertGreaterThan(bothOn, 0, "both masters on: the drums sound")
        // PLAY DRUM off removes the MAIN drum (the second still sounds) — strictly fewer note-ons.
        XCTAssertLessThan(noteOns(drumState(drumMaster: false, swapMaster: true)), bothOn, "PLAY DRUM off mutes the main drum")
        // PLAY SWAP off removes the SECOND drum (the main still sounds).
        XCTAssertLessThan(noteOns(drumState(drumMaster: true, swapMaster: false)), bothOn, "PLAY SWAP off mutes the second drum")
        // Both off: silence.
        XCTAssertEqual(noteOns(drumState(drumMaster: false, swapMaster: false)), 0, "both masters off: the drum lane is silent")
    }
}
