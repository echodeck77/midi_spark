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
        l.drumRiffIn = false   // DRUM RIFF (ferry 2026-12-05): these cases cover the OUT (INTENSITY/ladder) path, which §2.6 keeps byte-identical to pre-ferry; the IN path is in testDrumRiff*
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

    // ALT-DRUMS ferry (2026-12-04) acceptance §8 — a DRUM lane's ALT DRUM band NOTE override, UNIT HIT, MAIN 3 / ALT 1: every 4th hit plays the override note (the "closed hat → open hat on the 4th" case).
    func testAltNoteOverrideOnMainDrum() {
        var l = drumLine(note: 38); l.riffOn = true; l.notesOn = false
        l.altUnit = .hit; l.altMainCount = 3; l.altAltCount = 1
        l.altRiff = EuclideousAltPart(noteOn: true, note: 50)   // the DRUM band's NOTE override → the open hat
        let notes = run(state([l]), beats: 16).laneNotes(0)
        XCTAssertGreaterThan(notes.count, 8)
        for (i, n) in notes.enumerated() { XCTAssertEqual(n, i % 4 == 3 ? 50 : 38, "hit \(i): MMMA ⇒ every 4th is the override") }
    }
    // §2/§3 — the SWAP band's NOTE override hits the SECOND drum only; the main is untouched. (LAYER lane so both sound.)
    func testAltNoteOverrideOnSecondDrum() {
        var l = drumLine(note: 38); l.riffOn = true; l.notesOn = true
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 50; l.drumPool = [UInt8](repeating: 50, count: 8); l.swapHits = 7; l.swapOf = 7
        l.altUnit = .hit; l.altMainCount = 3; l.altAltCount = 1
        l.altNotes = EuclideousAltPart(noteOn: true, note: 70)   // the SWAP band's NOTE override
        let ons = run(state([l]), beats: 16).laneOns(0)
        XCTAssertTrue(ons.contains { $0.note == 38 }, "the MAIN drum (38) is unaffected")
        XCTAssertTrue(ons.contains { $0.note == 70 }, "the SECOND drum plays the override (70) on ALT hits")
        XCTAssertTrue(ons.contains { $0.note == 50 }, "and its own note (50) on MAIN hits")
    }
    // §2/§4 — VEL and GATE overrides on the DRUM band change the main drum's emitted velocity and note-off length on ALT hits; a lane with no pill on is byte-identical to no ALT.
    func testAltVelGateOverrideOnDrum() {
        func run38(_ setup: (inout EuclidLine) -> Void) -> DrumEmitter {
            var l = drumLine(note: 38); l.riffOn = true; l.notesOn = false
            l.ladderRoles = Array(repeating: .accent, count: 8); l.dyn = 100   // flat role ⇒ the emitted vel is the base, so an override shows
            l.altUnit = .hit; l.altMainCount = 3; l.altAltCount = 1
            setup(&l); return run(state([l]), beats: 16)
        }
        let velOns = run38 { $0.altRiff = EuclideousAltPart(velOn: true, vel: 40) }.laneOns(0).filter { $0.note == 38 }
        XCTAssertTrue(velOns.contains { $0.vel == 40 }, "ALT hits carry the VEL override (40)")
        XCTAssertTrue(velOns.contains { $0.vel == 100 }, "MAIN hits keep the base (100)")
        // GATE: off-lengths differ when a GATE override is set (shorter gate ⇒ shorter note). Compare the set of (on→off) durations.
        func offLens(_ e: DrumEmitter) -> Set<Int64> {
            let evs = e.events.filter { $0.note == 38 }
            var ons: [Int64: Int64] = [:]; var lens = Set<Int64>()
            for ev in evs { if ev.status == 0x90 && ev.vel > 0 { ons[Int64(ev.cable)] = ev.sample }
                            else if let on = ons[Int64(ev.cable)] { lens.insert(ev.sample - on); ons[Int64(ev.cable)] = nil } }
            return lens
        }
        let withGate = offLens(run38 { $0.altRiff = EuclideousAltPart(gateOn: true, gate: 10) })   // very short gate on ALT hits
        let noGate = offLens(run38 { _ in })
        XCTAssertNotEqual(withGate, noGate, "a GATE override changes the drum note-off length on ALT hits")
    }

    // DRUM LANE STRIP (ferry 2026-12-01, §1.3/§6.3) — the drum sounds through PLAY DRUM (riffOn); every hit plays the ladder's
    // MIDDLE rung (rank 4) at INTENSITY 0, moved by the Y-axis INTENSITY. The riff position and the stack ranks no longer matter.
    // Default ladder: rank 1 GHOST (35), rank 4 NORMAL (70), rank 6 ACCENT (100) at dyn 100. INTENSITY step 3 = +0 (rank 4), 5 = +2 (rank 6), 0 = −3 (rank 1).
    func testRungIsMiddleRungMovedByIntensity() {
        func velAtIntensity(_ step: Int?) -> UInt8? {
            var l = drumLine(note: 38); l.drumPadYValue = step   // Y defaults to INTENSITY
            return run(state([l]), beats: 16).laneOns(0).first(where: { $0.note == 38 })?.vel
        }
        XCTAssertEqual(velAtIntensity(nil), 70, "INTENSITY neutral ⇒ rank 4 ⇒ NORMAL 70")
        XCTAssertEqual(velAtIntensity(3), 70, "INTENSITY +0 ⇒ rank 4 ⇒ NORMAL 70")
        XCTAssertEqual(velAtIntensity(5), 100, "INTENSITY +2 ⇒ rank 6 ⇒ ACCENT 100")
        XCTAssertEqual(velAtIntensity(0), 35, "INTENSITY −3 ⇒ rank 1 ⇒ GHOST 35")
    }

    // §6.3 — riff position and the stack's lit ranks change NOTHING on a drum lane: whatever the stack/riff, every hit is rank 4 (NORMAL 70).
    func testRiffAndStackDoNotAffectDrumRank() {
        func vel(_ mutate: (inout EuclidLine) -> Void) -> Set<UInt8> {
            var l = drumLine(note: 38); mutate(&l)
            return Set(run(state([l]), beats: 16).laneOns(0).filter { $0.note == 38 }.map { $0.vel })
        }
        let plain = vel { _ in }
        XCTAssertEqual(plain, [70], "rank 4 NORMAL on every hit")
        XCTAssertEqual(vel { $0.setLitOrder(.derived(litNotes: 0b1111_1111, top: true, top2: true)) }, [70], "every stack rank lit ⇒ still rank 4")
        XCTAssertEqual(vel { $0.notesOn = false }, [70], "PLAY SWAP off ⇒ the main drum is still rank 4")
        XCTAssertEqual(vel { $0.melodyTranspose = 5 }, [70], "shifting the riff ranks (TRANS) ⇒ still rank 4")
    }

    // DRUM LANE STRIP §6.2 — INTENSITY below −3 drops the hit (rank < 1 plays nothing).
    func testIntensityBelowOneDropsTheHit() {
        var l = drumLine(note: 38); l.drumPadYValue = 0   // step 0 = −3 ⇒ rank 1 (still sounds)
        XCTAssertFalse(run(state([l]), beats: 16).laneNotes(0).isEmpty, "rank 1 still plays")
        // (the step range can't reach rank < 1 on its own — INTENSITY floors at −3 ⇒ rank 1 — so the "drop" is proven by the pure euclideousDrumPlayedRank in DrumLadderTests; here we assert rank 1 is the floor and sounds.)
    }

    // DRUM LADDER §2.6 — FLAM: the grace (≈60 % of the role velocity) and the main (role velocity) sound, each with its own note-off. Driven by PLAY DRUM now (every hit rank 4 = FLAM when the whole ladder is FLAM).
    func testFlam() {
        var l = drumLine(note: 42)
        l.ladderRoles = Array(repeating: .flam, count: 8)
        let e = run(state([l]), beats: 16)
        let ons = e.laneOns(0).filter { $0.note == 42 }
        XCTAssertGreaterThan(ons.count, 0)
        XCTAssertTrue(ons.contains { $0.vel == 100 }, "the main at the role velocity (100)")
        XCTAssertTrue(ons.contains { $0.vel >= 55 && $0.vel <= 65 }, "the grace at ≈60 %")
        let onCount = e.events.filter { $0.note == 42 && $0.status == 0x90 && $0.vel > 0 }.count
        let offCount = e.events.filter { $0.note == 42 && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }.count
        XCTAssertEqual(onCount, offCount, "every grace + main has its own note-off (no stuck notes)")
    }

    // DRUM LADDER §2.7 — ROLL: two strikes within the hit (amd 2: the onset + one a fixed 1/32 note later). Driven by PLAY DRUM.
    func testRoll() {
        var l = drumLine(note: 42)
        l.ladderRoles = Array(repeating: .roll, count: 8)
        let ons = run(state([l]), beats: 16).laneOns(0).filter { $0.note == 42 }
        XCTAssertGreaterThan(ons.count, 2, "a ROLL hit strikes twice (so more total ons than a single-strike role)")
    }

    // DRUM LANE STRIP §6.2 — MUTING: PLAY DRUM (riffOn) gates the main drum; PLAY SWAP (notesOn) gates the second drum; independently, in both SWAP and LAYER.
    func testMutingByPlayFlags() {
        // base: SWAP mode, every-other hit picked (swapOf 2, cell 0), main 38 / second 50.
        func makeSwap(mode: EuclideousSwapMode, drum: Bool, swap: Bool) -> EuclidLine {
            var l = drumLine(note: 38); l.riffOn = drum; l.notesOn = swap
            l.swapOn = true; l.swapMode = mode; l.swapNote = 50; l.drumPool = [UInt8](repeating: 50, count: 8); l.swapOf = 2; l.swapHits = 1; l.swapOffset = 0
            return l
        }
        func sets(_ l: EuclidLine) -> [Set<UInt8>] {
            var bySample: [Int64: Set<UInt8>] = [:]
            for e in run(state([l]), beats: 24).laneOns(0) { bySample[e.sample, default: []].insert(e.note) }
            return Array(bySample.values)
        }
        // SWAP: unswapped hit = {38} (main), swapped hit = {50} (second).
        let swapBoth = sets(makeSwap(mode: .swap, drum: true, swap: true))
        XCTAssertTrue(swapBoth.contains([38]) && swapBoth.contains([50]), "SWAP both on: {38} and {50}")
        XCTAssertTrue(sets(makeSwap(mode: .swap, drum: false, swap: true)).allSatisfy { $0 == [50] }, "PLAY DRUM off: unswapped hits silent, swapped = second only")
        XCTAssertTrue(sets(makeSwap(mode: .swap, drum: true, swap: false)).allSatisfy { $0 == [38] }, "PLAY SWAP off (SWAP): swapped hits silent, only the main")
        XCTAssertTrue(sets(makeSwap(mode: .swap, drum: false, swap: false)).isEmpty, "both off: silent")
        // LAYER: picked hit = {38,50}, unpicked = {38}.
        let layerBoth = sets(makeSwap(mode: .layer, drum: true, swap: true))
        XCTAssertTrue(layerBoth.contains([38, 50]) && layerBoth.contains([38]), "LAYER both on: {38,50} and {38}")
        XCTAssertTrue(sets(makeSwap(mode: .layer, drum: false, swap: true)).allSatisfy { $0 == [50] }, "PLAY DRUM off (LAYER): layered hits send only the second drum")
        XCTAssertTrue(sets(makeSwap(mode: .layer, drum: true, swap: false)).allSatisfy { $0 == [38] }, "PLAY SWAP off (LAYER): layered hits send only the main drum")
    }

    // DRUM MASTERS (Paul 2026-12-03): a DRUM lane's main / second drum follow the DRUM pair — PLAY DRUM (`drumMaster`) / PLAY SWAP
    // (`swapMaster`) — NOT the melodic PLAY RIFF / PLAY STACK masters (those gate melodic lanes). The engine keys on `kitSnap.kitOn`
    // (Router: `euclideousKit.kitOn(lane) ? drumMaster : riffMaster`). (Updated from the pre-DRUM-MASTERS version that set riff/stackMaster.)
    func testMastersGateDrumLane() {
        func withMasters(drum: Bool, swap: Bool) -> [Set<UInt8>] {
            var l = drumLine(note: 38); l.swapOn = true; l.swapMode = .layer; l.swapNote = 50; l.drumPool = [UInt8](repeating: 50, count: 8); l.swapOf = 1; l.swapHits = 1   // every hit layered
            var st = state([l]); st.drumMaster = drum ? nil : false; st.swapMaster = swap ? nil : false   // nil = ON, false = OFF (as the page mirror writes)
            var bySample: [Int64: Set<UInt8>] = [:]
            for e in run(st, beats: 16).laneOns(0) { bySample[e.sample, default: []].insert(e.note) }
            return Array(bySample.values)
        }
        XCTAssertTrue(withMasters(drum: true, swap: true).allSatisfy { $0 == [38, 50] }, "both masters on: both drums")
        XCTAssertTrue(withMasters(drum: false, swap: true).allSatisfy { $0 == [50] }, "PLAY DRUM master off: no main drum")
        XCTAssertTrue(withMasters(drum: true, swap: false).allSatisfy { $0 == [38] }, "PLAY SWAP master off: no second drum")
        XCTAssertTrue(withMasters(drum: false, swap: false).isEmpty, "both masters off: silent")
    }

    // DRUM SWAP AMENDMENT 1 §6.3 — LAYER sounds BOTH drums on a picked hit, the same drum alone on an unpicked hit, and once when equal.
    func testLayerSoundsBothDrums() {
        var l = drumLine(note: 38, low: 100, high: 100, ramp: .up)   // flat velocity so both notes read at the same vel
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 50; l.drumPool = [UInt8](repeating: 50, count: 8); l.swapOf = 2; l.swapHits = 1; l.swapOffset = 0   // cell 0 ⇒ every other hit is picked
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
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 42; l.drumPool = [UInt8](repeating: 42, count: 8); l.swapOf = 1; l.swapHits = 1   // every hit picked, swap == drum
        let ons = run(state([l]), beats: 16).laneOns(0)
        var bySample: [Int64: Int] = [:]; for e in ons where e.note == 42 { bySample[e.sample, default: 0] += 1 }
        XCTAssertFalse(bySample.isEmpty)
        XCTAssertTrue(bySample.values.allSatisfy { $0 == 1 }, "an equal layer note sounds once per hit")
    }

    // ── DRUM LADDER AMENDMENT 2 (2026-11-30) ─────────────────────────────────────────────────────────────────────

    // A drum lane driven by one lit stack rank, every rank the given role (so every hit is that role regardless of the pool rank).
    private func ladderLine(pulses: Int, steps: Int, role: EuclideousDrumRole, note: UInt8 = 42) -> EuclidLine {
        // DRUM LANE STRIP (2026-12-01): driven by PLAY DRUM (riffOn) — every hit plays rank 4, whose role (the whole ladder is one role) is `role`.
        var l = EuclidLine(target: 0, pulses: pulses, steps: steps, octave: 0, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)
        l.gate = 0.5; l.laneMode = .drum; l.drumNote = note
        l.ladderRoles = Array(repeating: role, count: 8)
        l.drumRiffIn = false   // DRUM RIFF: OUT — these cover the ladder role/flam/roll mechanism unchanged by the ferry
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

    // ── DRUM GRID (2026-12-01): VARIATION · TONE · FEEL ──────────────────────────────────────────────────────────

    // §3.2 VARIATION (Y): level 6 DROPS some hits (fewer ons) and GHOSTS others (lower velocity) vs level 0 (byte-identical).
    // A uniform-ACCENT ladder (rank 4 = accent, vel 100) makes a drop a missing on and a ghost a velocity below 100.
    func testVariation() {
        func onsAt(_ level: Int) -> [DrumEmitter.Ev] {
            var l = drumLine(note: 38); l.riffOn = true; l.notesOn = false
            l.ladderRoles = Array(repeating: .accent, count: 8); l.dyn = 100
            l.drumPadYParam = .variation; l.drumPadYValue = level   // AMD 2 §1.2: the Y axis is per-lane
            return run(state([l]), beats: 64).laneOns(0)
        }
        let base = onsAt(0), varied = onsAt(6)
        XCTAssertGreaterThan(base.count, 40, "the baseline has many hits")
        XCTAssertTrue(base.allSatisfy { $0.vel == base[0].vel }, "level 0 is uniform (all accent)")
        XCTAssertLessThan(varied.count, base.count, "level 6 DROPS some hits")
        XCTAssertLessThan(varied.map { Int($0.vel) }.min() ?? 999, Int(base[0].vel), "level 6 GHOSTS some hits (lower velocity)")
    }

    // AMD 2 (2026-12-02): TONE was removed from the drum grid — `testTone` is deleted (no CC is sent from the drum grid).

    // §3.3 RATE (X): ×2 doubles a drum lane's hit rate, ×½ halves it, ×1 is the baseline (and the pure driftless step = floor(beat·mult/sub)). X defaults to RATE (per lane).
    func testRate() {
        func hitCount(_ step: Int) -> Int {
            var l = drumLine(note: 38); l.riffOn = true; l.notesOn = false
            l.drumPadXValue = step   // X defaults to RATE
            return run(state([l]), beats: 16).laneOns(0).count
        }
        let x1 = hitCount(2), x2 = hitCount(3), xHalf = hitCount(1)   // ×1 · ×2 · ×½
        XCTAssertGreaterThan(x1, 8)
        XCTAssertEqual(Double(x2), Double(x1) * 2, accuracy: Double(x1) * 0.25, "×2 ≈ double the hits")
        XCTAssertEqual(Double(xHalf), Double(x1) / 2, accuracy: Double(x1) * 0.25, "×½ ≈ half the hits")
    }

    // §3.3 RATE change takes effect ON THE NEXT HOST BEAT, not mid-step. Switch ×1→×2 at beat 2.4: the ×2 half-beat
    // hit at beat 2.5 must NOT appear (the applied multiplier holds ×1 until beat 3); ×2 fires from beat 3 (e.g. 3.5).
    func testRateChangeWaitsForTheBeat() {
        func box(_ step: Int) -> SnapshotBox {
            var l = drumLine(note: 38); l.riffOn = true; l.notesOn = false; l.drumPadXValue = step   // X defaults to RATE
            var d = state([l])
            var pl = d.sourcePlanResolved; pl.midiOctaves = .keep; d.euclideousSourcePlan = pl
            return SnapshotBuilder.build(from: d)
        }
        let boxX1 = box(2), boxX2 = box(3)   // ×1 ; ×2
        let e = DrumEmitter(); let router = Router(); var diag = KernelDiag()
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 2048; var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        func phase(_ bx: SnapshotBox, toBeat: Double) {
            while beatNow() < toBeat { router.process(box: bx, pool: held(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag); ts += Double(frames) }
        }
        phase(boxX1, toBeat: 2.4)   // ×1: hits at beats 0, 1, 2
        phase(boxX2, toBeat: 4.4)   // ×2 requested mid-beat 2.4 — held until beat 3
        let ons = e.laneOns(0)
        // the sample window for (beat 2.45, beat 2.95) — where a *mid-beat* ×2 adoption would place a hit at 2.5
        let earlyX2 = ons.filter { Double($0.sample) > 2.45 * 24_000 && Double($0.sample) < 2.95 * 24_000 }
        XCTAssertTrue(earlyX2.isEmpty, "the ×2 change is held until beat 3 — no half-beat hit at 2.5")
        // ×2 is live by beat 3 ⇒ a hit around beat 3.5 (a ×1 lane would have nothing between beats 3 and 4)
        let afterBeat = ons.contains { abs(Double($0.sample) - 3.5 * 24_000) < 2_048 }
        XCTAssertTrue(afterBeat, "×2 fires from the beat boundary (a hit at ~3.5)")
        router.process(box: boxX2, pool: held(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)   // STOP window drains pending offs
        let allOns = e.events.filter { $0.note == 38 && $0.status == 0x90 && $0.vel > 0 }.count
        let offs = e.events.filter { $0.note == 38 && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }.count
        XCTAssertEqual(allOns, offs, "every hit across the rate change has its note-off")
    }

    // AMD 2 §7 — per-drum CHANCE: drumChance 0 silences the MAIN drum only (the LAYER second still sounds); secondChance 0 silences the SECOND only; the roll is replay-exact.
    private func layerLine() -> EuclidLine {
        var l = drumLine(note: 38); l.riffOn = true; l.notesOn = true   // notesOn = PLAY SWAP (the second drum)
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 50; l.drumPool = [UInt8](repeating: 50, count: 8); l.swapHits = 7; l.swapOf = 7   // a distinct second-drum note, on every step
        return l
    }
    func testDrumChanceSilencesMainOnly() {
        var l = layerLine(); l.drumChance = 0
        let ons = run(state([l]), beats: 16).laneOns(0)
        XCTAssertFalse(ons.isEmpty)
        XCTAssertTrue(ons.allSatisfy { $0.note != 38 }, "drumChance 0 silences every MAIN drum note (38)")
        XCTAssertTrue(ons.contains { $0.note == 50 }, "the SECOND drum (secondChance 100) still sounds")
    }
    func testSecondChanceSilencesSecondOnly() {
        var l = layerLine(); l.secondChance = 0
        let ons = run(state([l]), beats: 16).laneOns(0)
        XCTAssertTrue(ons.contains { $0.note == 38 }, "the MAIN drum still sounds")
        XCTAssertTrue(ons.allSatisfy { $0.note != 50 }, "secondChance 0 silences the SWAP/LAYER second drum (50)")
    }
    func testChanceLeavesNoStuckNoteAndIsReplayExact() {
        var l = layerLine(); l.drumChance = 50; l.secondChance = 50
        let a = run(state([l]), beats: 16), b = run(state([l]), beats: 16)   // §7.2 replay-exact: same document ⇒ same output
        XCTAssertEqual(a.events.map { "\($0.sample)\($0.cable)\($0.status)\($0.note)\($0.vel)" }, b.events.map { "\($0.sample)\($0.cable)\($0.status)\($0.note)\($0.vel)" })
        let onCount = a.events.filter { $0.status == 0x90 && $0.vel > 0 }.count
        let offCount = a.events.filter { $0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0) }.count
        XCTAssertEqual(onCount, offCount, "every surviving note-on has its note-off; a silenced note opens none")
        XCTAssertLessThan(onCount, run(state([layerLine()]), beats: 16).events.filter { $0.status == 0x90 && $0.vel > 0 }.count, "chance 50 sounds fewer notes than chance 100")
    }

    // §3.4 REPEAT (X): while ON, the lane stops its own pattern and replays its LAST struck hit at the host-grid division; OFF resumes; nothing since transport start ⇒ silent.
    func testRepeat() {
        func box(_ repeatStep: Int?) -> SnapshotBox {
            var l = drumLine(note: 38); l.riffOn = true; l.notesOn = false; l.drumPadXParam = .repeatDiv; l.drumPadXValue = repeatStep
            var d = state([l])
            var pl = d.sourcePlanResolved; pl.midiOctaves = .keep; d.euclideousSourcePlan = pl
            return SnapshotBuilder.build(from: d)
        }
        let boxOff = box(nil), boxOn = box(2)   // OFF (neutral) ; 1/16
        let e = DrumEmitter(); let router = Router(); var diag = KernelDiag()
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 2048; var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        func phase(_ bx: SnapshotBox, toBeat: Double) {
            while beatNow() < toBeat { router.process(box: bx, pool: held(), playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag); ts += Double(frames) }
        }
        phase(boxOff, toBeat: 4)                       // REPEAT off: the lane plays + captures the last hit
        let captured = e.laneOns(0).count
        XCTAssertGreaterThan(captured, 0, "REPEAT off: the lane plays")
        phase(boxOn, toBeat: 8)                         // REPEAT on (1/16): a steady stream of the captured hit
        let repeated = e.laneOns(0).count - captured
        XCTAssertGreaterThan(repeated, 8, "REPEAT on (1/16): a steady stream (≈16 per bar)")
        XCTAssertTrue(e.laneOns(0).allSatisfy { $0.note == 38 }, "repeats the captured drum note")
        // a final STOP window drains any pending note-offs (as the transport would), then assert none are stuck
        router.process(box: boxOn, pool: held(), playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        let ons = e.events.filter { $0.note == 38 && $0.status == 0x90 && $0.vel > 0 }.count
        let offs = e.events.filter { $0.note == 38 && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }.count
        XCTAssertEqual(ons, offs, "every repeat strike has its note-off")
    }

    // §3.4 REPEAT with NO prior hit (on from the transport start) sounds nothing.
    func testRepeatSilentWithoutAPriorHit() {
        var l = drumLine(note: 38); l.riffOn = true; l.notesOn = false; l.drumPadXParam = .repeatDiv; l.drumPadXValue = 2   // 1/16, on from the start
        XCTAssertTrue(run(state([l]), beats: 8).laneOns(0).isEmpty, "REPEAT with no prior hit is silent")
    }

    // §3.5 FEEL (X): −3 shifts a drum lane's notes earlier, +3 later (buffer-clamped, so directional here); note-offs follow.
    func testFeel() {
        func onsAt(_ step: Int) -> [DrumEmitter.Ev] {
            var l = drumLine(note: 38); l.riffOn = true; l.notesOn = false
            l.ladderRoles = Array(repeating: .accent, count: 8); l.dyn = 100
            l.drumPadXParam = .feel; l.drumPadXValue = step
            return run(state([l]), beats: 16).laneOns(0)
        }
        let early = onsAt(0), mid = onsAt(3), late = onsAt(6)
        let n = min(early.count, mid.count, late.count)
        XCTAssertGreaterThan(n, 8)
        var earlierCount = 0, fullLater = 0
        // +3 = +3 × 1/96 note = 1/8 beat = 3000 samples at 120 BPM / 48 kHz (a full 1/32), now reached via echo-ring deferral — NOT the old ~1-buffer clamp.
        for i in 0..<n {
            XCTAssertLessThanOrEqual(early[i].sample, mid[i].sample)                 // −3 never later than 0
            XCTAssertGreaterThanOrEqual(late[i].sample, mid[i].sample)               // +3 never earlier than 0
            if early[i].sample < mid[i].sample { earlierCount += 1 }
            if abs((late[i].sample - mid[i].sample) - 3000) <= 400 { fullLater += 1 }
        }
        XCTAssertGreaterThan(earlierCount, n / 2, "feel −3 pulls most hits earlier (clamped at the window start)")
        XCTAssertGreaterThan(fullLater, n / 2, "feel +3 reaches the full 1/32 (~3000 samples) via deferral, not a ~1-buffer clamp")
    }

    // DRUM LANE STRIP (ferry 2026-12-01, adversarial-review fix 1) — a DRUM lane does NOT fill GAP steps with stack notes.
    // A stale WHEN=GAP + lit stack ranks (reachable by switching a melodic GAP lane to DRUM, where the stack UI is hidden)
    // must NOT strike phantom kit-pool notes on the rests, bypassing the rank-4 model. Every strike is the rank-4 hit (NORMAL 70).
    func testDrumLaneIgnoresGapStack() {
        var l = EuclidLine(target: 0, pulses: 2, steps: 8, octave: 0, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)   // 2-of-8 ⇒ 6 GAP steps
        l.gate = 0.5; l.laneMode = .drum; l.drumNote = 38
        l.notesGaps = true; l.notesOn = true; l.setLitOrder(.derived(litNotes: 0b0000_0001, top: false, top2: false))   // GAP on, rank 1 (GHOST, vel 35) lit — the stale stack
        let ons = run(state([l]), beats: 24).laneOns(0).filter { $0.note == 38 }
        XCTAssertFalse(ons.isEmpty)
        // VELOCITY-ONLY (Paul 2026-12-05): the main drum now plays the riff as DYNAMICS — a rung-scaled velocity (base 127 ⇒ 16/32/48/… , never 35), not the ladder's flat rank-4 NORMAL 70. The GAP-ignore invariant stands: no phantom strike at the stale lit-rank GHOST velocity (35).
        XCTAssertFalse(ons.contains { $0.vel == 35 }, "a drum lane ignores the GAP stack — no phantom strike at the lit rank's GHOST velocity (35)")
    }

    // DRUM LANE STRIP (ferry 2026-12-01, adversarial-review fix 2) — a DRUM lane IGNORES a PITCH follow (SHADOW/ECHO/MIRROR):
    // set to SHADOW of a melodic source, it plays its OWN drum note, never the source's melodic pitch (which otherwise leaked onto the kit lane).
    func testDrumLaneIgnoresPitchFollow() {
        var drum = drumLine(note: 38)   // lane 0
        drum.listenPitch = .shadow; drum.listenSource = 1
        let src = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)   // lane 1: melodic, walks the held pool
        let notes = run(state([drum, src]), beats: 24).laneNotes(0)   // cable 1 = lane 0 (the drum)
        XCTAssertFalse(notes.isEmpty)
        XCTAssertTrue(notes.allSatisfy { $0 == 38 }, "a drum SHADOW lane plays only its drum note — no melodic source pitch leaks onto the kit lane")
    }

    // ── DRUM COUNT (ferry 2026-12-02) ────────────────────────────────────────────────────────────────────────────
    private func drumLineN(note: UInt8, pulses: Int, steps: Int) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: pulses, steps: steps, octave: 0, rate: .r1_4, useRiff: true, riffOn: true, sourceMode: .midi)
        l.gate = 0.5; l.laneMode = .drum; l.drumNote = note
        return l
    }

    // §7.3 MISSES — a 4-of-16 lane, 1 of 1: the second drum sounds on EVERY rest, alone, at GHOST velocity (35 @ dyn 100); in SWAP and LAYER (identical at a rest).
    func testCountMissesGhostOnRests() {
        for layer in [false, true] {
            var l = drumLineN(note: 36, pulses: 4, steps: 16)
            l.swapOn = true; l.swapMode = layer ? .layer : .swap; l.swapNote = 42; l.drumPool = [UInt8](repeating: 42, count: 8); l.swapCount = .misses; l.swapOf = 1; l.swapHits = 1; l.swapDelay = 0
            let ons = run(state([l]), beats: 32).laneOns(0)
            let seconds = ons.filter { $0.note == 42 }, mainSamples = Set(ons.filter { $0.note == 36 }.map { $0.sample })
            XCTAssertGreaterThan(seconds.count, 3, "MISSES sounds the second drum on rests (layer=\(layer))")
            XCTAssertTrue(seconds.allSatisfy { $0.vel == 35 }, "a MISSES second drum is GHOST (35) (layer=\(layer))")
            XCTAssertFalse(seconds.contains { mainSamples.contains($0.sample) }, "the second drum sits on rests, not the kick steps (layer=\(layer))")
        }
    }

    // §7.5 DELAY (LAYER) — 1 of 1, DELAY 2: every kick kept; one second drum 2 steps after each kick.
    func testCountDelayLayerShifts() {
        var l = drumLineN(note: 36, pulses: 4, steps: 16)
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 42; l.drumPool = [UInt8](repeating: 42, count: 8); l.swapCount = .hits; l.swapOf = 1; l.swapHits = 1; l.swapDelay = 2
        let ons = run(state([l]), beats: 32).laneOns(0)
        let kicks = ons.filter { $0.note == 36 }.map { Double($0.sample) }, seconds = ons.filter { $0.note == 42 }.map { Double($0.sample) }
        XCTAssertGreaterThan(kicks.count, 3, "every kick kept")
        XCTAssertGreaterThanOrEqual(seconds.count, kicks.count - 1, "≈ one second drum per source (the last may clip at the stop)")
        guard kicks.count >= 2 else { return XCTFail("need two kicks for the step size") }
        let stepS = (kicks[1] - kicks[0]) / 4.0   // 4-of-16 ⇒ kicks are 4 steps apart
        for s in seconds { XCTAssertTrue(kicks.contains { abs(s - ($0 + 2 * stepS)) < stepS * 0.5 }, "each second drum is 2 steps after a kick") }
    }

    // §7.5/§7.6 DELAY (SWAP) — 1 of 1, DELAY 1: every picked hit MOVES one step later; no main 36 sounds where it was.
    func testCountDelaySwapMovesHit() {
        var l = drumLineN(note: 36, pulses: 4, steps: 16)
        l.swapOn = true; l.swapMode = .swap; l.swapNote = 42; l.drumPool = [UInt8](repeating: 42, count: 8); l.swapCount = .hits; l.swapOf = 1; l.swapHits = 1; l.swapDelay = 1
        let ons = run(state([l]), beats: 32).laneOns(0)
        XCTAssertTrue(ons.filter { $0.note == 36 }.isEmpty, "SWAP 1-of-1 moves EVERY hit — no main 36 sounds")
        XCTAssertGreaterThan(ons.filter { $0.note == 42 }.count, 3, "the second drum 42 sounds (one step later)")
    }

    // §7.4 PASSES — 1 of 1, FIRST/LAST, LAYER: the second drum on the first (or last) hit of every pass, once per pass.
    func testCountPassesFirstLast() {
        // DRUM COUNT AMENDMENT 1: (first, mid, last) — FIRST only, then LAST only.
        for picks in [(true, false, false), (false, false, true)] {
            var l = drumLineN(note: 36, pulses: 4, steps: 16)   // a pass = the 16-step cycle; hits at 0,4,8,12
            l.swapOn = true; l.swapMode = .layer; l.swapNote = 49; l.drumPool = [UInt8](repeating: 49, count: 8); l.swapCount = .passes; l.swapPassFirst = picks.0; l.swapPassMid = picks.1; l.swapPassLast = picks.2; l.swapOf = 1; l.swapHits = 1; l.swapDelay = 0
            let ons = run(state([l]), beats: 64).laneOns(0)
            let seconds = ons.filter { $0.note == 49 }, kicks = ons.filter { $0.note == 36 }
            let mainSamples = Set(kicks.map { $0.sample })
            XCTAssertGreaterThan(seconds.count, 1, "PASSES sounds once per pass (picks=\(picks))")
            XCTAssertTrue(seconds.allSatisfy { mainSamples.contains($0.sample) }, "PASSES LAYER lands on a hit (picks=\(picks))")
            XCTAssertLessThan(seconds.count, kicks.count, "one per pass, not per hit (picks=\(picks))")
        }
    }

    // DRUM COUNT AMENDMENT 1 §6/§5.2 — a 4-hit pass with MID + LAYER: the second drum on the two inner hits (2 & 3), not the ends; combinable with FIRST/LAST.
    func testCountPassesMid() {
        var l = drumLineN(note: 36, pulses: 4, steps: 16)   // hits at steps 0,4,8,12
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 50; l.drumPool = [UInt8](repeating: 50, count: 8); l.swapCount = .passes; l.swapPassFirst = false; l.swapPassMid = true; l.swapPassLast = false; l.swapOf = 1; l.swapHits = 1; l.swapDelay = 0
        let ons = run(state([l]), beats: 64).laneOns(0)
        let kicks = ons.filter { $0.note == 36 }, seconds = ons.filter { $0.note == 50 }
        let kickSamples = kicks.map { $0.sample }.sorted()
        let secondSamples = Set(seconds.map { $0.sample })
        XCTAssertFalse(secondSamples.isEmpty, "MID sounds the inner hits")
        XCTAssertTrue(seconds.allSatisfy { kickSamples.contains($0.sample) }, "MID LAYER lands on a hit")
        // in each 16-step pass the two inner hits (steps 4, 8) carry the second drum, never the first (0) or last (12)
        XCTAssertTrue(secondSamples.allSatisfy { s in
            let k = kickSamples.firstIndex(of: s).map { $0 % 4 } ?? -1   // ordinal within its 4-hit pass
            return k == 1 || k == 2
        }, "MID takes only hits 2 & 3 of each pass")
    }

    // §8 — no stuck notes: every on has an off after the stop, incl. delayed + MISSES second drums.
    func testCountNoStuckNotes() {
        var l = drumLineN(note: 36, pulses: 5, steps: 16)
        l.swapOn = true; l.swapMode = .layer; l.swapNote = 42; l.drumPool = [UInt8](repeating: 42, count: 8); l.swapCount = .misses; l.swapOf = 3; l.swapHits = 1; l.swapDelay = 3
        let e = run(state([l]), beats: 40)
        for note: UInt8 in [36, 42] {
            let on = e.events.filter { $0.note == note && $0.status == 0x90 && $0.vel > 0 }.count
            let off = e.events.filter { $0.note == note && ($0.status == 0x80 || ($0.status == 0x90 && $0.vel == 0)) }.count
            XCTAssertEqual(on, off, "note \(note): every on has an off (no stuck note)")
        }
    }

    // MARK: - DRUM RIFF (ferry 2026-12-05) — the host-clock riff rung (§2.5, §6.7, §6.9)

    /// a DRUM lane whose riff is IN with a FLAT range (lo == hi) plays EVERY hit at one rung regardless of the riff rank (§2.4).
    func testDrumRiffFlatRangeIsOneLevel() {
        var l = drumLine(note: 38); l.drumRiffIn = true
        l.drumRungLo = 3; l.drumRungHi = 3
        var roles = Array(repeating: EuclideousDrumRole.ghost, count: 8); roles[2] = .accent; l.ladderRoles = roles; l.dyn = 100   // rung 3 ⇒ ladder[2] = ACCENT; anything else ⇒ GHOST
        let ons = run(state([l]), beats: 16).laneOns(0)
        XCTAssertFalse(ons.isEmpty)
        XCTAssertEqual(Set(ons.map { $0.vel }).count, 1, "a flat range pins the rung ⇒ one velocity across every hit")
    }

    /// a WIDE range (1…8) with an ascending ladder makes the riff drive the dynamics — more than one velocity across the hits (§2.5).
    func testDrumRiffWideRangeVariesByRiffRank() {
        var l = drumLine(note: 38); l.drumRiffIn = true
        l.drumRungLo = 1; l.drumRungHi = 8
        l.ladderRoles = [.ghost, .ghost, .ghost, .normal, .normal, .accent, .accent, .accent]; l.dyn = 100   // low rungs quiet, high rungs loud
        let ons = run(state([l]), beats: 16).laneOns(0)
        XCTAssertGreaterThan(Set(ons.map { $0.vel }).count, 1, "the riff rank scaled into a wide range varies the accent across hits")
    }

    /// §6.9 — VARIATION has NO effect on an IN lane (it is not rolled), and its full effect on an OUT lane (the control).
    func testDrumRiffInIgnoresVariation() {
        func variationLane(in inOn: Bool) -> EuclidLine {
            var l = drumLine(note: 38); l.drumRiffIn = inOn
            l.drumPadYParam = .variation; l.drumPadYValue = 6   // level 6 = 48% change chance (DROP removes a note-on OUT)
            return l
        }
        let onsIN0  = run(state([{ var l = drumLine(note: 38); l.drumRiffIn = true; return l }()]), beats: 16).laneOns(0).count
        let onsINv  = run(state([variationLane(in: true)]),  beats: 16).laneOns(0).count
        let onsOUTv = run(state([variationLane(in: false)]), beats: 16).laneOns(0).count
        XCTAssertEqual(onsINv, onsIN0, "IN: VARIATION drops nothing — same hit count with and without it")
        XCTAssertLessThan(onsOUTv, onsIN0, "OUT (control): VARIATION drops some hits")
    }

    // MARK: - DRUM POOL (ferry 2026-12-05) — the second drum's note is ORDER over the lit pool ranks

    /// a SWAP lane (second drum replaces the main) with its DEFAULT pool and ONE lit rank plays exactly that rank's note
    /// — §8.1: with one lit rank a lane plays as it did with that rank's note as swapNote.
    func testDrumPoolSecondDrumPlaysTheOneLitRank() {
        // an EXPLICIT pool so the test is independent of the default (now the session template's ranks). Light rank 3 (= 43). SWAP + 8/8 ⇒ every hit is the second drum = 43.
        var l = drumLine(note: 36); l.swapOn = true; l.swapMode = .swap; l.swapHits = 8; l.swapOf = 8
        l.drumPool = [35, 41, 43, 45, 47, 48, 50, 49]
        var lit = [Bool](repeating: false, count: 8); lit[2] = true; l.drumPoolLit = lit   // rank 3
        let notes = run(state([l]), beats: 16).laneNotes(0)
        XCTAssertFalse(notes.isEmpty)
        XCTAssertTrue(notes.allSatisfy { $0 == 43 }, "one lit rank ⇒ every second-drum note is that rank's pool note (43)")
    }

    /// lit ranks 2 & 4 with ORDER UP alternate across second-drum hits (one voice each) — §8.2/§9 "a different tom each pass".
    func testDrumPoolOrderUpAlternatesAcrossHits() {
        // an EXPLICIT pool (rank 2 = 41, rank 4 = 45). SWAP + 8/8 ⇒ a second drum every step; UP walks 41,45,41,45,…
        var l = drumLine(note: 36); l.swapOn = true; l.swapMode = .swap; l.swapHits = 8; l.swapOf = 8
        l.drumPool = [35, 41, 43, 45, 47, 48, 50, 49]
        var lit = [Bool](repeating: false, count: 8); lit[1] = true; lit[3] = true; l.drumPoolLit = lit   // ranks 2 & 4
        l.notesOrderChain = [EuclideousOrderChip(value: .up, hits: 4)]
        let notes = run(state([l]), beats: 16).laneNotes(0)
        XCTAssertGreaterThanOrEqual(notes.count, 8)
        XCTAssertEqual(Set(notes), Set([41, 45]), "only the two lit ranks' notes sound")
        XCTAssertEqual(Array(notes.prefix(4)), [41, 45, 41, 45], "UP alternates the two lit ranks, one per hit")
    }

    /// 2026-12-06 — an EMPTY pool (every STACK rank cleared) silences the pool-driven second drum. In SWAP the main is no longer
    /// replaced, so the lane plays only its MAIN drum note (the riff part keeps going — the drum mirror of the melodic stack,
    /// where clearing the stack silences the notes layer but leaves the riff).
    func testDrumPoolEmptyPoolSilencesTheSecondDrumInSwap() {
        var l = drumLine(note: 36); l.swapOn = true; l.swapMode = .swap; l.swapHits = 8; l.swapOf = 8
        l.drumPool = [35, 41, 43, 45, 47, 48, 50, 49]
        l.drumPoolLit = [Bool](repeating: false, count: 8)   // the whole pool cleared on the STACK grid
        let notes = run(state([l]), beats: 16).laneNotes(0)
        XCTAssertFalse(notes.isEmpty, "the MAIN drum keeps playing")
        XCTAssertTrue(notes.allSatisfy { $0 == 36 }, "empty pool ⇒ no second-drum note (no pool note sounds); only the main (36) plays")
    }

    /// 2026-12-06 — the same in LAYER: the second drum would sound ALONGSIDE the main, but an empty pool makes it silent, so only the main sounds.
    func testDrumPoolEmptyPoolSilencesTheSecondDrumInLayer() {
        var l = drumLine(note: 36); l.swapOn = true; l.swapMode = .layer; l.swapHits = 8; l.swapOf = 8
        l.drumPool = [35, 41, 43, 45, 47, 48, 50, 49]
        l.drumPoolLit = [Bool](repeating: false, count: 8)
        let notes = run(state([l]), beats: 16).laneNotes(0)
        XCTAssertFalse(notes.isEmpty, "the MAIN drum keeps playing")
        XCTAssertTrue(notes.allSatisfy { $0 == 36 }, "empty pool ⇒ the LAYER second drum is silent; only the main (36) plays")
    }

    /// Paul 2026-12-07: a DRUM lane with EVERY setting at its default, in a fresh session with no riff written — the riff plays
    /// 8 7 6 5 8 7 6 5 over the full 1…8 range, so the top rank reaches 127 (127 × r/8: 127 · 111 · 95 · 79).
    func testDefaultDrumLaneTopRiffIsFullVelocity() {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, octave: 0, rate: .r1_16, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.drumNote = 38
        var st = state([l])
        st.machines = st.machines.map { m in var m = m; if m.machineID == "gold" { m.paramsA.euclideousRiff = nil }; return m }
        let vels = run(st, beats: 4).laneOns(0).filter { $0.note == 38 }.map { $0.vel }
        XCTAssertEqual(Array(vels.prefix(8)), [127, 111, 95, 79, 127, 111, 95, 79])
    }
}
