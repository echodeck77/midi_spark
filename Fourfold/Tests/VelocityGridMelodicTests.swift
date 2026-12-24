//  VelocityGridMelodicTests.swift — VELOCITY GRID ferry (2026-12-08) §6 tests 11–12 on the real Router: MELODIC riff notes by the RIFF walk, stack
//  notes by the STACK walk, each × its part's MIX VEL (or ALT VEL) ÷ 127; RATCH copies the struck velocity; the default (flat 127) is byte-identical.

import XCTest

final class VelocityGridMelodicTests: XCTestCase {
    private struct Ev: Equatable { let sample: Int64; let cable: UInt8; let status: UInt8; let note: UInt8; let vel: UInt8 }
    private final class Rec: MIDIEmitter {
        var ev: [Ev] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { ev.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, note: b1, vel: b2)) }
        var ons: [Ev] { ev.filter { $0.status == 0x90 && $0.vel > 0 } }
        func ons(cable: UInt8) -> [Ev] { ons.filter { $0.cable == cable }.sorted { $0.sample < $1.sample } }
    }
    private let beatSamples = 24_000.0
    /// the walk tests read a PATTERNED grid (the pre-2026-12-10 default): the default is the flat top row now, which plays one velocity
    static let patterned = [4, 2, 3, 2, 4, 2, 3, 2]

    /// A MELODIC lane hitting every 1/8 (beat i/2 ⇒ p = 2i sixteenths): the riff walks the pool upward on output A, the stack plays lit rank 1 an octave up on output B.
    private func lane() -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, velocityAbsolute: 127, rate: .r1_8, useRiff: true, litNotes: 0b0000_0001, riffOn: true, sourceMode: .midi)
        l.gate = 0.4; l.notesOn = true; l.notesGate = 0.4; l.octave = 1; l.notesVelocity = 127
        l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        l.riffVelEvery = .s16; l.stackVelEvery = .s16   // the walk mechanics on fixed values (VEL/GATE DEFAULTS 2026-12-10 made a fresh walk STEP)
        return l
    }
    private func render(_ l: EuclidLine, beats: Double = 8, grid: [Int]? = nil, ratch: EmitterRatchetSet? = nil) -> Rec {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        var pl = st.sourcePlanResolved; pl.midiOctaves = .keep; st.euclideousSourcePlan = pl
        st.euclideousEmitterRatchets = ratch
        st.velocityLevels = (grid ?? VelocityGridMelodicTests.patterned).map { UInt8($0) }   // the patterned grid unless the test gives one
        let box = SnapshotBuilder.build(from: st)
        let router = Router(); var diag = KernelDiag(); let e = Rec(); let np = NotePool()
        for n: UInt8 in [48, 50, 52, 53, 55, 57, 59, 60] { np.noteOn(n, velocity: 100, channel: 0) }
        let tempo = 120.0, sr = 48_000.0, frames: UInt32 = 512
        var ts = 0.0
        func beatNow() -> Double { ts * tempo / 60.0 / sr }
        while beatNow() < beats {
            router.process(box: box, pool: np, playing: true, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, forceColumn: 0, out: e, diag: &diag)
            ts += Double(frames)
        }
        router.process(box: box, pool: np, playing: false, beatPos: beatNow(), tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames, out: e, diag: &diag)
        return e
    }
    private func hitIndex(_ ev: Ev) -> Int { Int(((Double(ev.sample) + 2) / beatSamples * 2).rounded()) }   // the 1/8 slot a note-on sits on
    private func expect(_ w: EuclideousDrumWalk, slot i: Int, grid: [Int] = VelocityGridMelodicTests.patterned, mix: Int = 127) -> UInt8 {
        UInt8(euclideousDrumMixScaled(w.velocity(column: w.column(positionSixteenths: Double(2 * i), beatsPerBar: 4), ranks: grid), mix: mix))
    }

    // 11. Routing: riff notes by the RIFF walk, stack notes by the STACK walk; an ALT VEL replaces that part's MIX VEL in the product; RATCH copies.
    func testRouting() {
        var l = lane()
        l.riffVelLevel = 30; l.riffVelAccent = 120
        l.stackVelLevel = 20; l.stackVelAccent = 100; l.stackVelEvery = .s4; l.stackVelDirection = .reverse
        let e = render(l)
        let riff = e.ons(cable: 1), stack = e.ons(cable: 2)
        XCTAssertGreaterThanOrEqual(riff.count, 14); XCTAssertGreaterThanOrEqual(stack.count, 14)
        for ev in riff { XCTAssertEqual(ev.vel, expect(l.riffVelWalk, slot: hitIndex(ev)), "riff slot \(hitIndex(ev))") }
        for ev in stack { XCTAssertEqual(ev.vel, expect(l.stackVelWalk, slot: hitIndex(ev)), "stack slot \(hitIndex(ev))") }
        XCTAssertGreaterThan(Set(riff.map { $0.vel }).count, 1);   // GATE TAB §1.1: the default grid on the eighth-note slots now reads two levels (4, 3)
        XCTAssertGreaterThan(Set(stack.map { $0.vel }).count, 1)
        // ALT (1 main : 1 alt by HIT), riff ALT VEL 64 ⇒ on ALT hits the RIFF walk × 64 ÷ 127, on main hits × 127 ÷ 127
        var a = l; a.altUnit = .hit; a.altMainCount = 1; a.altAltCount = 1
        var part = EuclideousAltPart(); part.velOn = true; part.vel = 64; a.altRiff = part
        var sawAlt = 0, sawMain = 0
        for ev in render(a).ons(cable: 1) {
            let main = expect(l.riffVelWalk, slot: hitIndex(ev)), alt = expect(l.riffVelWalk, slot: hitIndex(ev), mix: 64)
            XCTAssertTrue(ev.vel == main || ev.vel == alt, "slot \(hitIndex(ev)): \(ev.vel) is neither \(main) nor \(alt)")
            if ev.vel == alt && alt != main { sawAlt += 1 }; if ev.vel == main && alt != main { sawMain += 1 }
        }
        XCTAssertGreaterThan(sawAlt, 3); XCTAssertGreaterThan(sawMain, 3)
        // RATCH on output A, 3 strikes per hit: every strike carries the riff note's walk velocity
        var em = EmitterRatchetSet(); em[0] = EmitterRatchet(on: true, steps: 1, hits: 1, offset: 0, chance: 100, strikes: 3)
        var flat = lane(); flat.riffVelLevel = 77; flat.riffVelAccent = 77; flat.notesOn = false
        let r = render(flat, ratch: em).ons(cable: 1)
        XCTAssertGreaterThan(r.count, 30, "ratchet strikes")
        XCTAssertTrue(r.allSatisfy { $0.vel == 77 }, "every RATCH strike at the riff walk's velocity")
        // the shared grid: column 0 at level 1 moves slot 0 (and 8) to LEVEL on both walks' first column
        let g1 = render(l, grid: [1, 3, 5, 3, 7, 3, 5, 3])
        XCTAssertEqual(g1.ons(cable: 1).first?.vel, 30)
    }

    // 12. Chain: MIX VEL × ÷ 127 after §2.2; LEVEL = ACCENT plays one velocity; the default walk (flat 127) leaves every note as before.
    func testChain() {
        var l = lane(); l.velocityAbsolute = 64; l.riffVelLevel = 40; l.riffVelAccent = 120
        for ev in render(l).ons(cable: 1) { XCTAssertEqual(ev.vel, expect(l.riffVelWalk, slot: hitIndex(ev), mix: 64)) }
        var one = lane(); one.riffVelLevel = 90; one.riffVelAccent = 90; one.stackVelLevel = 50; one.stackVelAccent = 50
        XCTAssertEqual(Set(render(one).ons(cable: 1).map { $0.vel }), [90]); XCTAssertEqual(Set(render(one).ons(cable: 2).map { $0.vel }), [50])
        // decision A (kept by VEL/GATE DEFAULTS 2026-12-10: the top-row grid plays MAX 127): defaults — the DEFAULT grid and walks — are byte-identical
        // to a lane whose velocity is its MIX VEL (here 100 and 70)
        var plain = lane(); plain.velocityAbsolute = 100; plain.notesVelocity = 70; plain.riffVelEvery = nil; plain.stackVelEvery = nil
        let d = render(plain, grid: euclideousVelocityGridDefault)
        XCTAssertEqual(Set(d.ons(cable: 1).map { $0.vel }), [100]); XCTAssertEqual(Set(d.ons(cable: 2).map { $0.vel }), [70])
        var explicit = plain; explicit.riffVelLevel = 127; explicit.riffVelAccent = 127; explicit.riffVelEvery = .s4; explicit.riffVelStride = 3
        XCTAssertEqual(render(explicit, grid: euclideousVelocityGridDefault).ev, d.ev, "a flat-127 walk changes nothing, whatever its other settings")
    }

    // 13. The MELODIC VELOCITY tab is DRUM VELOCITY TAB's tab frame for frame: the same layout function and the same views; only the part names, the
    // fields written and the note shown differ — every edit writes ONLY the RIFF / STACK walk, never a DRUM/KIT field, and DRUM lanes keep theirs.
    func testMelodicTabWritesOnlyItsOwnWalks() {
        var l = lane()
        euclideousDrumVelApply(&l, kit: false, accentRow: false, value: 40)   // RIFF LEVEL 40 (ACCENT 127 stays above)
        euclideousDrumVelApply(&l, kit: true, accentRow: true, value: 30)     // STACK MAX 30 (MIN 1 stays below)
        XCTAssertEqual(l.riffVelWalk.level, 40); XCTAssertEqual(l.riffVelWalk.accent, 127)
        XCTAssertEqual(l.stackVelWalk.level, 1); XCTAssertEqual(l.stackVelWalk.accent, 30)
        euclideousDrumWalkApply(&l, kit: false, .length(5)); euclideousDrumWalkApply(&l, kit: false, .toggleFlip)
        euclideousDrumWalkApply(&l, kit: true, .stride(3)); euclideousDrumWalkApply(&l, kit: true, .direction(.reverse)); euclideousDrumWalkApply(&l, kit: true, .shift(9))
        XCTAssertEqual(l.riffVelLen, 5); XCTAssertEqual(l.riffVelFlip, true)
        XCTAssertEqual(l.stackVelStride, 3); XCTAssertEqual(l.stackVelDirection, .reverse); XCTAssertEqual(l.stackVelShift, 1)
        XCTAssertNil(l.drumVelLevel); XCTAssertNil(l.kitVelLevel); XCTAssertTrue(l.drumVelWalkUnset); XCTAssertTrue(l.kitWalkUnset)
        XCTAssertNil(l.riffLength); XCTAssertNil(l.riffStride, "the riff's own walk is untouched")
        euclideousDrumVelReset(&l, kit: false); XCTAssertEqual(l.riffVelWalk.level, 1); XCTAssertEqual(l.riffVelWalk.accent, 127)
        var d = lane(); d.laneMode = .drum
        euclideousDrumVelApply(&d, kit: false, accentRow: false, value: 40); euclideousDrumWalkApply(&d, kit: false, .length(5))
        XCTAssertEqual(d.drumVelLevel, 40); XCTAssertEqual(d.drumVelLen, 5); XCTAssertNil(d.riffVelLevel); XCTAssertNil(d.riffVelLen)
        XCTAssertEqual(euclideousVelPartName(drum: false, second: false), "RIFF"); XCTAssertEqual(euclideousVelPartName(drum: false, second: true), "STACK")
        XCTAssertEqual(euclideousVelPartName(drum: true, second: false), "DRUM"); XCTAssertEqual(euclideousVelPartName(drum: true, second: true), "KIT")
    }

    // 14. The strip: MELODIC nine tabs with VELOCITY after RIFF, DRUM eight; at every iPad layout the widest label (VELOCITY) fits its segment.
    /// GATE TAB §3.1 / test 17 (2026-12-09): ten MELODIC tabs then, nine since MIX left every build (2026-12-24). Every iPad at or below the references lays the page out AT a reference and scales it
    /// (`EuclideousScaleToFit`), so the widths that are drawn are the references' and the larger iPads' own (findings (e): the old raw-size list included
    /// sizes that are never laid out — 1024×768 is drawn at the landscape reference, scaled).
    func testStripFitsItsTabs() {
        let tabs = euclideousLaneStripOrder(); XCTAssertEqual(tabs, [.pool, .rhythm, .riff, .notes, .velocity, .gate, .resets, .fill, .alt])
        XCTAssertFalse(euclideousLaneStripOrder(drum: true).contains(.velocity))
        XCTAssertTrue(euclideousLaneStripOrder(drum: true).contains(.gate))
        let sizes: [CGSize] = [EuclideousScaleToFit.landscapeRef, EuclideousScaleToFit.portraitRef, CGSize(width: 1210, height: 834), CGSize(width: 1376, height: 1032), CGSize(width: 1366, height: 1024),
                               CGSize(width: 834, height: 1210), CGSize(width: 1024, height: 1366), CGSize(width: 1032, height: 1376)]
        for size in sizes {
            let p = euclideousPageLayout(size: size)
            let rel = euclideousLaneStripLayout(width: p.strip.width, tabCount: tabs.count, tilesVisible: false)   // release: no dice / padlock
            let dev = euclideousLaneStripLayout(width: p.strip.width, tabCount: tabs.count, tilesVisible: true)
            print(String(format: "GATE TAB strip %.0f×%.0f: release %.2f pt, DEBUG %.2f pt per tab", size.width, size.height, rel.segmentWidth, dev.segmentWidth))
            for t in tabs {
                let w = EuclideousLaneStripMetrics.labelWidth(t.label.count)
                XCTAssertLessThanOrEqual(w, rel.segmentWidth, "\(size): \(t.label) fits its \(rel.segmentWidth) pt release segment")
                XCTAssertLessThanOrEqual(w * 0.9, dev.segmentWidth, "\(size): \(t.label) fits the DEBUG segment within the painter's 0.9 minimum scale")
            }
        }
    }

    // §5.4 VoiceOver: the MELODIC tab's names.
    func testSpokenNames() {
        XCTAssertEqual(EuclideousPageTab.velocity.spokenName, "Velocity"); XCTAssertEqual(EuclideousPageTab.velocity.label, "VELOCITY")
        XCTAssertEqual(euclideousVelPartSpoken(drum: false, second: false), "Riff"); XCTAssertEqual(euclideousVelPartSpoken(drum: false, second: true), "Stack")
        let w = lane().riffVelWalk
        XCTAssertTrue(euclideousDrumWalkSpoken(kit: false, w, drum: false).hasPrefix("Riff walk, "))
        XCTAssertTrue(euclideousDrumWalkSpoken(kit: true, w, drum: false).hasPrefix("Stack walk, "))
        XCTAssertTrue(euclideousDrumWalkSpoken(kit: false, w).hasPrefix("Drum riff, "), "DRUM unchanged")
        XCTAssertEqual(euclideousTabAccessibilityLabel(tab: .velocity, lines: [lane()], lane: 0), "Velocity")
    }
}
