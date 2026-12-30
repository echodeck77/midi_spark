//  MiniGridOverLanesTests.swift
//  GRIDS OVER THE LANES (Paul 2026-12-30): in Mini Melodic a lane's RIFF, STACK, VELOCITY or GATE tab can show its grid over the lanes (`PhoneLayout.swift`: `EuclideousPhoneOver`, `EuclideousPhoneBox.over`,
//  `EuclideousPhoneLayout.overPanel`). His rules, word for word: "When switching lane level tabs the new overlays should close. When switching between lanes with the 1234 buttons, the new grid overlays should remain in
//  place. When switching one of the main tabs it should close the overlay." The printed lines (GOL …) are the sizes for the log.

import XCTest

final class MiniGridOverLanesTests: XCTestCase {
    private typealias M = EuclideousPhoneMetrics
    private typealias R = EuclideousRiffPanelMetrics
    private let eps: CGFloat = 0.001
    private func f(_ v: CGFloat) -> String { let r = (v * 10).rounded() / 10; return r == r.rounded() ? "\(Int(r))" : "\(r)" }
    private func room(_ w: CGFloat, _ h: CGFloat, top: CGFloat = 0, bottom: CGFloat = 0, side: CGFloat = 0, app: Bool, bar: Bool = true) -> EuclideousPhoneRoom {
        EuclideousPhoneRoom(size: CGSize(width: w - 2 * side, height: h - top - bottom), insetLeading: side > 0, insetTrailing: side > 0, app: app, key: true, bar: bar)
    }
    /// The four sizes the Mini Melodic 2 ferry draws, the two AUM sizes, the smallest page of each shape, and some more.
    private var rooms: [(String, EuclideousPhoneRoom)] {
        [("UPRIGHT in AUM 370 × 689", room(370, 689, bottom: 18, app: false)), ("UPRIGHT in AUM 355 × 657", room(355, 657, bottom: 18, app: false)), ("UPRIGHT app 402 × 874", room(402, 874, top: 62, bottom: 34, app: true)),
         ("SIDE app 874 × 402", room(874, 402, bottom: 20, side: 62, app: true)), ("STRIP 1194 × 270", room(1194, 270, app: false)), ("UPRIGHT smallest 343 × 637", room(343, 637, app: false)),
         ("STRIP smallest 876 × 270", room(876, 270, app: false)), ("UPRIGHT app 375 × 667", room(375, 667, top: 20, app: true)), ("UPRIGHT app 440 × 956", room(440, 956, top: 62, bottom: 34, app: true)),
         ("UPRIGHT plug-in 744 × 1133", room(744, 1133, top: 24, bottom: 20, app: false)), ("SIDE plug-in 1366 × 1024", room(1366, 1024, top: 24, bottom: 20, app: false))]
    }

    // MARK: Paul's rules

    func testWhichGridBelongsToWhichTab() {
        XCTAssertEqual(EuclideousPhoneOver.allCases.map(\.tab), [.riff, .notes, .velocity, .gate], "RIFF, STACK (its tab is .notes), VELOCITY, GATE")
        XCTAssertEqual(EuclideousPhoneOver.allCases.map(\.panelTab), [.riff, .stack, .velocity, .velocity])
        XCTAssertEqual(EuclideousPhoneOver.allCases.map(\.grid), [.riff, .stack, .velocityGate, .velocityGate])
        XCTAssertEqual(EuclideousPhoneOver.allCases.map(\.half), [nil, nil, .vel, .gate], "VELOCITY has the VEL grid alone, GATE the GATE grid alone")
        XCTAssertEqual(EuclideousPhoneOver.allCases.map(\.spoken), ["Riff grid", "Stack grid", "Velocity grid", "Gate grid"])
        XCTAssertEqual(Set(EuclideousPhoneOver.allCases.map(\.rawValue)).count, 4, "the views' identifiers")
    }

    func testTheGridStaysOverALaneChangeAndGoesWithATabAGridButtonOrTheKey() {
        var b = EuclideousPhoneBox(product: .miniMelodic)
        // no lane in the box: nothing to show it from
        b.tapOver(.riff); XCTAssertNil(b.over, "the box shows a grid: there is no lane tab")
        b.tapEdit(1); XCTAssertNil(b.over)
        // RIFF's picture and STACK's button: a tap shows, a second tap takes away
        b.tapOver(.riff); XCTAssertEqual(b.over, .riff); XCTAssertEqual(b.overShown(tab: .riff), .riff)
        b.tapOver(.riff); XCTAssertNil(b.over); XCTAssertNil(b.overShown(tab: .riff))
        b.tapOver(.stack); XCTAssertEqual(b.overShown(tab: .notes), .stack)
        // "When switching between lanes with the 1234 buttons, the new grid overlays should remain in place."
        for n in [0, 3, 3, 2, 1] { b.tapEdit(n); XCTAssertEqual(b.over, .stack, "lane \(n + 1)"); XCTAssertEqual(b.lane, n); XCTAssertEqual(b.overShown(tab: .notes), .stack) }
        // "When switching lane level tabs the new overlays should close.": another tab never shows it, and the page takes it away (`setOver(nil)` on the tab's change)
        for t in EuclideousPageTab.allCases where t != .notes { XCTAssertNil(b.overShown(tab: t), "\(t)") }
        b.setOver(nil); XCTAssertNil(b.over); XCTAssertNil(b.overShown(tab: .notes), "back on STACK it is not there")
        // "When switching one of the main tabs it should close the overlay."
        for g in EuclideousPhoneGrid.list(drum: false, chords: false) {
            var t = b; t.tapOver(.riff); XCTAssertEqual(t.over, .riff); t.tapGrid(g); XCTAssertNil(t.over, "\(g)"); XCTAssertNil(t.lane)
            t.tapEdit(0); XCTAssertNil(t.over, "and it is not there when a lane comes back")
        }
        // VELOCITY and GATE ("walk and grid"): the tap that opens a walk sets it, the tap that closes the walk clears it
        b.setOver(.vel); XCTAssertEqual(b.overShown(tab: .velocity), .vel); XCTAssertNil(b.overShown(tab: .gate)); b.setOver(.vel); XCTAssertEqual(b.over, .vel, "the other column's walk: the grid stays")
        b.tapEdit(3); XCTAssertEqual(b.over, .vel); b.setOver(nil); XCTAssertNil(b.over)
        // the key and the chords take it away (mine), and under them nothing shows one
        b.setOver(.gate); b.tapKey(); XCTAssertNil(b.over); XCTAssertTrue(b.key); b.setOver(.gate); XCTAssertNil(b.over, "under the key and the chords"); b.tapKey(); XCTAssertNil(b.over); XCTAssertEqual(b.lane, 3)
        // it is not one of the things that are lit, and the box says what it said
        b.setOver(.gate)
        XCTAssertEqual(b.lit(covered: false, showing: .riff), .lane(3)); XCTAssertEqual(b.lit(covered: true, showing: .riff), .none); XCTAssertEqual(b.spoken(showing: .riff), "Lane 4"); XCTAssertEqual(b.edited, 3)
    }

    func testFromEveryStateTheGridIsOnlyEverOverALanesOwnTab() {
        let moves: [(inout EuclideousPhoneBox) -> Void] = [{ $0.tapKey() }, { $0.closeKey() }, { $0.setOver(nil) }] + (0..<4).map { n in { $0.tapEdit(n) } }
            + EuclideousPhoneGrid.list(drum: false, chords: false).map { g in { $0.tapGrid(g) } } + EuclideousPhoneOver.allCases.flatMap { o in [{ $0.tapOver(o) }, { $0.setOver(o) }] as [(inout EuclideousPhoneBox) -> Void] }
        var states = [EuclideousPhoneBox(product: .miniMelodic)], seen = states
        while let s = states.popLast() { for move in moves { var t = s; move(&t); if !seen.contains(t) { seen.append(t); states.append(t) } } }
        XCTAssertEqual(seen.count, 4 * (1 + 4) * 2 + 4 * 4 * 4, "as before (four grids, a lane or none, the key open or not), and with a lane and no key one of four grids over the lanes")
        for s in seen {
            if s.over != nil { XCTAssertNotNil(s.lane); XCTAssertFalse(s.key) }
            for t in EuclideousPageTab.allCases { XCTAssertEqual(s.overShown(tab: t), s.over?.tab == t ? s.over : nil) }
            XCTAssertEqual(s.lit(covered: false, showing: s.grid), s.key ? .key : s.lane.map { .lane($0) } ?? .grid(s.grid), "what is lit does not know of it")
        }
        // Mini Drums and Fourfold have none
        for p in [FourfoldProduct.miniDrums, .fourfold] {
            var d = EuclideousPhoneBox(product: p); d.tapEdit(0)
            for o in EuclideousPhoneOver.allCases { d.tapOver(o); XCTAssertNil(d.over, "\(p)"); d.setOver(o); XCTAssertNil(d.over, "\(p)"); XCTAssertNil(d.overShown(tab: o.tab)) }
        }
    }

    // MARK: the block over the lanes

    func testTheBlockCoversTheLanesAndLeavesTheirEditButtons() {
        for (n, r) in rooms {
            let L = euclideousPhoneLayout(r), O = L.overPanel, V = L.overView
            XCTAssertTrue(L.lanesPanel.insetBy(dx: -eps, dy: -eps).contains(O), "\(n): in the lanes' panel")
            XCTAssertEqual(V, O.insetBy(dx: 6, dy: 6), "\(n): drawn as the box is, 6 in")
            XCTAssertEqual(O.minY, L.strips[0].minY, accuracy: eps, n); XCTAssertEqual(O.maxY, L.strips[3].maxY, accuracy: eps, n); XCTAssertEqual(O.maxX, L.strips[0].maxX, accuracy: eps, n)
            for s in L.strips {
                let p = euclideousPhoneStripParts(s, variant: .short, bar: true)
                XCTAssertEqual(O.minX, p.editHit.maxX, accuracy: eps, "\(n): it begins where the edit button's touch ends")
                XCTAssertTrue(O.intersection(p.editHit).width < eps && O.intersection(p.edit).width < eps, "\(n): the 1234 buttons are in view and work")
                for part in [p.playRiff, p.steps, p.playStack] { XCTAssertTrue(O.insetBy(dx: -eps, dy: -eps).contains(part), "\(n): the rest of the strip is under it") }
            }
            XCTAssertTrue(O.intersection(L.box).isEmpty && O.intersection(L.bar).isEmpty, "\(n): clear of the box and the grid bar")
            // the grids at its view: the panel's own layouts, as the box's grids are
            let riff = euclideousPhoneRiffPanel(box: euclideousPhoneGridPanel(view: V.size, .riff).size), inBox = euclideousPhoneRiffPanel(box: euclideousPhoneGridPanel(view: L.gridView.size, .riff).size)
            XCTAssertEqual(riff.cellW * 8 + riff.colGap * 7 + riff.labelW + R.labelGap, V.width, accuracy: eps, "\(n): RIFF fills the width")
            XCTAssertEqual(8 * riff.rowH + 7 * riff.rowGap + riff.gridToRails + riff.railsH, V.height, accuracy: eps, "\(n): RIFF fills the height")
            XCTAssertGreaterThanOrEqual(riff.rowH, 15, "\(n): a RIFF row"); XCTAssertGreaterThanOrEqual(riff.cellW, 26, "\(n): a RIFF column")
            let stack = euclideousStackGridLayout(box: euclideousPhoneGridPanel(view: V.size, .stack).size, phone: true)
            XCTAssertEqual(stack.cell(row: stack.rowCount - 1, lane: 3).maxY, V.height + R.padding, accuracy: eps, "\(n): STACK fills the height"); XCTAssertEqual(stack.cell(row: 0, lane: 3).maxX, V.width + R.padding, accuracy: eps, n)
            XCTAssertGreaterThanOrEqual(stack.rowH, 14, "\(n): a STACK row")
            let box = euclideousPhoneGridPanel(view: V.size, .velocityGate).size, both = euclideousPhoneVelGatePanel(box: box)
            for h in [EuclideousVelGateHalf.vel, .gate] {
                let one = euclideousPhoneVelGatePanel(box: box, only: h)
                XCTAssertEqual(one.halves, [h], n); XCTAssertEqual(one.only, h, n)
                XCTAssertEqual(one.halfTop(h), one.riff.gridTop, accuracy: eps, "\(n): it starts at the top"); XCTAssertEqual(one.contentBottom, box.height - R.padding, accuracy: eps, "\(n): \(h) alone fills the height, its footer last")
                XCTAssertEqual(one.cellFrame(h, column: 7, row: 1).maxX, V.width + R.padding, accuracy: eps, n)
                XCTAssertGreaterThan(one.cellH, 2 * both.cellH, "\(n): more than twice the cells' height of both together"); XCTAssertGreaterThanOrEqual(one.cellH, 34, "\(n): a cell of \(h) alone")
                // every cell takes its own touch, and no other half is there to take one
                for c in 0..<8 { for row in 1...4 {
                    let f = one.cellFrame(h, column: c, row: row), hit = euclideousVelGatePanelHit(CGPoint(x: f.midX, y: f.midY), layout: one)
                    XCTAssertEqual(hit?.half, h, n); XCTAssertEqual(hit?.column, c, n); XCTAssertEqual(hit?.level, row, n)
                } }
                XCTAssertNil(euclideousVelGatePanelHit(CGPoint(x: one.cellFrame(h, column: 0, row: 1).midX, y: one.footerTop(h) + one.footerH / 2), layout: one), "\(n): the footer takes none")
            }
            print("GOL \(n): \(L.shape.rawValue.uppercased()) block \(f(O.minX)), \(f(O.minY)), \(f(O.width)) × \(f(O.height)); view \(f(V.width)) × \(f(V.height)); a RIFF cell \(f(riff.cellW)) × \(f(riff.rowH)) (in the box \(f(inBox.cellW)) × \(f(inBox.rowH))); "
                  + "a STACK cell \(f(stack.colW)) × \(f(stack.rowH)); a VEL or GATE cell alone \(f(both.cellW)) × \(f(euclideousPhoneVelGatePanel(box: box, only: .vel).cellH)) (both together \(f(both.cellH)))")
        }
    }

    func testBothHalvesTogetherAreAsTheyWereAndFourfoldNeverHasOneAlone() {
        for box in [CGSize(width: 362, height: 372), CGSize(width: 516, height: 292), CGSize(width: 394, height: 372)] {
            let both = euclideousPhoneVelGatePanel(box: box)
            XCTAssertNil(both.only); XCTAssertEqual(both.halves, [.vel, .gate], "VEL on top")
            XCTAssertEqual(both.halfTop(.gate), both.halfTop(.vel) + both.halfH + both.halfToFooter + both.footerH + both.footerToHalf, accuracy: eps); XCTAssertEqual(both.contentBottom, both.footerTop(.gate) + both.footerH, accuracy: eps)
            for h in [EuclideousVelGateHalf.vel, .gate] {
                let f = both.cellFrame(h, column: 3, row: 2), hit = euclideousVelGatePanelHit(CGPoint(x: f.midX, y: f.midY), layout: both)
                XCTAssertEqual(hit?.half, h); XCTAssertEqual(hit?.column, 3); XCTAssertEqual(hit?.level, 2)
                XCTAssertEqual(euclideousVelGatePanelHit(CGPoint(x: f.midX, y: f.midY), layout: both, lock: h == .vel ? .gate : .vel)?.half, h == .vel ? .gate : .vel, "a drag stays in the half it began in")
            }
            XCTAssertEqual(euclideousVelGatePanelLayout(box: box, phone: true), both); XCTAssertEqual(euclideousVelGatePanelLayout(box: box, phone: true, only: .gate), euclideousPhoneVelGatePanel(box: box, only: .gate))
            // Fourfold's panel: `only` is not for it
            let fourfold = euclideousVelGatePanelLayout(box: box, phone: false)
            XCTAssertEqual(euclideousVelGatePanelLayout(box: box, phone: false, only: .vel), fourfold); XCTAssertEqual(euclideousVelGatePanelLayout(box: box, phone: false, only: .gate), fourfold); XCTAssertNil(fourfold.only)
        }
    }

    func testOnlyAPageWithTheGridBarHasTheBlock() {
        XCTAssertEqual(euclideousPhoneLayout(room(402, 874, top: 62, bottom: 34, app: true, bar: false)).overPanel, .zero, "Mini Drums' page")
        XCTAssertEqual(euclideousPhoneLayout(room(402, 874, top: 62, bottom: 34, app: true, bar: false)).overView, .zero)
        XCTAssertTrue(FourfoldProduct.miniMelodic.features.gridBar); XCTAssertFalse(FourfoldProduct.miniDrums.features.gridBar); XCTAssertFalse(FourfoldProduct.fourfold.features.gridBar)
    }

    // MARK: STACK's grid button

    func testStacksGridButtonIsAtTheEndOfTheBassRow() {
        let used = EuclideousPlayAsRowsLayout.labelW + 6 + 44 + 6 + 130      // BASS, the switch, HOLD | FIRST
        XCTAssertEqual(used, 241)
        for (n, r) in rooms {
            let L = euclideousPhoneLayout(r), rows = euclideousPlayAsRowsLayout(contentAreaH: L.view.height, fullWidth: L.view.width, grow: true, emit: false)
            let b = euclideousPhoneStackGridButton(row: CGSize(width: L.view.width, height: rows.rowHeight), used: used)
            XCTAssertEqual(b.maxX, L.view.width, accuracy: eps, "\(n): at the row's end"); XCTAssertGreaterThanOrEqual(b.minX, used + 6 - eps, "\(n): 6 clear of HOLD | FIRST")
            XCTAssertGreaterThanOrEqual(b.width, 44, n); XCTAssertLessThanOrEqual(b.width, 96, n); XCTAssertEqual(b.minY, 1, n); XCTAssertEqual(b.height, rows.rowHeight - 2, accuracy: eps, n)
            XCTAssertGreaterThanOrEqual(b.height, 26, "\(n): as tall as HOLD | FIRST")
            XCTAssertGreaterThanOrEqual(b.width, EuclideousPhoneBarPicture.size.width * EuclideousPhoneOverMetrics.pictureScale + 12, "\(n): the picture has room")
            print("GOL \(n): STACK's grid button \(f(b.minX)), \(f(b.minY)), \(f(b.width)) × \(f(b.height)) in a row \(f(L.view.width)) × \(f(rows.rowHeight))")
        }
        XCTAssertEqual(euclideousPhoneStackGridButton(row: CGSize(width: 346, height: 35), used: used), CGRect(x: 250, y: 1, width: 96, height: 33))
        XCTAssertEqual(euclideousPhoneStackGridButton(row: CGSize(width: 319, height: 35), used: used).width, 72, "the smallest UPRIGHT page")
        XCTAssertEqual(EuclideousPhoneOverMetrics.openBorder, 1); XCTAssertEqual(EuclideousPhoneOverMetrics.buttonRadius, 6, "the VELOCITY tab's grid button's look")
    }
}
