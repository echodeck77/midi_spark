//  FillTabV2Views.swift — FILL TAB V2 (2026-11-17) §3.8/§3.9/§4/§5: the tab's SwiftUI leaves — the segmented tiles
//  (labels or glyphs), the steppers (tap steps, hold repeats 0.4 s then 0.12 s, double-tap resets), the toggles, the
//  FILL and LOOP tiles, and the glyph Shape. Every frame, text, look-state and VoiceOver string comes from the pure
//  layer in FillTabV2.swift; lane colour appears only where §5 says it does. GEOMETRY + LOOKS DEVICE-OWED.

import SwiftUI

/// §3.7 — the roll row's per-lane prediction cache. Plain (non-published) storage: the page fills it during a draw when
/// the key changes (a setting, a bar line via the cycle, a cycle move) and the 30 fps TimelineView only re-reads it.
final class EuclideousFillV2RollMemo: ObservableObject {
    /// FILL TWO §3.10: both rows. `rows[f − 1][i]` is what row f's cell of bar i draws; `shift[f − 1][i]` is how many bars ahead of the cycle that picture
    /// was predicted for (0, or the loop length for a WAITING cell — it shows the next cycle's bar, decision C). `bars` (the engine's own view per bar) is kept
    /// for the retired single-row readers.
    struct Entry { var key: UInt64 = 0; var bars: [EuclideousFillRollBar] = []; var rows: [[EuclideousFillRollBar]] = [[], []]; var shift: [[Int]] = [[], []]; var lo = 55; var hi = 67; var cycleStart = 0 }
    var entries: [Int: Entry] = [:]
}

/// FILL TWO (2026-12-20) §3.5–§3.7 — one bar cell of one row, EQUATABLE (only the current bar's cells redraw per frame). The view's frame is the cell's HIT
/// area (§3.5: from the cell's outer edge to the number strip's centre); the cell itself is drawn `cellY` down inside it. No chip, no progress line (§3.8).
struct EuclideousFillTwoCellView: View, Equatable {
    var lane: Int, fill: Int, i: Int, rb: EuclideousFillRollBar, state: EuclideousFillCellState, fillOn: Bool, current: Bool, sounding: Bool
    var dim = false   // Paul 2026-12-21: a cell of the row that is not edited (and not sounding now) — ground and notes at `rowDimAlpha`; a lit bar's border stays full
    var prog: Double, accent: Color, size: CGSize, hit: CGSize, cellY: CGFloat, lo: Int, hi: Int, barLo: Double, bpb: Double, drum: Bool
    var onTap: () -> Void
    static func == (a: Self, b: Self) -> Bool {
        a.lane == b.lane && a.fill == b.fill && a.i == b.i && a.state == b.state && a.fillOn == b.fillOn && a.current == b.current && a.sounding == b.sounding && a.dim == b.dim
            && (!a.current || a.prog == b.prog) && a.accent == b.accent && a.size == b.size && a.hit == b.hit && a.cellY == b.cellY && a.lo == b.lo && a.hi == b.hi
            && a.barLo == b.barLo && a.bpb == b.bpb && a.drum == b.drum && a.rb == b.rb
    }
    var body: some View {
        typealias M = EuclideousFillV2Metrics
        let look = euclideousFillCellLook(state, fillOn: fillOn, current: current, sounding: sounding)
        let ground: Color = look.groundHex.map { Color(hex: $0) } ?? accent.lane(.wash, dark: look.groundLane)
        let tint = euclideousFillCellTint(state, fillOn: fillOn)
        let skipped = state == .mine && rb.skipped
        let area = euclideousFillTwoCellNotesArea(cellSize: size)
        let strength = dim ? M.rowDimAlpha : 1
        return ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: M.cellRadius).fill(ground).opacity(strength)
                    .overlay(look.border > 0 ? RoundedRectangle(cornerRadius: M.cellRadius).strokeBorder(accent.opacity(look.border), lineWidth: 1) : nil)
                Canvas { ctx, _ in
                    func xOf(_ b: Double) -> CGFloat { CGFloat((b - barLo) / bpb) * size.width }
                    // §3.6: the region tint, BREAK's hatch and the playhead take the cell's FULL height; the notes sit in the area inset 2.5 top and bottom
                    if fillOn, state != .unlit, rb.regionHi > rb.regionLo {
                        let r = CGRect(x: xOf(rb.regionLo), y: 0, width: max(1, xOf(rb.regionHi) - xOf(rb.regionLo)), height: size.height)
                        if skipped {   // a lit bar its fill's CHANCE skips: the region outlined dashed, its notes as no fill
                            ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 2), with: .color(accent.opacity(0.6)), style: StrokeStyle(lineWidth: 0.75, dash: [2, 2]))
                        } else {
                            ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(accent.lane(.wash, dark: tint.tint)))
                            if rb.breakHi > rb.breakLo {
                                let b = CGRect(x: xOf(rb.breakLo), y: 0, width: max(1, xOf(rb.breakHi) - xOf(rb.breakLo)), height: size.height)
                                var hatch = Path(); var x = b.minX - b.height
                                while x < b.maxX { hatch.move(to: CGPoint(x: x, y: b.maxY)); hatch.addLine(to: CGPoint(x: x + b.height, y: b.minY)); x += 4 }
                                var c = ctx; c.clip(to: Path(b))
                                c.stroke(hatch, with: .color(Color(hex: 0xF2F4F7).opacity(0.1)), lineWidth: 1)
                            }
                        }
                    }
                    let span = max(1, hi - lo)
                    let rows = euclideousFillTwoNoteRow(areaHeight: area.height, pitchSpan: span)
                    func yOf(_ p: Int) -> CGFloat { area.minY + (1 - CGFloat(p - lo) / CGFloat(span)) * (area.height - rows.row) }
                    // §3.9 a DRUM lane: FILL POOL's six rows (LAND · slots 1–4 · DRUM) with their hairlines, each a sixth of the notes area (4 pt at the reference)
                    let drumBand = area.height / CGFloat(EuclideousFillDrumRow.count)
                    let drumNoteH = euclideousFillDrumCellNoteHeight(band: drumBand)
                    if drum {
                        for r in 1..<EuclideousFillDrumRow.count {
                            let y = area.minY + CGFloat(r) * drumBand
                            ctx.stroke(Path { $0.move(to: CGPoint(x: 0, y: y)); $0.addLine(to: CGPoint(x: size.width, y: y)) }, with: .color(Color(hex: 0xF2F4F7).opacity(0.05)), lineWidth: 0.5)
                        }
                    }
                    for n in rb.notes where !n.broken {
                        let x0 = xOf(n.onset), x1 = xOf(n.onset + n.length)
                        let y = drum ? euclideousFillDrumCellNoteY(area: area, row: n.drumRow ?? EuclideousFillDrumRow.drum) : yOf(n.pitch)
                        let rect = CGRect(x: x0, y: y, width: max(1, x1 - x0), height: drum ? drumNoteH : rows.note)
                        let colour: Color = n.land ? accent
                            : ((n.fill && !skipped && state != .unlit) ? accent.opacity((0.35 + 0.65 * Double(n.vel) / 127) * tint.notes) : Color(hex: 0x8A909A).opacity(0.38))
                        ctx.fill(Path(roundedRect: rect, cornerRadius: 0.75), with: .color(colour))
                    }
                    if current {   // the playhead, in both rows' cells of the current bar
                        ctx.fill(Path(CGRect(x: CGFloat(prog) * size.width, y: 0, width: 1, height: size.height)), with: .color(Color(hex: 0xF2F4F7).opacity(0.9)))
                    }
                }
                .opacity(strength)
            }
            .frame(width: size.width, height: size.height)
            .offset(y: cellY)
        }
        .frame(width: hit.width, height: hit.height, alignment: .topLeading)
        .contentShape(Rectangle()).onTapGesture { onTap() }   // §3.5 one tap, one undo step; AMENDMENT 1 §4.1: it also makes this row's fill the one the controls edit
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousFillTwoCellAX(fill: fill, bar: i, on: state != .unlit, current: current))
        .accessibilityValue(euclideousFillTwoCellAXValue(state, skipped: rb.skipped) ?? "")
        .accessibilityAddTraits(.isButton)
    }
}

/// FILL TWO §3.8 — one chip of the number strip between the two rows. No control of its own (the cells' hit areas cover it) and hidden from VoiceOver (§5.3).
struct EuclideousFillTwoChipView: View, Equatable {
    var i: Int, litEither: Bool, fillOn: Bool, current: Bool, prog: Double, accent: Color, size: CGSize
    static func == (a: Self, b: Self) -> Bool {
        a.i == b.i && a.litEither == b.litEither && a.fillOn == b.fillOn && a.current == b.current && (!a.current || a.prog == b.prog) && a.accent == b.accent && a.size == b.size
    }
    var body: some View {
        let look = euclideousFillChipLook(litEither: litEither, fillOn: fillOn, current: current)
        let chip: Color = look.chipHex.map { Color(hex: $0) } ?? accent.lane(.wash, dark: 0.3)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: EuclideousFillV2Metrics.chipRadius).fill(chip)
            Text("\(i + 1)").font(.system(size: 6, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: look.numberHex))
                .frame(width: size.width, height: size.height)
            if current {   // the progress line: the fraction of the bar elapsed
                let p = euclideousFillTwoChipProgress(chipSize: size, fraction: prog)
                RoundedRectangle(cornerRadius: 0.6).fill(Color(hex: 0xF2F4F7))
                    .frame(width: max(0, p.width), height: p.height).position(x: p.minX + max(0, p.width) / 2, y: p.midY)
            }
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// (RETIRED by AMENDMENT 1 — the small 22-wide label; `EuclideousFillTwoTabView` below replaces it. Kept compiled, unmounted.)
/// FILL TWO §3.4 — a row label: "1" or "2" over its mark. A tap makes its fill the one the control rows show and write. The tile never takes lane colour.
struct EuclideousFillTwoLabelView: View, Equatable {
    var fill: Int, look: EuclideousFillLabelLook, hasBars: Bool, accent: Color, size: CGSize
    var onTap: () -> Void
    static func == (a: Self, b: Self) -> Bool { a.fill == b.fill && a.look == b.look && a.hasBars == b.hasBars && a.accent == b.accent && a.size == b.size }
    var body: some View {
        typealias K = EuclideousFillTwoLabelMetrics
        let editing = look.tileHex == 0x4A4D57
        return VStack(spacing: K.markGap) {
            Text("\(fill)").font(.system(size: K.digitSize, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: look.digitHex)).frame(height: 12)
            Group {
                switch look.mark {
                case .lane: RoundedRectangle(cornerRadius: K.markRadius).fill(accent)
                case .sounding: RoundedRectangle(cornerRadius: K.markRadius).fill(Color(hex: 0xF2F4F7))
                case .hollow: RoundedRectangle(cornerRadius: K.markRadius).strokeBorder(Color(hex: 0x4A4D57), lineWidth: 0.5)
                }
            }
            .frame(width: K.markW, height: K.markH)
        }
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: EuclideousFillV2Metrics.labelRadius).fill(Color(hex: look.tileHex)))
        .contentShape(Rectangle()).onTapGesture { onTap() }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousFillTwoLabelAX(fill: fill))
        .accessibilityValue(euclideousFillTwoLabelAXValue(hasBars: hasBars) ?? "")
        .accessibilityAddTraits(editing ? [.isButton, .isSelected] : [.isButton])
    }
}

/// FILL TWO · AMENDMENT 1 (2026-12-20) §2 — a row TAB: "1" or "2" over its mark, the whole leading column beside its row. The edited fill's tab wears the
/// tab strip's selected pill (the tokens — light mode follows); the other is a value tile. A tap makes its fill the one the control rows show and write.
struct EuclideousFillTwoTabView: View, Equatable {
    var fill: Int, look: EuclideousFillTabLook, hasBars: Bool, accent: Color, size: CGSize
    var onTap: () -> Void
    static func == (a: Self, b: Self) -> Bool { a.fill == b.fill && a.look == b.look && a.hasBars == b.hasBars && a.accent == b.accent && a.size == b.size }
    var body: some View {
        typealias K = EuclideousFillTwoTabMetrics
        return VStack(spacing: K.markGap) {
            Text("\(fill)").font(.system(size: K.digitSize, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: look.digitHex))
                .lineLimit(1).fixedSize().frame(height: K.digitSize)   // §2.1: line height 1
            Group {
                switch look.mark {
                case .lane: RoundedRectangle(cornerRadius: K.markRadius).fill(accent)
                case .sounding: RoundedRectangle(cornerRadius: K.markRadius).fill(Color(hex: look.markHex ?? look.digitHex))
                case .hollow: RoundedRectangle(cornerRadius: K.markRadius).strokeBorder(Color(hex: look.markHex ?? look.digitHex), lineWidth: K.hollowStroke)
                }
            }
            .frame(width: K.markW, height: K.markH)
        }
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: EuclideousFillV2Metrics.tabRadius).fill(Color(hex: look.tileHex)))
        .contentShape(Rectangle()).onTapGesture { onTap() }   // §2.4: no undo step, no animation
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousFillTwoLabelAX(fill: fill))
        .accessibilityValue(euclideousFillTwoLabelAXValue(hasBars: hasBars) ?? "")
        .accessibilityAddTraits(look.editing ? [.isButton, .isSelected] : [.isButton])
    }
}

/// AMENDMENT 1 §2.5 — the frame behind the edited row: the selected pill's fill at 13 % with a 0.75 pt inner stroke of the same colour at 34 %. Drawn
/// under the tab, the cells and the number strip; it takes no touches and VoiceOver does not see it.
struct EuclideousFillTwoRowFrameView: View, Equatable {
    var size: CGSize
    var outline = false   // Paul 2026-12-21: false = the faint fill, under the row; true = the outline alone, drawn over the cells and the number strip
    var body: some View {
        typealias M = EuclideousFillV2Metrics
        return Group {
            if outline { RoundedRectangle(cornerRadius: M.rowFrameRadius).strokeBorder(Color.fourfoldThemed(FourfoldStyle.selectedFill, alpha: M.rowFrameStrokeAlpha), lineWidth: M.rowFrameStroke) }
            else { RoundedRectangle(cornerRadius: M.rowFrameRadius).fill(Color.fourfoldThemed(FourfoldStyle.selectedFill, alpha: M.rowFrameFillAlpha)) }
        }
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// BUG HUNT 2026-12-12 (item 9): one FILL bar cell as an EQUATABLE view. The roll row sits in a 30 fps timeline; a cell whose inputs did not change
/// (every cell but the current bar's, whose playhead moves) is skipped by SwiftUI instead of being rebuilt and its Canvas redrawn. `prog` only counts
/// for the current cell. §3.3–§3.6: the looks, the number chip, the progress line and the predicted notes (grey outside a fill, lane colour inside).
struct EuclideousFillV2CellView: View, Equatable {
    var lane: Int, i: Int, rb: EuclideousFillRollBar, lit: Bool, fillOn: Bool, current: Bool, sounding: Bool
    var prog: Double, accent: Color, size: CGSize, lo: Int, hi: Int, barLo: Double, bpb: Double, drum: Bool
    var one = false   // MINI SPLIT §8.5: a Mini's bar: a rank up to 5.5 tall, a note 0.6 shorter than its rank and never under 2.2 tall or 1.8 wide
    var onTap: () -> Void
    static func == (a: Self, b: Self) -> Bool {
        a.lane == b.lane && a.i == b.i && a.lit == b.lit && a.fillOn == b.fillOn && a.current == b.current && a.sounding == b.sounding
            && (!a.current || a.prog == b.prog) && a.accent == b.accent && a.size == b.size && a.lo == b.lo && a.hi == b.hi
            && a.barLo == b.barLo && a.bpb == b.bpb && a.drum == b.drum && a.one == b.one && a.rb == b.rb
    }
    var body: some View {
        let fillColour: Color = sounding ? accent.lane(.wash, dark: 0.24)
            : (lit && fillOn ? Color(hex: 0x2C2427) : (current ? Color(hex: 0x30333A) : Color(hex: 0x26282D)))
        let border: Color = lit ? accent : .clear                            // §3.5: lit (FILL on or off) wears the border
        let chipColour: Color = (lit && fillOn) ? accent.lane(.wash, dark: 0.3) : (current ? Color(hex: 0x4A4D57) : Color(hex: 0x33363D))
        let number: Color = (current || (lit && fillOn)) ? Color(hex: 0xF2F4F7) : Color(hex: 0x8A909A)
        let chip = euclideousFillV2CellChip(cellSize: size)
        let area = euclideousFillV2CellNotesArea(cellSize: size)
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 4).fill(fillColour)
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(border, lineWidth: 1))
            Canvas { ctx, _ in   // §3.6 the notes area
                func xOf(_ b: Double) -> CGFloat { area.minX + CGFloat((b - barLo) / bpb) * area.width }
                let span = max(1, hi - lo)
                let mini = euclideousFillOneNoteRow(areaHeight: area.height, pitchSpan: span)
                let rowH = one ? mini.row : min(4, area.height / CGFloat(span))
                func yOf(_ p: Int) -> CGFloat { area.minY + (1 - CGFloat(p - lo) / CGFloat(span)) * (area.height - rowH) }
                if fillOn, rb.regionHi > rb.regionLo {
                    let r = CGRect(x: xOf(rb.regionLo), y: area.minY, width: max(1, xOf(rb.regionHi) - xOf(rb.regionLo)), height: area.height)
                    if rb.skipped {   // a lit bar CHANCE skips: the region outlined dashed, its notes as no fill
                        ctx.stroke(Path(roundedRect: r.insetBy(dx: 0.5, dy: 0.5), cornerRadius: 2),
                                   with: .color(accent.opacity(0.6)), style: StrokeStyle(lineWidth: 0.75, dash: [2, 2]))
                    } else {
                        ctx.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(accent.lane(.wash, dark: 0.14)))
                        if rb.breakHi > rb.breakLo {   // BREAK's quarter: diagonal hatching
                            let b = CGRect(x: xOf(rb.breakLo), y: area.minY, width: max(1, xOf(rb.breakHi) - xOf(rb.breakLo)), height: area.height)
                            var hatch = Path(); var x = b.minX - b.height
                            while x < b.maxX { hatch.move(to: CGPoint(x: x, y: b.maxY)); hatch.addLine(to: CGPoint(x: x + b.height, y: b.minY)); x += 4 }
                            var c = ctx; c.clip(to: Path(b))
                            c.stroke(hatch, with: .color(Color(hex: 0xF2F4F7).opacity(0.1)), lineWidth: 1)
                        }
                    }
                }
                // FILL POOL §5.1 (replaces FILL · DRUMS' three rows): a DRUM lane draws six fixed rows of equal height — LAND · slot 1 · 2 · 3 · 4 · DRUM —
                // with a 0.5 pt #F2F4F7 hairline at 5 % between them; a note sits centred in its row, 0.4 of the row's height (2 pt at least), radius 0.75.
                let rows = CGFloat(EuclideousFillDrumRow.count)
                let drumBand = area.height / rows
                let drumNoteH = euclideousFillDrumCellNoteHeight(band: drumBand)
                if drum {
                    for r in 1..<EuclideousFillDrumRow.count {   // the five hairlines between the six rows
                        let y = area.minY + CGFloat(r) * drumBand
                        ctx.stroke(Path { $0.move(to: CGPoint(x: area.minX, y: y)); $0.addLine(to: CGPoint(x: area.maxX, y: y)) }, with: .color(Color(hex: 0xF2F4F7).opacity(0.05)), lineWidth: 0.5)
                    }
                }
                func drumRowY(_ row: Int) -> CGFloat { area.minY + (CGFloat(max(0, min(EuclideousFillDrumRow.count - 1, row))) + 0.5) * drumBand - drumNoteH / 2 }
                for n in rb.notes where !n.broken {
                    let x0 = xOf(n.onset), x1 = xOf(n.onset + n.length)
                    let y = drum ? drumRowY(n.drumRow ?? EuclideousFillDrumRow.drum) : yOf(n.pitch)
                    let h = drum ? drumNoteH : one ? mini.note : max(0.5, rowH - 0.75)
                    let rect = CGRect(x: x0, y: y, width: max(one ? EuclideousFillV2Metrics.oneNoteMinW : 1, x1 - x0), height: h)
                    let colour: Color = n.land ? accent
                        : ((n.fill && !rb.skipped) ? accent.opacity(0.35 + 0.65 * Double(n.vel) / 127) : Color(hex: 0x8A909A).opacity(0.38))
                    ctx.fill(Path(roundedRect: rect, cornerRadius: 0.75), with: .color(colour))
                }
                if current {   // the playhead across the notes area
                    ctx.fill(Path(CGRect(x: area.minX + CGFloat(prog) * area.width, y: area.minY, width: 1, height: area.height)),
                             with: .color(Color(hex: 0xF2F4F7).opacity(0.9)))
                }
            }
            RoundedRectangle(cornerRadius: 3).fill(chipColour)
                .frame(width: chip.width, height: chip.height).position(x: chip.midX, y: chip.midY)
            Text("\(i + 1)").font(.system(size: 6.5, weight: .heavy, design: .monospaced)).foregroundColor(number)
                .frame(width: chip.width, height: chip.height).position(x: chip.midX, y: chip.midY)
            if current {   // §3.4 the progress line
                let p = euclideousFillV2CellProgress(cellSize: size, fraction: prog)
                RoundedRectangle(cornerRadius: 0.75).fill(Color(hex: 0xF2F4F7))
                    .frame(width: max(0, p.width), height: p.height).position(x: p.minX + max(0, p.width) / 2, y: p.midY)
            }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle()).onTapGesture { onTap() }   // §3.3 one tap, one undo step
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousFillV2CellAX(bar: i, on: lit, current: current, plays: lit ? !rb.skipped : nil))
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - §5 the shared looks

enum EuclideousFillV2Look {
    static let segIdle: UInt32 = 0x22242A       // §5.1 unselected fill
    static let segIdleText: UInt32 = 0x8A909A
    static let segNeutral: UInt32 = 0x4A4D57    // §5.1 selected, neutral value
    static let segSelectedText: UInt32 = FourfoldStyle.selectedInk   // STYLE PASS 1 §3.1: ink on the selected fill (was #F2F4F7)
    static let stepButton: UInt32 = 0x22242A    // §4.4 − / + ground
    static let stepButtonText: UInt32 = 0xC9CDD5
    static let labelText: UInt32 = FourfoldStyle.key     // STYLE PASS 1 §4.1 tile KEY (was #AAB0BA)
}

/// §4.3 the ORDER / RANKS glyphs as a Shape (the 24-unit box scaled into the rect; round caps and joins, 1.1 pt stroke).
struct EuclideousFillV2GlyphShape: Shape {
    let glyph: EuclideousFillV2Glyph
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let s = min(rect.width, rect.height) / 24
        let ox = rect.midX - 12 * s, oy = rect.midY - 12 * s
        for sub in glyph.subpaths {
            guard let first = sub.first else { continue }
            p.move(to: CGPoint(x: ox + first.x * s, y: oy + first.y * s))
            for pt in sub.dropFirst() { p.addLine(to: CGPoint(x: ox + pt.x * s, y: oy + pt.y * s)) }
        }
        return p
    }
}

/// §4.2 — the control tile's ground + top-leading label (6 pt heavy, 0.12 em, #AAB0BA, 6 in). No lane colour on the tile itself.
struct EuclideousFillV2Tile<Content: View>: View {
    let label: String
    let size: CGSize
    let radius: CGFloat
    @ViewBuilder var content: Content
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius).fill(Color(hex: EuclideousMixV2FieldLook.groundHex))
            Text(label).font(.system(size: 6, weight: .medium, design: .monospaced)).tracking(6 * 0.12)
                .foregroundColor(Color(hex: EuclideousFillV2Look.labelText))
                .padding(.top, 6).padding(.leading, 6)
                .allowsHitTesting(false)
            content
        }
        .frame(width: size.width, height: size.height)
    }
}

/// One §4.3 segment's background + border per §5.1 (the rate grid's selected look when non-neutral).
struct EuclideousFillV2SegBack: View {
    let selected: Bool
    let neutral: Bool
    let accent: Color
    var body: some View {
        // STYLE PASS 1 §3.1: ONE selected look — the neutral/non-neutral split collapses (both draw #DFE3EA) and the
        // lane border goes (was segNeutral/lane20 + a lane border on non-neutral; FILL V2 §5's lane rule is superseded here).
        RoundedRectangle(cornerRadius: EuclideousFillV2Metrics.segRadius)
            .fill(selected ? Color(hex: FourfoldStyle.selectedFill) : Color(hex: EuclideousFillV2Look.segIdle))
    }
}

/// §4.3 — a segmented control (labels or ORDER's glyphs) inside its tile. A tap selects; nothing if already selected; one undo step.
struct EuclideousFillV2SegmentedTile: View {
    let seg: EuclideousFillV2Seg
    let line: EuclidLine
    let accent: Color
    let size: CGSize
    let radius: CGFloat
    var axFill: Int = 0   // FILL TWO §5.4: the fill these controls show — its number prefixes every spoken label (0 ⇒ as built)
    let onSelect: (Int) -> Void
    var body: some View {
        let row = euclideousFillV2SegRow(tileSize: size)
        let frames = euclideousFillV2SegFrames(row: row, count: seg.count)
        let selected = euclideousFillV2SegIndex(seg, line)
        let orderGlyphs: [EuclideousFillV2Glyph] = [.fwd, .rev, .fwd /*bounce = EUCLID's icon*/, .shuffle, .stutter]
        return EuclideousFillV2Tile(label: seg.label, size: size, radius: radius) {
            ForEach(0..<seg.count, id: \.self) { i in
                let isSel = i == selected
                let neutral = euclideousFillV2SegIsNeutral(seg, index: i)
                ZStack {
                    EuclideousFillV2SegBack(selected: isSel, neutral: neutral, accent: accent)
                    if seg == .order {
                        let stroke = StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round)
                        let tint = Color(hex: isSel ? EuclideousFillV2Look.segSelectedText : EuclideousFillV2Look.segIdleText)
                        if i == 2 {   // BOUNCE: EUCLID's own ping-pong icon (the spec's reuse clause)
                            EuclideousPage.RiffDirectionIcon(kind: .pingpong).stroke(tint, style: stroke).frame(width: 11, height: 11)
                        } else if i == 0 {
                            EuclideousPage.RiffDirectionIcon(kind: .forward).stroke(tint, style: stroke).frame(width: 11, height: 11)
                        } else if i == 1 {
                            EuclideousPage.RiffDirectionIcon(kind: .backward).stroke(tint, style: stroke).frame(width: 11, height: 11)
                        } else {
                            EuclideousFillV2GlyphShape(glyph: orderGlyphs[i]).stroke(tint, style: stroke).frame(width: 11, height: 11)
                        }
                    } else {
                        Text(seg.segTexts[i])
                            .font(.system(size: seg.textSize, weight: .heavy, design: .monospaced))
                            .foregroundColor(Color(hex: isSel ? EuclideousFillV2Look.segSelectedText : EuclideousFillV2Look.segIdleText))
                            .lineLimit(1).minimumScaleFactor(0.65)
                    }
                }
                .frame(width: frames[i].width, height: frames[i].height)
                .contentShape(Rectangle())   // HIT REGION FIX (2026-11-17): contentShape + the tap MUST precede .position — after it, .position expands the view to fill the tile and the hit area becomes the WHOLE tile, so the last-drawn segment swallows every tap (tap FLIP → BUILD). Gesture-before-position, per the SwiftUI rule.
                .onTapGesture { if i != selected { onSelect(i) } }
                .position(x: frames[i].midX, y: frames[i].midY)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(axFill > 0 ? euclideousFillTwoControlAX(euclideousFillV2SegAX(seg, index: i), fill: axFill) : euclideousFillV2SegAX(seg, index: i))
                .accessibilityAddTraits(isSel ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

// MARK: - FILL · DRUMS ferry (Paul 2026-12-04) §3 — the DRUM-lane tiles (ORDER = drum move, DRUMS toggles). Reuse the V2
// tile/segment looks and frame maths; only the identity + the toggles are new. 3RD note + LAND "+note" live in EuclideousPage.

/// §3.2 — ORDER on a DRUM lane: RUN/ALT/GAPS/SHUF/STUT text segments writing `fillDrumOrder`. INERT (whole tile dims, taps
/// ignored) when fewer than two drums are lit (§6.5). Mirrors `EuclideousFillV2SegmentedTile`'s look, lane colour per §5.1.
struct EuclideousFillDrumOrderTile: View {
    let line: EuclidLine
    let accent: Color
    let size: CGSize
    let radius: CGFloat
    let inert: Bool
    var axFill: Int = 0   // FILL TWO §5.4: the fill these controls show — its number prefixes every spoken label (0 ⇒ as built)
    let onSelect: (Int) -> Void
    var body: some View {
        let row = euclideousFillV2SegRow(tileSize: size)
        let frames = euclideousFillV2SegFrames(row: row, count: euclideousFillDrumOrderTexts.count)
        let selected = euclideousFillDrumOrderIndex(line.fillDrumOrderResolved)
        return EuclideousFillV2Tile(label: "ORDER", size: size, radius: radius) {
            ForEach(0..<euclideousFillDrumOrderTexts.count, id: \.self) { i in
                let isSel = i == selected
                ZStack {
                    EuclideousFillV2SegBack(selected: isSel, neutral: euclideousFillDrumOrderIsNeutral(i), accent: accent)
                    Text(euclideousFillDrumOrderTexts[i])
                        .font(.system(size: 6.5, weight: .heavy, design: .monospaced))
                        .foregroundColor(Color(hex: isSel ? EuclideousFillV2Look.segSelectedText : EuclideousFillV2Look.segIdleText))
                        .lineLimit(1).minimumScaleFactor(0.55)
                }
                .frame(width: frames[i].width, height: frames[i].height)
                .contentShape(Rectangle())   // gesture BEFORE .position (the HIT REGION FIX rule)
                .onTapGesture { if !inert, i != selected { onSelect(i) } }
                .position(x: frames[i].midX, y: frames[i].midY)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(axFill > 0 ? euclideousFillTwoControlAX(euclideousFillDrumOrderAX(index: i), fill: axFill) : euclideousFillDrumOrderAX(index: i))
                .accessibilityAddTraits(isSel ? [.isButton, .isSelected] : .isButton)
            }
        }
        .opacity(inert ? 0.42 : 1)   // §3.2: <2 drums lit ⇒ the order has no meaning
    }
}

/// §3.3 — the three combinable DRUM toggles (MAIN · 2ND · 3RD), each a lit/unlit segment showing its drum's note name. A tap
/// toggles the bit (one undo step). MAIN/2ND notes are set elsewhere (read-only here); 3RD is edited in its own field.
struct EuclideousFillDrumsToggleTile: View {
    let line: EuclidLine
    let lane: Int
    let accent: Color
    let size: CGSize
    let radius: CGFloat
    let flatKey: Bool
    var drumTemplate: String? = nil   // the lane's effective KIT template (DRUM KIT TAB; was the session template) so 2ND's note matches its pool
    let onToggle: (EuclideousFillDrumToggle) -> Void
    var body: some View {
        let row = euclideousFillV2SegRow(tileSize: size)
        let frames = euclideousFillV2SegFrames(row: row, count: 3)
        let set = line.fillDrumsResolved
        return EuclideousFillV2Tile(label: "DRUMS", size: size, radius: radius) {
            ForEach(0..<3, id: \.self) { i in
                let t = EuclideousFillDrumToggle(rawValue: i) ?? .main
                let lit = set.contains(t.bit)
                let note = euclideousFillDrumToggleNote(t, line: line, lane: lane, template: drumTemplate)
                let name = euclideousNoteViewName(UInt8(clamping: note), flatKey: flatKey)
                ZStack {
                    EuclideousFillV2SegBack(selected: lit, neutral: false, accent: accent)
                    VStack(spacing: 0.5) {
                        Text(t.label).font(.system(size: 6.5, weight: .heavy, design: .monospaced))
                        Text(name).font(.system(size: 6, weight: .medium, design: .monospaced)).opacity(0.85)
                    }
                    .foregroundColor(Color(hex: lit ? EuclideousFillV2Look.segSelectedText : EuclideousFillV2Look.segIdleText))
                    .lineLimit(1).minimumScaleFactor(0.55)
                }
                .frame(width: frames[i].width, height: frames[i].height)
                .contentShape(Rectangle())
                .onTapGesture { onToggle(t) }
                .position(x: frames[i].midX, y: frames[i].midY)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(euclideousFillDrumToggleAX(t, lit: lit, noteName: name))
                .accessibilityAddTraits(lit ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

/// §4.4 — a − / + stepper button: a tap steps once; holding repeats after 0.4 s every 0.12 s (ONE undo step per hold).
struct EuclideousFillV2StepButton: View {
    let text: String
    let frame: CGRect
    let axLabel: String
    /// `first` true on the press's first step (the undo burst's opener), false on every repeat.
    let onStep: (Bool) -> Void
    @State private var repeater: Task<Void, Never>? = nil
    @State private var down = false
    var body: some View {
        Text(text).font(.system(size: 10, weight: .medium, design: .monospaced))
            .foregroundColor(Color(hex: EuclideousFillV2Look.stepButtonText))
            .frame(width: frame.width, height: frame.height)
            .background(RoundedRectangle(cornerRadius: EuclideousFillV2Metrics.segRadius).fill(Color(hex: EuclideousFillV2Look.stepButton).opacity(down ? 0.6 : 1)))
            .contentShape(Rectangle())   // HIT REGION FIX (2026-11-17): contentShape + gesture MUST precede .position (same as the segmented tile) — else .position fills the row and the two steppers overlap, one swallowing both taps
            .modifier(EuclideousHoldDrag(
                onChanged: { _ in
                    guard !down else { return }
                    down = true
                    onStep(true)
                    repeater = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        while !Task.isCancelled {
                            onStep(false)
                            try? await Task.sleep(nanoseconds: 120_000_000)
                        }
                    }
                },
                onEnd: { _ in down = false; repeater?.cancel(); repeater = nil }))
            .position(x: frame.midX, y: frame.midY)
            .onDisappear { repeater?.cancel(); repeater = nil; down = false }
            .accessibilityHidden(true)   // the stepper's value box is the adjustable element (§8.3)
    }
}

/// §4.5 — a whole-tile toggle (RUSH / BREAK / LAND): off = the tile's own look + #C9CDD5; on = the rate grid's selected look.
struct EuclideousFillV2ToggleTile: View {
    let label: String
    let on: Bool
    let accent: Color
    let size: CGSize
    let radius: CGFloat
    let axLabel: String
    let onTap: () -> Void
    var body: some View {
        Text(label).font(.system(size: 6.5, weight: .heavy, design: .monospaced)).tracking(6.5 * 0.12)
            .foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))   // STYLE PASS 1 §3.2 (was segSelectedText/stepButtonText)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(width: size.width, height: size.height)
            .background(RoundedRectangle(cornerRadius: radius).fill(Color(hex: FourfoldSelect.switchFill(on))).fourfoldLip(!(on)))   // §3.2: no border (was lane20 + lane border)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(axLabel)
            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// §3.9 — LOOP: neutral in every state. "LOOP" 5.5 pt over the value 8.5 pt; a tap cycles 4 → 8 → 16 → 4.
struct EuclideousFillV2LoopTile: View {
    let loop: Int
    let size: CGSize
    let radius: CGFloat
    let onTap: () -> Void
    var body: some View {
        VStack(spacing: 1) {
            // AMENDMENT 1 §3.2: "LOOP" 5 pt heavy 0.14 em in the value tiles' label tone over the value 8.5 pt heavy, 1 apart (was 5.5 pt #8A909A in the 69.5-tall tile)
            Text("LOOP").font(.system(size: 5, weight: .heavy, design: .monospaced)).tracking(5 * 0.14).foregroundColor(Color(hex: EuclideousMixV2FieldLook.labelHex)).lineLimit(1).fixedSize()
            Text("\(loop)").font(.system(size: 8.5, weight: .heavy, design: .monospaced)).foregroundColor(Color(hex: EuclideousMixV2FieldLook.valueHex))
        }
        .frame(width: size.width, height: size.height)
        .background(RoundedRectangle(cornerRadius: radius).fill(Color(hex: EuclideousMixV2FieldLook.groundHex)))
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousFillV2LoopAX(loop))
        .accessibilityAddTraits(.isButton)
    }
}
