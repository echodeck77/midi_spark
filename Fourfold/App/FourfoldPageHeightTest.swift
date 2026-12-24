//  FourfoldPageHeightTest.swift
//  PAGE HEIGHT (ferry 2026-12-24) §3: the page-height test, run inside the real standalone app in a simulator
//  (`sh Scripts/fourfold-harness/page-height.sh`). Debug builds only; nothing here is reachable without `--page-height-test`.
//
//  It puts the page in a stand-in for the extension's view controller (embedded by the same `FourfoldHostEmbedding` the extension uses)
//  or in a bare hosting controller (as the app shows it), then resizes, rotates, hides and shows that view and raises and lowers the
//  on-screen keyboard from a text field OUTSIDE the page — what a host does when a session is named. After every step the page must be
//  laid out for the view's bounds; at the end of every sequence the picture must equal one of a page made fresh at that size.
//  Lines start `PAGEHEIGHT`; a failing sequence prints its seed (`--page-height-seed=<n>` replays it).

#if DEBUG
import SwiftUI
import UIKit

/// The stand-in for `AudioUnitViewController` (Fourfold/AU): the same three overrides, the same embedding.
final class FourfoldPageHeightStandIn: UIViewController {
    let visibility = FourfoldViewVisibility()
    private weak var au: FourfoldAudioUnit?
    let asExtension: Bool
    init(au: FourfoldAudioUnit, asExtension: Bool) { self.au = au; self.asExtension = asExtension; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }
    override func viewDidLoad() {
        super.viewDidLoad()
        let root = FourfoldRootView(au: au, internalTransport: true, visibility: visibility)
        if asExtension {
            FourfoldHostEmbedding.embed(root, in: self, visibility: visibility)
        } else {   // as the app's own window holds it: a hosting controller and nothing else
            let host = UIHostingController(rootView: root)
            addChild(host); host.view.frame = view.bounds; host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(host.view); host.didMove(toParent: self)
        }
    }
    override func viewWillAppear(_ animated: Bool) { super.viewWillAppear(animated); if asExtension { FourfoldHostEmbedding.willAppear(self, visibility: visibility) }; visibility.onScreen = true }
    override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); if asExtension { FourfoldHostEmbedding.measured(self, visibility: visibility) } }
    override func viewSafeAreaInsetsDidChange() { super.viewSafeAreaInsetsDidChange(); if asExtension { FourfoldHostEmbedding.measured(self, visibility: visibility) } }
    override func viewDidDisappear(_ animated: Bool) { super.viewDidDisappear(animated); visibility.onScreen = false }
}

struct FourfoldPageHeightTestView: UIViewControllerRepresentable {
    let au: FourfoldAudioUnit
    static var requested: Bool { CommandLine.arguments.contains { $0.hasPrefix("--page-height-test") } }
    func makeUIViewController(context: Context) -> FourfoldPageHeightTestController { FourfoldPageHeightTestController(au: au) }
    func updateUIViewController(_ vc: FourfoldPageHeightTestController, context: Context) {}
}

final class FourfoldPageHeightTestController: UIViewController {
    private let au: FourfoldAudioUnit
    private let field = UITextField()   // the "host's" text field: outside the page, as AUM's session-name field is
    private var started = false
    private var keyboardUp = false
    private var keyboardHeight: CGFloat = 0
    private var fails = 0, checks = 0, saved = 0
    init(au: FourfoldAudioUnit) { self.au = au; super.init(nibName: nil, bundle: nil) }
    required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        view.clipsToBounds = false
        field.frame = CGRect(x: 4, y: 4, width: 60, height: 20); field.alpha = 0.02; field.autocorrectionType = .no
        view.addSubview(field)
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main) { [weak self] n in
            let f = (n.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect) ?? .zero
            self?.keyboardHeight = f.height; self?.keyboardUp = f.height > 100
        }
        nc.addObserver(forName: UIResponder.keyboardDidHideNotification, object: nil, queue: .main) { [weak self] _ in self?.keyboardUp = false }
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard !started else { return }
        started = true
        Task { @MainActor in await self.run() }
    }

    // MARK: the steps
    enum Step: CustomStringConvertible {
        case resize(CGSize), rotate, hide(remove: Bool), show, keyboardUp, keyboardDown
        var description: String {
            switch self {
            case .resize(let s): return "resize \(Int(s.width))x\(Int(s.height))"
            case .rotate: return "rotate"
            case .hide(let r): return r ? "hide(removed)" : "hide(covered)"
            case .show: return "show"
            case .keyboardUp: return "kb-up"
            case .keyboardDown: return "kb-down"
            }
        }
    }
    static let landscape = CGSize(width: 1190, height: 726), portrait = CGSize(width: 814, height: 1102)
    /// The sizes the random sequences draw from: both references, the squashed size from the bug report, a compact-range size, small windows, a 13-inch view.
    static let palette: [CGSize] = [landscape, portrait, CGSize(width: 1190, height: 330), CGSize(width: 900, height: 600), CGSize(width: 600, height: 400),
                                    CGSize(width: 760, height: 480), CGSize(width: 480, height: 760), CGSize(width: 1376, height: 1032), CGSize(width: 1024, height: 500), CGSize(width: 1210, height: 834)]

    private var stand: FourfoldPageHeightStandIn?
    private var size: CGSize = .zero
    private var shown = true
    private var removed = false
    private var covered = false

    private func say(_ s: String) { print("PAGEHEIGHT " + s); fflush(stdout) }
    private func pause(_ ms: UInt64) async { try? await Task.sleep(nanoseconds: ms * 1_000_000) }

    /// The stand-in's frame: bottom-left of this view, so a view of any height reaches down into the keyboard's part of the screen (it may run off the right or the top).
    private func place(_ v: UIView, _ s: CGSize) { v.frame = CGRect(x: 0, y: view.bounds.height - s.height, width: s.width, height: s.height) }

    private func make(_ s: CGSize, asExtension: Bool, attach: Bool = true) -> FourfoldPageHeightStandIn {
        let vc = FourfoldPageHeightStandIn(au: au, asExtension: asExtension)
        addChild(vc)
        place(vc.view, s)
        if attach { view.insertSubview(vc.view, at: 0) }
        vc.didMove(toParent: self)
        return vc
    }
    private func discard(_ vc: FourfoldPageHeightStandIn) { vc.willMove(toParent: nil); vc.view.removeFromSuperview(); vc.removeFromParent() }

    private func apply(_ step: Step) async {
        guard let stand else { return }
        switch step {
        case .resize(let s): size = s; place(stand.view, s)
        case .rotate: size = CGSize(width: size.height, height: size.width); place(stand.view, size)
        case .hide(let remove):
            // Two ways a host takes the plug-in off screen. REMOVED: its view leaves the window. COVERED: the host hides or covers its OWN container, in
            // its own process — the extension's view stays where it is and only hears `viewDidDisappear` (so that is all that happens here).
            // (Setting `isHidden` on the view inside this process is not a model of either, and SwiftUI does not repaint a Canvas that changed under it:
            // found while writing this test, see Docs/pending-tasks.md.)
            if remove { stand.view.removeFromSuperview(); removed = true }
            else if shown { stand.beginAppearanceTransition(false, animated: false); stand.endAppearanceTransition(); covered = true }
            shown = false
        case .show:
            if removed { view.insertSubview(stand.view, at: 0); removed = false }
            if covered { stand.beginAppearanceTransition(true, animated: false); stand.endAppearanceTransition(); covered = false }
            place(stand.view, size); shown = true
        case .keyboardUp:
            if !keyboardUp { field.becomeFirstResponder(); for _ in 0..<40 where !keyboardUp { await pause(50) } ; await pause(120) }
        case .keyboardDown:
            if keyboardUp || field.isFirstResponder { field.resignFirstResponder(); for _ in 0..<40 where keyboardUp { await pause(50) }; await pause(120) }
        }
        await pause(60)
    }

    // MARK: pictures
    private func picture(_ v: UIView) -> (data: Data, image: UIImage) {
        let fmt = UIGraphicsImageRendererFormat(); fmt.scale = 1; fmt.opaque = true
        let img = UIGraphicsImageRenderer(size: v.bounds.size, format: fmt).image { _ in v.drawHierarchy(in: v.bounds, afterScreenUpdates: true) }
        guard let cg = img.cgImage else { return (Data(), img) }
        let w = cg.width, h = cg.height
        var buf = Data(count: w * h * 4)
        buf.withUnsafeMutableBytes { p in
            if let ctx = CGContext(data: p.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) { ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h)) }
        }
        return (buf, img)
    }
    /// How many pixels differ, and the box they are in. A pixel differs when any of its channels is more than `tolerance` of 255 apart: the simulator's
    /// renderer leaves a dozen or so edge pixels one step lighter or darker from one drawing of the SAME layout to the next (measured: ±1), and a layout
    /// that has moved changes thousands of pixels by far more.
    static let tolerance = 2
    private func difference(_ a: Data, _ b: Data, width: Int) -> (count: Int, box: CGRect) {
        guard a.count == b.count, width > 0 else { return (max(a.count, b.count) / 4, .zero) }
        var n = 0, x0 = Int.max, y0 = Int.max, x1 = -1, y1 = -1
        let tol = Self.tolerance
        a.withUnsafeBytes { pa in b.withUnsafeBytes { pb in
            let ua = pa.bindMemory(to: UInt32.self), ub = pb.bindMemory(to: UInt32.self)
            let ca = pa.bindMemory(to: UInt8.self), cb = pb.bindMemory(to: UInt8.self)
            for i in 0..<ua.count where ua[i] != ub[i] {
                let j = i * 4
                guard abs(Int(ca[j]) - Int(cb[j])) > tol || abs(Int(ca[j + 1]) - Int(cb[j + 1])) > tol || abs(Int(ca[j + 2]) - Int(cb[j + 2])) > tol else { continue }
                n += 1; let x = i % width, y = i / width; x0 = min(x0, x); y0 = min(y0, y); x1 = max(x1, x); y1 = max(y1, y)
            }
        } }
        return (n, n == 0 ? .zero : CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1))
    }
    private func colours(_ d: Data) -> Int { var s = Set<UInt32>(); d.withUnsafeBytes { p in let u = p.bindMemory(to: UInt32.self); var i = 0; while i < u.count, s.count < 64 { s.insert(u[i]); i += 97 } }; return s.count }
    private func save(_ img: UIImage, _ name: String) {
        guard let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("pageheight") else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? img.pngData()?.write(to: dir.appendingPathComponent(name + ".png"))
    }

    private var fresh: [String: Data] = [:]
    private func key(_ s: CGSize) -> String { "\(Int(s.width))x\(Int(s.height))" }
    /// The picture of a page made new at `s` (keyboard down, shown at once). Made once for each size.
    private func freshPicture(_ s: CGSize) async -> Data {
        if let d = fresh[key(s)] { return d }
        let wasUp = keyboardUp
        if wasUp { field.resignFirstResponder(); for _ in 0..<40 where keyboardUp { await pause(50) }; await pause(150) }
        let vc = make(s, asExtension: true)
        view.bringSubviewToFront(vc.view)
        await pause(500)
        let p = picture(vc.view)
        save(p.image, "fresh-" + key(s))
        discard(vc)
        fresh[key(s)] = p.data
        say("fresh \(key(s)) colours \(colours(p.data))")
        if wasUp { field.becomeFirstResponder(); for _ in 0..<40 where !keyboardUp { await pause(50) }; await pause(150) }
        return p.data
    }

    /// After a step, while the view is shown: the page was laid out for the view's bounds, and its own reader agrees (§3 tests 4 and 6).
    private func checkSizes(_ label: String) -> Bool {
        guard let stand, shown, size.width > 0, size.height > 0 else { return true }
        checks += 1
        let laid = stand.visibility.laidOutView
        var ok = !fourfoldPageSizeDiffers(laid, size)
        var why = ok ? "" : "laid out for \(laid), view is \(size) (bottom inset given \(stand.visibility.laidOutBottomInset))"
        if ok, let last = FourfoldPageSizeRecorder.passes.last {
            if fourfoldPageSizeDiffers(last.sizing.view, size) || fourfoldPageSizeDiffers(last.pageGeo, size) || last.sizing != fourfoldPageSizing(view: last.sizing.view, bottomInset: last.sizing.bottomInset, compactMode: .off) {
                ok = false; why = "the page's last pass had view \(last.sizing.view), its own reader \(last.pageGeo), render \(last.sizing.fit.renderSize) × \(last.sizing.fit.scale); view is \(size)"
            }
        }
        if !ok { say("FAIL size \(label): \(why)") }
        return ok
    }
    private func comparePicture(_ label: String) async -> Bool {
        guard let stand else { return false }
        let want = await freshPicture(size)
        view.bringSubviewToFront(stand.view)
        await pause(250)
        var got = picture(stand.view)
        var d = difference(got.data, want, width: Int(size.width))
        if d.count != 0 { await pause(600); got = picture(stand.view); d = difference(got.data, want, width: Int(size.width)) }   // a second look: something may still have been settling
        if d.count != 0 {
            say("FAIL picture \(label): \(d.count) pixels differ from a fresh \(key(size)), in \(d.box)")
            if saved < 8 { saved += 1; save(got.image, "fail-\(saved)-" + key(size)) }
            return false
        }
        return true
    }

    /// One sequence: the steps, a size check after each, and at the end the picture against a fresh one at the last size.
    private func sequence(_ name: String, start: CGSize, asExtension: Bool, attachAtStart: Bool = true, steps: [Step]) async -> Bool {
        if let old = stand { discard(old) }
        FourfoldPageSizeRecorder.passes.removeAll()
        size = start; shown = attachAtStart; removed = !attachAtStart; covered = false
        stand = make(start, asExtension: asExtension, attach: attachAtStart)
        await pause(250)
        var ok = checkSizes(name + " at the start")
        for (i, s) in steps.enumerated() {
            await apply(s)
            if FourfoldPageSizeRecorder.passes.count > 400 { FourfoldPageSizeRecorder.passes.removeFirst(300) }
            if !checkSizes("\(name) after step \(i + 1) (\(s))") { ok = false }
        }
        if !shown { await apply(.show); if !checkSizes(name + " after the last show") { ok = false } }
        if !(await comparePicture(name)) { ok = false }
        if !ok { fails += 1; say("SEQUENCE FAILED \(name): start \(key(start)) \(asExtension ? "extension" : "app") steps [\(steps.map { "\($0)" }.joined(separator: ", "))]") }
        return ok
    }

    private struct RNG { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) }
        mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) } }
    private func randomSteps(seed: UInt64) -> (start: CGSize, asExtension: Bool, attach: Bool, steps: [Step]) {
        var r = RNG(s: seed &* 0x2545F4914F6CDD1D &+ 1)
        let pal = Self.palette
        let startKind = r.below(8)
        let start = startKind == 0 ? CGSize.zero : pal[r.below(pal.count)]
        var steps: [Step] = []
        for _ in 0..<(5 + r.below(8)) {
            switch r.below(12) {
            case 0, 1, 2, 3: steps.append(.resize(pal[r.below(pal.count)]))
            case 4: steps.append(.rotate)
            case 5: steps.append(.hide(remove: true))
            case 6: steps.append(.hide(remove: false))
            case 7, 8: steps.append(.show)
            case 9: steps.append(.keyboardUp)
            case 10: steps.append(.keyboardDown)
            default: steps.append(.resize(.zero))
            }
        }
        steps.append(.resize(pal[r.below(pal.count)]))   // always end at a real size
        return (start, r.below(3) != 0, r.below(5) != 0, steps)
    }

    private func run() async {
        FourfoldPageSizeRecorder.on = true
        UIView.setAnimationsEnabled(false)
        let args = CommandLine.arguments
        let count = args.first { $0.hasPrefix("--page-height-test=") }.flatMap { Int($0.dropFirst("--page-height-test=".count)) } ?? 500
        let only = args.first { $0.hasPrefix("--page-height-seed=") }.flatMap { UInt64($0.dropFirst("--page-height-seed=".count)) }
        say("START window \(view.window?.bounds.size ?? .zero) stage \(view.bounds.size) reduceMotion \(UIAccessibility.isReduceMotionEnabled) crossFade \(UIAccessibility.prefersCrossFadeTransitions)")
        await pause(800)
        // is there an on-screen keyboard at all? (a simulator with a hardware keyboard connected shows none: then the keyboard tests prove nothing)
        field.becomeFirstResponder(); for _ in 0..<60 where !keyboardUp { await pause(50) }
        say("KEYBOARD \(keyboardUp ? "shown, height \(Int(keyboardHeight))" : "NOT SHOWN")")
        if !keyboardUp { fails += 1 }
        field.resignFirstResponder(); for _ in 0..<40 where keyboardUp { await pause(50) }; await pause(200)

        let L = Self.landscape, P = Self.portrait
        if let script = args.first(where: { $0.hasPrefix("--page-height-steps=") })?.dropFirst("--page-height-steps=".count) {
            // one hand-written sequence, to narrow a failure down: "<W>x<H>,<step>,…" with steps WxH · rot · hideR · hideC · show · kbU · kbD (a leading "app," embeds as the app does)
            func size(_ t: Substring) -> CGSize? { let p = t.split(separator: "x").compactMap { Double($0) }; return p.count == 2 ? CGSize(width: p[0], height: p[1]) : nil }
            var toks = script.split(separator: ",")[...]
            let ext = toks.first != "app"; if !ext { toks = toks.dropFirst() }
            let attach = toks.first != "out"; if !attach { toks = toks.dropFirst() }   // "out": made outside the window, shown by a later `show`
            let start = toks.first.flatMap(size) ?? L
            let steps: [Step] = toks.dropFirst().compactMap { t in
                switch t { case "rot": return .rotate; case "hideR": return .hide(remove: true); case "hideC": return .hide(remove: false); case "show": return .show; case "kbU": return .keyboardUp; case "kbD": return .keyboardDown
                default: return size(t).map { .resize($0) } }
            }
            _ = await sequence("steps \(script)", start: start, asExtension: ext, attachAtStart: attach, steps: steps)
        } else if let seed = only {
            let q = randomSteps(seed: seed)
            say("seed \(seed): start \(key(q.start)) \(q.asExtension ? "extension" : "app") \(q.attach ? "in the window" : "out of the window") steps [\(q.steps.map { "\($0)" }.joined(separator: ", "))]")
            _ = await sequence("seed \(seed)", start: q.start, asExtension: q.asExtension, attachAtStart: q.attach, steps: q.steps)
        } else {
            for ext in [true, false] {
                let who = ext ? "extension" : "app"
                // §3.1 / §3.2: created squashed, at nothing, small, or in portrait; then given the landscape reference
                for (n, s) in [("1 from 1190x330", CGSize(width: 1190, height: 330)), ("2 from 0x0", .zero), ("2 from 600x400", CGSize(width: 600, height: 400)), ("2 from portrait", P)] {
                    _ = await sequence("test \(n) (\(who))", start: s, asExtension: ext, steps: [.resize(L)])
                }
                _ = await sequence("test 2 landscape to portrait (\(who))", start: L, asExtension: ext, steps: [.resize(P)])
                // §3.3: the resize arrives while the view is off screen, then it is shown
                for remove in [true, false] {
                    _ = await sequence("test 3 resized while \(remove ? "removed" : "covered") (\(who))", start: CGSize(width: 1190, height: 330), asExtension: ext, steps: [.hide(remove: remove), .resize(L), .show])
                    _ = await sequence("test 3 portrait to landscape while \(remove ? "removed" : "covered") (\(who))", start: P, asExtension: ext, steps: [.hide(remove: remove), .resize(L), .show])
                }
                _ = await sequence("test 3 created out of the window (\(who))", start: CGSize(width: 1190, height: 330), asExtension: ext, attachAtStart: false, steps: [.resize(L), .show])
                // §3.4: the keyboard — on screen, shown while off screen, hidden while off screen
                for size in [L, P] {
                    let o = size == L ? "landscape" : "portrait"
                    _ = await sequence("test 4 keyboard up, \(o) (\(who))", start: size, asExtension: ext, steps: [.keyboardUp])
                    _ = await sequence("test 4 keyboard up and down, \(o) (\(who))", start: size, asExtension: ext, steps: [.keyboardUp, .keyboardDown])
                    for remove in [true, false] {
                        let h = remove ? "removed" : "covered"
                        _ = await sequence("test 4 keyboard shown while \(h), \(o) (\(who))", start: size, asExtension: ext, steps: [.hide(remove: remove), .keyboardUp, .show])
                        _ = await sequence("test 4 keyboard shown while \(h) then put away, \(o) (\(who))", start: size, asExtension: ext, steps: [.hide(remove: remove), .keyboardUp, .show, .keyboardDown])
                        _ = await sequence("test 4 keyboard hidden while \(h), \(o) (\(who))", start: size, asExtension: ext, steps: [.keyboardUp, .hide(remove: remove), .keyboardDown, .show])
                        _ = await sequence("test 4 created under the keyboard out of the window, \(o) (\(who))", start: size, asExtension: ext, attachAtStart: false, steps: [.keyboardUp, .show, .keyboardDown])
                    }
                    await apply(.keyboardDown)
                }
            }
            say("FIXED done: \(fails) failed")
            // §3.5: random sequences
            var randomFails = 0
            for seed in 1...UInt64(max(1, count)) where count > 0 {
                let q = randomSteps(seed: seed)
                if !(await sequence("seed \(seed)", start: q.start, asExtension: q.asExtension, attachAtStart: q.attach, steps: q.steps)) { randomFails += 1 }
                if seed % 25 == 0 { say("random \(seed)/\(count), \(randomFails) failed") }
            }
            say("RANDOM done: \(count) sequences, \(randomFails) failed")
        }
        await apply(.keyboardDown)
        say("DONE checks \(checks) failed \(fails)")
    }
}
#endif
