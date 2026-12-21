//  FourfoldSeqModeTests.swift
//  SEQ MODE (Docs/ferry-seq-mode.md, amendment 1) §5 — a row's PLAY states and outputs: the model, the one write a row start makes, the baseline, capture, and what an undo step carries.
//  Test numbers are the ferry's §9 and the amendment's §E. The halves that need the real audio unit are in the no-page test host (`run.sh --seq`).

import XCTest

final class FourfoldSeqModeTests: XCTestCase {
    /// Four melodic lanes: every riff on; lanes 1–3 with a stack note lit and the stack on; lane 4's stack on with NO note lit. Captured into slots 0 and 1 (slot 1 differs in key).
    private func session() -> PluginState {
        var d = FourfoldScenesTests.fresh()
        var lines = d.euclideousLinesResolved
        for i in lines.indices {
            lines[i].laneMode = .melodic; lines[i].riffOn = true; lines[i].notesOn = true; lines[i].riffOutMask = nil; lines[i].notesOutMask = nil; lines[i].enabled = true
            lines[i].litNotes = i < 3 ? 0b0000_0101 : 0; lines[i].topLit = false; lines[i].top2Lit = false
        }
        d.euclideousLines = lines
        fourfoldCaptureScene(0, in: &d)
        d.euclideousKeyRoot = 7
        fourfoldCaptureScene(1, in: &d)
        return d
    }
    private func row(_ scene: Int, _ edit: (inout FourfoldSeqPlay) -> Void = { _ in }) -> FourfoldSeqBox { var b = FourfoldSeqBox(scene: scene); edit(&b.play); return b }
    /// Lane 1's RIFF off, lane 2's STACK routed to B and C (the ferry's test 7).
    private func test7(_ p: inout FourfoldSeqPlay) { p.setPlays(0, false); p.setMask(3, 0b0110) }
    private func start(_ box: FourfoldSeqBox, in d: inout PluginState) { let f = fourfoldSeqRowFields(box, bank: d.fourfoldScenesResolved)!; f.apply(to: &d); d.fourfoldActiveScene = box.scene }

    private static func snap(_ d: PluginState) -> EuclideousUndoSnapshot {
        EuclideousUndoSnapshot(lines: d.euclideousLinesResolved, riff: d.euclideousRiffResolved, resetSpanBars: 0, keyRoot: d.euclideousKeyRootResolved, keyType: d.euclideousKeyTypeResolved,
                               chordSets: d.euclideousChordSetsResolved, activeChordSet: d.activeChordSetResolved, noteSource: d.euclideousNoteSourceResolved, sourcePlan: d.euclideousSourcePlan,
                               riffs: d.riffsResolved, activeRiff: d.activeRiffResolved, lanesSeq: EuclideousLanesSeq(), riffsSeq: EuclideousRiffsSeq(),
                               emitterRatchets: d.euclideousEmitterRatchetsResolved, emitterCCs: d.euclideousEmitterCCsResolved, outputMutes: d.euclideousOutputMutesResolved,
                               riffPoly: d.riffPolyResolved, polyRiff: d.polyRiff, stackMaster: d.stackMasterResolved, gridChance: d.euclideousGridChanceResolved, gateGrid: d.gateGridResolved, minNoteMs: d.minNoteMsResolved,
                               velocityGrid: d.velocityGridResolved, allChain: d.allChainResolved)
    }

    // MARK: the model

    /// Test 15 and §5.9: a row saved before this decodes with every override none, and saves exactly as it did; overrides survive a save.
    func testOldRowsDecodeWithNoOverridesAndNewOnesRoundTrip() throws {
        let old = #"[{"scene":2,"bars":8,"next":0},{}]"#.data(using: .utf8)!
        let b = try JSONDecoder().decode(FourfoldSeqBoxes.self, from: old)
        XCTAssertEqual(b[0], FourfoldSeqBox(scene: 2, bars: 8, next: 0)); XCTAssertTrue(b[0]!.play.isNone)
        let enc = JSONEncoder(); enc.outputFormatting = [.sortedKeys]
        XCTAssertFalse(String(data: try enc.encode(b), encoding: .utf8)!.contains("play"), "a row with no overrides saves no new key")
        var n = FourfoldSeqBoxes(); n[3] = row(5, test7)
        let back = try JSONDecoder().decode(FourfoldSeqBoxes.self, from: try enc.encode(n))
        XCTAssertEqual(back, n); XCTAssertEqual(back[3]?.play.plays(0), false); XCTAssertEqual(back[3]?.play.mask(3), 0b0110); XCTAssertNil(back[3]?.play.plays(1)); XCTAssertNil(back[3]?.play.mask(0))
        // unreadable values are none, never a failed decode
        let bad = #"[{"scene":1,"play":[9,1,"x"],"outs":"none"}]"#.data(using: .utf8)!
        XCTAssertTrue(try JSONDecoder().decode(FourfoldSeqBoxes.self, from: bad)[0]!.play.isNone)
        let part = #"[{"scene":1,"play":[9,1],"outs":[200,3]}]"#.data(using: .utf8)!
        let p = try JSONDecoder().decode(FourfoldSeqBoxes.self, from: part)[0]!.play
        XCTAssertNil(p.plays(0)); XCTAssertEqual(p.plays(1), true); XCTAssertNil(p.mask(0)); XCTAssertEqual(p.mask(1), 3)
    }
    /// The whole document: the baseline field is saved, and absent when nothing is in force.
    func testTheBaselineIsSavedWithTheSession() throws {
        var d = session(); start(row(0, test7), in: &d)
        let back = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d))))
        XCTAssertEqual(back.fourfoldSeqBaseResolved, d.fourfoldSeqBaseResolved); XCTAssertNotNil(back.fourfoldSeqBaseResolved)
        XCTAssertFalse(fourfoldSceneEdited(document: back), "a session saved mid-row does not reopen edited")
        var plain = session(); start(row(0), in: &plain)
        XCTAssertNil(plain.fourfoldSeqBase)
    }

    // MARK: tests 7–9, 12: the row start, the baseline, a live press

    /// Test 7 (pure half): the row's values are in the one set of fields the load writes; the "edited" dot is off.
    func testARowStartWritesItsSwitchesInTheSameLoad() {
        var d = session()
        let f = fourfoldSeqRowFields(row(0, test7), bank: d.fourfoldScenesResolved)!
        XCTAssertEqual(f.lines[0].riffOn, false); XCTAssertEqual(f.lines[1].notesOutMaskResolved(lane: 1), 0b0110)
        XCTAssertEqual(f.lines[1].riffOnResolved, true); XCTAssertEqual(f.lines[0].riffOutMaskResolved(lane: 0), 0b0001, "a part with no override keeps the scene's value")
        start(row(0, test7), in: &d)
        XCTAssertEqual(d.euclideousLinesResolved[0].riffOnResolved, false); XCTAssertEqual(d.euclideousLinesResolved[1].notesOutMaskResolved(lane: 1), 0b0110)
        XCTAssertFalse(fourfoldSceneEdited(document: d), "what a row start loaded is the baseline (§5.4)")
        XCTAssertEqual(d.fourfoldSceneBaseline?.lines[0].riffOn, false)
    }
    /// Test 8: the following row, with no overrides, loads its scene's own values, and nothing stays in force.
    func testTheNextRowLoadsItsScenesOwnValues() {
        var d = session(); start(row(0, test7), in: &d); start(row(1), in: &d)
        XCTAssertEqual(d.euclideousLinesResolved[0].riffOnResolved, true); XCTAssertEqual(d.euclideousLinesResolved[1].notesOutMaskResolved(lane: 1), 0b0010)
        XCTAssertNil(d.fourfoldSeqBase); XCTAssertFalse(fourfoldSceneEdited(document: d))
        // a scene loaded by hand carries none either (§5.8)
        start(row(0, test7), in: &d); fourfoldLoadScene(0, in: &d)
        XCTAssertNil(d.fourfoldSeqBase); XCTAssertEqual(d.euclideousLinesResolved[0].riffOnResolved, true); XCTAssertFalse(fourfoldSceneEdited(document: d))
    }
    /// Test 9 (pure half): a press on the lane's own button during the row is a live change — the dot lights, the row's stored value is untouched, and the baseline REVERT returns to still has it off.
    func testALivePressIsAnEditOfTheBaseline() {
        var d = session(); var boxes = FourfoldSeqBoxes(); boxes[0] = row(0, test7); d.fourfoldSeqBoxes = boxes
        start(boxes[0]!, in: &d)
        var lines = d.euclideousLinesResolved; lines[0].riffOn = true; d.euclideousLines = lines
        XCTAssertTrue(fourfoldSceneEdited(document: d)); XCTAssertEqual(d.fourfoldSeqBoxesResolved[0]?.play.plays(0), false)
        let back = d.fourfoldSceneBaseline!; back.apply(to: &d)
        XCTAssertEqual(d.euclideousLinesResolved[0].riffOnResolved, false); XCTAssertFalse(fourfoldSceneEdited(document: d))
    }
    /// Test 12: a tap to the scene's own value stores none, and a re-captured scene then shows through in the row.
    func testNoneFollowsTheScene() {
        var d = session(); let scene = d.fourfoldScenesResolved[0]!
        var p = FourfoldSeqPlay()
        p = p.playTapped(4, scene: scene.lines[2])!; XCTAssertEqual(p.plays(4), false)
        p = p.playTapped(4, scene: scene.lines[2])!; XCTAssertNil(p.plays(4)); XCTAssertTrue(p.isNone, "a value that matches the scene's is stored as none")
        p = p.outTapped(4, output: 0, scene: scene.lines[2]); XCTAssertEqual(p.mask(4), 0b0101)
        p = p.outTapped(4, output: 0, scene: scene.lines[2]); XCTAssertNil(p.mask(4))
        p = p.outTapped(4, output: 2, scene: scene.lines[2]); XCTAssertEqual(p.mask(4), 0, "all off is allowed, as on the lane (§5.7)")
        // the scene is captured again with lane 3's riff off: a row with none follows it
        fourfoldLoadScene(0, in: &d)
        var lines = d.euclideousLinesResolved; lines[2].riffOn = false; d.euclideousLines = lines; fourfoldCaptureScene(0, in: &d)
        XCTAssertEqual(fourfoldSeqRowFields(row(0), bank: d.fourfoldScenesResolved)!.lines[2].riffOnResolved, false)
        XCTAssertEqual(FourfoldSeqPlay().rowPlays(4, scene: d.fourfoldScenesResolved[0]!.lines[2]), false)
    }

    // MARK: test 20 (amendment 1 A2): what a row's PLAY may do

    func testARowsPlayWritesItsFlagAndNothingElse() {
        let d = session(); let scene = d.fourfoldScenesResolved[0]!
        // lane 4's STACK has no note lit: the tap does nothing and stores nothing
        XCTAssertFalse(fourfoldSeqPartCanPlay(scene.lines[3], second: true)); XCTAssertNil(FourfoldSeqPlay().playTapped(7, scene: scene.lines[3]))
        XCTAssertFalse(FourfoldSeqPlay().rowPlays(7, scene: scene.lines[3]))
        // a KIT with no second drum the same
        var drum = scene.lines[0]; drum.laneMode = .drum; drum.swapOn = false; drum.notesOn = true
        XCTAssertFalse(fourfoldSeqPartPlays(drum, second: true)); XCTAssertNil(FourfoldSeqPlay().playTapped(1, scene: drum))
        drum.swapOn = true
        XCTAssertTrue(fourfoldSeqPartPlays(drum, second: true)); XCTAssertEqual(FourfoldSeqPlay().playTapped(1, scene: drum)?.plays(1), false)
        // every override "on" at once: no note is lit, no second drum is made, no lane is started
        var lines = scene.lines
        for i in lines.indices { lines[i].riffOn = false; lines[i].notesOn = false; lines[i].enabled = false; lines[i].swapOn = nil }
        var all = FourfoldSeqPlay(); for part in 0..<8 { all.setPlays(part, true) }
        let out = all.applied(to: lines)
        for i in out.indices {
            XCTAssertEqual(out[i].riffOn, true); XCTAssertEqual(out[i].notesOn, true)
            XCTAssertEqual(out[i].litNotes, lines[i].litNotes); XCTAssertNil(out[i].swapOn); XCTAssertEqual(out[i].enabled, false, "a row start never writes the MIX panel's lane PLAY")
            var a = out[i], b = lines[i]; a.riffOn = nil; a.notesOn = nil; b.riffOn = nil; b.notesOn = nil
            XCTAssertEqual(a, b, "nothing but the two flags moved on lane \(i + 1)")
        }
        XCTAssertFalse(all.rowPlays(7, scene: scene.lines[3]), "on, over a stack with nothing lit, still reads off")
    }
    /// §5.6 as amended: the inspector's tap on the PLAYING row writes the changed parts live, and a part turned on starts its lane; a part turned off, or a mask, starts nothing.
    func testTheLiveWriteOfATap() {
        let d = session(); let scene = d.fourfoldScenesResolved[0]!.lines
        var live = scene; for i in live.indices { live[i].enabled = false }
        var off = FourfoldSeqPlay(); off.setPlays(2, false)
        var out = fourfoldSeqPlayWritten(off, was: FourfoldSeqPlay(), scene: scene, onto: live)
        XCTAssertEqual(out[1].riffOn, false); XCTAssertEqual(out[1].enabled, false); XCTAssertEqual(out[0], live[0])
        out = fourfoldSeqPlayWritten(FourfoldSeqPlay(), was: off, scene: scene, onto: out)
        XCTAssertEqual(out[1].riffOnResolved, true); XCTAssertEqual(out[1].enabled, true, "turned on from the inspector: the lane starts, as from the card's button")
        XCTAssertEqual(fourfoldSeqPlayWritten(FourfoldSeqPlay(), was: off, scene: scene, onto: live, starts: false)[1].enabled, false)
        var m = FourfoldSeqPlay(); m.setMask(5, 0b1000)
        out = fourfoldSeqPlayWritten(m, was: FourfoldSeqPlay(), scene: scene, onto: live)
        XCTAssertEqual(out[2].notesOutMask, 0b1000); XCTAssertEqual(out[2].enabled, false)
        var own = FourfoldSeqPlay(); own.setMask(5, 0b0100)                                  // lane 3's own output, set as an override over a scene that routes elsewhere
        var routed = scene; routed[2].notesOutMask = 0b0001
        XCTAssertNil(fourfoldSeqPlayWritten(own, was: FourfoldSeqPlay(), scene: routed, onto: routed)[2].notesOutMask, "the lane's own output is stored as no mask")
        XCTAssertEqual(fourfoldSeqPlayWritten(FourfoldSeqPlay(), was: own, scene: routed, onto: live)[2].notesOutMask, 0b0001, "none again: the scene's own mask")
    }

    // MARK: test 21 (A3): capture during a row with overrides

    func testACaptureKeepsTheScenesOwnValueForARowsUntouchedSwitches() {
        for target in [0, 9] {                                                              // the row's own slot, and an empty one
            var d = session(); start(row(0) { $0.setPlays(0, false); $0.setMask(2, 0b1000) }, in: &d)
            var lines = d.euclideousLinesResolved; lines[2].rate = .r1_8; d.euclideousLines = lines      // lane 3's rate, by hand
            XCTAssertTrue(fourfoldSceneEdited(document: d))
            fourfoldCaptureScene(target, in: &d)
            let s = d.fourfoldScenesResolved[target]!
            XCTAssertEqual(s.lines[0].riffOnResolved, true, "slot \(target): the row's switch is not baked into the scene")
            XCTAssertEqual(s.lines[1].riffOutMaskResolved(lane: 1), 0b0010); XCTAssertEqual(s.lines[2].rate, .r1_8, "the hand's edit is captured")
            XCTAssertNil(s.seqBase, "a slot never holds a baseline")
            XCTAssertEqual(d.euclideousLinesResolved[0].riffOnResolved, false, "what sounds does not change"); XCTAssertEqual(d.fourfoldActiveScene, target)
            XCTAssertFalse(fourfoldSceneEdited(document: d), "the row's switches stay in force over the captured scene")
        }
        // a switch the row set and the hand then changed is captured as it sounds, and is in force no longer
        var d = session(); start(row(0) { $0.setPlays(0, false); $0.setMask(2, 0b1000) }, in: &d)
        var lines = d.euclideousLinesResolved; lines[0].riffOn = true; lines[1].riffOutMask = 0b0001; d.euclideousLines = lines
        fourfoldCaptureScene(0, in: &d)
        XCTAssertEqual(d.fourfoldScenesResolved[0]!.lines[0].riffOnResolved, true); XCTAssertEqual(d.fourfoldScenesResolved[0]!.lines[1].riffOutMaskResolved(lane: 1), 0b0001)
        XCTAssertNil(d.fourfoldSeqBase); XCTAssertFalse(fourfoldSceneEdited(document: d))
    }

    // MARK: test 22 (A4), and what moves with a row

    func testANewSceneClearsARowsOverrides() {
        var b = FourfoldSeqBoxes(); b[2] = row(0, test7)
        XCTAssertFalse(fourfoldSeqApply(.scene(box: 2, slot: 0), to: &b), "the same scene again changes nothing"); XCTAssertFalse(b[2]!.play.isNone)
        let before = b
        XCTAssertTrue(fourfoldSeqApply(.scene(box: 2, slot: 1), to: &b)); XCTAssertEqual(b[2], FourfoldSeqBox(scene: 1))
        XCTAssertNotEqual(before, b); XCTAssertEqual(before[2]?.play.plays(0), false, "the step's rows hold the overrides, so one undo restores both")
        var p = FourfoldSeqPlay(); p.setPlays(6, false)
        XCTAssertTrue(fourfoldSeqApply(.play(box: 2, p), to: &b)); XCTAssertEqual(b[2]?.play, p)
        XCTAssertFalse(fourfoldSeqApply(.play(box: 2, p), to: &b)); XCTAssertFalse(fourfoldSeqApply(.play(box: 5, p), to: &b), "an empty row has none")
    }
    /// §5.8: insert, remove and clear move or drop the overrides with their row.
    func testOverridesMoveWithTheirRow() {
        var b = FourfoldSeqBoxes(); b[0] = row(0); b[1] = row(1, test7); b[2] = row(0)
        let ins = fourfoldSeqMoved(b, by: .insert(0))!
        XCTAssertNil(ins[0]); XCTAssertEqual(ins[2]?.play, b[1]?.play); XCTAssertTrue(ins[1]!.play.isNone)
        let rem = fourfoldSeqMoved(b, by: .remove(0))!
        XCTAssertEqual(rem[0]?.play, b[1]?.play); XCTAssertTrue(rem[1]!.play.isNone)
        XCTAssertTrue(fourfoldSeqApply(.clear(box: 1), to: &b)); XCTAssertNil(b[1])
        XCTAssertTrue(fourfoldSeqTestBoxes(filled: [true, true]).isEmpty == false); XCTAssertTrue(fourfoldSeqTestBoxes(filled: [true, true])[0]!.play.isNone, "BUILD writes rows with none")
    }

    // MARK: §6, the smaller version (amendment 1 A6): a lane taken FROM another scene — tests 24 to 26

    /// Scene 3 (slot 2): as scene 1 but a different key, and lane 2 with its own rhythm, its riff routed to D and its stack off.
    private func sessionWithThree() -> PluginState {
        var d = session()
        fourfoldLoadScene(0, in: &d)
        var lines = d.euclideousLinesResolved; lines[1].steps = 13; lines[1].pulses = 5; lines[1].riffOutMask = 0b1000; lines[1].notesOn = false; lines[1].enabled = false; d.euclideousLines = lines
        d.euclideousKeyRoot = 3
        fourfoldCaptureScene(2, in: &d)
        fourfoldLoadScene(0, in: &d)
        var live = d.euclideousLinesResolved; live[1].enabled = true; d.euclideousLines = live       // the MIX lane PLAY is not a scene field: it stays the live lane's
        return d
    }
    /// Test 24: a row on scene 1 with lane 2 from scene 3 starts — lane 2's lane fields are scene 3's, the other lanes and the riff, key and chord grids are scene 1's, in the one load; the
    /// "edited" dot is off, and the baseline REVERT returns to is this state.
    func testARowTakesALaneFromAnotherScene() {
        var d = sessionWithThree(); let bank = d.fourfoldScenesResolved
        var box = FourfoldSeqBox(scene: 0); box.from = FourfoldSeqFrom(lane: 1, slot: 2)
        let f = fourfoldSeqRowFields(box, bank: bank)!
        XCTAssertEqual(f.lines[1], bank[2]!.lines[1]); for l in [0, 2, 3] { XCTAssertEqual(f.lines[l], bank[0]!.lines[l], "lane \(l + 1) is the row's own") }
        XCTAssertEqual(f.keyRoot, bank[0]!.keyRoot); XCTAssertEqual(f.riff, bank[0]!.riff); XCTAssertEqual(f.chords, bank[0]!.chords); XCTAssertEqual(f.gridChance, bank[0]!.gridChance)
        XCTAssertEqual(f.seqBaseFrom, box.from); XCTAssertNil(f.seqBase)
        f.apply(to: &d); d.fourfoldActiveScene = 0
        XCTAssertEqual(d.euclideousLinesResolved[1].steps, 13); XCTAssertEqual(d.euclideousLinesResolved[1].riffOutMaskResolved(lane: 1), 0b1000)
        XCTAssertEqual(d.euclideousLinesResolved[1].enabledResolved, true, "every scene field that belongs to the lane, and nothing else: the MIX lane PLAY stays the live lane's")
        XCTAssertEqual(d.euclideousKeyRootResolved, bank[0]!.keyRoot ?? 0); XCTAssertFalse(fourfoldSceneEdited(document: d), "what the row start loaded is the baseline")
        var lines = d.euclideousLinesResolved; lines[1].steps = 7; d.euclideousLines = lines
        XCTAssertTrue(fourfoldSceneEdited(document: d)); d.fourfoldSceneBaseline!.apply(to: &d)
        XCTAssertEqual(d.euclideousLinesResolved[1].steps, 13, "REVERT returns to the borrowed lane"); XCTAssertFalse(fourfoldSceneEdited(document: d))
        // the next row, and a hand load, take nothing
        fourfoldSeqRowFields(FourfoldSeqBox(scene: 0), bank: bank)!.apply(to: &d); XCTAssertNil(d.fourfoldSeqBaseFrom); XCTAssertEqual(d.euclideousLinesResolved[1], bank[0]!.lines[1]); XCTAssertFalse(fourfoldSceneEdited(document: d))
        // a save keeps the row's FROM and the baseline
        var boxes = FourfoldSeqBoxes(); boxes[4] = box; d.fourfoldSeqBoxes = boxes; f.apply(to: &d)
        let back = PresetStore.decode(PresetStore.encode(d)!)!
        XCTAssertEqual(back.fourfoldSeqBoxesResolved[4]?.from, box.from); XCTAssertEqual(back.fourfoldSeqBaseFromResolved, box.from); XCTAssertFalse(fourfoldSceneEdited(document: back))
        let bad = try! JSONDecoder().decode(FourfoldSeqBoxes.self, from: #"[{"scene":1,"fromLane":9,"fromSlot":2},{"scene":1,"fromLane":1,"fromSlot":1},{"scene":1,"fromLane":"x"}]"#.data(using: .utf8)!)
        XCTAssertNil(bad[0]?.from); XCTAssertNil(bad[1]?.from, "the row's own scene is no FROM"); XCTAssertNil(bad[2]?.from)
    }
    /// Test 25: a second lane replaces the first; the row's own scene clears it; an empty source slot at the row's start plays the row's own lane. Amendment A4: a new scene keeps the FROM,
    /// unless it is the FROM's source.
    func testTheRulesOfFrom() {
        let d = sessionWithThree(); let bank = d.fourfoldScenesResolved
        var b = FourfoldSeqBoxes(); b[0] = FourfoldSeqBox(scene: 0)
        XCTAssertTrue(fourfoldSeqApply(.from(box: 0, lane: 1, slot: 2), to: &b)); XCTAssertEqual(b[0]?.from, FourfoldSeqFrom(lane: 1, slot: 2))
        XCTAssertTrue(fourfoldSeqApply(.from(box: 0, lane: 2, slot: 1), to: &b)); XCTAssertEqual(b[0]?.from, FourfoldSeqFrom(lane: 2, slot: 1), "one FROM a row: lane 3 replaces lane 2's")
        XCTAssertFalse(fourfoldSeqApply(.from(box: 0, lane: 1, slot: 0), to: &b), "the row's own scene, for a lane that takes nothing, changes nothing")
        XCTAssertTrue(fourfoldSeqApply(.from(box: 0, lane: 2, slot: 0), to: &b)); XCTAssertNil(b[0]?.from, "the row's own scene clears it")
        XCTAssertFalse(fourfoldSeqApply(.from(box: 3, lane: 0, slot: 1), to: &b), "an empty row takes nothing")
        // an empty source slot: the row plays its own lane, and nothing is in force
        var gone = FourfoldSeqBox(scene: 0); gone.from = FourfoldSeqFrom(lane: 1, slot: 9)
        XCTAssertNil(fourfoldSeqFromNow(gone, bank: bank)); let f = fourfoldSeqRowFields(gone, bank: bank)!
        XCTAssertEqual(f.lines, bank[0]!.lines); XCTAssertNil(f.seqBaseFrom)
        // A4
        _ = fourfoldSeqApply(.from(box: 0, lane: 1, slot: 2), to: &b); var p = FourfoldSeqPlay(); p.setPlays(2, false); _ = fourfoldSeqApply(.play(box: 0, p), to: &b)
        XCTAssertTrue(fourfoldSeqApply(.scene(box: 0, slot: 1), to: &b)); XCTAssertEqual(b[0]?.from, FourfoldSeqFrom(lane: 1, slot: 2), "a new scene keeps the FROM"); XCTAssertTrue(b[0]!.play.isNone, "…and clears the overrides")
        XCTAssertTrue(fourfoldSeqApply(.scene(box: 0, slot: 2), to: &b)); XCTAssertNil(b[0]?.from, "…unless the new scene is the FROM's source")
        // rows that move take their FROM with them
        var m = FourfoldSeqBoxes(); m[0] = FourfoldSeqBox(scene: 1); m[1] = gone
        XCTAssertEqual(fourfoldSeqMoved(m, by: .insert(0))![2]?.from, gone.from)
    }
    /// Test 26 and §6.5: the row's overrides apply on top of the borrowed lane's values, and a token's dot then marks the SOURCE scene's outputs. A capture during such a row saves what
    /// sounds, the borrowed lane included, with the row's switches left out as before.
    func testFromWithOverridesAndCapture() {
        var d = sessionWithThree(); let bank = d.fourfoldScenesResolved
        var box = FourfoldSeqBox(scene: 0); box.from = FourfoldSeqFrom(lane: 1, slot: 2); box.play.setPlays(2, false); box.play.setMask(2, 0b0001)
        let f = fourfoldSeqRowFields(box, bank: bank)!
        XCTAssertEqual(f.lines[1].riffOnResolved, false, "PLAY off for lane 2's first part leaves it off at the row's start"); XCTAssertEqual(f.lines[1].riffOutMaskResolved(lane: 1), 0b0001); XCTAssertEqual(f.lines[1].steps, 13)
        let look = FourfoldSeqTabState.parts(box, bank: bank)!
        XCTAssertEqual(look.parts[2].sceneMask, 0b1000, "the dot marks the source scene's output"); XCTAssertEqual(look.parts[2].mask, 0b0001); XCTAssertFalse(look.parts[2].plays)
        XCTAssertFalse(look.parts[3].plays, "the borrowed lane's STACK is off, as in its own scene"); XCTAssertTrue(FourfoldSeqTabState.parts(FourfoldSeqBox(scene: 0), bank: bank)!.parts[3].plays)
        var boxes = FourfoldSeqBoxes(); boxes[0] = box; d.fourfoldSeqBoxes = boxes
        let state = FourfoldSeqTabState(document: d)
        XCTAssertEqual(state.boxes[0].from, box.from); XCTAssertEqual(FourfoldSeqModeText.fromSlot(state.boxes[0], lane: 1), 2); XCTAssertEqual(FourfoldSeqModeText.fromSlot(state.boxes[0], lane: 0), 0, "a lane with no FROM shows the row's own scene")
        XCTAssertEqual(FourfoldSeqModeAX.from(lane: 1), "Lane 2 from"); XCTAssertEqual(FourfoldSeqModeAX.fromValue(state.boxes[0], lane: 1), "scene 3"); XCTAssertEqual(FourfoldSeqModeAX.fromValue(state.boxes[0], lane: 0), "this scene")
        // capture into an empty slot while the row plays
        f.apply(to: &d); d.fourfoldActiveScene = 0
        XCTAssertFalse(fourfoldSceneEdited(document: d))
        fourfoldCaptureScene(9, in: &d)
        let s = d.fourfoldScenesResolved[9]!
        XCTAssertEqual(s.lines[1].steps, 13, "the borrowed lane is saved: it is what sounds"); XCTAssertEqual(s.lines[1].riffOnResolved, true, "…with the row's switch left out: the SOURCE lane's own value")
        XCTAssertEqual(s.lines[1].riffOutMaskResolved(lane: 1), 0b1000); XCTAssertNil(s.seqBaseFrom); XCTAssertNil(d.fourfoldSeqBaseFrom, "the lane is the captured scene's own now")
        XCTAssertEqual(d.fourfoldSeqBaseResolved, box.play, "the row's switches stay in force"); XCTAssertFalse(fourfoldSceneEdited(document: d)); XCTAssertEqual(d.euclideousLinesResolved[1].riffOnResolved, false)
        // an undo step carries the borrowed lane's baseline too
        var e = sessionWithThree(); fourfoldSeqRowFields(box, bank: bank)!.apply(to: &e); e.fourfoldActiveScene = 0
        let step = FourfoldSceneStep(document: e, preset: false); XCTAssertEqual(step.baseFrom, box.from)
        fourfoldLoadScene(1, in: &e); XCTAssertNil(e.fourfoldSeqBaseFrom); step.apply(to: &e); XCTAssertEqual(e.fourfoldSeqBaseFrom, box.from)
    }

    // MARK: review 2026-12-21

    /// §5.6 with §6.5: an inspector tap on a lane taken FROM another scene is worked out against the row as it will play — the value the inspector draws — not against the row's plain scene.
    func testAnInspectorTapOnABorrowedLaneReadsTheRowAsItPlays() {
        let d = sessionWithThree(); let bank = d.fourfoldScenesResolved
        var box = FourfoldSeqBox(scene: 0); box.from = FourfoldSeqFrom(lane: 1, slot: 2)
        XCTAssertFalse(FourfoldSeqTabState.parts(box, bank: bank)!.parts[3].plays, "the borrowed lane's STACK shows off (it is on in the row's own scene)")
        let on = fourfoldSeqPartTapped(box, bank: bank, part: 3)!
        XCTAssertEqual(on.plays(3), true, "the tap turns it ON"); box.play = on
        XCTAssertTrue(FourfoldSeqTabState.parts(box, bank: bank)!.parts[3].plays)
        let off = fourfoldSeqPartTapped(box, bank: bank, part: 3)!
        XCTAssertTrue(off.isNone, "…and a second tap is the borrowed lane's own value again: stored as none"); box.play = off
        // a token: the borrowed lane's RIFF goes to D; a tap on A gives A + D (from the row's own lane it would have been A + B)
        let out = fourfoldSeqPartTapped(box, bank: bank, part: 2, output: 0)!
        XCTAssertEqual(out.mask(2), 0b1001); box.play = out
        XCTAssertTrue(fourfoldSeqPartTapped(box, bank: bank, part: 2, output: 0)!.isNone, "the same token again: the source's own mask, stored as none")
        // with no FROM it is the row's scene, as before
        let plain = FourfoldSeqBox(scene: 0)
        XCTAssertEqual(fourfoldSeqPartTapped(plain, bank: bank, part: 3)?.plays(3), false); XCTAssertEqual(fourfoldSeqPartTapped(plain, bank: bank, part: 2, output: 0)?.mask(2), 0b0011)
        XCTAssertNil(fourfoldSeqPartTapped(plain, bank: bank, part: 7), "lane 4's STACK has no note lit: nothing to turn on (A2)")
        XCTAssertNil(fourfoldSeqPartTapped(FourfoldSeqBox(scene: 12), bank: bank, part: 0), "an empty slot"); XCTAssertNil(fourfoldSeqPartTapped(plain, bank: bank, part: 8))
    }
    /// The one write of a loaded row's changes onto the lanes (`fourfoldSeqRowFollowed`): the parts that changed, part by part in the baseline; nothing when the document already holds it.
    func testTheOneWriteOfALoadedRowsChanges() {
        var d = session(); let b = row(0, test7); start(b, in: &d)
        var b2 = b; b2.play.setPlays(4, false)
        XCTAssertTrue(fourfoldSeqRowFollowed(&d, box: b2, wasPlay: b.play, wasFrom: nil, starts: false))
        XCTAssertEqual(d.euclideousLinesResolved[2].riffOnResolved, false); XCTAssertEqual(d.fourfoldSeqBaseResolved, b2.play); XCTAssertFalse(fourfoldSceneEdited(document: d))
        XCTAssertFalse(fourfoldSeqRowFollowed(&d, box: b2, wasPlay: b.play, wasFrom: nil, starts: false), "a second time there is nothing to write")
        // back again (an undo): the lane takes the scene's own value and the baseline loses the part
        XCTAssertTrue(fourfoldSeqRowFollowed(&d, box: b, wasPlay: b2.play, wasFrom: nil, starts: false))
        XCTAssertEqual(d.euclideousLinesResolved[2].riffOnResolved, true); XCTAssertEqual(d.fourfoldSeqBaseResolved, b.play); XCTAssertFalse(fourfoldSceneEdited(document: d))
        // another scene is the active one: this row is not the one loaded
        var other = d; other.fourfoldActiveScene = 1
        XCTAssertFalse(fourfoldSeqRowFollowed(&other, box: b2, wasPlay: b.play, wasFrom: nil, starts: false)); XCTAssertEqual(other.euclideousLinesResolved, d.euclideousLinesResolved)
        // `starts`: a part turned on also starts its lane — an inspector tap on the playing row only
        var stopped = d; var lines = stopped.euclideousLinesResolved; lines[0].enabled = false; stopped.euclideousLines = lines
        var on = b; on.play.setPlays(0, nil)
        var quiet = stopped; XCTAssertTrue(fourfoldSeqRowFollowed(&quiet, box: on, wasPlay: b.play, wasFrom: nil, starts: false)); XCTAssertEqual(quiet.euclideousLinesResolved[0].enabledResolved, false)
        XCTAssertTrue(fourfoldSeqRowFollowed(&stopped, box: on, wasPlay: b.play, wasFrom: nil, starts: true)); XCTAssertEqual(stopped.euclideousLinesResolved[0].enabledResolved, true)
    }
    /// Amendment 1 A3 with §5.6: a capture drops a hand-changed switch from the baseline; a later inspector tap on the playing row changes its own part and leaves that one dropped.
    func testATapAfterACaptureLeavesTheBaselineTheCaptureMade() {
        var d = session(); let b = row(0, test7); start(b, in: &d)
        var lines = d.euclideousLinesResolved; lines[0].riffOn = true; d.euclideousLines = lines     // lane 1's RIFF, which the row set off, turned on by hand
        fourfoldCaptureScene(0, in: &d)
        XCTAssertNil(d.fourfoldSeqBaseResolved?.plays(0), "the capture took it as it sounds"); XCTAssertEqual(d.fourfoldSeqBaseResolved?.mask(3), 0b0110); XCTAssertFalse(fourfoldSceneEdited(document: d))
        var b2 = b; b2.play.setPlays(4, false)
        XCTAssertTrue(fourfoldSeqRowFollowed(&d, box: b2, wasPlay: b.play, wasFrom: nil, starts: true))
        XCTAssertNil(d.fourfoldSeqBaseResolved?.plays(0), "the tap on lane 3 does not bring lane 1's switch back"); XCTAssertEqual(d.fourfoldSeqBaseResolved?.plays(4), false)
        XCTAssertEqual(d.euclideousLinesResolved[0].riffOnResolved, true); XCTAssertFalse(fourfoldSceneEdited(document: d), "nothing nobody touched reads as edited")
        XCTAssertEqual(FourfoldSeqPlay().following(b2.play, was: b.play).plays(4), false); XCTAssertNil(FourfoldSeqPlay().following(b2.play, was: b.play).mask(3))
    }
    /// §6 with the reply's 6.3: a FROM that changed under the loaded row (inside the margin of its line, or by an undo) — the lane is loaded again whole, and the baseline follows.
    func testAFromThatChangedUnderTheLoadedRow() {
        var d = sessionWithThree(); let bank = d.fourfoldScenesResolved
        let plain = FourfoldSeqBox(scene: 0); start(plain, in: &d)
        var taken = plain; taken.from = FourfoldSeqFrom(lane: 1, slot: 2); taken.play.setPlays(2, false)
        XCTAssertTrue(fourfoldSeqRowFollowed(&d, box: taken, wasPlay: plain.play, wasFrom: nil, starts: false))
        XCTAssertEqual(d.euclideousLinesResolved[1].steps, 13); XCTAssertEqual(d.euclideousLinesResolved[1].riffOnResolved, false, "with the row's override laid over")
        XCTAssertEqual(d.euclideousLinesResolved[1].enabledResolved, true, "the MIX lane PLAY stays the live lane's")
        XCTAssertEqual(d.fourfoldSeqBaseFromResolved, taken.from); XCTAssertEqual(d.fourfoldSeqBaseResolved, taken.play); XCTAssertFalse(fourfoldSceneEdited(document: d))
        var same = d; fourfoldSeqRowFields(taken, bank: bank)!.apply(to: &same)
        XCTAssertEqual(same.euclideousLinesResolved, d.euclideousLinesResolved, "exactly what the row's start loads")
        // and away again
        XCTAssertTrue(fourfoldSeqRowFollowed(&d, box: plain, wasPlay: taken.play, wasFrom: taken.from, starts: false))
        XCTAssertEqual(d.euclideousLinesResolved[1], bank[0]!.lines[1]); XCTAssertNil(d.fourfoldSeqBaseFrom); XCTAssertNil(d.fourfoldSeqBase); XCTAssertFalse(fourfoldSceneEdited(document: d))
        // a FROM that did not change leaves the document's own record alone (a capture clears it: the lane is the captured scene's then)
        var e = sessionWithThree(); start(taken, in: &e); fourfoldCaptureScene(0, in: &e); XCTAssertNil(e.fourfoldSeqBaseFrom)
        var more = taken; more.play.setPlays(6, false)
        XCTAssertTrue(fourfoldSeqRowFollowed(&e, box: more, wasPlay: taken.play, wasFrom: fourfoldSeqFromNow(more, bank: e.fourfoldScenesResolved), starts: false)); XCTAssertNil(e.fourfoldSeqBaseFrom)
        // a damaged slot with fewer lanes than four is no FROM, for the row and for the baseline alike
        var short = bank; var s2 = short[2]!; s2.lines = Array(s2.lines.prefix(1)); short[2] = s2
        XCTAssertNil(fourfoldSeqFromNow(taken, bank: short)); XCTAssertNil(fourfoldSeqRowFields(taken, bank: short)!.seqBaseFrom)
    }
    /// The ferry's tests 10 and 22: a row edit's step puts the rows and the baseline back together (its lanes are the page's snapshot, which the step rides in).
    func testARowEditsStepRestoresTheRowsAndTheBaseline() {
        var d = session(); var boxes = FourfoldSeqBoxes(); boxes[0] = row(0, test7); d.fourfoldSeqBoxes = boxes; start(boxes[0]!, in: &d)
        var step = FourfoldSceneStep(document: d, preset: false); step.boxesOnly = true
        let linesWas = d.euclideousLinesResolved, bankWas = d.fourfoldScenesResolved
        // a new scene on the row (D21: its overrides go), loaded
        var b = boxes; XCTAssertTrue(fourfoldSeqApply(.scene(box: 0, slot: 1), to: &b)); d.fourfoldSeqBoxes = b; start(b[0]!, in: &d)
        XCTAssertNil(d.fourfoldSeqBase)
        step.apply(to: &d); d.euclideousLines = linesWas                                           // the undo: the step, and the lanes its snapshot holds
        XCTAssertEqual(d.fourfoldSeqBoxesResolved[0], boxes[0], "the scene and the overrides come back together"); XCTAssertEqual(d.fourfoldSeqBaseResolved, boxes[0]!.play)
        XCTAssertEqual(d.fourfoldScenesResolved, bankWas, "a row edit's step never rewrites the slots"); XCTAssertEqual(d.euclideousLinesResolved[0].riffOnResolved, false)
    }

    // MARK: undo (test 10's pure half, amendment D4)

    /// A step recorded before a row start carries that baseline; a row edit's step that a later row start rewrites takes the later baseline — undoing it then leaves the lanes and the baseline alone.
    func testAStepCarriesTheBaseline() {
        var d = session(); var boxes = FourfoldSeqBoxes(); boxes[0] = row(0, test7); boxes[1] = row(1); d.fourfoldSeqBoxes = boxes
        start(boxes[0]!, in: &d)
        let step = FourfoldSceneStep(document: d, preset: false)
        XCTAssertEqual(step.base, boxes[0]!.play)
        // a hand load, then its undo: the baseline is back with the lanes
        var after = d; fourfoldLoadScene(1, in: &after); XCTAssertNil(after.fourfoldSeqBase)
        step.apply(to: &after); XCTAssertEqual(after.fourfoldSeqBase, boxes[0]!.play)
        // a row edit's step, rewritten by row 2's start
        var edit = FourfoldSceneStep(document: d, preset: false); edit.boxesOnly = true
        var snap = Self.snap(d); snap.sceneStep = edit
        let landed = fourfoldSeqRowFields(boxes[1]!, bank: d.fourfoldScenesResolved)!
        let re = snap.withSceneFields(landed)
        XCTAssertNil(re.sceneStep?.base); XCTAssertEqual(re.lines[0].riffOnResolved, true, "the lanes inside the step are the later row's")
        var marked = snap; marked.sceneStep?.boxesOnly = false
        XCTAssertEqual(marked.withSceneFields(landed).sceneStep?.base, boxes[0]!.play, "a load's or a capture's step is a boundary: it keeps its own")
    }
}
