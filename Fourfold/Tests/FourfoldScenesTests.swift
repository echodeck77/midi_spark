import XCTest

/// SCENES capture tab (ferry 2026-12-17, `Docs/ferry-scenes-capture.md`) — the pure half: the field table, capture / load / edited, undo and the landing director. The render half is `FourfoldScenesRouterTests`. § and test numbers are the ferry's.
final class FourfoldScenesTests: XCTestCase {
    // MARK: fixtures
    static func fresh() -> PluginState {
        var d = PluginState.makeInit(); d.euclideousLines = d.euclideousLinesResolved
        d.normalizeSourcesAtLoad(); d.normalizeKitFollowsAtLoad()
        return d
    }
    /// Every session-level scene field away from its default, and four lanes that differ from a fresh session's.
    static func busy() -> PluginState {
        var d = fresh()
        var lines = d.euclideousLinesResolved
        for i in lines.indices {
            lines[i].steps = 11 + i; lines[i].pulses = 4 + i; lines[i].rate = i % 2 == 0 ? .r1_16 : .r1_8
            lines[i].riffOn = i != 1; lines[i].notesOn = i == 1; lines[i].riffOutMask = 0b1010; lines[i].notesOutMask = 0b0110
            lines[i].drumNote = UInt8(50 + i); lines[i].drumPadXValue = 2; lines[i].drumPadYValue = 3; lines[i].fillOn = true; lines[i].altMainCount = 5
            lines[i].riffGateLong = .s16; lines[i].riffVelLevel = 61; lines[i].restartRhythmBars = [2, 1]; lines[i].poolSrcMask = 0b01010; lines[i].midiMode = .replace
        }
        d.euclideousLines = lines
        var riff = EuclideousRiff(); riff.ranks = [8, 7, 6, 5, 4, 3, 2, 1]
        d.euclideousRiff = riff; d.riffs = [riff]; d.activeRiff = 0; d.riffPoly = true; d.polyRiff = EuclideousPolyRiff()
        d.euclideousGridChance = { var g = EuclideousGridChance(); g.riffRank[2] = 40; return g }()
        d.velocityGrid = [1, 2, 3, 4, 1, 2, 3, 4]; d.velocityLevels = [4, 3, 2, 1, 4, 3, 2, 1]; d.gateGrid = [1, 1, 2, 2, 3, 3, 4, 4]; d.minNoteMs = 37; d.euclideousAllChain = [4, 2]
        d.euclideousKeyRoot = 7; d.euclideousKeyType = .dorian
        d.euclideousOutputMutes = { var m = EuclideousOutputMutes(); m[1].cells16 = 0x0F0F; return m }()
        d.euclideousEmitterRatchets = { var s = EmitterRatchetSet(); s[0].on = true; return s }()
        d.euclideousEmitterVelocities = { var s = EmitterVelocitySet(); s[2].on = true; return s }()
        d.euclideousEmitterCCs = { var s = EmitterCCSet(); s[3].on = true; return s }()
        d.euclideousSourcePlan = { var p = d.sourcePlanResolved; p.pickNotes = [60, 64, 67]; return p }(); d.euclideousNoteSource = .chords
        d.defaultKitNotes = [40, 41, 42, 43, 44, 45, 46, 47]; d.defaultKitVel = [Int](90...97).map { UInt8($0) }; d.defaultKitIsCustom = true
        d.euclideousChordSets = [chordGrid(0), chordGrid(1)]
        d.euclideousSoloMask = 0b0100; d.euclideousPartSoloMask = 0b0010_0001; d.euclideousOutputSoloMask = 0b1010   // OUT GRID amendment 1 §3.10: the solos are scene fields, held raw
        return d
    }
    /// A chord grid with every stored field away from its default, different for the two grids.
    static func chordGrid(_ g: Int) -> MachineParams {
        var p = MachineParams()
        p.chordsDegrees = (0..<16).map { ($0 + g) % 7 }; p.chordsColours = (0..<16).map { ($0 + g) % 7 }; p.chordsSteps = 5 + g; p.chordsRotate = 1 + g; p.chordsRate = .r1_2; p.chordsVoicing = .seventh; p.chordsSpread = .open
        p.advanceUnit = g == 0 ? .loop : .riff; p.advanceLane = 1 + g; p.advanceEvery = 2 + g
        p.restartOn = true; p.restartUnit = g == 0 ? .riff : .loop; p.restartLane = 2 + g; p.restartEvery = 6 + 2 * g; p.honourRestarts = true
        return p
    }
    static func stored(_ s: Any) -> [String: String] {
        var o: [String: String] = [:]
        for c in Mirror(reflecting: s).children { if let l = c.label { o[l] = String(describing: c.value) } }
        return o
    }
    private func stored(_ s: Any) -> [String: String] { Self.stored(s) }

    // MARK: 2 — round trip
    func testSixteenScenesAndTheSettingsSurviveASave() throws {
        var d = Self.busy()
        for i in 0..<16 { d.euclideousKeyRoot = i % 12; d.minNoteMs = 5 + i; fourfoldCaptureScene(i, in: &d) }
        d.fourfoldSceneSwitch = .now; d.fourfoldScenePlayheads = .carry; d.fourfoldSceneRevert = 8; d.fourfoldActiveScene = 5
        d.scenes[0].swing = 63; d.activeScene = 0
        let back = try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d))))
        XCTAssertEqual(back.fourfoldScenes, d.fourfoldScenes); XCTAssertEqual(back.fourfoldSceneSwitch, .now); XCTAssertEqual(back.fourfoldScenePlayheads, .carry)
        XCTAssertEqual(back.fourfoldSceneRevert, 8); XCTAssertEqual(back.fourfoldActiveScene, 5)
        XCTAssertEqual(back.scenes[0].swing, 63, "the legacy scenes, which swing is written through, are untouched"); XCTAssertEqual(back.activeScene, 0)
    }
    func testAnOldDocumentAndAGarbledBankBothLoad() throws {
        let plain = try XCTUnwrap(PresetStore.encode(Self.fresh()))
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("fourfoldScene"), "a document that never used scenes stores nothing")
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: plain) as? [String: Any])
        o["fourfoldScenes"] = [["scene": "nonsense"], 4, [:]]; o["fourfoldSceneSwitch"] = "SOMETIME"
        let d = try XCTUnwrap(PresetStore.decode(try JSONSerialization.data(withJSONObject: o)))
        XCTAssertTrue(d.fourfoldScenesResolved.isEmpty); XCTAssertEqual(d.fourfoldSceneSwitchResolved, .bar)
        XCTAssertEqual(d.fourfoldScenePlayheadsResolved, .restart); XCTAssertEqual(d.fourfoldSceneRevertResolved, 0); XCTAssertNil(d.fourfoldActiveSceneResolved)
    }

    // MARK: 3 — the field table
    /// §1.3 / §1.4: the stored document fields a scene does NOT hold. Not scene fields on purpose: the masters, the chord grids, (the three solo masks were here until OUT GRID amendment 1's revision of 2026-12-30, §3.10: a scene
    /// holds every M and S now; the session's BEFORE, §3.13, is not a scene's) locks, MIDI setup and channels, HOLD / LATCH, ribbons, the pads' LINK / LATCH / LOCK, transport and rig settings, the
    /// reel's keeps, how its page was left, and this ferry's own fields; the canon DELAY unit (the engine ignores it); every retired or 8x8 field.
    static let notSceneFields: Set<String> = ["fourfoldScenes", "fourfoldSceneSwitch", "fourfoldScenePlayheads", "fourfoldSceneRevert", "fourfoldActiveScene", "fourfoldSeqBoxes", "fourfoldSeqOn", "fourfoldSeqJumpWhen", "fourfoldSeqBase", "fourfoldSeqBaseFrom",
        "riffMaster", "stackMaster", "drumMaster", "swapMaster", "euclideousSolosBefore", "euclideousChords", "activeChordSet", "euclideousLocks",
        "busChannels", "euclideousMidiInChannelMask", "euclideousHoldLatchMode", "ribbonSettings", "drumPadLink", "drumPadLatch", "drumPadLock", "euclideousHostStopBehavior",
        "euclideousSameNoteGuard", "euclideousClashPolicy", "euclideousCanonUnit", "euclideousCanonEntry", "euclideousFxCounts", "ignoreAllNotesOff", "reelKeeps", "reelView",
        // retired Fourfold fields (decode-only)
        "euclideousEnabled", "euclideousReceiver", "euclideousLiveGrid", "euclideousResetSpanBars", "euclideousLanesSeqOn", "euclideousLanesSeqRate", "euclideousLanesSeqLen", "euclideousLanesSeqCells",
        "euclideousRiffsSeqOn", "euclideousRiffsSeqRate", "euclideousRiffsSeqLen", "euclideousRiffsSeqCells", "euclideousMainOutMask", "euclideousFX", "hocketRules", "euclideousEmitterVelocities", "euclideousDrumTemplate",
        "euclideousRiffSourceMidi", "euclideousLanesSourceMidi",
        // 8x8 State's document — `scenes` / `activeScene` are ITS scenes (swing is written through them), never this ferry's
        "formatVersion", "machines", "scenes", "activeScene", "morphMaster", "row8", "claimEmitter", "claimMask", "claimLeak", "flattenMask", "flattenAmount", "altMask", "altCount", "turnsPerNote",
        "curveMask", "curveAmount", "fenceMask", "fencePolicy", "fenceLo", "fenceHi", "monoMask", "monoPriority", "pocketMask", "pocketMs", "convLead", "convStance", "rackEnabledMask", "rackConfigs",
        "rackActiveConfig", "macros", "macroCellValues", "masterMute", "ladderMode", "latchArmMask", "buildUnassigned", "buildPlayGrid", "buildScenes", "buildScenesActive", "partAuto", "thruReceiver",
        "receivers"]
    func testEveryStoredFieldIsInTheTableOnce() {
        let doc = Set(stored(Self.fresh()).keys)
        let placed = fourfoldSceneDocumentFields.union(Self.notSceneFields)
        XCTAssertEqual(doc, placed, "a stored field was added or removed: place it in `fourfoldSceneDocumentFields` or `notSceneFields` (\(doc.symmetricDifference(placed)))")
        XCTAssertTrue(fourfoldSceneDocumentFields.isDisjoint(with: Self.notSceneFields))
        XCTAssertTrue(fourfoldSceneLineFieldsKeptLive.isSubset(of: Set(stored(EuclidLine()).keys)))
    }
    func testCaptureThenLoadRestoresEverySceneFieldAndNothingElse() {
        var source = Self.busy(); fourfoldCaptureScene(3, in: &source)
        var target = Self.fresh()
        target.fourfoldScenes = source.fourfoldScenes
        target.riffMaster = false; target.busChannels = [9, 9, 9, 9]; target.drumPadLatch = true
        target.euclideousLines![0].enabled = false
        let before = stored(target), want = stored(source), plain = stored(Self.fresh())
        XCTAssertTrue(fourfoldLoadScene(3, in: &target))
        let after = stored(target)
        for f in fourfoldSceneDocumentFields.union(Self.notSceneFields) where f != "euclideousLines" && f != "fourfoldActiveScene" {
            if fourfoldSceneDocumentFields.contains(f) { XCTAssertEqual(after[f], want[f], f); XCTAssertNotEqual(want[f], plain[f], "the fixture leaves \(f) at its default") }
            else { XCTAssertEqual(after[f], before[f], "\(f) is not a scene field") }
        }
        XCTAssertEqual(target.fourfoldActiveScene, 3)
        for i in 0..<4 {
            let a = stored(target.euclideousLines![i]), w = stored(source.euclideousLines![i])
            for f in a.keys where !fourfoldSceneLineFieldsKeptLive.contains(f) { XCTAssertEqual(a[f], w[f], "lane \(i + 1) \(f)") }
        }
        XCTAssertEqual(target.euclideousLines![0].enabled, false, "the live lane's own")
    }

    // MARK: amendment 1 — the chord grids
    /// A `MachineParams` field that looks like a chord grid's has to be in `FourfoldSceneChordGrid` (or be named here).
    func testASceneHoldsEveryStoredChordGridField() {
        let grid = stored(MachineParams()).keys.filter { k in ["chords", "advance", "restart", "honour"].contains { k.hasPrefix($0) } && !["chordsMode", "chordsWalkSeed"].contains(k) }
        XCTAssertEqual(Set(grid.map { $0.hasPrefix("chords") ? $0.dropFirst(6).prefix(1).lowercased() + $0.dropFirst(7) : $0 }), Set(stored(FourfoldSceneChordGrid(MachineParams())).keys))
        for g in 0...1 {
            let full = Self.chordGrid(g); var back = MachineParams(); FourfoldSceneChordGrid(full).apply(to: &back)
            for k in grid { XCTAssertEqual(stored(back)[k], stored(full)[k], k); XCTAssertNotEqual(stored(full)[k], stored(MachineParams())[k], "the fixture leaves \(k) at its default") }
        }
    }
    /// Tests 3, 5 and 6: a load puts both grids back; any one change to either is an edit; a slot from before the amendment leaves them alone until it is captured again.
    func testChordGridsComeBackWithTheirSceneAndAnOldSlotLeavesThemAlone() throws {
        let edits: [(String, (inout MachineParams) -> Void)] = [
            ("chord", { var a = $0.chordsDegreesResolved16(); a[2] = 6; $0.chordsDegrees = a }), ("colour", { var a = $0.chordsColoursResolved16(); a[1] = 5; $0.chordsColours = a }), ("steps", { $0.chordsSteps = 3 }),
            ("rate", { $0.chordsRate = .r1_4 }), ("voicing", { $0.chordsVoicing = .add9 }), ("spread", { $0.chordsSpread = .open }), ("rotation", { $0.chordsRotate = 3 }), ("advance", { $0.advanceUnit = .riff }),
            ("advance lane", { $0.advanceLane = 3 }), ("advance every", { $0.advanceEvery = 8 }), ("restart", { $0.restartOn = true }), ("restart unit", { $0.restartUnit = .riff }), ("restart lane", { $0.restartLane = 1 }),
            ("restart every", { $0.restartEvery = 16 }), ("honour", { $0.honourRestarts = true })]
        var d = Self.fresh(); d.activeChordSet = 1; fourfoldCaptureScene(0, in: &d)
        let clean = d.euclideousChordSetsResolved
        var old = d.fourfoldScenesResolved; old[0]!.chords = nil
        let json = try JSONEncoder().encode(old); XCTAssertNil(try JSONDecoder().decode(FourfoldSceneBank.self, from: json)[0]!.chords)
        for g in 0...1 { for (name, edit) in edits {
            var e = d, p = clean[g]; edit(&p); e.setEuclideousChordSet(g, p)
            XCTAssertTrue(fourfoldSceneEdited(document: e), "grid \(g + 1) \(name)")
            var o = e; o.fourfoldScenes = old
            XCTAssertFalse(fourfoldSceneEdited(document: o), "\(name): an old slot has no chords to differ from")
            let before = o.euclideousChordSetsResolved; fourfoldLoadScene(0, in: &o)
            XCTAssertEqual(o.euclideousChordSetsResolved, before); XCTAssertFalse(fourfoldSceneEdited(document: o))
            fourfoldCaptureScene(0, in: &o); o.setEuclideousChordSet(g, clean[g]); XCTAssertTrue(fourfoldSceneEdited(document: o), "captured again, it holds them")
            fourfoldLoadScene(0, in: &o); XCTAssertEqual(o.euclideousChordSetsResolved, before)
            fourfoldLoadScene(0, in: &e); XCTAssertEqual(e.euclideousChordSetsResolved, clean, name); XCTAssertFalse(fourfoldSceneEdited(document: e)); XCTAssertEqual(e.activeChordSet, 1, "which grid is being edited is the page's")
        } }
        var back = d, p = clean[0]; p.chordsDegrees = p.chordsDegreesResolved16(); back.setEuclideousChordSet(0, p)
        XCTAssertFalse(fourfoldSceneEdited(document: back), "a chord changed and changed back")
    }
    /// Test 7, and an old slot's revert: chord steps are no scene edits of it, so they stay.
    func testARevertedChordEditComesBackByNeitherUndoNorRedo() {
        var d = Self.fresh(); fourfoldCaptureScene(0, in: &d)
        let scene = d.fourfoldScenesResolved[0]!
        func edit(_ deg: Int) { var p = d.euclideousChordSetsResolved[1]; p.chordsDegrees = [deg, deg]; d.setEuclideousChordSet(1, p) }
        var past = [snap(d)]; edit(4); past.append(snap(d)); d.stackMaster = false; past.append(snap(d)); edit(5)
        let current = snap(d); edit(6); let redo = [snap(d)]
        let (p, f) = fourfoldSceneRewriteHistory(past: past, future: redo, current: current, scene: scene)
        XCTAssertEqual(f, []); XCTAssertEqual(p.count, 1, "only the master's step"); XCTAssertEqual(p[0].stackMaster, true); XCTAssertEqual(p[0].chordSets, past[0].chordSets)
        var old = scene; old.chords = nil
        let (q, g) = fourfoldSceneRewriteHistory(past: past, future: redo, current: current, scene: old)
        XCTAssertEqual(q, past); XCTAssertEqual(g, redo)
    }

    // MARK: 13 — edited
    func testEditedFollowsTheSceneFields() {
        var d = Self.fresh()
        XCTAssertFalse(fourfoldSceneEdited(document: d), "no active scene")
        fourfoldCaptureScene(0, in: &d); XCTAssertFalse(fourfoldSceneEdited(document: d), "after a capture")
        let clean = d
        let edits: [(String, (inout PluginState) -> Void)] = [
            ("steps", { $0.euclideousLines![2].steps = 13 }), ("play stack", { $0.euclideousLines![1].notesOn = !$0.euclideousLines![1].notesOnResolved }), ("output", { $0.euclideousLines![0].riffOutMask = 0xF }),
            ("key", { $0.euclideousKeyRoot = 5 }), ("velocity grid", { $0.velocityLevels = [1, 1, 1, 1, 1, 1, 1, 1] }), ("min note", { $0.minNoteMs = 99 }), ("ALL", { $0.euclideousAllChain = [3] }),
            ("ratchet", { $0.euclideousEmitterRatchets = { var s = EmitterRatchetSet(); s[1].on = true; return s }() }), ("pick", { var p = $0.sourcePlanResolved; p.pickNotes = [61]; $0.euclideousSourcePlan = p }),
            ("pad", { $0.euclideousLines![3].drumPadXValue = 1 }), ("default kit", { $0.defaultKitVel = [1, 2, 3, 4, 5, 6, 7, 8] }),
            ("solo", { $0.euclideousPartSoloMask = 1 }), ("lane solo", { $0.euclideousSoloMask = 2 }), ("output solo", { $0.euclideousOutputSoloMask = 2 })]   // OUT GRID amendment 1 §3.10 (revised 2026-12-30)
        for (name, edit) in edits {
            var e = clean; edit(&e)
            XCTAssertTrue(fourfoldSceneEdited(document: e), name)
            fourfoldLoadScene(0, in: &e); XCTAssertFalse(fourfoldSceneEdited(document: e), "\(name): after a load")
        }
        for (name, edit) in [("master", { $0.stackMaster = false }), ("channel", { $0.busChannels = [5, 5, 5, 5] })] as [(String, (inout PluginState) -> Void)] {
            var e = clean; edit(&e); XCTAssertFalse(fourfoldSceneEdited(document: e), "\(name) is not a scene field")
        }
    }
    func testALockedLaneKeepsItsHeldFieldsAndIsNotEdited() {
        var d = Self.busy(); fourfoldCaptureScene(0, in: &d)
        d.euclideousLines![1].steps = 5; d.euclideousLines![1].riffVelLevel = 12
        d.euclideousLocks = (0..<4).map { $0 == 1 ? .locking(d.euclideousLines![1], grid: .bar1) : EuclideousLaneLock(on: nil, grid: nil, state: nil) }
        XCTAssertTrue(fourfoldSceneEdited(document: d), "the velocity level is not one LOCK holds")
        fourfoldLoadScene(0, in: &d)
        XCTAssertEqual(d.euclideousLines![1].steps, 5, "§2.9: the lock wins"); XCTAssertEqual(d.euclideousLines![1].riffVelLevel, 61)
        XCTAssertFalse(fourfoldSceneEdited(document: d))
    }

    // MARK: 12 — undo after a revert
    private func snap(_ d: PluginState) -> EuclideousUndoSnapshot {
        EuclideousUndoSnapshot(lines: d.euclideousLinesResolved, riff: d.euclideousRiffResolved, resetSpanBars: 0, keyRoot: d.euclideousKeyRootResolved, keyType: d.euclideousKeyTypeResolved,
                               chordSets: d.euclideousChordSetsResolved, activeChordSet: d.activeChordSetResolved, noteSource: d.euclideousNoteSourceResolved, sourcePlan: d.euclideousSourcePlan,
                               riffs: d.riffsResolved, activeRiff: d.activeRiffResolved, lanesSeq: EuclideousLanesSeq(), riffsSeq: EuclideousRiffsSeq(),
                               emitterRatchets: d.euclideousEmitterRatchetsResolved, emitterCCs: d.euclideousEmitterCCsResolved, outputMutes: d.euclideousOutputMutesResolved,
                               riffPoly: d.riffPolyResolved, polyRiff: d.polyRiff, stackMaster: d.stackMasterResolved, gridChance: d.euclideousGridChanceResolved, gateGrid: d.gateGridResolved, minNoteMs: d.minNoteMsResolved,
                               velocityGrid: d.velocityGridResolved, allChain: d.allChainResolved)
    }
    func testARevertDropsSceneOnlyStepsAndCleansTheRest() {
        var d = Self.fresh(); fourfoldCaptureScene(0, in: &d)
        let scene = d.fourfoldScenesResolved[0]!
        var marked = snap(d); marked.sceneStep = FourfoldSceneStep(document: d, preset: false)
        let older = { () -> EuclideousUndoSnapshot in var s = snap(d); s.keyRoot = 11; return s }()
        var past = [older, marked]
        past.append(snap(d)); d.euclideousKeyRoot = 3                     // a scene edit
        past.append(snap(d)); d.stackMaster = false                       // not a scene edit
        past.append(snap(d)); d.euclideousLines![0].steps = 9             // a scene edit
        let (p, f) = fourfoldSceneRewriteHistory(past: past, future: [], current: snap(d), scene: scene)
        XCTAssertEqual(f, [])
        XCTAssertEqual(p.count, 3, "the two older steps and the master's")
        XCTAssertEqual(p[0], older); XCTAssertEqual(p[1], marked, "the capture's step is left exactly as it was")
        XCTAssertEqual(p[2].stackMaster, true); XCTAssertEqual(p[2].keyRoot, 0, "the reverted key does not come back"); XCTAssertEqual(p[2].lines, scene.lines)
    }
    func testARevertStopsAtALoadInTheRedoStack() {
        var d = Self.fresh(); fourfoldCaptureScene(0, in: &d)
        let scene = d.fourfoldScenesResolved[0]!
        var loaded = snap(Self.busy()); loaded.sceneStep = FourfoldSceneStep(document: Self.busy(), preset: false)
        var edit = snap(d); edit.keyRoot = 9
        d.euclideousKeyRoot = 2
        let (p, f) = fourfoldSceneRewriteHistory(past: [], future: [loaded, edit], current: snap(d), scene: scene)
        XCTAssertEqual(p, []); XCTAssertEqual(f, [loaded], "the reverted redo edit goes; the load stays whole")
    }
    func testAPresetStepPutsTheSlotsAndSettingsBack() {
        var d = Self.busy(); fourfoldCaptureScene(2, in: &d); d.fourfoldSceneRevert = 4; d.fourfoldSceneSwitch = .now
        let step = FourfoldSceneStep(document: d, preset: true)
        var other = Self.fresh(); step.apply(to: &other)
        XCTAssertEqual(other.fourfoldScenes, d.fourfoldScenes); XCTAssertEqual(other.fourfoldActiveScene, 2); XCTAssertEqual(other.fourfoldSceneRevert, 4); XCTAssertEqual(other.fourfoldSceneSwitch, .now); XCTAssertEqual(other.defaultKitNotes, d.defaultKitNotes)
        var kept = Self.fresh(); kept.fourfoldSceneRevert = 8
        FourfoldSceneStep(document: d, preset: false).apply(to: &kept)
        XCTAssertEqual(kept.fourfoldSceneRevert, 8, "§4.4: the settings are no part of a capture's or a load's step")
    }

    // MARK: 5, 9, 11, 14 — the director
    private typealias Dir = FourfoldSceneDirector
    private func clock(_ b: Double, bar: Double = 4, running: Bool = true) -> Dir.Clock { Dir.Clock(beat: b, barBeats: bar, tempo: 120, running: running) }
    private func page(edited: Bool = false, held: Bool = false, settled: Bool = true, rev: UInt32 = 1, bars: Int = 0, paused: Bool = false, landed: UInt64 = 0, run: UInt32 = 0) -> Dir.Page {
        Dir.Page(active: 0, edited: edited, held: held, settled: settled, rev: rev, revertBars: bars, paused: paused, landedToken: landed, run: run)
    }
    private func line(_ a: Dir.Action) -> Double? { if case .stage(let s) = a { return s.landingBeat }; return nil }
    func testTapsQueueReplaceCancelAndApply() {
        var d = Dir()
        XCTAssertEqual(line(d.tap(slot: 1, sw: .bar, clock: clock(5.2), rev: 1, run: 0)), 8, "the next bar line"); XCTAssertEqual(d.queued, 1)
        XCTAssertEqual(line(d.tap(slot: 2, sw: .bar, clock: clock(5.4), rev: 1, run: 0)), 8); XCTAssertEqual(d.queued, 2, "another slot replaces it")
        XCTAssertEqual(d.tap(slot: 2, sw: .bar, clock: clock(5.5), rev: 1, run: 0), .clear); XCTAssertNil(d.queued, "the same slot cancels it")
        XCTAssertEqual(line(d.tap(slot: 2, sw: .bar, clock: clock(7.95), rev: 1, run: 0)), 12, "inside the margin: the line after")
        XCTAssertEqual(d.tick(clock: clock(8, running: false), page: page()), .applyNow(slot: 2), "the transport stopped: BAR is NOW")
        XCTAssertEqual(d.tap(slot: 3, sw: .bar, clock: clock(0, running: false), rev: 1, run: 0), .applyNow(slot: 3)); XCTAssertNil(d.queued)
        let now = d.tap(slot: 4, sw: .now, clock: clock(5), rev: 1, run: 0)
        XCTAssertEqual(line(now)!, 5 + EuclideousLockMargin.beats(tempo: 120), accuracy: 1e-9)
    }
    func testAQueuedLoadFollowsTheClockAndCommits() {
        var d = Dir()
        guard case .stage(let s) = d.tap(slot: 1, sw: .bar, clock: clock(13), rev: 1, run: 0) else { return XCTFail() }
        XCTAssertEqual(s.landingBeat, 16)
        XCTAssertEqual(d.tick(clock: clock(14), page: page(paused: true)), .none, "§2.10: random or lock mode does not stop a queued scene")
        XCTAssertEqual(line(d.tick(clock: clock(0.1), page: page())), 4, "the host looped: its next bar line")
        XCTAssertEqual(line(d.tick(clock: clock(1), page: page(rev: 2))), 4, "an edit outside the scene is carried")
        let st = d.staged!
        XCTAssertEqual(d.tick(clock: clock(4.02), page: page(rev: 2, landed: st.token)), .commit(st)); XCTAssertNil(d.queued); XCTAssertNil(d.staged)
    }
    /// The host loops or is moved before the landing: the render thread leaves it, and the page prepares it again — NOW too, whose line may never come.
    func testAJumpPreparesTheLandingAgain() {
        for sw in [FourfoldSceneSwitch.now, .bar] {
            var d = Dir(); _ = d.tap(slot: 1, sw: sw, clock: clock(15.95), rev: 1, run: 3)
            XCTAssertEqual(d.tick(clock: clock(15.97), page: page(run: 3)), .none)
            let want = sw == .now ? 0.02 + clock(0).marginBeats : 4
            guard case .stage(let s) = d.tick(clock: clock(0.02), page: page(run: 4)) else { return XCTFail() }
            XCTAssertEqual(s.landingBeat, want, accuracy: 1e-9); XCTAssertEqual(s.run, 4)
            XCTAssertEqual(d.tick(clock: clock(0.03), page: page(run: 4)), .none)
        }
        var r = Dir(); XCTAssertEqual(line(r.tick(clock: clock(13), page: page(edited: true, bars: 1, run: 1))), 16)
        XCTAssertEqual(line(r.tick(clock: clock(13.5), page: page(edited: true, bars: 1, run: 2))), 16, "a seek inside the bar"); XCTAssertEqual(r.staged?.run, 2)
    }
    func testRevertLinesMatchLocks() {
        for bars in [1, 2, 4, 8] { for bar in [3.0, 4.0, 7.0] {
            let grid = EuclideousLockGrid(rawValue: bars)!
            var b = 0.3
            while b < bar * 20 {
                var d = Dir()
                let want = euclideousLockNextLine(grid: grid, beat: b, barBeats: bar, marginBeats: 0)
                let got = line(d.tick(clock: clock(b, bar: bar), page: page(edited: true, bars: bars)))
                if want - b > clock(b).marginBeats { XCTAssertEqual(got, want, "\(bars) bars of \(bar) at \(b)") } else { XCTAssertNil(got, "too close to the line to make it") }
                b += bar * 0.77
            }
        } }
    }
    func testAHeldFingerDelaysARevertToTheNextBarLine() {
        var d = Dir()
        XCTAssertEqual(line(d.tick(clock: clock(14), page: page(edited: true, bars: 4))), 16)
        XCTAssertEqual(d.tick(clock: clock(15), page: page(edited: true, held: true, bars: 4)), .clear, "a finger goes down")
        XCTAssertEqual(d.tick(clock: clock(16.1), page: page(edited: true, held: true, bars: 4)), .none)
        XCTAssertEqual(line(d.tick(clock: clock(17), page: page(edited: true, rev: 5, bars: 4))), 20, "the first bar line after the lift, not the next 4-bar line")
        let st = d.staged!
        XCTAssertEqual(d.tick(clock: clock(20.01), page: page(edited: true, rev: 5, bars: 4, landed: st.token)), .commit(st))
        XCTAssertEqual(line(d.tick(clock: clock(21), page: page(edited: true, rev: 6, bars: 4))), 32, "…and the grid is LOCK's again")
    }
    func testRevertStaysOutOfTheWay() {
        var d = Dir()
        XCTAssertEqual(d.tick(clock: clock(1), page: page(edited: false, bars: 1)), .none, "nothing edited, nothing staged")
        XCTAssertEqual(d.tick(clock: clock(1), page: page(edited: true, bars: 0)), .none, "OFF")
        XCTAssertEqual(d.tick(clock: clock(1, running: false), page: page(edited: true, bars: 1)), .none, "stopped")
        XCTAssertEqual(line(d.tick(clock: clock(1), page: page(edited: true, bars: 1))), 4)
        XCTAssertEqual(d.tick(clock: clock(2), page: page(edited: true, bars: 1, paused: true)), .clear, "random mode, lock mode or Compact")
        XCTAssertEqual(d.tick(clock: clock(4.5), page: page(edited: true, bars: 2, paused: true)), .none)
        XCTAssertEqual(line(d.tick(clock: clock(9), page: page(edited: true, bars: 2))), 16, "resumes at the next revert line")
        XCTAssertEqual(d.tick(clock: clock(9.5), page: page(edited: true, bars: 4)), .none, "the same line: still staged"); XCTAssertEqual(line(d.tick(clock: clock(9.6), page: page(edited: true, bars: 1))), 12, "§3.7: a new grid from its next line")
    }
    func testRevertValuesAndTheCountdown() {
        XCTAssertEqual([0, 1, 2, 4, 8].map(fourfoldSceneRevertNext), [1, 2, 4, 8, 0])
        // Paul 2026-12-21: REVERT carries the active slot's countdown bar — one rule for both, one height
        XCTAssertTrue(fourfoldSceneCountdownShows(active: 3, running: true, paused: false, revert: 2))
        XCTAssertFalse(fourfoldSceneCountdownShows(active: nil, running: true, paused: false, revert: 2), "no active scene: nothing reverts")
        XCTAssertFalse(fourfoldSceneCountdownShows(active: 3, running: false, paused: false, revert: 2), "stopped")
        XCTAssertFalse(fourfoldSceneCountdownShows(active: 3, running: true, paused: true, revert: 2), "random or lock mode")
        XCTAssertFalse(fourfoldSceneCountdownShows(active: 3, running: true, paused: false, revert: 0), "REVERT off")
        XCTAssertEqual(fourfoldSceneCountdownHeight, 3)
        XCTAssertEqual(fourfoldSceneRevertProgress(beat: 18, barBeats: 4, bars: 2)!, 0.25, accuracy: 1e-9); XCTAssertNil(fourfoldSceneRevertProgress(beat: 3, barBeats: 4, bars: 0))
    }

    // MARK: 1 (pure part), 4, 15 — the tab
    func testTheTabIsLastAndNeverInCompact() {
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true, scenesVisible: false).map { $0.label }, ["OUT", "RATCH", "CC"], "Compact")
        XCTAssertEqual(EuclideousSeqTab.visible(fxAvailable: true).last, .scenes)
        XCTAssertEqual(fourfoldSceneFallbackTab(previous: .ratch), .ratch); XCTAssertEqual(fourfoldSceneFallbackTab(previous: .scenes), .default)
    }
    func testThePressCapturesAtSixTenthsAndNotBefore() {
        var p = FourfoldScenePress()
        XCTAssertTrue(p.touch(at: 10, movedBy: 0)); XCTAssertFalse(p.check(at: 10.5)); XCTAssertEqual(p.progress(at: 10.3), 0.5, accuracy: 1e-9)
        XCTAssertTrue(p.check(at: 10.6), "at 0.6 s, finger still down"); XCTAssertFalse(p.check(at: 10.7), "once"); XCTAssertFalse(p.lift(at: 11), "the lift after a capture is not a tap")
        _ = p.touch(at: 20, movedBy: 0); XCTAssertTrue(p.lift(at: 20.5), "0.5 s is a tap"); XCTAssertFalse(p.check(at: 20.6))
        _ = p.touch(at: 30, movedBy: 0); _ = p.touch(at: 30.2, movedBy: 12); XCTAssertFalse(p.check(at: 30.6), "moved 12 pt"); XCTAssertFalse(p.lift(at: 30.7), "…and no tap either")
        _ = p.touch(at: 40, movedBy: 0); _ = p.touch(at: 40.2, movedBy: 9); XCTAssertTrue(p.check(at: 40.6), "9 pt is still a hold")
    }
    func testFramesAtEveryFullSize() {
        for (name, size) in [("landscape ref", EuclideousScaleToFit.landscapeRef), ("portrait ref", EuclideousScaleToFit.portraitRef), ("Pro 11", CGSize(width: 1210, height: 834)), ("Air 13", CGSize(width: 1366, height: 1024)),
                             ("Pro 13", CGSize(width: 1376, height: 1032)), ("Pro 11 portrait", CGSize(width: 834, height: 1210)), ("Air 13 portrait", CGSize(width: 1024, height: 1366)), ("Pro 13 portrait", CGSize(width: 1032, height: 1376))] {
            let page = euclideousPageLayout(size: euclideousScaleToFit(size).renderSize), body = euclideousSeqTabBodySize(panelWidth: page.seq.width, panelHeight: page.seq.height)
            let L = FourfoldScenesLayout(body: body), box = CGRect(origin: .zero, size: body)
            print("SCENES \(name): panel \(page.seq.size) settings \(L.switchRect.size) \(L.playheadsRect.size) \(L.revertRect.size) slot \(L.slots[0].size)")
            XCTAssertEqual(L.floors, [], name)
            for r in [L.switchRect, L.playheadsRect, L.revertRect] + L.slots { XCTAssertTrue(box.insetBy(dx: -0.01, dy: -0.01).contains(r), "\(name) \(r)") }
            XCTAssertEqual(L.slots[15].maxY + 8, page.seq.height - 8 - 20 - 4 - 8 + 8 - 2, accuracy: 0.01, "10 above the panel's bottom edge")
            XCTAssertGreaterThanOrEqual(page.lanes[0].minY, page.strip.minY, "\(name): HARMONY covers the lane cards, below the header, so a finger on a chord cell is counted (§3.4)")
            XCTAssertEqual(L.slots[5].minX - L.slots[4].maxX, 5, accuracy: 1e-9); XCTAssertEqual(L.slots[4].minY - L.slots[0].maxY, 5, accuracy: 1e-9)
            let tab = euclideousSeqTabWidth(count: 5, contentWidth: body.width)
            XCTAssertGreaterThan(tab, FourfoldScenesLayout.textW("SCENES", 12), "\(name): the tab's own label fits")
        }
    }
    /// SEQ ferry 1, test 1: the thumbnail's marks — a melodic and a drum lane, each with both parts on, one on and none on, at both sizes; the header masters change nothing.
    func testThumbnailMarks() {
        typealias K = FourfoldSceneThumbMark.Kind
        func lane(drum: Bool, top: Bool, bottom: Bool) -> EuclidLine {
            var l = EuclidLine(); l.steps = 16; l.pulses = 8; l.laneMode = drum ? .drum : .melodic; l.riffOn = top
            if drum { l.swapOn = bottom; l.swapHits = 1; l.swapOf = 2; l.swapMode = .layer } else { l.notesOn = bottom; l.notesLitOrder = [0, 2] }
            return l
        }
        for (m, name) in [(FourfoldSceneThumbMetrics.large, "large"), (.small, "small")] {
            let box = CGRect(x: 10, y: 20, width: 94, height: m.height), qw = (94 - m.colGap) / 2
            for drum in [false, true] {
                for (top, bottom) in [(true, true), (true, false), (false, true), (false, false)] {
                    let look = FourfoldSceneThumbLane(line: lane(drum: drum, top: top, bottom: bottom)), what = "\(name) \(drum ? "drum" : "melodic") \(top) \(bottom)"
                    XCTAssertEqual(look.drum, drum, what); XCTAssertEqual(look.top.plays, top, what); XCTAssertEqual(look.bottom.plays, bottom, what)
                    XCTAssertEqual(look.top.density, 0.5, accuracy: 1e-9, what); XCTAssertEqual(look.bottom.density, drum ? 0.25 : 0.5, accuracy: 1e-9, what)
                    let all = fourfoldSceneThumbMarks([FourfoldSceneThumbLane(), look, FourfoldSceneThumbLane(), look], in: box, metrics: m)
                    let mine = all.filter { $0.lane == 1 }, tracks = mine.filter { $0.kind == .track }, marks = mine.filter { $0.kind != .track }
                    XCTAssertEqual(all.filter { $0.lane == 0 }.map(\.kind), [K.track, .track], "\(what): a part that does not play shows only its track")
                    XCTAssertEqual(tracks.map(\.rect), [CGRect(x: 10 + qw + m.colGap, y: 20, width: qw, height: m.rowH), CGRect(x: 10 + qw + m.colGap, y: 20 + m.rowH + m.rowGap, width: qw, height: m.rowH)], what)
                    XCTAssertEqual(all.first { $0.lane == 3 && $0.kind == .track }?.rect.minY, 20 + 2 * m.rowH + m.rowGap + m.quarterGap, "\(what): lane 4 is bottom-right")
                    let up = marks.filter { !$0.bottomRow }, down = marks.filter { $0.bottomRow }
                    XCTAssertEqual(up.isEmpty, !top, what); XCTAssertEqual(down.isEmpty, !bottom, what)
                    let q = tracks[0].rect
                    if top {
                        XCTAssertEqual(up.map(\.rect.minX).min()!, drum ? q.minX + 0 : q.minX, accuracy: 1e-9, "\(what): the top row grows from the left edge")
                        if drum { XCTAssertEqual(up.count, Int((0.5 * qw / m.pitch).rounded()), what); XCTAssertTrue(up.allSatisfy { $0.kind == .dot && $0.rect.width == m.dot }, what); XCTAssertEqual(up[1].rect.minX - up[0].rect.minX, m.pitch, accuracy: 1e-9) }
                        else { XCTAssertEqual(up.map(\.kind), [K.bar], what); XCTAssertEqual(up[0].rect.width, 0.5 * qw, accuracy: 1e-9, what) }
                    }
                    if bottom {
                        XCTAssertEqual(down.map(\.rect.maxX).max()!, q.maxX - (drum ? (m.block - m.kitDot) / 2 : 0), accuracy: 1e-9, "\(what): the bottom row grows from the right edge")
                        XCTAssertEqual(down.count, Int(((drum ? 0.25 : 0.5) * qw / m.pitch).rounded()), what)
                        XCTAssertTrue(down.allSatisfy { $0.kind == (drum ? K.dot : .block) && $0.rect.width == (drum ? m.kitDot : m.block) && $0.rect.minX >= q.minX - 1e-9 }, what)
                    }
                }
            }
            // §1.5: a part that plays with any hits shows at least one mark (riff: 2 pt), and never more than fit
            var thin = FourfoldSceneThumbLane(drum: false, top: .init(plays: true, density: 0.001), bottom: .init(plays: true, density: 0.001))
            var marks = fourfoldSceneThumbMarks([thin], in: box, metrics: m).filter { $0.kind != .track }
            XCTAssertEqual(marks.map(\.kind), [K.bar, .block], name); XCTAssertEqual(marks[0].rect.width, 2, name)
            thin = FourfoldSceneThumbLane(drum: true, top: .init(plays: true, density: 1), bottom: .init(plays: true, density: 0))
            marks = fourfoldSceneThumbMarks([thin], in: box, metrics: m).filter { $0.kind != .track }
            XCTAssertTrue(marks.allSatisfy { !$0.bottomRow && $0.rect.maxX <= box.minX + qw + 1e-9 }, "\(name): no hits, no mark; a full row stays inside its quarter"); XCTAssertGreaterThan(marks.count, 3)
        }
        // the header's PLAY masters are not in a scene
        var d = Self.busy(); fourfoldCaptureScene(2, in: &d); let before = FourfoldSceneTabState(document: d).slots[2]
        d.drumMaster = false; d.swapMaster = false
        XCTAssertEqual(FourfoldSceneTabState(document: d).slots[2], before)
        XCTAssertEqual(FourfoldScenesLayout.thumbH, 8 + 17)
    }

    // MARK: SCENE PICTURES (Paul 2026-12-26): a slot shows its scene's four lanes in a 2 × 2 — each lane's steps, and a rail for each of its parts that will play

    /// The picture's marks: a 2 × 2 of lane quarters in the lane cards' places, a box for every step across the quarter's whole width, RIFF's rail along the top and STACK's along the bottom, at the sizes the slot gives.
    func testAScenePictureIsATwoByTwoOfLaneStrips() {
        typealias K = FourfoldScenePictureMark.Kind
        typealias P = FourfoldScenePictureMetrics
        typealias L = FourfoldScenesLayout
        // the reference slot: the block stands under the number, 6 from the sides and the foot
        let slot = CGSize(width: 85.4, height: 54.5), block = L.picture(in: slot), box = L.pictureBox(block), m = P(box: box.size), q = m.quarter
        XCTAssertEqual(block.minX, 6); XCTAssertEqual(block.maxX, slot.width - 6, accuracy: 1e-9); XCTAssertEqual(block.minY, L.slotInset + L.numberSize, accuracy: 1e-9); XCTAssertEqual(block.maxY, slot.height - 6, accuracy: 1e-9)
        XCTAssertEqual(q.width, (box.width - 4) / 2, accuracy: 1e-9); XCTAssertEqual(q.height, 10.75, accuracy: 1e-9); XCTAssertEqual(m.rowGap, 3); XCTAssertEqual(m.rail, 1.5); XCTAssertEqual(m.railGap, 1); XCTAssertEqual(m.stepH, 5.75, accuracy: 1e-9)
        XCTAssertEqual(m.inset, 0, accuracy: 1e-9)
        let on = EuclideousMasterPip.filled(opacity: 1)
        let lanes = [FourfoldSceneLaneLook(boxes: [true, false, false, true, false, false, true, false], first: on, second: .outline),
                     FourfoldSceneLaneLook(boxes: (0..<16).map { $0 % 4 == 0 }, first: .outline, second: on),
                     FourfoldSceneLaneLook(boxes: [true, false, true, false, false], first: .outline, second: .empty),
                     FourfoldSceneLaneLook(boxes: [false, false, false], first: on, second: on)]
        let marks = fourfoldScenePictureMarks(lanes, in: box)
        XCTAssertEqual(Set(marks.map(\.lane)), [0, 1, 2, 3])
        for l in 0..<4 {
            let mine = marks.filter { $0.lane == l }, steps = mine.filter { $0.kind != .rail }, rails = mine.filter { $0.kind == .rail }, what = "lane \(l + 1)"
            // lane 1 top-left, 2 top-right, 3 bottom-left, 4 bottom-right
            let x = box.minX + CGFloat(l % 2) * (q.width + P.colGap), y = box.minY + CGFloat(l / 2) * (q.height + m.rowGap), frame = CGRect(x: x, y: y, width: q.width, height: q.height)
            XCTAssertTrue(mine.allSatisfy { frame.insetBy(dx: -1e-6, dy: -1e-6).contains($0.rect) }, "\(what): in its own quarter")
            // a box for every step, a hit where the strip has one, across the quarter's whole width whatever their number
            XCTAssertEqual(steps.map { $0.kind == .hit }, lanes[l].boxes, what)
            let s = P.steps(width: q.width, count: lanes[l].boxes.count)
            XCTAssertEqual(steps.first!.rect.minX, x, accuracy: 1e-9, what); XCTAssertEqual(steps.last!.rect.maxX, x + q.width, accuracy: 1e-9, what)
            XCTAssertTrue(steps.allSatisfy { abs($0.rect.width - s.step) < 1e-9 && abs($0.rect.minY - (y + m.rail + m.railGap)) < 1e-9 && abs($0.rect.height - m.stepH) < 1e-9 }, what)
            XCTAssertTrue(zip(steps, steps.dropFirst()).allSatisfy { abs($1.rect.minX - $0.rect.maxX - s.gap) < 1e-9 }, "\(what): one gap between two steps")
            XCTAssertGreaterThanOrEqual(s.step, 1.45, "\(what): a step can be seen (sixteen steps at the reference: 3 px and a 1 px gap)"); XCTAssertGreaterThanOrEqual(s.gap, 0.5, what)
            // the rails: along the quarter's top when the first part will play, along its foot when the second will; a part that is off, or has nothing to play, has none
            XCTAssertEqual(rails.filter { !$0.second }.map(\.rect), lanes[l].first.lit ? [CGRect(x: x, y: y, width: q.width, height: m.rail)] : [], what)
            XCTAssertEqual(rails.filter { $0.second }.map(\.rect), lanes[l].second.lit ? [CGRect(x: x, y: y + q.height - m.rail, width: q.width, height: m.rail)] : [], what)
            XCTAssertTrue(rails.allSatisfy { r in steps.allSatisfy { r.second ? $0.rect.maxY <= r.rect.minY - m.railGap + 1e-9 : $0.rect.minY >= r.rect.maxY + m.railGap - 1e-9 } }, "\(what): clear of the steps")
            // a lane neither of whose parts will play: its hits are dim
            XCTAssertEqual(lanes[l].silent, l == 2, what); XCTAssertTrue(steps.allSatisfy { $0.dim == ($0.kind == .hit && l == 2) }, what)
        }
        XCTAssertEqual(marks.filter { $0.kind == .rail }.map(\.lane), [0, 1, 3, 3]); XCTAssertEqual(marks.filter { $0.kind == .rail }.map(\.second), [false, true, false, true])
        XCTAssertEqual(fourfoldScenePictureMarks(lanes, in: CGRect(x: 0, y: 0, width: P.colGap, height: box.height)), [], "no room for a step: nothing is drawn")
        XCTAssertEqual(fourfoldScenePictureMarks(lanes, in: CGRect(x: 0, y: 0, width: 60, height: 8)), [], "no height for a step: nothing is drawn")
        // the block grows with its slot, from the old thumbnail's 25 to 54, and keeps its foot; under 49 the smallest one stands over the number and is flagged, as the old one was
        for (h, quarterH, over) in [(44.0, 8.0, true), (48.9, 8.0, true), (49.0, 8.0, false), (54.5, 10.75, false), (68.0, 17.0, false), (75.3, 20.65, false), (120.0, 22.0, false)] {
            let b = L.picture(in: CGSize(width: 85.4, height: h)), pm = P(box: L.pictureBox(b).size), what = "a slot \(h) tall"
            XCTAssertEqual(b.maxY, h - 6, accuracy: 1e-9, what); XCTAssertEqual(pm.quarter.height, quarterH, accuracy: 1e-9, what); XCTAssertEqual(b.minY < L.slotInset + L.numberSize - 1e-9, over, what)
            XCTAssertGreaterThanOrEqual(pm.stepH, 3 - 1e-9, what); XCTAssertEqual(pm.inset, 0, accuracy: 1e-9, what)
            XCTAssertTrue((1.5...2).contains(pm.rail) && (1...1.5).contains(pm.railGap) && (3...4).contains(pm.rowGap), what)
        }
        XCTAssertEqual(L.pictureMinH, 25); XCTAssertEqual(L.pictureMaxH, 54); XCTAssertEqual(L.pictureMinH, L.thumbH, "a slot too short for the old thumbnail is too short for the picture, and no other")
        // at every full size the picture clears its slot's number, and sixteen steps are 3 px with a 1 px gap at least
        for size in [EuclideousScaleToFit.landscapeRef, EuclideousScaleToFit.portraitRef, CGSize(width: 1210, height: 834), CGSize(width: 1366, height: 1024), CGSize(width: 1376, height: 1032), CGSize(width: 834, height: 1210),
                     CGSize(width: 1024, height: 1366), CGSize(width: 1032, height: 1376)] {
            let page = euclideousPageLayout(size: euclideousScaleToFit(size).renderSize), body = euclideousSeqTabBodySize(panelWidth: page.seq.width, panelHeight: page.seq.height), s = L(body: body).slots[0].size
            let b = L.picture(in: s), pm = P(box: L.pictureBox(b).size), sixteen = P.steps(width: pm.quarter.width, count: 16)
            XCTAssertGreaterThanOrEqual(b.minY, L.slotInset + L.numberSize - 1e-9, "\(size)"); XCTAssertGreaterThanOrEqual(pm.stepH, 5.7, "\(size): steps \(pm.stepH) tall")
            XCTAssertGreaterThanOrEqual(sixteen.step, 1.5, "\(size)"); XCTAssertEqual(sixteen.gap, 0.5, "\(size)")
        }
        // the rest cell is the lane strip's own
        let rest = LaneStripBandMetrics.stepFill
        XCTAssertEqual(L.pictureRest, UInt32(rest.r) << 16 | UInt32(rest.g) << 8 | UInt32(rest.b))
    }
    /// What a quarter reads from a lane: the masters' own answer to "will this part play", and nothing of the header's masters.
    func testAScenePicturesPartsAreTheMastersPips() {
        let on = EuclideousMasterPip.filled(opacity: 1)
        func look(_ edit: (inout EuclidLine) -> Void) -> FourfoldSceneLaneLook {
            var l = EuclidLine(); l.steps = 8; l.pulses = 3; edit(&l)
            let got = FourfoldSceneLaneLook(lane: 1, lines: [EuclidLine(), l, EuclidLine(), EuclidLine()])
            XCTAssertEqual([got.first, got.second], euclideousLanePartPips(l)); XCTAssertEqual(got.drum, l.laneModeResolved == .drum)
            return got
        }
        // MELODIC: RIFF is its PLAY; STACK is its PLAY and a note selected, and without a note it has nothing to show
        var a = look { $0.riffOn = true; $0.notesOn = true; $0.notesLitOrder = [0, 2] }
        XCTAssertEqual([a.first, a.second], [on, on]); XCTAssertFalse(a.silent); XCTAssertFalse(a.drum)
        XCTAssertEqual(a.boxes, euclideousNoteViewPattern(pulses: 3, steps: 8, rotate: 0, tilt: 0))
        a = look { $0.riffOn = false; $0.notesOn = false; $0.notesLitOrder = [0, 2] }; XCTAssertEqual([a.first, a.second], [.outline, .outline]); XCTAssertTrue(a.silent)
        a = look { $0.riffOn = true; $0.notesOn = true }; XCTAssertEqual([a.first, a.second], [on, .empty], "PLAY STACK with no note selected: nothing for it to play")
        a = look { $0.riffOn = false; $0.notesOn = true; $0.notesLitOrder = [3] }; XCTAssertEqual([a.first, a.second], [.outline, on]); XCTAssertFalse(a.silent)
        // DRUM: DRUM is its PLAY; KIT is the second drum on and its PLAY, and with the second drum off it has nothing to show
        a = look { $0.laneMode = .drum; $0.riffOn = true; $0.swapOn = true; $0.notesOn = true }; XCTAssertEqual([a.first, a.second], [on, on]); XCTAssertTrue(a.drum)
        a = look { $0.laneMode = .drum; $0.riffOn = true; $0.swapOn = true; $0.notesOn = false }; XCTAssertEqual([a.first, a.second], [on, .outline])
        a = look { $0.laneMode = .drum; $0.riffOn = false; $0.swapOn = false; $0.notesOn = true }; XCTAssertEqual([a.first, a.second], [.outline, .empty]); XCTAssertTrue(a.silent)
        // a lane with no hits plays nothing, whatever its PLAY buttons say (as the header's masters show it)
        a = look { $0.pulses = 0; $0.riffOn = true; $0.notesOn = true; $0.notesLitOrder = [0] }; XCTAssertEqual([a.first, a.second], [.outline, .outline]); XCTAssertEqual(a.boxes, [Bool](repeating: false, count: 8))
        // the read the header makes, part by part
        for drum in [false, true] { for first in [false, true] { for second in [false, true] { for has in [false, true] {
            var l = EuclidLine(); l.laneMode = drum ? .drum : .melodic; l.riffOn = first; l.notesOn = second
            if drum { l.swapOn = has } else if has { l.notesLitOrder = [1] }
            XCTAssertEqual(euclideousLanePartIsOn(l, second: false), first); XCTAssertEqual(euclideousLanePartIsOn(l, second: true), second && has, "\(drum) \(second) \(has)"); XCTAssertEqual(euclideousLaneSecondPartHasSomething(l), has)
        } } } }
        // a stored scene: the retired lane switch is the live lane's, the header's masters are nobody's
        var d = Self.busy()
        d.euclideousSoloMask = nil; d.euclideousPartSoloMask = nil; d.euclideousOutputSoloMask = nil   // (what a scene's own solos do to its picture, OUT GRID amendment 1 §3.14: `OutKeysTests.testASlotsPictureLeavesOutWhatItsSceneSilences`)
        var lines = d.euclideousLinesResolved; lines[0].notesOn = true; lines[0].notesLitOrder = [0, 4]; lines[2].laneMode = .drum; lines[2].swapOn = true; lines[2].notesOn = true; d.euclideousLines = lines
        fourfoldCaptureScene(6, in: &d)
        let slot = FourfoldSceneTabState(document: d).slots[6]
        XCTAssertTrue(slot.filled); XCTAssertEqual(slot.picture.count, 4)
        XCTAssertEqual(slot.picture.map { $0.boxes.count }, [11, 12, 13, 14]); XCTAssertEqual(slot.picture.map { $0.boxes.filter { $0 }.count }, [4, 5, 6, 7])
        XCTAssertEqual(slot.picture.map(\.first), [on, .outline, on, on]); XCTAssertEqual(slot.picture.map(\.second), [on, .empty, on, .empty]); XCTAssertEqual(slot.picture.map(\.drum), [false, false, true, false])
        d.riffMaster = false; d.stackMaster = false; d.drumMaster = false; d.swapMaster = false
        XCTAssertEqual(FourfoldSceneTabState(document: d).slots[6], slot, "the masters are not in a scene")
        lines = d.euclideousLinesResolved; lines[3].enabled = false; d.euclideousLines = lines
        XCTAssertEqual(FourfoldSceneTabState(document: d).slots[6].picture[3].first, .outline, "a lane switched off stays off when the scene lands: no rail")
        XCTAssertEqual(FourfoldSceneTabState(document: d).slots[6].picture[3].boxes, slot.picture[3].boxes)
        // the audio unit keeps each slot's picture while its scene stands: the same pictures, and new ones when a lane's switch or the scene changes
        var memo = FourfoldScenePictureMemo()
        let kept = FourfoldSceneTabState(document: d, memo: &memo)
        XCTAssertEqual(kept, FourfoldSceneTabState(document: d)); XCTAssertEqual(FourfoldSceneTabState(document: d, memo: &memo), kept)
        lines = d.euclideousLinesResolved; lines[3].enabled = nil; lines[0].pulses = 9; d.euclideousLines = lines
        XCTAssertEqual(FourfoldSceneTabState(document: d, memo: &memo).slots[6].picture[3].first, on, "the lane's switch is on again"); XCTAssertEqual(FourfoldSceneTabState(document: d, memo: &memo), FourfoldSceneTabState(document: d))
        fourfoldCaptureScene(6, in: &d)
        XCTAssertEqual(FourfoldSceneTabState(document: d, memo: &memo).slots[6].picture[0].boxes.filter { $0 }.count, 9, "captured again: its picture is the new scene's"); XCTAssertEqual(FourfoldSceneTabState(document: d, memo: &memo), FourfoldSceneTabState(document: d))
    }
    /// The boxes a quarter draws are the lane strip's: the three reads the page's strip plan makes, each against the function it calls.
    func testAScenePicturesBoxesAreTheLaneStrips() {
        func lines(_ edit: (inout [EuclidLine]) -> Void) -> [EuclidLine] {
            var ls = (0..<4).map { i -> EuclidLine in var l = EuclidLine(); l.steps = 8 + 2 * i; l.pulses = 3 + i; l.rotate = i; return l }
            edit(&ls); return ls
        }
        func own(_ l: EuclidLine) -> [Bool] {
            let n = max(2, min(16, l.steps))
            return euclideousNoteViewPattern(pulses: l.pulses, steps: n, rotate: l.rotate, tilt: l.tiltResolved, patternMiss: l.patternMissResolved, customHits: l.customHitsResolved(n))
        }
        // a lane's own pattern: HITS, STEPS, OFFSET, TILT, a hand-drawn one, FLIP — in every direction the boxes are the same ones
        for steps in [2, 3, 5, 8, 11, 16, 40] { for pulses in [0, 1, 3, steps] { for rotate in [0, 1, 5] { for dir in EuclidDir.allCases {
            let ls = lines { $0[1].steps = steps; $0[1].pulses = pulses; $0[1].rotate = rotate; $0[1].direction = dir }
            XCTAssertEqual(euclideousLaneStripBoxes(lane: 1, lines: ls), own(ls[1]), "\(pulses) of \(steps), offset \(rotate), \(dir)")
        } } } }
        var ls = lines { $0[2].tilt = 0.6 }; XCTAssertEqual(euclideousLaneStripBoxes(lane: 2, lines: ls), own(ls[2])); XCTAssertNotEqual(own(ls[2]), euclideousNoteViewPattern(pulses: 5, steps: 12, rotate: 2, tilt: 0), "the fixture's TILT moves a hit")
        ls = lines { $0[0].customHits = [true, true, false, false, false, true, false, false] }; XCTAssertEqual(euclideousLaneStripBoxes(lane: 0, lines: ls), [true, true, false, false, false, true, false, false])
        ls = lines { $0[0].patternMiss = true }; XCTAssertEqual(euclideousLaneStripBoxes(lane: 0, lines: ls), own(ls[0])); XCTAssertEqual(euclideousLaneStripBoxes(lane: 0, lines: ls).filter { $0 }.count, 5)
        // EUCLID FROM: a following lane shows its root's shape, turned by its own offset
        ls = lines { $0[3].euclidFrom = 0; $0[3].euclidFromOffset = 2 }
        XCTAssertEqual(euclideousLaneStripBoxes(lane: 3, lines: ls), euclideousNoteViewPattern(pulses: 3, steps: 8, rotate: 2, tilt: 0)); XCTAssertEqual(euclideousLaneStripBoxes(lane: 3, lines: ls), own(euclideousEffectiveLine(ls, 3)))
        // a borrowed RHYTHM: the source's finished pattern over the source's boxes, as `euclideousEffectivePattern` gives it
        for mode in [EuclideousAnswerRhythmMode.copy, .fill] {
            ls = lines { $0[2].answerRhythmOn = true; $0[2].answerRhythmMode = mode; $0[2].listenSource = 1 }
            let e = euclideousEffectivePattern(lane: 2, lines: ls)!
            XCTAssertTrue(e.followsPartner, "\(mode)"); XCTAssertEqual(euclideousLaneStripBoxes(lane: 2, lines: ls), Array(e.buf.prefix(e.n)), "\(mode)"); XCTAssertEqual(e.n, 10)
        }
        // a fractional OFFSET or a fine TILT: each hit in the box its start falls in — the tick-space layout of the walk config the page's strip reads
        for (name, edit) in [("a fractional OFFSET", { (l: inout EuclidLine) in l.offsetFraction = 0.5 }), ("a fine TILT", { (l: inout EuclidLine) in l.tiltFine = 0.37 }),
                             ("both, backwards", { (l: inout EuclidLine) in l.offsetFraction = 0.75; l.tiltFine = -0.61; l.direction = .bkw }), ("both, PING-PONG", { (l: inout EuclidLine) in l.offsetFraction = 0.25; l.tiltFine = 0.8; l.direction = .pingpong })] {
            ls = lines { edit(&$0[1]) }
            let cfg = euclideousWalkLaneConfig(lane: 1, lines: ls, cyc: 4, resetSpanBars: 0, lanesSeqRate: .oneBar, lanesSeqLen: 8)!
            XCTAssertFalse(cfg.timing.isNone, name)
            var want = [Bool](repeating: false, count: 10)
            for h in euclideousLapHitSteps(layoutCells: cfg.buf, n: 10, dir: ls[1].directionResolved) { want[h.bufIdx] = true }
            XCTAssertEqual(euclideousLaneStripBoxes(lane: 1, lines: ls), want, name); XCTAssertTrue(want.contains(true), name)
        }
        XCTAssertEqual(euclideousLaneStripBoxes(lane: 7, lines: lines { _ in }), []); XCTAssertEqual(euclideousLaneStripBoxes(lane: 0, lines: []), [])
    }
    /// SEQ ferry 1 §4.1: the list of landings the page reads when it runs again — reverts in a row are one, loads are each a step, and it cannot grow without end.
    func testTheLandingLogCoalescesRevertsAndIsBounded() {
        var d = Self.busy(); fourfoldCaptureScene(0, in: &d); let a = d.fourfoldScenesResolved[0]!
        d.euclideousKeyRoot = 5; fourfoldCaptureScene(1, in: &d); let b = d.fourfoldScenesResolved[1]!
        let step = FourfoldSceneStep(document: d, preset: false)
        var log: [FourfoldSceneLanding] = []
        fourfoldSceneLog(&log, add: .init(kind: .revert, before: nil, fields: a)); fourfoldSceneLog(&log, add: .init(kind: .revert, before: nil, fields: b))
        XCTAssertEqual(log, [.init(kind: .revert, before: nil, fields: b)], "the later revert alone")
        fourfoldSceneLog(&log, add: .init(kind: .load, before: step, fields: a)); fourfoldSceneLog(&log, add: .init(kind: .load, before: step, fields: b)); fourfoldSceneLog(&log, add: .init(kind: .revert, before: nil, fields: b))
        XCTAssertEqual(log.map(\.kind), [.revert, .load, .load, .revert], "a load is never folded away")
        for _ in 0..<100 { fourfoldSceneLog(&log, add: .init(kind: .load, before: step, fields: a)) }
        XCTAssertEqual(log.count, 32); XCTAssertEqual(log.last?.fields, a)
        // rewriting the history for two reverts in a row leaves what the second alone leaves
        var s0 = snap(d); s0.resetSpanBars = 1; s0.keyRoot = 1; var s1 = s0; s1.keyRoot = 2; var s2 = s1; s2.resetSpanBars = 2; var cur = s2; cur.keyRoot = 3   // a step outside the scene fields between edits inside them
        let one = fourfoldSceneRewriteHistory(past: [s0, s1, s2], future: [], current: cur, scene: a)
        let two = fourfoldSceneRewriteHistory(past: one.past, future: one.future, current: cur.withSceneFields(a), scene: b)
        let only = fourfoldSceneRewriteHistory(past: [s0, s1, s2], future: [], current: cur, scene: b)
        XCTAssertEqual(two.past, only.past); XCTAssertEqual(two.future, only.future); XCTAssertEqual(only.past.count, 1, "the step outside the scene fields is kept")
    }
    /// FOURFOLD CONTROLLER (2026-12-25): a set played from a Controller while the page is away. However long the list, every undo step the page makes of it is one scene as it was, under its own name, and the first goes back to where the page left off.
    func testEveryUndoStepOfALongListOfLandingsIsOneScene() {
        var d = Self.busy(); for k in 0..<5 { d.euclideousKeyRoot = k + 1; fourfoldCaptureScene(k, in: &d) }      // five scenes, told apart by their key; the last is playing
        for count in [1, 31, 32, 33, 40, 200] {
            var now = d, log: [FourfoldSceneLanding] = [], played = [4]
            for n in 0..<count {
                let slot = (n * 3 + 1) % 5, scene = now.fourfoldScenesResolved[slot]!, before = FourfoldSceneStep(document: now, preset: false)
                scene.apply(to: &now); now.fourfoldActiveScene = slot; played.append(slot); fourfoldSceneLog(&log, add: .init(kind: .load, before: before, fields: scene))
            }
            XCTAssertEqual(log.count, min(count, 32))
            // as `FourfoldRootView.sceneDrain` reads it
            var page = snap(d), steps: [EuclideousUndoSnapshot] = []
            for e in log { var s = page; s.sceneStep = e.before; steps.append(s); page = page.withSceneFields(e.fields) }
            XCTAssertTrue(steps.allSatisfy { $0.keyRoot == $0.sceneStep!.active! + 1 }, "\(count) landings: a step with one scene's name and another's lanes")
            XCTAssertEqual(steps.first?.sceneStep?.active, 4, "\(count): the first step is where the page left off"); XCTAssertEqual(steps.dropFirst().map { $0.sceneStep!.active! }, Array(played.dropLast().suffix(log.count - 1)), "\(count): the others in order"); XCTAssertEqual(page.keyRoot, now.euclideousKeyRoot)
        }
    }
    func testWhatTheTabShowsAndSays() {
        var d = Self.busy(); fourfoldCaptureScene(4, in: &d)
        var s = FourfoldSceneTabState(document: d); s.queued = 4
        XCTAssertEqual(s.slots[4].lanes[0].top.density, 4.0 / 11, accuracy: 1e-9); XCTAssertFalse(s.slots[3].filled); XCTAssertFalse(s.edited)
        XCTAssertEqual(FourfoldScenesAX.value(4, s), "playing, queued"); XCTAssertEqual(FourfoldScenesAX.value(3, s), "empty")
        d.euclideousKeyRoot = 1; s = FourfoldSceneTabState(document: d); XCTAssertEqual(FourfoldScenesAX.value(4, s), "playing, edited")
        XCTAssertEqual([0, 1, 8].map(FourfoldScenesAX.revert), ["off", "every bar", "every 8 bars"]); XCTAssertEqual([0, 1, 2, 4, 8].map(fourfoldSceneRevertText), ["OFF", "1 BAR", "2 BAR", "4 BAR", "8 BAR"])
    }
    func testWhichFingersHoldARevertOff() {
        XCTAssertFalse(fourfoldSceneHeld(touches: 0, performance: 0)); XCTAssertTrue(fourfoldSceneHeld(touches: 1, performance: 0), "a slot, a slider, a pad puck")
        XCTAssertFalse(fourfoldSceneHeld(touches: 1, performance: 1), "a held ribbon"); XCTAssertTrue(fourfoldSceneHeld(touches: 2, performance: 1), "…and a slider beside it")
    }
}
