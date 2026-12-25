//  FourfoldDrumRatchUITests.swift — DRUM RATCH ON THE LANES (Docs/ferry-drum-ratch-lanes.md): what only the real page can show. The RATCH tab is on the strip in a DRUM session and not in a MELODIC one; each lane
//  card holds a DRUM and a KIT ratchet; a toggle is one undo step, and the page, the document and the engine agree after it; opening a part's settings changes no data and shrinks the other part to a strip that
//  still works (§7 test 21); the bottom-right panel has no RATCH tab in a new DRUM session (test 24). Frames, ticks and words are `LaneRatchetTabTests`.
//  Pictures are written as PNGs into TEST_RUNNER_FF_RATCH_SHOTS when it names a folder.

import XCTest

final class FourfoldDrumRatchUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    private struct Node { let id: String, label: String, value: String, frame: CGRect }
    private func look(_ app: XCUIApplication) -> [Node] {
        var out: [Node] = []
        func walk(_ s: XCUIElementSnapshot) { out.append(Node(id: s.identifier, label: s.label, value: (s.value as? String) ?? "", frame: s.frame)); for c in s.children { walk(c) } }
        if let s = try? app.snapshot() { walk(s) } else { XCTFail("the page can't be read") }
        return out
    }
    private func node(_ app: XCUIApplication, _ what: String, _ match: (Node) -> Bool) -> Node {
        for _ in 0..<20 { if let n = look(app).first(where: match) { return n }; Thread.sleep(forTimeInterval: 0.25) }
        XCTFail("expected \(what) on screen"); return Node(id: "", label: "", value: "", frame: .zero)
    }
    private func tap(_ app: XCUIApplication, _ n: Node) { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: n.frame.midX, dy: n.frame.midY)).tap(); Thread.sleep(forTimeInterval: 0.5) }
    private func id(_ app: XCUIApplication, _ id: String) -> Node { node(app, id) { $0.id == id } }
    private func undo(_ app: XCUIApplication) -> Int { let r = UndoProbeReading(id(app, "undoProbe").value); XCTAssertTrue(r.consistent, "the page, the document and the engine agree: \(r.raw.prefix(80))"); return r.undo }
    private func mode(_ app: XCUIApplication, _ name: String) { tap(app, node(app, "the \(name) mode switch") { $0.label == name && !$0.id.hasPrefix("emitterTab") && $0.frame.minY < 260 }) }
    private func ratchTab(_ app: XCUIApplication) -> Node? { look(app).first { ($0.label == "Ratch" || $0.label.hasPrefix("Ratch,")) && !$0.id.hasPrefix("emitterTab") && !$0.id.hasPrefix("laneRatch") } }
    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["FF_RATCH_SHOTS"], !dir.isEmpty else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }
    private func panelTabs(_ app: XCUIApplication) -> [String] { look(app).filter { $0.id.hasPrefix("emitterTab.") }.sorted { $0.frame.minX < $1.frame.minX }.map { $0.id } }

    func testTheRatchTabOnADrumSession() {
        for landscape in [false, true] {
            XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "--undo-probe"]; app.launch()
            _ = id(app, "undoProbe")
            XCTAssertNil(ratchTab(app), "MELODIC: no RATCH on the lane strip"); XCTAssertTrue(panelTabs(app).contains("emitterTab.ratch"), "MELODIC keeps RATCH on the outputs")
            mode(app, "Drum")
            XCTAssertEqual(panelTabs(app), ["emitterTab.out", "emitterTab.cc", "emitterTab.scenes"], "§5.1: a new DRUM session has no RATCH tab in the bottom-right panel")
            let tab = try! XCTUnwrap(ratchTab(app), "DRUM: RATCH on the lane strip"); tap(app, tab)
            // eight ratchets, all off, each named for its lane and part
            var page = look(app)
            for lane in 0..<4 { for part in 0..<2 {
                let t = try! XCTUnwrap(page.first { $0.id == "laneRatch.toggle.\(lane).\(part)" }, "lane \(lane + 1) part \(part)")
                XCTAssertEqual(t.label, "Lane \(lane + 1) \(part == 0 ? "drum" : "kit") ratchet"); XCTAssertEqual(t.value, "off")
                XCTAssertEqual(page.first { $0.id == "laneRatch.settings.\(lane).\(part)" }?.label, "Lane \(lane + 1) \(part == 0 ? "drum" : "kit") ratchet settings")
                XCTAssertGreaterThanOrEqual(t.frame.width, 43.5); XCTAssertGreaterThan(t.frame.height, 60, "a closed part's toggle is as tall as the part")
            } }
            let drum = page.first { $0.id == "laneRatch.toggle.1.0" }!, kit = page.first { $0.id == "laneRatch.toggle.1.1" }!
            XCTAssertLessThan(drum.frame.maxY, kit.frame.minY + 0.5, "DRUM above KIT, never side by side"); XCTAssertEqual(drum.frame.minX, kit.frame.minX, accuracy: 0.5)
            shot("\(landscape ? "land" : "port")-1-closed")
            // a toggle is one undo step
            let u0 = undo(app)
            tap(app, id(app, "laneRatch.toggle.1.0")); XCTAssertEqual(id(app, "laneRatch.toggle.1.0").value, "on"); XCTAssertEqual(undo(app), u0 + 1, "one step")
            // §7.21: opening a part changes no data and adds no undo step; the other part is a slim strip whose toggle still works; opening it closes the first
            tap(app, id(app, "laneRatch.settings.1.0")); XCTAssertEqual(id(app, "laneRatch.settings.1.0").value, "open"); XCTAssertEqual(undo(app), u0 + 1, "no step")
            page = look(app)
            let slim = try! XCTUnwrap(page.first { $0.id == "laneRatch.toggle.1.1" }); XCTAssertLessThan(slim.frame.height, 50, "the KIT is slim"); XCTAssertEqual(slim.value, "off")
            XCTAssertEqual(page.first { $0.id == "laneRatch.toggle.1.0" }?.value, "on", "nothing changed"); XCTAssertEqual(page.first { $0.id == "laneRatch.toggle.0.1" }?.frame.height ?? 0 > 60, true, "other lanes are untouched")
            shot("\(landscape ? "land" : "port")-2-drum-open")
            tap(app, slim); XCTAssertEqual(id(app, "laneRatch.toggle.1.1").value, "on", "the slim part's toggle works"); XCTAssertEqual(undo(app), u0 + 2)
            tap(app, id(app, "laneRatch.settings.1.1")); XCTAssertEqual(id(app, "laneRatch.settings.1.1").value, "open"); XCTAssertEqual(id(app, "laneRatch.settings.1.0").value, "closed", "opening one closes the lane's other")
            XCTAssertLessThan(id(app, "laneRatch.toggle.1.0").frame.height, 50, "the DRUM is slim now"); XCTAssertEqual(undo(app), u0 + 2)
            shot("\(landscape ? "land" : "port")-3-kit-open")
            tap(app, id(app, "laneRatch.settings.1.1")); XCTAssertEqual(id(app, "laneRatch.settings.1.1").value, "closed"); XCTAssertGreaterThan(id(app, "laneRatch.toggle.1.0").frame.height, 60, "both closed again")
            // every control stays inside its lane card's width, and none overlaps another ratchet's
            page = look(app)
            let toggles = page.filter { $0.id.hasPrefix("laneRatch.toggle.") }
            for (i, a) in toggles.enumerated() { for b in toggles[(i + 1)...] { XCTAssertFalse(a.frame.insetBy(dx: 1, dy: 1).intersects(b.frame), "\(a.id) over \(b.id)") } }
            // MELODIC again: the tab is gone, the ratchets stay stored (back in DRUM they are still on)
            mode(app, "Melodic"); XCTAssertNil(ratchTab(app)); XCTAssertFalse(look(app).contains { $0.id.hasPrefix("laneRatch.") }); XCTAssertTrue(panelTabs(app).contains("emitterTab.ratch"))
            mode(app, "Drum"); tap(app, try! XCTUnwrap(ratchTab(app)))
            XCTAssertEqual(id(app, "laneRatch.toggle.1.0").value, "on"); XCTAssertEqual(id(app, "laneRatch.toggle.1.1").value, "on")
            _ = undo(app)
            app.terminate()
        }
    }
}
