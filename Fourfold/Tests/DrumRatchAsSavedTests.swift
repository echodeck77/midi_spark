//  DrumRatchAsSavedTests.swift — DRUM RATCH ON THE LANES (Docs/ferry-drum-ratch-lanes.md) §7 test 1: NOTHING SAVED CHANGES.
//  The golden harness plays the default document, every factory preset and the hardening documents; `OutGridAsSavedTests` and `GateModesAsSavedTests` pin routing, mutes, scenes, presets and gates.
//  These pins add what this ferry could disturb: DRUM sessions with each emitter ratchet on, over one output and over four, with fills, LAND, ALT, swapped, layered, delayed, MISSES and PASSES kit hits,
//  CHANCE, OFF, each gate mode, every SPREAD, BEND, VEL, PER HIT, random counts and RESTART, and scenes that carry ratchets loaded while playing. Each at buffers of 64, 256 and 1024.
//  The pins (Scripts/fourfold-harness/as-saved-ratch/) were captured on UNMODIFIED main (c06ea1ab) before any engine edit:
//    pins.txt        one line per fixture and buffer: name, frames, event count, FNV-1a hash of every MIDI message; `<name>~saved 0` is the size and hash of the JSON main writes after opening it
//    <name>.json     the document exactly as main's encoder wrote it
//    <name>.events   the event list at 256 frames, kept for a few fixtures so a difference can be read
//  Each size is held to what main played at that size; sizes are not compared with each other here (see `OutGridAsSavedTests`).
//  NO PIN MAY EVER BE EDITED TO MAKE THIS PASS. Capture refuses to overwrite: it writes only what is missing, and only under TEST_RUNNER_FF_PIN_AS_SAVED=1.

import XCTest

final class DrumRatchAsSavedTests: XCTestCase {
    private typealias G = GateModesAsSavedTests
    private typealias O = OutGridAsSavedTests
    private static let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Scripts/fourfold-harness/as-saved-ratch")
    private static let buffers: [UInt32] = [64, 256, 1024]
    private static let beats = 32.0

    // MARK: rendering

    /// Plays each document to its `until` beat, then stops, with eight notes held.
    static func render(_ phases: [(PluginState, Double)], frames: UInt32) -> GateModesAsSavedTests.Rec {
        let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag(); let sr = 48_000.0, tempo = 120.0
        for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
        var ts = 0.0, last = O.box(phases[0].0)
        func now() -> Double { ts * tempo / 60 / sr }
        for (doc, until) in phases {
            last = O.box(doc)
            while now() < until {
                router.process(box: last, pool: np, playing: true, beatPos: now(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
                ts += Double(frames)
            }
        }
        router.process(box: last, pool: np, playing: false, beatPos: now(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }

    // MARK: fixtures

    /// One emitter ratchet on, striking two hits in three.
    private static func emitter(_ x: Int, _ edit: (inout EmitterRatchet) -> Void = { _ in }) -> EmitterRatchetSet {
        var e = EmitterRatchetSet(); var r = EmitterRatchet(on: true, steps: 3, hits: 2, offset: 0, chance: 100, strikes: 3)
        edit(&r); e[x] = r.normalized(); return e
    }
    /// A DRUM session with emitter `x` on. `one`: every part leaves on output `x` alone, as a new DRUM session's lanes share one output; otherwise the four outputs are all in use.
    private static func doc(_ x: Int, one: Bool, ratchet: @escaping (inout EmitterRatchet) -> Void = { _ in }, _ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in },
                            state: (inout PluginState) -> Void = { _ in }) -> PluginState {
        O.doc(drum: true, { l, i in
            if one { l.riffOutMask = UInt8(1) << UInt8(x); l.notesOutMask = UInt8(1) << UInt8(x) }
            lane(&l, i)
        }) { $0.euclideousEmitterRatchets = emitter(x, ratchet); state(&$0) }
    }
    private static func fill(_ l: inout EuclidLine, _ i: Int) { l.fillOn = true; l.fillBars = (0..<8).map { $0 % 2 == 1 }; l.fillSpeed = UInt8(1 + i); l.fillLength = 1 }
    private static let hitCounts: UInt32 = 0b11_10_01_00_11_10_01_00_00_01_10_11_00_01_10_11

    static let fixtures: [(String, PluginState)] = {
        var out: [(String, PluginState)] = []
        for x in 0..<4 {
            for one in [true, false] {
                let k = "e\(x)-\(one ? "one" : "four")"
                func add(_ name: String, ratchet: @escaping (inout EmitterRatchet) -> Void = { _ in }, _ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, state: (inout PluginState) -> Void = { _ in }) {
                    out.append(("\(k)-\(name)", doc(x, one: one, ratchet: ratchet, lane, state: state)))
                }
                add("plain")
                add("fill", { l, i in fill(&l, i) })
                add("fill-land", { l, i in fill(&l, i); l.fillLand = true; l.fillRoll = UInt8(i) })
                add("alt", { l, i in
                    l.altUnit = .hit; l.altMainCount = 2; l.altAltCount = 1
                    l.altRiff = EuclideousAltPart(outOn: true, out: [0b1000, 0b0001, 0, 0b0110][i], velOn: true, vel: 70, gateOn: true, gate: 40); l.altNotes = EuclideousAltPart(outOn: true, out: [0b0001, 0, 0b0100, 0b1111][i])
                })
                add("swap", { l, i in l.swapOn = true; l.swapMode = .swap; l.swapOf = UInt8(3 + i); l.swapHits = 2 })
                add("layer", { l, i in l.swapOn = true; l.swapMode = .layer; l.swapOf = UInt8(3 + i); l.swapHits = 1 })
                add("delay", { l, i in l.swapOn = true; l.swapMode = [.swap, .layer][i % 2]; l.swapOf = 4; l.swapHits = 2; l.swapDelay = UInt8(1 + i) })
                add("misses", { l, i in l.swapOn = true; l.swapMode = .layer; l.swapCount = .misses; l.swapOf = 3; l.swapHits = 1; l.swapMissInner = i % 2 == 0; l.swapMissOuter = i % 2 == 1 })
                add("passes", { l, i in l.swapOn = true; l.swapMode = [.swap, .layer][i % 2]; l.swapCount = .passes; l.swapOf = 2; l.swapHits = 1; l.swapPassFirst = i < 2; l.swapPassLast = i >= 2 })
                add("chance", ratchet: { $0.chance = 50 }, { l, i in l.swapOn = true; l.swapMode = .layer; l.drumChance = [50, 75, 100, 25][i]; l.secondChance = [100, 50, 25, 75][i] })
                add("off", { l, i in l.swapOn = true; l.swapMode = .layer; if i % 2 == 0 { l.drumVelOff = true } else { l.kitVelOff = true } })
                // OFF as the engine has it: an ABS or REL part whose SHORT is OFF, on the gate grid's level-1 steps ("off" above sets the velocity OFF alone, which is inert without a row at MIN: it plays as "plain")
                add("gate-off", { l, i in l.swapOn = true; l.swapMode = .layer; l.drumGateMode = i % 2 == 0 ? .abs : .rel; l.drumGateShortMs = 0; l.drumGateLongMs = 200; l.drumGateShortPct = 0; l.drumGateLongPct = 100
                                          l.kitGateMode = i % 2 == 0 ? .rel : .abs; l.kitGateShortMs = 0; l.kitGateLongMs = 120; l.kitGateShortPct = 0; l.kitGateLongPct = 200 },
                    state: { $0.gateGrid = [1, 4, 2, 3, 4, 1, 4, 2] })
                add("gate-abs", { l, i in l.swapOn = true; l.swapMode = .layer; l.drumGateMode = .abs; l.drumGateShortMs = 20 + 30 * i; l.drumGateLongMs = 400; l.kitGateMode = .abs; l.kitGateShortMs = 60; l.kitGateLongMs = 60 })
                add("gate-rel", { l, i in l.swapOn = true; l.swapMode = .layer; l.drumGateMode = .rel; l.drumGateShortPct = 25 + 25 * i; l.drumGateLongPct = 150; l.kitGateMode = .rel; l.kitGateShortPct = 50; l.kitGateLongPct = 300 })
                add("gate-saved", { l, i in l.drumGateShort = .s32; l.drumGateLong = [.s8, .next, .s4, .s16][i]; l.kitGateShort = .s16; l.kitGateLong = .next; l.drumGateEvery = .hit; l.kitGateEvery = .hit; l.drumRiffEvery = .hit; l.kitRiffEvery = .hit },
                    state: { $0.gateGrid = [1, 4, 2, 3, 4, 1, 4, 2]; $0.velocityGrid = [1, 4, 2, 3, 4, 1, 4, 2] })
                for len in EmitterStrikeLength.allCases { add("len-\(len == .half ? "half" : len.rawValue.lowercased())", ratchet: { $0.length = len }) }
                add("bend-rush", ratchet: { $0.length = .two; $0.bend = 60; $0.vel = .fade; $0.depth = 80 })
                add("bend-drag", ratchet: { $0.length = .auto; $0.bend = -40; $0.vel = .swell; $0.depth = 30 })
                add("per-hit", ratchet: { $0.steps = 8; $0.hits = 5; $0.offset = 1; $0.perHit = true; $0.hitCountBits = hitCounts })
                add("counts", ratchet: { $0.countsBits = 0b101; $0.chance = 75 })
                add("restart", ratchet: { $0.steps = 7; $0.hits = 3; $0.restartBars = 1; $0.strikes = 4 })
                add("custom", ratchet: { $0.steps = 6; $0.customMask = 0b100101; $0.strikes = 2 })
                add("resets", { l, i in l.restartRhythmBars = [UInt8(1 + i)]; l.restartMelodyPasses = [2]; l.steps = 7; l.pulses = 4; l.swapOn = true; l.swapMode = .layer })
                add("solo-mute", { l, i in if i == 1 { l.riffOn = false }; if i == 2 { l.notesOn = false }; l.muteCells16 = [0xF0F0, nil, 0x3333, nil][i]; l.muteUnit = [0, nil, 1, nil][i] }, state: { $0.euclideousPartSoloMask = 0b0011_0111 })
                add("minnote", ratchet: { $0.strikes = 4; $0.length = .half }, state: { $0.minNoteMs = 50 })
            }
        }
        // all four emitters on at once, each its own pattern, with everything a lane can do to a hit
        var all = EmitterRatchetSet()
        all[0] = EmitterRatchet(on: true, steps: 2, hits: 1, offset: 0, chance: 100, strikes: 3); all[1] = EmitterRatchet(on: true, steps: 3, hits: 2, offset: 1, chance: 100, strikes: 4)
        var c = EmitterRatchet(on: true, steps: 5, hits: 3, offset: 0, chance: 50, strikes: 2); c.length = .auto; c.vel = .fade; c.depth = 40; all[2] = c
        var d = EmitterRatchet(on: true, steps: 8, hits: 5, offset: 2, chance: 100, strikes: 3); d.perHit = true; d.hitCountBits = hitCounts; d.length = .three; all[3] = d
        func four(_ name: String, _ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, state: @escaping (inout PluginState) -> Void = { _ in }) {
            out.append(("all-\(name)", O.doc(drum: true, lane) { $0.euclideousEmitterRatchets = all; state(&$0) }))
        }
        four("plain"); four("fill", { l, i in fill(&l, i); l.fillLand = i % 2 == 0 })
        four("layer-delay", { l, i in l.swapOn = true; l.swapMode = .layer; l.swapOf = 3; l.swapHits = 2; l.swapDelay = UInt8(i) })
        four("shared", { l, i in l.riffOutMask = [0b0001, 0b0001, 0b0011, 0b1111][i]; l.notesOutMask = [0b0001, 0b0010, 0b0011, 0b1111][i]; l.swapOn = true; l.swapMode = .layer })
        four("muted-out", state: { $0.euclideousOutputMutes = O.cells([0, 1, 0, 2], [0xFFFF, 0, 0xF0F0, 0x5A5A]) })
        // scenes that carry ratchets, loaded while playing
        var sc = O.doc(drum: true); fourfoldCaptureScene(0, in: &sc)
        sc.euclideousEmitterRatchets = all; sc.euclideousLines = O.lanes(drum: true) { l, i in l.pulses = [3, 5, 4, 7][i]; l.swapOn = true; l.swapMode = .layer }; fourfoldCaptureScene(3, in: &sc)
        sc.euclideousEmitterRatchets = emitter(1) { $0.length = .four; $0.strikes = 4 }; sc.euclideousLines = O.lanes(drum: true) { l, i in l.rate = .r1_8; l.riffOutMask = 0b0010; l.notesOutMask = 0b0010 }; fourfoldCaptureScene(9, in: &sc)
        fourfoldLoadScene(0, in: &sc); out.append(("scenes", sc))
        // a MELODIC session with emitters on: MELODIC keeps ratchet on the outputs
        out.append(("melodic-all", O.doc(drum: false) { $0.euclideousEmitterRatchets = all }))
        return out
    }()
    private static func phases(_ name: String, _ d: PluginState) -> [(PluginState, Double)] {
        guard name == "scenes" else { return [(d, beats)] }
        var a = d, b = d, c = d
        fourfoldLoadScene(3, in: &a); b = a; fourfoldLoadScene(9, in: &b); c = b; fourfoldLoadScene(0, in: &c)
        return [(d, 5), (a, 14.5), (b, 23.25), (c, beats)]
    }
    private static func keepsEvents(_ name: String) -> Bool { ["e0-one-plain", "e2-four-layer", "e1-one-len-4", "all-shared", "scenes"].contains(name) }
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
                let e = Self.render(Self.phases(n, d), frames: f); lines.append("\(n) \(f) \(Self.line(e))")
                if f == 256, Self.keepsEvents(n) { try e.text.write(to: Self.dir.appendingPathComponent("\(n).events"), atomically: true, encoding: .utf8) }
                lines.append("\(n)~opened \(f) \(Self.line(Self.render(Self.phases(n, opened), frames: f)))")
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
            XCTAssertEqual(Self.line(e), want, "\(name) (\(how)) at \(f) frames changed: a saved session sounds different")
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
        for (n, d) in Self.fixtures { check(pins, n, "built", events: n) { Self.render(Self.phases(n, d), frames: $0) } }
    }
    /// The JSON main wrote, opened by this build: it plays what main played, and saving it writes back, byte for byte, what main wrote back (so no lane ratchet is written).
    func testSavedJSONPlaysAndSavesAsPinned() throws {
        let pins = Self.pins()
        for (n, _) in Self.fixtures {
            let d = try XCTUnwrap(PresetStore.decode(Data(contentsOf: Self.dir.appendingPathComponent("\(n).json"))), n)
            check(pins, n + "~opened", "opened") { Self.render(Self.phases(n, d), frames: $0) }
            let saved = try Self.encoder.encode(d)
            XCTAssertEqual(Self.line(saved), pins["\(n)~saved 0"], "\(n): opening and saving it writes a different value")
            XCTAssertEqual(try Self.encoder.encode(try XCTUnwrap(PresetStore.decode(saved), n)), saved, "\(n): opened and saved twice")
        }
    }

    /// The fixtures are worth pinning only if they sound, their ratchets strike, and what they name changes the stream.
    func testFixturesAreNotVacuous() {
        var hashes: [String: UInt64] = [:]
        for (n, d) in Self.fixtures {
            let e = Self.render(Self.phases(n, d), frames: 256); hashes[n] = e.hash
            XCTAssertGreaterThan(e.noteOns, 40, n)
            guard n != "scenes" else { continue }
            var plain = d; plain.euclideousEmitterRatchets = nil
            XCTAssertGreaterThan(e.noteOns, Self.render([(plain, Self.beats)], frames: 256).noteOns, "\(n): the ratchet adds no strike")
        }
        // By design the same as another: LENGTH 1 is the default ("plain"), AUTO resolves to a length that has its own fixture, and "off" is inert (see "gate-off").
        let own = hashes.filter { n, _ in !["-len-1", "-len-auto", "-off"].contains { n.hasSuffix($0) } }
        XCTAssertEqual(Set(own.values).count, own.count, "two fixtures play the same: \(Dictionary(grouping: own.keys, by: { own[$0]! }).values.filter { $0.count > 1 })")
        for x in 0..<4 { for k in ["one", "four"] { XCTAssertEqual(hashes["e\(x)-\(k)-off"], hashes["e\(x)-\(k)-plain"]); XCTAssertNotEqual(hashes["e\(x)-\(k)-gate-off"], hashes["e\(x)-\(k)-layer"]) } }
    }
}
