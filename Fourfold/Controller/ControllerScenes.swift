//  ControllerScenes.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §4: one side of the Controller's window at work on its instance's scenes. It keeps NO copy of a scene or a setting: the instance tells it when something may have moved (`watchScenes`), and the side reads the
//  instance as it draws, so both windows change in the same frame (§4.5). Every touch is a call the instance's own SCENES tab makes too. Main thread only.

import Combine
import Foundation

final class FourfoldControllerScenes: ObservableObject {
    /// The instance on this side; nil: none. Held weakly, here and everywhere in the Controller: its host alone decides how long it lives.
    private(set) weak var unit: FourfoldAudioUnit?
    /// …while the window shows it. A window that is away asks for nothing, and has no finger on anything.
    private weak var watched: FourfoldAudioUnit?
    private var shown = true, fingers = 0
    private var clock = FourfoldBeatAnchor()
    private var listening: [AnyCancellable] = []

    init(_ state: FourfoldControllerState, _ side: FourfoldControllerSide, window: FourfoldViewVisibility) {
        unit = state.unit(side) as? FourfoldAudioUnit
        shown = window.onScreen
        settle()
        listening = [state.moved.sink { [weak self, weak state] in self?.unit = state?.unit(side) as? FourfoldAudioUnit; self?.settle() },
                     window.$onScreen.sink { [weak self] in self?.shown = $0; if !$0 { self?.fingers = 0 }; self?.settle() }]
    }
    private func settle() {
        let u = shown ? unit : nil
        guard u !== watched else { return }
        watched?.setSceneHeld(false, by: self); watched?.unwatchScenes(self)
        watched = u; clock = FourfoldBeatAnchor()
        u?.watchScenes(self, everyEdit: true) { [weak self] in self?.objectWillChange.send() }
        u?.setSceneHeld(fingers > 0, by: self)
        objectWillChange.send()
    }

    // MARK: what the side draws

    struct Look: Equatable { var scenes = FourfoldSceneTabState(), running = false, barBeats = 4.0, paused = false }
    /// The instance's scenes as they are now, by the calls its own page draws them from; nil: nothing is connected.
    var look: Look? {
        guard let u = unit else { return nil }
        var t = u.uiSceneTab(); t.queued = u.sceneQueued
        let c = u.uiSceneClock
        return Look(scenes: t, running: c.running, barBeats: c.barBeats, paused: u.scenesPaused)
    }
    /// The countdown's clock, looked at as it is drawn.
    func beat(at date: Date) -> Double {
        if let c = unit?.uiSceneClock { clock.sync(c.beat, tempo: c.tempo, playing: c.running, at: Date()) }
        return clock.beat(on: date)
    }

    // MARK: what a touch does (§4.2). An undo step, where there is one, is the instance's own.

    private func act(_ call: (FourfoldAudioUnit) -> Void) { if let u = watched, !u.scenesPaused { call(u) } }      // §4.10
    func tap(_ slot: Int) { act { $0.sceneTap(slot) } }
    func set(_ v: FourfoldSceneSwitch) { act { $0.sceneSetSwitch(v) } }
    func set(_ v: FourfoldScenePlayheads) { act { $0.sceneSetPlayheads(v) } }
    func setRevert(_ bars: Int) { act { $0.sceneSetRevert(bars) } }
    /// §4.7: how many fingers are on this side's card. One is enough to hold the instance's REVERT off, as on its own page.
    func touched(_ n: Int) { fingers = n; watched?.setSceneHeld(n > 0, by: self) }
}
