//  FourfoldScreenshotTests.swift
//  UI tests of the REAL standalone app in the iOS simulator (2026-10-24; Scripts/fourfold-harness/screenshots.sh). The page had no test reach before: it only existed inside an AUv3 extension. These tests launch the app, rotate the iPad
//  through all four orientations and attach a screenshot of each, so layout, clipping and legibility can be LOOKED AT on every iPad size the simulator offers. They do not judge the pictures — a person (or Claude) reads them.

import XCTest

final class FourfoldScreenshotTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func attach(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name; a.lifetime = .keepAlways; add(a)
    }

    /// REEL LOOPS (2026-12-23; REEL PAGE, 2026-12-24): the count on the status tile, the first loop playing, FOLLOW further on, a kept section on the strip, toggles on, both ways up, dark and light, and in the size a host is asked for.
    func testTheReel() {
        for (tag, args) in [("dark", ["-fourfold.appearance", "0"]), ("light", ["-fourfold.appearance", "1"])] {
            XCUIDevice.shared.orientation = .portrait
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"] + args; app.launch()
            Thread.sleep(forTimeInterval: 44)
            let reel = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reel")).element(boundBy: 0)
            guard reel.waitForExistence(timeout: 6) else { XCTFail("the reel header button was not found"); return }
            reel.tap(); Thread.sleep(forTimeInterval: 0.8)
            attach("reel-\(tag)-1-counting")
            Thread.sleep(forTimeInterval: 6)
            attach("reel-\(tag)-2-first-loop")
            app.buttons["Export output A"].tap(); app.buttons["Export output D"].tap()
            app.buttons["Next loop"].tap(); app.buttons["Nudge the loop on one bar"].tap()
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Keep bars")).element(boundBy: 0).tap()
            app.buttons["Follow"].tap(); Thread.sleep(forTimeInterval: 1)
            attach("reel-\(tag)-3-follow")
            XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 1.5)
            attach("reel-\(tag)-4-wide")
            app.buttons["Halve the loop"].tap(); app.buttons["Loop"].tap(); Thread.sleep(forTimeInterval: 2.5)
            attach("reel-\(tag)-5-halved")
            app.terminate()
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        for size in ["760x480", "480x700", "340x700"] {
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay", "--window-size=" + size]; app.launch(); Thread.sleep(forTimeInterval: 14)
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Reel")).element(boundBy: 0).tap(); Thread.sleep(forTimeInterval: 7); attach("reel-window-" + size); app.terminate()
        }
        XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 1)
    }

    /// RESTART UNITS (2026-11-04); RESTARTS EDITOR V2 (2026-11-06): the restart tiles and editor — free, then set with a RIFF rhythm of its own lane, a PASS source of another lane, a melody HIT chain with WITH RHYTHM — in portrait and landscape,
    /// playing. (Not run this session — no iOS simulator runtime; the labels/flow match the V2 design.)
    func testTheRestartTilesAndEditor() {
        let device = XCUIDevice.shared
        func any(_ e: XCUIElement, _ label: String) -> XCUIElement { e.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch }
        for (tag, o) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
            device.orientation = o
            Thread.sleep(forTimeInterval: 2)
            attach("11-restart-\(tag)-1-tiles-free")
            let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Rhythm restarts")).element(boundBy: 0)
            XCTAssertTrue(tile.waitForExistence(timeout: 5), "the restart tile (\(tag))")
            tile.tap(); Thread.sleep(forTimeInterval: 1)
            let editor = app.descendants(matching: .any)["Restarts for lane 1"]
            attach("11-restart-\(tag)-2-editor-free")
            XCTAssertTrue(editor.exists, "the editor opened (\(tag))")
            if editor.exists {
                any(editor, "Count riffs").tap()   // §3: wakes the RHYTHM chain (RIFF of its own lane), appending a 1
                any(editor, "Rhythm link 1, 1 riff").tap()   // steps the count chip
                any(editor, "Count hits").tap()   // wakes the MELODY chain (HIT)
                any(editor, "Melody restarts with the rhythm, off").tap()
                Thread.sleep(forTimeInterval: 1.2)
                attach("11-restart-\(tag)-3-editor-set")
                editor.buttons.matching(NSPredicate(format: "label == %@", "Count passes")).element(boundBy: 0).tap()
                editor.buttons.matching(NSPredicate(format: "label == %@", "Lane 2")).element(boundBy: 0).tap()
                Thread.sleep(forTimeInterval: 0.8)
                attach("11-restart-\(tag)-4-editor-pass-of-lane-2")
                editor.buttons["Close restarts"].tap()
            }
            Thread.sleep(forTimeInterval: 1.2)
            attach("11-restart-\(tag)-5-tiles-set")
            app.terminate()
        }
        device.orientation = .portrait
    }

    /// RESTART UNITS FIX 1 (2026-11-04): WITH RHYTHM switched on while the RHYTHM restart is off — lane 1's MELODY tile reads RHYTHM with the link glyph, runs its outer fill to the lane's next loop and dashes the riff notes a pass will not reach.
    func testTheWithRhythmTileWithTheRhythmOff() {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 2)
        attach("12-withrhythm-1-before")
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Rhythm restarts")).element(boundBy: 0)
        XCTAssertTrue(tile.waitForExistence(timeout: 5), "the restart tile")
        tile.tap(); Thread.sleep(forTimeInterval: 1)
        let editor = app.descendants(matching: .any)["Restarts for lane 1"]
        XCTAssertTrue(editor.exists, "the editor opened")
        let w = editor.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Melody restarts with the rhythm, off")).firstMatch
        XCTAssertTrue(w.waitForExistence(timeout: 3), "the link row"); w.tap()
        Thread.sleep(forTimeInterval: 0.8)
        attach("12-withrhythm-2-editor")
        editor.buttons["Close restarts"].tap()
        Thread.sleep(forTimeInterval: 2.5)
        attach("12-withrhythm-3-tiles")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Melody restarts with the rhythm")).element(boundBy: 0).exists, "the melody tile now reads 'with the rhythm'")
    }

    /// The page, playing, in each orientation (the page lays itself out from its size; every orientation the app declares is exercised).
    func testThePageInEveryOrientation() {
        let app = XCUIApplication()
        app.launchArguments = ["--fresh", "--autoplay"]
        app.launch()
        let device = XCUIDevice.shared
        for (name, o) in [("1-portrait", UIDeviceOrientation.portrait), ("2-landscape-left", .landscapeLeft), ("3-portrait-upside-down", .portraitUpsideDown), ("4-landscape-right", .landscapeRight)] {
            device.orientation = o
            Thread.sleep(forTimeInterval: 2.5)   // let the layout settle and a few steps play
            attach(name)
        }
        device.orientation = .portrait
    }

    /// COMPACT LAYOUT (2026-11-26): the Compact size class forced on (the dev toggle `fourfold.compactMode` = ALWAYS; Compact is
    /// OFF by default and dev-only), so the layout renders at 1× on the full iPad — the four chip-led lane strips, the selected
    /// lane's card, and the right 6-tab panel. Captures EUCLID, a lane switch, a right-column emitter tab (MUTE) and the dense MODE tab.
    func testTheCompactLayout() {
        let app = XCUIApplication()
        app.launchArguments = ["--fresh", "--autoplay", "-fourfold.compactMode", "always"]
        app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2.5)
        attach("10-compact-1-euclid")
        let lane2 = app.buttons.matching(NSPredicate(format: "label == %@", "Lane 2")).element(boundBy: 0)
        if lane2.waitForExistence(timeout: 3) { lane2.tap(); Thread.sleep(forTimeInterval: 1) }
        attach("10-compact-2-lane-2")
        let out = app.buttons.matching(NSPredicate(format: "label == %@", "OUT")).element(boundBy: 0)
        if out.waitForExistence(timeout: 2) { out.tap(); Thread.sleep(forTimeInterval: 1) }
        attach("10-compact-3-right-out")
        let mode = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Pool, ")).element(boundBy: 0)
        if mode.waitForExistence(timeout: 2) { mode.tap(); Thread.sleep(forTimeInterval: 1) }
        attach("10-compact-4-mode-tab")
        XCUIDevice.shared.orientation = .portrait
    }

    /// Every tab, popup and sheet the page can show, in the orientation the device is in (portrait): the pictures the audits' findings (truncated captions, cramped sheets) are judged against.
    func testEveryTabPopupAndSheet() {
        XCUIDevice.shared.orientation = .portrait
        let screens: [(String, (XCUIApplication) -> Void)] = [
            ("5-mix", { _ in }), ("5-out", { $0.buttons["Out"].tap() }),
            ("5-lane-riff", { $0.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Riff, '")).element(boundBy: 0).tap() }),
            ("5-lane-notes", { $0.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Notes'")).element(boundBy: 0).tap() }),
            // ANSWER tab removed (Paul 2026-11-25): no "5-lane-listen" capture.
            ("5-presets", { $0.buttons["Presets"].tap() }), ("5-harmony", { $0.buttons["Harmony"].tap() }), ("5-swing", { $0.buttons["Swing, straight"].tap() }),
            ("5-settings-midi-in", { $0.buttons["Settings"].tap() }),
            ("5-settings-ports", { $0.buttons["Settings"].tap(); $0.buttons["PORTS"].tap() }),
            ("5-settings-clock", { $0.buttons["Settings"].tap(); $0.buttons["CLOCK"].tap() }),
        ]
        for (name, open) in screens {
            let app = XCUIApplication(); app.launchArguments = ["--fresh"]; app.launch()
            Thread.sleep(forTimeInterval: 1.2)
            open(app); Thread.sleep(forTimeInterval: 1)
            attach(name)
            app.terminate()
        }
    }

    // HOCKET RETIRED (2026-11-17, Paul: "I now achieve the same thing with ALT"): the four screenshot flows for the HOCKET
    // pop-up and its glyph states are removed — there is no button to open it. The pure/engine hocket code stays compiled.

    // ANSWER tab REMOVED from the strip (Paul 2026-11-25): the ANSWER screenshot flow (testTheAnswerAndPoolTabs)
    // is gone — there is no tab to open. The LANE MODE (ex-INPUTS) tab pictures are in testTheInputsTab below.

    /// INPUTS (ferry 2026-11-06; the tab is LANE MODE since 2026-11-25): the tab (NOW with its source pips, SOURCES, MIDI, CANON), a lane's MIDI mode switched through ADD · REPLACE · ROOT, a source chip off (the MIDI row dims), the NOTES keys as rank chips and the riff grid's label chips — landscape and portrait.
    func testTheInputsTab() {
        for (tag, o) in [("land", UIDeviceOrientation.landscapeLeft), ("port", .portrait)] {
            XCUIDevice.shared.orientation = o
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
            Thread.sleep(forTimeInterval: 2)
            func tap(_ label: String) { let e = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch; if e.waitForExistence(timeout: 3) { e.tap(); Thread.sleep(forTimeInterval: 0.5) } }
            func tapPrefix(_ p: String) { let e = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", p)).firstMatch; if e.waitForExistence(timeout: 3) { e.tap(); Thread.sleep(forTimeInterval: 0.5) } }
            tapPrefix("Pool, "); Thread.sleep(forTimeInterval: 1); attach("12-inputs-\(tag)-0-bare")
            tap("Chords 2, lane 1"); tap("Chords 2, lane 3"); tap("Chords 1, lane 3"); Thread.sleep(forTimeInterval: 0.6); attach("12-inputs-\(tag)-0b-chord-grids")   // TWO CHORD GRIDS: lane 1 on CHORD 2; lane 3 to CHORD 2 and back to CHORD 1 (the default)
            tap("Replace, lane 1"); tap("Root, lane 2"); tap("Replace, lane 3"); tap("Root, lane 3"); Thread.sleep(forTimeInterval: 0.8); attach("12-inputs-\(tag)-1-midi-modes")
            tap("MIDI in, lane 4"); tap("Key, lane 2"); Thread.sleep(forTimeInterval: 1); attach("12-inputs-\(tag)-2-midi-chip-off-dims-the-row")
            tapPrefix("Stack, "); Thread.sleep(forTimeInterval: 1); attach("12-inputs-\(tag)-3-notes-keys")
            tap("Notes shown for"); Thread.sleep(forTimeInterval: 0.8); attach("12-inputs-\(tag)-4-grid-lane2")
        }
        XCUIDevice.shared.orientation = .portrait
    }

    /// TAB STRIP (2026-10-29): the one strip above the lane cards on each tab (the glyph clusters, the selected segment), then random mode and lock mode with their faces at the shorter cards — landscape.
    func testTheLaneStripAndTheModes() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        Thread.sleep(forTimeInterval: 2)
        func step(_ el: XCUIElement) { if el.waitForExistence(timeout: 3) { el.tap() } }
        attach("9-strip-1-rhythm")
        step(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Riff, '")).firstMatch); Thread.sleep(forTimeInterval: 1); attach("9-strip-2-riff")
        step(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Notes, '")).firstMatch); Thread.sleep(forTimeInterval: 1); attach("9-strip-3-notes")
        // ANSWER tab removed (Paul 2026-11-25): no "9-strip-4-listen" capture.
        // MIX has no tab (Paul 2026-12-24): no "9-strip-5-mix" capture.
        step(app.buttons["Euclid"]); Thread.sleep(forTimeInterval: 1.2)
        step(app.buttons["Random mode"]); Thread.sleep(forTimeInterval: 1); attach("9-strip-6-random-mode")
        step(app.buttons["Random mode"]); Thread.sleep(forTimeInterval: 0.6)
        step(app.switches["Lock mode"]); Thread.sleep(forTimeInterval: 1); attach("9-strip-7-lock-mode")
        step(app.switches["Lock mode"]); Thread.sleep(forTimeInterval: 0.6)
        attach("9-strip-8-back-on-rhythm")
    }

    /// RIFF v2 (2026-11-05): the regrouped RIFF tab — the wide riff toggle with the arrow directions under it, the MOVE and NOTES bands, FLIP NOTES — in both orientations, with a direction, HIT|STEP and FLIP NOTES exercised.
    func testTheRiffTabRegroup() {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        func step(_ el: XCUIElement) { if el.waitForExistence(timeout: 3) { el.tap() } }
        func toRiff() { step(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Riff, '")).firstMatch) }
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        toRiff(); Thread.sleep(forTimeInterval: 1.2)
        attach("10-riff-1-landscape")
        // exercise a lane: pick a direction (ping-pong), flip notes, switch HIT -> STEP — so the selected looks show
        step(app.buttons["Ping-pong"].firstMatch); step(app.buttons["Flip notes"].firstMatch); step(app.buttons["Advance by steps"].firstMatch)
        Thread.sleep(forTimeInterval: 1)
        attach("10-riff-2-landscape-selected")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 2)
        toRiff(); Thread.sleep(forTimeInterval: 1.2)
        attach("10-riff-3-portrait")
    }

    /// DRUM VELOCITY TAB (2026-12-08): a DRUM lane's VELOCITY tab — the two blocks, then the DRUM grid open, then the KIT grid, landscape and portrait.
    func testTheDrumVelocityTab() {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        func step(_ el: XCUIElement) { if el.waitForExistence(timeout: 3) { el.tap() } }
        func toVel() {
            let v = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Velocity, ' OR label BEGINSWITH 'Riff, '")).firstMatch
            step(v)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        let mode = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        let drum = mode.waitForExistence(timeout: 3) ? mode.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch
        step(drum); Thread.sleep(forTimeInterval: 1.5)
        toVel(); Thread.sleep(forTimeInterval: 1.5)
        attach("20-drumvel-1-blocks-landscape")
        step(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Drum riff'")).firstMatch); Thread.sleep(forTimeInterval: 1.2)
        attach("20-drumvel-2-drum-grid-landscape")
        step(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Kit riff'")).firstMatch); Thread.sleep(forTimeInterval: 1.2)
        attach("20-drumvel-3-kit-grid-landscape")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 2)
        attach("20-drumvel-4-kit-grid-portrait")
        step(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Kit riff'")).firstMatch); Thread.sleep(forTimeInterval: 1.2)
        attach("20-drumvel-5-blocks-portrait")
    }

    /// DRUM CARD TWEAKS (Paul 2026-12-12): the KIT tab's DRUM card — the main drum's number and name on one line, DRUM OUT / KIT OUT with the
    /// bigger tokens — then lane 2's DRUM template list (ALL NOTES pinned first), landscape and portrait.
    func testTheDrumKitCard() {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        func find(_ format: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch }
        func step(_ el: XCUIElement) { if el.waitForExistence(timeout: 3) { el.tap() } }
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        let mode = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        let drum = mode.waitForExistence(timeout: 3) ? mode.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch
        step(drum); Thread.sleep(forTimeInterval: 1.5)
        step(find("label == 'Kit' OR label BEGINSWITH 'Kit, all' OR label BEGINSWITH 'Kit, lane'")); Thread.sleep(forTimeInterval: 1.5)   // the strip's KIT tab
        attach("22-drumkit-1-card-landscape")
        let templates = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Drum template'"))
        if templates.count > 1 { step(templates.element(boundBy: 1)) } else { step(templates.firstMatch) }
        Thread.sleep(forTimeInterval: 1.0)
        attach("22-drumkit-2-template-list-landscape")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 2)
        attach("22-drumkit-3-template-list-portrait")
    }

    /// FILL POOL (2026-12-12): a DRUM lane's FILL tab — the POOL tile (button + four slot tiles) and LAND on row 3, BREAK across column 4, the
    /// six-row bar cells — then a slot switched off, then the POOL pop-up (a row moved to DRUM, a note stepped), landscape and portrait.
    func testTheDrumFillTabAndThePoolPopup() {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        func find(_ format: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch }
        func step(_ el: XCUIElement) { if el.waitForExistence(timeout: 3) { el.tap() } }
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        let mode = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        let drum = mode.waitForExistence(timeout: 3) ? mode.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch
        step(drum); Thread.sleep(forTimeInterval: 1.5)
        step(find("label == 'Fill' OR label BEGINSWITH 'Fill, all' OR label BEGINSWITH 'Fill, lane'")); Thread.sleep(forTimeInterval: 1.5)   // the strip's FILL tab
        attach("21-fillpool-1-tab-landscape")
        step(find("label == 'Fill, off'"))   // FILL on
        // FILL TWO (2026-12-20): the cells speak their fill and bar ("Fill 1, bar 2, off"); the per-fill controls speak the fill they show ("Fill 1 land…")
        step(find("label BEGINSWITH 'Fill 1, bar 2,'")); step(find("label BEGINSWITH 'Fill 1, bar 4,'")); step(find("label BEGINSWITH 'Fill 2, bar 4,'")); step(find("label BEGINSWITH 'Fill 2, bar 7,'"))
        step(find("label == 'Edit fill 1'"))   // FILL TWO · AMENDMENT 1 §4: the row 2 taps made fill 2 the edited fill; the picture shows fill 1's LAND and slot 3
        step(find("label BEGINSWITH 'Fill 1 land'"))
        step(find("label BEGINSWITH 'Fill 1 drum 3'")); Thread.sleep(forTimeInterval: 1.2)
        attach("21-fillpool-2-bars-lit-slot-3-off-land-on-landscape")
        step(find("label == 'Fill pool'")); Thread.sleep(forTimeInterval: 1.2)
        attach("21-fillpool-3-popup-landscape")
        step(find("label == 'Fill drum 2 source'").descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch)
        step(find("label == 'Fill drum 1 up'")); step(find("label == 'Fill drum 1 up'")); Thread.sleep(forTimeInterval: 1.0)
        attach("21-fillpool-4-popup-edited-landscape")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 2)
        attach("21-fillpool-5-popup-portrait")
        step(find("label == 'Close'")); Thread.sleep(forTimeInterval: 1.0)
        attach("21-fillpool-6-tab-portrait")
    }

    /// CHORD CANON (2026-10-31): the LISTEN tab's CANON row in landscape (the card is shorter there than in portrait) and the debug-only CANON ENTRY control on the settings sheet's CLOCK tab.
    func testTheCanonRowAndTheEntrySetting() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication(); app.launchArguments = ["--fresh"]; app.launch()
        Thread.sleep(forTimeInterval: 2)
        func step(_ el: XCUIElement) { if el.waitForExistence(timeout: 3) { el.tap() } }
        step(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Lane Mode, '")).firstMatch); Thread.sleep(forTimeInterval: 1); attach("10-canon-row-landscape")   // ANSWER ferry: CANON lives on the INPUTS tab (the POOL tab renamed)
        if let delay = Optional(app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Canon delay, lane 1")).firstMatch), delay.waitForExistence(timeout: 3) {
            delay.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap(); Thread.sleep(forTimeInterval: 1); attach("10-canon-row-landscape-delay-set")
        }
        step(app.buttons["Settings"]); step(app.buttons["CLOCK"]); Thread.sleep(forTimeInterval: 1); attach("10-canon-entry-clock-tab")
        XCUIDevice.shared.orientation = .portrait
    }

    /// MIX ROWS (2026-11-03): the MIX panel (the strip's MIX segment — four lane bands and the A–D emitters), playing, in every orientation — the picture the ferry's §13 acceptance is judged against — then with lane 1's riff also routed
    /// to C, its OCT moved and lane 1's notes off, then back on the cards.
    func testTheMixPanel() throws {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        let device = XCUIDevice.shared
        device.orientation = .portrait
        Thread.sleep(forTimeInterval: 1.5)
        try app.openMix()
        for (name, o) in [("9-mix-1-portrait", UIDeviceOrientation.portrait), ("9-mix-2-landscape-left", .landscapeLeft), ("9-mix-3-portrait-upside-down", .portraitUpsideDown), ("9-mix-4-landscape-right", .landscapeRight)] {
            device.orientation = o
            Thread.sleep(forTimeInterval: 3)
            attach(name)
        }
        device.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 1.5)
        let outs = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Riff to C, off'"))      // route lane 1's riff to C as well: a second line to C
        if outs.count > 0 { outs.element(boundBy: 0).tap() }
        let oct = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Riff octave'"))
        if oct.count > 0 { oct.element(boundBy: 0).swipeUp() }
        let notesToggle = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Notes, on'"))
        if notesToggle.count > 0 { notesToggle.element(boundBy: 0).tap() }
        Thread.sleep(forTimeInterval: 2)
        attach("9-mix-5-routed-shaped-and-off")
        // a LOCKED lane: lock mode on, lock lane 1, lock mode off — the MIX panel returns with the badge (24 pt) before lane 1's SOLO and its strip shortened
        let lockSwitch = app.switches["Lock mode"]
        if lockSwitch.waitForExistence(timeout: 3) {
            lockSwitch.tap(); Thread.sleep(forTimeInterval: 0.8)
            let lane1 = app.els(prefix: "Lock lane 1").firstMatch
            if lane1.waitForExistence(timeout: 3) { lane1.tap(); Thread.sleep(forTimeInterval: 0.5) }
            lockSwitch.tap(); Thread.sleep(forTimeInterval: 1.2)
            attach("9-mix-5b-locked-lane")
        }
        app.buttons["Euclid"].tap(); Thread.sleep(forTimeInterval: 1.5)
        attach("9-mix-6-back-to-the-cards")
    }

    /// MIX v2 (2026-11-05): a part solo latched (lane 2's riff — every other part dims and goes silent, lane 2's notes dims too), and the dev OUTLINE toggles.
    func testTheMixV2PartSoloAndOutlineToggles() throws {
        for (tag, extra) in [("solo", [String]()), ("outline", ["-fourfold.mixToggleMode", "OUTLINE"])] {
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"] + extra; app.launch()
            XCUIDevice.shared.orientation = .landscapeLeft
            Thread.sleep(forTimeInterval: 2)
            try app.openMix()
            if tag == "solo" {
                let s = app.switches["Solo riff, lane 2"]
                if s.waitForExistence(timeout: 3) { s.tap() }
            }
            Thread.sleep(forTimeInterval: 2.5)
            attach("9-mixv2-\(tag)-land-")
            app.terminate()
        }
    }

    /// ONE SOLO (2026-11-05): lane 2's riff soloed on MIX alone → on the RHYTHM tab lane 2's SOLO is half-lit; lane 3 fully soloed from the cards beside it for comparison.
    func testTheHalfLitLaneSolo() throws {
        let app = XCUIApplication(); app.launchArguments = ["--fresh"]; app.launch()
        XCUIDevice.shared.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 2)
        try app.openMix()
        let s = app.switches["Solo riff, lane 2"]
        if s.waitForExistence(timeout: 3) { s.tap() }
        Thread.sleep(forTimeInterval: 0.8)
        app.buttons["Euclid"].tap()
        Thread.sleep(forTimeInterval: 1.2)
        let l3 = app.switches["Solo lane 3"]
        if l3.waitForExistence(timeout: 3) { l3.tap() }
        Thread.sleep(forTimeInterval: 1)
        attach("9-solo-halflit-land-")
        app.terminate()
    }

    /// RATCH tab ferry (2026-10-28): the tab as it opens (every emitter off), then with A at 16 / 16 / ×4 (every slot four bars) and B at CHANCE 50 — playing, in both orientations — so the strips, bars and cells can be looked at.
    func testTheRatchTab() {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        let device = XCUIDevice.shared
        device.orientation = .portrait
        Thread.sleep(forTimeInterval: 1.5)
        let tab = app.buttons["Ratchet"]
        if tab.waitForExistence(timeout: 5) { tab.tap() }
        Thread.sleep(forTimeInterval: 1.5)
        attach("9-ratch-1-portrait-off")
        func drag(_ label: String, by dy: CGFloat) {
            let cell = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label)).element(boundBy: 0)
            guard cell.exists else { return }
            let p = cell.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            p.press(forDuration: 0.05, thenDragTo: p.withOffset(CGVector(dx: 0, dy: dy)))
        }
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Ratchet on emitter A")).element(boundBy: 0).tap()
        drag("Emitter A steps ", by: -90); drag("Emitter A hits ", by: -140); drag("Emitter A strikes ", by: -40)
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Ratchet on emitter B")).element(boundBy: 0).tap()
        drag("Emitter B chance ", by: 15)
        Thread.sleep(forTimeInterval: 2)
        attach("9-ratch-2-portrait-a-16-16-x4")   // RATCH EXPAND (2026-11-04): the collapsed card now shows STEPS·HITS·OFFSET·STRIKES + a config button
        device.orientation = .landscapeLeft
        Thread.sleep(forTimeInterval: 3)
        attach("9-ratch-3-landscape-a-16-16-x4")
        // RATCH EXPAND §5: open emitter A's config and step through the STRIKES modes + GAP, in landscape (the expanded view fills the panel)
        func tapExact(_ label: String) {
            let e = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).element(boundBy: 0)
            if e.waitForExistence(timeout: 2) { e.tap() }
        }
        tapExact("Configure emitter A"); Thread.sleep(forTimeInterval: 1.2)
        attach("9-ratch-5-landscape-expanded-fix")
        tapExact("Strikes mode RANGE"); Thread.sleep(forTimeInterval: 0.8)
        attach("9-ratch-6-landscape-expanded-range")
        tapExact("Strikes mode HIT"); Thread.sleep(forTimeInterval: 0.8)
        attach("9-ratch-7-landscape-expanded-hit")
        tapExact("Strike gap 1/16"); Thread.sleep(forTimeInterval: 0.8)
        attach("9-ratch-8-landscape-expanded-hit-gap16")
        tapExact("Configure emitter A"); Thread.sleep(forTimeInterval: 1.0)   // the collapse button (open) — back to the four cards
        device.orientation = .portraitUpsideDown
        Thread.sleep(forTimeInterval: 2.5)
        attach("9-ratch-9-portrait-upside-down")
        device.orientation = .portrait
    }

    /// The home screen with the app's icon on it (the icon at its real on-screen size), before and after paging.
    func testTheIconOnTheHomeScreen() {
        let app = XCUIApplication(); app.launchArguments = ["--fresh"]; app.launch()
        XCUIDevice.shared.orientation = .portrait
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.5)
        attach("home-screen-page-1")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.swipeLeft(); Thread.sleep(forTimeInterval: 1)
        attach("home-screen-page-2")
    }

    /// HARMONY (ferry 2026-11-06): the page over the lane cards, opened from the header button — the key (title, root keys, scales), both grids, a summary pill's popover, the CHORDS · COLOUR switch, the PICK editor — in portrait and
    /// landscape, playing, so the proportions, the pills and the popovers can be LOOKED AT.
    /// STACK GRID (2026-11-08): the riff panel's STACK view — a few cells lit on different lanes, then the NOTES tab ("STACK" in the strip) showing the same keys lit.
    func testTheStackGrid() {
        let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
        Thread.sleep(forTimeInterval: 1)
        app.buttons["Stack"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.8)
        attach("13-stack-grid-1-off")
        for label in ["Lane 1, rank 3,", "Lane 1, top,", "Lane 2, rank 5,", "Lane 3, rank 1,", "Lane 4, rank 8,"] { app.els(prefix: label).firstMatch.tap(); Thread.sleep(forTimeInterval: 0.2) }
        Thread.sleep(forTimeInterval: 0.6); attach("13-stack-grid-2-lit")
        app.els(prefix: "Stack, ").firstMatch.tap(); Thread.sleep(forTimeInterval: 1); attach("13-stack-grid-3-notes-tab")
    }

    /// CC tab, rewritten 2026-12-29 for the page as CC PARTS left it and for its amendment 1 §1.2: every slot's trace is the bar that is playing, on the rows and on a slot's page, a slot of the old order (one whose FROM
    /// and VALUE store neither a part nor VEL / GATE) included; stopped, it is the first bar and nothing moves. The pictures are to be LOOKED AT: the rows off and with two slots on, stopped; a slot's page stopped and
    /// playing, under HITS, RIFF, PING and CLIMB, in one bar and the next; then the same slot on lane 1's STACK (the new order) and the rows again. What it judges itself: every control it names is there, and the
    /// stopped trace is the same picture two and a half seconds later. (Until this rewrite it asked for the page of 8 November: "Emitter A", "Value RIFF", "To NEXT".)
    func testTheCCTrace() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication(); app.launchArguments = ["--fresh"]; app.launch()
        Thread.sleep(forTimeInterval: 1)
        func need(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
            if e.waitForExistence(timeout: 4) { return true }
            XCTFail("not found: \(what)", file: file, line: line); return false
        }
        func slot(_ output: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Output \(output), CC ")).firstMatch }
        func value(_ word: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: "cc.value.\(word)").firstMatch }
        func trace() -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'From lane ' AND identifier != 'cc.from'")).firstMatch }
        func traceShot(_ name: String) -> Data {
            let shot = trace().screenshot(), a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a)
            return shot.pngRepresentation
        }
        guard need(app.buttons["C C emitters"].firstMatch, "the CC tab") else { return }
        app.buttons["C C emitters"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.8)
        guard need(slot("A"), "output A's first slot"), need(slot("B"), "output B's first slot") else { return }
        attach("15-cc-trace-1-rows-off-stopped")
        slot("A").tap(); slot("B").tap(); Thread.sleep(forTimeInterval: 0.8)
        attach("15-cc-trace-2-rows-two-on-stopped")
        // a slot's page, stopped: the first bar, and nothing moves
        slot("A").press(forDuration: 0.8)
        guard need(app.el("HIGH"), "the slot's page"), need(trace(), "its trace"), need(value("HITS"), "VALUE") else { return }
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "cc.from").firstMatch.label, "From lane 1 riff", "a slot of the old order: FROM is auto, lane 1's RIFF")
        attach("15-cc-trace-3-page-hits-stopped")
        let still1 = traceShot("15-cc-trace-3a-trace-stopped"); Thread.sleep(forTimeInterval: 2.5); let still2 = traceShot("15-cc-trace-3b-trace-stopped-later")
        XCTAssertEqual(still1, still2, "stopped: the trace is the first bar, and the same picture two and a half seconds on")
        // playing: each value's trace, two bars apart (120 BPM: a bar is two seconds)
        guard need(app.buttons["Play"].firstMatch, "Play") else { return }
        app.buttons["Play"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1.2)
        for word in ["HITS", "RIFF", "PING", "CLIMB"] {
            guard need(value(word), "VALUE \(word)") else { continue }
            value(word).tap(); Thread.sleep(forTimeInterval: 0.6)
            attach("15-cc-trace-4-page-\(word.lowercased())-playing")
            // (the next bar: a shot takes about a second, so a sleep of 1.5 lands in it. PING on a lane of three hits a bar is LOW HIGH LOW in one bar and HIGH LOW HIGH in the next.)
            _ = traceShot("15-cc-trace-4a-trace-\(word.lowercased())-a-bar"); Thread.sleep(forTimeInterval: 1.5); _ = traceShot("15-cc-trace-4b-trace-\(word.lowercased())-the-next-bar")
        }
        // the same slot on lane 1's STACK: a slot of the new order, its own hits
        let from = app.descendants(matching: .any).matching(identifier: "cc.from").firstMatch
        from.tap()
        let stack = app.buttons.matching(NSPredicate(format: "label == %@", "Lane 1 stack")).firstMatch
        if need(stack, "the picker's tile for lane 1's stack") {
            attach("15-cc-trace-5-picker-playing")
            stack.tap(); Thread.sleep(forTimeInterval: 0.8)
            XCTAssertEqual(from.label, "From lane 1 stack")
            attach("15-cc-trace-6-page-stack-playing")
            _ = traceShot("15-cc-trace-6a-trace-stack-a-bar"); Thread.sleep(forTimeInterval: 1.5); _ = traceShot("15-cc-trace-6b-trace-stack-the-next-bar")
        }
        app.el("Back to CC").tap(); Thread.sleep(forTimeInterval: 1.2)
        attach("15-cc-trace-7-rows-playing"); Thread.sleep(forTimeInterval: 4); attach("15-cc-trace-8-rows-playing-two-bars-on")
        app.buttons["Stop"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1)
        attach("15-cc-trace-9-rows-stopped-again")
    }

    func testTheHarmonyPage() {
        let device = XCUIDevice.shared
        for (tag, o) in [("port", UIDeviceOrientation.portrait), ("land", .landscapeLeft)] {
            let app = XCUIApplication(); app.launchArguments = ["--fresh", "--autoplay"]; app.launch()
            device.orientation = o
            Thread.sleep(forTimeInterval: 2)
            func tap(_ label: String, in scope: XCUIElement? = nil, wait: TimeInterval = 3) -> Bool {
                let root = scope ?? app.descendants(matching: .alert)["Harmony"]
                let e = root.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
                guard e.waitForExistence(timeout: wait) else { return false }
                e.tap(); Thread.sleep(forTimeInterval: 0.6); return true
            }
            let header = app.buttons["Harmony"]
            guard header.waitForExistence(timeout: 5) else { attach("13-harmony-\(tag)-0-no-header-button"); continue }
            attach("13-harmony-\(tag)-0-closed")
            header.tap(); Thread.sleep(forTimeInterval: 1)
            let page = app.descendants(matching: .alert)["Harmony"]
            attach("13-harmony-\(tag)-1-opened")                                  // the key, both grids, PICK and MIDI IN
            if tap("Grid 1 timing") { attach("13-harmony-\(tag)-2-pill-popover") }  // ADVANCE (TIME) and RESTART (off)
            if tap("Advance by loop") { _ = tap("Restart"); Thread.sleep(forTimeInterval: 0.4); attach("13-harmony-\(tag)-3-advance-loop-restart-on") }
            if tap("Grid 2 timing") { attach("13-harmony-\(tag)-4-other-pill") }     // opens grid 2's popover instead; grid 1's pill now reads LOOP … RESTART
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap(); Thread.sleep(forTimeInterval: 0.6)   // outside the popover: closes it
            attach("13-harmony-\(tag)-5-popover-closed-pills")
            if tap("Colour rows") { attach("13-harmony-\(tag)-6-colour-rows") }
            _ = tap("Chord rows")
            if tap("D, in scale") { _ = tap("DORIAN"); attach("13-harmony-\(tag)-7-key-d-dorian") }
            if tap("Edit pick notes") { let editor = page.descendants(matching: .any)["Pick editor"]; _ = tap("E", in: editor); _ = tap("G", in: editor); attach("13-harmony-\(tag)-8-pick-editor") }
            if tap("Close harmony") { attach("13-harmony-\(tag)-9-closed-again") }
        }
    }
}
