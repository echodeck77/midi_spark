//  LaneStripBandPainter.swift — LANE STRIP BANDS ferry (2026-11-12): the Fourfold lane card's re-banded strip —
//  a riff HEADER (riff chips), the CELLS (steps/hits + per-rank sounding outlines), and a stack FOOTER (stack
//  chips), with a faint CC trace across the cells. Painted in ONE Canvas inside `EuclidCometBar`'s existing
//  `TimelineView` (the `strip != nil` path); the BUILD-page comet (`strip == nil`) never calls this.
//
//  SwiftUI-only (the GridUI seam rule: no UIKit, no AU frameworks). Every frame, colour, outline rect and cell
//  look comes from the pure functions in `LaneStripBands.swift` / `Derivations.swift`, so the drawing and the
//  tests can't disagree. Nothing here glows (§6.4); the PLAY lamps keep their own flash. Display only.

import SwiftUI

private extension Color {
    init(_ c: EuclideousRGB) { self = Color.fourfoldThemed(red: Double(c.r) / 255, green: Double(c.g) / 255, blue: Double(c.b) / 255) }
}

/// §5: the page-computed CC source for a lane's strip — the one-bar curve from the CC tab's own `emitterCCTrace`
/// (points + dots over the bar), to be mapped onto the strip's steps by `laneCCStripTrace`. nil ⇒ the lane feeds no
/// CC emitter (§5.1), or STRIP CC (§5.7) is off.
struct EuclideousStripCCInput: Equatable { var points: [CGPoint]; var dots: [CGPoint]; var barBeats: Double }

/// Everything one frame of the banded strip needs (strip-local coordinates). Built once per frame in `EuclidCometBar`.
struct EuclideousStripBandInput {
    var frames: LaneStripBandFrames
    var hits: [EuclideousStripHit]
    var steps: Int
    var laneIndex: Int
    var tint: Color
    /// The strip's full width — the header/footer track plates span it.
    var stripWidth: CGFloat
    /// The step the rhythm sweep is on now (the §4.2 playhead cell); nil while stopped.
    var playheadStep: Int?
    /// §3.3 / §3.4 / §4.4: what sounds now, per step (from the note feed, mapped to steps by onset).
    var sounding = LaneStripSounding(riffRing: [], stackChip: [], stackChipRanks: [], stackRing: [], stackOutline: [])
    /// §5: the faint CC trace (line + hit dots + the playhead dot) in strip coordinates; nil ⇒ no trace.
    var cc: LaneCCStripTrace? = nil
    /// §3.6: the riff / notes part is on (an off part draws its chips as grey outlines).
    var riffShown: Bool = true
    var notesShown: Bool = true
    /// PLAY BUTTONS RAIL+NOTE §6.1: both parts off → the HIT cells (fill + bottom bar) draw at this (0.42); rest cells, the
    /// playhead and the tiles are unchanged. 1 (one part on, or the whole strip already dimmed by solo/mute) ⇒ no cell dim.
    var cellDim: Double = 1
    /// ALT §5.9: the buf-index steps whose hit plays in the alt state — a white inner outline on the body cell (empty for every non-ALT lane / stopped ⇒ identical).
    var altHitSteps: Set<Int> = []
    /// GATE ABS | REL AND OFF §4.1: a withheld note's mark draws at this (0.42); 1 when the lane, the strip or its cells are already dimmed — 42 % never stacks.
    var offDim: Double = EuclideousLaneDimStyle.opacity
    func offs(_ i: Int) -> EuclideousStripOff { i >= 0 && i < hits.count ? hits[i].off : EuclideousStripOff() }
    /// STEP DISPLAY part 2 (FILL step flash, 2026-11-25; gated to the playhead 2026-11-26): what a hit-changing fill does to the
    /// box the playhead is sounding NOW — `.sounds` draws it as a hit (incl. a standard rest the fill plays), `.silencedMiss` draws a
    /// dropped standard hit as a rest (at the playhead = the normal sounding-miss look). Applied ONLY on `playheadStep`, so the
    /// effect shows while sounding, not in advance or after. `.none` (non-fill / recolour-only / stopped) ⇒ standard pattern, byte-identical.
    var fillPlayheadFlash: EuclideousFillPlayheadFlash = .none
    /// LANE STRIP CLARITY §5.1: the lane whose hit COLOUR the cells take (the CARD's lane — under an ANSWER trade the strip
    /// shows the partner's plan in the card's own colour, so this is the card index, not the plan's).
    var hitColourLane: Int = 0
    /// RIFF SOURCE ferry (§9): a READER lane's riff chips + rank marks take the SOURCE lane's colour (§3.11 on the card
    /// strip), in place of the borrowed cell's riff-map colour — so the chip says the line comes from the source. nil ⇒ own.
    var riffSourceColor: EuclideousRGB? = nil
    /// DRUM LANE STRIP (ferry 2026-12-01, §3): a DRUM lane's strip — role glyphs on top (no riff chips/ring/arrow), the swap
    /// hit looks (hollow / layer-white-border / white flash), the second-drum chips on the bottom (no stack footer, no rank marks).
    var drum: Bool = false
    var drumRole: EuclideousDrumRole? = nil
    var drumRiffRungs: [Int]? = nil   // DRUM RIFF ferry (2026-12-05 §4.1): per step the MAIN rung (1…8) when the riff is IN; the top row draws a chip instead of the role glyph (the chip's TEXT is the MAIN drum PITCH, `drumChip` — the rung only gates WHICH cells get one, since it merely scales velocity). nil ⇒ OUT. DRUM VELOCITY TAB §4.1 (2026-12-08): now each hit's §2.4 VELOCITY (1…127) on every DRUM lane (always set).
    var playDrumOn: Bool = true    // §3.4: off ⇒ the role glyphs + the normal hits at 42 %
    var playSwapOn: Bool = true    // §3.4: off ⇒ the second-drum chips + the second-drum hits at 42 %
    /// STRIP OUTPUT (Paul 2026-12-09): what the DRUM and KIT parts actually SENT per step this pass (`laneStripDrumOutput`); nil ⇒ nothing yet (stopped / no feed).
    var drumOut: LaneStripDrumOutput? = nil
    /// DRUM RATCH ON THE LANES §4.9: the RATCH tab's ticks (per step, 0 = none). Set ⇒ they take the two bands, and the sent-pitch chips give way on that tab.
    var ratchDrumTicks: [UInt8]? = nil
    var ratchKitTicks: [UInt8]? = nil
    /// FOURFOLD CONTROLLER (2026-12-26): `EuclideousStripPlan.drumNumbersNeedRoom`.
    var drumNumbersNeedRoom = false
    /// LANE STRIP TIDY: the ground the strip sits on (a card; Compact's, the phone's and the Controller's strips their own fill) — a resting chip is mixed towards it.
    var ground = LaneStripTidy.cardGround
}

/// §5.4: the faint CC trace — a 1 pt line, a 3 pt dot at each hit's value, a 4 pt dot at the playhead. Over the cells,
/// under the outlines; never a touch, never any height of its own.
private func laneStripDrawCC(_ ctx: inout GraphicsContext, _ cc: LaneCCStripTrace, playhead: CGPoint?) {
    typealias M = LaneStripBandMetrics
    let ink = Color(M.ccInk)
    if cc.line.count > 1 {
        var path = Path(); path.addLines(cc.line)
        ctx.stroke(path, with: .color(ink.opacity(M.ccLineAlpha)), style: StrokeStyle(lineWidth: 1, lineJoin: .round))
    }
    for dot in cc.dots {
        ctx.fill(Path(ellipseIn: CGRect(x: dot.x - LaneStripTidy.ccDot / 2, y: dot.y - LaneStripTidy.ccDot / 2, width: LaneStripTidy.ccDot, height: LaneStripTidy.ccDot)), with: .color(ink.opacity(M.ccHitDotAlpha)))   // TIDY 6.7: 2 across (was 3), so it can't be taken for a stack mark
    }
    if let ph = playhead {
        ctx.fill(Path(ellipseIn: CGRect(x: ph.x - LaneStripTidy.ccDot / 2, y: ph.y - LaneStripTidy.ccDot / 2, width: LaneStripTidy.ccDot, height: LaneStripTidy.ccDot)), with: .color(ink.opacity(M.ccPlayheadDotAlpha)))   // TIDY 6.7: 2 across (was 4)
    }
}

/// Amendment 1 B4's slots / LANE STRIP CLARITY §4: a rank's mark in a hit cell. RESTING — the part's colour at 50 %
/// (a filled bar, or B4.4's stroked outline where the slot is ≥ 4). SOUNDING — #F2F4F7 at 100 % in place of the resting
/// colour; where the slot is ≥ 4 the sounding rank FILLS its outline white (§4.5).
private func laneStripDrawRankMark(_ ctx: inout GraphicsContext, cell: CGRect, hC: CGFloat, rank: Int, part: LaneStripPart, restColour: Color, sounding: Bool) {
    let m = rankSlotRect(cell: cell, hC: hC, rank: rank, part: part)
    guard m.rect.width > 0.5, m.rect.height > 0.3 else { return }
    typealias M = LaneStripBandMetrics
    let colour = sounding ? Color(M.soundStroke) : restColour.opacity(LaneRankBarTuning.restOpacity)
    if m.filled || sounding { ctx.fill(RoundedRectangle(cornerRadius: m.filled ? M.barRadius : M.outlineRadius).path(in: m.rect), with: .color(colour)) }   // §B4.2 bar / §4.5 the filled outline
    else { ctx.stroke(RoundedRectangle(cornerRadius: M.outlineRadius).path(in: m.rect), with: .color(colour), lineWidth: M.outlineStroke) }
}

private func laneStripChipFont(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .monospaced) }

/// LANE STRIP TIDY §10 test 7 (the frame's cost): what ONE draw of one strip has already worked out. Since 4.4 every stack chip carries its number, so a frame draws the same digit in the same ink many times, and resolving
/// a text is the dear part of drawing it: each (digit, size, ink, strength) is resolved once. A chip colour's two looks are kept the same way. One of these lives for one draw; nothing is carried from frame to frame, so
/// a change of appearance or of text size needs no care here.
final class LaneStripFrameMemo {
    private struct TextKey: Hashable { var label: String; var size: CGFloat; var ink: LaneStripTidy.Pair; var opacity: Double }
    private struct ChipKey: Hashable { var colour: UInt32; var sounding: Bool }
    private var texts: [TextKey: GraphicsContext.ResolvedText] = [:]
    private var chips: [ChipKey: (fill: Color, digits: LaneStripTidy.Pair)] = [:]
    func text(_ label: String, size: CGFloat, ink: LaneStripTidy.Pair, opacity: Double, in ctx: GraphicsContext) -> GraphicsContext.ResolvedText {
        let key = TextKey(label: label, size: size, ink: ink, opacity: opacity)
        if let known = texts[key] { return known }
        let made = ctx.resolve(Text(label).font(laneStripChipFont(size)).foregroundColor(Color(tidy: ink).opacity(opacity)))
        texts[key] = made
        return made
    }
    /// A filled chip's colour as drawn and the ink of its digits (one ground for the whole strip).
    func chip(_ colour: EuclideousRGB, sounding: Bool, ground: EuclideousRGB) -> (fill: Color, digits: LaneStripTidy.Pair) {
        let key = ChipKey(colour: LaneStripTidy.hex(colour), sounding: sounding)
        if let known = chips[key] { return known }
        let look = LaneStripTidy.chipPairs(colour, sounding: sounding, ground: ground)
        let made = (fill: Color(tidy: look.fill), digits: look.digits)
        chips[key] = made
        return made
    }
}

/// LANE STRIP TIDY 5.1 / 5.2 / 8.4: a hit's two colours, top and bottom. At rest the lane's two tidy shades; playing, the built fill — the CARD's own lane colour over the hit lane's mid, as it was — and in light the ferry's
/// playing pair.
private func laneStripHitColours(_ d: EuclideousStripBandInput, playing: Bool) -> (top: Color, bottom: Color) {
    let p = LaneStripTidy.hitPairs(lane: d.hitColourLane, playing: playing)
    guard playing else { return (Color(tidy: p.top), Color(tidy: p.bottom)) }
    // 5.2: the built fill to the bit — the card's own tint (a lane colour's exact components) over the hit lane's mid. A tint that is no lane's stays as it is.
    let top = fourfoldLaneIndex[d.tint].map { Color.fourfoldLaneThemed($0, light: LaneStripTidy.lightHitPlaying[$0].top) } ?? d.tint
    return (top, Color(tidy: p.bottom))
}
/// LANE STRIP TIDY 5.2 / 8.4: the playing hit's glow — the tint at the built strength in dark, none in light.
private func laneStripGlowColour(_ d: EuclideousStripBandInput) -> Color { d.tint.lane(.ink, dark: LaneStripBandMetrics.glowAlpha, light: LaneStripTidy.lightGlowOpacity) }

func drawLaneStripBands(_ ctx: inout GraphicsContext, _ d: EuclideousStripBandInput) {
    typealias M = LaneStripBandMetrics
    let n = d.frames.cells.count
    // DRUM LANE STRIP (ferry 2026-12-01, §3): a DRUM lane has its own strip — role glyphs on top, drum/swap hit looks, second-drum chips on the bottom; no riff chips/ring/arrow, no stack footer, no rank marks. MELODIC lanes fall through to the code below, unchanged.
    if d.drum { drawDrumLaneStrip(&ctx, d); return }
    let riffFrac = d.frames.riffFrac, stackFrac = d.frames.stackFrac

    // PLAY BUTTONS RAIL+NOTE §2.5: NO track plate / bridge / band background / band outline is drawn — the running-part
    // RAIL (§2) is the only edge, drawn by the row's overlay; a stopped part's band simply isn't here (§3.3) and the cells
    // extend into it. (The old #202226 track plates of the LANE STRIP BANDS ferry are retired.)

    // The cells, since LANE STRIP TIDY §5 (2026-12-27; it replaced COMPACT+STRIP STYLE §4.5 to §4.7's looks): a HIT fills a vertical gradient lane100 × 0.76 → × 0.62 with no bar along its bottom, and at the playhead the
    // built lane100 → mid with its outer glow (drawn first, below); a REST is #212329, #3B3F49 at the playhead, with no highlight; the white cap is drawn last. Every cell's radius is 24 % of its width, 2 to 4.
    // STEP DISPLAY part 2 (gated to the playhead, Paul 2026-11-26): a hit-changing
    // fill overrides ONLY the box the playhead is sounding NOW — `.sounds` ⇒ a hit, `.silencedMiss` ⇒ a dropped standard hit
    // reads as a rest; `.none` ⇒ the standard pattern.
    func isHitCell(_ i: Int) -> Bool {
        var h = i < d.hits.count && d.hits[i].kind != .rhythmRest
        if d.playheadStep == i {
            switch d.fillPlayheadFlash { case .sounds: h = true; case .silencedMiss: h = false; case .none: break }
        }
        return h
    }
    // COMPACT+STRIP STYLE §4.7: the playhead-on-a-hit outer glow — a blurred lane-colour halo UNDER the cells, clipped to the
    // strip (not to the step), so it reads beyond the cell edges but never bleeds into another lane.
    if let p = d.playheadStep, p >= 0, p < n, isHitCell(p) {
        let T = d.frames.footerY + d.frames.bands.hH + d.frames.bands.gap + d.frames.railH
        var g = ctx
        g.clip(to: Path(CGRect(x: 0, y: 0, width: d.stripWidth, height: T)))
        g.drawLayer { layer in
            layer.addFilter(.blur(radius: M.glowBlur))
            layer.fill(RoundedRectangle(cornerRadius: LaneStripTidy.radius(stepWidth: d.frames.cells[p].width)).path(in: d.frames.cells[p]), with: .color(laneStripGlowColour(d)))   // TIDY 8.4: no glow in light
        }
    }
    // §10 test 7: cells that look alike are ONE fill. The plain rests share a colour; the resting hits at full strength share a gradient, which runs down the row they all stand in (the same from every cell's top to its
    // bottom, so the one fill is what the separate ones were). The playhead's cell and a dimmed hit are filled on their own.
    let memo = LaneStripFrameMemo()
    var rests = Path(), restingHits = Path(), rowTop: CGFloat = 0, rowBottom: CGFloat = 0
    for i in 0..<n {
        let cell = d.frames.cells[i]
        let isHit = isHitCell(i)
        let atPlayhead = d.playheadStep == i
        let look = stripCellLook(isHit: isHit, isPlayhead: atPlayhead)
        let shape = RoundedRectangle(cornerRadius: LaneStripTidy.radius(stepWidth: cell.width)).path(in: cell)   // TIDY 5.4: 24 % of the step's width, 2 to 4
        switch look.fill {
        case .step:          rests.addPath(shape)                                                                    // TIDY 5.5: the rest, with no highlight (8.5: rest cell B)
        case .playheadStep:  ctx.fill(shape, with: .color(Color(tidy: LaneStripTidy.restPair(atPlayhead: true))))    // TIDY 5.5: the rest at the playhead (the cap is drawn last)
        case .hit(let ph):   // TIDY 5.1: at rest lane100 × 0.76 → lane100 × 0.62. 5.2: the playing hit keeps its built fill, lane100 → mid (and its glow). §5.4 of the older ferry dims it
            let dim = d.cellDim * (d.offs(i).silent ? d.offDim : 1)   // GATE ABS | REL AND OFF: the hit dims only when no part plays on it
            if !ph, dim == 1, restingHits.isEmpty || (cell.minY == rowTop && cell.maxY == rowBottom) {
                restingHits.addPath(shape); rowTop = cell.minY; rowBottom = cell.maxY
            } else {
                let pair = laneStripHitColours(d, playing: ph)
                ctx.fill(shape, with: .linearGradient(Gradient(colors: [pair.top.opacity(dim), pair.bottom.opacity(dim)]),
                                                      startPoint: CGPoint(x: cell.midX, y: cell.minY), endPoint: CGPoint(x: cell.midX, y: cell.maxY)))
            }
        }
        // TIDY 5.3: the 3 pt lane bar along a hit's bottom is gone; the rank marks use the whole hit
    }
    if !rests.isEmpty { ctx.fill(rests, with: .color(Color(tidy: LaneStripTidy.restPair(atPlayhead: false)))) }
    if !restingHits.isEmpty {
        let pair = laneStripHitColours(d, playing: false)
        ctx.fill(restingHits, with: .linearGradient(Gradient(colors: [pair.top, pair.bottom]), startPoint: CGPoint(x: 0, y: rowTop), endPoint: CGPoint(x: 0, y: rowBottom)))
    }

    let s = d.sounding
    func riffRing(_ i: Int) -> Bool { i < s.riffRing.count && s.riffRing[i] }
    func stackRing(_ i: Int) -> Bool { i < s.stackRing.count && s.stackRing[i] }

    // STACK GREY §3.2's white stroke round a sounding hit cell is REMOVED (LANE STRIP CLARITY §6.3): sounding is shown by
    // the chip (§1.4/§2) and the white rank bar (§4.2); the §6 tick (drawn last, below) shows only where the playhead is.

    // ALT §5.9: a 1.5 pt #F2F4F7 inner outline on the body cell of each hit that plays in the alt state (empty set on every other lane / tab / while stopped ⇒ nothing drawn).
    if !d.altHitSteps.isEmpty {
        for i in 0..<n where d.altHitSteps.contains(i) && i < d.hits.count && d.hits[i].kind != .rhythmRest {
            let r = d.frames.cells[i].insetBy(dx: 0.75, dy: 0.75)
            ctx.stroke(RoundedRectangle(cornerRadius: LaneStripTidy.radius(stepWidth: d.frames.cells[i].width)).path(in: r), with: .color(Color(hex: 0xF2F4F7)), lineWidth: 1.5)
        }
    }

    // §5: the faint CC trace — over the cells, under the rank outlines.
    if let cc = d.cc { laneStripDrawCC(&ctx, cc, playhead: cc.playhead) }

    // LANE STRIP CLARITY §4 decides WHICH marks and WHEN (TIDY 6.1 keeps that): for each ON part, EVERY hit cell draws its rank mark(s), resting or, while a note from that hit sounds, sounding (§4.2). A played hit's set
    // replaces the prediction, as its chip does (§4.3). Riff first, stack over it; while BOTH sound one rank, one sounding mark, the riff's (§4.4). Over the cell fill + CC trace, under the §6 tick (§4.7). An off part
    // (frac 0) draws none (§4.6). CLARITY's own looks (bars in the part's colour, outlines in a tall hit) are replaced:
    // LANE STRIP TIDY §6: the same ranks at the same times; the riff's mark is a LINE and the stack's a DOT (a bar each for several voices), so shape tells them apart. At rest #0D0F14 at 50 %, #FFFFFF while the note sounds.
    // A stack mark close to the riff's line draws on top, in a ring of the hit's mid colour (6.6).
    let slim = d.frames.slim
    func mark(_ sounding: Bool, dim: Double) -> Color { Color(tidy: LaneStripTidy.markPair(lane: d.hitColourLane, sounding: sounding, dim: dim)) }   // 8.6: at rest the lane's ink at 72 % in light
    // §10 test 7: a hit whose marks all REST at full strength (no note of it sounding, none withheld, not the playhead's hit, not dimmed) gives its marks to fills shared with the other such hits: the j-th riff mark of
    // every hit is one fill, the j-th stack mark's ring one, the j-th stack mark one, in the order a single hit draws them (riff marks, then for each stack mark its ring and itself). Marks of different hits never
    // meet and marks of one hit are never in one fill, so the picture is what the separate fills gave. Every other hit draws its own, as before.
    var riffShared: [Path] = [], ringShared: [Path] = [], stackShared: [Path] = []
    func add(_ path: Path, to list: inout [Path], at j: Int) { while list.count <= j { list.append(Path()) }; list[j].addPath(path) }
    for i in 0..<n where i < d.hits.count && d.hits[i].kind != .rhythmRest {
        let cell = d.frames.cells[i]
        let riffChip = riffFrac > 0 ? d.hits[i].chip : nil
        let riffSounds = riffRing(i)
        let riffRanks: [Int] = riffChip.map { [$0.rank] + d.hits[i].extraRanks } ?? []     // POLY: the other riff notes started on this column
        let played = stackFrac > 0 && i < s.stackChipRanks.count ? s.stackChipRanks[i] : []
        let ranks = stackFrac > 0 ? laneStripRestingStackRanks(played: played, predicted: d.hits[i].predictedStackRanks) : []   // §4.1: unpredicted ⇒ none until played
        let marks = LaneStripTidy.stackMarks(ranks: ranks, cell: cell, slim: slim), ring = slim ? LaneStripTidy.slimMarkRing : LaneStripTidy.markRing
        let hitDim = d.cellDim * (d.offs(i).silent ? d.offDim : 1)   // the hit's own strength, as its fill above
        let stackSounds = i < s.stackOutline.count && !s.stackOutline[i].isEmpty
        let shared = !riffSounds && !stackSounds && !d.offs(i).riff && !d.offs(i).stack && d.playheadStep != i && hitDim == 1
        for (j, rank) in riffRanks.enumerated() {
            let r = LaneStripTidy.riffMark(rank: rank, cell: cell, slim: slim), line = RoundedRectangle(cornerRadius: r.height / 2).path(in: r)
            if shared { add(line, to: &riffShared, at: j) } else { ctx.fill(line, with: .color(mark(riffSounds, dim: d.offs(i).riff ? d.offDim : 1))) }
        }
        for (j, m) in marks.enumerated() {
            let sounds = i < s.stackOutline.count && s.stackOutline[i].contains(m.rank)
            if sounds, laneStripStackBarFoldsIntoRiff(rank: m.rank, riffRank: riffChip?.rank, riffSounding: riffSounds) { continue }   // §4.4: one white mark, the riff's
            func shape(_ r: CGRect) -> Path { m.dot ? Path(ellipseIn: r) : RoundedRectangle(cornerRadius: r.height / 2).path(in: r) }
            if riffRanks.contains(where: { LaneStripTidy.marksNeedSeparating(stack: m.rank, riff: $0, hitHeight: cell.height) }) {
                let around = shape(m.rect.insetBy(dx: -ring, dy: -ring))
                if shared { add(around, to: &ringShared, at: j) }
                else { ctx.fill(around, with: .color(Color(tidy: LaneStripTidy.markRingPair(lane: d.hitColourLane, playing: d.playheadStep == i, dim: hitDim, ground: d.ground)))) }
            }
            if shared { add(shape(m.rect), to: &stackShared, at: j) } else { ctx.fill(shape(m.rect), with: .color(mark(sounds, dim: d.offs(i).stack ? d.offDim : 1))) }
        }
    }
    let restingMark = mark(false, dim: 1), restingRing = Color(tidy: LaneStripTidy.markRingPair(lane: d.hitColourLane, ground: d.ground))
    for line in riffShared where !line.isEmpty { ctx.fill(line, with: .color(restingMark)) }
    for j in 0..<max(ringShared.count, stackShared.count) {
        if j < ringShared.count, !ringShared[j].isEmpty { ctx.fill(ringShared[j], with: .color(restingRing)) }
        if j < stackShared.count, !stackShared[j].isEmpty { ctx.fill(stackShared[j], with: .color(restingMark)) }
    }

    // §3.2: the riff HEADER — a chip at each hit step, the riff column it reads, filled `riffMapColour(column, rank)`;
    // REPEAT is hollow/dashed in that colour; a chip wears the sounding stroke from its note-on to its note-off (§3.4).
    // PLAY BUTTONS RAIL+NOTE §3.3: an OFF riff part (riffFrac 0) draws NOTHING here (the band is gone, the cells extend);
    // while a part eases off, its chips fade at `riffFrac`.
    if riffFrac > 0 {
        for i in 0..<n where i < d.hits.count {
            guard let chip = d.hits[i].chip else { continue }
            // RIFF SOURCE §9: a reader's header chip is the SOURCE lane's colour; an own lane keeps the riff-map colour of the cell it plays.
            let fill: LaneStripChipFill = d.riffSourceColor.map { .rgb($0) } ?? .map(riffMapColour(column: chip.column, rank: chip.rank))
            laneStripDrawChip(&ctx, slot: d.frames.header[i], steps: d.steps,
                              fill: fill,
                              label: "\(chip.column)", hollow: chip.hollow, sounding: riffRing(i), opacity: riffFrac * (d.offs(i).riff ? d.offDim : 1), slim: d.frames.slim, ground: d.ground, memo: memo)
        }
    }

    // §3.3 / STACK GREY §2: the stack FOOTER — a chip at each hit step a stack note has played in this pass, grey by rank
    // (`stackRankColour`), SPLIT into one segment per voice (§2.3), ringed while it sounds. PLAY BUTTONS RAIL+NOTE §3.3: an
    // OFF notes part (stackFrac 0) draws NOTHING. (§5, slice 5, adds the real predicted chip / #2B2D33 slot on upcoming hits.)
    if stackFrac > 0 {
        // LANE STRIP CLARITY §3: a footer chip is LABELLED only on the pass's first hit and where its drawn rank set
        // (played-or-predicted, §3.1) changes from the hit before; an unpredicted slot labels the hit after it (§3.2).
        var drawnSets = [[Int]?](repeating: nil, count: n)
        for i in 0..<n where i < d.hits.count && d.hits[i].kind != .rhythmRest {
            if i < s.stackChipRanks.count, !s.stackChipRanks[i].isEmpty { drawnSets[i] = s.stackChipRanks[i] }
            else { drawnSets[i] = d.hits[i].predictedStackRanks }
        }
        let labelled = LaneStripTidy.stackChipsLabelled(drawnSets)   // TIDY 4.4: every chip that is drawn carries its number (CLARITY §3 labelled only where the ranks changed)
        for i in 0..<n where i < d.hits.count {
            if i < s.stackChipRanks.count, !s.stackChipRanks[i].isEmpty, !d.offs(i).stack {
                laneStripDrawFooterChip(&ctx, slot: d.frames.footer[i], steps: d.steps, ranks: s.stackChipRanks[i], sounding: stackRing(i), opacity: stackFrac, slim: d.frames.slim, labelled: true, ground: d.ground, memo: memo)   // a played hit — its chip, ringed while sounding
            } else if d.hits[i].kind != .rhythmRest {
                // PLAY BUTTONS RAIL+NOTE §5 (Paul 2026-11-16): every upcoming hit gets a chip too, like the riff — the REAL
                // predicted ranks (resting look, 78 %), or a flat #2B2D33 placeholder when the hit is predicted silent.
                let pred = d.hits[i].predictedStackRanks
                if !pred.isEmpty {
                    laneStripDrawFooterChip(&ctx, slot: d.frames.footer[i], steps: d.steps, ranks: pred, sounding: false, opacity: stackFrac * (d.offs(i).stack ? d.offDim : 1), slim: d.frames.slim, labelled: labelled[i], ground: d.ground, memo: memo)
                } else {
                    ctx.fill(RoundedRectangle(cornerRadius: d.frames.slim ? M.slimChipRadius : M.chipRadius).path(in: d.frames.footer[i]), with: .color(Color(M.emptySlotFill).opacity(stackFrac)))   // §1.8: on a slim lane the unpredicted slot is the 4 pt #2B2D33 bar
                }
            }
        }
    }

    // LANE STRIP CLARITY §6: the playhead TICK — a 2 pt #F2F4F7 bar along the inside of the current cell's top edge,
    // clipped to the cell's rounded shape (it takes the top corner radius), the SAME on a hit and a rest, drawn on top of
    // everything in the cell (§6.6). Stopped ⇒ `playheadStep` nil ⇒ none (§6.5).
    if let p = d.playheadStep, p >= 0 && p < n {
        let cell = d.frames.cells[p]
        var c = ctx
        c.clip(to: RoundedRectangle(cornerRadius: LaneStripTidy.radius(stepWidth: cell.width)).path(in: cell))
        c.fill(Path(laneStripTickRect(cell: cell)), with: .color(Color(M.soundStroke)))
    }
}

/// DRUM LANE STRIP (ferry 2026-12-01, §3): the DRUM variant — role glyphs on top (no riff chips/ring/arrow), the drum/swap hit
/// looks in the cells (normal lane colour / hollow SWAP / lane + white border LAYER / white flash while a second drum sounds),
/// and the second-drum chips on the bottom (no stack footer, no rank marks). CC trace + playhead are the shared look. §3.4: with
/// PLAY DRUM off the top glyphs + the normal hits draw at 42 %; with PLAY SWAP off the bottom chips + the second-drum hits do.
func drawDrumLaneStrip(_ ctx: inout GraphicsContext, _ d: EuclideousStripBandInput) {
    typealias M = LaneStripBandMetrics
    let n = d.frames.cells.count
    func isHitCell(_ i: Int) -> Bool { i < d.hits.count && d.hits[i].kind != .rhythmRest }
    func riffRing(_ i: Int) -> Bool { i < d.sounding.riffRing.count && d.sounding.riffRing[i] }   // the DRUM part sounding at step i (the glow); the KIT rides its own part — `drumOut`
    let drumDim = d.playDrumOn ? 1.0 : 0.42   // §3.4
    let swapDim = d.playSwapOn ? 1.0 : 0.42
    let white = Color(hex: 0xF2F4F7)

    // the playhead-on-a-hit outer glow (the shared look)
    if let p = d.playheadStep, p >= 0, p < n, isHitCell(p) {
        let T = d.frames.footerY + d.frames.bands.hH + d.frames.bands.gap + d.frames.railH
        var g = ctx
        g.clip(to: Path(CGRect(x: 0, y: 0, width: d.stripWidth, height: T)))
        g.drawLayer { layer in
            layer.addFilter(.blur(radius: M.glowBlur))
            layer.fill(RoundedRectangle(cornerRadius: LaneStripTidy.radius(stepWidth: d.frames.cells[p].width)).path(in: d.frames.cells[p]), with: .color(laneStripGlowColour(d)))   // TIDY 8.4: no glow in light
        }
    }

    // STRIP OUTPUT (Paul 2026-12-09) — three layers, each with one job:
    //  1. the FILL is the user's SELECTION only: a pattern hit is the lane-colour cell, a rest the rest cell — nothing that plays changes it;
    //  2. what was SENT at the step this pass (the note feed, `d.drumOut`): DRUM ⇒ the lane-colour bottom bar + the top pitch chip;
    //     KIT ⇒ a dotted outline + the bottom pitch chip (on a hit or a rest alike — a kit on a miss is a dotted ring on a dark cell);
    //     extra strikes of the hit (ratchet / ROLL / flam) ⇒ small dots along the top;
    //  3. SOUNDING NOW (transitory): that part's marks turn white — the bar and top chip for DRUM, a solid outline and the bottom chip for KIT.
    var out = d.drumOut ?? .empty(n)
    // GATE ABS | REL AND OFF §4.1: a withheld note sent nothing — its mark is drawn from the walk, at 42 % (over whatever an older pass sent there)
    for i in 0..<n { if let p = d.offs(i).drumPitch, i < out.drumPitch.count { out.drumPitch[i] = p; out.drumRepeats[i] = 0; out.drumSounding[i] = false }
        if let p = d.offs(i).kitPitch, i < out.kitPitch.count { out.kitPitch[i] = p; out.kitRepeats[i] = 0; out.kitSounding[i] = false } }
    func drumDimAt(_ i: Int) -> Double { min(drumDim, d.offs(i).drumPitch != nil ? d.offDim : 1) }
    func swapDimAt(_ i: Int) -> Double { min(swapDim, d.offs(i).kitPitch != nil ? d.offDim : 1) }
    func at<T>(_ a: [T], _ i: Int, _ dflt: T) -> T { i < a.count ? a[i] : dflt }
    for i in 0..<n {
        let cell = d.frames.cells[i]
        let radius = LaneStripTidy.radius(stepWidth: cell.width), shape = RoundedRectangle(cornerRadius: radius).path(in: cell)   // TIDY 5.4
        let atPlayhead = d.playheadStep == i
        if isHitCell(i) {   // 1. selected — TIDY 5.1 / 5.2, as a MELODIC lane's
            let dim = d.cellDim * (d.offs(i).silent ? d.offDim : 1)   // GATE ABS | REL AND OFF: the hit dims only when no part plays on it
            let pair = laneStripHitColours(d, playing: atPlayhead)
            ctx.fill(shape, with: .linearGradient(Gradient(colors: [pair.top.opacity(dim), pair.bottom.opacity(dim)]), startPoint: CGPoint(x: cell.midX, y: cell.minY), endPoint: CGPoint(x: cell.midX, y: cell.maxY)))
        } else {
            ctx.fill(shape, with: .color(Color(tidy: LaneStripTidy.restPair(atPlayhead: atPlayhead))))   // TIDY 5.5: no highlight
        }
        // 3. TIDY 7.2: while the hit SOUNDS, main drum or kit, a #F2F4F7 band 3 tall along its bottom, inside its rounded corners. At rest none (the lane-coloured bar on a step the drum was sent on is gone: the number over
        //    the hit says it).
        if isHitCell(i), at(out.drumSounding, i, false) || at(out.kitSounding, i, false) {   // a kit drum on a REST keeps its built look alone (7.6)
            var c = ctx
            c.clip(to: shape)
            c.fill(Path(CGRect(x: cell.minX, y: cell.maxY - LaneStripTidy.drumBandH, width: cell.width, height: LaneStripTidy.drumBandH)), with: .color(white))
        }
        // 2/3. KIT sent here ⇒ a dotted outline; solid white while it sounds
        if at(out.kitPitch, i, nil) != nil {
            let ring = RoundedRectangle(cornerRadius: radius).path(in: cell.insetBy(dx: 0.75, dy: 0.75))
            if at(out.kitSounding, i, false) {
                ctx.stroke(ring, with: .color(white), lineWidth: 1.5)
            } else {
                ctx.stroke(ring, with: .color(white.opacity(0.8 * swapDimAt(i))), style: StrokeStyle(lineWidth: d.frames.slim ? 1.25 : 1.5, lineCap: .round, dash: [0.01, d.frames.slim ? 2.5 : 3.25]))
            }
        }
        // 2. the hit's extra strikes ⇒ small dots along the top (under the playhead tick's 2 pt band): DRUM's filled, KIT's hollow (review 2026-12-10:
        //    say whose ratchet it is), at most four in all, DRUM's first
        let dReps = min(4, at(out.drumRepeats, i, 0)), kReps = min(4 - dReps, at(out.kitRepeats, i, 0)), reps = dReps + kReps
        if reps > 0 {
            let dot: CGFloat = 2.5, gap: CGFloat = 1.75
            let total = CGFloat(reps) * dot + CGFloat(reps - 1) * gap
            let x0 = cell.midX - total / 2, y = cell.minY + 3.5
            for k in 0..<reps {
                let r = CGRect(x: x0 + CGFloat(k) * (dot + gap), y: y, width: dot, height: dot)
                if k < dReps { ctx.fill(Path(ellipseIn: r), with: .color(white.opacity(0.85))) }
                else { ctx.stroke(Path(ellipseIn: r.insetBy(dx: 0.4, dy: 0.4)), with: .color(white.opacity(0.85)), lineWidth: 0.8) }
            }
        }
    }

    // §5: the shared CC trace (over the cells, under the chips).
    if let cc = d.cc { laneStripDrawCC(&ctx, cc, playhead: cc.playhead) }

    // DRUM RATCH ON THE LANES §4.9: on the RATCH tab the bands hold the ticks — n for n strikes, the drum's above the cells and the kit's below, lane100, #F2F4F7 while the step's hit sounds.
    let ratchTicks = d.ratchDrumTicks != nil || d.ratchKitTicks != nil
    if ratchTicks {
        let hH = d.frames.bands.hH
        for i in 0..<n {
            for r in laneRatchetTickRects(count: d.frames.riffFrac > 0 ? Int(at(d.ratchDrumTicks ?? [], i, 0)) : 0, cell: d.frames.cells[i], bandY: d.frames.headerY, bandH: hH) {   // TIDY 7.4: a row that is gone holds nothing
                ctx.fill(RoundedRectangle(cornerRadius: LaneRatchetMetrics.tickRadius).path(in: r), with: .color(at(out.drumSounding, i, false) ? white : d.tint))
            }
            for r in laneRatchetTickRects(count: d.frames.stackFrac > 0 ? Int(at(d.ratchKitTicks ?? [], i, 0)) : 0, cell: d.frames.cells[i], bandY: d.frames.footerY, bandH: hH) {
                ctx.fill(RoundedRectangle(cornerRadius: LaneRatchetMetrics.tickRadius).path(in: r), with: .color(at(out.kitSounding, i, false) ? white : d.tint))
            }
        }
    }
    // top row — the DRUM pitch each step SENT this pass (the hit's own strike): lane@25 % with #F2F4F7 ink, #F2F4F7 with dark ink while it sounds.
    do {
        let hH = d.frames.bands.hH, chipH = min(hH, 14)
        for i in 0..<n {
            guard !ratchTicks, d.frames.riffFrac > 0, let pitch = at(out.drumPitch, i, nil) else { continue }   // TIDY 7.4: no numbers where the DRUM's row is gone
            let text = "\(pitch)", stepW = d.frames.cells[i].width
            let chipW = LaneStripTidy.drumPillWidth(stepWidth: stepW)                                         // TIDY 7.3: 20 wide, never wider than the step plus 1
            let frame = CGRect(x: d.frames.cells[i].midX - chipW / 2, y: d.frames.headerY + max(0, (hH - chipH) / 2), width: chipW, height: chipH)
            let sounding = at(out.drumSounding, i, false)
            if d.drumNumbersNeedRoom, n > 1, chipW > d.frames.cells[1].midX - d.frames.cells[0].midX {      // (the Controller only)
                let bar = CGRect(x: d.frames.cells[i].minX, y: d.frames.headerY, width: d.frames.cells[i].width, height: min(hH, M.slimBandH))
                ctx.fill(RoundedRectangle(cornerRadius: M.slimChipRadius).path(in: bar), with: .color(sounding ? white : d.tint.opacity(laneStripSlimChipOpacity(sounding: false) * drumDimAt(i))))
                continue
            }
            ctx.fill(RoundedRectangle(cornerRadius: LaneStripTidy.drumPillRadius).path(in: frame), with: .color(sounding ? white : d.tint.opacity(0.25 * drumDimAt(i))))   // TIDY 7.3: radius 3; colours as built
            ctx.draw(ctx.resolve(Text(text).font(.system(size: LaneStripTidy.drumDigitSize(stepWidth: stepW), weight: .heavy, design: .monospaced)).foregroundColor(sounding ? Color(hex: 0x0D0F14) : white.opacity(drumDimAt(i)))),
                     at: CGPoint(x: frame.midX, y: frame.midY), anchor: .center)
        }
    }

    // bottom row — the KIT pitch each step SENT this pass (DRUM SWAP VISUAL 2.2's chip look): #2A2D34 + a 1 pt lane@60 % ring, white while it sounds.
    let chips: [(i: Int, center: CGFloat, text: String)] = (0..<n).compactMap { i in
        guard !ratchTicks, d.frames.stackFrac > 0, let p = at(out.kitPitch, i, nil) else { return nil }   // TIDY 7.4: no numbers where the KIT's row is gone
        return (i, d.frames.cells[i].midX, "\(p)")
    }
    if !chips.isEmpty {
        let hH = d.frames.bands.hH, chipH = min(10, hH)
        let frames = euclideousSwapChipFrames(chips: chips.map { ($0.center, $0.text) }, top: d.frames.footerY + max(0, (hH - chipH) / 2), height: chipH)
        for (k, c) in chips.enumerated() where k < frames.count {
            let frame = frames[k], sounding = at(out.kitSounding, c.i, false)
            let shape = RoundedRectangle(cornerRadius: 2).path(in: frame)
            if sounding { ctx.fill(shape, with: .color(white)) }
            else {
                ctx.fill(shape, with: .color(Color(hex: 0x2A2D34).opacity(swapDimAt(c.i))))
                ctx.stroke(RoundedRectangle(cornerRadius: 2).path(in: frame.insetBy(dx: 0.5, dy: 0.5)), with: .color(d.tint.opacity(0.6 * swapDimAt(c.i))), lineWidth: 1)
            }
            let ink = sounding ? Color(hex: 0x0D0F14) : white.opacity(swapDimAt(c.i))
            ctx.draw(ctx.resolve(Text(c.text).font(.system(size: 7, weight: .heavy, design: .monospaced)).foregroundColor(ink)), at: CGPoint(x: frame.midX, y: frame.midY), anchor: .center)
        }
    }

    // §6: the shared playhead tick.
    if let p = d.playheadStep, p >= 0 && p < n {
        let cell = d.frames.cells[p]
        var c = ctx
        c.clip(to: RoundedRectangle(cornerRadius: LaneStripTidy.radius(stepWidth: cell.width)).path(in: cell))
        c.fill(Path(laneStripTickRect(cell: cell)), with: .color(Color(M.soundStroke)))
    }
}

/// §3.3 — the role glyph as Canvas (the SwiftUI `ladderGlyph`'s shapes): GHOST dot, NORMAL short bar, ACCENT tall bar, FLAM
/// small + tall, ROLL three bars. Bottom-aligned in the band, centred on `centerX`, scaled so the tall bar (15) fills the band.
func drawDrumRoleGlyph(_ ctx: inout GraphicsContext, centerX: CGFloat, bandTop: CGFloat, bandH: CGFloat, role: EuclideousDrumRole, colour: Color) {
    let boxH = euclideousDrumRoleGlyphHeight(bandH: bandH)   // AMENDMENT 1 §3.2: a ≥9 pt box (extends down into the hits when the band is shorter) so the glyph never shrinks to ticks/dots
    let s = max(0.1, boxH / 15.0)
    let bottom = bandTop + boxH
    func bar(_ cx: CGFloat, _ w: CGFloat, _ h: CGFloat, _ op: Double = 1) {
        let rect = CGRect(x: cx - w * s / 2, y: bottom - h * s, width: w * s, height: h * s)
        ctx.fill(RoundedRectangle(cornerRadius: 1).path(in: rect), with: .color(colour.opacity(op)))
    }
    switch role {
    case .ghost:  let dia = 5 * s; ctx.fill(Circle().path(in: CGRect(x: centerX - dia / 2, y: bottom - dia - s, width: dia, height: dia)), with: .color(colour))
    case .normal: bar(centerX, 4, 8)
    case .accent: bar(centerX, 4, 15)
    case .flam:   bar(centerX - 2.5 * s, 3, 6, 0.7); bar(centerX + 2 * s, 4, 15)
    case .roll:   bar(centerX - 4 * s, 2, 9); bar(centerX, 2, 9); bar(centerX + 4 * s, 2, 9)
    }
}

/// STACK GREY §2.3: the stack footer chip — one grey segment per voice (lowest rank on the left, 1 pt gaps), each its own
/// `stackRankColour` fill + `stackRankInk` label (hidden on a too-narrow segment, §B2.3). A segment under 4 pt wide ⇒ one
/// chip at the lowest rank, as before. §2.4's sounding double-stroke goes round the WHOLE frame, once.
/// LANE STRIP TIDY §4 (ferry 2026-12-26): at rest a segment is its colour mixed 26 % towards `ground`, opaque (it was the colour at 78 %); sounding, the full colour and the ring. Its digit is #0D0F14 or #F2F4F7 by contrast
/// with the segment as drawn (4.3), sits clear of the ring (4.5) and is left out of a segment under 5.5 wide. A slim chip has the same two looks, ring included, and no digits (4.7). `labelSize`: a PLAY button's chip (2.3).
func laneStripDrawFooterChip(_ ctx: inout GraphicsContext, slot: CGRect, steps: Int, ranks: [Int], sounding: Bool, opacity: Double = 1, slim: Bool = false, labelled: Bool = true,
                             ground: EuclideousRGB = LaneStripTidy.cardGround, labelSize: CGFloat? = nil, memo: LaneStripFrameMemo? = nil) {
    typealias M = LaneStripBandMetrics
    let frame = laneStripChipFrame(slot: slot)
    guard frame.width > 1, frame.height > 1, opacity > 0 else { return }
    let radius = slim ? M.slimChipRadius : M.chipRadius
    let size = labelSize ?? laneStripChipLabelSize(steps: steps), inside = frame.insetBy(dx: LaneStripTidy.ringW, dy: 0)
    let memo = memo ?? LaneStripFrameMemo()                                  // a PLAY button's chip is drawn alone
    for seg in laneStripFooterSegments(frameWidth: frame.width, ranks: ranks) {
        let rect = CGRect(x: frame.minX + seg.x, y: frame.minY, width: seg.width, height: frame.height)
        let look = memo.chip(stackRankColour(rank: seg.rank), sounding: sounding, ground: ground)   // 8.7: the light grey ramp by the same rule
        ctx.fill(RoundedRectangle(cornerRadius: radius).path(in: rect), with: .color(opacity == 1 ? look.fill : look.fill.opacity(opacity)))
        guard !slim, labelled, rect.width >= LaneStripTidy.segmentDigitsMinW else { continue }   // §1.3: no labels on a slim band · TIDY 4.5: nor in a segment under 5.5
        let label = "\(seg.rank)", room = rect.intersection(inside)                               // 4.5: a digit is centred in what the ring leaves of its segment
        // 4.5 is the whole rule for a segment (a rank is one digit): the built "narrower than the label + 2" left a PLAY button's three voices blank, which 2.3 gives 8 pt digits
        ctx.draw(memo.text(label, size: size, ink: look.digits, opacity: opacity, in: ctx), at: CGPoint(x: room.midX, y: rect.midY), anchor: .center)
    }
    if sounding, opacity > 0.5 { laneStripDrawSoundStroke(&ctx, frame, radius: radius) }   // §2.4 · TIDY 4.7: a slim chip's ring too
}

/// STACK GREY §2.4 / LANE STRIP CLARITY §2.2–§2.3: the sounding mark on a chip — a 1 pt #F2F4F7 stroke on the inside edge
/// of the frame; the 1 pt #0D0F14 stroke just inside it draws only on a chip 12 pt or taller (`laneStripSoundStrokeHasInk`)
/// — in the 9 pt bands the ink stroke sat exactly on the 7 pt digit's cap/baseline and read as a strike-through.
/// Header, footer, split chips and the PLAY tiles' note chips all use it; the label is drawn AFTER this, on top (§2.1).
private let laneStripSoundInnerColour = Color.fourfoldThemed(dark: (UInt32(LaneStripBandMetrics.chipInk.r) << 16) | (UInt32(LaneStripBandMetrics.chipInk.g) << 8) | UInt32(LaneStripBandMetrics.chipInk.b), light: FourfoldStyle.Tone.soundingInner.light)
func laneStripDrawSoundStroke(_ ctx: inout GraphicsContext, _ frame: CGRect, radius: CGFloat = LaneStripBandMetrics.chipRadius) {
    typealias M = LaneStripBandMetrics
    ctx.stroke(RoundedRectangle(cornerRadius: radius).path(in: frame.insetBy(dx: 0.5, dy: 0.5)), with: .color(Color(M.soundStroke)), lineWidth: LaneStripTidy.ringW)
    if laneStripSoundStrokeHasInk(chipHeight: frame.height) {
        ctx.stroke(RoundedRectangle(cornerRadius: max(0.5, M.chipRadius - 1)).path(in: frame.insetBy(dx: 1.5, dy: 1.5)), with: .color(laneStripSoundInnerColour), lineWidth: 1)   // LIGHT MODE PASS 1 §7.2: the inner stroke is the OPPOSITE of the outer — ink in dark (as built), white in light
    }
}

/// §3.1 / §3.6: one header or footer chip. `fill` nil ⇒ the off-part outline look (grey stroke, grey label, no fill);
/// `.map`/`.rgb` ⇒ a filled chip with ink label (or, when `hollow`, a dashed stroke + label in the fill colour).
enum LaneStripChipFill { case map(EuclideousRGB); case rgb(EuclideousRGB) }
/// LANE STRIP TIDY §4: a filled chip has the footer chip's two looks and digit rule (above). REPEAT's hollow chip and the off look are as built.
func laneStripDrawChip(_ ctx: inout GraphicsContext, slot: CGRect, steps: Int, fill: LaneStripChipFill?, label: String, hollow: Bool, sounding: Bool, opacity: Double = 1, slim: Bool = false,
                       ground: EuclideousRGB = LaneStripTidy.cardGround, labelSize: CGFloat? = nil, memo: LaneStripFrameMemo? = nil) {
    typealias M = LaneStripBandMetrics
    let frame = laneStripChipFrame(slot: slot)
    guard frame.width > 1, frame.height > 1, opacity > 0 else { return }
    let radius = slim ? M.slimChipRadius : M.chipRadius                      // LANE STRIP CLARITY §1.3
    let shape = RoundedRectangle(cornerRadius: radius).path(in: frame)
    let size = labelSize ?? laneStripChipLabelSize(steps: steps)
    let labelColour: Color
    var labelInk: LaneStripTidy.Pair? = nil                                  // a filled chip's digits, which the frame's memo resolves once
    let a = (slim ? laneStripSlimChipOpacity(sounding: sounding) : (sounding ? 1.0 : M.chipRestOpacity)) * opacity   // §B2.4 / CLARITY §1.4 (the hollow chip's, as built)
    if let fill {
        let c = Color(fillRGB(fill))
        if hollow {
            ctx.stroke(RoundedRectangle(cornerRadius: radius).path(in: frame.insetBy(dx: 0.5, dy: 0.5)), with: .color(c.opacity(a)), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            labelColour = c
            if sounding, !slim, opacity > 0.5 { laneStripDrawSoundStroke(&ctx, frame) }   // §2.4 (as built)
        } else {
            let look = (memo ?? LaneStripFrameMemo()).chip(fillRGB(fill), sounding: sounding, ground: ground)   // TIDY 4.2 · 8.7: the light riff map by the same rule
            ctx.fill(shape, with: .color(opacity == 1 ? look.fill : look.fill.opacity(opacity)))
            labelColour = Color(tidy: look.digits); labelInk = look.digits                                     // TIDY 4.3
            if sounding, opacity > 0.5 { laneStripDrawSoundStroke(&ctx, frame, radius: radius) }               // §2.4 · TIDY 4.7: a slim chip's ring too
        }
    } else {
        ctx.stroke(RoundedRectangle(cornerRadius: radius).path(in: frame.insetBy(dx: 0.5, dy: 0.5)), with: .color(Color(M.offChipStroke).opacity(opacity)), lineWidth: 1)
        labelColour = Color(M.offChipLabel)
    }
    guard !slim, frame.width >= LaneStripTidy.segmentDigitsMinW else { return }   // §1.3: no labels on a slim band · TIDY 4.5: nor on a chip under 5.5
    if laneStripChipLabelFits(label, chipWidth: frame.width, size: size) {   // §B2.3: no label when the chip is narrower than the label + 2
        let text = labelInk.flatMap { ink in memo?.text(label, size: size, ink: ink, opacity: opacity, in: ctx) } ?? ctx.resolve(Text(label).font(laneStripChipFont(size)).foregroundColor(labelColour.opacity(opacity)))
        ctx.draw(text, at: CGPoint(x: frame.midX, y: frame.midY), anchor: .center)
    }
}
private func fillRGB(_ f: LaneStripChipFill) -> EuclideousRGB { switch f { case .map(let c): return c; case .rgb(let c): return c } }
