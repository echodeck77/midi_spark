import XCTest
import Foundation

/// DRUM POOL ferry (2026-12-05) §8 — the pure pool defaults + the ORDER-over-lit-ranks note pick.
final class DrumPoolTests: XCTestCase {

    // §8.1 defaults: 1.2's pools + lit ranks; old sessions decode to them; the lit rank is the old second-drum default.
    func testDefaults() {
        XCTAssertEqual(euclideousDrumPoolDefault(lane: 0), [35, 41, 43, 45, 47, 48, 50, 49])
        XCTAssertEqual(euclideousDrumPoolDefault(lane: 1), [37, 75, 76, 40, 39, 54, 56, 55])
        XCTAssertEqual(euclideousDrumPoolDefault(lane: 2), [44, 46, 51, 59, 53, 55, 49, 57])
        XCTAssertEqual(euclideousDrumPoolDefault(lane: 3), [38, 70, 69, 54, 60, 61, 63, 64])
        // the single lit rank per lane is today's default second drum (35/37/46/38)
        let oldSwap: [UInt8] = [35, 37, 46, 38]
        for lane in 0..<4 {
            let lit = euclideousDrumPoolLitDefault(lane: lane)
            XCTAssertEqual(lit.filter { $0 }.count, 1, "exactly one lit rank by default")
            let idx = lit.firstIndex(of: true)!
            XCTAssertEqual(euclideousDrumPoolDefault(lane: lane)[idx], oldSwap[lane], "the lit rank is the old second drum")
        }
        // resolvers + round-trip
        let l = EuclidLine()
        XCTAssertEqual(l.drumPoolResolved(lane: 2), euclideousDrumPoolDefault(lane: 2))
        XCTAssertEqual(l.drumPoolLitResolved(lane: 2), euclideousDrumPoolLitDefault(lane: 2))
        let back = try! JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(EuclidLine()))
        XCTAssertNil(back.drumPool); XCTAssertEqual(back.drumPoolResolved(lane: 0), euclideousDrumPoolDefault(lane: 0))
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

    // safety: nothing lit (shouldn't happen — §1.1 guarantees ≥1) falls back to the pool's first note.
    func testNoLitFallback() {
        let pool: [UInt8] = [36, 41, 43, 45, 47, 48, 50, 49]
        XCTAssertEqual(euclideousDrumStackNote(lit: [Bool](repeating: false, count: 8), pool: pool, orderChain: nil, shiftStart: 0, driftOn: false, driftStep: 1, lane: 0, step: 0), 36)
    }
}
