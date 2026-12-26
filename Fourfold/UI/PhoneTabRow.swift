//  PhoneTabRow.swift
//  FOURFOLD MINI MELODIC SEQUENCER 1 (ferry 2026-12-25, `Docs/ferry-mini-melodic.md`) §6.3–§6.5, §7.2 — the phone's tab rows: the built lane strip's trough and segments, 40 pt to a row. The box's two strips and HARMONY's three parts are all
//  this one view; every frame is `euclideousPhoneTabCells`' (PhoneLayout.swift). The lane tabs on a Fourfold Controller are this view too, in frames of their own (`EuclideousLanesAlone`). Fourfold's own page never draws it.

import SwiftUI

struct EuclideousPhoneTabRow: View {
    struct Tab {
        var label: String, spoken: String, selected: Bool
        var id = ""                                                                                // for the UI tests, where two rows on one screen have the same words
        var hold: (() -> Void)? = nil
        var tap: () -> Void
    }
    let size: CGSize
    var columns = 1
    var rows = 1
    /// Where each tab stands, and what a finger gets of it (nil: equal parts, `columns` to a row).
    var frames: [EuclideousPhoneTabCell]? = nil
    /// The selected segment's: the app's own selection, or a lane's colour (§6.5).
    var fill = Color(hex: FourfoldStyle.selectedFill), ink = Color(hex: FourfoldStyle.selectedInk)
    let tabs: [Tab]

    var body: some View {
        let cells = frames ?? euclideousPhoneTabCells(strip: size, columns: columns, rows: rows)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: EuclideousLaneStripMetrics.containerRadius).fill(Color(hex: FourfoldStyle.control)).fourfoldLip()   // the built strip's trough, in the tone it has inside a card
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
            Text(t.label).font(.system(size: S.labelFont, weight: .heavy, design: .monospaced)).tracking(S.labelFont * S.labelTracking).foregroundColor(t.selected ? ink : Color(hex: FourfoldStyle.label)).lineLimit(1).truncationMode(.tail)
                .frame(width: cell.fill.width, height: cell.fill.height)
                .background(RoundedRectangle(cornerRadius: S.segmentRadius).fill(t.selected ? fill : Color.clear))
                .offset(x: cell.fill.minX, y: cell.fill.minY)
                .allowsHitTesting(false).accessibilityHidden(true)
            Group { if let hold = t.hold { target.onLongPressGesture(minimumDuration: 0.5, perform: hold) } else { target } }
                .accessibilityElement(children: .ignore).accessibilityLabel(t.spoken).accessibilityAddTraits(t.selected ? [.isButton, .isSelected] : .isButton).accessibilityIdentifier(t.id)
                .offset(x: cell.hit.minX, y: cell.hit.minY)
        }
    }
}
