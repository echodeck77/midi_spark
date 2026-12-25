//  FourfoldMiniUITests.swift
//  FOURFOLD MINI (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §9 tests 3, 8 and 10 and §5.7: what only the running app can show. The box and its two states, the strips' gestures, OUT against the POOL tab, and that nothing
//  the Mini leaves out can be reached. Frames, the variant, the scale and the minimums are `PhoneLayoutTests`; documents are the harness's `MiniChecks`. `Scripts/fourfold-harness/mini-tests.sh` runs it (402 × 874 is TALL, 375 × 667 SHORT).

import XCTest

final class FourfoldMiniUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// The page in ONE look (`FourfoldOutGridUITests` says why).
    private struct Node { let id: String, label: String, value: String, frame: CGRect, inside: [String], selected: Bool, button: Bool }
    private func look(_ app: XCUIApplication) -> [Node] {
        var out: [Node] = []
        func walk(_ s: XCUIElementSnapshot, _ inside: [String]) {
            out.append(Node(id: s.identifier, label: s.label, value: (s.value as? String) ?? "", frame: s.frame, inside: inside, selected: s.isSelected, button: s.elementType == .button))
            for c in s.children { walk(c, inside + [s.label]) }
        }
        if let s = try? app.snapshot() { walk(s, []) } else { XCTFail("the page can't be read") }
        return out
    }
    private func node(_ app: XCUIApplication, _ what: String, file: StaticString = #filePath, line: UInt = #line, _ match: (Node) -> Bool) -> Node {
        for _ in 0..<20 { if let n = look(app).first(where: match) { return n }; Thread.sleep(forTimeInterval: 0.25) }
        XCTFail("expected \(what) on screen", file: file, line: line); return Node(id: "", label: "", value: "", frame: .zero, inside: [], selected: false, button: false)
    }
    private func named(_ app: XCUIApplication, _ label: String, file: StaticString = #filePath, line: UInt = #line) -> Node { node(app, label, file: file, line: line) { $0.label == label } }
    private func point(_ app: XCUIApplication, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)) }
    private func tap(_ app: XCUIApplication, _ n: Node) { point(app, n.frame.midX, n.frame.midY).tap(); Thread.sleep(forTimeInterval: 0.45) }
    private func tap(_ app: XCUIApplication, _ label: String, file: StaticString = #filePath, line: UInt = #line) { tap(app, named(app, label, file: file, line: line)) }

    private func open(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--undo-probe"] + extra; app.launch()
        _ = named(app, "Edit lane 1"); return app
    }
    /// What the page says of its undo stack and its document (`FourfoldUndoProbe`).
    private func probe(_ app: XCUIApplication) -> [String: String] {
        Thread.sleep(forTimeInterval: 0.5)
        var d: [String: String] = [:]
        for p in node(app, "the undo probe", { $0.id == "undoProbe" }).value.split(separator: " ") { let kv = p.split(separator: "=", maxSplits: 1); if kv.count == 2 { d[String(kv[0])] = String(kv[1]) } }
        XCTAssertEqual([d["agree"], d["stage"], d["box"]], ["1", "1", "1"], "the page, the document and the engine agree"); return d
    }
    private func steps(_ app: XCUIApplication) -> Int { Int(probe(app)["undo"] ?? "") ?? -1 }

    private struct Box: Equatable { var state: String, edit: [Int], tab: String }
    /// The box as VoiceOver has it: "Grids" or "Lane n", the edit buttons that are on, and the selected tab's first word.
    private func box(_ app: XCUIApplication) -> Box {
        let all = look(app), state = all.first { ["Grids", "Lane 1", "Lane 2", "Lane 3", "Lane 4"].contains($0.label) && $0.frame.minY > 250 }?.label ?? "none"
        let edit = (1...4).filter { n in all.contains { $0.label == "Edit lane \(n)" && $0.selected } }
        let tabs = all.filter { $0.selected && $0.button && $0.inside.contains(state) && $0.frame.height >= 36 && Self.tabs.contains(Self.word($0.label)) }.sorted { $0.frame.minY < $1.frame.minY }
        return Box(state: state, edit: edit, tab: tabs.first.map { Self.word($0.label) } ?? "none")
    }
    private static func word(_ s: String) -> String { String(s.prefix { $0 != "," }) }
    private static let lanes = ["Pool", "Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill", "Alt"], grids = ["Riff", "Stack", "Velocity and gate", "Out"], tabs = Set(lanes + grids)
    private func boxTab(_ app: XCUIApplication, _ name: String) { tap(app, node(app, "the box's \(name) tab") { Self.word($0.label) == name && $0.button && $0.frame.height >= 36 && ($0.inside.contains("Grids") || $0.inside.contains { $0.hasPrefix("Lane ") }) }) }

    /// §9.8: edit on, edit off, lane to lane, tab memory; none of it in the document or in undo.
    func testTheBox() {
        let app = open(), before = probe(app)
        XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Riff"), "§6.2: GRIDS on first launch")
        for g in ["Stack", "Velocity and gate", "Out"] { boxTab(app, g); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: g)) }
        tap(app, "Edit lane 2"); XCTAssertEqual(box(app), Box(state: "Lane 2", edit: [2], tab: "Pool"))
        for t in Self.lanes.dropFirst() { boxTab(app, t); XCTAssertEqual(box(app), Box(state: "Lane 2", edit: [2], tab: t)) }
        boxTab(app, "Gate")
        for n in [4, 1, 3] { tap(app, "Edit lane \(n)"); XCTAssertEqual(box(app), Box(state: "Lane \(n)", edit: [n], tab: "Gate"), "§6.7: another lane, the same tab") }
        tap(app, "Edit lane 3"); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Out"), "§6.2: the button that is on goes back to the grids, on the grid that was showing")
        tap(app, "Edit lane 1"); XCTAssertEqual(box(app), Box(state: "Lane 1", edit: [1], tab: "Gate"), "…and the lane tab is still Gate")
        let after = probe(app)
        XCTAssertEqual(after["undo"], before["undo"], "§6.9: nothing in undo"); XCTAssertEqual(after["snap"], before["snap"], "…nor in the document"); XCTAssertEqual(after["doc"], before["doc"])
    }

    /// §5.7, in GRIDS and with a lane open: a tap on a step is that step's hit, a drag is the strip's drag, the PLAY buttons switch their part, and none of them opens or changes a lane.
    func testTheStripsGestures() {
        let app = open()
        func hits(_ lane: Int) -> String { probe(app)["lanes"]?.split(separator: ",").dropFirst(lane - 1).first.map(String.init) ?? "?" }   // "steps/hits r offset"
        for state in ["Grids", "Lane 4"] {
            if state != "Grids" { tap(app, "Edit lane 4") }
            let shown = box(app); XCTAssertEqual(shown.state, state)
            for (lane, n) in [(1, 8), (2, 16), (3, 8), (4, 8)] {
                let strip = named(app, "Lane \(lane) step strip"), was = hits(lane), undo = steps(app), y = strip.frame.midY + strip.frame.height * 0.15
                let x = strip.frame.minX + strip.frame.width * 1.5 / CGFloat(n)   // step 2, a rest in every lane of a new session
                point(app, x, y).tap(); Thread.sleep(forTimeInterval: 0.4)
                XCTAssertNotEqual(hits(lane), was, "lane \(lane): a tap on a rest is a hit"); XCTAssertEqual(steps(app), undo + 1, "one undo step")
                point(app, x, y).tap(); Thread.sleep(forTimeInterval: 0.4)
                XCTAssertEqual(steps(app), undo + 2); XCTAssertEqual(hits(lane).split(separator: "r").first, was.split(separator: "r").first, "lane \(lane): and a second tap takes it away")
                tap(app, "Undo"); tap(app, "Undo"); XCTAssertEqual(hits(lane), was)
                XCTAssertEqual(box(app), shown, "§5.7: touching the steps never opens a lane")
            }
            // a drag along the steps
            let strip = named(app, "Lane 2 step strip"), was = hits(2), undo = steps(app), y = strip.frame.midY + strip.frame.height * 0.15
            point(app, strip.frame.minX + strip.frame.width * 0.3, y).press(forDuration: 0.05, thenDragTo: point(app, strip.frame.minX + strip.frame.width * 0.7, y)); Thread.sleep(forTimeInterval: 0.5)
            XCTAssertNotEqual(hits(2), was, "a drag along lane 2's steps moves them"); XCTAssertEqual(steps(app), undo + 1); XCTAssertEqual(box(app), shown); tap(app, "Undo"); XCTAssertEqual(hits(2), was)
            for lane in 1...4 {
                for part in ["Play riff", "Play stack"] {
                    let b = named(app, "\(part), lane \(lane)"), undo = steps(app)
                    tap(app, b); XCTAssertNotEqual(named(app, "\(part), lane \(lane)").value, b.value, "\(part), lane \(lane)"); XCTAssertEqual(steps(app), undo + 1); XCTAssertEqual(box(app), shown)
                    tap(app, "Undo"); XCTAssertEqual(named(app, "\(part), lane \(lane)").value, b.value)
                }
            }
        }
    }

    /// §6.3: the ribbons, the STACK cells and the % sliders work in the box as on Fourfold's panel. Each press says what it holds in the engine (`held` = column << 16 | riff rank << 8 | stack rank) and lets go when the page is hidden under it.
    func testTheGridsUnderAFinger() {
        let app = open(["--autoplay"])
        func raw() -> [String: String] {
            var d: [String: String] = [:]
            for p in node(app, "the undo probe", { $0.id == "undoProbe" }).value.split(separator: " ") { let kv = p.split(separator: "=", maxSplits: 1); if kv.count == 2 { d[String(kv[0])] = String(kv[1]) } }
            return d
        }
        func press(_ x: CGFloat, _ y: CGFloat, _ what: String, holds: String) {
            XCTAssertEqual(raw()["held"], "0", "\(what): nothing held yet")
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.hidePage" as CFString), nil, nil, true)
            point(app, x, y).press(forDuration: 2.5); Thread.sleep(forTimeInterval: 0.8)
            let p = raw(); XCTAssertEqual(p["left"], holds, what); XCTAssertEqual(p["held"], "0", "\(what): let go")
        }
        let r8 = named(app, "Rank 8").frame, r1 = named(app, "Rank 1").frame, out = r8.width + 4, cell = (named(app, "Riff").frame.width * 4 - out) / 8   // the grid is as wide as its tab row
        press(r8.midX, r8.midY, "the RIFF rank ribbon", holds: "ribbon:800")
        press(r1.minX + out + cell * 1.5, r1.maxY + 25, "the rails, column 2", holds: "ribbon:20000")
        boxTab(app, "Stack")
        let c = node(app, "lane 1's rank 1") { $0.label.hasPrefix("Lane 1, rank 1,") }.frame
        press(c.midX, c.midY, "a STACK cell", holds: "stack:100"); press(c.minX - 24, c.midY, "the STACK ribbon", holds: "ribbon:1")
        // the % editors: a slider lies on its row or its column, and a drag on it writes, one undo step a drag
        tap(app, "Stop")
        for (grid, axis, slider, row) in [("Stack", "rank", "Rank 8 chance", true), ("Stack", "lane", "Lane 3 chance", false), ("Riff", "rank", "Rank 8 chance", true), ("Riff", "position", "Position 3 chance", false)] {
            boxTab(app, grid); tap(app, "\(grid) chance"); tap(app, "Chance by \(axis)")
            let s = named(app, slider), undo = steps(app); XCTAssertEqual(s.value, "100 percent", slider)
            XCTAssertTrue(row ? s.frame.width > 250 && s.frame.height < 40 : s.frame.height > 180 && s.frame.width < 90, "\(slider): \(s.frame)")
            if row { point(app, s.frame.minX + s.frame.width * 0.9, s.frame.midY).press(forDuration: 0.05, thenDragTo: point(app, s.frame.minX + s.frame.width * 0.4, s.frame.midY)) }
            else { point(app, s.frame.midX, s.frame.minY + s.frame.height * 0.1).press(forDuration: 0.05, thenDragTo: point(app, s.frame.midX, s.frame.minY + s.frame.height * 0.6)) }
            Thread.sleep(forTimeInterval: 0.4)
            let v = Int(named(app, slider).value.prefix { $0.isNumber }) ?? -1; XCTAssertTrue((36...44).contains(v), "\(slider): \(v)"); XCTAssertEqual(steps(app), undo + 1)
            // as on Fourfold's page, a tap anywhere outside the grid closes the editor and does nothing else
            tap(app, "Undo"); XCTAssertFalse(look(app).contains { $0.label == slider }, "closed"); XCTAssertEqual(steps(app), undo + 1)
            tap(app, "Undo"); XCTAssertEqual(steps(app), undo)
            tap(app, "\(grid) chance"); tap(app, "Chance by \(axis)"); XCTAssertEqual(named(app, slider).value, "100 percent")
            tap(app, "Edit lane 1"); XCTAssertFalse(look(app).contains { $0.label == slider }, "closed"); XCTAssertEqual(box(app).state, "Grids")
        }
    }

    /// §9.10: OUT writes the routing field the POOL tab's outputs write, with one undo step.
    func testOutAndThePoolTab() {
        let app = open()
        /// A lane's four POOL discs for a part.
        func discs(_ lane: Int, _ second: Bool) -> [Node] {
            if box(app).state != "Lane \(lane)" { tap(app, "Edit lane \(lane)") }
            if box(app).tab != "Pool" { boxTab(app, "Pool") }
            return look(app).filter { $0.label.hasPrefix("Output ") && $0.inside.contains(second ? "Stack outputs" : "Riff outputs") }.sorted { $0.frame.minX < $1.frame.minX }
        }
        func grid() { let b = box(app); if let n = b.edit.first { tap(app, "Edit lane \(n)") }; if box(app).tab != "Out" { boxTab(app, "Out") } }
        for (lane, second, o) in [(1, false, 1), (2, true, 3), (4, false, 0)] {
            let id = "out.part.\((lane - 1) * 2 + (second ? 1 : 0) + 1).\(o + 1)"
            let d = discs(lane, second); XCTAssertEqual(d.count, 4)
            grid(); let b = node(app, id) { $0.id == id }, undo = steps(app)
            XCTAssertEqual(b.value, d[o].value, "both agree before"); XCTAssertGreaterThanOrEqual(b.frame.width, 32); XCTAssertGreaterThanOrEqual(b.frame.height, 44)
            tap(app, b); let now = node(app, id) { $0.id == id }.value
            XCTAssertNotEqual(now, b.value); XCTAssertEqual(steps(app), undo + 1, "one undo step")
            XCTAssertEqual(discs(lane, second)[o].value, now, "the POOL tab follows OUT")
            tap(app, discs(lane, second)[o]); grid()
            XCTAssertEqual(node(app, id) { $0.id == id }.value, b.value, "OUT follows the POOL tab"); XCTAssertEqual(steps(app), undo + 2)
        }
    }

    /// §2.2, §9.3: nothing the Mini leaves out is anywhere on the page, in any state of the box, stopped or playing.
    func testNothingLeftOutCanBeReached() {
        for extra in [[], ["--autoplay"]] {
            let app = open(extra)
            func check(_ at: String) {
                for n in look(app) where !n.label.isEmpty {
                    let l = n.label.lowercased(), words = Set(l.split { !$0.isLetter }.map(String.init))
                    XCTAssertTrue(words.isDisjoint(with: ["mix", "ratch", "ratchet", "ratchets", "cc", "scene", "scenes", "reel", "drum", "drums", "kit", "melodic", "random", "lock", "latch", "help"]), "\(at): “\(n.label)”")
                }
            }
            for g in Self.grids { boxTab(app, g); check("GRIDS \(g)") }
            for n in 1...4 { tap(app, "Edit lane \(n)"); for t in Self.lanes { boxTab(app, t); check("lane \(n) \(t)") } }
            app.terminate()
        }
    }

    /// The extension's main thread has 1 MB of stack: the phone's page stays under Fourfold's own budget (`FourfoldStackBudgetTests`; Debug build) through every state of the box, playing.
    func testTheStackBudget() {
        let app = open(["--stack-probe", "--autoplay"])
        func deepest() -> Int { Thread.sleep(forTimeInterval: 0.6); return Int(node(app, "the stack probe") { $0.label == "Stack probe" }.value.filter { $0.isNumber }) ?? -1 }   // "deepest=372 KB"
        for g in Self.grids { boxTab(app, g) }; print("MINI STACK grids: \(deepest()) KB")
        for n in 1...4 { tap(app, "Edit lane \(n)"); for t in Self.lanes { boxTab(app, t) } }
        let kb = deepest(); print("MINI STACK with every lane tab: \(kb) KB (budget 600)")
        XCTAssertGreaterThan(kb, 0); XCTAssertLessThan(kb, 600)
    }

    /// Paul 2026-12-25: − and + step the tempo by 1, a drag along the number changes it, and it is no part of undo.
    func testTheTransportRow() {
        let app = open(), undo = steps(app)
        func tempo() -> Node { node(app, "the tempo") { $0.label.hasPrefix("Tempo, ") } }   // "Tempo, 120 beats per minute"
        func bpm() -> Int { Int(tempo().label.split(separator: " ").dropFirst().first ?? "") ?? -1 }
        XCTAssertEqual(bpm(), 120); let t = tempo()
        point(app, t.frame.midX, t.frame.midY).press(forDuration: 0.05, thenDragTo: point(app, t.frame.midX + 90, t.frame.midY)); Thread.sleep(forTimeInterval: 0.4)
        XCTAssertGreaterThan(bpm(), 135); XCTAssertLessThanOrEqual(bpm(), 152)
        point(app, t.frame.midX, t.frame.midY).tap(); let now = bpm()
        XCTAssertGreaterThan(now, 135, "a tap changes nothing")
        XCTAssertEqual(steps(app), undo)
        // the masters
        for m in ["Play riff, all lanes", "Play stack, all lanes"] {
            let b = named(app, m), undo = steps(app); tap(app, b); XCTAssertNotEqual(named(app, m).value, b.value, m); XCTAssertEqual(steps(app), undo + 1); tap(app, "Undo"); XCTAssertEqual(named(app, m).value, b.value)
        }
    }
}
