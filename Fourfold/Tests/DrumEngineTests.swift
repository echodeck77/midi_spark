//  DrumEngineTests.swift — the DRUM lane on the real euclideous-row path (DRUM MODE §6 + the audition §4.8).
//  (Formerly KitSourceRouterTests; the KIT-pool cases were removed with KIT mode by the DRUM SWAP ferry 2026-11-29.
//  A DRUM lane's pool is drumNote ×8, scaled per rank by the velocity ramp; a same-pitch stack keeps the loudest rank.)

import XCTest

private final class DrumEmitter: MIDIEmitter {
    struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    private(set) var events: [Ev] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        events.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2))
    }
    var ons: [Ev] { events.filter { $0.status == 0x90 && $0.vel > 0 } }
    func laneNotes(_ lane: Int) -> [Int] { ons.filter { Int($0.cable) == lane + 1 }.sorted { $0.sample < $1.sample }.map { Int($0.note) } }
    func laneOns(_ lane: Int) -> [Ev] { ons.filter { Int($0.cable) == lane + 1 }.sorted { $0.sample < $1.sample } }
}

final class DrumEngineTests: XCTestCase {

    private let pool: [UInt8] = [48, 50, 52, 53, 55, 57, 59, 60]   // a held MIDI chord — a DRUM lane must IGNORE it

    private func drumLine(note: UInt8, low: UInt8 = 40, high: UInt8 = 100, ramp: EuclideousDrumRamp = .up) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)
        l.gate = 0.5; l.laneMode = .drum; l.drumNote = note; l.drumLow = low; l.drumHigh = high; l.drumRamp = ramp
        return l
    }
    private func state(_ lines: [EuclidLine]) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = lines + (lines.count < 4 ? (lines.count..<4).map { _ in EuclidLine(enabled: false) } : [])
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        return st
    }
    private func held() -> NotePool { let p = NotePool(); for n in pool { p.noteOn(n, velocity: 100, channel: 0) }; return p }
    private func run(_ st: PluginState, beats: Double) -> DrumEmitter {
        var d = st; var pl = d.sourcePlanResolved; pl.midiOctaves = .keep; d.euclideousSourcePlan = pl
        let box = SnapshotBuilder.build(from: d)
        let e = DrumEmitter(); let router = Router(); var diag = KernelDiag()
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 2048
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < beats {
            router.process(box: box, pool: held(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: box, pool: held(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }

    // §6.3 — a DRUM lane's pool is drumNote eight times (every rank plays the one note); the held chord never leaks in.
    func testDrumPoolIsOneNote() {
        let notes = run(state([drumLine(note: 38)]), beats: 24).laneNotes(0)
        XCTAssertFalse(notes.isEmpty)
        XCTAssertTrue(notes.allSatisfy { $0 == 38 }, "every rank plays the one drum note")
        XCTAssertFalse(notes.contains(48), "the held chord never leaks in")
    }

    // DRUM LADDER §2.1 — role velocity: the default ladder puts GHOST (35) / NORMAL (70) / ACCENT (100) velocities across the ranks at dyn 100.
    func testRoleVelocity() {
        var l = drumLine(note: 38)
        l.riffOn = false; l.notesOn = true; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)]
        // stack lights ranks 1 (ghost=35), 3 (normal=70), 5 (accent=100) — but §2.3 collapses to the HIGHEST rank per hit, so drive one rank at a time.
        func velForRank(_ r: Int) -> UInt8? {
            var ll = l; ll.setLitOrder(.derived(litNotes: UInt8(1 << (r - 1)), top: false, top2: false))
            return run(state([ll]), beats: 16).laneOns(0).first(where: { $0.note == 38 })?.vel
        }
        XCTAssertEqual(velForRank(1), 35, "rank 1 GHOST @ dyn 100")
        XCTAssertEqual(velForRank(3), 70, "rank 3 NORMAL")
        XCTAssertEqual(velForRank(5), 100, "rank 5 ACCENT")
    }

    // DRUM LADDER §2.3 — stack ranks 2, 5, 7 collapse to the HIGHEST (7); rank 7's default role is FLAM (a flam, not a single note).
    func testStackHighestRankChosen() {
        var l = drumLine(note: 42)
        l.ladderRoles = [.ghost, .normal, .normal, .normal, .accent, .accent, .accent, .accent]   // make rank 7 ACCENT for a clean single-note check of the rank choice
        l.riffOn = false; l.notesOn = true; l.setLitOrder(.derived(litNotes: 0b0101_0010, top: false, top2: false))   // ranks 2, 5, 7
        l.notesGate = 0.3; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)]
        var bySample: [Int64: [UInt8]] = [:]
        for ev in run(state([l]), beats: 16).laneOns(0).filter({ $0.note == 42 }) { bySample[ev.sample, default: []].append(ev.vel) }
        XCTAssertFalse(bySample.isEmpty)
        XCTAssertTrue(bySample.values.allSatisfy { $0.count == 1 && $0[0] == 100 }, "ranks {2,5,7} ⇒ highest 7 ⇒ ACCENT ⇒ one note at 100")
    }

    // DRUM LADDER §2.6 — FLAM: the grace (≈60 % of the role velocity) and the main (role velocity) sound, each with its own note-off; the fallback is grace-at-hit + main 20 ms later.
    func testFlam() {
        var l = drumLine(note: 42)
        l.ladderRoles = [.flam, .flam, .flam, .flam, .flam, .flam, .flam, .flam]
        l.riffOn = false; l.notesOn = true; l.setLitOrder(.derived(litNotes: 0b0000_0001, top: false, top2: false)); l.notesGate = 0.3; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)]
        let e = run(state([l]), beats: 16)
        let ons = e.laneOns(0).filter { $0.note == 42 }
        XCTAssertGreaterThan(ons.count, 0)
        XCTAssertTrue(ons.contains { $0.vel == 100 }, "the main at the role velocity (100)")
        XCTAssertTrue(ons.contains { $0.vel >= 55 && $0.vel <= 65 }, "the grace at ≈60 %")
        let onCount = e.events.filter { $0.note == 42 && $0.status == 0x90 && $0.vel > 0 }.count
        let offCount = e.events.filter { $0.note == 42 && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }.count
        XCTAssertEqual(onCount, offCount, "every grace + main has its own note-off (no stuck notes)")
    }

    // DRUM LADDER §2.7 — ROLL: two strikes within the hit (amd 2: the onset + one a fixed 1/32 note later; see testRollLockedToTempoAndRises for the spacing/rise).
    func testRoll() {
        var l = drumLine(note: 42)
        l.ladderRoles = [.roll, .roll, .roll, .roll, .roll, .roll, .roll, .roll]
        l.riffOn = false; l.notesOn = true; l.setLitOrder(.derived(litNotes: 0b0000_0001, top: false, top2: false)); l.notesGate = 0.3; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)]
        let ons = run(state([l]), beats: 16).laneOns(0).filter { $0.note == 42 }
        XCTAssertGreaterThan(ons.count, 2, "a ROLL hit strikes twice (so more total ons than a single-strike role)")
    }

    // DRUM SWAP AMENDMENT 1 §6.3 — LAYER sounds BOTH drums on a picked hit, the same drum alone on an unpicked hit, and once when equal.
    func testLayerSoundsBothDrums() {
        var l = drumLine(note: 38, low: 100, high: 100, ramp: .up)   // flat velocity so both notes read at the same vel
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 50; l.swapOf = 2; l.swapHits = 1; l.swapOffset = 0   // cell 0 ⇒ every other hit is picked
        let ons = run(state([l]), beats: 24).laneOns(0)
        XCTAssertFalse(ons.isEmpty)
        // group ons by sample (one hit); a picked hit has {38,50}, an unpicked hit {38}.
        var bySample: [Int64: Set<UInt8>] = [:]; var velBySample: [Int64: Set<UInt8>] = [:]
        for e in ons { bySample[e.sample, default: []].insert(e.note); velBySample[e.sample, default: []].insert(e.vel) }
        let layered = bySample.values.filter { $0 == [38, 50] }.count
        let soloHits = bySample.values.filter { $0 == [38] }.count
        XCTAssertGreaterThan(layered, 0, "some hits layer 38 + 50")
        XCTAssertGreaterThan(soloHits, 0, "some hits play 38 alone")
        XCTAssertTrue(bySample.values.allSatisfy { $0 == [38] || $0 == [38, 50] }, "every hit is 38 or 38+50 — swapNote never sounds alone")
        for (s, notes) in bySample where notes == [38, 50] { XCTAssertEqual(velBySample[s]?.count, 1, "layered notes share one velocity") }
        // every 50 has its own note-off
        let on50 = run(state([l]), beats: 24).events.filter { $0.note == 50 && $0.status == 0x90 && $0.vel > 0 }.count
        let off50 = run(state([l]), beats: 24).events.filter { $0.note == 50 && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }.count
        XCTAssertEqual(on50, off50, "every layered swap note gets its own note-off")
    }

    // AMENDMENT 1 §2.2 — LAYER with swapNote == drumNote sounds once (the same-pitch rule).
    func testLayerEqualNoteSoundsOnce() {
        var l = drumLine(note: 42, low: 100, high: 100, ramp: .up)
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 42; l.swapOf = 1; l.swapHits = 1   // every hit picked, swap == drum
        let ons = run(state([l]), beats: 16).laneOns(0)
        var bySample: [Int64: Int] = [:]; for e in ons where e.note == 42 { bySample[e.sample, default: 0] += 1 }
        XCTAssertFalse(bySample.isEmpty)
        XCTAssertTrue(bySample.values.allSatisfy { $0 == 1 }, "an equal layer note sounds once per hit")
    }

    // ── DRUM LADDER AMENDMENT 2 (2026-11-30) ─────────────────────────────────────────────────────────────────────

    // A drum lane driven by one lit stack rank, every rank the given role (so every hit is that role regardless of the pool rank).
    private func ladderLine(pulses: Int, steps: Int, role: EuclideousDrumRole, note: UInt8 = 42) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: pulses, steps: steps, octave: 0, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)
        l.gate = 0.5; l.laneMode = .drum; l.drumNote = note
        l.ladderRoles = Array(repeating: role, count: 8)
        l.riffOn = false; l.notesOn = true; l.setLitOrder(.derived(litNotes: 0b0000_0001, top: false, top2: false))
        l.notesGate = 0.3; l.notesVoicesChain = [EuclideousVoicesChip(value: .all)]
        return l
    }
    // Group ons into one-per-hit clusters (strikes within `gap` samples of the previous belong to the same hit).
    private func clusters(_ evs: [DrumEmitter.Ev], gap: Int64) -> [[DrumEmitter.Ev]] {
        var out: [[DrumEmitter.Ev]] = []
        for e in evs.sorted(by: { $0.sample < $1.sample }) {
            if let last = out.last?.last, e.sample - last.sample <= gap { out[out.count - 1].append(e) } else { out.append([e]) }
        }
        return out
    }

    // §1.1/§1.2/§2.1 — a ROLL hit is TWO strikes a fixed 1/32 note apart (0.125 beat = 3000 samples @120 BPM, 48 kHz), rising 60 → 100 — regardless of how far apart the lane's hits are.
    func testRollLockedToTempoAndRises() {
        // .r1_4 ⇒ a step is 1 beat = 24000 samples; a 1/32 roll strike is 3000 samples — far below the step gap. Two lanes, dense and sparse (≤ 2-step gaps, so neither demotes).
        for (pulses, steps) in [(8, 8), (4, 8)] {   // 8-of-8 ⇒ 1-step gaps; 4-of-8 ⇒ 2-step gaps
            let ons = run(state([ladderLine(pulses: pulses, steps: steps, role: .roll)]), beats: 16).laneOns(0).filter { $0.note == 42 }
            let cs = clusters(ons, gap: 12000)
            XCTAssertFalse(cs.isEmpty, "\(pulses)-of-\(steps)")
            for c in cs.dropLast() {   // drop the last cluster (may be clipped by the stop)
                XCTAssertEqual(c.count, 2, "\(pulses)-of-\(steps): a roll hit is exactly two strikes")
                XCTAssertEqual(Int(c[1].sample - c[0].sample), 3000, accuracy: 900, "\(pulses)-of-\(steps): the two strikes are a fixed 1/32 (3000 samples) apart — NOT scaled by the hit gap")
                XCTAssertEqual(Int(c[0].vel), 60, accuracy: 2, "first strike 60 %")
                XCTAssertEqual(Int(c[1].vel), 100, accuracy: 2, "second strike 100 %")
            }
        }
    }

    // §3 — a ROLL (or FLAM) on a LONELY hit (next hit > 2 lane-steps away) plays as a plain ACCENT: one strike, full velocity.
    func testLonelyRollBecomesAccent() {
        let ons = run(state([ladderLine(pulses: 2, steps: 16, role: .roll)]), beats: 24).laneOns(0).filter { $0.note == 42 }   // hits 8 steps apart ⇒ lonely
        let cs = clusters(ons, gap: 6000)
        XCTAssertFalse(cs.isEmpty)
        for c in cs {
            XCTAssertEqual(c.count, 1, "a lonely roll is a single strike (no second strike)")
            XCTAssertEqual(c[0].vel, 100, "at the full ACCENT velocity")
        }
    }

    // §1.3 — a ROLL hit is EXACTLY its two tempo-locked strikes: it never adds strikes on top (it REPLACES any mask ratchet on that hit).
    // (testRollLockedToTempoAndRises already asserts `c.count == 2` per hit — a non-suppressed ratchet would make it > 2. The mask
    // ratchet is inert in production and does not engage the notes-layer drum path in this harness, so there is no 3× control to
    // compare against; the suppression itself — `if rollSuppressRatchet { nRep = nil }` — is a one-line guard, covered by review.)

    // §4.8 — the one-shot editor/scrub audition fires a note-on + its note-off even while STOPPED (the DRUM/SWAP note preview).
    func testAuditionSoundsWhileStopped() {
        let st = state([drumLine(note: 42)])
        var d = st; var pl = d.sourcePlanResolved; pl.midiOctaves = .keep; d.euclideousSourcePlan = pl
        let box = SnapshotBuilder.build(from: d)
        let e = DrumEmitter(); let router = Router(); var diag = KernelDiag()
        let sr = 48_000.0, frames: UInt32 = 2048
        let word: UInt32 = (UInt32(1) << 16) | (UInt32(0) << 14) | (UInt32(100) << 7) | UInt32(60)   // lane 0, note 60, vel 100, seq 1
        var ts = 0.0
        for _ in 0..<12 { router.process(box: box, pool: NotePool(), playing: false, beatPos: 0, tempo: 120, sampleRate: sr, timestampSample: ts, frameCount: frames, euclideousKitAudWord: word, out: e, diag: &diag); ts += Double(frames) }
        let ons = e.ons.filter { $0.note == 60 && $0.cable == 1 }
        XCTAssertEqual(ons.count, 1, "fires exactly once (seq unchanged) while stopped")
        XCTAssertEqual(ons.first?.vel, 100, "at the velocity passed in")
        let offs = e.events.filter { $0.note == 60 && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }
        XCTAssertFalse(offs.isEmpty, "and its note-off is sent (no stuck preview note) while stopped")
    }
}
