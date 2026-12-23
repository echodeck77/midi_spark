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
    var ringing = false             // still sounding where the tape is being recorded: it has no end yet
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
    static let tempoTicks = SessionTape.ppq / 8         // the tempo of a loop is read this far into it: a change ON its first bar line is filed a render window late
}

/// The walk that turns records into notes, as a value: `loopContent` runs it over the stretch before the loop (what is still sounding, where the controllers stand), keeps that, and carries on through the loop.
struct ReelScan {
    struct Open { var tick: Int, order: Int, late = 0; var vel: UInt8 }                     // `late`: how far an early hit was moved on, to sit on its bar line
    struct Built { var key: Int, on: Int, off: Int, order: Int; var vel: UInt8; var ringing: Bool }
    let lo: Int                                                                             // the loop's start
    private(set) var built: [Built] = []
    private(set) var standing: [Int: UInt8] = [:]                                           // controllers: their values when the loop starts…
    private(set) var setAtStart = Set<Int>()                                                // …and those it sets on its very first tick
    private var open: [Int: Open] = [:]                                                     // by cable, channel and pitch
    private var newest: [Int: Int] = [:]                                                    // …the last note built on that key
    private(set) var order = 0
    private var seen = 0, stopped = false

    init(lo: Int) { self.lo = lo }

    private mutating func close(_ key: Int, at tick: Int, ringing: Bool = false) {
        guard let o = open.removeValue(forKey: key) else { return }                         // a note-off whose note-on is not here
        let end = tick + o.late
        if o.tick < lo, end - lo <= ReelLoopRules.heldTicks { return }                      // over before the loop starts, or as good as
        let on = max(lo, o.tick)
        newest[key] = built.count
        built.append(Built(key: key, on: on, off: max(on + 1, end), order: o.tick < lo ? 0 : o.order, vel: o.vel, ringing: ringing))
    }
    mutating func closeAll(at tick: Int, ringing: Bool = false) { for key in open.keys.sorted() { close(key, at: tick, ringing: ringing) } }

    /// The next record, in time order. `hi`: the loop's end. True: a controller move inside the loop, which goes in as it is.
    mutating func take(_ e: TapeEvent, hi: Int) -> Bool {
        order += 1
        let t = Int(e.tick), key = (e.cable << 4 | Int(e.channel)) << 7 | Int(e.d1)
        defer { seen = max(seen, t) }
        switch e.kind {
        case .segment:                                                                      // a stop ends every note, filed or not; so does a run that begins with no stop before it (the app was killed while playing)
            if e.isSegmentStart { if !stopped { closeAll(at: seen) } } else if !e.ringsOn { closeAll(at: t) }
            stopped = !e.isSegmentStart
        case .control:
            if t < lo { if !e.isPitchBend { standing[key] = e.d2 }; return false }
            if t == lo, !e.isPitchBend { setAtStart.insert(key) }
            return true
        case .note:
            close(key, at: t)                                                               // its note-off — or a re-strike whose note-off is missing
            guard e.isOn else { break }
            if let i = newest[key], built[i].off > t { built[i].off = t }                   // the one-tick minimum must not run into the next strike (two lanes on one key are filed as on, off, on at one tick)
            if e.isEarly, t >= max(lo, hi - ReelLoopRules.earlyTicks) { break }             // the downbeat of the bar after the loop
            let late = e.isEarly && t < lo && t >= lo - ReelLoopRules.earlyTicks ? lo - t : 0      // …and of the loop's own first bar
            open[key] = Open(tick: t + late, order: order, late: late, vel: e.vel)
        default: break
        }
        return false
    }
}

extension SessionTape {
    /// What is in [`lo`, `hi`) ticks. `head`: where the tape is being recorded, if that is known to be later than its last record (a held chord files nothing while it rings).
    func loopContent(from lo: Int, to hi: Int, head: Int = 0) -> ReelLoopContent {
        guard hi > lo, lo >= 0 else { return ReelLoopContent() }
        struct Item { var tick: Int, rank: Int, order: Int; var ev: ReelLooper.Ev }         // at one tick: note-offs, then the controllers' standing values, then the rest as it was played
        var items: [Item] = []
        func beat(_ tick: Int) -> Double { Double(tick - lo) / Double(SessionTape.ppq) }

        let kinds: Set<TapeEvent.Kind> = [.note, .control, .segment], recorded = max(endTick(), head)
        var scan: ReelScan
        if let kept = reelScanCache, kept.lo == lo { scan = kept } else {                   // the 32 bars before the loop: four times an 8-bar loop's own reading, and the page asks four times a second while the live one fills
            scan = ReelScan(lo: lo)
            for e in events(from: max(0, lo - ReelLoopRules.lookBackTicks), to: lo, kinds: kinds) { _ = scan.take(e, hi: hi) }
            if recorded > lo + SessionTape.ppq { reelScanCache = scan }                     // (a beat past it nothing more can arrive there)
        }
        for e in events(from: lo, to: hi, kinds: kinds) where scan.take(e, hi: hi) {
            let w = e.wire
            items.append(Item(tick: Int(e.tick), rank: 2, order: scan.order, ev: ReelLooper.Ev(beat: beat(Int(e.tick)), cable: UInt8(e.cable), b0: w.status, b1: w.d1, b2: w.d2)))
        }
        scan.closeAll(at: recorded, ringing: recorded < hi)

        var out = ReelLoopContent(span: Double(hi - lo) / Double(SessionTape.ppq))
        var voices = Set<Int>()                                                             // cable and channel of everything that sounds
        for n in scan.built where n.off > n.on {
            let cable = n.key >> 11, channel = UInt8((n.key >> 7) & 0x0F), pitch = UInt8(n.key & 0x7F), off = min(n.off, hi)
            voices.insert(n.key >> 7)
            items.append(Item(tick: n.on, rank: 2, order: n.order, ev: ReelLooper.Ev(beat: beat(n.on), cable: UInt8(cable), b0: 0x90 | channel, b1: pitch, b2: n.vel, length: Float(beat(off) - beat(n.on)))))
            items.append(Item(tick: off, rank: 0, order: n.key, ev: ReelLooper.Ev(beat: beat(off), cable: UInt8(cable), b0: 0x80 | channel, b1: pitch, b2: 0)))
            if cable >= 1, cable <= FourfoldPorts.outputCount {
                out.notes.append(ReelNote(output: cable - 1, pitch: pitch, vel: n.vel, start: beat(n.on), end: beat(off), ringing: n.ringing))
                out.sounding[cable - 1] = true
            }
        }
        var standing = scan.standing
        for (key, changes) in controllers where standing[key] == nil {                      // set longer ago than the look-back
            var a = 0, b = changes.count
            while a < b { let mid = (a + b) / 2; if Int(changes[mid].beat) < lo / SessionTape.ppq { a = mid + 1 } else { b = mid } }
            if a > 0 { standing[key] = changes[a - 1].value }
        }
        for (key, value) in standing where voices.contains(key >> 7) && !scan.setAtStart.contains(key) {
            items.append(Item(tick: lo, rank: 1, order: key, ev: ReelLooper.Ev(beat: 0, cable: UInt8(key >> 11), b0: 0xB0 | UInt8((key >> 7) & 0x0F), b1: UInt8(key & 0x7F), b2: value)))
        }
        items.sort { ($0.tick, $0.rank, $0.order) < ($1.tick, $1.rank, $1.order) }
        out.events = items.map { $0.ev }
        return out
    }

    /// §5: one MIDI file per choice, each exactly the loop's length. The master is the ALL output as it was sent — every output on its own channel, one clean stream — not the four outputs merged by hand.
    /// 960 ticks a beat, the tape's own, so nothing is rounded.
    func loopFiles(from lo: Int, to hi: Int, head: Int = 0, barBeats: Double = 4, choice: ReelExportChoice) -> [(label: String, data: Data)] {
        let c = loopContent(from: lo, to: hi, head: head), tempo = bpm(at: lo + ReelLoopRules.tempoTicks)
        return choice.files(sounding: c.sounding).map { file in
            let cable: UInt8
            switch file { case .master: cable = UInt8(FourfoldPorts.all); case .output(let o): cable = UInt8(FourfoldPorts.cable(output: o)) }
            let events = c.events.filter { $0.cable == cable }.map { (beat: $0.beat, b0: $0.b0, b1: $0.b1, b2: $0.b2) }
            return (file.label, MidiFile.encode(events: events, bpm: tempo, ppq: SessionTape.ppq, loopBeats: c.span, signature: MidiFile.signature(barBeats: barBeats)))
        }
    }
}
