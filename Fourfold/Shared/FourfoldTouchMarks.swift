//  FourfoldTouchMarks.swift
//  DEMO MODE ferry (Paul 2026-12-18) §1–§2: TOUCH MARKS — a ring under every finger and a short trail behind a drag, drawn over
//  everything Fourfold shows, so a screen recording alone shows what the fingers do. DEV BUILDS ONLY: the whole file is
//  `#if DEBUG`, so a release build has no observer and no layer to attach (§0.1, §5 test 7).
//
//  ROUTE (§1.2): the SCENES touch watcher's (`FourfoldTouchWatcher`): ONE passive recogniser on the WINDOW that never
//  recognises, with `cancelsTouchesInView` and both delays off and `canPrevent` / `canBePrevented` false — so every control
//  gets exactly the touches it got before. The same in the AUv3 and the standalone app (both mount it on `FourfoldRootView`;
//  in the app the window also holds the transport bar, which is covered too).
//  LAYER (§1.3): one CALayer added straight to the window's layer with a very high zPosition, so it draws above every view
//  and every presentation in that window (pop-ups, the settings sheet, HARMONY, CC, alerts) whenever they are added. A bare
//  layer takes no touches and VoiceOver never sees it. The system share sheet draws in another process: not covered.
//  DRAWING (§1.5): main thread only, nothing shared with the render thread. Every layer, buffer and colour is made when the
//  marks are switched on (colours again on an appearance change); a frame only sets properties on layers whose implicit
//  animations are switched off, so it allocates nothing. The one per-event allocation is UIKit's own coalesced-touch array (§1.4).
//  The numbers are all in `FourfoldTouchMarkMetrics` (Engine/DemoMode.swift).

#if DEBUG || FOURFOLD_TOUCHMARKS   // FOURFOLD_TOUCHMARKS (Paul 2026-12-21): a RELEASE build for filming, with the marks always on — never set for an upload
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Mounted by `FourfoldRootView`. OFF ⇒ nothing at all: no view, no recogniser, no layer (§0.3). Switching it off removes any
/// marks on screen at once (§4.3) — the mount goes, and with it the window's observer and layer.
struct FourfoldTouchMarksLayer: View {
    @AppStorage(fourfoldDemoTouchMarksKey) private var on = false
    #if FOURFOLD_TOUCHMARKS
    private static let forced = true
    #else
    private static let forced = false
    #endif
    var body: some View {
        if on || Self.forced { FourfoldTouchMarksMount().frame(width: 0, height: 0).allowsHitTesting(false).accessibilityHidden(true) }
    }
}

private struct FourfoldTouchMarksMount: UIViewRepresentable {
    func makeUIView(context: Context) -> Host { let v = Host(); v.isUserInteractionEnabled = false; v.isAccessibilityElement = false; return v }
    func updateUIView(_ v: Host, context: Context) {}
    static func dismantleUIView(_ v: Host, coordinator: ()) { v.detach() }

    final class Host: UIView {
        private var marks: FourfoldTouchMarksController?
        override func didMoveToWindow() {
            super.didMoveToWindow()
            detach()
            if let w = window { marks = FourfoldTouchMarksController.attach(to: w) }
        }
        func detach() { marks?.release(); marks = nil }
    }
}

/// One per window, however many pages are mounted in it (counted), so a finger never gets two marks.
final class FourfoldTouchMarksController {
    private static var byWindow: [ObjectIdentifier: FourfoldTouchMarksController] = [:]
    static func attach(to window: UIWindow) -> FourfoldTouchMarksController {
        let id = ObjectIdentifier(window)
        if let c = byWindow[id] { c.mounts += 1; return c }
        let c = FourfoldTouchMarksController(window: window); byWindow[id] = c
        return c
    }
    func release() {
        mounts -= 1
        guard mounts <= 0 else { return }
        observer.view?.removeGestureRecognizer(observer)
        overlay.removeFromSuperlayer()
        link?.invalidate(); link = nil
        if let id = windowID { Self.byWindow[id] = nil }
    }

    private weak var window: UIWindow?
    private var windowID: ObjectIdentifier?
    private var mounts = 1
    private let overlay = CALayer()
    private var slots: [FourfoldTouchMarkSlot] = []
    private lazy var observer = FourfoldTouchMarksObserver(controller: self)
    private var link: CADisplayLink?
    private var style: UIUserInterfaceStyle = .unspecified

    private init(window: UIWindow) {
        self.window = window; windowID = ObjectIdentifier(window)
        overlay.actions = fourfoldTouchMarkNoActions
        overlay.zPosition = 1_000_000          // above every view and presentation the window holds, whenever they are added
        overlay.frame = window.bounds
        overlay.masksToBounds = false
        overlay.contentsScale = window.screen.scale
        for _ in 0..<FourfoldTouchMarkMetrics.maxTouches {
            let s = FourfoldTouchMarkSlot(scale: window.screen.scale); slots.append(s); overlay.addSublayer(s.root)
        }
        recolour(window.traitCollection.userInterfaceStyle)
        window.layer.addSublayer(overlay)
        window.addGestureRecognizer(observer)
    }

    /// §2.1 / §2.7: the theme's text colour (ink) and ground colour, resolved for the window's appearance.
    private func recolour(_ s: UIUserInterfaceStyle) {
        guard s != style else { return }
        style = s
        let light = s == .light
        func rgb(_ h: UInt32) -> UIColor { UIColor(red: CGFloat((h >> 16) & 0xFF) / 255, green: CGFloat((h >> 8) & 0xFF) / 255, blue: CGFloat(h & 0xFF) / 255, alpha: 1) }
        let ink = rgb(light ? FourfoldStyle.Tone.value.light : FourfoldStyle.Tone.value.dark)
        let ground = rgb(light ? FourfoldStyle.Tone.ground.light : FourfoldStyle.Tone.ground.dark)
        for slot in slots { slot.colour(ink: ink, ground: ground) }
    }

    // MARK: the observer's events (main thread)

    func began(_ touches: Set<UITouch>, event: UIEvent) {
        guard let window else { return }
        if overlay.frame != window.bounds { overlay.frame = window.bounds }
        recolour(window.traitCollection.userInterfaceStyle)
        for t in touches {
            guard let s = freeSlot() else { continue }   // an 11th finger gets no mark
            s.down(touch: t, at: t.location(in: window), time: t.timestamp)
        }
        run()
    }
    func moved(_ touches: Set<UITouch>, event: UIEvent) {
        guard let window else { return }
        for t in touches {
            guard let s = slots.first(where: { $0.touch === t }) else { continue }
            for c in event.coalescedTouches(for: t) ?? [t] { s.add(c.location(in: window), time: c.timestamp) }   // §1.4: every coalesced sample
            s.place(t.location(in: window))                                                                     // §2.3: the ring IS where the finger is
            s.drawTrail(now: t.timestamp)
        }
    }
    func lifted(_ touches: Set<UITouch>) {   // §2.6: a cancelled touch ends as a lift
        for t in touches { slots.first(where: { $0.touch === t })?.lift(time: t.timestamp) }
        run()
    }
    /// A slot not in use, else the one whose lift is oldest (a fast tapper never runs out); nil when all ten fingers are down.
    private func freeSlot() -> FourfoldTouchMarkSlot? {
        var best: FourfoldTouchMarkSlot? = nil
        for s in slots {
            if !s.inUse { return s }
            if s.touch == nil, best == nil || s.liftAt < best!.liftAt { best = s }
        }
        return best
    }

    // MARK: the frame clock — runs only while a mark is on screen

    private func run() {
        guard link == nil else { return }
        let l = CADisplayLink(target: FourfoldTouchMarksTick(self), selector: #selector(FourfoldTouchMarksTick.tick))
        if #available(iOS 15.0, *) { l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120) }
        l.add(to: .main, forMode: .common)
        link = l
    }
    fileprivate func tick() {
        let now = CACurrentMediaTime()   // the same clock as UITouch.timestamp (seconds since boot)
        var any = false
        for s in slots where s.inUse { s.frame(now: now); any = any || s.inUse }
        if !any { link?.invalidate(); link = nil }
    }
}

/// Every property the marks set changes at once: no implicit animation (and so no CATransaction per frame).
private let fourfoldTouchMarkNoActions: [String: CAAction] = {
    var a: [String: CAAction] = [:]
    for k in ["position", "bounds", "frame", "transform", "opacity", "hidden", "lineWidth", "cornerRadius", "strokeColor", "fillColor",
              "backgroundColor", "sublayers", "contents", "onOrderIn", "onOrderOut"] { a[k] = NSNull() }
    return a
}()

/// The display link holds its target strongly: this breaks the cycle.
private final class FourfoldTouchMarksTick: NSObject {
    weak var controller: FourfoldTouchMarksController?
    init(_ c: FourfoldTouchMarksController) { controller = c }
    @objc func tick() { controller?.tick() }
}

/// One finger's mark: the ring (and its outer hairline), the trail's segments and the trail's own sample buffer — all made once.
private final class FourfoldTouchMarkSlot {
    typealias M = FourfoldTouchMarkMetrics
    static let capacity = 128      // samples: 0.35 s at a 240 Hz touch rate is 84
    static let segments = 64       // trail pieces drawn; more samples than this are drawn every 2nd (3rd…)

    let root = CALayer()
    private let trail = CALayer()
    private let ring = CAShapeLayer()
    private let hair = CAShapeLayer()
    private var pieces: [CALayer] = []
    private var xs = [Double](repeating: 0, count: capacity), ys = [Double](repeating: 0, count: capacity), ts = [Double](repeating: 0, count: capacity)
    private var head = 0, count = 0           // newest sample at `head - 1`
    private(set) var touch: UITouch?
    private(set) var inUse = false
    private(set) var liftAt = -Double.infinity
    private var downAt = 0.0
    private var liftFrom = FourfoldTouchRingLook(diameter: M.ringDiameter, stroke: M.ringStroke, opacity: 1)
    private var cx = 0.0, cy = 0.0

    init(scale: CGFloat) {
        root.isHidden = true
        for l in [root, trail, ring, hair] as [CALayer] { l.actions = fourfoldTouchMarkNoActions }
        let r = M.ringDiameter / 2
        ring.path = CGPath(ellipseIn: CGRect(x: -r, y: -r, width: 2 * r, height: 2 * r), transform: nil)
        let hr = r + M.ringStroke / 2 + M.hairlineWidth / 2          // §2.7: just outside the ring's stroke
        hair.path = CGPath(ellipseIn: CGRect(x: -hr, y: -hr, width: 2 * hr, height: 2 * hr), transform: nil)
        hair.fillColor = nil
        for l in [ring, hair] as [CAShapeLayer] { l.contentsScale = scale; l.bounds = .zero }
        for _ in 0..<Self.segments {
            let p = CALayer(); p.actions = fourfoldTouchMarkNoActions; p.isHidden = true; p.contentsScale = scale; trail.addSublayer(p); pieces.append(p)
        }
        root.addSublayer(trail); root.addSublayer(hair); root.addSublayer(ring)
    }
    func colour(ink: UIColor, ground: UIColor) {
        ring.strokeColor = ink.withAlphaComponent(M.ringStrokeOpacity).cgColor
        ring.fillColor = ink.withAlphaComponent(M.ringFillOpacity).cgColor
        hair.strokeColor = ground.withAlphaComponent(M.hairlineOpacity).cgColor
        let c = ink.cgColor
        for p in pieces { p.backgroundColor = c }
    }

    func down(touch t: UITouch, at p: CGPoint, time: Double) {
        touch = t; inUse = true; downAt = time; liftAt = -Double.infinity
        head = 0; count = 0
        for piece in pieces { piece.isHidden = true }
        root.isHidden = false
        add(p, time: time); place(p)
        show(fourfoldTouchArriveLook(t: 0))
    }
    func add(_ p: CGPoint, time: Double) {
        xs[head] = Double(p.x); ys[head] = Double(p.y); ts[head] = time
        head = (head + 1) % Self.capacity; count = min(count + 1, Self.capacity)
    }
    func place(_ p: CGPoint) { cx = Double(p.x); cy = Double(p.y); ring.position = p; hair.position = p }
    func lift(time: Double) {
        guard touch != nil else { return }
        liftFrom = fourfoldTouchArriveLook(t: time - downAt)
        liftAt = time; touch = nil
    }

    func frame(now: Double) {
        if touch != nil { show(fourfoldTouchArriveLook(t: now - downAt)); drawTrail(now: now); return }
        let t = now - liftAt
        show(fourfoldTouchLiftLook(t: t, from: liftFrom))                        // §2.5 (opacity 0 once it is over)
        let trailShowing = drawTrail(now: now)                                   // the trail finishes fading where it is
        if t >= M.liftSeconds && !trailShowing { inUse = false; root.isHidden = true }
    }
    private func show(_ look: FourfoldTouchRingLook) {
        let s = look.diameter / M.ringDiameter
        let tr = CATransform3DMakeScale(CGFloat(s), CGFloat(s), 1)
        ring.transform = tr; hair.transform = tr
        ring.lineWidth = CGFloat(look.stroke / s)                 // the stroke's own width, whatever the ring's size
        hair.lineWidth = CGFloat(M.hairlineWidth / s)
        ring.opacity = Float(look.opacity); hair.opacity = Float(look.opacity)
    }

    /// §2.4: the trail at `now` — the samples newer than 0.35 s, newest at the ring, each piece's width and opacity from its age
    /// (`fourfoldTouchTrailStyle`). Nothing inside the ring is drawn. Returns whether any piece is showing.
    @discardableResult func drawTrail(now: Double) -> Bool {
        let radius = M.ringDiameter / 2
        let step = max(1, (count - 1 + Self.segments - 1) / Self.segments)
        var used = 0
        var i = 0
        var ax = 0.0, ay = 0.0, at = 0.0
        if count > 0 { let k = (head - 1 + Self.capacity) % Self.capacity; ax = xs[k]; ay = ys[k]; at = ts[k] }
        while i + step < count, used < Self.segments {
            let k = (head - 1 - (i + step) + 2 * Self.capacity) % Self.capacity
            let bx = xs[k], by = ys[k], bt = ts[k]
            guard let style = fourfoldTouchTrailStyle(age: now - (at + bt) / 2) else { break }   // older than the trail: done
            // Clip what lies inside the ring (a lifting ring still hides the trail it sits on).
            let da = hypot(ax - cx, ay - cy), db = hypot(bx - cx, by - cy)
            var sx = ax, sy = ay
            if db <= radius { ax = bx; ay = by; at = bt; i += step; continue }
            if da < radius {
                let f = (radius - da) / max(1e-6, db - da)
                sx = ax + (bx - ax) * f; sy = ay + (by - ay) * f
            }
            let dx = bx - sx, dy = by - sy, len = hypot(dx, dy)
            if len > 0.01 {
                let p = pieces[used]; used += 1
                p.isHidden = false
                p.bounds = CGRect(x: 0, y: 0, width: len + style.width, height: max(0.01, style.width))   // + width: round caps overlap the joins
                p.cornerRadius = CGFloat(style.width / 2)
                p.position = CGPoint(x: (sx + bx) / 2, y: (sy + by) / 2)
                p.transform = CATransform3DMakeRotation(CGFloat(atan2(dy, dx)), 0, 0, 1)
                p.opacity = Float(style.opacity)
            }
            ax = bx; ay = by; at = bt; i += step
        }
        for j in used..<Self.segments where !pieces[j].isHidden { pieces[j].isHidden = true }
        return used > 0
    }
}

/// §1.1 / §1.2: watches every touch in the window and changes nothing — it never recognises, never delays, never cancels,
/// and can neither prevent nor be prevented by any other recogniser.
private final class FourfoldTouchMarksObserver: UIGestureRecognizer {
    private weak var controller: FourfoldTouchMarksController?
    private var down = Set<UITouch>()
    init(controller: FourfoldTouchMarksController) {
        self.controller = controller
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false; delaysTouchesBegan = false; delaysTouchesEnded = false
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { down.formUnion(touches); controller?.began(touches, event: event) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { controller?.moved(touches, event: event) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lifted(touches, event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lifted(touches, event) }
    private func lifted(_ touches: Set<UITouch>, _ event: UIEvent) {
        down.subtract(touches); controller?.lifted(touches)
        if down.isEmpty { state = .failed }              // nothing left to watch: ready for the next finger
    }
    override func reset() {
        super.reset()
        if !down.isEmpty { controller?.lifted(down); down = [] }   // reset with fingers still down (the system took the touches): they end as lifts
    }
    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
}
#endif
