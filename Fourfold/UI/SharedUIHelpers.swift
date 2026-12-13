//  SharedUIHelpers.swift
//  FOURFOLD (2026-10-23, Step 1a) — four small helpers that used to live in GridUI.swift (the 8x8 grid widgets) but are needed by the Fourfold page and the AU class too.
//  Moved here verbatim so the Fourfold targets need not compile GridUI.swift. No behaviour change.

import SwiftUI
import UIKit
import os

extension Color {
    /// 0xRRGGBB → Color. Used for the 16 canonical Machine hexes (do not "harmonise" them, §ui-guide).
    /// LIGHT MODE SPIKE (2026-12-13): the hex is the DARK-scheme value; the colour follows the appearance (see `fourfoldThemed`).
    init(hex: UInt32) { self = Color.fourfoldThemed(hex) }

    /// THE ONE SWITCH POINT (LIGHT MODE SPIKE 2026-12-13): every hex colour on the page comes through here. The result is
    /// an appearance-following colour: the given hex in dark, `fourfoldLightHex` of it in light. Cached per (hex, alpha),
    /// so a painter that asks 60 times a second gets the same object back and allocates nothing.
    static func fourfoldThemed(_ hex: UInt32, alpha: Double = 1) -> Color {
        let key = (UInt64(hex & 0xFFFFFF) << 16) | UInt64(max(0, min(1, alpha)) * 65535)
        os_unfair_lock_lock(&fourfoldThemeLock); defer { os_unfair_lock_unlock(&fourfoldThemeLock) }
        if let c = fourfoldThemeCache[key] { return c }
        let dark = UIColor(fourfoldRGB: hex, alpha: alpha), light = UIColor(fourfoldRGB: fourfoldLightHex(hex), alpha: alpha)
        let c = Color(UIColor { $0.userInterfaceStyle == .light ? light : dark })
        fourfoldThemeCache[key] = c
        return c
    }
    /// A colour written as 0…1 dark-scheme components (the app bar and a few older sites): the same switch, by way of its hex.
    static func fourfoldThemed(red: Double, green: Double, blue: Double, alpha: Double = 1) -> Color {
        func b(_ v: Double) -> UInt32 { UInt32(max(0, min(255, (v * 255).rounded()))) }
        return fourfoldThemed((b(red) << 16) | (b(green) << 8) | b(blue), alpha: alpha)
    }
}
private var fourfoldThemeLock = os_unfair_lock()
private var fourfoldThemeCache: [UInt64: Color] = [:]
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
            let style: UIUserInterfaceStyle = raw == FourfoldAppearance.light.rawValue ? .light : (raw == FourfoldAppearance.system.rawValue ? .unspecified : .dark)
            if let w = window, w.overrideUserInterfaceStyle != style { w.overrideUserInterfaceStyle = style }
        }
    }
    func makeUIView(context: Context) -> Anchor { let v = Anchor(); v.isUserInteractionEnabled = false; v.raw = raw; return v }
    func updateUIView(_ v: Anchor, context: Context) { if v.raw != raw { v.raw = raw } else { v.apply() } }
}
