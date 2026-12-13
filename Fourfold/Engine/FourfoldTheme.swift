//  FourfoldTheme.swift — LIGHT MODE SPIKE (2026-12-13): the page's colours are written as DARK hexes everywhere (about
//  940 literals); this file is the one place that says what each becomes in the light appearance. Foundation-only so the
//  macOS test target sees it. The view side (`Color(hex:)` in SharedUIHelpers.swift) asks here; no call site changes.
//
//  LIGHT MODE PASS 1 (2026-12-13): a colour with a ROLE has a named light value — `fourfoldLightTable` pairs each such dark hex
//  with it (the §1 tokens in StyleTokens.swift, the lane roles, the riff map and stack ramp). Only a colour no role names
//  falls back to the LIGHTNESS MIRROR (hue and saturation kept, L → 1 − L).

import Foundation

/// The appearance setting: a device-wide display preference in UserDefaults (not in a session or a preset, no undo).
enum FourfoldAppearance: Int, CaseIterable {
    case dark = 0, light = 1, system = 2
    static let key = "fourfold.appearance"
    var name: String { self == .dark ? "DARK" : (self == .light ? "LIGHT" : "SYSTEM") }
}


/// The light-appearance counterpart of a dark-scheme colour (0xRRGGBB): its NAMED light value (`fourfoldLightTable`) if it
/// has one, else the lightness mirror.
func fourfoldLightHex(_ dark: UInt32) -> UInt32 {
    let rgb = dark & 0xFFFFFF
    if let named = fourfoldLightTable[rgb] { return named }
    return fourfoldMirroredHex(rgb)
}

/// The FALLBACK for a colour no role names: hue and saturation kept, lightness mirrored (L → 1 − L), and a bright accent
/// darkened further so it reads on a light card.
func fourfoldMirroredHex(_ dark: UInt32) -> UInt32 {
    let rgb = dark & 0xFFFFFF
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

// MARK: - LIGHT MODE PASS 1 (2026-12-13): the table of named light values

/// LIGHT MODE PASS 1 — dark hex → light hex, for every colour that has a NAMED light value: the §1 tokens (and the older
/// literals that hold the same role), the lane colours (a bare lane hex reads as lane INK), the lane strip's hit and rest
/// tones, and the riff map / stack ramp (§6: each dark table entry pairs with the light table's entry for the same cell, so
/// every chip, bar and arrow that reads those tables follows with no change of its own). `fourfoldLightHex` asks here first;
/// the lightness mirror below is only the fallback for a colour no role names. Built once.
let fourfoldLightTable: [UInt32: UInt32] = {
    typealias T = FourfoldStyle.Tone
    var t: [UInt32: UInt32] = [:]
    func hex(_ c: EuclideousRGB) -> UInt32 { (UInt32(c.r) << 16) | (UInt32(c.g) << 8) | UInt32(c.b) }
    // §6 maps and ramps (first, so a token that happened to share a hex would win below)
    for column in 1...8 { for rank in 1...8 { t[hex(riffMapFaint(column: column, rank: rank))] = hex(riffMapLightFaint(column: column, rank: rank)) } }
    for column in 1...8 { for rank in 1...8 { t[hex(riffMapColour(column: column, rank: rank))] = hex(riffMapLightColour(column: column, rank: rank)) } }
    for rank in 1...8 { t[hex(stackRankColour(rank: rank))] = hex(stackRankLightColour(rank: rank)) }
    t[hex(RiffMapTuning.emptyFill)] = hex(RiffMapTuning.lightEmptyFill)
    // §5 lanes: the strip's hit gradient runs fill 2 → fill (Paul 2026-12-13); a bare lane hex is lane ink
    for lane in 0..<4 {
        t[hex(stripHitMidColour(lane: lane))] = FourfoldLaneTone.lightHex(lane: lane, role: .fill2)
        t[hex(stripHitColour(lane: lane, atPlayhead: false))] = FourfoldLaneTone.lightHex(lane: lane, role: .fill)
        t[hex(stripHitColour(lane: lane, atPlayhead: true))] = FourfoldLaneTone.lightHex(lane: lane, role: .fill)
        t[FourfoldLaneTone.dark[lane]] = FourfoldLaneTone.lightHex(lane: lane, role: .ink)
    }
    // older literals that hold a token's role (the pre-style-pass values, and the per-panel copies)
    for d: UInt32 in [0x15161A] { t[d] = T.ground.light }
    for d: UInt32 in [0x1B1D23, 0x1D1F24, 0x1B1D22, 0x1A1C21, 0x15171C, 0x1D1E22] { t[d] = T.card.light }
    for d: UInt32 in [0x2A2D34, 0x22252C, 0x24262C, 0x22242A, 0x25272C] { t[d] = T.control.light }
    for d: UInt32 in [0xEDEFF3] { t[d] = T.selectedFill.light }
    for d: UInt32 in [0xAAB0BA] { t[d] = T.label.light }
    for d: UInt32 in [0x8A909A] { t[d] = T.key.light }
    for d: UInt32 in [0x474D59, 0x5B616D] { t[d] = T.staticMark.light }
    for d: UInt32 in [0x3A3D44, 0x31353F] { t[d] = T.restA.light }       // the strip's rest under the playhead; RATCH/VEL beat group A
    for d: UInt32 in [0x27292E, 0x272B33] { t[d] = T.restB.light }       // the strip's rest cell; RATCH/VEL beat group B
    for d: UInt32 in [0xF5B54A] { t[d] = T.amber.light }
    for d: UInt32 in [0xFFFFFF] { t[d] = T.sounding.light }             // a white playhead is a sounding mark (§7.1)
    for d: UInt32 in [0x141518, 0x16171A, 0x151518] { t[d] = T.onFill.light }   // ink on riff-map chips and light grey ranks (§4.4)
    for d: UInt32 in [0xE4E6EA, 0xECECEE] { t[d] = 0xFFFFFF }           // light ink on the dark grey ranks (§6.4)
    // §1 the tokens (last: they win)
    for tone in [T.ground, T.pageGround, T.card, T.control, T.controlPressed, T.selectedFill, T.selectedInk, T.value, T.label, T.key,
                 T.disabled, T.staticMark, T.restA, T.restB, T.amber, T.tapeDot] { t[tone.dark] = tone.light }
    return t
}()
