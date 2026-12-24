//  ReelLooper.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §4): plays a loop of the session tape in place of the live output.
//
//  The main thread can read the tape and the render thread cannot, so the main thread hands over a whole range (`ask`) and the render thread takes it at its next window. Two buffers change places and one atomic word says who may
//  touch the spare one: the render thread never allocates, never copies a range and never waits. From the live engine a loop is COUNTED IN: live goes on until the bar line `reelTakeover` gives, and there the loop starts from its top.
//  While a loop plays the live engine keeps running underneath, unheard and unrecorded, so going back to live is seamless.
//  FOLLOW (REEL PAGE §2, 2026-12-24) is the same player on a longer loop, the whole session, begun at the window: a range says where it begins over (`top`) and how long the window is (`page`), and holds only the stretch ahead, which the
//  main thread hands over again at every page turn. What is different: a move waits for the host's next bar line, and `carry` changes between the two without a break.
//  Position is derived — host beat − `anchor` — never accumulated; `playedTo` only remembers where the last window ended, so two windows share one number for the line between them and nothing on it is played twice or not at all.
//  `ReelWire` is the last stop before the host for both the live engine and the loop: it knows which keys the HOST is holding and where its controllers stand, so every change-over lets go of exactly those keys, with real note-offs, and
//  live finds its controllers where it left them. Foundation + Atomics only, so the unit tests drive it without a Kernel.

import Foundation
import Atomics

/// Everything the host is sent goes through here. As a `MIDIEmitter` it is the LIVE ENGINE's way out; the loop uses `loop(…)`. RENDER THREAD ONLY.
final class ReelWire: MIDIEmitter {
    private let out: MIDIEmitter
    private static let keys = FourfoldPorts.cableCount * 16 * 128, words = keys / 64
    private let held: UnsafeMutablePointer<UInt64>                       // the keys the HOST has down, one bit per cable, channel and pitch
    private let kept: UnsafeMutablePointer<UInt64>                       // …of those, the ones to leave alone (`keep`)
    private let live: UnsafeMutablePointer<UInt64>                       // the keys the LIVE ENGINE has down, whether or not anyone hears it
    private let liveVel: UnsafeMutablePointer<UInt8>                     // …how hard it struck them
    private let liveSince: UnsafeMutablePointer<Int64>                   // …and at which sample
    private static let unset: UInt8 = 0xFF
    private let hostControl: UnsafeMutablePointer<UInt8>                 // where the HOST's controllers stand, by cable, channel and number (`unset`: never sent)
    private let liveControl: UnsafeMutablePointer<UInt8>                 // …and where the LIVE ENGINE has put them. It sends one only when it changes, so nothing else would ever put back what a loop has moved
    private var handedOver = false                                       // has anything of the live engine's ever been kept from the host? Until then this only watches: what the live engine sends is passed on untouched
    /// How much of the live engine is heard. The looper sets it once a window.
    var hearing = ReelHearing()
    private var onset = Double.nan                                       // the host beat the next live note-on is meant for
    func markOnset(_ beat: Double) { onset = beat }

    init(_ out: MIDIEmitter) {
        self.out = out
        func table<T>(_ n: Int, _ v: T) -> UnsafeMutablePointer<T> { let p = UnsafeMutablePointer<T>.allocate(capacity: n); p.initialize(repeating: v, count: n); return p }
        held = table(ReelWire.words, 0); kept = table(ReelWire.words, 0); live = table(ReelWire.words, 0); liveVel = table(ReelWire.keys, 0); liveSince = table(ReelWire.keys, 0)
        hostControl = table(ReelWire.keys, ReelWire.unset); liveControl = table(ReelWire.keys, ReelWire.unset)
    }
    deinit { held.deallocate(); kept.deallocate(); live.deallocate(); liveVel.deallocate(); liveSince.deallocate(); hostControl.deallocate(); liveControl.deallocate() }

    @inline(__always) private func index(_ cable: UInt8, _ b0: UInt8, _ b1: UInt8) -> Int { (Int(cable) * 16 + Int(b0 & 0x0F)) * 128 + Int(b1 & 0x7F) }
    /// What a message is about: a key and whether it goes down, a controller (channel-mode messages, 120 and up, are not one), or neither.
    @inline(__always) private func note(_ cable: UInt8, _ b0: UInt8, _ b2: UInt8) -> Bool? {
        let kind = b0 & 0xF0
        return (kind == 0x90 || kind == 0x80) && Int(cable) < FourfoldPorts.cableCount ? kind == 0x90 && b2 > 0 : nil
    }
    @inline(__always) private func isControl(_ cable: UInt8, _ b0: UInt8, _ b1: UInt8) -> Bool { b0 & 0xF0 == 0xB0 && b1 < 120 && Int(cable) < FourfoldPorts.cableCount }

    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        if let down = note(cable, b0, b2) {
            let k = index(cable, b0, b1)
            if down { live[k >> 6] |= 1 << UInt64(k & 63); liveVel[k] = b2; liveSince[k] = sampleTime } else { live[k >> 6] &= ~(1 << UInt64(k & 63)) }
        } else if isControl(cable, b0, b1) { liveControl[index(cable, b0, b1)] = b2 & 0x7F }
        if hearing.hears(sampleTime, onset: onset) { loop(sampleTime: sampleTime, cable: cable, b0, b1, b2) } else { handedOver = true }      // (a strike that is not heard must not have its end heard either)
        onset = .nan
    }
    func loop(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        if let down = note(cable, b0, b2) {
            let k = index(cable, b0, b1), bit = UInt64(1) << UInt64(k & 63)
            if down { held[k >> 6] |= bit } else {
                if handedOver, held[k >> 6] & bit == 0 { return }       // the end of a note the live engine struck while a loop was playing: the host never heard it start
                held[k >> 6] &= ~bit
            }
        } else if isControl(cable, b0, b1) { hostControl[index(cable, b0, b1)] = b2 & 0x7F }
        out.emit(sampleTime: sampleTime, cable: cable, b0, b1, b2)
    }
    private func eachKey(_ set: UInt64, word w: Int, _ body: (Int) -> Void) { var bits = set; while bits != 0 { body(w * 64 + bits.trailingZeroBitCount); bits &= bits - 1 } }
    private func cable(_ k: Int) -> UInt8 { UInt8(k >> 11) }
    private func status(_ kind: UInt8, _ k: Int) -> UInt8 { kind | UInt8((k >> 7) & 0x0F) }

    /// Let go of every key the host has down.
    func releaseAll(atSample s: Int64) {
        handedOver = true
        for w in 0..<ReelWire.words where held[w] != 0 {
            let set = held[w]
            held[w] = 0
            eachKey(set, word: w) { k in out.emit(sampleTime: s, cable: cable(k), status(0x80, k), UInt8(k & 0x7F), 0) }
        }
    }
    /// LOOP ↔ FOLLOW: `keep` marks the keys that go on sounding, `releaseUnkept` lets go of the rest of what the host has down.
    func keep(_ cable: UInt8, _ b0: UInt8, _ b1: UInt8) { let k = index(cable, b0, b1); kept[k >> 6] |= 1 << UInt64(k & 63) }
    func releaseUnkept(atSample s: Int64) {
        for w in 0..<ReelWire.words {
            let set = held[w] & ~kept[w]
            kept[w] = 0
            guard set != 0 else { continue }
            held[w] &= ~set
            eachKey(set, word: w) { k in out.emit(sampleTime: s, cable: cable(k), status(0x80, k), UInt8(k & 0x7F), 0) }
        }
    }
    /// Back to live. Its controllers go back to where it has them. What it has been holding since `before` or earlier — a drone, a pad — sounds again now, not at its next strike, which may be many bars off, or never (nil: the
    /// transport is stopped, so nothing does).
    func restoreLive(heldSince before: Int64?) {
        for k in 0..<ReelWire.keys where liveControl[k] != ReelWire.unset && liveControl[k] != hostControl[k] {
            loop(sampleTime: renderSampleImmediate, cable: cable(k), status(0xB0, k), UInt8(k & 0x7F), liveControl[k])
        }
        guard let before else { return }
        for w in 0..<ReelWire.words where live[w] & ~held[w] != 0 {
            eachKey(live[w] & ~held[w], word: w) { k in
                if liveSince[k] <= before { loop(sampleTime: renderSampleImmediate, cable: cable(k), status(0x90, k), UInt8(k & 0x7F), liveVel[k]) }
            }
        }
    }
    /// Everything the live engine has standing that the host is hearing: controllers, then keys. The tape files it when it picks up after a loop (`TapeRecorder.stand`).
    func eachStanding(_ body: (_ cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) -> Void) {
        for k in 0..<ReelWire.keys where liveControl[k] != ReelWire.unset { body(cable(k), status(0xB0, k), UInt8(k & 0x7F), liveControl[k]) }
        for w in 0..<ReelWire.words where held[w] & live[w] != 0 { eachKey(held[w] & live[w], word: w) { k in body(cable(k), status(0x90, k), UInt8(k & 0x7F), liveVel[k]) } }
    }
    /// The engine was reset: it has nothing down.
    func forgetLive() { for w in 0..<ReelWire.words { live[w] = 0 } }
}

final class ReelLooper {
    /// A message of the loop; `beat` counts from the loop's start. `length` (note-ons): how long the note lasts.
    struct Ev: Equatable { var beat = 0.0; var cable: UInt8 = 0, b0: UInt8 = 0, b1: UInt8 = 0, b2: UInt8 = 0; var length: Float = 0 }

    /// One render window as the Kernel sees it.
    struct Window {
        var playing = false
        var beat = 0.0, beats = 0.0                     // where it starts on the host's timeline, and how long it is
        var barBeats = 4.0
        var sample: Int64 = 0, frames: Int64 = 0
        var beatsPerSample = 0.0
        var run = TapeRecorder.RunStart.none
    }

    // MARK: the hand-over (main thread → render thread)

    /// `ev`: `count` events of the range, then `entries` that are struck only when it begins over at `top` (`ReelFollowContent.entry`).
    private struct Range { var ev: UnsafeMutablePointer<Ev>?, capacity = 0, count = 0, entries = 0, start = 0.0, span = 4.0, top = 0.0, page = 0.0, ask = ReelCommand.leave }
    private var now = Range()                           // the render thread's
    private var spare = Range()                         // whoever `gate` says
    private enum Gate { static let free = 0, ready = 1, taking = 2, writing = 3 }
    private let gate = ManagedAtomic<Int>(Gate.free)

    init() {}
    deinit { now.ev?.deallocate(); spare.ev?.deallocate() }

    /// MAIN THREAD. Ask for `c` with a range of the tape: `events` in time order, beats from its start. The newest request wins; one that has not been taken yet is replaced, except that more of the same range (`fill`) keeps what
    /// was asked for with it. False: the render thread is taking the last one at this very moment — ask again. FOLLOW: `page` > 0, and `top`, `entry` as in `ReelRange` and `ReelFollowContent`.
    func ask(_ c: ReelCommand, _ events: [Ev] = [], entry: [Ev] = [], start: Double = 0, span: Double = 4, top: Double = 0, page: Double = 0) -> Bool {
        var untaken: ReelCommand?
        if gate.compareExchange(expected: Gate.ready, desired: Gate.writing, ordering: .acquiring).exchanged { untaken = spare.ask }
        else if !gate.compareExchange(expected: Gate.free, desired: Gate.writing, ordering: .acquiring).exchanged { return false }
        if events.count + entry.count > spare.capacity {                                                  // the buffer is this thread's until `gate` says ready: growing it here is what keeps the render thread free of allocation, and a loop free of a size limit
            spare.ev?.deallocate()
            spare.capacity = max(4096, (events.count + entry.count) * 3 / 2)
            spare.ev = UnsafeMutablePointer<Ev>.allocate(capacity: spare.capacity)
        }
        var n = 0
        for e in events where e.beat < span - 1e-9 { (spare.ev! + n).initialize(to: e); n += 1 }          // what falls ON the end is note-offs, and the seam lets everything go anyway (`play`)
        for (i, e) in entry.enumerated() { (spare.ev! + n + i).initialize(to: e) }
        spare.count = n; spare.entries = entry.count; spare.start = start; spare.span = max(1e-3, span); spare.top = top; spare.page = page
        switch (c, untaken) {
        case (.fill, let u?): spare.ask = u
        case (.slide, .show?), (.carry, .show?): spare.ask = .show        // it has not started on the range those edges were to slide from, or playback to carry on in
        default: spare.ask = c
        }
        gate.store(Gate.ready, ordering: .releasing)
        return true
    }

    // MARK: what the page may read (any thread)

    struct Report: Equatable { var looping = false, counting = false, start = 0.0, end = 0.0, at = 0.0, startsIn = 0.0, page: Double?, waiting = false }
    private let stateWord = ManagedAtomic<Int>(0)       // `State`
    private let startWord = ManagedAtomic<UInt64>(0), endWord = ManagedAtomic<UInt64>(0), atWord = ManagedAtomic<UInt64>(0), countWord = ManagedAtomic<UInt64>(0), pageWord = ManagedAtomic<UInt64>(Double.nan.bitPattern)
    /// `start`/`end`: the range it is looping or counting in to. `at`: where on the tape the loop is playing. All in tape beats, as of the last window. `startsIn`: how many beats were left of the count at that window's end.
    /// `page`: FOLLOW — where on the tape the window it is in starts, as of the last window's end (nil: LOOP). `waiting`: the newest request has not been taken yet. (Read first: once it has been, everything below is from after it.)
    func report() -> Report {
        let waiting = gate.load(ordering: .acquiring) != Gate.free
        func d(_ a: ManagedAtomic<UInt64>) -> Double { Double(bitPattern: a.load(ordering: .relaxed)) }
        let s = stateWord.load(ordering: .acquiring)
        let page = d(pageWord)
        return Report(looping: s == State.looping.rawValue, counting: s == State.counting.rawValue, start: d(startWord), end: d(endWord), at: d(atWord), startsIn: d(countWord), page: page.isNaN ? nil : page, waiting: waiting)
    }

    // MARK: the render thread

    private enum State: Int { case live = 0, counting, looping }
    private var state = State.live
    private var anchor = 0.0                            // the host beat a turn of the loop starts on
    private var playedTo = Double.nan                   // where the last window ended (NaN: this is the first since something changed)
    private var startsAt = 0.0, countedTo = 0.0, countBar = 0.0       // the count: the host beat it ends on, how far it has got, and the bar it was made with
    private var letGo = false                           // the transport is stopped and the loop's notes have been ended
    private var taken = false                           // a range changed hands in this window: the spare one is the main thread's once what follows from it has been published
    private var pageAt = 0.0                            // FOLLOW: where the window lies, in beats from the range's start (`reelPageStart`)
    private var entersAt = Double.nan                   // FOLLOW: the host beat in this window at which it takes over from the live engine…
    private var moveLine = Double.nan                   // …and the bar line a move waits for, settled when it is first seen: until then what is playing plays on, and the new range stays in `spare`. A newer move keeps the line
    private var movesAt = Double.nan                    // `moveLine`, in the window it falls in
    private var quietFrom = Double.infinity             // the host beat this window strikes nothing from: a page or a move begins on a line at its very end, and a note ON that line is the next window's, however it was rounded
    private var owesStart = false                       // FOLLOW was put somewhere while the transport was stopped: it begins there with PLAY, and what rings and stands there comes then
    private var wasReset = false                        // the engine was reset: whatever plays on is begun again where it is
    private var stoppedAt = Double.nan                  // the host beat `anchor` was last good for: a stopped host can be moved about, and that is not playback
    private var placed = Double.nan                     // FOLLOW, stopped: where it was put in this window, in beats from the range's start
    private static let hair = 1e-6                      // beats. The first window after a change looks this far back, so a downbeat computed a rounding error before it is not missed
    private static let overhang = Double(ReelLoopRules.heldTicks) / Double(SessionTape.ppq)

    var isLooping: Bool { state == .looping }

    private func mod(_ x: Double, _ m: Double) -> Double { let r = x.truncatingRemainder(dividingBy: m); return r < 0 ? r + m : r }
    /// How far into its bar a host beat is. A shade before a bar line is on it.
    private func intoBar(_ w: Window) -> Double { mod(w.beat + 1e-4, max(1e-3, w.barBeats)) - 1e-4 }

    /// Once a window, before the live engine runs: take what was asked for, follow the transport, and say how much of the live engine is heard.
    func begin(_ w: Window, wire: ReelWire) {
        let fromTheTop = take(w, wire)
        if state == .counting, !w.playing { state = .looping; start(at: now.top + intoBar(w), w, wire) }  // STOP during the count: the loop is what PLAY starts
        wire.hearing = state == .looping ? ReelHearing(before: .min) : ReelHearing()
        if !w.playing {
            if state == .looping, !letGo { wire.releaseAll(atSample: renderSampleImmediate); letGo = true }
            if !playedTo.isNaN { stoppedAt = playedTo; playedTo = .nan }
        } else {
            letGo = false; defer { wasReset = false }
            if state == .looping {
                switch w.run {
                case .none, .resumed:                                                                    // (stopped and resumed in place: carry on from there)
                    if owesStart { start(at: pageAt + intoBar(w), w, wire) } else if wasReset, !fromTheTop { start(at: mod(w.beat - anchor, now.span), w, wire) }
                case .started: if !fromTheTop { start(at: (now.page > 0 ? pageAt : 0) + intoBar(w), w, wire) }      // PLAY from somewhere else: the loop starts from its top, on the host's bar (FOLLOW: from the window's)
                case .jumped:                                                                            // the host cycled or was moved: go on from the nearest place that is on its bars
                    let was = mod((playedTo.isNaN ? w.beat : playedTo) - anchor, now.span), bar = max(1e-3, w.barBeats)
                    let into = intoBar(w), at = into + ((was - into) / bar).rounded() * bar
                    if now.page > 0, at < pageAt - 1e-3, was >= pageAt - 1e-3 { pageAt = max(0, pageAt - now.page) }                                       // (moved back over the window's edge: into the one before, not round the session's end)
                    if abs(at - was) > 1e-3 { start(at: at, w, wire) } else { anchor = w.beat - at; if !playedTo.isNaN { playedTo = anchor + was } }      // a cycle of whole bars: the loop plays straight through it
                }
            } else if state == .counting {
                let bar = max(1e-3, w.barBeats)
                if bar != countBar { countIn(from: w) }                                                   // a new time signature: its own bar line
                else if w.run == .jumped { startsAt = ((w.beat + max(0, startsAt - countedTo)) / bar - 1.0 / 8).rounded(.up) * bar }      // the host cycled or was moved: what was left of the count, to the bar line there
                countedTo = w.beat + w.beats
                let left = startsAt - w.beat
                wire.hearing.untilBeat = startsAt                                                        // (from the first: a strike meant for the loop's downbeat can leave in the window before it)
                if left < w.beats {                                                                       // the count ends in this window: the loop starts
                    state = .looping; anchor = startsAt - now.top; playedTo = .nan; pageAt = now.top
                    if left > 0, w.beatsPerSample > 0 { wire.hearing.before = w.sample + Int64((left / w.beatsPerSample).rounded()); if now.page > 0 { entersAt = startsAt } } else { wire.hearing.before = .min; start(at: now.top - left, w, wire) }
                }
            }
        }
        publish(w)
        if taken { taken = false; gate.store(Gate.free, ordering: .releasing) }                          // (what was swapped out keeps only numbers: its buffer is the main thread's again)
    }
    private func countIn(from w: Window) { state = .counting; countBar = max(1e-3, w.barBeats); startsAt = reelTakeover(after: w.beat, barBeats: countBar); countedTo = w.beat }

    /// Play the loop from `at` beats into it, starting with this window: end what the host is holding, and strike what would be sounding there by now — if it has a bar or more to run (a pad, a drone; a shorter note would be a stray
    /// attack off the beat).
    private func start(at: Double, _ w: Window, _ wire: ReelWire) {
        anchor = w.beat - at; playedTo = .nan
        wire.releaseAll(atSample: renderSampleImmediate)
        let into = mod(at, now.span)
        if now.page > 0, abs(at - now.top) < w.barBeats { pageAt = now.top }
        owesStart = now.page > 0 && !w.playing; placed = into
        if !w.playing { stoppedAt = w.beat }
        guard w.playing, let ev = now.ev else { return }
        let entered = now.page > 0 && abs(pageAt - now.top) < 1e-6 && into > now.top - 1e-3
        if entered { enter(at: into, w, wire) }                                                          // (what began before the window is there: the range's own events of that stretch are not to be struck as well)
        let here = firstEvent(from: into - ReelLooper.hair)
        for i in (entered ? min(here, firstEvent(from: now.top - 1e-4)) : 0)..<here where ev[i].b0 & 0xF0 == 0x90 && ev[i].beat + Double(ev[i].length) >= into + w.barBeats {
            wire.loop(sampleTime: renderSampleImmediate, cable: ev[i].cable, ev[i].b0, ev[i].b1, ev[i].b2)
        }
    }

    /// FOLLOW begins `at` beats into the session, at its window or a little way in: what rings and stands at the window's first bar and began before it. On that bar line everything; past it the notes with a bar or more to run, as `start`
    /// does; and where the controllers stood only within its first bar (further on they have moved, and the stream says where to).
    private func enter(at: Double, sample s: Int64 = renderSampleImmediate, _ w: Window, _ wire: ReelWire) {
        guard let ev = now.ev else { return }
        for i in now.count..<(now.count + now.entries) {
            let e = ev[i], sounds = e.b0 & 0xF0 == 0x90 ? at < now.top + 1e-3 || now.top + Double(e.length) >= at + w.barBeats : at < now.top + w.barBeats
            if sounds { wire.loop(sampleTime: s, cable: e.cable, e.b0, e.b1, e.b2) }
        }
    }
    /// LOOP ↔ FOLLOW: the same place on the tape in another range. What sounds there goes on sounding, what does not is let go, and nothing is struck.
    private func carry(from was: Range, _ w: Window, _ wire: ReelWire) {
        let last = playedTo.isNaN ? stoppedAt : playedTo, here = w.playing && w.run != .jumped || last.isNaN ? w.beat : last      // (moved in this very window, or stopped: from where it was)
        var phase = mod(here - anchor, was.span), turn = here - phase
        if was.span - phase < 1e-4, turn + was.span < playedTo { turn += was.span; phase = here - turn }  // (a hair before the line on which it goes round, and what begins there has been struck: it is past it)
        let at = was.start + phase - now.start
        guard at > -1e-4, at < now.span - 1e-4 else {                                                    // the page turned the moment it was asked to stay, or this is past the last bar recorded: round it goes
            let over = at - now.span
            pageAt = 0
            if over >= 0, over < 0.125, w.playing { wire.releaseAll(atSample: renderSampleImmediate); anchor = w.beat - over; playedTo = anchor }      // (its first notes are a buffer late at most, not lost)
            else { start(at: over >= 0 && over < max(1e-3, w.barBeats) ? over : intoBar(w), w, wire) }
            return
        }
        anchor = here - at; pageAt = now.top; placed = at
        if now.page == 0 { owesStart = false }
        // The line between two windows must fall on the same side of a note in both ranges, or it is struck twice or not at all. If one lies ON it, where that was in the old range says which side
        let tick = (at * Double(SessionTape.ppq)).rounded() / Double(SessionTape.ppq), onTape = now.start + tick - was.start
        if !playedTo.isNaN, abs(at - tick) < 1e-4 { playedTo = anchor + tick + (onTape < was.span - 1e-6 && turn + onTape < playedTo ? 2e-4 : -2e-4) }
        let line = playedTo.isNaN ? at : playedTo - anchor                                               // everything before this has been played
        guard let ev = now.ev else { wire.releaseAll(atSample: renderSampleImmediate); return }
        func rings(_ e: Ev, from: Double) { if e.b0 & 0xF0 == 0x90, from < line, from + Double(e.length) > line - 1e-4 { wire.keep(e.cable, e.b0, e.b1) } }
        for i in 0..<firstEvent(from: line) { rings(ev[i], from: ev[i].beat) }
        for i in now.count..<(now.count + now.entries) { rings(ev[i], from: now.top - 1e-3) }
        wire.releaseUnkept(atSample: renderSampleImmediate)
    }

    /// Take what was asked for, if anything. True: the loop was started from its top, on the host's bar.
    private func take(_ w: Window, _ wire: ReelWire) -> Bool {
        entersAt = .nan; movesAt = .nan; quietFrom = .infinity
        guard gate.compareExchange(expected: Gate.ready, desired: Gate.taking, ordering: .acquiring).exchanged else { if gate.load(ordering: .relaxed) == Gate.free { moveLine = .nan }; return false }
        if spare.page > 0, spare.ask == .show, state == .looping, w.playing, w.beatsPerSample > 0, w.run == .none || w.run == .resumed {      // a move in FOLLOW: on the host's next bar line. (The gate says `taking` for as long as this looks, no longer)
            if !(moveLine > w.beat - 1e-3 && moveLine <= reelNextLine(after: w.beat, barBeats: w.barBeats) + 1e-3) { moveLine = reelNextLine(after: w.beat, barBeats: w.barBeats) }      // (NaN compares false)
            quietFrom = moveLine - 1e-4
            if moveLine < w.beat + w.beats { movesAt = moveLine; moveLine = .nan } else { gate.store(Gate.ready, ordering: .releasing) }
            return false
        }
        moveLine = .nan
        let was = now
        swap(&now, &spare); taken = true
        switch (now.ask, state) {
        case (.leave, _):
            if state == .looping {
                wire.releaseAll(atSample: renderSampleImmediate)
                wire.restoreLive(heldSince: w.playing && w.beatsPerSample > 0 ? w.sample - Int64((w.barBeats / w.beatsPerSample).rounded()) : nil)
            }
            state = .live
        case (.fill, _), (_, .counting): break                                                           // the same loop with more in it; or another one before the count is over: the count goes on
        case (_, .live) where w.playing && w.run != .started && w.run != .resumed: countIn(from: w)
        case (_, .live): state = .looping; start(at: now.top + intoBar(w), w, wire); return true         // picked while stopped, or in the very window PLAY starts: from its top
        case (.carry, .looping) where w.run != .started: carry(from: was, w, wire)
        case (_, .looping):
            guard w.run != .started, now.page == 0 else { start(at: now.top + intoBar(w), w, wire); return true }      // (FOLLOW: stopped, or the host has just moved)
            let phase = mod(w.beat - anchor, was.span)
            guard now.ask == .slide else { start(at: phase, w, wire); break }                            // another loop, at the same place in it
            let at = was.start + phase                                                                   // where on the tape it is
            if at > now.start + ReelLooper.overhang, at < now.start + now.span { anchor = w.beat - (at - now.start) }      // still in the new range, and past any overhang that range leaves out: what rings goes on ringing
            else { start(at: mod(at - now.start, now.span), w, wire) }
        }
        return false
    }

    private func publish(_ w: Window) {
        startWord.store(now.start.bitPattern, ordering: .relaxed); endWord.store((now.start + now.span).bitPattern, ordering: .relaxed)
        if state == .looping, now.page > 0, !w.playing {                                                  // the window, and the line in it, stay where they are until PLAY or a move
            if !placed.isNaN { atWord.store((now.start + placed).bitPattern, ordering: .relaxed) }
        } else if state == .looping {
            let at = !entersAt.isNaN ? now.top : anchor > w.beat ? 0 : mod(w.beat - anchor, now.span)
            if now.page > 0 {                                                                             // (as of this window's END: what is asked for next is taken there, and a page begun in this window has been heard to begin)
                let edge = w.beat + w.beats - 2e-4, x = mod(entersAt.isNaN ? edge - anchor : max(edge - anchor, now.top), now.span)
                pageAt = reelPageStart(from: pageAt, page: now.page, at: x)
                let line = edge + min(pageAt + now.page, now.span) - x                                    // where this page ends
                if line < edge + 4e-4 { quietFrom = min(quietFrom, line - 1e-4) }
            }
            atWord.store((now.start + at).bitPattern, ordering: .relaxed)
        }
        placed = .nan
        pageWord.store((now.page > 0 ? now.start + (state == .looping ? pageAt : now.top) : .nan).bitPattern, ordering: .relaxed)
        if state == .counting { countWord.store(max(0, startsAt - countedTo).bitPattern, ordering: .relaxed) }
        stateWord.store(state.rawValue, ordering: .releasing)
    }

    /// The first event at or after `beat`.
    private func firstEvent(from beat: Double) -> Int {
        guard let ev = now.ev else { return 0 }
        var lo = 0, hi = now.count
        while lo < hi { let mid = (lo + hi) / 2; if ev[mid].beat < beat { lo = mid + 1 } else { hi = mid } }
        return lo
    }

    /// Once a window, after the live engine: the loop's own notes. An event belongs to the window its host beat falls in: [where the last window ended, where this one ends). Two windows share that one number, so nothing on the
    /// line between them is played twice or not at all, however the host rounds; a beat that wobbles back a little waits instead of striking again.
    func play(_ w: Window, wire: ReelWire) {
        guard state == .looping, w.playing, w.beatsPerSample > 0 else { return }
        let to = w.beat + w.beats
        var from = playedTo.isNaN ? w.beat - ReelLooper.hair : playedTo
        if now.page == 0 { from = max(from, anchor > w.beat ? anchor : -.infinity) }                      // `anchor` is ahead only when the loop comes round part way through this window
        if entersAt.isNaN {
            let end = min(movesAt.isNaN ? to : movesAt, quietFrom)
            run(from: from, to: end, seams: from, w, wire)
            guard !movesAt.isNaN else { playedTo = playedTo.isNaN ? end : max(playedTo, end); return }
            swap(&now, &spare); entersAt = max(movesAt, w.beat)                                           // a move in FOLLOW: what was playing has played on up to the bar line, and there the new window begins
        }
        beginOver(on: entersAt, to: to, w, wire); playedTo = to                                           // (and so it does when the count is over)
        if !movesAt.isNaN { publish(w); gate.store(Gate.free, ordering: .releasing) }
    }
    private func sample(_ beat: Double, _ w: Window) -> Int64 { w.sample + min(max(0, w.frames - 1), max(0, Int64(((beat - w.beat) / w.beatsPerSample).rounded()))) }
    /// FOLLOW: from host beat `line`, in this window, the range plays from its window's first bar.
    private func beginOver(on line: Double, to: Double, _ w: Window, _ wire: ReelWire) {
        anchor = line - now.top; pageAt = now.top; owesStart = false
        wire.releaseAll(atSample: sample(line, w)); enter(at: now.top, sample: sample(line, w), w, wire)
        run(from: line - ReelLooper.hair, to: to, seams: line + ReelLooper.hair, w, wire)
    }
    /// The range's events in [`from`, `to`), and the seam of every turn from `seams` on.
    private func run(from: Double, to: Double, seams: Double, _ w: Window, _ wire: ReelWire) {
        func sample(_ beat: Double) -> Int64 { self.sample(beat, w) }
        var k = ((from - anchor) / now.span).rounded(.down)
        while anchor + k * now.span < to {
            let turn = anchor + k * now.span
            if turn >= seams { wire.releaseAll(atSample: sample(turn)) }                                  // the seam: nothing rings across it, and the note-offs go out before the first notes of the new turn
            var i = firstEvent(from: from - turn - ReelLooper.hair)
            while i < now.count, let e = now.ev?[i], turn + e.beat < to {
                if turn + e.beat >= from { wire.loop(sampleTime: sample(turn + e.beat), cable: e.cable, e.b0, e.b1, e.b2) }
                i += 1
            }
            k += 1
        }
    }

    /// The engine was reset: the host lets go of everything. That is not about who has the output, and some hosts do it at every PLAY: a loop goes on from where it is (its pads struck again), a count goes on counting. (Until 2026-12-24 it
    /// went back to live, for the page to ask again: two bars of live were heard and taped while the page said REEL.)
    func reset(wire: ReelWire) {
        if state == .looping { wire.releaseAll(atSample: renderSampleImmediate); wasReset = true }
        wire.forgetLive()
    }
}
