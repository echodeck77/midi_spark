//  GateModesRouterTests.swift — GATE ABS | REL AND OFF (Docs/ferry-gate-relative.md) on the real Router: §6 tests 8–14 and 25, Addendum A.1 (the repeat's gap,
//  judged by pitch) and Addendum B (a fill's own spacing; how often the 2.5 limit happens).

import XCTest

final class GateModesRouterTests: XCTestCase {
    typealias F = GateModesAsSavedTests
    struct Note { let cable: UInt8, chan: UInt8, pitch: UInt8, on: Int64; var off: Int64? }
    static let sr = 48_000.0
    private let beat = 24_000.0   // samples at 120 BPM

    // MARK: rig
    private var r8Allowed = false, r8Seen = 0, drawOff = false
    static let dbgURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/gm-dbg.txt")
    private func dbg(_ a: Any...) { let t = a.map { "\($0)" }.joined(separator: " ") + "\n"; if let h = try? FileHandle(forWritingTo: Self.dbgURL) { h.seekToEndOfFile(); h.write(Data(t.utf8)); try? h.close() } else { try? t.write(to: Self.dbgURL, atomically: true, encoding: .utf8) } }

    /// What a step of the run may change: tempo, the keys down, the document, a jump of the host beat.
    final class Host { var tempo = 120.0 { willSet { let b = beat; base = b; from = ts } }
        var ts = 0.0, base = 0.0, from = 0.0
        /// The host beat, from the sample clock (never added up window by window — that drifts a hair under the beat and the lanes then read the cell before it).
        var beat: Double { get { playing ? base + (ts - from) * tempo / 60 / GateModesRouterTests.sr : base } set { base = newValue; from = ts } }
        var playing = true, doc: PluginState, box: SnapshotBox, solo: UInt16 = 0, column: UInt8 = 0, hold: UInt64 = 0, audition: UInt16 = 0; let pool = NotePool(), router = Router(), e = F.Rec(); var diag = KernelDiag()
        init(_ d: PluginState, keys: [UInt8] = [48, 50, 52, 53, 55, 57, 59, 60]) { doc = d; box = SnapshotBuilder.build(from: d); for k in keys { pool.noteOn(k, velocity: 100, channel: 0) } }
        func set(_ d: PluginState) { doc = d; box = SnapshotBuilder.build(from: d) }
        func window(_ frames: UInt32) {
            router.process(box: box, pool: pool, playing: playing, beatPos: beat, tempo: tempo, sampleRate: GateModesRouterTests.sr, timestampSample: ts, frameCount: frames, forceColumn: 0, euclideousSoloLive: solo, euclideousNotesAuditionLive: audition, euclideousDrumHoldLive: hold, euclideousRiffColumnHold: column, out: e, diag: &diag)
            ts += Double(frames)
        }
        func run(to b: Double, frames: UInt32 = 256) { while beat < b { window(frames) } }
        func stop() { let b = beat; playing = false; base = b; window(256) }
        func start() { from = ts; playing = true }
    }
    /// The wire as a synth hears it: messages in time order (the host sorts by time; equal times keep the order sent), each off ending that key's sounding note.
    static func wire(_ ev: [F.Msg]) -> [F.Msg] { ev.filter { ($0.a & 0xF0 == 0x90 || $0.a & 0xF0 == 0x80) && $0.t >= 0 }.enumerated().sorted { $0.element.t != $1.element.t ? $0.element.t < $1.element.t : $0.offset < $1.offset }.map(\.element) }
    static func notes(_ ev: [F.Msg], cable: UInt8? = nil) -> [Note] {
        var out: [Note] = [], open: [Int: Int] = [:]
        for m in wire(ev) where cable == nil || m.cable == cable! {
            let k = Int(m.cable) << 12 | Int(m.a & 15) << 8 | Int(m.b)
            if m.a & 0xF0 == 0x90 && m.c > 0 { if let i = open[k], out[i].off == nil { out[i].off = m.t }; open[k] = out.count; out.append(Note(cable: m.cable, chan: m.a & 15, pitch: m.b, on: m.t, off: nil)) }
            else if let i = open[k] { out[i].off = m.t; open[k] = nil }
        }
        return out
    }
    private func play(_ d: PluginState, beats: Double = 16, frames: UInt32 = 256, tempo: Double = 120) -> Host { let h = Host(d); h.tempo = tempo; h.run(to: beats, frames: frames); return h }
    private func lane(_ pulses: Int, _ steps: Int, abs a: (Int, Int)? = nil, rel r: (Int, Int)? = nil, stack: Bool = false, _ edit: (inout EuclidLine) -> Void = { _ in }) -> EuclidLine {
        F.melodic { l in
            l.pulses = pulses; l.steps = steps; l.notesOn = stack; l.octave = 0
            for p in [EuclideousGatePart.riff, .stack] { let k = EuclideousGateModeKeys.of(p)
                l[keyPath: k.mode] = a != nil ? .abs : .rel
                if let a { l[keyPath: k.shortMs] = a.0; l[keyPath: k.longMs] = a.1 }; if let r { l[keyPath: k.shortPct] = r.0; l[keyPath: k.longPct] = r.1 } }
            edit(&l)
        }
    }
    private func doc(_ lanes: [EuclidLine], ranks: [Int] = [1, 2, 3, 4, 5, 6, 7, 8], guardOn: Bool = false, _ edit: (inout PluginState) -> Void = { _ in }) -> PluginState { F.doc(lanes, ranks: ranks) { $0.euclideousSameNoteGuard = guardOn; edit(&$0) } }
    private func len(_ n: Note) -> Double { Double(n.off! - n.on) }
    private func assertSilentAfterStop(_ h: Host, _ msg: String = "", file: StaticString = #filePath, line: UInt = #line) {
        let before = h.e.ev.count; h.stop(); var down = Set<Int>()
        for m in Self.wire(Array(h.e.ev[..<before])) { let k = Int(m.cable) << 12 | Int(m.a & 15) << 8 | Int(m.b); if m.a & 0xF0 == 0x90 && m.c > 0 { down.insert(k) } else { down.remove(k) } }
        for m in h.e.ev[before...] where m.a & 0xF0 == 0x80 { down.remove(Int(m.cable) << 12 | Int(m.a & 15) << 8 | Int(m.b)) }
        let all = h.e.ev; h.e.ev.removeAll()
        if r8Allowed {   // the key's last on was followed, in the order sent, by an off stamped less than a buffer before it
            down = down.filter { k in let m = all[..<before].filter { Int($0.cable) << 12 | Int($0.a & 15) << 8 | Int($0.b) == k && $0.a & 0xE0 == 0x80 }.suffix(2); guard m.count == 2, let on = m.first, let off = m.last else { return true }
                let r8 = on.a & 0xF0 == 0x90 && off.a & 0xF0 == 0x80 && off.t < on.t && on.t - off.t < 1024; if r8 { r8Seen += 1 }; return !r8 }
        }
        XCTAssertTrue(down.isEmpty, "left sounding \(down) \(msg)", file: file, line: line)
    }

    // MARK: 8 — the gap

    func testRelAt100EndsExactlyAtTheNextNote() {
        for (name, d) in [("plain", doc([lane(5, 16, rel: (100, 100))])), ("reset", doc([lane(5, 7, rel: (100, 100)) { $0.restartRhythmBars = [1] }])), ("offset", doc([lane(5, 8, rel: (100, 100)) { $0.direction = .bkw }]))] {
            let n = Self.notes(play(d, beats: 24).e.ev, cable: 1).filter { $0.off != nil }
            XCTAssertGreaterThan(n.count, 20, name)
            for (a, b) in zip(n, n.dropFirst()) { XCTAssertLessThanOrEqual(abs(a.off! - b.on), 1, "\(name): note at \(a.on)") }
        }
    }
    func testASkipRestStaysSilentAndTiesHold() {
        // hits on every 1/16; column 2 (and 3) rest
        let r = [1, 0, 2, 3, 0, 0, 4, 5]
        func first(_ e: EuclidRiffOnRest, _ l: EuclidLine) -> [Note] { var x = l; x.riffOnRest = e; return Self.notes(play(doc([x], ranks: r)).e.ev, cable: 1).filter { $0.off != nil } }
        let six = beat / 4
        for n in first(.skip, lane(8, 8, rel: (100, 100))) { XCTAssertEqual(len(n), six, accuracy: 1, "SKIP: a rest is a step that is due") }
        // TIE: T to the last tied step, then P % of the gap from it. 48 (then one rest) 2 steps, 52 one, 53 (then two rests) 3 steps.
        for n in first(.tie, lane(8, 8, rel: (100, 100))) { XCTAssertEqual(len(n), six * (n.pitch == 48 ? 2 : n.pitch == 52 ? 3 : 1), accuracy: 1, "TIE \(n.pitch)") }
        for n in first(.tie, lane(8, 8, rel: (50, 50))) { XCTAssertEqual(len(n), six * (n.pitch == 48 ? 1.5 : n.pitch == 52 ? 2.5 : 0.5), accuracy: 1, "TIE 50 % \(n.pitch)") }
        // ABS: max(length, T + min(length, G2))
        for n in first(.tie, lane(8, 8, abs: (30, 30))) { XCTAssertEqual(len(n), (n.pitch == 48 ? six : n.pitch == 52 ? 2 * six : 0) + 1440, accuracy: 1, "TIE 30 ms \(n.pitch)") }
    }
    /// The review's uneven case: the built tie counted the first gap twice.
    func testATieOnUnevenHits() {
        let l = lane(3, 8, rel: (100, 100)) { $0.customHits = [true, false, false, true, true, false, false, false]; $0.riffOnRest = .tie; $0.riffLength = 3 }
        let n = Self.notes(play(doc([l], ranks: [1, 0, 3, 1, 1, 1, 1, 1])).e.ev, cable: 1).filter { $0.off != nil }
        for x in n { XCTAssertEqual(len(x), beat / 4 * 4, accuracy: 1, "0 → (3 tied) → 4, and 4 → 8") }
    }
    func testTheStackAndTheKitMeasureTheirOwnGap() {
        // the stack plays only on rest hits (WHEN: rests); every 4th step is a rest column
        let l = lane(8, 8, rel: (100, 100), stack: true) { $0.notesWhen = 0b10; $0.litNotes = 0b1; $0.octave = 1 }
        let st = Self.notes(play(doc([l], ranks: [1, 2, 3, 0, 1, 2, 3, 0])).e.ev, cable: 2).filter { $0.off != nil }
        XCTAssertGreaterThan(st.count, 10); for n in st { XCTAssertEqual(len(n), beat, accuracy: 1, "4 steps to the stack's own next note") }
        // KIT: every 3rd hit of 8/8; DRUM (SWAP) is silent there, so its gap jumps over
        let k = F.drum { $0.pulses = 8; $0.swapMode = .swap; $0.drumGateMode = .rel; $0.drumGateShortPct = 100; $0.kitGateMode = .rel; $0.kitGateShortPct = 100 }
        let h = play(doc([k])).e.ev, kit = Self.notes(h, cable: 2).filter { $0.off != nil }, dr = Self.notes(h, cable: 1).filter { $0.off != nil }
        XCTAssertGreaterThan(kit.count, 8)
        for (a, b) in zip(dr, dr.dropFirst()) { XCTAssertLessThanOrEqual(abs(a.off! - b.on), 1, "drum at \(a.on)") }
        for (a, b) in zip(kit, kit.dropFirst()) { XCTAssertLessThanOrEqual(abs(a.off! - b.on), 1, "kit at \(a.on)") }
    }

    /// §6.3: with the built default gate grid, a new melodic lane (REL 50 and 100) with no rests, ties or CHANCE plays as a new lane does today (NEXT).
    func testANewMelodicLanePlaysAsTodays() {
        for guardOn in [true, false] { for f: UInt32 in [64, 256, 1024] {
            func run(_ m: Bool) -> [Note] { var l = lane(5, 8, rel: (50, 100), stack: true) { $0.octave = 1 }; if !m { l.riffGateMode = nil; l.stackGateMode = nil }; return Self.notes(play(doc([l], ranks: [1, 1, 3, 4, 4, 6, 7, 8], guardOn: guardOn), frames: f).e.ev) }
            let new = run(true), old = run(false); XCTAssertEqual(new.count, old.count)
            for (a, b) in zip(new, old) where a.off != nil && b.off != nil { XCTAssertEqual([Int64(a.cable), Int64(a.pitch), a.on], [Int64(b.cable), Int64(b.pitch), b.on]); 
                // the one ruled difference (Addendum A.1): today's guard cuts EVERY stack note short of the next hit; now only one whose own pitch comes back there
                let next = new.first { $0.cable == a.cable && $0.on > a.on }, ruled = guardOn && a.chan == 1 && next?.pitch != a.pitch
                XCTAssertEqual(Double(a.off! - b.off!), ruled ? 1.5 * Double(f) : 0, accuracy: 2, "guard \(guardOn) at \(f): \(a) vs \(b)") }
        } }
    }

    // MARK: 9, 11 — ringing

    func testTwoHundredPercentLastsTwiceItsOwnGap() {
        let n = Self.notes(play(doc([lane(5, 16, rel: (200, 200))]), beats: 24).e.ev, cable: 1)
        var overlaps = 0
        for (a, b) in zip(n, n.dropFirst()) where a.off != nil { XCTAssertEqual(len(a), 2 * Double(b.on - a.on), accuracy: 2); if a.off! > b.on { overlaps += 1 } }
        XCTAssertGreaterThan(overlaps, 20)
    }
    func testPaulsCase() {
        let d = doc([lane(16, 16, abs: (30, 2000)) { $0.riffGateEvery = .step }]) { $0.gateGrid = [1, 1, 4, 1, 1, 1, 1, 1] }
        let n = Self.notes(play(d).e.ev, cable: 1)
        for (i, x) in n.enumerated() where x.off != nil {
            if i % 8 != 2 { XCTAssertEqual(len(x), 1440, accuracy: 1, "note \(i % 16 + 1)"); continue }
            let again = n.dropFirst(i + 1).first { $0.pitch == x.pitch }.map { Double($0.on - x.on) } ?? .infinity
            XCTAssertEqual(len(x), min(96_000, again), accuracy: 1, "note \(i % 16 + 1) rings to 2 s or its own pitch"); XCTAssertGreaterThan(len(x), 40_000)
        }
        // with the ringing pitch kept out of the way it does last the whole 2 s
        let once = doc([lane(1, 16, abs: (30, 2000)) { $0.riffAdvanceEvery = 1 }, lane(15, 16, abs: (30, 30)) { $0.octave = 0; $0.riffOctave = 2 }]) { $0.gateGrid = [4, 4, 4, 4, 4, 4, 4, 4] }
        for x in Self.notes(play(once, beats: 20).e.ev, cable: 1) where x.off != nil && x.pitch <= 60 { XCTAssertEqual(len(x), 96_000, accuracy: 1) }
    }

    // MARK: 10 — the same pitch again

    /// Every key on every cable: one note at a time, off first at one sample, and nobody's old end inside a newer note.
    private func assertPitchHandsOver(_ ev: [F.Msg], _ expected: (Note) -> Double, slack: Double = 1, _ msg: String) {
        let n = Self.notes(ev); var checked = 0
        for g in Dictionary(grouping: n, by: { Int($0.cable) << 8 | Int($0.pitch) }).values {
            for (a, b) in zip(g, g.dropFirst()) { XCTAssertEqual(len(a), min(expected(a), Double(b.on - a.on)), accuracy: slack, "\(msg): \(a.pitch) on cable \(a.cable) at \(a.on)"); checked += 1 }
        }
        XCTAssertGreaterThan(checked, 20, msg)
    }
    func testARepeatedPitchHandsOver() {
        let long = 36_000.0   // 750 ms
        assertPitchHandsOver(play(doc([lane(8, 8, abs: (750, 750))], ranks: [1, 1, 3, 1, 5, 5, 3, 1])).e.ev, { _ in long }, "one part")
        for f: UInt32 in [64, 256, 1024] {
            assertPitchHandsOver(play(doc([lane(5, 8, abs: (750, 750)), lane(3, 8, abs: (750, 750)) { $0.rate = .r1_8 }]), frames: f).e.ev, { _ in long }, "two lanes, one output at \(f)")
            assertPitchHandsOver(play(doc([lane(8, 8, abs: (750, 750), stack: true) { $0.notesOutMask = 0b0001; $0.litNotes = 0b0001_0101 }], ranks: [1, 3, 5, 2, 1, 4, 3, 5]), frames: f).e.ev, { _ in long }, "riff and stack at \(f)")
            // ALL: two outputs on one channel meet on cable 0
            let all = play(doc([lane(5, 8, abs: (750, 750)), lane(3, 8, abs: (750, 750)) { $0.riffOutMask = 0b0010 }]) { $0.busChannels = [1, 1, 1, 1] }, frames: f).e.ev.filter { $0.cable == 0 }
            assertPitchHandsOver(all, { _ in long }, "ALL at \(f)")
        }
    }
    func testAnOldPartAndANewOneShareAPitch() {
        // lane 1 AS SAVED at 1/2 (1 s), lane 2 ABS 750 ms: whichever strikes takes the pitch
        var old = F.melodic { $0.pulses = 3; $0.notesOn = false; $0.rate = .r1_8; $0.riffGateShort = .s2; $0.riffGateLong = .s2 }; old.octave = 0
        let ev = play(doc([old, lane(5, 8, abs: (750, 750))], ranks: [1, 3, 1, 3, 1, 3, 1, 3]), frames: 64).e.ev
        let n = Self.notes(ev, cable: 1); XCTAssertGreaterThan(n.count, 40)
        for g in Dictionary(grouping: n, by: \.pitch).values { for (a, b) in zip(g, g.dropFirst()) { XCTAssertGreaterThanOrEqual(len(a), min(Double(b.on - a.on), 36_000) - 1, "nothing is cut short"); XCTAssertLessThanOrEqual(a.off!, b.on) } }
    }

    // MARK: Addendum A.1 — the gap before a true repeat

    func testTheRepeatsGapIsJudgedByPitch() {
        let gap = 1.5 * 256.0
        // riff 48 50 48 52 …: 48 rings over 50 and stops a gap before it comes back; 50 and 52 (one per pass) ring their whole 200 %
        let n = Self.notes(play(doc([lane(4, 4, rel: (200, 200)) { $0.riffLength = 4; $0.rate = .r1_8 }], ranks: [1, 2, 1, 3, 1, 1, 1, 1], guardOn: true)).e.ev, cable: 1).filter { $0.off != nil }
        for (i, x) in n.enumerated() {
            guard let again = n.dropFirst(i + 1).first(where: { $0.pitch == x.pitch }) else { continue }
            XCTAssertEqual(len(x), x.pitch == 48 ? Double(again.on - x.on) - gap : 24_000, accuracy: 2, "\(x.pitch) at \(x.on)")
        }
        // a stack chord on every hit repeats whole: every pitch keeps the gap; the riff's other pitches are not touched by it
        let s = Self.notes(play(doc([lane(8, 8, rel: (300, 300), stack: true)], guardOn: true)).e.ev)
        let st = s.filter { $0.cable == 2 && $0.off != nil }; XCTAssertGreaterThan(st.count, 40)
        for (i, x) in st.enumerated() { if let b = st.dropFirst(i + 1).first(where: { $0.pitch == x.pitch }) { XCTAssertEqual(Double(b.on - x.off!), gap, accuracy: 2) } }
        for x in s where x.cable == 1 && x.off != nil { XCTAssertEqual(len(x), 18_000, accuracy: 2, "a different pitch never cuts a note") }
        // a drum's main note repeats on every hit; the kit's own drums differ, so only a true repeat is cut
        let k = F.drum { $0.pulses = 8; $0.drumGateMode = .abs; $0.drumGateShortMs = 2000; $0.drumGateLongMs = 2000; $0.kitGateMode = .abs; $0.kitGateShortMs = 400; $0.kitGateLongMs = 400 }
        let dv = play(doc([k], guardOn: true)).e.ev
        for (a, b) in zip(Self.notes(dv, cable: 1), Self.notes(dv, cable: 1).dropFirst()) { XCTAssertEqual(Double(b.on - a.off!), gap, accuracy: 2) }
        let kn = Self.notes(dv, cable: 2)
        for (a, b) in zip(kn, kn.dropFirst()) { XCTAssertEqual(len(a), a.pitch == b.pitch ? Double(b.on - a.on) - gap : 19_200, accuracy: 2, "a kit drum followed by another rings its 400 ms") }
    }
    func testAWithheldRepeatDoesNotEndTheHeldNote() {
        // rank 1 on every hit at 50 % CHANCE: a held note runs until a repeat that really sounds
        var g = EuclideousGridChance(); g.riffRank = [50, 100, 100, 100, 100, 100, 100, 100]
        let n = Self.notes(play(doc([lane(8, 8, abs: (1000, 1000))], ranks: [1, 1, 1, 1, 1, 1, 1, 1], guardOn: true) { $0.euclideousGridChance = g }, beats: 32).e.ev, cable: 1)
        XCTAssertTrue(zip(n, n.dropFirst()).contains { $1.on - $0.on > 7000 }, "CHANCE did drop hits")
        for (a, b) in zip(n, n.dropFirst()) { XCTAssertEqual(Double(b.on - a.off!), Double(b.on - a.on) > 48_000 + 384 ? Double(b.on - a.on) - 48_000 : 384, accuracy: 2) }
    }

    // MARK: 12 — time, tempo, jumps

    func testAbsIsRealTimeAndRelFollowsTheRhythm() {
        for t in [60.0, 180] {
            for x in Self.notes(play(doc([lane(5, 8, abs: (40, 40))]), tempo: t).e.ev, cable: 1) where x.off != nil { XCTAssertEqual(len(x), 1920, accuracy: 1) }
            for r in [ArpRate.r1_16, .r1_8] {
                for x in Self.notes(play(doc([lane(8, 8, rel: (50, 50)) { $0.rate = r }]), tempo: t).e.ev, cable: 1) where x.off != nil { XCTAssertEqual(len(x), 0.5 * r.beats * 60 / t * Self.sr, accuracy: 1) }
            }
        }
    }
    func testChanceMutesAndMinNote() {
        var g = EuclideousGridChance(); g.riffColumn = [100, 0, 100, 0, 100, 0, 100, 0]
        for x in Self.notes(play(doc([lane(8, 8, rel: (100, 100))]) { $0.euclideousGridChance = g }).e.ev, cable: 1) where x.off != nil { XCTAssertEqual(len(x), beat / 4, accuracy: 1, "a dropped note lengthens nothing") }
        for x in Self.notes(play(doc([lane(8, 8, abs: (1, 1))]) { $0.minNoteMs = 20 }).e.ev, cable: 1) where x.off != nil { XCTAssertEqual(len(x), 960, accuracy: 1) }
    }
    func testTempoChangeAndHostLoopStrandNothing() {
        let h = Host(doc([lane(5, 8, abs: (30, 5000), stack: true), lane(3, 8, rel: (100, 400))]) { $0.gateGrid = [1, 4, 2, 3, 4, 1, 4, 2] })
        h.run(to: 6); h.tempo = 60; h.run(to: 9); h.tempo = 200; h.run(to: 14)
        for _ in 0..<6 { h.beat = 4; h.run(to: 7.3) }   // a host loop
        h.beat = 40; h.run(to: 44)
        assertSilentAfterStop(h)
    }

    // MARK: 13 — chord changes, LET RING

    func testAPoolChangeEndsNothing() {
        let h = Host(doc([lane(1, 16, abs: (2000, 2000))])); h.run(to: 1)
        for k: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { h.pool.noteOff(k) }; for k: UInt8 in [49, 51, 54, 56] { h.pool.noteOn(k, velocity: 100, channel: 0) }
        h.run(to: 8); XCTAssertEqual(len(Self.notes(h.e.ev, cable: 1)[0]), 96_000, accuracy: 1)
        let q = Host(doc([lane(1, 16, abs: (2000, 2000))])); q.run(to: 1); for k: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { q.pool.noteOff(k) }; q.run(to: 8)
        XCTAssertEqual(len(Self.notes(q.e.ev, cable: 1)[0]), 96_000, accuracy: 1, "every key lifted: it still ends at its own length")
    }
    func testLetRingHoldsToTheEndOfThePass() {
        // 8 hits a pass of 1/16: every stack note ends at the pass's end, or where its pitch restrikes
        let n = Self.notes(play(doc([lane(8, 8, abs: (30, 30), stack: true) { $0.notesRing = true; $0.litNotes = 0b1; $0.notesWhen = 0b10 }], ranks: [0, 2, 3, 4, 0, 6, 7, 8])).e.ev, cable: 2).filter { $0.off != nil }
        XCTAssertGreaterThan(n.count, 10)
        for (a, b) in zip(n, n.dropFirst()) { XCTAssertEqual(a.off!, b.on, accuracy: 1) }
        let one = Self.notes(play(doc([lane(8, 8, abs: (30, 30), stack: true) { $0.notesRing = true; $0.litNotes = 0b1; $0.notesWhen = 0b10 }], ranks: [1, 2, 0, 4, 5, 6, 7, 8])).e.ev, cable: 2).filter { $0.off != nil }
        for x in one { XCTAssertEqual(len(x), 6 * beat / 4, accuracy: 1, "struck on step 3 of 8") }
    }

    // MARK: 14 — RATCH

    func testRatchStrikes() {
        func strikes(_ l: EuclidLine, frames: UInt32) -> [[Double]] {
            var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 4)
            let n = Self.notes(play(doc([l]) { $0.euclideousEmitterRatchets = em }, frames: frames).e.ev, cable: 1).filter { $0.off != nil }
            return stride(from: 0, to: n.count - 8, by: 5).map { i in (0..<4).map { len(n[i + $0]) } }   // this emitter ratchets every other hit: four strikes, then a plain one
        }
        for f: UInt32 in [64, 1024] {   // 1/4 hits: 4 strikes 1/16 apart (6000), the next hit 24000 away
            func check(_ l: EuclidLine, _ want: [Double], _ m: String) { let s = strikes(l, frames: f); XCTAssertGreaterThan(s.count, 4); for h in s { for (x, y) in zip(h, want) { XCTAssertEqual(x, y, accuracy: 2, "\(m) at \(f): \(h)") } } }
            let q: (inout EuclidLine) -> Void = { $0.rate = .r1_4 }
            check(lane(4, 4, rel: (50, 50), q), [3000, 3000, 3000, 3000], "REL 50: 12000 − 18000 is over, so half a slot")
            check(lane(4, 4, rel: (100, 100), q), [6000, 6000, 6000, 6000], "REL 100"); check(lane(4, 4, rel: (200, 200), q), [6000, 6000, 6000, 30_000], "REL 200: the last ends 48000 after the hit")
            check(lane(4, 4, abs: (50, 50), q), [2400, 2400, 2400, 2400], "ABS 50 ms"); check(lane(4, 4, abs: (400, 400), q), [6000, 6000, 6000, 19_200], "ABS 400 ms: the next strike ends it, the last runs on")
        }
    }

    // MARK: Addendum B.1 — fills

    private func fillLane(_ pct: Int, curve: EuclideousFillCurve?, hits: EuclideousFillHits? = nil, order: EuclideousFillOrder? = nil) -> EuclidLine {
        lane(5, 8, rel: (pct, pct)) { $0.fillOn = true; $0.fillBars = [Bool](repeating: true, count: 8); $0.fillSpeed = 3; $0.fillLength = 1; $0.fillCurve = curve; $0.fillHits = hits; $0.fillOrder = order }
    }
    func testInAFillRelUsesTheFillsOwnSpacing() {
        for (name, l) in [("×2", fillLane(100, curve: nil)), ("RUSH", fillLane(100, curve: .rush)), ("×2 ALL", fillLane(100, curve: nil, hits: .all)), ("RUSH FLIP", fillLane(100, curve: .rush, hits: .flip)),
                          ("×2 BUILD REV", fillLane(100, curve: nil, hits: .build, order: .rev)), ("SHUFFLE", fillLane(100, curve: nil, order: .shuffle))] {
            for f: UInt32 in [64, 256, 1024] {
                let n = Self.notes(play(doc([l]), beats: 32, frames: f).e.ev, cable: 1).filter { $0.off != nil }
                var inside = 0, late: [Int64] = [], early: [Int64] = []
                for (a, b) in zip(n, n.dropFirst()) {
                    let at = (Double(a.on) / beat).truncatingRemainder(dividingBy: 4); if at >= 2 { inside += 1 }
                    if a.off! > b.on + 1 { late.append(a.on) } else if a.off! < b.on - 1 { early.append(a.on) }
                }
                XCTAssertGreaterThan(inside, 30, name); XCTAssertEqual(late, [], "\(name) at \(f): runs past the next note"); 
                XCTAssertEqual(early, [], "\(name) at \(f): stops short of the next note")
            }
        }
    }

    // MARK: Addendum A.2, B.3 — ALT GATE; the lane-gap fallback worked through

    func testAltGateKeepsItsShareOfTheLaneGap() {
        let l = lane(8, 8, rel: (200, 200)) { $0.altUnit = .hit; $0.altMainCount = 1; $0.altAltCount = 1; $0.altRiff = EuclideousAltPart(gateOn: true, gate: 40) }
        let n = Self.notes(play(doc([l])).e.ev, cable: 1).filter { $0.off != nil }
        for (i, x) in n.enumerated() { XCTAssertEqual(len(x), i % 2 == 0 ? 12_000 : 2400, accuracy: 1, "ALT hits last 40 % of the gap, the others the row's 200 %") }
    }
    /// ANSWER: lane 2 AVOIDs lane 1. The gap is measured to lane 2's next PATTERN hit, though AVOID may silence it — so a note stops there and leaves the silence, it doesn't stretch over it.
    func testUnderAnswerTheGapIsTheLanesNextPatternHit() {
        let one = lane(4, 8, rel: (100, 100)) { $0.riffOutMask = 0b0010; $0.customHits = [false, true, false, true, false, true, false, true] }
        let two = lane(8, 8, rel: (100, 100)) { $0.setAnswerRhythm(.avoid); $0.answerRhythmOn = true; $0.listenSource = 0 }
        let n = Self.notes(play(doc([one, two])).e.ev, cable: 1).filter { $0.off != nil }
        XCTAssertGreaterThan(n.count, 10); for (a, b) in zip(n, n.dropFirst()) { XCTAssertEqual(Double(b.on - a.on), 12_000, accuracy: 2, "every other hit is avoided"); XCTAssertEqual(len(a), 6000, accuracy: 1) }
    }
    /// Ribbon: a held riff column. Every lane hit plays the held column, so the gap is the lane's next hit; a TIE rest under the finger is not looked for.
    func testUnderARibbonHoldTheGapIsTheLanesNextHit() {
        let l = lane(5, 8, rel: (100, 100)) { $0.riffOnRest = .tie }, h = Host(doc([l], ranks: [1, 0, 3, 0, 5, 0, 7, 0])); h.column = 5; h.run(to: 12)
        let n = Self.notes(h.e.ev, cable: 1).filter { $0.off != nil }; XCTAssertGreaterThan(n.count, 20); XCTAssertEqual(Set(n.map(\.pitch)), [55])
        for (a, b) in zip(n, n.dropFirst()) { XCTAssertLessThanOrEqual(abs(a.off! - b.on), 1) }
        // a held drum pad plays every step: the gap is one step, whatever the pattern
        let k = F.drum { $0.pulses = 3; $0.drumGateMode = .rel; $0.drumGateShortPct = 50; $0.drumGateLongPct = 50 }, q = Host(doc([k])); q.hold = 0x8000 | 36; q.run(to: 8)
        let m = Self.notes(q.e.ev, cable: 1).filter { $0.off != nil }; XCTAssertGreaterThan(m.count, 25); for x in m { XCTAssertEqual(len(x), 3000, accuracy: 1) }
    }

    // MARK: 15–19 — OFF

    private let offGrid: [UInt8] = [4, 1, 3, 1, 2, 4, 1, 3]
    /// The strikes of `cable` as (sample, pitch).
    private func hits(_ d: PluginState, _ cable: UInt8, beats: Double = 16, frames: UInt32 = 256) -> [[Int64]] { Self.wire(play(d, beats: beats, frames: frames).e.ev).filter { $0.cable == cable && $0.a & 0xF0 == 0x90 }.map { [$0.t, Int64($0.b)] } }
    /// The STEP column (LEN 8) a strike falls on, on a lane of `step` samples.
    private func column(_ t: Int64, step: Double = 6000) -> Int { Int((Double(t) / step).rounded()) % 8 }
    private func cc() -> EmitterCCSet { var e = EmitterCCSet(); e[0] = EmitterCC.legacy(on: true, ccNumber: 74, mode: .riff, high: 127, low: 0, travel: .step); return e }

    func testOffWithholdsAndEverythingElseMovesOn() {
        let ranks = [1, 3, 5, 2, 0, 6, 4, 8]
        // (what turns the bottom row off, on RIFF and STACK)
        let ways: [(String, (inout EuclidLine) -> Void)] = [
            ("gate REL", { $0.riffGateMode = .rel; $0.riffGateShortPct = 0; $0.stackGateMode = .rel; $0.stackGateShortPct = 0 }), ("gate ABS", { $0.riffGateMode = .abs; $0.riffGateShortMs = 0; $0.stackGateMode = .abs; $0.stackGateShortMs = 0 }),
            ("velocity, AS SAVED", { $0.riffVelOff = true; $0.stackVelOff = true }), ("both", { $0.riffGateMode = .rel; $0.riffGateShortPct = 0; $0.stackGateMode = .abs; $0.stackGateShortMs = 0; $0.riffVelOff = true; $0.stackVelOff = true })]
        for (name, on) in ways { for f: UInt32 in [64, 1024] { for poly in [false, true] {
            func d(_ off: Bool) -> PluginState { doc([lane(7, 8, rel: (50, 100), stack: true) { $0.riffGateMode = nil; $0.stackGateMode = nil; $0.litNotes = 0b1011; $0.octave = 1; $0.restartRhythmBars = [3]; if off { on(&$0) } }], ranks: ranks) {
                $0.gateGrid = offGrid; $0.velocityLevels = offGrid; $0.euclideousEmitterCCs = cc()
                if poly { $0.riffPoly = true; $0.polyRiff = EuclideousPolyRiff(notes: [.init(col: 0, rank: 1, len: 2), .init(col: 0, rank: 5), .init(col: 1, rank: 3), .init(col: 3, rank: 8), .init(col: 5, rank: 2, len: 3)]) } } }
            for c: UInt8 in [1, 2] {
                let all = hits(d(false), c, frames: f), got = hits(d(true), c, frames: f), want = all.filter { offGrid[column($0[0])] != 1 }
                XCTAssertGreaterThan(all.count - want.count, 4, "\(name): the fixture does put notes on the bottom row")
                XCTAssertEqual(got.map { [($0[0] + 2) / 100, $0[1]] }, want.map { [($0[0] + 2) / 100, $0[1]] }, "\(name) poly \(poly) cable \(c) at \(f): exactly the bottom row is missing; every other note keeps its time and pitch")
            }
            func ccs(_ x: PluginState) -> [[Int64]] { play(x, frames: f).e.ev.filter { $0.a & 0xF0 == 0xB0 }.map { [$0.t, Int64($0.cable), Int64($0.b), Int64($0.c)] } }
            XCTAssertEqual(ccs(d(true)), ccs(d(false)), "\(name): CC moves as if the note had played"); XCTAssertGreaterThan(ccs(d(true)).count, 10)
        } } }
    }
    func testVelocityOffRowsAndMinKept() {
        // rows 2, 3 and 4 are a third, two thirds and all of MAX, at a flat 127 too
        for (mx, want) in [(120, [40, 80, 120]), (127, [42, 85, 127]), (1, [1, 1, 1])] {
            let l = lane(8, 8, rel: (100, 100)) { $0.velocityAbsolute = 127; $0.riffVelLevel = mx; $0.riffVelAccent = mx; $0.riffVelOff = true }
            for m in Self.wire(play(doc([l]) { $0.velocityLevels = offGrid }).e.ev) where m.cable == 1 && m.a & 0xF0 == 0x90 { let row = Int(offGrid[column(m.t)]); XCTAssertGreaterThan(row, 1); if row > 1 { XCTAssertEqual(Int(m.c), want[row - 2]) } }
        }
        var l = lane(8, 8, rel: (100, 100)); euclideousVelSliderApply(&l, kit: false, accentRow: false, value: 33); let before = l
        euclideousVelSliderApply(&l, kit: false, accentRow: false, value: 0)
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l)); XCTAssertTrue(back.velOff(.riff)); XCTAssertEqual(back.riffVelLevel, 33, "MIN keeps its value while OFF is set, saved and loaded")
        l = before; XCTAssertFalse(l.velOff(.riff)); XCTAssertEqual(l.riffVelLevelResolved, 33, "undo gives it back")
    }
    func testWhatAnOffStepDoesToRingingNotes() {
        // AS SAVED at NEXT: the note before an OFF step ends where the OFF note would have started, and only this part's notes
        let old = lane(8, 8, rel: (1, 1), stack: true) { $0.riffGateMode = nil; $0.stackGateMode = nil; $0.riffVelOff = true; $0.octave = 1; $0.notesFirst = true; $0.notesOutMask = 0b0010 }
        let h = play(doc([old]) { $0.velocityLevels = offGrid }).e.ev
        for x in Self.notes(h, cable: 1) where x.off != nil { XCTAssertEqual(len(x), 6000, accuracy: 1, "ends at the next step, played or OFF") }
        let st = Self.notes(h, cable: 2).filter { $0.off != nil }; XCTAssertGreaterThan(st.count, 4); for x in st { XCTAssertEqual(len(x), 48_000, accuracy: 1, "the stack's NEXT is not touched by the riff's OFF") }
        // grid CHANCE is unchanged: there the note before holds through
        var g = EuclideousGridChance(); g.riffColumn = [100, 0, 100, 100, 100, 100, 100, 100]
        let ch = Self.notes(play(doc([lane(8, 8, rel: (1, 1)) { $0.riffGateMode = nil }]) { $0.euclideousGridChance = g }).e.ev, cable: 1); XCTAssertTrue(ch.contains { $0.off != nil && abs(len($0) - 12_000) < 2 })
        // ABS and REL: it keeps its own length
        for x in Self.notes(play(doc([lane(8, 8, rel: (0, 300))]) { $0.gateGrid = [4, 1, 1, 1, 1, 1, 1, 1] }).e.ev, cable: 1) where x.off != nil { XCTAssertEqual(len(x), 18_000, accuracy: 1) }
        // a drum pushed late by NUDGE ends the held drum late too
        let k = F.drum { $0.pulses = 8; $0.notesOn = false; $0.drumVelOff = true; $0.riffNudge = 15 }
        for f: UInt32 in [64, 1024] { let n = Self.notes(play(doc([k]) { $0.velocityLevels = offGrid }, frames: f).e.ev, cable: 1).filter { $0.off != nil }; XCTAssertGreaterThan(n.count, 20)
            for x in n { XCTAssertEqual(len(x), 6000, accuracy: 2); XCTAssertEqual(Double(x.on).truncatingRemainder(dividingBy: 6000), 720, accuracy: 2) } }
    }
    func testAnOffRepeatDoesNotEndTheHeldNote() {
        // one pitch throughout, SAME-NOTE GAP on: the held note stops a gap before a repeat that sounds, never before an OFF one
        let n = Self.notes(play(doc([lane(8, 8, rel: (0, 400))], ranks: [1, 1, 1, 1, 1, 1, 1, 1], guardOn: true) { $0.gateGrid = [4, 1, 1, 1, 1, 1, 1, 1] }).e.ev, cable: 1)
        XCTAssertGreaterThan(n.count, 6); for x in n where x.off != nil { XCTAssertEqual(len(x), 24_000, accuracy: 1) }
        let m = Self.notes(play(doc([lane(8, 8, rel: (0, 400))], ranks: [1, 1, 1, 1, 1, 1, 1, 1], guardOn: true) { $0.gateGrid = [4, 1, 4, 1, 4, 1, 4, 1] }).e.ev, cable: 1)
        for x in m where x.off != nil { XCTAssertEqual(len(x), 12_000 - 384, accuracy: 1) }
    }
    func testHitWalksCrossAnOffColumn() {
        for vel in [false, true] {
            let l = lane(5, 8, rel: (vel ? 50 : 0, 100)) { $0.riffGateEvery = .hit; $0.riffVelEvery = .hit; $0.riffVelOff = vel; $0.riffVelLevel = 100; $0.riffVelAccent = 100 }
            func d(_ on: Bool) -> PluginState { var x = l; if !on { x.riffGateShortPct = 50; x.riffVelOff = nil }; return doc([x]) { if vel { $0.velocityLevels = [4, 1, 4, 4, 4, 4, 4, 4] } else { $0.gateGrid = [4, 1, 4, 4, 4, 4, 4, 4] } } }
            let all = hits(d(false), 1), got = hits(d(true), 1), want = all.enumerated().filter { $0.offset % 8 != 1 }.map(\.element)
            XCTAssertEqual(got.map { $0[0] / 100 }, want.map { $0[0] / 100 }, "vel \(vel): every 8th hit is silent, and the walk goes on")
        }
    }
    func testGateOffMutesBeatFourAndLeavesTheKit() {
        let k = F.drum { $0.pulses = 16; $0.steps = 16; $0.drumGateMode = .abs; $0.drumGateShortMs = 0; $0.drumGateLongMs = 125; $0.drumGateEvery = .s4; $0.drumGateLen = 4 }
        func d(_ off: Bool) -> PluginState { doc([off ? k : { var x = k; x.drumGateShortMs = 60; return x }()]) { $0.gateGrid = [4, 4, 4, 1, 4, 4, 4, 4] } }
        let dr = hits(d(true), 1), all = hits(d(false), 1); XCTAssertEqual(dr, all.filter { Int($0[0] + 2) % 96_000 < 72_000 }); XCTAssertEqual(all.count - dr.count, 16)
        XCTAssertEqual(hits(d(true), 2), hits(d(false), 2), "the kit is left alone")
        // …and the reverse
        let r = F.drum { $0.pulses = 16; $0.steps = 16; $0.kitVelOff = true }; let g: [UInt8] = [1, 1, 1, 1, 1, 1, 1, 1]
        XCTAssertEqual(hits(doc([r]) { $0.velocityLevels = g }, 2), []); XCTAssertGreaterThan(hits(doc([r]) { $0.velocityLevels = g }, 1).count, 50)
    }
    func testFillsPlayThroughTheMutes() {
        for drum in [false, true] { for vel in [false, true] {
            func l(_ off: Bool, _ fill: Bool) -> EuclidLine {
                func f(_ x: inout EuclidLine) { x.pulses = 8; x.steps = 8; x.riffOutMask = 0b0001
                    if fill { x.fillOn = true; x.fillBars = [false, true, false, true, false, true, false, true]; x.fillSpeed = 3; x.fillLength = 1; x.fillLand = true; x.fillPoolSource = [.drum, .drum, .drum, .drum] }
                    if off { if vel { x.riffVelOff = true; x.drumVelOff = true } else { x.riffGateShortPct = 0; x.drumGateShortMs = 0 } } }
                if drum { return F.drum { $0.notesOn = false; $0.drumGateMode = .abs; $0.drumGateShortMs = 50; $0.drumGateLongMs = 90; f(&$0) } }
                return lane(8, 8, rel: (50, 90)) { $0.velocityAbsolute = 127; f(&$0) }
            }
            func d(_ off: Bool, _ fill: Bool) -> PluginState { doc([l(off, fill)]) { $0.gateGrid = offGrid; $0.velocityLevels = offGrid } }
            let name = "drum \(drum) velocity \(vel)", bar = 96_000.0
            func inFill(_ t: Int64) -> Bool { let b = Double(t + 2) / bar; return Int(b) % 2 == 1 && b - b.rounded(.down) >= 0.5 }
            func landing(_ t: Int64) -> Bool { let b = Double(t + 2) / bar; return Int(b) % 2 == 0 && Int(b) > 0 && b - b.rounded(.down) < 0.01 }
            let on = hits(d(true, true), 1), off = hits(d(false, true), 1)
            XCTAssertEqual(on.filter { inFill($0[0]) || landing($0[0]) }, off.filter { inFill($0[0]) || landing($0[0]) }, "\(name): the region and LAND play whole"); XCTAssertGreaterThan(on.filter { inFill($0[0]) }.count, 20)
            // outside, the mutes fall where they do without the fill
            let muted = hits(d(true, false), 1), rest = { (a: [[Int64]]) in a.filter { !inFill($0[0]) && !landing($0[0]) }.map { [($0[0] + 2) / 100] } }
            XCTAssertEqual(rest(on), rest(muted), "\(name): after the region the mutes line up")
            // row 1 plays as row 2 in the region
            if vel { let v = Self.wire(play(d(true, true)).e.ev).filter { $0.cable == 1 && $0.a & 0xF0 == 0x90 && inFill($0.t) }.map(\.c); XCTAssertEqual(v.min(), 42, name) }
        } }
    }
    func testLetRingMinNoteAndPreviewsAgainstOff() {
        let ring = lane(8, 8, rel: (0, 100), stack: true) { $0.notesRing = true; $0.octave = 1; $0.litNotes = 0b1 }
        for t in hits(doc([ring]) { $0.gateGrid = offGrid; $0.minNoteMs = 50 }, 2) { XCTAssertNotEqual(offGrid[column(t[0])], 1, "LET RING and MIN NOTE never bring an OFF note back") }
        // a held drum pad is the user's own note: it plays every step
        let q = Host(doc([F.drum { $0.pulses = 8; $0.drumVelOff = true; $0.drumGateMode = .abs; $0.drumGateShortMs = 0; $0.drumGateLongMs = 60 }]) { $0.velocityLevels = [1, 1, 1, 1, 1, 1, 1, 1]; $0.gateGrid = [1, 1, 1, 1, 1, 1, 1, 1] })
        q.hold = 0x8000 | 36; q.run(to: 4); XCTAssertGreaterThanOrEqual(q.e.ev.filter { $0.cable == 1 && $0.a & 0xF0 == 0x90 }.count, 16); q.hold = 0; let n = q.e.ev.count; q.run(to: 8); XCTAssertEqual(q.e.ev[n...].filter { $0.a & 0xF0 == 0x90 && $0.cable == 1 }.count, 0, "let go: the lane itself is all OFF")
    }
    func testLiveValues() {
        let h = Host(doc([lane(8, 8, rel: (0, 300), stack: true) { $0.notesRing = true }, lane(8, 8, abs: (30, 2000)), F.melodic { $0.riffVelOff = true }]) { $0.gateGrid = offGrid; $0.velocityLevels = offGrid })
        func part(_ i: Int) -> (kind: Int, value: Int, off: Bool) { (Int(h.router.liveModeLength[i] >> 24), Int(h.router.liveModeLength[i] & 0xFFFFFF), (h.router.liveOffParts >> UInt8(i)) & 1 != 0) }
        h.run(to: 0.1); XCTAssertTrue(part(0) == (2, 300, false)); XCTAssertTrue(part(1) == (3, 300, false), "LET RING"); XCTAssertTrue(part(2) == (1, 2000, false)); XCTAssertTrue(part(4) == (0, 0, false), "AS SAVED publishes as built")
        h.run(to: 0.35); XCTAssertTrue(part(0).off); XCTAssertTrue(part(1).off); XCTAssertTrue(part(2) == (1, 30, false)); h.run(to: 0.6); XCTAssertTrue(part(0) == (2, 200, false))
        h.stop(); XCTAssertEqual(h.router.liveOffParts, 0)
    }

    // MARK: 25 — stress, and the same output at every buffer size

    private struct Rng { var s: F.SplitMix; init(_ x: UInt64) { s = F.SplitMix(x) }
        mutating func n(_ k: Int) -> Int { Int(s.next() % UInt64(k)) }; mutating func pick<T>(_ a: [T]) -> T { a[n(a.count)] }; mutating func odds(_ k: Int) -> Bool { n(k) == 0 } }
    private func randomLane(_ g: inout Rng) -> EuclidLine {
        var l = g.odds(3) ? F.drum() : F.melodic()
        l.steps = 3 + g.n(14); l.pulses = 1 + g.n(l.steps); l.rate = g.pick([.r1_16, .r1_8, .r1_32, .r1_16t]); l.litNotes = UInt8(g.n(256)); l.octave = g.n(2)
        for p in EuclideousGatePart.allCases { let k = EuclideousGateModeKeys.of(p)
            l[keyPath: k.mode] = g.pick(parts); let a = euclideousGateAt(.abs, g.n(128)), b = euclideousGateAt(.abs, g.n(128)), c = euclideousGateAt(.rel, g.n(32)), d = euclideousGateAt(.rel, g.n(32))
            l[keyPath: k.shortMs] = min(a, b); l[keyPath: k.longMs] = max(a, b); l[keyPath: k.shortPct] = min(c, d); l[keyPath: k.longPct] = max(c, d)
            if drawOff { if g.odds(3) { l[keyPath: k.shortMs] = 0; l[keyPath: k.shortPct] = 0 }; if g.odds(3) { l[keyPath: k.velOff] = true } } }
        if g.odds(3) { l.riffGateShort = .s16; l.riffGateLong = .next; l.stackGateShort = .s32; l.stackGateLong = .s2 }
        l.riffOnRest = g.pick([.skip, .tie, .repeatLast]); l.notesRing = g.odds(4) ? true : nil; l.riffAdvanceStep = g.odds(4) ? true : nil; l.notesGaps = g.odds(4) ? true : nil; l.notesFirst = g.odds(5) ? true : nil
        l.notesWhen = UInt8(1 + g.n(3)); l.riffOutMask = g.pick([1, 1, 2, 3]); l.notesOutMask = g.pick([1, 2, 1]); l.swapDelay = UInt8(g.n(3))
        if g.odds(3) { l.fillOn = true; l.fillBars = (0..<8).map { _ in g.odds(2) }; l.fillSpeed = UInt8(g.n(5)); l.fillLength = UInt8(g.n(3)); l.fillCurve = g.odds(2) ? .rush : nil; l.fillLand = g.odds(2); l.fillHits = g.pick([.keep, .all, .flip, .build]) }
        if g.odds(3) { l.restartRhythmBars = [UInt8(1 + g.n(3))] }; if g.odds(4) { l.restartMelodyPasses = [UInt8(1 + g.n(3))] }
        if g.odds(5) { l.muteCells16 = UInt16(g.n(65536)) }
        if g.odds(4) { l.altUnit = .hit; l.altMainCount = 2; l.altAltCount = 1; l.altRiff = EuclideousAltPart(octOn: true, oct: 1, gateOn: g.odds(2), gate: 60) }
        return l
    }
    private func euclideousGateAt(_ m: EuclideousGateMode, _ i: Int) -> Int { let a = euclideousGateModeSteps(m); return a[i % a.count] }
    private func randomDoc(_ g: inout Rng, guardOn: Bool) -> PluginState {
        let lanes = (0..<4).map { _ in randomLane(&g) }, ranks = (0..<8).map { _ in g.n(9) }, grid = (0..<8).map { _ in UInt8(1 + g.n(4)) }, poly = g.odds(4), ratch = g.odds(3), min = 1 + g.n(50)
        let notes = (0..<5).map { _ in EuclideousPolyNote(col: g.n(16), rank: 1 + g.n(8), len: 1 + g.n(5)) }
        return doc(lanes, ranks: ranks, guardOn: guardOn) { $0.gateGrid = grid; $0.minNoteMs = min; if poly { $0.riffPoly = true; $0.polyRiff = EuclideousPolyRiff(notes: notes) }
            if ratch { var e = EmitterRatchetSet(); e[0] = EmitterRatchet(on: true, steps: 2, hits: 1, offset: 0, chance: 100, strikes: 3); $0.euclideousEmitterRatchets = e } }
    }
    private var parts: [EuclideousGateMode?] = [nil, .abs, .rel]
    /// ABS and REL parts only: nothing is ever left down. (A mix can meet R8, a RELEASED bug of AS SAVED parts: a deferred ratchet strike ended at the start of its own buffer, its off stamped before its on. `testStressOnAMix` lets exactly that through.)
    func testStressOnAbsAndRelOnly() { parts = [.abs, .rel]; stress() }
    func testStressOnAMix() { stress(allowR8: true) }
    /// R8 (fixed on main 2026-12-22, `HangingNoteTests`): a DRUM lane's deferred ratchet strike in the buffer in which the lane turns MELODIC was ended at the buffer's START, its off stamped before its on. Neither an AS SAVED
    /// nor an ABS part's note does that now.
    func testR8AnOffStampedBeforeItsOn() {
        for (mode, hangs) in [(nil, false), (.abs, false)] as [(EuclideousGateMode?, Bool)] {
            var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 4)
            let k = F.drum { $0.pulses = 4; $0.steps = 4; $0.rate = .r1_4; $0.notesOn = false; $0.drumGateMode = mode }
            let h = Host(doc([k]) { $0.euclideousEmitterRatchets = em }); for _ in 0..<5 { h.window(1024) }        // the second strike is at 6000, inside 5120 ..< 6144
            h.set(doc([lane(4, 4, rel: (50, 100)) { $0.rate = .r1_4 }])); h.window(1024)
            let m = h.e.ev.filter { $0.cable == 1 && $0.b == 36 && $0.t > 5000 }, on = m.last { $0.a >= 0x90 }, off = m.last { $0.a < 0x90 }
            XCTAssertEqual(on.map { o in off.map { $0.t < o.t } ?? true }, hangs, "\(String(describing: mode)): \(m)")
        }
    }
    private func stress(allowR8: Bool = false) {
        r8Allowed = allowR8; drawOff = true; defer { drawOff = false }
        for seed in 0..<60 {
            var g = Rng(0x57E5_5000 + UInt64(seed)); let h = Host(randomDoc(&g, guardOn: g.odds(2)))
            for _ in 0..<40 {
                let f = g.pick([UInt32(64), 256, 1024]), until = h.beat + 0.2 + Double(g.n(20)) / 10; while h.beat < until { h.window(f) }
                switch g.n(9) {
                case 0: h.set(randomDoc(&g, guardOn: g.odds(2)))
                case 1: h.tempo = Double(50 + g.n(190))
                case 2: h.beat = Double(g.n(24))
                case 3: let k = UInt8(48 + g.n(13)); if g.odds(2) { h.pool.noteOff(k) } else { h.pool.noteOn(k, velocity: 100, channel: 0) }
                case 4: h.solo = g.odds(2) ? 0 : UInt16(0x8000 | 1 << g.n(4))
                case 5: assertSilentAfterStop(h, "seed \(seed)"); h.start()
                case 6: var d = h.doc, r = d; r = randomDoc(&g, guardOn: false); let s = FourfoldSceneFields(document: r); d.euclideousLines = d.euclideousLinesResolved; s.apply(to: &d); h.set(d)
                default: var d = h.doc; let i = d.machines.firstIndex { $0.machineID == "gold" }!, x = g.n(4), p = g.pick(EuclideousGatePart.allCases)
                    if d.machines[i].paramsA.euclidLines != nil, x < d.machines[i].paramsA.euclidLines!.count { d.machines[i].paramsA.euclidLines![x][keyPath: EuclideousGateModeKeys.of(p).mode] = g.pick(parts) }; h.set(d)
                }
            }
            assertSilentAfterStop(h, "seed \(seed)")
        }
        dbg("STRESS parts \(parts.map { $0?.rawValue ?? "AS SAVED" }): R8 seen \(r8Seen)")
    }
    /// Every key's strike times (what struck, not how it ended).
    private func strikes(_ d: PluginState, _ f: UInt32) -> [Int: [Int64]] { Dictionary(grouping: Self.wire(play(d, beats: 14, frames: f).e.ev).filter { $0.a & 0xF0 == 0x90 && $0.t < 330_345 }, by: { Int($0.cable) << 8 | Int($0.b) }).mapValues { $0.map(\.t) } }
    /// What STRIKES can differ by buffer size in the built engine too (a cell or a pick read at a beat that rounds a hair under its line; the RATCH tab's hit count). So: every part in ABS or REL strikes exactly
    /// what it strikes AS SAVED, at every size; and wherever the strikes agree between sizes, every note ENDS at the same sample too.
    func testTheSameOutputAtEveryBufferSize() {
        parts = [.abs, .rel]
        let sizes: [UInt32] = [64, 256, 1024]; var worst: Int64 = 0, compared = 0, runs = 0
        func same(_ a: [Int: [Int64]], _ b: [Int: [Int64]]) -> Bool { Set(a.keys) == Set(b.keys) && a.allSatisfy { k, v in let w = b[k]!; return v.count == w.count && zip(v, w).allSatisfy { abs($0 - $1) <= 2 } } }
        func ends(_ d: PluginState, _ f: UInt32) -> [Int: [Note]] {   // a note struck again at its own instant (two lanes on one key) is no note
            Dictionary(grouping: Self.notes(play(d, beats: 16, frames: f).e.ev).filter { $0.on < 330_345 && ($0.off ?? .max) - $0.on > 2 }, by: { Int($0.cable) << 12 | Int($0.chan) << 8 | Int($0.pitch) })
        }
        for seed in 0..<40 {
            var g = Rng(0xB0FF_E400 + UInt64(seed)); var d = randomDoc(&g, guardOn: false); d.euclideousEmitterRatchets = nil
            var old = d; let gi = old.machines.firstIndex { $0.machineID == "gold" }!
            for x in 0..<4 { for p in EuclideousGatePart.allCases { old.machines[gi].paramsA.euclidLines![x][keyPath: EuclideousGateModeKeys.of(p).mode] = nil } }
            let new = sizes.map { strikes(d, $0) }
            for (n, f) in zip(new, sizes) { XCTAssertTrue(same(strikes(old, f), n), "seed \(seed) at \(f): a mode changed what strikes") }
            let first = ends(d, 64)
            for i in 1...2 where same(new[0], new[i]) {
                runs += 1; let other = ends(d, sizes[i]); XCTAssertEqual(Set(first.keys), Set(other.keys))
                for (k, x) in first { let y = other[k] ?? []; XCTAssertEqual(x.count, y.count, "seed \(seed) key \(k)")
                    for (a, b) in zip(x, y) { if let p = a.off, let q = b.off { worst = max(worst, abs(p - q)); compared += 1; if abs(p - q) > 2 { XCTFail("seed \(seed) at \(sizes[i]): \(a) vs \(b)") } } } }
            }
        }
        dbg("BUFFER SIZES: \(compared) note ends compared over \(runs) pairs of runs, largest difference \(worst) sample(s)"); XCTAssertGreaterThan(compared, 5000)
    }

    // MARK: Addendum B.2 — how often the accepted 2.5 limit happens

    /// A new note cut by an AS SAVED note's off that was sent before it existed: its key goes silent inside it, earlier than its own length and its next strike allow.
    private func limitCount(_ old: EuclidLine, _ new: EuclidLine, frames: UInt32, guardOn: Bool, tempo: Double) -> (cut: Int, notes: Int, worst: Double) {
        let n = Self.notes(play(doc([old, new], guardOn: guardOn), beats: 256, frames: frames, tempo: tempo).e.ev, cable: 1), solo = Self.notes(play(doc([EuclidLine(enabled: false), new], guardOn: guardOn), beats: 256, frames: frames, tempo: tempo).e.ev, cable: 1)
        var want: [Int64: [UInt8: Double]] = [:]; for x in solo where x.off != nil { want[x.on, default: [:]][x.pitch] = len(x) }
        var cut = 0, total = 0, worst = 0.0
        for g in Dictionary(grouping: n, by: \.pitch).values { for (i, x) in g.enumerated() where x.off != nil {
            guard let w = want[x.on]?[x.pitch] else { continue }; total += 1
            let next = i + 1 < g.count ? Double(g[i + 1].on - x.on) : .infinity, due = min(w, next)
            if len(x) < due - 2 { cut += 1; worst = max(worst, due - len(x)) }
        } }
        return (cut, total, worst)
    }
    func testHowOftenThe25LimitHappens() {
        for (name, edit) in [("stops 1/16", { (l: inout EuclidLine) in l.riffGateShort = .s16; l.riffGateLong = .s16 }), ("NEXT (the default)", { (_: inout EuclidLine) in }), ("stops 1/16., nudged off the grid", { (l: inout EuclidLine) in l.riffGateShort = .s16d; l.riffGateLong = .s16d; l.offsetFraction = 0.27 }), ("WORST CASE: stops 1/16, 5 % of a step late", { (l: inout EuclidLine) in l.riffGateShort = .s16; l.riffGateLong = .s16; l.offsetFraction = 0.05 })] as [(String, (inout EuclidLine) -> Void)] {
            for t in [93.0, 120, 123, 141] { for f: UInt32 in [64, 256, 1024] {
                let old = F.melodic { $0.pulses = 5; $0.steps = 8; $0.notesOn = false; $0.octave = 0; edit(&$0) }
                let r = limitCount(old, lane(7, 16, rel: (50, 100)), frames: f, guardOn: true, tempo: t)
                dbg("2.5 LIMIT: old lane \(name), \(Int(t)) BPM, \(f) frames: \(r.cut) of \(r.notes) new notes cut, worst by \(Int(r.worst / 48)) ms")
                XCTAssertGreaterThan(r.notes, 300)
            } }
        }
    }

    // MARK: a STACK cell pressed and turned off while playing (Paul 2026-12-22)

    /// A busy lane whose notes ring for seconds: a cell is held for 120 ms and turned off. The edit reaches the engine BEFORE the press is let go (`FourfoldAudioUnit.setEuclideousNotesAuditionLive`): from then on nothing of its rank sounds,
    /// wherever in the step the finger lifts. The other order, 60 ms apart, is the bug: a hit in between strikes it again.
    func testACellTurnedOffStopsSoundingWhenThePressEnds() {
        func stray(editFirst: Bool, _ abs: Bool) -> Int {
            var n = 0
            for phase in 0..<24 {
                func d(_ lit: UInt8) -> PluginState { doc([lane(8, 8, abs: abs ? (5000, 5000) : nil, rel: abs ? nil : (400, 400), stack: true) { $0.riffOutMask = 1; $0.notesOutMask = 1; $0.litNotes = lit }]) }
                let h = Host(d(0b10101)); var m = NoteRollModel(); func go(_ b: Double) { h.run(to: b, frames: 256); m.ingest(h.router.rollRing.drain()) }
                let t = 4 + Double(phase) * 0.021
                go(t); h.audition = 0x100 | 2; go(t + 0.24)
                if editFirst { h.set(d(0b10001)); go(t + 0.36); h.audition = 0 } else { h.audition = 0; go(t + 0.36); h.set(d(0b10001)) }
                let lift = h.beat; go(lift + 0.5); if m.parts[1].contains(where: { $0.rank == 3 && euclideousMixNoteSounds($0, at: h.beat) }) { n += 1 }
            }
            return n
        }
        for abs in [true, false] { XCTAssertEqual(stray(editFirst: true, abs), 0); XCTAssertGreaterThan(stray(editFirst: false, abs), 0, "the rig shows the bug") }
    }
}
