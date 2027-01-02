//  OutGrid.swift — OUT GRID (Docs/ferry-out-grid.md, 2026-12-24): the lower-right panel's OUT tab. Outputs A–D down the side, lanes 1–4 across, two buttons a cell: riff | stack, or drum | kit.
//  What the grid shows of the document, what its three taps write, the notes behind its light and labels, and how each state looks — as plain values. The view (`UI/OutGridViews.swift`) only paints them. The frames, the light curve, the
//  gate line and the header's rule are the ferry's §7 functions at the end of `Derivations.swift`.
//
//  Parts are numbered as everywhere: 2 × lane + (the stack or kit ? 1 : 0). A button is a part at an output: part × 4 + output.

import Foundation
import CoreGraphics
import Combine

// MARK: - the document's side

/// What VoiceOver calls a half's PLAY, on its lane and on OUT.
func euclideousPartPlaySpoken(lane: Int, second: Bool, drum: Bool) -> String { "Play \(drum ? (second ? "kit" : "drum") : (second ? "stack" : "riff")), lane \(lane + 1)" }

/// Is a part's PLAY button on — the one rule the PLAY buttons show: the riff's and the drum's own flag, the stack's flag with a note lit, the kit's flag with its second drum on.
func euclideousPartPlayIsOn(_ l: EuclidLine, second: Bool) -> Bool {
    if l.laneModeResolved == .drum { return second ? l.swapOnResolved && l.notesOnResolved : l.riffOnResolved }
    return !euclideousMixLayerIsOff(l, notes: second)
}

/// The header's four PLAY masters.
struct OutGridMasters: Equatable {
    var riff = true, stack = true, drum = true, kit = true
    func on(_ l: EuclidLine, second: Bool) -> Bool { l.laneModeResolved == .drum ? (second ? kit : drum) : (second ? stack : riff) }
    mutating func turnOn(drum isDrum: Bool, second: Bool) { switch (isDrum, second) { case (true, true): kit = true; case (true, false): drum = true; case (false, true): stack = true; case (false, false): riff = true } }
}

/// Everything the grid shows that isn't light.
struct OutGridState: Equatable {
    var drum = [Bool](repeating: false, count: 4)                    // per lane (a session is all one mode)
    var routed = [UInt8](repeating: 0, count: 8)                     // per part: its outputs, bit 0 = A
    var plays = [Bool](repeating: true, count: 8)                    // per part: its PLAY, its master and its lane are on (since 2026-12-30: no mute of the half is on, `outHalfNotMuted`; a half with nothing to play counts as playing, and is lit)
    var soloSilenced = [Bool](repeating: false, count: 8)            // per part: MIX's solo keeps it quiet
    var laneMuted = [Bool](repeating: false, count: 4)
    var mutes = EuclideousOutputMutes()
    var ranks = [UInt8](repeating: 0, count: 8)                      // per part: the ranks in play, bit 0 = rank 1; 0 for the main drum, which has none
    // OUT GRID amendment 1: the latched solo of the outputs (bit 0 = A) and of the parts, and which of the two layouts shows it. `mutes` stay the STORED mutes (an output's own M, its painted cells, what a tap writes);
    // what sounds is `heard`.
    var outSolo: UInt8 = 0, soloedParts: UInt8 = 0
    var layout = OutGridFrames.Layout.headers
    /// EMITTER TOGGLES ON THE CONTROLLER (2027-01-02) §5.1: the outputs a Controller has put out (bit 0 = A). Each looks as under its own mute, but its M isn't lit: the mute is the session's, and this is not.
    var shut: UInt8 = 0
    /// …and of those, the ones no Controller has any more: a tap on the M lets one in (§5.3). It changes what a tap means and nothing that is drawn; it is here so that VoiceOver's copy of the keys is made again with it.
    var left: UInt8 = 0
    func isShut(_ o: Int) -> Bool { shut & (UInt8(1) << UInt8(o)) != 0 }
    /// Grey: its own mute, or a Controller.
    func isGrey(_ o: Int) -> Bool { mutes[o].isFullyMuted || isShut(o) }
    func used(output o: Int) -> Bool { routed.contains { $0 & (UInt8(1) << UInt8(o)) != 0 } }
    func painted(output o: Int) -> Bool { outIsPainted(mutes[o]) }
    /// §3.6 — the outputs heard: the stored mutes with every output a solo silences muted.
    var heard: EuclideousOutputMutes { outOutputsIn(outSolo == 0 ? mutes : outOutputsHeard(mutes, solo: outSolo), out: shut) }
    /// An output a solo silences, and its own mute doesn't. (Review of 2026-12-31: asked for every button of every frame; it is the same answer as `outOutputSoloSilenced`, which works out all four outputs twice,
    /// `OutKeysTests.testTheStatesOwnShortAnswersAreTheOneFunctions`.)
    func outSoloSilenced(_ o: Int) -> Bool { outSolo != 0 && outSolo & (UInt8(1) << UInt8(o)) == 0 && !isGrey(o) }
    /// Is an output not heard: its own mute, a Controller, or another output's solo. `heard[o].isFullyMuted`, without building the four.
    func notHeard(_ o: Int) -> Bool { isGrey(o) || outSolo != 0 && outSolo & (UInt8(1) << UInt8(o)) == 0 }
    /// §3.1–§3.4 — is a key lit: a half's PLAY while the half plays, an output's M while it is muted, an S while its half or output is soloed.
    func isLit(_ k: OutKey) -> Bool {
        switch k {
        case let .halfPlay(p): return shows[p] == .playing
        case let .halfSolo(p): return soloedParts & (UInt8(1) << UInt8(p)) != 0
        case let .outMute(o): return mutes[o].isFullyMuted
        case let .outSolo(o): return outSolo & (UInt8(1) << UInt8(o)) != 0
        }
    }
    var shows = [EuclideousHalfShow](repeating: .playing, count: 8)  // per part: what its PLAY key shows (ONE PLAY, `euclideousHalfShow`); the headers' layout has no such key
    /// ONE PLAY — is an S dim: its half has nothing to play, and it isn't lit.
    func dims(key k: OutKey) -> Bool { if case let .halfSolo(p) = k { return shows[p] == .empty && !isLit(k) }; return false }
    /// §2.9 — is a button drawn at 42 %. The headers' layout dims a part MIX's solo silences, whatever else is true of it, as built. The keys' layout: a routed button silenced by a solo, its half's or its output's; one that a mute
    /// has made grey isn't dimmed as well (the two never stack); one that isn't routed dims with its half.
    func dims(button k: Int, kind: OutButtonKind) -> Bool {
        guard layout == .keys else { return soloSilenced[k / 4] }
        switch kind { case .cannotSound: return false; case .routed: return soloSilenced[k / 4] || outSoloSilenced(k % 4); case .notRouted: return soloSilenced[k / 4] }
    }
}
/// Amendment 1 §6.2 (revised 2026-12-30) — a lane with both halves silenced by a latched solo of the halves: another half is soloed and neither of this lane's is.
func outLaneSoloSilenced(_ lane: Int, soloedParts: UInt8) -> Bool { soloedParts != 0 && soloedParts & (UInt8(3) << UInt8(2 * lane)) == 0 }
/// §5.2 — the output has cells painted on the old MUTE tab. All sixteen of them is the output's mute, which its token shows.
func outIsPainted(_ m: EuclideousOutputMute) -> Bool { m.hasMute && !m.isFullyMuted }
/// Is a lane's part sent to an output.
func outIsRouted(_ l: EuclidLine, part p: Int, output o: Int) -> Bool { (p % 2 == 1 ? l.notesOutMaskResolved(lane: p / 2) : l.riffOutMaskResolved(lane: p / 2)) & (UInt8(1) << UInt8(o)) != 0 }

/// Does a part play: its PLAY, its master and its lane are on.
func outPartPlays(_ l: EuclidLine, second: Bool, masters: OutGridMasters) -> Bool { l.enabledResolved && laneSounds(euclideousPartPlayIsOn(l, second: second), masters.on(l, second: second)) }
/// What darkens a half's buttons on OUT (Paul 2026-12-30), in both layouts: is a half free of every mute: its own M, its header's master and its lane's retired switch. Having nothing to play is no mute.
func outHalfNotMuted(_ l: EuclidLine, second: Bool, masters: OutGridMasters) -> Bool { l.enabledResolved && laneSounds(!outHalfIsMuted(l, second: second), masters.on(l, second: second)) }
/// §4.3 — a lane counts as muted when neither of its PLAY buttons is on, however that happened, or when its own PLAY tile in MIX has stopped it.
func outLaneIsMuted(_ l: EuclidLine) -> Bool { !l.enabledResolved || !(euclideousPartPlayIsOn(l, second: false) || euclideousPartPlayIsOn(l, second: true)) }

func outGridState(lines: [EuclidLine], masters: OutGridMasters, mutes: EuclideousOutputMutes, soloSilenced: (_ lane: Int, _ part: Int) -> Bool, ranks: (_ lane: Int, _ second: Bool) -> UInt8,
                  outSolo: UInt8 = 0, soloedParts: UInt8 = 0, layout: OutGridFrames.Layout = .headers, riffEmpty: Bool = false, shut: UInt8 = 0, left: UInt8 = 0) -> OutGridState {
    var s = OutGridState()
    s.shut = shut & 0x0F; s.left = left & s.shut; s.mutes = mutes; s.outSolo = outSolo & 0x0F; s.soloedParts = soloedParts; s.layout = layout
    for lane in 0..<4 where lane < lines.count {
        let l = lines[lane]
        s.drum[lane] = l.laneModeResolved == .drum
        s.laneMuted[lane] = outLaneIsMuted(l)
        for second in [false, true] {
            let p = lane * 2 + (second ? 1 : 0)
            s.routed[p] = second ? l.notesOutMaskResolved(lane: lane) : l.riffOutMaskResolved(lane: lane)
            // Paul 2026-12-30 ("an empty stack currently shows as darkened, but I want it lit, but with no visible ranks"; and, the same evening, "I also want these changes on the mini versions"): only a MUTE darkens a
            // half's buttons (§2.9): its own switch (OUT's M, its PLAY button), its header's master, its lane's retired switch. A half with nothing to play (an empty stack, a kit whose second drum is off) is lit like any
            // other, and shows no ranks. In both layouts (the headers' one is Compact's alone since 2026-12-31).
            s.plays[p] = outHalfNotMuted(l, second: second, masters: masters)
            s.soloSilenced[p] = soloSilenced(lane, second ? 1 : 0)
            s.ranks[p] = s.drum[lane] && !second || second && !euclideousLaneSecondPartHasSomething(l) ? 0 : ranks(lane, second)
            if layout == .keys { s.shows[p] = euclideousHalfShow(lines, lane: lane, second: second, masterOn: masters.on(l, second: second), riffEmpty: riffEmpty) }      // the headers' layout has no PLAY on a half: its state is what it was
            // …and there a lane's header is its mute: a lane that reads muted is dark throughout, its empty half too (review of 2026-12-31: with PLAY RIFF off the header said muted beside a lit empty stack)
            else if s.laneMuted[lane] { s.plays[p] = false }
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
/// When what the lane was playing can't play any more (its kit alone, and the session is MELODIC now; its stack alone, and no note is lit), both parts go on: a tap on a muted lane always starts it.
func outHeaderTap(_ l: inout EuclidLine, remembered: LanePlayFlags?) -> LanePlayFlags? {
    let partsOn = euclideousPartPlayIsOn(l, second: false) || euclideousPartPlayIsOn(l, second: true)
    if partsOn, !l.enabledResolved { l.enabled = true; return remembered }
    let tap = partsOn ? laneMuteTap(LanePlayFlags(first: l.riffOn, second: l.notesOn), remembered: nil) : laneMuteTap(.bothOff, remembered: remembered)
    l.riffOn = tap.flags.first; l.notesOn = tap.flags.second
    if !partsOn, !l.enabledResolved { l.enabled = true }
    if !partsOn, outLaneIsMuted(l) { l.riffOn = true; l.notesOn = true }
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

/// What the mute taps remember: per lane the PLAY flags, and per output the painted cells, that a tap turned off. View state, never saved. Every undo step carries it (`EuclideousUndoSnapshot.outTaps`), so a mute that Undo or Redo brings
/// back still knows what it covers. Two steps never differ by it, and `==` says so: compare the arrays.
struct OutGridTaps: Equatable {
    var lanes = [LanePlayFlags?](repeating: nil, count: 4), cells = [UInt16?](repeating: nil, count: 4)
    static func == (a: Self, b: Self) -> Bool { true }
}

// MARK: - a finger down

/// What a finger can be on.
enum OutGridTarget: Hashable { case button(part: Int, output: Int), tile(Int), cells(Int), header(Int) }

/// What the tap under a finger will leave behind. The grid shows it from the moment the finger lands (Paul 2026-12-24: a cell must answer at once) and the lift writes it.
enum OutGridWant: Equatable {
    case route(part: Int, output: Int, on: Bool), mute(output: Int, EuclideousOutputMute), lane(Int, muted: Bool, plays: [Bool])
    /// Amendment 1 §6.2 (revised 2026-12-30) — the headers' layout has no S: a tap on an output that a solo is silencing, or on a lane with both halves silenced by one, clears every solo instead of muting.
    case soloClear
}

extension OutGridWant {
    /// On, for a button; muted, for an output or a lane.
    var on: Bool {
        switch self { case let .route(_, _, on): return on; case let .mute(_, m): return m.isFullyMuted; case let .lane(_, muted, _): return muted; case .soloClear: return false }
    }
}
extension OutGridWant {
    /// What a sweep that began with this leaves of a button it passes: what it leaves of its first. (nil: not a button.)
    func carried(to t: OutGridTarget) -> OutGridWant? {
        guard case let .route(_, _, on) = self, case let .button(p, o) = t else { return nil }
        return .route(part: p, output: o, on: on)
    }
}
extension OutGridState {
    /// The grid as those taps will leave it. They are values, not toggles: once the document has them, showing them again changes nothing, so nothing flickers as a finger lifts.
    func showing<S: Sequence>(_ wants: S) -> OutGridState where S.Element == OutGridWant {
        var s = self
        for w in wants {
            switch w {
            case let .route(p, o, on): if on { s.routed[p] |= UInt8(1) << UInt8(o) } else { s.routed[p] &= ~(UInt8(1) << UInt8(o)) }
            case let .mute(o, m): s.mutes[o] = m
            case let .lane(l, muted, plays): s.laneMuted[l] = muted; s.plays[2 * l] = plays[0]; s.plays[2 * l + 1] = plays[1]
            case .soloClear: s.outSolo = 0; s.soloedParts = 0; s.soloSilenced = [Bool](repeating: false, count: 8)
            }
        }
        return s
    }
}

/// Switching a button off darkens it there and then, though the note it was playing rings on to its own end (Paul 2026-12-22 of the STACK grid's cells: "disappear as soon as it's pressed"). It leaves out what was struck before the
/// button went off and, for `grace` after it, what the engine strikes before the edit reaches it. An ALT note struck later still shows (§3.6).
struct OutGridOffWatch: Equatable {
    static let grace = EuclideousStackOffWatch.grace
    private var on = [Bool](repeating: false, count: 32), offAt = [Double](repeating: -.infinity, count: 32)
    /// `shown`: how the buttons look now; `stored`: how the document has them. While the two differ a finger is still down, and the button counts as just switched off.
    mutating func follow(_ shown: [OutButtonKind], stored: [OutButtonKind], at t: Double) {
        for k in 0..<32 {
            if shown[k] == .routed { on[k] = true; offAt[k] = -.infinity }
            else if on[k] || (shown[k] != stored[k] && offAt[k] != -.infinity) { on[k] = false; offAt[k] = t }
        }
    }
    func hides(_ n: OutGridNote, button k: Int) -> Bool { !n.silenced && n.on <= offAt[k] + Self.grace }
}

// MARK: - the notes

/// One note on one button. Times are seconds on the page's clock.
struct OutGridNote: Equatable {
    var on: Double, off: Double          // `off` is infinite while the note is held
    var seen: Double                     // when the page heard of it: up to a poll after it began
    var onBeat: Double                   // the start its END record repeats
    var pitch: UInt8, velocity: UInt8
    var rank: UInt8                      // its slot, 1…8; 0 = none: the main drum, or a FILL's drum from outside the kit (picked by hand, or LAND's)
    var silenced: Bool                   // the output's mute held it back
    /// Its bar's light. It starts with the first frame that can show it, however short the note, and ends with the note.
    func light(at t: Double) -> Double { let from = max(on, seen); return t < on ? 0 : outLight(age: max(0, t - from), gate: off - from) }      // (a frame can be dated just before the poll that it shows)
    /// …and what it gives its output's token.
    func glow(at t: Double) -> Double { outGlow(age: t - on, gate: off - on) }
    var gone: Double { max(off, seen) + max(OutLight.fade, OutLight.glowFade) }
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
    var beat = 0.0, at = 0.0, tempo = 120.0
    var drum = [Bool](repeating: false, count: 4)
    var mutes = EuclideousOutputMutes()
    var masters = OutGridMasters()
    var name: (_ lane: Int, _ pitch: UInt8) -> String = { _, _ in "" }
    var kitRank: (_ lane: Int, _ pitch: UInt8) -> UInt8 = { _, _ in 0 }
    var secondsPerBeat: Double { 60 / max(1, tempo) }
}

/// The rank of a drum FILL's kit note, which its record doesn't name: the lowest that holds the drum (a fill's four drums are the kit's, unless they were picked by hand; LAND's is its own). 0 = it isn't in the kit.
func outKitRank(_ kit: [UInt8], pitch: UInt8) -> UInt8 { kit.prefix(8).firstIndex(of: pitch).map { UInt8($0 + 1) } ?? 0 }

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
            // §2.9; a FILL playing a CHORD names ranks above the pool's eight, which show on the top one, and a drum FILL's note names none
            let rank = !feed.drum[lane] ? min(8, r.rank) : !second ? 0 : r.kitRank > 0 ? r.kitRank : feed.kitRank(lane, r.pitch)
            for o in 0..<4 where (r.outs | r.mutedOuts) & (UInt8(1) << UInt8(o)) != 0 {
                let sent = r.outs & (UInt8(1) << UInt8(o)) != 0, k = Self.button(part: part, output: o)
                for i in notes[k].indices where notes[k][i].silenced && notes[k][i].off == .infinity && notes[k][i].onBeat != r.onBeat { notes[k][i].off = max(notes[k][i].on, on) }   // a held note nobody sent has no END: the part's next note ends it
                notes[k].append(OutGridNote(on: on, off: off, seen: away ? on : now, onBeat: r.onBeat, pitch: r.pitch, velocity: r.velocity, rank: rank, silenced: !sent))
                if notes[k].count > Self.perButton { notes[k].removeFirst(notes[k].count - Self.perButton) }
                guard sent else { continue }
                if let l = labels[k], abs(l.onBeat - r.onBeat) < 1e-6, abs(l.on - on) < 0.25, l.pitch > r.pitch { continue }   // a chord: its highest note
                labels[k] = OutGridLabel(name: feed.name(lane, r.pitch), pitch: r.pitch, on: on, off: off, onBeat: r.onBeat)
            }
        }
    }
    /// A note has ended before its record's plan, at the output the END names: something cut it, its pitch came back, or a painted cell began. Always the engine's word: nothing here works out where a cell cuts a note (review 2026-12-24).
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
    mutating func prune(at t: Double) { for k in notes.indices where notes[k].contains(where: { $0.gone < t }) { notes[k].removeAll { $0.gone < t } } }

    /// §3.5 — an output's token: the lane of the latest note leaving there that still shows, on the brightest light there. The latest note's own light would blink the token out each time a note starts over one still held.
    func token(output: Int, at t: Double) -> (light: Double, lane: Int) {
        var light = 0.0, lane = -1, latest = -Double.infinity
        for p in 0..<8 { for n in notes[Self.button(part: p, output: output)] where !n.silenced {
            let l = n.glow(at: t)
            guard l > 0 else { continue }
            light = max(light, l)
            if n.on > latest { latest = n.on; lane = p >> 1 }
        } }
        return (light, lane)
    }
}

/// What the labels say. They change with the notes, but not with every one, so the layer that draws them is redrawn when this does.
struct OutGridName: Equatable { var text: String, pitch: UInt8 }
/// What ONE view of the grid shows by itself: the names, and the buttons it has just seen go off (a finger that is down darkens its button in its own view, and in no other). Each view of a page has its own (FOURFOLD CONTROLLER,
/// 2026-12-26): one that is away is told nothing, and so is not drawn, unseen, by what moves for another.
final class OutGridNames: ObservableObject {
    @Published fileprivate(set) var names = [OutGridName?](repeating: nil, count: 32)
    var offWatch = OutGridOffWatch()
    /// The state of the labels it was told of last (`OutGridLive.moved`), and the document they were of.
    fileprivate var heard = -1, document: Int?
}

/// The page's live side of the OUT tab: the notes, and what the two mute taps remember. View state — never saved. Main thread.
final class OutGridLive {
    private(set) var model = OutGridModel()
    /// Its own view's, for one that is given no other (the tests).
    let names = OutGridNames()
    var offWatch: OutGridOffWatch { get { names.offWatch } set { names.offWatch = newValue } }
    /// What the two mute taps remember. The page puts it in every undo step and takes it back from the one it restores.
    var taps = OutGridTaps()
    private var lastPoll = -Double.infinity, wasPlaying = false
    /// The document the page shows (nil: a page made anew, which reads what the ring still holds), and whether the ring may still hold notes of the one before it.
    private var document: Int?, leftOver = false
    /// Counts every time the labels may have changed: a view that has heard of this one has nothing new to hear.
    private var moved = 0

    /// On the page's existing 30 Hz poll, with the records it has already drained. `shown`: its own names are told. The page tells each of its views that is on screen instead (`tell`): to one that is away no name is told (its view would
    /// draw it, unseen).
    func poll(_ records: [NoteRollRecord], feed: OutGridFeed, now: Double, playing: Bool, lines: [EuclidLine], shown: Bool = true) {
        let gap = now - lastPoll
        lastPoll = now
        if records.count > NoteRollRing.capacity / 2 { model.close(at: now) }      // a long time away: the ring has written over the oldest, and with them the ends of notes still open here
        if !records.isEmpty, !leftOver { model.ingest(records, feed: feed, now: now, gap: gap) }
        if !records.isEmpty { moved &+= 1 }
        if shown { tell(names) }
        leftOver = false
        if wasPlaying, !playing { model.close(at: now) }
        wasPlaying = playing
        for lane in 0..<4 where lane < lines.count {
            for second in [false, true] where lines[lane].pulses == 0 || !outPartPlays(lines[lane], second: second, masters: feed.masters) { model.close(at: now, heldBackOnly: true, part: lane * 2 + (second ? 1 : 0)) }
            // what a tap turned off is only worth putting back while nothing else has moved it
            if let f = taps.lanes[lane], !outLaneIsMuted(lines[lane]), f != LanePlayFlags(first: lines[lane].riffOn, second: lines[lane].notesOn) { taps.lanes[lane] = nil }
        }
        for o in 0..<4 { if let c = taps.cells[o], !feed.mutes[o].isFullyMuted, c != feed.mutes[o].cells16 { taps.cells[o] = nil } }
        model.prune(at: now)
    }
    /// One view's names, as the labels are now; and with another document, nothing it had seen go off counts any more. Nothing is worked out for a view that has heard of this state already.
    func tell(_ view: OutGridNames) {
        if view.document != document { if view.document != nil { view.offWatch = OutGridOffWatch() }; view.document = document }
        guard view.heard != moved else { return }
        view.heard = moved
        let now = model.labels.map { $0.map { OutGridName(text: $0.name, pitch: $0.pitch) } }
        if now != view.names { view.names = now }
    }
    /// What a tap on `t` will do: the tap's own function, on a copy. nil: nothing (a strip whose painted cells have gone).
    func want(_ t: OutGridTarget, lines: [EuclidLine], mutes: EuclideousOutputMutes, masters: OutGridMasters, outSolo: UInt8 = 0, soloedParts: UInt8 = 0) -> OutGridWant? {
        switch t {
        case let .button(p, o):
            let lane = p / 2, second = p % 2 == 1
            guard lane < lines.count else { return nil }
            var l = lines[lane]; euclideousPartOutToggle(&l, lane: lane, notes: second, output: o)
            return .route(part: p, output: o, on: outIsRouted(l, part: p, output: o))
        case let .tile(o):
            if outSolo & 0x0F != 0, outOutputSoloSilenced(o, mutes: mutes, solo: outSolo) { return .soloClear }      // amendment 1 §6.2
            var m = mutes[o]; _ = outTileTap(&m, remembered: taps.cells[o]); return .mute(output: o, m)
        case let .cells(o): guard outIsPainted(mutes[o]) else { return nil }; var m = mutes[o]; outClearCells(&m); return .mute(output: o, m)
        case let .header(lane):
            guard lane < lines.count else { return nil }
            if outLaneSoloSilenced(lane, soloedParts: soloedParts) { return .soloClear }                              // amendment 1 §6.2 as revised
            var l = lines[lane]; _ = outHeaderTap(&l, remembered: taps.lanes[lane])
            let muted = outLaneIsMuted(l)
            return .lane(lane, muted: muted, plays: muted ? [false, false] : [outHalfNotMuted(l, second: false, masters: masters), outHalfNotMuted(l, second: true, masters: masters)])
        }
    }
    // The taps, on the document as it is when the finger lifts. `shown`: what the grid has shown since it landed (nil: VoiceOver, where nothing is shown first). The lift leaves the button on or off, the output or the lane muted or not, as
    // it was shown; where a scene, an undo or the host has brought that about under the finger there is nothing left to write, and a plain toggle would turn it back.
    // The mute taps keep what they put back: the undo step the page records for this very tap still needs it.
    func tapButton(_ l: inout EuclidLine, part: Int, output: Int, shown: OutGridWant? = nil) {
        var to = l; euclideousPartOutToggle(&to, lane: part / 2, notes: part % 2 == 1, output: output)
        if shown.map({ $0.on == outIsRouted(to, part: part, output: output) }) ?? true { l = to }
    }
    /// A sweep's lift: every button it passed on or off as it was shown, by the one tap's own write. One edit of the lanes, so one undo step.
    func sweep(_ lines: inout [EuclidLine], _ wants: [OutGridWant]) {
        for w in wants { if case let .route(p, o, _) = w, p / 2 < lines.count { tapButton(&lines[p / 2], part: p, output: o, shown: w) } }
    }
    func tapHeader(_ l: inout EuclidLine, lane: Int, shown: OutGridWant? = nil) {
        var to = l; let was = outHeaderTap(&to, remembered: taps.lanes[lane])
        guard shown.map({ $0.on == outLaneIsMuted(to) }) ?? true else { return }
        l = to; if outLaneIsMuted(to) { taps.lanes[lane] = was }
    }
    func tapTile(_ m: inout EuclideousOutputMute, output: Int, shown: OutGridWant? = nil) {
        var to = m; let was = outTileTap(&to, remembered: taps.cells[output])
        guard shown.map({ $0.on == to.isFullyMuted }) ?? true else { return }
        m = to; if to.isFullyMuted { taps.cells[output] = was }
    }
    func tapCells(_ m: inout EuclideousOutputMute) { if outIsPainted(m) { outClearCells(&m) } }
    /// A scene landed: what the taps remember belongs to the lanes that were there before.
    func forgetTaps() { taps = OutGridTaps() }
    /// The page has taken up the audio unit's document: four times a second, and whenever it comes back on screen. `n`: how many whole ones the audio unit has been given. A new number is another document (a preset, or a session from
    /// the host, with the page open or away): nothing in it has been sent yet, and no tap has muted anything in it. A host parameter doesn't move it, so what was sent still stands.
    /// True for another document: every press on the keys ends with it (amendment 1 §4.5).
    @discardableResult func tookUp(document n: Int) -> Bool {
        let another = document != nil && document != n
        if another { model = OutGridModel(); offWatch = OutGridOffWatch(); forgetTaps(); leftOver = true; moved &+= 1 }
        document = n
        if another { tell(names) }
        return another
    }
}

// MARK: - the fingers

/// §4.1–§4.4 — the fingers on the grid: one tap, on release inside, however long it was held. Every finger is its own, and a target takes one at a time. A finger that slides off, or that the system takes, puts back what was there, and so does
/// one whose lift is never reported: the host hid the page under it (`letGo`), or it is no longer on the glass when the next one lands. Plain values, so that `OutGridTests` can try them; the view hands them its touches.
///
/// THE SWEEP (Paul 2027-01-02: "I want dragging to be supported, but only horizontally or vertically along the same row or column. If it's being turned on, then the subsequent cells will be enabled, or vice versa"): a finger that goes from
/// its button onto another of the same row or column takes every button between along, each to what the first one was going to be. The way it has gone since it landed chooses row or column (`line`), and the sweep stays on that line wherever the
/// finger goes.
/// What it has passed stays taken if it turns back. The lift writes them all at once; a finger the system takes writes none. A button it passes while another finger has it is left to that one for good. Tiles, headers and letters are not swept.
struct OutGridFingers<ID: Hashable> {
    enum Says: Equatable {
        case press(OutGridTarget, Bool), tap(OutGridTarget)
        /// The finger that holds `from` has taken `to` along.
        case take(OutGridTarget, from: OutGridTarget)
        /// Lifted: all it held, the first button first.
        case swept([OutGridTarget])
    }
    typealias Pad = (target: OutGridTarget, frame: CGRect)
    private struct Finger {
        let target: OutGridTarget, frame: CGRect, landed: CGPoint, row: [Pad], column: [Pad]      // `row`, `column`: the other buttons there
        var inside = true, along: Axis?, taken: [OutGridTarget] = [], left: [OutGridTarget] = []      // `left`: passed while another finger had them
        var all: [OutGridTarget] { [target] + taken }
        var letsGo: [Says] { all.map { .press($0, false) } }
    }
    enum Axis { case row, column }
    private var down: [ID: Finger] = [:]
    var isEmpty: Bool { down.isEmpty }

    /// `touching`: every finger on the glass now, this one too (nil: not known).
    mutating func began(_ id: ID, at p: CGPoint, on targets: [Pad], touching: Set<ID>?) -> [Says] {
        var says: [Says] = []
        for (k, f) in down where k == id || !(touching?.contains(k) ?? true) { down[k] = nil; says += f.letsGo }
        guard let hit = Self.hit(p, targets), claim(hit.target, for: id) else { return says }
        var row: [Pad] = [], column: [Pad] = []
        if case let .button(part, output) = hit.target {
            for t in targets { if case let .button(p, o) = t.target { if o == output, p != part { row.append(t) } else if p == part, o != output { column.append(t) } } }
        }
        down[id] = Finger(target: hit.target, frame: hit.frame, landed: p, row: row, column: column)
        return says + [.press(hit.target, true)]
    }
    mutating func moved(_ id: ID, to p: CGPoint) -> [Says] {
        let says = sweep(id, to: p)
        guard let f = down[id], f.along == nil else { return says }
        let inside = Self.isInside(p, f.frame)
        guard inside != f.inside else { return says }
        down[id]?.inside = inside
        return says + [.press(f.target, inside)]
    }
    /// `taps`: false when the system took the finger, or the page has gone.
    mutating func lifted(_ id: ID, at p: CGPoint, taps: Bool) -> [Says] {
        let says = taps ? sweep(id, to: p) : []
        guard let f = down.removeValue(forKey: id) else { return says }
        let writes: [Says] = !taps ? [] : f.along != nil ? [.swept(f.all)] : Self.isInside(p, f.frame) ? [.tap(f.target)] : []
        return says + writes + f.letsGo
    }
    mutating func letGo() { down = [:] }
    /// What a finger that lands at `p` has. The narrow gaps between the buttons belong to them, as they do to the keys (amendment 1 §1.8): a drag that began in one would do nothing for all its length.
    static func hit(_ p: CGPoint, _ targets: [Pad]) -> Pad? {
        targets.first { $0.frame.contains(p) } ?? targets.first { t in if case .button = t.target { return t.frame.insetBy(dx: -halfGap, dy: -halfGap).contains(p) }; return false }
    }
    private static var halfGap: CGFloat { 2 }
    /// Row or column: the way a finger has gone from where it landed, up to a third of a right angle off it. nil: between the two, so not yet known. (Until the review of 2027-01-02 it was where the first touch outside the button was reported:
    /// of a fast or slanting finger that is past the button's corner as often as not, and the drag did nothing or went along the other line.)
    static func line(from a: CGPoint, to p: CGPoint) -> Axis? {
        let x = abs(p.x - a.x), y = abs(p.y - a.y), lean: CGFloat = 0.577      // tan 30°
        return y <= x * lean ? .row : x <= y * lean ? .column : nil
    }
    /// A finger that rolls a little as it lifts is still inside.
    static func isInside(_ p: CGPoint, _ frame: CGRect) -> Bool { frame.insetBy(dx: -10, dy: -10).contains(p) }

    /// May this finger have a button: not while another holds it. One that slid off and is still on the glass gives it up.
    private mutating func claim(_ t: OutGridTarget, for id: ID) -> Bool {
        for (k, f) in down where k != id && f.all.contains(t) {
            if f.inside || f.along != nil { return false }
            down[k] = nil
        }
        return true
    }
    /// The buttons the finger has reached along its line, nearest first. It begins where a tap ends (`isInside`), once its line is known.
    private mutating func sweep(_ id: ID, to p: CGPoint) -> [Says] {
        guard let f = down[id] else { return [] }
        let along: Axis
        if let a = f.along { along = a } else {
            guard !Self.isInside(p, f.frame), let a = Self.line(from: f.landed, to: p) else { return [] }
            along = a
        }
        let row = along == .row, at = row ? p.x : p.y
        func span(_ r: CGRect) -> (lo: CGFloat, hi: CGFloat) { row ? (r.minX, r.maxX) : (r.minY, r.maxY) }
        let own = span(f.frame)
        let reached = (row ? f.row : f.column).filter { let s = span($0.frame); return s.lo >= own.hi ? at >= s.lo : at <= s.hi }
            .sorted { abs(span($0.frame).lo - own.lo) < abs(span($1.frame).lo - own.lo) }
        var took: [OutGridTarget] = []
        for t in reached where !f.taken.contains(t.target) && !f.left.contains(t.target) { if claim(t.target, for: id) { took.append(t.target) } else { down[id]?.left.append(t.target) } }
        guard !took.isEmpty else { return [] }      // (a sweep begins with a button it can have)
        var says: [Says] = []
        if f.along == nil {
            down[id]?.along = along
            if !f.inside { down[id]?.inside = true; says.append(.press(f.target, true)) }      // it had slid off, and its line has it back
        }
        down[id]?.taken += took
        return says + took.map { .take($0, from: f.target) }
    }
}

// MARK: - §8: what VoiceOver says

enum OutGridAX {
    static func button(lane: Int, second: Bool, drum: Bool, output: Int) -> String { "Lane \(lane + 1) \(drum ? (second ? "kit" : "drum") : (second ? "stack" : "riff")) to output \(euclideousOutputLetter(output))" }
    static func tile(_ output: Int) -> String { "Output \(euclideousOutputLetter(output))" }
    static func header(_ lane: Int) -> String { "Lane \(lane + 1)" }
    static func on(_ on: Bool) -> String { on ? "on" : "off" }
    /// A key's value: a half's PLAY says what its lane's button says.
    static func value(_ k: OutKey, _ s: OutGridState) -> String { if case let .halfPlay(p) = k { return s.shows[p].spoken }; return on(s.isLit(k)) }
    static func muted(_ muted: Bool) -> String { muted ? "muted" : "not muted" }
    /// EMITTER TOGGLES §5.1: the letter of an output a Controller has put out. (Its M says "off": the mute is the session's.)
    static let shut = "out, by the Controller"
    /// §8.2 — the tile's second action, while its output has painted cells to clear.
    static let clear = "Clear painted mutes"
    // amendment 1 §7
    static func half(_ part: Int, drum: Bool) -> String { "lane \(part / 2 + 1) \(drum ? (part % 2 == 1 ? "kit" : "drum") : (part % 2 == 1 ? "stack" : "riff"))" }
    /// §7.1 — "Play kit, lane 2" (ONE PLAY: the lane's own button's words), "Solo lane 2 kit", "Mute output A", "Solo output A".
    static func key(_ k: OutKey, drum: (_ lane: Int) -> Bool) -> String {
        switch k {
        case let .halfPlay(p): return euclideousPartPlaySpoken(lane: p / 2, second: p % 2 == 1, drum: drum(p / 2))
        case let .halfSolo(p): return "Solo " + half(p, drum: drum(p / 2))
        case let .outMute(o): return "Mute output \(euclideousOutputLetter(o))"
        case let .outSolo(o): return "Solo output \(euclideousOutputLetter(o))"
        }
    }
    /// §7.3 — the letter: static text, or with painted mutes a button that clears them.
    static func letter(_ output: Int, painted: Bool) -> String { painted ? "Output \(euclideousOutputLetter(output)), clear painted mutes" : "Output \(euclideousOutputLetter(output))" }
}

// MARK: - §2–§4: how a button looks

enum OutButtonKind: Equatable { case notRouted, routed, cannotSound }
func outButtonKind(_ s: OutGridState, part: Int, output: Int) -> OutButtonKind {
    guard s.routed[part] & (UInt8(1) << UInt8(output)) != 0 else { return .notRouted }
    // amendment 1 §2.9: in the keys' layout a mute makes a button grey (its output's own M) and a solo dims it (`dims`); in the headers' layout, which has no other look for it, an output a solo silences looks muted (§6.1)
    return s.plays[part] && !(s.layout == .keys ? s.isGrey(output) : s.notHeard(output)) ? .routed : .cannotSound
}

/// §4.6 — is a note's bar drawn on its button. One the output held back shows where the part is routed. It never left, so nothing says when it ends: a NEXT part's stays open until the part strikes again, and no longer shows once the part has
/// nothing left to play (its riff emptied).
func outNoteShows(_ n: OutGridNote, button k: Int, kind: OutButtonKind, state s: OutGridState) -> Bool {
    !n.silenced || kind != .notRouted && (n.off != .infinity || !(1...8).contains(n.rank) || s.ranks[k / 4] != 0)
}
func outButtonKinds(_ s: OutGridState) -> [OutButtonKind] { (0..<32).map { outButtonKind(s, part: $0 / 4, output: $0 % 4) } }

/// The ferry's numbers: dark as written there, light from the app's tokens and the KIT grid's cells. Since 2026-12-24 (Paul: "the colour and brightness of the cell static and only have the bars flash") §3.3's light on the whole
/// button and its glow are gone, and §2.7's label keeps its resting colour.
enum OutGridStyle {
    typealias T = FourfoldStyle.Tone
    static let keyRadius: CGFloat = 6, slotRadius: CGFloat = 1.5, drumRadius: CGFloat = 3.5, tileRadius: CGFloat = 8, press: CGFloat = 1.5
    // §2.3, §2.4, §4.6 — the key
    static let notRouted = FourfoldTone(dark: 0x212429, light: 0xD6D9DE), routed = FourfoldTone(dark: 0x1D1F24, light: 0xEBEDF0), cannotSound = FourfoldTone(dark: 0x2C2F36, light: 0xC9CCD3)
    static let routedLane = 0.27, notRoutedBorder = 0.22, mutedHeaderBorder = 0.50
    // §2.2, §2.5 — a highlight, a lip and a recess, white or black in dark and (light mode has no pure black) the value ink in light
    static let highlight = (dark: 0.14, light: 0.70), highlightNotRouted = (dark: 0.06, light: 0.40), lip = (dark: 0.32, light: 0.18), recess = (dark: 0.30, light: 0.12)
    // §2.7, §2.8 — the label and the gate line
    static let label = FourfoldTone(dark: 0xD3D6DC, light: 0x3F444D), labelCannotSound = FourfoldTone(dark: 0x959BA6, light: 0x626873)
    static let line = 0.34, labelSize: CGFloat = 10
    // §3.2 — a sounding bar
    static let slotWhite = 0.45, drumFill = 0.80
    // §4.6 — a note held back, and a muted lane's number
    static let heldBack = FourfoldTone(dark: 0x7A808A, light: 0x626873), heldBackAlpha = 0.50, mutedNumber = FourfoldTone(dark: 0x8A909A, light: 0x626873), headerSize: CGFloat = 14
    // §5.2 — a painted cell: it sounds, it is muted, it is the one playing now
    static let cellSounds = FourfoldTone(dark: 0xAAB0BA, light: 0x3F444D), cellMuted = T.staticMark, cellNow = T.sounding
    // OUT GRID amendment 1 §2 (dark as written there) and §8 (light, from LIGHT MODE §1's tokens)
    // §2.1, §2.2 — a key: its fill (light: control); a lane key's letter is its lane mixed 15 % with white (light: the lane's ink) and its M has a band of the lane (light: its ink); an output key's letter (light: label)
    static let mKey = FourfoldTone(dark: 0x25282F, light: T.control.light)
    static let laneKeySize: CGFloat = 12.5, outKeySize: CGFloat = 11, band: CGFloat = 3, outKeyHighlight = 0.10, blockRadius: CGFloat = 6, innerRadius: CGFloat = 2
    // **M is red and S is yellow, on every key** (Paul 2026-12-30, of the first pictures: "Style M in red and S in yellow to follow the standard used on other instruments"). This replaces §2.1's lane-coloured letters, §2.2's grey
    // ones and §2.3's light grey lit M: at rest the letter has the colour, lit the key has it and the letter is dark. A lane's colour stays in the band along the top of its M keys. The red is the tape dot's (the app's one red that
    // isn't a lane's), the yellow MIX's latched S; in light the red is darkened to read on a white key and the yellow is its lightness mirror, as MIX's S is built there.
    static let mute = FourfoldTone(dark: FourfoldStyle.tapeDot, light: 0xC9283F), solo = FourfoldTone(dark: EuclideousMixV2SoloMetrics.latchedHex, light: fourfoldLightHex(EuclideousMixV2SoloMetrics.latchedHex))
    static let litInk = T.selectedInk
    // ONE PLAY (Paul 2027-01-01) — a half's PLAY: the lane's share of its ground while it is on (the strip's button's), the triangle, and its outline while it is off (the button's)
    static let playFill = LaneStripTidy.buttonFillShare, playTriangle = CGSize(width: 10, height: 11), playStroke: CGFloat = 1.2, playOff = FourfoldTone(dark: EuclideousPartPlayLook.playInkHex, light: T.label.light)
    // §2.5 — the letters A to D: at rest (light: label), while a note leaves (light: the sounding ink, no glow), with nothing routed there or muted (light: disabled)
    static let letter = FourfoldTone(dark: 0xAAB0BA, light: T.label.light), letterLit = FourfoldTone(dark: 0xFFFFFF, light: T.sounding.light), letterOff = FourfoldTone(dark: 0x6A717C, light: T.disabled.light)
    static let letterSize: CGFloat = 16, letterGlow = 0.42, letterGlowRadius: CGFloat = 7
    // §2.6, §2.7 — the corner's OUT and arrow (light: label), and the OUT column's ground (light: halfway between card and ground)
    static let corner = FourfoldTone(dark: 0xDFE3EA, light: T.label.light), cornerSize: CGFloat = 13, arrow = CGSize(width: 10, height: 7), arrowStroke: CGFloat = 1.75, cornerGap: CGFloat = 4
    static let ground = FourfoldTone(dark: 0x1E2026, light: midway(T.card.light, T.ground.light))
    static func midway(_ a: UInt32, _ b: UInt32) -> UInt32 {
        func c(_ shift: UInt32) -> UInt32 { UInt32(((Double((a >> shift) & 0xFF) + Double((b >> shift) & 0xFF)) / 2).rounded()) << shift }
        return c(16) | c(8) | c(0)
    }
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
