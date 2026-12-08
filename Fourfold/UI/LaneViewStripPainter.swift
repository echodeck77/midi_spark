//  LaneViewStripPainter.swift
//  TAB STRIP ferry (2026-10-29; MIX folded in 2026-10-30): the page's one tab strip — RHYTHM · RIFF · NOTES · LISTEN · MIX in one segmented control, then the dice and the padlock (the page passes those two tiles in: they read the page's mode state).
//  Every frame, state and word comes from LaneViewStrip.swift (`euclideousLaneStripLayout`, `…SegmentContent`, `…Glyphs`, `…GlyphLook`, `…Label`); this file only paints them. SwiftUI-only on purpose (GridUI seam rule).
//  (The "strip" here is the lane area's tab strip — not the lane card's comet strip, and not the bottom-right panel's tab row or the riff panel's riff tabs.)

import SwiftUI

private extension Color {
    init(_ c: HocketColor) { self = Color(hex: c.hex).opacity(c.alpha) }
}

/// One cluster glyph, plain: a filled shape in a lane's colour, or a 1 pt inner outline with no fill. Used whenever no hocket rule is lit (the page keeps the plain drawing then — nothing observes the live model).
struct EuclideousLaneStripGlyphView: View {
    let shape: EuclideousGlyphShape
    let look: EuclideousLaneStripGlyphLook
    let laneColours: [Color]
    var body: some View {
        let s = EuclideousLaneStripMetrics.glyphSize(shape)
        return drawn.frame(width: s.width, height: s.height)
    }
    @ViewBuilder private var drawn: some View {
        switch shape {
        case .none: EmptyView()
        case .square: filled(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.squareRadius))
        case .bar: filled(RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.barRadius))
        case .circle: filled(Circle())
        }
    }
    @ViewBuilder private func filled<S: InsettableShape>(_ s: S) -> some View {
        if let lane = look.filledLane { s.fill(laneColours[max(0, min(laneColours.count - 1, lane))]) }
        else if let o = look.outline { s.strokeBorder(Color(o), lineWidth: EuclideousLaneStripMetrics.outlineWidth) }
    }
}

/// A RIFF square / NOTES bar with a hocket rule lit: the part's hocket state (playing · resting · away · carrying, `hocketGlyphSpec`) drawn at the strip's size — the tab-row glyph's looks at 2/3 scale (the 9 pt square became 6; the
/// ring, the away disc and their widths scale with it). An OFF part shows the strip's off outline (a carried line still wears its ring). A leaf that OBSERVES the live model, like the tab-row glyph it replaces.
struct EuclideousLaneStripHocketGlyph: View {
    let shape: EuclideousGlyphShape          // .square (RIFF) or .bar (NOTES)
    let glyph: EuclideousTabGlyph
    let selected: Bool
    let lane: Int
    let laneColours: [Color]
    let rules: [HocketRule]
    @ObservedObject var live: HocketLiveModel
    let ground: Color                         // the segment's fill: the rings are drawn in it
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let scale: CGFloat = 2.0 / 3.0

    var body: some View {
        typealias M = EuclideousLaneStripMetrics
        let notes = shape == .bar
        let view = hocketLivePartView(lane: lane, notes: notes, rules: rules, live: live)
        let spec = hocketGlyphSpec(lane: lane, partOff: !glyph.on, view: view)
        let size = M.glyphSize(shape)
        let radius: CGFloat = notes ? M.barRadius : M.squareRadius
        let k = Self.scale
        let ringGap = HocketGlyphSpec.ringGap * k, ringWidth = HocketGlyphSpec.ringWidth * k
        return ZStack(alignment: .topLeading) {
            switch spec.body {
            case .offLook: EuclideousLaneStripGlyphView(shape: shape, look: euclideousLaneStripGlyphLook(EuclideousTabGlyph(shape: shape, on: false, fill: glyph.fill), selected: selected), laneColours: laneColours)
            case .filled(let c): RoundedRectangle(cornerRadius: radius).fill(Color(c)).frame(width: size.width, height: size.height)
            case .outline(let c): RoundedRectangle(cornerRadius: radius).strokeBorder(Color(c), lineWidth: HocketGlyphSpec.outlineWidth * k).frame(width: size.width, height: size.height)
            }
            if let ring = spec.carriedRing {
                RoundedRectangle(cornerRadius: radius + ringGap).strokeBorder(ground, lineWidth: ringGap).padding(-ringGap).frame(width: size.width, height: size.height)
                RoundedRectangle(cornerRadius: radius + ringGap + ringWidth).strokeBorder(Color(ring), lineWidth: ringWidth).padding(-(ringGap + ringWidth)).frame(width: size.width, height: size.height)
            }
            if let disc = spec.awayDisc {
                let d = HocketGlyphSpec.disc * k
                Circle().fill(Color(disc)).frame(width: d, height: d)
                    .overlay(Circle().strokeBorder(ground, lineWidth: HocketGlyphSpec.discRing * k).padding(-HocketGlyphSpec.discRing * k).frame(width: d, height: d))
                    .offset(x: size.width + HocketGlyphSpec.discBeyond * k - d / 2, y: size.height + HocketGlyphSpec.discBelow * k - d / 2)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(reduceMotion ? nil : .easeInOut(duration: HocketGlyphSpec.easeSeconds), value: spec)
    }
}

/// The strip itself, 28 tall, in its own coordinates (0,0 = its top-left). `dice` and `padlock` are the page's tiles, already 36 × 44 touch targets (their drawing, taps, states and VoiceOver are the page's); they are placed on
/// the layout's target frames. The page offsets this view to the lane area's top.
struct EuclideousLaneViewStrip: View {
    typealias M = EuclideousLaneStripMetrics
    let width: CGFloat
    let tab: EuclideousPageTab
    let lines: [EuclidLine]
    var planMode: MidiMode = .add   // INPUTS ferry 3.7: the document's resolved MIDI mode, the fallback of a lane with no mode of its own
    let laneColours: [Color]            // lane100 of lanes 1–4
    let hocketRules: [HocketRule]
    let hocketLive: HocketLiveModel
    let dice: AnyView
    let padlock: AnyView
    let onSelect: (EuclideousPageTab) -> Void

    var body: some View {
        let L = euclideousLaneStripLayout(width: width, tabCount: euclideousLaneStripOrder(drum: euclideousSessionIsDrum(lines)).count)   // VELOCITY GRID §3.2: MELODIC 9 tabs, DRUM 8
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: M.containerRadius).fill(Color(M.container)).frame(width: L.tabControl.width, height: L.tabControl.height)
            ForEach(0..<L.segments.count, id: \.self) { i in segment(i, L) }     // RHYTHM · RIFF · NOTES · LISTEN · MIX (MIX is just the fifth segment, 2026-10-30)
            // DICE + PADLOCK dev-only (Paul 2026-11-17): release hides both (the layout hands back .zero frames; the tab control spans the width).
            if euclideousStripTilesVisible {
                dice.frame(width: M.tileTargetWidth, height: M.targetHeight).offset(x: L.diceTarget.minX, y: L.diceTarget.minY)
                padlock.frame(width: M.tileTargetWidth, height: M.targetHeight).offset(x: L.padlockTarget.minX, y: L.padlockTarget.minY)
            }
        }
        .frame(width: width, height: M.height, alignment: .topLeading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(euclideousLaneStripGroupLabel)
    }

    // MARK: one segment of the tab control

    private func segment(_ i: Int, _ L: EuclideousLaneStripLayout) -> some View {
        let order = euclideousLaneStripOrder(drum: euclideousSessionIsDrum(lines))   // the VISIBLE tabs, left-to-right (INPUTS first), ANSWER dropped in release (2026-11-16)
        let t = i < order.count ? order[i] : .rhythm
        let sel = tab == t || (tab == .velocity && t == .riff && euclideousSessionIsDrum(lines))   // VELOCITY GRID: MELODIC VELOCITY open when the session turns DRUM ⇒ the DRUM session's VELOCITY (`.riff`) segment lights
        let seg = L.segments[i], target = L.segmentTargets[i]
        let glyphs = euclideousLaneStripGlyphs(tab: t, lines: lines, planMode: planMode)   // kept only for the VoiceOver label — the visual enabled-state cluster is removed (Paul 2026-11-11); `cluster`/the glyph views stay compiled, unmounted
        return ZStack(alignment: .topLeading) {
            if sel { RoundedRectangle(cornerRadius: M.segmentRadius).fill(Color(M.selectedFill)).frame(width: seg.width, height: seg.height).offset(x: seg.minX, y: seg.minY) }
            label(t.label(drum: euclideousSessionIsDrum(lines)), selected: sel)   // HEADER MODE (2026-12-06): VELOCITY / KIT in a drum session
                .frame(width: seg.width, height: seg.height).offset(x: seg.minX, y: seg.minY)
                .allowsHitTesting(false).accessibilityHidden(true)
            Color.clear.frame(width: target.width, height: target.height).contentShape(Rectangle())
                .onTapGesture { onSelect(t) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(euclideousLaneStripLabel(tab: t, glyphs: glyphs, drum: euclideousSessionIsDrum(lines)))
                .accessibilityAddTraits(sel ? [.isButton, .isSelected] : [.isButton])
                .offset(x: target.minX, y: target.minY)
        }
    }
    private func label(_ text: String, selected: Bool) -> some View {
        Text(text).font(.system(size: M.labelFont, weight: .heavy, design: .monospaced)).tracking(M.labelFont * M.labelTracking)
            .foregroundColor(Color(selected ? M.selectedText : M.unselectedText)).lineLimit(1).truncationMode(.tail)
            .minimumScaleFactor(0.9)   // VELOCITY GRID (2026-12-08): nine tabs — VELOCITY is 0.1 pt over its segment at 1024×768 with the DEBUG tiles; it shrinks a hair there instead of truncating (every other label fits, so nothing else changes)
    }

    private func cluster(_ t: EuclideousPageTab, shape: EuclideousGlyphShape, glyphs: [EuclideousTabGlyph], selected: Bool, ground: Color) -> some View {
        let hocket = (shape == .square || shape == .bar) && hocketRules.contains(where: { $0.isLit })
        return HStack(spacing: M.glyphGap) {
            ForEach(0..<4, id: \.self) { lane in
                if hocket {
                    EuclideousLaneStripHocketGlyph(shape: shape, glyph: glyphs[lane], selected: selected, lane: lane, laneColours: laneColours, rules: hocketRules, live: hocketLive, ground: ground)
                } else {
                    EuclideousLaneStripGlyphView(shape: shape, look: euclideousLaneStripGlyphLook(glyphs[lane], selected: selected), laneColours: laneColours)
                }
            }
        }
        .fixedSize()
    }
}
