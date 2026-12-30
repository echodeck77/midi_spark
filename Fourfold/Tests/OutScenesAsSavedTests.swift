//  OutScenesAsSavedTests.swift — OUT GRID, AMENDMENT 1 as revised 2026-12-30 (Docs/ferry-out-grid-amend-1.md) §9 test 1: NOTHING SAVED CHANGES, "with every scene of each session loaded in turn and no key touched".
//
//  Sessions with muted outputs, latched solos, PLAY flags off, painted mutes and four scenes, as main SAVED them before the revision (`26008af6`: for all of this the code of build 1.1.0 (20), and of 1.1.0 (19) but for
//  the output solo), and what main played of each: as saved; with its scenes loaded one after another in one run; and with each scene loaded on the session as saved. The JSON files are main's own bytes: a scene in them
//  holds no solo, because no scene did.
//
//  NO PIN MAY EVER BE EDITED TO MAKE THIS PASS. Capture refuses to overwrite: it writes only what is missing, and only under TEST_RUNNER_FF_PIN_AS_SAVED=1. The pins and the JSON were captured on main at `26008af6`, in a
//  checkout of its own, with this file copied in; a fixture added later would be captured by later code and prove nothing about main.
//
//  "both-edges" is a session only build 1.1.0 (20) could save: an S lit over a lane AND beside an output (it let two solos cross). The revision's §3.5 says of such a document "the lanes' count and the outputs' don't";
//  THE RULE says it sounds as it did. THE RULE is above all others: it is pinned here with the rest, and plays what main played (`OutKeysTests.testADocumentThatHoldsBothEdgesPlaysAsItWasSaved`).

import XCTest

final class OutScenesAsSavedTests: XCTestCase {
    private typealias O = OutGridAsSavedTests
    private typealias G = GateModesAsSavedTests
    private static let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Scripts/fourfold-harness/as-saved-scenes")
    private static let buffers: [UInt32] = [64, 256, 1024]
    private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; return e }()
    static let slots = [0, 3, 9, 15]
    static let names: [String] = ["mel", "drum"].flatMap { k in ["part-solo", "two-part-solos", "lane-mask", "no-solo", "output-solo", "both-edges"].map { "\(k)-\($0)" } }

    // MARK: fixtures (built by the capture only; the checks read main's JSON)

    /// A session with four scenes that differ in rhythm, routing, PLAY flags and output mutes (one muted, one painted, none), back on the first. `start`: what the session holds that no scene did, and its first mutes.
    private static func session(drum: Bool, _ start: (inout PluginState) -> Void) -> PluginState {
        var d = O.doc(drum: drum, { l, i in if i == 1 { l.riffOn = false } }); start(&d)
        fourfoldCaptureScene(0, in: &d)
        d.euclideousLines = O.lanes(drum: drum) { l, i in l.pulses = [3, 5, 4, 7][i]; if i == 0 { l.notesOn = false } }
        d.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0xFFFF, 0, 0xFFFF]); fourfoldCaptureScene(3, in: &d)            // output C muted
        d.euclideousLines = O.lanes(drum: drum) { l, i in l.riffOutMask = [0b0100, 0b0001, 0b0010, 0b1000][i]; l.rate = .r1_8 }
        d.euclideousOutputMutes = O.cells([0, 1, 0, 0], [0xFFFF, 0x0F5A, 0xFFFF, 0xFFFF]); fourfoldCaptureScene(9, in: &d)       // output B painted
        d.euclideousLines = O.lanes(drum: drum) { l, i in l.pulses = [7, 2, 5, 3][i]; if i == 2 { l.riffOn = false; l.notesOn = false } }
        d.euclideousOutputMutes = nil; fourfoldCaptureScene(15, in: &d)
        fourfoldLoadScene(0, in: &d)
        return d
    }
    private static func build(_ name: String) -> PluginState {
        let drum = name.hasPrefix("drum-")
        switch name.split(separator: "-").dropFirst().joined(separator: "-") {
        case "part-solo": return session(drum: drum) { $0.euclideousPartSoloMask = 0b0000_0001; $0.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0xFFFF, 0xFFFF, 0]) }   // lane 1's first half soloed, output D muted
        case "two-part-solos": return session(drum: drum) { $0.euclideousPartSoloMask = 0b0001_0101; if drum { $0.swapMaster = false } else { $0.stackMaster = false } }   // the first halves of lanes 1 to 3; lane 2's is off, so it has M and S both
        case "lane-mask": return session(drum: drum) { $0.euclideousSoloMask = 0b0100; $0.euclideousPartSoloMask = 0b0000_0010; $0.euclideousOutputMutes = O.cells([2, 0, 0, 0], [0x0F5A, 0xFFFF, 0xFFFF, 0xFFFF]) }
        case "no-solo": return session(drum: drum) { $0.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0, 0xFFFF, 0xFFFF]); if drum { $0.drumMaster = false } else { $0.riffMaster = false } }
        case "both-edges": return session(drum: drum) { $0.euclideousPartSoloMask = 0b0001_0001; $0.euclideousOutputSoloMask = 0b0101 }                // lanes 1 and 3's first halves, and outputs A and C
        default: return session(drum: drum) { $0.euclideousOutputSoloMask = 0b0110 }                                             // build 1.1.0 (20) could save one; no scene of its held it
        }
    }

    // MARK: what is played

    private static func loaded(_ slot: Int, on d: PluginState) -> PluginState { var s = d; fourfoldLoadScene(slot, in: &s); return s }
    /// The three runs of a session: as saved; its scenes one after another, each loaded on what the last left (and back to the first); each scene loaded on the session as saved.
    private static func runs(_ d: PluginState) -> [(String, [(PluginState, Double)])] {
        var out: [(String, [(PluginState, Double)])] = [("as-saved", [(d, 8)])]
        var turn: [(PluginState, Double)] = [(d, 4)], now = d
        for (n, slot) in (slots.dropFirst() + [slots[0]]).enumerated() { now = loaded(slot, on: now); turn.append((now, Double(8 + 4 * n))) }
        out.append(("in-turn", turn))
        for slot in slots { out.append(("scene-\(slot)", [(loaded(slot, on: d), 8)])) }
        return out
    }
    private static func render(_ phases: [(PluginState, Double)], frames: UInt32) -> G.Rec { CCPartsAsSavedTests.render(phases, frames: frames) }

    // MARK: pins

    private static func pins() -> [String: String] {
        guard let s = try? String(contentsOf: dir.appendingPathComponent("pins.txt"), encoding: .utf8) else { return [:] }
        var out: [String: String] = [:]
        for l in s.split(separator: "\n") { let p = l.split(separator: " "); if p.count == 4 { out["\(p[0]) \(p[1])"] = "\(p[2]) \(p[3])" } }
        return out
    }
    private static func line(_ e: G.Rec) -> String { "\(e.ev.count) \(String(e.hash, radix: 16))" }
    private static func line(_ d: Data) -> String { "\(d.count) \(String(d.reduce(UInt64(0xcbf29ce484222325)) { ($0 ^ UInt64($1)) &* 0x100000001b3 }, radix: 16))" }

    /// The one writer. It never replaces a pin.
    func testCaptureMissingPins() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FF_PIN_AS_SAVED"] == "1", "capture runs only under TEST_RUNNER_FF_PIN_AS_SAVED=1")
        try FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        let had = Self.pins(); var lines = had.map { "\($0.key) \($0.value)" }
        for n in Self.names where had["\(n)~as-saved 256"] == nil {
            let json = try Self.encoder.encode(Self.build(n)), opened = try XCTUnwrap(PresetStore.decode(json), n)
            for (run, phases) in Self.runs(opened) { for f in Self.buffers {
                let e = Self.render(phases, frames: f); lines.append("\(n)~\(run) \(f) \(Self.line(e))")
                if f == 256 { try e.text.write(to: Self.dir.appendingPathComponent("\(n)~\(run).events"), atomically: true, encoding: .utf8) }
            } }
            lines.append("\(n)~saved 0 \(Self.line(try Self.encoder.encode(opened)))")
            try json.write(to: Self.dir.appendingPathComponent("\(n).json"))
        }
        try (lines.sorted().joined(separator: "\n") + "\n").write(to: Self.dir.appendingPathComponent("pins.txt"), atomically: true, encoding: .utf8)
    }

    // MARK: the checks

    private static func opened(_ n: String) throws -> PluginState { try XCTUnwrap(PresetStore.decode(Data(contentsOf: dir.appendingPathComponent("\(n).json"))), n) }

    /// Test 1: every session main saved, opened by this build, plays what main played of it: as saved, with its scenes loaded in turn, and with each scene loaded. Event for event at 256 frames.
    func testSavedSessionsPlayAsPinnedWithEverySceneLoaded() throws {
        let pins = Self.pins()
        XCTAssertEqual(pins.count, Self.names.count * (6 * Self.buffers.count + 1), "every pin is there")
        for n in Self.names {
            let d = try Self.opened(n)
            for (run, phases) in Self.runs(d) { for f in Self.buffers {
                guard let want = pins["\(n)~\(run) \(f)"] else { XCTFail("no pin for \(n)~\(run) at \(f)"); continue }
                let e = Self.render(phases, frames: f)
                XCTAssertEqual(Self.line(e), want, "\(n) (\(run)) at \(f) frames changed: a saved session sounds different")
                if f == 256, let old = try? String(contentsOf: Self.dir.appendingPathComponent("\(n)~\(run).events"), encoding: .utf8), old != e.text {
                    let x = old.split(separator: "\n"), y = e.text.split(separator: "\n"), i = zip(x, y).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(x.count, y.count)
                    XCTFail("\(n)~\(run): first difference at event \(i): was \(i < x.count ? x[i] : "-"), is \(i < y.count ? y[i] : "-")")
                }
            } }
        }
    }
    /// …and opening and saving it writes back, value for value, what main wrote back: none of the new fields, in the session or in a scene. Nor does loading its scenes write one.
    func testOpeningSavingAndLoadingScenesWritesNoNewField() throws {
        let pins = Self.pins()
        for n in Self.names {
            let d = try Self.opened(n), saved = try Self.encoder.encode(d)
            XCTAssertEqual(Self.line(saved), pins["\(n)~saved 0"], "\(n): opening and saving it writes a different value")
            XCTAssertEqual(try Self.encoder.encode(try XCTUnwrap(PresetStore.decode(saved), n)), saved, "\(n): opened and saved twice")
            var now = d
            for slot in Self.slots.dropFirst() + [Self.slots[0]] { now = Self.loaded(slot, on: now) }
            let text = String(decoding: try Self.encoder.encode(now), as: UTF8.self)
            for key in ["euclideousSolosBefore", "\"solos\""] { XCTAssertFalse(text.contains(key), "\(n): \(key) was written with no key touched") }
        }
    }
    /// The fixtures are worth pinning only if they sound and a scene changes the stream.
    func testFixturesAreNotVacuous() throws {
        for n in Self.names {
            let d = try Self.opened(n)
            XCTAssertEqual(Self.slots.filter { d.fourfoldScenesResolved[$0] != nil }.count, 4, n)
            var hashes = Set<UInt64>()
            for (run, phases) in Self.runs(d) { let e = Self.render(phases, frames: 256); hashes.insert(e.hash); XCTAssertGreaterThan(e.noteOns, 8, "\(n)~\(run)") }
            XCTAssertGreaterThanOrEqual(hashes.count, 5, "\(n): its scenes play alike (as saved, it is on its first scene: those two runs are one)")
        }
    }
}
