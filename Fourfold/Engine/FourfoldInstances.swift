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
    /// §2.3, §2.4: the ID an instance has once a host has given it a session. `saved`: the one that came with it (nil: an old session). Only the `first` session an instance is given can bring it one: a preset made by a host from another
    /// instance carries that one's, and loading it later must not turn this instance into that. One that is in use stays with the instance that has it.
    static func after(own: String?, saved: String?, first: Bool, inUse: (String) -> Bool) -> String? {
        guard first, let s = saved, !inUse(s) else { return own }
        return s
    }
}

final class FourfoldInstanceList {
    /// The process's own. (The tests make theirs.)
    static let shared = FourfoldInstanceList()

    private struct Entry { weak var unit: FourfoldInstance? }
    private struct Watcher { weak var owner: AnyObject?; let tell: () -> Void }
    private var entries: [Entry] = []                       // in the order they joined
    private var watchers: [Watcher] = []

    /// In the order they joined.
    var live: [FourfoldInstance] { entries.compactMap { $0.unit } }
    var count: Int { live.count }
    func unit(withID id: String) -> FourfoldInstance? { live.first { $0.instanceID == id } }
    /// Does an instance other than `u` have this ID?
    func inUse(_ id: String, otherThan u: FourfoldInstance) -> Bool { live.contains { $0 !== u && $0.instanceID == id } }

    /// §2.2: its host has prepared it for playing. One without an ID gets one, and so does a newcomer whose ID is taken (§2.4: a host that copies an instance copies its ID). Joining again changes nothing.
    func join(_ u: FourfoldInstance) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard !live.contains(where: { $0 === u }) else { return }
        if u.instanceID.map({ inUse($0, otherThan: u) }) ?? true { u.instanceID = freshID() }
        entries.append(Entry(unit: u))
        tell()
    }
    func leave(_ u: FourfoldInstance) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard live.contains(where: { $0 === u }) else { return }
        entries.removeAll { $0.unit == nil || $0.unit === u }
        tell()
    }
    /// One of them has been let go: its entry is empty already, and who watches has not heard.
    func sweep() {
        dispatchPrecondition(condition: .onQueue(.main))
        let n = entries.count
        entries.removeAll { $0.unit == nil }
        if entries.count != n { tell() }
    }
    /// Its mode, its name or its ID has changed. (One that has not joined has nobody to tell.)
    func changed(_ u: FourfoldInstance) {
        dispatchPrecondition(condition: .onQueue(.main))
        if live.contains(where: { $0 === u }) { tell() }
    }
    /// §2.5: `tell` runs on every change for as long as `owner` lives.
    func watch(_ owner: AnyObject, _ tell: @escaping () -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        watchers.append(Watcher(owner: owner, tell: tell))
    }

    private func freshID() -> String { var id = FourfoldInstanceID.fresh(); while unit(withID: id) != nil { id = FourfoldInstanceID.fresh() }; return id }
    private func tell() {
        watchers.removeAll { $0.owner == nil }
        for w in watchers where w.owner != nil { w.tell() }
    }
}
