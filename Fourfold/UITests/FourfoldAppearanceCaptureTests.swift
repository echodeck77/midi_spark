//  FourfoldAppearanceCaptureTests.swift — LIGHT MODE PASS 1 (2026-12-13) test 1: pictures of the page on every tab, in
//  portrait and landscape, melodic and drum, plus HARMONY, the CC page, presets and settings — with the transport STOPPED
//  so nothing moves. `Scripts/fourfold-harness/appearance-captures.sh` runs it and writes the PNGs; run it before and
//  after a change and `appearance-compare.py` says whether every dark picture is identical. It judges nothing itself.
//  Skipped unless FOURFOLD_CAPTURE_DIR is set (the script sets it), so the ordinary UI-test runs do not pay for it.

import XCTest

final class FourfoldAppearanceCaptureTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    func testCaptureEveryTab() throws {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["FOURFOLD_CAPTURE_DIR"], !dir.isEmpty else { throw XCTSkip("FOURFOLD_CAPTURE_DIR not set") }
        let appearance = env["FOURFOLD_CAPTURE_APPEARANCE"] ?? "0"   // 0 DARK · 1 LIGHT (FourfoldAppearance)
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        var app = XCUIApplication()
        func launch() {
            app = XCUIApplication(); app.launchArguments = ["--fresh", "-fourfold.appearance", appearance]; app.launch()
            Thread.sleep(forTimeInterval: 1.5)
        }
        func shot(_ name: String) {
            Thread.sleep(forTimeInterval: 0.9)
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        }
        func tap(_ label: String) {
            // a strip tab's label is "Riff, …" (the bare "Riff" is the grid's own tab and the PLAY tile), so the prefixed form is tried first
            let tab = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", label + ", ")).firstMatch
            let e = tab.waitForExistence(timeout: 1) && tab.isHittable ? tab : app.descendants(matching: .any).matching(NSPredicate(format: "label ==[c] %@", label)).firstMatch
            if e.waitForExistence(timeout: 2) && e.isHittable { e.tap(); Thread.sleep(forTimeInterval: 0.4) }
        }
        let stripTabs = ["Pool", "Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill", "Alt"]   // (ALT is MELODIC's only)
        for (tag, o) in [("port", UIDeviceOrientation.portrait), ("land", .landscapeLeft)] {
            XCUIDevice.shared.orientation = o
            for mode in ["Melodic", "Drum"] {
                launch(); tap(mode)
                for t in stripTabs where mode == "Melodic" || t != "Alt" { tap(t); shot("\(tag)-\(mode.lowercased())-tab-\(t.lowercased())") }
                tap("Euclid")
                for t in ["Out", "Ratch", "Vel", "CC"] { tap(t); shot("\(tag)-\(mode.lowercased())-panel-\(t.lowercased())") }
                app.terminate()
            }
            launch(); tap("Harmony"); shot("\(tag)-harmony"); app.terminate()
            launch(); tap("Presets"); shot("\(tag)-presets"); app.terminate()
            launch(); tap("Settings"); shot("\(tag)-settings-midi-in"); tap("PORTS"); shot("\(tag)-settings-ports"); tap("CLOCK"); shot("\(tag)-settings-clock"); app.terminate()
        }
        XCUIDevice.shared.orientation = .portrait
    }
}
