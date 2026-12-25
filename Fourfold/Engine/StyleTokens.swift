//  StyleTokens.swift — STYLE PASS 1 (2026-11-17) §1: the page's surface/selected/text tokens, ONE place, every view reads
//  them (no second copy of any value — test 1's source scan enforces it). Foundation-only so the macOS test target sees it.
//  §9: every value here is a named on-device tunable; change them HERE, nowhere else.
//
//  §1.1 ground stays "as built" (the page draws no own ground fill; the recording's #0E0F11 is the host's) — there is
//  deliberately NO ground token to repaint to. Weights live in the views (SwiftUI Font.Weight is not Foundation);
//  §4.1's key weight is `.medium`, applied at each key site, named in the findings.

import CoreGraphics

enum FourfoldStyle {
    // §1.1 surfaces
    static let card: UInt32 = 0x17191E            // cards and panels (was #1B1D23 lane cards / white@3.5 % panels / #17191E pop-ups)
    static let control: UInt32 = 0x23262D          // controls on a card (was, dominantly, #2A2D34)
    static let controlPressed: UInt32 = 0x2E323A   // a control while a touch is down
    // §1.2 selected
    static let selectedFill: UInt32 = 0xDFE3EA
    static let selectedInk: UInt32 = 0x0D0F14
    // §1.3 text
    static let value: UInt32 = 0xF2F4F7
    static let label: UInt32 = 0xB4BAC4            // an unselected button's text
    static let key: UInt32 = 0x959BA6              // a word that names a control and is neither tappable nor a value
    static let disabled: UInt32 = 0x4A4E57
    // §1.4 hairline: 1 pt, the control tone
    static let hairline: UInt32 = 0x23262D
    static let hairlineWidth: CGFloat = 1
    // §5 header (§9 tunables)
    static let iconStroke: CGFloat = 1.6           // custom-path icons; SF Symbols take .medium
    static let tapeDotSize: CGFloat = 5
    static let tapeDot: UInt32 = 0xF0475B
}

/// §3 THE ONE SELECTED LOOK — every tab, segment, switch, token and box reads these four functions (test 2's callers).
/// §3.1 a SEGMENT in a group: selected = the light fill + dark ink; unselected = NO fill of its own (nil — the group's
/// container shows through), label grey. §3.2 a SWITCH drawn as a pill or tile: off = the control tone, never clear.
/// No border in any state — a border that remains at a call site carries STATE (§2.6), not selection.
enum FourfoldSelect {
    static func segmentFill(_ selected: Bool) -> UInt32? { selected ? FourfoldStyle.selectedFill : nil }
    static func segmentInk(_ selected: Bool) -> UInt32 { selected ? FourfoldStyle.selectedInk : FourfoldStyle.label }
    static func switchFill(_ on: Bool) -> UInt32 { on ? FourfoldStyle.selectedFill : FourfoldStyle.control }
    static func switchInk(_ on: Bool) -> UInt32 { on ? FourfoldStyle.selectedInk : FourfoldStyle.label }
}

// MARK: - LIGHT MODE PASS 1 (2026-12-13) §1: every token has a dark value and a light value, from ONE definition
// Views read the token (or a colour whose dark hex the table in FourfoldTheme.swift pairs with one) and never check the
// mode themselves. The dark values are the tokens above, as built. §12: every light value here is a named on-device tunable.

/// A colour with a value for each appearance.
struct FourfoldTone: Equatable {
    let dark: UInt32
    let light: UInt32
}

extension FourfoldStyle {
    /// §1.2–§1.6 — the tokens as dark/light pairs.
    enum Tone {
        // §1.2 surfaces: in light, lightness RISES with height — ground, then card, then control
        static let ground = FourfoldTone(dark: 0x111318, light: 0xD9DCE1)          // the root's and the app bar's ground
        static let pageGround = FourfoldTone(dark: 0x0D0E12, light: 0xD9DCE1)      // the page's own ground (EuclideousPage)
        static let card = FourfoldTone(dark: FourfoldStyle.card, light: 0xEBEDF0)
        static let control = FourfoldTone(dark: FourfoldStyle.control, light: 0xFFFFFF)
        static let controlPressed = FourfoldTone(dark: FourfoldStyle.controlPressed, light: 0xDADDE3)
        static let lanesPanel = FourfoldTone(dark: 0x141518, light: 0xE2E5E9)      // FOURFOLD MINI §5.1: the panel under the phone's lane strips, between the ground and the card. Read as a pair: the same dark hex is also an ink (`onFill`)
        // §1.3 selected: one neutral slate; nothing is pure black
        static let selectedFill = FourfoldTone(dark: FourfoldStyle.selectedFill, light: 0x474C56)
        static let selectedInk = FourfoldTone(dark: FourfoldStyle.selectedInk, light: 0xF7F8FA)
        // §1.4 text
        static let value = FourfoldTone(dark: FourfoldStyle.value, light: 0x15171C)
        static let label = FourfoldTone(dark: FourfoldStyle.label, light: 0x3F444D)
        static let key = FourfoldTone(dark: FourfoldStyle.key, light: 0x626873)
        static let disabled = FourfoldTone(dark: FourfoldStyle.disabled, light: 0xA7ACB5)
        // §1.5 hairline (the same dark hex as control, so a hairline site reads THIS tone, never the bare hex)
        static let hairline = FourfoldTone(dark: FourfoldStyle.hairline, light: 0xD3D7DD)
        // §1.6 marks
        static let staticMark = FourfoldTone(dark: 0x3A3E47, light: 0xA3A8B1)     // ticks, zero lines, rest dots
        static let restA = FourfoldTone(dark: 0x41454F, light: 0xD3D6DC)
        static let restB = FourfoldTone(dark: 0x30333A, light: 0xDFE2E7)
        static let amber = FourfoldTone(dark: 0xFFB454, light: 0x9A5B00)          // warning
        static let sounding = FourfoldTone(dark: 0xF2F4F7, light: 0x15171C)       // §7.1: a sounding / "now" mark
        static let soundingInner = FourfoldTone(dark: 0x0D0F14, light: 0xFFFFFF)  // §7.2: the inner stroke of a double stroke
        /// §4.4: text drawn ON a lane fill, a wash, a riff-map cell or a grey rank — dark ink in both modes.
        static let onFill = FourfoldTone(dark: 0x0D0F14, light: 0x15171C)
        /// §8.1: the tape dot is the same red in both modes.
        static let tapeDot = FourfoldTone(dark: FourfoldStyle.tapeDot, light: FourfoldStyle.tapeDot)
    }
    /// §2.2: a control's lip in light mode — a hard 1 pt shadow under it, so white controls read as raised. Light only.
    static let lipInk: UInt32 = 0x15171C
    static let lipAlpha = 0.12
    static let lipOffset: CGFloat = 1
}

/// §5.1: the four roles every read of a lane colour goes through.
enum FourfoldLaneRole: Int, CaseIterable {
    case ink     // text and numbers, PLAY triangles, value lines, rails, rings, edges, traces, roll notes
    case fill    // a solid lane fill that a mark sits on (hit columns, sounding cells)
    case fill2   // the lighter partner of fill (the top of the strip's hit gradient)
    case wash    // slider fills, lane-tinted tiles
}

/// §1.7: the lane roles' LIGHT values — solid colours of equal lightness across the four lanes (OKLCH: ink L 0.52, fill
/// L 0.83 C 0.09, fill 2 L 0.88 C 0.065, wash L 0.93 C 0.035, each lane's own hue). In dark every role is the lane's own hex
/// at the opacity that use draws today, so dark is unchanged.
enum FourfoldLaneTone {
    /// The four lane hexes (dark): red, blue, yellow, green.
    static let dark: [UInt32] = [0xF25959, 0x59BFF2, 0xF2BF40, 0x8CD973]
    /// [lane][role]: ink, fill, fill 2, wash.
    static let light: [[UInt32]] = [
        [0xAB4140, 0xFDB1AB, 0xFFC7C3, 0xFFDFDD],
        [0x0073A2, 0x8AD2F9, 0xADE0FC, 0xD2EDFC],
        [0x8C6000, 0xE1C482, 0xEBD5A7, 0xF2E7CE],
        [0x3A7B20, 0xAAD69D, 0xC3E2B9, 0xDDEED8],
    ]
    static func lightHex(lane: Int, role: FourfoldLaneRole) -> UInt32 { light[max(0, min(3, lane))][role.rawValue] }
    /// The lane (0…3) a dark hex is the colour of, or nil.
    static func lane(ofDark hex: UInt32) -> Int? { dark.firstIndex(of: hex & 0xFFFFFF) }
}
