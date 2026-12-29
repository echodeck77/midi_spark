//  FourfoldHostEmbedding.swift
//  PAGE HEIGHT (ferry 2026-12-24) §2.4: how the page's hosting controller sits in the view controller a host shows — the extension's
//  `AudioUnitViewController`, and the page-height test's stand-in for it (Fourfold/App/FourfoldPageHeightTest.swift), which must embed
//  the page exactly as the extension does. Every change of the parent's bounds puts the hosted view on those bounds and tells the page
//  what was measured, whether or not the view is on screen at the time; when the view is about to appear it is laid out again.

import SwiftUI
import UIKit

enum FourfoldHostEmbedding {
    /// Put the page in `parent`, filling it. Returns the hosting controller (already a child).
    @discardableResult
    static func embed<Page: View>(_ root: Page, in parent: UIViewController, visibility: FourfoldViewVisibility) -> UIViewController {
        let host = UIHostingController(rootView: root)
        parent.addChild(host)
        host.view.frame = parent.view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        parent.view.addSubview(host.view)
        host.didMove(toParent: parent)
        measured(parent, visibility: visibility)
        // UNSEEN WINDOWS (2026-12-29): until the host shows this view the page moves no light, in a host that says when it shows one (`shown`).
        if !visibility.hostAppeared {
            waiting.removeAll { $0.visibility == nil }; waiting.append(Waiting(visibility: visibility))
            if hostSaysWhenItShows { visibility.hostHasShown = false }
        }
        return host
    }
    /// From `viewDidLayoutSubviews` and `viewSafeAreaInsetsDidChange`: the hosted view takes the parent's bounds as they are NOW (an
    /// autoresizing mask only follows changes it sees; a view embedded at 0 × 0 or resized while out of a window must not keep an old frame).
    static func measured(_ parent: UIViewController, visibility: FourfoldViewVisibility) {
        guard parent.isViewLoaded else { return }
        if let hosted = parent.children.first?.view, hosted.superview === parent.view, hosted.frame != parent.view.bounds {
            hosted.frame = parent.view.bounds
        }
        visibility.hostMeasured(bounds: parent.view.bounds.size, insets: parent.view.safeAreaInsets)
    }
    /// From `viewWillAppear`: lay out from the bounds at this moment, whatever arrived while the view was hidden.
    static func willAppear(_ parent: UIViewController, visibility: FourfoldViewVisibility) {
        shown(visibility)
        guard parent.isViewLoaded else { return }
        parent.view.setNeedsLayout()
        parent.children.first?.view.setNeedsLayout()
        measured(parent, visibility: visibility)
    }

    // ── UNSEEN WINDOWS (2026-12-29) ──
    /// A host may make a plug-in's view long before it opens its window, and may never open it; the page in it drew its moving lights all the while. Now it waits for the host's `viewWillAppear`.
    /// Only a host that has sent one (to any of our views, in this process) is waited for: in a host that never says when it shows a view, nothing is held and every page draws as it always did.
    private(set) static var hostSaysWhenItShows = false
    private struct Waiting { weak var visibility: FourfoldViewVisibility? }
    /// The views that were embedded and have not been shown yet. Main thread only, as everything here.
    private static var waiting: [Waiting] = []
    /// The host shows this view (now, or it did before the page was put in it): its page may draw its moving lights. The first time a host says so, the pages it has not shown yet stop drawing theirs.
    static func shown(_ visibility: FourfoldViewVisibility) {
        visibility.hostAppeared = true
        if !visibility.hostHasShown { visibility.hostHasShown = true }
        waiting.removeAll { $0.visibility == nil || $0.visibility === visibility }
        if !hostSaysWhenItShows {
            hostSaysWhenItShows = true
            for w in waiting { w.visibility?.hostHasShown = false }
        }
    }
}
