//  ReelLoopContent.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §3, §5): what is in a loop. ONE answer: the rolls draw it, `ReelLooper` plays it and the MIDI files are written from it, so what you see is what you hear is
//  what you export. MAIN THREAD, read-only on the tape. Foundation only.

import Foundation

/// One drawable note of a loop. Beats count from the loop's start.
struct ReelNote: Equatable {
    var output: Int                 // 0…3 = A…D
    var pitch: UInt8
    var vel: UInt8
    var start: Double
    var end: Double
    var lane: Int? = nil            // 0…3, the lane that sent it, riff and stack alike; nil: the tape does not say
}

/// Everything in a loop. `events` is every cable (0 = ALL, 1–4 = A–D), in time order, note-offs first at one instant; every note-on in it has its note-off at or before the loop's end.
struct ReelLoopContent: Equatable {
    var span = 0.0
    var notes: [ReelNote] = []
    var events: [ReelLooper.Ev] = []
    var sounding = [Bool](repeating: false, count: FourfoldPorts.outputCount)       // does output o have a note in it?
}

enum ReelLoopRules {
    static let heldTicks = SessionTape.ppq / 4          // §3: more than a 1/16 left of a note that was already sounding ⇒ strike it at the loop's start; less is a swung or legato note's overhang, and is dropped
    static let lookBackTicks = 128 * SessionTape.ppq    // …and how far back such a note is looked for: 32 bars of 4/4
    static let earlyTicks = SessionTape.ppq / 2         // a note-on the tape marks EARLY this close before a bar line belongs to that bar (the recorder marks none further off)
    static let tempoTicks = SessionTape.ppq / 8         // the tempo of a loop is read this long after its first note: a change ON a bar line is filed a render window late
    static let followTicks = 128 * SessionTape.ppq      // §1.7 FOLLOW: how much is handed over beyond the window. It is asked for afresh at every page turn, so this is how long the main thread may take over one: 25 s at 300 BPM
    static let leadTicks = 4 * SessionTape.ppq          // …and how much before it: the page can turn a moment before the player is there, and what it has left of the last one must not be lost
}

/// §1.7 FOLLOW: what the player is handed of a session it plays through, in beats from the session's start.
struct ReelFollowContent: Equatable {
    /// Struck, and set, when it begins at the window's first bar: what sounds or stands there and began before it. Note-ons and controllers, all on that bar line; `length` is what is left of a note.
    var entry: [ReelLooper.Ev] = []
    /// The session's own events from there on, note-offs first at one instant. A note that began before the window has only its note-off here.
    var stream: [ReelLooper.Ev] = []
}

/// Which outputs each strike on the ALL cable was sent to: the Router sends every note to its output and to ALL, on the output's channel, at one instant, and the tape does not say more. A strike with no twin (two outputs on one channel can
/// hold one key at different times) is put down to every output that plays on its channel.
func reelTagOutputs(_ lists: inout [[ReelLooper.Ev]]) {
    struct Strike: Hashable { var tick: Int, key: Int }
    func strike(_ e: ReelLooper.Ev) -> Strike { Strike(tick: Int((e.beat * Double(SessionTape.ppq)).rounded()), key: Int(e.b0 & 0x0F) << 7 | Int(e.b1)) }
    var twins: [Strike: UInt8] = [:], channels = [UInt8](repeating: 0, count: 16)
    for l in lists { for e in l where e.b0 & 0xF0 == 0x90 && e.cable != FourfoldPorts.all { let bit = UInt8(1) << (e.cable - 1); twins[strike(e), default: 0] |= bit; channels[Int(e.b0 & 0x0F)] |= bit } }
    for l in lists.indices { for i in lists[l].indices where lists[l][i].b0 & 0xF0 == 0x90 && lists[l][i].cable == FourfoldPorts.all { let e = lists[l][i]; lists[l][i].outputs = twins[strike(e)] ?? channels[Int(e.b0 & 0x0F)] } }
}

/// The ALL cable's events with only the outputs in `on`: a strike that is not heard goes, and its end with it, and so do the controllers of a channel on which nothing is heard.
func reelMaster(_ events: [ReelLooper.Ev], heard on: UInt8) -> [ReelLooper.Ev] {
    let all = events.filter { $0.cable == FourfoldPorts.all }
    guard on & 0x0F != 0x0F else { return all }
    var down = Set<Int>(), plays = Set<UInt8>()
    for e in all where e.b0 & 0xF0 == 0x90 && e.heard(on) { plays.insert(e.b0 & 0x0F) }
    return all.filter { e in
        let key = Int(e.b0 & 0x0F) << 7 | Int(e.b1)
        switch e.b0 & 0xF0 {
        case 0x90: if e.heard(on) { down.insert(key); return true }; return false
        case 0x80: return down.remove(key) != nil
        default: return plays.contains(e.b0 & 0x0F)
        }
    }
}

/// The walk that turns records into notes, as a value: `loopContent` runs it over the stretch before the loop (what is still sounding, where the controllers stand) and on through the loop.
struct ReelScan {
    struct Open { var tick: Int, order: Int, late = 0; var vel: UInt8; var early = false; var lane: Int? }  // `late`: how far an early hit was moved on, to sit on its bar line
    struct Built { var key: Int, on: Int, off: Int, order: Int; var vel: UInt8; var early = false; var lane: Int?; var struck: Int }      // `struck`: where on the tape, before it was moved or cut to the loop's start
    let lo: Int                                                                             // the loop's start
    private(set) var built: [Built] = []
    private(set) var standing: [Int: UInt8]                                                 // controllers: their values when the loop starts…
    private(set) var setAtStart = Set<Int>()                                                // …and those it sets on its very first tick
    private var open: [Int: Open] = [:]                                                     // by cable, channel and pitch
    private var newest: [Int: Int] = [:]                                                    // …the last note built on that key
    private(set) var order = 0
    private(set) var strays: [(key: Int, tick: Int)] = []                                   // where a note ends whose note-on lies further back than was read (kept only if `keepsStrays`: FOLLOW has struck those notes, a loop has not)
    private let keepsStrays: Bool
    private var met = Set<Int>()
    private(set) var seen = 0                                                               // the last record there was
    private var stopped = false
    private var stops: [Int] = []                                                           // where the transport stopped, not merely jumped

    /// `standing`: the controllers as they stood where the reading begins.
    init(lo: Int, standing: [Int: UInt8] = [:], keepsStrays: Bool = false) { self.lo = lo; self.standing = standing; self.keepsStrays = keepsStrays }
    /// A downbeat sent early that a stop cut off before its bar line, `line`, came: that bar never began, and what lies there now is another run's.
    func cutOff(_ n: Built, before line: Int) -> Bool { n.early && n.struck < line && stops.contains { $0 >= n.struck && $0 <= line } }

    private mutating func close(_ key: Int, at tick: Int) {
        guard let o = open.removeValue(forKey: key) else { return }                         // a note-off whose note-on is not here
        let end = tick + o.late
        if o.tick < lo, end - lo <= ReelLoopRules.heldTicks { return }                      // over before the loop starts, or as good as
        let on = max(lo, o.tick)
        newest[key] = built.count
        built.append(Built(key: key, on: on, off: max(on + 1, end), order: o.tick < lo ? 0 : o.order, vel: o.vel, early: o.early, lane: o.lane, struck: o.tick - o.late))
    }
    mutating func closeAll(at tick: Int) { for key in open.keys.sorted() { close(key, at: tick) } }

    /// The next record, in time order. `hi`: the loop's end. True: a controller move inside the loop, which goes in as it is.
    mutating func take(_ e: TapeEvent, hi: Int) -> Bool {
        order += 1
        let t = Int(e.tick), key = (e.cable << 4 | Int(e.channel)) << 7 | Int(e.d1)
        defer { seen = max(seen, t) }
        switch e.kind {
        case .segment:                                                                      // a stop ends every note, filed or not; so does a run that begins with no stop before it (the app was killed while playing)
            if e.isSegmentStart { if !stopped { closeAll(at: seen); stops.append(seen) } } else if !e.ringsOn { closeAll(at: t); stops.append(t) }
            stopped = !e.isSegmentStart
            if e.opensSession { standing = [:] }                                            // what an earlier sitting sent is not where this one's stand: its engine never knew of it
        case .control:
            if t < lo { if e.isStanding { standing[key] = e.d2 }; return false }
            if t == lo, e.isStanding { setAtStart.insert(key) }
            return true
        case .note:
            if keepsStrays, met.insert(key).inserted || !e.isOn, open[key] == nil { strays.append((key, t)) }      // (a key's first strike too: it may be a re-strike whose note-off is missing. Letting go of a key that is not down does nothing)
            close(key, at: t)                                                               // its note-off — or a re-strike whose note-off is missing
            guard e.isOn else { break }
            if let i = newest[key], built[i].off > t { built[i].off = t }                   // the one-tick minimum must not run into the next strike (two lanes on one key are filed as on, off, on at one tick)
            if e.isEarly, t >= max(lo, hi - ReelLoopRules.earlyTicks) { break }             // the downbeat of the bar after the loop
            let late = e.isEarly && t < lo && t >= lo - ReelLoopRules.earlyTicks ? lo - t : 0      // …and of the loop's own first bar
            open[key] = Open(tick: t + late, order: order, late: late, vel: e.vel, early: e.isEarly, lane: e.lane)
        default: break
        }
        return false
    }
}

extension SessionTape {
    /// Where the reading for a loop that starts at `lo` begins: as far back as held notes are looked for, and from there to where a stretch of the controller index does, for its controllers.
    private func readsFrom(_ lo: Int) -> (notes: Int, controls: Int, stood: [Int: UInt8]) {
        drain()
        let notes = max(0, lo - ReelLoopRules.lookBackTicks), n = notes / SessionTape.stretchTicks
        return (notes, n * SessionTape.stretchTicks, stood(atStretch: n))
    }
    /// What is in [`lo`, `hi`) ticks. `end`: where its session is over because another begins (`sessionEnd`); there is nothing of this one from there on.
    func loopContent(from lo: Int, to hi: Int, until end: Int = .max) -> ReelLoopContent {
        guard hi > lo, lo >= 0 else { return ReelLoopContent() }
        struct Item { var tick: Int, rank: Int, order: Int; var ev: ReelLooper.Ev }         // at one tick: note-offs, then the controllers' standing values, then the rest as it was played
        var items: [Item] = []
        func beat(_ tick: Int) -> Double { Double(tick - lo) / Double(SessionTape.ppq) }

        let kinds: Set<TapeEvent.Kind> = [.note, .control, .segment], from = readsFrom(lo)
        var scan = ReelScan(lo: lo, standing: from.stood)
        for e in events(from: from.controls, to: min(hi, end), kinds: kinds) where (e.kind != .note || Int(e.tick) >= from.notes) && scan.take(e, hi: hi) {
            let w = e.wire
            items.append(Item(tick: Int(e.tick), rank: 2, order: scan.order, ev: ReelLooper.Ev(beat: beat(Int(e.tick)), cable: UInt8(e.cable), b0: w.status, b1: w.d1, b2: w.d2)))
        }
        scan.closeAll(at: hi >= end ? scan.seen : endTick())                                // (a session that is over was cut off at its last record, not where the next begins)

        var out = ReelLoopContent(span: Double(hi - lo) / Double(SessionTape.ppq))
        var voices = Set<Int>()                                                             // cable and channel of everything that sounds
        for n in scan.built where n.off > n.on && !scan.cutOff(n, before: lo) {
            let cable = n.key >> 11, channel = UInt8((n.key >> 7) & 0x0F), pitch = UInt8(n.key & 0x7F), off = min(n.off, hi)
            voices.insert(n.key >> 7)
            items.append(Item(tick: n.on, rank: 2, order: n.order, ev: ReelLooper.Ev(beat: beat(n.on), cable: UInt8(cable), b0: 0x90 | channel, b1: pitch, b2: n.vel, length: Float(beat(off) - beat(n.on)))))
            items.append(Item(tick: off, rank: 0, order: n.key, ev: ReelLooper.Ev(beat: beat(off), cable: UInt8(cable), b0: 0x80 | channel, b1: pitch, b2: 0)))
            if cable >= 1, cable <= FourfoldPorts.outputCount {
                out.notes.append(ReelNote(output: cable - 1, pitch: pitch, vel: n.vel, start: beat(n.on), end: beat(off), lane: n.lane))
                out.sounding[cable - 1] = true
            }
        }
        for (key, value) in scan.standing where voices.contains(key >> 7) && !scan.setAtStart.contains(key) {
            items.append(Item(tick: lo, rank: 1, order: key, ev: ReelLooper.Ev(beat: 0, cable: UInt8(key >> 11), b0: 0xB0 | UInt8((key >> 7) & 0x0F), b1: UInt8(key & 0x7F), b2: value)))
        }
        items.sort { ($0.tick, $0.rank, $0.order) < ($1.tick, $1.rank, $1.order) }
        var tagged = [items.map { $0.ev }]; reelTagOutputs(&tagged); out.events = tagged[0]
        return out
    }

    /// §1.7 FOLLOW: the session [`first`, `last`) from the window at `page` on, for `reach` ticks, round its end if that goes past it. It is what a loop of the whole session would hold there, note for note: nothing is cut at a window's
    /// edge, only at the session's own ends. A session that is longer than that is read in part, so one of any length costs the same.
    func followContent(first: Int, last: Int, page: Int, reach: Int) -> ReelFollowContent {
        guard first >= 0, page >= first, page < last, reach > 0 else { return ReelFollowContent() }
        struct Item { var tick: Int, rank: Int, order: Int; var ev: ReelLooper.Ev }
        var items: [Item] = [], out = ReelFollowContent(), voices = Set<Int>()
        func beat(_ tick: Int) -> Double { Double(tick - first) / Double(SessionTape.ppq) }
        func on(_ n: ReelScan.Built, at tick: Int, for ticks: Int) -> ReelLooper.Ev { ReelLooper.Ev(beat: beat(tick), cable: UInt8(n.key >> 11), b0: 0x90 | UInt8((n.key >> 7) & 0x0F), b1: UInt8(n.key & 0x7F), b2: n.vel, length: Float(ticks) / Float(SessionTape.ppq)) }
        func off(_ key: Int, at tick: Int) { items.append(Item(tick: tick, rank: 0, order: key, ev: ReelLooper.Ev(beat: beat(tick), cable: UInt8(key >> 11), b0: 0x80 | UInt8((key >> 7) & 0x0F), b1: UInt8(key & 0x7F), b2: 0))) }
        /// The stretch [`a`, `b`): the notes struck in it, the ends of those that began before it, and its controllers. If the window starts in it: what a loop starting there would strike at once.
        func read(_ a: Int, _ b: Int) {
            guard a < b else { return }
            var scan = ReelScan(lo: first, keepsStrays: true)
            for e in events(from: max(first, a - ReelLoopRules.lookBackTicks), to: b, kinds: [.note, .control, .segment]) where scan.take(e, hi: b == last ? last : .max) && Int(e.tick) >= a {
                let w = e.wire
                items.append(Item(tick: Int(e.tick), rank: 2, order: scan.order, ev: ReelLooper.Ev(beat: beat(Int(e.tick)), cable: UInt8(e.cable), b0: w.status, b1: w.d1, b2: w.d2)))
            }
            scan.closeAll(at: min(b, b == last && isOver(at: last) ? scan.seen : endTick()))
            for n in scan.built where n.off > n.on && n.off >= a {
                if n.on >= a { voices.insert(n.key >> 7); items.append(Item(tick: n.on, rank: 2, order: n.order, ev: on(n, at: n.on, for: min(n.off, b) - n.on))) }
                off(n.key, at: min(n.off, b))
            }
            for s in scan.strays where s.tick >= a { off(s.key, at: s.tick) }
            guard page >= a, page < b else { return }
            var last: [Int: Int] = [:]                                                      // where each key was last struck before the window
            for n in scan.built where n.on < page { last[n.key] = max(last[n.key] ?? .min, n.on) }
            for n in scan.built where n.on == last[n.key] && n.on < page && n.on >= page - ReelLoopRules.lookBackTicks && n.off > n.on {      // a held note with more than a 1/16 left of it, no further back than a loop looks; and the window's own first downbeat if that was sent early (whole, moved onto the line)
                let whole = n.early && page - n.on <= ReelLoopRules.earlyTicks && !scan.cutOff(n, before: page)
                guard whole || n.off - page > ReelLoopRules.heldTicks else { continue }
                let left = whole ? min(n.off - n.on, scan.built.filter { $0.key == n.key && $0.on >= page }.map { $0.on - page }.min() ?? .max) : min(n.off, b) - page
                guard left > 0 else { continue }
                voices.insert(n.key >> 7); out.entry.append(on(n, at: page, for: left))
                if whole { off(n.key, at: page + left) }                                    // (a key that is not down when this comes is not let go twice: `ReelWire`)
            }
        }
        // from a little before the window (the page can turn a moment before the player gets there) to `reach` past its start
        let whole = last - first, from = page - ReelLoopRules.leadTicks, to = page + reach
        if to - from >= whole { read(first, last) }
        else if from < first { read(from + whole, last); read(first, to) }
        else { read(from, min(last, to)); read(first, to - whole) }
        let back = readsFrom(page)
        var before = ReelScan(lo: page, standing: page > first && back.controls >= first ? back.stood : [:])      // (what stood before the session is another's)
        for e in events(from: max(first, back.controls), to: page + 1, kinds: [.control, .segment]) { _ = before.take(e, hi: .max) }
        out.entry = before.standing.filter { voices.contains($0.key >> 7) && !before.setAtStart.contains($0.key) }.sorted { $0.key < $1.key }
            .map { ReelLooper.Ev(beat: beat(page), cable: UInt8($0.key >> 11), b0: 0xB0 | UInt8(($0.key >> 7) & 0x0F), b1: UInt8($0.key & 0x7F), b2: $0.value) } + out.entry
        items.sort { ($0.tick, $0.rank, $0.order) < ($1.tick, $1.rank, $1.order) }
        var tagged = [out.entry, items.map { $0.ev }]; reelTagOutputs(&tagged); out.entry = tagged[0]; out.stream = tagged[1]
        return out
    }

    /// §6: the notes just before the loop [`lo`, `hi`) and just after it, up to `reach` ticks off and inside [`first`, `last`), the session it is in — in beats from the loop's start, like the loop's own. Each side is what a loop laid
    /// there would hold, so the rolls have one answer from edge to edge.
    func notesAround(from lo: Int, to hi: Int, reach: Int, first: Int, last: Int) -> [ReelNote] {
        [(max(first, lo - reach), lo), (hi, min(last, hi + reach))].flatMap { a, b -> [ReelNote] in
            let by = Double(a - lo) / Double(SessionTape.ppq)
            return a < b ? loopContent(from: a, to: b).notes.map { var n = $0; n.start += by; n.end += by; return n } : []
        }
    }

    /// §5: one MIDI file per choice, each exactly the loop's length. The master is the ALL output as it was sent — every output on its own channel, one clean stream — not the four outputs merged by hand, and without those that are switched off.
    /// 960 ticks a beat, the tape's own, so nothing is rounded. The tempo is the one the first note was played at: a run that began in mid-bar files its own only there, and before it the tape has the last run's.
    func loopFiles(from lo: Int, to hi: Int, until end: Int = .max, barBeats: Double = 4, choice: ReelExportChoice) -> [(label: String, data: Data)] {
        let c = loopContent(from: lo, to: hi, until: end), first = c.events.first { $0.b0 & 0xF0 == 0x90 }?.beat ?? 0, tempo = bpm(at: lo + Int((first * Double(SessionTape.ppq)).rounded()) + ReelLoopRules.tempoTicks)
        return choice.files(sounding: c.sounding).map { file in
            let cable: UInt8
            switch file { case .master: cable = UInt8(FourfoldPorts.all); case .output(let o): cable = UInt8(FourfoldPorts.cable(output: o)) }
            let events = (file == .master ? reelMaster(c.events, heard: choice.heardMask) : c.events.filter { $0.cable == cable }).map { (beat: $0.beat, b0: $0.b0, b1: $0.b1, b2: $0.b2) }
            return (file.label, MidiFile.encode(events: events, bpm: tempo, ppq: SessionTape.ppq, loopBeats: c.span, signature: MidiFile.signature(barBeats: barBeats)))
        }
    }
}
