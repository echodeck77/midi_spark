//  FourfoldInstances.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24, `Docs/ferry-controller.md`) §2: the live Fourfolds in this process, for the Controller beside them. All the plug-ins one host loads from an extension share one process, and another host has its own
//  (`Docs/controller-findings.md`), so a list in memory finds them all, and only this host's.
//
//  MAIN THREAD ONLY, held weakly, no polling: who watches is told in the same turn. The render thread never reads or writes it. The standalone app's one Fourfold is not switched on for it (`FourfoldAudioUnit.joinsInstances`), so it is never in
//  a list and has no ID. Foundation only: the rules are tested without an audio unit.

import Foundation

/// A Fourfold as the list sees it.
protocol FourfoldInstance: AnyObject {
    /// §2.3: the ID its host saves with it, beside the session and never in it. nil until it joins, or until a session brings one.
    var instanceID: String? { get set }
    /// What the host calls it (`AUAudioUnit.contextName`), if anything.
    var hostName: String? { get }
    var isDrumSession: Bool { get }
}

enum FourfoldInstanceID {
    /// Sixteen hex digits: no two meet by chance, and a plain String is something every host can save.
    static func fresh() -> String { let s = String(UInt64.random(in: 1 ... .max), radix: 16); return String(repeating: "0", count: 16 - s.count) + s }
    /// What a saved state holds, if it can be one of ours.
    static func valid(_ saved: Any?) -> String? {
        guard let s = saved as? String, s.utf8.count == 16, s.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
        return s
    }
}

/// Who is there, and which ID is whose.
///
/// A host brings an instance its ID with its session, and that ID may still be another's. Which of the two it belongs to depends on when they come and go (adversarial review 2026-12-26: a session opened again in a host that was still running left its instances with new
/// IDs, and a Controller's side on "–"). If the holder is let go for good soon after, or had only just been stopped, a host is opening the session again, and the newcomer IS that instance. Otherwise the host has copied it, and the copy gets an ID of its own (§2.4). One
/// that its host has stopped and still keeps has its ID and its place in the order, for as long as it lives: no copy can take them. And if one that had only just been stopped comes back all the same, its ID was only lent, and is its own again: its host had used another in its
/// place for a while (to render its track, or two sessions that are played in turn), or had stopped everything to make a copy.
final class FourfoldInstanceList {
    /// The process's own. (The tests make theirs.)
    static let shared = FourfoldInstanceList()
    /// Seconds. A host may take this long to open a session, the old one still there; and what comes this soon after the other has been stopped is taken for it, unless the other comes back.
    static let opening = 60.0, justStopped = 10.0

    private struct Entry {
        weak var unit: FourfoldInstance?
        var joined = false, listed = false                  // has it ever been; is it now
        var stopped: Double?                                // when its host stopped it, while it is not on the list
        var broughtOne = false, plain: Double?              // a session has brought it an ID; when one without first came
        /// The ID its host brought it, until it can have it; `first`: with its first session.
        var wish: (id: String, at: Double, first: Bool)?
        /// Its ID, while another has it, and since when.
        var lent: (id: String, at: Double)?
    }
    private struct Watcher { weak var owner: AnyObject?; let tell: () -> Void }
    private var entries: [Entry] = []                       // those that have joined, in the order they first did; then the others
    private var watchers: [Watcher] = []
    private var asked: [(id: String, at: Double)] = []      // what Controllers have lately been given to show

    /// In the order they joined. One that was stopped and comes back has its old place.
    var live: [FourfoldInstance] { entries.compactMap { $0.listed ? $0.unit : nil } }
    var count: Int { live.count }
    func unit(withID id: String) -> FourfoldInstance? { live.first { $0.instanceID == id } }
    /// Its host has stopped it, and it still lives: it can come back.
    func asleep(_ id: String) -> Bool { entries.contains { $0.joined && !$0.listed && $0.unit != nil && $0.unit?.instanceID == id } }
    static var now: Double { ProcessInfo.processInfo.systemUptime }

    /// §2.2: its host has prepared it for playing. One without an ID gets one, and so does a newcomer whose ID is taken. Joining again changes nothing.
    func join(_ u: FourfoldInstance, now: Double = FourfoldInstanceList.now) {
        dispatchPrecondition(condition: .onQueue(.main))
        var i = index(u); guard !entries[i].listed else { return }
        if !entries[i].joined { let e = entries.remove(at: i); i = (entries.lastIndex { $0.joined } ?? -1) + 1; entries.insert(e, at: i); entries[i].joined = true }
        if let id = u.instanceID, let h = holder(of: id, otherThan: u) {
            if !entries[h].listed || entries[i].lent != nil && i < h { lend(h, now) }                // that one is stopped; or this one had it first, and it was only lent
            else { u.instanceID = nil; if entries[i].wish == nil { entries[i].wish = (id, now, true) } }
        }
        entries[i].listed = true; entries[i].stopped = nil; entries[i].lent = nil
        settle(now)
        if u.instanceID == nil { u.instanceID = freshID() }
        tell()
    }
    /// Its host has stopped it (`at`), and not started it again.
    func leave(_ u: FourfoldInstance, stopped at: Double? = nil, now: Double = FourfoldInstanceList.now) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let i = entries.firstIndex(where: { $0.unit === u }), entries[i].listed else { return }
        entries[i].listed = false; entries[i].stopped = at ?? now
        if let l = entries[i].lent { if (at ?? now) > l.at { entries[i].lent = nil } else { u.instanceID = l.id } }      // (it ran on beside the one that took it: they are two)
        settle(now); tell()
    }
    /// One of them has been let go: its entry is empty already, and who watches has not heard.
    func sweep(now: Double = FourfoldInstanceList.now) {
        dispatchPrecondition(condition: .onQueue(.main))
        let gone = entries.filter { $0.unit == nil }; entries.removeAll { $0.unit == nil }
        if settle(now) || gone.contains(where: { $0.listed }) { tell() }
    }
    /// §2.3: its host has given it a session, with the ID saved beside it (nil: an old session). Only its first brings it one: a preset a host has made from another instance carries that one's, and loading it later must not turn this instance into that. (A host may first hand an
    /// instance back its own state, which has none yet.) A later one brings it only what a Controller is given to show at about the same time: a host that puts another session into the instances it has.
    func given(_ u: FourfoldInstance, _ id: String?, now: Double = FourfoldInstanceList.now) {
        dispatchPrecondition(condition: .onQueue(.main))
        let i = index(u); guard let id else { if entries[i].plain == nil { entries[i].plain = now }; return }
        entries[i].wish = id == u.instanceID ? nil : (id, now, !entries[i].broughtOne && entries[i].plain.map { now - $0 < Self.justStopped } ?? true)
        entries[i].broughtOne = true
        if settle(now) { tell() }
    }
    /// A Controller has been given these to show.
    func asked(for ids: [String], now: Double = FourfoldInstanceList.now) {
        dispatchPrecondition(condition: .onQueue(.main))
        asked += ids.map { ($0, now) }
        if settle(now) { tell() }
    }
    /// Its mode or its name has changed. (One that is not there has nobody to tell.)
    func changed(_ u: FourfoldInstance) {
        dispatchPrecondition(condition: .onQueue(.main))
        if live.contains(where: { $0 === u }) { tell() }
    }
    /// §2.5: `tell` runs on every change for as long as `owner` lives.
    func watch(_ owner: AnyObject, _ tell: @escaping () -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        watchers.append(Watcher(owner: owner, tell: tell))
    }

    private func index(_ u: FourfoldInstance) -> Int {
        if let i = entries.firstIndex(where: { $0.unit === u }) { return i }
        entries.append(Entry(unit: u)); return entries.count - 1
    }
    /// Who else has this ID: one that is there, or was and still lives. (One that a host only looks at holds nothing.)
    private func holder(of id: String, otherThan u: FourfoldInstance) -> Int? { entries.firstIndex { $0.joined && $0.lent?.id != id && $0.unit != nil && $0.unit !== u && $0.unit?.instanceID == id } }
    /// Its ID goes to another. While it is on the list it needs one all the same; stopped, it goes on being saved with its own.
    private func lend(_ h: Int, _ now: Double) {
        guard let u = entries[h].unit, let id = u.instanceID else { return }
        entries[h].lent = (id, now); if entries[h].listed { u.instanceID = freshID() }
    }
    /// Every ID that was brought to an instance goes to it as soon as it may. Whether one on the list has another now.
    @discardableResult private func settle(_ now: Double) -> Bool {
        var changed = false
        asked.removeAll { now - $0.at >= Self.opening }
        for i in entries.indices {
            guard let w = entries[i].wish, let u = entries[i].unit else { continue }
            guard now - w.at < Self.opening else { entries[i].wish = nil; continue }
            guard w.first || asked.contains(where: { $0.id == w.id }) else { continue }
            if let h = holder(of: w.id, otherThan: u) {
                guard !entries[h].listed, let s = entries[h].stopped, w.at >= s, w.at - s < Self.justStopped else { continue }
                lend(h, now)                                                                         // on its way out, by all appearances
            }
            u.instanceID = w.id; entries[i].wish = nil; entries[i].lent = nil
            if entries[i].listed { changed = true }
        }
        return changed
    }
    private func freshID() -> String { var id = FourfoldInstanceID.fresh(); while entries.contains(where: { $0.unit?.instanceID == id || $0.wish?.id == id }) { id = FourfoldInstanceID.fresh() }; return id }
    private func tell() {
        watchers.removeAll { $0.owner == nil }
        for w in watchers where w.owner != nil { w.tell() }
    }
}
