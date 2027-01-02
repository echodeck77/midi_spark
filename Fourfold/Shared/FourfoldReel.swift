//  FourfoldReel.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §6): the reel page. Pick a loop of the session, hear it, export it.
//  Top to bottom: the STRIP (the whole session; drag the window along it, or tap beside it) · the STATUS TILE, what is being heard: live, the count, or the reel · one piano ROLL per output, the window in the middle with a little of what
//  comes before and after it, and its export toggle · the KEEPS, when there are any · the CONTROLS. It opens where it was left (REEL PAGE, 2026-12-24), the first time on the session's first loop. Outputs are neutral, notes wear the
//  colour of the lane that sent them, and there is no text on it but labels and values.
//  Everything decided or measured is in the pure layer (`ReelLoop.swift`: the loop, its moves, `ReelPageModel`, the frames, the words); what is in the loop comes from `loopContent`, the same answer the engine plays and the files are
//  written from. This file paints and passes on taps. Page state is ONE object and every leaf returns `AnyView`: the extension's main thread has a 1 MB stack. GEOMETRY IS DEVICE-OWED (`ReelPageMetrics`).

import SwiftUI
import UIKit

/// A share sheet for the REEL export (SMF files).
struct FourfoldShareSheet: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: urls, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - the page's state

/// A keep as its chip shows it.
struct ReelKeepChip: Equatable { var keep: ReelKeep, session: ReelSession, loop: ReelLoop, ofThisTape: Bool }

/// Asks the engine a few times a second, runs what `ReelPageModel` decides, and holds what the page shows. Main thread.
final class ReelPageState: ObservableObject {
    @Published private(set) var page = ReelPageModel() { didSet { stretch = stretched(hold) } }
    private(set) var stretch = ReelSpan()                    // §6 a long session's strip: what its lower part shows
    private var hold = ReelStretchHold.near
    @Published private(set) var minutes: [Double] = []       // …and where its minutes begin
    @Published private(set) var rolls = [ReelRoll](repeating: ReelRoll(), count: FourfoldPorts.outputCount)      // per output: the loop's notes, and those just before and after it
    @Published private(set) var sounding = [Bool](repeating: false, count: FourfoldPorts.outputCount)
    @Published private(set) var activity = [[UInt16]](repeating: [], count: FourfoldPorts.outputCount * SessionTape.activityLanes)
    @Published private(set) var keeps: [ReelKeepChip] = []
    @Published private(set) var choice = ReelExportChoice()
    @Published private(set) var files: [URL] = []
    @Published var sharing = false
    // What the engine said last, and when: `now` carries it on, so the count and the line move smoothly between two polls. `at`: where on the tape it is playing.
    private var counting = false, startsIn = 0.0, at = 0.0, saidAt = Date.distantPast
    private var lands: (line: Double, to: Double)?           // FOLLOW: a move on its way (`ReelPageModel.landing`)
    private weak var au: FourfoldAudioUnit?
    private var timer: Timer?
    private var written: ReelRemembered?                     // what the session holds of this page (REEL PAGE §1)

    func open(_ unit: FourfoldAudioUnit?) {
        au = unit
        takeUp(unit?.reelRemembered())
        poll()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)                // .common: it must go on while a finger is on the strip
        timer?.invalidate(); timer = t
    }
    func close() { guard timer != nil else { return }; timer?.invalidate(); timer = nil; remember(); au?.reelLeave() }
    deinit { close() }                                       // (a host can throw the page away without its ever saying it disappeared: the loop must not play on with nothing to stop it)

    /// The page as it was left: what the session says, or the start of the tape.
    private func takeUp(_ r: ReelRemembered?) {
        written = r
        choice = ReelExportChoice(r ?? ReelRemembered()); page = ReelPageModel(left: r ?? ReelRemembered(), tape: au?.reelTape ?? 0); au?.reelSetHeard(choice.heardMask)
    }
    private func remember() { let r = page.remembered(choice); if r != written { written = r; au?.reelRemember(r) } }
    func toggle(_ f: ReelExportFile) { switch f { case .master: choice.master.toggle(); case .output(let o): choice.outputs[o].toggle() }; remember() }

    /// An output's letter: heard from the reel or not. The live engine and OUT's own M are not touched.
    func switchOutput(_ o: Int) { choice.heard[o].toggle(); au?.reelSetHeard(choice.heardMask); remember() }

    private func poll() {
        guard let au else { return }
        let there = au.reelRemembered(); if there != written { takeUp(there) }                       // the host has opened another session under the page
        let s = au.reelEngineState(), old = page
        var p = page
        let ask = p.poll(s, defaultBars: { au.reelDefaultBars() }, holding: { [bar = s.barBeats] in au.reelSession(holding: $0, barBeats: bar) })
        if p != page { page = p }
        run(ask)
        remember()
        if p.session != old.session || s.endBeat != old.engine.endBeat { readTape(p) }
        readKeeps()
        if p.phase == .counting { counting = true; startsIn = p.startsIn; saidAt = Date(); return }
        counting = false
        let r = p.range
        if p.follow, s.waiting, !s.playing { return }                                                // (stopped, the app renders nothing: what was asked for last is taken when PLAY is pressed, and the line is where that will begin)
        if !s.looping { at = p.start } else if p.follow && s.waiting || abs(s.rangeStart - r.start) < 1e-6 && abs(s.rangeEnd - r.start - r.span) < 1e-6 { at = s.at; saidAt = Date(); lands = p.landing(from: at) }      // (else it has not taken the last move yet: the line goes on as it was. In FOLLOW that can be a bar)
    }
    private func readTape(_ p: ReelPageModel) {
        guard let au else { return }
        let a = au.reelActivity(p.session, barBeats: p.barBeats), m = reelSplits(sessionBars: p.session.bars) ? au.reelMinutes(p.session, barBeats: p.barBeats) : []
        if a != activity { activity = a }
        if m != minutes { minutes = m }
    }
    private func readKeeps() {
        guard let au else { return }
        let bar = page.barBeats, k = au.reelKeeps().map { k -> ReelKeepChip in let s = au.reelSession(holding: k.startBeat, barBeats: bar); return ReelKeepChip(keep: k, session: s, loop: reelKeepLoop(startBeat: k.startBeat, endBeat: k.endBeat, session: s, barBeats: bar), ofThisTape: reelKeepIsOf(k, tape: au.reelTape, lasts: au.reelTapeLasts)) }
        if k != keeps { keeps = k }
    }
    /// The kept sections of the session shown: marked on the strip, and KEEP's star is filled on one (REEL PAGE §6.6).
    var kept: [ReelLoop] { keeps.filter { $0.ofThisTape && $0.session.firstBar == page.session.firstBar }.map { $0.loop } }
    var isKept: Bool { kept.contains(page.loop) }

    private var grip = ReelGrip()
    func strip(from start: CGPoint, to x: CGFloat, width: CGFloat) { act { grip.touch(&$0, from: start, to: x, width: width) } }
    /// …of a split one: on the whole session, which takes the stretch along, and on the stretch, which stands still under the finger.
    func whole(from start: CGPoint, to x: CGFloat, width: CGFloat) { guard grip.hears(from: start, within: false) else { return }; hold = .centred; act { grip.touch(&$0, from: start, to: x, width: width, on: ReelSpan(from: 0, bars: max(1, $0.session.bars))) } }
    func stretch(from start: CGPoint, to x: CGFloat, width: CGFloat) { guard grip.hears(from: start, within: true) else { return }; hold = .still; act { [stretch] in grip.touch(&$0, from: start, to: x, width: width, on: stretch, within: true) } }
    /// The finger on that part of a split strip was lifted: nothing, if the other one has the window by now.
    func letGo(stretch part: Bool) { if grip.letGo(within: part) { lifted() } }
    func letGo() { grip.letGo(); lifted() }
    private func lifted() {
        hold = .near
        let to = stretched(.near); if to != stretch { objectWillChange.send(); stretch = to }
    }
    private func stretched(_ h: ReelStretchHold) -> ReelSpan { reelStretch(page.loop, was: stretch, sessionBars: page.session.bars, hold: h) }
    /// A tap or a drag.
    /// True: it moved.
    @discardableResult
    func act(_ move: (inout ReelPageModel) -> ReelCommand?) -> Bool {
        guard let au else { return false }
        let s = au.reelEngineState(), start = page.start, now = Date()
        var p = page
        p.sync(s)
        guard let ask = move(&p) else { return false }
        if !counting {
            let tempo = au.kernelDiagnostics().tempo, x = onTape(now, playing: s.playing, tempo: tempo)
            if p.follow || page.follow { at = s.playing || ask != .show ? x : p.start; lands = p.landing(from: x) }                        // (FOLLOW goes on from where it is until its bar line, and so does a change between the two)
            else if case .at(let into) = self.now(now, playing: s.playing, tempo: tempo) { at = p.start + reelLineAfter(ask, at: into, oldStart: start, newStart: p.start, newSpan: p.span, playing: s.playing) }
            saidAt = now
        }
        let other = p.session != page.session
        page = p
        run(ask)
        remember()
        if other { readTape(p) }
        return true
    }
    private func run(_ c: ReelCommand?) {
        if let c, let au { show(au.reelAsk(c, page.range, start: page.start, span: page.span)) }
    }
    /// The rolls: what is in the window, and what is around it.
    private func show(_ content: ReelLoopContent) {
        guard let au else { return }
        func perOutput(_ notes: [ReelNote]) -> [[ReelNote]] { (0..<FourfoldPorts.outputCount).map { o in notes.filter { $0.output == o } } }
        let n = perOutput(content.notes), a = perOutput(au.reelAround(start: page.start, span: page.span, reach: page.view.around, session: page.session, barBeats: page.barBeats))
        if (0..<FourfoldPorts.outputCount).contains(where: { n[$0] != rolls[$0].notes || a[$0] != rolls[$0].around }) { rolls = zip(n, a).map { ReelRoll(notes: $0, around: $1) } }
        if content.sounding != sounding { sounding = content.sounding }
    }

    private func elapsed(_ date: Date, playing: Bool, tempo: Double) -> Double { playing ? min(date.timeIntervalSince(saidAt), 0.6) * tempo / 60 : 0 }
    private func onTape(_ date: Date, playing: Bool, tempo: Double) -> Double {
        let x = at + elapsed(date, playing: playing, tempo: tempo)
        if let l = lands, x >= l.line { return l.to + x - l.line }
        return x
    }
    /// The count, or how far into the loop the line is.
    func now(_ date: Date, playing: Bool, tempo: Double) -> ReelNow {
        if page.follow, !(playing && counting) { return page.line(at: onTape(date, playing: playing, tempo: tempo)) }
        return reelNow(counting: playing && counting, startsIn: startsIn, at: at - page.start, span: page.span, elapsed: elapsed(date, playing: playing, tempo: tempo))
    }
    /// FOLLOW: the bar the window should be on by now. When that is not where it is, the page turns: on the bar line, by the drawing clock, not up to a quarter of a second later when the engine is next asked.
    func pageBar(_ date: Date, playing: Bool, tempo: Double) -> Int { playing && !counting ? page.pageBar(at: onTape(date, playing: playing, tempo: tempo)) : page.loop.startBar }
    func status(_ date: Date, playing: Bool, tempo: Double) -> ReelStatus { page.status(now(date, playing: playing, tempo: tempo)) }
    func turn(_ date: Date, tempo: Double) {
        var p = page
        guard let au, !counting, p.turn(at: onTape(date, playing: true, tempo: tempo)) else { return }
        page = p
        show(au.reelContent(start: p.start, span: p.span))
        remember()
    }

    // MARK: keep and export

    func keep() {
        guard let au, page.seated else { return }
        au.reelSetKeeps(reelAddKeep(au.reelKeeps(), startBeat: page.start, endBeat: page.start + page.span, beatsPerBar: page.barBeats, at: Date(), tape: au.reelTape, lasts: au.reelTapeLasts))
        readKeeps()
    }
    func drop(keep i: Int) { guard let au else { return }; au.reelSetKeeps(reelRemoveKeep(au.reelKeeps(), at: i)); readKeeps() }

    /// Write the chosen files to the app's "Reel exports" folder (the extension: a temporary one), uniquely named, and offer them.
    func export() {
        guard let au, page.seated else { return }
        let made = au.reelLoopFiles(start: page.start, span: page.span, barBeats: page.barBeats, choice: choice)
        var dir = FileManager.default.temporaryDirectory
        if PresetStore.useDocumentsFolder {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Reel exports", isDirectory: true)
            if (try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)) != nil { dir = docs }
        }
        let stamp = reelExportStamp(Date())
        var urls: [URL] = []
        for f in made {
            let wanted = reelKeepExportFileName(stamp: stamp, startBeat: page.loop.startBeat(page.barBeats), endBeat: page.loop.endBeat(page.barBeats), beatsPerBar: page.barBeats, label: f.label)
            let url = dir.appendingPathComponent(reelUniqueFileName(wanted, exists: { FileManager.default.fileExists(atPath: dir.appendingPathComponent($0).path) }))
            if (try? f.data.write(to: url)) != nil { urls.append(url) }
        }
        guard !urls.isEmpty else { return }
        files = urls; sharing = true
    }
}

// MARK: - the painters

private enum ReelInk {
    static let ground = Color(hex: 0x15161A), panel = Color(hex: 0x1B1D23), control = Color(hex: FourfoldStyle.control)
    static let ink = Color(hex: FourfoldStyle.selectedFill), value = Color(hex: FourfoldStyle.value), label = Color(hex: FourfoldStyle.label), key = Color(hex: FourfoldStyle.key)
    private static let lanes = FourfoldLaneTone.dark.map { Color(hex: $0) }, unknown = Color(hex: 0xAAB0BA)
    /// The lane that sent it; nil (or a fifth): the tape does not say.
    static func lane(_ l: Int?) -> Color { l.map { $0 >= 0 && $0 < lanes.count ? lanes[$0] : unknown } ?? unknown }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

/// The whole session: what each output played, its lanes stacked in their order, where the loops meet, what has been kept, and the window itself.
private struct ReelStripPicture: View {
    let activity: [[UInt16]], loop: ReelLoop, stripBars: Int, barBeats: Double, looping: Bool, kept: [ReelLoop]
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6), with: .color(ReelInk.panel))
            let beats = Double(stripBars) * barBeats
            reelDrawActivity(ctx, size, activity, from: 0, beats: beats, bins: reelStripBins(beats: beats, width: size.width), margin: 4, gap: 2)
            var lines = Path()
            for x in reelStripLines(loop, stripBars: stripBars, width: size.width) { lines.move(to: CGPoint(x: x, y: 0)); lines.addLine(to: CGPoint(x: x, y: size.height)) }
            ctx.stroke(lines, with: .color(.fourfoldOverlay(0.10)), lineWidth: 0.5)
            let per = size.width / CGFloat(max(1, stripBars))
            for k in kept { ctx.fill(Path(CGRect(x: CGFloat(k.startBar) * per, y: 0, width: max(2, CGFloat(k.bars) * per), height: 2)), with: .color(ReelInk.ink)) }
            let w = reelStripWindow(loop, stripBars: stripBars, width: size.width), box = Path(roundedRect: CGRect(x: w.x + 1, y: 1, width: max(1, w.w - 2), height: size.height - 2), cornerRadius: 4)
            ctx.fill(box, with: .color(ReelInk.ink.opacity(0.14)))
            ctx.stroke(box, with: .color(ReelInk.ink.opacity(looping ? 1 : 0.6)), lineWidth: 2)
        }
    }
}

/// What was played from beat `from` on: a row for each output that has played in the session, its lanes stacked.
private func reelDrawActivity(_ ctx: GraphicsContext, _ size: CGSize, _ activity: [[UInt16]], from: Double, beats: Double, bins: Int, margin: CGFloat, gap: CGFloat, shared: Bool = false) {
    let lanes = SessionTape.activityLanes, played = reelSilent(activity, lanes: lanes).enumerated().filter { !$0.element }.map { $0.offset }, rowH = (size.height - 2 * margin) / CGFloat(max(1, played.count))
    let levels = reelStripActivity(counts: activity, lanes: lanes, from: from, beats: beats, bins: bins, shared: shared)
    for (row, o) in played.enumerated() {
        var foot = [CGFloat](repeating: margin + CGFloat(row + 1) * rowH, count: bins)
        for l in 0..<lanes where !levels[o][l].isEmpty {
            var p = Path()
            for (b, v) in levels[o][l].enumerated() where v > 0 {
                let h = max(1, CGFloat(v) * (rowH - gap))
                foot[b] -= h
                p.addRect(CGRect(x: CGFloat(b) / CGFloat(bins) * size.width, y: foot[b], width: max(1, size.width / CGFloat(bins) - 0.5), height: h))
            }
            ctx.fill(p, with: .color(ReelInk.lane(l).opacity(0.7)))
        }
    }
}

/// A part of the split strip, without what moves on it: drawn again only when it shows other bars.
private struct ReelSpanPicture: View, Equatable {
    let activity: [[UInt16]], span: ReelSpan, barBeats: Double, aBarEach: Bool, margin: CGFloat
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: margin < 2 ? 3 : 6), with: .color(ReelInk.panel))
            let beats = Double(span.bars) * barBeats
            reelDrawActivity(ctx, size, activity, from: Double(span.from) * barBeats, beats: beats, bins: aBarEach ? reelStretchBins(span, width: size.width) : reelStripBins(beats: beats, width: size.width), margin: margin, gap: 1, shared: aBarEach)
        }
    }
}
/// …and what moves: which stretch of the session is below and where in it the window is, the times, the bar numbers, what has been kept.
private struct ReelSplitMarks: View {
    let layout: ReelPageLayout, loop: ReelLoop, stretch: ReelSpan, sessionBars: Int, times: [ReelTimeMark], looping: Bool, kept: [ReelLoop]
    var body: some View {
        Canvas { ctx, size in
            let top = layout.strip.minY, w = size.width, whole = layout.whole.offsetBy(dx: -layout.strip.minX, dy: -top), low = layout.stretch.offsetBy(dx: -layout.strip.minX, dy: -top), ink = ReelInk.ink
            let per = w / CGFloat(max(1, sessionBars)), near = w / CGFloat(max(1, stretch.bars)), head = low.minY + ReelPageMetrics.numbersH
            // the whole session: the stretch below as a frame, and the window in it
            let a = CGFloat(stretch.from) * per, z = min(w, CGFloat(stretch.end) * per)
            var fan = Path(); fan.move(to: CGPoint(x: a, y: whole.maxY)); fan.addLine(to: CGPoint(x: z, y: whole.maxY)); fan.addLine(to: CGPoint(x: w, y: low.minY)); fan.addLine(to: CGPoint(x: 0, y: low.minY)); fan.closeSubpath()
            ctx.fill(fan, with: .color(ink.opacity(0.05)))
            let frame = Path(roundedRect: CGRect(x: a + 0.5, y: whole.minY, width: max(4, z - a - 1), height: whole.height), cornerRadius: 3)
            ctx.fill(frame, with: .color(ink.opacity(0.16))); ctx.stroke(frame, with: .color(ink.opacity(0.8)), lineWidth: 1)
            for k in kept { ctx.fill(Path(CGRect(x: CGFloat(k.startBar) * per, y: whole.minY, width: max(2, CGFloat(k.bars) * per), height: 2)), with: .color(ink)) }
            let here = reelWholeWindow(loop, sessionBars: sessionBars, width: w)
            ctx.fill(Path(CGRect(x: here.x, y: whole.minY, width: here.w, height: whole.height)), with: .color(ink.opacity(here.w > 6 ? 0.45 : looping ? 1 : 0.6)))
            if let t = layout.times { for m in times { ctx.draw(Text(verbatim: m.label).font(ReelInk.mono(9, .bold)).foregroundColor(ReelInk.key), at: CGPoint(x: m.x, y: t.midY - top), anchor: .leading) } }
            // the stretch: bar numbers, and the window to take hold of
            for m in reelStretchMarks(stretch, width: w) {
                ctx.fill(Path(CGRect(x: m.x, y: low.minY, width: 0.5, height: low.height)), with: .color(.fourfoldOverlay(0.25)))
                ctx.draw(Text(verbatim: "\(m.number)").font(ReelInk.mono(9, .bold)).foregroundColor(ReelInk.label), at: CGPoint(x: m.x + 3, y: low.minY + ReelPageMetrics.numbersH / 2), anchor: .leading)
            }
            for k in kept where k.endBar > stretch.from && k.startBar < stretch.end {
                let from = max(0, CGFloat(k.startBar - stretch.from) * near), to = min(w, CGFloat(k.endBar - stretch.from) * near)
                ctx.fill(Path(CGRect(x: from, y: head, width: max(2, to - from), height: 2)), with: .color(ink))
            }
            let b = reelStripWindow(loop.seen(from: stretch.from), stripBars: stretch.bars, width: w), box = Path(roundedRect: CGRect(x: b.x + 1, y: low.minY + 1, width: max(1, b.w - 2), height: low.height - 2).intersection(CGRect(x: 1, y: 0, width: w - 2, height: size.height)), cornerRadius: 4)
            ctx.fill(box, with: .color(ink.opacity(0.14)))
            ctx.stroke(box, with: .color(ink.opacity(looping ? 1 : 0.6)), lineWidth: 2)
        }
    }
}

/// One output's notes: the loop in the middle, bright, and what comes before and after it, dim. Drawn only when they change; what moves is `ReelLinePicture`.
private struct ReelRollPicture: View, Equatable {
    let roll: ReelRoll, output: Int, startBar: Int, bars: Int, sessionBars: Int, barBeats: Double
    var body: some View {
        Canvas { ctx, size in
            let v = ReelView(span: Double(bars) * barBeats), loop = v.loop(size.width), focus = CGRect(x: loop.x, y: 0, width: loop.w, height: size.height)
            // the session's own stretch of the view: before its first bar and after its last there is nothing to show
            let a = max(0, v.x(-Double(startBar) * barBeats, size.width)), z = max(focus.maxX, min(size.width, v.x(Double(sessionBars - startBar) * barBeats, size.width)))
            ctx.fill(Path(roundedRect: CGRect(x: a, y: 0, width: z - a, height: size.height), cornerRadius: 6), with: .color(ReelInk.panel.opacity(0.45)))
            ctx.fill(Path(focus), with: .color(ReelInk.panel))
            let lo = roll.lo, hi = roll.hi
            func box(_ n: ReelNote) -> Path { Path(roundedRect: reelNoteBox(n, lo: lo, hi: hi, view: v, size: size), cornerRadius: 1.5) }
            var octaves = Path(), barLines = Path()
            for c in stride(from: lo, through: hi, by: 12) {
                let y = reelNoteBox(ReelNote(output: output, pitch: UInt8(clamping: c), vel: 0, start: 0, end: 1), lo: lo, hi: hi, view: v, size: size).midY
                octaves.move(to: CGPoint(x: focus.minX, y: y)); octaves.addLine(to: CGPoint(x: focus.maxX, y: y))
            }
            for b in stride(from: reelBarLineEvery(bars: bars, width: loop.w), to: bars, by: reelBarLineEvery(bars: bars, width: loop.w)) { let x = v.x(Double(b) * barBeats, size.width); barLines.move(to: CGPoint(x: x, y: 0)); barLines.addLine(to: CGPoint(x: x, y: size.height)) }
            ctx.stroke(octaves, with: .color(.fourfoldOverlay(0.05)), lineWidth: 0.5)
            ctx.stroke(barLines, with: .color(.fourfoldOverlay(bars > 32 ? 0.05 : 0.09)), lineWidth: 0.5)
            if bars > ReelLoopLimits.openBars {                            // each note on its own would be thousands of fills for a window where many share a point
                for g in reelRollInk(roll.around, lo: lo, hi: hi, view: v, size: size) { ctx.fill(Path { p in p.addRects(g.boxes) }, with: .color(ReelInk.lane(g.lane).opacity(0.32))) }
                for g in reelRollInk(roll.notes, lo: lo, hi: hi, view: v, size: size) { ctx.fill(Path { p in p.addRects(g.boxes) }, with: .color(ReelInk.lane(g.lane).opacity(0.45 + 0.4 * Double(g.vel) / 127))) }
            } else {
                for n in roll.around { ctx.fill(box(n), with: .color(ReelInk.lane(n.lane).opacity(0.32))) }
                for n in roll.notes { ctx.fill(box(n), with: .color(ReelInk.lane(n.lane).opacity(0.45 + 0.4 * Double(n.vel) / 127))) }
            }
            for x in [focus.minX, focus.maxX] { ctx.fill(Path(CGRect(x: x - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(ReelInk.ink.opacity(0.55))) }      // the loop's edges
        }
    }
}

/// What moves, over all four rolls: a veil while the live engine still plays, then the line and the notes it is on.
private struct ReelLinePicture: View {
    let rolls: [ReelRoll], lanes: [CGRect], quiet: [Bool], span: Double, now: ReelNow
    var body: some View {
        Canvas { ctx, size in
            let v = ReelView(span: span)
            switch now {
            case .counting: ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(ReelInk.ground.opacity(0.62)))      // what is heard is not what the rolls show yet. The count is on the status tile
            case .away: break
            case .at(let at):
                let top = lanes.first?.minY ?? 0
                for (o, roll) in rolls.enumerated() where o < lanes.count && !quiet[o] {
                    let lane = CGSize(width: size.width, height: lanes[o].height)
                    var lit = ctx
                    lit.translateBy(x: 0, y: lanes[o].minY - top)
                    for n in roll.sounding(at: at) { lit.fill(Path(roundedRect: reelNoteBox(n, lo: roll.lo, hi: roll.hi, view: v, size: lane).insetBy(dx: 0, dy: -0.75), cornerRadius: 2), with: .color(ReelInk.lane(n.lane))) }
                }
                ctx.fill(Path(CGRect(x: v.x(at, size.width) - 0.75, y: 0, width: 1.5, height: size.height)), with: .color(ReelInk.ink))
            }
        }
    }
}

/// REEL PAGE §4.3: a button with nothing to do is at 42 %, and does nothing.
private struct ReelButtonStyle: ButtonStyle {
    var held: ReelHeld? = nil                                  // told when a finger comes down on it and when it is gone
    private struct Face<L: View>: View {
        let label: L, pressed: Bool, held: ReelHeld?
        @Environment(\.isEnabled) private var on
        @Environment(\.fourfoldViewAppeared) private var onScreen
        var body: some View {
            label.opacity(on ? pressed ? 0.7 : 1 : 0.42)
                .onChange(of: pressed) { p in if p { held?.down() } else { held?.up() } }
                .onChange(of: onScreen) { there in if !there { held?.up() } }
                .onDisappear { held?.up() }
        }
    }
    func makeBody(configuration: Configuration) -> some View { Face(label: configuration.label, pressed: configuration.isPressed, held: held) }
}
/// ‹ › −1 +1 (Paul 2027-01-02): a tap is one move. Held, the button goes on moving until the finger lifts or there is nowhere left to go. The next move waits for the one before it, so a long window, slow to read, is never asked for faster than
/// it can be shown.
private final class ReelHeld: ObservableObject {
    private var timer: Timer?, moved = false, act: () -> Bool = { false }
    /// The button's action: nothing more for a finger that has been moving it already.
    func tap(_ act: () -> Bool) { if moved { moved = false } else { _ = act() } }
    func does(_ act: @escaping () -> Bool) -> ReelHeld { self.act = act; return self }
    func down() { timer?.invalidate(); moved = false; again(after: ReelPageMetrics.holdDelay) }
    func up() {
        guard timer != nil || moved else { return }
        timer?.invalidate(); timer = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in if let self, self.timer == nil { self.moved = false } }      // (lifted beside the button there is no action to take this back)
    }
    private func again(after s: Double) {
        let t = Timer(timeInterval: s, repeats: false) { [weak self] _ in
            guard let self, self.timer != nil else { return }
            self.moved = true
            if self.act() { self.again(after: ReelPageMetrics.holdEvery) } else { self.timer = nil }
        }
        RunLoop.main.add(t, forMode: .common); timer = t
    }
    deinit { timer?.invalidate() }
}
/// A button of the bottom row that repeats while it is held.
private struct ReelHoldButton<L: View>: View {
    let act: () -> Bool, label: L
    @StateObject private var held = ReelHeld()
    var body: some View { Button { held.tap(act) } label: { label }.buttonStyle(ReelButtonStyle(held: held.does(act))) }
}

// MARK: - the page

struct FourfoldReelBrowser: View {
    weak var au: FourfoldAudioUnit?
    let size: CGSize
    let playing: Bool
    let tempo: Double
    let onClose: () -> Void

    @StateObject private var s = ReelPageState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.fourfoldViewAppeared) private var onScreen       // false while the host hides the window or the app is away: draw nothing (the loop plays on: closing a plug-in's window does not change its sound)

    private typealias M = ReelPageMetrics

    var body: some View {
        let L = reelPageLayout(size: size, silent: reelSilent(s.activity, lanes: SessionTape.activityLanes), hasKeeps: !s.keeps.isEmpty, split: reelSplits(sessionBars: s.page.session.bars))
        return ZStack(alignment: .topLeading) {
            ReelInk.ground.ignoresSafeArea()
            if !s.page.seated { emptyState } else if L.height <= size.height { sheet(L) } else { ScrollView(.vertical) { sheet(L).frame(width: size.width, height: L.height, alignment: .topLeading) } }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onAppear { s.open(au) }
        .onDisappear { s.close() }                          // back to live, as the session would have been
        .onChange(of: s.page.seated ? s.page.phase : .stopped) { p in
            if let said = reelPhaseSpoken(p, s.page) { UIAccessibility.post(notification: .announcement, argument: said) }
        }
        .sheet(isPresented: $s.sharing) { FourfoldShareSheet(urls: s.files) }
    }

    private func sheet(_ L: ReelPageLayout) -> AnyView {
        AnyView(ZStack(alignment: .topLeading) {
            strip(L); status(L); ruler(L)
            ForEach(0..<FourfoldPorts.outputCount, id: \.self) { o in roll(o, L); header(o, L) }
            line(L); keepsRow(L)
            controls(L)
        })
    }

    // GESTURE BEFORE OFFSET (the project's rule): interactivity goes on the framed view, then it is moved into place.
    private func placed<V: View>(_ v: V, _ r: CGRect) -> AnyView { AnyView(v.offset(x: r.minX, y: r.minY)) }

    // MARK: the strip

    private func strip(_ L: ReelPageLayout) -> AnyView {
        let p = s.page
        if L.split { return split(L) }
        return placed(
            ReelStripPicture(activity: s.activity, loop: p.loop, stripBars: reelStripBars(p.loop, lastBar: p.session.lastBar), barBeats: p.barBeats, looping: p.phase != .counting, kept: s.kept)
                .frame(width: L.strip.width, height: L.strip.height)
                .contentShape(Rectangle())
                .modifier(EuclideousHoldDrag(onChanged: { g in s.strip(from: g.startLocation, to: g.location.x, width: L.strip.width) }, onEnd: { _ in s.letGo() }))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loop position")
                .accessibilityValue(reelStripSpoken(p.loop, p.phase, follow: p.follow))
                .accessibilityHint("Swipe up or down to move by one loop")
                .accessibilityAdjustableAction { d in s.act { $0.step(d == .increment ? 1 : -1) } }, L.strip)
    }

    /// A long session's, in two: the whole of it, and the stretch around the window. Each leaf in a function of its own (the plug-in's stack).
    private func split(_ L: ReelPageLayout) -> AnyView {
        AnyView(ZStack(alignment: .topLeading) { played(L, whole: true); played(L, whole: false); splitMarks(L); wholeTouch(L); stretchTouch(L) })
    }
    private func played(_ L: ReelPageLayout, whole: Bool) -> AnyView {
        let r = whole ? L.whole : CGRect(x: L.stretch.minX, y: L.stretch.minY + M.numbersH, width: L.stretch.width, height: L.stretch.height - M.numbersH)
        return placed(ReelSpanPicture(activity: s.activity, span: whole ? ReelSpan(from: 0, bars: max(1, s.page.session.bars)) : s.stretch, barBeats: s.page.barBeats, aBarEach: !whole, margin: whole ? 1.5 : 2).equatable()
            .frame(width: r.width, height: r.height).accessibilityHidden(true), r)
    }
    private func splitMarks(_ L: ReelPageLayout) -> AnyView {
        let p = s.page, bars = max(1, p.session.bars), times = reelTimeMarks(minutes: s.minutes, beats: Double(bars) * p.barBeats, width: L.strip.width)
        return placed(ReelSplitMarks(layout: L, loop: p.loop, stretch: s.stretch, sessionBars: bars, times: times, looping: p.phase != .counting, kept: s.kept)
            .frame(width: L.strip.width, height: L.strip.height).allowsHitTesting(false).accessibilityHidden(true), L.strip)
    }
    private func wholeTouch(_ L: ReelPageLayout) -> AnyView {
        let w = L.wholeTouch.width, far = max(1, s.stretch.bars / 4 / max(1, s.page.loop.bars))
        return placed(Color.clear.frame(width: w, height: L.wholeTouch.height).contentShape(Rectangle())
            .modifier(EuclideousHoldDrag(onChanged: { g in s.whole(from: g.startLocation, to: g.location.x, width: w) }, onEnd: { _ in s.letGo(stretch: false) }))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Whole session")
            .accessibilityValue(reelOverviewSpoken(s.page.loop, sessionBars: s.page.session.bars))
            .accessibilityHint("Swipe up or down to move a long way")
            .accessibilityAdjustableAction { d in s.act { $0.step(d == .increment ? far : -far) } }, L.wholeTouch)
    }
    private func stretchTouch(_ L: ReelPageLayout) -> AnyView {
        let w = L.stretchTouch.width
        return placed(Color.clear.frame(width: w, height: L.stretchTouch.height).contentShape(Rectangle())
            .modifier(EuclideousHoldDrag(onChanged: { g in s.stretch(from: g.startLocation, to: g.location.x, width: w) }, onEnd: { _ in s.letGo(stretch: true) }))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loop position")
            .accessibilityValue(reelStripSpoken(s.page.loop, s.page.phase, follow: s.page.follow))
            .accessibilityHint("Swipe up or down to move by one loop")
            .accessibilityAdjustableAction { d in s.act { $0.step(d == .increment ? 1 : -1) } }, L.stretchTouch)
    }

    // MARK: what is being heard

    /// REEL PAGE §5.2: in the column of the letters, level with the bar numbers. While it counts it runs on the page's own clock, so the number changes on the beat.
    private func status(_ L: ReelPageLayout) -> AnyView {
        placed(
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: !playing || !onScreen || s.page.phase != .counting)) { t in tile(s.status(t.date, playing: playing, tempo: tempo)) }
                .frame(width: L.status.width, height: L.status.height), L.status)
    }
    private func tile(_ now: ReelStatus) -> AnyView {
        let reel = now == .reel, ink = Color(hex: FourfoldSelect.switchInk(reel)), counting: Bool = { if case .counting = now { return true }; return false }()
        return AnyView(HStack(spacing: 2) {
            if reel { Image(systemName: "recordingtape").font(.system(size: 9, weight: .bold)) }
            Text(now.label).font(ReelInk.mono(counting ? 16 : 10)).lineLimit(1).fixedSize()
        }
        .foregroundColor(counting ? ReelInk.value : ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(reel))))
        .accessibilityElement(children: .ignore).accessibilityLabel(now.spoken))
    }

    // MARK: the rolls

    private func ruler(_ L: ReelPageLayout) -> AnyView {
        let marks = reelRuler(s.page.loop, barBeats: s.page.barBeats, width: L.plotW)
        return placed(
            Canvas { ctx, size in
                for m in marks { ctx.draw(Text(verbatim: "\(m.number)").font(ReelInk.mono(10, .bold)).foregroundColor(ReelInk.key), at: CGPoint(x: m.x + 2, y: size.height / 2), anchor: .leading) }
            }.frame(width: L.ruler.width, height: L.ruler.height).allowsHitTesting(false).accessibilityHidden(true), L.ruler)
    }
    private func roll(_ o: Int, _ L: ReelPageLayout) -> AnyView {
        let r = CGRect(x: L.plotX, y: L.lanes[o].minY, width: L.plotW, height: L.lanes[o].height), p = s.page
        return placed(
            ReelRollPicture(roll: s.rolls[o], output: o, startBar: p.loop.startBar, bars: p.loop.bars, sessionBars: p.session.bars, barBeats: p.barBeats).equatable()
                .opacity(!s.choice.heard[o] ? 0.3 : L.quiet[o] ? 0.5 : 1)
                .frame(width: r.width, height: r.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 24).onEnded { g in                      // a sideways swipe steps, like the buttons
                    guard abs(g.translation.width) > max(40, abs(g.translation.height)) else { return }
                    s.act { $0.step(g.translation.width < 0 ? 1 : -1) }
                })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(reelRollSpoken(output: o, notes: s.rolls[o].notes.count)), r)
    }
    /// The output's token, which switches it on and off in the reel (dashed: off; bright: it has notes in the window), and beside it its export toggle, dim when there is nothing in the window for a file.
    private func header(_ o: Int, _ L: ReelPageLayout) -> AnyView {
        let on = L.onOff(o), up = L.toggle(o), name = FourfoldPorts.shortName(cable: o + 1), heard = s.choice.heard[o], sends = s.choice.outputs[o]
        return AnyView(ZStack(alignment: .topLeading) {
            placed(Button { s.switchOutput(o) } label: {
                EuclideousEmitterTokenView(size: .d28, letter: name, state: !heard ? .muted : s.sounding[o] ? .live : .unused).frame(width: on.width, height: on.height).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(reelOutputSpoken(o)).accessibilityValue(heard ? "on" : "off").accessibilityHint("Switches it on and off in the reel"), on)
            placed(Button { s.toggle(.output(o)) } label: {
                exportGlyph(sends).frame(width: 30, height: 30).background(RoundedRectangle(cornerRadius: 6).fill(Color(hex: FourfoldSelect.switchFill(sends))))
                    .opacity(s.sounding[o] ? 1 : 0.42).frame(width: up.width, height: up.height).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(reelToggleSpoken(.output(o))).accessibilityValue(sends ? "on" : "off").accessibilityHint("Its own MIDI file. Does not change what you hear"), up)
        })
    }
    /// The one mark of every export toggle, A–D and MASTER (Paul 2027-01-02: "Previously it showed as upload icons. I want these back"; from 2026-12-24 until then a ring with a tick).
    private func exportGlyph(_ on: Bool) -> AnyView { AnyView(Image(systemName: "square.and.arrow.up").font(.system(size: 13, weight: .bold)).foregroundColor(Color(hex: FourfoldSelect.switchInk(on)))) }
    private func line(_ L: ReelPageLayout) -> AnyView {
        let r = CGRect(x: L.plotX, y: L.lanes[0].minY, width: L.plotW, height: L.lanes[L.lanes.count - 1].maxY - L.lanes[0].minY)
        return placed(
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: !playing || !onScreen)) { t in
                ReelLinePicture(rolls: s.rolls, lanes: L.lanes, quiet: zip(L.quiet, s.choice.heard).map { $0 || !$1 }, span: s.page.span, now: s.now(t.date, playing: playing, tempo: tempo))
                    .onChange(of: s.pageBar(t.date, playing: playing, tempo: tempo)) { _ in s.turn(Date(), tempo: tempo) }
            }
            .frame(width: r.width, height: r.height).allowsHitTesting(false).accessibilityHidden(true), r)
    }

    // MARK: the keeps

    private func keepsRow(_ L: ReelPageLayout) -> AnyView {
        guard let r = L.keepsTouch else { return AnyView(EmptyView()) }
        let chips = HStack(spacing: M.keepsGap) { ForEach(Array(s.keeps.enumerated()), id: \.offset) { i, k in keepChip(i, k) } }
        let fits = reelKeepsFit(s.keeps.map { chipLabel($0) }, width: r.width)
        return placed((fits ? AnyView(chips) : AnyView(ScrollView(.horizontal, showsIndicators: false) { chips })).frame(width: r.width, height: r.height, alignment: .leading), r)
    }
    private func chipLabel(_ k: ReelKeepChip) -> String { reelKeepChipLabel(k.loop, earlier: k.session.firstBar != s.page.session.firstBar) }
    private func keepChip(_ i: Int, _ k: ReelKeepChip) -> AnyView {
        let here = k.session.firstBar == s.page.session.firstBar, bars = chipLabel(k), shown = here && k.loop == s.page.loop
        return AnyView(HStack(spacing: 0) {
            Button { s.act { $0.load(startBeat: k.keep.startBeat, endBeat: k.keep.endBeat, session: k.session) } } label: {
                HStack(spacing: 5) { Image(systemName: "star.fill").font(.system(size: 9)); Text(bars).font(ReelInk.mono(11)) }
                    .foregroundColor(shown ? Color(hex: FourfoldStyle.selectedInk) : ReelInk.label).padding(.leading, 10).frame(height: M.touch).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Keep, bars \(bars.lowercased())")
            Button { s.drop(keep: i) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundColor(shown ? Color(hex: FourfoldStyle.selectedInk) : ReelInk.key).frame(width: 32, height: M.touch).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Remove keep, bars \(bars.lowercased())")
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(shown ? ReelInk.ink : ReelInk.control).frame(height: M.keepsH)))      // (a finger finds it a little above and below what is drawn: REEL PAGE §6.7)
    }

    // MARK: the controls

    private func controls(_ L: ReelPageLayout) -> AnyView {
        AnyView(ZStack(alignment: .topLeading) {
            ForEach(L.rows.indices, id: \.self) { i in placed(row(L.rows[i]).frame(width: L.controls[i].width, height: M.controlH, alignment: .leading), L.controls[i]) }
        })
    }
    /// Its groups at their own widths. What picks the window keeps to the left and × to the right; the room there is goes on either side of what is done with it.
    private func row(_ groups: [ReelControl]) -> AnyView {
        AnyView(HStack(spacing: 0) {
            ForEach(groups.indices, id: \.self) { i in
                if i > 0 {
                    if groups[i] == .keep || groups[i] == .close { Spacer(minLength: 0) }
                    Color.clear.frame(width: ReelControl.gap(groups[i - 1], groups[i]), height: 1)
                }
                group(groups[i]).frame(width: groups[i].width, height: M.controlH)
            }
        })
    }
    private func group(_ g: ReelControl) -> AnyView {
        let p = s.page
        switch g {
        case .step:
            return AnyView(HStack(spacing: M.inner) {
                button(icon: "chevron.backward", w: M.buttonW, on: p.canStepBack, a11y: "Previous loop", repeats: { s.act { $0.step(-1) } })
                button(icon: "chevron.forward", w: M.buttonW, on: p.canStepForward, a11y: "Next loop", repeats: { s.act { $0.step(1) } })
            })
        case .length:
            return AnyView(HStack(spacing: M.inner) {
                button("÷2", w: M.buttonW, on: p.canHalve, a11y: "Halve the loop") { s.act { $0.halve() } }
                value(reelLengthLabel(p.loop.bars), M.lengthW).accessibilityLabel("Loop length, \(reelLengthLabel(p.loop.bars).lowercased())")
                button("×2", w: M.buttonW, on: p.canDouble, a11y: "Double the loop") { s.act { $0.double() } }
            })
        case .start:
            return AnyView(HStack(spacing: M.inner) {
                button("−1", w: M.buttonW, on: p.canNudgeBack, a11y: "Nudge the loop back one bar", repeats: { s.act { $0.nudge(-1) } })
                value(reelStartLabel(p.loop), M.startW)
                    .accessibilityElement(children: .ignore).accessibilityLabel("Start bar").accessibilityValue("\(p.loop.startBar + 1)")
                    .accessibilityAdjustableAction { d in s.act { $0.nudge(d == .increment ? 1 : -1) } }
                button("+1", w: M.buttonW, on: p.canNudgeForward, a11y: "Nudge the loop on one bar", repeats: { s.act { $0.nudge(1) } })
            })
        case .mode:
            return AnyView(FourfoldScenesSegments(options: ["LOOP", "FOLLOW"], spoken: ["Loop", "Follow"], selected: p.follow ? 1 : 0, radius: 8, innerRadius: 6, inset: 3) { i in s.act { $0.set(follow: i == 1) } })
        case .keep: return button("KEEP", icon: s.isKept ? "star.fill" : "star", w: M.keepW, a11y: "Keep \(reelLoopSpoken(p.loop))", selected: s.isKept) { s.keep() }
        case .export: return AnyView(HStack(spacing: M.sendGap) { master; export })
        case .close: return button(icon: "xmark", w: M.buttonW, a11y: "Close the reel", onClose)
        }
    }
    private func value(_ text: String, _ w: CGFloat) -> AnyView { AnyView(Text(text).font(ReelInk.mono(12)).foregroundColor(ReelInk.value).lineLimit(1).minimumScaleFactor(0.9).frame(width: w, height: M.controlH).contentShape(Rectangle())) }
    private var master: AnyView {
        let on = s.choice.master
        return AnyView(Button { s.toggle(.master) } label: {
            HStack(spacing: 6) {
                exportGlyph(on)
                Text("MASTER").font(ReelInk.mono(11))
            }
            .foregroundColor(Color(hex: FourfoldSelect.switchInk(on))).frame(width: M.masterW, height: M.controlH)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: FourfoldSelect.switchFill(on)))).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(reelToggleSpoken(.master)).accessibilityValue(on ? "on" : "off").accessibilityHint("The outputs that are on, in one MIDI file. Does not change what you hear"))
    }
    private var export: AnyView {
        let n = s.choice.files(sounding: s.sounding).count
        return button(reelExportButtonLabel(n), icon: "arrow.up.doc", w: M.exportW, on: n > 0, a11y: reelExportSpoken(n)) { s.export() }
    }
    private func button(_ label: String = "", icon: String? = nil, w: CGFloat, on: Bool = true, a11y: String, selected: Bool = false, repeats: (() -> Bool)? = nil, _ act: @escaping () -> Void = {}) -> AnyView {
        FourfoldStackProbe.note()                            // (the page's deepest leaf: FourfoldStackBudgetTests)
        let face = HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .bold)) }
                if !label.isEmpty { Text(label).font(ReelInk.mono(icon == nil ? 14 : 11)) }
            }
            .foregroundColor(ReelInk.value).frame(width: w, height: M.controlH)
            .background(RoundedRectangle(cornerRadius: 8).fill(ReelInk.control)).contentShape(Rectangle())
        let made = repeats.map { AnyView(ReelHoldButton(act: $0, label: face)) } ?? AnyView(Button(action: act) { face }.buttonStyle(ReelButtonStyle()))
        return AnyView(made.disabled(!on).accessibilityLabel(a11y).accessibilityAddTraits(selected ? .isSelected : []))
    }

    private var emptyState: AnyView {
        let L = reelPageLayout(size: size, silent: [], hasKeeps: false), p = s.page
        return AnyView(ZStack(alignment: .topLeading) {
            status(L)
            VStack(spacing: 12) {
                Image(systemName: "recordingtape").font(.system(size: 36, weight: .light)).foregroundColor(ReelInk.key).accessibilityHidden(true)
                Text(reelEmptyLabel(p.waited)).font(ReelInk.mono(15)).foregroundColor(ReelInk.label).accessibilityLabel(reelEmptySpoken(p.waited))
                button("CLOSE", w: 100, a11y: "Close the reel", onClose).padding(.top, 6)
            }.frame(width: size.width, height: size.height)
        })
    }
}
