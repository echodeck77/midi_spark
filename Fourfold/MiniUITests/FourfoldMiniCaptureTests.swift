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
    /// `fresh: false`: on the session the app wrote last.
    private func launch(_ extra: [String] = [], fresh: Bool = true) {
        app = XCUIApplication()
        // (`FOURFOLD_MINI_ARGS`, e.g. "--as-plug-in --window-size=834x1100": any part's pictures in a host's window of that size, as `shape()` always could. BIG ROOMS, 2026-12-30.)
        app.launchArguments = (fresh ? ["--fresh"] : []) + ["-fourfold.appearance", ProcessInfo.processInfo.environment["FOURFOLD_MINI_CAPTURE_APPEARANCE"] ?? "0"] + extra + (ProcessInfo.processInfo.environment["FOURFOLD_MINI_ARGS"] ?? "").split(separator: " ").map(String.init)
        app.launch(); if fresh { _ = app.buttons["Presets"].waitForExistence(timeout: 20) }; Thread.sleep(forTimeInterval: 1)
    }
    private func post(_ what: String) { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.\(what)" as CFString), nil, nil, true) }
    /// A button by its spoken label, or by the start of it ("Riff, …" is the lane's tab, "Riff" the grid's).
    @discardableResult private func tap(_ label: String, starts: Bool = false) -> Bool {
        let e = starts ? app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", label)).firstMatch : app.buttons[label].firstMatch
        guard e.waitForExistence(timeout: 3), e.isHittable else { missing.append(label); return false }
        e.tap(); Thread.sleep(forTimeInterval: 0.35); return true
    }
    /// A picture 1.8 s into a press of 3: what shows only under a finger.
    private func hold(_ label: String, _ name: String, starts: Bool = false, below: CGFloat? = nil) {
        let e = app.descendants(matching: .any).matching(NSPredicate(format: starts ? "label BEGINSWITH %@" : "label == %@", label)).firstMatch
        guard e.waitForExistence(timeout: 3) else { missing.append("\(label) (to hold)"); return }
        let at = e.coordinate(withNormalizedOffset: CGVector(dx: below == nil ? 0.5 : 4, dy: 0.5)).withOffset(CGVector(dx: 0, dy: below ?? 0)), taken = DispatchSemaphore(value: 0)
        let file = URL(fileURLWithPath: "\(dir)/\(name).png"); var written = false
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.8) { written = (try? XCUIScreen.main.screenshot().pngRepresentation.write(to: file)) != nil; taken.signal() }
        at.press(forDuration: 3); if taken.wait(timeout: .now() + 8) == .timedOut || !written { missing.append("\(name) (no picture)") }
        Thread.sleep(forTimeInterval: 0.6)
    }
    private func laneTab(_ name: String) { if app.buttons[name].exists { tap(name) } else { tap(name + ", ", starts: true) } }

    func testPictures() throws {
        guard let d = ProcessInfo.processInfo.environment["FOURFOLD_MINI_CAPTURE_DIR"], !d.isEmpty else { throw XCTSkip("FOURFOLD_MINI_CAPTURE_DIR not set") }
        dir = d; try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let only = ProcessInfo.processInfo.environment["FOURFOLD_MINI_CAPTURE_ONLY"] ?? ""
        if only == "shape" { shape(); print("MINICAPTURE missing: \(missing.isEmpty ? "none" : missing.joined(separator: " | "))"); return }
        for (name, part) in [("grids", grids), ("lanes", lanes), ("cards", cards), ("pages", pages), ("music", music), ("rest", rest), ("held", held), ("over", over), ("split", splitPart)] where only.isEmpty || only == name { part(); app.terminate() }
        print("MINICAPTURE missing: \(missing.isEmpty ? "none" : missing.joined(separator: " | ")) · never still: \(moving.isEmpty ? "none" : moving.joined(separator: " | "))")
    }

    /// FOURFOLD MINIS: one Mini in one shape (`mini-tests.sh shapes`): every grid tab stopped and playing, every lane tab, and Mini Melodic's key panel. Its launch arguments are the script's.
    private func shape() {
        let env = ProcessInfo.processInfo.environment, drums = env["FOURFOLD_MINI_PRODUCT"] == "drums", side = env["FOURFOLD_MINI_SHAPE"] != "upright"
        XCUIDevice.shared.orientation = side ? .landscapeLeft : .portrait
        app = drums ? XCUIApplication(bundleIdentifier: "com.paulbarrett.FourfoldMiniDrums") : XCUIApplication()
        app.launchArguments = ["--fresh", "-fourfold.appearance", env["FOURFOLD_MINI_CAPTURE_APPEARANCE"] ?? "0"] + (env["FOURFOLD_MINI_ARGS"] ?? "").split(separator: " ").map(String.init)
        app.launch(); _ = app.buttons["Presets"].waitForExistence(timeout: 20); XCUIDevice.shared.orientation = side ? .landscapeLeft : .portrait; Thread.sleep(forTimeInterval: 2)
        func file(_ s: String) -> String { s.lowercased().replacingOccurrences(of: " ", with: "-") }
        if !drums { melodic(env); return }
        let grids = drums ? ["Kit", "Velocity and gate", "Out"] : ["Chords", "Riff", "Stack", "Velocity and gate", "Out"], tabs = drums ? ["Pool", "Euclid", "Kit", "Velocity", "Gate", "Resets", "Fill"] : ["Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill"]
        shot("00-first-launch")
        for (i, g) in grids.enumerated() where tap(g) { shot("1\(i)-grid-\(file(g))") }
        if !drums {
            tap("Chords"); if tap("Timing") { shot("20-chords-advance"); tap("Timing") }
            if tap("Key") { shot("21-key"); tap("Key") }
        }
        for (i, t) in tabs.enumerated() {
            let lane = i % 4 + 1; if !app.buttons[t].exists || i == 0 || i % 4 != (i - 1) % 4 { tap("Edit lane \(lane)") }
            if tap(t) { shot("3\(i)-lane\(lane)-\(file(t))") }
        }
        if drums, tap("Fill pool", starts: true) { shot("37-fill-pool"); app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: env["FOURFOLD_MINI_SHAPE"] == "strip" ? 0.15 : 0.3)).tap(); Thread.sleep(forTimeInterval: 0.5) }
        if tap("Resets"), tap("Reset rhythm", starts: true) { tap(drums ? "Reset kit" : "Reset melody", starts: true); shot("38-lane-resets-both") }
        if !drums, tap("Key") { shot("39-key-over-a-lane"); tap("Key") }
        if tap("Presets") {
            shot("50-load"); let field = app.textFields.firstMatch; field.tap(); _ = app.keyboards.firstMatch.waitForExistence(timeout: 5); field.typeText("Night bus"); Thread.sleep(forTimeInterval: 0.8); shot("53-load-typing"); tap("Close presets")
        }
        if tap("Settings") { for (i, t) in ["PORTS", "CLOCK"].enumerated() where tap(t) { shot("5\(i + 1)-settings-\(t.lowercased())") }; tap("Close settings") }
        let lane = (tabs.count - 1) % 4 + 1; tap("Edit lane \(lane)")
        guard app.buttons["Play"].exists else { return }                                              // as a plug-in nothing plays without a host
        tap("Play"); Thread.sleep(forTimeInterval: 2.3)
        for (i, g) in grids.enumerated() where tap(g) { Thread.sleep(forTimeInterval: 0.6); shot("4\(i)-playing-\(file(g))", still: false) }
        tap("Edit lane 2"); for (i, t) in tabs.enumerated() where tap(t) { Thread.sleep(forTimeInterval: 0.6); shot("6\(i)-playing-lane2-\(file(t))", still: false) }
        tap("Stop"); tap("Undo"); Thread.sleep(forTimeInterval: 4); app.terminate()                    // the app writes its session every 3 s; then the same one with lanes of the other mode
        do { try MiniSessionFile().makeOther(drums ? "MELODIC" : "DRUM") } catch { missing.append("a session of the other mode (\(error))"); return }
        app.launchArguments.removeAll { $0 == "--fresh" }; app.launch(); if app.alerts.firstMatch.waitForExistence(timeout: 8) { shot("70-refused"); app.alerts.buttons.firstMatch.tap() } else { missing.append("the alert") }
    }

    /// MINI MELODIC 2 (ferry 2026-12-29) test 15: Mini Melodic in one shape. Every grid from the grid bar, every lane tab, EUCLID with a part off and with both on, the key and the chords, LOAD and settings, stopped and playing.
    /// A grid's button is "grid-<name>" and a lane's tab "lane-<name>": RIFF and STACK are both.
    private func melodic(_ env: [String: String]) {
        func file(_ s: String) -> String { s.lowercased().replacingOccurrences(of: " ", with: "-") }
        let grids = ["Riff", "Stack", "Velocity and gate", "Out"], tabs = ["Euclid", "Riff", "Stack", "Velocity", "Gate", "Resets", "Fill"]
        shot("00-first-launch")
        for (i, g) in grids.enumerated() where tap("grid-" + g) { shot("1\(i)-grid-\(file(g))") }
        if tap("Key and chords") {
            shot("20-key-and-chords"); if tap("Timing") { shot("21-chords-timing"); tap("Timing") }
            for _ in 0..<8 { tap("More steps") }; shot("22-key-and-chords-16-steps"); for _ in 0..<8 { tap("Fewer steps") }
            tap("Key and chords")
        }
        for (i, t) in tabs.enumerated() {
            let lane = i % 4 + 1; tap("Edit lane \(lane)")
            if tap("lane-" + t) { shot("3\(i)-lane\(lane)-\(file(t))") }
        }
        // EUCLID: a new session's stack is off, so its octave and outputs are at half strength; then with both parts on, and with the riff off
        tap("Edit lane 2"); tap("lane-Euclid"); if tap("Play stack, lane 2", starts: true) { shot("37-euclid-both-parts-on") }; if tap("Play riff, lane 2", starts: true) { shot("38-euclid-riff-off"); tap("Play riff, lane 2", starts: true) }
        if tap("Steps, ", starts: true) { shot("39-euclid-steps-picker"); tap("Edit lane 2"); tap("lane-Euclid") }
        tap("Edit lane 3"); if tap("lane-Resets"), tap("Reset rhythm", starts: true) { tap("Reset melody", starts: true); shot("40-lane-resets-both") }
        if tap("Key and chords") { shot("41-key-and-chords-over-a-lane"); tap("Key and chords"); shot("42-back-on-the-lane") }
        if tap("Presets") {
            shot("50-load"); let field = app.textFields.firstMatch; field.tap(); _ = app.keyboards.firstMatch.waitForExistence(timeout: 5); field.typeText("Night bus"); Thread.sleep(forTimeInterval: 0.8); shot("53-load-typing"); tap("Close presets")
        }
        if tap("Settings") { for (i, t) in ["PORTS", "CLOCK"].enumerated() where tap(t) { shot("5\(i + 1)-settings-\(t.lowercased())") }; tap("Close settings") }
        guard app.buttons["Play"].exists else { return }                                              // as a plug-in nothing plays without a host
        tap("grid-Riff"); tap("Play"); Thread.sleep(forTimeInterval: 2.3)
        for (i, g) in grids.enumerated() where tap("grid-" + g) { Thread.sleep(forTimeInterval: 0.6); shot("6\(i)-playing-\(file(g))", still: false) }
        tap("Edit lane 2"); for (i, t) in tabs.enumerated() where tap("lane-" + t) { Thread.sleep(forTimeInterval: 0.6); shot("7\(i)-playing-lane2-\(file(t))", still: false) }
        if tap("Key and chords") { Thread.sleep(forTimeInterval: 0.6); shot("78-playing-key-and-chords", still: false); tap("Key and chords") }
        tap("Stop"); tap("Undo"); Thread.sleep(forTimeInterval: 4); app.terminate()
        do { try MiniSessionFile().makeOther("DRUM") } catch { missing.append("a session of the other mode (\(error))"); return }
        app.launchArguments.removeAll { $0 == "--fresh" }; app.launch(); if app.alerts.firstMatch.waitForExistence(timeout: 8) { shot("90-refused"); app.alerts.buttons.firstMatch.tap() } else { missing.append("the alert") }
    }

    /// MINI SPLIT (ferry 2026-12-31) test 15: every tab with the four lanes, and on the four grid tabs with a lane open; each walk's controls, the pop-ups, the key and the chords, LOAD and settings; stopped, then playing. `SHAPE=side`: on its side.
    private func splitPart() {
        func id(_ i: String) -> Bool { let e = app.descendants(matching: .any).matching(identifier: i).firstMatch; guard e.waitForExistence(timeout: 3), e.isHittable else { missing.append(i); return false }; e.tap(); Thread.sleep(forTimeInterval: 0.3); return true }
        let side = ProcessInfo.processInfo.environment["FOURFOLD_MINI_SHAPE"] == "side", tabs = ["euclid", "riff", "stack", "vel", "gate", "resets", "fill", "out"], grids = ["riff", "stack", "vel", "gate"]
        XCUIDevice.shared.orientation = side ? .landscapeLeft : .portrait; launch(); XCUIDevice.shared.orientation = side ? .landscapeLeft : .portrait; Thread.sleep(forTimeInterval: 1)
        for (i, t) in tabs.enumerated() where id("tab-" + t) { shot("1\(i)-\(t)") }
        for (i, t) in grids.enumerated() where id("tab-" + t) { if i == 0 { _ = id("number-2") }; shot("2\(i)-\(t)-lane2") }
        if tap("Riff gate walk") { shot("24-gate-walk"); tap("Riff gate walk") }; if id("tab-vel"), tap("Stack walk") { shot("25-vel-walk"); tap("Stack walk") }
        if id("tab-riff"), tap("Riff source") { shot("26-riff-source"); tap("Riff source") }; if id("tab-stack"), tap("Ranks") { shot("27-ranks") }; _ = id("tab-stack")
        if tap("Key and chords") { shot("30-key-and-chords"); tap("Key and chords") }; if tap("Presets") { shot("31-load"); tap("Close presets") }; if tap("Settings") { shot("32-settings"); tap("Close settings") }
        _ = id("tab-riff"); tap("Play"); Thread.sleep(forTimeInterval: 2.3)
        for (i, t) in grids.enumerated() where id("tab-" + t) { Thread.sleep(forTimeInterval: 0.4); shot("4\(i)-playing-\(t)-lane2", still: false) }
        for (i, t) in ["euclid", "fill", "out"].enumerated() where id("tab-" + t) { Thread.sleep(forTimeInterval: 0.4); shot("5\(i)-playing-\(t)", still: false) }
        // §6: a fill playing: bars 1 to 4 of lane 2 lit, at ×2, four looks a bar apart in the music
        _ = id("tab-fill"); _ = id("number-2"); for b in 1...8 { let c = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH[c] %@", "Fill bar \(b),")).firstMatch; if c.waitForExistence(timeout: 2) { c.tap() } else { missing.append("bar \(b)") } }
        for i in 0..<4 { shot("6\(i)-fill-playing", still: false) }
        tap("Stop")
    }

    /// GRIDS OVER THE LANES (Paul 2026-12-30): each lane tab's grid over the lanes, stopped and playing, and after a change of lane. Mini Melodic's, or with `PRODUCT=drums` Mini Drums' (`overDrums`); `SHAPE=side`: on its side.
    private func over() {
        func id(_ i: String) -> Bool {
            let e = app.descendants(matching: .any).matching(identifier: i).firstMatch
            guard e.waitForExistence(timeout: 3), e.isHittable else { missing.append(i); return false }
            e.tap(); Thread.sleep(forTimeInterval: 0.4); return true
        }
        let env = ProcessInfo.processInfo.environment, side = env["FOURFOLD_MINI_SHAPE"] == "side"
        XCUIDevice.shared.orientation = side ? .landscapeLeft : .portrait
        if env["FOURFOLD_MINI_PRODUCT"] == "drums" {
            app = XCUIApplication(bundleIdentifier: "com.paulbarrett.FourfoldMiniDrums"); app.launchArguments = ["--fresh", "-fourfold.appearance", env["FOURFOLD_MINI_CAPTURE_APPEARANCE"] ?? "0"] + (env["FOURFOLD_MINI_ARGS"] ?? "").split(separator: " ").map(String.init)
            app.launch(); _ = app.buttons["Presets"].waitForExistence(timeout: 20); XCUIDevice.shared.orientation = side ? .landscapeLeft : .portrait; Thread.sleep(forTimeInterval: 1.5)
            // Mini Drums: KIT (a lane opens on it), VELOCITY and GATE
            guard tap("Edit lane 2") else { return }
            shot("70-kit-tab"); if id("over-stack-button") { shot("71-over-kit"); if tap("Edit lane 3") { shot("72-over-kit-lane-3") } }
            laneTab("Velocity"); shot("73-velocity-tab"); if tap("Drum walk") { shot("74-over-velocity") }
            laneTab("Gate"); if tap("Kit gate walk") { shot("75-over-gate"); if tap("Edit lane 4") { shot("76-over-gate-lane-4") } }
            tap("Edit lane 2"); tap("Play"); Thread.sleep(forTimeInterval: 2.3)
            if tap("Drum gate walk") { shot("77-playing-over-gate", still: false) }
            laneTab("Velocity"); if tap("Drum walk") { shot("78-playing-over-velocity", still: false) }
            laneTab("Kit"); if id("over-stack-button") { shot("80-playing-over-kit", still: false) }
            tap("Stop"); return
        }
        launch(); XCUIDevice.shared.orientation = side ? .landscapeLeft : .portrait; guard tap("Edit lane 2") else { return }
        if id("lane-Riff") { shot("70-riff-tab"); if id("over-riff-button") { shot("71-over-riff") } }
        if id("lane-Stack") { shot("72-stack-tab"); if id("over-stack-button") { shot("73-over-stack") } }
        if id("lane-Velocity"), tap("Riff walk") { shot("74-over-velocity") }
        if id("lane-Gate"), tap("Stack gate walk") { shot("75-over-gate"); if tap("Edit lane 4") { shot("76-over-gate-lane-4") } }
        tap("Edit lane 2"); tap("Play"); Thread.sleep(forTimeInterval: 2.3)
        if tap("Riff gate walk") { shot("77-playing-over-gate", still: false) }
        if id("lane-Velocity"), tap("Riff walk") { shot("78-playing-over-velocity", still: false) }
        if id("lane-Riff"), id("over-riff-button") { shot("79-playing-over-riff", still: false) }
        if id("lane-Stack"), id("over-stack-button") { shot("80-playing-over-stack", still: false) }
        tap("Stop")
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
            try? folder.addOther(names[2], from: names[0], mode: "DRUM"); tap("Close presets"); tap("Presets"); Thread.sleep(forTimeInterval: 0.6)
            for _ in 0..<12 { app.descendants(matching: .any)["Presets"].firstMatch.exists ? app.scrollViews.firstMatch.swipeUp(velocity: .fast) : () }
            shot("57-load-a-drum-preset"); folder.clear(names)
        } else { missing.append("LOAD's folder") }
    }

    /// The states the other parts don't pass through: RESETS with a value strip open, a lane with no input, a long key name, and the two alerts for DRUM.
    private func rest() {
        launch(); tap("Edit lane 3"); laneTab("Resets")
        if tap("Reset rhythm", starts: true), tap("Every ", starts: true) { shot("60-resets-strip"); tap("Every ", starts: true) }
        if tap("Reset melody", starts: true), tap("Every ", starts: true) { shot("61-resets-both-strip") }
        app.terminate(); launch(); tap("Edit lane 2"); laneTab("Pool")
        for s in ["MIDI in", "Chords", "Key"] { let e = app.descendants(matching: .any)["\(s), lane 2"].firstMatch; if e.exists, e.value as? String == "on" { e.tap(); Thread.sleep(forTimeInterval: 0.35) } }
        shot("62-no-input")
        if tap("Harmony") { tap("Key"); tap("G♯", starts: true); tap("CHROMATIC"); tap("Close harmony"); shot("63-long-key") }
        guard let session = try? MiniSessionFile(), let folder = try? MiniPresetFolder() else { missing.append("the app's files"); return }
        launch(); app.descendants(matching: .any)["Play riff, lane 1"].firstMatch.tap(); Thread.sleep(forTimeInterval: 4); app.terminate()        // the app writes its session every 3 s
        do { try session.makeOther("DRUM") } catch { missing.append("a DRUM session (\(error))"); return }
        launch(fresh: false); if app.alerts.firstMatch.waitForExistence(timeout: 6) { shot("64-drum-session"); app.alerts.buttons.firstMatch.tap() } else { missing.append("the alert for a DRUM session") }
        let kit = "Kit for the roof"; try? FileManager.default.createDirectory(at: folder.url, withIntermediateDirectories: true); try? session.document?.write(to: folder.file(kit)); defer { folder.clear([kit]) }
        app.terminate(); launch(["--undo-probe"]); post("hostUserPreset")
        if app.alerts.firstMatch.waitForExistence(timeout: 6) { shot("65-drum-preset"); app.alerts.buttons.firstMatch.tap() } else { missing.append("the alert for a DRUM preset") }
    }

    /// What a resting finger shows, playing: a ribbon, the rails, a STACK cell, solo on a PLAY button and on a master. Then TOUCH MARKS (§8.5).
    private func held() {
        launch(["--autoplay"]); Thread.sleep(forTimeInterval: 2)
        hold("Rank 8", "70-held-ribbon"); hold("Rank 1", "70-held-rails", below: 34)
        if tap("Stack") { hold("Lane 1, rank 1,", "71-held-stack-cell", starts: true) }
        hold("Play riff, lane 2", "72-solo-lane-2-riff"); hold("Play stack, all lanes", "73-solo-all-stacks")
        app.terminate(); launch(["-fourfold.touchMarks", "YES"]); hold("Out", "74-touch-marks")
    }

    /// FIVE ON EIGHT (the probe loads it as a host's preset menu does), playing, and a lane open while playing.
    private func music() {
        launch(["--undo-probe"])
        post("hostLoadPreset")
        Thread.sleep(forTimeInterval: 1.5); tap("Play"); Thread.sleep(forTimeInterval: 2.6)
        for g in ["Riff", "Stack", "Velocity and gate", "Out"] { if tap(g) { Thread.sleep(forTimeInterval: 0.5); shot("40-music-\(g.lowercased().replacingOccurrences(of: " ", with: "-"))", still: false) } }
        for (lane, t) in [(1, "Pool"), (2, "Riff"), (3, "Stack")] { tap("Edit lane \(lane)"); laneTab(t); Thread.sleep(forTimeInterval: 0.5); shot("41-music-lane\(lane)-\(t.lowercased())", still: false) }
        tap("Stop"); app.terminate()
        launch(); tap("Edit lane 2"); laneTab("Euclid"); tap("Play"); Thread.sleep(forTimeInterval: 2.3); shot("25-playing-lane2", still: false); tap("Stop")
    }
}
