//  OutKeysTests.swift — OUT GRID, AMENDMENT 1 (Docs/ferry-out-grid-amend-1.md) §9: the M and S keys, the outputs heard and the output solo.
//  Test 1 (NOTHING SAVED CHANGES) is the as-saved classes, whose pins were captured on unmodified main and are never edited: OutGridAsSavedTests, CCPartsAsSavedTests, DrumRatchAsSavedTests, GateModesAsSavedTests,
//  PresetGoldenTests; `testOpeningAndSavingWritesNoOutputSolo` below adds the amendment's own clause.

import XCTest

final class OutKeysTests: XCTestCase {
    private typealias O = OutGridAsSavedTests
    private typealias G = GateModesAsSavedTests
    private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; return e }()
    /// What the tests print for the report also goes to build/out-keys-report.txt (parallel test workers' own output isn't kept).
    private static let reportLock = NSLock()
    private static func report(_ line: String) {
        print(line)
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/out-keys-report.txt")
        reportLock.lock(); defer { reportLock.unlock() }
        let old = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (old + line + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    /// Every document the as-saved classes pin: OUT's, CC's, and every factory preset.
    static let goldens: [(String, PluginState)] = O.fixtures.map { ("out/" + $0.0, $0.1) } + CCPartsAsSavedTests.fixtures.map { ("cc/" + $0.0, $0.1) }
        + EuclideousPresets.all.enumerated().map { ("preset-\($0.offset)/" + $0.element.name, $0.element.make()) }

    private static func render(_ d: PluginState, beats: Double = 16, frames: UInt32 = 256) -> G.Rec { CCPartsAsSavedTests.render([(d, beats)], frames: frames) }
    /// `d` with the outputs outside `solo` muted as a tap on their M leaves them.
    private static func mutedOutside(_ d: PluginState, solo: UInt8) -> PluginState {
        var s = d, m = d.euclideousOutputMutesResolved
        for o in 0..<4 where solo & (UInt8(1) << UInt8(o)) == 0 && !m[o].isFullyMuted { var x = m[o]; _ = outTileTap(&x, remembered: nil); m[o] = x }
        s.euclideousOutputMutes = m
        return s
    }

    // MARK: test 2 — the outputs heard

    /// For every set of mutes, solos and held keys, an output is heard exactly when its M isn't lit and it is soloed or none is; and one that is heard keeps its own cells.
    func testTheOutputsHeardForEveryMuteSoloAndHeldKey() {
        let kinds: [UInt16] = [0xFFFF, 0, 0x0F5A]      // sounding, muted, painted
        // each of the eight output keys: no finger, a finger that shows it lit, a finger that shows it unlit
        var helds: [(OutKeysHeld, [Int])] = []
        for code in 0..<6561 {
            var c = code, keys: [OutKeyHeld] = [], digits: [Int] = []
            for i in 0..<8 { let d = c % 3; c /= 3; digits.append(d); if d > 0 { keys.append(OutKeyHeld(key: i < 4 ? .outMute(i) : .outSolo(i - 4), lit: d == 1)) } }
            helds.append((OutKeysHeld(keys: keys), digits))
        }
        var checked = 0
        for mcode in 0..<81 {
            var c = mcode; let cells: [UInt16] = (0..<4).map { _ in let k = kinds[c % 3]; c /= 3; return k }
            let mutes = EuclideousOutputMutes(cells.enumerated().map { EuclideousOutputMute(cells16: $0.element, passes: 1, muteUnit: UInt8($0.offset)) })
            for solo: UInt8 in 0..<16 {
                for (held, digits) in helds where mcode % 7 == 0 || digits.filter({ $0 > 0 }).count <= 2 {      // every mute set with up to two fingers; every finger set on a seventh of the mute sets
                    let got = outOutputsHeard(mutes, solo: solo, held: held)
                    let mLit = (0..<4).map { digits[$0] == 0 ? cells[$0] == 0 : digits[$0] == 1 }, sLit = (0..<4).map { digits[4 + $0] == 0 ? solo & (UInt8(1) << UInt8($0)) != 0 : digits[4 + $0] == 1 }
                    let any = sLit.contains(true)
                    for o in 0..<4 {
                        let heard = !mLit[o] && (sLit[o] || !any)
                        if got[o].isFullyMuted == heard { XCTFail("mutes \(cells) solo \(solo) fingers \(digits): output \(o) heard \(!heard), expected \(heard)"); return }
                        if heard { let want: UInt16 = cells[o] == 0 ? 0xFFFF : cells[o]; if got[o].cells16 != want { XCTFail("mutes \(cells) solo \(solo) fingers \(digits): output \(o) plays cells \(got[o].cells16), expected \(want)"); return } }
                        if got[o].muteUnit != UInt8(o) { XCTFail("the unit of output \(o) moved"); return }
                        if outOutputIsHeard(o, mutes: mutes, solo: solo, held: held) != heard { XCTFail("outOutputIsHeard disagrees"); return }
                        if outOutputSoloSilenced(o, mutes: mutes, solo: solo, held: held) != (!mLit[o] && !heard) { XCTFail("mutes \(cells) solo \(solo) fingers \(digits): output \(o) silenced by a solo: \(!(!mLit[o] && !heard))"); return }
                    }
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 200_000)
    }
    /// §3.7 — with no output soloed and no finger down the stored mutes come back untouched, whatever they hold.
    func testWithNoSoloAndNoFingerTheMutesAreUntouched() {
        var g = G.SplitMix(0x5010_0001)
        for _ in 0..<2000 {
            let m = EuclideousOutputMutes((0..<4).map { _ in EuclideousOutputMute(cells16: UInt16(truncatingIfNeeded: g.next()), passes: UInt8(1 + g.next() % 8), muteUnit: UInt8(g.next() % 4)) })
            XCTAssertEqual(outOutputsHeard(m, solo: 0), m)
            XCTAssertEqual(outOutputsHeard(m, solo: 0x0F), m, "all four soloed is nothing silenced")
        }
        var s = PluginState.makeInit(); s.euclideousOutputMutes = O.cells([0, 1, 2, 3])
        XCTAssertEqual(outKeysRenderDoc(s, held: .none), s)
        XCTAssertEqual(OutKeysDoc(s).heard().mutes, s.euclideousOutputMutesResolved)
    }
    /// M beats S: an output with both lit is silent, and soloing a muted output alone silences everything.
    func testMuteBeatsSolo() {
        let m = O.cells([0, 0, 0, 0], [0xFFFF, 0, 0xFFFF, 0xFFFF])
        XCTAssertEqual((0..<4).map { outOutputIsHeard($0, mutes: m, solo: 0b0010) }, [false, false, false, false])
        XCTAssertEqual((0..<4).map { outOutputIsHeard($0, mutes: m, solo: 0b0011) }, [true, false, false, false])
        XCTAssertFalse(outOutputSoloSilenced(1, mutes: m, solo: 0b0001), "its own mute silences B, not the solo")
        XCTAssertTrue(outOutputSoloSilenced(2, mutes: m, solo: 0b0001))
    }

    // MARK: test 3 — SOLO IS MUTE

    /// Every golden with each set of outputs soloed plays, event for event, what it plays with the other outputs muted: A to D and ALL, notes and CC. Both go through the snapshot builder, as the audio unit's do.
    func testSoloIsMuteOnEveryGolden() {
        let goldens = Self.goldens, lock = NSLock()
        var compared = 0, sounding = 0, failures: [String] = []
        DispatchQueue.concurrentPerform(iterations: goldens.count) { i in
            let (name, d) = goldens[i]
            for solo: UInt8 in 1..<16 {
                var soloed = d; soloed.euclideousOutputSoloMask = solo
                let a = Self.render(soloed), b = Self.render(Self.mutedOutside(d, solo: solo))
                lock.lock(); defer { lock.unlock() }
                if a.text != b.text {
                    let x = a.text.split(separator: "\n"), y = b.text.split(separator: "\n"), i = zip(x, y).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(x.count, y.count)
                    failures.append("\(name), outputs \(String(solo, radix: 2)) soloed: event \(i) is \(i < x.count ? x[i] : "-"), muted it is \(i < y.count ? y[i] : "-")"); return
                }
                compared += 1; if a.noteOns > 0 { sounding += 1 }
            }
        }
        XCTAssertEqual(failures, [])
        XCTAssertEqual(compared, goldens.count * 15)
        XCTAssertGreaterThan(sounding, compared / 3, "most soloed renders still sound")
        Self.report("SOLO IS MUTE: \(goldens.count) documents, \(compared) pairs of renders compared, \(sounding) of them sounding, \(failures.count) different")
    }
    /// …and the solo is heard: on a document with all four outputs in use, soloing A leaves A and ALL only, and ALL carries what A does.
    func testAnOutputSoloLeavesOnlyThatOutputAndItsShareOfAll() {
        for drum in [false, true] {
            let d = O.doc(drum: drum)
            let plain = Self.render(d)
            XCTAssertEqual(Set(plain.ev.map { $0.cable }), [0, 1, 2, 3, 4], "the fixture uses every output")
            for o in 0..<4 {
                var s = d; s.euclideousOutputSoloMask = UInt8(1) << UInt8(o)
                let e = Self.render(s)
                XCTAssertEqual(Set(e.ev.map { $0.cable }), [0, UInt8(o + 1)], "output \(o) soloed")
                // the soloed output plays what it played. (Exactly so on the melodic document. On the drum one two lanes send the same drum to one output, and where such notes meet, the engine's same-note guard already times them
                // by what the other outputs are doing: muting those shifts a few of them by a window, on main as here. That is `testSoloIsMuteOnEveryGolden`'s to hold, event for event; here, the same drums as often.)
                func ons(_ r: G.Rec) -> [String] { r.ev.filter { $0.cable == UInt8(o + 1) && $0.a & 0xF0 == 0x90 && $0.c > 0 }.map { drum ? "\($0.b)" : "\($0.t) \($0.a) \($0.b) \($0.c)" }.sorted() }
                XCTAssertEqual(ons(e), ons(plain), "output \(o) soloed")
                XCTAssertGreaterThan(ons(e).count, 10)
                XCTAssertEqual(e.ev.filter { $0.cable == 0 }.count, e.ev.filter { $0.cable == UInt8(o + 1) }.count, "ALL carries the soloed output alone")
            }
            var all = d; all.euclideousOutputSoloMask = 0x0F
            XCTAssertEqual(Self.render(all).text, plain.text, "all four soloed is nothing silenced")
        }
    }
    /// §3.5 — a half's solo and an output's solo together leave only where they cross (test 8's first half; the keys' own are in the press tests).
    func testAPartSoloAndAnOutputSoloLeaveOnlyWhereTheyCross() {
        // lane 1's kit is on B (0b0010) in the fixture; send it to B and C, and solo that kit and output C
        var d = O.doc(drum: true, { l, i in if i == 0 { l.notesOutMask = 0b0110; l.swapOn = true; l.swapMode = .layer } })
        d.euclideousPartSoloMask = 0b0000_0010; d.euclideousOutputSoloMask = 0b0100
        let e = Self.render(d), kit = d.euclideousLinesResolved[0]
        XCTAssertGreaterThan(e.noteOns, 8)
        XCTAssertEqual(Set(e.ev.map { $0.cable }), [0, 3], "only C, and its share of ALL")
        let lane0Drum = UInt8(kit.drumNote ?? 36)
        XCTAssertFalse(e.ev.contains { $0.a & 0xF0 == 0x90 && $0.b == lane0Drum && $0.c > 0 }, "lane 1's main drum is silenced by the half's solo")
        var both = d; both.euclideousLines?[0].notesOn = false
        XCTAssertEqual(Self.render(both).noteOns, 0, "a half with M and S both lit is silent, and so is everything else")
    }

    // MARK: test 11 — the output solo is saved, and nothing else carries it

    func testTheOutputSoloSavesAndLoads() throws {
        var d = O.doc(drum: false)
        XCTAssertNil(d.euclideousOutputSoloMask); XCTAssertEqual(d.euclideousOutputSoloMaskResolved, 0)
        d.euclideousOutputSoloMask = 0b0101
        let back = try XCTUnwrap(PresetStore.decode(try Self.encoder.encode(d)))
        XCTAssertEqual(back.euclideousOutputSoloMask, 0b0101)
        XCTAssertEqual(Self.render(back).text, Self.render(d).text)
        d.euclideousOutputSoloMask = 0xF5
        XCTAssertEqual(d.euclideousOutputSoloMaskResolved, 0b0101, "only four outputs")
        d.euclideousOutputSoloMask = 0
        XCTAssertEqual(Self.render(d).text, Self.render(O.doc(drum: false)).text, "0 is none, as nil is")
    }
    /// Test 1's clause: opening and saving a document from before this writes no output solo and changes no value; one without it opens with none.
    func testOpeningAndSavingWritesNoOutputSolo() throws {
        for (name, d) in Self.goldens {
            let json = try Self.encoder.encode(d)
            XCTAssertFalse(String(decoding: json, as: UTF8.self).contains("euclideousOutputSoloMask"), name)
            let opened = try XCTUnwrap(PresetStore.decode(json), name)
            XCTAssertNil(opened.euclideousOutputSoloMask, name)
            let saved = try Self.encoder.encode(opened)
            XCTAssertFalse(String(decoding: saved, as: UTF8.self).contains("euclideousOutputSoloMask"), name)
            XCTAssertEqual(try Self.encoder.encode(try XCTUnwrap(PresetStore.decode(saved), name)), saved, name)
        }
    }
    /// What 1.1.0 does with a session that has the field: its decoder is this one without the field (Models.swift and PresetStore.swift are unchanged between the build's commit, e084dc15, and the branch point), and this decoder
    /// passes over a key it doesn't know. So the session opens, and plays as it does with nothing soloed. The saved bytes differ from the unsoloed session's by that one key alone.
    func testABuildWithoutTheFieldOpensTheSessionUnsoloed() throws {
        for drum in [false, true] {
            let plain = O.doc(drum: drum); var soloed = plain; soloed.euclideousOutputSoloMask = 0b0010
            var o = try XCTUnwrap(JSONSerialization.jsonObject(with: try Self.encoder.encode(soloed)) as? [String: Any])
            XCTAssertEqual(o["euclideousOutputSoloMask"] as? Int, 2)
            var p = o; p["euclideousOutputSoloMask"] = nil
            XCTAssertEqual(try JSONSerialization.data(withJSONObject: p, options: [.sortedKeys]), try JSONSerialization.data(withJSONObject: try XCTUnwrap(JSONSerialization.jsonObject(with: try Self.encoder.encode(plain))), options: [.sortedKeys]),
                           "the field is the only difference in what is saved")
            o["aFieldOfSomeLaterBuild"] = o["euclideousOutputSoloMask"]; o["euclideousOutputSoloMask"] = nil
            let old = try XCTUnwrap(PresetStore.decode(try JSONSerialization.data(withJSONObject: o)))
            XCTAssertEqual(Self.render(old).text, Self.render(plain).text)
            XCTAssertNotEqual(Self.render(soloed).text, Self.render(plain).text)
        }
    }
    /// Scenes don't hold it: capturing, loading and comparing a scene never reads or writes it; nor does the undo snapshot have a place for it.
    func testScenesAndUndoDontHoldTheOutputSolo() {
        var d = O.doc(drum: false); d.euclideousOutputSoloMask = 0b0001
        fourfoldCaptureScene(0, in: &d)
        XCTAssertFalse(fourfoldSceneEdited(document: d))
        d.euclideousOutputSoloMask = 0b1000
        XCTAssertFalse(fourfoldSceneEdited(document: d), "a solo never marks a scene edited")
        d.euclideousLines?[0].pulses = 2; fourfoldCaptureScene(1, in: &d); d.euclideousOutputSoloMask = nil
        fourfoldLoadScene(0, in: &d)
        XCTAssertNil(d.euclideousOutputSoloMask, "a scene load leaves the solo as it is")
        d.euclideousOutputSoloMask = 0b0110; fourfoldLoadScene(1, in: &d)
        XCTAssertEqual(d.euclideousOutputSoloMask, 0b0110)
        XCTAssertTrue(FourfoldScenesTests.notSceneFields.contains("euclideousOutputSoloMask"))
        // the undo snapshot has no place for it, as it has none for the part solo: read from the source, since the snapshot has no plain initialiser
        let models = (try? String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Engine/Models.swift"), encoding: .utf8)) ?? ""
        let from = models.range(of: "struct EuclideousUndoSnapshot: Equatable {"), to = from.flatMap { models.range(of: "\n}\n", range: $0.upperBound..<models.endIndex) }
        let body = from.flatMap { f in to.map { String(models[f.upperBound..<$0.lowerBound]).lowercased() } } ?? ""
        XCTAssertGreaterThan(body.count, 2000, "the undo snapshot's source was found")
        XCTAssertTrue(body.contains("outputmutes"), "…and it is the one that holds the output mutes")
        XCTAssertFalse(body.contains("outputsolo") || body.contains("outsolo") || body.contains("partsolo"))
    }

    // MARK: test 4 — the press, as a pure function

    func testThePressFromLitAndUnlitAtEveryLift() {
        for was in [false, true] {
            for (ms, tap) in [(0.0, true), (299.0, true), (300.0, false), (5000.0, false)] {
                XCTAssertEqual(outKeyLift(lit: !was, downAt: 0, liftedAt: ms / 1000), tap ? .keeps(lit: !was) : .goesBack, "was lit \(was), lifted at \(ms) ms")
                for k in OutKey.all {
                    var f = OutKeyFingers<Int>()
                    XCTAssertEqual(f.began(1, on: k, storedLit: was, at: 0), [.down(k, lit: !was)], "the key flips as the finger lands, whichever way it was")
                    XCTAssertEqual(f.lifted(1, at: ms / 1000), [.up(k, keeps: tap ? !was : nil)], "\(k), was lit \(was), lifted at \(ms) ms")
                    XCTAssertTrue(f.isEmpty)
                }
            }
        }
        XCTAssertEqual(OutKey.all.count, 24); XCTAssertEqual(Set(OutKey.all.map { $0.index }), Set(0..<24)); XCTAssertEqual(OutKeyFingers<Int>.holdSeconds, 0.3)
    }
    /// §4.4, §4.5 — every finger is its own; a key takes one finger at a time; whatever ends a press but a lift stores nothing.
    func testEveryFingerSettlesItsOwnKey() {
        var f = OutKeyFingers<Int>()
        XCTAssertEqual(f.began(1, on: .halfMute(0), storedLit: false, at: 0), [.down(.halfMute(0), lit: true)])
        XCTAssertEqual(f.began(2, on: .halfMute(1), storedLit: false, at: 0.010), [.down(.halfMute(1), lit: true)], "two Ms landing 10 ms apart both mute")
        XCTAssertEqual(f.began(3, on: .halfMute(0), storedLit: true, at: 0.020), [], "a key under a finger takes no second one")
        XCTAssertEqual(f.lifted(3, at: 0.030), [])
        XCTAssertEqual(f.lifted(1, at: 2), [.up(.halfMute(0), keeps: nil)]); XCTAssertEqual(f.keys, [.halfMute(1)])
        XCTAssertEqual(f.lifted(2, at: 2.5), [.up(.halfMute(1), keeps: nil)], "…and both come back when the holds end")
        // eight keys held at once settle one by one: four taps and four holds, in any order
        for i in 0..<8 { XCTAssertEqual(f.began(10 + i, on: OutKey(index: i * 3)!, storedLit: i % 2 == 0, at: 5 + Double(i) * 0.2), [.down(OutKey(index: i * 3)!, lit: i % 2 != 0)]) }
        for i in [5, 0, 7, 2, 1, 6, 3, 4] { XCTAssertEqual(f.lifted(10 + i, at: 5 + Double(i) * 0.2 + (i < 4 ? 0.25 : 0.35)), [.up(OutKey(index: i * 3)!, keeps: i < 4 ? i % 2 != 0 : nil)], "finger \(i)") }
        XCTAssertTrue(f.isEmpty)
        // a touch the system cancels, and everything that ends every press at once
        _ = f.began(1, on: .outSolo(2), storedLit: false, at: 0); XCTAssertEqual(f.cancelled(1), [.up(.outSolo(2), keeps: nil)])
        _ = f.began(1, on: .outSolo(2), storedLit: false, at: 0); _ = f.began(2, on: .outMute(0), storedLit: true, at: 0.01)
        XCTAssertEqual(f.endAll(), [.up(.outSolo(2), keeps: nil), .up(.outMute(0), keeps: nil)]); XCTAssertTrue(f.isEmpty)
        // a finger whose lift was never reported is let go, as a hold, when the next one lands
        _ = f.began(1, on: .halfSolo(4), storedLit: false, at: 0)
        XCTAssertEqual(f.began(2, on: .halfSolo(5), storedLit: false, at: 0.1, touching: [2]), [.up(.halfSolo(4), keeps: nil), .down(.halfSolo(5), lit: true)])
    }

    // MARK: tests 5, 6 — a finger down stores nothing, and a tap is heard once

    private static func docs() -> [(String, PluginState)] {
        var out: [(String, PluginState)] = []
        for drum in [false, true] {
            let k = drum ? "drum" : "mel"
            out.append((k, O.doc(drum: drum)))
            out.append((k + "-masters-off", O.doc(drum: drum, { _, _ in }, { $0.riffMaster = false; $0.swapMaster = false; $0.stackMaster = false; $0.drumMaster = false })))
            out.append((k + "-flags-off", O.doc(drum: drum, { l, i in if i % 2 == 0 { l.riffOn = false } else { l.notesOn = false }; if i == 3 { l.enabled = false } })))
            out.append((k + "-empty-second", O.doc(drum: drum, { l, i in if drum { l.swapOn = i == 0 } else if i > 0 { l.litNotes = 0; l.notesLitOrder = nil } })))
            out.append((k + "-solos", O.doc(drum: drum, { _, _ in }, { $0.euclideousPartSoloMask = 0b0010_0101; $0.euclideousSoloMask = 0b1000; $0.euclideousOutputSoloMask = 0b0110 })))
            out.append((k + "-muted", O.doc(drum: drum, { _, _ in }, { $0.euclideousOutputMutes = O.cells([0, 1, 2, 3], [0, 0xFFFF, 0x0F5A, 0]) })))
        }
        return out
    }
    /// What the page hands down as a finger lands on `k`: the key flipped, and for an output's M that shows unlit the cells its tap would put back.
    private static func landed(_ k: OutKey, on d: OutKeysDoc, cells: UInt16? = nil) -> OutKeyHeld {
        var h = OutKeyHeld(key: k, lit: !d.isLit(k))
        if case let .outMute(o) = k, !h.lit { var m = d.mutes[o]; _ = outTileTap(&m, remembered: cells); h.mute = m }
        return h
    }
    /// Test 6: for every key, what is heard with the finger down is what is heard after the tap is stored: the tap changes the sound once, at touch-down, and not again on lift. And a hold leaves what was there.
    func testATapIsHeardAtTouchDownAndNotAgainOnLift() {
        for (name, s) in Self.docs() {
            let d = OutKeysDoc(s)
            for k in OutKey.all {
                let down = OutKeysHeld(keys: [Self.landed(k, on: d, cells: 0x00F0)])
                var tapped = d; tapped.tap(k, cells: 0x00F0)
                XCTAssertEqual(d.heard(down), tapped.heard(), "\(name) \(k): the finger down is the tap")
                XCTAssertNotEqual(tapped.isLit(k), d.isLit(k), "\(name) \(k): a tap flips the key")
                XCTAssertEqual(d.showing(down).isLit(k), !d.isLit(k), "\(name) \(k): the key shows it")
                XCTAssertEqual(d.heard(.none), d.heard(), "\(name) \(k): …and a hold that ends leaves what was stored")
                // through the snapshot builder and the engine
                var stored = s; tapped.apply(to: &stored)
                if k.index % 5 == 0 { XCTAssertEqual(Self.render(outKeysRenderDoc(s, held: down), beats: 8).text, Self.render(stored, beats: 8).text, "\(name) \(k)") }
            }
        }
    }
    /// Test 5, the document's half: while fingers are down nothing of the session changes, whatever they are on; the document the engine is given is a copy. (The undo stack is the page's: `testTheTapsUseTheirOwnFunnels` and the UI tests.)
    func testAFingerDownStoresNothing() throws {
        for (name, s) in Self.docs() {
            let before = try Self.encoder.encode(s), d = OutKeysDoc(s)
            let held = OutKeysHeld(keys: OutKey.all.map { Self.landed($0, on: d) })
            let shown = outKeysRenderDoc(s, held: held)
            XCTAssertEqual(try Self.encoder.encode(s), before, name)
            XCTAssertNotEqual(try Self.encoder.encode(shown), before, "\(name): the copy is what plays")
            var back = s; d.apply(to: &back)
            XCTAssertEqual(try Self.encoder.encode(back), before, "\(name): putting back what was read writes nothing")
        }
        // on the real audio unit: a key held, heard, and let go; the session it would save is byte for byte what it was
        let host = SessionHost(), s = O.doc(drum: false)
        host.load(s); SessionHost.turn(); host.hold([48, 52, 55, 59, 60, 64, 67, 71])
        let saved = try Self.encoder.encode(host.au.uiSceneDocument())
        _ = host.run(to: 4, frames: 256)
        host.au.setOutKeysHeld(OutKeysHeld(keys: [OutKeyHeld(key: .outMute(1), lit: true), OutKeyHeld(key: .halfMute(0), lit: true)]), compose: true); SessionHost.turn()
        let mark = host.events.count
        host.play(to: 12, frames: 256)
        let during = host.events[mark...].filter { $0.isNoteOn && Double($0.sample) > 4.5 * 24_000 }
        XCTAssertFalse(during.contains { $0.cable == 2 }, "output B is muted while its M is held")
        XCTAssertTrue(during.contains { $0.cable == 3 }, "…and the others play")
        XCTAssertEqual(try Self.encoder.encode(host.au.uiSceneDocument()), saved, "nothing is stored while the fingers are down")
        XCTAssertEqual(try Self.encoder.encode(SessionHost.saved(host.au.uiSceneDocument())), try Self.encoder.encode(SessionHost.saved(s)), "…and a host that saves now saves the session as it was")
        host.au.setOutKeysHeld(.none, compose: true); SessionHost.turn()
        let mark2 = host.events.count
        host.play(to: 20, frames: 256)
        XCTAssertTrue(host.events[mark2...].contains { $0.isNoteOn && $0.cable == 2 }, "the hold ends: B is back")
        host.stop(256)
        XCTAssertEqual(SessionCompare.hanging(host.events), [], "every note-on has its note-off")
        // a load lets go of every key (§4.5)
        host.au.setOutKeysHeld(OutKeysHeld(keys: [OutKeyHeld(key: .outSolo(0), lit: true)]), compose: true)
        host.load(O.doc(drum: true)); SessionHost.turn()
        XCTAssertTrue(host.au.outKeysHeld.isEmpty, "a session loading ends every press")
        XCTAssertNil(host.au.uiSceneDocument().euclideousOutputSoloMask, "…and stores nothing")
    }
    /// Tests 5 and 7, read from the source: an M on a half lifts into the PLAY button's own function, an M on an output into the output mute's own funnel with a new step, an S into the page's latch, which records no undo step;
    /// and the PLAY button itself runs the two functions the keys' arithmetic runs.
    func testTheTapsUseTheirOwnFunnels() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let page = try String(contentsOf: root.appendingPathComponent("UI/EuclideousPage.swift"), encoding: .utf8), rootView = try String(contentsOf: root.appendingPathComponent("Shared/FourfoldRootView.swift"), encoding: .utf8)
        func body(_ src: String, from: String, to: String) throws -> String { let a = try XCTUnwrap(src.range(of: from)), b = try XCTUnwrap(src.range(of: to, range: a.upperBound..<src.endIndex)); return String(src[a.upperBound..<b.lowerBound]) }
        let up = try body(page, from: "private func outKeyUp(_ k: OutKey, keeps: Bool?) {", to: "\n    }\n")
        XCTAssertTrue(up.contains("case let .halfMute(p): cardBackToggle(p / 2, p % 2 == 1 ? .notes : .riff, want: keeps.map { !$0 })"))
        XCTAssertTrue(up.contains("case let .outMute(o): onEditOutputMute(true) { outLive.tapTile(&$0[o], output: o, shown:"))
        XCTAssertTrue(up.contains("onOutKeyUp(k, writes && k.isSolo)"))
        let toggle = try body(page, from: "private func cardBackToggle(_ idx: Int, _ part: EuclideousCardPart, want: Bool? = nil) {", to: "\n    }\n")
        XCTAssertTrue(toggle.contains("switch euclideousPartPlayTapKind(lines[idx], second: isNotes, masterOn: masterOn) {"))
        XCTAssertTrue(toggle.contains("case .enableWithMaster: onEnableLanePartSolo(idx, isNotes)")); XCTAssertTrue(toggle.contains("case .lane: edit(idx) { if euclideousPartPlayIsOn($0, second: isNotes) != want { euclideousPartPlayToggle(&$0, second: isNotes) } }"), "a plain tap (want nil) always toggles; OUT's M writes only what the key showed")
        let down = try body(rootView, from: "func outKeyDown(_ k: OutKeyHeld) {", to: "\n    }\n"), lift = try body(rootView, from: "func outKeyUp(_ k: OutKey, latch: Bool) {", to: "\n    }\n")
        for src in [down, lift] { XCTAssertFalse(src.contains("euclideousRecordUndo"), "neither a finger down nor an S's tap is an undo step"); XCTAssertFalse(src.contains("checkpoint")) }
        XCTAssertFalse(down.contains("editDocument"), "a finger down writes nothing")
        XCTAssertTrue(lift.contains("saveSoloMasks()")); XCTAssertTrue(lift.contains("au?.editDocument { $0.euclideousOutputSoloMask = v == 0 ? nil : v }"))
    }

    // MARK: test 7 — M is the PLAY button, S is MIX's S

    func testMIsThePlayButton() {
        var g = G.SplitMix(0x0A11_0007)
        // the PLAY button's own behaviour, case by case
        var mel = G.melodic(); mel.riffOn = true; mel.notesOn = true; mel.enabled = false
        var d = OutKeysDoc(lines: [mel, mel, mel, mel])
        XCTAssertFalse(d.isLit(.halfMute(0))); d.tap(.halfMute(0)); XCTAssertEqual(d.lines[0].riffOn, false); XCTAssertEqual(d.lines[0].enabled, false, "off never starts the lane"); XCTAssertTrue(d.isLit(.halfMute(0)))
        d.tap(.halfMute(0)); XCTAssertEqual(d.lines[0].riffOn, true); XCTAssertEqual(d.lines[0].enabled, true, "on starts the lane"); XCTAssertFalse(d.isLit(.halfMute(0)))
        var empty = G.melodic(); empty.litNotes = 0; empty.notesLitOrder = nil; empty.notesOn = nil
        d = OutKeysDoc(lines: [empty, mel, mel, mel])
        XCTAssertTrue(d.isLit(.halfMute(1)), "a stack with nothing lit shows off, as its PLAY button does: a new melodic session's four STACK Ms are lit")
        d.tap(.halfMute(1)); XCTAssertEqual(d.lines[0].litNotesResolved, 1, "and its tap lights the lowest note, as PLAY STACK's does"); XCTAssertFalse(d.isLit(.halfMute(1)))
        d.tap(.halfMute(1)); XCTAssertEqual(d.lines[0].notesOn, false); XCTAssertEqual(d.lines[0].litNotesResolved, 1); XCTAssertTrue(d.isLit(.halfMute(1)))
        var kit = G.drum(); kit.swapOn = false
        d = OutKeysDoc(lines: [kit, kit, kit, kit])
        XCTAssertTrue(d.isLit(.halfMute(3)), "a kit with SWAP | LAYER off shows off"); d.tap(.halfMute(3)); XCTAssertEqual(d.lines[1].swapOn, true); XCTAssertEqual(d.lines[1].notesOn, true); XCTAssertFalse(d.isLit(.halfMute(3)))
        d.tap(.halfMute(3)); XCTAssertEqual(d.lines[1].notesOn, false); XCTAssertEqual(d.lines[1].swapOn, true, "off leaves SWAP | LAYER as it is")
        // a header master that is off lights no M; turning a half on under it turns the master on, and in MELODIC that half off on the other lanes
        var off = mel; off.riffOn = false
        d = OutKeysDoc(lines: [off, mel, mel, mel], masters: OutGridMasters(riff: false, stack: true, drum: true, kit: true))
        XCTAssertEqual((0..<8).map { d.isLit(.halfMute($0)) }, [true, false, false, false, false, false, false, false], "the masters light no M")
        d.tap(.halfMute(0)); XCTAssertTrue(d.masters.riff); XCTAssertEqual(d.lines.map { $0.riffOnResolved }, [true, false, false, false])
        d = OutKeysDoc(lines: [kit, kit, kit, kit], masters: OutGridMasters(riff: true, stack: true, drum: true, kit: false))
        d.tap(.halfMute(1)); XCTAssertTrue(d.masters.kit); XCTAssertEqual(d.lines.map { $0.swapOnResolved && $0.notesOnResolved }, [true, false, false, false], "a drum session's other lanes are left as they were")
        // and always: lit is the PLAY button's off, a tap flips it, on documents of every kind
        for i in 0..<400 {
            let drum = i % 2 == 1
            let lines = O.lanes(drum: drum) { l, _ in
                if g.next() % 3 == 0 { l.riffOn = g.next() % 2 == 0 }; if g.next() % 3 == 0 { l.notesOn = g.next() % 2 == 0 }; if g.next() % 4 == 0 { l.enabled = false }
                if drum { l.swapOn = g.next() % 2 == 0 } else if g.next() % 3 == 0 { l.litNotes = 0; l.notesLitOrder = nil }
            }
            var d = OutKeysDoc(lines: lines, masters: OutGridMasters(riff: g.next() % 4 != 0, stack: g.next() % 4 != 0, drum: g.next() % 4 != 0, kit: g.next() % 4 != 0))
            for p in 0..<8 {
                XCTAssertEqual(d.isLit(.halfMute(p)), !euclideousPartPlayIsOn(d.lines[p / 2], second: p % 2 == 1))
                let was = d.isLit(.halfMute(p)); d.tap(.halfMute(p))
                XCTAssertNotEqual(d.isLit(.halfMute(p)), was, "document \(i), part \(p): a tap on M always flips it")
                XCTAssertEqual(d.isLit(.halfMute(p)), !euclideousPartPlayIsOn(d.lines[p / 2], second: p % 2 == 1))
            }
            // through a save and a load, and a scene load, the key still says what the button says: both read the session and nothing else
            var s = O.doc(drum: drum); d.apply(to: &s)
            let opened = PresetStore.decode(try! Self.encoder.encode(s))!
            XCTAssertEqual(OutKey.all.map { OutKeysDoc(opened).isLit($0) }, OutKey.all.map { OutKeysDoc(s).isLit($0) })
        }
    }
    func testSIsMixsS() {
        var d = OutKeysDoc(lines: O.lanes(drum: false), laneSolo: 0b0100, partSolo: 0b0000_0010)
        XCTAssertEqual((0..<8).map { d.isLit(.halfSolo($0)) }, [false, true, false, false, true, true, false, false], "an older lane solo shows as its two parts")
        d.tap(.halfSolo(4))
        XCTAssertEqual(d.partSolo, 0b0010_0010); XCTAssertEqual(d.laneSolo, 0, "the first tap folds the lane mask in, as MIX's S does")
        d.tap(.halfSolo(7)); XCTAssertEqual(d.partSolo, 0b1010_0010)
        var s = O.doc(drum: false); d.apply(to: &s)
        XCTAssertEqual(s.euclideousPartSoloMask, 0b1010_0010); XCTAssertNil(s.euclideousSoloMask); XCTAssertNil(s.euclideousOutputSoloMask)
        // a finger on a lit S un-solos while it is down (MIX's own held solo can only add)
        XCTAssertEqual(d.showing(OutKeysHeld(keys: [OutKeyHeld(key: .halfSolo(1), lit: false)])).partSolo, 0b1010_0000)
    }

    // MARK: test 8 — where a half's solo and an output's cross, with the keys

    func testLaneOnesKitAndOutputCSoloed() {
        let s = O.doc(drum: true, { l, i in if i == 0 { l.notesOutMask = 0b0110; l.swapOn = true; l.swapMode = .layer } })
        var d = OutKeysDoc(s); d.tap(.halfSolo(1)); d.tap(.outSolo(2))
        var stored = s; d.apply(to: &stored)
        let e = Self.render(stored)
        XCTAssertGreaterThan(e.noteOns, 8); XCTAssertEqual(Set(e.ev.map { $0.cable }), [0, 3], "only lane 1's kit is heard, on C only")
        var both = d; both.tap(.halfMute(1)); XCTAssertTrue(both.isLit(.halfMute(1)) && both.isLit(.halfSolo(1)))
        var silent = s; both.apply(to: &silent)
        XCTAssertEqual(Self.render(silent).noteOns, 0, "a half with M and S both lit is silent")
        // the same with fingers, storing nothing
        let held = OutKeysHeld(keys: [OutKeyHeld(key: .halfSolo(1), lit: true), OutKeyHeld(key: .outSolo(2), lit: true)])
        XCTAssertEqual(Self.render(outKeysRenderDoc(s, held: held)).text, e.text)
    }

    // MARK: test 9 — a key held across a scene load and a REVERT

    func testAKeyHeldAcrossASceneLoadStaysAsItShows() {
        for drum in [false, true] {
            // scene 0: lane 1's first half plays, output B sounds. Scene 1: lane 1's first half is off, output B is muted.
            var s = O.doc(drum: drum); fourfoldCaptureScene(0, in: &s)
            s.euclideousLines?[0].riffOn = false; s.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0, 0xFFFF, 0xFFFF]); fourfoldCaptureScene(1, in: &s)
            fourfoldLoadScene(0, in: &s)
            let m = OutKeyHeld(key: .halfMute(0), lit: true), b = OutKeyHeld(key: .outMute(1), lit: true), held = OutKeysHeld(keys: [m, b])
            XCTAssertTrue(OutKeysDoc(s).showing(held).isLit(.halfMute(0)))
            // the scene that has them on loads under the fingers: nothing to flip, and they still show lit
            var one = s; fourfoldLoadScene(1, in: &one)
            XCTAssertEqual(outKeysRenderDoc(one, held: held), one)
            // back to the scene that plays them (a load, or a REVERT): the keys stay as they show until the fingers lift…
            var zero = one; fourfoldLoadScene(0, in: &zero)
            let shown = OutKeysDoc(zero).showing(held)
            XCTAssertTrue(shown.isLit(.halfMute(0)) && shown.isLit(.outMute(1)), "an M held across a scene load stays muted")
            let e = Self.render(outKeysRenderDoc(zero, held: held))
            XCTAssertFalse(e.ev.contains { $0.cable == 2 }, "output B stays silent under the finger")
            // …then they show what the scene holds, and nothing was stored
            XCTAssertFalse(OutKeysDoc(zero).isLit(.halfMute(0))); XCTAssertFalse(OutKeysDoc(zero).isLit(.outMute(1)))
            XCTAssertEqual(zero, s, "the session is the scene's, as if no finger had been down")
            XCTAssertFalse(fourfoldSceneEdited(document: zero), "a hold marks no scene edited")
            // a key that shows unlit, held as the scene that mutes it loads, keeps playing
            let open = OutKeysHeld(keys: [OutKeyHeld(key: .outMute(1), lit: false), OutKeyHeld(key: .halfMute(0), lit: false)])
            let through = OutKeysDoc(one).showing(open)
            XCTAssertFalse(through.isLit(.outMute(1)) || through.isLit(.halfMute(0)))
            XCTAssertTrue(Self.render(outKeysRenderDoc(one, held: open)).ev.contains { $0.cable == 2 })
        }
    }
    /// The same on the real audio unit, whose prepared landing is built off the render thread from the scene's own document: the key under a finger goes into it.
    func testAKeyHeldAcrossALandingOnTheAudioUnit() throws {
        var s = O.doc(drum: false); s.fourfoldSceneSwitch = .bar
        s.euclideousLines?[1].riffOn = false; fourfoldCaptureScene(0, in: &s)                         // scene 0: lane 2's riff, which is on output B alone, is off
        s.euclideousLines?[1].riffOn = true; fourfoldCaptureScene(1, in: &s); fourfoldLoadScene(0, in: &s)   // scene 1: it plays
        let host = SessionHost(); host.load(s); SessionHost.turn(); host.hold([48, 52, 55, 59, 60, 64, 67, 71])
        _ = host.run(to: 2, frames: 256)
        host.au.setOutKeysHeld(OutKeysHeld(keys: [OutKeyHeld(key: .outMute(1), lit: true)]), compose: true); SessionHost.turn()
        host.au.sceneTap(1, enabled: true)
        let mark = host.events.count
        host.playTicking(to: 13, frames: 256)
        XCTAssertEqual(host.au.uiSceneDocument().fourfoldActiveSceneResolved, 1, "the scene landed")
        XCTAssertEqual(host.au.uiSceneDocument().euclideousLinesResolved[1].riffOnResolved, true)
        XCTAssertFalse(host.events[mark...].contains { $0.isNoteOn && $0.cable == 2 && Double($0.sample) > 2.5 * 24_000 }, "the M held across the scene load keeps output B silent")
        XCTAssertTrue(host.au.uiSceneDocument().euclideousOutputMutesResolved.isAllDefault, "…and the session has no mute in it")
        host.au.setOutKeysHeld(.none, compose: true); SessionHost.turn()
        let mark2 = host.events.count
        host.playTicking(to: 21, frames: 256)
        XCTAssertTrue(host.events[mark2...].contains { $0.isNoteOn && $0.cable == 2 }, "the finger lifts: B plays what the scene holds")
        host.stop(256)
        XCTAssertEqual(SessionCompare.hanging(host.events), [])
    }

    // MARK: test 10 — ten thousand presses

    /// Long gates, ties, ratchets, fills, ALT and scene loads under 10,000 random presses, taps and holds on all 24 keys: every note-on has its note-off, and nothing is left sounding.
    func testTenThousandPressesLeaveNothingSounding() {
        var g = G.SplitMix(0x7E57_0010), presses = 0, docs = 0
        while presses < 10_000 {
            let drum = docs % 2 == 1; docs += 1
            var s = O.doc(drum: drum) { l, i in
                l.rate = [.r1_16, .r1_8, .r1_32, .r1_16][i]; l.gate = [0.4, 2.5, 1.0, 6.0][i]
                if !drum { l.notesRing = i % 2 == 0 ? true : nil; l.riffOnRest = [.tie, .skip, .repeatLast, .tie][i]; l.notesGate = [3.0, 0.5, 1.0, 8.0][i] }
                l.altUnit = .hit; l.altMainCount = 2; l.altAltCount = 1; l.altRiff = EuclideousAltPart(outOn: true, out: [0b1000, 0b0001, 0, 0b0110][i]); l.altNotes = EuclideousAltPart(outOn: i % 2 == 0, out: 0b0101)
                if i % 2 == 1 { l.fillOn = true; l.fillBars = [Bool](repeating: true, count: 8); l.fillSpeed = UInt8(1 + i); l.fillLength = 1 }
            }
            var r = EmitterRatchetSet(); r[0] = EmitterRatchet(on: true, steps: 2, hits: 1, offset: 0, chance: 100, strikes: 3); r[2] = EmitterRatchet(on: true, steps: 3, hits: 2, offset: 0, chance: 100, strikes: 4); s.euclideousEmitterRatchets = r
            s.euclideousEmitterCCs = CCPartsAsSavedTests.slots(turn: docs % 4)
            fourfoldCaptureScene(0, in: &s); var t = s; t.euclideousLines?[2].riffOn = false; t.euclideousLines?[0].notesOn = false; t.euclideousOutputMutes = O.cells([0, 1, 0, 2], [0xFFFF, 0, 0x0FF0, 0xFFFF]); fourfoldCaptureScene(3, in: &t); s = t; fourfoldLoadScene(0, in: &s)

            let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag(); let sr = 48_000.0, tempo = 120.0, frames: UInt32 = [64, 256, 1024][docs % 3]
            for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
            var ts = 0.0, fingers = OutKeyFingers<Int>(), held = OutKeysHeld(), box = O.box(s), dirty = false, next = 0
            func now() -> Double { ts / sr }
            for _ in 0..<1700 {
                // a finger lands, or one lifts (a tap or a hold), or a scene loads; then a few windows play
                let roll = g.next() % 100
                if roll < 45, fingers.keys.count < 8 {
                    let k = OutKey(index: Int(g.next() % 24))!, shown = OutKeysDoc(s).showing(held)
                    for say in fingers.began(next, on: k, storedLit: shown.isLit(k), at: now() - (g.next() % 2 == 0 ? 0 : 1)) { if case let .down(k, lit) = say { var h = OutKeyHeld(key: k, lit: lit); if case let .outMute(o) = k, !lit { var m = OutKeysDoc(s).mutes[o]; _ = outTileTap(&m, remembered: nil); h.mute = m }; held.keys.append(h); presses += 1; dirty = true } }
                    next += 1
                } else if roll < 90, let k = fingers.keys.first {
                    let id = (0..<next).first { i in var f = fingers; return f.lifted(i, at: 0).contains { if case let .up(x, _) = $0 { return x == k }; return false } }!
                    for say in fingers.lifted(id, at: now()) { if case let .up(k, keeps) = say {
                        held.keys.removeAll { $0.key == k }
                        if let keeps, OutKeysDoc(s).isLit(k) != keeps { var d = OutKeysDoc(s); d.tap(k); d.apply(to: &s) }
                        dirty = true
                    } }
                } else if roll < 94 { fourfoldLoadScene(g.next() % 2 == 0 ? 0 : 3, in: &s); dirty = true }
                if dirty { box = O.box(outKeysRenderDoc(s, held: held)); dirty = false }
                for _ in 0..<(1 + Int(g.next() % 6)) {
                    router.process(box: box, pool: np, playing: true, beatPos: ts * tempo / 60 / sr, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
                    ts += Double(frames)
                }
            }
            // every finger lifts as a hold; the session plays on, then the host stops
            for say in fingers.endAll() { if case let .up(k, _) = say { held.keys.removeAll { $0.key == k } } }
            XCTAssertTrue(held.isEmpty)
            box = O.box(s)
            for _ in 0..<200 { router.process(box: box, pool: np, playing: true, beatPos: ts * tempo / 60 / sr, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag); ts += Double(frames) }
            router.process(box: box, pool: np, playing: false, beatPos: ts * tempo / 60 / sr, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
            var bal: [Int: Int] = [:]
            for m in e.ev where m.a & 0xF0 == 0x90 || m.a & 0xF0 == 0x80 { let on = m.a & 0xF0 == 0x90 && m.c > 0; bal[Int(m.cable) << 11 | Int(m.a & 0x0F) << 7 | Int(m.b), default: 0] += on ? 1 : -1; if bal[Int(m.cable) << 11 | Int(m.a & 0x0F) << 7 | Int(m.b)]! < 0 { XCTFail("document \(docs): a note-off with no note-on, cable \(m.cable) note \(m.b)"); return } }
            XCTAssertEqual(bal.filter { $0.value != 0 }.count, 0, "document \(docs): notes left sounding: \(bal.filter { $0.value != 0 }.keys.sorted().map { "cable \($0 >> 11) note \($0 & 127)" })")
            XCTAssertGreaterThan(e.noteOns, 200, "document \(docs) sounded")
        }
        XCTAssertGreaterThanOrEqual(presses, 10_000)
    }
    /// A silenced half or output keeps walking and comes back on the hit it would have reached (§3.6): after a held M or S ends, what plays is what would have played had no finger ever been down. (Documents without an output
    /// ratchet or a riff CLIMB: those two count only what was struck, today as before, which the findings say.)
    func testASilencedHalfComesBackOnTheHitItWouldHaveReached() {
        for drum in [false, true] {
            let s = O.doc(drum: drum) { l, i in l.steps = [8, 7, 16, 5][i]; l.pulses = [5, 3, 7, 2][i]; l.rate = [.r1_16, .r1_8, .r1_16, .r1_8][i] }
            let plain = CCPartsAsSavedTests.render([(s, 48)], frames: 256)
            for k in OutKey.all {
                let held = OutKeysHeld(keys: [Self.landed(k, on: OutKeysDoc(s))])
                let e = CCPartsAsSavedTests.render([(s, 8), (outKeysRenderDoc(s, held: held), 21.37), (s, 48)], frames: 256)
                // from two bars after the hold ends (ringing notes and held legato have ended by then) every note-on is the plain run's
                func ons(_ r: G.Rec) -> [String] { r.ev.filter { $0.a & 0xF0 == 0x90 && $0.c > 0 && $0.t >= Int64(30 * 24_000) }.map { "\($0.t) \($0.cable) \($0.a) \($0.b) \($0.c)" } }
                XCTAssertEqual(ons(e), ons(plain), "\(drum ? "drum" : "melodic") \(k): after the hold, the session plays what it would have played")
                XCTAssertGreaterThan(ons(e).count, 50)
                if k.index % 4 == 0 { XCTAssertNotEqual(e.text, plain.text, "\(k): the hold was heard") }
            }
        }
    }
    /// Test 3 at the three buffer sizes, on the documents with the most in them.
    func testSoloIsMuteAtEveryBufferSize() {
        for (name, d) in Self.goldens where name.hasSuffix("cells-ratch") || name.hasSuffix("alt-out") || name.hasSuffix("fill") || name.hasSuffix("mute-cells") || name.hasPrefix("out/seeded-0") {
            for frames: UInt32 in [64, 1024] { for solo: UInt8 in [0b0001, 0b0110, 0b1011] {
                var soloed = d; soloed.euclideousOutputSoloMask = solo
                XCTAssertEqual(Self.render(soloed, frames: frames).text, Self.render(Self.mutedOutside(d, solo: solo), frames: frames).text, "\(name) at \(frames), \(String(solo, radix: 2))")
            } }
        }
    }

    // MARK: test 12 — the frames

    private func width(_ t: String, _ size: CGFloat, mono: Bool = false) -> CGFloat { (t as NSString).size(withAttributes: [.font: mono ? NSFont.monospacedSystemFont(ofSize: size, weight: .heavy) : NSFont.systemFont(ofSize: size, weight: .heavy)]).width }
    /// §1's numbers at the reference: the panel of Paul's screenshot, 380.5 × 319, whose content below the tab strip is 364.5 × 279 from (8, 32). Since Paul's word of 2026-12-30 ("narrow the height of the top M/S buttons") the lane
    /// keys are as tall as the outputs' keys, 25.7 here where the ferry had 36, and the rows 52.4 where it had 47.25; the widths are the ferry's.
    func testTheFramesAtTheReference() {
        let f = outKeyFrames(panel: CGSize(width: 380.5, height: 319)), e: CGFloat = 0.0001
        func same(_ a: CGRect, _ b: CGRect, _ what: String, line: UInt = #line) { XCTAssertTrue(abs(a.minX - b.minX) < e && abs(a.minY - b.minY) < e && abs(a.width - b.width) < e && abs(a.height - b.height) < e, "\(what): \(a), expected \(b)", line: line) }
        XCTAssertEqual(f.origin, CGPoint(x: 8, y: 32)); XCTAssertEqual(f.size, CGSize(width: 364.5, height: 279)); XCTAssertEqual(f.layout, .keys)
        XCTAssertEqual(f.outColumnW, 53); XCTAssertEqual(f.outColumnX, 311.5, accuracy: e); XCTAssertEqual(f.gridW, 306.5, accuracy: e, "§1.1")
        XCTAssertEqual(f.columnW, 73.625, accuracy: e); XCTAssertEqual(f.buttonW, 35.5625, accuracy: e); XCTAssertEqual(f.columnX(1) - f.columnX(0) - f.columnW, 4, accuracy: e, "§1.2")
        // all 24 keys are one height: (279 − 22) ÷ 10
        XCTAssertEqual(f.laneKeyH, 25.7, accuracy: e); XCTAssertEqual(f.outKeyH, f.laneKeyH, accuracy: e, "a lane key is as tall as an output's key")
        same(f.laneKey(part: 0, solo: false), CGRect(x: 0, y: 0, width: 35.5625, height: 25.7), "lane 1's first M"); XCTAssertEqual(f.laneKey(part: 0, solo: true).minY, 26.7, accuracy: e); XCTAssertEqual(f.laneKey(part: 1, solo: true).maxY, 52.4, accuracy: e, "M, 1, S")
        XCTAssertEqual(f.laneKey(part: 1, solo: false).minX - f.laneKey(part: 0, solo: false).maxX, 2.5, accuracy: e); XCTAssertEqual(f.laneKey(part: 7, solo: false).maxX, 306.5, accuracy: e)
        XCTAssertEqual(f.rowY(0), 57.4, accuracy: e, "5 below the lane keys"); XCTAssertEqual(f.rowH, 52.4, accuracy: e); XCTAssertEqual(f.rowY(1) - f.rowY(0) - f.rowH, 4, accuracy: e); XCTAssertEqual(f.rowY(3) + f.rowH, 279, accuracy: e, "§1.4")
        same(f.button(output: 2, lane: 3, second: true), CGRect(x: f.laneKey(part: 7, solo: false).minX, y: f.rowY(2), width: f.buttonW, height: f.rowH), "a half's routing buttons are under its keys, at the half's width and the row's height")
        same(f.outKey(output: 0, solo: false), CGRect(x: 311.5, y: 57.4, width: 34, height: 25.7), "A's M"); XCTAssertEqual(f.outKey(output: 0, solo: true).minY, 57.4 + 25.7 + 1, accuracy: e); XCTAssertEqual(f.outKey(output: 3, solo: true).maxY, 279, accuracy: e, "§1.5")
        same(f.letterColumn(output: 1), CGRect(x: 346.5, y: f.rowY(1), width: 18, height: f.rowH), "B's letter"); XCTAssertEqual(f.letterColumn(output: 1).minX - f.outKey(output: 1, solo: false).maxX, 1, accuracy: e)
        XCTAssertEqual(f.letter(output: 1, painted: false).midY, f.letterColumn(output: 1).midY, accuracy: e, "centred in the last 18")
        same(f.corner, CGRect(x: 311.5, y: 0, width: 53, height: 52.4), "§1.6: the corner, over the OUT column and as tall as the lane keys")
        same(f.ground, CGRect(x: 309, y: 0, width: 53 + 2.5 + 8, height: 279), "§1.7: from 2.5 before the column to the panel's trailing edge, from the top of the lane keys to the bottom of the last row")
        // §1.8: a key's touch area reaches halfway across each gap beside it; none overlaps another or a routing button
        same(f.touch(.halfMute(1)), CGRect(x: 38.0625 - 1.25, y: 0, width: 35.5625 + 1.25 + 2, height: 25.7 + 0.5), "a second half's M"); same(f.touch(.halfSolo(2)), CGRect(x: 77.625 - 2, y: 26.2, width: 35.5625 + 2 + 1.25, height: 25.7 + 0.5 + 2.5), "a first half's S")
        same(f.touch(.outMute(1)), CGRect(x: 311.5 - 2.5, y: f.rowY(1) - 2, width: 34 + 2.5 + 0.5, height: 25.7 + 2 + 0.5), "B's M"); XCTAssertEqual(f.touch(.outSolo(3)).maxY, 279, accuracy: e)
        // §2.8: inside a routing button
        let b = f.button(output: 0, lane: 0, second: false), pitch = (f.rowH - 19.25) / 8
        XCTAssertEqual(f.slot(rank: 8, in: b).minY - b.minY, 4, accuracy: e); XCTAssertEqual(f.slot(rank: 7, in: b).minY - f.slot(rank: 8, in: b).minY, pitch, accuracy: e, "a pitch of (height − 19.25) ÷ 8"); XCTAssertEqual(pitch, 4.14375, accuracy: e)
        XCTAssertEqual(f.slot(rank: 3, in: b).height, pitch * 0.83, accuracy: e); XCTAssertEqual(f.slot(rank: 3, in: b).minX - b.minX, 4.5, accuracy: e); XCTAssertEqual(b.maxX - f.slot(rank: 3, in: b).maxX, 4.5, accuracy: e)
        XCTAssertEqual(f.drumSlot(in: b).minY - b.minY, 4.5, accuracy: e); XCTAssertEqual(b.maxY - f.drumSlot(in: b).maxY, 16.25, accuracy: e)
        XCTAssertEqual(b.maxY - f.label(in: b).minY, 15.75, accuracy: e); XCTAssertEqual(b.maxY - f.gateLine(in: b, length: 9).minY, 5, accuracy: e); XCTAssertEqual(f.gateLine(in: b, length: 9).minX - b.minX, 4.5, accuracy: e)
        XCTAssertFalse(f.underFloor)
        // §5.3: the painted cells under a letter: 16 segments in two rows of eight, 16 wide, each row 2.5 tall and 1 apart, 3 below the letter, the pair centred in the row
        let l = f.letter(output: 2, painted: true), first = f.segment(0, output: 2), last = f.segment(15, output: 2), col = f.letterColumn(output: 2)
        XCTAssertEqual(first.minY - l.maxY, 3, accuracy: e); XCTAssertEqual(first.height, 2.5); XCTAssertEqual(f.segment(8, output: 2).minY - first.maxY, 1, accuracy: e); XCTAssertEqual(last.maxX - first.minX, 16 - 0.5, accuracy: e)
        XCTAssertEqual((first.minX + last.maxX) / 2, col.midX, accuracy: e); XCTAssertEqual((l.minY + last.maxY) / 2, col.midY, accuracy: e, "the pair is centred in the row")
        same(f.letterZone(output: 2), CGRect(x: 346.5 - 0.5, y: f.rowY(2), width: 18 + 0.5 + 8, height: f.rowH), "its column, the space beside it to the panel's edge, and the row's height")
    }
    /// Every FULL layout, and the Controller's side (never smaller than the FULL page's landscape panel): everything inside the panel, nothing overlapping, nothing clipped, no floor reached. Prints each layout's frames.
    func testTheFramesAtEveryFullLayout() {
        var gave: [String] = [], under: [String] = []
        for (name, panel, tabRow, scale) in OutGridTests.layouts where tabRow {
            let f = outKeyFrames(panel: panel, tabRow: true), eps: CGFloat = 0.001
            Self.report("OUT KEYS \(name): panel \(String(format: "%.1f × %.1f", panel.width, panel.height)) content \(String(format: "%.1f × %.1f", f.size.width, f.size.height)) lane key \(String(format: "%.1f × %.1f", f.buttonW, f.laneKeyH)) button \(String(format: "%.1f × %.1f", f.buttonW, f.rowH)) output key \(String(format: "%.1f × %.1f", f.outKeyW, f.outKeyH)) letter \(String(format: "%.0f", f.letterW)) scale \(String(format: "%.3f", scale)); on the screen: button \(String(format: "%.1f × %.1f", f.buttonW * scale, f.rowH * scale)), lane key \(String(format: "%.1f × %.1f", f.buttonW * scale, f.laneKeyH * scale)), output key \(String(format: "%.1f × %.1f", f.outKeyW * scale, f.outKeyH * scale))")
            if f.outKeyW < 34 || f.letterW < 18 { gave.append(name) }
            XCTAssertEqual(f.laneKeyH, f.outKeyH, accuracy: eps, "\(name): all 24 keys are one height")
            if f.underFloor { under.append(name) }
            let body = euclideousSeqTabBodySize(panelWidth: panel.width, panelHeight: panel.height); XCTAssertEqual(f.size.width, body.width, accuracy: eps); XCTAssertEqual(f.size.height, body.height, accuracy: eps, "the body every other tab has")
            var all: [(String, CGRect)] = OutKey.all.map { ("\($0)", f.key($0)) } + (0..<4).map { ("letter \($0)", f.letterColumn(output: $0)) } + [("corner", f.corner)]
            for o in 0..<4 { for p in 0..<8 { all.append(("button \(p) \(o)", f.button(output: o, lane: p / 2, second: p % 2 == 1))) } }
            XCTAssertEqual(all.count, 24 + 4 + 1 + 32)
            let area = CGRect(origin: .zero, size: f.size)
            for (i, a) in all.enumerated() {
                XCTAssertTrue(area.insetBy(dx: -eps, dy: -eps).contains(a.1), "\(name): \(a.0) \(a.1) leaves the panel")
                for b in all[(i + 1)...] { XCTAssertFalse(a.1.insetBy(dx: eps, dy: eps).intersects(b.1), "\(name): \(a.0) and \(b.0) overlap") }
            }
            // the touch areas tile without overlapping each other or a routing button
            let touches = OutKey.all.map { f.touch($0) }
            for (i, a) in touches.enumerated() { for b in touches[(i + 1)...] { XCTAssertFalse(a.insetBy(dx: eps, dy: eps).intersects(b), "\(name): two keys' touch areas overlap") }
                for o in 0..<4 { for p in 0..<8 { XCTAssertFalse(a.insetBy(dx: eps, dy: eps).intersects(f.button(output: o, lane: p / 2, second: p % 2 == 1)), "\(name): a key's touch area reaches a routing button") } } }
            let ground = f.ground.insetBy(dx: -eps, dy: -eps); XCTAssertTrue(ground.contains(f.corner), name); for o in 0..<4 { XCTAssertTrue(ground.contains(f.outKey(output: o, solo: true)) && ground.contains(f.letterColumn(output: o)), "\(name): row \(o) on the OUT column's ground") }
            // floors (§1.10), in page points and on the screen as the earlier ferry measured them
            XCTAssertGreaterThanOrEqual(f.buttonW, 32, name); XCTAssertGreaterThanOrEqual(f.rowH, 44, name); XCTAssertGreaterThanOrEqual(f.laneKeyH, 20, name); XCTAssertGreaterThanOrEqual(f.outKeyW, 28, name); XCTAssertGreaterThanOrEqual(f.outKeyH, 20, name); XCTAssertGreaterThanOrEqual(f.letterW, 14, name)
            // nothing clips: the longest labels inside a button's slots' width, the letters in their places, and the corner's word and arrow in the corner
            let b = f.button(output: 1, lane: 2, second: true), label = f.label(in: b)
            for t in ["E♭3", "127", "B♭-1"] { XCTAssertLessThanOrEqual(width(t, 10, mono: true), f.slotW + eps, "\(name): \(t)") }
            XCTAssertGreaterThanOrEqual(label.height, 10.75 - eps, "\(name): the label's line"); XCTAssertLessThanOrEqual(label.maxY, f.gateLine(in: b, length: 1).minY + eps)
            for r in 1...8 { XCTAssertTrue(b.contains(f.slot(rank: r, in: b))); XCTAssertLessThanOrEqual(f.slot(rank: r, in: b).maxY, label.minY + eps, "\(name): the slots end above the label's line") }
            XCTAssertLessThanOrEqual(f.drumSlot(in: b).maxY, label.minY + eps)
            for t in ["A", "B", "C", "D"] { XCTAssertLessThanOrEqual(width(t, 16), f.letterW, "\(name): \(t)") }
            XCTAssertLessThanOrEqual(width("M", 12.5), f.buttonW - 8); XCTAssertLessThanOrEqual(width("M", 11), f.outKeyW - 8); XCTAssertLessThanOrEqual(width("OUT", 13) + 4 + 10, f.outColumnW, "\(name): OUT and its arrow")
            XCTAssertLessThanOrEqual(16 + 3 + 6, f.rowH, "\(name): a letter with its painted cells under it")
        }
        XCTAssertEqual(gave, [], "no FULL layout makes §1.10 give way"); XCTAssertEqual(under, [], "none is under a floor")
        Self.report("OUT KEYS: FULL layouts where 1.10 gave way: \(gave); still under a floor: \(under)")
    }
    /// §1.10 — what gives, and in which order; and the Minis' view sizes (§6.3: for Paul's pictures only; nothing of this layout is built into them).
    func testTheFloors() {
        func f(_ w: CGFloat, _ h: CGFloat) -> OutGridFrames { outKeyFrames(panel: CGSize(width: w + 16, height: h + 16), tabRow: false) }
        // height (Paul 2026-12-30): the lane keys are as tall as the outputs' keys, (height − 22) ÷ 10, never over 36; the rows are twice that and 1
        XCTAssertEqual(f(364.5, 279).laneKeyH, 25.7, accuracy: 0.001); XCTAssertEqual(f(364.5, 279).rowH, 52.4, accuracy: 0.001)
        XCTAssertEqual(f(364.5, 362).laneKeyH, 34, accuracy: 0.001); XCTAssertEqual(f(364.5, 362).outKeyH, 34, accuracy: 0.001)
        XCTAssertEqual(f(364.5, 400).laneKeyH, 36); XCTAssertEqual(f(364.5, 400).rowH, 77.5, accuracy: 0.001, "over 382 the lane keys stay at 36 and the rows take the rest")
        XCTAssertEqual(f(364.5, 237).laneKeyH, 21.5, accuracy: 0.001); XCTAssertEqual(f(364.5, 237).rowH, 44, accuracy: 0.001); XCTAssertFalse(f(364.5, 237).underFloor)
        XCTAssertLessThan(f(364.5, 230).rowH, 44); XCTAssertTrue(f(364.5, 230).underFloor, "nothing else shrinks: it is reported")
        // width: the output keys give first, from 34 down to 28, then the letter's column, from 18 down to 14, keeping the buttons at 32
        XCTAssertEqual(f(336, 279).outKeyW, 34); XCTAssertEqual(f(336, 279).buttonW, 32, accuracy: 0.001)
        XCTAssertEqual(f(333, 279).outKeyW, 31, accuracy: 0.001); XCTAssertEqual(f(333, 279).letterW, 18); XCTAssertEqual(f(333, 279).buttonW, 32, accuracy: 0.001)
        XCTAssertEqual(f(328, 279).outKeyW, 28); XCTAssertEqual(f(328, 279).letterW, 16, accuracy: 0.001); XCTAssertEqual(f(328, 279).buttonW, 32, accuracy: 0.001); XCTAssertFalse(f(328, 279).underFloor)
        XCTAssertEqual(f(320, 279).outKeyW, 28); XCTAssertEqual(f(320, 279).letterW, 14); XCTAssertLessThan(f(320, 279).buttonW, 32); XCTAssertTrue(f(320, 279).underFloor)
        XCTAssertEqual(outKeyFrames(panel: .zero).buttonW, 0); XCTAssertEqual(outKeyFrames(panel: .zero).rowH, 0, "a panel with no room gives empty frames, never negative ones")
        // the Minis' views: Mini Drums' three (Docs/ferry-minis.md) and Mini Melodic's four (Docs/ferry-mini-melodic-2.md)
        for (name, w, h) in [("Mini Drums upright", 378.0, 289.0), ("Mini Drums side", 360, 292), ("Mini Drums strip", 480, 250), ("Mini Melodic upright", 346, 330), ("Mini Melodic upright wide", 378, 330), ("Mini Melodic side", 360, 338), ("Mini Melodic strip", 500, 250)] {
            let m = f(CGFloat(w), CGFloat(h))
            Self.report("OUT KEYS at \(name) \(Int(w)) × \(Int(h)): lane key \(String(format: "%.1f × %.1f", m.buttonW, m.laneKeyH)) button \(String(format: "%.1f × %.1f", m.buttonW, m.rowH)) output key \(String(format: "%.1f × %.1f", m.outKeyW, m.outKeyH)) letter \(String(format: "%.0f", m.letterW))\(m.outKeyW < 34 || m.letterW < 18 ? "; 1.10 gave way" : "")\(m.underFloor ? "; UNDER A FLOOR" : "")")
        }
    }
}
