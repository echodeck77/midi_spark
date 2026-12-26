//  FourfoldDropDown.swift
//  The KIT tab's drop-down (DRUM KIT TAB §3.2, DRUM KIT §4), lifted out of `EuclideousPage` as it was, so that the Controller's selectors are the same control (FOURFOLD CONTROLLER §3.1). Looks only: what is in the list, what a tap does and which one is
//  open stay with whoever shows it.

import SwiftUI

/// Closed: a filled control, the value, an optional mark before the chevron. It fills the frame it is given; `k` scales it with the KIT card's canvas.
struct FourfoldDropDownFace: View {
    let value: String, valueFont: CGFloat
    var tracking: CGFloat = 0.04
    var mark: String? = nil, markFont: CGFloat = 13, markColour = Color(hex: 0xA3A4AA)
    var k: CGFloat = 1
    /// Following another lane: a border in its colour.
    var border: Color? = nil
    /// A value that has no room loses its middle instead of its end, which may be what tells it from another (the Controller: "… 1", "… 2").
    var keepsEnd = false
    /// Standing on the page's own ground instead of a card (the Controller's selectors): the raised control's fill, or in light mode nothing would show where it is.
    var raised = false
    var body: some View {
        HStack(spacing: 6) {
            Text(value).font(.system(size: valueFont, weight: .heavy, design: .monospaced)).tracking(tracking * valueFont)
                .foregroundColor(Color(hex: 0xF2F4F7)).lineLimit(1).truncationMode(keepsEnd ? .middle : .tail)
            Spacer(minLength: 0)
            if let m = mark { Text(m).font(.system(size: markFont, weight: .heavy, design: .monospaced)).foregroundColor(markColour).lineLimit(1).fixedSize() }
            Image(systemName: "chevron.down").font(.system(size: max(9, 16 * k), weight: .bold)).foregroundColor(Color(hex: 0xA3A4AA))
        }
        .padding(.horizontal, 14 * k)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 12 * k).fill(Color(hex: raised ? FourfoldStyle.control : 0x202125)).fourfoldLip(raised))
        .overlay(border.map { RoundedRectangle(cornerRadius: 12 * k).strokeBorder($0, lineWidth: 1.5) })
        .contentShape(Rectangle())
    }
}

/// One row of the open list: the current choice is filled, with a dot.
struct FourfoldDropDownRow: View {
    let name: String, lit: Bool, dot: Color
    var keepsEnd = false
    /// Trailing, in the label colour (the Controller: MELODIC or DRUM).
    var detail: String? = nil
    var height: CGFloat = 32
    /// How small a long name may get before it is cut short (the KIT tab's rows; the Controller's keep their size).
    var smallest: CGFloat = 0.7
    let act: () -> Void
    var body: some View {
        HStack(spacing: 8) {
            if lit { Circle().fill(dot).frame(width: 7, height: 7) }
            Text(name).font(.system(size: 12, weight: .heavy, design: .monospaced)).lineLimit(1).truncationMode(keepsEnd ? .middle : .tail).minimumScaleFactor(smallest).foregroundColor(Color(hex: lit ? 0x0D0F14 : 0xF2F4F7))
            Spacer(minLength: 0)
            if let d = detail { Text(d).font(.system(size: 11, weight: .heavy, design: .monospaced)).lineLimit(1).fixedSize().foregroundColor(Color(hex: lit ? 0x0D0F14 : 0xA3A4AA)).padding(.trailing, 10) }
        }
        .padding(.leading, 10).frame(maxWidth: .infinity).frame(height: height)
        .background(RoundedRectangle(cornerRadius: 7).fill(lit ? Color(hex: 0xEDEFF3) : Color.clear))
        .contentShape(Rectangle()).onTapGesture(perform: act)
        .accessibilityElement(children: .ignore).accessibilityLabel(detail.map { "\(name), \($0.lowercased())" } ?? name).accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
    }
}
/// Between two blocks of rows.
struct FourfoldDropDownDivider: View { var body: some View { Rectangle().fill(Color(hex: 0x33363E)).frame(height: 1).padding(.vertical, 4) } }

/// The open list: it scrolls inside the frame it is given.
struct FourfoldDropDownList<Rows: View>: View {
    @ViewBuilder let rows: () -> Rows
    var body: some View {
        ScrollView(.vertical, showsIndicators: true) { VStack(spacing: 2) { rows() }.padding(4) }
            .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1A1C21)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(hex: 0x2E3138), lineWidth: 1)))
    }
}

/// ↶ and ↷ as the header has them, there and in the Controller's window. Only the picture: what a tap does stays with whoever shows it.
struct FourfoldUndoArrow: View {
    let redo: Bool, on: Bool
    var body: some View {
        Image(systemName: redo ? "arrow.uturn.forward" : "arrow.uturn.backward").font(.system(size: 18, weight: .medium))
            .foregroundColor(Color(hex: on ? FourfoldStyle.label : FourfoldStyle.disabled))   // STYLE PASS 1 §5.2: disabled is a colour
    }
}
