//  LaneStripTidy.swift
//  LANE STRIP TIDY (ferry 2026-12-26, `Docs/ferry-lane-strip-tidy.md`): the lane strip's and its PLAY buttons' looks, as named numbers and pure functions. Foundation + CoreGraphics only: the painters fill what these
//  return and decide nothing. Sizes are in pt for a strip 44 tall; hex values are dark mode's (light: `FourfoldTheme.swift`).

import Foundation
import CoreGraphics
import os

enum LaneStripTidy {
    // MARK: the grounds a strip sits on
    /// A card, and Compact's own strip fill (selected or not).
    static let cardGround = EuclideousRGB(r: 0x17, g: 0x19, b: 0x1E), compactGround = EuclideousRGB(r: 0x1D, g: 0x1E, b: 0x22)

    // MARK: §2 the PLAY buttons
    /// 2.1: an on button's fill is "lane 20 %"; its band along the rail's edge is lane100, 2 tall; the two corners away from that edge have radius 8 (2.2: an off button all four).
    static let buttonFillShare = 0.20, buttonBandH: CGFloat = 2, buttonRadius: CGFloat = 8
    /// 2.3: the note chip, ending 6.5 before the button's trailing edge; its digits, and from how many voices they are the smaller.
    static let noteChipSize = CGSize(width: 20, height: 10), noteChipTrail: CGFloat = 6.5, noteChipDigits: CGFloat = 9, noteChipDigitsMany: CGFloat = 8, noteChipManyVoices = 3
    /// 2.4: RIFF, STACK, DRUM and KIT.
    static let nameSize: CGFloat = 9.5, nameTracking = 0.02, nameLead: CGFloat = 7

    // MARK: §3 the rails
    /// 3.1: along the row a rail is "lane 42 %".
    static let railShare = 0.42
    /// 3.1 as Paul amended it on 2026-12-27 (his pick "D" of five mock-ups, `Docs/lane-strip-tidy/mock/`): a rail leaves its button in the band's own colour and eases down to "lane 42 %" within the first 40 % of its length;
    /// from there on it is as it was. The ease is laid out in `railFadeSteps` straight pieces.
    static let railFadeShare = 0.4, railFadeSteps = 8

    // MARK: §4 chips
    /// 4.2: at rest a chip's colour is mixed 26 % towards the ground. 4.3: its digits are one of these two. 4.5: no digits in a segment under 5.5 wide.
    static let chipRestTowardsGround = 0.26, digitDark = EuclideousRGB(r: 0x0D, g: 0x0F, b: 0x14), digitLight = EuclideousRGB(r: 0xF2, g: 0xF4, b: 0xF7), segmentDigitsMinW: CGFloat = 5.5
    /// The sounding ring inside a chip's edge (as built), which the digits keep clear of.
    static let ringW: CGFloat = 1
    /// 4.5: where a segment's digit is centred, along the chip (chip-local x). On its own segment, unless that would bring it to the ring: then it moves inward until its box (the heavy monospaced digit's advance,
    /// `LaneStripBandMetrics.chipLabelAdvance` × its size) is `digitClearOfRing` inside the ring's inner edge. The same at rest, when no ring is drawn, so that a digit does not move as its chip starts to sound.
    static let digitClearOfRing: CGFloat = 0.5
    static func digitCentre(segmentX: CGFloat, segmentWidth: CGFloat, chipWidth: CGFloat, digitSize: CGFloat) -> CGFloat {
        let half = LaneStripBandMetrics.chipLabelAdvance * digitSize / 2, lo = ringW + digitClearOfRing + half, hi = chipWidth - ringW - digitClearOfRing - half, mid = segmentX + segmentWidth / 2
        return lo <= hi ? min(max(mid, lo), hi) : mid
    }
    /// 4.4: which stack chips carry their number — every one that is drawn, on hits and on gaps, whatever the chip before it shows. `sets`: per step the ranks its chip draws (played, else predicted); nil or empty = a slot that
    /// can't be predicted, blank until it plays.
    static func stackChipsLabelled(_ sets: [[Int]?]) -> [Bool] { sets.map { !($0 ?? []).isEmpty } }

    // MARK: §5 hits, rests and the playhead
    /// 5.1: a hit at rest runs from lane100 × 0.76 to lane100 × 0.62. 5.4: a step's radius is 24 % of its width, from 2 to 4. 5.5: a rest, and the rest under the playhead.
    static let hitTopShare = 0.76, hitBottomShare = 0.62, radiusShare: CGFloat = 0.24, radiusMin: CGFloat = 2, radiusMax: CGFloat = 4
    static let rest = EuclideousRGB(r: 0x21, g: 0x23, b: 0x29), restAtPlayhead = EuclideousRGB(r: 0x3B, g: 0x3F, b: 0x49)

    // MARK: §6 rank marks (MELODIC lanes)
    /// 6.2: the centre of rank k's mark is 4 + (8.5 − k) × (h − 6.5) ÷ 8 below the hit's top. 6.3: the riff's is a line 2 tall, 2.5 in from each side (0 on a slim lane). 6.4: the stack's is a 4 × 4 dot for one voice or a
    /// 5 × 2 bar for each of several; on a slim lane 3 × 3, or 3 × 2. 6.5: at rest #0D0F14 at 50 %, #FFFFFF while its note sounds. 6.6: a stack mark whose centre is within 3.2 of the riff line's gets a ring of the hit's mid
    /// colour, 1 wide (0.5 slim). 6.7: the CC trace's dots are 2 across on the strip.
    static let markTop: CGFloat = 4, markRankSpan: CGFloat = 6.5, riffMarkH: CGFloat = 2, riffMarkInset: CGFloat = 2.5
    static let stackDot: CGFloat = 4, stackBar = CGSize(width: 5, height: 2), slimStackDot: CGFloat = 3, slimStackBar = CGSize(width: 3, height: 2)
    static let markRest = digitDark, markRestOpacity = 0.5, markSounding = EuclideousRGB(r: 0xFF, g: 0xFF, b: 0xFF)
    static let markSeparateWithin: CGFloat = 3.2, markRing: CGFloat = 1, slimMarkRing: CGFloat = 0.5, hitMidShare = 0.69
    static let ccDot: CGFloat = 2
    /// 6.2: the centre of rank `k`'s mark (1…8, 8 at the top) below the top of a hit `h` tall.
    static func markCentre(rank k: Int, hitHeight h: CGFloat) -> CGFloat { markTop + (8.5 - CGFloat(max(1, min(8, k)))) * (h - markRankSpan) / 8 }
    /// A mark `height` tall centred on rank `k`, its top edge rounded to the nearest 0.5 (6.2), measured from the hit's top.
    static func markTopEdge(rank k: Int, hitHeight h: CGFloat, height: CGFloat) -> CGFloat { ((markCentre(rank: k, hitHeight: h) - height / 2) * 2).rounded() / 2 }
    /// 6.3: the riff's line in a hit's cell.
    static func riffMark(rank k: Int, cell: CGRect, slim: Bool) -> CGRect {
        let inset = slim ? 0 : min(riffMarkInset, max(0, (cell.width - 1) / 2))
        return CGRect(x: cell.minX + inset, y: cell.minY + markTopEdge(rank: k, hitHeight: cell.height, height: riffMarkH), width: max(0, cell.width - 2 * inset), height: riffMarkH)
    }
    /// 6.4: the stack's marks in a hit's cell, one a rank, centred across the hit: a dot when it is the only voice, a bar each when there are several.
    static func stackMarks(ranks: [Int], cell: CGRect, slim: Bool) -> [(rank: Int, rect: CGRect, dot: Bool)] {
        let one = ranks.count == 1, size = one ? CGSize(width: slim ? slimStackDot : stackDot, height: slim ? slimStackDot : stackDot) : (slim ? slimStackBar : stackBar)
        return ranks.map { k in (k, CGRect(x: cell.midX - size.width / 2, y: cell.minY + markTopEdge(rank: k, hitHeight: cell.height, height: size.height), width: size.width, height: size.height), one) }
    }
    /// 6.6: does a stack mark on rank `stack` need its ring beside a riff line on rank `riff`?
    static func marksNeedSeparating(stack: Int, riff: Int, hitHeight h: CGFloat) -> Bool { abs(markCentre(rank: stack, hitHeight: h) - markCentre(rank: riff, hitHeight: h)) <= markSeparateWithin }
    /// The middle of a resting hit's gradient: the ring's colour (6.6).
    static func hitMid(lane l: Int) -> EuclideousRGB { scaled(lane(l), by: hitMidShare) }

    // MARK: §7 DRUM lanes
    /// 7.2: while a hit sounds, main drum or kit, a #F2F4F7 band 3 tall along its bottom, inside its rounded corners; at rest none. 7.3: the main drum's number has a pill of radius 3, 20 wide but never wider than the step plus
    /// 1; on steps under 18 wide its digits are 10 pt (11 as built on wider ones).
    static let drumBandH: CGFloat = 3, drumPillRadius: CGFloat = 3, drumPillW: CGFloat = 20, drumPillOverStep: CGFloat = 1, drumDigits: CGFloat = 11, drumDigitsNarrow: CGFloat = 10, drumNarrowStep: CGFloat = 18
    static func drumPillWidth(stepWidth w: CGFloat) -> CGFloat { max(1, min(drumPillW, w + drumPillOverStep)) }
    static func drumDigitSize(stepWidth w: CGFloat) -> CGFloat { w < drumNarrowStep ? drumDigitsNarrow : drumDigits }
    /// 7.4 with 1.2: which of its two rows (and rails) a DRUM lane's strip shows. DRUM's: PLAY DRUM is on. KIT's: SWAP | LAYER is on and PLAY KIT is on. Each also needs its header master, as a MELODIC lane's rows need
    /// theirs. A row that is not shown leaves no rail and no numbers, and the hits run to that edge of the strip.
    static func drumRows(_ l: EuclidLine, drumMaster: Bool = true, kitMaster: Bool = true) -> (drum: Bool, kit: Bool) {
        (l.riffOnResolved && drumMaster, l.swapOnResolved && l.notesOnResolved && kitMaster)
    }

    // MARK: §8 LIGHT MODE — every tidy colour as a pair, dark and light, so no view asks which mode it is in
    /// A colour for each appearance, with its opacity in each.
    struct Pair: Hashable { var dark: UInt32, light: UInt32, darkAlpha = 1.0, lightAlpha = 1.0 }
    static func hex(_ c: EuclideousRGB) -> UInt32 { (UInt32(c.r) << 16) | (UInt32(c.g) << 8) | UInt32(c.b) }
    static func rgb(_ h: UInt32) -> EuclideousRGB { EuclideousRGB(r: Int((h >> 16) & 0xFF), g: Int((h >> 8) & 0xFF), b: Int(h & 0xFF)) }
    /// 8.4: a hit at rest and the playing hit, top and bottom, lanes 1 to 4. 8.5: the rest under the playhead. 8.6: a resting rank mark is the lane's ink at 72 %.
    static let lightHit: [(top: UInt32, bottom: UInt32)] = [(0xFCA29C, 0xEF8F89), (0x71CAF8, 0x55BAEC), (0xDDB968, 0xCFA84D), (0x9BCF8A, 0x88C075)]
    static let lightHitPlaying: [(top: UInt32, bottom: UInt32)] = [(0xE97873, 0xD76964), (0x19ACE7, 0x009CD6), (0xC59711, 0xB58700), (0x71B259, 0x62A34A)]
    static let lightRestAtPlayhead: UInt32 = 0xB9BEC8, lightMarkRestOpacity = 0.72
    /// The light counterparts of the two digit colours: ink on a fill, and white on a dark chip (LIGHT MODE §4.4, §6.4).
    static let lightDigitDark = rgb(FourfoldStyle.Tone.onFill.light), lightDigitLight = EuclideousRGB(r: 0xFF, g: 0xFF, b: 0xFF)
    /// The light ground under a strip: a card's, which Compact's strip fill also reads as.
    static let lightGround = rgb(FourfoldStyle.Tone.card.light)
    private static func l(_ lane: Int) -> Int { ((lane % 4) + 4) % 4 }
    /// 8.2: an on button is fill 2 (its band is the lane colour, which reads as ink).
    static func buttonFillPair(lane: Int, ground: EuclideousRGB = cardGround) -> Pair { Pair(dark: hex(buttonFill(lane: lane, ground: ground)), light: FourfoldLaneTone.lightHex(lane: l(lane), role: .fill2)) }
    /// 8.3: the rail along the row is fill.
    static func railPair(lane: Int, ground: EuclideousRGB = cardGround) -> Pair { Pair(dark: hex(rail(lane: lane, ground: ground)), light: FourfoldLaneTone.lightHex(lane: l(lane), role: .fill)) }
    /// 3.1 (amended) and 8.3: a rail's colours along its length, 0 at its button and 1 at its far end. It begins in the button's band (lane100; in light that colour's own light value, which is what the band shows there),
    /// falls to `railPair` by `railFadeShare`, fastest beside the button (1 − (1 − u)²), and keeps `railPair` to the end. Each stop is a straight mix of the two, 8 bits a channel.
    struct RailStop: Hashable { var at: Double; var colour: Pair }
    static func railStops(lane: Int, ground: EuclideousRGB = cardGround) -> [RailStop] {
        if ground == cardGround { return railStopsOnCard[l(lane)] }
        if ground == compactGround { return railStopsOnCompact[l(lane)] }
        return makeRailStops(lane: lane, ground: ground)
    }
    private static let railStopsOnCard = railStopsTable(on: cardGround)
    private static let railStopsOnCompact = railStopsTable(on: compactGround)
    private static func railStopsTable(on ground: EuclideousRGB) -> [[RailStop]] { (0..<4).map { makeRailStops(lane: $0, ground: ground) } }
    private static func makeRailStops(lane: Int, ground: EuclideousRGB) -> [RailStop] {
        let band = self.lane(lane), bandLight = rgb(fourfoldLightHex(hex(band))), end = railPair(lane: lane, ground: ground)
        var out: [RailStop] = (0..<railFadeSteps).map { k in
            let u = Double(k) / Double(railFadeSteps), s = 1 - (1 - u) * (1 - u)
            return RailStop(at: u * railFadeShare, colour: Pair(dark: hex(mix(rgb(end.dark), share: s, over: band)), light: hex(mix(rgb(end.light), share: s, over: bandLight))))
        }
        out.append(RailStop(at: railFadeShare, colour: end)); out.append(RailStop(at: 1, colour: end))
        return out
    }
    /// 5.1, 5.2 and 8.4: a hit's two colours. Dark: at rest lane100 × 0.76 → × 0.62; playing, the built lane100 → mid.
    static func hitPairs(lane: Int, playing: Bool) -> (top: Pair, bottom: Pair) {
        let i = l(lane), rest = hit(lane: lane)
        if playing { return (Pair(dark: hex(self.lane(lane)), light: lightHitPlaying[i].top), Pair(dark: hex(stripHitMidColour(lane: lane)), light: lightHitPlaying[i].bottom)) }
        return (Pair(dark: hex(rest.top), light: lightHit[i].top), Pair(dark: hex(rest.bottom), light: lightHit[i].bottom))
    }
    /// 8.4: the playing hit's glow has no strength in light (in dark it is as built: the painter draws the card's own lane colour).
    static let lightGlowOpacity = 0.0
    /// 5.5 and 8.5: a rest is rest cell B in light; under the playhead #B9BEC8.
    /// FOURFOLD MINIS 5.7: on a Mini's strip a rest is white at 7.5 %, and at 20 % under the playhead (#212329 all but disappears on that fill). Light: as built.
    static func restPair(atPlayhead: Bool, mini: Bool = FourfoldProduct.current.isMini) -> Pair {
        let built = atPlayhead ? Pair(dark: hex(restAtPlayhead), light: lightRestAtPlayhead) : Pair(dark: hex(rest), light: FourfoldStyle.Tone.restB.light)
        return mini ? Pair(dark: 0xFFFFFF, light: built.light, darkAlpha: atPlayhead ? 0.20 : 0.075) : built
    }
    /// 6.5, 8.5 and 8.6: a rank mark — at rest #0D0F14 at 50 % (light: the lane's ink at 72 %); sounding #FFFFFF (light: the sounding token). `dim` multiplies a resting mark (a withheld note's 42 %).
    static func markPair(lane: Int, sounding: Bool, dim: Double = 1) -> Pair {
        sounding ? Pair(dark: hex(markSounding), light: FourfoldStyle.Tone.sounding.light)
                 : Pair(dark: hex(markRest), light: FourfoldLaneTone.lightHex(lane: l(lane), role: .ink), darkAlpha: markRestOpacity * dim, lightAlpha: lightMarkRestOpacity * dim)
    }
    /// 6.6: the ring round a stack mark beside the riff's line: the middle colour of the hit under it, as that hit is drawn — at rest or playing, and at `dim` of its strength over the strip's ground (a hit no part plays).
    static func markRingPair(lane: Int, playing: Bool = false, dim: Double = 1, ground: EuclideousRGB = cardGround) -> Pair {
        let i = l(lane), lt = playing ? lightHitPlaying[i] : lightHit[i]
        let dark = playing ? mix(self.lane(lane), share: 0.5, over: stripHitMidColour(lane: lane)) : hitMid(lane: lane), light = mix(rgb(lt.top), share: 0.5, over: rgb(lt.bottom))
        let d = max(0, min(1, dim))
        return Pair(dark: hex(mix(dark, share: d, over: ground)), light: hex(mix(light, share: d, over: lightGround)))
    }
    /// §4 and 8.7: a chip as it is drawn and its digits. Dark: `colour` (the riff map's, the grey ramp's, a drum button's), at rest mixed 26 % towards its ground. Light: that colour's own light value (the light riff map and
    /// grey ramp), by the same rule on the light ground. The digits are chosen in each appearance against the chip as drawn there.
    /// Worked out once for each colour, look and ground (§10 test 7: a painter asks for every chip at every frame), then looked up.
    static func chipPairs(_ colour: EuclideousRGB, sounding: Bool, ground: EuclideousRGB = cardGround) -> (fill: Pair, digits: Pair) {
        let key = UInt64(hex(colour)) << 25 | UInt64(hex(ground)) << 1 | (sounding ? 1 : 0)
        os_unfair_lock_lock(&chipMemoLock); defer { os_unfair_lock_unlock(&chipMemoLock) }
        if let known = chipMemo[key] { return known }
        let lightColour = rgb(fourfoldLightHex(hex(colour)))
        let dark = sounding ? colour : chipAtRest(colour, ground: ground), light = sounding ? lightColour : chipAtRest(lightColour, ground: lightGround)
        let made = (fill: Pair(dark: hex(dark), light: hex(light)), digits: Pair(dark: hex(digits(on: dark)), light: hex(lightDigits(on: light))))
        if chipMemo.count >= chipMemoLimit { chipMemo.removeAll(keepingCapacity: true) }   // a DRUM button's chip colour travels with its pitch: the table never grows without end
        chipMemo[key] = made
        return made
    }
    private static var chipMemo: [UInt64: (fill: Pair, digits: Pair)] = [:]
    private static var chipMemoLock = os_unfair_lock()
    static let chipMemoLimit = 2048
    /// 4.3 in light: ink or white, whichever contrasts more with the chip as it is drawn.
    static func lightDigits(on chip: EuclideousRGB) -> EuclideousRGB { contrast(lightDigitLight, chip) > contrast(lightDigitDark, chip) ? lightDigitLight : lightDigitDark }

    // MARK: colours
    static func lane(_ l: Int) -> EuclideousRGB { euclideousLaneTokens[((l % 4) + 4) % 4] }
    /// "Lane 20 %": `share` of `colour` and the rest `ground`, each 8-bit channel, rounded. An opaque colour, so it is the same wherever it is drawn.
    static func mix(_ colour: EuclideousRGB, share: Double, over ground: EuclideousRGB) -> EuclideousRGB {
        func ch(_ a: Int, _ b: Int) -> Int { max(0, min(255, Int((Double(a) * share + Double(b) * (1 - share)).rounded()))) }
        return EuclideousRGB(r: ch(colour.r, ground.r), g: ch(colour.g, ground.g), b: ch(colour.b, ground.b))
    }
    /// A colour times a factor, each 8-bit channel, rounded (5.1).
    static func scaled(_ c: EuclideousRGB, by f: Double) -> EuclideousRGB {
        func ch(_ a: Int) -> Int { max(0, min(255, Int((Double(a) * f).rounded()))) }
        return EuclideousRGB(r: ch(c.r), g: ch(c.g), b: ch(c.b))
    }
    /// 2.1: an on button's fill.
    static func buttonFill(lane l: Int, ground: EuclideousRGB = cardGround) -> EuclideousRGB { mix(lane(l), share: buttonFillShare, over: ground) }
    /// 3.1: a part's rail along the row.
    static func rail(lane l: Int, ground: EuclideousRGB = cardGround) -> EuclideousRGB { mix(lane(l), share: railShare, over: ground) }
    /// 5.1: a resting hit's two colours, top and bottom.
    static func hit(lane l: Int) -> (top: EuclideousRGB, bottom: EuclideousRGB) { (scaled(lane(l), by: hitTopShare), scaled(lane(l), by: hitBottomShare)) }
    /// 4.2: a chip at rest, on its ground.
    static func chipAtRest(_ colour: EuclideousRGB, ground: EuclideousRGB = cardGround) -> EuclideousRGB { mix(ground, share: chipRestTowardsGround, over: colour) }
    /// 5.4: a hit's or a rest's corner radius.
    static func radius(stepWidth w: CGFloat) -> CGFloat { max(radiusMin, min(radiusMax, w * radiusShare)) }

    // MARK: 4.3 the digits
    /// Relative luminance and contrast, as WCAG 2 defines them.
    static func luminance(_ c: EuclideousRGB) -> Double {
        func lin(_ v: Int) -> Double { let x = Double(v) / 255; return x <= 0.03928 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }
    static func contrast(_ a: EuclideousRGB, _ b: EuclideousRGB) -> Double { let x = luminance(a), y = luminance(b); return (max(x, y) + 0.05) / (min(x, y) + 0.05) }
    /// The ONE answer for every chip's digits: #0D0F14 or #F2F4F7, whichever contrasts more with the chip as it is drawn at that moment.
    static func digits(on chip: EuclideousRGB) -> EuclideousRGB { contrast(digitLight, chip) > contrast(digitDark, chip) ? digitLight : digitDark }
}
