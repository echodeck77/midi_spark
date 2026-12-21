//  FourfoldSeq.swift
//  SEQ ferry 1 (2026-12-18, Docs/ferry-seq-engine.md) §2, §3 — the scene sequence: sixteen boxes, and the walk through them. Foundation only, pure. DEV BUILDS ONLY (`fourfoldScenesEnabled`).
//
//  A box names a scene SLOT (not a copy, §2.3), a length in host bars, and where to go next. The walk has an origin (a box and the host bar it starts on); the box playing at any host bar is a
//  function of the boxes, the filled slots and that origin — never stepped bar by bar (§3.5).

import Foundation

let fourfoldSeqBoxCount = 16
let fourfoldSeqBarValues = [1, 2, 4, 8, 16]
/// SEQ v2 (Docs/ferry-seq-v2-consolidated.md) §1.1: a row's bars is any whole number 1…64.
let fourfoldSeqBarsMax = 64
/// SEQ v2 §1.4 — when a waiting jump from a pad or from skip lands: the next bar line, or the bar line where the playing row ends. Saved; not an undo step.
enum FourfoldSeqJumpWhen: String, Codable, Equatable {
    case bar, end
    /// Review 2026-12-20: an unknown stored value reads BAR (the default) — it must never fail the whole document's decode.
    init(from decoder: Decoder) throws { self = FourfoldSeqJumpWhen(rawValue: (try? decoder.singleValueContainer().decode(String.self)) ?? "") ?? .bar }
}
/// §4.6 — THE switch: at a box start with RESTART on, both chord grids count from the box's first bar line (Paul 2026-12-18: "Restart sounds right to me"). false = they run on, as at a hand tap and a REVERT (amendment 2).
let fourfoldSeqChordsRestartAtBox = true

/// §2.1 — one box. `next` nil = the following box (16 is followed by 1); `next` == its own index = HOLD (§2.2).
struct FourfoldSeqBox: Equatable {
    var scene: Int
    var bars = 4
    var next: Int? = nil
    /// SEQ MODE §5: the row's PLAY states and outputs (all none = the scene's own).
    var play = FourfoldSeqPlay()
    /// SEQ MODE §6 (amendment 1 A6): one lane taken from another scene (nil = none).
    var from: FourfoldSeqFrom? = nil
}

/// SEQ MODE §6, the smaller version (amendment 1 A6) — a row may take ONE lane from another scene: the source scene's lane in the same position, with every scene field that belongs to the lane
/// and nothing else. It plays the row's riff, key and chords. Decode-tolerant: an unreadable one is none (`valid`).
struct FourfoldSeqFrom: Codable, Equatable {
    var lane: Int, slot: Int
    init(lane: Int, slot: Int) { self.lane = lane; self.slot = slot }
    private enum K: String, CodingKey { case lane, slot }
    init(from d: Decoder) throws {
        let c = try? d.container(keyedBy: K.self)
        lane = c.flatMap { try? $0.decodeIfPresent(Int.self, forKey: .lane) } ?? -1; slot = c.flatMap { try? $0.decodeIfPresent(Int.self, forKey: .slot) } ?? -1
    }
    var valid: Bool { (0..<4).contains(lane) && (0..<fourfoldSceneCount).contains(slot) }
}

/// SEQ MODE (Docs/ferry-seq-mode.md) §5.1 — a row's overrides of the lanes' own switches: for each of the eight parts (part = 2 × lane + (second ? 1 : 0)) a PLAY state (none, on or off)
/// and an output mask (none, or A–D). They are written to the lane's own fields when the row starts (§5.3). Decode-tolerant: anything unreadable is none.
struct FourfoldSeqPlay: Codable, Equatable {
    static let parts = 8
    private var play: [UInt8]                                // 0 none · 1 on · 2 off
    private var outs: [UInt8]                                // `noOuts` none · else a mask 0…15
    private static let noOuts: UInt8 = 0xFF
    init() { play = [UInt8](repeating: 0, count: Self.parts); outs = [UInt8](repeating: Self.noOuts, count: Self.parts) }
    init(play p: [UInt8]?, outs o: [UInt8]?) {
        self.init()
        for (i, v) in (p ?? []).prefix(Self.parts).enumerated() where v == 1 || v == 2 { play[i] = v }
        for (i, v) in (o ?? []).prefix(Self.parts).enumerated() where v <= 0x0F { outs[i] = v }
    }
    private enum K: String, CodingKey { case play, outs }
    init(from d: Decoder) throws {
        let c = try? d.container(keyedBy: K.self)
        self.init(play: c.flatMap { try? $0.decodeIfPresent([UInt8].self, forKey: .play) }, outs: c.flatMap { try? $0.decodeIfPresent([UInt8].self, forKey: .outs) })
    }
    func encode(to e: Encoder) throws { var c = e.container(keyedBy: K.self); try c.encodeIfPresent(storedPlay, forKey: .play); try c.encodeIfPresent(storedOuts, forKey: .outs) }
    /// What is saved: nil when every part is none (so a row with no overrides saves exactly as it did before).
    var storedPlay: [UInt8]? { play.contains { $0 != 0 } ? play : nil }
    var storedOuts: [UInt8]? { outs.contains { $0 != Self.noOuts } ? outs : nil }
    var isNone: Bool { storedPlay == nil && storedOuts == nil }
    /// The part's PLAY override: nil = none.
    func plays(_ part: Int) -> Bool? { play.indices.contains(part) && play[part] != 0 ? play[part] == 1 : nil }
    /// The part's output override: nil = none.
    func mask(_ part: Int) -> UInt8? { outs.indices.contains(part) && outs[part] != Self.noOuts ? outs[part] : nil }
    mutating func setPlays(_ part: Int, _ v: Bool?) { if play.indices.contains(part) { play[part] = v.map { $0 ? 1 : 2 } ?? 0 } }
    mutating func setMask(_ part: Int, _ m: UInt8?) { if outs.indices.contains(part) { outs[part] = m.map { $0 & 0x0F } ?? Self.noOuts } }
}

// MARK: - SEQ MODE §5: a part's switches as the lane's own controls read and write them

/// A part's PLAY as its lane card's button shows it (the reply, section 5): RIFF and DRUM are `riffOn`; STACK is on only with a stack note lit; KIT only with a second drum.
func fourfoldSeqPartPlays(_ l: EuclidLine, second: Bool) -> Bool {
    guard second else { return l.riffOnResolved }
    return l.laneModeResolved == .drum ? l.swapOnResolved && l.notesOnResolved : euclideousNotesLayerIsOn(l)
}
/// Amendment 1 A2: has the part anything to turn on? A STACK with no note lit, or a KIT with no second drum, has not — a row never lights a note or creates a drum.
func fourfoldSeqPartCanPlay(_ l: EuclidLine, second: Bool) -> Bool {
    guard second else { return true }
    return l.laneModeResolved == .drum ? l.swapOnResolved : euclideousNotesHaveSelection(l)
}
/// A part's A–D output mask as resolved (no stored mask = the lane's own output).
func fourfoldSeqPartMask(_ l: EuclidLine, lane: Int, second: Bool) -> UInt8 { second ? l.notesOutMaskResolved(lane: lane) : l.riffOutMaskResolved(lane: lane) }

extension FourfoldSeqPlay {
    /// §5.3 — the overrides written onto the lanes: the part's own flag only (A2), and its mask (one equal to the lane's own output is stored as none, as every output toggle stores it).
    func applied(to lines: [EuclidLine]) -> [EuclidLine] {
        guard !isNone else { return lines }
        var out = lines
        for part in 0..<Self.parts where part / 2 < out.count {
            let lane = part / 2, second = part % 2 == 1
            if let on = plays(part) { if second { out[lane].notesOn = on } else { out[lane].riffOn = on } }
            if let m = mask(part) {
                let own = out[lane].outMaskDefault(lane: lane)
                if second { out[lane].notesOutMask = m == own ? nil : m } else { out[lane].riffOutMask = m == own ? nil : m }
            }
        }
        return out
    }
    /// §5.6 — the row's value of a part's PLAY: the override, or the scene's own. (An override "on" over a part with nothing to play still reads off.)
    func rowPlays(_ part: Int, scene l: EuclidLine) -> Bool {
        let second = part % 2 == 1
        guard let on = plays(part) else { return fourfoldSeqPartPlays(l, second: second) }
        return on && fourfoldSeqPartCanPlay(l, second: second)
    }
    func rowMask(_ part: Int, scene l: EuclidLine) -> UInt8 { mask(part) ?? fourfoldSeqPartMask(l, lane: part / 2, second: part % 2 == 1) }
    /// §5.6 — a tap on a part's PLAY in the inspector: the overrides after it. A value that matches the scene's is stored as none. nil: the part has nothing to turn on (A2) — the tap does nothing.
    func playTapped(_ part: Int, scene l: EuclidLine) -> FourfoldSeqPlay? {
        let second = part % 2 == 1
        guard fourfoldSeqPartCanPlay(l, second: second) else { return nil }
        let to = !rowPlays(part, scene: l)
        var p = self; p.setPlays(part, to == fourfoldSeqPartPlays(l, second: second) ? nil : to)
        return p
    }
    /// §5.6 — a tap on one of a part's four output tokens. All off is allowed, as it is on the lane (§5.7).
    func outTapped(_ part: Int, output: Int, scene l: EuclidLine) -> FourfoldSeqPlay {
        let to = euclideousJackToggle(mask: rowMask(part, scene: l), output: output)
        var p = self; p.setMask(part, to == fourfoldSeqPartMask(l, lane: part / 2, second: part % 2 == 1) ? nil : to)
        return p
    }
}
/// §5.6 — the parts whose override changed (`was` → `play`), written onto the live lanes: each takes the row's value (its override, or the scene's own stored value when it is none now).
/// `starts`: a part turned ON also starts its lane, as the lane card's button does (amendment 1 A2 — an inspector tap on the playing row only; a row start never does).
func fourfoldSeqPlayWritten(_ play: FourfoldSeqPlay, was: FourfoldSeqPlay, scene: [EuclidLine], onto live: [EuclidLine], starts: Bool = true) -> [EuclidLine] {
    var out = live
    for part in 0..<FourfoldSeqPlay.parts where part / 2 < out.count && part / 2 < scene.count {
        let lane = part / 2, second = part % 2 == 1, own = scene[lane]
        if play.plays(part) != was.plays(part) {
            let on = play.plays(part)
            if second { out[lane].notesOn = on ?? own.notesOn } else { out[lane].riffOn = on ?? own.riffOn }
            if starts, play.rowPlays(part, scene: own), !was.rowPlays(part, scene: own) { out[lane].enabled = true }
        }
        if play.mask(part) != was.mask(part) {
            let dflt = out[lane].outMaskDefault(lane: lane)
            let m: UInt8?
            if let o = play.mask(part) { m = o == dflt ? nil : o } else { m = second ? own.notesOutMask : own.riffOutMask }
            if second { out[lane].notesOutMask = m } else { out[lane].riffOutMask = m }
        }
    }
    return out
}
/// §6 (amendment 1 A6) — the FROM a row really has now: none when its source slot is empty (§6.6: the row then plays its own lane) or is the row's own scene.
func fourfoldSeqFromNow(_ box: FourfoldSeqBox, bank: FourfoldSceneBank) -> FourfoldSeqFrom? {
    guard let f = box.from, f.valid, f.slot != box.scene, let src = bank[f.slot], f.lane < src.lines.count, f.lane < (bank[box.scene]?.lines.count ?? 0) else { return nil }   // review 2026-12-21: the same test `baseline` makes, so the two never disagree on a damaged file
    return f
}
extension FourfoldSeqPlay {
    /// Review 2026-12-21 — the baseline after a row's overrides changed (`was` → `now`): only the parts that changed follow, and every part of `lanes` (lanes loaded again whole). The others stay as they
    /// are: a capture may have dropped some from the baseline (amendment 1 A3), and an unrelated tap must not bring them back.
    func following(_ now: FourfoldSeqPlay, was: FourfoldSeqPlay, lanes: Set<Int> = []) -> FourfoldSeqPlay {
        var b = self
        for part in 0..<Self.parts {
            let whole = lanes.contains(part / 2)
            if whole || now.plays(part) != was.plays(part) { b.setPlays(part, now.plays(part)) }
            if whole || now.mask(part) != was.mask(part) { b.setMask(part, now.mask(part)) }
        }
        return b
    }
}
/// Review 2026-12-21 — THE ONE WRITE of a row's changes onto the lanes while that row is the one loaded (`wasPlay`, `wasFrom`: what the lanes hold; `box`: the row now). Used by an inspector tap on
/// the playing row (§5.6), by the catch-up after a row start that landed with older values (the reply, 6.3), and when an undo or a redo changes the loaded row. The parts whose override changed take
/// the row's value; a lane whose FROM changed is loaded again whole (the kept-live fields and a locked lane's held fields stay, as at any scene load); the baseline follows part by part.
/// False: nothing to write — the row's scene is not the active one, or the document already holds it.
func fourfoldSeqRowFollowed(_ d: inout PluginState, box b: FourfoldSeqBox, wasPlay: FourfoldSeqPlay, wasFrom: FourfoldSeqFrom?, starts: Bool) -> Bool {
    let bank = d.fourfoldScenesResolved
    guard d.fourfoldActiveSceneResolved == b.scene, let scene = fourfoldSeqRowScene(b, bank: bank) else { return false }
    let from = fourfoldSeqFromNow(b, bank: bank), live = d.euclideousLinesResolved, baseWas = d.fourfoldSeqBaseResolved ?? FourfoldSeqPlay()
    var lines = live, moved = Set<Int>()
    if from != wasFrom {
        moved = Set([wasFrom?.lane, from?.lane].compactMap { $0 }.filter { $0 < lines.count && $0 < scene.lines.count })
        let laid = fourfoldSceneLines(b.play.applied(to: scene.lines), onto: live, locks: d.euclideousLocks ?? [])
        for lane in moved { lines[lane] = laid[lane] }
    }
    lines = fourfoldSeqPlayWritten(b.play, was: wasPlay, scene: scene.lines, onto: lines, starts: starts)
    let base = baseWas.following(b.play, was: wasPlay, lanes: moved)
    let fromMoved = from != wasFrom && from != d.fourfoldSeqBaseFromResolved                       // a FROM that did not change leaves the document's record alone: a capture clears it (the lane is the captured scene's then)
    guard lines != live || base != baseWas || fromMoved else { return false }
    d.euclideousLines = lines; d.fourfoldSeqBase = base.isNone ? nil : base
    if fromMoved { d.fourfoldSeqBaseFrom = from }
    return true
}
/// §5.6, §6.5 — an inspector tap for a row (`output` nil: the part's PLAY; else one of its four tokens): the row's overrides after it, worked out against the row's SCENE as it will play, the FROM
/// lane laid over — the value the inspector draws (review 2026-12-21: the page used the row's plain scene). nil: the tap does nothing.
func fourfoldSeqPartTapped(_ box: FourfoldSeqBox, bank: FourfoldSceneBank, part: Int, output: Int? = nil) -> FourfoldSeqPlay? {
    guard (0..<FourfoldSeqPlay.parts).contains(part), let scene = fourfoldSeqRowScene(box, bank: bank), part / 2 < scene.lines.count else { return nil }
    let l = scene.lines[part / 2]
    let to = output.map { box.play.outTapped(part, output: $0, scene: l) } ?? box.play.playTapped(part, scene: l)
    return to == box.play ? nil : to
}
/// §6.3 as amended — the row's SCENE: its scene slot with the FROM lane laid over it (every scene field that belongs to the lane, and nothing else), before any override. This is what "the scene's
/// own value" means for the row: a part with no override plays it, and a token's dot marks its outputs (§6.5). Lane fields that name other lanes name the row's lanes. nil: the slot is empty.
func fourfoldSeqRowScene(_ box: FourfoldSeqBox, bank: FourfoldSceneBank) -> FourfoldSceneFields? { bank[box.scene]?.baseline(nil, from: fourfoldSeqFromNow(box, bank: bank), bank: bank) }
/// §5.3, §6.5 — the row as it will play: its scene, its FROM lane laid over that, and the row's overrides laid over both — the ONE set of fields a row start loads. `seqBase` / `seqBaseFrom` say
/// what the load wrote, so "edited" and REVERT take it as the baseline (§5.4).
func fourfoldSeqRowFields(_ box: FourfoldSeqBox, bank: FourfoldSceneBank) -> FourfoldSceneFields? {
    bank[box.scene]?.baseline(box.play, from: fourfoldSeqFromNow(box, bank: bank), bank: bank)
}

/// §2.1 — the sixteen boxes (nil = empty). Decode-tolerant: anything unreadable is an empty box, a length outside 1…64 is 4 (v2 §1.1), a `next` outside 0–15 is none.
struct FourfoldSeqBoxes: Codable, Equatable {
    private var boxes: [FourfoldSeqBox?]
    init() { boxes = Array(repeating: nil, count: fourfoldSeqBoxCount) }
    private struct Slot: Codable {
        var scene: Int?, bars: Int?, next: Int?
        var play: [UInt8]?, outs: [UInt8]?                   // SEQ MODE §5.9: absent = none (a row saved before this decodes with no overrides, §0.2)
        var fromLane: Int?, fromSlot: Int?                   // SEQ MODE §6: absent = no FROM
        private enum K: String, CodingKey { case scene, bars, next, play, outs, fromLane, fromSlot }
        init(_ b: FourfoldSeqBox?) { scene = b?.scene; bars = b?.bars; next = b?.next; play = b?.play.storedPlay; outs = b?.play.storedOuts; fromLane = b?.from?.lane; fromSlot = b?.from?.slot }
        init(from d: Decoder) throws {
            let c = try? d.container(keyedBy: K.self)
            scene = c.flatMap { try? $0.decodeIfPresent(Int.self, forKey: .scene) }; bars = c.flatMap { try? $0.decodeIfPresent(Int.self, forKey: .bars) }; next = c.flatMap { try? $0.decodeIfPresent(Int.self, forKey: .next) }
            play = c.flatMap { try? $0.decodeIfPresent([UInt8].self, forKey: .play) }; outs = c.flatMap { try? $0.decodeIfPresent([UInt8].self, forKey: .outs) }
            fromLane = c.flatMap { try? $0.decodeIfPresent(Int.self, forKey: .fromLane) }; fromSlot = c.flatMap { try? $0.decodeIfPresent(Int.self, forKey: .fromSlot) }
        }
        func encode(to e: Encoder) throws { var c = e.container(keyedBy: K.self); try c.encodeIfPresent(scene, forKey: .scene); try c.encodeIfPresent(bars, forKey: .bars); try c.encodeIfPresent(next, forKey: .next); try c.encodeIfPresent(play, forKey: .play); try c.encodeIfPresent(outs, forKey: .outs); try c.encodeIfPresent(fromLane, forKey: .fromLane); try c.encodeIfPresent(fromSlot, forKey: .fromSlot) }
        var box: FourfoldSeqBox? {
            guard let s = scene, (0..<fourfoldSceneCount).contains(s) else { return nil }
            return FourfoldSeqBox(scene: s, bars: bars.flatMap { (1...fourfoldSeqBarsMax).contains($0) ? $0 : nil } ?? 4, next: next.flatMap { (0..<fourfoldSeqBoxCount).contains($0) ? $0 : nil }, play: FourfoldSeqPlay(play: play, outs: outs),
                                  from: fromLane.flatMap { l in fromSlot.map { FourfoldSeqFrom(lane: l, slot: $0) } }.flatMap { $0.valid && $0.slot != s ? $0 : nil })   // the row's own scene is no FROM (§6.1)
        }
    }
    init(from decoder: Decoder) throws {
        let read = (try? decoder.singleValueContainer().decode([Slot].self)) ?? []
        boxes = (0..<fourfoldSeqBoxCount).map { $0 < read.count ? read[$0].box : nil }
    }
    func encode(to encoder: Encoder) throws { var c = encoder.singleValueContainer(); try c.encode(boxes.map { Slot($0) }) }
    subscript(i: Int) -> FourfoldSeqBox? {
        get { boxes.indices.contains(i) ? boxes[i] : nil }
        set { if boxes.indices.contains(i) { boxes[i] = newValue.flatMap { Slot($0).box } } }
    }
    var isEmpty: Bool { boxes.allSatisfy { $0 == nil } }
}

extension PluginState {
    var fourfoldSeqBoxesResolved: FourfoldSeqBoxes { fourfoldSeqBoxes ?? FourfoldSeqBoxes() }
    var fourfoldSeqOnResolved: Bool { fourfoldSeqSwitchRead(stored: fourfoldSeqOn) }   // off in a build without SEQ (`fourfoldSeqEnabled`, 2026-12-21) — the stored value is not touched
    var fourfoldSeqJumpWhenResolved: FourfoldSeqJumpWhen { fourfoldSeqJumpWhen ?? .bar }
    /// §3.1: the slots that hold a scene, as the walk reads them.
    var fourfoldSeqFilled: [Bool] { let bank = fourfoldScenesResolved; return (0..<fourfoldSceneCount).map { bank[$0] != nil } }
}

// MARK: - §3 the walk

/// §3.2 — where the walk starts: a box, on a host bar (0-based).
struct FourfoldSeqOrigin: Equatable { var box = 0, bar = 0 }

/// The walk from one origin, with its lead-in and cycle stored (§3.5). `at(bar:)` is the ONE answer to "which box plays at this host bar".
struct FourfoldSeqWalk: Equatable {
    /// The walk really starts on its origin's own box (false: that box is empty or its slot is — the walk began on a later one, or on nothing).
    var startsOnItsOrigin: Bool { spans.first?.box == origin.box }
    struct Span: Equatable { var box: Int, scene: Int, bars: Int }
    /// The box playing at a bar: which, its scene slot, the bar it started on, and the bar it ends on (nil = HOLD, it never ends).
    struct Position: Equatable { var box: Int, scene: Int, startBar: Int, endBar: Int? }

    let origin: FourfoldSeqOrigin
    /// The boxes in the order they play: `spans[..<cycleStart]` once, then `spans[cycleStart...]` round and round. `holds`: the last one never ends.
    let spans: [Span]
    let cycleStart: Int
    let holds: Bool
    private let starts: [Int]            // each span's first bar, counted from the origin
    private let total: Int               // the bars of every span (a hold's last span counted once)

    /// §3.3: the plain origin is box 1 on host bar 0.
    init(boxes: FourfoldSeqBoxes, filled: [Bool], origin: FourfoldSeqOrigin = FourfoldSeqOrigin()) {
        self.origin = origin
        func playable(_ i: Int) -> FourfoldSeqBox? { guard let b = boxes[i], b.scene < filled.count, filled[b.scene] else { return nil }; return b }
        /// §3.1: an unplayable box takes no time — straight on to the following box, whatever its `next` says. §3.6: sixteen in a row = nothing.
        func resolve(_ i: Int) -> Int? { for k in 0..<fourfoldSeqBoxCount { let j = ((i % fourfoldSeqBoxCount) + fourfoldSeqBoxCount + k) % fourfoldSeqBoxCount; if playable(j) != nil { return j } }; return nil }
        var spans: [Span] = [], seen = [Int](repeating: -1, count: fourfoldSeqBoxCount), cycle = 0, holds = false
        var cur = resolve(origin.box)
        while let c = cur, let b = playable(c) {
            if seen[c] >= 0 { cycle = seen[c]; break }
            seen[c] = spans.count
            spans.append(Span(box: c, scene: b.scene, bars: b.bars))
            if b.next == c { holds = true; cycle = spans.count - 1; break }                 // §2.2: HOLD
            cur = resolve(b.next ?? c + 1)
        }
        self.spans = spans; cycleStart = cycle; self.holds = holds
        var s: [Int] = [], t = 0
        for sp in spans { s.append(t); t += sp.bars }
        starts = s; total = t
    }
    /// §3.6
    var playsNothing: Bool { spans.isEmpty }
    var leadInBars: Int { spans.isEmpty ? 0 : starts[cycleStart] }
    var cycleBars: Int { total - leadInBars }

    /// §3.5 — the box playing at host bar `bar` (nil before the origin, and when nothing is playable).
    func at(bar: Int) -> Position? {
        let rel = bar - origin.bar
        guard rel >= 0, !spans.isEmpty else { return nil }
        if holds, rel >= starts[spans.count - 1] { let sp = spans[spans.count - 1]; return Position(box: sp.box, scene: sp.scene, startBar: origin.bar + starts[spans.count - 1], endBar: nil) }
        var base = 0, r = rel
        if rel >= total {                                                                   // past the first lap of the cycle: whole laps, then the rest
            let lap = max(1, cycleBars), over = rel - leadInBars
            base = (over / lap) * lap; r = leadInBars + over % lap
        }
        var i = r >= leadInBars ? cycleStart : 0
        while i + 1 < spans.count, starts[i + 1] <= r { i += 1 }
        let sp = spans[i], start = origin.bar + base + starts[i]
        return Position(box: sp.box, scene: sp.scene, startBar: start, endBar: start + sp.bars)
    }
    /// The first box start after host bar `bar` (the next landing), or nil: a hold, or nothing playable.
    func next(after bar: Int) -> Position? {
        guard !spans.isEmpty else { return nil }
        guard bar >= origin.bar else { return at(bar: origin.bar) }
        guard let p = at(bar: bar), let end = p.endBar else { return nil }
        return at(bar: end)
    }

    /// §3.4 — an edit to the boxes (or to the slots) while the sequence runs: the box now playing stays, from the bar it started on; only what comes next changes. If the edit leaves that box unplayable, or shorter
    /// than the bars already played, the walk moves on at the next bar line.
    func edited(boxes: FourfoldSeqBoxes, filled: [Bool], bar: Int) -> FourfoldSeqWalk {
        guard let p = at(bar: bar) else {                                                             // nothing was playing: before the origin it stands; with nothing playable (§3.6) box 1 starts on the next bar line, as when SEQ is turned on
            return FourfoldSeqWalk(boxes: boxes, filled: filled, origin: playsNothing ? FourfoldSeqOrigin(box: 0, bar: bar + 1) : origin)
        }
        if let b = boxes[p.box], b.scene < filled.count, filled[b.scene], b.next == p.box || p.startBar + b.bars > bar {
            return FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: p.box, bar: p.startBar))
        }
        let playable = boxes[p.box].map { $0.scene < filled.count && filled[$0.scene] } ?? false
        let on = playable ? boxes[p.box].flatMap { $0.next == p.box ? nil : $0.next } ?? p.box + 1 : p.box + 1   // a box that is over hands on as it would have at its end; one that is gone takes no time — the following box, whatever its `next` said (§3.1)
        return FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: on % fourfoldSeqBoxCount, bar: bar + 1))
    }
    /// §3.4 — SEQ turned on while playing: box 1 on the next bar line.
    static func turnedOn(boxes: FourfoldSeqBoxes, filled: [Bool], beat: Double, barBeats: Double, box: Int = 0) -> FourfoldSeqWalk {      // v2 §1.4: a pad, or play from here, with SEQ off — that row instead of row 1
        FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: box, bar: beat < 0 ? 0 : fourfoldSeqBar(beat: beat, barBeats: barBeats) + 1))   // a host's count-in (negative beats): bar 0 is the next line
    }
}

// MARK: - SEQ v2 §1.3, §1.4, §1.7: pass ends, skip, and rows that move

extension FourfoldSeqWalk {
    /// The bars of a row in this walk (nil: it is not in it).
    func bars(ofBox b: Int) -> Int? { spans.first { $0.box == b }?.bars }
    /// The row playing at `bar` and the bar line where its current pass ends. A LOOP row never ends: its passes are counted from the bar it started on.
    func passEnd(bar: Int) -> (box: Int, line: Int)? {
        guard let p = at(bar: bar) else { return nil }
        if let e = p.endBar { return (p.box, e) }
        guard let b = bars(ofBox: p.box), b > 0 else { return nil }
        return (p.box, p.startBar + ((bar - p.startBar) / b + 1) * b)
    }
    /// §1.7 — the rows moved (an insert or a remove): the playing row goes with them, from the bar it started on. If it was the row removed, the row that takes its place starts on the next bar line.
    func moved(by m: FourfoldSeqMove, boxes: FourfoldSeqBoxes, filled: [Bool], bar: Int) -> FourfoldSeqWalk {
        guard let p = at(bar: bar) else {
            if playsNothing { return FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: 0, bar: bar + 1)) }
            return FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: m.map(origin.box) ?? origin.box, bar: origin.bar))      // before its first line: it still starts there, on the row that moved (or the one in its place)
        }
        if let nb = m.map(p.box) { return FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: nb, bar: p.startBar)) }
        return FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: p.box % fourfoldSeqBoxCount, bar: bar + 1))
    }
}
/// §1.3 / §1.4 — the END line for a jump set now: the row playing and the bar line where its pass ends. Inside the margin of that line it is too late: the end of the row that then begins
/// (`hold`: the same row again). nil: nothing is playing (the caller takes the next bar line).
func fourfoldSeqEndLine(walk: FourfoldSeqWalk, hold: Bool, beat: Double, barBeats: Double, marginBeats: Double) -> (box: Int, line: Int)? {
    guard barBeats > 0, let p = walk.passEnd(bar: fourfoldSeqBar(beat: beat, barBeats: barBeats)) else { return nil }
    if Double(p.line) * barBeats - beat > marginBeats { return p }
    if hold, let b = walk.bars(ofBox: p.box) { return (p.box, p.line + b) }
    return walk.passEnd(bar: p.line)
}
/// The first row from `i` on that can play (it is filled and so is its scene slot); nil: none can.
func fourfoldSeqPlayable(boxes: FourfoldSeqBoxes, filled: [Bool], from i: Int) -> Int? {
    for k in 0..<fourfoldSeqBoxCount {
        let j = ((i % fourfoldSeqBoxCount) + fourfoldSeqBoxCount + k) % fourfoldSeqBoxCount
        if let b = boxes[j], b.scene < filled.count, filled[b.scene] { return j }
    }
    return nil
}
/// §1.4 — where skip goes from the playing row: its next when that is another row; otherwise the following playable row, so skip always moves on.
func fourfoldSeqSkipTarget(boxes: FourfoldSeqBoxes, filled: [Bool], playing: Int) -> Int? {
    let next = boxes[playing]?.next
    return fourfoldSeqPlayable(boxes: boxes, filled: filled, from: next.flatMap { $0 == playing ? nil : $0 } ?? playing + 1)
}

/// §1.7 — an insert or a remove at a row (0-based). `map` is where each old row goes (nil: it is gone).
enum FourfoldSeqMove: Equatable {
    case insert(Int), remove(Int)
    var inverse: FourfoldSeqMove { switch self { case .insert(let n): return .remove(n); case .remove(let n): return .insert(n) } }
    func map(_ i: Int) -> Int? {
        switch self {
        case .insert(let n): return i < n ? i : (i + 1 < fourfoldSeqBoxCount ? i + 1 : nil)
        case .remove(let n): return i < n ? i : (i == n ? nil : i - 1)
        }
    }
}
/// §1.7 — the rows after the move; nil = refused (an insert with row 16 filled, or a row that is not there). Every next follows the row it pointed at; one that pointed at a row now gone becomes none.
func fourfoldSeqMoved(_ boxes: FourfoldSeqBoxes, by m: FourfoldSeqMove) -> FourfoldSeqBoxes? {
    switch m {
    case .insert(let n): guard (0..<fourfoldSeqBoxCount).contains(n), boxes[fourfoldSeqBoxCount - 1] == nil else { return nil }
    case .remove(let n): guard (0..<fourfoldSeqBoxCount).contains(n) else { return nil }
    }
    var out = FourfoldSeqBoxes()
    for i in 0..<fourfoldSeqBoxCount {
        guard var b = boxes[i], let to = m.map(i) else { continue }
        b.next = b.next.flatMap { $0 == i ? to : m.map($0) }.flatMap { $0 == (to + 1) % fourfoldSeqBoxCount ? nil : $0 }       // a jump that now points at the following row is no jump
        out[to] = b
    }
    return out
}
/// §2.6 — the bars group: ÷2 rounds half up and never goes under 1; ×2 never goes over 64; minus and plus step by one.
func fourfoldSeqBarsHalved(_ b: Int) -> Int { max(1, (b + 1) / 2) }
func fourfoldSeqBarsDoubled(_ b: Int) -> Int { min(fourfoldSeqBarsMax, max(1, b) * 2) }
func fourfoldSeqBarsStepped(_ b: Int, by d: Int) -> Int { min(fourfoldSeqBarsMax, max(1, b + d)) }

/// SEQ ferry 2 §2.2 — a second tap on the selected box: the walk as it will be from the next bar line (nil = no jump waiting). A tap on the box already waiting cancels it; another box replaces it.
/// Inside the margin of a bar line the jump takes the line after, as a BAR tap does. A box the walk cannot start from (empty, or its slot is) sets nothing.
/// v2 §1.4 — `endLine`: the bar the jump lands on when it is not the next bar line (END). `toggle` false: skip and play from here always set, never cancel.
func fourfoldSeqJumpTap(waiting: FourfoldSeqWalk?, box: Int, boxes: FourfoldSeqBoxes, filled: [Bool], beat: Double, barBeats: Double, marginBeats: Double, endLine: Int? = nil, toggle: Bool = true) -> FourfoldSeqWalk? {
    if let w = waiting, Double(w.origin.bar) * barBeats - beat <= marginBeats { return w }             // review 2026-12-19: its landing is already on its way — too late to cancel or replace (it would land anyway and the walk would not follow)
    if toggle, let w = waiting, w.origin.box == box { return nil }
    guard barBeats > 0, let b = boxes[box], b.scene < filled.count, filled[b.scene] else { return waiting }
    let line = euclideousLockNextLine(grid: .bar1, beat: beat, barBeats: barBeats, marginBeats: marginBeats)
    return FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: box, bar: endLine ?? Int((line / barBeats).rounded())))
}

/// §3.7 — the host bar a beat lies in (0-based), from the same bar length LOCK's grid and RESTART use.
func fourfoldSeqBar(beat: Double, barBeats: Double) -> Int { barBeats > 0 && beat > 0 ? Int((beat / barBeats + 1e-9).rounded(.down)) : 0 }

// MARK: - SEQ ferry 2 §2.3–§2.5: the edits (each is one undo step, recorded by the page)

/// §2.3: 1, 2, 4, 8, 16 and round again.
func fourfoldSeqBarsNext(_ bars: Int) -> Int { let i = fourfoldSeqBarValues.firstIndex(of: bars) ?? 2; return fourfoldSeqBarValues[(i + 1) % fourfoldSeqBarValues.count] }
/// §2.4: tapping the following box sets none; the box itself sets HOLD; any other box is a jump to it.
func fourfoldSeqNextFor(box: Int, tapped: Int) -> Int? { tapped == (box + 1) % fourfoldSeqBoxCount ? nil : tapped }
/// §2.3–§2.5, §3.3 — one edit to the boxes. → false: nothing changed (no undo step).
enum FourfoldSeqEdit: Equatable { case bars(box: Int), setBars(box: Int, bars: Int), next(box: Int, tapped: Int), clear(box: Int), scene(box: Int, slot: Int), play(box: Int, FourfoldSeqPlay), from(box: Int, lane: Int, slot: Int) }
@discardableResult func fourfoldSeqApply(_ e: FourfoldSeqEdit, to boxes: inout FourfoldSeqBoxes) -> Bool {
    let before = boxes
    switch e {
    case .bars(let i): if var b = boxes[i] { b.bars = fourfoldSeqBarsNext(b.bars); boxes[i] = b }
    case .setBars(let i, let n): if var b = boxes[i] { b.bars = min(fourfoldSeqBarsMax, max(1, n)); boxes[i] = b }                         // v2 §2.6
    case .next(let i, let t): if var b = boxes[i], (0..<fourfoldSeqBoxCount).contains(t) { b.next = fourfoldSeqNextFor(box: i, tapped: t); boxes[i] = b }
    case .clear(let i):
        guard boxes[i] != nil else { break }
        boxes[i] = nil
        for j in 0..<fourfoldSeqBoxCount where j != i { if var b = boxes[j], b.next == i { b.next = nil; boxes[j] = b } }                  // v2 §2.10: a next that pointed at it becomes none
    case .scene(let i, let slot):
        guard (0..<fourfoldSeqBoxCount).contains(i), (0..<fourfoldSceneCount).contains(slot) else { break }
        if var b = boxes[i] { if b.scene != slot { b.play = FourfoldSeqPlay() }; if b.from?.slot == slot { b.from = nil }; b.scene = slot; boxes[i] = b }   // SEQ MODE amendment 1 A4: a new scene clears the row's overrides (same undo step); its FROM stays, unless the new scene is the FROM's source
        else { boxes[i] = FourfoldSeqBox(scene: slot) }                                                                      // §3.3: an empty box is created with 4 bars and next none
    case .play(let i, let p): if var b = boxes[i] { b.play = p; boxes[i] = b }                                                // SEQ MODE §5.6
    case .from(let i, let lane, let slot):                                                                                   // SEQ MODE §6.1: one FROM a row — another lane replaces the first; the row's own scene clears it
        guard var b = boxes[i], (0..<4).contains(lane), (0..<fourfoldSceneCount).contains(slot) else { break }
        if slot == b.scene { if b.from?.lane == lane { b.from = nil } } else { b.from = FourfoldSeqFrom(lane: lane, slot: slot) }
        boxes[i] = b
    }
    return boxes != before
}

/// §5.1 — SEQ TEST: one box for each filled scene slot, in slot order, 4 bars each, nothing set for `next`; the rest empty.
func fourfoldSeqTestBoxes(filled: [Bool]) -> FourfoldSeqBoxes {
    var b = FourfoldSeqBoxes(), n = 0
    for (slot, f) in filled.enumerated() where f && n < fourfoldSeqBoxCount { b[n] = FourfoldSeqBox(scene: slot); n += 1 }
    return b
}

/// §4 — what the sequence has already landed, so a box loads once at its start and never again inside it.
enum FourfoldSeqDone: Equatable {
    case none                    // nothing since the transport last stopped, looped or sought: the box at the host's position is due at once
    case stale                   // out of step without a jump (SEQ just turned on, a pause just left): the box for the next bar line is due on it
    case box(Int, startBar: Int)
}
/// §4.2–§4.5, §4.12 — the landing the sequence needs now (nil = none). Pure: the audio unit calls it each tick and hands the answer to the director.
/// Stopped: the box at the host's position, to land the moment play starts (`late`). Running: after a jump, or a line that was missed, that box at once; otherwise the box that starts on the next bar line, exactly on it.
func fourfoldSeqNeed(walk: FourfoldSeqWalk, done: FourfoldSeqDone, beat: Double, barBeats: Double, running: Bool, jump: FourfoldSeqWalk? = nil) -> FourfoldSceneDirector.Seq? {
    guard barBeats > 0 else { return nil }
    let bar = fourfoldSeqBar(beat: beat, barBeats: barBeats)
    func need(_ p: FourfoldSeqWalk.Position, line: Double, late: Bool) -> FourfoldSceneDirector.Seq { .init(slot: p.scene, line: line, late: late, start: Double(p.startBar) * barBeats, box: p.box, startBar: p.startBar) }
    func isDone(_ p: FourfoldSeqWalk.Position) -> Bool { done == .box(p.box, startBar: p.startBar) }
    guard running else { return walk.at(bar: bar).map { need($0, line: beat, late: true) } }
    // Review 2026-12-19: the clock's beat is the START of the last render window, so a landing can be written down while the clock still reads the bar before its line. Nothing is due then —
    // without this the OLD box read as "missed" and came back, and the new one landed again after it.
    if case .box(_, let started) = done, started > bar { return nil }
    if done != .stale, let p = walk.at(bar: bar), !isDone(p) { return need(p, line: beat, late: true) }
    if let j = jump, j.origin.bar == bar + 1, let p = j.at(bar: bar + 1) { return need(p, line: Double(bar + 1) * barBeats, late: false) }   // ferry 2 §2.2: a waiting jump takes the next bar line, whatever the walk had for it
    if let p = walk.at(bar: bar + 1), !isDone(p) { return need(p, line: Double(bar + 1) * barBeats, late: false) }
    return nil
}
