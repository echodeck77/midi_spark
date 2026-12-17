//  FourfoldScenes.swift
//  SCENES capture tab (ferry 2026-12-17, `Docs/ferry-scenes-capture.md`) — the model and every decision that needs no view and no render thread. Foundation only; § numbers are the ferry's.
//
//  A scene is a copy of the SCENE FIELDS (§1.2). `FourfoldSceneFields` is the ONE list: capture, load, compare, undo and the tests all go through it. DEV BUILDS ONLY (§0): `fourfoldScenesEnabled`.

import Foundation

// MARK: - §0 the flag

/// §0.1 — the same `#if DEBUG` convention as the reel and the emitter VEL tab. Read through default parameters, because the macOS test target is a DEBUG build.
#if DEBUG
let fourfoldScenesEnabled = true
#else
let fourfoldScenesEnabled = false
#endif

// MARK: - §1.1 the settings

/// When a tapped scene takes over. An unknown stored value reads BAR (the default).
enum FourfoldSceneSwitch: String, Codable, CaseIterable {
    case now = "NOW", bar = "BAR"
    init(from decoder: Decoder) throws { self = FourfoldSceneSwitch(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .bar }
}
/// What the playheads do when a scene lands. An unknown stored value reads RESTART (the default).
enum FourfoldScenePlayheads: String, Codable, CaseIterable {
    case restart = "RESTART", carry = "CARRY"
    init(from decoder: Decoder) throws { self = FourfoldScenePlayheads(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .restart }
}
let fourfoldSceneCount = 16
/// REVERT's values in tap order (§4.4); 0 is OFF.
let fourfoldSceneRevertValues = [0, 1, 2, 4, 8]
func fourfoldSceneRevertNext(_ v: Int) -> Int {
    let i = fourfoldSceneRevertValues.firstIndex(of: v) ?? 0
    return fourfoldSceneRevertValues[(i + 1) % fourfoldSceneRevertValues.count]
}

// MARK: - §1.2 / §1.4 the field table

/// The stored `PluginState` fields a scene holds. Every other stored field is named, with its reason, in `FourfoldScenesTests.notSceneFields`: a field in neither list fails `testEveryStoredFieldIsInTheTableOnce`, so a new one has to be placed.
let fourfoldSceneDocumentFields: Set<String> = ["euclideousLines", "euclideousRiff", "riffs", "activeRiff", "riffPoly", "polyRiff", "euclideousGridChance", "velocityGrid", "velocityLevels", "gateGrid", "minNoteMs", "euclideousAllChain",
    "euclideousKeyRoot", "euclideousKeyType", "euclideousOutputMutes", "euclideousEmitterRatchets", "euclideousEmitterCCs",
    "euclideousSourcePlan", "euclideousNoteSource", "defaultKitNotes", "defaultKitVel", "defaultKitIsCustom", "euclideousChordSets"]
/// A lane is a scene field whole, except these: the retired lane PLAY / STOP (undo leaves it alone too) and the inert MASK. Both stay the live lane's own when a scene lands.
let fourfoldSceneLineFieldsKeptLive: Set<String> = ["enabled", "mask"]

// MARK: - §1.2 the scene fields as one value

/// Amendment 1 §2.1 — everything stored for ONE chord grid: its chords and how it steps. A grid is kept in a `MachineParams`, so this names the fields that are a grid's (`testASceneHoldsEveryStoredChordGridField`). Raw, like every scene field.
struct FourfoldSceneChordGrid: Codable, Equatable {
    var degrees: [Int]? = nil, colours: [Int]? = nil
    var steps: Int? = nil, rotate: Int? = nil
    var rate: StepRate? = nil
    var voicing: ChordVoicing? = nil
    var spread: ChordSpread? = nil
    var advanceUnit: ChordsAdvanceUnit? = nil
    var advanceLane: Int? = nil, advanceEvery: Int? = nil
    var restartOn: Bool? = nil
    var restartUnit: ChordsRestartUnit? = nil
    var restartLane: Int? = nil, restartEvery: Int? = nil
    var honourRestarts: Bool? = nil
    init(_ p: MachineParams) {
        degrees = p.chordsDegrees; colours = p.chordsColours; steps = p.chordsSteps; rotate = p.chordsRotate; rate = p.chordsRate; voicing = p.chordsVoicing; spread = p.chordsSpread
        advanceUnit = p.advanceUnit; advanceLane = p.advanceLane; advanceEvery = p.advanceEvery
        restartOn = p.restartOn; restartUnit = p.restartUnit; restartLane = p.restartLane; restartEvery = p.restartEvery; honourRestarts = p.honourRestarts
    }
    func apply(to p: inout MachineParams) {
        p.chordsDegrees = degrees; p.chordsColours = colours; p.chordsSteps = steps; p.chordsRotate = rotate; p.chordsRate = rate; p.chordsVoicing = voicing; p.chordsSpread = spread
        p.advanceUnit = advanceUnit; p.advanceLane = advanceLane; p.advanceEvery = advanceEvery
        p.restartOn = restartOn; p.restartUnit = restartUnit; p.restartLane = restartLane; p.restartEvery = restartEvery; p.honourRestarts = honourRestarts
    }
}
/// Do two chord grids hold the same thing? By what they resolve to, so a chord changed and changed back is no edit.
func fourfoldSceneChordGridsEqual(_ a: MachineParams, _ b: MachineParams) -> Bool {
    a.chordsDegreesResolved16() == b.chordsDegreesResolved16() && a.chordsColoursResolved16() == b.chordsColoursResolved16() && a.chordsVoicingResolved == b.chordsVoicingResolved && a.chordsSpreadResolved == b.chordsSpreadResolved
        && a.chordsAdvanceConfig == b.chordsAdvanceConfig && a.honourRestartsResolved == b.honourRestartsResolved
}

struct FourfoldSceneFields: Codable, Equatable {
    var lines: [EuclidLine] = []
    var riff: EuclideousRiff? = nil
    var riffs: [EuclideousRiff]? = nil
    var activeRiff: Int? = nil
    var riffPoly: Bool? = nil
    var polyRiff: EuclideousPolyRiff? = nil
    var gridChance: EuclideousGridChance? = nil
    var velocityGrid: [UInt8]? = nil
    var velocityLevels: [UInt8]? = nil
    var gateGrid: [UInt8]? = nil
    var minNoteMs: Int? = nil
    var allChain: [UInt8]? = nil
    var keyRoot: Int? = nil
    var keyType: ScaleType? = nil
    var outputMutes: EuclideousOutputMutes? = nil
    var ratchets: EmitterRatchetSet? = nil
    var ccs: EmitterCCSet? = nil
    var sourcePlan: SourcePlan? = nil
    var noteSource: EuclideousLaneSource? = nil
    var defaultKitNotes: [UInt8]? = nil
    var defaultKitVel: [UInt8]? = nil
    var defaultKitIsCustom: Bool? = nil
    /// Amendment 1 §2.5: both chord grids. nil = a slot captured before it: loading it leaves the grids alone, and they are never an edit of it.
    var chords: [FourfoldSceneChordGrid]? = nil

    /// The ONE read (§2.1).
    init(document d: PluginState) {
        lines = d.euclideousLinesResolved
        riff = d.euclideousRiff; riffs = d.riffs; activeRiff = d.activeRiff; riffPoly = d.riffPoly; polyRiff = d.polyRiff
        gridChance = d.euclideousGridChance
        velocityGrid = d.velocityGrid; velocityLevels = d.velocityLevels; gateGrid = d.gateGrid; minNoteMs = d.minNoteMs; allChain = d.euclideousAllChain
        keyRoot = d.euclideousKeyRoot; keyType = d.euclideousKeyType
        outputMutes = d.euclideousOutputMutes; ratchets = d.euclideousEmitterRatchets; ccs = d.euclideousEmitterCCs
        sourcePlan = d.euclideousSourcePlan; noteSource = d.euclideousNoteSource
        defaultKitNotes = d.defaultKitNotes; defaultKitVel = d.defaultKitVel; defaultKitIsCustom = d.defaultKitIsCustom
        chords = d.euclideousChordSetsResolved.map(FourfoldSceneChordGrid.init)
    }
    /// The ONE write (§2.5): every scene field onto the document, raw. A locked lane keeps its held fields (§2.9).
    func apply(to d: inout PluginState) {
        let live = d.euclideousLinesResolved
        d.euclideousLines = fourfoldSceneLines(lines, onto: live, locks: d.euclideousLocks ?? [])
        d.euclideousRiff = riff; d.riffs = riffs; d.activeRiff = activeRiff; d.riffPoly = riffPoly; d.polyRiff = polyRiff
        d.euclideousGridChance = gridChance
        d.velocityGrid = velocityGrid; d.velocityLevels = velocityLevels; d.gateGrid = gateGrid; d.minNoteMs = minNoteMs; d.euclideousAllChain = allChain
        d.euclideousKeyRoot = keyRoot; d.euclideousKeyType = keyType
        d.euclideousOutputMutes = outputMutes; d.euclideousEmitterRatchets = ratchets; d.euclideousEmitterCCs = ccs
        d.euclideousSourcePlan = sourcePlan; d.euclideousNoteSource = noteSource
        d.defaultKitNotes = defaultKitNotes; d.defaultKitVel = defaultKitVel; d.defaultKitIsCustom = defaultKitIsCustom
        if let chords { d.euclideousChordSets = Self.chordSets(chords, onto: d.euclideousChordSetsResolved) }
    }
    static func chordSets(_ chords: [FourfoldSceneChordGrid], onto live: [MachineParams]) -> [MachineParams] {
        var sets = live
        for i in sets.indices where i < chords.count { chords[i].apply(to: &sets[i]) }
        return sets
    }
}

/// The scene's lanes laid over the live ones: the kept-live fields stay the live lane's, and so do a locked lane's held fields (§2.9).
func fourfoldSceneLines(_ scene: [EuclidLine], onto live: [EuclidLine], locks: [EuclideousLaneLock]) -> [EuclidLine] {
    var out = live
    for i in out.indices where i < scene.count {
        var l = scene[i]
        l.enabled = live[i].enabled; l.mask = live[i].mask
        if i < locks.count, locks[i].isLocked { LaneLockFields(line: live[i]).applied(to: &l) }
        out[i] = l
    }
    return out
}

// MARK: - §1.1 the sixteen slots

/// Sixteen slots, each empty or one scene. Decode-tolerant: an unreadable slot reads empty, and the document around it always loads.
struct FourfoldSceneBank: Codable, Equatable {
    private var slots: [FourfoldSceneFields?]
    init() { slots = Array(repeating: nil, count: fourfoldSceneCount) }
    private struct Slot: Codable { var scene: FourfoldSceneFields? ; init(_ s: FourfoldSceneFields?) { scene = s }
        private enum K: String, CodingKey { case scene }
        init(from d: Decoder) throws { scene = (try? d.container(keyedBy: K.self)).flatMap { try? $0.decodeIfPresent(FourfoldSceneFields.self, forKey: .scene) } }
        func encode(to e: Encoder) throws { var c = e.container(keyedBy: K.self); try c.encodeIfPresent(scene, forKey: .scene) } }
    init(from decoder: Decoder) throws {
        let read = (try? decoder.singleValueContainer().decode([Slot].self)) ?? []
        slots = (0..<fourfoldSceneCount).map { $0 < read.count ? read[$0].scene : nil }
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(slots.map { Slot($0) }) }
    subscript(i: Int) -> FourfoldSceneFields? {
        get { slots.indices.contains(i) ? slots[i] : nil }
        set { if slots.indices.contains(i) { slots[i] = newValue } }
    }
    var isEmpty: Bool { slots.allSatisfy { $0 == nil } }
}

extension PluginState {
    var fourfoldScenesResolved: FourfoldSceneBank { fourfoldScenes ?? FourfoldSceneBank() }
    var fourfoldSceneSwitchResolved: FourfoldSceneSwitch { fourfoldSceneSwitch ?? .bar }
    var fourfoldScenePlayheadsResolved: FourfoldScenePlayheads { fourfoldScenePlayheads ?? .restart }
    var fourfoldSceneRevertResolved: Int { fourfoldSceneRevert.flatMap { fourfoldSceneRevertValues.contains($0) ? $0 : nil } ?? 0 }
    /// A slot index, or nil. An index whose slot is empty reads nil: there is nothing to compare with or return to.
    var fourfoldActiveSceneResolved: Int? { fourfoldActiveScene.flatMap { fourfoldScenesResolved[$0] != nil ? $0 : nil } }
}

// MARK: - §1.5 edited

/// Do the lane's scene fields differ from the scene's lane? The lock fields compare as LOCK compares them (HITS 3 → 7 → 3 is no edit); the rest compare as stored. A locked lane's held fields are left out (§1.5).
func fourfoldSceneLineEdited(live: EuclidLine, scene: EuclidLine, locked: Bool) -> Bool {
    if !locked, euclideousLockDeviated(line: live, from: LaneLockFields(line: scene)) { return true }
    var s = scene
    s.enabled = live.enabled; s.mask = live.mask
    LaneLockFields(line: live).applied(to: &s)
    return s != live
}
/// §1.5 for a whole document against one scene. Session fields compare by what they resolve to, so "never stored" equals the default.
func fourfoldSceneDiffers(document d: PluginState, from scene: FourfoldSceneFields) -> Bool {
    let live = d.euclideousLinesResolved, locks = d.euclideousLocks ?? []
    for i in live.indices where i < scene.lines.count {
        if fourfoldSceneLineEdited(live: live[i], scene: scene.lines[i], locked: i < locks.count && locks[i].isLocked) { return true }
    }
    var t = d                       // the scene's session fields on the same document, so both sides resolve in one context
    scene.apply(to: &t)
    return d.riffsResolved != t.riffsResolved || d.activeRiffResolved != t.activeRiffResolved || (d.riffPoly ?? false) != (t.riffPoly ?? false) || d.polyRiff != t.polyRiff
        || d.euclideousGridChanceResolved != t.euclideousGridChanceResolved || d.velocityGridResolved != t.velocityGridResolved || d.gateGridResolved != t.gateGridResolved
        || d.minNoteMsResolved != t.minNoteMsResolved || d.allChainResolved != t.allChainResolved || d.euclideousKeyRootResolved != t.euclideousKeyRootResolved || d.euclideousKeyTypeResolved != t.euclideousKeyTypeResolved
        || d.euclideousOutputMutesResolved != t.euclideousOutputMutesResolved || d.euclideousEmitterRatchetsResolved != t.euclideousEmitterRatchetsResolved
        || d.euclideousEmitterCCsResolved != t.euclideousEmitterCCsResolved
        || d.sourcePlanResolved != t.sourcePlanResolved || d.euclideousNoteSourceResolved != t.euclideousNoteSourceResolved
        || d.defaultKitNotesResolved != t.defaultKitNotesResolved || d.defaultKitVelResolved != t.defaultKitVelResolved || d.defaultKitIsCustomResolved != t.defaultKitIsCustomResolved
        || !zip(d.euclideousChordSetsResolved, t.euclideousChordSetsResolved).allSatisfy { fourfoldSceneChordGridsEqual($0, $1) }
}
func fourfoldSceneEdited(document d: PluginState) -> Bool {
    guard let i = d.fourfoldActiveSceneResolved, let s = d.fourfoldScenesResolved[i] else { return false }
    return fourfoldSceneDiffers(document: d, from: s)
}

// MARK: - amendment 2: what a RESTART landing does to the chord grids

/// Do two grids hold the same PROGRESSION — the chords that play, their colours, and how the grid steps? Voicing, spread, the key, chords beyond STEPS and settings that do nothing are not part of it.
func fourfoldSceneSameProgression(_ a: MachineParams, _ b: MachineParams) -> Bool {
    func stepping(_ p: MachineParams) -> ChordsAdvanceConfig {
        var c = p.chordsAdvanceConfig
        c.rotate = ((c.rotate % max(1, c.steps)) + max(1, c.steps)) % max(1, c.steps)
        if c.advanceUnit == .time { c.advanceLane = 0; c.advanceEvery = 1 } else { c.rateBeats = 1 }
        if !c.restartOn { c.restartUnit = .bar; c.restartEvery = 1 }
        if c.restartUnit == .bar { c.restartLane = 0 }
        return c
    }
    let s = stepping(a)
    return s == stepping(b) && a.chordsDegreesResolved(steps: s.steps) == b.chordsDegreesResolved(steps: s.steps) && a.chordsColoursResolved16().prefix(s.steps) == b.chordsColoursResolved16().prefix(s.steps)
        && (!chordsCountsEvents(s) || a.honourRestartsResolved == b.honourRestartsResolved)
}
/// With RESTART: do both chord grids play on through this landing? Always through a revert. Through a load only when the scene being left and the one loaded hold the same progressions, as captured (an edit on the way out is no difference);
/// one grid that differs restarts both, so they stay in step. Loading the scene that is already active starts them again.
func fourfoldSceneKeepsChords(document d: PluginState, loading slot: Int, revert: Bool) -> Bool {
    if revert { return true }
    let bank = d.fourfoldScenesResolved, active = d.fourfoldActiveSceneResolved, live = d.euclideousChordSetsResolved
    guard active != slot, let to = bank[slot] else { return false }
    guard let next = to.chords else { return true }                     // an old slot changes no chords
    let here = active.flatMap { bank[$0]?.chords }.map { FourfoldSceneFields.chordSets($0, onto: live) } ?? live
    return zip(here, FourfoldSceneFields.chordSets(next, onto: live)).allSatisfy { fourfoldSceneSameProgression($0, $1) }
}
/// Both grids' origins when they play on through a landing that restarts the lanes. Each is asked where the progression it is about to play (`to`'s) has got to over the lanes as they have been playing (`from`'s).
func fourfoldSceneChordsCarried(from: PluginState, to: PluginState, landing: Double, barBeats: Double, startBeat: Double, chords: FourfoldChordOrigins) -> FourfoldChordOrigins {
    var out = chords
    let lines = from.euclideousLinesResolved, columns = from.polyRiffSnapResolved.on ? EuclideousPolyMetrics.columns : 8
    for (g, set) in to.euclideousChordSetsResolved.prefix(2).enumerated() {
        let cfg = set.chordsAdvanceConfig
        func schedule() -> EuclideousRestartScheduleSet? {
            chordsScheduleAsk(cfg, honourRestarts: set.honourRestartsResolved, allChain: from.allChainResolved).map {
                euclideousRestartScheduleSet(lines: lines, barBeats: barBeats, defaultRateBeats: 0.25, riffColumns: columns, allChain: $0.allChain, startBeat: startBeat, riffLanes: $0.riffLanes) }
        }
        var s = schedule()
        if let w = s, w.windowed, landing + barBeats > w.coveredUntil, EuclideousRestartScheduleMemo.shared.extend(w, untilBars: Int((landing / barBeats).rounded(.up)) + 1024) { s = schedule() }
        out[g] = chordsOriginCarried(cfg, landing: landing, schedule: s, barBeats: barBeats, start: chords[g])
    }
    return out
}

// MARK: - §2.1 / §2.5 the two document writes

func fourfoldCaptureScene(_ i: Int, in d: inout PluginState) {
    guard (0..<fourfoldSceneCount).contains(i) else { return }
    var b = d.fourfoldScenesResolved
    b[i] = FourfoldSceneFields(document: d)
    d.fourfoldScenes = b; d.fourfoldActiveScene = i
}
@discardableResult func fourfoldLoadScene(_ i: Int, in d: inout PluginState) -> Bool {
    guard let s = d.fourfoldScenesResolved[i] else { return false }
    s.apply(to: &d); d.fourfoldActiveScene = i
    return true
}

// MARK: - undo (§2.1, §2.5, §3.6)

/// What a capture, scene load or preset load step carries besides the page snapshot: the state undo has to put back that the snapshot does not hold. Its presence marks the step as one a revert never reaches past.
struct FourfoldSceneStep: Equatable {
    var bank: FourfoldSceneBank
    var active: Int?
    var defaultKitNotes: [UInt8]?, defaultKitVel: [UInt8]?, defaultKitIsCustom: Bool?
    /// Set on a preset load only: it replaces the three settings too (§1.6). A capture or a load leaves them as they are (§4.4).
    var settings: Settings? = nil
    struct Settings: Equatable { var sw: FourfoldSceneSwitch?; var playheads: FourfoldScenePlayheads?; var revert: Int? }

    init(document d: PluginState, preset: Bool) {
        bank = d.fourfoldScenesResolved; active = d.fourfoldActiveScene
        defaultKitNotes = d.defaultKitNotes; defaultKitVel = d.defaultKitVel; defaultKitIsCustom = d.defaultKitIsCustom
        if preset { settings = Settings(sw: d.fourfoldSceneSwitch, playheads: d.fourfoldScenePlayheads, revert: d.fourfoldSceneRevert) }
    }
    func apply(to d: inout PluginState) {
        d.fourfoldScenes = bank.isEmpty ? nil : bank; d.fourfoldActiveScene = active
        d.defaultKitNotes = defaultKitNotes; d.defaultKitVel = defaultKitVel; d.defaultKitIsCustom = defaultKitIsCustom
        if let s = settings { d.fourfoldSceneSwitch = s.sw; d.fourfoldScenePlayheads = s.playheads; d.fourfoldSceneRevert = s.revert }
    }
}
extension EuclideousUndoSnapshot {
    /// This step with its scene fields replaced by `scene`'s (everything else as it was).
    func withSceneFields(_ scene: FourfoldSceneFields) -> EuclideousUndoSnapshot {
        var d = PluginState(machines: [], scenes: [])   // resolves the raw scene fields; nothing else of it is read
        d.euclideousLines = lines
        scene.apply(to: &d)
        var s = self
        s.lines = d.euclideousLinesResolved
        s.riff = d.euclideousRiffResolved; s.riffs = d.riffsResolved; s.activeRiff = d.activeRiffResolved; s.riffPoly = d.riffPolyResolved; s.polyRiff = d.polyRiff
        s.gridChance = d.euclideousGridChanceResolved; s.velocityGrid = d.velocityGridResolved; s.gateGrid = d.gateGridResolved; s.minNoteMs = d.minNoteMsResolved; s.allChain = d.allChainResolved
        s.keyRoot = d.euclideousKeyRootResolved; s.keyType = d.euclideousKeyTypeResolved
        s.outputMutes = d.euclideousOutputMutesResolved; s.emitterRatchets = d.euclideousEmitterRatchetsResolved; s.emitterCCs = d.euclideousEmitterCCsResolved
        s.sourcePlan = d.euclideousSourcePlan; s.noteSource = d.euclideousNoteSourceResolved
        if let c = scene.chords { s.chordSets = FourfoldSceneFields.chordSets(c, onto: chordSets) }
        return s
    }
}
/// §3.6 — what a landed revert does to the history. `past` is oldest first; `future` is furthest first (its last entry is the next redo). `current` is the page BEFORE the revert. A marked past entry is the state before a capture / load; a marked
/// future entry is the state after one: both end the span and stay exactly as they are.
func fourfoldSceneRewriteHistory(past: [EuclideousUndoSnapshot], future: [EuclideousUndoSnapshot], current: EuclideousUndoSnapshot, scene: FourfoldSceneFields) -> (past: [EuclideousUndoSnapshot], future: [EuclideousUndoSnapshot]) {
    func walk(_ side: [EuclideousUndoSnapshot]) -> [EuclideousUndoSnapshot] {
        var kept: [EuclideousUndoSnapshot] = []                      // nearest first
        var neighbour = current.withSceneFields(scene); neighbour.sceneStep = nil; neighbour.presetPlay = nil
        var i = side.count - 1
        while i >= 0, side[i].sceneStep == nil, side[i].presetPlay == nil {
            let bare = side[i].withSceneFields(scene)
            if bare != neighbour { kept.append(bare) }
            neighbour = bare
            i -= 1
        }
        return Array(side[0..<(i + 1)]) + kept.reversed()
    }
    return (walk(past), walk(future))
}

// MARK: - §2.4, §3 when a scene lands: the main-thread director

/// Decides what to stage for the render thread, and when. Pure state: the page feeds it the clock ~30 times a second and does what it returns. The render thread lands exactly on `landingBeat`; nothing here is timing-critical beyond "before the line".
struct FourfoldSceneDirector: Equatable {
    enum Kind: Equatable { case load, revert }
    struct Stage: Equatable {
        var token: UInt64
        var kind: Kind
        var slot: Int
        var landingBeat: Double
        var lateOK: Bool          // NOW: a landing the render thread reaches late still lands, at once
        var rev: UInt32           // the document revision it was built from
    }
    enum Action: Equatable { case none, stage(Stage), clear, commit(Stage), applyNow(slot: Int) }
    struct Clock: Equatable {
        var beat: Double, barBeats: Double, tempo: Double, running: Bool
        var marginBeats: Double { EuclideousLockMargin.beats(tempo: tempo) }
    }
    struct Page: Equatable {
        var active: Int?
        var edited: Bool
        var held: Bool            // §3.4: a finger on a slot or a scene-field control
        var settled: Bool         // no edit is still arriving
        var rev: UInt32
        var revertBars: Int
        var paused: Bool          // §3.1: random mode, lock mode, Compact
        var landedToken: UInt64   // the last landing the render thread reported
    }
    private(set) var queued: Int? = nil
    private(set) var staged: Stage? = nil
    private var nextToken: UInt64 = 1
    private var immediate = false                 // the queue is a NOW load
    private var waiting = false                   // §3.4: a revert line passed and could not land
    private var watched: (line: Double, bars: Int)? = nil
    private var lastBeat = 0.0
    static func == (a: Self, b: Self) -> Bool { a.queued == b.queued && a.staged == b.staged && a.nextToken == b.nextToken && a.waiting == b.waiting }

    /// Landing tokens are the audio unit's, so a page opened again never reuses one.
    mutating func tokensAfter(_ t: UInt64) { nextToken = max(nextToken, t + 1) }
    /// §2.2 / §2.4 — a tap on a filled slot.
    mutating func tap(slot: Int, sw: FourfoldSceneSwitch, clock: Clock, rev: UInt32) -> Action {
        guard clock.running else { queued = nil; staged = nil; return .applyNow(slot: slot) }
        if queued == slot { queued = nil; staged = nil; return .clear }
        queued = slot; immediate = sw == .now
        return stage(.load, slot: slot, at: loadLine(clock), rev: rev)
    }
    /// A different document, or the feature going away: nothing queued belongs to it.
    mutating func reset() -> Action {
        let had = staged != nil
        queued = nil; staged = nil; waiting = false; watched = nil
        return had ? .clear : .none
    }
    private func loadLine(_ c: Clock) -> Double { immediate ? c.beat + c.marginBeats : euclideousLockNextLine(grid: .bar1, beat: c.beat, barBeats: c.barBeats, marginBeats: c.marginBeats) }
    private mutating func stage(_ k: Kind, slot: Int, at beat: Double, rev: UInt32) -> Action {
        let s = Stage(token: nextToken, kind: k, slot: slot, landingBeat: beat, lateOK: k == .load && immediate, rev: rev)
        nextToken += 1; staged = s
        return .stage(s)
    }
    mutating func tick(clock c: Clock, page p: Page) -> Action {
        defer { lastBeat = c.beat }
        if let s = staged, p.landedToken >= s.token {
            staged = nil; waiting = false; watched = nil
            if s.kind == .load { queued = nil }
            return .commit(s)
        }
        let jumpedBack = c.beat < lastBeat - 1e-6
        if let slot = queued {
            guard c.running else { queued = nil; staged = nil; return .applyNow(slot: slot) }            // §2.4: stopped, BAR is NOW
            guard let s = staged else { return stage(.load, slot: slot, at: loadLine(c), rev: p.rev) }
            if immediate { return .none }
            let missed = c.beat > s.landingBeat + c.marginBeats, far = s.landingBeat - c.beat > c.barBeats + c.marginBeats + 1e-6
            if missed || far { return stage(.load, slot: slot, at: loadLine(c), rev: p.rev) }
            if s.rev != p.rev, p.settled, s.landingBeat - c.beat > c.marginBeats { return stage(.load, slot: slot, at: s.landingBeat, rev: p.rev) }   // something outside the scene was edited: carry it
            return .none
        }
        // ── REVERT
        guard c.running, let slot = p.active, let grid = EuclideousLockGrid(rawValue: p.revertBars), grid != .beat, !p.paused else { waiting = false; watched = nil; return dropStage() }
        if let w = watched, w.bars != p.revertBars || jumpedBack { watched = nil; waiting = false; _ = w }
        let line = euclideousLockNextLine(grid: grid, beat: c.beat, barBeats: c.barBeats, marginBeats: 0)
        if let w = watched, c.beat >= w.line, p.edited { waiting = true }                                  // the line passed with an edit still standing
        watched = (line > c.beat ? line : line + grid.periodBeats(barBeats: c.barBeats), p.revertBars)
        guard p.edited else { waiting = false; return dropStage() }
        guard !p.held, p.settled else { return dropStage() }
        let target = euclideousLockNextLine(grid: waiting ? .bar1 : grid, beat: c.beat, barBeats: c.barBeats, marginBeats: 0)
        if let s = staged, s.rev == p.rev, abs(s.landingBeat - target) < 1e-6 { return .none }
        if let s = staged, s.rev == p.rev, c.beat >= s.landingBeat, c.beat - s.landingBeat < c.marginBeats { return .none }   // the line is being crossed now: the report is on its way
        guard target - c.beat > c.marginBeats else { return .none }                                        // too close to make: the next bar line takes it
        return stage(.revert, slot: slot, at: target, rev: p.rev)
    }
    private mutating func dropStage() -> Action {
        guard staged != nil else { return .none }
        staged = nil
        return .clear
    }
}

/// §4.12 — how far the host is from one revert line to the next, 0…1; nil when REVERT is not running.
func fourfoldSceneRevertProgress(beat: Double, barBeats: Double, bars: Int) -> Double? {
    guard bars > 0, barBeats > 0, beat.isFinite else { return nil }
    let p = Double(bars) * barBeats, b = max(0, beat)
    return min(1, max(0, (b - (b / p).rounded(.down) * p) / p))
}

/// §2.6 CARRY — the lanes whose STEP LENGTH changes with the scene: their old step numbers mean nothing in the new one, so they count afresh from the line (they still carry on from the host's position).
func fourfoldSceneFreshLanes(from a: [EuclidLine], to b: [EuclidLine]) -> UInt8 {
    var m: UInt8 = 0
    for i in 0..<min(4, a.count, b.count) {
        let x = euclideousEffectiveHitPattern(lane: i, lines: a, defaultRateBeats: 0.25)?.rateBeats, y = euclideousEffectiveHitPattern(lane: i, lines: b, defaultRateBeats: 0.25)?.rateBeats
        if x != y || a[i].laneModeResolved != b[i].laneModeResolved || a[i].drumPadXStepResolved != b[i].drumPadXStepResolved || a[i].drumPadYStepResolved != b[i].drumPadYStepResolved { m |= UInt8(1) << UInt8(i) }
    }
    return m
}
