//  LaneStripBands.swift — LANE STRIP BANDS ferry (2026-11-12; Fourfold only): the lane card's top strip
//  re-banded into a riff HEADER (joined to PLAY RIFF along the top), the CELLS (steps/hits + per-rank sounding
//  outlines), and a stack FOOTER (joined to PLAY STACK along the bottom), with a faint CC trace across the
//  cells. Foundation + CoreGraphics only (the macOS test target compiles this file directly): every frame,
//  colour, outline rect and the CC source choice are decided — and tested — here; the Canvas painter
//  (`LaneStripPainter.swift`) draws these and nothing else. Display only; nothing here is saved, sounded or sent.
//
//  T = 44 (Paul 2026-11-12: the spec's reference height 78 is screenshot pixels, like the play-buttons
//  amendment's "78 was screenshot px"; keep 44). So the strip is compact — `laneStripBandHeights` gives
//  hH 10 / hC 20, and the rank slot is 1.375 pt, so the §4.5 filled-bar fallback (and the §1.4 hC < 30 floor)
//  are active on every layout, by Paul's choice.

import Foundation
import CoreGraphics

// MARK: - §1 / §13: the band metrics (named so device can tune them; this ferry changes none)

enum LaneStripBandMetrics {
    /// §B2.1 / PLAY-BUTTONS-RAIL §3.1: header/footer height = max(8, round(T × this)); the cells band is what's left
    /// after each ON part's reserve (rail + gap + band + gap). §10 tunable.
    static let headerRatio = 0.2                        // PLAY BUTTONS RAIL+NOTE §3.1: was 0.22 (amendment 1) / 0.23
    static let rowGap: CGFloat = 1                       // amendment 1: was 2
    /// PLAY BUTTONS RAIL+NOTE §2.1 / §10: the running-part rail — the lane "line" along the row's outer edge (riff top,
    /// stack bottom). Reserved by the band layout (rail + gap 1 + band hH + gap 1 per on part); drawn in §2.
    /// COMPACT+STRIP STYLE §4.3 (2026-11-26): the line is now 2 pt (was 1.5) — so headerY = rail 2 + gap 1 = 3 pt from the top.
    static let railH: CGFloat = 2
    /// §B2.2 / §B2.3: a chip is EXACTLY its cell's x/width at the band's full height (no shrink, no width cap), radius
    /// `chipRadius`, label `chipLabel` pt heavy, ink `chipInk`, no tracking; resting opacity `chipRestOpacity`, sounding 1
    /// with an inner `soundStroke` stroke (§B2.4). A label hides when the chip is narrower than count·`chipLabelAdvance`·size + 2.
    static let chipRadius: CGFloat = 3                   // COMPACT+STRIP STYLE §4.4 (2026-11-26): was 2 (amendment 1 had 4)
    static let chipLabel: CGFloat = 8                    // COMPACT+STRIP STYLE §4.4: was 7 (amendment 1 had 10 / 9-over-12)
    static let chipLabelAdvance: CGFloat = 0.6           // heavy-monospaced digit advance ÷ point size (§B2.3 label-fit)
    static let chipRestOpacity = 0.78
    static let chipInk = EuclideousRGB(r: 0x14, g: 0x15, b: 0x18)   // COMPACT+STRIP STYLE §4.4: the riff chip number ink, was #0D0F14
    /// §B2.4: a sounding chip draws at 100 % with a 1 pt #F2F4F7 stroke INSIDE its frame (replaces the old outside ring).
    static let soundStroke = EuclideousRGB(r: 0xF2, g: 0xF4, b: 0xF7)
    /// LANE STRIP CLARITY §2.2/§2.3 (§10 tunable): the ink (#0D0F14) second stroke draws only on a chip this tall or taller —
    /// under it, ONE white stroke (inset 0.5) keeps the 7 pt digit's cap band clear (the ink stroke at inset 1.5 sat exactly on
    /// the cap/baseline in a 9 pt chip and read as a strike-through).
    static let inkStrokeMinH: CGFloat = 12
    /// §2.4: the heavy-monospaced cap-height ratio the cap-band check uses (SF Mono ≈ 0.72 em).
    static let chipLabelCapRatio: CGFloat = 0.72
    /// LANE STRIP CLARITY §1 (§10 tunables): a lane is SLIM when its cell's ON-SCREEN width (laid-out width × the page's
    /// scale-to-fit factor — Paul 2026-11-17; the page lays out at the reference and scales down, so the laid-out width
    /// alone never shrinks) is under `slimCellW`. A slim lane's bands are flat `slimBandH` colour bars — no labels,
    /// radius `slimChipRadius`, resting at `slimRestOpacity`, sounding at 100 % with no stroke.
    static let slimCellW: CGFloat = 12
    static let slimBandH: CGFloat = 4
    static let slimChipRadius: CGFloat = 1
    static let slimRestOpacity = 0.6
    /// LANE STRIP CLARITY §6 (§10): the playhead tick — a 2 pt #F2F4F7 bar along the inside of the current cell's top edge
    /// (clipped to the cell's rounded shape, so it takes the top corner radius), the same on a hit and a rest; none stopped.
    static let tickH: CGFloat = 2
    /// §3.6: an off part's chips — outline only (1 pt #3A3D44 inner stroke), label #5A5E66, no ring.
    static let offChipStroke = EuclideousRGB(r: 0x3A, g: 0x3D, b: 0x44), offChipLabel = EuclideousRGB(r: 0x5A, g: 0x5E, b: 0x66)
    /// PLAY BUTTONS RAIL+NOTE §5.1 / §10: a stack hit the NOTES layer is predicted to play NOTHING on draws this flat #2B2D33 placeholder (no label, no stroke).
    static let emptySlotFill = EuclideousRGB(r: 0x2B, g: 0x2D, b: 0x33)
    /// §B2.6: the ANSWER line along the footer track's inside-bottom edge — 1.5 pt, source lane100 @ 70 %, radius 1.
    static let answerLineH: CGFloat = 1.5, answerLineAlpha = 0.7, answerLineRadius: CGFloat = 1

    /// §4.2 / LANE STRIP CLARITY §5.3: cell fills — the rest cell is #22242A (was #2A2C33; the hit-colour contrast is
    /// measured against it), the rest-at-the-playhead #3A3D44 as built. A hit now fills the OPAQUE `stripHitColour`
    /// (§5.1: one OKLCH lightness across every lane) with the 3 pt lane100 bottom bar. No strike flash, glow or ease.
    static let stepFill = EuclideousRGB(r: 0x27, g: 0x29, b: 0x2E)   // COMPACT+STRIP STYLE §4.6 (2026-11-26): the rest cell, was #22242A
    static let playheadStepFill = EuclideousRGB(r: 0x3A, g: 0x3D, b: 0x44)
    static let hitAlpha = 0.30, hitPlayheadAlpha = 0.45   // pre-CLARITY (kept for reference; the hit fill is the §5.1 table now)
    static let bottomBarH: CGFloat = 3, cellRadius: CGFloat = 5    // COMPACT+STRIP STYLE §4.5/§4.6: cell radius was 6
    /// COMPACT+STRIP STYLE §4.6: a rest cell carries a 1 pt inner top highlight, white at 3 %.
    static let restHighlight = EuclideousRGB(r: 0xFF, g: 0xFF, b: 0xFF), restHighlightAlpha = 0.03, restHighlightH: CGFloat = 1
    /// COMPACT+STRIP STYLE §4.7: the playhead-on-a-hit outer glow — a `glowBlur`-pt blur of the lane colour at `glowAlpha`,
    /// drawn under the cell and clipped by the strip (not by the step).
    static let glowBlur: CGFloat = 10, glowAlpha = 0.40
    /// §B4.1: the rank slots — 1 below the cell's top to 1 above its 3 pt bottom bar, split 8 ways (slot = (hC−5)/8). §B4.2:
    /// a sounding rank is a FILLED bar, height max(1, slot−0.5), radius 0.5, centred in its slot — riff inset 2 / stack inset 4
    /// (§B4.3 under a 12 pt cell: riff 1 / stack 3). §B4.4: only where the slot is ≥ 4 is it the old 1 pt stroked outline instead.
    static let slotPad: CGFloat = 1, outlineStroke: CGFloat = 1, outlineRadius: CGFloat = 1.5, slotInsetTB: CGFloat = 0.4
    static let riffInset: CGFloat = 2, stackInset: CGFloat = 4, riffInsetNarrow: CGFloat = 1, stackInsetNarrow: CGFloat = 3, narrowCell: CGFloat = 12
    static let slotFallback: CGFloat = 4, barMinH: CGFloat = 1, barRadius: CGFloat = 0.5

    /// §5.4 / §13: the CC trace — line/hit-dot/playhead-dot alphas over white, dot sizes, samples per step.
    static let ccLineAlpha = 0.20, ccHitDotAlpha = 0.35, ccPlayheadDotAlpha = 0.55
    static let ccHitDot: CGFloat = 3, ccPlayheadDot: CGFloat = 4, ccSamplesPerStep = 8
    static let ccInk = EuclideousRGB(r: 0xF2, g: 0xF4, b: 0xF7)

    /// §2: the joined buttons' chrome — the tile fill/border (never dimmed), the track's far-corner radius.
    static let tileFill = EuclideousRGB(r: 0x20, g: 0x22, b: 0x26), tileBorder = EuclideousRGB(r: 0x2B, g: 0x2D, b: 0x33)
    static let trackCornerRadius: CGFloat = 6

    /// §B2.1 / RAIL §3.1 — the ONE copy of the two formulas every consumer derives from (2026-11-16 review B1: they were
    /// re-derived inline in `laneStripBandFrames` and the PLAY tile's chip view — the drift class this project keeps hitting).
    static func bandH(T: CGFloat) -> CGFloat { max(8, (T * headerRatio).rounded()) }
    /// A running part's full reserve, outer edge → cells: rail 1.5 + gap 1 + band hH + gap 1.
    static func partReserve(hH: CGFloat) -> CGFloat { railH + rowGap + hH + rowGap }
}

// MARK: - §1.4: the three band heights

struct LaneStripBandHeights: Equatable { var hH: CGFloat; var hC: CGFloat; var gap: CGFloat }
/// PLAY BUTTONS RAIL+NOTE §3.1: `hH = max(8, round(T × 0.2))`; a part's reserve (outer→inner) is rail 1.5 + gap 1 + band
/// hH + gap 1, scaled by its presence fraction `riffFrac`/`stackFrac` (1 = in, 0 = collapsed, the cells extend to that
/// edge; a toggle eases between them, §3.4). `hC = T − riffFrac·reserve − stackFrac·reserve`. (T 44, both on → hH 9, hC 19;
/// one on → hC 31.5; both off → hC 44.) The spec's §3.2 example uses T 41 — the built T is 44 (source wins), so hC = 19 ≥ 16.
func laneStripBandHeights(T: CGFloat, riffFrac: Double = 1, stackFrac: Double = 1, slim: Bool = false) -> LaneStripBandHeights {
    // LANE STRIP CLARITY §1.2: a slim lane's band is the flat 4 pt colour bar; the reserve formula (rail 1.5 + gap 1 +
    // band + gap 1) is unchanged, so the cells take what the shorter bands free (T 41 both on: hC 26; T 44: 29).
    let hH = slim ? LaneStripBandMetrics.slimBandH : LaneStripBandMetrics.bandH(T: T)
    let reserve = LaneStripBandMetrics.partReserve(hH: hH)               // §3.1 full per-part reserve
    let hC = max(0, T - CGFloat(riffFrac) * reserve - CGFloat(stackFrac) * reserve)
    return LaneStripBandHeights(hH: hH, hC: hC, gap: LaneStripBandMetrics.rowGap)
}

/// LANE STRIP CLARITY §1.1 — is the lane SLIM? `displayScale` is the page's scale-to-fit factor (1 at/above the
/// reference), so the test is the cell's ON-SCREEN width (Paul 2026-11-17: the laid-out width never shrinks — the page
/// scales instead).
func laneStripIsSlim(cellWidth: CGFloat, displayScale: CGFloat) -> Bool {
    cellWidth * max(0.05, displayScale) < LaneStripBandMetrics.slimCellW
}
/// §1.4 — a slim chip's opacity: 60 % at rest, 100 % sounding (no stroke either way).
func laneStripSlimChipOpacity(sounding: Bool) -> Double { sounding ? 1 : LaneStripBandMetrics.slimRestOpacity }

/// LANE STRIP CLARITY §3 — which footer chips carry a LABEL: the pass's first hit, a hit whose drawn rank set differs
/// from the hit before it in the pass, and the hit after an unpredicted slot (§3.2 — unpredicted counts as different from
/// everything; the unpredicted slot itself is the label-less #2B2D33 bar). `hitRankSets[i]` is what step i DRAWS — nil for
/// a rest, [] for an unpredicted hit, else the played-or-predicted ranks (§3.1). Sounding never moves a label (§3.4 — the
/// drawn set, not the note state, decides). Header chips and the PLAY tiles keep labels on every hit (§3.5/§3.6 — they
/// never call this).
func laneStripFooterLabelled(hitRankSets: [[Int]?]) -> [Bool] {
    var out = [Bool](repeating: false, count: hitRankSets.count)
    var prev: [Int]? = nil          // the previous HIT's drawn set; nil = none yet, or it was unpredicted
    var first = true
    for i in 0..<hitRankSets.count {
        guard let set = hitRankSets[i] else { continue }   // a rest: no chip, no label, no state change
        if set.isEmpty { prev = nil; continue }            // §3.2: unpredicted — label-less itself, the NEXT hit labels
        out[i] = first || prev == nil || set != prev!
        prev = set; first = false
    }
    return out
}

// MARK: - §8.1 / §1: the top-row frames (one pure function; every layout)

/// §8.1 — every frame of the lane card's top row in CONTENT-box-local coordinates (origin at the content box's
/// top-left). A 5-column grid PLAY RIFF (w) | bridge (g) | strip | bridge (g) | PLAY STACK (w); the strip holds a
/// header (hH), the cells (hC) and a footer (hH), 2 pt gaps between. Both buttons span the full height T; the header
/// bridge sits in the header row only (between PLAY RIFF and the header), the footer bridge in the footer row only
/// (between the footer and PLAY STACK) — the other two bridge slots are empty. The header/cells/footer share ONE
/// column layout (`euclidEvenBoxGeometry`, today's 2 pt cell gap). `stackNameWidth` is the measured width of "STACK"
/// at §2.2's name size (the caller measures it in the real font); `w = ceil(stackNameWidth + 8)` (§1.3), both buttons.
struct LaneStripFrames: Equatable {
    var topRow: CGRect
    var leadTile: CGRect        // PLAY RIFF (w × T)
    var trailTile: CGRect       // PLAY STACK (w × T)
    var headerBridge: CGRect    // g × hH, header row, between leadTile and the strip
    var footerBridge: CGRect    // g × hH, footer row, between the strip and trailTile
    var strip: CGRect           // the middle column, full height T
    var header: CGRect          // the header track (strip's header band)
    var cells: CGRect           // the cells band
    var footer: CGRect          // the footer track (strip's footer band)
    var columnXs: [CGFloat]     // each step's left edge WITHIN the strip (0-based, before strip.minX)
    var columnW: CGFloat
    var w: CGFloat, g: CGFloat, T: CGFloat, hH: CGFloat, hC: CGFloat, gap: CGFloat

    /// A step's cell rect (in content-local coords).
    func cell(_ i: Int) -> CGRect { slot(i, y: cells.minY, h: hC) }
    /// A step's header chip slot (the full header-band column).
    func headerSlot(_ i: Int) -> CGRect { slot(i, y: header.minY, h: hH) }
    /// A step's footer chip slot (the full footer-band column).
    func footerSlot(_ i: Int) -> CGRect { slot(i, y: footer.minY, h: hH) }
    private func slot(_ i: Int, y: CGFloat, h: CGFloat) -> CGRect {
        guard i >= 0 && i < columnXs.count else { return .zero }
        return CGRect(x: strip.minX + columnXs[i], y: y, width: columnW, height: h)
    }
}

func laneTopRowFrames(T: CGFloat, content: CGSize, g: CGFloat, stackNameWidth: CGFloat, steps: Int) -> LaneStripFrames {
    let b = laneStripBandHeights(T: T)
    let w = (stackNameWidth + 8).rounded(.up)                       // §1.3: "STACK" + 4 each side, rounded up
    let leadTile = CGRect(x: 0, y: 0, width: w, height: T)
    let trailTile = CGRect(x: max(w, content.width - w), y: 0, width: w, height: T)
    let stripMinX = leadTile.maxX + g
    let stripMaxX = trailTile.minX - g
    let stripW = max(1, stripMaxX - stripMinX)
    let railH = LaneStripBandMetrics.railH
    let strip = CGRect(x: stripMinX, y: 0, width: stripW, height: T)
    // PLAY BUTTONS RAIL+NOTE §3.1: the header band sits after the rail + gap; the cells after the full reserve; the footer a reserve up from the bottom.
    let headerY = railH + b.gap, cellsY = LaneStripBandMetrics.partReserve(hH: b.hH), footerY = T - railH - b.gap - b.hH
    let header = CGRect(x: stripMinX, y: headerY, width: stripW, height: b.hH)
    let cells = CGRect(x: stripMinX, y: cellsY, width: stripW, height: b.hC)
    let footer = CGRect(x: stripMinX, y: footerY, width: stripW, height: b.hH)
    let headerBridge = CGRect(x: leadTile.maxX, y: headerY, width: g, height: b.hH)
    let footerBridge = CGRect(x: stripMaxX, y: footerY, width: g, height: b.hH)
    let geo = euclidEvenBoxGeometry(n: max(1, steps), g: 4, usableWidth: stripW)   // §1.6: today's even column layout (2 pt gap)
    return LaneStripFrames(topRow: CGRect(x: 0, y: 0, width: content.width, height: T),
                           leadTile: leadTile, trailTile: trailTile, headerBridge: headerBridge, footerBridge: footerBridge,
                           strip: strip, header: header, cells: cells, footer: footer,
                           columnXs: geo.xs, columnW: geo.stepW, w: w, g: g, T: T, hH: b.hH, hC: b.hC, gap: b.gap)
}

// MARK: - §1.6: the per-step band slots (built once per frame from the columns the strip already lays out)

/// The three bands' per-step frames in strip-local coordinates (origin at the strip's top-left), from the SAME column
/// xs/width the strip's cells use (so a header or footer slot sits exactly above/below its cell). `xs[i]` is step i's left
/// edge; `columnW` its width; `T` the strip height.
struct LaneStripBandFrames: Equatable {
    var bands: LaneStripBandHeights
    var cells: [CGRect]        // the cells band (y cellsY, height hC)
    var header: [CGRect]       // the riff header chip slots (y headerY, height hH)
    var footer: [CGRect]       // the stack footer chip slots (y footerY, height hH)
    /// PLAY BUTTONS RAIL+NOTE §3: each part's presence 0…1 (the painter fades its band/chips by this and skips a 0 part);
    /// the rail height; and the bands' y positions (also the rail's y and the §4 note-chip height reference).
    var riffFrac: Double = 1, stackFrac: Double = 1
    var railH: CGFloat = LaneStripBandMetrics.railH
    var cellsY: CGFloat = 0, headerY: CGFloat = 0, footerY: CGFloat = 0
    /// LANE STRIP CLARITY §1: the lane is SLIM — the bands are 4 pt colour bars (no labels, no strokes).
    var slim: Bool = false
}
/// PLAY BUTTONS RAIL+NOTE §3.1/§3.3: the bands with each part's reserve scaled by its fraction. A part at 0 reserves nothing
/// (cells extend to that edge, no band drawn); at 1 the full rail 1.5 + gap 1 + band hH + gap 1. The header/footer sit at a
/// FIXED spot (rail + gap in from their edge) and are faded by the painter — the cells' own edge slides by `frac·reserve`.
func laneStripBandFrames(xs: [CGFloat], columnW: CGFloat, T: CGFloat, riffFrac: Double = 1, stackFrac: Double = 1, slim: Bool = false) -> LaneStripBandFrames {
    let b = laneStripBandHeights(T: T, riffFrac: riffFrac, stackFrac: stackFrac, slim: slim)   // 2026-11-16 review B1: the ONE formula (it was re-derived inline here)
    let railH = LaneStripBandMetrics.railH
    let cellsY = CGFloat(riffFrac) * LaneStripBandMetrics.partReserve(hH: b.hH)
    let headerY = railH + b.gap, footerY = T - railH - b.gap - b.hH
    return LaneStripBandFrames(bands: b,
        cells: xs.map { CGRect(x: $0, y: cellsY, width: columnW, height: b.hC) },
        header: xs.map { CGRect(x: $0, y: headerY, width: columnW, height: b.hH) },
        footer: xs.map { CGRect(x: $0, y: footerY, width: columnW, height: b.hH) },
        riffFrac: riffFrac, stackFrac: stackFrac, railH: railH, cellsY: cellsY, headerY: headerY, footerY: footerY, slim: slim)
}

/// §B2.2: the chip is EXACTLY its cell's x/width at the band's full height — no shrink, no 30-cap.
func laneStripChipFrame(slot: CGRect) -> CGRect { slot }
/// §B2.3: the chip label's point size — a flat 7 pt heavy (was 10, and 9 over 12 steps).
func laneStripChipLabelSize(steps: Int) -> CGFloat { LaneStripBandMetrics.chipLabel }
/// §B2.3: a label's drawn width (heavy monospaced: count · advance · size); hidden when the chip is narrower than this + 2.
func laneStripChipLabelFits(_ label: String, chipWidth: CGFloat, size: CGFloat) -> Bool {
    chipWidth >= CGFloat(label.count) * LaneStripBandMetrics.chipLabelAdvance * size + 2
}

// MARK: - LANE STRIP CLARITY (2026-11-17) §2: the sounding chip's strokes

/// §2.2/§2.3 — does a sounding chip of this height carry STACK GREY 2.4's second (#0D0F14) stroke? Under `inkStrokeMinH`
/// (the 9 pt bands), only the single white stroke draws, so nothing dark sits on the digit's cap band.
func laneStripSoundStrokeHasInk(chipHeight: CGFloat) -> Bool { chipHeight >= LaneStripBandMetrics.inkStrokeMinH }

/// §2.4 — the chip label's cap band (top/bottom y, chip-local) for a centred `size`-pt heavy-monospaced digit, and the
/// clear band the stroke layout leaves. The cap must sit WHOLLY inside the clear band at every layout (a test pins it).
func laneStripChipCapBand(chipHeight: CGFloat, labelSize: CGFloat) -> (capTop: CGFloat, capBottom: CGFloat, clearTop: CGFloat, clearBottom: CGFloat) {
    let cap = labelSize * LaneStripBandMetrics.chipLabelCapRatio
    let capTop = (chipHeight - cap) / 2
    let hasInk = laneStripSoundStrokeHasInk(chipHeight: chipHeight)
    // single stroke: inset 0.5, 1 pt wide → occupies y 0…1 and h−1…h; two strokes: the ink at inset 1.5 → y 1…2 and h−2…h−1.
    let strokeDepth: CGFloat = hasInk ? 2 : 1
    return (capTop, capTop + cap, strokeDepth, chipHeight - strokeDepth)
}

/// STACK GREY §2.3: the footer chip's segments for a step's played ranks across a frame of `frameWidth` — one per voice
/// (ascending `ranks`, lowest on the left, `gap` between), returned as (x offset from the frame's left, width, rank).
/// A split segment under `minSeg` wide ⇒ a single segment at the LOWEST rank spanning the whole frame (today's look).
func laneStripFooterSegments(frameWidth: CGFloat, ranks: [Int], gap: CGFloat = 1, minSeg: CGFloat = 4) -> [(x: CGFloat, width: CGFloat, rank: Int)] {
    guard let low = ranks.first, frameWidth > 1 else { return [] }
    let k = ranks.count
    if k == 1 { return [(0, frameWidth, low)] }
    let segW = (frameWidth - CGFloat(k - 1) * gap) / CGFloat(k)
    if segW < minSeg { return [(0, frameWidth, low)] }                   // §2.3 fallback: one chip at the lowest rank
    return ranks.enumerated().map { (CGFloat($0.offset) * (segW + gap), segW, $0.element) }
}

// MARK: - STACK RANKS GREY ferry (2026-11-15) §1: the neutral grey rank ramp
// (replaces §8.2's lane-hued `stackChipColour` — the stack now reads as grey on every lane, so lighter = higher is the
// riff map's shared language and lane colour stays the lane's identity. Riff chips/bars keep the riff map.)

/// §9: tunable on device (change none in THIS ferry). The ramp's OKLCH lightness floor and span.
enum StackRankTuning { static let lightnessFloor = 0.46, lightnessRange = 0.46 }   // §1.1: L 0.46 → 0.92 over the 8 ranks

/// §1.2: the WCAG 2.x relative luminance of an sRGB colour (grey ⇒ ≈ the channel's linear value).
private func stackRankLuminance(_ c: EuclideousRGB) -> Double {
    func lin(_ v: Int) -> Double { let s = Double(v) / 255; return s <= 0.04045 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
    return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
}
/// §1.2: the WCAG contrast ratio between two colours (≥ 1).
func euclideousWCAGContrast(_ a: EuclideousRGB, _ b: EuclideousRGB) -> Double {
    let la = stackRankLuminance(a), lb = stackRankLuminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
}

/// How many OKLCH → sRGB conversions the grey rank-ramp table cost — 8, once; a test reads it (it must never grow).
private(set) var stackRankConversionCount = 0
/// §1.1/§1.2: the 8-entry ramp — a neutral grey (chroma 0, hue 0) at `L = 0.46 + (rank − 1) × 0.46 ÷ 7`, the SAME for every
/// lane, plus the ink (#0D0F14 or #F2F4F7) that has the higher WCAG contrast on it. Built once, the riff map's conversion.
private let stackRankTable: [(colour: EuclideousRGB, ink: EuclideousRGB)] = {
    let white = EuclideousRGB(r: 0xF2, g: 0xF4, b: 0xF7), ink = EuclideousRGB(r: 0x0D, g: 0x0F, b: 0x14)
    var t: [(colour: EuclideousRGB, ink: EuclideousRGB)] = []; t.reserveCapacity(8)
    for rank in 1...8 {
        stackRankConversionCount += 1
        let L = StackRankTuning.lightnessFloor + Double(rank - 1) * StackRankTuning.lightnessRange / 7
        let c = euclideousRGBFromOKLab(L: L, a: 0, b: 0)
        t.append((c, euclideousWCAGContrast(c, white) >= euclideousWCAGContrast(c, ink) ? white : ink))
    }
    return t
}()
/// LIGHT MODE PASS 1 (2026-12-13) §6.4, §12 tunable: the ramp on a light ground — L 0.36 → 0.82, dark to light by rank as in dark mode.
enum StackRankLightTuning { static let lightnessFloor = 0.36, lightnessRange = 0.46 }
private let stackRankLightTable: [EuclideousRGB] = (1...8).map {
    euclideousRGBFromOKLab(L: StackRankLightTuning.lightnessFloor + Double($0 - 1) * StackRankLightTuning.lightnessRange / 7, a: 0, b: 0)
}
/// §6.4: the light appearance's grey for a rank (the partner of `stackRankColour`). `stackRankInk`'s rule is unchanged.
func stackRankLightColour(rank: Int) -> EuclideousRGB { stackRankLightTable[max(1, min(8, rank)) - 1] }
/// §1.1: the stack footer chip's / stack rank bar's colour for a rank (1…8) — a neutral grey, dark at 1 to light at 8, the
/// SAME for every lane. A table read, never a conversion.
func stackRankColour(rank: Int) -> EuclideousRGB { stackRankTable[max(1, min(8, rank)) - 1].colour }
/// COMPACT+STRIP STYLE §4.4 (2026-11-26): the stack chip number ink is now a FIXED split by rank band — #16171A on the
/// light ranks 5–8, #E4E6EA on the dark ranks 1–4 (was the per-rank WCAG pick from `stackRankTable`, kept for reference).
func stackRankInk(rank: Int) -> EuclideousRGB {
    let r = max(1, min(8, rank))
    return r >= 5 ? EuclideousRGB(r: 0x16, g: 0x17, b: 0x1A) : EuclideousRGB(r: 0xE4, g: 0xE6, b: 0xEA)
}

// MARK: - §8.3 / §4.3–4.5: a rank's outline (or fallback bar) inside a hit cell

enum LaneStripPart: Equatable { case riff, stack }
/// The mark for a sounding rank in a hit cell: a 1 pt stroked outline, or — where the slot is under `slotFallback` (it
/// is, at T 44) — a filled 1 pt bar (`filled`). The painter strokes an outline / fills a bar; the colour comes from the
/// part (`riffMapColour` for riff, `stackRankColour` for stack).
struct LaneRankMark: Equatable { var rect: CGRect; var filled: Bool }
func rankSlotRect(cell: CGRect, hC: CGFloat, rank: Int, part: LaneStripPart) -> LaneRankMark {
    typealias M = LaneStripBandMetrics
    let r = max(1, min(8, rank))
    let slot = (hC - M.slotPad - (M.slotPad + M.bottomBarH)) / 8        // §B4.1: (hC − 1 − 4) ÷ 8
    let slotTop = cell.minY + M.slotPad + CGFloat(8 - r) * slot          // rank 1 at the bottom, rank 8 at the top
    let narrow = cell.width < M.narrowCell                               // §B4.3
    let sideInset = part == .riff ? (narrow ? M.riffInsetNarrow : M.riffInset) : (narrow ? M.stackInsetNarrow : M.stackInset)
    let x = cell.minX + sideInset, width = max(0, cell.width - 2 * sideInset)
    if slot < M.slotFallback {                                           // §B4.2/§B4.4: a filled bar (the outline is only for slot ≥ 4)
        let barH = max(M.barMinH, slot - 0.5)
        return LaneRankMark(rect: CGRect(x: x, y: slotTop + (slot - barH) / 2, width: width, height: barH), filled: true)
    }
    return LaneRankMark(rect: CGRect(x: x, y: slotTop + M.slotInsetTB, width: width, height: max(0, slot - 2 * M.slotInsetTB)), filled: false)
}

// MARK: - §8.6 / §4.2: a cell's look

/// §4.2 / LANE STRIP CLARITY §5: the fill a cell takes. A hit fills the opaque `stripHitColour(lane, atPlayhead:)` —
/// one OKLCH lightness on every lane (the painter looks the colour up by its lane); a step uses the flat #22242A
/// (#3A3D44 at the playhead, as built). Nothing glows.
enum LaneCellFill: Equatable { case step, playheadStep, hit(atPlayhead: Bool) }
struct LaneCellLook: Equatable { var fill: LaneCellFill; var bar: Bool }
func stripCellLook(isHit: Bool, isPlayhead: Bool) -> LaneCellLook {
    if isHit { return LaneCellLook(fill: .hit(atPlayhead: isPlayhead), bar: true) }
    return LaneCellLook(fill: isPlayhead ? .playheadStep : .step, bar: false)
}

// MARK: - LANE STRIP CLARITY §4: resting rank marks (every hit cell shows the rank it will play)

/// §10 tunables: the resting bar's opacity and the sounding bar's colour (#F2F4F7 = `soundStroke`).
enum LaneRankBarTuning { static let restOpacity = 0.5 }

/// §4.1/§4.3 — the stack ranks a hit cell's bars draw: what was PLAYED this pass if anything, else the prediction
/// (empty = unpredicted ⇒ no bars until it plays).
func laneStripRestingStackRanks(played: [Int], predicted: [Int]) -> [Int] { played.isEmpty ? predicted : played }

/// §4.4 — while BOTH parts sound the same rank, ONE white bar at the riff's width: the stack's own white bar folds away.
func laneStripStackBarFoldsIntoRiff(rank: Int, riffRank: Int?, riffSounding: Bool) -> Bool {
    riffSounding && riffRank == rank
}

/// LANE STRIP CLARITY §6.1 — the playhead tick's rect inside a cell (the painter clips it to the cell's rounded shape).
func laneStripTickRect(cell: CGRect) -> CGRect {
    CGRect(x: cell.minX, y: cell.minY, width: cell.width, height: LaneStripBandMetrics.tickH)
}

/// §1.7 / §4.2: the step the rhythm sweep is on now (the playhead cell), from the strip's raw tick; nil while stopped.
func euclideousStripPlayheadStep(raw: Double, n: Int, dir: EuclidDir) -> Int? {
    guard n > 0 else { return nil }
    var s = Int(euclidCometPos(raw, n: n, dir: dir).rounded(.down))   // the continuous 0…n screen position, floored to a step
    if s < 0 { s = 0 }; if s >= n { s = n - 1 }
    return s
}

// MARK: - §8 / §5.1: the CC source emitter

/// §5.1: the first emitter in A–D (0…3) order that this lane's riff OR stack routes to (`routed`, the OR of the two
/// resolved output masks) and that has CC on (`ccOn`, bit o = `emitterCCs[o].on`). nil ⇒ no trace. The output-muted /
/// stopped suppression (§5.6) is applied where the trace is drawn, not here.
func laneCCSourceEmitter(routed: UInt8, ccOn: UInt8) -> Int? {
    for o in 0..<4 where (routed >> UInt8(o)) & 1 != 0 && (ccOn >> UInt8(o)) & 1 != 0 { return o }
    return nil
}

// MARK: - §8.5 / §5: the CC trace across the cells

/// §5.3: the emitter's CC output (from the SAME `emitterCCTrace` the CC tab draws — no second derivation) mapped onto the
/// strip's step axis. x: step k at cell k's left edge, `samplesPerStep` samples a step; y: value 127 at the cells' top,
/// 0 just above the bottom bar. The emitter's output is bar-periodic (`points`/`dots` over `barBeats`); a step's time is
/// read at its phase in the bar (the pass is taken to start on a bar line — exact when it does; a flagged approximation
/// otherwise). `value(atBeat:)` is `emitterCCTraceValue` passed in, so the mapping stays Foundation-only and testable.
struct LaneCCStripTrace: Equatable { var line: [CGPoint]; var dots: [CGPoint]; var playhead: CGPoint? }
func laneCCStripTrace(dots rawDots: [CGPoint], sub: Double, barBeats: Double, cellXs: [CGFloat], columnW: CGFloat,
                      cellsRect: CGRect, bottomBarH: CGFloat, samplesPerStep: Int, dir: EuclidDir = .fwd,
                      playheadStepFloat: Double? = nil, playheadValue: Double? = nil, value: (Double) -> Double?) -> LaneCCStripTrace {
    let n = cellXs.count
    guard n > 0, sub > 0, barBeats > 0 else { return LaneCCStripTrace(line: [], dots: [], playhead: nil) }
    let pitch: CGFloat = n > 1 ? cellXs[1] - cellXs[0] : columnW
    func x(_ stepFloat: Double) -> CGFloat {
        let k = max(0, min(n - 1, Int(stepFloat.rounded(.down))))
        let x0 = cellXs[k], x1 = k + 1 < n ? cellXs[k + 1] : cellXs[k] + pitch
        return x0 + CGFloat(stepFloat - Double(k)) * (x1 - x0)
    }
    func y(_ v: Double) -> CGFloat { cellsRect.minY + (1 - CGFloat(max(0, min(127, v)) / 127)) * max(0, cellsRect.height - bottomBarH) }
    func phase(_ bp: Double) -> Double { let r = bp.truncatingRemainder(dividingBy: barBeats); return r < 0 ? r + barBeats : r }
    // CC DIRECTION (2026-11-12): the value at raw walk position r is plotted at the CELL the playhead is at there
    // (`euclidCometPos`), so the curve runs WITH the direction-aware playhead — reversed for BKW, bouncing for ping-pong
    // over the full `cycleLen`. FWD (euclidCometPos(r,.fwd)=r, cycleLen=n) is byte-identical to the old forward map.
    let cycleLen = euclidCycleLen(dir, n: n)
    var line: [CGPoint] = []
    let total = cycleLen * max(1, samplesPerStep)
    for i in 0...total {
        let r = Double(i) / Double(max(1, samplesPerStep))
        if let v = value(phase(r * sub)) { line.append(CGPoint(x: x(euclidCometPos(r, n: n, dir: dir)), y: y(v))) }
    }
    var dots: [CGPoint] = []
    for d in rawDots {
        let bp = Double(d.x)
        guard bp >= 0, bp < Double(cycleLen) * sub + 1e-9 else { continue }   // a hit inside the shown pass (both legs for ping-pong)
        dots.append(CGPoint(x: x(euclidCometPos(bp / sub, n: n, dir: dir)), y: y(Double(d.y))))
    }
    var playhead: CGPoint? = nil
    if let sf = playheadStepFloat, let pv = playheadValue { playhead = CGPoint(x: x(max(0, min(Double(n), sf))), y: y(pv)) }   // §5.4: the current sweep x and value
    return LaneCCStripTrace(line: line, dots: dots, playhead: playhead)
}

// MARK: - §3.3 / §3.4 / §4.4 / §4.6: the sounding held sets (fed from the note feed, mapped to steps by onset)

/// What sounds in one frame, per step. §4.6: a note "enters the set of the hit cell where it started" — `stepOf`
/// maps a note's onset beat to its step (the same sweep that places the playhead, so a display can't disagree with the
/// engine). The riff part rings/outlines at the step's own written rank (`riffRing`); the stack part carries its
/// authored rank (`stackChip` = the lowest played here for the footer label; `stackOutline` = the ranks sounding now,
/// one per voice). A note counts only once it reached an emitter (`outs != 0`, the lamp's gate).
struct LaneStripSounding: Equatable {
    var riffRing: [Bool]        // per step: a riff note that started here is sounding (header ring + the cell's riff outline)
    var stackChip: [Int?]       // per step: the lowest stack rank played here in the current pass (the footer chip's fallback label), nil = none
    var stackChipRanks: [[Int]] // STACK GREY §2.3: per step, ALL stack ranks played here this pass (ascending) — one footer segment per voice
    var stackRing: [Bool]       // per step: a stack note that started here is sounding (footer ring)
    var stackOutline: [[Int]]   // per step: the stack ranks sounding now (the cell's stack outlines, one per voice)
}
/// §B1.1: the step a NOTE whose sweep position is `raw` belongs to — the NEAREST step (round), not the floored
/// playhead cell, so a note struck at a step's leading edge lands on that step and not the one before it (the
/// amendment-1 slot bug: the footer used `euclideousStripPlayheadStep`'s `.rounded(.down)`, one step early).
/// STRIP ACCURACY (Paul 2026-12-10): rounded in TIME (ticks), wrapped over the cycle, then shown in the box the sweep draws that tick in —
/// `laneStripHitCell` with half a step of slack, so a note and the playhead name the same box. The old rule rounded the SCREEN position and
/// clamped: (a) a pass's first note, its onset sample-truncated a hair before the lap line, rounded to n and was clamped onto the LAST step;
/// (b) BKW / PING-PONG's return leg mirror the screen, so a note on its tick rounded one box past the playhead's. FWD mid-pass is unchanged.
func euclideousStripNoteStep(raw: Double, n: Int, dir: EuclidDir) -> Int? {
    guard n > 0 else { return nil }
    let s = laneStripHitCell(raw: raw, n: n, dir: dir, slack: 0.5)
    return s >= 0 ? s : nil
}

/// §B1.1 / §B1.3: snap a note's step to the authored HIT step whose cell lights for it — the nearest hit step,
/// ties to the earlier one. A late note (long gate, TIE, a ratchet strike, a delayed / held pool) reaches a step
/// after its hit's; snapping keeps its chip and rank mark in the hit's own slot. `hitSteps` must be ascending.
func laneStripSnapToHitStep(_ raw: Int, hitSteps: [Int]) -> Int {
    guard let first = hitSteps.first else { return raw }
    var best = first, bestD = abs(first - raw)
    for s in hitSteps.dropFirst() { let d = abs(s - raw); if d < bestD { best = s; bestD = d } }   // strict `<` keeps the earlier hit on a tie
    return best
}

func laneStripSounding(riffHeld: [NoteRollNote], stackHeld: [NoteRollNote], n: Int, now: Double, passBeats: Double, stepOf: (Double) -> Int, hitSteps: [Int], stackSteps: [Int]? = nil) -> LaneStripSounding {
    var riffRing = [Bool](repeating: false, count: max(0, n))
    var stackChip = [Int?](repeating: nil, count: max(0, n))
    var stackChipRanks = [[Int]](repeating: [], count: max(0, n))
    var stackRing = [Bool](repeating: false, count: max(0, n))
    var stackOutline = [[Int]](repeating: [], count: max(0, n))
    // §B1: everything is indexed by the hit's own step — the rounded sweep step snapped to the nearest authored hit.
    func hitStep(_ onBeat: Double) -> Int { laneStripSnapToHitStep(stepOf(onBeat), hitSteps: hitSteps) }
    // STACK WHEN ferry (§6.1): with GAP on a stack note can sound on a non-hit step, so it snaps to its OWN step (the caller passes every step), not the nearest authored hit.
    func stackStep(_ onBeat: Double) -> Int { laneStripSnapToHitStep(stepOf(onBeat), hitSteps: stackSteps ?? hitSteps) }
    for note in riffHeld where note.outs != 0 && note.onBeat <= now && euclideousMixNoteSounds(note, at: now) {
        let s = hitStep(note.onBeat)
        if s >= 0 && s < n { riffRing[s] = true }
    }
    for note in stackHeld where note.outs != 0 && note.onBeat <= now {
        let sounding = euclideousMixNoteSounds(note, at: now)
        guard sounding || note.onBeat >= now - passBeats else { continue }   // §3.3: a played hit keeps its chip for the rest of the pass
        let s = stackStep(note.onBeat); let r = Int(note.rank)
        guard s >= 0 && s < n, r >= 1 && r <= 8 else { continue }
        if stackChip[s] == nil || r < stackChip[s]! { stackChip[s] = r }
        if !stackChipRanks[s].contains(r) { stackChipRanks[s].append(r) }   // §2.3: every rank played here this pass (sorted below)
        if sounding {
            stackRing[s] = true
            if !stackOutline[s].contains(r) { stackOutline[s].append(r) }
        }
    }
    for s in 0..<stackChipRanks.count { stackChipRanks[s].sort() }           // §2.3: lowest rank on the left
    return LaneStripSounding(riffRing: riffRing, stackChip: stackChip, stackChipRanks: stackChipRanks, stackRing: stackRing, stackOutline: stackOutline)
}

// MARK: - RIFF GRID STACK DOTS (ferry 2026-11-16): a grey dot per sounding stack note on the riff grid, in the cell of (the lane's riff column at the START hit, the rank the stack played)

/// §8 tunables (named so device can change them). The dot FILL is `StackRankPalette.colour(rank)` (the grey ramp the stack-grey ferry built — NOT rebuilt here); the ring is #0D0F14 at `ringOpacity`.
enum RiffStackDotTuning {
    static let size: CGFloat = 3              // §2: the dot diameter
    static let ringWidth: CGFloat = 0.5       // §2: the dark ring
    static let ringOpacity: Double = 0.7      // §2: #0D0F14 @ 70 %
    static let cornerInsetX: CGFloat = 1.5    // §3: inset in from the cell's top-right corner (device-owed)
    static let cornerInsetY: CGFloat = 1.5
    static let laneStepX: CGFloat = 4         // §3: right-to-left step per lane when several lanes' dots share one cell (lane 1 rightmost)
    static let fadeSeconds: Double = 0.160    // §4: ease-out fade on note-off; 0 = a hard cut
}

/// One dot: the LANE (for the right-to-left, lane-order placement — not the colour, which is the RANK's grey), the grid cell (`column` 0-based, `rank` 1…8), and the `opacity` (1 while sounding, easing to 0 over the fade after note-off).
struct EuclideousRiffStackDot: Equatable {
    var lane: Int
    var column: Int   // 0-based grid column (ready for EuclideousRiffPanelLayout.cellFrame)
    var rank: Int     // 1…8
    var opacity: Double
}

/// §4 — the ease-out curve for the note-off fade: `age` 0…1 across the window → opacity 1…0, decelerating as it reaches 0 (ease-out).
@inline(__always) func euclideousRiffStackDotFade(_ age: Double) -> Double {
    let u = 1 - max(0, min(1, age))
    return u * u
}

/// §1 / §4 — the sounding stack dots for ONE lane, from the SAME held→step mapping the lane strip's stack outlines use (`laneStripSnapToHitStep(stepOf(onBeat))`, §1.6) plus the strip's own per-hit column
/// (`EuclideousStripHit.column`, 1-based). The feed carries no column, so the column is READ from the hit the note started on — never re-derived from a second clock. A note contributes while it sounds (opacity 1)
/// and for `fadeSeconds` after its note-off (ease-out to 0); `secPerBeat` converts the beat-domain `endBeat` to the wall-clock fade (0 ⇒ a hard cut). Allocation is one out array. `hits` / `hitSteps` are the strip
/// plan's for the leg the sweep is on; `now` the live beat; the caller has already dropped a lane whose stack is off / muted / solo-silenced (§5).
func euclideousRiffStackDots(lane: Int, stackHeld: [NoteRollNote], hits: [EuclideousStripHit], stepOf: (Double) -> Int, hitSteps: [Int], now: Double, fadeSeconds: Double, secPerBeat: Double, columns: Int = 8) -> [EuclideousRiffStackDot] {
    guard !hits.isEmpty else { return [] }
    let fadeBeats = secPerBeat > 0 ? fadeSeconds / secPerBeat : 0
    var out: [EuclideousRiffStackDot] = []
    for n in stackHeld where n.outs != 0 && n.onBeat <= now {   // §5: a note routed nowhere (`outs == 0`) lights nothing
        let opacity: Double
        if euclideousMixNoteSounds(n, at: now) { opacity = 1 }                 // still held / within gate
        else if let end = n.endBeat, end <= now, fadeBeats > 0 {               // §4: fading out after note-off
            let age = (now - end) / fadeBeats
            if age >= 1 { continue }
            opacity = euclideousRiffStackDotFade(age)
        } else { continue }                                                    // ended with a hard cut, or not yet / no longer drawn
        let r = Int(n.rank)
        guard r >= 1 && r <= 8 else { continue }
        let s = laneStripSnapToHitStep(stepOf(n.onBeat), hitSteps: hitSteps)   // §1.2/§4.6: the hit CELL the note started in (onset → step, snapped to the nearest authored hit)
        guard s >= 0 && s < hits.count, let col1 = hits[s].column, col1 >= 1 && col1 <= columns else { continue }   // POLY grids are 16 columns
        out.append(EuclideousRiffStackDot(lane: lane, column: col1 - 1, rank: r, opacity: opacity))   // §1.3: EuclideousStripHit.column is 1-based; the grid cell is 0-based
    }
    return out
}

// MARK: - PLAY BUTTONS RAIL+NOTE (2026-11-16) §4: the note the button shows in place of PLAY

/// §4.3: the chip of a part's MOST RECENT note-on hit. The riff tile draws `chip` (the header chip — riff-map fill + its
/// column label); the stack tile draws `ranks` (the footer split, one grey segment per voice). `sounding` is whether that
/// note-on is still sounding (§4.4: 100 % + strokes; else held at 78 %, no strokes). Built from the SAME onset → hit-step
/// mapping the lane strip's sounding sets use (`laneStripSnapToHitStep(stepOf(onBeat))`), so the tile can't disagree with
/// the strip. nil ⇒ no note-on has reached an emitter (§4.6: the word PLAY shows).
struct EuclideousPartNoteChip: Equatable {
    var chip: EuclideousStripChip?   // the riff header chip of the hit the newest note-on belongs to (nil when the hit has none)
    var ranks: [Int]                 // the stack ranks on that hit (ascending; the footer split)
    var sounding: Bool               // the newest note-on is still sounding
}
func euclideousPartNoteChip(held: [NoteRollNote], hits: [EuclideousStripHit], stepOf: (Double) -> Int, hitSteps: [Int], now: Double) -> EuclideousPartNoteChip? {
    var newest: NoteRollNote? = nil
    for n in held where n.outs != 0 && n.onBeat <= now {                    // §4.5: several sounding ⇒ the newest note-on
        if newest == nil || n.onBeat > newest!.onBeat { newest = n }
    }
    guard let newest else { return nil }                                    // §4.6: no note-on reached an emitter ⇒ PLAY
    let step = laneStripSnapToHitStep(stepOf(newest.onBeat), hitSteps: hitSteps)
    guard step >= 0 && step < hits.count else { return nil }
    var ranks: [Int] = []
    for n in held where n.outs != 0 && n.onBeat <= now {                    // §4.3: every held voice on THIS hit's step (the chord) — the footer split
        guard laneStripSnapToHitStep(stepOf(n.onBeat), hitSteps: hitSteps) == step else { continue }
        let r = Int(n.rank); if r >= 1 && r <= 8 && !ranks.contains(r) { ranks.append(r) }
    }
    ranks.sort()
    return EuclideousPartNoteChip(chip: hits[step].chip, ranks: ranks, sounding: euclideousMixNoteSounds(newest, at: now))
}

// MARK: - DRUM PITCH READOUTS (2026-12-04) — the play-button chip on a DRUM lane

/// The play-button chip a DRUM lane shows in place of the word PLAY — the SAME `laneStripDrawChip` the riff tile uses, but
/// TRAVEL-COLOURED: a GM pitch number on the lane's own tint, brightened by the strike envelope (comet afterglow). `fill`
/// already carries the brightness (it is lifted toward the lane token as the strike fades in, NOT applied as opacity — opacity
/// would fade the number too, see `euclideousDrumPlayChipFill`); `sounding` adds the free white sound-stroke. nil ⇒ the part
/// is off / stopped / nothing has sounded ⇒ the word PLAY (the melodic §4.6 fallback).
struct EuclideousDrumPlayChip: Equatable {
    var label: String
    var fill: EuclideousRGB
    var sounding: Bool
}

/// The live pitch a drum part last emitted: the newest `NoteRollNote` routed to an emitter (`outs != 0` ⇒ a VARIATION-dropped /
/// silent hit is skipped) on this part's drum (`secondDrum == isNotes`), not in the future (`onBeat <= now`). `.pitch` already
/// carries the ALT NOTE override and SWAP/LAYER, so it is the note that actually sounded. nil ⇒ nothing has sounded on this drum.
func euclideousDrumPlayPitch(held: [NoteRollNote], secondDrum: Bool, now: Double) -> UInt8? {
    var newest: NoteRollNote? = nil
    for n in held where n.outs != 0 && n.secondDrum == secondDrum && n.onBeat <= now {
        if newest == nil || n.onBeat > newest!.onBeat { newest = n }
    }
    return newest?.pitch
}

/// The travel-coloured fill for a drum play chip: the lane token mixed OVER the resting tile fill #25272C by the strike
/// envelope `f` (0 = idle floor, 1 = full lane colour on a fresh strike), floor 0.55 so the dark ink stays legible even at
/// idle. Brightness lives in the fill, never in opacity (`laneStripDrawChip` fades label + fill by `opacity`).
func euclideousDrumPlayChipFill(lane: Int, f: Double) -> EuclideousRGB {
    let token = euclideousLaneTokens[((lane % 4) + 4) % 4]
    let rest = EuclideousRGB(r: 0x25, g: 0x27, b: 0x2C)   // §tileRestFillHex
    return euclideousMixOKLCH(rest, token, t: 0.55 + 0.45 * max(0, min(1, f)))
}

/// §5: the stack ranks the NOTES layer is PREDICTED to play on each hit — the engine's OWN `euclideousNotesHitPitches`
/// (fuzz-proven against the Router's notes body) mapped to pool ranks by `euclideousPoolRankOf` (the Router's own stamp), so
/// an upcoming predicted chip and the played chip (which reads a note record's stamped rank) agree as a hit transitions.
/// MONO only — a POLY lane (`poly != nil`) returns empty (⇒ the §5.1 #2B2D33 placeholder). Empty for a hit = predicted silent
/// (left out by WHEN or FIRST / empty pool). `columns`: whose riff the lane reads, for the hits before (its own walk unless it borrows). `pool` is the live pitch pool ascending; `isRestHit` per hit is the riff
/// column's written-rest state (MONO: `ranks[col−1] < 1`). Known limit (shared with the whole strip): `pool` is the GLOBAL
/// pool, so a lane with its own sources predicts against the global pool.
func euclideousStripStackRanks(line: EuclidLine, pool: [Int], cfg: EuclideousWalkLaneConfig?, hits: [EuclideousStripHit], lapStartTick: Int64?, lane: Int, ranks: [Int], poly: PolyRiffSnap?, columns: EuclideousNotesColumns = EuclideousNotesColumns()) -> [[Int]] {
    var out = [[Int]](repeating: [], count: hits.count)
    guard poly == nil, euclideousNotesLayerIsOn(line), !pool.isEmpty, let cfg, let lapStartTick else { return out }
    let oct = max(-2, min(2, line.octaveResolved))
    let slice = pool.map { (note: $0, vel: UInt8(100)) }[...]
    var memo = EuclideousKeptMemo()
    for i in 0..<hits.count {
        let h = hits[i]
        guard h.kind != .rhythmRest, h.tick >= 0 else { continue }
        let isRestHit: Bool = { guard let col = h.column, col >= 1, col - 1 < ranks.count else { return true }; return ranks[col - 1] < 1 }()
        let pitches = euclideousNotesHitPitches(line: line, pool: pool, cfg: cfg, tick: lapStartTick + Int64(h.tick), lane: lane, oct: oct, isRestHit: isRestHit, ranks: ranks, poly: nil, columns: columns, memo: &memo)
        var rs: [Int] = []
        for p in pitches { let r = Int(euclideousPoolRankOf(slice, note: p)); if r >= 1 && r <= 8 && !rs.contains(r) { rs.append(r) } }
        out[i] = rs.sorted()
    }
    return out
}

// MARK: - STRIP OUTPUT (Paul 2026-12-09): a DRUM lane's strip shows what was SENT, not a plan

/// What the DRUM and KIT parts actually sent at each step of the pass on show, read from the note feed (after CHANCE, VARIATION, solo,
/// the MUTE tab, the flood limit and every ratchet — the feed records only what an output took). The fill is NOT here: it stays the
/// user's selection (the rhythm pattern). Per step: the pitch of the hit's own strike (nil = nothing sent there this pass), how many
/// extra strikes it had off the hit's own time (ratchet / ROLL / flam / emitter ratchet, filed under their HIT by `hitLag`, so a ratchet that spills into later
/// steps stays on its hit), and whether any of them is sounding now (the transitory flash). nil in the painter ⇒ the lane isn't running.
struct LaneStripDrumOutput: Equatable {
    var drumPitch: [Int?], kitPitch: [Int?]
    var drumRepeats: [Int], kitRepeats: [Int]
    var drumSounding: [Bool], kitSounding: [Bool]
    static func empty(_ n: Int) -> LaneStripDrumOutput {
        let k = max(0, n)
        return LaneStripDrumOutput(drumPitch: Array(repeating: nil, count: k), kitPitch: Array(repeating: nil, count: k), drumRepeats: Array(repeating: 0, count: k),
                                   kitRepeats: Array(repeating: 0, count: k), drumSounding: Array(repeating: false, count: k), kitSounding: Array(repeating: false, count: k))
    }
}
/// STRIP OUTPUT review (2026-12-10): the CELL a strike's hit belongs to, from the sweep at the hit's beat — ONE rule for DRUM and KIT. `raw` is the lane's
/// time-forward sweep position (ticks into the lap, `cometRawAt`). A hit sounds inside its own tick cell (an OFFSET / TILT delay is always < 1 step), and a
/// kit on a miss sounds on the rest's own line, so the hit's cell is floor(raw) — `slack` (0.01 step) absorbs the feed's sample-truncated onsets. The tick
/// cell is then shown in the box the sweep draws it in (BKW mirrored; PING-PONG's return leg mirrored).
func laneStripHitCell(raw: Double, n: Int, dir: EuclidDir, slack: Double = 0.01) -> Int {
    guard n > 0, raw.isFinite else { return -1 }
    let cl = max(1, euclidCycleLen(dir, n: n))
    var k = Int((raw + slack).rounded(.down)) % cl
    if k < 0 { k += cl }
    let box = Int(euclidCometPos(Double(k) + 0.5, n: n, dir: dir).rounded(.down))
    return max(0, min(n - 1, box))
}
/// `drumHeld` / `kitHeld` = the lane's DRUM (riff) and KIT (notes) parts' recent notes, `cellOf` maps a hit beat to its cell (`laneStripHitCell` over the
/// strip's sweep). A note routed nowhere (`outs == 0`) was not sent and is skipped.
/// - grouping (review 2026-12-10): a note's HIT is `hitBeat` (= onBeat − hitLag); the strikes of one hit agree only to within sample truncation and swing,
///   so a step's strikes whose hit beats lie within half a step of each other are ONE hit; a hit more than half a step newer replaces the step's marks
///   (the next pass), an older one is ignored.
/// - the hit's own strike is its EARLIEST real onset (its pitch is the chip); a strike more than `strikeEps` beats after it is a REPEAT (a chord or a FILL
///   main + third share the onset, so they are not); a flam's grace is the earliest, so the main counts as its one repeat.
/// - the trail: a hit shows while it is within the last pass plus one step (so a mark holds until the next pass's strike replaces it, never blinking off).
func laneStripDrumOutput(drumHeld: [NoteRollNote], kitHeld: [NoteRollNote], n: Int, now: Double, passBeats: Double, stepBeats: Double,
                         cellOf: (Double) -> Int) -> LaneStripDrumOutput {
    var out = LaneStripDrumOutput.empty(n)
    guard n > 0 else { return out }
    let half = max(1e-6, 0.5 * stepBeats), keepFrom = now - passBeats - max(0, stepBeats), strikeEps = 0.002
    var lastHB = Double.nan, lastCell = -1   // PERF: one sweep lookup per hit (the strikes of a hit share it), not per note
    func cell(_ hb: Double) -> Int {
        if !lastHB.isNaN, abs(hb - lastHB) < 1e-3 { return lastCell }
        lastHB = hb; lastCell = cellOf(hb); return lastCell
    }
    func file(_ notes: [NoteRollNote], pitch: inout [Int?], repeats: inout [Int], sounding: inout [Bool]) {
        var anchor = [Double](repeating: -.infinity, count: n), firstOn = [Double](repeating: .infinity, count: n)
        for note in notes where note.outs != 0 && note.onBeat <= now + 1e-9 {
            let hb = note.hitBeat
            guard hb > keepFrom else { continue }
            let s = cell(hb)
            guard s >= 0 && s < n else { continue }
            if hb > anchor[s] + half {   // a newer hit at this step: its marks replace the older pass's
                anchor[s] = hb; firstOn[s] = .infinity; pitch[s] = nil; repeats[s] = 0; sounding[s] = false
            } else if hb < anchor[s] - half { continue }   // an older pass's strike
            if note.onBeat < firstOn[s] - strikeEps {   // a new earliest strike: the previous earliest (if any) becomes a repeat
                if firstOn[s].isFinite { repeats[s] += 1 }
                firstOn[s] = note.onBeat; pitch[s] = Int(note.pitch)
            } else if note.onBeat > firstOn[s] + strikeEps {
                repeats[s] += 1
            }   // else: the same onset as the hit's own strike (a chord) — not a repeat; the first-seen pitch stays the chip
            if euclideousMixNoteSounds(note, at: now) { sounding[s] = true }
        }
    }
    file(drumHeld, pitch: &out.drumPitch, repeats: &out.drumRepeats, sounding: &out.drumSounding)
    lastHB = .nan
    file(kitHeld, pitch: &out.kitPitch, repeats: &out.kitRepeats, sounding: &out.kitSounding)
    return out
}
