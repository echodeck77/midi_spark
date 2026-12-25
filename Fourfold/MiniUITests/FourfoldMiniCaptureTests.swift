//  FourfoldMiniCaptureTests.swift
//  FOURFOLD MINI (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §9 test 12: pictures of the Mini on the simulator they run on (402 × 874 is TALL, 375 × 667 SHORT). `Scripts/fourfold-harness/mini-tests.sh pictures` runs it and
//  writes the PNGs. It judges nothing itself: what it could not reach it prints as missing. Skipped unless FOURFOLD_MINI_CAPTURE_DIR is set (the script sets it).

import XCTest

final class FourfoldMiniCaptureTests: XCTestCase {
    private var app = XCUIApplication(), dir = "", missing: [String] = [], moving: [String] = []
    override func setUp() { continueAfterFailure = true }

    /// The picture once nothing moves (stopped), or at once (playing).
    private func shot(_ name: String, still: Bool = true) {
        Thread.sleep(forTimeInterval: still ? 0.6 : 0.2)
        var last = XCUIScreen.main.screenshot().pngRepresentation, same = !still
        for _ in 0..<8 where !same {
            Thread.sleep(forTimeInterval: 0.3)
            let next = XCUIScreen.main.screenshot().pngRepresentation
            same = next == last; last = next
        }
        if !same { moving.append(name) }
        do { try last.write(to: URL(fileURLWithPath: "\(dir)/\(name).png")) } catch { missing.append("\(name) (not written: \(error.localizedDescription))") }   // a full disk
    }
    private func launch(_ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["--fresh", "-fourfold.appearance", ProcessInfo.processInfo.environment["FOURFOLD_MINI_CAPTURE_APPEARANCE"] ?? "0"] + extra
        app.launch(); _ = app.buttons["Presets"].waitForExistence(timeout: 20); Thread.sleep(forTimeInterval: 1)
    }
    /// A button by its spoken label, or by the start of it ("Riff, …" is the lane's tab, "Riff" the grid's).
    @discardableResult private func tap(_ label: String, starts: Bool = false) -> Bool {
        let e = starts ? app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", label)).firstMatch : app.buttons[label].firstMatch
        guard e.waitForExistence(timeout: 3), e.isHittable else { missing.append(label); return false }
        e.tap(); Thread.sleep(forTimeInterval: 0.35); return true
    }
    private func laneTab(_ name: String) { if app.buttons[name].exists { tap(name) } else { tap(name + ", ", starts: true) } }

    func testPictures() throws {
        guard let d = ProcessInfo.processInfo.environment["FOURFOLD_MINI_CAPTURE_DIR"], !d.isEmpty else { throw XCTSkip("FOURFOLD_MINI_CAPTURE_DIR not set") }
        dir = d; try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let only = ProcessInfo.processInfo.environment["FOURFOLD_MINI_CAPTURE_ONLY"] ?? ""
        for (name, part) in [("grids", grids), ("lanes", lanes), ("cards", cards), ("pages", pages), ("music", music)] where only.isEmpty || only == name { part(); app.terminate() }
        print("MINICAPTURE missing: \(missing.isEmpty ? "none" : missing.joined(separator: " | ")) · never still: \(moving.isEmpty ? "none" : moving.joined(separator: " | "))")
    }

    /// GRIDS, stopped and playing, and the % editors.
    private func grids() {
        launch(); shot("01-first-launch")
        for (i, g) in ["Stack", "Velocity and gate", "Out"].enumerated() { if tap(g) { shot("0\(i + 2)-grid-\(g.lowercased().replacingOccurrences(of: " ", with: "-"))") } }
        tap("Riff"); tap("Play")
        Thread.sleep(forTimeInterval: 2.3); shot("05-playing-riff", still: false)
        for g in ["Stack", "Velocity and gate", "Out"] { if tap(g) { Thread.sleep(forTimeInterval: 0.6); shot("05-playing-\(g.lowercased().replacingOccurrences(of: " ", with: "-"))", still: false) } }
        tap("Stop"); app.terminate()
        for (i, (grid, axes)) in [("Riff", ["rank", "position"]), ("Stack", ["rank", "lane"])].enumerated() {
            for axis in axes {   // the sliders of each axis, from a fresh start
                launch(); tap(grid); guard tap("\(grid) chance") else { continue }
                if axis == axes[0] { shot("2\(i)-\(grid.lowercased())-chance") }
                if tap("Chance by \(axis)") { shot("2\(i)-\(grid.lowercased())-chance-\(axis)") }
                app.terminate()
            }
        }
    }

    /// LANE n: the nine tabs, moving from lane to lane; RESETS with its parts on.
    private func lanes() {
        launch()
        for (i, t) in ["Pool", "Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill", "Alt"].enumerated() {
            let lane = i % 4 + 1
            if tap("Edit lane \(lane)") { laneTab(t); shot("1\(i)-lane\(lane)-\(t.lowercased())") }
        }
        tap("Edit lane 1"); shot("19-back-to-grids")
        app.terminate()
        launch(); tap("Edit lane 3"); laneTab("Resets"); shot("22-resets-off")
        if tap("Reset rhythm", starts: true) { shot("23-resets-rhythm") }
        if tap("Reset melody", starts: true) { shot("24-resets-both") }
    }

    /// What a card opens: the pickers and the pop-ups.
    private func cards() {
        launch(); tap("Edit lane 2"); laneTab("Euclid"); if tap("Steps, ", starts: true) { shot("30-steps-picker") }
        app.terminate(); launch(); tap("Edit lane 3"); laneTab("Riff"); if tap("Riff source") { shot("31-riff-source") }
        for (i, p) in ["Ranks", "Order, 1 of", "Voices, 1 of", "Spread, 1 of"].enumerated() {
            app.terminate(); launch(); tap("Edit lane 4"); laneTab("Stack")
            if tap(p, starts: p != "Ranks") { shot("3\(i + 2)-popup-\(p.prefix { $0 != "," }.lowercased())") }
        }
        app.terminate(); launch(); app.buttons["Riff"].firstMatch.press(forDuration: 0.9); shot("36-riff-menu")
    }

    /// §7: HARMONY's three parts and what they open, settings' three tabs, LOAD with a name being typed and with a DRUM preset.
    private func pages() {
        launch(); if tap("Harmony") {
            shot("50-harmony-key"); if tap("Edit pick notes") { for n in ["C", "D♯", "G"] { tap(n) }; shot("50-harmony-pick"); tap("Edit pick notes") }   // notes of the key: the root keys under the editor say "…, in scale"
            if tap("Chords 1") { shot("51-harmony-chords-1"); tap("Colour rows"); shot("51-harmony-colour"); if tap("Grid 1 timing") { shot("51-harmony-timing"); tap("Restart by loop"); tap("Restart"); shot("51-harmony-timing-loop") } }
            if tap("Chords 2") { tap("Chord rows"); for _ in 0..<8 { tap("More steps") }; shot("52-harmony-chords-2-16-steps") }
            tap("Chords 1"); tap("Play"); Thread.sleep(forTimeInterval: 2.3); shot("53-harmony-playing", still: false); tap("Stop"); tap("Close harmony")
        }
        if tap("Settings") { for t in ["MIDI IN", "PORTS", "CLOCK"] { if tap(t) { shot("54-settings-\(t.lowercased().replacingOccurrences(of: " ", with: "-"))") } }; tap("Close settings") }
        if let folder = try? MiniPresetFolder(), tap("Presets") {
            let names = ["Night bus", "Eight bars and a turn", "Kit for the roof"]; folder.clear(names)
            shot("55-load")
            for n in names.prefix(2) {
                let field = app.textFields.firstMatch; field.tap(); _ = app.keyboards.firstMatch.waitForExistence(timeout: 5); field.typeText(n)
                if n == names[1] { Thread.sleep(forTimeInterval: 0.6); shot("56-load-typing") }
                tap("Save preset")
            }
            try? folder.addDrum(names[2], from: names[0]); tap("Close presets"); tap("Presets"); Thread.sleep(forTimeInterval: 0.6)
            for _ in 0..<12 { app.descendants(matching: .any)["Presets"].firstMatch.exists ? app.scrollViews.firstMatch.swipeUp(velocity: .fast) : () }
            shot("57-load-a-drum-preset"); folder.clear(names)
        } else { missing.append("LOAD's folder") }
    }

    /// FIVE ON EIGHT (the probe loads it as a host's preset menu does), playing, and a lane open while playing.
    private func music() {
        launch(["--undo-probe"])
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.hostLoadPreset" as CFString), nil, nil, true)
        Thread.sleep(forTimeInterval: 1.5); tap("Play"); Thread.sleep(forTimeInterval: 2.6)
        for g in ["Riff", "Stack", "Velocity and gate", "Out"] { if tap(g) { Thread.sleep(forTimeInterval: 0.5); shot("40-music-\(g.lowercased().replacingOccurrences(of: " ", with: "-"))", still: false) } }
        for (lane, t) in [(1, "Pool"), (2, "Riff"), (3, "Stack")] { tap("Edit lane \(lane)"); laneTab(t); Thread.sleep(forTimeInterval: 0.5); shot("41-music-lane\(lane)-\(t.lowercased())", still: false) }
        tap("Stop"); app.terminate()
        launch(); tap("Edit lane 2"); laneTab("Euclid"); tap("Play"); Thread.sleep(forTimeInterval: 2.3); shot("25-playing-lane2", still: false); tap("Stop")
    }
}
