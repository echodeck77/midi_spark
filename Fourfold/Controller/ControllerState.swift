//  ControllerState.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §3: which two instances this Controller shows. It belongs to the Controller's audio unit, not to its window: a choice is made, kept and saved with the window closed. The rules are `FourfoldControllerChoice`'s.
//  Main thread only.

import Combine
import Foundation

final class FourfoldControllerState: ObservableObject {
    /// The Fourfolds of this host, in the order they joined.
    @Published private(set) var list: [FourfoldControllerInstance] = []
    @Published private(set) var choice: FourfoldControllerChoice
    /// What each side shows of its instance (Paul 2026-12-25). Kept here, so that a window opened again shows what it did; not saved.
    @Published private(set) var tabs: [FourfoldControllerTab] = [.scenes, .scenes]
    /// …and whose card stands under a side's lanes (2026-12-26; nil: none asked for), and on which of its tabs. Kept as the tabs are.
    @Published private(set) var lanes: [Int?] = [nil, nil]
    @Published private(set) var laneTabs: [EuclideousPageTab] = [.rhythm, .rhythm]
    /// …and which tab of the page's lower-right panel a side's OUT shows: OUT, RATCH or CC (2026-12-26). Kept as the tabs are.
    @Published private(set) var panelTabs: [EuclideousSeqTab] = [.out, .out]
    /// What a host saves of it has changed.
    var changed: () -> Void = { }
    /// After anything that can change which instance is on a side: each side looks again (`FourfoldControllerScenes`).
    let moved = PassthroughSubject<Void, Never>()
    private let live: FourfoldInstanceList, desk: FourfoldEmitterDesk

    init(saved: [String: Any]? = nil, live: FourfoldInstanceList = .shared, desk: FourfoldEmitterDesk = .shared) {
        self.live = live; self.desk = desk; choice = FourfoldControllerChoice(saved: saved)
        desk.watch(self) { [weak self] in self?.emittersChanged() }
        live.watch(self) { [weak self] in self?.look() }
        look()
    }
    private func look() {
        let now = live.live.compactMap { u in u.instanceID.map { FourfoldControllerInstance(key: ObjectIdentifier(u), id: $0, hostName: u.hostName, drum: u.isDrumSession) } }
        if now != list { list = now }
        take { c in c.update(now) { self.live.asleep($0) } }
    }
    /// `chosen`: by the user, on a side.
    private func take(chosen: Bool = false, _ change: (inout FourfoldControllerChoice) -> Void) {
        defer { moved.send() }
        var c = choice; change(&c)
        holdThem(&c, chosen: chosen)
        guard c != choice else { return }
        choice = c; changed()
    }

    // MARK: EMITTER TOGGLES (2027-01-02): the instance's, and this Controller has a hand on them while it is on a side

    private struct Held { weak var unit: FourfoldEmitterUnit? }
    private var held: [Held] = []
    /// Who had each side's ID when this Controller last had a hand on it. A host can open a session again with the old one still there, or put another instance in one's place for a while: the ID then goes to another object, which knows nothing of what
    /// was out. (Review 2027-01-02: it came up with every emitter in, and that was saved.)
    private var last: [String: Held] = [:]
    private func isNew(_ u: FourfoldEmitterUnit, _ id: String) -> Bool { last[id].map { $0.unit !== u } ?? false }
    /// The instances on the two sides are this Controller's to put emitters out on; one that has left both is let go (§3.6), with what is out still out where the user chose another in its place (Paul 2027-01-02). One that its host has only stopped is still waited for, and kept.
    private func holdThem(_ c: inout FourfoldControllerChoice, chosen: Bool) {
        for h in held { if let u = h.unit, !c.ids.contains(u.instanceID) { desk.letGo(u, by: self, chosenAway: chosen) } }
        held.removeAll { h in h.unit.map { !c.ids.contains($0.instanceID) } ?? true }
        for s in FourfoldControllerSide.allCases {
            guard let u = c.id(s).flatMap({ live.unit(withID: $0) }) as? FourfoldEmitterUnit else { continue }
            if !held.contains(where: { $0.unit === u }) { held.append(Held(unit: u)) }
            guard let id = c.id(s) else { continue }
            let brings = c.brings[s.rawValue] || isNew(u, id); last[id] = Held(unit: u)
            if brings { FourfoldEmitterStore.shared.put(id, 0) }                       // (said here, once: a copy its host makes of it later starts with all four in)
            desk.hold(u, by: self, bringing: brings ? c.outs[s.rawValue] : nil)
            c.has(u.emitters.out, s)
        }
        last = last.filter { c.ids.contains($0.key) }
    }
    /// A toggle has changed or waits, here or under another Controller: what is saved follows, and the window draws it.
    private func emittersChanged() {
        var c = choice
        for s in FourfoldControllerSide.allCases { if let u = emitters(s), let id = c.id(s), !c.brings[s.rawValue], !isNew(u, id) { c.has(u.emitters.out, s) } }
        if c != choice { choice = c; changed() } else { objectWillChange.send() }
    }
    func emitters(_ s: FourfoldControllerSide) -> FourfoldEmitterUnit? { unit(s) as? FourfoldEmitterUnit }
    func tapEmitter(_ o: Int, _ s: FourfoldControllerSide) { if let u = emitters(s) { desk.tap(u, o) } }

    /// EMITTER TOGGLES §3.5, on the host's own thread, as it opens the session: what is out is there for the Fourfolds it starts after this, before they make a sound.
    static func brought(_ saved: [String: Any]) {
        let c = FourfoldControllerChoice(saved: saved)
        for s in FourfoldControllerSide.allCases { if let id = c.id(s) { FourfoldEmitterStore.shared.put(id, c.outs[s.rawValue]) } }
    }
    /// §3.5: its host has opened a session.
    func restore(_ saved: [String: Any]) {
        let new = FourfoldControllerChoice(saved: saved)
        live.asked(for: FourfoldControllerSide.allCases.compactMap { new.id($0) })                 // (it can bring an instance its ID: `FourfoldInstanceList.given`)
        let l = list; take { $0 = new; $0.update(l) }
    }
    /// Choosing the instance of the other side swaps the sides (§3.3): each brings its tab, its lane and that lane's tab, and the tab of its panel.
    func choose(_ id: String, _ side: FourfoldControllerSide) {
        let l = list, swap = choice.id(side.other) == id && l.contains { $0.id == id }
        if swap { tabs.swapAt(0, 1); lanes.swapAt(0, 1); laneTabs.swapAt(0, 1); panelTabs.swapAt(0, 1) }
        take(chosen: true) { $0.choose(id, side, in: l) }
    }
    /// The tab a side shows. With nothing connected: the scenes, empty (§4.11).
    func tab(_ side: FourfoldControllerSide) -> FourfoldControllerTab { connected(side).map { tabs[side.rawValue].resolved(drum: $0.drum) } ?? .scenes }
    func show(_ tab: FourfoldControllerTab, _ side: FourfoldControllerSide) { if tabs[side.rawValue] != tab { tabs[side.rawValue] = tab } }
    func show(lane: Int?, _ side: FourfoldControllerSide) { if lanes[side.rawValue] != lane { lanes[side.rawValue] = lane } }
    /// The tab of a side's lane card, as the page of its instance calls it.
    func laneTab(_ side: FourfoldControllerSide) -> EuclideousPageTab { laneTabs[side.rawValue].onALane(drum: connected(side)?.drum ?? false) }
    func show(laneTab: EuclideousPageTab, _ side: FourfoldControllerSide) { let t = laneTab.chosen(drum: connected(side)?.drum ?? false); if laneTabs[side.rawValue] != t { laneTabs[side.rawValue] = t } }
    /// The tab of a side's panel as it was chosen. The page shows OUT in its place while it has no such tab: RATCH in a DRUM session whose outputs don't ratchet.
    func panelTab(_ side: FourfoldControllerSide) -> EuclideousSeqTab { panelTabs[side.rawValue] }
    func show(panelTab: EuclideousSeqTab, _ side: FourfoldControllerSide) { if panelTabs[side.rawValue] != panelTab { panelTabs[side.rawValue] = panelTab } }
    func connected(_ side: FourfoldControllerSide) -> FourfoldControllerInstance? { choice.connected(side, in: list) }
    /// The instance itself, for what the window shows and does (§4).
    func unit(_ side: FourfoldControllerSide) -> FourfoldInstance? { choice.id(side).flatMap { live.unit(withID: $0) } }
}
