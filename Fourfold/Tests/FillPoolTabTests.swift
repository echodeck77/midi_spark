//  FillPoolTabTests.swift — FILL POOL ferry (Paul 2026-12-12, `Docs/ferry-fill-pool.md`) §3, §4, §6: the pure layer of a DRUM lane's FILL
//  row 3 / row 4 and of the POOL pop-up (FillPoolUI.swift, `euclideousFillTabV2Layout(drum:)`). §7 tests 9, 10, 12 and 13 (frames, looks, the
//  pop-up's frames and its selector's rules). The views only paint what these return; taps, feel and legibility are device checks.

import XCTest

final class FillPoolTabTests: XCTestCase {
    /// FILL POOL FOLLOWS THE KIT (2026-12-12): the default kit (lane 1, no template) these tests read the pool against, and the
    /// ferry\'s canvas pool, set BY HAND on the test lanes so the fill mechanics below keep their 50 48 45 41.
    private let K = euclideousDrumPoolDefault(lane: 0)
    private static let canvasPool: [UInt8] = [50, 48, 45, 41]

    private typealias M = EuclideousFillPoolMetrics
    /// Every layout a lane card is drawn in: both references, the larger iPads, and Compact (name, content width, content height).
    private var areas: [(String, CGFloat, CGFloat)] { DrumKitTabCardTests.cardAreas() }
    private func drumLines(_ n: Int = 4) -> [EuclidLine] { (0..<n).map { _ in var l = EuclidLine(); l.laneMode = .drum; l.ensureKitWalk(); l.fillPool = Self.canvasPool; return l } }
    private func inside(_ r: CGRect, _ box: CGSize, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertGreaterThanOrEqual(r.minX, -1e-9, what, file: file, line: line); XCTAssertGreaterThanOrEqual(r.minY, -1e-9, what, file: file, line: line)
        XCTAssertLessThanOrEqual(r.maxX, box.width + 1e-9, what, file: file, line: line); XCTAssertLessThanOrEqual(r.maxY, box.height + 1e-9, what, file: file, line: line)
        XCTAssertGreaterThan(r.width, 0, what, file: file, line: line); XCTAssertGreaterThan(r.height, 0, what, file: file, line: line)
    }

    // §7 test 9 — row 3 is the POOL tile (a POOL button and four slot tiles) and the LAND tile; row 4's BREAK fills column 4; no DRUMS, 3RD or
    // row-4 LAND remains; every frame inside the card at both references and every device layout.
    func testRow3AndRow4Frames() {
        XCTAssertGreaterThanOrEqual(areas.count, 10)
        for (name, w, h) in areas {
            let box = CGSize(width: w, height: h)
            let L = euclideousFillTabV2Layout(box: box, loop: 8, drum: true), V = euclideousFillTabV2Layout(box: box, loop: 8)
            // row 3: two tiles 4.5 apart — POOL (the row's width less LAND and the gap) and LAND (60.5)
            XCTAssertEqual(L.poolLand.width, 60.5, accuracy: 1e-9, name); XCTAssertEqual(L.poolLand.maxX, w, accuracy: 1e-9, name)
            XCTAssertEqual(L.pool.minX, 0, accuracy: 1e-9, name); XCTAssertEqual(L.pool.width, w - 60.5 - 4.5, accuracy: 1e-9, name)
            XCTAssertEqual(L.poolLand.minX - L.pool.maxX, 4.5, accuracy: 1e-9, name)
            XCTAssertEqual(L.pool.minY, V.notes.minY, accuracy: 1e-9, "\(name): row 3 is where V2's row 3 is"); XCTAssertEqual(L.pool.height, V.notes.height, accuracy: 1e-9)
            XCTAssertEqual(L.poolLand.minY, L.pool.minY, accuracy: 1e-9); XCTAssertEqual(L.poolLand.height, L.pool.height, accuracy: 1e-9)
            // no DRUMS, no 3RD, no row-4 LAND
            XCTAssertEqual(L.notes, .zero, name); XCTAssertEqual(L.ranks, .zero, name); XCTAssertEqual(L.land, .zero, name)
            // row 4: SWELL · ROLL · CHANCE as built; BREAK the whole of column 4
            XCTAssertEqual(L.swell, V.swell); XCTAssertEqual(L.roll, V.roll); XCTAssertEqual(L.chance, V.chance)
            XCTAssertEqual(L.brk.minX, V.brk.minX, accuracy: 1e-9); XCTAssertEqual(L.brk.width, L.colW, accuracy: 1e-9, "\(name): BREAK takes column 4")
            XCTAssertEqual(L.brk.maxX, w, accuracy: 1e-9); XCTAssertEqual(L.brk.maxX, V.land.maxX, accuracy: 1e-9)
            // rows 1–2, the FILL tile, the bar cells and LOOP are unchanged (§3.6)
            XCTAssertEqual(L.speed, V.speed); XCTAssertEqual(L.length, V.length); XCTAssertEqual(L.rush, V.rush); XCTAssertEqual(L.order, V.order); XCTAssertEqual(L.hits, V.hits)
            XCTAssertEqual(L.fillTile, V.fillTile); XCTAssertEqual(L.cells, V.cells); XCTAssertEqual(L.loopTile, V.loopTile)
            XCTAssertFalse(L.shrunkRows, "\(name): nothing shrinks"); XCTAssertFalse(L.shrunkRoll)
            for f in [L.pool, L.poolLand, L.swell, L.roll, L.chance, L.brk, L.order, L.hits] { inside(f, box, "\(name): \(f)") }
            // inside the POOL tile: inset 4, gap 3, the full inner height — the button 48, then four equal slot tiles
            let t = euclideousFillPoolTileFrames(tileSize: L.pool.size)
            XCTAssertEqual(t.button, CGRect(x: 4, y: 4, width: 48, height: L.pool.height - 8), name)
            XCTAssertEqual(t.slots.count, 4)
            XCTAssertEqual(t.slots[0].minX - t.button.maxX, 3, accuracy: 1e-9); XCTAssertEqual(t.slots[3].maxX, L.pool.width - 4, accuracy: 1e-9, name)
            for i in 0..<4 {
                XCTAssertEqual(t.slots[i].width, t.slots[0].width, accuracy: 1e-9); XCTAssertEqual(t.slots[i].height, L.pool.height - 8, accuracy: 1e-9); XCTAssertEqual(t.slots[i].minY, 4)
                if i > 0 { XCTAssertEqual(t.slots[i].minX - t.slots[i - 1].maxX, 3, accuracy: 1e-9) }
                inside(t.slots[i], L.pool.size, "\(name): slot \(i + 1)")
                XCTAssertGreaterThanOrEqual(t.slots[i].width, 50, "\(name): a slot fits its number and name")
            }
            XCTAssertEqual(euclideousFillPoolLandFrame(tileSize: L.poolLand.size), CGRect(x: 4, y: 4, width: 52.5, height: L.poolLand.height - 8), name)
            // §10.2's table (the ferry's report asks for every frame at every layout): one line per layout in the test log
            let pop = euclideousFillPoolPopupLayout(size: box)
            print(String(format: "FILLPOOL-FRAMES | %@ | %.2f × %.2f | POOL x 0 y %.1f, %.2f × %.0f | slot %.2f × %.0f | LAND x %.2f, %.1f × %.0f | BREAK x %.2f y %.1f, %.2f × %.0f | pop-up %.2f × %.2f (content %.0f) | value box %.2f × %.0f |",
                         name, w, h, L.pool.minY, L.pool.width, L.pool.height, t.slots[0].width, t.slots[0].height, L.poolLand.minX, L.poolLand.width, L.poolLand.height,
                         L.brk.minX, L.brk.minY, L.brk.width, L.brk.height, w, h, pop.contentH, pop.rows[0].value.width, pop.rows[0].value.height))
        }
        // the canvas's numbers: POOL 294.5 and LAND 60.5 on a 359.5 row
        let C = euclideousFillTabV2Layout(box: CGSize(width: 359.5, height: 231), loop: 8, drum: true)
        XCTAssertEqual(C.pool.width, 294.5, accuracy: 1e-9); XCTAssertEqual(C.poolLand.width, 60.5, accuracy: 1e-9); XCTAssertEqual(C.pool.height, 36, accuracy: 1e-9)
        // a MELODIC lane's layout is FILL TAB V2's, exactly
        let Mel = euclideousFillTabV2Layout(box: CGSize(width: 360, height: 231), loop: 8)
        XCTAssertEqual(Mel.pool, .zero); XCTAssertEqual(Mel.poolLand, .zero); XCTAssertEqual(Mel.notes.width, Mel.twoColW); XCTAssertEqual(Mel.land.width, (Mel.colW - 2.5) / 2, accuracy: 1e-9)
    }

    // §10.2 — the frames reported for both references (landscape 360.67 × 233, portrait 367 × 233.67).
    func testReferenceFrames() {
        let land = areas[0], port = areas[1]
        XCTAssertEqual(land.1, 360.6667, accuracy: 1e-3); XCTAssertEqual(land.2, 233, accuracy: 1e-6); XCTAssertEqual(port.1, 367, accuracy: 1e-6); XCTAssertEqual(port.2, 233.6667, accuracy: 1e-3)
        let L = euclideousFillTabV2Layout(box: CGSize(width: land.1, height: land.2), loop: 8, drum: true)
        XCTAssertEqual(L.pool.minY, 154.5, accuracy: 1e-9); XCTAssertEqual(L.pool.height, 36, accuracy: 1e-9); XCTAssertEqual(L.pool.width, 295.6667, accuracy: 1e-3)
        XCTAssertEqual(L.poolLand.minX, 300.1667, accuracy: 1e-3); XCTAssertEqual(L.brk.minY, 195, accuracy: 1e-9); XCTAssertEqual(L.brk.minX, 273.875, accuracy: 1e-3); XCTAssertEqual(L.brk.width, 86.7917, accuracy: 1e-3)
        XCTAssertEqual(euclideousFillPoolTileFrames(tileSize: L.pool.size).slots[0].width, 56.9167, accuracy: 1e-3)
        let P = euclideousFillTabV2Layout(box: CGSize(width: port.1, height: port.2), loop: 8, drum: true)
        XCTAssertEqual(P.pool.width, 302, accuracy: 1e-6); XCTAssertEqual(P.brk.width, 88.375, accuracy: 1e-6); XCTAssertEqual(euclideousFillPoolTileFrames(tileSize: P.pool.size).slots[0].width, 58.5, accuracy: 1e-6)
    }

    // §7 test 10 — looks: lit, unlit and off-template slot tiles (§3.3); LAND (§3.4); the lane colour only where §3.7 lists; ORDER never dims.
    func testLooks() {
        XCTAssertEqual(euclideousFillPoolSlotLook(lit: true, offTemplate: false), .init(fill: .lane(0.2), border: .lane(1), borderW: 1, number: 0xF2F4F7, name: 0xC9CDD5))
        XCTAssertEqual(euclideousFillPoolSlotLook(lit: false, offTemplate: false), .init(fill: .hex(0x22242A), number: 0x8A909A, name: 0x6B707A))
        // off-template: the KIT tab's inks and the dashed line, over either ground
        XCTAssertEqual(euclideousFillPoolSlotLook(lit: true, offTemplate: true), .init(fill: .lane(0.2), border: .lane(1), borderW: 1, number: 0x6E7480, name: 0x55565C, dashed: true))
        XCTAssertEqual(euclideousFillPoolSlotLook(lit: false, offTemplate: true), .init(fill: .hex(0x22242A), number: 0x6E7480, name: 0x55565C, dashed: true))
        // LAND: on = the selected look with label #C9CDD5, note #F2F4F7; off = #22242A, #6B707A, #8A909A
        XCTAssertEqual(euclideousFillPoolLandLook(on: true, offTemplate: false), .init(fill: .lane(0.2), border: .lane(1), borderW: 1, number: 0xF2F4F7, name: 0xC9CDD5))
        XCTAssertEqual(euclideousFillPoolLandLook(on: false, offTemplate: false), .init(fill: .hex(0x22242A), number: 0x8A909A, name: 0x6B707A))
        XCTAssertEqual(euclideousFillPoolLandLook(on: true, offTemplate: true).number, 0x6E7480); XCTAssertTrue(euclideousFillPoolLandLook(on: false, offTemplate: true).dashed)
        // the pop-up's label toggles take the same lit / unlit looks, never the off-template one
        XCTAssertEqual(euclideousFillPoolLabelLook(on: true), euclideousFillPoolSlotLook(lit: true, offTemplate: false)); XCTAssertEqual(euclideousFillPoolLabelLook(on: false), euclideousFillPoolSlotLook(lit: false, offTemplate: false))
        XCTAssertEqual(euclideousFillPoolValueLook(offTemplate: false), .init(fill: .hex(0x22242A), number: 0xF2F4F7, name: 0x8A909A))
        XCTAssertEqual(euclideousFillPoolValueLook(offTemplate: true), .init(fill: .hex(0x22242A), number: 0x6E7480, name: 0x55565C, dashed: true))
        // §3.7: the lane colour only on a lit slot and on LAND on
        func isLane(_ i: EuclideousKitInk?) -> Bool { if case .lane = i { return true }; return false }
        for off in [false, true] {
            XCTAssertTrue(isLane(euclideousFillPoolSlotLook(lit: true, offTemplate: off).fill)); XCTAssertFalse(isLane(euclideousFillPoolSlotLook(lit: false, offTemplate: off).fill))
            XCTAssertNil(euclideousFillPoolSlotLook(lit: false, offTemplate: off).border)
            XCTAssertTrue(isLane(euclideousFillPoolLandLook(on: true, offTemplate: off).fill)); XCTAssertFalse(isLane(euclideousFillPoolLandLook(on: false, offTemplate: off).fill))
            XCTAssertFalse(isLane(euclideousFillPoolValueLook(offTemplate: off).fill))
        }
        XCTAssertEqual(EuclideousFillPoolLook.buttonFill, 0x33363D); XCTAssertEqual(EuclideousFillPoolLook.buttonInk, 0xF2F4F7); XCTAssertEqual(EuclideousFillPoolLook.buttonChevron, 0xAAB0BA)
        XCTAssertEqual(M.buttonW, 48); XCTAssertEqual(M.buttonFont, 6.5); XCTAssertEqual(M.numberFont, 9.5); XCTAssertEqual(M.nameFont, 6); XCTAssertEqual(M.landLabelFont, 5); XCTAssertEqual(M.landNoteFont, 8.5)
        // a fresh DRUM lane: four lit tiles; LAND off
        let l = drumLines()[0]
        XCTAssertEqual((0..<4).map { euclideousFillPoolRowOn(l, row: $0) }, [true, true, true, true]); XCTAssertFalse(euclideousFillPoolRowOn(l, row: euclideousFillPoolLandRow))
        // ORDER: RUN keeps the neutral look; the five orders in tab order. (It never dims: the page passes `inert: false` — the helper that
        // dimmed it under two lit drums is kept, unmounted.)
        XCTAssertTrue(euclideousFillDrumOrderIsNeutral(0)); XCTAssertEqual(euclideousFillDrumOrderTexts, ["RUN", "ALT", "GAPS", "SHUF", "STUT"])
    }

    // §7 test 12 — the pop-up: opens from POOL, closes on close, an outside tap and POOL; five rows; template names follow the lane's effective
    // templates (following and LANE n included); it fits its frame at every reference and layout.
    func testPopupFramesAndNames() {
        XCTAssertEqual(M.popNaturalH, 226); XCTAssertEqual(M.popRadius, 7); XCTAssertEqual(M.popBorder, 0.5)
        XCTAssertEqual(EuclideousFillPoolLook.popFill, 0x2B2E35); XCTAssertEqual(EuclideousFillPoolLook.popBorder, 0x3A3D44)
        for (name, w, h) in areas {
            let size = CGSize(width: w, height: h)   // the pop-up takes the card's body — the frame the RANKS pop-up uses
            let L = euclideousFillPoolPopupLayout(size: size)
            XCTAssertEqual(L.scale, 1, "\(name): the natural 226 fits (\(h))"); XCTAssertEqual(L.contentH, 226, accuracy: 1e-9); XCTAssertLessThanOrEqual(L.contentH, h + 1e-9, name)
            // §4.2 inset 8; the header 20 tall — the title leading, the close button (24 × 20) trailing
            XCTAssertEqual(L.title.minX, 8); XCTAssertEqual(L.title.minY, 8); XCTAssertEqual(L.title.height, 20)
            XCTAssertEqual(L.close, CGRect(x: w - 8 - 24, y: 8, width: 24, height: 20), name)
            XCTAssertEqual(L.rows.count, 5, "1, 2, 3, 4, LAND")
            for (i, r) in L.rows.enumerated() {
                XCTAssertEqual(r.frame, CGRect(x: 8, y: 33 + CGFloat(i) * 38, width: w - 16, height: 33), "\(name): row \(i) — 33 tall, 5 apart")
                // §4.3 left to right, 5 apart: label 38 · source 84 (the switch = the row's height less 9, the name 2 under it) · the selector
                XCTAssertEqual(r.label, CGRect(x: 8, y: r.frame.minY, width: 38, height: 33))
                XCTAssertEqual(r.source, CGRect(x: 51, y: r.frame.minY, width: 84, height: 24)); XCTAssertEqual(r.sourceName, CGRect(x: 51, y: r.frame.minY + 26, width: 84, height: 7))
                XCTAssertEqual(r.down, CGRect(x: 140, y: r.frame.minY, width: 32, height: 33)); XCTAssertEqual(r.up.width, 32); XCTAssertEqual(r.up.maxX, w - 8, accuracy: 1e-9)
                XCTAssertEqual(r.value.minX - r.down.maxX, 2, accuracy: 1e-9); XCTAssertEqual(r.up.minX - r.value.maxX, 2, accuracy: 1e-9); XCTAssertEqual(r.value.height, 33)
                XCTAssertGreaterThanOrEqual(r.value.width, 140, "\(name): the value box holds a 14 pt number and its name")
                for f in [r.frame, r.label, r.source, r.sourceName, r.down, r.value, r.up] { inside(f, size, "\(name): row \(i) \(f)") }
            }
            inside(L.title, size, name); inside(L.close, size, name)
        }
        // a body shorter than 226 scales every vertical size by one factor and still fits
        let S = euclideousFillPoolPopupLayout(size: CGSize(width: 360, height: 200))
        XCTAssertEqual(S.scale, 200.0 / 226, accuracy: 1e-9); XCTAssertEqual(S.contentH, 200, accuracy: 1e-6); XCTAssertEqual(S.rows[4].frame.maxY, 200 - 8 * S.scale, accuracy: 1e-6)
        // open / close: POOL opens the lane's pop-up; POOL again closes it; the close button and an outside tap set nil (the page's `fillPoolClose`)
        XCTAssertEqual(euclideousFillPoolPopupToggled(open: nil, lane: 2), 2); XCTAssertNil(euclideousFillPoolPopupToggled(open: 2, lane: 2)); XCTAssertEqual(euclideousFillPoolPopupToggled(open: 1, lane: 2), 2)
        XCTAssertEqual((0...4).map { euclideousFillPoolRowTitle(row: $0) }, ["1", "2", "3", "4", "LAND"])
        // the template name under each switch follows the lane's EFFECTIVE template for the chosen side — own, following the leader, or LANE n
        var L = drumLines()
        XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 0, source: .kit), "ALL NOTES"); XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 0, source: .drum), "ALL NOTES")
        L = euclideousDrumChooseTemplate(L, lane: 0, id: "tr909"); L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "gm")
        XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 0, source: .drum), "TR-909"); XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 0, source: .kit), "GENERAL MIDI")
        XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 3, source: .drum), "TR-909", "an untouched lane follows the leader"); XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 3, source: .kit), "GENERAL MIDI")
        L = euclideousDrumChooseTemplate(L, lane: 1, id: "volca-beats"); L = euclideousDrumChooseTemplateLink(L, lane: 2, to: 1)
        XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 2, source: .drum), "VOLCA BEATS", "LANE 2's template through the link")
        L = euclideousDrumChooseKitLink(L, lane: 2, to: 0)
        XCTAssertEqual(euclideousFillSourceTemplateName(L, lane: 2, source: .kit), "GENERAL MIDI", "LANE 1's kit template through the kit link")
        for lane in 0..<4 { for s in EuclideousFillSource.allCases { XCTAssertFalse(["CUSTOM", "GM", "LANE 1", "LANE 2"].contains(euclideousFillSourceTemplateName(L, lane: lane, source: s)), "never CUSTOM, never GM — the template's own name") } }
    }

    // §7 test 13 — the selector: steps, the hold-repeat's running note, the drag (one template note per 16 pt), the audition's velocity and the
    // double-tap's default, each a single write (⇒ one undo step through `editStep`).
    func testSelectorRules() {
        var L = drumLines()
        L = euclideousDrumChooseKitTemplate(L, lane: 0, id: "volca-beats")   // 36 38 39 42 43 46 49 50 67 75
        // a chevron tap: one template note, clamped, no wrap
        XCTAssertEqual(euclideousFillPoolStepNote(L, lane: 0, row: 0, from: 50, up: true), 67); XCTAssertEqual(euclideousFillPoolStepNote(L, lane: 0, row: 0, from: 50, up: false), 49)
        XCTAssertEqual(euclideousFillPoolStepNote(L, lane: 0, row: 0, from: 75, up: true), 75); XCTAssertEqual(euclideousFillPoolStepNote(L, lane: 0, row: 0, from: 36, up: false), 36)
        // a hold repeats from its own running note: 50 → 67 → 75 → 75 (the page stops writing once a step changes nothing)
        var n = 50, writes = 0
        for _ in 0..<6 { let nx = euclideousFillPoolStepNote(L, lane: 0, row: 0, from: n, up: true); if nx != n { writes += 1 }; n = nx }
        XCTAssertEqual(n, 75); XCTAssertEqual(writes, 2)
        // the drag: 16 pt per template note, measured from the touch-down note
        XCTAssertEqual((0...4).map { euclideousFillPoolScrubNote(L, lane: 0, row: 0, startNote: 50, startY: 200, y: 200 + CGFloat($0) * 16) }, [50, 49, 46, 43, 42])
        // the write is the row's note alone (one field ⇒ one undo step); the double-tap's target is the row's default, shown off-template if the template lacks it
        for row in 0...4 {
            var l = L[0]; euclideousFillPoolSetNote(&l, row: row, note: 75, kit: K)
            XCTAssertEqual(euclideousFillPoolRowNote(l, row: row, kit: K), 75)
            var back = l; euclideousFillPoolSetNote(&back, row: row, note: euclideousFillPoolRowDefault(row: row, kit: K), kit: K)
            var want = [50, 48, 45, 41, 49]; want[row] = euclideousFillPoolRowDefault(row: row, kit: K)
            XCTAssertEqual((0...4).map { euclideousFillPoolRowNote(back, row: $0, kit: K) }, want, "row \(row): double-tap ⇒ its default (a slot: what the kit gives it)")
            XCTAssertEqual(back.fillPoolSourceResolved, l.fillPoolSourceResolved); XCTAssertEqual(back.fillPoolLitResolved, l.fillPoolLitResolved)
        }
        XCTAssertEqual((0...4).map { euclideousFillPoolRowOffTemplate(L, lane: 0, row: $0) }, [false, true, true, true, false], "48, 45 and 41 aren't VOLCA BEATS notes: they show as off-template, never remapped")
        // the stopped audition: the row's side's MAX, no kit trim
        var a = L[0]; a.drumVelAccent = 111; a.kitVelAccent = 88; a.kitTrim = [30, 30, 30, 30, 30, 30, 30, 30]
        XCTAssertEqual(euclideousFillSourceAccent(a, source: .drum), 111); XCTAssertEqual(euclideousFillSourceAccent(a, source: .kit), 88)
    }

    // §7 test 15 (frames) — the bar cells' six rows of equal height: LAND · slot 1 · 2 · 3 · 4 · DRUM; a note centred in its row, 0.4 of the row's height (2 pt at least).
    func testBarCellRows() {
        XCTAssertEqual(EuclideousFillDrumRow.count, 6); XCTAssertEqual(EuclideousFillDrumRow.land, 0); XCTAssertEqual((0..<4).map { EuclideousFillDrumRow.slot($0) }, [1, 2, 3, 4]); XCTAssertEqual(EuclideousFillDrumRow.drum, 5)
        for (name, w, h) in areas {
            for loop in [4, 8, 16] {
                let L = euclideousFillTabV2Layout(box: CGSize(width: w, height: h), loop: loop, drum: true)
                let area = euclideousFillTwoCellNotesArea(cellSize: L.cells[0].size)   // FILL TWO §3.9: the half-height cell's notes area
                let band = area.height / 6, nh = euclideousFillDrumCellNoteHeight(band: band)
                XCTAssertEqual(nh, max(1.25, band * 0.4), accuracy: 1e-9); XCTAssertGreaterThanOrEqual(nh, 1.25)
                for other in [L.cells2[0]] { XCTAssertEqual(other.size, L.cells[0].size, "\(name): both rows' cells are one size") }
                for row in 0..<6 {
                    let y = euclideousFillDrumCellNoteY(area: area, row: row)
                    XCTAssertEqual(y + nh / 2, area.minY + (CGFloat(row) + 0.5) * band, accuracy: 1e-9, "\(name) loop \(loop): centred in row \(row)")
                    XCTAssertGreaterThanOrEqual(y, area.minY - 1e-9); XCTAssertLessThanOrEqual(y + nh, area.maxY + 1e-9)
                }
            }
        }
        XCTAssertEqual(euclideousFillDrumCellNoteHeight(band: 3), 1.25, "the 1.25 pt floor (FILL TWO §3.9; was 2)"); XCTAssertEqual(euclideousFillDrumCellNoteHeight(band: 10), 4)
        // at the reference (FILL TWO): a 29-tall cell has a 24-tall notes area, so six rows of 4 and notes 1.6 tall
        let ref = euclideousFillTwoCellNotesArea(cellSize: CGSize(width: 30, height: 29))
        XCTAssertEqual(ref.height, 24, accuracy: 1e-9); XCTAssertEqual(ref.height / 6, 4, accuracy: 1e-9); XCTAssertEqual(euclideousFillDrumCellNoteHeight(band: ref.height / 6), 1.6, accuracy: 1e-9)
    }

    // §6 — VoiceOver's strings.
    func testVoiceOver() {
        XCTAssertEqual(euclideousFillPoolButtonSpoken, "Fill pool"); XCTAssertEqual(euclideousFillPoolCloseSpoken, "Close")
        let s = euclideousFillPoolToggleSpoken(row: 0, note: 50, on: true, offTemplate: false)
        XCTAssertEqual(s.label, "Fill drum 1, 50, D 3"); XCTAssertEqual(s.value, "on")
        let o = euclideousFillPoolToggleSpoken(row: 3, note: 41, on: false, offTemplate: true)
        XCTAssertEqual(o.label, "Fill drum 4, 41, F 2, off template"); XCTAssertEqual(o.value, "off")
        let l = euclideousFillPoolToggleSpoken(row: euclideousFillPoolLandRow, note: 49, on: true, offTemplate: false)
        XCTAssertEqual(l.label, "Fill land, 49, C sharp 3"); XCTAssertEqual(l.value, "on")
        XCTAssertEqual(euclideousFillPoolSourceGroupSpoken(row: 0), "Fill drum 1 source"); XCTAssertEqual(euclideousFillPoolSourceGroupSpoken(row: 4), "Fill land source")
        XCTAssertEqual(euclideousFillPoolSourceSpoken(.drum), "Drum"); XCTAssertEqual(euclideousFillPoolSourceSpoken(.kit), "Kit")
        XCTAssertEqual(euclideousFillPoolNoteSpoken(row: 0, note: 50).label, "Fill drum 1 note"); XCTAssertEqual(euclideousFillPoolNoteSpoken(row: 0, note: 50).value, "50, D 3")
        XCTAssertEqual(euclideousFillPoolNoteSpoken(row: 4, note: 49).label, "Fill land note")
        XCTAssertEqual(euclideousFillPoolChevronSpoken(row: 0, up: false), "Fill drum 1 down"); XCTAssertEqual(euclideousFillPoolChevronSpoken(row: 0, up: true), "Fill drum 1 up")
        XCTAssertEqual(euclideousFillPoolChevronSpoken(row: 4, up: true), "Fill land up")
    }
}
