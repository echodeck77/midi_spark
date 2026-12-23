//  FourfoldReel.swift — REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §6): the reel page. Pick a loop of the session, hear it, export it.
//  Top to bottom: the STRIP (the whole session; drag along it to scrub the loop) · one piano ROLL per output, with its export toggle · the KEEPS, when there are any · the CONTROLS (move, resize, nudge, keep, master, export, live).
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

/// Asks the engine a few times a second, runs what `ReelPageModel` decides, and holds what the page shows. Main thread.
final class ReelPageState: ObservableObject {
    @Published private(set) var page = ReelPageModel()
    @Published private(set) var rolls = [[ReelNote]](repeating: [], count: FourfoldPorts.outputCount)       // the loop's notes, per output
    @Published private(set) var sounding = [Bool](repeating: false, count: FourfoldPorts.outputCount)
    @Published private(set) var activity = [[UInt16]](repeating: [], count: FourfoldPorts.outputCount)
    @Published private(set) var keeps: [ReelKeep] = []
    @Published var choice = ReelExportChoice()
    @Published private(set) var files: [URL] = []
    @Published var sharing = false
    private var at = 0.0, polledAt = Date.distantPast       // where the line was, in tape beats, and when that was so
    private weak var au: FourfoldAudioUnit?
    private var timer: Timer?

    func open(_ unit: FourfoldAudioUnit?) {
        au = unit
        poll()
        let t = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.poll() }
        RunLoop.main.add(t, forMode: .common)                // .common: it must go on while a finger is on the strip
        timer?.invalidate(); timer = t
    }
    func close() { timer?.invalidate(); timer = nil; au?.reelLeave() }
    deinit { timer?.invalidate() }

    private func poll() {
        guard let au else { return }
        let was = page.engine.tapeEndBeat, s = au.reelEngineState()
        var p = page
        let ask = p.poll(s) { au.reelDefaultBars() }
        if p != page { page = p }
        run(ask)
        if s.tapeEndBeat != was { let a = au.reelActivity(); if a != activity { activity = a } }
        let k = au.reelKeeps(); if k != keeps { keeps = k }
        place(s)
    }
    /// A tap or a drag.
    func act(_ move: (inout ReelPageModel) -> ReelCommand?) {
        guard let au else { return }
        let s = au.reelEngineState(), old = page.loop, live = page.mode == .live, now = Date()
        var p = page
        p.sync(s)
        let ask = move(&p)
        guard let ask else { return }
        let was = line(now, playing: s.playing, tempo: au.kernelDiagnostics().tempo) + old.startBeat(page.barBeats)
        page = p
        run(ask)
        at = reelLineAfter(ask, from: old, to: p.loop, at: live ? s.headBeat : was, live: live, head: s.headBeat, playing: s.playing, barBeats: p.barBeats); polledAt = now
    }
    private func run(_ c: ReelCommand?) {
        guard let c, let au else { return }
        let content = au.reelAsk(c, page.loop, barBeats: page.barBeats, headBeat: page.engine.headBeat)
        let r = (0..<FourfoldPorts.outputCount).map { o in content.notes.filter { $0.output == o } }
        if r != rolls { rolls = r }
        if content.sounding != sounding { sounding = content.sounding }
    }
    private func place(_ s: ReelEngineState) { at = page.mode == .tape ? au?.reelPlayhead() ?? 0 : s.headBeat; polledAt = Date() }

    /// Where the line is now, in beats from the loop's start: the recording head while live, the loop's playhead while looping. Carried on between polls so it moves smoothly.
    func line(_ now: Date, playing: Bool, tempo: Double) -> Double {
        let span = page.loop.spanBeats(page.barBeats), x = at - page.loop.startBeat(page.barBeats)
        let run = playing ? min(now.timeIntervalSince(polledAt), 0.6) * tempo / 60 : 0
        if page.mode == .live { return min(span, max(0, x + run)) }
        return x < 0 || x >= span ? 0 : (x + run).truncatingRemainder(dividingBy: span)        // (outside: it was moved while stopped, and will start from its top)
    }

    // MARK: keep and export

    func keep() {
        guard let au, page.seated else { return }
        au.reelSetKeeps(reelAddKeep(au.reelKeeps(), startBeat: page.loop.startBeat(page.barBeats), endBeat: page.loop.endBeat(page.barBeats), beatsPerBar: page.barBeats, at: Date()))
        keeps = au.reelKeeps()
    }
    func drop(keep i: Int) { guard let au else { return }; au.reelSetKeeps(reelRemoveKeep(au.reelKeeps(), at: i)); keeps = au.reelKeeps() }

    /// Write the chosen files to the app's "Reel exports" folder (the extension: a temporary one), uniquely named, and offer them.
    func export() {
        guard let au, page.seated else { return }
        page.sync(au.reelEngineState())
        let made = au.reelLoopFiles(page.loop, barBeats: page.barBeats, headBeat: page.engine.headBeat, choice: choice)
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
    static let lanes = FourfoldLaneTone.dark.map { Color(hex: $0) }           // A B C D
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

/// The whole session: what each output played, where the loops meet, the loop itself, and the recording head.
private struct ReelStripPicture: View {
    let activity: [[UInt16]], loop: ReelLoop, stripBars: Int, headBar: CGFloat, barBeats: Double, looping: Bool
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6), with: .color(ReelInk.panel))
            let beats = Double(stripBars) * barBeats, bins = reelStripBins(beats: beats, width: size.width), played = activity.indices.filter { !activity[$0].isEmpty }, rowH = (size.height - 8) / CGFloat(max(1, played.count))
            let levels = reelStripActivity(counts: activity, beats: beats, bins: bins)
            for (row, o) in played.enumerated() {                          // a row for each output that has played
                var p = Path()
                for (b, v) in levels[o].enumerated() where v > 0 {
                    let h = max(1.5, CGFloat(v) * (rowH - 2))
                    p.addRect(CGRect(x: CGFloat(b) / CGFloat(bins) * size.width, y: 4 + CGFloat(row + 1) * rowH - h, width: max(1, size.width / CGFloat(bins) - 0.5), height: h))
                }
                ctx.fill(p, with: .color(ReelInk.lanes[min(o, 3)].opacity(0.6)))
            }
            var lines = Path()
            for x in reelStripLines(loop, stripBars: stripBars, width: size.width) { lines.move(to: CGPoint(x: x, y: 0)); lines.addLine(to: CGPoint(x: x, y: size.height)) }
            ctx.stroke(lines, with: .color(.fourfoldOverlay(0.10)), lineWidth: 0.5)
            let head = min(1, headBar / CGFloat(max(1, stripBars))) * size.width
            ctx.fill(Path(CGRect(x: head - 0.5, y: 0, width: 1, height: size.height)), with: .color(ReelInk.ink.opacity(0.45)))
            let w = reelStripWindow(loop, stripBars: stripBars, width: size.width), box = Path(roundedRect: CGRect(x: w.x + 1, y: 1, width: max(1, w.w - 2), height: size.height - 2), cornerRadius: 4)
            ctx.fill(box, with: .color(ReelInk.ink.opacity(0.14)))
            ctx.stroke(box, with: .color(ReelInk.ink.opacity(looping ? 1 : 0.6)), lineWidth: 2)
        }
    }
}

/// One output's notes over the loop. Drawn only when they change; what moves is `ReelLinePicture`.
private struct ReelRollPicture: View, Equatable {
    let notes: [ReelNote], output: Int, bars: Int, barBeats: Double, looping: Bool
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6), with: .color(ReelInk.panel))
            let (lo, hi) = reelRollPitches(notes.map { Int($0.pitch) }), span = Double(bars) * barBeats
            var octaves = Path(), barLines = Path()
            for c in stride(from: lo, through: hi, by: 12) {
                let y = reelNoteBox(ReelNote(output: output, pitch: UInt8(clamping: c), vel: 0, start: 0, end: span), lo: lo, hi: hi, span: span, size: size).midY
                octaves.move(to: CGPoint(x: 0, y: y)); octaves.addLine(to: CGPoint(x: size.width, y: y))
            }
            for b in 1..<max(2, bars) where b < bars { let x = CGFloat(b) / CGFloat(bars) * size.width; barLines.move(to: CGPoint(x: x, y: 0)); barLines.addLine(to: CGPoint(x: x, y: size.height)) }
            ctx.stroke(octaves, with: .color(.fourfoldOverlay(0.05)), lineWidth: 0.5)
            ctx.stroke(barLines, with: .color(.fourfoldOverlay(bars > 32 ? 0.05 : 0.09)), lineWidth: 0.5)
            let hue = ReelInk.lanes[output]
            for n in notes where looping || !n.ringing {                    // (live, a note still sounding is drawn by the line, as far as the line)
                ctx.fill(Path(roundedRect: reelNoteBox(n, lo: lo, hi: hi, span: span, size: size), cornerRadius: 1.5), with: .color(hue.opacity(0.45 + 0.4 * Double(n.vel) / 127)))
            }
            ctx.stroke(Path(roundedRect: CGRect(origin: .zero, size: size).insetBy(dx: 0.5, dy: 0.5), cornerRadius: 6), with: .color(looping ? ReelInk.ink.opacity(0.55) : .fourfoldOverlay(0.08)), lineWidth: 1)
        }
    }
}

/// The line across all four rolls, the notes it is on, and (while live) those still sounding, drawn as far as the line.
private struct ReelLinePicture: View {
    let rolls: [[ReelNote]], lanes: [CGRect], quiet: [Bool], span: Double, looping: Bool, at: Double
    var body: some View {
        Canvas { ctx, size in
            let top = lanes.first?.minY ?? 0
            for (o, notes) in rolls.enumerated() where o < lanes.count && !quiet[o] {
                let (lo, hi) = reelRollPitches(notes.map { Int($0.pitch) }), lane = CGSize(width: size.width, height: lanes[o].height)
                var lit = ctx
                lit.translateBy(x: 0, y: lanes[o].minY - top)
                for n in notes where n.start <= at && (n.end > at || n.ringing && !looping) {
                    lit.fill(Path(roundedRect: reelNoteBox(n, to: n.ringing && !looping ? at : nil, lo: lo, hi: hi, span: span, size: lane).insetBy(dx: 0, dy: -0.75), cornerRadius: 2), with: .color(ReelInk.lanes[o]))
                }
            }
            let x = CGFloat(at / max(1e-6, span)) * size.width
            ctx.fill(Path(CGRect(x: min(size.width - 1.5, max(0, x - 0.75)), y: 0, width: 1.5, height: size.height)), with: .color(ReelInk.ink.opacity(looping ? 1 : 0.75)))
        }
    }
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

    private typealias M = ReelPageMetrics

    var body: some View {
        let L = reelPageLayout(size: size, silent: s.activity.map { $0.isEmpty }, hasKeeps: !s.keeps.isEmpty)
        return ZStack(alignment: .topLeading) {
            ReelInk.ground.ignoresSafeArea()
            if s.page.seated {
                strip(L); ruler(L)
                ForEach(0..<FourfoldPorts.outputCount, id: \.self) { o in roll(o, L); header(o, L) }
                line(L); keepsRow(L)
                controls(L)
            } else { emptyState }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .onAppear { s.open(au) }
        .onDisappear { s.close() }                          // back to live, as the session would have been
        .onChange(of: s.page.mode) { m in
            UIAccessibility.post(notification: .announcement, argument: m == .tape ? "Looping \(reelLoopSpoken(s.page.loop))" : "Live")
        }
        .sheet(isPresented: $s.sharing) { FourfoldShareSheet(urls: s.files) }
    }

    // GESTURE BEFORE OFFSET (the project's rule): interactivity goes on the framed view, then it is moved into place.
    private func placed<V: View>(_ v: V, _ r: CGRect) -> AnyView { AnyView(v.offset(x: r.minX, y: r.minY)) }

    // MARK: the strip

    private func strip(_ L: ReelPageLayout) -> AnyView {
        let p = s.page
        return placed(
            ReelStripPicture(activity: s.activity, loop: p.loop, stripBars: reelStripBars(p.loop, headBar: p.headBar), headBar: CGFloat(p.engine.headBeat / p.barBeats), barBeats: p.barBeats, looping: p.mode == .tape)
                .frame(width: L.strip.width, height: L.strip.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in s.act { $0.scrub(toX: g.location.x, width: L.strip.width) } })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Loop position")
                .accessibilityValue(reelStripSpoken(p.loop, live: p.mode == .live, playing: playing))
                .accessibilityHint("Swipe up or down to move by one loop")
                .accessibilityAdjustableAction { d in s.act { $0.step(d == .increment ? 1 : -1) } }, L.strip)
    }

    // MARK: the rolls

    private func ruler(_ L: ReelPageLayout) -> AnyView {
        let l = s.page.loop, every = reelRulerEvery(bars: l.bars, width: L.plotW)
        return placed(
            Canvas { ctx, size in
                for b in stride(from: 0, to: l.bars, by: every) {
                    ctx.draw(Text("\(l.startBar + b + 1)").font(ReelInk.mono(9, .bold)).foregroundColor(ReelInk.key), at: CGPoint(x: CGFloat(b) / CGFloat(l.bars) * size.width + 2, y: size.height / 2), anchor: .leading)
                }
            }.frame(width: L.ruler.width, height: L.ruler.height).allowsHitTesting(false).accessibilityHidden(true), L.ruler)
    }
    private func roll(_ o: Int, _ L: ReelPageLayout) -> AnyView {
        let r = CGRect(x: L.plotX, y: L.lanes[o].minY, width: L.plotW, height: L.lanes[o].height), l = s.page.loop
        return placed(
            ReelRollPicture(notes: s.rolls[o], output: o, bars: l.bars, barBeats: s.page.barBeats, looping: s.page.mode == .tape).equatable()
                .opacity(L.quiet[o] ? 0.5 : 1)
                .frame(width: r.width, height: r.height)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 24).onEnded { g in                      // a sideways swipe steps, like the buttons
                    guard abs(g.translation.width) > max(40, abs(g.translation.height)) else { return }
                    s.act { $0.step(g.translation.width < 0 ? 1 : -1) }
                })
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(reelRollSpoken(output: o, notes: s.rolls[o].count)), r)
    }
    /// The output's letter and its export toggle. Dim: it has nothing in this loop, so it would make no file.
    private func header(_ o: Int, _ L: ReelPageLayout) -> AnyView {
        let r = L.lanes[o], name = FourfoldPorts.shortName(cable: o + 1), on = s.choice.outputs[o], tall = r.height >= 60
        let letter = Text(name).font(ReelInk.mono(L.quiet[o] ? 11 : 16)).foregroundColor(ReelInk.lanes[o])
        let mark = exportMark(on: on, fill: ReelInk.lanes[o])
        return placed(
            Button { s.choice.outputs[o].toggle() } label: {
                Group {
                    if L.quiet[o] { letter } else if tall { VStack(spacing: 6) { letter; mark } } else { HStack(spacing: 3) { letter; mark } }
                }
                .frame(width: M.headerW - 6, height: r.height)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(s.sounding[o] ? 1 : 0.35)
            .accessibilityLabel("Export output \(name)" + (s.sounding[o] ? "" : ", nothing in this loop"))
            .accessibilityValue(on ? "on" : "off")
            .accessibilityHint("Its own MIDI file. Does not change what you hear"), r)
    }
    private func exportMark(on: Bool, fill: Color) -> AnyView {
        AnyView(Image(systemName: "square.and.arrow.up").font(.system(size: 12, weight: .bold))
            .foregroundColor(on ? Color(hex: FourfoldStyle.selectedInk) : ReelInk.label)
            .frame(width: 28, height: 28)
            .background(RoundedRectangle(cornerRadius: 6).fill(on ? fill : ReelInk.control)))
    }
    private func line(_ L: ReelPageLayout) -> AnyView {
        let r = CGRect(x: L.plotX, y: L.lanes[0].minY, width: L.plotW, height: L.lanes[L.lanes.count - 1].maxY - L.lanes[0].minY), span = s.page.loop.spanBeats(s.page.barBeats)
        return placed(
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: !playing)) { t in
                ReelLinePicture(rolls: s.rolls, lanes: L.lanes, quiet: L.quiet, span: span, looping: s.page.mode == .tape, at: s.line(t.date, playing: playing, tempo: tempo))
            }
            .frame(width: r.width, height: r.height).allowsHitTesting(false).accessibilityHidden(true), r)
    }

    // MARK: the keeps

    private func keepsRow(_ L: ReelPageLayout) -> AnyView {
        guard let r = L.keeps else { return AnyView(EmptyView()) }
        return placed(
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(s.keeps.enumerated()), id: \.offset) { i, k in keepChip(i, k) }
                }
            }.frame(width: r.width, height: r.height), r)
    }
    private func keepChip(_ i: Int, _ k: ReelKeep) -> AnyView {
        let bars = reelKeepBarLabel(startBeat: k.startBeat, endBeat: k.endBeat, beatsPerBar: s.page.barBeats)
        let shown = abs(k.startBeat - s.page.loop.startBeat(s.page.barBeats)) < 1e-6 && abs(k.endBeat - s.page.loop.endBeat(s.page.barBeats)) < 1e-6
        return AnyView(HStack(spacing: 0) {
            Button { s.act { $0.load(startBeat: k.startBeat, endBeat: k.endBeat) } } label: {
                HStack(spacing: 5) { Image(systemName: "star.fill").font(.system(size: 9)); Text(bars).font(ReelInk.mono(11)) }
                    .foregroundColor(shown ? Color(hex: FourfoldStyle.selectedInk) : ReelInk.label).padding(.leading, 10).frame(height: M.keepsH).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Keep, bars \(bars)")
            Button { s.drop(keep: i) } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundColor(shown ? Color(hex: FourfoldStyle.selectedInk) : ReelInk.key).frame(width: 32, height: M.keepsH).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Remove keep, bars \(bars)")
        }
        .background(RoundedRectangle(cornerRadius: 8).fill(shown ? ReelInk.ink : ReelInk.control)))
    }

    // MARK: the controls

    private func controls(_ L: ReelPageLayout) -> AnyView {
        if L.controls.count == 1 {
            return placed(HStack(spacing: M.groupGap) { moving(L); Spacer(minLength: 0); sending(L) }.frame(width: L.controls[0].width, height: M.controlH), L.controls[0])
        }
        return AnyView(ZStack(alignment: .topLeading) {
            placed(moving(L).frame(width: L.controls[0].width, height: M.controlH, alignment: .leading), L.controls[0])
            placed(sending(L, spread: true).frame(width: L.controls[1].width, height: M.controlH), L.controls[1])
        })
    }
    /// ‹ › · /2 8 BARS ×2 · −1 NUDGE +1
    private func moving(_ L: ReelPageLayout) -> AnyView {
        let p = s.page
        return AnyView(HStack(spacing: L.tight ? M.gap : M.groupGap) {
            HStack(spacing: M.inner) {
                button(icon: "chevron.backward", w: M.buttonW, on: p.canStepBack, a11y: "Previous loop") { s.act { $0.step(-1) } }
                button(icon: "chevron.forward", w: M.buttonW, on: p.canStepForward, a11y: "Next loop") { s.act { $0.step(1) } }
            }
            HStack(spacing: M.inner) {
                button("/2", w: M.buttonW, on: p.canHalve, a11y: "Halve the loop") { s.act { $0.halve() } }
                Text(reelLengthLabel(p.loop.bars)).font(ReelInk.mono(12)).foregroundColor(ReelInk.value).frame(width: L.tight ? 52 : M.lengthW).accessibilityLabel("Loop length, \(reelLengthLabel(p.loop.bars).lowercased())")
                button("×2", w: M.buttonW, on: p.canDouble, a11y: "Double the loop") { s.act { $0.double() } }
            }
            HStack(spacing: M.inner) {
                button("−1", w: M.buttonW, on: p.canNudgeBack, a11y: "Nudge the loop back one bar") { s.act { $0.nudge(-1) } }
                if !L.tight { Text("NUDGE").font(ReelInk.mono(10)).foregroundColor(ReelInk.key).frame(width: M.nudgeLabelW).accessibilityHidden(true) }
                button("+1", w: M.buttonW, on: p.canNudgeForward, a11y: "Nudge the loop on one bar") { s.act { $0.nudge(1) } }
            }
        })
    }
    /// KEEP · MASTER · EXPORT n · LIVE/TAPE · ×. `spread`: on a row of its own.
    private func sending(_ L: ReelPageLayout, spread: Bool = false) -> AnyView {
        let p = s.page, n = s.choice.files(sounding: s.sounding).count, master = s.choice.master
        return AnyView(HStack(spacing: L.tight ? M.inner : M.groupGap) {
            button(L.tight ? "" : "KEEP", icon: "star", w: L.tight ? M.tightKeepW : M.keepW, a11y: "Keep \(reelLoopSpoken(p.loop))") { s.keep() }
            if spread { Spacer(minLength: 0) }
            Button { s.choice.master.toggle() } label: {
                HStack(spacing: 6) {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 12, weight: .bold))
                    Text(L.tight ? "ALL" : "MASTER").font(ReelInk.mono(11))
                }
                .foregroundColor(Color(hex: FourfoldSelect.switchInk(master))).frame(width: L.tight ? M.tightMasterW : M.masterW, height: M.controlH)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color(hex: FourfoldSelect.switchFill(master)))).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel("Export the master, all outputs in one file").accessibilityValue(master ? "on" : "off")
            button(L.tight ? "\(n)" : reelExportButtonLabel(n), icon: "arrow.up.doc", w: L.tight ? M.tightExportW : M.exportW, on: n > 0, a11y: reelExportSpoken(n, p.loop)) { s.export() }
            if spread { Spacer(minLength: 0) }
            pill
            button(icon: "xmark", w: M.buttonW, a11y: "Close the reel", onClose)
        })
    }
    private var pill: AnyView {
        let tape = s.page.mode == .tape
        return AnyView(Button { s.act { $0.backToLive() } } label: {
            Text(tape ? "TAPE" : "LIVE").font(ReelInk.mono(12)).foregroundColor(Color(hex: FourfoldSelect.switchInk(tape)))
                .frame(width: M.pillW, height: 32).background(Capsule().fill(Color(hex: FourfoldSelect.switchFill(tape)))).frame(height: M.controlH).contentShape(Rectangle())
        }.buttonStyle(.plain).allowsHitTesting(tape).accessibilityLabel(tape ? "Playing the tape; tap to return to live" : "Live"))      // (LIVE is a state to read, not a dimmed button)
    }
    private func button(_ label: String = "", icon: String? = nil, w: CGFloat, on: Bool = true, a11y: String, _ act: @escaping () -> Void) -> AnyView {
        AnyView(Button(action: act) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon).font(.system(size: 14, weight: .bold)) }
                if !label.isEmpty { Text(label).font(ReelInk.mono(icon == nil ? 14 : 11)) }
            }
            .foregroundColor(ReelInk.value).frame(width: w, height: M.controlH)
            .background(RoundedRectangle(cornerRadius: 8).fill(ReelInk.control)).contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!on).accessibilityLabel(a11y))        // (the system dims a disabled one; dimming it again here made it vanish)
    }

    private var emptyState: AnyView {
        AnyView(VStack(spacing: 12) {
            Image(systemName: "recordingtape").font(.system(size: 36, weight: .light)).foregroundColor(ReelInk.key)
            Text("Play to start the tape.").font(.system(size: 15, weight: .semibold)).foregroundColor(ReelInk.label)
            button("CLOSE", w: 100, a11y: "Close the reel", onClose).padding(.top, 6)
        }.frame(width: size.width, height: size.height))
    }
}
