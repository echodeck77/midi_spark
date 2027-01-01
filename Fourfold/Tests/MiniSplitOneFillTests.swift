//  MiniSplitOneFillTests.swift
//  MINI SPLIT (ferry 2026-12-31, `Docs/ferry-mini-split.md`) §1, §8 and tests 3 to 5: ONE FILL PER LANE in both Minis. A second fill saved in Fourfold is cleared as the document loads (`fourfoldTakeIn`), and the FILL tab
//  has one row of bars (`euclideousFillTabOneLayout`). Here: every such document plays 64 bars in a Mini exactly as Fourfold plays it with the second fill taken out, and the frames of §8.7. The real audio unit's side
//  (every road a document arrives by, the file's bytes, no undo step) is `Scripts/fourfold-harness/run.sh --mini`.

import XCTest

final class MiniSplitOneFillTests: XCTestCase {
    private let eps: CGFloat = 0.06
    /// 64 bars of 4/4 through an engine that has held nothing else.
    private func play(_ d: PluginState) -> [WireEvent] { FreshEngine(d).run(to: 256, frames: 4096) }
    private func mini(_ drum: Bool) -> FourfoldFeatures { drum ? .miniDrums : .miniMelodic }
    /// A document the Minis' other loading rules don't change: plain lanes, in Mini Melodic all on chord grid 1.
    private func base(drum: Bool) -> PluginState {
        var d = SessionDocs.allOn(SessionDocs.fourLanes(drum: drum, rate: [.r1_16, .r1_8, .r1_16, .r1_8])), l = d.euclideousLinesResolved
        if !drum { for i in 0..<4 { l[i].poolSrcMask = euclideousPoolSrcChords1 } }
        d.euclideousLines = l
        var probe = d; XCTAssertFalse(fourfoldTakeIn(&probe, features: mini(drum)), "the Mini's other loading rules leave the test's document alone")
        return d
    }
    /// The lane's own fill set as `f` has it, through the engine's own projection.
    private func setFill1(_ l: inout EuclidLine, _ f: EuclideousFill2) { let keep = l.fill2; l.fill2 = f; l = l.fillProjected(2); l.fill2 = keep }
    private func fill(_ g: inout SessionRNG, bars: [Bool], drum: Bool, alt: Bool) -> EuclideousFill2 {
        var f = EuclideousFill2(); f.fillBars = bars
        f.fillSpeed = UInt8(g.i(0...4)); f.fillLength = alt ? 2 : 0; f.fillChance = alt ? 50 : 100; f.fillLand = alt; f.fillBreak = g.b()
        f.fillOrder = g.pick(EuclideousFillOrder.allCases); f.fillHits = g.pick([.keep, .all, .flip, .build]); f.fillNotes = g.pick(EuclideousFillNotes.allCases)
        f.fillRanks = Int8(g.i(-3...3)); f.fillSwell = Int8(g.i(-2...2)); f.fillRoll = UInt8(g.i(0...2)); f.fillCurve = g.b() ? .rush : .steady
        if drum { f.fillDrumOrder = g.pick(EuclideousFillDrumOrder.allCases); f.fillPoolLit = alt ? [true, false, true, false] : [false, true, true, true] }
        return f
    }
    /// `which`: 0 bars lit for fill 1 only, 1 for fill 2 only, 2 for both (some bars in both, some in one).
    private func document(drum: Bool, loop: Int, which: Int, seed: UInt64) -> PluginState {
        var d = base(drum: drum), l = d.euclideousLinesResolved, g = SessionRNG(seed)
        for i in 0..<4 {
            let one = (0..<16).map { which != 1 && ($0 % 4 == 3 || $0 == i) }, two = (0..<16).map { which != 0 && ($0 % 4 == (which == 2 ? 3 : 1) || $0 == (i + 2) % 4) }
            setFill1(&l[i], fill(&g, bars: one, drum: drum, alt: false))
            l[i].fill2 = fill(&g, bars: two, drum: drum, alt: true)
            l[i].fillOn = true; l[i].fillLoop = UInt8(loop)
        }
        d.euclideousLines = l
        return d
    }

    // MARK: test 3

    func testASecondFillIsClearedAndTheMiniPlaysFourfoldWithoutIt() {
        var seed: UInt64 = 40, differ = 0, n = 0
        for drum in [false, true] { for loop in [4, 8, 16] { for which in 0..<3 {
            seed += 1; n += 1
            let d = document(drum: drum, loop: loop, which: which, seed: seed), what = "\(drum ? "DRUM" : "MELODIC"), LOOP \(loop), \(["fill 1 only", "fill 2 only", "both"][which])"
            XCTAssertTrue(d.euclideousLinesResolved.allSatisfy { $0.fill2 != nil }, what)
            // Fourfold keeps it, whole
            var kept = d; XCTAssertFalse(fourfoldTakeIn(&kept, features: .fourfold), what); XCTAssertEqual(kept, d, what)
            // the Mini clears it on every lane, changes nothing else, and says it changed (so a host gets its own bytes back until the user changes something)
            var m = d; XCTAssertTrue(fourfoldTakeIn(&m, features: mini(drum)), what)
            var without = d, l = d.euclideousLinesResolved; for i in l.indices { l[i].fill2 = nil }; without.euclideousLines = l
            XCTAssertEqual(m, without, "\(what): the second fill is gone and nothing else moved")
            var again = m; XCTAssertFalse(fourfoldTakeIn(&again, features: mini(drum)), "\(what): taken in again it changes nothing")
            // 64 bars: the Mini's document against Fourfold playing the same document with fill 2 taken out (one engine: the render code never reads the product, §1.3)
            let heard = play(m)
            if let diff = SessionCompare.diff(heard, play(without)) { XCTFail("\(what): \(diff)") }
            XCTAssertFalse(heard.isEmpty, what)
            // saved from the Mini and opened in Fourfold, it sounds as it did in the Mini
            let back = SessionHost.saved(m); var opened = back; XCTAssertFalse(fourfoldTakeIn(&opened, features: .fourfold)); XCTAssertTrue(back.euclideousLinesResolved.allSatisfy { $0.fill2 == nil }, what)
            if let diff = SessionCompare.diff(play(opened), heard) { XCTFail("\(what), saved and opened in Fourfold: \(diff)") }
            // …and the second fill did sound in Fourfold wherever it had a bar of its own (the documents are not ones where it makes no difference)
            if which != 0, SessionCompare.diff(play(d), heard) != nil { differ += 1 }
        } } }
        XCTAssertEqual(n, 18); XCTAssertGreaterThanOrEqual(differ, 10, "with a second fill lit, Fourfold plays these documents otherwise: the test's documents have a second fill that sounds")
    }

    /// A bar lit for fill 2 alone has no fill; a bar lit for both plays fill 1 every time (Fourfold takes turns).
    func testWhatABarPlaysOnceTheSecondFillIsGone() {
        var d = document(drum: false, loop: 4, which: 2, seed: 7); fourfoldTakeIn(&d, features: .miniMelodic)
        for (i, l) in d.euclideousLinesResolved.enumerated() {
            let plan = EuclideousFillPlan(line: l, lane: i, originBeat: 0, beatsPerBar: 4, sub: 0.25)
            for bar in 0..<32 { XCTAssertNotEqual(plan.owner(bar: bar), 2, "lane \(i + 1), bar \(bar)") }
            XCTAssertTrue((0..<32).contains { plan.owner(bar: $0) == 1 }, "lane \(i + 1) has bars of its one fill")
        }
    }

    func testNoListedPresetHasASecondFill() {
        for p in [FourfoldProduct.miniMelodic, .miniDrums] {
            let listed = EuclideousPresets.listed(p.features)
            XCTAssertEqual(listed.count, p == .miniMelodic ? 21 : 10, "§8.3 removes none (eight left Mini Melodic with RESETS and FILL, two Mini Drums with RESETS): no factory preset has a second fill")
            for e in listed { XCTAssertTrue(e.make().euclideousLinesResolved.allSatisfy { $0.fill2 == nil }, e.name) }
        }
        XCTAssertTrue(FourfoldProduct.fourfold.features.secondFill); XCTAssertFalse(FourfoldProduct.miniMelodic.features.secondFill); XCTAssertFalse(FourfoldProduct.miniDrums.features.secondFill)
    }

    // MARK: §8.4 to §8.7 the frames

    func testTheOneFillTabsFrames() {
        // 8.7's table: the box's view, FILL, a bar at LOOP 8 and at 16, a control row, a SPEED key
        let table: [(CGSize, CGFloat, CGFloat, CGFloat, CGFloat, CGSize)] = [
            (CGSize(width: 346, height: 307), 67.5, 29.6, 14.3, 53.9, CGSize(width: 31, height: 31.9)), (CGSize(width: 498, height: 371), 81.6, 48.6, 23.8, 66.3, CGSize(width: 46.2, height: 44.3)),
            (CGSize(width: 378, height: 340), 74.8, 33.6, 16.3, 60.3, CGSize(width: 34.2, height: 38.3)), (CGSize(width: 360, height: 294), 64.7, 31.4, 15.1, 51.3, CGSize(width: 32.4, height: 29.3)),
            (CGSize(width: 500, height: 250), 56, 48.9, 23.9, 42.5, CGSize(width: 46.4, height: 20.5))]
        for (box, fillH, bar8, bar16, row, key) in table {
            let n = "\(Int(box.width)) × \(Int(box.height))"
            for drum in [false, true] { for loop in [4, 8, 16] {
                let L = euclideousFillTabV2Layout(box: box, loop: loop, drum: drum, grow: true, one: true)
                XCTAssertTrue(L.one); XCTAssertEqual(L.fillTile, CGRect(x: 0, y: 0, width: 44, height: L.rollH), n); XCTAssertEqual(L.fillTile.height, fillH, accuracy: eps, n)
                XCTAssertEqual(L.loopTile, CGRect(x: box.width - 38, y: 0, width: 38, height: L.rollH), n)
                XCTAssertEqual(L.cells.count, loop); XCTAssertTrue(L.cells2.isEmpty && L.labels.isEmpty && L.chips.isEmpty && L.rowFrames.isEmpty && L.rowOutlines.isEmpty && L.cellHits2.isEmpty, "\(n): no second row, tabs, number strip or row frame")
                XCTAssertEqual(L.cellHits, L.cells, n); XCTAssertEqual(L.cells[0].minX, 47, accuracy: 0.001, n); XCTAssertEqual(L.cells[loop - 1].maxX, box.width - 41, accuracy: 0.001, n)
                for i in 1..<loop { XCTAssertEqual(L.cells[i].minX - L.cells[i - 1].maxX, loop == 16 ? 2 : 3, accuracy: 0.001, n) }
                if loop == 8 { XCTAssertEqual(L.cells[0].width, bar8, accuracy: eps, n) }; if loop == 16 { XCTAssertEqual(L.cells[0].width, bar16, accuracy: eps, n) }
                XCTAssertEqual(L.rowH, row, accuracy: eps, n); XCTAssertEqual(L.speed.minY, L.rollH + 6, accuracy: 0.001, n); XCTAssertEqual(L.order.minY - L.speed.maxY, 6, accuracy: 0.001, n)
                XCTAssertEqual(L.swell.maxY, box.height, accuracy: 0.001, "\(n): the four rows share what is left")
                // tiles 4 apart; LENGTH's keys as wide as SPEED's
                XCTAssertEqual(L.length.minX - L.speed.maxX, 4, accuracy: 0.001, n); XCTAssertEqual(L.rush.minX - L.length.maxX, 4, accuracy: 0.001, n); XCTAssertEqual(L.rush.maxX, box.width, accuracy: 0.001, n)
                XCTAssertEqual(L.length.width, (L.speed.width - 4) * 0.62, accuracy: 0.001, n)
                let speedKeys = euclideousFillV2SegFrames(row: euclideousFillV2SegRow(tileSize: L.speed.size, one: true), count: 5), lengthKeys = euclideousFillV2SegFrames(row: euclideousFillV2SegRow(tileSize: L.length.size, one: true), count: 3)
                XCTAssertEqual(speedKeys[0].width, key.width, accuracy: eps, n); XCTAssertEqual(speedKeys[0].height, key.height, accuracy: eps, n); XCTAssertEqual(speedKeys[0].minY, 18, n); XCTAssertEqual(speedKeys[0].maxY, L.rowH - 4, accuracy: 0.001, n)
                XCTAssertEqual(lengthKeys[0].width, speedKeys[0].width, accuracy: 1.2, "\(n): LENGTH's keys are as wide as SPEED's")
                let tiles = drum ? [L.speed, L.length, L.rush, L.order, L.hits, L.pool, L.poolLand, L.swell, L.roll, L.chance, L.brk] : [L.speed, L.length, L.rush, L.order, L.hits, L.notes, L.ranks, L.swell, L.roll, L.chance, L.brk, L.land]
                for (i, a) in tiles.enumerated() { XCTAssertTrue(CGRect(origin: .zero, size: box).insetBy(dx: -0.001, dy: -0.001).contains(a), n); for b in tiles[(i + 1)...] { XCTAssertTrue(a.intersection(b).isEmpty || a.intersection(b).width < 0.001 || a.intersection(b).height < 0.001, "\(n): tiles overlap") } }
            } }
        }
        // Mini Drums' view: at 378 × 289 the roll row is 63.6 tall and a control row 50.4
        let d = euclideousFillTabV2Layout(box: CGSize(width: 378, height: 289), loop: 8, drum: true, grow: true, one: true)
        XCTAssertEqual(d.rollH, 63.6, accuracy: eps); XCTAssertEqual(d.rowH, 50.4, accuracy: eps)
        // the roll's height is held between 56 and 84
        XCTAssertEqual(euclideousFillTabV2Layout(box: CGSize(width: 346, height: 200), loop: 8, one: true).rollH, 56); XCTAssertEqual(euclideousFillTabV2Layout(box: CGSize(width: 588, height: 560), loop: 8, one: true).rollH, 84)
        // §8.5 notes in a bar
        XCTAssertEqual(euclideousFillOneNoteRow(areaHeight: 60, pitchSpan: 4).row, 5.5); XCTAssertEqual(euclideousFillOneNoteRow(areaHeight: 60, pitchSpan: 4).note, 4.9, accuracy: 0.001)
        XCTAssertEqual(euclideousFillOneNoteRow(areaHeight: 30, pitchSpan: 20).note, 2.2, "never under 2.2")
        // Fourfold's tab is as it was (this target is Fourfold's): two rows, and its keys where they were
        let f = euclideousFillTabV2Layout(box: CGSize(width: 360, height: 231), loop: 8)
        XCTAssertFalse(f.one); XCTAssertEqual(f.cells2.count, 8); XCTAssertEqual(f.labels.count, 2); XCTAssertEqual(euclideousFillV2SegRow(tileSize: CGSize(width: 177.75, height: 36)), CGRect(x: 4, y: 13, width: 169.75, height: 19))
        XCTAssertEqual(euclideousFillTwoControlAX("Speed, times four", fill: 2), "Fill 2 speed, times four"); XCTAssertEqual(euclideousFillTwoControlAX("Speed, times four", fill: 0), "Speed, times four", "a Mini's one fill has no number")
    }
}
