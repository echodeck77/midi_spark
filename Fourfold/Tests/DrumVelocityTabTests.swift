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
        // creation by the session switch copies the DRUM walk at that time; a later DRUM edit leaves KIT alone
        var m = EuclidLine(); m.laneMode = .melodic; m.riffDir = .reverse; m.riffLength = 4
        var lines = euclideousSetSessionMode([m, m, m, m], drum: true)
        XCTAssertEqual(lines[0].kitWalk.direction, .reverse); XCTAssertEqual(lines[0].kitWalk.length, 4)
        lines[0].riffLength = 6
        XCTAssertEqual(lines[0].kitWalk.length, 4)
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
    private func state(_ l: EuclidLine, ranks: [Int] = [1, 2, 3, 4, 5, 6, 7, 8], emitters: EmitterRatchetSet? = nil) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: ranks)
        c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        st.euclideousEmitterRatchets = emitters
        return st
    }
    private func run(_ st: PluginState, beats: Double = 8, probe: ((Router, DVEmitter) -> Void)? = nil) -> (DVEmitter, Router) {
        let box = SnapshotBuilder.build(from: st)
        let e = DVEmitter(), router = Router(); var diag = KernelDiag()
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 512
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < beats {
            router.process(box: box, pool: NotePool(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            probe?(router, e)
            ts += Double(frames)
        }
        router.process(box: box, pool: NotePool(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return (e, router)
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
        let live = DrumLiveVelModel(); live.packed = 0x5A27; live.kitNotes = 0xFFFF_FF26
        XCTAssertEqual(live.velocity(lane: 0, kit: false), 0x27); XCTAssertEqual(live.velocity(lane: 0, kit: true), 0x5A)
        XCTAssertNil(live.velocity(lane: 1, kit: false)); XCTAssertEqual(live.kitNote(lane: 0), 38); XCTAssertNil(live.kitNote(lane: 1))
    }
}
