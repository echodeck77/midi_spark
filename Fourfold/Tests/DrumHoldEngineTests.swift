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
    private func run(_ st: PluginState, beats: Double = 8, router: Router = Router(), hold: (Double) -> UInt64 = { _ in 0 }) -> HoldEmitter {
        let box = SnapshotBuilder.build(from: st)
        let e = HoldEmitter(); var diag = KernelDiag()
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

    // 4. Chain (engine half): the trim reaches swapped / layered notes, MIX VEL scales after it, and the main drum is untouched by trims.
    // FILL POOL §2.5 (2026-12-12) replaces "FILL 2ND trimmed": a fill's pool notes take NO kit trim, even one that shares a kit rank's note.
    func testTrimInTheChain() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1
        let base = run(state(l))
        var t = l; t.kitTrim = [0, 15, 0, 0, 0, 0, 0, 0]; t.notesVelocity = 64
        let e = run(state(t))
        let seconds = e.ons(cable: 2).filter { $0.note == 41 }
        XCTAssertGreaterThanOrEqual(seconds.count, 15)
        for (i, ev) in seconds.prefix(15).enumerated() { XCTAssertEqual(ev.vel, kitVel(t, hit: i, trim: 15, mix: 64), "layered hit \(i): KIT walk + trim, then MIX VEL") }
        XCTAssertEqual(e.ons(cable: 1), base.ons(cable: 1), "the main drum takes no trim")
        // FILL: no pool note is trimmed — the KIT side (41 = kit rank 2's own note, trimmed −20 there) plays the KIT walk's 30, the DRUM side the DRUM walk's 90
        var f = engineLine(); f.drumVelLevel = 90; f.drumVelAccent = 90; f.kitVelLevel = 30; f.kitVelAccent = 30; f.swapOn = true
        f.fillOn = true; f.fillBars = [Bool](repeating: true, count: 8); f.fillDrumOrder = .alt; f.fillHits = .all
        f.fillPool = [41, 48, 45, 50]; f.fillPoolSource = [.kit, .drum, .kit, .drum]
        f.kitTrim = [7, -20, 7, 7, 7, 7, 7, 7]
        let fe = run(state(f))
        XCTAssertFalse(fe.ons.filter { $0.note == 41 }.isEmpty); XCTAssertFalse(fe.ons.filter { $0.note == 48 }.isEmpty)
        XCTAssertTrue(fe.ons.filter { $0.note == 41 || $0.note == 45 }.allSatisfy { $0.vel == 30 }, "KIT-side pool notes: the KIT walk, no trim")
        XCTAssertTrue(fe.ons.filter { $0.note == 48 || $0.note == 50 }.allSatisfy { $0.vel == 90 }, "DRUM-side pool notes: the DRUM walk")
        // trim 0 everywhere ⇒ byte-identical
        var z = l; z.kitTrim = [0, 0, 0, 0, 0, 0, 0, 0]
        XCTAssertEqual(run(state(z)).events, base.events)
    }

    // KIT HOLD EVERY HIT (Paul 2026-12-11) replaces tests 5–7 of DRUM HOLD AND KIT TRIM: "play the held drum in the kit for every step" and
    // "all other output muted except for this preview sound". 8 of 8 at 1/8 over 8 beats = 16 rhythm hits.
    private func hitCount(_ e: HoldEmitter, cable: UInt8, note: Int) -> Int { e.ons(cable: cable).filter { Int($0.note) == note }.count }

    // 5. Main hold: every rhythm hit plays the note under the finger, on the DRUM part's output, at the DRUM walk's velocity — on SWAP targets
    // too, with PLAY DRUM off, through FILL and over an ALT NOTE — and nothing else sounds (the KIT part is silent).
    func testMainHoldPlaysEveryHitAlone() {
        let notes = [50, 51, 52, 53, 54]
        func idx(_ b: Double) -> Int { max(0, min(4, Int((b + 0.75).rounded(.down)))) }
        let scrub: (Double) -> UInt64 = { b in self.holdWord(selector: 0, note: notes[idx(b - 0.5)]) }
        var l = engineLine(); l.swapOn = true; l.swapMode = .swap; l.swapOf = 2; l.swapHits = 1   // half the hits are SWAP targets (no main)
        let base = run(state(l)), held = run(state(l), hold: scrub)
        XCTAssertLessThan(base.ons(cable: 1).count, 14, "the fixture really swaps main hits away")
        XCTAssertGreaterThanOrEqual(held.ons(cable: 1).count, 15, "every rhythm hit plays")
        XCTAssertTrue(held.ons(cable: 2).isEmpty, "the KIT part is silent while the main drum is held")
        for ev in held.ons(cable: 1) {
            let beat = Double(ev.sample) / sr * tempo / 60.0
            XCTAssertEqual(Int(ev.note), notes[idx(beat - 0.5)], "hit at beat \(beat) plays the note under the finger")
        }
        for (i, ev) in held.ons(cable: 1).prefix(15).enumerated() {
            let w = l.drumWalk
            XCTAssertEqual(ev.vel, UInt8(euclideousDrumMixScaled(w.velocity(column: w.column(positionSixteenths: Double(2 * i), beatsPerBar: 4), ranks: ranks), mix: 127)), "hit \(i): the DRUM walk's velocity")
        }
        // PLAY DRUM off, FILL, an ALT NOTE: the held note still plays on every hit
        var off = engineLine(); off.riffOn = false
        XCTAssertGreaterThanOrEqual(hitCount(run(state(off), hold: { _ in self.holdWord(selector: 0, note: 60) }), cable: 1, note: 60), 15, "PLAY DRUM off")
        var f = engineLine(); f.fillOn = true; f.fillBars = [Bool](repeating: true, count: 8); f.fillDrumOrder = .run; f.fillHits = .all; f.swapOn = true   // FILL POOL: the default pool (KIT side, PLAY KIT on)
        let fe = run(state(f), hold: { _ in self.holdWord(selector: 0, note: 61) })
        XCTAssertGreaterThanOrEqual(hitCount(fe, cable: 1, note: 61), 15, "FILL")
        XCTAssertTrue(fe.ons.allSatisfy { $0.note == 61 }, "only the held note")
        var a = engineLine(); a.altUnit = .hit; a.altMainCount = 1; a.altAltCount = 1; a.altRiff = EuclideousAltPart(noteOn: true, note: 70)
        let ae = run(state(a), hold: { _ in self.holdWord(selector: 0, note: 62) })
        XCTAssertTrue(ae.ons.allSatisfy { $0.note == 62 }, "the hold wins over an ALT NOTE")
        // ratchet strikes still repeat the held note
        var r = engineLine(); r.notesOn = false
        var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 3)
        let re = run(state(r, emitters: em), hold: { _ in self.holdWord(selector: 0, note: 60) }).ons(cable: 1)
        XCTAssertGreaterThan(re.count, 20)
        XCTAssertTrue(re.allSatisfy { $0.note == 60 }, "every RATCH strike plays the held note")
    }

    // 6. Kit hold: every rhythm hit plays kit rank 5's note on the KIT part's output at the KIT walk's velocity + rank 5's trim; the DRUM
    // part is silent; an output mute on KIT's output doesn't stop it; at lift the next hit is exactly as without it.
    func testKitHoldPlaysEveryHitAlone() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 3; l.swapHits = 1; l.kitTrim = [0, 0, 0, 0, 12, 0, 0, 0]
        let base = run(state(l))
        let e = run(state(l), hold: { _ in self.holdWord(selector: 5, note: 44) })
        XCTAssertTrue(e.ons(cable: 1).isEmpty, "the DRUM part is silent while a kit drum is held")
        let kits = e.ons(cable: 2)
        XCTAssertGreaterThanOrEqual(kits.count, 15, "every rhythm hit plays")
        XCTAssertTrue(kits.allSatisfy { $0.note == 44 }, "only rank 5's note, on the KIT part's output")
        for (i, ev) in kits.prefix(15).enumerated() { XCTAssertEqual(ev.vel, kitVel(l, hit: i, trim: 12), "hit \(i): KIT walk + rank 5's trim") }
        // the MUTE tab doesn't silence the preview
        var st = state(l); st.euclideousOutputMutes = EuclideousOutputMutes([EuclideousOutputMute(), EuclideousOutputMute(cells16: 0, passes: 1, muteUnit: 0)])
        XCTAssertGreaterThanOrEqual(hitCount(run(st, hold: { _ in self.holdWord(selector: 5, note: 44) }), cable: 2, note: 44), 15, "an all-muted KIT output still plays the preview")
        XCTAssertTrue(run(st).ons(cable: 2).isEmpty, "(the mute really silences KIT's output without a hold)")
        // lift at beat 4: every note-on after it is exactly as without the hold
        let lifted = run(state(l), hold: { b in b < 4 ? self.holdWord(selector: 5, note: 44) : 0 })
        let after = sampleOf(beat: 4) + Int64(frames)
        XCTAssertEqual(lifted.ons.filter { $0.sample >= after }, base.ons.filter { $0.sample >= after })
        XCTAssertTrue(lifted.unbalanced().isEmpty, "\(lifted.unbalanced())")
    }

    // 6a. KIT HOLD EVERY STEP (Paul 2026-12-11, "I meant every step"): on a 3-of-8 lane (13 of 16 steps are rests) the held note strikes once
    // on EVERY step, on the step grid, for a main and a kit hold, at the default gates (LONG = NEXT) and at BAR; lift leaves the lane as it was.
    func testHoldPlaysEveryStepIncludingRests() {
        var l = engineLine(); l.pulses = 3
        let base = run(state(l))
        XCTAssertLessThan(base.ons(cable: 1).count, 8, "(the fixture really has rests)")
        let steps = (0..<16).map { sampleOf(beat: Double($0) * 0.5) }
        for (sel, note, cable) in [(0, 50, UInt8(1)), (4, 43, UInt8(2))] {
            for stop in [EuclideousGateStop.next, .bar] {
                var g = l; g.drumGateShort = stop; g.drumGateLong = stop; g.kitGateShort = stop; g.kitGateLong = stop
                let e = run(state(g), hold: { _ in self.holdWord(selector: sel, note: note) })
                let ons = e.ons(cable: cable).filter { $0.sample < self.sampleOf(beat: 7.75) }   // the run's last window also reaches the step at beat 8
                XCTAssertEqual(ons.count, steps.count, "selector \(sel), \(stop): one strike on every step, rests included")
                XCTAssertTrue(zip(ons, steps).allSatisfy { abs($0.sample - $1) <= 1 }, "selector \(sel), \(stop): on the step grid — \(ons.map { $0.sample })")
                XCTAssertTrue(ons.allSatisfy { Int($0.note) == note }, "only the held note")
                XCTAssertTrue(e.ons(cable: cable == 1 ? 2 : 1).isEmpty, "the other part is silent")
                XCTAssertTrue(e.unbalanced().isEmpty, "\(e.unbalanced())")
            }
        }
        // lift at beat 4: every note-on after it is exactly as without the hold
        for sel in [0, 3] {
            let lifted = run(state(l), hold: { b in b < 4 ? self.holdWord(selector: sel, note: 44) : 0 })
            let after = sampleOf(beat: 4) + Int64(frames)
            XCTAssertEqual(lifted.ons.filter { $0.sample >= after }, base.ons.filter { $0.sample >= after }, "selector \(sel)")
            XCTAssertTrue(lifted.unbalanced().isEmpty, "\(lifted.unbalanced())")
        }
    }

    // 6b. A hold silences every other lane (and survives a latched solo of another lane); they come back at lift.
    func testHoldSilencesEveryOtherLane() {
        let l0 = engineLine()
        var l1 = engineLine(); l1.riffOutMask = 0b0100; l1.notesOutMask = 0b1000; l1.drumNote = 38   // lane 2 → C / D
        var st = state(l0); st.machines = st.machines.map { m in var m = m; if m.machineID == "gold" { m.paramsA.euclidLines?[1] = l1 }; return m }
        let base = run(st)
        XCTAssertFalse(base.ons(cable: 3).isEmpty, "(lane 2 plays without a hold)")
        let e = run(st, hold: { b in b < 4 ? self.holdWord(lane: 0, selector: 2, note: 41) : 0 })
        let lift = sampleOf(beat: 4)
        XCTAssertTrue(e.ons.filter { $0.sample < lift && ($0.cable == 3 || $0.cable == 4) }.isEmpty, "lane 2 is silent while lane 1 holds")
        XCTAssertFalse(e.ons.filter { $0.sample > lift + Int64(frames) && $0.cable == 3 }.isEmpty, "lane 2 is back after the lift")
        XCTAssertTrue(e.unbalanced().isEmpty, "\(e.unbalanced())")
        // two lanes holding at once both sound
        let both = run(st, hold: { _ in self.holdWord(lane: 0, selector: 0, note: 50) | self.holdWord(lane: 1, selector: 3, note: 52) })
        XCTAssertGreaterThanOrEqual(hitCount(both, cable: 1, note: 50), 15); XCTAssertGreaterThanOrEqual(hitCount(both, cable: 4, note: 52), 15)
        XCTAssertTrue(both.ons(cable: 2).isEmpty && both.ons(cable: 3).isEmpty, "each lane's other part is silent")
    }

    // 6b′. FILL POOL HOLD (Paul 2026-12-12): a held FILL POOL selector plays its row's note on EVERY step, rests included, on its SIDE's part — a
    // DRUM-side row (selector 9) on the DRUM part at the DRUM walk's velocity, a KIT-side row (selector 10) on the KIT part at the KIT walk's
    // velocity with NO kit trim — and silences everything else (the other part, the other lanes, the fill itself); the lift leaves the lane as it was.
    func testFillPoolHoldPlaysEveryStepOnItsSide() {
        var l = engineLine(); l.pulses = 3; l.kitTrim = [12, 12, 12, 12, 12, 12, 12, 12]
        l.fillOn = true; l.fillBars = [true, true, true, true]   // a fill running underneath must not sound through the hold
        var l1 = engineLine(); l1.riffOutMask = 0b0100; l1.notesOutMask = 0b1000; l1.drumNote = 38
        var st = state(l); st.machines = st.machines.map { m in var m = m; if m.machineID == "gold" { m.paramsA.euclidLines?[1] = l1 }; return m }
        let base = run(st)
        let steps = (0..<16).map { sampleOf(beat: Double($0) * 0.5) }
        for (sel, cable) in [(euclideousDrumHoldFillDrum, UInt8(1)), (euclideousDrumHoldFillKit, UInt8(2))] {
            let e = run(st, hold: { _ in self.holdWord(selector: sel, note: 50) })
            let ons = e.ons(cable: cable).filter { $0.sample < self.sampleOf(beat: 7.75) }
            XCTAssertEqual(ons.count, steps.count, "selector \(sel): one strike on every step, rests included")
            XCTAssertTrue(zip(ons, steps).allSatisfy { abs($0.sample - $1) <= 1 }, "selector \(sel): on the step grid")
            XCTAssertTrue(e.ons(cable: cable).allSatisfy { $0.note == 50 }, "only the held note on its side's output")
            XCTAssertTrue(e.ons(cable: cable == 1 ? 2 : 1).isEmpty, "the other part is silent")
            XCTAssertTrue(e.ons(cable: 3).isEmpty && e.ons(cable: 4).isEmpty, "the other lane is silent")
            XCTAssertTrue(e.unbalanced().isEmpty, "\(e.unbalanced())")
            if sel == euclideousDrumHoldFillKit {
                for (i, ev) in ons.enumerated() where i % 1 == 0 {
                    let w = l.kitWalk
                    let v = UInt8(euclideousDrumMixScaled(w.velocity(column: w.column(positionSixteenths: Double(2 * i), beatsPerBar: 4), ranks: ranks), mix: 127))
                    XCTAssertEqual(ev.vel, v, "step \(i): the KIT walk's velocity, no trim")
                }
            }
            let lifted = run(st, hold: { b in b < 4 ? self.holdWord(selector: sel, note: 50) : 0 })
            let after = sampleOf(beat: 4) + Int64(frames)
            XCTAssertEqual(lifted.ons.filter { $0.sample >= after }, base.ons.filter { $0.sample >= after }, "selector \(sel): the lift leaves everything as it was")
            XCTAssertTrue(lifted.unbalanced().isEmpty, "\(lifted.unbalanced())")
        }
        XCTAssertEqual(euclideousDrumHoldPartMask(holdWord(lane: 1, selector: euclideousDrumHoldFillDrum, note: 50)), 0b0000_0100)
        XCTAssertEqual(euclideousDrumHoldPartMask(holdWord(lane: 1, selector: euclideousDrumHoldFillKit, note: 50)), 0b0000_1000)
    }

    // 6c. The pure part mask: lane n's DRUM bit 2n, KIT bit 2n + 1; no hold ⇒ 0.
    func testHoldPartMask() {
        XCTAssertEqual(euclideousDrumHoldPartMask(0), 0)
        XCTAssertEqual(euclideousDrumHoldPartMask(holdWord(lane: 0, selector: 0, note: 36)), 0b0000_0001)
        XCTAssertEqual(euclideousDrumHoldPartMask(holdWord(lane: 2, selector: 7, note: 36)), 0b0010_0000)
        XCTAssertEqual(euclideousDrumHoldPartMask(holdWord(lane: 1, selector: 1, note: 0) | holdWord(lane: 3, selector: 0, note: 1)), 0b0100_1000)
    }

    // 6d. The strike feed: the Router counts every strike per part (`liveStrikeSeq`, wrapping per byte) and the poll's model turns a moved
    // counter into a flash of that part's last note — 1 at the strike, fading to 0 over 0.3 s, restarted by a repeat of the same note.
    func testStrikeFlashFeed() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1
        let router = Router()
        let e = run(state(l), router: router)
        let kitStrikes = e.ons(cable: 2).count, drumStrikes = e.ons(cable: 1).count
        XCTAssertGreaterThan(kitStrikes, 10)
        XCTAssertEqual(Int((router.liveStrikeSeq >> 8) & 0xFF), kitStrikes % 256, "lane 1 KIT: one count per strike on its own output")
        XCTAssertEqual(Int(router.liveStrikeSeq & 0xFF), drumStrikes % 256, "lane 1 DRUM")
        XCTAssertEqual(router.liveStrikeSeq >> 16, 0, "no other lane struck")
        let m = DrumLiveVelModel()
        m.partNotes = (~UInt64(0) & ~(UInt64(0xFF) << 8)) | (UInt64(41) << 8)
        m.updateStrikes(seq: 1 << 8, now: 10)
        XCTAssertEqual(m.strikeFlash(lane: 0, kit: true, note: 41, now: 10), 1)
        XCTAssertEqual(m.strikeFlash(lane: 0, kit: true, note: 41, now: 10.15), 0.5, accuracy: 1e-9)
        XCTAssertEqual(m.strikeFlash(lane: 0, kit: true, note: 41, now: 10.3), 0)
        XCTAssertEqual(m.strikeFlash(lane: 0, kit: true, note: 42, now: 10), 0, "another note doesn't flash")
        XCTAssertEqual(m.strikeFlash(lane: 0, kit: false, note: 41, now: 10), 0, "the DRUM part didn't strike")
        m.updateStrikes(seq: 1 << 8, now: 11)
        XCTAssertEqual(m.strikeFlash(lane: 0, kit: true, note: 41, now: 11), 0, "an unmoved counter is no strike")
        m.updateStrikes(seq: 2 << 8, now: 11)
        XCTAssertEqual(m.strikeFlash(lane: 0, kit: true, note: 41, now: 11), 1, "the same note again flashes again")
    }

    // 7. Slip: a 4-bar hold on any selector leaves the walks, s, SWAP and COUNT counters and FILL where they'd be without it.
    func testSlip() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .swap; l.swapOf = 3; l.swapHits = 1
        l.drumPoolLit = [true, true, true, false, false, false, false, false]   // s walks three ranks
        l.kitRiffDirection = .reverse; l.drumRiffEvery = .s8
        l.fillOn = true; l.fillBars = [false, false, false, false, false, true, false, false]; l.fillPoolSource = [.drum, .kit, .drum, .kit]; l.fillDrumOrder = .run; l.fillHits = .all   // FILL POOL: a pool on both sides
        let beats = 28.0, lift = 16.0   // a 4-bar hold, then 3 bars to compare (with the fill bar among them)
        let base = run(state(l), beats: beats)
        for sel in [0, 3, 8] {
            let e = run(state(l), beats: beats, hold: { b in b < lift ? self.holdWord(selector: sel, note: 60 + sel) : 0 })
            let after = sampleOf(beat: lift) + Int64(frames)
            XCTAssertEqual(e.ons.filter { $0.sample >= after }, base.ons.filter { $0.sample >= after }, "selector \(sel): everything after the lift as without the hold")
        }
    }

    // MARK: FIRST TOUCH SOUNDS (Paul 2026-12-15)

    /// A touch at `touchBeat` on kit selector 3 (note 42): the audition word and the hold word arrive in the same window, as the page sends them.
    private func runTouch(touchBeat: Double, beats: Double = 5) -> HoldEmitter {
        let box = SnapshotBuilder.build(from: state(engineLine()))
        let e = HoldEmitter(), router = Router(); var diag = KernelDiag()
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        let aud: UInt32 = (1 << 16) | (99 << 7) | 42
        while beatNow() < beats {
            let on = beatNow() + Double(frames) * tempo / 60.0 / sr > touchBeat   // the window that contains the touch, and every one after
            router.process(box: box, pool: NotePool(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0,
                           euclideousKitAudWord: on ? aud : 0, euclideousDrumHoldLive: on ? holdWord(selector: 3, note: 42) : 0, out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: box, pool: NotePool(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }
    private func near(_ got: [Int64], _ beats: [Double]) -> Bool { got.count == beats.count && zip(got, beats).allSatisfy { abs($0 - sampleOf(beat: $1)) <= 1 } }
    func testTouchGuardWindow() {
        XCTAssertFalse(euclideousDrumHoldTouchGuards(strikeSample: 100, touchSample: .min, sampleRate: sr), "no touch pending")
        XCTAssertTrue(euclideousDrumHoldTouchGuards(strikeSample: 1000, touchSample: 1000, sampleRate: sr))
        XCTAssertTrue(euclideousDrumHoldTouchGuards(strikeSample: 1000 + 2879, touchSample: 1000, sampleRate: sr), "just inside 60 ms")
        XCTAssertFalse(euclideousDrumHoldTouchGuards(strikeSample: 1000 + 2880, touchSample: 1000, sampleRate: sr), "60 ms: the step plays")
        XCTAssertFalse(euclideousDrumHoldTouchGuards(strikeSample: 999, touchSample: 1000, sampleRate: sr), "a step before the touch is not its business")
    }
    /// The touch sounds at once and rings its own 120 ms (the hold's cut and solo sweep leave it alone); mid-way between steps nothing is dropped.
    func testFirstTouchSoundsAtOnceAndTheNextStepPlays() {
        let e = runTouch(touchBeat: 2.25)   // 125 ms after the step at 2.0, 125 ms before the one at 2.5
        let all42 = e.ons(cable: 2).filter { $0.note == 42 }
        let touch = all42.first!
        XCTAssertEqual(touch.vel, 99, "the touch's own note, at the velocity the page sent")
        XCTAssertLessThan(abs(touch.sample - sampleOf(beat: 2.25)), Int64(frames), "within one buffer of the touch")
        let off = e.events.first { e.isOff($0) && $0.cable == 2 && $0.note == 42 && $0.sample > touch.sample }!
        XCTAssertEqual(off.sample - touch.sample, Int64(sr * 0.12), "rings its 120 ms — not cut by the hold beginning in the same window")
        let steps = all42.dropFirst().map { $0.sample }
        XCTAssertTrue(near(Array(steps.prefix(3)), [2.5, 3.0, 3.5]), "every step after the touch plays the held note: \(steps.prefix(3))")
        XCTAssertTrue(e.unbalanced().isEmpty, "\(e.unbalanced())")
    }
    /// A touch 25 ms before a step: that ONE step stays silent (it would double the touch's note), the following ones play.
    func testAStepRightAfterTheTouchIsSilentOnce() {
        let e = runTouch(touchBeat: 2.45)   // 0.05 beat = 25 ms before the step at 2.5
        let all42 = e.ons(cable: 2).filter { $0.note == 42 }.map { $0.sample }
        XCTAssertLessThan(abs(all42[0] - sampleOf(beat: 2.45)), Int64(frames))
        XCTAssertTrue(near(Array(all42.dropFirst().prefix(2)), [3.0, 3.5]), "the step 25 ms after the touch does not sound; the next two do: \(all42.prefix(3))")
        XCTAssertTrue(e.ons.filter { abs($0.sample - sampleOf(beat: 2.5)) <= 1 }.isEmpty, "…and nothing else of the lane takes that step")
        XCTAssertTrue(e.unbalanced().isEmpty, "\(e.unbalanced())")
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
                XCTAssertGreaterThanOrEqual(Set(e.ons(cable: sel == 0 ? 1 : 2).map { $0.note }).count, 10)   // KIT HOLD EVERY HIT: a kit hold plays on KIT's output
            }
        }
    }
}
