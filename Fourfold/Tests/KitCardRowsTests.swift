//  KitCardRowsTests.swift — KIT CARD AND RANK ROLES (Paul 2026-12-10, board J): the DRUM KIT card's rows as pure frames + looks
//  (`euclideousKitCardLayout`, KitCardRows.swift). §12 tests 6–11 and 14 (the views only paint what these return; device checks are owed).

import XCTest

final class KitCardRowsTests: XCTestCase {
    /// The card body at a page size: the lane box − 20 wide, − 68 tall (`EuclideousLaneCardMetrics`).
    private func body(_ page: CGSize) -> CGSize {
        let p = euclideousPageLayout(size: page)
        return CGSize(width: EuclideousLaneCardMetrics.innerWidth(cardWidth: p.laneBox.width), height: EuclideousLaneCardMetrics.contentAreaH(cardHeight: p.laneBox.height))
    }
    private let refs = [CGSize(width: 1190, height: 726), CGSize(width: 814, height: 1102)]
    private let devices = [CGSize(width: 1190, height: 726), CGSize(width: 814, height: 1102), CGSize(width: 1400, height: 900), CGSize(width: 1000, height: 1300),
                           CGSize(width: 1366, height: 1024), CGSize(width: 1024, height: 1366), CGSize(width: 1180, height: 820), CGSize(width: 820, height: 1180)]

    // §12 test 6 — the switch spans the full card width (label column included), the COUNT segments' height, two equal segments; its looks are neutral.
    func testSwitchFrameAndLook() {
        for r in refs {
            let b = body(r), L = euclideousKitCardLayout(width: b.width, height: b.height, subOptions: false)
            XCTAssertEqual(L.switchFrame.minX, 0); XCTAssertEqual(L.switchFrame.width, b.width, accuracy: 1e-9, "§4.1 full width")
            XCTAssertEqual(L.switchFrame.height, 24, accuracy: 1e-9)
        }
        XCTAssertEqual(euclideousKitSegLook(selected: true), .init(fill: .hex(0xECECEE), label: 0x151518))
        XCTAssertEqual(euclideousKitSegLook(selected: false), .init(fill: .clear, label: 0xA3A4AA))
        XCTAssertEqual(euclideousKitSwitchSpoken(on: true, layer: false).value, "swap")
        XCTAssertEqual(euclideousKitSwitchSpoken(on: true, layer: true).value, "layer")
        XCTAssertEqual(euclideousKitSwitchSpoken(on: false, layer: true).value, "off", "a second tap turns it off: neither lit")
        XCTAssertEqual(EuclideousKitCardLook.dim, 0.42, "§4.2 off ⇒ 42 %")
    }

    // §12 test 7 — ON: sub-options only for MISSES / PASSES (units : subs = 3 : 2, 8 apart); HITS fills the row.
    func testOnRowSubOptions() {
        let b = body(refs[0])
        let hits = euclideousKitCardLayout(width: b.width, height: b.height, subOptions: false)
        XCTAssertEqual(hits.units.minX, 50); XCTAssertEqual(hits.units.maxX, b.width, accuracy: 1e-9, "HITS: the units fill the row"); XCTAssertEqual(hits.subs.width, 0)
        let sub = euclideousKitCardLayout(width: b.width, height: b.height, subOptions: true)
        XCTAssertEqual(sub.units.width / sub.subs.width, 1.5, accuracy: 1e-9, "3 : 2")
        XCTAssertEqual(sub.subs.minX - sub.units.maxX, 8, accuracy: 1e-9, "8 apart")
        XCTAssertEqual(sub.subs.maxX, b.width, accuracy: 1e-9)
        XCTAssertEqual(sub.subs.height, 24 * 0.83, accuracy: 1e-9, "§5.4 the track 83 % of the units' height, centred")
        XCTAssertEqual(sub.subs.midY, sub.units.midY, accuracy: 1e-9)
        XCTAssertEqual(euclideousKitSubLook(selected: true), .init(fill: .hex(0x3A3C42), label: 0xF2F4F7))
        XCTAssertEqual(euclideousKitSubLook(selected: false), .init(fill: .clear, label: 0xA3A4AA))
        XCTAssertEqual(euclideousKitOnSpoken(.passes).value, "passes")
    }

    // §12 test 8 — PICK: the unit word follows ON; the split sits on the slash; DELAY reads "+n" and STEPS.
    func testPickAndDelay() {
        XCTAssertEqual(euclideousKitUnitWord(.hits), "HITS"); XCTAssertEqual(euclideousKitUnitWord(.misses), "MISSES"); XCTAssertEqual(euclideousKitUnitWord(.passes), "PASSES")
        XCTAssertEqual(euclideousKitDelayText(0), "+0"); XCTAssertEqual(euclideousKitDelayText(2), "+2")
        XCTAssertEqual(euclideousKitDelaySpoken(2), "2 steps")
        let s = euclideousKitPickSpoken(pick: 5, of: 7, count: .passes)
        XCTAssertEqual(s.pick, "5 passes"); XCTAssertEqual(s.of, "7 passes")
        for r in refs {
            let b = body(r), L = euclideousKitCardLayout(width: b.width, height: b.height, subOptions: true)
            XCTAssertEqual(L.pick.width / L.offset.width, 1.6, accuracy: 1e-9); XCTAssertEqual(L.offset.width, L.delay.width, accuracy: 1e-9)
            XCTAssertEqual(L.offset.minX - L.pick.maxX, 8, accuracy: 1e-9); XCTAssertEqual(L.delay.minX - L.offset.maxX, 8, accuracy: 1e-9)
            XCTAssertEqual(L.pick.height, 42, accuracy: 1e-9)
            let x = euclideousKitPickSplitX(box: L.pick, pick: 5, of: 7, unitWord: "PASSES")
            XCTAssertGreaterThan(x, L.pick.minX + 10); XCTAssertLessThan(x, L.pick.midX, "the slash sits left of centre (the unit word trails)")
            let x2 = euclideousKitPickSplitX(box: L.pick, pick: 12, of: 32, unitWord: "HITS")
            XCTAssertNotEqual(x, x2, "the split follows the digits")
        }
    }

    // §12 test 9 — pattern looks: HITS filled, MISSES hollow, PASSES filled + numbered; the playhead; nothing uses the lane colour or dashes.
    func testPatternLooks() {
        XCTAssertEqual(euclideousKitPatternCellLook(count: .hits, picked: true), .init(fill: .hex(0xC9CAD0)))
        XCTAssertEqual(euclideousKitPatternCellLook(count: .hits, picked: false), .init(fill: .hex(0x202125)))
        XCTAssertEqual(euclideousKitPatternCellLook(count: .misses, picked: true), .init(fill: .clear, border: 0xC9CAD0, borderW: 2))
        XCTAssertEqual(euclideousKitPatternCellLook(count: .misses, picked: false), .init(fill: .clear, border: 0x3A3C42, borderW: 1.5))
        XCTAssertEqual(euclideousKitPatternCellLook(count: .passes, picked: true), .init(fill: .hex(0xC9CAD0), number: 0x151518))
        XCTAssertEqual(euclideousKitPatternCellLook(count: .passes, picked: false), .init(fill: .hex(0x202125), number: 0x55565C))
        XCTAssertEqual(EuclideousKitCardLook.playhead, 0xFFFFFF); XCTAssertEqual(EuclideousKitCardLook.playheadW, 2); XCTAssertEqual(EuclideousKitCardLook.playheadOut, 2)
    }

    // §12 test 10 — RANKS tiles: lit / sounding / unlit looks, the duplicate rule (Paul's kit: 51 at rank 2, 56 at rank 8), role bars per drumRole.
    func testRankTiles() {
        XCTAssertEqual(euclideousDrumRankTileLook(lit: false, sounding: false), .init(fill: .hex(0x202125), note: 0xD8DADE, name: 0x8A909A))
        XCTAssertEqual(euclideousDrumRankTileLook(lit: true, sounding: false), .init(fill: .lane(0.18), border: .lane(1), borderW: 2, note: 0xF2F4F7, name: 0xC9CAD0))
        XCTAssertEqual(euclideousDrumRankTileLook(lit: true, sounding: true), .init(fill: .lane(1), note: 0x151518, name: 0x2A2B30))
        // KIT GRID PLAY §2.3 (test 10): 8.3 is withdrawn — the look no longer knows about duplicates; every tile draws at full opacity
        for (lit, snd) in [(false, false), (true, false), (true, true)] { XCTAssertEqual(euclideousDrumRankTileLook(lit: lit, sounding: snd).opacity, 1) }
        // KIT GRID PLAY §3.4: next to drop = the lit fill and border at 55 %, text unchanged; sounding wins
        XCTAssertEqual(euclideousDrumRankTileLook(lit: true, sounding: false, nextToDrop: true), .init(fill: .lane(0.18 * 0.55), border: .lane(0.55), borderW: 2, note: 0xF2F4F7, name: 0xC9CAD0))
        XCTAssertEqual(euclideousDrumRankTileLook(lit: true, sounding: true, nextToDrop: true).fill, .lane(1))
        // §5.3 / §5.5 the matching outline rides over any look, next to drop included
        XCTAssertTrue(euclideousDrumRankTileLook(lit: false, sounding: false, matching: true).match)
        XCTAssertTrue(euclideousDrumRankTileLook(lit: true, sounding: false, nextToDrop: true, matching: true).match)
        XCTAssertFalse(euclideousDrumRankTileLook(lit: true, sounding: false).match)
        let kit: [UInt8] = [51, 51, 54, 56, 58, 61, 66, 56]
        XCTAssertEqual((1...8).filter { euclideousDrumRankDuplicate(pool: kit, rank: $0) }, [2, 8])
        // the role bar per drumRole (unlit ⇒ ONCE)
        var l = EuclidLine(); l.setDrumRankRole(3, .repeats); l.setDrumRankRepeat(3, 3)
        XCTAssertEqual(euclideousRankBarSegments(role: l.drumRankRole(3), lit: true, width: 30, repeatCount: l.drumRankRepeat(3)).count, 3)
        XCTAssertEqual(euclideousRankBarSegments(role: l.drumRankRole(3), lit: false, width: 30, repeatCount: l.drumRankRepeat(3)).count, 1)
        // VoiceOver (§11.5): no rank numbers — the note
        XCTAssertEqual(euclideousDrumRankTileSpoken(note: 54, lit: true).label, "Note 54")
        XCTAssertEqual(euclideousDrumRankTileSpoken(note: 54, lit: true).value, "on", "KIT GRID PLAY §6.3: no role on a DRUM tile")
        XCTAssertEqual(euclideousDrumRankTileSpoken(note: 54, lit: false).value, "off")
        XCTAssertEqual(euclideousDrumRankTileSpoken(note: 54, lit: true, nextToDrop: true).value, "on, next to drop")
        XCTAssertEqual(euclideousKitMaxSpoken(8).value, "all"); XCTAssertEqual(euclideousKitMaxSpoken(4).value, "4"); XCTAssertEqual(euclideousKitMaxSpoken(4).label, "Maximum ranks")
    }

    // §12 test 11 — colour: below the strip only the RANKS tile look returns the lane colour.
    func testOnlyRankTilesUseTheLaneColour() {
        func isLane(_ i: EuclideousKitInk?) -> Bool { if case .lane = i { return true }; return false }
        for sel in [true, false] {
            XCTAssertFalse(isLane(euclideousKitSegLook(selected: sel).fill), "switch / ON units")
            XCTAssertFalse(isLane(euclideousKitSubLook(selected: sel).fill), "sub-options")
            for c in [EuclideousSwapCount.hits, .misses, .passes] { XCTAssertFalse(isLane(euclideousKitPatternCellLook(count: c, picked: sel).fill), "pattern \(c)") }
        }
        XCTAssertTrue(isLane(euclideousDrumRankTileLook(lit: true, sounding: false).fill), "lit tiles DO use it")
        XCTAssertTrue(isLane(euclideousDrumRankTileLook(lit: true, sounding: true).fill), "sounding tiles DO use it")
        XCTAssertFalse(isLane(euclideousDrumRankTileLook(lit: false, sounding: false).fill), "unlit tiles don't")
        for h in [EuclideousKitCardLook.track, EuclideousKitCardLook.orderChipFill, EuclideousKitCardLook.orderInk, EuclideousKitCardLook.plusBorder, EuclideousKitCardLook.plusInk] {
            XCTAssertNotEqual(h, 0, "ORDER / switch tokens are fixed neutral hexes")
        }
    }

    // MAX SELECTOR (Paul 2026-12-12; replaces KIT GRID PLAY §7 test 13's chip) — "MAX" + eight segments (1 … 7, ALL) trail at the card's content edge on
    // the ORDER chip's line; they clear the "+" by 8 or more; a segment is at most 22 wide and its touch area is the row's full height; the SHIFT tag
    // sits under the ORDER label, inside the label column. At both references and every device layout. Reported frames at the references (W × body):
    //   1190×726 → 360.67 × 233: segments 21.98 wide, track x 184.83 w 175.84 · MAX label x 166.35 w 12.48 · "+" ends 158.35 · track y 203.5 h 23
    //   814×1102 → 367 × 233.67: segments 22 wide, track x 191 w 176 · MAX label x 172.52 · "+" ends 159.74
    func testMaxSelectorAndShiftTagFrames() {
        typealias M = EuclideousKitCardMetrics
        XCTAssertEqual(M.maxLabelW, 12.48, accuracy: 1e-6)
        for d in devices {
            let b = body(d)
            for subs in [false, true] {
                let L = euclideousKitCardLayout(width: b.width, height: b.height, subOptions: subs)
                XCTAssertEqual(L.maxSegs.count, 8)
                XCTAssertEqual(L.maxTrack.maxX, b.width, accuracy: 1e-9, "\(d): trailing at the content edge")
                XCTAssertEqual(L.maxTrack.height, L.orderChip.height); XCTAssertEqual(L.maxTrack.minY, L.orderChip.minY)
                XCTAssertEqual(L.maxLabel.maxX, L.maxTrack.minX - 6, accuracy: 1e-9)
                XCTAssertGreaterThanOrEqual(L.maxLabel.minX, L.plusChip.maxX + 8 - 1e-9, "\(d): the selector clears the + chip by 8")
                XCTAssertFalse(L.maxControl.intersects(L.plusChip) || L.maxControl.intersects(L.orderChip), "\(d)")
                for (i, f) in L.maxSegs.enumerated() {
                    XCTAssertLessThanOrEqual(f.width, 22 + 1e-9); XCTAssertGreaterThanOrEqual(f.width, 18, "\(d): a segment stays tappable (\(f.width))")
                    XCTAssertEqual(f.minX, L.maxTrack.minX + CGFloat(i) * f.width, accuracy: 1e-9); XCTAssertEqual(f.minY, L.rows[5].minY); XCTAssertEqual(f.height, L.rows[5].height, "the row's full height")
                }
                XCTAssertEqual(L.maxSegs[7].maxX, b.width, accuracy: 1e-9)
                // the SHIFT tag: in the label column's lower half, clear of the ORDER chip; the ORDER label's slot above it
                XCTAssertLessThanOrEqual(L.shiftBadge.maxX, L.orderChip.minX - 6 + 1e-9); XCTAssertGreaterThanOrEqual(L.shiftBadge.minY, L.rows[5].midY - 1e-9)
                XCTAssertLessThanOrEqual(L.shiftBadge.maxY, L.rows[5].maxY + 1e-9); XCTAssertEqual(L.orderLabelWithShift.maxY, L.rows[5].midY, accuracy: 1e-9)
                XCTAssertFalse(L.shiftBadge.intersects(L.orderLabelWithShift.insetBy(dx: 0, dy: 0.001)), "\(d)")
            }
        }
        let land = euclideousKitCardLayout(width: 360.67, height: 233, subOptions: false)
        XCTAssertEqual(land.maxSegs[0].width, 21.98, accuracy: 0.01); XCTAssertEqual(land.maxTrack.minX, 184.83, accuracy: 0.01); XCTAssertEqual(land.maxLabel.minX, 166.35, accuracy: 0.01)
        XCTAssertEqual(land.plusChip.maxX, 158.35, accuracy: 0.01); XCTAssertEqual(land.maxTrack.minY, 203.5, accuracy: 0.01); XCTAssertEqual(land.maxTrack.height, 23, accuracy: 1e-9)
        XCTAssertEqual(land.shiftBadge, CGRect(x: 0, y: 216.5, width: 44, height: 12))
        let port = euclideousKitCardLayout(width: 367, height: 233.67, subOptions: false)
        XCTAssertEqual(port.maxSegs[0].width, 22, accuracy: 1e-9); XCTAssertEqual(port.maxTrack.minX, 191, accuracy: 0.01); XCTAssertEqual(port.maxLabel.minX, 172.52, accuracy: 0.01); XCTAssertEqual(port.plusChip.maxX, 159.74, accuracy: 0.01)
        // titles and VoiceOver: 1 … 7 then ALL
        XCTAssertEqual((1...8).map(euclideousKitMaxSegTitle), ["1", "2", "3", "4", "5", "6", "7", "ALL"])
        XCTAssertEqual(euclideousKitMaxSegSpoken(3), "Maximum ranks 3"); XCTAssertEqual(euclideousKitMaxSegSpoken(8), "Maximum ranks all")
    }
    // §12 test 14 — every frame inside the body at both references and every device layout; the strip's frames unchanged from before this ferry.
    func testEveryFrameFitsAndTheStripIsUnchanged() {
        for d in devices {
            let b = body(d)
            for subs in [false, true] {
                let L = euclideousKitCardLayout(width: b.width, height: b.height, subOptions: subs)
                let all = L.rows + [L.switchFrame, L.units, L.subs, L.pick, L.offset, L.delay, L.pattern, L.ranksLabel, L.orderLabel, L.orderChip, L.plusChip, L.maxLabel, L.maxTrack, L.orderLabelWithShift, L.shiftBadge] + L.tiles + L.maxSegs   // + KIT GRID PLAY §4.1
                for f in all {
                    XCTAssertGreaterThanOrEqual(f.minX, -1e-9, "\(d): \(f)"); XCTAssertGreaterThanOrEqual(f.minY, -1e-9, "\(d): \(f)")
                    XCTAssertLessThanOrEqual(f.maxX, b.width + 1e-9, "\(d): \(f) inside \(b)"); XCTAssertLessThanOrEqual(f.maxY, b.height + 1e-9, "\(d): \(f) inside \(b)")
                }
                XCTAssertEqual(L.scale, 1, "\(d): the natural 230 fits (\(b.height)) — nothing scales")
                for c in euclideousSwapPatternCells(width: b.width, height: L.pattern.height, labelW: 50, of: 32) { XCTAssertLessThanOrEqual(c.maxX, b.width + 1e-9) }
            }
        }
        // the strip and PLAY buttons (the lane card's top row), captured before this ferry — unchanged
        let land = euclideousLaneCardFrames(card: CGSize(width: 380.67, height: 301), withBadge: false)
        XCTAssertEqual(land.lead, CGRect(x: 10, y: 10, width: 44, height: 44))
        XCTAssertEqual(land.strip.minX, 58, accuracy: 1e-9); XCTAssertEqual(land.strip.width, 264.67, accuracy: 1e-6); XCTAssertEqual(land.strip.height, 44, accuracy: 1e-9)
        XCTAssertEqual(land.trail.minX, 326.67, accuracy: 1e-6); XCTAssertEqual(land.body.minY, 58, accuracy: 1e-9); XCTAssertEqual(land.body.height, 233, accuracy: 1e-9)
        let port = euclideousLaneCardFrames(card: CGSize(width: 387, height: 301.67), withBadge: false)
        XCTAssertEqual(port.strip.width, 271, accuracy: 1e-6); XCTAssertEqual(port.body.height, 233.67, accuracy: 1e-6)
    }
}

// §12 tests 12–13 — the RANKS pop-up (both modes, board K).
final class RanksPopupLookTests: XCTestCase {
    // §12 test 12 — neutral selected cells, "×n" on REPEAT; kit-note headers on DRUM lanes, rank-number headers on MELODIC lanes (the view's branch is `drumNote != nil`).
    func testCellsAndHeaders() {
        XCTAssertEqual(euclideousRanksPopupCellLook(lit: true, selected: true, role: .repeats, repeatCount: 3), .init(fill: 0xC9CAD0, label: "×3", labelInk: 0x151518))
        XCTAssertEqual(euclideousRanksPopupCellLook(lit: true, selected: true, role: .once, repeatCount: 3).label, nil, "other selected cells have no label")
        XCTAssertEqual(euclideousRanksPopupCellLook(lit: true, selected: false, role: .repeats, repeatCount: 2).fill, 0x24262C)
        XCTAssertEqual(euclideousRanksPopupCellLook(lit: false, selected: false, role: .pedal, repeatCount: 2).fill, 0x1E2025, "C2.2 stands")
        XCTAssertEqual(euclideousRanksPopupDrumHeaderLook(lit: true), .init(noteInk: nil, nameInk: 0xC9CAD0), "lit: note lane100 (nil = the lane colour), name #C9CAD0")
        XCTAssertEqual(euclideousRanksPopupDrumHeaderLook(lit: false), .init(noteInk: 0x5A5E66, nameInk: 0x4A4D55))
        XCTAssertEqual(EuclideousRankRole.allCases.map(\.label), ["ONCE", "REPEAT", "RETURN", "PEDAL"], "§10.3 rows")
        // §11.6
        XCTAssertEqual(euclideousRanksPopupCellSpoken(drumNote: nil, rank: 3, role: .repeats, lit: true, selected: true, repeatCount: 3).label, "Rank 3, repeat")
        XCTAssertEqual(euclideousRanksPopupCellSpoken(drumNote: 54, rank: 3, role: .repeats, lit: true, selected: true, repeatCount: 3).label, "Note 54, repeat")
        XCTAssertEqual(euclideousRanksPopupCellSpoken(drumNote: 54, rank: 3, role: .repeats, lit: true, selected: true, repeatCount: 3).value, "times 3")
        XCTAssertEqual(euclideousRanksPopupCellSpoken(drumNote: 54, rank: 3, role: .once, lit: false, selected: false, repeatCount: 2).value, "off")
    }

    // §12 test 13 — PASS chips: grey rank fills, ink by rank, the pedal style; PASS equals the builder's output in both modes.
    func testPassChips() {
        for r in 1...8 {
            let l = euclideousPassChipLook(rank: r, pedal: false)
            XCTAssertEqual(l.rankFill, r); XCTAssertEqual(l.ink, r >= 6 ? 0x151518 : 0xECECEE)
        }
        XCTAssertEqual(euclideousPassChipLook(rank: 3, pedal: true), .init(rankFill: nil, fill: 0x24262C, ink: 0xAAB0BA))
        XCTAssertEqual(euclideousPassChipLabel(rank: 3, drumPool: nil), "3")
        XCTAssertEqual(euclideousPassChipLabel(rank: 3, drumPool: [51, 51, 54, 56, 58, 61, 66, 56]), "54")
        // DRUM (KIT GRID PLAY §1.1, Paul 2026-12-12): the builder's pass over the lit kit ranks, every rank ONCE — a stored drumRole / drumRepeat is ignored
        var d = EuclidLine(); d.laneMode = .drum; d.drumPool = [51, 51, 54, 56, 58, 61, 66, 56]
        let lit = [true, false, true, false, false, true, false, false]
        d.setDrumRankRole(1, .repeats); d.setDrumRankRepeat(1, 3); d.setDrumRankRole(3, .returns)
        XCTAssertEqual(euclideousRanksPopupPass(line: d, lane: 0, drumLit: lit, order: .up), [1, 3, 6])
        d.setDrumRankRole(3, .pedal)
        XCTAssertEqual(euclideousRanksPopupPass(line: d, lane: 0, drumLit: lit, order: .up), [1, 3, 6])
        XCTAssertEqual(euclideousRanksPopupPedal(line: d, drumLit: lit), 0)
        // MELODIC: the same as the display pass the built PASS row drew
        var m = EuclidLine(noteSel: .all); m.setNotesRankRole(2, .repeats); m.setNotesRankRepeat(2, 4)
        let want = euclideousRowsDisplayPass(litOrder: m.litOrderResolved, bassOn: m.notesBassOnResolved, order: .up, roles: m.notesRankRolesResolved, repeats: m.notesRankRepeats ?? 0, lane: 0, passIndex: 0).array
        XCTAssertEqual(euclideousRanksPopupPass(line: m, lane: 0, drumLit: nil, order: .up), want)
        XCTAssertEqual(want.filter { $0 == 2 }.count, m.litOrderResolved.contains(1) ? 4 : 0)
    }

    // §10.6 — the pop-up fits the card body at both references (214 of 221 / 221.67).
    func testPopupFitsBothReferences() {
        for (w, h) in [(360.67, 233.0), (367.0, 233.67)] {
            let lay = euclideousRepeatPopupLayout(bodyW: CGFloat(w) - 12, bodyH: CGFloat(h) - 12)
            XCTAssertLessThanOrEqual(lay.passArea.maxY, CGFloat(h) - 12 + 1e-9)
            for row in lay.cells { for c in row { XCTAssertLessThanOrEqual(c.maxX, CGFloat(w) - 12 + 1e-9) } }
        }
    }
}
