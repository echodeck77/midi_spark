//  ReelLoop.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §1, §5, §6): the loop the reel shows, plays and exports — the pure layer.
//  A loop is whole bars of the session tape. This file holds its default length, how it moves (step, scrub, nudge, /2, ×2), the session strip's geometry, the page's frames, the export choice, every word the page says, and
//  `ReelPageModel` — what the page asks the engine for, decided from what the engine last reported. The views (`FourfoldReel.swift`) paint this and pass on taps; nothing here draws, reads a clock or touches the tape.
//  Foundation + CoreGraphics only, so the FourfoldTests target reaches all of it.

import Foundation
import CoreGraphics

// MARK: - §1 the loop

enum ReelLoopLimits {
    static let minBars = 1, maxBars = 64
    static let fallbackBars = 8              // §1.2: the chord grid's own default — 8 steps, a bar each
}

/// Whole bars of the tape; bar 0 is the tape's first. The one thing the reel shows, plays and exports.
struct ReelLoop: Equatable {
    var startBar: Int
    var bars: Int
    var endBar: Int { startBar + bars }
    func startBeat(_ barBeats: Double) -> Double { Double(startBar) * barBeats }
    func endBeat(_ barBeats: Double) -> Double { Double(endBar) * barBeats }
    func spanBeats(_ barBeats: Double) -> Double { Double(bars) * barBeats }
}

private func floorDiv(_ a: Int, _ b: Int) -> Int { let q = a / b; return a % b != 0 && (a < 0) != (b < 0) ? q - 1 : q }

/// The bar the tape is being recorded into (0-based). The hair keeps a head computed just under a bar line on its right side.
func reelHeadBar(headBeat: Double, barBeats: Double) -> Int { max(0, Int((headBeat / max(0.0001, barBeats) + 1e-6).rounded(.down))) }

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

// MARK: §1.3 moving it — the grid is the loop

/// Where the shown loop's grid starts: the earliest loop you can step back to.
func reelFirstStart(_ l: ReelLoop) -> Int { l.startBar % max(1, l.bars) }
/// The start of the LIVE loop on the shown loop's grid: the one holding the bar being recorded, the latest you can step to.
func reelLiveStart(_ l: ReelLoop, headBar: Int) -> Int { max(reelFirstStart(l), l.startBar + floorDiv(headBar - l.startBar, max(1, l.bars)) * max(1, l.bars)) }

/// ‹ › — `n` whole loop lengths.
func reelStep(_ l: ReelLoop, by n: Int, headBar: Int) -> ReelLoop {
    ReelLoop(startBar: min(reelLiveStart(l, headBar: headBar), max(reelFirstStart(l), l.startBar + n * l.bars)), bars: l.bars)
}
/// `n` bars. The grid moves with it. It may start as late as the bar being recorded, never in a bar that has not come yet.
func reelNudge(_ l: ReelLoop, by n: Int, headBar: Int) -> ReelLoop { ReelLoop(startBar: min(max(0, headBar), max(0, l.startBar + n)), bars: l.bars) }
/// /2 — the start stays; an odd length rounds up, so it is always whole bars.
func reelHalved(_ l: ReelLoop) -> ReelLoop { ReelLoop(startBar: l.startBar, bars: max(ReelLoopLimits.minBars, (l.bars + 1) / 2)) }
func reelCanDouble(_ l: ReelLoop) -> Bool { l.bars * 2 <= ReelLoopLimits.maxBars }
/// ×2 — the start stays.
func reelDoubled(_ l: ReelLoop) -> ReelLoop { reelCanDouble(l) ? ReelLoop(startBar: l.startBar, bars: l.bars * 2) : l }

/// §1.4: the loop of `bars` bars that holds bar `bar`, on the grid that has a loop starting at `gridBar` (any bar, before the tape's start too). One that would start before the tape does starts at its first bar.
func reelLoop(holding bar: Int, bars: Int, gridBar: Int) -> ReelLoop {
    let n = min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, bars))
    return ReelLoop(startBar: max(0, gridBar + floorDiv(bar - gridBar, n) * n), bars: n)
}

// MARK: - §6 the strip

enum ReelStripMetrics {
    static let minWindowW: CGFloat = 8          // the loop stays findable in an hours-long session
    static let minLineGap: CGFloat = 6          // closer than this the loop lines are a grey smear: draw none
}
/// How many bars the strip spans: to the end of the live loop on the shown loop's grid. The same for every loop of that grid, so the scale holds still while you scrub.
func reelStripBars(_ l: ReelLoop, headBar: Int) -> Int { max(1, max(l.endBar, reelLiveStart(l, headBar: headBar) + l.bars)) }
/// The loop's window on a strip `width` wide.
func reelStripWindow(_ l: ReelLoop, stripBars: Int, width: CGFloat) -> (x: CGFloat, w: CGFloat) {
    let per = width / CGFloat(max(1, stripBars)), x = CGFloat(l.startBar) * per, w = CGFloat(l.bars) * per
    guard w < ReelStripMetrics.minWindowW else { return (x, w) }
    return (min(max(0, x + (w - ReelStripMetrics.minWindowW) / 2), max(0, width - ReelStripMetrics.minWindowW)), ReelStripMetrics.minWindowW)
}
/// The loop under a finger at `x` (scrubbing): whole loop lengths, on the shown loop's grid.
func reelStripLoop(atX x: CGFloat, width: CGFloat, current l: ReelLoop, headBar: Int) -> ReelLoop {
    guard width > 0 else { return l }
    let all = reelStripBars(l, headBar: headBar)
    let bar = min(all - 1, max(0, Int((min(1, max(0, x / width)) * CGFloat(all)).rounded(.down))))
    return reelStep(l, by: floorDiv(bar - l.startBar, max(1, l.bars)), headBar: headBar)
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
    static let lengthW: CGFloat = 64, nudgeLabelW: CGFloat = 52, keepW: CGFloat = 76, masterW: CGFloat = 100, exportW: CGFloat = 112, pillW: CGFloat = 64
    static let tightKeepW: CGFloat = 44, tightMasterW: CGFloat = 52, tightExportW: CGFloat = 60
    static let minLaneH: CGFloat = 40               // a floor that is flagged, not clamped (the project rule)
    /// ‹ › · /2 8 BARS ×2 · nudge
    static var moveW: CGFloat { (2 * buttonW + inner) + groupGap + (2 * buttonW + lengthW + 2 * inner) + groupGap + (2 * buttonW + nudgeLabelW + 2 * inner) }
    /// KEEP · MASTER · EXPORT n · LIVE/TAPE · ×
    static var sendW: CGFloat { keepW + masterW + exportW + pillW + buttonW + 4 * groupGap }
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
/// Where a note lies on a roll `size` big that spans `span` beats and pitches `lo`…`hi`. `to`: draw it only as far as here (a note still sounding where the tape is being recorded).
func reelNoteBox(_ n: ReelNote, to: Double? = nil, lo: Int, hi: Int, span: Double, size: CGSize) -> CGRect {
    let inset: CGFloat = 5, rows = CGFloat(max(1, hi - lo)), thick = min(7, max(2.5, (size.height - 2 * inset) / rows * 0.8))
    let x = CGFloat(n.start / max(1e-6, span)) * size.width, end = CGFloat(min(span, to ?? n.end) / max(1e-6, span)) * size.width
    let y = inset + (1 - CGFloat(Int(n.pitch) - lo) / rows) * (size.height - 2 * inset)
    return CGRect(x: x, y: y - thick / 2, width: max(2, end - x), height: thick)
}
/// Every how many bars the ruler prints a number, so two never touch.
func reelRulerEvery(bars: Int, width: CGFloat) -> Int {
    var n = 1
    while n < bars, width / CGFloat(max(1, bars)) * CGFloat(n) < 34 { n *= 2 }
    return n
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
func reelStripSpoken(_ l: ReelLoop, live: Bool, playing: Bool) -> String { reelLoopSpoken(l) + (!live ? ", looping" : playing ? ", recording now" : ", part recorded") }
func reelRollSpoken(output o: Int, notes: Int) -> String { "Output \(FourfoldPorts.shortName(cable: o + 1)), " + (notes == 0 ? "nothing in this loop" : notes == 1 ? "1 note" : "\(notes) notes") }
func reelExportButtonLabel(_ n: Int) -> String { n == 0 ? "EXPORT" : "EXPORT \(n)" }
func reelExportSpoken(_ n: Int, _ l: ReelLoop) -> String { n == 0 ? "Export, nothing chosen" : "Export \(reelLoopSpoken(l)), \(n) file\(n == 1 ? "" : "s")" }

// MARK: - the page's decisions

/// What the engine last reported (`FourfoldAudioUnit.reelEngineState`).
struct ReelEngineState: Equatable {
    var playing = false             // the host's transport
    var looping = false             // a loop is replacing the live output
    var armed = false               // live, and set to loop when the tape reaches the range's end
    var rangeStart = 0.0            // the range the engine is looping or armed for, in tape beats
    var rangeEnd = 0.0
    var headBeat = 0.0              // where the tape is being recorded
    var tapeEndBeat = 0.0           // how much of it can be read
    var barBeats = 4.0              // §2.4: the host's bar
    var runShiftBars = 0            // §2.1: this run's tape bar − host bar. Moves at a restart from elsewhere and at a jump, not at a stop and resume
}

/// What the page asks the engine for. The range is always the page's loop.
enum ReelCommand: Equatable {
    case arm                        // stay with (or go back to) the live engine; loop the range when the tape reaches its end
    case show                       // loop the range now, at the same place in the loop
    case slide                      // the range's edges move; what is playing carries on from the same place on the tape
    case fill                       // the same range, with more of it recorded
    case leave                      // the page has closed: the live engine, whatever was asked for before
}

/// Where on the tape the line goes the moment `c` is asked for — what the player will do with it (`ReelLooper.take`) — so it does not wait at the wrong place until the engine next reports. `at`: where it is now; `live`: that is the
/// recording head, not a loop's playhead.
func reelLineAfter(_ c: ReelCommand, from old: ReelLoop, to new: ReelLoop, at: Double, live: Bool, head: Double, playing: Bool, barBeats: Double) -> Double {
    let start = new.startBeat(barBeats), span = max(1e-6, new.spanBeats(barBeats))
    func inside(_ x: Double) -> Double { let r = x.truncatingRemainder(dividingBy: span); return start + (r < 0 ? r + span : r) }
    switch c {
    case .arm, .leave: return head
    case .fill: return at
    case .show: return playing ? inside(at - (live ? start : old.startBeat(barBeats))) : start      // the same place in the loop; picked while stopped, it starts from its top
    case .slide: return inside(at - start)                                                          // the same place on the tape
    }
}

/// The reel page as a value: which loop it is on, whether it is LIVE or on TAPE, and what to ask of the engine next. Level-triggered: every `poll` compares what the page wants with what the engine reports and asks again until
/// they agree, so a request that is lost (or that the engine could not take while it was not rendering) heals by itself.
struct ReelPageModel: Equatable {
    enum Mode: Equatable { case live, tape }

    private(set) var loop = ReelLoop(startBar: 0, bars: ReelLoopLimits.fallbackBars)
    private(set) var mode = Mode.live
    private(set) var seated = false             // the tape has something on it and the page has picked its loop
    private(set) var engine = ReelEngineState()
    private var stagedTo = -1.0                 // the readable tape end the last time the range was handed over
    private var doubts = 0                      // polls in a row on which the engine was not doing what was asked

    var barBeats: Double { max(0.0001, engine.barBeats) }
    var headBar: Int { reelHeadBar(headBeat: engine.headBeat, barBeats: barBeats) }
    /// The whole loop is on the tape.
    var isWhole: Bool { loop.endBeat(barBeats) <= engine.headBeat + 1e-6 }
    var canStepBack: Bool { seated && loop.startBar > reelFirstStart(loop) }
    var canStepForward: Bool { seated && loop.startBar < reelLiveStart(loop, headBar: headBar) }
    var canNudgeBack: Bool { seated && loop.startBar > 0 }
    var canNudgeForward: Bool { seated && loop.startBar < headBar }
    var canHalve: Bool { seated && loop.bars > ReelLoopLimits.minBars }
    var canDouble: Bool { seated && reelCanDouble(loop) }

    /// The timer: take in a fresh report and say what to ask for, if anything (carrying a request out reads the loop, so the rolls follow). `defaultBars` is called only when the page picks its loop.
    mutating func poll(_ s: ReelEngineState, defaultBars: () -> Int) -> ReelCommand? {
        let was = engine
        engine = s
        guard s.tapeEndBeat > 0 else { seated = false; mode = .live; return nil }
        if !seated || s.barBeats != was.barBeats || s.tapeEndBeat < was.tapeEndBeat - 1e-6 {       // the first notes, a new time signature (§2.4), or a tape that was cleared
            seated = true
            return seat(bars: defaultBars())
        }
        if mode == .live, s.runShiftBars != was.runShiftBars { return seat(bars: loop.bars) }        // §1.5: PLAY again, from somewhere else
        if s.playing {                              // (a stopped engine may not be rendering, so it cannot have taken anything yet: asking again would only repeat the read)
            let mine = abs(s.rangeStart - loop.startBeat(barBeats)) < 1e-6 && abs(s.rangeEnd - loop.endBeat(barBeats)) < 1e-6
            if mode == .live, s.looping, mine, s.headBeat >= loop.endBeat(barBeats) - ReelPageModel.flipSlack {
                mode = .tape                                                                       // the loop has come round
                return hand(.fill)
            }
            if !mine || (mode == .live ? s.looping || !s.armed : !s.looping) {
                doubts += 1                                                                        // once: it may simply not have got there yet. Twice running: it was lost
                return doubts < 2 ? nil : mode == .tape ? hand(.show) : ask()
            }
            doubts = 0
        }
        let grew = s.tapeEndBeat > stagedTo + 1e-9
        return grew && (mode == .live || stagedTo < loop.endBeat(barBeats)) ? hand(.fill) : nil
    }
    /// The engine reports the recording head once a window, at the window's start, and flips inside the window that holds the loop's end: up to a window early by its own report.
    private static let flipSlack = 0.5
    /// A tap or a drag: take in a fresh report without deciding anything, so the move is judged on where the tape is now.
    mutating func sync(_ s: ReelEngineState) { if seated, s.tapeEndBeat > 0, s.barBeats == engine.barBeats, s.runShiftBars == engine.runShiftBars { engine = s } }

    // §1.3 the moves. Each returns what to ask for; nil: nothing changed.
    mutating func step(_ n: Int) -> ReelCommand? { go(to: reelStep(loop, by: n, headBar: headBar), sliding: false) }
    mutating func scrub(toX x: CGFloat, width: CGFloat) -> ReelCommand? { go(to: reelStripLoop(atX: x, width: width, current: loop, headBar: headBar), sliding: false) }
    mutating func nudge(_ n: Int) -> ReelCommand? { go(to: reelNudge(loop, by: n, headBar: headBar), sliding: true) }
    mutating func halve() -> ReelCommand? { go(to: reelHalved(loop), sliding: true) }
    mutating func double() -> ReelCommand? { go(to: reelDoubled(loop), sliding: true) }
    /// A KEEP brings back its exact loop (as far as whole bars of the current time signature go).
    mutating func load(startBeat: Double, endBeat: Double) -> ReelCommand? {
        let from = Int((startBeat / barBeats).rounded()), n = Int(((endBeat - startBeat) / barBeats).rounded())
        return go(to: ReelLoop(startBar: min(headBar, max(0, from)), bars: min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, n))), sliding: false)
    }
    /// The TAPE pill: back to the live engine, on the loop being recorded now (the grid stays as it is).
    mutating func backToLive() -> ReelCommand? {
        guard seated, mode == .tape else { return nil }
        loop.startBar = reelLiveStart(loop, headBar: headBar)
        mode = .live
        return hand(.arm)
    }

    private mutating func go(to l: ReelLoop, sliding: Bool) -> ReelCommand? {
        guard seated, l != loop else { return nil }
        loop = l
        if sliding, mode == .tape { return hand(.slide) }                 // while looping, the edges move under what is playing — even past what is recorded: the playhead can never catch the recording up
        return ask()
    }
    /// §1.4: the loop being recorded, on the grid the host's bar 1 of this run gives.
    private mutating func seat(bars: Int) -> ReelCommand {
        loop = reelLoop(holding: headBar, bars: bars, gridBar: engine.runShiftBars)
        if !engine.playing, engine.headBeat <= loop.startBeat(barBeats) + 1e-6 { loop.startBar = max(0, loop.startBar - loop.bars) }      // stopped exactly at a loop's end: the one just finished
        return ask()
    }
    /// A whole loop loops now; one still being recorded is heard live and loops when it is.
    private mutating func ask() -> ReelCommand { mode = isWhole ? .tape : .live; return hand(isWhole ? .show : .arm) }
    private mutating func hand(_ c: ReelCommand) -> ReelCommand { stagedTo = engine.tapeEndBeat; doubts = 0; return c }
}
