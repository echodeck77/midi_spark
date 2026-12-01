//  DrumGridTests.swift — DRUM GRID ferry (2026-11-30): the model (§1) + the pure axis/parameter/variation/label/layout
//  functions (§3, §6). The ENGINE behaviour (INTENSITY/RATE/REPEAT/FEEL/VARIATION/TONE through the Router) is slice 3.

import XCTest

final class DrumGridTests: XCTestCase {

    // §6.1 — defaults: X RATE, Y INTENSITY, LINK/LATCH off, CC 74; every puck at its parameter's neutral; old sessions decode to them.
    func testDefaults() throws {
        let p = PluginState(machines: [], scenes: [])
        XCTAssertEqual(p.drumPadXResolved, .rate)
        XCTAssertEqual(p.drumPadYResolved, .intensity)
        XCTAssertFalse(p.drumPadLinkResolved)
        XCTAssertFalse(p.drumPadLatchResolved)
        XCTAssertEqual(p.drumToneCCResolved, 74)
        let l = EuclidLine(noteSel: .all)
        XCTAssertNil(l.drumPadXValue)   // nil ⇒ the axis's neutral (resolved in SnapshotBuilder)
        XCTAssertNil(l.drumPadYValue)
        // a stored session round-trips
        var q = PluginState(machines: [], scenes: [])
        q.drumPadX = .feel; q.drumPadY = .tone; q.drumPadLink = true; q.drumPadLatch = true; q.drumToneCC = 7
        let backP = try JSONDecoder().decode(PluginState.self, from: try JSONEncoder().encode(q))
        XCTAssertEqual(backP.drumPadXResolved, .feel)
        XCTAssertEqual(backP.drumPadYResolved, .tone)
        XCTAssertTrue(backP.drumPadLinkResolved)
        XCTAssertTrue(backP.drumPadLatchResolved)
        XCTAssertEqual(backP.drumToneCCResolved, 7)
        var m = EuclidLine(noteSel: .all); m.drumPadXValue = 3; m.drumPadYValue = 96
        let backL = try JSONDecoder().decode(EuclidLine.self, from: try JSONEncoder().encode(m))
        XCTAssertEqual(backL.drumPadXValue, 3)
        XCTAssertEqual(backL.drumPadYValue, 96)
    }

    // §6 — step counts + the X/Y → param mapping.
    func testStepCountsAndMapping() {
        XCTAssertEqual(euclideousDrumPadStepCount(.rate), 5)
        XCTAssertEqual(euclideousDrumPadStepCount(.repeatDiv), 4)
        XCTAssertEqual(euclideousDrumPadStepCount(.feel), 7)
        XCTAssertEqual(euclideousDrumPadStepCount(.intensity), 7)
        XCTAssertEqual(euclideousDrumPadStepCount(.variation), 7)
        XCTAssertEqual(euclideousDrumPadStepCount(.tone), 128)
        XCTAssertEqual(DrumPadX.rate.param, .rate)
        XCTAssertEqual(DrumPadX.repeatDiv.param, .repeatDiv)
        XCTAssertEqual(DrumPadX.tone.param, .tone)
        XCTAssertEqual(DrumPadY.intensity.param, .intensity)
        XCTAssertEqual(DrumPadY.variation.param, .variation)
        XCTAssertEqual(DrumPadY.tone.param, .tone)
    }

    // §3 — neutrals + the centre-line test.
    func testNeutrals() {
        XCTAssertEqual(euclideousDrumPadNeutral(.rate), 2)       // ×1
        XCTAssertEqual(euclideousDrumPadNeutral(.repeatDiv), 0)  // OFF
        XCTAssertEqual(euclideousDrumPadNeutral(.feel), 3)       // 0
        XCTAssertEqual(euclideousDrumPadNeutral(.intensity), 3)  // 0
        XCTAssertEqual(euclideousDrumPadNeutral(.variation), 0)  // 0
        XCTAssertEqual(euclideousDrumPadNeutral(.tone), 64)
        for p in [DrumPadParam.rate, .feel, .intensity, .tone] { XCTAssertTrue(euclideousDrumPadNeutralIsCentre(p)) }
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
        // TONE: continuous
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 0.0, param: .tone), 0)
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 0.5, param: .tone), 64)   // round(0.5·127)=64
        XCTAssertEqual(euclideousDrumPadSnapToStep(fraction: 1.0, param: .tone), 127)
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
        XCTAssertEqual(euclideousDrumPadValueText(x: .tone, xStep: 96, y: .variation, yStep: 3), "96 · 3")
        XCTAssertEqual(euclideousDrumPadValueText(x: .feel, xStep: 3, y: .intensity, yStep: 3), "+0 · +0")   // signed zero
        XCTAssertEqual(euclideousDrumPadAxisText(.rate, step: 0), "×¼")
        XCTAssertEqual(euclideousDrumPadAxisText(.repeatDiv, step: 0), "OFF")
    }

    // §2.2 / §6.12 — the DRUM header layout: three equal segments on the left, LINK/LATCH/gear right-aligned 8 apart, 22 tall.
    func testHeaderLayout() {
        let h = euclideousDrumHeaderLayout(width: 364)
        XCTAssertEqual(h.height, 22)
        XCTAssertEqual(h.segments.count, 3)
        XCTAssertEqual(h.segments[0].width, h.segments[1].width, accuracy: 0.01)
        XCTAssertEqual(h.segments[1].width, h.segments[2].width, accuracy: 0.01)
        XCTAssertEqual(h.gear.maxX, 364, accuracy: 0.01)          // gear flush right
        XCTAssertEqual(h.gear.width, 22)
        XCTAssertEqual(h.gear.minX - h.latch.maxX, 8, accuracy: 0.01)   // 8 apart
        XCTAssertEqual(h.latch.minX - h.link.maxX, 8, accuracy: 0.01)
        XCTAssertLessThanOrEqual(h.segments[2].maxX, h.link.minX - 8 + 0.01)   // segments end a gap before LINK
        for r in h.segments + [h.link, h.latch, h.gear] { XCTAssertEqual(r.height, 22) }
    }

    // §2.2 / §6.12 — the 2×2 pad grid fills the content area in lane-card order, 6 apart, below the 22 header + 6 gap.
    func testPadGridFrames() {
        let g = euclideousDrumPadGridFrames(size: CGSize(width: 364, height: 289))
        XCTAssertEqual(g.header, CGRect(x: 0, y: 0, width: 364, height: 22))
        XCTAssertEqual(g.pads.count, 4)
        // lane order: 1 TL, 2 TR, 3 BL, 4 BR
        XCTAssertEqual(g.pads[0].minX, 0, accuracy: 0.01);          XCTAssertEqual(g.pads[1].minX, g.pads[0].maxX + 6, accuracy: 0.01)
        XCTAssertEqual(g.pads[2].minY, g.pads[0].maxY + 6, accuracy: 0.01)
        XCTAssertEqual(g.pads[0].minX, g.pads[2].minX, accuracy: 0.01)   // columns aligned
        XCTAssertEqual(g.pads[1].minX, g.pads[3].minX, accuracy: 0.01)
        XCTAssertEqual(g.pads[0].minY, 28, accuracy: 0.01)              // header 22 + gap 6
        XCTAssertEqual(g.pads[1].maxX, 364, accuracy: 0.01)            // fills the width
        XCTAssertEqual(g.pads[3].maxY, 289, accuracy: 0.01)           // fills the height
        for r in g.pads { XCTAssertGreaterThan(r.width, 0); XCTAssertGreaterThan(r.height, 0) }
    }
}
