import XCTest
/// Runs a steps file (path in STEPS) against the installed Fourfold and writes screenshots to OUT. One step per line; a line starting # is a comment:
///   launch <args…> · tap <predicate> · hold <predicate> · pinch <scale> <predicate> · at <x> <y> · drag <x1> <y1> <x2> <y2> (0…1 of the screen) · wait <s> · shot <name> · burst <name> <count> <gap s> · tree <name>
final class Driver: XCTestCase {
    func testRun() throws {
        continueAfterFailure = true
        let env = ProcessInfo.processInfo.environment
        let out = try XCTUnwrap(env["OUT"]), steps = try String(contentsOfFile: XCTUnwrap(env["STEPS"]), encoding: .utf8)
        let app = XCUIApplication(bundleIdentifier: "com.paulbarrett.Fourfold")
        var log = ""
        func find(_ p: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: p)).firstMatch }
        func shot(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: out + "/" + n + ".png")) }
        func point(_ x: Double, _ y: Double) -> XCUICoordinate { app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        for raw in steps.split(separator: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let cut = line.firstIndex(of: " ") ?? line.endIndex
            let cmd = String(line[..<cut]), arg = line[cut...].trimmingCharacters(in: .whitespaces), words = arg.split(separator: " ").map(String.init), n = words.compactMap(Double.init)
            var ok = true
            switch cmd {
            case "launch": app.terminate(); app.launchArguments = words; app.launch(); XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 3)
            case "tap", "hold":
                let e = find(arg); ok = e.waitForExistence(timeout: 5)
                if ok { cmd == "tap" ? e.tap() : e.press(forDuration: 1) }
                Thread.sleep(forTimeInterval: 0.7)
            case "pinch":
                let e = find(words.dropFirst().joined(separator: " ")), k = n.first ?? 1; ok = e.waitForExistence(timeout: 5)
                if ok { e.pinch(withScale: k, velocity: k < 1 ? -1 : 1) }
                Thread.sleep(forTimeInterval: 0.7)
            case "at": point(n[0], n[1]).tap(); Thread.sleep(forTimeInterval: 0.6)
            case "drag": point(n[0], n[1]).press(forDuration: 0.1, thenDragTo: point(n[2], n[3]), withVelocity: .slow, thenHoldForDuration: 0.3); Thread.sleep(forTimeInterval: 0.6)
            case "wait": Thread.sleep(forTimeInterval: n.first ?? 1)
            case "shot": shot(arg)
            case "burst": for k in 0..<Int(n[0]) { shot(String(format: "%@-%02d", words[0], k)); Thread.sleep(forTimeInterval: n[1]) }
            case "tree": try? app.debugDescription.write(toFile: out + "/" + arg + ".txt", atomically: true, encoding: .utf8)
            default: ok = false
            }
            log += "\(ok ? "ok  " : "FAIL") \(line)\n"
        }
        try log.write(toFile: out + "/log.txt", atomically: true, encoding: .utf8)
    }
}
