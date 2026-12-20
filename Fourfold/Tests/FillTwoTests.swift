//  FillTwoTests.swift — FILL TWO (ferry, Paul 2026-12-19): the model (§1) and the pure functions (§2). The ferry's tests 1–8 at the plan level, and the
//  pure half of 13–15 (the edit projection, the paths). The Router's own proofs are in FillTwoRouterTests.

import XCTest

final class FillTwoTests: XCTestCase {
    /// A lane whose fill 1 is plainly not neutral (×2), with the given bars lit (0-based indices inside the loop).
    private func lane(loop: Int = 8, one: [Int] = [], two: [Int]? = nil) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 4, steps: 8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.fillOn = true; l.fillLoop = UInt8(loop); l.fillSpeed = 3
        l.fillBars = (0..<16).map { one.contains($0) }
        if let two = two { l.fillCreate2(); l.fill2!.fillBars = (0..<16).map { two.contains($0) } }
        return l
    }
    private func plan(_ l: EuclidLine, lane: Int = 0, isDrum: Bool = false) -> EuclideousFillPlan {
        EuclideousFillPlan(line: l, lane: lane, originBeat: 0, beatsPerBar: 4, sub: 0.5, isDrum: isDrum)
    }

    // MARK: test 1 — old sessions

    func testAnOldLaneDecodesWithNoSecondFillAndPlansAsBefore() throws {
        var l = lane(one: [3])
        l.fill2 = nil
        let back = try JSONDecoder().decode(EuclidLine.self, from: JSONEncoder().encode(l))
        XCTAssertNil(back.fill2, "a lane saved without the block reads nil — no migration (§0.2)")
        let json = try XCTUnwrap(String(data: JSONEncoder().encode(l), encoding: .utf8))
        XCTAssertFalse(json.contains("fill2"), "…and a lane without it saves no key")
        let p = plan(l)
        XCTAssertEqual(p.two.armed, 0)
        for n in -16..<64 {
            XCTAssertEqual(p.owner(bar: n), ((n % 8) + 8) % 8 == 3 ? 1 : 0, "bar \(n)")
            XCTAssertEqual(p.region(bar: n)?.fill, ((n % 8) + 8) % 8 == 3 ? 1 : nil, "bar \(n)")
        }
        XCTAssertFalse(lane(one: []).fillRuns(isDrum: false), "no bar lit ⇒ no plan, as before")
    }
    func testTheBlockRoundTripsAndAValueItCannotReadFoldsToTheDefault() throws {
        var l = lane(one: [3], two: [7])
        l.fill2!.fillSpeed = 4; l.fill2!.fillOrder = .bounce; l.fill2!.fillChance = 50; l.fill2!.fillPoolLit = [true, false, true, true]; l.fill2!.fillDrumOrder = .gaps
        let data = try JSONEncoder().encode(l)
        XCTAssertEqual(try JSONDecoder().decode(EuclidLine.self, from: data).fill2, l.fill2)
        // an unknown ORDER inside the block: that one field folds to its default, the rest of the block (and the lane) survive
        var obj = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var two = try XCTUnwrap(obj["fill2"] as? [String: Any]); two["fillOrder"] = "from-a-later-build"; obj["fill2"] = two
        let back = try JSONDecoder().decode(EuclidLine.self, from: JSONSerialization.data(withJSONObject: obj))
        XCTAssertNil(back.fill2?.fillOrder); XCTAssertEqual(back.fill2?.fillOrderResolved, .fwd)
        XCTAssertEqual(back.fill2?.fillSpeed, 4); XCTAssertEqual(back.fill2?.fillBars, l.fill2?.fillBars)
    }

    // MARK: test 2 — creation

    func testCreationCopiesFillOnesSettingsWithNoBarsLit() {
        var l = lane(one: [3, 7])
        l.fillLength = 2; l.fillCurve = .rush; l.fillOrder = .bounce; l.fillHits = .flip; l.fillNotes = .pedal; l.fillRanks = -4; l.fillShape = .arch
        l.fillSwell = 2; l.fillRoll = 3; l.fillChance = 50; l.fillBreak = true; l.fillLand = true; l.fillDrumOrder = .gaps; l.fillPoolLit = [true, false, false, true]
        let before = l
        XCTAssertTrue(l.fillCreate2())
        let f = l.fill2!
        XCTAssertNil(f.fillBars, "no bars lit"); XCTAssertFalse(f.fillAnyBarLit)
        XCTAssertEqual(f.fillSpeed, 3); XCTAssertEqual(f.fillLength, 2); XCTAssertEqual(f.fillCurve, .rush); XCTAssertEqual(f.fillOrder, .bounce); XCTAssertEqual(f.fillHits, .flip)
        XCTAssertEqual(f.fillNotes, .pedal); XCTAssertEqual(f.fillRanks, -4); XCTAssertEqual(f.fillShape, .arch); XCTAssertEqual(f.fillSwell, 2); XCTAssertEqual(f.fillRoll, 3)
        XCTAssertEqual(f.fillChance, 50); XCTAssertEqual(f.fillBreak, true); XCTAssertEqual(f.fillLand, true); XCTAssertEqual(f.fillDrumOrder, .gaps); XCTAssertEqual(f.fillPoolLit, [true, false, false, true])
        var same = l; same.fill2 = nil
        XCTAssertEqual(same, before, "creation touches nothing but the block")
        XCTAssertFalse(l.fillCreate2(), "a second call writes nothing")
        XCTAssertEqual(l.fill2, f)
        // from then on the two are independent
        l.fillSpeed = 0
        XCTAssertEqual(l.fill2?.fillSpeedResolved, 3)
    }
    func testCreationTakesTheOrderFillOneActuallyPlaysFromARetiredReverseSwitch() {
        var l = lane(one: [0]); l.fillOrder = nil; l.fillReverse = true
        XCTAssertEqual(l.fillOrderResolved, .rev)
        l.fillCreate2()
        XCTAssertEqual(l.fill2?.fillOrderResolved, .rev)
    }

    // MARK: tests 3 and 4 — whose bar it is

    func testABarLitInOneRowIsThatFillsEveryCycle() {
        let p = plan(lane(one: [3], two: [5]))
        for c in 0..<6 {
            XCTAssertEqual(p.region(bar: c * 8 + 3)?.fill, 1, "cycle \(c): fill 1 on bar 4")
            XCTAssertEqual(p.region(bar: c * 8 + 5)?.fill, 2, "cycle \(c): fill 2 on bar 6")
            for i in [0, 1, 2, 4, 6, 7] { XCTAssertNil(p.region(bar: c * 8 + i), "cycle \(c) bar \(i + 1)") }
        }
    }
    func testABarLitInBothRowsAlternatesByTheLoopCycleFillOneFirst() {
        for loop in [4, 8, 16] {
            let last = loop - 1, mid = loop / 2 - 1
            let p = plan(lane(loop: loop, one: [mid, last], two: [last]))
            for c in 0..<6 {
                XCTAssertEqual(p.region(bar: c * loop + mid)?.fill, 1, "loop \(loop) cycle \(c): the bar lit only in row 1")
                XCTAssertEqual(p.region(bar: c * loop + last)?.fill, c % 2 == 0 ? 1 : 2, "loop \(loop) cycle \(c): the shared bar")
            }
        }
    }
    func testTheCycleIsFlooredSoAPreRollBarIsCycleMinusOne() {
        XCTAssertEqual(euclideousFillCycle(bar: 0, loop: 8), 0); XCTAssertEqual(euclideousFillCycle(bar: 7, loop: 8), 0); XCTAssertEqual(euclideousFillCycle(bar: 8, loop: 8), 1)
        XCTAssertEqual(euclideousFillCycle(bar: -1, loop: 8), -1); XCTAssertEqual(euclideousFillCycle(bar: -8, loop: 8), -1); XCTAssertEqual(euclideousFillCycle(bar: -9, loop: 8), -2)
        XCTAssertEqual(euclideousFillOwner(bar: -1, loop: 8, armed1: 0x80, armed2: 0x80), 2, "bar −1 is bar 8 of cycle −1, an odd cycle")
        XCTAssertEqual(euclideousFillOwner(bar: -9, loop: 8, armed1: 0x80, armed2: 0x80), 1)
    }

    // MARK: test 5 — transport

    func testTheOwnerIsAFunctionOfTheHostBarAlone() {
        let p = plan(lane(one: [1, 7], two: [4, 7]))
        let forward = (0..<64).map { p.region(bar: $0)?.fill ?? 0 }
        var jumped = [Int](repeating: -1, count: 64)
        for n in stride(from: 63, through: 0, by: -1) { jumped[n] = p.region(bar: n)?.fill ?? 0 }   // any order of asking
        XCTAssertEqual(forward, jumped)
        for n in 0..<64 { XCTAssertEqual(forward[n], n % 8 == 1 ? 1 : (n % 8 == 4 ? 2 : (n % 8 == 7 ? ((n / 8) % 2 == 0 ? 1 : 2) : 0)), "bar \(n)") }
    }

    // MARK: test 6 — CHANCE

    func testChanceIsDrawnOnceForTheOwnerAndASkipIsNeverTakenByTheOtherFill() {
        var l = lane(one: [7], two: [7]); l.fillChance = 25; l.fill2!.fillChance = 100
        let p = plan(l, lane: 2)
        var played = 0, skipped = 0
        for c in 0..<400 {
            let n = c * 8 + 7
            if c % 2 == 1 { XCTAssertEqual(p.region(bar: n)?.fill, 2, "cycle \(c): an odd cycle always plays fill 2"); continue }
            let draw = euclideousFillChancePlays(lane: 2, bar: n, chance: 25)
            if draw { played += 1; XCTAssertEqual(p.region(bar: n)?.fill, 1) }
            else { skipped += 1; XCTAssertNil(p.region(bar: n), "cycle \(c): fill 1's skip plays as no fill — fill 2 does not take its place"); XCTAssertTrue(p.chanceSkips(bar: n)) }
        }
        XCTAssertGreaterThan(played, 20); XCTAssertGreaterThan(skipped, 100, "25 % really skips most even cycles")
        XCTAssertEqual(p.region(bar: 7, fill: 1, chancePasses: true)?.fill, 1, "the roll's waiting cell takes the draw as passed")
    }

    // MARK: test 7 — LAND

    func testLandFollowsTheFillThatPlayedTheRegion() {
        var l = lane(one: [7], two: [7]); l.fillLand = false; l.fill2!.fillLand = true
        let p = plan(l)
        for c in 0..<8 { XCTAssertEqual(p.region(bar: c * 8 + 7)?.land, c % 2 == 1, "cycle \(c)") }
    }

    // MARK: §2.8 — neutral, per fill

    func testANeutralFillPlaysAsNoFillAndDoesNotSilenceTheOther() {
        var l = lane(one: [2, 7], two: [5, 7])
        l.fillSpeed = 1; l.fillHits = .keep   // fill 1 neutral
        XCTAssertTrue(l.fillNeutral); XCTAssertFalse(l.fill2!.fillNeutral)
        XCTAssertTrue(l.fillRuns(isDrum: false), "fill 2 still runs")
        let p = plan(l)
        XCTAssertTrue(p.active)
        for c in 0..<4 {
            XCTAssertNil(p.region(bar: c * 8 + 2), "fill 1's own bar: no fill")
            XCTAssertEqual(p.region(bar: c * 8 + 5)?.fill, 2)
            XCTAssertEqual(p.region(bar: c * 8 + 7)?.fill, c % 2 == 1 ? 2 : nil, "the shared bar on fill 1's cycle is no fill; fill 2 keeps its own cycles")
        }
        l.fill2!.fillSpeed = 1; l.fill2!.fillHits = .keep
        XCTAssertFalse(l.fillRuns(isDrum: false), "both neutral ⇒ no plan at all, as a neutral lane always was")
        // DRUM lanes judge by the drum-neutral, per fill
        var d = lane(one: [2], two: [5]); d.fillSpeed = 1; d.fillHits = .keep; d.fillDrumOrder = .gaps; d.fill2!.fillSpeed = 1; d.fill2!.fillHits = .keep; d.fill2!.fillDrumOrder = .run
        let pd = plan(d, isDrum: true)
        XCTAssertNil(pd.region(bar: 2)); XCTAssertEqual(pd.region(bar: 5)?.fill, 2); XCTAssertEqual(pd.region(bar: 5)?.fillDrumOrder, .run)
    }

    // MARK: test 8 — the timing of edits (decision A: the engine remembers which fill owns the bar now sounding)

    func testTheOtherRowsCellChangesNothingUntilTheNextRegion() {
        // odd cycle (bars 8…15); bar 15 lit in row 1 only, a whole-bar region
        let before = plan(lane(one: [7]))
        var latch = EuclideousFillOwnerLatch()
        XCTAssertEqual(before.region(bar: 15, at: 60.0, latch: &latch)?.fill, 1)
        let after = plan(lane(one: [7], two: [7]))   // row 2's cell lit mid-region: on an odd cycle the bar would now be fill 2's
        XCTAssertEqual(after.region(bar: 15)?.fill, 2)
        XCTAssertEqual(after.region(bar: 15, at: 61.5, latch: &latch)?.fill, 1, "…but fill 1 is sounding and keeps the bar")
        XCTAssertEqual(after.region(bar: 15, at: 63.5, latch: &latch)?.fill, 1)
        XCTAssertEqual(after.region(bar: 31, at: 124.0, latch: &latch)?.fill, 2, "the next odd cycle's region is fill 2's")
        // and unlighting the other row's cell changes nothing either
        var l2 = EuclideousFillOwnerLatch()
        XCTAssertEqual(after.region(bar: 15, at: 60.0, latch: &l2)?.fill, 2)
        XCTAssertEqual(plan(lane(one: [], two: [7])).region(bar: 15, at: 61.0, latch: &l2)?.fill, 2)
    }
    func testUnlightingTheSoundingFillsCellRejoinsAtOnceAndTheOtherNeverTakesOver() {
        let both = plan(lane(one: [7], two: [7]))
        var latch = EuclideousFillOwnerLatch()
        XCTAssertEqual(both.region(bar: 7, at: 28.0, latch: &latch)?.fill, 1, "an even cycle: fill 1")
        let unlit = plan(lane(one: [], two: [7]))
        XCTAssertEqual(unlit.region(bar: 7)?.fill, 2, "by the lit cells alone the bar is now fill 2's")
        XCTAssertNil(unlit.region(bar: 7, at: 29.0, latch: &latch), "…but the sounding fill's cell went out: the lane rejoins, fill 2 does not start mid-region")
        XCTAssertNil(both.region(bar: 7, at: 30.0, latch: &latch), "lighting it again waits for the next region")
        XCTAssertEqual(both.region(bar: 23, at: 92.0, latch: &latch)?.fill, 1)
    }
    func testBeforeARegionBeginsAnEditStillLands() {
        var half = lane(one: [7]); half.fillLength = 1   // ½: the region is the bar's second half, beats 30…32
        var latch = EuclideousFillOwnerLatch()
        XCTAssertNotNil(plan(half).region(bar: 7, at: 28.0, latch: &latch))
        var edited = half; edited.fillCreate2(); edited.fill2!.fillBars = (0..<16).map { $0 == 7 }; edited.fillBars = nil   // moved to row 2 before the region began
        XCTAssertEqual(plan(edited).region(bar: 7, at: 29.0, latch: &latch)?.fill, 2, "the region has not begun: the edit is the next region")
        XCTAssertEqual(plan(edited).region(bar: 7, at: 30.5, latch: &latch)?.fill, 2)
    }
    func testTheMemoryHoldsTheBarBeforeForLandAndSurvivesBeingAskedOutOfOrder() {
        var l = lane(one: [7]); l.fillLand = true
        var latch = EuclideousFillOwnerLatch()
        XCTAssertEqual(plan(l).region(bar: 15, at: 60.0, latch: &latch)?.fill, 1)
        var edited = lane(one: [7], two: [7]); edited.fillLand = true; edited.fill2!.fillLand = false   // row 2 lit mid-region; fill 2 has no LAND
        let p = plan(edited)
        XCTAssertNil(p.region(bar: 16, at: 64.0, latch: &latch), "the next bar is no fill")
        XCTAssertEqual(p.region(bar: 15)?.land, false, "the lit cells alone would name fill 2, which does not land")
        XCTAssertEqual(p.regionPlayed(bar: 15, latch: latch)?.land, true, "LAND follows the fill that played the region (§2.6)")
        XCTAssertEqual(p.region(bar: 15, at: 63.0, latch: &latch)?.fill, 1, "a window walked again from the bar before finds the same answer")
        XCTAssertNil(p.region(bar: 16, at: 64.0, latch: &latch))
        latch.reset()
        XCTAssertEqual(p.regionPlayed(bar: 15, latch: latch)?.fill, 2, "after a transport edge the answer is the pure one")
    }

    // MARK: tests 13 and 14 (pure half) — the controls read and write the shown fill

    func testAnEditWrittenForFillOneRunsAgainstFillTwoAndLeavesFillOneAlone() {
        var l = lane(one: [3], two: [5])
        let before = l
        l.fillEditing(2) { $0.fillSpeed = 4; $0.fillOrder = .stutter; $0.fillBars = (0..<16).map { $0 == 1 }; $0.fillLand = true; $0.fillPoolLit = [true, true, false, false]; $0.fillDrumOrder = .alt }
        XCTAssertEqual(l.fill2?.fillSpeed, 4); XCTAssertEqual(l.fill2?.fillOrder, .stutter); XCTAssertEqual(l.fill2?.fillLand, true)
        XCTAssertEqual(l.fill2?.fillBars, (0..<16).map { $0 == 1 }); XCTAssertEqual(l.fill2?.fillPoolLit, [true, true, false, false]); XCTAssertEqual(l.fill2?.fillDrumOrder, .alt)
        var one = l; one.fill2 = before.fill2
        XCTAssertEqual(one, before, "fill 1 and everything else on the lane are untouched")
        // and the reverse
        let mid = l
        l.fillEditing(1) { $0.fillSpeed = 0; $0.fillBreak = true }
        XCTAssertEqual(l.fillSpeed, 0); XCTAssertEqual(l.fillBreak, true); XCTAssertEqual(l.fill2, mid.fill2)
        // a shared field written through fill 2's controls lands on the lane (FILL, LOOP, the pool's notes and sides, the LAND note)
        l.fillEditing(2) { $0.fillOn = false; $0.fillLoop = 16; $0.fillPool = [60, 61, 62, 63]; $0.fillPoolSource = [.drum, .drum, .kit, .kit]; $0.fillLandNote = 55; $0.fillLandSource = .drum; $0.gate = 0.25 }
        XCTAssertEqual(l.fillOn, false); XCTAssertEqual(l.fillLoop, 16); XCTAssertEqual(l.fillPool, [60, 61, 62, 63]); XCTAssertEqual(l.fillPoolSource, [.drum, .drum, .kit, .kit])
        XCTAssertEqual(l.fillLandNote, 55); XCTAssertEqual(l.fillLandSource, .drum); XCTAssertEqual(l.gate, 0.25); XCTAssertEqual(l.fill2, mid.fill2)
    }
    func testTheProjectionShowsFillTwoThroughFillOnesResolvers() {
        var l = lane(one: [3], two: [5])
        l.fill2!.fillSpeed = 9; l.fill2!.fillLength = 7; l.fill2!.fillRanks = 100; l.fill2!.fillSwell = -100; l.fill2!.fillRoll = 200; l.fill2!.fillChance = 33
        l.fill2!.fillShape = .shift; l.fill2!.fillPoolLit = [false, false, false, false]
        let p = l.fillProjected(2), f = l.fill2!
        XCTAssertEqual(p.fillBarsResolved, f.fillBarsResolved); XCTAssertEqual(p.fillSpeedResolved, f.fillSpeedResolved); XCTAssertEqual(p.fillLengthResolved, f.fillLengthResolved)
        XCTAssertEqual(p.fillRanksResolved, 7); XCTAssertEqual(f.fillRanksResolved, 7); XCTAssertEqual(f.fillSwellResolved, -3); XCTAssertEqual(f.fillRollResolved, 4)
        XCTAssertEqual(f.fillChanceResolved, 100, "a malformed value folds to the default, for fill 2 as for fill 1"); XCTAssertEqual(f.fillShapeResolved, .climb)
        XCTAssertEqual(f.fillPoolLitBits, 0x0F, "never all false, in either fill (§1.6)"); XCTAssertEqual(p.fillPoolLitBits, 0x0F)
        XCTAssertEqual(l.fillProjected(1), l)
        // before fill 2 exists the controls read what it would be created as
        let fresh = lane(one: [3])
        XCTAssertEqual(fresh.fillProjected(2).fillSpeedResolved, 3); XCTAssertFalse(fresh.fillProjected(2).fillAnyBarLit)
    }
    func testThePoolsLitSlotsAndLandArePerFillAndCannotBeEmptiedInEither() {
        var l = lane(one: [3], two: [5])
        l.fillPoolLit = [true, false, false, false]
        l.fillEditing(2) { $0.fillPoolLit = [false, true, false, false] }
        XCTAssertFalse(euclideousFillPoolToggle(&l, row: 0), "fill 1's only lit slot stays lit")
        var refused = true
        l.fillEditing(2) { refused = !euclideousFillPoolToggle(&$0, row: 1) }
        XCTAssertTrue(refused, "…and so does fill 2's"); XCTAssertEqual(l.fill2?.fillPoolLit, [false, true, false, false])
        l.fillEditing(2) { euclideousFillPoolToggle(&$0, row: 3); euclideousFillPoolToggle(&$0, row: 4) }   // light slot 4, LAND on — fill 2 only
        XCTAssertEqual(l.fill2?.fillPoolLitResolved, [false, true, false, true]); XCTAssertEqual(l.fill2?.fillLandResolved, true)
        XCTAssertEqual(l.fillPoolLitResolved, [true, false, false, false]); XCTAssertFalse(l.fillLandResolved)
        l.fillEditing(2) { euclideousFillPoolSetNote(&$0, row: 0, note: 61, kit: [36, 38, 42, 46, 49, 51, 45, 50]) }
        XCTAssertEqual(l.fillPool?[0], 61, "the pool's notes are one set, shared (§1.1)")
        let p = plan(l, isDrum: true)
        XCTAssertEqual(p.one.poolLit, 0b0001); XCTAssertEqual(p.two.poolLit, 0b1010)
        XCTAssertEqual(p.region(bar: 3)?.poolLit, 0b0001); XCTAssertEqual(p.region(bar: 5)?.poolLit, 0b1010); XCTAssertEqual(p.region(bar: 5)?.land, true)
    }

    // MARK: test 15 — the paths

    func testTheSnapshotBuilderCarriesTheSecondFill() {
        var m = Machine(machineID: "gold", type: .euclid)
        var lines = (0..<4).map { _ in EuclidLine(noteSel: .all) }
        lines[1].fillBars = (0..<16).map { $0 == 3 }; lines[1].fillSpeed = 3
        lines[1].fillCreate2(); lines[1].fill2!.fillBars = (0..<16).map { $0 == 7 }; lines[1].fill2!.fillSpeed = 4; lines[1].fill2!.fillPoolLit = [true, false, true, false]
        m.paramsA.euclidLines = lines
        let built = SnapshotBuilder.build(from: PluginState(machines: [m], scenes: [SceneState.empty()]))
        let out = built.machines.first { $0.a.euclidLines.count == 4 }?.a.euclidLines
        XCTAssertEqual(out?[1].fill2, lines[1].fill2, "a fresh-literal rebuild that forgot the field would reset it every render")
        XCTAssertNil(out?[0].fill2)
        XCTAssertEqual(out.map { EuclideousFillPlan(line: $0[1], originBeat: 0, beatsPerBar: 4, sub: 0.5).region(bar: 7)?.fill }, 2)
    }
    func testADocumentAScenesCaptureAndAnUndoSnapshotCarryTheSecondFill() throws {
        var doc = PluginState.makeInit()
        var lines = doc.euclideousLinesResolved
        lines[2] = lane(one: [3], two: [5, 7]); lines[2].fill2!.fillRoll = 2
        doc.euclideousLines = lines
        // the session and a user preset: the whole document through its codec
        let back = try JSONDecoder().decode(PluginState.self, from: JSONEncoder().encode(doc))
        XCTAssertEqual(back.euclideousLines?[2].fill2, lines[2].fill2)
        XCTAssertEqual(PresetStore.decode(try XCTUnwrap(PresetStore.encode(doc)))?.euclideousLines?[2].fill2, lines[2].fill2)
        // a scene: captured whole, loaded whole
        fourfoldCaptureScene(1, in: &doc)
        var changed = doc; changed.euclideousLines![2].fill2 = nil
        XCTAssertTrue(fourfoldLoadScene(1, in: &changed))
        XCTAssertEqual(changed.euclideousLines?[2].fill2, lines[2].fill2)
        // a new session has none
        XCTAssertNil(PluginState.makeInit().euclideousLinesResolved[2].fill2)
    }
}

/// Two crashes of the FILL engine as it stood before FILL TWO, found on 2026-12-20 by the first fuzz to draw fills at all (`PortsStressTests.testFillTwo…`). Both took the render thread down.
final class FillCrashRegressionTests: XCTestCase {
    private func region(_ l: EuclidLine, bar: Int) -> EuclideousFillRegion? { EuclideousFillPlan(line: l, originBeat: 0, beatsPerBar: 4, sub: 0.5).region(bar: bar) }
    private func lane(speed: UInt8, order: EuclideousFillOrder, rush: Bool, length: UInt8 = 0) -> EuclidLine {
        var l = EuclidLine(target: 0, pulses: 8, steps: 8, useRiff: true, riffOn: true, sourceMode: .midi)
        l.fillOn = true; l.fillBars = [Bool](repeating: true, count: 16); l.fillSpeed = speed; l.fillLength = length; l.fillOrder = order; l.fillCurve = rush ? .rush : .steady; l.fillHits = .all
        return l
    }
    /// ORDER SHUFFLE read its scratch at a negative index when a region sat at a negative host beat (a host count-in), where the loop seeds slots before the region's first.
    func testAShuffledSlotBeforeTheRegionsFirstDoesNotReadOutsideTheScratch() throws {
        let rg = try XCTUnwrap(region(lane(speed: 3, order: .shuffle, rush: false), bar: -4))
        var scratch = [Int](repeating: 0, count: euclideousFillReverseCap)
        let N = euclideousFillCount(rg, origin: 0, sub: 0.5)
        euclideousFillShuffle(lane: 0, bar: -4, count: N, into: &scratch)
        let j0 = euclideousFillFirstStep(rg, origin: 0, sub: 0.5)
        for k in [-9, -1, 0, N - 1, N, N + 40, 500] {
            let step = euclideousFillSourceStep(rg, origin: 0, sub: 0.5, count: N, slot: k, shuffle: scratch)
            XCTAssertTrue(step >= j0 && step < j0 + Int64(N), "slot \(k) plays a step of the region")
        }
    }
    /// RUSH with SPEED ×½ slows down: past the region's own span the curve has no root, and the slot one past the last came back NaN — the loop never saw the region end.
    func testASlowingRushHasAFiniteRisingHostBeatPastItsLastSlot() throws {
        for length in [UInt8(0), 1, 2] {
            for sub in [0.125, 0.25, 0.5, 1.0, 2.0, 3.0] {
                var l = lane(speed: 0, order: .fwd, rush: true, length: length)
                l.fillSpeed = 0
                let rg = try XCTUnwrap(EuclideousFillPlan(line: l, originBeat: 0, beatsPerBar: 4, sub: sub).region(bar: 1))
                let N = euclideousFillCount(rg, origin: 0, sub: sub)
                var last = -Double.infinity
                for k in 0...(N + 6) {
                    let t = euclideousFillSlotHostBeat(rg, origin: 0, sub: sub, slot: k)
                    XCTAssertTrue(t.isFinite, "length \(length) sub \(sub) slot \(k) of \(N)"); XCTAssertGreaterThan(t, last); last = t
                    if k >= N { XCTAssertGreaterThanOrEqual(t, rg.E - 1e-9, "a slot past the last is at or past the region's end") }
                    XCTAssertTrue(euclideousFillStepHostLength(rg, origin: 0, sub: sub, slot: k).isFinite)
                }
            }
        }
    }
    /// …and through the Router: neither document may crash, at a negative host position or a positive one.
    func testNeitherCrashesTheRouter() {
        for l in [lane(speed: 3, order: .shuffle, rush: false), lane(speed: 0, order: .fwd, rush: true, length: 2), lane(speed: 0, order: .shuffle, rush: true)] {
            var line = l; line.rate = .r1_8; line.gate = 0.5; line.velocityAbsolute = 90; line.litNotes = 0; line.notesOn = false
            var c = Machine(machineID: "gold", type: .euclid)
            c.paramsA.euclideousRiff = EuclideousRiff(steps: 8, ranks: [1, 2, 3, 4, 5, 6, 7, 8])
            c.paramsA.euclidLines = [line] + (1..<4).map { _ in EuclidLine(enabled: false) }
            var sc = SceneState.empty(); sc.stepRate = .r1_8; sc.cells[0][Snap.euclideousRow] = Cell(machineID: "gold", buses: [.a])
            var st = PluginState(machines: machineIDs.map { $0 == "gold" ? c : Machine(machineID: $0, type: .arp) }, scenes: [sc])
            st.euclideousNoteSource = .midi
            let box = SnapshotBuilder.build(from: st)
            final class Sink: MIDIEmitter { var n = 0; func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { n += 1 } }
            let e = Sink(); let router = Router(); var diag = KernelDiag(); let np = NotePool(); np.noteOn(60, velocity: 100, channel: 0)
            var ts = -16.0 * 24_000
            while ts < 16.0 * 24_000 {
                router.process(box: box, pool: np, playing: true, beatPos: ts / 24_000, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: 512, forceColumn: 0, out: e, diag: &diag)
                ts += 512
            }
            router.process(box: box, pool: np, playing: false, beatPos: ts / 24_000, tempo: 120, sampleRate: 48_000, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
            XCTAssertGreaterThan(e.n, 0)
        }
    }
}
