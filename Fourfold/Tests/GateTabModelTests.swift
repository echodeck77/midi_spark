import XCTest
import Foundation

/// GATE TAB ferry (2026-12-09) §7 tests 1–6: the model and the pure functions (§1, §2.1–2.2).
final class GateTabModelTests: XCTestCase {
    private func roundTrip(_ d: PluginState) -> PluginState { try! JSONDecoder().decode(PluginState.self, from: JSONEncoder().encode(d)) }
    private let ms120 = 500.0   // ms per beat at 120 BPM

    /// Test 1: defaults.
    func testDefaults() {
        let doc = PluginState.makeInit()
        XCTAssertEqual(doc.velocityGridResolved, [4, 4, 4, 4, 4, 4, 4, 4])   // VEL/GATE DEFAULTS (2026-12-10): the top row
        XCTAssertEqual(doc.gateGridResolved, [4, 4, 4, 4, 4, 4, 4, 4])
        XCTAssertEqual(EuclidLine().gateWalk(.riff).walk.every, .step, "a fresh gate walk advances per STEP")
        XCTAssertEqual(doc.minNoteMsResolved, 10)
        for (name, make) in EuclideousPresets.all {
            let d = make(); XCTAssertEqual(d.gateGridResolved, euclideousGateGridDefault, name); XCTAssertEqual(d.velocityGridResolved, euclideousVelocityGridDefault, name)
        }
        var lines = doc.euclideousLinesResolved
        for drum in [false, true] {
            lines = euclideousSetSessionMode(lines, drum: drum)
            for l in lines {
                let v = euclideousVelocityLaneWalks(l), g = l.gateLaneWalks
                for (gw, vw) in [(g.first, v.first), (g.second, v.second)] {
                    XCTAssertEqual(gw.short, .s64t); XCTAssertEqual(gw.long, .next)   // GATE FULL RANGE (2026-12-11): the slider's ends
                    var vNoVel = vw; vNoVel.level = gw.walk.level; vNoVel.accent = gw.walk.accent
                    XCTAssertEqual(gw.walk, vNoVel, "a new lane's gate walk equals its velocity walk (drum \(drum))")
                }
            }
        }
    }

    /// Test 2: a stored 1…8 velocity grid opens on the 1…4 scale (ceil(v ÷ 2)); the new key is never re-halved.
    func testLegacyVelocityGridDecodes() {
        var doc = PluginState.makeInit(); doc.velocityGrid = [8, 1, 5, 2]
        XCTAssertEqual(Array(roundTrip(doc).velocityGridResolved.prefix(4)), [4, 1, 3, 1])
        doc.velocityGrid = [8, 1, 5, 2, 7, 3, 6, 4]
        XCTAssertEqual(roundTrip(doc).velocityGridResolved, [4, 1, 3, 1, 4, 2, 3, 2])
        doc.velocityLevels = euclideousVelocityGridStored([3, 3, 3, 3, 1, 1, 1, 1])
        XCTAssertEqual(roundTrip(doc).velocityGridResolved, [3, 3, 3, 3, 1, 1, 1, 1], "the 1…4 key wins and is read as stored")
        var g = euclideousVelocityGridSet(euclideousVelocityGridDefault, column: 2, level: 9); XCTAssertEqual(g[2], 4)
        g = euclideousVelocityGridSet(g, column: 2, level: 0); XCTAssertEqual(g[2], 1)
        XCTAssertNil(euclideousGateGridStored(euclideousGateGridDefault))
        doc.gateGrid = euclideousGateGridStored([1, 2, 3, 4, 1, 2, 3, 4])
        XCTAssertEqual(roundTrip(doc).gateGridResolved, [1, 2, 3, 4, 1, 2, 3, 4])
        doc.minNoteMs = 33; XCTAssertEqual(roundTrip(doc).minNoteMsResolved, 33)
        doc.minNoteMs = 99; XCTAssertEqual(doc.minNoteMsResolved, 50); doc.minNoteMs = 0; XCTAssertEqual(doc.minNoteMsResolved, 1)
    }

    /// Test 3: velocity over four levels.
    func testVelocityFourLevels() {
        XCTAssertEqual((1...4).map { euclideousDrumVelocity(rank: $0, level: 60, accent: 120, flip: false) }, [60, 80, 100, 120])
        XCTAssertEqual((1...4).map { euclideousDrumVelocity(rank: $0, level: 60, accent: 120, flip: true) }, [120, 100, 80, 60])
    }

    /// Test 4: lengths at 120 BPM.
    func testLengths() {
        func ms(_ g: Int, _ s: EuclideousGateStop, _ l: EuclideousGateStop) -> Double { euclideousGateLengthBeats(level: g, flip: false, short: s, long: l, beatsPerBar: 4) * ms120 }
        XCTAssertEqual(ms(1, .s16, .s4), 125, accuracy: 1e-9)
        XCTAssertEqual(ms(2, .s16, .s4), 198.4, accuracy: 0.1)
        XCTAssertEqual(ms(3, .s16, .s4), 315.0, accuracy: 0.1)
        XCTAssertEqual(ms(4, .s16, .s4), 500, accuracy: 1e-9)
        XCTAssertEqual(euclideousGateLengthBeats(level: 1, flip: true, short: .s16, long: .s4, beatsPerBar: 4) * ms120, 500, accuracy: 1e-9, "FLIP reverses")
        XCTAssertTrue(ms(4, .s16, .next).isInfinite, "Long NEXT: level 4 is unlimited")
        XCTAssertEqual(ms(3, .s16, .next), 125 * pow(16, 2.0 / 3), accuracy: 1e-6, "levels 1–3 spread to BAR")
        XCTAssertEqual(ms(1, .s16, .next), 125, accuracy: 1e-9)
        for g in 1...4 { XCTAssertEqual(ms(g, .s8d, .s8d), 375, accuracy: 1e-9, "Short = Long: one length") }
        XCTAssertEqual(EuclideousGateStop.bar.beats(beatsPerBar: 3), 3, "BAR is the host bar")
        XCTAssertEqual(EuclideousGateStop.s8t.beats(beatsPerBar: 4), 1.0 / 3, accuracy: 1e-12)
    }

    /// Test 5: twenty stops in order; a drag snaps; SHORT never above LONG, with pushing.
    func testStops() {
        XCTAssertEqual(EuclideousGateStop.allCases.map(\.label), ["1/64T", "1/64", "1/64.", "1/32T", "1/32", "1/32.", "1/16T", "1/16", "1/16.", "1/8T", "1/8", "1/8.",
                                                               "1/4T", "1/4", "1/4.", "1/2T", "1/2", "1/2.", "BAR", "NEXT"])
        // §2.2 lists them "shortest first", but a dotted value is longer than the next size's triplet (1/64. = 3/32 beat > 1/32T = 1/12 beat): the
        // stops keep the ferry's LIST order (reported). Each plain value doubles the one before; T and dotted sit at ×2/3 and ×3/2 of their own.
        for i in stride(from: 1, to: 14, by: 3) { XCTAssertEqual(EuclideousGateStop.at(i + 3).beats(beatsPerBar: 4), 2 * EuclideousGateStop.at(i).beats(beatsPerBar: 4), accuracy: 1e-12) }
        XCTAssertEqual(euclideousGateStopAt(fraction: 0), .s64t); XCTAssertEqual(euclideousGateStopAt(fraction: 1), .next)
        XCTAssertEqual(euclideousGateStopAt(fraction: 7.4 / 19), .s16); XCTAssertEqual(euclideousGateStopAt(fraction: 7.6 / 19), .s16d)
        var l = EuclidLine(); l.riffGateLong = .s16   // GATE FULL RANGE: LONG is NEXT unset — start from 1/16 so SHORT has something to push
        euclideousGateApply(&l, part: .riff, long: false, stop: .s4)
        XCTAssertEqual(l.gateWalk(.riff).short, .s4); XCTAssertEqual(l.gateWalk(.riff).long, .s4, "SHORT pushes LONG up")
        euclideousGateApply(&l, part: .riff, long: true, stop: .s8)
        XCTAssertEqual(l.gateWalk(.riff).short, .s8, "LONG pushes SHORT down"); XCTAssertEqual(l.gateWalk(.riff).long, .s8)
        l.riffGateShort = .bar; l.riffGateLong = .s32
        XCTAssertEqual(l.gateWalk(.riff).short, .s32, "an inverted stored pair reads as the lower")
        XCTAssertEqual(EuclideousGateStop.s16d.spoken, "one sixteenth dotted"); XCTAssertEqual(EuclideousGateStop.bar.spoken, "bar")
    }

    /// Test 6: gate walks read their own fields and never follow the velocity walk.
    func testGateWalksAreIndependent() {
        var l = EuclidLine(); l.laneMode = .drum
        euclideousGateWalkApply(&l, part: .drum, .length(3)); euclideousGateWalkApply(&l, part: .drum, .direction(.reverse))
        euclideousGateWalkApply(&l, part: .drum, .every(.hit)); euclideousGateWalkApply(&l, part: .drum, .toggleFlip)
        let g = l.gateWalk(.drum).walk
        XCTAssertEqual(g.length, 3); XCTAssertEqual(g.direction, .reverse); XCTAssertEqual(g.every, .hit); XCTAssertTrue(g.flip)
        XCTAssertEqual(l.drumVelWalk.length, 8, "the velocity walk is untouched"); XCTAssertEqual(l.drumVelWalk.every, .step)
        let before = l.gateWalk(.kit)
        euclideousDrumWalkApply(&l, kit: true, .length(2)); euclideousDrumWalkApply(&l, kit: true, .stride(3))
        XCTAssertEqual(l.gateWalk(.kit), before, "a later velocity edit doesn't move the gate walk")
        let col = g.column(positionSixteenths: 0, beatsPerBar: 4, stepSixteenths: 1, hitOrdinal: 5)
        XCTAssertEqual(col, euclideousVelWalkColumn(ordinal: 5, direction: .reverse, length: 3, shift: 0, stride: 1), "HIT counts like velocity, on the gate's fields")
    }
}
