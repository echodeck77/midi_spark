//  HistoryChecks.swift
//  FOURFOLD CONTROLLER (2026-12-26) on the REAL audio units (`sh Scripts/fourfold-harness/run.sh --history`): capture, undo and redo from the Controller. Two instances with one session under one host. The first is worked from the Controller, with whatever
//  shows its page: nothing yet, its own window, that window closed, a grid on the Controller. The second is worked on its own page, which is open, by that page's own functions. After everything done to them they must hold the same document and the same
//  undo history, step for step, and have sent the same bytes at the same samples (§8 test 5).

import AudioToolbox
import SwiftUI
import UIKit

extension Host {
    func historyChecks() {
        timer?.invalidate()
        var fails = 0, checks = 0
        func check(_ ok: Bool, _ what: String) { checks += 1; fputs("HISTORY \(ok ? "ok  " : "FAIL") \(what)\n", stderr); if !ok { fails += 1 } }
        func wait(_ t: Double) { RunLoop.main.run(until: Date().addingTimeInterval(t)) }
        func glass(_ c: UIViewController) -> UIWindow { let w = UIWindow(windowScene: UIApplication.shared.connectedScenes.first as! UIWindowScene); w.rootViewController = c; w.makeKeyAndVisible(); return w }
        for _ in 0..<100 where UIApplication.shared.connectedScenes.isEmpty { wait(0.05) }
        let window = FourfoldViewVisibility(), state = FourfoldControllerState()
        let a = Band.unit("m1:1"), b = Band.unit("m5:1"), other = Band.unit("m2:1"); b.joinsInstances = false
        let band = Band([a, b, other]); band.turn()
        let left = FourfoldControllerScenes(state, .left, window: window)
        check(left.unit === a, "the left side holds the first instance")
        let own = FourfoldRootView(au: b)                                                              // the second one's page, as its own buttons call it
        func page(_ u: FourfoldAudioUnit) -> FourfoldModel { FourfoldModel.of(u) }
        let desk = InstanceWindow.Desk(); desk.plug = InstanceWindow.Plug(b); let bench = glass(desk); desk.show(true); wait(1)
        check(page(b).windows.any && page(b).everShown && !page(a).everShown, "the second one's page is open, the first one's has never been")

        /// Both have taken up everything that has landed.
        func settle() { for _ in 0..<40 where a.scenePending || b.scenePending { wait(0.02) }; wait(0.04) }
        /// The song goes on, and stands still while a page takes up what has landed. It runs faster here than a page's clock, and lanes sent again just before a line put a REVERT off by one (main's own behaviour, `Docs/pending-tasks.md`): it has to happen to both or to neither.
        func play(_ steps: Int) { for _ in 0..<steps { band.step(); if a.scenePending || b.scenePending { settle() } } }
        func same() -> String? {
            if a.uiSceneDocument() != b.uiSceneDocument() {
                func fields(_ u: FourfoldAudioUnit) -> [String: NSObject] { (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(u.uiSceneDocument())) as? [String: NSObject]) ?? [:] }
                let x = fields(a), y = fields(b); return "documents in \(Set(x.keys).union(y.keys).filter { x[$0] != y[$0] }.sorted()) at beat \(String(format: "%.3f", band.beat))"
            }
            if a.sceneQueued != b.sceneQueued { return "waiting scene \(a.sceneQueued ?? -9) / \(b.sceneQueued ?? -9)" }
            let x = page(a).euclideousUndo, y = page(b).euclideousUndo
            if x.past != y.past { return "steps back: \(x.past.count) / \(y.past.count), alike up to \(zip(x.past, y.past).prefix { $0 == $1 }.count)" }
            if x.future != y.future { return "steps forward: \(x.future.count) / \(y.future.count)" }
            if page(a).euclideousLines != a.uiEuclideousLines() || page(b).euclideousLines != b.uiEuclideousLines() { return "a page that is not its document" }
            let s = left.steps; if s.undo != page(b).canUndo || s.redo != page(b).canRedo { return "arrows \(s) / \(page(b).canUndo), \(page(b).canRedo)" }
            let m = band.heard(0), n = band.heard(1)
            if m != n { let i = m.indices.first { $0 >= n.count || m[$0] != n[$0] } ?? m.count; return "notes (\(m.count) / \(n.count)), from number \(i): \(m.dropFirst(i).prefix(2).map { "\($0.at) c\($0.cable) \($0.bytes)" }) against \(n.dropFirst(i).prefix(2).map { "\($0.at) c\($0.cable) \($0.bytes)" })" }
            return nil
        }
        /// The one session in both, nothing to go back to in either.
        func fresh(revert: Int = 0, _ change: (inout PluginState) -> Void = { _ in }) {
            band.playing = false; band.step(10)
            for u in [a, b, other] { u.resetToFreshInit(); u.editDocument { Band.fill(&$0); $0.euclideousHostStopBehavior = .stop; $0.fourfoldSceneRevert = revert == 0 ? nil : revert; change(&$0) }; u.publishNowForTests() }
            band.turn(); band.seek(0); band.step(2); band.hold(); band.step(4); wait(0.35)
            FourfoldRootView.ask(a) { $0.historyMoved(clearStack: true) }; own.historyMoved(clearStack: true); band.step(6); wait(0.3); band.forget()      // (a session with the same lanes and other scenes leaves the history standing: main's own behaviour, `Docs/pending-tasks.md`)
        }
        /// An edit on the page itself, as every one of its controls makes one.
        func edit(_ v: FourfoldRootView, _ hits: Int) {
            v.applyLandedLockSnaps(); var l = v.euclideousLines; guard l[1].pulses != hits else { return }
            v.euclideousRecordUndo(coalesceKey: nil); l[1].pulses = hits; v.setEuclideousLines(l); v.au?.editDocument { $0.euclideousLines = l }; v.publish()
        }
        func undo() { left.undo(); if own.m.canUndo { own.euclideousUndoAction() } }
        func redo() { left.redo(); if own.m.canRedo { own.euclideousRedoAction() } }

        // ── one at a time, on an instance whose page no window has ever shown. (A first undo writes out what the session had left at its default, here as there: so what sounds is compared with what sounded, not every stored word)
        func music(_ u: FourfoldAudioUnit) -> [String] { let d = u.uiSceneDocument(); return ["\(d.euclideousLinesResolved)", "\(d.euclideousRiffResolved)", "\(d.euclideousKeyRoot ?? 0)", "\(d.fourfoldActiveScene ?? -1)", "\(d.fourfoldScenesResolved)", "\(u.uiSceneEdited())"] }
        fresh(); check(same() == nil && !left.steps.undo && !left.steps.redo, "they begin alike, with nothing to undo: \(same() ?? "")"); let begin = music(a)
        left.tap(1); own.sceneTap(1); settle(); check(a.uiSceneTab().active == 1 && left.steps.undo && page(a).euclideousUndo.past.count == 1 && same() == nil, "a scene loaded from the Controller is one step: \(same() ?? "as on its own page")"); let two = music(a)
        undo(); settle(); check(a.uiSceneTab().active == 3 && music(a) == begin && same() == nil, "\u{21B6} brings back all that was there: \(same() ?? "as there")"); check(left.steps == (undo: false, redo: true), "…and only \u{21B7} is left")
        redo(); settle(); check(music(a) == two && two != begin && same() == nil, "\u{21B7}: \(same() ?? "as there")")
        left.capture(8); own.sceneCapture(8); settle(); check(a.uiSceneTab().active == 8 && a.uiScene(8) != nil && a.uiSceneTab().edited == false && same() == nil, "a long press on an empty slot captures there: \(same() ?? "as on its own tab")")
        FourfoldRootView.ask(a) { edit($0, 13) }; edit(own, 13); settle(); let was = a.uiScene(2); left.capture(2); own.sceneCapture(2); settle()
        check(a.uiScene(2) != was && a.uiSceneTab().active == 2 && same() == nil, "…and on a filled one, over what was there: \(same() ?? "as there")"); undo(); settle(); check(a.uiScene(2) == was && a.uiSceneTab().active == 8 && a.uiSceneTab().edited && same() == nil, "\u{21B6} gives the slot back: \(same() ?? "as there")")
        left.capture(1); own.sceneCapture(1); settle(); check(!left.steps.redo && same() == nil, "something new: nothing is left to do again: \(same() ?? "")")
        var n = 0; while left.steps.undo, n < 60 { undo(); settle(); n += 1; if let d = same() { check(false, "on the way back, step \(n): \(d)"); break } }
        check(n == 4 && music(a) == begin && a.uiScene(8) == nil, "\u{21B6} \(n) times: back at the beginning, nothing captured"); left.undo(); check(same() == nil, "…once more: nothing")
        n = 0; while left.steps.redo, n < 60 { redo(); settle(); n += 1 }; check(n == 4 && a.uiScene(8) != nil && same() == nil, "\u{21B7} \(n) times: \(same() ?? "all of it again")")

        // playing: a scene that lands by itself is a step the arrow knows of, with no window and no other touch
        fresh(); band.playing = true; band.to(5.2); left.tap(2); own.sceneTap(2); band.step(3); check(a.sceneQueued == 2 && !left.steps.undo, "playing, it waits: no step yet"); band.to(8.3); settle()
        check(a.uiSceneTab().active == 2 && left.steps.undo && same() == nil, "it lands: \u{21B6} lights: \(same() ?? "as there")"); undo(); band.to(12.2); settle(); check(a.uiSceneTab().active == 3 && same() == nil && band.heard(0).count > 20, "\u{21B6} while it plays: \(same() ?? "the same \(band.heard(0).count) messages")")

        // lanes that no page has ever looked at have no restart chains: a scene captured in them must not read "edited" when a page has
        do {
            let bare = Band.unit("m3:1", scenes: 0), alone = Band([bare]); bare.editDocument { var l = $0.euclideousLinesResolved; l[0].pulses = 7; $0.euclideousLines = l }; bare.publishNowForTests(); alone.step(6)
            let none = bare.uiEuclideousLines().allSatisfy { !$0.usesRestartChains }; FourfoldRootView.ask(bare) { $0.sceneCapture(0) }; alone.step(6)
            check(none && bare.uiSceneTab().active == 0 && !bare.uiSceneTab().edited && bare.uiEuclideousLines().allSatisfy { $0.usesRestartChains }, "a session no page has ever shown: its lanes get their restart chains before the capture")
            let d = InstanceWindow.Desk(); d.plug = InstanceWindow.Plug(bare); let g = glass(d); d.show(true); wait(0.8); check(!bare.uiSceneTab().edited, "…so that, its window opened, the scene doesn't read \u{201C}edited\u{201D}"); d.show(false); g.isHidden = true; wait(0.2); bare.deallocateRenderResources(); FourfoldInstanceList.shared.leave(bare)
        }
        // KEEP PLAYING is a page's to say: what the Controller asks of one that no window has shown doesn't start it with the host stopped
        do {
            let still = Band.unit("m4:1"), alone = Band([still]); still.editDocument { $0.euclideousHostStopBehavior = .keepPlaying }; still.publishNowForTests(); alone.step(4); alone.hold(); alone.step(60); let before = alone.heard(0).count
            FourfoldRootView.ask(still) { $0.sceneTap(1) }; FourfoldRootView.ask(still) { $0.sceneCapture(9) }; FourfoldRootView.ask(still) { $0.euclideousUndoAction() }; alone.step(120); check(before == 0 && alone.heard(0).isEmpty, "the host stopped, keys held, KEEP PLAYING: an instance no window has shown is as silent after a scene, a capture and an undo as before (\(alone.heard(0).count))")
            still.deallocateRenderResources(); FourfoldInstanceList.shared.leave(still)
        }
        // random mode, lock mode: nothing
        fresh(); left.tap(1); own.sceneTap(1); settle(); a.setScenePaused(true, seq: true); let held = a.uiSceneDocument(); left.capture(7); left.undo(); left.redo(); check(a.uiSceneDocument() == held && left.steps == (undo: false, redo: false), "random or lock mode: no capture, no undo, and the arrows are off"); a.setScenePaused(false, seq: false); check(left.steps.undo, "…until it is left")
        // a window that is away asks for nothing
        window.onScreen = false; left.capture(7); left.undo(); check(a.uiSceneDocument() == held, "a Controller's window that is away does nothing"); window.onScreen = true
        // another session behind it: no way back into the old one
        fresh(); left.tap(1); own.sceneTap(1); settle(); check(left.steps.undo, "(a step)"); let next = Band.unit(nil, scenes: 5); next.joinsInstances = false; next.editDocument { $0.euclideousKeyRoot = 7; $0.euclideousHostStopBehavior = .stop }; let session = next.fullState
        for u in [a, b] { u.fullState = session }; wait(0.4); let new = a.uiSceneDocument(); left.undo(); settle(); check(a.uiSceneDocument() == new && !left.steps.undo, "the host has opened another session: \u{21B6} does not bring the old one back, and goes dark")
        left.tap(0); own.sceneTap(0); settle(); check(page(a).euclideousUndo.past.count == 1 && same() == nil, "…and the next scene is its first step: \(same() ?? "as there")")

        // ── what the adversarial review found (2026-12-26)
        func leave(_ u: FourfoldAudioUnit) { u.deallocateRenderResources(); FourfoldInstanceList.shared.leave(u) }
        do {      // the host moves parameters behind a closed window; then a scene from the Controller: \u{21B6} brings back what played just before it, not what the page last showed
            let u = Band.unit("m6:1"), alone = Band([u]), d = InstanceWindow.Desk(); d.plug = InstanceWindow.Plug(u); let g = glass(d); d.show(true); wait(0.8); d.show(false); wait(0.3); let shown = u.uiEuclideousLines()[1].pulses
            u.parameterTree?.parameter(withAddress: 1101)?.value = AUValue(shown == 9 ? 10 : 9); u.parameterTree?.parameter(withAddress: 2)?.value = 0; alone.step(6); wait(0.1); let before = music(u); check(u.uiEuclideousLines()[1].pulses != shown && !u.uiRiffMaster(), "(the host moves HITS and PLAY RIFF with the window closed)")
            FourfoldRootView.ask(u) { $0.sceneTap(1) }; alone.step(6); check(u.uiSceneTab().active == 1, "(a scene)"); FourfoldRootView.ask(u) { $0.euclideousUndoAction() }; alone.step(6)
            check(music(u) == before && !u.uiRiffMaster(), "the host's parameters moved while the window was closed: \u{21B6} after a scene brings back what played before it"); d.show(true); wait(0.6); check(music(u) == before && page(u).euclideousLines == u.uiEuclideousLines(), "…and its window, opened again, shows that"); d.show(false); g.isHidden = true; wait(0.2); leave(u)
        }
        do {      // to look at an instance changes nothing in it (§3.7), and a Controller's window that is away shows nothing
            let still = Band.unit("m7:1"), alone = Band([still]); still.editDocument { $0.euclideousHostStopBehavior = .keepPlaying }; still.publishNowForTests(); alone.step(4); alone.hold(); alone.step(30)
            state.choose(still.instanceID!, .right); state.show(.riff, .right); let v = FourfoldViewVisibility(); v.onScreen = false; let g = glass(UIHostingController(rootView: FourfoldControllerPage(state: state, visibility: v))); wait(0.8)
            check(!page(still).windows.any, "a grid made while the Controller's window is away is away too"); v.onScreen = true; wait(0.6); check(page(still).windows.any && page(still).scenePageLoaded, "…and there as the window comes")
            for t in [FourfoldControllerTab.riff, .lanes, .out, .scenes] { state.show(t, .right); wait(0.5); alone.step(120) }; check(alone.heard(0).isEmpty, "the host stopped, keys held, KEEP PLAYING: its RIFF, its lanes and its outputs looked at on the Controller, an instance whose own window has never been open stays silent (\(alone.heard(0).count))")
            state.show(.lanes, .right); wait(0.5); let d = InstanceWindow.Desk(); d.plug = InstanceWindow.Plug(still); let own = glass(d); d.show(true); wait(0.6); alone.step(120); check(!alone.heard(0).isEmpty, "…and plays on once its own window is open beside its lanes on the Controller (\(alone.heard(0).count))"); d.show(false); own.isHidden = true; state.show(.scenes, .right)
            state.choose(other.instanceID!, .right); g.isHidden = true; wait(0.3); leave(still)
        }
        do {      // a session that could not be opened: the original is kept until something is changed, and nothing is changed from here before its own window has said so
            let doc = "com.paulbarrett.fourfold.document", original = Data("not a session".utf8), u = Band.unit("m8:1"), alone = Band([u]); u.fullState = [doc: original]; alone.step(4); state.choose(u.instanceID!, .right); let right = FourfoldControllerScenes(state, .right, window: window)
            right.capture(0); right.undo(); right.set(.now); check(right.unit === u && right.look?.paused == true && right.closed && u.fullState?[doc] as? Data == original, "a session that could not be opened: its side takes no touch, and the original is kept"); _ = u.takeUnreadableNotice(); check(right.look?.paused == false && !right.closed, "…until its own window has told")
            // it comes while the side shows the lanes, and the side hears of it; its own window tells, though a part of its page was there first
            u.fullState = other.fullState; alone.step(4); wait(0.2); state.show(.lanes, .right); let v = FourfoldViewVisibility(), g = glass(UIHostingController(rootView: FourfoldControllerPage(state: state, visibility: v))); wait(0.6); var told = 0; let ear = right.objectWillChange.sink { told += 1 }
            check(!right.closed && page(u).windows.any, "(another session, its lanes on the Controller)"); told = 0; u.fullState = [doc: original]; check(told > 0 && right.closed, "one that can't be opened comes while they show: the side is told in the same turn, and takes no touch"); ear.cancel()
            let d = InstanceWindow.Desk(); d.plug = InstanceWindow.Plug(u); let own = glass(d); d.show(true); wait(0.9); check(!u.hasSomethingToSay && !right.closed && u.fullState?[doc] as? Data == original, "…its own window, opened beside them, says so; the original is kept still"); d.show(false); own.isHidden = true; g.isHidden = true; wait(0.2)
            state.show(.scenes, .right); state.choose(other.instanceID!, .right); leave(u)
        }
        do {      // a stroke over VEL/GATE as a scene lands: what it sets from then on is set in the new scene's grid, and is a step of its own
            func paint(_ c: Int, _ v: Int, _ first: Bool) { FourfoldRootView.ask(a) { $0.setVelGate(.vel, column: c, level: v, newStep: first) } }
            func grid() -> [Int] { a.uiVelocityGrid() }
            fresh(); paint(0, 1, true); left.capture(8); left.tap(1); settle(); let plain = grid(); left.tap(8); settle(); let other = grid(); left.tap(1); settle(); let steps = page(a).euclideousUndo.past.count
            paint(3, 2, true); paint(4, 2, false); let before = grid(); check(before == euclideousVelocityGridSet(euclideousVelocityGridSet(plain, column: 3, level: 2), column: 4, level: 2) && page(a).euclideousUndo.past.count == steps + 1, "a stroke over VEL is one step"); left.tap(8); settle(); paint(5, 3, false); paint(6, 3, false)
            check(plain != other && grid() == euclideousVelocityGridSet(euclideousVelocityGridSet(other, column: 5, level: 3), column: 6, level: 3), "…a scene lands under it: the rest of the stroke is painted in that one's grid, and what it had before is not carried over \(grid())")
            left.undo(); settle(); check(grid() == other && a.uiSceneTab().active == 8, "…\u{21B6}: the scene as it came"); left.undo(); settle(); check(grid() == before && a.uiSceneTab().active == 1, "…and once more: the stroke before it")
        }
        fresh(); let kept = a.uiSceneDocument(); left.capture(5, of: page(b).number); left.tap(1, of: page(b).number); check(a.uiSceneDocument() == kept, "a press that began on another instance does nothing to this one"); left.capture(5, of: page(a).number); check(a.uiScene(5) != nil, "(its own does)")
        left.touched(1); check(a.scenesHeld, "a finger on the side holds REVERT off"); left.performs(1); check(!a.scenesHeld, "…but not one that only performs, as on the page"); left.touched(2); check(a.scenesHeld, "…though another beside it does"); left.performs(0); left.touched(0); check(!a.scenesHeld, "(lifted)")

        // ── test 5 at random, four times over: whatever shows the first one's page
        enum Shown: String, CaseIterable { case never = "no window has shown its page", open = "its own window open", closed = "its own window closed", grid = "its RIFF on the Controller" }
        struct Seeded: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var x = s; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; return x ^ (x >> 33) } }
        let seat = InstanceWindow.Desk(); seat.plug = InstanceWindow.Plug(a); var chair: UIWindow?, table: UIWindow?
        for w in Shown.allCases {
            if w == .open { chair = glass(seat) }
            if w == .grid { state.show(.riff, .left); table = glass(UIHostingController(rootView: FourfoldControllerPage(state: state, visibility: FourfoldViewVisibility()))) }
            seat.show(w == .open); wait(w == .never ? 0.1 : 1.5); check(page(a).windows.any == (w == .open || w == .grid) && page(a).everShown == (w != .never), "(\(w.rawValue))")
            var differ: [String] = [], landed = 0, steps = 0, captures = 0, undone = 0
            for seed in 1...8 {
                var rng = Seeded(s: UInt64(seed) &* 104_729); fresh(revert: [0, 0, 1, 2].randomElement(using: &rng)!); band.playing = true; band.step(3)
                for i in 0..<36 where differ.isEmpty {
                    switch Int.random(in: 0..<16, using: &rng) {
                    case 0...3: let s = Int.random(in: 0..<6, using: &rng); left.tap(s); own.sceneTap(s)
                    case 4, 5: let s = Int.random(in: 0..<9, using: &rng); left.capture(s); own.sceneCapture(s); captures += 1
                    case 6...8: undo(); undone += 1
                    case 9: redo()
                    case 10, 11: let h = Int.random(in: 1..<16, using: &rng); FourfoldRootView.ask(a) { edit($0, h) }; edit(own, h)
                    case 12: let v = FourfoldSceneSwitch.allCases.randomElement(using: &rng)!; left.set(v); own.sceneSetSwitch(v)
                    case 13: let v = FourfoldScenePlayheads.allCases.randomElement(using: &rng)!; left.set(v); own.sceneSetPlayheads(v)
                    case 14: band.playing = !band.playing || Bool.random(using: &rng)
                    default: band.seek(Double(Int.random(in: 0..<40, using: &rng)))
                    }
                    settle(); let token = a.sceneLandedToken(); play(Int.random(in: 1...110, using: &rng)); settle(); if a.sceneLandedToken() != token { landed += 1 }
                    if let d = same() { differ.append("seed \(seed), number \(i): \(d)") }
                }
                guard differ.isEmpty else { break }
                band.playing = false; band.step(20); settle(); steps += page(a).euclideousUndo.past.count
                var k = 0; while left.steps.undo, k < 60, differ.isEmpty { undo(); settle(); k += 1; if let d = same() { differ.append("seed \(seed), back \(k): \(d)") } }
                k = 0; while left.steps.redo, k < 60, differ.isEmpty { redo(); settle(); k += 1; if let d = same() { differ.append("seed \(seed), again \(k): \(d)") } }
            }
            check(differ.isEmpty && landed > 20 && steps > 50, "\(w.rawValue): 8 × 36 things at random and all the way back and forth, from the Controller as on its own page: \(landed) landings, \(captures) captures, \(undone) undone on the way, \(steps) steps left, \(differ.isEmpty ? "all the same" : "\(differ)")")
            check(band.hanging(0) + band.hanging(1) == 0, "…no note is left on (\(band.hanging(0)), \(band.hanging(1)))")
        }
        bench.isHidden = true; chair?.isHidden = true; table?.isHidden = true
        fputs("HISTORY CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))") — \(checks) checks\n", stderr)
    }
}
