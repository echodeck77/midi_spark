//  GridChecks.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §4 on the REAL audio units (`sh Scripts/fourfold-harness/run.sh --grids`). Two instances with one session under one host: the first is worked from a Controller, the second, which has no page, by the calls
//  its own SCENES tab makes. (The first has none either at first; at random they also run with its page open, and with its window closed again.) After everything done to them they must hold the same document, wait for the same scene, and have sent the same bytes at the same samples. (Real fingers on real windows: `controller-ui.sh`.)

import AudioToolbox
import Combine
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
            if a.uiSceneDocument() != b.uiSceneDocument() { return "documents" }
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

        // ── test 5 at random: whatever is done, in whatever order, the two stay the same. Three times over: the first instance has never had a page; its page is open; its page has been open and its window is closed. (A page puts its own chain in the
        // instance after every scene that lands, open or not. The second never has one.)
        enum Window: String, CaseIterable { case never = "no page yet", open = "its own window open", closed = "its own window closed" }
        let sessions: [[String: Any]?] = (0..<3).map { k in let u = Band.unit(nil, scenes: 3 + k); u.joinsInstances = false; u.editDocument { $0.euclideousHostStopBehavior = .stop; $0.euclideousKeyRoot = 2 * k; $0.euclideousSoloMask = k == 0 ? nil : UInt8(1 << k); $0.euclideousPartSoloMask = k == 2 ? 0b0011_0000 : nil }; return u.fullState }
        var desk: InstanceWindow.Desk?, glass: UIWindow?
        struct Seeded: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s = s &* 6364136223846793005 &+ 1442695040888963407; var x = s; x ^= x >> 33; x = x &* 0xff51afd7ed558ccd; return x ^ (x >> 33) } }
        for w in Window.allCases {
            if w == .open {
                let d = InstanceWindow.Desk(); d.plug = InstanceWindow.Plug(a); desk = d
                glass = (UIApplication.shared.connectedScenes.first as? UIWindowScene).map { UIWindow(windowScene: $0) }; glass?.rootViewController = d; glass?.makeKeyAndVisible(); d.show(true); RunLoop.main.run(until: Date().addingTimeInterval(2))
            }
            desk?.show(w == .open); RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            if let v = desk?.plug.visibility { check(v.laidOutView.width > 300 && v.onScreen == (w == .open), "(\(w.rawValue): the page is \(Int(v.laidOutView.width)) wide, \(v.onScreen ? "on screen" : "away"))") }
            var differ: [String] = [], landed = 0, messages = 0, stuck = 0, unread = 0
            for seed in 1...14 {
                var rng = Seeded(s: UInt64(seed) &* 7919); fresh(Bool.random(using: &rng) ? .now : .bar, Bool.random(using: &rng) ? .carry : .restart, revert: [0, 1, 2].randomElement(using: &rng)!); band.playing = true
                for n in 0..<40 {
                    switch Int.random(in: 0..<16, using: &rng) {
                    case 0...4: let s = Int.random(in: 0..<6, using: &rng); left.tap(s); tab.tap(s)
                    case 5: let v = FourfoldSceneSwitch.allCases.randomElement(using: &rng)!; left.set(v); tab.set(v)
                    case 6: let v = FourfoldScenePlayheads.allCases.randomElement(using: &rng)!; left.set(v); tab.set(v)
                    case 7: let v = fourfoldSceneRevertValues.randomElement(using: &rng)!; left.setRevert(v); tab.setRevert(v)
                    case 8, 9: edit(Int.random(in: 1..<16, using: &rng))
                    case 10: let f = Int.random(in: 0..<3, using: &rng); left.touched(f); tab.touched(f)
                    case 11: band.playing = !band.playing || Bool.random(using: &rng)                          // (stopped it soon starts again: most of what can differ happens while it plays)
                    case 12: let hits = AUValue(Int.random(in: 1..<16, using: &rng)); both { $0.parameterTree?.parameter(withAddress: 1101)?.value = hits }              // the host moves a parameter
                    case 13: let k = Int.random(in: 0..<3, using: &rng); both { $0.fullState = sessions[k] }                                                             // …opens another session, two of them with a solo in it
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
        desk?.show(false); desk = nil; glass?.isHidden = true; glass = nil

        // ── showing an instance changes nothing in it (§3.7): one that a side shows against one no Controller knows, the same calls made to both
        fresh(); band.playing = true; band.to(3); other.sceneTap(1); alone.sceneTap(1); band.to(9); other.sceneTap(2); alone.sceneTap(2); band.to(17)
        check(other.uiSceneDocument() == alone.uiSceneDocument() && band.heard(2) == band.heard(3) && band.heard(2).count > 40, "an instance on a side plays exactly what it plays with no Controller (\(band.heard(2).count) messages)")

        // ── what a look costs the main thread
        let t0 = CFAbsoluteTimeGetCurrent(); for _ in 0..<2000 { _ = left.look }; fputs(String(format: "GRIDS      one look at an instance's scenes: %.0f microseconds\n", (CFAbsoluteTimeGetCurrent() - t0) / 2000 * 1e6), stderr)

        // ── the instance goes
        band.playing = false; band.step(6); left.touched(1); weak var gone: FourfoldAudioUnit? = a
        tab = Tab(u: b); autoreleasepool { a = nil; band = nil }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            check(gone == nil && left.unit == nil && left.look == nil, "its host lets the instance go: nothing here keeps it, and the side reads \u{2013}"); left.tap(1); left.setRevert(2); left.touched(0); check(right.unit === other, "…the other side goes on")
            b = nil; other = nil; alone = nil
            fputs("GRID CHECKS: \(fails == 0 ? "PASS" : "FAIL (\(fails))") — \(checks) checks\n", stderr)
        }
    }
}
