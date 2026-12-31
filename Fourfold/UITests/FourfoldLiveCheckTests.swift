//  FourfoldLiveCheckTests.swift — PAGE BUILDS (2026-12-31): the page isn't built at a hit any more; the parts that follow the music are drawn again by themselves. `--live-check` (Fourfold/UI/PageLiveCheck.swift) compares what each of them
//  shows with what it should show, 30 times a second, while the music plays. Nothing may be out of date for a tenth of a second; and with the ticks left out the check must notice, or it proves nothing.

import XCTest

final class FourfoldLiveCheckTests: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func says(_ app: XCUIApplication) -> (looks: Int, stale: Int, text: String) {
        let e = app.el("Live check"); XCTAssertTrue(e.waitForExistence(timeout: 5), "the live check's element")
        let v = value(e)
        func number(_ k: String) -> Int { v.components(separatedBy: " ").first { $0.hasPrefix(k + "=") }.flatMap { Int($0.dropFirst(k.count + 1)) } ?? -1 }
        return (number("looks"), number("stale"), v)
    }
    private func walk(_ app: XCUIApplication, seconds: Double) {
        for tab in ["Riff, ", "Stack, "] {
            let t = app.els(prefix: tab).firstMatch
            if t.waitForExistence(timeout: 3) { t.tap() }
            Thread.sleep(forTimeInterval: seconds)
        }
    }

    /// The same on DRUM: the strips' rungs and, on RATCH, their ticks, which count the hits.
    func testNothingIsLeftBehindOnDrum() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication.fresh(["--autoplay", "--live-check"])
        let drum = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Drum' AND NOT identifier BEGINSWITH 'emitterTab'")).firstMatch
        need(drum, "the DRUM switch").tap(); Thread.sleep(forTimeInterval: 1)
        for name in ["Euclid", "Kit", "Ratch"] {
            need(app.descendants(matching: .any).matching(NSPredicate(format: "(label == %@ OR label BEGINSWITH %@) AND NOT identifier BEGINSWITH 'emitterTab' AND NOT identifier BEGINSWITH 'laneRatch'", name, "\(name), ")).firstMatch, "the \(name) tab").tap()
            if name == "Ratch" { for id in ["laneRatch.toggle.0.0", "laneRatch.toggle.1.1"] { need(app.descendants(matching: .any)[id].firstMatch, id).tap() } }
            Thread.sleep(forTimeInterval: name == "Ratch" ? 10 : 5)      // RATCH the longest: a strip there once fell behind in 3 runs of 8
        }
        let s = says(app); print("LIVE CHECK, drum: \(s.text)")
        XCTAssertGreaterThan(s.looks, 500, "the check looked"); XCTAssertEqual(s.stale, 0, s.text)
    }
    /// FRAME PACE (Paul 2026-12-31: "Let the page slow itself down"): with the interface thread held up at every poll, as on a slow iPad, the page's animations step down by themselves, and what follows the music is still right.
    func testAPageThatCannotKeepUpSlowsItsAnimationsDown() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication.fresh(["--autoplay", "--live-check", "--slow-main=65,60"])
        let end = Date().addingTimeInterval(25)
        while Date() < end, !says(app).text.contains("pace=2") { Thread.sleep(forTimeInterval: 1) }
        let s = says(app); print("LIVE CHECK, slow: \(s.text)")
        XCTAssertTrue(s.text.contains("pace=2"), "30, then 20 a second: \(s.text)"); XCTAssertEqual(s.stale, 0, s.text)
    }

    func testNothingThatFollowsTheMusicIsLeftBehind() {
        let app = XCUIApplication.fresh(["--autoplay", "--live-check"])
        for o in [UIDeviceOrientation.landscapeLeft, .portrait] { XCUIDevice.shared.orientation = o; Thread.sleep(forTimeInterval: 1); walk(app, seconds: 5) }
        let s = says(app); print("LIVE CHECK \(s.text)")
        XCTAssertGreaterThan(s.looks, 500, "the check looked"); XCTAssertEqual(s.stale, 0, s.text)
    }

    func testTheCheckNoticesWhenNobodyTellsTheParts() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let app = XCUIApplication.fresh(["--autoplay", "--live-check", "--live-check-deaf"])
        walk(app, seconds: 4)
        let s = says(app); print("LIVE CHECK, deaf: \(s.text)")
        XCTAssertGreaterThan(s.stale, 0, "with the ticks left out something must be out of date: \(s.text)")
    }
}
