//  GridChecks.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §4 on the REAL audio units (`sh Scripts/fourfold-harness/run.sh --grids`). Two instances with one session under one host: the first is worked from a Controller, the second, which has no page, by the calls
//  its own SCENES tab makes. (The first has none either at first; at random they also run with its page open, with its window closed again, and with a grid of its page on the Controller.) After everything done to them they must hold the same document, wait for the same scene, and have sent the same bytes at the same samples. (Real fingers on real windows: `controller-ui.sh`.)

import AudioToolbox
import Combine
import SwiftUI
import UIKit

/// The calls of the SCENES tab (`FourfoldRootView.sceneTap`, `sceneSet…`, `sceneHoldNow`), without its page.
private struct Tab {
    let u: FourfoldAudioUnit
    func tap(_ s: Int) { guard !u.scenesPaused, u.uiScene(s) != nil else { return }; u.sceneSettle(); _ = u.takeSceneLog(); u.sceneTap(s); u.sceneSettle(); _ = u.takeSceneLog() }
    func set(_ v: FourfoldSceneSwitch) { if !u.scenesPaused { u.sceneSetSwitch(v) } }
    func set(_ v: FourfoldScenePlayheads) { if !u.scenesPaused { u.sceneSetPlayheads(v) } }
    func setRevert(_ v: Int) { if !u.scenesPaused { u.sceneSetRevert(v) } }
    func touched(_ n: Int) { u.setSceneHeld(n > 0) }
}

extension Host {
    func gridChecks() {
        timer?.invalidate()
        var fails = 0, checks = 0
        func check(_ ok: Bool, _ what: String) { checks += 1; fputs("GRIDS \(ok ? "ok  " : "FAIL") \(what)\n", stderr); if !ok { fails += 1 } }
        let window = FourfoldViewVisibility(), state = FourfoldControllerState()
        var a: FourfoldAudioUnit! = Band.unit("m1:1"), b: FourfoldAudioUnit! = Band.unit("m5:1"), other: FourfoldAudioUnit! = Band.unit("m2:1"), alone: FourfoldAudioUnit! = Band.unit("m3:1")
        b.joinsInstances = false; alone.joinsInstances = false                                       // on no list: no Controller ever sees these two
        var band: Band! = Band([a, b, other, alone]); band.turn()
        let left = FourfoldControllerScenes(state, .left, window: window), right = FourfoldControllerScenes(state, .right, window: window)
        check(left.unit === a && right.unit === other, "the two sides hold the two instances on the list")
        var tab = Tab(u: b)
        /// Both do it; then both must be in the same state.
        func same() -> String? {
            if a.uiSceneDocument() != b.uiSceneDocument() {
                func fields(_ u: FourfoldAudioUnit) -> [String: NSObject] { (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(u.uiSceneDocument())) as? [String: NSObject]) ?? [:] }
                func scene(_ u: FourfoldAudioUnit) -> String { let t = u.uiSceneTab(); return "scene \(t.active.map { $0 + 1 } ?? 0)\(t.edited ? " edited" : ""), revert \(t.revert)" }
                let x = fields(a), y = fields(b); return "documents in \(Set(x.keys).union(y.keys).filter { x[$0] != y[$0] }.sorted()): \(scene(a)) / \(scene(b)) at beat \(String(format: "%.3f", band.beat))"
            }
            if a.sceneQueued != b.sceneQueued { return "waiting scene \(a.sceneQueued ?? -9) / \(b.sceneQueued ?? -9)" }
            let x = band.heard(0), y = band.heard(1)
            if x != y { let i = x.indices.first { $0 >= y.count || x[$0] != y[$0] } ?? x.count; return "notes (\(x.count) / \(y.count)), from number \(i): \(x.dropFirst(i).prefix(3).map { "\($0.at) c\($0.cable) \($0.bytes)" }) against \(y.dropFirst(i).prefix(3).map { "\($0.at) c\($0.cable) \($0.bytes)" })" }
            return nil
        }
        func fresh(_ sw: FourfoldSceneSwitch = .bar, _ heads: FourfoldScenePlayheads = .restart, revert: Int = 0) {
            left.touched(0); tab.touched(0); band.playing = false; band.step(10)
            for u in band.units { u.resetToFreshInit(); u.editDocument { Band.fill(&$0); $0.euclideousHostStopBehavior = .stop }; u.publishNowForTests(); u.setScenePaused(false, seq: false) }      // (KEEP PLAYING, the usual, is the page's alone: of two instances under a host that has stopped, the one with a page plays held notes on, and there is nothing to compare)
            band.turn(); band.seek(0); band.step(2); band.hold(); band.step(4)
            left.set(sw); tab.set(sw); left.set(heads); tab.set(heads); left.setRevert(revert); tab.setRevert(revert); band.step(6); band.forget()
        }
        func both(_ f: (FourfoldAudioUnit) -> Void) { f(a); f(b) }

        // ── §4.2 each touch once
        fresh(); left.tap(1); tab.tap(1)
        check(a.uiSceneTab().active == 1 && same() == nil, "stopped, a tap loads at once: \(same() ?? "the same document as on the tab")")
        check(left.look?.scenes.active == 1, "…and the side shows it in the same turn")
        left.tap(9); tab.tap(9); check(a.uiSceneTab().active == 1 && same() == nil, "an empty slot does nothing")
        for (sw, heads) in [(.bar, .restart), (.bar, .carry), (.now, .restart), (.now, .carry)] as [(FourfoldSceneSwitch, FourfoldScenePlayheads)] {
            fresh(sw, heads); band.playing = true; band.to(5.3); left.tap(2); tab.tap(2)
            let waits = a.sceneQueued == 2 && left.look?.scenes.queued == 2
            band.to(12.1); check(waits && a.uiSceneTab().active == 2 && a.sceneQueued == nil && same() == nil && band.heard(0).count > 20, "\(sw.rawValue), \(heads.rawValue): the scene waits, lands, and \(same().map { "DIFFERS in its \($0)" } ?? "sends the same \(band.heard(0).count) messages as from the tab")")
        }
        fresh(); band.playing = true; band.to(5); left.tap(2); tab.tap(2); band.step(3); left.tap(2); tab.tap(2); band.to(9)
        check(a.uiSceneTab().active == 3 && a.sceneQueued == nil && same() == nil, "BAR: a second tap on the waiting slot calls it off")
        fresh(); band.playing = true; band.to(5); left.tap(2); tab.tap(2); band.step(3); left.tap(0); tab.tap(0); band.to(9); check(a.uiSceneTab().active == 0 && same() == nil, "BAR: another slot takes the place of the one that waits")
        fresh(); band.playing = true; band.to(5); left.tap(2); tab.tap(2); band.playing = false; band.step(12); check(a.uiSceneTab().active == 2 && same() == nil, "the host stops while one waits: it loads")

        // ── REVERT, with and without a finger (§4.7)
        func edit(_ hits: Int) { both { u in u.editDocument { var l = $0.euclideousLinesResolved; l[1].pulses = hits; $0.euclideousLines = l }; u.publishNowForTests() } }
        fresh(.bar, .restart, revert: 1); band.playing = true; band.to(5); edit(13); band.step(6)
        check(left.look?.scenes.edited == true, "an edit on the instance lights \u{201C}edited\u{201D} on the side"); band.to(8.5); check(left.look?.scenes.edited == false && same() == nil, "REVERT 1 BAR brings the scene back on the line")
        fresh(.bar, .restart, revert: 1); band.playing = true; band.to(5); edit(13); left.touched(1); tab.touched(1); band.to(10); let held = left.look?.scenes.edited == true && same() == nil
        left.touched(0); tab.touched(0); band.to(12.5); check(held && left.look?.scenes.edited == false && same() == nil, "a finger on the Controller holds it off, as one on the page; lifted, it comes on the next bar line")
        fresh(.bar, .restart, revert: 1); band.playing = true; band.to(5); both { u in u.editDocument { var l = $0.euclideousLinesResolved; l[1].pulses = 13; $0.euclideousLines = l }; u.publishNowForTests() }; right.touched(2); band.to(8.5)
        check(left.look?.scenes.edited == false && same() == nil, "§4.6: fingers on the other side don't"); right.touched(0)

        // ── who is told, and when
        var toldLeft = 0, toldPage = 0; final class Page { }; var page: Page! = Page(); let ear = left.objectWillChange.sink { toldLeft += 1 }
        fresh(); a.watchScenes(page, everyEdit: false) { toldPage += 1 }; alone.watchScenes(page, everyEdit: false) { toldPage += 1000 }; toldLeft = 0
        left.tap(1); check(toldPage > 0, "a tap on the Controller is told to the instance's page in the same turn"); toldPage = 0; toldLeft = 0; a.sceneTap(2); check(toldLeft > 0, "…and one on the page to the Controller")
        toldPage = 0; toldLeft = 0; a.editDocument { $0.euclideousKeyRoot = 3 }; check(toldLeft == 1 && toldPage == 0, "an edit is told to the Controller (\(toldLeft)), and not to the page that made it (\(toldPage))")
        band.step(6); toldLeft = 0; band.step(60); check(toldLeft == 0, "nothing happens: nothing is told (\(toldLeft) in 60 ticks)")
        band.playing = true; band.step(3); check(toldLeft > 0 && left.look?.running == true, "the host starts: the side knows"); toldLeft = 0; toldPage = 0; left.tap(0); band.step(3); toldLeft = 0; toldPage = 0; band.to(4.2)
        check(toldLeft > 0 && toldPage > 0 && a.uiSceneTab().active == 0, "a scene that lands by itself is told to both")
        toldPage = 0; alone.sceneTap(1); alone.sceneSetRevert(2); alone.setScenePaused(true, seq: true); alone.setScenePaused(false, seq: false); band.step(6); check(toldPage < 1000, "THE RULE: with no Controller on an instance, its page is told nothing")
        a.unwatchScenes(page); alone.unwatchScenes(page); page = nil; ear.cancel()

        // ── §4.10, and the window that goes away with a finger on it
        fresh(); a.setScenePaused(true, seq: true); let was = a.uiSceneDocument(); left.tap(1); left.set(.now); left.set(.carry); left.setRevert(4)
        check(left.look?.paused == true && a.uiSceneDocument() == was, "random or lock mode: the side reads paused, and no touch does anything"); a.setScenePaused(false, seq: false); check(left.look?.paused == false, "…until the instance leaves it")
        func holds(_ u: FourfoldAudioUnit) -> Bool { u.scenesHeld }
        left.touched(1); check(holds(a) && !holds(other), "a finger on the left holds the left's instance"); window.onScreen = false; check(!holds(a), "the window goes away: the finger is off it"); toldLeft = 0; let deaf = left.objectWillChange.sink { toldLeft += 1 }; a.editDocument { $0.euclideousKeyRoot = 5 }
        check(toldLeft == 0, "…and it asks for nothing while it is away"); left.tap(1); check(a.uiSceneTab().active != 1, "…nor does anything"); window.onScreen = true; check(toldLeft == 1 && left.look?.scenes.edited == true, "back, it shows the instance as it is now"); deaf.cancel()
        a.setSceneHeld(true); left.touched(1); left.touched(0); check(holds(a), "a finger on the instance's own page still counts when the Controller's lifts"); a.setSceneHeld(false); check(!holds(a), "…until it lifts too")
        left.touched(1); state.choose(other.instanceID!, .left); check(left.unit === other && right.unit === a && holds(other) && !holds(a), "the sides swap under a finger: it holds the instance that is there now"); left.touched(0); state.choose(a.instanceID!, .left); check(!holds(other) && !holds(a), "…and nothing sticks")
        autoreleasepool { let w = FourfoldViewVisibility(); var third: FourfoldControllerScenes? = FourfoldControllerScenes(state, .left, window: w); third!.touched(1); third = nil }; band.step(1); check(!holds(a), "a Controller's window that is simply gone holds nothing a tick later")

        // ── test 5 at random: whatever is done, in whatever order, the two stay the same. Four times over: the first instance has never had a page; its page is open; its page has been open and its window is closed; and so, with the RIFF grid of that
        // page on the Controller. (A page puts its own chain in the instance after every scene that lands, wherever it is shown, or nowhere. The second never has one.)
        enum Window: String, CaseIterable { case never = "no page yet", open = "its own window open", closed = "its own window closed", grid = "its RIFF on the Controller" }
        let sessions: [[String: Any]?] = (0..<3).map { k in let u = Band.unit(nil, scenes: 3 + k); u.joinsInstances = false; u.editDocument { $0.euclideousHostStopBehavior = .stop; $0.euclideousKeyRoot = 2 * k; $0.euclideousSoloMask = k == 0 ? nil : UInt8(1 << k); $0.euclideousPartSoloMask = k == 2 ? 0b0011_0000 : nil }; return u.fullState }
        var desk: InstanceWindow.Desk?, glass: UIWindow?, table: UIWindow?
        struct Seeded: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var x = s; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; return x ^ (x >> 33) } }
        for w in Window.allCases {
            if w == .open {
                let d = InstanceWindow.Desk(); d.plug = InstanceWindow.Plug(a); desk = d; let first = d.plug.visibility.hostHasShown      // UNSEEN WINDOWS (2026-12-29): the host has not said yet that it shows a window, so nothing is held
                glass = (UIApplication.shared.connectedScenes.first as? UIWindowScene).map { UIWindow(windowScene: $0) }; glass?.rootViewController = d; glass?.makeKeyAndVisible(); d.show(true); RunLoop.main.run(until: Date().addingTimeInterval(2))
                let next = InstanceWindow.Plug(a).visibility      // (a second view of it, made and never shown: nothing mounts it)
                check(first && d.plug.visibility.hostHasShown && !next.hostHasShown, "(a window its host has made moves no light until the host shows it, once the host has shown one: the first \(first ? "not held" : "held"), a later one \(next.hostHasShown ? "not held" : "held"))")
            }
            if w == .grid {
                state.show(.riff, .left); state.show(.riff, .right); table = (UIApplication.shared.connectedScenes.first as? UIWindowScene).map { UIWindow(windowScene: $0) }
                table?.rootViewController = UIHostingController(rootView: FourfoldControllerPage(state: state, visibility: FourfoldViewVisibility())); table?.makeKeyAndVisible()
            }
            desk?.show(w == .open); RunLoop.main.run(until: Date().addingTimeInterval(w == .grid ? 2 : 0.5))
            if w == .grid { let m = a.page as? FourfoldModel, n = other.page as? FourfoldModel; check(m?.windows.any == true && n?.windows.any == true && m !== n, "(\(w.rawValue): its page is on screen there, and the other side's is the other's)") }
            if let v = desk?.plug.visibility { check(v.laidOutView.width > 300 && v.onScreen == (w == .open), "(\(w.rawValue): the page is \(Int(v.laidOutView.width)) wide, \(v.onScreen ? "on screen" : "away"))") }
            var differ: [String] = [], landed = 0, messages = 0, stuck = 0, unread = 0
            /// A page on screen takes up what comes from outside within a quarter of a second, and sends its lanes again. In a host nothing of that falls together; here the song runs faster than the page's clock, and lanes sent in the last 60 ms before a line put a REVERT off by one
            /// (an edit "still arriving", `FourfoldSceneDirector`), the first instance's and not its twin's. So the song waits for the page.
            func pageCatchesUp() { if w == .open || w == .grid { RunLoop.main.run(until: Date().addingTimeInterval(0.3)) } }
            for seed in 1...14 {
                var rng = Seeded(s: UInt64(seed) &* 7919); fresh(Bool.random(using: &rng) ? .now : .bar, Bool.random(using: &rng) ? .carry : .restart, revert: [0, 1, 2].randomElement(using: &rng)!); pageCatchesUp(); band.playing = true
                for n in 0..<40 {
                    switch Int.random(in: 0..<16, using: &rng) {
                    case 0...4: let s = Int.random(in: 0..<6, using: &rng); left.tap(s); tab.tap(s)
                    case 5: let v = FourfoldSceneSwitch.allCases.randomElement(using: &rng)!; left.set(v); tab.set(v)
                    case 6: let v = FourfoldScenePlayheads.allCases.randomElement(using: &rng)!; left.set(v); tab.set(v)
                    case 7: let v = fourfoldSceneRevertValues.randomElement(using: &rng)!; left.setRevert(v); tab.setRevert(v)
                    case 8, 9: edit(Int.random(in: 1..<16, using: &rng)); pageCatchesUp()
                    case 10: let f = Int.random(in: 0..<3, using: &rng); left.touched(f); tab.touched(f)
                    case 11: band.playing = !band.playing || Bool.random(using: &rng)                          // (stopped it soon starts again: most of what can differ happens while it plays)
                    case 12: let hits = AUValue(Int.random(in: 1..<16, using: &rng)); both { $0.parameterTree?.parameter(withAddress: 1101)?.value = hits }; pageCatchesUp()              // the host moves a parameter
                    case 13: let k = Int.random(in: 0..<3, using: &rng); both { $0.fullState = sessions[k] }; pageCatchesUp()                                                             // …opens another session, two of them with a solo in it
                    default: band.seek(Double(Int.random(in: 0..<40, using: &rng)))
                    }
                    let token = a.sceneLandedToken(); band.step(Int.random(in: 1...120, using: &rng)); if a.sceneLandedToken() != token { landed += 1 }
                    if let d = same() { differ.append("seed \(seed), step \(n): \(d)"); break }
                }
                left.touched(0); tab.touched(0); band.playing = false; band.step(20); messages += band.heard(0).count; stuck += band.hanging(0) + band.hanging(1); if a.scenePending { unread += 1 }
                if same() != nil || left.look?.scenes != { var t = b.uiSceneTab(); t.queued = b.sceneQueued; return t }() { differ.append("seed \(seed), at the end") }
            }
            check(differ.isEmpty && landed > 40 && messages > 4000, "\(w.rawValue): 14 × 40 things at random, from the Controller as from the tab: \(landed) landings, \(messages) messages, \(differ.isEmpty ? "all the same" : "\(differ)")"); check(stuck == 0, "…no note is left on (\(stuck))")
            if w != .never { check(unread == 0, "…and the page has read every landing (\(unread) of 14 left some)") }
        }
        // ── another session behind the closed window, and two scenes of it from the Controller before that window is opened again: the way back ends where that session began, and never leads into the old one
        do {
            let m = a.page as! FourfoldModel, wait = { (t: Double) in RunLoop.main.run(until: Date().addingTimeInterval(t)) }
            state.show(.scenes, .left); desk?.show(true); wait(0.6); fresh(); wait(0.5); left.tap(1); wait(0.2); left.tap(2); wait(0.2); check(m.euclideousUndo.past.count >= 2, "(two scenes loaded: \(m.euclideousUndo.past.count) undo steps)")
            desk?.show(false); wait(0.2); a.fullState = sessions[1]; let start = a.uiEuclideousLines(); left.tap(0); left.tap(1); band.step(6); wait(0.3); let doc = a.uiSceneDocument(); desk?.show(true); wait(0.6)
            check(m.euclideousUndo.past.count == 2 && a.uiSceneDocument() == doc && m.euclideousLines == a.uiEuclideousLines(), "another session behind a closed window, then two scenes of it from the Controller: opened again, its page holds those two steps (\(m.euclideousUndo.past.count))")
            left.undo(); left.undo(); left.undo(); wait(0.2); check(m.euclideousUndo.past.isEmpty && a.uiEuclideousLines() == start && !left.steps.undo, "…back twice, it is as the host opened it, and there is no way into the old one")
            left.tap(2); wait(0.2); check(m.euclideousUndo.past.count == 1, "…and the next scene is a step again"); desk?.show(false); wait(0.2); state.show(.riff, .left); wait(0.4)
        }
        // ── the grid moves, though the only window that shows its page is the Controller's; it goes with the tabs, and with its instance when the sides swap
        do {
            let m = a.page as! FourfoldModel, wait = { (t: Double) in RunLoop.main.run(until: Date().addingTimeInterval(t)) }
            func places(_ of: FourfoldModel? = nil) -> Int { fresh(); band.playing = true; var seen = Set<[Int]>(); for _ in 0..<60 { band.step(4); wait(0.02); seen.insert((of ?? m).euclideousRiffPositions) }; band.playing = false; band.step(6); return seen.count }
            var n = places(); check(n > 4, "the grid follows the walk (\(n) places seen)"); state.show(.scenes, .left); wait(0.3); n = places(); check(!m.windows.any && n == 1, "back on SCENES no window shows its page, and nothing looks for it (\(n))"); state.show(.stack, .left); wait(0.3); check(m.windows.any, "STACK: one does")
            state.show(.riff, .left); state.show(.scenes, .right); wait(0.4); state.choose(other.instanceID!, .left); wait(0.4); n = places(); check(state.tab(.right) == .riff && state.tab(.left) == .scenes && right.unit === a && m.windows.any && n > 4, "the sides swap: the grid goes over with its instance, and moves on (\(n))")
            state.choose(a.instanceID!, .left); wait(0.4); n = places(); check(left.unit === a && state.tab(.left) == .riff && n > 4, "…and back (\(n))")
            // OUT (2026-12-26): the lower-right panel by itself hears what the instance sends, and RATCH where its outputs stand, though only the Controller shows its page
            for t in [EuclideousSeqTab.out, .ratch, .cc] {
                state.show(.out, .left); state.show(panelTab: t, .left); wait(0.4); n = places(); let named = m.meters.out.model.labels.compactMap { $0 }.count
                check(m.windows.any && !m.windows.whole && n > 4 && named > 0, "OUT, its \(t.label): the page is looked at for it, and the notes it sends are named (\(n) places, \(named) buttons)")
            }
            state.show(panelTab: .out, .left); state.show(.riff, .left); wait(0.3)
            // the instance on the other side is replaced, in one turn, by another that has its ID: its grid is the new one's
            state.show(.riff, .right); wait(0.4); let id = other.instanceID!, was = (other.page as! FourfoldModel).number; other.deallocateRenderResources(); FourfoldInstanceList.shared.leave(other)
            let next = Band.unit("m2:1"); next.instanceID = id; try! next.allocateRenderResources(); wait(0.5)
            check(right.unit === next && next.instanceID == id && (next.page as? FourfoldModel).map { $0.number != was && $0.windows.any && $0.scenePageLoaded } == true && (other.page as! FourfoldModel).windows.any == false, "replaced in one turn by one with its ID: the grid is the new one's page")
            next.deallocateRenderResources(); FourfoldInstanceList.shared.leave(next); band.prepare(2); wait(0.5); n = places(other.page as? FourfoldModel); check(right.unit === other && (other.page as? FourfoldModel)?.windows.any == true && n > 4, "…and the first one's again, and moves on (\(n))")
            for (what, act) in [("opened", { desk?.show(true) }), ("hidden by its host, not taken away", { desk?.plug.view.isHidden = true; desk?.plug.visibility.onScreen = false }), ("shown again", { desk?.plug.view.isHidden = false; desk?.plug.visibility.onScreen = true }), ("closed", { desk?.show(false) })] as [(String, () -> Void)] {
                act(); wait(0.5); n = places(); check(n > 4, "its own window \(what): the grid on the Controller moves on (\(n))")
            }
        }

        // ── what the windows cost the main thread while everything plays: a page whose own window is closed must cost nothing more because the Controller shows a grid of it (it is not drawn again unseen)
        do {
            func cpu() -> Double { var t = timespec(); clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t); return Double(t.tv_sec) + Double(t.tv_nsec) / 1e9 }
            /// The main thread's share of the time. Now and then the simulator holds this loop up, for seconds on end (12 turns in 3 s where there are 100 to 160): hardly any music plays then, there is little to draw whatever is on show, and the reading says nothing. So it is taken again.
            func busy(_ what: String) -> Double {
                for _ in 0..<6 {
                    fresh(); band.playing = true; RunLoop.main.run(until: Date().addingTimeInterval(0.4)); let from = cpu(), began = CACurrentMediaTime(); var turns = 0
                    while CACurrentMediaTime() - began < 3 { band.step(2); RunLoop.main.run(until: Date().addingTimeInterval(0.015)); turns += 1 }
                    let share = (cpu() - from) / (CACurrentMediaTime() - began); band.playing = false; band.step(6)
                    fputs(String(format: "GRIDS      the main thread, %@: %.0f %% busy%@\n", what, share * 100, turns < 60 ? " (held up, \(turns) turns: once more)" : ""), stderr); if turns >= 60 { return share }
                }
                check(false, "the main thread, \(what): could be measured"); return 0
            }
            state.show(.scenes, .left); state.show(.scenes, .right); let none = busy("both sides on SCENES"); state.show(.riff, .right); let other = busy("RIFF of an instance with no window of its own")
            state.show(.scenes, .right); state.show(.riff, .left); let closed = busy("RIFF of one whose own window is closed"); state.show(.riff, .right); _ = busy("both on RIFF"); state.show(.stack, .left); state.show(.stack, .right); _ = busy("both on STACK")
            for t in [FourfoldControllerTab.velocity, .lanes] { state.show(t, .left); state.show(t, .right); _ = busy("both on \(t.label(drum: false))") }; state.show(lane: 1, .left); state.show(lane: 2, .right)
            for t in euclideousLaneStripOrder() { state.show(laneTab: t, .left); state.show(laneTab: t, .right); _ = busy("both on LANES, a lane's \(t.label) open on each") }
            for s in FourfoldControllerSide.allCases { state.show(lane: nil, s); state.show(laneTab: .rhythm, s) }
            for t in [EuclideousSeqTab.out, .ratch, .cc] { for s in FourfoldControllerSide.allCases { state.show(.out, s); state.show(panelTab: t, s) }; _ = busy("both on OUT, its \(t.label)") }
            for s in FourfoldControllerSide.allCases { state.show(panelTab: .out, s) }
            state.show(.riff, .left); state.show(.riff, .right)
            desk?.show(true); _ = busy("both on RIFF, and the first one's own window open")
            // UNSEEN WINDOWS (2026-12-29): a window its host has made and not yet shown. With a grid of the page beside it the page still looks for that grid, and stands frozen; with none it moves nothing.
            desk?.plug.visibility.hostHasShown = false; let unseen = busy("the same, that window as one its host has not yet shown"); state.show(.scenes, .left); state.show(.scenes, .right); let unseenNone = busy("both sides on SCENES, that window not yet shown")
            desk?.plug.visibility.hostHasShown = true; state.show(.riff, .left); state.show(.riff, .right); RunLoop.main.run(until: Date().addingTimeInterval(0.3))
            desk?.plug.view.isHidden = true; desk?.plug.visibility.onScreen = false
            let hidden = busy("the same, that window only hidden by its host"); desk?.plug.view.isHidden = false; let away = busy("the same, that window's page told it is away, its view left as it is")
            state.show(.scenes, .left); state.show(.scenes, .right); let awayNone = busy("both sides on SCENES, that page away in the same way"); state.show(.riff, .left); state.show(.riff, .right); desk?.show(false); RunLoop.main.run(until: Date().addingTimeInterval(0.3)); let both = busy("both on RIFF again")
            check(away - awayNone < (both - none) * 1.4 + 0.05, String(format: "nor does a grid cost more beside a page that is away, its view still there (%.0f %% more than SCENES, against %.0f with that window closed)", (away - awayNone) * 100, (both - none) * 100))
            check(unseen < both * 1.4 + 0.05, String(format: "nor beside a page its host has made and not yet shown (%.0f %%, against %.0f without it)", unseen * 100, both * 100))
            check(unseenNone < none * 1.4 + 0.05, String(format: "a page its host has not yet shown costs nothing by itself (%.0f %%, against %.0f with no window)", unseenNone * 100, none * 100))
            check(hidden < both * 1.4 + 0.05, String(format: "nor one its host only hides (%.0f %%, against %.0f without it)", hidden * 100, both * 100))
            check(closed - none < (other - none) * 1.6 + 0.05, String(format: "a closed page is not drawn for the grid beside it (%.0f %% more, against %.0f with no page)", (closed - none) * 100, (other - none) * 100))
        }

        // ── the instance goes, with a grid of its page still on the Controller
        desk?.show(false); desk = nil; glass?.isHidden = true; glass = nil; RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        band.playing = false; band.step(6); left.touched(1); weak var gone: FourfoldAudioUnit? = a; weak var itsPage = a.page
        tab = Tab(u: b); autoreleasepool { a = nil; band = nil }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            check(gone == nil && left.unit == nil && left.look == nil, "its host lets the instance go: nothing here keeps it, and the side reads \u{2013}"); left.tap(1); left.setRevert(2); left.touched(0); check(right.unit === other && (other.page as? FourfoldModel)?.windows.any == true, "…the other side goes on, its grid too"); table?.isHidden = true; table = nil
            b = nil; other = nil; alone = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) {                                    // (a page's lights settle for 1.6 s after a stop, and that long it is held)
                check(itsPage == nil, "…and its page is gone with it")
                fputs("GRID CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))") — \(checks) checks\n", stderr)
            }
        }
    }
}
