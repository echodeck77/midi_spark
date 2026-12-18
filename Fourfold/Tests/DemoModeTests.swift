//  DemoModeTests.swift — DEMO MODE ferry (Paul 2026-12-18) §5: the touch marks' shape (pure functions, Engine/DemoMode.swift),
//  RANDOM FIXED's generator, and the proof that the ENGINE already repeats (Paul 2026-12-18: FIXED covers the UI only, because
//  every engine chance is a stateless hash of position — tests 3 and 4 hold that to account through a real Router).

import XCTest

private struct DEv: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
private final class DTap: MIDIEmitter {
    private(set) var events: [DEv] = []
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { events.append(DEv(sample: sampleTime, cable: cable, status: b0, note: b1, vel: b2)) }
    var ons: [DEv] { events.filter { $0.status & 0xF0 == 0x90 && $0.vel > 0 } }
}

final class DemoModeTests: XCTestCase {
    typealias M = FourfoldTouchMarkMetrics

    // MARK: 1. the trail (§2.4)

    func testTrailHoldsOnlyTheLastThreeHundredFiftyMsTaperedFromTheRingToTheTail() {
        let now = 10.0
        let ages = [0.0, 0.07, 0.14, 0.21, 0.28, 0.42, 0.49, 0.56]
        let samples = ages.reversed().map { FourfoldTouchTrailSample(x: $0 * 100, y: 0, t: now - $0) }   // given oldest first
        let trail = fourfoldTouchTrail(samples, now: now)
        XCTAssertEqual(trail.map { $0.x / 100 }, [0.0, 0.07, 0.14, 0.21, 0.28], "the five newer than 0.35 s, newest first; 0.42 and older are gone")
        XCTAssertTrue(trail.allSatisfy { $0.x / 100 < M.trailSeconds - 1e-9 })
        XCTAssertEqual(trail.first!.width, 3, accuracy: 1e-9, "3 pt at the ring")
        XCTAssertEqual(trail.first!.opacity, 0.6, accuracy: 1e-9, "60% at the ring")
        XCTAssertEqual(trail.first!.x, 0, "newest first: the head is at the ring")
        let tail = fourfoldTouchTrailStyle(age: M.trailSeconds - 1e-9)!
        XCTAssertEqual(tail.width, 0, accuracy: 1e-6, "0 pt at the tail"); XCTAssertEqual(tail.opacity, 0, accuracy: 1e-6, "0% at the tail")
        let mid = fourfoldTouchTrailStyle(age: M.trailSeconds / 2)!
        XCTAssertEqual(mid.width, 1.5, accuracy: 1e-9); XCTAssertEqual(mid.opacity, 0.3, accuracy: 1e-9)
        XCTAssertNil(fourfoldTouchTrailStyle(age: M.trailSeconds), "0.35 s old is past the trail")
        XCTAssertNil(fourfoldTouchTrailStyle(age: -0.01))
        XCTAssertTrue(fourfoldTouchTrail([FourfoldTouchTrailSample(x: 5, y: 5, t: now - 1)], now: now).isEmpty, "a finger still for a second has no trail")
    }

    // MARK: 2. the lift (§2.5) — and the arrival (§2.2)

    func testLiftGrowsToSixtyFourThinsAndFadesOverThreeHundredMs() {
        let at0 = fourfoldTouchLiftLook(t: 0), mid = fourfoldTouchLiftLook(t: 0.15), end = fourfoldTouchLiftLook(t: 0.30)
        XCTAssertEqual(at0, FourfoldTouchRingLook(diameter: 44, stroke: 1.5, opacity: 1))
        XCTAssertEqual(mid.diameter, 44 + 20 * fourfoldTouchEaseOut(0.5), accuracy: 1e-9, "ease-out: 61.5 pt half-way")
        XCTAssertEqual(mid.diameter, 61.5, accuracy: 1e-9)
        XCTAssertEqual(mid.stroke, 1.0, accuracy: 1e-9, "the stroke thins linearly: 1.0 pt half-way")
        XCTAssertEqual(mid.opacity, 0.5, accuracy: 1e-9, "and fades linearly")
        XCTAssertEqual(end.diameter, 64, accuracy: 1e-9); XCTAssertEqual(end.stroke, 0.5, accuracy: 1e-9); XCTAssertEqual(end.opacity, 0, accuracy: 1e-9)
        XCTAssertEqual(fourfoldTouchLiftLook(t: 5), end, "and stays gone")
        // §2.2: down — 60% → 100% of 44 pt over 0.12 s, ease-out.
        XCTAssertEqual(fourfoldTouchArriveLook(t: 0).diameter, 44 * 0.6, accuracy: 1e-9)
        XCTAssertEqual(fourfoldTouchArriveLook(t: 0.12).diameter, 44, accuracy: 1e-9)
        XCTAssertGreaterThan(fourfoldTouchArriveLook(t: 0.06).diameter, 44 * 0.8, "ease-out: past half-way at half the time")
        XCTAssertEqual(fourfoldTouchArriveLook(t: 0.03).stroke, 1.5)
        // A tap lifted mid-arrival lifts from where the ring was.
        let early = fourfoldTouchLiftLook(t: 0, from: fourfoldTouchArriveLook(t: 0.03))
        XCTAssertLessThan(early.diameter, 44); XCTAssertEqual(fourfoldTouchLiftLook(t: 0.3, from: fourfoldTouchArriveLook(t: 0.03)).diameter, 64, accuracy: 1e-9)
    }

    // MARK: the engine repeats (tests 3 and 4) — through a real Router

    private let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 512
    private func sampleAt(_ beat: Double) -> Double { (beat * 60.0 / tempo * sr).rounded() }

    /// Two lanes over a held pool, with every kind of chance §5.3 names: grid chance (RIFF by rank, 50% on four ranks), FILL chance
    /// (50% on four lit bars, ×2) and RATCH chance (output A ratchets 3 of 8 hits at 50%). `chance: false` is the same at 100%.
    private func box(chance: Bool = true) -> SnapshotBox {
        func lane(_ i: Int, pulses: Int, steps: Int, rate: ArpRate) -> EuclidLine {
            var l = EuclidLine(target: 0, pulses: pulses, steps: steps, useRiff: true, riffOn: true, sourceMode: .midi)
            l.rate = rate; l.gate = 0.5; l.velocityAbsolute = 90; l.litNotes = 0; l.notesOn = false
            l.fillBars = [false, true, false, true, false, true, false, true]; l.fillSpeed = 3; l.fillLength = 1
            if chance { l.fillChance = 50 }
            return l
        }
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = [lane(0, pulses: 5, steps: 8, rate: .r1_8), lane(1, pulses: 3, steps: 7, rate: .r1_16)] + (2..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        if chance { st.euclideousGridChance = EuclideousGridChance(riffRank: [100, 50, 100, 50, 100, 50, 100, 50]) }
        var r = EmitterRatchet(); r.on = true; r.steps = 8; r.hits = 3; r.chance = chance ? 50 : 100; r.strikes = 3
        st.euclideousEmitterRatchets = EmitterRatchetSet([r])
        return SnapshotBuilder.build(from: st)
    }
    private func pool() -> NotePool { let p = NotePool(); for n: UInt8 in [48, 52, 55, 59, 60, 64, 67, 71] { p.noteOn(n, velocity: 100, channel: 0) }; return p }
    /// Plays `box` from `from` to `to` beats (absolute host beats, so equal beats are equal samples in every run), then stops.
    private func play(_ router: Router, _ box: SnapshotBox, _ pool: NotePool, from: Double, to: Double, into e: DTap) {
        var diag = KernelDiag()
        var ts = sampleAt(from)
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < to {
            router.process(box: box, pool: pool, playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: box, pool: pool, playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
    }

    /// 3. Sixteen bars twice from a stopped transport, on the same Router: identical, byte for byte. (And the chance is real:
    /// the same session at 100% plays differently, so the test is not passing on a session with no chance in it.)
    func testSixteenBarsWithGridFillAndRatchChanceRepeatExactly() {
        let b = box(), p = pool(), r = Router(), e = DTap()
        play(r, b, p, from: 0, to: 64, into: e)
        let first = e.events
        play(r, b, p, from: 0, to: 64, into: e)
        let second = Array(e.events[first.count...])
        XCTAssertGreaterThan(first.filter { $0.status & 0xF0 == 0x90 && $0.vel > 0 }.count, 100)
        XCTAssertEqual(first, second, "the second take plays exactly the first")
        let sure = DTap(); play(Router(), box(chance: false), pool(), from: 0, to: 64, into: sure)
        XCTAssertNotEqual(sure.events, first, "with every chance at 100% it plays differently: the chance is in play")
        let fresh = DTap(); play(Router(), b, pool(), from: 0, to: 64, into: fresh)
        XCTAssertEqual(fresh.events, first, "…and a fresh engine plays it too")
    }

    /// 4. Stopping at bar 7 and starting again from there plays what a run started at bar 7 plays.
    func testAStopAndRestartMidRunPlaysWhatAFreshStartThereDoes() {
        let b = box(), restartAt = 24.0
        let fresh = DTap(); play(Router(), b, pool(), from: restartAt, to: 64, into: fresh)
        let r = Router(), e = DTap(), p = pool()
        play(r, b, p, from: 0, to: restartAt, into: e)
        let before = e.events.count
        play(r, b, p, from: restartAt, to: 64, into: e)
        let after = Array(e.events[before...])
        XCTAssertGreaterThan(fresh.ons.count, 50)
        XCTAssertEqual(after, fresh.events, "the restarted take matches a take that started at bar 7")
    }

    // MARK: 5. RANDOM FIXED — the dice (§3.4)

    /// A THROW on a lane, as the page makes it: the next seed, a generator on it, the pure throw on the lane as it now is.
    private func throwThrice(seed: () -> UInt64) -> [EuclideousRandomRhythmResult] {
        var current = (steps: 8, hits: 3, offset: 0, stepBeats: 0.5)
        var out: [EuclideousRandomRhythmResult] = []
        for _ in 0..<3 {
            var rng = EuclideousRandomRNG(seed: seed())
            let r = euclideousRandomThrowRhythm(current: current, others: [], rng: &rng)
            out.append(r); current = (r.steps, r.hits, r.offset, 0.5)
        }
        return out
    }
    func testFixedGivesTheSameThreeThrowsAfterTheSameLoad() {
        let g = FourfoldDemoRandom.shared
        g.reseed()                                     // a load
        let a = throwThrice { g.nextSeed() }
        _ = g.nextSeed(); _ = g.nextSeed()             // more presses, then the same load again
        g.reseed()
        let b = throwThrice { g.nextSeed() }
        XCTAssertEqual(a, b, "the same load and the same three taps give the same three results")
        g.reseed()
        let seeds = (0..<3).map { _ in g.nextSeed() }
        XCTAssertEqual(Set(seeds).count, 3, "each press draws a new seed")
        XCTAssertEqual(fourfoldDemoFixedSeed, 0x464F_5552_464F_4C44)
        g.reseed()
    }
    /// 6 (the FREE half of the UI): the page's step is exactly what it was — the next state is `EuclideousRandomRNG(seed: state).next()`.
    func testFreeStepsTheDiceSeedExactlyAsBefore() {
        for s0: UInt64 in [0, 1, 12_345, 0x464F_5552_464F_4C44, .max] {
            var old = EuclideousRandomRNG(seed: s0); let expected = old.next()
            var state = s0
            XCTAssertEqual(fourfoldRandomStep(&state), expected); XCTAssertEqual(state, expected)
        }
    }
    /// §0.1 / §4: both settings default to OFF / FREE, and (this is a DEBUG test build) read what is stored.
    func testTheSettingsDefaultOffAndFreeAndAreDeviceSettings() {
        let d = UserDefaults(suiteName: "DemoModeTests")!; d.removePersistentDomain(forName: "DemoModeTests")
        XCTAssertFalse(fourfoldDemoTouchMarksOn(d)); XCTAssertFalse(fourfoldDemoRandomFixed(d))
        d.set(true, forKey: fourfoldDemoTouchMarksKey); d.set(true, forKey: fourfoldDemoRandomFixedKey)
        XCTAssertTrue(fourfoldDemoTouchMarksOn(d)); XCTAssertTrue(fourfoldDemoRandomFixed(d))
        d.removePersistentDomain(forName: "DemoModeTests")
        // §0.2: not in the document — no PluginState key names them.
        let json = String(data: try! JSONEncoder().encode(PluginState(machines: [], scenes: [])), encoding: .utf8) ?? ""
        XCTAssertFalse(json.contains("touchMarks") || json.contains("randomFixed") || json.contains("demo"))
    }
}
