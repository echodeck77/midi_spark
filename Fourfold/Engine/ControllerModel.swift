//  ControllerModel.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24, `Docs/ferry-controller.md`) §3, §4.12: everything the Controller's window decides that needs no view and no audio unit: which two instances it shows, what they are called, what its host saves, each side's
//  tabs (Paul 2026-12-25), and every frame. And which of the windows that show one page looks at the engine for all of them. Foundation + CoreGraphics only; the view paints it.

import CoreGraphics
import Foundation

/// An instance as the Controller sees it.
struct FourfoldControllerInstance: Equatable {
    var key: ObjectIdentifier                    // the audio unit itself: an ID can change once, as its host brings its session (`FourfoldInstanceID.after`)
    var id: String
    var hostName: String?
    var drum: Bool
    var mode: String { drum ? "DRUM" : "MELODIC" }
}
/// §3.2: what the instances of a list are called, in the order they joined: what their host calls them, else FOURFOLD n, n being the place in that order. Two that would read the same, name and mode, get a number after the name.
func fourfoldControllerNames(_ list: [FourfoldControllerInstance]) -> [String] {
    let names = list.enumerated().map { n, i in i.hostName.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 } ?? "FOURFOLD \(n + 1)" }
    let reads = zip(names, list).map { $0 + "\n" + $1.mode }
    var taken = Set(reads)
    return reads.indices.map { n in
        guard reads.filter({ $0 == reads[n] }).count > 1 else { return names[n] }
        let k = (1...).first { !taken.contains("\(names[n]) \($0)\n\(list[n].mode)") }!                        // (never one that another is called already)
        taken.insert("\(names[n]) \(k)\n\(list[n].mode)"); return "\(names[n]) \(k)"
    }
}

enum FourfoldControllerSide: Int, CaseIterable { case left = 0, right; var other: FourfoldControllerSide { self == .left ? .right : .left } }

/// §3.3 to §3.6: the two sides and what each has chosen. A choice is an ID; the instance it belongs to may not be there yet, or may have gone.
struct FourfoldControllerChoice: Equatable {
    private(set) var ids: [String?] = [nil, nil]                                                   // nil: this side has never had a choice
    /// EMITTER TOGGLES (2027-01-02) §3.5: the outputs of each side's instance that are out (bit 0 = A), as saved. They go with the ID. `brings`: read from a session, and the instance has not been told yet.
    private(set) var outs: [UInt8] = [0, 0]
    private(set) var brings = [false, false]
    private var keys: [ObjectIdentifier?] = [nil, nil]                                             // the instance each is connected to; nil as soon as it is off the list, for a new one can be made in memory just where it was
    private var filled: [Double?] = [nil, nil]                                                     // when a side last filled itself; nil: it was chosen

    /// §3.5: as the host saved it. What is not an ID of ours was never a choice.
    init(saved: [String: Any]? = nil) {
        ids = ["left", "right"].map { FourfoldInstanceID.valid(saved?[$0]) }
        if ids[0] != nil, ids[0] == ids[1] { ids[1] = nil }                                        // (one instance is never on both sides)
        outs = ["leftOut", "rightOut"].enumerated().map { i, k in ids[i] == nil ? 0 : ((saved?[k] as? NSNumber)?.intValue).map { UInt8(truncatingIfNeeded: $0) & 0x0F } ?? 0 }
        brings = ids.map { $0 != nil }
    }
    /// §1, §3.5: all that a Controller saves. With every emitter in, what 1.2.0 saved; 1.2.0 passes over the two keys it does not know.
    var saved: [String: Any] {
        var s: [String: Any] = [:]
        for (i, k) in ["left", "right"].enumerated() { if let id = ids[i] { s[k] = id; if outs[i] != 0 { s[k + "Out"] = Int(outs[i]) } } }
        return s
    }
    /// What the session brought an instance has been given to it; from here on a side saves what the instance has.
    mutating func has(_ out: UInt8, _ s: FourfoldControllerSide) { outs[s.rawValue] = out; brings[s.rawValue] = false }

    func id(_ s: FourfoldControllerSide) -> String? { ids[s.rawValue] }
    /// The instance on a side, if it is there: nil reads "–".
    func connected(_ s: FourfoldControllerSide, in list: [FourfoldControllerInstance]) -> FourfoldControllerInstance? { ids[s.rawValue].flatMap { id in list.first { $0.id == id } } }

    /// The list has changed. A side follows its instance to a new ID, and one that has never had a choice fills itself (§3.4); a side that has one waits for it, and never takes another in its place. `asleep`: stopped by its host, and still alive.
    /// (Review 2026-12-26: while a host opens a session, a side that has never had a choice can fill itself with an instance that is about to become the other side's, or with one of the session that is closing. Neither was a choice, or it would wait for ever.)
    mutating func update(_ list: [FourfoldControllerInstance], now: Double = FourfoldInstanceList.now, asleep: (String) -> Bool = { _ in false }) {
        for i in 0..<2 {
            guard let id = ids[i], !list.contains(where: { $0.id == id }) else { continue }
            if let k = keys[i], let there = list.first(where: { $0.key == k }) { ids[i] = ids.contains(there.id) ? nil : there.id }
            else if let f = filled[i], now - f < FourfoldInstanceList.justStopped, !asleep(id) { ids[i] = nil }
            if ids[i] == nil { outs[i] = 0; brings[i] = false }
        }
        // §3.4: the left takes the first MELODIC instance, the right the first DRUM one; if only one mode is there, the first two, left then right. (An instance is on one side only: where the rule names the other side's, the first that is free.)
        let oneMode = Set(list.map { $0.drum }).count < 2
        for i in 0..<2 where ids[i] == nil {
            let free = list.filter { !ids.contains($0.id) }
            ids[i] = (oneMode ? free.first : free.first { $0.drum == (i == 1) } ?? free.first)?.id; filled[i] = ids[i] == nil ? nil : now
        }
        for s in FourfoldControllerSide.allCases { keys[s.rawValue] = connected(s, in: list)?.key }
    }
    /// §3.3: chosen from the menu. Choosing the instance on the other side swaps the sides.
    mutating func choose(_ id: String, _ s: FourfoldControllerSide, in list: [FourfoldControllerInstance]) {
        guard list.contains(where: { $0.id == id }) else { return }
        let me = s.rawValue, other = s.other.rawValue
        if ids[other] == id { ids.swapAt(0, 1); keys.swapAt(0, 1); outs.swapAt(0, 1); brings.swapAt(0, 1); filled = [nil, nil] } else { if ids[me] != id { outs[me] = 0; brings[me] = false }; ids[me] = id; keys[me] = nil; filled[me] = nil }
        update(list)
    }
}

// MARK: - a side's tabs (Paul 2026-12-25)

/// What a side shows of its instance: its scenes, its lanes with the page's own lane tabs over one lane's card (2026-12-26), one of the grids of its page's panel, VEL/GATE last as there, or OUT (2026-12-26): what the page's lower-right panel
/// has beside its SCENES, which are a side's first tab: OUT, RATCH and CC, under that panel's own tabs. STACK is KIT in a DRUM session, as on the page, and a DRUM session has no RIFF: a side left on RIFF shows KIT there, and RIFF again once the
/// session is MELODIC. Like the page's own tabs it is never saved: a Controller opens on SCENES.
enum FourfoldControllerTab: Int, CaseIterable, Equatable {
    case scenes = 0, lanes, riff, stack, velocity, out
    static func tabs(drum: Bool) -> [FourfoldControllerTab] { allCases.filter { !(drum && $0 == .riff) } }
    func resolved(drum: Bool) -> FourfoldControllerTab { drum && self == .riff ? .stack : self }
    /// The part of the page it is; nil: the scenes, which are drawn from the instance itself.
    var part: EuclideousPagePart? { switch self { case .scenes: return nil; case .lanes: return .lanes; case .riff: return .grid(.riff); case .stack: return .grid(.stack); case .velocity: return .grid(.velocity); case .out: return .panel } }
    func label(drum: Bool) -> String { switch part { case nil: return "SCENES"; case .lanes?: return "LANES"; case .panel?: return "OUT"; case .grid(let g)?: return g.label(drum: drum) } }
    func spoken(drum: Bool) -> String { switch part { case nil: return "Scenes"; case .lanes?: return "Lanes"; case .panel?: return "Outputs"; case .grid(let g)?: return g.spoken(drum: drum) } }
    /// Where the row is too narrow for all its words.
    func short(drum: Bool) -> String { self == .velocity ? "VEL" : label(drum: drum) }
}

extension EuclideousPageTab {
    /// The lane tab a side has chosen, as it is remembered: a DRUM session's VELOCITY has the page's code name `.riff`.
    func chosen(drum: Bool) -> EuclideousPageTab { drum && self == .riff ? .velocity : self }
    /// …and what it shows of that in a session of either mode: RIFF is KIT in DRUM, as the side's own tab is, and a tab the other mode hasn't got (ALT, RATCH) is EUCLID, which a Controller opens on.
    func onALane(drum: Bool) -> EuclideousPageTab {
        let t: EuclideousPageTab = !drum ? self : self == .riff ? .notes : self == .velocity ? .riff : self
        return euclideousLaneStripOrder(drum: drum).contains(t) ? t : .rhythm
    }
}

/// The widths of parts that need `need`, side by side in `room`: equal where each has what it needs, else as wide as each needs, what is left over shared out so that every word has the same air, and none under `floor`. nil: too little room.
func fourfoldSharedOut(_ need: [CGFloat], room: CGFloat, floor: CGFloat = FourfoldControllerLayout.floor) -> [CGFloat]? {
    let n = CGFloat(need.count), least = need.map { max(floor, $0) }
    if n == 0 || need.allSatisfy({ $0 <= room / n }) && room / n >= floor { return need.map { _ in room / n } }
    guard room >= least.reduce(0, +) else { return nil }
    var air: CGFloat = 0
    for _ in 0..<12 { let now = need.map { max(floor, $0 + air) }.reduce(0, +); air += (room - now) / n }
    let w = need.map { max(floor, $0 + air) }, off = (room - w.reduce(0, +)) / n
    return w.allSatisfy { $0 + off >= floor - 0.5 } ? w.map { $0 + off } : nil
}

/// A row of tabs `width` wide, in the look of the page's own rows (2 of rim, 2 between two): equal parts where every word has room in one, else as wide as their words ask, none under 44. Where even that is too much VEL/GATE is VEL (with six
/// tabs: in the 760 × 480 the extension asks a host for), and then the letters stand closer. In a narrower window still 44 can't be had for all (flagged): every word keeps its room, and the short words' parts are as wide as the rest
/// of the row lets them be (`fourfoldSqueezed`); equal parts where there is no room even for the words.
struct FourfoldControllerTabRow: Equatable {
    static let rim: CGFloat = 2, gap: CGFloat = 2
    var tabs: [FourfoldControllerTab], words: [String], widths: [CGFloat], tracking: CGFloat = 1.1
    /// A part under 44.
    var tight: Bool
    static func textW(_ s: String, _ tracking: CGFloat = 1.1) -> CGFloat { FourfoldScenesLayout.textW(s, FourfoldScenesLayout.settingText) + CGFloat(s.count) * tracking }
    init(width: CGFloat, drum: Bool) {
        typealias R = FourfoldControllerTabRow
        let t = FourfoldControllerTab.tabs(drum: drum), n = CGFloat(t.count), room = max(n, width - 2 * R.rim - (n - 1) * R.gap), equal = Array(repeating: room / n, count: t.count)
        tabs = t; words = t.map { $0.label(drum: drum) }; widths = equal; tight = false
        let short = t.map { $0.short(drum: drum) }
        for (w, k, beside) in [(words, 1.1, 4), (short, 1.1, 4), (short, 0, 3)] as [([String], CGFloat, CGFloat)] {
            words = w; tracking = k
            if let s = fourfoldSharedOut(w.map { R.textW($0, k) + beside }, room: room) { widths = s; return }
        }
        tight = true; widths = fourfoldSqueezed(short.map { R.textW($0, 0) + 3 }, room: room) ?? equal
    }
}
/// Parts that can't have 44 each: every word keeps what it needs, and all the rest of the room goes to the narrowest, which are as wide as one another. nil: too little room even for the words.
func fourfoldSqueezed(_ need: [CGFloat], room: CGFloat) -> [CGFloat]? {
    guard !need.isEmpty, need.reduce(0, +) <= room else { return nil }
    var least: CGFloat = 0, over = room
    for _ in 0..<48 { let f = (least + over) / 2; if need.map({ max(f, $0) }).reduce(0, +) <= room { least = f } else { over = f } }
    return need.map { max(least, $0) }
}

// MARK: - the lanes by themselves (2026-12-26)

/// The LANES tab of a side: the four lanes' numbers down its leading edge, each lane's row beside its number, PLAY RIFF | steps | PLAY STACK as its card has it, and one lane's card under the page's own lane tabs, POOL to ALT. With room for all of it the tabs and the
/// card stand under the four, and a lane is always chosen. Where there isn't, the rows have the space to themselves until a number is tapped; then that lane's row, the tabs and its card stand beside the numbers, which stay where they are, so that one tap goes to
/// another lane, and the lit one brings the four rows back. None of these frames depends on the tab that shows: a tap on another one moves nothing but the card's inside.
struct EuclideousLanesAlone: Equatable {
    /// The lane whose card shows; nil: none.
    var lane: Int?
    /// The four rows and the card, all at once: the lit number does nothing.
    var both: Bool
    /// By lane: its number (over what it plays, "7/16"); its row, if it shows; and the ground they stand on.
    var numbers: [CGRect], rows: [CGRect?], grounds: [CGRect?]
    /// The card's tabs, in the page's own order, and where each stands and is touched (in `tabs`' own points); `tight`: a name wider than its part.
    var tabs: CGRect?, order: [EuclideousPageTab] = [], parts: [EuclideousPhoneTabCell] = [], tight = false
    var card: CGRect?
    /// The card is laid out at this size and drawn into `card`: where that is less than the tab asks for smaller, with nothing in it cut off or on top of something else.
    var cardSize: CGSize = .zero, scale: CGFloat = 1

    // a row is a card's own (44) or, with room, as tall as the Mini's (68), which draws its steps larger. The number is as wide as a PLAY tile, and both are as tall as the row
    static let rowH: CGFloat = 44, tallRowH: CGFloat = 68, rim: CGFloat = 3, gap: CGFloat = 3, columnGap: CGFloat = 4, numberW: CGFloat = 44, radius: CGFloat = 10
    /// The tabs: a row of them is 35 tall, two are 3 apart. To a finger they reach over what is free above and below them: two rows are 44 and 43 to it. (Three, in the narrowest windows: the middle one 38.)
    static let tabH: CGFloat = 35, tabGap: CGFloat = 3, toTabs: CGFloat = 6, toCard: CGFloat = 5
    /// The least every tab's card is whole in (`PhoneLayoutTests` and `testEveryLanesCardIsWholeInTheLeastItAsksFor` ask the cards' own frames): STACK's seven rows; RIFF's STRIDE.
    static let cardMin = CGSize(width: 348, height: 226)
    /// More than this it doesn't get: its controls would only grow taller and taller.
    static let cardMaxH: CGFloat = 320
    /// What a tab asks for: EUCLID holds its words in less (OFFSET and TILT 44 tall each, over FROM, over two rows of nine tiles); RESETS wants the ALL row under both of its parts.
    static func least(_ t: EuclideousPageTab) -> CGSize { t == .rhythm ? CGSize(width: 290, height: 216) : t == .resets ? CGSize(width: cardMin.width, height: 268) : cardMin }
    static func laneH(tall: Bool) -> CGFloat { (tall ? tallRowH : rowH) + 2 * rim }
    static func fourH(tall: Bool) -> CGFloat { 4 * laneH(tall: tall) + 3 * gap }

    /// The tabs in `width`: in as few rows as hold every name with 44 to each, the rows as equal in number as they can be.
    static func tabParts(_ words: [String], width: CGFloat) -> (rows: Int, parts: [EuclideousPhoneTabCell], tight: Bool) {
        typealias L = EuclideousLanesAlone
        typealias S = EuclideousLaneStripMetrics
        func rows(_ n: Int, _ widths: ([String], CGFloat) -> [CGFloat]?) -> [[CGFloat]]? {
            let per = (words.count + n - 1) / n, split = stride(from: 0, to: words.count, by: per).map { Array(words[$0..<min(words.count, $0 + per)]) }
            let w = split.compactMap { widths($0, width - 2 * S.containerInset - CGFloat($0.count - 1) * S.segmentGap) }; return w.count == split.count ? w : nil
        }
        let fits = (1...3).lazy.compactMap { n in rows(n) { fourfoldSharedOut($0.map { S.labelWidth($0.count) + 4 }, room: $1) } }.first
        let all = fits ?? rows(3) { w, room in w.map { _ in max(1, room / CGFloat(w.count)) } }!, last = all.count - 1
        return (all.count, all.enumerated().flatMap { r, widths -> [EuclideousPhoneTabCell] in
            let top = CGFloat(r) * (L.tabH + L.tabGap), y0 = top + (r == 0 ? S.containerInset : 0), y1 = top + L.tabH - (r == last ? S.containerInset : 0)
            let v0 = r == 0 ? -(L.toTabs + L.rim) : top - L.tabGap, v1 = top + L.tabH + (r == last ? L.toCard : 0)      // (the space between two rows is the lower one's, which has less under it)
            var x = S.containerInset
            return widths.indices.map { i in
                defer { x += widths[i] + S.segmentGap }
                let h0 = i == 0 ? 0 : x - S.segmentGap / 2, h1 = i == widths.count - 1 ? width : x + widths[i] + S.segmentGap / 2
                return EuclideousPhoneTabCell(fill: CGRect(x: x, y: y0, width: widths[i], height: y1 - y0), hit: CGRect(x: h0, y: v0, width: h1 - h0, height: v1 - v0))
            }
        }, fits == nil)
    }

    init(size: CGSize, lane chosen: Int?, tab: EuclideousPageTab = .rhythm, drum: Bool = false) {
        typealias L = EuclideousLanesAlone
        let pick = chosen.map { max(0, min(3, $0)) }, w = size.width, x = L.rim + L.numberW + L.columnGap, left = x - L.rim, rowW = max(1, w - L.rim - x)
        let order = euclideousLaneStripOrder(drum: drum), words = order.map { $0.label(drum: drum) }
        func tabsH(_ rows: Int) -> CGFloat { CGFloat(rows) * L.tabH + CGFloat(rows - 1) * L.tabGap }
        let wide = L.tabParts(words, width: w), foot = L.toTabs + tabsH(wide.rows) + L.toCard + L.cardMin.height
        both = size.height >= L.fourH(tall: false) + foot
        // (in a side lower than four rows of 44 they share what there is: flagged, and out of the window none of them goes)
        let tall = size.height >= L.fourH(tall: true) + (both ? foot : 0), h = min(L.laneH(tall: tall), max(L.rim * 2 + 12, (size.height - 3 * L.gap) / 4))
        func y(_ i: Int) -> CGFloat { CGFloat(i) * (h + L.gap) }
        numbers = (0..<4).map { CGRect(x: L.rim, y: y($0) + L.rim, width: L.numberW, height: h - 2 * L.rim) }
        lane = both ? pick ?? 0 : pick
        rows = (0..<4).map { CGRect(x: x, y: y($0) + L.rim, width: rowW, height: h - 2 * L.rim) }
        grounds = (0..<4).map { CGRect(x: 0, y: y($0), width: w, height: h) }
        guard lane != nil else { return }
        var at = CGPoint(x: 0, y: L.fourH(tall: tall) + L.toTabs), t = wide, cw = w
        if !both {
            t = L.tabParts(words, width: max(1, w - x)); cw = max(1, w - x)
            let under = tabsH(t.rows) + L.toCard, one = L.laneH(tall: size.height >= L.laneH(tall: true) + L.toTabs + under + L.cardMin.height)
            // the row goes where it would leave the card under three quarters of its size, and going helps (a low window): the numbers still say what each lane plays, and the lit one brings the rows back
            func scale(_ above: CGFloat) -> CGFloat { min(1, cw / L.cardMin.width, (size.height - above - under) / L.cardMin.height) }
            let stays = scale(one + L.toTabs) >= 0.75 || scale(one + L.toTabs) >= scale(0) - 0.001
            rows = (0..<4).map { $0 == pick && stays ? CGRect(x: x, y: L.rim, width: rowW, height: one - 2 * L.rim) : nil }
            grounds = (0..<4).map { $0 == pick && stays ? CGRect(x: left, y: 0, width: max(1, w - left), height: one) : nil }
            at = CGPoint(x: x, y: stays ? one + L.toTabs : 0)
        }
        tabs = CGRect(origin: at, size: CGSize(width: cw, height: tabsH(t.rows))); self.order = order; parts = t.parts; tight = t.tight
        let top = tabs!.maxY + L.toCard, c = CGRect(x: at.x, y: top, width: cw, height: max(1, min(L.cardMaxH, size.height - top))), least = L.least(tab)
        card = c; scale = min(1, c.width / least.width, c.height / least.height); cardSize = CGSize(width: c.width / scale, height: c.height / scale)
    }
    /// What a tap on a lane's number leaves chosen.
    func tapped(_ n: Int) -> Int? { n == lane ? (both ? n : nil) : n }
}

// MARK: - the lower-right panel by itself (2026-12-26)

/// The OUT tab of a side: what the page's lower-right panel has beside its SCENES, under that panel's own tabs: OUT · RATCH · CC (a DRUM session's RATCH only while the page shows it). The tabs are one row across the side, 35 tall and 44 to a
/// finger, in the look of the lanes' own; under them the body of the one that shows, the page's own view. A body is laid out in no less than the page gives it at its own two sizes and drawn into what there is (`scale`): smaller in a small
/// side, and in a large one larger, by no more than the page itself is on a 13-inch screen (`EuclideousScaleToFit.growMax`). A taller side gives it more height, up to `maxH`. None of these frames depends on the tab that shows.
struct EuclideousPanelAlone: Equatable {
    var order: [EuclideousSeqTab]
    /// The tabs' row, and where each stands and is touched (in the row's own points); `tight`: a name wider than its part.
    var tabs: CGRect, parts: [EuclideousPhoneTabCell], tight: Bool
    /// Where the body is drawn, the size it is laid out at, and how much smaller it is drawn.
    var body: CGRect, bodySize: CGSize, scale: CGFloat

    static let tabH = EuclideousLanesAlone.tabH, toBody = EuclideousLanesAlone.toCard
    /// What a finger gets of a tab over and under its row: 44 in all. (Over it is the space under the side's own tabs, 8, of which their reach has 1.)
    static let up: CGFloat = 6, down: CGFloat = 3
    /// The body as the page has it at its landscape reference, 1190 × 726 (at the portrait one it is a little wider): everything in the three tabs is whole there.
    static let least: CGSize = { let box = euclideousPageLayout(size: EuclideousScaleToFit.landscapeRef, headerKind: .a).box; return euclideousSeqTabBodySize(panelWidth: box.width, panelHeight: box.height) }()
    /// More height than this it doesn't take: the rows would only grow taller and taller. (Drawn smaller, it may be laid out in as much as is this tall when drawn.)
    static let maxH: CGFloat = 350

    init(size: CGSize, order: [EuclideousSeqTab] = [.out, .ratch, .cc]) {
        typealias P = EuclideousPanelAlone
        typealias S = EuclideousLaneStripMetrics
        let n = CGFloat(max(1, order.count)), w = max(1, (size.width - 2 * S.containerInset - (n - 1) * S.segmentGap) / n)
        self.order = order
        tabs = CGRect(x: 0, y: 0, width: size.width, height: P.tabH)
        parts = order.indices.map { i in
            let x = S.containerInset + CGFloat(i) * (w + S.segmentGap), h0 = i == 0 ? 0 : x - S.segmentGap / 2, h1 = i == order.count - 1 ? size.width : x + w + S.segmentGap / 2
            return EuclideousPhoneTabCell(fill: CGRect(x: x, y: S.containerInset, width: w, height: P.tabH - 2 * S.containerInset), hit: CGRect(x: h0, y: -P.up, width: max(1, h1 - h0), height: P.up + P.tabH + P.down))
        }
        tight = order.contains { S.labelWidth($0.label.count) + 4 > w }
        let top = P.tabH + P.toBody, room = CGSize(width: max(1, size.width), height: max(1, size.height - top))
        scale = min(EuclideousScaleToFit.growMax, room.width / P.least.width, room.height / P.least.height)
        bodySize = CGSize(width: room.width / scale, height: min(P.maxH / min(1, scale), room.height / scale))
        body = CGRect(x: 0, y: top, width: room.width, height: bodySize.height * scale)
    }
}

// MARK: - one page, several windows

/// The places an instance's page is shown in: its own window, and a side of each Controller that shows a part of it. They all show one state, which the instance keeps (`FourfoldModel.of`). Here is only which of them are on screen, in the order they came:
/// the first looks at the engine for all, so that nothing is read twice and nothing stops while one is left. Held weakly: a window that went without a word is out.
struct FourfoldPageWindows {
    private struct Entry { weak var window: AnyObject?; var whole = true }
    private var entries: [Entry] = []
    private var known: [Entry] = []                                                                // every window that has ever said where it is
    var onScreen: [AnyObject] { entries.compactMap { $0.window } }
    var any: Bool { !onScreen.isEmpty }
    /// Is the page itself on screen, and not only parts of it?
    var whole: Bool { entries.contains { $0.whole && $0.window != nil } }
    /// On screen. A window that hasn't said is taken for one that is.
    func shows(_ w: AnyObject) -> Bool { onScreen.contains { $0 === w } || !known.contains { $0.window === w } }
    /// Is it this one that looks at the engine? With none on screen each may: a closed page still writes down what lands.
    func looks(_ w: AnyObject) -> Bool { onScreen.first.map { $0 === w } ?? true }
    func others(than w: AnyObject) -> Bool { onScreen.contains { $0 !== w } }
    private mutating func know(_ w: AnyObject) { known.removeAll { $0.window == nil || $0.window === w }; known.append(Entry(window: w)); entries.removeAll { $0.window == nil } }
    mutating func came(_ w: AnyObject, whole: Bool = true) { know(w); if !onScreen.contains(where: { $0 === w }) { entries.append(Entry(window: w, whole: whole)) } }
    mutating func went(_ w: AnyObject) { know(w); entries.removeAll { $0.window === w } }
}

/// What fingers hold on an instance's page, each view of it by itself (adversarial review 2026-12-26). The engine has one word for each of these. A finger that lifts in one window, or a window that closes, lets go of what IT held and of nothing else; where two windows hold the
/// same thing the later one has it, and the other's comes back when that lets go. With one window it is what that one holds.
struct FourfoldHolds {
    struct Cell: Equatable { var lane: Int, at: Int }
    struct Drum: Equatable { var selector: Int, note: Int }
    struct Held: Equatable {
        var test: Int?                                                                             // INPUTS TEST: a lane
        var cell: Cell?, pool: Cell?                                                               // a STACK cell heard alone; a DRUM POOL cell on every hit
        var drums: [Int: Drum] = [:]                                                               // DRUM HOLD, by lane
        var ribbons = [0, 0, 0]                                                                    // riff column, riff rank, stack rank (0: none)
        var solo: UInt8 = 0, parts: UInt8 = 0                                                      // lanes and parts under a finger
        var locks = [0, 0, 0, 0]                                                                   // fingers on a locked lane's controls, by lane
        var outKeys: [OutKeyHeld] = []                                                             // OUT GRID amendment 1 §4: the M and S keys under fingers, in the order they landed
        /// SCENES §3.4: the fingers that perform and edit nothing: they do not hold a REVERT off.
        var performing: Int { ribbons.filter { $0 > 0 }.count + drums.count + (cell == nil ? 0 : 1) + (test == nil ? 0 : 1) + (solo | parts == 0 ? 0 : 1) + outKeys.count }   // (OUT's M and S keys, §4.5: a held key doesn't delay a REVERT)
        /// Is something held that was not, or something else in its place? (A lift is no press.)
        func presses(since was: Held) -> Bool {
            (test != nil && test != was.test) || (cell != nil && cell != was.cell) || (pool != nil && pool != was.pool) || drums.contains { was.drums[$0.key] != $0.value }
                || zip(ribbons, was.ribbons).contains { $0 > 0 && $0 != $1 } || solo & ~was.solo != 0 || parts & ~was.parts != 0
                || outKeys.contains { k in !was.outKeys.contains { $0.key == k.key } }
        }
    }
    /// `place`: one view of the page, `whole` or a part of it. `window`: the window it is in, which can go without the view being told.
    private struct Entry { weak var place: AnyObject?; weak var window: AnyObject?; var whole: Bool, held = Held() }
    private var entries: [Entry] = []                                                              // the one pressed last is last
    private func latest<T>(_ f: (Held) -> T?) -> T? { for e in entries.reversed() where e.place != nil { if let v = f(e.held) { return v } }; return nil }
    /// What the engine is told.
    var all: Held {
        var h = Held(); let live = entries.filter { $0.place != nil }.map { $0.held }
        h.test = latest { $0.test }; h.cell = latest { $0.cell }; h.pool = latest { $0.pool }
        for lane in 0..<4 { h.drums[lane] = latest { $0.drums[lane] } }
        for i in 0..<3 { h.ribbons[i] = latest { $0.ribbons[i] > 0 ? $0.ribbons[i] : nil } ?? 0 }
        for e in live { h.solo |= e.solo; h.parts |= e.parts; for l in 0..<4 { h.locks[l] += e.locks[l] } }
        for e in live { for k in e.outKeys { h.outKeys.removeAll { $0.key == k.key }; h.outKeys.append(k) } }      // a key held in two windows is the later one's
        return h
    }
    func held(_ place: AnyObject) -> Held { entries.first { $0.place === place }?.held ?? Held() }
    /// How many of the fingers on the whole page only perform.
    var performingOnThePage: Int { entries.filter { $0.whole && $0.place != nil }.reduce(0) { $0 + $1.held.performing } }
    mutating func change(_ place: AnyObject, in window: AnyObject, whole: Bool = true, _ f: (inout Held) -> Void) {
        var e = entries.first { $0.place === place } ?? Entry(place: place, whole: whole); e.window = window; let was = e.held; f(&e.held)
        guard e.held != was else { return }
        entries.removeAll { $0.place == nil }
        if !e.held.presses(since: was), let i = entries.firstIndex(where: { $0.place === place }) { if e.held == Held() { entries.remove(at: i) } else { entries[i] = e }; return }
        entries.removeAll { $0.place === place }; entries.append(e)
    }
    mutating func gone(_ place: AnyObject) { entries.removeAll { $0.place == nil || $0.place === place } }
    mutating func gone(window: AnyObject) { entries.removeAll { $0.place == nil || $0.window == nil || $0.window === window } }
    /// OUT GRID amendment 1 §4.5: every press on OUT's keys ends, in every window, and nothing is stored (another session or preset has been loaded).
    mutating func letGoOutKeys() { for i in entries.indices { entries[i].held.outKeys = [] }; entries.removeAll { $0.held == Held() } }
    /// Unlocked, a lane has no finger to wait for.
    mutating func unlock(_ lane: Int) { for i in entries.indices { entries[i].held.locks[lane] = 0 } }
}

// MARK: - §4.12 frames

/// The window: two equal sides, 12 apart and 12 from its edges, each a selector over a card. Side by side, unless that would put a slot or a part of the settings row under 44: then stacked, left above right. In a window with room for 44 in neither
/// (a low and narrow one), whichever comes nearer.
struct FourfoldControllerLayout: Equatable {
    static let edge: CGFloat = 12, apart: CGFloat = 12, selectorH: CGFloat = 44, selectorGap: CGFloat = 8, listRowH: CGFloat = 44, floor: CGFloat = 44
    /// The settings row is 30 tall, as on Fourfold's own tab; to a finger it is 44.
    static let settingsReach = (floor - FourfoldScenesLayout.settingsH) / 2
    /// ↶ and ↷ of a side's instance (2026-12-26), at the end of its selector's row, 44 wide each. (§3.1 has the selector as wide as its side: the arrows take their place from it.)
    static let arrowsGap: CGFloat = 4
    var stacked: Bool
    var selectors: [CGRect]
    var cards: [CGRect]
    func undo(_ s: FourfoldControllerSide) -> CGRect { arrow(s, 2) }
    func redo(_ s: FourfoldControllerSide) -> CGRect { arrow(s, 1) }
    private func arrow(_ s: FourfoldControllerSide, _ fromTheEnd: CGFloat) -> CGRect { CGRect(x: cards[s.rawValue].maxX - fromTheEnd * Self.floor, y: selectors[s.rawValue].minY, width: Self.floor, height: Self.selectorH) }
    /// EMITTER TOGGLES (2027-01-02) §4.1: a side's row of four, under its selector and as wide as the side.
    static let emittersH: CGFloat = 44
    func emitters(_ s: FourfoldControllerSide) -> CGRect { let c = cards[s.rawValue]; return CGRect(x: c.minX, y: selectors[s.rawValue].maxY + Self.selectorGap, width: c.width, height: Self.emittersH) }
    /// A side's tabs stand where the page's grid panel has its RIFF | STACK row: beside the axis, the same distance from the panel's edge and from the grid. They are taller than that row (20 there), and to a finger 44: up over the gap under the selector.
    static let tabsH: CGFloat = 30, tabsUp: CGFloat = 13, tabsDown: CGFloat = 1, tabsGap: CGFloat = 8
    func tabs(_ s: FourfoldControllerSide) -> CGRect {
        typealias M = EuclideousRiffPanelMetrics
        let c = cards[s.rawValue], x = M.padding + euclideousRiffNoteLabelW(maxWidth: c.width) + M.labelGap
        return CGRect(x: c.minX + x, y: c.minY + M.padding, width: max(1, c.width - x - M.padding), height: Self.tabsH)
    }
    /// The page's own grid panel, in the whole width of a card: as much lower than the card's edge as the tabs are taller than the row the panel keeps free for its own (`above`), so that its grid begins where the tabs end.
    func grid(_ s: FourfoldControllerSide) -> (frame: CGRect, above: CGFloat) {
        let c = cards[s.rawValue]
        func above(_ row: CGFloat) -> CGFloat { max(0, Self.tabsH - row) }
        let row = euclideousRiffPanelLayout(box: CGSize(width: c.width, height: max(1, c.height - above(EuclideousRiffPanelMetrics.tabRowH)))).tabRowH      // (its row is lower in a low box)
        return (CGRect(x: c.minX, y: c.minY + above(row), width: c.width, height: max(1, c.height - above(row))), above(row))
    }
    /// The scenes' own space inside a card, as in Fourfold's tab. `FourfoldScenesLayout` counts its top from the strip above it there; here the settings row stands 8 under the tabs.
    func body(_ s: FourfoldControllerSide) -> CGRect {
        let c = cards[s.rawValue], pad = FourfoldScenesLayout.panelPad, top = tabs(s).maxY + Self.tabsGap - FourfoldScenesLayout.stripGap
        return CGRect(x: c.minX + pad, y: top, width: max(1, c.width - 2 * pad), height: max(1, c.maxY - pad - top))
    }
    private var scenes: FourfoldScenesLayout { FourfoldScenesLayout(body: body(.left).size, rec: false) }
    /// The slots, and the parts of the settings row as wide as they are (NOW and BAR are half the switch each).
    private var slot: CGFloat { scenes.slots.map { min($0.width, $0.height) }.min() ?? 0 }
    private var setting: CGFloat { let l = scenes; return min((l.switchRect.width - 2) / 2, (l.playheadsRect.width - 2) / 2, l.revertRect.width) }
    var smallestTarget: CGFloat { min(slot, setting) }
    /// The lanes' space inside a card: as wide as the scenes' and under the tabs, to the card's foot.
    func lanes(_ s: FourfoldControllerSide) -> CGRect {
        let c = cards[s.rawValue], pad = FourfoldScenesLayout.panelPad, top = tabs(s).maxY + Self.tabsGap
        return CGRect(x: c.minX + pad, y: top, width: max(1, c.width - 2 * pad), height: max(1, c.maxY - pad - top))
    }
    /// The panel's space inside a card (OUT, 2026-12-26): the lanes' own.
    func panel(_ s: FourfoldControllerSide) -> CGRect { lanes(s) }
    /// What is under its size all the same (§4.12: reported, never shrunk): a toggle or a slot or a setting under 44, a word wider than its part, a thumbnail that reaches its slot's number, a tab under 44; LANES: a lane's number under 44, a chosen lane's row left out, a
    /// tab's name wider than its part, or a card under four fifths of what it asks for; OUT: its body under four fifths of what it asks for, or a tab's name wider than its part.
    enum Flag: String { case toggle, slot, setting, word, thumb, tab, lanes, panel }
    var flags: [Flag] {
        let f = scenes.floors, one = EuclideousLanesAlone(size: lanes(.left).size, lane: 0, tab: .notes), out = EuclideousPanelAlone(size: panel(.left).size)
        return (FourfoldEmitterRowFrames(width: cards[0].width).toggles[0].width < Self.floor ? [.toggle] : []) + (slot < Self.floor ? [.slot] : []) + (setting < Self.floor ? [.setting] : []) + (f.contains(.settingsText) ? [.word] : []) + (f.contains(.thumbOverNumber) ? [.thumb] : [])
            + (FourfoldControllerTabRow(width: tabs(.left).width, drum: false).tight ? [.tab] : []) + (one.scale < 0.8 || one.rows[0] == nil || one.tight || one.numbers[0].height < Self.floor ? [.lanes] : [])
            + (out.scale < 0.8 || out.tight ? [.panel] : [])
    }

    init(size: CGSize) {
        let beside = FourfoldControllerLayout(size: size, stacked: false), stacked = FourfoldControllerLayout(size: size, stacked: true)
        self = beside.smallestTarget >= Self.floor || beside.smallestTarget >= stacked.smallestTarget ? beside : stacked
    }
    init(size: CGSize, stacked: Bool) {
        typealias L = FourfoldControllerLayout
        let w = max(1, size.width - 2 * L.edge), h = max(1, size.height - 2 * L.edge)
        let side = stacked ? CGSize(width: w, height: max(1, (h - L.apart) / 2)) : CGSize(width: max(1, (w - L.apart) / 2), height: h)
        let origins = [CGPoint(x: L.edge, y: L.edge), stacked ? CGPoint(x: L.edge, y: L.edge + side.height + L.apart) : CGPoint(x: L.edge + side.width + L.apart, y: L.edge)]
        self.stacked = stacked
        selectors = origins.map { CGRect(origin: $0, size: CGSize(width: max(1, side.width - 2 * L.floor - L.arrowsGap), height: L.selectorH)) }
        let top = L.selectorH + L.selectorGap + L.emittersH + L.selectorGap
        cards = origins.map { CGRect(x: $0.x, y: $0.y + top, width: side.width, height: max(1, side.height - top)) }
    }
    /// The open menu hangs under its selector, as wide as its side: as tall as its rows (and, in a dev build, the readout under them), and no further than the window's edge (it scrolls).
    func menu(_ s: FourfoldControllerSide, rows: Int, extra: CGFloat = 0, in size: CGSize) -> CGRect {
        let a = selectors[s.rawValue], y = a.maxY + 4
        return CGRect(x: a.minX, y: y, width: cards[s.rawValue].width, height: min(CGFloat(max(1, rows)) * (FourfoldControllerLayout.listRowH + 2) + 6 + extra, max(FourfoldControllerLayout.listRowH, size.height - FourfoldControllerLayout.edge - y)))
    }
}

// MARK: - §5 TIME: the arithmetic

#if DEBUG
/// The times of one run, in milliseconds, by what was edited and by whose road it went: the median and the worst of each, and how far the Controller's road is behind the page's (§5.4: 2 ms at the median, 8 at the worst).
struct FourfoldTimesTable: Equatable {
    enum Kind: String, CaseIterable { case scene = "NOW", hits = "HITS", riff = "RIFF" }
    enum Road: String, CaseIterable { case page, controller }
    struct Spread: Equatable { var median: Double, worst: Double }
    /// Where the time of an edit went (§5.4: say what is busy): in the call itself, until the main thread had the new snapshot ready, until the render thread took it.
    enum Part: Int, CaseIterable { case call, main, audio }
    private var taken: [Kind: [Road: [Double]]] = [:], went: [Kind: [Road: [[Double]]]] = [:]
    mutating func add(_ ms: Double, _ k: Kind, _ r: Road, parts: [Double]? = nil) {
        taken[k, default: [:]][r, default: []].append(ms)
        if let parts, parts.count == Part.allCases.count { for (i, p) in parts.enumerated() { went[k, default: [:]][r, default: [[], [], []]][i].append(p) } }
    }
    private static func median(_ v: [Double]) -> Double? { let t = v.sorted(); return t.isEmpty ? nil : (t[(t.count - 1) / 2] + t[t.count / 2]) / 2 }
    func spread(_ k: Kind, _ r: Road) -> Spread? { taken[k]?[r].flatMap { t in Self.median(t).map { Spread(median: $0, worst: t.max()!) } } }
    /// The medians of the parts; nil: not measured (a scene has none: it waits for its own 60 ms).
    func parts(_ k: Kind, _ r: Road) -> [Double]? { went[k]?[r].map { $0.compactMap(Self.median) } }
    /// The Controller's less the page's. nil: one of them has not run.
    func behind(_ k: Kind) -> Spread? { spread(k, .controller).flatMap { c in spread(k, .page).map { Spread(median: c.median - $0.median, worst: c.worst - $0.worst) } } }
    func meetsTarget(_ k: Kind) -> Bool? { behind(k).map { $0.median <= 2 && $0.worst <= 8 } }
    var lines: [String] {
        func n(_ v: Double) -> String { String(format: "%5.1f", v) }
        return Kind.allCases.compactMap { k in
            let s = Road.allCases.compactMap { r in spread(k, r).map { "\(r.rawValue) \(n($0.median)) \(n($0.worst))" } }
            return s.isEmpty ? nil : k.rawValue.padding(toLength: 5, withPad: " ", startingAt: 0) + s.joined(separator: "  ") + (meetsTarget(k).map { $0 ? "  ok" : "  SLOWER" } ?? "")
        } + Kind.allCases.flatMap { k in Road.allCases.compactMap { r in parts(k, r).map { p in "\(k.rawValue.padding(toLength: 5, withPad: " ", startingAt: 0))\(r.rawValue): " + zip(Part.allCases, p).map { "\($0)\(n($1))" }.joined(separator: "  ") } } }
    }
}
#endif
