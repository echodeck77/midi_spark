//  MuteRollDrumGhostTests.swift — MUTE ROLL DRUMS (Paul 2026-12-10): the MUTE tab's upcoming notes for a DRUM lane (`euclideousDrumLaneGhostHits`)
//  must be what the real Router sends — the DRUM note on the DRUM (riff) part on every hit, the KIT's ORDER pick on the KIT (notes) part where DRUM COUNT
//  picks (HITS / MISSES / PASSES, SWAP / LAYER, DELAY), at the same onsets. Before this the roll predicted a DRUM lane as a MELODIC one (the pool walk), so its
//  upcoming notes sat at pool pitches, the KIT ghosts were never hollow, and the long notes-layer ghosts ran to the window's end.

import XCTest

private final class SilentEmitter: MIDIEmitter {
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {}
}

final class MuteRollDrumGhostTests: XCTestCase {
    private let from = 8.0, to = 24.0   // a window well after the start (stack steps and pass counts are past their first period)

    private func drumLine(pulses: Int, steps: Int, rate: ArpRate = .r1_8, note: UInt8 = 36) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: pulses, steps: steps, octave: 0, rate: rate, useRiff: true, riffOn: true, sourceMode: .midi)
        l.gate = 0.5; l.laneMode = .drum; l.drumNote = note; l.notesOn = true
        return l
    }
    private func withKit(_ l: inout EuclidLine, layer: Bool, count: EuclideousSwapCount, hits: Int = 1, of: Int = 1, delay: Int = 0) {
        l.swapOn = true; l.swapMode = layer ? .layer : .swap; l.swapCount = count; l.swapHits = UInt8(hits); l.swapOf = UInt8(of); l.swapDelay = UInt8(delay)
        l.drumPool = [42, 46, 49, 51, 38, 39, 44, 56]
        l.drumPoolLit = [true, false, true, false, true, false, false, false]   // three lit ranks ⇒ ORDER walks 42 · 49 · 38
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
    /// What the Router SENT in [from, to): (onset ms, part, pitch), riff part = DRUM, notes part = KIT.
    private func sent(_ st: PluginState) -> [String] {
        let box = SnapshotBuilder.build(from: st)
        let router = Router(); var diag = KernelDiag(); let e = SilentEmitter(); let pool = NotePool()
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 480
        var ts = 0.0, recs: [NoteRollRecord] = []
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < to + 0.5 {
            router.process(box: box, pool: pool, playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            recs += router.rollRing.drain(); ts += Double(frames)
        }
        return recs.filter { $0.flags & NoteRollRecord.endFlag == 0 && $0.flags & NoteRollRecord.outsMask != 0 && $0.onBeat >= from - 1e-3 && $0.onBeat < to - 1e-3 }
            .map { key($0.onBeat, part: Int($0.part), pitch: $0.pitch) }.sorted()
    }
    /// What the MUTE roll PREDICTS for lane 0 over the same window.
    private func predicted(_ lines: [EuclidLine], drumOn: Bool = true, kitOn: Bool = true) -> [String] {
        let l = lines[0]
        guard var cfg = euclideousWalkLaneConfig(lane: 0, lines: lines, cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8) else { XCTFail("no cfg"); return [] }
        cfg.sub /= max(0.0001, euclideousDrumLanePadRateMult(l))
        let kit = kitOn ? EuclideousDrumGhostKit(line: l, lane: 0, pool: euclideousDrumEffectiveKit(lines, lane: 0),
                                                 lit: l.drumPoolLitResolved(lane: 0, template: euclideousDrumEffectiveKitTemplate(lines, lane: 0))) : nil
        let hits = euclideousDrumLaneGhostHits(cfg: cfg, from: from, to: to, drumNote: drumOn ? euclideousDrumNote(l, lane: 0) : nil, kit: kit, lane: 0,
                                               mainLen: { _ in 0.1 }, kitLen: { _ in 0.1 })
        var out: [String] = []
        for h in hits {
            for p in h.riffPitches { out.append(key(h.onset, part: 0, pitch: p)) }
            for p in h.notesPitches where !h.riffPitches.contains(p) { out.append(key(h.onset, part: 1, pitch: p)) }   // the engine's same-pitch dedup on one output
        }
        return out.sorted()
    }
    private func key(_ beat: Double, part: Int, pitch: UInt8) -> String { String(format: "%08.3f p%d n%d", beat, part, Int(pitch)) }

    private func check(_ l: EuclidLine, _ tag: String, file: StaticString = #filePath, line: UInt = #line) {
        let lines = [l]
        let engine = sent(state(lines)), roll = predicted(lines)
        XCTAssertFalse(engine.isEmpty, "\(tag): the engine sent something", file: file, line: line)
        if l.swapOnResolved { XCTAssertTrue(engine.contains { $0.contains(" p1 ") }, "\(tag): the engine sent KIT notes (the case is not trivial)", file: file, line: line) }
        XCTAssertEqual(roll, engine, "\(tag): the roll's upcoming notes are exactly what the engine sends", file: file, line: line)
    }

    func testPlainDrumLane() { check(drumLine(pulses: 5, steps: 16), "DRUM only, 5 of 16") }

    func testLayerHitsWalksTheKitOrder() {
        var l = drumLine(pulses: 4, steps: 8); withKit(&l, layer: true, count: .hits, hits: 1, of: 2)
        check(l, "LAYER · HITS 1 of 2")
    }
    func testSwapHitsReplacesTheMain() {
        var l = drumLine(pulses: 5, steps: 8); withKit(&l, layer: false, count: .hits, hits: 1, of: 3)
        check(l, "SWAP · HITS 1 of 3")
    }
    func testMissesSoundOnRests() {
        for layer in [true, false] {
            var l = drumLine(pulses: 3, steps: 8); withKit(&l, layer: layer, count: .misses, hits: 1, of: 2)
            check(l, "MISSES 1 of 2 layer=\(layer)")
        }
    }
    func testPassesFirstAndLast() {
        var l = drumLine(pulses: 4, steps: 8); withKit(&l, layer: true, count: .passes); l.swapPassFirst = true; l.swapPassLast = true
        check(l, "PASSES FIRST + LAST")
    }
    func testSwapWithDelayMovesTheKitAndDropsTheSourceMain() {
        var l = drumLine(pulses: 4, steps: 16); withKit(&l, layer: false, count: .hits, hits: 1, of: 2, delay: 2)
        check(l, "SWAP · DELAY 2")
    }
    func testRatePadDividesTheStep() {
        var l = drumLine(pulses: 3, steps: 8); withKit(&l, layer: true, count: .hits, hits: 1, of: 2)
        l.drumPadXParam = .rate; l.drumPadXValue = 3   // ×2
        XCTAssertEqual(euclideousDrumLanePadRateMult(l), 2)
        check(l, "RATE ×2")
    }
    func testBackwardDirection() {
        var l = drumLine(pulses: 3, steps: 8); withKit(&l, layer: true, count: .misses, hits: 1, of: 3); l.direction = .bkw
        check(l, "BKW · MISSES")
    }
    func testAPartThatIsOffPredictsNothing() {
        var l = drumLine(pulses: 4, steps: 8); withKit(&l, layer: true, count: .hits)
        XCTAssertTrue(predicted([l], drumOn: false, kitOn: false).isEmpty)
        XCTAssertTrue(predicted([l], drumOn: true, kitOn: false).allSatisfy { $0.hasSuffix("n36") }, "KIT off ⇒ only the DRUM note")
        XCTAssertTrue(predicted([l], drumOn: false, kitOn: true).allSatisfy { !$0.hasSuffix("n36") }, "DRUM off ⇒ only KIT notes")
    }
    // the KIT ghosts carry the second-drum mark through to the roll, so they draw hollow like the played KIT notes
    func testKitGhostsAreMarkedSecondDrum() {
        let plan = EuclideousLaneGhostPlan(lane: 0, riffOuts: 1, notesOuts: 1,
                                           hits: [EuclideousGhostHit(onset: 1, riffPitches: [36], riffLens: [0.1], riffBlind: false, riffBlindLen: 0, heldRiffPitch: nil, notesPitches: [42], notesLen: 0.1)],
                                           drum: true)
        let g = euclideousGhostsForOutput(plan, output: 0)
        XCTAssertEqual(g.map { $0.secondDrum }, [false, true])
        var m = NoteRollModel(); m.ingest([])
        let roll = euclideousEmitterRoll(output: 0, windowStart: 0, windowEnd: 4, playhead: 0.5, model: m, cells16: 0xFFFF, unitBeats: 0.25, ghosts: g)
        XCTAssertEqual(roll.map { $0.secondDrum }, [false, true])
    }
}
