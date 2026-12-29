//  CCPartsModelTests.swift — CC PARTS (Docs/ferry-cc-parts.md) §8 tests 2 to 10: the two stored fields and the pure functions of §2 and §3.
//  Where a test says what the ENGINE plays (tests 5 to 8), the pure functions are held to the notes the Router sends: a part's hits to its own notes' times, a level to the velocity or the length the walk gave that note.

import XCTest

final class CCPartsModelTests: XCTestCase {
    private typealias A = CCPartsAsSavedTests
    private typealias G = GateModesAsSavedTests
    private typealias O = OutGridAsSavedTests
    private static let samplesPerBeat = 24_000.0      // 48 kHz at 120 BPM, as `CCPartsAsSavedTests.render` plays

    // MARK: helpers

    /// A lane of a document as the page's walk mirror sees it.
    static func lane(_ d: PluginState, _ i: Int, tempo: Double = 120) -> EuclideousCCLane {
        let lines = d.euclideousLinesResolved
        let cfg = euclideousWalkLaneConfig(lane: i, lines: lines, cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8, tempo: tempo)!
        // (the riff as the snapshot holds it: where none is written a DRUM session has its own default, 8 7 6 5, `SnapshotBuilder`; the page reads the same, `effectiveMonoRanks`)
        return EuclideousCCLane(cfg: cfg, line: lines[i], lane: i, ranks: d.euclideousRiffResolved.ranksResolved(drum: euclideousSessionIsDrum(lines)), kitLit: lines[i].laneModeResolved == .drum && lines[i].drumPoolLitResolved(lane: i).contains(true),
                                velocityGrid: d.velocityGridResolved, gateGrid: d.gateGridResolved, beatsPerBar: 4, allChain: d.allChainResolved, tempo: tempo)
    }
    struct Note: Equatable { var t: Int64; var note: Int; var vel: Int; var len: Int64 }
    /// The notes sent on one output's own cable (1 = A … 4 = D), each with its length in samples.
    static func notes(_ e: GateModesAsSavedTests.Rec, cable: UInt8) -> [Note] {
        var out: [Note] = [], open: [Int: Int] = [:]
        for m in e.ev where m.cable == cable {
            let on = m.a & 0xF0 == 0x90 && m.c > 0, off = m.a & 0xF0 == 0x80 || (m.a & 0xF0 == 0x90 && m.c == 0)
            if on { open[Int(m.b)] = out.count; out.append(Note(t: m.t, note: Int(m.b), vel: Int(m.c), len: -1)) }
            else if off, let i = open[Int(m.b)] { out[i].len = m.t - out[i].t; open[Int(m.b)] = nil }
        }
        return out
    }
    private static func sample(_ beat: Double) -> Int64 { Int64((beat * samplesPerBeat).rounded(.down)) }
    /// A hit's time against a note's: the engine floors a beat to a sample, so they agree within two.
    private static func near(_ a: Int64, _ b: Int64) -> Bool { abs(a - b) <= 2 }
    /// The plain ticks of `bars` bars, and the tick the run ends on (its hit is sent on the last sample of the last buffer).
    private static func ticks(_ v: EuclideousCCLane, bars: Int) -> ClosedRange<Int64> { 0...Int64((Double(bars) * 4 / v.cfg.sub).rounded()) }
    /// Every hit of the part falls on a note of its output, and every note of that output on a hit of the part.
    private func assertHitsAreTheNotes(_ d: PluginState, lane i: Int, second: Bool, cable: UInt8, bars: Int = 8, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let v = Self.lane(d, i), hits = euclideousCCPartHits(v, second: second, ticks: Self.ticks(v, bars: bars))
        let notes = Self.notes(A.render([(d, Double(bars) * 4)], frames: 256), cable: cable)
        let noteTimes = Array(Set(notes.map { $0.t })).sorted(), hitTimes = hits.map { Self.sample($0.beat + $0.shift) }
        for t in hitTimes { XCTAssertTrue(noteTimes.contains { Self.near($0, t) }, "\(name): a hit at sample \(t) (beat \(Double(t) / Self.samplesPerBeat)) with no note of the part", file: file, line: line) }
        for t in noteTimes { XCTAssertTrue(hitTimes.contains { Self.near($0, t) }, "\(name): a note of the part at sample \(t) (beat \(Double(t) / Self.samplesPerBeat)) and no hit", file: file, line: line) }
        if !name.contains("off") { XCTAssertGreaterThan(hits.count, 2, "\(name): too few hits to prove anything", file: file, line: line) }
    }

    // MARK: test 2 (the stored form; the released build's own run is in the status log)

    func testTheNewFieldsAreWrittenOnlyWhenSetAndAnOlderDecoderIgnoresThem() throws {
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        var set = EmitterCCSet()
        let plain = String(decoding: try enc.encode(set), as: UTF8.self)
        XCTAssertFalse(plain.contains("part") || plain.contains("walkValue"), "a slot that stores neither writes neither key")
        set[output: 0, slot: 0] = EmitterCC(on: true, valueMode: .hits, driverLane: 3, part: .second, walkValue: .gate)
        set[output: 1, slot: 2] = EmitterCC(on: true, valueMode: .riff, driverLane: 2, part: .second)
        set[output: 2, slot: 1] = EmitterCC(on: true, valueMode: .hits, walkValue: .vel)
        let data = try enc.encode(set), text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"part\":\"SECOND\"") && text.contains("\"walkValue\":\"GATE\"") && text.contains("\"walkValue\":\"VEL\""))
        XCTAssertEqual(try JSONDecoder().decode(EmitterCCSet.self, from: data), set, "the fields round-trip")
        // The released decoder: these keys, read with the keys it knows. A VEL / GATE slot is HITS, a STACK-value slot is RIFF, each on its lane.
        struct Released: Decodable { var on: Bool; var ccNumber: Int; var valueMode: String; var driverLane: Int? }
        let old = try JSONDecoder().decode([Released].self, from: data)
        XCTAssertEqual(old[0].valueMode, "HITS"); XCTAssertEqual(old[0].driverLane, 3); XCTAssertEqual(old[6].valueMode, "RIFF"); XCTAssertEqual(old[6].driverLane, 2); XCTAssertEqual(old[9].valueMode, "HITS")
        // A word a later version might store is nil here, not an error, and the rest of the slot is kept.
        let odd = try JSONDecoder().decode(EmitterCC.self, from: Data(#"{"on":true,"ccNumber":20,"valueMode":"RIFF","part":"THIRD","walkValue":"PRESSURE","driverLane":4}"#.utf8))
        XCTAssertEqual(odd, EmitterCC(on: true, ccNumber: 20, valueMode: .riff, driverLane: 4))
    }
    func testAutoFromIsAlwaysTheFirstPartAndOnlyAStoredFieldMakesANewOrderSlot() {
        XCTAssertEqual(EmitterCC(part: .second).partResolved, .first, "§1.4: auto FROM is always FIRST")
        XCTAssertEqual(EmitterCC(driverLane: 2, part: .second).partResolved, .second)
        XCTAssertEqual(EmitterCC(driverLane: 2).partResolved, .first, "nil is FIRST")
        XCTAssertFalse(EmitterCC(on: true, valueMode: .riff, driverLane: 2).isNewOrder)
        XCTAssertTrue(EmitterCC(driverLane: 2, part: .first).isNewOrder); XCTAssertTrue(EmitterCC(walkValue: .vel).isNewOrder)
        let cfg = EmitterCCCfg(EmitterCC(on: true, driverLane: 4, part: .second, walkValue: .gate))
        XCTAssertTrue(cfg.second); XCTAssertEqual(cfg.walkValue, .gate); XCTAssertTrue(cfg.newOrder)
        XCTAssertFalse(EmitterCCCfg(EmitterCC(on: true, valueMode: .climb, driverLane: 1)).newOrder)
    }
    func testBothFieldsGoWhereverASlotGoes() throws {
        // §1.5: a session, a preset, a scene and an undo step all carry the whole slot
        var d = O.doc(drum: true)
        var set = EmitterCCSet(); set[3] = EmitterCC(on: true, ccNumber: 33, valueMode: .hits, driverLane: 2, part: .second, walkValue: .gate); set[9] = EmitterCC(on: true, valueMode: .riff, driverLane: 4, part: .second)
        d.euclideousEmitterCCs = set
        XCTAssertEqual(try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d)))).euclideousEmitterCCsResolved, set, "the session and a user preset (one codec)")
        fourfoldCaptureScene(2, in: &d)
        d.euclideousEmitterCCs = nil; XCTAssertTrue(d.euclideousEmitterCCsResolved.isAllDefault)
        fourfoldLoadScene(2, in: &d)
        XCTAssertEqual(d.euclideousEmitterCCsResolved, set, "a scene")
        XCTAssertEqual(try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d)))).euclideousEmitterCCsResolved, set, "…saved with its session")
        XCTAssertEqual(O.box(d).cells[Snap.euclideousRow].procs.first?.emitterCCs, EmitterCCSnap(set), "the snapshot the render thread reads")
        XCTAssertEqual(EmitterCCSnap(set)[3].walkValue, .gate); XCTAssertTrue(EmitterCCSnap(set)[9].second); XCTAssertTrue(EmitterCCSnap(set).anyNewOrder); XCTAssertFalse(EmitterCCSnap(EmitterCCSet()).anyNewOrder)
        // normalising a slot (every write through the set does) keeps both
        XCTAssertEqual(set[3].normalized(), set[3])
    }
    func testTheKindOfAValue() {
        func k(_ m: EmitterCCValueMode, _ w: EmitterCCWalkValue? = nil, second: Bool = false, drum: Bool = false) -> EuclideousCCValueKind { euclideousCCValueKind(mode: m, walk: w, second: second, drum: drum) }
        XCTAssertEqual(k(.hits, .vel), .vel); XCTAssertEqual(k(.hits, .gate, second: true, drum: true), .gate)
        XCTAssertEqual(k(.riff), .riff); XCTAssertEqual(k(.riff, second: true), .riff, "STACK as a value is the stored RIFF")
        XCTAssertEqual(k(.riff, drum: true), .riff, "§3.7: a slot already on RIFF in a DRUM session keeps what it sends")
        XCTAssertEqual(k(.riff, second: true, drum: true), .hits, "§3.7: a slot on STACK whose session went to DRUM plays as HITS from the KIT")
        XCTAssertEqual(k(.pingPong, second: true, drum: true), .ping); XCTAssertEqual(k(.climb), .climb); XCTAssertEqual(k(.hits), .hits)
        let cc = EmitterCCCfg(EmitterCC(on: true, valueMode: .hits, to: .next, walkValue: .vel))
        XCTAssertEqual(cc.effectiveTo(kind: .vel), .next, "§3.6: TO is read for VEL and GATE as it is for RIFF"); XCTAssertEqual(cc.effectiveTo(kind: .hits), .rest)
        XCTAssertEqual(["RIFF", "STACK", "DRUM", "KIT"], [euclideousCCPartName(second: false, drum: false), euclideousCCPartName(second: true, drum: false), euclideousCCPartName(second: false, drum: true), euclideousCCPartName(second: true, drum: true)])
    }

    // MARK: test 3

    func testLevels() {
        XCTAssertEqual((1...4).map { euclideousCCLevelValue(level: $0, low: 12, high: 118) }, [12, 47, 83, 118])
        XCTAssertEqual((1...4).map { euclideousCCLevelValue(level: $0, low: 118, high: 12) }, [118, 83, 47, 12])
        XCTAssertEqual((1...4).map { euclideousCCLevelValue(level: euclideousCCLevel(gridLevel: $0, flip: true), low: 12, high: 118) }, [118, 83, 47, 12], "FLIP reverses")
        XCTAssertEqual((1...4).map { euclideousCCLevelValue(level: euclideousCCLevel(gridLevel: $0, flip: true), low: 118, high: 12) }, [12, 47, 83, 118])
        XCTAssertEqual(Set((1...4).map { euclideousCCLevelValue(level: $0, low: 64, high: 64) }), [64], "LOW equal to HIGH gives one value")
        let cfg = EmitterCCCfg(EmitterCC(on: true, high: 118, low: 12, walkValue: .gate))
        XCTAssertEqual((1...4).map { cfg.value(kind: .gate, EmitterCCPartIn(level: $0), span: .full) }, [12, 47, 83, 118])
        XCTAssertNil(cfg.value(kind: .vel, EmitterCCPartIn(level: 0), span: .full))
    }

    // MARK: test 4

    func testAGateGridOnADrumLaneOfElevenHits() {
        let d = O.doc(drum: true, { l, i in l.steps = 16; l.pulses = i == 0 ? 11 : 0; l.rate = .r1_16; l.drumGateEvery = .hit; l.drumGateLen = 8; l.drumGateDirection = .forward }) { $0.gateGrid = [1, 2, 1, 4, 1, 1, 3, 1] }
        let v = Self.lane(d, 0), hits = euclideousCCPartHits(v, second: false, ticks: 0...15)
        let cfg = EmitterCCCfg(EmitterCC(on: true, high: 118, low: 12, hold: 100, driverLane: 1, walkValue: .gate))
        XCTAssertEqual(hits.map { cfg.value(kind: .gate, $0.input(.gate), span: .full) }, [12, 47, 12, 118, 12, 12, 83, 12, 12, 47, 12])
        // HOLD 100: each value stands until the next hit
        let ev = emitterCCPartEvents(cfg: cfg, kind: .gate, hits: hits, lane: 0, span: .full)
        for (i, h) in hits.enumerated() { XCTAssertEqual(emitterCCPartOutput(cfg: cfg, kind: .gate, events: ev, at: h.beat + h.gap * 0.99)?.value, ev[i].value) }
    }

    // MARK: tests 5 and 6 — a part's own walk, and the level is the note's

    /// Each part's velocity walk has its own direction, EVERY, LEN, STRIDE and SHIFT, and so has its gate walk; MIN / MAX and the ABS pair are set so that the four rows give four different velocities and lengths.
    private static func walksDoc(drum: Bool) -> PluginState {
        O.doc(drum: drum, { l, i in
            l.steps = [8, 16, 7, 12][i]; l.pulses = [5, 9, 4, 7][i]; l.velocityAbsolute = 127; l.notesVelocity = 127
            let dirs: [RiffDir] = [.forward, .reverse, .pingpong, .forward], every: [EuclideousDrumRiffEvery] = [.hit, .step, .s8, .hit]
            if drum {
                l.swapOn = true; l.swapMode = .layer; l.swapOf = 3; l.swapHits = 2
                l.riffDir = dirs[i]; l.drumRiffEvery = every[i]; l.riffLength = [8, 5, 7, 3][i]; l.riffStride = [1, 3, 2, 1][i]; l.riffRotate = i
                l.kitRiffDirection = dirs[(i + 1) % 4]; l.kitRiffEvery = every[(i + 2) % 4]; l.kitRiffLen = [6, 8, 4, 7][i]; l.kitRiffStride = [3, 1, 1, 2][i]; l.kitRiffShift = (i + 2) % 8
                l.drumVelLevel = 20; l.drumVelAccent = 110; l.kitVelLevel = 30; l.kitVelAccent = 120; l.kitRiffFlip = i % 2 == 1
                l.drumGateDirection = dirs[(i + 2) % 4]; l.drumGateEvery = every[(i + 1) % 4]; l.drumGateLen = [5, 8, 6, 8][i]; l.drumGateStride = [1, 1, 3, 1][i]; l.drumGateShift = i; l.drumGateFlip = i % 2 == 0
                l.kitGateDirection = dirs[(i + 3) % 4]; l.kitGateEvery = every[(i + 3) % 4]; l.kitGateLen = [8, 7, 8, 4][i]; l.kitGateStride = [2, 1, 1, 3][i]; l.kitGateShift = 7 - i
                l.drumGateMode = .abs; l.drumGateShortMs = 20; l.drumGateLongMs = 80; l.kitGateMode = .abs; l.kitGateShortMs = 20; l.kitGateLongMs = 80
            } else {
                l.riffVelDirection = dirs[i]; l.riffVelEvery = every[i]; l.riffVelLen = [8, 5, 7, 3][i]; l.riffVelStride = [1, 3, 2, 1][i]; l.riffVelShift = i
                l.stackVelDirection = dirs[(i + 1) % 4]; l.stackVelEvery = every[(i + 2) % 4]; l.stackVelLen = [6, 8, 4, 7][i]; l.stackVelStride = [3, 1, 1, 2][i]; l.stackVelShift = (i + 2) % 8
                l.riffVelLevel = 20; l.riffVelAccent = 110; l.stackVelLevel = 30; l.stackVelAccent = 120; l.stackVelFlip = i % 2 == 1
                l.riffGateDirection = dirs[(i + 2) % 4]; l.riffGateEvery = every[(i + 1) % 4]; l.riffGateLen = [5, 8, 6, 8][i]; l.riffGateStride = [1, 1, 3, 1][i]; l.riffGateShift = i; l.riffGateFlip = i % 2 == 0
                l.stackGateDirection = dirs[(i + 3) % 4]; l.stackGateEvery = every[(i + 3) % 4]; l.stackGateLen = [8, 7, 8, 4][i]; l.stackGateStride = [2, 1, 1, 3][i]; l.stackGateShift = 7 - i
                l.riffGateMode = .abs; l.riffGateShortMs = 20; l.riffGateLongMs = 80; l.stackGateMode = .abs; l.stackGateShortMs = 20; l.stackGateLongMs = 80
                l.notesGaps = i == 2; l.octave = 2; l.notesRing = nil
            }
            // each part alone on an output of its own, so that a note names its part
            l.riffOutMask = i < 2 ? UInt8(1) << UInt8(i * 2) : 0; l.notesOutMask = i < 2 ? UInt8(2) << UInt8(i * 2) : 0
        }) { $0.velocityLevels = [1, 4, 2, 3, 4, 1, 3, 2]; $0.gateGrid = [2, 1, 4, 3, 1, 4, 2, 3]; $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 3, 5, 2, 4, 6, 8, 7]) }
    }
    /// For every note a part sends, the level the pure functions give the hit is the row that set the note's velocity, and the row that set its length.
    private func assertTheLevelIsTheNotes(drum: Bool, bars: Int) {
        let d = Self.walksDoc(drum: drum), e = A.render([(d, Double(bars) * 4)], frames: 256)
        for i in 0..<2 {
            for second in [false, true] {
                let v = Self.lane(d, i), hits = euclideousCCPartHits(v, second: second, ticks: Self.ticks(v, bars: bars))
                let notes = Self.notes(e, cable: UInt8(1 + i * 2 + (second ? 1 : 0)))
                let walk = second ? euclideousVelocityLaneWalks(v.line).second : euclideousVelocityLaneWalks(v.line).first
                let part = "\(drum ? "drum" : "melodic") lane \(i + 1) \(euclideousCCPartName(second: second, drum: drum))"
                var seen = Set<Int>(), seenGate = Set<Int>(), checked = 0
                for n in notes {
                    guard let h = hits.first(where: { Self.near(Self.sample($0.beat + $0.shift), n.t) }) else { XCTFail("\(part): a note at \(n.t) with no hit"); continue }
                    // velocity: MIN + (row − 1)(MAX − MIN) ÷ 3 for the row after FLIP (`euclideousDrumVelocity` with the walk's own FLIP taken out)
                    XCTAssertEqual(n.vel, euclideousDrumVelocity(rank: h.velLevel, level: walk.level, accent: walk.accent, flip: false), "\(part) at beat \(h.beat): the note's velocity is not the level's")
                    // length: ABS 20…80 ms, a row each 20 ms (960 samples)
                    if n.len > 0 { XCTAssertEqual(Int((Double(n.len) / 960).rounded()), h.gateLevel, "\(part) at beat \(h.beat): the note's length (\(n.len) samples) is not the level's") }
                    seen.insert(h.velLevel); seenGate.insert(h.gateLevel); checked += 1
                }
                XCTAssertGreaterThan(checked, bars * 2, part); XCTAssertGreaterThanOrEqual(seen.count, 2, "\(part): the velocity walk doesn't move"); XCTAssertGreaterThanOrEqual(seenGate.count, 2, "\(part): the gate walk doesn't move")
            }
        }
    }
    func testEachPartFollowsItsOwnWalksOverEightBars() { assertTheLevelIsTheNotes(drum: false, bars: 8); assertTheLevelIsTheNotes(drum: true, bars: 8) }
    func testTheLevelIsTheNotesOverThirtyTwoBars() { assertTheLevelIsTheNotes(drum: false, bars: 32); assertTheLevelIsTheNotes(drum: true, bars: 32) }
    func testAPartsWalksAreItsOwn() {
        // the same lane's two parts read different columns on the same hit: the walks' settings differ
        for drum in [false, true] {
            let d = Self.walksDoc(drum: drum), v = Self.lane(d, 0)
            let a = euclideousCCPartHits(v, second: false, ticks: Self.ticks(v, bars: 8)), b = euclideousCCPartHits(v, second: true, ticks: Self.ticks(v, bars: 8))
            let both = a.compactMap { h in b.first { $0.tick == h.tick }.map { (h, $0) } }
            XCTAssertGreaterThan(both.count, 8); XCTAssertTrue(both.contains { $0.0.velLevel != $0.1.velLevel }); XCTAssertTrue(both.contains { $0.0.gateLevel != $0.1.gateLevel })
        }
    }
    func testWhatThreePointThreeListsChangesNoLevel() {
        let d = Self.walksDoc(drum: true)
        var e = d; var lines = e.euclideousLinesResolved
        for i in lines.indices { lines[i].drumVelLevel = 90; lines[i].drumVelAccent = 91; lines[i].kitVelLevel = 1; lines[i].kitVelAccent = 127; lines[i].drumGateShortMs = 5; lines[i].drumGateLongMs = 900; lines[i].kitGateMode = .rel; lines[i].kitGateShortPct = 0
            lines[i].drumVelOff = true; lines[i].velocityAbsolute = 40; lines[i].notesVelocity = 55; lines[i].kitTrim = [Int8](repeating: -20, count: 8) }
        e.euclideousLines = lines
        for i in 0..<4 { for second in [false, true] {
            let a = euclideousCCPartHits(Self.lane(d, i), second: second, ticks: 0...127), b = euclideousCCPartHits(Self.lane(e, i), second: second, ticks: 0...127)
            XCTAssertEqual(a.map { [$0.velLevel, $0.gateLevel] }, b.map { [$0.velLevel, $0.gateLevel] }); XCTAssertEqual(a.map { $0.tick }, b.map { $0.tick })
        } }
    }

    // MARK: test 7 — KIT hits

    func testTheKitsHitsAreWhereItsNoteIsDue() {
        func doc(_ edit: @escaping (inout EuclidLine) -> Void) -> PluginState {
            O.doc(drum: true, { l, i in l.steps = 16; l.pulses = [7, 5, 0, 0][i]; l.swapOn = true; l.swapOf = 5; l.swapHits = 2; l.riffOutMask = i == 0 ? 0b0001 : 0; l.notesOutMask = i == 0 ? 0b0010 : 0; if i == 0 { edit(&l) } })
        }
        for mode in [EuclideousSwapMode.swap, .layer] {
            let m = mode == .swap ? "swap" : "layer"
            assertHitsAreTheNotes(doc { $0.swapMode = mode }, lane: 0, second: true, cable: 2, "\(m) hits 2 of 5")
            assertHitsAreTheNotes(doc { $0.swapMode = mode; $0.swapOffset = 1 }, lane: 0, second: true, cable: 2, "\(m) offset 1")
            assertHitsAreTheNotes(doc { $0.swapMode = mode; $0.swapDelay = 3 }, lane: 0, second: true, cable: 2, "\(m) delay 3")
            assertHitsAreTheNotes(doc { $0.swapMode = mode; $0.swapOffset = 1; $0.swapDelay = 3 }, lane: 0, second: true, cable: 2, "\(m) offset 1 delay 3")
            for (n, inner, outer) in [("inner", true, false), ("outer", false, true), ("both", true, true)] {
                assertHitsAreTheNotes(doc { $0.swapMode = mode; $0.swapCount = .misses; $0.swapMissInner = inner; $0.swapMissOuter = outer; $0.swapOffset = 1 }, lane: 0, second: true, cable: 2, "\(m) misses \(n)")
            }
            for (n, f, mid, last) in [("first", true, false, false), ("mid", false, true, false), ("last", false, false, true), ("first-last", true, false, true)] {
                assertHitsAreTheNotes(doc { $0.swapMode = mode; $0.swapCount = .passes; $0.swapPassFirst = f; $0.swapPassMid = mid; $0.swapPassLast = last; $0.swapDelay = n == "mid" ? 3 : 0 }, lane: 0, second: true, cable: 2, bars: 16, "\(m) passes \(n)")
            }
            // the DRUM part beside it is the lane's own hits, whatever the kit takes
            let d = doc { $0.swapMode = mode; $0.swapOffset = 1 }, v = Self.lane(d, 0)
            XCTAssertEqual(euclideousCCPartHits(v, second: false, ticks: 0...63).map { $0.tick }, (0...63).filter { v.phase(Int64($0)).rawIsHit }.map { Int64($0) }, "2.1: DRUM is the lane's hits, swapped ones too")
        }
        // SWAP | LAYER off: the kit has no hits, and plays nothing
        let off = doc { $0.swapOn = false }
        XCTAssertTrue(euclideousCCPartHits(Self.lane(off, 0), second: true, ticks: 0...255).isEmpty)
        XCTAssertTrue(Self.notes(A.render([(off, 32)], frames: 256), cable: 2).isEmpty)
        // …and so has a kit with no lit drum
        var dark = Self.lane(doc { $0.swapMode = .layer }, 0); dark.kitLit = false
        XCTAssertTrue(euclideousCCPartHits(dark, second: true, ticks: 0...255).isEmpty)
    }

    // MARK: test 8 — STACK hits

    func testTheStacksHitsAreItsOwnSteps() {
        func doc(when: UInt8, gap: Bool, first: Bool) -> PluginState {
            O.doc(drum: false, { l, i in l.steps = 16; l.pulses = [7, 5, 0, 0][i]; l.riffOutMask = i == 0 ? 0b0001 : 0; l.notesOutMask = i == 0 ? 0b0010 : 0; l.octave = 2
                if i == 0 { l.notesWhen = when; l.notesGaps = gap; l.notesFirst = first } }) { $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 0, 5, 3, 0, 8, 2, 0]) }
        }
        for first in [false, true] {
            // (GAP alone is no stored state: a WHEN of neither NOTE nor REST reads as both, `notesWhenResolved`. So "gap" here is all three.)
            for (n, when, gap) in [("note", UInt8(0b01), false), ("rest", 0b10, false), ("gap", 0b00, true), ("note-rest", 0b11, false), ("note-gap", 0b01, true), ("rest-gap", 0b10, true), ("all", 0b11, true)] {
                let d = doc(when: when, gap: gap, first: first), name = "\(n)\(first ? " first" : "")"
                assertHitsAreTheNotes(d, lane: 0, second: true, cable: 2, bars: first ? 16 : 8, name)
                // the RIFF part of the same lane is the lane's hits whatever the stack does
                let v = Self.lane(d, 0)
                XCTAssertEqual(euclideousCCPartHits(v, second: false, ticks: 0...63).map { $0.tick }, (0...63).filter { v.phase(Int64($0)).rawIsHit }.map { Int64($0) }, name)
            }
        }
        // a gap stack's hits are the steps the lane doesn't hit as well: with REST and GAP, every step but a hit on a riff note
        let v = Self.lane(doc(when: 0b10, gap: true, first: false), 0), hits = euclideousCCPartHits(v, second: true, ticks: 0...63)
        XCTAssertTrue(hits.contains { !$0.isLaneHit }); XCTAssertTrue(hits.contains { $0.isLaneHit })
        XCTAssertEqual(hits.filter { !$0.isLaneHit }.count, (0...63).filter { !v.phase(Int64($0)).rawIsHit }.count, "every gap step")
        XCTAssertEqual(doc(when: 0, gap: true, first: false).euclideousLinesResolved[0].notesWhenResolved, 0b11)
    }

    // MARK: test 9 — STACK as a value

    func testStackAsAValue() {
        let cfg = EmitterCCCfg(EmitterCC(on: true, valueMode: .riff, high: 116, low: 30, driverLane: 1, part: .second))
        XCTAssertEqual([3, 5, 8].map { cfg.value(kind: .riff, EmitterCCPartIn(rank: $0), span: .full) }, [55, 79, 116])
        XCTAssertNil(cfg.value(kind: .riff, EmitterCCPartIn(rank: 0), span: .full), "a stack that strikes nothing brings no new value")
        // a chord of ranks 3 and 8: the highest rank it strikes
        var l = G.melodic(); l.notesLitOrder = [2, 7]; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)]
        let top = euclideousCCStackTopRank(line: l, lane: 0, ordinal: 0)
        XCTAssertEqual(top, 8); XCTAssertEqual(cfg.value(kind: .riff, EmitterCCPartIn(rank: top), span: .full), 116)
        var one = G.melodic(); one.notesLitOrder = [4]
        XCTAssertEqual((0..<6).map { euclideousCCStackTopRank(line: one, lane: 0, ordinal: Int64($0)) }, [5, 5, 5, 5, 5, 5])
        var none = G.melodic(); none.notesLitOrder = []
        XCTAssertEqual(euclideousCCStackTopRank(line: none, lane: 0, ordinal: 3), 0)
        // …and on the lane: the hits of a stack with ranks 3 and 8 lit all carry 8
        let d = O.doc(drum: false, { l, i in if i == 0 { l.notesLitOrder = [2, 7]; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)] } })
        let hits = euclideousCCPartHits(Self.lane(d, 0), second: true, ticks: 0...31)
        XCTAssertFalse(hits.isEmpty); XCTAssertTrue(hits.allSatisfy { $0.rank == 8 })
    }

    // MARK: test 10 — the one-pass limit

    func testAKitThatPlaysOnePassInFourClosesItsValueWithinThePass() {
        // 16 steps of 1/16: a pass is a bar. The kit takes the first hit of one pass in four.
        let d = O.doc(drum: true, { l, i in l.steps = 16; l.pulses = i == 0 ? 4 : 0; l.rotate = 0; l.swapOn = true; l.swapMode = .layer; l.swapCount = .passes; l.swapOf = 4; l.swapHits = 1; l.swapOffset = 0
            l.swapPassFirst = true; l.swapPassMid = false; l.swapPassLast = false })
        let v = Self.lane(d, 0), hits = euclideousCCPartHits(v, second: true, ticks: 0...(16 * 12 - 1))
        XCTAssertEqual(hits.map { $0.tick }, [0, 64, 128], "the kit's first hit of every fourth pass")
        XCTAssertEqual(hits.map { $0.gap }, [4, 4, 4], "§2.5: its own next hit is four passes off: one pass of the lane is shorter")
        var cc = EmitterCC(on: true, valueMode: .hits, high: 112, low: 10, hold: 25, ramp: 50, curve: .lin, driverLane: 1, part: .second)
        func out(_ beat: Double) -> Int? {
            let cfg = EmitterCCCfg(cc), kind = euclideousCCValueKind(mode: cfg.valueMode, walk: cfg.walkValue, second: cfg.second, drum: true)
            return emitterCCPartOutput(cfg: cfg, kind: kind, events: emitterCCPartEvents(cfg: cfg, kind: kind, hits: hits, lane: 0, span: .full), at: beat)?.value
        }
        for step in 0..<4 { XCTAssertEqual(out(Double(step) * 0.25), 112, "held for 4 steps") }
        XCTAssertEqual(out(2.0), 61, "half way down the ramp"); XCTAssertEqual(out(3.0), 10, "at 10 after 12 steps")
        for bar in 1..<4 { XCTAssertEqual(out(Double(bar) * 4 + 1), 10, "and it stays there until the kit plays again") }
        XCTAssertEqual(out(16), 112, "the kit plays again"); XCTAssertEqual(out(16.9), 112); XCTAssertEqual(out(19.5), 10)
        cc.hold = 100
        for beat in stride(from: 0.0, to: 16, by: 0.5) { XCTAssertEqual(out(beat), 112, "HOLD 100 holds until the part's next hit, however far off") }
        // TO NEXT with a next hit more than a pass away: the ramp is finished within the pass and waits there (§3.5)
        cc.hold = 25; cc.to = .next; cc.valueMode = .pingPong
        XCTAssertEqual(out(0), 10); XCTAssertEqual(out(3), 112, "arrived at the next hit's value within the pass"); XCTAssertEqual(out(15.9), 112); XCTAssertEqual(out(16), 112)
        // the first part's time is the lane's next hit, as built
        XCTAssertEqual(euclideousCCPartHits(v, second: false, ticks: 0...15).map { $0.gap }, [1, 1, 1, 1])
        XCTAssertEqual(euclideousCCPartGap(second: false, gap: 9, passBeats: 4), 9); XCTAssertEqual(euclideousCCPartGap(second: true, gap: 9, passBeats: 4), 4); XCTAssertEqual(euclideousCCPartGap(second: true, gap: 1.5, passBeats: 4), 1.5)
    }

    // MARK: the counts PING and CLIMB read (§2.6)

    func testPingAndClimbCountThePartsOwnHits() {
        // the kit takes 2 lane hits in 5: its count goes up by one on each of ITS hits, and its hits in a pass are its own
        let d = O.doc(drum: true, { l, i in l.steps = 16; l.pulses = i == 0 ? 10 : 0; l.swapOn = true; l.swapMode = .layer; l.swapOf = 5; l.swapHits = 2 })
        let v = Self.lane(d, 0), kit = euclideousCCPartHits(v, second: true, ticks: 0...63), drum = euclideousCCPartHits(v, second: false, ticks: 0...63)
        XCTAssertEqual(kit.map { $0.ordinal }, (0..<kit.count).map { Int64($0) }); XCTAssertEqual(kit.count, 16)
        XCTAssertEqual(drum.map { $0.ordinal }, (0..<drum.count).map { Int64($0) }); XCTAssertEqual(Set(drum.map { $0.passHits }), [10]); XCTAssertEqual(Set(kit.map { $0.passHits }), [4])
        let cfg = EmitterCCCfg(EmitterCC(on: true, valueMode: .pingPong, high: 100, low: 20, driverLane: 1, part: .second))
        XCTAssertEqual(kit.prefix(4).map { cfg.value(kind: .ping, $0.input(.ping), span: .full) }, [20, 100, 20, 100])
        let climb = EmitterCCCfg(EmitterCC(on: true, valueMode: .climb, high: 100, low: 10, passes: 1, driverLane: 1, part: .second))
        XCTAssertEqual(kit.prefix(5).map { climb.value(kind: .climb, $0.input(.climb), span: .full) }, [10, 40, 70, 100, 10], "LOW on the kit's first hit of the pass, HIGH on its last")
        // a stack on NOTE steps only counts the steps it keeps
        let m = O.doc(drum: false, { l, i in l.steps = 8; l.pulses = i == 0 ? 8 : 0; if i == 0 { l.notesWhen = 0b01 } }) { $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 0, 5, 3, 0, 8, 2, 0]) }
        let stack = euclideousCCPartHits(Self.lane(m, 0), second: true, ticks: 0...31)
        XCTAssertEqual(stack.map { $0.tick }.prefix(5), [0, 2, 3, 5, 6]); XCTAssertEqual(stack.map { $0.ordinal }, (0..<stack.count).map { Int64($0) }); XCTAssertEqual(Set(stack.map { $0.passHits }), [5])
    }
}
