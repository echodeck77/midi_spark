//  ControllerScenes.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §4: one side of the Controller's window at work on its instance's scenes. It keeps NO copy of a scene or a setting: the instance tells it when something may have moved (`watchScenes`), and the side reads the
//  instance as it draws, so both windows change in the same frame (§4.5). Every touch is a call the instance's own SCENES tab makes too; what leaves an undo step is asked of the instance's page, whether or not a window shows that
//  (2026-12-26, `FourfoldRootView.ask`). Main thread only.

import Combine
import Foundation

final class FourfoldControllerScenes: ObservableObject {
    /// The instance on this side; nil: none. Held weakly, here and everywhere in the Controller: its host alone decides how long it lives.
    private(set) weak var unit: FourfoldAudioUnit?
    /// …while the window shows it. A window that is away asks for nothing, and has no finger on anything.
    private weak var watched: FourfoldAudioUnit?
    private var shown = true, fingers = 0, performing = 0
    private var clock = FourfoldBeatAnchor()
    private var listening: [AnyCancellable] = [], history: AnyCancellable?
    private var following = false

    init(_ state: FourfoldControllerState, _ side: FourfoldControllerSide, window: FourfoldViewVisibility) {
        unit = state.unit(side) as? FourfoldAudioUnit
        shown = window.onScreen
        settle()
        listening = [state.moved.sink { [weak self, weak state] in self?.unit = state?.unit(side) as? FourfoldAudioUnit; self?.settle() },
                     window.$onScreen.sink { [weak self, weak window] on in
                         guard let self else { return }
                         self.shown = on; if !on { self.fingers = 0; self.performing = 0; if let u = self.unit, let window, u.page != nil { FourfoldRootView.letGo(u, of: window) } }      // (its views may not hear of it: see `letGo`)
                         self.settle()
                     }]
    }
    private func settle() {
        let u = shown ? unit : nil
        guard u !== watched else { return }
        watched?.setSceneHeld(false, by: self); watched?.unwatchScenes(self)
        watched = u; clock = FourfoldBeatAnchor()
        u?.watchScenes(self, everyEdit: true) { [weak self] in self?.objectWillChange.send(); self?.follow() }
        holdRevert()
        history = u.map { FourfoldModel.of($0).$euclideousUndo.map { [$0.canUndo, $0.canRedo] }.removeDuplicates().dropFirst().sink { [weak self] _ in self?.objectWillChange.send() } }      // a step can go without any edit
        objectWillChange.send()
    }
    /// A scene has landed while no window shows the instance's page, which would put it into its history: it is asked to, in the next turn, and ↶ knows it. (Landings nobody has asked for yet are safe: the instance keeps a list, and the page reads it as it opens.)
    private func follow() {
        guard !following, let u = watched, u.scenePending, let page = u.page as? FourfoldModel, page.scenePageLoaded, !page.windows.any else { return }
        following = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.following = false
            if let u = self.watched, u.scenePending { FourfoldRootView.ask(u) { $0.applyLandedScene() } }
        }
    }

    // MARK: what the side draws

    struct Look: Equatable { var scenes = FourfoldSceneTabState(), running = false, barBeats = 4.0, paused = false }
    /// The instance's scenes as they are now, by the calls its own page draws them from; nil: nothing is connected.
    var look: Look? {
        guard let u = unit else { return nil }
        var t = u.uiSceneTab(); t.queued = u.sceneQueued
        let c = u.uiSceneClock
        return Look(scenes: t, running: c.running, barBeats: c.barBeats, paused: u.scenesPaused || u.hasSomethingToSay)
    }
    /// The parts of its page take no touch either: random or lock mode has them (§4.10). (Compact, which holds the scenes still too, does not.)
    var closed: Bool { unit.map { $0.pageModeOn || $0.hasSomethingToSay } ?? true }
    /// Whether the instance's page has a step to take back, and one to do again.
    var steps: (undo: Bool, redo: Bool) {
        guard let u = unit, !u.scenesPaused, !u.hasSomethingToSay, let page = u.page as? FourfoldModel else { return (false, false) }
        return (page.canUndo, page.canRedo)
    }
    /// The countdown's clock, looked at as it is drawn.
    func beat(at date: Date) -> Double {
        if let c = unit?.uiSceneClock { clock.sync(c.beat, tempo: c.tempo, playing: c.running, at: Date()) }
        return clock.beat(on: date)
    }

    // MARK: what a touch does (§4.2). An undo step, where there is one, is the instance's own.

    private func act(_ call: (FourfoldAudioUnit) -> Void) { if let u = watched, !u.scenesPaused, !u.hasSomethingToSay { call(u) } }      // §4.10
    /// …by the page's own function: the undo step it leaves, and the history it goes into, are the page's.
    private func ask(_ what: (FourfoldRootView) -> Void) { act { FourfoldRootView.ask($0, what) } }
    /// `page`: the number of the instance's page as the finger went down. A capture comes 0.6 s later, and another instance may be on the side by then.
    func tap(_ slot: Int, of page: Int? = nil) { if unit?.uiScene(slot) != nil { ask { if page ?? $0.m.number == $0.m.number { $0.sceneTap(slot) } } } }                      // (an empty slot asks for nothing)
    func capture(_ slot: Int, of page: Int? = nil) { ask { if page ?? $0.m.number == $0.m.number { $0.sceneCapture(slot) } } }
    func undo() { ask { if $0.m.canUndo { $0.euclideousUndoAction() } } }
    func redo() { ask { if $0.m.canRedo { $0.euclideousRedoAction() } } }
    func set(_ v: FourfoldSceneSwitch) { act { $0.sceneSetSwitch(v) } }
    func set(_ v: FourfoldScenePlayheads) { act { $0.sceneSetPlayheads(v) } }
    func setRevert(_ bars: Int) { act { $0.sceneSetRevert(bars) } }
    /// §4.7: how many fingers are on this side's card. One is enough to hold the instance's REVERT off, as on its own page; and as there, not one that only performs: on a ribbon, on a cell to hear it alone.
    func touched(_ n: Int) { fingers = n; holdRevert() }
    func performs(_ n: Int) { performing = n; holdRevert() }
    private func holdRevert() { watched?.setSceneHeld(fourfoldSceneHeld(touches: fingers, performance: performing), by: self) }
}
