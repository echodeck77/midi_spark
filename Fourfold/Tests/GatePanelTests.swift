//  GatePanelTests.swift — GATE TAB ferry (2026-12-09) §7 tests 12–14: the right-hand panel's VEL · GATE view (§4).

import XCTest
import CoreGraphics

final class GatePanelTests: XCTestCase {
    typealias M = EuclideousVelGatePanelMetrics
    /// Both references plus every page layout's riff box (the larger iPads draw at their own size).
    static func boxes() -> [(String, CGSize)] {
        var out: [(String, CGSize)] = [("landscape ref box", CGSize(width: 380.67, height: 319)), ("portrait ref box", CGSize(width: 387, height: 319.67))]
        for (name, size) in [("landscape ref 1190×726", EuclideousScaleToFit.landscapeRef), ("portrait ref 814×1102", EuclideousScaleToFit.portraitRef),
                             ("Pro 11 1210×834", CGSize(width: 1210, height: 834)), ("Air 13 1366×1024", CGSize(width: 1366, height: 1024)),
                             ("Pro 13 1376×1032", CGSize(width: 1376, height: 1032)), ("Pro 11 portrait 834×1210", CGSize(width: 834, height: 1210)),
                             ("Air 13 portrait 1024×1366", CGSize(width: 1024, height: 1366)), ("Pro 13 portrait 1032×1376", CGSize(width: 1032, height: 1376))] {
            out.append((name, euclideousPageLayout(size: size).riff.size))
        }
        return out
    }

    // 12. Panel: the VEL/GATE tab (last); VEL half above GATE (Paul 2026-12-11), each with its four-bar footer; no column numbers; §4.2–4.4's looks; every frame inside the panel.
    func testPanelFramesAndLooks() {
        XCTAssertEqual(euclideousRiffPanelTabs(drum: true, drumGridVisible: false).map { $0.label(drum: true) }, ["KIT", "VEL/GATE"])
        XCTAssertEqual(euclideousRiffPanelTabs(drum: false, drumGridVisible: false).map { $0.label(drum: false) }, ["RIFF", "STACK", "VEL/GATE"])
        for (name, box) in Self.boxes() {
            let L = euclideousVelGatePanelLayout(box: box), r = euclideousRiffPanelLayout(box: box)
            let panel = CGRect(origin: .zero, size: box).insetBy(dx: EuclideousRiffPanelMetrics.padding - 0.01, dy: EuclideousRiffPanelMetrics.padding - 0.01)
            print(String(format: "GATE PANEL %@ (%.2f × %.2f): halfH %.2f cellW %.2f cellH %.2f ", name, box.width, box.height, L.halfH, L.cellW, L.cellH)
                  + "gate label \(L.labelFrame(.gate)) grid \(L.gridFrame(.gate)) footer \(L.footerTop(.gate)) · vel label \(L.labelFrame(.vel)) grid \(L.gridFrame(.vel)) footer \(L.footerTop(.vel)) bottom \(L.contentBottom)")
            // order and gaps (§4.2)
            XCTAssertEqual(L.halfTop(.vel), r.gridTop, accuracy: 1e-9, name)   // VEL on top (Paul 2026-12-11)
            XCTAssertEqual(L.footerTop(.vel), L.halfTop(.vel) + L.halfH + 6, accuracy: 1e-9)
            XCTAssertEqual(L.halfTop(.gate), L.footerTop(.vel) + 34 + 10, accuracy: 1e-9)
            XCTAssertEqual(L.contentBottom, box.height - EuclideousRiffPanelMetrics.padding, accuracy: 0.01, "\(name): the halves share what is left")
            for h in EuclideousVelGateHalf.allCases {
                var frames = [L.labelFrame(h), L.gridFrame(h)]
                for c in 0..<8 {
                    // the riff grid's own columns: switching tabs moves nothing
                    XCTAssertEqual(L.cellFrame(h, column: c, row: 1).minX, r.columnLeft(c), accuracy: 1e-9)
                    XCTAssertEqual(L.cellFrame(h, column: c, row: 1).width, r.cellW, accuracy: 1e-9)
                    for row in 1...4 { frames.append(L.cellFrame(h, column: c, row: row)) }
                    for lane in 0..<4 { frames.append(L.footerSegment(h, lane: lane, column: c)) }
                }
                // rows 6 apart, row 4 on top
                XCTAssertEqual(L.cellFrame(h, column: 0, row: 3).minY - L.cellFrame(h, column: 0, row: 4).maxY, 6, accuracy: 1e-9)
                XCTAssertEqual(L.cellFrame(h, column: 0, row: 4).minY, L.halfTop(h), accuracy: 1e-9)
                XCTAssertEqual(L.cellFrame(h, column: 0, row: 1).maxY, L.halfTop(h) + L.halfH, accuracy: 1e-6)
                XCTAssertGreaterThan(L.cellH, 8, "\(name): cells stay touchable")
                for f in frames { XCTAssertTrue(panel.contains(f), "\(name): \(f) inside the panel") }
            }
        }
        // §4.2 VEL looks, §4.3 GATE looks
        for v in 1...4 { for row in 1...4 {
            let vel = euclideousVelGateCellLook(row: row, level: v, gate: false), gate = euclideousVelGateCellLook(row: row, level: v, gate: true)
            if row > v {
                XCTAssertEqual(vel, EuclideousVelGateCellLook(rgb: 0x222327, opacity: 1, border: 0x2C2D33)); XCTAssertEqual(gate, vel)
                XCTAssertNil(euclideousGateLengthLine(row: row, level: v, cell: CGSize(width: 36, height: 20)))
            } else if row == v {
                XCTAssertEqual(vel, EuclideousVelGateCellLook(rgb: 0xF2F4F7, opacity: 1, border: nil))
                XCTAssertEqual(gate, EuclideousVelGateCellLook(rgb: 0xC4B8FF, opacity: 0.85, border: nil))
                let line = euclideousGateLengthLine(row: row, level: v, cell: CGSize(width: 36, height: 20))!
                XCTAssertEqual(line.rgb, 0x151518)
                XCTAssertEqual(line.rect, CGRect(x: 6, y: 7.5, width: 24 * CGFloat(row) * 0.25, height: 5))
            } else {
                XCTAssertEqual(vel.rgb, 0xF2F4F7); XCTAssertEqual(vel.opacity, 0.14 + 0.5 * Double(row) / 4, accuracy: 1e-9)
                XCTAssertEqual(gate.rgb, 0xC4B8FF); XCTAssertEqual(gate.opacity, 0.16 + 0.12 * Double(row), accuracy: 1e-9)
                let line = euclideousGateLengthLine(row: row, level: v, cell: CGSize(width: 36, height: 20))!
                XCTAssertEqual(line.rgb, 0xF2F4F7); XCTAssertEqual(line.opacity, 0.85)
            }
        } }
        XCTAssertEqual(M.cellRadius, 5); XCTAssertEqual(M.labelRadius, 10); XCTAssertEqual(M.labelFill, 0x26272C); XCTAssertEqual(M.labelInk, 0xC9CAD0)
        // no column numbers, no level numbers: the view draws none (source tripwire on the view's body)
        let src = try! String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/GatePanelTests.swift", with: "UI/EuclideousPage.swift"))
        let body = src.components(separatedBy: "private func velocityGridView(box: CGSize")[1].components(separatedBy: "// MARK: - POLY RIFF")[0]
        XCTAssertFalse(body.contains("Text(\"\\(lvl)\")"), "no level numbers"); XCTAssertFalse(body.contains("Text(\"\\(c + 1)\")"), "no column numbers")
        XCTAssertTrue(body.contains("\"GATE\"") && body.contains("\"VEL\""))
    }

    // 13. Footer: each lane's bar shows both walks of its half; the both-on-one-column look.
    func testFooter() {
        for (name, box) in Self.boxes() {
            let L = euclideousVelGatePanelLayout(box: box)
            for h in EuclideousVelGateHalf.allCases {
                let ft = L.footerTop(h)
                XCTAssertEqual(L.footerSegment(h, lane: 0, column: 0).minY - ft, (34 - 29) / 2, accuracy: 1e-9, name)
                XCTAssertEqual(L.footerSegment(h, lane: 1, column: 0).minY - L.footerSegment(h, lane: 0, column: 0).maxY, 3, accuracy: 1e-9)
                XCTAssertEqual(L.footerSegment(h, lane: 3, column: 7).height, 5)
                XCTAssertLessThanOrEqual(L.footerSegment(h, lane: 3, column: 7).maxY, ft + 34 + 1e-9)
            }
        }
        XCTAssertTrue(euclideousVelGateFooterLook(column: 2, first: 2, second: 5) == (1, false))
        XCTAssertTrue(euclideousVelGateFooterLook(column: 5, first: 2, second: 5) == (0.5, false))
        XCTAssertTrue(euclideousVelGateFooterLook(column: 3, first: 3, second: 3) == (1, true))
        XCTAssertTrue(euclideousVelGateFooterLook(column: 0, first: 2, second: 5) == (0.14, false))
        XCTAssertTrue(euclideousVelGateFooterLook(column: 0, first: -1, second: -1) == (0.14, false), "stopped: every segment 14 %")
        // the GATE footer reads the gate walks, the VEL footer the velocity walks — independent fields
        var m = EuclidLine(); m.riffGateEvery = .s4; m.riffVelEvery = .s8; m.stackGateDirection = .reverse
        let g = m.gateLaneWalks
        XCTAssertEqual(g.first.walk.every, .s4); XCTAssertEqual(euclideousVelocityLaneWalks(m).first.every, .s8)
        XCTAssertEqual(g.second.walk.direction, .reverse)
        XCTAssertEqual(euclideousVelGateFooterSpoken(lane: 0, half: .gate, drum: true, first: 0, second: 3), "Lane 1, gate, drum column 1, kit column 4")
        XCTAssertEqual(euclideousVelGateFooterSpoken(lane: 1, half: .vel, drum: false, first: 1, second: 5), "Lane 2, velocity, riff column 2, stack column 6")
    }

    // 14. Editing: a touch sets that half's column to the cell's row; a drag that starts in one half never sets the other.
    func testEditingSetsOnlyItsHalf() {
        for (name, box) in Self.boxes() {
            let L = euclideousVelGatePanelLayout(box: box)
            for h in EuclideousVelGateHalf.allCases { for c in 0..<8 { for row in 1...4 {
                let f = L.cellFrame(h, column: c, row: row)
                let hit = euclideousVelGatePanelHit(CGPoint(x: f.midX, y: f.midY), layout: L)
                XCTAssertTrue(hit.map { $0.half == h && $0.column == c && $0.level == row } ?? false, "\(name) \(h) c\(c) r\(row)")
            } } }
            // the gap between the halves (the VEL footer — VEL is on top) hits nothing at touch-down
            XCTAssertNil(euclideousVelGatePanelHit(CGPoint(x: L.gridFrame(.vel).midX, y: L.footerTop(.vel) + 17), layout: L))
            // a VEL drag that runs down into the GATE half stays on VEL (clamped to its bottom row)
            let deep = CGPoint(x: L.cellFrame(.gate, column: 4, row: 2).midX, y: L.cellFrame(.gate, column: 4, row: 2).midY)
            let locked = euclideousVelGatePanelHit(deep, layout: L, lock: .vel)!
            XCTAssertEqual(locked.half, .vel); XCTAssertEqual(locked.column, 4); XCTAssertEqual(locked.level, 1)
            let up = CGPoint(x: L.cellFrame(.vel, column: 1, row: 4).midX, y: L.cellFrame(.vel, column: 1, row: 4).midY)
            XCTAssertEqual(euclideousVelGatePanelHit(up, layout: L, lock: .gate)!.half, .gate)
            XCTAssertEqual(euclideousVelGatePanelHit(up, layout: L, lock: .vel)!.level, 4)
        }
        // the view sets one half per gesture through the locked hit (source tripwire)
        let src = try! String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/GatePanelTests.swift", with: "UI/EuclideousPage.swift"))
        XCTAssertTrue(src.contains("euclideousVelGatePanelHit(p, layout: L, lock: velGateDragHalf)"))
        XCTAssertTrue(src.contains("onSetGateGrid(work, gestureStart)") && src.contains("onSetVelocityGrid(work, gestureStart)"))
    }
}
