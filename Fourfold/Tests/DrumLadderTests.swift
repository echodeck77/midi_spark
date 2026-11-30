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

    // §5.4 — rank choice.
    func testRankChoice() {
        // stack only ⇒ the stack's ranks (clamped to 8, <1 dropped)
        XCTAssertEqual(euclideousDrumRankChoice(riffOn: false, notesOn: true, riffRank: 0, stackRanks: [2, 5, 7]), [2, 5, 7])
        // riff only ⇒ the riff's rank
        XCTAssertEqual(euclideousDrumRankChoice(riffOn: true, notesOn: false, riffRank: 4, stackRanks: []), [4])
        // both ⇒ stack + shift(riff), highest wins. riff rank 8 ⇒ shift +3: {2,5,7}→{5,8,10→8} ⇒ highest 8
        XCTAssertEqual(euclideousDrumRankChoice(riffOn: true, notesOn: true, riffRank: 8, stackRanks: [2, 5, 7]), [8])
        // both, riff rank 1 ⇒ shift −3: {2,5,7}→{-1 drop, 2, 4} ⇒ highest 4
        XCTAssertEqual(euclideousDrumRankChoice(riffOn: true, notesOn: true, riffRank: 1, stackRanks: [2, 5, 7]), [4])
        // both, a shift that drops every stack rank below 1 ⇒ silence
        XCTAssertEqual(euclideousDrumRankChoice(riffOn: true, notesOn: true, riffRank: 1, stackRanks: [1, 2]), [])  // 1-3=-2 drop, 2-3=-1 drop
        // neither ⇒ nothing
        XCTAssertEqual(euclideousDrumRankChoice(riffOn: false, notesOn: false, riffRank: 4, stackRanks: [2]), [])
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
