//  LaneRatchetUI.swift — DRUM RATCH ON THE LANES (Docs/ferry-drum-ratch-lanes.md) §4: the RATCH lane tab's frames, the lane strip's ticks and the flare — pure, so the views only place and paint and the tests read the same figures.
//  Frames are in the tab BODY's coordinates (the box under a lane card's top row: 360.67 × 233 on the 380.67 × 301 reference card, whose top-left is the body's (−10, −58)).

import Foundation
import CoreGraphics

/// §1.5 which part's settings are open on a lane (view state).
enum LaneRatchetOpen: UInt8, Equatable { case none = 0, drum = 1, kit = 2 }
enum LaneRatchetPartMode: Equatable { case closed, slim, open }

/// One part's frames. `values`: STEPS · HITS · OFFSET · CHANCE (closed) and RESTART after them (open); none when slim. `chips`: the ×2 ×3 ×4 group of a closed part. `rows`: STRIKES, SPREAD, VEL of an open part.
struct LaneRatchetPartFrames: Equatable {
    struct Row: Equatable { var key: CGRect, segments: CGRect, control: CGRect }
    var mode: LaneRatchetPartMode
    var part: CGRect
    var toggle: CGRect, strip: CGRect, settings: CGRect
    var values: [CGRect] = []
    var chips: CGRect? = nil
    var rows: [Row] = []
    /// A slim part's three controls keep their look at 26 pt and take touches over this much more above and below (never over another control).
    var touchUp: CGFloat = 0, touchDown: CGFloat = 0
}
struct LaneRatchetFrames: Equatable { var drum: LaneRatchetPartFrames, kit: LaneRatchetPartFrames
    subscript(part: Int) -> LaneRatchetPartFrames { part == 0 ? drum : kit } }

enum LaneRatchetMetrics {
    static let reference = CGSize(width: 360.67, height: 233)
    static let buttonW: CGFloat = 44, gap: CGFloat = 4, radius: CGFloat = 6.5
    static let top: CGFloat = 7, closedH: CGFloat = 102, closedStripH: CGFloat = 64, closedGap: CGFloat = 16, valuesH: CGFloat = 32, chipsW: CGFloat = 122, chipGap: CGFloat = 3
    static let openH: CGFloat = 184, openStripH: CGFloat = 56, slimH: CGFloat = 26, rowH: CGFloat = 26, segmentsW: CGFloat = 208, segmentGap: CGFloat = 2.5
    static let closedStripFloor: CGFloat = 36, openStripFloor: CGFloat = 40
    /// §4.6 the pattern strip's own padding: 4.5 at the sides (2.5 above 12 steps), 5 top and bottom.
    static func stripPad(steps: Int) -> CGSize { CGSize(width: steps > 12 ? 2.5 : 4.5, height: 5) }
    /// §4.9 a tick: 2 wide, 5 tall, 1.5 apart, radius 0.5.
    static let tickW: CGFloat = 2, tickH: CGFloat = 5, tickGap: CGFloat = 1.5, tickRadius: CGFloat = 0.5
    static let offDim = 0.42
}

/// §4.4–§4.7, §4.12 every frame of the tab for a body of `body` size. A body shorter (or taller) than the reference takes (or gives) the difference in the pattern strips: closed never under 36, open never under 40;
/// `fits` is false when it still does not fit (reported, never shrunk further).
func laneRatchetFrames(body: CGSize, open: LaneRatchetOpen) -> (frames: LaneRatchetFrames, fits: Bool) {
    typealias M = LaneRatchetMetrics
    let W = max(1, body.width), dH = body.height - M.reference.height
    let stripX = M.buttonW + M.gap, stripW = max(1, W - 2 * (M.buttonW + M.gap)), setX = W - M.buttonW
    func closed(y: CGFloat, stripH: CGFloat) -> LaneRatchetPartFrames {
        let h = stripH + 6 + M.valuesH, vy = y + stripH + 6
        let valuesW = max(1, stripW - M.chipsW - 6), cw = valuesW / 4
        return LaneRatchetPartFrames(mode: .closed, part: CGRect(x: 0, y: y, width: W, height: h), toggle: CGRect(x: 0, y: y, width: M.buttonW, height: h), strip: CGRect(x: stripX, y: y, width: stripW, height: stripH),
                                     settings: CGRect(x: setX, y: y, width: M.buttonW, height: h), values: (0..<4).map { CGRect(x: stripX + CGFloat($0) * cw, y: vy, width: cw, height: M.valuesH) },
                                     chips: CGRect(x: stripX + valuesW + 6, y: vy, width: M.chipsW, height: M.valuesH))
    }
    func slim(y: CGFloat, up: CGFloat, down: CGFloat) -> LaneRatchetPartFrames {
        LaneRatchetPartFrames(mode: .slim, part: CGRect(x: 0, y: y, width: W, height: M.slimH), toggle: CGRect(x: 0, y: y, width: M.buttonW, height: M.slimH), strip: CGRect(x: stripX, y: y, width: stripW, height: M.slimH),
                              settings: CGRect(x: setX, y: y, width: M.buttonW, height: M.slimH), touchUp: up, touchDown: down)
    }
    func opened(y: CGFloat, stripH: CGFloat) -> LaneRatchetPartFrames {
        let vy = y + stripH + 5, cw = (W - stripX) / 5, controlX = stripX + M.segmentsW + 6
        let rows = (0..<3).map { k -> LaneRatchetPartFrames.Row in
            let ry = vy + M.valuesH + 5 + CGFloat(k) * (M.rowH + 4)
            return .init(key: CGRect(x: 0, y: ry, width: M.buttonW, height: M.rowH), segments: CGRect(x: stripX, y: ry, width: M.segmentsW, height: M.rowH), control: CGRect(x: controlX, y: ry, width: max(1, W - controlX), height: M.rowH))
        }
        return LaneRatchetPartFrames(mode: .open, part: CGRect(x: 0, y: y, width: W, height: rows[2].key.maxY - y), toggle: CGRect(x: 0, y: y, width: M.buttonW, height: stripH), strip: CGRect(x: stripX, y: y, width: stripW, height: stripH),
                                     settings: CGRect(x: setX, y: y, width: M.buttonW, height: stripH), values: (0..<5).map { CGRect(x: stripX + CGFloat($0) * cw, y: vy, width: cw, height: M.valuesH) }, rows: rows)
    }
    switch open {
    case .none:
        let want = M.closedStripH + dH / 2, sh = max(M.closedStripFloor, want)
        let d = closed(y: M.top, stripH: sh), k = closed(y: d.part.maxY + M.closedGap, stripH: sh)
        return (LaneRatchetFrames(drum: d, kit: k), want >= M.closedStripFloor - 0.01)
    case .drum:
        let want = M.openStripH + dH, sh = max(M.openStripFloor, want)
        let d = opened(y: M.top, stripH: sh), ky = d.part.maxY + 12
        return (LaneRatchetFrames(drum: d, kit: slim(y: ky, up: 6, down: max(0, min(9, body.height - ky - M.slimH)))), want >= M.openStripFloor - 0.01)
    case .kit:
        let want = M.openStripH + dH, sh = max(M.openStripFloor, want)
        let d = slim(y: M.top, up: min(M.top, 4), down: 5)
        return (LaneRatchetFrames(drum: d, kit: opened(y: M.top + M.slimH + 10, stripH: sh)), want >= M.openStripFloor - 0.01)
    }
}

/// §4.9 n ticks centred on a step whose cell is `cell`, in a band `bandH` tall whose top is `bandY`.
func laneRatchetTickRects(count n: Int, cell: CGRect, bandY: CGFloat, bandH: CGFloat) -> [CGRect] {
    typealias M = LaneRatchetMetrics
    guard n >= 2 else { return [] }
    let w = CGFloat(n) * M.tickW + CGFloat(n - 1) * M.tickGap, x0 = cell.midX - w / 2, y = bandY + max(0, (bandH - M.tickH) / 2)
    return (0..<n).map { CGRect(x: x0 + CGFloat($0) * (M.tickW + M.tickGap), y: y, width: M.tickW, height: min(M.tickH, bandH)) }
}

/// §4.9 the strikes each strip step's drum hit (and kit hit) will have this pass: per STEP of the strip (0 = no tick). From the engine's own counter as it last published it (`state`: `LaneRatchetCounter.packed`, all ones when
/// stopped or not yet judged — the count then starts at the pass, as play would) run forward by the engine's functions. None for a ratchet that is off, a hit that plays once, a step inside a FILL region, or a part that
/// cannot sound (`drumSounds` / `kitSounds`: the lane plays, PLAY DRUM / PLAY KIT is on, and for the kit there is a second drum).
func laneRatchetStripTicks(cfg c: EuclideousWalkLaneConfig, line: EuclidLine, lane: Int, kitLit: Bool, state: UInt64, lapStartTick: Int64, beatsPerBar: Double, tempo: Double,
                           drumSounds: Bool, kitSounds: Bool) -> (drum: [UInt8], kit: [UInt8]) {
    let n = max(1, c.n), cycle = max(1, euclidCycleLen(c.dir, n: c.n))
    var drum = [UInt8](repeating: 0, count: n), kit = [UInt8](repeating: 0, count: n)
    let dr = EmitterRatchetCfg(line.drumRatch ?? EmitterRatchet()), kr = EmitterRatchetCfg(line.kitRatch ?? EmitterRatchet())
    guard line.laneModeResolved == .drum, (dr.on && drumSounds) || (kr.on && kitSounds), c.sub > 0 else { return (drum, kit) }
    let l = euclideousDrumDueLane(cfg: c, line: line, kitLit: kitLit)
    let counter = LaneRatchetCounter.seeded(lane: lane, packed: state, near: lapStartTick, l, restartBars: (dr.restartBars, kr.restartBars), beatsPerBar: beatsPerBar)
    let f = laneRatchetForecast(counter: counter, lane: lane, l, drum: dr, kit: kr, from: lapStartTick, through: lapStartTick + Int64(cycle) - 1, beatsPerBar: beatsPerBar, tempo: tempo)
    let fill: EuclideousFillPlan? = line.fillRuns(isDrum: true) ? EuclideousFillPlan(line: line, lane: lane, originBeat: 0, beatsPerBar: beatsPerBar, sub: c.sub, isDrum: true) : nil
    for i in 0..<cycle {
        let tick = lapStartTick + Int64(i), beat = Double(tick) * c.sub
        if let fill, let r = fill.region(bar: Int((beat / max(1e-6, beatsPerBar) + 1e-9).rounded(.down))), beat >= r.F - 1e-9, beat < r.E - 1e-9 { continue }   // §4.9: none inside a fill
        let raw = Int(((tick - l.phase(tick, hostBeat: nil).originTickO) % Int64(cycle) + Int64(cycle)) % Int64(cycle))
        let col = euclidReadIndex(raw, n: c.n, dir: c.dir)
        guard col >= 0, col < n else { continue }
        if drumSounds { drum[col] = max(drum[col], f.drum[i]) }
        if kitSounds, l.swapOn { kit[col] = max(kit[col], f.kit[i]) }
    }
    return (drum, kit)
}

/// §4.8 what a lane part's toggle and strip flash for its most recent hit that ratcheted or that CHANCE stopped (the output ratchets' flare and timing, read from the lane's own feed).
func laneRatchetFlare(lane: Int, part: Int, strikes: [EuclideousPulseStrike], now: Double, scale: Double) -> EmitterRatchetFlare? {
    guard scale > 0, let s = strikes.last(where: { $0.onsetAt <= now && ($0.laneRatchStrikes(part) >= 2 || $0.laneRatchMissed(part)) }) else { return nil }
    let env = euclideousPulseEnvelopes(velocity: Int(max(s.riffVel, s.notesVel)), seconds: now - s.onsetAt, scale: scale)
    return env.f > 0 ? EmitterRatchetFlare(lane: lane, ratcheted: s.laneRatchStrikes(part) >= 2, f: env.f) : nil
}
/// §6.5 what a lane-strip step adds where ticks show: "drum ratchets 4 times", "kit ratchets 2 times".
func laneRatchetStepSpoken(drum: Int, kit: Int) -> String {
    var out: [String] = []
    if drum >= 2 { out.append("drum ratchets \(drum) times") }
    if kit >= 2 { out.append("kit ratchets \(kit) times") }
    return out.joined(separator: ", ")
}
/// §4.3 the built value cell edits an `EmitterRatchetSet`; a lane part's one ratchet rides in it (every member, so whatever index the cell writes is the one read back).
func laneRatchetEdited(_ r: EmitterRatchet, owner: Int, _ m: (inout EmitterRatchetSet) -> Void) -> EmitterRatchet {
    var set = EmitterRatchetSet(); for i in 0..<EmitterRatchetSet.count { set[i] = r }
    m(&set); return set[owner]
}
