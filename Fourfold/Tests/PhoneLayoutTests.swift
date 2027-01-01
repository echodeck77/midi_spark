//  PhoneLayoutTests.swift
//  FOURFOLD MINIS (ferry 2026-12-27, `Docs/ferry-minis.md`) §12 tests 7, 8 (its pure half), 9, 10, 11, 12 and 15: the Minis' page (`PhoneLayout.swift`), swept with every lane tab's and every grid's own layout function. The printed lines
//  (MINIS …) are the report's tables.

import XCTest

/// The MELODIC lane tabs that are not whole in a body of this size, asked of the views' own layout functions. (The Controller's cards are drawn by the same views: `FourfoldControllerTests`.)
func melodicLaneTabsNotWhole(_ b: CGSize, grow: Bool = false) -> [String] {
    let eps: CGFloat = 0.001
    func inside(_ a: CGRect, _ b: CGRect) -> Bool { b.insetBy(dx: -eps, dy: -eps).contains(a) }
    let area = CGRect(origin: .zero, size: b)
    var out: [String] = []
    let pool = euclideousInputsTabLayout(contentAreaH: b.height), row = euclideousPoolOutRowLayout(width: b.width, height: 44)
    if !pool.fits || !pool.rowFrames(width: b.width).allSatisfy({ inside($0, area) }) || row.shrinks.contains(where: { $0.hasPrefix("boxes") }) { out.append("POOL") }
    let e = euclideousEuclidTabLayout(W: b.width, H: b.height)
    if !e.floors.isEmpty || !inside(e.groupTile(2, y: e.rowCY), area) { out.append("EUCLID") }
    let r = euclideousRiffTabLayout(contentAreaH: b.height, fullWidth: b.width, grow: grow)
    if r.underFloor || r.outputRowTop + r.outputRowHeight > b.height + eps { out.append("RIFF") }
    let s = euclideousPlayAsRowsLayout(contentAreaH: b.height, fullWidth: b.width, grow: grow)
    if !inside(s.emitRow, area) { out.append("STACK") }
    let v = euclideousVelTabV2Layout(width: b.width, height: b.height)
    if !v.allFrames.allSatisfy({ inside($0, area) }) || v.gridCells.contains(where: { $0.height < 24 }) { out.append("VELOCITY") }
    let g = euclideousGateModeLayout(v)
    if g.sliders.levelTrack.height < 60 || !inside(g.modeSwitch, area) { out.append("GATE") }
    for (r, m, w) in [(false, false, false), (true, false, true), (true, false, false), (false, true, false), (true, true, false)] {
        for open in [nil, EuclideousResetsStripSide.rhythm, .melody] as [EuclideousResetsStripSide?] where open == nil || (open == .rhythm ? r : m) {
            let c = euclideousPhoneResets(body: b, rhythmActive: r, melodyActive: m, withRhythm: w, openStrip: open).card
            if c.contentBottom > b.height + eps || !c.row1Fits || c.buttonTruncates { out.append("RESETS"); break }
        }
        if out.last == "RESETS" { break }
    }
    let fill = euclideousFillTabV2Layout(box: b, loop: 16, grow: grow)
    if fill.rowH < EuclideousFillV2Metrics.rowMinH - eps || fill.rollH < EuclideousFillV2Metrics.rollMinH - eps || ![fill.swell, fill.roll, fill.chance, fill.brk, fill.land].allSatisfy({ inside($0, area) }) { out.append("FILL") }
    let alt = euclideousAltCardLayout(size: b)
    if alt.appliedCase == .cantFit || !inside(alt.stack.panel, area) || !inside(alt.stack.octBoxes, area) { out.append("ALT") }
    return out
}

/// Mini Drums' page as it was before MINI SPLIT (2027-01-01): the grids' tabs in the box, a lane's tabs in their place, and the grids over the lanes. No product has it now; its code and its tests stay.
extension FourfoldFeatures {
    static let drumsBeforeTheSplit: FourfoldFeatures = { var f = FourfoldFeatures.miniDrums; f.split = false; f.gridBar = false; f.gridsOverLanes = true; f.resets = true; return f }()
}

final class PhoneLayoutTests: XCTestCase {
    private typealias M = EuclideousPhoneMetrics
    private let eps: CGFloat = 0.001
    private func f(_ v: CGFloat) -> String { let r = (v * 100).rounded() / 100; return r == r.rounded() ? "\(Int(r))" : "\(r)" }
    private func inside(_ a: CGRect, _ b: CGRect) -> Bool { b.insetBy(dx: -eps, dy: -eps).contains(a) }
    private func room(_ w: CGFloat, _ h: CGFloat, top: CGFloat = 0, bottom: CGFloat = 0, side: CGFloat = 0, app: Bool, key: Bool = true) -> EuclideousPhoneRoom {
        EuclideousPhoneRoom(size: CGSize(width: w - 2 * side, height: h - top - bottom), insetLeading: side > 0, insetTrailing: side > 0, app: app, key: key)
    }

    /// Test 7's sizes. The insets are iPhones': on its side a phone keeps the notch's width clear left and right, and 20 below.
    private struct Case { var name: String, room: EuclideousPhoneRoom, shape: EuclideousPhoneShape }
    private static let phones: [(w: CGFloat, h: CGFloat, top: CGFloat, bottom: CGFloat)] = [(375, 667, 20, 0), (375, 812, 50, 34), (390, 844, 47, 34), (393, 852, 59, 34), (402, 874, 62, 34), (420, 912, 68, 34), (440, 956, 62, 34)]
    private static let pads: [(CGFloat, CGFloat)] = [(744, 1133), (834, 1194), (1194, 834), (1366, 1024)]
    private static let windows: [(CGFloat, CGFloat)] = [(1194, 270), (1080, 270), (834, 270), (1194, 335), (402, 712), (600, 270), (1194, 400)]
    private func cases() -> [Case] {
        var out: [Case] = []
        for key in [true, false] { for app in [true, false] {
            let who = "\(key ? "melodic" : "drums") \(app ? "app" : "plug-in")"
            for p in Self.phones {
                out.append(Case(name: "\(who) \(f(p.w)) × \(f(p.h))", room: room(p.w, p.h, top: p.top, bottom: p.bottom, app: app, key: key), shape: .upright))
                let notch = p.h > 700
                out.append(Case(name: "\(who) \(f(p.h)) × \(f(p.w))", room: room(p.h, p.w, bottom: notch ? 20 : 0, side: notch ? p.top : 0, app: app, key: key), shape: .side))
            }
            for (w, h) in Self.pads { out.append(Case(name: "\(who) \(f(w)) × \(f(h))", room: room(w, h, top: 24, bottom: 20, app: app, key: key), shape: h > w ? .upright : .side)) }
            if !app { for (w, h) in Self.windows { out.append(Case(name: "\(who) window \(f(w)) × \(f(h))", room: room(w, h, app: false, key: key), shape: h > w ? .upright : [1194, 1080, 834].contains(w) && h < 320 ? .strip : .side)) } }
        } }
        return out
    }

    // MARK: is a view whole at a size? (asked of the views' own layout functions)

    /// The grids that are not whole in a view of this size, or whose rows are under Fourfold's 24.
    private func brokenGrids(_ v: CGSize) -> [String] {
        let area = CGRect(origin: .zero, size: v)
        var out: [String] = []
        for g in [EuclideousPhoneGrid.chords, .riff, .stack, .velocityGate, .out] {
            let p = euclideousPhoneGridPanel(view: v, g)
            func drawn(_ r: CGRect) -> CGRect { r.offsetBy(dx: p.offset.x, dy: p.offset.y) }
            switch g {
            case .chords:
                for n in [1, 5, 8, 10, 11, 16] {
                    let c = euclideousPhoneChords(view: v, steps: n), low = c.cell(n - 1, 7)
                    if c.rowH < 24 - eps || !inside(low, area) || abs(low.maxX - v.width) > eps || low.maxY > c.time.minY + eps || !inside(c.time, area) || !inside(c.stepsTile, area) { out.append("CHORDS \(n)") }
                }
            case .riff:
                let l = euclideousPhoneRiffPanel(box: p.size)
                if l.rowH < 24 - eps || !inside(drawn(l.railSegmentFrame(lane: 3, column: 7)), area) || !inside(drawn(l.cellFrame(column: 0, rank: 8)), area) { out.append("RIFF") }
            case .stack:
                let l = euclideousStackGridLayout(box: p.size, phone: true)
                if l.rowH < 24 - eps || !inside(drawn(l.cell(row: l.rowCount - 1, lane: 3)), area) || !inside(drawn(l.header(0)), area) { out.append("STACK") }
            case .velocityGate:
                let l = euclideousPhoneVelGatePanel(box: p.size)
                if l.cellH < 24 - eps || !inside(drawn(l.cellFrame(.vel, column: 0, row: 4)), area) || drawn(CGRect(x: 0, y: 0, width: 1, height: l.contentBottom)).maxY > v.height + eps { out.append("VEL/GATE") }
            case .out:
                let l = outKeyFrames(panel: p.size, tabRow: false)      // the M and S keys (Paul 2026-12-31), with every floor of OUT GRID amendment 1 §1.10
                if l.underFloor || abs(l.size.width - v.width) > eps || abs(l.size.height - v.height) > eps { out.append("OUT") }
            }
        }
        return out
    }

    // MARK: test 7 — 3.10's table

    func testTheThreeDrawnSizes() {
        func r(_ a: CGRect, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, dx: CGFloat = 0, dy: CGFloat = 0, _ n: String) {
            for (g, e) in zip([a.minX + dx, a.minY + dy, a.width, a.height], [x, y, w, h]) { XCTAssertEqual(g, e, accuracy: 0.05, n) }
        }
        func row(_ L: EuclideousPhoneLayout) -> CGRect { L.header.reduce(L.header[0]) { $0.union($1) } }
        func step(_ L: EuclideousPhoneLayout) -> CGFloat { (euclideousPhoneStripParts(L.strips[0], variant: L.variant).steps.width - 15 * 2) / 16 }
        func grids(_ L: EuclideousPhoneLayout, riff: (CGFloat, CGFloat), stack: (CGFloat, CGFloat), vel: (CGFloat, CGFloat), out: (CGFloat, CGFloat), _ n: String) {
            func size(_ g: EuclideousPhoneGrid) -> CGSize { euclideousPhoneGridPanel(view: L.view.size, g).size }
            let c = euclideousPhoneChords(view: L.view.size, steps: 8), a = euclideousPhoneRiffPanel(box: size(.riff)), s = euclideousStackGridLayout(box: size(.stack), phone: true), v = euclideousPhoneVelGatePanel(box: size(.velocityGate)), o = outGridFrames(panel: size(.out), tabRow: false)
            for (g, e) in [(c.cellW, riff.0), (c.rowH, riff.1), (a.cellW, riff.0), (a.rowH, riff.1), (s.colW, stack.0), (s.rowH, stack.1), (v.riff.cellW, vel.0), (v.cellH, vel.1), (o.buttonW, out.0), (o.rowH, out.1)] { XCTAssertEqual(g, e, accuracy: 0.08, n) }
            print("MINIS grids \(n): CHORDS, RIFF \(f(a.cellW)) × \(f(a.rowH)); STACK \(f(s.colW)) × \(f(s.rowH)); VEL and GATE \(f(v.riff.cellW)) × \(f(v.cellH)); OUT \(f(o.buttonW)) × \(f(o.rowH))")
        }
        let U = euclideousPhoneLayout(room(402, 874, top: 62, bottom: 34, app: true)); XCTAssertEqual(U.shape, .upright); XCTAssertEqual(U.variant, .tall); XCTAssertEqual(U.scale, 1)
        r(U.transport, 6, 68, 390, 44, dy: 62, "transport"); r(row(U), 6, 118, 390, 44, dy: 62, "header"); r(U.lanesPanel, 6, 168, 390, 313, dy: 62, "lanes"); r(U.box, 6, 487, 390, 347, dy: 62, "box")
        XCTAssertEqual(U.strips[0].height, 74); XCTAssertEqual(step(U), 15.6, accuracy: 0.05); XCTAssertEqual(U.view.size, CGSize(width: 378, height: 289)); XCTAssertEqual(U.key.width, 120, accuracy: 0.5)
        XCTAssertEqual([U.riffMaster.width, U.undo.width, U.redo.width, U.load.width, U.settings.width, U.stackMaster.width], [51, 36, 36, 36, 36, 51])
        grids(U, riff: (39.6, 28), stack: (82.3, 30.6), vel: (39.6, 28), out: (39.5, 61.3), "UPRIGHT")
        let S = euclideousPhoneLayout(room(874, 402, top: 20, bottom: 20, side: 62, app: true)); XCTAssertEqual(S.shape, .side); XCTAssertEqual(S.variant, .short); XCTAssertEqual(S.scale, 1)
        r(S.transport, 62, 26, 372, 44, dx: 62, dy: 20, "transport"); r(row(S), 62, 76, 372, 44, dx: 62, dy: 20, "header"); r(S.lanesPanel, 62, 126, 372, 250, dx: 62, dy: 20, "lanes"); r(S.box, 440, 26, 372, 350, dx: 62, dy: 20, "box")
        XCTAssertEqual(S.strips[0].height, 57.75, accuracy: eps); XCTAssertEqual(step(S), 12.7, accuracy: 0.05); XCTAssertEqual(S.view.size, CGSize(width: 360, height: 292)); XCTAssertEqual(S.key.width, 114, accuracy: 0.5)
        XCTAssertEqual([S.settings.width, S.riffMaster.width, S.undo.width, S.load.width, S.stackMaster.width], [30, 44, 36, 36, 52])
        grids(S, riff: (37.4, 28.4), stack: (77.8, 31), vel: (37.4, 28.4), out: (37.3, 62), "SIDE")
        let T = euclideousPhoneLayout(room(1194, 270, app: false)); XCTAssertEqual(T.shape, .strip); XCTAssertEqual(T.scale, 1); XCTAssertEqual(T.transport, .zero)
        r(row(T), 4, 4, 600, 44, "header"); r(T.lanesPanel, 4, 52, 600, 214, "lanes"); r(T.box, 608, 4, 582, 262, "box")
        XCTAssertEqual(T.strips[0].height, 49.25, accuracy: eps); XCTAssertEqual(step(T), 27.1, accuracy: 0.05); XCTAssertEqual(T.view.size, CGSize(width: 480, height: 250)); XCTAssertEqual(T.key.width, 320, accuracy: 0.5)
        XCTAssertEqual([T.settings.width, T.riffMaster.width, T.undo.width, T.load.width, T.stackMaster.width], [29, 44, 44, 44, 51])
        grids(T, riff: (52.4, 24.3), stack: (107.8, 25.8), vel: (52.4, 24.1), out: (52.3, 51.5), "STRIP")
    }

    // MARK: test 7 — every size

    private func check(_ L: EuclideousPhoneLayout, _ r: EuclideousPhoneRoom, _ name: String) {
        let page = CGRect(origin: .zero, size: L.size), pad = M.pad(L.shape)
        let full = euclideousPhoneFullSize(L.shape); if r.size.width <= full.width + eps && r.size.height <= full.height + eps { XCTAssertLessThanOrEqual(L.scale, 1, "\(name): larger than life in a room no bigger than the full one") }      // BIG ROOMS
        XCTAssertEqual(L.size.width * L.scale, r.size.width, accuracy: 0.01, name); XCTAssertEqual(L.size.height * L.scale, r.size.height, accuracy: 0.01, name)
        let blocks = [L.transport, L.lanesPanel, L.box].filter { $0 != .zero } + L.header
        for (i, a) in blocks.enumerated() { XCTAssertTrue(inside(a, page), "\(name): block \(i) \(a)"); for b in blocks[(i + 1)...] { XCTAssertFalse(a.insetBy(dx: eps, dy: eps).intersects(b), "\(name): \(a) over \(b)") } }
        XCTAssertGreaterThanOrEqual(min(L.lanesPanel.minX, page.maxX - L.box.maxX), (L.shape == .upright || !r.insetLeading ? pad : 0) - eps, name)
        XCTAssertEqual(L.transport == .zero, !r.app); XCTAssertEqual(L.key == .zero, !r.key); if r.key { XCTAssertGreaterThanOrEqual(L.key.width, 98 - eps, name); XCTAssertGreaterThanOrEqual(L.undo.width, 33.5, name) }
        for (a, b) in zip(L.header, L.header.dropFirst()) { XCTAssertGreaterThanOrEqual(b.minX - a.maxX, 4 - eps, "\(name): the header's gaps") }
        for i in L.header { XCTAssertEqual(i.height, 44); XCTAssertGreaterThanOrEqual(i.width, 29 - eps, name) }
        // §5
        for (i, s) in L.strips.enumerated() {
            XCTAssertTrue(inside(s, L.lanesPanel)); if i > 0 { XCTAssertEqual(s.minY - L.strips[i - 1].maxY, 3, accuracy: eps) }
            XCTAssertGreaterThanOrEqual(s.height, M.stripMinH - eps, name); XCTAssertLessThanOrEqual(s.height, 96 + eps)
            let p = euclideousPhoneStripParts(s, variant: L.variant), parts = [p.edit, p.playRiff, p.steps, p.playStack] + (L.variant == .tall ? [p.count] : [])
            for (j, a) in parts.enumerated() { XCTAssertTrue(inside(a, s), "\(name): strip part \(j)"); for b in parts[(j + 1)...] { XCTAssertFalse(a.insetBy(dx: eps, dy: eps).intersects(b), "\(name): strip parts overlap") } }
            XCTAssertTrue(inside(p.edit, p.editHit)); XCTAssertFalse(p.editHit.insetBy(dx: eps, dy: eps).intersects(p.playRiff)); XCTAssertGreaterThanOrEqual(p.editHit.width, L.variant == .tall ? 44 : 27)
            XCTAssertGreaterThanOrEqual(p.editHit.height, L.variant == .tall ? 30 : s.height)
            // test 9: the masters stand over the PLAY buttons
            let a = L.riffMaster, b = L.stackMaster
            XCTAssertEqual(a.maxX, p.playRiff.maxX, accuracy: eps, name); XCTAssertEqual(b.minX, p.playStack.minX, accuracy: eps, name); XCTAssertEqual(b.maxX, L.lanesPanel.maxX, accuracy: eps)
        }
        // §6
        XCTAssertGreaterThanOrEqual(L.view.width, M.viewMinW - eps, name); XCTAssertGreaterThanOrEqual(L.view.height, M.viewMinH - eps, name)
        XCTAssertTrue(inside(L.tabs, L.box) && inside(L.view, L.box)); XCTAssertFalse(L.tabs.intersects(L.view))
        XCTAssertEqual(brokenGrids(L.view.size), [], "\(name): grids"); XCTAssertEqual(melodicLaneTabsNotWhole(L.view.size, grow: true), [], "\(name): lane tabs")
        XCTAssertEqual(L.page, L.shape == .upright ? L.lanesPanel.union(L.box) : L.box)
        XCTAssertLessThanOrEqual(L.lanesPanel.width, 600); XCTAssertLessThanOrEqual(L.box.width, 600); XCTAssertLessThanOrEqual(L.box.height, 600); if L.shape != .upright { XCTAssertLessThanOrEqual(L.box.maxY, L.lanesPanel.maxY + eps) }
    }

    func testEverySize() {
        for c in cases() {
            let L = euclideousPhoneLayout(c.room); check(L, c.room, c.name)
            XCTAssertEqual(L.shape, c.shape, c.name)
            let all = euclideousPhoneResetsCardY(viewH: L.view.height) > 0
            print("MINIS \(c.name): \(L.shape.rawValue.uppercased()) \(L.variant == .tall ? "TALL" : "SHORT") ×\(f(L.scale)) strip \(f(L.strips[0].height)) view \(f(L.view.width)) × \(f(L.view.height)) key \(f(L.key.width)) RESETS ALL row \(all ? "yes" : "no")")
        }
        for s in EuclideousPhoneShape.allCases { for app in [true, false] where !(app && s == .strip) { let m = M.minSize(s, app: app); print("MINIS smallest \(s.rawValue.uppercased()) \(app ? "app" : "plug-in"): \(f(m.width)) × \(f(m.height))") } }
    }

    /// Every size in between too: nothing is ever not whole, and below a shape's smallest size the page is that size, scaled.
    func testNoSizeBreaksAnything() {
        for app in [true, false] { for key in [true, false] { for w in stride(from: CGFloat(200), through: 1400, by: 53) { for h in stride(from: CGFloat(160), through: 1400, by: 41) {
            let r = room(w, h, app: app, key: key), L = euclideousPhoneLayout(r), need = M.minSize(L.shape, app: app); check(L, r, "\(app) \(w) × \(h)")
            // BIG ROOMS: under the smallest size the page is drawn smaller, past the full one larger, and never so much larger that the room would be under the smallest size
            let most = min(w / need.width, h / need.height), full = euclideousPhoneFullSize(L.shape)
            XCTAssertEqual(L.scale, most <= 1 ? most : max(1, min(most, max(w / full.width, h / full.height))), accuracy: 1e-9, "\(w) × \(h)")
            XCTAssertGreaterThanOrEqual(L.size.width, need.width - eps); XCTAssertGreaterThanOrEqual(L.size.height, need.height - eps)
            if app { XCTAssertNotEqual(L.shape, .strip, "3.4") }
            // a room wider than tall is UPRIGHT only where that covers more of it, and never one as wide for its height as a phone on its side (1.9 to 1 at the least)
            if h >= w { XCTAssertEqual(L.shape, .upright) } else if L.shape == .upright { XCTAssertGreaterThan(euclideousPhoneCover(.upright, r), euclideousPhoneCover(.side, r), "\(w) × \(h)"); XCTAssertLessThan(w / h, 1.5, "\(w) × \(h)") }
        } } } }
        // the seams, a quarter of a point at a time
        for h in stride(from: CGFloat(250), through: 420, by: 0.25) { let r = room(1194, h, app: false), L = euclideousPhoneLayout(r); check(L, r, "1194 × \(h)"); XCTAssertEqual(L.shape == .strip, h < 320, "\(h): SIDE's view would be under 250") }
        for h in stride(from: CGFloat(640), through: 900, by: 0.25) { let r = room(402, h, app: true), L = euclideousPhoneLayout(r); check(L, r, "402 × \(h)"); XCTAssertEqual(L.variant == .tall, h >= 739, "\(h): TALL while the view keeps 250") }
    }

    /// BIG ROOMS (Paul 2026-12-30, on pictures of Mini Melodic in AUM on his iPad): every iPhone's page is as it was, and a room past the largest iPhone's has that page, larger, in place of a page that sat centred with a stretched box.
    func testBigRooms() {
        typealias B = EuclideousPhoneBarMetrics
        // every iPhone, both Minis, app and plug-in, both ways up: no larger than life, and in a room no bigger than the full one
        for c in cases() where !c.name.contains("window") && !Self.pads.contains(where: { c.name.hasSuffix("\(f($0.0)) × \(f($0.1))") }) {
            for bar in [false, true] where c.room.key || !bar {
                var r = c.room; r.bar = bar
                let L = euclideousPhoneLayout(r), full = euclideousPhoneFullSize(L.shape)
                XCTAssertEqual(L.shape, c.shape, c.name); XCTAssertLessThanOrEqual(L.scale, 1, c.name); XCTAssertEqual(euclideousPhoneZoom(L.shape, r), 1, c.name)
                XCTAssertLessThanOrEqual(r.size.width, full.width, c.name); XCTAssertLessThanOrEqual(r.size.height, full.height, c.name)
            }
        }
        func melodic(_ w: CGFloat, _ h: CGFloat) -> EuclideousPhoneRoom { var r = room(w, h, app: false); r.bar = true; return r }
        // Paul's second picture: AUM's window at its largest on an upright iPad Pro 11. The page fills it from edge to edge, 1.36 times life size; its box is 342 tall, where it was 587
        let tall = euclideousPhoneLayout(melodic(834, 1100))
        XCTAssertEqual(tall.shape, .upright); XCTAssertEqual(tall.scale, 834 / 612, accuracy: 1e-9); XCTAssertEqual(tall.size.width, 612, accuracy: eps); XCTAssertEqual(tall.size.height, 1100 * 612 / 834, accuracy: eps)
        XCTAssertEqual(tall.box.height, B.boxH, accuracy: eps); XCTAssertEqual(tall.lanesPanel.minX, 6, accuracy: eps); XCTAssertEqual(tall.lanesPanel.maxX, 606, accuracy: eps)
        XCTAssertEqual(tall.settings.minY, 6, accuracy: eps); XCTAssertEqual(tall.bar.maxY, tall.size.height - 6, accuracy: eps); XCTAssertEqual(tall.strips[0].height, 84.04, accuracy: 0.01)
        // his first: the same window with AUM's own rows in view, a little wider than tall. UPRIGHT now, filling the height and nine tenths of the width, where SIDE left a third of the height empty
        let r = melodic(834, 777), wide = euclideousPhoneLayout(r)
        XCTAssertEqual(wide.shape, .upright); XCTAssertEqual(wide.scale, 777 / 637, accuracy: 1e-9); XCTAssertEqual(wide.size.height, 637, accuracy: eps)
        XCTAssertEqual(euclideousPhoneCover(.upright, r), 0.895, accuracy: 0.001); XCTAssertEqual(euclideousPhoneCover(.side, r), 0.663, accuracy: 0.001)
        XCTAssertEqual(wide.settings.minY, 6, accuracy: eps); XCTAssertEqual(wide.bar.maxY, 631, accuracy: eps)
        // an iPad on its side stays SIDE, larger: two columns at their narrowest fill the width
        let side = euclideousPhoneLayout(melodic(1194, 790))
        XCTAssertEqual(side.shape, .side); XCTAssertEqual(side.scale, 1194 / 680, accuracy: 1e-9); XCTAssertEqual(side.box.height, 408, accuracy: eps)
        // the seam: at the full size nothing is larger, a point past it is
        for (s, bar) in [(EuclideousPhoneShape.upright, true), (.upright, false), (.side, true), (.side, false)] {
            let z = euclideousPhoneFullSize(s); var at = room(z.width, z.height, app: false); at.bar = bar; var past = room(z.width + 1, z.height + 1, app: false); past.bar = bar
            XCTAssertEqual(euclideousPhoneZoom(s, at), 1); XCTAssertGreaterThan(euclideousPhoneZoom(s, past), 1); XCTAssertEqual(euclideousPhoneZoom(.strip, past), 1)
        }
        // Mini Drums, the same two windows
        let drums = euclideousPhoneLayout(room(834, 1100, app: false, key: false)); XCTAssertEqual(drums.shape, .upright); XCTAssertEqual(drums.scale, 834 / 612, accuracy: 1e-9); XCTAssertEqual(drums.variant, .tall)
        XCTAssertEqual(euclideousPhoneLayout(room(834, 777, app: false, key: false)).shape, .upright)
    }

    /// §3.1: Fourfold's page never has it, and a view with no size yet is still a page.
    func testFourfoldNeverUsesIt() {
        for w in stride(from: CGFloat(300), through: 1400, by: 110) { for h in stride(from: CGFloat(200), through: 1400, by: 110) { for m in [EuclideousCompactMode.off, .auto, .always] {
            let z = fourfoldPageSizing(view: CGSize(width: w, height: h), bottomInset: 20, compactMode: m); XCTAssertNotEqual(z.sizeClass, .phone); XCTAssertNil(z.phone)
        } } }
        for p in [FourfoldProduct.miniMelodic, .miniDrums] {
            let z = fourfoldPageSizing(view: .zero, bottomInset: 0, compactMode: .off, product: p); XCTAssertEqual(z.sizeClass, .phone); XCTAssertFalse(z.known); XCTAssertNotNil(z.phone)
            let y = fourfoldPageSizing(view: CGSize(width: 402, height: 812), bottomInset: 34, compactMode: .off, product: p, app: true)
            var want = room(402, 778, app: true, key: p == .miniMelodic); want.bar = p.features.gridBar; want.split = p.features.split      // MINI SPLIT §2 · MINI MELODIC 2 §2: Mini Melodic's page has the grid bar
            XCTAssertEqual(y.phone, euclideousPhoneLayout(want)); XCTAssertEqual(y.fit.renderSize, y.phone?.size)
        }
        // Fourfold's own grids: what they were before the Minis' numbers came in beside them
        let box = CGSize(width: 361.33, height: 313), r = euclideousRiffPanelLayout(box: box, phone: false), v = euclideousVelGatePanelLayout(box: box, phone: false), s = euclideousStackGridLayout(box: box)
        typealias R = EuclideousRiffPanelMetrics
        XCTAssertEqual([r.rowGap, r.gridToRails, r.railH, r.railGap], [R.rowGap, R.gridToRails, R.railH, R.railGap]); XCTAssertEqual(r, euclideousRiffPanelLayout(box: box)); XCTAssertEqual(v, euclideousVelGatePanelLayout(box: box)); XCTAssertEqual(s, euclideousStackGridLayout(box: box, phone: false))
    }

    // MARK: test 8 — there and back

    func testAResizeThereAndBackIsAFreshPage() {
        // (That the box, the tabs, the open lane and undo stay is `FourfoldMiniUITests.testATurnKeepsEverything`: it takes a page.)
        let up = room(402, 874, top: 62, bottom: 34, app: true), side = room(874, 402, bottom: 20, side: 62, app: true), wide = room(1194, 335, app: false), strip = room(1194, 270, app: false)
        let fresh = [up, side, wide, strip].map(euclideousPhoneLayout)
        XCTAssertEqual(fresh.map(\.shape), [.upright, .side, .side, .strip])
        for (a, b) in [(0, 1), (2, 3)] { let r = [up, side, wide, strip]; _ = euclideousPhoneLayout(r[b]); XCTAssertEqual(euclideousPhoneLayout(r[a]), fresh[a]); XCTAssertEqual(euclideousPhoneLayout(r[b]), fresh[b]) }
    }

    /// 3.3: 6 from a side with no safe-area inset, and hard against one that has it: a notch on one side alone.
    func testAnInsetOnOneSide() {
        for (lead, trail) in [(true, false), (false, true), (true, true), (false, false)] {
            let L = euclideousPhoneLayout(EuclideousPhoneRoom(size: CGSize(width: 800, height: 382), insetLeading: lead, insetTrailing: trail, app: true, key: true))
            XCTAssertEqual(L.shape, .side); XCTAssertEqual(L.scale, 1)
            XCTAssertEqual(L.lanesPanel.minX, lead ? 0 : 6, accuracy: eps); XCTAssertEqual(L.box.maxX, trail ? 800 : 794, accuracy: eps); XCTAssertEqual(L.box.minX - L.lanesPanel.maxX, 6, accuracy: eps); XCTAssertEqual(L.box.width, L.lanesPanel.width, accuracy: eps)
        }
    }

    // MARK: §4, test 15 — the header's words

    /// Paul 2026-12-28: "The playing chord is essential". Every key with every length of chord name, both in full, at every size.
    func testTheKeyButton() {
        typealias H = EuclideousHeaderStatusMetrics; typealias F = EuclideousPhoneKeyFit
        let keys = (0..<12).flatMap { root in ScaleType.allCases.map { euclideousKeyLabel(root: root, type: $0) } }, longest = keys.max { $0.count < $1.count }!
        XCTAssertEqual(longest, "C# CHROMATIC")
        for c in cases() where c.room.key {
            let L = euclideousPhoneLayout(c.room), slot = L.key.width
            for k in keys { for n in 1...F.longestChord {
                let cw = H.statusTextWidth(n, size: H.nameSize), nw = H.statusTextWidth(n + 2, size: H.nextSize), a = euclideousPhoneKeyFit(slot: slot, key: k, chordW: cw, nextW: nw, shape: L.shape)
                let used = a.stacked ? max(F.smallKeyWidth(k), H.statusTextWidth(n, size: F.chordSize)) : H.keyWidth(k) + 13 + cw + (a.next ? 6 + nw : 0)
                XCTAssertLessThanOrEqual(used + 2 * a.pad + 16, slot + eps, "\(c.name): \(k), \(n)"); XCTAssertGreaterThanOrEqual(a.pad, 2)
                XCTAssertEqual(a.stacked, slot < F.lineMinW, "\(c.name): the look is the slot's alone"); if a.next { XCTAssertEqual(L.shape, .strip) }
            } }
        }
        XCTAssertLessThanOrEqual(F.smallKeySize * 1.2 + F.lineGap + F.chordSize * 1.2, EuclideousPhoneMetrics.headerH, "two lines in the header's height")
        print("MINIS key: the longest is \(longest), \(f(H.keyWidth(longest))) wide; one line from \(f(F.lineMinW))")
    }

    /// §6.8: STACK, FILL, RIFF and Mini Drums' POOL and KIT end at the view's bottom in every size, nothing under Fourfold's own; and Fourfold's own are as they were.
    func testTheLaneTabsTakeTheHeight() {
        for c in cases() {
            let v = euclideousPhoneLayout(c.room).view.size, W = v.width, H = v.height
            let s = euclideousPlayAsRowsLayout(contentAreaH: H, fullWidth: W, grow: true), s0 = euclideousPlayAsRowsLayout(contentAreaH: H, fullWidth: W)
            let r = euclideousRiffTabLayout(contentAreaH: H, fullWidth: W, grow: true), r0 = euclideousRiffTabLayout(contentAreaH: H, fullWidth: W)
            XCTAssertGreaterThanOrEqual(s.rowHeight, 28 - eps, c.name); XCTAssertEqual(s0.rowHeight, 28); XCTAssertLessThanOrEqual(r0.gridCell, 8); XCTAssertEqual(r0.bandHeight, 49)
            XCTAssertGreaterThanOrEqual(r.gridCell, r0.gridCell - eps, c.name); XCTAssertEqual(r.outputRowTop + r.outputRowHeight, H, accuracy: 0.01, c.name)
            XCTAssertLessThanOrEqual(r.labelTop + r.labelHeight, r.rowAHeight + eps, c.name)
            if H >= 226 { XCTAssertEqual(s.emitRow.maxY, H, accuracy: 0.01, c.name) }
            for drum in [false, true] {
                let f = euclideousFillTabV2Layout(box: v, loop: 8, drum: drum, grow: true), f0 = euclideousFillTabV2Layout(box: v, loop: 8, drum: drum)
                XCTAssertEqual(f.swell.maxY, H, accuracy: 0.01, c.name); XCTAssertLessThanOrEqual(f0.rowH, 36); XCTAssertLessThanOrEqual(f0.rollH, 69.5); XCTAssertGreaterThanOrEqual(f.rowH, f0.rowH - eps)
                XCTAssertEqual(euclideousFillV2SegRow(tileSize: f.hits.size).height, 19 + max(0, f.rowH - 36), accuracy: 0.01)
            }
            let p = euclideousDrumKitCardLayout(width: W, height: H, grow: true), k = euclideousKitCardLayout(width: W, height: H, subOptions: true, grow: true)
            XCTAssertLessThanOrEqual(p.out.maxY, H + 0.01, c.name); XCTAssertGreaterThan(p.out.maxY, H - 1, c.name); XCTAssertEqual(k.rows.last!.maxY, H, accuracy: 0.01, c.name)
            XCTAssertLessThanOrEqual(euclideousKitCardLayout(width: W, height: H, subOptions: true).scale, 1)
        }
    }

    func testTheTabs() {
        typealias T = EuclideousPhoneTabMetrics
        for c in cases() {
            let L = euclideousPhoneLayout(c.room), f: FourfoldFeatures = c.room.key ? .miniMelodic : .drumsBeforeTheSplit, drum = !c.room.key
            let grids = EuclideousPhoneGrid.list(drum: drum).map { $0.label(drum: drum) }, lanes = euclideousLaneStripOrder(drum: drum, features: f).map { $0.label(drum: drum) }
            for (words, lane) in [(grids, false), (lanes, true)] {
                let cells = euclideousPhoneTabs(size: L.tabs.size, words: words, lane: lane, shape: L.shape), area = CGRect(origin: .zero, size: L.tabs.size), font = T.font(lane: lane, L.shape)
                XCTAssertEqual(cells.count, words.count)
                for (i, x) in cells.enumerated() {
                    XCTAssertTrue(inside(x.fill, x.hit) && inside(x.hit, area)); XCTAssertGreaterThanOrEqual(x.hit.width, 44 - eps); XCTAssertGreaterThanOrEqual(x.hit.height, 34, "\(c.name) \(words[i])")
                    XCTAssertGreaterThanOrEqual(x.fill.width - T.word(words[i], font), 0, "\(c.name): \(words[i]) is whole")
                    if i > 0 { XCTAssertEqual(L.shape == .strip ? x.hit.minY : x.hit.minX, L.shape == .strip ? cells[i - 1].hit.maxY : cells[i - 1].hit.maxX, accuracy: eps, "no dead gap") }
                }
                XCTAssertEqual(cells.reduce(0) { $0 + $1.hit.width * $1.hit.height }, area.width * area.height, accuracy: 0.1)
                if !lane || L.shape == .strip { XCTAssertEqual(Set(cells.map { (($0.fill.width + $0.fill.height) * 100).rounded() }).count, 1, "equal cells") }
            }
        }
        XCTAssertEqual(EuclideousPhoneGrid.list(drum: false).map { $0.label() }, ["CHORDS", "RIFF", "STACK", "VEL/GATE", "OUT"]); XCTAssertEqual(EuclideousPhoneGrid.list(drum: true).map { $0.label(drum: true) }, ["KIT", "VEL/GATE", "OUT"])
        XCTAssertEqual(euclideousLaneStripOrder(drum: false, features: .miniMelodic).map { $0.label(drum: false) }, ["EUCLID", "RIFF", "STACK", "VELOCITY", "GATE"])
        XCTAssertEqual(euclideousLaneStripOrder(drum: true, features: .miniDrums).map { $0.label(drum: true) }, ["POOL", "EUCLID", "KIT", "VELOCITY", "GATE", "FILL"])
    }

    // MARK: test 10 — the box

    func testTheBox() {
        XCTAssertEqual(EuclideousPhoneBox(features: .drumsBeforeTheSplit, drums: true).grid, .stack, "6.5: KIT")
        var b = EuclideousPhoneBox(features: .drumsBeforeTheSplit, drums: true)      // (MINI MELODIC 2: Mini Melodic's box has the grids in a bar of their own, `MiniMelodic2LayoutTests`; this is the box Mini Drums keeps)
        XCTAssertNil(b.lane); XCTAssertEqual(b.spoken, "Grids")
        b.tapGrid(.velocityGate); b.tapEdit(1); XCTAssertEqual(b.edited, 1); XCTAssertEqual(b.spoken, "Lane 2")
        b.tapEdit(3); XCTAssertEqual(b.edited, 3, "lane to lane"); b.tapEdit(3); XCTAssertNil(b.edited, "the one that is on goes back"); XCTAssertEqual(b.grid, .velocityGate, "to the grid it left")
        // the key panel over a grid, and over a lane
        var was = b; b.tapKey(); XCTAssertTrue(b.key); XCTAssertEqual(b.spoken, "Key"); b.tapKey(); XCTAssertEqual(b, was)
        b.tapEdit(2); was = b; b.tapKey(); XCTAssertNil(b.edited, "no strip is lit"); b.tapKey(); XCTAssertEqual(b, was); b.tapKey(); b.closeKey(); XCTAssertEqual(b, was)
        b.tapKey(); b.tapEdit(2); XCTAssertEqual(b.edited, 2, "its own edit button shows the lane"); XCTAssertFalse(b.key)
        b.tapKey(); b.tapEdit(0); XCTAssertEqual(b.edited, 0); b.tapEdit(0); b.tapKey(); b.tapGrid(.riff); XCTAssertFalse(b.key); XCTAssertEqual(b.grid, .riff)
    }

    // MARK: test 11 — CHORDS

    func testChords() {
        let v = CGSize(width: 378, height: 289), C = euclideousPhoneChords(view: v, steps: 8), R = euclideousPhoneRiffPanel(box: euclideousPhoneGridPanel(view: v, .riff).size)
        let o = euclideousPhoneGridPanel(view: v, .riff).offset
        for c in 0..<8 { for r in 0..<8 {   // exactly RIFF's frame
            let a = C.cell(c, r), b = R.cellFrame(column: c, rank: 8 - r).offsetBy(dx: o.x, dy: o.y)
            for (x, y) in zip([a.minX, a.minY, a.width, a.height], [b.minX, b.minY, b.width, b.height]) { XCTAssertEqual(x, y, accuracy: 0.01) }
            let at = C.cell(at: CGPoint(x: a.midX, y: a.midY)); XCTAssertEqual(at?.column, c); XCTAssertEqual(at?.row, r)
        } }
        XCTAssertNil(C.cell(at: CGPoint(x: 10, y: 10)), "a label"); XCTAssertEqual(C.time.height, 41); XCTAssertEqual(C.time.maxY, 289); XCTAssertEqual(C.stepsTile.minX - C.time.maxX, 4)
        XCTAssertEqual(euclideousPhoneChords(view: v, steps: 10).gap, 3); XCTAssertEqual(euclideousPhoneChords(view: v, steps: 11).gap, 2)
        // 7.4: names. At 16 STEPS a cell has no room for three letters, so none is drawn over its edge
        XCTAssertEqual(C.nameSize, 12.5); XCTAssertTrue(C.nameFits("Cm7")); XCTAssertEqual(euclideousPhoneChords(view: v, steps: 16).nameSize, 9); XCTAssertTrue(euclideousPhoneChords(view: v, steps: 16).nameFits("Cm")); XCTAssertFalse(euclideousPhoneChords(view: v, steps: 16).nameFits("C\u{266F}dim"))
        for w in [CGFloat(348), 351, 352, 360, 378] { XCTAssertTrue(euclideousPhoneChords(view: CGSize(width: w, height: 292), steps: 16).nameFits("C\u{266F}m"), "test 15: three characters at 16 STEPS, \(w) wide") }
        // a tap writes what HARMONY's grid writes
        var p = MachineParams(), h = p
        for (c, row) in [(0, 4), (3, 7), (15, 2)] { euclideousPhoneSetChord(&p, column: c, row: row); var a = h.chordsDegreesResolved16(); a[c] = euclideousChordsRowDegree(row == 7 ? 11 : row)!; h.chordsDegrees = a }
        XCTAssertEqual(p, h, "the same fields, and no colours where there were none")
        // STEPS 8 to 5 to 8 keeps the columns
        p.chordsSteps = 8; let was = p; p.chordsSteps = 5; euclideousPhoneSetChord(&p, column: 1, row: 3); p.chordsSteps = 8
        XCTAssertEqual(Array(p.chordsDegreesResolved16()[5...]), Array(was.chordsDegreesResolved16()[5...]))
        // 7.6: a borrowed and a coloured chord
        for minor in [true, false] { let rows: [Int] = minor ? [4, 3, 1, 6] : [6, 3, 5, 1]; for i in 0..<4 { let row = rows[i]
            let at = euclideousPhoneChordRow(degree: 8 + i, minorKey: minor)!; XCTAssertTrue(at.borrowed); XCTAssertEqual(at.row, row)
            // the built label's numeral is that row's
            let numeral = String(euclideousBorrowedRowLabel(row: i, minorKey: minor).uppercased().filter { $0 == "I" || $0 == "V" }), numerals = ["I", "II", "III", "IV", "V", "VI", "VII"]
            XCTAssertEqual(numeral, numerals[row], "\(minor) \(i)")
        } }
        XCTAssertNil(euclideousPhoneChordRow(degree: -1, minorKey: false), "it carries on: nothing is set there"); XCTAssertEqual(euclideousPhoneChordRow(degree: 7, minorKey: true)?.row, 7)
        var q = MachineParams(); q.chordsDegrees = [9, 2] + Array(repeating: 0, count: 14); q.chordsColours = [0, 3] + Array(repeating: 1, count: 14)
        euclideousPhoneSetChord(&q, column: 0, row: 0); euclideousPhoneSetChord(&q, column: 1, row: 5)
        XCTAssertEqual(Array(q.chordsDegreesResolved16()[0..<2]), [0, 5]); XCTAssertEqual(Array(q.chordsColoursResolved16()[0..<3]), [0, 0, 1], "the column's colour goes, the others' stay")
    }

    // MARK: test 12 — the key panel

    func testTheKeyPanel() {
        XCTAssertEqual(euclideousPhoneScales.map(\.label), ["MAJOR", "MINOR", "HARM MIN", "MEL MIN", "DORIAN", "PHRYGIAN", "LYDIAN", "MIXO"]); XCTAssertEqual(Set(euclideousPhoneScales), Set(ScaleType.allCases.filter { $0.intervals.count == 7 }), "every scale of seven notes")
        for c in cases() where c.room.key {
            let v = euclideousPhoneLayout(c.room).view.size, K = euclideousPhoneKeyLayout(view: v), all = K.roots + K.scales, area = CGRect(origin: .zero, size: v)
            XCTAssertEqual(all.count, 20); XCTAssertTrue(all.allSatisfy { inside($0, area) && $0.width >= 44 && $0.height >= 44 }, c.name); XCTAssertEqual(K.scales[7].maxY, v.height, accuracy: eps); XCTAssertEqual(K.roots[11].maxX, v.width, accuracy: eps)
            XCTAssertEqual(K.scales[0].minY - K.roots[6].maxY, 12, accuracy: eps); XCTAssertEqual(K.roots[6].minY - K.roots[0].maxY, 4, accuracy: eps); XCTAssertEqual(K.roots[0].height / K.scales[0].height, 27.0 / 23.0, accuracy: eps)
        }
    }

    // MARK: §5.3 the count

    func testTheCount() {
        var lines = (0..<4).map { _ in EuclidLine(noteSel: .all) }
        lines[0].pulses = 7; lines[0].steps = 16; lines[1].pulses = 3; lines[1].steps = 8
        XCTAssertEqual(euclideousPhoneCount(lane: 0, lines: lines).text, "7/16"); XCTAssertEqual(euclideousPhoneCount(lane: 0, lines: lines).spoken, "7 of 16 hits"); XCTAssertEqual(euclideousPhoneCount(lane: 1, lines: lines).text, "3/8")
    }

    // MARK: §4.7 the app's transport row

    func testTheTransportRow() {
        for w in stride(from: CGFloat(360), through: 600, by: 0.5) {
            let t = euclideousPhoneTransport(width: w), r = t.all, row = CGRect(x: 0, y: 0, width: w, height: 44)
            XCTAssertTrue(r.allSatisfy { inside($0, row) && $0.height == 44 }); XCTAssertEqual(r[0].minX, 0); XCTAssertEqual(r[5].maxX, w, accuracy: eps)
            XCTAssertEqual(zip(r, r.dropFirst()).map { $1.minX - $0.maxX }.map { ($0 * 1000).rounded() / 1000 }, [4, 10, 0, 0, 10]); XCTAssertEqual([t.play, t.stop, t.minus, t.plus, t.position].map(\.width), [44, 44, 44, 44, 76])
            XCTAssertGreaterThanOrEqual(t.tempo.width, 74)
        }
        let range = 30.0...300.0
        XCTAssertEqual(euclideousPhoneTempoDrag(from: 120, dx: 30, dy: 0, range: range), 130, "right is faster"); XCTAssertEqual(euclideousPhoneTempoDrag(from: 120, dx: 0, dy: -30, range: range), 130, "up is faster")
        XCTAssertEqual(euclideousPhoneTempoDrag(from: 120, dx: 0, dy: 30, range: range), 110); XCTAssertEqual(euclideousPhoneTempoDrag(from: 120.4, dx: 0, dy: 0, range: range), 120, "whole numbers")
        XCTAssertEqual(euclideousPhoneTempoDrag(from: 290, dx: 300, dy: 0, range: range), 300); XCTAssertEqual(euclideousPhoneTempoDrag(from: 40, dx: -300, dy: 0, range: range), 30)
    }

    // MARK: §6.8, §6.9 the lane tabs' own rows and pop-ups

    func testTheAllRowAtThePhonesWidth() {
        for w in stride(from: M.viewMinW, through: 586, by: 0.5) {
            let row = CGRect(x: 0, y: 0, width: w, height: 46)
            for n in 0...EuclideousRestartChain.maxLinks {
                let L = euclideousPhoneAllRowLayout(width: w, height: 46, count: n)
                var r = [L.allLabel] + L.slots + L.chips + [L.addBox].compactMap { $0 }
                if L.ruler.width > 0 { r.append(L.ruler) }
                if L.value != .zero { r.append(L.value) }
                XCTAssertTrue(r.allSatisfy { inside($0, row) }, "\(w) \(n)")
                for (a, b) in zip(r, r.dropFirst()) { XCTAssertGreaterThanOrEqual(b.minX - a.maxX, 4 - eps, "\(w) \(n)") }
                XCTAssertEqual(L.slots.count, n == 0 ? 8 : 0); XCTAssertTrue(L.slots.allSatisfy { $0.width >= 26 })
                XCTAssertEqual(L.chips.count, n); XCTAssertTrue(L.chips.allSatisfy { $0.size == CGSize(width: 36, height: 28) }, "Fourfold's chips")
                XCTAssertEqual(L.addBox != nil, n > 0 && n < EuclideousRestartChain.maxLinks)
            }
            let s = euclideousPhoneAllStrip(width: w, height: 46), v = euclideousRestartValueStripLayout(width: s.width, count: euclideousAllChainLadder.count)
            XCTAssertTrue(inside(s, row)); XCTAssertFalse(v.under26, "\(w)"); XCTAssertLessThanOrEqual(v.backspace.maxX, s.width + eps)
        }
    }

    func testThePopUpsLandOnTheView() {
        let L = euclideousPhoneLayout(room(402, 874, top: 62, bottom: 34, app: true)), page = euclideousPhonePopupPage(body: L.view, size: L.size)
        typealias C = EuclideousLaneCardMetrics
        XCTAssertEqual(page.lanes.count, 4)
        for card in page.lanes {   // the sums `notesRepeatPopupCard` and `notesChainPopupCard` do
            XCTAssertEqual(CGRect(x: card.minX + C.inset, y: card.minY + C.bodyTop, width: C.innerWidth(cardWidth: page.laneBox.width), height: C.contentAreaH(cardHeight: page.laneBox.height)), L.view)
        }
    }

    /// The RIFF source picker covers the ADVANCE row whole (Fourfold's fixed 130 stops halfway down it in a taller body) and nothing of the LEN row, and its four rows keep Fourfold's floor.
    func testTheRiffSourcePickerEndsWithTheAdvanceRow() {
        for h in stride(from: CGFloat(226), through: 560, by: 1) {
            let b = CGSize(width: 351, height: h), l = euclideousRiffTabLayout(contentAreaH: h, fullWidth: b.width), H = euclideousPhoneRiffPickerH(body: b)
            XCTAssertEqual(H, l.moveBandTop + l.bandHeight + l.rowGap, accuracy: eps); XCTAssertEqual(H, l.notesBandTop); XCTAssertFalse(euclideousRiffPickerRows(size: CGSize(width: b.width - 8, height: H)).belowFloor, "\(h)")
        }
    }

    /// 6.9: ALL is at the top of the tab, over the card, wherever the tallest card fits under it, and it never comes and goes as a part is turned on.
    func testResetsInAMini() {
        for h in stride(from: CGFloat(250), through: 560, by: 1) {
            let b = CGSize(width: 378, height: h), area = CGRect(origin: .zero, size: b), y = euclideousPhoneResetsCardY(viewH: h)
            XCTAssertEqual(y, h >= 270 ? 52 : 0, "\(h)")
            for (r, m, w) in [(false, false, false), (true, false, true), (true, false, false), (false, true, false), (true, true, false)] {
                for open in [nil, EuclideousResetsStripSide.rhythm, .melody] as [EuclideousResetsStripSide?] where open == nil || (open == .rhythm ? r : m) {
                    let c = euclideousPhoneResets(body: b, rhythmActive: r, melodyActive: m, withRhythm: w, openStrip: open, allOnTop: true, grow: true)
                    XCTAssertEqual(c.cardY, y); XCTAssertEqual(c.allRow, y > 0 ? CGRect(x: 0, y: 0, width: 378, height: 46) : nil); XCTAssertLessThanOrEqual(c.cardY + c.card.contentBottom, h + eps, "\(h)"); if open != nil { XCTAssertTrue(inside(c.card.stripRow.offsetBy(dx: 0, dy: y), area)) }
                    XCTAssertEqual(c.card, euclideousPhoneResets(body: CGSize(width: 378, height: h - y), rhythmActive: r, melodyActive: m, withRhythm: w, openStrip: open, grow: true).card, "what the card draws in the room it is given")
                    // 6.8: the buttons and gaps take the extra, by the view alone
                    XCTAssertEqual(c.card.buttons, euclideousPhoneResets(body: b, rhythmActive: true, melodyActive: true, withRhythm: false, allOnTop: true, grow: true).card.buttons)
                    if r, m, open == nil { let full = y + 218 + 100; XCTAssertEqual(c.cardY + c.card.contentBottom, min(h, full), accuracy: 0.01, "\(h)") }
                }
            }
        }
    }

    func testResetsOnAController() {
        for (h, W) in [(CGFloat(226), CGFloat(348)), (231, 366), (246, 378), (290, 351), (320, 406)] {
            let b = CGSize(width: W, height: h), area = CGRect(origin: .zero, size: b)
            for (r, m, w) in [(false, false, false), (true, false, true), (true, false, false), (false, true, false), (true, true, false)] {
                let shut = euclideousPhoneResets(body: b, rhythmActive: r, melodyActive: m, withRhythm: w)
                XCTAssertEqual(shut.card.parts.count, (r ? 1 : 0) + (m ? 1 : 0), "both parts always show")
                if let a = shut.allRow { XCTAssertTrue(inside(a, area)); XCTAssertGreaterThanOrEqual(a.minY - shut.card.contentBottom, 4 - eps); XCTAssertEqual(a.maxY, h, accuracy: eps) }
                XCTAssertEqual(shut.allRow != nil, !(r && m) || h >= 268, "\(h): the ALL row, but for RHYTHM and MELODY together on the smaller phones")
                for open in [EuclideousResetsStripSide.rhythm, .melody] where open == .rhythm ? r : m {
                    let o = euclideousPhoneResets(body: b, rhythmActive: r, melodyActive: m, withRhythm: w, openStrip: open)
                    XCTAssertEqual(o.card.parts.count, shut.card.parts.count); XCTAssertTrue(inside(o.card.stripRow, area), "\(h)"); XCTAssertEqual(o.card.stripRow.height, 28)
                    XCTAssertEqual(o.card.tile, shut.card.tile); XCTAssertEqual(o.card.buttons, shut.card.buttons)
                    // the part whose strip opened stands still
                    let i = (open == .melody && r) ? 1 : 0; XCTAssertEqual(o.card.parts[i], shut.card.parts[i])
                    if let a = o.allRow { XCTAssertGreaterThanOrEqual(a.minY, o.card.contentBottom + 4 - eps) }
                }
            }
        }
        // Fourfold's own card is what it was: 8 apart
        let c = euclideousResetsCardLayoutV3(size: CGSize(width: 361, height: 233), rhythmActive: true, melodyActive: true, withRhythm: false, openStrip: .melody)
        XCTAssertEqual(c.buttons[0].minY, 54); XCTAssertEqual(c.contentBottom, 274)
    }

    // MARK: §10 LOAD

    /// FOURFOLD MINIS 10.2: settings fill the page or the box, however wide. Under Fourfold's cap of 448 the lane's tab showed beside it in STRIP and on an iPad (found in the pictures, 2026-12-28).
    func testSettingsFillTheirPlace() {
        for w: CGFloat in [300, 378, 448, 588, 820] { XCTAssertEqual(euclideousSettingsSheetWidth(containerW: w, phone: true), w); XCTAssertEqual(euclideousSettingsSheetWidth(containerW: w), min(448, w), "Fourfold's as it was") }
    }

    /// 10.2, 10.4: LOAD has the page's frame; a keyboard takes from its foot alone, so the name field at its top stays where it is and in sight.
    func testLoadEndsAboveAKeyboard() {
        for c in cases() where c.room.app {
            let L = euclideousPhoneLayout(c.room), still = euclideousPhoneLoad(L, shown: c.room.size.height)
            XCTAssertEqual(still.size.width, L.page.width, accuracy: eps); XCTAssertEqual(still.size.height, L.page.height, accuracy: eps, c.name); XCTAssertEqual(still.origin, CGPoint(x: L.page.minX * L.scale, y: L.page.minY * L.scale))
            for keyboard in [CGFloat(160), 200, 260, 312] where c.room.size.height - keyboard > 120 {
                let up = euclideousPhoneLoad(L, shown: c.room.size.height - keyboard)
                XCTAssertEqual(up.origin, still.origin); XCTAssertLessThanOrEqual(up.origin.y + up.size.height * up.scale, c.room.size.height - keyboard - M.pad(L.shape) * L.scale + 0.01, "\(c.name): above the keyboard"); XCTAssertGreaterThanOrEqual(up.size.height, 90, "\(c.name), \(keyboard): the title and the name")
            }
        }
        XCTAssertGreaterThan(euclideousPhoneLoad(euclideousPhoneLayout(room(390, 40, app: false)), shown: 10).size.height, 0, "a sliver of a window is still a size")
    }
}
