//  LockModePainter.swift
//  LANE LOCK ferry (2026-10-21, §4 / §5): the lock card (what a lane card becomes while lock mode is on), the padlock button's touch, the snap ring, and the badge on a locked lane's tab row.
//
//  SwiftUI-only on purpose (GridUI seam rule). Every decision is pure and lives in EuclideousLock.swift: the grid, the count-down, the status words, the summary tags, every frame (`euclideousLockCardLayout`,
//  `EuclideousLockBadge`). This file only draws and wires a finger to them. Every sub-view is built by its own small function that returns an `AnyView` — the extension's 1 MB main-thread stack is nearly full
//  in a DEBUG build (Docs/claude-playbook.md), so the page's construction chain must only ever hold an 8-byte value per leaf.

import SwiftUI

enum EuclideousLockPalette {
    static let ink = Color(hex: 0x0D0F14)
    static let text = Color(hex: 0xF2F4F7)
    static let mute = Color(hex: 0x8A909A)
    static let soft = Color(hex: 0xAAB0BA)
    static let plate = Color(hex: 0x2A2D34)
    static let border = Color(hex: 0x3A3E47)
    static let heldFill = Color(hex: 0xDFE3EA)
    static let ground = Color(hex: 0x1B1D23)
    static let well = Color(hex: 0x22252C)
}

/// A button that tells a tap from a hold the way the SOLO button does (the solo ferry's pure `EuclideousSoloPress`, 300 ms = `EuclideousRingPress.holdSeconds`): release before 300 ms is a TAP; at 300 ms `onHold` fires
/// AT ONCE (7.2: "the capture happens at 300 ms, not on release") and the held look shows until the finger lifts; a lift after a hold does nothing more. A slide-off never cancels; a touch the system cancels, or a
/// button that goes away mid-touch, ends quietly. VoiceOver's activation is a tap; "Lock what's playing" is a custom action.
struct EuclideousLockPressable: View {
    let label: String
    let value: String
    let hint: String
    let holdActionName: String
    var extraTapName: String? = nil   // the badge's spec'd custom action "Unlock" (the default activation is the same tap)
    let content: (_ heldLook: Bool) -> AnyView
    let onTap: () -> Void
    let onHold: () -> Void

    @State private var press = EuclideousSoloPress()
    @State private var heldLook = false
    @State private var holdTask: Task<Void, Never>? = nil
    @GestureState private var touching = false

    private func now() -> Double { ProcessInfo.processInfo.systemUptime }

    var body: some View {
        content(heldLook)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($touching) { _, t, _ in t = true }
                    .onChanged { _ in
                        guard !press.down else { return }
                        press.touchDown(at: now())
                        holdTask = Task { @MainActor in
                            try? await Task.sleep(nanoseconds: UInt64(EuclideousRingPress.holdSeconds * 1_000_000_000))
                            guard !Task.isCancelled, press.down else { return }
                            press.holdTimerFired()
                            heldLook = press.showsHeldLook
                            onHold()
                        }
                    }
                    .onEnded { _ in finish(cancelled: false) }
            )
            .onChange(of: touching) { t in
                guard !t else { return }
                Task { @MainActor in if press.down { finish(cancelled: true) } }
            }
            .onDisappear { if press.down { finish(cancelled: true) } }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityValue(value)
            .accessibilityHint(hint)
            .accessibilityAddTraits(.isButton)
            .ringToggleTrait()
            .accessibilityAction { onTap() }
            .modifier(EuclideousOptionalNamedAction(name: extraTapName, action: onTap))
            .accessibilityAction(named: Text(holdActionName)) { onHold() }   // (`accessibilityActions { }` is iOS 16; the named form is iOS 13 — the app deploys to iOS 15)
    }

    private func finish(cancelled: Bool) {
        holdTask?.cancel(); holdTask = nil
        let r = cancelled ? press.touchCancelled() : press.touchEnded(at: now())
        heldLook = false
        if !cancelled, case .ended(let isTap) = r, isTap { onTap() }
    }
}

/// 5.5 — the card's edge rings once when a lock snaps back or captures: a 2 pt lane100 inner ring, 100 % to 0 over 600 ms (random mode 7.3's ring). Reduce Motion: the same ring, shown without the fade, for the same time.
struct EuclideousLockRing: View {
    let start: Date?
    let accent: Color
    let radius: CGFloat
    let reduceMotion: Bool
    /// BUG HUNT 2026-12-12: the ring's start that has finished its 600 ms. The timeline used to run at 30 fps for ever after a lane's first
    /// snap (drawing nothing); it now pauses once the ring is over and wakes again only for a new `start`.
    @State private var finished: Date? = nil
    var body: some View {
        if let start {
            TimelineView(.animation(minimumInterval: euclideousAnimInterval(1.0 / 30.0, reduceMotion: reduceMotion), paused: finished == start)) { tl in
                let t = tl.date.timeIntervalSince(start)
                if t >= 0 && t < 0.6 {
                    RoundedRectangle(cornerRadius: radius).strokeBorder(accent, lineWidth: 2)
                        .opacity(reduceMotion ? 1 : 1 - t / 0.6)
                } else { Color.clear }
            }
            .allowsHitTesting(false)
            .task(id: start) {
                let left = 0.7 - Date().timeIntervalSince(start)
                if left > 0 { try? await Task.sleep(nanoseconds: UInt64(left * 1_000_000_000)) }
                if !Task.isCancelled { finished = start }
            }
        }
    }
}

/// The lock card (4.1–4.9). `line` is the lane as it is playing now; `lock` is its saved lock. Unlocked, the summary shows what is playing (and what a tap would lock); locked, it shows L.
struct EuclideousLockCardView: View {
    let lane: Int
    let size: CGSize
    let accent: Color
    let line: EuclidLine
    let lock: EuclideousLaneLock
    let autoRate: ArpRate
    let held: Bool
    let running: Bool
    let tempo: Double
    let barBeats: Double
    let beatAt: (Date) -> Double
    let ringStart: Date?
    let reduceMotion: Bool
    let onTap: () -> Void
    let onHold: () -> Void
    let onGrid: (EuclideousLockGrid) -> Void

    typealias P = EuclideousLockPalette
    private var layout: EuclideousLockCardLayout { euclideousLockCardLayout(size: size) }
    private var locked: Bool { lock.isLocked }
    private var grid: EuclideousLockGrid { lock.gridResolved }
    private var deviated: Bool { locked && lock.state.map { euclideousLockDeviated(line: line, from: $0) } == true }

    private func place(_ r: CGRect, _ v: AnyView) -> AnyView { AnyView(v.frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)) }

    var body: some View {
        let L = layout
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12).fill(P.ground)
            RoundedRectangle(cornerRadius: 12).strokeBorder(accent.opacity(locked ? 1 : 0.45), lineWidth: 1)
            place(L.numberCircle, numberCircle())
            place(L.titleRow, title())
            place(L.statusRow, status())
            place(L.padlock, padlock())
            summaryRows(L)
            place(L.snapBackLabel, label("SNAP BACK", color: P.mute, size: 8.5, tracking: 0.85, alignment: .leading))
            selector(L)
            place(L.ruleLine, label(grid.ruleLine, color: locked ? P.text : P.mute, size: 9, tracking: 0.72, alignment: .center))
            place(L.gridTicks, ticks())
            if L.hintFits { place(L.hint, label("TAP TO LOCK OR UNLOCK · HOLD TO LOCK WHAT'S PLAYING", color: P.mute, size: 8, tracking: 0.64, alignment: .center)) }
            EuclideousLockRing(start: ringStart, accent: accent, radius: 12, reduceMotion: reduceMotion)
        }
        .frame(width: size.width, height: size.height)
    }

    private func label(_ s: String, color: Color, size: CGFloat, tracking: CGFloat, alignment: Alignment) -> AnyView {
        AnyView(Text(s).font(.system(size: size, weight: .heavy)).tracking(tracking).foregroundColor(color)
            .lineLimit(1).truncationMode(.tail).frame(maxWidth: .infinity, alignment: alignment))
    }

    // MARK: 4.2 top row
    private func numberCircle() -> AnyView {
        AnyView(Circle().fill(accent).overlay(Text("\(lane + 1)").font(.system(size: 12, weight: .heavy)).foregroundColor(P.ink)))
    }
    private func title() -> AnyView {
        AnyView(Text("LANE \(lane + 1)").font(.system(size: 11, weight: .heavy)).tracking(1.1).foregroundColor(P.text).lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading))
    }
    private func status() -> AnyView {
        let color: Color = locked ? accent : P.mute
        func text(_ at: Date?) -> AnyView {
            let countdown: EuclideousLockCountdown? = deviated
                ? euclideousLockCountdown(grid: grid, beat: running ? beatAt(at ?? Date()) : 0, barBeats: barBeats, marginBeats: EuclideousLockMargin.beats(tempo: tempo), held: held)
                : nil
            let s = euclideousLockStatusText(locked: locked, deviated: deviated, grid: grid, countdown: running || held ? countdown : nil)
            return AnyView(Text(s).font(.system(size: 9, weight: .heavy)).tracking(0.9).foregroundColor(color).lineLimit(1).truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .trailing))
        }
        if deviated && running {
            return AnyView(TimelineView(.periodic(from: Date(), by: 0.1)) { tl in text(tl.date) })
        }
        return text(nil)
    }

    // MARK: 4.3 the padlock
    private func padlock() -> AnyView {
        let word = locked ? "Locked" : "Unlocked"
        return AnyView(EuclideousLockPressable(label: "Lock lane \(lane + 1)", value: word.lowercased(), hint: "Double-tap to lock or unlock", holdActionName: "Lock what's playing",
                                               content: { heldLook in padlockFace(heldLook) }, onTap: onTap, onHold: onHold))
    }
    private func padlockFace(_ heldLook: Bool) -> AnyView {
        let fill: Color = heldLook ? P.heldFill : (locked ? accent : P.plate)
        let dark = heldLook || locked
        let glyphColor: Color = dark ? P.ink : P.soft
        return AnyView(
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(fill)
                if !dark { RoundedRectangle(cornerRadius: 14).inset(by: 0.5).stroke(P.border, lineWidth: 1) }
                Image(systemName: dark ? "lock.fill" : "lock.open").font(.system(size: 30)).foregroundColor(glyphColor)
                Text(locked ? "LOCKED" : "LOCK").font(.system(size: 9, weight: .heavy)).tracking(0.9).foregroundColor(glyphColor)
                    .position(x: 44, y: 88 - 14)
            }
            .frame(width: 88, height: 88)
            .transaction { $0.animation = nil }
        )
    }

    // MARK: 4.4 what the lock holds
    private func summaryRows(_ L: EuclideousLockCardLayout) -> AnyView {
        let fields: LaneLockFields = (locked ? lock.state : nil) ?? LaneLockFields(line: line)
        let changed: Set<EuclideousLockTab> = (locked && lock.state != nil)
            ? euclideousLockChangedTabs(euclideousLockChangedControls(from: lock.state!, to: line)) : []
        let values = [euclideousLockRhythmTag(fields, autoRate: autoRate), euclideousLockRiffTag(fields, base: line), euclideousLockNotesTag(fields, base: line)]
        let names = ["RHYTHM", "RIFF", "NOTES"]
        let tabs: [EuclideousLockTab] = [.rhythm, .riff, .notes]
        return AnyView(ZStack(alignment: .topLeading) {
            ForEach(0..<3, id: \.self) { i in
                summaryRow(L, i, name: names[i], value: values[i], dot: changed.contains(tabs[i]))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(euclideousLockSummaryAccessibility(lane: lane, locked: locked, fields: fields, base: line)))
    }
    private func summaryRow(_ L: EuclideousLockCardLayout, _ i: Int, name: String, value: String, dot: Bool) -> AnyView {
        let label = L.summaryLabel(i), v = L.summaryValue(i)
        return AnyView(ZStack(alignment: .topLeading) {
            HStack(spacing: 6) {
                Text(name).font(.system(size: 8.5, weight: .heavy)).tracking(0.85).foregroundColor(P.mute).lineLimit(1)
                if dot { Circle().fill(accent).frame(width: 6, height: 6) }
            }
            .frame(width: label.width, height: label.height, alignment: .leading).position(x: label.midX, y: label.midY)
            Text(value).font(.system(size: 10, weight: .heavy)).tracking(0.6).foregroundColor(locked ? P.text : P.mute)
                .lineLimit(1).truncationMode(.tail)
                .frame(width: v.width, height: v.height, alignment: .leading).position(x: v.midX, y: v.midY)
        })
    }

    // MARK: 4.6 the grid selector
    private func selector(_ L: EuclideousLockCardLayout) -> AnyView {
        AnyView(ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 8).fill(P.well)
                .frame(width: L.selector.width, height: L.selector.height).position(x: L.selector.midX, y: L.selector.midY)
            ForEach(0..<6, id: \.self) { i in segment(L, i) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Snap back grid")
        .accessibilityValue(grid.accessibilityValue)
        .accessibilityAdjustableAction { dir in
            let all = EuclideousLockGrid.allCases
            let at = all.firstIndex(of: grid) ?? 1
            let to = dir == .increment ? min(all.count - 1, at + 1) : max(0, at - 1)
            if to != at { onGrid(all[to]) }
        })
    }
    private func segment(_ L: EuclideousLockCardLayout, _ i: Int) -> AnyView {
        let g = EuclideousLockGrid.allCases[i]
        let on = g == grid
        let seg = L.segment(i), touch = L.segmentTouch(i)
        return AnyView(ZStack {
            if on { RoundedRectangle(cornerRadius: 6).fill(P.heldFill).frame(width: seg.width, height: seg.height).position(x: seg.midX, y: seg.midY) }
            Text(g.segmentLabel).font(.system(size: 10, weight: .heavy)).tracking(0.8).foregroundColor(on ? P.ink : P.soft)
                .lineLimit(1).frame(width: seg.width, height: seg.height).position(x: seg.midX, y: seg.midY)
            Color.clear.contentShape(Rectangle()).frame(width: touch.width, height: touch.height).position(x: touch.midX, y: touch.midY)
                .onTapGesture { onGrid(g) }
        })
    }

    // MARK: 4.7 the grid ticks
    private func ticks() -> AnyView {
        guard running else { return AnyView(Color.clear) }
        func dots(_ at: Date) -> AnyView {
            let t = euclideousLockTicks(grid: grid, beat: beatAt(at), barBeats: barBeats)
            return AnyView(HStack(spacing: 3) {
                ForEach(0..<t.count, id: \.self) { i in Circle().fill(t[i] ? accent : P.border).frame(width: 4, height: 4) }
            }.frame(maxWidth: .infinity))
        }
        return AnyView(TimelineView(.periodic(from: Date(), by: 0.25)) { tl in dots(tl.date) })
    }
}

// MARK: - 5.4 the outline of a control that differs from L

/// A 1.5 pt dashed lane100 frame (dash 4, gap 3), 3 pt outside the control, radius 10 — drawn on a control of the tab now showing whose value differs from the lane's locked state. Visual only: it never blocks a touch.
struct EuclideousLockOutline: ViewModifier {
    let on: Bool
    let accent: Color
    var radius: CGFloat = 10
    func body(content: Content) -> some View {
        content.overlay {
            if on {
                RoundedRectangle(cornerRadius: radius)
                    .stroke(accent, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                    .padding(-3)
                    .allowsHitTesting(false)
            }
        }
    }
}
extension View {
    func lockOutline(_ on: Bool, accent: Color, radius: CGFloat = 10) -> some View { modifier(EuclideousLockOutline(on: on, accent: accent, radius: radius)) }
}

// MARK: - 6.2 / 6.9 held fingers and momentary buttons

/// The app, or the host that shows the plug-in, stops being the one in front, and is it again (`EuclideousFrontWatch` has the rule and the reason). Heard here from the system, not by the views: the page's own word for it (`fourfoldViewAppeared`) reaches
/// a control too late in the app, and in a host only once the host is in the background.
final class EuclideousFront {
    static let shared = EuclideousFront()
    private var watch = EuclideousFrontWatch()
    private init() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: nil) { [weak self] _ in self?.watch.leaves(at: Self.now()) }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: nil) { [weak self] _ in self?.watch.isBack() }
    }
    private static func now() -> Double { ProcessInfo.processInfo.systemUptime }
    func mark(waits: Bool) -> Int { watch.mark(at: Self.now(), waits: waits) }
    func hears(_ mark: Int) -> Bool { watch.hears(mark) }
    /// For a control of the system's, whose touches nobody else sees.
    var leaving: Bool { watch.isLeaving(at: Self.now()) }
}

/// EVERY drag of the page that takes a value from where the finger is, or holds something while it is down: a slider, a painted grid, a rank heard alone, a value that keeps stepping. A plain `DragGesture` is not enough for those, because the SYSTEM can take a
/// touch away (another app comes forward, a call, a gesture of the host's), and then:
///  · SwiftUI never calls `onEnded`. `@GestureState` does go back, so the end is read from there as well, from the page going off screen, and from the control itself going away. `onEnd` comes once per touch: with the lift, or with nil when there was
///    none (no tap, then; Paul 2026-12-23: "at least two cells lit but only one is sounding"). What a drag keeps for itself has to be let go there, or the next drag goes on from the lost one.
///  · it tells the drag of one more move that isn't one. That is not passed on (`EuclideousFront`).
/// It stands exactly where the plain gesture would, so a double tap added before or after keeps its turn. (Tests: `FourfoldHeldCellUITests`; `HeldDragTests` finds a new plain one in the sources.)
struct EuclideousHoldDrag: ViewModifier {
    var on = true
    var minimum: CGFloat = 0      // how far the finger moves before the drag begins
    var space: CoordinateSpace = .local
    let onChanged: (DragGesture.Value) -> Void
    let onEnd: (DragGesture.Value?) -> Void
    @State private var landed: Date? = nil      // nil = no finger down
    @GestureState private var touching: Int? = nil      // a finger is down, and its mark (`EuclideousFrontWatch`)
    @Environment(\.fourfoldViewAppeared) private var onScreen
    func body(content: Content) -> some View {
        let front = EuclideousFront.shared, waits = minimum > 0      // (made with the view: it has to have heard that the app is leaving before the first drag of all)
        content
            .gesture(on ? DragGesture(minimumDistance: minimum, coordinateSpace: space)
                .updating($touching) { _, mark, _ in if mark == nil { mark = front.mark(waits: waits) } }
                .onChanged { v in
                    guard front.hears(touching ?? front.mark(waits: waits)) else { return }
                    if landed == nil { landed = Date() }; onChanged(v)
                }
                .onEnded { v in if landed != nil { landed = nil; onEnd(v) } } : nil)
            .onChange(of: touching) { live in
                guard live == nil, let touch = landed else { return }
                Task { @MainActor in if landed == touch { landed = nil; onEnd(nil) } }      // a turn later, so a real lift has been dealt with first
            }
            .onChange(of: onScreen) { on in if !on, landed != nil { landed = nil; onEnd(nil) } }
            .onDisappear { if landed != nil { landed = nil; onEnd(nil) } }      // the control went from under the finger: another tab, another lane mode
    }
}

/// For a control that acts on a TAP: an unlocked lane (or a locked one on a bar grid) gets exactly `.onTapGesture` as before — with a finger counted while locked (6.2) — and a lane locked on the BEAT grid gets the
/// action at TOUCH-DOWN instead (6.9), so a tap is momentary: it sounds from the touch until the first beat after the lift. Lock and unlock never happen under a finger the page is counting (the count is reset by the VC).
struct EuclideousLaneTap: ViewModifier {
    let locked: Bool
    let momentary: Bool
    let onTouch: (Bool) -> Void
    let action: () -> Void
    var tapMaxSeconds: Double? = nil   // STACK grid: when set, a press HELD longer than this does NOT fire `action` — a hold must not toggle a cell; a quick tap still does (the lock snap-back `onTouch` fires either way). nil = the old behaviour, so every other caller is unchanged.
    var onHold: ((Bool) -> Void)? = nil   // STACK grid (2026-11-13, Paul): fires (true) the INSTANT the finger lands — no waiting out `tapMaxSeconds` — so the audition lights + sounds immediately; fires (false) on release. Whether the press was a tap or a hold is judged on release (by elapsed time), not on touch.
    @State private var down = false
    @State private var downAt = Date()
    /// On while the touch lives. SwiftUI puts it back however the touch ends, also when the SYSTEM takes it away (a system gesture, an alert, a host panel), which `onEnded` never hears of. Paul 2026-12-23: a STACK cell whose lift was lost stayed
    /// auditioned — the lane's only note, with its other cells lit and silent — until another cell was pressed.
    @GestureState private var touching = false
    @Environment(\.fourfoldViewAppeared) private var onScreen
    private func landed() { down = true; downAt = Date(); onTouch(true) }
    /// The finger has gone and was not a tap: let go of everything it held. Does nothing once the lift has been dealt with.
    private func letGo() {
        guard down else { return }
        down = false
        if !momentary, tapMaxSeconds != nil { onHold?(false) }
        onTouch(false)
    }
    /// The touch is over. A real lift has reached `onEnded` by the time this runs; if not, the system took the finger. Only the touch that ended is let go: another may have landed since.
    private func over(_ live: Bool) {
        guard !live else { return }
        let touch = downAt
        Task { @MainActor in if downAt == touch { letGo() } }
    }
    func body(content: Content) -> some View {
        if momentary {
            content
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($touching) { _, t, _ in t = true }
                    .onChanged { _ in if !down { landed(); action() } }
                    .onEnded { _ in letGo() })
                .onChange(of: touching) { over($0) }
                .onChange(of: onScreen) { on in if !on { letGo() } }
                .onDisappear { letGo() }
        } else if let maxS = tapMaxSeconds {
            // STACK grid (2026-11-13, Paul): the HOLD is engaged the INSTANT the finger lands — `onHold?(true)` on touch-down, so the audition lights + sounds with no wait. Whether it was a TAP or a HOLD is decided on RELEASE, not on touch: released before `maxS` with the finger not slid off ⇒ a tap ⇒ `action` runs (the toggle); held past `maxS` (or slid) ⇒ no toggle. `onHold?(false)` always fires on release so the audition is torn down either way; `onTouch` still marks a locked lane "held" for the whole press.
            content
                .gesture(DragGesture(minimumDistance: 0)
                    .updating($touching) { _, t, _ in t = true }
                    .onChanged { _ in if !down { landed(); onHold?(true) } }
                    .onEnded { v in
                        guard down else { return }
                        down = false; onTouch(false)
                        // the edit BEFORE the audition's release (2026-12-22): the release waits for the edit to reach the engine (`FourfoldAudioUnit.setEuclideousNotesAuditionLive`)
                        if Date().timeIntervalSince(downAt) < maxS, abs(v.translation.width) < 12, abs(v.translation.height) < 12 { action() }
                        onHold?(false)
                    })
                .onChange(of: touching) { over($0) }
                .onChange(of: onScreen) { on in if !on { letGo() } }
                .onDisappear { letGo() }
        } else if locked {
            content
                .onTapGesture(perform: action)
                .simultaneousGesture(DragGesture(minimumDistance: 0)
                    .updating($touching) { _, t, _ in t = true }
                    .onChanged { _ in if !down { landed() } }
                    .onEnded { _ in letGo() })
                .onChange(of: touching) { over($0) }
                .onChange(of: onScreen) { on in if !on { letGo() } }
                .onDisappear { letGo() }
        } else {
            content.onTapGesture(perform: action)
        }
    }
}

// MARK: - 5.1 / 5.2 the badge on a locked lane's top row (TAB STRIP 2026-10-29: it used to end the card's tab row)

/// The padlock badge: 34 × 34 in the card's top row, before the SOLO tile (`EuclideousLockBadge`), a 44-tall touch target centred on it. Tap unlocks (7.3), a hold locks what's playing (7.2). At L it is a quiet outline; while the lane has moved it counts
/// down to the line it will snap back on — a number of bars, then, in the last bar (and on the BEAT grid), one dot per beat left (more than 4: the number). It never dims.
struct EuclideousLockBadgeView: View {
    let lane: Int
    let accent: Color
    let deviated: Bool
    let grid: EuclideousLockGrid
    let held: Bool
    let running: Bool
    let tempo: Double
    let barBeats: Double
    let beatAt: (Date) -> Double
    let onTap: () -> Void
    let onHold: () -> Void
    typealias P = EuclideousLockPalette

    private func countdown(_ at: Date?) -> EuclideousLockCountdown? {
        guard deviated else { return nil }
        if held { return .held }
        guard running else { return nil }
        return euclideousLockCountdown(grid: grid, beat: beatAt(at ?? Date()), barBeats: barBeats, marginBeats: EuclideousLockMargin.beats(tempo: tempo), held: false)
    }
    private func spoken(_ c: EuclideousLockCountdown?) -> String {
        guard deviated, let c else { return deviated ? "back on the next line" : "at its locked state" }
        switch c {
        case .held: return "back after you let go"
        case .bars(let n): return "back in \(n) bars"
        case .beats: return grid == .beat ? "back on the next beat" : "back this bar"
        }
    }
    private func face(_ heldLook: Bool, _ c: EuclideousLockCountdown?) -> AnyView {
        let fill: Color = heldLook ? P.heldFill : (deviated ? accent.lane(.wash, dark: 0.2) : Color.clear)
        let stroke: Color = deviated || heldLook ? accent : accent.lane(.ink, dark: 0.6)
        return AnyView(
            ZStack {
                RoundedRectangle(cornerRadius: 8).fill(fill)
                if !heldLook { RoundedRectangle(cornerRadius: 8).inset(by: 0.5).stroke(stroke, lineWidth: 1) }
                VStack(spacing: 2) {
                    Image(systemName: "lock.fill").font(.system(size: deviated ? 12 : 14)).foregroundColor(heldLook ? P.ink : accent)
                    if deviated, !heldLook, let c { indicator(c) }
                }
            }
            .frame(width: 34, height: 34)
            .transaction { $0.animation = nil }
        )
    }
    private func indicator(_ c: EuclideousLockCountdown) -> AnyView {
        switch c {
        case .held: return AnyView(EmptyView())
        case .bars(let n): return AnyView(Text("\(n)").font(.system(size: 9, weight: .heavy)).foregroundColor(P.text).lineLimit(1))
        case .beats(let m):
            if m > 4 { return AnyView(Text("\(m)").font(.system(size: 9, weight: .heavy)).foregroundColor(P.text).lineLimit(1)) }
            return AnyView(HStack(spacing: 2) { ForEach(0..<m, id: \.self) { _ in Circle().fill(accent).frame(width: 3, height: 3) } }.frame(height: 9))
        }
    }
    private func pressable(_ c: EuclideousLockCountdown?) -> AnyView {
        AnyView(EuclideousLockPressable(label: "Lane \(lane + 1) locked", value: spoken(c), hint: "Double-tap to unlock", holdActionName: "Lock what's playing", extraTapName: "Unlock",
                                        content: { heldLook in AnyView(face(heldLook, c).frame(width: 34, height: 44)) }, onTap: onTap, onHold: onHold))   // the 34 × 44 target the badge's spec names: the gesture's shape is the content's, so the content is the target
    }
    var body: some View {
        Group {
            if deviated && running && !held {
                TimelineView(.periodic(from: Date(), by: 0.1)) { tl in pressable(countdown(tl.date)) }
            } else {
                pressable(countdown(nil))
            }
        }
        .frame(width: 34, height: 44)
    }
}

/// One VoiceOver action, named, present only when `name` is non-nil (the iOS 13 form of what `accessibilityActions { if let … }` did on iOS 16).
struct EuclideousOptionalNamedAction: ViewModifier {
    let name: String?
    let action: () -> Void
    func body(content: Content) -> some View {
        if let name { content.accessibilityAction(named: Text(name), action) } else { content }
    }
}
