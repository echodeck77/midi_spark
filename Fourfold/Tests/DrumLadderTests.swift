//  DrumLadderTests.swift — DRUM LADDER ferry (2026-11-29): model + the pure role/shift/rank-choice fns (§5.1-4).
//  Flam/roll/swap/layer ENGINE behaviour is in DrumEngineTests (slice 3).

import XCTest

final class DrumLadderTests: XCTestCase {

    // §5.1 — defaults: the ladder + dyn 100; an old session (nil) decodes to them.
    func testDefaults() throws {
        let l = EuclidLine(noteSel: .all)
        XCTAssertEqual(l.ladderRolesResolved, [.ghost, .ghost, .normal, .normal, .accent, .accent, .flam, .roll])
        XCTAssertEqual(l.dynResolved, 100)
        let back = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(l))
        XCTAssertEqual(back.ladderRolesResolved, EuclidLine.defaultLadder)
        XCTAssertEqual(back.dynResolved, 100)
    }

    // §5.2 — role velocity: dyn 100 → 35/70/100 (ghost/normal/accent); dyn 0 → all 100; dyn 50 → 68/85/100.
    func testRoleVelocity() {
        XCTAssertEqual(euclideousDrumRoleVelocity(.ghost, dyn: 100), 35)
        XCTAssertEqual(euclideousDrumRoleVelocity(.normal, dyn: 100), 70)
        XCTAssertEqual(euclideousDrumRoleVelocity(.accent, dyn: 100), 100)
        XCTAssertEqual(euclideousDrumRoleVelocity(.flam, dyn: 100), 100)
        XCTAssertEqual(euclideousDrumRoleVelocity(.roll, dyn: 100), 100)
        for role in [EuclideousDrumRole.ghost, .normal, .accent, .flam, .roll] { XCTAssertEqual(euclideousDrumRoleVelocity(role, dyn: 0), 100) }
        XCTAssertEqual(euclideousDrumRoleVelocity(.ghost, dyn: 50), 68)
        XCTAssertEqual(euclideousDrumRoleVelocity(.normal, dyn: 50), 85)
        XCTAssertEqual(euclideousDrumRoleVelocity(.accent, dyn: 50), 100)
    }

    // §5.3 — riff shift: ranks 1…8 → −3, −2, −1, 0, 0, +1, +2, +3.
    func testRiffShift() {
        XCTAssertEqual((1...8).map { euclideousDrumRiffShift(rank: $0) }, [-3, -2, -1, 0, 0, 1, 2, 3])
    }

    // DRUM LANE STRIP (ferry 2026-12-01, §1.3/§6.3) — the played rank is the MIDDLE rung (4) + the Y INTENSITY shift, clamped:
    // above 8 ⇒ 8, below 1 ⇒ nil (the hit drops). The riff/stack ranks are no longer consulted (DRUM LADDER 2.3 + euclideousDrumRankChoice retired).
    func testPlayedRank() {
        XCTAssertEqual(euclideousDrumPlayedRank(intensityShift: 0), 4, "neutral ⇒ the middle rung")
        XCTAssertEqual(euclideousDrumPlayedRank(intensityShift: 2), 6, "+2 ⇒ rank 6")
        XCTAssertEqual(euclideousDrumPlayedRank(intensityShift: -3), 1, "−3 ⇒ rank 1 (the INTENSITY floor)")
        XCTAssertEqual(euclideousDrumPlayedRank(intensityShift: 4), 8, "above 8 clamps to 8 (+4 ⇒ 8)")
        XCTAssertNil(euclideousDrumPlayedRank(intensityShift: -4), "below 1 ⇒ nil (the hit drops)")
    }

    // §3.4 — the role cycle: ghost → normal → accent → flam → roll → ghost.
    func testNextRole() {
        XCTAssertEqual([EuclideousDrumRole.ghost, .normal, .accent, .flam, .roll].map { euclideousDrumNextRole($0) }, [.normal, .accent, .flam, .roll, .ghost])
    }

    // §9 — the LADDER row frames: 8 equal cells inside the row, the DYN box 46 wide at the right.
    func testLadderRowFrames() {
        let f = euclideousLadderRowFrames(rowWidth: 363, rowHeight: 48, labelW: 50)
        XCTAssertEqual(f.cells.count, 8)
        XCTAssertEqual(f.dyn.width, 46)
        XCTAssertEqual(f.dyn.maxX, 363, accuracy: 0.01)
        XCTAssertGreaterThan(f.cells[0].width, 0)
        XCTAssertLessThanOrEqual(f.cells[7].maxX, f.dyn.minX - 6 + 0.01, "the last cell sits left of the DYN box + its 6-pt gap")
        XCTAssertEqual(f.cells[0].width, f.cells[7].width, accuracy: 0.01)
    }

    // §1.4 — APPLY TO ALL copies ladderRoles + dyn.
    func testApplyToAll() {
        var lines = (0..<4).map { _ in EuclidLine(noteSel: .all) }
        lines[0].laneMode = .drum; lines[0].ladderRoles = [.roll, .roll, .roll, .roll, .roll, .roll, .roll, .roll]; lines[0].dyn = 40
        euclideousApplyInputsToAll(&lines, from: 0)
        for i in 1..<4 { XCTAssertEqual(lines[i].ladderRoles, [.roll, .roll, .roll, .roll, .roll, .roll, .roll, .roll]); XCTAssertEqual(lines[i].dyn, 40) }
    }
}
