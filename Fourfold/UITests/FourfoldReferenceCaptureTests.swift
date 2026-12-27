//  FourfoldReferenceCaptureTests.swift — FOURFOLD MINI ferry (2026-12-25) §9 test 2: pictures of Fourfold's page at its two reference sizes
//  (1190 × 726 landscape, 814 × 1102 portrait) and in COMPACT at 900 × 600, on every lane tab, grid and panel tab in MELODIC and DRUM, and on every page
//  that covers it (HARMONY with its editors open, settings' three tabs, LOAD with a preset of one's own), with the transport STOPPED so nothing moves. `Scripts/fourfold-harness/reference-captures.sh` runs it and writes the PNGs; run it before
//  and after a change, and `reference-compare.py` says whether every picture is the same. It judges nothing itself.
//  Skipped unless FOURFOLD_REF_CAPTURE_DIR is set (the script sets it), so the ordinary UI-test runs do not pay for it.
//  FOURFOLD_REF_CAPTURE_ONLY (names, comma-separated) takes those pictures alone, reached by the same taps as in the whole set; FOURFOLD_REF_CAPTURE_TIMES takes them that often, each time from a fresh launch, into 1/, 2/ …:
//  a few edges land one of two ways from launch to launch, and only many launches show both.

import XCTest

final class FourfoldReferenceCaptureTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    func testReferencePictures() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["FOURFOLD_REF_CAPTURE_DIR"], !dir.isEmpty else { throw XCTSkip("FOURFOLD_REF_CAPTURE_DIR not set") }
        let appearance = env["FOURFOLD_REF_CAPTURE_APPEARANCE"] ?? "0"   // 0 DARK · 1 LIGHT (FourfoldAppearance)
        let only = (env["FOURFOLD_REF_CAPTURE_ONLY"] ?? "").split(separator: ",").map(String.init), times = max(1, Int(env["FOURFOLD_REF_CAPTURE_TIMES"] ?? "") ?? 1)
        var out = dir, taken = Set<String>()
        /// Is there anything left to take whose name starts so?
        func wanted(_ tag: String) -> Bool { only.isEmpty || only.contains { $0.hasPrefix(tag) && !taken.contains($0) } }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        var app = XCUIApplication(), missing: [String] = [], moving: [String] = []
        /// The picture once nothing moves: the first one that is the same as the one before it (a turning card, a fading highlight).
        func shot(_ name: String) {
            guard only.isEmpty || only.contains(name) else { return }
            taken.insert(name); Thread.sleep(forTimeInterval: 0.8)
            var last = app.windows.firstMatch.screenshot().pngRepresentation, still = false
            for _ in 0..<8 where !still {
                Thread.sleep(forTimeInterval: 0.3)
                let next = app.windows.firstMatch.screenshot().pngRepresentation
                still = next == last; last = next
            }
            if !still { moving.append(name) }
            try? last.write(to: URL(fileURLWithPath: "\(out)/\(name).png"))
        }
        func hit(_ e: XCUIElement) -> Bool {
            guard e.waitForExistence(timeout: 2), e.isHittable else { return false }
            e.tap(); Thread.sleep(forTimeInterval: 0.35); return true
        }
        /// Whatever says exactly this, however it is written.
        func spokenTap(_ label: String) -> Bool { hit(app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", label)).allElementsBoundByIndex.first { $0.isHittable } ?? app.buttons[label].firstMatch) }
        /// A lane tab's label is "Riff, …": the prefixed form is tried first, because the bare "Riff" is the grid's own tab.
        func laneTab(_ name: String, _ tag: String) {
            let e = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", name + ", ")).firstMatch
            if hit(e) || hit(app.buttons[name].firstMatch) { shot("\(tag)-tab-\(name.lowercased())") } else { missing.append("\(tag) lane tab \(name)") }
        }
        /// The same tab is spoken differently on the full page and in COMPACT ("Riff" / "RIFF"), and the panel's RATCH and CC say "Ratchet" and "C C emitters".
        let spoken = ["Riff": ["RIFF"], "Stack": ["STACK"], "Kit": ["KIT"], "Velocity and gate": ["VEL/GATE"], "Out": ["OUT"], "Ratch": ["Ratchet", "RATCH"], "CC": ["C C emitters"]]
        func bare(_ name: String, _ tag: String, _ kind: String) {
            for label in (tag.hasPrefix("compact") ? (spoken[name] ?? []) + [name] : [name] + (spoken[name] ?? [])) where app.buttons[label].firstMatch.exists {
                if hit(app.buttons[label].firstMatch) { shot("\(tag)-\(kind)-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))"); return }
            }
            missing.append("\(tag) \(kind) \(name)")
        }
        for round in 1...times {
        if times > 1 { out = "\(dir)/\(round)"; taken = []; try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true) }
        for (ref, size, o, extra) in [("land", "1190x726", UIDeviceOrientation.landscapeLeft, [String]()),
                                      ("port", "814x1102", .portrait, []),
                                      ("compact", "900x600", .landscapeLeft, ["-fourfold.compactMode", "always"])] {
            guard wanted("\(ref)-") else { continue }
            XCUIDevice.shared.orientation = o
            func launch() {
                app = XCUIApplication()
                app.launchArguments = ["--fresh", "--window-size=\(size)", "-fourfold.appearance", appearance] + extra
                app.launch(); _ = app.buttons["Presets"].waitForExistence(timeout: 15); Thread.sleep(forTimeInterval: 1.5)
            }
            for mode in ["Melodic", "Drum"] {
                let tag = "\(ref)-\(mode.lowercased())"; guard wanted(tag + "-") else { continue }
                launch()
                if mode == "Drum" { if !hit(app.buttons["Drum"].firstMatch) { missing.append("\(tag) mode") } }
                shot("\(tag)-opening")
                for t in ["Pool", "Euclid", "Riff", "Stack", "Kit", "Velocity", "Gate", "Ratch", "Resets", "Fill", "Alt"] {
                    let drum = mode == "Drum"
                    if !wanted(tag + "-") { break }
                    if drum ? ["Riff", "Stack", "Alt"].contains(t) : ["Kit", "Ratch"].contains(t) { continue }   // the tabs that mode's strip has (LaneViewStrip)
                    laneTab(t, tag)
                }
                for g in (mode == "Drum" ? ["Kit", "Velocity and gate"] : ["Riff", "Stack", "Velocity and gate"]) where wanted(tag + "-") { bare(g, tag, "grid") }
                for p in ["Out", "Ratch", "CC", "Scenes"] where !(ref == "compact" && p == "Scenes") && !(mode == "Drum" && p == "Ratch") && wanted(tag + "-") { bare(p, tag, "panel") }
                // LANE STRIP TIDY (2026-12-27) §1.2 / 7.4: a part that is off leaves no rail and no row. A tap on lane 1's first part (RIFF, or DRUM) and one on lane 2's second (STACK, or KIT), which changes each from
                // what the session opened with; lanes 3 and 4 as they open. Last, so that no picture before it changes.
                if wanted(tag + "-parts-off") {
                    let first = mode == "Drum" ? "Play drum, lane 1" : "Play riff, lane 1", second = mode == "Drum" ? "Play kit, lane 2" : "Play stack, lane 2"
                    if spokenTap(first), spokenTap(second) { shot("\(tag)-parts-off") } else { missing.append("\(tag) parts off") }   // (a PLAY button is no plain button to the tests: found by what it says)
                }
                app.terminate()
            }
            if wanted("\(ref)-harmony") {
                launch(); if hit(app.buttons.matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Harmony")).firstMatch) || hit(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Harmony")).firstMatch) {
                    shot("\(ref)-harmony")
                    if spokenTap("Grid 1 timing") { shot("\(ref)-harmony-timing"); _ = spokenTap("Restart by loop"); _ = spokenTap("Restart"); shot("\(ref)-harmony-timing-restart"); _ = spokenTap("Grid 1 timing") } else { missing.append("\(ref) harmony's timing") }
                    if spokenTap("Edit pick notes") { shot("\(ref)-harmony-pick") } else { missing.append("\(ref) harmony's pick editor") }
                } else { missing.append("\(ref) harmony") }
                app.terminate()
            }
            if wanted("\(ref)-load") {
                launch(); if hit(app.buttons["Presets"].firstMatch) {
                    shot("\(ref)-load")
                    // a preset of the user's own, at the end of the list, and its DELETE? (LOAD is opened again so that no caret blinks)
                    let field = app.textFields.firstMatch, name = "Reference"
                    if hit(field) { field.typeText(name); _ = spokenTap("Save preset") }
                    launch(); _ = hit(app.buttons["Presets"].firstMatch); for _ in 0..<12 { app.scrollViews.firstMatch.swipeUp(velocity: .fast) }
                    if app.descendants(matching: .any)["Delete \(name)"].firstMatch.waitForExistence(timeout: 3) {
                        shot("\(ref)-load-own"); _ = spokenTap("Delete \(name)"); shot("\(ref)-load-delete"); _ = spokenTap("Confirm delete \(name)")
                    } else { missing.append("\(ref) load, a preset of one's own") }
                } else { missing.append("\(ref) load") }
                app.terminate()
            }
            if wanted("\(ref)-settings") {
                launch(); if hit(app.buttons["Settings"].firstMatch) {
                    shot("\(ref)-settings"); for t in ["Ports", "Clock"] { if spokenTap(t) { shot("\(ref)-settings-\(t.lowercased())") } else { missing.append("\(ref) settings \(t)") } }
                } else { missing.append("\(ref) settings") }
                app.terminate()
            }
        }
        }
        print("REFCAPTURE missing: \(missing.isEmpty ? "none" : missing.joined(separator: " | ")) · never still: \(moving.isEmpty ? "none" : moving.joined(separator: " | "))")
    }
}
