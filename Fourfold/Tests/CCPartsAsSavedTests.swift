//  CCPartsAsSavedTests.swift — CC PARTS (Docs/ferry-cc-parts.md) §8 test 1: NOTHING SAVED CHANGES.
//  The golden harness plays the default document, every factory preset and the hardening documents (three of them with CC slots); `OutGridAsSavedTests` pins every factory preset at three buffer sizes,
//  `GateModesAsSavedTests` and `DrumRatchAsSavedTests` the gates and the ratchets. These pins add what this ferry could disturb: sessions with EVERY CC slot on, with every value (HITS, RIFF, PING, CLIMB),
//  auto and picked FROM, on MELODIC and DRUM (RIFF on a DRUM session included), across riff rests with each ON REST, SWAP and LAYER, delayed and MISSES kit hits, gap stacks with WHEN and FIRST, CHANCE, OFF,
//  FILL, ALT, NUDGE and FEEL, mutes and solos, HIT walks, RESETS, swing, and scenes that carry slots loaded while playing. Each at buffers of 64, 256 and 1024.
//  The pins (Scripts/fourfold-harness/as-saved-cc/) were captured on UNMODIFIED main (daf03714) before any engine edit:
//    pins.txt        one line per fixture and buffer: name, frames, event count, FNV-1a hash of every MIDI message (notes and CC, in the order sent); `<name>~saved 0` is the size and hash of the JSON main writes after opening it
//    <name>.json     the document exactly as main's encoder wrote it
//    <name>.events   the event list at 256 frames, kept for a few fixtures so a difference can be read
//  Each size is held to what main played at that size; sizes are not compared with each other here (see `OutGridAsSavedTests`).
//  NO PIN MAY EVER BE EDITED TO MAKE THIS PASS. Capture refuses to overwrite: it writes only what is missing, and only under TEST_RUNNER_FF_PIN_AS_SAVED=1.

import XCTest

final class CCPartsAsSavedTests: XCTestCase {
    private typealias G = GateModesAsSavedTests
    private typealias O = OutGridAsSavedTests
    private static let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Scripts/fourfold-harness/as-saved-cc")
    static let buffers: [UInt32] = [64, 256, 1024]
    static let beats = 32.0

    // MARK: rendering

    /// Plays each document to its `until` beat, then stops, with eight notes held. `swing`: the scene's swing, as the page sets it.
    static func render(_ phases: [(PluginState, Double)], frames: UInt32, swing: Int? = nil) -> GateModesAsSavedTests.Rec {
        let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag(); let sr = 48_000.0, tempo = 120.0
        for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
        var ts = 0.0, last = O.box(phases[0].0, swing: swing)
        func now() -> Double { ts * tempo / 60 / sr }
        for (doc, until) in phases {
            last = O.box(doc, swing: swing)
            while now() < until {
                router.process(box: last, pool: np, playing: true, beatPos: now(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
                ts += Double(frames)
            }
        }
        router.process(box: last, pool: np, playing: false, beatPos: now(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }

    // MARK: fixtures

    /// All sixteen slots on. Each output has the four values; FROM is auto on some and picked on others; shapes, curves, TO, PASSES and inverted ranges vary. `turn` rotates which slot has which value.
    static func slots(turn: Int = 0, _ edit: (inout EmitterCC, Int) -> Void = { _, _ in }) -> EmitterCCSet {
        var set = EmitterCCSet()
        let modes: [EmitterCCValueMode] = [.hits, .riff, .pingPong, .climb]
        for o in 0..<4 {
            for s in 0..<4 {
                let k = o * 4 + s
                var c = EmitterCC(on: true, ccNumber: [74, 71, 1, 11][s] + o, valueMode: modes[(s + o + turn) % 4],
                                  high: [127, 118, 20, 96][(k + turn) % 4], low: [0, 12, 110, 40][(k + turn) % 4],
                                  hold: [25, 100, 0, 50, 10][k % 5], ramp: [50, 0, 100, 30, 90][k % 5],
                                  to: k % 3 == 0 ? .next : .rest, curve: k % 2 == 0 ? .exp : .lin, passes: [1, 2, 4, 3][(k / 2) % 4],
                                  driverLane: (k + o) % 3 == 0 ? nil : 1 + (k * 3 + turn) % 4)
                edit(&c, k); set[k] = c
            }
        }
        return set
    }
    private static let riffRests = [1, 0, 5, 3, 0, 8, 2, 0]
    private static func doc(drum: Bool, turn: Int = 0, _ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, state: (inout PluginState) -> Void = { _ in }) -> PluginState {
        O.doc(drum: drum, lane) { $0.euclideousEmitterCCs = slots(turn: turn); $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 3, 5, 2, 4, 6, 8, 7]); state(&$0) }
    }
    private static func fill(_ l: inout EuclidLine, _ i: Int) { l.fillOn = true; l.fillBars = (0..<8).map { $0 % 2 == 1 }; l.fillSpeed = UInt8(1 + i); l.fillLength = 1 }

    static let fixtures: [(String, PluginState)] = {
        var out: [(String, PluginState)] = []
        for (k, d) in [("mel", false), ("drum", true)] {
            func add(_ name: String, turn: Int = 0, _ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, state: (inout PluginState) -> Void = { _ in }) {
                out.append(("\(k)-\(name)", doc(drum: d, turn: turn, lane, state: state)))
            }
            for t in 0..<4 { add("plain-\(t)", turn: t) }
            // riff rests: every value over a riff with three empty columns, with each ON REST (RIFF on a DRUM session reads the same stored grid)
            for (n, r) in [("skip", EuclidRiffOnRest.skip), ("tie", .tie), ("repeat", .repeatLast)] {
                add("rests-\(n)", turn: 1, { l, i in l.riffOnRest = r; l.riffLength = [8, 5, 8, 7][i]; l.riffStride = [1, 1, 3, 1][i]; l.riffRotate = i }, state: { $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: riffRests) })
            }
            add("fill", { l, i in fill(&l, i) })
            add("fill-all", turn: 2, { l, i in fill(&l, i); l.fillHits = [.all, .flip, .build, .keep][i]; l.fillLand = i % 2 == 0 })
            add("alt", turn: 1, { l, i in
                l.altUnit = .hit; l.altMainCount = 2; l.altAltCount = 1
                l.altRiff = EuclideousAltPart(outOn: true, out: [0b1000, 0b0001, 0, 0b0110][i], velOn: true, vel: 70, gateOn: true, gate: 40); l.altNotes = EuclideousAltPart(outOn: true, out: [0b0001, 0, 0b0100, 0b1111][i])
            })
            add("off-vel", turn: 3, { l, i in if d { l.drumVelOff = true; l.kitVelOff = i % 2 == 0 } else { l.riffVelOff = true; l.stackVelOff = i % 2 == 0 } }, state: { $0.velocityLevels = [1, 4, 2, 3, 4, 1, 4, 2] })
            add("off-gate", turn: 2, { l, i in
                if d { l.drumGateMode = i % 2 == 0 ? .abs : .rel; l.drumGateShortMs = 0; l.drumGateLongMs = 200; l.drumGateShortPct = 0; l.drumGateLongPct = 100; l.kitGateMode = .rel; l.kitGateShortPct = 0; l.kitGateLongPct = 150 }
                else { l.riffGateMode = i % 2 == 0 ? .rel : .abs; l.riffGateShortMs = 0; l.riffGateLongMs = 200; l.riffGateShortPct = 0; l.riffGateLongPct = 100; l.stackGateMode = .rel; l.stackGateShortPct = 0; l.stackGateLongPct = 150 }
            }, state: { $0.gateGrid = [1, 4, 2, 3, 4, 1, 4, 2] })
            add("hitwalk", turn: 1, { l, i in
                if d { l.drumRiffEvery = .hit; l.kitRiffEvery = .hit; l.drumGateEvery = .hit; l.kitGateEvery = .hit } else { l.riffVelEvery = .hit; l.stackVelEvery = .hit; l.riffGateEvery = .hit; l.stackGateEvery = .hit; l.riffVelLevel = 40; l.stackVelLevel = 30 }
            }, state: { $0.gateGrid = [1, 4, 2, 3, 4, 1, 4, 2]; $0.velocityLevels = [4, 1, 3, 2, 1, 4, 2, 3] })
            add("mute-cells", state: { $0.euclideousOutputMutes = O.cells([0, 1, 2, 3], [0xF0F0, 0x5A5A, 0x0FF0, 0b1010]) })
            add("mute-out-b", turn: 2, state: { $0.euclideousOutputMutes = O.cells([0, 0, 0, 0], [0xFFFF, 0, 0xFFFF, 0xFFFF]) })
            add("mute-all", turn: 3, state: { $0.euclideousOutputMutes = O.cells([0, 1, 2, 3], [0, 0, 0, 0]) })
            add("mute-lane", turn: 1, { l, i in l.muteCells16 = [0xF0F0, nil, 0x3333, nil][i]; l.muteUnit = [0, nil, 1, nil][i]; if i == 3 { l.enabled = false } })
            add("solo", turn: 2, { l, i in if i == 1 { l.riffOn = false }; if i == 2 { l.notesOn = false } }, state: { $0.euclideousPartSoloMask = 0b0011_0110; $0.riffMaster = k == "mel"; $0.drumMaster = k == "drum" })
            add("resets", turn: 3, { l, i in l.restartRhythmBars = [UInt8(1 + i)]; l.restartMelodyPasses = [2]; l.steps = 7; l.pulses = 4 })
            add("timing", turn: 1, { l, i in l.rotate = i; l.offsetFraction = [0.5, 0, 0.25, 0][i]; l.tilt = [0, 2, 0, -1][i]; l.direction = [.fwd, .bkw, .fwd, .pingpong][i] })
            add("empty-masks", turn: 2, { l, i in if i < 2 { l.riffOutMask = 0 }; if i > 1 { l.notesOutMask = 0 } })
            add("shared-outs", turn: 3, { l, i in l.riffOutMask = [0b0001, 0b0001, 0b0011, 0b1111][i]; l.notesOutMask = [0b0001, 0b0010, 0b0011, 0b1111][i] })
            add("slow-lanes", { l, i in l.rate = [.r1_8, .r1_4, .r1_16, .r1_8][i]; l.steps = [5, 3, 11, 16][i]; l.pulses = [2, 1, 5, 11][i] })
        }
        // MELODIC only: gap stacks with WHEN and FIRST, the grid's CHANCE, POLY, ADV STEP
        func mel(_ name: String, turn: Int = 0, _ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, state: (inout PluginState) -> Void = { _ in }) { out.append(("mel-\(name)", doc(drum: false, turn: turn, lane, state: state))) }
        for (n, w) in [("note", UInt8(0b01)), ("rest", 0b10), ("both", 0b11), ("gap-only", 0b00)] {
            mel("gap-\(n)", turn: 1, { l, i in l.notesWhen = w; l.notesGaps = true; l.notesFirst = i == 3 }, state: { $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: riffRests) })
        }
        mel("when-first", turn: 2, { l, i in l.notesWhen = [0b01, 0b10, 0b11, 0b01][i]; l.notesFirst = true }, state: { $0.euclideousRiff = EuclideousRiff(steps: 8, ranks: riffRests) })
        mel("chance", turn: 3, state: { $0.euclideousGridChance = EuclideousGridChance(riffRank: [100, 50, 100, 25, 100, 75, 100, 50], riffColumn: [50, 100, 75, 100, 100, 25, 100, 100], stackRank: [100, 100, 50, 100, 75, 100, 25, 100], stackLane: [75, 50, 100, 25, 100, 100, 100, 100]) })
        mel("adv-step", turn: 1, { l, i in l.riffAdvanceStep = i % 2 == 0; l.riffAdvanceEvery = 1 + i })
        // DRUM only: SWAP and LAYER with each way of picking, DELAY, CHANCE, NUDGE and FEEL
        func drum(_ name: String, turn: Int = 0, _ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, state: (inout PluginState) -> Void = { _ in }) { out.append(("drum-\(name)", doc(drum: true, turn: turn, lane, state: state))) }
        drum("swap", { l, i in l.swapOn = true; l.swapMode = .swap; l.swapOf = UInt8(3 + i); l.swapHits = 2 })
        drum("layer", turn: 1, { l, i in l.swapOn = true; l.swapMode = .layer; l.swapOf = UInt8(3 + i); l.swapHits = 1 })
        drum("kit-off", turn: 2, { l, _ in l.swapOn = false })
        drum("delay", turn: 3, { l, i in l.swapOn = true; l.swapMode = [.swap, .layer][i % 2]; l.swapOf = 4; l.swapHits = 2; l.swapDelay = UInt8(1 + i) })
        drum("misses", turn: 1, { l, i in l.swapOn = true; l.swapMode = .layer; l.swapCount = .misses; l.swapOf = 3; l.swapHits = 1; l.swapMissInner = i % 2 == 0; l.swapMissOuter = i % 2 == 1 })
        drum("passes", turn: 2, { l, i in l.swapOn = true; l.swapMode = [.swap, .layer][i % 2]; l.swapCount = .passes; l.swapOf = 2; l.swapHits = 1; l.swapPassFirst = i < 2; l.swapPassLast = i >= 2 })
        drum("chance", turn: 3, { l, i in l.drumChance = [50, 75, 100, 25][i]; l.secondChance = [100, 50, 25, 75][i] })
        for (n, v) in [("early", -20), ("late", 20)] { drum("nudge-\(n)", turn: 1, { l, i in l.riffNudge = [v, 0, v, -v][i]; l.stackNudge = [0, v, -v, v][i] }) }
        drum("feel", turn: 2, { l, i in l.drumPadXParam = .feel; l.drumPadXValue = [0, 2, 4, 6][i]; l.riffNudge = [0, 10, 0, -10][i] })
        // swing, on both modes (the scene's own value)
        out.append(("mel-swing", doc(drum: false, turn: 2))); out.append(("drum-swing", doc(drum: true, turn: 2, { l, i in l.riffNudge = [0, 20, -20, 0][i] })))
        // scenes that carry slots, loaded while playing
        for (k, d) in [("mel", false), ("drum", true)] {
            var sc = doc(drum: d); fourfoldCaptureScene(0, in: &sc)
            sc.euclideousEmitterCCs = slots(turn: 2); sc.euclideousLines = O.lanes(drum: d) { l, i in l.pulses = [3, 5, 4, 7][i] }; fourfoldCaptureScene(3, in: &sc)
            sc.euclideousEmitterCCs = slots(turn: 1) { c, i in c.on = i % 3 != 0 }; sc.euclideousLines = O.lanes(drum: d) { l, i in l.rate = .r1_8; l.riffOutMask = 0b0010; l.notesOutMask = 0b0010 }; fourfoldCaptureScene(9, in: &sc)
            fourfoldLoadScene(0, in: &sc); out.append(("\(k)-scenes", sc))
        }
        return out
    }()
    static func swing(_ name: String) -> Int? { name.hasSuffix("-swing") ? 68 : nil }
    static func phases(_ name: String, _ d: PluginState) -> [(PluginState, Double)] {
        guard name.hasSuffix("-scenes") else { return [(d, beats)] }
        var a = d, b = d, c = d
        fourfoldLoadScene(3, in: &a); b = a; fourfoldLoadScene(9, in: &b); c = b; fourfoldLoadScene(0, in: &c)
        return [(d, 5), (a, 14.5), (b, 23.25), (c, beats)]
    }
    private static func keepsEvents(_ name: String) -> Bool { ["mel-plain-0", "drum-plain-0", "mel-rests-skip", "drum-rests-skip", "mel-gap-both", "drum-layer", "drum-nudge-late", "mel-scenes", "drum-mute-out-b"].contains(name) }
    private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = [.sortedKeys]; return e }()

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
        for (n, d) in Self.fixtures where had["\(n) 256"] == nil {
            let json = try Self.encoder.encode(d), opened = try XCTUnwrap(PresetStore.decode(json), n)
            for f in Self.buffers {
                let e = Self.render(Self.phases(n, d), frames: f, swing: Self.swing(n)); lines.append("\(n) \(f) \(Self.line(e))")
                if f == 256, Self.keepsEvents(n) { try e.text.write(to: Self.dir.appendingPathComponent("\(n).events"), atomically: true, encoding: .utf8) }
                lines.append("\(n)~opened \(f) \(Self.line(Self.render(Self.phases(n, opened), frames: f, swing: Self.swing(n))))")
            }
            lines.append("\(n)~saved 0 \(Self.line(try Self.encoder.encode(opened)))")
            try json.write(to: Self.dir.appendingPathComponent("\(n).json"))
        }
        try (lines.sorted().joined(separator: "\n") + "\n").write(to: Self.dir.appendingPathComponent("pins.txt"), atomically: true, encoding: .utf8)
    }

    private func check(_ pins: [String: String], _ name: String, _ how: String, events: String? = nil, _ make: (UInt32) -> G.Rec) {
        for f in Self.buffers {
            guard let want = pins["\(name) \(f)"] else { XCTFail("no pin for \(name) at \(f)"); continue }
            let e = make(f)
            XCTAssertEqual(Self.line(e), want, "\(name) (\(how)) at \(f) frames changed: a saved session sends something else")
            if f == 256, let events, let old = try? String(contentsOf: Self.dir.appendingPathComponent("\(events).events"), encoding: .utf8), old != e.text {
                let x = old.split(separator: "\n"), y = e.text.split(separator: "\n"), i = zip(x, y).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(x.count, y.count)
                XCTFail("\(name): first difference at event \(i): was \(i < x.count ? x[i] : "-"), is \(i < y.count ? y[i] : "-")")
            }
        }
    }

    /// The documents built in code today.
    func testFixturesPlayAsPinned() {
        let pins = Self.pins()
        XCTAssertEqual(pins.keys.filter { !$0.contains("~") && $0.hasSuffix(" 256") }.count, Self.fixtures.count, "a pin for every fixture, and no more")
        for (n, d) in Self.fixtures { check(pins, n, "built", events: n) { Self.render(Self.phases(n, d), frames: $0, swing: Self.swing(n)) } }
    }
    /// The JSON main wrote, opened by this build: it plays what main played, and saving it writes back, byte for byte, what main wrote back (so neither new field is written).
    func testSavedJSONPlaysAndSavesAsPinned() throws {
        let pins = Self.pins()
        for (n, _) in Self.fixtures {
            let data = try Data(contentsOf: Self.dir.appendingPathComponent("\(n).json"))
            let d = try XCTUnwrap(PresetStore.decode(data), n)
            check(pins, n + "~opened", "opened") { Self.render(Self.phases(n, d), frames: $0, swing: Self.swing(n)) }
            let saved = try Self.encoder.encode(d)
            XCTAssertEqual(Self.line(saved), pins["\(n)~saved 0"], "\(n): opening and saving it writes a different value")
            XCTAssertEqual(try Self.encoder.encode(try XCTUnwrap(PresetStore.decode(saved), n)), saved, "\(n): opened and saved twice")
            let text = String(decoding: saved, as: UTF8.self)
            XCTAssertFalse(text.contains("\"part\"") || text.contains("\"walkValue\""), "\(n): an old document was saved with a new field")
        }
    }

    /// The fixtures are worth pinning only if they sound, their slots send, and what they name changes the stream.
    func testFixturesAreNotVacuous() {
        var hashes: [String: UInt64] = [:]
        for (n, d) in Self.fixtures {
            let e = Self.render(Self.phases(n, d), frames: 256, swing: Self.swing(n)); hashes[n] = e.hash
            let ccs = e.ev.filter { $0.a & 0xF0 == 0xB0 && $0.b < 120 }.count
            if n.hasSuffix("mute-all") { XCTAssertEqual(e.noteOns, 0, n) } else { XCTAssertGreaterThan(e.noteOns, 40, n) }
            XCTAssertGreaterThan(ccs, n.hasSuffix("mute-all") ? 0 : 200, "\(n): the slots send too little to pin anything")
        }
        // By design the same as another: a WHEN of nothing reads as both; with every output muted only the slots' LOWs are sent, the same in both modes; ON REST means nothing to a DRUM lane.
        let own = hashes.filter { n, _ in !["mel-gap-gap-only", "drum-mute-all", "drum-rests-tie", "drum-rests-repeat"].contains(n) }
        XCTAssertEqual(Set(own.values).count, own.count, "two fixtures play the same: \(Dictionary(grouping: own.keys, by: { own[$0]! }).values.filter { $0.count > 1 })")
        XCTAssertEqual(hashes["mel-gap-gap-only"], hashes["mel-gap-both"]); XCTAssertEqual(hashes["drum-mute-all"], hashes["mel-mute-all"]); XCTAssertEqual(hashes["drum-rests-tie"], hashes["drum-rests-skip"])
    }
}
