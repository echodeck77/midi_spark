//  DrumResetsStorageTests.swift — RESETS IN DRUM MODE §2.0 (Paul 2026-12-11): DRUM and MELODIC resets are stored independently.
//  The nine restart fields are always the CURRENT mode's set; the other waits in `restartStash`; `setLaneModeSwappingResets` is the one writer.

import XCTest

final class DrumResetsStorageTests: XCTestCase {
    private func melodicLane() -> EuclidLine {
        var l = EuclidLine(); l.laneMode = .melodic
        l.restartRhythmBars = [4]; l.restartRhythmUnit = .riff; l.restartRhythmOn = true
        l.restartMelodyPasses = [2]; l.restartMelodyUnit = .pass; l.restartMelodyOn = true
        return l
    }

    // Copy-once: a lane never separated carries its set into the new mode (a session keeps its sound); RIFF becomes BAR on entering DRUM.
    func testFirstSwitchCopiesAndDrumDropsRiff() {
        var l = melodicLane()
        l.setLaneModeSwappingResets(.drum)
        XCTAssertEqual(l.restartRhythmBars, [4]); XCTAssertEqual(l.restartRhythmUnit, .bar, "RIFF → BAR, same counts")
        XCTAssertEqual(l.restartMelodyPasses, [2]); XCTAssertEqual(l.restartMelodyUnit, .pass)
        XCTAssertEqual(l.restartStash?.drum, false); XCTAssertEqual(l.restartStash?.fields.rhythmUnit, .riff, "the melodic set is kept as it was")
    }

    // Independence: edits in one mode never reach the other, across any number of switches.
    func testEditsStayInTheirMode() {
        var l = melodicLane()
        l.setLaneModeSwappingResets(.drum)
        l.restartRhythmBars = [8]; l.restartMelodyPasses = [3]; l.restartMelodyUnit = .hit   // DRUM edits
        l.setLaneModeSwappingResets(.melodic)
        XCTAssertEqual(l.restartRhythmBars, [4]); XCTAssertEqual(l.restartRhythmUnit, .riff); XCTAssertEqual(l.restartMelodyPasses, [2]); XCTAssertEqual(l.restartMelodyUnit, .pass)
        l.restartRhythmBars = nil; l.restartRhythmOn = nil   // MELODIC edit: clear its rhythm reset
        l.setLaneModeSwappingResets(.drum)
        XCTAssertEqual(l.restartRhythmBars, [8]); XCTAssertEqual(l.restartMelodyPasses, [3]); XCTAssertEqual(l.restartMelodyUnit, .hit)
        l.setLaneModeSwappingResets(.melodic)
        XCTAssertNil(l.restartRhythmBars); XCTAssertEqual(l.restartMelodyPasses, [2])
    }

    // Same-side writes swap nothing (a stored KIT is DRUM; MELODIC → MELODIC).
    func testSameModeWritesSwapNothing() {
        var l = melodicLane(); l.setLaneModeSwappingResets(.melodic)
        XCTAssertNil(l.restartStash)
        l.setLaneModeSwappingResets(.drum); let after = (l.restartFields, l.restartStash)
        l.setLaneModeSwappingResets(.kit)
        XCTAssertEqual(l.restartFields, after.0); XCTAssertEqual(l.restartStash, after.1)
    }

    // The session switch (the header DRUM | MELODIC) goes through the one writer on every lane.
    func testSessionSwitchSwapsEveryLane() {
        var lines = (0..<4).map { _ in melodicLane() }
        lines = euclideousSetSessionMode(lines, drum: true)
        for i in 0..<4 { lines[i].restartRhythmBars = [UInt8([1, 2, 3, 6][i])] }
        lines = euclideousSetSessionMode(lines, drum: false)
        XCTAssertTrue(lines.allSatisfy { $0.restartRhythmBars == [4] && $0.restartRhythmUnit == .riff })
        lines = euclideousSetSessionMode(lines, drum: true)
        XCTAssertEqual(lines.map { $0.restartRhythmBars ?? [] }, [[1], [2], [3], [6]])
    }

    // Save / load keeps both sets; a saved DRUM lane holding a RIFF unit (a pre-ferry document) loads as BAR.
    func testRoundTripAndLoadNormalisation() throws {
        var l = melodicLane(); l.setLaneModeSwappingResets(.drum); l.restartMelodyPasses = [5]; l.restartMelodyUnit = .hit
        let back = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l))
        XCTAssertEqual(back.restartFields, l.restartFields); XCTAssertEqual(back.restartStash, l.restartStash)
        var old = EuclidLine(); old.laneMode = .drum; old.restartRhythmBars = [2]; old.restartRhythmUnit = .riff; old.restartRhythmSource = 3
        let loaded = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(loaded.restartRhythmUnit, .bar); XCTAssertNil(loaded.restartRhythmSource); XCTAssertEqual(loaded.restartRhythmBars, [2])
        var mel = EuclidLine(); mel.laneMode = .melodic; mel.restartRhythmUnit = .riff
        XCTAssertEqual(try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(mel)).restartRhythmUnit, .riff, "melodic RIFF untouched")
    }

    // A pre-ferry document (no stash key) and a garbled stash both decode to nil without failing the lane.
    func testTolerantDecode() throws {
        let plain = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(EuclidLine()))
        XCTAssertNil(plain.restartStash)
        var obj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(EuclidLine())) as! [String: Any]
        obj["restartStash"] = ["drum": "yes"]
        let g = try JSONDecoder().decode(EuclidLine.self, from: JSONSerialization.data(withJSONObject: obj))
        XCTAssertNil(g.restartStash)
    }
}
