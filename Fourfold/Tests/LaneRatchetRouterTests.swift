//  LaneRatchetRouterTests.swift — DRUM RATCH ON THE LANES (Docs/ferry-drum-ratch-lanes.md) §3: the engine (§7 tests 3, 5, 7 and 9–17). The Router is driven as the audio unit drives it; the events are what leaves.
//  Cables: 0 = ALL, 1…4 = A…D. One step of a 1/16 lane at 120 BPM and 48 kHz is 6,000 samples.

import XCTest

final class LaneRatchetRouterTests: XCTestCase {
    private typealias G = GateModesAsSavedTests
    private typealias O = OutGridAsSavedTests
    private let step: Int64 = 6000

    // MARK: fixtures

    private func ratchet(_ steps: Int = 2, _ hits: Int = 2, _ offset: Int = 0, strikes: Int = 3, _ edit: (inout EmitterRatchet) -> Void = { _ in }) -> EmitterRatchet {
        var r = EmitterRatchet(on: true, steps: steps, hits: hits, offset: offset, chance: 100, strikes: strikes); edit(&r); return r.normalized()
    }
    /// Lane i: a drum on every step of an 8-step pass at 1/16, its own note (36, 38, 42, 46) on output A…D, no kit. `edit` changes it; a lane `edit` leaves alone plays as written.
    private func doc(only: [Int] = [0, 1, 2, 3], _ edit: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, state: (inout PluginState) -> Void = { _ in }) -> PluginState {
        O.doc(drum: true, { l, i in
            l.pulses = 8; l.steps = 8; l.rate = .r1_16; l.swapOn = false; l.riffOutMask = UInt8(1) << UInt8(i); l.notesOutMask = UInt8(1) << UInt8(i); l.drumNote = [36, 38, 42, 46][i]
            if !only.contains(i) { l.enabled = false }
            edit(&l, i)
        }, state)
    }
    private func kit(_ l: inout EuclidLine, layer: Bool = true, of: UInt8 = 1) {
        l.swapOn = true; l.swapMode = layer ? .layer : .swap; l.swapOf = of; l.swapHits = 1; l.drumPool = [50, 50, 50, 50, 50, 50, 50, 50]; l.drumPoolLit = [true, false, false, false, false, false, false, false]; l.notesOn = true
    }
    /// Plays `segments` (document, from beat, to beat) one after another: a segment that doesn't start where the last ended is a locate; `stopBetween` stops the transport for one window between them.
    private func play(_ segments: [(PluginState, Double, Double)], frames: UInt32 = 256, stopBetween: Bool = false) -> G.Rec {
        let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag(); let sr = 48_000.0, tempo = 120.0
        for n: UInt8 in [48, 50, 52, 53] { np.noteOn(n, velocity: 100, channel: 0) }
        var ts = 0.0, last = O.box(segments[0].0)
        for (k, (d, from, to)) in segments.enumerated() {
            last = O.box(d)
            if k > 0, stopBetween { router.process(box: last, pool: np, playing: false, beatPos: from, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag); ts += Double(frames) }
            var beat = from
            while beat < to - 1e-9 {
                router.process(box: last, pool: np, playing: true, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
                ts += Double(frames); beat += Double(frames) * tempo / 60 / sr
            }
        }
        router.process(box: last, pool: np, playing: false, beatPos: segments.last!.2, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }
    private func play(_ d: PluginState, beats: Double = 32, frames: UInt32 = 256) -> G.Rec { play([(d, 0, beats)], frames: frames) }
    private func ons(_ e: G.Rec, note: UInt8, cable: UInt8) -> [Int64] { e.ev.filter { $0.a & 0xF0 == 0x90 && $0.c > 0 && $0.b == note && $0.cable == cable }.map { $0.t } }
    /// Note-ons of `note` on `cable` per step of the lane (a step = `step` samples from 0): the strikes each step's hit had.
    private func perStep(_ e: G.Rec, note: UInt8, cable: UInt8, steps: Int, stepLen: Int64? = nil) -> [Int] {
        var out = [Int](repeating: 0, count: steps)
        for t in ons(e, note: note, cable: cable) { let i = Int((t + 2) / (stepLen ?? step)); if i >= 0 && i < steps { out[i] += 1 } }
        return out
    }
    private func assertNothingLeftSounding(_ e: G.Rec, _ msg: String = "", file: StaticString = #filePath, line: UInt = #line) {
        var open: [UInt32: Int] = [:]
        for m in e.ev {
            let key = UInt32(m.cable) << 16 | UInt32(m.a & 0x0F) << 8 | UInt32(m.b)
            if m.a & 0xF0 == 0x90 && m.c > 0 { open[key, default: 0] += 1 } else if m.a & 0xF0 == 0x80 || (m.a & 0xF0 == 0x90 && m.c == 0) { open[key, default: 0] -= 1 }
        }
        XCTAssertTrue(open.values.allSatisfy { $0 <= 0 }, "left sounding \(msg): \(open.filter { $0.value > 0 })", file: file, line: line)
    }

    // MARK: 3 — counting

    func testTheLastSnareHitOfEveryPassRollsWhateverTheOtherLanesPlay() {
        let last = ratchet(8, 1, 1)   // the pattern's last step (OFFSET 1 as built; see the ferry text's reading 12)
        let a = play(doc({ l, i in if i == 1 { l.drumRatch = last } }))
        XCTAssertEqual(perStep(a, note: 38, cable: 2, steps: 128), (0..<128).map { $0 % 8 == 7 ? 3 : 1 })
        XCTAssertEqual(perStep(a, note: 38, cable: 0, steps: 128), (0..<128).map { $0 % 8 == 7 ? 3 : 1 }, "§3.1: ALL included")
        for n: UInt8 in [36, 42, 46] { XCTAssertEqual(ons(a, note: n, cable: [36: 1, 42: 3, 46: 4][n]!).count, 128, "no other lane is struck") }
        // lane 3's HITS, and everything else the other lanes do, change nothing on lane 2 — even on one shared output
        let b = play(doc({ l, i in if i == 1 { l.drumRatch = last } else { l.pulses = [3, 0, 5, 2][i]; l.steps = [7, 0, 11, 5][i]; l.riffOutMask = 0b0010; l.drumRatch = self.ratchet(3, 2, 0, strikes: 4) } }))
        XCTAssertEqual(ons(b, note: 38, cable: 2), ons(a, note: 38, cable: 2))
        assertNothingLeftSounding(a); assertNothingLeftSounding(b)
    }

    // MARK: 4 and 12 — the drum and the kit each count their own, and keep their own strikes

    func testDrumAndKitOfOneLaneKeepTheirOwnCountsAndStrikes() {
        // LAYER, the kit on every second hit: the drum ×2 on its every third hit, the kit ×4 on its every second
        let d = doc(only: [0], { l, i in self.kit(&l, of: 2); l.drumRatch = self.ratchet(3, 1, 0, strikes: 2); l.kitRatch = self.ratchet(2, 1, 0, strikes: 4) { $0.length = .half; $0.vel = .fade; $0.depth = 60 } })
        let e = play(d, beats: 16)
        XCTAssertEqual(perStep(e, note: 36, cable: 1, steps: 64), (0..<64).map { $0 % 3 == 0 ? 2 : 1 }, "the drum counts every lane hit")
        let kitSteps = perStep(e, note: 50, cable: 1, steps: 64), due = kitSteps.enumerated().filter { $0.element > 0 }.map { $0.offset }
        XCTAssertEqual(due.count, 32, "the kit plays every second hit")
        XCTAssertEqual(due.map { kitSteps[$0] }, (0..<32).map { $0 % 2 == 0 ? 4 : 1 }, "the kit counts only its own hits")
        // the kit's FADE is its own: its strikes fall in velocity, the drum's stay level
        let kitVels = e.ev.filter { $0.a & 0xF0 == 0x90 && $0.c > 0 && $0.b == 50 && $0.cable == 1 }.prefix(4).map { $0.c }
        XCTAssertEqual(kitVels, kitVels.sorted(by: >)); XCTAssertGreaterThan(kitVels.first!, kitVels.last!)
        let drumVels = Set(e.ev.filter { $0.a & 0xF0 == 0x90 && $0.c > 0 && $0.b == 36 && $0.cable == 1 }.map { $0.c }); XCTAssertEqual(drumVels.count, 1)
        // SWAP: the drum's count moves only on the hits it keeps
        let s = play(doc(only: [0], { l, _ in self.kit(&l, layer: false, of: 2); l.drumRatch = self.ratchet(2, 1, 0, strikes: 3) }), beats: 16)
        let kept = perStep(s, note: 36, cable: 1, steps: 64).filter { $0 > 0 }
        XCTAssertEqual(kept.count, 32); XCTAssertEqual(kept, (0..<32).map { $0 % 2 == 0 ? 3 : 1 })
        assertNothingLeftSounding(e); assertNothingLeftSounding(s)
    }

    // MARK: 5 — what is withheld never shifts the pattern

    func testMutesSoloChanceOffAndPlayNeverShiftThePattern() {
        let last = ratchet(8, 1, 1)
        let cases: [(String, (inout EuclidLine) -> Void, (inout PluginState) -> Void)] = [
            ("lane mute cells", { $0.muteCells16 = 0b1010_1100_0101_0011; $0.muteUnit = 0 }, { _ in }),
            ("CHANCE", { $0.drumChance = 50 }, { _ in }),
            ("output mute", { _ in }, { $0.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0b0101_1010_1100_0011, 0xFFFF, 0xFFFF]) }),
            ("OFF", { $0.drumGateMode = .abs; $0.drumGateShortMs = 0; $0.drumGateLongMs = 100 }, { $0.gateGrid = [1, 4, 2, 4, 4, 1, 4, 4] }),
        ]
        for (name, lane, state) in cases {
            let s = perStep(play(doc({ l, i in if i == 1 { l.drumRatch = last; lane(&l) } }, state: state)), note: 38, cable: 2, steps: 128)
            XCTAssertTrue(s.enumerated().allSatisfy { $0.offset % 8 == 7 ? [0, 3].contains($0.element) : [0, 1].contains($0.element) }, "\(name): \(s.prefix(32))")
            XCTAssertGreaterThan(s.filter { $0 == 3 }.count, name == "OFF" ? -1 : 2, name); XCTAssertTrue(s.contains(0) || name == "OFF", "\(name) withholds something")
        }
        // muted or soloed out for a while, then back: the pattern is where it would have been (the snare is silent for beats 5…13)
        var soloed = doc({ l, i in if i == 1 { l.drumRatch = last } }); soloed.euclideousSoloMask = 0b0001
        var off = doc({ l, i in if i == 1 { l.drumRatch = last; l.riffOn = false } }); off.euclideousSoloMask = nil
        let plain = doc({ l, i in if i == 1 { l.drumRatch = last } })
        for (name, away) in [("solo", soloed), ("PLAY off", off)] {
            let s = perStep(play([(plain, 0, 5), (away, 5, 13), (plain, 13, 32)]), note: 38, cable: 2, steps: 128)
            XCTAssertEqual(Array(s[56...]), (56..<128).map { $0 % 8 == 7 ? 3 : 1 }, "\(name): back in place")
            XCTAssertEqual(Array(s[24..<48]), [Int](repeating: 0, count: 24), "\(name): silent while away")
        }
    }

    // MARK: 6 and 7 — FREE, RESTART and the origin

    func testFreeRestartAndTheOrigins() {
        // four hits a pass: the pattern's last step of 8 ⇒ the last hit of every second pass
        let four = play(doc(only: [1], { l, _ in l.pulses = 4; l.drumRatch = self.ratchet(8, 1, 1) }))
        XCTAssertEqual(perStep(four, note: 38, cable: 2, steps: 128).enumerated().filter { $0.element == 3 }.map { $0.offset }, [14, 30, 46, 62, 78, 94, 110, 126])
        // RESTART 1 bar on a 7-step pattern
        let re = play(doc(only: [1], { l, _ in l.drumRatch = self.ratchet(7, 1, 0) { $0.restartBars = 1 } }), beats: 12)
        XCTAssertEqual(perStep(re, note: 38, cable: 2, steps: 48).enumerated().filter { $0.element == 3 }.map { $0.offset }, [0, 7, 14, 16, 23, 30, 32, 39, 46])
        // a RHYTHM restart every bar on a 7-step lane puts the count back, as it does the HIT walks
        let rh = play(doc(only: [1], { l, _ in l.steps = 7; l.pulses = 7; l.restartRhythmBars = [1]; l.drumRatch = self.ratchet(5, 1, 0) }), beats: 12)
        XCTAssertEqual(perStep(rh, note: 38, cable: 2, steps: 48).enumerated().filter { $0.element == 3 }.map { $0.offset }, [0, 5, 10, 15, 16, 21, 26, 31, 32, 37, 42, 47])
        // a locate, a loop and a stop and start put the count at 0: the first hit after each is the pattern's first
        let d = doc(only: [1], { l, _ in l.drumRatch = self.ratchet(8, 1, 0) })
        let located = play([(d, 0, 3.25), (d, 10.75, 14)])                       // to step 43
        XCTAssertEqual(ons(located, note: 38, cable: 2).filter { $0 >= 13 * step + 100 }.prefix(3).count, 3)
        let after = perStepFrom(located, note: 38, cable: 2, from: 13 * step + 256, steps: 13)
        XCTAssertEqual(after, [3, 1, 1, 1, 1, 1, 1, 1, 3, 1, 1, 1, 1], "a locate")
        let stopped = play([(d, 0, 3.25), (d, 3.25, 6.5)], stopBetween: true)
        XCTAssertEqual(perStepFrom(stopped, note: 38, cable: 2, from: 13 * step + 512, steps: 13), [3, 1, 1, 1, 1, 1, 1, 1, 3, 1, 1, 1, 1], "a stop and start")
        // two renders from one start match
        XCTAssertEqual(play(d).hash, play(d).hash); XCTAssertEqual(play([(d, 0, 3.25), (d, 10.75, 14)]).hash, located.hash)
        for e in [four, re, rh, located, stopped] { assertNothingLeftSounding(e) }
    }
    private func perStepFrom(_ e: G.Rec, note: UInt8, cable: UInt8, from: Int64, steps: Int) -> [Int] {
        var out = [Int](repeating: 0, count: steps)
        for t in ons(e, note: note, cable: cable) where t >= from - 4 { let i = Int((t - from + 4) / step); if i < steps { out[i] += 1 } }
        return out
    }

    // MARK: 8 and 9 — replay-exact, and the forecast is what plays

    func testTheForecastEqualsWhatTheEnginePlaysOverThirtyTwoPasses() {
        let r = ratchet(8, 8, 0) { $0.chance = 50; $0.countsBits = 0b101 }
        let d = doc(only: [1, 2], { l, _ in l.drumRatch = r })
        let e = play(d, beats: 64), again = play(d, beats: 64)
        XCTAssertEqual(e.hash, again.hash, "replay-exact")
        let lane = EuclideousDrumDueLane(buf: [Bool](repeating: true, count: 8), n: 8, dir: .fwd, cycleLen: 8, sub: 0.25, chains: .off, legacySpanBeats: 0)
        var counter = LaneRatchetCounter(), seen: [[Int]] = []
        for (ln, note, cable) in [(1, UInt8(38), UInt8(2)), (2, UInt8(42), UInt8(3))] {
            let played = perStep(e, note: note, cable: cable, steps: 256)
            var forecast: [Int] = []
            for pass in 0..<32 {     // one pass at a time, from the counter's place, as the page reads it
                let f = laneRatchetForecast(counter: counter, lane: ln, lane, drum: EmitterRatchetCfg(r), kit: EmitterRatchetCfg(), from: Int64(pass * 8), through: Int64(pass * 8 + 7), beatsPerBar: 4, tempo: 120)
                forecast += f.drum.map { $0 == 0 ? 1 : Int($0) }
                for t in pass * 8..<pass * 8 + 8 { _ = counter.advance(lane: ln, lane, to: Int64(t), restartBars: (0, 0), steps: (8, 8), beatsPerBar: 4) }
            }
            XCTAssertEqual(played, forecast, "lane \(ln + 1)"); XCTAssertEqual(Set(played), [1, 2, 4]); seen.append(played)
        }
        XCTAssertNotEqual(seen[0], seen[1], "two lanes with the same settings roll for themselves")
        assertNothingLeftSounding(e)
    }

    // MARK: 10, 11 and 13 — no drum is moved or cut off by another

    func testAKickAndAHatOnOneStepAndOutput() {
        let e = play(doc(only: [0, 2], { l, i in l.riffOutMask = 0b0001; if i == 2 { l.drumRatch = self.ratchet(strikes: 2) } }), beats: 8)
        XCTAssertEqual(perStep(e, note: 42, cable: 1, steps: 32), [Int](repeating: 2, count: 32)); XCTAssertEqual(perStep(e, note: 36, cable: 1, steps: 32), [Int](repeating: 1, count: 32))
        assertNothingLeftSounding(e)
    }
    func testOnlyThePartsOwnNextHitCutsOffItsStrikes() {
        // the snare hits twice a pass (steps 0 and 4) at LENGTH 3: its three strikes fall on steps 0, 1 and 2 of each hit, with the hat and its own lane's kit sounding on the same output all the while
        let long = ratchet(strikes: 3) { $0.length = .three }
        let e = play(doc(only: [1, 2], { l, i in
            l.riffOutMask = 0b0010; l.notesOutMask = 0b0010
            if i == 1 { l.pulses = 2; l.drumRatch = long; self.kit(&l) ; l.drumPool = [51, 51, 51, 51, 51, 51, 51, 51] }
        }), beats: 8)
        XCTAssertEqual(perStep(e, note: 38, cable: 2, steps: 32), (0..<32).map { $0 % 4 < 3 ? 1 : 0 }, "no strike is lost to the hat or to the lane's own kit")
        XCTAssertEqual(ons(e, note: 42, cable: 2).count, 32)
        // the snare on every step: each hit's own next hit drops the two strikes that had not started
        let dense = play(doc(only: [1, 2], { l, i in l.riffOutMask = 0b0010; if i == 1 { l.drumRatch = long } }), beats: 8)
        XCTAssertEqual(perStep(dense, note: 38, cable: 2, steps: 32), [Int](repeating: 1, count: 32))
        assertNothingLeftSounding(e); assertNothingLeftSounding(dense)
    }
    func testADrumRoutedToTwoOutputsIsStruckOnBoth() {
        let e = play(doc(only: [0], { l, _ in l.riffOutMask = 0b0101; l.drumRatch = self.ratchet(2, 1, 0, strikes: 4) }), beats: 8)
        let want = (0..<32).map { $0 % 2 == 0 ? 4 : 1 }
        XCTAssertEqual(perStep(e, note: 36, cable: 1, steps: 32), want); XCTAssertEqual(perStep(e, note: 36, cable: 3, steps: 32), want)
        XCTAssertEqual(ons(e, note: 36, cable: 2).count, 0); XCTAssertEqual(ons(e, note: 36, cable: 4).count, 0)
        assertNothingLeftSounding(e)
    }

    // MARK: 14 — fills

    /// §3.5 is about a lane's OWN fill. While lane 1 fills a bar, lane 2's ratchet strikes on as it did, whatever the host's buffers. The engine keeps one region, that of the slot in flight, and a lane with no fill lit found lane 1's
    /// there: its ratchet was quiet for the whole bar, from a step to a step that hung on the buffer size.
    func testAnotherLanesFillLeavesALanesRatchetAlone() {
        func d(_ fill: Bool) -> PluginState {
            doc(only: [0, 1], { l, i in
                if i == 1 { l.drumRatch = self.ratchet(2, 1, 0, strikes: 3) }
                if i == 0, fill { l.fillOn = true; l.fillBars = (0..<8).map { $0 == 1 }; l.fillSpeed = 3; l.fillLength = 0; l.fillHits = .all }
            })
        }
        for frames in [64, 256, 1024, 4096] as [UInt32] {
            let plain = play(d(false), frames: frames), beside = play(d(true), frames: frames)
            XCTAssertGreaterThan(ons(beside, note: 36, cable: 1).count, ons(plain, note: 36, cable: 1).count, "lane 1 does fill")
            XCTAssertEqual(ons(beside, note: 38, cable: 2), ons(plain, note: 38, cable: 2), "lane 2, \(frames)-frame windows")
        }
    }
    /// The same cause, older than the lanes' ratchets (in 1.1.0 too): while lane 1 filled, lane 2's steps at OFF sounded, until lane 1's next step outside its fill. They stay silent now, whatever the host's buffers.
    func testAnotherLanesFillLeavesALanesOffStepsSilent() {
        func d(_ fill: Bool) -> PluginState {
            doc(only: [0, 1], { l, i in
                if i == 1 { l.drumGateMode = .abs; l.drumGateShortMs = 0; l.drumGateLongMs = 100 }
                if i == 0, fill { l.fillOn = true; l.fillBars = (0..<8).map { $0 == 1 }; l.fillSpeed = 3; l.fillLength = 0; l.fillHits = .all }
            }, state: { $0.gateGrid = [1, 4, 2, 4, 4, 1, 4, 4] })
        }
        for frames in [64, 256, 1024, 4096] as [UInt32] {
            let plain = play(d(false), frames: frames), beside = play(d(true), frames: frames)
            XCTAssertGreaterThan(ons(beside, note: 36, cable: 1).count, ons(plain, note: 36, cable: 1).count, "lane 1 does fill")
            XCTAssertLessThan(ons(plain, note: 38, cable: 2).count, 128, "OFF withholds some of lane 2's steps")
            XCTAssertEqual(ons(beside, note: 38, cable: 2), ons(plain, note: 38, cable: 2), "lane 2, \(frames)-frame windows")
        }
    }
    func testNoLaneStrikesInsideAFillOrOnLandAndThePatternFallsInPlaceAfterIt() {
        let r = ratchet(8, 1, 1)
        func d(_ fill: Bool, land: Bool = false) -> PluginState {
            doc(only: [1], { l, _ in l.drumRatch = r; if fill { l.fillOn = true; l.fillBars = (0..<8).map { $0 == 1 }; l.fillSpeed = 3; l.fillLength = 0; l.fillLand = land; l.fillHits = .all } })
        }
        let plain = play(d(false)), filled = play(d(true)), landed = play(d(true, land: true))
        // bar 2 (beats 4…8) is the region, at ×2: 32 slots, one strike each
        let region = ons(filled, note: 38, cable: 2).filter { $0 >= 16 * step - 4 && $0 < 32 * step - 4 }
        XCTAssertEqual(region.count, 32, "one strike a slot: no lane ratchet inside the region")
        // after it the pattern is where it is with FILL off
        // (to the nearest 1/48 of a step: a FILL lane's steps are timed from the fill's origin, and land a sample to either side of a plain lane's)
        func tail(_ e: G.Rec, from: Int64) -> [Int64] { ons(e, note: 38, cable: 2).filter { $0 >= from }.map { ($0 + 62) / 125 } }
        XCTAssertEqual(tail(filled, from: 32 * step + 8), tail(plain, from: 32 * step + 8)); XCTAssertEqual(tail(landed, from: 33 * step - 8), tail(plain, from: 33 * step - 8))
        XCTAssertEqual(Array(tail(filled, from: 0).prefix(18)), Array(tail(plain, from: 0).prefix(18)), "and before it")
        for e in [plain, filled, landed] { assertNothingLeftSounding(e) }
    }

    // MARK: 15 — an output's ratchet and a lane's together

    func testTheOutputsStrikesWinOnItsOutputAndTheLanesPlayElsewhere() {
        var set = EmitterRatchetSet(); set[0] = ratchet(2, 1, 0, strikes: 4)   // output A strikes every second hit four times
        let e = play(doc(only: [0], { l, _ in l.riffOutMask = 0b0101; l.drumRatch = self.ratchet(strikes: 2) }, state: { $0.euclideousEmitterRatchets = set }), beats: 8)
        XCTAssertEqual(perStep(e, note: 36, cable: 1, steps: 32), (0..<32).map { $0 % 2 == 0 ? 4 : 2 }, "A: the output's strikes where it strikes, the lane's where it lets the hit pass")
        XCTAssertEqual(perStep(e, note: 36, cable: 3, steps: 32), [Int](repeating: 2, count: 32), "C: the lane's")
        assertNothingLeftSounding(e)
    }

    // MARK: 16 — a lane ratchet strikes as an output's does

    func testStrikeLengthsAndVelocitiesMatchAnOutputRatchetInEveryGateMode() {
        let gates: [(String, (inout EuclidLine) -> Void)] = [
            ("as saved", { $0.drumGateShort = .s32; $0.drumGateLong = .s8 }), ("next", { $0.drumGateShort = .s16; $0.drumGateLong = .next }),
            ("abs", { $0.drumGateMode = .abs; $0.drumGateShortMs = 20; $0.drumGateLongMs = 300 }), ("rel", { $0.drumGateMode = .rel; $0.drumGateShortPct = 25; $0.drumGateLongPct = 150 }),
        ]
        let shapes: [(String, (inout EmitterRatchet) -> Void)] = [
            ("x3", { _ in }), ("x4 half", { $0.strikes = 4; $0.length = .half }), ("auto fade", { $0.length = .auto; $0.vel = .fade; $0.depth = 40 }), ("two rush swell", { $0.length = .two; $0.bend = 60; $0.vel = .swell; $0.depth = 80 }),
            ("four drag", { $0.length = .four; $0.bend = -50; $0.strikes = 4 }), ("per hit", { $0.steps = 4; $0.hits = 3; $0.perHit = true; $0.hitCountBits = 0b11_10_01 }), ("restart", { $0.steps = 7; $0.hits = 2; $0.restartBars = 1 }),
        ]
        for (gn, gate) in gates { for (sn, shape) in shapes {
            let r = ratchet(3, 2, 0, shape)
            func d(lane: Bool) -> PluginState {
                var set = EmitterRatchetSet(); set[1] = r
                // (a LENGTH of 4 steps on a lane whose hits are 8 apart: no strike is cut. Where one is, the lane's cut is exact and the output's is to the window: see `testOnlyThePartsOwnNextHitCutsOffItsStrikes`)
                return doc(only: [1], { l, _ in l.pulses = r.lengthResolved == .four ? 1 : 5; gate(&l); if lane { l.drumRatch = r } }, state: { $0.gateGrid = [1, 4, 2, 3, 4, 1, 4, 2]; if !lane { $0.euclideousEmitterRatchets = set } })
            }
            for f: UInt32 in [64, 256, 1024] {
                let a = play(d(lane: false), beats: 16, frames: f), b = play(d(lane: true), beats: 16, frames: f)
                XCTAssertEqual(b.ev.count, a.ev.count, "\(gn), \(sn), \(f) frames"); XCTAssertEqual(b.hash, a.hash, "\(gn), \(sn), \(f) frames")
                XCTAssertGreaterThan(ons(a, note: 38, cable: 2).count, r.lengthResolved == .four ? 12 : 50)
            }
        } }
    }

    // MARK: 3.8 — every lane ratchet off is main

    func testALaneRatchetThatIsOffChangesNothing() {
        let off = EmitterRatchet(on: false, steps: 2, hits: 2, offset: 0, chance: 100, strikes: 4)
        for (n, d) in DrumRatchAsSavedTests.fixtures.filter({ $0.0.hasPrefix("all-") || $0.0.hasPrefix("e2-one-l") }) {
            var with = d; for i in 0..<4 { with.euclideousLines?[i].drumRatch = off; with.euclideousLines?[i].kitRatch = off }
            XCTAssertEqual(DrumRatchAsSavedTests.render([(with, 16)], frames: 256).hash, DrumRatchAsSavedTests.render([(d, 16)], frames: 256).hash, n)
        }
        // and a MELODIC session ignores a ratchet that is on (§1.3)
        let mel = O.doc(drum: false); var withOn = mel; for i in 0..<4 { withOn.euclideousLines?[i].drumRatch = ratchet(strikes: 4); withOn.euclideousLines?[i].kitRatch = ratchet(strikes: 4) }
        XCTAssertEqual(DrumRatchAsSavedTests.render([(withOn, 16)], frames: 256).hash, DrumRatchAsSavedTests.render([(mel, 16)], frames: 256).hash)
    }

    // MARK: 17 — stress

    func testRandomChangesLeaveNothingSoundingAndBuffersAgree() {
        var g = G.SplitMix(0xD12A_7C4E)
        func pick<T>(_ a: [T]) -> T { a[Int(g.next() % UInt64(a.count))] }
        func odds(_ n: UInt64) -> Bool { g.next() % n == 0 }
        func rr() -> EmitterRatchet? {
            if odds(4) { return nil }
            var r = EmitterRatchet(on: !odds(5), steps: 2 + Int(g.next() % 15), hits: Int(g.next() % 17), offset: Int(g.next() % 16), chance: pick([100, 100, 75, 50, 25, 0]), strikes: 2 + Int(g.next() % 3))
            r.restartBars = pick([0, 0, 1, 2, 4]); r.length = pick(EmitterStrikeLength.allCases); r.bend = pick([0, 0, 40, -60, 100, -100]); r.vel = pick(EmitterStrikeVel.allCases); r.depth = pick([0, 40, 100])
            r.perHit = odds(4); r.hitCountBits = UInt32(truncatingIfNeeded: g.next()); r.countsBits = pick([nil, 0b001, 0b101, 0b111, 0b110])
            return r.normalized()
        }
        func randomDoc(drum: Bool = true) -> PluginState {
            var d = O.doc(drum: drum, { l, i in
                l.steps = 3 + Int(g.next() % 14); l.pulses = 1 + Int(g.next() % UInt64(l.steps)); l.rate = pick([.r1_16, .r1_8, .r1_32, .r1_8t])
                l.riffOutMask = pick([nil, 0, 1, 2, 4, 8, 3, 5, 15]); l.notesOutMask = pick([nil, 0, 1, 2, 6, 15])
                l.drumRatch = rr(); l.kitRatch = rr()
                if drum { l.swapOn = !odds(3); l.swapMode = pick([.swap, .layer]); l.swapOf = UInt8(1 + g.next() % 5); l.swapHits = UInt8(1 + g.next() % 3); l.swapDelay = pick([0, 0, 1, 3]); l.swapCount = pick([.hits, .misses, .passes]) }
                if odds(4) { l.riffOn = false }; if odds(4) { l.notesOn = false }; if odds(6) { l.enabled = false }
                if odds(3) { l.fillOn = true; l.fillBars = (0..<8).map { _ in odds(2) }; l.fillSpeed = UInt8(g.next() % 5); l.fillLength = UInt8(g.next() % 3); l.fillLand = odds(2); l.fillRoll = UInt8(g.next() % 4) }
                if odds(4) { l.muteCells16 = UInt16(truncatingIfNeeded: g.next()); l.muteUnit = UInt8(g.next() % 3) }
                if odds(4) { l.restartRhythmBars = [UInt8(1 + g.next() % 3)] }
                if odds(4) { l.drumGateMode = pick([.abs, .rel]); l.drumGateShortMs = pick([0, 30]); l.drumGateLongMs = 500; l.drumGateShortPct = pick([0, 50]); l.drumGateLongPct = 300 }
            })
            if odds(3) { d.euclideousPartSoloMask = UInt8(truncatingIfNeeded: g.next()) }
            if odds(4) { d.euclideousSoloMask = UInt8(g.next() % 16) }
            if odds(3) { var s = EmitterRatchetSet(); for x in 0..<4 { if let r = rr() { s[x] = r } }; d.euclideousEmitterRatchets = s }
            if odds(3) { d.euclideousOutputMutes = O.cells((0..<4).map { _ in UInt8(g.next() % 4) }, (0..<4).map { _ in UInt16(truncatingIfNeeded: g.next()) }) }
            return d
        }
        for seed in 0..<40 {
            // a session with two scenes, edited, loaded, located, stopped and switched to MELODIC and back while it plays
            var d = randomDoc(); fourfoldCaptureScene(0, in: &d)
            let other = randomDoc(); d.euclideousLines = other.euclideousLines; d.euclideousEmitterRatchets = other.euclideousEmitterRatchets; fourfoldCaptureScene(4, in: &d)
            var segs: [(PluginState, Double, Double)] = [], beat = 0.0, cur = d
            for _ in 0..<10 {
                switch g.next() % 6 {
                case 0: fourfoldLoadScene(pick([0, 4]), in: &cur)
                case 1: cur.euclideousLines = euclideousSetSessionMode(cur.euclideousLinesResolved, drum: !euclideousSessionIsDrum(cur.euclideousLinesResolved))
                case 2: beat = Double(g.next() % 64) / 4          // locate
                case 3: let i = Int(g.next() % 4); cur.euclideousLines?[i].drumRatch = rr(); cur.euclideousLines?[i].kitRatch = rr()
                case 4: cur.euclideousSoloMask = UInt8(g.next() % 16)
                default: let i = Int(g.next() % 4); cur.euclideousLines?[i].enabled = odds(2); cur.euclideousLines?[i].riffOn = odds(2)
                }
                let len = Double(1 + g.next() % 12) / 4; segs.append((cur, beat, beat + len)); beat += len
            }
            for stop in [false, true] { assertNothingLeftSounding(play(segs, frames: pick([64, 256, 1024, 480]), stopBetween: stop), "seed \(seed), stop \(stop)") }
        }
        // one output per part, no FEEL and no fills: the three buffer sizes play the same events
        for seed in 0..<24 {
            let d = doc({ l, i in
                l.steps = 4 + Int(g.next() % 13); l.pulses = 1 + Int(g.next() % UInt64(l.steps)); l.rate = pick([.r1_16, .r1_8, .r1_32])
                if odds(2) { self.kit(&l, layer: odds(2), of: UInt8(1 + g.next() % 4)); l.drumPool = [UInt8](repeating: UInt8(60 + i), count: 8) }
                var a = rr() ?? self.ratchet(); a.on = true; a.chance = pick([100, 50]); l.drumRatch = a; var b = rr() ?? self.ratchet(strikes: 2); b.on = true; l.kitRatch = b
            })
            func sorted(_ e: G.Rec) -> [G.Msg] { e.ev.sorted { ($0.t, $0.cable, $0.a, $0.b, $0.c) < ($1.t, $1.cable, $1.a, $1.b, $1.c) } }
            let a = sorted(play(d, beats: 16, frames: 64)), b = sorted(play(d, beats: 16, frames: 256)), c = sorted(play(d, beats: 16, frames: 1024))
            // (the last windows are left out: a strike due after the stop is sent early by a long window and never by a short one, as every deferred strike in this engine)
            func onsOnly(_ m: [G.Msg]) -> [G.Msg] { m.filter { $0.a & 0xF0 == 0x90 && $0.c > 0 && $0.t < 384_000 - 2_048 } }
            func first(_ x: [G.Msg], _ y: [G.Msg]) -> String { let i = zip(x, y).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(x.count, y.count); return "at \(i) of \(x.count)/\(y.count): \(i < x.count ? "\(x[i].t) \(x[i].cable) \(x[i].b) \(x[i].c)" : "-") against \(i < y.count ? "\(y[i].t) \(y[i].cable) \(y[i].b) \(y[i].c)" : "-")" }
            func near(_ x: [G.Msg], _ y: [G.Msg]) -> Bool { x.count == y.count && zip(x, y).allSatisfy { abs($0.t - $1.t) <= 1 && $0.cable == $1.cable && $0.b == $1.b && $0.c == $1.c } }
            func far(_ p: G.Msg, _ q: G.Msg) -> Bool { abs(p.t - q.t) > 1 || p.b != q.b || p.cable != q.cable }
            func show(_ p: G.Msg, _ q: G.Msg) -> String { "[\(p.t) \(p.cable) \(p.b) | \(q.t) \(q.cable) \(q.b)]" }
            func firstFar(_ x: [G.Msg], _ y: [G.Msg]) -> String {
                let m = min(x.count, y.count)
                var i = 0
                while i < m && !far(x[i], y[i]) { i += 1 }
                var out = "FAR at \(i) of \(x.count)/\(y.count): "
                for k in max(0, i - 2)..<min(i + 4, m) { out += show(x[k], y[k]) }
                return out
            }
            if !near(onsOnly(a), onsOnly(b)) { XCTFail("seed \(seed) 64/256 \(firstFar(onsOnly(a), onsOnly(b)))") }; if !near(onsOnly(b), onsOnly(c)) { XCTFail("seed \(seed) 256/1024 \(firstFar(onsOnly(b), onsOnly(c)))") }
            if seed < 0 { XCTAssertTrue(onsOnly(a) == onsOnly(b), "seed \(seed): 64 against 256 \(first(onsOnly(a), onsOnly(b)))"); XCTAssertTrue(onsOnly(b) == onsOnly(c), "seed \(seed): 256 against 1024 \(first(onsOnly(b), onsOnly(c)))") }
        }
    }

    // MARK: 3.10 — the feed

    func testTheFeedCarriesEachPartsStrikesAndItsIndex() {
        let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag()
        let d = doc(only: [1], { l, _ in self.kit(&l, of: 2); l.drumRatch = self.ratchet(2, 1, 0, strikes: 3); l.kitRatch = self.ratchet(2, 1, 1, strikes: 4) { $0.chance = 0 } })
        let box = O.box(d); var ts = 0.0, seen: [UInt8] = []
        XCTAssertEqual(router.laneRatchetIndexLive, ~0)
        while ts < 48_000 * 2 {
            router.process(box: box, pool: np, playing: true, beatPos: ts * 120 / 60 / 48_000, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: 256, out: e, diag: &diag); ts += 256
            for ev in router.drainEuclideousNoteViewEvents()[1] { seen.append(ev.laneRatch) }
        }
        XCTAssertEqual(Array(seen.prefix(4)).map { $0 & 0x07 }, [3, 0, 3, 0], "the drum's strikes on its ratcheted hits")
        XCTAssertTrue(seen.contains { $0 & 0x80 != 0 }, "CHANCE 0 stopped the kit's hit: missed"); XCTAssertFalse(seen.contains { ($0 >> 4) & 0x07 != 0 })
        XCTAssertNotEqual(router.laneRatchetIndexLive & 0xFF_0000, 0xFF_0000, "lane 2's drum has an index"); XCTAssertEqual(router.laneRatchetIndexLive & 0xFF, 0xFF, "lane 1 has none")
        let s = EuclideousPulseStrike(onsetBeat: 0, onsetAt: 0, riffVel: 1, notesVel: 1, laneRatch: 0b1000_0011)
        XCTAssertEqual(s.laneRatchStrikes(0), 3); XCTAssertFalse(s.laneRatchMissed(0)); XCTAssertEqual(s.laneRatchStrikes(1), 0); XCTAssertTrue(s.laneRatchMissed(1))
    }
}
