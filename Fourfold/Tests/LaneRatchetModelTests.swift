//  LaneRatchetModelTests.swift — DRUM RATCH ON THE LANES (Docs/ferry-drum-ratch-lanes.md) §1 and §2: the two lane fields and the pure counting and deciding functions (§7 tests 2–9, on the functions themselves;
//  `LaneRatchetRouterTests` holds the engine to them).

import XCTest

final class LaneRatchetModelTests: XCTestCase {
    private func lane(_ hits: [Bool], sub: Double = 0.25, _ edit: (inout EuclideousDrumDueLane) -> Void = { _ in }) -> EuclideousDrumDueLane {
        var l = EuclideousDrumDueLane(buf: hits, n: hits.count, dir: .fwd, cycleLen: hits.count, sub: sub, chains: .off, legacySpanBeats: 0); edit(&l); return l
    }
    private func cfg(_ steps: Int, _ hits: Int, _ offset: Int, _ edit: (inout EmitterRatchet) -> Void = { _ in }) -> EmitterRatchetCfg {
        var r = EmitterRatchet(on: true, steps: steps, hits: hits, offset: offset, chance: 100, strikes: 3); edit(&r); return EmitterRatchetCfg(r)
    }
    private let every8 = [Bool](repeating: true, count: 8)
    private let four = [true, false, true, false, true, false, true, false]
    private func plan(_ l: EuclideousDrumDueLane, lane: Int = 1, drum: EmitterRatchetCfg = EmitterRatchetCfg(), kit: EmitterRatchetCfg = EmitterRatchetCfg(), from: Int64 = 0, ticks: Int, counter: LaneRatchetCounter = LaneRatchetCounter()) -> (drum: [UInt8], kit: [UInt8]) {
        laneRatchetForecast(counter: counter, lane: lane, l, drum: drum, kit: kit, from: from, through: from + Int64(ticks) - 1, beatsPerBar: 4, tempo: 120)
    }

    // MARK: 2 — defaults, and nothing written

    func testANewLaneHasBothRatchetsOffAtTheEmittersDefaults() throws {
        for l in PluginState.makeInit().euclideousLinesResolved + [EuclidLine(), GateModesAsSavedTests.drum()] { XCTAssertNil(l.drumRatch); XCTAssertNil(l.kitRatch) }
        for p in EuclideousPresets.all { for l in p.make().euclideousLinesResolved { XCTAssertNil(l.drumRatch, p.name); XCTAssertNil(l.kitRatch, p.name) } }
        let snap = OutGridAsSavedTests.box(OutGridAsSavedTests.doc(drum: true))
        let lr = try XCTUnwrap(snap.cells[Snap.euclideousRow].procs.first).laneRatchets
        XCTAssertFalse(lr.anyOn); for i in 0..<8 { XCTAssertEqual(lr[i], EmitterRatchetCfg(EmitterRatchet())) }
        XCTAssertEqual(EmitterRatchetCfg(EmitterRatchet()), EmitterRatchetCfg(), "nil is the default, off")
    }
    func testAnUnsetRatchetWritesNoKeyAndASetOneRoundTrips() throws {
        var d = OutGridAsSavedTests.doc(drum: true)
        let plain = String(decoding: try XCTUnwrap(PresetStore.encode(d)), as: UTF8.self)
        XCTAssertFalse(plain.contains("drumRatch")); XCTAssertFalse(plain.contains("kitRatch"))
        var r = EmitterRatchet(on: true, steps: 8, hits: 1, offset: 7, chance: 50, strikes: 4); r.length = .auto; r.vel = .fade; r.depth = 40; r.countsBits = 0b101
        d.euclideousLines?[1].drumRatch = r; d.euclideousLines?[2].kitRatch = r.toggledOn()
        let back = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d))))
        XCTAssertEqual(back.euclideousLinesResolved[1].drumRatch, r); XCTAssertEqual(back.euclideousLinesResolved[2].kitRatch, r.toggledOn()); XCTAssertNil(back.euclideousLinesResolved[1].kitRatch); XCTAssertNil(back.euclideousLinesResolved[0].drumRatch)
    }
    func testASnapshotBakesADrumLanesRatchetsAndNotAMelodicLanes() throws {
        let r = EmitterRatchet(on: true, steps: 8, hits: 1, offset: 7, chance: 100, strikes: 4)
        for drum in [true, false] {
            let d = OutGridAsSavedTests.doc(drum: drum, { l, i in if i == 1 { l.drumRatch = r }; if i == 3 { l.kitRatch = r } })
            let lr = try XCTUnwrap(OutGridAsSavedTests.box(d).cells[Snap.euclideousRow].procs.first).laneRatchets
            XCTAssertEqual(lr.anyOn, drum, "§1.3: stored in a MELODIC session, and does nothing there")
            XCTAssertEqual(lr[2].on, drum); XCTAssertEqual(lr[7].on, drum); XCTAssertFalse(lr[3].on); XCTAssertFalse(lr[0].on)
            if drum { XCTAssertEqual(lr[2], EmitterRatchetCfg(r)); XCTAssertTrue(lr.laneOn(1)); XCTAssertFalse(lr.laneOn(0)) }
        }
    }
    func testTheOutputRatchetsDecisionIsUnchanged() {
        // the rolls were folded into one function: each output's CHANCE and count rolls are what they were (the salts and the seed spelled out here as main had them)
        for x in 0..<4 { for v: Int64 in [0, 1, 7, 12345, -3] {
            let seed = UInt64(0x454D_4954_5254_4348) ^ (UInt64(truncatingIfNeeded: x &+ 1) &* 0x9E37_79B9_7F4A_7C15) ^ UInt64(bitPattern: v)
            XCTAssertEqual(emitterRatchetRoll(output: x, v: v), Int(splitmix64Mix(seed) % 100))
            XCTAssertEqual(emitterRatchetRangeRoll(output: x, v: v), splitmix64Mix(UInt64(0x5241_5443_4852_4E47) ^ (UInt64(truncatingIfNeeded: x &+ 1) &* 0x9E37_79B9_7F4A_7C15) ^ UInt64(bitPattern: v)))
        } }
    }

    // MARK: 3 — counting

    func testTheLastHitOfEveryPassRatchetsAndNoOther() {
        // The ferry writes this as STEPS 8, HITS 1, OFFSET 7. As built, OFFSET turns the pattern the other way (as the RHYTHM tab and the output ratchets do: step i plays what step i + OFFSET held), so the LAST
        // hit is OFFSET 1 and OFFSET 7 is the second. Source wins (reported): three values still do it.
        let p = plan(lane(every8), drum: cfg(8, 1, 1), ticks: 64)
        XCTAssertEqual(p.drum, (0..<64).map { $0 % 8 == 7 ? 3 : 0 }); XCTAssertEqual(p.kit, [UInt8](repeating: 0, count: 64))
        XCTAssertEqual(plan(lane(every8), drum: cfg(8, 1, 7), ticks: 16).drum, (0..<16).map { $0 % 8 == 1 ? 3 : 0 })
        XCTAssertEqual(cfg(8, 1, 1).patternMask, emitterRatchetPatternMask(steps: 8, hits: 1, offset: 1)); XCTAssertEqual(cfg(8, 1, 1).patternMask, 0b1000_0000)
        // another lane's pattern is no input at all: the count is the lane's own
        XCTAssertEqual(plan(lane(every8), lane: 2, drum: cfg(8, 1, 1), ticks: 64).drum, p.drum)
    }
    // MARK: 4 — each part counts its own hits

    func testTheKitCountsItsOwnHitsAndTheDrumItsOwn() {
        // SWAP, one hit in two picked: the kit takes every second lane hit and the drum keeps the others
        let l = lane(every8) { $0.swapOn = true; $0.swapLayer = false; $0.swap = EuclideousDrumPickShape(count: .hits, mask: 0b01, of: 2) }
        var drumDue = 0, kitDue = 0, c = LaneRatchetCounter()
        for t in 0..<32 {
            let r = c.advance(lane: 0, l, to: Int64(t), restartBars: (0, 0), steps: (8, 8), beatsPerBar: 4)
            XCTAssertEqual(r.drumCount, Int64(drumDue), "tick \(t)"); XCTAssertEqual(r.kitCount, Int64(kitDue), "tick \(t)")
            XCTAssertNotEqual(r.drumDue, r.kitDue, "SWAP: one or the other"); drumDue += r.drumDue ? 1 : 0; kitDue += r.kitDue ? 1 : 0
        }
        XCTAssertEqual(drumDue, 16); XCTAssertEqual(kitDue, 16)
        // LAYER: the drum is due on every hit, the kit on its picks
        let layer = lane(every8) { $0.swapOn = true; $0.swapLayer = true; $0.swap = EuclideousDrumPickShape(count: .hits, mask: 0b001, of: 3) }
        let p = plan(layer, drum: cfg(2, 2, 0), kit: cfg(2, 2, 0), ticks: 12)
        XCTAssertEqual(p.drum, [UInt8](repeating: 3, count: 12)); XCTAssertEqual(p.kit, (0..<12).map { $0 % 3 == 0 ? 3 : 0 })
    }

    // MARK: 6 — FREE and RESTART

    func testFreeRunsAcrossPassesAndRestartPutsItBack() {
        // four hits a pass at STEPS 8, HITS 1 and the pattern's last step (OFFSET 1 as built): the eighth hit ⇒ the last hit of every second pass
        let p = plan(lane(four), drum: cfg(8, 1, 1), ticks: 64)
        XCTAssertEqual(p.drum.enumerated().filter { $0.element > 0 }.map { $0.offset }, [14, 30, 46, 62])
        // RESTART 1 bar (16 ticks at 1/16): a seven-step pattern starts again on every bar
        let r = plan(lane(every8), drum: cfg(7, 1, 0) { $0.restartBars = 1 }, ticks: 48)
        XCTAssertEqual(r.drum.enumerated().filter { $0.element > 0 }.map { $0.offset }, [0, 7, 14, 16, 23, 30, 32, 39, 46])
    }

    // MARK: 7 — origin

    func testTheCountStartsWhereTheCounterIsReset() {
        var c = LaneRatchetCounter(); let l = lane(every8)
        for t in 0..<13 { _ = c.advance(lane: 0, l, to: Int64(t), restartBars: (0, 0), steps: (8, 8), beatsPerBar: 4) }
        XCTAssertEqual(c.count[0], 13); XCTAssertEqual(c.currentIndex(0), 4)
        c.reset(); XCTAssertEqual(c, LaneRatchetCounter()); XCTAssertNil(c.currentIndex(0))
        XCTAssertEqual(c.advance(lane: 0, l, to: 100, restartBars: (0, 0), steps: (8, 8), beatsPerBar: 4).drumCount, 0, "a locate: the first step judged is the origin")
        XCTAssertEqual(c.advance(lane: 0, l, to: 101, restartBars: (0, 0), steps: (8, 8), beatsPerBar: 4).drumCount, 1)
        // a FILL region's slots are never judged: the plain steps it covered are, when the lane is back on one
        XCTAssertEqual(c.advance(lane: 0, l, to: 110, restartBars: (0, 0), steps: (8, 8), beatsPerBar: 4).drumCount, 10)
        // another lane is untouched by this one's reset
        _ = c.advance(lane: 2, l, to: 110, restartBars: (0, 0), steps: (8, 8), beatsPerBar: 4); c.reset(lane: 0)
        XCTAssertEqual(c.count[4], 1); XCTAssertEqual(c.count[0], 0); XCTAssertEqual(c.next[0], Int64.min)
    }
    func testARhythmRestartPutsTheDrumsCountBackAndAKitRestartTheKits() {
        // seven steps, every one a hit; RHYTHM restarts every bar (16 ticks), the KIT every 2 passes (14 ticks)
        let seven = [Bool](repeating: true, count: 7)
        let l = EuclideousDrumDueLane(buf: seven, n: 7, dir: .fwd, cycleLen: 7, sub: 0.25, chains: EuclideousLaneRestartChains(rhythm: .from([1]), melody: .from([2]), barBeats: 4, lapBeats: 7 * 0.25), legacySpanBeats: 0)
        var c = LaneRatchetCounter(), drum: [Int64] = [], kit: [Int64] = []
        for t in 0..<40 { let r = c.advance(lane: 0, l, to: Int64(t), restartBars: (0, 0), steps: (8, 8), beatsPerBar: 4); drum.append(r.drumCount); kit.append(r.kitCount) }
        XCTAssertEqual(drum, (0..<40).map { Int64($0 % 16) }, "the drum's count is 0 on every bar")
        XCTAssertEqual(kit.enumerated().filter { $0.element == 0 }.map { $0.offset }, (0..<40).filter { l.phase(Int64($0), hostBeat: nil).originTickM == Int64($0) }, "the kit's count is 0 at each KIT restart")
        XCTAssertGreaterThan(kit.filter { $0 == 0 }.count, 1); XCTAssertNotEqual(drum, kit)
    }

    // MARK: 8 — replay-exact, and its own for each lane and part

    func testChanceAndRandomCountsAreReplayExactAndDifferByLaneAndPart() {
        let c = cfg(8, 8, 0) { $0.chance = 50; $0.countsBits = 0b101 }
        var seen: [[UInt8]] = []
        for ln in 0..<4 {
            let a = plan(lane(every8), lane: ln, drum: c, kit: c, ticks: 256), b = plan(lane(every8), lane: ln, drum: c, kit: c, ticks: 256)
            XCTAssertEqual(a.drum, b.drum); XCTAssertEqual(a.kit, b.kit)
            XCTAssertTrue(Set(a.drum).isSubset(of: [0, 2, 4])); XCTAssertEqual(Set(a.drum), [0, 2, 4])
            let struck = a.drum.filter { $0 > 0 }.count; XCTAssertTrue((90...166).contains(struck), "CHANCE 50 of 256: \(struck)")
            seen += [a.drum, a.kit]
        }
        XCTAssertEqual(Set(seen).count, 8, "every lane's part rolls for itself")
        // and not as output A–D roll
        for x in 0..<4 { XCTAssertNotEqual((0..<64).map { emitterRatchetDecide(c, output: x, v: Int64($0)).ratchets }, (0..<64).map { laneRatchetDecide(c, slot: x, v: Int64($0)).ratchets }) }
        // PER HIT: the hit's own count, by its place in the pattern
        let ph = cfg(4, 4, 0) { $0.perHit = true; $0.hitCountBits = 0b11_10_01_00 }
        XCTAssertEqual(plan(lane(every8), drum: ph, ticks: 8).drum, [0, 2, 3, 4, 0, 2, 3, 4], "a count of 1 plays once")
    }

    // MARK: 9 — the forecast is the counter run forward

    func testAForecastFromTheCountersPlaceEqualsOneFromTheStart() {
        let c = cfg(5, 3, 1) { $0.chance = 50; $0.countsBits = 0b101 }
        let l = lane(four) { $0.swapOn = true; $0.swapLayer = true; $0.swap = EuclideousDrumPickShape(count: .hits, mask: 0b011, of: 3) }
        let whole = plan(l, drum: c, kit: c, ticks: 32 * 8)
        var counter = LaneRatchetCounter()
        for pass in 0..<32 {
            let from = Int64(pass * 8), p = plan(l, drum: c, kit: c, from: from, ticks: 8, counter: counter)
            XCTAssertEqual(p.drum, Array(whole.drum[pass * 8..<pass * 8 + 8]), "pass \(pass)"); XCTAssertEqual(p.kit, Array(whole.kit[pass * 8..<pass * 8 + 8]), "pass \(pass)")
            for t in from..<from + 8 { _ = counter.advance(lane: 1, l, to: t, restartBars: (0, 0), steps: (5, 5), beatsPerBar: 4) }
        }
        XCTAssertGreaterThan(whole.kit.filter { $0 > 0 }.count, 10); XCTAssertGreaterThan(whole.drum.filter { $0 > 0 }.count, 10)
        // mid-pass: the ticks already played are left empty, the rest are the same
        var mid = LaneRatchetCounter(); for t in 0..<5 { _ = mid.advance(lane: 1, l, to: Int64(t), restartBars: (0, 0), steps: (5, 5), beatsPerBar: 4) }
        let rest = plan(l, drum: c, kit: c, ticks: 8, counter: mid)
        XCTAssertEqual(Array(rest.drum[5...]), Array(whole.drum[5..<8])); XCTAssertEqual(Array(rest.drum[..<5]), [0, 0, 0, 0, 0])
    }
    func testTheStrikeCountIsCappedAsTheOutputRatchetsIs() {
        let c = cfg(1, 1, 0) { $0.strikes = 4; $0.length = .half }
        XCTAssertEqual(laneRatchetStrikeCount(c, laneRatchetDecide(c, slot: 0, v: 0), stepBeats: 0.25, tempo: 120), 4)
        XCTAssertEqual(laneRatchetStrikeCount(c, laneRatchetDecide(c, slot: 0, v: 0), stepBeats: 0.03125, tempo: 300), emitterStrikeCappedCount(n: 4, length: .half, bend: 0, stepBeats: 0.03125, tempo: 300) >= 2 ? emitterStrikeCappedCount(n: 4, length: .half, bend: 0, stepBeats: 0.03125, tempo: 300) : 0)
        XCTAssertEqual(laneRatchetStrikeCount(EmitterRatchetCfg(), laneRatchetDecide(EmitterRatchetCfg(), slot: 0, v: 0), stepBeats: 0.25, tempo: 120), 0, "off")
    }
}
