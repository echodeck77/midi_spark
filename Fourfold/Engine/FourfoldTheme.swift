//  FourfoldTheme.swift — LIGHT MODE SPIKE (2026-12-13): the page's colours are written as DARK hexes everywhere (about
//  940 literals); this file is the one place that says what each becomes in the light appearance. Foundation-only so the
//  macOS test target sees it. The view side (`Color(hex:)` in SharedUIHelpers.swift) asks here; no call site changes.
//
//  The first draft is a LIGHTNESS FLIP: hue and saturation kept, lightness mirrored (L → 1 − L). The scheme is a ramp of
//  blue-greys plus a few accents, so text/ink/fill/selected keep their contrast relationships when mirrored. A value the
//  flip gets wrong is corrected in `fourfoldLightOverrides` (dark hex → light hex), which wins over the flip.

import Foundation

/// The appearance setting: a device-wide display preference in UserDefaults (not in a session or a preset, no undo).
enum FourfoldAppearance: Int, CaseIterable {
    case dark = 0, light = 1, system = 2
    static let key = "fourfold.appearance"
    var name: String { self == .dark ? "DARK" : (self == .light ? "LIGHT" : "SYSTEM") }
}

/// Hand corrections to the flip: dark hex → the light hex to use instead. Empty in the first draft.
let fourfoldLightOverrides: [UInt32: UInt32] = [:]

/// The light-appearance counterpart of a dark-scheme colour (0xRRGGBB).
func fourfoldLightHex(_ dark: UInt32) -> UInt32 {
    let rgb = dark & 0xFFFFFF
    if let o = fourfoldLightOverrides[rgb] { return o }
    let r = Double((rgb >> 16) & 0xFF) / 255, g = Double((rgb >> 8) & 0xFF) / 255, b = Double(rgb & 0xFF) / 255
    let mx = max(r, g, b), mn = min(r, g, b), l = (mx + mn) / 2, d = mx - mn
    var h = 0.0, s = 0.0
    if d > 0 {
        s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
        if mx == r { h = (g - b) / d + (g < b ? 6 : 0) } else if mx == g { h = (b - r) / d + 2 } else { h = (r - g) / d + 4 }
        h /= 6
    }
    var l2 = 1 - l
    func channel(_ p: Double, _ q: Double, _ t0: Double) -> Double {
        var t = t0
        if t < 0 { t += 1 }
        if t > 1 { t -= 1 }
        if t < 1.0 / 6 { return p + (q - p) * 6 * t }
        if t < 0.5 { return q }
        if t < 2.0 / 3 { return p + (q - p) * (2.0 / 3 - t) * 6 }
        return p
    }
    var r2 = l2, g2 = l2, b2 = l2
    func build() {
        r2 = l2; g2 = l2; b2 = l2
        guard s > 0 else { return }
        let q = l2 < 0.5 ? l2 * (1 + s) : l2 + s - l2 * s, p = 2 * l2 - q
        r2 = channel(p, q, h + 1.0 / 3); g2 = channel(p, q, h); b2 = channel(p, q, h - 1.0 / 3)
    }
    build()
    // A BRIGHT ACCENT (a lane colour, cyan, amber): the plain mirror leaves yellow and green too pale to read on a light
    // card, so it is darkened further until its luminance is at most `accentMaxLuminance` (about 3.5:1 on the light card).
    if l >= 0.5 && s > 0.35 {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let accentMaxLuminance = 0.19
        while l2 > 0.05 && 0.2126 * lin(r2) + 0.7152 * lin(g2) + 0.0722 * lin(b2) > accentMaxLuminance { l2 -= 0.01; build() }
    }
    func byte(_ v: Double) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
    return (byte(r2) << 16) | (byte(g2) << 8) | byte(b2)
}
