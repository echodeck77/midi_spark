//  EmitterRatchetUI.swift — RATCH tab ferry (2026-10-28) §4–§8: the PURE side of the RATCH tab. Foundation only, so the test target compiles it and the views only paint what these functions return.
//  The tab shows four cards, one per output A–D: an on/off toggle, a 16-slot strip of the output's Euclid pattern, and six drag cells (STEPS · HITS · OFFSET · CHANCE · STRIKES · RESTART — RESTART added 2026-11-03). The numbers are the ferry's, measured from the
//  bottom-right panel's top-left corner at its landscape frame (410 × 303 in the ferry; the real panel is whatever `euclideousPageLayout` gives it — see `emitterRatchetLayout`, which scales the width and keeps every other number).

import Foundation
import CoreGraphics

// MARK: - the tab strip (§4.1)

/// The tab strip's widths: an EQUAL split — every visible tab gets the same width, sp4 apart, filling the strip
/// (Paul 2026-11-19). The old RATCH/VELOCITY/CC fixed-80 scheme left MUTE (the one flexible tab) absorbing ALL
/// the leftover width; once VELOCITY was dropped from the release build that cell ballooned, so MUTE's centred
/// label floated far from RATCH (a large MUTE↔RATCH gap, a small RATCH↔CC one). An equal split keeps every gap
/// uniform whatever the tab count. This is now just `euclideousSeqTabWidth` applied per tab.
func euclideousSeqTabWidths(tabs: [EuclideousSeqTab], contentWidth: CGFloat) -> [CGFloat] {
    guard !tabs.isEmpty else { return [] }
    let each = euclideousSeqTabWidth(count: tabs.count, contentWidth: contentWidth)
    return tabs.map { _ in each }
}

// MARK: - RATCH v2 ferry (2026-11-15) §4 — the redrawn strip (STEPS slots full width, in-cell strike marks by time × velocity). ONE pure layout, used collapsed + expanded; the painter only paints what it returns, and the flare recolours its marks.

struct EmitterRatchetStripV2Slot: Equatable { var rect: CGRect; var isHit: Bool; var isCurrent: Bool; var count: Int }   // §4.6 `count` = this hit slot's PER-HIT count (0 for a rest or when not shown)
struct EmitterRatchetStripV2Mark: Equatable {
    var rect: CGRect; var alpha: Double; var slot: Int   // `slot` = the HIT slot this mark belongs to (so the flare can recolour a hit's marks, spilled ones included)
}
struct EmitterRatchetStripV2: Equatable {
    var slots: [EmitterRatchetStripV2Slot] = []
    var marks: [EmitterRatchetStripV2Mark] = []
    var radius: CGFloat = 3
    var countRowH: CGFloat = 0   // §4.6 PER HIT expanded: the bottom count row's height (0 otherwise)
}

/// §4.1–§4.4/§4.6. `size` the strip's frame; `r` the emitter; `current` the output's current index (−1 = none); `expanded` picks the pads / radius / minW and the PER HIT count row.
/// `pad` (DRUM RATCH ON THE LANES §4.6): the lane tab's own mark padding; nil = the built ones.
func euclideousRatchetStripV2(size: CGSize, r: EmitterRatchet, current: Int, expanded: Bool, pad: CGSize? = nil) -> EmitterRatchetStripV2 {
    var out = EmitterRatchetStripV2()
    let n = max(EmitterRatchet.minSteps, min(EmitterRatchet.maxSteps, r.steps))
    let gap: CGFloat = 2, extra: CGFloat = 3                                   // §4.1 slots 2 apart, +3 before slots 4/8/12
    let groupExtras = CGFloat((n - 1) / 4) * extra
    let cellW = max(1, (size.width - CGFloat(n - 1) * gap - groupExtras) / CGFloat(n))
    out.radius = expanded ? 4 : 3                                             // §4.2
    let padX: CGFloat = pad?.width ?? (expanded ? 4 : 3), padY: CGFloat = pad?.height ?? (expanded ? 5 : 3), minW: CGFloat = expanded ? 2.5 : 2   // §4.4
    let perHit = expanded && r.perHitResolved
    out.countRowH = perHit ? 14 : 0                                          // §4.6
    let markAreaH = size.height - out.countRowH
    let innerW = cellW - 2 * padX, innerH = markAreaH - 2 * padY
    let mask = emitterRatchetEffectiveMask(r)                   // EMITTER STRIP GESTURES: show the hand-edited pattern the engine plays
    let maskNoOffset = emitterRatchetEffectiveMaskNoOffset(r)
    func slotX(_ i: Int) -> CGFloat {   // the +3 sits AFTER slots 3/7/11 (i.e. before 4/8/12)
        var x: CGFloat = 0
        var s = 0
        while s < i { x += cellW + gap + ((s + 1) % 4 == 0 ? extra : 0); s += 1 }
        return x
    }
    let members = r.countsMembers, smallest = members.first ?? 2
    let chanceAlpha = 0.5 + 0.5 * Double(max(0, min(100, r.chance))) / 100.0   // §4.4
    let length = r.lengthResolved.steps, bend = r.bendResolved
    for i in 0..<n {
        let isHit = (mask >> UInt16(i)) & 1 != 0
        let ordinal = isHit ? emitterRatchetHitOrdinal(index: i, steps: n, offset: r.offset, patternMaskNoOffset: maskNoOffset) : 0
        out.slots.append(.init(rect: CGRect(x: slotX(i), y: 0, width: cellW, height: size.height), isHit: isHit, isCurrent: i == current,
                               count: (perHit && isHit) ? r.hitCount(ordinal) : 0))
        guard isHit else { continue }
        // §4.4 the strike marks for this hit slot: n_d = the largest COUNTS member (or the hit's count under PER HIT).
        let nd = r.perHitResolved ? max(1, r.hitCount(ordinal)) : max(1, members.last ?? 2)
        for k in 0..<nd {
            let t = emitterStrikeBendF(Double(k) / Double(nd), bend: bend) * length
            let tNext = emitterStrikeBendF(Double(k + 1) / Double(nd), bend: bend) * length
            let cell = i + Int(t.rounded(.down))
            if cell >= n { break }                                           // §4.4 stop at STEPS
            if cell != i && (mask >> UInt16(cell)) & 1 != 0 { break }        // §4.4 stop at the first mark in a later HIT slot (the choke)
            let fracT = t - t.rounded(.down)
            let markX = slotX(cell) + padX + CGFloat(fracT) * innerW
            let w = max(minW, CGFloat(tNext - t) * 0.5 * innerW)             // §4.4 (0.5 = a fixed drawn gate)
            let h = max(3, CGFloat(emitterStrikeVelShare(vel: r.velResolved, depth: r.depthResolved, k: k, n: nd)) * innerH)   // §4.4 height = §2.5 share
            var alpha = (!r.perHitResolved && members.count > 1 && k >= smallest) ? 0.3 : chanceAlpha   // §4.4 marks beyond the smallest member draw faint
            if cell > i { alpha *= 0.45 }                                    // §4.4 a mark spilled into a following cell
            out.marks.append(.init(rect: CGRect(x: markX, y: markAreaH - padY - h, width: w, height: h), alpha: alpha, slot: i))
        }
    }
    return out
}

// MARK: - the layout (§4.2–§4.8)

enum EmitterRatchetMetrics {
    /// Where the first card starts, in the TAB BODY's coordinates: the ferry's panel y 35 less the 32 pt the panel spends on its padding, tab row and gap above the body (the body starts at panel y 32 — the same 3 pt "source wins"
    /// difference FX and LANES carry).
    static let top: CGFloat = 3
    static let gap: CGFloat = 6
    static let landscapeCardHeight: CGFloat = 60
    static let minCardHeight: CGFloat = 52
    static let padVertical: CGFloat = 4, padRight: CGFloat = 8
    static let toggleWidth: CGFloat = 44, toggleGap: CGFloat = 6
    static let stripHeight: CGFloat = 20, stripGap: CGFloat = 4
    static let minReadoutHeight: CGFloat = 24
    static let slotCount = 16, slotGap: CGFloat = 2, slotRadius: CGFloat = 3
    static let cardRadius: CGFloat = 10
    static let barWidth: CGFloat = 2, barGap: CGFloat = 1, barRadius: CGFloat = 1
    static let barHeights: [CGFloat] = [14, 12, 10, 8]
    static let restDot: CGFloat = 2
    static let cellLabelTop: CGFloat = 7, cellLabelGap: CGFloat = 4
    static let progressHeight: CGFloat = 2, progressBottom: CGFloat = 1, progressInset: CGFloat = 8, progressMinShare = 0.06
    static let cellPressedRadius: CGFloat = 6
    static let discSize: CGFloat = 28
    /// RATCH EXPAND (§4): the collapsed row's config button — a 44-wide full-height target on the card's RIGHT edge, mirroring the toggle on the left.
    static let configWidth: CGFloat = 44
}

struct EmitterRatchetLayout: Equatable {
    /// The four cards in the tab body's coordinates.
    var cards: [CGRect]
    /// Everything below is CARD-LOCAL (origin = the card's top-left corner), the same for all four cards.
    var toggle: CGRect              // the 44 × inner-height touch target at the card's left edge (the disc is centred in it)
    var strip: CGRect               // the 16-slot strip, 20 tall
    var slots: [CGRect]             // 16 equal slots
    var cells: [CGRect]             // the readout cells (RATCH v2 collapsed: STEPS · HITS · OFFSET; VELOCITY: five)
    var chipGroup: CGRect?          // RATCH v2 §5.4: the ×2 ×3 ×4 chip group at the readout row's trailing end (nil when none reserved)
    var config: CGRect?             // RATCH EXPAND (§4): the config button on the card's right edge, card-local; nil when the layout reserves none
    var cardHeight: CGFloat
    /// §4.8: a card under 52 pt — the frame is reported (and listed in the page's floors) rather than shrunk or left empty.
    var belowFloor: Bool { cardHeight < EmitterRatchetMetrics.minCardHeight - 0.01 }
}

/// §4.2–§4.8. `bodySize` is the tab body (the panel less its padding, tab row and gap). Landscape: cards 60 tall, 6 apart, from y 3. Portrait: the four cards share the height equally (6 apart, 35 above in panel terms and the panel's
/// own 8 below), the readout row taking whatever the 20 pt strip leaves (never under 24). A landscape card that cannot be 60 shares the height the same way.
/// `cellCount` is the number of readout cells (RATCH collapsed: 4; the VELOCITY tab reuses this layout with 5). `config` (RATCH EXPAND §4) reserves a 44-wide button on the card's RIGHT edge (the strip and readout shrink by 44 + 6);
/// the toggle, strip and slots are otherwise shared.
func emitterRatchetLayout(bodySize: CGSize, portrait: Bool, cellCount: Int = EmitterRatchetField.allCases.count, config: Bool = false,
                          stripHeight: CGFloat = EmitterRatchetMetrics.stripHeight, chipGroupW: CGFloat = 0) -> EmitterRatchetLayout {
    typealias M = EmitterRatchetMetrics
    let w = max(0, bodySize.width)
    let shared = (bodySize.height - M.top - 3 * M.gap) / 4
    let h = max(0, portrait ? shared : min(M.landscapeCardHeight, shared))
    let cards = (0..<4).map { CGRect(x: 0, y: M.top + CGFloat($0) * (h + M.gap), width: w, height: h) }
    let innerH = max(0, h - 2 * M.padVertical)
    let colX = M.toggleWidth + M.toggleGap
    let configReserve: CGFloat = config ? (M.configWidth + M.toggleGap) : 0   // §4: the config button mirrors the toggle on the right, so the strip+readout column loses 44 + 6
    let colW = max(0, w - M.padRight - colX - configReserve)
    let toggle = CGRect(x: 0, y: M.padVertical, width: M.toggleWidth, height: innerH)
    let strip = CGRect(x: colX, y: M.padVertical, width: colW, height: stripHeight)   // RATCH v2 §5.3: the strip can be taller (26) than the shared default (20, VELOCITY)
    let slotW = max(0, (colW - CGFloat(M.slotCount - 1) * M.slotGap) / CGFloat(M.slotCount))
    let slots = (0..<M.slotCount).map { CGRect(x: colX + CGFloat($0) * (slotW + M.slotGap), y: M.padVertical, width: slotW, height: stripHeight) }
    let readoutY = M.padVertical + stripHeight + M.stripGap
    let readoutH = max(M.minReadoutHeight, innerH - stripHeight - M.stripGap)
    // RATCH v2 §5.4: when a chip group is reserved, the cells share (colW − chipGroupW − gap) and the group sits at the trailing end.
    let cellsW = chipGroupW > 0 ? max(0, colW - chipGroupW - M.toggleGap) : colW
    let n = max(1, cellCount)
    let cellW = cellsW / CGFloat(n)
    let cells = (0..<n).map { CGRect(x: colX + CGFloat($0) * cellW, y: readoutY, width: cellW, height: readoutH) }
    let chipGroup: CGRect? = chipGroupW > 0 ? CGRect(x: colX + cellsW + M.toggleGap, y: readoutY, width: chipGroupW, height: readoutH) : nil
    let cfg: CGRect? = config ? CGRect(x: colX + colW + M.toggleGap, y: M.padVertical, width: M.configWidth, height: innerH) : nil
    return EmitterRatchetLayout(cards: cards, toggle: toggle, strip: strip, slots: slots, cells: cells, chipGroup: chipGroup, config: cfg, cardHeight: h)
}

/// RATCH v2 §5.4: the collapsed RATCH readout cells — STEPS · HITS · OFFSET (STRIKES became the ×2 ×3 ×4 chips; CHANCE / RESTART are in the expanded view).
let emitterRatchetCollapsedFields: [EmitterRatchetField] = [.steps, .hits, .offset]

// RATCH v2 §6.9/§8.4/§8.5 — the BEND and DEPTH value cells: their text, and the relative drag (a 6 pt start, then 10 per 10 pt for BEND / 5 per 3 pt for DEPTH; `dy` = the gesture's translation.height, negative = up = RUSH / more).
func emitterRatchetBendText(_ bend: Int) -> String { bend == 0 ? "EVEN" : (bend > 0 ? "RUSH \(bend)" : "DRAG \(abs(bend))") }
func emitterRatchetDepthText(_ depth: Int) -> String { "\(depth)%" }
private func emitterRatchetDragPast(_ dy: CGFloat) -> CGFloat { let up = -dy; return up > 6 ? up - 6 : (up < -6 ? up + 6 : 0) }
func emitterRatchetBendFromDrag(start: Int, translationHeight dy: CGFloat) -> Int {   // §8.4
    max(-100, min(100, start + Int((emitterRatchetDragPast(dy) / 10).rounded()) * EmitterRatchet.bendStep))
}
func emitterRatchetDepthFromDrag(start: Int, translationHeight dy: CGFloat) -> Int {   // §8.5
    max(0, min(100, start + Int((emitterRatchetDragPast(dy) / 3).rounded()) * EmitterRatchet.depthStep))
}

/// §4.5: the strike bars of a hit slot — `strikes` bars, centred in the slot, 2 wide, 1 apart, 14 / 12 / 10 / 8 tall in strike order.
func emitterRatchetBarRects(in slot: CGRect, strikes: Int) -> [CGRect] {
    typealias M = EmitterRatchetMetrics
    let n = max(0, min(M.barHeights.count, strikes))
    guard n > 0 else { return [] }
    let total = CGFloat(n) * M.barWidth + CGFloat(n - 1) * M.barGap
    let x0 = slot.midX - total / 2
    return (0..<n).map { CGRect(x: x0 + CGFloat($0) * (M.barWidth + M.barGap), y: slot.midY - M.barHeights[$0] / 2, width: M.barWidth, height: M.barHeights[$0]) }
}
/// §4.5: the 2 × 2 dot of a rest slot, centred.
func emitterRatchetRestDot(in slot: CGRect) -> CGRect {
    CGRect(x: slot.midX - EmitterRatchetMetrics.restDot / 2, y: slot.midY - EmitterRatchetMetrics.restDot / 2, width: EmitterRatchetMetrics.restDot, height: EmitterRatchetMetrics.restDot)
}
/// §4.5: the bars' alpha — 0.5 at CHANCE 0, 1.0 at CHANCE 100.
func emitterRatchetBarAlpha(chance: Int) -> Double { 0.5 + 0.5 * Double(max(0, min(100, chance))) / 100 }

// MARK: - the readout cells (§4.6, §4.7, §6.2)

/// §4.7: STEPS "8"; HITS "3"; OFFSET "0", else "+" and the value; CHANCE the value and "%"; STRIKES "×" and the value.
func emitterRatchetValueText(_ f: EmitterRatchetField, _ r: EmitterRatchet) -> String {
    switch f {
    case .steps: return "\(r.steps)"
    case .hits: return "\(r.hits)"
    case .offset: return r.offset == 0 ? "0" : "+\(r.offset)"
    case .chance: return "\(r.chance)%"
    case .strikes:   // RATCH EXPAND §4.6: FIX "×3" · RANGE "×2–4" · HIT "×VAR" (the count varies per hit)
        switch r.mode {
        case .fix: return "\u{00D7}\(r.strikes)"
        case .range: return "\u{00D7}\(r.rangeMin)\u{2013}\(r.rangeMax)"
        case .hit: return "\u{00D7}VAR"
        }
    case .restart: return r.restartBars == 0 ? "FREE" : "\(r.restartBars)"   // RESTART (2026-11-03): 0 = FREE (no restart), else the bar count; the label and VoiceOver carry the "bars" unit
    }
}
/// §4.6: the progress bar's fill — the value's share of its range, (v − min) ÷ (max − min), never under 6 % of the track.
func emitterRatchetBarShare(_ f: EmitterRatchetField, _ r: EmitterRatchet) -> Double {
    let range = f.range(in: r)
    let span = Double(range.upperBound - range.lowerBound)
    let share = span > 0 ? Double(f.value(of: r) - range.lowerBound) / span : 1
    return max(EmitterRatchetMetrics.progressMinShare, min(1, share))
}
/// §6.2: a drag starts once the touch has moved 6 pt …
let emitterRatchetDragActivation: CGFloat = 6
/// … then raises the value by one step per this much upward travel (measured from where the touch went down): STEPS, HITS and OFFSET one per 10 pt, CHANCE 5 per 3 pt, STRIKES one per 18 pt.
func emitterRatchetPointsPerStep(_ f: EmitterRatchetField) -> CGFloat {
    switch f { case .steps, .hits, .offset, .restart: return 10; case .chance: return 3; case .strikes: return 18 }
}
/// §6.2: the value a drag has reached — `start` plus a whole number of steps for the travel so far (up positive), clamped at the ends by `setting` (never wrapped).
/// RATCH EXPAND §7.5: the collapsed STRIKES cell is a MASTER drag — in FIX it moves `strikes`; in RANGE it slides the whole MIN…MAX window by the same amount (keeping the width where the ends allow); in HIT it does nothing (the per-hit counts are edited in the expanded view).
func emitterRatchetDragValue(_ f: EmitterRatchetField, start r: EmitterRatchet, travelUp: CGFloat) -> EmitterRatchet {
    let steps = Int((travelUp / emitterRatchetPointsPerStep(f)).rounded(.towardZero))
    if f == .strikes {
        switch r.mode {
        case .fix: return f.setting(r.strikes + steps, in: r)
        case .range:
            // slide the window: shift both ends, but never past their own bounds, and keep MIN ≤ MAX (normalized() enforces it as a backstop)
            var m = r
            let width = r.rangeMax - r.rangeMin
            var newMin = max(EmitterRatchet.minRangeMin, min(EmitterRatchet.maxRange, r.rangeMin + steps))
            var newMax = max(EmitterRatchet.minRangeMax, min(EmitterRatchet.maxRange, newMin + width))
            if newMax == EmitterRatchet.maxRange { newMin = max(EmitterRatchet.minRangeMin, min(newMin, newMax - width)) }   // when the top clamps, pull MIN down so the window keeps its width
            newMin = min(newMin, newMax)
            m.rangeMin = newMin; m.rangeMax = newMax
            return m.normalized()
        case .hit: return r
        }
    }
    return f.setting(f.value(of: r) + steps * f.step, in: r)
}

/// One drag on a value cell of a ratchet (STEPS, HITS …): the ratchet it counts from, and what it has left there. The cell used to write the WHOLE ratchet as it was when the drag began, with its one value moved; so whatever else had changed
/// that ratchet since, a scene that landed under the finger, a tap in another window, a finger on the cell beside this one, was taken back by the finger's next move (review 2026-12-26; the morning's review found the same of VEL/GATE's stroke).
/// While nothing else touches the ratchet, this writes what the cell always wrote. When something has, the cell's own value goes into the ratchet as it is NOW, and the drag counts on from that.
struct EmitterRatchetCellDrag: Equatable {
    private(set) var start: EmitterRatchet, left: EmitterRatchet
    /// The finger's travel where the drag last began to count.
    private var origin: CGFloat = 0
    init(_ r: EmitterRatchet) { start = r; left = r }
    /// What the finger has reached, counted from where the drag began.
    func reached(_ f: EmitterRatchetField, travelUp: CGFloat) -> EmitterRatchet { emitterRatchetDragValue(f, start: start, travelUp: travelUp - origin).normalized() }
    /// …and what that makes of the ratchet as it is `now`.
    mutating func write(_ f: EmitterRatchetField, travelUp: CGFloat, into now: EmitterRatchet) -> EmitterRatchet {
        let target = reached(f, travelUp: travelUp)
        guard now != left else { left = target; return target }
        if f == .strikes, start.mode != now.mode { start = now; left = now; origin = travelUp; return now }      // STRIKES counts another thing in another mode (§7.5): from here on, what is there
        let to = Self.own(f, of: target, in: now)
        start = Self.own(f, of: start, in: now); left = to
        return to
    }
    /// `r` with the cell's own value as `from` has it, and nothing else of `from`. STRIKES' own is the count, or in RANGE its MIN and MAX (§7.5).
    static func own(_ f: EmitterRatchetField, of from: EmitterRatchet, in r: EmitterRatchet) -> EmitterRatchet {
        if f == .strikes, r.mode != .fix {
            guard r.mode == .range, from.mode == .range else { return r }
            var m = r; m.rangeMin = from.rangeMin; m.rangeMax = from.rangeMax; return m.normalized()
        }
        return f.value(of: from) == f.value(of: r) ? r : f.setting(f.value(of: from), in: r)
    }
}

// MARK: - VoiceOver (§8)

let emitterRatchetLetters = ["A", "B", "C", "D"]
/// DRUM RATCH ON THE LANES §6: whose ratchet a control belongs to. 0…3 = an output ("Emitter A"); 8 + slot = a lane's part ("Lane 2 drum", "Lane 2 kit"; slot = lane·2 + part), as the engine tags them.
func emitterRatchetOwner(_ x: Int) -> String {
    x >= 8 ? "Lane \((x - 8) / 2 % 4 + 1) \((x - 8) % 2 == 0 ? "drum" : "kit")" : "Emitter \(emitterRatchetLetters[max(0, min(3, x))])"
}
func emitterRatchetTabAccessibilityLabel() -> String { "Ratchet" }
/// RATCH EXPAND §8: the collapsed config button and its open/closed state.
func emitterRatchetConfigLabel(output x: Int) -> String { x >= 8 ? "\(emitterRatchetOwner(x)) ratchet settings" : "Configure emitter \(emitterRatchetLetters[max(0, min(3, x))])" }
func emitterRatchetConfigValue(open: Bool) -> String { open ? "open" : "closed" }
func emitterRatchetToggleLabel(output x: Int) -> String { x >= 8 ? "\(emitterRatchetOwner(x)) ratchet" : "Ratchet on emitter \(emitterRatchetLetters[max(0, min(3, x))])" }
func emitterRatchetToggleValue(on: Bool) -> String { on ? "on" : "off" }
/// "Emitter A pattern, 3 of 8, offset 0, 3 strikes" — `counts` is "hits" or "steps" in a dev build (as FX COUNTS reads), nil in release. One static element: it is not announced as it plays.
func emitterRatchetStripLabel(output x: Int, _ r: EmitterRatchet, counts: String?) -> String {   // RATCH v2 §9.1
    let strikesPart: String
    if r.perHitResolved { strikesPart = "strikes per hit" }
    else { let m = r.countsMembers; strikesPart = m.count <= 1 ? "strikes \(m.first ?? 2)" : "strikes \(m.dropLast().map(String.init).joined(separator: ", ")) or \(m.last!)" }
    let len = r.lengthResolved
    let lengthPart = len == .auto ? "length auto" : (len == .half ? "length half step" : "length \(Int(len.steps)) step\(len == .one ? "" : "s")")
    let bend = r.bendResolved, bendPart = bend == 0 ? "even" : (bend > 0 ? "rush \(bend)" : "drag \(abs(bend))")
    var s = "\(emitterRatchetOwner(x)) pattern, \(r.hits) of \(r.steps)\(counts.map { " \($0)" } ?? ""), offset \(r.offset), \(strikesPart), \(lengthPart), \(bendPart)"
    if r.velResolved != .flat { s += ", \(r.velResolved == .fade ? "fade" : "swell") \(r.depthResolved) percent" }   // §9.1 leave out the velocity part when FLAT
    return s
}
/// "Emitter A steps 8" · "hits 3" · "offset plus 2" (0 reads "0") · "chance 75 percent" · "strikes 3".
func emitterRatchetCellLabel(output x: Int, _ f: EmitterRatchetField, _ r: EmitterRatchet) -> String {
    let who = emitterRatchetOwner(x)
    switch f {
    case .steps: return "\(who) steps \(r.steps)"
    case .hits: return "\(who) hits \(r.hits)"
    case .offset: return r.offset == 0 ? "\(who) offset 0" : "\(who) offset plus \(r.offset)"
    case .chance: return "\(who) chance \(r.chance) percent"
    case .strikes: return "\(who) strikes \(r.strikes)"
    case .restart: return r.restartBars == 0 ? "\(who) restart off" : "\(who) restart every \(r.restartBars == 1 ? "bar" : "\(r.restartBars) bars")"
    }
}

// MARK: - the flare (§5.3, §5.4)

/// What an output's toggle and strip flash for its most recent RATCHED or MISSED hit: the lane that struck it, which of the two it was, and the PULSE flash envelope `f` (0…1, τ 0.16 s, gone after 1.5 s — the same timing the
/// emitter circles' sounding flare used). With several lanes striking at once the LOWEST-numbered lane's colour is used (§5.3).
struct EmitterRatchetFlare: Equatable {
    var lane: Int
    var ratcheted: Bool      // RATCHED ⇒ lane100 bars, a thickened ring and a wash; MISSED ⇒ lane100 bars at 35 % and no ring flare (§5.4)
    var f: Double
}
func emitterRatchetFlare(output x: Int, strikes: [[EuclideousPulseStrike]], now: Double, scale: Double) -> EmitterRatchetFlare? {
    guard x >= 0, x < 4, scale > 0 else { return nil }
    let bit = UInt8(1) << UInt8(x)
    var best: (lane: Int, at: Double, ratcheted: Bool, vel: Int)? = nil
    for lane in 0..<min(4, strikes.count) {
        // the lane's newest strike that has happened and that this output ratcheted or missed
        guard let s = strikes[lane].last(where: { $0.onsetAt <= now && ($0.emitMasks & 0x0F & bit != 0 || ($0.emitMasks >> 4) & bit != 0) }) else { continue }
        let ratcheted = s.emitMasks & 0x0F & bit != 0
        let vel = Int(max(s.riffVel, s.notesVel))
        // a later strike wins; strikes within 5 ms of each other are the same moment — the lower lane keeps it
        if best == nil || s.onsetAt > best!.at + 0.005 { best = (lane, s.onsetAt, ratcheted, vel) }
    }
    guard let b = best else { return nil }
    let env = euclideousPulseEnvelopes(velocity: b.vel, seconds: now - b.at, scale: scale)
    return env.f > 0 ? EmitterRatchetFlare(lane: b.lane, ratcheted: b.ratcheted, f: env.f) : nil
}
