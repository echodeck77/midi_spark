//  HangingNoteTests.swift — two hanging notes in released behaviour, found by the GATE MODES review (2026-12-22): a NEXT hold whose lane's own pool empties while another lane keeps the
//  row running (R6), and an off stamped before its own on (R8). On the real Router.

import XCTest

final class HangingNoteTests: XCTestCase {
    private struct Msg { let t: Int64, cable: UInt8, on: Bool, note: UInt8 }
    private final class Rec: MIDIEmitter { var ev: [Msg] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { if b0 & 0xE0 == 0x80 { ev.append(Msg(t: sampleTime, cable: cable, on: b0 & 0xF0 == 0x90 && b2 > 0, note: b1)) } } }
    private final class Host { var box: SnapshotBox, ts = 0.0, diag = KernelDiag(); let pool = NotePool(), router = Router(), rec = Rec()
        init(_ d: PluginState, keys: [UInt8]) { box = SnapshotBuilder.build(from: d); for k in keys { pool.noteOn(k, velocity: 100, channel: 0) } }
        var beat: Double { ts / 24_000 }
        func window(_ frames: UInt32) { router.process(box: box, pool: pool, playing: true, beatPos: beat, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: frames, forceColumn: 0, out: rec, diag: &diag); ts += Double(frames) }
        func run(to b: Double, frames: UInt32 = 256) { while beat < b { window(frames) } }
        func lift(_ keys: [UInt8]) { for k in keys { pool.noteOff(k) } }
    }
    private func lane(_ edit: (inout EuclidLine) -> Void = { _ in }) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 5, steps: 8, velocityAbsolute: 100, rate: .r1_16, useRiff: true, litNotes: 0b0001_0100, riffOn: true, sourceMode: .midi)
        l.gate = 0.6; l.notesOn = false; l.octave = 1; l.riffOutMask = 0b0001; l.notesOutMask = 0b0010; edit(&l); return l
    }
    private func doc(_ lanes: [EuclidLine], _ edit: (inout PluginState) -> Void = { _ in }) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid); c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 3, 5, 2, 4, 6, 8, 7]); c.paramsA.euclidLines = lanes + (lanes.count..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8; sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc]); edit(&st); return st
    }
    /// The notes left down on `cable`, as sent (time order; equal times keep the order sent).
    private func down(_ r: Rec, _ cable: UInt8) -> Set<UInt8> {
        var d = Set<UInt8>(); for m in r.ev.filter({ $0.cable == cable && $0.t >= 0 }).enumerated().sorted(by: { ($0.element.t, $0.offset) < ($1.element.t, $1.offset) }).map(\.element) { if m.on { d.insert(m.note) } else { d.remove(m.note) } }
        return d
    }
    private let keys: [UInt8] = [60, 64, 67]
    /// MIDI IN and KEY both on; each lane's own SOURCES chips say which it reads.
    private let key: (inout PluginState) -> Void = { $0.euclideousKeyRoot = 0; $0.euclideousKeyType = .naturalMinor; $0.euclideousSourcePlan = SourcePlan(midiOn: true, chordsOn: false, pickOn: false, keyOn: true, midiMode: .add, pickNotes: []) }

    // MARK: R6

    func testANextHoldEndsAtTheLanesNextHitOnceItsPoolIsEmpty() {
        for f: UInt32 in [64, 256, 1024] {
            let one = lane { $0.notesOn = true; $0.poolSrcMask = 0b00001 }, two = lane { $0.poolSrcMask = 0b01000; $0.riffOutMask = 0b0100 }          // lane 1 MIDI IN (riff A, stack B), LONG unset = NEXT; lane 2 KEY (C)
            let h = Host(doc([one, two], key), keys: keys); h.run(to: 4.1, frames: f); XCTAssertFalse(down(h.rec, 1).isEmpty)
            let lifted = Int64(h.ts); h.lift(keys); h.run(to: 12, frames: f)
            XCTAssertEqual(down(h.rec, 1), [], "the riff's last note at \(f)"); XCTAssertEqual(down(h.rec, 2), [], "the stack's at \(f)"); XCTAssertEqual(down(h.rec, 0).subtracting(down(h.rec, 3)), [], "ALL at \(f)")
            let own: [Msg] = h.rec.ev.filter { (m: Msg) -> Bool in m.cable == 1 || m.cable == 2 }
            XCTAssertFalse(own.contains { (m: Msg) -> Bool in m.on && m.t > lifted + 6000 }, "lane 1 has nothing to play")
            // it rings to the next hit, no further: E(5,8) at 1/16 is never more than two steps away
let last: Int64 = own.filter { (m: Msg) -> Bool in m.cable == 1 && !m.on }.map(\.t).max() ?? .max
            XCTAssertLessThanOrEqual(last, lifted + 12_000)
let others: Int = h.rec.ev.filter { (m: Msg) -> Bool in m.cable == 3 && m.on && m.t > lifted }.count
            XCTAssertGreaterThan(others, 15, "lane 2 plays on")
            // the keys again: lane 1 plays again
            for k in keys { h.pool.noteOn(k, velocity: 100, channel: 0) }; let n = h.rec.ev.count; h.run(to: 14, frames: f); XCTAssertTrue(h.rec.ev[n...].contains { $0.cable == 1 && $0.on })
        }
    }
    func testAKeyStillDownKeepsTheLanePlayingItsHolds() {
        // one key left: the lane plays on, and every note still runs to the next (or the repeat's gap before it) — nothing is ended early
        let h = Host(doc([lane { $0.poolSrcMask = 0b00001 }, lane { $0.poolSrcMask = 0b01000; $0.riffOutMask = 0b0100 }], key), keys: keys); h.run(to: 4); h.lift([64, 67]); h.run(to: 8)
        let m: [Msg] = h.rec.ev.filter { (x: Msg) -> Bool in x.cable == 1 && x.t > 100_000 }; XCTAssertGreaterThan(m.count, 12)
        for (a, b) in zip(m, m.dropFirst()) where !a.on && b.on { XCTAssertLessThanOrEqual(b.t - a.t, 400, "a silence before the note at \(b.t)") }
    }

    // MARK: R8

    func testAnOffIsNeverStampedBeforeItsOn() {
        for f: UInt32 in [512, 1024, 2048] {
            var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 4)
            let k = lane { $0.laneMode = .drum; $0.drumNote = 36; $0.drumPool = [38, 40, 42, 44, 46, 48, 50, 52]; $0.octave = 0; $0.pulses = 4; $0.steps = 4; $0.rate = .r1_4 }
            let h = Host(doc([k]) { $0.euclideousEmitterRatchets = em; $0.euclideousNoteSource = .midi }, keys: keys)
            while h.ts + Double(f) <= 6000 { h.window(f) }                      // the second strike, at 6000, falls inside the next buffer
            h.box = SnapshotBuilder.build(from: doc([lane()]) { $0.euclideousNoteSource = .midi }); h.window(f); h.run(to: 2, frames: f)
            XCTAssertTrue(h.rec.ev.contains { $0.cable == 1 && $0.on && $0.note == 36 && $0.t >= 5999 && $0.t <= 6001 }, "the deferred strike did sound"); XCTAssertFalse(down(h.rec, 1).contains(36), "the drum hangs at \(f)")
        }
    }
}
