import XCTest
import Foundation

private final class HoldEmitter: MIDIEmitter {
    struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    private(set) var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2)) }
    var ons: [Ev] { events.filter { $0.status == 0x90 && $0.vel > 0 }.sorted { $0.sample < $1.sample } }
    func ons(cable: UInt8) -> [Ev] { ons.filter { $0.cable == cable } }
    func isOff(_ e: Ev) -> Bool { e.status == 0x80 || (e.status == 0x90 && e.vel == 0) }
    /// Every (cable, note) key: note-ons and note-offs balance (no hung note).
    func unbalanced() -> [String] {
        var bal: [String: Int] = [:]
        for e in events { let k = "\(e.cable)-\(e.note)"; if e.status == 0x90 && e.vel > 0 { bal[k, default: 0] += 1 } else if isOff(e) { bal[k, default: 0] -= 1 } }
        return bal.filter { $0.value != 0 }.map { "\($0.key): \($0.value)" }
    }
}

/// DRUM HOLD AND KIT TRIM ferry (2026-12-10) §5 tests 4–9 on the real Router: the trim in the chain, the main and kit holds, slip,
/// the stopped audition and note-off integrity.
final class DrumHoldEngineTests: XCTestCase {
    private let ranks = [1, 2, 3, 4, 1, 2, 3, 4]
    private let sr = 48_000.0, frames: UInt32 = 512, tempo = 120.0

    private func engineLine() -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.drumPool = [40, 41, 42, 43, 44, 45, 46, 47]
        l.drumPoolLit = [false, true, false, false, false, false, false, false]   // the second drum reads slot 1 (41)
        l.notesOn = true; l.gate = 0.5
        l.riffOutMask = 0b0001; l.notesOutMask = 0b0010   // DRUM → A (cable 1), KIT → B (cable 2)
        l.drumVelLevel = 70; l.drumVelAccent = 100; l.kitVelLevel = 60; l.kitVelAccent = 90; l.drumRiffEvery = .s16; l.kitRiffEvery = .s16
        return l
    }
    private func state(_ l: EuclidLine, emitters: EmitterRatchetSet? = nil) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: ranks)
        c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        st.euclideousEmitterRatchets = emitters
        st.velocityLevels = ranks.map { UInt8($0) }
        return st
    }
    private func holdWord(lane: Int = 0, selector: Int?, note: Int) -> UInt64 {
        guard let s = selector else { return 0 }
        return (0x8000 | (UInt64(s) << 8) | UInt64(note)) << UInt64(lane * 16)
    }
    /// Runs `beats` with the hold word chosen per window from the window's start beat; then stops.
    private func run(_ st: PluginState, beats: Double = 8, hold: (Double) -> UInt64 = { _ in 0 }) -> HoldEmitter {
        let box = SnapshotBuilder.build(from: st)
        let e = HoldEmitter(), router = Router(); var diag = KernelDiag()
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < beats {
            router.process(box: box, pool: NotePool(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, euclideousDrumHoldLive: hold(beatNow()), out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: box, pool: NotePool(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }
    private func sampleOf(beat: Double) -> Int64 { Int64(beat * 60.0 / tempo * sr) }
    /// The KIT walk's velocity at eighth-note hit `i` (1/8 rate ⇒ p = 2i sixteenths), × MIX ÷ 127.
    private func kitVel(_ l: EuclidLine, hit i: Int, trim: Int = 0, mix: Int = 127) -> UInt8 {
        let w = l.kitWalk
        return UInt8(euclideousDrumMixScaled(euclideousKitTrimmedVelocity(w.velocity(column: w.column(positionSixteenths: Double(2 * i), beatsPerBar: 4), ranks: ranks), trim: trim), mix: mix))
    }

    // 4. Chain (engine half): the trim reaches swapped / layered / FILL 2ND notes, MIX VEL scales after it, and the main drum and FILL
    // 3RD are untouched by trims.
    func testTrimInTheChain() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1
        let base = run(state(l))
        var t = l; t.kitTrim = [0, 15, 0, 0, 0, 0, 0, 0]; t.notesVelocity = 64
        let e = run(state(t))
        let seconds = e.ons(cable: 2).filter { $0.note == 41 }
        XCTAssertGreaterThanOrEqual(seconds.count, 15)
        for (i, ev) in seconds.prefix(15).enumerated() { XCTAssertEqual(ev.vel, kitVel(t, hit: i, trim: 15, mix: 64), "layered hit \(i): KIT walk + trim, then MIX VEL") }
        XCTAssertEqual(e.ons(cable: 1), base.ons(cable: 1), "the main drum takes no trim")
        // FILL: 2ND trimmed, MAIN and 3RD not
        var f = engineLine(); f.drumVelLevel = 90; f.drumVelAccent = 90; f.kitVelLevel = 30; f.kitVelAccent = 30; f.fillThird = 49
        f.fillOn = true; f.fillBars = [Bool](repeating: true, count: 8); f.fillDrums = [.main, .second, .third]; f.fillDrumOrder = .run; f.fillHits = .all
        f.kitTrim = [7, -20, 7, 7, 7, 7, 7, 7]
        let fe = run(state(f))
        XCTAssertFalse(fe.ons.filter { $0.note == 41 }.isEmpty)
        XCTAssertTrue(fe.ons.filter { $0.note == 41 }.allSatisfy { $0.vel == 10 }, "FILL 2ND: 30 − 20")
        XCTAssertTrue(fe.ons.filter { $0.note == 36 || $0.note == 49 }.allSatisfy { $0.vel == 90 }, "FILL MAIN / 3RD untrimmed")
        // trim 0 everywhere ⇒ byte-identical
        var z = l; z.kitTrim = [0, 0, 0, 0, 0, 0, 0, 0]
        XCTAssertEqual(run(state(z)).events, base.events)
    }

    // 5. Main hold: scrubbing the main selector across five notes makes each next main-drum hit (riff, ratchet strike, FILL MAIN, ALT)
    // play the note under the finger; no extra notes.
    func testMainHold() {
        let notes = [50, 51, 52, 53, 54]
        // one note per beat, changing a quarter-beat past each beat (between two 1/8 hits — the change lands before the NEXT hit)
        func idx(_ b: Double) -> Int { max(0, min(4, Int((b + 0.75).rounded(.down)))) }
        let scrub: (Double) -> UInt64 = { b in self.holdWord(selector: 0, note: notes[idx(b - 0.5)]) }
        let l = engineLine()
        let base = run(state(l)), held = run(state(l), hold: scrub)
        XCTAssertEqual(held.ons(cable: 1).count, base.ons(cable: 1).count, "no extra notes")
        for ev in held.ons(cable: 1) {
            let beat = Double(ev.sample) / sr * tempo / 60.0
            XCTAssertEqual(Int(ev.note), notes[idx(beat - 0.5)], "hit at beat \(beat) plays the note under the finger")
        }
        XCTAssertEqual(held.ons(cable: 1).map { $0.vel }, base.ons(cable: 1).map { $0.vel }, "the main drum's velocity is unchanged")
        // ratchet strikes
        var r = engineLine(); r.notesOn = false
        var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 3)
        let re = run(state(r, emitters: em), hold: { _ in self.holdWord(selector: 0, note: 60) }).ons(cable: 1)
        XCTAssertGreaterThan(re.count, 20)
        XCTAssertTrue(re.allSatisfy { $0.note == 60 }, "every RATCH strike plays the held note")
        // FILL MAIN
        var f = engineLine(); f.fillOn = true; f.fillBars = [Bool](repeating: true, count: 8); f.fillDrums = [.main]; f.fillDrumOrder = .run; f.fillHits = .all
        let fe = run(state(f), hold: { _ in self.holdWord(selector: 0, note: 61) })
        XCTAssertFalse(fe.ons(cable: 1).isEmpty)
        XCTAssertTrue(fe.ons(cable: 1).allSatisfy { $0.note == 61 }, "FILL MAIN plays the held note")
        // ALT (a VEL override, no NOTE): ALT hits play the held note too; an ALT NOTE override wins over the hold
        var a = engineLine(); a.altUnit = .hit; a.altMainCount = 1; a.altAltCount = 1; a.altRiff = EuclideousAltPart(velOn: true, vel: 33)
        let ae = run(state(a), hold: { _ in self.holdWord(selector: 0, note: 62) }).ons(cable: 1)
        XCTAssertTrue(ae.contains { $0.vel < 40 }, "ALT hits happen (ALT VEL 33 takes MIX VEL's place: ≤ 100 × 33 ÷ 127)")
        XCTAssertTrue(ae.allSatisfy { $0.note == 62 }, "ALT hits play the held note")
        var an = a; an.altRiff = EuclideousAltPart(noteOn: true, note: 70)
        let ane = run(state(an), hold: { _ in self.holdWord(selector: 0, note: 62) }).ons(cable: 1)
        XCTAssertTrue(ane.contains { $0.note == 70 }, "an ALT NOTE override wins")
    }

    // 6. Kit hold: holding kit rank 5 makes every main-drum hit play rank 5's note at its KIT velocity plus trim, on the riff mask's
    // outputs; swapped hits carry on; a layered hit plays rank 5 and its second note; at lift the next hit is exactly as without it.
    func testKitHold() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1; l.kitTrim = [0, 0, 0, 0, 12, 0, 0, 0]
        let base = run(state(l))
        let e = run(state(l), hold: { _ in self.holdWord(selector: 5, note: 44) })
        let mains = e.ons(cable: 1)
        XCTAssertEqual(mains.count, base.ons(cable: 1).count)
        XCTAssertTrue(mains.allSatisfy { $0.note == 44 }, "rank 5's note on the DRUM part's output")
        for (i, ev) in mains.prefix(15).enumerated() { XCTAssertEqual(ev.vel, kitVel(l, hit: i, trim: 12), "hit \(i): KIT walk + rank 5's trim") }
        XCTAssertEqual(e.ons(cable: 2), base.ons(cable: 2), "the layered second notes carry on unchanged, on KIT's output")
        XCTAssertTrue(e.ons.allSatisfy { $0.cable != 3 && $0.cable != 4 })
        // swapped hits carry on: on a SWAP target the second drum plays and the held drum doesn't replace it
        var sw = l; sw.swapMode = .swap; sw.swapOf = 2; sw.swapHits = 1
        let sb = run(state(sw)), se = run(state(sw), hold: { _ in self.holdWord(selector: 5, note: 44) })
        XCTAssertEqual(se.ons(cable: 2), sb.ons(cable: 2), "swapped hits unchanged")
        XCTAssertEqual(se.ons(cable: 1).count, sb.ons(cable: 1).count, "nothing extra")
        // lift at beat 4: every note-on after it is exactly as without the hold
        let lifted = run(state(l), hold: { b in b < 4 ? self.holdWord(selector: 5, note: 44) : 0 })
        let after = sampleOf(beat: 4) + Int64(frames)
        XCTAssertEqual(lifted.ons.filter { $0.sample >= after }, base.ons.filter { $0.sample >= after })
    }

    // 7. Slip: a 4-bar hold on any selector leaves the walks, s, SWAP and COUNT counters and FILL where they'd be without it.
    func testSlip() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .swap; l.swapOf = 3; l.swapHits = 1
        l.drumPoolLit = [true, true, true, false, false, false, false, false]   // s walks three ranks
        l.kitRiffDirection = .reverse; l.drumRiffEvery = .s8
        l.fillOn = true; l.fillBars = [false, false, false, false, false, true, false, false]; l.fillDrums = [.main, .second]; l.fillDrumOrder = .run; l.fillHits = .all
        let beats = 28.0, lift = 16.0   // a 4-bar hold, then 3 bars to compare (with the fill bar among them)
        let base = run(state(l), beats: beats)
        for sel in [0, 3, 8] {
            let e = run(state(l), beats: beats, hold: { b in b < lift ? self.holdWord(selector: sel, note: 60 + sel) : 0 })
            let after = sampleOf(beat: lift) + Int64(frames)
            XCTAssertEqual(e.ons.filter { $0.sample >= after }, base.ons.filter { $0.sample >= after }, "selector \(sel): everything after the lift as without the hold")
            XCTAssertEqual(e.ons(cable: 2).filter { $0.sample < after }, base.ons(cable: 2).filter { $0.sample < after }, "selector \(sel): the second drum's s and counters run untouched under the hold")
        }
    }

    // 8. Stopped: each note change sends one audition note at the velocity in 2.5 and ends the previous one.
    func testStoppedAudition() {
        var l = engineLine(); l.kitTrim = [0, 0, 0, 0, 0, 0, 30, 0]; l.drumVelAccent = 111
        var L = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        XCTAssertEqual(euclideousDrumAuditionVelocity(L, lane: 0, selector: 0), 111, "MAIN at the DRUM MAX")
        XCTAssertEqual(euclideousDrumAuditionVelocity(L, lane: 0, selector: 7), 120, "kit rank 7: KIT MAX 90 + 30")
        L[0].kitTrim = [0, 0, 0, 0, 0, 0, 40, 0]; L[0].kitVelAccent = 100
        XCTAssertEqual(euclideousDrumAuditionVelocity(L, lane: 0, selector: 7), 127)
        let box = SnapshotBuilder.build(from: state(l))
        let e = HoldEmitter(), router = Router(); var diag = KernelDiag()
        var ts = 0.0
        func word(_ seq: Int, _ note: Int, _ vel: Int) -> UInt32 { (UInt32(seq) << 16) | (UInt32(vel) << 7) | UInt32(note) }
        // three changes, 2 windows apart (well inside the 120 ms audition), then let the last ring out
        let script = [word(1, 50, 111), word(1, 50, 111), word(2, 51, 120), word(2, 51, 120), word(3, 52, 90)] + [UInt32](repeating: word(3, 52, 90), count: 20)
        for w in script { router.process(box: box, pool: NotePool(), playing: false, beatPos: 0, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, euclideousKitAudWord: w, out: e, diag: &diag); ts += Double(frames) }
        let a = e.ons(cable: 1)
        XCTAssertEqual(a.map { $0.note }, [50, 51, 52], "one note per change")
        XCTAssertEqual(a.map { $0.vel }, [111, 120, 90])
        for (prev, next) in [(50, 51), (51, 52)] {
            let off = e.events.first { e.isOff($0) && $0.cable == 1 && Int($0.note) == prev }
            let on = a.first { Int($0.note) == next }
            XCTAssertNotNil(off); XCTAssertLessThanOrEqual(off!.sample, on!.sample, "\(prev) ends before \(next) starts")
        }
        XCTAssertTrue(e.unbalanced().isEmpty, "\(e.unbalanced())")
    }

    // 9b. Seeded fuzz (its own RNG stream — PortsStressTests has no DRUM lane, so its pinned fingerprints are untouched): random gates,
    // swap / layer, ratchets, trims and holds that jump selector and note every few windows; every note-on is closed, every note is 0…127,
    // and every velocity 1…127.
    func testHoldFuzzNeverHangsANote() {
        var x: UInt64 = 0x4452_484F_4C44   // "DRHOLD"
        func r(_ n: Int) -> Int { x = x &* 6364136223846793005 &+ 1442695040888963407; return Int((x >> 33) % UInt64(n)) }
        let stops = EuclideousGateStop.allCases
        for seed in 0..<40 {
            var l = engineLine()
            l.drumGateShort = stops[r(stops.count)]; l.drumGateLong = stops[r(stops.count)]
            l.kitGateShort = stops[r(stops.count)]; l.kitGateLong = stops[r(stops.count)]
            l.swapOn = r(2) == 0; l.swapMode = r(2) == 0 ? .layer : .swap; l.swapOf = UInt8(1 + r(3)); l.swapHits = 1
            l.drumPoolLit = (0..<8).map { _ in r(3) == 0 }
            l.kitTrim = (0..<8).map { _ in Int8(r(81) - 40) }
            l.pulses = 1 + r(8)
            var em: EmitterRatchetSet? = nil
            if r(3) == 0 { var e = EmitterRatchetSet(); e[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 2 + r(3)); em = e }
            var plan: [UInt64] = []
            for _ in 0..<200 { plan.append(r(4) == 0 ? 0 : holdWord(selector: r(9), note: r(128))) }
            let e = run(state(l, emitters: em), beats: 10, hold: { b in plan[min(plan.count - 1, Int(b * 8))] })
            XCTAssertTrue(e.unbalanced().isEmpty, "seed \(seed): \(e.unbalanced())")
            XCTAssertTrue(e.ons.allSatisfy { $0.note <= 127 && $0.vel >= 1 && $0.vel <= 127 }, "seed \(seed)")
        }
    }

    // 9. Note-offs: no hung notes after scrubbing ten notes during long gates (NEXT and BAR) on main and kit holds, including at lift.
    func testNoHungNotes() {
        for stop in [EuclideousGateStop.next, .bar] {
            for sel in [0, 4] {
                var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 2; l.swapHits = 1
                l.drumGateShort = stop; l.drumGateLong = stop; l.kitGateShort = stop; l.kitGateLong = stop
                let e = run(state(l), beats: 12, hold: { b in b < 10 ? self.holdWord(selector: sel, note: 60 + Int(b)) : 0 })   // ten notes, lift at beat 10
                XCTAssertTrue(e.unbalanced().isEmpty, "\(stop) selector \(sel): \(e.unbalanced())")
                XCTAssertGreaterThanOrEqual(Set(e.ons(cable: 1).map { $0.note }).count, 10)
            }
        }
    }
}
