import XCTest
import Foundation

/// DRUM VELOCITY TAB ferry (2026-12-08) §6 tests. 1–6: the model and the pure functions (§1, §2.1–2.3).
private final class DVEmitter: MIDIEmitter {
    struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    private(set) var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2)) }
    var ons: [Ev] { events.filter { $0.status == 0x90 && $0.vel > 0 } }
    func ons(note: UInt8, cable: UInt8 = 0) -> [Ev] { ons.filter { $0.note == note && $0.cable == cable }.sorted { $0.sample < $1.sample } }
}

final class DrumVelocityTabTests: XCTestCase {

    private func drumLine() -> EuclidLine { var l = EuclidLine(); l.laneMode = .drum; return l }

    // 1. Defaults; a branch session without the fields decodes to them; the KIT walk copies the DRUM walk on creation.
    func testDefaults() {
        let l = drumLine()
        XCTAssertEqual([l.drumVelLevelResolved, l.drumVelAccentResolved, l.kitVelLevelResolved, l.kitVelAccentResolved], [70, 100, 60, 90])
        XCTAssertEqual(l.kitWalk.direction, l.drumWalk.direction); XCTAssertEqual(l.kitWalk.every, l.drumWalk.every)
        XCTAssertEqual(l.kitWalk.length, l.drumWalk.length); XCTAssertEqual(l.kitWalk.shift, l.drumWalk.shift)
        XCTAssertEqual(l.kitWalk.stride, l.drumWalk.stride); XCTAssertEqual(l.kitWalk.flip, l.drumWalk.flip)
        // §1.3: a DRUM lane saved without the fields: levels default, the KIT walk is a copy of its (edited) DRUM walk.
        var old = drumLine(); old.riffDir = .reverse; old.drumRiffEvery = .s4; old.riffLength = 5; old.riffRotate = 2; old.riffStride = 3; old.riffInvert = true
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(old))
        XCTAssertEqual([back.drumVelLevelResolved, back.drumVelAccentResolved, back.kitVelLevelResolved, back.kitVelAccentResolved], [70, 100, 60, 90])
        XCTAssertEqual(back.kitWalk.direction, .reverse); XCTAssertEqual(back.kitWalk.every, .s4); XCTAssertEqual(back.kitWalk.length, 5)
        XCTAssertEqual(back.kitWalk.shift, 2); XCTAssertEqual(back.kitWalk.stride, 3); XCTAssertTrue(back.kitWalk.flip)
        // a stored KIT walk is kept (no re-copy), and a MELODIC lane gets nothing written
        var kept = old; kept.kitRiffDirection = .forward
        XCTAssertEqual(try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(kept)).kitRiffDirection, .forward)
        var mel = old; mel.laneMode = .melodic
        XCTAssertTrue(try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(mel)).kitWalkUnset)
        // creation by the session switch copies the DRUM walk at that time; a later DRUM edit leaves KIT alone.
        // VELOCITY GRID §1.2/§1.4: the DRUM walk is its own fields now, created at forward/8/0/1/off — the riff's values no longer leak in.
        var m = EuclidLine(); m.laneMode = .melodic; m.riffDir = .reverse; m.riffLength = 4
        var lines = euclideousSetSessionMode([m, m, m, m], drum: true)
        XCTAssertEqual(lines[0].kitWalk.direction, .forward); XCTAssertEqual(lines[0].kitWalk.length, 8)
        lines[0].drumVelLen = 6
        XCTAssertEqual(lines[0].kitWalk.length, 8)
    }

    // 2. Column with STRIDE.
    func testColumnWithStride() {
        let cols = (0..<8).map { euclideousDrumWalkColumn(positionSixteenths: Double($0), unit16: 1, direction: .forward, length: 8, shift: 0, stride: 3) }
        XCTAssertEqual(cols, [0, 3, 6, 1, 4, 7, 2, 5])
        for dir in [RiffDir.forward, .reverse, .pingpong] { for len in 1...8 { for sh in 0..<8 { for p in 0..<40 {
            XCTAssertEqual(euclideousDrumWalkColumn(positionSixteenths: Double(p), unit16: 2, direction: dir, length: len, shift: sh, stride: 1),
                           euclideousDrumRiffColumn(positionSixteenths: Double(p), unit16: 2, direction: dir, length: len, shift: sh), "s 1 = DRUM RIFF §2.2")
        } } } }
    }

    // 3. Velocity.
    func testVelocity() {
        XCTAssertEqual(euclideousDrumVelocity(rank: 1, level: 60, accent: 116, flip: false), 60)
        XCTAssertEqual(euclideousDrumVelocity(rank: 5, level: 60, accent: 116, flip: false), 92)
        XCTAssertEqual(euclideousDrumVelocity(rank: 8, level: 60, accent: 116, flip: false), 116)
        XCTAssertEqual(euclideousDrumVelocity(rank: 1, level: 60, accent: 116, flip: true), 116)
        XCTAssertEqual(euclideousDrumVelocity(rank: 8, level: 60, accent: 116, flip: true), 60)
        for r in 0...8 { XCTAssertEqual(euclideousDrumVelocity(rank: r, level: 84, accent: 84, flip: r % 2 == 0), 84) }
        XCTAssertEqual(euclideousDrumVelocity(rank: 0, level: 60, accent: 116, flip: false), 60, "empty column: L")
        XCTAssertEqual(euclideousDrumVelocity(rank: 0, level: 60, accent: 116, flip: true), 116, "empty column with FLIP: A")
        XCTAssertEqual(euclideousDrumVelocity(rank: 2, level: 1, accent: 2, flip: false), 1)   // 1 + 1/7 rounds down
        XCTAssertEqual(euclideousDrumVelocity(rank: 5, level: 1, accent: 2, flip: false), 2)   // 1 + 4/7 rounds up
    }

    // 4. Cycle.
    func testCycle() {
        func r(_ len: Int, _ s: Int) -> String { euclideousDrumWalkCycleReadout(direction: .forward, length: len, stride: s, unit16: 1, beatsPerBar: 4) }
        XCTAssertEqual(r(8, 1), "2 BEATS"); XCTAssertEqual(r(8, 2), "1 BEAT"); XCTAssertEqual(r(8, 3), "2 BEATS"); XCTAssertEqual(r(3, 1), "3/16")
    }

    // 5. Pushing (the one-undo-step half is test 11's, at the slider).
    func testPushing() {
        XCTAssertTrue(euclideousDrumVelSetLevel(110, level: 100, accent: 104) == (110, 110))
        XCTAssertTrue(euclideousDrumVelSetAccent(50, level: 64, accent: 70) == (50, 50))
        XCTAssertTrue(euclideousDrumVelSetLevel(90, level: 64, accent: 104) == (90, 104), "below ACCENT: moves only LEVEL")
        XCTAssertTrue(euclideousDrumVelSetLevel(400, level: 1, accent: 2) == (127, 127))
        XCTAssertTrue(euclideousDrumVelSetAccent(-5, level: 10, accent: 20) == (1, 1))
        var l = EuclidLine(); l.drumVelLevel = 120; l.drumVelAccent = 40   // a hand-edited inverted pair reads LEVEL ≤ ACCENT
        XCTAssertLessThanOrEqual(l.drumVelLevelResolved, l.drumVelAccentResolved)
    }

    // 6. Independence: DRUM S16 forward and KIT S4 backward with FLIP read the same riff to their own columns, every unit for 8 bars.
    func testIndependence() {
        var l = drumLine(); l.kitRiffDirection = .reverse; l.kitRiffEvery = .s4; l.kitRiffFlip = true
        let ranks = [8, 7, 6, 5, 8, 7, 6, 5], d = l.drumWalk, k = l.kitWalk
        for p in 0..<(8 * 16) {
            let dc = d.column(positionSixteenths: Double(p), beatsPerBar: 4), kc = k.column(positionSixteenths: Double(p), beatsPerBar: 4)
            XCTAssertEqual(dc, p % 8)
            XCTAssertEqual(kc, 7 - (p / 4) % 8)
            XCTAssertEqual(d.velocity(column: dc, ranks: ranks), euclideousDrumVelocity(rank: ranks[dc], level: 70, accent: 100, flip: false))
            XCTAssertEqual(k.velocity(column: kc, ranks: ranks), euclideousDrumVelocity(rank: ranks[kc], level: 60, accent: 90, flip: true))
        }
    }

    func testSummaryAndSpoken() {
        var w = EuclideousDrumWalk(); XCTAssertEqual(euclideousDrumWalkSummary(w), "→ 1/16")
        w.direction = .reverse; w.every = .s4; w.flip = true; XCTAssertEqual(euclideousDrumWalkSummary(w), "← 1/4 · FLIP")
        w = EuclideousDrumWalk(); w.level = 84; w.accent = 84; XCTAssertEqual(euclideousDrumWalkSummary(w), "→ 1/16 · 84")
        XCTAssertEqual(euclideousDrumWalkSpoken(kit: false, EuclideousDrumWalk()), "Drum riff, forward, every sixteenth")
        w = EuclideousDrumWalk(); w.flip = true; XCTAssertEqual(euclideousDrumWalkSpoken(kit: true, w), "Kit riff, forward, every sixteenth, flip")
        // §3.6 display order: LEN 5 SHIFT 2 forward ⇒ 2,3,4,5,6 walked then 0,1,7 not
        w = EuclideousDrumWalk(); w.length = 5; w.shift = 2
        XCTAssertEqual(w.displayOrder.map { $0.column }, [2, 3, 4, 5, 6, 0, 1, 7])
        XCTAssertEqual(w.displayOrder.map { $0.walked }, [true, true, true, true, true, false, false, false])
    }

    // MARK: - engine (tests 7–9), on the real Router

    private func engineLine() -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 36; l.swapNote = 38; l.drumPool = [UInt8](repeating: 38, count: 8); l.notesOn = true; l.gate = 0.5
        return l
    }
    private func state(_ l: EuclidLine, ranks: [Int] = [1, 2, 3, 4, 5, 6, 7, 8], emitters: EmitterRatchetSet? = nil, others: [EuclidLine]? = nil) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: ranks)
        c.paramsA.euclidLines = [l] + (others ?? (1..<4).map { _ in EuclidLine(enabled: false) })
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        st.euclideousEmitterRatchets = emitters
        st.velocityGrid = ranks.map { UInt8(max(1, min(8, $0))) }   // VELOCITY GRID §2.1: the walks read the session velocity grid (the riff above no longer drives a DRUM lane)
        return st
    }
    private func run(_ st: PluginState, beats: Double = 8, drumHold: UInt16 = 0, probe: ((Router, DVEmitter) -> Void)? = nil) -> (DVEmitter, Router) {
        let box = SnapshotBuilder.build(from: st)
        let e = DVEmitter(), router = Router(); var diag = KernelDiag()
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 512
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < beats {
            router.process(box: box, pool: NotePool(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, euclideousDrumAuditionLive: drumHold, out: e, diag: &diag)
            probe?(router, e)
            ts += Double(frames)
        }
        router.process(box: box, pool: NotePool(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return (e, router)
    }
    // DRUM POOL HOLD (Paul 2026-12-08): a held POOL cell makes every rhythm hit of the lane play ONLY that pitch, on its part's outputs; release ⇒ every note closed.
    func testPoolHoldPlaysTheHeldPitchOnEveryHit() {
        var l = engineLine(); l.drumPool = [40, 41, 42, 43, 44, 45, 46, 47]; l.riffOutMask = 0b0001; l.notesOutMask = 0b0010   // DRUM → A (cable 1), KIT → B (cable 2)
        let st = state(l)
        let base = run(st, beats: 4).0
        let hits = base.ons(note: 36, cable: 1).count   // 8 pulses of 8 at 1/8 over 4 beats (+ the window that crosses beat 4)
        XCTAssertGreaterThanOrEqual(hits, 8, "no hold: the main drum on every hit")
        // hold DRUM (cell 0): the main drum alone on every hit, on DRUM's output
        let d = run(st, beats: 4, drumHold: 0x100 | 0).0
        XCTAssertEqual(d.ons(note: 36, cable: 1).count, hits)
        XCTAssertEqual(Set(d.ons.map { $0.note }), [36], "only the held pitch sounds")
        // hold kit rank 3 (cell 3 = note 42): that pitch alone on every hit, on KIT's output (B) + ALL, never on A
        let k = run(st, beats: 4, drumHold: 0x100 | 3).0
        XCTAssertEqual(k.ons(note: 42, cable: 2).count, hits)
        XCTAssertEqual(k.ons(note: 42, cable: 0).count, hits)
        XCTAssertEqual(Set(k.ons.map { $0.note }), [42])
        XCTAssertTrue(k.ons.allSatisfy { $0.cable != 1 })
        // velocity = the KIT walk × KIT MIX VEL, like a kit hit
        XCTAssertEqual(k.ons(note: 42, cable: 2).map { $0.vel }, (0..<hits).map { expect(l.kitWalk, hit: $0, ranks: [1, 2, 3, 4, 5, 6, 7, 8]) })
        // a hold on ANOTHER lane leaves this lane untouched
        XCTAssertEqual(run(st, beats: 4, drumHold: 0x100 | (1 << 4) | 3).0.ons.map { $0.note }, base.ons.map { $0.note })
        // every note-on is closed (no stuck note) — per (cable, note)
        for e in [d, k] {
            for key in Set(e.ons.map { "\($0.cable)-\($0.note)" }) {
                let on = e.ons.filter { "\($0.cable)-\($0.note)" == key }.count
                let off = e.events.filter { ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) && "\($0.cable)-\($0.note)" == key }.count
                XCTAssertEqual(on, off, key)
            }
        }
    }

    /// The expected velocity of a hit at eighth-note `i` (1/8 rate ⇒ beat i/2 ⇒ p = 2i sixteenths) for `walk` over `ranks`.
    private func expect(_ walk: EuclideousDrumWalk, hit i: Int, ranks: [Int], mix: Int = 127) -> UInt8 {
        UInt8(euclideousDrumMixScaled(walk.velocity(column: walk.column(positionSixteenths: Double(2 * i), beatsPerBar: 4), ranks: ranks), mix: mix))
    }

    // 7. Routing: main by DRUM; layer by KIT; FILL MAIN and 3RD by DRUM, FILL 2ND by KIT; RATCH copies carry the struck drum's velocity.
    func testRouting() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1
        l.drumVelLevel = 40; l.drumVelAccent = 110; l.kitVelLevel = 20; l.kitVelAccent = 60; l.kitRiffDirection = .reverse
        let ranks = [1, 2, 3, 4, 5, 6, 7, 8]
        let (e, _) = run(state(l, ranks: ranks))
        let mains = e.ons(note: 36), seconds = e.ons(note: 38)
        XCTAssertGreaterThanOrEqual(mains.count, 15); XCTAssertEqual(mains.count, seconds.count)
        for i in 0..<15 {
            XCTAssertEqual(mains[i].vel, expect(l.drumWalk, hit: i, ranks: ranks), "main hit \(i) by the DRUM walk")
            XCTAssertEqual(seconds[i].vel, expect(l.kitWalk, hit: i, ranks: ranks), "layered hit \(i) by the KIT walk")
        }
        // SWAP: the swapped hit's note takes KIT
        var sw = l; sw.swapMode = .swap
        let se = run(state(sw, ranks: ranks)).0.ons(note: 38)
        XCTAssertFalse(se.isEmpty)
        for (i, ev) in se.prefix(8).enumerated() { XCTAssertEqual(ev.vel, expect(sw.kitWalk, hit: i, ranks: ranks), "swapped hit \(i) by KIT") }
        // FILL: MAIN / 3RD by DRUM (flat 90), 2ND by KIT (flat 30)
        var f = engineLine(); f.drumVelLevel = 90; f.drumVelAccent = 90; f.kitVelLevel = 30; f.kitVelAccent = 30; f.fillThird = 49
        f.fillOn = true; f.fillBars = [Bool](repeating: true, count: 8); f.fillDrums = [.main, .second, .third]; f.fillDrumOrder = .run; f.fillHits = .all
        let fe = run(state(f)).0
        XCTAssertFalse(fe.ons(note: 36).isEmpty); XCTAssertFalse(fe.ons(note: 38).isEmpty); XCTAssertFalse(fe.ons(note: 49).isEmpty)
        XCTAssertTrue(fe.ons(note: 36).allSatisfy { $0.vel == 90 }, "FILL MAIN by DRUM")
        XCTAssertTrue(fe.ons(note: 49).allSatisfy { $0.vel == 90 }, "FILL 3RD by DRUM")
        XCTAssertTrue(fe.ons(note: 38).allSatisfy { $0.vel == 30 }, "FILL 2ND by KIT")
        // RATCH: output A ratchets every hit 3×; every strike carries the main drum's velocity (flat 72)
        var r = engineLine(); r.drumVelLevel = 72; r.drumVelAccent = 72; r.notesOn = false
        var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 3)
        let re = run(state(r, emitters: em)).0.ons(note: 36, cable: 1)
        XCTAssertGreaterThan(re.count, 20, "ratchet strikes")
        XCTAssertTrue(re.allSatisfy { $0.vel == 72 }, "every RATCH strike at the drum's velocity")
    }

    // 8. Chain: MIX VEL applies after §2.2; the ladder, drumRiffIn, INTENSITY and VARIATION have no effect on a DRUM lane.
    func testChainLadderIntensityVariationHaveNoEffect() {
        let ranks = [1, 2, 3, 4, 5, 6, 7, 8]
        let ref = run(state(engineLine(), ranks: ranks)).0.ons(note: 36)
        for (i, ev) in ref.prefix(12).enumerated() { XCTAssertEqual(ev.vel, expect(engineLine().drumWalk, hit: i, ranks: ranks)) }
        var mix = engineLine(); mix.velocityAbsolute = 64
        for (i, ev) in run(state(mix, ranks: ranks)).0.ons(note: 36).prefix(12).enumerated() {
            XCTAssertEqual(ev.vel, expect(mix.drumWalk, hit: i, ranks: ranks, mix: 64), "MIX VEL × ÷127 after §2.2")
        }
        let variants: [(String, (inout EuclidLine) -> Void)] = [
            ("ladder", { $0.ladderRoles = Array(repeating: .flam, count: 8); $0.dyn = 0 }),
            ("ladder roll", { $0.ladderRoles = Array(repeating: .roll, count: 8) }),
            ("drumRiffIn", { $0.drumRiffIn = false }),
            ("intensity", { $0.drumPadYParam = .intensity; $0.drumPadYValue = 0 }),
            ("variation", { $0.drumPadYParam = .variation; $0.drumPadYValue = 6 }),
            ("rungs", { $0.drumRungLo = 3; $0.drumRungHi = 4 }),
        ]
        for (name, f) in variants {
            var l = engineLine(); f(&l)
            XCTAssertEqual(run(state(l, ranks: ranks)).0.events, run(state(engineLine(), ranks: ranks)).0.events, "\(name) has no effect on a DRUM lane")
        }
    }

    // VELOCITY GRID ferry (2026-12-08) test 6: on a DRUM lane, editing the RIFF grid changes no velocity; editing the VELOCITY grid does.
    func testVelocityGridNotRiffDrivesDrumLanes() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1
        l.drumVelLevel = 30; l.drumVelAccent = 120; l.kitVelLevel = 20; l.kitVelAccent = 100
        func notes(riff: [Int], grid: [Int]) -> [DVEmitter.Ev] {
            var st = state(l, ranks: riff); st.velocityGrid = grid.map { UInt8($0) }
            return run(st).0.ons
        }
        let grid = [8, 3, 5, 3, 7, 3, 5, 3]
        let a = notes(riff: [1, 2, 3, 4, 5, 6, 7, 8], grid: grid)
        XCTAssertFalse(a.isEmpty)
        XCTAssertEqual(a, notes(riff: [8, 8, 0, 0, 1, 1, 0, 5], grid: grid), "the riff no longer moves a DRUM lane's velocity")
        let b = notes(riff: [1, 2, 3, 4, 5, 6, 7, 8], grid: [1, 3, 5, 3, 7, 3, 5, 3])
        XCTAssertNotEqual(a.map { $0.vel }, b.map { $0.vel }, "editing the velocity grid does")
        XCTAssertEqual(a.map { $0.note }, b.map { $0.note }); XCTAssertEqual(a.map { $0.sample }, b.map { $0.sample })
        // column 0 (hit 0 at p 0) plays the grid's level: 8 ⇒ ACCENT, 1 ⇒ LEVEL, on both drums
        XCTAssertEqual(a.first { $0.note == 36 }?.vel, 120); XCTAssertEqual(b.first { $0.note == 36 }?.vel, 30)
        XCTAssertEqual(a.first { $0.note == 38 }?.vel, 100); XCTAssertEqual(b.first { $0.note == 38 }?.vel, 20)
    }

    // 9. Live velocity: after a note-on, the published value is its SENT velocity (after MIX VEL); DRUM and KIT separately.
    func testLiveVelocity() {
        var l = engineLine(); l.swapOn = true; l.swapMode = .layer; l.swapOf = 1; l.swapHits = 1
        l.drumVelLevel = 50; l.drumVelAccent = 50; l.kitVelLevel = 90; l.kitVelAccent = 90; l.velocityAbsolute = 100; l.notesVelocity = 127
        var checked = 0, seenKitNote = false
        _ = run(state(l), beats: 4) { router, e in
            guard let lastMain = e.ons(note: 36).last, let lastKit = e.ons(note: 38).last else { return }
            let m = Int(router.drumLiveVel & 0xFF), k = Int((router.drumLiveVel >> 8) & 0xFF)
            XCTAssertEqual(m, Int(lastMain.vel)); XCTAssertEqual(k, Int(lastKit.vel))
            if router.drumLiveKitNotes & 0xFF == 38 { seenKitNote = true }
            checked += 1
        }
        XCTAssertGreaterThan(checked, 5)
        XCTAssertTrue(seenKitNote, "the KIT note published")
        XCTAssertEqual(euclideousDrumMixScaled(50, mix: 100), 39, "DRUM: 50 × 100 ÷ 127")
        // review 2026-12-08: a second DRUM lane (lane 3) publishes its own bytes from its own output; a MELODIC lane publishes nothing;
        // the stop edge clears every strip ("–", kit drum 1 before any).
        var l3 = engineLine(); l3.swapOn = true; l3.swapMode = .layer; l3.swapOf = 1; l3.swapHits = 1; l3.drumNote = 40; l3.drumPool = [UInt8](repeating: 41, count: 8)
        l3.drumVelLevel = 25; l3.drumVelAccent = 25; l3.kitVelLevel = 111; l3.kitVelAccent = 111
        l3.riffOutMask = 0b0100; l3.notesOutMask = 0b0100   // DRUM lanes default to output A since 599b2572 (Paul 2026-12-08); this check reads lane 3 on its own output C
        let mel = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        var checked3 = 0
        let (_, r3) = run(state(l, others: [mel, l3, EuclidLine(enabled: false)]), beats: 4) { router, e in
            guard let m3 = e.ons.last(where: { $0.cable == 3 && $0.note == 40 }), let k3 = e.ons.last(where: { $0.cable == 3 && $0.note == 41 }) else { return }
            XCTAssertEqual(Int((router.drumLiveVel >> 32) & 0xFF), Int(m3.vel), "lane 3 DRUM byte = its last sent main")
            XCTAssertEqual(Int((router.drumLiveVel >> 40) & 0xFF), Int(k3.vel), "lane 3 KIT byte = its last sent kit drum")
            XCTAssertEqual((router.drumLiveKitNotes >> 16) & 0xFF, 41, "lane 3's KIT note")
            if let m2 = e.ons.last(where: { $0.cable == 2 }) {   // VELOCITY GRID §3.2: a MELODIC lane publishes its RIFF part too (for its VELOCITY tab), never into the KIT notes
                XCTAssertEqual(Int((router.drumLiveVel >> 16) & 0xFF), Int(m2.vel), "the MELODIC lane 2's RIFF byte = its last sent riff note's velocity")
                XCTAssertEqual(Int((router.liveNotes >> 16) & 0xFF), Int(m2.note), "…and its note")
            }
            XCTAssertEqual((router.drumLiveKitNotes >> 8) & 0xFF, 0xFF, "the MELODIC lane 2 writes no KIT note")
            checked3 += 1
        }
        XCTAssertGreaterThan(checked3, 5)
        XCTAssertEqual(r3.drumLiveVel, 0, "the stop edge clears the strips"); XCTAssertEqual(r3.drumLiveKitNotes, 0xFFFF_FFFF); XCTAssertEqual(r3.liveNotes, ~0)
        let live = DrumLiveVelModel(); live.packed = 0x5A27; live.kitNotes = 0xFFFF_FF26
        XCTAssertEqual(live.velocity(lane: 0, kit: false), 0x27); XCTAssertEqual(live.velocity(lane: 0, kit: true), 0x5A)
        XCTAssertNil(live.velocity(lane: 1, kit: false)); XCTAssertEqual(live.kitNote(lane: 0), 38); XCTAssertNil(live.kitNote(lane: 1))
    }
}

#if canImport(AppKit)
import AppKit
#endif

/// DRUM VELOCITY TAB §6 tests 10–13 — the tab's frames, sliders, grids and riff tiles (pure functions; the views only place them).
final class DrumVelocityTabLayoutTests: XCTestCase {
    private func textW(_ s: String, _ size: CGFloat, _ wt: NSFont.Weight, mono: Bool, tracking: CGFloat = 0) -> CGFloat {
        let f = mono ? NSFont.monospacedSystemFont(ofSize: size, weight: wt) : NSFont.systemFont(ofSize: size, weight: wt)
        return ceil((s as NSString).size(withAttributes: [.font: f, .kern: tracking]).width)
    }

    // 10. Layout: body (two blocks) + buttons row; every frame inside the card at both references and every device layout; nothing clipped.
    func testLayout() {
        for (name, w, h) in DrumKitTabCardTests.cardAreas() {
            let L = euclideousDrumVelTabLayout(width: w, height: h)
            let card = CGRect(x: 0, y: 0, width: w, height: h).insetBy(dx: -0.01, dy: -0.01)
            for r in L.allFrames { XCTAssertTrue(card.contains(r), "\(name): \(r) inside the card") }
            XCTAssertEqual(L.buttons.maxY, h, accuracy: 0.01, "\(name): the buttons row sits at the bottom")
            XCTAssertEqual(L.blocks[1].maxY, L.body.maxY, accuracy: 0.01)
            XCTAssertEqual(L.stepperRow.maxY, L.body.maxY, accuracy: 0.01, "\(name): the open grid fills the body exactly (the card's height doesn't change)")
            XCTAssertGreaterThanOrEqual(L.thumbH, 32, "\(name): tracks at least 32 tall (Paul 2026-12-08)"); XCTAssertLessThanOrEqual(L.thumbH, 44)
            if name.contains("ref 1190") || name.contains("ref 814") { XCTAssertEqual(L.thumbH, 32) }
            XCTAssertEqual(L.stripRow.height, 14); XCTAssertEqual(L.buttons.height, 40); XCTAssertEqual(L.tile.size, CGSize(width: 52, height: 32))
            XCTAssertGreaterThanOrEqual(L.accentRow.maxY, L.levelRow.maxY); XCTAssertLessThanOrEqual(L.accentRow.maxY, L.blocks[0].height)
            XCTAssertGreaterThanOrEqual(L.levelRow.minY - L.stripRow.maxY, 0); XCTAssertEqual(L.levelRow.minY - L.stripRow.maxY, L.accentRow.minY - L.levelRow.maxY, accuracy: 0.01, "rows spaced evenly")
            XCTAssertGreaterThan(L.trackW, 200, "\(name): the tracks get the width")
            // review 2026-12-08: the name-over-note stack (centred on the strip row) stays inside the block and above LEVEL
            let stackTop = L.stripRow.midY - L.stripNameLineH, stackBottom = L.stripRow.midY + L.stripNameLineH
            XCTAssertGreaterThanOrEqual(stackTop, 0, "\(name): the name line inside the block"); XCTAssertLessThanOrEqual(stackBottom, L.levelRow.minY, "\(name): the note line clear of LEVEL")
            XCTAssertGreaterThanOrEqual(L.stripNameLineH, L.nameFont, "\(name): each line at least its font size")
            XCTAssertGreaterThan(L.barArea, 30, "\(name): the open grid's bars have room")
            for f in [L.nameFont, L.noteFont, L.stripValueFont, L.keyFont, L.sliderValueFont, L.buttonNameFont, L.summaryFont, L.chevronFont, L.gridFont] { XCTAssertGreaterThanOrEqual(f, 9, "no text below 9 pt") }
            // nothing clipped
            XCTAssertLessThanOrEqual(textW("ACCENT", L.keyFont, .heavy, mono: true, tracking: L.keyFont * 0.12), L.nameW, "\(name): ACCENT")
            XCTAssertLessThanOrEqual(textW("DRUM", L.nameFont, .heavy, mono: true, tracking: L.nameFont * 0.16), L.nameW)
            XCTAssertLessThanOrEqual(textW("127 C♯9", L.noteFont, .bold, mono: true), L.nameW)
            XCTAssertLessThanOrEqual(textW("127", L.sliderValueFont, .heavy, mono: true), L.valueW, "\(name): 127")
            XCTAssertLessThanOrEqual(textW("127", L.stripValueFont, .heavy, mono: true), L.valueW)
            XCTAssertLessThanOrEqual(textW("← 1/16 · FLIP · 127", L.summaryFont, .bold, mono: false), L.buttonColumn.width, "\(name): the longest summary")
            XCTAssertLessThanOrEqual(textW("127", L.gridFont, .heavy, mono: true), L.gridColumns[0].width)
            let header = textW("DRUM", L.nameFont, .heavy, mono: true, tracking: L.nameFont * 0.16) + 5 + textW("127 C♯9", L.noteFont, .bold, mono: true) + 5 + textW("127–127", L.gridFont, .medium, mono: true)
            XCTAssertLessThanOrEqual(header, L.wellInner.width)
            func f(_ r: CGRect) -> String { String(format: "(%.1f,%.1f %.1f×%.1f)", r.minX, r.minY, r.width, r.height) }
            print("DRUM VELOCITY TAB \(name) \(String(format: "%.2f × %.2f", w, h)): body \(f(L.body)) buttons \(f(L.buttons)) blocks \(f(L.blocks[0])) \(f(L.blocks[1])) "
                  + "rows strip \(f(L.stripRow)) level \(f(L.levelRow)) accent \(f(L.accentRow)) name \(L.nameW) track x \(L.trackX) w \(String(format: "%.1f", L.trackW)) value \(L.valueW) "
                  + "buttonsF \(f(L.buttonFrames[0])) \(f(L.buttonFrames[1])) tile \(f(L.tile)) column \(f(L.buttonColumn)) chevron \(f(L.chevron)) "
                  + "well \(f(L.well)) inner \(f(L.wellInner)) col0 \(f(L.gridColumns[0])) barArea \(String(format: "%.1f", L.barArea)) move \(f(L.moveBand)) steppers \(f(L.stepperRow)) cell \(f(L.stepperCells[0]))")
        }
    }

    // 11. Sliders: a touch maps to the value (jump), steps of 1 across the track, pushing as test 5, reset to §1.2.
    func testSliders() {
        let w: CGFloat = 247.67
        XCTAssertEqual(euclideousDrumVelSliderValue(x: 0, width: w), 1); XCTAssertEqual(euclideousDrumVelSliderValue(x: w, width: w), 127)
        XCTAssertEqual(euclideousDrumVelSliderValue(x: -20, width: w), 1); XCTAssertEqual(euclideousDrumVelSliderValue(x: w + 20, width: w), 127)
        var prev = 1
        for i in 0...2000 {
            let v = euclideousDrumVelSliderValue(x: w * CGFloat(i) / 2000, width: w)
            XCTAssertLessThanOrEqual(v - prev, 1, "steps of 1"); XCTAssertGreaterThanOrEqual(v, prev); prev = v
        }
        for v in 1...127 { XCTAssertEqual(euclideousDrumVelSliderValue(x: euclideousDrumVelSliderX(v, width: w), width: w), v, "thumb centred on its value") }
        var l = EuclidLine(); l.laneMode = .drum
        l.drumVelLevel = 100; l.drumVelAccent = 104
        euclideousDrumVelApply(&l, kit: false, accentRow: false, value: 110)
        XCTAssertEqual([l.drumVelLevelResolved, l.drumVelAccentResolved], [110, 110], "LEVEL pushes ACCENT")
        l.kitVelLevel = 64; l.kitVelAccent = 70
        euclideousDrumVelApply(&l, kit: true, accentRow: true, value: 50)
        XCTAssertEqual([l.kitVelLevelResolved, l.kitVelAccentResolved], [50, 50], "ACCENT pushes LEVEL")
        XCTAssertEqual([l.drumVelLevelResolved, l.drumVelAccentResolved], [110, 110], "KIT's slider never touches DRUM")
        euclideousDrumVelReset(&l, kit: false)
        XCTAssertEqual([l.drumVelLevelResolved, l.drumVelAccentResolved], [70, 100]); XCTAssertEqual([l.kitVelLevelResolved, l.kitVelAccentResolved], [50, 50])
        euclideousDrumVelReset(&l, kit: true)
        XCTAssertEqual([l.kitVelLevelResolved, l.kitVelAccentResolved], [60, 90])
        let band = euclideousDrumVelBand(level: 84, accent: 84, width: w)
        XCTAssertEqual(band.upperBound - band.lowerBound, 2, accuracy: 0.001, "the band never narrower than 4 (→ 2)")
    }

    // 12. Grids: open / switch / close; the controls write only their walk's fields.
    func testGrids() {
        XCTAssertEqual(euclideousDrumVelOpenAfterTap(0, kit: false), 1); XCTAssertEqual(euclideousDrumVelOpenAfterTap(1, kit: true), 2)
        XCTAssertEqual(euclideousDrumVelOpenAfterTap(2, kit: true), 0); XCTAssertEqual(euclideousDrumVelOpenAfterTap(2, kit: false), 1)
        let edits: [EuclideousDrumWalkEdit] = [.direction(.reverse), .every(.s4), .length(5), .shift(3), .stride(3), .toggleFlip]
        for kit in [false, true] {
            var l = EuclidLine(); l.laneMode = .drum; l.copyDrumWalkToKitWalk()
            let before = l
            for e in edits { euclideousDrumWalkApply(&l, kit: kit, e) }
            let mine = kit ? l.kitWalk : l.drumWalk, other = kit ? l.drumWalk : l.kitWalk, otherBefore = kit ? before.drumWalk : before.kitWalk
            XCTAssertEqual(other, otherBefore, "kit=\(kit): the other walk is untouched")
            XCTAssertEqual(mine.direction, .reverse); XCTAssertEqual(mine.every, .s4); XCTAssertEqual(mine.length, 5)
            XCTAssertEqual(mine.shift, 3); XCTAssertEqual(mine.stride, 3); XCTAssertTrue(mine.flip)
        }
    }

    // 13. Riff tiles: the MELODIC tile's geometry scaled cell for cell; the DRUM and KIT playing cells follow their own walks (as the engine anchors them).
    func testRiffTiles() {
        let mel = euclideousRiffTileGeometry(width: 54.6, height: 54.6, gapX: 1.4, gapY: 1.4, radius: 1)
        XCTAssertEqual(euclideousRiffTileGeometryScaled(width: 54.6, height: 54.6), mel, "at the melodic tile's size the drum tile IS the melodic tile")
        let d = euclideousRiffTileGeometryScaled(width: 52, height: 32)
        let sx: CGFloat = 52 / 54.6, sy: CGFloat = 32 / 54.6
        for col in 0..<8 { for rank in 1...8 {
            let m = mel.cell(col: col, rank: rank), c = d.cell(col: col, rank: rank)
            XCTAssertEqual(c.minX, m.minX * sx, accuracy: 0.001); XCTAssertEqual(c.minY, m.minY * sy, accuracy: 0.001)
            XCTAssertEqual(c.width, m.width * sx, accuracy: 0.001); XCTAssertEqual(c.height, m.height * sy, accuracy: 0.001)
        } }
        XCTAssertEqual(d.cell(col: 7, rank: 1).maxX, 52, accuracy: 0.001); XCTAssertEqual(d.cell(col: 7, rank: 1).maxY, 32, accuracy: 0.001)
        // the playing cells: the display column == the engine's column (same anchor) for each walk, with and without an ALL chain
        var l = EuclidLine(); l.laneMode = .drum
        l.drumRiffEvery = .s16; l.drumVelDirection = .forward; l.drumVelStride = 3   // VELOCITY GRID §1.2: the DRUM walk's own fields
        l.kitRiffEvery = .s4; l.kitRiffDirection = .reverse; l.kitRiffFlip = true; l.kitRiffLen = 5; l.kitRiffShift = 2
        for chain in [[UInt8](), [3, 2]] {
            var differ = 0
            for i in 0..<(16 * 12) {
                let beat = Double(i) / 4 + 0.01
                let anchor = euclideousAllRestartAtOrBeforeNoAlloc(beat: beat, barBeats: 4, chain: chain)
                for w in [l.drumWalk, l.kitWalk] {
                    let engine = euclideousDrumWalkColumn(positionSixteenths: max(0, beat - anchor) * 4, unit16: w.every.unitSixteenths(beatsPerBar: 4), direction: w.direction,
                                                          length: w.length, shift: w.shift, stride: w.stride)
                    XCTAssertEqual(w.column(atMusicalBeat: beat, beatsPerBar: 4, allChain: chain), engine)
                }
                if l.drumWalk.column(atMusicalBeat: beat, beatsPerBar: 4, allChain: chain) != l.kitWalk.column(atMusicalBeat: beat, beatsPerBar: 4, allChain: chain) { differ += 1 }
            }
            XCTAssertGreaterThan(differ, 50, "the two playing cells move independently")
        }
    }
}

/// DRUM VELOCITY TAB §4 — the other displays read the same walk the engine plays.
final class DrumVelocityTabDisplayTests: XCTestCase {
    func testArrowSeatFollowsTheDrumWalk() {
        var l = EuclidLine(); l.laneMode = .drum; l.drumRiffEvery = .s8; l.drumVelStride = 3; l.drumVelShift = 2   // VELOCITY GRID §1.2: the DRUM walk's own fields
        let ranks = [3, 0, 5, 8, 1, 2, 7, 6], w = l.drumWalk
        for i in 0..<64 {
            let beat = Double(i) * 0.25 + 0.01
            let s = w.arrowSeat(lane: 2, atMusicalBeat: beat, beatsPerBar: 4, allChain: [], ranks: ranks)
            let c = w.column(atMusicalBeat: beat, beatsPerBar: 4, allChain: [])
            XCTAssertEqual(s.column, c); XCTAssertEqual(s.hollow, ranks[c] == 0); if ranks[c] > 0 { XCTAssertEqual(s.rank, ranks[c]) }
            XCTAssertEqual(s.heading, .right); XCTAssertEqual(s.lane, 2)
        }
        var r = l; r.drumVelDirection = .reverse
        XCTAssertEqual(r.drumWalk.arrowSeat(lane: 0, atMusicalBeat: 1, beatsPerBar: 4, allChain: [], ranks: ranks).heading, .left)
        var p = l; p.drumVelDirection = .pingpong; p.drumVelStride = 1; p.drumVelShift = 0
        let seats = (0..<16).map { p.drumWalk.arrowSeat(lane: 0, atMusicalBeat: Double($0) * 0.5 + 0.01, beatsPerBar: 4, allChain: [], ranks: ranks) }
        XCTAssertTrue(seats.contains { $0.heading == .left } && seats.contains { $0.heading == .right }, "PING-PONG turns at its ends")
    }
}


/// Adversarial review 2026-12-08: the KIT walk survives save/reload untouched; MIX VEL edits and resets keep DRUM lanes at their 127 defaults.
final class DrumVelocityTabReviewTests: XCTestCase {
    private func roundTrip(_ l: EuclidLine) -> EuclidLine { try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l)) }

    func testAnUntouchedKitWalkSurvivesAReload() {
        // the session switch on a FRESH lane (every DRUM walk field nil) — then the DRUM walk is edited, KIT is not
        var lines = euclideousSetSessionMode([EuclidLine](repeating: EuclidLine(), count: 4), drum: true)
        XCTAssertFalse(lines[0].kitWalkUnset, "the KIT walk is stored explicitly at creation")
        lines[0].riffDir = .reverse; lines[0].riffLength = 5
        let back = roundTrip(lines[0])
        XCTAssertEqual(back.kitWalk.direction, .forward); XCTAssertEqual(back.kitWalk.length, 8)
        XCTAssertEqual(back.kitWalk, lines[0].kitWalk, "what plays before the save plays after it")
        // CONVERT TO DRUM's edit (the same `ensureKitWalk` the page calls)
        var c = EuclidLine(); c.laneMode = .drum; c.ensureKitWalk(); c.riffInvert = true; c.riffRotate = 3
        XCTAssertEqual(roundTrip(c).kitWalk, c.kitWalk)
        XCTAssertFalse(roundTrip(c).kitWalk.flip)
        // POOL OUTPUTS §2.2: APPLY TO ALL is gone — every lane made DRUM by the session switch, from MELODIC lanes with walks edited
        var m = EuclidLine(); m.riffDir = .pingpong; m.riffLength = 6
        var a = euclideousSetSessionMode([EuclidLine](repeating: m, count: 4), drum: true)
        for i in 1..<4 { XCTAssertFalse(a[i].kitWalkUnset, "lane \(i)"); a[i].riffDir = .reverse; XCTAssertEqual(roundTrip(a[i]).kitWalk.direction, .forward) }
        // a branch-era DRUM lane (no KIT keys) still copies its DRUM walk once, and is stable from then on
        var old = EuclidLine(); old.laneMode = .drum; old.riffDir = .reverse; old.riffLength = 3
        var once = roundTrip(old)
        XCTAssertEqual(once.kitWalk.direction, .reverse); XCTAssertEqual(once.kitWalk.length, 3)
        once.riffDir = .forward; once.riffLength = 8
        XCTAssertEqual(roundTrip(once).kitWalk.direction, .reverse, "no second copy")
    }

    func testMixVelOnADrumLaneKeepsTheOtherPartAt127() {
        var d = EuclidLine(); d.laneMode = .drum
        euclideousMixSliderWrite(&d, kind: .velocity, notes: false, value: 110)
        XCTAssertEqual(d.mixRiffVelResolved, 110); XCTAssertEqual(d.mixNotesVelResolved, 127, "the KIT part keeps 127")
        var d2 = EuclidLine(); d2.laneMode = .drum
        euclideousMixPadWrite(&d2, notes: false, gate: 0.5, velocity: 90)
        XCTAssertEqual(d2.mixNotesVelResolved, 127, "the MIX pad too")
        // double-tap: 127 on DRUM (both parts), 100 on MELODIC
        var r = EuclidLine(); r.laneMode = .drum; r.velocityAbsolute = 40; r.notesVelocity = 50
        euclideousMixSliderReset(&r, kind: .velocity, notes: false); euclideousMixSliderReset(&r, kind: .velocity, notes: true)
        XCTAssertEqual([r.mixRiffVelResolved, r.mixNotesVelResolved], [127, 127])
        var m = EuclidLine(); m.laneMode = .melodic; m.velocityAbsolute = 40; m.notesVelocity = 50
        euclideousMixSliderReset(&m, kind: .velocity, notes: false); euclideousMixSliderReset(&m, kind: .velocity, notes: true)
        XCTAssertEqual([m.mixRiffVelResolved, m.mixNotesVelResolved], [100, 100])
        // MELODIC unchanged: the pin still takes the melodic notes value
        var mel = EuclidLine(); mel.laneMode = .melodic
        euclideousMixSliderWrite(&mel, kind: .velocity, notes: false, value: 110)
        XCTAssertEqual(mel.notesVelocity, 100)
    }
}
