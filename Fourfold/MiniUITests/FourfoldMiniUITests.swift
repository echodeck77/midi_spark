//  FourfoldMiniUITests.swift
//  FOURFOLD MINIS (ferry 2026-12-27, `Docs/ferry-minis.md`) §12 tests 5, 9, 10, 11, 12 and 13: what only the running app can show. The box and its states, the strips' gestures, CHORDS and the key panel, OUT against the lanes'
//  own outputs, and that nothing a Mini leaves out can be reached. Frames, shapes, scales and minimums are `PhoneLayoutTests`; documents are the harness's `MiniChecks`.
//  `Scripts/fourfold-harness/mini-tests.sh` runs it: Mini Melodic, or with `PRODUCT=drums` Mini Drums; upright, or with `SHAPE=side` on its side. A test of one product is skipped in the other.

import UIKit
import XCTest

final class FourfoldMiniUITests: XCTestCase {
    private static let env = ProcessInfo.processInfo.environment
    private static let drums = env["FOURFOLD_MINI_PRODUCT"] == "drums", side = env["FOURFOLD_MINI_SHAPE"] == "side"
    private var drums: Bool { Self.drums }
    override func setUp() { continueAfterFailure = false; XCUIDevice.shared.orientation = Self.side ? .landscapeLeft : .portrait }
    /// The two parts as the buttons say them, and the mode this product hasn't got.
    private static let first = drums ? "drum" : "riff", second = drums ? "kit" : "stack", other = drums ? "MELODIC" : "DRUM", otherMini = drums ? "Fourfold Mini Melodic" : "Fourfold Mini Drums"
    private func melodicOnly() throws { if drums { throw XCTSkip("Mini Melodic's") } }
    private static func newApp() -> XCUIApplication { drums ? XCUIApplication(bundleIdentifier: "com.paulbarrett.FourfoldMiniDrums") : XCUIApplication() }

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
        let app = Self.newApp(); app.launchArguments = ["--fresh", "--undo-probe"] + extra; app.launch()
        XCUIDevice.shared.orientation = Self.side ? .landscapeLeft : .portrait; _ = node(app, "lane 1's number") { $0.id == "number-1" || $0.label == "Edit lane 1" }; Thread.sleep(forTimeInterval: 0.6); return app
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
    private static let states = ["Grids", "Lane 1", "Lane 2", "Lane 3", "Lane 4", "Key"]
    /// The box as VoiceOver has it: "Grids", "Lane n" or "Key", the edit buttons that are on, and the selected tab's first word.
    /// MINI MELODIC 2: Mini Melodic's grids are buttons in a bar of their own ("grid-Riff" …), and the key and the chords open over the lanes and the box. `tab` is then the lit grid button, or a lane's selected tab; were a grid button
    /// lit while a lane shows, it would read "Gate+Out".
    private func box(_ app: XCUIApplication) -> Box {
        if !drums {
            let all = look(app), edit = (1...4).filter { n in all.contains { $0.label == "Edit lane \(n)" && $0.selected } }
            let lit = all.filter { $0.id.hasPrefix("grid-") && $0.selected }.map { String($0.id.dropFirst(5)) }
            if all.contains(where: { $0.label == "Chords" && !$0.button && $0.frame.height > 150 }) { return Box(state: "Key and chords", edit: edit, tab: lit.first ?? "none") }
            if let lane = all.last(where: { Self.states.contains($0.label) && $0.label.hasPrefix("Lane ") && $0.frame.height > 200 }) {
                let tab = all.filter { $0.id.hasPrefix("lane-") && $0.selected }.map { String($0.id.dropFirst(5)) }
                return Box(state: lane.label, edit: edit, tab: (tab + lit).isEmpty ? "none" : (tab + lit).joined(separator: "+"))
            }
            return Box(state: all.contains { $0.label.hasSuffix(" grid") && $0.frame.height > 200 } ? "Grids" : "none", edit: edit, tab: lit.isEmpty ? "none" : lit.joined(separator: "+"))
        }
        let all = look(app), state = all.filter { Self.states.contains($0.label) && $0.frame.height > 200 }.map(\.label).last ?? "none"
        let edit = (1...4).filter { n in all.contains { $0.label == "Edit lane \(n)" && $0.selected } }
        let tabs = all.filter { $0.selected && $0.button && $0.inside.contains(state) && $0.frame.height >= 26 && Self.tabs.contains(Self.word($0.label)) }.sorted { $0.frame.minY < $1.frame.minY }
        return Box(state: state, edit: edit, tab: tabs.first.map { Self.word($0.label) } ?? "none")
    }
    private static func word(_ s: String) -> String { String(s.prefix { $0 != "," }) }
    private static let lanes = drums ? ["Pool", "Euclid", "Kit", "Velocity", "Gate", "Resets", "Fill"] : ["Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill"]
    private static let grids = drums ? ["Kit", "Velocity and gate", "Out"] : ["Riff", "Stack", "Velocity and gate", "Out"], tabs = Set(lanes + grids), openingTab = drums ? "Kit" : "Euclid"
    /// A tab of the box by its name. Mini Melodic: a lane's tab while a lane shows and has one of that name, otherwise the grid's button in the grid bar (`gridButton`).
    private func boxTab(_ app: XCUIApplication, _ name: String) {
        if !drums { if box(app).state.hasPrefix("Lane "), Self.lanes.contains(name) { tap(app, node(app, "the lane's \(name) tab") { $0.id == "lane-\(name)" }) } else { gridButton(app, name) }; return }
        tap(app, node(app, "the box's \(name) tab") { Self.word($0.label) == name && $0.button && $0.frame.height >= 26 && !Set($0.inside).isDisjoint(with: Self.states) }) }

    private func gridButton(_ app: XCUIApplication, _ name: String) { tap(app, node(app, "the grid bar's \(name)") { $0.id == "grid-\(name)" }) }

    /// MINI MELODIC 2 test 9, on the page: one thing is lit, a grid button, an edit button or the key button, and none while LOAD or settings is open; the key and chords close back to what they opened over; a second tap on an
    /// edit button changes nothing; none of it is in the document or in undo.
    func testOneThingIsLit() throws {
        try melodicOnly(); let app = open(), before = probe(app)
        func key() -> Node { node(app, "the key button") { $0.label == "Key and chords" && $0.button } }
        XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Riff"), "5.3: the first launch opens on RIFF")
        for g in Self.grids.dropFirst() { gridButton(app, g); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: g)) }
        tap(app, "Edit lane 2"); XCTAssertEqual(box(app), Box(state: "Lane 2", edit: [2], tab: "Euclid"))
        for t in Self.lanes.dropFirst() { boxTab(app, t); XCTAssertEqual(box(app), Box(state: "Lane 2", edit: [2], tab: t)) }
        boxTab(app, "Gate"); for n in [4, 1, 3] { tap(app, "Edit lane \(n)"); XCTAssertEqual(box(app), Box(state: "Lane \(n)", edit: [n], tab: "Gate"), "another lane, the same tab") }
        tap(app, "Edit lane 3"); XCTAssertEqual(box(app), Box(state: "Lane 3", edit: [3], tab: "Gate"), "3.5: a second tap does nothing")
        for g in Self.grids { gridButton(app, g); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: g), "4.4: a grid button is the way back"); gridButton(app, g); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: g), "…and on the lit one it does nothing"); tap(app, "Edit lane 3") }
        // §6.3: the key and the chords, over a lane and over a grid
        let both = Box(state: "Key and chords", edit: [], tab: "none"), lane = Box(state: "Lane 3", edit: [3], tab: "Gate")
        XCTAssertEqual(key().value.hasSuffix("collapsed"), true); tap(app, key()); XCTAssertEqual(box(app), both); XCTAssertTrue(key().value.hasSuffix("expanded")); XCTAssertFalse(look(app).contains { $0.label.hasPrefix("Edit lane") }, "6.2: the lanes aren't there")
        tap(app, key()); XCTAssertEqual(box(app), lane, "a second tap brings back the lane and its tab")
        tap(app, key()); gridButton(app, "Stack"); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Stack"), "a grid button closes them and shows that grid")
        tap(app, key()); XCTAssertEqual(box(app), both); tap(app, key()); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Stack"), "…and they close back onto a grid")
        // §4.5, §6.3: LOAD and settings
        for page in ["Presets", "Settings"] {
            func button() { tap(app, node(app, page) { $0.label == page && $0.frame.height < 60 }) }
            tap(app, "Edit lane 1"); button()
            var all = look(app); XCTAssertFalse(all.contains { ($0.id.hasPrefix("grid-") || $0.label.hasPrefix("Edit lane")) && $0.selected }, "\(page): no grid button or edit button is lit")
            let bar = all.filter { $0.id.hasPrefix("grid-") }, open = try XCTUnwrap(self.page(app, page), page)
            XCTAssertEqual(bar.count, 4); for b in bar { XCTAssertTrue(open.intersection(b.frame).isEmpty || Self.side, "\(page) covers \(b.label)"); XCTAssertTrue(app.buttons[b.id].firstMatch.isHittable, "\(page): \(b.label) is in reach") }
            gridButton(app, "Out"); XCTAssertNil(self.page(app, page), "\(page): a grid button closes it"); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Out"))
            tap(app, key()); button(); all = look(app); XCTAssertFalse(all.contains { $0.label == "Chords" && !$0.button && $0.frame.height > 150 }, "\(page) closes the key and the chords"); XCTAssertEqual(key().value.hasSuffix("collapsed"), true)
            if Self.side { tap(app, "Edit lane 2"); XCTAssertNil(self.page(app, page), "\(page): an edit button closes it"); XCTAssertEqual(box(app), Box(state: "Lane 2", edit: [2], tab: "Gate")) } else { button() }
            tap(app, key()); XCTAssertEqual(box(app), both, "the key button opens them from anywhere"); tap(app, key())
        }
        let after = probe(app)
        XCTAssertEqual(after["undo"], before["undo"], "nothing in undo"); XCTAssertEqual(after["snap"], before["snap"], "…nor in the document"); XCTAssertEqual(after["doc"], before["doc"])
    }

    // MARK: MINI SPLIT (ferry 2026-12-31, `Docs/ferry-mini-split.md`)

    private func splitTab(_ app: XCUIApplication, _ id: String) { tap(app, node(app, "the \(id) tab") { $0.id == "tab-\(id)" }) }
    private func number(_ app: XCUIApplication, _ n: Int) { tap(app, node(app, "number \(n)") { $0.id == "number-\(n)" }) }
    /// What the page shows: the lit tab, the open lane (its block is on the page), the number with the selected trait.
    private struct Split: Equatable { var tab: String, open: Int?, chosen: Int? }
    private func split(_ app: XCUIApplication) -> Split {
        let all = look(app), numbers = all.filter { $0.id.hasPrefix("number-") }
        return Split(tab: all.filter { $0.id.hasPrefix("tab-") && $0.selected }.map { String($0.id.dropFirst(4)) }.joined(separator: "+"),
                     open: all.contains { $0.id == "open-lane" } ? numbers.first { $0.value.hasSuffix("expanded") }.flatMap { Int($0.id.dropFirst(7)) } : nil, chosen: numbers.first { $0.selected }.flatMap { Int($0.id.dropFirst(7)) })
    }
    /// Tests 8 to 11 on the running page: eight tabs always there; a number opens its lane beside the grid and closes it; nothing else moves; the open lane's controls write; the grid still takes edits; none of the opening and
    /// closing is in the document or in undo.
    func testTheSplit() throws {
        try melodicOnly(); let app = open(), before = probe(app), ids = ["euclid", "riff", "stack", "vel", "gate", "resets", "fill", "out"], grids = ["riff", "stack", "vel", "gate"]
        func strips() -> Int { look(app).filter { $0.label.hasSuffix(" step strip") }.count }
        func still() -> [CGRect] { let all = look(app); return (ids.map { "tab-" + $0 } + (1...4).map { "number-\($0)" }).map { id in all.first { $0.id == id }?.frame ?? .zero } }
        XCTAssertEqual(split(app), Split(tab: "riff", open: nil, chosen: nil), "2.12: the first launch"); XCTAssertEqual(strips(), 4)
        let frames = still(); XCTAssertFalse(frames.contains(.zero), "eight tabs and four numbers")
        for t in grids {
            splitTab(app, t); XCTAssertEqual(split(app), Split(tab: t, open: nil, chosen: nil), t); XCTAssertEqual(strips(), 4)
            number(app, 2); XCTAssertEqual(split(app), Split(tab: t, open: 2, chosen: nil), "\(t): a number opens that lane"); XCTAssertEqual(strips(), 0, "\(t): no strip is under it"); for (a, b) in zip(still(), frames) { XCTAssertTrue(abs(a.minX - b.minX) < 0.5 && abs(a.minY - b.minY) < 0.5 && abs(a.height - b.height) < 0.5 && abs(a.width - b.width) < 6, "\(t): the tabs and the numbers stand still (the open lane's runs 5.5 wider): \(a), \(b)") }
            number(app, 4); XCTAssertEqual(split(app).open, 4); number(app, 4); XCTAssertEqual(split(app).open, nil, "\(t): its own number closes it"); XCTAssertEqual(strips(), 4)
            number(app, 3); splitTab(app, t); XCTAssertEqual(split(app), Split(tab: t, open: nil, chosen: nil), "\(t): so does the lit tab")
        }
        // "With lane 2 open on RIFF, a tap on STACK shows lane 2's stack settings with the stack grid."
        splitTab(app, "riff"); number(app, 2); for t in ["stack", "gate", "vel", "riff"] { splitTab(app, t); XCTAssertEqual(split(app), Split(tab: t, open: 2, chosen: nil)) }
        for t in ["euclid", "resets", "fill"] { splitTab(app, t); XCTAssertEqual(split(app), Split(tab: t, open: nil, chosen: 2), t); XCTAssertEqual(strips(), 4, "\(t): the four lanes stay in view"); number(app, 3); XCTAssertEqual(split(app).chosen, 3); number(app, 2) }
        splitTab(app, "out"); XCTAssertEqual(split(app), Split(tab: "out", open: nil, chosen: nil)); splitTab(app, "riff"); XCTAssertEqual(split(app).open, 2, "back on a grid the lane is open again")
        splitTab(app, "out"); number(app, 1); XCTAssertEqual(split(app), Split(tab: "euclid", open: nil, chosen: 1), "3.2: on OUT a number goes to EUCLID")
        // 7.2, 2.11
        splitTab(app, "gate"); XCTAssertEqual(split(app).open, 1); keyButton(app); XCTAssertEqual(split(app).tab, ""); keyButton(app); XCTAssertEqual(split(app), Split(tab: "gate", open: 1, chosen: nil)); keyButton(app); splitTab(app, "stack"); XCTAssertEqual(split(app), Split(tab: "stack", open: 1, chosen: nil))
        for page in ["Settings", "Presets"] { tap(app, node(app, page) { $0.label == page && $0.frame.height < 60 }); XCTAssertEqual(split(app).tab, "", page); splitTab(app, "riff"); XCTAssertEqual(split(app).tab, "riff", "\(page): one tap reaches a tab"); if split(app).open == nil { number(app, 1) }; splitTab(app, "stack") }
        let quiet = probe(app); XCTAssertEqual(quiet["undo"], before["undo"], "none of it is in undo"); XCTAssertEqual(quiet["doc"], before["doc"], "…nor in the document")
        // the open lane's controls write, the strip's PLAY among them, and the grid still takes an edit
        splitTab(app, "riff"); if split(app).open == nil { number(app, 1) }; var undo = steps(app)
        let play = node(app, "PLAY RIFF") { $0.label == "Play riff, lane 1" }; tap(app, play); XCTAssertEqual(steps(app), undo + 1); XCTAssertNotEqual(named(app, "Play riff, lane 1").value + "\(named(app, "Play riff, lane 1").selected)", play.value + "\(play.selected)"); tap(app, "Undo"); undo = steps(app)
        tap(app, "Backward"); XCTAssertEqual(steps(app), undo + 1, "a direction key"); splitTab(app, "vel"); let column = named(app, "Velocity column 3"); point(app, column.frame.midX, column.frame.minY + column.frame.height * 0.63).tap(); Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(named(app, "Velocity column 3").value, "level 2", "the grid takes edits with a lane open"); XCTAssertEqual(steps(app), undo + 2); XCTAssertEqual(split(app).open, 1)
    }

    /// GRIDS OVER THE LANES (Paul 2026-12-30): on RIFF, STACK, VELOCITY and GATE a lane's tab shows its grid over the lanes. "When switching lane level tabs the new overlays should close. When switching between lanes with
    /// the 1234 buttons, the new grid overlays should remain in place. When switching one of the main tabs it should close the overlay." VELOCITY and GATE: "walk and grid". The edit buttons stay in view and work, the
    /// grid is the real one (a touch on it is an edit, one undo step), and showing it is not in the document or in undo.
    func testTheGridOverTheLanes() throws {
        try melodicOnly(); let app = open(), before = probe(app)
        func over() -> [String] { look(app).filter { $0.id.hasPrefix("over-") && !$0.id.hasSuffix("-button") }.map(\.id) }
        func button(_ id: String) -> Node { node(app, id) { $0.id == id } }
        func walk(_ part: String, gate: Bool = false) -> Node { node(app, "\(part)'s walk") { $0.label == "\(part) \(gate ? "gate walk" : "walk")" && $0.button } }
        func lane(_ n: Int, _ tab: String, _ what: String, line: UInt = #line) { XCTAssertEqual(box(app), Box(state: "Lane \(n)", edit: [n], tab: tab), what, line: line) }
        tap(app, "Edit lane 2"); boxTab(app, "Riff"); XCTAssertEqual(over(), [], "nothing over the lanes until it is asked for"); XCTAssertEqual(button("over-riff-button").value, "collapsed")
        XCTAssertTrue(look(app).contains { $0.label == "Riff source" && $0.button }, "the tile's label line still opens the source picker")

        // RIFF: the riff picture shows the riff grid, right of the edit buttons, over the strips
        tap(app, button("over-riff-button")); XCTAssertEqual(over(), ["over-riff"]); XCTAssertEqual(button("over-riff-button").value, "expanded"); lane(2, "Riff", "the box is as it was")
        var all = look(app)
        let block = try XCTUnwrap(all.first { $0.id == "over-riff" }).frame, edits = (1...4).compactMap { n in all.first { $0.label == "Edit lane \(n)" }?.frame }
        let under = try XCTUnwrap(all.last { $0.label == "Lane 2" && $0.frame.height > 200 }).frame      // the box
        func strips(_ all: [Node]) -> [Node] { all.filter { n in (1...4).contains { n.label == "Play riff, lane \($0)" || n.label == "Play stack, lane \($0)" || n.label == "Lane \($0) step strip" } } }
        XCTAssertEqual(edits.count, 4, "the 1234 buttons are there")
        // (2.5: the grid's own panel is laid out 2 larger than the block all round and cut to it, as in the box, and what the page says of the block is that panel's frame)
        for e in edits { XCTAssertLessThanOrEqual(e.maxX, block.minX + 2.5, "an edit button is clear of the grid"); XCTAssertTrue(block.minY <= e.minY + 0.5 && block.maxY >= e.maxY - 0.5, "the grid is as tall as the four strips") }
        // (what the page says of the block's height is its panel's, with the layers that are cut away; the edit buttons above say how tall it is drawn)
        if !Self.side { XCTAssertLessThan(block.minY, under.minY, "the grid is over the lanes, above the box"); XCTAssertLessThanOrEqual(block.maxX, under.maxX + 2.5) } else { XCTAssertLessThanOrEqual(block.maxX, under.minX + 2.5, "beside the box") }
        XCTAssertGreaterThan(block.width, under.width * 0.8, "everything of the lanes but their edit buttons")
        XCTAssertEqual(strips(all).count, 0, "the strips' rows are not there under it")
        // "When switching between lanes with the 1234 buttons, the new grid overlays should remain in place."
        for n in [4, 1, 3] { tap(app, "Edit lane \(n)"); XCTAssertEqual(over(), ["over-riff"], "lane \(n)"); lane(n, "Riff", "another lane, the same tab, the same grid") }
        tap(app, button("over-riff-button")); XCTAssertEqual(over(), [], "a second tap takes it away"); XCTAssertEqual(strips(look(app)).count, 12, "and the strips are back")
        // "When switching lane level tabs the new overlays should close."
        tap(app, button("over-riff-button")); XCTAssertEqual(over(), ["over-riff"]); boxTab(app, "Stack"); XCTAssertEqual(over(), []); lane(3, "Stack", "STACK"); boxTab(app, "Riff"); XCTAssertEqual(over(), [], "and it is not there on the way back")

        // STACK: its grid button, at the end of the BASS row
        boxTab(app, "Stack"); XCTAssertEqual(button("over-stack-button").value, "collapsed"); tap(app, button("over-stack-button")); XCTAssertEqual(over(), ["over-stack"]); XCTAssertEqual(button("over-stack-button").value, "expanded")
        tap(app, "Edit lane 1"); XCTAssertEqual(over(), ["over-stack"]); lane(1, "Stack", "lane 1")
        // "When switching one of the main tabs it should close the overlay."
        gridButton(app, "Out"); XCTAssertEqual(over(), []); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Out")); tap(app, "Edit lane 1"); XCTAssertEqual(over(), [], "a lane comes back without it"); lane(1, "Stack", "lane 1 again")
        tap(app, button("over-stack-button")); XCTAssertEqual(over(), ["over-stack"]); keyButton(app); XCTAssertEqual(over(), []); keyButton(app); XCTAssertEqual(over(), [], "the key and the chords take it away"); lane(1, "Stack", "back on the lane")

        // VELOCITY and GATE: "walk and grid"
        for (tab, gate, id) in [("Velocity", false, "over-vel"), ("Gate", true, "over-gate")] {
            boxTab(app, tab); XCTAssertEqual(over(), [], tab); XCTAssertEqual(walk("Riff", gate: gate).value, "collapsed")
            tap(app, walk("Riff", gate: gate)); XCTAssertEqual(over(), [id], "\(tab): the tap that opens a walk shows its grid"); XCTAssertEqual(walk("Riff", gate: gate).value, "expanded")
            tap(app, walk("Stack", gate: gate)); XCTAssertEqual(over(), [id], "\(tab): the other walk, the same grid"); XCTAssertEqual(walk("Stack", gate: gate).value, "expanded"); XCTAssertEqual(walk("Riff", gate: gate).value, "collapsed")
            tap(app, "Edit lane 4"); XCTAssertEqual(over(), [id], "\(tab): another lane"); XCTAssertEqual(walk("Stack", gate: gate).value, "collapsed", "its own walks are closed, as on every change of lane")
            tap(app, walk("Stack", gate: gate)); XCTAssertEqual(over(), [id]); tap(app, walk("Stack", gate: gate)); XCTAssertEqual(over(), [], "\(tab): the tap that closes the walk takes the grid away"); tap(app, "Edit lane 1")
        }
        let quiet = probe(app)
        XCTAssertEqual(quiet["undo"], before["undo"], "none of it is in undo"); XCTAssertEqual(quiet["snap"], before["snap"], "…nor in the document"); XCTAssertEqual(quiet["doc"], before["doc"])

        // the grid over the lanes is the real one: a touch sets a level, in one undo step, and only its own half is there
        boxTab(app, "Velocity"); tap(app, walk("Riff")); all = look(app)
        let grid = try XCTUnwrap(all.first { $0.id == "over-vel" }).frame, column = try XCTUnwrap(all.first { $0.label == "Velocity column 3" })
        XCTAssertFalse(all.contains { $0.label == "Gate column 3" }, "VELOCITY has the VEL grid alone"); XCTAssertTrue(grid.contains(column.frame)); XCTAssertGreaterThan(column.frame.height, ((edits.map(\.maxY).max() ?? 0) - (edits.map(\.minY).min() ?? 0)) * 0.8, "in the whole of the lanes' height")
        XCTAssertEqual(column.value, "level 4", "a fresh session")
        point(app, column.frame.midX, column.frame.minY + column.frame.height * 0.63).tap(); Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(node(app, "column 3") { $0.label == "Velocity column 3" }.value, "level 2", "the third row down is level 2"); XCTAssertEqual(steps(app), (Int(before["undo"] ?? "") ?? -9) + 1, "one undo step")
        XCTAssertEqual(over(), ["over-vel"], "and the grid stays")
    }

    /// GRIDS OVER THE LANES in Mini Drums ("Same in mini drums, please", Paul 2026-12-30): KIT's grid button at the end of the SWAP | LAYER row, and on VELOCITY and GATE walk and grid. The same rules on its own page: the grid
    /// stays over a change of lane and goes with a change of tab; the lit lane's own button goes back to the grids (as built) and takes it away. In a TALL strip PLAY DRUM stays over the edit button.
    func testTheGridOverTheLanesInMiniDrums() throws {
        if !drums { throw XCTSkip("Mini Drums'") }
        let app = open(), before = probe(app)
        func over() -> [String] { look(app).filter { $0.id.hasPrefix("over-") && !$0.id.hasSuffix("-button") }.map(\.id) }
        func button() -> Node { node(app, "KIT's grid button") { $0.id == "over-stack-button" } }
        func walk(_ part: String, gate: Bool = false) -> Node { node(app, "\(part)'s walk") { $0.label == "\(part) \(gate ? "gate walk" : "walk")" && $0.button } }
        func lane(_ n: Int, _ tab: String, _ what: String, line: UInt = #line) { XCTAssertEqual(box(app), Box(state: "Lane \(n)", edit: [n], tab: tab), what, line: line) }
        func strips(_ all: [Node]) -> (drum: Int, rest: Int) { ((1...4).filter { n in all.contains { $0.label == "Play drum, lane \(n)" } }.count, all.filter { n in (1...4).contains { n.label == "Play kit, lane \($0)" || n.label == "Lane \($0) step strip" } }.count) }
        tap(app, "Edit lane 2"); lane(2, "Kit", "a lane opens on KIT"); XCTAssertEqual(over(), [], "nothing over the lanes until it is asked for")
        XCTAssertEqual(button().value, "collapsed"); XCTAssertEqual(button().label, "Kit grid"); XCTAssertTrue(button().button)
        var all = look(app)
        let whole = strips(all), swap = try XCTUnwrap(all.first { $0.label == "Swap" && $0.button }).frame, layer = try XCTUnwrap(all.first { $0.label == "Layer" && $0.button }).frame, key = button().frame
        XCTAssertEqual(whole.drum, 4); XCTAssertEqual(whole.rest, 8)
        XCTAssertGreaterThanOrEqual(key.minX, layer.maxX + 3, "the button is after SWAP | LAYER, in its row"); XCTAssertTrue(key.minY <= swap.midY && key.maxY >= swap.midY); XCTAssertGreaterThanOrEqual(key.width, 44); XCTAssertGreaterThanOrEqual(swap.width, 100)

        // KIT: the grid button shows the KIT grid, right of the edit buttons, over the strips
        tap(app, button()); XCTAssertEqual(over(), ["over-stack"]); XCTAssertEqual(button().value, "expanded"); lane(2, "Kit", "the box is as it was")
        all = look(app)
        let block = try XCTUnwrap(all.first { $0.id == "over-stack" }), edits = (1...4).compactMap { n in all.first { $0.label == "Edit lane \(n)" }?.frame }
        let under = try XCTUnwrap(all.last { $0.label == "Lane 2" && $0.frame.height > 200 }).frame      // the box
        XCTAssertEqual(block.label, "Kit grid"); XCTAssertEqual(edits.count, 4, "the 1234 buttons are there")
        // (2.5: the grid's own panel is laid out larger than the block and cut to it, as in the box, and what the page says of the block is that panel's frame)
        for e in edits { XCTAssertLessThanOrEqual(e.maxX, block.frame.minX + 2.5, "an edit button is clear of the grid") }
        if !Self.side { XCTAssertLessThan(block.frame.minY, under.minY, "the grid is over the lanes, above the box"); XCTAssertLessThanOrEqual(block.frame.maxX, under.maxX + 2.5) } else { XCTAssertLessThanOrEqual(block.frame.maxX, under.minX + 2.5, "beside the box") }
        XCTAssertGreaterThan(block.frame.width, under.width * 0.8, "everything of the lanes but their leading column")
        let covered = strips(all)
        XCTAssertEqual(covered.rest, 0, "PLAY KIT and the steps are not there under it"); XCTAssertTrue(covered.drum == 4 || covered.drum == 0, "PLAY DRUM stays in a TALL strip, where it stands over the edit button (\(covered.drum))")
        if !Self.side { XCTAssertEqual(covered.drum, 4, "an iPhone 17 upright has TALL strips") }
        // "When switching between lanes with the 1234 buttons, the new grid overlays should remain in place."
        for n in [4, 1, 3] { tap(app, "Edit lane \(n)"); XCTAssertEqual(over(), ["over-stack"], "lane \(n)"); lane(n, "Kit", "another lane, the same tab, the same grid") }
        tap(app, button()); XCTAssertEqual(over(), [], "a second tap takes it away"); XCTAssertEqual(strips(look(app)).rest, 8, "and the strips are back")
        // "When switching lane level tabs the new overlays should close."
        tap(app, button()); XCTAssertEqual(over(), ["over-stack"]); boxTab(app, "Euclid"); XCTAssertEqual(over(), []); lane(3, "Euclid", "EUCLID"); boxTab(app, "Kit"); XCTAssertEqual(over(), [], "and it is not there on the way back")
        // the lit lane's own button goes back to the grids (as built): the grid over the lanes goes with the lane
        tap(app, button()); XCTAssertEqual(over(), ["over-stack"]); tap(app, "Edit lane 3"); XCTAssertEqual(over(), []); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Kit")); XCTAssertEqual(strips(look(app)).rest, 8)
        tap(app, "Edit lane 1"); XCTAssertEqual(over(), [], "a lane comes back without it"); lane(1, "Kit", "lane 1")

        // VELOCITY and GATE: "walk and grid"
        for (tab, gate, id) in [("Velocity", false, "over-vel"), ("Gate", true, "over-gate")] {
            boxTab(app, tab); XCTAssertEqual(over(), [], tab); XCTAssertEqual(walk("Drum", gate: gate).value, "collapsed")
            tap(app, walk("Drum", gate: gate)); XCTAssertEqual(over(), [id], "\(tab): the tap that opens a walk shows its grid"); XCTAssertEqual(walk("Drum", gate: gate).value, "expanded")
            tap(app, walk("Kit", gate: gate)); XCTAssertEqual(over(), [id], "\(tab): the other walk, the same grid"); XCTAssertEqual(walk("Kit", gate: gate).value, "expanded"); XCTAssertEqual(walk("Drum", gate: gate).value, "collapsed")
            tap(app, "Edit lane 4"); XCTAssertEqual(over(), [id], "\(tab): another lane"); XCTAssertEqual(walk("Kit", gate: gate).value, "collapsed", "its own walks are closed, as on every change of lane")
            tap(app, walk("Kit", gate: gate)); XCTAssertEqual(over(), [id]); tap(app, walk("Kit", gate: gate)); XCTAssertEqual(over(), [], "\(tab): the tap that closes the walk takes the grid away"); tap(app, "Edit lane 1")
        }
        let quiet = probe(app)
        XCTAssertEqual(quiet["undo"], before["undo"], "none of it is in undo"); XCTAssertEqual(quiet["snap"], before["snap"], "…nor in the document"); XCTAssertEqual(quiet["doc"], before["doc"])

        // the grid over the lanes is the real one: a touch sets a level, in one undo step, and only its own half is there
        boxTab(app, "Velocity"); tap(app, walk("Drum")); all = look(app)
        let grid = try XCTUnwrap(all.first { $0.id == "over-vel" }).frame, column = try XCTUnwrap(all.first { $0.label == "Velocity column 3" })
        XCTAssertFalse(all.contains { $0.label == "Gate column 3" }, "VELOCITY has the VEL grid alone"); XCTAssertTrue(grid.contains(column.frame)); XCTAssertGreaterThan(column.frame.height, ((edits.map(\.maxY).max() ?? 0) - (edits.map(\.minY).min() ?? 0)) * 0.7, "in the whole of the lanes' height")
        let was = column.value, y = column.frame.minY + column.frame.height * (was == "level 2" ? 0.13 : 0.63), want = was == "level 2" ? "level 4" : "level 2"
        point(app, column.frame.midX, y).tap(); Thread.sleep(forTimeInterval: 0.5)
        XCTAssertEqual(node(app, "column 3") { $0.label == "Velocity column 3" }.value, want, "a touch in the grid sets the level (it was \(was))"); XCTAssertEqual(steps(app), (Int(before["undo"] ?? "") ?? -9) + 1, "one undo step")
        XCTAssertEqual(over(), ["over-vel"], "and the grid stays")
    }

    /// Test 10: edit on, edit off, lane to lane, the kept tab, and the key panel closing back to what was there; none of it in the document or in undo.
    func testTheBox() throws {
        if !drums { throw XCTSkip("Mini Melodic's box has the grids in a bar of their own: testOneThingIsLit") }
        let app = open(), before = probe(app), first = Self.grids[0]
        XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: first), "§6.5: the first launch")
        for g in Self.grids.dropFirst() { boxTab(app, g); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: g)) }
        tap(app, "Edit lane 2"); XCTAssertEqual(box(app), Box(state: "Lane 2", edit: [2], tab: Self.openingTab), "§6.5: the first lane tab")
        for t in Self.lanes where t != Self.openingTab { boxTab(app, t); XCTAssertEqual(box(app), Box(state: "Lane 2", edit: [2], tab: t)) }
        boxTab(app, "Gate")
        for n in [4, 1, 3] { tap(app, "Edit lane \(n)"); XCTAssertEqual(box(app), Box(state: "Lane \(n)", edit: [n], tab: "Gate"), "§6.4: another lane, the same tab") }
        tap(app, "Edit lane 3"); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Out"), "§6.4: the button that is on goes back to the grid that was showing")
        tap(app, "Edit lane 1"); XCTAssertEqual(box(app), Box(state: "Lane 1", edit: [1], tab: "Gate"), "…and the lane tab is still Gate")
        if !drums {     // §7.7, §7.9
            let key = Box(state: "Key", edit: [], tab: "none")
            keyButton(app); XCTAssertEqual(box(app), key); keyButton(app); XCTAssertEqual(box(app), Box(state: "Lane 1", edit: [1], tab: "Gate"), "a second tap brings back the lane")
            keyButton(app); boxTab(app, "Fill"); XCTAssertEqual(box(app), Box(state: "Lane 1", edit: [1], tab: "Fill"), "a tab closes it")
            keyButton(app); tap(app, "Edit lane 4"); XCTAssertEqual(box(app), Box(state: "Lane 4", edit: [4], tab: "Fill"), "an edit button closes it")
            tap(app, "Edit lane 4"); keyButton(app); XCTAssertEqual(box(app), key); keyButton(app); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Out"), "…and the grid")
        }
        let after = probe(app)
        XCTAssertEqual(after["undo"], before["undo"], "§6.5: nothing in undo"); XCTAssertEqual(after["snap"], before["snap"], "…nor in the document"); XCTAssertEqual(after["doc"], before["doc"])
    }
    private func keyButton(_ app: XCUIApplication) { tap(app, node(app, "the key button") { $0.label == "Key and chords" && $0.button }) }      // MINI MELODIC 2 §10.4

    /// Test 8, 3.9: the device is turned and turned back. The box, its tab, the lane being edited, an open pop-up and undo all stay.
    func testATurnKeepsEverything() {
        let app = open(), there: UIDeviceOrientation = Self.side ? .portrait : .landscapeLeft, back: UIDeviceOrientation = Self.side ? .landscapeLeft : .portrait
        func turn(_ to: UIDeviceOrientation, sees: String = "Edit lane 1") {      // an open pop-up is all that VoiceOver, and so a look, finds
            XCUIDevice.shared.orientation = to; Thread.sleep(forTimeInterval: 1.5)
            let page = app.frame, one = named(app, sees).frame
            XCTAssertEqual(page.width > page.height, to == .landscapeLeft); XCTAssertTrue(page.contains(one), "\(sees) is on the page")
        }
        func holds(_ what: String, sees: String = "Edit lane 1") { let shown = box(app), was = probe(app); for o in [there, back] { turn(o, sees: sees); XCTAssertEqual(box(app), shown, what); let now = probe(app); XCTAssertEqual([now["undo"], now["doc"]], [was["undo"], was["doc"]], what) } }
        boxTab(app, "Out"); holds("a grid")
        tap(app, "Edit lane 3"); boxTab(app, "Fill"); holds("a lane's tab")
        if drums { fillPool(app); turn(there, sees: "Fill pool, lane 3"); turn(back, sees: "Fill pool, lane 3") } else { keyButton(app); holds("the key and the chords", sees: "Key and chords") }
    }
    private func fillPool(_ app: XCUIApplication) { tap(app, node(app, "FILL's POOL button") { $0.label.hasPrefix("Fill pool") && $0.button }) }

    /// 6.8: Mini Drums' fill pool opens inside the view, with every control a finger's width apart; on every lane.
    func testTheFillPool() throws {
        if !drums { throw XCTSkip("Mini Drums'") }
        let app = open()
        for n in 1...4 {
            tap(app, "Edit lane \(n)"); let strip = named(app, "Lane \(n) step strip").frame; boxTab(app, "Fill"); let area = node(app, "the box") { $0.label == "Lane \(n)" && $0.frame.height > 200 }.frame, undo = steps(app)
            fillPool(app)
            let pop = named(app, "Fill pool, lane \(n)").frame, inside = look(app).filter { $0.inside.contains("Fill pool, lane \(n)") && $0.button && $0.frame.width > 0 }
            XCTAssertTrue(area.insetBy(dx: -1, dy: -1).contains(pop), "lane \(n): \(pop) in \(area)"); XCTAssertGreaterThan(pop.width, 300); XCTAssertGreaterThan(pop.height, 220); XCTAssertGreaterThan(inside.count, 5)
            for (i, a) in inside.enumerated() { XCTAssertTrue(pop.insetBy(dx: -1, dy: -1).contains(a.frame), a.label); for b in inside[(i + 1)...] { let o = a.frame.intersection(b.frame); XCTAssertFalse(o.width > 1 && o.height > 1, "\(a.label) over \(b.label)") } }
            point(app, strip.midX, strip.midY).tap(); Thread.sleep(forTimeInterval: 0.45)
            XCTAssertFalse(look(app).contains { $0.label.hasPrefix("Fill pool, lane") }, "a tap outside closes it"); XCTAssertEqual(steps(app), undo, "…and does nothing else")
        }
    }

    /// Test 9: the masters stand over the strips' PLAY buttons.
    func testTheMastersLineUp() {
        let app = open(), a = drums ? "drum" : "riff", b = drums ? "kit" : "stack"
        let riff = named(app, "Play \(a), all lanes").frame, stack = named(app, "Play \(b), all lanes").frame, one = named(app, "Play \(a), lane 1").frame, two = named(app, "Play \(b), lane 1").frame, edit = named(app, "Edit lane 1").frame
        XCTAssertEqual(riff.maxX, one.maxX, accuracy: 1); XCTAssertEqual(stack.minX, two.minX, accuracy: 1); XCTAssertGreaterThanOrEqual(stack.maxX, two.maxX - 1)
        if Self.side || !drums { let gear = node(app, "settings") { $0.label == "Settings" && $0.frame.height < 60 }.frame; XCTAssertEqual(gear.maxX, edit.maxX, accuracy: 2.5, "settings stands over the edit buttons, out to the panel's edge"); XCTAssertEqual(riff.minX, one.minX, accuracy: 1) }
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
                for part in (drums ? ["Play drum", "Play kit"] : ["Play riff", "Play stack"]) {
                    let b = named(app, "\(part), lane \(lane)"), undo = steps(app)
                    tap(app, b); XCTAssertNotEqual(named(app, "\(part), lane \(lane)").value, b.value, "\(part), lane \(lane)"); XCTAssertEqual(steps(app), undo + 1); XCTAssertEqual(box(app), shown)
                    tap(app, "Undo"); XCTAssertEqual(named(app, "\(part), lane \(lane)").value, b.value)
                }
            }
        }
    }

    /// §6.3: the ribbons, the STACK cells and the % sliders work in the box as on Fourfold's panel. Each press says what it holds in the engine (`held` = column << 16 | riff rank << 8 | stack rank) and lets go when the page is hidden under it.
    func testTheGridsUnderAFinger() throws {
        try melodicOnly(); let app = open(["--autoplay"]); boxTab(app, "Riff")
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
        let r8 = named(app, "Rank 8").frame, r1 = named(app, "Rank 1").frame, out = r8.width + 4, cell = (node(app, "the box") { $0.label == "Riff grid" && $0.frame.height > 200 }.frame.width - 12 - out) / 8   // the grid has the whole inside of the box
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
            XCTAssertTrue(row ? s.frame.width > 230 && s.frame.height < 40 : s.frame.height > 180 && s.frame.width < 90, "\(slider): \(s.frame)")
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

    /// Test 13: OUT and a lane's own outputs (the RIFF and STACK tabs'; in Mini Drums, POOL's) write one field, each with one undo step, and agree.
    func testOutAndTheLanesOutputs() {
        let app = open()
        func discs(_ lane: Int, _ second: Bool) -> [Node] {
            if box(app).state != "Lane \(lane)" { tap(app, "Edit lane \(lane)") }
            let t = drums ? "Pool" : "Euclid"; if box(app).tab != t { boxTab(app, t) }      // MINI MELODIC 2 §7.7: both parts' outputs are on EUCLID
            let all = look(app).filter { $0.inside.contains("Lane \(lane)") && $0.button }
            if drums { let o = all.filter { $0.label.hasPrefix("Output ") }; return o.count == 8 ? Array(second ? o[4...] : o[..<4]) : [] }      // POOL: the drum's four, then the kit's
            return all.filter { $0.label.hasPrefix(second ? "Notes output " : "Riff output ") }.sorted { $0.frame.minX < $1.frame.minX }
        }
        func grid() { let b = box(app); if let n = b.edit.first { tap(app, "Edit lane \(n)") }; if box(app).tab != "Out" { boxTab(app, "Out") } }
        func on(_ v: String) -> Bool { v.hasPrefix("on") }
        for (lane, second, o) in [(1, false, 1), (2, true, 3), (4, false, 0)] {
            let id = "out.part.\((lane - 1) * 2 + (second ? 1 : 0) + 1).\(o + 1)"
            let d = discs(lane, second); XCTAssertEqual(d.count, 4, "lane \(lane): \(look(app).filter { $0.button }.map(\.label))"); guard d.count == 4 else { return }
            grid(); let b = node(app, id) { $0.id == id }, undo = steps(app)
            XCTAssertEqual(on(b.value), on(d[o].value), "both agree before: \(b.value), \(d[o].value)"); XCTAssertGreaterThanOrEqual(b.frame.width, 32); XCTAssertGreaterThanOrEqual(b.frame.height, 44)
            tap(app, b); let now = node(app, id) { $0.id == id }.value
            XCTAssertNotEqual(on(now), on(b.value)); XCTAssertEqual(steps(app), undo + 1, "one undo step")
            XCTAssertEqual(on(discs(lane, second)[o].value), on(now), "the lane's tab follows OUT")
            tap(app, discs(lane, second)[o]); grid()
            XCTAssertEqual(on(node(app, id) { $0.id == id }.value), on(b.value), "OUT follows the lane's tab"); XCTAssertEqual(steps(app), undo + 2)
        }
    }

    /// MINI MELODIC 2 test 11: the key and the chords, under a finger. Each tap writes what it wrote on the built key panel and CHORDS, one undo step each; opening, closing and the pop-over are none. A touch where the lanes were never
    /// reaches a strip, and the header and the grid bar still work.
    func testChordsAndTheKey() throws {
        try melodicOnly(); let app = open(); var n = steps(app)
        func did(_ what: String, steps by: Int = 1, line: UInt = #line) { n += by; XCTAssertEqual(steps(app), n, what, line: line) }
        func column(_ c: Int) -> [Node] { look(app).filter { $0.label.hasPrefix("Column \(c), ") }.sorted { $0.frame.minY < $1.frame.minY } }
        func key() -> Node { node(app, "the key button") { $0.label == "Key and chords" && $0.button } }
        tap(app, "Edit lane 1")      // the box is measured with a lane in it: a grid's panel reaches a few points past it, clipped
        let strips = (1...4).map { named(app, "Lane \($0) step strip").frame }, lanes = named(app, "Lanes").frame, boxWas = node(app, "the box") { $0.label == "Lane 1" && $0.frame.height > 200 }.frame, rhythm = probe(app)["lanes"]
        gridButton(app, "Riff"); XCTAssertTrue(column(1).isEmpty, "the chords aren't on the page until the key button opens them")
        keyButton(app); did("opening them", steps: 0)
        let keyBlock = node(app, "the key block") { $0.label == "Key" && !$0.button && $0.frame.height > 150 }.frame, chords = node(app, "the chord grid's block") { $0.label == "Chords" && !$0.button }.frame
        for (got, want) in [(keyBlock, lanes), (chords, boxWas)] { for (x, y) in [(got.minX, want.minX), (got.minY, want.minY), (got.maxX, want.maxX), (got.maxY, want.maxY)] { XCTAssertEqual(x, y, accuracy: 2, "6.1: the key block has the lanes' place and the chord grid the box's") } }
        XCTAssertEqual(column(1).count, 8, "seven chords and REST"); XCTAssertTrue(column(9).isEmpty)
        XCTAssertEqual(column(1).last!.frame.maxY, chords.maxY - 6, accuracy: 1.5, "6.7: nothing under the chord grid")
        let off = column(2).first { $0.value == "not selected" }!; tap(app, off); did("a chord"); XCTAssertNotEqual(named(app, off.label).value, "not selected"); XCTAssertEqual(column(2).filter { $0.value != "not selected" }.count, 1)
        let a = named(app, "Column 4, REST").frame, b = named(app, "Column 7, REST").frame
        point(app, a.midX, a.midY).press(forDuration: 0.05, thenDragTo: point(app, b.midX, b.midY)); did("a drag along REST"); XCTAssertEqual((4...7).map { named(app, "Column \($0), REST").value }, Array(repeating: "selected", count: 4))
        let seven = column(7).map(\.value); for _ in 0..<3 { tap(app, "Fewer steps") }; did("8 to 5", steps: 3); XCTAssertTrue(column(6).isEmpty)
        for _ in 0..<3 { tap(app, "More steps") }; did("and back to 8", steps: 3); XCTAssertEqual(column(7).map(\.value), seven, "fewer steps clear nothing")
        // TIME is in the key block; its pop-over opens over the chord grid, inside the box (6.8)
        XCTAssertTrue(keyBlock.insetBy(dx: -1, dy: -1).contains(named(app, "Timing").frame) && keyBlock.insetBy(dx: -1, dy: -1).contains(named(app, "More steps").frame), "6.6: TIME and STEPS are in the key block")
        tap(app, "Timing"); let pop = named(app, "Advance and restart").frame; XCTAssertTrue(chords.insetBy(dx: -1, dy: -1).contains(pop), "\(pop) in \(chords)")
        tap(app, "Advance by loop"); did("advance by loop"); tap(app, "Timing"); XCTAssertFalse(look(app).contains { $0.label == "Advance and restart" }); did("the pop-over", steps: 0)
        // the key
        let was = key().value
        tap(app, node(app, "the root G") { ($0.label.hasPrefix("G,") || $0.label == "G") && $0.inside.contains("Key") }); did("root G"); tap(app, "DORIAN"); did("DORIAN"); XCTAssertTrue(named(app, "DORIAN").selected)
        XCTAssertEqual(box(app).state, "Key and chords", "6.4: both blocks stay open after a tap"); XCTAssertNotEqual(key().value, was)
        XCTAssertFalse(look(app).contains { ["CHROMATIC", "PENTATONIC", "BLUES", "MAJ PENT", "MIN PENT"].contains($0.label) }, "seven-note scales only")
        // 6.2: where the strips were there is the key block now: a touch there never reaches a strip (it may press a key, which is a step of its own)
        for f in strips { let before = steps(app); point(app, f.midX, f.midY).tap(); Thread.sleep(forTimeInterval: 0.4); n = steps(app); XCTAssertLessThanOrEqual(n - before, 1) }
        XCTAssertEqual(probe(app)["lanes"], rhythm, "no lane's rhythm moved"); XCTAssertFalse(look(app).contains { $0.label.hasSuffix("step strip") || $0.label.hasPrefix("Edit lane") })
        // …and the header and the grid bar still work
        tap(app, "Undo"); did("undo, in the header", steps: -1); tap(app, "Redo"); did("redo", steps: 1)
        gridButton(app, "Out"); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Out")); did("closing them", steps: 0)
        for _ in 0..<n { tap(app, "Undo") }; XCTAssertEqual(steps(app), 0)
    }

    /// MINI MELODIC 2 test 12: EUCLID's octaves write the fields the RIFF and STACK tabs wrote, one undo step each. (Its outputs, with OUT: `testOutAndTheLanesOutputs`.)
    func testEuclidsOctaves() throws {
        try melodicOnly(); let app = open(); tap(app, "Edit lane 2")
        for (part, spoken) in [("Riff", "Riff octave"), ("Stack", "Notes octave")] {
            func boxes() -> Node { node(app, "\(part)'s OCT") { $0.label.hasPrefix(spoken + " ") } }
            let was = boxes(), undo = steps(app), doc = probe(app)["doc"]
            XCTAssertFalse(was.label.hasSuffix(" +2"), was.label); XCTAssertGreaterThanOrEqual(was.frame.height, 43, "its touch is a finger tall")      // (a new session's lanes are not all at 0)
            point(app, was.frame.minX + was.frame.width * 0.9, was.frame.midY).tap(); Thread.sleep(forTimeInterval: 0.4)
            XCTAssertTrue(boxes().label.hasSuffix(" +2"), "\(boxes().label), tapped at nine tenths of \(was.frame)"); XCTAssertEqual(steps(app), undo + 1, "\(part): one undo step"); XCTAssertNotEqual(probe(app)["doc"], doc)
            tap(app, "Undo"); XCTAssertEqual(boxes().label, was.label); XCTAssertEqual(probe(app)["doc"], doc)
        }
        // 8.1: the RIFF and STACK tabs have neither any more
        for t in ["Riff", "Stack"] { boxTab(app, t); XCTAssertFalse(look(app).contains { $0.label.contains(" output ") || $0.label.contains(" octave ") }, "the \(t) tab") }
    }

    /// MINI MELODIC 2 tests 4 and 5, in the running app. A preset whose lanes follow and flip loads as plain lanes, in the one undo step a load is; LET RING plays on, and the first change on that lane's GATE tab turns it off in the
    /// same undo step.
    func testWhatLoadingFolds() throws {
        try melodicOnly(); let app = open()
        func uses() -> String { probe(app)["uses"] ?? "?" }
        func load(_ name: String) { tap(app, node(app, "LOAD's button") { $0.label == "Presets" && $0.frame.height < 60 }); tap(app, row(app, name)) }
        XCTAssertEqual(uses(), "-,-,-,-")
        // LET RING (EUCLID RATES: lane 1's stack rings)
        load("EUCLID RATES"); XCTAssertEqual(uses(), "r,-,-,-", "LET RING is as saved"); tap(app, "Edit lane 1"); boxTab(app, "Gate")
        let before = probe(app), slider = node(app, "the stack's LONG gate") { $0.label == "Stack long" && $0.frame.height > 60 }
        point(app, slider.frame.midX, slider.frame.minY + slider.frame.height * 0.3).press(forDuration: 0.05, thenDragTo: point(app, slider.frame.midX, slider.frame.minY + slider.frame.height * 0.7)); Thread.sleep(forTimeInterval: 0.5)
        let after = probe(app); XCTAssertEqual(after["uses"], "-,-,-,-", "one change on that lane's GATE tab turns it off"); XCTAssertEqual(Int(after["undo"] ?? ""), (Int(before["undo"] ?? "") ?? -9) + 1, "in one undo step")
        tap(app, "Undo"); let back = probe(app); XCTAssertEqual(back["uses"], "r,-,-,-", "one undo brings both back"); XCTAssertEqual(back["doc"], before["doc"])
        // FROM and FLIP HITS (EUCLID INTERLOCK: lane 2 is lane 1 flipped, lane 4 lane 3 flipped)
        let undo = steps(app)
        load("EUCLID INTERLOCK"); XCTAssertEqual(uses(), "-,-,-,-", "no lane follows or flips"); XCTAssertEqual(steps(app), undo + 1, "the load's own undo step and no other")
        let hits = (probe(app)["lanes"] ?? "").split(separator: ",").map(String.init)
        XCTAssertEqual(hits.map { String($0.prefix { $0 != "r" }) }, ["8/5", "8/3", "8/3", "8/5"], "lane 2 is lane 1's five of eight flipped, lane 4 lane 3's three of eight flipped: their own hits now")
        tap(app, "Edit lane 2"); boxTab(app, "Euclid"); tap(app, "More hits, now 3"); let now = (probe(app)["lanes"] ?? "").split(separator: ",").map(String.init)
        XCTAssertTrue(now[1].hasPrefix("8/4"), "+ adds a hit: \(now[1])"); XCTAssertEqual([now[0], now[2], now[3]], [hits[0], hits[2], hits[3]], "…and no other lane changes")
    }

    /// Test 5: nothing of §2.4 is anywhere on the page, in any state of the box, stopped or playing.
    func testNothingLeftOutCanBeReached() {
        var long = Set<String>(), found = Set<String>()
        let out: Set<String> = Set(["mix", "ratch", "ratchet", "ratchets", "cc", "scene", "scenes", "reel", "melodic", "random", "lock", "latch", "hold", "seq", "sequence", "copy", "compare", "help", "alt", "pick", "input", "inputs"] + (drums ? ["stack", "riff", "chord", "chords", "harmony", "key"] : ["drum", "drums", "kit", "pool", "tilt", "ring"]))      // MINI MELODIC 2 test 13: TILT and LET RING (FROM and FLIP HITS below: RIFF's FLIP NOTES and FILL's FLIP are other things, and stay)
        // Words of a tab's own that a hidden thing shares: STACK's lowest note can HOLD, KIT can PICK, a drum FILL's order can be ALT(ernate).
        let own = ["Stack": "hold", "Kit": "pick", "Fill": "alt"]
        for extra in [[], ["--autoplay"]] {
            let app = open(extra)
            func check(_ at: String) {
                let tab = at.split(separator: " ").last.map(String.init) ?? ""
                for n in look(app) where !n.label.isEmpty {
                    if n.label.split(separator: " ").count > 7, long.insert(n.label).inserted { print("MINI LONG \(at): \(n.label)") }
                    let l = n.label.lowercased().replacingOccurrences(of: drums ? "mini drums" : "mini melodic", with: ""), words = Set(l.split { !$0.isLetter }.map(String.init))      // the product's own name aside
                    if !words.isDisjoint(with: out), l != own[tab] { found.insert("\(at): “\(n.label)”") }
                    if !drums, n.label.lowercased().hasPrefix("flip hits") || (tab == "Euclid" && words.contains("flip")) { found.insert("\(at): FLIP HITS, “\(n.label)”") }
                    if !drums, n.label == "FROM" || n.label.hasPrefix("Lane ") && n.label.hasSuffix("follows you") || tab == "Euclid" && words.contains("from") { found.insert("\(at): FROM, “\(n.label)”") }
                    if !drums, ["Riff", "Stack"].contains(tab), at.hasPrefix("lane"), n.label.contains(" output ") || n.label.contains(" octave ") { found.insert("\(at): the row EUCLID has now, “\(n.label)”") }
                    if !drums, n.label == "Chords", n.button { found.insert("\(at): CHORDS as a grid tab") }
                }
            }
            for g in Self.grids { boxTab(app, g); check("GRIDS \(g)") }
            for n in 1...4 { tap(app, "Edit lane \(n)"); for t in Self.lanes { boxTab(app, t); check("lane \(n) \(t)") } }
            if !drums {
                keyButton(app); check("THE KEY AND CHORDS"); tap(app, "Timing"); check("CHORDS' timing"); tap(app, "Timing"); keyButton(app)
                let riff = node(app, "the grid bar's Riff") { $0.id == "grid-Riff" }; point(app, riff.frame.midX, riff.frame.midY).press(forDuration: 0.9); Thread.sleep(forTimeInterval: 0.5); check("RIFF's menu")      // the one long press there is
                point(app, 12, app.frame.height * 0.45).tap(); Thread.sleep(forTimeInterval: 0.4); gridButton(app, "Out")
            }
            if drums { tap(app, "Edit lane 4") }      // back to a grid: a page's VoiceOver covers what is under it, a test's look does not
            tap(app, node(app, "settings' button") { $0.label == "Settings" && $0.frame.height < 60 }); for t in ["PORTS", "CLOCK"] { tap(app, t); check("settings \(t)") }
            app.terminate()
        }
        XCTAssertEqual(found.sorted(), [])
    }

    /// The extension's main thread has 1 MB of stack: the phone's page stays under Fourfold's own budget (`FourfoldStackBudgetTests`; Debug build) through every state of the box, playing.
    func testTheStackBudget() {
        let app = open(["--stack-probe", "--autoplay"])
        func deepest() -> Int { Thread.sleep(forTimeInterval: 0.6); return Int(node(app, "the stack probe") { $0.label == "Stack probe" }.value.filter { $0.isNumber }) ?? -1 }   // "deepest=372 KB"
        for g in Self.grids { boxTab(app, g) }; print("MINI STACK grids: \(deepest()) KB")
        for n in 1...4 { tap(app, "Edit lane \(n)"); for t in Self.lanes { boxTab(app, t) } }
        print("MINI STACK with every lane tab: \(deepest()) KB")
        if !drums { keyButton(app); tap(app, "Timing"); tap(app, "Timing"); keyButton(app) }
        tap(app, node(app, "settings' button") { $0.label == "Settings" && $0.frame.height < 60 }); for t in ["PORTS", "CLOCK"] { tap(app, t) }
        tap(app, node(app, "LOAD's button") { $0.label == "Presets" && $0.frame.height < 60 })
        let kb = deepest(); print("MINI STACK with every page: \(kb) KB (budget 600)")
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
        for m in (drums ? ["Play drum, all lanes", "Play kit, all lanes"] : ["Play riff, all lanes", "Play stack, all lanes"]) {
            let b = named(app, m), undo = steps(app); tap(app, b); XCTAssertNotEqual(named(app, m).value, b.value, m); XCTAssertEqual(steps(app), undo + 1); tap(app, "Undo"); XCTAssertEqual(named(app, m).value, b.value)
        }
    }

    /// The same drag, and another app takes the finger away in the middle of it: the tempo stays what the finger had made it, and the next drag goes on from there (Paul 2026-12-26; the page's own drags: Fourfold's `FourfoldTakenDragUITests`).
    func testATempoDragThatIsTakenAwayKeepsItsValue() {
        let other = XCUIApplication(bundleIdentifier: "com.apple.Preferences"); var app = open()
        func bpm() -> Int { Thread.sleep(forTimeInterval: 0.5); return Int(node(app, "the tempo") { $0.label.hasPrefix("Tempo, ") }.label.split(separator: " ").dropFirst().first ?? "") ?? -1 }
        // Slowly: the tempo counts from the drag's first movement, and in a fast one that is 12 or 24 of its points, so two of them ended 4 or 5 BPM apart (2026-12-27).
        func drag(_ dx: CGFloat, hold: Double = 0.1) {
            let f = node(app, "the tempo") { $0.label.hasPrefix("Tempo, ") }.frame, from = point(app, f.midX, f.midY)
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: 120, thenHoldForDuration: hold)
        }
        drag(-60); let lifted = bpm(); XCTAssertLessThan(lifted, 110); drag(-30); let twice = bpm(); XCTAssertLessThan(twice, lifted)
        app.terminate(); app = open(); XCTAssertEqual(bpm(), 120); other.terminate(); Thread.sleep(forTimeInterval: 0.5)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.leaveSoon" as CFString), nil, nil, true)
        drag(-60, hold: 5); XCTAssertTrue(other.wait(for: .runningForeground, timeout: 10), "the app was left"); app.activate(); Thread.sleep(forTimeInterval: 1.5)
        let left = bpm(); XCTAssertEqual(Double(left), Double(lifted), accuracy: 1, "the finger was taken away"); drag(-30); XCTAssertEqual(Double(left - bpm()), Double(lifted - twice), accuracy: 2, "the next drag goes on from there")
    }

    /// §8.1–§8.3: the order VoiceOver goes through the page, the lanes' group and the words of the edit button and the count, the box's name, and its tabs as a tab bar. The app writes its own order (`FourfoldUndoProbeHost.writeReadingOrder`):
    /// a UI test's tree is not in it.
    func testVoiceOver() throws {
        let app = open(), file = try MiniPresetFolder().url.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("tmp/reading-order.txt")
        struct Said { let words: String, group: Bool, inside: [String], traits: UInt64; func has(_ t: UIAccessibilityTraits) -> Bool { traits & t.rawValue != 0 } }
        func said() -> [Said] {
            try? FileManager.default.removeItem(at: file)
            CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.readingOrder" as CFString), nil, nil, true)
            for _ in 0..<20 where !FileManager.default.fileExists(atPath: file.path) { Thread.sleep(forTimeInterval: 0.2) }
            var inside: [String] = [], out: [Said] = []
            for l in ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n", omittingEmptySubsequences: true).map(String.init) {
                if l == "]" { inside.removeLast(); continue }
                let parts = l.components(separatedBy: "\t"), group = l.hasPrefix("[ "), words = group ? String(parts[0].dropFirst(2)) : parts[0]
                out.append(Said(words: words, group: group, inside: inside, traits: UInt64(parts.last ?? "") ?? 0)); if group { inside.append(words) }
            }
            return out
        }
        func order(_ want: [String], _ line: UInt = #line) {   // "x…" starts with x, "…x" ends with it
            let all = said(); print("MINI READS: " + all.map { ($0.group ? "[" : "") + $0.words }.joined(separator: " · ")); var at = -1
            for w in want {
                func fits(_ s: String) -> Bool { w.hasSuffix("…") ? s.hasPrefix(w.dropLast()) : w.hasPrefix("…") ? s.hasSuffix(w.dropFirst()) : s == w }
                guard let i = all.indices.first(where: { $0 > at && fits(all[$0].words) }) else { return XCTFail("“\(w)” doesn't come after “\(at < 0 ? "the start" : all[at].words)”; what does: \(all.dropFirst(at + 1).prefix(30).map(\.words))", line: line) }
                at = i
            }
        }
        if !drums { return melodicVoiceOver(app, said: { said().map { ($0.words, $0.group, $0.inside, $0.traits) } }, order: order) }
        let tall = named(app, "Lanes").frame.height > 280
        let strips = (1...4).flatMap { n in ["Edit lane \(n)", "Play \(Self.first), lane \(n)", "Lane \(n) step strip"] + (tall ? ["… hits"] : []) + ["Play \(Self.second), lane \(n)"] }
        let page = ["Play", "Return to start", "Tempo, …", "bar …"] + (Self.side ? ["Settings"] : []) + ["Play \(Self.first), all lanes", "Undo", "Redo"] + (drums ? [] : ["Key"]) + ["Presets"] + (Self.side ? [] : ["Settings"]) + ["Play \(Self.second), all lanes", "Lanes"] + strips
        order(page + ["Grids"] + Self.grids + (drums ? [] : ["Column 1, …"]))
        var all = said(), lanes = all.filter { $0.inside.contains("Lanes") }
        XCTAssertEqual(lanes.first?.words, "Edit lane 1", "§8.1"); XCTAssertEqual(lanes.last?.words, "Play \(Self.second), lane 4")
        XCTAssertEqual(lanes.filter { $0.words.hasSuffix(" hits") && $0.words.contains(" of ") }.count, tall ? 4 : 0, "§8.2: “7 of 16 hits”")
        for n in 1...4 { let e = lanes.first { $0.words == "Edit lane \(n)" }; XCTAssertTrue(e?.has(.button) == true && e?.has(.selected) == false, "§8.2: edit lane \(n)") }
        func bar(_ of: [String], in box: String, line: UInt = #line) {   // §8.3
            let tabs = all.filter { $0.inside.contains(box) && !$0.group && !$0.words.hasPrefix("Close ") }.prefix(of.count)
            XCTAssertEqual(tabs.map { Self.word($0.words) }, of, "the tabs come first", line: line); XCTAssertEqual(tabs.filter { $0.has(.selected) }.count, 1, line: line)
            XCTAssertTrue(all.contains { $0.group && $0.has(.tabBar) && $0.inside.last == box }, "a tab bar", line: line)
        }
        bar(Self.grids, in: "Grids")
        tap(app, "Edit lane 2")
        order(page + ["Lane 2"] + Self.lanes); all = said(); lanes = all.filter { $0.inside.contains("Lanes") }; bar(Self.lanes, in: "Lane 2")
        XCTAssertEqual(lanes.filter { $0.words.hasPrefix("Edit lane ") && $0.has(.selected) }.map(\.words), ["Edit lane 2"], "§8.2: the selected trait")
        if drums { return }
        tap(app, node(app, "the key button") { $0.label == "Key" && $0.button }); all = said(); order(page + ["Key"] + Self.lanes + ["C…", "MAJOR"])
    }

    /// MINI MELODIC 2 §10: the order is transport, header, the lanes, the box (its tabs first), the grid bar; with the key and chords open, the key block and the chord grid stand where the lanes and the box were. The grid bar is
    /// a tab bar of four buttons and nothing else; the edit button says its lane's rate; rows C and D of EUCLID are four groups. (What the page announces: `MiniMelodic2LayoutTests.testOnlyOneThingIsLit`, `spoken(showing:)`.)
    private func melodicVoiceOver(_ app: XCUIApplication, said: () -> [(words: String, group: Bool, inside: [String], traits: UInt64)], order: ([String], UInt) -> Void) {
        func has(_ t: UInt64, _ trait: UIAccessibilityTraits) -> Bool { t & trait.rawValue != 0 }
        let head = ["Play", "Return to start", "Tempo, …", "bar …", "Settings", "Play riff, all lanes", "Undo", "Redo", "Key and chords", "Presets", "Play stack, all lanes"]      // 2.5: the header's one order, in every shape
        let tall = named(app, "Lanes").frame.height > 280
        let strips = ["Lanes"] + (1...4).flatMap { n in ["Edit lane \(n)", "Play riff, lane \(n)", "Lane \(n) step strip"] + (tall ? ["… hits"] : []) + ["Play stack, lane \(n)"] }
        let bar = ["Grids"] + Self.grids
        var all = said()
        func gridBar(lit: String?, line: UInt = #line) {      // 10.3
            XCTAssertTrue(all.contains { $0.group && $0.words == "Grids" && has($0.traits, .tabBar) }, "10.3: the grid bar is a tab bar", line: line)
            let inside = all.filter { $0.inside.last == "Grids" }
            XCTAssertEqual(inside.map(\.words), Self.grids, "10.3: the four buttons and nothing else: the pictures aren't read", line: line)
            XCTAssertTrue(inside.allSatisfy { !$0.group && has($0.traits, .button) }, line: line)
            XCTAssertEqual(inside.filter { has($0.traits, .selected) }.map(\.words), lit.map { [$0] } ?? [], "10.3: the selected trait is on the lit one", line: line)
        }
        func editOn() -> [String] { all.filter { $0.words.hasPrefix("Edit lane ") && has($0.traits, .selected) }.map(\.words) }
        func keyButton() -> Node { node(app, "the key button") { $0.label == "Key and chords" && $0.button } }

        // 10.1, a grid showing
        order(head + strips + ["Riff grid"] + bar, #line); gridBar(lit: "Riff"); XCTAssertEqual(editOn(), [])
        XCTAssertEqual(all.filter { $0.inside.contains("Lanes") }.first?.words, "Edit lane 1"); XCTAssertEqual(all.filter { $0.inside.contains("Lanes") }.last?.words, "Play stack, lane 4")
        XCTAssertTrue(keyButton().value.hasSuffix(", collapsed") && keyButton().value.count > 12, "10.4: the key and the chord playing, collapsed: “\(keyButton().value)”")
        gridButton(app, "Out"); all = said(); order(head + strips + ["Out grid"] + bar, #line); gridBar(lit: "Out")

        // 10.1 and 10.2, a lane showing: its tabs first, as a tab bar; the edit button selected, and its value the lane's rate
        tap(app, "Edit lane 2"); all = said(); order(head + strips + ["Lane 2"] + Self.lanes + bar, #line); gridBar(lit: nil); XCTAssertEqual(editOn(), ["Edit lane 2"], "10.2")
        let tabs = all.filter { $0.inside.contains("Lane 2") && !$0.group && !$0.words.hasPrefix("Close ") }.prefix(Self.lanes.count)
        XCTAssertEqual(tabs.map { Self.word($0.words) }, Self.lanes, "10.1: the tabs come first"); XCTAssertEqual(tabs.filter { has($0.traits, .selected) }.map { Self.word($0.words) }, ["Euclid"])
        XCTAssertTrue(all.contains { $0.group && has($0.traits, .tabBar) && $0.inside.last == "Lane 2" }, "a tab bar")
        var edit = named(app, "Edit lane 2"); XCTAssertTrue(edit.selected && edit.button); XCTAssertTrue(edit.value.hasPrefix("1/") && !edit.value.contains("T") && !edit.value.hasSuffix("."), "10.2: the rate as spoken: “\(edit.value)”")
        let was = edit.value, plain = was.components(separatedBy: " ")[0]
        tap(app, node(app, "TRIP") { $0.label == "Triplet" && $0.button }); edit = named(app, "Edit lane 2"); XCTAssertEqual(edit.value, plain + " triplet", "10.2")
        tap(app, "Undo"); XCTAssertEqual(named(app, "Edit lane 2").value, was)

        // 10.5: rows C and D are four groups, and what is in them reads as on Fourfold's RIFF and STACK tabs
        all = said()
        for (group, inside) in [("Riff octave", "Riff octave "), ("Stack octave", "Notes octave "), ("Riff outputs", "Riff output A"), ("Stack outputs", "Notes output A")] {
            XCTAssertTrue(all.contains { $0.group && $0.words == group && $0.inside.contains("Lane 2") }, "10.5: a group “\(group)”")
            XCTAssertTrue(all.contains { $0.inside.contains(group) && $0.words.hasPrefix(inside) }, "10.5: “\(inside)…” in “\(group)”")
        }
        order(["Lane 2", "Riff octave", "Stack octave", "Riff outputs", "Stack outputs", "Grids"], #line)      // row C, then row D
        XCTAssertFalse(all.contains { $0.inside.contains("Lane 2") && ["RIFF", "STACK", "OCT", "OUT", ""].contains($0.words) }, "10.5: the rows' captions aren't read beside their groups, and nothing there is nameless")

        // 10.1 and 10.4, the key and the chords: where the lanes and the box were, and neither of those is read
        tap(app, keyButton()); all = said(); order(head + ["Key", "MAJOR", "Chords", "Column 1, …"] + bar, #line); gridBar(lit: nil)
        XCTAssertFalse(all.contains { $0.words == "Lanes" || $0.words.hasPrefix("Edit lane ") || $0.words == "Lane 2" || $0.words.hasSuffix(" step strip") }, "6.2: the lanes underneath aren't read")
        XCTAssertTrue(keyButton().value.hasSuffix(", expanded"), "10.4: “\(keyButton().value)”")
        tap(app, keyButton()); all = said(); order(head + strips + ["Lane 2"] + Self.lanes + bar, #line); XCTAssertEqual(editOn(), ["Edit lane 2"]); XCTAssertTrue(keyButton().value.hasSuffix(", collapsed"))
    }

    // MARK: §10 LOAD and settings

    /// The page that is open: the biggest thing of that name (the header's button has it too).
    private func page(_ app: XCUIApplication, _ name: String, tallerThan h: CGFloat = 200) -> CGRect? { look(app).filter { $0.label == name && $0.frame.height > h && $0.frame.width > 200 }.map(\.frame).max { $0.height < $1.height } }
    private func assertFrame(_ a: CGRect?, _ b: CGRect, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let a else { return XCTFail("\(what): not on screen", file: file, line: line) }
        for (x, y) in [(a.minX, b.minX), (a.minY, b.minY), (a.maxX, b.maxX), (a.maxY, b.maxY)] { XCTAssertEqual(x, y, accuracy: 2.5, "\(what): \(a), not \(b)", file: file, line: line) }
    }

    /// §10.2: UPRIGHT: settings and LOAD fill the page below the header; SIDE: each fills the box and the lanes stay in view. One at a time, each from its own button in the header, which also closes it. None of it is in the
    /// document or in undo, and what they cover is as it was when they close.
    func testThePages() {
        let app = open(); tap(app, "Edit lane 1")      // the box is measured with a lane in it: a grid's panel reaches a few points past it, clipped
        let lanes = named(app, "Lanes").frame, inBox = node(app, "the box") { $0.label == "Lane 1" && $0.frame.height > 200 }.frame, area = Self.side ? inBox : lanes.union(inBox)
        tap(app, "Edit lane 3"); boxTab(app, "Gate")
        let shown = box(app), before = probe(app), pages = ["Settings", "Presets"]
        func button(_ p: String) { tap(app, node(app, p) { $0.label == p && $0.frame.height < 60 }) }
        func check(_ open: String?) {
            let all = look(app)
            for p in pages where p != open { XCTAssertFalse(all.contains { $0.label == p && $0.frame.height > 200 }, "\(p) is closed") }
            guard let open else { return XCTAssertEqual(box(app), shown) }
            assertFrame(page(app, open), area, open)
            // what is hidden from VoiceOver is still in a UI test's tree, so this is about a finger
            for under in ["Edit lane 1", "Edit lane 4"] { XCTAssertEqual(app.descendants(matching: .any)[under].firstMatch.isHittable, Self.side, "\(open): \(under)") }
        }
        for p in pages { button(p); check(p); tap(app, "Close \(p.lowercased())"); check(nil) }
        for p in pages + pages { button(p); check(p) }      // another's button opens that one instead…
        button("Presets"); check(nil)                        // …and its own closes it
        let after = probe(app)
        XCTAssertEqual(after["undo"], before["undo"]); XCTAssertEqual(after["snap"], before["snap"]); XCTAssertEqual(after["doc"], before["doc"])
    }

    /// A row of LOAD's list, brought into sight: the user's own presets come after the factory ones.
    private func row(_ app: XCUIApplication, _ label: String, line: UInt = #line) -> Node {
        let list = app.scrollViews.firstMatch
        // a drag of a set length towards it, up or down: a flick can carry the row past the top, and flicks one way never bring it back (MINI MELODIC 2: two rows next to each other are asked for)
        for _ in 0..<60 {
            let n = named(app, label, line: line); if list.frame.insetBy(dx: 0, dy: 8).contains(CGPoint(x: n.frame.midX, y: n.frame.midY)) { return n }
            let c = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)); c.press(forDuration: 0.05, thenDragTo: c.withOffset(CGVector(dx: 0, dy: n.frame.midY < list.frame.midY ? 200 : -200))); Thread.sleep(forTimeInterval: 0.4)
        }
        XCTFail("\(label) doesn't come into sight", line: line); return named(app, label)
    }

    /// How far apart the colours on one line across the screen are, in levels of 255: 0 is one plain colour.
    private func spread(_ app: XCUIApplication, y: CGFloat) throws -> Int {
        let shot = try XCTUnwrap(XCUIScreen.main.screenshot().image.cgImage), scale = CGFloat(shot.width) / app.frame.width, w = shot.width
        let line = try XCTUnwrap(shot.cropping(to: CGRect(x: 0, y: (y * scale).rounded(), width: CGFloat(w), height: 1)))
        var bytes = [UInt8](repeating: 0, count: 4 * w)
        let drawn = bytes.withUnsafeMutableBytes { b -> Bool in
            guard let into = CGContext(data: b.baseAddress, width: w, height: 1, bitsPerComponent: 8, bytesPerRow: 4 * w, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            into.draw(line, in: CGRect(x: 0, y: 0, width: w, height: 1)); return true
        }
        XCTAssertTrue(drawn)
        return (0..<3).map { c in let v = stride(from: c, to: 4 * w, by: 4).map { Int(bytes[$0]) }; return v.max()! - v.min()! }.max()!
    }

    /// §7.4, §2.6: the name stays in sight over the keyboard, SAVE lists a preset, a tap loads it; a DRUM preset put in the folder by the Files app isn't listed (Paul 2026-12-28: "hide them"), and SAVE asks before it writes over it.
    func testLoad() throws {
        let app = open(), folder = try MiniPresetFolder(), names = ["Mini one", "Kit one"]
        folder.clear(names); defer { folder.clear(names) }
        tap(app, "Presets"); let open = page(app, "Presets")!, field = app.textFields.firstMatch, at = field.frame
        field.tap(); let keyboard = app.keyboards.firstMatch; XCTAssertTrue(keyboard.waitForExistence(timeout: 5)); Thread.sleep(forTimeInterval: 0.8)
        field.typeText("Mini one"); let keys = keyboard.frame, save = named(app, "Save preset")
        XCTAssertEqual(field.frame.minY, at.minY, accuracy: 1, "the name field stands still"); XCTAssertLessThan(field.frame.maxY, keys.minY); XCTAssertLessThan(save.frame.maxY, keys.minY)
        let up = try XCTUnwrap(page(app, "Presets", tallerThan: 60)); XCTAssertEqual(up.minY, open.minY, accuracy: 1); XCTAssertLessThan(up.maxY, keys.minY - 5, "the list ends above the keyboard"); XCTAssertGreaterThan(up.maxY, keys.minY - 6 - 60, "…and not far above it (the row of suggestions over the keys isn't in their frame)"); XCTAssertEqual(field.value as? String, "Mini one")
        if !Self.side { XCTAssertLessThanOrEqual(try spread(app, y: up.maxY + 3), 3, "nothing of the page shows between the list and the keyboard") }
        tap(app, save); XCTAssertTrue(named(app, "Mini one").selected, "the saved preset is the current one")
        try folder.addOther("Kit one", from: "Mini one", mode: Self.other)
        tap(app, "Close presets"); tap(app, "Edit lane 2"); let before = probe(app)
        tap(app, "Presets"); Thread.sleep(forTimeInterval: 0.6); _ = row(app, "Mini one"); XCTAssertFalse(look(app).contains { $0.label.contains("Kit one") }, "it isn't listed")
        let name = app.textFields.firstMatch, kit = try Data(contentsOf: folder.file("Kit one")); name.tap(); name.typeText("Kit one"); tap(app, "Save preset"); XCTAssertLessThan(named(app, "Overwrite preset").frame.maxY, app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame.minY : .infinity, "OVERWRITE? is clear of the keyboard"); XCTAssertEqual(try Data(contentsOf: folder.file("Kit one")), kit)
        XCTAssertNotNil(page(app, "Presets", tallerThan: 60), "LOAD is still open"); var now = probe(app)
        for k in ["undo", "snap", "doc"] { XCTAssertEqual(now[k], before[k], k) }
        // change something, then load the good one: one undo step, LOAD closes, the box is where it was
        tap(app, "Close presets"); tap(app, "Play \(Self.first), lane 1"); tap(app, "Presets"); tap(app, row(app, "Mini one")); XCTAssertNil(page(app, "Presets", tallerThan: 60)); XCTAssertEqual(box(app).state, "Lane 2")
        now = probe(app); XCTAssertEqual(now["undo"], "2"); XCTAssertEqual(now["doc"], before["doc"], "the document that was saved")
        // it can be deleted, and the hidden one stays
        tap(app, "Presets"); tap(app, row(app, "Delete Mini one")); tap(app, "Confirm delete Mini one"); Thread.sleep(forTimeInterval: 0.4)
        XCTAssertFalse(look(app).contains { $0.label.contains("Mini one") }); XCTAssertFalse(FileManager.default.fileExists(atPath: folder.file("Mini one").path)); XCTAssertEqual(try Data(contentsOf: folder.file("Kit one")), kit)
    }

    /// §2.6 in the running app: its session file with a DRUM session in it opens as a new session with an alert, and stays as it is until something is changed. A DRUM preset from a host's preset menu: an alert, and nothing changes.
    func testADrumSession() throws {
        var app = open(); let file = try MiniSessionFile(), folder = try MiniPresetFolder(), fresh = probe(app)["doc"]
        tap(app, "Play \(Self.first), lane 1"); Thread.sleep(forTimeInterval: 4); app.terminate(); XCTAssertNotEqual(file.mode, Self.other)
        try file.makeOther(Self.other); let was = try XCTUnwrap(file.document); XCTAssertEqual(file.mode, Self.other)
        func alert(_ title: String, _ words: String, line: UInt = #line) {
            let a = app.alerts.firstMatch; XCTAssertTrue(a.waitForExistence(timeout: 8), "an alert", line: line); XCTAssertEqual(a.label, title, line: line); XCTAssertTrue(a.staticTexts[words].exists, "\(a.staticTexts.allElementsBoundByIndex.map(\.label))", line: line)
            a.buttons.firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); XCTAssertFalse(app.alerts.firstMatch.exists, "it says so once", line: line)
        }
        app = Self.newApp(); app.launchArguments = ["--undo-probe"]; app.launch()
        alert("This session could not be opened", "This is a \(Self.other) session. Open it in Fourfold or \(Self.otherMini). The original is kept until you change something.")
        XCTAssertEqual(probe(app)["doc"], fresh, "a new session"); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: Self.grids[0]))
        tap(app, "Edit lane 2"); boxTab(app, "Gate"); if !drums { keyButton(app); keyButton(app) }; Thread.sleep(forTimeInterval: 4)
        XCTAssertEqual(file.document, was, "looking round keeps the original, byte for byte")
        // a DRUM preset from a host's menu
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true); try was.write(to: folder.file("Kit two")); defer { folder.clear(["Kit two"]) }
        let before = probe(app)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.hostUserPreset" as CFString), nil, nil, true)
        alert("This preset could not be opened", "This is a \(Self.other) preset. Open it in Fourfold or \(Self.otherMini)."); let after = probe(app)
        for k in ["undo", "snap", "doc"] { XCTAssertEqual(after[k], before[k], k) }
        // the first change makes it a session of the Mini's own
        tap(app, "Play \(Self.first), lane 1"); Thread.sleep(forTimeInterval: 4); XCTAssertNotEqual(file.mode, Self.other); XCTAssertNotEqual(file.document, was)
    }

    /// §10.3: the two tabs, with labels and values and no sentences.
    func testSettings() {
        let app = open(), before = probe(app); tap(app, "Settings")
        for (t, row) in [("PORTS", "All notes off"), ("CLOCK", "Touch marks")] {
            tap(app, t); XCTAssertTrue(named(app, t).selected); _ = named(app, row)
            for n in look(app) where n.inside.contains("Settings") { XCTAssertLessThan(n.label.split(separator: " ").count, 6, "\(t): “\(n.label)” explains") }
        }
        // a channel's row is one element, its letter and stepper (124 wide) in the middle of it: › is 46 right of that
        tap(app, "PORTS"); func a() -> Node { node(app, "output A's channel") { $0.label.contains(", channel ") } }
        let first = a(); point(app, first.frame.midX + 46, first.frame.midY).tap(); Thread.sleep(forTimeInterval: 0.4)
        XCTAssertNotEqual(a().label, first.label, "› is the next channel")
        tap(app, "Close settings"); XCTAssertEqual(probe(app)["undo"], before["undo"], "settings are not in undo, as built")
    }
}

/// The app's own presets folder, which the Files app shows: on a simulator the containers of all apps lie side by side.
struct MiniPresetFolder {
    let url: URL
    init() throws {
        let all = URL(fileURLWithPath: NSHomeDirectory()).deletingLastPathComponent()
        let mini = try FileManager.default.contentsOfDirectory(at: all, includingPropertiesForKeys: nil).first {
            NSDictionary(contentsOf: $0.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist"))?["MCMMetadataIdentifier"] as? String == (ProcessInfo.processInfo.environment["FOURFOLD_MINI_PRODUCT"] == "drums" ? "com.paulbarrett.FourfoldMiniDrums" : "com.paulbarrett.FourfoldMini")
        }
        url = try XCTUnwrap(mini, "the app's folder can't be found from here").appendingPathComponent("Documents/Presets")
    }
    func file(_ name: String) -> URL { url.appendingPathComponent("\(name).fourfold") }
    func clear(_ names: [String]) { for n in names { try? FileManager.default.removeItem(at: file(n)) } }
    /// A preset of the other mode as it would come from an iPad: the preset `from` with its lanes in it.
    func addOther(_ name: String, from: String, mode: String) throws {
        var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file(from))) as? [String: Any]), lines = try XCTUnwrap(doc["euclideousLines"] as? [[String: Any]])
        for i in lines.indices { lines[i]["laneMode"] = mode }; doc["euclideousLines"] = lines
        try JSONSerialization.data(withJSONObject: doc).write(to: file(name))
    }
}

/// The app's own session file (`FourfoldAppModel`: written every 3 s when something has changed), and a session of the other mode in it, as one from an iPad would be.
struct MiniSessionFile {
    let url: URL
    private static let key = "com.paulbarrett.fourfold.document"
    init() throws { url = try MiniPresetFolder().url.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Library/Application Support/Fourfold/session.state") }
    private var state: [String: Any]? {
        guard let d = try? Data(contentsOf: url) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSDictionary.self, NSArray.self, NSString.self, NSNumber.self, NSData.self, NSDate.self, NSNull.self], from: d) as? [String: Any]
    }
    /// The document in it, as the app wrote it.
    var document: Data? { state?[Self.key] as? Data }
    private var lines: [[String: Any]]? { document.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }?["euclideousLines"] as? [[String: Any]] }
    /// Lane 1's stored mode.
    var mode: String? { lines?.first?["laneMode"] as? String }
    func makeOther(_ mode: String) throws {
        var s = try XCTUnwrap(state, "no session at \(url.path)"), doc = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(document)) as? [String: Any]), ls = try XCTUnwrap(lines)
        for i in ls.indices { ls[i]["laneMode"] = mode }; doc["euclideousLines"] = ls; s[Self.key] = try JSONSerialization.data(withJSONObject: doc)
        try NSKeyedArchiver.archivedData(withRootObject: s, requiringSecureCoding: false).write(to: url)
    }
}
