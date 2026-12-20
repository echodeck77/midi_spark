//  FillPoolViews.swift — FILL POOL ferry (Paul 2026-12-12, `Docs/ferry-fill-pool.md`) §3 / §4: the SwiftUI leaves of a DRUM lane's FILL row 3
//  (the POOL tile — a POOL button and four slot tiles that toggle — and the LAND tile) and the small shapes the POOL pop-up draws with.
//  Every frame, look and VoiceOver string comes from the pure layer (FillPoolUI.swift); lane colour appears only on a lit slot and on LAND on
//  (§3.7). Labels and values only. The pop-up itself is mounted by EuclideousPage (it needs the page's edit funnels). GEOMETRY + LOOKS DEVICE-OWED.

import SwiftUI

/// A `EuclideousKitInk` as a colour over the lane's `accent`.
func euclideousFillPoolColor(_ i: EuclideousKitInk, accent: Color) -> Color {
    switch i { case .hex(let h): return Color(hex: h); case .lane(let o): return accent.opacity(o); case .clear: return .clear }
}

/// §3.3 the POOL button's down chevron / §4.3 the selector's ‹ ›, drawn as strokes with round caps (never a text glyph).
struct EuclideousFillPoolChevron: Shape {
    enum Way { case down, left, right }
    let way: Way
    func path(in r: CGRect) -> Path {
        var p = Path()
        switch way {
        case .down:  p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.midX, y: r.maxY)); p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        case .left:  p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        case .right: p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        }
        return p
    }
}
/// §4.2 the close button's ×, two strokes with round caps.
struct EuclideousFillPoolCross: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.minY)); p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.move(to: CGPoint(x: r.maxX, y: r.minY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        return p
    }
}
/// The off-template dashed line that sits under a note number (the KIT tab's treatment, DRUM KIT TAB 3.4).
struct EuclideousFillPoolDash: View {
    var width: CGFloat = EuclideousFillPoolMetrics.dashW
    var stroke: CGFloat = EuclideousFillPoolMetrics.dashStroke
    var body: some View {
        Path { p in p.move(to: CGPoint(x: 0, y: stroke / 2)); p.addLine(to: CGPoint(x: width, y: stroke / 2)) }
            .stroke(Color(hex: EuclideousFillPoolLook.offNumber), style: StrokeStyle(lineWidth: stroke, dash: [2, 1.5]))
            .frame(width: width, height: stroke)
    }
}

/// A tile's ground per its look: the fill, and (lit) the 1 pt inner border in the lane colour.
struct EuclideousFillPoolGround: View {
    let look: EuclideousFillPoolTileLook
    let accent: Color
    var radius: CGFloat = EuclideousFillV2Metrics.segRadius
    var body: some View {
        RoundedRectangle(cornerRadius: radius).fill(euclideousFillPoolColor(look.fill, accent: accent))
            .overlay(look.border.map { RoundedRectangle(cornerRadius: radius).strokeBorder(euclideousFillPoolColor($0, accent: accent), lineWidth: look.borderW) })
    }
}

/// §3.2 / §3.3 — the POOL tile: V2's tile ground (no label), the POOL button and four slot tiles. A slot tap toggles it (the page refuses the
/// only lit slot, so no undo step is recorded); POOL opens the pop-up. Nothing here shows a side, a template or an output (§3.8).
struct EuclideousFillPoolTile: View {
    let notes: [Int]            // the four slot notes
    let lit: [Bool]
    let offTemplate: [Bool]
    let accent: Color
    let size: CGSize
    let radius: CGFloat
    var axFill: Int = 0   // FILL TWO §5.4: the fill these controls show — its number prefixes every spoken label (0 ⇒ as built)
    let onPool: () -> Void
    let onToggle: (Int) -> Void
    var body: some View {
        typealias M = EuclideousFillPoolMetrics
        let f = euclideousFillPoolTileFrames(tileSize: size)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius).fill(Color(hex: EuclideousMixV2FieldLook.groundHex))
            // the POOL button: "POOL", sp3, a down chevron — the group centred
            HStack(spacing: M.buttonGap) {
                Text("POOL").font(.system(size: M.buttonFont, weight: .heavy, design: .monospaced)).tracking(M.buttonFont * M.buttonTracking)
                    .foregroundColor(Color(hex: EuclideousFillPoolLook.buttonInk)).lineLimit(1).fixedSize()
                EuclideousFillPoolChevron(way: .down)
                    .stroke(Color(hex: EuclideousFillPoolLook.buttonChevron), style: StrokeStyle(lineWidth: M.buttonChevronStroke, lineCap: .round, lineJoin: .round))
                    .frame(width: M.buttonChevron, height: M.buttonChevron / 2)
            }
            .frame(width: f.button.width, height: f.button.height)
            .background(RoundedRectangle(cornerRadius: EuclideousFillV2Metrics.segRadius).fill(Color(hex: EuclideousFillPoolLook.buttonFill)))
            .contentShape(Rectangle())            // gesture BEFORE .position (FILL TAB V2's HIT REGION FIX rule)
            .onTapGesture(perform: onPool)
            .position(x: f.button.midX, y: f.button.midY)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(euclideousFillPoolButtonSpoken)
            .accessibilityAddTraits(.isButton)
            ForEach(0..<4, id: \.self) { s in
                let note = s < notes.count ? notes[s] : Int(euclideousFillPoolDefault[s])
                let on = s < lit.count ? lit[s] : true
                let off = s < offTemplate.count && offTemplate[s]
                let look = euclideousFillPoolSlotLook(lit: on, offTemplate: off)
                let ax = euclideousFillPoolToggleSpoken(row: s, note: note, on: on, offTemplate: off)
                VStack(spacing: M.numberNameGap) {
                    Text("\(note)").font(.system(size: M.numberFont, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: look.number)).lineLimit(1).fixedSize()
                    if look.dashed { EuclideousFillPoolDash() }
                    Text(euclideousNoteViewName(UInt8(max(0, min(127, note))), flatKey: false)).font(.system(size: M.nameFont, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(hex: look.name)).lineLimit(1).fixedSize()
                }
                .frame(width: f.slots[s].width, height: f.slots[s].height)
                .background(EuclideousFillPoolGround(look: look, accent: accent))
                .contentShape(Rectangle())
                .onTapGesture { onToggle(s) }
                .position(x: f.slots[s].midX, y: f.slots[s].midY)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(axFill > 0 ? euclideousFillTwoControlAX(ax.label, fill: axFill) : ax.label).accessibilityValue(ax.value)
                .accessibilityAddTraits(.isButton)
            }
        }
        .frame(width: size.width, height: size.height)
    }
}

/// §3.4 — the LAND tile: V2's tile ground, one toggle filling it (inset 4): "LAND" over the LAND note, centred as a group. A tap toggles LAND
/// (it replaces row 4's LAND toggle on a DRUM lane).
struct EuclideousFillPoolLandTile: View {
    let note: Int
    let on: Bool
    let offTemplate: Bool
    let accent: Color
    let size: CGSize
    let radius: CGFloat
    var axFill: Int = 0   // FILL TWO §5.4: the fill these controls show — its number prefixes every spoken label (0 ⇒ as built)
    let onTap: () -> Void
    var body: some View {
        typealias M = EuclideousFillPoolMetrics
        let f = euclideousFillPoolLandFrame(tileSize: size)
        let look = euclideousFillPoolLandLook(on: on, offTemplate: offTemplate)
        let ax = euclideousFillPoolToggleSpoken(row: euclideousFillPoolLandRow, note: note, on: on, offTemplate: offTemplate)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius).fill(Color(hex: EuclideousMixV2FieldLook.groundHex))
            VStack(spacing: M.landGap) {
                Text("LAND").font(.system(size: M.landLabelFont, weight: .heavy, design: .monospaced)).tracking(M.landLabelFont * M.landTracking)
                    .foregroundColor(Color(hex: look.name)).lineLimit(1).fixedSize()
                Text("\(note)").font(.system(size: M.landNoteFont, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: look.number)).lineLimit(1).fixedSize()
                if look.dashed { EuclideousFillPoolDash() }
            }
            .frame(width: f.width, height: f.height)
            .background(EuclideousFillPoolGround(look: look, accent: accent))
            .position(x: f.midX, y: f.midY)
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(axFill > 0 ? euclideousFillTwoControlAX(ax.label, fill: axFill) : ax.label).accessibilityValue(ax.value)
        .accessibilityAddTraits(.isButton)
    }
}

/// §4.3 the value box's content: the note number and, sp5, its name on one baseline, centred; off-template in the KIT tab's inks with the
/// dashed line under the number.
struct EuclideousFillPoolValue: View {
    let note: Int
    let offTemplate: Bool
    var body: some View {
        typealias M = EuclideousFillPoolMetrics
        let look = euclideousFillPoolValueLook(offTemplate: offTemplate)
        return HStack(alignment: .firstTextBaseline, spacing: M.popNumberNameGap) {
            Text("\(note)").font(.system(size: M.popNumberFont, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: look.number)).lineLimit(1).fixedSize()
                .overlay(look.dashed ? EuclideousFillPoolDash(width: 16, stroke: 1.5).offset(y: M.popNumberFont * 0.62 + 2) : nil)
            Text(euclideousNoteViewName(UInt8(max(0, min(127, note))), flatKey: false)).font(.system(size: M.popNoteNameFont, weight: .bold, design: .monospaced))
                .foregroundColor(Color(hex: look.name)).lineLimit(1).fixedSize()
        }
    }
}
