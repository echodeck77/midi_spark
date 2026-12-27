//  FourfoldTakenDragUITests.swift — the system takes the finger away in the middle of a drag: another app comes forward, a call, a gesture of the host's (Paul 2026-12-26: "protect its other drags when another app opens").
//  SwiftUI tells such a drag of one more move that isn't one, at the finger's place in the WINDOW, and never that it is over (`EuclideousHoldDrag`). A slider jumped to one of its ends, a painted grid got a cell nobody had touched, and the next drag went on from
//  where the lost one had begun, with no undo step of its own.
//  Every control is asked the same. The drag with a lift, and one more after it, say what is right. Both are undone, the first is done again and taken away for real: the document has to be the same as after the lift, in ONE undo step, and the next drag has to
//  do what it did then. The undo probe reads the document, so nothing here depends on how a control speaks its value.
//  The KIT card's own drags: `FourfoldHeldCellUITests`. That no drag is left out: `HeldDragTests` (it reads the sources).

import XCTest

final class FourfoldTakenDragUITests: XCTestCase {
    private var app: XCUIApplication!
    override func setUp() { continueAfterFailure = true; XCUIDevice.shared.orientation = .portrait }      // (each control is a finding of its own)

    // MARK: getting there

    private func open(_ more: [String] = []) { app = XCUIApplication.fresh(["--undo-probe"] + more); need(probe, "the probe") }
    private var probe: XCUIElement { app.descendants(matching: .any).matching(identifier: "undoProbe").firstMatch }
    private func all(_ format: String) -> XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: format)) }
    /// The first of that name that a finger can reach: each of the four lane cards has most of them.
    private func reach(_ format: String) -> XCUIElement {
        let q = all(format); need(q.firstMatch, format)
        for i in 0..<q.count { let e = q.element(boundBy: i); if e.isHittable { return e } }
        return q.firstMatch
    }
    private func tap(_ format: String) { reach(format).tap(); Thread.sleep(forTimeInterval: 0.6) }
    private func laneTab(_ name: String) { need(all("label == '\(name)' OR label BEGINSWITH '\(name), '").firstMatch, "the \(name) tab").tap(); Thread.sleep(forTimeInterval: 0.8) }
    private func post(_ what: String) { CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("com.paulbarrett.fourfold.undoprobe.\(what)" as CFString), nil, nil, true) }
    /// The page, its 4 Hz poll and the audio unit have all had their say: two equal readings.
    private func settled() -> UndoProbeReading {
        Thread.sleep(forTimeInterval: 0.45); var last = UndoProbeReading(value(probe))
        for _ in 0..<8 { Thread.sleep(forTimeInterval: 0.35); let now = UndoProbeReading(value(probe)); if now.raw == last.raw { break }; last = now }
        return last
    }

    // MARK: the question

    /// From a place on a control, as parts of its size, by so many points.
    private struct Stroke {
        let on: String, x: Double, y: Double, dx: Double, dy: Double
        init(_ on: String, _ x: Double, _ y: Double, by dx: Double, _ dy: Double) { self.on = on; self.x = x; self.y = y; self.dx = dx; self.dy = dy }
    }
    private func draw(_ s: Stroke, hold: Double = 0.1) {
        let from = reach(s.on).coordinate(withNormalizedOffset: CGVector(dx: s.x, dy: s.y))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: s.dx, dy: s.dy)), withVelocity: .fast, thenHoldForDuration: hold)
    }
    /// Another app comes forward while the finger is still down at the end of its stroke; back in the app then. Settings has to be STARTED: it comes slowly then, and the move that isn't one is told as the app goes.
    private func taken(_ s: Stroke, _ what: String, by event: String = "leaveAtEdit", hold: Double = 2.5) {
        let other = XCUIApplication(bundleIdentifier: "com.apple.Preferences"); other.terminate(); Thread.sleep(forTimeInterval: 0.5)
        post(event); draw(s, hold: hold); XCTAssertTrue(other.wait(for: .runningForeground, timeout: 10), "\(what): the app was left"); app.activate(); Thread.sleep(forTimeInterval: 1.5)
    }
    /// `next` is the drag that follows each time. `ready` shows the control again if an undo or the other app has closed it. `says`: what has to be the same if the probe doesn't know it.
    private func keeps(_ what: String, _ first: Stroke, next: Stroke, ready: () -> Void = {}, says: (() -> String)? = nil) {
        func now() -> (doc: String, undo: Int) { let r = settled(); ready(); return (says?() ?? r.snap, r.undo) }
        func back(to n: Int) { for _ in 0..<8 where settled().undo > n { app.buttons["Undo"].firstMatch.tap() } }
        let was = now()
        draw(first); let lifted = now(); XCTAssertNotEqual(lifted.doc, was.doc, "\(what): dragged"); XCTAssertEqual(lifted.undo, was.undo + 1, "\(what): in one step")
        draw(next); let twice = now(); XCTAssertNotEqual(twice.doc, lifted.doc, "\(what): …and again"); XCTAssertEqual(twice.undo, was.undo + 2, "\(what): in another")
        back(to: was.undo); XCTAssertEqual(now().doc, was.doc, "\(what): both undone")
        taken(first, what)
        let left = now(); XCTAssertEqual(left.doc, lifted.doc, "\(what): the finger was taken away, and what it had set stays"); XCTAssertEqual(left.undo, was.undo + 1, "\(what): …in one step")
        draw(next); let after = now(); XCTAssertEqual(after.doc, twice.doc, "\(what): the next drag is a new one"); XCTAssertEqual(after.undo, was.undo + 2, "\(what): …with a step of its own")
        back(to: was.undo); XCTAssertEqual(now().doc, was.doc, "\(what): and all of it undone")
    }

    // MARK: the controls (a new launch for every few of them: on iPadOS 17.5 the test tool itself ends the app in a long test)

    func testHitsAndSteps() {
        open(); laneTab("Euclid")
        let hits = "label BEGINSWITH 'Hits, '", steps = "label BEGINSWITH 'Steps, '"
        keeps("HITS", Stroke(hits, 0.5, 0.5, by: 0, -36), next: Stroke(hits, 0.5, 0.5, by: 0, -14))
        keeps("STEPS", Stroke(steps, 0.5, 0.5, by: 0, -36), next: Stroke(steps, 0.5, 0.5, by: 0, -26))
    }
    func testOffsetAndTilt() {
        open(); laneTab("Euclid")
        keeps("OFFSET", Stroke("label == 'OFFSET'", 0.2, 0.5, by: 60, 0), next: Stroke("label == 'OFFSET'", 0.6, 0.5, by: -40, 0))
        keeps("TILT", Stroke("label == 'TILT'", 0.5, 0.5, by: -50, 0), next: Stroke("label == 'TILT'", 0.4, 0.5, by: -30, 0))
        app.buttons["Lane 1"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6)      // the first of that name is on lane 2's card: its pattern from lane 1, and its OFFSET is another control then
        keeps("a follower's OFFSET", Stroke("label == 'Offset'", 0.1, 0.5, by: 60, 0), next: Stroke("label == 'Offset'", 0.95, 0.5, by: -30, 0))
    }
    /// UIKit's own gestures (`EuclidGesturePad`): that they are told when the touch is taken away was not enough. (To the ends of what they set, every step a hit and none: a pan counts from where it was recognised, which differs from one stroke to the next by most of a step.)
    func testTheStrips() {
        open()
        let lane = "label == 'Lane 1 step strip'", ratchet = "label BEGINSWITH 'Emitter A pattern, '"
        keeps("a lane's strip", Stroke(lane, 0.5, 0.5, by: 0, -170), next: Stroke(lane, 0.5, 0.5, by: 0, 230))
        app.buttons["Ratchet"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); app.el("Ratchet on emitter A").tap()
        keeps("a ratchet's strip", Stroke(ratchet, 0.5, 0.5, by: 0, -170), next: Stroke(ratchet, 0.5, 0.5, by: 0, 230))
    }
    private func pair(_ low: String, _ high: String, _ what: String) {      // (the track is the left half of each)
        keeps("\(what) \(low)", Stroke("label == '\(low)'", 0.25, 0.9, by: 0, -40), next: Stroke("label == '\(low)'", 0.25, 0.5, by: 0, -30))
        keeps("\(what) \(high)", Stroke("label == '\(high)'", 0.25, 0.2, by: 0, 40), next: Stroke("label == '\(high)'", 0.25, 0.6, by: 0, -25))
    }
    func testVelocity() { open(); laneTab("Velocity"); pair("Riff minimum", "Riff maximum", "VELOCITY's") }
    func testGate() { open(); laneTab("Gate"); pair("Riff short", "Riff long", "GATE's") }
    func testAnOldGate() {
        open(); app.buttons["Presets"].firstMatch.tap(); need(app.buttons["RIFF LEAD, factory preset"].firstMatch, "a preset whose gate is as saved").tap(); Thread.sleep(forTimeInterval: 1.2)
        laneTab("Gate"); pair("Riff short", "Riff long", "an old GATE's")
    }
    // the grids that are painted: a stray cell, or a stroke that goes on in the next touch, is a different document
    func testTheRiffAndVelocityGrids() {
        open()
        keeps("the RIFF grid", Stroke("label BEGINSWITH 'Step 2, '", 0.5, 0.5, by: 90, 0), next: Stroke("label BEGINSWITH 'Step 6, '", 0.5, 0.5, by: 0, 80))
        tap("label == 'Velocity and gate'")
        keeps("VEL/GATE", Stroke("label == 'Velocity column 3'", 0.5, 0.85, by: 70, 0), next: Stroke("label == 'Gate column 6'", 0.5, 0.85, by: -70, 0))
    }
    func testAChordGrid() {
        open(); tap("label == 'Harmony'")
        keeps("a chord grid", Stroke("label == 'Column 3, V'", 0.5, 0.5, by: 50, 0), next: Stroke("label == 'Column 6, iv'", 0.5, 0.5, by: 0, 40))
    }
    func testThePolyGrid() {
        open(["--poly-control"]); tap("label == 'Poly'")
        keeps("the POLY grid", Stroke("label BEGINSWITH 'Step 3, '", 0.5, 0.5, by: 60, 0), next: Stroke("label BEGINSWITH 'Step 9, '", 0.5, 0.5, by: 45, 0))
    }
    /// (While a slider is there it lies over the grid's tabs, and an undo closes it.)
    private func slider(_ name: String, _ button: String, _ ladder: String) { if !all("label == '\(name)'").firstMatch.exists { tap("label == '\(button)'"); tap("label == '\(ladder)'") } }
    func testARanksChance() {
        open()
        keeps("a rank's chance", Stroke("label == 'Rank 8 chance'", 0.9, 0.5, by: -90, 0), next: Stroke("label == 'Rank 5 chance'", 0.9, 0.5, by: -60, 0), ready: { self.slider("Rank 8 chance", "Riff chance", "Chance by rank") })
    }
    func testALanesChance() {
        open(); tap("label == 'Stack'")
        keeps("a lane's chance", Stroke("label == 'Lane 2 chance'", 0.5, 0.1, by: 0, 70), next: Stroke("label == 'Lane 3 chance'", 0.5, 0.1, by: 0, 110), ready: { self.slider("Lane 2 chance", "Stack chance", "Chance by lane") })
    }
    func testAltAndOctave() {
        open(); laneTab("Alt")
        let vel = "label BEGINSWITH 'Riff velocity, main' OR label BEGINSWITH 'Riff alt velocity'", oct = "label == 'Riff alt octave'"
        keeps("ALT's VEL", Stroke(vel, 0.7, 0.5, by: -50, 0), next: Stroke(vel, 0.7, 0.5, by: -25, 0))
        tap("label BEGINSWITH 'Riff octave override'")
        let box = Double(reach(oct).frame.width) / 5
        keeps("ALT's OCT", Stroke(oct, 0.5, 0.5, by: -box, 0), next: Stroke(oct, 0.3, 0.5, by: -box, 0))
    }
    func testRatch() {
        open(); app.buttons["Ratchet"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); app.el("Ratchet on emitter A").tap()
        keeps("RATCH HITS", Stroke("label BEGINSWITH 'Emitter A hits '", 0.5, 0.5, by: 0, -30), next: Stroke("label BEGINSWITH 'Emitter A hits '", 0.5, 0.5, by: 0, -15))
        app.el("Configure emitter A").tap(); Thread.sleep(forTimeInterval: 0.8)
        keeps("BEND", Stroke("label == 'Emitter A bend'", 0.5, 0.5, by: 0, -45), next: Stroke("label == 'Emitter A bend'", 0.5, 0.5, by: 0, -30))
        keeps("DEPTH", Stroke("label == 'Emitter A velocity depth'", 0.5, 0.5, by: 0, 14), next: Stroke("label == 'Emitter A velocity depth'", 0.5, 0.5, by: 0, 11))      // (the page is drawn smaller in portrait: 30 points take it to 0)
    }
    func testCC() {
        open(); app.buttons["C C emitters"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.6); let slot = "label BEGINSWITH 'Output A, CC '"
        tap(slot); reach(slot).press(forDuration: 0.8); need(app.el("HIGH"), "the slot's own page")
        let says = { ["HIGH", "LOW", "Controller number"].map { self.value(self.app.el($0)) }.joined(separator: " ") }      // (the probe's snapshot has no CC in it)
        keeps("a CC's HIGH", Stroke("label == 'HIGH'", 0.5, 0.5, by: -60, 0), next: Stroke("label == 'HIGH'", 0.5, 0.5, by: -30, 0), says: says)
        keeps("a CC's number", Stroke("label == 'Controller number'", 0.6, 0.5, by: 0, -40), next: Stroke("label == 'Controller number'", 0.6, 0.5, by: 0, -24), says: says)
    }

    // MARK: two that are not in the document and have no undo: what they show is all there is to compare

    func testTheReelsStrip() {
        open(); app.buttons["Play"].firstMatch.tap(); Thread.sleep(forTimeInterval: 37); tap("label BEGINSWITH 'Reel'")      // 120 BPM: into bar 19
        let strip = need(app.el("Loop position"), "the strip"); app.buttons["Stop"].firstMatch.tap(); Thread.sleep(forTimeInterval: 0.8)
        func loop() -> String { Thread.sleep(forTimeInterval: 0.8); return value(strip) }
        let w = Double(strip.frame.width), on = Stroke("label == 'Loop position'", 0.1, 0.5, by: w * 0.45, 0), back = Stroke("label == 'Loop position'", 0.5, 0.5, by: -w * 0.45, 0)
        let was = loop(); draw(on); let lifted = loop(); XCTAssertNotEqual(lifted, was, "dragged"); draw(back); XCTAssertEqual(loop(), was, "and back")
        taken(on, "the strip", by: "leaveSoon", hold: 5); XCTAssertEqual(loop(), lifted, "the finger was taken away, and the loop stays"); draw(back); XCTAssertEqual(loop(), was, "the next drag is a new one")
    }
    /// The app's tempo slider, the system's own control. It is hidden from VoiceOver (the readout before it is the element), so it is reached from there: 12 points past it, 260 wide. On iPadOS 26 it glides on after a lift, so a lift can't say what is right
    /// to the beat; but a drag to the LEFT can't end higher than it began.
    func testTheAppsTempoSlider() {
        open(); let tempo = "label BEGINSWITH 'Tempo, '", w = Double(need(all(tempo).firstMatch, "the tempo").frame.width)
        func bpm() -> Double { Thread.sleep(forTimeInterval: 0.8); return Double(all(tempo).firstMatch.label.components(separatedBy: " ")[1]) ?? -1 }
        func from(_ t: Double, by dx: Double) -> Stroke { Stroke(tempo, (w + 12 + 16 + (t - 30) / 270 * 228) / w, 0.5, by: dx, 0) }      // the thumb's middle
        let was = bpm(); draw(from(was, by: 60)); let up = bpm(); XCTAssertGreaterThan(up, was + 30, "dragged")
        taken(from(up, by: -60), "the tempo", by: "leaveSoon", hold: 5); let left = bpm()
        XCTAssertLessThan(left, up - 25, "the finger was taken away, and the tempo it had set stays"); XCTAssertGreaterThan(left, up - 80)
        draw(from(left, by: 40)); let next = bpm(); XCTAssertGreaterThan(next, left + 15, "the thumb is where the tempo says, and the next drag takes it from there"); XCTAssertLessThan(next, left + 110)
    }
}
