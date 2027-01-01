//  MiniSplitLayoutTests.swift
//  MINI SPLIT (ferry 2026-12-31, `Docs/ferry-mini-split.md`) §2 to §4, §7 and tests 6 to 9: Mini Melodic's page with one row of tabs: six, 50 tall, since Paul's word on the pictures (the ferry had eight, 38 tall). The frames of 2.14 (`euclideousPhoneSplitLayout`), the tab bar's cells, and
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
            ("UPRIGHT in AUM 370 × 689", room(370, 689, bottom: 18, app: false), .upright, .zero, r(6, 6, 358, 44), r(6, 112, 358, 234), r(6, 352, 358, 313), r(6, 56, 358, 50), 54.25, CGSize(width: 346, height: 301)),
            ("UPRIGHT in AUM 522 × 782", room(522, 782, app: false), .upright, .zero, r(6, 6, 510, 44), r(6, 112, 510, 282), r(6, 400, 510, 376), r(6, 56, 510, 50), 66.25, CGSize(width: 498, height: 364)),
            ("UPRIGHT app 402 × 874", room(402, 874, top: 62, bottom: 34, app: true), .upright, r(6, 6, 390, 44), r(6, 56, 390, 44), r(6, 162, 390, 259), r(6, 427, 390, 345), r(6, 106, 390, 50), 60.5, CGSize(width: 378, height: 333)),
            ("SIDE app 874 × 402", room(874, 402, top: 20, bottom: 20, side: 62, app: true), .side, r(0, 6, 372, 44), r(0, 56, 372, 44), r(0, 106, 372, 250), r(378, 62, 372, 294), r(378, 6, 372, 50), 58.25, CGSize(width: 360, height: 282)),
            ("STRIP 1194 × 270", room(1194, 270, app: false), .strip, .zero, r(4, 4, 600, 44), r(4, 52, 600, 214), r(608, 52, 582, 214), r(608, 4, 582, 44), 49.25, CGSize(width: 570, height: 202))]
        for (n, room, shape, transport, header, panel, box, bar, strip, view) in table {
            let L = euclideousPhoneLayout(room)
            XCTAssertTrue(L.split, n); XCTAssertEqual(L.shape, shape, n); XCTAssertEqual(L.scale, 1, n); XCTAssertEqual(L.variant, .short, n)
            XCTAssertEqual(L.transport, transport, n); XCTAssertEqual(L.lanesPanel, panel, n); XCTAssertEqual(L.box, box, n); XCTAssertEqual(L.bar, bar, n)
            XCTAssertEqual(L.settings.minX, header.minX, accuracy: eps, n); XCTAssertEqual(L.stackMaster.maxX, header.maxX, accuracy: eps, n)
            for h in L.header { XCTAssertEqual(h.minY, header.minY, accuracy: eps, n); XCTAssertEqual(h.height, 44, n) }
            XCTAssertEqual(L.strips[0].height, strip, accuracy: eps, n); XCTAssertEqual(L.view.size.width, view.width, accuracy: eps, n); XCTAssertEqual(L.view.size.height, view.height, accuracy: eps, n)
            XCTAssertEqual(L.view, L.box.insetBy(dx: 6, dy: 6), n); XCTAssertEqual(L.gridView, L.view, n); XCTAssertEqual(L.tabs, .zero, "\(n): the lane tabs' own row is gone")
            // the tab bar: six equal cells
            let cells = euclideousPhoneSplitTabs(size: L.bar.size)
            XCTAssertEqual(cells.count, 6, n); XCTAssertEqual(euclideousPhoneSplitTabFont(cellWidth: cells[0].hit.width), 13, "\(n): 13 at every drawn size")
            for (i, c) in cells.enumerated() {
                XCTAssertEqual(c.hit.size, CGSize(width: L.bar.width / 6, height: shape == .strip ? 44 : 50), n)
                XCTAssertEqual(c.fill, c.hit.insetBy(dx: 1.5, dy: 2.5), n); if i > 0 { XCTAssertEqual(c.hit.minX, cells[i - 1].hit.maxX, accuracy: eps, n) }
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
        XCTAssertEqual(euclideousPhoneMinSize(.upright, app: false, bar: true, split: true), CGSize(width: 343, height: 630)); XCTAssertEqual(euclideousPhoneMinSize(.upright, app: true, bar: true, split: true), CGSize(width: 343, height: 680))
        XCTAssertEqual(euclideousPhoneMinSize(.side, app: false, bar: true, split: true), CGSize(width: 666, height: 330)); XCTAssertEqual(euclideousPhoneMinSize(.strip, app: false, bar: true, split: true), CGSize(width: 716, height: 249))
        // at its smallest each shape is whole at scale 1: strips of 50 (UPRIGHT) and 44 (STRIP), SIDE's view 250
        let up = euclideousPhoneLayout(room(343, 630, app: false)); XCTAssertEqual(euclideousPhoneSplitTabFont(cellWidth: up.bar.width / 6), 12, "the longest word stays inside its tile"); XCTAssertEqual(up.scale, 1); XCTAssertEqual(up.shape, .upright); XCTAssertEqual(up.strips[0].height, 50, accuracy: eps); XCTAssertEqual(up.lanesPanel.width, 331)
        let side = euclideousPhoneLayout(room(666, 330, app: false)); XCTAssertEqual(side.scale, 1); XCTAssertEqual(side.shape, .side); XCTAssertEqual(side.view.height, 250, accuracy: eps); XCTAssertEqual(side.box.width, 324, accuracy: eps)
        let strip = euclideousPhoneLayout(room(716, 249, app: false)); XCTAssertEqual(strip.scale, 1); XCTAssertEqual(strip.shape, .strip); XCTAssertEqual(strip.strips[0].height, 44, accuracy: eps); XCTAssertEqual(strip.view.width, 346, accuracy: eps); XCTAssertEqual(strip.lanesPanel.width, 346, accuracy: eps)
        XCTAssertEqual(euclideousPhoneLayout(room(800, 329, app: false)).shape, .strip, "a plug-in window in which SIDE would leave the box's view under 250"); XCTAssertEqual(euclideousPhoneLayout(room(800, 330, app: false)).shape, .side)
        // under a shape's smallest the page is scaled (the Minis ferry's 3.7)
        let small = euclideousPhoneLayout(room(320, 568, app: false)); XCTAssertLessThan(small.scale, 1); XCTAssertEqual(small.size.height, 630, accuracy: 0.5); XCTAssertGreaterThanOrEqual(small.size.width, 343)
        // UPRIGHT: 3 to 4, the panel a whole point, never over 401, the box never over 600
        for h in stride(from: CGFloat(630), through: 1125, by: 7.5) {
            let L = euclideousPhoneLayout(room(430, h, app: false)), left = h - 124
            XCTAssertEqual(L.scale, 1, "\(h)"); XCTAssertEqual(L.lanesPanel.height, min(401, (left * 3 / 7).rounded()), "\(h)"); XCTAssertEqual(L.lanesPanel.height + L.box.height, min(left, L.lanesPanel.height + 600), accuracy: eps, "\(h)")
            XCTAssertLessThanOrEqual(L.box.height, 600); XCTAssertEqual(L.box.maxY, h - 6, accuracy: eps, "\(h): the box ends at the foot"); XCTAssertEqual(L.bar.minY, L.settings.maxY + 6, accuracy: eps, "\(h): the tabs under the header…"); XCTAssertEqual(L.lanesPanel.minY, L.bar.maxY + 6, accuracy: eps, "\(h): …and over the lanes")
        }
        XCTAssertEqual(euclideousPhoneFullSize(.upright, split: true), CGSize(width: 612, height: 1125)); XCTAssertEqual(euclideousPhoneFullSize(.side, split: true), CGSize(width: 1218, height: 463))
        // BIG ROOMS: past its full size the page is drawn larger and still fills the room (AUM on an iPad, 834 × 1100 and 834 × 777; a full-screen iPad)
        for (w, h, app) in [(CGFloat(834), CGFloat(1100), false), (834, 777, false), (1366, 1024, false), (1024, 1366, true), (1194, 834, true)] {
            let L = euclideousPhoneLayout(room(w, h, app: app)), n = "\(Int(w)) × \(Int(h))"
            XCTAssertGreaterThan(L.scale, 1, n); XCTAssertTrue(CGRect(origin: .zero, size: L.size).insetBy(dx: -eps, dy: -eps).contains(L.bar) && CGRect(origin: .zero, size: L.size).insetBy(dx: -eps, dy: -eps).contains(L.lanesPanel), n)
            if L.shape == .side { XCTAssertLessThanOrEqual(L.box.height + 6 + L.bar.height, L.lanesPanel.maxY - (L.transport == .zero ? L.settings.minY : L.transport.minY) + eps, "\(n): the box and the tab bar are never taller than the leading column") }
            print("SPLIT big \(n)\(app ? " app" : ""): \(L.shape.rawValue.uppercased()) at \(f(L.scale)), page \(f(L.size.width)) × \(f(L.size.height)), panel \(f(L.lanesPanel.height)), box \(f(L.box.width)) × \(f(L.box.height)), a strip \(f(L.strips[0].height))")
        }
        // the pages before it are as they were: the split is its own function
        var drums = room(402, 874, top: 62, bottom: 34, app: true); drums.split = false; drums.bar = false; drums.key = false
        XCTAssertFalse(euclideousPhoneLayout(drums).split); XCTAssertEqual(euclideousPhoneLayout(drums).openLane, .zero)
        XCTAssertTrue(FourfoldProduct.miniMelodic.features.split); XCTAssertTrue(FourfoldProduct.miniDrums.features.split, "Paul 2027-01-01"); XCTAssertFalse(FourfoldProduct.fourfold.features.split)
        XCTAssertFalse(FourfoldProduct.miniMelodic.features.gridsOverLanes, "the split puts a lane beside its grid: Mini Melodic's grids over the lanes go"); XCTAssertFalse(FourfoldProduct.miniDrums.features.gridsOverLanes)
    }

    // MARK: 2.10 to 2.12, 3.2, 3.3, 7.2 every way in and out

    func testTabsNumbersAndTheKey() {
        typealias T = EuclideousPhoneTab
        var s = EuclideousPhoneSplit()
        XCTAssertEqual(s.tab, .riff); XCTAssertEqual(s.lane, 0); XCTAssertEqual(s.openLane, 0); XCTAssertEqual(s.spoken, "Lane 1, riff", "first launch opens on RIFF with lane 1 open")
        s.tapTab(.riff); XCTAssertNil(s.openLane, "the lit tab: the four lanes"); XCTAssertEqual(s.spoken, "Riff grid"); s.tapTab(.stack); XCTAssertEqual(s.openLane, 0, "another tab opens on a lane, whatever the last one showed"); s.tapTab(.riff)
        XCTAssertEqual(T.list(.miniMelodic).map(\.label), ["EUCLID", "RIFF", "STACK", "VEL", "GATE", "OUT"]); XCTAssertEqual(T.list(.miniMelodic).map(\.spoken), ["Euclid", "Riff", "Stack", "Velocity", "Gate", "Outputs"])
        XCTAssertEqual(T.list(.miniMelodic).filter(\.grid), [.riff, .stack, .vel, .gate]); XCTAssertEqual(T.list(.miniMelodic).map { $0.laneTab(drum: false) }, [.rhythm, .riff, .notes, .velocity, .gate, nil])
        XCTAssertEqual(T.list(.miniMelodic).map(\.phoneGrid), [nil, .riff, .stack, .velocityGate, .velocityGate, .out]); XCTAssertEqual(T.list(.miniMelodic).map(\.half), [nil, nil, nil, .vel, .gate, nil])
        // 3.2 on a grid tab a number opens that lane; the open lane's own number closes it
        s.tapNumber(1); XCTAssertEqual(s.openLane, 1); XCTAssertEqual(s.lane, 1); XCTAssertEqual(s.spoken, "Lane 2, riff"); XCTAssertEqual(s.litNumber(covered: false), 1)
        s.tapNumber(3); XCTAssertEqual(s.openLane, 3, "another number: that lane"); s.tapNumber(3); XCTAssertNil(s.openLane); XCTAssertEqual(s.lane, 3, "closed, it is still the chosen one"); XCTAssertNil(s.litNumber(covered: false))
        // 3.3 "open" is one value for the four grid tabs: with lane 2 open on RIFF, a tap on STACK shows lane 2's stack settings
        s.tapNumber(1)
        for t in [T.stack, .vel, .gate, .riff] { s.tapTab(t); XCTAssertEqual(s.tab, t); XCTAssertEqual(s.openLane, 1, "\(t)") }
        XCTAssertEqual({ var t = s; t.tapTab(.stack); return t.spoken }(), "Lane 2, stack")
        // EUCLID and OUT don't show it and don't change it
        for t in [T.euclid] { s.tapTab(t); XCTAssertNil(s.openLane, "\(t)"); XCTAssertEqual(s.chosenLane, 1); XCTAssertEqual(s.litNumber(covered: false), 1); XCTAssertEqual(s.spoken, "Lane 2, \(t.spoken)")
            s.tapNumber(1); XCTAssertEqual(s.lane, 1, "on the chosen lane's own number it does nothing"); s.tapTab(t); XCTAssertEqual(s.tab, t, "the lit tab does nothing with no lane open") }
        s.tapNumber(2); XCTAssertEqual(s.chosenLane, 2, "on EUCLID a number chooses the lane"); s.tapTab(.gate); XCTAssertEqual(s.openLane, 2, "back on a grid tab the chosen lane is open again")
        // 2.10 the lit tab closes an open lane
        s.tapTab(.gate); XCTAssertNil(s.openLane); XCTAssertEqual(s.tab, .gate); s.tapTab(.gate); XCTAssertEqual(s.openLane, 2, "…and opens it again"); s.tapTab(.gate); XCTAssertEqual(s.spoken, "Gate grid")
        // OUT: the four lanes, none picked out; the numbers are dimmed and do nothing
        XCTAssertFalse(s.numbersOff); s.tapNumber(2); s.tapTab(.out); XCTAssertNil(s.openLane); XCTAssertNil(s.chosenLane); XCTAssertNil(s.litNumber(covered: false)); XCTAssertEqual(s.spoken, "Outputs")
        XCTAssertTrue(s.numbersOff); s.tapNumber(0); XCTAssertEqual(s.tab, .out); XCTAssertEqual(s.lane, 2); s.tapTab(.riff); XCTAssertEqual(s.openLane, 2, "back on a grid tab: the lane last picked"); s.tapNumber(0)
        // 7.2 the key and the chords: no tab lit; a second tap brings back the tab and the open lane as they were; a tab closes them and shows that tab
        s.tapKey(); XCTAssertTrue(s.key); XCTAssertNil(s.litTab(covered: false)); XCTAssertNil(s.openLane); XCTAssertNil(s.litNumber(covered: false)); XCTAssertEqual(s.spoken, "Key and chords")
        s.tapNumber(3); XCTAssertEqual(s.lane, 0, "the numbers are under them")
        s.tapKey(); XCTAssertEqual(s.tab, .riff); XCTAssertEqual(s.openLane, 0); XCTAssertEqual(s.litTab(covered: false), .riff)
        s.tapKey(); s.tapTab(.riff); XCTAssertFalse(s.key); XCTAssertEqual(s.openLane, 0, "the tab that was lit: back as it was, the lane still open"); s.tapKey(); s.tapTab(.euclid); XCTAssertFalse(s.key); XCTAssertEqual(s.tab, .euclid)
        // 2.11 LOAD or settings: no tab lit, no lane picked out
        XCTAssertNil(s.litTab(covered: true)); XCTAssertNil(s.litNumber(covered: true)); XCTAssertEqual(s.litTab(covered: false), .euclid)
    }

    /// Test 9: from every state, every tap ends where the rules say, and the state is always one the page can draw.
    func testFromEveryState() {
        let moves: [(String, (inout EuclideousPhoneSplit) -> Void)] = EuclideousPhoneTab.list(.miniMelodic).map { t in ("tab \(t)", { $0.tapTab(t) }) } + (0..<4).map { n in ("number \(n + 1)", { $0.tapNumber(n) }) } + [("key", { $0.tapKey() }), ("close key", { $0.closeKey() })]
        var states = [EuclideousPhoneSplit()], seen = states
        while let s = states.popLast() { for (_, move) in moves { var t = s; move(&t); if !seen.contains(t) { seen.append(t); states.append(t) } } }
        XCTAssertEqual(seen.count, 6 * 4 * 2 * 2, "six tabs, four lanes, open or not, the key and the chords or not")
        for s in seen {
            XCTAssertTrue((0..<4).contains(s.lane))
            if let o = s.openLane { XCTAssertTrue(s.tab.grid && !s.key); XCTAssertEqual(o, s.lane); XCTAssertNil(s.chosenLane) }
            if s.chosenLane != nil { XCTAssertEqual(s.tab, .euclid) }
            XCTAssertEqual(s.bodyLane != nil, !s.key && (s.openLane != nil || s.tab == .euclid))
            for t in EuclideousPhoneTab.list(.miniMelodic) {
                var a = s; a.tapTab(t)
                XCTAssertEqual(a.tab, t); XCTAssertFalse(a.key); XCTAssertEqual(a.lane, s.lane, "a tab never changes the chosen lane")
                XCTAssertEqual(a.open, !t.grid ? s.open : !s.key && t == s.tab ? !s.open : true, "a grid tab opens on a lane; the lit one closes it, or opens it again")
                var c = s; c.tapTab(t, covered: true); XCTAssertEqual(c.tab, t); XCTAssertEqual(c.open, t.grid ? true : s.open, "over LOAD or settings no tab was lit")
            }
            for n in 0..<4 {
                var a = s; a.tapNumber(n)
                if s.key || s.tab == .out { XCTAssertEqual(a, s) }
                else if s.tab.grid { XCTAssertEqual(a.tab, s.tab); XCTAssertEqual(a.openLane, s.openLane == n ? nil : n); XCTAssertEqual(a.lane, n) }
                else { XCTAssertEqual(a.tab, s.tab); XCTAssertEqual(a.lane, n); XCTAssertEqual(a.open, s.open) }
            }
            var k = s; k.tapKey(); k.tapKey(); XCTAssertEqual(k, s, "the key button twice: as it was")
        }
    }

    // MARK: 4.3 to 4.5, 4.9 an open lane

    /// 4.9's table at the ferry's own views. (On a phone Mini Melodic's are 12 narrower, the numbers being 34 wide: `testTheDrawnSizes` prints them.)
    func testAnOpenLanesFrames() {
        // W, H · PLAY RIFF with its source label · a walk cell · a direction key · ADVANCE EVERY · STRIDE · LEN to FLIP NOTES · a STACK row · a rank · VOICES, SPREAD · a VEL or GATE column
        let table: [(CGFloat, CGFloat, CGFloat, CGSize, CGSize, CGFloat, CGFloat, CGSize, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (308, 220, 106.6, CGSize(width: 29.8, height: 9.9), CGSize(width: 28, height: 45.7), 149.1, 57, CGSize(width: 74, height: 51.7), 32.5, 28.9, 202, 151),
            (448, 267, 137, CGSize(width: 40, height: 13.7), CGSize(width: 36, height: 54), 239.1, 82.9, CGSize(width: 109, height: 60), 40.3, 46.4, 342, 221),
            (340, 244, 119.3, CGSize(width: 33.8, height: 11.5), CGSize(width: 31.2, height: 51.3), 165.4, 62.9, CGSize(width: 82, height: 57.3), 36.5, 32.9, 234, 167),
            (322, 230, 111.9, CGSize(width: 31.6, height: 10.6), CGSize(width: 29.4, height: 48.1), 156.2, 59.6, CGSize(width: 77.5, height: 54.1), 34.2, 30.6, 216, 158),
            (538, 194, 92.8, CGSize(width: 40, height: 8.2), CGSize(width: 36, height: 39.6), 312.5, 99.5, CGSize(width: 131.5, height: 45.6), 28.2, 57.6, 432, 266)]
        let near: CGFloat = 0.06
        for (W, H, play, walk, key, every, stride, stepper, row, rank, voices, column) in table {
            let n = "\(Int(W)) × \(Int(H))", R = euclideousSplitRiffLayout(width: W, height: H), whole = CGRect(x: 0, y: 0, width: W, height: H).insetBy(dx: -eps, dy: -eps)
            XCTAssertEqual(R.play.width, 44, n); XCTAssertEqual(R.source.maxY, play, accuracy: near, "\(n): PLAY RIFF and the source label under it have the first row's height"); XCTAssertEqual(R.source.minY, R.play.maxY, accuracy: eps, n)
            XCTAssertEqual(R.walk.minX, 52, n); XCTAssertEqual(R.walk.maxX, W, accuracy: eps, n); XCTAssertEqual(R.walkCell, walk.height, accuracy: near, n)
            XCTAssertEqual(min(40, (R.walk.width - 7 * 2.5) / 8), walk.width, accuracy: near, n)
            let d = EuclideousSplitRiffLayout.directionKey(R.directions); XCTAssertEqual(d.width, key.width, accuracy: near, n); XCTAssertEqual(d.height, key.height, accuracy: near, n)
            XCTAssertEqual(R.every.width, every, accuracy: near, n); XCTAssertEqual(R.stride.width, stride, accuracy: near, n); XCTAssertEqual(R.stride.maxX, W, accuracy: eps, n)
            for c in R.steppers { XCTAssertEqual(c.width, stepper.width, accuracy: near, n); XCTAssertEqual(c.height, stepper.height, accuracy: near, n) }
            XCTAssertEqual(R.steppers[3].maxY, H, accuracy: eps, "\(n): the three rows fill the view"); XCTAssertEqual(R.directions.minY - R.walk.maxY, 5, accuracy: eps, n); XCTAssertEqual(R.steppers[0].minY - R.directions.maxY, 5, accuracy: eps, n)
            let parts = [R.play, R.source, R.walk, R.directions, R.every, R.stride] + R.steppers
            for (i, a) in parts.enumerated() { XCTAssertTrue(whole.contains(a), n); for b in parts[(i + 1)...] { let x = a.intersection(b); XCTAssertTrue(x.isNull || x.width < eps || x.height < eps, "\(n): \(a) and \(b)") } }
            // STACK
            let (K, P) = euclideousPlayAsRowsSplitLayout(contentAreaH: H, fullWidth: W), rows = [K.ranks, K.whenRow, K.orderRow, K.voicesRow, K.spreadRow, K.bassRow]
            for (i, r) in rows.enumerated() { XCTAssertEqual(r.height, row, accuracy: near, n); if i > 0 { XCTAssertEqual(r.minY - rows[i - 1].maxY, 5, accuracy: eps, n) } }
            XCTAssertEqual(K.bassRow.maxY, H, accuracy: eps, n); XCTAssertEqual(K.rankTiles[0].width, rank, accuracy: near, n); XCTAssertEqual(K.rankTiles[7].maxX, W, accuracy: eps, n); XCTAssertEqual(K.voicesRow.width - 56, voices, accuracy: near, n)
            XCTAssertEqual(P, CGRect(x: W - 44, y: K.voicesRow.minY, width: 44, height: K.bassRow.maxY - K.voicesRow.minY), "\(n): PLAY STACK as tall as the last three rows"); XCTAssertEqual(P.minX - K.bassRow.maxX, 6, accuracy: eps, n); XCTAssertEqual(K.orderRow.width, W, n)
            XCTAssertTrue(K.fits, "\(n): no row under 28")
            // VEL and GATE
            let V = euclideousVelTabV2Layout(width: W, height: H, split: true), G = euclideousGateModeLayout(V, split: true)
            XCTAssertEqual(V.columns[0].width, column, accuracy: near, n); XCTAssertEqual(V.columns[1].minX - V.columns[0].maxX, 6, accuracy: eps, n); XCTAssertEqual(V.buttons[0].height, 44, n); XCTAssertEqual(V.buttons[0].minY - V.blocks[0].maxY, 6, accuracy: eps, n); XCTAssertEqual(V.buttons[1].maxY, H, accuracy: eps, n)
            XCTAssertGreaterThanOrEqual(G.touch.minY, 26, "\(n): ABS | REL's touch ends where PLAY's does"); XCTAssertEqual(G.touch.maxY, G.modeSwitch.maxY, accuracy: eps, n)
            print("SPLIT open \(n): FLOORS " + [d.width < 32 ? "a direction key \(f(d.width)) (32)" : "", R.every.width < 160 ? "ADVANCE EVERY \(f(R.every.width)) (160)" : "", R.stride.width < 56 ? "STRIDE \(f(R.stride.width)) (56)" : "", "LEN, STRIDE, SHIFT, FLIP behind a grid \(f(V.gridCells[0].height)) tall"].filter { !$0.isEmpty }.joined(separator: ", "))
        }
        // Fourfold's tab is as it was
        let was = euclideousVelTabV2Layout(width: 360, height: 233); XCTAssertEqual(was.buttons[0].height, 40); XCTAssertEqual(was.buttons[0].minY - was.blocks[0].maxY, 5, accuracy: eps); XCTAssertLessThan(euclideousGateModeLayout(was).touch.minY, 26)
        // the open lanes Mini Melodic draws on a phone and in AUM: every size is listed
        for (n, r) in [("AUM 370 × 689", room(370, 689, bottom: 18, app: false)), ("app 402 × 874", room(402, 874, top: 62, bottom: 34, app: true)), ("AUM 522 × 782", room(522, 782, app: false)), ("smallest 343 × 630", room(343, 630, app: false))] {
            let v = euclideousPhoneLayout(r).openView.size, R = euclideousSplitRiffLayout(width: v.width, height: v.height), d = EuclideousSplitRiffLayout.directionKey(R.directions), V = euclideousVelTabV2Layout(width: v.width, height: v.height, split: true)
            print("SPLIT drawn \(n): view \(f(v.width)) × \(f(v.height)), a direction key \(f(d.width)) × \(f(d.height)), ADVANCE EVERY \(f(R.every.width)), STRIDE \(f(R.stride.width)), a stepper \(f(R.steppers[0].width)) × \(f(R.steppers[0].height)), a STACK row \(f(euclideousPlayAsRowsSplitLayout(contentAreaH: v.height, fullWidth: v.width).rows.rowHeight)), LEN behind a grid \(f(V.gridCells[0].width)) × \(f(V.gridCells[0].height))")
        }
    }

    // MARK: 2.9, 2.14 the grids' cells, 4.8 the open lane's marks

    func testTheGridsCells() {
        let near: CGFloat = 0.06
        // the box's view · a RIFF cell · a STACK cell · a VEL or GATE cell
        for (view, riff, stack, vel) in [(CGSize(width: 346, height: 307), CGSize(width: 35.6, height: 30.3), CGSize(width: 74.3, height: 32.9), CGSize(width: 35.6, height: 67.4)), (CGSize(width: 498, height: 371), CGSize(width: 54.6, height: 38.3), CGSize(width: 112.3, height: 40.9), CGSize(width: 54.6, height: 83.4)),
                                         (CGSize(width: 378, height: 340), CGSize(width: 39.6, height: 34.4), CGSize(width: 82.3, height: 37), CGSize(width: 39.6, height: 75.6)), (CGSize(width: 360, height: 294), CGSize(width: 37.4, height: 28.6), CGSize(width: 77.8, height: 31.3), CGSize(width: 37.4, height: 64.1)),
                                         (CGSize(width: 500, height: 250), CGSize(width: 54.9, height: 24.3), CGSize(width: 112.8, height: 25.8), CGSize(width: 54.9, height: 53.1))] {
            let n = "\(Int(view.width)) × \(Int(view.height))", R = euclideousPhoneRiffPanel(box: euclideousPhoneGridPanel(view: view, .riff).size), K = euclideousStackGridLayout(box: euclideousPhoneGridPanel(view: view, .stack).size, phone: true)
            XCTAssertEqual(R.cellW, riff.width, accuracy: near, n); XCTAssertEqual(R.rowH, riff.height, accuracy: near, n); XCTAssertEqual(K.colW, stack.width, accuracy: near, n); XCTAssertEqual(K.rowH, stack.height, accuracy: near, n)
            for h in [EuclideousVelGateHalf.vel, .gate] {
                let box = euclideousPhoneGridPanel(view: view, .velocityGate).size, V = euclideousPhoneVelGatePanel(box: box, only: h, split: true)
                XCTAssertEqual(V.cellW, vel.width, accuracy: near, n); XCTAssertEqual(V.cellH, vel.height, accuracy: near, n); XCTAssertEqual(V.halves, [h]); XCTAssertEqual(V.contentBottom, box.height - EuclideousRiffPanelMetrics.padding, accuracy: eps, "\(n): the footer ends at the view's foot")
                XCTAssertEqual(V.footerTop(h) - V.cellFrame(h, column: 0, row: 1).maxY, 5, accuracy: eps, n); XCTAssertEqual(V.footerSegment(h, lane: 1, column: 0).minY - V.footerSegment(h, lane: 0, column: 0).maxY, 2.5, accuracy: eps, n); XCTAssertEqual(V.footerSegment(h, lane: 0, column: 0).height, 4, n)
                for c in 0..<8 { for row in 1...4 { let f = V.cellFrame(h, column: c, row: row), hit = euclideousVelGatePanelHit(CGPoint(x: f.midX, y: f.midY), layout: V); XCTAssertEqual(hit?.column, c); XCTAssertEqual(hit?.level, row); XCTAssertEqual(hit?.half, h) } }
            }
        }
    }

    func testTheGridPicksOutTheOpenLane() {
        typealias K = EuclideousOpenLaneMarks
        func spec(_ lanes: [Int], muted: [Int] = []) -> EuclideousArrowSpec { euclideousArrowSpec(cellW: 36, cellH: 30, members: lanes.map { EuclideousArrowLane(lane: $0, heading: .right, muted: muted.contains($0), flare: 0) }, hollow: false)! }
        for lanes in [[0], [1], [0, 1], [1, 2, 3], [0, 1, 2, 3]] {
            let s = spec(lanes)
            XCTAssertEqual(K.arrow(s, open: nil), s, "no lane open: as built")
            for open in 0..<4 {
                let t = K.arrow(s, open: open)
                if !lanes.contains(open) { var want = s; want.opacity *= 0.5; XCTAssertEqual(t, want, "another lane's arrow at 50 %") }
                else if lanes.count == 1 { XCTAssertEqual(t, s, "its own arrow") }
                else { guard case .single(let c, _, _) = t.fill else { return XCTFail("a shared arrow takes the open lane's colour") }; XCTAssertEqual(c, euclideousLaneRGB[open]); XCTAssertEqual(t.lanes, s.lanes); XCTAssertEqual(t.label, s.label); XCTAssertEqual(t.opacity, s.opacity) }
            }
        }
        XCTAssertEqual(K.arrow(spec([2], muted: [2]), open: 0).opacity, 0.21, accuracy: 0.001, "it multiplies with a muted lane's 42 %")
        XCTAssertEqual((0..<4).map { K.strength($0, open: 2, K.rail) }, [0.55, 0.55, 1, 0.55]); XCTAssertEqual((0..<4).map { K.strength($0, open: nil, K.footer) }, [1, 1, 1, 1]); XCTAssertEqual(K.footer, 0.5); XCTAssertEqual(K.header, 0.2)
    }

    /// STRIP with the tabs over the box (Paul 2026-12-31): EUCLID, RANKS and STACK are whole in every box it can give, and nothing changes where the box is as tall as it was.
    func testTheShortBoxHoldsItsTabs() {
        for w in stride(from: CGFloat(716), through: 1400, by: 38) { for h in stride(from: CGFloat(249), to: 330, by: 4) {
            let L = euclideousPhoneLayout(room(w, h, app: false)), v = L.view, n = "\(w) × \(h)"; guard L.shape == .strip else { continue }
            XCTAssertEqual(L.bar.maxY + 4, L.box.minY, accuracy: eps, n); XCTAssertEqual(L.bar.minY, L.settings.minY, accuracy: eps, "\(n): level with the header"); XCTAssertEqual(L.box.minY, L.lanesPanel.minY, accuracy: eps, n); XCTAssertEqual(L.box.maxY, L.lanesPanel.maxY, accuracy: eps, n)
            let E = euclideousPhoneEuclidLayout(W: v.width, H: v.height), area = CGRect(origin: .zero, size: v.size).insetBy(dx: -eps, dy: -eps), all = [E.hits, E.steps, E.offset] + E.rates + E.feels + E.directions + E.octLabel + E.octBoxes + E.outLabel + E.outs.flatMap { $0 }
            for r in all { XCTAssertTrue(area.contains(r), "\(n): \(r)") }
            for i in all.indices { for j in all.indices where j > i { XCTAssertTrue(all[i].insetBy(dx: eps, dy: eps).intersection(all[j].insetBy(dx: eps, dy: eps)).isEmpty, "\(n): \(all[i]) and \(all[j]) overlap") } }
            let valueH = E.sideways ? E.rowA : E.rowA - 2 * E.keyH - 8
            XCTAssertGreaterThanOrEqual(valueH, E.sideways ? 46 : 34, "\(n): the value is not under its keys"); XCTAssertEqual(E.rates[0].height, E.sideways ? E.keyH : E.rates[0].height, accuracy: eps, n)
            XCTAssertGreaterThanOrEqual(euclideousStepperSideKeyW(E.hits.width), 24, n); XCTAssertGreaterThanOrEqual(E.hits.width - 2 * euclideousStepperSideKeyW(E.hits.width) - 8, 24, n)
            let R = euclideousRepeatPopupLayout(bodyW: v.width - 12, bodyH: v.height - 12, fit: true); XCTAssertLessThanOrEqual(R.passArea.maxY, v.height - 12 + eps, "\(n): RANKS is whole"); XCTAssertGreaterThanOrEqual(R.cells[1][0].height, 16, n)
            let S = euclideousStackGridLayout(box: L.box.size, phone: true); XCTAssertLessThanOrEqual(17 + max(-3, min(3, S.rowH - 21)) + 3, S.rowH + 1, "\(n): the bar under a row's number stays in the row, \(S.rowH)")
        } }
        for h in stride(from: CGFloat(250), through: 560, by: 10) { XCTAssertFalse(euclideousPhoneEuclidLayout(W: 360, H: h).sideways, "\(h)") }
        for h in stride(from: CGFloat(214), through: 400, by: 6) { XCTAssertEqual(euclideousRepeatPopupLayout(bodyW: 340, bodyH: h, fit: true), euclideousRepeatPopupLayout(bodyW: 340, bodyH: h)) }
        XCTAssertEqual(euclideousRepeatPopupLayout(bodyW: 340, bodyH: 150), euclideousRepeatPopupLayout(bodyW: 340, bodyH: 300), "Fourfold's never shrinks")
    }


    // MARK: Mini Drums (Paul 2027-01-01, his pick "B": POOL, EUCLID, KIT, VEL, GATE, FILL, OUT)

    private func drumRoom(_ w: CGFloat, _ h: CGFloat, top: CGFloat = 0, bottom: CGFloat = 0, side: CGFloat = 0, app: Bool) -> EuclideousPhoneRoom { var r = room(w, h, top: top, bottom: bottom, side: side, app: app); r.key = false; return r }
    private var drumRooms: [(String, EuclideousPhoneRoom)] {
        [("AUM 370 × 689", drumRoom(370, 689, bottom: 18, app: false)), ("app 402 × 874", drumRoom(402, 874, top: 62, bottom: 34, app: true)), ("app 375 × 667", drumRoom(375, 667, top: 20, app: true)), ("SIDE 874 × 402", drumRoom(874, 402, top: 20, bottom: 20, side: 62, app: true)),
         ("STRIP 1194 × 270", drumRoom(1194, 270, app: false)), ("smallest UPRIGHT", drumRoom(343, 630, app: false)), ("smallest SIDE", drumRoom(666, 330, app: false)), ("smallest STRIP", drumRoom(716, 249, app: false)), ("AUM on an iPad 834 × 1100", drumRoom(834, 1100, app: false))]
    }

    func testMiniDrumsTabs() {
        typealias T = EuclideousPhoneTab
        let list = T.list(.miniDrums)
        XCTAssertEqual(list.map(\.label), ["POOL", "EUCLID", "KIT", "VEL", "GATE", "FILL", "OUT"]); XCTAssertEqual(list.map(\.spoken), ["Pool", "Euclid", "Kit", "Velocity", "Gate", "Fill", "Outputs"])
        XCTAssertEqual(list.filter(\.grid), [.kit, .vel, .gate]); XCTAssertEqual(list.map(\.phoneGrid), [nil, nil, .stack, .velocityGate, .velocityGate, nil, .out], "the KIT grid is the STACK grid")
        XCTAssertEqual(list.map { $0.laneTab(drum: true)?.label(drum: true) }, ["POOL", "EUCLID", "KIT", "VELOCITY", "GATE", "FILL", nil], "each shows the lane's tab of its own name")
        for (n, r) in drumRooms {
            let L = euclideousPhoneLayout(r), cells = euclideousPhoneSplitTabs(size: L.bar.size, count: 7), font = euclideousPhoneSplitTabFont(cellWidth: cells[0].hit.width)
            XCTAssertTrue(L.split, n); XCTAssertEqual(L.key, .zero, "\(n): no key button"); XCTAssertEqual(L.bar, { var k = r; k.key = true; return euclideousPhoneLayout(k).bar }(), "\(n): the tabs stand where Mini Melodic's do")
            XCTAssertEqual(cells.count, 7); XCTAssertEqual(cells.last!.hit.maxX, L.bar.width, accuracy: eps, n); XCTAssertGreaterThanOrEqual(cells[0].hit.width, 44, n); XCTAssertGreaterThanOrEqual(cells[0].hit.height, 44, n); XCTAssertGreaterThanOrEqual(font, n.hasPrefix("smallest") ? 10 : 11, n)
            for t in list { XCTAssertGreaterThanOrEqual(cells[0].fill.width - EuclideousPhoneTabMetrics.word(t.label, font), 0, "\(n): \(t.label) is whole at \(font)") }
            print("SPLIT drums \(n): \(L.shape.rawValue.uppercased()) a tab \(f(cells[0].hit.width)) × \(f(cells[0].hit.height)) in \(f(font)) pt, the box's view \(f(L.view.width)) × \(f(L.view.height)), an open lane's \(f(L.openView.width)) × \(f(L.openView.height))")
        }
    }

    func testMiniDrumsEveryWayInAndOut() {
        typealias T = EuclideousPhoneTab
        let list = T.list(.miniDrums); var s = EuclideousPhoneSplit(features: .miniDrums)
        XCTAssertEqual(s.tab, .kit); XCTAssertEqual(s.openLane, 0); XCTAssertEqual(s.spoken, "Lane 1, kit", "first launch: KIT with lane 1 open")
        s.tapTab(.kit); XCTAssertNil(s.openLane); XCTAssertEqual(s.spoken, "Kit grid"); s.tapNumber(2); XCTAssertEqual(s.openLane, 2)
        for t in [T.pool, .euclid, .fill] { s.tapTab(t); XCTAssertNil(s.openLane); XCTAssertEqual(s.chosenLane, 2, "the lane last opened"); XCTAssertEqual(s.spoken, "Lane 3, \(t.spoken)"); s.tapTab(t); XCTAssertEqual(s.tab, t) }
        s.tapNumber(0); XCTAssertEqual(s.chosenLane, 0); s.tapTab(.gate); XCTAssertEqual(s.openLane, 0); s.tapTab(.out); XCTAssertTrue(s.numbersOff); s.tapNumber(3); s.tapTab(.vel); XCTAssertEqual(s.openLane, 0, "the numbers are dead on OUT")
        // from every state (there is no key button)
        let moves: [(inout EuclideousPhoneSplit) -> Void] = list.map { t in { $0.tapTab(t) } } + (0..<4).map { n in { $0.tapNumber(n) } }
        var states = [EuclideousPhoneSplit(features: .miniDrums)], seen = states
        while let s = states.popLast() { for move in moves { var t = s; move(&t); if !seen.contains(t) { seen.append(t); states.append(t) } } }
        XCTAssertEqual(seen.count, 7 * 4 * 2, "seven tabs, four lanes, open or not")
        for s in seen {
            XCTAssertEqual(s.openLane != nil, s.open && s.tab.grid); XCTAssertEqual(s.chosenLane != nil, [.pool, .euclid, .fill].contains(s.tab)); XCTAssertEqual(s.bodyLane != nil, s.openLane != nil || s.chosenLane != nil)
            for t in list { var a = s; a.tapTab(t); XCTAssertEqual(a.tab, t); XCTAssertEqual(a.lane, s.lane); XCTAssertEqual(a.open, !t.grid ? s.open : t == s.tab ? !s.open : true) }
        }
    }

    /// Every lane tab whole in the room it has now, and PLAY KIT where the grid button was.
    func testMiniDrumsTabsAreWhole() {
        for (n, r) in drumRooms {
            let L = euclideousPhoneLayout(r), v = L.view.size, area = CGRect(origin: .zero, size: v).insetBy(dx: -0.01, dy: -0.01), o = L.openView.size, smallest = n == "smallest STRIP"
            let p = euclideousDrumKitCardLayout(width: v.width, height: v.height, grow: true)
            XCTAssertTrue(area.contains(p.out) && p.cells.allSatisfy { area.contains($0) }, "\(n): POOL"); XCTAssertGreaterThanOrEqual(min(p.cells[0].height, p.drum.height), smallest ? 27 : 31.5, "\(n): POOL's rows"); XCTAssertFalse(p.floors.contains { $0.hasPrefix("outputs clip") }, n); XCTAssertEqual(euclideousPhonePoolCellShort(p), L.shape == .strip, "\(n): a cell's three lines are on one in STRIP alone")
            let e = euclideousEuclidTabLayout(W: v.width, H: v.height), side = euclideousPhoneEuclidSideways(e)
            XCTAssertTrue(area.contains(e.groupTile(2, y: e.rowCY)), "\(n): EUCLID"); XCTAssertEqual(side, L.shape == .strip, "\(n): − and + beside the number in STRIP alone"); XCTAssertGreaterThanOrEqual(side ? e.hitsCol.height : e.stepperValue(e.hitsCol).height, 52, "\(n): HITS and STEPS"); XCTAssertGreaterThanOrEqual(e.offset.height, smallest ? 26 : 36, "\(n): OFFSET and TILT")
            for loop in [1, 2, 4, 8, 16] { let F = euclideousFillTabV2Layout(box: v, loop: loop, drum: true, grow: true, one: true); XCTAssertTrue([F.swell, F.roll, F.chance, F.brk, F.pool, F.poolLand, F.cellsStrip].allSatisfy { area.contains($0) }, "\(n): FILL"); XCTAssertGreaterThanOrEqual(F.rowH, smallest ? 25 : 30, "\(n): FILL's rows") }
            for subs in [false, true] {
                let k = euclideousKitCardLayout(width: o.width, height: o.height, subOptions: subs, grow: true, gridButton: false, split: true), was = euclideousKitCardLayout(width: o.width, height: o.height, subOptions: subs, grow: true, gridButton: false, split: false)
                XCTAssertEqual(k.playButton, euclideousPhoneKitPlayButton(row: k.rows[0]), n); XCTAssertEqual(k.playButton.width, 44); XCTAssertEqual(k.playButton.maxX, o.width, accuracy: eps, n); XCTAssertEqual(k.switchFrame.maxX, k.playButton.minX - 6, accuracy: eps, n)
                XCTAssertLessThanOrEqual(k.rows.last!.maxY, o.height + 0.01, "\(n): KIT"); XCTAssertEqual(k.gridButton, .zero)
                var same = k; same.playButton = .zero; same.switchFrame = was.switchFrame; XCTAssertEqual(same, was, "\(n): nothing else on the card moves"); XCTAssertEqual(was.playButton, .zero)
            }
        }
    }

    /// The lamp beside a part's name, a number's light and the PLAY button follow one rule on a drum lane: KIT is on with its switch and a second drum, whatever notes a melodic lane would need lit.
    func testADrumLanesPartsAreOnByPlaysOwnRule() {
        var l = EuclidLine(noteSel: .all); l.laneMode = .drum
        for swap in [false, true] { for notes in [false, true] { l.swapOn = swap; l.notesOn = notes; XCTAssertEqual(euclideousPartPlayIsOn(l, second: true), swap && notes) } }
        var m = EuclidLine(noteSel: .all); for on in [false, true] { m.notesOn = on; m.riffOn = on; for second in [false, true] { XCTAssertEqual(euclideousPartPlayIsOn(m, second: second), !euclideousMixLayerIsOff(m, notes: second), "a melodic lane: as it was") } }
    }
}
