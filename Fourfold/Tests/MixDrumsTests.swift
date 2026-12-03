//  MixDrumsTests.swift — MIX DRUMS ferry (2026-12-03): the model (§1.1) + NUDGE's pure fn (§2.1).
//  Routing / VEL / GATE / NUDGE in the engine live in RouterTests (slice 3); the band layout + tiles
//  live in MixPanelV2Tests / MixDrumsLayoutTests (slices 4–5).

import XCTest

final class MixDrumsTests: XCTestCase {

    // §1.1 — riffNudge / stackNudge: nil ⇒ 0, clamped −20…+20.
    func testNudgeResolved() {
        let l = EuclidLine(noteSel: .all)
        XCTAssertEqual(l.riffNudgeResolved, 0, "nil ⇒ 0")
        XCTAssertEqual(l.stackNudgeResolved, 0)
        var set = l; set.riffNudge = 6; set.stackNudge = -4
        XCTAssertEqual(set.riffNudgeResolved, 6)
        XCTAssertEqual(set.stackNudgeResolved, -4)
        var hi = l; hi.riffNudge = 50; hi.stackNudge = -50
        XCTAssertEqual(hi.riffNudgeResolved, 20, "clamp high")
        XCTAssertEqual(hi.stackNudgeResolved, -20, "clamp low")
        XCTAssertEqual({ var e = l; e.riffNudge = 20; return e.riffNudgeResolved }(), 20)
        XCTAssertEqual({ var e = l; e.riffNudge = -20; return e.riffNudgeResolved }(), -20)
    }

    // §1.1 — round-trip: a saved nudge survives encode/decode; absent reads 0 (encode is synthesized).
    func testNudgeRoundTrips() throws {
        var l = EuclidLine(noteSel: .all); l.riffNudge = 6; l.stackNudge = -12
        let back = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(l))
        XCTAssertEqual(back.riffNudge, 6)
        XCTAssertEqual(back.stackNudge, -12)
        // a document from before this ferry (no keys) ⇒ nil ⇒ 0
        let bare = EuclidLine(noteSel: .all)
        let bareBack = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(bare))
        XCTAssertNil(bareBack.riffNudge)
        XCTAssertNil(bareBack.stackNudge)
        XCTAssertEqual(bareBack.riffNudgeResolved, 0)
    }

    // §2.1 — euclideousNudgeBeats: ms → beats at tempo. 1 ms = tempo/60/1000 beat.
    func testNudgeBeats() {
        XCTAssertEqual(euclideousNudgeBeats(ms: 0, tempo: 120), 0, accuracy: 1e-12, "0 ⇒ 0 (byte-identical)")
        XCTAssertEqual(euclideousNudgeBeats(ms: 6, tempo: 120), 6.0 / 1000 * 2, accuracy: 1e-12)   // 0.012
        XCTAssertEqual(euclideousNudgeBeats(ms: -6, tempo: 120), -(6.0 / 1000 * 2), accuracy: 1e-12)
        XCTAssertEqual(euclideousNudgeBeats(ms: 20, tempo: 60), 0.020, accuracy: 1e-12, "at 60 bpm 1 beat = 1 s ⇒ 20 ms = 0.02 beat")
        // tempo scales the beat offset linearly (a fixed ms is fewer beats at a slower tempo)
        XCTAssertEqual(euclideousNudgeBeats(ms: 10, tempo: 240), 2 * euclideousNudgeBeats(ms: 10, tempo: 120), accuracy: 1e-12)
    }

    // §2.1 — nudgedTime identity: the off shifts by the same amount, so the length is preserved.
    func testNudgedTimePreservesLength() {
        let on = 4.0, gate = 0.25, shift = euclideousNudgeBeats(ms: 6, tempo: 120)
        let on2 = euclideousNudgedTime(on, byBeats: shift)
        let off2 = euclideousNudgedTime(on + gate, byBeats: shift)
        XCTAssertEqual(off2 - on2, gate, accuracy: 1e-12, "length unchanged")
        XCTAssertEqual(on2 - on, shift, accuracy: 1e-12)
    }
}
