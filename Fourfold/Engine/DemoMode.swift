//  DemoMode.swift
//  DEMO MODE ferry (Paul 2026-12-18): two DEV-BUILD-ONLY settings for filming demo videos from a screen recording.
//  TOUCH MARKS draws a mark under every finger, over the whole app; RANDOM FIXED makes the dice (THROW / TWEAK) repeat
//  take after take. This file is the pure, Foundation-only half (the macOS test target compiles it): the two settings'
//  keys and readers, every size / time / opacity of the marks (§2.9 — ONE place to tune), the marks' shape at any moment,
//  and the fixed generator. The drawing is `Fourfold/Shared/FourfoldTouchMarks.swift` (UIKit, DEBUG only).
//
//  §0.2 (Paul 2026-12-18, a contradiction resolved): CLASHES lives in the document, so these do NOT live where it does —
//  they are device settings in UserDefaults, like APPEARANCE: never in a session, a preset, a scene or a host parameter.
//  The app and the AUv3 each keep their own value. Release builds read both as OFF / FREE whatever is stored (§0.1).
//
//  §3 (Paul 2026-12-18, a contradiction resolved): the engine has no generator to seed — every chance (grid, NOTES, STACK,
//  drum, FILL, FILL and ORDER SHUFFLE, RATCH, RANDOM / DRUNK direction) is a stateless hash of lane, step, bar and the
//  session's own stored seeds, so a session played from the same position already plays the same notes. FIXED therefore
//  covers the UI's randomness only: THROW / TWEAK, whose seed is otherwise taken from the clock.

import Foundation

// MARK: - The two settings (§4)

let fourfoldDemoTouchMarksKey = "fourfold.touchMarks"        // Bool, default false (OFF). A new name since it is in release builds (2026-12-22), so an ON left by a development build doesn't carry over
let fourfoldDemoRandomFixedKey = "fourfold.demo.randomFixed" // Bool, default false (FREE)

/// TOUCH MARKS as the app should obey it: the stored value, OFF until switched on — in every build (Paul 2026-12-22, replacing §0.1 for this one setting).
func fourfoldDemoTouchMarksOn(_ d: UserDefaults = .standard) -> Bool { d.bool(forKey: fourfoldDemoTouchMarksKey) }
/// RANDOM as the app should obey it: FIXED only when stored so in a dev build; a release build is always FREE (§0.1).
func fourfoldDemoRandomFixed(_ d: UserDefaults = .standard) -> Bool {
    #if DEBUG
    return d.bool(forKey: fourfoldDemoRandomFixedKey)
    #else
    return false
    #endif
}

// MARK: - TOUCH MARKS: every number of the look (§2.9 — tune here, in one edit)

enum FourfoldTouchMarkMetrics {
    static let maxTouches = 10                 // §1.4
    // §2.1 ink: the theme's text colour (`FourfoldStyle.Tone.value`). §2.7: an outer hairline in the theme's ground colour.
    // §2.2 down
    static let ringDiameter: Double = 44
    static let ringStroke: Double = 1.5
    static let ringStrokeOpacity: Double = 0.90
    static let ringFillOpacity: Double = 0.08
    static let arriveSeconds: Double = 0.12
    static let arriveFromScale: Double = 0.60   // grows from 60% of full size, ease-out
    // §2.4 drag
    static let trailSeconds: Double = 0.35
    static let trailHeadWidth: Double = 3       // at the ring
    static let trailTailWidth: Double = 0       // at the tail
    static let trailHeadOpacity: Double = 0.60
    static let trailTailOpacity: Double = 0
    // §2.5 lift
    static let liftSeconds: Double = 0.30
    static let liftDiameter: Double = 64
    static let liftStrokeEnd: Double = 0.5
    // §2.7 the outer hairline
    static let hairlineWidth: Double = 0.5
    static let hairlineOpacity: Double = 0.35
}

/// ease-out (cubic): fast start, gentle landing — the ring's arrival and its lift growth.
@inline(__always) func fourfoldTouchEaseOut(_ p: Double) -> Double { let q = 1 - max(0, min(1, p)); return 1 - q * q * q }

/// The ring's look at one moment: its diameter, stroke width and overall opacity (1 = the §2.2 opacities as written).
struct FourfoldTouchRingLook: Equatable { var diameter: Double; var stroke: Double; var opacity: Double }

/// §2.2: `t` seconds after touch-down — 60% → 100% of 44 pt over 0.12 s, ease-out; stroke and opacity as written.
func fourfoldTouchArriveLook(t: Double) -> FourfoldTouchRingLook {
    typealias M = FourfoldTouchMarkMetrics
    let s = M.arriveFromScale + (1 - M.arriveFromScale) * fourfoldTouchEaseOut(t / M.arriveSeconds)
    return FourfoldTouchRingLook(diameter: M.ringDiameter * s, stroke: M.ringStroke, opacity: 1)
}
/// §2.5: `t` seconds after the lift — 44 → 64 pt (ease-out), stroke 1.5 → 0.5 and opacity 1 → 0 (both linear) over 0.30 s.
/// `from` is the ring's look at the lift (a lift before the arrival finished starts from where it was).
func fourfoldTouchLiftLook(t: Double, from: FourfoldTouchRingLook = fourfoldTouchArriveLook(t: .infinity)) -> FourfoldTouchRingLook {
    typealias M = FourfoldTouchMarkMetrics
    let p = max(0, min(1, t / M.liftSeconds))
    let e = fourfoldTouchEaseOut(p)
    return FourfoldTouchRingLook(diameter: from.diameter + (M.liftDiameter - from.diameter) * e,
                                 stroke: from.stroke + (M.liftStrokeEnd - from.stroke) * p,
                                 opacity: from.opacity * (1 - p))
}

/// §2.4: one trail point `age` seconds old — its width and opacity, or nil once it is older than the trail (0.35 s).
/// Linear from the head (age 0: 3 pt, 60%) to the tail (0.35 s: 0 pt, 0%).
@inline(__always) func fourfoldTouchTrailStyle(age: Double) -> (width: Double, opacity: Double)? {
    typealias M = FourfoldTouchMarkMetrics
    guard age >= 0, age < M.trailSeconds else { return nil }
    let f = age / M.trailSeconds
    return (M.trailHeadWidth + (M.trailTailWidth - M.trailHeadWidth) * f, M.trailHeadOpacity + (M.trailTailOpacity - M.trailHeadOpacity) * f)
}
struct FourfoldTouchTrailSample: Equatable { var x: Double; var y: Double; var t: Double }
struct FourfoldTouchTrailPoint: Equatable { var x: Double; var y: Double; var width: Double; var opacity: Double }
/// §2.4 as a list (tests, and the shape the drawing follows point by point): the samples newer than 0.35 s at `now`, newest
/// first, each with its width and opacity. The drawing walks its own fixed buffer with `fourfoldTouchTrailStyle` instead,
/// so it allocates nothing per frame.
func fourfoldTouchTrail(_ samples: [FourfoldTouchTrailSample], now: Double) -> [FourfoldTouchTrailPoint] {
    samples.sorted { $0.t > $1.t }.compactMap { s in
        fourfoldTouchTrailStyle(age: now - s.t).map { FourfoldTouchTrailPoint(x: s.x, y: s.y, width: $0.width, opacity: $0.opacity) }
    }
}

// MARK: - RANDOM FIXED (§3)

/// §3.1: the one constant seed ("FOURFOLD" in ASCII).
let fourfoldDemoFixedSeed: UInt64 = 0x464F_5552_464F_4C44

/// The dice's seed step, shared by FREE (the page's clock-seeded state) and FIXED (the demo generator): the next seed after
/// `state`, stored back into it. One function, so FIXED draws exactly the way FREE always has — only the starting point differs.
@inline(__always) func fourfoldRandomStep(_ state: inout UInt64) -> UInt64 {
    var rng = EuclideousRandomRNG(seed: state)
    state = rng.next()
    return state
}

/// §3.4: the UI's second generator for FIXED — main thread only. Reseeded from §3.1 when FIXED is switched on and on every
/// session or preset load, so the same load followed by the same taps gives the same results. FREE never reads it.
final class FourfoldDemoRandom {
    static let shared = FourfoldDemoRandom()
    private(set) var state: UInt64 = fourfoldDemoFixedSeed
    func reseed() { state = fourfoldDemoFixedSeed }
    func nextSeed() -> UInt64 { fourfoldRandomStep(&state) }
}
