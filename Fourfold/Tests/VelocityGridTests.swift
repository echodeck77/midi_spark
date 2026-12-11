import XCTest
import Foundation

/// VELOCITY GRID ferry (2026-12-08) §6 tests 1–5: the model and the pure functions (§1, §2.1–2.2).
final class VelocityGridTests: XCTestCase {

    private func drumLine() -> EuclidLine { var l = EuclidLine(); l.laneMode = .drum; return l }
    private func roundTrip<T: Codable>(_ x: T) -> T { try! JSONDecoder().decode(T.self, from: JSONEncoder().encode(x)) }

    // 1. Defaults: the grid; the walks (§1.4); a DRUM lane without §1.2's fields takes the riff's values once.
    func testDefaults() {
        XCTAssertEqual(PluginState.makeInit().velocityGridResolved, [4, 4, 4, 4, 4, 4, 4, 4])   // VEL/GATE DEFAULTS (2026-12-10): the top row (was 4 2 3 2 4 2 3 2)
        XCTAssertEqual(euclideousVelocityGridResolved(nil), [4, 4, 4, 4, 4, 4, 4, 4])
        let mel = EuclidLine()
        for w in [mel.riffVelWalk, mel.stackVelWalk] {
            XCTAssertEqual(w.direction, .forward); XCTAssertEqual(w.every, .step); XCTAssertEqual(w.length, 8)
            XCTAssertEqual(w.shift, 0); XCTAssertEqual(w.stride, 1); XCTAssertFalse(w.flip)
            XCTAssertEqual(w.level, 1); XCTAssertEqual(w.accent, 127)   // VEL/GATE DEFAULTS: MIN 1 · MAX 127 (was 127/127); the top-row grid still plays 127
        }
        let d = drumLine().drumVelWalk
        XCTAssertEqual([d.length, d.shift, d.stride], [8, 0, 1]); XCTAssertEqual(d.direction, .forward); XCTAssertFalse(d.flip)
        // §1.4: an old DRUM lane copies the riff's direction, LEN, SHIFT, STRIDE, FLIP NOTES — once, stored explicitly
        var old = drumLine(); old.riffDir = .reverse; old.riffLength = 5; old.riffRotate = 2; old.riffStride = 3; old.riffInvert = true
        let back = roundTrip(old)
        XCTAssertEqual(back.drumVelDirection, .reverse); XCTAssertEqual(back.drumVelLen, 5); XCTAssertEqual(back.drumVelShift, 2)
        XCTAssertEqual(back.drumVelStride, 3); XCTAssertEqual(back.drumVelFlip, true)
        var edited = back; edited.riffLength = 7; edited.riffDir = .forward
        XCTAssertEqual(roundTrip(edited).drumVelLen, 5, "the copy never re-fires once stored")
        XCTAssertEqual(roundTrip(edited).drumVelDirection, .reverse)
        // a POLY-length riff clamps to the 8-column walk (as the Router read it)
        var poly = drumLine(); poly.riffLength = 16; XCTAssertEqual(roundTrip(poly).drumVelLen, 8)
        // a MELODIC lane gets nothing written; a lane made DRUM by the session switch stores the new-lane defaults
        var m = EuclidLine(); m.riffDir = .reverse; m.riffLength = 3
        XCTAssertTrue(roundTrip(m).drumVelWalkUnset)
        let sw = euclideousSetSessionMode([m, m, m, m], drum: true)[0]
        XCTAssertEqual(sw.drumVelDirection, .forward); XCTAssertEqual(sw.drumVelLen, 8); XCTAssertEqual(sw.drumVelShift, 0)
        XCTAssertEqual(sw.drumVelStride, 1); XCTAssertEqual(sw.drumVelFlip, false)
        XCTAssertEqual(roundTrip(sw).drumVelLen, 8, "saved and reloaded, the switch's defaults stay (no riff copy)")
        // §1.3 fields round-trip
        var r = EuclidLine(); r.riffVelLevel = 40; r.riffVelAccent = 120; r.stackVelEvery = .s4; r.stackVelDirection = .reverse; r.riffVelStride = 3
        let rb = roundTrip(r)
        XCTAssertEqual(rb.riffVelWalk.level, 40); XCTAssertEqual(rb.riffVelWalk.accent, 120); XCTAssertEqual(rb.riffVelWalk.stride, 3)
        XCTAssertEqual(rb.stackVelWalk.every, .s4); XCTAssertEqual(rb.stackVelWalk.direction, .reverse)
        // §1.5 LEVEL ≤ ACCENT for all four pairs
        var inv = EuclidLine(); inv.riffVelLevel = 120; inv.riffVelAccent = 40; inv.stackVelLevel = 90; inv.stackVelAccent = 30
        XCTAssertEqual([inv.riffVelLevelResolved, inv.riffVelAccentResolved, inv.stackVelLevelResolved, inv.stackVelAccentResolved], [40, 40, 30, 30])
    }

    // 2. Grid: levels stay in 1–4 (GATE TAB §1.1); presets (the whole document) carry it; the undo snapshot carries it.
    func testGrid() {
        XCTAssertEqual(euclideousVelocityGridResolved([9, 0, 2, 4]), [4, 4, 2, 4, 4, 4, 4, 4], "malformed or missing columns read the default")
        var g = euclideousVelocityGridDefault
        g = euclideousVelocityGridSet(g, column: 2, level: 12); XCTAssertEqual(g[2], 4)
        g = euclideousVelocityGridSet(g, column: 2, level: -3); XCTAssertEqual(g[2], 1)
        XCTAssertEqual(euclideousVelocityGridSet(g, column: 9, level: 4), g)
        XCTAssertNil(euclideousVelocityGridStored(euclideousVelocityGridDefault), "the default stores nothing")
        var doc = PluginState.makeInit(); doc.velocityLevels = euclideousVelocityGridStored([1, 2, 3, 4, 4, 3, 2, 1])
        XCTAssertEqual(roundTrip(doc).velocityGridResolved, [1, 2, 3, 4, 4, 3, 2, 1], "a saved session / user preset carries the grid")
        for (name, make) in EuclideousPresets.all { XCTAssertEqual(make().velocityGridResolved, euclideousVelocityGridDefault, name) }
        let snap = euclideousVelocityGridSnap([1, 2, 3, 4, 4, 3, 2, 1])
        XCTAssertEqual((0..<8).map { Int(snap[$0]) }, [1, 2, 3, 4, 4, 3, 2, 1])
        XCTAssertTrue(Mirror(reflecting: EuclideousUndoSnapshot(lines: [], riff: EuclideousRiff(), resetSpanBars: 0, keyRoot: 0, keyType: .major, chordSets: [], activeChordSet: 0, noteSource: .midi, riffs: [], activeRiff: 0, lanesSeq: EuclideousLanesSeq(), riffsSeq: EuclideousRiffsSeq(), hocketRules: [])).children.contains { $0.label == "velocityGrid" })
    }

    // 3. Column and velocity: DRUM VELOCITY TAB tests 2–4 with r from the velocity grid.
    func testColumnAndVelocity() {
        let grid = [4, 2, 3, 2, 4, 2, 3, 2]   // a patterned grid (the pre-2026-12-10 default; the default is the flat top row now)
        var w = EuclideousDrumWalk(); w.level = 60; w.accent = 116
        // r = the grid's level (GATE TAB: 1…4): column 0 → 4 → ACCENT; column 1 → 2 → 60 + 56/3 ≈ 79; column 2 → 3 → 97
        XCTAssertEqual(w.velocity(column: 0, ranks: grid), 116)
        XCTAssertEqual(w.velocity(column: 1, ranks: grid), 79)
        XCTAssertEqual(w.velocity(column: 2, ranks: grid), 97)
        w.flip = true
        XCTAssertEqual(w.velocity(column: 0, ranks: grid), 60)
        // STRIDE walks the grid's columns: stride 3 → 0 3 6 1 4 7 2 5 → levels 4 2 3 2 4 2 3 2 permuted
        let cols = (0..<8).map { euclideousDrumWalkColumn(positionSixteenths: Double($0), unit16: 1, direction: .forward, length: 8, shift: 0, stride: 3) }
        XCTAssertEqual(cols.map { grid[$0] }, [4, 2, 3, 2, 4, 2, 3, 2])   // this grid is symmetric under ×3 mod 8
        XCTAssertEqual(euclideousDrumWalkCycleReadout(direction: .forward, length: 8, stride: 2, unit16: 1, beatsPerBar: 4), "1 BEAT")
    }

    // 4. Shared grid: one edit changes the next velocity of every walk reading that column, on every lane.
    func testSharedGrid() {
        var lanes = [drumLine(), drumLine(), EuclidLine(), EuclidLine()]
        lanes[0].drumVelLevel = 20; lanes[0].drumVelAccent = 120
        lanes[2].riffVelLevel = 30; lanes[2].riffVelAccent = 110; lanes[2].stackVelLevel = 10; lanes[2].stackVelAccent = 90
        lanes[3].stackVelLevel = 50; lanes[3].stackVelAccent = 127
        let walks: [EuclideousDrumWalk] = [lanes[0].drumVelWalk, lanes[0].kitWalk, lanes[1].drumVelWalk, lanes[2].riffVelWalk, lanes[2].stackVelWalk, lanes[3].stackVelWalk]
        let before = euclideousVelocityGridDefault, after = euclideousVelocityGridSet(before, column: 0, level: 1)
        for w in walks {
            let c = w.column(positionSixteenths: 0, beatsPerBar: 4)
            XCTAssertEqual(c, 0)
            if w.level != w.accent { XCTAssertNotEqual(w.velocity(column: c, ranks: before), w.velocity(column: c, ranks: after)) }
            XCTAssertEqual(w.velocity(column: c, ranks: after), w.flip ? w.accent : w.level, "level 1 plays LEVEL")
        }
    }

    // 5. Independence: a MELODIC lane's RIFF walk at S16 and its STACK walk at S4 backward read their own columns over 8 bars;
    //    the riff's pitch walk (riffDir/riffLength/…) is untouched.
    func testIndependence() {
        var l = EuclidLine(); l.riffDir = .forward; l.riffLength = 5
        l.stackVelEvery = .s4; l.stackVelDirection = .reverse
        let r = l.riffVelWalk, s = l.stackVelWalk
        for p in 0..<(8 * 16) {
            XCTAssertEqual(r.column(positionSixteenths: Double(p), beatsPerBar: 4), p % 8)
            XCTAssertEqual(s.column(positionSixteenths: Double(p), beatsPerBar: 4), 7 - (p / 4) % 8)
        }
        XCTAssertEqual(l.riffLengthResolved, 5); XCTAssertEqual(l.euclideousRiffDirResolved, .forward)
        XCTAssertTrue(l.drumVelWalkUnset && l.kitWalkUnset)
    }
}

/// VELOCITY GRID §6 tests 8–10: the right-hand panel.
final class VelocityGridPanelTests: XCTestCase {
    static let refBoxes: [(String, CGSize)] = [("landscape 1190", CGSize(width: 380.67, height: 319)), ("portrait 814", CGSize(width: 387, height: 319.67))]

    // 8. Panel tabs: MELODIC RIFF · VELOCITY · STACK, DRUM VELOCITY · KIT; RIFF and STACK as before; DRUM mode never resolves to RIFF.
    func testPanelTabs() {
        XCTAssertEqual(euclideousRiffPanelTabs(drum: false, drumGridVisible: false).map { $0.label(drum: false) }, ["RIFF", "STACK", "VEL/GATE"])   // GATE TAB §4.1
        XCTAssertEqual(euclideousRiffPanelTabs(drum: true, drumGridVisible: false).map { $0.label(drum: true) }, ["KIT", "VEL/GATE"])
        XCTAssertEqual(euclideousRiffPanelTabs(drum: true, drumGridVisible: true), [.stack, .drum, .velocity])   // VEL/GATE always last (Paul 2026-12-11)
        XCTAssertEqual(EuclideousRiffPanelTab.riff.resolved(drum: true), .velocity)
        XCTAssertEqual(EuclideousRiffPanelTab.riff.resolved(drum: false), .riff)
        XCTAssertEqual(EuclideousRiffPanelTab.stack.label(drum: false), "STACK"); XCTAssertEqual(EuclideousRiffPanelTab.riff.label(drum: false), "RIFF")
        XCTAssertEqual(EuclideousRiffPanelTab.velocity.spoken(drum: true), "Velocity and gate")
        // RIFF's frames as before (RiffPanelTests pins them); the velocity grid draws in the same layout.
        let l = euclideousRiffPanelLayout(box: Self.refBoxes[0].1)
        XCTAssertEqual(l.cellW, 35.58, accuracy: 0.01); XCTAssertEqual(l.rowH, 25, accuracy: 0.01); XCTAssertEqual(l.railsTop, 270, accuracy: 0.01)
        // the panel remembers its tab per mode: two stores in the view (source tripwire)
        let src = try! String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/VelocityGridTests.swift", with: "UI/EuclideousPage.swift"))
        XCTAssertTrue(src.contains("@State private var riffPanelTabMelodic") && src.contains("@State private var riffPanelTabDrum"))
    }

    // 9. Velocity grid looks: §4.2's colours per row and level; radius 4; the level numbers #55565C with no box.
    func testCellLooks() {
        for v in 1...8 { for row in 1...8 {
            let look = euclideousVelocityGridCellLook(row: row, level: v)
            if row > v { XCTAssertEqual(look.rgb, 0x222327); XCTAssertEqual(look.opacity, 1) }
            else if row == v { XCTAssertEqual(look.rgb, 0xF2F4F7); XCTAssertEqual(look.opacity, 1) }
            else { XCTAssertEqual(look.rgb, 0xF2F4F7); XCTAssertEqual(look.opacity, 0.14 + 0.5 * Double(row) / 8, accuracy: 1e-9) }
        } }
        XCTAssertEqual(euclideousVelocityGridCellLook(row: 1, level: 8).opacity, 0.2025, accuracy: 1e-9)   // ≈ 20 %
        XCTAssertEqual(euclideousVelocityGridCellLook(row: 7, level: 8).opacity, 0.5775, accuracy: 1e-9)   // ≈ 58 %
        XCTAssertEqual(euclideousVelocityGridCellRadius, 4)
        XCTAssertEqual(euclideousVelocityGridLevelInk, 0x55565C)
        // touch mapping: the riff grid's cells — top-left cell is column 0 level 8; bottom-right column 7 level 1; clamped outside
        for (_, box) in Self.refBoxes {
            let l = euclideousRiffPanelLayout(box: box)
            XCTAssertTrue(euclideousVelocityGridHit(CGPoint(x: 1, y: 1), layout: l) == (0, 8))
            XCTAssertTrue(euclideousVelocityGridHit(CGPoint(x: l.gridSize.width - 1, y: l.gridSize.height - 1), layout: l) == (7, 1))
            XCTAssertTrue(euclideousVelocityGridHit(CGPoint(x: -20, y: 900), layout: l) == (0, 1))
            let c3 = l.columnLeft(3) - l.firstColumnX + l.cellW / 2, r5 = l.rowTop(3) - l.gridTop + l.cellH / 2
            XCTAssertTrue(euclideousVelocityGridHit(CGPoint(x: c3, y: r5), layout: l) == (3, 5))
        }
    }

    // 10. Footer: eight bars in the four bars' frame; each lane's two bars light their own walks' columns; nothing clipped.
    func testFooter() {
        for (name, box) in Self.refBoxes {
            let l = euclideousRiffPanelLayout(box: box), F = euclideousVelocityFooterLayout(l)
            let top = l.railsTop, bottom = l.railsTop + EuclideousRiffPanelMetrics.railsH
            XCTAssertEqual(F.barH, 3, name); XCTAssertTrue(F.shrunk && F.gapsShrunk, name)
            XCTAssertEqual(F.pairGap, 1.7, accuracy: 1e-9); XCTAssertEqual(F.laneGap, 3.4, accuracy: 1e-9)
            XCTAssertEqual(F.groupH, EuclideousRiffPanelMetrics.railsH, accuracy: 1e-9)
            var prevBottom = -CGFloat.infinity
            for lane in 0..<4 { for walk in 0..<2 {
                for c in 0..<8 {
                    let r = F.segment(lane: lane, walk: walk, column: c)
                    XCTAssertGreaterThanOrEqual(r.minY, top - 1e-9, name); XCTAssertLessThanOrEqual(r.maxY, bottom + 1e-9, name)
                    XCTAssertEqual(r.minX, l.railSegmentFrame(lane: 0, column: c).minX, accuracy: 1e-9); XCTAssertEqual(r.width, l.cellW, accuracy: 1e-9)
                }
                let y = F.barTop(lane: lane, walk: walk)
                XCTAssertGreaterThan(y, prevBottom - 1e-9, "bars never overlap"); prevBottom = y + F.barH
            } }
        }
        XCTAssertEqual(euclideousVelocityFooterOpacity(secondWalk: false, current: true), 1)
        XCTAssertEqual(euclideousVelocityFooterOpacity(secondWalk: false, current: false), 0.22)
        XCTAssertEqual(euclideousVelocityFooterOpacity(secondWalk: true, current: true), 0.6)
        XCTAssertEqual(euclideousVelocityFooterOpacity(secondWalk: true, current: false), 0.10)
        // each lane's two bars follow its own walks: DRUM lanes DRUM/KIT, MELODIC lanes RIFF/STACK
        var d = EuclidLine(); d.laneMode = .drum; d.ensureKitWalk(); d.kitRiffEvery = .s4; d.kitRiffDirection = .reverse
        var m = EuclidLine(); m.stackVelEvery = .s8; m.riffVelStride = 3
        let dw = euclideousVelocityLaneWalks(d), mw = euclideousVelocityLaneWalks(m)
        XCTAssertEqual(dw.first, d.drumWalk); XCTAssertEqual(dw.second, d.kitWalk)
        XCTAssertEqual(mw.first, m.riffVelWalk); XCTAssertEqual(mw.second, m.stackVelWalk)
        XCTAssertEqual(dw.second.column(positionSixteenths: 4, beatsPerBar: 4), 6)
        XCTAssertEqual(mw.first.column(positionSixteenths: 1, beatsPerBar: 4), 3)
        XCTAssertEqual(euclideousVelocityFooterSpoken(lane: 0, drum: false, first: 1, second: 5), "Lane 1, riff column 2, stack column 6")
        XCTAssertEqual(euclideousVelocityFooterSpoken(lane: 2, drum: true, first: 0, second: 7), "Lane 3, drum column 1, kit column 8")
    }
}

/// VELOCITY GRID §6 test 15: the VELOCITY tab buttons' tile (§3.3).
final class VelocityGridTileTests: XCTestCase {
    func testTileMatchesThePanelAndThePlayheadFollowsTheWalk() {
        let r = euclideousVelocityTileRefLayout, g = euclideousVelocityTileGeometry(width: 52, height: 32)
        let sx = 52 / r.gridSize.width, sy = 32 / r.gridSize.height
        for col in 0..<8 { for row in 1...8 {
            let panel = r.cellFrame(column: col, rank: row), tile = g.cell(col: col, rank: row)
            XCTAssertEqual(tile.minX, (panel.minX - r.firstColumnX) * sx, accuracy: 0.001)
            XCTAssertEqual(tile.minY, (panel.minY - r.gridTop) * sy, accuracy: 0.001)
            XCTAssertEqual(tile.width, panel.width * sx, accuracy: 0.001); XCTAssertEqual(tile.height, panel.height * sy, accuracy: 0.001)
        } }
        XCTAssertEqual(g.cell(col: 7, rank: 1).maxX, 52, accuracy: 0.001); XCTAssertEqual(g.cell(col: 7, rank: 1).maxY, 32, accuracy: 0.001)
        XCTAssertEqual(g.radius, 4 * min(sx, sy), accuracy: 1e-9)
        XCTAssertNil(euclideousVelocityTilePlayhead(column: -1, geo: g, height: 32), "no playhead while the walk isn't playing")
        // the playhead: column-wide, 3 taller than the tile, on the walk's column — STRIDE 3, and PING-PONG both ways
        var w = EuclideousDrumWalk(); w.stride = 3
        var seen: [Int] = []
        for p in 0..<8 {
            let c = w.column(positionSixteenths: Double(p), beatsPerBar: 4), ph = euclideousVelocityTilePlayhead(column: c, geo: g, height: 32)!
            XCTAssertEqual(ph.minX, g.cell(col: c, rank: 1).minX, accuracy: 1e-9); XCTAssertEqual(ph.width, g.cellW, accuracy: 1e-9)
            XCTAssertEqual(ph.height, 35, accuracy: 1e-9); XCTAssertEqual(ph.minY, -1.5, accuracy: 1e-9)
            seen.append(c)
        }
        XCTAssertEqual(seen, [0, 3, 6, 1, 4, 7, 2, 5])
        var pp = EuclideousDrumWalk(); pp.direction = .pingpong
        let xs = (0..<16).map { euclideousVelocityTilePlayhead(column: pp.column(positionSixteenths: Double($0), beatsPerBar: 4), geo: g, height: 32)!.minX }
        XCTAssertTrue(zip(xs, xs.dropFirst()).contains { $1 > $0 } && zip(xs, xs.dropFirst()).contains { $1 < $0 }, "ping-pong moves both ways")
    }
}
