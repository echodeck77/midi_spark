//  ReelLoop.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §1, §5, §6): the loop the reel shows, plays and exports — the pure layer.
//  A loop is whole bars of a SESSION, what one sitting put on the tape. This file holds its default length, how it moves (step, scrub, nudge, /2, ×2), where it takes over from the live engine, the session strip's geometry, the
//  page's frames, the export choice, every word the page says, and `ReelPageModel` — what the page asks the engine for, decided from what the engine last reported. The views (`FourfoldReel.swift`) paint this and pass on taps;
//  nothing here draws, reads a clock or touches the tape. Foundation + CoreGraphics only, so the FourfoldTests target reaches all of it.

import Foundation
import CoreGraphics

// MARK: - §1 the loop

enum ReelLoopLimits {
    static let minBars = 1, maxBars = 1024   // (Paul 2027-01-02, from 64: 34 minutes at 120 BPM. What a longer one would cost is in `Docs/reel-loops.md` §4.10)
    static let openBars = 64                 // §1.2: no chord grid, however long, opens the reel on more than this
    static let fallbackBars = 8              // §1.2: the chord grid's own default — 8 steps, a bar each
}

/// §2.7: what one sitting recorded, in whole bars. `firstBar` counts from the start of the tape; `bars` counts a bar that was only begun. No bars: nothing was played.
struct ReelSession: Equatable {
    var firstBar = 0
    var bars = 0
    var lead = 0                             // how many of them went by before its first note
    var over = false                         // another has begun since: it grows no more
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
    return min(ReelLoopLimits.openBars, max(ReelLoopLimits.minBars, Int((longest / barBeats - 1e-6).rounded(.up))))
}

/// §1.4: the length to open with when only `recorded` bars are there: the default, halved until the recording fills it. A loop with a silent tail would sound broken.
func reelOpeningBars(_ wanted: Int, recorded: Int) -> Int {
    var n = min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, wanted))
    while n > max(1, recorded) { n = (n + 1) / 2 }
    return n
}

// MARK: §1.6 what the page remembers (REEL PAGE §1)

/// The window, LOOP | FOLLOW and the export toggles as they were left. Saved with the session (`PluginState.reelView`), in no preset and no scene, and no undo step: how the page is looked at, not the music. Every field is optional and
/// none can fail to decode: one that is missing opens as a page with nothing remembered does.
struct ReelRemembered: Codable, Equatable {
    var start: Double?                          // the window's first beat, on the tape…
    var tape: UInt32?                           // …with this id (`SessionTape.id`): on any other it means nothing
    var sitting: Double?                        // …and where the newest session on it began. One begun since is opened at its own start
    var bars: Int?                              // the window's length…
    var wanted: Int?                            // …and the one it stood in for, if the recording was too short for that: it is what opens on another tape
    var follow: Bool?
    var master: Bool?
    var outputs: UInt8?                         // bit 0 = A … bit 3 = D
    var silent: UInt8?                          // the outputs switched off in the reel, the same bits; nil: none
    init() {}
    init(from decoder: Decoder) throws {
        guard let c = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        func read<T: Decodable>(_ k: CodingKeys) -> T? { (try? c.decodeIfPresent(T.self, forKey: k)) ?? nil }
        start = read(.start).flatMap { $0 >= 0 && $0 <= reelLastBeat ? $0 : nil }
        tape = read(.tape); sitting = read(.sitting); bars = read(.bars); wanted = read(.wanted); follow = read(.follow); master = read(.master); outputs = read(.outputs); silent = read(.silent)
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
/// What the page shows `elapsed` beats after the engine last reported: the count, or where in the loop the playhead is. `away`: not where the page is looking (FOLLOW, until the bar line on which a move takes effect).
enum ReelNow: Equatable { case counting(Int), at(Double), away }
func reelNow(counting: Bool, startsIn: Double, at: Double, span: Double, elapsed: Double) -> ReelNow {
    let left = startsIn - elapsed, whole = max(1e-6, span)
    if counting, left > 1e-6 { return .counting(max(1, Int((left - 1e-6).rounded(.up)))) }
    let r = (counting ? -left : at + elapsed).truncatingRemainder(dividingBy: whole)                    // (the count ran out between two reports: the loop is playing)
    return .at(r < 0 ? r + whole : r)
}

// MARK: §1.7 FOLLOW — on through the session, the window turning with it (REEL PAGE §2)

/// What the player is handed: where on the tape it goes round, and where it starts over. LOOP: the window, from its top. FOLLOW: the whole session, from the window.
struct ReelRange: Equatable {
    var start: Double                           // beats on the tape
    var span: Double                            // how much is played before it goes round to `start`
    var top = 0.0                               // beats from `start`: where it begins when it begins over
    var page = 0.0                              // FOLLOW: the window's length. 0: LOOP
}
/// Where the window lies once playback is `at` beats into the session, if it lay at `from`: whole windows on from there. Playback that is behind it has gone round the session's end, and from then on the windows count from the
/// session's first bar. ONE rule: the player begins over by it, and the page turns by it.
func reelPageStart(from: Double, page: Double, at: Double) -> Double {
    guard page > 0 else { return 0 }
    let origin = at > from - 1e-4 ? from : 0
    return origin + max(0, ((at - origin + 1e-4) / page).rounded(.down)) * page
}

/// The bar line a move in FOLLOW takes effect on: the next one after `beat`. On a bar line that is the one after, because what begins there has been struck. ONE rule: the player moves by it, and the line on the page with it.
func reelNextLine(after beat: Double, barBeats: Double) -> Double { let bar = max(1e-3, barBeats); return (((beat + 1e-3) / bar).rounded(.down) + 1) * bar }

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
    static let minWindowW: CGFloat = 10         // the loop stays findable in an hours-long session
    static let grab: CGFloat = 22               // REEL PAGE §6.5: it can be taken hold of this far from its middle on either side, however thin it is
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
/// Does a finger that comes down at `x` take hold of the window?
func reelStripGrabs(_ l: ReelLoop, atX x: CGFloat, stripBars: Int, width: CGFloat) -> Bool {
    let w = reelStripWindow(l, stripBars: stripBars, width: width)
    return abs(x - (w.x + w.w / 2)) <= max(w.w / 2, ReelStripMetrics.grab)
}
/// …and drags it by `dx`: whole loop lengths from where it was, so it keeps to the first loop's grid (Paul, 2026-12-23).
/// `on`: the stretch of the session it is dragged over (nil: the strip of a session that is not split). `within`: it stays inside that stretch.
func reelStripDragged(_ from: ReelLoop, by dx: CGFloat, width: CGFloat, lastBar: Int, on s: ReelSpan? = nil, within: Bool = false) -> ReelLoop {
    guard width > 0 else { return from }
    let bars = dx / width * CGFloat(s?.bars ?? reelStripBars(from, lastBar: lastBar)), one = max(1, from.bars)
    var n = Int((bars / CGFloat(one)).rounded())
    if within, let s = s {          // (where the stretch shows the session's end, as far as the last loop, which may hang past it)
        let ahead = s.end > lastBar ? Int.max : max(0, floorDiv(s.end - from.endBar, one))
        n = min(ahead, max(-max(0, floorDiv(from.startBar - s.from, one)), n))
    }
    return reelStep(from, by: n, lastBar: lastBar)
}
/// …and if not, it puts the window's middle where it is: on whole bars, and inside the recording. The grid goes with it.
func reelStripCentred(_ l: ReelLoop, atX x: CGFloat, width: CGFloat, lastBar: Int, on s: ReelSpan? = nil) -> ReelLoop {
    guard width > 0 else { return l }
    let bar = (s?.from ?? 0) + Int((min(1, max(0, x / width)) * CGFloat(s?.bars ?? reelStripBars(l, lastBar: lastBar))).rounded(.down))
    return ReelLoop(startBar: max(0, min(bar - l.bars / 2, lastBar + 1 - l.bars)), bars: l.bars)
}
/// A finger on the strip (REEL PAGE §6.5): it takes hold of the window, or brings it to where it is and has hold of it there.
/// Of two fingers, one on each part of a split strip, the one that came down last has it; the other does nothing more until it has been lifted (review of 2027-01-02: each pulled the window back to itself).
struct ReelGrip {
    private struct Touch: Equatable { var start: CGPoint, within: Bool }
    private var old: Touch?
    /// Is the touch that came down at `start` the one that has the window, or a new one?
    func hears(from start: CGPoint, within: Bool) -> Bool { old != Touch(start: start, within: within) }
    private var from: CGPoint?, loop = ReelLoop(startBar: 0, bars: 1), moved = false
    private var on: ReelSpan?, within = false           // the stretch as it was when the finger came down: it is what the finger is measured against
    /// The touch that came down at `start` is at `x`. A new one is told by where it came down: one that the system takes away never says that it is over.
    mutating func touch(_ p: inout ReelPageModel, from start: CGPoint, to x: CGFloat, width: CGFloat, on s: ReelSpan? = nil, within inside: Bool = false) -> ReelCommand? {
        guard hears(from: start, within: inside) else { return nil }
        var ask: ReelCommand?
        if from != start || within != inside {
            if let was = from, within != inside { old = Touch(start: was, within: within) }
            on = s; within = inside
            if !p.grabs(atX: start.x, width: width, on: on) { ask = p.centre(atX: start.x, width: width, on: on) }
            from = start; loop = p.loop; moved = false
        }
        if !moved, reelStripDragged(loop, by: x - start.x, width: width, lastBar: p.session.lastBar, on: on, within: within) == loop { return ask }      // (held still it leaves FOLLOW to turn the page)
        moved = true
        return p.drag(from: loop, by: x - start.x, width: width, on: on, within: within) ?? ask
    }
    mutating func letGo() { from = nil; old = nil }
    /// The finger on that part of a split strip was lifted. True: it was the one that had the window.
    mutating func letGo(within part: Bool) -> Bool {
        if old?.within == part { old = nil; return false }
        guard within == part else { return false }
        from = nil; return true
    }
}
/// Where the loops meet, inside the strip. Empty when they are too close together to tell apart.
func reelStripLines(_ l: ReelLoop, stripBars: Int, width: CGFloat) -> [CGFloat] {
    let per = width / CGFloat(max(1, stripBars)), step = max(1, l.bars)
    guard CGFloat(step) * per >= ReelStripMetrics.minLineGap else { return [] }
    return stride(from: reelFirstStart(l), to: stripBars, by: step).filter { $0 > 0 }.map { CGFloat($0) * per }
}
/// How many bars wide its activity is drawn: one per beat, until they would be thinner than 3 pt.
func reelStripBins(beats: Double, width: CGFloat) -> Int { max(1, min(Int(width / 3), Int(beats.rounded(.up)))) }
/// Per output, per lane, per bin, 0…1: how much of that lane it played there. `counts` are the tape's note-ons per beat (`SessionTape.activity`: `lanes` lists for each output). An output's lanes are measured together, against its own
/// busiest bin, so stacked they never pass 1 and a quiet output still reads.
/// `from`: the beat the first bin begins on. `shared`: a beat that lies in two bins counts in both, for its share (a bar of 7/8 ends in the middle of one).
func reelStripActivity(counts: [[UInt16]], lanes: Int, from: Double = 0, beats: Double, bins: Int, shared: Bool = false) -> [[[Double]]] {
    guard lanes > 0 else { return [] }
    let first = max(0, Int(from.rounded(.down)))
    return stride(from: 0, to: counts.count, by: lanes).map { o in
        guard bins > 0, beats > 0 else { return [[Double]](repeating: [], count: lanes) }
        var out = [[Double]](repeating: [Double](repeating: 0, count: bins), count: lanes)
        for l in 0..<lanes { for (i, n) in counts[o + l].dropFirst(first).prefix(Int(beats.rounded(.up)) + 1).enumerated() where n > 0 {
            let at = (Double(first + i) - from) * Double(bins) / beats, b = Int(max(0, at) + 1e-6), ends = at + Double(bins) / beats
            guard b < bins else { continue }
            if shared, ends > Double(b + 1) + 1e-6, at >= 0 {
                var x = at; while x < ends - 1e-6, Int(x + 1e-6) < bins { let c = Int(x + 1e-6), to = min(ends, Double(c + 1)); out[l][c] += Double(n) * (to - x) / (ends - at); x = to }
            } else { out[l][b] += Double(n) * (shared && at < 0 ? max(0, ends) / (ends - at) : 1) }
        } }      // (the hair: 28 / 88 × 88 is a shade under 28, and two beats would land in one bin)
        let peak = (0..<bins).map { b in out.reduce(0) { $0 + $1[b] } }.max() ?? 0
        return peak > 0 ? out.map { $0.map { $0 / peak } } : out
    }
}
/// Which outputs have played nothing in the session.
func reelSilent(_ counts: [[UInt16]], lanes: Int) -> [Bool] { stride(from: 0, to: counts.count, by: max(1, lanes)).map { o in counts[o..<min(counts.count, o + lanes)].allSatisfy { $0.isEmpty } } }

// MARK: §6 the split strip (Paul, 2027-01-02: his pick B of `Docs/reel-split-strip/`)
//
// A session longer than 256 bars has a strip in two: the whole of it, thin, with the time; and below that a stretch of it around the window, with bar numbers, where a few bars are wide enough to take hold of.

/// What a part of the strip shows: `bars` bars of the session, from its bar `from`.
struct ReelSpan: Equatable { var from = 0, bars = 1; var end: Int { from + bars } }
extension ReelLoop { func seen(from bar: Int) -> ReelLoop { ReelLoop(startBar: startBar - bar, bars: bars) } }

enum ReelSplitMetrics {
    static let over = 256                       // a session of more bars than this is split, and this is the least the stretch shows
    static let windows = 4                      // …or as many windows, when that is more
    static let timeGap: CGFloat = 120, barGap: CGFloat = 80, labelW: CGFloat = 40, binW: CGFloat = 2.5
}
func reelSplits(sessionBars: Int) -> Bool { sessionBars > ReelSplitMetrics.over }

/// What the stretch does about a window that has moved. `near`: it stands still until the window comes near an end of it, then has it in its middle again. `centred`: the window is being dragged along the whole session, and stays in its middle.
/// `still`: the window is being dragged along the stretch itself, which doesn't move or change its scale while any of the window is on it.
enum ReelStretchHold { case near, centred, still }
func reelStretch(_ l: ReelLoop, was: ReelSpan, sessionBars: Int, hold: ReelStretchHold) -> ReelSpan {
    let all = max(1, max(sessionBars, l.endBar)), n = min(all, max(ReelSplitMetrics.over, ReelSplitMetrics.windows * l.bars)), middle = l.startBar + l.bars / 2
    let centred = ReelSpan(from: max(0, min(all - n, middle - n / 2)), bars: n)
    // (a window that hangs past the session's end makes the stretch longer or lets it start later. Dragged back inside, it must not take that away under the finger)
    if hold == .still, was.bars >= ReelSplitMetrics.over, l.startBar < was.end, l.endBar > was.from { return was }
    guard hold == .near, was.bars == n, was.end <= all else { return centred }
    return l.startBar >= was.from + n / 8 && l.endBar <= was.end - n / 8 ? was : centred
}
/// The window on the whole session: where it is, at least a hair wide. One that hangs past the session's end is cut off there (it is not moved).
func reelWholeWindow(_ l: ReelLoop, sessionBars: Int, width: CGFloat) -> (x: CGFloat, w: CGFloat) {
    let per = width / CGFloat(max(1, sessionBars)), x = max(0, min(width - 2, CGFloat(l.startBar) * per))
    return (x, min(width - x, max(2, CGFloat(l.bars) * per)))
}
/// The stretch's bar numbers, each over its line: every 32 bars, or what leaves them room.
func reelStretchMarks(_ s: ReelSpan, width: CGFloat) -> [ReelRulerMark] {
    let per = width / CGFloat(max(1, s.bars)); var n = 1
    while n < s.bars, CGFloat(n) * per < ReelSplitMetrics.barGap { n *= 2 }
    return stride(from: -floorDiv(-s.from, n) * n, to: s.end, by: n).map { ReelRulerMark(number: $0 + 1, x: CGFloat($0 - s.from) * per) }.filter { $0.x <= width - ReelSplitMetrics.labelW }
}
/// How many bars wide the stretch's activity is drawn: one for each bar of the music, or for 2, 4 … of them where that would be too thin.
func reelStretchBins(_ s: ReelSpan, width: CGFloat) -> Int {
    var n = 1
    while n < s.bars, width / CGFloat(s.bars) * CGFloat(n) < ReelSplitMetrics.binW { n *= 2 }
    return max(1, (s.bars + n - 1) / n)
}
/// Where each minute of the session begins, in beats from its first bar line: by the tempos on the tape, so a change of tempo brings them closer or further apart. Time played: while the host stood still none went by.
func reelMinutes(tempos: [(tick: Int, bpm: Double)], from: Int, to: Int) -> [Double] {
    let ppq = Double(SessionTape.ppq); var out = [0.0], at = Double(from), left = 60.0, bpm = tempos.first?.bpm ?? 120
    func go(until end: Double) {
        let perSecond = max(1, bpm) / 60 * ppq
        while at + left * perSecond <= end { at += left * perSecond; left = 60; out.append((at - Double(from)) / ppq) }
        left -= max(0, end - at) / perSecond; at = max(at, end)
    }
    for t in tempos where t.tick < to { if t.tick > from { go(until: Double(t.tick)) }; bpm = t.bpm }
    go(until: Double(to))
    return out
}
struct ReelTimeMark: Equatable { let label: String, x: CGFloat }
/// The times under the whole session: whole minutes, as many as have room. From an hour on they are hours and minutes.
func reelTimeMarks(minutes: [Double], beats: Double, width: CGFloat) -> [ReelTimeMark] {
    guard beats > 0, width > 0 else { return [] }
    func marks(_ n: Int) -> [(Int, CGFloat)] { stride(from: 0, to: minutes.count, by: n).map { ($0, CGFloat(minutes[$0] / beats) * width) } }
    let steps = [1, 2, 5, 10, 15, 30, 60, 120, 240, 480], every = steps.first { n in let m = marks(n); return zip(m, m.dropFirst()).allSatisfy { $1.1 - $0.1 >= ReelSplitMetrics.timeGap } } ?? 960
    return marks(every).filter { $0.1 <= width - ReelSplitMetrics.labelW }.map { ReelTimeMark(label: $0.0 == 0 || minutes.count <= 60 ? "\($0.0) MIN" : "\($0.0 / 60):" + ($0.0 % 60 < 10 ? "0" : "") + "\($0.0 % 60)", x: $0.1) }
}
/// The whole session, for VoiceOver.
func reelOverviewSpoken(_ l: ReelLoop, sessionBars: Int) -> String { "bar \(l.startBar + 1) of \(sessionBars)" }

// MARK: - §6 the page's frames

enum ReelPageMetrics {                            // GEOMETRY IS DEVICE-OWED: named so a device pass can retune without touching logic
    static let margin: CGFloat = 16, gap: CGFloat = 8, laneGap: CGFloat = 4
    static let stripH: CGFloat = 48, stripSmallH: CGFloat = 36, smallHeight: CGFloat = 420     // a short plug-in window gets a shorter strip
    static let wholeH: CGFloat = 14, timesH: CGFloat = 10, stretchH: CGFloat = 42, numbersH: CGFloat = 11       // the split strip: the whole session, its times, and the stretch with its bar numbers
    static let wholeSmallH: CGFloat = 12, timesSmallH: CGFloat = 4, stretchSmallH: CGFloat = 28                 // …in a short window: no times
    static let rulerH: CGFloat = 24                 // the bar numbers, and level with them the status tile (REEL PAGE §5.2)
    static let headerW: CGFloat = 98                // left of each roll: the output's letter, which switches it on and off, and its export toggle beside it, 44 each (Paul 2027-01-02)
    static let quietH: CGFloat = 40                 // an output that has played nothing all session
    static let touch: CGFloat = 44                  // REEL PAGE §4.4: the least a toggle can be hit on, either way
    static let keepsH: CGFloat = 36, keepsGap: CGFloat = 6
    static let controlH: CGFloat = 44, buttonW: CGFloat = 44, inner: CGFloat = 4, groupGap: CGFloat = 12
    static let lengthW: CGFloat = 64, startW: CGFloat = 68, modeW: CGFloat = 126, keepW: CGFloat = 76, masterW: CGFloat = 100, exportW: CGFloat = 112
    static let sendGap: CGFloat = 6, keepGap: CGFloat = 28          // REEL PAGE §4.5: MASTER belongs to EXPORT, KEEP to neither
    static let minLaneH: CGFloat = 40               // no roll is lower than this: with the gap, room for its toggle's 44
    static let holdDelay = 0.4, holdEvery = 0.1     // ‹ › −1 +1 held: how long before they repeat, and how long between two moves
    static let aroundShare = 0.25                   // how much of the session the rolls show before and after the loop, as a share of the loop's length
}

/// REEL PAGE §6.7: the groups of the bottom row, in reading order. Each has one width: a page too narrow for them in one row gets more rows, and nothing on them ever shrinks.
enum ReelControl: CaseIterable {
    case step, length, start, mode, keep, export, close
    var width: CGFloat {
        typealias M = ReelPageMetrics
        switch self {
        case .step: return 2 * M.buttonW + M.inner                              // ‹ ›
        case .length: return 2 * M.buttonW + M.lengthW + 2 * M.inner            // ÷2 8 BARS ×2
        case .start: return 2 * M.buttonW + M.startW + 2 * M.inner              // −1 BAR 9 +1
        case .mode: return M.modeW                                              // LOOP | FOLLOW
        case .keep: return M.keepW
        case .export: return M.masterW + M.sendGap + M.exportW                  // MASTER EXPORT 2
        case .close: return M.buttonW
        }
    }
    /// The gap to the group after it on the same row.
    static func gap(_ a: ReelControl, _ b: ReelControl) -> CGFloat { a == .keep ? ReelPageMetrics.keepGap : ReelPageMetrics.groupGap }
    static func width(_ row: [ReelControl]) -> CGFloat { row.reduce(0) { $0 + $1.width } + zip(row, row.dropFirst()).reduce(0) { $0 + gap($1.0, $1.1) } }
}
/// The rows for a page with `width` for them: everything on one; else what picks the window, then what is done with it, with LOOP | FOLLOW on whichever has the room; else as many as it takes.
func reelControlRows(width: CGFloat) -> [[ReelControl]] {
    let shapes: [[[ReelControl]]] = [[ReelControl.allCases], [[.step, .length, .start, .mode], [.keep, .export, .close]], [[.step, .length, .start], [.mode, .keep, .export, .close]], [[.step, .length], [.start, .mode], [.keep, .export, .close]]]
    if let fits = shapes.first(where: { $0.allSatisfy { ReelControl.width($0) <= width } }) { return fits }
    var rows: [[ReelControl]] = []
    for c in ReelControl.allCases { if let row = rows.last, ReelControl.width(row + [c]) <= width { rows[rows.count - 1].append(c) } else { rows.append([c]) } }
    return rows
}

struct ReelPageLayout: Equatable {
    var strip: CGRect
    var split: Bool                                 // a long session: the strip is two, `whole` over `stretch`
    var ruler: CGRect                               // over the rolls' plot, not over the headers
    var lanes: [CGRect]                             // A…D, header included
    var quiet: [Bool]                               // the thin ones
    var keeps: CGRect?
    var controls: [CGRect]                          // a row each of `rows`
    var rows: [[ReelControl]]
    var height: CGFloat                             // the page's own: the window's, or more when that is too short for everything at its size. Then it scrolls (REEL PAGE §6.7: nothing shrinks, nothing overlaps)
    /// The status tile: in the column of the letters, level with the bar numbers.
    var status: CGRect { CGRect(x: strip.minX, y: ruler.minY, width: ReelPageMetrics.headerW - 6, height: ruler.height) }
    private var small: Bool { strip.height < ReelPageMetrics.wholeH + ReelPageMetrics.timesH + ReelPageMetrics.stretchH }
    var whole: CGRect { CGRect(x: strip.minX, y: strip.minY, width: strip.width, height: small ? ReelPageMetrics.wholeSmallH : ReelPageMetrics.wholeH) }
    var times: CGRect? { small ? nil : CGRect(x: strip.minX, y: whole.maxY, width: strip.width, height: ReelPageMetrics.timesH) }
    var stretch: CGRect { let h = small ? ReelPageMetrics.stretchSmallH : ReelPageMetrics.stretchH; return CGRect(x: strip.minX, y: strip.maxY - h, width: strip.width, height: h) }
    /// Where a finger finds each: the whole session from the page's top edge down, the stretch from there to the bar numbers.
    var wholeTouch: CGRect { CGRect(x: strip.minX, y: 0, width: strip.width, height: stretch.minY + 4) }
    var stretchTouch: CGRect { CGRect(x: strip.minX, y: wholeTouch.maxY, width: strip.width, height: ruler.minY - wholeTouch.maxY) }
    var plotX: CGFloat { ruler.minX }
    var plotW: CGFloat { ruler.width }
    /// Where a finger finds output `o`'s letter (on and off), and beside it its export toggle: all of the row's height, and never less than 44 × 44.
    func onOff(_ o: Int) -> CGRect { let l = lanes[o], h = max(ReelPageMetrics.touch, l.height); return CGRect(x: l.minX, y: l.midY - h / 2, width: ReelPageMetrics.touch, height: h) }
    func toggle(_ o: Int) -> CGRect { onOff(o).offsetBy(dx: ReelPageMetrics.touch + ReelPageMetrics.inner, dy: 0) }
    /// …and the kept sections: their row, and as much of the gaps above and below it as makes 44.
    var keepsTouch: CGRect? { keeps.map { $0.insetBy(dx: 0, dy: min(0, ($0.height - ReelPageMetrics.touch) / 2)) } }
}

/// `silent[o]`: output o has played nothing all session. When all four have, none is thin (a page of four thin rows and a hole would say nothing).
func reelPageLayout(size: CGSize, silent: [Bool], hasKeeps: Bool, split: Bool = false) -> ReelPageLayout {
    typealias M = ReelPageMetrics
    let x = M.margin, w = max(1, size.width - 2 * M.margin)
    let outputs = FourfoldPorts.outputCount
    var quiet = (0..<outputs).map { $0 < silent.count && silent[$0] }
    if quiet.allSatisfy({ $0 }) { quiet = [Bool](repeating: false, count: outputs) }
    let thin = CGFloat(quiet.filter { $0 }.count), tall = CGFloat(outputs) - thin
    let small = size.height < M.smallHeight, splitH = small ? M.wholeSmallH + M.timesSmallH + M.stretchSmallH : M.wholeH + M.timesH + M.stretchH
    let strip = CGRect(x: x, y: M.margin, width: w, height: split ? splitH : small ? M.stripSmallH : M.stripH)
    let rows = reelControlRows(width: w)
    let controlsH = CGFloat(rows.count) * M.controlH + CGFloat(rows.count - 1) * M.gap
    let ruler = CGRect(x: x + M.headerW, y: strip.maxY + M.gap, width: max(1, w - M.headerW), height: M.rulerH)
    let least = ruler.maxY + tall * M.minLaneH + thin * M.quietH + CGFloat(outputs - 1) * M.laneGap + M.gap + (hasKeeps ? M.keepsH + M.gap : 0) + controlsH + M.margin
    let height = max(size.height, least)
    let controlsY = height - M.margin - controlsH
    let controls = rows.indices.map { CGRect(x: x, y: controlsY + CGFloat($0) * (M.controlH + M.gap), width: w, height: M.controlH) }
    let keeps = hasKeeps ? CGRect(x: x, y: controlsY - M.gap - M.keepsH, width: w, height: M.keepsH) : nil
    let bottom = (keeps?.minY ?? controlsY) - M.gap
    let laneH = max(1, (bottom - ruler.maxY - CGFloat(outputs - 1) * M.laneGap - thin * M.quietH) / max(1, tall))
    var y = ruler.maxY, lanes: [CGRect] = []
    for o in 0..<outputs {
        let h = quiet[o] ? M.quietH : laneH
        lanes.append(CGRect(x: x, y: y, width: w, height: h))
        y += h + M.laneGap
    }
    return ReelPageLayout(strip: strip, split: split, ruler: ruler, lanes: lanes, quiet: quiet, keeps: keeps, controls: controls, rows: rows, height: height)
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
/// One output's notes as its roll needs them: in the window, around it, the pitches they span, and quick to ask what sounds at a beat. The line asks that thirty times a second, and a window of 1024 bars can hold a hundred thousand notes.
struct ReelRoll: Equatable {
    let notes: [ReelNote], around: [ReelNote], lo: Int, hi: Int
    private let long: [Int], short: [Int]            // notes of more than a bar, and the others by where they start
    private static let most = 4.0                    // beats
    init(notes: [ReelNote] = [], around: [ReelNote] = []) {
        let span = reelRollPitches((notes + around).map { Int($0.pitch) })
        self.notes = notes; self.around = around; lo = span.lo; hi = span.hi
        long = notes.indices.filter { notes[$0].end - notes[$0].start > ReelRoll.most }
        short = notes.indices.filter { notes[$0].end - notes[$0].start <= ReelRoll.most }.sorted { (notes[$0].start, $0) < (notes[$1].start, $1) }
    }
    static func == (a: ReelRoll, b: ReelRoll) -> Bool { a.notes == b.notes && a.around == b.around }
    /// What sounds `at` beats into the window.
    func sounding(at: Double) -> [ReelNote] {
        var a = 0, b = short.count
        while a < b { let mid = (a + b) / 2; if notes[short[mid]].start < at - ReelRoll.most { a = mid + 1 } else { b = mid } }
        var out = long.filter { notes[$0].start <= at && notes[$0].end > at }
        while a < short.count, notes[short[a]].start <= at { if notes[short[a]].end > at { out.append(short[a]) }; a += 1 }
        return out.sorted().map { notes[$0] }
    }
}
/// The notes of a long window, as boxes: a bar is a point or two wide there, so notes of one lane and pitch that touch are one box. Grouped by lane and by how hard they were struck (the hardest in each point of width, in steps of 16), so a
/// whole roll is a few fills.
struct ReelInkGroup: Equatable { let lane: Int?; let vel: Int; let boxes: [CGRect] }
func reelRollInk(_ notes: [ReelNote], lo: Int, hi: Int, view: ReelView, size: CGSize) -> [ReelInkGroup] {
    let columns = max(1, Int(size.width.rounded(.up)))
    var rows: [Int: [UInt8]] = [:]                   // by lane and pitch: 0, nothing; else 1 + the velocity's step
    for n in notes {
        let box = reelNoteBox(n, lo: lo, hi: hi, view: view, size: size), a = min(columns - 1, max(0, Int(box.minX))), z = min(columns, max(a + 1, Int(box.maxX.rounded(.up)))), v = 1 + n.vel / 16
        rows[(((n.lane ?? -1) + 1) << 7) | Int(n.pitch), default: [UInt8](repeating: 0, count: columns)].withUnsafeMutableBufferPointer { p in for c in a..<z where p[c] < v { p[c] = v } }
    }
    var out: [Int: [CGRect]] = [:]
    for (key, row) in rows {
        let y = reelNoteBox(ReelNote(output: 0, pitch: UInt8(key & 127), vel: 0, start: 0, end: 1), lo: lo, hi: hi, view: view, size: size)
        var c = 0
        while c < columns {
            let v = row[c]; var z = c + 1
            while z < columns, row[z] == v { z += 1 }
            if v > 0 { out[(key >> 7) << 8 | Int(v), default: []].append(CGRect(x: CGFloat(c), y: y.minY, width: CGFloat(z - c), height: y.height)) }
            c = z
        }
    }
    return out.keys.sorted().map { k in ReelInkGroup(lane: k >> 8 == 0 ? nil : (k >> 8) - 1, vel: min(127, (k & 255) * 16 - 8), boxes: out[k]!.sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }) }
}
/// Every how many bars the ruler prints a number, so two never touch. `width`: the loop's.
func reelRulerEvery(bars: Int, width: CGFloat) -> Int {
    var n = 1
    while n < bars, width / CGFloat(max(1, bars)) * CGFloat(n) < 34 { n *= 2 }
    return n
}
/// Every how many bars a roll draws a line. Up to 64 bars each has its own; in a longer window they would be a grey smear, so none are closer than `minLineGap`.
func reelBarLineEvery(bars: Int, width: CGFloat) -> Int {
    guard bars > ReelLoopLimits.openBars else { return 1 }
    var n = 1
    while n < bars, width / CGFloat(bars) * CGFloat(n) < ReelStripMetrics.minLineGap { n *= 2 }
    return n
}
struct ReelRulerMark: Equatable { var number: Int, x: CGFloat }
/// The ruler's numbers: where the window's bars are on the tape, counted as `reelStartLabel` and the strip count them (Paul 2027-01-02; until then 1 to the window's length). Its first bar always, then every so many; what is around it has none.
func reelRuler(_ l: ReelLoop, barBeats: Double, width: CGFloat) -> [ReelRulerMark] {
    let view = ReelView(span: l.spanBeats(barBeats)), every = reelRulerEvery(bars: l.bars, width: view.loop(width).w)
    return stride(from: 0, to: l.bars, by: every).map { ReelRulerMark(number: l.startBar + $0 + 1, x: view.x(Double($0) * barBeats, width)) }
}

// MARK: - §5 what to export

enum ReelExportFile: Equatable {
    case master, output(Int)
    /// The word in the file's name.
    var label: String { switch self { case .master: return "Master"; case .output(let o): return FourfoldPorts.shortName(cable: o + 1) } }
}
/// Five independent toggles, every one that is on makes a file; and apart from them which outputs the reel is heard on. Switching one off silences it and leaves it out of the master. Its own file is its own toggle's business.
struct ReelExportChoice: Equatable {
    var master = true
    var outputs = [Bool](repeating: false, count: FourfoldPorts.outputCount)
    var heard = [Bool](repeating: true, count: FourfoldPorts.outputCount)
    init(master: Bool = true, outputs: [Bool] = [Bool](repeating: false, count: FourfoldPorts.outputCount), heard: [Bool] = [Bool](repeating: true, count: FourfoldPorts.outputCount)) { self.master = master; self.outputs = outputs; self.heard = heard }
    /// §1.5: as they were left; with nothing remembered the master alone, and every output heard.
    init(_ r: ReelRemembered) {
        func bits(_ m: UInt8?) -> [Bool] { (0..<FourfoldPorts.outputCount).map { (m ?? 0) >> UInt8($0) & 1 != 0 } }
        self.init(master: r.master ?? true, outputs: bits(r.outputs), heard: bits(r.silent).map { !$0 })
    }
    private static func mask(_ b: [Bool]) -> UInt8 { b.enumerated().reduce(0) { $0 | ($1.element ? 1 << UInt8($1.offset) : 0) } }
    var outputMask: UInt8 { ReelExportChoice.mask(outputs) }
    var heardMask: UInt8 { ReelExportChoice.mask(heard) }
    /// The files this makes for a loop where output o has notes ⇔ `sounding[o]`: the master, then A…D. An output with nothing in the loop makes none, and the master none when nothing of it is heard.
    func files(sounding: [Bool]) -> [ReelExportFile] {
        return (master && zip(sounding, heard).contains { $0 && $1 } ? [.master] : []) + outputs.indices.filter { outputs[$0] && $0 < sounding.count && sounding[$0] }.map { .output($0) }
    }
}

// MARK: - the words

func reelLoopLabel(_ l: ReelLoop) -> String { l.bars == 1 ? "BAR \(l.startBar + 1)" : "BARS \(l.startBar + 1)\u{2013}\(l.endBar)" }
func reelLengthLabel(_ bars: Int) -> String { bars == 1 ? "1 BAR" : "\(bars) BARS" }
/// REEL PAGE §6.3: the window's first bar, as the strip counts them.
func reelStartLabel(_ l: ReelLoop) -> String { "BAR \(l.startBar + 1)" }
func reelLoopSpoken(_ l: ReelLoop) -> String { l.bars == 1 ? "bar \(l.startBar + 1)" : "bars \(l.startBar + 1) to \(l.endBar)" }
/// The strip, for VoiceOver: an adjustable value that steps by whole loops.
func reelStripSpoken(_ l: ReelLoop, _ phase: ReelPageModel.Phase, follow: Bool = false) -> String { reelLoopSpoken(l) + (phase == .looping ? follow ? ", following" : ", looping" : phase == .counting ? ", about to start" : ", stopped") }
/// Said once when the page changes over, in the status tile's words. nil: nothing to say (a stop is not the reel's to announce).
func reelPhaseSpoken(_ phase: ReelPageModel.Phase, _ p: ReelPageModel) -> String? {
    switch phase {
    case .stopped: return nil
    case .counting: return ReelStatus.counting(max(1, Int((p.startsIn - 1e-6).rounded(.up)))).spoken
    case .looping: return "\(ReelStatus.reel.spoken), \(reelLoopSpoken(p.loop))"
    }
}
/// Do the kept sections' chips fit side by side in `width`? Then the row does not scroll: on iPadOS 17 a scroll view gives touches within a dozen points of its edge to the button next door (output D's export toggle, found 2026-12-24).
/// Reckoned a little wide: 7 pt a character, of a font that takes 6.6.
func reelKeepsFit(_ labels: [String], width: CGFloat) -> Bool { labels.reduce(0) { $0 + 58 + 7 * CGFloat($1.count) } + ReelPageMetrics.keepsGap * CGFloat(max(0, labels.count - 1)) <= width }
/// A keep's bars on its chip. One from an earlier session says so: its numbers count from that session's first bar.
func reelKeepChipLabel(_ l: ReelLoop, earlier: Bool) -> String { (earlier ? "EARLIER " : "") + (l.bars == 1 ? "\(l.startBar + 1)" : "\(l.startBar + 1)\u{2013}\(l.endBar)") }
/// The page with nothing to show: that there is nothing, or once PLAY is pressed how many bars it has of those it waits for. Labels and values only (REEL PAGE).
func reelEmptyLabel(_ bars: (has: Int, wants: Int)?) -> String { bars.map { "\($0.has) / \(reelLengthLabel($0.wants))" } ?? "TAPE EMPTY" }
func reelEmptySpoken(_ bars: (has: Int, wants: Int)?) -> String { bars.map { "\($0.has) of \(reelLengthLabel($0.wants).lowercased()) recorded" } ?? "Tape empty" }
func reelRollSpoken(output o: Int, notes: Int) -> String { "Output \(FourfoldPorts.shortName(cable: o + 1)), " + (notes == 0 ? "nothing in this window" : notes == 1 ? "1 note" : "\(notes) notes") }
func reelExportButtonLabel(_ n: Int) -> String { "EXPORT \(n)" }
func reelExportSpoken(_ n: Int) -> String { "Export, \(n) file\(n == 1 ? "" : "s")" }
/// REEL PAGE §7.1: a toggle's name; its value is "on" or "off".
func reelOutputSpoken(_ o: Int) -> String { "Reel output \(FourfoldPorts.shortName(cable: o + 1))" }
func reelToggleSpoken(_ f: ReelExportFile) -> String { switch f { case .master: return "Export master"; case .output: return "Export output \(f.label)" } }

// MARK: - §1.8 what is being heard (REEL PAGE §5)

/// What the outputs carry: the live engine; the live engine, with the reel `n` beats off; the reel.
enum ReelStatus: Equatable {
    case live, counting(Int), reel
    var label: String { switch self { case .live: return "LIVE"; case .counting(let n): return "\(n)"; case .reel: return "REEL" } }
    var spoken: String { switch self { case .live: return "Live"; case .counting(let n): return "Reel in \(n)"; case .reel: return "Playing reel" } }
}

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
    var page: Double?               // §1.7 FOLLOW: where the window it is in starts. nil: it loops
    var waiting = false             // the newest request has not been taken yet
    var endBeat = 0.0               // how far the tape is recorded
    var barBeats = 4.0              // §2.4: the host's bar
    var session = ReelSession()     // the newest one with anything in it
}

/// What the page asks the engine for. The range is always the page's loop.
enum ReelCommand: Equatable {
    case show                       // loop the range. From the live engine: count in to it, then start from its top. From another loop: at once, at the same place in it. Stopped: PLAY starts it from its top
    case slide                      // the range's edges move; what is playing carries on from the same place on the tape
    case fill                       // the same range, with more of it recorded; in FOLLOW, the next stretch of it
    case carry                      // LOOP ↔ FOLLOW: playback carries on from the same place on the tape, and what sounds there goes on sounding
    case leave                      // the page has closed: the live engine, whatever was asked for before
}

/// How far into the new loop the line goes the moment `c` is asked for — what the player will do with it (`ReelLooper.take`) — so it does not wait at the wrong place until the engine next reports. `at`: how far into the old one it is.
func reelLineAfter(_ c: ReelCommand, at: Double, oldStart: Double, newStart: Double, newSpan: Double, playing: Bool) -> Double {
    func inside(_ x: Double) -> Double { let span = max(1e-6, newSpan), r = x.truncatingRemainder(dividingBy: span); return r < 0 ? r + span : r }
    switch c {
    case .fill, .leave: return at
    case .show: return playing ? inside(at) : 0                                                     // the same place in the loop; picked while stopped, it starts from its top
    case .slide, .carry: return inside(oldStart + at - newStart)                                    // the same place on the tape
    }
}

/// The reel page as a value: which session and which loop of it are shown, and what to ask of the engine next. Level-triggered: every `poll` compares what the page wants with what the engine reports and asks again until they agree,
/// so a request that is lost (or that the engine could not take while it was not rendering) heals by itself.
struct ReelPageModel: Equatable {
    enum Phase: Equatable { case stopped, counting, looping }

    private(set) var loop = ReelLoop(startBar: 0, bars: ReelLoopLimits.fallbackBars)
    private(set) var session = ReelSession()    // the one the loop is in: the strip spans it and the bar numbers count from its first
    private(set) var seated = false             // something is recorded and the page has picked its loop
    private(set) var follow = false             // §1.7: play on through the session, the page turning with it
    private(set) var waitsFor: Int?             // §1.4: opened with nothing recorded, and now playing: how many bars are let through first
    private(set) var engine = ReelEngineState()
    private var openedEmpty = false
    private var left = ReelRemembered()         // §1.6: what the page was opened with…
    private var tape: UInt32 = 0                // …and the tape it was opened on
    private var reopening = true                // it has not had a window yet
    private var wished: Int?                    // the length to remember besides the window's own, while it stands on a shorter one because the recording was too short
    private var pickedStart = 0.0, pickedBars = 1, pickedBar = 4.0       // the window as it was last put somewhere: its first beat on the tape, its bars, and how long a bar was then. What is remembered, and what a new time signature measures again
    private var asked = false                   // …and something has been asked for since the last report
    private var stagedTo = -1.0                 // how far the tape was recorded the last time the range was handed over
    private var doubts = 0                      // polls in a row on which the engine was not doing what was asked
    private var complete = false                // what was recorded up to the moment the reel took over has been read, to the last note-off
    private var turned = false                  // §1.7: the page has turned by its own clock and the player has not been handed the stretch after it yet
    private var moving = false                  // §1.7 FOLLOW: a move has been asked for and its bar line has not come yet. Until it does, the engine's window is not the page's

    init(left: ReelRemembered = ReelRemembered(), tape: UInt32 = 0) { self.left = left; self.tape = tape; follow = left.follow ?? false }

    var barBeats: Double { max(0.0001, engine.barBeats) }
    /// Where the loop lies on the tape, in beats.
    var start: Double { Double(session.firstBar + loop.startBar) * barBeats }
    var span: Double { loop.spanBeats(barBeats) }
    var view: ReelView { ReelView(span: span) }
    /// What the player is to go round.
    var range: ReelRange {
        guard follow else { return ReelRange(start: start, span: span) }
        return ReelRange(start: Double(session.firstBar) * barBeats, span: Double(session.bars) * barBeats, top: loop.startBeat(barBeats), page: span)
    }
    /// Playing and not looping yet is a count, whether or not the engine has said so.
    var phase: Phase { !engine.playing ? .stopped : engine.looping ? .looping : .counting }
    /// How many beats are left of the count as of the last report.
    var startsIn: Double { engine.counting ? engine.startsIn : reelTakeover(after: engine.endBeat, barBeats: barBeats) - engine.endBeat }

    /// §1.8: read from what the player says it is doing, never from what it was asked. `now`: the count, reckoned on from the last report. While the transport is stopped nothing sounds, and it says what PLAY will start: the reel, if the
    /// player has it or has it coming.
    func status(_ now: ReelNow) -> ReelStatus {
        guard seated else { return .live }
        if engine.looping || !engine.playing && (engine.waiting || asked) { return .reel }
        guard engine.playing, engine.counting else { return .live }
        if case .counting(let n) = now { return .counting(n) }
        return .reel                                    // (the count has run out since: the bar line is behind us)
    }
    /// How many whole bars there are of those the page waits for (`waitsFor`).
    var waited: (has: Int, wants: Int)? { waitsFor.map { (engine.session.isEmpty ? 0 : min($0, max(0, wholeBars)), $0) } }
    /// Whole bars recorded of the newest session, from the first with a note in it.
    private var wholeBars: Int { Int((engine.endBeat / barBeats + 1e-6).rounded(.down)) - engine.session.firstBar - engine.session.lead }

    var canStepBack: Bool { seated && loop.startBar > reelFirstStart(loop) }
    var canStepForward: Bool { seated && loop.startBar < reelLastStart(loop, lastBar: session.lastBar) }
    var canNudgeBack: Bool { seated && loop.startBar > 0 }
    var canNudgeForward: Bool { seated && loop.startBar < session.lastBar }
    var canHalve: Bool { seated && loop.bars > ReelLoopLimits.minBars }
    /// (Not past the end of what is recorded: a window that holds the last bar already would only gain silence.)
    var canDouble: Bool { seated && reelCanDouble(loop) && loop.endBar < session.bars }

    /// The timer: take in a fresh report and say what to ask for, if anything (carrying a request out reads the loop, so the rolls follow). `defaultBars` is called only when the page picks its loop, `holding` (the session a beat of
    /// the tape lies in) only when it goes back to one it was left on.
    mutating func poll(_ s: ReelEngineState, defaultBars: () -> Int, holding: (Double) -> ReelSession = { _ in ReelSession() }) -> ReelCommand? {
        let was = engine
        engine = s; asked = false
        func letThrough(_ wanted: Int) -> Int { min(max(1, wanted), ReelLoopLimits.fallbackBars) }  // opened with nothing recorded: a loop's length is played before one takes over, 8 bars at the most
        func chosen() -> Int { min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, (reopening ? left.wanted ?? left.bars : nil) ?? defaultBars())) }
        guard !s.session.isEmpty else { seated = false; openedEmpty = true; waitsFor = s.playing ? letThrough(chosen()) : nil; return nil }
        if !seated || s.endBeat < was.endBeat - 1e-6 {                                              // the first notes, or a tape that was cleared
            let wanted = chosen()
            if openedEmpty, s.playing, wholeBars < letThrough(wanted) { waitsFor = letThrough(wanted); return nil }
            openedEmpty = false; waitsFor = nil; seated = true; complete = false
            session = s.session; session.bars = recordedBars
            loop = ReelLoop(startBar: session.lead, bars: reelOpeningBars(wanted, recorded: session.bars - session.lead))      // §1.4: the session's first loop, from the first bar with a note in it. (A transport that ran for a while before anything sounded has recorded silence)
            if reopening, let at = left.start, left.tape == tape, let sitting = left.sitting, abs(sitting - Double(session.firstBar) * barBeats) < 1e-6 {      // §1.6: …or the window that was left, on this tape, with no session begun since
                let there = holding(at)
                if !there.isEmpty, there.firstBar != session.firstBar { session = there }           // (it was left on an earlier one: a keep's)
                loop = reelReopened(startBar: Int((at / barBeats).rounded()) - session.firstBar, bars: left.bars ?? wanted, recorded: session.bars)
            }
            wished = loop.bars == wanted ? nil : wanted
            reopening = false; picked()
            return hand(.show)
        }
        if s.barBeats != was.barBeats {                                                             // §2.4 a new time signature: the same place on the tape, in its bars. One that comes and goes leaves the window where it was
            let there = holding(pickedStart)
            session = there.isEmpty ? s.session : there; if session.firstBar == s.session.firstBar { session.bars = recordedBars }
            loop = reelReopened(startBar: Int((pickedStart / barBeats).rounded()) - session.firstBar, bars: Int((Double(pickedBars) * pickedBar / barBeats).rounded()), recorded: session.bars)
            return hand(follow ? .carry : .slide)                                                   // (even if the beats are the same: it lays them on the host's new bars)
        }
        if s.session.firstBar == session.firstBar { session.bars = recordedBars }                   // (it grows while the live engine is still heard: until the count is over, and never after)
        if !s.waiting { moving = false }
        if !s.waiting || s.playing && !follow {     // (a stopped engine may not be rendering, so it cannot have taken what is waiting: asking again would only repeat the read. In FOLLOW a move is let wait for its bar line)
            if !isPlayers(s) {
                doubts += 1                                                                         // once: it may simply not have got there yet. Twice running: it was lost
                return doubts < 2 ? nil : hand(follow && s.looping ? .carry : .show)
            }
            doubts = 0
        }
        if !s.looping { complete = false }
        let over = s.looping && !complete; if over { complete = true }      // once as the reel takes over: a report can come between the last beat before it and the note-offs that fall on its bar line, and those move the tape's end no further
        if keepUp(s) || turned || over { return hand(.fill) }
        return s.endBeat > stagedTo + 1e-9 && (follow || stagedTo < start + span + view.around) ? hand(.fill) : nil
    }
    /// Is what the page wants what the player is playing, or counting in to?
    private func isPlayers(_ s: ReelEngineState) -> Bool { let r = range; return (s.looping || s.counting) && abs(s.rangeStart - r.start) < 1e-6 && abs(s.rangeEnd - r.start - r.span) < 1e-6 && (s.page != nil) == follow }
    /// §1.7 FOLLOW: the window goes where the player's is. True: it turned. The page has a clock of its own (`turn`) that can be a moment ahead of a report: it is not turned back for that.
    private mutating func keepUp(_ s: ReelEngineState) -> Bool {
        guard follow, seated, s.looping, !moving, let page = s.page else { return false }
        let there = Int((page / barBeats).rounded()) - session.firstBar, end = min(session.bars, there + loop.bars)
        guard there != loop.startBar, there >= 0, there < max(1, session.bars) else { return false }
        if loop.startBar == (end < session.bars ? end : 0), Double(session.firstBar + end) * barBeats - s.at < 1 { return false }
        loop.startBar = there; picked()
        return true
    }
    private mutating func picked() { pickedStart = start; pickedBars = loop.bars; pickedBar = barBeats }
    /// The bar the window starts on when playback is at beat `at` of the tape: the player's own rule.
    func pageBar(at: Double) -> Int { follow ? Int((reelPageStart(from: loop.startBeat(barBeats), page: span, at: intoSession(at)) / barBeats).rounded()) : loop.startBar }
    private func intoSession(_ at: Double) -> Double { let r = range, x = (at - r.start).truncatingRemainder(dividingBy: max(1e-6, r.span)); return x < 0 ? x + r.span : x }
    /// The page's own clock: playback, reckoned on from the last report, is at `at` on the tape. It turns the page on the bar line, not when the engine is next asked. True: it turned. The player has the next stretch in hand already, so it
    /// is not kept waiting for here; the next `poll` hands over the one after.
    mutating func turn(at: Double) -> Bool {
        guard follow, seated, engine.playing, engine.looping, !moving else { return false }
        let there = pageBar(at: at)
        guard there != loop.startBar else { return false }
        loop.startBar = there; turned = true; picked()
        return true
    }
    /// FOLLOW: a move takes effect on the next bar line, and what plays keeps to the host's bars, so from where it is now that line can be told: at beat `line` of the tape, playback goes to `to`. nil: nothing is on its way.
    func landing(from at: Double) -> (line: Double, to: Double)? {
        guard follow, moving, engine.playing, engine.looping else { return nil }
        return (range.start + reelNextLine(after: at - range.start, barBeats: barBeats), start)
    }
    /// FOLLOW: where in the window the line is when playback is at `at` on the tape. A move to another session is on its way until its bar line, and till then that is not in this one at all.
    func line(at: Double) -> ReelNow {
        let x = intoSession(at) - loop.startBeat(barBeats)
        return at > range.start - 1e-3 && at < range.start + range.span + barBeats && x > -view.around && x < span + view.around ? .at(x) : .away
    }
    /// How many bars of the newest session are recorded — or will be, by the time the loop takes over from the live engine.
    private var recordedBars: Int {
        if engine.session.over { return max(1, engine.session.bars) }
        let live = phase == .counting
        return max(1, live ? Int(((engine.endBeat + startsIn) / barBeats).rounded()) - engine.session.firstBar : Int((engine.endBeat / barBeats - 1e-6).rounded(.up)) - engine.session.firstBar)
    }
    /// §1.6: what to remember of the page as it stands. Until it has a window, whatever it was opened with stays.
    func remembered(_ c: ReelExportChoice) -> ReelRemembered {
        var r = left
        if seated { r.start = pickedStart; r.tape = tape; r.sitting = Double(engine.session.firstBar) * barBeats; r.bars = pickedBars; r.wanted = wished }
        r.follow = follow; r.master = c.master; r.outputs = c.outputMask; r.silent = c.heard.contains(false) ? c.heardMask ^ 0x0F : nil
        return r
    }
    /// A tap or a drag: take in a fresh report without deciding anything, so the move is judged on how things are now.
    mutating func sync(_ s: ReelEngineState) {
        guard seated, !s.session.isEmpty, s.barBeats == engine.barBeats, s.endBeat >= engine.endBeat - 1e-6 else { return }
        engine = s
        if !s.waiting { moving = false }
        _ = keepUp(s)                                                                               // (what the tap is about is the window playback is in now)
    }

    /// LOOP | FOLLOW. Playback carries on from where it is: LOOP goes on to repeat the window in view.
    mutating func set(follow on: Bool) -> ReelCommand? {
        guard on != follow else { return nil }
        follow = on
        return seated ? hand(.carry) : nil
    }
    // §1.3 the moves. Each returns what to ask for; nil: nothing changed. In FOLLOW every one of them is the same request: from the new window's first bar, on the next bar line.
    mutating func step(_ n: Int) -> ReelCommand? { go(to: reelStep(loop, by: n, lastBar: session.lastBar), .show) }
    /// §6.5 the strip: a drag, from the window as it was taken hold of; a tap beside it.
    mutating func drag(from l: ReelLoop, by dx: CGFloat, width: CGFloat, on s: ReelSpan? = nil, within: Bool = false) -> ReelCommand? { go(to: reelStripDragged(l, by: dx, width: width, lastBar: session.lastBar, on: s, within: within), .show) }
    mutating func centre(atX x: CGFloat, width: CGFloat, on s: ReelSpan? = nil) -> ReelCommand? { go(to: reelStripCentred(loop, atX: x, width: width, lastBar: session.lastBar, on: s), .show) }
    func grabs(atX x: CGFloat, width: CGFloat, on s: ReelSpan? = nil) -> Bool { s.map { reelStripGrabs(loop.seen(from: $0.from), atX: x, stripBars: $0.bars, width: width) } ?? reelStripGrabs(loop, atX: x, stripBars: reelStripBars(loop, lastBar: session.lastBar), width: width) }
    mutating func nudge(_ n: Int) -> ReelCommand? { go(to: reelNudge(loop, by: n, lastBar: session.lastBar), .slide) }
    mutating func halve() -> ReelCommand? { go(to: reelHalved(loop), .slide) }
    mutating func double() -> ReelCommand? { canDouble ? go(to: reelDoubled(loop), .slide) : nil }
    /// A KEEP brings back its exact loop (as far as whole bars of the current time signature go), and with it the session it is in.
    mutating func load(startBeat: Double, endBeat: Double, session s: ReelSession) -> ReelCommand? {
        guard seated else { return nil }
        let l = reelKeepLoop(startBeat: startBeat, endBeat: endBeat, session: s, barBeats: barBeats), moved = s.firstBar != session.firstBar
        guard moved || l != loop else { return nil }
        if moved { session = s }
        if l.bars != loop.bars { wished = nil }
        loop = l; picked()
        return hand(.show)
    }

    private mutating func go(to l: ReelLoop, _ c: ReelCommand) -> ReelCommand? {
        guard seated, l != loop else { return nil }
        if l.bars != loop.bars { wished = nil }                                                     // (a length of the user's own from here on)
        loop = l; picked()
        return hand(c)
    }
    private mutating func hand(_ c: ReelCommand) -> ReelCommand {
        stagedTo = engine.endBeat; doubts = 0; turned = false; asked = true
        let c = follow && c == .slide ? .show : c
        if c == .show { moving = true }
        return c
    }
}

/// The loop a keep stands for, in bars of its session.
func reelKeepLoop(startBeat: Double, endBeat: Double, session s: ReelSession, barBeats: Double) -> ReelLoop {
    let bar = max(0.0001, barBeats), from = Int((startBeat / bar).rounded()) - s.firstBar, n = Int(((endBeat - startBeat) / bar).rounded())
    return ReelLoop(startBar: min(s.lastBar, max(0, from)), bars: min(ReelLoopLimits.maxBars, max(ReelLoopLimits.minBars, n)))
}
