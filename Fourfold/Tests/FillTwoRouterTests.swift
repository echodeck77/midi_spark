//  FillTwoRouterTests.swift — FILL TWO (ferry, Paul 2026-12-19) §2 through the real Router. An 8-step 1/8 lane that hits every step plays 8 notes a bar;
//  fill 1 here is ×2 (16 a bar) and fill 2 is ×4 (32 a bar), both a whole bar long, so a bar's note count names the fill that played it.

import XCTest

final class FillTwoRouterTests: XCTestCase {
    private final class Rec: MIDIEmitter {
        struct Ev { let sample: Int64; let cable: UInt8; let note: UInt8 }
        var ons: [Ev] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { if b0 & 0xF0 == 0x90 && b2 > 0 { ons.append(Ev(sample: sampleTime, cable: cable, note: b1)) } }
        /// Note-ons per bar on `cable` (120 BPM at 48 kHz: a beat is 24,000 samples).
        func perBar(_ cable: UInt8 = 1) -> [Int: Int] { Dictionary(grouping: ons.filter { $0.cable == cable }, by: { Int((Double($0.sample) / 24_000 + 1e-3) / 4) }).mapValues { $0.count } }
        func beats(_ cable: UInt8 = 1) -> [Double] { ons.filter { $0.cable == cable }.map { ((Double($0.sample) / 24_000) * 1000).rounded() / 1000 }.sorted() }
        func notes(_ cable: UInt8, bar: Int) -> [Int] { ons.filter { $0.cable == cable && Int((Double($0.sample) / 24_000 + 1e-3) / 4) == bar }.sorted { $0.sample < $1.sample }.map { Int($0.note) } }
    }
    /// The melodic lane: every step a hit, one held note. `one` / `two`: the bars (0-based, inside the loop) lit in each row; nil `two` ⇒ no second fill at all.
    private func lane(loop: Int = 8, one: [Int], two: [Int]?, pulses: Int = 8, flipHits: Bool = false) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: pulses, steps: 8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.rate = .r1_8; l.gate = 0.5; l.velocityAbsolute = 90; l.litNotes = 0; l.notesOn = false; l.patternMiss = flipHits
        l.fillOn = true; l.fillLoop = UInt8(loop); l.fillSpeed = 3; l.fillLength = 0; l.fillHits = .keep   // fill 1: ×2, BAR
        l.fillBars = (0..<16).map { one.contains($0) }
        if let two = two { l.fillCreate2(); l.fill2!.fillSpeed = 4; l.fill2!.fillBars = (0..<16).map { two.contains($0) } }   // fill 2: ×4, BAR
        return l
    }
    private func state(_ l: EuclidLine, cables: Set<Bus> = [.a]) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 1, 1, 1, 1, 1, 1, 1])
        c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8; sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: cables)
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi; st.euclideousSameNoteGuard = false
        return st
    }
    /// Plays `phases` back to back — each (lane, until beat), from `from` beats — then stops. A phase change is a new snapshot mid-play, as an edit is.
    private func run(_ phases: [(EuclidLine, Double)], from: Double = 0, cables: Set<Bus> = [.a], frames: UInt32 = 512) -> Rec {
        let router = Router(); var diag = KernelDiag(); let e = Rec(); let np = NotePool(); np.noteOn(60, velocity: 100, channel: 0)
        var ts = from * 24_000
        func beatNow() -> Double { ts / 24_000 }
        var last: SnapshotBox? = nil
        for (l, until) in phases {
            let box = SnapshotBuilder.build(from: state(l, cables: cables)); last = box
            while beatNow() < until {
                router.process(box: box, pool: np, playing: true, beatPos: beatNow(), tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
                ts += Double(frames)
            }
        }
        if let box = last { router.process(box: box, pool: np, playing: false, beatPos: beatNow(), tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: frames, out: e, diag: &diag) }
        return e
    }

    // test 1 — a lane with no second fill, and one whose second fill has no bar lit, play exactly what the lane always played
    func testNoSecondFillAndAnEmptySecondFillSoundTheSame() {
        let plain = run([(lane(one: [3, 7], two: nil), 64)]), empty = run([(lane(one: [3, 7], two: []), 64)])
        XCTAssertEqual(plain.ons.map { [$0.sample, Int64($0.cable), Int64($0.note)] }, empty.ons.map { [$0.sample, Int64($0.cable), Int64($0.note)] })
        let bars = plain.perBar()
        for b in 0..<16 { XCTAssertEqual(bars[b], b % 8 == 3 || b % 8 == 7 ? 16 : 8, "bar \(b)") }
    }

    // tests 3 and 4 — one row lit plays that fill every cycle; both lit alternate, fill 1 first
    func testOneRowEveryCycleAndBothRowsAlternating() {
        for loop in [4, 8, 16] {
            let last = loop - 1, mid = loop / 2 - 1, solo2 = 0
            let bars = run([(lane(loop: loop, one: [mid, last], two: [solo2, last]), Double(4 * loop) * 4)]).perBar()
            for c in 0..<4 {
                XCTAssertEqual(bars[c * loop + mid], 16, "loop \(loop) cycle \(c): the bar lit in row 1 only plays fill 1")
                XCTAssertEqual(bars[c * loop + solo2], 32, "loop \(loop) cycle \(c): the bar lit in row 2 only plays fill 2")
                XCTAssertEqual(bars[c * loop + last], c % 2 == 0 ? 16 : 32, "loop \(loop) cycle \(c): the shared bar — fill 1 on even cycles, fill 2 on odd")
                for i in 0..<loop where i != mid && i != last && i != solo2 { XCTAssertEqual(bars[c * loop + i], 8, "loop \(loop) cycle \(c) bar \(i + 1): no fill") }
            }
        }
    }

    // test 5 — starting at any host bar gives the fill §2.2 names for that position
    func testStartingAnywhereGivesThePositionsFill() {
        let l = lane(one: [7], two: [7])
        let whole = run([(l, 164)]).perBar()   // 41 bars: past the last bar any start below reaches
        for start in [7, 15, 23, 31, 12, 20] {
            let bars = run([(l, Double(start + 9) * 4)], from: Double(start) * 4).perBar()
            for b in start..<(start + 9) { XCTAssertEqual(bars[b], whole[b], "started at bar \(start): bar \(b)") }
        }
        XCTAssertEqual(whole[15], 32); XCTAssertEqual(whole[23], 16)
    }

    // test 6 — CHANCE: fill 1 at 25 %, fill 2 at 100 %, one bar
    func testChanceFollowsTheOwnersDrawAndASkipIsNoFill() {
        var l = lane(one: [0], two: [0]); l.fillChance = 25
        let bars = run([(l, 24 * 8 * 4)]).perBar()
        var skips = 0
        for c in 0..<24 {
            if c % 2 == 1 { XCTAssertEqual(bars[c * 8], 32, "cycle \(c): an odd cycle always plays fill 2"); continue }
            let draw = euclideousFillChancePlays(lane: 0, bar: c * 8, chance: 25)
            XCTAssertEqual(bars[c * 8], draw ? 16 : 8, "cycle \(c): fill 1's draw — and a skip plays as no fill, never fill 2")
            if !draw { skips += 1 }
        }
        XCTAssertGreaterThan(skips, 3)
    }

    // test 7 — LAND follows the fill that played (a 1-of-8 lane flipped: the downbeat is a rest, so only LAND puts a note there)
    func testLandFollowsTheFillThatPlayed() {
        var l = lane(one: [7], two: [7], pulses: 1, flipHits: true); l.fillLand = false; l.fill2!.fillLand = true
        let beats = run([(l, 34 * 4)]).beats()
        func downbeat(_ bar: Int) -> Bool { beats.contains { abs($0 - Double(bar) * 4) < 1e-3 } }
        XCTAssertFalse(downbeat(8), "after cycle 0 (fill 1, LAND off) the downbeat rests")
        XCTAssertTrue(downbeat(16), "after cycle 1 (fill 2, LAND on) it lands")
        XCTAssertFalse(downbeat(24)); XCTAssertTrue(downbeat(32))
        XCTAssertFalse(downbeat(4), "no LAND after a bar that did not fill")
    }

    // test 8 — the timing of edits
    func testACellLitInTheOtherRowMidRegionWaitsForTheNextRegion() {
        // bar 15 (an odd cycle) is lit in row 1 only; half-way through it row 2's cell is lit too
        let bars = run([(lane(one: [7], two: []), 62), (lane(one: [7], two: [7]), 128)]).perBar()
        XCTAssertEqual(bars[15], 16, "fill 1 keeps the bar it is sounding — no swap to ×4 mid-region")
        XCTAssertEqual(bars[23], 16, "cycle 2 is even: fill 1"); XCTAssertEqual(bars[31], 32, "the next odd cycle's region is fill 2's")
        // …and unlighting the other row's cell mid-region changes nothing
        let other = run([(lane(one: [7], two: [7]), 62), (lane(one: [], two: [7]), 64)]).perBar()
        XCTAssertEqual(other[15], 32)
    }
    func testUnlightingTheSoundingFillsCellRejoinsAtOnce() {
        // bar 7 (an even cycle) is fill 1's; half-way through, row 1's cell goes out while row 2's stays lit
        let bars = run([(lane(one: [7], two: [7]), 30), (lane(one: [], two: [7]), 96)]).perBar()
        XCTAssertEqual(bars[7], 8 + 4, "half a bar at ×2, then ×1 — fill 2 does not take the bar over")
        XCTAssertEqual(bars[15], 32); XCTAssertEqual(bars[23], 32, "from the next region the bar is fill 2's alone, every cycle")
    }

    // test 14 — a DRUM lane: lit slots, ORDER and LAND are per fill, over one shared pool (cable 2 = the KIT side)
    func testADrumLanesFillsHaveTheirOwnLitDrumsOrderAndLand() {
        var l = EuclidLine(target: 0, pulses: 3, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.ensureKitWalk()
        l.drumNote = 36; l.drumPool = [60, 61, 62, 63, 64, 65, 66, 67]; l.drumPoolLit = [Bool](repeating: false, count: 8)
        l.notesOn = true; l.swapOn = true; l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        GateEngineTests.pinOldGateDefaults(&l)
        l.fillOn = true; l.fillLoop = 4; l.fillHits = .all; l.fillPool = [50, 48, 45, 41]; l.fillLandNote = 57
        l.fillBars = (0..<16).map { $0 == 1 || $0 == 3 }; l.fillDrumOrder = .run; l.fillPoolLit = [true, true, false, false]; l.fillLand = false
        l.fillCreate2()
        l.fill2!.fillBars = (0..<16).map { $0 == 2 || $0 == 3 }; l.fill2!.fillDrumOrder = .alt; l.fill2!.fillPoolLit = [false, false, true, true]; l.fill2!.fillLand = true
        let e = run([(l, 9 * 4)], cables: [.a, .b, .c, .d])
        XCTAssertEqual(e.notes(2, bar: 1), [50, 50, 50, 50, 48, 48, 48, 48], "fill 1: its two lit slots, RUN")
        XCTAssertEqual(Array(e.notes(2, bar: 2).prefix(8)), [45, 41, 45, 41, 45, 41, 45, 41], "fill 2: its own two lit slots, ALT")
        XCTAssertEqual(e.notes(2, bar: 3), [50, 50, 50, 50, 48, 48, 48, 48], "the shared bar on cycle 0: fill 1")
        XCTAssertEqual(Array(e.notes(2, bar: 7).prefix(8)), [45, 41, 45, 41, 45, 41, 45, 41], "…on cycle 1: fill 2")
        // LAND (the shared LAND note, 57) follows only fill 2's regions: after bars 2 and 7, never after bars 1 and 3
        XCTAssertFalse(e.notes(2, bar: 2).contains(57), "bar 2 follows fill 1's bar: no LAND"); XCTAssertEqual(e.notes(2, bar: 3).first, 50)
        XCTAssertFalse(e.notes(2, bar: 4).contains(57), "bar 4 follows the shared bar played by fill 1: no LAND")
        XCTAssertEqual(e.notes(2, bar: 8).first, 57, "bar 8 follows the shared bar played by fill 2: LAND")
        XCTAssertEqual(e.notes(2, bar: 3).count, 8)
    }
}
