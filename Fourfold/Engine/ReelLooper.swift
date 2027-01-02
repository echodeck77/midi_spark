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
    private let heldAt: UnsafeMutablePointer<Int64>                      // …and the stamp of the message that says so (`isLatest`)
    private let kept: UnsafeMutablePointer<UInt64>                       // …of those, the ones to leave alone (`keep`)
    private let live: UnsafeMutablePointer<UInt64>                       // the keys the LIVE ENGINE has down, whether or not anyone hears it
    private let liveVel: UnsafeMutablePointer<UInt8>                     // …how hard it struck them
    private let liveSince: UnsafeMutablePointer<Int64>                   // …and at which sample: the stamp of the last message about the key
    private let stated: UnsafeMutablePointer<UInt64>                     // the controllers `state` has been told of since `beginStating`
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
        held = table(ReelWire.words, 0); kept = table(ReelWire.words, 0); live = table(ReelWire.words, 0); liveVel = table(ReelWire.keys, 0); liveSince = table(ReelWire.keys, .min); heldAt = table(ReelWire.keys, .min); stated = table(ReelWire.words, 0)
        hostControl = table(ReelWire.keys, ReelWire.unset); liveControl = table(ReelWire.keys, ReelWire.unset)
    }
    deinit { held.deallocate(); kept.deallocate(); live.deallocate(); liveVel.deallocate(); liveSince.deallocate(); heldAt.deallocate(); stated.deallocate(); hostControl.deallocate(); liveControl.deallocate() }

    @inline(__always) private func index(_ cable: UInt8, _ b0: UInt8, _ b1: UInt8) -> Int { (Int(cable) * 16 + Int(b0 & 0x0F)) * 128 + Int(b1 & 0x7F) }
    /// What a message is about: a key and whether it goes down, a controller (channel-mode messages, 120 and up, are not one), or neither.
    @inline(__always) private func note(_ cable: UInt8, _ b0: UInt8, _ b2: UInt8) -> Bool? {
        let kind = b0 & 0xF0
        return (kind == 0x90 || kind == 0x80) && Int(cable) < FourfoldPorts.cableCount ? kind == 0x90 && b2 > 0 : nil
    }
    /// Does this message have the last word on its key? What the Router sends within a buffer is not in time order: two lanes on one output can strike a key so that the later strike goes out first, and then the earlier one and its end, stamped
    /// before it. The host goes by the stamps, so what is down there does too. (Review 2026-12-24: going by the order they were sent, the end of the earlier one was taken for the later one's, whose own was then kept from the host.) An immediate
    /// message is about now, whatever was stamped before it.
    @inline(__always) private func isLatest(_ stamp: Int64, _ k: Int, _ last: UnsafeMutablePointer<Int64>) -> Bool {
        if stamp == renderSampleImmediate { return true }
        if stampedBefore(stamp, last[k]) { return false }
        last[k] = stamp
        return true
    }
    @inline(__always) private func isControl(_ cable: UInt8, _ b0: UInt8, _ b1: UInt8) -> Bool { b0 & 0xF0 == 0xB0 && b1 < 120 && Int(cable) < FourfoldPorts.cableCount }

    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        if let down = note(cable, b0, b2) {
            let k = index(cable, b0, b1)
            if isLatest(sampleTime, k, liveSince) { if down { live[k >> 6] |= 1 << UInt64(k & 63); liveVel[k] = b2 } else { live[k >> 6] &= ~(1 << UInt64(k & 63)) } }
        } else if isControl(cable, b0, b1) { liveControl[index(cable, b0, b1)] = b2 & 0x7F }
        if hearing.hears(sampleTime, onset: onset) { loop(sampleTime: sampleTime, cable: cable, b0, b1, b2) } else { handedOver = true }      // (a strike that is not heard must not have its end heard either)
        onset = .nan
    }
    func loop(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        if let down = note(cable, b0, b2) {
            let k = index(cable, b0, b1), bit = UInt64(1) << UInt64(k & 63)
            if isLatest(sampleTime, k, heldAt) {
                if down { held[k >> 6] |= bit } else {
                    if handedOver, held[k >> 6] & bit == 0 { return }   // the end of a note the live engine struck while a loop was playing: the host never heard it start
                    held[k >> 6] &= ~bit
                }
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
            eachKey(set, word: w) { k in letGo(k, s) }
        }
    }
    private func letGo(_ k: Int, _ s: Int64) { if s != renderSampleImmediate { heldAt[k] = max(heldAt[k], s) }; out.emit(sampleTime: s, cable: cable(k), status(0x80, k), UInt8(k & 0x7F), 0) }
    /// Outputs switched off in the reel (`off`, bit 0 = A): let go of what they have down, and on ALL of the same keys, unless one that is still on (`on`) has the same key down there.
    func release(outputs off: UInt8, on: UInt8, atSample s: Int64) {
        let n = ReelWire.words / FourfoldPorts.cableCount                // words a cable
        for i in 0..<n {
            var gone: UInt64 = 0, stays: UInt64 = 0
            for o in 0..<FourfoldPorts.outputCount {
                let w = FourfoldPorts.cable(output: o) * n + i, bit = UInt8(1) << UInt8(o)
                if off & bit != 0 { let set = held[w]; gone |= set; held[w] = 0; eachKey(set, word: w) { k in letGo(k, s) } } else if on & bit != 0 { stays |= held[w] }
            }
            let w = FourfoldPorts.all * n + i, set = held[w] & gone & ~stays
            if set != 0 { handedOver = true; held[w] &= ~set; eachKey(set, word: w) { k in letGo(k, s) } }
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
            eachKey(set, word: w) { k in letGo(k, s) }
        }
    }
    /// Where the controllers stand where a range is entered: told of each move from the last one back, `state` sends the first it hears of every controller, unless the host has it there already.
    func beginStating() { for w in 0..<ReelWire.words { stated[w] = 0 } }
    func state(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        guard isControl(cable, b0, b1) else { return }
        let k = index(cable, b0, b1), bit = UInt64(1) << UInt64(k & 63)
        guard stated[k >> 6] & bit == 0 else { return }
        stated[k >> 6] |= bit
        if hostControl[k] != b2 & 0x7F { loop(sampleTime: sampleTime, cable: cable, b0, b1, b2) }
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
    /// The engine was reset: it has nothing down. The host's sample clock can have started over with it, so the stamps say nothing any more.
    func forgetLive() { for w in 0..<ReelWire.words { live[w] = 0 }; heldAt.update(repeating: .min, count: ReelWire.keys); liveSince.update(repeating: .min, count: ReelWire.keys) }
}
/// Is `stamp` earlier than `last`, within what one buffer can put out of order? (Further back the host's sample clock has started over, and it is not earlier at all.)
@inline(__always) func stampedBefore(_ stamp: Int64, _ last: Int64) -> Bool { stamp < last && last &- stamp < 1 << 15 }

final class ReelLooper {
    /// A message of the loop; `beat` counts from the loop's start. `length` (note-ons): how long the note lasts. `outputs` (note-ons on ALL): the outputs it was sent to, bit 0 = A (`reelTagOutputs`); 0: nobody knows.
    struct Ev: Equatable {
        var beat = 0.0; var cable: UInt8 = 0, b0: UInt8 = 0, b1: UInt8 = 0, b2: UInt8 = 0; var length: Float = 0; var outputs: UInt8 = 0
        /// Is it heard with these outputs on? Only a strike can be silent: an end does no harm, and the controllers go on, so they stand where they should when the output comes back.
        func heard(_ on: UInt8) -> Bool {
            guard b0 & 0xF0 == 0x90 else { return true }
            let of = cable == FourfoldPorts.all ? outputs : UInt8(1) << (cable &- 1)
            return of == 0 || of & on != 0
        }
    }

    /// One render window as the Kernel sees it.
    struct Window {
        var playing = false
        var beat = 0.0, beats = 0.0                     // where it starts on the host's timeline, and how long it is
        var barBeats = 4.0
        var sample: Int64 = 0, frames: Int64 = 0
        var beatsPerSample = 0.0
        var run = TapeRecorder.RunStart.none
        var running = false                             // the live engine plays: with the host, or on its own clock while that is stopped (KEEP PLAYING)
    }

    // MARK: the hand-over (main thread → render thread)

    /// `ev`: `count` events of the range, then `entries` that are struck only when it begins over at `top` (`ReelFollowContent.entry`).
    /// `marks` (§4.10): for every `markEvery`th event, the earlier ones that still matter there: the strikes that ring on past it, and the last move of each controller. `marks[k]` is where mark k's list begins in it, and ends where mark k + 1's
    /// does; each is in the order of the events. Made on the main thread, so that the render thread walks back over one stretch and one list, however long the range is.
    private struct Range { var ev: UnsafeMutablePointer<Ev>?, capacity = 0, count = 0, entries = 0, marks: UnsafeMutablePointer<Int32>?, marksCapacity = 0, start = 0.0, span = 4.0, top = 0.0, page = 0.0, ask = ReelCommand.leave }
    private let markEvery: Int
    private var now = Range()                           // the render thread's
    private var spare = Range()                         // whoever `gate` says
    private enum Gate { static let free = 0, ready = 1, taking = 2, writing = 3 }
    private let gate = ManagedAtomic<Int>(Gate.free)

    /// `markEvery`: another number is for the tests.
    init(markEvery: Int = 4096) { self.markEvery = markEvery }
    deinit { now.ev?.deallocate(); spare.ev?.deallocate(); now.marks?.deallocate(); spare.marks?.deallocate() }

    /// MAIN THREAD. Ask for `c` with a range of the tape: `events` in time order, beats from its start. The newest request wins; one that has not been taken yet is replaced, except that more of the same range (`fill`) keeps what
    /// was asked for with it. False: the render thread is taking the last one at this very moment — ask again. FOLLOW: `page` > 0, and `top`, `entry` as in `ReelRange` and `ReelFollowContent`.
    func ask(_ c: ReelCommand, _ events: [Ev] = [], entry: [Ev] = [], start: Double = 0, span: Double = 4, top: Double = 0, page: Double = 0) -> Bool {
        var untaken: ReelCommand?
        if gate.compareExchange(expected: Gate.ready, desired: Gate.writing, ordering: .acquiring).exchanged { untaken = spare.ask }
        else if !gate.compareExchange(expected: Gate.free, desired: Gate.writing, ordering: .acquiring).exchanged { return false }
        if events.count + entry.count > spare.capacity || spare.capacity > ReelLooper.large && events.count + entry.count < spare.capacity / 8 {                                                  // the buffer is this thread's until `gate` says ready: growing it here is what keeps the render thread free of allocation, and a loop free of a size limit
            spare.ev?.deallocate()
            spare.capacity = max(4096, (events.count + entry.count) * 3 / 2)
            spare.ev = UnsafeMutablePointer<Ev>.allocate(capacity: spare.capacity)
        }
        var n = 0
        for e in events where e.beat < span - 1e-9 { (spare.ev! + n).initialize(to: e); n += 1 }          // what falls ON the end is note-offs, and the seam lets everything go anyway (`play`)
        for (i, e) in entry.enumerated() { (spare.ev! + n + i).initialize(to: e) }
        mark(&spare, n)
        spare.count = n; spare.entries = entry.count; spare.start = start; spare.span = max(1e-3, span); spare.top = top; spare.page = page
        switch (c, untaken) {
        case (.fill, let u?): spare.ask = u
        case (.slide, .show?), (.carry, .show?): spare.ask = .show        // it has not started on the range those edges were to slide from, or playback to carry on in
        default: spare.ask = c
        }
        gate.store(Gate.ready, ordering: .releasing)
        return true
    }

    private static let large = 1 << 16                  // events: a buffer bigger than this is not kept for a range that needs an eighth of it
    private func mark(_ r: inout Range, _ n: Int) {
        let every = markEvery
        guard n > every, let ev = r.ev else { return }                                                   // (one stretch: nothing is before it)
        let count = (n - 1) / every + 1
        var at = [Int32](repeating: 0, count: count + 1), list: [Int32] = [], ringing: [Int32] = [], moved = [Int32](repeating: -1, count: (FourfoldPorts.outputCount + 1) << 11), keys: [Int] = []
        for i in 0..<n {
            if i % every == 0 {
                let beat = ev[i].beat - 1e-3
                ringing.removeAll { ev[Int($0)].beat + Double(ev[Int($0)].length) < beat }
                at[i / every] = Int32(list.count); list += (ringing + keys.map { moved[$0] }).sorted()
            }
            switch ev[i].b0 & 0xF0 {
            case 0x90: ringing.append(Int32(i))
            case 0xB0: let k = Int(ev[i].cable) << 11 | Int(ev[i].b0 & 0x0F) << 7 | Int(ev[i].b1 & 0x7F); if moved.indices.contains(k) { if moved[k] < 0 { keys.append(k) }; moved[k] = Int32(i) }
            default: break
            }
        }
        at[count] = Int32(list.count)
        let need = count + 1 + list.count
        if need > r.marksCapacity || r.marksCapacity > ReelLooper.large && need < r.marksCapacity / 8 { r.marks?.deallocate(); r.marksCapacity = need * 3 / 2; r.marks = .allocate(capacity: r.marksCapacity) }
        for (i, a) in at.enumerated() { (r.marks! + i).initialize(to: a + Int32(count + 1)) }
        for (i, a) in list.enumerated() { (r.marks! + count + 1 + i).initialize(to: a) }
    }
    /// MAIN THREAD, once the page has closed: a long loop's buffers are not kept. (The render thread has the other one, which by then holds nothing.)
    func tidy() {
        guard gate.compareExchange(expected: Gate.free, desired: Gate.writing, ordering: .acquiring).exchanged else { return }
        if spare.capacity > ReelLooper.large { spare.ev?.deallocate(); spare.marks?.deallocate(); spare = Range() }
        gate.store(Gate.free, ordering: .releasing)
    }
    /// Where the walk back from event `hi` to event `from` stops, and the list that stands for what is before that. Every event left out is over by the event before `hi`, or moved a controller that has been moved since.
    private func back(from hi: Int, to from: Int) -> (stop: Int, list: Marked) {
        let k = hi > 0 ? (hi - 1) / markEvery : 0, stop = k * markEvery
        guard k > 0, stop > from, let m = now.marks else { return (from, Marked(start: nil, count: 0)) }
        return (stop, Marked(start: m + Int(m[k]), count: Int(m[k + 1] - m[k])))
    }
    private typealias Marked = UnsafeBufferPointer<Int32>

    /// MAIN THREAD. The outputs the reel is heard on, bit 0 = A. The live engine is not touched by it.
    func setHeard(_ outputs: UInt8) { heardWord.store(Int(outputs), ordering: .relaxed) }
    private let heardWord = ManagedAtomic<Int>(0x0F)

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

    private var heard: UInt8 = 0x0F                     // `heardWord`, as of this window
    /// EMITTER TOGGLES (2027-01-02): a Controller's cue waits for a bar line: the outputs heard from it on, the line, and where an output that goes out is let go, just before it. An event belongs to the side of the line its own beat is on.
    private var heardAfter: UInt8 = 0x0F, heardLine = Double.infinity, heardEnd = Double.infinity, letGoDone = false
    /// (The tape rounds to a tick: a strike on the line can stand one before it.)
    private static let lineSlack = 1.5 / Double(SessionTape.ppq)
    private func heard(at beat: Double) -> UInt8 {
        guard heardLine < .infinity, beat >= min(heardEnd, heardLine - ReelLooper.lineSlack) else { return heard }
        return beat >= heardLine - ReelLooper.lineSlack ? heardAfter : heard & heardAfter
    }
    /// Before anything at `beat` is played: what goes out on the cue's line lets go of its notes.
    private func letGoForLine(before beat: Double, _ w: Window, _ wire: ReelWire) {
        guard !letGoDone, beat >= heardEnd else { return }
        letGoDone = true
        if heard & ~heardAfter != 0 { wire.release(outputs: heard & ~heardAfter, on: heard & heardAfter, atSample: sample(heardEnd, w)) }
    }
    private enum State: Int { case live = 0, counting, looping }
    private var state = State.live
    private var anchor = 0.0                            // the host beat a turn of the loop starts on
    private var playedTo = Double.nan                   // where the last window ended (NaN: this is the first since something changed)
    private var startsAt = 0.0, countedTo = 0.0, countBar = 0.0       // the count: the host beat it ends on, how far it has got, and the bar it was made with
    private var countedFrom = 0.0, counted = 0.0        // …where it began or the host last moved, and how much had been counted by then
    private var laidOn = 0.0                            // the bar the range was last laid on the host's timeline by (`onBars`)
    private var letGo = false                           // the transport is stopped and the loop's notes have been ended
    private var taken = false                           // a range changed hands in this window: the spare one is the main thread's once what follows from it has been published
    private var pageAt = 0.0                            // FOLLOW: where the window lies, in beats from the range's start (`reelPageStart`)
    private var entersAt = Double.nan                   // FOLLOW: the host beat in this window at which it takes over from the live engine…
    private var moveLine = Double.nan                   // …and the bar line a move waits for, settled when it is first seen: until then what is playing plays on, and the new range stays in `spare`. A newer move keeps the line
    private var movesAt = Double.nan                    // `moveLine`, in the window it falls in
    private var quietFrom = Double.infinity             // the host beat this window strikes nothing from: a page or a move begins on a line at its very end, and a note ON that line is the next window's, however it was rounded
    private var owesStart = false                       // it was put somewhere while the transport was stopped: it begins there with PLAY, and what rings and stands there comes then
    private var owesControl = false                     // The range has more in it than it had (`fill`), perhaps an output whose controllers were never put where they stand; or FOLLOW was entered before the window it was handed, so where some controllers stand there was not in it. It is known once playback is inside one: that very one, or the one the page turns back to
    private var wasReset = false                        // the engine was reset: whatever plays on is begun again where it is
    private var stoppedAt = Double.nan                  // the host beat `anchor` was last good for: a stopped host can be moved about, and that is not playback
    private var placed = Double.nan                     // FOLLOW, stopped: where it was put in this window, in beats from the range's start
    private static let hair = 1e-6                      // beats. The first window after a change looks this far back, so a downbeat computed a rounding error before it is not missed
    private static let overhang = Double(ReelLoopRules.heldTicks) / Double(SessionTape.ppq)

    var isLooping: Bool { state == .looping }

    private func mod(_ x: Double, _ m: Double) -> Double { let r = x.truncatingRemainder(dividingBy: m); return r < 0 ? r + m : r }
    /// How far into its bar a host beat is. A shade before a bar line is on it.
    private func intoBar(_ w: Window) -> Double { mod(w.beat + 1e-4, max(1e-3, w.barBeats)) - 1e-4 }
    /// The place nearest to `at` beats into the range that is on the host's bars.
    private func nearest(_ at: Double, _ w: Window) -> Double { let bar = max(1e-3, w.barBeats), into = intoBar(w); return into + ((at - into) / bar).rounded() * bar }
    /// Playback goes on under another anchor. What lies before `playedTo` has been played, and a note ON that line has to stay on the side of it that it was on, whatever rounding makes of the new sum: else it is struck twice, or not at all.
    /// `at`: the line's place in the range now; `was`: the host beat on which the range's start used to fall; `known`: false if that place was not in what was played.
    private func keepLine(at: Double, was: Double, known: Bool = true) {
        guard !playedTo.isNaN else { return }
        let tick = (at * Double(SessionTape.ppq)).rounded() / Double(SessionTape.ppq), played = known && was + tick < playedTo
        playedTo = anchor + at
        if abs(at - tick) < 1e-4, (anchor + tick < playedTo) != played { playedTo = anchor + tick + (played ? ReelLooper.hair : -ReelLooper.hair) }
    }
    /// `at`, or after a new time signature the nearest place on the new bars. (Asked where a range changes hands: the page measures its window again, and until then the old one plays on.)
    private func onBars(_ at: Double, _ w: Window) -> Double {
        guard w.playing, abs(w.barBeats - laidOn) > 1e-9 else { return at }
        laidOn = w.barBeats
        let n = nearest(at, w); return abs(n - at) > 1e-3 ? n : at
    }

    /// Once a window, before the live engine runs: take what was asked for, follow the transport, and say how much of the live engine is heard.
    /// `shut`: the outputs a Controller has put out (EMITTER TOGGLES, 2027-01-02), and those it will have from a bar line on: a loop is not heard on them either.
    func begin(_ w: Window, wire: ReelWire, shut: ReelShut = ReelShut()) {
        let all = UInt8(truncatingIfNeeded: heardWord.load(ordering: .relaxed)), on = all & ~shut.out
        heardAfter = all & ~shut.after; heardLine = shut.line; heardEnd = shut.end; letGoDone = false
        if on != heard {                                                                                 // one switched off ends at once; one switched on comes in with its next strike
            if state == .looping, heard & ~on != 0 { wire.release(outputs: heard & ~on, on: on, atSample: renderSampleImmediate) }
            heard = on
        }
        let fromTheTop = take(w, wire)
        if state == .counting, !w.playing { state = .looping; laidOn = countBar; start(at: now.top + intoBar(w), w, wire) }  // STOP during the count: the loop is what PLAY starts
        wire.hearing = state == .looping ? ReelHearing(before: .min) : ReelHearing()
        if !w.playing {
            if state == .looping, !letGo { wire.releaseAll(atSample: renderSampleImmediate); letGo = true }
            if !playedTo.isNaN { stoppedAt = playedTo; playedTo = .nan }
        } else {
            letGo = false; defer { wasReset = false }
            if state == .looping {
                switch w.run {
                case .none, .resumed:                                                                    // (stopped and resumed in place: carry on from there)
                    let at = mod(w.beat - anchor, now.span)
                    if owesStart, now.page > 0 { start(at: pageAt + intoBar(w), w, wire) } else if owesStart || wasReset, !fromTheTop { start(at: at, w, wire) }
                    else if owesControl, at > now.top - 1e-3 { control(upTo: firstEvent(from: at - ReelLooper.hair), at: at, wire) }
                case .started: laidOn = w.barBeats; if !fromTheTop { start(at: (now.page > 0 ? pageAt : 0) + intoBar(w), w, wire) }      // PLAY from somewhere else: the loop starts from its top, on the host's bar (FOLLOW: from the window's)
                case .jumped:                                                                            // the host cycled or was moved: go on from the nearest place that is on its bars
                    laidOn = w.barBeats
                    let was = mod((playedTo.isNaN ? w.beat : playedTo) - anchor, now.span), near = nearest(was, w), at = now.page == 0 && near < -1e-3 ? near + now.span : near      // (LOOP: a little before its top is the end of it)
                    if now.page > 0, at < pageAt - 1e-3, was >= pageAt - 1e-3 { pageAt = max(0, pageAt - now.page) }                                       // (moved back over the window's edge: into the one before, not round the session's end)
                    if abs(at - was) > 1e-3 { start(at: at, w, wire) } else {                             // a cycle of whole bars: the loop plays straight through it
                        let turn = anchor + (((playedTo.isNaN ? w.beat : playedTo) - anchor) / now.span).rounded(.down) * now.span
                        anchor = w.beat - at; keepLine(at: was, was: turn)
                    }
                }
            } else if state == .counting {
                let bar = max(1e-3, w.barBeats)
                if bar != countBar { countIn(from: w) }                                                   // a new time signature: its own bar line
                else if w.run == .jumped {                                                                // the host cycled or was moved: what was left of the count, to the bar line there
                    counted += countedTo - countedFrom; countedFrom = w.beat
                    startsAt = counted < 2 * bar ? ((w.beat + max(0, startsAt - countedTo)) / bar - 1.0 / 8).rounded(.up) * bar : w.beat - intoBar(w)      // (one that cycles less than a bar may never come to it. No count is as long as two bars: then it starts where the host is in its bar)
                }
                countedTo = w.beat + w.beats
                let left = startsAt - w.beat
                wire.hearing.untilBeat = startsAt                                                        // (from the first: a strike meant for the loop's downbeat can leave in the window before it)
                if left < w.beats {                                                                       // the count ends in this window: the loop starts
                    state = .looping; anchor = startsAt - now.top; playedTo = .nan; pageAt = now.top; owesStart = false; laidOn = bar
                    if left > 0, w.beatsPerSample > 0 { wire.hearing.before = w.sample + Int64((left / w.beatsPerSample).rounded()); if now.page > 0 { entersAt = startsAt } } else { wire.hearing.before = .min; start(at: now.top - left, w, wire) }
                }
            }
        }
        publish(w)
        if taken { taken = false; gate.store(Gate.free, ordering: .releasing) }                          // (what was swapped out keeps only numbers: its buffer is the main thread's again)
    }
    private func countIn(from w: Window) { state = .counting; countBar = max(1e-3, w.barBeats); startsAt = reelTakeover(after: w.beat, barBeats: countBar); countedTo = w.beat; countedFrom = w.beat; counted = 0 }

    /// Play the loop from `at` beats into it, starting with this window: end what the host is holding, put its controllers where they stand there, and strike what would be sounding by now — if it has a bar or more to run (a pad, a drone;
    /// a shorter note would be a stray attack off the beat).
    private func start(at: Double, _ w: Window, _ wire: ReelWire) {
        anchor = w.beat - at; playedTo = .nan
        wire.releaseAll(atSample: renderSampleImmediate)
        let into = mod(at, now.span)
        if now.page > 0, abs(at - now.top) < w.barBeats { pageAt = now.top }
        owesStart = !w.playing; placed = into
        if !w.playing { stoppedAt = w.beat }
        guard w.playing, let ev = now.ev else { return }
        let entered = now.page > 0 && abs(pageAt - now.top) < 1e-6 && into > now.top - 1e-3
        let here = firstEvent(from: into - ReelLooper.hair)
        control(upTo: here, at: into, wire)
        if entered { enter(at: into, on: heard(at: w.beat), w, wire) }                                                          // (what began before the window is there: the range's own events of that stretch are not to be struck as well)
        let from = entered ? min(here, firstEvent(from: now.top - 1e-4)) : 0, b = back(from: here, to: from)
        func strike(_ i: Int) {
            if ev[i].b0 & 0xF0 == 0x90, ev[i].heard(heard(at: w.beat)), ev[i].beat + Double(ev[i].length) >= into + w.barBeats { wire.loop(sampleTime: renderSampleImmediate, cable: ev[i].cable, ev[i].b0, ev[i].b1, ev[i].b2) }
        }
        for i in b.list where i >= from { strike(Int(i)) }
        for i in b.stop..<here { strike(i) }
    }

    /// Where the controllers stand `at` beats in, `here` being the first event from there on: each as the range last moved it before that. FOLLOW holds the session in part: from its window on it is what stood there and what has moved since;
    /// before the window, only what moves in the stretch it has.
    private func control(upTo here: Int, at: Double, sample s: Int64 = renderSampleImmediate, _ wire: ReelWire) {
        guard let ev = now.ev else { return }
        let inWindow = now.page > 0 && at > now.top - 1e-3, lead = Double(ReelLoopRules.leadTicks) / Double(SessionTape.ppq)
        let from = now.page == 0 ? 0 : inWindow ? firstEvent(from: now.top - 1e-4) : at > now.top - lead ? firstEvent(from: now.top - lead) : 0
        wire.beginStating()
        let b = back(from: here, to: from)
        func state(_ i: Int) { if ev[i].b0 & 0xF0 == 0xB0 { wire.state(sampleTime: s, cable: ev[i].cable, ev[i].b0, ev[i].b1, ev[i].b2) } }
        for i in stride(from: here - 1, through: b.stop, by: -1) { state(i) }
        for n in stride(from: b.list.count - 1, through: 0, by: -1) where b.list[n] >= from { state(Int(b.list[n])) }
        if inWindow { for i in now.count..<(now.count + now.entries) { wire.state(sampleTime: s, cable: ev[i].cable, ev[i].b0, ev[i].b1, ev[i].b2) } }
        owesControl = now.page > 0 && !inWindow
    }
    /// FOLLOW begins `at` beats into the session, at its window or a little way in: the notes that ring at the window's first bar and began before it. On that bar line all of them; past it those with a bar or more to run, as `start` does.
    private func enter(at: Double, sample s: Int64 = renderSampleImmediate, on: UInt8, _ w: Window, _ wire: ReelWire) {
        guard let ev = now.ev else { return }
        for i in now.count..<(now.count + now.entries) {
            let e = ev[i]
            if e.b0 & 0xF0 == 0x90, e.heard(on), at < now.top + 1e-3 || now.top + Double(e.length) >= at + w.barBeats { wire.loop(sampleTime: s, cable: e.cable, e.b0, e.b1, e.b2) }
        }
    }
    /// What sounds goes on sounding if the range has it sounding at `line` too; what does not is let go; nothing is struck.
    private func letGoOfTheRest(at line: Double, _ wire: ReelWire) {
        guard let ev = now.ev else { wire.releaseAll(atSample: renderSampleImmediate); return }
        func rings(_ e: Ev, from: Double) { if e.b0 & 0xF0 == 0x90, e.heard(heard), from < line, from + Double(e.length) > line - 1e-4 { wire.keep(e.cable, e.b0, e.b1) } }
        let here = firstEvent(from: line), b = back(from: here, to: 0)
        for i in b.list { rings(ev[Int(i)], from: ev[Int(i)].beat) }
        for i in b.stop..<here { rings(ev[i], from: ev[i].beat) }
        for i in now.count..<(now.count + now.entries) { rings(ev[i], from: now.top - 1e-3) }
        wire.releaseUnkept(atSample: renderSampleImmediate)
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
        // The line between two windows must fall on the same side of a note in both ranges, or it is struck twice or not at all. If one lies ON it, where that was in the old range says which side
        let tick = (at * Double(SessionTape.ppq)).rounded() / Double(SessionTape.ppq), onTape = now.start + tick - was.start
        if !playedTo.isNaN, abs(at - tick) < 1e-4 { playedTo = anchor + tick + (onTape < was.span - 1e-6 && turn + onTape < playedTo ? 2e-4 : -2e-4) }
        let put = onBars(at, w)
        if put != at { start(at: mod(put, now.span), w, wire); return }                                  // (a new time signature)
        goOn(at: playedTo.isNaN ? at : playedTo - anchor, w, wire)                                       // (everything before that has been played)
    }
    /// The same place in another range: what rings there too rings on, and the controllers are put where they stand. (A range has only those of what plays in it: an output that comes into it brings its own. Until the review of 2027-01-02
    /// they came with the next turn, in FOLLOW never, and its notes had the live engine's filter.)
    private func goOn(at line: Double, _ w: Window, _ wire: ReelWire) {
        letGoOfTheRest(at: line, wire)
        if w.playing { control(upTo: firstEvent(from: line), at: line, wire) } else { owesControl = true }      // (stopped: nothing is sent until PLAY, as `start` has it)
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
                wire.restoreLive(heldSince: w.running && w.beatsPerSample > 0 ? w.sample - Int64((w.barBeats / w.beatsPerSample).rounded()) : nil)
            }
            state = .live; owesStart = false; owesControl = false; wasReset = false
        case (.fill, .looping): owesControl = true
        case (.fill, _), (_, .counting): break                                                           // the same loop with more in it; or another one before the count is over: the count goes on
        case (_, .live) where w.playing && w.run != .started && w.run != .resumed: countIn(from: w)
        case (_, .live): state = .looping; laidOn = w.barBeats; start(at: now.top + intoBar(w), w, wire); return true         // picked while stopped, or in the very window PLAY starts: from its top
        case (.carry, .looping) where w.run != .started: carry(from: was, w, wire)
        case (_, .looping):
            guard w.run != .started, now.page == 0, now.ask != .show || w.playing && w.run != .resumed else { laidOn = w.barBeats; start(at: now.top + intoBar(w), w, wire); return true }      // picked while stopped: PLAY starts it from its top. (FOLLOW: or the host has just moved)
            let phase = mod(w.beat - anchor, was.span)
            guard now.ask == .slide else { start(at: mod(onBars(phase, w), now.span), w, wire); break }  // another loop, at the same place in it
            let at = was.start + phase - now.start, put = onBars(at, w)                                  // the same place on the tape
            if put == at, at < now.span, at > ReelLooper.overhang || was.start == now.start && was.span == now.span {      // still in the new range, and past any overhang that range leaves out: what rings goes on ringing, if it does there
                let turn = anchor + ((w.beat - anchor) / was.span).rounded(.down) * was.span + now.start - was.start, line = playedTo.isNaN ? at : at + playedTo - w.beat
                anchor = w.beat - at; keepLine(at: line, was: turn, known: line + now.start - was.start > -1e-4 && line + now.start - was.start < was.span + 1e-4); goOn(at: playedTo.isNaN ? at : playedTo - anchor, w, wire)
            } else { start(at: mod(put, now.span), w, wire) }
        }
        return false
    }

    private func publish(_ w: Window) {
        startWord.store(now.start.bitPattern, ordering: .relaxed); endWord.store((now.start + now.span).bitPattern, ordering: .relaxed)
        if state == .looping, now.page > 0, !w.playing {                                                  // the window, and the line in it, stay where they are until PLAY or a move
            if !placed.isNaN { atWord.store((now.start + placed).bitPattern, ordering: .relaxed) }
        } else if state == .looping {
            let early = anchor - w.beat                                                                   // LOOP: it comes round part way through this window. FOLLOW: by more than a hair, the host has moved to before the session's start, which is its end
            let at = !entersAt.isNaN ? now.top : early > 0 && (now.page == 0 || early < 1e-3) ? 0 : mod(-early, now.span)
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
        defer { if heardLine <= to { heard = heardAfter; heardLine = .infinity; heardEnd = .infinity } }      // the cue's line is behind: what was heard after it is what is heard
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
        let s = sample(line, w)
        wire.releaseAll(atSample: s); control(upTo: firstEvent(from: now.top - 1e-4), at: now.top, sample: s, wire); enter(at: now.top, sample: s, on: heard(at: line), w, wire)
        run(from: line - ReelLooper.hair, to: to, seams: line + ReelLooper.hair, w, wire)
    }
    /// The range's events in [`from`, `to`), and the seam of every turn from `seams` on.
    private func run(from: Double, to: Double, seams: Double, _ w: Window, _ wire: ReelWire) {
        func sample(_ beat: Double) -> Int64 { self.sample(beat, w) }
        var k = ((from - anchor) / now.span).rounded(.down)
        while anchor + k * now.span < to {
            let turn = anchor + k * now.span
            if turn >= seams { letGoForLine(before: turn, w, wire); wire.releaseAll(atSample: sample(turn)) }                                  // the seam: nothing rings across it, and the note-offs go out before the first notes of the new turn
            var i = firstEvent(from: from - turn - ReelLooper.hair)
            while i < now.count, let e = now.ev?[i], turn + e.beat < to {
                if turn + e.beat >= from { letGoForLine(before: turn + e.beat, w, wire) }
                if turn + e.beat >= from, e.heard(heard(at: turn + e.beat)) { wire.loop(sampleTime: sample(turn + e.beat), cable: e.cable, e.b0, e.b1, e.b2) }
                i += 1
            }
            k += 1
        }
        letGoForLine(before: to, w, wire)
    }

    /// The engine was reset: the host lets go of everything. That is not about who has the output, and some hosts do it at every PLAY: a loop goes on from where it is (its pads struck again), a count goes on counting. (Until 2026-12-24 it
    /// went back to live, for the page to ask again: two bars of live were heard and taped while the page said REEL.)
    func reset(wire: ReelWire) {
        if state == .looping { wire.releaseAll(atSample: renderSampleImmediate); wasReset = true }
        wire.forgetLive()
    }
}
