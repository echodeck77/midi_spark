//  ReelKeepTests.swift — REEL redesign Phase 4 slice 4a: the pure KEEP model + naming + list ops.

import XCTest

final class ReelKeepTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_700_000_000)   // a fixed instant for stable stamps
    private var stamp: String { reelExportStamp(date, timeZone: TimeZone(identifier: "UTC")!) }

    func testBarLabel() {
        XCTAssertEqual(reelKeepBarLabel(startBeat: 0, endBeat: 16, beatsPerBar: 4), "1\u{2013}4")
        XCTAssertEqual(reelKeepBarLabel(startBeat: 16, endBeat: 20, beatsPerBar: 4), "5", "a one-bar keep shows a single bar number")
        XCTAssertEqual(reelKeepBarLabel(startBeat: 32, endBeat: 64, beatsPerBar: 4), "9\u{2013}16")
    }

    func testAutoName() {
        let n = reelKeepName(startBeat: 0, endBeat: 16, beatsPerBar: 4, at: date, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertTrue(n.hasPrefix("Keep "), "named 'Keep · bars … · time'")
        XCTAssertTrue(n.contains("bars 1\u{2013}4"))
        XCTAssertTrue(n.contains(stamp.split(separator: " ").last.map(String.init)!), "carries the HH-MM-SS")
    }

    func testAddAndDedup() {
        var keeps: [ReelKeep] = []
        keeps = reelAddKeep(keeps, startBeat: 0, endBeat: 16, beatsPerBar: 4, at: date)
        XCTAssertEqual(keeps.count, 1)
        XCTAssertEqual(keeps[0].startBeat, 0); XCTAssertEqual(keeps[0].endBeat, 16)
        keeps = reelAddKeep(keeps, startBeat: 0.1, endBeat: 15.9, beatsPerBar: 4, at: date)   // within half a bar of the first → duplicate
        XCTAssertEqual(keeps.count, 1, "a near-identical range is not added twice")
        keeps = reelAddKeep(keeps, startBeat: 16, endBeat: 32, beatsPerBar: 4, at: date)       // a distinct range
        XCTAssertEqual(keeps.count, 2)
        keeps = reelAddKeep(keeps, startBeat: 40, endBeat: 40, beatsPerBar: 4, at: date)        // empty range
        XCTAssertEqual(keeps.count, 2, "an empty range is ignored")
    }

    func testRemove() {
        let keeps = [ReelKeep(startBeat: 0, endBeat: 16, name: "a"), ReelKeep(startBeat: 16, endBeat: 32, name: "b")]
        XCTAssertEqual(reelRemoveKeep(keeps, at: 0), [ReelKeep(startBeat: 16, endBeat: 32, name: "b")])
        XCTAssertEqual(reelRemoveKeep(keeps, at: 5), keeps, "out of range → unchanged")
    }

    func testExportFileName() {
        XCTAssertEqual(reelKeepExportFileName(stamp: "2026-11-16 14-52-07", startBeat: 0, endBeat: 16, beatsPerBar: 4, label: "All"),
                       "Fourfold 2026-11-16 14-52-07 bars 1\u{2013}4 All.mid")
    }

    func testCodableRoundTrip() throws {
        let k = ReelKeep(startBeat: 4, endBeat: 36, name: "Keep · bars 2–9 · 10-00-00")
        let data = try JSONEncoder().encode(k)
        XCTAssertEqual(try JSONDecoder().decode(ReelKeep.self, from: data), k)
    }

    // The session field is additive-Optional: nil resolves to an empty list, so an old document is unchanged.
    func testPluginStateDefaultsEmpty() {
        XCTAssertEqual(PluginState(machines: [], scenes: [SceneState.empty()]).reelKeepsResolved, [])
    }
    func testADamagedKeepCostsNeitherTheSessionNorThePage() throws {                       // review 2026-12-24, 7: one bad number in one keep made the whole session unreadable, and an enormous one crashed the page each time it opened
        let good = #"{"startBeat":16,"endBeat":32,"name":"k","tape":7}"#
        for junk in [#"{"startBeat":0,"endBeat":4,"name":"x","tape":-1}"#, #"{"startBeat":0,"endBeat":4,"name":"x","tape":4294967296}"#, #"{"startBeat":0,"endBeat":4}"#, #"{"startBeat":1e17,"endBeat":2e17,"name":"x"}"#, #"{"startBeat":0,"endBeat":1e300,"name":"x"}"#, #"{"startBeat":-8,"endBeat":4,"name":"x"}"#, #"{"startBeat":"a","endBeat":4,"name":3}"#, "7", "null"] {
            let json = String(decoding: try JSONEncoder().encode(PluginState.makeInit()), as: UTF8.self).dropLast() + ",\"reelKeeps\":[\(good),\(junk)]}"
            let d = try XCTUnwrap(try? JSONDecoder().decode(PluginState.self, from: Data(json.utf8)), "the session opens: \(junk)")
            XCTAssertEqual(d.reelKeepsResolved.first, ReelKeep(startBeat: 16, endBeat: 32, name: "k", tape: 7)); XCTAssertLessThanOrEqual(d.reelKeepsResolved.count, 2)
            for k in d.reelKeepsResolved { let l = reelKeepLoop(startBeat: k.startBeat, endBeat: k.endBeat, session: ReelSession(firstBar: 0, bars: 9), barBeats: 0.25); XCTAssertTrue((0...8).contains(l.startBar) && (1...ReelLoopLimits.maxBars).contains(l.bars)); XCTAssertLessThan(k.endBeat * 960, 1e10) }
        }
    }
    func testAKeepIsOfTheTapeItWasMadeOn() throws {                            // REEL PAGE §6.6: in AUM the keeps come back with a session and their tape does not
        let now = Date(), a = reelAddKeep([], startBeat: 32, endBeat: 64, beatsPerBar: 4, at: now, tape: 7)
        XCTAssertEqual(a[0].tape, 7); XCTAssertEqual(reelAddKeep(a, startBeat: 32, endBeat: 64, beatsPerBar: 4, at: now, tape: 7).count, 1); XCTAssertEqual(reelAddKeep(a, startBeat: 32, endBeat: 64, beatsPerBar: 4, at: now, tape: 8).count, 2, "the same bars of another tape are other bars")
        XCTAssertTrue(reelKeepIsOf(a[0], tape: 7, lasts: false)); XCTAssertFalse(reelKeepIsOf(a[0], tape: 8, lasts: true))
        let old = try JSONDecoder().decode(ReelKeep.self, from: Data("{\"startBeat\":32,\"endBeat\":64,\"name\":\"x\"}".utf8)); XCTAssertNil(old.tape, "one from before tapes had ids"); XCTAssertTrue(reelKeepIsOf(old, tape: 7, lasts: true), "in the app it is the one tape there has been"); XCTAssertFalse(reelKeepIsOf(old, tape: 7, lasts: false))
        XCTAssertEqual(reelAddKeep([old], startBeat: 32, endBeat: 64, beatsPerBar: 4, at: now, tape: 7, lasts: true).count, 1); XCTAssertEqual(reelAddKeep([old], startBeat: 32, endBeat: 64, beatsPerBar: 4, at: now, tape: 7, lasts: false).count, 2, "in AUM a keep that outlived its tape does not stand in the way of a new one")
        XCTAssertEqual(try JSONDecoder().decode(ReelKeep.self, from: JSONEncoder().encode(a[0])), a[0]); XCTAssertFalse(String(decoding: try JSONEncoder().encode(old), as: UTF8.self).contains("tape"))
    }
}
