import XCTest
import Foundation

/// DRUM VELOCITY TAB ferry (2026-12-08) §6 tests. 1–6: the model and the pure functions (§1, §2.1–2.3).
final class DrumVelocityTabTests: XCTestCase {

    private func drumLine() -> EuclidLine { var l = EuclidLine(); l.laneMode = .drum; return l }

    // 1. Defaults; a branch session without the fields decodes to them; the KIT walk copies the DRUM walk on creation.
    func testDefaults() {
        let l = drumLine()
        XCTAssertEqual([l.drumVelLevelResolved, l.drumVelAccentResolved, l.kitVelLevelResolved, l.kitVelAccentResolved], [70, 100, 60, 90])
        XCTAssertEqual(l.kitWalk.direction, l.drumWalk.direction); XCTAssertEqual(l.kitWalk.every, l.drumWalk.every)
        XCTAssertEqual(l.kitWalk.length, l.drumWalk.length); XCTAssertEqual(l.kitWalk.shift, l.drumWalk.shift)
        XCTAssertEqual(l.kitWalk.stride, l.drumWalk.stride); XCTAssertEqual(l.kitWalk.flip, l.drumWalk.flip)
        // §1.3: a DRUM lane saved without the fields: levels default, the KIT walk is a copy of its (edited) DRUM walk.
        var old = drumLine(); old.riffDir = .reverse; old.drumRiffEvery = .s4; old.riffLength = 5; old.riffRotate = 2; old.riffStride = 3; old.riffInvert = true
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(old))
        XCTAssertEqual([back.drumVelLevelResolved, back.drumVelAccentResolved, back.kitVelLevelResolved, back.kitVelAccentResolved], [70, 100, 60, 90])
        XCTAssertEqual(back.kitWalk.direction, .reverse); XCTAssertEqual(back.kitWalk.every, .s4); XCTAssertEqual(back.kitWalk.length, 5)
        XCTAssertEqual(back.kitWalk.shift, 2); XCTAssertEqual(back.kitWalk.stride, 3); XCTAssertTrue(back.kitWalk.flip)
        // a stored KIT walk is kept (no re-copy), and a MELODIC lane gets nothing written
        var kept = old; kept.kitRiffDirection = .forward
        XCTAssertEqual(try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(kept)).kitRiffDirection, .forward)
        var mel = old; mel.laneMode = .melodic
        XCTAssertTrue(try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(mel)).kitWalkUnset)
        // creation by the session switch copies the DRUM walk at that time; a later DRUM edit leaves KIT alone
        var m = EuclidLine(); m.laneMode = .melodic; m.riffDir = .reverse; m.riffLength = 4
        var lines = euclideousSetSessionMode([m, m, m, m], drum: true)
        XCTAssertEqual(lines[0].kitWalk.direction, .reverse); XCTAssertEqual(lines[0].kitWalk.length, 4)
        lines[0].riffLength = 6
        XCTAssertEqual(lines[0].kitWalk.length, 4)
    }

    // 2. Column with STRIDE.
    func testColumnWithStride() {
        let cols = (0..<8).map { euclideousDrumWalkColumn(positionSixteenths: Double($0), unit16: 1, direction: .forward, length: 8, shift: 0, stride: 3) }
        XCTAssertEqual(cols, [0, 3, 6, 1, 4, 7, 2, 5])
        for dir in [RiffDir.forward, .reverse, .pingpong] { for len in 1...8 { for sh in 0..<8 { for p in 0..<40 {
            XCTAssertEqual(euclideousDrumWalkColumn(positionSixteenths: Double(p), unit16: 2, direction: dir, length: len, shift: sh, stride: 1),
                           euclideousDrumRiffColumn(positionSixteenths: Double(p), unit16: 2, direction: dir, length: len, shift: sh), "s 1 = DRUM RIFF §2.2")
        } } } }
    }

    // 3. Velocity.
    func testVelocity() {
        XCTAssertEqual(euclideousDrumVelocity(rank: 1, level: 60, accent: 116, flip: false), 60)
        XCTAssertEqual(euclideousDrumVelocity(rank: 5, level: 60, accent: 116, flip: false), 92)
        XCTAssertEqual(euclideousDrumVelocity(rank: 8, level: 60, accent: 116, flip: false), 116)
        XCTAssertEqual(euclideousDrumVelocity(rank: 1, level: 60, accent: 116, flip: true), 116)
        XCTAssertEqual(euclideousDrumVelocity(rank: 8, level: 60, accent: 116, flip: true), 60)
        for r in 0...8 { XCTAssertEqual(euclideousDrumVelocity(rank: r, level: 84, accent: 84, flip: r % 2 == 0), 84) }
        XCTAssertEqual(euclideousDrumVelocity(rank: 0, level: 60, accent: 116, flip: false), 60, "empty column: L")
        XCTAssertEqual(euclideousDrumVelocity(rank: 0, level: 60, accent: 116, flip: true), 116, "empty column with FLIP: A")
        XCTAssertEqual(euclideousDrumVelocity(rank: 2, level: 1, accent: 2, flip: false), 1)   // 1 + 1/7 rounds down
        XCTAssertEqual(euclideousDrumVelocity(rank: 5, level: 1, accent: 2, flip: false), 2)   // 1 + 4/7 rounds up
    }

    // 4. Cycle.
    func testCycle() {
        func r(_ len: Int, _ s: Int) -> String { euclideousDrumWalkCycleReadout(direction: .forward, length: len, stride: s, unit16: 1, beatsPerBar: 4) }
        XCTAssertEqual(r(8, 1), "2 BEATS"); XCTAssertEqual(r(8, 2), "1 BEAT"); XCTAssertEqual(r(8, 3), "2 BEATS"); XCTAssertEqual(r(3, 1), "3/16")
    }

    // 5. Pushing (the one-undo-step half is test 11's, at the slider).
    func testPushing() {
        XCTAssertTrue(euclideousDrumVelSetLevel(110, level: 100, accent: 104) == (110, 110))
        XCTAssertTrue(euclideousDrumVelSetAccent(50, level: 64, accent: 70) == (50, 50))
        XCTAssertTrue(euclideousDrumVelSetLevel(90, level: 64, accent: 104) == (90, 104), "below ACCENT: moves only LEVEL")
        XCTAssertTrue(euclideousDrumVelSetLevel(400, level: 1, accent: 2) == (127, 127))
        XCTAssertTrue(euclideousDrumVelSetAccent(-5, level: 10, accent: 20) == (1, 1))
        var l = EuclidLine(); l.drumVelLevel = 120; l.drumVelAccent = 40   // a hand-edited inverted pair reads LEVEL ≤ ACCENT
        XCTAssertLessThanOrEqual(l.drumVelLevelResolved, l.drumVelAccentResolved)
    }

    // 6. Independence: DRUM S16 forward and KIT S4 backward with FLIP read the same riff to their own columns, every unit for 8 bars.
    func testIndependence() {
        var l = drumLine(); l.kitRiffDirection = .reverse; l.kitRiffEvery = .s4; l.kitRiffFlip = true
        let ranks = [8, 7, 6, 5, 8, 7, 6, 5], d = l.drumWalk, k = l.kitWalk
        for p in 0..<(8 * 16) {
            let dc = d.column(positionSixteenths: Double(p), beatsPerBar: 4), kc = k.column(positionSixteenths: Double(p), beatsPerBar: 4)
            XCTAssertEqual(dc, p % 8)
            XCTAssertEqual(kc, 7 - (p / 4) % 8)
            XCTAssertEqual(d.velocity(column: dc, ranks: ranks), euclideousDrumVelocity(rank: ranks[dc], level: 70, accent: 100, flip: false))
            XCTAssertEqual(k.velocity(column: kc, ranks: ranks), euclideousDrumVelocity(rank: ranks[kc], level: 60, accent: 90, flip: true))
        }
    }

    func testSummaryAndSpoken() {
        var w = EuclideousDrumWalk(); XCTAssertEqual(euclideousDrumWalkSummary(w), "→ 1/16")
        w.direction = .reverse; w.every = .s4; w.flip = true; XCTAssertEqual(euclideousDrumWalkSummary(w), "← 1/4 · FLIP")
        w = EuclideousDrumWalk(); w.level = 84; w.accent = 84; XCTAssertEqual(euclideousDrumWalkSummary(w), "→ 1/16 · 84")
        XCTAssertEqual(euclideousDrumWalkSpoken(kit: false, EuclideousDrumWalk()), "Drum riff, forward, every sixteenth")
        w = EuclideousDrumWalk(); w.flip = true; XCTAssertEqual(euclideousDrumWalkSpoken(kit: true, w), "Kit riff, forward, every sixteenth, flip")
        // §3.6 display order: LEN 5 SHIFT 2 forward ⇒ 2,3,4,5,6 walked then 0,1,7 not
        w = EuclideousDrumWalk(); w.length = 5; w.shift = 2
        XCTAssertEqual(w.displayOrder.map { $0.column }, [2, 3, 4, 5, 6, 0, 1, 7])
        XCTAssertEqual(w.displayOrder.map { $0.walked }, [true, true, true, true, true, false, false, false])
    }
}
