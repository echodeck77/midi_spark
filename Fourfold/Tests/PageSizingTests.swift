//  PageSizingTests.swift
//  PAGE HEIGHT (ferry 2026-12-24): the page's ONE size (`fourfoldPageSizing`, Fourfold/UI/FourfoldPageSizing.swift). The fault was a page framed to the
//  view's full height whose boxes were laid out above the KEYBOARD's inset; these pin the pure half of the rule. What SwiftUI and the keyboard really do
//  is proven in a simulator by `Scripts/fourfold-harness/page-height.sh` and `FourfoldPageHeightUITests`.

import XCTest

final class PageSizingTests: XCTestCase {
    private let L = EuclideousScaleToFit.landscapeRef, P = EuclideousScaleToFit.portraitRef

    /// §2.8: at every size the page worked at before, the sizing is exactly what the page computed for itself before (class, then scale).
    func testSizingIsWhatThePageComputedBeforeAtEverySize() {
        var sizes = [L, P, CGSize(width: 900, height: 600), CGSize(width: 760, height: 480), CGSize(width: 480, height: 760), CGSize(width: 1376, height: 1032), CGSize(width: 1210, height: 834), CGSize(width: 1190, height: 330)]
        for w in stride(from: 300, through: 1500, by: 97) { for h in stride(from: 250, through: 1400, by: 83) { sizes.append(CGSize(width: w, height: h)) } }
        for mode in [EuclideousCompactMode.off, .auto, .always] {
            for s in sizes {
                let z = fourfoldPageSizing(view: s, bottomInset: 0, compactMode: mode)
                let cls = euclideousSizeClass(size: s, compactMode: mode)
                XCTAssertTrue(z.known); XCTAssertEqual(z.view, s); XCTAssertEqual(z.sizeClass, cls, "\(s) \(mode)")
                XCTAssertEqual(z.fit, euclideousScaleToFit(s, ref: cls == .compact ? EuclideousScaleToFit.compactRef : nil), "\(s) \(mode)")
            }
        }
        for s in [L, P] {   // the two references: the real size at 1×
            let z = fourfoldPageSizing(view: s, bottomInset: 0, compactMode: .off)
            XCTAssertEqual(z.fit, EuclideousScaleFit(renderSize: s, scale: 1, origin: .zero, scaled: false))
        }
    }

    /// The view the page fills is the reader's size with the bottom zone added back; the inset stays a margin (max(16, inset)), never a loss of height.
    func testTheViewIsTheSafeSizePlusTheBottomInset() {
        XCTAssertEqual(fourfoldPageViewSize(safeSize: CGSize(width: 1190, height: 706), bottomInset: 20), L)
        XCTAssertEqual(fourfoldPageViewSize(safeSize: L, bottomInset: 0), L)
        XCTAssertEqual(fourfoldPageViewSize(safeSize: L, bottomInset: -5), L, "a negative inset is no inset")
        XCTAssertEqual(fourfoldPageViewSize(safeSize: CGSize(width: -3, height: -9), bottomInset: 0), .zero)
        let z = fourfoldPageSizing(view: L, bottomInset: 20, compactMode: .off)
        XCTAssertEqual(z.bottomInset, 20); XCTAssertEqual(z.fit.renderSize, L)
        XCTAssertEqual(euclideousPageLayout(size: z.fit.renderSize, bottomInset: z.bottomInset).seq.maxY, 726 - 20, accuracy: 0.01)
    }

    /// The bug report, in numbers: the keyboard's 412 handed to the page as a bottom margin puts the last panel's foot at 314 in a 726 pt view, with the
    /// class and scale still FULL at 1×. The page's own layout function still does that when given such an inset — so the root must never give it one.
    func testTheBugReportsNumbersComeFromAKeyboardInsetUsedAsTheBottomMargin() {
        let squashed = euclideousPageLayout(size: L, bottomInset: 412)
        XCTAssertEqual(squashed.seq.maxY, 314, accuracy: 0.01, "the last panel ends 314 below the view's top")
        XCTAssertEqual(squashed.lanes[0].height, 103, accuracy: 1.5, "lane cards about 103 tall")
        XCTAssertEqual(squashed.box.height, 121, accuracy: 1.5, "the right-hand panels about 121")
        XCTAssertEqual(euclideousScaleToFit(L).scale, 1); XCTAssertFalse(euclideousScaleToFit(L).scaled)
        XCTAssertEqual(euclideousPageLayout(size: L, bottomInset: 0).seq.maxY, 710, accuracy: 0.01, "and where it belongs: 16 above the view's foot")
    }

    /// §2.6: a view that really is 1190 × 330 is scaled to fit (release builds have no COMPACT), and goes COMPACT where that is switched on.
    func testAViewThatReallyIsSmallIsScaledOrCompact() {
        let small = CGSize(width: 1190, height: 330)
        let z = fourfoldPageSizing(view: small, bottomInset: 0, compactMode: .off)
        XCTAssertEqual(z.sizeClass, .full); XCTAssertTrue(z.fit.scaled); XCTAssertEqual(z.fit.renderSize, L)
        XCTAssertEqual(z.fit.scale, 330.0 / 726.0, accuracy: 1e-9)
        XCTAssertEqual(z.fit.origin.x, (1190 - 1190 * z.fit.scale) / 2, accuracy: 1e-6); XCTAssertEqual(z.fit.origin.y, 0, accuracy: 1e-6)
        let c = fourfoldPageSizing(view: small, bottomInset: 0, compactMode: .auto)
        XCTAssertEqual(c.sizeClass, .compact); XCTAssertEqual(c.fit.renderSize, EuclideousScaleToFit.compactRef)
    }

    /// §2.5: no size yet ⇒ not known (the root draws the background only), with a harmless placeholder to lay out at.
    func testNoSizeIsNotKnown() {
        for s in [CGSize.zero, CGSize(width: 1190, height: 0), CGSize(width: 0, height: 726), CGSize(width: -4, height: 500), CGSize(width: CGFloat.nan, height: 500), CGSize(width: 800, height: CGFloat.infinity)] {
            let z = fourfoldPageSizing(view: s, bottomInset: 0, compactMode: .auto)
            XCTAssertFalse(z.known, "\(s)"); XCTAssertEqual(z.view, .zero); XCTAssertEqual(z.fit.renderSize, L); XCTAssertEqual(z.fit.scale, 1); XCTAssertEqual(z.sizeClass, .full)
        }
    }

    /// §3.5 / §2.1, the pure half: whatever sizes came before, the sizing for the last size is the sizing of a fresh page at that size (nothing is carried over).
    func testFiveHundredRandomSequencesEndAtTheFreshSizing() {
        struct RNG { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }
        for seed in 1...500 {
            var r = RNG(s: UInt64(seed))
            var size = CGSize.zero, inset: CGFloat = 0, last = fourfoldPageSizing(view: size, bottomInset: inset, compactMode: .off)
            let mode: EuclideousCompactMode = [.off, .auto, .always][Int(r.next() % 3)]
            for _ in 0..<(4 + Int(r.next() % 12)) {
                switch r.next() % 5 {
                case 0: size = CGSize(width: size.height, height: size.width)                                   // rotate
                case 1: size = .zero                                                                            // hidden before it has a size
                case 2: inset = CGFloat(r.next() % 3) * 10                                                      // the home-indicator zone comes and goes
                default: size = CGSize(width: CGFloat(200 + r.next() % 1400), height: CGFloat(200 + r.next() % 1200))
                }
                last = fourfoldPageSizing(view: fourfoldPageViewSize(safeSize: CGSize(width: size.width, height: max(0, size.height - inset)), bottomInset: size.height > 0 ? inset : 0), bottomInset: inset, compactMode: mode)
            }
            let fresh = fourfoldPageSizing(view: size.height > 0 && size.width > 0 ? size : .zero, bottomInset: inset, compactMode: mode)
            XCTAssertEqual(last.fit, fresh.fit, "seed \(seed)"); XCTAssertEqual(last.sizeClass, fresh.sizeClass, "seed \(seed)"); XCTAssertEqual(last.known, fresh.known, "seed \(seed)")
        }
    }

    /// The margin is the real inset: UIKit's figure (no keyboard in it, ever) is the ceiling where a host's view controller measures one.
    func testTheBottomInsetNeverExceedsWhatUIKitMeasured() {
        XCTAssertEqual(fourfoldPageBottomInset(reader: 20, host: nil), 20, "the standalone app: the reader's own")
        XCTAssertEqual(fourfoldPageBottomInset(reader: 20, host: 20), 20)
        XCTAssertEqual(fourfoldPageBottomInset(reader: 412, host: 0), 0, "a keyboard's 412 from the reader is not a margin")
        XCTAssertEqual(fourfoldPageBottomInset(reader: 412, host: 20), 20)
        XCTAssertEqual(fourfoldPageBottomInset(reader: 0, host: 20), 0, "the keyboard covers the home-indicator zone: the reader says 0")
        XCTAssertEqual(fourfoldPageBottomInset(reader: -3, host: nil), 0); XCTAssertEqual(fourfoldPageBottomInset(reader: .nan, host: 9), 0)
    }

    /// The reel page lies above the bottom inset and has the same one size: with no keyboard that is the reader's own, and one the reader still believes in takes nothing from it (its first size came straight from the reader).
    func testTheReelHasThePagesSizeAndNoKeyboardIsTakenOffIt() {
        func reel(reader: CGFloat, inset: CGFloat, host: CGFloat?) -> CGSize { fourfoldOverlaySize(view: fourfoldPageViewSize(safeSize: CGSize(width: 1190, height: reader), bottomInset: inset), bottomInset: fourfoldPageBottomInset(reader: inset, host: host)) }
        XCTAssertEqual(reel(reader: 726, inset: 0, host: 0), L); XCTAssertEqual(reel(reader: 706, inset: 20, host: 20), CGSize(width: 1190, height: 706)); XCTAssertEqual(reel(reader: 706, inset: 20, host: nil), CGSize(width: 1190, height: 706), "the app")
        XCTAssertEqual(reel(reader: 314, inset: 412, host: 0), L); XCTAssertEqual(reel(reader: 314, inset: 412, host: 20), CGSize(width: 1190, height: 706), "the 412 of a keyboard")
        XCTAssertEqual(fourfoldOverlaySize(view: .zero, bottomInset: 20), .zero)
    }

    /// §2.9: what the host's view controller expects the page to fill, and when that counts as different.
    func testTheHostsExpectedViewAndTheDifference() {
        XCTAssertEqual(fourfoldPageExpectedView(bounds: L, insetTop: 0, insetLeft: 0, insetRight: 0), L)
        XCTAssertEqual(fourfoldPageExpectedView(bounds: CGSize(width: 1210, height: 834), insetTop: 24, insetLeft: 10, insetRight: 10), CGSize(width: 1190, height: 810))
        XCTAssertFalse(fourfoldPageSizeDiffers(L, CGSize(width: 1190.4, height: 725.6)))
        XCTAssertTrue(fourfoldPageSizeDiffers(L, CGSize(width: 1190, height: 330)))
    }

    /// §3.6: the recorder keeps a pass only while a test asks.
    func testTheRecorderIsOffUnlessAsked() {
        FourfoldPageSizeRecorder.on = false; FourfoldPageSizeRecorder.passes.removeAll()
        let z = fourfoldPageSizing(view: L, bottomInset: 0, compactMode: .off)
        FourfoldPageSizeRecorder.record(z, pageGeo: L); XCTAssertTrue(FourfoldPageSizeRecorder.passes.isEmpty)
        FourfoldPageSizeRecorder.on = true; FourfoldPageSizeRecorder.record(z, pageGeo: L); XCTAssertEqual(FourfoldPageSizeRecorder.passes.count, 1)
        FourfoldPageSizeRecorder.on = false; FourfoldPageSizeRecorder.passes.removeAll()
    }
}
