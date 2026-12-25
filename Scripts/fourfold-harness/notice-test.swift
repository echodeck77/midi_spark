//  notice-test.swift — `notice-test.sh`: how many alerts does ONE notice make (`Fourfold/Shared/FourfoldNoticePresenter.swift`, the file itself), when SwiftUI updates the presenter again before the main queue has cleared the notice?
//  That happens by chance (FOURFOLD MINI, 2026-12-25: once, on a phone that had just started, and in none of 40 more openings). Here it is made to happen: the run loop turns inside a block of the main queue, so the page is drawn and the queue's next block
//  has to wait, and the window's appearance changes between the turns, which updates every UIKit view in the page.

import SwiftUI
import UIKit

final class Page: ObservableObject { @Published var notice: FourfoldNotice?; @Published var once = true }
struct PageView: View {
    @ObservedObject var page: Page
    var body: some View { Color.gray.background(FourfoldNoticePresenter(notice: $page.notice, once: page.once).frame(width: 0, height: 0)) }
}

@main final class NoticeTest: UIResponder, UIApplicationDelegate {
    var window: UIWindow?; let page = Page()
    func application(_ a: UIApplication, didFinishLaunchingWithOptions o: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        window = UIWindow(frame: UIScreen.main.bounds); window!.rootViewController = UIHostingController(rootView: PageView(page: page)); window!.makeKeyAndVisible()
        Task { @MainActor in
            await wait(1)
            for once in [true, false] {
                page.once = once; await wait(0.3)
                let made = [await alerts(for: ["one"], updates: 1), await alerts(for: ["two"], updates: 2), await alerts(for: ["five"], updates: 5), await alerts(for: ["same words", "same words"], updates: 1)]
                print("NOTICE \(once ? "once" : "as released"): \(made)")
            }
            print("NOTICE DONE"); fflush(stdout)
        }
        return true
    }
    func wait(_ s: Double) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }
    /// Every alert is dismissed as it comes.
    func alerts(for titles: [String], updates: Int) async -> Int {
        for t in titles {
            page.notice = FourfoldNotice(title: t, message: "")
            for i in 0..<updates {
                if i > 0 { window!.overrideUserInterfaceStyle = window!.overrideUserInterfaceStyle == .dark ? .light : .dark }
                RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.04))
            }
            await wait(0.05)
        }
        var n = 0
        for _ in 0..<30 { await wait(0.1); if let up = window!.rootViewController!.presentedViewController, !up.isBeingPresented, !up.isBeingDismissed { n += 1; up.dismiss(animated: false) } }
        return n
    }
}
