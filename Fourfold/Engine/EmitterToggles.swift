//  EmitterToggles.swift — EMITTER TOGGLES ON THE CONTROLLER (Docs/ferry-controller-toggles.md, 2027-01-02) §3: the main thread's half. Which outputs of each instance are out, which wait for a bar line, which Controllers have the instance, and
//  what is kept for an instance that a host has not started yet. The render thread's half is the word it reads (`EmitterGate.swift`).
//  The toggles are the INSTANCE's, never the document's (§1.3), and they change through the calls here only. Main thread, but for `FourfoldEmitterStore`. Foundation only: the rules are tested without an audio unit.

import Foundation

/// What the rules need to know of an instance's transport: the HOST's (never the engine's own clock), as of the last buffer.
struct FourfoldEmitterClock: Equatable {
    var running = false, beat = 0.0, tempo = 120.0, barBeats = 4.0
    /// The host's buffer, in seconds.
    var buffer = 0.0
    var run: UInt32 = 0
    var beatsPerSecond: Double { max(1, tempo) / 60 }
    /// §3.1: the nearest a line may be that is still to be cued for.
    var ahead: Double { max(0.060, 2 * buffer) }
    func isAhead(_ line: Double) -> Bool { (line - beat) / beatsPerSecond >= ahead - 1e-6 }
    /// The next bar line that far ahead.
    var nextLine: Double { let bar = barBeats > 0 ? barBeats : 4; return ((max(0, beat + ahead * beatsPerSecond) / bar) - 1e-9).rounded(.up) * bar }
}

/// An instance whose outputs a Controller can put out.
protocol FourfoldEmitterUnit: FourfoldInstance {
    var emitters: FourfoldEmitters { get }
    var emitterClock: FourfoldEmitterClock { get }
    /// What the render thread last said, and its next word.
    var emitterSeen: FourfoldEmitterSeen { get }
    func sendEmitters(_ w: FourfoldEmitterWord)
    /// §2.4: how early its notes can sound, in beats (FEEL, NUDGE), and 0 if none do.
    var emitterEarly: Double { get }
}

/// One instance's four toggles.
final class FourfoldEmitters {
    fileprivate(set) var out: UInt8 = 0                                  // the outputs that are out now (bit 0 = A)
    /// A cue: what is out from `line` on.
    struct Cue: Equatable { var after: UInt8, line: Double }
    fileprivate(set) var cue: Cue?
    /// §3.2: tapped in the last 60 ms before the cue's line: these change on the line after it.
    fileprivate(set) var held: UInt8 = 0
    /// The outputs that wait for a line, for the toggles' looks.
    var cued: UInt8 { (cue.map { $0.after ^ out } ?? 0) | held }
    fileprivate var serial: UInt8 = 0, lastLine: (line: Double, run: UInt32)?, lead = 0.0, orphan = false
    fileprivate final class Holder { weak var it: AnyObject?; init(_ o: AnyObject) { it = o } }
    fileprivate var holders: [Holder] = []
    /// The last Controller to have had it, where that chose another instance in its place: what is out stays out, over a stop too, for as long as that Controller is loaded (Paul 2027-01-02: "I want to prepare two fourfolds"). nil: none, or it has gone (`kept` tells which).
    fileprivate weak var keeper: AnyObject?
    fileprivate var kept = false
    /// A Controller has this instance on a side.
    var isHeld: Bool { holders.contains { $0.it != nil } }
    /// §5.3: out, and no Controller has it any more.
    var isLeftOut: Bool { out != 0 && !isHeld }
    fileprivate func next() -> UInt8 { serial = serial == 255 ? 1 : serial + 1; return serial }
}

/// What the instance's own page shows of them (§5): the outputs that are out, and of those the ones no Controller has any more.
struct FourfoldEmittersSeen: Equatable {
    var out: UInt8 = 0, left: UInt8 = 0
    init() {}
    init(_ e: FourfoldEmitters) { out = e.out; left = e.isLeftOut ? e.out : 0 }
    func isLeft(_ o: Int) -> Bool { left & (UInt8(1) << UInt8(o)) != 0 }
}

/// The one place the toggles change.
final class FourfoldEmitterDesk {
    /// The process's own. (The tests make theirs.)
    static let shared = FourfoldEmitterDesk()
    private struct Weak { weak var unit: FourfoldEmitterUnit? }
    private var units: [Weak] = []                                       // those that are or were on a side
    private struct Watcher { weak var owner: AnyObject?; let tell: () -> Void }
    private var watchers: [Watcher] = []

    /// `tell` runs in the turn in which a toggle has changed or was cued, for as long as `owner` lives.
    func watch(_ owner: AnyObject, _ tell: @escaping () -> Void) { watchers.removeAll { $0.owner == nil }; watchers.append(Watcher(owner: owner, tell: tell)) }
    private func tell() { for w in watchers where w.owner != nil { w.tell() } }

    // MARK: §3.1 to §3.3 — a tap

    func tap(_ u: FourfoldEmitterUnit, _ o: Int) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard (0..<4).contains(o) else { return }
        for x in units.compactMap(\.unit) where x !== u { look(x) }                                  // (one that has landed since its own clock last asked is not cued again with the others)
        look(u)
        let e = u.emitters, c = u.emitterClock, bit = UInt8(1) << UInt8(o)
        if !c.running { settle(u, out: (e.cue?.after ?? e.out) ^ e.held ^ bit) }                     // §3.3: stopped, at once
        else if let q = e.cue, !c.isAhead(q.line) { e.held ^= bit }                                 // §3.2: that landing stands
        else if let q = e.cue { put(u, after: q.after ^ bit, line: q.line) }
        else { put(u, after: e.out ^ bit, line: c.nextLine) }
        tell()
    }
    /// A cue for `line`, or none if it would change nothing. Every instance with something cued for that line is written to again, in this same turn: what one brings in says how early the others must let go (§2.4).
    private func put(_ u: FourfoldEmitterUnit, after: UInt8, line: Double) {
        let e = u.emitters
        know(u)
        if after == e.out { settle(u, out: e.out) } else { e.cue = .init(after: after, line: line) }
        write(line)
    }
    private func write(_ line: Double) {
        let all = cuedFor(line)
        for x in all {
            guard let q = x.emitters.cue else { continue }
            let e = x.emitters, run = x.emitterClock.run
            e.lastLine = (line, run); e.lead = lead(x, all)
            x.sendEmitters(.init(out: e.out, after: q.after, line: line, serial: e.next(), run: UInt8(truncatingIfNeeded: run), lead: e.lead))
        }
    }
    private func cuedFor(_ line: Double) -> [FourfoldEmitterUnit] { units.compactMap(\.unit).filter { $0.emitters.cue?.line == line && $0.emitterClock.isAhead(line) } }
    /// How much earlier than the line an instance that takes something out lets go: as early as a note can sound of those that bring something in, itself among them (its two outputs can go to one synth).
    private func lead(_ x: FourfoldEmitterUnit, _ all: [FourfoldEmitterUnit]) -> Double {
        func brings(_ u: FourfoldEmitterUnit) -> Bool { u.emitters.cue.map { q in u.emitters.out & ~q.after != 0 } ?? false }
        guard let q = x.emitters.cue, q.after & ~x.emitters.out != 0 else { return 0 }
        return all.filter(brings).map(\.emitterEarly).max() ?? 0
    }
    /// These are out from now on, and nothing waits.
    private func settle(_ u: FourfoldEmitterUnit, out: UInt8) {
        let e = u.emitters
        e.out = out & 0x0F; e.cue = nil; e.held = 0
        u.sendEmitters(.init(out: e.out, after: e.out, serial: e.next()))
    }
    /// Its engine is told again what it has (it may have been given another's word, as its host opened a session: `FourfoldEmitterStore`).
    func say(_ u: FourfoldEmitterUnit) {
        look(u)
        let e = u.emitters
        if let q = e.cue { know(u); write(q.line) } else { settle(u, out: e.out) }
    }
    private func know(_ u: FourfoldEmitterUnit) { units.removeAll { $0.unit == nil }; if !units.contains(where: { $0.unit === u }) { units.append(Weak(unit: u)) } }

    // MARK: what has landed

    /// Every instance's own 30 Hz clock asks, whether any window is open or not (§3.7).
    func tick(_ u: FourfoldEmitterUnit) {
        let e = u.emitters
        guard e.out != 0 || e.cue != nil || e.held != 0 || e.lastLine != nil || e.orphan || e.kept || !e.holders.isEmpty else { return }
        let was = (e.out, e.cue, e.held)
        look(u)
        if (!e.holders.isEmpty && !e.isHeld) || (e.kept && e.keeper == nil) { gone(u) }              // a Controller's host has removed it
        let c = u.emitterClock
        if e.orphan, !e.isHeld, !c.running { e.orphan = false; settle(u, out: 0) }                   // §3.6: they come back in when the transport stops
        if let q = e.cue, c.isAhead(q.line), lead(u, cuedFor(q.line)) != e.lead { write(q.line) }          // (FEEL or NUDGE was moved, or a scene queued, since the tap)
        // (the word is emptied a beat after the line: until then it still tells the late notes of an emitter that came in from its own)
        if e.cue == nil, let l = e.lastLine, !c.running || c.run != l.run || c.beat > l.line + 1 || c.beat < l.line - 64 { e.lastLine = nil; u.sendEmitters(.init(out: e.out, after: e.out, serial: e.next())) }
        if was != (e.out, e.cue, e.held) { tell() }
    }
    private func look(_ u: FourfoldEmitterUnit) {
        let e = u.emitters
        guard let q = e.cue, u.emitterSeen.serial == e.serial else { return }
        e.out = q.after; e.cue = nil
        guard e.held != 0 else { return }
        let after = e.out ^ e.held, c = u.emitterClock; e.held = 0                                   // §3.2: held until the first has landed
        if c.running { put(u, after: after, line: c.nextLine) } else { settle(u, out: after) }
    }

    // MARK: §3.5, §3.6 — a Controller has an instance on a side, and lets it go

    /// `bringing`: what the Controller's session says is out, once, as it finds the instance. nil: the instance keeps what it has (§1.2: all four in, unless a Controller has left some out).
    func hold(_ u: FourfoldEmitterUnit, by c: AnyObject, bringing out: UInt8? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        let e = u.emitters
        know(u); e.holders.removeAll { $0.it == nil }; e.orphan = false; e.kept = false; e.keeper = nil
        if !e.holders.contains(where: { $0.it === c }) { e.holders.append(.init(c)) }
        if let out { look(u); if e.out != out || e.cue != nil { settle(u, out: out); tell() } }
    }
    /// `chosenAway`: the user has put another instance in its place. What waits is dropped as ever, and what is out is kept out by that Controller, playing or stopped, until it is let in (§5.3), is chosen again, or the Controller goes.
    func letGo(_ u: FourfoldEmitterUnit, by c: AnyObject, chosenAway: Bool = false) {
        dispatchPrecondition(condition: .onQueue(.main))
        let e = u.emitters
        guard e.holders.contains(where: { $0.it === c }) else { return }
        e.holders.removeAll { $0.it == nil || $0.it === c }
        if !e.isHeld { look(u); gone(u, keeper: chosenAway ? c : nil); tell() }
    }
    /// §3.6: the last Controller has let go (`keeper`: it is still loaded, and keeps them out). What waits is dropped (in its last 60 ms the landing stands), and what is out stays out until the transport stops.
    private func gone(_ u: FourfoldEmitterUnit, keeper: AnyObject? = nil) {
        let e = u.emitters, c = u.emitterClock
        e.holders = []; e.held = 0; e.keeper = keeper; e.kept = keeper != nil; e.orphan = !e.kept
        if let q = e.cue, c.running, c.isAhead(q.line) { settle(u, out: e.out) }
        if !c.running { if e.kept { settle(u, out: e.cue?.after ?? e.out) } else { e.orphan = false; settle(u, out: 0) } }
    }
    /// §5.3: on the instance's own OUT, a tap lets one in that no Controller has any more: at once. false: it is not one of those, and the tap means what it always does.
    @discardableResult func letIn(_ u: FourfoldEmitterUnit, _ o: Int) -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        look(u)
        let e = u.emitters, bit = UInt8(1) << UInt8(o)
        guard e.isLeftOut, e.out & bit != 0 else { return false }
        settle(u, out: e.out & ~bit); if e.out == 0 { e.orphan = false; e.kept = false; e.keeper = nil }
        tell(); return true
    }
}

/// §3.5: what a Controller's session says of instances that the host may not have started yet, by the ID saved with each: an instance looks its own up as its host gives it its session, and again as it is made ready to play, before it makes a sound.
/// On any thread.
final class FourfoldEmitterStore {
    static let shared = FourfoldEmitterStore()
    private let lock = NSLock()
    private var out: [String: UInt8] = [:]
    func put(_ id: String, _ o: UInt8) { lock.lock(); defer { lock.unlock() }; out[id] = o == 0 ? nil : o & 0x0F }
    func get(_ id: String) -> UInt8 { lock.lock(); defer { lock.unlock() }; return out[id] ?? 0 }
}
