//  ReelLooper.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §4): plays a loop of the session tape in place of the live output.
//
//  The main thread can read the tape and the render thread cannot, so the main thread hands over a whole range (`ask`) and the render thread takes it at its next window. Two buffers change places and one atomic word says who may
//  touch the spare one: the render thread never allocates, never copies a range and never waits. From the live engine a loop is COUNTED IN: live goes on until the bar line `reelTakeover` gives, and there the loop starts from its top.
//  While a loop plays the live engine keeps running underneath, unheard and unrecorded, so going back to live is seamless.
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
        held = table(ReelWire.words, 0); live = table(ReelWire.words, 0); liveVel = table(ReelWire.keys, 0); liveSince = table(ReelWire.keys, 0)
        hostControl = table(ReelWire.keys, ReelWire.unset); liveControl = table(ReelWire.keys, ReelWire.unset)
    }
    deinit { held.deallocate(); live.deallocate(); liveVel.deallocate(); liveSince.deallocate(); hostControl.deallocate(); liveControl.deallocate() }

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

    private struct Range { var ev: UnsafeMutablePointer<Ev>?, capacity = 0, count = 0, start = 0.0, span = 4.0, ask = ReelCommand.leave }
    private var now = Range()                           // the render thread's
    private var spare = Range()                         // whoever `gate` says
    private enum Gate { static let free = 0, ready = 1, taking = 2, writing = 3 }
    private let gate = ManagedAtomic<Int>(Gate.free)

    init() {}
    deinit { now.ev?.deallocate(); spare.ev?.deallocate() }

    /// MAIN THREAD. Ask for `c` with a range of the tape: `events` in time order, beats from its start. The newest request wins; one that has not been taken yet is replaced, except that more of the same range (`fill`) keeps what
    /// was asked for with it. False: the render thread is taking the last one at this very moment — ask again.
    func ask(_ c: ReelCommand, _ events: [Ev] = [], start: Double = 0, span: Double = 4) -> Bool {
        var untaken: ReelCommand?
        if gate.compareExchange(expected: Gate.ready, desired: Gate.writing, ordering: .acquiring).exchanged { untaken = spare.ask }
        else if !gate.compareExchange(expected: Gate.free, desired: Gate.writing, ordering: .acquiring).exchanged { return false }
        if events.count > spare.capacity {              // the buffer is this thread's until `gate` says ready: growing it here is what keeps the render thread free of allocation, and a loop free of a size limit
            spare.ev?.deallocate()
            spare.capacity = max(4096, events.count * 3 / 2)
            spare.ev = UnsafeMutablePointer<Ev>.allocate(capacity: spare.capacity)
        }
        var n = 0
        for e in events where e.beat < span - 1e-9 { (spare.ev! + n).initialize(to: e); n += 1 }          // what falls ON the end is note-offs, and the seam lets everything go anyway (`play`)
        spare.count = n; spare.start = start; spare.span = max(1e-3, span)
        switch (c, untaken) {
        case (.fill, let u?): spare.ask = u
        case (.slide, .show?): spare.ask = .show        // it has not started on the range those edges were to slide from
        default: spare.ask = c
        }
        gate.store(Gate.ready, ordering: .releasing)
        return true
    }

    // MARK: what the page may read (any thread)

    struct Report: Equatable { var looping = false, counting = false, start = 0.0, end = 0.0, at = 0.0, startsIn = 0.0 }
    private let stateWord = ManagedAtomic<Int>(0)       // `State`
    private let startWord = ManagedAtomic<UInt64>(0), endWord = ManagedAtomic<UInt64>(0), atWord = ManagedAtomic<UInt64>(0), countWord = ManagedAtomic<UInt64>(0)
    /// `start`/`end`: the range it is looping or counting in to. `at`: where on the tape the loop is playing. All in tape beats, as of the last window. `startsIn`: how many beats were left of the count at that window's end.
    func report() -> Report {
        func d(_ a: ManagedAtomic<UInt64>) -> Double { Double(bitPattern: a.load(ordering: .relaxed)) }
        let s = stateWord.load(ordering: .acquiring)
        return Report(looping: s == State.looping.rawValue, counting: s == State.counting.rawValue, start: d(startWord), end: d(endWord), at: d(atWord), startsIn: d(countWord))
    }

    // MARK: the render thread

    private enum State: Int { case live = 0, counting, looping }
    private var state = State.live
    private var anchor = 0.0                            // the host beat a turn of the loop starts on
    private var playedTo = Double.nan                   // where the last window ended (NaN: this is the first since something changed)
    private var startsAt = 0.0, countedTo = 0.0, countBar = 0.0       // the count: the host beat it ends on, how far it has got, and the bar it was made with
    private var letGo = false                           // the transport is stopped and the loop's notes have been ended
    private static let hair = 1e-6                      // beats. The first window after a change looks this far back, so a downbeat computed a rounding error before it is not missed
    private static let overhang = Double(ReelLoopRules.heldTicks) / Double(SessionTape.ppq)

    var isLooping: Bool { state == .looping }

    private func mod(_ x: Double, _ m: Double) -> Double { let r = x.truncatingRemainder(dividingBy: m); return r < 0 ? r + m : r }
    /// How far into its bar a host beat is. A shade before a bar line is on it.
    private func intoBar(_ w: Window) -> Double { mod(w.beat + 1e-4, max(1e-3, w.barBeats)) - 1e-4 }

    /// Once a window, before the live engine runs: take what was asked for, follow the transport, and say how much of the live engine is heard.
    func begin(_ w: Window, wire: ReelWire) {
        let fromTheTop = take(w, wire)
        if state == .counting, !w.playing { state = .looping; start(at: intoBar(w), w, wire) }           // STOP during the count: the loop is what PLAY starts
        wire.hearing = state == .looping ? ReelHearing(before: .min) : ReelHearing()
        if !w.playing {
            if state == .looping, !letGo { wire.releaseAll(atSample: renderSampleImmediate); letGo = true }
            playedTo = .nan
        } else {
            letGo = false
            if state == .looping {
                switch w.run {
                case .none, .resumed: break                                                              // (stopped and resumed in place: carry on from there)
                case .started: if !fromTheTop { start(at: intoBar(w), w, wire) }                         // PLAY from somewhere else: the loop starts from its top, on the host's bar
                case .jumped:                                                                            // the host cycled or was moved: go on from the nearest place that is on its bars
                    let was = mod((playedTo.isNaN ? w.beat : playedTo) - anchor, now.span), bar = max(1e-3, w.barBeats)
                    let into = intoBar(w), at = into + ((was - into) / bar).rounded() * bar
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
                    state = .looping; anchor = startsAt; playedTo = .nan
                    if left > 0, w.beatsPerSample > 0 { wire.hearing.before = w.sample + Int64((left / w.beatsPerSample).rounded()) } else { wire.hearing.before = .min; start(at: -left, w, wire) }
                }
            }
        }
        publish(w)
    }
    private func countIn(from w: Window) { state = .counting; countBar = max(1e-3, w.barBeats); startsAt = reelTakeover(after: w.beat, barBeats: countBar); countedTo = w.beat }

    /// Play the loop from `at` beats into it, starting with this window: end what the host is holding, and strike what would be sounding there by now — if it has a bar or more to run (a pad, a drone; a shorter note would be a stray
    /// attack off the beat).
    private func start(at: Double, _ w: Window, _ wire: ReelWire) {
        anchor = w.beat - at; playedTo = .nan
        wire.releaseAll(atSample: renderSampleImmediate)
        let into = mod(at, now.span)
        guard w.playing, let ev = now.ev else { return }
        for i in 0..<firstEvent(from: into - ReelLooper.hair) where ev[i].b0 & 0xF0 == 0x90 && ev[i].beat + Double(ev[i].length) >= into + w.barBeats {
            wire.loop(sampleTime: renderSampleImmediate, cable: ev[i].cable, ev[i].b0, ev[i].b1, ev[i].b2)
        }
    }

    /// Take what was asked for, if anything. True: the loop was started from its top, on the host's bar.
    private func take(_ w: Window, _ wire: ReelWire) -> Bool {
        guard gate.compareExchange(expected: Gate.ready, desired: Gate.taking, ordering: .acquiring).exchanged else { return false }
        let was = now
        swap(&now, &spare)
        gate.store(Gate.free, ordering: .releasing)                                                      // (`was` keeps only numbers: its buffer is the main thread's again)
        switch (now.ask, state) {
        case (.leave, _):
            if state == .looping {
                wire.releaseAll(atSample: renderSampleImmediate)
                wire.restoreLive(heldSince: w.playing && w.beatsPerSample > 0 ? w.sample - Int64((w.barBeats / w.beatsPerSample).rounded()) : nil)
            }
            state = .live
        case (.fill, _), (_, .counting): break                                                           // the same loop with more in it; or another one before the count is over: the count goes on
        case (_, .live) where w.playing && w.run != .started && w.run != .resumed: countIn(from: w)
        case (_, .live): state = .looping; start(at: intoBar(w), w, wire); return true                   // picked while stopped, or in the very window PLAY starts: from its top
        case (_, .looping):
            guard w.run != .started else { start(at: intoBar(w), w, wire); return true }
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
        if state == .looping { atWord.store((now.start + (anchor > w.beat ? 0 : mod(w.beat - anchor, now.span))).bitPattern, ordering: .relaxed) }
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
        let from = max(playedTo.isNaN ? w.beat - ReelLooper.hair : playedTo, anchor > w.beat ? anchor : -.infinity)      // `anchor` is ahead only when the loop comes round part way through this window
        playedTo = playedTo.isNaN ? to : max(playedTo, to)
        func sample(_ beat: Double) -> Int64 { w.sample + min(max(0, w.frames - 1), max(0, Int64(((beat - w.beat) / w.beatsPerSample).rounded()))) }
        var k = ((from - anchor) / now.span).rounded(.down)
        while anchor + k * now.span < to {
            let turn = anchor + k * now.span
            if turn >= from { wire.releaseAll(atSample: sample(turn)) }                                   // the seam: nothing rings across it, and the note-offs go out before the first notes of the new turn
            var i = firstEvent(from: from - turn - ReelLooper.hair)
            while i < now.count, let e = now.ev?[i], turn + e.beat < to {
                if turn + e.beat >= from { wire.loop(sampleTime: sample(turn + e.beat), cable: e.cable, e.b0, e.b1, e.b2) }
                i += 1
            }
            k += 1
        }
    }

    /// The engine was reset (the host let go of everything): back to live. A page that is open asks again.
    func reset(wire: ReelWire) {
        if state == .looping { wire.releaseAll(atSample: renderSampleImmediate); wire.restoreLive(heldSince: nil) }
        wire.forgetLive()
        state = .live; playedTo = .nan; stateWord.store(State.live.rawValue, ordering: .releasing)
    }
}
