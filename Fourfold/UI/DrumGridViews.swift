//  DrumGridViews.swift — DRUM GRID ferry (2026-12-01), §2: the four XY pads, the LINK / LATCH tiles and the settings gear.
//  The pad reports touch FRACTIONS (0…1); all value/snap/link logic lives in EuclideousPage (which knows every lane + the axes).
//  Pure layout/looks are in Fourfold/Engine/Derivations.swift (`euclideousDrumPad*`). Device-owed: the feel, legibility, sizes.

import SwiftUI

/// §2.3 — one XY pad for a drum lane. A MELODIC lane's pad draws at 42 % with no puck and ignores touch (§2.6).
struct EuclideousDrumPad: View {
    let lane: Int
    let accent: Color
    let isDrum: Bool
    let link: Bool
    let valueText: String
    /// The puck's position as 0…1 fractions along each axis (0 = left/bottom, 1 = right/top).
    let fracX: Double
    let fracY: Double
    /// Grid-line fractions per axis (the parameter's steps) and whether each axis draws a centre line (centre-neutral).
    let gridX: [Double]
    let gridY: [Double]
    let centreX: Bool
    let centreY: Bool
    let reduceMotion: Bool
    /// Touch reporting (all 0…1, origin top-left; the page inverts Y and snaps). The page owns link/latch/baseline.
    let onDown: () -> Void
    let onDrag: (_ fracX: Double, _ fracY: Double) -> Void
    let onUp: () -> Void
    let onDoubleTap: () -> Void

    @GestureState private var live = false
    @State private var touching = false
    @State private var lastTapAt: Date? = nil

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 8).fill(Color(hex: 0x14161A))
                RoundedRectangle(cornerRadius: 8).strokeBorder(accent.opacity(link ? 0.75 : 0.35), lineWidth: 1)   // §2.2: 35 %, 75 % while LINK is on
                if isDrum {
                    Canvas { ctx, size in
                        // §2.2 faint grid lines at the parameters' steps + a centre line on any centre-neutral axis
                        for f in gridX { let x = CGFloat(f) * size.width
                            ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) }, with: .color(.white.opacity(0.035)), lineWidth: 1) }
                        for f in gridY { let y = (1 - CGFloat(f)) * size.height
                            ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(.white.opacity(0.05)), lineWidth: 1) }
                        if centreX { let x = size.width / 2
                            ctx.stroke(Path { $0.move(to: CGPoint(x: x, y: 0)); $0.addLine(to: CGPoint(x: x, y: size.height)) }, with: .color(.white.opacity(0.12)), lineWidth: 1) }
                        if centreY { let y = size.height / 2
                            ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(.white.opacity(0.12)), lineWidth: 1) }
                    }
                    // §2.3 values, top-left (6 in, 4 down), X first
                    Text(valueText).font(.system(size: 8, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: 0xC9CDD4))
                        .offset(x: 6, y: 4)
                    // §2.3 the puck: 22 pt lane-colour circle, 2 pt #F2F4F7 border + shadow, centred on X / Y
                    let px = CGFloat(fracX) * w, py = (1 - CGFloat(fracY)) * h
                    Circle().fill(accent).overlay(Circle().strokeBorder(Color(hex: 0xF2F4F7), lineWidth: 2))
                        .frame(width: 22, height: 22)
                        .shadow(color: .black.opacity(0.55), radius: 10, x: 0, y: 3)
                        .scaleEffect(touching && !reduceMotion ? 1.12 : 1.0)
                        .position(x: min(max(11, px), w - 11), y: min(max(11, py), h - 11))
                }
            }
            .contentShape(Rectangle())
            .gesture(isDrum ? DragGesture(minimumDistance: 0)
                .updating($live) { _, s, _ in s = true }
                .onChanged { g in
                    if !touching { touching = true; onDown() }
                    onDrag(Double(g.location.x / max(1, w)), Double(1 - g.location.y / max(1, h)))
                }
                .onEnded { g in
                    let moved = hypot(g.translation.width, g.translation.height)
                    touching = false
                    if moved <= 4 {   // a tap — a second within 0.35 s is a double tap → neutral (§2.4)
                        let now = Date()
                        if let last = lastTapAt, now.timeIntervalSince(last) < 0.35 { onDoubleTap(); lastTapAt = nil } else { lastTapAt = now; onUp() }
                    } else { onUp() }
                } : nil)
            .onChange(of: live) { v in if !v && touching { touching = false; onUp() } }   // a system-cancelled touch still releases (latch/neutral)
            .opacity(isDrum ? 1 : 0.42)   // §2.6 a MELODIC lane is inert at 42 %
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Lane \(lane + 1) pad")
            .accessibilityValue(isDrum ? valueText : "melodic")
        }
    }
}

/// §2.1 — a LINK / LATCH tile: on = #EDEFF3 fill / ink; off = control border / label. 22 tall, padding 0 10, radius 6, 9 pt heavy.
struct EuclideousDrumHeaderTile: View {
    let label: String
    let on: Bool
    let tap: () -> Void
    var body: some View {
        Text(label).font(.system(size: 9, weight: .heavy, design: .monospaced)).tracking(0.12 * 9)
            .foregroundColor(on ? Color(hex: 0x0D0F14) : Color(hex: 0x9BA1AB))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? Color(hex: 0xEDEFF3) : .clear))
            .overlay(on ? nil : RoundedRectangle(cornerRadius: 6).strokeBorder(Color(hex: 0x33363E), lineWidth: 1))
            .contentShape(Rectangle())
            .onTapGesture(perform: tap)
            .accessibilityLabel(label == "LINK" ? "Link" : "Latch")
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : [.isButton])
    }
}
