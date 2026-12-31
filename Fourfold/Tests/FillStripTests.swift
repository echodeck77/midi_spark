//  FillStripTests.swift
//  MINI SPLIT (ferry 2026-12-31) §6 and test 12: what the strip shows of a fill is what the engine plays. Every turn of `euclideousFillStripBars` against the notes a real Router sends (its time, whether it sounds, its rank),
//  over every SPEED, LENGTH, ORDER and HITS, with RUSH, NOTES, RANKS, BREAK, LAND and CHANCE; and §6.2's rule for what a step shows at a beat (`euclideousFillStripHits`).
//  Not in it (the roll's own limits, reported): swing, an ON REST of TIE or REPEAT, a lane that borrows its riff, POLY.

import XCTest

private final class StripEmitter: MIDIEmitter {
    var ons: [(beat: Double, note: Int)] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { if cable == 1, b0 & 0xF0 == 0x90, b2 > 0 { ons.append((Double(sampleTime) / 24_000, Int(b1))) } }
}

final class FillStripTests: XCTestCase {
    private let pool: [UInt8] = [48, 50, 52, 53, 55, 57, 59], ranks = [1, 5, 0, 3, 8, 2, 6, 4]
    private let sub = 0.25
    private func lane(_ set: (inout EuclidLine) -> Void) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 5, steps: 8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.rate = .r1_16; l.gate = 0.2; l.velocityAbsolute = 90; l.litNotes = 0; l.notesOn = false; l.fillOn = true; l.fillLoop = 4; l.fillBars = (0..<8).map { $0 % 2 == 1 }      // (a stored row has 8 bars or 16; LOOP 4 reads the first four)
        set(&l); return l
    }
    private func heard(_ l: EuclidLine, bars: Int) -> [(beat: Double, note: Int)] {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: ranks); c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8; sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc]); st.euclideousNoteSource = .midi
        let box = SnapshotBuilder.build(from: st), e = StripEmitter(), router = Router(), held = NotePool(); var diag = KernelDiag(), ts = 0.0
        for n in pool { held.noteOn(n, velocity: 100, channel: 0) }
        while ts / 24_000 < Double(bars) * 4 { router.process(box: box, pool: held, playing: true, beatPos: ts / 24_000, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: 2048, forceColumn: 0, out: e, diag: &diag); ts += 2048 }
        return e.ons
    }
    private func config(_ l: EuclidLine) -> EuclideousWalkLaneConfig {
        euclideousWalkLaneConfig(lane: 0, lines: [l] + (1..<4).map { _ in EuclidLine(enabled: false) }, cyc: 4, resetSpanBars: 0, lanesSeqRate: EuclideousLanesSeq().rate, lanesSeqLen: EuclideousLanesSeq().len, swingPercent: 50, stepBeats: sub, beatsPerBar: 4, tempo: 120)!
    }

    func testEveryTurnIsWhatTheEnginePlays() {
        var checked = 0, sounded = 0, g = SessionRNG(0x5711)
        for speed in 0...4 { for length in 0...2 { for order in EuclideousFillOrder.allCases { for hits in EuclideousFillHits.allCases {
            let notes = g.pick(EuclideousFillNotes.allCases), rush = g.b(), climb = Int8(g.i(-4...4)), brk = g.b(0.4), land = g.b(), chance = g.pick([100, 100, 50] as [UInt8]), steps = g.pick([7, 8, 16]), pulses = g.i(2...steps), dir = g.pick(EuclidDir.allCases)
            let l = lane { l in l.fillSpeed = UInt8(speed); l.fillLength = UInt8(length); l.fillOrder = order; l.fillHits = hits; l.fillNotes = notes; l.fillCurve = rush ? .rush : .steady; l.fillRanks = climb; l.fillBreak = brk; l.fillLand = land; l.fillChance = chance; l.steps = steps; l.pulses = pulses; l.direction = dir }
            let what = "SPEED \(speed) LENGTH \(length) \(order) \(hits) \(notes) rush \(rush) ranks \(climb) break \(brk) chance \(chance) \(pulses)/\(steps) \(dir)"
            let bars = euclideousFillStripBars(cfg: config(l), line: l, lane: 0, pool: pool.map(Int.init), ranks: ranks, bars: 0...7, beatsPerBar: 4), sent = heard(l, bars: 8)
            for b in bars {
                var want: [(Double, Set<Int>)] = []
                for t in b.turns where t.sounds {
                    guard let r = t.rank else { continue }
                    let up = notes == .oct && (b.turns.firstIndex(of: t) ?? 0) % 2 == 1 ? 12 : 0
                    let p = Set(([r] + t.extraRanks).compactMap { riffResolve(rank: $0, oct: 0, n: pool.count, wrap: .fold, asc: { Int(self.pool[$0]) }).map { $0 + up } }.filter { (0...127).contains($0) }); if !p.isEmpty { want.append((t.start, p)) }
                }
                var got: [(Double, Set<Int>)] = []
                for n in sent where n.beat >= b.lo - 0.001 && n.beat < b.hi - 0.001 { if let k = got.lastIndex(where: { abs($0.0 - n.beat) < 0.002 }) { got[k].1.insert(n.note) } else { got.append((n.beat, [n.note])) } }
                checked += b.turns.count; sounded += want.count
                guard want.count == got.count else { return XCTFail("\(what), bar \(b.lo / 4): \(want.count) turns sound, the engine plays \(got.count): sent \(sent.filter { $0.beat > b.lo - 2 && $0.beat < b.hi + 2 }) · land \(land) · \(b.turns.suffix(8).map { "\($0.start) box \($0.box) \($0.sounds) col \($0.column ?? 0) rank \($0.rank ?? 0)" })") }
                let shift = (got.first?.1.min() ?? 0) - (want.first?.1.min() ?? 0)      // the lane's own octave, the same for every note
                guard shift % 12 == 0 else { return XCTFail("\(what): not a whole octave, \(shift)") }
                for (w, h) in zip(want, got) where abs(w.0 - h.0) > 0.002 || Set(w.1.map { $0 + shift }) != h.1 { return XCTFail("\(what): turn at \(w.0) \(w.1.sorted()), engine \(h.0) \(h.1.sorted())") }
            }
        } } } }
        XCTAssertGreaterThan(checked, 5_000); XCTAssertGreaterThan(sounded, 2_000); print("FILL STRIP: \(checked) turns, \(sounded) sound")
    }

    /// §6.2, §6.3 at a beat.
    func testWhatAStepShows() {
        let l = lane { l in l.fillSpeed = 3; l.fillLength = 0; l.fillHits = .all; l.pulses = 3; l.fillLand = true }, cfg = config(l)
        let bars = euclideousFillStripBars(cfg: cfg, line: l, lane: 0, pool: pool.map(Int.init), ranks: ranks, bars: 0...7, beatsPerBar: 4); XCTAssertEqual(bars.map(\.lo), [4, 12, 20, 28])
        let plain = (0..<8).map { cfg.buf[$0] ? EuclideousStripHit(kind: .hit, tick: $0) : EuclideousStripHit() }
        XCTAssertEqual(euclideousFillStripHits(plain, bars: [], beat: 5, passTick: 16, cfg: cfg).hits, plain, "no fill: as built")
        XCTAssertEqual(euclideousFillStripHits(plain, bars: bars, beat: 1, passTick: 0, cfg: cfg).hits, plain, "a pass with no fill in it"); XCTAssertNil(euclideousFillStripHits(plain, bars: bars, beat: 1, passTick: 0, cfg: cfg).playhead)
        var boxes: [Int] = []
        for k in 0..<32 { let r = euclideousFillStripHits(plain, bars: bars, beat: 4 + Double(k) * 0.125 + 0.01, passTick: 16, cfg: cfg); XCTAssertTrue(r.hits.allSatisfy { $0.kind != .rhythmRest }, "ALL: every step is a hit, turn \(k)"); boxes.append(r.playhead ?? -1) }
        XCTAssertEqual(boxes, (0..<32).map { $0 % 8 }, "×2 over a bar runs through four passes")
        let after = euclideousFillStripHits(plain, bars: bars, beat: 8.01, passTick: 32, cfg: cfg); XCTAssertNil(after.playhead); for i in 1..<8 { XCTAssertEqual(after.hits[i].kind == .rhythmRest, plain[i].kind == .rhythmRest, "after it: the pattern") }; XCTAssertNotEqual(after.hits[0].kind, .rhythmRest, "LAND's step is a hit")
        // STUTTER plays one step over and over: the others have no turn, so they rest
        let s = lane { l in l.fillSpeed = 1; l.fillLength = 0; l.fillHits = .all; l.fillOrder = .stutter; l.pulses = 8 }, c = config(s), one = euclideousFillStripHits((0..<8).map { EuclideousStripHit(kind: .hit, tick: $0) }, bars: euclideousFillStripBars(cfg: c, line: s, lane: 0, pool: pool.map(Int.init), ranks: ranks, bars: 1...1, beatsPerBar: 4), beat: 4.6, passTick: 16, cfg: c)
        XCTAssertEqual(one.playhead, 0); XCTAssertEqual(one.hits.map { $0.kind != .rhythmRest }, [true] + [Bool](repeating: false, count: 7))
        // how long one bar takes to work out
        let t0 = CFAbsoluteTimeGetCurrent(); for _ in 0..<200 { _ = euclideousFillStripBars(cfg: cfg, line: l, lane: 0, pool: pool.map(Int.init), ranks: ranks, bars: 1...1, beatsPerBar: 4) }
        print("FILL STRIP: one bar of 32 turns \(String(format: "%.3f", (CFAbsoluteTimeGetCurrent() - t0) * 1000 / 200)) ms")
    }
}
