//  FourfoldBuildMeter.swift — PAGE BUILDS (2026-12-31, Docs/plan-page-builds.md step 1): how often the page is built, what for, and what the main thread pays for it.
//  A test seam: off unless the app was started with `--build-meter` (an extension has no launch arguments, so it never runs in a host), and then one boolean test at each place.
//  Every 5 seconds a line is added to `tmp/fourfold-build-meter.txt` in the app's container and to the log. `Scripts/fourfold-harness/build-meter.sh` runs it.
//
//  What a build costs is read from the run loop: the processor time (this thread's own, so a busy Mac doesn't change it) of each turn, from waking to the next sleep, which takes in SwiftUI's update, the layout and the commit.
//  Turns in which the page's body ran are kept apart from the others (the animations' frames).

import Foundation
import Darwin

enum FourfoldBuildMeter {
    static let on = ProcessInfo.processInfo.arguments.contains("--build-meter")

    /// The parts of a build that are timed by themselves (each with what it calls).
    enum Part: String, CaseIterable { case strip, stripLight, ccTrace, laneRow, walkConfig, leaf }

    /// The page's body runs: this turn of the run loop holds a build.
    @inline(__always) static func built() { if on { builds += 1; turnBuilt = true } }
    /// A part of the page that follows the music by itself is drawn again (`EuclideousLiveLeaf`).
    @inline(__always) static func leafDrawn() { if on { leaves += 1; turnLeaf = true } }
    /// What a poll found changed and told the page of.
    @inline(__always) static func cause(_ name: @autoclosure () -> String) { if on { causes[name(), default: 0] += 1 } }
    /// What FRAME PACE reads: the share of a second the main run loop was awake (by the clock on the wall, not the processor's).
    @inline(__always) static func awake(_ share: Double) { if on { awakes.append(Int((share * 100).rounded())) } }
    @inline(__always) static func time<T>(_ part: Part, _ work: () -> T) -> T {
        guard on else { return work() }
        let t = cpu(); let r = work(); var p = parts[part] ?? (0, 0); p.0 += 1; p.1 += cpu() - t; parts[part] = p; return r
    }

    // Main thread only, all of it.
    private static var builds = 0, leaves = 0, turnBuilt = false, turnLeaf = false, woke: UInt64 = 0, wokeAt = 0.0
    private static var causes: [String: Int] = [:], parts: [Part: (Int, UInt64)] = [:]
    private static var buildTurns: [Double] = [], leafTurns: [Double] = [], otherTurns: [Double] = [], late = 0, awakes: [Int] = []
    private static var windowAt = 0.0, windowCPU: UInt64 = 0, observer: CFRunLoopObserver?

    private static func cpu() -> UInt64 { clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) }
    private static func wall() -> Double { ProcessInfo.processInfo.systemUptime }

    static func start() {
        guard on, observer == nil else { return }
        try? FileManager.default.removeItem(at: file)
        windowAt = wall(); windowCPU = cpu(); woke = cpu(); wokeAt = wall()
        // After Core Animation's own observer (order 2,000,000), so that the commit is in the turn.
        let o = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, activity in
            if activity == .afterWaiting { woke = cpu(); wokeAt = wall() } else { slept() }
        }
        observer = o; CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes)
    }

    private static func slept() {
        let ms = Double(cpu() - woke) / 1e6
        if turnBuilt { buildTurns.append(ms) } else if turnLeaf { leafTurns.append(ms) } else { otherTurns.append(ms) }
        if (wall() - wokeAt) * 1000 > 16.7 { late += 1 }
        turnBuilt = false; turnLeaf = false
        let now = wall(); guard now - windowAt >= 5 else { return }
        report(seconds: now - windowAt)
        windowAt = wall(); windowCPU = cpu(); builds = 0; leaves = 0; causes = [:]; parts = [:]; buildTurns = []; leafTurns = []; otherTurns = []; late = 0; awakes = []
    }

    static let file = FileManager.default.temporaryDirectory.appendingPathComponent("fourfold-build-meter.txt")

    private static func report(seconds s: Double) {
        func stat(_ a: [Double]) -> String {
            guard !a.isEmpty else { return "-" }
            let b = a.sorted(); return String(format: "n%d mean%.2f med%.2f p95 %.2f max%.2f", b.count, b.reduce(0, +) / Double(b.count), b[b.count / 2], b[min(b.count - 1, b.count * 95 / 100)], b[b.count - 1])
        }
        let share = Double(cpu() - windowCPU) / 1e9 / s * 100
        let why = causes.sorted { $0.key < $1.key }.map { "\($0.key):\(String(format: "%.1f", Double($0.value) / s))" }.joined(separator: " ")
        let what = Part.allCases.compactMap { p in parts[p].map { "\(p.rawValue):\(String(format: "%.1f/s %.2fms", Double($0.0) / s, Double($0.1) / 1e6 / Double(max(1, $0.0))))" } }.joined(separator: " ")
        let line = String(format: "METER main%.1f%% builds%.2f/s leaves%.1f/s late%.1f/s pace%d", share, Double(builds) / s, Double(leaves) / s, Double(late) / s, FourfoldPowerSaver.level)
            + " awake " + awakes.map(String.init).joined(separator: ",") + " | build ms " + stat(buildTurns) + " | leaf ms " + stat(leafTurns) + " | other ms " + stat(otherTurns) + " | why " + why + " | parts " + what + "\n"
        NSLog("FOURFOLD %@", line)
        if let h = try? FileHandle(forWritingTo: file) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() } else { try? Data(line.utf8).write(to: file) }
    }
}
