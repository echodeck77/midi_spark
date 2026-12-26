//  FourfoldOutGridUITests.swift — OUT GRID (Docs/ferry-out-grid.md) §9: what only the real page can show. A tap routes through the same field and undo step as the lane tab's token, and both views agree; a lane header and an output tile
//  mute and put back exactly what was playing; a long press is one tap, and a finger that slides off is none. The light, the notes, the frames and the looks are `OutGridTests`.
//  Pictures of the grid in every state are written as PNGs into TEST_RUNNER_FF_OUT_SHOTS when it names a folder.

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

    private func open(drum: Bool = false, _ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--undo-probe"] + extra; app.launch()
        if drum { mode(app, "Drum") }
        _ = out(app, "out.lane.1"); return app
    }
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
            let app = open(drum: drum)
            func plays(_ lane: Int) -> [String] { (drum ? ["Play drum", "Play kit"] : ["Play riff", "Play stack"]).map { named(app, "\($0), lane \(lane)").value } }
            for lane in 1...4 {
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
        let app = open()
        func plays() -> [String] { ["Play riff, lane 1", "Play stack, lane 1"].map { named(app, $0).value } }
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
        let app = open(), a = out(app, "out.output.1"); XCTAssertEqual(a.value, "not muted")
        probe("hostMuteSoon"); at(app, a).press(forDuration: 2); Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(out(app, "out.output.1").value, "muted")
        tap(app, a); XCTAssertEqual(out(app, "out.output.1").value, "not muted", "the next tap is a tap")
    }

    /// A scene lands and the page has not followed it yet: its timers are stopped here; in life that is a thirtieth of a second. A tap on an output mutes that one in the scene that is playing now, and brings nothing of the scene before back.
    func testATapRightAfterASceneLandsLeavesItsOtherMutesAlone() {
        let app = open()
        func mutes() -> [String] { (1...4).map { out(app, "out.output.\($0)").value } }
        func capture(_ n: Int) { tap(app, out(app, "emitterTab.scenes")); at(app, out(app, "scenes.slot.\(n)")).press(forDuration: 0.9); Thread.sleep(forTimeInterval: 0.6); XCTAssertEqual(out(app, "scenes.slot.\(n)").value, "playing") }
        tap(app, out(app, "out.output.2")); tap(app, out(app, "out.output.3")); capture(1)                        // scene 1 has B and C muted
        tap(app, named(app, "OUT")); tap(app, out(app, "out.output.2")); tap(app, out(app, "out.output.3")); capture(2)      // scene 2, playing, nothing
        tap(app, named(app, "Play")); Thread.sleep(forTimeInterval: 1); probe("hostStopPage"); Thread.sleep(forTimeInterval: 0.3)      // first the page's timers, then the scene, or a slow machine is past the bar line
        tap(app, out(app, "scenes.slot.1")); Thread.sleep(forTimeInterval: 4)                                                        // the bar line passes
        tap(app, named(app, "OUT")); XCTAssertEqual(mutes(), ["not muted", "not muted", "not muted", "not muted"], "the page still shows scene 2")
        tap(app, out(app, "out.output.1")); probe("hostRunPage"); Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(mutes(), ["muted", "muted", "muted", "not muted"], "scene 1's B and C, and the tap's A")
        tap(app, named(app, "Undo")); XCTAssertEqual(mutes(), ["not muted", "muted", "muted", "not muted"], "one step back: the tap alone")
    }

    /// §4.4 / §9.9 — holding does nothing extra: one tap, on release inside. A finger that slides off does nothing at all.
    func testALongPressIsOneTapAndASlideOffIsNone() {
        let app = open()
        for id in [part(0, false, 1), part(3, false, 2), "out.output.3", "out.lane.2"] {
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
        let app = open()
        for id in [part(0, false, 1), "out.output.3", "out.lane.2"] {
            let e = out(app, id), steps = undo(app)
            probe("hideSoon"); at(app, e).press(forDuration: 2); Thread.sleep(forTimeInterval: 0.6)
            XCTAssertEqual(out(app, id).value, e.value, "\(id): the page was hidden under the finger"); XCTAssertEqual(undo(app), steps)
            tap(app, e); XCTAssertNotEqual(out(app, id).value, e.value, "\(id): the next tap is a tap"); XCTAssertEqual(undo(app), steps + 1)
        }
    }
    /// …and a host may give the audio unit another session while the page is away. What OUT remembers of the old one goes with it: a lane saved muted there has nothing to put back, so a tap turns both of its parts on.
    func testAnotherSessionWhileThePageIsHiddenTakesTheMutesMemoryWithIt() {
        let app = open()
        func plays() -> [String] { ["Play riff, lane 1", "Play stack, lane 1"].map { named(app, $0).value } }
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
        let app = open()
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

    /// For the eye: the ferry's three boards and the muted looks, dark and light, in both orientations.
    func testPictures() throws {
        guard ProcessInfo.processInfo.environment["FF_OUT_SHOTS"].map({ !$0.isEmpty }) == true else { throw XCTSkip("TEST_RUNNER_FF_OUT_SHOTS not set") }
        continueAfterFailure = true
        let only = ProcessInfo.processInfo.environment["FF_OUT_ORIENTATION"] ?? ""
        for (oName, o) in [("port", UIDeviceOrientation.portrait), ("land", .landscapeLeft)] where only.isEmpty || only == oName {
            XCUIDevice.shared.orientation = o
            for (look, appearance) in [("dark", "0"), ("light", "1")] { for drum in [false, true] {
                let app = open(drum: drum, ["-fourfold.appearance", appearance]), tag = "\(oName)-\(look)-\(drum ? "drum" : "melodic")"
                if drum { let kit = self.look(app).filter { $0.label.hasPrefix("Lane ") && $0.label.contains(", ") && $0.frame.width > 20 && $0.inside.count > 1 && $0.value.hasPrefix("off") }     // light some of the kit: a fresh drum session has none lit
                    for (i, n) in kit.enumerated() where i % 9 == 2 || i % 7 == 3 { tap(app, n) } }
                for l in 1...4 { let b = named(app, "\(drum ? "Play kit" : "Play stack"), lane \(l)"); if b.value == "off" { tap(app, b) } }
                let h = out(app, "out.lane.4"); if h.value == "muted" { tap(app, h) }
                shot("\(tag)-1-before-any-note")
                tap(app, named(app, "Play")); Thread.sleep(forTimeInterval: 3); shot("\(tag)-2-as-opened"); Thread.sleep(forTimeInterval: 0.4); shot("\(tag)-2-as-opened-b")
                let page = self.look(app), want: [[Int]] = [[0], [0, 1], [1], [1, 2], [2, 3], [0], [3], [1, 3]]     // each part's outputs on the "all four outputs" boards
                for p in 0..<8 { for o in 0..<4 { if let b = page.first(where: { $0.id == "out.part.\(p + 1).\(o + 1)" }), (b.value == "on") != want[p].contains(o) { at(app, b).tap() } } }
                for (i, wait) in [2.5, 0.33, 0.41, 0.57].enumerated() { Thread.sleep(forTimeInterval: wait); shot("\(tag)-3-four-outputs-\(i)") }
                for id in ["out.output.2", "out.lane.3"] { if let n = page.first(where: { $0.id == id }) { at(app, n).tap() } }
                for i in 0..<3 { Thread.sleep(forTimeInterval: i == 0 ? 2 : 0.3); shot("\(tag)-4-b-and-lane-3-muted-\(i)") }
                tap(app, named(app, "Stop")); Thread.sleep(forTimeInterval: 2); shot("\(tag)-5-stopped")
                app.terminate()
            } }
        }
    }
}
