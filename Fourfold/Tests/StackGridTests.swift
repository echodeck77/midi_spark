//  StackGridTests.swift — STACK GRID ferry (2026-11-08): the riff panel's STACK tab. The pure side: the rows and their order, which stored position each cell stands for, that a STACK toggle writes EXACTLY what the NOTES tab's key writes (and a NOTES
//  toggle shows on the cell — there is one store), the note each cell names, the frames, the axis chips and the tab strip's new label.

import XCTest

final class StackGridTests: XCTestCase {

    private func pool(_ notes: [UInt8]) -> EuclideousLanePoolNotes {
        var p = EuclideousLanePoolNotes()
        let s = notes.sorted()
        p.count = s.count; p.notes = s
        p.top = s.last ?? 0; p.top2 = s.count >= 2 ? s[s.count - 2] : 0
        return p
    }
    /// A lane with NOTHING selected (a bare `EuclidLine` derives its lit notes from the legacy fields, which light every rank).
    private func line() -> EuclidLine { var l = EuclidLine(noteSel: .all); l.notesOn = false; l.setLitOrder(EuclideousLitOrder()); return l }

    // MARK: the rows

    func testTheRowsAreEightDownToOne() {   // TOP / TOP−1 / TOP−2 removed 2026-11-09 (Paul) — the stack shows only ranks
        XCTAssertEqual(euclideousStackGridRows.map { $0.label }, ["8", "7", "6", "5", "4", "3", "2", "1"])
        XCTAssertEqual(euclideousStackGridRows.count, 8)
        XCTAssertEqual(euclideousStackGridRows.map { $0.spoken }.first, "rank 8"); XCTAssertEqual(euclideousStackGridRows.last?.spoken, "rank 1")
    }

    // MARK: the position a cell stands for

    func testARankRowIsItsRankAndTopIsTheTopKey() {
        for n in [0, 1, 3, 8, 12] {
            for r in 1...8 { XCTAssertEqual(EuclideousStackRow.rank(r).position(poolCount: n), r - 1, "rank \(r), pool \(n)") }
            XCTAssertEqual(EuclideousStackRow.top.position(poolCount: n), EuclideousLitOrder.topPosition, "TOP is the NOTES tab's TOP key at any pool size")
        }
        XCTAssertEqual(EuclideousLitOrder.topPosition, 9)
    }
    func testTopMinusRowsAreThePoolRanksBelowTheTop() {
        XCTAssertEqual(EuclideousStackRow.topMinus1.position(poolCount: 5), 3, "rank 4 = position 3"); XCTAssertEqual(EuclideousStackRow.topMinus2.position(poolCount: 5), 2, "rank 3 = position 2")
        XCTAssertEqual(EuclideousStackRow.topMinus1.position(poolCount: 2), 0); XCTAssertEqual(EuclideousStackRow.topMinus2.position(poolCount: 3), 0)
        XCTAssertNil(EuclideousStackRow.topMinus1.position(poolCount: 1), "no second note"); XCTAssertNil(EuclideousStackRow.topMinus2.position(poolCount: 2), "no third note")
        XCTAssertNil(EuclideousStackRow.topMinus1.position(poolCount: 0)); XCTAssertNil(EuclideousStackRow.topMinus2.position(poolCount: 0))
        XCTAssertEqual(EuclideousStackRow.topMinus1.position(poolCount: 9), 7, "rank 8 is the last the selection holds"); XCTAssertNil(EuclideousStackRow.topMinus2.position(poolCount: 11), "rank 9 is beyond the selection")
        XCTAssertNil(EuclideousStackRow.topMinus1.position(poolCount: 10))
    }

    // MARK: the required test — a STACK toggle writes the same value NOTES reads

    /// For every row and several pool sizes: toggling the cell leaves the lane exactly as the NOTES tab's own action on the same position does, the NOTES reads (the lit order, the rank mask, TOP, the layer's on-ness) all see it, and the cell is on exactly
    /// when the NOTES key is lit. A NOTES toggle then shows on the cell, and a second STACK toggle takes it away again — there is one store.
    func testAStackToggleWritesTheSameValueTheNotesTabReads() {
        for n in [0, 1, 2, 3, 5, 8, 9] {
            for row in euclideousStackGridRows {
                var viaStack = line(), viaNotes = line()
                let p = row.position(poolCount: n)
                let wrote = euclideousStackCellToggle(&viaStack, row: row, poolCount: n)
                XCTAssertEqual(wrote, p != nil, "\(row.label), pool \(n)")
                guard let p else { XCTAssertEqual(viaStack, viaNotes, "a cell with no position writes nothing"); continue }
                euclideousToggleLitPosition(&viaNotes, position: p)   // the NOTES key's own action
                XCTAssertEqual(viaStack, viaNotes, "\(row.label), pool \(n): the same stored value")
                XCTAssertTrue(viaStack.litOrderResolved.contains(p), "NOTES reads the lit order")
                XCTAssertEqual(viaStack.litOrderResolved.array, viaNotes.litOrderResolved.array)
                if p < 8 { XCTAssertNotEqual(viaStack.litNotesResolved & (1 << UInt8(p)), 0, "the rank mask the NOTES keys light from") } else { XCTAssertTrue(viaStack.topLitResolved, "the TOP key") }
                XCTAssertTrue(viaStack.notesOnResolved, "a tap on an off layer also turns it on, as a NOTES key does")
                XCTAssertTrue(euclideousStackCellIsOn(viaStack, row: row, poolCount: n), "the cell is on")
                XCTAssertFalse(euclideousStackCellIsOn(line(), row: row, poolCount: n), "…and was off")
                // NOTES turns it off → the cell shows off; STACK turns it on again → NOTES reads it
                euclideousToggleLitPosition(&viaStack, position: p)
                XCTAssertFalse(euclideousStackCellIsOn(viaStack, row: row, poolCount: n), "a NOTES toggle shows on the cell")
                euclideousStackCellToggle(&viaStack, row: row, poolCount: n)
                XCTAssertTrue(viaStack.litOrderResolved.contains(p))
            }
        }
    }
    /// Cells of different rows and lanes keep their own positions: lighting rank 3 on one lane leaves every other cell of that lane (but a TOP row aliasing the same rank) as it was.
    func testCellsShareOnlyWhatTheyShareInTheStore() {
        var l = line()
        euclideousStackCellToggle(&l, row: .rank(3), poolCount: 5)
        XCTAssertTrue(euclideousStackCellIsOn(l, row: .rank(3), poolCount: 5))
        XCTAssertFalse(euclideousStackCellIsOn(l, row: .rank(4), poolCount: 5)); XCTAssertFalse(euclideousStackCellIsOn(l, row: .top, poolCount: 5), "TOP is its own key")
        XCTAssertTrue(euclideousStackCellIsOn(l, row: .topMinus2, poolCount: 5), "with five notes held TOP−2 IS rank 3 — the same stored position")
        XCTAssertFalse(euclideousStackCellIsOn(l, row: .topMinus2, poolCount: 6), "with six held, rank 3 is TOP−3: no row")
        var other = line()
        euclideousStackCellToggle(&other, row: .top, poolCount: 5)
        XCTAssertTrue(other.topLitResolved); XCTAssertEqual(other.litNotesResolved, 0)
    }

    // MARK: the note each cell names

    func testEachCellNamesItsLanesNote() {
        let five = pool([48, 52, 55, 60, 64])
        XCTAssertEqual(EuclideousStackRow.top.note(pool: five), 64); XCTAssertEqual(EuclideousStackRow.topMinus1.note(pool: five), 60); XCTAssertEqual(EuclideousStackRow.topMinus2.note(pool: five), 55)
        XCTAssertEqual(EuclideousStackRow.rank(1).note(pool: five), 48); XCTAssertEqual(EuclideousStackRow.rank(5).note(pool: five), 64)
        XCTAssertEqual(EuclideousStackRow.rank(6).note(pool: five), 60, "past the received notes a rank is an octave copy of the pool: 48 + 12")
        XCTAssertEqual(EuclideousStackRow.rank(8).note(pool: five), 67)
        let one = pool([60])
        XCTAssertEqual(EuclideousStackRow.top.note(pool: one), 60); XCTAssertNil(EuclideousStackRow.topMinus1.note(pool: one)); XCTAssertNil(EuclideousStackRow.topMinus2.note(pool: one))
        XCTAssertEqual(EuclideousStackRow.rank(8).note(pool: one), 60 + 84, "one note repeats up the octaves")
        let none = pool([])
        for row in euclideousStackGridRows { XCTAssertNil(row.note(pool: none), row.label) }
        // each lane has its own pool and so its own names
        XCTAssertNotEqual(EuclideousStackRow.top.note(pool: five), EuclideousStackRow.top.note(pool: one))
    }

    // MARK: the frames

    func testTheLayoutHasFourColumnsEightRowsAndTheRiffGridsAxis() {   // 8 rows since TOP/TOP−1/TOP−2 were removed (2026-11-09)
        for box in [CGSize(width: 380.67, height: 301), CGSize(width: 387, height: 301.67), CGSize(width: 439.33, height: 450), CGSize(width: 284, height: 232.5)] {
            let L = euclideousStackGridLayout(box: box), base = euclideousRiffPanelLayout(box: box)
            XCTAssertEqual(L.rowCount, 8)
            XCTAssertEqual(L.labelW, base.labelW, "the axis is the riff grid's label column"); XCTAssertEqual(L.axis(0).minX, 8)
            XCTAssertEqual(L.header(0).minY, 8 + base.tabRowH + 6, accuracy: 1e-9, "the headers start where the riff grid does")
            for r in 0..<8 {
                XCTAssertEqual(L.axis(r).height, L.rowH, accuracy: 1e-9)
                for lane in 0..<4 {
                    let c = L.cell(row: r, lane: lane)
                    XCTAssertEqual(c.minY, L.axis(r).minY, accuracy: 1e-9); XCTAssertEqual(c.width, L.colW, accuracy: 1e-9)
                    XCTAssertEqual(c.minX, L.header(lane).minX, accuracy: 1e-9, "a column sits under its header")
                    if lane > 0 { XCTAssertEqual(c.minX - L.cell(row: r, lane: lane - 1).maxX, L.colGap, accuracy: 1e-9) }
                }
            }
            XCTAssertEqual(L.cell(row: 0, lane: 0).minX - L.axis(0).maxX, 4, accuracy: 1e-9, "the axis gap is the riff grid's")
            XCTAssertEqual(L.cell(row: 7, lane: 3).maxX, box.width - 8, accuracy: 1e-9, "the last column ends on the panel's padding")
            XCTAssertEqual(L.cell(row: 7, lane: 0).maxY, box.height - 8, accuracy: 1e-9, "the last row ends on the panel's padding")
        }
        let ref = euclideousStackGridLayout(box: CGSize(width: 380.67, height: 301))
        print("STACKGRID rowH at the landscape reference \(ref.rowH) colW \(ref.colW) font \(ref.cellFontSize)")
    }
    func testRowHeightsAtEveryPageLayout() {
        let sizes: [(String, CGSize)] = [("1376×1032", CGSize(width: 1376, height: 1032)), ("1366×1024", CGSize(width: 1366, height: 1024)), ("1194×834", CGSize(width: 1194, height: 834)), ("1190×726 (ref)", CGSize(width: 1190, height: 726)),
                                         ("1133×744 (mini)", CGSize(width: 1133, height: 744)), ("1113×683", CGSize(width: 1113, height: 683)), ("1113×636", CGSize(width: 1113, height: 636)), ("1024×768", CGSize(width: 1024, height: 768)),
                                         ("900×600 window", CGSize(width: 900, height: 600)), ("834×1210", CGSize(width: 834, height: 1210)), ("814×1102 (ref)", CGSize(width: 814, height: 1102)), ("768×1024", CGSize(width: 768, height: 1024)),
                                         ("744×1133 (mini)", CGSize(width: 744, height: 1133)), ("700×900 window", CGSize(width: 700, height: 900))]
        var lines: [String] = []
        for (name, size) in sizes {
            let box = euclideousPageLayout(size: size).box
            let L = euclideousStackGridLayout(box: box)
            XCTAssertGreaterThan(L.rowH, 0); XCTAssertGreaterThan(L.colW, 0)
            lines.append("STACKGRID-LAYOUT \(name): panel \(String(format: "%.1f", Double(box.width)))×\(String(format: "%.1f", Double(box.height))) rowH \(String(format: "%.2f", Double(L.rowH))) colW \(String(format: "%.2f", Double(L.colW))) font \(L.cellFontSize)\(L.belowFloor ? " [under the 14 pt row floor]" : "")")
        }
        print(lines.joined(separator: "\n"))
    }

    // MARK: the axis, the header switch and the tab strip

    func testTheAxisUsesTheRankChipsOwnLooks() {
        for r in 1...8 {
            let s = euclideousStackAxisSpec(.rank(r))
            XCTAssertEqual(s.rank, r); XCTAssertEqual(s.name, String(r), "the rank number in the chip's label type"); XCTAssertTrue(s.empty); XCTAssertTrue(s.received); XCTAssertFalse(s.lit); XCTAssertEqual(s.topKind, 0)
        }
        XCTAssertEqual(euclideousStackAxisSpec(.top).topKind, 2, "TOP is the NOTES key's TOP box"); XCTAssertEqual(euclideousStackAxisSpec(.topMinus1).topKind, 3); XCTAssertEqual(euclideousStackAxisSpec(.topMinus2).topKind, 4)
        for row in [EuclideousStackRow.top, .topMinus1, .topMinus2] { XCTAssertEqual(euclideousStackAxisSpec(row).name, "", "the label alone, no second line") }
    }
    /// FRESH DEFAULTS (Paul 2026-12-12): a fresh session is MELODIC, and its KIT — heard once the session is switched to DRUM — starts ON, in LAYER,
    /// picking 3 of 7 on every lane. A lane that never stored these (every saved session, every factory preset) keeps off / SWAP / 1 of 7.
    func testAFreshSessionIsMelodicWithTheKitOnInLayerAtThreeOfSeven() {
        let fresh = PluginState.makeInit().euclideousLinesResolved
        XCTAssertEqual(fresh.count, 4); XCTAssertFalse(euclideousSessionIsDrum(fresh), "a fresh session is MELODIC")
        for (i, l) in fresh.enumerated() {
            XCTAssertEqual(l.laneModeResolved, .melodic, "lane \(i + 1)")
            XCTAssertTrue(l.swapOnResolved, "lane \(i + 1): the kit is on"); XCTAssertEqual(l.swapModeResolved, .layer, "lane \(i + 1)")
            // KIT EUCLID DEFAULTS (Paul 2026-12-15): lane 1 is 7 of 7 counted in MISSES (every rest); lane 2 (and 3–4) 3 of 7 counted in HITS
            XCTAssertEqual(l.swapHitsResolved, i == 0 ? 7 : 3, "lane \(i + 1)"); XCTAssertEqual(l.swapOfResolved, 7, "lane \(i + 1)")
            XCTAssertEqual(l.swapOffsetResolved, 0); XCTAssertNil(l.swapCustomResolved); let wantCount: EuclideousSwapCount = i == 0 ? .misses : .hits
            XCTAssertEqual(l.swapCountResolved, wantCount, "lane \(i + 1)")
        }
        XCTAssertEqual(euclideousSwapPattern(hits: fresh[0].swapHitsResolved, of: fresh[0].swapOfResolved, offset: 0, custom: nil), UInt32(0x7F), "lane 1: every counted rest")
        let drum = euclideousSetSessionMode(fresh, drum: true)
        // the KIT grid starts EMPTY on a new session switched to DRUM (Paul 2026-12-12); one tap lights one drum
        for (i, l) in drum.enumerated() {
            XCTAssertEqual(l.drumPoolLitResolved(lane: i), Array(repeating: false, count: 8), "lane \(i + 1): no kit rank lit")
            XCTAssertTrue(l.kitLitOrderResolved(lit: l.drumPoolLitResolved(lane: i)).isEmpty)
        }
        XCTAssertEqual(EuclidLine(noteSel: .low).drumPoolLitResolved(lane: 0).filter { $0 }.count, 1, "a lane that never stored its kit still has its one default rank lit")
        for l in drum { XCTAssertTrue(l.swapOnResolved && l.notesOnResolved, "switched to DRUM, PLAY KIT reads on"); XCTAssertEqual(l.swapModeResolved, .layer) }
        XCTAssertEqual(drum.map { $0.swapHitsResolved }, [7, 3, 3, 3]); let wantCounts: [EuclideousSwapCount] = [.misses, .hits, .hits, .hits]
        XCTAssertEqual(drum.map { $0.swapCountResolved }, wantCounts)
        // the nil defaults are untouched: a lane that never stored the kit's settings reads as it always did
        let bare = EuclidLine(noteSel: .low)
        XCTAssertFalse(bare.swapOnResolved); XCTAssertEqual(bare.swapModeResolved, .swap); XCTAssertEqual(bare.swapHitsResolved, 1); XCTAssertEqual(bare.swapOfResolved, 7)
        var saved = PluginState.makeInit(); saved.euclideousLines = [bare, bare, bare, bare]
        XCTAssertFalse(saved.euclideousLinesResolved.contains { $0.swapOnResolved }, "a session with stored lanes is not rewritten")
    }
    func testTheHeaderSwitchIsRiffThenStackThenDrumAndOpensOnRiffOrKit() {
        // DRUM GRID (2026-12-01) added the DRUM tab (dev-only since HEADER MODE 2026-12-06); OPENING VIEW (Paul 2026-12-12): MELODIC opens on RIFF, DRUM on KIT.
        // VELOCITY GRID (2026-12-08) §4.1: VELOCITY is its own tab (code .velocity); MELODIC RIFF · VELOCITY · STACK, DRUM VELOCITY · KIT.
        XCTAssertEqual(EuclideousRiffPanelTab.allCases.map { $0.label }, ["RIFF", "STACK", "DRUM", "VEL/GATE"]); XCTAssertEqual(EuclideousRiffPanelTab.opening(drum: false), .riff); XCTAssertEqual(EuclideousRiffPanelTab.opening(drum: true), .stack)
        XCTAssertEqual(EuclideousRiffPanelTab.allCases.map { $0.spoken }, ["Riff", "Stack", "Drum", "Velocity and gate"])
        XCTAssertEqual(EuclideousRiffPanelTab.allCases.map { $0.label(drum: true) }, ["RIFF", "KIT", "DRUM", "VEL/GATE"], "a drum session renames STACK")
        XCTAssertEqual(EuclideousRiffPanelTab.allCases.map { $0.spoken(drum: true) }, ["Riff", "Kit", "Drum", "Velocity and gate"])
        XCTAssertEqual(euclideousRiffPanelTabs(drumGridVisible: false), [.riff, .stack, .velocity], "release: no DRUM grid; VEL/GATE last")
        XCTAssertEqual(euclideousRiffPanelTabs(drumGridVisible: true), [.riff, .stack, .drum, .velocity], "dev build: the DRUM grid, VEL/GATE still last")
    }
    /// OPENING VIEW (Paul 2026-12-12): a new session shows the RIFF grid (MELODIC) and the POOL tab; a mode change shows the new mode's
    /// opening view — POOL and the mode's own grid, RIFF or KIT. The opening grid and tab are on the mode's own lists in both builds.
    func testAModeOpensOnPoolAndItsOwnGrid() {
        let m = euclideousSessionModeOpeningView(drum: false), d = euclideousSessionModeOpeningView(drum: true)
        XCTAssertEqual(m.tab, .pool); XCTAssertEqual(d.tab, .pool)
        XCTAssertEqual(m.grid, .riff); XCTAssertEqual(m.grid.label(drum: false), "RIFF")
        XCTAssertEqual(d.grid, .stack); XCTAssertEqual(d.grid.label(drum: true), "KIT")
        for drum in [false, true] {
            let v = euclideousSessionModeOpeningView(drum: drum)
            XCTAssertEqual(v.grid, EuclideousRiffPanelTab.opening(drum: drum)); XCTAssertEqual(v.tab, EuclideousPageTab.opening)
            XCTAssertEqual(v.grid.resolved(drum: drum), v.grid, "the opening grid is one the mode shows as itself")
            for dev in [false, true] {
                XCTAssertTrue(euclideousRiffPanelTabs(drum: drum, drumGridVisible: dev).contains(v.grid))
                XCTAssertEqual(euclideousRiffPanelTabs(drum: drum, drumGridVisible: dev).first, v.grid, "the opening grid is the header's first segment")
                XCTAssertEqual(euclideousLaneStripOrder(answerVisible: false, drum: drum, mixVisible: dev, drumAltVisible: dev).first, v.tab, "POOL is the strip's first tab")
            }
        }
        // the page's two stores start there and its mode-change handler asks the one function (source tripwire — the view has no unit-test reach)
        let src = try! String(contentsOfFile: #filePath.replacingOccurrences(of: "Tests/StackGridTests.swift", with: "UI/EuclideousPage.swift"))
        XCTAssertTrue(src.contains("riffPanelTabMelodic: EuclideousRiffPanelTab = .opening(drum: false)") && src.contains("riffPanelTabDrum: EuclideousRiffPanelTab = .opening(drum: true)"))
        XCTAssertTrue(src.contains("let open = euclideousSessionModeOpeningView(drum: drum)"))
    }
    func testTheNotesTabIsCalledStackInTheTabStrip() {
        XCTAssertEqual(EuclideousPageTab.notes.label, "STACK"); XCTAssertEqual(EuclideousPageTab.notes.spokenName, "Stack")
        XCTAssertEqual(euclideousPageTabOrder.map { $0.label }, ["POOL", "EUCLID", "RIFF", "STACK", "VELOCITY", "GATE", "RATCH", "RESETS", "FILL", "ANSWER", "ALT", "MIX"], "RATCH is DRUM-only (2026-12-24: the strip filters it out of a MELODIC session); POOL → INPUTS → LANE MODE → MODE (Paul 2026-11-26) → POOL (2026-12-06); euclideousPageTabOrder keeps the raw order incl. ANSWER (the strip filters it out)")
        XCTAssertEqual(EuclideousPageTab.notes.front, .notes, "behaviour and content stay as they are")
    }
}
