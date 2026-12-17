//  RestartUnits.swift — RESTART UNITS ferry (2026-11-04): the per-chain UNIT / SOURCE / ON switch and the melody's WITH RHYTHM link, as stored on a lane and as resolved for the engine (Foundation only).
//
//  A lane still has two chains — `restartRhythmBars` (RHYTHM) and `restartMelodyPasses` (MELODY) — each a list of up to six links (§1.1, was four). Their names stay; the links now count in the chain's UNIT (a comment on the
//  fields says so). RHYTHM counts BAR | PASS (another lane's passes) | RIFF (riff completions of any lane, its own by default); MELODY counts PASS (any lane's, its own by default) | BAR | HIT (its own lane's hits).
//  A chain is ACTIVE when its switch is on AND it holds a link; an inactive chain behaves as FREE and keeps its links. Every field is additive-Optional: nil resolves to what the engine always did, so a document
//  that never had them plays exactly as before.

import Foundation

enum EuclideousRhythmRestartUnit: String, Codable, CaseIterable {
    case bar = "BAR", pass = "PASS", riff = "RIFF"
    /// Does this unit count another lane's events (§2.3)? BAR does not.
    var readsSource: Bool { self != .bar }
    /// "bar", "pass", "riff" — the singular the tiles and VoiceOver use.
    var word: String { rawValue.lowercased() }
}
enum EuclideousMelodyRestartUnit: String, Codable, CaseIterable {
    case pass = "PASS", bar = "BAR", hit = "HIT"
    var readsSource: Bool { self == .pass }
    var word: String { rawValue.lowercased() }
}

/// §2.2: the values a link may take — 1, 2, 3, 4, 6, 8 for BAR / PASS / RIFF; 1…8 for HIT.
func euclideousRestartLinkIsValid(_ v: UInt8, hit: Bool) -> Bool { hit ? (1...8).contains(Int(v)) : [1, 2, 3, 4, 6, 8].contains(Int(v)) }
/// The link ladder a tap steps through (§7.4): the valid values in order.
func euclideousRestartLinkLadder(hit: Bool) -> [UInt8] { hit ? [1, 2, 3, 4, 5, 6, 7, 8] : [1, 2, 3, 4, 6, 8] }
/// §3.3: the links a stored array keeps for a unit — the valid ones, at most the first six (§1.1, was four).
func euclideousRestartValidLinks(_ raw: [UInt8], hit: Bool) -> [UInt8] {
    var out: [UInt8] = []
    for v in raw where euclideousRestartLinkIsValid(v, hit: hit) { if out.count < EuclideousRestartChain.maxLinks { out.append(v) } }
    return out
}

extension EuclideousRestartChain {
    /// A chain from a stored link array for a unit: HIT keeps 1…8 (so 5 and 7), every other unit {1,2,3,4,6,8}; at most six links (§1.1).
    static func from(_ raw: [UInt8], hit: Bool) -> EuclideousRestartChain {
        var p: UInt64 = 0; var i = 0
        for v in raw where euclideousRestartLinkIsValid(v, hit: hit) {
            guard i < maxLinks else { break }
            p |= UInt64(v) << UInt64(8 * i); i += 1
        }
        return EuclideousRestartChain(packed: p)
    }
}

/// A lane's two chains as resolved (§3.1) — fixed-size value data (the packed chains are one UInt64 each), safe to build on the render thread.
struct EuclideousRestartSettings: Equatable {
    /// The links as stored (validated for the unit), whether or not the chain is on.
    var rhythm: EuclideousRestartChain = .free
    var rhythmUnit: EuclideousRhythmRestartUnit = .bar
    /// The lane the unit counts (0…3): meaningful only where `rhythmUnit.readsSource`; kept (and ignored) otherwise.
    var rhythmSource: Int = 0
    var rhythmOn = false
    var melody: EuclideousRestartChain = .free
    var melodyUnit: EuclideousMelodyRestartUnit = .pass
    var melodySource: Int = 0
    var melodyOn = false
    var withRhythm = false
    /// §2.4: a chain is active when it is on and holds at least one link.
    var rhythmActive: Bool { rhythmOn && !rhythm.isFree }
    var melodyActive: Bool { melodyOn && !melody.isFree }
    /// Does anything here restart anything? (Inactive chains and no WITH RHYTHM ⇒ the lane behaves as FREE / FREE.)
    var anyActive: Bool { rhythmActive || melodyActive || withRhythm }
    /// Can the closed-form reference functions express this? (RHYTHM BAR; MELODY PASS of the lane itself; no WITH RHYTHM.) Anything else needs the schedule.
    func isClosedFormExpressible(ownLane: Int) -> Bool {
        (!rhythmActive || rhythmUnit == .bar) && (!melodyActive || (melodyUnit == .pass && melodySource == ownLane)) && !withRhythm
    }
    static let off = EuclideousRestartSettings()
}

extension EuclidLine {
    var restartRhythmUnitResolved: EuclideousRhythmRestartUnit { restartRhythmUnit ?? .bar }
    var restartMelodyUnitResolved: EuclideousMelodyRestartUnit { restartMelodyUnit ?? .pass }
    /// §3.1: nil → the lane itself; a stored own-lane source on RHYTHM PASS resolves to the next lane (lane 4 wraps to lane 1) — a restart on its own pass changes nothing.
    func restartRhythmSourceResolved(ownLane: Int) -> Int {
        let own = max(0, min(3, ownLane))
        let stored = restartRhythmSource.map { max(0, min(3, $0)) } ?? own
        if restartRhythmUnitResolved == .pass && stored == own { return (own + 1) % 4 }
        return stored
    }
    func restartMelodySourceResolved(ownLane: Int) -> Int { restartMelodySource.map { max(0, min(3, $0)) } ?? max(0, min(3, ownLane)) }
    var restartRhythmChainResolved: EuclideousRestartChain { .from(restartRhythmBars ?? [], hit: false) }
    var restartMelodyChainResolved: EuclideousRestartChain { .from(restartMelodyPasses ?? [], hit: restartMelodyUnitResolved == .hit) }
    /// §3.1: nil → on exactly when the chain holds a link (every pre-feature document).
    var restartRhythmOnResolved: Bool { restartRhythmOn ?? !restartRhythmChainResolved.isFree }
    var restartMelodyOnResolved: Bool { restartMelodyOn ?? !restartMelodyChainResolved.isFree }
    var restartMelodyWithRhythmResolved: Bool { restartMelodyWithRhythm ?? false }
}

/// The ONE resolver: a lane's restart settings from its stored fields (`lane` is its index — the default source and RHYTHM PASS's "never itself").
func euclideousRestartSettings(line l: EuclidLine, lane: Int) -> EuclideousRestartSettings {
    EuclideousRestartSettings(rhythm: l.restartRhythmChainResolved, rhythmUnit: l.restartRhythmUnitResolved, rhythmSource: l.restartRhythmSourceResolved(ownLane: lane), rhythmOn: l.restartRhythmOnResolved,
                              melody: l.restartMelodyChainResolved, melodyUnit: l.restartMelodyUnitResolved, melodySource: l.restartMelodySourceResolved(ownLane: lane), melodyOn: l.restartMelodyOnResolved,
                              withRhythm: l.restartMelodyWithRhythmResolved)
}

/// The closed-form reference chains for a line — what every site that used to write `.from(line.restartRhythmBars ?? [])` now calls. A lane whose chains were never pinned is `.off`, as before. A chain the closed forms cannot
/// express (a RHYTHM unit other than BAR, a MELODY unit other than PASS or counting another lane, WITH RHYTHM) is `.free` here — the schedule is what reads those; this is the reference path and the fallback.
func euclideousLaneRestartChains(line: EuclidLine, lane: Int, barBeats: Double, lapBeats: Double, scheduleSet: EuclideousRestartScheduleSet? = nil) -> EuclideousLaneRestartChains {
    var c = EuclideousLaneRestartChains.off
    if line.usesRestartChains {
        let s = euclideousRestartSettings(line: line, lane: lane)
        c = EuclideousLaneRestartChains(rhythm: s.rhythmActive && s.rhythmUnit == .bar ? s.rhythm : .free,
                                        melody: s.melodyActive && s.melodyUnit == .pass && s.melodySource == max(0, min(3, lane)) ? s.melody : .free,
                                        barBeats: barBeats, lapBeats: lapBeats)
    }
    c.schedule = euclideousAttachedSchedule(scheduleSet, lane: lane, barBeats: barBeats)
    if let o = scheduleSet?.sceneOrigin(lane: lane) { c.barBeats = barBeats; c.lapBeats = lapBeats; c.startBeat = o.beat; c.startTick = o.tick }   // SCENES §2.6
    return c
}

// MARK: - RESETS IN DRUM MODE §2.0 (Paul 2026-12-11): DRUM and MELODIC resets are independent
//
// A lane's nine restart fields above are the ACTIVE set — the one every reader (engine, schedule, editor, lock, presets) already reads, and always the set
// of the lane's CURRENT mode. The other mode's set waits in `EuclidLine.restartStash`, tagged with its mode. Changing a lane's mode goes through ONE writer,
// `setLaneModeSwappingResets`, which swaps the two sets, so neither mode's resets ever leak into the other. A lane that has never changed mode since this
// ferry has no stash: its first change COPIES the active set into the new mode (the plan's copy-once — a drum session keeps its sound) and stashes the
// original. DRUM sets never hold a RHYTHM RIFF unit (it counts the melodic riff a drum lane hides): it becomes BAR with the same counts.

/// One mode's restart fields, exactly as `EuclidLine` stores them.
struct EuclideousRestartFields: Codable, Equatable {
    var rhythmLinks: [UInt8]? = nil
    var rhythmUnit: EuclideousRhythmRestartUnit? = nil
    var rhythmSource: Int? = nil
    var rhythmOn: Bool? = nil
    var melodyLinks: [UInt8]? = nil
    var melodyUnit: EuclideousMelodyRestartUnit? = nil
    var melodySource: Int? = nil
    var melodyOn: Bool? = nil
    var melodyWithRhythm: Bool? = nil

    init(rhythmLinks: [UInt8]? = nil, rhythmUnit: EuclideousRhythmRestartUnit? = nil, rhythmSource: Int? = nil, rhythmOn: Bool? = nil,
         melodyLinks: [UInt8]? = nil, melodyUnit: EuclideousMelodyRestartUnit? = nil, melodySource: Int? = nil, melodyOn: Bool? = nil, melodyWithRhythm: Bool? = nil) {
        self.rhythmLinks = rhythmLinks; self.rhythmUnit = rhythmUnit; self.rhythmSource = rhythmSource; self.rhythmOn = rhythmOn
        self.melodyLinks = melodyLinks; self.melodyUnit = melodyUnit; self.melodySource = melodySource; self.melodyOn = melodyOn; self.melodyWithRhythm = melodyWithRhythm
    }
    /// Decode-tolerant: a garbled field reads nil, never failing the set; links validated for their unit, sources clamped (the lane decoder's own rules).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rhythmUnit = (try? c.decodeIfPresent(EuclideousRhythmRestartUnit.self, forKey: .rhythmUnit)).flatMap { $0 }
        rhythmSource = (try? c.decodeIfPresent(Int.self, forKey: .rhythmSource)).flatMap { $0 }.map { max(0, min(3, $0)) }
        rhythmOn = (try? c.decodeIfPresent(Bool.self, forKey: .rhythmOn)).flatMap { $0 }
        melodyUnit = (try? c.decodeIfPresent(EuclideousMelodyRestartUnit.self, forKey: .melodyUnit)).flatMap { $0 }
        melodySource = (try? c.decodeIfPresent(Int.self, forKey: .melodySource)).flatMap { $0 }.map { max(0, min(3, $0)) }
        melodyOn = (try? c.decodeIfPresent(Bool.self, forKey: .melodyOn)).flatMap { $0 }
        melodyWithRhythm = (try? c.decodeIfPresent(Bool.self, forKey: .melodyWithRhythm)).flatMap { $0 }
        rhythmLinks = (try? c.decodeIfPresent([UInt8].self, forKey: .rhythmLinks)).flatMap { $0 }.map { euclideousRestartValidLinks($0, hit: false) }
        melodyLinks = (try? c.decodeIfPresent([UInt8].self, forKey: .melodyLinks)).flatMap { $0 }.map { euclideousRestartValidLinks($0, hit: melodyUnit == .hit) }
    }
    /// §2.0: the DRUM rule — no RHYTHM RIFF unit (BAR keeps the counts: both ladders are 1, 2, 3, 4, 6, 8).
    func drumNormalized() -> EuclideousRestartFields {
        var f = self
        if f.rhythmUnit == .riff { f.rhythmUnit = .bar; f.rhythmSource = nil }
        return f
    }
}

/// The OTHER mode's restart set, tagged with the mode it belongs to.
struct EuclideousRestartStash: Codable, Equatable {
    var drum: Bool
    var fields: EuclideousRestartFields
}

extension EuclidLine {
    /// The ACTIVE restart set (the current mode's) as one value.
    var restartFields: EuclideousRestartFields {
        get {
            EuclideousRestartFields(rhythmLinks: restartRhythmBars, rhythmUnit: restartRhythmUnit, rhythmSource: restartRhythmSource, rhythmOn: restartRhythmOn,
                                    melodyLinks: restartMelodyPasses, melodyUnit: restartMelodyUnit, melodySource: restartMelodySource, melodyOn: restartMelodyOn,
                                    melodyWithRhythm: restartMelodyWithRhythm)
        }
        set {
            restartRhythmBars = newValue.rhythmLinks; restartRhythmUnit = newValue.rhythmUnit; restartRhythmSource = newValue.rhythmSource; restartRhythmOn = newValue.rhythmOn
            restartMelodyPasses = newValue.melodyLinks; restartMelodyUnit = newValue.melodyUnit; restartMelodySource = newValue.melodySource; restartMelodyOn = newValue.melodyOn
            restartMelodyWithRhythm = newValue.melodyWithRhythm
        }
    }
    /// §2.0 THE one lane-mode writer: sets `laneMode` and, when the lane crosses between DRUM and MELODIC, swaps the active restart set with the stashed one
    /// (or, never separated, keeps a copy — copy-once). Entering DRUM always applies the drum rule (no RIFF unit). DRUM ↔ DRUM (e.g. a stored KIT) swaps nothing.
    mutating func setLaneModeSwappingResets(_ m: EuclideousLaneMode) {
        let wasDrum = laneModeResolved == .drum
        laneMode = m
        let isDrum = laneModeResolved == .drum
        guard wasDrum != isDrum else { return }
        let leaving = restartFields
        if let s = restartStash, s.drum == isDrum { restartFields = s.fields }
        restartStash = EuclideousRestartStash(drum: wasDrum, fields: leaving)
        if isDrum { restartFields = restartFields.drumNormalized() }
    }
}
