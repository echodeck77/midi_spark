//  GateModesAsSavedTests.swift — GATE ABS | REL AND OFF (Docs/ferry-gate-relative.md) §6 test 1: NOTHING SAVED CHANGES.
//  Every fixture here is a document with NO gate mode, rendered on the real Router at buffers of 64, 256 and 1024. The pins
//  (Scripts/fourfold-harness/as-saved/) were captured on UNMODIFIED main (275a7765) before any engine edit:
//    pins.txt        one line per fixture and buffer: name, frames, event count, FNV-1a hash of every MIDI message
//    <name>.json     the document exactly as main's encoder wrote it (the "saved session / user preset")
//    <name>~opened   the same document after main's own load normalisers ran (they convert the old INPUTS switches, so it may differ from <name>)
//    <name>.events   the event list at 256 frames, so a difference can be read and not only detected
//  NO PIN MAY EVER BE EDITED TO MAKE THIS PASS (ferry §6.1). Capture refuses to overwrite: it writes only what is missing, and only under
//  TEST_RUNNER_FF_PIN_AS_SAVED=1.

import XCTest

final class GateModesAsSavedTests: XCTestCase {
    struct Msg: Equatable { let t: Int64; let cable: UInt8; let a: UInt8; let b: UInt8; let c: UInt8 }
    final class Rec: MIDIEmitter {
        var ev: [Msg] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { ev.append(Msg(t: sampleTime, cable: cable, a: b0, b: b1, c: b2)) }
        var hash: UInt64 {
            var h: UInt64 = 0xcbf29ce484222325
            func mix(_ v: UInt64) { h = (h ^ v) &* 0x100000001b3 }
            for e in ev { mix(UInt64(bitPattern: e.t)); mix(UInt64(e.cable)); mix(UInt64(e.a)); mix(UInt64(e.b)); mix(UInt64(e.c)) }
            return h
        }
        var text: String { ev.map { "\($0.t) \($0.cable) \(String($0.a, radix: 16)) \($0.b) \($0.c)" }.joined(separator: "\n") + "\n" }
        var noteOns: Int { ev.filter { $0.a & 0xF0 == 0x90 && $0.c > 0 }.count }
    }
    private static let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Scripts/fourfold-harness/as-saved")
    private static let buffers: [UInt32] = [64, 256, 1024]
    private static let beats = 32.0

    // MARK: rendering

    /// Plays each document to its `until` beat, then stops. `held` = the notes down.
    static func render(_ phases: [(PluginState, Double)], frames: UInt32, tempo: Double = 120) -> Rec {
        let router = Router(), np = NotePool(), e = Rec(); var diag = KernelDiag(); let sr = 48_000.0
        for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
        var ts = 0.0
        func now() -> Double { ts * tempo / 60 / sr }
        var last = SnapshotBuilder.build(from: phases[0].0)
        for (doc, until) in phases {
            last = SnapshotBuilder.build(from: doc)
            while now() < until {
                router.process(box: last, pool: np, playing: true, beatPos: now(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
                ts += Double(frames)
            }
        }
        router.process(box: last, pool: np, playing: false, beatPos: now(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }

    // MARK: fixtures

    static func melodic(_ edit: (inout EuclidLine) -> Void = { _ in }) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 5, steps: 8, velocityAbsolute: 100, rate: .r1_16, useRiff: true, litNotes: 0b0001_0100, riffOn: true, sourceMode: .midi)
        l.gate = 0.6; l.notesOn = true; l.notesGate = 0.6; l.octave = 1; l.notesVelocity = 100; l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        edit(&l); return l
    }
    static func drum(_ edit: (inout EuclidLine) -> Void = { _ in }) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 5, steps: 8, octave: 0, rate: .r1_16, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.swapNote = 38; l.drumPool = [38, 40, 42, 44, 46, 48, 50, 52]; l.notesOn = true; l.gate = 0.5
        l.swapOn = true; l.swapMode = .layer; l.swapOf = 3; l.swapHits = 1; l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        edit(&l); return l
    }
    static func doc(_ lanes: [EuclidLine], ranks: [Int] = [1, 3, 5, 2, 4, 6, 8, 7], _ edit: (inout PluginState) -> Void = { _ in }) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: ranks)
        c.paramsA.euclidLines = lanes + (lanes.count..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        edit(&st); return st
    }
    private static let mixed: [UInt8] = [1, 4, 2, 3, 4, 1, 4, 2]   // every level falls on a HIT of E(5,8) (steps 0 2 3 5 6)
    private static func setStops(_ l: inout EuclidLine, _ s: EuclideousGateStop, _ g: EuclideousGateStop) {
        l.riffGateShort = s; l.riffGateLong = g; l.stackGateShort = s; l.stackGateLong = g; l.drumGateShort = s; l.drumGateLong = g; l.kitGateShort = s; l.kitGateLong = g
    }
    private static func ratch() -> EmitterRatchetSet { var e = EmitterRatchetSet(); e[0] = EmitterRatchet(on: true, steps: 2, hits: 1, offset: 0, chance: 100, strikes: 3); return e }
    private static func fill(_ l: inout EuclidLine, speed: UInt8 = 3, curve: EuclideousFillCurve? = nil) { l.fillOn = true; l.fillBars = [Bool](repeating: true, count: 8); l.fillSpeed = speed; l.fillLength = 1; l.fillCurve = curve }

    /// Every §6.1 case, on a MELODIC and a DRUM lane where it exists there.
    static let fixtures: [(String, PluginState)] = {
        var out: [(String, PluginState)] = []
        func both(_ name: String, stops: (EuclideousGateStop, EuclideousGateStop)? = nil, _ edit: @escaping (inout EuclidLine) -> Void = { _ in }, state: @escaping (inout PluginState) -> Void = { _ in }) {
            func e(_ l: inout EuclidLine) { if let s = stops { setStops(&l, s.0, s.1) }; edit(&l) }
            out.append((name + "-melodic", doc([melodic(e)], state))); out.append((name + "-drum", doc([drum(e)], state)))
        }
        both("unset"); both("unset-grid", state: { $0.gateGrid = mixed; $0.velocityGrid = mixed })
        both("set", stops: (.s32, .s8)) { $0.gateGrid = mixed }
        both("next", stops: (.s16, .next)) { $0.gateGrid = mixed }
        both("allnext", stops: (.next, .next))
        both("flip", stops: (.s32, .s4), { $0.riffGateFlip = true; $0.stackGateFlip = true; $0.drumGateFlip = true; $0.kitGateFlip = true }) { $0.gateGrid = mixed }
        both("ratch", stops: (.s32, .next), state: { $0.gateGrid = mixed; $0.euclideousEmitterRatchets = ratch() })
        both("fill-x2", stops: (.s32, .next), { fill(&$0) }) { $0.gateGrid = mixed }
        both("fill-rush", stops: (.s32, .s4), { fill(&$0, curve: .rush); $0.fillLand = true }) { $0.gateGrid = mixed }
        both("alt", stops: (.s32, .next), { $0.altUnit = .hit; $0.altMainCount = 2; $0.altAltCount = 1; $0.altRiff = EuclideousAltPart(velOn: true, vel: 60, gateOn: true, gate: 40); $0.altNotes = EuclideousAltPart(gateOn: true, gate: 80) })
        both("hitwalk", stops: (.s32, .next), {
            $0.riffGateEvery = .hit; $0.stackGateEvery = .hit; $0.drumGateEvery = .hit; $0.kitGateEvery = .hit
            $0.riffVelEvery = .hit; $0.stackVelEvery = .hit; $0.drumRiffEvery = .hit; $0.kitRiffEvery = .hit
            $0.riffVelLevel = 30; $0.stackVelLevel = 30; $0.drumVelLevel = 30; $0.kitVelLevel = 30
        }) { $0.gateGrid = mixed; $0.velocityGrid = mixed }
        both("minnote", stops: (.s64t, .s64t), state: { $0.minNoteMs = 50 })
        both("resets", stops: (.s16, .next), { $0.restartRhythmBars = [1]; $0.restartMelodyPasses = [2]; $0.steps = 7; $0.pulses = 4 }) { $0.gateGrid = mixed }
        both("noguard", stops: (.s16, .next), state: { $0.euclideousSameNoteGuard = false; $0.gateGrid = mixed })
        both("vel-zero", { $0.riffVelLevel = 0; $0.stackVelLevel = 0; $0.drumVelLevel = 0; $0.kitVelLevel = 0 }) { $0.velocityGrid = mixed }
        // melodic only
        let rests = [1, 0, 3, 0, 0, 5, 5, 0]
        for (n, r) in [("skip", EuclidRiffOnRest.skip), ("tie", .tie), ("repeat", .repeatLast)] {
            out.append(("rest-\(n)-next", doc([melodic { $0.riffOnRest = r }], ranks: rests)))
            out.append(("rest-\(n)-set", doc([melodic { $0.riffOnRest = r; setStops(&$0, .s32, .s4) }], ranks: rests) { $0.gateGrid = mixed }))
        }
        out.append(("ring", doc([melodic { $0.notesRing = true }])))
        out.append(("ring-advstep", doc([melodic { $0.notesRing = true; $0.riffAdvanceStep = true }])))
        out.append(("stack-when", doc([melodic { $0.notesFirst = true; $0.notesGaps = true; setStops(&$0, .s32, .next) }], ranks: rests) { $0.gateGrid = mixed }))
        let poly = EuclideousPolyRiff(notes: [.init(col: 0, rank: 1, len: 4), .init(col: 1, rank: 5, len: 1), .init(col: 3, rank: 3, len: 2), .init(col: 6, rank: 1, len: 3)])
        out.append(("poly", doc([melodic()]) { $0.riffPoly = true; $0.polyRiff = poly }))
        out.append(("poly-set", doc([melodic { setStops(&$0, .s32, .s4) }]) { $0.riffPoly = true; $0.polyRiff = poly; $0.gateGrid = mixed }))
        // two lanes and two parts on ONE output, pool and channel: shared pitches, ALL included
        out.append(("shared-lanes", doc([melodic { $0.notesOutMask = 0b0001; $0.octave = 0 }, melodic { $0.pulses = 7; $0.rate = .r1_8; $0.notesOutMask = 0b0001; setStops(&$0, .s16, .s2) }])))
        out.append(("shared-drums", doc([drum { $0.notesOutMask = 0b0001; $0.drumPool = [36, 38, 36, 38, 36, 38, 36, 38] }, drum { $0.pulses = 3; $0.notesOutMask = 0b0001; setStops(&$0, .s8, .s2) }])))
        out.append(("four-lanes", doc([melodic(), melodic { $0.pulses = 3; $0.rate = .r1_8 }, drum(), drum { $0.pulses = 7; $0.steps = 16 }]) { $0.gateGrid = mixed; $0.velocityGrid = mixed }))
        // seeded: random stops, walks, rests, rings and ratchets on two lanes
        var g = SplitMix(0x6A7E_5AFE)
        func pick<T>(_ a: [T]) -> T { a[Int(g.next() % UInt64(a.count))] }
        for i in 0..<16 {
            func lane() -> EuclidLine {
                var l = g.next() & 1 == 0 ? melodic() : drum()
                l.steps = 5 + Int(g.next() % 12); l.pulses = 1 + Int(g.next() % UInt64(l.steps)); l.rate = pick([.r1_16, .r1_8, .r1_32])
                let a = pick(EuclideousGateStop.allCases), b = pick(EuclideousGateStop.allCases); if g.next() % 4 != 0 { setStops(&l, min(a, b), max(a, b)) }
                let ev = pick([EuclideousDrumRiffEvery.hit, .step, .s8, .s4]); l.riffGateEvery = ev; l.stackGateEvery = ev; l.drumGateEvery = ev; l.kitGateEvery = ev
                l.riffGateStride = 1 + Int(g.next() % 7); l.drumGateStride = l.riffGateStride; l.stackGateLen = 1 + Int(g.next() % 8); l.kitGateLen = l.stackGateLen
                l.riffOnRest = pick([.skip, .tie, .repeatLast]); l.notesRing = g.next() % 4 == 0 ? true : nil; l.riffAdvanceStep = g.next() % 4 == 0 ? true : nil
                if g.next() % 3 == 0 { fill(&l, speed: UInt8(g.next() % 5), curve: g.next() & 1 == 0 ? .rush : nil) }
                l.riffOutMask = pick([0b0001, 0b0011]); l.notesOutMask = pick([0b0001, 0b0010]); return l
            }
            let a = lane(), b = lane(), ranks = (0..<8).map { _ in Int(g.next() % 9) }, grid = (0..<8).map { _ in UInt8(1 + g.next() % 4) }, r = g.next() % 3 == 0
            out.append(("seeded-\(i < 10 ? "0" : "")\(i)", doc([a, b], ranks: ranks) { $0.gateGrid = grid; if r { $0.euclideousEmitterRatchets = ratch() } }))
        }
        // LOCK: both lanes play away from their locked state and snap to it on the bar (a LOCK snapshot holds no gate or velocity field)
        var locked = doc([melodic { $0.pulses = 3; setStops(&$0, .s16, .next) }, drum { $0.pulses = 2 }]) { $0.gateGrid = mixed }
        if let m = locked.machines.firstIndex(where: { $0.machineID == "gold" }) {
            locked.machines[m].paramsA.euclideousLocks = [melodic { $0.pulses = 7 }, drum { $0.pulses = 6 }].map { EuclideousLaneLock(on: true, grid: .bar1, state: LaneLockFields(line: $0)) }
        }
        out.append(("locked", locked))
        return out
    }()
    struct SplitMix { var s: UInt64; init(_ s: UInt64) { self.s = s }
        mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }

    // MARK: pins

    private static func pins() -> [String: String] {
        guard let s = try? String(contentsOf: dir.appendingPathComponent("pins.txt"), encoding: .utf8) else { return [:] }
        var out: [String: String] = [:]
        for l in s.split(separator: "\n") { let p = l.split(separator: " "); if p.count == 4 { out["\(p[0]) \(p[1])"] = "\(p[2]) \(p[3])" } }
        return out
    }
    private static var capturing: Bool { ProcessInfo.processInfo.environment["FF_PIN_AS_SAVED"] == "1" }
    private static func line(_ e: Rec) -> String { "\(e.ev.count) \(String(e.hash, radix: 16))" }

    /// The one writer. It never replaces a pin.
    func testCaptureMissingPins() throws {
        try XCTSkipUnless(Self.capturing, "capture runs only under TEST_RUNNER_FF_PIN_AS_SAVED=1")
        try FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        let had = Self.pins(); var lines = had.map { "\($0.key) \($0.value)" }
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        func add(_ name: String, _ make: (UInt32) -> Rec, json: Data?) throws {
            guard had["\(name) 256"] == nil else { return }
            for f in Self.buffers { let e = make(f); lines.append("\(name) \(f) \(Self.line(e))"); if f == 256 { try e.text.write(to: Self.dir.appendingPathComponent("\(name).events"), atomically: true, encoding: .utf8) } }
            try json?.write(to: Self.dir.appendingPathComponent("\(name).json"))
        }
        for (n, d) in Self.fixtures {
            let json = try enc.encode(d), opened = try XCTUnwrap(PresetStore.decode(json), n)
            try add(n, { Self.render([(d, Self.beats)], frames: $0) }, json: json)
            try add(n + "~opened", { Self.render([(opened, Self.beats)], frames: $0) }, json: nil)
        }
        let (a, b) = Self.scenePair()
        try add("scene-landing", { Self.renderScene(a, b, frames: $0) }, json: enc.encode(b))
        try (lines.sorted().joined(separator: "\n") + "\n").write(to: Self.dir.appendingPathComponent("pins.txt"), atomically: true, encoding: .utf8)
    }

    private func check(_ name: String, _ how: String, _ make: (UInt32) -> Rec) {
        let pins = Self.pins()
        for f in Self.buffers {
            guard let want = pins["\(name) \(f)"] else { XCTFail("no pin for \(name) at \(f)"); continue }
            let e = make(f)
            XCTAssertEqual(Self.line(e), want, "\(name) (\(how)) at \(f) frames changed: a saved session sounds different")
            if f == 256, let old = try? String(contentsOf: Self.dir.appendingPathComponent("\(name).events"), encoding: .utf8), old != e.text {
                let x = old.split(separator: "\n"), y = e.text.split(separator: "\n"), i = zip(x, y).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(x.count, y.count)
                XCTFail("\(name): first difference at event \(i): was \(i < x.count ? x[i] : "-"), is \(i < y.count ? y[i] : "-")")
            }
        }
    }

    /// The document built in code today.
    func testFixturesPlayAsPinned() { for (n, d) in Self.fixtures { check(n, "built") { Self.render([(d, Self.beats)], frames: $0) } } }

    /// The JSON main wrote, opened by this build — and again after this build saves it (user presets and sessions share this codec).
    func testSavedJSONPlaysAsPinned() throws {
        for (n, _) in Self.fixtures {
            let data = try Data(contentsOf: Self.dir.appendingPathComponent("\(n).json"))
            let d = try XCTUnwrap(PresetStore.decode(data), n)
            check(n + "~opened", "opened") { Self.render([(d, Self.beats)], frames: $0) }
            let again = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d))), n)
            check(n + "~opened", "opened, saved, opened") { Self.render([(again, Self.beats)], frames: $0) }
        }
    }

    // MARK: an old scene, landed over a playing document

    private static func scenePair() -> (PluginState, FourfoldSceneFields) {
        var a = doc([melodic(), drum()]); a.euclideousLines = [melodic(), drum()] + [EuclidLine(enabled: false), EuclidLine(enabled: false)]
        var b = a; b.euclideousLines![0] = melodic { $0.pulses = 7; setStops(&$0, .s32, .next) }; b.euclideousLines![1] = drum { $0.pulses = 3; setStops(&$0, .s16, .s2) }; b.gateGrid = mixed
        return (a, FourfoldSceneFields(document: b))
    }
    private static func renderScene(_ a: PluginState, _ s: FourfoldSceneFields, frames: UInt32) -> Rec {
        var landed = a; s.apply(to: &landed)
        return render([(a, 8), (landed, beats)], frames: frames)
    }
    func testAnOldSceneLandsAsPinned() throws {
        let a = Self.scenePair().0
        let s = try JSONDecoder().decode(FourfoldSceneFields.self, from: Data(contentsOf: Self.dir.appendingPathComponent("scene-landing.json")))
        check("scene-landing", "opened") { Self.renderScene(a, s, frames: $0) }
    }

    /// The fixtures are worth pinning only if they sound, and the features they name change the stream.
    func testFixturesAreNotVacuous() {
        for (n, d) in Self.fixtures where !n.hasPrefix("seeded") { XCTAssertGreaterThan(Self.render([(d, Self.beats)], frames: 256).noteOns, 20, n) }
        func h(_ n: String) -> UInt64 { Self.render([(Self.fixtures.first { $0.0 == n }!.1, Self.beats)], frames: 256).hash }
        for k in ["melodic", "drum"] {
            for n in ["set", "next", "ratch", "fill-x2", "alt", "hitwalk"] { XCTAssertNotEqual(h("\(n)-\(k)"), h("unset-\(k)"), n) }
            XCTAssertNotEqual(h("fill-x2-\(k)"), h("fill-rush-\(k)")); XCTAssertNotEqual(h("next-\(k)"), h("noguard-\(k)"))
            XCTAssertNotEqual(h("set-\(k)"), h("next-\(k)")); XCTAssertNotEqual(h("resets-\(k)"), h("next-\(k)"))
        }
        XCTAssertNotEqual(h("ring"), h("unset-melodic")); XCTAssertNotEqual(h("poly"), h("unset-melodic")); XCTAssertNotEqual(h("ring"), h("ring-advstep"))
        XCTAssertNotEqual(h("locked"), h("next-melodic"))
        XCTAssertEqual(Set(["rest-skip-next", "rest-tie-next", "rest-repeat-next"].map(h)).count, 3)
    }

    // MARK: review finding 6 (R6) — logged, NOT fixed on this branch

    /// Lane 1 on MIDI IN, lane 2 on KEY, LONG unset (NEXT). The keys are lifted at beat 4: does lane 1's last note end while the transport runs?
    /// Returns lane 1's notes still down at beat 32, and lane 2's note-ons after the lift (the row must still be alive).
    private func liftKeys(laneTwoKey: Bool) -> (held: Int, others: Int) {
        let router = Router(), np = NotePool(), e = Rec(); var diag = KernelDiag(); let sr = 48_000.0, tempo = 120.0
        let l1 = Self.melodic { $0.notesOn = false }, l2 = Self.melodic { $0.notesOn = false; $0.sourceMode = laneTwoKey ? .key : .midi; $0.riffOutMask = 0b0100 }
        let box = SnapshotBuilder.build(from: Self.doc([l1, l2]) { if laneTwoKey { $0.euclideousNoteSource = nil; $0.euclideousKeyRoot = 0; $0.euclideousKeyType = .naturalMinor } })
        for n: UInt8 in [60, 64, 67] { np.noteOn(n, velocity: 100, channel: 0) }
        var ts = 0.0, lifted = false, at = 0
        while ts * tempo / 60 / sr < 32 {
            if !lifted, ts * tempo / 60 / sr >= 4 { for n: UInt8 in [60, 64, 67] { np.noteOff(n) }; lifted = true; at = e.ev.count }
            router.process(box: box, pool: np, playing: true, beatPos: ts * tempo / 60 / sr, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: 256, forceColumn: 0, out: e, diag: &diag)
            ts += 256
        }
        var down = Set<UInt8>()
        for m in e.ev where m.cable == 1 { if m.a & 0xF0 == 0x90 && m.c > 0 { down.insert(m.b) } else if m.a & 0xF0 == 0x80 { down.remove(m.b) } }
        return (down.count, e.ev[at...].filter { $0.cable == 3 && $0.a & 0xF0 == 0x90 && $0.c > 0 }.count)
    }
    func testR6ANextHoldOutlivesItsLanesEmptyPool() {
        let r = liftKeys(laneTwoKey: true)
        XCTAssertGreaterThan(r.others, 20, "lane 2 keeps the row running")
        XCTAssertEqual(r.held, 1, "R6 AS BUILT: lane 1's last note hangs. If a fix lands, this becomes 0 — and only this test changes")
    }
}
