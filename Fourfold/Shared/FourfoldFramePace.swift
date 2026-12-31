//  FourfoldFramePace.swift — FRAME PACE (Paul 2026-12-31: "Let the page slow itself down"): how busy the interface thread is, a second at a time, for `FourfoldFramePacer` (Engine/Derivations.swift), which decides.
//  Measured, not guessed from the iPad's model: the processor time of the main thread, and the share of the time its run loop was awake. All of a host's instances share that thread, so there is one pace for all. Looked at only while something plays on a page that is on
//  screen: a stopped page animates nothing, and its idle seconds would say that the full rate can be afforded.

import Foundation
import Darwin

enum FourfoldFramePace {
    // Main thread only, all of it.
    private static var pacer = FourfoldFramePacer(), observer: CFRunLoopObserver?
    private static var wokeAt = 0.0, awake = 0.0, windowAt = 0.0, windowCPU: UInt64 = 0, playedAt = -1.0, playingSince = -1.0

    private static func now() -> Double { ProcessInfo.processInfo.systemUptime }

    private static func cpu() -> UInt64 { clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) }

    static func start() {
        guard observer == nil else { return }
        wokeAt = now(); windowAt = wokeAt; windowCPU = cpu()
        // After Core Animation's own observer (order 2,000,000), so that the commit is counted.
        let o = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue, true, .max) { _, activity in
            if activity == .afterWaiting { wokeAt = now() } else { slept() }
        }
        observer = o; CFRunLoopAddObserver(CFRunLoopGetMain(), o, .commonModes)
    }
    /// Told four times a second by each page that is on screen while its music plays.
    static func plays() {
        let t = now()
        if t - playedAt > 0.6 { playingSince = t }
        playedAt = t
    }
    private static func slept() {
        let t = now(); awake += t - wokeAt; wokeAt = t
        let s = t - windowAt; guard s >= 1 else { return }
        let c = cpu(), busy = min(1, Double(c - windowCPU) / 1e9 / s), up = min(1, awake / s)
        // Only a second in which it played from end to end; a stall of the whole program (s far over 1) is no reading either.
        if !FourfoldPowerSaver.on, s < 3, t - playedAt < 0.6 + awake, playingSince >= 0, playingSince <= windowAt { FourfoldPowerSaver.pace = pacer.look(busy: busy, awake: up) }
        FourfoldBuildMeter.awake(up)
        windowAt = t; windowCPU = c; awake = 0
    }

    /// Test seam: `--slow-main=<per cent>,<seconds>` keeps the interface thread's processor busy for that share of the time, on top of its own work, for so many seconds from the first poll: a slow iPad, on a fast Mac. (An extension has no
    /// launch arguments.) By the time since the last poll, so that a poll that comes late doesn't make it lighter.
    private static let slow: (share: Double, seconds: Double)? = {
        guard let a = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--slow-main=") }) else { return nil }
        let p = a.dropFirst(12).split(separator: ",").compactMap { Double($0) }
        return p.count == 2 ? (min(80, p[0]) / 100, p[1]) : nil
    }()
    private static var slowFrom = -1.0, slowLast = -1.0
    static func beSlow() {
        guard let slow else { return }
        let t = now(); if slowFrom < 0 { slowFrom = t; slowLast = t }
        let work = min(0.2, (t - slowLast) * slow.share); slowLast = t
        guard t - slowFrom < slow.seconds else { return }
        while now() - t < work {}
    }
}
