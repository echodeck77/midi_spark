import XCTest
import Foundation

/// VELOCITY GRID ferry (2026-12-08) §6 tests 1–5: the model and the pure functions (§1, §2.1–2.2).
final class VelocityGridTests: XCTestCase {

    private func drumLine() -> EuclidLine { var l = EuclidLine(); l.laneMode = .drum; return l }
    private func roundTrip<T: Codable>(_ x: T) -> T { try! JSONDecoder().decode(T.self, from: JSONEncoder().encode(x)) }

    // 1. Defaults: the grid; the walks (§1.4); a DRUM lane without §1.2's fields takes the riff's values once.
    func testDefaults() {
        XCTAssertEqual(PluginState.makeInit().velocityGridResolved, [8, 3, 5, 3, 7, 3, 5, 3])
        XCTAssertEqual(euclideousVelocityGridResolved(nil), [8, 3, 5, 3, 7, 3, 5, 3])
        let mel = EuclidLine()
        for w in [mel.riffVelWalk, mel.stackVelWalk] {
            XCTAssertEqual(w.direction, .forward); XCTAssertEqual(w.every, .s16); XCTAssertEqual(w.length, 8)
            XCTAssertEqual(w.shift, 0); XCTAssertEqual(w.stride, 1); XCTAssertFalse(w.flip)
            XCTAssertEqual(w.level, 100); XCTAssertEqual(w.accent, 100)   // 0.3 interim
        }
        let d = drumLine().drumVelWalk
        XCTAssertEqual([d.length, d.shift, d.stride], [8, 0, 1]); XCTAssertEqual(d.direction, .forward); XCTAssertFalse(d.flip)
        // §1.4: an old DRUM lane copies the riff's direction, LEN, SHIFT, STRIDE, FLIP NOTES — once, stored explicitly
        var old = drumLine(); old.riffDir = .reverse; old.riffLength = 5; old.riffRotate = 2; old.riffStride = 3; old.riffInvert = true
        let back = roundTrip(old)
        XCTAssertEqual(back.drumVelDirection, .reverse); XCTAssertEqual(back.drumVelLen, 5); XCTAssertEqual(back.drumVelShift, 2)
        XCTAssertEqual(back.drumVelStride, 3); XCTAssertEqual(back.drumVelFlip, true)
        var edited = back; edited.riffLength = 7; edited.riffDir = .forward
        XCTAssertEqual(roundTrip(edited).drumVelLen, 5, "the copy never re-fires once stored")
        XCTAssertEqual(roundTrip(edited).drumVelDirection, .reverse)
        // a POLY-length riff clamps to the 8-column walk (as the Router read it)
        var poly = drumLine(); poly.riffLength = 16; XCTAssertEqual(roundTrip(poly).drumVelLen, 8)
        // a MELODIC lane gets nothing written; a lane made DRUM by the session switch stores the new-lane defaults
        var m = EuclidLine(); m.riffDir = .reverse; m.riffLength = 3
        XCTAssertTrue(roundTrip(m).drumVelWalkUnset)
        let sw = euclideousSetSessionMode([m, m, m, m], drum: true)[0]
        XCTAssertEqual(sw.drumVelDirection, .forward); XCTAssertEqual(sw.drumVelLen, 8); XCTAssertEqual(sw.drumVelShift, 0)
        XCTAssertEqual(sw.drumVelStride, 1); XCTAssertEqual(sw.drumVelFlip, false)
        XCTAssertEqual(roundTrip(sw).drumVelLen, 8, "saved and reloaded, the switch's defaults stay (no riff copy)")
        // §1.3 fields round-trip
        var r = EuclidLine(); r.riffVelLevel = 40; r.riffVelAccent = 120; r.stackVelEvery = .s4; r.stackVelDirection = .reverse; r.riffVelStride = 3
        let rb = roundTrip(r)
        XCTAssertEqual(rb.riffVelWalk.level, 40); XCTAssertEqual(rb.riffVelWalk.accent, 120); XCTAssertEqual(rb.riffVelWalk.stride, 3)
        XCTAssertEqual(rb.stackVelWalk.every, .s4); XCTAssertEqual(rb.stackVelWalk.direction, .reverse)
        // §1.5 LEVEL ≤ ACCENT for all four pairs
        var inv = EuclidLine(); inv.riffVelLevel = 120; inv.riffVelAccent = 40; inv.stackVelLevel = 90; inv.stackVelAccent = 30
        XCTAssertEqual([inv.riffVelLevelResolved, inv.riffVelAccentResolved, inv.stackVelLevelResolved, inv.stackVelAccentResolved], [40, 40, 30, 30])
    }

    // 2. Grid: levels stay in 1–8; presets (the whole document) carry it; the undo snapshot carries it.
    func testGrid() {
        XCTAssertEqual(euclideousVelocityGridResolved([9, 0, 2, 4]), [8, 3, 2, 4, 7, 3, 5, 3], "malformed or missing columns read the default")
        var g = euclideousVelocityGridDefault
        g = euclideousVelocityGridSet(g, column: 2, level: 12); XCTAssertEqual(g[2], 8)
        g = euclideousVelocityGridSet(g, column: 2, level: -3); XCTAssertEqual(g[2], 1)
        XCTAssertEqual(euclideousVelocityGridSet(g, column: 9, level: 4), g)
        XCTAssertNil(euclideousVelocityGridStored(euclideousVelocityGridDefault), "the default stores nothing")
        var doc = PluginState.makeInit(); doc.velocityGrid = euclideousVelocityGridStored([1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(roundTrip(doc).velocityGridResolved, [1, 2, 3, 4, 5, 6, 7, 8], "a saved session / user preset carries the grid")
        for (name, make) in EuclideousPresets.all { XCTAssertEqual(make().velocityGridResolved, euclideousVelocityGridDefault, name) }
        let snap = euclideousVelocityGridSnap([1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual((0..<8).map { Int(snap[$0]) }, [1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertTrue(Mirror(reflecting: EuclideousUndoSnapshot(lines: [], riff: EuclideousRiff(), resetSpanBars: 0, keyRoot: 0, keyType: .major, chordSets: [], activeChordSet: 0, noteSource: .midi, riffs: [], activeRiff: 0, lanesSeq: EuclideousLanesSeq(), riffsSeq: EuclideousRiffsSeq(), hocketRules: [])).children.contains { $0.label == "velocityGrid" })
    }

    // 3. Column and velocity: DRUM VELOCITY TAB tests 2–4 with r from the velocity grid.
    func testColumnAndVelocity() {
        let grid = euclideousVelocityGridDefault
        var w = EuclideousDrumWalk(); w.level = 60; w.accent = 116
        // r = the grid's level (always 1…8): column 0 → 8 → ACCENT; column 1 → 3 → 60 + 2·56/7 = 76
        XCTAssertEqual(w.velocity(column: 0, ranks: grid), 116)
        XCTAssertEqual(w.velocity(column: 1, ranks: grid), 76)
        XCTAssertEqual(w.velocity(column: 2, ranks: grid), 92)
        w.flip = true
        XCTAssertEqual(w.velocity(column: 0, ranks: grid), 60)
        // STRIDE walks the grid's columns: stride 3 → 0 3 6 1 4 7 2 5 → levels 8 3 5 3 7 3 5 3 permuted
        let cols = (0..<8).map { euclideousDrumWalkColumn(positionSixteenths: Double($0), unit16: 1, direction: .forward, length: 8, shift: 0, stride: 3) }
        XCTAssertEqual(cols.map { grid[$0] }, [8, 3, 5, 3, 7, 3, 5, 3])   // this default grid is symmetric under ×3 mod 8
        XCTAssertEqual(euclideousDrumWalkCycleReadout(direction: .forward, length: 8, stride: 2, unit16: 1, beatsPerBar: 4), "1 BEAT")
    }

    // 4. Shared grid: one edit changes the next velocity of every walk reading that column, on every lane.
    func testSharedGrid() {
        var lanes = [drumLine(), drumLine(), EuclidLine(), EuclidLine()]
        lanes[0].drumVelLevel = 20; lanes[0].drumVelAccent = 120
        lanes[2].riffVelLevel = 30; lanes[2].riffVelAccent = 110; lanes[2].stackVelLevel = 10; lanes[2].stackVelAccent = 90
        lanes[3].stackVelLevel = 50; lanes[3].stackVelAccent = 127
        let walks: [EuclideousDrumWalk] = [lanes[0].drumVelWalk, lanes[0].kitWalk, lanes[1].drumVelWalk, lanes[2].riffVelWalk, lanes[2].stackVelWalk, lanes[3].stackVelWalk]
        let before = euclideousVelocityGridDefault, after = euclideousVelocityGridSet(before, column: 0, level: 1)
        for w in walks {
            let c = w.column(positionSixteenths: 0, beatsPerBar: 4)
            XCTAssertEqual(c, 0)
            if w.level != w.accent { XCTAssertNotEqual(w.velocity(column: c, ranks: before), w.velocity(column: c, ranks: after)) }
            XCTAssertEqual(w.velocity(column: c, ranks: after), w.flip ? w.accent : w.level, "level 1 plays LEVEL")
        }
    }

    // 5. Independence: a MELODIC lane's RIFF walk at S16 and its STACK walk at S4 backward read their own columns over 8 bars;
    //    the riff's pitch walk (riffDir/riffLength/…) is untouched.
    func testIndependence() {
        var l = EuclidLine(); l.riffDir = .forward; l.riffLength = 5
        l.stackVelEvery = .s4; l.stackVelDirection = .reverse
        let r = l.riffVelWalk, s = l.stackVelWalk
        for p in 0..<(8 * 16) {
            XCTAssertEqual(r.column(positionSixteenths: Double(p), beatsPerBar: 4), p % 8)
            XCTAssertEqual(s.column(positionSixteenths: Double(p), beatsPerBar: 4), 7 - (p / 4) % 8)
        }
        XCTAssertEqual(l.riffLengthResolved, 5); XCTAssertEqual(l.euclideousRiffDirResolved, .forward)
        XCTAssertTrue(l.drumVelWalkUnset && l.kitWalkUnset)
    }
}
