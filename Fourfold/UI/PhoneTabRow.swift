//  PhoneTabRow.swift
//  The Minis' tabs (FOURFOLD MINIS 2026-12-27, `Docs/ferry-minis.md` §6.2, §6.3), in a row or a column: one container and a tile in it for the selected tab. Every frame is given (`euclideousPhoneTabs`, PhoneLayout.swift). The tabs in a
//  Fourfold Controller's windows are this view too, in frames of their own. Fourfold's own page never draws it.

import SwiftUI

struct EuclideousPhoneTabRow: View {
    struct Tab {
        var label: String, spoken: String, selected: Bool
        var id = ""                                                                                // for the UI tests, where two rows on one screen have the same words
        var hold: (() -> Void)? = nil
        var tap: () -> Void
    }
    let size: CGSize
    /// Where each tab stands, and what a finger gets of it.
    let frames: [EuclideousPhoneTabCell]
    var font = EuclideousLaneStripMetrics.labelFont, radius = EuclideousLaneStripMetrics.containerRadius, tileRadius = EuclideousLaneStripMetrics.segmentRadius
    /// The selected segment's: the app's own selection, or a lane's colour (§6.5).
    var fill = Color(hex: FourfoldStyle.selectedFill), ink = Color(hex: FourfoldStyle.selectedInk)
    let tabs: [Tab]

    var body: some View {
        let cells = frames
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius).fill(Color(hex: FourfoldStyle.control)).fourfoldLip()   // the built strip's trough, in the tone it has inside a card
                .frame(width: size.width, height: size.height)                                     // (its own size: a tab's reach can be taller than the row, and the trough grew with it)
            ForEach(0..<min(tabs.count, cells.count), id: \.self) { i in segment(tabs[i], cells[i]) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .accessibilityElement(children: .contain).accessibilityAddTraits(Self.bar)
    }
    /// §8.3: a tab bar to VoiceOver ("Riff, selected, 1 of 4"), from iOS 17; before that a group of buttons that can be selected, as the built strip is.
    private static var bar: AccessibilityTraits { if #available(iOS 17.0, *) { return .isTabBar } else { return [] } }

    /// §6.5: a label never shrinks. What is drawn and what a finger gets are two frames.
    private func segment(_ t: Tab, _ cell: EuclideousPhoneTabCell) -> some View {
        typealias S = EuclideousLaneStripMetrics
        let target = Color.clear.frame(width: cell.hit.width, height: cell.hit.height).contentShape(Rectangle()).onTapGesture(perform: t.tap)
        return ZStack(alignment: .topLeading) {
            Text(t.label).font(.system(size: font, weight: .heavy, design: .monospaced)).tracking(font * S.labelTracking).foregroundColor(t.selected ? ink : Color(hex: FourfoldStyle.label)).lineLimit(1).truncationMode(.tail)
                .frame(width: cell.fill.width, height: cell.fill.height)
                .background(RoundedRectangle(cornerRadius: tileRadius).fill(t.selected ? fill : Color.clear))
                .offset(x: cell.fill.minX, y: cell.fill.minY)
                .allowsHitTesting(false).accessibilityHidden(true)
            Group { if let hold = t.hold { target.onLongPressGesture(minimumDuration: 0.5, perform: hold) } else { target } }
                .accessibilityElement(children: .ignore).accessibilityLabel(t.spoken).accessibilityAddTraits(t.selected ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier(t.id)
                .offset(x: cell.hit.minX, y: cell.hit.minY)
        }
    }
}
