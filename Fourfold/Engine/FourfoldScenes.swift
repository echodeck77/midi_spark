//  FourfoldScenes.swift
//  SCENES capture tab (ferry 2026-12-17, `Docs/ferry-scenes-capture.md`) — the model and every decision that needs no view and no render thread. Foundation only; § numbers are the ferry's.
//
//  A scene is a copy of the SCENE FIELDS (§1.2). `FourfoldSceneFields` is the ONE list: capture, load, compare, undo and the tests all go through it. DEV BUILDS ONLY (§0): `fourfoldScenesEnabled`.

import Foundation

// MARK: - §0 the flag

/// §0.1 — the flag. It was `#if DEBUG` (on in dev builds, off in release builds) until 2026-12-21, when Paul asked for scenes in the release build: it is
/// now ON in every build — the SCENES tab and the scene clock. Still read through default parameters, so a test can run a call with it off.
let fourfoldScenesEnabled = true
/// OUT GRID ferry §6.4 (Paul 2026-12-24): SEQ — its tab, SEQ MODE (the editor), takes, and the sequence itself — is in NO build (from 2026-12-21 it was in dev builds only); SCENES ships. With this off the SEQ tab is not
/// offered, nothing the page asks of SEQ is done, and a session's stored SEQ switch READS off (`fourfoldSeqOnResolved`), so a saved sequence never plays unseen; its fields are kept and written back as they came.
/// Hidden, not deleted: `FOURFOLD_SEQ` turns it back on for the harness's own checks (`run.sh --seq`). No app target may define it (`OutGridTests` reads `project.yml`).
#if FOURFOLD_SEQ
let fourfoldSeqEnabled = true
#else
let fourfoldSeqEnabled = false
#endif
/// The SEQ switch as every reader sees it: the stored value, and off in a build without SEQ.
func fourfoldSeqSwitchRead(stored: Bool?, enabled: Bool = fourfoldSeqEnabled) -> Bool { enabled && (stored ?? false) }
/// The lower-right panel's tab when SEQ is not in the build: a SEQ selection shows OUT (OUT GRID §6.5; it showed SCENES before).
func fourfoldSeqFallbackTab(_ t: EuclideousSeqTab, seqEnabled: Bool = fourfoldSeqEnabled) -> EuclideousSeqTab { t == .seq && !seqEnabled ? .out : t }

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
    "euclideousSoloMask", "euclideousPartSoloMask", "euclideousOutputSoloMask",                 // OUT GRID amendment 1 as revised 2026-12-30, §3.10: a scene holds every M and S (the PLAY flags are its lanes'; the output mutes were here already)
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

/// OUT GRID amendment 1 as revised 2026-12-30, §3.10 — the three latched solo masks, raw as every scene field: the older lane mask, the eight parts (MIX's S and OUT's S on a half), the four outputs (OUT's S on an output).
/// Also the shape of the session's BEFORE (§3.13, `PluginState.euclideousSolosBefore`).
struct FourfoldSceneSolos: Codable, Equatable {
    var lane: UInt8? = nil, part: UInt8? = nil, out: UInt8? = nil
    init(document d: PluginState) { lane = d.euclideousSoloMask; part = d.euclideousPartSoloMask; out = d.euclideousOutputSoloMask }
    init(_ s: OutSolos) { lane = s.lane == 0 ? nil : s.lane; part = s.part == 0 ? nil : s.part; out = s.out == 0 ? nil : s.out }
    /// A load's write (a scene, a revert, an undone load): BEFORE is not this write's to make (§3.13).
    func apply(to d: inout PluginState) { d.euclideousSoloMask = lane; d.euclideousPartSoloMask = part; d.euclideousOutputSoloMask = out }
    var solos: OutSolos { OutSolos(lane: lane ?? 0, part: part ?? 0, out: out ?? 0) }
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
    /// OUT GRID amendment 1 (revised 2026-12-30) §3.10, §3.13: the solos. nil = a slot captured before scenes held them: it loads, compares and reverts with the session's BEFORE, and with no BEFORE it leaves the solos alone and
    /// they are never an edit of it (`solosLoaded`).
    var solos: FourfoldSceneSolos? = nil
    /// SEQ MODE §5.4 — not a scene's own: the row overrides the last row start wrote over this scene's lanes (nil = none in force). It rides here so every landing, the picker's kept copy and the
    /// history carry it with the fields; a SLOT never holds it (`fourfoldCaptureScene`), and a hand load therefore clears it (§5.8).
    var seqBase: FourfoldSeqPlay? = nil
    /// SEQ MODE §6: …and the lane that load took from another scene (nil = none). Never in a slot either.
    var seqBaseFrom: FourfoldSeqFrom? = nil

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
        solos = FourfoldSceneSolos(document: d)
        seqBase = d.fourfoldSeqBaseResolved; seqBaseFrom = d.fourfoldSeqBaseFromResolved
    }
    /// §3.13 — the solos this scene loads with in a session whose BEFORE is `before`: its own; one captured before scenes held them, BEFORE's; nil: it leaves them alone.
    func solosLoaded(before: FourfoldSceneSolos?) -> FourfoldSceneSolos? { solos ?? before }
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
        solosLoaded(before: d.euclideousSolosBefore)?.apply(to: &d)
        d.fourfoldSeqBase = seqBase.flatMap { $0.isNone ? nil : $0 }
        d.fourfoldSeqBaseFrom = seqBaseFrom.flatMap { $0.valid ? $0 : nil }
    }
    /// SEQ MODE §5.4, §6 — this scene as the baseline: the lane a row took from another scene laid over it (while that scene's slot still holds one), then the row overrides in force laid over
    /// its lanes. The ONE composition: a row start loads exactly this (`fourfoldSeqRowFields`), "edited" compares with it and REVERT returns to it.
    func baseline(_ base: FourfoldSeqPlay?, from: FourfoldSeqFrom? = nil, bank: FourfoldSceneBank? = nil) -> FourfoldSceneFields {
        var f = self
        f.seqBase = nil; f.seqBaseFrom = nil
        if let from, from.valid, from.lane < f.lines.count, let src = bank?[from.slot], from.lane < src.lines.count { f.lines[from.lane] = src.lines[from.lane]; f.seqBaseFrom = from }
        if let base, !base.isNone { f.lines = base.applied(to: f.lines); f.seqBase = base }
        return f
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
    /// SEQ MODE §5.4: the row overrides in force (nil = none).
    var fourfoldSeqBaseResolved: FourfoldSeqPlay? { fourfoldSeqBase.flatMap { $0.isNone ? nil : $0 } }
    var fourfoldSeqBaseFromResolved: FourfoldSeqFrom? { fourfoldSeqBaseFrom.flatMap { $0.valid ? $0 : nil } }
    /// SEQ MODE §5.4 — what "edited" compares with and REVERT returns to: the active scene with what the last row start laid over it (a lane from another scene, the row's overrides).
    var fourfoldSceneBaseline: FourfoldSceneFields? {
        let bank = fourfoldScenesResolved
        return fourfoldActiveSceneResolved.flatMap { bank[$0] }?.baseline(fourfoldSeqBaseResolved, from: fourfoldSeqBaseFromResolved, bank: bank)
    }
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
func fourfoldSceneDiffers(document d: PluginState, from slot: FourfoldSceneFields) -> Bool {
    let scene = slot.baseline(d.fourfoldSeqBaseResolved, from: d.fourfoldSeqBaseFromResolved, bank: d.fourfoldScenesResolved)   // SEQ MODE §5.4, §6: what a row start loaded — a borrowed lane and the overrides included — is the baseline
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
        || !OutSolos(stored: d).shows(OutSolos(stored: t))                                           // §3.10: by the Ss that are lit (a scene with no solos of its own and no BEFORE left `t`'s as they are)
}
/// OUT GRID amendment 1 (revised 2026-12-30) §3.14 — the parts (bit 2 × lane + second) that a scene's own Ms and Ss leave silent on every output it is sent to: each of those outputs is muted or, with an output soloed, not
/// one of them; or another half is soloed and this one isn't. (Its own PLAY flag, an M on a half, is read by the picture already.) A part sent nowhere is not one: no M or S silenced it.
func fourfoldSceneSilencedParts(_ s: FourfoldSceneFields, before: FourfoldSceneSolos?) -> UInt8 {
    let solos = s.solosLoaded(before: before)?.solos ?? OutSolos()
    let heard = outOutputsHeard(s.outputMutes ?? EuclideousOutputMutes(), solo: solos.outputs)
    var bits: UInt8 = 0
    for p in 0..<8 where p / 2 < s.lines.count {
        let mask = p % 2 == 1 ? s.lines[p / 2].notesOutMaskResolved(lane: p / 2) : s.lines[p / 2].riffOutMaskResolved(lane: p / 2)   // read in place: a lane is a large value, and this runs for sixteen slots at every edit
        let muted = mask != 0 && (0..<4).allSatisfy { mask & (UInt8(1) << UInt8($0)) == 0 || heard[$0].isFullyMuted }
        if muted || (solos.parts != 0 && solos.parts & (UInt8(1) << UInt8(p)) == 0) { bits |= UInt8(1) << UInt8(p) }
    }
    return bits
}
func fourfoldSceneEdited(document d: PluginState) -> Bool {
    guard let i = d.fourfoldActiveSceneResolved, let s = d.fourfoldScenesResolved[i] else { return false }
    return fourfoldSceneDiffers(document: d, from: s)
}

// MARK: - amendment 2: the progression plays on through every landing

/// No landing restarts the chords: each grid of `to` goes on from the column the one in `from` has got to at `landing` (`chordsOriginAtLanding`). `startBeat` and `chords` are what `from` has been counting with.
func fourfoldSceneChordsCarried(from: PluginState, to: PluginState, landing: Double, barBeats: Double, startBeat: Double, chords: FourfoldChordOrigins) -> FourfoldChordOrigins {
    var out = chords
    let lines = from.euclideousLinesResolved, columns = from.polyRiffSnapResolved.on ? EuclideousPolyMetrics.columns : 8
    for (g, (old, new)) in zip(from.euclideousChordSetsResolved, to.euclideousChordSetsResolved).prefix(2).enumerated() {
        func schedule() -> EuclideousRestartScheduleSet? {
            chordsScheduleAsk(old.chordsAdvanceConfig, honourRestarts: old.honourRestartsResolved, allChain: from.allChainResolved).map {
                euclideousRestartScheduleSet(lines: lines, barBeats: barBeats, defaultRateBeats: 0.25, riffColumns: columns, allChain: $0.allChain, startBeat: startBeat, riffLanes: $0.riffLanes) }
        }
        var s = schedule()
        if let w = s, w.windowed, landing + barBeats > w.coveredUntil, EuclideousRestartScheduleMemo.shared.extend(w, untilBars: Int((landing / barBeats).rounded(.up)) + 1024) { s = schedule() }
        out[g] = chordsOriginAtLanding(landing, from: old.chordsAdvanceConfig, to: new.chordsAdvanceConfig, schedule: s, barBeats: barBeats, origin: chords[g])
    }
    return out
}

// MARK: - §2.1 / §2.5 the two document writes

func fourfoldCaptureScene(_ i: Int, in d: inout PluginState) {
    guard (0..<fourfoldSceneCount).contains(i) else { return }
    var b = d.fourfoldScenesResolved
    var f = FourfoldSceneFields(document: d), base = FourfoldSeqPlay()
    // SEQ MODE amendment 1 A3 (D20): for each switch the row's start wrote and nobody has changed since, the captured scene takes the value the row's own scene holds, and the row's override stays in
    // force over it. A switch changed by hand since is captured as it sounds. Whichever slot is captured into.
    // §6 (A6): a capture during a row that takes a lane FROM another scene saves what sounds, that lane included — "the row's own scene" for the rule above is then the scene with that lane laid over it.
    if let was = d.fourfoldSeqBaseResolved, let scene = d.fourfoldActiveSceneResolved.flatMap({ b[$0] })?.baseline(nil, from: d.fourfoldSeqBaseFromResolved, bank: b) {
        for part in 0..<FourfoldSeqPlay.parts where part / 2 < f.lines.count && part / 2 < scene.lines.count {
            let lane = part / 2, second = part % 2 == 1, own = scene.lines[lane]
            if let on = was.plays(part), (second ? f.lines[lane].notesOnResolved : f.lines[lane].riffOnResolved) == on {
                if second { f.lines[lane].notesOn = own.notesOn } else { f.lines[lane].riffOn = own.riffOn }
                base.setPlays(part, on)
            }
            if let m = was.mask(part), fourfoldSeqPartMask(f.lines[lane], lane: lane, second: second) == m {
                if second { f.lines[lane].notesOutMask = own.notesOutMask } else { f.lines[lane].riffOutMask = own.riffOutMask }
                base.setMask(part, m)
            }
        }
    }
    f.seqBase = nil; f.seqBaseFrom = nil                             // a slot never holds them
    b[i] = f
    d.fourfoldScenes = b; d.fourfoldActiveScene = i; d.fourfoldSeqBase = base.isNone ? nil : base; d.fourfoldSeqBaseFrom = nil   // the borrowed lane is the captured scene's own now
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
    /// SEQ ferry 1 §2.4: the boxes, so an edit to them is an undo step (`fourfoldSeqOn` is not one).
    var seqBoxes: FourfoldSeqBoxes? = nil
    /// Review 2026-12-19 — a BOX edit's step: undo puts the boxes back and nothing else, and a box start or a revert rewrites the history straight through it (it is not a scene boundary).
    var boxesOnly = false
    /// SEQ v2 §1.6, §1.8, §4.7 — set on a step that also puts the SEQ switch back (BUILD, a take, the first load after the sequence is started by hand): the switch as it was. nil: the step leaves the switch alone.
    var seqSwitch: Bool? = nil
    /// SEQ v2 §1.7 — the row move that applying this step performs (the inverse of the insert or remove it undoes), so the playing row, a waiting jump and HOLD go back with their rows.
    var seqMove: FourfoldSeqMove? = nil
    /// SEQ MODE §5.4 — the row overrides in force when the step was recorded, so undoing a load, a capture or a row edit puts the baseline back with the lanes.
    var base: FourfoldSeqPlay? = nil
    var baseFrom: FourfoldSeqFrom? = nil
    /// OUT GRID amendment 1 (revised 2026-12-30) §3.12 — set on a scene LOAD's step only (`forLoad`): the solos as they were before it, which undoing the load puts back. nil on every other step: undoing anything else leaves the
    /// solos as they are, as it always did. (The output mutes are in the page's own snapshot.)
    var solos: FourfoldSceneSolos? = nil
    /// …and on a PRESET's step (`settings` set), which replaces the sixteen slots: the session's BEFORE as it was (§3.13), which belongs with them. (Review of 2026-12-31: undoing a preset load brought the old
    /// scenes back without it, so they stopped loading with the solos they had loaded with, and the next tap on an S wrote a different BEFORE.) No other step touches BEFORE: it is written once.
    var solosBefore: FourfoldSceneSolos? = nil
    var settings: Settings? = nil
    struct Settings: Equatable { var sw: FourfoldSceneSwitch?; var playheads: FourfoldScenePlayheads?; var revert: Int?; var seqOn: Bool? = nil; var jumpWhen: FourfoldSeqJumpWhen? = nil }

    init(document d: PluginState, preset: Bool) {
        bank = d.fourfoldScenesResolved; active = d.fourfoldActiveScene; seqBoxes = d.fourfoldSeqBoxes; base = d.fourfoldSeqBaseResolved; baseFrom = d.fourfoldSeqBaseFromResolved
        defaultKitNotes = d.defaultKitNotes; defaultKitVel = d.defaultKitVel; defaultKitIsCustom = d.defaultKitIsCustom
        if preset { settings = Settings(sw: d.fourfoldSceneSwitch, playheads: d.fourfoldScenePlayheads, revert: d.fourfoldSceneRevert, seqOn: d.fourfoldSeqOn, jumpWhen: d.fourfoldSeqJumpWhen); solosBefore = d.euclideousSolosBefore }
    }
    /// §3.12 — the step of a scene load made from `d`: undoing it puts `d`'s solos back too.
    static func forLoad(document d: PluginState) -> FourfoldSceneStep { var s = FourfoldSceneStep(document: d, preset: false); s.solos = FourfoldSceneSolos(document: d); return s }
    func apply(to d: inout PluginState) {
        if let on = seqSwitch { d.fourfoldSeqOn = on ? true : nil }
        d.fourfoldSeqBase = base; d.fourfoldSeqBaseFrom = baseFrom
        if boxesOnly { d.fourfoldSeqBoxes = seqBoxes; return }
        d.fourfoldScenes = bank.isEmpty ? nil : bank; d.fourfoldActiveScene = active; d.fourfoldSeqBoxes = seqBoxes
        d.defaultKitNotes = defaultKitNotes; d.defaultKitVel = defaultKitVel; d.defaultKitIsCustom = defaultKitIsCustom
        solos?.apply(to: &d)
        if settings != nil { d.euclideousSolosBefore = solosBefore }
        if let s = settings { d.fourfoldSceneSwitch = s.sw; d.fourfoldScenePlayheads = s.playheads; d.fourfoldSceneRevert = s.revert; d.fourfoldSeqOn = s.seqOn; d.fourfoldSeqJumpWhen = s.jumpWhen }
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
        s.outTaps = OutGridTaps()      // OUT GRID: nothing has been muted by a tap in the lanes a scene brings
        if s.sceneStep?.boxesOnly == true { s.sceneStep?.base = scene.seqBase; s.sceneStep?.baseFrom = scene.seqBaseFrom }   // SEQ MODE §5.4: a row edit's step that a landing rewrites holds that landing's baseline too — undoing it later leaves the lanes and the baseline alone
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
        while i >= 0, side[i].sceneStep?.boxesOnly ?? true, side[i].presetPlay == nil {              // a box edit's step is no boundary: the scene inside it follows too
            let step = side[i].withSceneFields(scene)
            var bare = step; bare.sceneStep = nil
            if step.sceneStep != nil || bare != neighbour { kept.append(step) }
            neighbour = bare
            i -= 1
        }
        return Array(side[0..<(i + 1)]) + kept.reversed()
    }
    return (walk(past), walk(future))
}

// MARK: - SEQ ferry 2 §3.5: the picker's kept copy

/// What was there when the first preview began: every scene field and the active scene (the edited state follows from the two — `fourfoldSceneEdited`). `slot` = the slot previewing; nil once the picker
/// has been left and the copy is on its way back. While this exists, a save holds `restored`, never the preview (§3.8).
struct FourfoldScenePreview: Equatable {
    var fields: FourfoldSceneFields
    var active: Int?
    var slot: Int?
    init(document d: PluginState, slot: Int) { fields = FourfoldSceneFields(document: d); active = d.fourfoldActiveScene; self.slot = slot }
    /// The document with the copy put back: what is saved during a preview, and what leaving the picker lands.
    func restored(_ d: PluginState) -> PluginState { var o = d; fields.apply(to: &o); o.fourfoldActiveScene = active; return o }
    /// Nothing to put back: the document already is the copy (a preview that never landed).
    func isRestored(_ d: PluginState) -> Bool { d.fourfoldActiveScene == active && FourfoldSceneFields(document: d) == fields }
}

/// Review 2026-12-19 — when the picker's copy lands back. The steps recorded while the preview showed (`now` beyond what `before` held) STAY: each has the scene inside it put back to the copy's, and a
/// marked step its active scene, so undoing one never brings the preview back; an unmarked one that then changes nothing is dropped (the edit it recorded went with the preview — Paul 2026-12-18).
/// A capture, a box edit, a switch that is no scene field: each keeps its undo step. (`before` may have lost steps from its front to the history's cap.)
func fourfoldPreviewHistory(before: [EuclideousUndoSnapshot], now: [EuclideousUndoSnapshot], current: EuclideousUndoSnapshot, scene: FourfoldSceneFields, active: Int?) -> [EuclideousUndoSnapshot] {
    var dropped = 0
    while dropped < before.count { let n = before.count - dropped; if n <= now.count, Array(before[dropped...]) == Array(now[..<n]) { break }; dropped += 1 }
    let keep = before.count - dropped
    if keep == 0, !before.isEmpty { return now }                     // review 2026-12-20: nothing of `before` is in the history any more (a stale marker) — it is left alone, never rewritten whole
    var kept: [EuclideousUndoSnapshot] = []                          // nearest first
    var neighbour = current.withSceneFields(scene); neighbour.sceneStep = nil; neighbour.presetPlay = nil
    var i = now.count - 1
    while i >= keep {
        var step = now[i].withSceneFields(scene)
        if step.sceneStep != nil, step.sceneStep?.boxesOnly != true { step.sceneStep?.active = active; step.sceneStep?.base = scene.seqBase; step.sceneStep?.baseFrom = scene.seqBaseFrom }
        var bare = step; bare.sceneStep = nil; bare.presetPlay = nil
        if step.sceneStep != nil || step.presetPlay != nil || bare != neighbour { kept.append(step) }
        neighbour = bare
        i -= 1
    }
    return Array(now[..<keep]) + kept.reversed()
}

// MARK: - SEQ ferry 1 §4.1: what landed while the page was not looking

/// A landing the audio unit has written into the document. The page puts each in its history when it next runs: a load is one undo step (`before` is its marker), a revert rewrites the history (§3.6).
struct FourfoldSceneLanding: Equatable {
    var kind: FourfoldSceneDirector.Kind
    var before: FourfoldSceneStep?
    var fields: FourfoldSceneFields
}
/// Add a landing to the list the page will read. A revert straight after a revert replaces it (rewriting the history for the first and then the second leaves exactly what the second alone leaves), and a page
/// that never comes back cannot make the list grow: past `cap` the two oldest become one undo step, from before the first to after the second. (FOURFOLD CONTROLLER, 2026-12-25: only from there do so many scenes land with the page away.
/// The oldest used to be dropped, which left the first step with one scene's name and another's lanes.)
func fourfoldSceneLog(_ log: inout [FourfoldSceneLanding], add e: FourfoldSceneLanding, cap: Int = 32) {
    func rewrites(_ k: FourfoldSceneDirector.Kind) -> Bool { k == .revert || k == .seq }
    func silent(_ k: FourfoldSceneDirector.Kind) -> Bool { k == .preview || k == .restore }                  // ferry 2 §3.9: no undo step and no rewrite — the page only follows
    if let last = log.last, (rewrites(e.kind) && rewrites(last.kind)) || (silent(e.kind) && silent(last.kind)) { log[log.count - 1] = e } else { log.append(e) }
    while log.count > max(1, cap) {
        let first = log.removeFirst()
        if let before = first.before, log[0].kind == .load || log[0].kind == .revert { log[0] = FourfoldSceneLanding(kind: .load, before: before, fields: log[0].fields) }
    }
}

// MARK: - §2.4, §3 when a scene lands: the main-thread director

/// Decides what to stage for the render thread, and when. Pure state: the page feeds it the clock ~30 times a second and does what it returns. The render thread lands exactly on `landingBeat`; nothing here is timing-critical beyond "before the line".
struct FourfoldSceneDirector: Equatable {
    enum Kind: Equatable { case load, revert, seq, preview, restore, rec, take }   // rec (SEQ v2 §1.8, D12): a take's first line — the scene that was playing starts again as a row does; no undo step. take: how the audio unit LOGS a finished take (one undo step; no landing)
    // preview (ferry 2 §3.2): how the audio unit LOGS a load made in the picker; restore (§3.6): the kept copy landing back, staged with `restoreSlot`      // seq (SEQ ferry 1 §4): a box start — unconditional like a load, no undo step like a revert
    struct Stage: Equatable {
        var token: UInt64
        var kind: Kind
        var slot: Int
        var landingBeat: Double
        var lateOK: Bool          // NOW: a landing the render thread reaches late still lands, at once
        var rev: UInt32           // the document revision it was built from
        var run: UInt32           // the run of the transport it was built in (`Router.sceneRun`): after a stop, loop or seek its line and its counts mean nothing
        var startBeat: Double? = nil   // SEQ §4.5 / §4.6: where RESTART counts from, when it is not the landing's own phrase line — the box's first bar line
        var seqBox: Int? = nil, seqStartBar: Int? = nil   // a seq landing: the box it starts, and the host bar that box starts on
        var rowStart = false           // SEQ v2 D3: set by the audio unit on a landing made while REC is armed — it starts as a row does (the lanes count from its own line, the chords restart under RESTART)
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
        var run: UInt32           // the transport's run now
        var seq: Seq? = nil       // SEQ §4: the box landing that is due, if any
    }
    /// SEQ ferry 1 §4 — the landing the sequence needs next: `late` = at once (play from stopped, a seek, a loop, a missed line: the box at the host's position), else exactly on `line`. `start` is the box's first bar line.
    struct Seq: Equatable { var slot: Int, line: Double, late: Bool, start: Double, box: Int, startBar: Int }
    private(set) var queued: Int? = nil
    private(set) var staged: Stage? = nil
    private var nextToken: UInt64 = 1
    private var immediate = false                 // the queue is a NOW load
    private var queuedRec = false                 // the queue is a take's first line (`recStart`), not a tap
    private var waiting = false                   // §3.4: a revert line passed and could not land
    private var watched: (line: Double, bars: Int)? = nil
    private var lastBeat = 0.0
    private var run: UInt32 = 0
    static func == (a: Self, b: Self) -> Bool { a.queued == b.queued && a.staged == b.staged && a.nextToken == b.nextToken && a.waiting == b.waiting }

    /// Landing tokens are the audio unit's, so a page opened again never reuses one.
    mutating func tokensAfter(_ t: UInt64) { nextToken = max(nextToken, t + 1) }
    /// §2.2 / §2.4 — a tap on a filled slot.
    mutating func tap(slot: Int, sw: FourfoldSceneSwitch, clock: Clock, rev: UInt32, run: UInt32) -> Action {
        self.run = run
        if queuedRec { queuedRec = false; queued = nil }                                               // a take's first line was waiting: the hand's tap takes its place (it starts the take itself)
        guard clock.running else { queued = nil; staged = nil; return .applyNow(slot: slot) }
        if queued == slot {                                                                             // the same slot again: the wait is called off (a box start standing ready is not the tap's to withdraw)
            queued = nil
            guard staged?.kind != .seq else { return .none }
            staged = nil; return .clear
        }
        queued = slot; immediate = sw == .now
        if !immediate, let s = staged, s.kind == .seq, s.run == run {                         // SEQ §4.8, however late the tap comes: a box start is standing ready for a line
            if loadLine(clock) <= s.landingBeat + 1e-6 { queued = nil }                                  // the tap's own line: the box wins it, the tap is dropped
            return .none                                                                                // a later line (the tap came inside the margin): it waits its turn, the box keeps its line
        }
        return stage(.load, slot: slot, at: loadLine(clock), rev: rev)
    }
    /// SEQ ferry 2 §3.6 — the kept copy lands back: on the next bar line while playing (whatever NOW | BAR says), at once when stopped. It waits as a tap does, under `restoreSlot`.
    static let restoreSlot = -1
    mutating func restore(clock: Clock, rev: UInt32, run: UInt32) -> Action {
        self.run = run
        guard clock.running else { queued = nil; staged = nil; queuedRec = false; return .applyNow(slot: Self.restoreSlot) }
        queued = Self.restoreSlot; immediate = false; queuedRec = false
        return stage(.restore, slot: Self.restoreSlot, at: loadLine(clock), rev: rev)
    }
    /// SEQ v2 §1.8 (D12) — a take's first line: the scene that is playing starts again on the next bar line, as a row does. It waits as a tap does; nothing is staged while the transport is stopped
    /// (the audio unit asks again once it runs).
    mutating func recStart(slot: Int, clock: Clock, rev: UInt32, run: UInt32) -> Action {
        self.run = run
        guard clock.running, queued == nil else { return .none }
        queued = slot; immediate = false; queuedRec = true
        return stage(.rec, slot: slot, at: loadLine(clock), rev: rev)
    }
    /// A take's first line is what is waiting.
    var queuedIsRec: Bool { queued != nil && queuedRec }
    /// A waiting tap is called off (the picker left with a preview still waiting for its line; REC disarmed before a take's first line).
    mutating func dropQueue() -> Action {
        guard queued != nil else { return .none }
        queued = nil; queuedRec = false
        guard let s = staged, s.kind == .load || s.kind == .restore || s.kind == .rec else { return .none }
        staged = nil; return .clear
    }
    /// A box start standing ready is withdrawn (a preview begins: SEQ loads are held from now, and the tap must not lose its line to it).
    mutating func dropSeqStage() -> Action { guard staged?.kind == .seq else { return .none }; staged = nil; return .clear }
    /// Review 2026-12-20 (SEQ v2 §1.7): the rows moved under a row start that is standing ready — it lands under its row's NEW number (or is withdrawn, if its row was the one removed), so the audio unit
    /// never writes down the old number and then lands the row a second time.
    mutating func seqStageMoved(_ map: (Int) -> Int?) -> Action {
        guard staged?.kind == .seq, let b = staged?.seqBox else { return .none }
        guard let nb = map(b) else { staged = nil; return .clear }
        staged?.seqBox = nb; return .none
    }
    private func queuedKind(_ slot: Int) -> Kind { slot == Self.restoreSlot ? .restore : (queuedRec ? .rec : .load) }
    /// A landing the render thread has made is written down before anything replaces the stage (`tick` does the same first).
    mutating func settle(landedToken: UInt64) -> Action {
        guard let s = staged, landedToken >= s.token else { return .none }
        staged = nil; waiting = false; watched = nil
        if s.kind == .load || s.kind == .restore || s.kind == .rec { queued = nil; queuedRec = false }
        return .commit(s)
    }
    /// A different document, or the feature going away: nothing queued belongs to it.
    mutating func reset() -> Action {
        let had = staged != nil
        queued = nil; queuedRec = false; staged = nil; waiting = false; watched = nil
        return had ? .clear : .none
    }
    private func loadLine(_ c: Clock) -> Double { immediate ? c.beat + c.marginBeats : euclideousLockNextLine(grid: .bar1, beat: c.beat, barBeats: c.barBeats, marginBeats: c.marginBeats) }
    private mutating func stage(_ k: Kind, slot: Int, at beat: Double, rev: UInt32) -> Action {
        let s = Stage(token: nextToken, kind: k, slot: slot, landingBeat: beat, lateOK: k == .load && immediate, rev: rev, run: run)
        nextToken += 1; staged = s
        return .stage(s)
    }
    private mutating func stage(_ q: Seq, at beat: Double, rev: UInt32, lateOK: Bool = false) -> Action {
        let s = Stage(token: nextToken, kind: .seq, slot: q.slot, landingBeat: beat, lateOK: q.late || lateOK, rev: rev, run: run, startBeat: q.start, seqBox: q.box, seqStartBar: q.startBar)
        nextToken += 1; staged = s
        return .stage(s)
    }
    mutating func tick(clock c: Clock, page p: Page) -> Action {
        defer { lastBeat = c.beat }
        run = p.run
        if case .commit(let s) = settle(landedToken: p.landedToken) { return .commit(s) }
        if !c.running, queuedRec { queued = nil; queuedRec = false; let had = staged != nil; staged = nil; return had ? .clear : .none }   // v2: the transport stopped under a take's first line — nothing loads
        if !c.running, let slot = queued { queued = nil; staged = nil; return .applyNow(slot: slot) }   // §2.4: the transport stopped under a waiting tap — it loads now, SEQ or no SEQ
        let jumpedBack = c.beat < lastBeat - 1e-6
        if p.seq == nil, let s = staged, s.kind == .seq { staged = nil; return .clear }                    // SEQ went off, paused or has nothing due: its landing is withdrawn
        let tapLine = queued == nil || immediate ? nil : (staged.flatMap { $0.kind == .load || $0.kind == .restore || $0.kind == .rec ? $0.landingBeat : nil } ?? loadLine(c))
        let tapFirst = tapLine.map { t in p.seq.map { q in !q.late && t < q.line - 1e-6 } ?? false } ?? false   // a waiting tap whose bar line comes before the box's goes first; the box is prepared after it
        if let q = p.seq, !(queued != nil && immediate), !tapFirst {                                       // §4.8: a box start wins its line — over a waiting tap (dropped) and a REVERT (skipped). A NOW tap lands first; the box is prepared again after it
            if let s = staged, s.kind == .seq, s.slot == q.slot, s.seqBox == q.box, s.seqStartBar == q.startBar, s.run == p.run,
               q.late ? s.lateOK && (c.running || abs(s.landingBeat - c.beat) < 1e-6) : abs(s.landingBeat - q.line) < 1e-6 {
                if s.rev != p.rev, p.settled, q.late || q.line - c.beat > c.marginBeats { return stage(q, at: q.late ? (c.running ? c.beat + c.marginBeats : c.beat) : q.line, rev: p.rev) }   // something was edited: carry it
                return .none
            }
            if q.late { return stage(q, at: c.running ? c.beat + c.marginBeats : c.beat, rev: p.rev) }
            waiting = false; watched = nil
            if tapLine.map({ $0 <= q.line + 1e-6 }) ?? false { queued = nil }                                 // the tap waiting for this very line is dropped
            return stage(q, at: q.line, rev: p.rev, lateOK: q.line - c.beat <= c.marginBeats)            // too close to be sure of: still for its line, and if the render thread is past it, at once (never a bar late)
        }
        if let slot = queued {
            guard c.running else { queued = nil; staged = nil; return .applyNow(slot: slot) }            // §2.4: stopped, BAR is NOW
            guard let s = staged else { return stage(queuedKind(slot), slot: slot, at: loadLine(c), rev: p.rev) }
            if s.run != p.run { return stage(queuedKind(slot), slot: slot, at: loadLine(c), rev: p.rev) }           // the transport jumped: the render thread will not land it
            if immediate { return .none }
            let missed = c.beat > s.landingBeat + c.marginBeats, far = s.landingBeat - c.beat > c.barBeats + c.marginBeats + 1e-6
            if missed || far { return stage(queuedKind(slot), slot: slot, at: loadLine(c), rev: p.rev) }
            if s.rev != p.rev, p.settled, s.landingBeat - c.beat > c.marginBeats { return stage(queuedKind(slot), slot: slot, at: s.landingBeat, rev: p.rev) }   // something outside the scene was edited: carry it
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
        if let s = staged, s.rev == p.rev, s.run == p.run, abs(s.landingBeat - target) < 1e-6 { return .none }
        if let s = staged, s.rev == p.rev, s.run == p.run, c.beat >= s.landingBeat, c.beat - s.landingBeat < c.marginBeats { return .none }   // the line is being crossed now: the report is on its way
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
