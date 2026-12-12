//  FillPoolRouterTests.swift — FILL POOL ferry (Paul 2026-12-12, `Docs/ferry-fill-pool.md`) §2: the Router's pool branch on DRUM lanes.
//  §7 tests 1 (what an old session plays), 2–4, 6–8 and 14, driven through a real Router (no golden document is a DRUM lane, so this IS the
//  engine proof). 120 BPM, 48 kHz, lane rate 1/8: a step is 12 000 samples, a bar 96 000. DRUM OUTPUT = A (cable 1), KIT OUTPUT = B (cable 2).

import XCTest

final class FillPoolRouterTests: XCTestCase {
    /// FILL POOL FOLLOWS THE KIT (2026-12-12): the default kit (lane 1, no template) these tests read the pool against, and the
    /// ferry\'s canvas pool, set BY HAND on the test lanes so the fill mechanics below keep their 50 48 45 41.
    private let K = euclideousDrumPoolDefault(lane: 0)
    private static let canvasPool: [UInt8] = [50, 48, 45, 41]

    private struct Ev: Equatable { let sample: Int64; let cable: UInt8; let on: Bool; let note: UInt8; let vel: UInt8 }
    private struct Note: Equatable { let cable: UInt8; let note: UInt8; let vel: UInt8; let on: Int64; var off: Int64? }
    private final class Rec: MIDIEmitter {
        var ev: [Ev] = []
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
            let st = b0 & 0xF0
            guard st == 0x90 || st == 0x80 else { return }
            ev.append(Ev(sample: sampleTime, cable: cable, on: st == 0x90 && b2 > 0, note: b1, vel: b2))
        }
        /// Note-ons on `cable` with onset in [lo, hi) beats, in time order (then by pitch).
        func ons(_ cable: UInt8, _ lo: Double = 0, _ hi: Double = .infinity) -> [Ev] {
            ev.filter { $0.on && $0.cable == cable && Double($0.sample) >= lo * 24_000 - 2 && Double($0.sample) < hi * 24_000 - 2 }
                .sorted { $0.sample != $1.sample ? $0.sample < $1.sample : $0.note < $1.note }
        }
        func pitches(_ cable: UInt8, _ lo: Double = 0, _ hi: Double = .infinity) -> [Int] { ons(cable, lo, hi).map { Int($0.note) } }
        /// Onsets are sample-truncated (±1), and a lane with a fill plan reaches a step's sample by another sum than one without — so times are
        /// compared on a 16-sample grid (a third of a millisecond): `at` = the onsets, `keys` = (time, note, velocity) per note-on.
        static func q(_ sample: Int64) -> Int64 { Int64((Double(sample) / 16).rounded()) * 16 }
        func at(_ cable: UInt8, _ lo: Double = 0, _ hi: Double = .infinity) -> [Int64] { ons(cable, lo, hi).map { Rec.q($0.sample) } }
        func keys(_ cable: UInt8, _ lo: Double = 0, _ hi: Double = .infinity) -> [[Int64]] { ons(cable, lo, hi).map { [Rec.q($0.sample), Int64($0.note), Int64($0.vel)] } }
        var allKeys: [[Int64]] { ev.map { [Rec.q($0.sample), Int64($0.cable), $0.on ? 1 : 0, Int64($0.note), Int64($0.vel)] } }
        /// Both parts merged in time order (DRUM before KIT on a shared sample).
        func merged(_ lo: Double = 0, _ hi: Double = .infinity) -> [Int] {
            (ons(1, lo, hi) + ons(2, lo, hi)).sorted { $0.sample != $1.sample ? $0.sample < $1.sample : $0.cable < $1.cable }.map { Int($0.note) }
        }
        /// Every note of `cable`, paired on → off in emission order.
        func notes(_ cable: UInt8) -> [Note] {
            var out: [Note] = [], open: [UInt8: [Int]] = [:]
            for e in ev where e.cable == cable {
                if e.on { open[e.note, default: []].append(out.count); out.append(Note(cable: cable, note: e.note, vel: e.vel, on: e.sample, off: nil)) }
                else if var l = open[e.note], !l.isEmpty { out[l.removeFirst()].off = e.sample; open[e.note] = l }
            }
            return out.sorted { $0.on < $1.on }
        }
    }

    /// A DRUM lane E(pulses, steps) at 1/8, drum 36 → A, kit (60…67, NO rank lit, so the kit's own second drum is silent) → B, PLAY KIT reading on
    /// (`swapOn` and `notesOn`), every bar a whole-bar fill. The pool is the canvas's 50 48 45 41 (stored, as if set by hand) and LAND the default unless a test writes them.
    private func lane(pulses: Int = 3, steps: Int = 8, order: EuclideousFillDrumOrder = .run, hits: EuclideousFillHits = .all,
                      armed: [Bool] = [Bool](repeating: true, count: 8), playKit: Bool = true) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: pulses, steps: steps, octave: 0, rate: .r1_8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.laneMode = .drum; l.ensureKitWalk()
        l.drumNote = 36; l.drumPool = [60, 61, 62, 63, 64, 65, 66, 67]; l.drumPoolLit = [Bool](repeating: false, count: 8)
        l.notesOn = true; l.swapOn = playKit
        l.riffOutMask = 0b0001; l.notesOutMask = 0b0010
        GateEngineTests.pinOldGateDefaults(&l)
        l.fillOn = true; l.fillBars = armed; l.fillDrumOrder = order; l.fillHits = hits
        l.fillPool = Self.canvasPool   // set by hand: the pool no longer follows this lane's kit (60…63)
        return l
    }
    private func state(_ l: EuclidLine) -> PluginState {
        var c = Machine(machineID: "gold", type: .euclid)
        c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
        c.paramsA.euclidLines = [l] + (1..<4).map { _ in EuclidLine(enabled: false) }
        var sc = SceneState.empty(); sc.stepRate = .r1_8
        sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a, .b, .c, .d])
        var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
        st.euclideousNoteSource = .midi
        st.euclideousSameNoteGuard = false   // the SAME-NOTE GAP shortens a drum's repeat by its guard gap — it has its own tests
        return st
    }
    /// Plays `phases` back to back — each (lane, until beat) — then stops.
    private func run(_ phases: [(EuclidLine, Double)], frames: UInt32 = 512, soloPart: UInt16 = 0, edit: ((inout PluginState) -> Void)? = nil) -> Rec {
        let router = Router(); var diag = KernelDiag(); let e = Rec(); let np = NotePool()
        var ts = 0.0
        func beatNow() -> Double { ts * 120 / 60.0 / 48_000 }
        var last: SnapshotBox? = nil
        for (l, until) in phases {
            var st = state(l); edit?(&st)
            let box = SnapshotBuilder.build(from: st); last = box
            while beatNow() < until {
                router.process(box: box, pool: np, playing: true, beatPos: beatNow(), tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: frames, forceColumn: 0, euclideousPartSoloLive: soloPart == 0 ? 0 : (0x100 | soloPart), out: e, diag: &diag)
                ts += Double(frames)
            }
        }
        if let box = last { router.process(box: box, pool: np, playing: false, beatPos: beatNow(), tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: frames, out: e, diag: &diag) }
        return e
    }
    private func run(_ l: EuclidLine, beats: Double = 4) -> Rec { run([(l, beats)]) }

    // the lane's own pattern, as the engine builds it: E(3,8) hits on steps 0, 3 and 6 (the canvas's rhythm)
    func testTheCanvasRhythmIsHitsOnSteps036() {
        var buf = [Bool](repeating: false, count: 64); var micro = [Double](repeating: 0, count: 64)
        let n = euclideousBuildHitPatternInto(lane(), cells: &buf, micro: &micro)
        XCTAssertEqual((0..<n).filter { buf[$0] }, [0, 3, 6])
        XCTAssertEqual(run(lane(armed: [Bool](repeating: false, count: 8))).at(1, 0, 4), [0, 36_000, 72_000], "no fill: the drum on its three hits")
    }

    // §7 test 2 — the canvas check through the Router: E(3,8), HITS ALL, ×1, BAR ⇒ N 8; pool 50 48 45 41 all lit (KIT side → B); lane drum 36 (→ A).
    func testOrderCanvasCheck() {
        XCTAssertEqual(run(lane(order: .run)).pitches(2, 0, 4), [50, 50, 48, 48, 45, 45, 41, 41])
        XCTAssertEqual(run(lane(order: .alt)).pitches(2, 0, 4), [50, 48, 45, 41, 50, 48, 45, 41])
        let g = run(lane(order: .gaps))
        XCTAssertEqual(g.merged(0, 4), [36, 50, 48, 36, 45, 41, 36, 50], "GAPS keeps the lane's drum on its hits, the pool between")
        XCTAssertEqual(g.pitches(1, 0, 4), [36, 36, 36], "…the drum on the DRUM part"); XCTAssertEqual(g.pitches(2, 0, 4), [50, 48, 45, 41, 50], "…the pool on the KIT part")
        XCTAssertEqual(run(lane(order: .stutter)).pitches(2, 0, 4), [Int](repeating: 50, count: 8))
        for o in [EuclideousFillDrumOrder.run, .alt, .stutter] { XCTAssertTrue(run(lane(order: o)).pitches(1, 0, 4).isEmpty, "\(o): nothing on the DRUM part — the pool replaces the lane's own drum") }
        // every slot on the step grid, one strike each
        XCTAssertEqual(run(lane(order: .run)).at(2, 0, 4), (0..<8).map { Int64($0) * 12_000 })
        // lit slots only, in slot order
        var l = lane(order: .run); l.fillPoolLit = [false, true, false, true]
        XCTAssertEqual(run(l).pitches(2, 0, 4), [48, 48, 48, 48, 41, 41, 41, 41])
    }

    // §7 test 2 — SHUFFLE matches its seed (lane, bar, slot) and repeats for the same bar.
    func testShuffleMatchesItsSeed() {
        let pool = [50, 48, 45, 41]
        let e = run(lane(order: .shuffle), beats: 12)
        for bar in 0..<3 {
            let want = (0..<8).map { pool[min(3, Int(euclideousFillDrumShuffleDraw(lane: 0, bar: bar, slot: $0) * 4))] }
            XCTAssertEqual(e.pitches(2, Double(bar) * 4, Double(bar + 1) * 4), want, "bar \(bar)")
        }
        XCTAssertEqual(run(lane(order: .shuffle), beats: 12).ev, e.ev, "the same run repeats exactly")
    }

    // §7 test 3 — GAPS with one lit slot: the drum on its hits, that slot on every other sounding slot; KEEP ⇒ the drum only; FLIP ⇒ the slot only.
    func testGapsWithOneLitSlot() {
        func one(_ hits: EuclideousFillHits) -> Rec { var l = lane(order: .gaps, hits: hits); l.fillPoolLit = [false, false, true, false]; l.fillSwell = 1; return run(l) }   // SWELL only so KEEP isn't neutral
        XCTAssertEqual(one(.all).merged(0, 4), [36, 45, 45, 36, 45, 45, 36, 45])
        let keep = one(.keep)
        XCTAssertEqual(keep.pitches(1, 0, 4), [36, 36, 36], "HITS KEEP: the drum only"); XCTAssertTrue(keep.pitches(2, 0, 4).isEmpty)
        let flip = one(.flip)
        XCTAssertEqual(flip.pitches(2, 0, 4), [45, 45, 45, 45, 45], "HITS FLIP: the slot only"); XCTAssertTrue(flip.pitches(1, 0, 4).isEmpty)
    }

    // §7 test 4 — neutral (ORDER GAPS, HITS KEEP, LAND off, V2's other neutral values) equals no fill for 32 bars — the kit's own second drum included.
    func testNeutralEqualsNoFillFor32Bars() {
        var l = lane(order: .gaps, hits: .keep)
        l.drumPoolLit = [true, true, false, true, false, false, false, false]; l.swapMode = .layer; l.swapHits = 2; l.swapOf = 3   // the kit plays its own pattern
        l.fillPool = [70, 71, 72, 73]; l.fillPoolLit = [true, false, true, false]; l.fillPoolSource = [.drum, .kit, .drum, .kit]   // the pool isn't part of neutral
        XCTAssertTrue(l.fillDrumNeutral)
        var off = l; off.fillOn = false
        let a = run(l, beats: 128), b = run(off, beats: 128)
        XCTAssertEqual(a.ev, b.ev, "byte for byte: a neutral fill never arms")
        XCTAssertGreaterThan(a.ons(1).count, 90); XCTAssertGreaterThan(a.ons(2).count, 40, "both parts really played")
        XCTAssertTrue(a.ev.allSatisfy { !(70...73).contains($0.note) }, "no pool note anywhere")
    }

    /// FILL POOL FOLLOWS THE KIT (Paul 2026-12-12): with no pool note set by hand the engine plays the kit's lowest ranks, repeats dropped —
    /// and a kit edit moves the fill with it; a hand-set pool is what plays whatever the kit is.
    func testAnUntouchedPoolPlaysTheKitsLowestRanks() {
        var l = lane(order: .alt, armed: [true] + [Bool](repeating: false, count: 7)); l.fillPool = nil   // the kit is 60…67
        XCTAssertEqual(run(l).pitches(2, 0, 4), [60, 61, 62, 63, 60, 61, 62, 63], "ranks 1–4 on KIT OUTPUT")
        l.drumPool = [60, 60, 64, 60, 64, 65, 66, 67]
        XCTAssertEqual(run(l).pitches(2, 0, 4), [60, 64, 65, 66, 60, 64, 65, 66], "the edited kit, each note once")
        l.fillPool = [50, 48, 45, 41]
        XCTAssertEqual(run(l).pitches(2, 0, 4), [50, 48, 45, 41, 50, 48, 45, 41], "a hand-set pool is kept")
    }
    // §7 test 6 — routing: each note leaves on its side's output; muting PLAY KIT silences the KIT side only, PLAY DRUM the DRUM side only.
    func testRoutingBySide() {
        // slots 1 and 3 → DRUM side, 2 and 4 → KIT side; ALT walks 50 48 45 41
        func mixed(_ order: EuclideousFillDrumOrder = .alt, land: EuclideousFillSource? = nil) -> EuclidLine {
            var l = lane(order: order, armed: [true] + [Bool](repeating: false, count: 7))
            l.fillPoolSource = [.drum, .kit, .drum, .kit]
            if let s = land { l.fillLand = true; l.fillLandSource = s }
            return l
        }
        let e = run(mixed())
        XCTAssertEqual(e.pitches(1, 0, 4), [50, 45, 50, 45], "DRUM-side slots on DRUM OUTPUT (A)")
        XCTAssertEqual(e.pitches(2, 0, 4), [48, 41, 48, 41], "KIT-side slots on KIT OUTPUT (B)")
        XCTAssertTrue(e.ev.allSatisfy { $0.cable <= 2 }, "nothing on C or D (cable 0 is ALL)")
        XCTAssertEqual(e.ons(0, 0, 4).count, 8, "ALL carries the union")
        // PLAY KIT off (the button writes notesOn = false): nothing on KIT OUTPUT; the KIT-side slots play the lane's own drum on DRUM OUTPUT (KIT OFF)
        var k = mixed(); k.notesOn = false
        XCTAssertEqual(run(k).pitches(1, 0, 4), [50, 36, 45, 36, 50, 36, 45, 36]); XCTAssertTrue(run(k).pitches(2, 0, 4).isEmpty, "muting PLAY KIT moves KIT-side slots to the lane's drum")
        // PLAY DRUM off: the DRUM side goes, the KIT side stays
        var d = mixed(); d.riffOn = false
        XCTAssertTrue(run(d).pitches(1, 0, 4).isEmpty, "muting PLAY DRUM silences DRUM-side slots"); XCTAssertEqual(run(d).pitches(2, 0, 4), [48, 41, 48, 41])
        // GAPS's own-drum notes are the DRUM part's
        var g = mixed(.gaps); g.fillPoolSource = nil
        XCTAssertEqual(run(g).pitches(1, 0, 4), [36, 36, 36])
        g.riffOn = false
        XCTAssertTrue(run(g).pitches(1, 0, 4).isEmpty, "muting PLAY DRUM silences GAPS's drum notes"); XCTAssertEqual(run(g).pitches(2, 0, 4), [50, 48, 45, 41, 50])
        // LAND: on its side's output, and muted with its side's PLAY button only
        let lk = run(mixed(land: .kit), beats: 8), ld = run(mixed(land: .drum), beats: 8)
        XCTAssertEqual(lk.pitches(2, 4, 4.4), [49], "a KIT LAND on B"); XCTAssertEqual(lk.pitches(1, 4, 4.4), [36], "with the kick on A")
        XCTAssertEqual(ld.pitches(1, 4, 4.4), [36, 49], "a DRUM LAND on A, with the kick"); XCTAssertTrue(ld.pitches(2, 4, 4.4).isEmpty)
        var lkOff = mixed(land: .kit); lkOff.notesOn = false
        XCTAssertTrue(run(lkOff, beats: 8).pitches(2, 4, 4.4).isEmpty, "muting PLAY KIT silences a KIT LAND"); XCTAssertEqual(run(lkOff, beats: 8).pitches(1, 4, 4.4), [36])
        var ldK = mixed(land: .drum); ldK.notesOn = false
        XCTAssertEqual(run(ldK, beats: 8).pitches(1, 4, 4.4), [36, 49], "…and leaves a DRUM LAND alone")
        var ldOff = mixed(land: .drum); ldOff.riffOn = false
        XCTAssertTrue(run(ldOff, beats: 8).pitches(1, 4, 4.4).isEmpty, "muting PLAY DRUM silences a DRUM LAND (and the kick)")
        var lkD = mixed(land: .kit); lkD.riffOn = false
        XCTAssertEqual(run(lkD, beats: 8).pitches(2, 4, 4.4), [49], "…and leaves a KIT LAND alone")
        // the header's KIT / DRUM masters gate the same parts
        XCTAssertTrue(run([(mixed(), 4)], edit: { $0.swapMaster = false }).pitches(2, 0, 4).isEmpty); XCTAssertEqual(run([(mixed(), 4)], edit: { $0.swapMaster = false }).pitches(1, 0, 4), [50, 36, 45, 36, 50, 36, 45, 36], "the KIT master off falls back like PLAY KIT off")
        XCTAssertTrue(run([(mixed(), 4)], edit: { $0.drumMaster = false }).pitches(1, 0, 4).isEmpty)
        // moved outputs follow: DRUM OUTPUT C, KIT OUTPUT D
        var m = mixed(); m.riffOutMask = 0b0100; m.notesOutMask = 0b1000
        XCTAssertEqual(run(m).pitches(3, 0, 4), [50, 45, 50, 45]); XCTAssertEqual(run(m).pitches(4, 0, 4), [48, 41, 48, 41])
    }

    // Paul 2026-12-12, "follow the lamp": a KIT-side fill drum goes out of KIT OUTPUT only while PLAY KIT READS on — the second drum switched on
    // (`swapOn`) AND `notesOn`; no kit rank need be lit. KIT OFF (Paul 2026-12-12, later): while it reads off, a KIT-side slot plays the lane's
    // own drum on the DRUM part at the DRUM walk's velocity, so a fresh DRUM lane (`swapOn` off) still fills — on its drum alone. A KIT LAND stays silent.
    func testKitSideFollowsThePlayKitLamp() {
        let fresh = run(lane(playKit: false))
        XCTAssertTrue(fresh.pitches(2).isEmpty, "PLAY KIT reads off ⇒ nothing on KIT OUTPUT")
        XCTAssertEqual(fresh.pitches(1, 0, 4), [Int](repeating: 36, count: 8), "…the default (all-KIT) pool plays the lane's own drum on every slot")
        XCTAssertEqual(fresh.at(1, 0, 4), (0..<8).map { Int64($0) * 12_000 }, "…on the fill's own slots")
        var drumOff = lane(playKit: false); drumOff.riffOn = false
        XCTAssertTrue(run(drumOff).ev.isEmpty, "PLAY DRUM off too ⇒ silent")
        var l = lane(armed: [true] + [Bool](repeating: false, count: 7), playKit: false); l.fillLand = true
        let e = run(l, beats: 8)
        XCTAssertTrue(e.pitches(2).isEmpty, "…the KIT LAND is silent"); XCTAssertEqual(e.pitches(1, 4, 8), [36, 36, 36], "the bar after plays the lane as written (no LAND note on the drum)")
        XCTAssertEqual(run(lane(playKit: true)).pitches(2, 0, 4).count, 8, "PLAY KIT on, no kit rank lit ⇒ the pool sounds")
        var d = lane(playKit: false); d.fillPoolSource = [.drum, .drum, .drum, .drum]
        XCTAssertEqual(run(d).pitches(1, 0, 4), [50, 50, 48, 48, 45, 45, 41, 41], "DRUM-side slots don't depend on PLAY KIT")
    }

    // §7 test 7 — velocity: DRUM-side notes take the DRUM walk × the DRUM part's MIX VEL, KIT-side notes the KIT walk × the KIT part's (as FILL
    // MAIN / FILL 2ND were built), × SWELL; no kit trim on a pool note, even one that shares a kit rank's note.
    func testVelocityBySideWithSwellAndNoTrim() {
        var l = lane(order: .alt); l.fillPoolSource = [.drum, .kit, .drum, .kit]
        l.drumVelLevel = 90; l.drumVelAccent = 90; l.kitVelLevel = 30; l.kitVelAccent = 30
        l.drumPool = [50, 48, 45, 41, 64, 65, 66, 67]; l.kitTrim = [20, 20, 20, 20, 20, 20, 20, 20]   // the kit's ranks hold the pool's notes, each trimmed +20
        let e = run(l)
        XCTAssertTrue(e.ons(1, 0, 4).allSatisfy { $0.vel == 90 }, "DRUM side: the DRUM walk's 90"); XCTAssertEqual(e.ons(1, 0, 4).count, 4)
        XCTAssertTrue(e.ons(2, 0, 4).allSatisfy { $0.vel == 30 }, "KIT side: the KIT walk's 30 — NOT 50: no kit trim on a pool note"); XCTAssertEqual(e.ons(2, 0, 4).count, 4)
        // MIX VEL ÷ 127 after, per part
        var m = l; m.velocityAbsolute = 64; m.notesVelocity = 100
        let em = run(m)
        XCTAssertTrue(em.ons(1, 0, 4).allSatisfy { Int($0.vel) == euclideousDrumMixScaled(90, mix: 64) }); XCTAssertTrue(em.ons(2, 0, 4).allSatisfy { Int($0.vel) == euclideousDrumMixScaled(30, mix: 100) })
        // SWELL: slot k of N plays × euclideousFillSwellFactor, on both sides
        var s = l; s.fillSwell = 3
        let es = run(s)
        let both = (es.ons(1, 0, 4) + es.ons(2, 0, 4)).sorted { $0.sample < $1.sample }
        XCTAssertEqual(both.count, 8)
        for (k, ev) in both.enumerated() {
            let base = ev.cable == 1 ? 90.0 : 30.0
            XCTAssertEqual(Int(ev.vel), max(1, min(127, Int((base * euclideousFillSwellFactor(swell: 3, slot: k, count: 8)).rounded()))), "slot \(k)")
        }
        // GAPS's own-drum notes: the DRUM walk
        var g = lane(order: .gaps); g.drumVelLevel = 77; g.drumVelAccent = 77; g.kitVelLevel = 30; g.kitVelAccent = 30
        XCTAssertTrue(run(g).ons(1, 0, 4).allSatisfy { $0.vel == 77 }); XCTAssertTrue(run(g).ons(2, 0, 4).allSatisfy { $0.vel == 30 })
    }

    // §7 test 7 — gate: each side's own GATE tab length (DRUM / KIT gate walk), never scaled by the fill.
    func testGateBySide() {
        var l = lane(order: .alt); l.fillPoolSource = [.drum, .kit, .drum, .kit]
        l.drumGateShort = .s16; l.drumGateLong = .s16; l.kitGateShort = .s32; l.kitGateLong = .s32
        let e = run(l)
        let a = e.notes(1).filter { $0.on < 96_000 }, b = e.notes(2).filter { $0.on < 96_000 }
        XCTAssertEqual(a.count, 4); XCTAssertEqual(b.count, 4)
        for n in a { XCTAssertEqual(Double((n.off ?? -1) - n.on), 6_000, accuracy: 3, "DRUM side: 1/16") }
        for n in b { XCTAssertEqual(Double((n.off ?? -1) - n.on), 3_000, accuracy: 3, "KIT side: 1/32") }
        // LAND takes its side's gate too
        var d = lane(armed: [true] + [Bool](repeating: false, count: 7)); d.fillLand = true; d.fillLandSource = .drum; d.drumGateShort = .s16; d.drumGateLong = .s16; d.kitGateShort = .s32; d.kitGateLong = .s32
        let land = run(d, beats: 8).notes(1).first { $0.note == 49 }
        XCTAssertEqual(Double((land?.off ?? -1) - (land?.on ?? 0)), 6_000, accuracy: 3)
        d.fillLandSource = .kit
        let landK = run(d, beats: 8).notes(2).first { $0.note == 49 }
        XCTAssertEqual(Double((landK?.off ?? -1) - (landK?.on ?? 0)), 3_000, accuracy: 3)
    }

    // §7 test 7 / §2.6 — LAND: the LAND note once on the downbeat after the region at its side's ACCENT (MAX) — not the walk's value, no kit trim,
    // no × 1.3 — and (Paul 2026-12-12, "pattern only") the lane's own drum only where its pattern has a hit, at its normal velocity.
    func testLandTakesItsSidesAccentAndLeavesTheDrumAlone() {
        func landLane(_ src: EuclideousFillSource, pulses: Int = 3) -> EuclidLine {
            var l = lane(pulses: pulses, armed: [true] + [Bool](repeating: false, count: 7))
            l.fillLand = true; l.fillLandSource = src
            l.drumVelLevel = 40; l.drumVelAccent = 100; l.drumVelFlip = true   // FLIP ⇒ the top-row walk plays MIN: the drum's normal velocity is 40
            l.kitVelLevel = 20; l.kitVelAccent = 77; l.kitRiffFlip = true
            l.drumPool = [49, 49, 49, 49, 49, 49, 49, 49]; l.kitTrim = [30, 30, 30, 30, 30, 30, 30, 30]   // a kit of 49s trimmed +30: the LAND note must ignore it
            return l
        }
        let k = run(landLane(.kit), beats: 12)
        XCTAssertEqual(k.keys(2, 4, 12), [[96_000, 49, 77]], "KIT LAND: once, on the downbeat, at the KIT MAX (77), no trim")
        XCTAssertEqual(k.ons(1, 4, 4.4).map { [Int64($0.note), Int64($0.vel)] }, [[36, 40]], "the kick lands with it at its normal 40 — no × 1.3")
        let d = run(landLane(.drum), beats: 12)
        XCTAssertEqual(d.ons(1, 4, 4.4).map { [Int64($0.note), Int64($0.vel)] }, [[36, 40], [49, 100]], "DRUM LAND: the DRUM MAX (100) beside the kick's 40")
        XCTAssertEqual(d.ons(1, 4, 12).filter { $0.note == 49 }.count, 1, "once")
        // the bar after the region is otherwise the lane as written
        var plain = landLane(.kit); plain.fillOn = false
        XCTAssertEqual(k.keys(1, 4, 12), run(plain, beats: 12).keys(1, 4, 12), "the lane's drum after the fill is exactly the lane without it")
        // MIX VEL ÷ 127 scales LAND like every drum-lane note
        var mx = landLane(.kit); mx.notesVelocity = 64
        XCTAssertEqual(run(mx, beats: 8).ons(2, 4, 8).map { Int($0.vel) }, [euclideousDrumMixScaled(77, mix: 64)])
        // a pattern that RESTS on the downbeat: the LAND note alone — the drum is not forced
        var rest = landLane(.kit); rest.rotate = 1
        var buf = [Bool](repeating: false, count: 64); var micro = [Double](repeating: 0, count: 64)
        let n = euclideousBuildHitPatternInto(rest, cells: &buf, micro: &micro)
        XCTAssertFalse(buf[0], "this pattern rests on step 1 (hits \((0..<n).filter { buf[$0] }))")
        let r = run(rest, beats: 8)
        XCTAssertEqual(r.pitches(2, 4, 4.4), [49], "the crash lands alone"); XCTAssertTrue(r.pitches(1, 4, 4.4).isEmpty, "no forced kick on a rest")
        var restPlain = rest; restPlain.fillOn = false
        XCTAssertEqual(r.keys(1, 4, 8), run(restPlain, beats: 8).keys(1, 4, 8))
        // LAND off: nothing extra
        var none = landLane(.kit); none.fillLand = false
        XCTAssertTrue(run(none, beats: 8).pitches(2, 4, 8).isEmpty)
        // a MELODIC lane's LAND is as built: the rejoin step is forced and boosted (FILL TAB §2.6)
        XCTAssertFalse(EuclideousFillPlan(line: landLane(.kit), originBeat: 0, beatsPerBar: 4, sub: 0.5, isDrum: false).isDrum)
    }

    // §7 test 8 — the kit in a region: none of its notes sound inside; over a 4-bar loop with one ×4 BUILD fill bar the kit's notes (so its
    // counters and pass position) and the lane's drum in the bars after equal those with FILL off, event for event.
    func testTheKitIsSilentInsideAFillAndLinesUpAfter() {
        func kitLane(_ change: (inout EuclidLine) -> Void) -> EuclidLine {
            var l = lane(pulses: 5, steps: 8, order: .run, hits: .build, armed: [false, true, false, false] + [Bool](repeating: false, count: 12))
            l.fillLoop = 4; l.fillSpeed = 4                                    // ×4
            l.fillPool = [80, 81, 82, 83]; l.fillPoolSource = [.drum, .kit, .drum, .kit]   // pool notes nothing else plays
            l.drumPoolLit = [true, true, false, true, true, false, false, false]            // the kit walks four lit ranks: 60 61 63 64
            change(&l)
            return l
        }
        let variants: [(String, (inout EuclidLine) -> Void)] = [
            ("LAYER 2 of 3", { $0.swapMode = .layer; $0.swapHits = 2; $0.swapOf = 3 }),
            ("SWAP 1 of 2", { $0.swapMode = .swap; $0.swapHits = 1; $0.swapOf = 2 }),
            ("MISSES + DELAY 1", { $0.swapMode = .layer; $0.swapCount = .misses; $0.swapHits = 1; $0.swapOf = 2; $0.swapDelay = 1 }),
            ("PASSES", { $0.swapMode = .layer; $0.swapCount = .passes; $0.swapHits = 1; $0.swapOf = 2 }),
        ]
        for (name, change) in variants {
            let on = kitLane(change); var off = on; off.fillOn = false
            let a = run(on, beats: 48), b = run(off, beats: 48)   // 12 bars: regions are bars 1, 5 and 9
            let kitNotes: Set<UInt8> = [60, 61, 63, 64]
            XCTAssertGreaterThan(b.ons(2).filter { kitNotes.contains($0.note) }.count, 6, "\(name): the kit really plays")
            XCTAssertGreaterThan(Set(b.ons(2).map { $0.note }).count, 1, "\(name): …and walks more than one rank")
            for bar in [1, 5, 9] {
                let lo = Double(bar) * 4, hi = lo + 4
                XCTAssertTrue(a.ons(2, lo, hi).allSatisfy { !kitNotes.contains($0.note) }, "\(name): no kit note inside the region of bar \(bar)")
                XCTAssertTrue(a.ons(1, lo, hi).allSatisfy { $0.note == 80 || $0.note == 82 }, "\(name): only DRUM-side pool notes on A inside bar \(bar)")
                XCTAssertFalse(a.ons(1, lo, hi).isEmpty); XCTAssertFalse(a.ons(2, lo, hi).isEmpty, "\(name): the fill itself plays on both sides")
            }
            for bar in 0..<12 where ![1, 5, 9].contains(bar) {
                let lo = Double(bar) * 4, hi = lo + 4
                XCTAssertEqual(a.keys(2, lo, hi), b.keys(2, lo, hi), "\(name): the kit in bar \(bar) is exactly the kit with FILL off")
                XCTAssertEqual(a.keys(1, lo, hi), b.keys(1, lo, hi), "\(name): the drum in bar \(bar) too")
            }
        }
    }

    // §7 test 14 — switching a slot's side keeps its note and moves its routing from the next note on.
    func testSwitchingTheSideMovesTheRouting() {
        var kit = lane(order: .stutter); kit.fillPoolLit = [true, false, false, false]
        var drum = kit; euclideousFillPoolSetSource(&drum, row: 0, source: .drum)
        XCTAssertEqual(drum.fillPoolResolved(kit: K), kit.fillPoolResolved(kit: K), "the note is kept")
        let e = run([(kit, 1.75), (drum, 3.75), (kit, 6)])   // the edits land between two steps (beats 1.75 and 3.75)
        XCTAssertEqual(e.at(2, 0, 2), [0, 12_000, 24_000, 36_000], "KIT side: B"); XCTAssertTrue(e.ons(1, 0, 2).isEmpty)
        XCTAssertEqual(e.at(1, 2, 4), [48_000, 60_000, 72_000, 84_000], "DRUM side from the next note on: A"); XCTAssertTrue(e.ons(2, 2, 4).isEmpty)
        XCTAssertEqual(e.at(2, 4, 6), [96_000, 108_000, 120_000, 132_000], "…and back"); XCTAssertTrue(e.ons(1, 4, 6).isEmpty)
        XCTAssertTrue((e.ons(1) + e.ons(2)).allSatisfy { $0.note == 50 })
        for c: UInt8 in [1, 2] { XCTAssertTrue(e.notes(c).allSatisfy { $0.off != nil }, "no stuck note on cable \(c)") }
        // LAND's side moves the same way
        var l = lane(armed: [true] + [Bool](repeating: false, count: 7)); l.fillLand = true
        var ld = l; euclideousFillPoolSetSource(&ld, row: euclideousFillPoolLandRow, source: .drum)
        XCTAssertEqual(ld.fillLandNoteResolved, 49)
        XCTAssertEqual(run([(l, 1.75), (ld, 8)]).pitches(1, 4, 4.4), [36, 49]); XCTAssertEqual(run([(ld, 1.75), (l, 8)]).pitches(2, 4, 4.4), [49])
    }

    // §7 test 1 — what an old DRUM session with MAIN only and LAND on now plays: the pool's defaults, not its old MAIN/2ND/3RD choice.
    func testAnOldMainOnlySessionPlaysThePoolDefaults() {
        func old(playKit: Bool) -> EuclidLine {
            var l = lane(armed: [true] + [Bool](repeating: false, count: 7), playKit: playKit)
            l.fillDrumOrder = nil; l.fillHits = nil                       // stored nil: RUN, HITS ALL
            l.fillDrums = [.main]; l.fillThird = 51; l.fillLand = true    // FILL · DRUMS' fields, as an old session stored them
            return l
        }
        // with PLAY KIT reading on: toms high to low out of KIT OUTPUT, then the crash (49, not the old third 51) on the downbeat with the kick
        let e = run(old(playKit: true), beats: 8)
        XCTAssertEqual(e.pitches(2, 0, 4), [50, 50, 48, 48, 45, 45, 41, 41]); XCTAssertTrue(e.pitches(1, 0, 4).isEmpty, "the lane's drum no longer rolls through the region")
        XCTAssertEqual(e.pitches(2, 4, 4.4), [49]); XCTAssertEqual(e.pitches(1, 4, 4.4), [36])
        XCTAssertTrue(e.ev.allSatisfy { $0.note != 51 }, "fillThird is no longer read")
        // with PLAY KIT reading off (no second drum switched on): the region plays the lane's drum on every slot (KIT OFF); the KIT LAND is silent
        let q = run(old(playKit: false), beats: 8)
        XCTAssertEqual(q.pitches(1, 0, 4), [Int](repeating: 36, count: 8)); XCTAssertTrue(q.ons(2).isEmpty); XCTAssertEqual(q.pitches(1, 4, 8), [36, 36, 36])
    }

    // §2 — a DRUM lane's fill steps run forward whatever melodic ORDER it stored before it became a DRUM lane.
    func testAStoredMelodicOrderNoLongerRemapsADrumFill() {
        let plain = lane(order: .gaps)
        for o in [EuclideousFillOrder.rev, .bounce, .shuffle, .stutter] {
            var l = plain; l.fillOrder = o
            XCTAssertEqual(run(l).ev, run(plain).ev, "\(o)")   // both run the fill path: byte for byte
            XCTAssertEqual(EuclideousFillPlan(line: l, originBeat: 0, beatsPerBar: 4, sub: 0.5, isDrum: true).order, .fwd)
            XCTAssertEqual(EuclideousFillPlan(line: l, originBeat: 0, beatsPerBar: 4, sub: 0.5, isDrum: false).order, o, "a MELODIC lane keeps its ORDER")
        }
    }

    // §2.4 — a held part solo follows the note's own part inside a fill region (the lane's swap decision no longer tags the fill's notes).
    func testPartSoloInsideARegion() {
        var l = lane(order: .alt); l.fillPoolSource = [.drum, .kit, .drum, .kit]
        l.drumPoolLit = [true] + [Bool](repeating: false, count: 7); l.swapMode = .swap; l.swapHits = 1; l.swapOf = 1   // every hit would be a SWAP target
        let drumOnly = run([(l, 4)], soloPart: 0b01), kitOnly = run([(l, 4)], soloPart: 0b10)
        XCTAssertEqual(drumOnly.pitches(1, 0, 4), [50, 45, 50, 45]); XCTAssertTrue(drumOnly.pitches(2, 0, 4).isEmpty, "DRUM part soloed")
        XCTAssertEqual(kitOnly.pitches(2, 0, 4), [48, 41, 48, 41]); XCTAssertTrue(kitOnly.pitches(1, 0, 4).isEmpty, "KIT part soloed")
        // a DRUM-side LAND note on a step that is also a SWAP target of the kit stays the DRUM part's
        var d = lane(armed: [true] + [Bool](repeating: false, count: 7)); d.fillLand = true; d.fillLandSource = .drum
        d.drumPoolLit = [true] + [Bool](repeating: false, count: 7); d.swapMode = .swap; d.swapHits = 1; d.swapOf = 1
        XCTAssertEqual(run([(d, 8)], soloPart: 0b01).pitches(1, 4, 4.4), [49], "DRUM soloed: the LAND note (the kick is swapped away)")
        XCTAssertTrue(run([(d, 8)], soloPart: 0b10).pitches(1, 4, 4.4).isEmpty, "KIT soloed: no DRUM-side LAND"); XCTAssertEqual(run([(d, 8)], soloPart: 0b10).pitches(2, 4, 4.4), [60], "…the kit's swap note alone")
    }

    // §7 test 15 — the bar cells: the predicted notes (`euclideousFillDrumRollBar`, what the six rows draw) equal the engine's for every ORDER,
    // HITS, lit set, side, CURVE and CHANCE — time, pitch, part and velocity; each in its row; the kit's own notes never drawn.
    private func cfg(_ l: EuclidLine) -> EuclideousWalkLaneConfig {
        var buf = [Bool](repeating: false, count: 64); var micro = [Double](repeating: 0, count: 64)
        let n = euclideousBuildHitPatternInto(l, cells: &buf, micro: &micro)
        return EuclideousWalkLaneConfig(buf: Array(buf.prefix(n)), n: n, dir: .fwd, sub: 0.5)
    }
    /// The engine's note-ons of bar `bar` as (sample, cable, note, velocity), against the prediction's; returns the first difference (nil = equal).
    private func cellsDiffer(_ l: EuclidLine, _ e: Rec, bar: Int, grid: [Int]) -> String? {
        let rb = euclideousFillDrumRollBar(cfg: cfg(l), line: l, lane: 0, bar: bar, beatsPerBar: 4, originBeat: 0, velocityGrid: grid, allChain: [])
        let want = rb.notes.filter { !$0.broken }.map { n in [Int64((n.onset * 24_000).rounded()), n.stack ? 2 : 1, Int64(n.pitch), Int64(n.vel)] }.sorted { $0.lexicographicallyPrecedes($1) }
        let got = (e.ons(1, Double(bar) * 4, Double(bar + 1) * 4) + e.ons(2, Double(bar) * 4, Double(bar + 1) * 4)).map { [$0.sample, Int64($0.cable), Int64($0.note), Int64($0.vel)] }.sorted { $0.lexicographicallyPrecedes($1) }
        guard want.count == got.count else { return "bar \(bar): \(got.count) engine notes, \(want.count) predicted — engine \(got.prefix(12)) predicted \(want.prefix(12))" }
        for (w, g) in zip(want, got) where abs(w[0] - g[0]) > 2 || Array(w[1...]) != Array(g[1...]) { return "bar \(bar): engine \(g) predicted \(w)" }
        // every note sits in its own row: LAND 0, slot s 1 + s, the lane's drum 5
        for n in rb.notes {
            let row = n.drumRow ?? -1
            if n.pitch == 36 { guard row == EuclideousFillDrumRow.drum else { return "the drum in row \(row)" } }
            else if n.land { guard row == EuclideousFillDrumRow.land else { return "LAND in row \(row)" } }
            else { guard (1...4).contains(row), Int(l.fillPoolResolved(kit: K)[row - 1]) == n.pitch else { return "pool note \(n.pitch) in row \(row)" } }
        }
        return nil
    }
    func testTheBarCellsPredictTheEngine() {
        let grid = euclideousVelocityGridDefault
        var checked = 0
        for order in EuclideousFillDrumOrder.allCases {
            for hits in [EuclideousFillHits.keep, .all, .flip, .build] {
                for lit: [Bool] in [[true, true, true, true], [false, true, false, true], [false, false, true, false]] {
                    for sides: [EuclideousFillSource] in [[.kit, .kit, .kit, .kit], [.drum, .kit, .drum, .kit], [.drum, .drum, .drum, .drum]] {
                        for (curve, chance) in [(EuclideousFillCurve.steady, UInt8(100)), (.rush, 100), (.steady, 50)] {
                            var l = lane(order: order, hits: hits)
                            l.fillPool = [50, 48, 45, 41]; l.fillPoolLit = lit; l.fillPoolSource = sides; l.fillCurve = curve; l.fillChance = chance
                            l.fillSpeed = curve == .rush ? 3 : 1; l.fillLength = 1; l.fillLand = true; l.fillLandSource = sides[1]   // RUSH ×2 over the bar's last half, LAND after it
                            l.fillSwell = order == .alt ? 2 : 0
                            guard l.fillRuns(isDrum: true) else { continue }
                            let e = run(l, beats: 16)
                            for bar in 0..<4 {
                                if let d = cellsDiffer(l, e, bar: bar, grid: grid) { XCTFail("\(order) \(hits) lit \(lit) sides \(sides) \(curve) chance \(chance) — \(d)"); return }
                                checked += 1
                            }
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 1_500)
    }

    // KIT OFF — with PLAY KIT reading off the cells draw what the engine sends: KIT-side slots as the lane's drum, in DRUM, at the DRUM walk.
    func testTheBarCellsPredictTheKitOffFallback() {
        let grid = [1, 2, 3, 4, 4, 3, 2, 1]
        var checked = 0
        for order in EuclideousFillDrumOrder.allCases {
            for hits in [EuclideousFillHits.all, .flip, .build] {
                for sides: [EuclideousFillSource] in [[.kit, .kit, .kit, .kit], [.drum, .kit, .drum, .kit]] {
                    for off: (inout EuclidLine) -> Void in [{ $0.swapOn = false }, { $0.notesOn = false }] {
                        var l = lane(order: order, hits: hits); off(&l)
                        l.fillPoolSource = sides; l.fillLength = 1; l.fillLand = true; l.fillLandSource = .kit; l.fillRoll = order == .alt ? 2 : 0
                        l.drumVelLevel = 40; l.drumVelAccent = 100; l.drumRiffEvery = .step
                        let e = run([(l, 16)], edit: { $0.velocityLevels = grid.map { UInt8($0) } })
                        XCTAssertTrue(e.pitches(2).isEmpty)
                        for bar in 0..<4 {
                            if let d = cellsDiffer(l, e, bar: bar, grid: grid) { XCTFail("\(order) \(hits) \(sides) — \(d)"); return }
                            checked += 1
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 200)
    }

    // §5 — the cells follow each side's velocity walk, PLAY DRUM / PLAY KIT, MIX VEL and ROLL; the kit's own notes are never drawn.
    func testTheBarCellsFollowWalksPlayStatesAndRoll() {
        // patterned walks on a patterned session grid: DRUM 40…100 every STEP, KIT 20…90 every 1/8 reversed, and a HIT-counted DRUM walk
        let grid = [1, 2, 3, 4, 4, 3, 2, 1]
        func walked(_ every: EuclideousDrumRiffEvery) -> EuclidLine {
            var l = lane(order: .gaps, hits: .all); l.fillPoolSource = [.drum, .kit, .drum, .kit]; l.fillLength = 1; l.fillLand = true
            l.drumVelLevel = 40; l.drumVelAccent = 100; l.drumRiffEvery = every; l.drumVelShift = 2
            l.kitVelLevel = 20; l.kitVelAccent = 90; l.kitRiffEvery = .s8; l.kitRiffDirection = .reverse; l.kitRiffLen = 5
            l.velocityAbsolute = 110; l.notesVelocity = 90
            return l
        }
        for every in [EuclideousDrumRiffEvery.step, .s16, .bar, .hit] {
            let l = walked(every)
            let e = run([(l, 16)], edit: { $0.velocityLevels = grid.map { UInt8($0) } })
            XCTAssertGreaterThan(Set((e.ons(1) + e.ons(2)).map { $0.vel }).count, 3, "\(every): the walks really move")
            for bar in 0..<4 { if let d = cellsDiffer(l, e, bar: bar, grid: grid) { XCTFail("\(every) — \(d)"); return } }
        }
        // a switched-off side isn't drawn, as the engine doesn't send it
        for change: (inout EuclidLine) -> Void in [{ $0.notesOn = false }, { $0.swapOn = false }, { $0.riffOn = false }] {
            var l = walked(.step); change(&l)
            let e = run([(l, 16)], edit: { $0.velocityLevels = grid.map { UInt8($0) } })
            for bar in 0..<4 { if let d = cellsDiffer(l, e, bar: bar, grid: grid) { XCTFail(d); return } }
        }
        // ROLL: the slot's strikes are drawn (the same count as the engine's)
        var r = lane(order: .run); r.fillRoll = 3
        let er = run(r, beats: 4)
        let rb = euclideousFillDrumRollBar(cfg: cfg(r), line: r, lane: 0, bar: 0, beatsPerBar: 4, originBeat: 0, velocityGrid: euclideousVelocityGridDefault)
        XCTAssertEqual(rb.notes.count, er.ons(2, 0, 4).count, "ROLL's strikes"); XCTAssertGreaterThan(rb.notes.count, 8)
        XCTAssertEqual(rb.notes.map { $0.pitch }.sorted(), er.pitches(2, 0, 4).sorted())
        // the kit's own second drum is never drawn — outside a region only the lane's drum, in DRUM
        var k = lane(armed: [false, true] + [Bool](repeating: false, count: 6)); k.drumPoolLit = [true, true, false, false, false, false, false, false]; k.swapMode = .layer; k.swapHits = 1; k.swapOf = 1
        let plain = euclideousFillDrumRollBar(cfg: cfg(k), line: k, lane: 0, bar: 0, beatsPerBar: 4, originBeat: 0, velocityGrid: euclideousVelocityGridDefault)
        XCTAssertEqual(plain.notes.map { $0.pitch }, [36, 36, 36]); XCTAssertTrue(plain.notes.allSatisfy { $0.drumRow == EuclideousFillDrumRow.drum && !$0.fill })
        XCTAssertFalse(run(k, beats: 4).pitches(2, 0, 4).isEmpty, "(the kit really plays there)")
        // a CHANCE-skipped bar: flagged, its would-be region framed, the notes as no fill
        var c = lane(); c.fillChance = 50
        let skippedBar = (0..<16).first { !euclideousFillChancePlays(lane: 0, bar: $0, chance: 50) }!
        let sk = euclideousFillDrumRollBar(cfg: cfg(c), line: c, lane: 0, bar: skippedBar, beatsPerBar: 4, originBeat: 0)
        XCTAssertTrue(sk.skipped); XCTAssertEqual(sk.regionHi - sk.regionLo, 4); XCTAssertEqual(sk.notes.map { $0.pitch }, [36, 36, 36])
        // BREAK: the hatched quarter, and nothing drawn in it
        var b = lane(); b.fillBreak = true
        let br = euclideousFillDrumRollBar(cfg: cfg(b), line: b, lane: 0, bar: 0, beatsPerBar: 4, originBeat: 0)
        XCTAssertEqual(br.breakLo, 3); XCTAssertEqual(br.breakHi, 4); XCTAssertEqual(br.notes.count, 6); XCTAssertTrue(br.notes.allSatisfy { $0.onset < 3 })
    }

    // §2.8 — BREAK, CHANCE and ROLL are the fill's own, as built; with the transport stopped nothing sounds.
    func testBreakChanceRollAndStopped() {
        var b = lane(order: .run); b.fillBreak = true
        XCTAssertEqual(run(b).pitches(2, 0, 4), [50, 50, 48, 48, 45, 45], "BREAK drops the last quarter; RUN still counts every slot")
        var r = lane(order: .stutter); r.fillRoll = 4
        XCTAssertGreaterThan(run(r).pitches(2, 0, 4).count, 8, "ROLL adds strikes"); XCTAssertTrue(run(r).pitches(2, 0, 4).allSatisfy { $0 == 50 })
        var c = lane(order: .run); c.fillChance = 50
        let e = run(c, beats: 32)
        for bar in 0..<8 {
            let plays = euclideousFillChancePlays(lane: 0, bar: bar, chance: 50)
            XCTAssertEqual(e.pitches(2, Double(bar) * 4, Double(bar + 1) * 4).isEmpty, !plays, "bar \(bar)")
            if !plays { XCTAssertEqual(e.pitches(1, Double(bar) * 4, Double(bar + 1) * 4), [36, 36, 36], "a skipped bar is the lane as written") }
        }
        // stopped: nothing
        let router = Router(); var diag = KernelDiag(); let rec = Rec()
        let box = SnapshotBuilder.build(from: state(lane()))
        for i in 0..<64 { router.process(box: box, pool: NotePool(), playing: false, beatPos: 0, tempo: 120, sampleRate: 48_000, timestampSample: Double(i) * 512, frameCount: 512, out: rec, diag: &diag) }
        XCTAssertTrue(rec.ev.isEmpty)
    }
}
