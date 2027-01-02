//  EmitterGateTests.swift — EMITTER TOGGLES ON THE CONTROLLER (Docs/ferry-controller-toggles.md) §7 tests 2 to 6 on the real Router: the outputs a Controller has put out, and the line they change on.
//  The measure is always the same document played with every emitter in: what an emitter sends on its side of a line must be that, note for note.

import XCTest

/// One instance under a shared host clock.
final class GateRig {
    struct Msg: Equatable { let t: Int64, cable: UInt8, a: UInt8, b: UInt8, c: UInt8
        var isNote: Bool { a & 0xE0 == 0x80 }
        var isOn: Bool { a & 0xF0 == 0x90 && c > 0 }
        var key: Int { Int(cable) << 16 | Int(a & 0x0F) << 8 | Int(b) } }
    final class Rec: MIDIEmitter { var ev: [Msg] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { ev.append(Msg(t: sampleTime, cable: cable, a: b0, b: b1, c: b2)) } }
    let router = Router(), pool = NotePool(), rec = Rec()
    var box: SnapshotBox, diag = KernelDiag(), ts = 0.0, beat0 = 0.0, tempo: Double, word = FourfoldEmitterWord(), playing = true, pads: UInt64 = 0, tap: UInt32 = 0, test: UInt16 = 0, partSolo: UInt16 = 0
    /// (The Router holds a landed scene without owning it: `SnapshotStore` keeps it alive in the app, and this does here.)
    private var kept: [AnyObject] = []
    var staged: FourfoldStagedScene? { didSet { if let staged { kept.append(staged) } } }
    static let sr = 48_000.0
    init(_ doc: PluginState, tempo: Double = 120, keys: [UInt8] = [48, 52, 55, 60, 64, 67]) { box = HardeningCorpus.box(for: doc); self.tempo = tempo; for k in keys { pool.noteOn(k, velocity: 100, channel: 0) } }
    init(box: SnapshotBox, tempo: Double = 120) { self.box = box; self.tempo = tempo; for k: UInt8 in [48, 52, 55, 60, 64, 67] { pool.noteOn(k, velocity: 100, channel: 0) } }
    private var anchor = 0.0                                     // the sample `beat0` is at
    var beat: Double { beat0 + (ts - anchor) * tempo / 60 / Self.sr }
    func jump(to b: Double) { beat0 = b; anchor = ts }
    func sample(of b: Double) -> Int64 { Int64((anchor + (b - beat0) * 60 / tempo * Self.sr + 1e-4).rounded(.down)) }   // (asked for before a stop or a jump)
    func window(_ frames: Int) {
        router.processScenes(staged: staged.map { Unmanaged.passUnretained($0) }, sceneLive: 0, box: box, pool: pool, playing: playing, beatPos: beat, tempo: tempo, beatsPerBar: 4, sampleRate: Self.sr, timestampSample: ts, frameCount: UInt32(frames),
                             euclideousPartSoloLive: partSolo, euclideousTestLive: test, euclideousKitAudWord: tap, euclideousDrumHoldLive: pads, emitterWord: word.packed, out: rec, diag: &diag)
        if !playing { jump(to: beat) }
        ts += Double(frames); if !playing { anchor = ts }
    }
    func run(to b: Double, frames: Int) { while beat < b - 1e-9 { window(frames) } }
    func stop() { playing = false; window(512) }
    private var serial: UInt8 = 0
    func put(_ after: UInt8, at line: Double? = nil, lead: Double = 0) {
        serial = serial == 255 ? 1 : serial + 1
        word = FourfoldEmitterWord(out: FourfoldEmitterSeen(router.gateSeen).out, after: after, line: line, serial: serial, run: UInt8(truncatingIfNeeded: router.gateRun), lead: lead)
    }
    var out: UInt8 { FourfoldEmitterSeen(router.gateSeen).out }

    /// Time order; what is stamped alike keeps the order it was sent in. (A stop's ends are sent "now": −1, at the end.)
    static func sorted(_ e: [Msg]) -> [Msg] { e.map { $0.t == renderSampleImmediate ? Msg(t: .max, cable: $0.cable, a: $0.a, b: $0.b, c: $0.c) : $0 }.enumerated().sorted { ($0.element.t, $0.offset) < ($1.element.t, $1.offset) }.map(\.element) }
    /// The engine rounds a beat to its sample from the buffer it is in: the same beat can come out a sample apart.
    static func near(_ a: [Note], _ b: [Note]) -> Bool { a.count == b.count && zip(a, b).allSatisfy { $0.key == $1.key && $0.vel == $1.vel && abs($0.on - $1.on) <= 1 && abs($0.off - $1.off) <= 1 } }
    struct Note: Equatable { let on: Int64, off: Int64, key: Int, vel: UInt8 }
    /// The notes as a synth hears them: an on, and the end of it (the next off or on of its key).
    static func notes(_ e: [Msg], cable: UInt8) -> [Note] {
        var down: [Int: (Int64, UInt8)] = [:], out: [Note] = []
        for m in sorted(e) where m.cable == cable && m.isNote {
            if let d = down[m.key] { out.append(Note(on: d.0, off: m.t, key: m.key, vel: d.1)); down[m.key] = nil }
            if m.isOn { down[m.key] = (m.t, m.c) }
        }
        for (k, d) in down { out.append(Note(on: d.0, off: -99, key: k, vel: d.1)) }
        return out.sorted { ($0.on, $0.key) < ($1.on, $1.key) }
    }
    /// The same strikes and controllers on one output, to the sample the engine rounds to. Ends that are due together leave in the order of their voices, which another output's notes move, so where two strikes of one key overlap (ratchets do)
    /// its end can be the other's: one such in a run, and never one fewer.
    static func alike(_ x: [Msg], _ y: [Msg], cable: UInt8) -> Bool {
        func part(_ e: [Msg], ends: Bool) -> [Msg] { sorted(e).filter { $0.cable == cable && ($0.isNote && !$0.isOn) == ends }.enumerated().sorted { (Int($0.element.a) << 8 | Int($0.element.b), $0.offset) < (Int($1.element.a) << 8 | Int($1.element.b), $1.offset) }.map(\.element) }
        func same(_ p: Msg, _ q: Msg) -> Bool { guard p.a == q.a, p.b == q.b, p.c == q.c else { return false }; return p.t == q.t || p.t != .max && q.t != .max && abs(p.t - q.t) <= 1 }
        func off(_ a: [Msg], _ b: [Msg]) -> Int { a.count != b.count ? .max : zip(a, b).filter { !same($0, $1) }.count }
        return off(part(x, ends: false), part(y, ends: false)) == 0 && off(part(x, ends: true), part(y, ends: true)) <= 1
    }
    static func hanging(_ e: [Msg]) -> Int { (0..<5).reduce(0) { $0 + notes(e, cable: UInt8($1)).filter { $0.off == -99 }.count } }
}

final class EmitterGateTests: XCTestCase {
    private typealias Rig = GateRig
    private static let early = 48 as Int64                                                          // a millisecond at 48 kHz
    private static func shifted(_ b: SnapshotBox) -> Bool {
        guard let k = b.euclideousParams?.value.kitSnap else { return false }
        for l in 0..<4 { if k.padFeel(l) != 0 || k.riffNudge(l) != 0 || k.stackNudge(l) != 0 { return true } }
        return false
    }
    private static func next(_ l: inout EuclidLine) { let g = EuclideousGateStop.next; l.riffGateShort = g; l.riffGateLong = g; l.stackGateShort = g; l.stackGateLong = g; l.drumGateShort = g; l.drumGateLong = g; l.kitGateShort = g; l.kitGateLong = g }   // held to the part's next hit
    private func each(_ n: Int, _ f: @escaping (Int) -> [String]) -> [String] {
        let lock = NSLock(); var bad: [(Int, String)] = []
        DispatchQueue.concurrentPerform(iterations: n) { i in let b = f(i); if !b.isEmpty { lock.lock(); bad += b.map { (i, $0) }; lock.unlock() } }
        return bad.sorted { $0.0 < $1.0 }.map(\.1)
    }
    private func fail(_ bad: [String], _ what: String, line: UInt = #line) { XCTAssertTrue(bad.isEmpty, "\(what): \(bad.count), the first: \(bad.prefix(4).joined(separator: " // "))", line: line) }

    // MARK: the word

    func testTheWordKeepsEveryBarLineAndIsEmptyWhenNothingIsOut() {
        XCTAssertEqual(FourfoldEmitterWord().packed, 0); XCTAssertEqual(FourfoldEmitterWord(out: 0, after: 0, line: 4, serial: 9, run: 3, lead: 0.2).packed, 0)
        for den in [1.0, 2, 4, 8, 16, 32, 64, 128, 256] { for num in 1...64 { for bar in [1, 2, 7, 333, 20_011] {
            let line = Double(bar) * Double(num) * 4 / den
            guard line < 60_000_000 else { continue }
            let w = FourfoldEmitterWord(out: 0b0101, after: 0b1100, line: line, serial: 255, run: 254, lead: 0.125)
            XCTAssertEqual(FourfoldEmitterWord(w.packed), w)
        } } }
        XCTAssertEqual(FourfoldEmitterWord(FourfoldEmitterWord(out: 1, after: 0).packed), FourfoldEmitterWord(out: 1, after: 0))
        XCTAssertGreaterThanOrEqual(FourfoldEmitterWord(FourfoldEmitterWord(out: 1, lead: 0.1651).packed).lead, 0.1651)
        var m = EuclideousOutputMutes(); m[1].cells16 = 0x0F0F
        XCTAssertEqual(outOutputsIn(m, out: 0), m); XCTAssertTrue(outOutputsIn(m, out: 0b0010)[1].isFullyMuted); XCTAssertEqual(outOutputsIn(m, out: 0b0100)[1], m[1]); XCTAssertEqual(outOutputsIn(m, out: 0b0010)[1].muteUnit, m[1].muteUnit)
    }

    // MARK: test 2 — the line, in every document

    /// A goes out (or comes in) on bar 3 in every document there is: each side of the line is the document's own, every other output is untouched, ALL is the outputs together, and nothing hangs.
    func testEachSideOfTheLineIsTheDocumentsOwn() {
        let docs = EmitterToggleDocs.all, sizes = [64, 256, 1024]
        fail(each(docs.count * 3) { j in
            let (name, doc) = docs[j / 3], frames = sizes[j % 3], tempo = [120.0, 133, 97.3][(j / 3) % 3]
            var d = doc; d.busChannels = [1, 2, 3, 4]
            let box = HardeningCorpus.box(for: d); guard !Self.shifted(box) else { return [] }
            let all = Rig(box: box, tempo: tempo), go = Rig(box: box, tempo: tempo), come = Rig(box: box, tempo: tempo)
            let o = (j / 3) % 4, bit = UInt8(1) << UInt8(o)
            come.put(bit)
            for r in [all, go, come] { r.run(to: 6.2, frames: frames) }
            go.put(bit, at: 8); come.put(0, at: 8)
            let line = all.sample(of: 8), end = line - Self.early, c = UInt8(o + 1)
            for r in [all, go, come] { r.run(to: 12, frames: frames); r.stop() }
            var bad: [String] = []
            func no(_ s: String) { bad.append("\(name) \(frames) \(Character(UnicodeScalar(65 + UInt8(o)))): \(s)") }
            let ref = Rig.notes(all.rec.ev, cable: c), out = Rig.notes(go.rec.ev, cable: c), inn = Rig.notes(come.rec.ev, cable: c)
            let wantOut = ref.filter { $0.on < end }.map { Rig.Note(on: $0.on, off: min($0.off, end), key: $0.key, vel: $0.vel) }
            if !Rig.near(out, wantOut) { let k = zip(out, wantOut).first { $0 != $1 }; no("going out: \(out.count) for \(wantOut.count), \(k.map { "\($0)" } ?? "")") }
            let wantIn = ref.filter { $0.on >= line - 1 }
            // (a key the whole has down across the line, by a part whose note is not this emitter's to play, is let go at another time here: a key's end is the last of those that hold it)
            let across = Set(ref.filter { $0.on < line - 1 && $0.off >= line - 1 }.map(\.key))
            let same = inn.count == wantIn.count && zip(inn, wantIn).allSatisfy { $0.key == $1.key && $0.vel == $1.vel && abs($0.on - $1.on) <= 1 && (abs($0.off - $1.off) <= 1 || across.contains($0.key)) }
            if !same { let k = zip(inn, wantIn).first { $0 != $1 }; no("coming in: \(inn.count) for \(wantIn.count), line \(line), \(k.map { "\($0)" } ?? "")") }
            for (r, w) in [(go, "going out"), (come, "coming in")] {
                for x in 0..<4 where x != o && !Rig.alike(r.rec.ev, all.rec.ev, cable: UInt8(x + 1)) { no("\(w): output \(x) changed") }
                let onsAll = r.rec.ev.filter { $0.cable == 0 && $0.isOn }.count, ons = r.rec.ev.filter { $0.cable > 0 && $0.isOn }.count
                if onsAll != ons { no("\(w): \(onsAll) on ALL for \(ons)") }
                if Rig.hanging(r.rec.ev) != 0 { no("\(w): \(Rig.hanging(r.rec.ev)) hang") }
                if !r.router.quiescent { no("\(w): not quiet after the stop") }
            }
            let t = Rig.sorted(go.rec.ev), u = Rig.sorted(come.rec.ev), ch = UInt8(o)
            if let m = t.first(where: { $0.t >= line && $0.t != .max && ($0.cable == c || $0.cable == 0 && $0.a & 0x0F == ch) }) { no("sent after the line: \(m), line \(line)") }
            if let m = u.first(where: { $0.t < line - 1 && ($0.cable == c || $0.cable == 0 && $0.a & 0x0F == ch) }) { no("sent before the line: \(m)") }
            func ccs(_ e: [Rig.Msg]) -> [Rig.Msg] { e.filter { $0.cable == c && $0.a & 0xF0 == 0xB0 } }
            if ccs(t).filter({ $0.t < line - 1 }) != ccs(Rig.sorted(all.rec.ev)).filter({ $0.t < line - 1 }) { no("the CCs before the line") }
            return bad
        }, "documents")
    }

    // MARK: test 2, 2.4 — two instances on one channel

    private func lane(_ i: Int, _ f: (inout EuclidLine) -> Void) -> EuclidLine { var l = EuclidLine(target: 0, pulses: 8, steps: 16, velocityAbsolute: 100, rate: .r1_16, useRiff: true, riffOn: true); l.notesOn = false; f(&l); return l }
    private func deck(drum: Bool = false, _ edit: (inout PluginState) -> Void = { _ in }, _ f: (inout EuclidLine, Int) -> Void) -> PluginState {
        var s = PluginState.makeInit(); var ls = s.euclideousLinesResolved
        for i in 0..<4 { ls[i].enabled = i == 0; ls[i].riffOn = true; ls[i].notesOn = false; ls[i].riffOutMask = 1; ls[i].notesOutMask = 1; if drum { ls[i].laneMode = .drum; ls[i].drumNote = 36 }; f(&ls[i], i) }
        s.euclideousLines = ls; s.busChannels = [1, 1, 1, 1]; edit(&s); return s
    }
    /// What a synth on that channel hears: every note of the two, merged in time order, `a`'s message last where two are stamped alike (the worst a host can do).
    private func merged(_ a: Rig, _ b: Rig, cable: UInt8) -> [(m: Rig.Msg, first: Bool)] {
        (Rig.sorted(b.rec.ev).filter { $0.cable == cable && $0.isNote }.map { ($0, false) } + Rig.sorted(a.rec.ev).filter { $0.cable == cable && $0.isNote }.map { ($0, true) }).enumerated().sorted { ($0.element.0.t, $0.offset) < ($1.element.0.t, $1.offset) }.map { (m: $0.element.0, first: $0.element.1) }
    }
    /// The hand-over of one document to another copy of it: nothing of `a` after the line, no end of `a`'s after a note of `b`'s on the same key, nothing left down.
    private func handOver(_ name: String, _ d: PluginState, to other: PluginState? = nil, frames: Int, lead: Double, at line: Double = 8) -> (bad: [String], early: Int64, notes: Int) {
        let a = Rig(d), b = Rig(other ?? d), whole = Rig(d); b.put(1)
        for r in [a, b, whole] { r.run(to: line - 1.7, frames: frames) }
        a.put(1, at: line, lead: lead); b.put(0, at: line)
        let at = a.sample(of: line)
        for r in [a, b, whole] { r.run(to: line + 4, frames: frames); r.stop() }
        var bad: [String] = []
        for cable: UInt8 in [0, 1] {
            var down: [UInt8: Bool] = [:]                                                            // the key, and whether it is a's
            for (m, first) in merged(a, b, cable: cable) {
                if m.isOn { down[m.b] = first } else {
                    if first, down[m.b] == false { bad.append("\(name) \(frames): an end of the first's at \(m.t - at) cuts the second's key \(m.b) on cable \(cable)") }
                    down[m.b] = nil
                }
            }
            if !down.isEmpty { bad.append("\(name) \(frames): \(down.count) left down on cable \(cable)") }
            if let m = a.rec.ev.first(where: { $0.cable == cable && $0.t >= at }) { bad.append("\(name) \(frames): the first sends at \(m.t - at)") }
        }
        let bOns = Rig.notes(b.rec.ev, cable: 1), aOns = Rig.notes(a.rec.ev, cable: 1), ref = Rig.notes(whole.rec.ev, cable: 1)
        guard other == nil else { return (bad, (bOns.first?.on ?? at) - at, aOns.count + bOns.count) }
        // every note of the whole is one of the two's, once: what both lack is only what was late, past the line with its beat before it
        func count(_ n: [Rig.Note]) -> [String: Int] { Dictionary(n.map { ("\($0.on) \($0.key)", 1) }, uniquingKeysWith: +) }
        let got = count(aOns + bOns), want = count(ref)
        for (n, k) in got where k > want[n] ?? 0 { bad.append("\(name) \(frames): \(k) for \(want[n] ?? 0) of \(n)") }
        for (n, k) in want where k > got[n] ?? 0 { let t = Int64(n.split(separator: " ")[0])! - at; if t < -Self.early || Double(t) > 0.17 * 24_000 { bad.append("\(name) \(frames): a gap, the note at \(t)") } }
        return (bad, (bOns.first?.on ?? at) - at, aOns.count + bOns.count)
    }
    /// One hit a bar, held to the next.
    private var ringing: PluginState { deck(drum: true) { l, _ in l.pulses = 1; l.steps = 16; l.rate = .r1_4; Self.next(&l) } }
    private var decks: [(name: String, doc: PluginState, lead: Double)] {
        var out: [(String, PluginState, Double)] = []
        func add(_ n: String, drum: Bool = false, lead: Double = 0, _ s: @escaping (inout PluginState) -> Void = { _ in }, _ f: @escaping (inout EuclidLine, Int) -> Void) { out.append((n, deck(drum: drum, s, f), lead)) }
        add("plain") { l, _ in l.pulses = 16; l.steps = 16; l.rate = .r1_16 }
        add("four lanes") { l, i in l.enabled = true; l.pulses = [5, 7, 3, 16][i]; l.steps = [8, 16, 5, 16][i] }
        add("held to the next hit") { l, _ in l.pulses = 3; l.steps = 16; Self.next(&l) }
        add("output ratchet", { var r = EmitterRatchetSet(); r[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 4); $0.euclideousEmitterRatchets = r }) { l, _ in l.pulses = 4; l.steps = 4; l.rate = .r1_4 }
        for f in [-3, -1, 2, 3] { for n in [-20, 0, 20] {
            add("drum FEEL \(f) NUDGE \(n)", drum: true, lead: max(0, -(Double(f) / 24 + Double(n) * 0.002))) { l, _ in l.pulses = 8; l.steps = 8; l.rate = .r1_8; l.drumPadXParam = .feel; l.drumPadXValue = f + 3; l.riffNudge = n; l.stackNudge = n }
        } }
        return out
    }
    func testTwoInstancesHandOverOnOneLine() {
        var earliest: [Int: Int64] = [:]
        for d in decks { for f in [64, 256, 1024] {
            let r = handOver(d.name, d.doc, frames: f, lead: d.lead); XCTAssertEqual(r.bad, []); XCTAssertGreaterThan(r.notes, 3, d.name)
            earliest[f] = min(earliest[f] ?? 0, r.early)
        } }
        // …and from a note that rings to the line to one of the same key that FEEL or NUDGE plays early
        for d in decks where d.name.hasPrefix("drum") { for f in [64, 256, 1024] { XCTAssertEqual(handOver("ringing, to \(d.name)", ringing, to: d.doc, frames: f, lead: d.lead).bad, []) } }
        // §2.4, measured: how long before the line a note coming in sounds: never more than what is left of the buffer before the line
        for f in [64, 256, 1024] { XCTAssertLessThan(earliest[f]!, 0, "FEEL or NUDGE does sound one early at \(f)"); XCTAssertGreaterThanOrEqual(earliest[f]!, -Int64(f) - 1) }
        print("earliest before the line, by buffer:", earliest)
    }
    /// …and it is the lead that saves it: without one, the end a millisecond before the line comes after an early note of the same key.
    func testWithoutTheLeadAnEarlyNoteWouldBeCut() {
        let d = decks.first { $0.name == "drum FEEL -3 NUDGE 0" }!
        XCTAssertFalse(handOver("", ringing, to: d.doc, frames: 1024, lead: 0).bad.isEmpty); XCTAssertEqual(handOver("", ringing, to: d.doc, frames: 1024, lead: d.lead).bad, [])
    }
    /// A chord held for bars ends a millisecond before the line, on its output and on ALL, whatever the others hold on the same channel.
    func testALongChordEndsJustBeforeTheLine() {
        for f in [64, 256, 1024] { for two in [false, true] {
            let d = deck { l, i in l.enabled = i < 2; l.pulses = 1; l.steps = 16; l.rate = .r1_4; Self.next(&l); l.riffOutMask = i == 0 ? 1 : (two ? 2 : 0) }
            let r = Rig(d); r.run(to: 5, frames: f); r.put(1, at: 8); r.run(to: 12, frames: f)
            let at = r.sample(of: 8), own = Rig.notes(r.rec.ev, cable: 1), all = Rig.notes(r.rec.ev, cable: 0)
            XCTAssertTrue(own.allSatisfy { abs($0.off - (at - Self.early)) <= 1 }, "\(own) \(at)"); XCTAssertFalse(own.isEmpty)
            if !two { XCTAssertEqual(all.map(\.off), own.map(\.off)) } else {
                let b = Rig.notes(r.rec.ev, cable: 2); XCTAssertTrue(b.allSatisfy { $0.off == -99 }, "B plays on"); XCTAssertEqual(all.filter { $0.off == -99 }.count, b.count, "…and on ALL") }
        } }
    }
    /// §1.5: taken back before the cut, the cue leaves no trace.
    func testACueTakenBackLeavesNoTrace() {
        for (n, doc) in EmitterToggleDocs.all.prefix(60) { let a = Rig(doc), b = Rig(doc)
            a.run(to: 5, frames: 256); b.run(to: 5, frames: 256); a.put(0b1111, at: 8); a.run(to: 7.5, frames: 256); b.run(to: 7.5, frames: 256); a.put(0); a.run(to: 10, frames: 256); b.run(to: 10, frames: 256)
            XCTAssertEqual(a.rec.ev, b.rec.ev, n) }
    }

    // MARK: test 3

    func testAnOutputIsHeardExactlyWhenItsToggleIsInAndTheSceneLetsIt() {
        func doc(_ mutes: UInt8, _ solos: UInt8, _ plays: UInt8) -> PluginState {
            deck({ s in s.busChannels = [1, 2, 3, 4]; var m = EuclideousOutputMutes(); for o in 0..<4 where mutes >> UInt8(o) & 1 != 0 { m[o].cells16 = 0 }; s.euclideousOutputMutes = m; s.euclideousOutputSoloMask = solos }) { l, i in
                l.enabled = true; l.riffOn = plays >> UInt8(i) & 1 != 0; l.riffOutMask = UInt8(1) << UInt8(i); l.pulses = 4; l.steps = 4 }
        }
        fail(each(4096) { k in
            let m = UInt8(k & 15), s = UInt8(k >> 4 & 15), p = UInt8(k >> 8), box = HardeningCorpus.box(for: doc(m, s, p)); var bad: [String] = []
            for out: UInt8 in 0..<16 {
                let r = Rig(box: box); r.put(out); r.run(to: 0.3, frames: 2048)
                for o in 0..<4 { let b = UInt8(1) << UInt8(o), want = out & b == 0 && m & b == 0 && (s == 0 || s & b != 0) && p & b != 0
                    for c in [(UInt8(o + 1), "own"), (0, "ALL")] { if r.rec.ev.contains(where: { $0.cable == c.0 && $0.isOn && $0.a & 15 == UInt8(o) }) != want { bad.append("out \(out) mutes \(m) solos \(s) plays \(p): \(o) on \(c.1)") } } }
            }
            return bad
        }, "sets")
    }

    // MARK: test 4

    func testACueLandsAtAStopALoopOrAJumpBeforeItsLineAndNeverComesBack() {
        for f in [64, 256, 1024] {
            let d = deck { l, _ in l.pulses = 16; l.steps = 16 }
            func a(_ r: Rig, from: Int64) -> Int { r.rec.ev.filter { $0.cable == 1 && $0.isOn && $0.t >= from }.count }
            // a stop
            var r = Rig(d); r.run(to: 5, frames: f); r.put(1, at: 8); r.run(to: 6, frames: f); XCTAssertEqual(r.out, 0); r.stop(); XCTAssertEqual(r.out, 1, "at the stop")
            r.playing = true; var t = Int64(r.ts); r.run(to: 12, frames: f); XCTAssertEqual(a(r, from: t), 0)
            // a loop back and a jump on, before the line
            for to in [2.0, 30.3] {
                r = Rig(d); r.run(to: 5, frames: f); r.put(1, at: 8); r.run(to: 6, frames: f); r.jump(to: to); t = Int64(r.ts); r.window(f); XCTAssertEqual(r.out, 1, "where it jumped"); r.run(to: to + 3, frames: f); XCTAssertEqual(a(r, from: t), 0)
                r = Rig(d); r.put(1); r.run(to: 5, frames: f); r.put(0, at: 8); r.run(to: 6, frames: f); r.jump(to: to); t = Int64(r.ts); r.run(to: to + 1, frames: f); XCTAssertEqual(a(r, from: t), a({ let w = Rig(d); w.run(to: 6, frames: f); w.ts = Double(t); w.jump(to: to); w.run(to: to + 1, frames: f); return w }(), from: t))
            }
            // a loop back to before a line that has landed
            for (was, after) in [(UInt8(0), UInt8(1)), (1, 0)] {
                r = Rig(d); r.put(was); r.run(to: 5, frames: f); r.put(after, at: 8); r.run(to: 9, frames: f); XCTAssertEqual(r.out, after)
                r.jump(to: 4); t = Int64(r.ts); r.run(to: 7.9, frames: f); XCTAssertEqual(r.out, after); XCTAssertEqual(a(r, from: t) > 0, after == 0, "the old side of the line never comes back"); r.run(to: 9, frames: f); XCTAssertEqual(r.out, after)
            }
        }
    }

    // MARK: test 5

    func testAnEmitterThatIsOutSendsNothingWhateverHappens() {
        let docs = EmitterToggleDocs.all.map(\.doc)
        fail(each(8) { n in
            var g = UInt64(n + 1) &* 0x9E3779B97F4A7C15
            func rnd(_ k: Int) -> Int { g ^= g << 13; g ^= g >> 7; g ^= g << 17; return Int(g % UInt64(k)) }
            var d = docs[rnd(docs.count)], bad: [String] = []; d.busChannels = [1, 2, 3, 4]
            let r = Rig(d, tempo: [90.0, 120, 174][n % 3]), o = n % 4, bit = UInt8(1) << UInt8(o); var load = 0
            func newBox(_ loaded: Bool) { d.busChannels = [1, 2, 3, 4]; load += loaded ? 1 : 0; r.box = HardeningCorpus.box(for: d, documentLoad: load) }
            r.put(bit); var heard = 0
            for step in 0..<1250 {
                switch rnd(12) {
                case 0: d = docs[rnd(docs.count)]; newBox(true)
                case 1, 2: let x = docs[rnd(docs.count)]; d.euclideousLines = x.euclideousLinesResolved; newBox(false)
                case 3: d.euclideousEmitterCCs = docs[rnd(docs.count)].euclideousEmitterCCs; newBox(false)
                case 4: var m = EuclideousOutputMutes(); for i in 0..<4 { m[i].cells16 = [0, 0xFFFF, 0xFFFF, 0x0F0F][rnd(4)] }; d.euclideousOutputMutes = m; d.euclideousOutputSoloMask = UInt8(rnd(16)); newBox(false)
                case 5: r.jump(to: Double(rnd(64)) / 4)
                case 6: r.jump(to: max(0, r.beat - Double(1 + rnd(16))))
                case 7: r.stop(); r.playing = true
                case 8: let x = docs[rnd(docs.count)]; r.staged = FourfoldStagedScene(token: UInt64(step + 1), box: HardeningCorpus.box(for: { var y = x; y.busChannels = [1, 2, 3, 4]; return y }(), sceneToken: UInt64(step + 1)), landingBeat: (r.beat * 4).rounded(.up) / 4, lateOK: true, conditional: false, rev: 0, freshLanes: 0x0F)
                case 9: r.put(bit | UInt8(rnd(16)), at: (r.beat / 2 + 1).rounded(.down) * 2)                 // the others come and go
                case 10: r.tempo = Double(60 + rnd(140)); r.jump(to: r.beat)
                default: break
                }
                let from = r.rec.ev.count
                for _ in 0..<(1 + rnd(12)) { r.window([64, 256, 511, 1024][rnd(4)]) }
                for m in r.rec.ev[from...] where m.cable == UInt8(o + 1) || m.cable == 0 && m.a & 15 == UInt8(o) { if bad.count < 3 { bad.append("seed \(n) step \(step): \(m)") } }
                heard += r.rec.ev.count - from
            }
            r.stop(); if !r.router.quiescent || GateRig.hanging(r.rec.ev) != 0 { bad.append("seed \(n): \(GateRig.hanging(r.rec.ev)) hang") }
            if heard < 3000 { bad.append("seed \(n): only \(heard) messages") }
            return bad
        }, "an output that is out")
    }
    /// §2.5: the next hit after coming back sets the CC, the same value again included, and the ramp stops at the line.
    func testTheCCsStopAtTheLineAndTheNextHitSetsThem() {
        let docs = EmitterToggleDocs.all.filter { $0.name.hasPrefix("as-saved-cc/") }, lock = NSLock(); var seen = 0
        fail(each(docs.count * 2) { j in
            let (n, doc) = docs[j / 2], f = [64, 1024][j % 2], o = (j / 2) % 4, c = UInt8(o + 1), whole = Rig(doc), r = Rig(doc); var bad: [String] = []
            for x in [whole, r] { x.run(to: 2.5, frames: f) }; r.put(UInt8(1) << UInt8(o), at: 4); for x in [whole, r] { x.run(to: 9, frames: f) }; r.put(0, at: 12); for x in [whole, r] { x.run(to: 20, frames: f) }
            func cc(_ x: Rig) -> [Rig.Msg] { Rig.sorted(x.rec.ev).filter { $0.cable == c && $0.a & 0xF0 == 0xB0 } }
            let w = cc(whole), g = cc(r), a = r.sample(of: 4) - 1, b = r.sample(of: 12) - 1
            let was = w.filter { $0.t < a }, now = g.filter { $0.t < a }
            if was != now { bad.append("\(n) \(f) \(o): before the line \(now.count) for \(was.count), \(zip(now, was).first { $0 != $1 }.map { "\($0)" } ?? "the last \(String(describing: now.last)) \(String(describing: was.last)), line \(a + 1)")") }
            if let m = g.first(where: { $0.t > a && $0.t < b }) { bad.append("\(n) \(f) \(o): \(m) while out, \(a + 1) to \(b + 1)") }
            // (the value each controller ends at is the whole's: the next hit set it)
            let late = Set(w.filter { $0.t > b + 24_000 }.map(\.b))
            for k in late { if g.last(where: { $0.b == k })?.c != w.last(where: { $0.b == k })?.c { bad.append("\(n) \(f) \(o): controller \(k) ends at \(String(describing: g.last { $0.b == k }?.c))") } }
            lock.lock(); seen += late.count; lock.unlock()
            return bad
        }, "controllers")
        XCTAssertGreaterThan(seen, 10)
    }

    // MARK: test 6

    /// A scene landing on the very line a cue lands on, and under an emitter that is out: the emitter's side of the line is the scene's own.
    func testASceneLandingOnTheSameLineAndUnderAnEmitterThatIsOut() {
        let docs = EmitterToggleDocs.all, sizes = [64, 256, 1024]
        fail(each(docs.count) { i in
            var x = docs[i].doc, y = docs[(i * 7 + 3) % docs.count].doc; x.busChannels = [1, 2, 3, 4]; y.busChannels = [1, 2, 3, 4]
            let box = HardeningCorpus.box(for: x), next = HardeningCorpus.box(for: y, sceneToken: 1), f = sizes[i % 3], o = i % 4, bit = UInt8(1) << UInt8(o), c = UInt8(o + 1)
            guard !Self.shifted(box), !Self.shifted(next) else { return [] }
            func rig() -> Rig { let r = Rig(box: box); r.staged = FourfoldStagedScene(token: 1, box: next, landingBeat: 8, lateOK: true, conditional: false, rev: 0, freshLanes: 0x0F); return r }
            let whole = rig(), go = rig(), come = rig(), under = rig(); come.put(bit); under.put(bit)
            for r in [whole, go, come, under] { r.run(to: 6, frames: f) }; go.put(bit, at: 8); come.put(0, at: 8)
            let at = whole.sample(of: 8)
            for r in [whole, go, come, under] { r.run(to: 12, frames: f); r.stop() }
            let ref = Rig.notes(whole.rec.ev, cable: c); var bad: [String] = []
            func ons(_ r: Rig) -> [String] { Rig.notes(r.rec.ev, cable: c).map { "\($0.on) \($0.key) \($0.vel)" } }
            if ons(go) != ref.filter({ $0.on < at - Self.early }).map({ "\($0.on) \($0.key) \($0.vel)" }) { bad.append("\(docs[i].name): going out \(ons(go).count)") }
            if ons(come) != ref.filter({ $0.on >= at - 1 }).map({ "\($0.on) \($0.key) \($0.vel)" }) { bad.append("\(docs[i].name): coming in \(ons(come).count)") }
            if under.rec.ev.contains(where: { $0.cable == c }) { bad.append("\(docs[i].name): heard though out") }
            for r in [go, come, under] { if Rig.hanging(r.rec.ev) != 0 || !r.router.quiescent { bad.append("\(docs[i].name): hangs") } }
            return bad
        }, "scenes")
    }

    /// A REVERT and a preset go out at once, as a whole document: here in the very buffer a cue's line is in, and under an emitter that is out. The old document has the beats before that buffer; what the emitter sends is on its side of the line.
    func testARevertAndAPresetInTheBufferOfTheLine() {
        let docs = EmitterToggleDocs.all
        fail(each(docs.count) { i in
            var x = docs[i].doc, y = docs[(i * 5 + 1) % docs.count].doc; x.busChannels = [1, 2, 3, 4]; y.busChannels = [1, 2, 3, 4]
            let preset = i % 2 == 0, box = HardeningCorpus.box(for: x), next = HardeningCorpus.box(for: y, documentLoad: preset ? 1 : 0), f = [64, 256, 1024][i % 3], o = i % 4, bit = UInt8(1) << UInt8(o), c = UInt8(o + 1)
            guard !Self.shifted(box), !Self.shifted(next) else { return [] }
            let whole = Rig(box: box), go = Rig(box: box), come = Rig(box: box), under = Rig(box: box); come.put(bit); under.put(bit)
            for r in [whole, go, come, under] { r.run(to: 6, frames: f) }; go.put(bit, at: 8); come.put(0, at: 8)
            let at = whole.sample(of: 8)
            for r in [whole, go, come, under] { while Int64(r.ts) + Int64(f) <= at - 48 { r.window(f) }; r.box = next; r.run(to: 12, frames: f); r.stop() }
            var bad: [String] = []; let n = docs[i].name
            func ons(_ r: Rig) -> [String] { Rig.notes(r.rec.ev, cable: c).map { "\($0.on) \($0.key) \($0.vel)" } }
            let ref = Rig.notes(whole.rec.ev, cable: c)
            if ons(go) != ref.filter({ $0.on < at - Self.early }).map({ "\($0.on) \($0.key) \($0.vel)" }) { bad.append("\(n) \(f): going out \(ons(go).count)") }
            if ons(come) != ref.filter({ $0.on >= at - 1 }).map({ "\($0.on) \($0.key) \($0.vel)" }) { bad.append("\(n) \(f): coming in \(ons(come).count)") }
            if under.rec.ev.contains(where: { $0.cable == c }) { bad.append("\(n): heard though out") }
            for r in [go, come, under] { if Rig.hanging(r.rec.ev) != 0 || !r.router.quiescent { bad.append("\(n): hangs") } }
            return bad
        }, "reverts and presets")
    }
    /// §2.6: a pad held while it plays, a pad or key tapped while stopped, and POOL's TEST: nothing on an emitter that is out, everything as before on the others.
    func testAHeldPadAndEveryPreviewAreSilentOnAnEmitterThatIsOut() {
        let d = deck(drum: true, { $0.busChannels = [1, 2, 3, 4] }) { l, _ in l.pulses = 8; l.steps = 16; l.riffOutMask = 0b0011; l.notesOutMask = 0b0011 }
        func sent(_ out: UInt8, _ set: (Rig) -> Void, playing: Bool) -> [Int] {
            let r = Rig(d); r.playing = playing; if out != 0 { r.put(out) }; r.window(256); let n = r.rec.ev.count; set(r)
            if playing { r.run(to: 4, frames: 256) } else { for _ in 0..<200 { r.window(256) } }
            return (0..<5).map { c in r.rec.ev[n...].filter { $0.cable == UInt8(c) && $0.isOn }.count }
        }
        let ways: [(String, Bool, (Rig) -> Void)] = [("held", true, { $0.pads = 0x8000 | 36 }), ("tapped", false, { $0.tap = 1 << 16 | 100 << 7 | 40 }), ("TEST", true, { $0.test = 0x100 })]
        for (n, playing, set) in ways {
            let all = sent(0, set, playing: playing), one = sent(1, set, playing: playing), both = sent(3, set, playing: playing)
            XCTAssertGreaterThan(all[1], 0, n); XCTAssertEqual(all[0], all[1] + all[2], n)
            XCTAssertEqual(one, [all[2], 0, all[2], 0, 0], n); XCTAssertEqual(both, [0, 0, 0, 0, 0], n)
        }
    }

    // MARK: the review of 2027-01-02: what it found, and what these tests could not see

    /// §2.2, with hits close enough for one from before the line to be due after it: it is nobody's. And nothing else may be missing: a note is excused by its own beat, never by when it sounds.
    func testALateNoteOfTheFirstsIsNobodysAndNothingElseIsMissing() {
        var crossed = 0
        for fast in [true, false] { let name = fast ? "1/32" : "1/8"; for feel in [-3, 2, 3] { for nudge in [-20, 0, 20] {
            let doc = deck(drum: true) { l, _ in l.pulses = 8; l.steps = 8; l.rate = fast ? .r1_32 : .r1_8; l.drumPadXParam = .feel; l.drumPadXValue = feel + 3; l.riffNudge = nudge; l.stackNudge = nudge }
            for f in [64, 256, 1024] { for tempo in [120.0, 133] { for line in [8.0, 12] {
                let n = "\(name) FEEL \(feel) NUDGE \(nudge), \(f) at \(tempo)", shift = Double(nudge) / 1000 * tempo / 60 + Double(feel) / 24, perBeat = 48_000 * 60 / tempo
                let a = Rig(doc, tempo: tempo), b = Rig(doc, tempo: tempo), whole = Rig(doc, tempo: tempo); b.put(1)
                for r in [a, b, whole] { r.run(to: line - 1.7, frames: f) }; a.put(1, at: line, lead: max(0, -shift)); b.put(0, at: line); let at = a.sample(of: line)
                for r in [a, b, whole] { r.run(to: line + 4, frames: f); r.stop() }
                let first = Rig.notes(a.rec.ev, cable: 1), second = Rig.notes(b.rec.ev, cable: 1), all = Rig.notes(whole.rec.ev, cable: 1)
                func isAfter(_ t: Int64) -> Bool { Double(t - at) >= max(0, shift) * perBeat - 2 }
                func has(_ n: [Rig.Note], _ x: Rig.Note) -> Bool { for y in n where y.key == x.key && abs(y.on - x.on) <= 1 { return true }; return false }
                let missing: [Int64] = all.filter { isAfter($0.on) && !has(second, $0) }.map(\.on), tooLate: [Int64] = first.filter { $0.on >= at }.map(\.on), notIts: [Int64] = second.filter { $0.on >= at && !isAfter($0.on) }.map(\.on)
                XCTAssertEqual(missing, [], "\(n): missing, the line at \(at)"); XCTAssertEqual(tooLate, [], "\(n): the first's, after the line at \(at)"); XCTAssertEqual(notIts, [], "\(n): the first's late note, by the second, the line at \(at)")
                if all.contains(where: { $0.on >= at && !isAfter($0.on) }) { crossed += 1 }
            } } }
        } } }
        XCTAssertGreaterThan(crossed, 20, "late notes do cross the line here")
    }
    /// Test 2 on the documents themselves, fills, ALT and ratchets among them: one copy hands over to another.
    func testDocumentsHandOverWhole() {
        let docs = EmitterToggleDocs.all.enumerated().filter { i, x in i % 3 == 0 || x.doc.euclideousLinesResolved.contains { $0.fillOn == true } }.map(\.element), lock = NSLock(); var sounding = 0, filled = 0
        fail(each(docs.count) { i in
            var d = docs[i].doc; d.busChannels = [1, 1, 1, 1]; var l = d.euclideousLinesResolved; for k in 0..<4 { l[k].riffOutMask = l[k].riffOutMaskResolved(lane: k) == 0 ? 0 : 1; l[k].notesOutMask = l[k].notesOutMaskResolved(lane: k) == 0 ? 0 : 1 }; d.euclideousLines = l
            let box = HardeningCorpus.box(for: d), f = [64, 256, 1024][i % 3]; guard !Self.shifted(box) else { return [] }
            let a = Rig(box: box), b = Rig(box: box), whole = Rig(box: box); b.put(1)
            for r in [a, b, whole] { r.run(to: 6.3, frames: f) }; a.put(1, at: 8); b.put(0, at: 8); let at = a.sample(of: 8); for r in [a, b, whole] { r.run(to: 12, frames: f); r.stop() }
            func k(_ n: [Rig.Note]) -> [String] { n.map { "\($0.key) \($0.on)" }.sorted() }
            let all = Rig.notes(whole.rec.ev, cable: 1), got = k(Rig.notes(a.rec.ev, cable: 1) + Rig.notes(b.rec.ev, cable: 1)), want = k(all.filter { $0.on < at - 48 || $0.on >= at - 1 })
            if all.contains(where: { $0.on < at }), all.contains(where: { $0.on >= at }) { lock.lock(); sounding += 1; if d.euclideousLinesResolved.contains(where: { $0.fillOn == true }) { filled += 1 }; lock.unlock() }
            return got == want ? [] : ["\(docs[i].name) \(f): \(got.count) for \(want.count)"]
        }, "documents handed over")
        XCTAssertGreaterThan(sounding, 120); XCTAssertGreaterThan(filled, 10)
    }
    private func ccDeck(_ c: EmitterCC?, mute: Bool = false) -> PluginState {
        deck({ s in s.busChannels = [1, 2, 3, 4]; var set = EmitterCCSet(); if let c { set[0] = c }; s.euclideousEmitterCCs = set; if mute { var m = EuclideousOutputMutes(); m[0].cells16 = 0; s.euclideousOutputMutes = m } }) { l, _ in l.pulses = 4; l.steps = 4; l.rate = .r1_4 }
    }
    private func ccs(_ r: Rig, from: Int64, to: Int64) -> [Rig.Msg] { Rig.sorted(r.rec.ev).filter { $0.cable == 1 && $0.a & 0xF0 == 0xB0 && $0.t >= from && $0.t < to } }
    /// §2.5: the first hit after the line sends its whole shape, wherever the line is in the buffer: on its very edge the hit was forgotten, and the CC stood at HIGH for a beat.
    func testTheFirstHitAfterComingInSendsItsWholeShape() {
        for f in [64, 128, 256, 512, 1024] { for tempo in [100.0, 120, 125, 133] {
            let doc = ccDeck(EmitterCC(on: true, ccNumber: 20)), whole = Rig(doc, tempo: tempo), r = Rig(doc, tempo: tempo); for x in [whole, r] { x.run(to: 2, frames: f) }; r.put(1, at: 4); for x in [whole, r] { x.run(to: 6, frames: f) }
            for bar in 2..<12 {
                let line = Double(bar * 4); r.put(bar % 2 == 0 ? 0 : 1, at: line); for x in [whole, r] { x.run(to: line + 2, frames: f) }; guard bar % 2 == 0 else { continue }
                let a = r.sample(of: line) - 2, b = r.sample(of: line + 1) - 2, got = ccs(r, from: a, to: b), want = ccs(whole, from: a, to: b)
                XCTAssertGreaterThan(want.count, 5); XCTAssertEqual(got.map(\.c), want.map(\.c), "\(f) at \(tempo), bar \(bar)")
            }
        } }
    }
    /// …and a value it has sent before is sent again: another deck may have moved the controller meanwhile.
    func testTheFirstHitAfterComingInSendsTheSameValueAgain() {
        for f in [64, 256, 1024] { let r = Rig(ccDeck(EmitterCC(on: true, ccNumber: 20, high: 100, low: 5, hold: 100, ramp: 0))); r.run(to: 2.5, frames: f); r.put(1, at: 4); r.run(to: 9, frames: f); r.put(0, at: 12); r.run(to: 15, frames: f)
            XCTAssertEqual(ccs(r, from: 0, to: 48_000).map(\.c), [100]); XCTAssertEqual(ccs(r, from: r.sample(of: 4) - 1, to: .max).map { [Int64($0.c), ($0.t - r.sample(of: 12)).magnitude <= 1 ? 0 : $0.t] }, [[100, 0]], "\(f)") }
    }
    /// A slot switched off and on again under an emitter that is out owes nothing any more: its next hit sets the CC, and no LOW comes after it.
    func testASlotSwitchedOffAndOnWhileOutSendsItsHitOnly() {
        let on = EmitterCC(on: true, ccNumber: 20, high: 100, low: 5, hold: 100, ramp: 0); var off = on; off.on = false
        for f in [64, 256, 1024] { for back in [true, false] {
            let r = Rig(ccDeck(on)); r.run(to: 2.5, frames: f); r.put(1, at: 4); r.run(to: 5, frames: f); r.box = HardeningCorpus.box(for: ccDeck(off)); r.run(to: 7, frames: f); if back { r.box = HardeningCorpus.box(for: ccDeck(on)) }
            r.run(to: 9, frames: f); r.put(0, at: 12); r.run(to: 15, frames: f); XCTAssertEqual(ccs(r, from: r.sample(of: 4) - 1, to: .max).map(\.c), back ? [100] : [5], "\(f)")
        } }
    }
    /// §2.5, "LOW included, at the landing": a scene on the very line that mutes the output, or switches its slot off, makes an emitter going out send nothing there.
    func testASceneOnTheLineMakesAnEmitterGoingOutSendNothing() {
        let on = EmitterCC(on: true, ccNumber: 20, high: 100, low: 5, hold: 100, ramp: 0); var off = on; off.on = false
        for next in [ccDeck(on, mute: true), ccDeck(off)] { for tempo in [97.3, 120, 127, 133] { for f in [64, 256, 1024] {
            let r = Rig(ccDeck(on), tempo: tempo); r.staged = FourfoldStagedScene(token: 1, box: HardeningCorpus.box(for: next, sceneToken: 1), landingBeat: 8, lateOK: true, conditional: false, rev: 0, freshLanes: 0x0F)
            r.run(to: 6, frames: f); r.put(1, at: 8); r.run(to: 12, frames: f); XCTAssertEqual(ccs(r, from: r.sample(of: 8) - 1, to: .max), [], "\(f) at \(tempo)")
        } } }
    }
    /// §3.3: a jump lands a cue, but a clock put right by a hair, or a buffer left out, is no jump: it waits for its line.
    func testASlipOfTheBeatIsNoJump() {
        let doc = deck({ $0.busChannels = [1, 2, 3, 4] }) { l, _ in l.pulses = 4; l.steps = 4; l.rate = .r1_16 }
        for f in [64, 256, 1024] { let buffer = Double(f) / 24_000
            for slip in [0.002, -0.002, buffer, -buffer, 1.9 * buffer] { let r = Rig(doc); r.run(to: 5, frames: f); r.put(1, at: 8); r.run(to: 6.1, frames: f); r.jump(to: r.beat + slip); r.run(to: 7.9, frames: f); XCTAssertEqual(r.out, 0, "\(f), \(slip)"); r.run(to: 8.1, frames: f); XCTAssertEqual(r.out, 1)
                XCTAssertEqual(r.rec.ev.filter { $0.cable == 1 && $0.isOn && $0.t >= r.sample(of: 8) - 1 }.count, 0) }
            for jump in [1.0, -1, -4] { let r = Rig(doc); r.run(to: 5, frames: f); r.put(1, at: 8); r.run(to: 6.1, frames: f); r.jump(to: r.beat + jump); r.window(f); XCTAssertEqual(r.out, 1, "\(f), \(jump): it lands there") } }
    }
    /// A loop of the reel keeps to the same line: the downbeat of one going out is not struck, the downbeat of one coming in is, wherever the line is in the buffer; what rings ends before it.
    func testALoopOfTheReelChangesSideOnTheLine() {
        for f in [64, 256, 1024, 1000] { for going in [true, false] {
            let d = deck({ $0.busChannels = [1, 2, 3, 4] }) { l, i in l.enabled = i < 2; l.riffOutMask = UInt8(1) << UInt8(i); l.notesOutMask = l.riffOutMask; l.pulses = 4; l.steps = 4; l.rate = .r1_4; Self.next(&l) }
            let h = KernelHostTests.KernelHarness(HardeningCorpus.box(for: d)); h.render(512, midi: [60, 64, 67].map { (0, UInt8(0), [0x90, $0, 100]) })
            func beat() -> Double { (h.sampleTime - h.baseSample) * h.tempo / 60 / h.sr }
            func play(_ b: Double) { while beat() < b - 1e-9 { h.render(f) } }
            func put(_ out: UInt8, _ after: UInt8, _ line: Double?, _ serial: UInt8) { h.kernel.setEmitterWord(.init(out: out, after: after, line: line, serial: serial, run: UInt8(truncatingIfNeeded: h.kernel.emitterRun()))) }
            play(18); let c = h.kernel.tape.loopContent(from: 4 * 960, to: 8 * 960, until: 16 * 960); XCTAssertTrue(h.kernel.looper.ask(.show, c.events, start: 4, span: 4)); play(30); XCTAssertTrue(h.kernel.looper.report().looping)
            if !going { put(1, 1, nil, 1) }; play(33); h.events = []; put(going ? 0 : 1, going ? 1 : 0, 36, 2); play(42)
            let at = Int64(h.baseSample + 36 * 24_000), n = "\(f), \(going ? "going out" : "coming in")"
            func ons(_ cable: UInt8) -> [Int] { h.events.filter { $0.cable == cable && $0.b0 & 0xF0 == 0x90 && $0.b2 > 0 }.map { Int((Double($0.sample - at) / 24_000).rounded()) }.filter { (-2...5).contains($0) } }
            XCTAssertEqual(Set(ons(1)), going ? [-2, -1] : [0, 1, 2, 3, 4, 5], n); XCTAssertEqual(Set(ons(2)), Set(-2...5), "\(n): B plays on")
            let own = h.events.filter { $0.cable == 1 && $0.b0 & 0xE0 == 0x80 }, ends = own.filter { $0.b0 & 0xF0 == 0x80 || $0.b2 == 0 }
            if going { XCTAssertEqual(ends.map(\.sample).max(), at - Self.early, "\(n): what rings ends a millisecond before the line"); XCTAssertEqual(ends.count, own.count - ends.count + (own.first.map { $0.b0 & 0xF0 == 0x80 } ?? false ? Set(ends.filter { $0.sample <= own.first!.sample }.map(\.b1)).count : 0), "\(n): none left down") }
        } }
    }
}
