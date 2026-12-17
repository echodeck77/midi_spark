//  FourfoldTouchWatcher.swift
//  SCENES capture tab (ferry 2026-12-17) §3.4 — how many fingers are down on the page. One passive recogniser on the window instead of a hook in every control: it never recognises anything, never delays or cancels a touch, and only counts.

import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

struct FourfoldTouchWatcher: UIViewRepresentable {
    /// Fingers that land above this y (the header, in the watched view's own space) are not counted.
    let topInset: CGFloat
    let onCount: (Int) -> Void
    func makeUIView(context: Context) -> Host { let v = Host(); v.isUserInteractionEnabled = false; v.isAccessibilityElement = false; return v }
    func updateUIView(_ v: Host, context: Context) { v.topInset = topInset; v.onCount = onCount }
    static func dismantleUIView(_ v: Host, coordinator: ()) { v.detach() }

    final class Host: UIView {
        var topInset: CGFloat = 0
        var onCount: (Int) -> Void = { _ in }
        private lazy var counter = Counter(host: self)
        override func didMoveToWindow() { super.didMoveToWindow(); detach(); window?.addGestureRecognizer(counter) }
        func detach() { counter.view?.removeGestureRecognizer(counter); counter.clear() }
    }
    final class Counter: UIGestureRecognizer {
        private weak var host: Host?
        private var down = Set<UITouch>()
        init(host: Host) {
            self.host = host
            super.init(target: nil, action: nil)
            cancelsTouchesInView = false; delaysTouchesBegan = false; delaysTouchesEnded = false
        }
        func clear() { if !down.isEmpty { down = []; host?.onCount(0) } }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            guard let host else { return }
            for t in touches { let p = t.location(in: host); if host.bounds.contains(p), p.y >= host.topInset { down.insert(t) } }
            host.onCount(down.count)
        }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lifted(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lifted(touches) }
        private func lifted(_ touches: Set<UITouch>) {
            down.subtract(touches); host?.onCount(down.count)
            if down.isEmpty { state = .failed }              // nothing left to watch: ready for the next finger
        }
        override func reset() { super.reset(); clear() }
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
    }
}
