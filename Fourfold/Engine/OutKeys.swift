//  OutKeys.swift — OUT GRID, AMENDMENT 1 (Docs/ferry-out-grid-amend-1.md, 2026-12-29): an M and an S for every lane half and every output. Findings: Docs/out-grid-amend-1-findings.md.
//  The 24 keys as plain values: which is lit, what a tap writes, what a finger that is down makes the engine play, and the one function that says which outputs are heard. The views only paint and report touches.
//
//  §3.1  The key over a half is the half's PLAY: the lane's own PLAY button, its triangle, its looks and its tap (ONE PLAY, Paul 2027-01-01: "mute on outs' top axis and play on the lanes have two languages for the same
//        behaviour"). It is lit while the half plays. What a half shows is `euclideousHalfShow`, what a tap does is `euclideousHalfTapKind`; the lane's button, this key, the header's pips and the strip's rails all ask those two.
//        (Until that day it was an M: first the PLAY button turned round, then, from 2026-12-30, the half's own switch.) An M is an output's alone.
//  §3.2  S on a half is MIX's part solo: the same latched mask.
//  §3.3  M on an output is the output mute.
//  §3.4  S on an output is `PluginState.euclideousOutputSoloMask`, the one new stored field.
//  §3.6  `outOutputsHeard` turns the mutes, the solos and any finger that is down into the outputs that are heard. Everything that used to read the output mute to know what sounds reads that.
//  §4    A key flips as the finger lands and stays so while it is down; lifted before 300 ms it keeps what it shows, later it goes back to what is stored (`OutKeyFingers`).
//
//  REVISED 2026-12-30 (the same file; the text of 29 December is Docs/ferry-out-grid-amend-1-of-29-dec.md):
//  §3.5  ONE EDGE AT A TIME, for solos only: lighting an S on one edge puts out every S on the other (`OutSolos`). A document that holds both (build 1.1.0 (20), which let two solos cross, could save one) plays and shows
//        both, as that build did, until an S is next lit: THE RULE (nothing saved sounds different until the user changes something) outranks the ferry's "the lanes' count and the outputs' don't". Reported to Paul.
//  §3.10 A scene holds every M and S (`FourfoldSceneSolos` in FourfoldScenes.swift); §3.13 the session's BEFORE (`PluginState.euclideousSolosBefore`), written by `writeSolos`, the one write of a solo that is no load.

import Foundation

// MARK: - ONE PLAY (Paul 2027-01-01): what a half shows and what a tap on its PLAY does, in one place

/// What a lane half is doing, as every one of its controls shows it.
/// `playing`: its switch is on, the header's is on and it has something to play. `stopped`: its own switch is off, or its lane's retired one is. `held`: it is on, and the header's master has stopped it.
/// `empty`: it has nothing to play, whatever its switches say: no HITS, no rung lit, no drum in the kit, a riff with no note. (A solo and an output's mute are not its own doing, and are shown where they are.)
enum EuclideousHalfShow: Equatable {
    case playing, stopped, held, empty
    /// Lit, or lit and faded: it would sound but for the header.
    var on: Bool { self == .playing || self == .held }
    /// What VoiceOver says of the button.
    var spoken: String { switch self { case .playing: return "on"; case .stopped: return "off"; case .held: return "on, held by header"; case .empty: return "off, nothing to play" } }
}
/// How strongly its PLAY is drawn: held by the header 40 % (HEADER v2 §3.5), with nothing to play 42 % (the page's one dim).
func euclideousHalfOpacity(_ show: EuclideousHalfShow) -> Double { switch show { case .playing, .stopped: return 1; case .held: return 0.4; case .empty: return EuclideousLaneDimStyle.opacity } }
/// Has the lane a hit to play: its own HITS, those of the lane it takes its EUCLID from, or an inverted pattern. The Router's own gate (`runEuclidLine`'s caller).
func euclideousLaneHasHits(_ lines: [EuclidLine], _ lane: Int) -> Bool {
    guard lane >= 0, lane < lines.count else { return false }
    return lines[lane].patternMissResolved || lines[euclideousEuclidRoot(lines, lane).root].pulses > 0
}
/// A lane that takes another's EUCLID has no HITS of its own to give.
func euclideousLaneOwnsHits(_ lines: [EuclidLine], _ lane: Int) -> Bool { euclideousEuclidRoot(lines, lane).root == lane }
/// Has the kit a rank lit. Nothing stored is the default kit, which has one.
func euclideousKitHasRanks(_ l: EuclidLine) -> Bool { l.drumPoolLit.map { $0.count != 8 || $0.contains(true) } ?? true }
/// Has a half anything to play, its lane's HITS apart: a lit rung; a second drum with a rank lit; a riff with a note in it. A running FILL brings notes of its own to a riff and a kit, and a lane that SHADOWs or ECHOes another
/// plays that one's: those are never called empty.
func euclideousHalfHasNotes(_ l: EuclidLine, second: Bool, riffEmpty: Bool) -> Bool {
    if l.laneModeResolved == .drum { return !second || l.swapOnResolved && (euclideousKitHasRanks(l) || l.fillRuns(isDrum: true)) }
    if second { return euclideousNotesHaveSelection(l) }
    return !riffEmpty || l.usesFill || l.listenPitchResolved == .shadow || l.listenPitchResolved == .echo
}
func euclideousHalfShow(_ lines: [EuclidLine], lane: Int, second: Bool, masterOn: Bool, riffEmpty: Bool) -> EuclideousHalfShow {
    guard lane >= 0, lane < lines.count, euclideousLaneHasHits(lines, lane), euclideousHalfHasNotes(lines[lane], second: second, riffEmpty: riffEmpty) else { return .empty }
    return outHalfIsMuted(lines[lane], second: second) ? .stopped : masterOn ? .playing : .held
}
/// Has the session's riff no note at all: MONO, every column a rest; POLY, no notes.
func euclideousRiffIsEmpty(ranks: [Int]) -> Bool { !ranks.contains { $0 != 0 } }
extension PluginState {
    var riffIsEmpty: Bool {
        riffPolyResolved ? polyRiffResolved.isEmpty : euclideousRiffIsEmpty(ranks: riffsResolved[activeRiffResolved].ranksResolved(drum: euclideousSessionIsDrum(euclideousLinesResolved)))
    }
}

/// What a tap on a half's PLAY does. A half that plays stops. Any other starts, whatever had stopped it; with its header's master off the master comes back on with it, which in MELODIC leaves that lane's half playing alone
/// (RE-ENABLE ON ENABLE, Paul 2026-11-20; `euclideousEnableLanePartSolo`). One that stays empty after the tap (a riff with no note, HITS taken from a lane that has none) turns on its own switch and no master: there is nothing to hear.
enum EuclideousHalfTapKind: Equatable { case stop, start, startWithMaster }
func euclideousHalfTapKind(_ lines: [EuclidLine], lane: Int, second: Bool, masterOn: Bool, riffEmpty: Bool) -> EuclideousHalfTapKind {
    if euclideousHalfShow(lines, lane: lane, second: second, masterOn: masterOn, riffEmpty: riffEmpty) == .playing { return .stop }
    guard !masterOn, lane >= 0, lane < lines.count else { return .start }
    var after = lines
    euclideousHalfStart(&after[lane], second: second, hasHits: euclideousLaneHasHits(lines, lane), ownsHits: euclideousLaneOwnsHits(lines, lane))
    return euclideousHalfShow(after, lane: lane, second: second, masterOn: true, riffEmpty: riffEmpty) == .playing ? .startWithMaster : .start
}
/// Stops a half: its own switch, and nothing else of the lane.
func euclideousHalfStop(_ l: inout EuclidLine, second: Bool) { if second { l.notesOn = false } else { l.riffOn = false } }
/// Starts a half, and gives it what it needs to sound: a stack with no rung lit its lowest, a kit its second drum and its lowest rank, a lane with no HITS one. One tap, one half: on a lane that was stopped, or had no HITS, the other
/// half doesn't start with it (on a lane with no HITS its switch is left alone if it has nothing to play anyway).
func euclideousHalfStart(_ l: inout EuclidLine, second: Bool, hasHits: Bool, ownsHits: Bool) {
    outLaneStartMuted(&l)
    let needsHit = !hasHits && ownsHits, drum = l.laneModeResolved == .drum
    if needsHit, euclideousHalfHasNotes(l, second: !second, riffEmpty: false), !outHalfIsMuted(l, second: !second) { euclideousHalfStop(&l, second: !second) }
    if !second { if !l.riffOnResolved { l.riffOn = true } }
    else {
        if !l.notesOnResolved { l.notesOn = true }
        if drum {
            if !l.swapOnResolved { l.swapOn = true }
            if !euclideousKitHasRanks(l) { euclideousDrumToggleLit(&l, lane: 0, template: nil, rank: 1) }      // (the lit ranks are stored here, so neither the lane nor the template is asked)
        } else if !euclideousNotesHaveSelection(l) { var order = EuclideousLitOrder(); order.append(0); l.setLitOrder(order) }
    }
    if needsHit { let was = l; euclideousSliderCommit(.hits, &l, snapshot: was, newValue: 1) }
}
/// Lighting a rung (or a kit's rank) starts its half, on a stopped lane too; taking one away never does (Paul 2027-01-01). The header's master is left as it is: a stop there is a stop for all four lanes.
func euclideousSecondHalfStarts(_ l: inout EuclidLine) {
    outLaneStartMuted(&l)
    if l.laneModeResolved == .drum, !l.swapOnResolved { l.swapOn = true }
    if !l.notesOnResolved { l.notesOn = true }
}
/// A lane's first hit starts its riff or drum, when neither half would play it: a stopped lane, or both halves off or with nothing to play. `was`: the lane before the touch that brought the hit.
func euclideousFirstHitStarts(_ l: inout EuclidLine, was: EuclidLine) {
    guard was.pulses == 0, !was.patternMissResolved, l.pulses > 0, outLaneIsMuted(l) else { return }
    outLaneStartMuted(&l)
    if !l.riffOnResolved { l.riffOn = true }
}

/// Is a half's own switch off: RIFF or DRUM `riffOn`, STACK or KIT `notesOn`, or its lane's retired switch (22 of the 63 factory presets ship lane 4 stopped, CHORD ARP among them). Having nothing to play is no switch.
func outHalfIsMuted(_ l: EuclidLine, second: Bool) -> Bool { !l.enabledResolved || (second ? !l.notesOnResolved : !l.riffOnResolved) }
/// A lane whose retired switch is off, turned into a started lane with both halves' switches off: it sounds the same (nothing) and reads the same (both halves stopped), and from here each half has its own switch.
/// The page makes this write with NO undo step before a tap's own (undo leaves the retired switch as it finds it, so the step that follows must go back to both halves off, not to both on).
func outLaneStartMuted(_ l: inout EuclidLine) {
    guard !l.enabledResolved else { return }
    l.enabled = true; l.riffOn = false; l.notesOn = false
}

// MARK: - the keys

/// One of the 24 keys. A part is 2 × lane + (the stack or kit ? 1 : 0), an output 0…3 = A…D.
enum OutKey: Hashable {
    case halfPlay(Int), halfSolo(Int), outMute(Int), outSolo(Int)
    /// 0…23: the halves' PLAYs, the halves' Ss, the outputs' Ms, the outputs' Ss.
    var index: Int { switch self { case let .halfPlay(p): return p; case let .halfSolo(p): return 8 + p; case let .outMute(o): return 16 + o; case let .outSolo(o): return 20 + o } }
    init?(index i: Int) {
        switch i { case 0..<8: self = .halfPlay(i); case 8..<16: self = .halfSolo(i - 8); case 16..<20: self = .outMute(i - 16); case 20..<24: self = .outSolo(i - 20); default: return nil }
    }
    static let all: [OutKey] = (0..<24).compactMap { OutKey(index: $0) }
    var isSolo: Bool { switch self { case .halfSolo, .outSolo: return true; default: return false } }
    var isOutput: Bool { switch self { case .outMute, .outSolo: return true; default: return false } }
}

/// A key under a finger: what it shows while the finger is down, the opposite of what it was as the finger landed (§4.1). `mute`: for an output's M that shows unlit, the cells the tap would put back (a painted pattern OUT
/// remembers, or all sixteen).
struct OutKeyHeld: Equatable { var key: OutKey, lit: Bool, mute: EuclideousOutputMute? = nil }
/// The keys under fingers, in the order they landed. View state: never saved (§4.3).
struct OutKeysHeld: Equatable {
    var keys: [OutKeyHeld] = []
    static let none = OutKeysHeld()
    var isEmpty: Bool { keys.isEmpty }
    func held(_ k: OutKey) -> OutKeyHeld? { keys.first { $0.key == k } }
    /// A finger is on an S, a half's or an output's: either moves the halves' solo (§3.5: an output's S that lights sets the halves' aside), and the part solo's live word is told without waiting for a snapshot.
    var holdsSolo: Bool { keys.contains { $0.key.isSolo } }
}

// MARK: - §3.4, §3.5: the latched solos

/// The latched solos of a session as they are stored: the older lane mask (folded into the parts by the first write), the eight parts, the four outputs.
struct OutSolos: Equatable {
    var lane: UInt8 = 0, part: UInt8 = 0, out: UInt8 = 0
    init(lane: UInt8 = 0, part: UInt8 = 0, out: UInt8 = 0) { self.lane = lane & 0x0F; self.part = part; self.out = out & 0x0F }
    /// As the document stores them.
    init(stored s: PluginState) { self.init(lane: s.euclideousSoloMaskResolved, part: s.euclideousPartSoloMaskResolved, out: s.euclideousOutputSoloMask ?? 0) }
    /// The halves soloed, an older lane mask folded in.
    var parts: UInt8 { euclideousSoloFold(laneMask: lane, partMask: part) }
    /// The outputs soloed.
    var outputs: UInt8 { out & 0x0F }
    var isNone: Bool { parts == 0 && outputs == 0 }
    /// §3.5 — the halves' Ss become `new`. One that lights puts out every S of the outputs; one that goes out changes no other key.
    mutating func setParts(_ new: UInt8) {
        if new & ~parts != 0 { out = 0 }
        part = new; lane = 0
    }
    mutating func set(part p: Int, lit: Bool) { let bit = UInt8(1) << UInt8(p); setParts(lit ? parts | bit : parts & ~bit) }
    /// §3.5 — an output's S. One that lights puts out every S of the halves, and joins the outputs already lit.
    mutating func set(output o: Int, lit: Bool) {
        let bit = (UInt8(1) << UInt8(o)) & 0x0F, was = outputs
        out = lit ? was | bit : was & ~bit
        if lit { lane = 0; part = 0 }
    }
    /// What the keys show and the engine plays: two sets of stored masks that light the same Ss are the same solos.
    func shows(_ o: OutSolos) -> Bool { parts == o.parts && outputs == o.outputs }
}
extension PluginState {
    /// THE one write of the latched solos that is no load: a key, MIX's S, the lane's SOLO tile, a tap that clears them (§6.2). §3.13: the first one that changes any of them writes BEFORE, the solos as they were, in this same
    /// write, once, whether or not a scene needs it. A value at its default is stored as nil, as each mask's own writer always stored it.
    mutating func writeSolos(_ s: OutSolos) {
        let was = OutSolos(stored: self)
        guard s != was else { return }
        if euclideousSolosBefore == nil { euclideousSolosBefore = FourfoldSceneSolos(was) }
        euclideousSoloMask = s.lane == 0 ? nil : s.lane; euclideousPartSoloMask = s.part == 0 ? nil : s.part; euclideousOutputSoloMask = s.out == 0 ? nil : s.out
    }
}

// MARK: - §3.6: the outputs that are heard

/// §3.6 — THE one function: the stored output mutes, the stored output solos and any finger that is down, as the mutes the engine and every display act on. An output that isn't heard has all sixteen cells clear, exactly as its
/// own mute would leave it, so soloing A is the same, everywhere, as muting B, C and D. One that is heard keeps its cells, painted ones included. M beats S: a muted output stays silent when it is soloed.
/// With no output soloed and no finger down it returns `mutes` untouched (§3.7).
func outOutputsHeard(_ mutes: EuclideousOutputMutes, solo: UInt8, held: OutKeysHeld = .none) -> EuclideousOutputMutes {
    var m = mutes, solo = solo & 0x0F
    for h in held.keys {
        switch h.key {
        case let .outMute(o): m[o] = outMuteShown(m[o], held: h)
        case let .outSolo(o): if h.lit { solo |= UInt8(1) << UInt8(o) } else { solo &= ~(UInt8(1) << UInt8(o)) }
        default: break
        }
    }
    guard solo != 0 else { return m }
    for o in 0..<4 where solo & (UInt8(1) << UInt8(o)) == 0 && !m[o].isFullyMuted { var x = m[o]; x.cells16 = 0; m[o] = x }
    return m
}
/// An output's mute as its M shows it under a finger: muted, or sounding with the cells the tap would put back. Where it already is what the key shows (a scene brought it about) it is left as it is.
func outMuteShown(_ m: EuclideousOutputMute, held h: OutKeyHeld) -> EuclideousOutputMute {
    guard m.isFullyMuted != h.lit else { return m }
    var x = m
    x.cells16 = h.lit ? 0 : (h.mute.map { $0.isFullyMuted ? 0xFFFF : $0.cells16 } ?? 0xFFFF)
    return x
}
/// Is an output heard: its M isn't lit, and it is soloed or none is (test 2). `mutes` are the stored ones.
func outOutputIsHeard(_ o: Int, mutes: EuclideousOutputMutes, solo: UInt8, held: OutKeysHeld = .none) -> Bool { !outOutputsHeard(mutes, solo: solo, held: held)[o].isFullyMuted }
/// §2.5, §2.9, §6.1 — is an output silenced by a solo and not by its own mute: another output is soloed, this one isn't, and its own M isn't lit. (The two never stack: its own mute has the last word on how it looks.)
func outOutputSoloSilenced(_ o: Int, mutes: EuclideousOutputMutes, solo: UInt8, held: OutKeysHeld = .none) -> Bool {
    let stored = outOutputsHeard(mutes, solo: 0, held: OutKeysHeld(keys: held.keys.filter { if case .outMute = $0.key { return true }; return false }))
    return !stored[o].isFullyMuted && outOutputsHeard(mutes, solo: solo, held: held)[o].isFullyMuted
}

// MARK: - what the keys read and write

/// Everything of a session the 24 keys read or write.
struct OutKeysDoc: Equatable {
    var lines: [EuclidLine]
    var masters = OutGridMasters()
    var mutes = EuclideousOutputMutes()
    /// The latched solos: the older lane mask (folded into the parts by the first tap, as MIX's S does), the eight parts, the four outputs.
    var laneSolo: UInt8 = 0, partSolo: UInt8 = 0, outSolo: UInt8 = 0
    /// The session's riff has no note (`euclideousRiffIsEmpty`): read, never written.
    var riffEmpty = false

    init(lines: [EuclidLine], masters: OutGridMasters = OutGridMasters(), mutes: EuclideousOutputMutes = EuclideousOutputMutes(), laneSolo: UInt8 = 0, partSolo: UInt8 = 0, outSolo: UInt8 = 0, riffEmpty: Bool = false) {
        self.riffEmpty = riffEmpty; self.lines = lines; self.masters = masters; self.mutes = mutes; self.laneSolo = laneSolo; self.partSolo = partSolo; self.outSolo = outSolo & 0x0F
    }
    init(_ s: PluginState) {
        self.init(lines: s.euclideousLinesResolved, masters: OutGridMasters(riff: s.riffMasterResolved, stack: s.stackMasterResolved, drum: s.drumMasterResolved, kit: s.swapMasterResolved),
                  mutes: s.euclideousOutputMutesResolved, laneSolo: s.euclideousSoloMaskResolved, partSolo: s.euclideousPartSoloMaskResolved, outSolo: s.euclideousOutputSoloMask ?? 0, riffEmpty: s.riffIsEmpty)
    }
    /// The same with no lanes in it, for a reader that wants the masks and the mutes alone (review of 2026-12-31: `showing` copies the doc, and a held key over a half then copied all four lanes, dozens of times in one
    /// pass of the page). A half's PLAY does nothing to such a doc, and no mask or mute depends on a lane, so every solo and every output's mute reads the same as from the whole one.
    init(masks s: PluginState) {
        self.init(lines: [], masters: OutGridMasters(riff: s.riffMasterResolved, stack: s.stackMasterResolved, drum: s.drumMasterResolved, kit: s.swapMasterResolved),
                  mutes: s.euclideousOutputMutesResolved, laneSolo: s.euclideousSoloMaskResolved, partSolo: s.euclideousPartSoloMaskResolved, outSolo: s.euclideousOutputSoloMask ?? 0)
    }
    /// The three solo masks as one value (§3.5's rules are `OutSolos`').
    var solos: OutSolos {
        get { OutSolos(lane: laneSolo, part: partSolo, out: outSolo) }
        set { laneSolo = newValue.lane; partSolo = newValue.part; outSolo = newValue.out }
    }
    /// Written back as each field's own writer stores it: a value at its default is stored as nil where it was nil, so a document nothing has changed in stays byte for byte what it was.
    func apply(to s: inout PluginState) {
        if !lines.isEmpty, lines != s.euclideousLinesResolved { s.euclideousLines = lines }                     // (a doc of masks alone has no lanes to write)
        if masters.riff != s.riffMasterResolved { s.riffMaster = masters.riff }
        if masters.stack != s.stackMasterResolved { s.stackMaster = masters.stack }
        if masters.drum != s.drumMasterResolved { s.drumMaster = masters.drum }
        if masters.kit != s.swapMasterResolved { s.swapMaster = masters.kit }
        if mutes != s.euclideousOutputMutesResolved { s.euclideousOutputMutes = mutes.isAllDefault ? nil : mutes }
        let was = OutSolos(stored: s)
        if laneSolo != was.lane { s.euclideousSoloMask = laneSolo == 0 ? nil : laneSolo }
        if partSolo != was.part { s.euclideousPartSoloMask = partSolo == 0 ? nil : partSolo }
        if outSolo != was.out { s.euclideousOutputSoloMask = outSolo == 0 ? nil : outSolo }
    }

    /// The parts a latched solo names, an older lane mask folded in.
    var soloedParts: UInt8 { euclideousSoloFold(laneMask: laneSolo, partMask: partSolo) }
    /// The outputs soloed.
    var soloedOutputs: UInt8 { outSolo & 0x0F }

    /// What a half shows (ONE PLAY). A doc of masks alone has no lanes: nothing plays in it.
    func show(_ p: Int) -> EuclideousHalfShow {
        guard p / 2 < lines.count else { return .empty }
        return euclideousHalfShow(lines, lane: p / 2, second: p % 2 == 1, masterOn: masters.on(lines[p / 2], second: p % 2 == 1), riffEmpty: riffEmpty)
    }
    /// §3.1–§3.4 — is a key lit: a half's PLAY while it plays, an M while its output is muted, an S while it is soloed.
    func isLit(_ k: OutKey) -> Bool {
        switch k {
        case let .halfPlay(p): return show(p) == .playing
        case let .halfSolo(p): return soloedParts & (UInt8(1) << UInt8(p)) != 0
        case let .outMute(o): return mutes[o].isFullyMuted
        case let .outSolo(o): return soloedOutputs & (UInt8(1) << UInt8(o)) != 0
        }
    }
    /// §3.1–§3.5 — a tap on a key. An S that lights puts out every S on the other edge; no other key changes another. `cells`: the painted pattern OUT remembers for an output its M covers. Returns the pattern to remember, for an output's M that has just covered one.
    @discardableResult mutating func tap(_ k: OutKey, cells: UInt16? = nil) -> UInt16? {
        switch k {
        case let .halfPlay(p):
            let lane = p / 2, second = p % 2 == 1
            guard lane < lines.count else { return nil }
            switch euclideousHalfTapKind(lines, lane: lane, second: second, masterOn: masters.on(lines[lane], second: second), riffEmpty: riffEmpty) {
            case .stop: euclideousHalfStop(&lines[lane], second: second)
            case .start:
                let hasHits = euclideousLaneHasHits(lines, lane), ownsHits = euclideousLaneOwnsHits(lines, lane)
                euclideousHalfStart(&lines[lane], second: second, hasHits: hasHits, ownsHits: ownsHits)
            case .startWithMaster:
                let drum = lines[lane].laneModeResolved == .drum
                lines = euclideousEnableLanePartSolo(lines, lane: lane, isNotes: second, solo: !drum); masters.turnOn(drum: drum, second: second)
            }
        case let .halfSolo(p): var s = solos; s.set(part: p, lit: !isLit(k)); solos = s
        case let .outMute(o): var m = mutes[o]; let was = outTileTap(&m, remembered: cells); mutes[o] = m; return was
        case let .outSolo(o): var s = solos; s.set(output: o, lit: !isLit(k)); solos = s
        }
        return nil
    }
    /// §4.1, §4.3 — a tap's write: the key becomes what it showed under its finger, as if no other key were down. Where the session is that already (a scene brought it about) nothing changes.
    mutating func set(_ k: OutKey, lit: Bool, cells: UInt16? = nil) { if isLit(k) != lit { tap(k, cells: cells) } }

    /// §4.4 — the session as the keys under fingers show it: what is stored with the keys that are down laid over it, oldest first; each that isn't already what its finger shows is tapped. So an S that lights sets the other
    /// edge's solos aside (§4.2), and with an S held on each edge the one that landed last shows and sounds (§4.5). Nothing of this is stored (§4.3).
    func showing(_ held: OutKeysHeld) -> OutKeysDoc {
        guard !held.isEmpty else { return self }
        var d = self
        for h in held.keys where d.isLit(h.key) != h.lit {
            if case let .outMute(o) = h.key { d.mutes[o] = outMuteShown(d.mutes[o], held: h) } else { d.tap(h.key) }
        }
        return d
    }
    /// What the engine is given: the session as the fingers show it, with the output mutes replaced by the outputs heard (§3.6) and no output solo left to apply.
    func heard(_ held: OutKeysHeld = .none) -> OutKeysDoc {
        var d = showing(held)
        d.mutes = outOutputsHeard(d.mutes, solo: d.soloedOutputs); d.outSolo = 0
        return d
    }
}

/// What the rest of the page reads of the keys, worked out ONCE a pass (review of 2026-12-31: the page asked for each of these dozens of times a pass, and each asking laid the held keys over the session again):
/// the outputs heard (§3.6), and the halves' latched solos as the keys under fingers show them (§4.4).
struct OutKeysSeen: Equatable {
    var heard = EuclideousOutputMutes()
    var laneSolo: UInt8 = 0, partSolo: UInt8 = 0
    init() {}
    /// `shut`: the outputs a Controller has put out (EMITTER TOGGLES §2.1).
    init(mutes: EuclideousOutputMutes, laneSolo: UInt8, partSolo: UInt8, outSolo: UInt8, held: OutKeysHeld, shut: UInt8 = 0) {
        var d = OutKeysDoc(lines: [], mutes: mutes, laneSolo: laneSolo, partSolo: partSolo, outSolo: outSolo)       // no lanes: nothing here depends on one
        if !held.isEmpty { d = d.showing(held) }
        heard = outOutputsIn(d.soloedOutputs == 0 ? d.mutes : outOutputsHeard(d.mutes, solo: d.soloedOutputs), out: shut); self.laneSolo = d.laneSolo; self.partSolo = d.partSolo
    }
}

/// The document the snapshot is built from while keys are held: `s` with the keys' fields as the fingers show them. The output solo stays a field of it (the builder applies it, §3.6). With no finger down it is `s` itself.
func outKeysRenderDoc(_ s: PluginState, held: OutKeysHeld) -> PluginState {
    guard !held.isEmpty else { return s }
    var out = s
    let lanes = held.keys.contains { if case .halfPlay = $0.key { return true }; return false }               // the lanes are read, compared and written only for a held PLAY of a half
    (lanes ? OutKeysDoc(s) : OutKeysDoc(masks: s)).showing(held).apply(to: &out)
    return out
}

// MARK: - §4: the press

/// §4.1 — how a lift ends a press: before 300 ms the key keeps what it shows (a tap, which stores it); later it goes back to what is stored (a hold, which stores nothing).
enum OutKeyLift: Equatable { case keeps(lit: Bool), goesBack }
func outKeyLift(lit: Bool, downAt: Double, liftedAt: Double) -> OutKeyLift { liftedAt - downAt < OutKeyFingers<Int>.holdSeconds ? .keeps(lit: lit) : .goesBack }

/// §4 — the fingers on the 24 keys. Each finger is its own and settles its own key (§4.4); a key takes one finger at a time; a finger that slides off still belongs to its key (§4.5). Plain values: the view hands them its touches.
struct OutKeyFingers<ID: Hashable> {
    static var holdSeconds: Double { EuclideousRingPress.holdSeconds }
    enum Says: Equatable {
        /// The finger has landed: the key shows `lit` from now on.
        case down(OutKey, lit: Bool)
        /// The finger has lifted. `keeps`: a tap, which stores what the key showed; nil: a hold, or a touch that was taken away, which stores nothing.
        case up(OutKey, keeps: Bool?)
    }
    private var down: [(id: ID, key: OutKey, lit: Bool, at: Double)] = []
    var isEmpty: Bool { down.isEmpty }
    var keys: [OutKey] { down.map { $0.key } }

    /// `storedLit`: is the key lit as the finger lands. `touching`: every finger on the glass now (nil: not known); one whose lift was never reported is let go as a hold.
    mutating func began(_ id: ID, on key: OutKey, storedLit: Bool, at t: Double, touching: Set<ID>? = nil) -> [Says] {
        var says: [Says] = []
        for f in down where f.id == id || !(touching?.contains(f.id) ?? true) { says.append(.up(f.key, keeps: nil)) }
        down.removeAll { f in f.id == id || !(touching?.contains(f.id) ?? true) }
        guard !down.contains(where: { $0.key == key }) else { return says }
        down.append((id, key, !storedLit, t))
        return says + [.down(key, lit: !storedLit)]
    }
    mutating func lifted(_ id: ID, at t: Double) -> [Says] {
        guard let i = down.firstIndex(where: { $0.id == id }) else { return [] }
        let f = down.remove(at: i)
        if case let .keeps(lit) = outKeyLift(lit: f.lit, downAt: f.at, liftedAt: t) { return [.up(f.key, keeps: lit)] }
        return [.up(f.key, keeps: nil)]
    }
    /// The system took the touch: nothing is stored.
    mutating func cancelled(_ id: ID) -> [Says] {
        guard let i = down.firstIndex(where: { $0.id == id }) else { return [] }
        return [.up(down.remove(at: i).key, keeps: nil)]
    }
    /// §4.5 — everything that ends every press at once: nothing is stored.
    mutating func endAll() -> [Says] { let says = down.map { Says.up($0.key, keeps: nil) }; down = []; return says }
}
