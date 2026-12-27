//  FourfoldMiniUITests.swift
//  FOURFOLD MINI (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §9 tests 3, 8 and 10 and §5.7: what only the running app can show. The box and its two states, the strips' gestures, OUT against the POOL tab, and that nothing
//  the Mini leaves out can be reached. Frames, the variant, the scale and the minimums are `PhoneLayoutTests`; documents are the harness's `MiniChecks`. `Scripts/fourfold-harness/mini-tests.sh` runs it (402 × 874 is TALL, 375 × 667 SHORT).

import UIKit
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
        var long = Set<String>()
        for extra in [[], ["--autoplay"]] {
            let app = open(extra)
            func check(_ at: String) {
                for n in look(app) where !n.label.isEmpty {
                    if n.label.split(separator: " ").count > 7, long.insert(n.label).inserted { print("MINI LONG \(at): \(n.label)") }
                    let l = n.label.lowercased(), words = Set(l.split { !$0.isLetter }.map(String.init))
                    XCTAssertTrue(words.isDisjoint(with: ["mix", "ratch", "ratchet", "ratchets", "cc", "scene", "scenes", "reel", "drum", "drums", "kit", "melodic", "random", "lock", "latch", "help"]), "\(at): “\(n.label)”")
                }
            }
            for g in Self.grids { boxTab(app, g); check("GRIDS \(g)") }
            for n in 1...4 { tap(app, "Edit lane \(n)"); for t in Self.lanes { boxTab(app, t); check("lane \(n) \(t)") } }
            tap(app, "Harmony"); for t in ["Key", "Chords 1", "Chords 2"] { tap(app, t); check("HARMONY \(t)") }; tap(app, "Grid 2 timing"); check("HARMONY's timing")
            tap(app, node(app, "settings' button") { $0.label == "Settings" && $0.frame.height < 60 }); for t in ["MIDI IN", "PORTS", "CLOCK"] { tap(app, t); check("settings \(t)") }
            app.terminate()
        }
    }

    /// The extension's main thread has 1 MB of stack: the phone's page stays under Fourfold's own budget (`FourfoldStackBudgetTests`; Debug build) through every state of the box, playing.
    func testTheStackBudget() {
        let app = open(["--stack-probe", "--autoplay"])
        func deepest() -> Int { Thread.sleep(forTimeInterval: 0.6); return Int(node(app, "the stack probe") { $0.label == "Stack probe" }.value.filter { $0.isNumber }) ?? -1 }   // "deepest=372 KB"
        for g in Self.grids { boxTab(app, g) }; print("MINI STACK grids: \(deepest()) KB")
        for n in 1...4 { tap(app, "Edit lane \(n)"); for t in Self.lanes { boxTab(app, t) } }
        print("MINI STACK with every lane tab: \(deepest()) KB")
        tap(app, "Harmony"); for t in ["Key", "Chords 1", "Chords 2"] { tap(app, t); tap(app, t == "Key" ? "Edit pick notes" : "Grid \(t.suffix(1)) timing") }
        tap(app, node(app, "settings' button") { $0.label == "Settings" && $0.frame.height < 60 }); for t in ["MIDI IN", "PORTS", "CLOCK"] { tap(app, t) }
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
        for m in ["Play riff, all lanes", "Play stack, all lanes"] {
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
        func order(_ want: [String], line: UInt = #line) {   // "x…" starts with x, "…x" ends with it
            let all = said(); print("MINI READS: " + all.map { ($0.group ? "[" : "") + $0.words }.joined(separator: " · ")); var at = -1
            for w in want {
                func fits(_ s: String) -> Bool { w.hasSuffix("…") ? s.hasPrefix(w.dropLast()) : w.hasPrefix("…") ? s.hasSuffix(w.dropFirst()) : s == w }
                guard let i = all.indices.first(where: { $0 > at && fits(all[$0].words) }) else { return XCTFail("“\(w)” doesn't come after “\(at < 0 ? "the start" : all[at].words)”; what does: \(all.dropFirst(at + 1).prefix(30).map(\.words))", line: line) }
                at = i
            }
        }
        let tall = named(app, "Lanes").frame.height > 250
        let strips = (1...4).flatMap { n in ["Edit lane \(n)", "Play riff, lane \(n)", "Lane \(n) step strip"] + (tall ? ["… hits"] : []) + ["Play stack, lane \(n)"] }
        let page = ["Play", "Return to start", "Tempo, …", "Bluetooth MIDI devices", "bar …", "Play riff, all lanes", "Undo", "Redo", "Harmony", "Presets", "Settings", "Play stack, all lanes", "Lanes"] + strips
        order(page + ["Grids"] + Self.grids + ["Rank 8"])
        var all = said(), lanes = all.filter { $0.inside.contains("Lanes") }
        XCTAssertEqual(lanes.first?.words, "Edit lane 1", "§8.1"); XCTAssertEqual(lanes.last?.words, "Play stack, lane 4")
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
        // a page comes after the header, and what it covers isn't there
        for (p, tabs) in [("Harmony", ["Key", "Chords 1", "Chords 2"]), ("Settings", ["MIDI IN", "PORTS", "CLOCK"]), ("Presets", [])] {
            tap(app, node(app, p) { $0.label == p && $0.frame.height < 60 }); all = said()
            order(["Play stack, all lanes", p] + tabs + (p == "Presets" ? ["Close presets", "Preset name", "Save preset", "New, empty session"] : []))
            XCTAssertFalse(all.contains { $0.words.hasPrefix("Edit lane ") || $0.words == "Lanes" || $0.words == "Lane 2" }, "\(p) covers the lanes and the box"); if p == "Harmony" { bar(tabs, in: p) }
        }
    }

    // MARK: §7 the pages

    /// The page that is open: the biggest thing of that name (the header's button has it too).
    private func page(_ app: XCUIApplication, _ name: String) -> CGRect? { look(app).filter { $0.label == name && $0.frame.height > 200 }.map(\.frame).max { $0.height < $1.height } }
    private func assertFrame(_ a: CGRect?, _ b: CGRect, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        guard let a else { return XCTFail("\(what): not on screen", file: file, line: line) }
        for (x, y) in [(a.minX, b.minX), (a.minY, b.minY), (a.maxX, b.maxX), (a.maxY, b.maxY)] { XCTAssertEqual(x, y, accuracy: 2.5, "\(what): \(a), not \(b)", file: file, line: line) }
    }

    /// §7.1, §6.9, §9.8: HARMONY, settings and LOAD fill the page below the header, one at a time, each from its own button in the header, which also closes it. What they cover is out of reach until they close, and is then as it was:
    /// none of it is in the document or in undo.
    func testThePages() {
        let app = open(), lanes = named(app, "Lanes").frame, area = lanes.union(node(app, "the box") { $0.label == "Grids" }.frame)   // the box's frame here is that of the things in it, up to 2 outside its own
        tap(app, "Edit lane 3"); boxTab(app, "Gate")
        let shown = box(app), before = probe(app)
        let pages = ["Harmony", "Settings", "Presets"]
        func check(_ open: String?) {
            let all = look(app)
            for p in pages where p != open { XCTAssertFalse(all.contains { $0.label == p && $0.frame.height > 200 }, "\(p) is closed") }
            if let open {
                assertFrame(page(app, open), CGRect(x: lanes.minX, y: lanes.minY, width: lanes.width, height: area.height), open)
                // what is hidden from VoiceOver is still in a UI test's tree, so this is about a finger
                for under in ["Edit lane 1", "Edit lane 4", "Play riff, lane 2", "Play stack, lane 3"] { XCTAssertFalse(app.descendants(matching: .any)[under].firstMatch.isHittable, "\(open): \(under) is under it") }
            } else { XCTAssertEqual(box(app), shown) }
        }
        for p in pages { tap(app, node(app, p) { $0.label == p && $0.frame.height < 60 }); check(p); tap(app, "Close \(p.lowercased())"); check(nil) }
        // the header's buttons are there while a page is open: another's opens that one instead, its own closes it
        for p in pages + ["Settings", "Harmony", "Presets", "Harmony"] { tap(app, node(app, p) { $0.label == p && $0.frame.height < 60 }); check(p) }
        tap(app, node(app, "Harmony") { $0.label == "Harmony" && $0.frame.height < 60 }); check(nil)
        for p in ["Settings", "Presets"] { for _ in 0..<2 { tap(app, node(app, p) { $0.label == p && $0.frame.height < 60 }) }; check(nil) }
        let after = probe(app)
        XCTAssertEqual(after["undo"], before["undo"]); XCTAssertEqual(after["snap"], before["snap"]); XCTAssertEqual(after["doc"], before["doc"])
    }

    /// §7.2: HARMONY's three parts under a finger. An edit is one undo step; a part, CHORDS · COLOUR and a popover are none.
    func testHarmony() {
        let app = open()
        tap(app, "Harmony"); var n = steps(app)
        let roots = ["C", "C♯", "D♭", "D", "D♯", "E♭", "E", "F", "F♯", "G♭", "G", "G♯", "A♭", "A", "A♯", "B♭", "B"], scales = ["MAJOR", "MINOR", "DORIAN"]
        func key() -> [String] { look(app).filter { $0.selected && $0.inside.contains("Harmony") && (roots.contains(Self.word($0.label)) || scales.contains($0.label)) }.map { Self.word($0.label) } }
        let first = key(); XCTAssertEqual(first.count, 2, "one root and one scale are lit: \(first)")
        func did(_ what: String, steps by: Int = 1, line: UInt = #line) { n += by; XCTAssertEqual(steps(app), n, what, line: line) }
        // KEY
        tap(app, node(app, "the root G") { $0.label.hasPrefix("G,") || $0.label == "G" }); did("root G"); XCTAssertTrue(node(app, "the root G") { $0.label.hasPrefix("G,") && $0.button }.selected)
        tap(app, "DORIAN"); did("DORIAN"); XCTAssertTrue(named(app, "DORIAN").selected); XCTAssertTrue(look(app).contains { $0.label.hasPrefix("Key, G") })
        tap(app, "Edit pick notes"); let editor = named(app, "Pick editor").frame, strip = named(app, "Pick notes").frame
        XCTAssertLessThan(editor.maxY, strip.minY, "the editor stands over its strip"); XCTAssertEqual(look(app).first { $0.label == "Pick notes" }?.value, "none")
        tap(app, node(app, "the editor's D") { $0.label == "D" && $0.inside.contains("Pick editor") }); did("a picked note"); XCTAssertNotEqual(named(app, "Pick notes").value, "none")
        tap(app, "Edit pick notes"); XCTAssertFalse(look(app).contains { $0.label == "Pick editor" }); did("the editor", steps: 0)
        tap(app, "Keep"); did("octaves kept")
        // CHORDS 2: a tap, a drag, COLOUR, the steps, the timing popover
        tap(app, "Chords 2"); XCTAssertTrue(look(app).contains { $0.label.hasPrefix("Grid 2,") }); XCTAssertFalse(look(app).contains { $0.label.hasPrefix("Grid 1") || $0.label == "DORIAN" }, "one part at a time")
        let cells = look(app).filter { $0.label.hasPrefix("Column 2, ") }.sorted { $0.frame.minY < $1.frame.minY }; XCTAssertEqual(cells.count, 12)
        let off = cells.first { $0.value == "not selected" }!; tap(app, off); did("a chord"); XCTAssertEqual(named(app, off.label).value, "selected")
        let a = named(app, "Column 4, REST").frame, b = named(app, "Column 7, REST").frame
        point(app, a.midX, a.midY).press(forDuration: 0.05, thenDragTo: point(app, b.midX, b.midY)); did("a drag along REST"); XCTAssertEqual((4...7).map { named(app, "Column \($0), REST").value }, Array(repeating: "selected", count: 4))
        tap(app, "Colour rows"); XCTAssertEqual(look(app).filter { $0.label.hasPrefix("Column 1, ") }.count, 6); tap(app, "Column 1, 9"); did("a colour")
        tap(app, "Chord rows"); tap(app, "More steps"); did("a step more")
        tap(app, "Grid 2 timing"); let pop = named(app, "Grid 2 advance and restart"); XCTAssertTrue(page(app, "Harmony")!.contains(pop.frame))
        tap(app, "Advance by loop"); did("advance by loop"); tap(app, "Restart"); did("restart on")
        tap(app, "Chords 1"); XCTAssertFalse(look(app).contains { $0.label.hasSuffix("advance and restart") }, "another part closes the popover"); XCTAssertTrue(look(app).contains { $0.label.hasPrefix("Grid 1,") })
        // it opens again on the part that was open; the header's undo takes the edits back while it is open
        tap(app, "Close harmony"); tap(app, "Harmony"); XCTAssertTrue(look(app).contains { $0.label.hasPrefix("Grid 1,") }); did("parts and pages", steps: 0)
        for _ in 0..<n { tap(app, "Undo") }
        XCTAssertEqual(steps(app), 0); tap(app, "Key"); XCTAssertEqual(key(), first, "undone to where it began")
    }

    /// A row of LOAD's list, brought into sight: the user's own presets come after the factory ones.
    private func row(_ app: XCUIApplication, _ label: String, line: UInt = #line) -> Node {
        let list = app.scrollViews.firstMatch
        for _ in 0..<20 { let n = named(app, label, line: line); if list.frame.insetBy(dx: 0, dy: 8).contains(CGPoint(x: n.frame.midX, y: n.frame.midY)) { return n }; list.swipeUp(); Thread.sleep(forTimeInterval: 0.3) }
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

    /// §7.4, §2.6: the name stays in sight over the keyboard, SAVE lists a preset, a tap loads it; a DRUM preset put in the folder by the Files app is greyed with DRUM after its name, and a tap on it does nothing.
    func testLoad() throws {
        let app = open(), folder = try MiniPresetFolder(), names = ["Mini one", "Kit one"]
        folder.clear(names); defer { folder.clear(names) }
        tap(app, "Presets"); let open = page(app, "Presets")!, field = app.textFields.firstMatch, at = field.frame
        field.tap(); let keyboard = app.keyboards.firstMatch; XCTAssertTrue(keyboard.waitForExistence(timeout: 5)); Thread.sleep(forTimeInterval: 0.8)
        field.typeText("Mini one"); let keys = keyboard.frame, save = named(app, "Save preset")
        XCTAssertEqual(field.frame.minY, at.minY, accuracy: 1, "the name field stands still"); XCTAssertLessThan(field.frame.maxY, keys.minY); XCTAssertLessThan(save.frame.maxY, keys.minY)
        let up = page(app, "Presets")!; XCTAssertEqual(up.minY, open.minY, accuracy: 1); XCTAssertLessThan(up.maxY, keys.minY - 5, "the list ends above the keyboard"); XCTAssertGreaterThan(up.maxY, keys.minY - 6 - 60, "…and not far above it (the row of suggestions over the keys isn't in their frame)"); XCTAssertEqual(field.value as? String, "Mini one")
        XCTAssertLessThanOrEqual(try spread(app, y: up.maxY + 3), 3, "nothing of the page shows between the list and the keyboard")
        tap(app, save); XCTAssertTrue(named(app, "Mini one").selected, "the saved preset is the current one")
        try folder.addDrum("Kit one", from: "Mini one")
        tap(app, "Close presets"); tap(app, "Edit lane 2"); let before = probe(app)
        tap(app, "Presets"); let kit = row(app, "Kit one, drum"); XCTAssertFalse(look(app).contains { $0.label == "Kit one" && $0.button }, "it isn't there as a preset to load")
        for x in [0.1, 0.5, 0.9] { point(app, kit.frame.minX + kit.frame.width * x, kit.frame.midY).tap(); Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertNotNil(page(app, "Presets"), "LOAD is still open"); var now = probe(app)
        for k in ["undo", "snap", "doc"] { XCTAssertEqual(now[k], before[k], k) }
        // change something, then load the good one: one undo step, LOAD closes, the box is where it was
        tap(app, "Close presets"); tap(app, "Play riff, lane 1"); tap(app, "Presets"); tap(app, row(app, "Mini one")); XCTAssertNil(page(app, "Presets")); XCTAssertEqual(box(app).state, "Lane 2")
        now = probe(app); XCTAssertEqual(now["undo"], "2"); XCTAssertEqual(now["doc"], before["doc"], "the document that was saved")
        // both can be deleted
        tap(app, "Presets"); for n in names { tap(app, row(app, "Delete \(n)")); tap(app, "Confirm delete \(n)") }
        XCTAssertFalse(look(app).contains { $0.label.hasPrefix("Mini one") || $0.label.hasPrefix("Kit one") }); XCTAssertFalse(FileManager.default.fileExists(atPath: folder.file("Mini one").path))
    }

    /// §2.6 in the running app: its session file with a DRUM session in it opens as a new session with an alert, and stays as it is until something is changed. A DRUM preset from a host's preset menu: an alert, and nothing changes.
    func testADrumSession() throws {
        var app = open(); let file = try MiniSessionFile(), folder = try MiniPresetFolder(), fresh = probe(app)["doc"]
        tap(app, "Play riff, lane 1"); Thread.sleep(forTimeInterval: 4); app.terminate(); XCTAssertNotEqual(file.mode, "DRUM")
        try file.makeDrum(); let was = try XCTUnwrap(file.document); XCTAssertEqual(file.mode, "DRUM")
        func alert(_ title: String, _ words: String, line: UInt = #line) {
            let a = app.alerts.firstMatch; XCTAssertTrue(a.waitForExistence(timeout: 8), "an alert", line: line); XCTAssertEqual(a.label, title, line: line); XCTAssertTrue(a.staticTexts[words].exists, "\(a.staticTexts.allElementsBoundByIndex.map(\.label))", line: line)
            a.buttons.firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); XCTAssertFalse(app.alerts.firstMatch.exists, "it says so once", line: line)
        }
        app = XCUIApplication(); app.launchArguments = ["--undo-probe"]; app.launch()
        alert("This session could not be opened", "This session uses DRUM, which is in Fourfold. The original is kept until you change something.")
        XCTAssertEqual(probe(app)["doc"], fresh, "a new session"); XCTAssertEqual(box(app), Box(state: "Grids", edit: [], tab: "Riff"))
        tap(app, "Edit lane 2"); boxTab(app, "Gate"); tap(app, "Harmony"); tap(app, "Close harmony"); Thread.sleep(forTimeInterval: 4)
        XCTAssertEqual(file.document, was, "looking round keeps the original, byte for byte")
        // a DRUM preset from a host's menu
        try FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true); try was.write(to: folder.file("Kit two")); defer { folder.clear(["Kit two"]) }
        let before = probe(app)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.hostUserPreset" as CFString), nil, nil, true)
        alert("This preset could not be opened", "This preset uses DRUM, which is in Fourfold."); let after = probe(app)
        for k in ["undo", "snap", "doc"] { XCTAssertEqual(after[k], before[k], k) }
        // the first change makes it a session of the Mini's own
        tap(app, "Play riff, lane 1"); Thread.sleep(forTimeInterval: 4); XCTAssertNotEqual(file.mode, "DRUM"); XCTAssertNotEqual(file.document, was)
    }

    /// §7.3: the three tabs, each on the whole page, with labels and values and no sentences.
    func testSettings() {
        let app = open(), before = probe(app); tap(app, "Settings")
        for (t, row) in [("MIDI IN", "All channels"), ("PORTS", "All notes off"), ("CLOCK", "Touch marks")] {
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
            NSDictionary(contentsOf: $0.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist"))?["MCMMetadataIdentifier"] as? String == "com.paulbarrett.FourfoldMini"
        }
        url = try XCTUnwrap(mini, "the app's folder can't be found from here").appendingPathComponent("Documents/Presets")
    }
    func file(_ name: String) -> URL { url.appendingPathComponent("\(name).fourfold") }
    func clear(_ names: [String]) { for n in names { try? FileManager.default.removeItem(at: file(n)) } }
    /// A DRUM preset as it would come from an iPad: the preset `from` with lane 1 a DRUM lane.
    func addDrum(_ name: String, from: String) throws {
        var doc = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file(from))) as? [String: Any]), lines = try XCTUnwrap(doc["euclideousLines"] as? [[String: Any]])
        lines[0]["laneMode"] = "DRUM"; doc["euclideousLines"] = lines
        try JSONSerialization.data(withJSONObject: doc).write(to: file(name))
    }
}

/// The app's own session file (`FourfoldAppModel`: written every 3 s when something has changed), and a DRUM session in it, as one from an iPad would be: lane 1 a DRUM lane.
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
    func makeDrum() throws {
        var s = try XCTUnwrap(state, "no session at \(url.path)"), doc = try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(document)) as? [String: Any]), ls = try XCTUnwrap(lines)
        ls[0]["laneMode"] = "DRUM"; doc["euclideousLines"] = ls; s[Self.key] = try JSONSerialization.data(withJSONObject: doc)
        try NSKeyedArchiver.archivedData(withRootObject: s, requiringSecureCoding: false).write(to: url)
    }
}
