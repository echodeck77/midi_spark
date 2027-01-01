//  OutStage.swift
//  OUT GRID, AMENDMENT 1 (Docs/ferry-out-grid-amend-1.md) §9 test 13 and §6.3: the OUT tab's keys layout in set states, as pictures.
//    sh Scripts/fourfold-harness/run.sh --outkeys states1|states2|minis-drums|minis-melodic [--drum] [--light]      a picture: build/fourfold-harness/outkeys-<page>[-drum][-light].png
//  `states1` and `states2` are the panel of the ferry's reference, 380.5 × 319, in the twelve states test 13 lists. `minis-…` is the same layout at the Minis' view sizes (§6.3: for Paul to decide by; it is built into neither Mini).
//  Every board is the REAL `OutGridView`, given a hand-made session, the keys tapped as a finger would tap them (`OutKeysDoc.tap`), and hand-made notes: a held note where a bar should stand lit, so the same frame at every launch.
//  The picture is the stage's own, at the screen's own pixels (two a point), as `StripStage`'s is. What it cannot show is the page's own wiring: the UI tests' screenshots of the real page go beside these.

import SwiftUI
import UIKit

struct OutStage: View {
    private static func has(_ a: String) -> Bool { CommandLine.arguments.contains(a) }
    private static let page: String = CommandLine.arguments.firstIndex(of: "--outkeys").flatMap { CommandLine.arguments.count > $0 + 1 ? CommandLine.arguments[$0 + 1] : nil } ?? "states1"
    private static let appearance: Int = { let v = has("--light") ? FourfoldAppearance.light.rawValue : FourfoldAppearance.dark.rawValue; UserDefaults.standard.set(v, forKey: FourfoldAppearance.key); return v }()
    private static var name: String { "outkeys-\(page)\(has("--drum") ? "-drum" : "")\(has("--light") ? "-light" : "")" }

    /// One board: a panel of `content` points below its tab strip (or with none, as a Mini's view), a session, and what plays.
    struct Board {
        var name: String
        var content = CGSize(width: 364.5, height: 279)
        var tabRow = true
        var drum = false
        var keys: [OutKey] = []                              // tapped in this order on the "all four outputs" session
        var playing = true
        var unrouteD = false                                 // nothing is sent to output D
        var painted: [Int: UInt16] = [:]                     // output: the cells an old session painted (bit i = cell i sounds)
        var headers = false                                  // the first ferry's layout (the `cost` page: what was drawn before)
        var busy = false                                     // every part holds a note on every output it is sent to
        var panel: CGSize { CGSize(width: content.width + 16, height: content.height + 16 + (tabRow ? 24 : 0)) }
    }
    private static var boards: [Board] {
        let d = has("--drum")
        switch page {
        case "states2":
            // (revised 2026-12-30, test 13's list: a solo on one edge puts out the other's, so no board has an S on both)
            return [Board(name: "S on a half", drum: d, keys: [.halfSolo(0)]),
                    Board(name: "S on two halves", drum: d, keys: [.halfSolo(0), .halfSolo(5)]),
                    Board(name: "S on an output", drum: d, keys: [.outSolo(2)]),
                    Board(name: "S on an output with M on a half", drum: d, keys: [.outSolo(2), .halfPlay(4)]),
                    Board(name: "an output with nothing routed (D)", drum: d, unrouteD: true),
                    Board(name: "painted mutes on B and D", drum: d, painted: [1: 0b0111_0111_0111_0111, 3: 0b1111_0000_1111_0000])]
        case "cost":      // test 16: four busy outputs, in the layout there was and in the keys' layout, side by side; the stage prints what each costs to draw
            return [Board(name: "before: the headers' layout, four busy outputs", drum: d, headers: true, busy: true), Board(name: "after: the keys' layout, four busy outputs", drum: d, busy: true)]
        case "minis-drums":
            return [Board(name: "Mini Drums upright, 378 × 289", content: CGSize(width: 378, height: 289), tabRow: false, drum: true, keys: [.halfPlay(3), .outSolo(1)]),
                    Board(name: "Mini Drums on its side, 360 × 292", content: CGSize(width: 360, height: 292), tabRow: false, drum: true),
                    Board(name: "Mini Drums strip, 480 × 250", content: CGSize(width: 480, height: 250), tabRow: false, drum: true, keys: [.halfSolo(2)])]
        case "minis-melodic":
            return [Board(name: "Mini Melodic upright, 346 × 330", content: CGSize(width: 346, height: 330), tabRow: false, keys: [.halfPlay(3), .outSolo(1)]),
                    Board(name: "Mini Melodic upright (wide), 378 × 330", content: CGSize(width: 378, height: 330), tabRow: false),
                    Board(name: "Mini Melodic on its side, 360 × 338", content: CGSize(width: 360, height: 338), tabRow: false, keys: [.halfSolo(2)]),
                    Board(name: "Mini Melodic strip, 500 × 250", content: CGSize(width: 500, height: 250), tabRow: false)]
        default:
            return [Board(name: "at rest", drum: d, playing: false),
                    Board(name: "playing", drum: d),
                    Board(name: "M on a half", drum: d, keys: [.halfPlay(2)]),
                    Board(name: "M on both halves of a lane", drum: d, keys: [.halfPlay(2), .halfPlay(3)]),
                    Board(name: "M on an output", drum: d, keys: [.outMute(1)]),
                    Board(name: "M on a half and an output", drum: d, keys: [.halfPlay(2), .outMute(1)])]
        }
    }

    // MARK: a board's session

    /// Each part's outputs on the "all four outputs" boards.
    private static let routes: [[Int]] = [[0], [0, 1], [1], [1, 2], [2, 3], [0], [3], [1, 3]]
    private static let ranksInPlay: [UInt8] = [0b1011_0101, 0b0001_0100, 0b1111_1111, 0b0100_1001, 0b0011_0110, 0b1000_0001, 0b0101_0101, 0b0010_1100]
    private static func doc(_ b: Board) -> OutKeysDoc {
        var lines = Array(PluginState.makeInit().euclideousLinesResolved.prefix(4))
        for lane in 0..<4 {
            var l = lines[lane]
            l.laneMode = b.drum ? .drum : .melodic; l.enabled = true; l.riffOn = true; l.notesOn = true
            if b.drum { l.swapOn = true } else { var order = EuclideousLitOrder(); for r in 0..<8 where ranksInPlay[2 * lane + 1] & (UInt8(1) << UInt8(r)) != 0 { order.append(r) }; l.setLitOrder(order) }
            func mask(_ p: Int) -> UInt8 { routes[p].reduce(UInt8(0)) { b.unrouteD && $1 == 3 ? $0 : $0 | UInt8(1) << UInt8($1) } }
            l.riffOutMask = mask(2 * lane); l.notesOutMask = mask(2 * lane + 1)
            lines[lane] = l
        }
        var mutes = EuclideousOutputMutes()
        for (o, cells) in b.painted { mutes[o] = EuclideousOutputMute(cells16: cells, passes: 1, muteUnit: 1) }
        var d = OutKeysDoc(lines: lines, mutes: mutes)
        for k in b.keys { d.tap(k) }
        return d
    }
    private static func state(_ b: Board, _ d: OutKeysDoc) -> OutGridState {
        outGridState(lines: d.lines, masters: d.masters, mutes: d.mutes, soloSilenced: { euclideousPartSoloSilences(lane: $0, part: $1, soloMask: 0, partMask: d.soloedParts) },
                     ranks: { ranksInPlay[2 * $0 + ($1 ? 1 : 0)] }, outSolo: d.soloedOutputs, soloedParts: d.soloedParts, layout: b.headers ? .headers : .keys)
    }
    /// The notes: every part that plays has sent one that has ended (its name and gate line stay); on a playing board every other part holds one now. An output's mute holds a note back, as the engine's feed says it.
    private static func live(_ b: Board, _ d: OutKeysDoc) -> OutGridLive {
        let live = OutGridLive(), now = Date().timeIntervalSinceReferenceDate, heard = d.heard().mutes
        let names = ["C3", "E\u{266D}3", "G3", "B\u{266D}2", "D4", "F3", "A3", "C4"], drums: [UInt8] = [36, 42, 38, 46, 45, 39, 37, 51]
        var records: [NoteRollRecord] = []
        for p in 0..<8 {
            let lane = p / 2, second = p % 2 == 1, l = d.lines[lane]
            guard outPartPlays(l, second: second, masters: d.masters), !euclideousPartSoloSilences(lane: lane, part: p % 2, soloMask: 0, partMask: d.soloedParts) else { continue }
            let routed = second ? l.notesOutMaskResolved(lane: lane) : l.riffOutMaskResolved(lane: lane)
            var outs: UInt8 = 0, muted: UInt8 = 0
            for o in 0..<4 where routed & (UInt8(1) << UInt8(o)) != 0 { if heard[o].isFullyMuted { muted |= UInt8(1) << UInt8(o) } else { outs |= UInt8(1) << UInt8(o) } }
            let inPlay = (1...8).filter { ranksInPlay[p] & (UInt8(1) << UInt8($0 - 1)) != 0 }, rank = UInt8(b.drum && !second ? 0 : inPlay[p % inPlay.count]), pitch = b.drum ? drums[p] : UInt8(48 + 3 * p)
            let kit: UInt8 = b.drum && second ? rank : 0, drumFlag: UInt8 = b.drum && second ? NoteRollRecord.secondDrumFlag : 0
            records.append(NoteRollRecord(onBeat: -3 - Double(p) * 0.25, length: [0.2, 0.9, 0.05, 2.5, 0.5, 0.1, 1.5, 0.3][p], pitch: pitch, velocity: UInt8(60 + 8 * p), part: UInt8(p), flags: outs | drumFlag, rank: b.drum ? 0 : rank, kitRank: kit, mutedOuts: muted))
            if b.playing, b.busy || p % 2 == 0 || p == 3 {
                let r2 = UInt8(b.drum && !second ? 0 : inPlay[(p + 1) % inPlay.count])
                records.append(NoteRollRecord(onBeat: -0.3, length: .infinity, pitch: pitch, velocity: UInt8(127 - 12 * p), part: UInt8(p), flags: outs | drumFlag | NoteRollRecord.heldFlag, rank: b.drum ? 0 : r2, kitRank: b.drum && second ? r2 : 0, mutedOuts: muted))
            }
        }
        let feed = OutGridFeed(beat: 0, at: now, tempo: 120, drum: [Bool](repeating: b.drum, count: 4), mutes: d.mutes, masters: d.masters, name: { lane, pitch in names[Int(pitch) % names.count] }, kitRank: { _, _ in 0 })
        live.poll(records, feed: feed, now: now, playing: true, lines: d.lines)
        return live
    }

    // MARK: the boards

    private struct BoardView: View {
        let b: Board, d: OutKeysDoc, s: OutGridState, live: OutGridLive
        init(_ b: Board) { self.b = b; d = OutStage.doc(b); s = OutStage.state(b, d); live = OutStage.live(b, d) }
        var body: some View {
            let f = b.headers ? outGridFrames(panel: b.panel, tabRow: b.tabRow) : outKeyFrames(panel: b.panel, tabRow: b.tabRow)
            VStack(alignment: .leading, spacing: 3) {
                Text("\(b.name)\(f.underFloor ? "  \u{00B7} UNDER A FLOOR" : (f.outKeyW < 34 || f.letterW < 18 ? "  \u{00B7} 1.10 gave way" : ""))").font(.system(size: 10, design: .monospaced)).foregroundColor(.gray)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 12).fill(Color(hex: FourfoldStyle.card))
                    if b.tabRow { tabs.offset(x: 8, y: 8) }
                    OutGridView(frames: f, state: s, live: live, names: live.names, accents: (0..<4).map { Color(hex: FourfoldLaneTone.dark[$0]) }, isLive: b.playing,
                                cellAt: { o, _ in b.playing && b.painted[o] != nil ? 5 : nil }, want: { _ in nil }, tap: { _, _ in })
                        .offset(x: f.origin.x, y: f.origin.y)
                }
                .frame(width: b.panel.width, height: b.panel.height, alignment: .topLeading)
                .clipShape(RoundedRectangle(cornerRadius: 12))      // (a view with no strip of its own begins at the card's corner: the OUT column's ground ends with the card)
            }
        }
        /// The panel's own tab strip, as built, with OUT chosen (drawn by the harness: the page's is private to it).
        private var tabs: some View {
            HStack(spacing: 4) {
                ForEach(["OUT", "RATCH", "CC", "SCENES"], id: \.self) { t in
                    Text(t).font(.system(size: 10, weight: .heavy)).foregroundColor(Color(hex: t == "OUT" ? FourfoldStyle.selectedInk : FourfoldStyle.label))
                        .frame(width: (b.content.width - 12) / 4, height: 20).background(RoundedRectangle(cornerRadius: 10).fill(t == "OUT" ? Color(hex: FourfoldStyle.selectedFill) : Color.clear))
                }
            }
        }
    }

    /// The stage's own picture, written to the app's temporary folder (a folder of the Mac's under a simulator); `run.sh` copies it out. At the screen's own pixels.
    private static func writePicture() {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap { $0.windows }
        guard let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first else { print("OUTKEYS png: none (no window)"); return }
        let format = UIGraphicsImageRendererFormat(); format.scale = window.screen.scale; format.opaque = true; format.preferredRange = .standard
        let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: true) }
        let url = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("\(name).png")
        do {
            guard let png = image.pngData() else { print("OUTKEYS png: none (no data)"); return }
            try png.write(to: url)
            print("OUTKEYS png: \(url.path)")
            print("OUTKEYS png size: window \(Int(window.bounds.width)) x \(Int(window.bounds.height)) pt at \(format.scale)x")
        } catch { print("OUTKEYS png: none (\(error))") }
    }
    private var rows: [[Board]] {
        let all = Self.boards
        if Self.page == "minis-drums" { return [Array(all.prefix(2)), Array(all.suffix(1))] }
        if Self.page == "minis-melodic" { return [Array(all.prefix(2)), Array(all.suffix(2))] }
        return [Array(all.prefix(3)), Array(all.suffix(from: min(3, all.count)))]
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("OUT GRID amendment 1 \u{00B7} \(Self.page)\(Self.has("--drum") ? " \u{00B7} drum" : "")\(Self.has("--light") ? " \u{00B7} light" : "")").font(.system(size: 11, design: .monospaced)).foregroundColor(.gray)
            ForEach(rows.indices, id: \.self) { r in
                HStack(alignment: .top, spacing: 14) { ForEach(rows[r].indices, id: \.self) { BoardView(rows[r][$0]) } }
            }
            Spacer(minLength: 0)
        }
        .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(tone: FourfoldStyle.Tone.pageGround).ignoresSafeArea())
        .background(FourfoldAppearanceAnchor(raw: Self.appearance).frame(width: 0, height: 0))
        .onAppear {
            print("OUTKEYS on stage: \(Self.page), \(Self.boards.count) boards")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { Self.writePicture() }
            #if DEBUG
            if Self.page == "cost" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) { OutGridDrawProbe.seconds = [0, 0]; OutGridDrawProbe.draws = [0, 0]; OutGridDrawProbe.enabled = true }       // after the launch has settled
                DispatchQueue.main.asyncAfter(deadline: .now() + 23) {
                    for (i, name) in ["headers", "keys"].enumerated() { print("OUTKEYS cost \(name): \(String(format: "%.1f", OutGridDrawProbe.seconds[i] / Double(max(1, OutGridDrawProbe.draws[i])) * 1e6)) us a draw over \(OutGridDrawProbe.draws[i]) draws in 20 s") }
                    print("OUTKEYS cost done")
                }
            }
            #endif
        }
    }
}
