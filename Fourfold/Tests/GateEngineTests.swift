//  GateEngineTests.swift — GATE TAB ferry (2026-12-09) §8 tests 7–11 on the real Router: a part's next note ends its last (§2.4), lengths are
//  fixed musical values independent of the lane's rate and FILL (§2.3), the MIN NOTE floor (§2.5), RATCH strike lengths (§2.5), and every edge
//  (stop, mute, solo, mode change) ending held notes — NEXT ones included.

import XCTest

/// GATE FULL RANGE (Paul 2026-12-11): the base for test classes that test a MECHANISM written against the GATE TAB ferry's 1/16 SHORT/LONG (ratchet strikes,
/// hocket clocks, TIE, ALT, the mutation oracle's pins …). Unset gates resolve to 1/16 inside these tests (`euclideousGateLegacyDefaultsForTests`); the real
/// defaults (1/64T / NEXT — every untouched note legato) are proven by `GateTabModelTests.testDefaults`, `GateEngineTests` and the golden harness.
class GateLegacyDefaultsTestCase: XCTestCase {
    override func setUp() { super.setUp(); euclideousGateLegacyDefaultsForTests = true }
    override func tearDown() { euclideousGateLegacyDefaultsForTests = false; super.tearDown() }
}

final class GateEngineTests: XCTestCase {
    private struct Ev { let sample: Int64; let cable: UInt8; let on: Bool; let note: UInt8; let vel: UInt8 }
    /// One sounded note: cable, pitch, on and off sample (off = nil while it still sounds).
    struct Note { let cable: UInt8; let note: UInt8; let on: Int64; var off: Int64? }
    private final class Rec: MIDIEmitter {
        var ev: [Ev] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
            let st = b0 & 0xF0
            guard st == 0x90 || st == 0x80 else { return }
            ev.append(Ev(sample: sampleTime, cable: cable, on: st == 0x90 && b2 > 0, note: b1, vel: b2))
        }
        /// The notes that ENDED while playing (the transport-stop flush stamps its offs outside the timeline; those notes are left out — `allNotes` has them).
        func notes(cable: UInt8? = nil) -> [Note] { allNotes(cable: cable).filter { $0.off == nil || $0.off! >= $0.on } }
        /// Every note, paired on→off in emission order (a restrike's off-then-on at one sample pairs correctly).
        func allNotes(cable: UInt8? = nil) -> [Note] {
            var out: [Note] = [], open: [Int: [Int]] = [:]
            for e in ev where cable == nil || e.cable == cable! {
                let k = Int(e.cable) << 8 | Int(e.note)
                if e.on { open[k, default: []].append(out.count); out.append(Note(cable: e.cable, note: e.note, on: e.sample, off: nil)) }
                else if var l = open[k], !l.isEmpty { out[l.removeFirst()].off = e.sample; open[k] = l }
            }
            return out.sorted { $0.on < $1.on }
        }
    }
    private let sr = 48_000.0

    private func melodic(rate: ArpRate = .r1_8, pulses: Int = 8, steps: Int = 8) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: pulses, steps: steps, velocityAbsolute: 127, rate: rate, useRiff: true, litNotes: 0b0000_0001, riffOn: true, sourceMode: .midi)
        l.gate = 0.4; l.notesOn = true; l.notesGate = 0.4; l.octave = 1; l.notesVelocity = 127
        l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        Self.pinOldGateDefaults(&l)
        return l
    }
    /// GATE FULL RANGE (2026-12-11): these tests pin the mechanics against the GATE TAB ferry's 1/16 SHORT/LONG (the defaults are now 1/64T / NEXT).
    static func pinOldGateDefaults(_ l: inout EuclidLine) {
        l.riffGateShort = .s16; l.riffGateLong = .s16; l.stackGateShort = .s16; l.stackGateLong = .s16
        l.drumGateShort = .s16; l.drumGateLong = .s16; l.kitGateShort = .s16; l.kitGateLong = .s16
    }
    private func drum(rate: ArpRate = .r1_8, pulses: Int = 8, steps: Int = 8) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: pulses, steps: steps, octave: 0, rate: rate, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.swapNote = 38; l.drumPool = [UInt8](repeating: 38, count: 8); l.notesOn = true; l.gate = 0.5
        l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        Self.pinOldGateDefaults(&l)
        return l
    }
    private func state(_ lanes: [EuclidLine], gateGrid: [Int]? = nil, minNoteMs: Int? = nil, ratch: EmitterRatchetSet? = nil) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = lanes + (lanes.count..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        var pl = st.sourcePlanResolved; pl.midiOctaves = .keep; st.euclideousSourcePlan = pl
        st.euclideousEmitterRatchets = ratch
        if let g = gateGrid { st.gateGrid = g.map { UInt8($0) } }
        st.minNoteMs = minNoteMs
        return st
    }
    /// Plays `phases` back to back — each (state, until beat, solo word) — then stops; returns the recorder and the stop's sample.
    private func run(_ phases: [(PluginState, Double, UInt16)], tempo: Double = 120, stop: Bool = true) -> (Rec, Int64) {
        let router = Router(); var diag = KernelDiag(); let e = Rec(); let np = NotePool()
        for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
        let frames: UInt32 = 256
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        for (st, until, solo) in phases {
            let box = SnapshotBuilder.build(from: st)
            while beatNow() < until {
                router.process(box: box, pool: np, playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, euclideousSoloLive: solo, out: e, diag: &diag)
                ts += Double(frames)
            }
        }
        if stop { router.process(box: SnapshotBuilder.build(from: phases.last!.0), pool: np, playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag) }
        return (e, Int64(ts))
    }
    private func samples(beats: Double, tempo: Double = 120) -> Double { beats * 60 / tempo * sr }

    // MARK: 7 — ending

    func testNextNoteEndsTheLast() {
        // RIFF all NEXT: every riff note ends exactly at the riff's next note-on; the stack (1/16) is untouched by the riff's notes
        var l = melodic(); l.riffGateShort = .next; l.riffGateLong = .next
        let e = run([(state([l]), 8, 0)]).0
        let riff = e.notes(cable: 1), stack = e.notes(cable: 2)
        XCTAssertGreaterThan(riff.count, 12)
        for i in 0..<(riff.count - 1) where riff[i].on < riff[riff.count - 1].on {
            let next = riff.first { $0.on > riff[i].on }!
            XCTAssertEqual(riff[i].off, next.on, "riff note \(i) ends at the riff's next note-on")
        }
        XCTAssertGreaterThan(stack.count, 12)
        for n in stack where n.off != nil { XCTAssertEqual(Double(n.off! - n.on), samples(beats: 0.25), accuracy: 3, "the stack keeps its own 1/16 — a riff note never ends it") }
    }

    func testOneHitWithLongNextSustainsThePass() {
        // one hit per 4-beat pass; the gate walk's column 0 is level 4 ⇒ LONG = NEXT ⇒ it rings to the next pass's hit
        var l = melodic(pulses: 1, steps: 8); l.notesOn = false; l.riffGateLong = .next
        let e = run([(state([l]), 12, 0)]).0
        let riff = e.notes(cable: 1)
        XCTAssertGreaterThanOrEqual(riff.count, 3)
        XCTAssertEqual(riff[0].on, 0); XCTAssertEqual(Double(riff[0].off!), samples(beats: 4), accuracy: 3)
        XCTAssertEqual(Double(riff[1].off!), samples(beats: 8), accuracy: 3)
    }

    func testDrumAndKitEndOnlyTheirOwnNotes() {
        var l = drum(); l.drumGateShort = .next; l.drumGateLong = .next; l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1   // DRUM: NEXT; KIT (the layered second drum): default 1/16
        let e = run([(state([l]), 8, 0)]).0
        let d = e.notes(cable: 1), k = e.notes(cable: 2)
        XCTAssertFalse(d.isEmpty); XCTAssertFalse(k.isEmpty)
        // the next DRUM note ends it — the SAME-NOTE GAP (default on) ends a repeat of the same drum ~1.5 buffers early (256-frame windows ⇒ 384 samples)
        for n in d { XCTAssertNotNil(n.off); if let nx = d.first(where: { $0.on > n.on }), let off = n.off { XCTAssertLessThanOrEqual(off, nx.on); XCTAssertGreaterThanOrEqual(off, nx.on - 400) } }
        for n in k where n.off != nil { XCTAssertEqual(Double(n.off! - n.on), samples(beats: 0.25), accuracy: 3, "KIT is not ended by the DRUM part") }
    }

    // MARK: 8 — rate independence

    func testLengthIndependentOfRateAndFill() {
        for rate in [ArpRate.r1_16, .r1_32] {
            var l = melodic(rate: rate, pulses: 1, steps: 8); l.notesOn = false; l.riffGateShort = .s8; l.riffGateLong = .s8
            let riff = run([(state([l]), 8, 0)]).0.notes(cable: 1)
            XCTAssertGreaterThan(riff.count, 1)
            for n in riff where n.off != nil { XCTAssertEqual(Double(n.off! - n.on), samples(beats: 0.5), accuracy: 3, "1/8 on a \(rate) lane") }
        }
        // a FILL bar: each note is 1/8 unless its part's next note ends it first — never scaled by the fill's rate
        var f = drum(pulses: 2, steps: 8); f.drumGateShort = .s8; f.drumGateLong = .s8; f.kitGateShort = .s8; f.kitGateLong = .s8; f.swapOn = true
        f.fillOn = true; f.fillBars = [Bool](repeating: true, count: 8); f.fillPoolSource = [.drum, .kit, .drum, .kit]; f.fillDrumOrder = .alt; f.fillHits = .all   // FILL POOL (2026-12-12): the pool on both sides
        var fs = state([f]); fs.euclideousSameNoteGuard = false   // the SAME-NOTE GAP (on by default) shortens a drum's repeat by its guard gap — that has its own test
        let e = run([(fs, 8, 0)]).0
        for c: UInt8 in [1, 2] {
            let ns = e.notes(cable: c)
            XCTAssertGreaterThan(ns.count, 4, "the fill plays on cable \(c)")
            for n in ns where n.off != nil {
                let len = Double(n.off! - n.on)
                let nextOn = ns.first { $0.on > n.on }.map { Double($0.on - n.on) } ?? .infinity
                XCTAssertEqual(len, min(samples(beats: 0.5), nextOn), accuracy: 3, "fill note on cable \(c) at \(n.on)")
            }
        }
    }

    // MARK: 9 — floor

    func testMinNoteFloorAndChange() {
        var l = melodic(rate: .r1_32, pulses: 1, steps: 8); l.notesOn = false; l.riffGateShort = .s64t; l.riffGateLong = .s64t
        // 1/64T at 200 BPM = 12.5 ms: under a 20 ms MIN NOTE, then 30 ms from beat 4
        let (e, _) = run([(state([l], minNoteMs: 20), 4, 0), (state([l], minNoteMs: 30), 8, 0)], tempo: 200)
        let riff = e.notes(cable: 1)
        XCTAssertGreaterThanOrEqual(riff.count, 6)
        let change = samples(beats: 4, tempo: 200)
        for n in riff where n.off != nil {
            let ms = Double(n.off! - n.on) / sr * 1000
            if Double(n.on) < change - 1 { XCTAssertEqual(ms, 20, accuracy: 0.1) } else if Double(n.on) < change + 256 { continue } else { XCTAssertEqual(ms, 30, accuracy: 0.1, "the change takes effect on the next note") }
        }
        // the default: 10 ms, and 1/64T (12.5 ms) sounds at its own length
        let d = run([(state([l]), 4, 0)], tempo: 200).0.notes(cable: 1)
        for n in d where n.off != nil { XCTAssertEqual(Double(n.off! - n.on) / sr * 1000, 12.5, accuracy: 0.1) }
    }

    // MARK: 10 — RATCH

    func testRatchStrikesKeepSpacingAndEndBeforeTheNext() {
        var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 3)
        for (stop, ms) in [(EuclideousGateStop.bar, 10), (.s64t, 40)] {
            var l = melodic(pulses: 2, steps: 8); l.notesOn = false; l.riffGateShort = stop; l.riffGateLong = stop
            let riff = run([(state([l], minNoteMs: ms, ratch: em), 8, 0)]).0.notes(cable: 1)
            XCTAssertGreaterThan(riff.count, 6)
            let floor = Double(ms) / 1000 * sr
            for (i, n) in riff.enumerated() where n.off != nil {
                let len = Double(n.off! - n.on)
                XCTAssertGreaterThanOrEqual(len, floor - 2, "never under MIN NOTE")
                if i + 1 < riff.count, len > floor + 2 { XCTAssertLessThanOrEqual(n.off!, riff[i + 1].on + 1, "each strike ends by the next (±1 sample of rounding)") }
            }
            // spacing: a hit's 3 strikes are evenly spaced (its 1/8 step ÷ 3)
            let spacing = riff[1].on - riff[0].on, spacing2 = riff[2].on - riff[1].on
            XCTAssertEqual(Double(spacing), Double(spacing2), accuracy: 3)
            XCTAssertEqual(Double(spacing), samples(beats: 0.5) / 3, accuracy: 3)
        }
    }

    // MARK: 11 — note-off integrity

    /// Lane 1 holds a NEXT note (one hit per 16 beats); at beat 2 the edge happens; by beat 3 nothing of lane 1 still sounds.
    private func assertEdgeEnds(_ name: String, after: PluginState, solo: UInt16 = 0) {
        var l = melodic(rate: .r1_4, pulses: 1, steps: 16); l.riffGateShort = .next; l.riffGateLong = .next; l.stackGateShort = .next; l.stackGateLong = .next
        let before = state([l, melodic()])
        let (e, stopAt) = run([(before, 2, 0), (after, 3, solo)], stop: false)
        let held = e.notes().filter { ($0.cable == 1 || $0.cable == 2) && $0.on < Int64(samples(beats: 2)) && $0.off == nil }
        XCTAssertTrue(held.isEmpty, "\(name): \(held.count) lane-1 note(s) still held at \(stopAt)")
    }
    func testEdgesEndHeldNotes() {
        var l = melodic(rate: .r1_4, pulses: 1, steps: 16); l.riffGateShort = .next; l.riffGateLong = .next; l.stackGateShort = .next; l.stackGateLong = .next
        // the hold is real: with no edge it is still sounding at beat 3
        let (e0, _) = run([(state([l, melodic()]), 3, 0)], stop: false)
        XCTAssertFalse(e0.notes(cable: 1).filter { $0.off == nil }.isEmpty, "a NEXT note holds")
        // stop
        let (es, _) = run([(state([l, melodic()]), 2, 0)])
        XCTAssertTrue(es.allNotes().allSatisfy { $0.off != nil }, "stop ends every note, NEXT included")
        // mute (lane mute cells all off), disabled, solo another lane, mode change
        var muted = l; muted.muteCells16 = 0
        assertEdgeEnds("mute", after: state([muted, melodic()]))
        var off = l; off.enabled = false
        assertEdgeEnds("disable", after: state([off, melodic()]))
        assertEdgeEnds("solo", after: state([l, melodic()]), solo: 0x100 | 0b0010)
        var dr = l; dr.laneMode = .drum; dr.drumNote = 36; dr.drumPool = [UInt8](repeating: 38, count: 8)
        assertEdgeEnds("mode change", after: state([dr, melodic()]))
    }

    // MARK: 18 (engine half) — MIX's GATE is gone, MIX's VEL still scales
    /// §5.2: the stored `gate` / `notesGate` no longer set any length (only the gate walks do); MIX VEL (`velocityAbsolute` / `notesVelocity`) still scales every note-on.
    func testMixGateIsInertAndMixVelStillScales() {
        func render(gate: Double, vel: Int) -> Rec {
            var l = melodic(); l.gate = gate; l.notesGate = gate; l.velocityAbsolute = vel; l.notesVelocity = vel
            return run([(state([l]), 8, 0)]).0
        }
        let a = render(gate: 0.4, vel: 127), b = render(gate: 0.9, vel: 127), c = render(gate: 0.4, vel: 64)
        func shape(_ r: Rec) -> [[Int64]] { r.notes().map { [Int64($0.cable), Int64($0.note), $0.on, $0.off ?? -1] } }
        XCTAssertFalse(a.notes().isEmpty)
        XCTAssertEqual(shape(a), shape(b), "MIX GATE 40 % and 90 % play the same lengths — the gate walk decides")
        XCTAssertEqual(shape(a), shape(c), "…and MIX VEL moves no note")
        let va = a.ev.filter { $0.on }.map { Int($0.vel) }, vc = c.ev.filter { $0.on }.map { Int($0.vel) }
        XCTAssertEqual(va.count, vc.count)
        XCTAssertTrue(zip(va, vc).allSatisfy { $0.1 < $0.0 }, "MIX VEL 64 strikes every note softer than 127: \(Array(va.prefix(4))) vs \(Array(vc.prefix(4)))")
    }

    // MARK: adversarial review (2026-12-09) — NEXT holds that nothing ended, and RATCH reaching other outputs

    /// A STRUM spread whose stack length is NEXT: each strummed note is exempt from "the next note ends the last" (a later note of the spread must not end an earlier one),
    /// so it ends at the lane's next hit — it never rings on to the transport stop.
    func testAStrumAtNextEndsAtTheNextHit() {
        var l = melodic(pulses: 2, steps: 8); l.riffOn = false; l.litNotes = 0b0000_0111
        l.notesVoicesChain = [EuclideousVoicesChip(value: .all)]; l.notesSpreadChain = [EuclideousSpreadChip(value: .strum)]
        l.stackGateShort = .next; l.stackGateLong = .next
        let e = run([(state([l], gateGrid: [4, 4, 4, 4, 4, 4, 4, 4]), 8, 0)], stop: false).0
        let stack = e.allNotes(cable: 2).filter { Double($0.on) < samples(beats: 6) }
        XCTAssertGreaterThan(stack.count, 6)
        for n in stack { XCTAssertNotNil(n.off, "a strummed NEXT note at \(n.on) never ended") }
        for n in stack where n.off != nil { XCTAssertLessThanOrEqual(Double(n.off! - n.on), samples(beats: 2) + 3, "…and it ends by the lane's next hit (2 beats on)") }
    }

    /// RATCH on output A only, the riff routed to A and B: the ratchet's repeats are A's alone — B's note still lasts its own length (to the riff's next note), not one ratchet spacing.
    func testARatchetOnOneOutputDoesNotShortenTheOtherOutputs() {
        var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 3)
        var l = melodic(); l.notesOn = false; l.riffOutMask = 0b0011; l.riffGateShort = .s4; l.riffGateLong = .s4
        let e = run([(state([l], ratch: em), 6, 0)]).0
        let b = e.notes(cable: 2)
        XCTAssertGreaterThan(b.count, 6)
        for (i, n) in b.enumerated() where n.off != nil && i + 1 < b.count {
            XCTAssertEqual(n.off!, b[i + 1].on, "output B's note ends at the riff's next note (a 1/4 gate on a 1/8 lane), not at A's next ratchet strike")
        }
        XCTAssertGreaterThan(e.notes(cable: 1).count, b.count, "A ratchets")
    }

    /// A part that stops striking — its row switched off, or the lane's hits taken to 0 — ends its NEXT hold (Paul 2026-12-09), within a window.
    func testAPartThatStopsStrikingEndsItsNextHold() {
        var on = melodic(pulses: 2, steps: 8); on.notesOn = false; on.riffGateShort = .next; on.riffGateLong = .next
        var rowOff = on; rowOff.riffOn = false
        var noHits = on; noHits.pulses = 0
        for (name, off) in [("row off", rowOff), ("hits 0", noHits)] {
            let e = run([(state([on]), 4, 0), (state([off]), 8, 0)], stop: false).0
            let riff = e.allNotes(cable: 1)
            XCTAssertFalse(riff.isEmpty)
            for n in riff {
                guard let off = n.off else { XCTFail("\(name): the NEXT hold struck at \(n.on) still sounds"); continue }
                XCTAssertLessThanOrEqual(Double(off), samples(beats: 4) + 512, "\(name): it ends when the part goes off")
            }
        }
    }

    /// A SHORT/LONG tap at the current stop leaves the line untouched (no undo step, a stored nil stays nil).
    func testATapAtTheCurrentStopChangesNothing() {
        var l = EuclidLine(); let before = l
        euclideousGateApply(&l, part: .riff, long: true, stop: euclideousGateLongDefault)     // GATE FULL RANGE: NEXT
        euclideousGateApply(&l, part: .riff, long: false, stop: euclideousGateShortDefault)   // 1/64T
        XCTAssertEqual(l, before)
        euclideousGateApply(&l, part: .riff, long: true, stop: .s4)
        XCTAssertEqual(l.riffGateLong, .s4); XCTAssertNil(l.riffGateShort)
    }
}
