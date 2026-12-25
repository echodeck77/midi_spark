//  SessionLogTests.swift — LOADED LANES PLAY (ferry 2026-12-24) §2.5: the line in the device log for every session load and every transport start. The real audio unit, no view.

import XCTest

final class SessionLogTests: XCTestCase {
    private let chord: [UInt8] = [62, 65, 69]
    /// A look every half second of music, as the audio unit's timer takes.
    private func play(_ h: SessionHost, to beat: Double) { while h.clock.beat < beat - 1e-9 { h.play(to: min(beat, h.clock.beat + 1), frames: 512); h.au.logLanes() } }
    private func stand(_ h: SessionHost) { h.stop(512); h.au.logLanes() }

    func testOneLineForEveryLoadAndOneForEveryStart() {
        let h = SessionHost(); SessionHost.turn(); stand(h); stand(h)
        XCTAssertEqual(h.au.laneLog.recent, ["LANES load 1, document/engine: 1 RIFF on/on STACK off/off · 2 RIFF on/on STACK off/off · 3 RIFF on/on STACK off/off · 4 RIFF on/on STACK off/off; 0 mismatches"], "the session a new instance starts with")
        var d = SessionDocs.fourLanes(), l = d.euclideousLinesResolved; l[2].notesOn = false; d.euclideousLines = l
        h.load(d); h.au.logLanes()
        XCTAssertEqual(h.au.laneLog.recent.count, 1, "the engine has not run since the load: nothing to say yet")
        SessionHost.turn(); stand(h); stand(h)
        let lanes = "document/engine: 1 RIFF on/on STACK on/on · 2 RIFF on/on STACK on/on · 3 RIFF on/on STACK off/off · 4 RIFF on/on STACK on/on; 0 mismatches"
        XCTAssertEqual(Array(h.au.laneLog.recent.dropFirst()), ["LANES load 2, \(lanes)"])
        h.hold(chord); h.clock.locate(0); play(h, to: 12); stand(h); h.clock.locate(0); play(h, to: 4)
        XCTAssertEqual(Array(h.au.laneLog.recent.dropFirst(2)), ["LANES start 1, \(lanes)", "LANES start 2, \(lanes)"], "every part was heard in the first run")
        h.load(SessionDocs.fourLanes(drum: true)); SessionHost.turn(); play(h, to: 6)
        XCTAssertEqual(Array(h.au.laneLog.recent.dropFirst(4)), ["LANES load 3, document/engine: 1 DRUM on/on KIT on/on · 2 DRUM on/on KIT on/on · 3 DRUM on/on KIT on/on · 4 DRUM on/on KIT on/on; 0 mismatches"], "loaded while running")
    }
    /// What the line is for: a lane that is drawn on and silent is named at the next start, with what silences it where no control shows that.
    func testALaneThatStayedSilentIsNamed() {
        let h = SessionHost(); var d = SessionDocs.fourLanes(), l = d.euclideousLinesResolved
        l[3].enabled = false; l[1].muteCells16 = 0; l[1].muteUnit = 0; d.euclideousLines = l
        h.load(d); SessionHost.turn(); h.hold(chord); stand(h); h.clock.locate(0); play(h, to: 12); stand(h); h.clock.locate(0); play(h, to: 1)
        XCTAssertEqual(h.au.laneLog.recent.last, "LANES start 2, document/engine: 1 RIFF on/on STACK on/on · 2 RIFF on/on STACK on/on (it has mute cells) · 3 RIFF on/on STACK on/on · 4 RIFF on/on STACK on/on (the lane's own PLAY off/off); "
                       + "0 mismatches; on all through the run before and never heard: 2 RIFF, 2 STACK, 4 RIFF, 4 STACK")
    }
    /// Every document of the corpus and every factory preset: once the engine has it, the two sides say the same.
    func testTheTwoSidesAgreeOnEveryDocument() {
        let h = SessionHost(); var count = 0, mixed = Set<UInt16>()
        func same(_ name: String) {
            SessionHost.turn(); h.stop(64); count += 1
            let engine = h.au.kernelDiagnostics().lanePlay, document = fourfoldLanePlay(h.au.uiSceneDocument().euclideousLinesResolved)
            XCTAssertEqual(engine, document, name); mixed.insert(engine)
        }
        for c in HardeningCorpus.all { h.load(c.make()); same(c.name) }
        for name in h.au.factoryPresetNames() { h.au.loadFactoryPreset(named: name); same(name) }
        for seed in 1...200 { h.load(SessionDocs.random(UInt64(seed))); same("random \(seed)") }
        XCTAssertGreaterThan(mixed.count, 30, "the documents say too little that differs"); print("INFO \(count) documents, \(mixed.count) different words")
    }
    func testAMismatchIsCounted() {
        let lines = SessionDocs.fourLanes().euclideousLinesResolved
        var log = FourfoldLaneLog(), d = KernelDiag()
        d.lanePlay = fourfoldLanePlay(lines) & ~0b0000_0100_0011_0000; d.documentLoad = 1; d.renderCount = 9
        XCTAssertEqual(log.look(d, strikes: 0, loads: 1, lines: lines), ["LANES load 1, document/engine: 1 RIFF on/on STACK on/on · 2 RIFF on/on STACK on/on · 3 RIFF on/off STACK on/off (the lane's own PLAY on/off) · 4 RIFF on/on STACK on/on; 3 mismatches"])
        XCTAssertEqual(log.look(d, strikes: 0, loads: 1, lines: lines), [])
    }
}
