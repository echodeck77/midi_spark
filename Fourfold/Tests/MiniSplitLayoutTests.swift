//  MiniSplitLayoutTests.swift
//  MINI SPLIT (ferry 2026-12-31, `Docs/ferry-mini-split.md`) §2 to §4, §7 and tests 6 to 9: Mini Melodic's page with one row of eight tabs. The frames of 2.14 (`euclideousPhoneSplitLayout`), the tab bar's cells, and
//  every way in and out of a tab, an open lane and the key and the chords (`EuclideousPhoneSplit`). The numbers are 34 wide at every size (Paul's pick of 30 December; the ferry's table has 22 on a phone), so an open
//  lane's view is 12 narrower than 2.14's on a phone. The printed lines (SPLIT …) are the sizes for the report.

import XCTest

final class MiniSplitLayoutTests: XCTestCase {
    private typealias S = EuclideousPhoneSplitMetrics
    private let eps: CGFloat = 0.001
    private func f(_ v: CGFloat) -> String { let r = (v * 100).rounded() / 100; return r == r.rounded() ? "\(Int(r))" : "\(r)" }
    private func room(_ w: CGFloat, _ h: CGFloat, top: CGFloat = 0, bottom: CGFloat = 0, side: CGFloat = 0, app: Bool) -> EuclideousPhoneRoom {
        EuclideousPhoneRoom(size: CGSize(width: w - 2 * side, height: h - top - bottom), insetLeading: side > 0, insetTrailing: side > 0, app: app, key: true, bar: true, split: true)
    }
    private func r(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x, y: y, width: w, height: h) }

    // MARK: 2.14

    func testTheDrawnSizes() {
        // (name, room, shape, transport, header's row, lanes panel, box, tab bar, a strip's height, the box's view), in the room's own points (the table's less its safe area)
        let table: [(String, EuclideousPhoneRoom, EuclideousPhoneShape, CGRect, CGRect, CGRect, CGRect, CGRect, CGFloat, CGSize)] = [
            ("UPRIGHT in AUM 370 × 689", room(370, 689, bottom: 18, app: false), .upright, .zero, r(6, 6, 358, 44), r(6, 56, 358, 240), r(6, 302, 358, 319), r(6, 627, 358, 38), 55.75, CGSize(width: 346, height: 307)),
            ("UPRIGHT in AUM 522 × 782", room(522, 782, app: false), .upright, .zero, r(6, 6, 510, 44), r(6, 56, 510, 287), r(6, 349, 510, 383), r(6, 738, 510, 38), 67.5, CGSize(width: 498, height: 371)),
            ("UPRIGHT app 402 × 874", room(402, 874, top: 62, bottom: 34, app: true), .upright, r(6, 6, 390, 44), r(6, 56, 390, 44), r(6, 106, 390, 264), r(6, 376, 390, 352), r(6, 734, 390, 38), 61.75, CGSize(width: 378, height: 340)),
            ("SIDE app 874 × 402", room(874, 402, top: 20, bottom: 20, side: 62, app: true), .side, r(0, 6, 372, 44), r(0, 56, 372, 44), r(0, 106, 372, 250), r(378, 6, 372, 306), r(378, 318, 372, 38), 58.25, CGSize(width: 360, height: 294)),
            ("STRIP 1194 × 270", room(1194, 270, app: false), .strip, .zero, r(4, 4, 600, 44), r(4, 52, 600, 214), r(608, 4, 512, 262), r(1124, 4, 66, 262), 49.25, CGSize(width: 500, height: 250))]
        for (n, room, shape, transport, header, panel, box, bar, strip, view) in table {
            let L = euclideousPhoneLayout(room)
            XCTAssertTrue(L.split, n); XCTAssertEqual(L.shape, shape, n); XCTAssertEqual(L.scale, 1, n); XCTAssertEqual(L.variant, .short, n)
            XCTAssertEqual(L.transport, transport, n); XCTAssertEqual(L.lanesPanel, panel, n); XCTAssertEqual(L.box, box, n); XCTAssertEqual(L.bar, bar, n)
            XCTAssertEqual(L.settings.minX, header.minX, accuracy: eps, n); XCTAssertEqual(L.stackMaster.maxX, header.maxX, accuracy: eps, n)
            for h in L.header { XCTAssertEqual(h.minY, header.minY, accuracy: eps, n); XCTAssertEqual(h.height, 44, n) }
            XCTAssertEqual(L.strips[0].height, strip, accuracy: eps, n); XCTAssertEqual(L.view.size.width, view.width, accuracy: eps, n); XCTAssertEqual(L.view.size.height, view.height, accuracy: eps, n)
            XCTAssertEqual(L.view, L.box.insetBy(dx: 6, dy: 6), n); XCTAssertEqual(L.gridView, L.view, n); XCTAssertEqual(L.tabs, .zero, "\(n): the lane tabs' own row is gone")
            // the tab bar: eight equal cells
            let cells = euclideousPhoneSplitTabs(size: L.bar.size, shape: L.shape)
            XCTAssertEqual(cells.count, 8, n)
            for (i, c) in cells.enumerated() {
                XCTAssertEqual(c.hit.size, shape == .strip ? CGSize(width: 66, height: 262.0 / 8) : CGSize(width: L.bar.width / 8, height: 38), n)
                XCTAssertEqual(c.fill, c.hit.insetBy(dx: 1.5, dy: 2.5), n); if i > 0 { XCTAssertEqual(shape == .strip ? c.hit.minY : c.hit.minX, shape == .strip ? cells[i - 1].hit.maxY : cells[i - 1].hit.maxX, accuracy: eps, n) }
            }
            // an open lane: from 5 after the numbers to the panel's padding on the other three sides
            let p = euclideousPhoneStripParts(L.strips[0], variant: .short, bar: true), O = L.openLane
            XCTAssertEqual(O.minX, p.edit.maxX + 5, accuracy: eps, n); XCTAssertEqual(O.maxX, L.lanesPanel.maxX - 4, accuracy: eps, n); XCTAssertEqual(O.minY, L.lanesPanel.minY + 4, accuracy: eps, n); XCTAssertEqual(O.maxY, L.lanesPanel.maxY - 4, accuracy: eps, n)
            XCTAssertEqual(L.openView, O.insetBy(dx: 6, dy: 6), n); XCTAssertEqual(p.edit.width, 34, "\(n): the numbers are 34 wide at every size")
            // nothing overlaps, everything is in the room
            let blocks = [L.transport, CGRect(x: L.settings.minX, y: L.settings.minY, width: L.stackMaster.maxX - L.settings.minX, height: 44), L.lanesPanel, L.box, L.bar].filter { $0 != .zero }
            for (i, a) in blocks.enumerated() { XCTAssertTrue(CGRect(origin: .zero, size: L.size).insetBy(dx: -eps, dy: -eps).contains(a), "\(n): \(a)"); for b in blocks[(i + 1)...] { XCTAssertTrue(a.intersection(b).isEmpty, "\(n): \(a) and \(b)") } }
            print("SPLIT \(n): \(L.shape.rawValue.uppercased()) panel \(f(L.lanesPanel.width)) × \(f(L.lanesPanel.height)), box \(f(L.box.width)) × \(f(L.box.height)), a tab \(f(cells[0].hit.width)) × \(f(cells[0].hit.height)), a strip \(f(L.strips[0].height)), "
                  + "an open lane's view \(f(L.openView.width)) × \(f(L.openView.height)), the box's view \(f(L.view.width)) × \(f(L.view.height))")
        }
    }

    // MARK: 2.3, 2.6 the shares and the smallest sizes

    func testTheSharesTheLimitsAndTheSmallestSizes() {
        XCTAssertEqual(euclideousPhoneMinSize(.upright, app: false, bar: true, split: true), CGSize(width: 343, height: 618)); XCTAssertEqual(euclideousPhoneMinSize(.upright, app: true, bar: true, split: true), CGSize(width: 343, height: 668))
        XCTAssertEqual(euclideousPhoneMinSize(.side, app: false, bar: true, split: true), CGSize(width: 666, height: 318)); XCTAssertEqual(euclideousPhoneMinSize(.strip, app: false, bar: true, split: true), CGSize(width: 786, height: 249))
        // at its smallest each shape is whole at scale 1: strips of 50 (UPRIGHT) and 44 (STRIP), SIDE's view 250
        let up = euclideousPhoneLayout(room(343, 618, app: false)); XCTAssertEqual(up.scale, 1); XCTAssertEqual(up.shape, .upright); XCTAssertEqual(up.strips[0].height, 50, accuracy: eps); XCTAssertEqual(up.lanesPanel.width, 331)
        let side = euclideousPhoneLayout(room(666, 318, app: false)); XCTAssertEqual(side.scale, 1); XCTAssertEqual(side.shape, .side); XCTAssertEqual(side.view.height, 250, accuracy: eps); XCTAssertEqual(side.box.width, 324, accuracy: eps)
        let strip = euclideousPhoneLayout(room(786, 249, app: false)); XCTAssertEqual(strip.scale, 1); XCTAssertEqual(strip.shape, .strip); XCTAssertEqual(strip.strips[0].height, 44, accuracy: eps); XCTAssertEqual(strip.view.width, 346, accuracy: eps); XCTAssertEqual(strip.lanesPanel.width, 346, accuracy: eps)
        XCTAssertEqual(euclideousPhoneLayout(room(800, 317, app: false)).shape, .strip, "a plug-in window in which SIDE would leave the box's view under 250"); XCTAssertEqual(euclideousPhoneLayout(room(800, 318, app: false)).shape, .side)
        // under a shape's smallest the page is scaled (the Minis ferry's 3.7)
        let small = euclideousPhoneLayout(room(320, 568, app: false)); XCTAssertLessThan(small.scale, 1); XCTAssertEqual(small.size.height, 618, accuracy: 0.5); XCTAssertGreaterThanOrEqual(small.size.width, 343)
        // UPRIGHT: 3 to 4, the panel a whole point, never over 401, the box never over 600
        for h in stride(from: CGFloat(618), through: 1113, by: 7.5) {
            let L = euclideousPhoneLayout(room(430, h, app: false)), left = h - 112
            XCTAssertEqual(L.scale, 1, "\(h)"); XCTAssertEqual(L.lanesPanel.height, min(401, (left * 3 / 7).rounded()), "\(h)"); XCTAssertEqual(L.lanesPanel.height + L.box.height, min(left, L.lanesPanel.height + 600), accuracy: eps, "\(h)")
            XCTAssertLessThanOrEqual(L.box.height, 600); XCTAssertEqual(L.bar.maxY, h - 6, accuracy: eps, "\(h): the tab bar is at the foot")
        }
        XCTAssertEqual(euclideousPhoneFullSize(.upright, split: true), CGSize(width: 612, height: 1113)); XCTAssertEqual(euclideousPhoneFullSize(.side, split: true), CGSize(width: 1218, height: 463))
        // BIG ROOMS: past its full size the page is drawn larger and still fills the room (AUM on an iPad, 834 × 1100 and 834 × 777; a full-screen iPad)
        for (w, h, app) in [(CGFloat(834), CGFloat(1100), false), (834, 777, false), (1366, 1024, false), (1024, 1366, true), (1194, 834, true)] {
            let L = euclideousPhoneLayout(room(w, h, app: app)), n = "\(Int(w)) × \(Int(h))"
            XCTAssertGreaterThan(L.scale, 1, n); XCTAssertTrue(CGRect(origin: .zero, size: L.size).insetBy(dx: -eps, dy: -eps).contains(L.bar) && CGRect(origin: .zero, size: L.size).insetBy(dx: -eps, dy: -eps).contains(L.lanesPanel), n)
            if L.shape == .side { XCTAssertLessThanOrEqual(L.box.height + 6 + L.bar.height, L.lanesPanel.maxY - (L.transport == .zero ? L.settings.minY : L.transport.minY) + eps, "\(n): the box and the tab bar are never taller than the leading column") }
            print("SPLIT big \(n)\(app ? " app" : ""): \(L.shape.rawValue.uppercased()) at \(f(L.scale)), page \(f(L.size.width)) × \(f(L.size.height)), panel \(f(L.lanesPanel.height)), box \(f(L.box.width)) × \(f(L.box.height)), a strip \(f(L.strips[0].height))")
        }
        // Mini Drums' page and the grid bar's page are as they were: the split is its own function
        var drums = room(402, 874, top: 62, bottom: 34, app: true); drums.split = false; drums.bar = false; drums.key = false
        XCTAssertFalse(euclideousPhoneLayout(drums).split); XCTAssertEqual(euclideousPhoneLayout(drums).openLane, .zero)
        XCTAssertTrue(FourfoldProduct.miniMelodic.features.split); XCTAssertFalse(FourfoldProduct.miniDrums.features.split); XCTAssertFalse(FourfoldProduct.fourfold.features.split)
        XCTAssertFalse(FourfoldProduct.miniMelodic.features.gridsOverLanes, "the split puts a lane beside its grid: Mini Melodic's grids over the lanes go"); XCTAssertTrue(FourfoldProduct.miniDrums.features.gridsOverLanes)
    }

    // MARK: 2.10 to 2.12, 3.2, 3.3, 7.2 every way in and out

    func testTabsNumbersAndTheKey() {
        typealias T = EuclideousPhoneTab
        var s = EuclideousPhoneSplit()
        XCTAssertEqual(s.tab, .riff); XCTAssertEqual(s.lane, 0); XCTAssertNil(s.openLane); XCTAssertEqual(s.spoken, "Riff grid", "2.12: first launch opens on RIFF with the four lanes, lane 1 chosen")
        XCTAssertEqual(T.allCases.map(\.label), ["EUCLID", "RIFF", "STACK", "VEL", "GATE", "RESETS", "FILL", "OUT"]); XCTAssertEqual(T.allCases.map(\.spoken), ["Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill", "Outputs"])
        XCTAssertEqual(T.allCases.filter(\.grid), [.riff, .stack, .vel, .gate]); XCTAssertEqual(T.allCases.map(\.laneTab), [.rhythm, .riff, .notes, .velocity, .gate, .resets, .fill, nil])
        XCTAssertEqual(T.allCases.map(\.phoneGrid), [nil, .riff, .stack, .velocityGate, .velocityGate, nil, nil, .out]); XCTAssertEqual(T.allCases.map(\.half), [nil, nil, nil, .vel, .gate, nil, nil, nil])
        // 3.2 on a grid tab a number opens that lane; the open lane's own number closes it
        s.tapNumber(1); XCTAssertEqual(s.openLane, 1); XCTAssertEqual(s.lane, 1); XCTAssertEqual(s.spoken, "Lane 2, riff"); XCTAssertEqual(s.litNumber(covered: false), 1)
        s.tapNumber(3); XCTAssertEqual(s.openLane, 3, "another number: that lane"); s.tapNumber(3); XCTAssertNil(s.openLane); XCTAssertEqual(s.lane, 3, "closed, it is still the chosen one"); XCTAssertNil(s.litNumber(covered: false))
        // 3.3 "open" is one value for the four grid tabs: with lane 2 open on RIFF, a tap on STACK shows lane 2's stack settings
        s.tapNumber(1)
        for t in [T.stack, .vel, .gate, .riff] { s.tapTab(t); XCTAssertEqual(s.tab, t); XCTAssertEqual(s.openLane, 1, "\(t)") }
        XCTAssertEqual({ var t = s; t.tapTab(.stack); return t.spoken }(), "Lane 2, stack")
        // the other four don't show it and don't change it
        for t in [T.euclid, .resets, .fill] { s.tapTab(t); XCTAssertNil(s.openLane, "\(t)"); XCTAssertEqual(s.chosenLane, 1); XCTAssertEqual(s.litNumber(covered: false), 1); XCTAssertEqual(s.spoken, "Lane 2, \(t.spoken)")
            s.tapNumber(1); XCTAssertEqual(s.lane, 1, "on the chosen lane's own number it does nothing"); s.tapTab(t); XCTAssertEqual(s.tab, t, "the lit tab does nothing with no lane open") }
        s.tapNumber(2); XCTAssertEqual(s.chosenLane, 2, "on FILL a number chooses the lane"); s.tapTab(.gate); XCTAssertEqual(s.openLane, 2, "back on a grid tab the chosen lane is open again")
        // 2.10 the lit tab closes an open lane
        s.tapTab(.gate); XCTAssertNil(s.openLane); XCTAssertEqual(s.tab, .gate); s.tapTab(.gate); XCTAssertNil(s.openLane); XCTAssertEqual(s.spoken, "Gate grid")
        // OUT: the four lanes, none picked out; a number goes to EUCLID with that lane chosen
        s.tapNumber(2); s.tapTab(.out); XCTAssertNil(s.openLane); XCTAssertNil(s.chosenLane); XCTAssertNil(s.litNumber(covered: false)); XCTAssertEqual(s.spoken, "Outputs")
        s.tapNumber(0); XCTAssertEqual(s.tab, .euclid); XCTAssertEqual(s.chosenLane, 0); s.tapTab(.riff); XCTAssertEqual(s.openLane, 0, "…and the lane that was open is open again")
        // 7.2 the key and the chords: no tab lit; a second tap brings back the tab and the open lane as they were; a tab closes them and shows that tab
        s.tapKey(); XCTAssertTrue(s.key); XCTAssertNil(s.litTab(covered: false)); XCTAssertNil(s.openLane); XCTAssertNil(s.litNumber(covered: false)); XCTAssertEqual(s.spoken, "Key and chords")
        s.tapNumber(3); XCTAssertEqual(s.lane, 0, "the numbers are under them")
        s.tapKey(); XCTAssertEqual(s.tab, .riff); XCTAssertEqual(s.openLane, 0); XCTAssertEqual(s.litTab(covered: false), .riff)
        s.tapKey(); s.tapTab(.riff); XCTAssertFalse(s.key); XCTAssertEqual(s.openLane, 0, "the tab that was lit: back as it was, the lane still open"); s.tapKey(); s.tapTab(.fill); XCTAssertFalse(s.key); XCTAssertEqual(s.tab, .fill)
        // 2.11 LOAD or settings: no tab lit, no lane picked out
        XCTAssertNil(s.litTab(covered: true)); XCTAssertNil(s.litNumber(covered: true)); XCTAssertEqual(s.litTab(covered: false), .fill)
    }

    /// Test 9: from every state, every tap ends where the rules say, and the state is always one the page can draw.
    func testFromEveryState() {
        let moves: [(String, (inout EuclideousPhoneSplit) -> Void)] = EuclideousPhoneTab.allCases.map { t in ("tab \(t)", { $0.tapTab(t) }) } + (0..<4).map { n in ("number \(n + 1)", { $0.tapNumber(n) }) } + [("key", { $0.tapKey() }), ("close key", { $0.closeKey() })]
        var states = [EuclideousPhoneSplit()], seen = states
        while let s = states.popLast() { for (_, move) in moves { var t = s; move(&t); if !seen.contains(t) { seen.append(t); states.append(t) } } }
        XCTAssertEqual(seen.count, 8 * 4 * 2 * 2, "eight tabs, four lanes, open or not, the key and the chords or not")
        for s in seen {
            XCTAssertTrue((0..<4).contains(s.lane))
            if let o = s.openLane { XCTAssertTrue(s.tab.grid && !s.key); XCTAssertEqual(o, s.lane); XCTAssertNil(s.chosenLane) }
            if s.chosenLane != nil { XCTAssertTrue([.euclid, .resets, .fill].contains(s.tab)) }
            XCTAssertEqual(s.bodyLane != nil, !s.key && (s.openLane != nil || [.euclid, .resets, .fill].contains(s.tab)))
            for t in EuclideousPhoneTab.allCases {
                var a = s; a.tapTab(t)
                XCTAssertEqual(a.tab, t); XCTAssertFalse(a.key); XCTAssertEqual(a.lane, s.lane, "a tab never changes the chosen lane")
                XCTAssertEqual(a.open, s.key ? s.open : (t == s.tab && t.grid ? false : s.open), "only the lit grid tab closes the lane")
            }
            for n in 0..<4 {
                var a = s; a.tapNumber(n)
                if s.key { XCTAssertEqual(a, s) } else if s.tab == .out { XCTAssertEqual(a.tab, .euclid); XCTAssertEqual(a.lane, n); XCTAssertEqual(a.open, s.open) }
                else if s.tab.grid { XCTAssertEqual(a.tab, s.tab); XCTAssertEqual(a.openLane, s.openLane == n ? nil : n); XCTAssertEqual(a.lane, n) }
                else { XCTAssertEqual(a.tab, s.tab); XCTAssertEqual(a.lane, n); XCTAssertEqual(a.open, s.open) }
            }
            var k = s; k.tapKey(); k.tapKey(); XCTAssertEqual(k, s, "the key button twice: as it was")
        }
    }
}
