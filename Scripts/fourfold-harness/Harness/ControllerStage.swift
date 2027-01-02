//  ControllerStage.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24): the Controller's window on real Fourfolds that are playing, for pictures and for real fingers.
//    sh Scripts/fourfold-harness/run.sh --controller WIDTHxHEIGHT [--menu left|right] [--tabs scenes|lanes|riff|stack|kit|vel,…] [--lanes 2,-] [--lanetabs fill,resets] [--alone] [--light] [--stopped] [--busy]
//  Names as AUM gives them: a melody on m1:1 and drums on m5:1, then one its host doesn't name and one that reads as the first does. `--busy`: a scene waiting, one edited, REVERT counting.
//  `--page` (for `controller-ui.sh`): the second instance's own page under the Controller, and between them one line that says what both hold. A tap on the line closes that instance's window, as a host does, and opens it again.
//  Beside the line, how busy the main thread was in the last second. A tap on that tells the instance's page that it is away and leaves its view where it is (a host that hides its windows in its own process does that), or that it is back.
//  And beside that, "free": a tap puts the FIRST instance into the state its page reports in random or lock mode ("mode"), in which a side that shows it is dimmed and takes no touch (§4.10); another tap takes it out again.
//  `--drum`: both are DRUM sessions. `--tall` (with `--page`): the Controller 492 tall instead of 418 (each 52 more since the toggles' row), room for a lane's row over its tabs and its card. `--stack-probe`: the main thread's deepest stack so far, to the console.
//  `--three` (with `--page`): one more Fourfold, for a side to choose instead.
//  `--out AB,CD` (EMITTER TOGGLES, 2027-01-02): the emitters that are out on the left and on the right; `--cue A,-`: one that waits, cued again at each landing.
//  `--time` (with `--page`, `--buffer N`): TIME (§5.2) on the second instance, by both roads; the table goes to the console.

import SwiftUI
import UIKit

/// The second instance's window as its host has it: the page embedded as the extension embeds it, in a view controller that lives on when the window is closed (its view is then in no window) and tells the page what `AudioUnitViewController` tells it.
struct InstanceWindow: UIViewControllerRepresentable {
    let unit: FourfoldAudioUnit, open: Bool
    var away = false
    final class Plug: UIViewController {
        private let unit: FourfoldAudioUnit
        let visibility = FourfoldViewVisibility()
        init(_ u: FourfoldAudioUnit) { unit = u; super.init(nibName: nil, bundle: nil); FourfoldHostEmbedding.embed(FourfoldRootView(au: u, visibility: visibility), in: self, visibility: visibility) }
        required init?(coder: NSCoder) { nil }
        override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); FourfoldHostEmbedding.willAppear(self, visibility: visibility); visibility.onScreen = true }
        override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); FourfoldHostEmbedding.measured(self, visibility: visibility) }
        override func viewSafeAreaInsetsDidChange() { super.viewSafeAreaInsetsDidChange(); FourfoldHostEmbedding.measured(self, visibility: visibility) }
        override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); visibility.onScreen = false; FourfoldRootView.letGo(unit, of: visibility) }
    }
    final class Desk: UIViewController {
        var plug: Plug!
        func show(_ open: Bool) {
            if open, plug.parent == nil { addChild(plug); plug.view.frame = view.bounds; plug.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]; view.addSubview(plug.view); plug.didMove(toParent: self) }
            else if !open, plug.parent != nil { plug.willMove(toParent: nil); plug.view.removeFromSuperview(); plug.removeFromParent() }
        }
    }
    func makeUIViewController(context: Context) -> Desk { let d = Desk(); d.plug = Plug(unit); d.show(open); return d }
    func updateUIViewController(_ d: Desk, context: Context) { d.show(open); if open, d.plug.visibility.onScreen == away { d.plug.visibility.onScreen = !away } }
}

struct ControllerStage: View {
    private static func has(_ a: String) -> Bool { CommandLine.arguments.contains(a) }
    private static func value(_ a: String) -> String? { CommandLine.arguments.firstIndex(of: a).flatMap { CommandLine.arguments.count > $0 + 1 ? CommandLine.arguments[$0 + 1] : nil } }
    private static let units: [FourfoldAudioUnit] = has("--alone") ? [] : has("--page") ? [Band.unit("m1:1", scenes: 6, drum: has("--drum")), Band.unit("m5:1", scenes: 6, drum: has("--drum"))] + (has("--three") ? [Band.unit("m9:1")] : [])
        : [Band.unit("m1:1", scenes: 7), Band.unit("m5:1", scenes: 5, drum: true), Band.unit(nil), Band.unit("m1:1")]
    private static let band = Band(units, byHand: false)
    static let size: CGSize = { let n = (value("--controller") ?? "").split(separator: "x").compactMap { Double($0) }; return n.count == 2 ? CGSize(width: n[0], height: n[1]) : CGSize(width: 1190, height: 726) }()
    @StateObject private var state: FourfoldControllerState = { _ = ControllerStage.band; return FourfoldControllerState() }()
    @StateObject private var window = FourfoldViewVisibility()
    @State private var line = "\u{2013}"
    @State private var pageOpen = true
    @State private var pageAway = false
    @State private var mode = false
    @State private var busy = "busy"
    private var controller: some View { FourfoldControllerPage(state: state, visibility: window, open: Self.value("--menu").map { $0 == "right" ? .right : .left }) }
    var body: some View {
        GeometryReader { geo in
            if Self.has("--page") {
                VStack(spacing: 0) {
                    controller.frame(height: Self.has("--tall") ? 492 : 418)
                    HStack(spacing: 0) {
                        Text(line).font(.system(size: 11, design: .monospaced)).frame(maxWidth: .infinity).frame(height: 24).background(Color.gray).contentShape(Rectangle()).onTapGesture { pageOpen.toggle() }.accessibilityIdentifier("stage.line").accessibilityLabel(line)
                        Text(busy).font(.system(size: 11, design: .monospaced)).frame(width: 90, height: 24).background(pageAway ? Color.orange : Color.gray).contentShape(Rectangle()).onTapGesture { pageAway.toggle() }.accessibilityIdentifier("stage.busy").accessibilityLabel(busy)
                        Text(mode ? "mode" : "free").font(.system(size: 11, design: .monospaced)).frame(width: 60, height: 24).background(mode ? Color.orange : Color.gray).contentShape(Rectangle())
                            .onTapGesture { mode.toggle(); Self.units[0].setScenePaused(mode, seq: mode) }.accessibilityIdentifier("stage.mode").accessibilityLabel(mode ? "mode" : "free")
                    }
                    InstanceWindow(unit: Self.units[1], open: pageOpen, away: pageAway)
                }
                .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in line = Self.says() }
                .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in busy = Self.load(); if Self.has("--away") { fputs("STAGE \(busy)\n", stderr) } }
            } else {
                controller.frame(width: Self.size.width, height: Self.size.height).border(Color.gray).scaleEffect(min(1, geo.size.width / Self.size.width, geo.size.height / Self.size.height), anchor: .topLeading)
            }
        }
        .onAppear {
            if Self.has("--light") { UserDefaults.standard.set(FourfoldAppearance.light.rawValue, forKey: FourfoldAppearance.key) } else { UserDefaults.standard.set(FourfoldAppearance.dark.rawValue, forKey: FourfoldAppearance.key) }
            Self.band.bufferSize = Self.value("--buffer").flatMap { UInt32($0) } ?? 512
            for (side, tab) in zip(FourfoldControllerSide.allCases, (Self.value("--tabs") ?? "").split(separator: ",")) { state.show(FourfoldControllerTab.allCases.first { "\($0)" == tab } ?? (tab == "kit" ? .stack : tab == "vel" ? .velocity : .scenes), side) }
            for (side, tab) in zip(FourfoldControllerSide.allCases, (Self.value("--lanetabs") ?? "").split(separator: ",")) { let drum = state.connected(side)?.drum ?? false; if let t = euclideousLaneStripOrder(drum: drum).first(where: { $0.spokenName(drum: drum).lowercased() == tab }) { state.show(laneTab: t, side) } }
            for (side, lane) in zip(FourfoldControllerSide.allCases, (Self.value("--lanes") ?? "").split(separator: ",")) { state.show(lane: Int(lane).map { $0 - 1 }, side) }
            for (side, tab) in zip(FourfoldControllerSide.allCases, (Self.value("--paneltabs") ?? "").split(separator: ",")) { if let t = [EuclideousSeqTab.out, .ratch, .cc].first(where: { "\($0)" == tab }) { state.show(panelTab: t, side) } }
            if FourfoldStackProbe.enabled { Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in fputs("STAGE stack \(FourfoldStackProbe.deepestKB) KB\n", stderr) } }
            if Self.has("--away") { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { pageAway = true } }      // (to look at with `sample`; how busy the main thread is goes to the console)
            #if DEBUG
            if Self.has("--time") { DispatchQueue.main.asyncAfter(deadline: .now() + 4) { FourfoldTimes.shared.run(Self.units[1]) }; Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { t in if FourfoldTimes.shared.finished > 0 { t.invalidate(); fputs("TIMES \(FourfoldTimes.shared.lines.joined(separator: "\nTIMES "))\nTIMES DONE\n", stderr) } } }
            #endif
            if !Self.has("--stopped"), !Self.has("--alone") { Self.band.start(); Self.band.hold() }
            let bits = { (a: String) -> [UInt8] in (Self.value(a) ?? "").split(separator: ",", omittingEmptySubsequences: false).map { w in "ABCD".enumerated().reduce(0) { w.contains($1.element) ? $0 | UInt8(1) << UInt8($1.offset) : $0 } } }
            for (side, out) in zip(FourfoldControllerSide.allCases, bits("--out")) { if let u = state.emitters(side) { for o in 0..<4 where out & (UInt8(1) << UInt8(o)) != 0 { FourfoldEmitterDesk.shared.tap(u, o) } } }
            if Self.has("--cue") { let cues = bits("--cue"); Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in for (side, c) in zip(FourfoldControllerSide.allCases, cues) { if let u = state.emitters(side), u.emitterClock.running, u.emitters.cued == 0 { for o in 0..<4 where c & (UInt8(1) << UInt8(o)) != 0 { state.tapEmitter(o, side) } } } } }
            if Self.has("--busy") {
                let l = Self.units[0], r = Self.units[1]
                l.sceneSetRevert(4); r.sceneSetSwitch(.now); r.sceneSetPlayheads(.carry); r.sceneTap(1)
                l.editDocument { var ls = $0.euclideousLinesResolved; ls[0].pulses = 9; $0.euclideousLines = ls }
                Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { _ in if l.sceneQueued == nil, l.uiSceneClock.beat.truncatingRemainder(dividingBy: 4) < 0.5 { l.sceneTap(2) } else if l.sceneQueued != nil, l.uiSceneClock.beat.truncatingRemainder(dividingBy: 4) > 3.4 { l.sceneTap(2) } }   // it waits, and is called off before its line
            }
            fputs("CONTROLLER on stage: \(FourfoldInstanceList.shared.count) instances, \(Self.size)\n", stderr)
        }
    }
    /// The main thread's share of the time since this was last asked.
    private static var last = (cpu: 0.0, at: 0.0)
    private static func load() -> String {
        var t = timespec(); clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t); let now = (cpu: Double(t.tv_sec) + Double(t.tv_nsec) / 1e9, at: CACurrentMediaTime()); defer { last = now }
        return "busy \(Int(((now.cpu - last.cpu) / (now.at - last.at) * 100).rounded()))"
    }
    /// A document's fingerprint, made again only when the instance has changed.
    private static var prints: [ObjectIdentifier: (rev: UInt32, print: String)] = [:]
    private static func print(_ u: FourfoldAudioUnit) -> String {
        if let p = prints[ObjectIdentifier(u)], p.rev == u.sceneRev { return p.print }
        let e = JSONEncoder(); e.outputFormatting = .sortedKeys
        var h: UInt64 = 0xcbf29ce484222325; for b in (try? e.encode(u.uiSceneDocument())) ?? Data() { h = (h ^ UInt64(b)) &* 0x100000001b3 }
        prints[ObjectIdentifier(u)] = (u.sceneRev, String(h, radix: 16)); return String(h, radix: 16)
    }
    /// What the two hold, for a test that can only read the screen.
    private static func says() -> String {
        let t = units.map { u -> String in let s = u.uiSceneTab(); return "doc \(print(u)) active \(s.active.map { "\($0 + 1)" } ?? "none")\(s.edited ? " edited" : "") waiting \(u.sceneQueued.map { "\($0 + 1)" } ?? "none") \(s.sw.rawValue) \(s.playheads.rawValue) revert \(s.revert)\(u.emitters.out == 0 ? "" : " out \(u.emitters.out)")" }
        return "left \(t[0]) | right \(t[1]) | \(units[0].uiSceneDocument() == units[1].uiSceneDocument() ? "same" : "different") | \(units[1].uiSceneClock.running ? "playing" : "stopped")"
    }
}
