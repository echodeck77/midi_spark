//  ControllerState.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §3: which two instances this Controller shows. It belongs to the Controller's audio unit, not to its window: a choice is made, kept and saved with the window closed. The rules are `FourfoldControllerChoice`'s.
//  Main thread only.

import Combine
import Foundation

final class FourfoldControllerState: ObservableObject {
    /// The Fourfolds of this host, in the order they joined.
    @Published private(set) var list: [FourfoldControllerInstance] = []
    @Published private(set) var choice: FourfoldControllerChoice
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
        take { $0.update(now) }
    }
    private func take(_ change: (inout FourfoldControllerChoice) -> Void) {
        defer { moved.send() }
        var c = choice; change(&c)
        guard c != choice else { return }
        choice = c; changed()
    }
    /// §3.5: its host has opened a session.
    func restore(_ saved: [String: Any]) { let l = list; take { $0 = FourfoldControllerChoice(saved: saved); $0.update(l) } }
    func choose(_ id: String, _ side: FourfoldControllerSide) { let l = list; take { $0.choose(id, side, in: l) } }
    func connected(_ side: FourfoldControllerSide) -> FourfoldControllerInstance? { choice.connected(side, in: list) }
    /// The instance itself, for what the window shows and does (§4).
    func unit(_ side: FourfoldControllerSide) -> FourfoldInstance? { choice.id(side).flatMap { live.unit(withID: $0) } }
}
