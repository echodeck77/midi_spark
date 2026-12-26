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
    private let live: FourfoldInstanceList

    init(saved: [String: Any]? = nil, live: FourfoldInstanceList = .shared) {
        self.live = live; choice = FourfoldControllerChoice(saved: saved)
        live.watch(self) { [weak self] in self?.look() }
        look()
    }
    private func look() {
        let now = live.live.compactMap { u in u.instanceID.map { FourfoldControllerInstance(key: ObjectIdentifier(u), id: $0, hostName: u.hostName, drum: u.isDrumSession) } }
        if now != list { list = now }
        take { c in c.update(now) { self.live.asleep($0) } }
    }
    private func take(_ change: (inout FourfoldControllerChoice) -> Void) {
        defer { moved.send() }
        var c = choice; change(&c)
        guard c != choice else { return }
        choice = c; changed()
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
        take { $0.choose(id, side, in: l) }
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
