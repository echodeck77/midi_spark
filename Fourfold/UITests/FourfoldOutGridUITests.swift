//  FourfoldOutGridUITests.swift — OUT GRID (Docs/ferry-out-grid.md) §9: what only the real page can show. A tap routes through the same field and undo step as the lane tab's token, and both views agree; a lane header and an output tile
//  mute and put back exactly what was playing; a long press is one tap, and a finger that slides off is none. The light, the notes, the frames and the looks are `OutGridTests`.
//  Pictures of the grid in every state are written as PNGs into TEST_RUNNER_FF_OUT_SHOTS when it names a folder.
//
//  OUT GRID, AMENDMENT 1 (Docs/ferry-out-grid-amend-1.md): the FULL page has an M and an S for every lane half and every output, no lane headers and no tiles. Its tests are the ones named "…Key…" below. The lane header and the
//  output tile live on in Compact and the Minis (§6.2), so the first ferry's tests of them run in Compact (`open(compact: true)`), unchanged in what they ask.

import XCTest

final class FourfoldOutGridUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    /// The page in ONE look. (Searching a page this full element by element, some hundred times, makes XCTest's own library crash the app under test on iOS 17.5: its log callback reads a null string.)
    private struct Node { let id: String, label: String, value: String, frame: CGRect, inside: [String]; var selected = false, button = false }
    private func look(_ app: XCUIApplication) -> [Node] {
        var out: [Node] = []
        func walk(_ s: XCUIElementSnapshot, _ inside: [String]) {
            out.append(Node(id: s.identifier, label: s.label, value: (s.value as? String) ?? "", frame: s.frame, inside: inside, selected: s.isSelected, button: s.elementType == .button))
            for c in s.children { walk(c, inside + [s.label]) }
        }
        if let s = try? app.snapshot() { walk(s, []) } else { XCTFail("the page can't be read") }
        return out
    }
    private func node(_ app: XCUIApplication, _ what: String, _ match: (Node) -> Bool) -> Node {
        for _ in 0..<20 { if let n = look(app).first(where: match) { return n }; Thread.sleep(forTimeInterval: 0.25) }
        XCTFail("expected \(what) on screen"); return Node(id: "", label: "", value: "", frame: .zero, inside: [])
    }
    private func at(_ app: XCUIApplication, _ n: Node) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: n.frame.midX, dy: n.frame.midY)) }
    private func tap(_ app: XCUIApplication, _ n: Node) { at(app, n).tap(); Thread.sleep(forTimeInterval: 0.5) }
    private func out(_ app: XCUIApplication, _ id: String) -> Node { node(app, id) { $0.id == id } }
    private func part(_ lane: Int, _ second: Bool, _ output: Int) -> String { "out.part.\(lane * 2 + (second ? 1 : 0) + 1).\(output + 1)" }
    private func named(_ app: XCUIApplication, _ label: String) -> Node { node(app, label) { $0.label == label } }
    private func undo(_ app: XCUIApplication) -> Int { let r = UndoProbeReading(out(app, "undoProbe").value); XCTAssertTrue(r.consistent, "the page, the document and the engine agree: \(r.raw.prefix(80))"); return r.undo }

    /// `compact`: the first ferry's layout, which Compact keeps (a dev build's setting; never in portrait).
    private func open(drum: Bool = false, compact: Bool = false, _ extra: [String] = []) -> XCUIApplication {
        if compact { XCUIDevice.shared.orientation = .landscapeLeft }
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--undo-probe"] + (compact ? ["-fourfold.compactMode", "always"] : []) + extra; app.launch()
        if drum { mode(app, "Drum") }
        if compact { tap(app, named(app, "OUT")) }
        _ = out(app, compact ? "out.lane.1" : "out.key.p.1"); return app
    }
    private func key(_ app: XCUIApplication, _ id: String) -> Node { out(app, id) }
    /// A PLAY button's value without its reason ("off, nothing to play").
    private func onOff(_ v: String) -> String { v.hasPrefix("off") ? "off" : v }
    private func plays(_ app: XCUIApplication, _ lane: Int, drum: Bool = false) -> [String] { (drum ? ["Play drum", "Play kit"] : ["Play riff", "Play stack"]).map { onOff(named(app, "\($0), lane \(lane)").value) } }
    private func mode(_ app: XCUIApplication, _ name: String) { tap(app, node(app, "the \(name) mode switch") { $0.label == name && !$0.id.hasPrefix("emitterTab") && $0.frame.minY < 260 }) }
    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["FF_OUT_SHOTS"], !dir.isEmpty else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }

    /// §9.6 — a tap writes what the lane tab's token writes, with one undo step, and both views agree. In both modes.
    func testATapRoutesAndTheLaneTabAgrees() {
        for drum in [false, true] {
            let app = open(drum: drum), names = drum ? ["drum", "kit"] : ["riff", "stack"], groups = drum ? ["Drum output", "Kit output"] : ["Riff outputs", "Stack outputs"]
            tap(app, node(app, "the POOL tab, which shows both parts' A–D") { $0.label.hasPrefix("Pool") })
            /// The lane tab's token for a part at an output: the lane's own group of four.
            func token(_ lane: Int, _ second: Bool, _ o: Int) -> Node {
                let all = look(app).filter { $0.label == "Output \(["A", "B", "C", "D"][o])" && $0.inside.contains(groups[second ? 1 : 0]) }
                XCTAssertEqual(all.count, 4, "one a lane"); return all[lane]
            }
            for (lane, second, o) in [(0, false, 1), (0, true, 3), (2, false, 0), (3, true, 2)] {
                let b = out(app, part(lane, second, o)), steps = undo(app)
                XCTAssertEqual(b.label, "Lane \(lane + 1) \(names[second ? 1 : 0]) to output \(["A", "B", "C", "D"][o])")
                XCTAssertEqual(token(lane, second, o).value, b.value, "both views agree before")
                tap(app, b)
                let now = out(app, part(lane, second, o)).value
                XCTAssertNotEqual(now, b.value); XCTAssertEqual(undo(app), steps + 1, "one undo step"); XCTAssertEqual(token(lane, second, o).value, now, "the lane tab follows OUT")
                tap(app, token(lane, second, o))
                XCTAssertEqual(out(app, part(lane, second, o)).value, b.value, "OUT follows the lane tab"); XCTAssertEqual(undo(app), steps + 2)
                tap(app, named(app, "Undo")); XCTAssertEqual(out(app, part(lane, second, o)).value, now); tap(app, named(app, "Undo"))
                XCTAssertEqual(out(app, part(lane, second, o)).value, b.value); XCTAssertEqual(undo(app), steps)
            }
            // a part may leave nowhere (0.1(c))
            for o in 0..<4 { let b = out(app, part(0, false, o)); if b.value == "on" { tap(app, b) } }
            for o in 0..<4 { XCTAssertEqual(out(app, part(0, false, o)).value, "off"); XCTAssertEqual(token(0, false, o).value, "off") }
            app.terminate()
        }
    }

    /// §4.2, §4.3 — a tap mutes, a second tap puts back exactly what was playing, each one undo step.
    func testALaneHeaderAndAnOutputTileMute() {
        for drum in [false, true] {
            let app = open(drum: drum, compact: true)
            func plays(_ lane: Int) -> [String] { (drum ? ["Play drum", "Play kit"] : ["Play riff", "Play stack"]).map { onOff(named(app, "\($0), lane \(lane)").value) } }
            for lane in 1...2 {      // (lanes 3 and 4 of a new session have no hits: not muted, with nothing to play)
                let h = out(app, "out.lane.\(lane)"), before = plays(lane), steps = undo(app)
                XCTAssertEqual(h.label, "Lane \(lane)"); XCTAssertEqual(h.value, before.contains("on") ? "not muted" : "muted")
                tap(app, h)
                XCTAssertNotEqual(out(app, "out.lane.\(lane)").value, h.value); XCTAssertEqual(undo(app), steps + 1, "lane \(lane): one undo step")
                guard h.value == "not muted" else { continue }
                XCTAssertEqual(plays(lane), ["off", "off"], "both PLAY flags off")
                tap(app, h)
                XCTAssertEqual(out(app, "out.lane.\(lane)").value, "not muted"); XCTAssertEqual(plays(lane), before, "lane \(lane): exactly what was playing"); XCTAssertEqual(undo(app), steps + 2)
                // undone to muted and tapped again: still known
                tap(app, named(app, "Undo")); XCTAssertEqual(plays(lane), ["off", "off"]); tap(app, h); XCTAssertEqual(plays(lane), before)
            }
            let t = out(app, "out.output.1"), steps = undo(app)
            XCTAssertEqual(t.label, "Output A"); XCTAssertEqual(t.value, "not muted")
            tap(app, t); XCTAssertEqual(out(app, "out.output.1").value, "muted"); XCTAssertEqual(out(app, "out.output.2").value, "not muted"); XCTAssertEqual(undo(app), steps + 1)
            tap(app, t); XCTAssertEqual(out(app, "out.output.1").value, "not muted"); XCTAssertEqual(undo(app), steps + 2)
            app.terminate()
        }
    }

    /// Muted, un-muted and undone, a lane whose stack was off is muted again, and the next tap still brings back the riff alone. However often.
    func testUndoneToAMuteATapStillPutsBackWhatWasPlaying() {
        let app = open(compact: true)
        func plays() -> [String] { ["Play riff, lane 1", "Play stack, lane 1"].map { onOff(named(app, $0).value) } }
        func press(_ label: String) { tap(app, named(app, label)) }
        press("Play stack, lane 1"); press("Play stack, lane 1")                                                  // the stack has a lit note, and is off
        if plays()[0] == "off" { press("Play riff, lane 1") }
        XCTAssertEqual(plays(), ["on", "off"]); let h = out(app, "out.lane.1")
        tap(app, h); XCTAssertEqual(plays(), ["off", "off"])
        for _ in 0..<2 {
            tap(app, h); XCTAssertEqual(plays(), ["on", "off"], "exactly what was playing"); press("Undo"); XCTAssertEqual(plays(), ["off", "off"], "muted again")
        }
        press("Redo"); XCTAssertEqual(plays(), ["on", "off"]); press("Undo"); tap(app, h); XCTAssertEqual(plays(), ["on", "off"])
    }
    /// The host mutes output A while a finger that is about to is down on it. The tile has shown it muted since the finger landed, and the lift leaves it so.
    func testALiftLeavesWhatTheTileHasShownThoughTheHostWasFirst() {
        let app = open(compact: true), a = out(app, "out.output.1"); XCTAssertEqual(a.value, "not muted")
        probe("hostMuteSoon"); at(app, a).press(forDuration: 2); Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(out(app, "out.output.1").value, "muted")
        tap(app, a); XCTAssertEqual(out(app, "out.output.1").value, "not muted", "the next tap is a tap")
    }

    /// A scene lands and the page has not followed it yet: its timers are stopped here; in life that is a thirtieth of a second. A tap on an output mutes that one in the scene that is playing now, and brings nothing of the scene before back.
    func testATapRightAfterASceneLandsLeavesItsOtherMutesAlone() {
        let app = open()
        func m(_ o: Int) -> Node { out(app, "out.out.m.\(o)") }
        func mutes() -> [String] { (1...4).map { m($0).value } }
        func capture(_ n: Int) { tap(app, out(app, "emitterTab.scenes")); at(app, out(app, "scenes.slot.\(n)")).press(forDuration: 0.9); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(out(app, "scenes.slot.\(n)").value, "playing") }
        tap(app, m(2)); tap(app, m(3)); capture(1)                                                                // scene 1 has B and C muted
        tap(app, named(app, "OUT")); tap(app, m(2)); tap(app, m(3)); capture(2)                                  // scene 2, playing, nothing
        tap(app, named(app, "Play")); Thread.sleep(forTimeInterval: 1); probe("hostStopPage"); Thread.sleep(forTimeInterval: 0.3)      // first the page's timers, then the scene, or a slow machine is past the bar line
        tap(app, out(app, "scenes.slot.1")); Thread.sleep(forTimeInterval: 4)                                                        // the bar line passes
        tap(app, named(app, "OUT")); XCTAssertEqual(mutes(), ["off", "off", "off", "off"], "the page still shows scene 2")
        tap(app, m(1)); probe("hostRunPage"); Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(mutes(), ["on", "on", "on", "off"], "scene 1's B and C, and the tap's A")
        tap(app, named(app, "Undo")); XCTAssertEqual(mutes(), ["off", "on", "on", "off"], "one step back: the tap alone")
    }

    // MARK: - amendment 1: the M and S keys of the FULL page

    /// ONE PLAY (Paul 2027-01-01), §4, tests 5 and 7 — the key over a half is its lane's PLAY button: the same name and value, always; a tap on either flips both with one undo step, and starts a half with nothing to play (a new
    /// session's stack and kit, a lane with no hits); a hold stores nothing. In both modes.
    func testAHalfsPlayKeyIsItsLanesPlayButton() {
        for drum in [false, true] {
            let app = open(drum: drum), names = drum ? ["Play drum", "Play kit"] : ["Play riff", "Play stack"]
            XCTAssertFalse(look(app).contains { $0.id.hasPrefix("out.lane.") }, "no lane headers")
            func button(_ name: String) -> Node { node(app, "the lane's \(name)") { $0.label == name && !$0.id.hasPrefix("out.") } }
            let opened = (1...8).map { key(app, "out.key.p.\($0)").value }, none = "off, nothing to play"
            XCTAssertEqual(opened[0], "on", "a new session's lane 1 plays"); XCTAssertEqual([1, 3, 5, 7].map { opened[$0] }, [none, none, none, none], "…and its four \(drum ? "kits" : "stacks") are empty")
            for (lane, second) in [(1, false), (2, true), (4, false)] {
                let p = (lane - 1) * 2 + (second ? 1 : 0) + 1, id = "out.key.p.\(p)", play = "\(names[second ? 1 : 0]), lane \(lane)"
                let k = key(app, id), steps = undo(app), flipped = k.value == "on" ? "off" : "on"
                XCTAssertEqual(k.label, play); XCTAssertEqual(button(play).value, k.value, "the lane's own button says the same")
                tap(app, k); Thread.sleep(forTimeInterval: 0.4)
                XCTAssertEqual(key(app, id).value, flipped, "\(id): one tap"); XCTAssertEqual(button(play).value, flipped); XCTAssertEqual(undo(app), steps + 1, "\(id): one undo step")
                tap(app, button(play)); Thread.sleep(forTimeInterval: 0.4)
                let back = flipped == "on" ? "off" : "on"
                XCTAssertEqual(key(app, id).value, back, "the lane's button flips it back"); XCTAssertEqual(button(play).value, back); XCTAssertEqual(undo(app), steps + 2)
                // a hold lasts as long as the finger and stores nothing
                at(app, k).press(forDuration: 1.2); Thread.sleep(forTimeInterval: 0.5)
                XCTAssertEqual(key(app, id).value, back, "\(id): a hold goes back"); XCTAssertEqual(undo(app), steps + 2, "…with no undo step")
                // a finger that slides off still belongs to its key: lifted elsewhere after a while, it was a hold
                at(app, k).press(forDuration: 0.5, thenDragTo: at(app, k).withOffset(CGVector(dx: 0, dy: 200))); Thread.sleep(forTimeInterval: 0.5)
                XCTAssertEqual(key(app, id).value, back); XCTAssertEqual(undo(app), steps + 2)
                tap(app, named(app, "Undo")); tap(app, named(app, "Undo")); XCTAssertEqual(undo(app), steps); XCTAssertEqual(key(app, id).value, k.value)
            }
            app.terminate()
        }
    }
    /// A lane whose own old switch is off (lane 4 of CHORD ARP and of 21 other factory presets) shows both halves stopped, on OUT and on the lane (which said "on" until 2027-01-01). One tap starts that half alone, and undoing the
    /// tap stops it again (the lane was first started with both halves off, with no undo step, so that the step goes back to silence). The same from the lane's own button.
    func testAStoppedLaneReadsStoppedAndOneTapStartsOneHalf() {
        for lanes in [false, true] {
            let app = open()
            app.buttons["Presets"].firstMatch.tap(); need(app.buttons["CHORD ARP, factory preset"].firstMatch, "the preset").tap(); Thread.sleep(forTimeInterval: 1.2)
            tap(app, named(app, "OUT"))
            func v(_ ids: String...) -> [String] { ids.map { key(app, $0).value } }
            func riff() -> Node { node(app, "the lane's PLAY RIFF") { $0.label == "Play riff, lane 4" && !$0.id.hasPrefix("out.") } }
            XCTAssertEqual(v("out.key.p.7"), ["off"], "the preset's stopped lane 4"); XCTAssertEqual(riff().value, "off"); XCTAssertEqual(v("out.key.p.1"), ["on"])
            let steps = undo(app), other = v("out.key.p.8")[0]
            XCTAssertTrue(other.hasPrefix("off"))
            tap(app, lanes ? riff() : key(app, "out.key.p.7")); Thread.sleep(forTimeInterval: 0.4)
            XCTAssertEqual(v("out.key.p.7", "out.key.p.8"), ["on", other], "one tap starts the riff alone"); XCTAssertEqual(undo(app), steps + 1, "one undo step"); XCTAssertEqual(riff().value, "on")
            tap(app, named(app, "Undo")); Thread.sleep(forTimeInterval: 0.4)
            XCTAssertEqual(v("out.key.p.7", "out.key.p.8"), ["off", other], "undone: stopped again, not both halves playing"); XCTAssertEqual(undo(app), steps); XCTAssertEqual(riff().value, "off")
            app.terminate()
        }
    }
    /// §3.2–§3.4, test 5 — the S keys and the outputs' M: a tap stays; an S makes no undo step, an output's M one; a hold stores nothing; an output's solo is kept through the session being hidden and shown.
    func testTheSoloKeysAndAnOutputsMuteKey() {
        let app = open()
        for id in ["out.key.s.1", "out.key.s.4", "out.out.s.2", "out.out.m.3"] {
            let k = key(app, id), steps = undo(app), isM = id.contains(".m.")
            XCTAssertEqual(k.value, "off", id)
            tap(app, k); XCTAssertEqual(key(app, id).value, "on", "\(id): a tap stays"); XCTAssertEqual(undo(app), steps + (isM ? 1 : 0), "\(id): \(isM ? "one undo step, as the tile made" : "a solo is no undo step")")
            at(app, k).press(forDuration: 1.2); Thread.sleep(forTimeInterval: 0.5)
            XCTAssertEqual(key(app, id).value, "on", "\(id): a hold on a lit key goes back to lit"); XCTAssertEqual(undo(app), steps + (isM ? 1 : 0))
            tap(app, k); XCTAssertEqual(key(app, id).value, "off"); XCTAssertEqual(undo(app), steps + (isM ? 2 : 0))
            at(app, k).press(forDuration: 1.2); Thread.sleep(forTimeInterval: 0.5)
            XCTAssertEqual(key(app, id).value, "off", "\(id): a hold stores nothing"); XCTAssertEqual(undo(app), steps + (isM ? 2 : 0))
        }
        XCTAssertEqual(key(app, "out.key.s.1").label, "Solo lane 1 riff"); XCTAssertEqual(key(app, "out.out.s.2").label, "Solo output B"); XCTAssertEqual(key(app, "out.out.m.3").label, "Mute output C")
        // undoing something else leaves a solo alone (test 11)
        tap(app, key(app, "out.out.s.1")); let steps = undo(app)
        tap(app, out(app, part(0, false, 1))); XCTAssertEqual(undo(app), steps + 1); tap(app, named(app, "Undo"))
        XCTAssertEqual(key(app, "out.out.s.1").value, "on")
        app.terminate()
    }
    /// Revised 2026-12-30, §3.5, §3.10, §3.12, tests 8 and 17 on the real page: an S on one edge puts out the Ss on the other, and a held one only sets them aside; a scene brings back its own Ms and Ss; one tap on a key
    /// marks the scene edited; undoing the load puts the keys back as they were before it.
    func testOneEdgeAtATimeAndASceneHoldsEveryMAndS() {
        let app = open()
        func v(_ ids: String...) -> [String] { ids.map { key(app, $0).value } }
        func slot(_ n: Int) -> Node { out(app, "scenes.slot.\(n)") }
        func capture(_ n: Int) { tap(app, out(app, "emitterTab.scenes")); at(app, slot(n)).press(forDuration: 0.9); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(slot(n).value, "playing"); tap(app, named(app, "OUT")) }
        tap(app, key(app, "out.key.s.2")); tap(app, key(app, "out.key.s.5"))
        XCTAssertEqual(v("out.key.s.2", "out.key.s.5"), ["on", "on"], "two Ss on one edge both stay lit")
        let steps = undo(app)
        tap(app, key(app, "out.out.s.3"))
        XCTAssertEqual(v("out.key.s.2", "out.key.s.5", "out.out.s.3"), ["off", "off", "on"], "an output's S puts out the halves'"); XCTAssertEqual(undo(app), steps, "…in a write that is no undo step")
        tap(app, key(app, "out.key.s.2"))
        XCTAssertEqual(v("out.key.s.2", "out.key.s.5", "out.out.s.3"), ["on", "off", "off"], "a half's S puts out the outputs'")
        at(app, key(app, "out.out.s.1")).press(forDuration: 1.2); Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(v("out.key.s.2", "out.out.s.1"), ["on", "off"], "held, an S only sets the other edge's aside: they are back on the lift")
        // scene 1: lane 1's STACK soloed and output D muted. Scene 2: output B soloed, nothing muted.
        tap(app, key(app, "out.out.m.4")); capture(1)
        tap(app, key(app, "out.out.s.2"))
        tap(app, out(app, "emitterTab.scenes")); XCTAssertEqual(slot(1).value, "playing, edited", "one tap on a key lights the edited dot"); tap(app, named(app, "OUT"))
        tap(app, key(app, "out.out.m.4")); capture(2)
        XCTAssertEqual(v("out.key.s.2", "out.out.s.2", "out.out.m.4"), ["off", "on", "off"])
        tap(app, out(app, "emitterTab.scenes")); tap(app, slot(1)); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(slot(1).value, "playing"); tap(app, named(app, "OUT"))
        XCTAssertEqual(v("out.key.s.2", "out.out.s.2", "out.out.m.4"), ["on", "off", "on"], "scene 1 comes back whole: its solo, its mute, and scene 2's solo out")
        tap(app, named(app, "Undo"))
        XCTAssertEqual(v("out.key.s.2", "out.out.s.2", "out.out.m.4"), ["off", "on", "off"], "undoing the load puts the keys back as they were before it")
        tap(app, out(app, "emitterTab.scenes")); XCTAssertEqual(slot(2).value, "playing"); tap(app, slot(1)); Thread.sleep(forTimeInterval: 0.6); tap(app, named(app, "OUT"))
        tap(app, key(app, "out.key.s.2"))
        XCTAssertEqual(v("out.key.s.2"), ["off"]); tap(app, out(app, "emitterTab.scenes")); XCTAssertEqual(slot(1).value, "playing, edited")
        tap(app, slot(1)); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(slot(1).value, "playing", "a tap on the playing scene puts every key back"); tap(app, named(app, "OUT"))
        XCTAssertEqual(v("out.key.s.2", "out.out.m.4"), ["on", "on"])
        app.terminate()
    }
    /// §6.2 as revised, test 15 on the real page: Compact has no S. With a solo lit on either edge (lit on the FULL page; the app opens again with the session it had), a tap on a lane with both halves silenced by one,
    /// or on an output that one is silencing, clears every solo instead of muting.
    func testCompactsTapOnWhatASoloSilencesClearsEverySolo() {
        for edge in ["halves", "outputs"] {
            var app = open()
            tap(app, key(app, edge == "halves" ? "out.key.s.1" : "out.out.s.1"))
            XCTAssertEqual(key(app, edge == "halves" ? "out.key.s.1" : "out.out.s.1").value, "on")
            Thread.sleep(forTimeInterval: 1.5); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1.5); app.terminate()      // the app keeps its session as it goes to the background
            XCUIDevice.shared.orientation = .landscapeLeft
            app = XCUIApplication(); app.launchArguments = ["--undo-probe", "-fourfold.compactMode", "always"]; app.launch()
            tap(app, named(app, "OUT"))
            let steps = undo(app), target = edge == "halves" ? "out.lane.3" : "out.output.2"
            tap(app, out(app, target))
            XCTAssertEqual(undo(app), steps, "\(edge): the tap muted nothing (no undo step, as any solo)")
            tap(app, out(app, target)); XCTAssertEqual(undo(app), steps + 1, "\(edge): with no solo left, the same tap mutes, as it did")
            tap(app, named(app, "Undo"))
            Thread.sleep(forTimeInterval: 1.5); XCUIDevice.shared.press(.home); Thread.sleep(forTimeInterval: 1.5); app.terminate()
            XCUIDevice.shared.orientation = .portrait
            app = XCUIApplication(); app.launchArguments = ["--undo-probe"]; app.launch()
            XCTAssertEqual(key(app, edge == "halves" ? "out.key.s.1" : "out.out.s.1").value, "off", "\(edge): the solo is cleared")
            app.terminate()
        }
    }
    /// §4.5 — the host hides the page under a finger that is on a key: the press ends and nothing is stored; the next tap is a tap.
    func testAKeyUnderAFingerAsTheHostHidesThePageStoresNothing() {
        let app = open()
        for id in ["out.key.p.1", "out.key.s.2", "out.out.m.3", "out.out.s.4"] {
            let k = key(app, id), steps = undo(app)
            probe("hideSoon"); at(app, k).press(forDuration: 2); Thread.sleep(forTimeInterval: 0.6)
            XCTAssertEqual(key(app, id).value, k.value, "\(id): the page was hidden under the finger"); XCTAssertEqual(undo(app), steps)
            tap(app, k); XCTAssertNotEqual(key(app, id).value, k.value, "\(id): the next tap is a tap")
            tap(app, k); XCTAssertEqual(key(app, id).value, k.value)
        }
        app.terminate()
    }
    /// §5.3, test 14 — FILL BREAK STUTTER stores cells painted on output B. Only B's letter is a button: a tap clears that output's cells in one undo step, and undo brings them back; any other letter ignores touches.
    func testPaintedCellsUnderALetterCanBeCleared() {
        let app = open()
        app.buttons["Presets"].firstMatch.tap(); need(app.buttons["FILL BREAK STUTTER, factory preset"].firstMatch, "the preset").tap(); Thread.sleep(forTimeInterval: 1.2)
        shot("keys-painted-1-as-stored")
        func letter(_ o: Int) -> Node { out(app, "out.output.\(o)") }
        XCTAssertEqual((1...4).map { letter($0).label }, ["Output A", "Output B, clear painted mutes", "Output C", "Output D"])
        XCTAssertEqual((1...4).map { letter($0).button }, [false, true, false, false], "a letter is a button only while its output has painted cells")
        let steps = undo(app)
        for o in [1, 3, 4] { tap(app, letter(o)); XCTAssertEqual(undo(app), steps, "letter \(o) takes no touches") }
        tap(app, letter(2)); XCTAssertEqual(undo(app), steps + 1, "one undo step"); XCTAssertEqual(letter(2).label, "Output B"); XCTAssertEqual(key(app, "out.out.m.2").value, "off", "cleared, not muted")
        shot("keys-painted-2-cleared")
        tap(app, named(app, "Undo")); XCTAssertEqual(letter(2).label, "Output B, clear painted mutes", "undo brings them back"); XCTAssertEqual(undo(app), steps)
        // the M beside it covers the pattern and gives it back
        tap(app, key(app, "out.out.m.2")); XCTAssertEqual(key(app, "out.out.m.2").value, "on"); XCTAssertEqual(letter(2).label, "Output B"); shot("keys-painted-3-b-muted")
        tap(app, key(app, "out.out.m.2")); XCTAssertEqual(letter(2).label, "Output B, clear painted mutes", "the pattern came back with the output")
        app.terminate()
    }
    /// §7.2 — what VoiceOver reads, in its order: the lane keys, lane by lane, each half's PLAY then its S; then row by row the eight routing buttons, the output's M, its S and its letter. The corner says nothing.
    func testWhatVoiceOverReadsOfTheKeys() {
        let app = open(drum: true)
        let all = look(app).filter { $0.id.hasPrefix("out.") }
        XCTAssertEqual(all.filter { $0.id.hasPrefix("out.key.") }.map { $0.label }.prefix(6), ["Play drum, lane 1", "Solo lane 1 drum", "Play kit, lane 1", "Solo lane 1 kit", "Play drum, lane 2", "Solo lane 2 drum"])
        XCTAssertEqual(all.count, 16 + 4 * 11, "16 lane keys, and for each output eight buttons, two keys and a letter")
        let row = all.filter { $0.id.hasSuffix(".1") && !$0.id.hasPrefix("out.key.") || $0.id == "out.output.1" || $0.id.hasPrefix("out.out.") && $0.id.hasSuffix(".1") }
        XCTAssertEqual(row.map { $0.label }, (1...4).flatMap { ["Lane \($0) drum to output A", "Lane \($0) kit to output A"] } + ["Mute output A", "Solo output A", "Output A"], "row A, in the order it is read")
        XCTAssertTrue(all.allSatisfy { ["on", "off", "off, nothing to play", ""].contains($0.value) }); XCTAssertFalse(look(app).contains { $0.label == "OUT" && $0.id.isEmpty && $0.frame.width < 60 && $0.frame.minY > 300 && !$0.button }, "the corner is hidden")
        app.terminate()
    }

    /// THE SWEEP (Paul 2027-01-02) — a drag along a row or a column leaves every button it passed on, or off, as the first one went, with one undo step, and the lane tab's tokens agree; one that ends on neither changes nothing. In both modes.
    func testADragAlongARowOrAColumnSetsEveryButtonItPasses() {
        for drum in [false, true] {
            XCUIDevice.shared.orientation = drum ? .portrait : .landscapeLeft      // (set, so that it is the same whichever test ran before)
            let app = open(drum: drum)
            func grid() -> [String: Bool] { Dictionary(look(app).filter { $0.id.hasPrefix("out.part.") }.map { ($0.id, $0.value == "on") }, uniquingKeysWith: { a, _ in a }) }
            func id(_ p: Int, _ o: Int) -> String { "out.part.\(p + 1).\(o + 1)" }
            func drag(_ a: (Int, Int), _ z: (Int, Int), _ passed: [(Int, Int)], _ what: String, lean: CGFloat = 0, fast: Bool = false) {
                let before = grid(), steps = undo(app), to = !(before[id(a.0, a.1)] ?? false); XCTAssertEqual(before.count, 32)
                let from = out(app, id(a.0, a.1)), on = out(app, id(z.0, z.1)), x = on.frame.midX - from.frame.midX, y = on.frame.midY - from.frame.midY, k = tan(lean * .pi / 180)      // (not `screenPoint`: that is turned when the app is on its side)
                at(app, from).press(forDuration: 0.1, thenDragTo: at(app, on).withOffset(CGVector(dx: -y * k, dy: x * k)), withVelocity: fast ? 2500 : .default, thenHoldForDuration: 0); Thread.sleep(forTimeInterval: 0.6)
                var want = before; for c in passed { want[id(c.0, c.1)] = to }
                XCTAssertEqual(grid(), want, "\(drum ? "drum" : "melodic"): \(what)"); XCTAssertEqual(undo(app), steps + (passed.isEmpty ? 0 : 1), "\(what): one undo step")
                guard !passed.isEmpty else { return }
                tap(app, named(app, "Undo")); XCTAssertEqual(grid(), before, "\(what): undone in one"); tap(app, named(app, "Redo")); XCTAssertEqual(grid(), want)
            }
            drag((0, 1), (7, 1), (0..<8).map { ($0, 1) }, "along the whole of row B")
            drag((5, 1), (2, 1), (2...5).map { ($0, 1) }, "back along part of it, the other way: off or on as its first went")
            drag((3, 0), (3, 3), (0..<4).map { (3, $0) }, "down a column")
            drag((6, 3), (6, 1), (1...3).map { (6, $0) }, "up part of one")
            drag((1, 2), (5, 2), (1...5).map { ($0, 2) }, "fast along a row, leaning", lean: -20, fast: true)
            drag((2, 0), (2, 3), (0..<4).map { (2, $0) }, "fast down a column, leaning", lean: 20, fast: true)
            app.terminate()
        }
    }

    /// §4.4 / §9.9 — holding does nothing extra: one tap, on release inside. A finger that slides off the grid does nothing at all (from a button of the top row, straight up: lower down it would sweep its column since 2027-01-02).
    func testALongPressIsOneTapAndASlideOffIsNone() {
        let app = open(compact: true)
        for id in [part(0, false, 0), part(3, false, 0), "out.output.3", "out.lane.2"] {
            let e = out(app, id), steps = undo(app), solos = look(app).filter { $0.label.hasPrefix("Solo") }.map { $0.label + $0.value }
            at(app, e).press(forDuration: 1.6); Thread.sleep(forTimeInterval: 0.5)
            XCTAssertNotEqual(out(app, id).value, e.value, "\(id): one tap, on release"); XCTAssertEqual(undo(app), steps + 1, "\(id): and one undo step")
            XCTAssertEqual(look(app).filter { $0.label.hasPrefix("Solo") }.map { $0.label + $0.value }, solos, "no solo")
            tap(app, named(app, "Undo")); XCTAssertEqual(out(app, id).value, e.value)
            at(app, e).press(forDuration: 0.3, thenDragTo: at(app, e).withOffset(CGVector(dx: 0, dy: -240))); Thread.sleep(forTimeInterval: 0.5)
            XCTAssertEqual(out(app, id).value, e.value, "\(id): sliding off is no tap"); XCTAssertEqual(undo(app), steps)
        }
    }

    /// A host may hide the page without taking it away (AUM closing the plug-in's window), and no lift need ever be reported. A finger on OUT at that moment is let go: its late lift is no tap, and the button works afterwards.
    func testAFingerDownAsTheHostHidesThePageIsNoTap() {
        let app = open(compact: true)
        for id in [part(0, false, 1), "out.output.3", "out.lane.2"] {
            let e = out(app, id), steps = undo(app)
            probe("hideSoon"); at(app, e).press(forDuration: 2); Thread.sleep(forTimeInterval: 0.6)
            XCTAssertEqual(out(app, id).value, e.value, "\(id): the page was hidden under the finger"); XCTAssertEqual(undo(app), steps)
            tap(app, e); XCTAssertNotEqual(out(app, id).value, e.value, "\(id): the next tap is a tap"); XCTAssertEqual(undo(app), steps + 1)
        }
    }
    /// …and a host may give the audio unit another session while the page is away. What OUT remembers of the old one goes with it: a lane saved muted there has nothing to put back, so a tap turns both of its parts on.
    func testAnotherSessionWhileThePageIsHiddenTakesTheMutesMemoryWithIt() {
        let app = open(compact: true)
        func plays() -> [String] { ["Play riff, lane 1", "Play stack, lane 1"].map { onOff(named(app, $0).value) } }
        func press(_ label: String) { tap(app, named(app, label)) }
        press("Play stack, lane 1"); press("Play stack, lane 1")                                                  // the stack has a lit note, and is off
        if plays()[0] == "on" { press("Play riff, lane 1") }
        XCTAssertEqual(plays(), ["off", "off"]); probe("keepState"); Thread.sleep(forTimeInterval: 0.5)            // the other session: lane 1 saved with both parts off
        press("Play riff, lane 1"); XCTAssertEqual(plays(), ["on", "off"])
        tap(app, out(app, "out.lane.1")); XCTAssertEqual(plays(), ["off", "off"], "muted here, the riff alone remembered")
        tap(app, out(app, "out.output.4")); XCTAssertEqual(out(app, "out.output.4").value, "muted", "the two sessions differ (given the very one it shows, the page keeps its history)")
        XCTAssertGreaterThan(undo(app), 0); probe("swapHidden"); Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(out(app, "out.output.4").value, "not muted", "the other session is here"); XCTAssertEqual(undo(app), 0, "and there is nothing of the one before to undo")
        XCTAssertEqual(out(app, "out.lane.1").value, "muted"); tap(app, out(app, "out.lane.1"))
        XCTAssertEqual(plays(), ["on", "on"], "nothing is remembered of the session before")
    }
    private func probe(_ what: String) { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.\(what)" as CFString), nil, nil, true) }

    /// §5.2, §5.3 / §9.10 — FILL BREAK STUTTER stores cells painted on output B (beat 4 of every bar is silent). Its strip takes the bottom of B's tile and nobody else's: a tap there clears them in one undo step, and undo puts
    /// them back. Higher up the tile is the output's mute, and a second tap brings the pattern back with it.
    func testPaintedCellsCanBeSeenAndCleared() {
        let app = open(compact: true)
        app.buttons["Presets"].firstMatch.tap(); need(app.buttons["FILL BREAK STUTTER, factory preset"].firstMatch, "the preset").tap(); Thread.sleep(forTimeInterval: 1.2)
        shot("painted-1-as-stored")
        func poke(_ o: Int, _ y: CGFloat) { let t = out(app, "out.output.\(o)"); app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: t.frame.midX, dy: t.frame.minY + t.frame.height * y)).tap(); Thread.sleep(forTimeInterval: 0.5) }
        func muted(_ o: Int) -> Bool { out(app, "out.output.\(o)").value == "muted" }
        /// Whether the bottom of a tile clears (it holds painted cells) or mutes, put back afterwards.
        func clears(_ o: Int) -> Bool { let steps = undo(app); poke(o, 0.92); let c = !muted(o); XCTAssertEqual(undo(app), steps + 1, "one undo step"); tap(app, named(app, "Undo")); XCTAssertEqual(undo(app), steps); return c }
        XCTAssertEqual((1...4).map(clears), [false, true, false, false], "only B holds painted cells, and undo restores what each tap did")
        XCTAssertEqual((1...4).map(clears), [false, true, false, false])
        // the mute above it covers the pattern and gives it back
        poke(2, 0.2); XCTAssertTrue(muted(2)); shot("painted-2-b-muted"); poke(2, 0.2); XCTAssertFalse(muted(2)); XCTAssertTrue(clears(2), "the pattern came back with the output")
        // cleared: its tile is a plain one again
        poke(2, 0.92); XCTAssertFalse(muted(2)); XCTAssertFalse(clears(2)); shot("painted-3-cleared")
        app.terminate()
    }

    /// §6 / §9.11 — the tabs: OUT · RATCH · CC · SCENES (DRUM: OUT · CC · SCENES since DRUM RATCH ON THE LANES), in this build whichever it is; no MUTE, no SEQ, and no DRUM beside RIFF, STACK, KIT and VEL/GATE. Compact shows OUT in MUTE's place and no SCENES.
    func testTheTabsInBothModes() {
        for drum in [false, true] {
            let app = open(drum: drum)
            func check(_ when: String) {
                let page = look(app), strip = page.filter { $0.id.hasPrefix("emitterTab.") }.sorted { $0.frame.minX < $1.frame.minX }
                // DRUM RATCH ON THE LANES §5 (2026-12-24): a DRUM session with no output ratchet on has no RATCH here (its ratchets are on the lanes)
                XCTAssertEqual(strip.map { $0.id }, drum ? ["emitterTab.out", "emitterTab.cc", "emitterTab.scenes"] : ["emitterTab.out", "emitterTab.ratch", "emitterTab.cc", "emitterTab.scenes"], when)
                XCTAssertEqual(strip.map { $0.label }, drum ? ["Out", "C C emitters", "Scenes"] : ["Out", "Ratchet", "C C emitters", "Scenes"], when)
                XCTAssertEqual(page.filter { ["Mute", "Seq", "MUTE", "SEQ"].contains($0.label) || $0.id.hasPrefix("seq.") || $0.id == "scenes.rec" }.map { $0.label + $0.id }, [], when)
                // the grid panel's own strip: the row its last tab, VEL/GATE, is on (each tab holds its drawn text, all capitals, as well as its spoken name)
                let last = page.first { $0.label == "Velocity and gate" }?.frame ?? .zero
                XCTAssertEqual(page.filter { abs($0.frame.midY - last.midY) < 1 && abs($0.frame.height - last.height) < 1 && $0.frame.maxX <= last.maxX && $0.frame.width < 200 && $0.label != $0.label.uppercased() }.sorted { $0.frame.minX < $1.frame.minX }.map { $0.label },
                               drum ? ["Kit", "Velocity and gate"] : ["Riff", "Stack", "Velocity and gate"], "\(when): the grid panel's tabs")
            }
            check("as opened")
            for id in (drum ? [] : ["emitterTab.ratch"]) + ["emitterTab.cc", "emitterTab.scenes"] { tap(app, out(app, id)); check(id); XCTAssertFalse(look(app).contains { $0.id.hasPrefix("out.") }, "\(id) took OUT's place") }
            tap(app, out(app, "emitterTab.out")); _ = out(app, "out.part.8.4")
            app.terminate()
        }
    }
    /// Paul 2026-12-24 — the strip above the lane cards has no MIX in either mode and no ALT in a DRUM session. ALT open when the session turns DRUM gives way to POOL, and is there again in MELODIC.
    func testTheLaneStripHasNoMixAndADrumSessionsNoAlt() {
        let app = open()
        func strip() -> [Node] { look(app).filter { $0.button && $0.inside.contains("Lane view") && !["", "Random mode", "Lock mode"].contains($0.label) }.sorted { $0.frame.minX < $1.frame.minX } }     // (the dev build's dice and padlock sit beside the tabs)
        func check(_ want: [String], open: String, _ when: String) {
            let s = strip(); XCTAssertEqual(s.map { String($0.label.prefix { $0 != "," }) }, want, when); XCTAssertEqual(s.filter { $0.selected }.map { String($0.label.prefix { $0 != "," }) }, [open], when)
            XCTAssertEqual(look(app).contains { $0.label.contains("octave override") }, open == "Alt", "\(when): ALT's own controls")
        }
        let melodic = ["Pool", "Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill", "Alt"], drum = ["Pool", "Euclid", "Kit", "Velocity", "Gate", "Ratch", "Resets", "Fill"]
        check(melodic, open: "Pool", "MELODIC as opened")
        tap(app, named(app, "Alt")); check(melodic, open: "Alt", "MELODIC on ALT")
        mode(app, "Drum"); Thread.sleep(forTimeInterval: 0.8); check(drum, open: "Pool", "DRUM, from ALT")
        mode(app, "Melodic"); Thread.sleep(forTimeInterval: 0.8); check(melodic, open: "Pool", "back in MELODIC")
        app.terminate()
    }
    func testCompactShowsOutInMutesPlace() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "-fourfold.compactMode", "always"]; app.launch()
        tap(app, named(app, "OUT")); _ = out(app, "out.part.8.4")
        let row = named(app, "OUT").frame      // the one strip its tab is in (the header's mode switch says DRUM too)
        XCTAssertEqual(look(app).filter { ["MUTE", "SEQ", "SCENES", "DRUM"].contains($0.label) && abs($0.frame.midY - row.midY) < row.height }.map { $0.label }, [])
        shot("compact-out"); app.terminate()
    }

    /// For the eye (amendment 1, test 13): dark and light, both modes: at rest and playing; M on a half, on both halves of a lane, on an output; S on a half, on two, on an output, on a half and an output; an output with nothing
    /// routed; painted mutes. Each picture is the whole screen and, beside it, the panel alone (`…-panel.png`).
    func testPictures() throws {
        guard ProcessInfo.processInfo.environment["FF_OUT_SHOTS"].map({ !$0.isEmpty }) == true else { throw XCTSkip("TEST_RUNNER_FF_OUT_SHOTS not set") }
        continueAfterFailure = true
        let only = ProcessInfo.processInfo.environment["FF_OUT_ORIENTATION"] ?? "land", looks = ProcessInfo.processInfo.environment["FF_OUT_LOOKS"] ?? "dark light"
        for (oName, o) in [("port", UIDeviceOrientation.portrait), ("land", .landscapeLeft)] where only == "both" || only == oName {
            XCUIDevice.shared.orientation = o
            for (look, appearance) in [("dark", "0"), ("light", "1")] where looks.contains(look) { for drum in [false, true] {
                let app = open(drum: drum, ["-fourfold.appearance", appearance]), tag = "\(oName)-\(look)-\(drum ? "drum" : "melodic")"
                func panel() -> CGRect { let all = self.look(app).filter { $0.id.hasPrefix("out.") }.map { $0.frame }; return all.reduce(all.first ?? .zero) { $0.union($1) }.insetBy(dx: -12, dy: -40) }
                func snap(_ name: String) { shot("\(tag)-\(name)"); shotPanel("\(tag)-\(name)-panel", panel()) }
                func k(_ id: String) { at(app, out(app, id)).tap(); Thread.sleep(forTimeInterval: 0.35) }
                snap("00-as-opened")
                if drum { let kit = self.look(app).filter { $0.label.hasPrefix("Lane ") && $0.label.contains(", ") && $0.frame.width > 20 && $0.inside.count > 1 && $0.value.hasPrefix("off") }     // light some of the kit: a fresh drum session has none lit
                    for (i, n) in kit.enumerated() where i % 9 == 2 || i % 7 == 3 { tap(app, n) } }
                for p in [2, 4, 6, 8] { if out(app, "out.key.p.\(p)").value != "on" { k("out.key.p.\(p)") } }          // every stack or kit plays
                for p in [5, 7] { if out(app, "out.key.p.\(p)").value != "on" { k("out.key.p.\(p)") } }
                let page = self.look(app), want: [[Int]] = [[0], [0, 1], [1], [1, 2], [2, 3], [0], [3], [1, 3]]     // each part's outputs on the "all four outputs" boards
                for p in 0..<8 { for o in 0..<4 { if let b = page.first(where: { $0.id == "out.part.\(p + 1).\(o + 1)" }), (b.value == "on") != want[p].contains(o) { at(app, b).tap() } } }
                Thread.sleep(forTimeInterval: 0.5); snap("01-at-rest")
                tap(app, named(app, "Play"))
                for (i, wait) in [3.0, 0.33, 0.41].enumerated() { Thread.sleep(forTimeInterval: wait); snap("02-playing-\(i)") }
                k("out.key.p.3"); Thread.sleep(forTimeInterval: 1.2); snap("03-a-half-stopped"); k("out.key.p.4"); Thread.sleep(forTimeInterval: 1.2); snap("04-both-halves-of-a-lane-stopped"); k("out.key.p.3"); k("out.key.p.4")
                // (revised 2026-12-30: test 13's list. An S on one edge puts out the other's, so no picture has both; each line leaves the keys as it found them.)
                k("out.out.m.2"); Thread.sleep(forTimeInterval: 1.2); snap("05-m-on-an-output"); k("out.key.p.3"); Thread.sleep(forTimeInterval: 1.2); snap("06-a-half-stopped-and-m-on-an-output"); k("out.out.m.2"); k("out.key.p.3")
                k("out.key.s.1"); Thread.sleep(forTimeInterval: 1.2); snap("07-s-on-a-half"); k("out.key.s.6"); Thread.sleep(forTimeInterval: 1.2); snap("08-s-on-two-halves"); k("out.key.s.1"); k("out.key.s.6")
                k("out.out.s.3"); Thread.sleep(forTimeInterval: 1.2); snap("09-s-on-an-output"); k("out.key.p.5"); Thread.sleep(forTimeInterval: 1.2); snap("10-s-on-an-output-with-a-half-stopped"); k("out.key.p.5")
                k("out.key.s.4"); Thread.sleep(forTimeInterval: 1.2); snap("11-a-halfs-s-has-put-the-outputs-out"); k("out.key.s.4")
                k("out.key.p.5"); k("out.key.s.5"); k("out.out.m.1"); Thread.sleep(forTimeInterval: 1.2); snap("12-a-half-stopped-and-soloed-and-m-on-an-output"); k("out.key.p.5"); k("out.key.s.5"); k("out.out.m.1")
                for p in [5, 7, 8] { let b = out(app, "out.part.\(p).4"); if b.value == "on" { at(app, b).tap() } }          // nothing leaves on D
                Thread.sleep(forTimeInterval: 1.5); snap("13-an-output-with-nothing-routed")
                tap(app, named(app, "Stop")); Thread.sleep(forTimeInterval: 2); snap("14-stopped")
                if !drum {
                    app.buttons["Presets"].firstMatch.tap(); need(app.buttons["FILL BREAK STUTTER, factory preset"].firstMatch, "the preset").tap(); Thread.sleep(forTimeInterval: 1.5)
                    snap("15-painted-mutes"); tap(app, named(app, "Play")); Thread.sleep(forTimeInterval: 2.2); snap("16-painted-mutes-playing"); tap(app, named(app, "Stop"))
                }
                app.terminate()
            } }
        }
    }
    /// The panel alone, upright: a screenshot of the page on its side is turned in its pixels.
    private func shotPanel(_ name: String, _ r: CGRect) {
        let shot = XCUIScreen.main.screenshot().image, scale = shot.scale
        guard let dir = ProcessInfo.processInfo.environment["FF_OUT_SHOTS"], !dir.isEmpty, r.width > 10, var cg = shot.cgImage else { return }
        if XCUIDevice.shared.orientation.isLandscape, cg.height > cg.width,
           let ctx = CGContext(data: nil, width: cg.height, height: cg.width, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
            ctx.translateBy(x: CGFloat(cg.height), y: 0); ctx.rotate(by: .pi / 2)      // a quarter turn against the clock, as `sips -r 270` turns it
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
            if let turned = ctx.makeImage() { cg = turned }
        }
        guard let cut = cg.cropping(to: CGRect(x: r.minX * scale, y: r.minY * scale, width: r.width * scale, height: r.height * scale)) else { return }
        try? UIImage(cgImage: cut).pngData()?.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
}
