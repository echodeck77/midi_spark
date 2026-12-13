//  FourfoldMark.swift
//  The FOURFOLD mark in the header (the brand's Tilt mark), the lanes' on-screen colours, and the toggle-trait helper the page's buttons share.
//  (This file held the header's output rings until THE NINE PORTS, 2026-10-26 — a note's port is fixed by its lane and layer, so there is nothing to toggle there.)
//
//  SwiftUI-only on purpose (GridUI seam rule: no UIKit, no AU frameworks), like `WalkTagPainter.swift`.

import SwiftUI

enum EuclideousRingPalette {
    /// The lanes' own on-screen colours (lane 1 top-left … lane 4 bottom-right) — the settings sheet's lane colours (they were the old four-square mark's too).
    static let laneMark: [Color] = [Color(hex: 0xF25959), Color(hex: 0x59BFF2), Color(hex: 0xF2BF40), Color(hex: 0x8CD973)]
}

/// The FOURFOLD mark in the header — TILT (Paul 2026-12-12: "every fourfold logo … updated to the latest design"; it was four 5.5 pt lane-colour
/// squares): the brand mark's eight faces (`FourfoldTiltMark`, = Design/Brand/fourfold-mark.svg) scaled to the header slot's height. The view keeps
/// the slot's 13 × 13 layout frame, so the header's frames are unchanged; the mark is 1.225 × as wide and its extra width lies in the gap before the wordmark.
struct FourfoldMark: View {
    var body: some View {
        let h = EuclideousHeaderMetrics.markSize, w = EuclideousHeaderMetrics.markDrawnWidth
        Canvas { ctx, size in
            let k = size.height / FourfoldTiltMark.size.height
            for face in FourfoldTiltMark.faces {
                var p = Path()
                p.addLines(face.points.map { CGPoint(x: $0.x * k, y: $0.y * k) })
                p.closeSubpath()
                ctx.fill(p, with: .color(Color.fourfoldFixed(face.hex)))   // LIGHT MODE PASS 1 §8.2: the logo is as built in both appearances
            }
        }
        .frame(width: w, height: h)
        .frame(width: h, height: h, alignment: .leading)   // the slot: the header lays out 13 × 13, as before
        .accessibilityHidden(true)
    }
}

extension View {
    /// A TOGGLE trait where the OS has one (`.isToggle` is iOS 17 / macOS 14); older systems keep the `.isButton` trait the call site adds and the "on"/"off" word in the value.
    @ViewBuilder func ringToggleTrait() -> some View {
        if #available(iOS 17.0, macOS 14.0, *) { self.accessibilityAddTraits(.isToggle) } else { self }
    }
}
