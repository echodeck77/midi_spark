//  SharedUIHelpers.swift
//  FOURFOLD (2026-10-23, Step 1a) — four small helpers that used to live in GridUI.swift (the 8x8 grid widgets) but are needed by the Fourfold page and the AU class too.
//  Moved here verbatim so the Fourfold targets need not compile GridUI.swift. No behaviour change.

import SwiftUI
import UIKit
import os

extension Color {
    /// 0xRRGGBB → Color. Used for the 16 canonical Machine hexes (do not "harmonise" them, §ui-guide).
    /// LIGHT MODE: the hex is the DARK-scheme value; the colour follows the appearance (see `fourfoldThemed`).
    init(hex: UInt32) { self = Color.fourfoldThemed(hex) }
    /// LIGHT MODE PASS 1 §1.1: a token, with its own value for each appearance.
    init(tone: FourfoldTone, alpha: Double = 1) { self = Color.fourfoldThemed(dark: tone.dark, light: tone.light, darkAlpha: alpha, lightAlpha: alpha) }

    /// THE ONE SWITCH POINT: every hex colour on the page comes through here. The result follows the appearance: the given
    /// hex in dark, and in light the value `fourfoldLightHex` names for it (a §1 token's light value, a lane role, a map
    /// entry — or, for a colour no role names, its lightness mirror).
    static func fourfoldThemed(_ hex: UInt32, alpha: Double = 1) -> Color {
        fourfoldThemed(dark: hex, light: fourfoldLightHex(hex), darkAlpha: alpha, lightAlpha: alpha)
    }
    /// A colour written as 0…1 dark-scheme components (the app bar, the lane accents and a few older sites). In DARK it is
    /// those exact components, as it was before light mode existed (rounding them to a hex first moved some pixels by one
    /// level); in light it is the named or mirrored value of its nearest hex.
    static func fourfoldThemed(red: Double, green: Double, blue: Double, alpha: Double = 1) -> Color {
        func b(_ v: Double) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        let hex = (b(red) << 16) | (b(green) << 8) | b(blue)
        let key = FourfoldComponentKey(r: red.bitPattern, g: green.bitPattern, b: blue.bitPattern, a: alpha.bitPattern)
        os_unfair_lock_lock(&fourfoldThemeLock); defer { os_unfair_lock_unlock(&fourfoldThemeLock) }
        if let c = fourfoldComponentCache[key] { return c }
        let d = UIColor(red: CGFloat(red), green: CGFloat(green), blue: CGFloat(blue), alpha: CGFloat(alpha)), l = UIColor(fourfoldRGB: fourfoldLightHex(hex), alpha: alpha)
        let c = Color(UIColor { $0.userInterfaceStyle == .light ? l : d })
        fourfoldComponentCache[key] = c
        return c
    }
    /// The explicit pair: `dark` at `darkAlpha` in the dark appearance, `light` at `lightAlpha` in the light one. Cached per
    /// combination, so a painter that asks 60 times a second gets the same object back and allocates nothing.
    static func fourfoldThemed(dark: UInt32, light: UInt32, darkAlpha: Double = 1, lightAlpha: Double = 1) -> Color {
        let key = FourfoldThemeKey(dark: dark & 0xFFFFFF, light: light & 0xFFFFFF, da: UInt16(max(0, min(1, darkAlpha)) * 65535), la: UInt16(max(0, min(1, lightAlpha)) * 65535))
        os_unfair_lock_lock(&fourfoldThemeLock); defer { os_unfair_lock_unlock(&fourfoldThemeLock) }
        if let c = fourfoldThemeCache[key] { return c }
        let d = UIColor(fourfoldRGB: dark, alpha: darkAlpha), l = UIColor(fourfoldRGB: light, alpha: lightAlpha)
        let c = Color(UIColor { $0.userInterfaceStyle == .light ? l : d })
        fourfoldThemeCache[key] = c
        return c
    }
    /// LIGHT MODE PASS 1 §10 test 3: a faint OVERLAY mark (a grid line, a divider, a highlight) — white at `alpha` in dark, as
    /// built; the value ink at the same alpha in light, where a white overlay would vanish.
    static func fourfoldOverlay(_ alpha: Double) -> Color { fourfoldThemed(dark: 0xFFFFFF, light: FourfoldStyle.Tone.value.light, darkAlpha: alpha, lightAlpha: alpha) }
    /// A SHADE (a scrim behind a pop-up, a drop shadow) — black at `alpha` in dark, as built; the value ink in light (§3.4:
    /// nothing in light is pure black).
    static func fourfoldShade(_ alpha: Double) -> Color { fourfoldThemed(dark: 0x000000, light: FourfoldStyle.Tone.value.light, darkAlpha: alpha, lightAlpha: alpha) }
    /// LANE STRIP TIDY §8: a strip colour given for both appearances (`LaneStripTidy.Pair`).
    init(tidy p: LaneStripTidy.Pair) { self = Color.fourfoldThemed(dark: p.dark, light: p.light, darkAlpha: p.darkAlpha, lightAlpha: p.lightAlpha) }
    /// A colour that is the SAME in both appearances (the logo's faces, §8.2).
    static func fourfoldFixed(_ hex: UInt32, alpha: Double = 1) -> Color { fourfoldThemed(dark: hex, light: hex, darkAlpha: alpha, lightAlpha: alpha) }

    /// LIGHT MODE PASS 1 §5: a lane colour read through a ROLE. `self` is one of the four lane colours (as the page passes
    /// them down). In dark the result is the lane's hex at `dark` opacity — exactly what the site drew before; in light it is
    /// the role's SOLID value (§5.2: no lane hex at opacity over a light ground). Any other colour falls back to
    /// `opacity(dark)` unchanged.
    func lane(_ role: FourfoldLaneRole, dark alpha: Double = 1) -> Color {
        guard let lane = fourfoldLaneIndex[self] else { return alpha >= 1 ? self : opacity(alpha) }
        return Color.fourfoldLaneThemed(lane, role, darkAlpha: alpha, lightAlpha: 1)
    }
    /// The same, with an opacity of its own in light too (a mark that fades: 100 % now, 38 % upcoming).
    func lane(_ role: FourfoldLaneRole, dark alpha: Double, light lightAlpha: Double) -> Color {
        guard let lane = fourfoldLaneIndex[self] else { return alpha >= 1 ? self : opacity(alpha) }
        return Color.fourfoldLaneThemed(lane, role, darkAlpha: alpha, lightAlpha: lightAlpha)
    }
    /// A lane role by lane number (0…3). Dark is the lane accent's exact components, as the page has always drawn it.
    static func fourfoldLaneThemed(_ lane: Int, _ role: FourfoldLaneRole, darkAlpha: Double = 1, lightAlpha: Double = 1) -> Color {
        fourfoldLaneThemed(lane, light: FourfoldLaneTone.lightHex(lane: max(0, min(3, lane)), role: role), darkAlpha: darkAlpha, lightAlpha: lightAlpha)
    }
    /// LANE STRIP TIDY 5.2 / 8.4: the same, with a light value that is no role's (the strip's playing hit). Dark is still the lane accent's exact components.
    static func fourfoldLaneThemed(_ lane: Int, light: UInt32, darkAlpha: Double = 1, lightAlpha: Double = 1) -> Color {
        let l = max(0, min(3, lane)), comp = euclideousLaneAccentComponents[l]
        let key = FourfoldThemeKey(dark: UInt32(l) | 0xFF000000, light: light & 0xFFFFFF, da: UInt16(max(0, min(1, darkAlpha)) * 65535), la: UInt16(max(0, min(1, lightAlpha)) * 65535))
        os_unfair_lock_lock(&fourfoldThemeLock); defer { os_unfair_lock_unlock(&fourfoldThemeLock) }
        if let c = fourfoldThemeCache[key] { return c }
        let d = UIColor(red: CGFloat(comp.r), green: CGFloat(comp.g), blue: CGFloat(comp.b), alpha: CGFloat(darkAlpha)), lt = UIColor(fourfoldRGB: key.light, alpha: lightAlpha)
        let c = Color(UIColor { $0.userInterfaceStyle == .light ? lt : d })
        fourfoldThemeCache[key] = c
        return c
    }
}
/// The four lane colours as the switch hands them out (lane 1…4) — what `Color.lane(_:dark:)` recognises.
let fourfoldLaneColours: [Color] = euclideousLaneAccentComponents.map { Color.fourfoldThemed(red: $0.r, green: $0.g, blue: $0.b) }
/// Both spellings of a lane colour (the accent's components, and its hex) → the lane number.
let fourfoldLaneIndex: [Color: Int] = {
    var t: [Color: Int] = [:]
    for l in 0..<4 { t[fourfoldLaneColours[l]] = l; t[Color.fourfoldThemed(FourfoldLaneTone.dark[l])] = l }
    return t
}()
private struct FourfoldComponentKey: Hashable { let r: UInt64, g: UInt64, b: UInt64, a: UInt64 }
private var fourfoldComponentCache: [FourfoldComponentKey: Color] = [:]
private struct FourfoldThemeKey: Hashable { let dark: UInt32, light: UInt32, da: UInt16, la: UInt16 }
private var fourfoldThemeLock = os_unfair_lock()
private var fourfoldThemeCache: [FourfoldThemeKey: Color] = [:]
private extension UIColor {
    convenience init(fourfoldRGB h: UInt32, alpha: Double) {
        self.init(red: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255, blue: CGFloat(h & 0xFF) / 255, alpha: CGFloat(alpha))
    }
}

/// Canonical Machine hexes, in machineIDs / bank order (docs/ui-port-guide.md). Index = machine index.
let machineHexes: [UInt32] = [
    0xFFC53D, 0xFF7A1A, 0xFF4B33, 0xC2244B, 0xFF4D9E, 0xFFA8B8, 0xB44DFF, 0x7A3DF0,
    0x5566FF, 0x38A6FF, 0x25E0F0, 0x148F80, 0x7BF2CE, 0x2ECC5E, 0xC6F23D, 0x4C6E8F,   // [15] SLATE (was BRONZE 0xC9A227 — too close to GOLD, user 2026-08-09)
]

// BUILD's STAGE-THE-GRID variations are REAL machine IDs given a custom hue near their source (a new, distinguishable
// machine — not a shade drawn over the source). Session-scoped, like the rest of the BUILD workspace. (Paul 2026-08-15)
var machineHueOverride: [String: UInt32] = [:]


// HEADER MASTER SOLO (Paul 2026-11-21): the PLAY RIFF / PLAY STACK masters tell a TAP from a HOLD exactly the way the MIX
// S buttons do (`EuclideousMixV2EmitterTouch` — the solo ferry's `EuclideousRingPress`, 0.3 s): release before 0.3 s is a
// TAP (toggle the master); at 0.3 s `onHold(true)` fires and the part is soloed across all four lanes until the finger lifts
// (`onHold(false)`). No drag-cancel — a slide-off still counts by its duration; a system-cancelled touch ends as a hold would.
struct EuclideousHeaderMasterTouch: View {
    let onTapToggle: () -> Void
    let onHold: (Bool) -> Void
    @State private var press = EuclideousRingPress()
    @State private var holdTask: Task<Void, Never>? = nil
    @GestureState private var touching = false
    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($touching) { _, t, _ in t = true }
                    .onChanged { _ in
                        guard !press.down else { return }
                        press.touchDown()
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: UInt64(EuclideousRingPress.holdSeconds * 1_000_000_000))
                            guard !Task.isCancelled else { return }
                            if case .holdBegan = press.holdTimerFired() { onHold(true) }
                        }
                    }
                    .onEnded { _ in finish(ended: true) }
            )
            .onChange(of: touching) { t in
                guard !t else { return }
                Task { @MainActor in if press.down { finish(ended: false) } }
            }
            .onDisappear { if press.down { finish(ended: false) } }
            .accessibilityHidden(true)
    }
    private func finish(ended: Bool) {
        holdTask?.cancel(); holdTask = nil
        switch ended ? press.touchEnded() : press.touchCancelled() {
        case .tap: onTapToggle()
        case .holdEnded, .holdBegan: onHold(false)
        case .none: break
        }
    }
}

/// LIGHT MODE SPIKE (2026-12-13): applies the APPEARANCE setting to the WINDOW the page sits in (the app's, or the plug-in's
/// own window inside a host), so the page, its pop-ups and the system sheets all change together and at once. SwiftUI's
/// `preferredColorScheme` did not change a running page on the iPad (Paul 2026-12-13), so the window is set directly.
struct FourfoldAppearanceAnchor: UIViewRepresentable {
    let raw: Int
    final class Anchor: UIView {
        var raw = FourfoldAppearance.dark.rawValue { didSet { apply() } }
        override func didMoveToWindow() { super.didMoveToWindow(); apply() }
        func apply() {
            // RELEASE IS DARK ONLY (Paul 2026-12-16): light mode is unfinished, so a Release build pins the window dark whatever is stored;
            // Debug builds keep the APPEARANCE setting for the work in progress. The settings row and the app's Info.plist follow the same split.
            #if !DEBUG
            if let w = window, w.overrideUserInterfaceStyle != .dark { w.overrideUserInterfaceStyle = .dark }
            return
            #else
            let style: UIUserInterfaceStyle = raw == FourfoldAppearance.light.rawValue ? .light : (raw == FourfoldAppearance.system.rawValue ? .unspecified : .dark)
            if let w = window, w.overrideUserInterfaceStyle != style { w.overrideUserInterfaceStyle = style }
            #endif
        }
    }
    func makeUIView(context: Context) -> Anchor { let v = Anchor(); v.isUserInteractionEnabled = false; v.raw = raw; return v }
    func updateUIView(_ v: Anchor, context: Context) { if v.raw != raw { v.raw = raw } else { v.apply() } }
}

/// LIGHT MODE PASS 1 §2.2: a control's LIP — in light mode only, a hard 1 pt shadow under a control so a white control reads
/// as raised off its card. Dark draws nothing (the colour is clear there).
extension View {
    /// `raised` false = no lip (a SELECTED fill inside a container takes none, §2.2).
    func fourfoldLip(_ raised: Bool = true) -> some View {
        shadow(color: raised ? Color.fourfoldThemed(dark: 0x000000, light: FourfoldStyle.lipInk, darkAlpha: 0, lightAlpha: FourfoldStyle.lipAlpha) : .clear, radius: 0, x: 0, y: FourfoldStyle.lipOffset)
    }
}
