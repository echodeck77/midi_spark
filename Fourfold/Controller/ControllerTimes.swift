//  ControllerTimes.swift
//  FOURFOLD CONTROLLER (ferry 2026-12-24) §5: TIME, under the instances in either menu. How long an edit takes from the call to the first render that uses it: a scene on NOW, a change of HITS, a riff cell; 100 of each down the road of the
//  instance's own page, 100 down the Controller's, mixed, so that whatever else goes on falls on both alike. It works on the left side's instance while its host plays, and puts the session back when it is done: a throwaway session all the same
//  (the page's undo history goes). DEV BUILDS ONLY. The table stays in the menu, and is added to `controller-times.txt` in the extension's own Documents folder.

#if DEBUG
import SwiftUI

final class FourfoldTimes: ObservableObject {
    typealias Table = FourfoldTimesTable
    /// One run at a time, whichever window asks.
    static let shared = FourfoldTimes()
    @Published private(set) var says = ""
    @Published private(set) var lines: [String] = []
    /// What a test host waits for.
    private(set) var finished = 0
    private var table = Table(), jobs: [(kind: Table.Kind, road: Table.Road)] = [], total = 0, lost = 0, slots = [0, 1]
    private var counts: [Table.Kind: Int] = [:]
    private weak var unit: FourfoldAudioUnit?
    private var before: PluginState?
    private static let toMs: Double = { var t = mach_timebase_info_data_t(); mach_timebase_info(&t); return Double(t.numer) / Double(t.denom) / 1e6 }()

    func run(_ u: FourfoldAudioUnit?, each: Int = 100) {
        guard jobs.isEmpty, before == nil else { return }
        guard let u else { says = "NO INSTANCE"; return }
        guard u.uiSceneClock.running else { says = "PLAY FIRST"; return }
        unit = u; before = u.uiSceneDocument(); table = Table(); lost = 0; lines = []; counts = [:]; says = "0 %"
        u.editFromOutside { d in                                                                     // NOW, no REVERT, MONO, and two scenes to go between
            d.fourfoldSceneSwitch = .now; d.fourfoldSceneRevert = nil; d.riffPoly = nil
            if (0..<fourfoldSceneCount).filter({ d.fourfoldScenesResolved[$0] != nil }).count < 2 { for (n, slot) in [14, 15].enumerated() { var l = d.euclideousLinesResolved; l[1].pulses = 3 + 4 * n; d.euclideousLines = l; fourfoldCaptureScene(slot, in: &d) } }
        }
        slots = Array((0..<fourfoldSceneCount).filter { u.uiScene($0) != nil }.prefix(2))
        let roads = Table.Road.allCases.filter { $0 == .controller || u.pageRoads != nil }
        jobs = (0..<each).flatMap { _ in Table.Kind.allCases.flatMap { k in roads.map { (k, $0) } } }.shuffled(); total = jobs.count
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { self.next() }                        // an open page looks at the document four times a second: it has seen the above by then
    }
    /// A value that is not the one there: the page drops an edit that changes nothing it shows, and TIME would wait for it in vain.
    private static func other(_ v: Int, than now: Int) -> Int { v == now ? v % 8 + 1 : v }
    private static func put(_ rank: Int, _ r: inout [EuclideousRiff], _ active: Int) { guard r.indices.contains(active) else { return }; var x = r[active].ranksResolved; x[0] = other(rank, than: x[0]); r[active].ranks = x }

    private func next() {
        guard let u = unit, let job = jobs.popLast() else { return finish() }
        let n = counts[job.kind, default: 0]; counts[job.kind] = n + 1
        let snapshot = u.nextSnapshot; var ready: UInt64?
        u.timeHeard = { [weak u] in if ready == nil, let m = u?.renderTimes.made, m.snapshot >= snapshot { ready = m.time } }
        let landed = u.renderTimes.landedToken, roads = u.pageRoads, hits = 1 + n % 7, rank = 1 + n % 7, slot = slots[n % 2], active = u.uiEuclideousActiveRiff()
        let from = mach_absolute_time()
        switch (job.kind, job.road) {
        case (.scene, .page): roads?.scene(slot)
        case (.scene, .controller): u.sceneTap(slot)
        case (.hits, .page): roads?.lanes { $0[0].pulses = Self.other(hits, than: $0[0].pulses) }
        case (.hits, .controller): u.editFromOutside { var l = $0.euclideousLinesResolved; l[0].pulses = Self.other(hits, than: l[0].pulses); $0.euclideousLines = l }
        case (.riff, .page): roads?.riffs { Self.put(rank, &$0, active) }
        case (.riff, .controller): u.editFromOutside { var r = $0.riffsResolved; Self.put(rank, &r, active); $0.riffs = r }
        }
        let back = mach_absolute_time()
        wait(job, from, 250, { [weak u] in
            guard let t = u?.renderTimes else { return nil }
            return job.kind == .scene ? (t.landedToken > landed ? t.landedTime : nil) : t.firstUse(of: snapshot)
        }) { used in
            guard job.kind != .scene, let ready, ready >= back, used >= ready else { return nil }
            return [back - from, ready - back, used - ready].map { Double($0) * Self.toMs }
        }
    }
    private func wait(_ job: (kind: Table.Kind, road: Table.Road), _ from: UInt64, _ tries: Int, _ used: @escaping () -> UInt64?, _ parts: @escaping (UInt64) -> [Double]?) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.003) { [self] in
            if let t = used() { table.add(t > from ? Double(t - from) * Self.toMs : 0, job.kind, job.road, parts: parts(t)) } else if tries > 0, unit != nil { return wait(job, from, tries - 1, used, parts) } else { lost += 1 }
            if total > 0 { let p = 100 * (total - jobs.count) / total; if says != "\(p) %" { says = "\(p) %" } }
            DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: 0.012...0.040)) { self.next() }     // (at no fixed place in the buffer)
        }
    }
    private func finish() {
        guard let old = before else { return }
        before = nil; jobs = []
        let d = unit?.kernelDiagnostics(), all = FourfoldInstanceList.shared.live.compactMap { $0 as? FourfoldAudioUnit }
        unit?.timeHeard = nil; unit?.editFromOutside { $0 = old }
        lines = ["buffer \(d?.beatRefFrames ?? 0)   instances \(all.count)   pages open \(all.filter { $0.pageShown }.count)" + (lost > 0 ? "   lost \(lost)" : ""), "ms: median, worst"] + table.lines
        says = unit == nil ? "INSTANCE GONE" : "DONE"
        Self.note(lines.joined(separator: "\n"))
        finished += 1
    }
    /// To the console, and to the end of the file.
    static func note(_ lines: String) {
        let text = "\(ISO8601DateFormatter().string(from: Date()))\n" + lines + "\n\n"; print(text)
        if let f = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("controller-times.txt") { try? (((try? String(contentsOf: f, encoding: .utf8)) ?? "") + text).write(to: f, atomically: true, encoding: .utf8) }
    }
}

/// EMITTER TOGGLES (2027-01-02) §8.2: how busy the interface thread is, in the plug-ins' process. A tap waits three seconds (close the menu, show what is to be measured), then looks at the ten after them. And LIGHTS, off and on: what the row's
/// lights cost is the difference.
final class FourfoldBusy: ObservableObject {
    static let shared = FourfoldBusy()
    @Published private(set) var says = ""
    @Published var lights = true
    private static func cpu() -> Double { var t = timespec(); clock_gettime(CLOCK_THREAD_CPUTIME_ID, &t); return Double(t.tv_sec) + Double(t.tv_nsec) / 1e9 }
    func run() {
        guard !says.hasPrefix("\u{2026}") else { return }
        says = "\u{2026}"; DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.second(10, Self.cpu(), CACurrentMediaTime(), []) }
    }
    private func second(_ left: Int, _ cpu: Double, _ at: Double, _ seen: [Double]) {
        guard left > 0 else {
            let s = seen.sorted(); says = "\(Int(s[s.count / 2].rounded())) % \(Int(s.last!.rounded())) %"
            FourfoldTimes.note("BUSY median, worst second: \(says)   lights \(lights ? "on" : "off")   instances \(FourfoldInstanceList.shared.count)"); return
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { let c = Self.cpu(), t = CACurrentMediaTime(); self.second(left - 1, c, t, seen + [100 * (c - cpu) / (t - at)]) }
    }
}

struct FourfoldTimesRows: View {
    @ObservedObject private var times = FourfoldTimes.shared
    @ObservedObject private var busy = FourfoldBusy.shared
    let unit: () -> FourfoldAudioUnit?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            FourfoldDropDownRow(name: "LIGHTS", lit: false, dot: .clear, detail: busy.lights ? "ON" : "OFF", height: FourfoldControllerLayout.listRowH) { busy.lights.toggle() }
            FourfoldDropDownRow(name: "BUSY", lit: false, dot: .clear, detail: busy.says, height: FourfoldControllerLayout.listRowH) { busy.run() }
            FourfoldDropDownRow(name: "TIME", lit: false, dot: .clear, detail: times.says, height: FourfoldControllerLayout.listRowH) { times.run(unit()) }
            ForEach(Array(times.lines.enumerated()), id: \.offset) { _, l in Text(l).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundColor(Color(hex: FourfoldStyle.value)).lineLimit(1).fixedSize().frame(height: 18).padding(.leading, 10) }
        }
    }
    /// As tall as it can be: the three rows, two headings, three lines, and where the time of four of them went.
    static let height: CGFloat = 3 * 46 + 9 * 20
}
#endif
