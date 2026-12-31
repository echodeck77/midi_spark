//  FourfoldPageSizing.swift
//  PAGE HEIGHT (ferry 2026-12-24) §2.1: ONE size. The page, its size class and its scale all come from one value — the view's
//  bounds, less any real safe-area inset — worked out here and nowhere else. Foundation + CoreGraphics only (the macOS tests compile it).
//
//  The fault this replaces: the root view read SwiftUI's bottom safe-area inset, which includes the ON-SCREEN KEYBOARD, and handed it
//  to the page as its bottom margin. The page was still framed to the view's full height, so the size class and the scale saw
//  1190 × 726 while the six boxes were laid out above a 412 pt "margin": a FULL page at 1× squashed into the top 314 pt.

import Foundation
import CoreGraphics

/// What the page is laid out for on one pass. Every reader takes its size from here.
struct FourfoldPageSizing: Equatable {
    /// The view the page fills: its bounds less the top / leading / trailing safe-area insets, on its FULL height (the bottom
    /// zone is kept out of by `bottomInset`, a margin — PAGE LAYOUT ferry 2026-10-19). The keyboard is never part of it (§2.2).
    var view: CGSize
    /// The real bottom safe-area inset (the home-indicator zone): the page's bottom margin is `max(16, bottomInset)`.
    var bottomInset: CGFloat
    /// false while the view has no size yet (§2.5): only the background is drawn, and `fit` is a placeholder at the landscape reference.
    var known: Bool
    var sizeClass: EuclideousSizeClass
    var fit: EuclideousScaleFit
    /// FOURFOLD MINIS §3.1: a Mini's whole page; nil in Fourfold, always.
    var phone: EuclideousPhoneLayout? = nil
}

/// The view the page fills, from what the root `GeometryReader` reports: its size is inside the safe area, so the bottom inset is added back.
func fourfoldPageViewSize(safeSize: CGSize, bottomInset: CGFloat) -> CGSize {
    CGSize(width: max(0, safeSize.width), height: max(0, safeSize.height + max(0, bottomInset)))
}

/// What an overlay that keeps inside the safe area has of that view (the reel page): all of it above the bottom inset. From the page's one size, never
/// from a reader's own: that is the one a keyboard could still be in.
func fourfoldOverlaySize(view: CGSize, bottomInset: CGFloat) -> CGSize { CGSize(width: view.width, height: max(0, view.height - max(0, bottomInset))) }

/// §2.1 / §2.5 / §2.6: the ONE deciding function. `view` from `fourfoldPageViewSize`.
/// FOURFOLD MINIS §3.1: a Mini's page is `.phone` at every size, laid out above the bottom inset; Fourfold's never is. `insetLeading` / `insetTrailing`: that side of `view` has a safe-area inset beyond it. `app`: the page keeps room for the app's
/// transport row, which `FourfoldAppView` draws over it from this same value.
func fourfoldPageSizing(view: CGSize, bottomInset: CGFloat, compactMode: EuclideousCompactMode, product: FourfoldProduct = .current,
                        insetLeading: Bool = false, insetTrailing: Bool = false, app: Bool = false) -> FourfoldPageSizing {
    let inset = max(0, bottomInset), phone = product.isMini
    guard view.width.isFinite, view.height.isFinite, view.width > 0, view.height > 0 else {
        if phone {
            let L = euclideousPhoneLayout(EuclideousPhoneRoom(size: euclideousPhoneMinSize(.upright, app: app, bar: product.features.gridBar, split: product.features.split), app: app, key: product == .miniMelodic, bar: product.features.gridBar, split: product.features.split))
            return FourfoldPageSizing(view: .zero, bottomInset: inset, known: false, sizeClass: .phone, fit: L.fit, phone: L)
        }
        let ref = EuclideousScaleToFit.landscapeRef
        return FourfoldPageSizing(view: .zero, bottomInset: inset, known: false, sizeClass: .full,
                                  fit: EuclideousScaleFit(renderSize: ref, scale: 1, origin: .zero, scaled: false))
    }
    if phone {
        let L = euclideousPhoneLayout(EuclideousPhoneRoom(size: CGSize(width: view.width, height: max(1, view.height - inset)), insetLeading: insetLeading, insetTrailing: insetTrailing, app: app, key: product == .miniMelodic, bar: product.features.gridBar, split: product.features.split))
        return FourfoldPageSizing(view: view, bottomInset: inset, known: true, sizeClass: .phone, fit: L.fit, phone: L)
    }
    let cls = euclideousSizeClass(size: view, compactMode: compactMode)
    let fit = euclideousScaleToFit(view, ref: cls == .compact ? EuclideousScaleToFit.compactRef : nil)
    return FourfoldPageSizing(view: view, bottomInset: inset, known: true, sizeClass: cls, fit: fit)
}

/// §2.9: the size the host's view controller says the page should fill — its bounds less the top / leading / trailing safe-area
/// insets (UIKit's, which never include the keyboard). Compared with what SwiftUI laid the page out for.
func fourfoldPageExpectedView(bounds: CGSize, insetTop: CGFloat, insetLeft: CGFloat, insetRight: CGFloat) -> CGSize {
    CGSize(width: max(0, bounds.width - insetLeft - insetRight), height: max(0, bounds.height - insetTop))
}
/// §2.9: do the two sizes differ? (Half a point of rounding is not a difference.)
func fourfoldPageSizeDiffers(_ a: CGSize, _ b: CGSize) -> Bool { abs(a.width - b.width) > 0.5 || abs(a.height - b.height) > 0.5 }

/// §3 test 6: what each pass of the page was given, kept only while a test asks for it (`on`). Main thread only.
enum FourfoldPageSizeRecorder {
    struct Pass: Equatable { var sizing: FourfoldPageSizing; var pageGeo: CGSize }
    static var on = false
    static var passes: [Pass] = []
    @discardableResult static func record(_ sizing: FourfoldPageSizing, pageGeo: CGSize) -> Bool {
        if on { passes.append(Pass(sizing: sizing, pageGeo: pageGeo)) }
        return on
    }
}

/// §2.1: the page's bottom margin inset. `reader` is what SwiftUI reports (keyboard already ignored); `host` is the bottom safe-area inset the host's
/// view controller measured with UIKit, which never includes a keyboard — nil where nothing measures it (the standalone app). The smaller wins.
func fourfoldPageBottomInset(reader: CGFloat, host: CGFloat?) -> CGFloat {
    let r = max(0, reader.isFinite ? reader : 0)
    guard let h = host, h.isFinite else { return r }
    return min(r, max(0, h))
}
