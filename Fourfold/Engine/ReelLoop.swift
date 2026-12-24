//  ReelLoop.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §1, §5, §6): the loop the reel shows, plays and exports — the pure layer.
//  A loop is whole bars of a SESSION, what one sitting put on the tape. This file holds its default length, how it moves (step, scrub, nudge, /2, ×2), where it takes over from the live engine, the session strip's geometry, the
//  page's frames, the export choice, every word the page says, and `ReelPageModel` — what the page asks the engine for, decided from what the engine last reported. The views (`FourfoldReel.swift`) paint this and pass on taps;
//  nothing here draws, reads a clock or touches the tape. Foundation + CoreGraphics only, so the FourfoldTests target reaches all of it.

import Foundation
import CoreGraphics

// MARK: - §1 the loop

enum ReelLoopLimits {
    static let minBars = 1, maxBars = 64
    static let fallbackBars = 8              // §1.2: the chord grid's own default — 8 steps, a bar each
}

/// §2.7: what one sitting recorded, in whole bars. `firstBar` counts from the start of the tape; `bars` counts a bar that was only begun. No bars: nothing was played.
struct ReelSession: Equatable {
    var firstBar = 0
    var bars = 0
    var isEmpty: Bool { bars <= 0 }
    var lastBar: Int { max(0, bars - 1) }    // counted from the session's own first bar, as a loop is
}

/// Whole bars of a session; bar 0 is its first. The one thing the reel shows, plays and exports.
struct ReelLoop: Equatable {
    var startBar: Int
    var bars: Int
    var endBar: Int { startBar + bars }
    func startBeat(_ barBeats: Double) -> Double { Double(startBar) * barBeats }
    func endBeat(_ barBeats: Double) -> Double { Double(endBar) * barBeats }
    func spanBeats(_ barBeats: Double) -> Double { Double(bars) * barBeats }
}

private func floorDiv(_ a: Int, _ b: Int) -> Int { let q = a / b; return a % b != 0 && (a < 0) != (b < 0) ? q - 1 : q }

// MARK: §1.2 the default length — once round the chord grid

/// How long one time round a chord grid is, in beats. nil: no fixed length (it moves on, or restarts, on a lane's LOOPS or RIFFS).
func reelChordGridBeats(_ p: ChordsAdvanceConfig, barBeats: Double) -> Double? {
    guard !chordsCountsEvents(p) else { return nil }
    let round = Double(max(1, p.steps)) * (p.rateBeats > 0 ? p.rateBeats : 4)
    guard p.restartOn, barBeats > 0 else { return round }
    let cut = Double(max(1, p.restartEvery)) * barBeats             // RESTART every n bars: the grid goes back to its first chord there
    let rounds = cut / round
    return abs(rounds - rounds.rounded()) < 1e-6 && rounds > 0.5 ? round : cut      // a whole number of rounds: the cut falls where the grid starts again anyway
}
/// The loop length the reel opens with, in whole bars (rounded up). `inUse[g]`: does a lane play chord grid g? Both ⇒ the longer.
func reelDefaultLoopBars(grids: [ChordsAdvanceConfig], inUse: [Bool], barBeats: Double) -> Int {
    guard barBeats > 0, let longest = zip(grids, inUse).compactMap({ $1 ? reelChordGridBeats($0, barBeats: barBeats) : nil }).max() else { return ReelLoopLimits.fallbackBars }
    return min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, Int((longest / barBeats - 1e-6).rounded(.up))))
}

/// §1.4: the length to open with when only `recorded` bars are there: the default, halved until the recording fills it. A loop with a silent tail would sound broken.
func reelOpeningBars(_ wanted: Int, recorded: Int) -> Int {
    var n = min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, wanted))
    while n > max(1, recorded) { n = (n + 1) / 2 }
    return n
}

// MARK: §1.8 what the page remembers (REEL PAGE §1)

/// The window, LOOP | FOLLOW and the export toggles as they were left. Saved with the session (`PluginState.reelView`), in no preset and no scene, and no undo step: how the page is looked at, not the music. Every field is optional and
/// none can fail to decode: one that is missing opens as a page with nothing remembered does.
struct ReelRemembered: Codable, Equatable {
    var start: Double?                          // the window's first beat, on the tape…
    var tape: UInt32?                           // …with this id (`SessionTape.id`): on any other it means nothing
    var sitting: Double?                        // …and where the newest session on it began. One begun since is opened at its own start
    var bars: Int?                              // the window's length
    var follow: Bool?
    var master: Bool?
    var outputs: UInt8?                         // bit 0 = A … bit 3 = D
    init() {}
    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        func read<T: Decodable>(_ k: CodingKeys) -> T? { (try? c.decodeIfPresent(T.self, forKey: k)) ?? nil }
        start = read(.start); tape = read(.tape); sitting = read(.sitting); bars = read(.bars); follow = read(.follow); master = read(.master); outputs = read(.outputs)
    }
}
/// §1.4: the window left at `startBar`, in a session of `recorded` bars: that very window while its first bar is there; if it is gone, the nearest bars that are, as many of them as there are to be had.
func reelReopened(startBar: Int, bars: Int, recorded: Int) -> ReelLoop {
    let n = min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, bars))
    if startBar < max(1, recorded) { return ReelLoop(startBar: max(0, startBar), bars: n) }
    let fits = reelOpeningBars(n, recorded: recorded)
    return ReelLoop(startBar: max(0, recorded - fits), bars: fits)
}

// MARK: §1.5 where it takes over from the live engine

/// A loop asked for at `beat` starts on the first bar line a whole bar away, so there is always a bar to count (an eighth of a bar short of one still counts). Host beats or tape beats: they lie whole bars apart. ONE rule: the
/// engine starts by it, and the page knows from it how much will be recorded by then.
func reelTakeover(after beat: Double, barBeats: Double) -> Double {
    let bar = max(1e-3, barBeats)
    return (beat / bar + 1 - 1.0 / 8).rounded(.up) * bar
}
/// What the page shows `elapsed` beats after the engine last reported: the count, or where in the loop the playhead is.
enum ReelNow: Equatable { case counting(Int), at(Double) }
func reelNow(counting: Bool, startsIn: Double, at: Double, span: Double, elapsed: Double) -> ReelNow {
    let left = startsIn - elapsed, whole = max(1e-6, span)
    if counting, left > 1e-6 { return .counting(max(1, Int((left - 1e-6).rounded(.up)))) }
    let r = (counting ? -left : at + elapsed).truncatingRemainder(dividingBy: whole)                    // (the count ran out between two reports: the loop is playing)
    return .at(r < 0 ? r + whole : r)
}

// MARK: §1.3 moving it — the grid is the loop

/// Where the shown loop's grid starts: the earliest loop you can step back to.
func reelFirstStart(_ l: ReelLoop) -> Int { l.startBar % max(1, l.bars) }
/// The latest you can step to: the loop on that grid that holds the last bar recorded.
func reelLastStart(_ l: ReelLoop, lastBar: Int) -> Int { max(reelFirstStart(l), l.startBar + floorDiv(lastBar - l.startBar, max(1, l.bars)) * max(1, l.bars)) }

/// ‹ › — `n` whole loop lengths.
func reelStep(_ l: ReelLoop, by n: Int, lastBar: Int) -> ReelLoop {
    ReelLoop(startBar: min(reelLastStart(l, lastBar: lastBar), max(reelFirstStart(l), l.startBar + n * l.bars)), bars: l.bars)
}
/// `n` bars. The grid moves with it. It may start as late as the last bar recorded, never after it.
func reelNudge(_ l: ReelLoop, by n: Int, lastBar: Int) -> ReelLoop { ReelLoop(startBar: min(max(0, lastBar), max(0, l.startBar + n)), bars: l.bars) }
/// /2 — the start stays; an odd length rounds up, so it is always whole bars.
func reelHalved(_ l: ReelLoop) -> ReelLoop { ReelLoop(startBar: l.startBar, bars: max(ReelLoopLimits.minBars, (l.bars + 1) / 2)) }
func reelCanDouble(_ l: ReelLoop) -> Bool { l.bars * 2 <= ReelLoopLimits.maxBars }
/// ×2 — the start stays.
func reelDoubled(_ l: ReelLoop) -> ReelLoop { reelCanDouble(l) ? ReelLoop(startBar: l.startBar, bars: l.bars * 2) : l }

// MARK: - §6 the strip

enum ReelStripMetrics {
    static let minWindowW: CGFloat = 8          // the loop stays findable in an hours-long session
    static let minLineGap: CGFloat = 6          // closer than this the loop lines are a grey smear: draw none
}
/// How many bars the strip spans: to the end of the last loop on the shown loop's grid. The same for every loop of that grid, so the scale holds still while you scrub.
func reelStripBars(_ l: ReelLoop, lastBar: Int) -> Int { max(1, max(l.endBar, reelLastStart(l, lastBar: lastBar) + l.bars)) }
/// The loop's window on a strip `width` wide.
func reelStripWindow(_ l: ReelLoop, stripBars: Int, width: CGFloat) -> (x: CGFloat, w: CGFloat) {
    let per = width / CGFloat(max(1, stripBars)), x = CGFloat(l.startBar) * per, w = CGFloat(l.bars) * per
    guard w < ReelStripMetrics.minWindowW else { return (x, w) }
    return (min(max(0, x + (w - ReelStripMetrics.minWindowW) / 2), max(0, width - ReelStripMetrics.minWindowW)), ReelStripMetrics.minWindowW)
}
/// The loop under a finger at `x` (scrubbing): whole loop lengths, on the shown loop's grid.
func reelStripLoop(atX x: CGFloat, width: CGFloat, current l: ReelLoop, lastBar: Int) -> ReelLoop {
    guard width > 0 else { return l }
    let all = reelStripBars(l, lastBar: lastBar)
    let bar = min(all - 1, max(0, Int((min(1, max(0, x / width)) * CGFloat(all)).rounded(.down))))
    return reelStep(l, by: floorDiv(bar - l.startBar, max(1, l.bars)), lastBar: lastBar)
}
/// Where the loops meet, inside the strip. Empty when they are too close together to tell apart.
func reelStripLines(_ l: ReelLoop, stripBars: Int, width: CGFloat) -> [CGFloat] {
    let per = width / CGFloat(max(1, stripBars)), step = max(1, l.bars)
    guard CGFloat(step) * per >= ReelStripMetrics.minLineGap else { return [] }
    return stride(from: reelFirstStart(l), to: stripBars, by: step).filter { $0 > 0 }.map { CGFloat($0) * per }
}
/// How many bars wide its activity is drawn: one per beat, until they would be thinner than 3 pt.
func reelStripBins(beats: Double, width: CGFloat) -> Int { max(1, min(Int(width / 3), Int(beats.rounded(.up)))) }
/// Per output, per bin, 0…1: how much it played there. `counts[o][beat]` are the tape's note-ons per beat (`SessionTape.activity`); each output is measured against its own busiest bin, so a quiet one still reads.
func reelStripActivity(counts: [[UInt16]], beats: Double, bins: Int) -> [[Double]] {
    guard bins > 0, beats > 0 else { return counts.map { _ in [] } }
    return counts.map { c in
        var out = [Double](repeating: 0, count: bins)
        for (i, n) in c.enumerated() where n > 0 { let b = Int(Double(i) * Double(bins) / beats + 1e-6); if b < bins { out[b] += Double(n) } }      // (the hair: 28 / 88 × 88 is a shade under 28, and two beats would land in one bin)
        let peak = out.max() ?? 0
        return peak > 0 ? out.map { $0 / peak } : out
    }
}

// MARK: - §6 the page's frames

enum ReelPageMetrics {                            // GEOMETRY IS DEVICE-OWED: named so a device pass can retune without touching logic
    static let margin: CGFloat = 16, gap: CGFloat = 8, laneGap: CGFloat = 4
    static let stripH: CGFloat = 48, stripSmallH: CGFloat = 36, smallHeight: CGFloat = 420     // a short plug-in window gets a shorter strip
    static let rulerH: CGFloat = 16
    static let headerW: CGFloat = 52                // the output's letter and its export toggle, left of its roll
    static let quietH: CGFloat = 24                 // an output that has played nothing all session
    static let keepsH: CGFloat = 36
    static let controlH: CGFloat = 44, buttonW: CGFloat = 44, inner: CGFloat = 4, groupGap: CGFloat = 12
    static let lengthW: CGFloat = 64, nudgeLabelW: CGFloat = 52, keepW: CGFloat = 76, masterW: CGFloat = 100, exportW: CGFloat = 112
    static let tightKeepW: CGFloat = 44, tightMasterW: CGFloat = 52, tightExportW: CGFloat = 60
    static let minLaneH: CGFloat = 40               // a floor that is flagged, not clamped (the project rule)
    static let aroundShare = 0.25                   // how much of the session the rolls show before and after the loop, as a share of the loop's length
    /// ‹ › · /2 8 BARS ×2 · nudge
    static var moveW: CGFloat { (2 * buttonW + inner) + groupGap + (2 * buttonW + lengthW + 2 * inner) + groupGap + (2 * buttonW + nudgeLabelW + 2 * inner) }
    /// KEEP · MASTER · EXPORT n · ×
    static var sendW: CGFloat { keepW + masterW + exportW + buttonW + 3 * groupGap }
    static var oneRowW: CGFloat { moveW + groupGap + sendW }
}

struct ReelPageLayout: Equatable {
    var strip: CGRect
    var ruler: CGRect                               // over the rolls' plot, not over the headers
    var lanes: [CGRect]                             // A…D, header included
    var quiet: [Bool]                               // the thin ones
    var keeps: CGRect?
    var controls: [CGRect]                          // one row, or two: moving the loop, then sending it
    var tight: Bool                                 // too narrow for the words beside the icons
    var plotX: CGFloat { ruler.minX }
    var plotW: CGFloat { ruler.width }
    var belowFloor: Bool { zip(lanes, quiet).contains { !$1 && $0.height < ReelPageMetrics.minLaneH } }
}

/// `silent[o]`: output o has played nothing all session. When all four have, none is thin (a page of four thin rows and a hole would say nothing).
func reelPageLayout(size: CGSize, silent: [Bool], hasKeeps: Bool) -> ReelPageLayout {
    typealias M = ReelPageMetrics
    let x = M.margin, w = max(1, size.width - 2 * M.margin)
    let strip = CGRect(x: x, y: M.margin, width: w, height: size.height < M.smallHeight ? M.stripSmallH : M.stripH)
    let rows = w >= M.oneRowW ? 1 : 2
    let controlsH = CGFloat(rows) * M.controlH + CGFloat(rows - 1) * M.gap
    let controlsY = max(strip.maxY + M.gap, size.height - M.margin - controlsH)
    let controls = (0..<rows).map { CGRect(x: x, y: controlsY + CGFloat($0) * (M.controlH + M.gap), width: w, height: M.controlH) }
    let keeps = hasKeeps ? CGRect(x: x, y: controlsY - M.gap - M.keepsH, width: w, height: M.keepsH) : nil
    let ruler = CGRect(x: x + M.headerW, y: strip.maxY + M.gap, width: max(1, w - M.headerW), height: M.rulerH)
    let outputs = FourfoldPorts.outputCount
    var quiet = (0..<outputs).map { $0 < silent.count && silent[$0] }
    if quiet.allSatisfy({ $0 }) { quiet = [Bool](repeating: false, count: outputs) }
    let thin = CGFloat(quiet.filter { $0 }.count), tall = CGFloat(outputs) - thin
    let bottom = (keeps?.minY ?? controlsY) - M.gap
    let laneH = max(1, (bottom - ruler.maxY - CGFloat(outputs - 1) * M.laneGap - thin * M.quietH) / max(1, tall))
    var y = ruler.maxY, lanes: [CGRect] = []
    for o in 0..<outputs {
        let h = quiet[o] ? M.quietH : laneH
        lanes.append(CGRect(x: x, y: y, width: w, height: h))
        y += h + M.laneGap
    }
    return ReelPageLayout(strip: strip, ruler: ruler, lanes: lanes, quiet: quiet, keeps: keeps, controls: controls, tight: w < max(M.moveW, M.sendW))
}

/// The pitches a roll spans: whole octaves round what it holds, so a C sits at the top and the bottom. Nothing to show ⇒ C2–C4's octaves.
func reelRollPitches(_ notes: [Int]) -> (lo: Int, hi: Int) {
    guard let a = notes.min(), let b = notes.max() else { return (48, 72) }
    let lo = a / 12 * 12
    return (lo, max(lo + 12, (b + 11) / 12 * 12))
}
/// What a roll spans, in beats from the loop's start: the loop in the middle, and a share of its length on either side. The loop keeps its place on the page whatever its length and wherever it is.
struct ReelView: Equatable {
    var span: Double                                // the loop
    var around: Double { span * ReelPageMetrics.aroundShare }
    var total: Double { max(1e-6, span + 2 * around) }
    func x(_ beat: Double, _ width: CGFloat) -> CGFloat { CGFloat((beat + around) / total) * width }
    /// The loop's own stretch of a roll `width` wide.
    func loop(_ width: CGFloat) -> (x: CGFloat, w: CGFloat) { let a = x(0, width); return (a, x(span, width) - a) }
}
/// Where a note lies on a roll `size` big that spans `view` and pitches `lo`…`hi`.
func reelNoteBox(_ n: ReelNote, lo: Int, hi: Int, view: ReelView, size: CGSize) -> CGRect {
    let inset: CGFloat = 5, rows = CGFloat(max(1, hi - lo)), thick = min(7, max(2.5, (size.height - 2 * inset) / rows * 0.8))
    let x = max(0, view.x(n.start, size.width)), end = min(size.width, view.x(n.end, size.width))
    let y = inset + (1 - CGFloat(Int(n.pitch) - lo) / rows) * (size.height - 2 * inset)
    return CGRect(x: x, y: y - thick / 2, width: max(2, end - x), height: thick)
}
/// Every how many bars the ruler prints a number, so two never touch. `width`: the loop's.
func reelRulerEvery(bars: Int, width: CGFloat) -> Int {
    var n = 1
    while n < bars, width / CGFloat(max(1, bars)) * CGFloat(n) < 34 { n *= 2 }
    return n
}
struct ReelRulerMark: Equatable { var bar: Int, x: CGFloat, inLoop: Bool }
/// The ruler's numbers: the loop's first bar always, then every so many, on through what is around it. Nothing before the session's first bar.
func reelRuler(_ l: ReelLoop, barBeats: Double, width: CGFloat) -> [ReelRulerMark] {
    let view = ReelView(span: l.spanBeats(barBeats)), every = reelRulerEvery(bars: l.bars, width: view.loop(width).w), reach = Int((view.around / max(1e-6, barBeats)).rounded(.up))
    return ((-reach)...(l.bars + reach)).filter { floorDiv($0, every) * every == $0 && l.startBar + $0 >= 0 }.compactMap { b in
        let x = view.x(Double(b) * barBeats, width)
        return x >= 0 && x <= width - 14 ? ReelRulerMark(bar: l.startBar + b, x: x, inLoop: b >= 0 && b < l.bars) : nil
    }
}

// MARK: - §5 what to export

enum ReelExportFile: Equatable {
    case master, output(Int)
    /// The word in the file's name.
    var label: String { switch self { case .master: return "Master"; case .output(let o): return FourfoldPorts.shortName(cable: o + 1) } }
}
/// Five independent toggles. Every one that is on makes a file.
struct ReelExportChoice: Equatable {
    var master = true
    var outputs = [Bool](repeating: false, count: FourfoldPorts.outputCount)
    init(master: Bool = true, outputs: [Bool] = [Bool](repeating: false, count: FourfoldPorts.outputCount)) { self.master = master; self.outputs = outputs }
    /// §1.5: as they were left; with nothing remembered the master alone.
    init(_ r: ReelRemembered) { self.init(master: r.master ?? true, outputs: (0..<FourfoldPorts.outputCount).map { (r.outputs ?? 0) >> UInt8($0) & 1 != 0 }) }
    var outputMask: UInt8 { outputs.enumerated().reduce(0) { $0 | ($1.element ? 1 << UInt8($1.offset) : 0) } }
    /// The files this makes for a loop where output o has notes ⇔ `sounding[o]`: the master, then A…D. An output with nothing in the loop makes none.
    func files(sounding: [Bool]) -> [ReelExportFile] {
        guard sounding.contains(true) else { return [] }
        return (master ? [.master] : []) + outputs.indices.filter { outputs[$0] && $0 < sounding.count && sounding[$0] }.map { .output($0) }
    }
}

// MARK: - the words

func reelLoopLabel(_ l: ReelLoop) -> String { l.bars == 1 ? "BAR \(l.startBar + 1)" : "BARS \(l.startBar + 1)\u{2013}\(l.endBar)" }
func reelLengthLabel(_ bars: Int) -> String { bars == 1 ? "1 BAR" : "\(bars) BARS" }
func reelLoopSpoken(_ l: ReelLoop) -> String { l.bars == 1 ? "bar \(l.startBar + 1)" : "bars \(l.startBar + 1) to \(l.endBar)" }
/// The strip, for VoiceOver: an adjustable value that steps by whole loops.
func reelStripSpoken(_ l: ReelLoop, _ phase: ReelPageModel.Phase) -> String { reelLoopSpoken(l) + (phase == .looping ? ", looping" : phase == .counting ? ", about to start" : ", stopped") }
/// Said once when the page changes over. nil: nothing to say (a stop is not the reel's to announce).
func reelPhaseSpoken(_ phase: ReelPageModel.Phase, _ p: ReelPageModel) -> String? {
    switch phase {
    case .stopped: return nil
    case .counting: let n = max(1, Int((p.startsIn - 1e-6).rounded(.up))); return "Loop starts in \(n) beat\(n == 1 ? "" : "s")"
    case .looping: return "Looping \(reelLoopSpoken(p.loop))"
    }
}
/// A keep's bars on its chip. One from an earlier session says so: its numbers count from that session's first bar.
func reelKeepChipLabel(_ l: ReelLoop, earlier: Bool) -> String { (earlier ? "EARLIER " : "") + (l.bars == 1 ? "\(l.startBar + 1)" : "\(l.startBar + 1)\u{2013}\(l.endBar)") }
/// The page with nothing to show. `bars`: how many it waits for once PLAY is pressed (nil: it is not playing).
func reelEmptyLabel(waitingFor bars: Int?) -> String { bars.map { "Recording. The loop starts once \($0 == 1 ? "a bar has" : "\($0) bars have") been played." } ?? "Play to start the tape." }
func reelRollSpoken(output o: Int, notes: Int) -> String { "Output \(FourfoldPorts.shortName(cable: o + 1)), " + (notes == 0 ? "nothing in this loop" : notes == 1 ? "1 note" : "\(notes) notes") }
func reelExportButtonLabel(_ n: Int) -> String { n == 0 ? "EXPORT" : "EXPORT \(n)" }
func reelExportSpoken(_ n: Int, _ l: ReelLoop) -> String { n == 0 ? "Export, nothing chosen" : "Export \(reelLoopSpoken(l)), \(n) file\(n == 1 ? "" : "s")" }

// MARK: - the page's decisions

/// What the engine last reported (`FourfoldAudioUnit.reelEngineState`). Beats are the tape's.
struct ReelEngineState: Equatable {
    var playing = false             // the host's transport
    var looping = false             // a loop has the output
    var counting = false            // the live engine still has it, and the loop starts in `startsIn` beats
    var startsIn = 0.0
    var rangeStart = 0.0            // the range it is looping, or counting in to
    var rangeEnd = 0.0
    var at = 0.0                    // where the loop is playing
    var endBeat = 0.0               // how far the tape is recorded
    var barBeats = 4.0              // §2.4: the host's bar
    var session = ReelSession()     // the newest one with anything in it
}

/// What the page asks the engine for. The range is always the page's loop.
enum ReelCommand: Equatable {
    case show                       // loop the range. From the live engine: count in to it, then start from its top. From another loop: at once, at the same place in it. Stopped: PLAY starts it from its top
    case slide                      // the range's edges move; what is playing carries on from the same place on the tape
    case fill                       // the same range, with more of it recorded
    case leave                      // the page has closed: the live engine, whatever was asked for before
}

/// How far into the new loop the line goes the moment `c` is asked for — what the player will do with it (`ReelLooper.take`) — so it does not wait at the wrong place until the engine next reports. `at`: how far into the old one it is.
func reelLineAfter(_ c: ReelCommand, at: Double, oldStart: Double, newStart: Double, newSpan: Double, playing: Bool) -> Double {
    func inside(_ x: Double) -> Double { let span = max(1e-6, newSpan), r = x.truncatingRemainder(dividingBy: span); return r < 0 ? r + span : r }
    switch c {
    case .fill, .leave: return at
    case .show: return playing ? inside(at) : 0                                                     // the same place in the loop; picked while stopped, it starts from its top
    case .slide: return inside(oldStart + at - newStart)                                            // the same place on the tape
    }
}

/// The reel page as a value: which session and which loop of it are shown, and what to ask of the engine next. Level-triggered: every `poll` compares what the page wants with what the engine reports and asks again until they agree,
/// so a request that is lost (or that the engine could not take while it was not rendering) heals by itself.
struct ReelPageModel: Equatable {
    enum Phase: Equatable { case stopped, counting, looping }

    private(set) var loop = ReelLoop(startBar: 0, bars: ReelLoopLimits.fallbackBars)
    private(set) var session = ReelSession()    // the one the loop is in: the strip spans it and the bar numbers count from its first
    private(set) var seated = false             // something is recorded and the page has picked its loop
    private(set) var follow = false             // §1.9: play on through the session, the page turning with it
    private(set) var waitsFor: Int?             // §1.4: opened with nothing recorded, and now playing: how many bars are let through first
    private(set) var engine = ReelEngineState()
    private var openedEmpty = false
    private var left = ReelRemembered()         // §1.8: what the page was opened with…
    private var tape: UInt32 = 0                // …and the tape it was opened on
    private var reopening = true                // it has not had a window yet
    private var wished: Int?                    // the length to remember, while it opened on a shorter one because the recording was too short
    private var stagedTo = -1.0                 // how far the tape was recorded the last time the range was handed over
    private var doubts = 0                      // polls in a row on which the engine was not doing what was asked

    init(left: ReelRemembered = ReelRemembered(), tape: UInt32 = 0) { self.left = left; self.tape = tape; follow = left.follow ?? false }

    var barBeats: Double { max(0.0001, engine.barBeats) }
    /// Where the loop lies on the tape, in beats.
    var start: Double { Double(session.firstBar + loop.startBar) * barBeats }
    var span: Double { loop.spanBeats(barBeats) }
    var view: ReelView { ReelView(span: span) }
    /// Playing and not looping yet is a count, whether or not the engine has said so.
    var phase: Phase { !engine.playing ? .stopped : engine.looping ? .looping : .counting }
    /// How many beats are left of the count as of the last report.
    var startsIn: Double { engine.counting ? engine.startsIn : reelTakeover(after: engine.endBeat, barBeats: barBeats) - engine.endBeat }

    var canStepBack: Bool { seated && loop.startBar > reelFirstStart(loop) }
    var canStepForward: Bool { seated && loop.startBar < reelLastStart(loop, lastBar: session.lastBar) }
    var canNudgeBack: Bool { seated && loop.startBar > 0 }
    var canNudgeForward: Bool { seated && loop.startBar < session.lastBar }
    var canHalve: Bool { seated && loop.bars > ReelLoopLimits.minBars }
    var canDouble: Bool { seated && reelCanDouble(loop) }

    /// The timer: take in a fresh report and say what to ask for, if anything (carrying a request out reads the loop, so the rolls follow). `defaultBars` is called only when the page picks its loop, `holding` (the session a beat of
    /// the tape lies in) only when it goes back to one it was left on.
    mutating func poll(_ s: ReelEngineState, defaultBars: () -> Int, holding: (Double) -> ReelSession = { _ in ReelSession() }) -> ReelCommand? {
        let was = engine
        engine = s
        func letThrough(_ wanted: Int) -> Int { min(max(1, wanted), ReelLoopLimits.fallbackBars) }  // opened with nothing recorded: a loop's length is played before one takes over, 8 bars at the most
        guard !s.session.isEmpty else { seated = false; openedEmpty = true; waitsFor = s.playing ? letThrough(reopening ? left.bars ?? defaultBars() : defaultBars()) : nil; return nil }
        if !seated || s.barBeats != was.barBeats || s.endBeat < was.endBeat - 1e-6 {                // the first notes, a new time signature (§2.4), or a tape that was cleared
            let wanted = min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, (reopening ? left.bars : nil) ?? defaultBars())), whole = Int((s.endBeat / barBeats + 1e-6).rounded(.down)) - s.session.firstBar
            if openedEmpty, s.playing, whole < letThrough(wanted) { waitsFor = letThrough(wanted); return nil }
            openedEmpty = false; waitsFor = nil; seated = true
            session = ReelSession(firstBar: s.session.firstBar, bars: recordedBars)
            loop = ReelLoop(startBar: 0, bars: reelOpeningBars(wanted, recorded: session.bars))     // §1.4: the session's first loop
            if reopening, let at = left.start, left.tape == tape, let sitting = left.sitting, abs(sitting - Double(session.firstBar) * barBeats) < 1e-6 {      // §1.8: …or the window that was left, on this tape, with no session begun since
                let there = holding(at)
                if !there.isEmpty, there.firstBar != session.firstBar { session = there }           // (it was left on an earlier one: a keep's)
                loop = reelReopened(startBar: Int((at / barBeats).rounded()) - session.firstBar, bars: wanted, recorded: session.bars)
            }
            wished = loop.bars == wanted ? nil : wanted
            reopening = false
            return hand(.show)
        }
        if s.session.firstBar == session.firstBar { session.bars = recordedBars }                   // (it grows while the live engine is still heard: until the count is over, and never after)
        if s.playing {                              // (a stopped engine may not be rendering, so it cannot have taken anything yet: asking again would only repeat the read)
            let mine = abs(s.rangeStart - start) < 1e-6 && abs(s.rangeEnd - start - span) < 1e-6
            if !mine || !(s.looping || s.counting) {
                doubts += 1                                                                         // once: it may simply not have got there yet. Twice running: it was lost
                return doubts < 2 ? nil : hand(.show)
            }
            doubts = 0
        }
        return s.endBeat > stagedTo + 1e-9 && stagedTo < start + span + view.around ? hand(.fill) : nil
    }
    /// How many bars of the newest session are recorded — or will be, by the time the loop takes over from the live engine.
    private var recordedBars: Int {
        let live = phase == .counting
        return max(1, live ? Int(((engine.endBeat + startsIn) / barBeats).rounded()) - engine.session.firstBar : Int((engine.endBeat / barBeats - 1e-6).rounded(.up)) - engine.session.firstBar)
    }
    /// §1.8: what to remember of the page as it stands. Until it has a window, whatever it was opened with stays.
    func remembered(_ c: ReelExportChoice) -> ReelRemembered {
        var r = left
        if seated { r.start = start; r.tape = tape; r.sitting = Double(engine.session.firstBar) * barBeats; r.bars = wished ?? loop.bars }
        r.follow = follow; r.master = c.master; r.outputs = c.outputMask
        return r
    }
    /// A tap or a drag: take in a fresh report without deciding anything, so the move is judged on how things are now.
    mutating func sync(_ s: ReelEngineState) { if seated, !s.session.isEmpty, s.barBeats == engine.barBeats, s.endBeat >= engine.endBeat - 1e-6 { engine = s } }

    // §1.3 the moves. Each returns what to ask for; nil: nothing changed.
    mutating func step(_ n: Int) -> ReelCommand? { go(to: reelStep(loop, by: n, lastBar: session.lastBar), .show) }
    mutating func scrub(toX x: CGFloat, width: CGFloat) -> ReelCommand? { go(to: reelStripLoop(atX: x, width: width, current: loop, lastBar: session.lastBar), .show) }
    mutating func nudge(_ n: Int) -> ReelCommand? { go(to: reelNudge(loop, by: n, lastBar: session.lastBar), .slide) }
    mutating func halve() -> ReelCommand? { go(to: reelHalved(loop), .slide) }
    mutating func double() -> ReelCommand? { go(to: reelDoubled(loop), .slide) }
    /// A KEEP brings back its exact loop (as far as whole bars of the current time signature go), and with it the session it is in.
    mutating func load(startBeat: Double, endBeat: Double, session s: ReelSession) -> ReelCommand? {
        guard seated else { return nil }
        let l = reelKeepLoop(startBeat: startBeat, endBeat: endBeat, session: s, barBeats: barBeats), moved = s.firstBar != session.firstBar
        guard moved || l != loop else { return nil }
        if moved { session = s }
        if l.bars != loop.bars { wished = nil }
        loop = l
        return hand(.show)
    }

    private mutating func go(to l: ReelLoop, _ c: ReelCommand) -> ReelCommand? {
        guard seated, l != loop else { return nil }
        if l.bars != loop.bars { wished = nil }                                                     // (a length of the user's own from here on)
        loop = l
        return hand(c)
    }
    private mutating func hand(_ c: ReelCommand) -> ReelCommand { stagedTo = engine.endBeat; doubts = 0; return c }
}

/// The loop a keep stands for, in bars of its session.
func reelKeepLoop(startBeat: Double, endBeat: Double, session s: ReelSession, barBeats: Double) -> ReelLoop {
    let bar = max(0.0001, barBeats), from = Int((startBeat / bar).rounded()) - s.firstBar, n = Int(((endBeat - startBeat) / bar).rounded())
    return ReelLoop(startBar: min(s.lastBar, max(0, from)), bars: min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, n)))
}
