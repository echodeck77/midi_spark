//  FourfoldShortDragUITests.swift — every value on the page that a finger drags, tried with a SHORT drag (Paul 2026-12-26: "Yes", to trying the page's other drags on iPadOS 17.5).
//  Before iPadOS 18 a tap that a view gets before its drag holds that drag back: it hears nothing for the first 45 points or so, and of a shorter drag nothing at all (a ratchet's value cells, 2026-12-26). Every other test drags far, and a
//  drag that is held back still ends where it should, so none of them can see it. Here each control gets a drag of 26 points on the screen and has to follow it: the document is another one afterwards. Where a touch alone already sets
//  something (a painted grid, a row of boxes), the drag has to leave another document than a tap at the same place does. A control that does not follow gets a drag three times as long, which tells a held-back drag from a control that was not found.
//  Made for the iPadOS 17.5 simulator, where the test tool crashes the app in a long test (`Docs/pending-tasks.md`): so every control has a test and a launch of its own, which also keeps what one touch leaves open (a picker, a page) away from the next.
//  Found with it: ALT's sliders, once they are on (their double tap had priority over the drag). Run it on a 17.5 simulator after any change to a gesture of the page: `xcrun simctl spawn <udid> launchctl setenv OS_ACTIVITY_MODE disable` after the boot helps the tool to last.
//  It has to pass on 18.6 and 26.5 as well. The controls and the way to each are `FourfoldTakenDragUITests`' and `FourfoldHeldCellUITests`'.

import XCTest

final class FourfoldShortDragUITests: XCTestCase {
    private var app: XCUIApplication!
    private var found: [String] = []
    /// Points on the screen. Under what a held-back drag waits for (45; and the page is drawn at about three quarters in portrait, so this is 35 of its own), and more than one step of every control (16 of the page's at the most).
    private static let short = 26.0

    override func setUp() { continueAfterFailure = true; XCUIDevice.shared.orientation = .portrait; found = [] }
    override func tearDown() { let line = "SHORTDRAG \(name) \(found.joined(separator: " | "))"; print(line); XCTContext.runActivity(named: line) { _ in } }

    // MARK: getting there

    private var probe: XCUIElement { app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch }
    private func all(_ format: String) -> XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: format)) }
    /// The first of that name that a finger can reach (each of the four lane cards has most of them); nil when there is none.
    private func reach(_ format: String) -> XCUIElement? {
        let q = all(format), first = q.firstMatch
        guard first.waitForExistence(timeout: 5) else { return nil }
        if first.isHittable { return first }
        for i in 1..<max(1, min(8, q.count)) { let e = q.element(boundBy: i); if e.isHittable { return e } }
        return first
    }
    private func tap(_ format: String) { if let e = reach(format) { e.tap() } else { XCTFail("nothing to tap: \(format)") }; Thread.sleep(forTimeInterval: 0.6) }
    private func laneTab(_ name: String) { tap("label == '\(name)' OR label BEGINSWITH '\(name), '") }
    private func drumMode() {
        let sw = app.descendants(matching: .any).matching(identifier: "Instrument mode").firstMatch
        (sw.waitForExistence(timeout: 3) ? sw.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum'")).firstMatch : app.buttons["Drum"].firstMatch).tap(); Thread.sleep(forTimeInterval: 1.2)
    }
    /// The page, its 4 Hz poll and the audio unit have all had their say: two equal readings.
    private func settled() -> UndoProbeReading {
        Thread.sleep(forTimeInterval: 0.45); var last = UndoProbeReading(value(probe))
        for _ in 0..<6 { Thread.sleep(forTimeInterval: 0.35); let now = UndoProbeReading(value(probe)); if now.raw == last.raw { break }; last = now }
        return last
    }

    // MARK: the question

    private enum Kind {
        /// The control hears the finger from the moment it lands: the drag alone has to change the document.
        case value
        /// A touch alone already sets something there, also one that ends without having moved: the drag has to leave another document than a tap at the same place.
        case paints
    }

    /// A drag of `dx`, `dy` points from a place on the control (as parts of its size), on a fresh page; `go` is the way to the control. `says`: what has to change, where the probe's snapshot does not hold it. `rest`: how long the finger lies there first.
    private func follows(_ what: String, more: [String] = [], _ go: () -> Void, _ on: String, at x: Double = 0.5, _ y: Double = 0.5, by dx: Double, _ dy: Double, _ kind: Kind = .value, rest: Double = 0.1, says: (() -> String)? = nil) {
        func once(_ act: (XCUICoordinate) -> Void) -> (was: String, now: String, steps: Int)? {
            app = XCUIApplication.fresh(["--undo-probe"] + more)
            guard probe.waitForExistence(timeout: 15) else { return nil }
            go()
            guard let e = reach(on) else { return nil }
            let a = settled(), was = says?() ?? a.snap
            act(e.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)))
            let b = settled()
            guard a.undo >= 0, b.undo >= 0 else { return nil }      // (the probe was gone: on iPadOS 17.5 the test tool can end the app)
            return (was, says?() ?? b.snap, b.undo - a.undo)
        }
        func tried(_ act: (XCUICoordinate) -> Void) -> (was: String, now: String, steps: Int)? { once(act) ?? once(act) }
        func stroke(_ k: Double) -> (XCUICoordinate) -> Void { { f in f.press(forDuration: rest, thenDragTo: f.withOffset(CGVector(dx: dx * k, dy: dy * k)), withVelocity: .slow, thenHoldForDuration: 0.1) } }
        func missing() { found.append("\(what): NOT FOUND"); XCTFail("\(what): not on the page (\(on))") }
        var tapped: String? = nil
        if kind == .paints { guard let t = tried({ $0.tap() }) else { return missing() }; tapped = t.now }
        guard let s = tried(stroke(1)) else { return missing() }
        if s.now != s.was, s.now != tapped {
            found.append("\(what): follows\(s.steps == 1 ? "" : " (\(s.steps) undo steps)")")
            if says == nil { XCTAssertEqual(s.steps, 1, "\(what): a short drag is ONE undo step") }
            return
        }
        let little = s.now == s.was ? "nothing" : "no more than a tap does"
        guard let l = tried(stroke(3)) else { return missing() }
        let far = l.now != l.was && l.now != tapped
        found.append("\(what): \(far ? "HELD BACK" : "NO ANSWER") (\(Int(max(abs(dx), abs(dy)))) points: \(little); \(Int(3 * max(abs(dx), abs(dy)))): \(far ? "follows" : (l.now == l.was ? "nothing" : "no more than a tap does")))")
        XCTFail(far ? "\(what) is HELD BACK: a drag of \(Int(max(abs(dx), abs(dy)))) points did \(little), one three times as long was followed"
                    : "\(what): a drag of \(Int(max(abs(dx), abs(dy)))) points did \(little), and so did one three times as long (\(on))")
    }

    // MARK: the controls, one to a test: on iPadOS 17.5 the test tool ends the app sooner the more a test asks of it

    private static let s = short
    private func euclid() { laneTab("Euclid") }
    private func ratch() { app.buttons["Ratchet"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); app.el("Ratchet on emitter A").tap(); Thread.sleep(forTimeInterval: 0.5) }
    private func ratchPage() { ratch(); app.el("Configure emitter A").tap(); Thread.sleep(forTimeInterval: 0.8) }
    private static let ccSlot = "label BEGINSWITH 'Output A, CC '"
    private func ccPage() { app.buttons["C C emitters"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); tap(Self.ccSlot); reach(Self.ccSlot)?.press(forDuration: 0.8); _ = app.el("HIGH").waitForExistence(timeout: 3) }
    private func ccSays() -> String { ["HIGH", "LOW", "Controller number"].map { value(app.el($0)) }.joined(separator: " ") }      // (the probe's snapshot has no CC in it)
    private func kit() { drumMode(); tap("label BEGINSWITH 'Kit, all' OR label BEGINSWITH 'Kit, lanes'"); Thread.sleep(forTimeInterval: 0.4) }
    /// A lane's ratchet, on the lanes' own RATCH tab: lane 1's drum, switched on, its settings open if its cells are not there otherwise. (Its strip takes no drag; the outputs' strip on RATCH does.)
    private func laneRatch() {
        drumMode(); tap("(label == 'Ratch' OR label BEGINSWITH 'Ratch,') AND NOT (identifier BEGINSWITH 'emitterTab') AND NOT (identifier BEGINSWITH 'laneRatch')")
        app.descendants(matching: .any).matching(identifier: "laneRatch.toggle.0.0").firstMatch.tap(); Thread.sleep(forTimeInterval: 0.5)
        if !all("label BEGINSWITH 'Lane 1 drum hits '").firstMatch.exists { app.descendants(matching: .any).matching(identifier: "laneRatch.settings.0.0").firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6) }
    }

    func testEuclidsHits() { follows("EUCLID's HITS", euclid, "label BEGINSWITH 'Hits, '", by: 0, -Self.s) }
    func testEuclidsSteps() { follows("EUCLID's STEPS", euclid, "label BEGINSWITH 'Steps, '", by: 0, -Self.s) }
    func testOffset() { follows("OFFSET", euclid, "label == 'OFFSET'", at: 0.3, 0.5, by: Self.s, 0) }
    func testTilt() { follows("TILT", euclid, "label == 'TILT'", at: 0.3, 0.5, by: -Self.s, 0) }
    // The two strips have UIKit's own pan, which no tap of SwiftUI's holds back. It counts from where it was recognised: some 10 points on, and later when the page is busy, on every system (a slow finger's 26 points are no step there, and one time in
    // sixteen 35 were none). So 50 points here, and only that something changed.
    func testTheLaneStrip() { follows("the lane strip", euclid, "label == 'Lane 1 step strip'", by: 0, -50) }
    /// …and after the finger has rested on it. On iPadOS 17.5 the lane strip heard nothing of a drag that began after 0.3 s (found with this test, 2026-12-27; cured the same day): the lane box grows then, and the pad was inside it.
    func testTheLaneStripAfterARest() {
        follows("the lane strip, after a rest", euclid, "label == 'Lane 1 step strip'", by: 0, -50, rest: 0.5)
    }
    func testAFollowersOffset() { follows("a follower's OFFSET", { self.euclid(); self.app.buttons["Lane 1"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6) }, "label == 'Offset'", at: 0.2, 0.5, by: Self.s, 0) }

    // (the track is the left half of each)
    func testVelocitysMinimum() { follows("VELOCITY's minimum", { self.laneTab("Velocity") }, "label == 'Riff minimum'", at: 0.25, 0.9, by: 0, -Self.s) }
    func testVelocitysMaximum() { follows("VELOCITY's maximum", { self.laneTab("Velocity") }, "label == 'Riff maximum'", at: 0.25, 0.2, by: 0, Self.s) }
    func testGatesShort() { follows("GATE's short", { self.laneTab("Gate") }, "label == 'Riff short'", at: 0.25, 0.9, by: 0, -Self.s) }
    func testGatesLong() { follows("GATE's long", { self.laneTab("Gate") }, "label == 'Riff long'", at: 0.25, 0.2, by: 0, Self.s) }

    // every grid that is painted: from near a cell's edge into the next cell
    func testTheRiffGrid() { follows("the RIFF grid", {}, "label BEGINSWITH 'Step 2, '", at: 0.85, 0.5, by: Self.s, 0, .paints) }
    func testTheVelGateGrid() { follows("the VEL/GATE grid", { self.tap("label == 'Velocity and gate'") }, "label == 'Velocity column 3'", at: 0.5, 0.6, by: 0, -Self.s, .paints) }
    func testAChordGrid() { follows("a chord grid", { self.tap("label == 'Harmony'") }, "label == 'Column 3, V'", at: 0.85, 0.5, by: Self.s, 0, .paints) }
    func testThePolyGrid() { follows("the POLY grid", more: ["--poly-control"], { self.tap("label == 'Poly'") }, "label BEGINSWITH 'Step 3, '", at: 0.85, 0.5, by: Self.s, 0, .paints) }

    func testARanksChance() { follows("a rank's chance", { self.tap("label == 'Riff chance'"); self.tap("label == 'Chance by rank'") }, "label == 'Rank 8 chance'", at: 0.9, 0.5, by: -Self.s, 0) }
    func testALanesChance() {
        follows("a lane's chance", { self.app.buttons["Stack"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); self.tap("label == 'Stack chance'"); self.tap("label == 'Chance by lane'") }, "label == 'Lane 2 chance'", at: 0.5, 0.1, by: 0, Self.s)
    }
    func testAltsVel() { follows("ALT's VEL", { self.laneTab("Alt") }, Self.altVel, at: 0.7, 0.5, by: -Self.s, 0) }
    private static let altVel = "label BEGINSWITH 'Riff velocity, main' OR label BEGINSWITH 'Riff alt velocity'", altGate = "label BEGINSWITH 'Riff gate, main' OR label BEGINSWITH 'Riff alt gate'"
    /// ALT, and the slider dragged far once: that switches it on.
    private func altOn(_ slider: String) {
        laneTab("Alt"); guard let e = reach(slider) else { return }
        let f = e.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)); f.press(forDuration: 0.1, thenDragTo: f.withOffset(CGVector(dx: -70, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.1); Thread.sleep(forTimeInterval: 0.8)
    }
    /// Once an ALT slider is on it has a double tap that puts it back. That tap had priority over the drag (`highPriorityGesture`), which is the same as a tap attached before the drag: on iPadOS 17.5 the slider did nothing for the first 45 points of a
    /// drag (found with this test, 2026-12-27). A new session's sliders are off and have no such tap, so the test of the slider above saw nothing, and neither did a search of the sources for a tap BEFORE a drag.
    func testAltsVelOnceItIsOn() { follows("ALT's VEL, once it is on", { self.altOn(Self.altVel) }, Self.altVel, at: 0.7, 0.5, by: -Self.s, 0) }
    func testAltsGateOnceItIsOn() { follows("ALT's GATE, once it is on", { self.altOn(Self.altGate) }, Self.altGate, at: 0.7, 0.5, by: -Self.s, 0) }
    /// …and the double tap still puts the slider back to the lane's own value, in one undo step.
    func testAltsDoubleTapStillPutsASliderBack() {
        app = XCUIApplication.fresh(["--undo-probe"]); need(probe, "the probe"); altOn(Self.altVel)
        guard let e = reach(Self.altVel) else { return XCTFail("ALT's VEL is not on the page") }
        let on = settled(); XCTAssertTrue(e.label.hasPrefix("Riff alt velocity"), "the slider is on: \(e.label)")
        e.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.5)).doubleTap()
        let back = settled(), says = reach(Self.altVel)?.label ?? "", numbers = says.components(separatedBy: CharacterSet.decimalDigits.inverted).filter { !$0.isEmpty }
        XCTAssertNotEqual(back.snap, on.snap, "a double tap changes it"); XCTAssertEqual(back.undo, on.undo + 1, "in one undo step")
        XCTAssertEqual(numbers.count, 2, says); XCTAssertEqual(numbers.first, numbers.last, "the alt velocity is the lane's own again: \(says)")
    }
    func testAltsOct() {      // five boxes: from just right of the second one's edge into it
        follows("ALT's OCT", { self.laneTab("Alt"); self.tap("label BEGINSWITH 'Riff octave override'") }, "label == 'Riff alt octave'", at: 0.42, 0.5, by: -Self.s, 0, .paints)
    }

    func testRatchsHits() { follows("RATCH's HITS", ratch, "label BEGINSWITH 'Emitter A hits '", by: 0, -Self.s) }
    func testRatchsOffset() { follows("RATCH's OFFSET", ratch, "label BEGINSWITH 'Emitter A offset '", by: 0, -Self.s) }
    func testARatchetsStrip() { follows("a ratchet's strip", ratch, "label BEGINSWITH 'Emitter A pattern'", by: 0, -50, rest: 0.5) }      // (UIKit's own pan, as the lane strip)
    func testARatchetsChance() { follows("a ratchet's CHANCE", ratchPage, "label BEGINSWITH 'Emitter A chance '", by: 0, Self.s) }
    func testBend() { follows("BEND", ratchPage, "label == 'Emitter A bend'", by: 0, -Self.s) }
    func testDepth() { follows("DEPTH", ratchPage, "label == 'Emitter A velocity depth'", by: 0, Self.s) }

    func testACCsHigh() { follows("a CC's HIGH", ccPage, "label == 'HIGH'", by: -Self.s, 0, says: ccSays) }
    func testACCsLow() { follows("a CC's LOW", ccPage, "label == 'LOW'", by: Self.s, 0, says: ccSays) }
    func testACCsNumber() { follows("a CC's number", ccPage, "label == 'Controller number'", at: 0.6, 0.5, by: 0, -Self.s, says: ccSays) }

    func testADrumsNote() { follows("a drum's note", drumMode, "label == 'Drum note'", by: 0, -Self.s) }
    func testAKitNote() { follows("a kit note", drumMode, "label == 'Kit 2'", by: 0, -Self.s) }
    func testAKitVelocityTrim() { follows("a kit velocity trim", { self.drumMode(); self.tap("label == 'Kit velocities'") }, "label == 'Kit drum 2 velocity trim'", by: 0, -Self.s) }
    // boxes that were never set: the touch used to store the value they show, in an undo step of its own (Paul 2026-12-27), so a slow drag was two
    func testKitsDelay() { follows("KIT's DELAY", kit, "label == 'Delay'", by: 0, -Self.s) }
    func testKitsOffset() { follows("KIT's OFFSET", kit, "label == 'Offset'", by: 0, -Self.s) }
    func testKitsCount() { follows("KIT's PICK, the count", kit, "label == 'Of'", by: 0, -Self.s) }
    /// …and a tap on one is no step, nor another document.
    func testATapOnAKitBoxIsNoUndoStep() {
        app = XCUIApplication.fresh(["--undo-probe"]); XCTAssertTrue(probe.waitForExistence(timeout: 15)); kit()
        let was = settled()
        for box in ["Pick", "Of", "Offset", "Delay"] { tap("label == '\(box)'"); let now = settled(); XCTAssertEqual(now.undo, was.undo, "\(box): a tap is no undo step"); XCTAssertEqual(now.snap, was.snap, "\(box): and changes nothing") }
    }
    // along is OFFSET, down is fewer hits (a new session has 7 of 7 there, so up has nothing to add)
    func testKitsPatternAlong() { follows("KIT's pattern, along", kit, "label == 'Second drum pattern'", at: 0.6, 0.5, by: 40, 0, .paints) }
    func testKitsPatternDown() { follows("KIT's pattern, down", kit, "label == 'Second drum pattern'", at: 0.6, 0.5, by: 0, Self.s, .paints) }
    func testDrumVelocitysMinimum() { follows("DRUM VELOCITY's minimum", { self.drumMode(); self.laneTab("Velocity") }, "label == 'Drum minimum'", at: 0.25, 0.9, by: 0, -Self.s) }
    func testALaneRatchetsHits() { follows("a lane ratchet's HITS", laneRatch, "label BEGINSWITH 'Lane 1 drum hits '", by: 0, -Self.s) }
}
