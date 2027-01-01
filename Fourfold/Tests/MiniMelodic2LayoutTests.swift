//  MiniMelodic2LayoutTests.swift
//  MINI MELODIC 2 (ferry 2026-12-29, `Docs/ferry-mini-melodic-2.md`) §2 to §7 and tests 7, 8 (its pure half), 9, 10 (the pictures' frames) and 14: Mini Melodic's page with the grid bar (`PhoneLayout.swift`). The printed lines
//  (MM2 …) are the report's tables. Mini Drums keeps the page `PhoneLayoutTests` sweeps.

import XCTest

final class MiniMelodic2LayoutTests: XCTestCase {
    private typealias M = EuclideousPhoneMetrics
    private typealias B = EuclideousPhoneBarMetrics
    private let eps: CGFloat = 0.001
    private func f(_ v: CGFloat) -> String { let r = (v * 100).rounded() / 100; return r == r.rounded() ? "\(Int(r))" : "\(r)" }
    private func inside(_ a: CGRect, _ b: CGRect) -> Bool { b.insetBy(dx: -eps, dy: -eps).contains(a) }
    private func room(_ w: CGFloat, _ h: CGFloat, top: CGFloat = 0, bottom: CGFloat = 0, side: CGFloat = 0, app: Bool) -> EuclideousPhoneRoom {
        EuclideousPhoneRoom(size: CGSize(width: w - 2 * side, height: h - top - bottom), insetLeading: side > 0, insetTrailing: side > 0, app: app, key: true, bar: true)
    }
    private func step(_ L: EuclideousPhoneLayout) -> CGFloat { (euclideousPhoneStripParts(L.strips[0], variant: L.variant, bar: true).steps.width - 15 * 2) / 16 }
    private func row(_ L: EuclideousPhoneLayout) -> CGRect { L.header.reduce(L.header[0]) { $0.union($1) } }

    /// Nothing overlaps or clips: every block is on the page and clear of the others, the strips are in their panel, the views in the box, and the header's items in their row in the one order (§2.5).
    private func check(_ L: EuclideousPhoneLayout, _ r: EuclideousPhoneRoom, _ n: String, file: StaticString = #filePath, line: UInt = #line) {
        let page = CGRect(origin: .zero, size: L.size), blocks = [L.transport, row(L), L.lanesPanel, L.box, L.bar].filter { $0 != .zero }
        XCTAssertEqual(blocks.count, r.app ? 5 : 4, n, file: file, line: line)
        for b in blocks { XCTAssertTrue(inside(b, page), "\(n): \(b) is off the page \(L.size)", file: file, line: line) }
        for i in blocks.indices { for j in blocks.indices where j > i { XCTAssertTrue(blocks[i].insetBy(dx: eps, dy: eps).intersection(blocks[j]).isEmpty, "\(n): \(blocks[i]) and \(blocks[j]) overlap", file: file, line: line) } }
        for s in L.strips { XCTAssertTrue(inside(s, L.lanesPanel), n, file: file, line: line) }
        XCTAssertEqual(L.variant, .short, n, file: file, line: line)
        XCTAssertTrue(inside(L.tabs, L.box) && inside(L.view, L.box) && inside(L.gridView, L.box) && L.tabs.intersection(L.view).isEmpty, n, file: file, line: line)
        XCTAssertEqual(L.gridView, L.box.insetBy(dx: 6, dy: 6), n, file: file, line: line)
        XCTAssertEqual(L.header, [L.settings, L.riffMaster, L.undo, L.redo, L.key, L.load, L.stackMaster], n, file: file, line: line)
        for (a, b) in zip(L.header, L.header.dropFirst()) { XCTAssertEqual(b.minX - a.maxX, 4, accuracy: eps, "\(n): the header's gaps", file: file, line: line) }
        XCTAssertGreaterThanOrEqual(L.key.width, M.keyMinW - eps, n, file: file, line: line)
        // §2.5: settings over the edit buttons, the masters over the PLAY buttons
        let p = euclideousPhoneStripParts(L.strips[0], variant: .short, bar: true)
        XCTAssertEqual(L.settings.maxX, p.edit.maxX, accuracy: eps, n, file: file, line: line); XCTAssertEqual(L.riffMaster.minX, p.playRiff.minX, accuracy: eps, n, file: file, line: line)
        XCTAssertEqual(L.stackMaster.minX, p.playStack.minX, accuracy: eps, n, file: file, line: line); XCTAssertEqual(L.stackMaster.maxX, L.lanesPanel.maxX, accuracy: eps, n, file: file, line: line)
        XCTAssertEqual(p.edit.width, 34, "\(n): LANE BUTTONS (Paul 2026-12-30: \"34 please\")", file: file, line: line); XCTAssertEqual(p.editHit.width, 39, accuracy: eps, n, file: file, line: line); XCTAssertEqual(p.editHit.height, L.strips[0].height, accuracy: eps, n, file: file, line: line)
        // §2.4
        XCTAssertGreaterThanOrEqual(L.strips[0].height, (L.shape == .upright ? M.shortH : B.stripMinH) - eps, n, file: file, line: line); XCTAssertLessThanOrEqual(L.strips[0].height, M.stripMaxH + eps, n, file: file, line: line)
        XCTAssertGreaterThanOrEqual(L.view.height, M.viewMinH - eps, n, file: file, line: line)
        XCTAssertGreaterThanOrEqual(L.view.width, (L.shape == .strip ? B.stripViewW : B.viewMinW) - eps, n, file: file, line: line)
        // §4.5: LOAD and settings end above the bar, or fill the box beside it
        XCTAssertTrue(L.page.intersection(L.bar).isEmpty, n, file: file, line: line)
        if L.shape == .upright { XCTAssertEqual(L.page.maxY, L.box.maxY, accuracy: eps, n, file: file, line: line); XCTAssertEqual(L.page.minY, L.lanesPanel.minY, accuracy: eps, n, file: file, line: line) } else { XCTAssertEqual(L.page, L.box, n, file: file, line: line) }
        // §6.1: the key block has the lanes' place and the chord grid the box's, whatever the shape
        XCTAssertEqual(L.keyView, L.lanesPanel.insetBy(dx: 6, dy: 6), n, file: file, line: line)
    }

    // MARK: test 7 — 2.6's table

    func testTheFourDrawnSizes() {
        func r(_ a: CGRect, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, dx: CGFloat = 0, dy: CGFloat = 0, _ n: String) {
            for (g, e) in zip([a.minX + dx, a.minY + dy, a.width, a.height], [x, y, w, h]) { XCTAssertEqual(g, e, accuracy: 0.05, n) }
        }
        func size(_ a: CGSize, _ w: CGFloat, _ h: CGFloat, _ n: String) { XCTAssertEqual(a.width, w, accuracy: 0.06, n); XCTAssertEqual(a.height, h, accuracy: 0.06, n) }
        /// The lower rows: a RIFF cell, and with the key and chords open the key block, a root, a scale, TIME and STEPS, a chord cell (eight STEPS).
        func inner(_ L: EuclideousPhoneLayout, riff: (CGFloat, CGFloat), key: (CGFloat, CGFloat), root: (CGFloat, CGFloat), scale: (CGFloat, CGFloat), tile: (CGFloat, CGFloat), chord: (CGFloat, CGFloat), _ n: String) {
            let a = euclideousPhoneRiffPanel(box: euclideousPhoneGridPanel(view: L.gridView.size, .riff).size), K = euclideousPhoneKeyBlock(view: L.keyView.size), C = euclideousPhoneChordsWhole(view: L.gridView.size, steps: 8)
            size(CGSize(width: a.cellW, height: a.rowH), riff.0, riff.1, "\(n) a RIFF cell"); size(L.keyView.size, key.0, key.1, "\(n) the key block")
            size(K.roots[0].size, root.0, root.1, "\(n) a root key"); size(K.scales[0].size, scale.0, scale.1, "\(n) a scale key"); size(K.time.size, tile.0, tile.1, "\(n) TIME"); XCTAssertEqual(K.steps.size, K.time.size, n)
            size(CGSize(width: C.cellW, height: C.rowH), chord.0, chord.1, "\(n) a chord cell")
            XCTAssertEqual(K.steps.maxY, L.keyView.height, accuracy: eps, "\(n): the key block is full"); XCTAssertEqual(K.steps.maxX, L.keyView.width, accuracy: eps, n); XCTAssertEqual(C.cell(7, 7).maxY, L.gridView.height, accuracy: eps, "\(n): nothing under the chord grid")
            print("MM2 \(n): strip \(f(L.strips[0].height)), a step \(f(step(L))), a grid's view \(f(L.gridView.width)) × \(f(L.gridView.height)), a lane tab's \(f(L.view.width)) × \(f(L.view.height)), a RIFF cell \(f(a.cellW)) × \(f(a.rowH)); "
                  + "the key block \(f(L.keyView.width)) × \(f(L.keyView.height)), a root \(f(K.roots[0].width)) × \(f(K.roots[0].height)), a scale \(f(K.scales[0].width)) × \(f(K.scales[0].height)), TIME \(f(K.time.width)) × \(f(K.time.height)), a chord cell \(f(C.cellW)) × \(f(C.rowH))")
        }
        let A = euclideousPhoneLayout(room(370, 689, bottom: 18, app: false)); XCTAssertEqual(A.shape, .upright); XCTAssertEqual(A.scale, 1); XCTAssertEqual(A.transport, .zero); check(A, room(370, 689, bottom: 18, app: false), "AUM")
        r(row(A), 6, 6, 358, 44, "header"); r(A.lanesPanel, 6, 56, 358, 217, "lanes"); r(A.box, 6, 279, 358, 342, "box"); r(A.bar, 6, 627, 358, 38, "bar")
        XCTAssertEqual(A.strips[0].height, 50, accuracy: eps); XCTAssertEqual(step(A), 11.2, accuracy: 0.05); size(A.gridView.size, 346, 330, "grid"); size(A.view.size, 346, 284, "lane tab")
        inner(A, riff: (35.6, 33.1), key: (346, 205), root: (54.3, 40), scale: (83.5, 32), tile: (171, 37), chord: (35.6, 38.6), "UPRIGHT in AUM")

        let U = euclideousPhoneLayout(room(402, 874, top: 62, bottom: 34, app: true)); XCTAssertEqual(U.shape, .upright); XCTAssertEqual(U.scale, 1); check(U, room(402, 874, top: 62, bottom: 34, app: true), "app")
        r(U.transport, 6, 68, 390, 44, dy: 62, "transport"); r(row(U), 6, 118, 390, 44, dy: 62, "header"); r(U.lanesPanel, 6, 168, 390, 274, dy: 62, "lanes"); r(U.box, 6, 448, 390, 342, dy: 62, "box"); r(U.bar, 6, 796, 390, 38, dy: 62, "bar")
        XCTAssertEqual(U.strips[0].height, 64.25, accuracy: eps); XCTAssertEqual(step(U), 13.2, accuracy: 0.05); size(U.gridView.size, 378, 330, "grid"); size(U.view.size, 378, 284, "lane tab")
        inner(U, riff: (39.6, 33.1), key: (378, 262), root: (59.7, 52.6), scale: (91.5, 42.1), tile: (187, 48.6), chord: (39.6, 38.6), "UPRIGHT, app")

        let S = euclideousPhoneLayout(room(874, 402, top: 20, bottom: 20, side: 62, app: true)); XCTAssertEqual(S.shape, .side); XCTAssertEqual(S.scale, 1); check(S, room(874, 402, top: 20, bottom: 20, side: 62, app: true), "side")
        r(S.transport, 62, 26, 372, 44, dx: 62, dy: 20, "transport"); r(row(S), 62, 76, 372, 44, dx: 62, dy: 20, "header"); r(S.lanesPanel, 62, 126, 372, 206, dx: 62, dy: 20, "lanes")
        r(S.box, 440, 26, 372, 350, dx: 62, dy: 20, "box"); r(S.bar, 62, 338, 372, 38, dx: 62, dy: 20, "bar")
        XCTAssertEqual(S.strips[0].height, 47.25, accuracy: eps); XCTAssertEqual(step(S), 12.1, accuracy: 0.05); size(S.gridView.size, 360, 338, "grid"); size(S.view.size, 360, 292, "lane tab")
        inner(S, riff: (37.4, 34.1), key: (360, 194), root: (56.7, 37.6), scale: (87, 30.1), tile: (178, 34.8), chord: (37.4, 39.6), "SIDE, app")

        let T = euclideousPhoneLayout(room(1194, 270, app: false)); XCTAssertEqual(T.shape, .strip); XCTAssertEqual(T.scale, 1); XCTAssertEqual(T.transport, .zero); check(T, room(1194, 270, app: false), "strip")
        r(row(T), 4, 4, 600, 44, "header"); r(T.lanesPanel, 4, 52, 600, 214, "lanes"); r(T.box, 608, 4, 512, 262, "box"); r(T.bar, 1124, 4, 66, 262, "bar")
        XCTAssertEqual(T.strips[0].height, 49.25, accuracy: eps); XCTAssertEqual(step(T), 26.34, accuracy: 0.05); size(T.gridView.size, 500, 250, "grid"); size(T.view.size, 410, 250, "lane tab")
        inner(T, riff: (54.9, 24.3), key: (588, 202), root: (94.7, 39.3), scale: (144, 31.5), tile: (292, 36.4), chord: (54.9, 28.6), "STRIP")
        // §2.5: one header: settings 41 wide over the 34-wide edit buttons (LANE BUTTONS, Paul 2026-12-30), the leading master 44, the trailing one out to the panel's edge. Where the key button is at its 98
        // the three icons give up what the edit buttons took: 33.3 in AUM on a 402-wide phone.
        for (L, icon) in [(A, 33.33), (U, 36), (S, 36), (T, 44)] as [(EuclideousPhoneLayout, CGFloat)] {
            XCTAssertEqual([L.settings.width, L.riffMaster.width, L.stackMaster.width], [41, 44, 51]); XCTAssertEqual(L.undo.width, icon, accuracy: 0.01); XCTAssertEqual(L.load.width, L.undo.width, accuracy: eps); XCTAssertEqual(L.redo.width, L.undo.width, accuracy: eps)
        }
        // a 375-wide phone in AUM (355): the icons are 28.3 wide, the least on any phone there is
        let small = euclideousPhoneLayout(room(355, 657, bottom: 18, app: false)); XCTAssertEqual(small.scale, 1); XCTAssertEqual(small.undo.width, 28.33, accuracy: 0.01); XCTAssertEqual(small.key.width, 98, accuracy: eps); XCTAssertEqual(step(small), 10.3, accuracy: 0.05)
    }

    /// Test 7: every size in the Minis ferry's test 7, and 370 × 689 and 355 × 657 with 18 at the bottom.
    private static let phones: [(w: CGFloat, h: CGFloat, top: CGFloat, bottom: CGFloat)] = [(375, 667, 20, 0), (375, 812, 50, 34), (390, 844, 47, 34), (393, 852, 59, 34), (402, 874, 62, 34), (420, 912, 68, 34), (440, 956, 62, 34)]
    func testEverySize() {
        var cases: [(String, EuclideousPhoneRoom, EuclideousPhoneShape)] = []
        for app in [true, false] {
            let who = app ? "app" : "plug-in"
            for p in Self.phones {
                cases.append(("\(who) \(f(p.w)) × \(f(p.h))", room(p.w, p.h, top: p.top, bottom: p.bottom, app: app), .upright))
                let notch = p.h > 700
                cases.append(("\(who) \(f(p.h)) × \(f(p.w))", room(p.h, p.w, bottom: notch ? 20 : 0, side: notch ? p.top : 0, app: app), .side))
            }
            for (w, h) in [(744, 1133), (834, 1194), (1194, 834), (1366, 1024)] as [(CGFloat, CGFloat)] { cases.append(("\(who) \(f(w)) × \(f(h))", room(w, h, top: 24, bottom: 20, app: app), h >= w ? .upright : .side)) }
        }
        for (w, h, s) in [(1194, 270, EuclideousPhoneShape.strip), (1080, 270, .strip), (834, 270, .strip), (1194, 335, .side), (402, 712, .upright), (600, 270, .strip), (1194, 400, .side)] as [(CGFloat, CGFloat, EuclideousPhoneShape)] {
            cases.append(("plug-in window \(f(w)) × \(f(h))", room(w, h, app: false), s))
        }
        for (w, h) in [(370, 689), (355, 657)] as [(CGFloat, CGFloat)] { cases.append(("plug-in in AUM \(f(w)) × \(f(h))", room(w, h, bottom: 18, app: false), .upright)) }
        for (n, r, shape) in cases {
            let L = euclideousPhoneLayout(r); check(L, r, n); XCTAssertEqual(L.shape, shape, n)
            let all = euclideousPhoneResetsCardY(viewH: L.view.height) > 0
            print("MM2 \(n): \(L.shape.rawValue.uppercased()) ×\(f(L.scale)) strip \(f(L.strips[0].height)) box \(f(L.box.width)) × \(f(L.box.height)) a lane tab's view \(f(L.view.width)) × \(f(L.view.height)) key \(f(L.key.width)) RESETS ALL row \(all ? "yes" : "no")")
        }
        // the two the ferry names are whole at 1×
        XCTAssertEqual(euclideousPhoneLayout(room(370, 689, bottom: 18, app: false)).scale, 1); XCTAssertEqual(euclideousPhoneLayout(room(355, 657, bottom: 18, app: false)).scale, 1)
        for s in EuclideousPhoneShape.allCases { for app in [true, false] where !(app && s == .strip) { let m = B.minSize(s, app: app); print("MM2 smallest \(s.rawValue.uppercased()) \(app ? "app" : "plug-in"): \(f(m.width)) × \(f(m.height))") } }
        XCTAssertEqual(B.minSize(.upright, app: false), CGSize(width: 343, height: 637)); XCTAssertEqual(B.minSize(.strip, app: false), CGSize(width: 876, height: 270)); XCTAssertEqual(B.minSize(.side, app: false).height, 320)
    }

    /// Every size in between too, and §2.4's sharing of the height.
    func testNoSizeBreaksAnything() {
        for app in [true, false] { for w in stride(from: CGFloat(200), through: 1400, by: 53) { for h in stride(from: CGFloat(160), through: 1400, by: 41) {
            let r = room(w, h, app: app), L = euclideousPhoneLayout(r), need = B.minSize(L.shape, app: app); check(L, r, "\(app) \(w) × \(h)")
            let most = min(w / need.width, h / need.height), full = euclideousPhoneFullSize(L.shape)      // BIG ROOMS (Paul 2026-12-30): past the full size the page is drawn larger (`PhoneLayoutTests.testBigRooms`)
            XCTAssertEqual(L.scale, most <= 1 ? most : max(1, min(most, max(w / full.width, h / full.height))), accuracy: 1e-9, "\(w) × \(h)")
            if app { XCTAssertNotEqual(L.shape, .strip) }
            if h >= w { XCTAssertEqual(L.shape, .upright) } else if L.shape == .upright { XCTAssertGreaterThan(euclideousPhoneCover(.upright, r), euclideousPhoneCover(.side, r), "\(w) × \(h)"); XCTAssertLessThan(w / h, 1.5, "\(w) × \(h)") }
        } } }
        // UPRIGHT, a point at a time: the box is 342 while a strip is between 50 and 96; under 50 the box gives up height, down to 308; over 96 it takes the rest, which is 5 at the most: at 860, the largest iPhone's room, the page is
        // full, and a taller room has it larger (BIG ROOMS; the box went on to 600 before)
        for h in stride(from: CGFloat(637), through: 860, by: 1) {
            let r = room(402, h, app: false), L = euclideousPhoneLayout(r), s = L.strips[0].height, b = L.box.height; check(L, r, "402 × \(h)")
            XCTAssertEqual(L.scale, 1)
            if s > 50 + eps && s < 96 - eps { XCTAssertEqual(b, 342, accuracy: eps, "\(h)") }
            if b < 342 - eps { XCTAssertEqual(s, 50, accuracy: eps, "\(h)"); XCTAssertGreaterThanOrEqual(b, 308 - eps) }
            if b > 342 + eps { XCTAssertEqual(s, 96, accuracy: eps, "\(h)"); XCTAssertLessThanOrEqual(b, 347 + eps) }
        }
        // SIDE or STRIP: the same seam as before, where SIDE would leave a lane tab's view under 250
        for h in stride(from: CGFloat(250), through: 420, by: 0.25) { let r = room(1194, h, app: false), L = euclideousPhoneLayout(r); check(L, r, "1194 × \(h)"); XCTAssertEqual(L.shape == .strip, h < 320, "\(h)") }
    }

    /// Test 8's pure half: there and back is a fresh page. (That the box's state stays is `FourfoldMiniUITests`.)
    func testAResizeThereAndBackIsAFreshPage() {
        let rooms = [room(402, 874, top: 62, bottom: 34, app: true), room(874, 402, bottom: 20, side: 62, app: true), room(1194, 335, app: false), room(1194, 270, app: false)]
        let fresh = rooms.map(euclideousPhoneLayout)
        XCTAssertEqual(fresh.map(\.shape), [.upright, .side, .side, .strip])
        for (a, b) in [(0, 1), (2, 3)] { _ = euclideousPhoneLayout(rooms[b]); XCTAssertEqual(euclideousPhoneLayout(rooms[a]), fresh[a]); XCTAssertEqual(euclideousPhoneLayout(rooms[b]), fresh[b]) }
    }

    /// Both Minis have the bar (the split's tabs: Mini Drums since 2027-01-01); Fourfold has what it had.
    func testBothMinisHaveTheBar() {
        let view = CGSize(width: 402, height: 812)
        let m = fourfoldPageSizing(view: view, bottomInset: 34, compactMode: .off, product: .miniMelodic, app: true).phone, d = fourfoldPageSizing(view: view, bottomInset: 34, compactMode: .off, product: .miniDrums, app: true).phone
        XCTAssertNotEqual(m?.bar, .zero); XCTAssertEqual(d?.bar, m?.bar)
        XCTAssertEqual(d, euclideousPhoneLayout(EuclideousPhoneRoom(size: CGSize(width: 402, height: 778), app: true, key: false, bar: true, split: true)), "Mini Drums' page is the split")
        XCTAssertEqual(d?.gridView, d?.view, "…where a grid has the whole of the box's view")
        XCTAssertNil(fourfoldPageSizing(view: view, bottomInset: 34, compactMode: .off, product: .fourfold).phone)
        XCTAssertEqual(EuclideousPhoneGrid.list(drum: false, chords: false), [.riff, .stack, .velocityGate, .out]); XCTAssertEqual(EuclideousPhoneGrid.list(drum: true, chords: false), [.stack, .velocityGate, .out])
        XCTAssertEqual(EuclideousPhoneGrid.list(drum: false), [.chords, .riff, .stack, .velocityGate, .out])
    }

    // MARK: test 9 — what the box shows, and the one thing that is lit

    func testOnlyOneThingIsLit() {
        var b = EuclideousPhoneBox(product: .miniMelodic)
        XCTAssertEqual(b.grid, .riff, "5.3: first launch opens on RIFF"); XCTAssertNil(b.lane); XCTAssertFalse(b.key)
        XCTAssertEqual(b.lit(covered: false, showing: .riff), .grid(.riff)); XCTAssertEqual(b.spoken(showing: .riff), "Riff grid")
        // every move from every state: one thing is lit, and nothing while LOAD or settings is open
        let moves: [(String, (inout EuclideousPhoneBox) -> Void)] = [("key", { $0.tapKey() }), ("close key", { $0.closeKey() })] + (0..<4).map { n in ("edit \(n + 1)", { $0.tapEdit(n) }) }
            + EuclideousPhoneGrid.list(drum: false, chords: false).map { g in ("grid \(g)", { $0.tapGrid(g) }) }
        var states = [b], seen = [b]
        while let s = states.popLast() { for (_, move) in moves { var t = s; move(&t); if !seen.contains(t) { seen.append(t); states.append(t) } } }
        XCTAssertEqual(seen.count, 4 * 5 * 2, "four grids, a lane or none, the key and chords open or not")
        for s in seen {
            XCTAssertEqual(s.lit(covered: true, showing: s.grid), .none)
            let lit = s.lit(covered: false, showing: s.grid)
            XCTAssertEqual(lit, s.key ? .key : s.lane.map { .lane($0) } ?? .grid(s.grid)); XCTAssertEqual(s.edited, s.key ? nil : s.lane)
            XCTAssertEqual(s.spoken(showing: s.grid), s.key ? "Key and chords" : s.lane.map { "Lane \($0 + 1)" } ?? "\(s.grid.spoken()) grid")
            // §6.3: the key and chords close back onto the grid, or the lane, they opened over
            if !s.key { var t = s; t.tapKey(); XCTAssertTrue(t.key); XCTAssertEqual(t.lit(covered: false, showing: t.grid), .key); t.tapKey(); XCTAssertEqual(t, s); t.tapKey(); t.closeKey(); XCTAssertEqual(t, s) }
            // §3.5: a second tap on an edit button changes nothing; §4.4: a grid button shows its grid and closes whatever else is open
            if let n = s.lane, !s.key { var t = s; t.tapEdit(n); XCTAssertEqual(t, s) }
            for g in EuclideousPhoneGrid.list(drum: false, chords: false) { var t = s; t.tapGrid(g); XCTAssertEqual(t.lit(covered: false, showing: g), .grid(g)); XCTAssertNil(t.lane); XCTAssertFalse(t.key) }
            for n in 0..<4 { var t = s; t.tapEdit(n); XCTAssertEqual(t.lit(covered: false, showing: t.grid), .lane(n)); XCTAssertEqual(t.grid, s.grid, "the grid it left is kept for the grid bar") }
        }
        b.tapGrid(.velocityGate); XCTAssertEqual(b.spoken(showing: .velocityGate), "Velocity and gate grid"); b.tapGrid(.out); XCTAssertEqual(b.spoken(showing: .out), "Out grid"); b.tapEdit(1); XCTAssertEqual(b.spoken(showing: .out), "Lane 2")
        // Mini Drums' box before its split was the Minis ferry's: a second tap goes back to the grids
        var d = EuclideousPhoneBox(features: .drumsBeforeTheSplit, drums: true); d.tapEdit(2); d.tapEdit(2); XCTAssertNil(d.lane); XCTAssertEqual(d.spoken(showing: .stack), "Grids")
    }

    // MARK: §3.2, §3.3, test 14 — the rate on the edit button

    func testTheRateOnTheEditButton() {
        XCTAssertEqual(euclideousPhoneRateText(nil).text, "1/16", "a lane with no rate of its own plays sixteenths")
        var widest: CGFloat = 0
        for rate in ArpRate.allCases {
            let t = euclideousPhoneRateText(rate), r = euclideousRateDivisionFeel(rate), division = ["1/1", "1/2", "1/4", "1/8", "1/16", "1/32"][r.division]
            XCTAssertEqual(t.text, division + ["", ".", "T"][r.feel], "\(rate)"); XCTAssertEqual(t.spoken, division + ["", " dotted", " triplet"][r.feel], "\(rate)")
            let w = CGFloat(t.text.count) * t.size * EuclideousHeaderStatusMetrics.statusAdvance; widest = max(widest, w)
            XCTAssertEqual(t.size, 8, "\(t.text): one size on the 34-wide button (LANE BUTTONS)"); XCTAssertLessThanOrEqual(w, B.editW - 8, "\(t.text) has less than 4 to spare on a side")
        }
        XCTAssertEqual(euclideousPhoneRateText(euclideousRateFromDivisionFeel(division: 5, feel: 2)).text, "1/32T"); XCTAssertEqual(euclideousPhoneRateText(euclideousRateFromDivisionFeel(division: 4, feel: 1)).text, "1/16.")
        XCTAssertEqual(euclideousPhoneRateText(euclideousRateFromDivisionFeel(division: 4, feel: 2)).spoken, "1/16 triplet")
        print("MM2 the widest rate on an edit button: \(f(widest)) of \(f(B.editW))")
    }

    // MARK: §4 — the grid bar's buttons and pictures

    func testTheGridBarsButtons() {
        typealias K = EuclideousPhoneBarButtons
        let words = EuclideousPhoneGrid.list(drum: false, chords: false).map { $0.label() }
        XCTAssertEqual(words, ["RIFF", "STACK", "VEL/GATE", "OUT"])
        for w in [331, 358, 372, 390, 588] as [CGFloat] {
            let cells = euclideousPhoneBarCells(size: CGSize(width: w, height: 38), words: words, shape: .upright)
            XCTAssertEqual(cells.count, 4); XCTAssertEqual(cells[0].fill.minX, 2.5); XCTAssertEqual(cells[3].fill.maxX, w - 2.5, accuracy: eps); XCTAssertEqual(cells[0].fill.minY, 2.5); XCTAssertEqual(cells[0].fill.height, 33)
            XCTAssertEqual(cells[0].hit.minX, 0); XCTAssertEqual(cells[3].hit.maxX, w, accuracy: eps)
            for (a, b) in zip(cells, cells.dropFirst()) { XCTAssertEqual(a.fill.maxX, b.fill.minX, accuracy: eps); XCTAssertEqual(a.hit.maxX, b.hit.minX, accuracy: eps) }
            // each as wide as its word plus the same amount for all, which holds the picture, the 6 and room to spare
            let more = cells.indices.map { cells[$0].fill.width - K.word(words[$0], K.rowFont) }
            for m in more { XCTAssertEqual(m, more[0], accuracy: eps) }
            XCTAssertGreaterThanOrEqual(more[0], EuclideousPhoneBarPicture.size.width + K.pictureGap + 8, "\(w): no room for the picture beside the word")
            for c in cells { XCTAssertGreaterThanOrEqual(c.hit.width, 44, "\(w)") }
        }
        let down = euclideousPhoneBarCells(size: CGSize(width: 66, height: 262), words: words, shape: .strip)
        XCTAssertEqual(down.map(\.fill.height), [64.25, 64.25, 64.25, 64.25]); XCTAssertEqual(down[0].fill.minX, 2.5); XCTAssertEqual(down[0].fill.width, 61); XCTAssertEqual(down[3].hit.maxY, 262, accuracy: eps)
        XCTAssertLessThanOrEqual(K.word("VEL/GATE", K.columnFont), 61, "the longest label fits the column")
        XCTAssertGreaterThanOrEqual(down[0].fill.height, EuclideousPhoneBarPicture.size.height + K.columnGap + K.columnFont + 8)
    }

    /// 4.3: the pictures, about 17 × 14, from the grids' own data.
    func testTheGridBarsPictures() {
        typealias P = EuclideousPhoneBarPicture
        let area = CGRect(origin: .zero, size: P.size)
        let riff = P.riff(ranks: [1, 8, 0, 3, 3, 5, 0, 2])
        XCTAssertEqual(riff.count, 6, "a rest has no mark"); XCTAssertEqual(riff[0], CGRect(x: 0, y: 12.25, width: 1.7, height: 1.8)); XCTAssertEqual(riff[1], CGRect(x: 2.2, y: 0, width: 1.7, height: 1.8))
        XCTAssertEqual(riff.last!.minX, 7 * 2.2, accuracy: eps); XCTAssertEqual(P.riff(ranks: []).count, 0); XCTAssertEqual(P.riff(ranks: [Int](repeating: 4, count: 16)).count, 8, "eight columns")
        for m in riff { XCTAssertTrue(inside(m, area)) }
        let stack = P.stack(lit: [0b0000_0101, 0, 0b1000_0000, 0xFF])
        XCTAssertEqual(stack.count, 32); XCTAssertEqual(stack.filter(\.lit).count, 2 + 0 + 1 + 8)
        XCTAssertEqual(stack[0].rect, CGRect(x: 0, y: 12.25, width: 3.6, height: 1.2)); XCTAssertTrue(stack[0].lit, "rank 1 is the bottom line"); XCTAssertTrue(stack[2].lit); XCTAssertFalse(stack[1].lit)
        XCTAssertEqual(stack[8].rect.minX, 4.5); XCTAssertEqual(stack[16 + 7].rect.minY, 0); XCTAssertTrue(stack[16 + 7].lit)
        for m in stack { XCTAssertTrue(inside(m.rect, area)) }
        let vel = P.velocity(levels: [1, 2, 3, 4, 0, 4, 9, -1])
        XCTAssertEqual(vel.count, 6); XCTAssertEqual(vel[0], CGRect(x: 0, y: 10.5, width: 1.7, height: 3.5)); XCTAssertEqual(vel[3], CGRect(x: 6.6, y: 0, width: 1.7, height: 14), accuracy: eps)
        for m in vel { XCTAssertTrue(inside(m, area)); XCTAssertEqual(m.maxY, 14, accuracy: eps, "the bars stand on one line") }
        XCTAssertEqual(P.ring, 12)
    }

    /// Test 10: the pictures are drawn from what the grids themselves are drawn from (the playing riff's ranks, the lanes' lit ranks, the velocity grid), so they match after an edit, an undo and a load; and from nothing that
    /// moves with playback. (In the pictures of test 15 the bar is the same pixel for pixel stopped and playing on one document: the status log, MINI MELODIC 2 step 7.)
    func testTheGridBarsPicturesReadTheGridsOwnData() throws {
        let page = try DrumKitTabCardTests.pageSource()
        let from = try XCTUnwrap(page.range(of: "func phoneGridPicture(")), rest = page[from.upperBound...]
        let body = String(rest[..<(rest.range(of: "\n    func ")?.lowerBound ?? rest.endIndex)])
        for data in ["effectiveGridRanks", "litNotesResolved", "velocityGrid"] { XCTAssertTrue(body.contains(data), "the picture reads \(data)") }
        for clock in ["play", "running", "tick", "phase", "TimelineView", "Date", "step"] { XCTAssertFalse(body.lowercased().contains(clock.lowercased()), "the picture reads nothing of the clock: “\(clock)”") }
    }

    // MARK: §6.6, §6.7 — the key block and the chord grid

    func testTheKeyBlock() {
        for (w, h) in [(346, 205), (378, 262), (360, 194), (588, 202), (319, 205), (588, 372)] as [(CGFloat, CGFloat)] {
            let K = euclideousPhoneKeyBlock(view: CGSize(width: w, height: h)), n = "\(w) × \(h)"
            XCTAssertEqual(K.roots.count, 12); XCTAssertEqual(K.scales.count, 8)
            XCTAssertEqual(K.roots[5].maxX, w, accuracy: eps, n); XCTAssertEqual(K.scales[3].maxX, w, accuracy: eps, n); XCTAssertEqual(K.steps.maxX, w, accuracy: eps, n); XCTAssertEqual(K.steps.maxY, h, accuracy: eps, n)
            XCTAssertEqual(K.roots[1].minX - K.roots[0].maxX, 4, accuracy: eps); XCTAssertEqual(K.roots[6].minY - K.roots[0].maxY, 4, accuracy: eps); XCTAssertEqual(K.scales[0].minY - K.roots[6].maxY, 8, accuracy: eps)
            XCTAssertEqual(K.scales[4].minY - K.scales[0].maxY, 4, accuracy: eps); XCTAssertEqual(K.time.minY - K.scales[4].maxY, 8, accuracy: eps); XCTAssertEqual(K.steps.minX - K.time.maxX, 4, accuracy: eps)
            // the height less the gaps is shared 40 : 40 : 32 : 32 : 37
            let unit = (h - 24) / 181
            XCTAssertEqual([K.roots[0].height, K.roots[6].height, K.scales[0].height, K.scales[4].height, K.time.height], [40, 40, 32, 32, 37].map { $0 * unit }, n)
        }
        XCTAssertEqual(euclideousPhoneScales.count, 8)
    }
    func testTheChordGridHasTheWholeView() {
        for steps in 1...16 { for (w, h) in [(346, 330), (378, 330), (360, 338), (500, 250), (319, 296)] as [(CGFloat, CGFloat)] {
            let C = euclideousPhoneChordsWhole(view: CGSize(width: w, height: h), steps: steps), n = "\(steps) steps in \(w) × \(h)"
            XCTAssertEqual(C.labelW, 36); XCTAssertEqual(C.colsLeft, 40); XCTAssertEqual(C.cell(0, 0).minY, 0); XCTAssertEqual(C.cell(steps - 1, 7).maxX, w, accuracy: eps, n); XCTAssertEqual(C.cell(0, 7).maxY, h, accuracy: eps, n)
            XCTAssertEqual(C.gap, steps > 10 ? 2 : 3, n); XCTAssertEqual(C.cell(0, 1).minY - C.cell(0, 0).maxY, 3, accuracy: eps, n); XCTAssertEqual(C.time, .zero); XCTAssertEqual(C.stepsTile, .zero)
            XCTAssertEqual(C.cell(at: CGPoint(x: C.cell(steps - 1, 7).midX, y: C.cell(0, 7).midY))?.column, steps - 1, n); XCTAssertEqual(C.cell(at: CGPoint(x: w - 1, y: h - 1))?.row, 7, n); XCTAssertNil(C.cell(at: CGPoint(x: 20, y: 10)), "the labels take no taps")
        } }
        // test 14: three-character chord names at 16 STEPS: a name that doesn't fit its cell is left out, never cut (the Minis ferry's 7.4)
        for w in [319, 346, 378, 500] as [CGFloat] { let C = euclideousPhoneChordsWhole(view: CGSize(width: w, height: 330), steps: 16); XCTAssertEqual(C.nameFits("C♯m"), 3 * C.nameSize * EuclideousHeaderStatusMetrics.statusAdvance <= C.cellW - 0.5, "\(w)") }
    }

    // MARK: §7, test 7 — EUCLID, and 7.10's table

    func testEuclid() {
        typealias E = EuclideousPhoneEuclidLayout
        func near(_ a: CGFloat, _ b: CGFloat, _ n: String, line: UInt = #line) { XCTAssertEqual(a, b, accuracy: 0.06, n, line: line) }
        // (W, H), row A, HITS and STEPS, a rate key, a direction key, an OCT box, an output
        let table: [(CGSize, CGFloat, CGFloat, (CGFloat, CGFloat), (CGFloat, CGFloat), (CGFloat, CGFloat), (CGFloat, CGFloat))] = [
            (CGSize(width: 346, height: 284), 148, 83.5, (54.3, 52), (54.3, 42), (27.6, 36), (34.5, 40)),
            (CGSize(width: 378, height: 284), 148, 91.5, (59.7, 52), (59.7, 42), (30.8, 36), (38.5, 40)),
            (CGSize(width: 360, height: 292), 152.7, 87, (56.7, 53.8), (56.7, 43.2), (29, 37), (36.3, 41.1)),
            (CGSize(width: 410, height: 250), 128.1, 99.5, (65, 44.2), (65, 37), (34, 31.7), (42.5, 35.2)),
        ]
        for (z, rowA, column, rate, direction, oct, out) in table {
            let L = euclideousPhoneEuclidLayout(W: z.width, H: z.height), n = "\(z.width) × \(z.height)"
            near(L.rowA, rowA, n); near(L.hits.width, column, n); near(L.steps.width, column, n); near(L.rates[0].width, rate.0, n); near(L.rates[0].height, rate.1, n)
            near(L.directions[0].width, direction.0, n); near(L.directions[0].height, direction.1, n); near(L.octBoxes[0].width / 5, oct.0, n); near(L.octBoxes[0].height, oct.1, n)
            near(L.outs[0][0].width, out.0, n); near(L.outs[0][0].height, out.1, n)
            XCTAssertEqual(L.floors.isEmpty, z.height >= 284, "\(n): \(L.floors)")
            print("MM2 EUCLID \(f(z.width)) × \(f(z.height)): row A \(f(L.rowA)), HITS and STEPS \(f(L.hits.width)) wide, a rate key \(f(L.rates[0].width)) × \(f(L.rates[0].height)), a direction key \(f(L.directions[0].width)) × \(f(L.directions[0].height)), "
                  + "an OCT box \(f(L.octBoxes[0].width / 5)) × \(f(L.octBoxes[0].height)), an output \(f(L.outs[0][0].width)) × \(f(L.outs[0][0].height)); the keys of A \(f(L.keyH))\(L.floors.isEmpty ? "" : "; FLOOR: \(L.floors)")")
        }
        // the structure, at every view the page gives a lane tab
        for w in stride(from: CGFloat(319), through: 600, by: 13.5) { for h in stride(from: CGFloat(250), through: 560, by: 9.5) {
            let L = euclideousPhoneEuclidLayout(W: w, H: h), n = "\(w) × \(h)", area = CGRect(x: 0, y: 0, width: w, height: h), half = (w - 4) / 2, k = max(0.85, min(1.25, h / 284))
            let all = [L.hits, L.steps, L.offset] + L.rates + L.feels + L.directions + L.octLabel + L.octBoxes + L.outLabel + L.outs.flatMap { $0 }
            for r in all { XCTAssertTrue(inside(r, area), "\(n): \(r)") }
            for i in all.indices { for j in all.indices where j > i { XCTAssertTrue(all[i].insetBy(dx: eps, dy: eps).intersection(all[j]).isEmpty, "\(n): \(all[i]) and \(all[j]) overlap") } }
            XCTAssertEqual(L.keyH, 36 * k, accuracy: eps, n); XCTAssertEqual(L.offset.height, 42 * k, accuracy: eps, n); XCTAssertEqual(L.octBoxes[0].height, 36 * k, accuracy: eps, n); XCTAssertEqual(L.outs[0][0].height, 40 * k, accuracy: eps, n)
            // 7.1: rows 6 apart, halves 4 apart
            XCTAssertEqual(L.offset.minY - L.hits.maxY, 6, accuracy: eps, n); XCTAssertEqual(L.octBoxes[0].minY - L.offset.maxY, 6, accuracy: eps, n); XCTAssertEqual(L.outs[0][0].minY - L.octBoxes[0].maxY, 6, accuracy: eps, n)
            XCTAssertEqual(L.outs[1][3].maxY, h, accuracy: eps, n); XCTAssertEqual(L.outs[1][3].maxX, w, accuracy: eps, n)
            XCTAssertEqual(L.offset.width, half, accuracy: eps, n); XCTAssertEqual(L.rates[0].minX, half + 4, accuracy: eps, n); XCTAssertEqual(L.steps.maxX, half, accuracy: eps, n); XCTAssertEqual(L.steps.minX - L.hits.maxX, 4, accuracy: eps, n)
            // 7.4: the feels are level with the − keys, the rates share what is over them; 7.5: the directions stand in the rate's three columns
            XCTAssertEqual(L.feels[0].minY, L.hits.maxY - L.keyH, accuracy: eps, n); XCTAssertEqual(L.feels[0].maxY, L.rowA, accuracy: eps, n); XCTAssertEqual(L.rates[3].minY - L.rates[0].maxY, 4, accuracy: eps, n); XCTAssertEqual(L.feels[0].minY - L.rates[3].maxY, 4, accuracy: eps, n)
            for i in 0..<3 { XCTAssertEqual(L.directions[i].minX, L.rates[i].minX, accuracy: eps, n); XCTAssertEqual(L.directions[i].width, L.rates[i].width, accuracy: eps, n); XCTAssertEqual(L.feels[i].minX, L.rates[i + 3].minX, accuracy: eps, n) }
            // 7.6, 7.7: a label 33 wide, then the boxes, or four equal targets the row's height that hold the token
            for p in 0..<2 {
                XCTAssertEqual(L.octLabel[p].width, 33); XCTAssertEqual(L.octBoxes[p].minX, L.octLabel[p].maxX, accuracy: eps, n); XCTAssertEqual(L.octBoxes[p].maxX, p == 0 ? half : w, accuracy: eps, n)
                XCTAssertEqual(L.outs[p][0].minX, L.outLabel[p].maxX, accuracy: eps, n); XCTAssertEqual(L.outs[p][3].maxX, p == 0 ? half : w, accuracy: eps, n)
                for o in L.outs[p] { XCTAssertGreaterThanOrEqual(min(o.width, o.height), E.token - eps, "\(n): the token is 31 across") }
            }
            // the value boxes keep Fourfold's 52, and the rate keys are never under the 36 a key has there
            XCTAssertGreaterThanOrEqual(L.rowA - 2 * L.keyH - 8, 52 - eps, n); XCTAssertGreaterThanOrEqual(L.rates[0].height, 36, n)
        } }
    }

    // MARK: §8 — the other lane tabs, without the rows EUCLID has now

    func testRiffAndStackWithoutTheirOutputRows() {
        for (w, h) in [(346, 284), (378, 284), (360, 292), (410, 250), (319, 250), (588, 500)] as [(CGFloat, CGFloat)] {
            let n = "\(w) × \(h)"
            let r = euclideousRiffTabLayout(contentAreaH: h, fullWidth: w, grow: true, outputRow: false), was = euclideousRiffTabLayout(contentAreaH: h, fullWidth: w, grow: true, outputRow: true)
            XCTAssertEqual(r.outputRowHeight, 0, n); XCTAssertEqual(r.rowAHeight + 2 * r.bandHeight + 2 * r.rowGap, h, accuracy: eps, "\(n): the three rows fill the tab")
            XCTAssertEqual(was.rowAHeight + 2 * was.bandHeight + was.outputRowHeight + 3 * was.rowGap, h, accuracy: eps, n)
            XCTAssertGreaterThanOrEqual(r.rowAHeight, was.rowAHeight - eps, n); XCTAssertGreaterThanOrEqual(r.bandHeight, was.bandHeight - eps, "\(n): the rows above share its height")
            XCTAssertFalse(r.rowAUnderFloor, n)
            // 2.4: the MOVE band in a tab under 348 wide: ADVANCE EVERY gives way first; from 340 up nothing is under its Fourfold size
            XCTAssertEqual(r.strideUnderFloor || r.advanceEveryUnderFloor, w < 340, n); XCTAssertEqual(r.strideX + r.strideWidth, w - 4, accuracy: eps, n)
            if w >= 348 { XCTAssertEqual(r.advanceEveryWidth, 168, n) }
            let s = euclideousPlayAsRowsLayout(contentAreaH: h, fullWidth: w, grow: true, emit: false), before = euclideousPlayAsRowsLayout(contentAreaH: h, fullWidth: w, grow: true, emit: true)
            XCTAssertEqual(s.emitRow, .zero, n); XCTAssertTrue(s.fits, n); XCTAssertEqual(s.bassRow.maxY, h, accuracy: eps, "\(n): six rows fill the tab"); XCTAssertEqual(before.emitRow.maxY, h, accuracy: eps, n)
            XCTAssertGreaterThan(s.rowHeight, before.rowHeight, n)
            print("MM2 RIFF and STACK \(n): RIFF's row A \(f(was.rowAHeight)) → \(f(r.rowAHeight)), its bands \(f(was.bandHeight)) → \(f(r.bandHeight)), ADVANCE EVERY \(f(r.advanceEveryWidth)) and STRIDE \(f(r.strideWidth)) wide\(r.strideUnderFloor || r.advanceEveryUnderFloor ? " (FLOOR 160 and 56)" : ""); STACK's rows \(f(before.rowHeight)) → \(f(s.rowHeight))")
        }
        // Fourfold's and Mini Drums' tabs are what they were: the defaults draw the rows
        let f = euclideousRiffTabLayout(contentAreaH: 232, fullWidth: 359, grow: false); XCTAssertEqual(f.outputRowHeight, 38); XCTAssertEqual(f, euclideousRiffTabLayout(contentAreaH: 232, fullWidth: 359, grow: false, outputRow: true))
        let g = euclideousPlayAsRowsLayout(contentAreaH: 232, fullWidth: 359, grow: false); XCTAssertNotEqual(g.emitRow, .zero); XCTAssertEqual(g, euclideousPlayAsRowsLayout(contentAreaH: 232, fullWidth: 359, grow: false, emit: true))
    }

    /// 8.2: VELOCITY, GATE, RESETS and FILL at the views the page gives a lane tab (284 tall in AUM, down to 250): whole, by their own layout functions. RESETS has its ALL row from 284 up (the Minis ferry's 6.9).
    func testTheOtherLaneTabsAreWhole() {
        var sizes: [CGSize] = [CGSize(width: 346, height: 284), CGSize(width: 378, height: 284), CGSize(width: 360, height: 292), CGSize(width: 410, height: 250), CGSize(width: 331, height: 252)]
        for p in Self.phones { for app in [true, false] { sizes.append(euclideousPhoneLayout(room(p.w, p.h, top: p.top, bottom: p.bottom, app: app)).view.size) } }
        for b in sizes {
            let n = "\(f(b.width)) × \(f(b.height))", area = CGRect(origin: .zero, size: b)
            let v = euclideousVelTabV2Layout(width: b.width, height: b.height), g = euclideousGateModeLayout(v)
            XCTAssertTrue(v.allFrames.allSatisfy { inside($0, area) } && !v.gridCells.contains { $0.height < 24 }, "\(n): VELOCITY"); XCTAssertTrue(g.sliders.levelTrack.height >= 60 && inside(g.modeSwitch, area), "\(n): GATE")
            for (r, m, w) in [(false, false, false), (true, false, true), (true, false, false), (false, true, false), (true, true, false)] {
                let c = euclideousPhoneResets(body: b, rhythmActive: r, melodyActive: m, withRhythm: w, allOnTop: true, grow: true)
                XCTAssertTrue(c.cardY + c.card.contentBottom <= b.height + eps && c.card.row1Fits && !c.card.buttonTruncates, "\(n): RESETS")
                XCTAssertEqual(c.allRow != nil, b.height >= 284 - eps, "\(n): RESETS' ALL row")
            }
            let fill = euclideousFillTabV2Layout(box: b, loop: 16, grow: true)
            XCTAssertTrue(fill.rowH >= EuclideousFillV2Metrics.rowMinH - eps && fill.rollH >= EuclideousFillV2Metrics.rollMinH - eps && [fill.swell, fill.roll, fill.chance, fill.brk, fill.land].allSatisfy { inside($0, area) }, "\(n): FILL")
        }
    }
}
private func XCTAssertEqual(_ a: CGRect, _ b: CGRect, accuracy: CGFloat, _ message: String = "", file: StaticString = #filePath, line: UInt = #line) {
    for (x, y) in zip([a.minX, a.minY, a.width, a.height], [b.minX, b.minY, b.width, b.height]) { XCTAssertEqual(x, y, accuracy: accuracy, message, file: file, line: line) }
}
