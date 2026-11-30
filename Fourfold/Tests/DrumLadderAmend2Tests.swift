//  DrumLadderAmend2Tests.swift — DRUM LADDER AMENDMENT 2 (2026-11-30): the pure rise-velocity + lonely-demote + 1/32-spacing fns (§0/§2.1/§3.1).
//  The ENGINE behaviour (fixed 1/32 spacing, RATCH replacement, two-strike output) is in DrumEngineTests (slice 3); the by-ear result is device-owed.

import XCTest

final class DrumLadderAmend2Tests: XCTestCase {

    // §1.1 — a roll's two strikes are a fixed 1/32 note (0.125 beat) apart, locked to tempo.
    func testRollSpacingIsAFixed32nd() {
        XCTAssertEqual(euclideousDrumRollSpacingBeats, 0.125, accuracy: 1e-9)
    }

    // §2.1 — the rise: strike 0 of 2 is 60 %, strike 1 of 2 is 100 % (the ferry's worked examples).
    func testRise() {
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 100, i: 0, n: 2), 60)
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 100, i: 1, n: 2), 100)
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 35,  i: 0, n: 2), 21)   // round(35·0.6) = round(21) = 21
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 35,  i: 1, n: 2), 35)
    }

    // §2.1 — floored at 1 (never a 0-velocity, i.e. never silent); n ≤ 1 passes the velocity through.
    func testRiseEdges() {
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 1, i: 0, n: 2), 1, "round(1·0.6)=1, not 0")
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 100, i: 0, n: 1), 100, "n=1 ⇒ unchanged")
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 100, i: 0, n: 0), 100, "n<1 ⇒ unchanged")
        // the formula generalises past n=2 (unused today, but correct): strike 0 of 3 is 60 %, strike 2 of 3 is 100 %.
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 100, i: 0, n: 3), 60)
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 100, i: 1, n: 3), 80)
        XCTAssertEqual(euclideousDrumRollStrikeVel(roleVel: 100, i: 2, n: 3), 100)
    }

    // §3.1 — a FLAM/ROLL demotes to ACCENT when the next hit is MORE than 2 steps away; holds at ≤ 2.
    func testLonelyDemote() {
        XCTAssertEqual(euclideousDrumRoleSounds(.roll, nextHitSteps: 1), .roll, "next hit one step away ⇒ still a roll")
        XCTAssertEqual(euclideousDrumRoleSounds(.roll, nextHitSteps: 2), .roll, "exactly 2 steps ⇒ still a roll")
        XCTAssertEqual(euclideousDrumRoleSounds(.roll, nextHitSteps: 3), .accent, "> 2 steps ⇒ a clean accent")
        XCTAssertEqual(euclideousDrumRoleSounds(.flam, nextHitSteps: 5.5), .accent, "a lonely flam demotes too")
        XCTAssertEqual(euclideousDrumRoleSounds(.flam, nextHitSteps: 2), .flam)
    }

    // §3.1 — only FLAM/ROLL are affected; the other roles pass through at any gap.
    func testOtherRolesUntouched() {
        for r: EuclideousDrumRole in [.ghost, .normal, .accent] {
            XCTAssertEqual(euclideousDrumRoleSounds(r, nextHitSteps: 99), r)
            XCTAssertEqual(euclideousDrumRoleSounds(r, nextHitSteps: 0.5), r)
        }
    }
}
