//
//  FourfoldNoticePresenter.swift
//  KEEP UNREADABLE STATE (Paul 2026-12-13): a plain one-button message the page can raise — used to say that a saved session could not be opened and
//  has been kept (Engine/UnreadableState.swift). Presented as a UIAlertController from the view's OWN window, like `KitNameAlertPresenter`
//  (extension-safe: no `UIApplication.shared`; iOS-15 safe).
//

import SwiftUI
import UIKit

struct FourfoldNotice: Identifiable, Equatable { let id = UUID(); let title: String; let message: String }

/// Mounted 0-size on the root view; set `notice` to show it. A notice raised before the view has a window, or while another alert is up, waits and is
/// shown as soon as it can be — it is never dropped, because nothing else tells the user their session was not opened.
struct FourfoldNoticePresenter: UIViewRepresentable {
    @Binding var notice: FourfoldNotice?
    /// FOURFOLD MINI (2026-12-25): SwiftUI can update this view again before the block below has cleared the notice: whatever changes in the environment does it, the window's appearance for one. Each update sends the notice on, and the
    /// second one waited behind the first alert and said it all again after OK (`Scripts/fourfold-harness/notice-test.sh`). `true`: a notice is shown once, however often it is sent. The Mini asks for it; Fourfold's is as released until Paul
    /// says (`Docs/pending-tasks.md`).
    var once = false
    func makeUIView(context: Context) -> Host { let v = Host(); v.isUserInteractionEnabled = false; v.isAccessibilityElement = false; return v }
    func updateUIView(_ v: Host, context: Context) {
        guard let n = notice else { return }
        DispatchQueue.main.async { notice = nil; if !once || v.shown != n.id { v.show(n) } }
    }

    final class Host: UIView {
        private var waiting: FourfoldNotice?
        private var tries = 0
        private(set) var shown: UUID?
        func show(_ n: FourfoldNotice) { shown = n.id; waiting = n; tries = 0; attempt() }
        override func didMoveToWindow() { super.didMoveToWindow(); attempt() }
        private func attempt() {
            guard let n = waiting, var top = window?.rootViewController else { return }   // no window yet — `didMoveToWindow` tries again
            while let p = top.presentedViewController { top = p }
            if top is UIAlertController || top.isBeingDismissed || top.isBeingPresented {   // something is in the way — look again shortly (for a minute, then stop)
                tries += 1
                if tries < 120 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.attempt() } }
                return
            }
            waiting = nil
            let a = UIAlertController(title: n.title, message: n.message, preferredStyle: .alert)
            a.addAction(UIAlertAction(title: "OK", style: .default))
            top.present(a, animated: true)
        }
    }
}
