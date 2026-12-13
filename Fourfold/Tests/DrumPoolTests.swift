import XCTest
import Foundation

/// DRUM POOL ferry (2026-12-05) §8 — the pure pool defaults + the ORDER-over-lit-ranks note pick.
final class DrumPoolTests: XCTestCase {

    // Default pool (Paul 2026-12-06): the session TEMPLATE's own 8 ranks sorted ascending — a real device voice in every slot,
    // lowest→highest (no empty / off-template higher voices), the SAME palette for every lane. nil ⇒ GM.
    func testDefaults() {
        let gm: [UInt8] = [36, 37, 38, 39, 42, 44, 46, 49]   // gmRanks sorted
        let tr909: [UInt8] = [36, 37, 38, 39, 42, 43, 46, 49]   // KIT LIST ONE ROW (2026-12-12): a device's own 8 ranks ascending, CRASH 49 included (2026-12-07 loaded its eight lowest notes, with 47)
        for lane in 0..<4 {
            XCTAssertEqual(euclideousDrumPoolDefault(lane: lane, template: nil), gm, "nil ⇒ GM, ascending")
            XCTAssertEqual(euclideousDrumPoolDefault(lane: lane, template: "all"), gm, "ALL NOTES ⇒ GM kit")
            XCTAssertEqual(euclideousDrumPoolDefault(lane: lane, template: "gm"), gm)
            XCTAssertEqual(euclideousDrumPoolDefault(lane: lane, template: "tr909"), tr909, "a device loads its own eight ranks")
            XCTAssertEqual(euclideousDrumPoolDefault(lane: lane, template: "tr909").sorted(), tr909, "ascending")
            // every slot is a real template voice (nothing off-template / empty)
            let set = Set(euclideousKitTemplate(id: "tr909").keys.map { $0.note })
            XCTAssertTrue(euclideousDrumPoolDefault(lane: lane, template: "tr909").allSatisfy { set.contains($0) })
        }
        // the lit rank per lane = the slot nearest the historical default second drum (35/37/46/38 = kick/rim/open-hat/snare)
        for (lane, idx) in [(0, 0), (1, 1), (2, 6), (3, 2)] {   // GM pool: 36→0, 37→1, 46→6, 38→2
            let lit = euclideousDrumPoolLitDefault(lane: lane, template: "gm")
            XCTAssertEqual(lit.filter { $0 }.count, 1, "exactly one lit rank")
            XCTAssertEqual(lit.firstIndex(of: true), idx, "lane \(lane) lights the nearest-to-old-second-drum slot")
        }
        // resolvers + round-trip
        let l = EuclidLine()
        XCTAssertEqual(l.drumPoolResolved(lane: 2, template: "tr909"), tr909)
        XCTAssertEqual(l.drumPoolLitResolved(lane: 2, template: "gm"), euclideousDrumPoolLitDefault(lane: 2, template: "gm"))
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(EuclidLine()))
        XCTAssertNil(back.drumPool); XCTAssertEqual(back.drumPoolResolved(lane: 0, template: "gm"), gm)
    }

    // 2026-12-06 — an explicitly-cleared pool (all-false) is a legitimate EMPTY state the resolver PRESERVES (so the STACK grid
    // can show zero lit); only a nil (never-set) pool falls back to the default single lit rank.
    func testEmptyLitPoolResolvesToEmpty() {
        var cleared = EuclidLine(); cleared.drumPoolLit = [Bool](repeating: false, count: 8)
        XCTAssertEqual(cleared.drumPoolLitResolved(lane: 0, template: "gm"), [Bool](repeating: false, count: 8), "an explicit all-false persists (empty pool)")
        var fresh = EuclidLine(); fresh.drumPoolLit = nil
        XCTAssertTrue(fresh.drumPoolLitResolved(lane: 0, template: "gm").contains(true), "nil still defaults to a single lit rank")
        // a cleared pool survives a round-trip as all-false (not re-filled to the default on decode)
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(cleared))
        XCTAssertEqual(back.drumPoolLitResolved(lane: 0, template: "gm"), [Bool](repeating: false, count: 8), "the empty pool round-trips")
    }

    // §8.3 one voice + §2.3: with one lit rank, every note is that rank's pool note, at any s.
    func testOneLitRankIsConstant() {
        let pool: [UInt8] = [36, 41, 43, 45, 47, 48, 50, 49]
        var lit = [Bool](repeating: false, count: 8); lit[2] = true   // only rank 3
        for s in Int64(0)..<10 {
            XCTAssertEqual(euclideousDrumStackNote(lit: lit, pool: pool, orderChain: nil, shiftStart: 0, driftOn: false, driftStep: 1, lane: 0, step: s), 43)
        }
    }

    // §8.2 ORDER UP over lit ranks 2 & 4 alternates across steps (one voice each).
    func testOrderUpAlternates() {
        let pool: [UInt8] = [35, 41, 43, 45, 47, 48, 50, 49]   // rank 2 = 41, rank 4 = 45
        var lit = [Bool](repeating: false, count: 8); lit[1] = true; lit[3] = true   // ranks 2 & 4
        let up: [EuclideousOrderChip] = [EuclideousOrderChip(value: .up, hits: 4)]
        let got = (Int64(0)..<4).map { euclideousDrumStackNote(lit: lit, pool: pool, orderChain: up, shiftStart: 0, driftOn: false, driftStep: 1, lane: 0, step: $0) }
        XCTAssertEqual(got, [41, 45, 41, 45], "UP walks the two lit ranks, one per step, repeating")
    }

    // AMD 1 §1.2 — a DRUM cell's sounding look: ONLY a second-drum note on the cell's pool pitch; main-drum notes never mark it.
    func testDrumSoundingFromSecondDrumPitchOnly() {
        let pitch = 56   // the lit pool rank's note (e.g. rank 7)
        // a SECOND-DRUM note at that pitch ⇒ the cell sounds (whatever the feed's `rank`, which carries the rung, not the pool rank)
        let second = NoteRollNote(onBeat: 0, endBeat: 2, pitch: UInt8(pitch), velocity: 100, outs: 1, rank: 4, secondDrum: true)
        XCTAssertTrue(euclideousStackSounding(notesPart: [second], rank: 7, nowBeat: 1, drumSecondPitch: pitch).sounding)
        // a MAIN-drum note (secondDrum false) at the same pitch + the matching rung ⇒ NEVER marks a drum cell
        let main = NoteRollNote(onBeat: 0, endBeat: 2, pitch: UInt8(pitch), velocity: 100, outs: 1, rank: 4, secondDrum: false)
        XCTAssertFalse(euclideousStackSounding(notesPart: [main], rank: 7, nowBeat: 1, drumSecondPitch: pitch).sounding)
        // a second-drum note of a DIFFERENT pitch doesn't light this cell
        let other = NoteRollNote(onBeat: 0, endBeat: 2, pitch: 41, velocity: 100, outs: 1, rank: 4, secondDrum: true)
        XCTAssertFalse(euclideousStackSounding(notesPart: [other], rank: 7, nowBeat: 1, drumSecondPitch: pitch).sounding)
        // no second-drum notes at all (a lane with no second drum) ⇒ never sounding
        XCTAssertFalse(euclideousStackSounding(notesPart: [], rank: 2, nowBeat: 1, drumSecondPitch: 46).sounding)
    }

    // AMD 1 §2 — the OUT row fits the card at both references (card inner = laneBox − 20): 360.67 (L) / 367 (P). No clip.
    func testOutRowFits() {
        for w in [CGFloat(360.67), 367] {
            let L = euclideousDrumOutRowLayout(fullWidth: w)
            let groupW = { (labelW: CGFloat) in labelW + L.labelGap + 4 * L.token + 3 * L.tokenGap }
            let total = groupW(L.drumLabelW) + groupW(L.stackLabelW)
            XCTAssertLessThanOrEqual(total, w + 0.01, "both OUT groups fit the card width \(w) (token \(L.token))")
            XCTAssertGreaterThan(L.token, 16, "tokens stay usable")
            XCTAssertLessThanOrEqual(L.disc, L.token, "the disc art fits inside its token")
        }
        // a wide card reaches the 40 target
        XCTAssertEqual(euclideousDrumOutRowLayout(fullWidth: 600).token, 40, accuracy: 0.01)
    }

    // VELOCITY-ONLY riff (Paul 2026-12-05): the rung scales the base VEL, 8 even levels, rung 8 = full, clamped 1…127.
    func testDrumRiffVelocityIsEightEvenLevels() {
        XCTAssertEqual(euclideousDrumRiffVelocity(rung: 8, vel: 127), 127, "rung 8 = the full base")
        XCTAssertEqual(euclideousDrumRiffVelocity(rung: 4, vel: 127), 64, "rung 4 ≈ half (127·4/8 = 63.5 → 64)")
        XCTAssertEqual(euclideousDrumRiffVelocity(rung: 1, vel: 127), 16, "rung 1 = 1/8 (127/8 = 15.875 → 16)")
        XCTAssertEqual(euclideousDrumRiffVelocity(rung: 8, vel: 100), 100)
        XCTAssertEqual(euclideousDrumRiffVelocity(rung: 1, vel: 8), 1, "never below 1")
        // monotonic non-decreasing in the rung
        var prev = 0
        for r in 1...8 { let v = euclideousDrumRiffVelocity(rung: r, vel: 110); XCTAssertGreaterThanOrEqual(v, prev); prev = v }
        // clamps the rung + the base
        XCTAssertEqual(euclideousDrumRiffVelocity(rung: 20, vel: 999), 127)
        XCTAssertEqual(euclideousDrumRiffVelocity(rung: 0, vel: 127), 16, "rung 0 clamps to 1")
    }

    // DRUM lanes default to MAX velocity (Paul 2026-12-05): drumVelResolved = 127 when unset; melodic stays 100.
    func testDrumVelDefaultsMax() {
        let l = EuclidLine()
        XCTAssertEqual(l.drumVelResolved, 127)
        XCTAssertEqual(l.velocityAbsoluteResolved, 127, "MIX VEL default 127 on melodic too (Paul 2026-12-10)")
        var set = EuclidLine(); set.velocityAbsolute = 90
        XCTAssertEqual(set.drumVelResolved, 90, "a user-set VEL is respected")
    }

    // safety: nothing lit (shouldn't happen — §1.1 guarantees ≥1) falls back to the pool's first note.
    func testNoLitFallback() {
        let pool: [UInt8] = [36, 41, 43, 45, 47, 48, 50, 49]
        XCTAssertEqual(euclideousDrumStackNote(lit: [Bool](repeating: false, count: 8), pool: pool, orderChain: nil, shiftStart: 0, driftOn: false, driftStep: 1, lane: 0, step: 0), 36)
    }
}
