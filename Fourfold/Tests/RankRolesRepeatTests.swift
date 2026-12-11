//  RankRolesRepeatTests.swift — KIT CARD AND RANK ROLES (Paul 2026-12-10, boards J + K) §1 + §2: DOUBLE becomes REPEAT ×2–×4 on every lane
//  (one pass builder), and DRUM lanes walk their own roles (drumRole / drumRepeat) over the lit kit ranks. §12 tests 1–5.

import XCTest

final class RankRolesRepeatTests: XCTestCase {
    private func ranks(_ rs: [Int]) -> EuclideousLitOrder { var o = EuclideousLitOrder(); for r in rs { o.append(r - 1) }; return o }
    private func pass(_ lit: [Int], order: EuclideousOrderMode = .up, roles: [Int: EuclideousRankRole] = [:], repeats: [Int: Int] = [:]) -> [Int] {
        var rw: UInt16 = 0, pw: UInt16 = 0
        for (r, role) in roles { rw = euclideousRoleWordSet(rw, rank: r, role: role) }
        for (r, n) in repeats { pw = euclideousRepeatWordSet(pw, rank: r, count: n) }
        let rip = euclideousRowsRanksInPlay(litOrder: ranks(lit), bassOn: false)
        return euclideousRowsBuildPass(asc: rip.asc, added: rip.added, order: order, roles: rw, repeats: pw, passIndex: 0, lane: 0,
                                       shiftStart: 0, driftOn: false, driftStep: 1).array
    }

    // §12 test 1 — the pass builder with REPEAT: §1.6's examples; ×4 is four in a row; a pedal / BOUNCE never splits a REPEAT group.
    func testPassBuilderRepeat() {
        XCTAssertEqual(pass([1, 2, 3], roles: [2: .repeats]), [1, 2, 2, 3], "B2.10 holds as REPEAT ×2")
        XCTAssertEqual(pass([1, 2, 3], roles: [2: .repeats], repeats: [2: 3]), [1, 2, 2, 2, 3], "§1.6 A B B B C")
        XCTAssertEqual(pass([1, 3, 5, 6], roles: [1: .pedal, 5: .repeats]), [1, 3, 1, 5, 5, 1, 6], "§1.6 1 3 1 5 5 1 6")
        XCTAssertEqual(pass([1, 2, 3], roles: [2: .repeats], repeats: [2: 4]), [1, 2, 2, 2, 2, 3], "×4: four consecutive copies")
        XCTAssertEqual(pass([1, 6], roles: [1: .pedal, 6: .repeats], repeats: [6: 3]), [1, 6, 6, 6], "§1.2: with a pedal, REPEAT ×3 plays P 6 6 6")
        // never split, over every order, every count, with and without a pedal
        for order in EuclideousOrderMode.allCases where order != .shuffle {
            for n in 2...4 {
                for pedal in [0, 1] {
                    var roles: [Int: EuclideousRankRole] = [3: .repeats, 5: .returns]
                    if pedal == 1 { roles[1] = .pedal }
                    let p = pass([1, 2, 3, 5, 7], order: order, roles: roles, repeats: [3: n])
                    var i = 0, groups = 0
                    while i < p.count { if p[i] == 3 { var j = i; while j < p.count && p[j] == 3 { j += 1 }; XCTAssertEqual(j - i, n, "\(order) ×\(n) pedal \(pedal): a REPEAT group is whole in \(p)"); groups += 1; i = j } else { i += 1 } }
                    XCTAssertGreaterThan(groups, 0)
                }
            }
        }
        // the worst case fits the pass buffer: 7 ranks ×4 + a pedal under BOUNCE
        var roles: [Int: EuclideousRankRole] = [1: .pedal]; var reps: [Int: Int] = [:]
        for r in 2...8 { roles[r] = .repeats; reps[r] = 4 }
        let worst = pass(Array(1...8), order: .bounce, roles: roles, repeats: reps)
        XCTAssertEqual(worst.count, 7 * 4 + 5 * 4 + 12, "BOUNCE over 7 ×4 groups + a pedal before each of the 12 groups, nothing truncated")
    }

    // §12 test 2 — decode: a stored DOUBLE (role raw 1, no count word) reads as REPEAT ×2; nothing else changes.
    func testStoredDoubleDecodesAsRepeatTwo() throws {
        var l = EuclidLine()
        l.notesRankRoles = UInt16(1) << 4   // rank 3 = raw 1 (the old DOUBLE)
        let back = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l))
        XCTAssertEqual(back.notesRankRole(3), .repeats); XCTAssertEqual(back.notesRankRepeat(3), 2)
        XCTAssertNil(back.notesRankRepeats, "no count stored ⇒ ×2, and nothing is written")
        XCTAssertEqual(back, l, "nothing else changes")
        XCTAssertEqual(EuclideousRankRole.repeats.label, "REPEAT")
    }

    // §12 test 3 — the REPEAT row's taps: unlit → lit ×2; ×2 → ×3 → ×4 → off with the role kept; another role → ×2. Each tap is ONE document change
    // (the page routes every pop-up tap through `editStep(lane, true)` — a new checkpoint burst per tap ⇒ one undo step each).
    func testRepeatTaps() {
        var l = EuclidLine(noteSel: .all)
        if l.litOrderResolved.contains(3) { euclideousToggleLitPosition(&l, position: 3) }
        var states = [l]
        func tap(_ role: EuclideousRankRole) { euclideousRanksPopupCellTap(&l, rank: 4, role: role); XCTAssertNotEqual(l, states.last, "each tap changes the document (one undo step)"); states.append(l) }
        tap(.repeats)
        XCTAssertTrue(l.litOrderResolved.contains(3)); XCTAssertEqual(l.notesRankRole(4), .repeats); XCTAssertEqual(l.notesRankRepeat(4), 2)
        tap(.repeats); XCTAssertEqual(l.notesRankRepeat(4), 3)
        tap(.repeats); XCTAssertEqual(l.notesRankRepeat(4), 4)
        tap(.repeats)
        XCTAssertFalse(l.litOrderResolved.contains(3), "a tap at ×4 turns the rank off")
        XCTAssertEqual(l.notesRankRole(4), .repeats); XCTAssertEqual(l.notesRankRepeat(4), 4, "its role kept as REPEAT ×4")
        tap(.repeats); XCTAssertEqual(l.notesRankRepeat(4), 2, "an unlit rank's REPEAT cell lights it at ×2")
        tap(.returns); XCTAssertEqual(l.notesRankRole(4), .returns)
        tap(.repeats); XCTAssertEqual(l.notesRankRole(4), .repeats); XCTAssertEqual(l.notesRankRepeat(4), 2, "from another role ⇒ ×2")
        // the pure decision
        XCTAssertEqual(euclideousRanksPopupTapAction(lit: true, current: .once, count: 4, tapped: .once), .turnOff, "§C2.5 stands for the other rows")
        XCTAssertEqual(euclideousRanksPopupTapAction(lit: true, current: .repeats, count: 3, tapped: .repeats), .stepRepeat(4))
    }

    // §1.5 the rank bar: REPEAT draws its count, 1.5 apart, centred — ×2 18 %, ×3 12 %, ×4 9 %.
    func testRankBarDrawsTheRepeatCount() {
        func seg(_ n: Int) -> [EuclideousRankBarSeg] { euclideousRankBarSegments(role: .repeats, lit: true, width: 100, repeatCount: n) }
        XCTAssertEqual(seg(2).map(\.w), [18, 18]); XCTAssertEqual(seg(3).map(\.w), [12, 12, 12]); XCTAssertEqual(seg(4).map(\.w), [9, 9, 9, 9])
        for n in 2...4 {
            let s = seg(n)
            XCTAssertEqual(s.first!.x, 100 - (s.last!.x + s.last!.w), accuracy: 1e-9, "×\(n) centred")
            for i in 1..<s.count { XCTAssertEqual(s[i].x - (s[i - 1].x + s[i - 1].w), 1.5, accuracy: 1e-9, "×\(n) 1.5 apart") }
        }
        XCTAssertEqual(euclideousRankBarSegments(role: .repeats, lit: false, width: 100, repeatCount: 4).count, 1, "unlit ⇒ the ONCE shape")
    }

    // §12 test 4 — DRUM pass with Paul's kit: lit 1, 3, 6; rank 1 REPEAT ×3, rank 3 RETURN, UP ⇒ 51 51 51 54 61 54, one note per target;
    // with rank 3 PEDAL instead ⇒ 54 51 51 51 54 61.
    func testDrumPassWithPaulsKit() {
        let kit: [UInt8] = [51, 51, 54, 56, 58, 61, 66, 56]
        var l = EuclidLine(); l.laneMode = .drum; l.drumPool = kit
        l.drumPoolLit = [true, false, true, false, false, true, false, false]
        l.setDrumRankRole(1, .repeats); l.setDrumRankRepeat(1, 3); l.setDrumRankRole(3, .returns)
        func notes(_ l: EuclidLine, _ n: Int) -> [Int] {
            (0..<n).map { Int(euclideousDrumStackNote(lit: l.drumPoolLit!, pool: kit, orderChain: nil, shiftStart: 0, driftOn: false, driftStep: 1,
                                                      roles: l.drumRole ?? 0, repeats: l.drumRepeat ?? 0, lane: 0, step: Int64($0))) }
        }
        XCTAssertEqual(notes(l, 12), [51, 51, 51, 54, 61, 54, 51, 51, 51, 54, 61, 54])
        l.setDrumRankRole(3, .pedal)
        XCTAssertEqual(notes(l, 6), [54, 51, 51, 51, 54, 61])
        // §2.6 one lit rank ⇒ every entry is that rank, whatever its role
        var one = l; one.drumPoolLit = [false, false, false, false, false, true, false, false]; one.setDrumRankRole(6, .repeats); one.setDrumRankRepeat(6, 4)
        XCTAssertEqual(Set(notes(one, 9)), [61])
        // the display note / FILL's 2ND read the same pass (step 0)
        XCTAssertEqual(euclideousDrumStackDisplayNote(line: l, lane: 0), 54)
    }

    // §12 test 5 — separate storage: DRUM roles and melodic roles survive DRUM → MELODIC → DRUM unchanged.
    func testDrumAndMelodicRolesAreSeparate() throws {
        var l = EuclidLine(); l.laneMode = .drum
        l.setDrumRankRole(2, .pedal); l.setDrumRankRole(4, .repeats); l.setDrumRankRepeat(4, 4)
        l.setNotesRankRole(5, .returns); l.setNotesRankRole(6, .repeats); l.setNotesRankRepeat(6, 3)
        let before = (l.drumRole, l.drumRepeat, l.notesRankRoles, l.notesRankRepeats)
        var lines = [l, EuclidLine(), EuclidLine(), EuclidLine()]
        lines = euclideousSetSessionMode(lines, drum: false)
        lines = euclideousSetSessionMode(lines, drum: true)
        let back = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(lines[0]))
        XCTAssertEqual(back.drumRole, before.0); XCTAssertEqual(back.drumRepeat, before.1)
        XCTAssertEqual(back.notesRankRoles, before.2); XCTAssertEqual(back.notesRankRepeats, before.3)
        XCTAssertEqual(back.drumRankRole(2), .pedal); XCTAssertEqual(back.drumRankRepeat(4), 4); XCTAssertEqual(back.notesRankRepeat(6), 3)
        // §B1.2 within drumRole: one PEDAL
        var p = back; p.setDrumRankRole(7, .pedal)
        XCTAssertEqual(p.drumRankRole(2), .once); XCTAssertEqual(p.drumRankRole(7), .pedal)
        XCTAssertEqual(p.notesRankRole(5), .returns, "the melodic set is untouched")
    }

    // §10.5 the DRUM pop-up tap writes drumRole / drumRepeat / drumPoolLit through the shared lit toggle.
    func testDrumPopupTapWritesTheDrumFields() {
        var l = EuclidLine(); l.laneMode = .drum; l.drumPool = [51, 51, 54, 56, 58, 61, 66, 56]
        l.drumPoolLit = [true, false, false, false, false, false, false, false]
        euclideousDrumRanksPopupCellTap(&l, lane: 0, template: nil, rank: 3, role: .repeats)
        XCTAssertEqual(l.drumPoolLit?[2], true); XCTAssertEqual(l.drumRankRole(3), .repeats); XCTAssertEqual(l.drumRankRepeat(3), 2)
        euclideousDrumRanksPopupCellTap(&l, lane: 0, template: nil, rank: 3, role: .repeats); XCTAssertEqual(l.drumRankRepeat(3), 3)
        XCTAssertNil(l.notesRankRoles, "the melodic roles are not written"); XCTAssertNil(l.notesRankRepeats)
        euclideousDrumToggleLit(&l, lane: 0, template: nil, rank: 3)
        XCTAssertEqual(l.drumPoolLit?[2], false); XCTAssertEqual(l.drumRankRole(3), .repeats, "§8.5 a rank that comes back on keeps its drumRole")
    }

    // KIT GRID STARTS KIT (Paul 2026-12-11): a kit-grid tap on a lane whose PLAY KIT is stopped starts it — like a STACK tap on a melodic lane.
    func testKitGridTapStartsPlayKit() {
        func drumLane(swapOn: Bool?, notesOn: Bool?) -> EuclidLine {
            var l = EuclidLine(); l.laneMode = .drum; l.drumPool = [51, 51, 54, 56, 58, 61, 66, 56]
            l.drumPoolLit = [true, false, false, false, false, false, false, false]; l.swapOn = swapOn; l.notesOn = notesOn
            return l
        }
        for (sw, no) in [(nil, nil), (false, true), (true, false), (false, false)] as [(Bool?, Bool?)] {
            var l = drumLane(swapOn: sw, notesOn: no)
            euclideousDrumToggleLit(&l, lane: 0, template: nil, rank: 3)
            XCTAssertEqual(l.drumPoolLit?[2], true)
            XCTAssertTrue(l.swapOnResolved && l.notesOnResolved, "lighting a kit drum starts PLAY KIT (swapOn \(String(describing: sw)), notesOn \(String(describing: no)))")
            var u = drumLane(swapOn: sw, notesOn: no)
            euclideousDrumToggleLit(&u, lane: 0, template: nil, rank: 1)
            XCTAssertTrue(u.swapOnResolved && u.notesOnResolved, "any kit-grid tap starts it, as a melodic STACK tap does")
        }
        // already playing ⇒ only the lit changes (a stored nil notesOn stays nil)
        var on = drumLane(swapOn: true, notesOn: nil); let before = on
        euclideousDrumToggleLit(&on, lane: 0, template: nil, rank: 3)
        var expect = before; expect.drumPoolLit = [true, false, true, false, false, false, false, false]
        XCTAssertEqual(on, expect)
        // the pop-up shares the writer
        var p = drumLane(swapOn: false, notesOn: false); p.enabled = false
        euclideousDrumRanksPopupCellTap(&p, lane: 0, template: nil, rank: 3, role: .once)
        XCTAssertTrue(p.swapOnResolved && p.notesOnResolved)
        XCTAssertEqual(p.enabled, false, "the lane's own PLAY/STOP is not touched (the melodic tap doesn't either)")
        // the melodic rule it mirrors
        var m = EuclidLine(); m.notesOn = false
        euclideousToggleLitPosition(&m, position: 2)
        XCTAssertTrue(m.notesOnResolved)
    }
}
