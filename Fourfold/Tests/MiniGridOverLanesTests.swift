//  MiniGridOverLanesTests.swift
//  GRIDS OVER THE LANES (Paul 2026-12-30): in Mini Melodic a lane's RIFF, STACK, VELOCITY or GATE tab can show its grid over the lanes (`PhoneLayout.swift`: `EuclideousPhoneOver`, `EuclideousPhoneBox.over`,
//  `EuclideousPhoneLayout.overPanel`). His rules, word for word: "When switching lane level tabs the new overlays should close. When switching between lanes with the 1234 buttons, the new grid overlays should remain in
//  place. When switching one of the main tabs it should close the overlay." The printed lines (GOL …) are the sizes for the log.
//  Mini Drums since "Same in mini drums, please" the same day: KIT (the `.stack` grid), VELOCITY and GATE, on its own page (no grid bar, TALL strips where there is room).

import XCTest

final class MiniGridOverLanesTests: XCTestCase {
    private typealias M = EuclideousPhoneMetrics
    private typealias R = EuclideousRiffPanelMetrics
    private let eps: CGFloat = 0.001
    /// Mini Melodic's page as it was on 30 December: the grid bar, and the grids over the lanes. Since MINI SPLIT (2026-12-31) Mini Melodic has the split instead, which puts a lane beside its grid; the grid bar's page is
    /// hidden, not deleted, and these tests keep its rules. Mini Drums has its grids over the lanes still.
    private static let barPage: FourfoldFeatures = { var f = FourfoldFeatures.miniMelodic; f.split = false; f.gridsOverLanes = true; return f }()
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
        XCTAssertEqual(EuclideousPhoneOver.allCases.map { $0.spoken(drum: true) }, ["Riff grid", "Kit grid", "Velocity grid", "Gate grid"], "in DRUM the STACK grid is the KIT grid")
        XCTAssertEqual(EuclideousPhoneOver.allCases.map { $0.tab(drum: false) }, [.riff, .notes, .velocity, .gate]); XCTAssertEqual(EuclideousPhoneOver.allCases.map { $0.tab(drum: true) }, [nil, .notes, .riff, .gate], "DRUM's VELOCITY is the tab MELODIC calls RIFF, and it has no riff grid")
        let drumTabs = euclideousLaneStripOrder(drum: true, features: .drumsBeforeTheSplit)
        XCTAssertEqual(drumTabs.map { $0.label(drum: true) }, ["POOL", "EUCLID", "KIT", "VELOCITY", "GATE", "RESETS", "FILL"]); XCTAssertEqual(drumTabs[2...4].map { $0 }, [.notes, .riff, .gate])
        XCTAssertEqual(Set(EuclideousPhoneOver.allCases.map(\.rawValue)).count, 4, "the views' identifiers")
    }

    func testTheGridStaysOverALaneChangeAndGoesWithATabAGridButtonOrTheKey() {
        var b = EuclideousPhoneBox(features: Self.barPage, drums: false)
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
        var states = [EuclideousPhoneBox(features: Self.barPage, drums: false)], seen = states
        while let s = states.popLast() { for move in moves { var t = s; move(&t); if !seen.contains(t) { seen.append(t); states.append(t) } } }
        XCTAssertEqual(seen.count, 4 * (1 + 4) * 2 + 4 * 4 * 4, "as before (four grids, a lane or none, the key open or not), and with a lane and no key one of four grids over the lanes")
        for s in seen {
            if s.over != nil { XCTAssertNotNil(s.lane); XCTAssertFalse(s.key) }
            for t in EuclideousPageTab.allCases { XCTAssertEqual(s.overShown(tab: t), s.over?.tab == t ? s.over : nil) }
            XCTAssertEqual(s.lit(covered: false, showing: s.grid), s.key ? .key : s.lane.map { .lane($0) } ?? .grid(s.grid), "what is lit does not know of it")
        }
        // Fourfold has none
        var d = EuclideousPhoneBox(product: .fourfold); d.tapEdit(0)
        for o in EuclideousPhoneOver.allCases { d.tapOver(o); XCTAssertNil(d.over); d.setOver(o); XCTAssertNil(d.over); XCTAssertNil(d.overShown(tab: o.tab)) }
        XCTAssertFalse(FourfoldProduct.miniMelodic.features.gridsOverLanes, "MINI SPLIT: the split has taken their place"); XCTAssertFalse(FourfoldProduct.miniDrums.features.gridsOverLanes, "and Mini Drums' (2027-01-01)"); XCTAssertFalse(FourfoldProduct.fourfold.features.gridsOverLanes)
        XCTAssertFalse(d.overs); XCTAssertTrue(EuclideousPhoneBox(features: .drumsBeforeTheSplit, drums: true).overs); XCTAssertTrue(EuclideousPhoneBox(features: Self.barPage, drums: false).overs)
    }

    // MARK: Mini Drums ("Same in mini drums, please")

    /// Its page has no grid bar: the grids' tabs are in the box until a lane is, and the lit lane's own button goes back to them.
    func testMiniDrumsTheSameRulesOnItsOwnPage() {
        var b = EuclideousPhoneBox(features: .drumsBeforeTheSplit, drums: true)
        XCTAssertFalse(b.bar)
        b.tapOver(.stack); XCTAssertNil(b.over, "the box shows a grid: there is no lane tab")
        b.tapEdit(1)
        b.tapOver(.stack); XCTAssertEqual(b.over, .stack); XCTAssertEqual(b.overShown(tab: .notes, drum: true), .stack, "KIT's tab is .notes, its grid .stack")
        b.tapOver(.stack); XCTAssertNil(b.over, "a second tap takes it away")
        b.tapOver(.stack)
        // "When switching between lanes with the 1234 buttons, the new grid overlays should remain in place."
        for n in [0, 3, 2, 1] { b.tapEdit(n); XCTAssertEqual(b.over, .stack, "lane \(n + 1)"); XCTAssertEqual(b.lane, n) }
        // "When switching lane level tabs the new overlays should close."
        for t in EuclideousPageTab.allCases where t != .notes { XCTAssertNil(b.overShown(tab: t, drum: true), "\(t)") }
        // the lit lane's own button: back to the grids (as built), and the grid over the lanes goes with the lane
        b.tapEdit(1); XCTAssertNil(b.lane); XCTAssertNil(b.over)
        b.tapEdit(1); XCTAssertNil(b.over, "and it is not there when the lane comes back")
        // "When switching one of the main tabs it should close the overlay.": with a lane in the box the grids' tabs are not on the page; whatever picks a grid takes it away all the same
        for g in EuclideousPhoneGrid.list(drum: true) { var t = b; t.setOver(.vel); XCTAssertEqual(t.over, .vel); t.tapGrid(g); XCTAssertNil(t.over, "\(g)") }
        b.setOver(.gate); XCTAssertEqual(b.overShown(tab: .gate, drum: true), .gate); XCTAssertNil(b.overShown(tab: .riff, drum: true)); XCTAssertEqual(b.spoken, "Lane 2"); XCTAssertEqual(b.edited, 1)
        b.setOver(.vel); XCTAssertEqual(b.overShown(tab: .riff, drum: true), .vel, "DRUM's VELOCITY tab"); XCTAssertNil(b.overShown(tab: .velocity, drum: true)); XCTAssertNil(b.overShown(tab: .gate, drum: true))
        b.setOver(.riff); XCTAssertNil(b.overShown(tab: .riff, drum: true), "DRUM has no riff grid: nothing shows one")
        // every state it can reach
        let moves: [(inout EuclideousPhoneBox) -> Void] = [{ $0.setOver(nil) }] + (0..<4).map { n in { $0.tapEdit(n) } } + EuclideousPhoneGrid.list(drum: true).map { g in { $0.tapGrid(g) } }
            + [EuclideousPhoneOver.stack, .vel, .gate].flatMap { o in [{ $0.tapOver(o) }, { $0.setOver(o) }] as [(inout EuclideousPhoneBox) -> Void] }
        var states = [EuclideousPhoneBox(features: .drumsBeforeTheSplit, drums: true)], seen = states
        while let s = states.popLast() { for move in moves { var t = s; move(&t); if !seen.contains(t) { seen.append(t); states.append(t) } } }
        XCTAssertEqual(seen.count, 3 * (1 + 4) + 3 * 4 * 3, "three grids and a lane or none, as before; with a lane one of three grids over the lanes")
        for s in seen { if s.over != nil { XCTAssertNotNil(s.lane) }; for t in EuclideousPageTab.allCases { XCTAssertEqual(s.overShown(tab: t, drum: true), s.over?.tab(drum: true) == t ? s.over : nil) } }
    }

    private var drumRooms: [(String, EuclideousPhoneRoom)] {
        func r(_ w: CGFloat, _ h: CGFloat, top: CGFloat = 0, bottom: CGFloat = 0, side: CGFloat = 0, app: Bool) -> EuclideousPhoneRoom {
            EuclideousPhoneRoom(size: CGSize(width: w - 2 * side, height: h - top - bottom), insetLeading: side > 0, insetTrailing: side > 0, app: app, key: false, bar: false)
        }
        return [("UPRIGHT in AUM 370 × 689", r(370, 689, app: false)), ("UPRIGHT in AUM 370 × 671", r(370, 689, bottom: 18, app: false)), ("UPRIGHT in AUM 355 × 657", r(355, 657, bottom: 18, app: false)),
                ("UPRIGHT app 402 × 874", r(402, 874, top: 62, bottom: 34, app: true)), ("SIDE app 874 × 402", r(874, 402, bottom: 20, side: 62, app: true)), ("STRIP 1194 × 270", r(1194, 270, app: false)),
                ("UPRIGHT smallest 372 × 593", r(372, 593, app: false)), ("STRIP smallest 834 × 270", r(834, 270, app: false)), ("UPRIGHT app 375 × 667", r(375, 667, top: 20, app: true)),
                ("UPRIGHT plug-in 744 × 1133", r(744, 1133, top: 24, bottom: 20, app: false)), ("SIDE plug-in 1366 × 1024", r(1366, 1024, top: 24, bottom: 20, app: false))]
    }

    func testMiniDrumsTheBlockCoversTheLanesAndLeavesTheirEditButtons() {
        var variants = Set<EuclideousPhoneVariant>()
        for (n, r) in drumRooms {
            let L = euclideousPhoneLayout(r), O = L.overPanel, V = L.overView
            variants.insert(L.variant)
            XCTAssertEqual(L.bar, .zero, n)
            XCTAssertTrue(L.lanesPanel.insetBy(dx: -eps, dy: -eps).contains(O), "\(n): in the lanes' panel")
            XCTAssertEqual(V, O.insetBy(dx: 6, dy: 6), "\(n): drawn as the box is, 6 in")
            XCTAssertEqual(O.minY, L.strips[0].minY, accuracy: eps, n); XCTAssertEqual(O.maxY, L.strips[3].maxY, accuracy: eps, n); XCTAssertEqual(O.maxX, L.strips[0].maxX, accuracy: eps, n)
            for s in L.strips {
                let p = euclideousPhoneStripParts(s, variant: L.variant)
                XCTAssertEqual(O.minX, p.editHit.maxX, accuracy: eps, "\(n): it begins where the edit button's touch ends")
                XCTAssertTrue(O.intersection(p.editHit).width < eps && O.intersection(p.edit).width < eps, "\(n): the 1234 buttons are in view and work")
                // TALL: PLAY DRUM stands over the edit button in its column, and stays; the steps, the count and PLAY KIT are under the block. SHORT: all but the edit button is
                if L.variant == .tall { XCTAssertTrue(O.intersection(p.playRiff).width < eps, "\(n): PLAY DRUM stays") }
                for part in (L.variant == .tall ? [p.steps, p.count, p.playStack] : [p.playRiff, p.steps, p.playStack]) { XCTAssertTrue(O.insetBy(dx: -eps, dy: -eps).contains(part), "\(n): the rest of the strip is under it") }
            }
            XCTAssertTrue(O.intersection(L.box).isEmpty, "\(n): clear of the box")
            let stack = euclideousStackGridLayout(box: euclideousPhoneGridPanel(view: V.size, .stack).size, phone: true)
            XCTAssertEqual(stack.cell(row: stack.rowCount - 1, lane: 3).maxY, V.height + R.padding, accuracy: eps, "\(n): KIT fills the height"); XCTAssertEqual(stack.cell(row: 0, lane: 3).maxX, V.width + R.padding, accuracy: eps, n)
            XCTAssertGreaterThanOrEqual(stack.rowH, 14, "\(n): a KIT row")
            let box = euclideousPhoneGridPanel(view: V.size, .velocityGate).size, both = euclideousPhoneVelGatePanel(box: box)
            for h in [EuclideousVelGateHalf.vel, .gate] {
                let one = euclideousPhoneVelGatePanel(box: box, only: h)
                XCTAssertEqual(one.contentBottom, box.height - R.padding, accuracy: eps, "\(n): \(h) alone fills the height"); XCTAssertEqual(one.cellFrame(h, column: 7, row: 1).maxX, V.width + R.padding, accuracy: eps, n)
                XCTAssertGreaterThan(one.cellH, 2 * both.cellH, n); XCTAssertGreaterThanOrEqual(one.cellH, 34, "\(n): a cell of \(h) alone")
            }
            print("GOL DRUMS \(n): \(L.shape.rawValue.uppercased()) \(L.variant) block \(f(O.minX)), \(f(O.minY)), \(f(O.width)) × \(f(O.height)); view \(f(V.width)) × \(f(V.height)); "
                  + "a KIT cell \(f(stack.colW)) × \(f(stack.rowH)); a VEL or GATE cell alone \(f(both.cellW)) × \(f(euclideousPhoneVelGatePanel(box: box, only: .vel).cellH)) (both together \(f(both.cellH)))")
        }
        XCTAssertEqual(variants, [.tall, .short], "both kinds of strip are among the sizes")
    }

    func testKitsGridButtonIsAtTheEndOfTheSwitchsRow() {
        for (n, r) in drumRooms {
            let L = euclideousPhoneLayout(r)
            for subs in [false, true] {
                let with = euclideousKitCardLayout(width: L.view.width, height: L.view.height, subOptions: subs, grow: true, gridButton: true), without = euclideousKitCardLayout(width: L.view.width, height: L.view.height, subOptions: subs, grow: true, gridButton: false)
                let b = with.gridButton, row = with.rows[0]
                XCTAssertEqual(b, euclideousPhoneKitGridButton(row: row), n)
                XCTAssertEqual(b.maxX, row.maxX, accuracy: eps, "\(n): at the row's end"); XCTAssertEqual(b.minY, row.minY + 1, accuracy: eps, n); XCTAssertEqual(b.height, row.height - 2, accuracy: eps, n)
                XCTAssertGreaterThanOrEqual(b.width, 44, n); XCTAssertLessThanOrEqual(b.width, 96, n); XCTAssertGreaterThanOrEqual(b.height, 30, n)
                XCTAssertGreaterThanOrEqual(b.width, EuclideousPhoneBarPicture.size.width * EuclideousPhoneOverMetrics.pictureScale + 12, "\(n): the picture has room")
                XCTAssertEqual(with.switchFrame.maxX, b.minX - 6, accuracy: eps, "\(n): the switch ends 6 before it"); XCTAssertEqual(with.switchFrame.minX, 0, n); XCTAssertGreaterThanOrEqual(with.switchFrame.width, 2 * 100, "\(n): SWAP and LAYER keep 100 each")
                // nothing else on the card moves
                var same = with; same.gridButton = .zero; same.switchFrame = without.switchFrame
                XCTAssertEqual(same, without, n); XCTAssertEqual(without.gridButton, .zero); XCTAssertEqual(without.switchFrame.width, L.view.width, accuracy: eps, n)
                if !subs { print("GOL DRUMS \(n): KIT's grid button \(f(b.minX)), \(f(b.minY)), \(f(b.width)) × \(f(b.height)); the switch \(f(with.switchFrame.width)) × \(f(with.switchFrame.height)) in a row \(f(row.width)) × \(f(row.height))") }
            }
        }
        // Fourfold's KIT card has none (these tests are Fourfold's build)
        let fourfold = euclideousKitCardLayout(width: 360.67, height: 233, subOptions: false)
        XCTAssertEqual(fourfold.gridButton, .zero); XCTAssertEqual(fourfold.switchFrame.width, 360.67, accuracy: eps)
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

    func testBothPagesHaveTheBlock() {
        for bar in [true, false] {
            let L = euclideousPhoneLayout(room(402, 874, top: 62, bottom: 34, app: true, bar: bar))
            XCTAssertNotEqual(L.overPanel, .zero); XCTAssertEqual(L.overView, L.overPanel.insetBy(dx: 6, dy: 6)); XCTAssertEqual(L.bar == .zero, !bar)
        }
        XCTAssertTrue(FourfoldProduct.miniMelodic.features.gridBar); XCTAssertTrue(FourfoldProduct.miniDrums.features.gridBar, "since its split"); XCTAssertFalse(FourfoldProduct.fourfold.features.gridBar)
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
