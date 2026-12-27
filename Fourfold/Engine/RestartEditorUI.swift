//  RestartEditorUI.swift — RESTART UNITS ferry (2026-11-04), slices C and D: everything the restart TILES and the restart EDITOR show or do, as pure functions (Foundation + CoreGraphics only) — the tile's text, look and
//  VoiceOver label; the editor's frames at any size; each tap's edit; the 16-cell timeline; the VoiceOver strings. The views (`EuclideousPage.swift`) only paint what this computes and call these for a tap, so the tests read the
//  numbers the screen is built from.

import Foundation
import CoreGraphics

/// RESETS V2 §3.3 — the opacity an INACTIVE (FREE) restart row draws at on the RESETS card. A RESETS-local constant on purpose: the old 42 % was the SHARED `EuclideousLaneDimStyle.opacity` (muted/solo lane dimming), which must not change.
let euclideousResetsFreeDim: Double = 0.6

// MARK: - the tile (§6, §9.1)

/// What a restart tile shows for one part of one lane. `kind` rhythm / melody; `ownLane` 0…3.
struct EuclideousRestartTileSpec: Equatable {
    /// §6.1: a rhythm tile is set when its chain is active; a melody tile when its chain is active or WITH RHYTHM is on.
    var isSet: Bool
    /// The value: the links joined with U+00B7, "RHYTHM" for a melody tile whose chain is inactive with WITH RHYTHM on, otherwise "FREE".
    var valueText: String
    /// BAR / PASS / RIFF / HIT — only for an active chain of 1–3 links.
    var unitText: String?
    /// The lane whose 7 × 7 square the tile wears: an active chain whose unit reads a source other than the lane itself.
    var sourceLane: Int?
    /// MELODY only: the link glyph — shown when WITH RHYTHM is on AND the melody chain is active (§4.2). An inactive chain with WITH RHYTHM reads "RHYTHM" with no glyph.
    var showsLinkGlyph: Bool
    /// The lane whose colour the outer fill takes: the source lane when `sourceLane` is set, else the lane's own.
    var fillLane: Int
    /// The text as it reads, for tests and the layout check: "2·1·1 PASS", "RHYTHM", "FREE".
    var text: String { unitText.map { valueText + " " + $0 } ?? valueText }
}
func euclideousRestartTileSpec(rhythm: Bool, settings s: EuclideousRestartSettings, ownLane: Int) -> EuclideousRestartTileSpec {
    let own = max(0, min(3, ownLane))
    let chain = rhythm ? s.rhythm : s.melody
    let active = rhythm ? s.rhythmActive : s.melodyActive
    let readsSource = active && (rhythm ? s.rhythmUnit.readsSource : s.melodyUnit.readsSource)
    let source = rhythm ? s.rhythmSource : s.melodySource
    let withRhythm = !rhythm && s.withRhythm
    let value: String
    if active { value = chain.links.map { String($0) }.joined(separator: "\u{B7}") } else if withRhythm { value = "RHYTHM" } else { value = "FREE" }
    let unit: String? = active && chain.count <= 3 ? (rhythm ? s.rhythmUnit.rawValue : s.melodyUnit.rawValue) : nil
    let src: Int? = readsSource && source != own ? max(0, min(3, source)) : nil
    // §4.2: the link glyph shows only when WITH RHYTHM is on AND the melody chain is active (value = the links). An inactive chain with WITH RHYTHM reads "RHYTHM" with no glyph.
    return EuclideousRestartTileSpec(isSet: active || withRhythm, valueText: value, unitText: unit, sourceLane: src, showsLinkGlyph: withRhythm && active, fillLane: src ?? own)
}

/// §6.2's fit rule, from the page's own type: monospaced heavy glyphs are ≈ 0.6 em wide plus tracking. The right-hand group is (link glyph 10) + (source square 7) + value (13 pt) + unit (8 pt, tracked 0.08 em), sp3 apart; the name is
/// the arrow (8) + 3 + "RHYTHM" / "MELODY" (8 pt, tracked 0.1 em — §4.1 dropped the " RESTART"). Drop the unit first, then truncate the name; never shrink.
struct EuclideousRestartTileFit: Equatable {
    var showsUnit: Bool
    var nameTruncates: Bool
    var groupWidth: CGFloat
    var nameWidth: CGFloat
}
func euclideousRestartTileFit(spec: EuclideousRestartTileSpec, name: String, tileWidth: CGFloat) -> EuclideousRestartTileFit {
    func mono(_ s: String, size: CGFloat, tracking: CGFloat) -> CGFloat { CGFloat(s.count) * (0.6 * size + tracking) }
    let avail = max(0, tileWidth - 20)                       // 10 pt either side
    let nameW = 8 + 3 + mono(name, size: 8, tracking: 0.8)   // §4.1: the name is "RHYTHM" / "MELODY" alone (no " RESTART")
    var items: [CGFloat] = []
    if spec.showsLinkGlyph { items.append(10) }
    if spec.sourceLane != nil { items.append(7) }
    items.append(mono(spec.valueText, size: 13, tracking: 0))
    func width(withUnit: Bool) -> CGFloat {
        var all = items
        if withUnit, let u = spec.unitText { all.append(mono(u, size: 8, tracking: 0.64)) }
        return all.reduce(0, +) + 3 * CGFloat(max(0, all.count - 1))
    }
    let hasUnit = spec.unitText != nil
    let showsUnit = hasUnit && nameW + 4 + width(withUnit: true) <= avail          // the unit goes first when the group does not fit beside the full name
    let g = width(withUnit: showsUnit)
    return EuclideousRestartTileFit(showsUnit: showsUnit, nameTruncates: nameW + 4 + g > avail, groupWidth: g, nameWidth: nameW)
}

/// §9.1: the tile's VoiceOver label from the resolved settings. `lane` numbers are 1-based in speech.
func euclideousRestartTileLabel(rhythm: Bool, settings s: EuclideousRestartSettings, ownLane: Int) -> String {
    let own = max(0, min(3, ownLane))
    let head = rhythm ? "Rhythm restarts" : "Melody restarts"
    let chain = rhythm ? s.rhythm : s.melody
    let active = rhythm ? s.rhythmActive : s.melodyActive
    let withRhythm = !rhythm && s.withRhythm
    guard active else { return withRhythm ? "\(head) with the rhythm" : "\(head), free" }
    let unit = rhythm ? s.rhythmUnit.word : s.melodyUnit.word
    let readsSource = rhythm ? s.rhythmUnit.readsSource : s.melodyUnit.readsSource
    let source = rhythm ? s.rhythmSource : s.melodySource
    func plural(_ n: Int) -> String { n == 1 ? unit : (unit == "pass" ? "passes" : unit + "s") }
    let other = readsSource && source != own
    let tail = other ? " of lane \(source + 1)" : ""
    var body: String
    if chain.count == 1 {
        let n = chain.link(0)
        if n == 1 { body = "every \(unit)\(tail)" } else { body = "every \(n) \(plural(n))\(tail)" }
    } else {
        let parts = chain.links.map { Int($0) }
        body = "after \(parts[0]) \(plural(parts[0]))\(tail), then " + parts.dropFirst().map { String($0) }.joined(separator: ", then ") + ", repeating"
    }
    return "\(head) \(body)" + (withRhythm ? ", and with the rhythm" : "")
}

// MARK: - the editor's frames (§7.4, §7.6)

// RESTARTS EDITOR V2 (2026-11-06) §2.2: the switches are gone — a FREE pill at the head of row 1 shows a chain is inactive, and a dedicated LINK ROW between the sections carries the melody's WITH RHYTHM (a link button in the label column + a line that
// lights the lane colour). Sections: RHYTHM y32–106, link row y108–128, MELODY y130–204 at the reference (338.5 × 208); rows within a section are row1 y0–24, row2 y28–56, row3 y60–74. Count chips are fixed 44 × 28 and the + box 28 × 28 (no empty slots).
enum EuclideousRestartEditorMetricsV2 {
    static let pad: CGFloat = 8
    static let headerTop: CGFloat = 8, headerH: CGFloat = 20, gapAfterHeader: CGFloat = 4
    static let sectionH: CGFloat = 74, sectionHNoTimeline: CGFloat = 56
    static let gapRhythmToLink: CGFloat = 2, linkRowH: CGFloat = 20, gapLinkToMelody: CGFloat = 2, bottomPad: CGFloat = 4
    static let referenceHeight: CGFloat = 208, compactHeight: CGFloat = 172
    static let labelX: CGFloat = 8, labelW: CGFloat = 56, blockX: CGFloat = 68
    static let row1H: CGFloat = 24, row2Top: CGFloat = 28, row2H: CGFloat = 28, row3Top: CGFloat = 60, row3H: CGFloat = 14
    // row 1 — FREE pill · three unit chips · four source squares
    static let freePillW: CGFloat = 40, freePillH: CGFloat = 24, freeToChipsGap: CGFloat = 8
    static let chipW: CGFloat = 40, chipGap: CGFloat = 4
    static let sourceHitW: CGFloat = 18, sourceHitGap: CGFloat = 4, sourceGlyph: CGFloat = 12
    // row 2 — count chips (only the real links) + a 28 pt add box (only when < 4 links)
    static let countChipW: CGFloat = 44, countChipH: CGFloat = 28, countChipGap: CGFloat = 4, addBoxW: CGFloat = 28
    // the link row's button, in the label column
    static let linkButtonW: CGFloat = 34, linkButtonH: CGFloat = 20
    static let cellGap: CGFloat = 2, cellH: CGFloat = 14, cellCount = 16
    /// The x of the first unit chip (after the FREE pill): 116 at the reference.
    static var chipStartX: CGFloat { blockX + freePillW + freeToChipsGap }
    /// The four source squares' span (right-aligned to the content's trailing edge): 84 pt.
    static var sourcesSpan: CGFloat { 4 * sourceHitW + 3 * sourceHitGap }
}
struct EuclideousRestartSectionFramesV2: Equatable {
    var top: CGFloat
    var labelColumn: CGRect                 // row 1 label (the name), editor coordinates
    var freePill: CGRect                    // 40 × 24, at x 68
    var chips: [CGRect]                     // 3 unit chips
    var sources: [CGRect]                   // 4 hit areas (18 × 24), right-aligned
    var countChips: [CGRect]                // 4 fixed 44 × 28 positions; the view draws `count` of them, then the + box at countChips[count]
    var axisLabel: CGRect?                  // nil when the timeline is dropped
    var cells: [CGRect]                     // 16 timeline cells (empty when dropped)
    /// The + box (28 × 28) when a count-chip slot is still free (< `countChips.count` links) — at slot `count`, left-aligned, 28 wide. (AMEND 1 §1.1: the cap is the slot array's length — 4 in the overlay/V2 card, 6 on the live V3 card — so a six-link V3 chain still gets a +.)
    func addBox(count: Int) -> CGRect? {
        guard count >= 0, count < countChips.count else { return nil }
        let r = countChips[count]
        return CGRect(x: r.minX, y: r.minY, width: EuclideousRestartEditorMetricsV2.addBoxW, height: r.height)
    }
    /// draft 3 §4.8: the − box (28 wide), shown at 2+ links — sp4 after the + box, or after the last chip when every slot is full (so four links + − end at x 220, §4.9). nil below 2 links. (AMEND 1: no magic `4*48` — derived from the last chip so it follows the slot count.)
    func minusBox(count: Int) -> CGRect? {
        guard count >= 2 else { return nil }
        let h = countChips.first?.height ?? 28, y = countChips.first?.minY ?? 0
        if let add = addBox(count: count) { return CGRect(x: add.maxX + 4, y: add.minY, width: EuclideousRestartEditorMetricsV2.addBoxW, height: add.height) }
        if let last = countChips.last { return CGRect(x: last.maxX + 4, y: y, width: EuclideousRestartEditorMetricsV2.addBoxW, height: h) }
        return CGRect(x: 0, y: y, width: EuclideousRestartEditorMetricsV2.addBoxW, height: h)
    }
}
struct EuclideousRestartEditorFramesV2: Equatable {
    var size: CGSize
    var header: CGRect
    var rhythm: EuclideousRestartSectionFramesV2
    var melody: EuclideousRestartSectionFramesV2
    /// The link row between the two sections (§2.2): the WITH RHYTHM button in the label column and the tie line across the right block.
    var linkButton: CGRect
    var linkLine: CGRect
    var showsTimelines: Bool
    /// The right block's width (x 68 to the content's trailing edge): 262.5 at the reference.
    var rightWidth: CGFloat
    /// §7.6: does row 1 fit (the FREE pill, three chips and four source squares need 260 pt of right block)? Reported by the page's floors; nothing shrinks.
    var row1Fits: Bool
    /// Does the bottom edge clip (the editor is under 172)?
    var clipsBottom: Bool
}
func euclideousRestartEditorFramesV2(size: CGSize) -> EuclideousRestartEditorFramesV2 {
    typealias M = EuclideousRestartEditorMetricsV2
    let contentRight = max(M.blockX, size.width - M.pad)
    let rw = contentRight - M.blockX
    let timelines = size.height >= M.referenceHeight
    let sectionH = timelines ? M.sectionH : M.sectionHNoTimeline
    let slack = timelines ? size.height - M.referenceHeight : 0
    let rhythmTop = M.headerTop + M.headerH + M.gapAfterHeader + slack / 2
    let linkTop = rhythmTop + sectionH + M.gapRhythmToLink
    let melodyTop = linkTop + M.linkRowH + M.gapLinkToMelody + slack / 2
    func section(top: CGFloat) -> EuclideousRestartSectionFramesV2 {
        let freePill = CGRect(x: M.blockX, y: top, width: M.freePillW, height: M.freePillH)
        let chips = (0..<3).map { CGRect(x: M.chipStartX + CGFloat($0) * (M.chipW + M.chipGap), y: top, width: M.chipW, height: M.row1H) }
        let srcX = contentRight - M.sourcesSpan
        let sources = (0..<4).map { i in CGRect(x: srcX + CGFloat(i) * (M.sourceHitW + M.sourceHitGap), y: top, width: M.sourceHitW, height: M.row1H) }
        let countChips = (0..<4).map { CGRect(x: M.blockX + CGFloat($0) * (M.countChipW + M.countChipGap), y: top + M.row2Top, width: M.countChipW, height: M.countChipH) }
        let cellW = max(0, (rw - 30) / 16)   // defensive: the page floors gate the editor well above the width where this would go negative
        let cells: [CGRect] = timelines ? (0..<M.cellCount).map { CGRect(x: M.blockX + CGFloat($0) * (cellW + M.cellGap), y: top + M.row3Top, width: cellW, height: M.cellH) } : []
        return EuclideousRestartSectionFramesV2(
            top: top, labelColumn: CGRect(x: M.labelX, y: top, width: M.labelW, height: M.row1H), freePill: freePill, chips: chips, sources: sources, countChips: countChips,
            axisLabel: timelines ? CGRect(x: M.labelX, y: top + M.row3Top, width: M.labelW, height: M.row3H) : nil, cells: cells)
    }
    let needed = M.headerTop + M.headerH + M.gapAfterHeader + sectionH + M.gapRhythmToLink + M.linkRowH + M.gapLinkToMelody + sectionH + M.bottomPad
    let linkButton = CGRect(x: M.labelX, y: linkTop + (M.linkRowH - M.linkButtonH) / 2, width: M.linkButtonW, height: M.linkButtonH)
    let linkLine = CGRect(x: M.blockX, y: linkTop + M.linkRowH / 2 - 1, width: rw, height: 2)
    return EuclideousRestartEditorFramesV2(size: size, header: CGRect(x: M.pad, y: M.headerTop, width: max(0, size.width - 2 * M.pad), height: M.headerH),
                                           rhythm: section(top: rhythmTop), melody: section(top: melodyTop), linkButton: linkButton, linkLine: linkLine,
                                           showsTimelines: timelines, rightWidth: rw,
                                           row1Fits: rw >= 260 - 1e-9, clipsBottom: size.height < needed - 1e-9)
}

// MARK: - RESETS TAB (2026-11-13): the controls on the lane card, no pop-up

/// RESETS TAB §1 — the card layout. The restart controls move out of the overlay editor onto the lane card's body: the body splits into a RHYTHM half (top) and a MELODY half (bottom), each led by its existing progress tile, with the WITH
/// RHYTHM link row as the divider. `size` is the card's content area (TW × B, §1.1; TW = the tiles' width as built, B = the RHYTHM tile's top to the card's content bottom). These are the editor's OWN views, moved — so the per-half control
/// geometry reuses `EuclideousRestartSectionFramesV2` (freePill / chips / sources / countChips / addBox), only with the card's x-anchors (FREE at x 0, no label column) and no timeline (the tile is the progress bar, §3.3). Pure + Foundation-only
/// so `ResetsCardLayoutTests` reads the exact frames.
struct EuclideousResetsCardLayout: Equatable {
    /// §1.7's shrink ladder: the FULL layout, then (a) the gap under each tile 4 → 2, (b) also count chips 24 tall, (c) also the link row 16 tall; `cantFit` if even (c) is too short (report; nothing shrinks further).
    enum Case: Equatable { case full, a, b, c, cantFit }
    var size: CGSize
    var tileH: CGFloat                           // T, as built (44)
    var h: CGFloat                               // H — a half's height; §1.2 H = (B − linkH) / 2
    var linkH: CGFloat                           // the link row's height (20, or 16 in case c)
    var rhythmTile: CGRect                       // x 0, y 0, TW × T
    var melodyTile: CGRect                       // x 0, y H + linkH, TW × T
    var rhythm: EuclideousRestartSectionFramesV2 // card frames (absolute, card coordinates), no timeline
    var melody: EuclideousRestartSectionFramesV2
    var linkButton: CGRect                       // the WITH RHYTHM button's DRAWN frame (34 × linkButtonH), x 0
    var linkButtonHit: CGRect                    // §1.5: the hit area, x 0–40 by linkH
    var linkLine: CGRect                         // draft 3 §3.4: x 42 → TW − 56 (stops 8 short of the count box), 1.5 pt, centred
    var countBox: CGRect                         // draft 3 §3.3: the lane's resolve count "N OF P" — 48 wide, trailing edge at TW
    var appliedCase: Case
    var row1Fits: Bool                           // §1.8: row 1 needs TW ≥ 262 (FREE, units, sp8, squares)
}
func euclideousResetsCardLayout(size: CGSize) -> EuclideousResetsCardLayout {
    let T: CGFloat = 44                          // §1.3: the tile's height as built
    let TW = max(1, size.width), B = size.height
    // §1.3 row 1 (24 tall) · the gap below it (4) · row 2 (count chips). The half's content is `T + gapUnderTile + 24 + 4 + row2H`; FULL = T + 60.
    // §1.7, in order, first that fits: FULL needs H ≥ T+60; (a) gap 4→2 needs H ≥ T+58; (b) also row2 24 tall needs H ≥ T+54; (c) also link 20→16 (so H grows) needs H ≥ T+54.
    func hFor(_ linkH: CGFloat) -> CGFloat { (B - linkH) / 2 }
    let chosen: (c: EuclideousResetsCardLayout.Case, gapUnderTile: CGFloat, row2H: CGFloat, linkH: CGFloat)
    if hFor(20) >= T + 60 - 1e-9 {        chosen = (.full, 4, 28, 20) }
    else if hFor(20) >= T + 58 - 1e-9 {   chosen = (.a,    2, 28, 20) }
    else if hFor(20) >= T + 54 - 1e-9 {   chosen = (.b,    2, 24, 20) }
    else if hFor(16) >= T + 54 - 1e-9 {   chosen = (.c,    2, 24, 16) }
    else {                                chosen = (.cantFit, 2, 24, 16) }   // §1.7: stop and report; don't shrink text or the tiles
    let linkH = chosen.linkH, H = hFor(linkH)
    // §1.3, per half: the tile at the half's top; row 1 at `tileTop + T + gapUnderTile`; row 2 (count chips) `row2Rel` below row 1's top — always 28 (row 1 is 24 tall + a 4 pt gap), matching the editor's `row2Top`.
    let row2Rel: CGFloat = 28
    func section(tileTop: CGFloat) -> EuclideousRestartSectionFramesV2 {
        let r1 = tileTop + T + chosen.gapUnderTile
        let freePill = CGRect(x: 0, y: r1, width: 40, height: 24)                                   // §1.3: FREE pill x 0, 40 × 24
        let chips = [CGFloat(48), 92, 136].map { CGRect(x: $0, y: r1, width: 40, height: 24) }      // §1.3: unit chips x 48, 92, 136 (40 × 24, sp4)
        let sources = (0..<4).map { i in CGRect(x: TW - 78 + CGFloat(i) * 20, y: r1, width: 18, height: 24) }   // §1.3: hit areas 18 × 24 at TW − 78/−58/−38/−18 (sp2); the 12 × 12 square draws inside
        let countChips = (0..<4).map { i in CGRect(x: CGFloat(i) * 48, y: r1 + row2Rel, width: 44, height: chosen.row2H) }   // §1.3: count chips from x 0 (44 × row2H, sp4) — four end at x 188
        return EuclideousRestartSectionFramesV2(top: r1, labelColumn: .zero, freePill: freePill, chips: chips, sources: sources, countChips: countChips, axisLabel: nil, cells: [])   // §1.4 no label column · §3.3 no timeline
    }
    let btnH: CGFloat = linkH == 16 ? 16 : 20
    let linkTop = H
    let linkButton = CGRect(x: 0, y: linkTop + (linkH - btnH) / 2, width: 34, height: btnH)          // §1.5: 34 × 20 (or 34 × 16 in case c), x 0
    let linkButtonHit = CGRect(x: 0, y: linkTop, width: 40, height: linkH)                           // §1.5: hit area x 0–40 by linkH
    let linkLine = CGRect(x: 42, y: linkTop + linkH / 2 - 0.75, width: max(0, TW - 56 - 42), height: 1.5)   // draft 3 §3.4: x 42 → TW − 56
    let countBox = CGRect(x: TW - 48, y: linkTop, width: 48, height: linkH)                                 // draft 3 §3.3: 48 wide, trailing edge at TW
    return EuclideousResetsCardLayout(size: size, tileH: T, h: H, linkH: linkH,
                                      rhythmTile: CGRect(x: 0, y: 0, width: TW, height: T),
                                      melodyTile: CGRect(x: 0, y: H + linkH, width: TW, height: T),
                                      rhythm: section(tileTop: 0), melody: section(tileTop: H + linkH),
                                      linkButton: linkButton, linkButtonHit: linkButtonHit, linkLine: linkLine, countBox: countBox,
                                      appliedCase: chosen.c, row1Fits: TW >= 262 - 1e-9)
}

// MARK: - RESETS V3 AMEND 1 §3 — the value strip (replaces the chip taps / chevrons / drag / − box)

/// AMEND 1 §3.2 — which count chip has its value strip open (one per tab): a lane chip or the ALL chip.
enum EuclideousResetsStripTarget: Equatable {
    case lane(lane: Int, rhythm: Bool, slot: Int)
    case all(slot: Int)
}
/// Which card section a value strip is open under (for the card layout — the slot doesn't affect geometry).
enum EuclideousResetsStripSide: Equatable { case rhythm, melody }

struct EuclideousRestartValueStripLayout: Equatable {
    var buttons: [CGRect]    // the value buttons, left → right (0-based in the strip's own frame)
    var backspace: CGRect    // the ⌫, 28 × 28, sp4 after the last value
    var buttonW: CGFloat
    var under26: Bool         // §3.3: the share fell below the 26 pt floor (drawn at 26, reported)
}
/// AMEND 1 §3.3 — the value strip's frames within a `width` × 28 row: `count` equal value buttons (sp4), then sp4 and a 28 × 28 ⌫. Button width = the strip's width less the ⌫ (28) and its gap (4), shared equally, clamped [26, 40]; `under26` flags a width the row can't honour (drawn at 26 and reported, §3.3). Left-aligned — a wide strip leaves trailing space, a narrow one truncates (§4.6).
func euclideousRestartValueStripLayout(width: CGFloat, count: Int) -> EuclideousRestartValueStripLayout {
    let n = max(1, count)
    let gap: CGFloat = 4, bsW: CGFloat = 28, h: CGFloat = 28
    let avail = width - bsW - gap - CGFloat(n - 1) * gap         // the value buttons' total share, less the ⌫ and all gaps
    let raw = avail / CGFloat(n)
    let under26 = raw < 26
    let w = min(40, max(26, raw))
    var x: CGFloat = 0
    var buttons: [CGRect] = []
    for _ in 0..<n { buttons.append(CGRect(x: x, y: 0, width: w, height: h)); x += w + gap }
    return EuclideousRestartValueStripLayout(buttons: buttons, backspace: CGRect(x: x, y: 0, width: bsW, height: h), buttonW: w, under26: under26)
}

// MARK: - RESETS V3 §3 — the reworked card: one tile + linked/split control rows (no FREE pills; a link button). Pure geometry; `EuclideousResetsControlsView` draws the sections, `resetsTileV3` the tile.

struct EuclideousResetsPart: Equatable {
    var kind: EuclideousResetsButton   // §3.1 label: LANE / RHYTHM / MELODY
    var rhythm: Bool                   // which chain it edits (LANE & RHYTHM → the rhythm chain; MELODY → the melody chain)
    var section: EuclideousRestartSectionFramesV2
}
struct EuclideousResetsCardLayoutV3: Equatable {
    var size: CGSize
    var tile: CGRect                 // §2.2: one tile, TW × 46, at the top
    var buttons: [CGRect]            // AMEND 2 §1.1: RESET LANE · RHYTHM · MELODY — 3 equal, sp6, x0..TW, 40 tall, sp8 under the tile
    var buttonTruncates: Bool        // §1.1: the longest label wouldn't fit a button (report; never shrink)
    var parts: [EuclideousResetsPart]  // §3.1: one labelled section per LIT button, in order LANE · RHYTHM · MELODY
    var stripRow: CGRect = .zero     // AMEND 1 §3.5: the open value strip's row (under its part's counts); .zero when none open
    var row1Fits: Bool               // §3.1: a part's row 1 needs TW ≥ 64 + units + squares
    var contentBottom: CGFloat
}
/// AMEND 2 §1/§3 — the card's tile + the three reset buttons + one labelled control section per LIT button (LANE · RHYTHM · MELODY in order). A part's unit chips + sources sit on row 1 (x 64; the label at x 10), the count chips + add on row 2; `openStrip` opens a value-strip row under its part's counts. None lit ⇒ no sections (§3.2). The link button and the linked/split views are gone (§3.3).
/// `gap` (between the rows), `taller` (each row and the buttons) and `stripInPlace` (the open value strip takes its part's own unit row, so no row moves) are the Mini's (`euclideousPhoneResets`); Fourfold's card leaves both alone.
func euclideousResetsCardLayoutV3(size: CGSize, rhythmActive: Bool, melodyActive: Bool, withRhythm: Bool, openStrip: EuclideousResetsStripSide? = nil, gap: CGFloat = 8, stripInPlace: Bool = false, taller: CGFloat = 0) -> EuclideousResetsCardLayoutV3 {
    let TW = max(1, size.width)
    let tileH = EuclideousResetsTileMetrics.height
    let rowH: CGFloat = 28 + taller, rowGap = gap, stripH = rowH
    let unitW: CGFloat = 40, unitGap: CGFloat = 4, srcW: CGFloat = 20, srcGap: CGFloat = 4, countW: CGFloat = 36, countGap: CGFloat = 4, labelW: CGFloat = 54, unitsToSrc: CGFloat = 10
    let labelX: CGFloat = 10, splitX: CGFloat = 64   // §3.1: label at x 10 (the tile's label x), controls from x 64
    let buttonsH: CGFloat = 40 + taller, buttonGap: CGFloat = 6, estLabelW: CGFloat = 86   // §1.1: "RESET MELODY" at 10 pt heavy (an estimate — the exact text width is device-owed)
    // §1.1: the three buttons, sp8 under the tile
    let buttonsTop = tileH + gap
    let eqW = (TW - 2 * buttonGap) / 3
    let buttons = (0..<3).map { CGRect(x: CGFloat($0) * (eqW + buttonGap), y: buttonsTop, width: max(0, eqW), height: buttonsH) }
    let buttonTruncates = eqW < estLabelW
    // §1.3: which buttons are lit (LANE excludes RHYTHM; RHYTHM and MELODY can coexist)
    let laneLit = withRhythm && rhythmActive, rhythmLit = !withRhythm && rhythmActive, melodyLit = melodyActive
    func sectionFrames(top: CGFloat) -> EuclideousRestartSectionFramesV2 {
        let chips = (0..<3).map { CGRect(x: splitX + CGFloat($0) * (unitW + unitGap), y: top, width: unitW, height: rowH) }
        let srcStart = (chips.last?.maxX ?? splitX) + unitsToSrc
        let sources = (0..<4).map { CGRect(x: srcStart + CGFloat($0) * (srcW + srcGap), y: top, width: srcW, height: rowH) }
        let countChips = (0..<EuclideousRestartChain.maxLinks).map { CGRect(x: splitX + CGFloat($0) * (countW + countGap), y: top + rowH + rowGap, width: countW, height: rowH) }   // AMEND 1 §1.1: six slots
        return EuclideousRestartSectionFramesV2(top: top, labelColumn: CGRect(x: labelX, y: top, width: labelW, height: rowH), freePill: .zero, chips: chips, sources: sources, countChips: countChips, axisLabel: nil, cells: [])
    }
    var lit: [(EuclideousResetsButton, Bool)] = []
    if laneLit { lit = [(.lane, true)] } else { if rhythmLit { lit.append((.rhythm, true)) }; if melodyLit { lit.append((.melody, false)) } }
    var parts: [EuclideousResetsPart] = []
    var stripRow = CGRect.zero
    var y = buttonsTop + buttonsH + gap   // §3.1: the first part sits sp8 below the buttons
    for (kind, rhythm) in lit {
        let section = sectionFrames(top: y)
        var partBottom = section.countChips.first?.maxY ?? (y + rowH + rowGap + rowH)
        if (rhythm && openStrip == .rhythm) || (!rhythm && openStrip == .melody) {   // §3.1: the strip opens under THIS part's counts
            stripRow = CGRect(x: splitX, y: stripInPlace ? y : partBottom + rowGap, width: max(0, TW - splitX), height: stripH)
            if !stripInPlace { partBottom = stripRow.maxY }
        }
        parts.append(EuclideousResetsPart(kind: kind, rhythm: rhythm, section: section))
        y = partBottom + rowGap   // §3.1: sp8 between one part's rows and the next's
    }
    let contentBottom = parts.isEmpty ? (buttonsTop + buttonsH) : (y - rowGap)   // §3.4: contents at the top; spare space falls at the bottom
    let row1Fits = TW >= splitX + 3 * unitW + 2 * unitGap + unitsToSrc + 4 * srcW + 3 * srcGap + 8 + 28
    return EuclideousResetsCardLayoutV3(size: size, tile: CGRect(x: 0, y: 0, width: TW, height: tileH), buttons: buttons, buttonTruncates: buttonTruncates, parts: parts, stripRow: stripRow, row1Fits: row1Fits, contentBottom: contentBottom)
}

// MARK: - what a tap does (§7.4) — one undo step each

enum EuclideousRestartEdit: Equatable {
    case unit(rhythm: Bool, index: Int)       // RESETS V2 §3.1 order — RHYTHM chips: PASS, BAR, RIFF · MELODY chips: PASS, BAR, HIT
    case source(rhythm: Bool, lane: Int)
    case toggleOn(rhythm: Bool)               // the FREE pill: on ↔ off (appends a 1 when turning an empty chain on)
    case withRhythm
    case tapLink(rhythm: Bool, slot: Int)     // §3: steps the value, WRAPPING 8 → 1 (never removes)
    case setLink(rhythm: Bool, slot: Int, value: Int)  // §3: a vertical drag sets a value directly (snapped to the unit's ladder)
    case addLink(rhythm: Bool)
    case removeLink(rhythm: Bool, slot: Int)  // §3: a long press (or VoiceOver's "Remove link") — ONE edit; never the only link
    case deleteLink(rhythm: Bool, slot: Int)  // AMEND 1 §3.4: the value strip's ⌫ — removes ANY slot (later links shift up); the only link ⇒ chain inactive, links reset to [1]
    case resetButton(EuclideousResetsButton)  // AMEND 2 §2: a RESET LANE / RHYTHM / MELODY button tap — the state machine in `euclideousApplyResetsButton`
}
/// AMEND 2 §1: the three per-lane reset buttons. LANE = withRhythm on + an active rhythm chain; RHYTHM = withRhythm off + an active rhythm chain; MELODY = an active melody chain.
enum EuclideousResetsButton: Equatable { case lane, rhythm, melody }
/// AMEND 2 §1.3 — which buttons are lit, from a lane's resolved restart settings. None lit = free. LANE excludes the other two; RHYTHM and MELODY can both be lit.
func euclideousResetsButtonsLit(_ s: EuclideousRestartSettings) -> (lane: Bool, rhythm: Bool, melody: Bool) {
    (s.withRhythm && s.rhythmActive, !s.withRhythm && s.rhythmActive, s.melodyActive)
}
/// §3: the value a vertical drag of a count chip lands on — `startValue` stepped through the unit's ladder, 6 pt to begin and 12 pt a step (up increases), clamped to the ladder's ends. A pure function so the drag's arithmetic is tested, not the gesture.
func euclideousRestartCountChipDragValue(startValue: Int, translationY: CGFloat, hit: Bool) -> Int {
    let ladder = euclideousRestartLinkLadder(hit: hit)
    let start = ladder.firstIndex(of: UInt8(clamping: max(0, startValue))) ?? 0
    let d = -translationY                                     // up (negative translation) increases
    let steps = abs(d) < 6 ? 0 : Int((abs(d) - 6) / 12) + 1
    let idx = max(0, min(ladder.count - 1, start + (d < 0 ? -steps : steps)))
    return Int(ladder[idx])
}
/// Is lane `lane`'s source square unavailable (§7.4: the lane itself on RHYTHM PASS)?
func euclideousRestartSourceUnavailable(rhythm: Bool, line l: EuclidLine, ownLane: Int, square: Int) -> Bool {
    rhythm && l.restartRhythmUnitResolved == .pass && square == max(0, min(3, ownLane))
}
/// Applies one tap to a lane. `pin` is what an unpinned lane's chains resolve to (the migration) — stored first, in the same step (§3.5). Returns whether anything changed; a tap that changes nothing leaves the line exactly as it was, pin included,
/// so the funnel records no step and writes nothing (adversarial review 2026-11-04: the pin alone used to count as an edit).
@discardableResult
func euclideousApplyRestartEdit(_ e: EuclideousRestartEdit, to l: inout EuclidLine, lane: Int, pin: (rhythm: EuclideousRestartChain, melody: EuclideousRestartChain)?) -> Bool {
    var pinned = l
    if !pinned.usesRestartChains, let p = pin { euclideousPinRestartChains(&pinned, p.rhythm, p.melody) }
    var work = pinned
    euclideousApplyRestartEditCore(e, to: &work, lane: lane)
    guard work != pinned else { return false }
    l = work
    return true
}
/// `.removeLink` must not reactivate a chain, so a switch that was never touched (nil — it reads on exactly when the chain holds a link) is made explicit before the links change under it.
private func fixSwitch(_ l: inout EuclidLine, rhythm: Bool) {
    if rhythm { if l.restartRhythmOn == nil { l.restartRhythmOn = l.restartRhythmOnResolved } }
    else if l.restartMelodyOn == nil { l.restartMelodyOn = l.restartMelodyOnResolved }
}
/// §3: any FREE-row edit turns the chain LIVE in the same step — the switch on, a 1 appended if it had no links. (Replaces RESTART UNITS §7.5's "a link edit never turns a switch on" for every edit but `.removeLink`.)
/// RESETS IN DRUM MODE §B (2026-12-11): how many unit chips a chain offers — 3 (RHYTHM PASS · BAR · RIFF, MELODY PASS · BAR · HIT), but a DRUM lane's
/// RHYTHM drops RIFF (it counts the melodic riff a drum lane hides; a stored RIFF already loads as BAR there).
func euclideousRestartUnitChipCount(rhythm: Bool, drum: Bool) -> Int { (rhythm && drum) ? 2 : 3 }
private func turnChainLive(_ l: inout EuclidLine, rhythm: Bool) {
    // Idempotent at the RESOLVED level: only flip the switch when the chain isn't already live, so calling this on an
    // already-active chain (e.g. re-tapping the current unit) leaves the stored fields untouched and registers no edit.
    if rhythm {
        if !l.restartRhythmOnResolved { l.restartRhythmOn = true }
        if l.restartRhythmChainResolved.isFree { l.restartRhythmBars = [1] }
    } else {
        if !l.restartMelodyOnResolved { l.restartMelodyOn = true }
        if l.restartMelodyChainResolved.isFree { l.restartMelodyPasses = [1] }
    }
}
private func euclideousApplyRestartEditCore(_ e: EuclideousRestartEdit, to l: inout EuclidLine, lane: Int) {
    let own = max(0, min(3, lane))
    switch e {
    case .unit(let rhythm, let index):
        // §3: tapping a unit chip must ALWAYS wake a FREE row (via `turnChainLive` below) — even when the chosen unit
        // already equals the resolved default (melody PASS, rhythm BAR). The old `guard … != units[index]` returned early
        // in exactly that case, so the first tap on the default unit of a free chain did nothing.
        guard index >= 0, index < euclideousRestartUnitChipCount(rhythm: rhythm, drum: l.laneModeResolved == .drum) else { return }   // §B: no RIFF on a DRUM lane
        if rhythm {
            let units: [EuclideousRhythmRestartUnit] = [.pass, .bar, .riff]   // §2.2 order: short → long (PASS · BAR · RIFF)
            if l.restartRhythmUnitResolved != units[index] {
                l.restartRhythmUnit = units[index]
                if units[index] == .pass, (l.restartRhythmSource.map { max(0, min(3, $0)) } ?? own) == own { l.restartRhythmSource = (own + 1) % 4 }   // PASS never counts the lane itself: the source moves to the next lane in the same step
            }
        } else {
            let units: [EuclideousMelodyRestartUnit] = [.pass, .bar, .hit]   // RESETS V2 §3.1: MELODY chip order PASS · BAR · HIT
            if l.restartMelodyUnitResolved != units[index] {
                if l.restartMelodyUnitResolved == .hit {   // leaving HIT: 5 → 6 and 7 → 8 (those values are not valid for the other units)
                    l.restartMelodyPasses = l.restartMelodyPasses.map { $0.map { $0 == 5 ? 6 : ($0 == 7 ? 8 : $0) } }
                }
                l.restartMelodyUnit = units[index]
            }
        }
        turnChainLive(&l, rhythm: rhythm)   // §3: choosing a unit on a FREE row wakes it (a 1 is appended if it had no links)
    case .source(let rhythm, let square):
        guard square >= 0, square < 4, !euclideousRestartSourceUnavailable(rhythm: rhythm, line: l, ownLane: lane, square: square) else { return }
        if rhythm { guard l.restartRhythmUnitResolved.readsSource, l.restartRhythmSourceResolved(ownLane: lane) != square else { return }; l.restartRhythmSource = square == own ? nil : square }
        else { guard l.restartMelodyUnitResolved.readsSource, l.restartMelodySourceResolved(ownLane: lane) != square else { return }; l.restartMelodySource = square == own ? nil : square }
        turnChainLive(&l, rhythm: rhythm)   // §3
    case .toggleOn(let rhythm):
        if rhythm {
            let turningOn = !l.restartRhythmOnResolved
            l.restartRhythmOn = turningOn
            if turningOn, l.restartRhythmChainResolved.isFree { l.restartRhythmBars = [1] }   // turning on an empty chain also appends a 1
        } else {
            let turningOn = !l.restartMelodyOnResolved
            l.restartMelodyOn = turningOn
            if turningOn, l.restartMelodyChainResolved.isFree { l.restartMelodyPasses = [1] }
        }
    case .withRhythm:
        let turningOn = !l.restartMelodyWithRhythmResolved
        l.restartMelodyWithRhythm = turningOn
        if turningOn { l.restartMelodyOn = false }   // AMEND 1 §2.2: withRhythm on ⇒ the melody chain is inactive (its stored links are kept)
    case .tapLink(let rhythm, let slot):
        let hit = !rhythm && l.restartMelodyUnitResolved == .hit
        var links = (rhythm ? l.restartRhythmChainResolved : l.restartMelodyChainResolved).links
        guard slot >= 0, slot < links.count else { return }
        let ladder = euclideousRestartLinkLadder(hit: hit)
        if let i = ladder.firstIndex(of: links[slot]) { links[slot] = ladder[(i + 1) % ladder.count] }   // §3: wrap 8 → 1, never remove
        if rhythm { l.restartRhythmBars = links } else { l.restartMelodyPasses = links }
        turnChainLive(&l, rhythm: rhythm)   // §3: a tap on a FREE row's kept link wakes it
    case .setLink(let rhythm, let slot, let value):
        let hit = !rhythm && l.restartMelodyUnitResolved == .hit
        var links = (rhythm ? l.restartRhythmChainResolved : l.restartMelodyChainResolved).links
        guard slot >= 0, slot < links.count else { return }
        let ladder = euclideousRestartLinkLadder(hit: hit)
        let snapped = ladder.contains(UInt8(clamping: max(0, value))) ? UInt8(clamping: value) : (ladder.min(by: { abs(Int($0) - value) < abs(Int($1) - value) }) ?? links[slot])
        guard snapped != links[slot] else { return }
        links[slot] = snapped
        if rhythm { l.restartRhythmBars = links } else { l.restartMelodyPasses = links }
        turnChainLive(&l, rhythm: rhythm)
    case .addLink(let rhythm):
        var links = (rhythm ? l.restartRhythmChainResolved : l.restartMelodyChainResolved).links
        guard links.count < EuclideousRestartChain.maxLinks else { return }   // AMEND 1 §1.1: up to six links
        links.append(1)
        if rhythm { l.restartRhythmBars = links } else { l.restartMelodyPasses = links }
        turnChainLive(&l, rhythm: rhythm)   // §3: + on a FREE row wakes it
    case .removeLink(let rhythm, let slot):
        var links = (rhythm ? l.restartRhythmChainResolved : l.restartMelodyChainResolved).links
        guard slot >= 0, slot < links.count, links.count > 1 else { return }   // §3: never remove the only link
        fixSwitch(&l, rhythm: rhythm)   // a removal must not reactivate a switched-off chain
        links.remove(at: slot)          // at least one link always remains (the count > 1 guard)
        if rhythm { l.restartRhythmBars = links } else { l.restartMelodyPasses = links }
    case .deleteLink(let rhythm, let slot):
        // AMEND 1 §3.4: the value strip's ⌫ removes ANY slot (later links shift up); deleting the ONLY link makes the chain inactive and resets its stored links to [1].
        var links = (rhythm ? l.restartRhythmChainResolved : l.restartMelodyChainResolved).links
        guard slot >= 0, slot < links.count else { return }
        if links.count <= 1 {
            if rhythm { l.restartRhythmBars = [1]; l.restartRhythmOn = false } else { l.restartMelodyPasses = [1]; l.restartMelodyOn = false }
        } else {
            fixSwitch(&l, rhythm: rhythm)   // a deletion must not reactivate a switched-off chain
            links.remove(at: slot)
            if rhythm { l.restartRhythmBars = links } else { l.restartMelodyPasses = links }
        }
    case .resetButton(let button):
        euclideousApplyResetsButton(button, to: &l, lane: lane)
    }
}

// MARK: - AMEND 2 §2 — the RESET LANE / RHYTHM / MELODY button state machine (pure)

/// §2.5: move a chain's links to the other chain, mapping the unit and remapping any count that the target unit can't hold.
/// Melody → rhythm: PASS → PASS (with RESTART UNITS 2.2's rhythm-PASS "never its own lane" fix), BAR → BAR, HIT → BAR (5 → 6, 7 → 8). Activates the rhythm chain; the melody chain is left to the caller.
private func euclideousMoveMelodyToRhythm(_ l: inout EuclidLine, lane: Int) {
    let own = max(0, min(3, lane))
    let links = l.restartMelodyChainResolved.links
    switch l.restartMelodyUnitResolved {
    case .pass:
        l.restartRhythmUnit = .pass
        let src = l.restartMelodySourceResolved(ownLane: lane)
        l.restartRhythmSource = (src == own) ? (own + 1) % 4 : src   // RESTART UNITS 2.2: rhythm PASS never counts its own lane
        l.restartRhythmBars = links
    case .bar:
        l.restartRhythmUnit = .bar
        l.restartRhythmBars = links
    case .hit:
        l.restartRhythmUnit = .bar                                   // rhythm has no HIT
        l.restartRhythmBars = links.map { $0 == 5 ? 6 : ($0 == 7 ? 8 : $0) }   // RESTART UNITS 2.2: 5 → 6, 7 → 8
    }
    l.restartRhythmOn = true
}
/// §2.5: rhythm → melody: PASS → PASS (keeping the source — melody PASS allows any lane), BAR → BAR, RIFF → BAR (RIFF's values are all valid for BAR, no remap). Activates the melody chain; the rhythm chain is left to the caller.
private func euclideousMoveRhythmToMelody(_ l: inout EuclidLine, lane: Int) {
    let links = l.restartRhythmChainResolved.links
    switch l.restartRhythmUnitResolved {
    case .pass:
        l.restartMelodyUnit = .pass
        l.restartMelodySource = l.restartRhythmSourceResolved(ownLane: lane)   // already a non-own lane
        l.restartMelodyPasses = links
    case .bar:
        l.restartMelodyUnit = .bar
        l.restartMelodyPasses = links
    case .riff:
        l.restartMelodyUnit = .bar                                   // melody has no RIFF (RIFF's {1,2,3,4,6,8} are all valid for BAR)
        l.restartMelodyPasses = links
    }
    l.restartMelodyOn = true
}
/// AMEND 2 §2.1–2.4 — apply a reset-button tap to a lane's restart state. Only recombines the existing fields, so every result was reachable before (no new engine behaviour).
func euclideousApplyResetsButton(_ button: EuclideousResetsButton, to l: inout EuclidLine, lane: Int) {
    let s = euclideousRestartSettings(line: l, lane: lane)
    let laneLit = s.withRhythm && s.rhythmActive, rhythmLit = !s.withRhythm && s.rhythmActive, melodyLit = s.melodyActive
    switch button {
    case .lane:
        if laneLit {                         // §2.4: off — rhythm inactive, links [1], withRhythm stays on
            l.restartRhythmBars = [1]; l.restartRhythmOn = false
        } else if s.rhythmActive {           // §2.1 from RHYTHM (± MELODY): withRhythm on, melody inactive, rhythm kept
            l.restartMelodyWithRhythm = true; l.restartMelodyOn = false
        } else if melodyLit {                // §2.1 from MELODY alone: move melody → rhythm, withRhythm on, melody inactive
            euclideousMoveMelodyToRhythm(&l, lane: lane)
            l.restartMelodyWithRhythm = true; l.restartMelodyOn = false
        } else {                             // §2.1 from none: withRhythm on, rhythm [1] (kept unit/source)
            l.restartRhythmBars = [1]; l.restartRhythmOn = true; l.restartMelodyWithRhythm = true
        }
    case .rhythm:
        if rhythmLit {                       // §2.4: off
            l.restartRhythmBars = [1]; l.restartRhythmOn = false
        } else if laneLit {                  // §2.2 from LANE: withRhythm off, rhythm kept, melody stays inactive
            l.restartMelodyWithRhythm = false
        } else {                             // §2.2 from MELODY or none: withRhythm off, rhythm [1]
            l.restartMelodyWithRhythm = false; l.restartRhythmBars = [1]; l.restartRhythmOn = true
        }
    case .melody:
        if melodyLit {                       // §2.4: off
            l.restartMelodyPasses = [1]; l.restartMelodyOn = false
        } else if laneLit {                  // §2.3 from LANE: move rhythm → melody, withRhythm off, rhythm inactive
            euclideousMoveRhythmToMelody(&l, lane: lane)
            l.restartMelodyWithRhythm = false; l.restartRhythmOn = false
        } else {                             // §2.3 from RHYTHM or none: withRhythm off, melody [1]
            l.restartMelodyWithRhythm = false; l.restartMelodyPasses = [1]; l.restartMelodyOn = true
        }
    }
}
/// AMEND 2 §2.1–2.3 / §2.6 — which count chip's value strip a button tap opens (read from the FROM state): slot 0 of the now-active chain. nil for a lit-button tap or a carry-over/move tap (§2.4, "no strip opens").
func euclideousResetsButtonStripTarget(_ button: EuclideousResetsButton, line l: EuclidLine, lane: Int) -> (rhythm: Bool, slot: Int)? {
    let s = euclideousRestartSettings(line: l, lane: lane)
    let laneLit = s.withRhythm && s.rhythmActive, rhythmLit = !s.withRhythm && s.rhythmActive, melodyLit = s.melodyActive
    switch button {
    case .lane:   return (laneLit || s.rhythmActive || melodyLit) ? nil : (true, 0)    // only "from none"
    case .rhythm: return (rhythmLit || laneLit) ? nil : (true, 0)                       // from MELODY / none
    case .melody: return (melodyLit || laneLit) ? nil : (false, 0)                      // from RHYTHM / none
    }
}

// MARK: - the 16-cell timeline (§7.4 row 3)

struct EuclideousRestartTimelineCell: Equatable {
    var isMark: Bool
    /// true = the source colour at 34 %, false = 16 % (a run between restarts; the window's first cell starts high, the shade switches at each later mark). §2.2 brightened these from 26 % / 12 %.
    var shadeHigh: Bool
}
struct EuclideousRestartTimeline: Equatable {
    var windowStart: Int                 // the first unit of the 16-unit window, counted from 0
    var axisLabel: String                // §2.2: the UNIT only — "BAR" / "PASS" / "RIFF" / "HIT" (the window range is spoken, not drawn)
    var cells: [EuclideousRestartTimelineCell]
    /// The cell holding the current unit (nil when it is outside the window — it never is, the window is chosen to hold it).
    var currentCell: Int?
    var active: Bool
    /// The static VoiceOver text.
    var spoken: String
}
/// The window holding unit `current` (counted from 0), the cells (marks at the chain's running totals, cycling), the axis label and the spoken marks. An inactive chain draws every cell flat and speaks "No restarts".
func euclideousRestartTimeline(chain: EuclideousRestartChain, active: Bool, unitWord: String, current: Int, rhythm: Bool) -> EuclideousRestartTimeline {
    let cur = max(0, current)
    let w = (cur / 16) * 16
    let total = max(1, chain.total)
    var cells: [EuclideousRestartTimelineCell] = []
    var high = true
    var marks: [Int] = []
    for i in 0..<16 {
        let u = w + i
        let r = ((u % total) + total) % total
        let isMark = active && (0..<chain.count).contains { chain.runningTotal($0) == r }
        if isMark, i > 0 { high.toggle() }
        cells.append(EuclideousRestartTimelineCell(isMark: isMark, shadeHigh: high))
        if isMark { marks.append(u + 1) }
    }
    let unit = unitWord.uppercased()
    let label = unit                                                // §2.2: the unit only; the window range lives in `spoken`
    var spoken = "No restarts"
    if active, !marks.isEmpty {
        let plural = unitWord == "pass" ? "passes" : unitWord + "s"
        spoken = "\(rhythm ? "Rhythm" : "Melody") restarts at \(plural) " + marks.prefix(4).map { String($0) }.joined(separator: ", ") + (marks.count > 4 ? ", …" : "")
    }
    return EuclideousRestartTimeline(windowStart: w, axisLabel: label, cells: cells, currentCell: cur - w, active: active, spoken: spoken)
}

/// §7.4: the current unit, from the schedule's lane data at beat `beat`. BAR: the bar holding it; PASS: the source lane's pass index; RIFF: the source lane's riff completions before it (both kinds); HIT: the lane's hits played up to now,
/// minus one, never below 0 (cell k is hit k + 1: a mark on cell k is the hit that restarts with k hits played before it). `set` nil (no schedule yet) reads 0.
func euclideousRestartCurrentUnit(rhythm: Bool, settings s: EuclideousRestartSettings, ownLane: Int, beat: Double, barBeats: Double, set: EuclideousRestartScheduleSet?) -> Int {
    let unit = rhythm ? s.rhythmUnit.rawValue : s.melodyUnit.rawValue
    let source = rhythm ? s.rhythmSource : s.melodySource
    switch unit {
    case "BAR": return max(0, Int(((beat + 1e-9) / max(1e-9, barBeats)).rounded(.down)))
    case "PASS": return Int(max(0, set?.lane(source)?.passIndex(beat: beat) ?? 0))
    case "RIFF": return Int(max(0, set?.lane(source)?.riffCompletions(before: beat + 1e-9) ?? 0))
    default:
        guard let lane = set?.lane(max(0, min(3, ownLane))) else { return 0 }
        let tick = Int64((beat / lane.data.sub).rounded(.down))
        return Int(max(0, lane.hitsBefore(tick: tick + 1) - 1))
    }
}

// MARK: - VoiceOver (§9.2)

enum EuclideousRestartEditorAX {
    static func dialog(lane: Int) -> String { "Restarts for lane \(lane + 1)" }
    /// RESETS TAB §4.1: the card's a11y group — "Lane 1 restarts" (holds the RHYTHM half, the link row and the MELODY half in order).
    static func resetsCard(lane: Int) -> String { "Lane \(lane + 1) restarts" }
    static let rhythmGroup = "Rhythm restarts", melodyGroup = "Melody restarts"
    static let close = "Close restarts"
    static func unitChip(rhythm: Bool, index: Int) -> String {
        let words = rhythm ? ["passes", "bars", "riffs"] : ["passes", "bars", "hits"]   // RESETS V2 §3.1: MELODY PASS·BAR·HIT
        return "Count \(words[max(0, min(2, index))])"
    }
    static func source(square: Int, unavailable: Bool) -> String { "Lane \(square + 1)" + (unavailable ? ", unavailable" : "") }
    /// §5: the FREE pill — "Rhythm free, on" when the chain is inactive (the pill lit). A toggle: tapping turns the chain on / off.
    static func freePill(rhythm: Bool, free: Bool) -> String { "\(rhythm ? "Rhythm" : "Melody") free, \(free ? "on" : "off")" }
    /// §5: the link-row button — "Melody restarts with the rhythm, on".
    static func withRhythm(on: Bool) -> String { "Melody restarts with the rhythm, \(on ? "on" : "off")" }
    static func link(rhythm: Bool, slot: Int, value: Int, unitWord: String) -> String {
        let plural = value == 1 ? unitWord : (unitWord == "pass" ? "passes" : unitWord + "s")
        return "\(rhythm ? "Rhythm" : "Melody") link \(slot + 1), \(value) \(plural)"
    }
    static let linkHint = "Swipe up or down to change the length"   // §5: the count chip is adjustable
    static let removeLink = "Remove link"
    /// AMEND 1 §6.1: the value-strip count chip reads "Every 2 bars" (the unit's words, RESTART UNITS 9.1) — no "link N", no hint, not adjustable.
    static func every(value: Int, unitWord: String) -> String {
        let plural = value == 1 ? unitWord : (unitWord == "pass" ? "passes" : unitWord + "s")
        return "Every \(value) \(plural)"
    }
    static func addLink(rhythm: Bool) -> String { "Add a \(rhythm ? "rhythm" : "melody") link" }
    static let tileHint = "Double-tap to edit"
}
