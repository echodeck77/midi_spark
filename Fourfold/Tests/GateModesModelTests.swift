//  GateModesModelTests.swift — GATE ABS | REL AND OFF (Docs/ferry-gate-relative.md) §6 tests 2–7 and 24: the model and its pure functions.

import XCTest

final class GateModesModelTests: XCTestCase {
    private let parts = EuclideousGatePart.allCases
    private func gold(_ d: PluginState) -> [EuclidLine] { d.machines.first { $0.machineID == "gold" }?.paramsA.euclidLinesForEditing() ?? [] }
    private func modeless(_ l: EuclidLine) -> Bool { parts.allSatisfy { l.gateMode($0) == nil && l[keyPath: EuclideousGateModeKeys.of($0).velOff] == nil } }
    private func json(_ s: PluginState) throws -> String { String(decoding: try XCTUnwrap(PresetStore.encode(s)), as: UTF8.self) }
    private let newKeys = ["GateMode", "GateShortMs", "GateLongMs", "GateShortPct", "GateLongPct", "VelOff"]
    private func rows(_ m: EuclideousGateMode, _ s: Double, _ l: Double, flip: Bool = false) -> [Double] { (1...4).map { euclideousGateModeLength(m, level: $0, flip: flip, short: s, long: l) } }
    private func close(_ a: [Double], _ b: [Double], _ tol: Double, _ msg: String = "") { XCTAssertEqual(a.count, b.count); for (x, y) in zip(a, b) { XCTAssertEqual(x, y, accuracy: tol, msg) } }

    // MARK: 2 — nothing saved gets a mode

    func testOldMaterialHasNoMode() throws {
        XCTAssertTrue(modeless(EuclidLine())); XCTAssertTrue(modeless(EuclidLine(noteSel: .all)))
        XCTAssertTrue(PluginState.makeInit().euclideousLinesResolved.allSatisfy(modeless), "makeInit also resolves an untouched SAVED session")
        for p in EuclideousPresets.roster { XCTAssertTrue(p.make().euclideousLinesResolved.allSatisfy(modeless), p.name) }
    }
    func testOpeningAndSavingAnOldDocumentWritesNothingNew() throws {
        for (n, d) in GateModesAsSavedTests.fixtures {
            let once = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d)))), out = try json(once)
            for k in newKeys { XCTAssertFalse(out.contains(k + "\""), "\(n) gained \(k)") }
            let a = gold(d), b = gold(once); XCTAssertEqual(a.count, 4)
            for (x, y) in zip(a, b) { for p in parts { XCTAssertEqual(x.gateWalk(p).short, y.gateWalk(p).short, n); XCTAssertEqual(x.gateWalk(p).long, y.gateWalk(p).long, n) }
                XCTAssertEqual([x.riffVelLevel, x.riffVelAccent, x.stackVelLevel, x.drumVelLevel, x.kitVelLevel], [y.riffVelLevel, y.riffVelAccent, y.stackVelLevel, y.drumVelLevel, y.kitVelLevel], n) }
        }
        var l = EuclidLine(); l.riffVelLevel = 0; l.drumVelLevel = 0
        XCTAssertEqual(l.riffVelLevelResolved, 1); XCTAssertEqual(l.drumVelLevelResolved, 1, "a stored MIN of 0 plays as 1, as today"); XCTAssertFalse(l.velOff(.riff))
    }
    func testASnapshotOfOldLanesHasNoModeBits() { for (n, d) in GateModesAsSavedTests.fixtures {
        for s in SnapshotBuilder.build(from: d).machines { XCTAssertEqual(s.a.gateSnap.modeParts | s.a.gateSnap.velOffParts, 0, n) } } }

    // MARK: 3 — a new session

    func testANewSessionStoresItsModes() throws {
        var d = PluginState.makeInit(); d.stampNewSessionGates()
        let back = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d))))
        for doc in [d, back] {
            let lines = try XCTUnwrap(doc.euclideousLines); XCTAssertEqual(lines.count, 4)
            for l in lines { for p in parts {
                XCTAssertEqual(l.gateMode(p), p == .drum || p == .kit ? .abs : .rel)
                let k = EuclideousGateModeKeys.of(p); XCTAssertEqual([l[keyPath: k.shortMs], l[keyPath: k.longMs], l[keyPath: k.shortPct], l[keyPath: k.longPct]], p == .drum || p == .kit ? [0, 125, 0, 100] : [125, 125, 50, 100], "written out, not resolved")
                XCTAssertFalse(l.velOff(p))
            } }
        }
        // the stamp changes nothing else
        var bare = PluginState.makeInit(); bare.euclideousLines = bare.euclideousLinesResolved
        for i in 0..<4 { var l = d.euclideousLines![i]; for p in parts { let k = EuclideousGateModeKeys.of(p); l[keyPath: k.mode] = nil; for f in [k.shortMs, k.longMs, k.shortPct, k.longPct] { l[keyPath: f] = nil } }
            XCTAssertEqual(l, bare.euclideousLines![i]) }
    }
    /// The two places a user reaches, and no other. The AU class isn't in this target, so its source is read.
    func testOnlyAFreshInstanceAndNEWStampModes() throws {
        let eng = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        var calls: [String: Int] = [:]
        for case let u as URL in FileManager.default.enumerator(at: eng, includingPropertiesForKeys: nil)! where u.pathExtension == "swift" && !u.path.contains("/Tests/") {
            let n = try String(contentsOf: u, encoding: .utf8).components(separatedBy: ".stampNewSessionGates()").count - 1; if n > 0 { calls[u.lastPathComponent] = n } }
        XCTAssertEqual(calls, ["FourfoldAudioUnit.swift": 2])
        let au = try String(contentsOf: eng.appendingPathComponent("Engine/FourfoldAudioUnit.swift"), encoding: .utf8)
        XCTAssertTrue(au.contains("if kitFollows { $0.stampNewSessionGates() }"), "NEW only: a factory preset passes kitFollows false")
    }

    // MARK: 4 — leaving AS SAVED

    private func lane(_ pulses: Int, _ steps: Int, _ edit: (inout EuclidLine) -> Void = { _ in }) -> [EuclidLine] { var l = EuclidLine(target: 0, pulses: pulses, steps: steps, rate: .r1_16); edit(&l); return [l] }
    func testLeavingAsSaved() {
        var a = lane(16, 16) { $0.riffGateShort = .s16; $0.riffGateLong = .s4 }
        let before = a
        XCTAssertTrue(euclideousGateSetMode(&a, lane: 0, part: .riff, .abs, tempo: 100, beatsPerBar: 4))
        XCTAssertEqual([a[0].riffGateShortMs, a[0].riffGateLongMs], [150, 600]); XCTAssertEqual([a[0].riffGateShortPct, a[0].riffGateLongPct], [100, 400], "both pairs are filled at once")
        XCTAssertEqual([a[0].riffGateShort, a[0].riffGateLong], [.s16, .s4], "the built fields are untouched"); XCTAssertNil(a[0].stackGateMode, "one part only")
        a = before; XCTAssertEqual(a, before)
        var u = lane(16, 16); euclideousGateSetMode(&u, lane: 0, part: .riff, .abs, tempo: 120, beatsPerBar: 4)
        XCTAssertEqual([u[0].riffGateShortMs, u[0].riffGateLongMs, u[0].riffGateShortPct, u[0].riffGateLongPct], [20, 125, 15, 100])
        // switching there and back returns the pair exactly (Addendum F), and a tap on the lit side changes nothing
        u[0].riffGateLongMs = 2000; let kept = u[0].gatePair(.riff, .abs)
        XCTAssertTrue(euclideousGateSetMode(&u, lane: 0, part: .riff, .rel, tempo: 60, beatsPerBar: 4)); XCTAssertFalse(euclideousGateSetMode(&u, lane: 0, part: .riff, .rel, tempo: 60, beatsPerBar: 4))
        XCTAssertTrue(euclideousGateSetMode(&u, lane: 0, part: .riff, .abs, tempo: 60, beatsPerBar: 4)); XCTAssertTrue(u[0].gatePair(.riff, .abs) == kept)
    }
    // MARK: Addendum F — ABS | REL converts, so the notes keep their length
    /// Before the first PLAY the engine reports no tempo; the switch must not work at 1 BPM.
    func testThePagesTempoBeforeTheEngineHasRun() {
        XCTAssertEqual(euclideousPageTempo(engine: 0, app: nil, playing: false), 120); XCTAssertEqual(euclideousPageTempo(engine: 0, app: 97, playing: false), 97); XCTAssertEqual(euclideousPageTempo(engine: 0, app: 97, playing: true), 97)
        XCTAssertEqual(euclideousPageTempo(engine: 140, app: nil, playing: false), 140); XCTAssertEqual(euclideousPageTempo(engine: 140, app: 97, playing: true), 140); XCTAssertEqual(euclideousPageTempo(engine: 140, app: 97, playing: false), 97, "changed while stopped")
        XCTAssertEqual(euclideousPageTempo(engine: .nan, app: nil, playing: true), 120)
    }
    func testSwitchingConverts() {
        func sw(_ a: inout [EuclidLine], _ m: EuclideousGateMode, _ tempo: Double = 120, _ p: EuclideousGatePart = .riff) -> (short: Int, long: Int) { euclideousGateSetMode(&a, lane: 0, part: p, m, tempo: tempo, beatsPerBar: 4); return a[0].gatePair(p, m) }
        // hits 250 ms apart (8 in 16 sixteenths at 120): 125 ms is 50 %
        var a = lane(8, 16) { $0.riffGateMode = .rel; $0.riffGateShortPct = 50; $0.riffGateLongPct = 100; $0.riffGateShortMs = 125; $0.riffGateLongMs = 125 }
        XCTAssertTrue(sw(&a, .abs) == (125, 250), "converted, not the stored default"); XCTAssertTrue(sw(&a, .rel) == (50, 100))
        // OFF stays OFF both ways, on every part
        for p in parts { var o = lane(8, 16); let k = EuclideousGateModeKeys.of(p); o[0][keyPath: k.mode] = .abs; o[0][keyPath: k.shortMs] = 0; o[0][keyPath: k.longMs] = 125
            XCTAssertTrue(sw(&o, .rel, 120, p) == (0, 50)); XCTAssertTrue(sw(&o, .abs, 120, p) == (0, 125)) }
        // rounding and the 5 % floor never cost the original: 3 ms and 130 ms come back exactly, however often
        var x = lane(1, 16) { $0.riffGateMode = .abs; $0.riffGateShortMs = 3; $0.riffGateLongMs = 130 }
        for _ in 0..<5 { XCTAssertTrue(sw(&x, .rel) == (5, 5)); XCTAssertTrue(sw(&x, .abs) == (3, 130)) }
        // an edit in between is what converts: the old 3 ms can't come back
        _ = sw(&x, .rel); euclideousGateModeApply(&x[0], part: .riff, long: true, value: 50); euclideousGateModeApply(&x[0], part: .riff, long: true, value: 5)
        XCTAssertTrue(sw(&x, .abs) == (100, 100), "5 % of a 2 s gap")
        // the tempo moved while in REL: worked out afresh at the new one
        var t = lane(8, 16) { $0.riffGateMode = .abs; $0.riffGateShortMs = 125; $0.riffGateLongMs = 250 }
        XCTAssertTrue(sw(&t, .rel) == (50, 100)); XCTAssertTrue(sw(&t, .abs, 60) == (250, 500))
        // SHORT never passes LONG, and both stay inside the slider, at any density and tempo
        for hits in [0, 1, 3, 7, 16] { for tempo in [30.0, 97, 300] { for pair in [(1, 1), (1, 5000), (0, 5000), (19, 20), (4900, 5000)] { for m in EuclideousGateMode.allCases {
            var l = lane(hits, 16); let k = EuclideousGateModeKeys.of(.stack), to: EuclideousGateMode = m == .abs ? .rel : .abs
            l[0].stackGateMode = m; l[0][keyPath: k.pair(m).short] = pair.0; l[0][keyPath: k.pair(m).long] = pair.1
            let w = l[0].gatePair(.stack, m), c = sw(&l, to, tempo, .stack)
            XCTAssertEqual(c.short == 0, w.short == 0); XCTAssertLessThanOrEqual(c.short, c.long); XCTAssertTrue((to.lowest...to.highest).contains(c.long))
            XCTAssertTrue(sw(&l, m, tempo, .stack) == w, "there and back")
        } } } }
    }
    func testAverageGap() {
        XCTAssertEqual(euclideousLaneAverageGapBeats(lane: 0, lines: lane(4, 16)), 1, accuracy: 1e-9); XCTAssertEqual(euclideousLaneAverageGapBeats(lane: 0, lines: lane(5, 16)), 0.8, accuracy: 1e-9)
        XCTAssertEqual(euclideousLaneAverageGapBeats(lane: 0, lines: lane(0, 12)), 3, accuracy: 1e-9, "no hits: the whole of STEPS")
        var none = lane(0, 16); euclideousGateSetMode(&none, lane: 0, part: .drum, .abs, tempo: 120, beatsPerBar: 4); XCTAssertEqual(none[0].drumGateLongMs, 2000)
        // a finite SHORT longer than the gap NEXT stands for never ends above LONG
        var s = lane(16, 16) { $0.riffGateShort = .s4; $0.riffGateLong = .next }; euclideousGateSetMode(&s, lane: 0, part: .riff, .rel, tempo: 120, beatsPerBar: 4)
        XCTAssertEqual([s[0].riffGateShortMs, s[0].riffGateLongMs, s[0].riffGateShortPct, s[0].riffGateLongPct], [125, 125, 100, 100])
        var bar = lane(1, 16) { $0.riffGateLong = .bar }; euclideousGateSetMode(&bar, lane: 0, part: .riff, .abs, tempo: 30, beatsPerBar: 4); XCTAssertEqual(bar[0].riffGateLongMs, 5000, "held within 5 s")
    }

    // MARK: 5, 6 — rows

    func testAbsRows() { close(rows(.abs, 30, 2000), [30, 122, 493, 2000], 1); close(rows(.abs, 0, 150), [0, 50, 100, 150], 1e-9); close(rows(.abs, 30, 2000, flip: true), [2000, 493, 122, 30], 1); close(rows(.abs, 125, 125), [125, 125, 125, 125], 0) }
    func testRelRows() {
        close(rows(.rel, 50, 100), [50, 66.667, 83.333, 100], 0.01); close(rows(.rel, 25, 400), [25, 150, 275, 400], 1e-9); close(rows(.rel, 0, 300), [0, 100, 200, 300], 1e-9)
        close(rows(.rel, 0, 300, flip: true), [300, 200, 100, 0], 1e-9)
    }
    func testVelocityRowsWithMinOff() {
        XCTAssertEqual((1...4).map { euclideousVelocityMinOff(rank: $0, accent: 120, flip: false) }, [0, 40, 80, 120]); XCTAssertEqual((1...4).map { euclideousVelocityMinOff(rank: $0, accent: 120, flip: true) }, [120, 80, 40, 0])
        XCTAssertEqual((1...4).map { euclideousVelocityMinOff(rank: $0, accent: 1, flip: false) }, [0, 1, 1, 1], "a row that plays never sends 0")
    }

    // MARK: 7 — pushing, steps, OFF

    func testPushingNeverReachesOff() {
        for m in EuclideousGateMode.allCases {
            XCTAssertTrue(euclideousGateModeSetLong(m, -9, short: 60, long: 100) == (m.lowest, m.lowest)); XCTAssertTrue(euclideousGateModeSetLong(m, 0, short: 0, long: 100) == (0, m.lowest), "OFF stays; LONG is never OFF")
            XCTAssertTrue(euclideousGateModeSetShort(m, 300, short: 60, long: 100) == (300, 300)); XCTAssertTrue(euclideousGateModeSetShort(m, 0, short: 60, long: 100) == (0, 100))
            let down = euclideousGateModeShifted(m, short: 50, long: 100, bySteps: -500); XCTAssertEqual(down.short, m.lowest, "the band stops at the lowest value"); XCTAssertGreaterThan(down.long, m.lowest)
            XCTAssertEqual(euclideousGateModeShifted(m, short: 50, long: 100, bySteps: 500).long, m.highest)
            XCTAssertTrue(euclideousGateModeShifted(m, short: 0, long: 100, bySteps: -500) == (0, m.lowest))
            XCTAssertEqual(euclideousGateModeStep(m, from: m.lowest, up: false, long: false), 0); XCTAssertEqual(euclideousGateModeStep(m, from: m.lowest, up: false, long: true), m.lowest)
            XCTAssertEqual(euclideousGateModeStep(m, from: 0, up: true, long: false), m.lowest); XCTAssertEqual(euclideousGateModeStep(m, from: m.highest, up: true, long: true), m.highest)
            let a = euclideousGateModeSteps(m); XCTAssertEqual(a, Array(Set(a)).sorted()); XCTAssertEqual([a.first, a.last], [m.lowest, m.highest]); for v in a { XCTAssertEqual(euclideousGateModeNearestStep(m, Double(v)), v) }
        }
    }
    func testWritesGoThroughTheModeInUse() {
        var l = EuclidLine(); let bare = l
        euclideousGateModeApply(&l, part: .kit, long: true, value: 400); euclideousGateModeReset(&l, part: .kit); XCTAssertEqual(l, bare, "nothing on an AS SAVED part")
        l.kitGateMode = .rel; euclideousGateModeApply(&l, part: .kit, long: true, value: 200); euclideousGateModeApply(&l, part: .kit, long: false, value: 0)
        XCTAssertTrue(l.gatePair(.kit, .rel) == (0, 200)); XCTAssertNil(l.kitGateLongMs, "the other mode's pair is untouched")
        let same = l; euclideousGateModeApply(&l, part: .kit, long: true, value: 200); XCTAssertEqual(l, same)
        euclideousGateModeReset(&l, part: .kit); XCTAssertTrue(l.gatePair(.kit, .rel) == (0, 100), "drum and kit reset to OFF")
        l.kitGateShortPct = 390; l.kitGateLongPct = -4; XCTAssertTrue(l.gatePair(.kit, .rel) == (5, 5), "an odd stored pair resolves inside the slider")
    }
    func testVelocityOffIsAFlagOfItsOwn() {
        for drum in [false, true] { for kit in [false, true] {
            var l = EuclidLine(); if drum { l.laneMode = .drum }
            let p = EuclideousGatePart.of(drum: drum, second: kit)
            func min_() -> Int { (kit ? euclideousVelocityLaneWalks(l).second : euclideousVelocityLaneWalks(l).first).level }
            euclideousVelSliderApply(&l, kit: kit, accentRow: false, value: 40); euclideousVelSliderApply(&l, kit: kit, accentRow: false, value: 0)
            XCTAssertTrue(l.velOff(p)); XCTAssertEqual(min_(), 40, "the stored MIN is what 1.1.0 reads")
            euclideousVelSliderApply(&l, kit: kit, accentRow: true, value: 30); XCTAssertTrue(l.velOff(p)); XCTAssertEqual(min_(), 30, "held at or under MAX")
            euclideousDrumVelSetRange(&l, kit: kit, level: 60, accent: 90); XCTAssertTrue(l.velOff(p)); XCTAssertEqual(min_(), 30, "the band moves MAX only")
            euclideousVelSliderApply(&l, kit: kit, accentRow: false, value: 7); XCTAssertFalse(l.velOff(p)); XCTAssertEqual(min_(), 7)
            euclideousVelSliderApply(&l, kit: kit, accentRow: false, value: 0); euclideousDrumVelReset(&l, kit: kit); XCTAssertFalse(l.velOff(p), "double-tap clears OFF")
            XCTAssertEqual(parts.filter { l.velOff($0) }, [])
        } }
    }

    // MARK: 24 — carried by save, scenes and undo

    private func full() -> EuclidLine {
        var l = EuclidLine(); for (i, p) in parts.enumerated() { let k = EuclideousGateModeKeys.of(p)
            l[keyPath: k.mode] = i % 2 == 0 ? .abs : .rel; l[keyPath: k.shortMs] = i; l[keyPath: k.longMs] = 1000 + i; l[keyPath: k.shortPct] = i * 5; l[keyPath: k.longPct] = 200 + 25 * i; l[keyPath: k.velOff] = i % 2 == 1 }
        return l
    }
    func testEveryFieldRoundTripsAndScenesCarryNil() throws {
        let l = full(), back = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l))
        for p in parts { let k = EuclideousGateModeKeys.of(p); XCTAssertEqual(back.gateMode(p), l.gateMode(p)); XCTAssertEqual(back[keyPath: k.velOff], l[keyPath: k.velOff])
            for f in [k.shortMs, k.longMs, k.shortPct, k.longPct] { XCTAssertEqual(back[keyPath: f], l[keyPath: f]); XCTAssertNotNil(back[keyPath: f]) } }
        var new = PluginState.makeInit(); new.stampNewSessionGates(); let captured = FourfoldSceneFields(document: new)
        var old = PluginState.makeInit(); old.euclideousLines = old.euclideousLinesResolved; let oldScene = FourfoldSceneFields(document: old)
        var d = new; d.euclideousLines![1].riffVelOff = true; oldScene.apply(to: &d); XCTAssertTrue(d.euclideousLinesResolved.allSatisfy(modeless), "an old scene puts AS SAVED back, velocity OFF not set")
        captured.apply(to: &d); XCTAssertEqual(d.euclideousLinesResolved[1].riffGateMode, .rel); XCTAssertEqual(d.euclideousLinesResolved[1].drumGateLongMs, 125)
    }
    func testAnUnknownModeOpensAsSaved() throws {
        let l = try JSONDecoder().decode(EuclidLine.self, from: Data(#"{"pulses":4,"steps":8,"riffGateMode":"LATER","riffGateLongMs":"x","riffVelOff":3}"#.utf8))
        XCTAssertNil(l.riffGateMode); XCTAssertNil(l.riffGateLongMs); XCTAssertFalse(l.velOff(.riff))
    }
    func testTheSnapshotCarriesTheModeInUse() {
        var r = GateModesAsSavedTests.melodic(), k = GateModesAsSavedTests.drum()
        r.stackGateMode = .rel; r.stackGateShortPct = 0; r.stackGateLongPct = 300; r.riffVelOff = true; r.drumGateMode = .abs   // the drum part of a melodic lane isn't playing
        k.drumGateMode = .abs; k.drumGateShortMs = 30; k.drumGateLongMs = 2000; k.kitVelOff = true
        let g = SnapshotBuilder.build(from: GateModesAsSavedTests.doc([r, k])).machines.map(\.a.gateSnap).first { $0.modeParts != 0 }
        XCTAssertEqual(g?.modeRaw, [0, 2, 1, 0, 0, 0, 0, 0]); XCTAssertEqual(g?.modeShort[1], 0); XCTAssertEqual(g?.modeLong[1], 300); XCTAssertEqual(g?.modeShort[2], 30); XCTAssertEqual(g?.modeLong[2], 2000)
        XCTAssertEqual(g?.velOffParts, 0b0000_1001)
    }
}
