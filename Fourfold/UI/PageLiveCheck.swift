//  PageLiveCheck.swift — PAGE BUILDS (2026-12-31, Docs/plan-page-builds.md): does every part of the page that follows the music show what a fresh build would show? The page is no longer built at every hit, so a part that nobody tells is wrong
//  until something else builds the page. A test seam, Debug builds only, off unless the app was started with `--live-check`: each such part notes what it drew, and 30 times a second the page works the same out again and compares.
//  A difference that lasts three looks (a tenth of a second) is counted, printed, and shown by one all-but-invisible accessibility element ("Live check", value "looks=N stale=N …"), which `FourfoldLiveCheckTests` reads.
//  `--live-check-deaf` leaves the ticks out: the check must then find something, or it proves nothing.

import SwiftUI

enum FourfoldLiveCheck {
    #if DEBUG
    static let on = ProcessInfo.processInfo.arguments.contains("--live-check")
    static let deaf = ProcessInfo.processInfo.arguments.contains("--live-check-deaf")
    #else
    static let on = false, deaf = false
    #endif
    private static var drawn: [String: String] = [:], misses: [String: Int] = [:], stale: [String: Int] = [:], looks = 0

    /// What the part drew (main thread, while it is drawn).
    @inline(__always) static func shown(_ part: @autoclosure () -> String, _ what: @autoclosure () -> String) {
        #if DEBUG
        if on { let p = part(); drawn[p] = what(); misses[p] = 0 }
        #endif
    }
    /// What it should show now. Asked only for parts that are on the page.
    static func compare(_ part: String, _ fresh: String) {
        guard let d = drawn[part] else { return }
        looks += 1
        guard d != fresh else { misses[part] = 0; return }
        misses[part, default: 0] += 1
        if misses[part] == 3 {
            stale[part, default: 0] += 1
            let at = zip(d, fresh).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(d.count, fresh.count), from = max(0, at - 60)
            print("LIVE CHECK stale: \(part)\n  shows  …\(d.dropFirst(from).prefix(160))\n  should …\(fresh.dropFirst(from).prefix(160))")
        }
    }
    static var says: String { "looks=\(looks) pace=\(FourfoldPowerSaver.level) parts=\(drawn.count) stale=\(stale.values.reduce(0, +)) " + stale.keys.sorted().joined(separator: ",") }
}

struct FourfoldLiveCheckView: View {
    var body: some View {
        if FourfoldLiveCheck.on {
            TimelineView(.periodic(from: Date(), by: 0.5)) { _ in
                Color.fourfoldOverlay(0.01).frame(width: 2, height: 2).accessibilityElement(children: .ignore).accessibilityLabel("Live check").accessibilityValue(FourfoldLiveCheck.says)
            }
        }
    }
}
