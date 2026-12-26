//  PhoneLayoutTests.swift
//  FOURFOLD MINI (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §9 tests 5, 6, 7 and 9, and the pure half of 8: the PHONE page's frames (`PhoneLayout.swift`), swept with every lane tab's and every grid's own layout
//  function. The sweeps find TALL's and SHORT's smallest sizes by themselves and compare them with the ones the page uses. The printed lines (PHONE …) are the tables in `Docs/mini-melodic-findings.md`.

import XCTest

/// The MELODIC lane tabs that are not whole in a body of this size, asked of the views' own layout functions. (The Controller's cards are drawn by the same views: `FourfoldControllerTests`.)
func melodicLaneTabsNotWhole(_ b: CGSize) -> [String] {
    let eps: CGFloat = 0.001
    func inside(_ a: CGRect, _ b: CGRect) -> Bool { b.insetBy(dx: -eps, dy: -eps).contains(a) }
    let area = CGRect(origin: .zero, size: b)
    var out: [String] = []
    let pool = euclideousInputsTabLayout(contentAreaH: b.height), row = euclideousPoolOutRowLayout(width: b.width, height: 44)
    if !pool.fits || !pool.rowFrames(width: b.width).allSatisfy({ inside($0, area) }) || row.shrinks.contains(where: { $0.hasPrefix("boxes") }) { out.append("POOL") }
    let e = euclideousEuclidTabLayout(W: b.width, H: b.height)
    if !e.floors.isEmpty || !inside(e.groupTile(2, y: e.rowCY), area) { out.append("EUCLID") }
    let r = euclideousRiffTabLayout(contentAreaH: b.height, fullWidth: b.width)
    if r.underFloor || r.outputRowTop + r.outputRowHeight > b.height + eps { out.append("RIFF") }
    let s = euclideousPlayAsRowsLayout(contentAreaH: b.height, fullWidth: b.width)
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
    let fill = euclideousFillTabV2Layout(box: b, loop: 16)
    if fill.rowH < EuclideousFillV2Metrics.rowMinH - eps || fill.rollH < EuclideousFillV2Metrics.rollMinH - eps || ![fill.swell, fill.roll, fill.chance, fill.brk, fill.land].allSatisfy({ inside($0, area) }) { out.append("FILL") }
    let alt = euclideousAltCardLayout(size: b)
    if alt.appliedCase == .cantFit || !inside(alt.stack.panel, area) || !inside(alt.stack.octBoxes, area) { out.append("ALT") }
    return out
}

final class PhoneLayoutTests: XCTestCase {
    private typealias M = EuclideousPhoneMetrics
    private let eps: CGFloat = 0.001
    private func f(_ v: CGFloat) -> String { let r = (v * 100).rounded() / 100; return r == r.rounded() ? "\(Int(r))" : "\(r)" }
    private func inside(_ a: CGRect, _ b: CGRect) -> Bool { b.insetBy(dx: -eps, dy: -eps).contains(a) }

    // MARK: is a view whole at a size? (asked of the views' own layout functions)

    private func brokenTabs(_ b: CGSize) -> [String] { melodicLaneTabsNotWhole(b) }
    /// The grids that are not whole in a view of this size, drawn as the page draws them (`euclideousPhoneGridPanel`).
    private func brokenGrids(_ v: CGSize) -> [String] {
        let area = CGRect(origin: .zero, size: v)
        var out: [String] = []
        for g in EuclideousPhoneGrid.allCases {
            let p = euclideousPhoneGridPanel(view: v, g)
            func drawn(_ r: CGRect) -> CGRect { r.offsetBy(dx: p.offset.x, dy: p.offset.y) }
            switch g {
            case .riff:
                let l = euclideousRiffPanelLayout(box: p.size)
                let last = l.railSegmentFrame(lane: 3, column: 7), first = l.cellFrame(column: 0, rank: 8)
                if l.belowFloor || l.tabRowH != EuclideousRiffPanelMetrics.tabRowH || l.cellW < EuclideousRiffPanelMetrics.minCellW || !inside(drawn(last), area) || !inside(drawn(first), area) { out.append("RIFF grid") }
            case .stack:
                let l = euclideousStackGridLayout(box: p.size, phone: true)   // its rows no shorter than the riff grid's shortest
                if l.rowH < EuclideousRiffPanelMetrics.minRowH || !inside(drawn(l.cell(row: l.rowCount - 1, lane: 3)), area) || !inside(drawn(l.header(0)), area) { out.append("STACK grid") }
            case .velocityGate:
                let l = euclideousVelGatePanelLayout(box: p.size)
                if l.cellH < 15 || !inside(drawn(l.cellFrame(.vel, column: 0, row: 4)), area) || drawn(CGRect(x: 0, y: 0, width: 1, height: l.contentBottom)).maxY > v.height + eps { out.append("VEL/GATE grid") }
            case .out:
                let l = outGridFrames(panel: p.size, tabRow: false)
                if l.buttonW < OutGridFrames.minButton.width || l.rowH < OutGridFrames.minButton.height || abs(l.size.width - v.width) > eps || abs(l.size.height - v.height) > eps { out.append("OUT grid") }
            }
        }
        return out
    }
    private func broken(_ size: CGSize, _ v: EuclideousPhoneVariant?) -> [String] {
        let l = euclideousPhoneLayout(size: size, variant: v)
        return brokenTabs(l.laneBody.size) + brokenGrids(l.gridView.size)
    }

    // MARK: §3.4 / §9 test 9 — the smallest sizes

    /// The sweep: at each variant, the smallest page height and the smallest width at which nothing is broken. They are the numbers the page switches and scales by.
    func testTheSweepFindsTheMinimums() {
        for v in EuclideousPhoneVariant.allCases {
            let h = stride(from: CGFloat(500), through: 900, by: 1).first { broken(CGSize(width: 402, height: $0), v).isEmpty }
            XCTAssertEqual(h, M.minH(v), "\(v): the smallest whole height")
            print("PHONE min height \(v): page \(f(M.minH(v))), usable screen in the app \(f(M.minH(v) + M.pad + M.transportH)); one point less breaks: \(broken(CGSize(width: 402, height: M.minH(v) - 1), v).joined(separator: ", "))")
        }
        let w = stride(from: CGFloat(300), through: 440, by: 1).first { broken(CGSize(width: $0, height: 760), .tall).isEmpty }
        XCTAssertEqual(w, M.minW, "the smallest whole width")
        XCTAssertEqual(M.minW, M.bodyMinW + 2 * M.boxPad + 2 * M.pad)
        print("PHONE min width: \(f(M.minW)); one point less breaks: \(broken(CGSize(width: M.minW - 1, height: 760), .tall).joined(separator: ", "))")
        XCTAssertEqual(M.minH(.tall), 708); XCTAssertEqual(M.minH(.short), 614); XCTAssertEqual(M.gridMinH, 269); XCTAssertEqual(M.bodyMinH, 226); XCTAssertEqual(M.boxMinH, 327)
    }

    /// Each lane tab's and each grid's own smallest height at 375 wide, for the report's table.
    func testEachViewsOwnMinimum() {
        let w = euclideousPhoneLayout(size: CGSize(width: 375, height: 708)).laneBody.width
        XCTAssertEqual(w, 351)
        for tab in ["POOL", "EUCLID", "RIFF", "STACK", "VELOCITY", "GATE", "RESETS", "FILL", "ALT"] {
            let h = stride(from: CGFloat(100), through: 400, by: 1).first { !brokenTabs(CGSize(width: w, height: $0)).contains(tab) }
            XCTAssertNotNil(h, tab); XCTAssertLessThanOrEqual(h ?? 999, M.bodyMinH, tab)
            print("PHONE tab \(tab): whole from \(f(h ?? -1)) tall at \(f(w)) wide")
        }
        for g in ["RIFF grid", "STACK grid", "VEL/GATE grid", "OUT grid"] {
            let h = stride(from: CGFloat(100), through: 400, by: 1).first { !brokenGrids(CGSize(width: w, height: $0)).contains(g) }
            XCTAssertNotNil(h, g); XCTAssertLessThanOrEqual(h ?? 999, M.gridMinH, g)
            print("PHONE \(g): whole from \(f(h ?? -1)) tall at \(f(w)) wide")
        }
        // the one thing that is smaller than on Fourfold's card: POOL's output discs, by the row's own rule (28 where the row is 352 wide)
        XCTAssertEqual(euclideousPoolOutRowLayout(width: 351, height: 44).disc, 27); XCTAssertEqual(euclideousPoolOutRowLayout(width: 352, height: 44).disc, 28)
    }

    /// §6.3: both grids' % buttons are whole and Fourfold's size, in the corner their grid leaves free, and the % editor's LANE band is STACK's header row.
    func testThePercentButtonsAreWhole() {
        for v in [CGSize(width: 348, height: 269), CGSize(width: 378, height: 289), CGSize(width: 416, height: 371)] {
            let area = CGRect(origin: .zero, size: v), full = CGSize(width: v.width + 16, height: 313)
            let r = euclideousPhoneGridPanel(view: v, .riff), s = euclideousPhoneGridPanel(view: v, .stack)
            let riff = euclideousRiffChanceToggleRect(box: r.size).offsetBy(dx: r.offset.x, dy: r.offset.y), stack = euclideousStackChanceToggleRect(box: s.size, phone: true).offsetBy(dx: s.offset.x, dy: s.offset.y)
            XCTAssertTrue(inside(riff, area)); XCTAssertTrue(inside(stack, area))
            XCTAssertEqual(riff.size, euclideousRiffChanceToggleRect(box: full).size); XCTAssertEqual(stack.size, euclideousStackChanceToggleRect(box: full).size)
            XCTAssertEqual(riff.maxY, v.height, accuracy: eps); XCTAssertEqual(stack.origin, .zero)
            let L = euclideousStackGridLayout(box: s.size, phone: true), band = euclideousStackChanceLaneBand(box: s.size, phone: true)
            for lane in 0..<4 {
                let h = L.header(lane), seg = band.segments[lane]
                XCTAssertEqual(h.minY, stack.minY - s.offset.y); XCTAssertEqual(h.height, stack.height); XCTAssertTrue(inside(seg, h)); XCTAssertFalse(h.offsetBy(dx: s.offset.x, dy: s.offset.y).intersects(stack))
                XCTAssertEqual(L.cell(row: 0, lane: lane).minY - h.maxY, 4); XCTAssertEqual(L.cell(row: 7, lane: lane).maxY + s.offset.y, v.height, accuracy: eps)
            }
        }
    }

    // MARK: §9 test 5 — every size

    private static let widths: [CGFloat] = [375, 390, 393, 402, 430, 440], heights: [CGFloat] = [667, 812, 844, 852, 874, 932, 956]
    /// What iPhones of that height keep clear above and below (portrait).
    private static func insets(_ h: CGFloat) -> (top: CGFloat, bottom: CGFloat) { switch h { case ...667: return (20, 0); case ...812: return (50, 34); case ...844: return (47, 34); case 852, 932: return (59, 34); default: return (62, 34) } }
    /// Sizes a host may give the plug-in. AUM's own could not be measured here (finding (l)); these are guesses at small, usual, wide and full-screen windows.
    private static let hosts: [CGSize] = [CGSize(width: 402, height: 700), CGSize(width: 402, height: 640), CGSize(width: 390, height: 560), CGSize(width: 375, height: 480), CGSize(width: 320, height: 568), CGSize(width: 390, height: 300),
                                          CGSize(width: 844, height: 390), CGSize(width: 932, height: 430), CGSize(width: 667, height: 375), CGSize(width: 768, height: 1024)]

    private func check(_ L: EuclideousPhoneLayout, _ name: String) {
        let page = CGRect(origin: .zero, size: L.size), body = page.insetBy(dx: M.pad, dy: M.pad)
        // §3.3: the header, the lanes panel and the box, 6 apart and 6 from the edges
        for r in L.header { XCTAssertTrue(inside(r, body), "\(name): header \(r)"); XCTAssertEqual(r.height, 44) }
        XCTAssertEqual(L.lanesPanel.minY, M.pad + 44 + 6); XCTAssertEqual(L.box.minY - L.lanesPanel.maxY, 6, accuracy: eps); XCTAssertEqual(L.box.maxY, L.size.height - 6, accuracy: eps)
        XCTAssertEqual(L.box.minX, 6); XCTAssertEqual(L.box.maxX, L.size.width - 6, accuracy: eps); XCTAssertEqual(L.lanesPanel.width, L.box.width)
        // §4.1: left to right, 4 apart, the status button taking the rest
        for (a, b) in zip(L.header, L.header.dropFirst()) { XCTAssertEqual(b.minX - a.maxX, 4, accuracy: eps, "\(name): the header's gaps") }
        XCTAssertEqual([L.riffMaster.width, L.undo.width, L.redo.width, L.load.width, L.settings.width, L.stackMaster.width], [44, 36, 36, 36, 36, 44])
        XCTAssertGreaterThan(L.status.width, 60, "\(name): the key's button")
        // §5: four strips 3 apart inside the panel, every part inside its strip, none touching another
        XCTAssertEqual(L.strips.count, 4)
        for (i, s) in L.strips.enumerated() {
            XCTAssertTrue(inside(s, L.lanesPanel)); XCTAssertEqual(s.height, L.variant == .tall ? 74 : 50); if i > 0 { XCTAssertEqual(s.minY - L.strips[i - 1].maxY, 3, accuracy: eps) }
            let p = euclideousPhoneStripParts(s, variant: L.variant)
            var parts = [p.edit, p.playRiff, p.steps, p.playStack]; if L.variant == .tall { parts.append(p.count) }
            for (j, a) in parts.enumerated() { XCTAssertTrue(inside(a, s), "\(name): strip part \(j)"); for b in parts[(j + 1)...] { XCTAssertFalse(a.insetBy(dx: eps, dy: eps).intersects(b), "\(name): strip parts overlap") } }
            // §5.5: the edit button's touch area: its column's width by at least 30, never over PLAY RIFF
            XCTAssertGreaterThanOrEqual(p.editHit.height, 30); XCTAssertGreaterThanOrEqual(p.editHit.width, p.edit.width); XCTAssertTrue(inside(p.edit, p.editHit)); XCTAssertFalse(p.editHit.insetBy(dx: eps, dy: eps).intersects(p.playRiff))
            XCTAssertGreaterThanOrEqual(p.steps.width, EuclideousCompactMetrics.stepsFloor)
        }
        // §6: both states fill the box inside its 6 pt padding
        let inner = L.box.insetBy(dx: 6, dy: 6)
        for (tabs, view, n) in [(L.gridTabs, L.gridView, 1), (L.laneTabs, L.laneBody, 2)] {
            XCTAssertEqual(tabs.height, CGFloat(n) * 40 + CGFloat(n - 1) * 3); XCTAssertEqual(tabs.origin.x, inner.minX); XCTAssertEqual(tabs.origin.y, inner.minY, accuracy: eps); XCTAssertEqual(tabs.width, inner.width, accuracy: eps)
            XCTAssertEqual(view.minY - tabs.maxY, 6, accuracy: eps); XCTAssertEqual(view.maxY, inner.maxY, accuracy: eps); XCTAssertEqual(view.width, inner.width, accuracy: eps)
        }
        XCTAssertEqual(broken(L.size, nil), [], "\(name): not whole")
        XCTAssertEqual(L.page.minY, 56); XCTAssertEqual(L.page.maxY, L.size.height - 6, accuracy: eps)
        // §3.4: TALL exactly where everything is whole in TALL
        XCTAssertEqual(L.variant == .tall, broken(L.size, .tall).isEmpty, "\(name): the variant")
    }

    func testEverySizeOfTheSpec() {
        for w in Self.widths { for h in Self.heights { for withInsets in [true, false] { for app in [true, false] {
            let ins = withInsets ? Self.insets(h) : (0, 0), safe = CGSize(width: w, height: h - ins.0 - ins.1)
            let view = app ? euclideousPhoneAppPage(safe: safe) : safe
            let z = fourfoldPageSizing(view: CGSize(width: view.width, height: view.height + ins.1), bottomInset: ins.1, compactMode: .off, product: .miniMelodic)
            XCTAssertEqual(z.sizeClass, .phone); XCTAssertTrue(z.known)
            let name = "\(f(w)) × \(f(h)) \(withInsets ? "with" : "without") insets, \(app ? "app" : "host")"
            let L = euclideousPhoneLayout(size: z.fit.renderSize); check(L, name)
            // §3.5: never above 1×; at 1× the page has the view's own size
            XCTAssertLessThanOrEqual(z.fit.scale, 1)
            if view.height >= M.minH(.short) { XCTAssertEqual(z.fit, EuclideousScaleFit(renderSize: view, scale: 1, origin: .zero, scaled: false), name) } else {
                XCTAssertEqual(z.fit.scale, view.height / M.minH(.short), accuracy: 1e-9, name); XCTAssertEqual(z.fit.renderSize.height, M.minH(.short))
                XCTAssertEqual(z.fit.renderSize.width * z.fit.scale, min(w, 440 * z.fit.scale), accuracy: eps, "\(name): the full width, up to 440")
            }
            print("PHONE \(name): \(L.variant == .tall ? "TALL" : "SHORT") ×\(f(z.fit.scale)) page \(f(L.size.width)) × \(f(L.size.height)) status \(f(L.status.width)) grid \(f(L.gridView.width)) × \(f(L.gridView.height)) lane body \(f(L.laneBody.width)) × \(f(L.laneBody.height))")
        } } } }
        for s in Self.hosts {
            let z = fourfoldPageSizing(view: s, bottomInset: 0, compactMode: .off, product: .miniMelodic), L = euclideousPhoneLayout(size: z.fit.renderSize)
            check(L, "host \(f(s.width)) × \(f(s.height))")
            let drawn = CGRect(origin: z.fit.origin, size: CGSize(width: z.fit.renderSize.width * z.fit.scale, height: z.fit.renderSize.height * z.fit.scale))
            XCTAssertTrue(inside(drawn, CGRect(origin: .zero, size: s)), "\(s)"); XCTAssertEqual(drawn.midX, s.width / 2, accuracy: eps, "\(s): centred")
            XCTAssertLessThanOrEqual(z.fit.scale, 1); XCTAssertLessThanOrEqual(z.fit.renderSize.width, 440); XCTAssertGreaterThanOrEqual(z.fit.renderSize.width, M.minW)
            print("PHONE host \(f(s.width)) × \(f(s.height)): \(L.variant == .tall ? "TALL" : "SHORT") ×\(f(z.fit.scale)) page \(f(L.size.width)) × \(f(L.size.height)), drawn \(f(drawn.width)) × \(f(drawn.height))")
        }
    }

    /// The window the plug-in asks for shows the page whole, in TALL and at full size: a host may well go by it.
    func testTheSizeThePlugInAsksFor() {
        let asked = FourfoldProduct.miniMelodic.plugInSize, z = fourfoldPageSizing(view: asked, bottomInset: 0, compactMode: .off, product: .miniMelodic)
        XCTAssertEqual(z.fit, EuclideousScaleFit(renderSize: asked, scale: 1, origin: .zero, scaled: false)); XCTAssertEqual(euclideousPhoneLayout(size: asked).variant, .tall)
    }

    /// Every size in between too, a point at a time: nothing is ever not whole, and a scaled page is never narrower or shorter than SHORT's minimum.
    func testNoSizeBreaksAnything() {
        for w in stride(from: CGFloat(200), through: 1000, by: 37) { for h in stride(from: CGFloat(160), through: 1100, by: 13) {
            let z = fourfoldPageSizing(view: CGSize(width: w, height: h), bottomInset: 0, compactMode: .off, product: .miniMelodic), s = z.fit.renderSize
            XCTAssertGreaterThanOrEqual(s.width, M.minW); XCTAssertGreaterThanOrEqual(s.height, M.minH(.short)); XCTAssertEqual(broken(s, nil), [], "\(w) × \(h)")
            XCTAssertEqual(s.height * z.fit.scale, h, accuracy: 0.01, "\(w) × \(h): the height is filled")
        } }
        for h in stride(from: M.minH(.short) - 3, through: M.minH(.tall) + 3, by: 0.25) { XCTAssertEqual(broken(euclideousPhoneFit(safe: CGSize(width: 393, height: h)).renderSize, nil), [], "\(h)") }
    }

    /// §3.1: Fourfold's page is never PHONE, and its sizing is what it was.
    func testFourfoldIsNeverPhone() {
        for w in stride(from: CGFloat(300), through: 1400, by: 110) { for h in stride(from: CGFloat(300), through: 1400, by: 110) { for m in [EuclideousCompactMode.off, .auto, .always] {
            XCTAssertNotEqual(fourfoldPageSizing(view: CGSize(width: w, height: h), bottomInset: 20, compactMode: m).sizeClass, .phone)
        } } }
        XCTAssertEqual(fourfoldPageSizing(view: .zero, bottomInset: 0, compactMode: .off, product: .miniMelodic).sizeClass, .phone); XCTAssertFalse(fourfoldPageSizing(view: .zero, bottomInset: 0, compactMode: .off, product: .miniMelodic).known)
    }

    // MARK: §9 test 6 — the masters

    func testTheMastersStandOverThePlayColumns() {
        for (h, v) in [(CGFloat(760), EuclideousPhoneVariant.tall), (650, .short)] { for w in stride(from: M.minW, through: M.maxW, by: 1) {
            let L = euclideousPhoneLayout(size: CGSize(width: w, height: h)); XCTAssertEqual(L.variant, v)
            for s in L.strips { let p = euclideousPhoneStripParts(s, variant: v)
                XCTAssertEqual(L.riffMaster.minX, p.playRiff.minX, accuracy: eps); XCTAssertEqual(L.riffMaster.maxX, p.playRiff.maxX, accuracy: eps)
                XCTAssertEqual(L.stackMaster.minX, p.playStack.minX, accuracy: eps); XCTAssertEqual(L.stackMaster.maxX, p.playStack.maxX, accuracy: eps)
            }
        } }
        // SHORT's strip is Compact's own (§5.4)
        let L = euclideousPhoneLayout(size: CGSize(width: 390, height: 650)), c = euclideousCompactStripParts(stripRect: L.strips[2]), p = euclideousPhoneStripParts(L.strips[2], variant: .short)
        XCTAssertEqual([p.edit, p.editHit, p.playRiff, p.steps, p.playStack], [c.chip, c.chipHit, c.playRiff, c.steps, c.playStack]); XCTAssertEqual(p.count, .zero); XCTAssertEqual(L.lanesPanel.height, 219)
        // TALL's numbers (§5.2)
        let T = euclideousPhoneLayout(size: CGSize(width: 402, height: 728)), t = euclideousPhoneStripParts(T.strips[0], variant: .tall)
        XCTAssertEqual(T.lanesPanel.height, 313); XCTAssertEqual(t.edit.size, CGSize(width: 44, height: 24)); XCTAssertEqual(t.playRiff.size, CGSize(width: 44, height: 41)); XCTAssertEqual(t.playRiff.minY - t.edit.maxY, 3)
        XCTAssertEqual(t.steps.height, 68); XCTAssertEqual(t.steps.width, 402 - 122); XCTAssertEqual(t.editHit.size, CGSize(width: 44, height: 30)); XCTAssertEqual(t.count.size, t.edit.size); XCTAssertEqual(t.playStack.size, t.playRiff.size)
    }

    // MARK: §9 test 7 — a resize there and back

    func testAResizeThereAndBackIsAFreshPage() {
        var box = EuclideousPhoneBox(); box.tapEdit(2); box.grid = .out
        let before = box, tall = CGSize(width: 402, height: 762), short = CGSize(width: 402, height: 640)
        func page(_ v: CGSize) -> EuclideousPhoneLayout { euclideousPhoneLayout(size: fourfoldPageSizing(view: v, bottomInset: 34, compactMode: .off, product: .miniMelodic).fit.renderSize) }
        let fresh = page(tall); XCTAssertEqual(fresh.variant, .tall)
        XCTAssertEqual(page(short).variant, .short); XCTAssertEqual(page(tall), fresh); XCTAssertEqual(box, before, "the box's state has nothing to do with the size")
    }

    // MARK: §6 the tab rows

    func testTheTabRows() {
        for w in stride(from: M.minW, through: M.maxW, by: 0.5) {
            let L = euclideousPhoneLayout(size: CGSize(width: w, height: 760))
            for (strip, cols, rows) in [(L.gridTabs, 4, 1), (L.gridTabs, 5, 1), (L.laneTabs, 5, 2)] {
                let c = euclideousPhoneTabCells(strip: strip.size, columns: cols, rows: rows), area = CGRect(origin: .zero, size: strip.size)
                XCTAssertEqual(c.count, cols * rows)
                for (i, a) in c.enumerated() {
                    XCTAssertTrue(inside(a.fill, a.hit) && inside(a.hit, area)); XCTAssertEqual(a.fill.width, c[0].fill.width, accuracy: eps); XCTAssertGreaterThanOrEqual(a.hit.height, 40)
                    if i % cols > 0 { XCTAssertEqual(a.fill.minX - c[i - 1].fill.maxX, 3, accuracy: eps); XCTAssertEqual(a.hit.minX, c[i - 1].hit.maxX, accuracy: eps, "no dead gap") }
                    if i >= cols { XCTAssertEqual(a.fill.minY - c[i - cols].fill.maxY, 3, accuracy: eps); XCTAssertEqual(a.hit.minY, c[i - cols].hit.maxY, accuracy: eps) }
                }
                XCTAssertEqual(c.map { $0.hit.width * $0.hit.height }.reduce(0, +), area.width * area.height, accuracy: 0.1, "the cells cover the row")
            }
        }
        // §6.5: the narrowest label's spare width at 375
        let L = euclideousPhoneLayout(size: CGSize(width: 375, height: 708)), S = EuclideousLaneStripMetrics.self
        let lane = euclideousPhoneTabCells(strip: L.laneTabs.size, columns: 5, rows: 2)[0].fill.width, grid = euclideousPhoneTabCells(strip: L.gridTabs.size, columns: 4, rows: 1)[0].fill.width
        let tabs = euclideousLaneStripOrder(features: .miniMelodic)
        XCTAssertEqual(tabs.count, 9, "the tenth cell is empty")
        for t in tabs { XCTAssertGreaterThanOrEqual(lane - S.labelWidth(t.label.count), 0, t.label) }
        for g in EuclideousPhoneGrid.allCases { XCTAssertGreaterThanOrEqual(grid - S.labelWidth(g.label.count), 0, g.label) }
        let tight = tabs.min { lane - S.labelWidth($0.label.count) < lane - S.labelWidth($1.label.count) }!
        print("PHONE lane tabs at 375: cells \(f(lane)) wide, the longest label \(tight.label) has \(f(lane - S.labelWidth(tight.label.count))) to spare; the grids' cells \(f(grid)), VEL/GATE has \(f(grid - S.labelWidth(8)))")
        XCTAssertEqual(EuclideousPhoneGrid.allCases.map { $0.label }, ["RIFF", "STACK", "VEL/GATE", "OUT"]); XCTAssertEqual(EuclideousPhoneGrid.allCases.map { $0.spoken }, ["Riff", "Stack", "Velocity and gate", "Out"])
    }

    // MARK: §6.1, §6.2 the box (the pure half of §9 test 8)

    func testTheBox() {
        var b = EuclideousPhoneBox()
        XCTAssertNil(b.lane); XCTAssertEqual(b.grid, .riff, "GRIDS on RIFF is what a first launch shows"); XCTAssertEqual(b.spoken, "Grids")
        b.grid = .velocityGate
        b.tapEdit(1); XCTAssertEqual(b.lane, 1); XCTAssertEqual(b.spoken, "Lane 2")
        b.tapEdit(3); XCTAssertEqual(b.lane, 3, "lane to lane"); b.tapEdit(3); XCTAssertNil(b.lane, "the one that is on goes back"); XCTAssertEqual(b.grid, .velocityGate, "to the grid it left")
    }

    // MARK: §5.3 the count

    func testTheCount() {
        var lines = (0..<4).map { _ in EuclidLine(noteSel: .all) }
        lines[0].pulses = 7; lines[0].steps = 16; lines[1].pulses = 3; lines[1].steps = 8
        XCTAssertEqual(euclideousPhoneCount(lane: 0, lines: lines).text, "7/16"); XCTAssertEqual(euclideousPhoneCount(lane: 0, lines: lines).spoken, "7 of 16 hits"); XCTAssertEqual(euclideousPhoneCount(lane: 1, lines: lines).text, "3/8")
    }

    // MARK: the app's transport row (Paul 2026-12-25), the status button's slot, the ALL row, the pop-ups

    func testTheTransportRow() {
        for w in stride(from: CGFloat(320), through: 460, by: 0.5) {
            let t = euclideousPhoneTransport(width: w), row = CGRect(x: 0, y: 0, width: max(M.minW, w), height: M.transportH), r = t.all
            XCTAssertEqual(t.scale, min(1, w / M.minW), accuracy: eps); XCTAssertTrue(r.allSatisfy { inside($0, row) })
            XCTAssertEqual(r[0].minX, M.pad, accuracy: eps); XCTAssertEqual(r[6].maxX, row.width - M.pad, accuracy: eps)
            for (a, b) in zip(r, r.dropFirst()) { XCTAssertGreaterThanOrEqual(b.minX - a.maxX, 2.6, "\(w)"); XCTAssertLessThanOrEqual(b.minX - a.maxX, w <= 440 ? 32 : 60) }
            // every button is Fourfold's own size
            XCTAssertEqual([t.play.size, t.stop.size], [CGSize(width: 52, height: 40), CGSize(width: 52, height: 40)]); XCTAssertEqual([t.minus.size, t.plus.size], [CGSize(width: 36, height: 36), CGSize(width: 36, height: 36)])
            XCTAssertEqual(t.bluetooth.size, CGSize(width: 44, height: 36)); XCTAssertGreaterThanOrEqual(t.tempo.width, 48); XCTAssertLessThanOrEqual(t.tempo.width, 56); XCTAssertGreaterThanOrEqual(t.position.width, 76)
        }
        let t = euclideousPhoneTransport(width: 402)
        XCTAssertEqual(t.tempo.width, 56); XCTAssertEqual(t.position.width, 84); XCTAssertEqual(t.stop.minX - t.play.maxX, 4)
        let range = 30.0...300.0
        XCTAssertEqual(euclideousPhoneTempoDrag(from: 120, dx: 30, dy: 0, range: range), 130, "right is faster"); XCTAssertEqual(euclideousPhoneTempoDrag(from: 120, dx: 0, dy: -30, range: range), 130, "up is faster")
        XCTAssertEqual(euclideousPhoneTempoDrag(from: 120, dx: 0, dy: 30, range: range), 110); XCTAssertEqual(euclideousPhoneTempoDrag(from: 120.4, dx: 0, dy: 0, range: range), 120, "whole numbers")
        XCTAssertEqual(euclideousPhoneTempoDrag(from: 290, dx: 300, dy: 0, range: range), 300); XCTAssertEqual(euclideousPhoneTempoDrag(from: 40, dx: -300, dy: 0, range: range), 30)
    }

    func testTheStatusButtonInItsSlot() {
        // the button's width at the four built steps for a key of `n` characters, one chord grid in use and MIDI IN on
        func widths(_ n: Int, chords: Int = 1, lamp: Bool = true) -> [CGFloat] {
            [(chords, lamp, 0), (chords, lamp, 1), (chords, false, 1), (0, false, 1)].map { euclideousHeaderLayoutButtonWidth(tokenCount: $0.0, lampShown: $0.1, readoutShown: false, step: $0.2, keyChars: n) }
        }
        XCTAssertEqual(euclideousPhoneStatusFit(slot: 400, widths: widths(7)), EuclideousPhoneStatusFit(trim: .full, chevron: true, pad: 10, whole: true))
        XCTAssertEqual(euclideousPhoneStatusFit(slot: 200, widths: widths(7)).trim, .noLamp, "the chord stays longer than the lamp, as built")
        XCTAssertEqual(euclideousPhoneStatusFit(slot: 120, widths: widths(7)), EuclideousPhoneStatusFit(trim: .keyOnly, chevron: true, pad: 10, whole: true))
        // a phone's slot by width: TALL from 390, SHORT on a 375 × 667
        var lines: [String] = []
        for (w, h) in [(CGFloat(375), CGFloat(650)), (375, 710), (390, 710), (393, 710), (402, 728), (430, 780), (440, 800)] {
            let L = euclideousPhoneLayout(size: CGSize(width: w, height: h)), slot = L.status.width
            let fits = (3...12).map { n in (n, euclideousPhoneStatusFit(slot: slot, widths: widths(n))) }
            XCTAssertTrue(fits.filter { $0.0 <= 7 }.allSatisfy { $0.1.whole }, "\(w): C MAJOR is whole on every phone")
            for (n, a) in fits where a.whole { XCTAssertLessThanOrEqual(EuclideousHeaderStatusMetrics.keyWidth(String(repeating: "C", count: n)) + 2 * a.pad + (a.chevron ? 16 : 0), slot + eps) }
            lines.append("\(f(w)) \(L.variant): slot \(f(slot)), a key of up to \(fits.last { $0.1.whole }!.0) characters whole")
        }
        print("PHONE status: " + lines.joined(separator: " · "))
    }

    func testTheAllRowAtThePhonesWidth() {
        for w in stride(from: M.minW - 24, through: M.maxW - 24, by: 0.5) {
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

    func testThePopUpsLandOnTheLaneBody() {
        let size = CGSize(width: 402, height: 728), body = euclideousPhoneLayout(size: size).laneBody, page = euclideousPhonePopupPage(body: body, size: size)
        typealias C = EuclideousLaneCardMetrics
        XCTAssertEqual(page.lanes.count, 4)
        for card in page.lanes {   // the sums `notesRepeatPopupCard` and `notesChainPopupCard` do
            XCTAssertEqual(CGRect(x: card.minX + C.inset, y: card.minY + C.bodyTop, width: C.innerWidth(cardWidth: page.laneBox.width), height: C.contentAreaH(cardHeight: page.laneBox.height)), body)
        }
    }

    /// The RIFF source picker covers the ADVANCE row whole (Fourfold's fixed 130 stops halfway down it in a taller body) and nothing of the LEN row, and its four rows keep Fourfold's floor.
    func testTheRiffSourcePickerEndsWithTheAdvanceRow() {
        for h in stride(from: M.bodyMinH, through: 420, by: 1) {
            let b = CGSize(width: 351, height: h), l = euclideousRiffTabLayout(contentAreaH: h, fullWidth: b.width), H = euclideousPhoneRiffPickerH(body: b)
            XCTAssertEqual(H, l.moveBandTop + l.bandHeight + l.rowGap, accuracy: eps); XCTAssertEqual(H, l.notesBandTop); XCTAssertFalse(euclideousRiffPickerRows(size: CGSize(width: b.width - 8, height: H)).belowFloor, "\(h)")
        }
    }

    // MARK: RESETS in the box

    func testResetsInTheBox() {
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

    // MARK: §7 the pages

    /// Every page the phone can have: test 5's sizes, the hosts', and each variant's smallest.
    private static let pages: [CGSize] = {
        var out = [CGSize(width: M.minW, height: M.minH(.short)), CGSize(width: M.minW, height: M.minH(.tall))]
        for w in widths { for h in heights { for app in [true, false] {
            let i = insets(h), safe = CGSize(width: w, height: h - i.top - i.bottom)
            out.append(euclideousPhoneFit(safe: app ? euclideousPhoneAppPage(safe: safe) : safe).renderSize)
        } } }
        return out + hosts.map { euclideousPhoneFit(safe: $0).renderSize }
    }()

    /// §7.2: HARMONY's three parts are whole at every size, nothing overlaps or scrolls, and every control is Fourfold's size or a finger's.
    func testHarmonyIsWholeInItsThreeParts() {
        typealias H = EuclideousHarmonyMetrics
        let fourfold = euclideousHarmonyLayout(block: CGSize(width: 769.33, height: 610))   // HARMONY at Fourfold's landscape reference
        var said = Set<String>()
        for size in Self.pages {
            let page = euclideousPhoneLayout(size: size).page, P = euclideousPhoneHarmonyLayout(page: page.size), L = P.sections, area = CGRect(origin: .zero, size: L.content.size), name = "\(f(size.width)) × \(f(size.height))"
            XCTAssertEqual(L.content, CGRect(x: 6, y: 6, width: page.width - 12, height: page.height - 12)); XCTAssertEqual(L.block, page.size)
            // the segmented control and the close button share the top row
            XCTAssertTrue(inside(P.tabs, area)); XCTAssertEqual(P.tabs.height, 40); XCTAssertEqual(L.closeTarget.size, CGSize(width: 44, height: 44)); XCTAssertEqual(L.closeTarget.maxX, area.maxX); XCTAssertEqual(L.closeTarget.midY, P.tabs.midY)
            XCTAssertEqual(L.closeTarget.minX - P.tabs.maxX, 4, accuracy: eps); XCTAssertGreaterThanOrEqual(L.closeTarget.minY, -L.content.minY, "\(name): inside the page")
            // KEY: name, roots, scales, room for the PICK editor, PICK, MIDI IN; top to bottom with nothing touching
            let key = [P.tabs, L.titleRow] + P.rootRows + L.scaleRows + [L.pickPopover, L.pickStrip, L.midiStrip]
            for r in key { XCTAssertTrue(inside(r, area), "\(name): \(r)") }
            for (a, b) in zip(key, key.dropFirst()) { XCTAssertGreaterThanOrEqual(b.minY - a.maxY, 3, "\(name): \(a) then \(b)") }
            XCTAssertEqual(L.midiStrip.maxY, area.maxY, accuracy: eps, "the band ends the page, as Fourfold's does")
            XCTAssertEqual(P.rootRows.count, 2); XCTAssertEqual(6 * L.rootKeyW + 5 * H.rootKeyGap, area.width, accuracy: eps); XCTAssertGreaterThanOrEqual(L.rootKeyW, 44); XCTAssertEqual(P.rootRows[0].height, H.rootH)
            XCTAssertEqual(L.scaleRows.count, 3); XCTAssertGreaterThanOrEqual(3 * L.scalePerRow, ScaleType.allCases.count); XCTAssertEqual(CGFloat(L.scalePerRow) * L.scaleChipW + CGFloat(L.scalePerRow - 1) * H.scaleChipGap, area.width, accuracy: eps)
            XCTAssertGreaterThanOrEqual(L.scaleChipW, fourfold.scaleChipW); XCTAssertEqual(L.scaleRows[0].height, fourfold.scaleRows[0].height)
            // CHORDS: heading, then the column to the bottom; one frame for both grids
            XCTAssertEqual(L.column0, L.column1); XCTAssertTrue(inside(L.chordsHeading, area)); XCTAssertTrue(inside(L.column0, area)); XCTAssertGreaterThanOrEqual(L.chordsHeading.minY, P.tabs.maxY + 8); XCTAssertEqual(L.column0.maxY, area.maxY, accuracy: eps)
            XCTAssertEqual(L.gridY + L.gridH, L.column0.height, accuracy: eps); XCTAssertEqual(L.columnLeft(steps: 16, 15) + L.cellW(steps: 16), L.columnW, accuracy: eps)
            for r in EuclideousHarmonyRows.allCases { XCTAssertGreaterThanOrEqual(L.rowH(r), fourfold.rowH(r), "\(name): \(r)") }
            XCTAssertGreaterThanOrEqual(L.cellW(steps: 16) * L.rowH(.chords), fourfold.cellW(steps: 16) * fourfold.rowH(.chords)); XCTAssertGreaterThanOrEqual(L.cellW(steps: 16), 16.5)
            // the timing popover: inside the page, its rows no wider than it is
            let pop = L.pillPopover(set: 1), R = euclideousHarmonyPopoverRows(innerW: pop.width - 2 * H.popoverPad)
            XCTAssertTrue(inside(pop, area)); XCTAssertLessThanOrEqual(max(R.advanceTimeW, R.restartW), R.innerW + eps, name)
            let square = euclideousPhoneHarmonyRestartSquareW(innerW: R.innerW), gap = R.innerW - (R.restartW - 4 * (R.squareW - square))
            XCTAssertGreaterThanOrEqual(square, 14); XCTAssertGreaterThanOrEqual(gap, (size.width < 375 ? 2 : 5) - eps, "\(name): EVERY and the switch don't touch")
            if [372, 375, 390, 402, 440].contains(size.width), said.insert("\(f(size.width)) \(euclideousPhoneVariant(height: size.height))").inserted {
                print("PHONE harmony \(name): page \(f(page.width)) × \(f(page.height)) · KEY: root key \(f(L.rootKeyW)) × \(f(H.rootH)), scale chip \(f(L.scaleChipW)) × \(f(H.scaleH)), PICK key \(f((L.pickPopover.width - 20 - H.pickStepperW - 8 - 33) / 12)) × \(f(H.pickKeyH)) · CHORDS: cell \(f(L.cellW(steps: 8))) at 8 steps, \(f(L.cellW(steps: 16))) at 16, × \(f(L.rowH(.chords))) (COLOUR \(f(L.rowH(.colour)))) · popover: rate chip \(f(R.rateChipW)), lane square \(f(R.squareW)), in RESTART \(f(square))")
            }
        }
        for size in [CGSize(width: 402, height: 728), CGSize(width: 375, height: 614)] {   // §7.2: every frame, for the findings
            let P = euclideousPhoneHarmonyLayout(page: euclideousPhoneLayout(size: size).page.size), L = P.sections, pop = L.pillPopover(set: 0), pick = L.pickPopover
            func r(_ x: CGRect) -> String { "\(f(x.minX)), \(f(x.minY)) · \(f(x.width)) × \(f(x.height))" }
            print("PHONE harmony frames \(f(size.width)) × \(f(size.height)) | control \(r(P.tabs)) | close \(r(L.closeTarget)) | name \(r(L.titleRow)) | roots \(P.rootRows.map(r).joined(separator: " and ")) | scales \(L.scaleRows.map(r).joined(separator: " and ")) | PICK \(r(L.pickStrip)) | MIDI IN \(r(L.midiStrip)) | editor \(r(pick)) | heading \(r(L.chordsHeading)) | column \(r(L.column0)) | grid from \(f(L.gridY)), \(f(L.gridH)) tall | popover \(r(pop))")
        }
        print("PHONE harmony, Fourfold's: root key \(f(fourfold.rootKeyW)) × 52, scale chip \(f(fourfold.scaleChipW)) × 30, cell \(f(fourfold.cellW(steps: 8))) / \(f(fourfold.cellW(steps: 16))) × \(f(fourfold.rowH(.chords)))")
        XCTAssertEqual(EuclideousPhoneHarmonyTab.allCases.map(\.label), ["KEY", "CHORDS 1", "CHORDS 2"]); XCTAssertEqual(EuclideousPhoneHarmonyTab.allCases.map(\.grid), [nil, 0, 1])
        // §7.2 "if they don't fit": in one column they never could
        let L = euclideousPhoneHarmonyLayout(page: CGSize(width: 428, height: 838)).sections, one = L.scaleRows[2].maxY + 22 + 24 + 8 + 2 * (50 + fourfold.gridH) + 16 + 2 * H.bandH + 8
        XCTAssertGreaterThan(one, 838)
        print("PHONE harmony in one column would need \(f(one))")
    }

    /// §7.4: LOAD has the page's frame; a keyboard takes from its foot alone, so the name field at its top stays where it is and in sight.
    func testLoadEndsAboveAKeyboard() {
        for w in Self.widths { for h in Self.heights { for app in [true, false] {
            let i = Self.insets(h), above = i.top + (app ? M.pad + M.transportH : 0), foot = i.bottom, open = CGSize(width: w, height: h - above - foot)
            let fit = euclideousPhoneFit(safe: open), page = euclideousPhoneLayout(size: fit.renderSize).page
            let still = euclideousPhoneLoad(safe: open, bottomInset: foot, pageInset: foot)
            XCTAssertEqual(still.size.width, page.width, accuracy: eps); XCTAssertEqual(still.size.height, page.height, accuracy: eps); XCTAssertEqual(still.scale, fit.scale)
            XCTAssertEqual(still.origin.x, fit.origin.x + page.minX * fit.scale, accuracy: eps); XCTAssertEqual(still.origin.y, page.minY * fit.scale, accuracy: eps)
            for keyboard in [CGFloat(216), 260, 291, 336, 346] {   // from the screen's bottom edge, with and without the suggestions row
                let up = euclideousPhoneLoad(safe: CGSize(width: w, height: h - above - keyboard), bottomInset: keyboard, pageInset: foot), name = "\(f(w)) × \(f(h)), keyboard \(f(keyboard))"
                XCTAssertEqual(up.origin, still.origin, name); XCTAssertEqual(up.scale, still.scale, name); XCTAssertEqual(up.size.width, still.size.width, name)
                XCTAssertEqual(above + up.origin.y + up.size.height * up.scale, h - keyboard - 6 * up.scale, accuracy: 0.01, "\(name): 6 above the keyboard")
                XCTAssertGreaterThanOrEqual(up.size.height, 190, "\(name): the title, the name and some of the list")
            }
        } } }
        let p = euclideousPhoneLoad(safe: CGSize(width: 390, height: 40), bottomInset: 0, pageInset: 0); XCTAssertGreaterThan(p.size.height, 0, "a sliver of a window is still a size")
    }
}
