//  FourfoldLaneHoldCountUITests.swift — LANE HOLD COUNT (Paul 2027-01-02): "8 of 16", large, over a lane's settings while a finger holds, drags or pinches its strip; never for a tap; gone with the finger.
//  A press keeps XCTest busy until the finger is up, so what shows meanwhile is read from pictures taken on another thread: five points of the settings that are the tile's colour all at once only when it is there.

import XCTest

final class FourfoldLaneHoldCountUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }
    private struct Seen { var times: [(t: Double, shown: Bool)] = []; var picture: UIImage?; var first: Double? { times.first { $0.shown }?.t }; var last: Bool { times.last?.shown ?? true } }
    /// A look at the screen every 0.1 s or so from before `gesture` until 0.5 s after it; only the last picture that shows the tile is kept.
    private func during(_ body: CGRect, _ gesture: () -> Void) -> Seen {
        let lock = NSLock(), start = Date(), ended = expectation(description: "looks"); var seen = Seen(), stop = false
        DispatchQueue.global(qos: .userInitiated).async {
            while true {
                lock.lock(); let done = stop; lock.unlock(); if done { break }
                autoreleasepool {
                    let t = Date().timeIntervalSince(start), i = XCUIScreen.main.screenshot().image, on = self.shown(i, body)
                    lock.lock(); seen.times.append((t, on)); if on { seen.picture = i }; lock.unlock()
                }
                Thread.sleep(forTimeInterval: 0.05)
            }
            ended.fulfill()
        }
        gesture(); Thread.sleep(forTimeInterval: 0.5); lock.lock(); stop = true; lock.unlock(); wait(for: [ended], timeout: 10)
        return seen
    }
    private func shown(_ i: UIImage, _ body: CGRect) -> Bool {
        guard let cg = i.cgImage else { return false }
        let s = CGFloat(cg.width) / i.size.width; var hit = 0
        for (x, y) in [(0.06, 0.12), (0.94, 0.12), (0.06, 0.88), (0.94, 0.88), (0.5, 0.08)] {
            var px = [UInt8](repeating: 0, count: 4)
            let c = CGContext(data: &px, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            let X = (body.minX + body.width * x) * s, Y = (body.minY + body.height * y) * s
            c.draw(cg, in: CGRect(x: -X, y: Y - CGFloat(cg.height) + 1, width: CGFloat(cg.width), height: CGFloat(cg.height)))
            if abs(Int(px[0]) - 0x22) < 6, abs(Int(px[1]) - 0x25) < 6, abs(Int(px[2]) - 0x2C) < 6 { hit += 1 }
        }
        return hit == 5
    }
    private func keep(_ i: UIImage?, _ name: String) { guard let i = i else { return }; let a = XCTAttachment(image: i); a.name = name; a.lifetime = .keepAlways; add(a) }

    func testTheCountShowsWhileALaneIsHeldAndNotForATap() throws {
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication.fresh(); need(app.buttons["Riff"].firstMatch, "the tabs")
        let strip = need(app.el("Lane 1 step strip"), "lane 1's strip"), f = strip.frame, body = CGRect(x: f.minX - 48, y: f.maxY + 4, width: f.width + 96, height: app.el("Lane 3 step strip").frame.minY - 28 - f.maxY - 4)
        let at = strip.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
        /// What the EUCLID tab's two steppers say for lane 1, then back to the tab the test is on.
        func counts() -> [Int] {
            app.buttons["Euclid"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1)
            let n = ["More hits, now ", "More steps, now "].map { p in Int(need(app.els(prefix: p).firstMatch, p).label.dropFirst(p.count)) ?? -1 }
            app.buttons["Gate"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1); return n
        }
        let first = counts(); print("HOLDCOUNT at first \(first)")

        XCTAssertNil(during(body) { at.tap() }.first, "a tap shows nothing"); at.tap()

        let hold = during(body) { at.press(forDuration: 1.6) }
        XCTAssertGreaterThan(try XCTUnwrap(hold.first, "a hold shows it"), 0.4, "a moment after the finger is down"); XCTAssertFalse(hold.last, "gone with the finger"); keep(hold.picture, "hold")

        let drag = during(body) { at.press(forDuration: 0.1, thenDragTo: at.withOffset(CGVector(dx: 0, dy: -60)), withVelocity: .slow, thenHoldForDuration: 1) }
        XCTAssertNotNil(drag.first, "a drag shows it"); XCTAssertFalse(drag.last); keep(drag.picture, "drag"); let more = counts(); print("HOLDCOUNT after the drag \(more)"); XCTAssertGreaterThan(more[0], first[0], "more hits")

        let pinch = during(body) { strip.pinch(withScale: 6, velocity: 2) }
        XCTAssertNotNil(pinch.first, "a pinch shows it"); XCTAssertFalse(pinch.last); keep(pinch.picture, "pinch"); let wide = counts(); print("HOLDCOUNT after the pinch \(wide)"); XCTAssertGreaterThan(wide[1], more[1], "more steps")
    }
}
