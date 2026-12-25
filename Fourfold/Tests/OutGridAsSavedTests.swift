//  OutGridAsSavedTests.swift — OUT GRID (Docs/ferry-out-grid.md) §9 test 1: NOTHING SAVED CHANGES.
//  The golden harness already plays the default document, every factory preset and the hardening documents. These pins add what it lacks: painted mutes at each unit, muted
//  outputs, empty masks, latched solos, stored drum pad values and scenes loaded while playing, each at buffers of 64, 256 and 1024, and what saving an opened document writes.
//  The pins (Scripts/fourfold-harness/as-saved-out/) were captured on UNMODIFIED main (3755a3c7) before any engine edit:
//    pins.txt        one line per fixture and buffer: name, frames, event count, FNV-1a hash of every MIDI message; `<name>~saved 0` is the size and hash of the JSON main writes after opening it
//    <name>.json     the document exactly as main's encoder wrote it (the "saved session / user preset")
//    <name>.events   the event list at 256 frames, so a difference can be read and not only detected (kept for ten of the fixtures)
//  Each size is held to what main played at that size. Main itself doesn't play every one of these alike at every size (the same-note guard ends a note a buffer and a half before the next one; RATCH's counts, a FEEL that
//  pushes hits early and a cell read a hair before its line can also follow the buffer), so the sizes are not compared with each other here: `RenderInvariantTests` §3.5 does that where the engine promises it.
//  NO PIN MAY EVER BE EDITED TO MAKE THIS PASS. Capture refuses to overwrite: it writes only what is missing, and only under TEST_RUNNER_FF_PIN_AS_SAVED=1.

import XCTest

final class OutGridAsSavedTests: XCTestCase {
    private typealias G = GateModesAsSavedTests
    private static let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Scripts/fourfold-harness/as-saved-out")
    private static let buffers: [UInt32] = [64, 256, 1024]
    private static let beats = 32.0

    // MARK: rendering

    /// The snapshot as the audio unit publishes it (`FourfoldAudioUnit.chainInput`): the whole chain, both solo masks included.
    static func box(_ s: PluginState, swing: Int? = nil) -> SnapshotBox {
        var st = s
        if !st.machines.contains(where: { $0.machineID == FourfoldCompose.machineID }) { st.machines.append(Machine(machineID: FourfoldCompose.machineID, type: .euclid)) }
        st.scenes = [FourfoldCompose.scene(FourfoldCompose.Input(lines: st.euclideousLinesResolved, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                                                 soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0, partSoloMask: st.euclideousPartSoloMaskResolved))]
        if let swing { st.scenes[0].swing = swing }
        return SnapshotBuilder.build(from: st)
    }
    /// Plays each document to its `until` beat, then stops, with eight notes held.
    private static func render(_ phases: [(PluginState, Double)], frames: UInt32) -> G.Rec {
        let router = Router(), np = NotePool(), e = G.Rec(); var diag = KernelDiag(); let sr = 48_000.0, tempo = 120.0
        for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
        var ts = 0.0, last = box(phases[0].0)
        func now() -> Double { ts * tempo / 60 / sr }
        for (doc, until) in phases {
            last = box(doc)
            while now() < until {
                router.process(box: last, pool: np, playing: true, beatPos: now(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
                ts += Double(frames)
            }
        }
        router.process(box: last, pool: np, playing: false, beatPos: now(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }

    // MARK: fixtures

    /// Four lanes with every output in use and one part on two outputs; lane 4's first part is on its default output (nil).
    static func lanes(drum: Bool, _ edit: (inout EuclidLine, Int) -> Void = { _, _ in }) -> [EuclidLine] {
        (0..<4).map { i in
            var l = drum ? G.drum() : G.melodic()
            l.pulses = [5, 3, 7, 4][i]; l.steps = [8, 8, 16, 16][i]; l.rate = [ArpRate.r1_16, .r1_8, .r1_16, .r1_16][i]
            l.riffOutMask = [0b0001, 0b0010, 0b1100, nil][i]; l.notesOutMask = [0b0010, 0b0100, 0b1000, 0b0001][i]
            if drum { l.drumNote = [36, 38, 42, 46][i]; l.swapHits = 2 } else { l.notesRing = i == 1 ? true : nil; l.octave = [0, 1, 0, -1][i] }
            edit(&l, i); return l
        }
    }
    static func doc(drum: Bool, _ lane: (inout EuclidLine, Int) -> Void = { _, _ in }, _ edit: (inout PluginState) -> Void = { _ in }) -> PluginState {
        var s = PluginState.makeInit()
        s.euclideousLines = lanes(drum: drum, lane); s.euclideousNoteSource = .midi
        edit(&s); return s
    }
    private static let pattern: [UInt16] = [0b0110_1101_1011_0110, 0b1001_0010_0100_1001, 0xFFFF, 0b1111_0000_1111_0000]     // bit i = cell i sounds; B is A's opposite, so something always plays
    static func cells(_ units: [UInt8], _ list: [UInt16] = OutGridAsSavedTests.pattern) -> EuclideousOutputMutes {
        EuclideousOutputMutes((0..<4).map { EuclideousOutputMute(cells16: list[$0], passes: 1, muteUnit: units[$0]) })
    }
    private static func ratch() -> EmitterRatchetSet {
        var e = EmitterRatchetSet(); e[0] = EmitterRatchet(on: true, steps: 2, hits: 1, offset: 0, chance: 100, strikes: 3); e[1] = EmitterRatchet(on: true, steps: 3, hits: 2, offset: 0, chance: 100, strikes: 4); return e
    }
    /// Three scenes that differ in routing, mutes, rhythm and (on drums) pad values, and a stored sequence saved while it ran; the document is back on the first.
    static func scenes(drum: Bool) -> PluginState {
        var d = doc(drum: drum); fourfoldCaptureScene(0, in: &d)
        d.euclideousLines = lanes(drum: drum) { l, i in l.pulses = [3, 5, 4, 7][i]; l.riffOutMask = [0b1000, 0b0001, 0, 0b0110][i]; if drum { l.drumPadXParam = .repeatDiv; l.drumPadXValue = 2; l.drumPadYParam = .variation; l.drumPadYValue = 4 } }
        d.euclideousOutputMutes = cells([1, 1, 2, 0]); fourfoldCaptureScene(5, in: &d)
        d.euclideousLines = lanes(drum: drum) { l, i in l.rate = .r1_8; l.notesOutMask = [0b1111, nil, 0b0001, 0][i]; if drum { l.drumPadXValue = 3; l.drumPadYValue = 6 } }
        d.euclideousOutputMutes = cells([0, 0, 0, 0], [0xFFFF, 0, 0xFFFF, 0xFFFF]); d.euclideousEmitterRatchets = ratch(); fourfoldCaptureScene(15, in: &d)
        var boxes = FourfoldSeqBoxes(), play = FourfoldSeqPlay(); play.setPlays(0, false); play.setMask(3, 0b1010)
        boxes[0] = FourfoldSeqBox(scene: 0, bars: 2, next: nil); boxes[1] = FourfoldSeqBox(scene: 5, bars: 8, next: 0, play: play, from: FourfoldSeqFrom(lane: 2, slot: 15))
        d.fourfoldSeqBoxes = boxes; d.fourfoldSeqOn = true
        fourfoldLoadScene(0, in: &d); return d
    }
    private static func scenePhases(_ d: PluginState) -> [(PluginState, Double)] {
        var a = d, b = d, c = d
        fourfoldLoadScene(5, in: &a); b = a; fourfoldLoadScene(15, in: &b); c = b; fourfoldLoadScene(0, in: &c)
        return [(d, 6), (a, 15), (b, 24), (c, beats)]
    }

    static let fixtures: [(String, PluginState)] = {
        var out: [(String, PluginState)] = []
        for (k, d) in [("mel", false), ("drum", true)] {
            func add(_ name: String, _ lane: @escaping (inout EuclidLine, Int) -> Void = { _, _ in }, state: (inout PluginState) -> Void = { _ in }) { out.append(("\(k)-\(name)", doc(drum: d, lane, state))) }
            add("plain")
            for u in 0..<4 { add("cells-u\(u)", state: { $0.euclideousOutputMutes = cells([UInt8](repeating: UInt8(u), count: 4)) }) }
            add("cells-units", state: { $0.euclideousOutputMutes = cells([0, 1, 2, 3], [0xF0F0, 0x5A5A, 0x0FF0, 0b1010]) })
            add("cells-ratch", state: { $0.euclideousOutputMutes = cells([0, 1, 0, 1]); $0.euclideousEmitterRatchets = ratch() })
            add("muted-b", state: { $0.euclideousOutputMutes = cells([0, 0, 0, 0], [0xFFFF, 0, 0xFFFF, 0xFFFF]) })
            add("muted-all", state: { $0.euclideousOutputMutes = cells([0, 1, 2, 3], [0, 0, 0, 0]) })
            add("empty-first", { l, i in if i < 2 { l.riffOutMask = 0 } }); add("empty-second", { l, i in if i > 1 { l.notesOutMask = 0 } })
            add("empty-all", { l, _ in l.riffOutMask = 0; l.notesOutMask = 0 })
            add("solo-part", state: { $0.euclideousPartSoloMask = 0b0000_0010 }); add("solo-three", state: { $0.euclideousPartSoloMask = 0b1001_0100 }); add("solo-lane", state: { $0.euclideousSoloMask = 0b0100 })
            add("alt-out", { l, i in
                l.altUnit = .hit; l.altMainCount = 2; l.altAltCount = 1
                l.altRiff = EuclideousAltPart(outOn: true, out: [0b1000, 0b0001, 0, 0b0110][i], velOn: true, vel: 70); l.altNotes = EuclideousAltPart(outOn: true, out: [0b0001, 0, 0b0100, 0b1111][i])
            })
            add("flags-off", { l, i in if i == 0 || i == 2 { l.riffOn = false }; if i == 1 || i == 2 { l.notesOn = false }; if i == 3 { l.enabled = false } })
            add("master-first-off", state: { $0.riffMaster = false; $0.drumMaster = false }); add("master-second-off", state: { $0.stackMaster = false; $0.swapMaster = false })
            add("fill", { l, i in l.fillOn = true; l.fillBars = [Bool](repeating: true, count: 8); l.fillSpeed = UInt8(1 + i); l.fillLength = 1 }, state: { $0.euclideousOutputMutes = cells([0, 0, 0, 0]) })
            add("lane-mute", { l, i in l.muteCells16 = [0xF0F0, 0x3333, nil, 0x00FF][i]; l.muteUnit = [0, 1, 2, nil][i] })
            out.append(("\(k)-scenes", scenes(drum: d)))
        }
        // §6.3: the drum grid's stored values keep sounding with its tab gone — every step of every parameter it can hold
        for i in 0..<7 {
            for (n, x, xv, y, yv) in [("rate-int", DrumPadX.rate, min(i, 4), DrumPadY.intensity, i), ("repeat-var", .repeatDiv, min(i, 3), .variation, i), ("feel-int", .feel, i, .intensity, 6 - i)] {
                out.append(("pad-\(n)-\(i)", doc(drum: true, { l, lane in l.drumPadXParam = x; l.drumPadXValue = lane == 3 ? nil : xv; l.drumPadYParam = y; l.drumPadYValue = lane == 2 ? nil : yv })))
            }
        }
        out.append(("pad-latch", doc(drum: true, { l, i in l.drumPadXValue = i; l.drumPadYValue = 6 - i }) { $0.drumPadLatch = true; $0.drumPadLock = true }))
        // seeded: routing, mutes, solos, flags, ratchets, ALT, fills and pads together
        var g = GateModesAsSavedTests.SplitMix(0x0E17_6D1D)
        func pick<T>(_ a: [T]) -> T { a[Int(g.next() % UInt64(a.count))] }
        func odds(_ n: UInt64) -> Bool { g.next() % n == 0 }
        for i in 0..<24 {
            let drum = i % 2 == 1
            let ls = lanes(drum: drum) { l, _ in
                l.steps = 4 + Int(g.next() % 13); l.pulses = 1 + Int(g.next() % UInt64(l.steps)); l.rate = pick([.r1_16, .r1_8, .r1_32, .r1_8t])
                l.riffOutMask = pick([nil, 0, 1, 2, 4, 8, 3, 5, 10, 15]); l.notesOutMask = pick([nil, 0, 1, 2, 4, 8, 6, 9, 12, 15])
                if odds(5) { l.riffOn = false }; if odds(5) { l.notesOn = false }; if odds(8) { l.enabled = false }
                if odds(3) { l.altUnit = .hit; l.altMainCount = UInt8(1 + g.next() % 3); l.altAltCount = 1; l.altRiff = EuclideousAltPart(outOn: true, out: UInt8(g.next() % 16)); l.altNotes = EuclideousAltPart(outOn: true, out: UInt8(g.next() % 16)) }
                if odds(4) { l.fillOn = true; l.fillBars = [Bool](repeating: true, count: 8); l.fillSpeed = UInt8(g.next() % 5); l.fillLength = 1 }
                if drum && odds(2) { l.drumPadXParam = pick(DrumPadX.allCases); l.drumPadXValue = Int(g.next() % 4); l.drumPadYParam = pick(DrumPadY.allCases); l.drumPadYValue = Int(g.next() % 7) }
                if !drum && odds(3) { l.notesRing = true }
            }
            var s = doc(drum: drum); s.euclideousLines = ls
            if !odds(3) { s.euclideousOutputMutes = cells((0..<4).map { _ in UInt8(g.next() % 4) }, (0..<4).map { _ in pick([0xFFFF, 0, UInt16(truncatingIfNeeded: g.next()), UInt16(truncatingIfNeeded: g.next())]) }) }
            if odds(3) { s.euclideousPartSoloMask = UInt8(truncatingIfNeeded: g.next()) }
            if odds(3) { s.euclideousEmitterRatchets = ratch() }
            out.append(("seeded-\(i < 10 ? "0" : "")\(i)", s))
        }
        return out
    }()
    private static func phases(_ name: String, _ d: PluginState) -> [(PluginState, Double)] { name.hasSuffix("-scenes") ? scenePhases(d) : [(d, beats)] }
    private static func keepsEvents(_ name: String) -> Bool { ["cells-u0", "cells-units", "muted-b", "alt-out", "scenes"].contains { name.hasSuffix($0) } }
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
    private static func presetName(_ i: Int) -> String { "preset-\(i < 10 ? "0" : "")\(i)" }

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
        for (i, p) in EuclideousPresets.all.enumerated() where had["\(Self.presetName(i)) 256"] == nil {
            let d = p.make(), opened = try XCTUnwrap(PresetStore.decode(try Self.encoder.encode(d)), p.name)
            for f in Self.buffers { lines.append("\(Self.presetName(i)) \(f) \(Self.line(Self.render([(opened, Self.beats)], frames: f)))") }
            lines.append("\(Self.presetName(i))~saved 0 \(Self.line(try Self.encoder.encode(opened)))")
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
        for (n, d) in Self.fixtures { check(pins, n, "built", events: n) { Self.render(Self.phases(n, d), frames: $0) } }
    }
    /// The JSON main wrote, opened by this build: it plays what main played, and saving it writes back, value for value, what main wrote back.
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
    /// Every factory preset, opened from its saved form.
    func testFactoryPresetsPlayAndSaveAsPinned() throws {
        let pins = Self.pins()
        XCTAssertEqual(pins.keys.filter { $0.hasPrefix("preset-") && $0.hasSuffix(" 256") }.count, EuclideousPresets.all.count)
        for (i, p) in EuclideousPresets.all.enumerated() {
            let d = try XCTUnwrap(PresetStore.decode(try Self.encoder.encode(p.make())), p.name)
            check(pins, Self.presetName(i), p.name) { Self.render([(d, Self.beats)], frames: $0) }
            XCTAssertEqual(Self.line(try Self.encoder.encode(d)), pins["\(Self.presetName(i))~saved 0"], "\(p.name): saving it writes a different value")
        }
    }

    /// The fixtures are worth pinning only if they sound (or are silent on purpose) and what they name changes the stream.
    func testFixturesAreNotVacuous() throws {
        let silent: Set<String> = ["muted-all", "empty-all"]
        var hashes: [String: UInt64] = [:]
        for (n, d) in Self.fixtures { let e = Self.render(Self.phases(n, d), frames: 256); hashes[n] = e.hash
            if n.hasPrefix("seeded") { continue }
            if silent.contains(where: { n.hasSuffix($0) }) { XCTAssertEqual(e.noteOns, 0, n) } else { XCTAssertGreaterThan(e.noteOns, 40, n) } }
        for k in ["mel", "drum"] {
            let mine = hashes.filter { $0.key.hasPrefix(k + "-") && !silent.contains(String($0.key.dropFirst(k.count + 1))) }
            XCTAssertEqual(Set(mine.values).count, mine.count, "\(k): two fixtures play the same: \(mine.keys.sorted())")
        }
        let pads = hashes.filter { $0.key.hasPrefix("pad-") }
        // RATE's five steps, FEEL's seven and REPEAT (on or off) are heard. INTENSITY and VARIATION are stored but have been silent since the DRUM VELOCITY tab (2026-12-08).
        XCTAssertEqual(Set(pads.values).count, 13, "the pads' values are heard")
        XCTAssertGreaterThan(Self.fixtures.filter { $0.0.hasPrefix("seeded") && Self.render([($0.1, 8)], frames: 256).noteOns > 20 }.count, 15, "most seeded documents sound")
        let d = try XCTUnwrap(Self.fixtures.first { $0.0 == "drum-scenes" }).1
        XCTAssertEqual(d.fourfoldSeqOn, true); XCTAssertEqual(d.fourfoldSeqBoxes?[1]?.bars, 8); XCTAssertEqual((0..<fourfoldSceneCount).filter { d.fourfoldScenesResolved[$0] != nil }, [0, 5, 15])
    }
}
