//  ControllerModel.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24, `Docs/ferry-controller.md`) §3, §4.12: everything the Controller's window decides that needs no view and no audio unit: which two instances it shows, what they are called, what its host saves, and every
//  frame. Foundation + CoreGraphics only; the view paints it.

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
    var seen: [String: Int] = [:]
    return reads.indices.map { n in
        guard reads.filter({ $0 == reads[n] }).count > 1 else { return names[n] }
        seen[reads[n], default: 0] += 1
        return "\(names[n]) \(seen[reads[n]]!)"
    }
}

enum FourfoldControllerSide: Int, CaseIterable { case left = 0, right; var other: FourfoldControllerSide { self == .left ? .right : .left } }

/// §3.3 to §3.6: the two sides and what each has chosen. A choice is an ID; the instance it belongs to may not be there yet, or may have gone.
struct FourfoldControllerChoice: Equatable {
    private(set) var ids: [String?] = [nil, nil]                                                   // nil: this side has never had a choice
    private var keys: [ObjectIdentifier?] = [nil, nil]                                             // the instance each is connected to; nil as soon as it is off the list, for a new one can be made in memory just where it was

    /// §3.5: as the host saved it. What is not an ID of ours was never a choice.
    init(saved: [String: Any]? = nil) {
        ids = ["left", "right"].map { FourfoldInstanceID.valid(saved?[$0]) }
        if ids[0] != nil, ids[0] == ids[1] { ids[1] = nil }                                        // (one instance is never on both sides)
    }
    /// §1, §3.5: all that a Controller saves.
    var saved: [String: Any] { var s: [String: Any] = [:]; if let l = ids[0] { s["left"] = l }; if let r = ids[1] { s["right"] = r }; return s }

    func id(_ s: FourfoldControllerSide) -> String? { ids[s.rawValue] }
    /// The instance on a side, if it is there: nil reads "–".
    func connected(_ s: FourfoldControllerSide, in list: [FourfoldControllerInstance]) -> FourfoldControllerInstance? { ids[s.rawValue].flatMap { id in list.first { $0.id == id } } }

    /// The list has changed. A side follows its instance to a new ID, and one that has never had a choice fills itself (§3.4); a side that has one waits for it, and never takes another in its place.
    mutating func update(_ list: [FourfoldControllerInstance]) {
        for i in 0..<2 where ids[i] != nil && !list.contains(where: { $0.id == ids[i] }) { if let k = keys[i], let now = list.first(where: { $0.key == k }), !ids.contains(now.id) { ids[i] = now.id } }
        // §3.4: the left takes the first MELODIC instance, the right the first DRUM one; if only one mode is there, the first two, left then right. (An instance is on one side only: where the rule names the other side's, the first that is free.)
        let oneMode = Set(list.map { $0.drum }).count < 2
        for i in 0..<2 where ids[i] == nil {
            let free = list.filter { !ids.contains($0.id) }
            ids[i] = (oneMode ? free.first : free.first { $0.drum == (i == 1) } ?? free.first)?.id
        }
        for s in FourfoldControllerSide.allCases { keys[s.rawValue] = connected(s, in: list)?.key }
    }
    /// §3.3: chosen from the menu. Choosing the instance on the other side swaps the sides.
    mutating func choose(_ id: String, _ s: FourfoldControllerSide, in list: [FourfoldControllerInstance]) {
        guard list.contains(where: { $0.id == id }) else { return }
        let me = s.rawValue, other = s.other.rawValue
        if ids[other] == id { ids.swapAt(0, 1); keys.swapAt(0, 1) } else { ids[me] = id; keys[me] = nil }
        update(list)
    }
}

// MARK: - §4.12 frames

/// The window: two equal sides, 12 apart and 12 from its edges, each a selector over a card. Side by side, unless that would put a slot or a part of the settings row under 44: then stacked, left above right. In a window with room for 44 in neither
/// (a low and narrow one), whichever comes nearer.
struct FourfoldControllerLayout: Equatable {
    static let edge: CGFloat = 12, apart: CGFloat = 12, selectorH: CGFloat = 44, selectorGap: CGFloat = 8, listRowH: CGFloat = 44, floor: CGFloat = 44
    /// The settings row is 30 tall, as on Fourfold's own tab; to a finger it is 44.
    static let settingsReach = (floor - FourfoldScenesLayout.settingsH) / 2
    var stacked: Bool
    var selectors: [CGRect]
    var cards: [CGRect]
    /// The scenes' own space inside a card, as in Fourfold's tab. `FourfoldScenesLayout` counts its top from the strip above it there; here it is the card's edge, 10 above the settings row as 10 below the slots.
    func body(_ s: FourfoldControllerSide) -> CGRect {
        let c = cards[s.rawValue], pad = FourfoldScenesLayout.panelPad, up = FourfoldScenesLayout.stripGap
        return CGRect(x: c.minX + pad, y: c.minY + pad - up, width: max(1, c.width - 2 * pad), height: max(1, c.height - 2 * pad + up))
    }
    private var scenes: FourfoldScenesLayout { FourfoldScenesLayout(body: body(.left).size, rec: false) }
    /// The slots, and the parts of the settings row as wide as they are (NOW and BAR are half the switch each).
    private var slot: CGFloat { scenes.slots.map { min($0.width, $0.height) }.min() ?? 0 }
    private var setting: CGFloat { let l = scenes; return min((l.switchRect.width - 2) / 2, (l.playheadsRect.width - 2) / 2, l.revertRect.width) }
    var smallestTarget: CGFloat { min(slot, setting) }
    /// What is under its size all the same (§4.12: reported, never shrunk): a slot or a setting under 44, a word wider than its part, a thumbnail that reaches its slot's number.
    enum Flag: String { case slot, setting, word, thumb }
    var flags: [Flag] {
        let f = scenes.floors
        return (slot < Self.floor ? [.slot] : []) + (setting < Self.floor ? [.setting] : []) + (f.contains(.settingsText) ? [.word] : []) + (f.contains(.thumbOverNumber) ? [.thumb] : [])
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
        selectors = origins.map { CGRect(origin: $0, size: CGSize(width: side.width, height: L.selectorH)) }
        cards = origins.map { CGRect(x: $0.x, y: $0.y + L.selectorH + L.selectorGap, width: side.width, height: max(1, side.height - L.selectorH - L.selectorGap)) }
    }
    /// The open menu hangs under its selector: as tall as its rows (and, in a dev build, the readout under them), and no further than the window's edge (it scrolls).
    func menu(_ s: FourfoldControllerSide, rows: Int, extra: CGFloat = 0, in size: CGSize) -> CGRect {
        let a = selectors[s.rawValue], y = a.maxY + 4
        return CGRect(x: a.minX, y: y, width: a.width, height: min(CGFloat(max(1, rows)) * (FourfoldControllerLayout.listRowH + 2) + 6 + extra, max(FourfoldControllerLayout.listRowH, size.height - FourfoldControllerLayout.edge - y)))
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
