//  DrumGridTests.swift — DRUM GRID ferry (2026-11-30): the model (§1) + the pure axis/parameter/variation/label/layout
//  functions (§3, §6). The ENGINE behaviour (INTENSITY/RATE/REPEAT/FEEL/VARIATION/TONE through the Router) is slice 3.

import XCTest

final class DrumGridTests: XCTestCase {

    // AMD 2 §11.1 — defaults: each lane X RATE, Y INTENSITY, chance 100/100, lock at neutral; LINK/LATCH/LOCK off; old sessions decode to them. (TONE + the page-level axes are gone.)
    func testDefaults() throws {
        let p = PluginState(machines: [], scenes: [])
        XCTAssertFalse(p.drumPadLinkResolved)
        XCTAssertFalse(p.drumPadLatchResolved)
        XCTAssertFalse(p.drumPadLockResolved)
        let l = EuclidLine(noteSel: .all)
        XCTAssertEqual(l.drumPadXParamResolved, .rate)
        XCTAssertEqual(l.drumPadYParamResolved, .intensity)
        XCTAssertEqual(l.drumChanceResolved, 100)
        XCTAssertEqual(l.secondChanceResolved, 100)
        XCTAssertNil(l.drumPadXValue); XCTAssertNil(l.drumPadYValue)
        XCTAssertEqual(l.drumPadXLockResolved, euclideousDrumPadNeutralStep(.rate))        // §1.4 lock at the param's neutral
        XCTAssertEqual(l.drumPadYLockResolved, euclideousDrumPadNeutralStep(.intensity))
        // a stored session round-trips the page LOCK/LATCH and each lane's axes, lock values and chances
        var q = PluginState(machines: [], scenes: [])
        q.drumPadLatch = true; q.drumPadLock = true   // (§1.5 only enforced at load via normalizeDrumLockAtLoad, not on raw decode)
        let backP = try JSONDecoder().decode(PluginState.self, from: try JSONEncoder().encode(q))
        XCTAssertTrue(backP.drumPadLatchResolved); XCTAssertTrue(backP.drumPadLockResolved)
        var m = EuclidLine(noteSel: .all)
        m.drumPadXParam = .feel; m.drumPadYParam = .variation; m.drumPadXValue = 3; m.drumPadYValue = 2
        m.drumPadXLock = 5; m.drumPadYLock = 1; m.drumChance = 60; m.secondChance = 25
        let backL = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(m))
        XCTAssertEqual(backL.drumPadXParamResolved, .feel); XCTAssertEqual(backL.drumPadYParamResolved, .variation)
        XCTAssertEqual(backL.drumPadXValue, 3); XCTAssertEqual(backL.drumPadYValue, 2)
        XCTAssertEqual(backL.drumPadXLock, 5); XCTAssertEqual(backL.drumPadYLock, 1)
        XCTAssertEqual(backL.drumChanceResolved, 60); XCTAssertEqual(backL.secondChanceResolved, 25)
    }

    // AMD 2 §1.5 — a session saved with BOTH LATCH and LOCK on keeps LATCH and turns LOCK off at load (idempotent).
    func testLatchLockExclusiveAtLoad() {
        var d = PluginState(machines: [], scenes: []); d.drumPadLatch = true; d.drumPadLock = true
        d.normalizeDrumLockAtLoad()
        XCTAssertTrue(d.drumPadLatchResolved); XCTAssertFalse(d.drumPadLockResolved)
        var again = d; again.normalizeDrumLockAtLoad(); XCTAssertFalse(again.drumPadLockResolved)   // idempotent
    }

    // AMD 2 §3 — the picker: X offers RATE·REPEAT·FEEL, Y offers INTENSITY·VARIATION; the 2-column layout fits inside the pad; choosing a parameter resets that axis's value AND lock to the new param's neutral.
    func testPicker() {
        XCTAssertEqual(euclideousDrumPickerChoices(isY: false), ["RATE", "REPEAT", "FEEL"])
        XCTAssertEqual(euclideousDrumPickerChoices(isY: true), ["INTENSITY", "VARIATION"])
        // layout: axis letter top-left; 3 X choices lay out 2 + 1 in a 2-col grid, all inside the pad
        let L = euclideousDrumPickerLayout(pad: CGSize(width: 180, height: 140), count: 3)
        XCTAssertEqual(L.buttons.count, 3)
        XCTAssertEqual(L.letter.minX, 6, accuracy: 0.01); XCTAssertEqual(L.letter.minY, 6, accuracy: 0.01)
        XCTAssertEqual(L.buttons[0].minY, L.buttons[1].minY, accuracy: 0.01)   // row 0: choices 0 & 1 side by side
        XCTAssertGreaterThan(L.buttons[2].minY, L.buttons[0].minY)             // choice 2 on row 1
        XCTAssertEqual(L.buttons[0].height, 26, accuracy: 0.01)
        for r in L.buttons { XCTAssertGreaterThanOrEqual(r.minX, 6 - 0.01); XCTAssertLessThanOrEqual(r.maxX, 180 - 6 + 0.01); XCTAssertLessThanOrEqual(r.maxY, 140 - 6 + 0.01) }
        // §3.3 choosing a NON-default param, then its value/lock nil, resolves to the NEW param's neutral — not the old
        var l = EuclidLine(noteSel: .all); l.drumPadXValue = 4; l.drumPadXLock = 4   // was ×4 on RATE
        l.drumPadXParam = .feel; l.drumPadXValue = nil; l.drumPadXLock = nil          // picked FEEL (the page nils value + lock)
        XCTAssertEqual(l.drumPadXStepResolved, euclideousDrumPadNeutralStep(.feel))
        XCTAssertEqual(l.drumPadXLockResolved, euclideousDrumPadNeutralStep(.feel))
    }

    // AMD 2 §4/§10.2 — LINK moves every lane by the same FRACTIONAL delta, each snapping to its OWN param; a half-width drag of a RATE lane from step 0 lands its mid-step AND a FEEL lane (7 steps) at ITS mid-step; parameters are not linked.
    func testLinkedValues() {
        // lane 0 RATE@0, lane 1 FEEL@0, lane 2 REPEAT@0, lane 3 INTENSITY@0 (all at the bottom/left ⇒ fraction 0)
        let base: [(x: Int, y: Int)] = [(0, 0), (0, 0), (0, 0), (0, 0)]
        let params: [(x: DrumPadParam, y: DrumPadParam)] = [(.rate, .intensity), (.feel, .variation), (.repeatDiv, .intensity), (.rate, .intensity)]
        // drag lane 0 to fracX 0.5 (half its width), fracY 0.5 ⇒ every lane's X/Y moves +0.5 of ITS own axis, snapped
        let r = euclideousDrumLinkedValues(baseline: base, params: params, touched: 0, newFracX: 0.5, newFracY: 0.5)
        XCTAssertEqual(r[0].x, euclideousDrumPadSnapToStep(fraction: 0.5, param: .rate))   // RATE 5 steps → 2 (×1)
        XCTAssertEqual(r[1].x, euclideousDrumPadSnapToStep(fraction: 0.5, param: .feel))   // FEEL 7 steps → 3 (0), each by half ITS width
        XCTAssertEqual(r[2].x, euclideousDrumPadSnapToStep(fraction: 0.5, param: .repeatDiv))
        XCTAssertEqual(r[1].y, euclideousDrumPadSnapToStep(fraction: 0.5, param: .variation))   // the Y delta uses each lane's own Y param
        // the touched lane lands exactly where a direct snap would (delta from its own baseline)
        XCTAssertEqual(r[0].x, euclideousDrumPadSnapToStep(fraction: 0.5, param: .rate))
        // params are untouched (LINK moves pucks, not parameter choices) — the function returns only step values
        XCTAssertEqual(r.count, 4)
    }

    // AMD 2 §5.4/§10.3 — release: LATCH on ⇒ stay (no write); LOCK on ⇒ return to the lock values; neither ⇒ to neutral (nil).
    func testReleaseValues() {
        XCTAssertNil(euclideousDrumReleaseValues(latch: true, lock: false, lockX: 1, lockY: 2))                     // LATCH ⇒ stay
        let locked = euclideousDrumReleaseValues(latch: false, lock: true, lockX: 4, lockY: 5)
        XCTAssertEqual(locked?.x, 4); XCTAssertEqual(locked?.y, 5)                                                  // LOCK ⇒ lock values
        let neutral = euclideousDrumReleaseValues(latch: false, lock: false, lockX: 4, lockY: 5)
        XCTAssertNotNil(neutral); XCTAssertNil(neutral?.x); XCTAssertNil(neutral?.y)                                // neither ⇒ to neutral (nil)
    }

    // AMD 2 §7.2/§10.4 — the per-drum CHANCE roll: 100 always passes, 0 never; 50 ≈ 48–52 % over 10 000; replay-exact; a NEW salt distinct from every existing one; the FIRED/DROPPED event targets grid 2 (role, lane).
    func testDrumChanceRoll() {
        for s in 0..<200 { XCTAssertTrue(euclideousDrumNotePasses(lane: 0, step: Int64(s), role: 0, chance: 100)) }
        for s in 0..<200 { XCTAssertFalse(euclideousDrumNotePasses(lane: 0, step: Int64(s), role: 1, chance: 0)) }
        var pass = 0
        for s in 0..<10_000 where euclideousDrumNotePasses(lane: 1, step: Int64(s), role: 0, chance: 50) { pass += 1 }
        XCTAssertEqual(Double(pass) / 100.0, 50.0, accuracy: 2.5, "≈ 50 % pass at chance 50 (got \(Double(pass)/100.0) %)")
        // main (role 0) and second (role 1) roll INDEPENDENTLY (differ on some steps)
        var diffs = 0
        for s in 0..<500 where euclideousDrumNotePasses(lane: 2, step: Int64(s), role: 0, chance: 50) != euclideousDrumNotePasses(lane: 2, step: Int64(s), role: 1, chance: 50) { diffs += 1 }
        XCTAssertGreaterThan(diffs, 0, "the two drums' rolls are independent (role is in the key)")
        // the salt collides with none in use
        XCTAssertFalse([euclideousRiffGridChanceSalt, euclideousStackGridChanceSalt, euclideousDrumVariationSalt].contains(euclideousDrumChanceSalt))   // (euclideousNotesChanceSalt is private; it is 0x4E4F_5445_5343_4841, ≠ DRUMCHNC)
        // under 100 ⇒ a grid-2 event (role = axis, lane = index); 100 ⇒ no event
        XCTAssertEqual(euclideousDrumChanceRoll(lane: 3, step: 7, role: 1, onBeat: 1, chance: 60).event?.grid, 2)
        XCTAssertEqual(euclideousDrumChanceRoll(lane: 3, step: 7, role: 1, onBeat: 1, chance: 60).event?.axis, 1)
        XCTAssertEqual(euclideousDrumChanceRoll(lane: 3, step: 7, role: 1, onBeat: 1, chance: 60).event?.index, 3)
        XCTAssertNil(euclideousDrumChanceRoll(lane: 3, step: 7, role: 1, onBeat: 1, chance: 100).event)
    }

    // §6 — step counts + the X/Y → param mapping.
    func testStepCountsAndMapping() {
        XCTAssertEqual(euclideousDrumPadStepCount(.rate), 5)
        XCTAssertEqual(euclideousDrumPadStepCount(.repeatDiv), 4)
        XCTAssertEqual(euclideousDrumPadStepCount(.feel), 7)
        XCTAssertEqual(euclideousDrumPadStepCount(.intensity), 7)
        XCTAssertEqual(euclideousDrumPadStepCount(.variation), 7)
        XCTAssertEqual(DrumPadX.rate.param, .rate)
        XCTAssertEqual(DrumPadX.repeatDiv.param, .repeatDiv)
        XCTAssertEqual(DrumPadX.feel.param, .feel)
        XCTAssertEqual(DrumPadY.intensity.param, .intensity)
        XCTAssertEqual(DrumPadY.variation.param, .variation)
    }

    // §3 — neutrals + the centre-line test.
    func testNeutrals() {
        XCTAssertEqual(euclideousDrumPadNeutral(.rate), 2)       // ×1
        XCTAssertEqual(euclideousDrumPadNeutral(.repeatDiv), 0)  // OFF
        XCTAssertEqual(euclideousDrumPadNeutral(.feel), 3)       // 0
        XCTAssertEqual(euclideousDrumPadNeutral(.intensity), 3)  // 0
        XCTAssertEqual(euclideousDrumPadNeutral(.variation), 0)  // 0
        for p in [DrumPadParam.rate, .feel, .intensity] { XCTAssertTrue(euclideousDrumPadNeutralIsCentre(p)) }
        for p in [DrumPadParam.repeatDiv, .variation] { XCTAssertFalse(euclideousDrumPadNeutralIsCentre(p)) }
    }

    // §6.2 — snapping: a fraction maps to the nearest step on a discrete axis; TONE is continuous (0…127).
    func testSnapping() {
        // RATE: 5 steps over 0…1 ⇒ boundaries at 0.125, 0.375, 0.625, 0.875
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 0.0, param: .rate), 0)
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 0.49, param: .rate), 2)   // nearest ×1 (centre)
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 0.51, param: .rate), 2)
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 1.0, param: .rate), 4)
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: -0.5, param: .rate), 0)   // clamped
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 1.5, param: .rate), 4)
        // VARIATION: 7 steps 0…6
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 0.0, param: .variation), 0)
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 1.0, param: .variation), 6)
        // the fraction round-trips a step's own centre back to that step
        for s in 0..<euclideousDrumPadStepCount(.feel) {
            XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: euclideousDrumPadStepFraction(step: s, param: .feel), param: .feel), s)
        }
    }

    // §3.3/§3.4/§3.5/§3.1/§3.2 — the parameter effect tables.
    func testParameterTables() {
        XCTAssertEqual((0..<5).map { euclideousDrumRateMultiplier(step: $0) }, [0.25, 0.5, 1.0, 2.0, 4.0])
        XCTAssertEqual((0..<4).map { euclideousDrumRepeatDivBeats(step: $0) }, [0.0, 0.5, 0.25, 0.125])
        XCTAssertEqual((0..<7).map { euclideousDrumFeelSteps(step: $0) }, [-3, -2, -1, 0, 1, 2, 3])
        XCTAssertEqual(euclideousDrumFeelBeats(step: 6), 3.0 / 24.0, accuracy: 1e-9)   // +3 × 1/96 note = 3/24 beat
        XCTAssertEqual(euclideousDrumFeelBeats(step: 0), -3.0 / 24.0, accuracy: 1e-9)
        XCTAssertEqual(euclideousDrumFeelBeats(step: 3), 0.0, accuracy: 1e-12)
        XCTAssertEqual((0..<7).map { euclideousDrumIntensityShift(step: $0) }, [-3, -2, -1, 0, 1, 2, 3])
        XCTAssertEqual((0..<7).map { euclideousDrumVariationLevel(step: $0) }, [0, 1, 2, 3, 4, 5, 6])
        XCTAssertEqual(euclideousDrumVariationPct(level: 6), 48)
        XCTAssertEqual(euclideousDrumVariationPct(level: 0), 0)
    }

    // §6.6 — VARIATION distribution + replay. At level 6 (~48 %) about 48 % of hits change, split ~half drop / half ghost over
    // 10,000 hits; level 0 changes none; the decision is replay-exact (same answer for the same (lane, step)).
    func testVariationDistribution() {
        let n = 10_000
        var changed = 0, drop = 0, ghost = 0
        for s in 0..<n {
            switch euclideousDrumVariationDecision(level: 6, lane: 1, step: Int64(s)) {
            case .keep: break
            case .drop: changed += 1; drop += 1
            case .ghost: changed += 1; ghost += 1
            }
        }
        let pct = Double(changed) / Double(n) * 100.0
        XCTAssertEqual(pct, 48.0, accuracy: 4.0, "~48 % changed at level 6 (got \(pct) %)")
        let half = Double(changed) / 2.0
        XCTAssertEqual(Double(drop), half, accuracy: Double(changed) * 0.12, "~half dropped")
        XCTAssertEqual(Double(ghost), half, accuracy: Double(changed) * 0.12, "~half ghost")
        // level 0 ⇒ never changed
        for s in 0..<1000 { XCTAssertEqual(euclideousDrumVariationDecision(level: 0, lane: 2, step: Int64(s)), .keep) }
        // replay-exact
        for s in stride(from: 0, to: 2000, by: 7) {
            XCTAssertEqual(euclideousDrumVariationDecision(level: 4, lane: 3, step: Int64(s)),
                           euclideousDrumVariationDecision(level: 4, lane: 3, step: Int64(s)))
        }
        // distinct lanes roll independently (not all identical)
        var diffs = 0
        for s in 0..<200 where euclideousDrumVariationDecision(level: 3, lane: 0, step: Int64(s)) != euclideousDrumVariationDecision(level: 3, lane: 1, step: Int64(s)) { diffs += 1 }
        XCTAssertGreaterThan(diffs, 0, "lane 0 and lane 1 differ on at least some steps")
    }

    // §2.3 — the value labels, X first.
    func testValueText() {
        XCTAssertEqual(euclideousDrumPadValueText(x: .rate, xStep: 3, y: .intensity, yStep: 4), "×2 · +1")
        XCTAssertEqual(euclideousDrumPadValueText(x: .repeatDiv, xStep: 2, y: .intensity, yStep: 1), "1/16 · −2")
        XCTAssertEqual(euclideousDrumPadValueText(x: .feel, xStep: 5, y: .variation, yStep: 3), "+2 · 3")
        XCTAssertEqual(euclideousDrumPadValueText(x: .feel, xStep: 3, y: .intensity, yStep: 3), "+0 · +0")   // signed zero
        XCTAssertEqual(euclideousDrumPadAxisText(.rate, step: 0), "×¼")
        XCTAssertEqual(euclideousDrumPadAxisText(.repeatDiv, step: 0), "OFF")
    }

    // AMD 2 §5.1/§6.1 — the DRUM FOOT row: LINK · LATCH · LOCK at the leading edge 8 apart; the 40-wide % toggle flush right, 22 tall.
    func testFootLayout() {
        let f = euclideousDrumFootLayout(width: 364)
        XCTAssertEqual(f.height, 22)
        XCTAssertEqual(f.link.minX, 0, accuracy: 0.01)                     // LINK at the leading edge
        XCTAssertEqual(f.latch.minX - f.link.maxX, 8, accuracy: 0.01)      // LINK → LATCH, 8 apart
        XCTAssertEqual(f.lock.minX - f.latch.maxX, 8, accuracy: 0.01)      // LATCH → LOCK, 8 apart
        XCTAssertEqual(f.chance.maxX, 364, accuracy: 0.01)                 // % flush right
        XCTAssertEqual(f.chance.width, 40)
        XCTAssertLessThanOrEqual(f.lock.maxX, f.chance.minX + 0.01)        // LOCK ends before the % toggle
        for r in [f.link, f.latch, f.lock, f.chance] { XCTAssertEqual(r.height, 22) }
    }

    // AMENDMENT 1 §3.2 / §4.5 — the role-glyph box is ≥ 9 pt at every layout size (a short compact band grows, taller bands keep their height).
    func testRoleGlyphBoxHeight() {
        XCTAssertEqual(euclideousDrumRoleGlyphHeight(bandH: 6), 9, accuracy: 0.01)    // a short compact band grows to 9
        XCTAssertEqual(euclideousDrumRoleGlyphHeight(bandH: 9), 9, accuracy: 0.01)
        XCTAssertEqual(euclideousDrumRoleGlyphHeight(bandH: 14), 14, accuracy: 0.01)  // a tall band keeps its own height
        for bh in stride(from: CGFloat(4), through: 20, by: 0.5) { XCTAssertGreaterThanOrEqual(euclideousDrumRoleGlyphHeight(bandH: bh), 9) }
    }

    // AMENDMENT 1 §1.2 — the 2×2 pad grid fills the BODY rect in lane-card order, 6 apart (no header reserved).
    func testPadGridFrames() {
        let pads = euclideousDrumPadGridFrames(body: CGSize(width: 364, height: 261))
        XCTAssertEqual(pads.count, 4)
        // lane order: 1 TL, 2 TR, 3 BL, 4 BR
        XCTAssertEqual(pads[0].minX, 0, accuracy: 0.01); XCTAssertEqual(pads[0].minY, 0, accuracy: 0.01)   // fills from the body's top-left
        XCTAssertEqual(pads[1].minX, pads[0].maxX + 6, accuracy: 0.01)
        XCTAssertEqual(pads[2].minY, pads[0].maxY + 6, accuracy: 0.01)
        XCTAssertEqual(pads[0].minX, pads[2].minX, accuracy: 0.01)   // columns aligned
        XCTAssertEqual(pads[1].minX, pads[3].minX, accuracy: 0.01)
        XCTAssertEqual(pads[1].maxX, 364, accuracy: 0.01)            // fills the width
        XCTAssertEqual(pads[3].maxY, 261, accuracy: 0.01)            // fills the height
        for r in pads { XCTAssertGreaterThan(r.width, 0); XCTAssertGreaterThan(r.height, 0) }
    }
}
