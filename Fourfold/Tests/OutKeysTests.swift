//  OutKeysTests.swift — OUT GRID, AMENDMENT 1 (Docs/ferry-out-grid-amend-1.md) §9: the M and S keys, the outputs heard and the output solo.
//  Test 1 (NOTHING SAVED CHANGES) is the as-saved classes, whose pins were captured on unmodified main and are never edited: OutGridAsSavedTests, CCPartsAsSavedTests, DrumRatchAsSavedTests, GateModesAsSavedTests,
//  PresetGoldenTests; `testOpeningAndSavingWritesNoOutputSolo` below adds the amendment's own clause.
//  REVISED 2026-12-30 (one edge at a time for solos; a scene holds every M and S): test 1 gains OutScenesAsSavedTests (every scene of a saved session loaded in turn); tests 5, 6, 8, 9, 11, 17 and 18 are below.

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
                if a.hash != b.hash || a.ev.count != b.ev.count {                                     // (the event lists are written out only where they differ: review of 2026-12-31, this was the slowest new test)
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
    /// §3.5 (revised 2026-12-30) and THE RULE. Build 1.1.0 (20) let two solos cross, and could save a session with an S lit on both edges. The revision's text says of such a document "the lanes' count and the outputs'
    /// don't"; that would change what a saved session plays, and THE RULE is above all others. So it plays, and shows, what build 20 played and showed: only where the two cross, with both Ss lit. The first S that is
    /// LIT puts the other edge's out, as everywhere; an S put out changes no other key. (Real bytes of such a session, with its scenes: `OutScenesAsSavedTests`, "both-edges".) Reported to Paul.
    func testADocumentThatHoldsBothEdgesPlaysAsItWasSaved() {
        // lane 1's second half is on B (0b0010) in the fixture; send it to B and C, and solo that half and output C
        var d = O.doc(drum: true, { l, i in if i == 0 { l.notesOutMask = 0b0110; l.swapOn = true; l.swapMode = .layer } })
        d.euclideousPartSoloMask = 0b0000_0010; d.euclideousOutputSoloMask = 0b0100
        let e = Self.render(d)
        XCTAssertGreaterThan(e.noteOns, 8)
        XCTAssertEqual(Set(e.ev.map { $0.cable }), [0, 3], "only where they cross: lane 1's kit on C, and its share of ALL")
        let k = OutKeysDoc(d)
        XCTAssertTrue(k.isLit(.halfSolo(1)) && k.isLit(.outSolo(2)), "both Ss show lit, as the sound is")
        XCTAssertNil(d.euclideousSolosBefore, "nothing is converted on load")
        // an S put out changes no other key
        var t = k; t.tap(.halfSolo(1)); XCTAssertFalse(t.isLit(.halfSolo(1))); XCTAssertTrue(t.isLit(.outSolo(2)))
        t = k; t.tap(.outSolo(2)); XCTAssertTrue(t.isLit(.halfSolo(1))); XCTAssertFalse(t.isLit(.outSolo(2)))
        // an S lit puts out the other edge's: from then on one edge at a time
        t = k; t.tap(.halfSolo(4)); XCTAssertEqual(t.soloedParts, 0b1_0010); XCTAssertEqual(t.soloedOutputs, 0)
        t = k; t.tap(.outSolo(0)); XCTAssertEqual(t.soloedOutputs, 0b0101); XCTAssertEqual(t.soloedParts, 0)
        // a scene captured of it brings both back, whole
        var s = d; fourfoldCaptureScene(0, in: &s); s.writeSolos(OutSolos()); XCTAssertTrue(fourfoldSceneEdited(document: s))
        fourfoldLoadScene(0, in: &s); XCTAssertEqual(OutSolos(stored: s), OutSolos(part: 0b10, out: 0b0100)); XCTAssertEqual(Self.render(s).text, e.text)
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
    /// Test 11 as revised: the same for every new field, in the session and in its scenes. A document with an output soloed, its BEFORE written and a scene that holds its own solos, as a build without any of the three keys
    /// reads it (they are passed over, at both depths): it opens, plays as if no output were soloed, and its scene loads as a scene always did.
    func testABuildWithoutTheNewFieldsOpensTheSessionAndItsScenes() throws {
        for drum in [false, true] {
            let plain = O.doc(drum: drum); var d = plain
            d.writeSolos(OutSolos(out: 0b0010)); fourfoldCaptureScene(0, in: &d)
            XCTAssertNotNil(d.euclideousSolosBefore); XCTAssertEqual(d.fourfoldScenesResolved[0]?.solos?.out, 0b0010)
            var o = try XCTUnwrap(JSONSerialization.jsonObject(with: try Self.encoder.encode(d)) as? [String: Any])
            for key in ["euclideousOutputSoloMask", "euclideousSolosBefore"] { XCTAssertNotNil(o[key], key); o["later_" + key] = o[key]; o[key] = nil }
            var slots = try XCTUnwrap(o["fourfoldScenes"] as? [[String: Any]]), scene = try XCTUnwrap(slots[0]["scene"] as? [String: Any])
            XCTAssertNotNil(scene["solos"]); scene["later_solos"] = scene["solos"]; scene["solos"] = nil
            slots[0]["scene"] = scene; o["fourfoldScenes"] = slots
            var old = try XCTUnwrap(PresetStore.decode(try JSONSerialization.data(withJSONObject: o)))
            XCTAssertNil(old.euclideousOutputSoloMask); XCTAssertNil(old.euclideousSolosBefore); XCTAssertNotNil(old.fourfoldScenesResolved[0]); XCTAssertNil(old.fourfoldScenesResolved[0]?.solos)
            XCTAssertEqual(Self.render(old).text, Self.render(plain).text)
            XCTAssertTrue(fourfoldLoadScene(0, in: &old)); XCTAssertEqual(Self.render(old).text, Self.render(plain).text)
            XCTAssertNotEqual(Self.render(d).text, Self.render(plain).text)
        }
    }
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
    // MARK: REVISED 2026-12-30 — tests 17 and 18: a scene holds every M and S

    /// `d` written into `s` as the page writes it: the lanes, masters and mutes through their own fields, the solos through the one write that is no load (`writeSolos`).
    private static func written(_ d: OutKeysDoc, to s: PluginState) -> PluginState {
        var e = s, k = d; let solos = d.solos
        k.solos = OutKeysDoc(s).solos; k.apply(to: &e); e.writeSolos(solos)
        return e
    }
    private static func lit(_ s: PluginState) -> [Bool] { let d = OutKeysDoc(s); return OutKey.all.map { d.isLit($0) } }

    /// Test 11, §3.12: the undo snapshot still has no place for a solo (undoing an edit does to the output solo what it does to a part solo: nothing). A scene LOAD's step alone carries the solos as they were before it.
    func testUndoLeavesTheSolosAloneButForASceneLoad() {
        let models = (try? String(contentsOf: URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Engine/Models.swift"), encoding: .utf8)) ?? ""
        let from = models.range(of: "struct EuclideousUndoSnapshot: Equatable {"), to = from.flatMap { models.range(of: "\n}\n", range: $0.upperBound..<models.endIndex) }
        let body = from.flatMap { f in to.map { String(models[f.upperBound..<$0.lowerBound]).lowercased() } } ?? ""
        XCTAssertGreaterThan(body.count, 2000, "the undo snapshot's source was found")
        XCTAssertTrue(body.contains("outputmutes"), "…and it is the one that holds the output mutes")
        XCTAssertFalse(body.contains("outputsolo") || body.contains("outsolo") || body.contains("partsolo"))

        var d = O.doc(drum: false); d.writeSolos(OutSolos(part: 0b0100)); fourfoldCaptureScene(0, in: &d)
        d.writeSolos(OutSolos(out: 0b0010)); d.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0xFFFF, 0, 0xFFFF])
        let before = d, load = FourfoldSceneStep.forLoad(document: d), other = FourfoldSceneStep(document: d, preset: false)
        XCTAssertNil(other.solos); XCTAssertNil(FourfoldSceneStep(document: d, preset: true).solos, "a capture's, a box edit's and a preset's step hold none")
        fourfoldLoadScene(0, in: &d)
        XCTAssertEqual(OutSolos(stored: d), OutSolos(part: 0b0100))
        var kept = d; other.apply(to: &kept); XCTAssertEqual(OutSolos(stored: kept), OutSolos(part: 0b0100), "any other step leaves the solos as they are")
        load.apply(to: &d); XCTAssertEqual(OutSolos(stored: d), OutSolos(stored: before), "undoing the load puts the solos back as they were before it")
        XCTAssertEqual(d.euclideousSolosBefore, before.euclideousSolosBefore, "BEFORE is no undo's to change")
        // on the audio unit: the step a hand's load logs for the page carries them
        let host = SessionHost(); host.load(before); SessionHost.turn()
        host.au.sceneTap(0, enabled: true)                                                           // stopped: it loads at once
        let log = host.au.takeSceneLog()
        XCTAssertEqual(log.last?.kind, .load); XCTAssertEqual(log.last?.before?.solos, FourfoldSceneSolos(document: before))
        XCTAssertEqual(OutSolos(stored: host.au.uiSceneDocument()), OutSolos(part: 0b0100))
    }
    /// Test 17: for 200 random sets of keys that §3.5 allows, capture then load brings back exactly that set, whatever was lit in between, and the scene reads unedited again.
    func testCaptureThenLoadBringsBackEverySetOfKeys() {
        var g = SessionRNG(0x5CE4E5)
        func random(_ drum: Bool) -> PluginState {
            var s = O.doc(drum: drum, { l, _ in l.riffOn = g.b(0.7); if drum { l.swapOn = g.b(0.6); l.notesOn = g.b(0.8) } else { l.notesOn = g.b(0.7) } })
            var m = EuclideousOutputMutes(); for o in 0..<4 where g.b(0.35) { m[o].cells16 = 0 }
            s.euclideousOutputMutes = m.isAllDefault ? nil : m
            switch g.i(0...2) { case 1: s.euclideousPartSoloMask = UInt8(g.i(1...255)); case 2: s.euclideousOutputSoloMask = UInt8(g.i(1...15)); default: break }
            return s
        }
        var differing = 0
        for n in 0..<200 {
            let drum = n % 2 == 1
            var d = random(drum); fourfoldCaptureScene(n % 16, in: &d)
            let want = Self.lit(d), solos = OutSolos(stored: d)
            XCTAssertFalse(solos.parts != 0 && solos.outputs != 0)
            let other = random(drum)                                                               // other keys are lit in between, by the writes a hand makes
            d.euclideousLines = other.euclideousLines; d.euclideousOutputMutes = other.euclideousOutputMutes; d.writeSolos(OutSolos(stored: other))
            if Self.lit(d) != want { differing += 1; XCTAssertTrue(fourfoldSceneEdited(document: d), "\(n): other keys are an edit of the scene") }
            XCTAssertTrue(fourfoldLoadScene(n % 16, in: &d))
            XCTAssertEqual(Self.lit(d), want, "\(n)"); XCTAssertTrue(OutSolos(stored: d).shows(solos), "\(n)")
            XCTAssertFalse(fourfoldSceneEdited(document: d), "\(n)")
        }
        XCTAssertGreaterThan(differing, 150)
    }
    /// Test 17: one tap on any key lights the edited dot, and a tap on the playing scene puts every key back as it was captured.
    func testOneTapOnAnyKeyIsAnEditOfTheScene() {
        for (name, s0) in Self.docs() {
            var s = s0; fourfoldCaptureScene(2, in: &s)
            XCTAssertFalse(fourfoldSceneEdited(document: s), name)
            for k in OutKey.all {
                // (an M on a lane whose own retired switch is off starts the lane, and that switch is no scene's: it stays the live lane's through every load, as it does when a PLAY button starts it)
                if case let .halfMute(p) = k, !s.euclideousLinesResolved[p / 2].enabledResolved { continue }
                var d = OutKeysDoc(s); d.tap(k)
                var e = Self.written(d, to: s)
                XCTAssertTrue(fourfoldSceneEdited(document: e), "\(name) \(k)")
                XCTAssertTrue(fourfoldLoadScene(2, in: &e)); XCTAssertFalse(fourfoldSceneEdited(document: e), "\(name) \(k): after the load")
                XCTAssertEqual(Self.lit(e), Self.lit(s), "\(name) \(k): every key is back as it was captured")
            }
        }
    }
    /// §3.14 — a slot's picture draws a part that its own scene's Ms and Ss leave silent on every output as it draws one that is off.
    func testASlotsPictureLeavesOutWhatItsSceneSilences() throws {
        for drum in [false, true] {
            // the fixture's outputs, first half | second half: lane 1 A | B, lane 2 B | C, lane 3 C and D | D, lane 4 its own (D) | A
            var d = O.doc(drum: drum, { l, _ in if drum { l.swapOn = true } })
            func silenced(_ slot: Int) throws -> UInt8 { fourfoldSceneSilencedParts(try XCTUnwrap(d.fourfoldScenesResolved[slot]), before: d.euclideousSolosBefore) }
            fourfoldCaptureScene(0, in: &d)
            XCTAssertEqual(try silenced(0), 0)
            d.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0, 0xFFFF, 0xFFFF, 0]); fourfoldCaptureScene(1, in: &d)          // A and D muted
            XCTAssertEqual(try silenced(1), 0b1110_0001, "lane 1's first, lane 3's second and both of lane 4's; lane 3's first still reaches C")
            d.euclideousOutputMutes = O.cells([1, 0, 0, 0], [0x0F5A, 0xFFFF, 0xFFFF, 0xFFFF]); fourfoldCaptureScene(2, in: &d)
            XCTAssertEqual(try silenced(2), 0, "painted cells are not a mute")
            d.euclideousOutputMutes = nil; d.writeSolos(OutSolos(out: 0b0100)); fourfoldCaptureScene(3, in: &d)                 // C soloed
            XCTAssertEqual(try silenced(3), ~UInt8(0b0001_1000), "only what reaches C: lane 2's second and lane 3's first")
            d.writeSolos(OutSolos(part: 0b0000_0110)); fourfoldCaptureScene(4, in: &d)                                         // lane 1's second and lane 2's first soloed
            XCTAssertEqual(try silenced(4), ~UInt8(0b0000_0110))
            let tab = FourfoldSceneTabState(document: d), whole = tab.slots[0]
            XCTAssertTrue(whole.picture[0].first.lit && whole.picture[0].second.lit, "the fixture's lane 1 plays both halves")
            XCTAssertFalse(tab.slots[1].picture[0].first.lit); XCTAssertEqual(tab.slots[1].picture[0].second, whole.picture[0].second); XCTAssertEqual(tab.slots[1].picture[0].boxes, whole.picture[0].boxes)
            XCTAssertEqual(tab.slots[1].picture[1], whole.picture[1]); XCTAssertTrue(tab.slots[1].picture[3].silent, "a lane with both halves silenced draws as one with both off")
            XCTAssertEqual(tab.slots[2].picture, whole.picture)
            XCTAssertTrue(tab.slots[4].picture[2].silent && tab.slots[4].picture[3].silent); XCTAssertTrue(tab.slots[4].picture[0].second.lit && !tab.slots[4].picture[0].first.lit)
            // SEQ MODE's own thumbnail (seq-engine §1, mounted in no build): the part's track without its dots
            XCTAssertFalse(tab.slots[1].lanes[0].top.plays); XCTAssertEqual(tab.slots[1].lanes[0].top.density, whole.lanes[0].top.density); XCTAssertEqual(tab.slots[1].lanes[0].bottom, whole.lanes[0].bottom)
            // an old scene has no solos of its own: it is drawn with the session's BEFORE, as it loads
            var f = try XCTUnwrap(d.fourfoldScenesResolved[4]); f.solos = nil
            XCTAssertEqual(fourfoldSceneSilencedParts(f, before: nil), 0); XCTAssertEqual(fourfoldSceneSilencedParts(f, before: FourfoldSceneSolos(OutSolos(part: 1))), 0b1111_1110)
        }
    }
    /// Test 18: OLD SCENES (§3.13).
    func testOldScenesLoadWithTheSessionsBefore() {
        /// `d` as a build before the revision saved it: no scene holds a solo, and there is no BEFORE. (Real bytes of such sessions: OutScenesAsSavedTests.)
        func old(_ d: PluginState) -> PluginState {
            var o = d, b = d.fourfoldScenesResolved
            for i in 0..<fourfoldSceneCount { if var f = b[i] { f.solos = nil; b[i] = f } }
            o.fourfoldScenes = b; o.euclideousSolosBefore = nil
            return o
        }
        func keys(_ d: PluginState) -> (dMuted: Bool, riffSoloed: Bool, bMuted: Bool) { let k = OutKeysDoc(d); return (k.isLit(.outMute(3)), k.isLit(.halfSolo(0)), k.isLit(.outMute(1))) }
        for drum in [false, true] {
            // an old session with four scenes, output D muted and lane 1's RIFF soloed
            var made = O.doc(drum: drum); made.euclideousPartSoloMask = 0b0000_0001; made.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0xFFFF, 0xFFFF, 0])
            for i in 0..<4 { made.euclideousLines?[2].pulses = 3 + i; fourfoldCaptureScene(i, in: &made) }
            var s = old(made)
            // no key touched: each scene loads as it always did and leaves the solos alone, whatever they are
            for i in 0..<4 { var t = s; t.euclideousPartSoloMask = 0b1000; fourfoldLoadScene(i, in: &t); XCTAssertEqual(t.euclideousPartSoloMask, 0b1000); XCTAssertFalse(fourfoldSceneEdited(document: t)); XCTAssertNil(t.euclideousSolosBefore) }
            // a tap on output B's M
            var k = OutKeysDoc(s); k.tap(.outMute(1)); s = Self.written(k, to: s)
            XCTAssertTrue(keys(s).bMuted); XCTAssertTrue(fourfoldSceneEdited(document: s))
            for i in 0..<4 { var t = s; fourfoldLoadScene(i, in: &t); let got = keys(t); XCTAssertTrue(got.dMuted && got.riffSoloed && !got.bMuted, "scene \(i)") }
            // a scene captured with B's M lit keeps it, and holds its own solos from now on
            fourfoldCaptureScene(5, in: &s); XCTAssertNotNil(s.fourfoldScenesResolved[5]?.solos)
            var t = s; fourfoldLoadScene(0, in: &t); XCTAssertFalse(keys(t).bMuted); fourfoldLoadScene(5, in: &t); XCTAssertTrue(keys(t).bMuted && keys(t).dMuted && keys(t).riffSoloed)
            // an S is lit: BEFORE is the solos as they were just before that write, lane 1's RIFF, and every old scene brings it back
            var c = s; c.writeSolos(OutSolos(out: 0b0100))
            XCTAssertEqual(c.euclideousSolosBefore?.solos, OutSolos(part: 1))
            for i in 0..<4 { var x = c; XCTAssertTrue(fourfoldSceneDiffers(document: x, from: x.fourfoldScenesResolved[i]!)); fourfoldLoadScene(i, in: &x); XCTAssertEqual(OutSolos(stored: x), OutSolos(part: 1), "scene \(i)"); XCTAssertFalse(fourfoldSceneEdited(document: x)) }
            // undoing a capture over an old scene leaves it loading the same way
            let step = FourfoldSceneStep(document: c, preset: false)
            fourfoldCaptureScene(1, in: &c); XCTAssertEqual(c.fourfoldScenesResolved[1]?.solos?.solos, OutSolos(out: 0b0100), "capturing over one gives it its own")
            var own = c; own.writeSolos(OutSolos()); fourfoldLoadScene(1, in: &own); XCTAssertEqual(OutSolos(stored: own), OutSolos(out: 0b0100))
            step.apply(to: &c); XCTAssertNil(c.fourfoldScenesResolved[1]?.solos, "the undo puts the old scene back")
            fourfoldLoadScene(1, in: &c); XCTAssertEqual(OutSolos(stored: c), OutSolos(part: 1), "…and it loads with BEFORE's, as the other old scenes do"); XCTAssertTrue(keys(c).dMuted)
            // BEFORE is written once and never changes again
            c.writeSolos(OutSolos(part: 0b1100)); c.writeSolos(OutSolos()); fourfoldLoadScene(0, in: &c)
            XCTAssertEqual(c.euclideousSolosBefore?.solos, OutSolos(part: 1))
            XCTAssertNil(s.fourfoldScenesResolved[0]?.solos, "no scene is rewritten by any of it")
            // an old session with nothing muted or soloed: an S lit since goes out when any of its scenes loads
            var plain = O.doc(drum: drum); for i in 0..<4 { plain.euclideousLines?[1].pulses = 2 + i; fourfoldCaptureScene(i, in: &plain) }
            plain = old(plain)
            for lit in [OutSolos(part: 0b0010_0000), OutSolos(out: 0b0001)] { for i in 0..<4 {
                var p = plain; p.writeSolos(lit)
                XCTAssertEqual(p.euclideousSolosBefore, FourfoldSceneSolos(OutSolos())); XCTAssertTrue(fourfoldSceneEdited(document: p), "one tap on an S lights the edited dot of an old scene too")
                fourfoldLoadScene(i, in: &p); XCTAssertTrue(OutSolos(stored: p).isNone, "\(lit) scene \(i)")
            } }
        }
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
            out.append((k + "-solos", O.doc(drum: drum, { _, _ in }, { $0.euclideousPartSoloMask = 0b0010_0101; $0.euclideousSoloMask = 0b1000; $0.euclideousOutputSoloMask = 0b0110 })))   // both edges, as build 1.1.0 (20) could save
            out.append((k + "-half-solos", O.doc(drum: drum, { _, _ in }, { $0.euclideousPartSoloMask = 0b0100_0010 })))
            out.append((k + "-out-solos", O.doc(drum: drum, { _, _ in }, { $0.euclideousOutputSoloMask = 0b1001 })))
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
    /// Tests 5 and 7, read from the source: an M on a half lifts into the lane's own edit with a new undo step, writing the half's switch alone (Paul 2026-12-30), an M on an output into the output mute's own funnel with a new step, an S into the page's latch, which records no undo step;
    /// and the PLAY button itself runs the two functions the keys' arithmetic runs.
    func testTheTapsUseTheirOwnFunnels() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let page = try String(contentsOf: root.appendingPathComponent("UI/EuclideousPage.swift"), encoding: .utf8), rootView = try String(contentsOf: root.appendingPathComponent("Shared/FourfoldRootView.swift"), encoding: .utf8)
        func body(_ src: String, from: String, to: String) throws -> String { let a = try XCTUnwrap(src.range(of: from)), b = try XCTUnwrap(src.range(of: to, range: a.upperBound..<src.endIndex)); return String(src[a.upperBound..<b.lowerBound]) }
        let up = try body(page, from: "private func outKeyUp(_ k: OutKey, keeps: Bool?) {", to: "\n    }\n")
        XCTAssertTrue(up.contains("editStep(p / 2, true) { outHalfSetMuted(&$0, second: p % 2 == 1, muted: muted) }"))
        XCTAssertTrue(up.contains("if p / 2 < lines.count, !lines[p / 2].enabledResolved { onEditUnrecorded { ls in if p / 2 < ls.count { outLaneStartMuted(&ls[p / 2]) } } }"), "a stopped lane is started muted first, with no undo step, so that undoing the tap is silent again")
        XCTAssertFalse(up.contains("cardBackToggle"), "the half's M is no longer the PLAY button's tap: no master, no other lane, no note")
        XCTAssertTrue(up.contains("case let .outMute(o): onEditOutputMute(true) { outLive.tapTile(&$0[o], output: o, shown:"))
        XCTAssertTrue(up.contains("onOutKeyUp(k, writes && k.isSolo ? keeps : nil)"))
        let toggle = try body(page, from: "private func cardBackToggle(_ idx: Int, _ part: EuclideousCardPart) {", to: "\n    }\n")
        XCTAssertTrue(toggle.contains("switch euclideousPartPlayTapKind(lines[idx], second: isNotes, masterOn: masterOn) {"))
        XCTAssertTrue(toggle.contains("case .enableWithMaster: onEnableLanePartSolo(idx, isNotes)")); XCTAssertTrue(toggle.contains("case .lane: edit(idx) { euclideousPartPlayToggle(&$0, second: isNotes) }"), "the PLAY button is as it was before OUT's keys")
        let down = try body(rootView, from: "func outKeyDown(_ k: OutKeyHeld) {", to: "\n    }\n"), lift = try body(rootView, from: "func outKeyUp(_ k: OutKey, latch: Bool?) {", to: "\n    }\n")
        for src in [down, lift] { XCTAssertFalse(src.contains("euclideousRecordUndo"), "neither a finger down nor an S's tap is an undo step"); XCTAssertFalse(src.contains("checkpoint")) }
        XCTAssertFalse(down.contains("editDocument"), "a finger down writes nothing")
        // test 5 as revised: a tap that puts other solos out is ONE write, through the one function that is no load (and keeps §3.13's BEFORE)
        XCTAssertEqual(lift.components(separatedBy: "saveSoloMasks()").count, 2); XCTAssertFalse(lift.contains("editDocument"))
        XCTAssertTrue(lift.contains("case let .halfSolo(p): s.set(part: p, lit: lit)")); XCTAssertTrue(lift.contains("case let .outSolo(o): s.set(output: o, lit: lit)"))
        let save = try body(rootView, from: "func saveSoloMasks() {", to: "\n    }\n")
        XCTAssertTrue(save.contains("au?.editDocument { $0.writeSolos(s) }")); XCTAssertEqual(save.components(separatedBy: "editDocument").count, 2)
        XCTAssertEqual(rootView.components(separatedBy: "euclideousOutputSoloMask = v").count, 1); XCTAssertEqual(rootView.components(separatedBy: "$0.euclideousPartSoloMask =").count, 1, "no other write of a solo into the document")
        var d = O.doc(drum: false); d.euclideousPartSoloMask = 0b0100_0001
        var s = OutSolos(stored: d); s.set(output: 3, lit: true); d.writeSolos(s)
        XCTAssertNil(d.euclideousPartSoloMask); XCTAssertEqual(d.euclideousOutputSoloMask, 0b1000); XCTAssertEqual(d.euclideousSolosBefore?.solos, OutSolos(part: 0b0100_0001))
    }

    // MARK: test 7 — M is the half's own switch (the PLAY button's, wherever the half has something to play), S is MIX's S

    func testMIsTheHalfsOwnSwitch() {
        var g = G.SplitMix(0x0A11_0007)
        // Paul 2026-12-30 ("I'd prefer unmuted with an empty stack"): a new session opens with no M lit, in either mode
        XCTAssertEqual(OutKey.all.filter { OutKeysDoc(PluginState.makeInit()).isLit($0) }, [], "a new session: nothing is muted, though its four stacks are empty and their PLAY buttons show off")
        XCTAssertTrue(PluginState.makeInit().euclideousLinesResolved.prefix(4).allSatisfy { !euclideousPartPlayIsOn($0, second: true) }, "…which is why M was lit there until that day")
        // the switch, case by case
        var mel = G.melodic(); mel.riffOn = true; mel.notesOn = true; mel.enabled = false
        var d = OutKeysDoc(lines: [mel, mel, mel, mel])
        // review of 2026-12-31: a lane whose own retired switch is off (lane 4 of 41 factory presets, CHORD ARP among them) reads as both halves muted, and ONE tap on an M starts that half alone
        XCTAssertTrue(d.isLit(.halfMute(0)) && d.isLit(.halfMute(1)), "a stopped lane: both Ms lit, which is why its buttons are dark")
        XCTAssertFalse(outHalfNotMuted(mel, second: false, masters: OutGridMasters()))
        d.tap(.halfMute(0))
        XCTAssertEqual(d.lines[0].enabled, true); XCTAssertEqual(d.lines[0].riffOn, true); XCTAssertEqual(d.lines[0].notesOn, false, "the other half stays muted")
        XCTAssertFalse(d.isLit(.halfMute(0))); XCTAssertTrue(d.isLit(.halfMute(1)), "one tap, one half")
        var started = mel; outLaneStartMuted(&started)                                                 // the write the page makes first, with no undo step
        XCTAssertEqual([started.enabled, started.riffOn, started.notesOn], [true, false, false]); XCTAssertTrue(outHalfIsMuted(started, second: false) && outHalfIsMuted(started, second: true))
        XCTAssertEqual(Self.render(O.doc(drum: false, { l, i in if i == 0 { l.enabled = false } })).text, Self.render(O.doc(drum: false, { l, i in if i == 0 { l.enabled = false; outLaneStartMuted(&l) } })).text, "…and it changes nothing in the sound")
        XCTAssertNotEqual(Self.render(O.doc(drum: false, { l, i in if i == 0 { l.enabled = false } })).text, Self.render(O.doc(drum: false)).text, "(the stopped lane was worth stopping)")
        var again = started; outLaneStartMuted(&again); XCTAssertEqual(again, started)
        d.tap(.halfMute(0)); XCTAssertEqual(d.lines[0].riffOn, false); XCTAssertTrue(d.isLit(.halfMute(0)))
        d.tap(.halfMute(0)); XCTAssertEqual(d.lines[0].riffOn, true); XCTAssertFalse(d.isLit(.halfMute(0)))
        mel.enabled = true
        var empty = G.melodic(); empty.litNotes = 0; empty.notesLitOrder = nil; empty.notesOn = nil
        d = OutKeysDoc(lines: [empty, mel, mel, mel])
        XCTAssertFalse(d.isLit(.halfMute(1)), "a stack with nothing lit is not muted: its switch is on")
        d.tap(.halfMute(1)); XCTAssertEqual(d.lines[0].notesOn, false); XCTAssertEqual(d.lines[0].litNotesResolved, 0, "the tap flips the switch and lights no note"); XCTAssertTrue(d.isLit(.halfMute(1)))
        d.tap(.halfMute(1)); XCTAssertEqual(d.lines[0].notesOn, true); XCTAssertEqual(d.lines[0].litNotesResolved, 0); XCTAssertFalse(d.isLit(.halfMute(1)))
        var kit = G.drum(); kit.swapOn = false
        d = OutKeysDoc(lines: [kit, kit, kit, kit])
        XCTAssertFalse(d.isLit(.halfMute(3)), "a kit whose second drum is off is not muted either")
        d.tap(.halfMute(3)); XCTAssertEqual(d.lines[1].notesOn, false); XCTAssertEqual(d.lines[1].swapOnResolved, false, "the tap leaves SWAP | LAYER as it is"); XCTAssertTrue(d.isLit(.halfMute(3)))
        // a header master that is off lights no M, and a tap on M changes no master and no other lane
        var off = mel; off.riffOn = false
        d = OutKeysDoc(lines: [off, mel, mel, mel], masters: OutGridMasters(riff: false, stack: true, drum: true, kit: true))
        XCTAssertEqual((0..<8).map { d.isLit(.halfMute($0)) }, [true, false, false, false, false, false, false, false], "the masters light no M")
        d.tap(.halfMute(0)); XCTAssertFalse(d.masters.riff, "the master stays as it is"); XCTAssertEqual(d.lines.map { $0.riffOnResolved }, [true, true, true, true], "…and so do the other lanes")
        // and always: lit is the switch's off, a tap flips it and nothing else of the 24 keys; where the half has something to play, M and the PLAY button say the same, whichever of the two is used
        for i in 0..<400 {
            let drum = i % 2 == 1
            let lines = O.lanes(drum: drum) { l, _ in
                if g.next() % 3 == 0 { l.riffOn = g.next() % 2 == 0 }; if g.next() % 3 == 0 { l.notesOn = g.next() % 2 == 0 }; if g.next() % 4 == 0 { l.enabled = false }
                if drum { l.swapOn = g.next() % 2 == 0 } else if g.next() % 3 == 0 { l.litNotes = 0; l.notesLitOrder = nil }
            }
            var d = OutKeysDoc(lines: lines, masters: OutGridMasters(riff: g.next() % 4 != 0, stack: g.next() % 4 != 0, drum: g.next() % 4 != 0, kit: g.next() % 4 != 0))
            for p in 0..<8 {
                let second = p % 2 == 1, has = !second || euclideousLaneSecondPartHasSomething(d.lines[p / 2])
                XCTAssertEqual(d.isLit(.halfMute(p)), !d.lines[p / 2].enabledResolved || (second ? !d.lines[p / 2].notesOnResolved : !d.lines[p / 2].riffOnResolved))
                if has, d.lines[p / 2].enabledResolved { XCTAssertEqual(d.isLit(.halfMute(p)), !euclideousPartPlayIsOn(d.lines[p / 2], second: second), "document \(i), part \(p): with something to play, M is the PLAY button's off") }
                let was = OutKey.all.map { d.isLit($0) }, masters = d.masters; d.tap(.halfMute(p))
                XCTAssertEqual(zip(was, OutKey.all.map { d.isLit($0) }).enumerated().filter { $0.element.0 != $0.element.1 }.map { $0.offset }, [p], "document \(i), part \(p): a tap on M flips it and no other key")
                XCTAssertEqual(d.masters, masters)
                if has, d.lines[p / 2].enabledResolved {
                    XCTAssertEqual(d.isLit(.halfMute(p)), !euclideousPartPlayIsOn(d.lines[p / 2], second: second))
                    var l = d.lines[p / 2]; euclideousPartPlayToggle(&l, second: second)                          // the lane card's PLAY button, used instead
                    XCTAssertEqual(outHalfIsMuted(l, second: second), !euclideousPartPlayIsOn(l, second: second), "document \(i), part \(p): …and after the button's own tap")
                }
            }
            // through a save and a load the key still says what it said: it reads the session and nothing else
            var s = O.doc(drum: drum); d.apply(to: &s)
            let opened = PresetStore.decode(try! Self.encoder.encode(s))!
            XCTAssertEqual(OutKey.all.map { OutKeysDoc(opened).isLit($0) }, OutKey.all.map { OutKeysDoc(s).isLit($0) })
        }
    }
    /// Paul 2026-12-30: "an empty stack currently shows as darkened, but I want it lit, but with no visible ranks". In the keys' layout only a mute darkens a half's buttons; a half with nothing to play is lit and shows no
    /// ranks. The same evening: "I also want these changes on the mini versions", whose OUT is the headers' layout (Compact's too): the same there.
    func testAnEmptyHalfIsLitWithNoRanks() {
        func state(_ lines: [EuclidLine], _ layout: OutGridFrames.Layout, masters: OutGridMasters = OutGridMasters()) -> OutGridState {
            outGridState(lines: lines, masters: masters, mutes: EuclideousOutputMutes(), soloSilenced: { _, _ in false }, ranks: { _, _ in 0b0000_0101 }, layout: layout)
        }
        let fresh = Array(PluginState.makeInit().euclideousLinesResolved.prefix(4))
        var keys = state(fresh, .keys)
        for lane in 0..<4 { let p = 2 * lane + 1, o = Int(fresh[lane].notesOutMaskResolved(lane: lane).trailingZeroBitCount)
            XCTAssertEqual(outButtonKind(keys, part: p, output: o), .routed, "a new session, lane \(lane + 1)'s stack: lit"); XCTAssertEqual(keys.ranks[p], 0, "…with no ranks"); XCTAssertFalse(keys.isLit(.halfMute(p)))
            let headers = state(fresh, .headers)
            XCTAssertEqual(outButtonKind(headers, part: p, output: o), .routed, "…and in the Minis' layout"); XCTAssertEqual(headers.ranks[p], 0); XCTAssertFalse(headers.laneMuted[lane]) }
        // the Minis' own mute is the lane's header: its tap darkens both halves, the empty one too, and a second tap lights them again
        let live = OutGridLive()
        if case let .lane(_, muted, plays)? = live.want(.header(1), lines: fresh, mutes: EuclideousOutputMutes(), masters: OutGridMasters()) { XCTAssertTrue(muted); XCTAssertEqual(plays, [false, false]) } else { XCTFail("the header's tap") }
        // a mute still darkens: the half's own M, its header's master, its lane's retired switch
        var muted = fresh; muted[1].notesOn = false; keys = state(muted, .keys)
        XCTAssertEqual(outButtonKind(keys, part: 3, output: Int(muted[1].notesOutMaskResolved(lane: 1).trailingZeroBitCount)), .cannotSound); XCTAssertTrue(keys.isLit(.halfMute(3)))
        keys = state(fresh, .keys, masters: OutGridMasters(riff: true, stack: false, drum: true, kit: true))
        XCTAssertEqual(outButtonKind(keys, part: 1, output: Int(fresh[0].notesOutMaskResolved(lane: 0).trailingZeroBitCount)), .cannotSound, "PLAY STACK off in the header"); XCTAssertFalse(keys.isLit(.halfMute(1)))
        var stopped = fresh; stopped[2].enabled = false
        XCTAssertEqual(outButtonKind(state(stopped, .keys), part: 5, output: Int(fresh[2].notesOutMaskResolved(lane: 2).trailingZeroBitCount)), .cannotSound)
        XCTAssertTrue(state(stopped, .keys).isLit(.halfMute(4)) && state(stopped, .keys).isLit(.halfMute(5)), "…and both its Ms are lit (review of 2026-12-31)")
        // the Minis' layout: a lane whose header reads muted is dark throughout, its empty half too (review of 2026-12-31: with PLAY RIFF off the header said muted beside a lit empty stack)
        var riffOff = fresh; riffOff[1].riffOn = false
        let mini = state(riffOff, .headers)
        XCTAssertTrue(mini.laneMuted[1]); XCTAssertEqual(mini.plays[2...3].map { $0 }, [false, false]); XCTAssertEqual(mini.plays[0...1].map { $0 }, [true, true])
        XCTAssertEqual(outButtonKind(mini, part: 3, output: Int(fresh[1].notesOutMaskResolved(lane: 1).trailingZeroBitCount)), .cannotSound)
        XCTAssertEqual(outButtonKind(state(riffOff, .keys), part: 3, output: Int(fresh[1].notesOutMaskResolved(lane: 1).trailingZeroBitCount)), .routed, "the keys' layout has an M for each half: the empty stack is still lit there")
        // a stack with notes shows its ranks; a kit whose second drum is off is the drum session's empty half
        var lit = fresh; lit[0].setLitOrder({ var o = EuclideousLitOrder(); o.append(0); o.append(2); return o }())
        XCTAssertEqual(state(lit, .keys).ranks[1], 0b0000_0101)
        var kit = G.drum(); kit.swapOn = false
        keys = state([kit, kit, kit, kit], .keys)
        XCTAssertEqual(keys.ranks[3], 0); XCTAssertEqual(outButtonKind(keys, part: 3, output: Int(kit.notesOutMaskResolved(lane: 1).trailingZeroBitCount)), .routed)
        kit.swapOn = true; XCTAssertEqual(state([kit, kit, kit, kit], .keys).ranks[3], 0b0000_0101)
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

    // MARK: test 8 (revised 2026-12-30) — ONE EDGE AT A TIME

    func testOneEdgeAtATime() {
        let s = O.doc(drum: true, { l, i in if i == 0 { l.notesOutMask = 0b0110; l.swapOn = true; l.swapMode = .layer } })
        var d = OutKeysDoc(s); d.tap(.halfSolo(1))                                                  // lane 1's KIT soloed
        XCTAssertTrue(d.isLit(.halfSolo(1)))
        // a tap on output C's S leaves only C heard, from every half, and lane 1's S out
        var c = d; c.tap(.outSolo(2))
        XCTAssertTrue(c.isLit(.outSolo(2))); XCTAssertFalse(c.isLit(.halfSolo(1))); XCTAssertEqual(c.soloedParts, 0)
        let dDoc = Self.written(d, to: s), cDoc = Self.written(c, to: s)
        let onlyC = Self.render(cDoc)
        XCTAssertEqual(onlyC.text, Self.render(Self.mutedOutside(s, solo: 0b0100)).text, "exactly the session with A, B and D muted: every half that reaches C")
        XCTAssertEqual(Set(onlyC.ev.map { $0.cable }), [0, 3]); XCTAssertGreaterThan(onlyC.noteOns, 8)
        // a tap on lane 1's KIT S then leaves only lane 1's kit, on every output it is routed to
        var k = c; k.tap(.halfSolo(1))
        XCTAssertTrue(k.isLit(.halfSolo(1))); XCTAssertFalse(k.isLit(.outSolo(2))); XCTAssertEqual(k.soloedOutputs, 0)
        let kDoc = Self.written(k, to: cDoc), onlyKit = Self.render(kDoc)
        var partOnly = s; partOnly.euclideousPartSoloMask = 0b10
        XCTAssertEqual(onlyKit.text, Self.render(partOnly).text); XCTAssertEqual(Set(onlyKit.ev.map { $0.cable }), [0, 2, 3], "on B and C, and its share of ALL")
        // held instead of tapped, each comes back on the lift
        let heldC = OutKeysHeld(keys: [Self.landed(.outSolo(2), on: d)])
        XCTAssertEqual(Self.render(outKeysRenderDoc(dDoc, held: heldC)).text, onlyC.text, "held, it sounds as tapped")
        let shown = OutKeysDoc(dDoc).showing(heldC); XCTAssertTrue(shown.isLit(.outSolo(2))); XCTAssertFalse(shown.isLit(.halfSolo(1)), "§4.2: the other edge's solos are set aside")
        XCTAssertEqual(outKeysRenderDoc(dDoc, held: .none), dDoc); XCTAssertTrue(OutKeysDoc(dDoc).isLit(.halfSolo(1)), "…and come back on the lift: nothing was stored")
        let heldK = OutKeysHeld(keys: [Self.landed(.halfSolo(1), on: c)])
        XCTAssertEqual(Self.render(outKeysRenderDoc(cDoc, held: heldK)).text, onlyKit.text); XCTAssertTrue(OutKeysDoc(cDoc).isLit(.outSolo(2)))
        // two Ss on one edge both stay lit
        var two = OutKeysDoc(s); two.tap(.outSolo(0)); two.tap(.outSolo(2)); XCTAssertEqual(two.soloedOutputs, 0b0101)
        var twoHalves = OutKeysDoc(s); twoHalves.tap(.halfSolo(0)); twoHalves.tap(.halfSolo(5)); XCTAssertEqual(twoHalves.soloedParts, 0b10_0001)
        // putting an S out changes no other key
        two.tap(.outSolo(0)); XCTAssertEqual(two.soloedOutputs, 0b0100); twoHalves.tap(.halfSolo(5)); XCTAssertEqual(twoHalves.soloedParts, 0b1)
        // a half with M and S both lit is silent
        var both = d; both.tap(.halfMute(1)); XCTAssertTrue(both.isLit(.halfMute(1)) && both.isLit(.halfSolo(1)))
        XCTAssertEqual(Self.render(Self.written(both, to: s)).noteOns, 0, "M always beats S")
    }
    /// Test 8: for each of the 24 keys, from 1,000 random states: an M changes no other key, and an S changes only Ss on the other edge (the ones its lighting puts out). The header's masters are on or off at random:
    /// since 2026-12-30 an M on a half is the half's own switch and touches no master and no other lane (until then it was the PLAY button's tap, which did both under a master that was off).
    func testAnMChangesNoOtherKeyAndAnSOnlyTheOtherEdgesSs() {
        var g = SessionRNG(0x0E_D6E5)
        for n in 0..<1000 {
            let drum = n % 2 == 1
            var s = O.doc(drum: drum, { l, _ in l.riffOn = g.b(0.7); if drum { l.swapOn = g.b(0.6); l.notesOn = g.b(0.8) } else { l.notesOn = g.b(0.7) } })
            var m = EuclideousOutputMutes(); for o in 0..<4 { switch g.i(0...3) { case 0: m[o].cells16 = 0; case 1: m[o].cells16 = UInt16(g.i(1...0xFFFE)); default: break } }
            s.euclideousOutputMutes = m.isAllDefault ? nil : m
            if g.b(0.3) { s.riffMaster = false }; if g.b(0.3) { s.stackMaster = false }; if g.b(0.3) { s.drumMaster = false }; if g.b(0.3) { s.swapMaster = false }
            switch g.i(0...4) {                                                                    // none, one edge, or both as build 1.1.0 (20) could save them
            case 1: s.euclideousPartSoloMask = UInt8(g.i(1...255)); case 2: s.euclideousOutputSoloMask = UInt8(g.i(1...15)); case 3: s.euclideousSoloMask = UInt8(g.i(1...15))
            case 4: s.euclideousPartSoloMask = UInt8(g.i(1...255)); s.euclideousOutputSoloMask = UInt8(g.i(1...15))
            default: break }
            let crossed = OutSolos(stored: s).parts != 0 && OutSolos(stored: s).outputs != 0
            let d = OutKeysDoc(s)
            for k in OutKey.all {
                var t = d; t.tap(k, cells: 0x00F0)
                XCTAssertNotEqual(t.isLit(k), d.isLit(k), "\(n) \(k)")
                if !crossed || (k.isSolo && t.isLit(k)) { XCTAssertFalse(t.soloedParts != 0 && t.soloedOutputs != 0, "\(n) \(k): at most one edge has an S lit") }
                for other in OutKey.all where other != k && t.isLit(other) != d.isLit(other) {
                    guard k.isSolo, other.isSolo, k.isOutput != other.isOutput, t.isLit(k), !t.isLit(other) else { XCTFail("\(n): \(k) changed \(other)"); continue }
                }
                if k.isSolo, t.isLit(k) { XCTAssertEqual(k.isOutput ? t.soloedParts : t.soloedOutputs, 0, "\(n) \(k): lighting it puts out every S on the other edge") }
            }
        }
    }
    /// Test 15, §6.2 as revised: Compact and the Minis have no S. With a solo lit on either edge, their tap on an output that a solo is silencing, or on a lane with both halves silenced by one, wants every solo cleared.
    func testTheLayoutWithoutAnSClearsEverySolo() {
        let live = OutGridLive(), s = O.doc(drum: false), lines = s.euclideousLinesResolved, mutes = s.euclideousOutputMutesResolved, masters = OutGridMasters()
        for t in [OutGridTarget.tile(1), .header(2)] { XCTAssertNotEqual(live.want(t, lines: lines, mutes: mutes, masters: masters), .soloClear, "nothing soloed: the taps mute, as they did") }
        XCTAssertEqual(live.want(.tile(1), lines: lines, mutes: mutes, masters: masters, outSolo: 0b0100), .soloClear); XCTAssertNotEqual(live.want(.tile(2), lines: lines, mutes: mutes, masters: masters, outSolo: 0b0100), .soloClear, "the soloed output's own tile still mutes")
        XCTAssertEqual(live.want(.header(2), lines: lines, mutes: mutes, masters: masters, soloedParts: 0b0000_0001), .soloClear)
        XCTAssertNotEqual(live.want(.header(0), lines: lines, mutes: mutes, masters: masters, soloedParts: 0b0000_0001), .soloClear, "a lane with a half soloed still mutes")
        XCTAssertNotEqual(live.want(.header(1), lines: lines, mutes: mutes, masters: masters, soloedParts: 0b0000_1001), .soloClear)
        XCTAssertTrue(outLaneSoloSilenced(3, soloedParts: 0b0011_1111)); XCTAssertFalse(outLaneSoloSilenced(3, soloedParts: 0))
        var shown = outGridState(lines: lines, masters: masters, mutes: mutes, soloSilenced: { _, _ in true }, ranks: { _, _ in 0 }, outSolo: 0, soloedParts: 0b1)
        shown = shown.showing([.soloClear]); XCTAssertEqual(shown.soloedParts, 0); XCTAssertEqual(shown.soloSilenced, [Bool](repeating: false, count: 8))
        // the page's own taps, read from the source: both clear through the one funnel, which stores no solo on either edge
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let page = (try? String(contentsOf: root.appendingPathComponent("UI/EuclideousPage.swift"), encoding: .utf8)) ?? "", rootView = (try? String(contentsOf: root.appendingPathComponent("Shared/FourfoldRootView.swift"), encoding: .utf8)) ?? ""
        XCTAssertTrue(page.contains("if outSolo != 0, outOutputSoloSilenced(o, mutes: outputMutes, solo: outSolo) { if shown ?? .soloClear == .soloClear { onOutSolosClear() } }"))
        XCTAssertTrue(page.contains("if outLaneSoloSilenced(lane, soloedParts: outStored.soloedParts) { if shown ?? .soloClear == .soloClear { onOutSolosClear() } }"))
        XCTAssertTrue(rootView.contains("solosLatched = OutSolos(); saveSoloMasks()"))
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

    // MARK: test 9 (revised 2026-12-30) — an S on each edge, and keys held together

    /// The page's press as a model (its own code is pinned from the source in `testTheTapsUseTheirOwnFunnels`): what is stored, and the keys down in the order they landed. A key flips from what it SHOWS as its finger
    /// lands (§4.1); a tap writes what it showed as if no other key were down (§4.3); a hold writes nothing.
    private struct Press {
        var stored: OutKeysDoc, held = OutKeysHeld()
        var shown: OutKeysDoc { stored.showing(held) }
        mutating func down(_ k: OutKey) { held.keys.append(OutKeysTests.landed(k, on: shown)) }
        mutating func up(_ k: OutKey, tap: Bool) { guard let h = held.held(k) else { return }; held.keys.removeAll { $0.key == k }; if tap { stored.set(k, lit: h.lit) } }
        var bothEdges: Bool { shown.soloedParts != 0 && shown.soloedOutputs != 0 }
    }
    /// Two Ms landing 10 ms apart both mute, and both come back when the holds end. Eight keys held at once settle one by one.
    func testTwoMsAndEightKeysHeldTogether() {
        let s = O.doc(drum: true, { l, _ in l.swapOn = true }), start = OutKeysDoc(s)
        var p = Press(stored: start)
        p.down(.halfMute(0)); p.down(.halfMute(1))
        XCTAssertTrue(p.shown.isLit(.halfMute(0)) && p.shown.isLit(.halfMute(1)))
        var muted = s; muted.euclideousLines?[0].riffOn = false; muted.euclideousLines?[0].notesOn = false
        XCTAssertEqual(Self.render(outKeysRenderDoc(s, held: p.held)).text, Self.render(muted).text, "two fingers on a lane's two Ms mute the lane")
        p.up(.halfMute(0), tap: false)
        XCTAssertFalse(p.shown.isLit(.halfMute(0))); XCTAssertTrue(p.shown.isLit(.halfMute(1)), "each is settled by its own finger")
        p.up(.halfMute(1), tap: false)
        XCTAssertEqual(p.stored, start); XCTAssertEqual(p.shown, start, "both come back when the holds end")
        let keys: [OutKey] = [.halfMute(2), .halfMute(5), .outMute(0), .outMute(3), .halfSolo(1), .halfSolo(6), .halfMute(7), .outMute(1)]
        var q = Press(stored: start); for k in keys { q.down(k) }
        for k in keys { XCTAssertNotEqual(q.shown.isLit(k), start.isLit(k), "\(k) shows flipped") }
        var want = start
        for (n, i) in [3, 0, 6, 1, 7, 2, 5, 4].enumerated() {
            let k = keys[i], tap = n % 2 == 0
            q.up(k, tap: tap); if tap { want.set(k, lit: !start.isLit(k)) }
            XCTAssertEqual(q.stored, want, "\(k)"); XCTAssertEqual(q.shown, want.showing(q.held), "\(k)")
            for h in q.held.keys { XCTAssertEqual(q.shown.isLit(h.key), h.lit, "\(h.key) is still as its finger shows it") }
        }
        XCTAssertTrue(q.held.isEmpty); XCTAssertEqual(q.shown, want)
    }
    /// An S on each edge, landing and lifting in every order, as taps and as holds: the one that landed last shows and sounds, and when it lifts the other does (§4.5); of two tapped together the one lifted last stays
    /// (§4.3); a hold writes nothing; and at no moment do both edges show an S lit.
    func testAnSOnEachEdgeInEveryOrder() {
        let s = O.doc(drum: true), a = OutKey.halfSolo(3), b = OutKey.outSolo(2)
        var starts = [OutKeysDoc(s)]
        var x = OutKeysDoc(s); x.tap(.halfSolo(6)); starts.append(x)
        x = OutKeysDoc(s); x.tap(.outSolo(0)); starts.append(x)
        var cases = 0
        for start in starts { for first in [a, b] { for liftFirst in [a, b] { for tapFirstLift in [false, true] { for tapLastLift in [false, true] {
            let second = first == a ? b : a, liftLast = liftFirst == a ? b : a, what = "\(first) then \(second), \(liftFirst) lifts first (\(tapFirstLift ? "tap" : "hold"), then \(tapLastLift ? "tap" : "hold"))"
            var p = Press(stored: start)
            p.down(first)
            XCTAssertTrue(p.shown.isLit(first), what); XCTAssertFalse(p.bothEdges, what)
            XCTAssertEqual(first.isOutput ? p.shown.soloedParts : p.shown.soloedOutputs, 0, "\(what): §4.2, the other edge's solos are set aside")
            p.down(second)
            XCTAssertTrue(p.shown.isLit(second), what); XCTAssertFalse(p.shown.isLit(first), "\(what): the one that landed last shows"); XCTAssertFalse(p.bothEdges, what)
            XCTAssertEqual(p.stored, start, "\(what): nothing is stored while a finger is down")
            XCTAssertEqual(Self.render(outKeysRenderDoc(Self.written(start, to: s), held: p.held), beats: 4).text, Self.render(Self.written({ var w = OutKeysDoc(s); w.set(second, lit: true); return w }(), to: s), beats: 4).text, "\(what): …and sounds")
            p.up(liftFirst, tap: tapFirstLift)
            XCTAssertTrue(p.shown.isLit(liftLast), "\(what): when one lifts, the other shows"); XCTAssertFalse(p.shown.isLit(liftFirst) && tapFirstLift == false, what); XCTAssertFalse(p.bothEdges, what)
            p.up(liftLast, tap: tapLastLift)
            XCTAssertTrue(p.held.isEmpty); XCTAssertFalse(p.bothEdges, what)
            var want = start
            if tapFirstLift { want.set(liftFirst, lit: true) }
            if tapLastLift { want.set(liftLast, lit: true) }
            XCTAssertEqual(p.stored, want, what)
            if tapLastLift { XCTAssertTrue(p.stored.isLit(liftLast) && !p.stored.isLit(liftFirst), "\(what): the one lifted last stays") }
            if !tapFirstLift && !tapLastLift { XCTAssertEqual(p.stored, start, "\(what): held, each comes back on the lift") }
            cases += 1
        } } } } }
        XCTAssertEqual(cases, 48)
    }
    /// An S held across a scene load (or a REVERT, which lands the same fields) keeps its state until the finger lifts, then shows what the scene holds.
    func testAnSHeldAcrossASceneLoadStaysAsItShows() {
        var s = O.doc(drum: true); fourfoldCaptureScene(0, in: &s)                                      // scene 0: nothing soloed
        s.writeSolos(OutSolos(out: 0b0010)); fourfoldCaptureScene(1, in: &s); fourfoldLoadScene(0, in: &s)   // scene 1: output B soloed
        let held = OutKeysHeld(keys: [OutKeyHeld(key: .halfSolo(4), lit: true)])                     // a finger on lane 3's first S
        XCTAssertTrue(OutKeysDoc(s).showing(held).isLit(.halfSolo(4)))
        var one = s; fourfoldLoadScene(1, in: &one)
        let shown = OutKeysDoc(one).showing(held)
        XCTAssertTrue(shown.isLit(.halfSolo(4))); XCTAssertFalse(shown.isLit(.outSolo(1)), "the held S keeps its state: the scene's output solo is set aside under it")
        var want = one; want.euclideousOutputSoloMask = nil; want.euclideousPartSoloMask = 0b1_0000
        XCTAssertEqual(Self.render(outKeysRenderDoc(one, held: held)).text, Self.render(want).text)
        XCTAssertTrue(OutKeysDoc(one).isLit(.outSolo(1))); XCTAssertFalse(OutKeysDoc(one).isLit(.halfSolo(4)), "the lift: what the scene holds")
        XCTAssertFalse(fourfoldSceneEdited(document: one), "a hold marks no scene edited")
    }

    // MARK: test 17 (revised 2026-12-30) — a scene's solos land in the same buffer as the rest of it, on the real audio unit

    private static let spb = 24_000.0                                                              // samples a beat at 120 and 48 kHz
    private static func ons(_ host: SessionHost, from: Double, to: Double) -> [WireEvent] { host.events.filter { $0.isNoteOn && Double($0.sample) >= from * spb && Double($0.sample) < to * spb } }
    /// A scene with a half soloed lands on its bar line while the kernel's live solo word (which a page that has spoken owns, and which outranks a snapshot's mask) still says "nothing soloed": from the line on only
    /// that half is heard, in windows rendered with NO turn of the main thread, so before anything could have been written down. And the other way: a scene with nothing soloed lands under a live word that solos.
    func testASceneLandsItsSolosInTheSameBufferAsTheRest() throws {
        var s = O.doc(drum: true); s.fourfoldSceneSwitch = .bar
        fourfoldCaptureScene(0, in: &s)                                                              // scene 0: nothing soloed
        s.writeSolos(OutSolos(part: 0b0000_0001)); s.euclideousLines?[2].pulses = 5; fourfoldCaptureScene(1, in: &s)   // scene 1: lane 1's DRUM soloed (on A), and another rhythm on lane 3
        s.writeSolos(OutSolos(out: 0b0010)); fourfoldCaptureScene(2, in: &s)                            // scene 2: output B soloed
        fourfoldLoadScene(0, in: &s)
        let host = SessionHost(); host.load(s); SessionHost.turn(); host.hold([48, 52, 55, 59, 60, 64, 67, 71])
        host.au.setEuclideousPartSoloLive(0); host.au.setEuclideousSoloLive(0); host.au.setSceneChainLive(soloMask: 0, partSoloMask: 0, lockRevs: 0)   // a page has spoken
        _ = host.run(to: 2, frames: 256)
        host.au.sceneTap(1, enabled: true)
        host.playTicking(to: 3.5, frames: 256)                                                       // the landing is prepared for the bar line at beat 4
        XCTAssertGreaterThan(Set(Self.ons(host, from: 2, to: 3.9).map { $0.cable }).count, 3, "before the line every lane plays")
        host.play(to: 6, frames: 256)                                                                // across the line and two beats on, with no turn of the main thread
        XCTAssertEqual(host.au.uiSceneDocument().fourfoldActiveSceneResolved, 0, "nothing has been written down yet")
        let after = Self.ons(host, from: 4, to: 6)
        XCTAssertGreaterThan(after.count, 4); XCTAssertEqual(Set(after.map { $0.cable }), [0, 1], "from the line on, only lane 1's drum: on A and its share of ALL")
        host.playTicking(to: 8.5, frames: 256)                                                       // the main thread writes it down: the document, and the live words with it
        let doc = host.au.uiSceneDocument()
        XCTAssertEqual(doc.fourfoldActiveSceneResolved, 1); XCTAssertEqual(OutSolos(stored: doc), OutSolos(part: 1)); XCTAssertFalse(host.au.uiSceneEdited())
        XCTAssertEqual(Set(Self.ons(host, from: 6, to: 8.5).map { $0.cable }), [0, 1], "…and it stays so once the live box has caught up")
        // an output's solo lands the same way (it is in the snapshot), and the half's solo goes out in the same buffer
        host.au.sceneTap(2, enabled: true)
        host.playTicking(to: 11.5, frames: 256); host.play(to: 14, frames: 256)
        XCTAssertEqual(host.au.uiSceneDocument().fourfoldActiveSceneResolved, 1)
        let b = Self.ons(host, from: 12, to: 14)
        XCTAssertGreaterThan(b.count, 2); XCTAssertEqual(Set(b.map { $0.cable }), [0, 2], "only output B, from every half that reaches it")
        // back to the scene with nothing soloed
        host.playTicking(to: 14.5, frames: 256); host.au.sceneTap(0, enabled: true)
        host.playTicking(to: 15.5, frames: 256); host.play(to: 18, frames: 256)
        XCTAssertGreaterThan(Set(Self.ons(host, from: 16, to: 18).map { $0.cable }).count, 3, "everything is back on the line")
        host.playTicking(to: 19, frames: 256)
        XCTAssertTrue(OutSolos(stored: host.au.uiSceneDocument()).isNone)
        host.stop(256)
        XCTAssertEqual(SessionCompare.hanging(host.events), [])
    }
    /// REVERT, and a tap on the playing scene on BAR and on NOW, put the scene's own keys back when they land: a solo or a mute made since ends at the line.
    func testARevertAndATapOnThePlayingScenePutTheKeysBack() throws {
        for way in ["revert", "bar", "now"] {
            var s = O.doc(drum: true); s.fourfoldSceneSwitch = way == "now" ? .now : .bar; s.fourfoldSceneRevert = way == "revert" ? 1 : 0
            s.writeSolos(OutSolos(part: 0b0000_0001)); fourfoldCaptureScene(0, in: &s)              // the scene: lane 1's DRUM soloed, on A
            let host = SessionHost(); host.load(s); SessionHost.turn(); host.hold([48, 52, 55, 59, 60, 64, 67, 71])
            _ = host.run(to: 1, frames: 256)
            // a hand lights output C's S, which puts the half's out, and mutes output A: the page's two writes and its live words
            host.au.editDocument { $0.writeSolos(OutSolos(out: 0b0100)); $0.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0, 0xFFFF, 0xFFFF, 0xFFFF]) }
            host.au.setEuclideousPartSoloLive(0); host.au.setEuclideousSoloLive(0); host.au.setSceneChainLive(soloMask: 0, partSoloMask: 0, lockRevs: 0)
            SessionHost.turn()
            XCTAssertTrue(host.au.uiSceneEdited(), "\(way): one tap on a key lights the edited dot")
            host.playTicking(to: 2.5, frames: 256)
            XCTAssertEqual(Set(Self.ons(host, from: 1.5, to: 2.5).map { $0.cable }), [0, 3], "\(way): only C meanwhile")
            if way != "revert" { host.au.sceneTap(0, enabled: true) }
            host.playTicking(to: 9, frames: 256)
            let doc = host.au.uiSceneDocument()
            XCTAssertEqual(OutSolos(stored: doc), OutSolos(part: 1), "\(way)"); XCTAssertTrue(doc.euclideousOutputMutesResolved.isAllDefault, "\(way)"); XCTAssertFalse(host.au.uiSceneEdited(), "\(way)")
            let after = Self.ons(host, from: 8, to: 9)
            XCTAssertFalse(after.isEmpty, way); XCTAssertEqual(Set(after.map { $0.cable }), [0, 1], "\(way): the scene's own solo again")
            host.stop(256)
            XCTAssertEqual(SessionCompare.hanging(host.events), [], way)
        }
    }

    /// §3.5, "in the same write and the same buffer": an output's S lights and puts a half's out. The outputs' solo is in the next snapshot; the word that lets the halves go waits for that snapshot, so that between the
    /// two both hold and nothing else is heard. (Set at once instead, the word is first and everything sounds until the snapshot comes: the second pass shows that the test can tell.)
    func testTheWordThatLetsTheHalvesGoWaitsForTheSnapshotThatSolosTheOutput() throws {
        var s = O.doc(drum: true); s.writeSolos(OutSolos(part: 0b0000_0001))                            // lane 1's DRUM soloed, on A
        for waits in [true, false] {
            let host = SessionHost(); host.load(s); SessionHost.turn(); host.hold([48, 52, 55, 59, 60, 64, 67, 71])
            host.au.setEuclideousPartSoloLive(1); host.au.setEuclideousSoloLive(0); host.au.setSceneChainLive(soloMask: 0, partSoloMask: 1, lockRevs: 0)
            _ = host.run(to: 2, frames: 256)
            XCTAssertEqual(Set(Self.ons(host, from: 0, to: 2).map { $0.cable }), [0, 1])
            host.au.editDocument { $0.writeSolos(OutSolos(out: 0b0100)) }                               // the page's lift of a tap on output C's S: one write, then the word
            if waits { host.au.setSoloLiveWithNextSnapshot(lane: 0, part: 0) } else { host.au.setEuclideousPartSoloLive(0); host.au.setEuclideousSoloLive(0) }
            host.play(to: 4, frames: 256)                                                              // two beats with no turn of the main thread: the snapshot has not been built
            let between = Set(Self.ons(host, from: 2, to: 4).map { $0.cable })
            if waits { XCTAssertEqual(between, [0, 1], "the halves' solo holds until the outputs' is there") } else { XCTAssertGreaterThan(between.count, 3, "set at once, the word is first: everything sounds") }
            SessionHost.turn(); host.play(to: 6, frames: 256)
            XCTAssertEqual(Set(Self.ons(host, from: 4, to: 6).map { $0.cable }), [0, 3], "then only output C")
            host.stop(256)
            XCTAssertEqual(SessionCompare.hanging(host.events), [])
        }
    }
    /// §3.11 — capture takes what is stored, never a key that is being held.
    func testCaptureTakesWhatIsStoredNotAHeldKey() {
        let host = SessionHost(); host.load(O.doc(drum: false)); SessionHost.turn()
        host.au.setOutKeysHeld(OutKeysHeld(keys: [OutKeyHeld(key: .halfSolo(2), lit: true), OutKeyHeld(key: .outMute(1), lit: true), OutKeyHeld(key: .halfMute(0), lit: true)]), compose: true)
        host.au.editDocument { fourfoldCaptureScene(4, in: &$0) }
        let slot = host.au.uiScene(4)
        XCTAssertEqual(slot?.solos?.solos, OutSolos()); XCTAssertNil(slot?.outputMutes); XCTAssertEqual(slot?.lines[0].riffOnResolved, true)
        XCTAssertFalse(host.au.uiSceneEdited(), "…and the held keys are no edit of what was captured")
    }

    // MARK: the review of 2026-12-31

    /// A momentary solo (the lane's SOLO tile, a header's PLAY, MIX's S) lifted, or pressed, just before a scene lands is right from the line on. The prepared landing used to carry the holds as they were when it was
    /// prepared, and played those until the main thread wrote the landing down; now it carries the scene's latched solos alone and the render thread lays over them what is held at that moment.
    func testAHoldLiftedOrPressedJustBeforeASceneLandsIsRightAtTheLine() throws {
        for pressed in [false, true] {
            var s = O.doc(drum: true); s.fourfoldSceneSwitch = .bar
            fourfoldCaptureScene(0, in: &s); s.euclideousLines?[2].pulses = 5; fourfoldCaptureScene(1, in: &s); fourfoldLoadScene(0, in: &s)   // neither scene has a solo
            let host = SessionHost(); host.load(s); SessionHost.turn(); host.hold([48, 52, 55, 59, 60, 64, 67, 71])
            func page(holds lane: UInt8) { host.au.setEuclideousPartSoloLive(0); host.au.setEuclideousSoloLive(lane); host.au.setSceneChainLive(soloMask: lane, partSoloMask: 0, lockRevs: 0, soloHeld: lane, partSoloHeld: 0) }
            page(holds: pressed ? 0 : 0b0010)                                                        // a finger on lane 2's SOLO tile, or none
            _ = host.run(to: 2, frames: 256)
            host.au.sceneTap(1, enabled: true)
            host.playTicking(to: 3.8, frames: 256)                                                   // the landing is prepared for the bar line at beat 4, with the holds as they are
            page(holds: pressed ? 0b0010 : 0)                                                        // about 100 ms before the line the finger lifts, or lands; the landing is not prepared again
            host.play(to: 6, frames: 256)                                                            // across the line with no turn of the main thread
            XCTAssertEqual(host.au.uiSceneDocument().fourfoldActiveSceneResolved, 0, "nothing has been written down yet")
            let cables = Set(Self.ons(host, from: 4, to: 6).map { $0.cable })
            if pressed { XCTAssertEqual(cables, [0, 2, 3], "the hold that landed just before the line: only lane 2, on B and C, from the line on") }
            else { XCTAssertGreaterThan(cables.count, 3, "the hold that lifted just before the line: every lane plays the new scene's downbeat") }
            host.playTicking(to: 8, frames: 256)
            XCTAssertEqual(host.au.uiSceneDocument().fourfoldActiveSceneResolved, 1)
            XCTAssertEqual(Set(Self.ons(host, from: 6.5, to: 8).map { $0.cable }).count > 3, !pressed, "…and it stays so once the landing is written down")
            host.stop(256)
            XCTAssertEqual(SessionCompare.hanging(host.events), [])
        }
    }
    /// A word set by itself while a pair of words waits for its snapshot joins the pair. (It used to drop the pair, and the pair's other word was never written: the half's solo that an output's S had put out played on.)
    func testAWordSetWhileAPairWaitsJoinsThePair() throws {
        var s = O.doc(drum: true, { l, i in if i == 1 { l.swapOn = true } }); s.writeSolos(OutSolos(part: 0b0001_0000))   // lane 3's DRUM soloed: it is on C and D. Lane 2's kit is on C.
        let host = SessionHost(); host.load(s); SessionHost.turn(); host.hold([48, 52, 55, 59, 60, 64, 67, 71])
        host.au.setEuclideousPartSoloLive(0b0001_0000); host.au.setEuclideousSoloLive(0); host.au.setSceneChainLive(soloMask: 0, partSoloMask: 0b0001_0000, lockRevs: 0)
        _ = host.run(to: 2, frames: 256)
        host.au.editDocument { $0.writeSolos(OutSolos(out: 0b0100)) }                                    // output C's S is tapped: the half's solo goes out with the snapshot…
        host.au.setSoloLiveWithNextSnapshot(lane: 0, part: 0)
        host.au.setEuclideousSoloLive(0b0010)                                                           // …and in the same turn a finger lands on lane 2's SOLO tile
        SessionHost.turn(); host.play(to: 6, frames: 256)
        let onC = Self.ons(host, from: 2.1, to: 6).filter { $0.cable == 3 }
        XCTAssertFalse(onC.isEmpty, "lane 2 is heard on C")
        XCTAssertFalse(onC.contains { $0.b1 == 42 }, "lane 3's drum is not: its solo went out with the pair")
        host.stop(256)
    }
    /// A preset's undo step puts the session's BEFORE back with the sixteen slots it belongs to; no other step touches it.
    func testUndoingAPresetLoadPutsBeforeBackWithTheScenes() {
        var d = O.doc(drum: false); d.euclideousPartSoloMask = 0b0001; fourfoldCaptureScene(0, in: &d)
        var b = d.fourfoldScenesResolved; var f = b[0]!; f.solos = nil; b[0] = f; d.fourfoldScenes = b      // an old scene
        d.writeSolos(OutSolos(out: 0b0010)); XCTAssertEqual(d.euclideousSolosBefore?.solos, OutSolos(part: 1))
        let step = FourfoldSceneStep(document: d, preset: true), plain = FourfoldSceneStep(document: d, preset: false)
        var loaded = O.doc(drum: false)                                                               // the preset: its own slots, and no BEFORE
        XCTAssertNil(loaded.euclideousSolosBefore)
        var kept = loaded; plain.apply(to: &kept); XCTAssertNil(kept.euclideousSolosBefore, "a capture's or a load's step leaves BEFORE as it is: written once")
        step.apply(to: &loaded)
        XCTAssertEqual(loaded.euclideousSolosBefore?.solos, OutSolos(part: 1)); XCTAssertNil(loaded.fourfoldScenesResolved[0]?.solos)
        fourfoldLoadScene(0, in: &loaded); XCTAssertEqual(OutSolos(stored: loaded), OutSolos(part: 1), "the old scene loads with the solos it loaded with before the preset")
    }
    /// The short answers the page and the grid's state read are the one functions' answers: a doc of masks alone against the whole one, what the page is handed once a pass, and the state's own two.
    func testTheStatesOwnShortAnswersAreTheOneFunctions() {
        var g = SessionRNG(0x5EE7)
        for n in 0..<600 {
            let drum = n % 2 == 1
            var s = O.doc(drum: drum, { l, _ in l.riffOn = g.b(0.7); l.notesOn = g.b(0.7); if g.b(0.15) { l.enabled = false } })
            var m = EuclideousOutputMutes(); for o in 0..<4 { switch g.i(0...3) { case 0: m[o].cells16 = 0; case 1: m[o].cells16 = UInt16(g.i(1...0xFFFE)); default: break } }
            s.euclideousOutputMutes = m.isAllDefault ? nil : m
            switch g.i(0...4) { case 1: s.euclideousPartSoloMask = UInt8(g.i(1...255)); case 2: s.euclideousOutputSoloMask = UInt8(g.i(1...15)); case 3: s.euclideousSoloMask = UInt8(g.i(1...15))
            case 4: s.euclideousPartSoloMask = UInt8(g.i(1...255)); s.euclideousOutputSoloMask = UInt8(g.i(1...15)); default: break }
            let whole = OutKeysDoc(s)
            var held = OutKeysHeld(); for k in OutKey.all where g.b(0.12) { held.keys.append(Self.landed(k, on: whole.showing(held), cells: 0x00F0)) }
            let shown = whole.showing(held), masks = OutKeysDoc(masks: s).showing(held)
            XCTAssertEqual([masks.laneSolo, masks.partSolo, masks.outSolo], [shown.laneSolo, shown.partSolo, shown.outSolo], "\(n)"); XCTAssertEqual(masks.mutes, shown.mutes, "\(n)")
            let seen = OutKeysSeen(mutes: s.euclideousOutputMutesResolved, laneSolo: s.euclideousSoloMaskResolved, partSolo: s.euclideousPartSoloMaskResolved, outSolo: s.euclideousOutputSoloMask ?? 0, held: held)
            XCTAssertEqual(seen.heard, whole.heard(held).mutes, "\(n)"); XCTAssertEqual([seen.laneSolo, seen.partSolo], [shown.laneSolo, shown.partSolo], "\(n)")
            XCTAssertEqual(outKeysRenderDoc(s, held: held), { var o = s; shown.apply(to: &o); return o }(), "\(n): the render document, with the lanes read only for a held M on a half")
            let state = outGridState(lines: shown.lines, masters: OutGridMasters(), mutes: shown.mutes, soloSilenced: { _, _ in false }, ranks: { _, _ in 0 }, outSolo: shown.soloedOutputs, soloedParts: shown.soloedParts, layout: .keys)
            for o in 0..<4 {
                XCTAssertEqual(state.outSoloSilenced(o), state.outSolo != 0 && outOutputSoloSilenced(o, mutes: state.mutes, solo: state.outSolo), "\(n) \(o)")
                XCTAssertEqual(state.notHeard(o), state.heard[o].isFullyMuted, "\(n) \(o)")
            }
        }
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
