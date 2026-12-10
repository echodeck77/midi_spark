import XCTest
import Foundation

/// DRUM HOLD AND KIT TRIM ferry (2026-12-10) §5 tests 1–4 — the per-kit-drum velocity trims: defaults, the pure kit velocity,
/// ownership (trims ride with the kit through following, LANE n links and template loads) and their place in the velocity chain.
final class KitTrimTests: XCTestCase {

    private func drumLines(_ n: Int = 4) -> [EuclidLine] {
        (0..<n).map { _ in var l = EuclidLine(); l.laneMode = .drum; return l }
    }

    // 1. Defaults: kitTrim all 0; old sessions (no key) decode to 0; nil and a wrong length resolve to 0; a stored trim round-trips.
    func testDefaults() throws {
        let l = EuclidLine()
        XCTAssertNil(l.kitTrim)
        XCTAssertEqual(l.kitTrimResolved, [0, 0, 0, 0, 0, 0, 0, 0])
        var bad = EuclidLine(); bad.kitTrim = [5, 5]
        XCTAssertEqual(bad.kitTrimResolved, [0, 0, 0, 0, 0, 0, 0, 0])
        var wild = EuclidLine(); wild.kitTrim = [100, -100, 3, -2, 0, 40, -40, 1]
        XCTAssertEqual(wild.kitTrimResolved, [40, -40, 3, -2, 0, 40, -40, 1])
        // An old session: encode a lane, strip the key, decode.
        var doc = PluginState.makeInit(); doc.euclideousLines = drumLines()
        let data = try JSONEncoder().encode(doc)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("kitTrim"))
        let back = try XCTUnwrap(try JSONDecoder().decode(PluginState.self, from: data).euclideousLines)
        XCTAssertTrue(back.allSatisfy { $0.kitTrim == nil && $0.kitTrimResolved == [0, 0, 0, 0, 0, 0, 0, 0] })
        var L = drumLines(); L[2].kitTrim = [1, -2, 3, -4, 5, -6, 7, -8]
        doc.euclideousLines = L
        let rt = try XCTUnwrap(try JSONDecoder().decode(PluginState.self, from: try JSONEncoder().encode(doc)).euclideousLines)
        XCTAssertEqual(rt[2].kitTrimResolved, [1, -2, 3, -4, 5, -6, 7, -8])
        XCTAssertNil(euclideousKitTrimStored([0, 0, 0, 0, 0, 0, 0, 0]), "all-0 stores nil (§1.2)")
    }

    // 2. Kit velocity (§2.1). The spec's "rank 8" is the top of the riff's scale; since VELOCITY TAB V2 the scale is 4 levels, so the
    // top column is level 4 (reported as a spec/code difference).
    func testKitVelocity() {
        let top = euclideousDrumVelocity(rank: 4, level: 60, accent: 100, flip: false)
        XCTAssertEqual(top, 100)
        XCTAssertEqual(euclideousKitTrimmedVelocity(top, trim: 10), 110)
        XCTAssertEqual(euclideousKitTrimmedVelocity(top, trim: 40), 127)
        let low = euclideousDrumVelocity(rank: 1, level: 1, accent: 100, flip: false)
        XCTAssertEqual(low, 1)
        XCTAssertEqual(euclideousKitTrimmedVelocity(low, trim: -40), 1)
        for r in 0...4 { for flip in [false, true] {
            let v = euclideousDrumVelocity(rank: r, level: 60, accent: 100, flip: flip)
            XCTAssertEqual(euclideousKitTrimmedVelocity(v, trim: 0), v, "trim 0 is DRUM VELOCITY TAB 2.2 exactly")
        } }
    }

    // 3. Ownership (§1.3).
    func testOwnership() {
        var L = drumLines()
        // Lane 1 becomes the leader with its own trims; lanes 2–4 follow it, live.
        L = euclideousDrumEditKitTrim(L, lane: 0, slot: 4, trim: 12)
        XCTAssertEqual(euclideousDrumLeader(L), 0)
        for i in 1..<4 { XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: i)[4], 12, "a follower reads the leader's trims") }
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 0), "ALL NOTES", "a trim edit never shows CUSTOM")
        L = euclideousDrumEditKitTrim(L, lane: 0, slot: 4, trim: 20)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 2)[4], 20, "live")

        // Editing a trim on a follower copies the kit (notes AND trims), sets it up and stops it following — not CUSTOM.
        let kitBefore = euclideousDrumEffectiveKit(L, lane: 2)
        L = euclideousDrumEditKitTrim(L, lane: 2, slot: 0, trim: -7)
        XCTAssertNil(euclideousDrumKitSourceLane(L, lane: 2))
        XCTAssertEqual(L[2].drumKitTouched, true)
        XCTAssertEqual(euclideousDrumEffectiveKit(L, lane: 2), kitBefore)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 2), [-7, 0, 0, 0, 20, 0, 0, 0])
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 2), "ALL NOTES")
        L = euclideousDrumEditKitTrim(L, lane: 0, slot: 4, trim: 0)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 2)[4], 20, "no longer follows")

        // LANE n: lane 4 links to lane 3 and reads its trims live; a trim edit there copies and unlinks, keeping the template's name.
        L = euclideousDrumChooseKitLink(L, lane: 3, to: 2)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 3), [-7, 0, 0, 0, 20, 0, 0, 0])
        L = euclideousDrumEditKitTrim(L, lane: 2, slot: 1, trim: 9)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 3)[1], 9)
        L = euclideousDrumEditKitTrim(L, lane: 3, slot: 7, trim: 40)
        XCTAssertNil(L[3].drumKitLink)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 3), [-7, 9, 0, 0, 20, 0, 0, 40])
        XCTAssertNotEqual(euclideousDrumKitLabel(L, lane: 3), "CUSTOM")

        // A note edit still reads CUSTOM, and keeps the trims.
        L = euclideousDrumEditKitNote(L, lane: 3, slot: 0, note: 50)
        XCTAssertEqual(euclideousDrumKitLabel(L, lane: 3), "CUSTOM")
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 3), [-7, 9, 0, 0, 20, 0, 0, 40])

        // Choosing a template in KIT resets the eight trims to 0, in the load's own edit.
        L = euclideousDrumChooseKitTemplate(L, lane: 3, id: "gm")
        XCTAssertNil(L[3].kitTrim)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 3), [0, 0, 0, 0, 0, 0, 0, 0])

        // Clamped to ±40.
        L = euclideousDrumEditKitTrim(L, lane: 3, slot: 2, trim: 99)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 3)[2], 40)
        L = euclideousDrumEditKitTrim(L, lane: 3, slot: 2, trim: -99)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(L, lane: 3)[2], -40)

        // A link broken by lane n going MELODIC keeps the last-read trims as the lane's own (DRUM KIT 2.6).
        var M = drumLines()
        M = euclideousDrumEditKitTrim(M, lane: 1, slot: 3, trim: 15)
        M = euclideousDrumChooseKitLink(M, lane: 2, to: 1)
        var N = M; N[1].laneMode = .melodic
        N = euclideousDrumLinksSettled(old: M, new: N)
        XCTAssertNil(N[2].drumKitLink)
        XCTAssertEqual(euclideousDrumEffectiveKitTrim(N, lane: 2)[3], 15)
    }

    // 4. Chain (pure half; the engine half is DrumHoldEngineTests): MIX VEL scales the trimmed value, the KIT SOURCE stage (the only
    // "0%" rule) still silences after it, and the main drum's DRUM-walk value is never trimmed.
    func testChain() {
        let v = euclideousDrumVelocity(rank: 4, level: 60, accent: 100, flip: false)
        let trimmed = euclideousKitTrimmedVelocity(v, trim: 20)           // 120
        XCTAssertEqual(euclideousDrumMixScaled(trimmed, mix: 127), 120)
        XCTAssertEqual(euclideousDrumMixScaled(trimmed, mix: 64), euclideousDrumMixScaled(120, mix: 64))
        XCTAssertNil(euclideousKitScaledVelocity(base: trimmed, kitVel: 0), "0% still silences after the trim")
        // The ranked pick names the slot it read, and the plain pick is the same note.
        let pool: [UInt8] = [36, 37, 38, 39, 42, 44, 46, 49]
        let lit = [false, false, true, false, false, false, false, false]
        let r = euclideousDrumStackNoteRanked(lit: lit, pool: pool, orderChain: nil, shiftStart: 0, driftOn: false, driftStep: 0, lane: 0, step: 0)
        XCTAssertEqual(r.slot, 2)
        XCTAssertEqual(r.note, 38)
        XCTAssertEqual(euclideousDrumStackNote(lit: lit, pool: pool, orderChain: nil, shiftStart: 0, driftOn: false, driftStep: 0, lane: 0, step: 0), 38)
    }
}
