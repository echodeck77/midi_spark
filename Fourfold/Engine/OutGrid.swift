//  OutGrid.swift — OUT GRID (Docs/ferry-out-grid.md, 2026-12-24): the lower-right panel's OUT tab. Outputs A–D down the side, lanes 1–4 across, two buttons a cell: riff | stack, or drum | kit.
//  What the grid shows of the document, what its three taps write, the notes behind its light and labels, and how each state looks — as plain values. The view (`UI/OutGridViews.swift`) only paints them. The frames, the light curve, the
//  gate line and the header's rule are the ferry's §7 functions at the end of `Derivations.swift`.
//
//  Parts are numbered as everywhere: 2 × lane + (the stack or kit ? 1 : 0). A button is a part at an output: part × 4 + output.

import Foundation
import CoreGraphics

// MARK: - the document's side

/// Is a part's PLAY button on — the one rule the PLAY buttons show: the riff's and the drum's own flag, the stack's flag with a note lit, the kit's flag with its second drum on.
func euclideousPartPlayIsOn(_ l: EuclidLine, second: Bool) -> Bool {
    if l.laneModeResolved == .drum { return second ? l.swapOnResolved && l.notesOnResolved : l.riffOnResolved }
    return !euclideousMixLayerIsOff(l, notes: second)
}

/// The header's four PLAY masters.
struct OutGridMasters: Equatable {
    var riff = true, stack = true, drum = true, kit = true
    func on(_ l: EuclidLine, second: Bool) -> Bool { l.laneModeResolved == .drum ? (second ? kit : drum) : (second ? stack : riff) }
}

/// Everything the grid shows that isn't light.
struct OutGridState: Equatable {
    var drum = [Bool](repeating: false, count: 4)                    // per lane (a session is all one mode)
    var routed = [UInt8](repeating: 0, count: 8)                     // per part: its outputs, bit 0 = A
    var plays = [Bool](repeating: true, count: 8)                    // per part: its PLAY, its master and its lane are on
    var soloSilenced = [Bool](repeating: false, count: 8)            // per part: MIX's solo keeps it quiet
    var laneMuted = [Bool](repeating: false, count: 4)
    var mutes = EuclideousOutputMutes()
    var ranks = [UInt8](repeating: 0, count: 8)                      // per part: the ranks in play, bit 0 = rank 1; 0 for the main drum, which has none
    func used(output o: Int) -> Bool { routed.contains { $0 & (UInt8(1) << UInt8(o)) != 0 } }
    /// §5.2 — the output has cells painted on the old MUTE tab. All sixteen of them is the output's mute, which its token shows.
    func painted(output o: Int) -> Bool { mutes[o].hasMute && !mutes[o].isFullyMuted }
}

/// §4.3 — a lane counts as muted when neither of its PLAY buttons is on, however that happened, or when its own PLAY tile in MIX has stopped it.
func outLaneIsMuted(_ l: EuclidLine) -> Bool { !l.enabledResolved || !(euclideousPartPlayIsOn(l, second: false) || euclideousPartPlayIsOn(l, second: true)) }

func outGridState(lines: [EuclidLine], masters: OutGridMasters, mutes: EuclideousOutputMutes, soloSilenced: (_ lane: Int, _ part: Int) -> Bool, ranks: (_ lane: Int, _ second: Bool) -> UInt8) -> OutGridState {
    var s = OutGridState()
    s.mutes = mutes
    for lane in 0..<4 where lane < lines.count {
        let l = lines[lane]
        s.drum[lane] = l.laneModeResolved == .drum
        s.laneMuted[lane] = outLaneIsMuted(l)
        for second in [false, true] {
            let p = lane * 2 + (second ? 1 : 0)
            s.routed[p] = second ? l.notesOutMaskResolved(lane: lane) : l.riffOutMaskResolved(lane: lane)
            s.plays[p] = l.enabledResolved && laneSounds(euclideousPartPlayIsOn(l, second: second), masters.on(l, second: second))
            s.soloSilenced[p] = soloSilenced(lane, second ? 1 : 0)
            s.ranks[p] = s.drum[lane] && !second ? 0 : ranks(lane, second)
        }
    }
    return s
}

/// §2.5 — the ranks a riff's walk can read, bit 0 = rank 1: every rank written in the `columns` it lands on, after INVERT and TRANSPOSE. One the pool folds from beyond rank 8 or 1 shows where the note feed names it, on the end rank.
func outRiffRanks(columns: Set<Int>, invert: Bool, transpose: Int, written: (_ column: Int) -> UInt8) -> UInt8 {
    var mask: UInt8 = 0
    for c in columns {
        let w = written(c)
        for r in 1...8 where w & (UInt8(1) << UInt8(r - 1)) != 0 { mask |= UInt8(1) << UInt8(max(1, min(8, (invert ? 9 - r : r) + transpose)) - 1) }
    }
    return mask
}

// MARK: - the taps

/// §4.3 — a tap on a lane's header. Returns the flags to remember. A lane that MIX's PLAY tile has stopped only starts when its parts are on; the kit's own switch, the lit notes and the masters are never touched.
func outHeaderTap(_ l: inout EuclidLine, remembered: LanePlayFlags?) -> LanePlayFlags? {
    let partsOn = euclideousPartPlayIsOn(l, second: false) || euclideousPartPlayIsOn(l, second: true)
    if partsOn, !l.enabledResolved { l.enabled = true; return remembered }
    let tap = partsOn ? laneMuteTap(LanePlayFlags(first: l.riffOn, second: l.notesOn), remembered: nil) : laneMuteTap(.bothOff, remembered: remembered)
    l.riffOn = tap.flags.first; l.notesOn = tap.flags.second
    if !partsOn, !l.enabledResolved { l.enabled = true }
    return tap.remembered
}

/// §4.2 — a tap on an output's tile: MIX's own toggle, except that a painted pattern the mute covers is remembered (the mute and the cells are one stored value) and the next tap puts it back.
func outTileTap(_ m: inout EuclideousOutputMute, remembered: UInt16?) -> UInt16? {
    let before = m
    m = m.toggledFull()
    if before.isFullyMuted { m.cells16 = remembered ?? m.cells16; return nil }
    return before.hasMute ? before.cells16 : nil
}

/// §5.3 — a tap on the strip: every cell sounds again. The cells' unit stays as it was stored.
func outClearCells(_ m: inout EuclideousOutputMute) { m.cells16 = 0xFFFF }

// MARK: - the notes

/// One note on one button. Times are seconds on the page's clock.
struct OutGridNote: Equatable {
    var on: Double, off: Double          // `off` is infinite while the note is held
    var onBeat: Double                   // the start its END record repeats
    var pitch: UInt8, velocity: UInt8
    var rank: UInt8                      // its slot, 1…8; 0 = none (the main drum has one recess, and a drum fill's kit note names no rank)
    var silenced: Bool                   // the output's mute held it back
    func light(at t: Double) -> Double { outLight(age: t - on, gate: off - on) }
}
/// §2.7, §2.8 — the last note a part sent out of an output: its name and its gate.
struct OutGridLabel: Equatable {
    var name: String, pitch: UInt8
    var on: Double, off: Double, onBeat: Double
    /// The gate so far, in ms: it grows while the note sounds and then stays.
    func gateMs(at t: Double) -> Double { max(0, min(t, off) - on) * 1000 }
}

/// What the records are read against: the display clock (`beat` was at `at`), the document, and how a note is named.
struct OutGridFeed {
    var beat = 0.0, at = 0.0, tempo = 120.0, beatsPerBar = 4.0
    var swing = 50.0, stepBeats = 0.25
    var drum = [Bool](repeating: false, count: 4)
    var mutes = EuclideousOutputMutes()
    var name: (_ lane: Int, _ pitch: UInt8) -> String = { _, _ in "" }
    var secondsPerBeat: Double { 60 / max(1, tempo) }
    /// A host beat as the engine's musical (un-swung) one, which the mute cells are counted in.
    func musical(_ beat: Double) -> Double { let a = min(75, max(50, swing)) / 50; return a == 1 ? beat : musicalOf(beat, stepBeats: max(0.03125, stepBeats), a: a) }
}

/// The grid's own notes, from the same records as every other live view. Kept in seconds, so a host loop doesn't wipe the labels (§3.7: they also outlast a stop).
struct OutGridModel: Equatable {
    static let perButton = 48
    private(set) var notes = [[OutGridNote]](repeating: [], count: 32)
    private(set) var labels = [OutGridLabel?](repeating: nil, count: 32)
    static func button(part: Int, output: Int) -> Int { part * 4 + output }

    /// `gap` = the seconds since the last drain. A note the display clock would put in the wrong pass (the host just looped and the clock hasn't caught up) starts now; one that waited while the page was away stays in the past.
    mutating func ingest(_ records: [NoteRollRecord], feed: OutGridFeed, now: Double, gap: Double) {
        let spb = feed.secondsPerBeat, away = gap > 0.5
        for r in records {
            let part = Int(r.part & 7), lane = part >> 1, second = part & 1 == 1
            if r.isEnd { end(r, part: part, secondsPerBeat: spb); continue }
            var on = feed.at + (r.onBeat - feed.beat) * spb
            if on > now + 0.25 || on < now - max(0.5, gap + 0.25) { on = away ? now - min(gap, 10) : now }
            let off = r.isHeld || !r.length.isFinite ? .infinity : on + Double(r.length) * spb
            let rank = feed.drum[lane] ? (second ? r.kitRank : 0) : r.rank
            for o in 0..<4 where (r.outs | r.mutedOuts) & (UInt8(1) << UInt8(o)) != 0 {
                let sent = r.outs & (UInt8(1) << UInt8(o)) != 0, k = Self.button(part: part, output: o)
                for i in notes[k].indices where notes[k][i].silenced && notes[k][i].off == .infinity && notes[k][i].onBeat != r.onBeat { notes[k][i].off = max(notes[k][i].on, on) }   // a held note nobody sent has no END: the part's next note ends it
                var n = OutGridNote(on: on, off: off, onBeat: r.onBeat, pitch: r.pitch, velocity: r.velocity, rank: rank, silenced: !sent)
                if sent, let c = cut(r, output: o, feed: feed) { n.off = min(n.off, on + max(0, c - r.onBeat) * spb) }
                notes[k].append(n)
                if notes[k].count > Self.perButton { notes[k].removeFirst(notes[k].count - Self.perButton) }
                guard sent else { continue }
                if let l = labels[k], abs(l.onBeat - r.onBeat) < 1e-6, abs(l.on - on) < 0.25, l.pitch > r.pitch { continue }   // a chord: its highest note
                labels[k] = OutGridLabel(name: feed.name(lane, r.pitch), pitch: r.pitch, on: on, off: n.off, onBeat: r.onBeat)
            }
        }
    }
    /// The host beat at which a painted cell cuts this note on output `o` — the engine's own search (`Router.emitOneOutput`), which the record's planned length doesn't know about.
    private func cut(_ r: NoteRollRecord, output o: Int, feed: OutGridFeed) -> Double? {
        let m = feed.mutes[o]
        guard m.hasMute else { return nil }
        let unit = euclideousMuteUnitBeats(m.muteUnit, beatsPerBar: feed.beatsPerBar), from = feed.musical(r.onBeat) + 1e-4
        return euclideousLaneMuteStart(fromBeat: from, toBeat: from + (r.length.isFinite ? Double(r.length) : 16 * unit), cells16: m.cells16, unitBeats: unit)
    }
    private mutating func end(_ r: NoteRollRecord, part: Int, secondsPerBeat spb: Double) {
        func names(_ pitch: UInt8, _ onBeat: Double) -> Bool { pitch == r.pitch && abs(onBeat - r.onBeat) < 1e-6 }
        for o in 0..<4 {
            let k = Self.button(part: part, output: o), named = r.outs == 0 || r.outs & (UInt8(1) << UInt8(o)) != 0
            if let i = notes[k].lastIndex(where: { names($0.pitch, $0.onBeat) && $0.off == .infinity && (named || $0.silenced) }) ?? (named ? notes[k].lastIndex(where: { names($0.pitch, $0.onBeat) && !$0.silenced }) : nil) {
                notes[k][i].off = notes[k][i].on + Double(r.length) * spb
            }
            if named, let l = labels[k], names(l.pitch, l.onBeat) { labels[k]!.off = l.on + Double(r.length) * spb }
        }
    }
    /// The transport stopped, or a part whose notes are only held back went off: nothing is left open.
    mutating func close(at t: Double, heldBackOnly: Bool = false, part: Int? = nil) {
        for k in notes.indices where part == nil || k / 4 == part {
            for i in notes[k].indices where notes[k][i].off == .infinity && (!heldBackOnly || notes[k][i].silenced) { notes[k][i].off = max(notes[k][i].on, t) }
            if !heldBackOnly, let l = labels[k], l.off == .infinity { labels[k]!.off = max(l.on, t) }
        }
    }
    mutating func prune(at t: Double) { for k in notes.indices where notes[k].contains(where: { $0.off + OutLight.fade < t }) { notes[k].removeAll { $0.off + OutLight.fade < t } } }

    /// §3.3 — the button's light: its brightest sent note.
    func light(part: Int, output: Int, at t: Double) -> Double { notes[Self.button(part: part, output: output)].reduce(0) { $1.silenced ? $0 : max($0, $1.light(at: t)) } }
    /// §3.5 — an output's token: the lane of the latest note leaving there that still shows, on the brightest light there. The latest note's own light would blink the token out each time a note starts over one still held.
    func token(output: Int, at t: Double) -> (light: Double, lane: Int) {
        var light = 0.0, lane = -1, latest = -Double.infinity
        for p in 0..<8 { for n in notes[Self.button(part: p, output: output)] where !n.silenced {
            let l = n.light(at: t)
            guard l > 0 else { continue }
            light = max(light, l)
            if n.on > latest { latest = n.on; lane = p >> 1 }
        } }
        return (light, lane)
    }
}

/// The page's live side of the OUT tab: the notes, and what the two mute taps remember. View state — never saved. Main thread.
final class OutGridLive {
    private(set) var model = OutGridModel()
    private var lanes = [LanePlayFlags?](repeating: nil, count: 4), cells = [UInt16?](repeating: nil, count: 4)
    private var lastPoll = -Double.infinity, wasPlaying = false

    /// On the page's existing 30 Hz poll, with the records it has already drained.
    func poll(_ records: [NoteRollRecord], feed: OutGridFeed, now: Double, playing: Bool, lines: [EuclidLine]) {
        let gap = now - lastPoll
        lastPoll = now
        if !records.isEmpty { model.ingest(records, feed: feed, now: now, gap: gap) }
        if wasPlaying, !playing { model.close(at: now) }
        wasPlaying = playing
        for lane in 0..<4 where lane < lines.count {
            for second in [false, true] where !(lines[lane].enabledResolved && euclideousPartPlayIsOn(lines[lane], second: second)) { model.close(at: now, heldBackOnly: true, part: lane * 2 + (second ? 1 : 0)) }
            // what a tap turned off is only worth putting back while nothing else has moved it
            if let f = lanes[lane], !outLaneIsMuted(lines[lane]), f != LanePlayFlags(first: lines[lane].riffOn, second: lines[lane].notesOn) { lanes[lane] = nil }
        }
        for o in 0..<4 { if let c = cells[o], !feed.mutes[o].isFullyMuted, c != feed.mutes[o].cells16 { cells[o] = nil } }
        model.prune(at: now)
    }
    func tapHeader(_ l: inout EuclidLine, lane: Int) { lanes[lane] = outHeaderTap(&l, remembered: lanes[lane]) }
    func tapTile(_ m: inout EuclideousOutputMute, output: Int) { cells[output] = outTileTap(&m, remembered: cells[output]) }
    /// A scene landed: what the taps remember belongs to the lanes that were there before.
    func forgetTaps() { lanes = Array(repeating: nil, count: 4); cells = Array(repeating: nil, count: 4) }
    /// Another document: nothing has been sent yet either.
    func clear() { model = OutGridModel(); forgetTaps() }
    /// The page's resync, four times a second. `changed`: it found the document different from what it shows. `documents`: how many whole ones the audio unit has been given. One more is another document (the host's preset menu, a
    /// session); otherwise a host parameter moved, and what was sent still stands (a tap's memory goes by itself, in `poll`).
    func resynced(documents n: Int, changed: Bool) { if changed, n != documents { clear() }; documents = n }
    private var documents = 0
}

// MARK: - §8: what VoiceOver says

enum OutGridAX {
    static func button(lane: Int, second: Bool, drum: Bool, output: Int) -> String { "Lane \(lane + 1) \(drum ? (second ? "kit" : "drum") : (second ? "stack" : "riff")) to output \(euclideousOutputLetter(output))" }
    static func tile(_ output: Int) -> String { "Output \(euclideousOutputLetter(output))" }
    static func header(_ lane: Int) -> String { "Lane \(lane + 1)" }
    static func on(_ on: Bool) -> String { on ? "on" : "off" }
    static func muted(_ muted: Bool) -> String { muted ? "muted" : "not muted" }
    /// §8.2 — the tile's second action, while its output has painted cells to clear.
    static let clear = "Clear painted mutes"
}

// MARK: - §2–§4: how a button looks

enum OutButtonKind: Equatable { case notRouted, routed, cannotSound }
func outButtonKind(_ s: OutGridState, part: Int, output: Int) -> OutButtonKind {
    guard s.routed[part] & (UInt8(1) << UInt8(output)) != 0 else { return .notRouted }
    return s.plays[part] && !s.mutes[output].isFullyMuted ? .routed : .cannotSound
}

/// The ferry's numbers: dark as written there, light from the app's tokens and the KIT grid's cells.
enum OutGridStyle {
    typealias T = FourfoldStyle.Tone
    static let keyRadius: CGFloat = 6, slotRadius: CGFloat = 1.5, drumRadius: CGFloat = 3.5, tileRadius: CGFloat = 8, press: CGFloat = 1.5
    // §2.3, §2.4, §4.6 — the key
    static let notRouted = FourfoldTone(dark: 0x212429, light: 0xD6D9DE), routed = FourfoldTone(dark: 0x1D1F24, light: 0xEBEDF0), cannotSound = FourfoldTone(dark: 0x2C2F36, light: 0xC9CCD3)
    static let routedLane = 0.27, notRoutedBorder = 0.22, mutedHeaderBorder = 0.50
    // §2.2, §2.5 — a highlight, a lip and a recess, white or black in dark and (light mode has no pure black) the value ink in light
    static let highlight = (dark: 0.14, light: 0.70), highlightNotRouted = (dark: 0.06, light: 0.40), lip = (dark: 0.32, light: 0.18), recess = (dark: 0.30, light: 0.12)
    // §2.7, §2.8 — the label and the gate line
    static let label = FourfoldTone(dark: 0xD3D6DC, light: 0x3F444D), labelLit = FourfoldTone(dark: 0xFFFFFF, light: 0x15171C), labelCannotSound = FourfoldTone(dark: 0x959BA6, light: 0x626873)
    static let line = T.sounding, lineAfter = 0.34, labelSize: CGFloat = 10
    // §3.2, §3.3 — the light
    static let slotWhite = 0.45, drumFill = 0.80, body = 0.42, glow = (dark: 0.40, light: 0.28), glowReach: CGFloat = 7
    // §4.6 — a note held back, and a muted lane's number
    static let heldBack = FourfoldTone(dark: 0x7A808A, light: 0x626873), heldBackAlpha = 0.50, mutedNumber = FourfoldTone(dark: 0x8A909A, light: 0x626873), headerSize: CGFloat = 14
    // §5.2 — a painted cell: it sounds, it is muted, it is the one playing now
    static let cellSounds = FourfoldTone(dark: 0xAAB0BA, light: 0x3F444D), cellMuted = T.staticMark, cellNow = T.sounding
    /// §3.2 — a lane's colour mixed `t` of the way to white.
    static func whitened(_ hex: UInt32, _ t: Double = slotWhite) -> UInt32 {
        func c(_ shift: UInt32) -> UInt32 { let v = Double((hex >> shift) & 0xFF); return UInt32((v + (255 - v) * t).rounded()) << shift }
        return c(16) | c(8) | c(0)
    }
}
struct OutButtonLook: Equatable {
    var fill: FourfoldTone, lane: Double          // the key, and how far it is mixed towards its lane
    var border: Double                            // the lane's share of a 1 pt inner border
    var label: FourfoldTone?                      // nil = nothing inside at rest: no slots, no label, no gate line
    var opacity: Double                           // MIX's solo dims a button once, whatever else is true of it
}
func outButtonLook(_ kind: OutButtonKind, soloSilenced: Bool) -> OutButtonLook {
    typealias S = OutGridStyle
    let dim = soloSilenced ? EuclideousLaneDimStyle.opacity : 1
    switch kind {
    case .notRouted: return OutButtonLook(fill: S.notRouted, lane: 0, border: S.notRoutedBorder, label: nil, opacity: dim)
    case .routed: return OutButtonLook(fill: S.routed, lane: S.routedLane, border: 0, label: S.label, opacity: dim)
    case .cannotSound: return OutButtonLook(fill: S.cannotSound, lane: 0, border: 0, label: S.labelCannotSound, opacity: dim)
    }
}
