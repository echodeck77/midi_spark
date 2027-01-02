//  FourfoldRootView.swift
//  FOURFOLD Step 2 (2026-10-23, Docs/standalone-plan.md): the Fourfold root view — the Fourfold half of the 8x8 host (`DiagView`, AudioUnitViewController.swift) ported into its own view, so the Fourfold targets need no 8x8 workbench.
//
//  What it is: the owner of the live mirrors of the document's Fourfold fields (`euclideous*`), the 50-deep Fourfold undo, the lane-lock bookkeeping, the 4 Hz resync / 30 Hz poll, presets, and the ~60 closures the
//  page calls; every edit ends in `au.editDocument` + `publish()`. The undo / lock / page-call / poll code below is COPIED from DiagView verbatim (only `buildPublishScene()` → `publish()` and the 8x8-only lines dropped),
//  so Fourfold behaves exactly as the page does inside 8x8 State today. Copy-and-prune, not shared, by decision (plan: "Host glue"); 8x8 State keeps its own copy until Paul says otherwise.
//
//  `publish()` replaces `buildPublishScene()`: `FourfoldCompose` (pure; `FourfoldComposeTests` prove it equals the 8x8 composer) builds the one-slot chain and the one-cell scene, which go to the AU as a staging scene.

import Combine
import SwiftUI
import UIKit
import os

/// UI-CPU fix (2026-11-20): a UIKit→SwiftUI bridge for "is the plugin view actually on screen?". The host drives the AU
/// extension's view controller appearance callbacks (`viewWillAppear`/`viewWillDisappear`) even when SwiftUI's own
/// `.onDisappear` does not fire (a host that HIDES rather than removes the view); the standalone app drives it from
/// `scenePhase`. When false, the page freezes every `TimelineView(.animation)` and backs off the 30 Hz poll — the audio /
/// MIDI render thread is untouched. (An AUv3 left playing while its UI is non-frontmost was pegging a core at 93 % —
/// FourfoldAU.cpu_resource report, 2026-11-17.)
final class FourfoldViewVisibility: ObservableObject {
    @Published var onScreen: Bool = true
    /// UNSEEN WINDOWS (2026-12-29): false while a host's view controller holds the page and that host has not shown it yet (`FourfoldHostEmbedding`: only in a host that says when it shows a view), true everywhere else. A host may make a plug-in's view
    /// long before it opens its window, and may never open it. Until then the page does all its work that is heard, and moves no light: as while its host is in the background.
    @Published var hostHasShown: Bool = true
    /// The host has shown the view at least once (it may have done so before the page was put in it).
    var hostAppeared = false
    // PAGE HEIGHT §2.9 (2026-12-24): plain words, not published (nothing is drawn from them). The host's view controller writes what
    // its view measures at every layout; the root view writes what the page was laid out for. `slowPoll` compares the two.
    /// The size the host says the page should fill (`fourfoldPageExpectedView`); nil where no view controller reports (the standalone app).
    var hostView: CGSize? = nil
    var hostBounds: CGSize = .zero
    var hostInsets: UIEdgeInsets = .zero
    /// The size the page was laid out for on its last pass, and the bottom inset it was given.
    var laidOutView: CGSize = .zero
    var laidOutBottomInset: CGFloat = 0
    var sizeMismatchPolls = 0
    var sizeMismatchLogged = false
    func hostMeasured(bounds: CGSize, insets: UIEdgeInsets) {
        hostBounds = bounds; hostInsets = insets
        hostView = fourfoldPageExpectedView(bounds: bounds, insetTop: insets.top, insetLeft: insets.left, insetRight: insets.right)
    }
    /// Called at 4 Hz while the page is on screen: one log line when the two sizes have differed for more than a second, and one when they agree again.
    func checkSizes() {
        guard let want = hostView, fourfoldPageSizeDiffers(want, laidOutView) else {
            if sizeMismatchLogged { NSLog("FOURFOLD page size agrees again: view %@ laid out for %@", "\(hostBounds)", "\(laidOutView)") }
            sizeMismatchPolls = 0; sizeMismatchLogged = false; return
        }
        sizeMismatchPolls += 1
        if sizeMismatchPolls > 4, !sizeMismatchLogged {
            sizeMismatchLogged = true
            NSLog("FOURFOLD page size MISMATCH: view bounds %@ safe-area insets %@ (expects %@), page laid out for %@ bottom inset %@", "\(hostBounds)", "\(hostInsets)", "\(want)", "\(laidOutView)", "\(laidOutBottomInset)")
        }
    }
}
/// A view that stays as it was last drawn while `frozen`, and is itself again after.
private struct FourfoldFrozen: View, Equatable {
    let frozen: Bool
    let content: () -> AnyView
    static func == (a: FourfoldFrozen, b: FourfoldFrozen) -> Bool { a.frozen && b.frozen }
    var body: some View { content() }
}
private struct FourfoldViewAppearedKey: EnvironmentKey { static let defaultValue = true }   // fail-safe: default ON (animations run) so nothing can accidentally freeze a visible page
extension EnvironmentValues { var fourfoldViewAppeared: Bool { get { self[FourfoldViewAppearedKey.self] } set { self[FourfoldViewAppearedKey.self] = newValue } } }

struct FourfoldRootView: View {
    weak var au: FourfoldAudioUnit?
    /// true in the standalone app: the app's own transport is the clock, so Fourfold must NOT free-run on its own while it is stopped (and the "when the host stops" setting is hidden). The AUv3 extension (a host drives it) leaves this false.
    let internalTransport: Bool
    @ObservedObject private var visibility: FourfoldViewVisibility
    /// This view, among those that show the page (`FourfoldPageWindows`). Not the window: when a Controller's two sides swap, a grid is put on the other side before it is taken from this one, in one window.
    @StateObject private var place = FourfoldPagePlace()
    /// FOURFOLD CONTROLLER (Paul 2026-12-25): a part of the page by itself, in another window (nil: the whole page). It is this page: the same state, edits, undo steps and gestures. `visibility` is that window's.
    let alone: EuclideousPageAlone?
    /// …and a grid needs the place of the other window's tabs; and another lane's card is to show under the lanes, or another tab of it.
    let onAloneCover: (Bool) -> Void
    let onAloneLane: (Int?) -> Void
    let onAloneTab: (EuclideousPageTab) -> Void
    /// …or another tab of the lower-right panel.
    let onAlonePanel: (EuclideousSeqTab) -> Void
    /// …and how many of the fingers on it only perform (`FourfoldHolds.Held.performing`).
    let onAlonePerforming: (Int) -> Void
    init(au: FourfoldAudioUnit?, internalTransport: Bool = false, visibility: FourfoldViewVisibility = FourfoldViewVisibility(), alone: EuclideousPageAlone? = nil, onAloneCover: @escaping (Bool) -> Void = { _ in }, onAloneLane: @escaping (Int?) -> Void = { _ in }, onAloneTab: @escaping (EuclideousPageTab) -> Void = { _ in }, onAlonePanel: @escaping (EuclideousSeqTab) -> Void = { _ in }, onAlonePerforming: @escaping (Int) -> Void = { _ in }) {
        self.au = au; self.internalTransport = internalTransport; _visibility = ObservedObject(wrappedValue: visibility); self.alone = alone; self.onAloneCover = onAloneCover; self.onAloneLane = onAloneLane; self.onAloneTab = onAloneTab; self.onAlonePanel = onAlonePanel; self.onAlonePerforming = onAlonePerforming
        m = FourfoldModel.of(au)
    }

    // ── host / display state ──
    static let hangLog = OSLog(subsystem: "com.paulbarrett.Fourfold", category: "hang")
    @AppStorage(FourfoldAppearance.key) var fourfoldAppearanceRaw = FourfoldAppearance.dark.rawValue   // LIGHT MODE SPIKE (2026-12-13): a device preference, set in the settings sheet
    @AppStorage("fourfold.pulseLevel") var pulseLevel = 2   // a device preference, not the document (PULSE ferry §7.1)
    /// The host stopped after playing: free-run off until the host starts again (8x8's `buildHostHalted`, kept so Fourfold behaves as it does in 8x8 State).

    // ── the document's Fourfold fields (live mirrors; loaded in refreshFromDocument, written back via au.editDocument) ──

    // The mutable state lives in ONE reference-type model (below), reached through the forwarding properties here: the page call hands ~60 closures a copy of `self`, and with ~55 @State members that was a 214 KB Debug stack
    // frame (Scripts/debug-frame-sizes.py) on a 1 MB main-thread stack. `self` is now a handful of words. Behaviour is the same: any change to a member re-evaluates the body, as with @State.
    // FOURFOLD CONTROLLER (2026-12-25): the instance keeps it (`FourfoldModel.of`), so that every window that shows its page shows the one state.
    @ObservedObject var m: FourfoldModel
    var d: KernelDiag { get { m.d } nonmutating set { m.d = newValue } }
    var lastStuckPanics: UInt64 { get { m.lastStuckPanics } nonmutating set { m.lastStuckPanics = newValue } }
    var uiAppeared: Bool { m.windows.shows(place) }                     // this one
    /// Somebody can see what the page draws: its app or host is in front, and the host has shown its window at least once (UNSEEN WINDOWS, 2026-12-29). False: no light moves and no display poll runs; everything that is heard goes on.
    var drawn: Bool { appActive && visibility.hostHasShown }
    var appActive: Bool { get { m.appActive } nonmutating set { m.appActive = newValue } }
    var paceLevel: Int { get { m.paceLevel } nonmutating set { m.paceLevel = newValue } }      // POWER SAVER, FRAME PACE (2026-12-31)
    var meters: FourfoldTelemetry { m.meters }
    var swing: Int { get { m.swing } nonmutating set { m.swing = newValue } }
    var stepIndex: Int { get { m.stepIndex } nonmutating set { m.stepIndex = newValue } }
    var busChannels: [Int] { get { m.busChannels } nonmutating set { m.busChannels = newValue } }
    var ignoreAllNotesOff: Bool { get { m.ignoreAllNotesOff } nonmutating set { m.ignoreAllNotesOff = newValue } }
    var clashPolicy: ClashPolicy { get { m.clashPolicy } nonmutating set { m.clashPolicy = newValue } }   // SOURCES STACK ferry (2026-10-26): dev-only rig setting
    var fxCounts: FxCountsMode { get { m.fxCounts } nonmutating set { m.fxCounts = newValue } }   // RATCH tab ferry (2026-10-28): dev-only rig setting
    var canonEntry: CanonEntry { get { m.canonEntry } nonmutating set { m.canonEntry = newValue } }   // CHORD CANON ferry (2026-10-31): dev-only rig setting
    var euclideousCanonUnit: CanonUnit { get { m.euclideousCanonUnit } nonmutating set { m.euclideousCanonUnit = newValue } }   // CHORD CANON: the page's DELAY unit (undoable)
    var euclideousAllChain: [UInt8] { get { m.euclideousAllChain } nonmutating set { m.euclideousAllChain = newValue } }
    var gateGrid: [Int] { get { m.gateGrid } nonmutating set { m.gateGrid = newValue } }   // GATE TAB §1.1
    var minNoteMs: Int { get { m.minNoteMs } nonmutating set { m.minNoteMs = newValue } }   // GATE TAB §1.5
    var velocityGrid: [Int] { get { m.velocityGrid } nonmutating set { m.velocityGrid = newValue } }   // VELOCITY GRID §1.1: the session velocity grid (undoable)   // RESETS V3: the document-level ALL reset chain (undoable)
    var euclideousRibbonSettings: RibbonSettings { get { m.euclideousRibbonSettings } nonmutating set { m.euclideousRibbonSettings = newValue } }   // RIBBON SETTINGS: the saved ribbon settings (undoable)
    var showPresets: Bool { get { m.showPresets } nonmutating set { m.showPresets = newValue } }
    var presetList: [String] { get { m.presetList } nonmutating set { m.presetList = newValue } }
    var currentPreset: String { get { m.currentPreset } nonmutating set { m.currentPreset = newValue } }
    var reelShowPopup: Bool { get { m.reelShowPopup } nonmutating set { m.reelShowPopup = newValue } }
    var reelState: Int { get { m.reelState } nonmutating set { m.reelState = newValue } }
    var hostHalted: Bool { get { m.hostHalted } nonmutating set { m.hostHalted = newValue } }
    var registeredChain: [ProcessorSlot] { get { m.registeredChain } nonmutating set { m.registeredChain = newValue } }
    var euclideousLines: [EuclidLine] { get { m.euclideousLines } nonmutating set { m.euclideousLines = newValue } }
    var euclideousUndo: UndoStack<EuclideousUndoSnapshot> { get { m.euclideousUndo } nonmutating set { m.euclideousUndo = newValue } }
    var euclideousRiff: EuclideousRiff { get { m.euclideousRiff } nonmutating set { m.euclideousRiff = newValue } }
    var euclideousRiffs: [EuclideousRiff] { get { m.euclideousRiffs } nonmutating set { m.euclideousRiffs = newValue } }
    var euclideousActiveRiff: Int { get { m.euclideousActiveRiff } nonmutating set { m.euclideousActiveRiff = newValue } }
    var euclideousRiffPoly: Bool { get { m.euclideousRiffPoly } nonmutating set { m.euclideousRiffPoly = newValue } }
    var euclideousPolyRiff: EuclideousPolyRiff? { get { m.euclideousPolyRiff } nonmutating set { m.euclideousPolyRiff = newValue } }
    var euclideousDrumPadLink: Bool { get { m.euclideousDrumPadLink } nonmutating set { m.euclideousDrumPadLink = newValue } }
    var euclideousDrumPadLatch: Bool { get { m.euclideousDrumPadLatch } nonmutating set { m.euclideousDrumPadLatch = newValue } }
    var euclideousDrumPadLock: Bool { get { m.euclideousDrumPadLock } nonmutating set { m.euclideousDrumPadLock = newValue } }   // AMD 2 §1.3
    var euclideousLanesSeq: EuclideousLanesSeq { get { m.euclideousLanesSeq } nonmutating set { m.euclideousLanesSeq = newValue } }
    var euclideousFX: EuclideousFX { get { m.euclideousFX } nonmutating set { m.euclideousFX = newValue } }
    var emitterRatchets: EmitterRatchetSet { get { m.emitterRatchets } nonmutating set { m.emitterRatchets = newValue } }   // EMITTER RATCHET (2026-10-28)
    var emitterCCs: EmitterCCSet { get { m.emitterCCs } nonmutating set { m.emitterCCs = newValue } }   // CC tab (Nov 2026)
    var euclideousOutputMutes: EuclideousOutputMutes { get { m.euclideousOutputMutes } nonmutating set { m.euclideousOutputMutes = newValue } }   // MUTE TAB (2026-11-02)
    var euclideousGridChance: EuclideousGridChance { get { m.euclideousGridChance } nonmutating set { m.euclideousGridChance = newValue } }   // GRID CHANCE (2026-11-22): the two grids' per-axis chance (undoable)
    var euclideousRiffsSeq: EuclideousRiffsSeq { get { m.euclideousRiffsSeq } nonmutating set { m.euclideousRiffsSeq = newValue } }
    var euclideousRiffLivePool: [UInt8] { get { m.euclideousRiffLivePool } nonmutating set { m.euclideousRiffLivePool = newValue } }
    var euclideousSourceStatus: Router.EuclideousSourceStatus { get { m.euclideousSourceStatus } nonmutating set { m.euclideousSourceStatus = newValue } }
    var euclideousLanePools: [EuclideousLanePoolNotes] { get { m.euclideousLanePools } nonmutating set { m.euclideousLanePools = newValue } }
    var euclideousAnswerPhases: [Bool] { get { m.euclideousAnswerPhases } nonmutating set { m.euclideousAnswerPhases = newValue } }   // ANSWER (2026-11-02): which lanes are in phase B (changes once a unit — the only part of the status the page itself reads)
    var euclideousResetSpanBars: Int { get { m.euclideousResetSpanBars } nonmutating set { m.euclideousResetSpanBars = newValue } }
    var euclideousKeyRoot: Int { get { m.euclideousKeyRoot } nonmutating set { m.euclideousKeyRoot = newValue } }
    var euclideousKeyType: ScaleType { get { m.euclideousKeyType } nonmutating set { m.euclideousKeyType = newValue } }
    var euclideousNoteSource: EuclideousLaneSource { get { m.euclideousNoteSource } nonmutating set { m.euclideousNoteSource = newValue } }
    var euclideousSourcePlan: SourcePlan? { get { m.euclideousSourcePlan } nonmutating set { m.euclideousSourcePlan = newValue } }
    /// The RESOLVED v2 plan for the UI — the SAME resolver the engine uses (`euclideousResolveSourcePlan`), read from
    /// the @Published mirrors so a switch/MODE/PICK tap updates the panel at once. Its v2 fields are always concrete.
    var euclideousSourcePlanResolvedUI: SourcePlan {
        euclideousResolveSourcePlan(stored: euclideousSourcePlan, legacySource: euclideousNoteSource)
    }
    var euclideousHoldLatchMode: EuclideousHoldLatchMode? { get { m.euclideousHoldLatchMode } nonmutating set { m.euclideousHoldLatchMode = newValue } }
    var riffMaster: Bool { get { m.riffMaster } nonmutating set { m.riffMaster = newValue } }     // HEADER v2 §1.1: the resolved global PLAY-part masters (UI mirror of the document)
    var stackMaster: Bool { get { m.stackMaster } nonmutating set { m.stackMaster = newValue } }
    var drumMaster: Bool { get { m.drumMaster } nonmutating set { m.drumMaster = newValue } }     // DRUM MASTERS (Paul 2026-12-03): the drum pair (PLAY DRUM / PLAY SWAP), UI mirror of the document
    var swapMaster: Bool { get { m.swapMaster } nonmutating set { m.swapMaster = newValue } }
    var euclideousSoloMask: UInt8 { get { m.euclideousSoloMask } nonmutating set { m.euclideousSoloMask = newValue } }
    var euclideousSoloHeld: UInt8 { get { m.euclideousSoloHeld } nonmutating set { m.euclideousSoloHeld = newValue } }
    var euclideousPartSoloMask: UInt8 { get { m.euclideousPartSoloMask } nonmutating set { m.euclideousPartSoloMask = newValue } }   // PER-PART SOLO (MIX v2): latched
    var euclideousPartSoloHeld: UInt8 { get { m.euclideousPartSoloHeld } nonmutating set { m.euclideousPartSoloHeld = newValue } }   // …and held (a finger down; UI only, never saved)
    var euclideousOutputSoloMask: UInt8 { get { m.euclideousOutputSoloMask } nonmutating set { m.euclideousOutputSoloMask = newValue } }   // OUTPUT SOLO (OUT GRID amendment 1): latched
    var euclideousTestLane: Int? { get { m.euclideousTestLane } nonmutating set { m.euclideousTestLane = newValue } }   // INPUTS TEST (2026-11-08): the auditioning lane (UI only)
    var euclideousLocks: [EuclideousLaneLock] { get { m.euclideousLocks } nonmutating set { m.euclideousLocks = newValue } }
    var euclideousLockRevs: UInt32 { get { m.euclideousLockRevs } nonmutating set { m.euclideousLockRevs = newValue } }
    var euclideousLockTouches: [Int] { get { m.euclideousLockTouches } nonmutating set { m.euclideousLockTouches = newValue } }
    var euclideousLockAppliedSeq: UInt32 { get { m.euclideousLockAppliedSeq } nonmutating set { m.euclideousLockAppliedSeq = newValue } }
    var euclideousLockRingStart: [Date?] { get { m.euclideousLockRingStart } nonmutating set { m.euclideousLockRingStart = newValue } }
    var euclideousPendingRolls: EuclideousPendingRollSlots { get { m.euclideousPendingRolls } nonmutating set { m.euclideousPendingRolls = newValue } }
    var euclideousHoldOverrides: EuclideousPendingRollSlots { get { m.euclideousHoldOverrides } nonmutating set { m.euclideousHoldOverrides = newValue } }
    var euclideousMidiInChannelMask: UInt16 { get { m.euclideousMidiInChannelMask } nonmutating set { m.euclideousMidiInChannelMask = newValue } }
    var euclideousHostStopBehavior: EuclideousHostStopBehavior { get { m.euclideousHostStopBehavior } nonmutating set { m.euclideousHostStopBehavior = newValue } }
    var euclideousSameNoteGuard: Bool { get { m.euclideousSameNoteGuard } nonmutating set { m.euclideousSameNoteGuard = newValue } }
    // CHORDS GRID ferry (2026-10-24): 4 independently-stored progressions replace the single `euclideousChords`
    // grid above. `activeChordSet` is only which of the two grids the popup edits (TWO CHORD GRIDS, 2026-11-03: each lane picks the grid it plays) — Paul, 2026-10-24:
    // "I only want the chords tab to be switched manually when a user clicks it" (no queue-to-next-boundary).
    var euclideousChordSets: [MachineParams] { get { m.euclideousChordSets } nonmutating set { m.euclideousChordSets = newValue } }
    var euclideousActiveChordSet: Int { get { m.euclideousActiveChordSet } nonmutating set { m.euclideousActiveChordSet = newValue } }

    private let timer = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()
    private let meterTimer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()

    var stepBeats: Double { StepRate.allCases[min(stepIndex, StepRate.allCases.count - 1)].beats }

    // ── body ──
    var body: some View { if alone == nil { wholePage } else { partAlone } }

    /// A part of the page in another window: the page draws it into the whole space it is given, and this looks, comes and goes as the page's own window does. What belongs to a window (its dark or light, messages, touch marks) is the other window's.
    private var partAlone: some View {
        GeometryReader { geo in whileShown { pageView(geo, pageSize: geo.size, bottomInset: 0) } }
            .onReceive(meterTimer) { _ in fastPoll() }
            .onReceive(timer) { _ in slowPoll() }
            .onChange(of: d.playing) { playing in transportEdge(playing) }
            .onAppear { pageIsBack() }
            .onDisappear { pageHasGone(removed: true) }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in appActive = false }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in appActive = true }
            .onChange(of: visibility.onScreen) { on in if on { pageIsBack() } else { pageHasGone(removed: false) } }
            .environment(\.fourfoldViewAppeared, uiAppeared && drawn)
    }

    /// INVISIBLE = FROZEN, with another window showing this page: what that one keeps moving, 30 times a second, must not draw the page again in a window that is away. (With no other window nothing moves then, and nothing is held back.)
    private func whileShown(_ page: @escaping () -> AnyView) -> some View { FourfoldFrozen(frozen: !uiAppeared && m.windows.any || !visibility.hostHasShown && m.windows.others(than: place), content: page).equatable() }      // (…or in one its host has not yet shown: UNSEEN WINDOWS, 2026-12-29)

    @_optimize(speed)
    private var wholePage: some View {
        // PAGE HEIGHT (2026-12-24) §2.1 / §2.2: the page's ONE size is read here, from a reader that IGNORES THE KEYBOARD. SwiftUI counts the
        // on-screen keyboard as bottom safe area; this view used to hand that to the page as its bottom margin, so a keyboard (Fourfold's, the
        // host's, or one iOS still believed was up) squashed the six boxes into the top of the view. The preset browser sits OUTSIDE the
        // reader on purpose (§2.3): it alone still moves for the keyboard, which keeps its name field in view.
        ZStack(alignment: .topLeading) {
            GeometryReader { geo in
                // The margin is the REAL bottom inset. Where the host's view controller measures it (the extension), UIKit's figure is the ceiling: it never
                // counts a keyboard, so nothing SwiftUI may still believe about one (Apple forum threads 804413, 847540) can become a margin again.
                let bottomInset = fourfoldPageBottomInset(reader: geo.safeAreaInsets.bottom, host: visibility.hostView == nil ? nil : visibility.hostInsets.bottom)
                let pageSize = notePageSize(fourfoldPageViewSize(safeSize: geo.size, bottomInset: geo.safeAreaInsets.bottom), bottomInset: bottomInset)
                ZStack(alignment: .topLeading) {
                    Color.fourfoldThemed(red: 0.066, green: 0.075, blue: 0.094).ignoresSafeArea()
                    whileShown { underTheReel(pageView(geo, pageSize: pageSize, bottomInset: bottomInset)) }
                        .frame(width: pageSize.width, height: pageSize.height, alignment: .topLeading)
                        .ignoresSafeArea(.container, edges: .bottom)
                        .opacity(pageSize.width > 0 && pageSize.height > 0 ? 1 : 0)   // §2.5: no size yet ⇒ the background only (the page stays mounted: its state is kept, §2.7)
                    overlays(fourfoldOverlaySize(view: pageSize, bottomInset: bottomInset))
                }
                .background(fourfoldScenesEnabled ? AnyView(FourfoldTouchWatcher(topInset: sceneHeaderFoot(pageSize)) { m.sceneTouches = $0; _ = sceneHoldNow() }.onReceive(m.scenesMoved) { sceneTick() }) : AnyView(EmptyView()))   // SCENES §3.4; FOURFOLD CONTROLLER §4.5
            }
            .ignoresSafeArea(.keyboard)
            presetsOverlay
        }
        .onReceive(meterTimer) { _ in fastPoll() }
        .onReceive(timer) { _ in slowPoll() }
        .onChange(of: d.playing) { playing in transportEdge(playing) }
        .onAppear { pageIsBack() }
        .onDisappear { pageHasGone(removed: true) }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in appActive = false }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in appActive = true }
        // UI-CPU fix: the host's view-controller appearance (AUv3) / scenePhase (app) is the reliable "on screen" signal —
        // reflect it into `uiAppeared` (which already freezes the polls) so a host that HIDES-without-removing the view
        // still stops the animations. On re-appearing, resync at once (as `.onAppear` does).
        .onChange(of: visibility.onScreen) { on in if on { pageIsBack() } else { pageHasGone(removed: false) } }
        .environment(\.fourfoldViewAppeared, uiAppeared && drawn)   // the page ANDs this into `pulseLive` to pause every TimelineView while the view is hidden OR the app/host is backgrounded (`appActive`, previously set-but-unused)
        .background(FourfoldAppearanceAnchor(raw: fourfoldAppearanceRaw).frame(width: 0, height: 0))   // LIGHT MODE SPIKE: DARK (default) · LIGHT · SYSTEM, applied to the window the page is in
        .background(FourfoldNoticePresenter(notice: $m.notice).frame(width: 0, height: 0))   // KEEP UNREADABLE STATE: the "could not be opened" message
        .background(fourfoldTouchMarksLayer)   // DEMO MODE §1: TOUCH MARKS (OFF ⇒ nothing is mounted)
        .overlay(alignment: .bottomLeading) { FourfoldUndoProbe(m: m, au: au, visibility: visibility) }   // UNDO AUDIT: draws nothing unless the app was launched with `--undo-probe`
        .overlay(alignment: .bottomTrailing) { FourfoldLiveCheckView().offset(x: -4) }   // PAGE BUILDS: draws nothing unless the app was launched with `--live-check` (Debug builds)
        .overlay(alignment: .bottomTrailing) { FourfoldStackProbeView() }   // STACK BUDGET GUARD: draws nothing unless the app was launched with `--stack-probe` (Debug builds)
    }

    /// DEMO MODE ferry (2026-12-18) §1: the touch marks' mount, a leaf of its own (the 1 MB stack). In every build; OFF (the default) mounts nothing.
    private var fourfoldTouchMarksLayer: AnyView {
        AnyView(FourfoldTouchMarksLayer())
    }

    /// REEL LOOPS (2026-12-23): the reel covers the whole page, so while it is open the page is not seen and VoiceOver cannot reach it (the app's transport bar is outside this view, and stays). It is still built and painted underneath
    /// (`Docs/pending-tasks.md`). Builds without the reel: the page as it is.
    /// Not a plain `accessibilityHidden(reelShowPopup)`: its `false` brings back everything the page itself hides.
    private func underTheReel(_ page: AnyView) -> AnyView {
        guard euclideousReelVisible else { return page }
        let drawn = page.opacity(reelShowPopup ? 0 : 1)
        if #available(iOS 18.0, *) { return AnyView(drawn.accessibilityHidden(true, isEnabled: reelShowPopup)) }
        return AnyView(drawn)
    }

    /// The page. `body` frames it to the root `geo` on the view's FULL height (PAGE LAYOUT ferry 2026-10-19: the page ignores the bottom safe area and keeps a bottom margin of max(16, inset) itself); the modifiers sit OUTSIDE this function so the
    /// Debug frame holds one copy of the (large) page value, not four.
    /// An `AnyView`-returning leaf on purpose: the page call is ~240 lines of closures and the extension's main thread has a 1 MB stack (feedback_extension-main-stack-1mb).
    @_optimize(speed)
    func pageView(_ geo: GeometryProxy, pageSize: CGSize, bottomInset: CGFloat) -> AnyView {
        AnyView(
            EuclideousPage(lines: euclideousLines,
                                               riffs: euclideousRiffs, activeRiff: euclideousActiveRiff, riffPoly: euclideousRiffPoly, polyRiff: euclideousPolyRiff ?? EuclideousPolyRiff(),
                                               drumPadLink: euclideousDrumPadLink, drumPadLatch: euclideousDrumPadLatch, drumPadLock: euclideousDrumPadLock,   // DRUM GRID (2026-12-01 · AMD 2)
                                               walkLive: meters.walk, ticks: place.ticks, riffLivePool: euclideousRiffLivePool,
                                               lanesSeq: euclideousLanesSeq, riffsSeq: euclideousRiffsSeq, fx: euclideousFX,
                                               emitterRatchets: emitterRatchets, emitterCCs: emitterCCs, outputMutes: euclideousOutputMutes, gridChance: euclideousGridChance, gridChanceFlash: meters.gridChanceFlash,
                                               euclideousAllChain: euclideousAllChain,
                                               onSetAllChain: { newChain in   // RESETS V3 §4/§1.5: one undo step; the document stores nil for an empty chain (every pre-feature document loads empty)
                                                   guard newChain != euclideousAllChain else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousAllChain = newChain
                                                   au?.editDocument { $0.euclideousAllChain = newChain.isEmpty ? nil : newChain }
                                                   publish()
                                               },
                                               velocityGrid: velocityGrid,
                                               gateGrid: gateGrid,
                                               onSetVelGate: { setVelGate($0, column: $1, level: $2, newStep: $3) },
                                               rollLive: meters.rolls, outLive: meters.out, outNames: place.outNames, laneRatchLive: place.laneRatchets, emitterLive: place.emitters, ccLive: meters.cc,
                                               pulseFeed: meters.pulse, pulseLevel: pulseLevel, drumLiveVel: meters.drumVel,
                                               resetSpanBars: euclideousResetSpanBars, keyRoot: euclideousKeyRoot, keyType: euclideousKeyType,
                                               // SWING (2026-10-17): the SAME global setter/readback ArrangementBar's own header
                                               // slider already uses — a second UI surface onto one shared value, not new state
                                               // (`refreshTiming` re-polls `swing` right after, matching ArrangementBar's own
                                               // `onSwing` call site exactly).
                                               swing: swing, onSetSwing: { au?.setSwing($0); refreshTiming() },
                                               noteSource: euclideousNoteSource, sourceStatus: euclideousSourceStatus,
                                               answerPhases: euclideousAnswerPhases, lanePools: euclideousLanePools, answerLive: place.answer,
                                               sourcePlan: euclideousSourcePlanResolvedUI,
                                               onToggleSourceCell: { kp in   // SOURCES STACK ferry (2026-10-26): flip one cell, undo like a source switch (§1.7); writes the plan, never the legacy source
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   var p = euclideousSourcePlanResolvedUI   // materialise from the derived plan so the first tap keeps the other three cells
                                                   p[keyPath: kp].toggle()
                                                   euclideousSourcePlan = p
                                                   au?.editDocument { $0.euclideousSourcePlan = p }
                                                   publish()
                                               },
                                               onSetSourcePlan: { p in   // a PICK key / OCTAVES — one discrete undo step; store the plan
                                                   guard p != euclideousSourcePlanResolvedUI else { return }   // UNDO-6: a tap that changes nothing (a 17th PICK key) is not an edit
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousSourcePlan = p
                                                   au?.editDocument { $0.euclideousSourcePlan = p }
                                                   publish()
                                               },
                                               onSetNoteSource: { v in
                                                   guard v != euclideousNoteSource else { return }   // UNDO-6: choosing what is already chosen is not an edit
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousNoteSource = v
                                                   au?.editDocument { $0.euclideousNoteSource = v }
                                                   publish()
                                               },
                                               holdLatchMode: euclideousHoldLatchMode,
                                               onSetHoldLatchMode: { v in
                                                   guard v != euclideousHoldLatchMode else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousHoldLatchMode = v
                                                   au?.editDocument { $0.euclideousHoldLatchMode = v }
                                                   publish()
                                               },
                                               // HEADER v2 §1.6: a master tap is one undo step, like a lane-card PLAY tap. ON restores "nil" (default), OFF explicit. The AU param moves with the document (editDocument refreshes the param cache).
                                               riffMaster: riffMaster, stackMaster: stackMaster,
                                               onSetRiffMaster: { v in
                                                   guard v != riffMaster else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   riffMaster = v
                                                   au?.editDocument { $0.riffMaster = v ? nil : false }
                                                   publish()
                                               },
                                               onSetStackMaster: { v in
                                                   guard v != stackMaster else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   stackMaster = v
                                                   au?.editDocument { $0.stackMaster = v ? nil : false }
                                                   publish()
                                               },
                                               // DRUM MASTERS (Paul 2026-12-03): the drum pair — same one-undo-step toggle as riff/stack. ON restores nil (default), OFF explicit.
                                               drumMaster: drumMaster, swapMaster: swapMaster,
                                               onSetDrumMaster: { v in
                                                   guard v != drumMaster else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   drumMaster = v
                                                   au?.editDocument { $0.drumMaster = v ? nil : false }
                                                   publish()
                                               },
                                               onSetSwapMaster: { v in
                                                   guard v != swapMaster else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   swapMaster = v
                                                   au?.editDocument { $0.swapMaster = v ? nil : false }
                                                   publish()
                                               },
                                               // HEADER MASTER SOLO (Paul 2026-11-21): press-and-hold PLAY RIFF / PLAY STACK momentarily solos that PART across all four lanes.
                                               // Reuses the per-part held-solo path (bits 0x55 riff / 0xAA notes) — the render thread gets the live word first, `publish()` follows; no undo, nothing saved.
                                               onHeaderPartSoloHold: { isNotes, down in
                                                   let bits = euclideousHeaderSoloHeldBits(isNotes: isNotes)
                                                   euclideousPartSoloHeld = hold { h in if down { h.parts |= bits } else { h.parts &= ~bits } }.parts
                                                   au?.setEuclideousPartSoloLive(soloWords.part)
                                                   publish()
                                               },
                                               // RE-ENABLE ON ENABLE (Paul 2026-11-20): enabling a lane's part while its master is OFF turns the master back ON with ONLY that lane
                                               // playing (every other lane's same part off). ONE undo step: record once, mutate lines + the master together, publish once.
                                               onEnableLanePartSolo: { lane, isNotes in
                                                   applyLandedLockSnaps()
                                                   // DRUM GRID amd 1 (2026-12-01): a DRUM lane's PLAY DRUM / PLAY SWAP re-enables the master but does NOT solo-off the other drums (all four should play).
                                                   let drum = lane >= 0 && lane < euclideousLines.count && euclideousLines[lane].laneModeResolved == .drum
                                                   let lines = euclideousEnableLanePartSolo(euclideousLines, lane: lane, isNotes: isNotes, solo: !drum)
                                                   // MASTER FOLLOWS LANE (Paul 2026-12-10): a DRUM lane's parts ride the DRUM / KIT masters (drumMaster / swapMaster) — the ones
                                                   // its header shows and the engine reads — so those are the ones turned back on; a melodic lane's stay RIFF / STACK.
                                                   let masterOn = drum ? (isNotes ? swapMaster : drumMaster) : (isNotes ? stackMaster : riffMaster)
                                                   guard lines != euclideousLines || !masterOn else { return }   // UNDO-6: a complete no-op (already soloed to this lane AND its master already on) records nothing
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   setEuclideousLines(lines)
                                                   switch (drum, isNotes) {
                                                   case (true, true): swapMaster = true
                                                   case (true, false): drumMaster = true
                                                   case (false, true): stackMaster = true
                                                   case (false, false): riffMaster = true
                                                   }
                                                   au?.editDocument { doc in
                                                       doc.euclideousLines = lines
                                                       switch (drum, isNotes) {
                                                       case (true, true): doc.swapMaster = nil
                                                       case (true, false): doc.drumMaster = nil
                                                       case (false, true): doc.stackMaster = nil
                                                       case (false, false): doc.riffMaster = nil
                                                       }
                                                   }
                                                   publish()
                                               },
                                               // PER-LANE I/O (Paul 2026-10-08): riffSourceMidi/lanesSourceMidi no longer passed —
                                               // each lane now owns its own source directly on EuclidLine (sourceMode), edited via
                                               // the existing generic onEdit below; euclideousRiffSourceMidi/euclideousLanesSourceMidi
                                               // (the @State vars + their AU getter/setter plumbing) stay in place, just unreachable
                                               // from this call site — decode-safety for an old saved doc, matching how
                                               // euclideousReceiver was handled when ITS control was dropped.
                                               soloMask: euclideousSoloMask, soloHeld: euclideousSoloHeld,
                                               partSoloMask: euclideousPartSoloMask, partSoloHeld: euclideousPartSoloHeld,
                                               outSolo: euclideousOutputSoloMask, outKeys: m.outKeysHeld, outKeysEpoch: m.outKeysEpoch,   // OUT GRID amendment 1
                                               outSeen: OutKeysSeen(mutes: euclideousOutputMutes, laneSolo: euclideousSoloMask, partSolo: euclideousPartSoloMask, outSolo: euclideousOutputSoloMask, held: m.outKeysHeld, shut: m.emittersSeen.out),
                                               emittersSeen: m.emittersSeen, onEmitterIn: { o in if let au { FourfoldEmitterDesk.shared.letIn(au, o); lookAtEmitters() } },   // EMITTER TOGGLES §5
                                               testLane: euclideousTestLane,
                                               onTestDown: { lane in   // INPUTS TEST: MOMENTARY (2026-11-11) — the pool auditions only while the headphones button is held. Ephemeral (no undo, no document) — just the kernel's live word.
                                                   euclideousTestLane = hold { h in h.test = lane }.test
                                                   au?.setEuclideousTestLive(euclideousTestLane)
                                               },
                                               onTestUp: { lane in
                                                   guard m.holds.held(place).test == lane else { return }      // (this window's own: another's may be on another lane, review 2026-12-26)
                                                   euclideousTestLane = hold { h in h.test = nil }.test; au?.setEuclideousTestLive(euclideousTestLane)
                                               },
                                               onStackAudition: { lane, pos in   // NOTES AUDITION (2026-11-11): a held STACK cell makes its rank the lane's only lit note while held. Ephemeral live word; nil on release.
                                                   au?.setEuclideousNotesAuditionLive(hold { h in h.cell = pos.map { FourfoldHolds.Cell(lane: lane, at: $0) } }.cell.map { c in (c.lane, c.at) })
                                               },
                                               onDrumPoolHold: { lane, cell in   // DRUM POOL HOLD (2026-12-08): a held DRUM-mode POOL cell plays its pitch on every hit of the lane. Ephemeral live word; nil on release.
                                                   au?.setEuclideousDrumAuditionLive(hold { h in h.pool = cell.map { FourfoldHolds.Cell(lane: lane, at: $0) } }.pool.map { c in (c.lane, c.at) })
                                               },
                                               onKitAudition: { lane, note, vel in   // KIT SOURCE §4.8: a one-shot editor audition — bump the seq so the render thread plays it once.
                                                   m.euclideousKitAudSeq &+= 1
                                                   au?.setEuclideousKitAudition(lane: lane, note: note, vel: vel, seq: m.euclideousKitAudSeq)
                                               },
                                               onDrumHold: { lane, selector, note in let d = hold { h in h.drums[lane] = selector.map { FourfoldHolds.Drum(selector: $0, note: note) } }.drums[lane]; au?.setEuclideousDrumHold(lane: lane, selector: d?.selector, note: d?.note ?? note) },   // DRUM HOLD AND KIT TRIM §1.4/§1.7: the held drum selector straight to the render thread (transient, never undone)
                                               onEditStepEnded: { euclideousUndo.dropLastStepIfUnchanged(current: euclideousSnapshot()) },   // §1.6 / UNDO-6: a selector gesture that ended where it began is not a step
                                               onScrubHolds: { rc, rr, sr in let r = hold { h in h.ribbons = [rc, rr, sr] }.ribbons; au?.setEuclideousScrubHolds(riffColumn: r[0], riffRank: r[1], stackRank: r[2]) },   // Scrub ferry (2026-11-16): the three ribbon holds straight to the render thread (ephemeral)
                                               onSetLoopSpan: { lo, hi in au?.setEuclideousLoopSpan(lo: lo, hi: hi) },   // RIBBON SETTINGS §9: the loop span straight to the render thread (ephemeral)
                                               chordSets: euclideousChordSets, activeChordSet: euclideousActiveChordSet,
                                               onEditChordSet: { idx, mutate in
                                                   applyLandedScene()
                                                   var sets = euclideousChordSets
                                                   guard idx >= 0, idx < sets.count else { return }
                                                   mutate(&sets[idx])
                                                   guard sets != euclideousChordSets else { return }   // UNDO-6
                                                   euclideousRecordUndo(coalesceKey: gestureKey("euclideousChordSet\(idx)"))   // UNDO-2: a run lasts only while the edits keep arriving
                                                   euclideousChordSets = sets
                                                   au?.editDocument { $0.setEuclideousChordSet(idx, sets[idx]) }
                                                   publish()
                                               },
                                               onSwitchChordSet: { idx in
                                                   guard idx != euclideousActiveChordSet else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousActiveChordSet = idx
                                                   au?.editDocument { $0.activeChordSet = idx }
                                                   publish()
                                               },
                                               clock: EuclidLiveClock(stepBeats: stepBeats, cols: Snap.cols, anchor: meters.beatAnchor, anchorAt: meters.beatAnchorAt, tempo: meters.tempo, playing: d.effectivePlaying, swing: Double(swing), sceneStart: m.sceneStartBeat, sceneChords: m.sceneChords, beatsPerBar: meters.beatsPerBar),
                                               sceneTab: m.sceneTab, onSceneTap: { sceneTap($0) }, onRoads: { takeRoads($0) }, onSceneCapture: { sceneCapture($0) }, onSceneSwitch: { sceneSetSwitch($0) },
                                               onScenePlayheads: { sceneSetPlayheads($0) }, onSceneRevert: { sceneSetRevert($0) },
                                               onScenesPaused: { m.scenePaused = $0; au?.setScenePaused($0, seq: m.seqPaused); if $0 { seqEditorClose() } },   // v2 D10: random mode, lock mode and Compact close the editor
                                               onSeqPaused: { m.seqPaused = $0; au?.setScenePaused(m.scenePaused, seq: $0) }, onSeqOn: { seqSetOn($0) }, seqTab: m.seqTab, onSeq: { seqAction($0) }, seqEditor: m.seqEditor,
                                               onEdit: { mutate in
                                                   applyLandedLockSnaps()   // LANE LOCK: an edit after a snap lands on L
                                                   var lines = euclideousLines
                                                   mutate(&lines)
                                                   // LANE LOCK §9.2: a change that is only lock fields of locked lanes records no undo step (so one that would record at touch-down doesn't either)
                                                   guard lines != euclideousLines else { return }   // UNDO-6: an edit that changed nothing is not an edit (no step, redo stays)
                                                   var recorded = false
                                                   if !euclideousLockChangeIsLockOnly(old: euclideousLines, new: lines, locks: euclideousLocks) {
                                                       // UNDO-2: one run per (set of lanes touched, burst of edits) — never one shared key for everything
                                                       euclideousRecordUndo(coalesceKey: gestureKey("euclideous.\(laneBits(euclideousLines, lines))")); recorded = true
                                                   }
                                                   setEuclideousLines(lines)
                                                   au?.editDocument { $0.euclideousLines = lines }
                                                   if recorded { euclideousUndo.dropOpenRunIfUnchanged(current: euclideousSnapshot()) }   // UNDO-6: a drag that wandered off and came back is not a step
                                                   publish()
                                                   },
                                                   pendingRolls: euclideousPendingRolls,
                                               onSetPendingRolls: { rolls in
                                                   euclideousPendingRolls = rolls
                                                   au?.setEuclideousPendingRolls(rolls)
                                               },
                                               holdOverrides: euclideousHoldOverrides,
                                               onSetHoldOverrides: { rolls in
                                                   euclideousHoldOverrides = rolls
                                                   au?.setEuclideousHoldOverrides(rolls)
                                               },
                                               // RANDOM MODE ferry §7.2: one undo step per kept card-tab, in the order given —
                                               // `euclideousRandomUndoSequence` builds S0...S_{N-1} from the CURRENT (already
                                               // settled) snapshot; each push uses `coalesceKey: nil` so none coalesce away.
                                               historyEpoch: m.historyEpoch, loadEpoch: m.loadEpoch,
                                               onRandomFinish: { entries in
                                                   guard !entries.isEmpty else { return }
                                                   let settled = euclideousSnapshot()
                                                   for s in euclideousRandomUndoSequence(settled: settled, entries: entries) {
                                                       euclideousUndo.record(s, coalesceKey: nil)
                                                   }
                                               },
                                               locks: euclideousLocks, lockRingStart: euclideousLockRingStart, lockHeld: euclideousLockTouches.map { $0 > 0 },
                                               onLockCommand: { lane, cmd in lockCommand(lane, cmd) },
                                               onLockHeld: { lane, down in lockHeld(lane, down) },
                                               // MIX TAB (2026-10-18 §4.3): one undo step per TOUCH. `onEdit`'s fixed key merges consecutive edits across
                                               // different touches, so a pad takes an explicit `coalesceKey: nil` checkpoint at the first value-changing write
                                               // of a touch (`newStep`) and none for the rest — the write itself is the SAME document + publish path.
                                               onEditStep: { newStep, mutate in
                                                   applyLandedLockSnaps()
                                                   var lines = euclideousLines
                                                   mutate(&lines)
                                                   // UNDO-1/6/8: the checkpoint is taken at the first write of a burst that CHANGES something, and again after any undo / redo / reset (`EuclideousCheckpoint`)
                                                   if newStep { m.checkpoint.newBurst() }
                                                   guard lines != euclideousLines else { return }
                                                   if m.checkpoint.take(changed: true) && !euclideousLockChangeIsLockOnly(old: euclideousLines, new: lines, locks: euclideousLocks) { euclideousRecordUndo(coalesceKey: nil) }
                                                   setEuclideousLines(lines)
                                                   au?.editDocument { $0.euclideousLines = lines }
                                                   publish()
                                                   },
                                                   onEditUnrecorded: { mutate in   // FILL TWO §1.5: the same document + publish path as `onEdit`, with no undo step
                                                   applyLandedLockSnaps()
                                                   var lines = euclideousLines
                                                   mutate(&lines)
                                                   guard lines != euclideousLines else { return }
                                                   setEuclideousLines(lines)
                                                   au?.editDocument { $0.euclideousLines = lines }
                                                   publish()
                                                   },
                                                   onEditRiffs: { mutate in
                                                   applyLandedScene()
                                                   var riffs = euclideousRiffs
                                                   mutate(&riffs)
                                                   guard riffs != euclideousRiffs else { return }
                                                   euclideousRecordUndo(coalesceKey: gestureKey("euclideousRiffs"))
                                                   euclideousRiffs = riffs
                                                   au?.editDocument { $0.riffs = riffs }
                                                   publish()
                                               },
                                               onSetActiveRiff: { v in
                                                   guard v != euclideousActiveRiff else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousActiveRiff = v
                                                   au?.editDocument { $0.activeRiff = v }
                                                   publish()
                                               },
                                               // POLY RIFF (2026-10-29): the mode is a discrete step of its own; the first switch to POLY seeds the grid from the MONO riff (`seeded(from:)`: its 8 columns twice over, so the lane's
                                               // default LEN of 16 plays the very stream MONO did). One drag on the POLY grid is one step (`gestureKey` coalesces the burst).
                                               onSetRiffPoly: { on in
                                                   guard on != euclideousRiffPoly else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   var stored = euclideousPolyRiff
                                                   if on && stored == nil { stored = EuclideousPolyRiff.seeded(from: euclideousRiffs[max(0, min(euclideousRiffs.count - 1, euclideousActiveRiff))]) }
                                                   euclideousRiffPoly = on; euclideousPolyRiff = stored
                                                   au?.editDocument { $0.riffPoly = on ? true : nil; $0.polyRiff = stored }
                                                   publish()
                                               },
                                               // DRUM GRID (2026-12-01): pad MOVEMENT writes the per-lane value LIVE with NO undo step (§1.4) — it still saves (editDocument) and reaches the engine (publish).
                                               onEditDrumPad: { mutate in
                                                   applyLandedLockSnaps()
                                                   var lines = euclideousLines
                                                   mutate(&lines)
                                                   guard lines != euclideousLines else { return }
                                                   setEuclideousLines(lines)
                                                   au?.editDocument { $0.euclideousLines = lines }
                                                   publish()
                                               },
                                               // DRUM GRID AMD 2 §1.7: a picker choice / chance drag is an UNDO step on the grid-CHANCE path — `newStep` opens a burst (one step per choice / per drag).
                                               onEditDrumUndoable: { newStep, mutate in
                                                   applyLandedLockSnaps()
                                                   var lines = euclideousLines
                                                   mutate(&lines)
                                                   if newStep { m.checkpoint.newBurst() }
                                                   guard lines != euclideousLines else { return }
                                                   if m.checkpoint.take(changed: true) { euclideousRecordUndo(coalesceKey: nil) }
                                                   setEuclideousLines(lines)
                                                   au?.editDocument { $0.euclideousLines = lines }
                                                   publish()
                                               },
                                               // DRUM GRID AMD 2 §1.7: LINK / LATCH / LOCK are NOT undo steps — their closures live AFTER onSoloUp (the non-undoable region the undo-audit tripwire expects).
                                               // RIFF SOURCE ferry (2026-11-22, §6.8): set lane idx's riff source (nil = own), normalised (self/loop → own), as ONE undo step. A no-op is dropped.
                                               onSetRiffSource: { idx, src in
                                                   applyLandedLockSnaps()
                                                   guard idx >= 0, idx < 4 else { return }
                                                   var lines = euclideousLines
                                                   guard idx < lines.count else { return }
                                                   let want = src.flatMap { ($0 >= 0 && $0 < 4 && $0 != idx) ? $0 : nil }
                                                   guard want != lines[idx].riffSourceLane else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   lines[idx].riffSourceLane = want
                                                   let cleaned = euclideousNormaliseRiffSources(lines.map { ln in ln.riffSourceLane })   // named param, not `$0`: the `UndoAuditTests` write-tripwire's `$0.(\w+)` regex can't tell this READ from a write, and riffSourceLane IS restored via the `lines` snapshot (pre-existing false positive, cleared here during EUCLID FROM)
                                                   for i in lines.indices where i < 4 { lines[i].riffSourceLane = cleaned[i] }
                                                   setEuclideousLines(lines)
                                                   au?.editDocument { $0.euclideousLines = lines }
                                                   publish()
                                               },
                                               onEditPolyRiff: { mutate in
                                                   applyLandedScene()
                                                   var r = euclideousPolyRiff ?? EuclideousPolyRiff()
                                                   mutate(&r)
                                                   r = r.normalized
                                                   guard r != (euclideousPolyRiff ?? EuclideousPolyRiff()) else { return }
                                                   euclideousRecordUndo(coalesceKey: gestureKey("euclideousPolyRiff"))
                                                   euclideousPolyRiff = r
                                                   au?.editDocument { $0.polyRiff = r }
                                                   publish()
                                               },
                                               onEditLanesSeq: { mutate in
                                                   applyLandedScene()
                                                   var s = euclideousLanesSeq
                                                   mutate(&s)
                                                   guard s != euclideousLanesSeq else { return }
                                                   euclideousRecordUndo(coalesceKey: gestureKey("euclideousLanesSeq"))
                                                   euclideousLanesSeq = s
                                                   au?.editDocument {
                                                       $0.euclideousLanesSeqOn = s.on; $0.euclideousLanesSeqRate = s.rate
                                                       $0.euclideousLanesSeqLen = s.len; $0.euclideousLanesSeqCells = s.cells
                                                   }
                                                   publish()
                                               },
                                               // FX TAB (2026-10-18): one document write + one republish per edit; `newStep` takes a `coalesceKey: nil` undo checkpoint (a tap, a
                                               // stroke's first change, a value drag's first change, a lane toggle, a stepper tap) and the rest of that gesture writes into it.
                                               onEditFX: { newStep, mutate in
                                                   applyLandedScene()
                                                   var f = euclideousFX
                                                   mutate(&f)
                                                   f = f.normalized()
                                                   if newStep { m.checkpoint.newBurst() }
                                                   guard f != euclideousFX else { return }
                                                   if m.checkpoint.take(changed: true) { euclideousRecordUndo(coalesceKey: nil) }
                                                   euclideousFX = f
                                                   au?.editDocument { $0.euclideousFX = f }
                                                   publish()
                                               },
                                               // EMITTER RATCHET (RATCH tab ferry, 2026-10-28): one document write + one republish per edit, like the FX tab's — `newStep` takes a `coalesceKey: nil` undo checkpoint (a toggle tap, a double-tap
                                               // reset, a VoiceOver swipe, the first change of a value drag) and the rest of a drag writes into it. An edit that changes nothing records nothing.
                                               onEditEmitterRatchet: { newStep, mutate in
                                                   applyLandedScene()
                                                   var r = emitterRatchets
                                                   mutate(&r)
                                                   if newStep { m.checkpoint.newBurst() }
                                                   guard r != emitterRatchets else { return }
                                                   if m.checkpoint.take(changed: true) { euclideousRecordUndo(coalesceKey: nil) }
                                                   emitterRatchets = r
                                                   au?.editDocument { $0.euclideousEmitterRatchets = r }
                                                   publish()
                                               },
                                               onEmitterRatchetDragEnd: { euclideousUndo.dropLastStepIfUnchanged(current: euclideousSnapshot()) },   // UNDO-6: a drag that wandered off and came back is not a step
                                               onEditEmitterCC: { newStep, mutate in   // CC tab (Nov 2026): one write + one republish, exactly like the emitter ratchets
                                                   applyLandedScene()
                                                   var r = emitterCCs
                                                   mutate(&r)
                                                   if newStep { m.checkpoint.newBurst() }
                                                   guard r != emitterCCs else { return }
                                                   if m.checkpoint.take(changed: true) { euclideousRecordUndo(coalesceKey: nil) }
                                                   emitterCCs = r
                                                   au?.editDocument { $0.euclideousEmitterCCs = r }
                                                   publish()
                                               },
                                               onCCPreview: { slot, value in   // CC PARTS §5: HIGH or LOW moved while stopped — the value goes out once (no document write; the engine keeps to one message every 10 ms and to the last value)
                                                   m.euclideousCCPreviewSeq &+= 1
                                                   au?.setEuclideousCCPreview(slot: slot, value: value, seq: m.euclideousCCPreviewSeq)
                                               },
                                               onEditOutputMute: { newStep, mutate in   // MUTE TAB (2026-11-02): one write + one republish, like the emitter ratchets; a cell stroke coalesces into one step via the checkpoint burst
                                                   applyLandedScene()
                                                   var o = euclideousOutputMutes
                                                   mutate(&o)
                                                   if newStep { m.checkpoint.newBurst() }
                                                   guard o != euclideousOutputMutes else { return }
                                                   if m.checkpoint.take(changed: true) { euclideousRecordUndo(coalesceKey: nil) }
                                                   euclideousOutputMutes = o
                                                   au?.editDocument { $0.euclideousOutputMutes = o.isAllDefault ? nil : o }
                                                   publish()
                                               },
                                               onEditGridChance: { newStep, mutate in   // GRID CHANCE (2026-11-22): one write + one republish; a slider drag coalesces into one step via the checkpoint burst (§1.4: a CLR / a toggle-less change is one step)
                                                   applyLandedScene()
                                                   var g = euclideousGridChance
                                                   mutate(&g)
                                                   if newStep { m.checkpoint.newBurst() }
                                                   guard g != euclideousGridChance else { return }
                                                   if m.checkpoint.take(changed: true) { euclideousRecordUndo(coalesceKey: nil) }
                                                   euclideousGridChance = g
                                                   au?.editDocument { $0.euclideousGridChance = g.isAllDefault ? nil : g }
                                                   publish()
                                               },
                                               onEditRiffsSeq: { mutate in
                                                   applyLandedScene()
                                                   var s = euclideousRiffsSeq
                                                   mutate(&s)
                                                   guard s != euclideousRiffsSeq else { return }
                                                   euclideousRecordUndo(coalesceKey: gestureKey("euclideousRiffsSeq"))
                                                   euclideousRiffsSeq = s
                                                   au?.editDocument {
                                                       $0.euclideousRiffsSeqOn = s.on; $0.euclideousRiffsSeqRate = s.rate
                                                       $0.euclideousRiffsSeqLen = s.len; $0.euclideousRiffsSeqCells = s.cells
                                                   }
                                                   publish()
                                               },
                                               // §4.8 (2026-10-15 ferry, "per-step restart points"): a discrete pick, same
                                               // class as onSetActiveRiff/onSetKeyRoot above/below — coalesceKey: nil so it
                                               // always records its OWN undo step, never merging into whatever unrelated
                                               // euclideous-line edit happened immediately before it (the generic onEdit
                                               // funnel's shared "euclideous" key would have let that happen).
                                               onSetRestartMask: { lane, mask in
                                                   guard lane >= 0, lane < euclideousLines.count, euclideousLines[lane].restartMask != mask else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   var lines = euclideousLines
                                                   lines[lane].restartMask = mask
                                                   setEuclideousLines(lines)
                                                   au?.editDocument { $0.euclideousLines = lines }
                                                   publish()
                                               },
                                               onSetResetSpanBars: { v in
                                                   guard v != euclideousResetSpanBars else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousResetSpanBars = v
                                                   au?.editDocument { $0.euclideousResetSpanBars = v }
                                                   publish()
                                               },
                                               onSetKeyRoot: { v in
                                                   guard v != euclideousKeyRoot else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousKeyRoot = v
                                                   au?.editDocument { $0.euclideousKeyRoot = v }
                                                   publish()
                                               },
                                               onSetKeyType: { v in
                                                   guard v != euclideousKeyType else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousKeyType = v
                                                   au?.editDocument { $0.euclideousKeyType = v }
                                                   publish()
                                               },
                                               // LANE SOLO (2026-10-21, §3): touch-down puts the lane in the HELD mask at once (it counts as soloed for sound and every dim from the moment of touch); the lift clears it and — for a tap
                                               // only — flips the lane's LATCHED bit, in the SAME update (one publish, no flicker). Neither records undo (the output rings don't); only the latched mask is saved.
                                               // The effective mask goes to the render thread FIRST (`setEuclideousSoloLive`: one store the kernel reads at its next window), so the mute does not wait for the scene to be composed and a
                                               // snapshot built and published; `publish()` still follows so the snapshot (the fallback, and what a session with no page open plays) agrees.
                                               onSoloDown: { lane in
                                                   guard (0..<4).contains(lane) else { return }
                                                   euclideousSoloHeld = hold { h in h.solo |= UInt8(1 << lane) }.solo
                                                   au?.setEuclideousSoloLive(soloWords.lane)
                                                   publish()
                                               },
                                               onSoloUp: { lane, latchToggles in
                                                   guard (0..<4).contains(lane) else { return }
                                                   euclideousSoloHeld = hold { h in h.solo &= ~UInt8(1 << lane) }.solo
                                                   // ONE SOLO (2026-11-05): a tap sets or clears BOTH of the lane's part bits (an older document's lane mask is folded in first and cleared) — the lane tile and MIX's S buttons are views of the same eight bits
                                                   if latchToggles { var s = solosLatched; s.setParts(euclideousLaneSoloTap(parts: s.parts, lane: lane)); solosLatched = s }   // (OUT GRID amendment 1 §3.5: a solo of the halves that lights puts out the outputs')
                                                   publishSoloLive()
                                                   if latchToggles { saveSoloMasks() }
                                                   publish()
                                               },
                                               // DRUM GRID AMD 2 §1.7: LINK / LATCH / LOCK are NOT undo steps (so declared/called with the other non-undoable settings here). §5.2/§5.3: LOCK and LATCH are mutually exclusive. §5.2's lock-value recording + §5.5's return-to-neutral are added in the LOCK slice.
                                               onSetDrumPadLink: { on in
                                                   guard on != euclideousDrumPadLink else { return }
                                                   euclideousDrumPadLink = on
                                                   au?.editDocument { $0.drumPadLink = on ? true : nil }
                                                   publish()
                                               },
                                               onSetDrumPadLatch: { on in
                                                   guard on != euclideousDrumPadLatch else { return }
                                                   euclideousDrumPadLatch = on
                                                   if on { euclideousDrumPadLock = false }   // §5.3 LATCH on ⇒ LOCK off (pucks stay)
                                                   au?.editDocument { d in d.drumPadLatch = on ? true : nil; if on { d.drumPadLock = nil } }
                                                   publish()
                                               },
                                               onSetDrumPadLock: { on in
                                                   applyLandedLockSnaps()
                                                   guard on != euclideousDrumPadLock else { return }
                                                   euclideousDrumPadLock = on
                                                   if on { euclideousDrumPadLatch = false }   // §5.2 LOCK on ⇒ LATCH off
                                                   var lines = euclideousLines
                                                   for i in lines.indices where lines[i].laneModeResolved == .drum {
                                                       if on { lines[i].drumPadXLock = lines[i].drumPadXStepResolved; lines[i].drumPadYLock = lines[i].drumPadYStepResolved }   // §5.2/§5.6 record every puck's position as its lock values
                                                       else  { lines[i].drumPadXValue = nil; lines[i].drumPadYValue = nil }                                                        // §5.5 LOCK off ⇒ every puck to neutral
                                                   }
                                                   setEuclideousLines(lines)   // not an undo step (§1.7)
                                                   au?.editDocument { d in d.drumPadLock = on ? true : nil; if on { d.drumPadLatch = nil }; d.euclideousLines = lines }
                                                   publish()
                                               },
                                               // PER-PART SOLO (MIX v2, 2026-11-05, §7.6): lane solo's rule on the part mask — touch-down holds the part at once, a lift clears it and, for a tap, flips its latched bit in the SAME update; the live word goes to
                                               // the render thread first, `publish()` follows. No undo (as lane solo); only the latched mask is saved.
                                               onPartSoloDown: { part in
                                                   guard (0..<8).contains(part) else { return }
                                                   euclideousPartSoloHeld = hold { h in h.parts |= UInt8(1 << part) }.parts
                                                   au?.setEuclideousPartSoloLive(soloWords.part)
                                                   publish()
                                               },
                                               onPartSoloUp: { part, latchToggles in
                                                   guard (0..<8).contains(part) else { return }
                                                   euclideousPartSoloHeld = hold { h in h.parts &= ~UInt8(1 << part) }.parts
                                                   if latchToggles { var s = solosLatched; s.setParts(s.parts ^ UInt8(1 << part)); solosLatched = s }   // ONE SOLO: an older lane mask is folded in first. OUT GRID amendment 1 §3.5, §4.8: MIX's S counts as the lanes' edge
                                                   publishSoloLive()
                                                   if latchToggles { saveSoloMasks() }
                                                   publish()
                                               },
                                               // OUT GRID amendment 1 §4: OUT's M and S keys. A finger down stores nothing; an S's tap latches here with no undo step, an M's tap is written by the page through its PLAY button's or the output mute's own funnel.
                                               onOutKeyDown: { held in outKeyDown(held) },
                                               onOutKeyUp: { key, latch in outKeyUp(key, latch: latch) }, onOutSolosClear: { solosClear() },
                                               // FOURFOLD SETTINGS (2026-10-15 ferry) — §6.3/§6.4: "no undo steps... changes
                                               // apply at once," same as the solo and source setters above — none of these 4 record onto euclideousUndo.
                                               midiInChannelMask: euclideousMidiInChannelMask,
                                               onSetMidiInChannelMask: { v in
                                                   euclideousMidiInChannelMask = v
                                                   au?.editDocument { $0.euclideousMidiInChannelMask = v }
                                                   publish()
                                               },
                                               ignoreAllNotesOff: ignoreAllNotesOff,
                                               onSetIgnoreAllNotesOff: { v in
                                                   ignoreAllNotesOff = v
                                                   au?.setIgnoreAllNotesOff(v)   // the SAME setter the cog page's INPUT toggle uses (§3.6, literal)
                                               },
                                               clashPolicy: clashPolicy,
                                               onSetClashPolicy: { p in   // SOURCES STACK ferry (2026-10-26): dev-only rig setting — no undo
                                                   clashPolicy = p
                                                   au?.setClashPolicy(p)
                                               },
                                               fxCounts: fxCounts,
                                               onSetFxCounts: { v in   // RATCH tab ferry (2026-10-28): dev-only rig setting — no undo
                                                   fxCounts = v
                                                   au?.setFxCounts(v)
                                               },
                                               canonEntry: canonEntry,
                                               onSetCanonEntry: { v in   // CHORD CANON ferry (2026-10-31): dev-only rig setting — no undo
                                                   canonEntry = v
                                                   au?.setCanonEntry(v)
                                               },
                                               canonUnit: euclideousCanonUnit,
                                               onSetCanonUnit: { u in   // CHORD CANON: one discrete step (the unit is shared by all four lanes)
                                                   guard u != euclideousCanonUnit else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousCanonUnit = u
                                                   au?.editDocument { $0.euclideousCanonUnit = u == .passes ? nil : u }
                                                   publish()
                                               },
                                               ribbonSettings: euclideousRibbonSettings,
                                               onSetRibbonSettings: { s in   // RIBBON SETTINGS (2026-11-16): one discrete step per settings tap (§5.4)
                                                   guard s != euclideousRibbonSettings else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   euclideousRibbonSettings = s
                                                   au?.editDocument { $0.ribbonSettings = s == .defaults ? nil : s }
                                                   publish()
                                               },
                                               busChannels: busChannels,
                                               allOutputName: "All",
                                               onSetBusChannel: { bus, ch in
                                                   guard bus >= 0, bus < busChannels.count else { return }
                                                   var bc = busChannels
                                                   bc[bus] = max(1, min(16, ch))
                                                   busChannels = bc
                                                   au?.editDocument { $0.busChannels = bc }
                                                   publish()
                                               },
                                               onAllNotesOff: { au?.euclideousAllNotesOff() },
                                               hostStopBehavior: euclideousHostStopBehavior,
                                               onSetHostStopBehavior: { v in
                                                   euclideousHostStopBehavior = v
                                                   au?.editDocument { $0.euclideousHostStopBehavior = v }
                                                   publish()
                                               },
                                               sameNoteGuard: euclideousSameNoteGuard,
                                               onSetSameNoteGuard: { v in
                                                   euclideousSameNoteGuard = v
                                                   au?.editDocument { $0.euclideousSameNoteGuard = v }
                                                   publish()
                                               },
                                               minNoteMs: minNoteMs,
                                               onSetMinNoteMs: { v in   // GATE TAB §5.3/§1.6: one undo step per change; nil stored for the default
                                                   let nv = euclideousMinNoteMsResolved(v)
                                                   guard nv != minNoteMs else { return }
                                                   euclideousRecordUndo(coalesceKey: nil)
                                                   minNoteMs = nv
                                                   au?.editDocument { $0.minNoteMs = nv == euclideousMinNoteMsDefault ? nil : nv }
                                                   publish()
                                               },
                                               onSetPulseLevel: { pulseLevel = max(0, min(2, $0)) },   // PULSE §7.1: a device preference (@AppStorage), not the document — no undo, no publish
                                               onOpenPresets: openPresets, presetsOpen: Self.phone && showPresets, onClosePresets: { showPresets = false },   // FOURFOLD MINI §7.1: the header stays in reach while LOAD is open
                                               reelRecording: d.playing && reelState != 2,   // the 8×8 header's own rule for the tape's red
                                               onOpenReel: { outKeysEnd(); reelShowPopup = true },
                                               canUndo: m.canUndo, canRedo: m.canRedo,   // v2: a row is selected most of the time in the editor, so undo waits only while a PREVIEW shows (or REC is armed)
                                                 // Paul 2026-12-18: undo and redo wait while the scene picker is open
                                              
                                               onUndo: euclideousUndoAction, onRedo: euclideousRedoAction,
                                               pageBottomInset: bottomInset,
                                               pageViewSize: pageSize,   // PAGE HEIGHT §2.1: the one size
                                               pageInsetLeading: geo.safeAreaInsets.leading > 0, pageInsetTrailing: geo.safeAreaInsets.trailing > 0, pageInApp: internalTransport,   // FOURFOLD MINIS §3.1
                                   showsHostStopBehavior: !internalTransport, alone: alone, onAloneCover: onAloneCover, onAloneLane: onAloneLane, onAloneTab: onAloneTab, onAlonePanel: onAlonePanel)
        )
    }

    @_optimize(speed)
    @ViewBuilder func overlays(_ size: CGSize) -> some View {
        if euclideousReelVisible, reelShowPopup {      // the REEL pass browser, above the page (FOURFOLD REEL LINK 2026-10-23); framed to the root geo like the page. In every build of Fourfold since 2027-01-01 (Paul); a Mini has no reel.
            FourfoldReelBrowser(au: au, size: size, playing: d.playing, tempo: d.tempo, onClose: { reelShowPopup = false })
                .frame(width: size.width, height: size.height, alignment: .topLeading)
        }
    }
    /// The preset browser (overlay; the engine keeps running). PAGE HEIGHT §2.3: mounted outside the keyboard-ignoring reader, so SwiftUI's own
    /// keyboard avoidance moves THIS overlay (its name field stays above the keyboard) and never the page.
    @ViewBuilder var presetsOverlay: some View {
        if showPresets {
            if Self.phone { phonePresets } else { presetBrowser() }
        }
    }
    private func presetBrowser(phone: CGSize? = nil) -> PresetBrowser {
        PresetBrowser(presets: presetList, factory: au?.factoryPresetNames() ?? [], current: currentPreset,
                      onSave: savePreset, onLoad: loadPreset, onLoadFactory: loadFactoryPreset, onNew: loadNewSession,
                      onDelete: deletePreset, onClose: { showPresets = false }, phone: phone)
    }
    /// FOURFOLD MINI §3.1: PHONE is the Mini's page, at every size.
    private static let phone = FourfoldProduct.current.isMini
    /// FOURFOLD MINIS §10.2, §10.4: LOAD at its frame in the page's own layout, below the header in UPRIGHT and in the box otherwise. This reader still sees a keyboard, so the card ends above it; its name field is at the top. The page's ground
    /// goes with it, so nothing of what it covers shows between the card and a keyboard, or through the keyboard's glass.
    private var phonePresets: AnyView {
        AnyView(GeometryReader { geo in
            let L = fourfoldPageSizing(view: visibility.laidOutView, bottomInset: visibility.laidOutBottomInset, compactMode: .off,
                                       insetLeading: geo.safeAreaInsets.leading > 0, insetTrailing: geo.safeAreaInsets.trailing > 0, app: internalTransport).phone
            if let L = L {
                let load = euclideousPhoneLoad(L, shown: geo.size.height)
                ZStack(alignment: .topLeading) {
                    if L.shape == .upright, L.bar == .zero || load.size.height < L.page.height - 0.5 {
                        Color.fourfoldThemed(red: 0.066, green: 0.075, blue: 0.094).padding(.top, load.origin.y).ignoresSafeArea(edges: [.horizontal, .bottom])
                    } else if L.shape == .upright {      // MINI MELODIC 2 §4.5: LOAD ends above the grid bar, which stays in view and in reach (a keyboard, above, still has the ground down to it)
                        Color.fourfoldThemed(red: 0.066, green: 0.075, blue: 0.094).frame(width: L.size.width * L.scale, height: (L.page.maxY - L.page.minY + EuclideousPhoneMetrics.pad(L.shape) / 2) * L.scale).offset(y: load.origin.y)
                    } else {
                        Color.fourfoldThemed(red: 0.05, green: 0.055, blue: 0.07).frame(width: L.page.width * L.scale, height: L.page.height * L.scale).offset(x: load.origin.x, y: load.origin.y)
                    }
                    presetBrowser(phone: load.size).scaleEffect(load.scale, anchor: .topLeading).offset(x: load.origin.x, y: load.origin.y)
                }
            }
        })
    }
    /// PAGE HEIGHT §2.9: remember what this pass laid the page out for (a plain word on `visibility`: nothing is redrawn by it).
    func notePageSize(_ size: CGSize, bottomInset: CGFloat) -> CGSize {
        visibility.laidOutView = size; visibility.laidOutBottomInset = bottomInset
        return size
    }

    // ── ONE SOLO (2026-11-05): the lane SOLO tile and MIX's S buttons write the same eight part bits ──
    /// Both live words follow latched | held — the PART word first, so a solo turning on never leaves a window with the lane word moved and the part word still the old one (a one-buffer blip of everything sounding).
    // ── OUT GRID amendment 1 (Docs/ferry-out-grid-amend-1.md): OUT's M and S keys ──
    /// Everything the keys read, from the page's mirrors.
    var outKeysDoc: OutKeysDoc {
        OutKeysDoc(lines: euclideousLines, masters: OutGridMasters(riff: riffMaster, stack: stackMaster, drum: drumMaster, kit: swapMaster), mutes: euclideousOutputMutes,
                   laneSolo: euclideousSoloMask, partSolo: euclideousPartSoloMask, outSolo: euclideousOutputSoloMask, riffEmpty: riffIsEmpty)
    }
    /// Has the session's riff no note (ONE PLAY): `PluginState.riffIsEmpty`, from the page's mirrors.
    private var riffIsEmpty: Bool {
        euclideousRiffPoly ? (euclideousPolyRiff ?? EuclideousPolyRiff()).isEmpty
            : euclideousRiffIsEmpty(ranks: euclideousRiffs[max(0, min(euclideousRiffs.count - 1, euclideousActiveRiff))].ranksResolved(drum: euclideousSessionIsDrum(euclideousLines)))
    }
    /// The two solo words: what is latched, as OUT's S keys under fingers show it (a held S flips its part, whichever way it was), with what fingers hold elsewhere on top.
    var soloWords: (lane: UInt8, part: UInt8) {
        let shown = m.outKeysHeld.holdsSolo ? outKeysMasks.showing(m.outKeysHeld) : nil
        return (euclideousSoloEffective(latched: shown?.laneSolo ?? euclideousSoloMask, held: euclideousSoloHeld), euclideousPartSoloEffective(latched: shown?.partSolo ?? euclideousPartSoloMask, held: euclideousPartSoloHeld))
    }
    /// The same with no lanes in it, for what reads the solos alone (`OutKeysDoc.init(masks:)`'s reason).
    var outKeysMasks: OutKeysDoc { OutKeysDoc(lines: [], mutes: euclideousOutputMutes, laneSolo: euclideousSoloMask, partSolo: euclideousPartSoloMask, outSolo: euclideousOutputSoloMask) }
    /// §4.1 — a finger has landed on a key: from now on the engine plays the session as the key shows it. Nothing is stored (§4.2).
    func outKeyDown(_ k: OutKeyHeld) {
        applyLandedScene()                                           // first: `was` is the session as it SOUNDS, a scene that has just landed included
        let was = outKeysMasks.showing(m.outKeysHeld)
        m.outKeysHeld = OutKeysHeld(keys: hold { h in h.outKeys.removeAll { $0.key == k.key }; h.outKeys.append(k) }.outKeys)
        tellOutKeys(after: was)
    }
    /// …and has lifted. `latch`: a tap on an S, with what the key showed: that is latched in this same update, so that nothing changes in sound (§4.3); no undo step, as MIX's S. It is the key's own change as if no other key
    /// were down, and one that lights puts out every S on the other edge (§3.5). nil: a hold, a touch the system took, and an M's lift only let the key go.
    func outKeyUp(_ k: OutKey, latch: Bool?) {
        applyLandedScene()                                           // what a scene has just brought is what the tap is laid over, and what `was` must be
        let was = outKeysMasks.showing(m.outKeysHeld)
        m.outKeysHeld = OutKeysHeld(keys: hold { h in h.outKeys.removeAll { $0.key == k } }.outKeys)
        if let lit = latch {
            var s = solosLatched
            switch k {
            case let .halfSolo(p): s.set(part: p, lit: lit)
            case let .outSolo(o): s.set(output: o, lit: lit)
            default: break
            }
            solosLatched = s; saveSoloMasks()
        }
        tellOutKeys(after: was)
    }
    /// The three latched solo masks as the page mirrors them.
    var solosLatched: OutSolos {
        get { OutSolos(lane: euclideousSoloMask, part: euclideousPartSoloMask, out: euclideousOutputSoloMask) }
        nonmutating set { euclideousSoloMask = newValue.lane; euclideousPartSoloMask = newValue.part; euclideousOutputSoloMask = newValue.outputs }
    }
    /// Amendment 1 §6.2 (revised 2026-12-30) — Compact and the Minis have no S: their tap on what a solo silences clears every solo, on both edges. No undo step.
    func solosClear() {
        applyLandedScene()
        solosLatched = OutSolos(); saveSoloMasks()
        publishSoloLive(); publish()
    }
    private func tellOutKeys(after was: OutKeysDoc) { applyLandedScene(); au?.setOutKeysHeld(m.outKeysHeld); publishSoloLive(after: was); publish() }
    /// §4.5 — another session or preset has been loaded: every press ends, in every window, and nothing is stored. (The audio unit let go of them as it took the document up.)
    /// `another`: it is another document, so the fingers on the routing buttons are let go too (`epoch`): the lift of a drag wrote the buttons of the session before into the new one (review of 2027-01-02).
    func outKeysLetGo(another: Bool = false) {
        if another, m.outKeysHeld.isEmpty { m.outKeysEpoch &+= 1 }
        guard !m.outKeysHeld.isEmpty else { return }                  // (review of 2026-12-31: with nothing held the epoch still moved, and the whole page was worked out again at every opening of the presets or the reel)
        m.holds.letGoOutKeys(); m.outKeysEpoch &+= 1
        let was = outKeysMasks.showing(m.outKeysHeld)
        m.outKeysHeld = .none; au?.setOutKeysHeld(.none); publishSoloLive(after: was)
    }
    /// §4.5 — a page of the root's opens over the panel (the presets, the reel): the same, and the session is published as it is stored.
    func outKeysEnd() { let had = !m.outKeysHeld.isEmpty; outKeysLetGo(); if had { publish() } }
    /// `was`: the session as it sounded before this change, when the change may move a solo from the halves to the outputs (§3.5: an output's S lit, or a held half's S lifted off a latched output's). The outputs' solo is in
    /// the snapshot the publish that follows builds; the word that lets the halves go waits for it (`setSoloLiveWithNextSnapshot`), so that there is never a buffer with nothing soloed.
    func publishSoloLive(after was: OutKeysDoc? = nil) {
        let w = soloWords
        if let was, was.soloedParts != 0 {
            let now = outKeysMasks.showing(m.outKeysHeld)
            if now.soloedParts == 0, now.soloedOutputs != 0 { au?.setSoloLiveWithNextSnapshot(lane: w.lane, part: w.part); return }
        }
        au?.setEuclideousPartSoloLive(w.part)
        au?.setEuclideousSoloLive(w.lane)
    }
    /// The latched masks into the document (no undo, as ever): the lane mask is 0 after any solo edit (folded into the part bits), so a saved document carries the one eight-bit mask. OUT GRID amendment 1 (revised
    /// 2026-12-30): the outputs' solo goes with them, through the one write that is no load (`writeSolos`, which also keeps §3.13's BEFORE).
    func saveSoloMasks() {
        let s = solosLatched
        au?.editDocument { $0.writeSolos(s) }
    }

    // ── publish: the Fourfold replacement for 8x8's buildPublishScene ──
    /// Compose the Fourfold cell from the live mirrors and hand it to the AU. Called after every document write (the engine reads these @State vars only through here).
    func publish() {
        applyLandedScene()   // SEQ ferry 1 §4.1: never compose the chain from mirrors a landing has already left behind
        let keys = m.outKeysHeld                                                                     // OUT GRID amendment 1 §4: the lanes as OUT's keys under fingers show them (a held PLAY); the masters and the output mutes follow in the audio unit (`setOutKeysHeld`)
        let words = soloWords                                                                        // (once: each reading lays the held keys over the session again)
        let input = FourfoldCompose.Input(lines: keys.isEmpty ? euclideousLines : outKeysDoc.showing(keys).lines, riff: euclideousRiff, riffs: euclideousRiffs, activeRiff: euclideousActiveRiff,
                                          soloMask: words.lane,   // LANE SOLO: latched | held — the render thread sees only the union
                                          locks: euclideousLocks, lockRevs: euclideousLockRevs,
                                          partSoloMask: words.part)   // PER-PART SOLO (MIX v2): latched | held
        let chain = FourfoldCompose.chain(input)
        au?.setSceneChainLive(soloMask: input.soloMask, partSoloMask: input.partSoloMask, lockRevs: input.lockRevs, soloHeld: euclideousSoloHeld, partSoloHeld: euclideousPartSoloHeld)   // SEQ ferry 1 §4.1: the audio unit prepares and writes its landings with the same
        // The cell's machine id must resolve against the document's machines + the ephemeral registry (SnapshotBuilder skips a cell whose machine doesn't); re-registered only when the chain changes.
        if registeredChain != chain {
            registeredChain = chain
            au?.setBuildEphemeralMachines([(id: FourfoldCompose.machineID, machine: chain, transpose: 0)])
        }
        au?.setBuildStagingScene(FourfoldCompose.scene(chain: chain))
        tellFreeRun()
    }
    /// FREE-RUN: KEEP PLAYING runs Fourfold on its own clock while the host is stopped — gated off after the host stopped following a play (8x8's `buildHostHalted`: resumes when the host starts again).
    /// (FOURFOLD CONTROLLER: a page whose own window has never been shown decides nothing about that, whatever a Controller shows of it: to look at an instance changes nothing in it, §3.7.)
    private func tellFreeRun() {
        if m.everShown { au?.setFreeRunEnabled(!internalTransport && euclideousHostStopBehavior == .keepPlaying && !hostHalted) }   // the standalone app's transport is authoritative: STOP is silent
    }
    /// RESTART CHAINS stabilisation (see the long note in `slowPoll`): every lane whose chains are not yet pinned gets them pinned, in the page, the document and (for a locked lane) its lock state — an invisible stabilisation of what the lane
    /// already sounded like, not an edit, never an undo step. The 4 Hz poll runs it; so does a preset load (UNDO-6: a preset used to arrive un-pinned for ~250 ms, which made "this load changed nothing" impossible to tell).
    @discardableResult
    func pinUnpinnedRestartChains(beatsPerBar: Double) -> Bool {
        guard beatsPerBar > 0, let au else { return false }
        var migratedAny = false
        au.stabiliseDocument {   // KEEP UNREADABLE STATE (2026-12-13): the pin is not the user changing something — it must not end the hold on a session that could not be opened
        var lines = euclideousLines
        for i in lines.indices where !lines[i].usesRestartChains {
            let line = lines[i]
            let n = max(2, min(16, line.steps))
            let sub = line.rate?.beats ?? 0.5   // 1/8 note — the same machine-wide fallback every other reader of a possibly-nil `rate` ultimately resolves to
            let migrated = migrateRestartChains(line: line, lane: i, legacyOn: euclideousLanesSeq.on, legacyRate: euclideousLanesSeq.rate,
                                                legacyLen: euclideousLanesSeq.len, legacyCells: euclideousLanesSeq.cells,
                                                sub: sub, n: n, dir: line.directionResolved, barBeats: beatsPerBar)
            euclideousPinRestartChains(&lines[i], .from(migrated.rhythm), .from(migrated.melody))
            // LANE LOCK: the pin is a main-thread stabilisation, not a user edit — if the lane is locked with its chains still unpinned in L, L is pinned the same way, so a pin is never "deviation"
            if euclideousLocks[i].isLocked, var st = euclideousLocks[i].state, !(st.restartRhythmBars != nil || st.restartMelodyPasses != nil) {
                st.restartRhythmBars = lines[i].restartRhythmBars; st.restartMelodyPasses = lines[i].restartMelodyPasses
                var locks = euclideousLocks; locks[i].state = st
                setEuclideousLocks(locks, persist: true)
            }
            migratedAny = true
        }
        if migratedAny {
            setEuclideousLines(lines)
            au.editDocument { $0.euclideousLines = lines }
            publish()
        }
        }
        return migratedAny
    }

    /// HOST TRANSPORT (8x8's `buildTransportEdge`): STOP halts free-run, START resumes it.
    func transportEdge(_ playing: Bool) {
        if playing { if hostHalted { hostHalted = false; publish() } }
        else { hostHalted = true; publish() }
    }

    func refreshTiming() { stepIndex = au?.uiStepRateIndex() ?? stepIndex; swing = au?.uiSwing() ?? swing }

    /// Load every Fourfold mirror from the document (a preset load, an undo, a session restore, the first appearance).
    func refreshFromDocument() {
        guard let au else { return }
        if m.scenePageLoaded { applyLandedScene() } else { _ = au.takeSceneLog() }   // (a page made anew has no history for an old landing to belong to)   // SCENES: a landing made with the window closed is written down while the page still holds what was there before it (its undo step)
        m.scenePageLoaded = true; m.documentSeen = au.documentsReplaced
        au.watchScenes(m, everyEdit: false) { [weak m] in m?.scenesMoved.send() }      // FOURFOLD CONTROLLER §4.5: what a Controller does to this instance shows here at once (with none loaded, nothing is ever sent)
        busChannels = au.uiBusChannels()
        adoptOffPageLockRevs()
        euclideousLocks = au.uiEuclideousLocks()
        euclideousLines = au.uiEuclideousLines()
        applyLandedLockSnaps(ring: false)   // LANE LOCK: a snap landed while the window was closed (the sound followed L at once) is written into the document now
        pushLockLive()
        euclideousRiff = au.uiEuclideousRiff()
        euclideousResetSpanBars = au.uiEuclideousResetSpanBars()
        euclideousKeyRoot = au.uiEuclideousKeyRoot()
        euclideousKeyType = au.uiEuclideousKeyType()
        euclideousNoteSource = au.uiEuclideousNoteSource()
        euclideousSourcePlan = au.uiEuclideousSourcePlan()
        euclideousHoldLatchMode = au.uiEuclideousHoldLatchMode()
        riffMaster = au.uiRiffMaster(); stackMaster = au.uiStackMaster()     // HEADER v2 §1.1 / §2.2: mirror the masters (a host param write lands in the document; this read moves the header)
        drumMaster = au.uiDrumMaster(); swapMaster = au.uiSwapMaster()       // DRUM MASTERS (Paul 2026-12-03): mirror the drum pair from the document on load / preset / restore
        euclideousSoloMask = au.uiEuclideousSoloMask()
        au.setEuclideousSoloLive(soloWords.lane)   // the live word follows the document (a restore / a preset load)
        euclideousPartSoloMask = au.uiEuclideousPartSoloMask()
        au.setEuclideousPartSoloLive(soloWords.part)   // PER-PART SOLO: the same follow
        euclideousMidiInChannelMask = au.uiEuclideousMidiInChannelMask()
        euclideousHostStopBehavior = au.uiEuclideousHostStopBehavior()
        euclideousSameNoteGuard = au.uiEuclideousSameNoteGuard()
        ignoreAllNotesOff = au.uiIgnoreAllNotesOff()
        clashPolicy = au.uiClashPolicy()
        fxCounts = au.uiFxCounts()
        canonEntry = au.uiCanonEntry()
        euclideousChordSets = au.uiEuclideousChordSets()
        euclideousActiveChordSet = au.uiActiveChordSet()
        euclideousRiffs = au.uiEuclideousRiffs()
        euclideousActiveRiff = au.uiEuclideousActiveRiff()
        euclideousRiffPoly = au.uiRiffPoly(); euclideousPolyRiff = au.uiPolyRiff()
        euclideousDrumPadLink = au.uiDrumPadLink(); euclideousDrumPadLatch = au.uiDrumPadLatch(); euclideousDrumPadLock = au.uiDrumPadLock()   // DRUM GRID (2026-12-01 · AMD 2): axes are per-lane (ride `lines`), TONE gone
        euclideousCanonUnit = au.uiCanonUnit()
        euclideousAllChain = au.uiAllChain()   // RESETS V3
        velocityGrid = au.uiVelocityGrid()   // VELOCITY GRID
        gateGrid = au.uiGateGrid(); minNoteMs = au.uiMinNoteMs()   // GATE TAB
        euclideousRibbonSettings = au.uiRibbonSettings()
        euclideousLanesSeq = au.uiEuclideousLanesSeq()
        euclideousFX = au.uiEuclideousFX()
        emitterRatchets = au.uiEmitterRatchets()
        emitterCCs = au.uiEmitterCCs()   // CC tab (Nov 2026)
        euclideousOutputMutes = au.uiEuclideousOutputMutes()   // MUTE TAB (2026-11-02)
        euclideousGridChance = au.uiEuclideousGridChance()     // GRID CHANCE (2026-11-22)
        euclideousRiffsSeq = au.uiEuclideousRiffsSeq()
        euclideousOutputSoloMask = au.uiEuclideousOutputSoloMask()   // OUTPUT SOLO (OUT GRID amendment 1 §3.4)
        if meters.out.tookUp(document: au.documentsReplaced) { outKeysLetGo(another: true) }      // OUT GRID: a session the host loaded while the page was away is another document too
        tellOut()
    }

    // ── presets ──
    func openPresets() {
        outKeysEnd()   // OUT GRID amendment 1 §4.5: a page opening over the panel ends every press
        listPresets()
        currentPreset = au?.uiCurrentPreset() ?? ""
        showPresets = true
    }
    func savePreset(_ name: String) {
        au?.savePreset(named: name)
        listPresets()
        currentPreset = au?.uiCurrentPreset() ?? ""
    }
    /// The user presets LOAD lists. A Mini lists its own mode's alone (FOURFOLD MINIS §9.4; Paul 2026-12-28: "hide them"). Each file has to be read to know, so there that is done behind the list, which stands as it was until it is; the
    /// loader refuses the other mode's too (`loadPreset`). SAVE still asks before it writes over one that isn't shown (`PresetStore.exists`).
    private func listPresets() {
        let all = au?.listPresets() ?? []
        guard FourfoldProduct.current.isMini else { presetList = all; return }
        let files = all.map { (name: $0, url: PresetStore.existingURL(for: $0)) }, m = self.m
        m.presetSearch &+= 1
        let search = m.presetSearch
        DispatchQueue.global(qos: .userInitiated).async {
            let own = files.filter { $0.url.flatMap { try? Data(contentsOf: $0) }.flatMap(PresetStore.decode).map { fourfoldOpens($0) } ?? true }.map(\.name)
            DispatchQueue.main.async { if m.presetSearch == search, m.presetList != own { m.presetList = own } }
        }
    }
    func loadPreset(_ name: String) {
        guard au?.opensPreset(name) ?? true else { return }   // FOURFOLD MINI §2.6: a DRUM preset does nothing at all
        euclideousRecordPresetUndo()   // usability ferry §7.2: "loading a preset" is undoable
        au?.loadPreset(named: name)
        presetLoaded()
    }
    func loadFactoryPreset(_ name: String) {
        euclideousRecordPresetUndo()
        au?.loadFactoryPreset(named: name)
        presetLoaded()
    }
    /// PRESET NEW (2026-12-13): the browser's NEW row — the empty starting session, as one undo step (the same flow as a factory load).
    func loadNewSession() {
        euclideousRecordPresetUndo()
        au?.loadNewSession()
        presetLoaded()
    }
    private func presetLoaded() {
        FourfoldDemoRandom.shared.reseed()   // DEMO MODE §3.4: RANDOM FIXED starts over on every load (FREE never reads it)
        historyMoved(clearStack: false)   // the random session, a queued roll and any open run belong to the document just replaced
        m.loadEpoch &+= 1
        refreshFromDocument()
        refreshTiming()
        currentPreset = au?.uiCurrentPreset() ?? ""
        showPresets = false
        pinUnpinnedRestartChains(beatsPerBar: au?.kernelDiagnostics().beatsPerBar ?? 0)   // a preset arrives un-pinned; pin it NOW, not at the next poll (UNDO-6)
        publish()   // the AU swapped the document; the staging scene still holds the OLD chain until it is composed again
        // UNDO-6: loading what is already there changes nothing — no empty step, and the redo branch it cleared comes back
        var now = euclideousSnapshot(); now.presetPlay = euclideousUndo.past.last?.presetPlay
        if euclideousUndo.past.last?.sceneStep != nil { now.sceneStep = au?.sceneStep(preset: true) }
        euclideousUndo.dropLastStepIfUnchanged(current: now)
    }
    func deletePreset(_ name: String) {
        au?.deletePreset(named: name)
        listPresets()
        currentPreset = au?.uiCurrentPreset() ?? ""
    }

    // ── undo / redo / lane lock (copied from DiagView) ──
    func euclideousSnapshot() -> EuclideousUndoSnapshot {
        EuclideousUndoSnapshot(lines: euclideousLines, riff: euclideousRiff, resetSpanBars: euclideousResetSpanBars,
                                keyRoot: euclideousKeyRoot, keyType: euclideousKeyType,
                                chordSets: euclideousChordSets, activeChordSet: euclideousActiveChordSet,
                                noteSource: euclideousNoteSource, sourcePlan: euclideousSourcePlan,
                                riffs: euclideousRiffs, activeRiff: euclideousActiveRiff,
                                lanesSeq: euclideousLanesSeq, riffsSeq: euclideousRiffsSeq, fx: euclideousFX,
                                holdLatchMode: euclideousHoldLatchMode, emitterRatchets: emitterRatchets,
                                emitterCCs: emitterCCs,
                                outputMutes: euclideousOutputMutes,
                                riffPoly: euclideousRiffPoly, polyRiff: euclideousPolyRiff, canonUnit: euclideousCanonUnit,
                                ribbonSettings: euclideousRibbonSettings, riffMaster: riffMaster, stackMaster: stackMaster, drumMaster: drumMaster, swapMaster: swapMaster,   // HEADER v2 §1.6: the masters are undoable · DRUM MASTERS (2026-12-03): the drum pair too
                                gridChance: euclideousGridChance,   // GRID CHANCE (2026-11-22): the two grids' chance is undoable
                                gateGrid: gateGrid, minNoteMs: minNoteMs,   // GATE TAB §1.6
                                velocityGrid: velocityGrid,   // VELOCITY GRID §1.6: the session velocity grid is undoable
                                allChain: euclideousAllChain, outTaps: meters.out.taps)   // OUT GRID: what its mute taps remember · RESETS V3 (2026-11-24): the document-level ALL reset chain is undoable. DRUM GRID AMD 2 §1.7: no drum-pad field is undoable — the per-lane axis/chance ride `lines`.
    }
    /// Called BEFORE a mutation, with the PRE-mutation live state (`UndoStack.record`'s own documented
    /// contract) — every undoable Euclideous edit funnel (onEdit/onEditRiff/onEditChords/onSetResetSpanBars/
    /// onSetKeyRoot/onSetKeyType, + loadFactoryPreset/loadPreset below) calls this first.
    func euclideousRecordUndo(coalesceKey: String?) {
        applyLandedScene()   // SCENES: a funnel without the lane hook must not record the page as it was before a landing
        euclideousUndo.record(euclideousSnapshot(), coalesceKey: coalesceKey)
    }
    /// A preset load is undoable AND replaces the lanes' PLAY/STOP (UNDO-5): its step carries the flags it has to put back.
    func euclideousRecordPresetUndo() {
        previewEndForLoad()            // review 2026-12-19: a preset loaded during a preview
        var s = euclideousSnapshot()
        s.presetPlay = euclideousPlayFlags(of: euclideousLines)
        s.sceneStep = au?.sceneStep(preset: true)   // SCENES §1.6: a preset replaces the sixteen slots and their settings
        euclideousUndo.record(s, coalesceKey: nil)
    }
    /// VELOCITY GRID §4.3, GATE TAB §4.5, §1.6: one column of one of the two grids; one undo step per gesture (`newStep`), taken at its first change; the default is stored as nil.
    /// Review 2026-12-26: it is set in the grid as it is NOW. The page used to hand over all eight columns as they were when the stroke began, and with them the last scene's over one that had just landed, or over what another window had painted since.
    func setVelGate(_ half: EuclideousVelGateHalf, column: Int, level: Int, newStep: Bool) {
        applyLandedScene()
        if newStep { m.checkpoint.newBurst() }
        let now = half == .gate ? gateGrid : velocityGrid, ng = euclideousVelocityGridSet(now, column: column, level: level)
        guard ng != now else { return }
        if m.checkpoint.take(changed: true) { euclideousRecordUndo(coalesceKey: nil) }
        if half == .gate {
            gateGrid = ng
            au?.editDocument { $0.gateGrid = euclideousGateGridStored(ng) }
        } else {
            velocityGrid = ng
            au?.editDocument { $0.velocityLevels = euclideousVelocityGridStored(ng); $0.velocityGrid = nil }   // GATE TAB §1.2: the 1…4 key; the legacy 1…8 key is never written again
        }
        publish()
    }
    /// UNDO-2: a coalescing key that stays valid only while the edits keep arriving.
    func gestureKey(_ base: String) -> String { m.gestures.key(base, at: CACurrentMediaTime()) }
    /// Which lanes differ between two line arrays, as a bit mask (the funnel's key says which lanes an edit touched).
    func laneBits(_ a: [EuclidLine], _ b: [EuclidLine]) -> Int {
        var bits = 0
        for i in 0..<min(a.count, b.count) where a[i] != b[i] { bits |= 1 << i }
        return bits
    }
    /// The history moved (↶ ↷), or the document it described is gone (a preset, a host project or preset change): end every run, make the next burst take a checkpoint, cancel a random roll or hold that was still queued for the
    /// document just left (UNDO-4), and tell the page (`historyEpoch`) so it drops the random session's baselines. `clearStack` empties the history — for a document replaced behind the page's back (UNDO-3).
    func historyMoved(clearStack: Bool) {
        if clearStack { euclideousUndo = UndoStack<EuclideousUndoSnapshot>() }
        m.gestures.historyMoved(); m.checkpoint.historyMoved()
        let none = EuclideousPendingRollSlots()
        if euclideousPendingRolls.contains(where: { $0 != nil }) { euclideousPendingRolls = none; au?.setEuclideousPendingRolls(none) }
        if euclideousHoldOverrides.contains(where: { $0 != nil }) { euclideousHoldOverrides = none; au?.setEuclideousHoldOverrides(none) }
        m.historyEpoch &+= 1
    }
    /// Apply a restored snapshot. §7.3 ("play/stop... not undoable") is enforced HERE, not at record time —
    /// every per-lane PLAY/STOP and per-mask PLAY/STOP flows through the SAME generic `onEdit` funnel as every
    /// other (undoable) lane setting, so recording can't distinguish them; restoring can, by re-merging the
    /// CURRENT live values for exactly those two sub-fields back over whatever the snapshot itself carries.
    func euclideousApply(_ s: EuclideousUndoSnapshot) {
        var lines = s.lines
        if let play = s.presetPlay {
            euclideousApplyPlayFlags(play, to: &lines)       // UNDO-5: a step that is a preset load puts the lanes' PLAY/STOP back too
        } else {
            for i in lines.indices where i < euclideousLines.count {
                lines[i].enabled = euclideousLines[i].enabled
                if var m = lines[i].mask { m.enabled = euclideousLines[i].mask?.enabled ?? m.enabled; lines[i].mask = m }
            }
        }
        // LANE LOCK §9.2: restoring a step never moves a locked lane's lock fields (and the locks themselves are not in a step at all)
        lines = euclideousLockMergeForUndo(restored: lines, current: euclideousLines, locked: euclideousLocks.map { $0.isLocked })
        lines = euclideousNormalizeTrades(lines).lines   // ANSWER 6.5: an undo result goes through normalizeTrades too (a step recorded from a consistent state restores one; this is the net)
        setEuclideousLines(lines)
        euclideousRiff = s.riff
        euclideousResetSpanBars = s.resetSpanBars
        euclideousKeyRoot = s.keyRoot
        euclideousKeyType = s.keyType
        euclideousChordSets = s.chordSets
        euclideousActiveChordSet = s.activeChordSet
        euclideousNoteSource = s.noteSource
        euclideousSourcePlan = s.sourcePlan
        euclideousRiffs = s.riffs
        euclideousActiveRiff = s.activeRiff
        euclideousRiffPoly = s.riffPoly; euclideousPolyRiff = s.polyRiff
        euclideousCanonUnit = s.canonUnit
        euclideousRibbonSettings = s.ribbonSettings
        euclideousLanesSeq = s.lanesSeq
        euclideousRiffsSeq = s.riffsSeq
        euclideousFX = s.fx
        emitterRatchets = s.emitterRatchets
        emitterCCs = s.emitterCCs
        euclideousOutputMutes = s.outputMutes
        meters.out.taps = s.outTaps           // OUT GRID: a mute this puts back still knows what it covers
        euclideousGridChance = s.gridChance   // GRID CHANCE (2026-11-22): restore the two grids' chance
        euclideousAllChain = s.allChain   // RESETS V3 (2026-11-24): restore the document-level ALL reset chain
        velocityGrid = s.velocityGrid   // VELOCITY GRID §1.6
        gateGrid = s.gateGrid; minNoteMs = s.minNoteMs   // GATE TAB §1.6
        euclideousHoldLatchMode = s.holdLatchMode
        riffMaster = s.riffMaster; stackMaster = s.stackMaster   // HEADER v2 §1.6: restore the masters (undo/redo)
        drumMaster = s.drumMaster; swapMaster = s.swapMaster     // DRUM MASTERS (2026-12-03): restore the drum pair too
        // DRUM GRID AMD 2 §1.7: LINK / LATCH / LOCK are not undoable (left as they are); the per-lane axis/chance ride the `lines` restore above.
        if let st = s.sceneStep, let mv = st.seqMove { au?.seqMove(mv, to: st.seqBoxes ?? FourfoldSeqBoxes()) }   // SEQ v2 §1.7: undoing an insert or a remove moves the playing row back with its rows
        au?.editDocument {
            $0.euclideousLines = lines; $0.euclideousRiff = s.riff; $0.euclideousResetSpanBars = s.resetSpanBars
            $0.euclideousKeyRoot = s.keyRoot; $0.euclideousKeyType = s.keyType;
            $0.euclideousChordSets = s.chordSets; $0.activeChordSet = s.activeChordSet
            $0.euclideousNoteSource = s.noteSource
            $0.euclideousSourcePlan = s.sourcePlan
            $0.riffs = s.riffs; $0.activeRiff = s.activeRiff
            $0.riffPoly = s.riffPoly ? true : nil; $0.polyRiff = s.polyRiff   // POLY RIFF: false / nothing stored restores "nil"
            $0.euclideousCanonUnit = s.canonUnit == .passes ? nil : s.canonUnit   // CHORD CANON: the default restores "nil"
            $0.ribbonSettings = s.ribbonSettings == .defaults ? nil : s.ribbonSettings   // RIBBON SETTINGS: the defaults restore "nil"
            $0.euclideousLanesSeqOn = s.lanesSeq.on; $0.euclideousLanesSeqRate = s.lanesSeq.rate
            $0.euclideousLanesSeqLen = s.lanesSeq.len; $0.euclideousLanesSeqCells = s.lanesSeq.cells
            $0.euclideousRiffsSeqOn = s.riffsSeq.on; $0.euclideousRiffsSeqRate = s.riffsSeq.rate
            $0.euclideousRiffsSeqLen = s.riffsSeq.len; $0.euclideousRiffsSeqCells = s.riffsSeq.cells
            $0.euclideousFX = s.fx
            $0.euclideousEmitterRatchets = s.emitterRatchets.isAllDefault ? nil : s.emitterRatchets   // all-default restores "nothing stored"
            $0.euclideousEmitterCCs = s.emitterCCs.isAllDefault ? nil : s.emitterCCs   // CC tab: all-default restores "nothing stored"
            $0.euclideousOutputMutes = s.outputMutes.isAllDefault ? nil : s.outputMutes   // MUTE TAB: all-default restores "nothing stored"
            $0.euclideousGridChance = s.gridChance.isAllDefault ? nil : s.gridChance   // GRID CHANCE: all 100 restores "nothing stored"
            $0.euclideousAllChain = s.allChain.isEmpty ? nil : s.allChain   // RESETS V3: an empty chain restores "nothing stored"
            $0.velocityLevels = euclideousVelocityGridStored(s.velocityGrid); $0.velocityGrid = nil   // VELOCITY GRID §1.6 / GATE TAB §1.2: the default restores "nothing stored"
            $0.gateGrid = euclideousGateGridStored(s.gateGrid)   // GATE TAB §1.6
            $0.minNoteMs = s.minNoteMs == euclideousMinNoteMsDefault ? nil : s.minNoteMs   // GATE TAB §1.6
            $0.euclideousHoldLatchMode = s.holdLatchMode
            $0.riffMaster = s.riffMaster ? nil : false; $0.stackMaster = s.stackMaster ? nil : false   // HEADER v2 §1.6: ON restores "nil" (default), OFF explicit
            $0.drumMaster = s.drumMaster ? nil : false; $0.swapMaster = s.swapMaster ? nil : false   // DRUM MASTERS (2026-12-03): same ON=nil / OFF=false
            // DRUM GRID AMD 2 §1.7: no drum-pad field is baked back by undo (LINK/LATCH/LOCK not undoable; per-lane axis/chance ride `euclideousLines`).
            s.sceneStep?.apply(to: &$0)   // SCENES: the slots, the active scene and (a preset step) their settings; a scene load's step: the solos as they were before it (OUT GRID amendment 1 §3.12)
        }
        if s.sceneStep?.solos != nil { solosFollowDocument() }
        historyMoved(clearStack: false)
        publish()
    }
    /// SEQ v2: the marker that takes a step back the other way carries what the step carries — the SEQ switch as it is now (§1.6, §1.8, §4.7), and the row move turned round (§1.7).
    private func sceneMirrorStep(_ st: FourfoldSceneStep, onto current: inout EuclideousUndoSnapshot) {
        if st.solos != nil, let au { current.sceneStep?.solos = FourfoldSceneSolos(document: au.uiSceneDocument()) }   // OUT GRID amendment 1 §3.12: …and the solos as they are now, for a scene load's step
        if st.seqSwitch != nil { current.sceneStep?.seqSwitch = au?.uiSeqOn() ?? false }
        current.sceneStep?.seqMove = st.seqMove?.inverse
    }
    func euclideousUndoAction() {
        guard !(au?.seqRecArmed ?? false) else { return }               // SEQ v2 §1.8: undo and redo wait for the take (undoing a scene load would change the scene with no landing to record)
        applyLandedScene()
        var current = euclideousSnapshot()
        if let st = euclideousUndo.past.last?.sceneStep { current.sceneStep = au?.sceneStep(preset: st.settings != nil); current.sceneStep?.boxesOnly = st.boxesOnly; sceneMirrorStep(st, onto: &current) }   // SCENES: ↷ puts the slots and the active scene back too (a box edit: the boxes only)
        if euclideousUndo.past.last?.presetPlay != nil { current.presetPlay = euclideousPlayFlags(of: euclideousLines) }   // ↷ must be able to put the preset's flags back
        guard let prev = euclideousUndo.undo(current: current) else { return }
        if prev.sceneStep?.seqSwitch != nil { au?.seqHistoryApplied() }   // review 2026-12-20: the "started by hand" latch belonged to what is being undone
        euclideousApply(prev)
    }
    func euclideousRedoAction() {
        guard !(au?.seqRecArmed ?? false) else { return }
        applyLandedScene()
        var current = euclideousSnapshot()
        if let st = euclideousUndo.future.last?.sceneStep { current.sceneStep = au?.sceneStep(preset: st.settings != nil); current.sceneStep?.boxesOnly = st.boxesOnly; sceneMirrorStep(st, onto: &current) }
        if euclideousUndo.future.last?.presetPlay != nil { current.presetPlay = euclideousPlayFlags(of: euclideousLines) }
        guard let next = euclideousUndo.redo(current: current) else { return }
        if next.sceneStep?.seqSwitch != nil { au?.seqHistoryApplied() }
        euclideousApply(next)
    }

    // MARK: LANE LOCK (ferry 2026-10-21) — the page's side of the snap back
    /// The lanes a finger is on, and the revisions, straight to the render thread (BEFORE any publish, so "an edit is on its way" is true from the moment the document changes).
    func pushLockLive() {
        var held: UInt8 = 0
        for i in 0..<4 where euclideousLockTouches[i] > 0 { held |= 1 << UInt8(i) }
        au?.setEuclideousLockLive(held: held, revs: euclideousLockRevs)
    }
    /// The page is on screen, for the first time or again.
    private func pageIsBack() {
        FourfoldBuildMeter.start(); FourfoldFramePace.start()      // once each, whoever is first
        // FOURFOLD CONTROLLER (review 2026-12-26): SwiftUI can make a part of the page while its window is away (its instance has come back). It is as much away as the window is.
        if alone != nil, !visibility.onScreen { m.windows.went(place); return }
        if !m.windows.any { appActive = true }                    // the notifications that say so are heard by the views, and there was none: what the state last heard may be an hour old
        m.windows.came(place, whole: alone == nil)
        let first = alone == nil && !m.everShown
        if alone == nil {
            m.everShown = true
            #if DEBUG
            au?.pageShown = true
            #endif
        }
        drawAgainSoon()
        guard !m.windows.others(than: place) else {               // another window shows it already: what the page holds is as it is now, and a finger may be on it there
            if first { tellFreeRun() }                            // (…but KEEP PLAYING is for the page's own window to say, and this is it; review 2026-12-26)
            return
        }
        takeUp()
        refreshTiming()
        if let nd = au?.kernelDiagnostics().withPageTempo() { meters.syncBeat(nd.beat, tempo: nd.tempo, playing: nd.effectivePlaying, at: Date()) }   // the song may have moved on with the window closed: the page's first picture has the ranks and the next chord of where it stands NOW (the 4 Hz poll would take the beat up without drawing it)
        publish()   // the first sound does not wait for the 4 Hz resync to notice a difference
    }
    /// The page has been away, and what it holds is made what its document holds now.
    private func takeUp() {
        let seen = m.documentSeen, shown = euclideousSnapshot()
        refreshFromDocument()
        // UNDO-3, review 2026-12-24: the host has put another document in while the page was away. As when that happens behind an open page (`slowPoll`), the history was the other one's: ↶ would have brought its lanes into this one.
        if let seen, seen != m.documentSeen, shown != euclideousSnapshot() { historyMoved(clearStack: true); m.loadEpoch &+= 1; FourfoldDemoRandom.shared.reseed() }
    }
    /// FOURFOLD CONTROLLER (2026-12-26): a window that does not show this instance's page has something to ask of it. `what` gets the page itself, its one state and its own functions, the ones its own tab and buttons call. While no window shows the page it
    /// first takes up its document, as it does when its window opens, so that an undo step holds what really was there; what it finds there is playing already, and it sends nothing for it. Nothing is mounted or drawn.
    static func ask(_ au: FourfoldAudioUnit, _ what: (FourfoldRootView) -> Void) {
        dispatchPrecondition(condition: .onQueue(.main))
        let page = FourfoldRootView(au: au)
        page.m.unseen = !page.m.windows.any; defer { page.m.unseen = false }
        if page.m.unseen {
            page.takeUp()
            let bar = au.kernelDiagnostics().beatsPerBar
            if bar > 0 { au.setRestartBarBeats(bar); page.pinUnpinnedRestartChains(beatsPerBar: bar) }      // as `slowPoll` does a moment after a window opens: a scene captured without them would read "edited" for good
        }
        what(page)
    }
    /// A lane strip drawn while its window is still opening can stay on the screen at the size the page had before the host gave it its own: it IS drawn again at the right size, but that one picture is lost on its way to the screen (iPadOS 26, not 17 or 18;
    /// 2026-12-26, seen in a log of every drawing). While nothing plays, nothing draws it another time, so the page is drawn again as the window settles. In the Mini since 2026-12-25, in Fourfold since the day after, on Paul's word. `mini-host.sh` counts the
    /// openings that go wrong.
    private func drawAgainSoon() {
        for t in [0.25, 1, 2] { DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak m] in m?.objectWillChange.send() } }
    }
    /// The page has gone, and every finger with it: nothing goes on sounding as if it were still held. `removed`: SwiftUI took the page away. A host may only HIDE it when its window closes; no disappearance is reported then, and perhaps no lift
    /// either (Paul 2026-12-23: a STACK cell held at such a moment stayed the lane's only note).
    private func pageHasGone(removed: Bool) {
        m.windows.went(place); m.holds.gone(place)
        if alone != nil { onAlonePerforming(0) }
        #if DEBUG
        if alone == nil { au?.pageShown = false; if removed { au?.pageRoads = nil } }
        #endif
        tellHolds()
        guard alone == nil || !m.windows.any else { return }           // a part of the page by itself: the rest is still there
        m.sceneTouches = 0
        if removed, fourfoldScenesEnabled, m.seqTab.picker || m.seqTab.previewBusy { pickerLeave(); tellHolds() }   // SEQ ferry 2 §3.6: the page closing leaves the picker (which publishes: the document's own solos have the last word)
        if fourfoldScenesEnabled { au?.setSceneHeld(false) }          // …and the audio unit, which lands scenes with the window closed, is told that no finger is on this one
    }
    // ── what fingers hold (`FourfoldHolds`): each view of the page by itself, and the engine is told what all of them hold ──
    @discardableResult private func hold(_ change: (inout FourfoldHolds.Held) -> Void) -> FourfoldHolds.Held {
        m.holds.change(place, in: visibility, whole: alone == nil, change)
        if alone != nil { onAlonePerforming(m.holds.held(place).performing) }
        return m.holds.all
    }
    /// A window has gone, and its fingers with it: what is held now is what the fingers in the others hold. (None: nothing; the kernel must not go on holding it with no page to stop it.)
    private func tellHolds() {
        let h = m.holds.all, solos = (euclideousSoloHeld, euclideousPartSoloHeld)
        // LANE SOLO: a page that goes away takes any finger-held solo with it — the render thread keeps only the LATCHED mask.
        // Review 2026-12-19: the latched masks are read from the DOCUMENT here — a page hidden while the host restored a session still mirrors the session before it, and must not put that one's solo back.
        let latchedSolo = au?.uiEuclideousSoloMask() ?? euclideousSoloMask, latchedPartSolo = au?.uiEuclideousPartSoloMask() ?? euclideousPartSoloMask
        // OUT GRID amendment 1 §4.5: …and its M and S keys. What is left held is what the other windows' fingers hold.
        let keys = OutKeysHeld(keys: h.outKeys), keysMoved = keys != m.outKeysHeld
        var latched = outKeysDoc; latched.laneSolo = latchedSolo; latched.partSolo = latchedPartSolo
        let shown = keys.holdsSolo ? latched.showing(keys) : latched
        let solo = euclideousSoloEffective(latched: shown.laneSolo, held: h.solo), part = euclideousPartSoloEffective(latched: shown.partSolo, held: h.parts)
        if keysMoved { m.outKeysHeld = keys; au?.setOutKeysHeld(keys, compose: !m.windows.any) }
        euclideousSoloHeld = h.solo; au?.setEuclideousSoloLive(solo)
        euclideousPartSoloHeld = h.parts; au?.setEuclideousPartSoloLive(part)   // PER-PART SOLO: the same
        euclideousLockTouches = h.locks   // LANE LOCK: a finger the page never saw lift must not hold a lane forever
        adoptOffPageLockRevs()
        pushLockLive()
        if fourfoldScenesEnabled { au?.setSceneChainLive(soloMask: solo, partSoloMask: part, lockRevs: euclideousLockRevs, soloHeld: h.solo, partSoloHeld: h.parts) }
        if euclideousTestLane != h.test { euclideousTestLane = h.test }
        au?.setHeldFingers(h)   // INPUTS TEST, NOTES AUDITION, DRUM POOL HOLD, DRUM HOLD §1.4, the ribbons
        if m.windows.any, solos != (h.solo, h.parts) || keysMoved { publish() }
    }
    /// The host has put a window away. Its view hears of it as SwiftUI updates it, which a hidden view may not be; so whoever holds the window says it here as well: a cell held as it closes must not stay the only one that sounds.
    static func letGo(_ au: FourfoldAudioUnit, of window: FourfoldViewVisibility) {
        let page = FourfoldRootView(au: au); page.m.holds.gone(window: window); page.tellHolds()
    }
    func bumpLockRev(_ lane: Int) { euclideousLockRevs = EuclideousLockLive.bumped(euclideousLockRevs, lane: lane) }
    /// Review 2026-12-19: the audio unit moved a revision while the page was not looking (a host parameter on a locked lane, a document replaced with the window closed). Start from ITS number, so the bump the
    /// resync is about to make differs from the one a landed snap is held under. Called only where the page has no bump of its own waiting to be published (the 4 Hz resync, the page opening or closing).
    func adoptOffPageLockRevs() { if let r = au?.takeOffPageLockRevs() { euclideousLockRevs = r; pushLockLive() } }
    /// THE one way the mirror of `euclideousLines` changes: a locked lane whose line changes gets its revision bumped, so the render thread never mistakes a stale snapshot for a settled one (6.4).
    func setEuclideousLines(_ new: [EuclidLine]) {
        let old = euclideousLines
        for i in 0..<min(4, old.count, new.count) where old[i] != new[i] && euclideousLocks[i].isLocked { bumpLockRev(i) }
        euclideousLines = new
        pushLockLive()
    }
    /// A lock write (lock / capture / unlock / grid / a preset's locks arriving): the lane's revision moves with it, so the render thread drops any landed-snap override and reads the new snapshot.
    func setEuclideousLocks(_ new: [EuclideousLaneLock], persist: Bool) {
        for i in 0..<min(4, new.count, euclideousLocks.count) where new[i] != euclideousLocks[i] { bumpLockRev(i) }
        euclideousLocks = new
        if persist { au?.editDocument { $0.euclideousLocks = new } }
        pushLockLive()
    }
    /// 6.8 / D3: the render thread has switched lane(s) back to L at a grid line — write L into the document as ONE change (no undo), ring the card. Called by the 30 Hz poll, at the head of every edit funnel (so an edit
    /// after a snap lands on L, not on the stale deviated line) and when the page opens.
    func applyLandedLockSnaps(ring: Bool = true) {
        applyLandedScene()   // SCENES: the same duty for a landed scene, at the same places (the head of every edit funnel, the poll, the page opening)
        guard let au, holdsTheDocument() else { return }
        let seq = au.pollEuclideousLockSnapSeq()
        guard seq != euclideousLockAppliedSeq else { return }
        var lines = euclideousLines
        var changed = false
        for lane in 0..<4 where EuclideousLockLive.rev(seq, lane: lane) != EuclideousLockLive.rev(euclideousLockAppliedSeq, lane: lane) {
            guard lane < lines.count, euclideousLocks[lane].isLocked, let L = euclideousLocks[lane].state else { continue }
            let before = lines[lane]
            L.applied(to: &lines[lane])
            if lines[lane] != before { changed = true }
            if ring { euclideousLockRingStart[lane] = Date() }
        }
        euclideousLockAppliedSeq = seq
        if changed {
            setEuclideousLines(lines)
            au.editDocument { $0.euclideousLines = lines }
            publish()
        }
    }
    /// LOADED LANES PLAY (2026-12-24): a host has loaded another session since the page last read the document (it looks four times a second), so what the page holds is the OLD session's: a snap of its lanes written down now would put them into
    /// the new one. So the page reads the new document first. False when it can't: it is away, and writes nothing.
    private func holdsTheDocument() -> Bool {
        guard let au else { return false }
        if m.documentSeen != au.documentsReplaced { slowPoll() }
        return m.documentSeen == au.documentsReplaced
    }
    /// 6.5: the page is not running — there are no lines to wait for, so a deviated lane nobody is touching goes back to L at once.
    func applyLockStoppedRule() {
        guard holdsTheDocument(), !d.effectivePlaying, euclideousLocks.contains(where: { $0.isLocked }) else { return }
        var lines = euclideousLines
        var changed = false
        for lane in 0..<4 where lane < lines.count {
            guard euclideousLocks[lane].isLocked, let L = euclideousLocks[lane].state else { continue }
            if euclideousLockSnapsNow(deviated: euclideousLockDeviated(line: lines[lane], from: L), held: euclideousLockTouches[lane] > 0, running: false) {
                L.applied(to: &lines[lane]); changed = true
                euclideousLockRingStart[lane] = Date()
            }
        }
        if changed {
            setEuclideousLines(lines)
            au?.editDocument { $0.euclideousLines = lines }
            publish()
        }
    }
    /// The lock card's / badge's commands (7.1–7.4): document writes with no undo step. Chains are pinned by the main-thread migration within a quarter second of a load, so L captured here is already on the chain model.
    func lockCommand(_ lane: Int, _ cmd: EuclideousLockCommand) {
        guard (0..<4).contains(lane), lane < euclideousLines.count else { return }
        applyLandedLockSnaps()
        var locks = euclideousLocks
        let line = euclideousLines[lane]
        switch cmd {
        case .lock:
            locks[lane] = EuclideousLaneLock.locking(line, grid: locks[lane].gridResolved)
        case .capture:
            locks[lane] = EuclideousLaneLock.locking(line, grid: locks[lane].gridResolved)   // L = what is playing now, lockOn true, nothing left to snap
            euclideousLockRingStart[lane] = Date()
        case .unlock:
            locks[lane].on = false; locks[lane].state = nil                                      // what is playing stays, even if it was deviated
            m.holds.unlock(lane); euclideousLockTouches[lane] = 0                                 // no finger is "held" on an unlocked lane (a touch counted before the unlock must not outlive it)
        case .setGrid(let g):
            locks[lane].grid = g
        }
        setEuclideousLocks(locks, persist: true)
        publish()
    }
    /// A finger goes down on / lifts from a lock-field control of `lane` (6.2). Several touches: held until the last lifts. At the lift, a stopped page puts the lane straight back (6.5).
    func lockHeld(_ lane: Int, _ down: Bool) {
        guard (0..<4).contains(lane) else { return }
        euclideousLockTouches = hold { h in h.locks[lane] = max(0, h.locks[lane] + (down ? 1 : -1)) }.locks
        pushLockLive()
        if !down && euclideousLockTouches[lane] == 0 { applyLockStoppedRule() }
    }

    // MARK: SCENES (ferry 2026-12-17) — the page's side: taps, captures, and writing a landed scene down
    /// Where the header ends on screen: a finger up there writes no scene field (the masters, presets, transport).
    func sceneHeaderFoot(_ size: CGSize) -> CGFloat {
        let fit = euclideousScaleToFit(size)
        return fit.origin.y + euclideousPageLayout(size: fit.renderSize).strip.minY * fit.scale
    }
    /// §3.4: is a finger holding a revert off? Straight to the render thread — called at the touch itself too, so a finger that lands on a slot just before a line keeps what it is about to capture.
    func sceneHoldNow() -> Bool {
        let held = fourfoldSceneHeld(touches: m.sceneTouches, performance: m.holds.performingOnThePage)
        au?.setSceneHeld(held)
        return held
    }
    /// ~30 Hz: the page's half. SEQ ferry 1 §4.1: the audio unit schedules and writes every landing itself; the page reads what landed, keeps its history right and follows.
    func sceneTick() {
        guard fourfoldScenesEnabled, let au else { return }
        sceneDrain()
        let rev = au.sceneRev
        if rev != m.sceneSeenRev {
            m.sceneSeenRev = rev
            m.sceneEdited = au.uiSceneEdited()
            refreshSceneTab()
        }
        let start = au.uiSceneStartBeat(); if start != m.sceneStartBeat { m.sceneStartBeat = start }
        let chords = au.uiSceneChords(); if chords != m.sceneChords { m.sceneChords = chords }
        _ = sceneHoldNow()
        lookAtEmitters()
        let q = au.sceneQueued; if m.sceneTab.queued != q { m.sceneTab.queued = q }
        let s = au.uiSeqTab(); if s != m.seqTab { m.seqTab = s }                    // SEQ ferry 2: the playing box and a waiting jump move with the host, not with the document
        // v2 §3.2: the picker is open exactly while a row is selected in the editor (and the page is on screen). The page says it is still here each tick; a picker the audio unit closed on its own
        // (the page was silent for a second) is opened again, and one nobody wants any more is left (§3.6 (d): random and lock mode, the window going away).
        let wantPicker = m.seqEditor.picking && !m.scenePaused && uiAppeared && appActive && s.rec == nil
        if s.picker { if wantPicker { au.pickerKeepAlive() } else { pickerLeave() } }
        else if wantPicker { au.pickerSetOpen(); refreshSceneTab() }
        previewHistoryBack()
    }
    /// A landing the audio unit has made and the page has not followed yet: do it now, before anything reads or records the page.
    func applyLandedScene() {
        guard fourfoldScenesEnabled, !m.sceneCommitting, let au else { return }
        au.sceneSettle()                                           // a landing the audio unit's clock has not seen yet (it is up to a tick behind) is written down first: what follows must act on the document as it sounds
        guard au.scenePending else { return }
        sceneDrain()
    }
    /// The landings written since the page last looked, oldest first. A load is one undo step — the page as it was before it, marked; a revert is no step and takes back the steps it undid (§3.6). Then the mirrors follow, once.
    private func sceneDrain() {
        guard let au, !m.sceneCommitting else { return }
        let log = au.takeSceneLog()
        guard !log.isEmpty else { return }
        guard m.scenePageLoaded, m.documentSeen == au.documentsReplaced else { return }   // the page has never read the document (or not this one: a host loaded it behind a closed window): it has no history to keep right, and loads everything when it opens
        m.sceneCommitting = true; defer { m.sceneCommitting = false }
        var cur = euclideousSnapshot()
        for e in log {
            if e.kind == .load || e.kind == .take { var st = cur; st.sceneStep = e.before; euclideousUndo.record(st, coalesceKey: nil) }   // SEQ v2 §1.8: a finished take is one step too — the sequence and the switch as they were
            else if e.kind == .preview || e.kind == .rec { }           // SEQ ferry 2 §3.9: no undo step, and the history is left alone (v2 D12: a take's first line is the same scene starting again)
            else if e.kind == .restore {                               // the copy is back: the steps recorded while the preview showed stay, with the copy's scene inside them (review 2026-12-19)
                if let b = m.previewBefore {
                    euclideousUndo.rewrite(past: fourfoldPreviewHistory(before: b.past, now: euclideousUndo.past, current: cur, scene: e.fields, active: b.active), future: euclideousUndo.future)
                    m.previewBefore = nil
                }
            }
            else if e.kind == .revert, m.previewBefore != nil { }      // a revert of the PREVIEWED scene: the copy's return settles those steps
            else {
                let h = fourfoldSceneRewriteHistory(past: euclideousUndo.past, future: euclideousUndo.future, current: cur, scene: e.fields)
                euclideousUndo.rewrite(past: h.past, future: h.future)
            }
            cur = cur.withSceneFields(e.fields)
        }
        sceneAdopt()
    }
    /// §2.1 / §2.5: one undo step, marked so a revert never reaches past it.
    private func sceneRecordStep(_ before: FourfoldSceneStep? = nil, boxesOnly: Bool = false, seqSwitch: Bool? = nil, undoes move: FourfoldSeqMove? = nil, coalesceKey: String? = nil) {
        var s = euclideousSnapshot(); s.sceneStep = before ?? au?.sceneStep(preset: false)
        if boxesOnly { s.sceneStep?.boxesOnly = true }                 // review 2026-12-19: a box edit is no scene boundary — undoing it must never put an old scene back
        s.sceneStep?.seqSwitch = seqSwitch; s.sceneStep?.seqMove = move?.inverse
        euclideousUndo.record(s, coalesceKey: coalesceKey)
    }
    /// The document has a scene in it: the page's mirrors follow in the same turn (a difference at the 4 Hz resync would clear the history), then one publish.
    private func sceneAdopt() {
        guard let au else { return }
        historyMoved(clearStack: false); meters.out.forgetTaps()
        setEuclideousLines(au.uiEuclideousLines())
        euclideousRiff = au.uiEuclideousRiff(); euclideousRiffs = au.uiEuclideousRiffs(); euclideousActiveRiff = au.uiEuclideousActiveRiff(); euclideousRiffPoly = au.uiRiffPoly(); euclideousPolyRiff = au.uiPolyRiff()
        euclideousGridChance = au.uiEuclideousGridChance(); velocityGrid = au.uiVelocityGrid(); gateGrid = au.uiGateGrid(); minNoteMs = au.uiMinNoteMs(); euclideousAllChain = au.uiAllChain()
        euclideousKeyRoot = au.uiEuclideousKeyRoot(); euclideousKeyType = au.uiEuclideousKeyType()
        euclideousOutputMutes = au.uiEuclideousOutputMutes(); emitterRatchets = au.uiEmitterRatchets(); emitterCCs = au.uiEmitterCCs()
        euclideousSourcePlan = au.uiEuclideousSourcePlan(); euclideousNoteSource = au.uiEuclideousNoteSource()
        euclideousChordSets = au.uiEuclideousChordSets()
        solosFollowDocument()                                      // OUT GRID amendment 1 (revised 2026-12-30) §3.10: a scene holds every S
        m.sceneStartBeat = au.uiSceneStartBeat(); m.sceneChords = au.uiSceneChords()
        if !m.unseen { publish() }
        m.sceneEdited = au.uiSceneEdited(); refreshSceneTab()
    }
    /// The three latched solo masks are the document's (a scene has landed, or a scene load has been undone), and the two live words follow them.
    private func solosFollowDocument() {
        guard let au else { return }
        let was = outKeysMasks.showing(m.outKeysHeld)
        euclideousSoloMask = au.uiEuclideousSoloMask(); euclideousPartSoloMask = au.uiEuclideousPartSoloMask(); euclideousOutputSoloMask = au.uiEuclideousOutputSoloMask()
        publishSoloLive(after: was)
    }
    private func refreshSceneTab() {
        guard let au else { return }
        var t = au.uiSceneTab(); t.queued = au.sceneQueued
        if t != m.sceneTab { m.sceneTab = t }
        let s = au.uiSeqTab(); if s != m.seqTab { m.seqTab = s }
        // Review 2026-12-21: a FROM is chosen for a FILLED row whose scene's slot is filled, outside a take. Anything that ends that (an undo, a redo, a session, a take) ends the choosing with it.
        if m.seqEditor.choosingFrom != nil, !(m.seqEditor.row.map { s.boxes[$0].filled && s.boxes[$0].slotFilled } ?? false) || s.rec != nil { m.seqEditor.choosingFrom = nil }
    }
    /// EMITTER TOGGLES ON THE CONTROLLER §5.1: what a Controller has put out, as of now.
    private func lookAtEmitters() { if let au { let e = FourfoldEmittersSeen(au.emitters); if e != m.emittersSeen { m.emittersSeen = e } } }
    func sceneTap(_ slot: Int) {
        guard fourfoldScenesEnabled, let au, !m.scenePaused, au.uiScene(slot) != nil else { return }   // §2.2: an empty slot does nothing
        applyLandedScene()
        au.sceneTap(slot)
        applyLandedScene()                                         // stopped, it has loaded already
        let q = au.sceneQueued; if m.sceneTab.queued != q { m.sceneTab.queued = q }
    }
    func sceneCapture(_ slot: Int) {
        guard fourfoldScenesEnabled, let au, !m.scenePaused, !au.previewActive else { return }     // D8 (review 2026-12-20): nothing is captured while the document holds a preview — showing, or its copy still on its way back
        applyLandedScene()
        applyLandedLockSnaps()
        sceneRecordStep()
        au.editDocument { fourfoldCaptureScene(slot, in: &$0) }
        m.gestures.historyMoved(); m.checkpoint.historyMoved()
        m.sceneEdited = false; refreshSceneTab()
    }
    // SEQ ferry 1 §5 (dev): the switch is no undo step (§2.4); SEQ TEST is one, and turns the sequence on.
    func seqSetOn(_ on: Bool) {
        guard fourfoldScenesEnabled, let au else { return }
        applyLandedScene()
        au.seqSetOn(on)
        refreshSceneTab()
    }
    /// SEQ v2 §1.8: REC — arm, or end the take. The audio unit owns the take; the page follows what it reads back.
    func seqRecToggle() {
        guard fourfoldScenesEnabled, let au, !m.scenePaused else { return }
        if !au.seqRecArmed, m.seqEditor.row != nil { seqDeselect() }                               // v2 §3.2: REC is not on screen while a row is selected — armed from the SEQ tab, the row is let go first
        let wasArmed = au.seqRecArmed
        applyLandedScene()
        au.seqRecToggle()
        applyLandedScene()                                         // a finished take is written and logged: its undo step is recorded now
        if !wasArmed, au.seqRecArmed { seqEditorOpen() }           // Paul 20 Dec 2026: arming REC shows the editor at once, so the take is seen being written (no-op if it is open)
        refreshSceneTab()
    }
    /// SEQ v2 §4.7 — BUILD: one row per filled scene slot, in slot order, 4 bars each, next none, and SEQ on. One undo step, which also puts the switch back.
    func seqBuild() {
        guard fourfoldScenesEnabled, let au, !au.seqRecArmed else { return }
        applyLandedScene()
        sceneRecordStep(boxesOnly: true, seqSwitch: au.uiSeqOn())                 // v2 §4.7: undoing BUILD puts the switch back too
        au.editDocument { $0.fourfoldSeqBoxes = fourfoldSeqTestBoxes(filled: $0.fourfoldSeqFilled) }
        au.seqSetOn(true)
        au.seqHandStarted()                                                       // review 2026-12-20: a hand start even when the switch was already on (§1.6 — the first load is one undo step)
        m.gestures.historyMoved(); m.checkpoint.historyMoved()
        refreshSceneTab()
    }
    /// SEQ ferry 2: everything the SEQ tab asks for.
    func seqAction(_ a: FourfoldSeqAction) {
        guard fourfoldSeqEnabled else { return }                                      // OUT GRID §6.4: SEQ is in no build — no view asks, and none would be answered
        switch a {
        case .run(let on): seqSetOn(on)                                               // §1.7: not an undo step
        case .bars(let b): seqEdit(.bars(box: b))
        case .next(let b, let t): seqEdit(.next(box: b, tapped: t))
        case .clear(let b): seqEdit(.clear(box: b))
        case .jump(let b): applyLandedScene(); au?.seqJumpTap(b); refreshSceneTab()   // §2.2: not an undo step (v2 §1.4: a pad with SEQ off turns the sequence on)
        case .pickerOpen: au?.pickerSetOpen(); refreshSceneTab()
        case .pickerLeave: pickerLeave()
        case .pickerTap(let slot, let box): if m.seqTab.preview == slot { pickerSet(box: box, slot: slot) } else { pickerPreview(slot) }
        // SEQ v2 §4: the playing tab. None of these is an undo step but BUILD and a finished take.
        case .hold(let on): au?.seqSetHold(on); refreshSceneTab()
        case .skip: au?.seqSkip(); refreshSceneTab()
        case .jumpWhen(let w): au?.seqSetJumpWhen(w); refreshSceneTab()
        case .build: seqBuild()
        case .rec: seqRecToggle()
        case .edit: seqEditorOpen()
        // SEQ MODE §1.1: EDIT opens and closes the editor
        case .editToggle: if m.seqEditor.open { seqEditorClose() } else { seqEditorOpen() }
        // §4.4: a tap on a scene in the grid — a row selected: the picker's first tap previews, the second sets; nothing selected, or a take: it loads as a tap on the SCENES tab does
        case .gridTap(let slot):
            switch fourfoldSeqGridTap(slot, m.seqEditor, m.seqTab) {
            case .pick(let s, let r): if m.seqTab.preview == s { pickerSet(box: r, slot: s) } else { pickerPreview(s) }
            case .from(let s, let r, let lane): if m.seqTab.preview == s { fromSet(box: r, lane: lane, slot: s) } else { pickerPreview(s, from: (r, lane)) }   // §6.2: the first tap previews, the second sets the lane's source
            case .load(let s): sceneTap(s)
            }
        // §6.2: a lane's FROM button starts choosing its source (a second tap, or the cross, ends it and keeps the row selected)
        case .fromTap(let lane):
            guard let r = m.seqEditor.row, m.seqTab.boxes[r].filled, m.seqTab.boxes[r].slotFilled, m.seqTab.rec == nil else { break }
            if m.seqTab.previewBusy || m.seqTab.preview != nil { fromLeave() }                       // a preview (a scene's, or another lane's source) ends first, without being set
            m.seqEditor.choosingNext = false
            m.seqEditor.choosingFrom = m.seqEditor.choosingFrom == lane ? nil : lane
            au?.pickerSetOpen(); refreshSceneTab()
        // §5.6: the inspector's PLAY buttons and output tokens — the row's own value; one undo step a tap
        case .partPlay(let part): seqRowPlay(part: part)
        case .partOut(let part, let output): seqRowPlay(part: part, output: output)
        // SEQ v2 §2: the editor
        case .editorClose: seqEditorClose()
        case .rowTap(let i): seqRowTap(i, toggles: true)
        case .ribbonTap(let i): seqRowTap(i, toggles: false); if m.seqEditor.row == i { m.seqEditor.show(i) }   // SEQ MODE §3.2: …and brings it into view in the list
        case .deselect: if m.seqEditor.choosingFrom != nil { m.seqEditor.choosingFrom = nil; fromLeave() } else { seqDeselect() }   // §6.2: while a FROM is being chosen the cross ends the choosing and keeps the row selected
        case .nextMode: if let r = m.seqEditor.row, m.seqTab.boxes[r].filled, m.seqTab.rec == nil { if m.seqEditor.choosingFrom != nil { m.seqEditor.choosingFrom = nil; fromLeave() }; m.seqEditor.choosingNext.toggle() }
        case .playFrom: if let r = m.seqEditor.row { applyLandedScene(); au?.seqPlayFrom(r); applyLandedScene(); previewHistoryBack(); refreshSceneTab() }   // §1.4: not an undo step; a preview ends without being set
        case .barsStep(let d, let held): seqBars(held: held) { fourfoldSeqBarsStepped($0, by: d) }
        case .barsHalve: seqBars { fourfoldSeqBarsHalved($0) }
        case .barsDouble: seqBars { fourfoldSeqBarsDoubled($0) }
        // Review 2026-12-21: each of the three ends a FROM's choosing and its preview first — the row under the selection is another one afterwards, and the second tap would set its source.
        case .insertRow: if let r = m.seqEditor.row { fromEnd(); m.seqEditor.choosingNext = false; seqMoveRows(.insert(r)) }
        case .removeRow: if let r = m.seqEditor.row { fromEnd(); m.seqEditor.choosingNext = false; seqMoveRows(.remove(r)) }
        case .clearRow: if let r = m.seqEditor.row { fromEnd(); m.seqEditor.choosingNext = false; seqEdit(.clear(box: r)) }
        }
    }
    // ── SEQ ferry 2 §3: the scene picker. The audio unit keeps the copy and brings it back; the page keeps its history as it was (§3.9, and Paul: an edit made during a preview goes with it).
    private func pickerPreview(_ slot: Int, from: (box: Int, lane: Int)? = nil) {
        guard fourfoldScenesEnabled, let au, !m.scenePaused, au.uiScene(slot) != nil else { return }
        applyLandedScene()
        previewHistoryBack()                                       // review 2026-12-20: an earlier preview that ended with no copy landing (the sequence took over) left its history marker — this is a new preview
        if m.previewBefore == nil { m.previewBefore = (euclideousUndo.past, au.uiSceneTab().active) }
        if m.seqEditor.picking { au.pickerSetOpen() }              // …and a picker the audio unit closed after a stalled second is open again before the tap, not a tick after it
        au.previewTap(slot, from: from)
        applyLandedScene()                                         // stopped, it has loaded already
        refreshSceneTab()
    }
    /// SEQ MODE §6.2: a preview ends without being set, and the row stays selected (the picker stays open on it).
    private func fromLeave() {
        guard fourfoldScenesEnabled, let au else { return }
        applyLandedScene()
        au.previewLeave(keepPicker: m.seqEditor.picking)
        applyLandedScene()
        previewHistoryBack()
        refreshSceneTab()
    }
    /// A FROM's choosing ends, and its preview with it (nothing is set). Nothing to do when none is being chosen.
    private func fromEnd() {
        guard m.seqEditor.choosingFrom != nil else { return }
        m.seqEditor.choosingFrom = nil; fromLeave()
    }
    /// §6.1, §6.2: the second tap sets the lane's source (the row's own scene clears it). One undo step — a row edit's. The preview ends and the choosing with it; the row stays selected.
    private func fromSet(box: Int, lane: Int, slot: Int) {
        guard fourfoldScenesEnabled else { return }
        seqEdit(.from(box: box, lane: lane, slot: slot))
        m.seqEditor.choosingFrom = nil
        fromLeave()
    }
    private func pickerLeave() {
        guard fourfoldScenesEnabled, let au else { return }
        applyLandedScene()
        au.previewLeave()
        applyLandedScene()                                         // stopped, the copy is back already
        previewHistoryBack()
        refreshSceneTab()
    }
    /// §3.3: the second tap. One undo step — a box edit's, which carries the boxes and no scene (review 2026-12-19), so undoing it never brings the preview back.
    /// v2 §3.2: the preview ends, the picker stays open, and the selection moves to the following row (at row 16 it stays) — so a run of rows is built by double-tapping scenes in order.
    private func pickerSet(box: Int, slot: Int) {
        guard fourfoldScenesEnabled, let au else { return }
        seqEdit(.scene(box: box, slot: slot))
        applyLandedScene()
        au.previewLeave(keepPicker: m.seqEditor.picking)
        applyLandedScene()                                         // stopped, the copy is back already
        previewHistoryBack()
        if m.seqEditor.picking { let to = fourfoldSeqEditorAfterSet(box); m.seqEditor.row = to; m.seqEditor.choosingNext = false; m.seqEditor.choosingFrom = nil; m.seqEditor.show(to) }   // SEQ MODE §3.4: the row it moves on to is brought fully into view
        refreshSceneTab()
    }
    // ── SEQ v2 §2: the editor. Its state is the page's (view state: never saved, never an undo step); every edit goes through `seqEdit` / `seqMoveRows`, every command through the audio unit's one set.
    func seqEditorOpen() {
        guard fourfoldScenesEnabled, !m.scenePaused, !m.seqEditor.open else { return }             // D10: not in random mode, lock mode or Compact
        m.seqEditor = FourfoldSeqEditorState(open: true)
    }
    func seqEditorClose() {
        guard m.seqEditor.open else { return }
        if m.seqTab.picker || m.seqTab.previewBusy { pickerLeave() }                               // §3.2: closing ends a preview as leaving the picker did
        m.seqEditor = FourfoldSeqEditorState()
    }
    private func seqDeselect() {
        guard m.seqEditor.row != nil else { return }
        m.seqEditor.row = nil; m.seqEditor.choosingNext = false; m.seqEditor.choosingFrom = nil
        pickerLeave()
    }
    private func seqRowTap(_ i: Int, toggles: Bool) {
        guard fourfoldScenesEnabled, let au else { return }
        if m.seqEditor.choosingFrom != nil { m.seqEditor.choosingFrom = nil; fromLeave() }          // §6.2: a tap on a row ends a FROM's choosing first
        var e = m.seqEditor
        let what = fourfoldSeqEditorRowTap(&e, row: i, state: m.seqTab, toggles: toggles)
        switch what {
        case .none: break
        case .select:                                                                              // another row: a preview ends first, then the picker is this row's
            if m.seqTab.previewBusy || m.seqTab.preview != nil { pickerLeave() }
            au.pickerSetOpen()
        case .deselect: pickerLeave()
        case .setNext(let b, let t): seqEdit(.next(box: b, tapped: t))
        }
        if e != m.seqEditor { m.seqEditor = e }
        refreshSceneTab()
    }
    /// SEQ MODE §5.6 — a tap on a part's PLAY or on one of its output tokens, for the selected row. One undo step (a row edit's: its rows, and the lanes and the baseline as they were, so that while
    /// the row still plays one undo restores both — amendment 1 D4). If the row is the one playing the audio unit writes the lane's own field at once; the page's mirrors then follow in the same turn.
    private func seqRowPlay(part: Int, output: Int? = nil) {
        guard fourfoldScenesEnabled, let au, !au.seqRecArmed, let r = m.seqEditor.row else { return }
        applyLandedScene()
        guard let to = au.uiSeqPartTapped(r, part: part, output: output) else { return }           // review 2026-12-21: worked out against the row as it will play (its FROM lane laid over), as the inspector draws it
        sceneRecordStep(boxesOnly: true)
        let wrote = au.seqSetPlay(r, to)                                                           // the playing row, or the row standing while stopped: its lanes follow in the same edit
        m.gestures.historyMoved(); m.checkpoint.historyMoved()
        if wrote { sceneAdopt() } else { refreshSceneTab() }
    }
    /// §2.6: one press on the bars group is one undo step; a held run of minus or plus is one step (`held`: a repeat of the same hold).
    private func seqBars(held: Bool = false, _ change: (Int) -> Int) {
        guard let au, let r = m.seqEditor.row, let b = au.uiSeqBoxes()[r] else { return }
        if !held { m.seqBarsRun &+= 1 }
        seqEdit(.setBars(box: r, bars: change(b.bars)), coalesce: "seq.bars.\(m.seqBarsRun)")
    }
    /// The preview is over with no copy landing back (the sequence took over, or the document was replaced): there is nothing to settle.
    private func previewHistoryBack() {
        guard let au, m.previewBefore != nil, !au.previewActive else { return }
        m.previewBefore = nil
    }
    /// The page is about to replace the document (a preset load): a preview ends first, at once, so the load's undo step is what was there before it.
    func previewEndForLoad() {
        guard fourfoldScenesEnabled, let au, au.previewActive || m.seqTab.picker else { return }
        applyLandedScene()
        au.previewAbort()
        applyLandedScene()
        previewHistoryBack()
        refreshSceneTab()
    }
    /// SEQ v2 §1.7: an insert or a remove — one undo step; the audio unit moves the playing row with the rows.
    func seqMoveRows(_ mv: FourfoldSeqMove) {
        guard fourfoldScenesEnabled, let au, !au.seqRecArmed else { return }
        applyLandedScene()
        guard let boxes = fourfoldSeqMoved(au.uiSeqBoxes(), by: mv), boxes != au.uiSeqBoxes() else { return }
        sceneRecordStep(boxesOnly: true, undoes: mv)
        au.seqMove(mv, to: boxes)
        m.gestures.historyMoved(); m.checkpoint.historyMoved()
        refreshSceneTab()
    }
    /// §2.6: one edit to the boxes is one undo step (none when it changes nothing).
    func seqEdit(_ e: FourfoldSeqEdit, coalesce: String? = nil) {
        guard fourfoldScenesEnabled, let au, !au.seqRecArmed else { return }   // v2 §2.11: the rows are the take's while REC is armed
        applyLandedScene()
        var boxes = au.uiSeqBoxes()
        guard fourfoldSeqApply(e, to: &boxes) else { return }
        sceneRecordStep(boxesOnly: true, coalesceKey: coalesce)
        au.editDocument { $0.fourfoldSeqBoxes = boxes.isEmpty ? nil : boxes }
        m.gestures.historyMoved(); m.checkpoint.historyMoved()
        refreshSceneTab()
    }
    /// FOURFOLD CONTROLLER §5.2, dev builds: TIME sends edits down this page's own roads.
    private func takeRoads(_ r: FourfoldPageRoads) {
        #if DEBUG
        au?.pageRoads = r
        #endif
    }
    /// §4.4: none of the three settings is an undo step.
    func sceneSetSwitch(_ v: FourfoldSceneSwitch) { au?.sceneSetSwitch(v); refreshSceneTab() }
    func sceneSetPlayheads(_ v: FourfoldScenePlayheads) { au?.sceneSetPlayheads(v); refreshSceneTab() }
    func sceneSetRevert(_ v: Int) { au?.sceneSetRevert(v); refreshSceneTab() }

    // ── polls ──
    /// ~30 Hz: the live per-lane indicators, the lock snaps, the strike feed.
    @_optimize(speed)
    func fastPoll() {
        if FourfoldUndoProbe.enabled, FourfoldUndoProbeHost.pageStopped { return }   // UI tests: a host that stops a closed window's timers
        guard m.windows.looks(place) else { return }                            // another window that shows this page looks, for all of them
        sceneTick()   // SCENES: before the on-screen guard — a queued scene or a revert lands whether or not anyone is looking
        guard uiAppeared, let au else { return }
    // BUG HUNT 2026-12-12: with the app / host in the background nothing is on screen — skip the display polls (they re-ran the page at up to
    // 30 Hz for nobody). The lock's document duties below still run, as they did.
    // UNSEEN WINDOWS (2026-12-29): the same for a window its host has made and not yet shown, unless another window shows this page (a Controller's side): this one looks for all of them (`looks`), and stands frozen meanwhile (`whileShown`).
    if !appActive || !visibility.hostHasShown && !m.windows.others(than: place) { applyLandedLockSnaps(); applyLockStoppedRule(); return }
    FourfoldFramePace.beSlow()   // a test seam: nothing without its launch argument
    let hit = meters.walk.update(positions: au.pollEuclideousRiffPositions(), state: au.pollEuclideousRiffWalkState())      // PAGE BUILDS (2026-12-31): not published. What follows the hits is told at the end of this poll
    let rlp = au.pollEuclideousRiffLivePool()
    if rlp != euclideousRiffLivePool { euclideousRiffLivePool = rlp; FourfoldBuildMeter.cause("RiffLivePool") }
    let struck = au.pollNoteRoll()   // the ring has one consumer: every view that draws the notes shares this drain
    meters.rolls.poll(records: struck, beat: meters.beat, playing: d.effectivePlaying)   // CARD BACKS §5: the rolls and jack lights, from the same 30 Hz poll
    meters.gridChanceFlash.poll(events: au.pollGridChanceEvents(), anchorBeat: meters.beatAnchor, anchorAt: meters.beatAnchorAt, tempo: meters.tempo, beat: meters.beat, playing: d.effectivePlaying)   // GRID CHANCE amd 2 §1/§3: the % toggle's cell flashes, onset-stamped on the display clock like PULSE, from the same 30 Hz poll
    // FOURFOLD CONTROLLER (review 2026-12-26): what the leaf views of a page look at by themselves each view of the page has for itself (`FourfoldPagePlace`), and it moves while that one is on screen: a page that is away would be drawn again, unseen, by whatever
    // a Controller's side keeps moving. That is so for the lane tabs, and since the same day for the lower-right panel, which a side can show too (OUT's names, RATCH's steps). What only the whole page shows is kept moving only for it.
    let whole = alone == nil || m.windows.whole, places = placesOnScreen
    let lri = au.pollLaneRatchetIndexPacked(), lrs = au.pollLaneRatchetState()
    var counted = false      // the ratchets have counted on: the RATCH tab's strips show it. It can come a poll after the hit it belongs to
    for p in places where p.laneRatchets.update(packed: lri, state: lrs, running: d.effectivePlaying) { counted = true }   // DRUM RATCH ON THE LANES §3.10
    let eri = au.pollEmitterIndexPacked()
    for p in places { p.emitters.update(packed: eri, running: d.effectivePlaying) }   // RATCH tab §3.10: each output's current pattern index, from the same 30 Hz poll (cleared while the transport is not running)
    if whole {
    meters.cc.update(packed: au.pollEmitterCCValuePacked(), running: d.effectivePlaying)
    }
    let dlv = au.pollDrumLiveVel(); meters.drumVel.packed = dlv.vel; meters.drumVel.kitNotes = dlv.kitNotes; meters.drumVel.partNotes = dlv.notes; meters.drumVel.updateStrikes(seq: dlv.strikes, now: ProcessInfo.processInfo.systemUptime); meters.drumVel.gatePacked = au.pollDrumLiveGate(); let lgm = au.pollLiveGateModes(); meters.drumVel.modeLength = lgm.length; meters.drumVel.offParts = lgm.off   // DRUM VELOCITY TAB §2.6 · GATE TAB §2.6   // CC tab (Nov 2026): each output's current CC value, same poll
    let ss = au.pollEuclideousSourceStatus()   // SOURCES STACK: lane-1 source status on the existing 30 Hz poll (no new timer)
    if ss != euclideousSourceStatus { euclideousSourceStatus = ss; FourfoldBuildMeter.cause("SourceStatus") }
    let ans = au.pollEuclideousAnswerStatus()   // ANSWER: each lane's running cycle (the CYCLE row's phase bar), same 30 Hz poll
    let lps = au.pollEuclideousLanePoolStatus()   // ANSWER: each lane's pool as it is choosing from it (the POOL tab's NOW row), same 30 Hz poll
    for p in places { p.answer.update(status: ans, pools: lps) }   // leaf views observe this; the page body does not
    let lpn = lps.map { EuclideousLanePoolNotes($0) }   // the page reads only the notes of each pool (the NOTES keys), so it re-runs when a pool changes, not at the hit rate
    if lpn != euclideousLanePools { euclideousLanePools = lpn; FourfoldBuildMeter.cause("LanePools") }
    pollOut(struck)   // after the pools, which name its notes
    let phs2 = ans.map { $0.running && $0.phaseB && d.effectivePlaying }
    if phs2 != euclideousAnswerPhases { euclideousAnswerPhases = phs2; FourfoldBuildMeter.cause("AnswerPhases") }   // the page changes with the PHASE (once a unit), not with the playhead
    applyLandedLockSnaps()   // LANE LOCK: a snap the render thread has landed is written into the document within a poll tick (30 Hz)
    applyLockStoppedRule()   // LANE LOCK 6.5: a stopped page has no lines to wait for
    // Each lane's events, drained here for the strike effects. (The riff grid's wipes and the NOTES keys' flash, which read them too, are gone; PAGE BUILDS 2026-12-31 took away the two published copies that built the page at every hit for nobody.)
    let nvEvents = au.pollEuclideousNoteViewEvents()
    if nvEvents.count == 4 {
        #if DEBUG
        meters.walk.note(nvEvents)
        #endif
        // PULSE: the same drained events, kept with their velocities and stamped on the display clock the comet dot reads (nothing new is polled).
        for lane in 0..<4 { meters.pulse.ingest(lane: lane, events: nvEvents[lane], anchorBeat: meters.beatAnchor, anchorAt: meters.beatAnchorAt, tempo: meters.tempo) }
    }
    // PAGE BUILDS (2026-12-31): the parts that follow the hits and have no frame clock are drawn again by themselves, in every view of this page that is on screen; and each looks whether a lane has begun another pass.
    if hit {
        FourfoldBuildMeter.cause("hit")
        if EuclideousWalkLive.buildsPage { m.objectWillChange.send() }
        for p in places { p.ticks.hits.tick() }
    } else if counted { for p in places { p.ticks.hits.tick() } }
    if d.effectivePlaying { for p in places { p.ticks.polled.send() } }
    }
    /// OUT GRID: the notes this poll drained, for the OUT tab. A melodic label is named as the STACK grid names it, from the lane's own pool.
    private func pollOut(_ struck: [NoteRollRecord]) {
        let pools = euclideousLanePools, source = euclideousNoteSource, root = euclideousKeyRoot, type = euclideousKeyType, lines = euclideousLines
        let feed = OutGridFeed(beat: meters.beatAnchor, at: meters.beatAnchorAt.timeIntervalSinceReferenceDate, tempo: meters.tempo,
                               drum: lines.prefix(4).map { $0.laneModeResolved == .drum }, mutes: euclideousOutputMutes, masters: OutGridMasters(riff: riffMaster, stack: stackMaster, drum: drumMaster, kit: swapMaster),
                               name: { euclideousDisplayNoteName($1, source: source, pool: $0 < pools.count ? pools[$0].notes : [], keyRoot: root, keyType: type) },
                               kitRank: { outKitRank(euclideousDrumEffectiveKit(lines, lane: $0), pitch: $1) })
        meters.out.poll(struck, feed: feed, now: Date().timeIntervalSinceReferenceDate, playing: d.effectivePlaying, lines: lines, shown: false)
        tellOut()
    }
    /// The views of this page that are on screen, this one last: what a leaf view looks at by itself is kept moving for these, and for no other.
    private var placesOnScreen: [FourfoldPagePlace] { m.windows.onScreen.compactMap { $0 as? FourfoldPagePlace }.filter { $0 !== place } + [place] }
    /// OUT GRID: the names, to each view by itself. To one that is away none is told: it hears of them as it comes back. (At work for a window that doesn't show the page, `ask`, there is no view to tell, and no `place` to look at.)
    private func tellOut() { if !m.unseen { for p in placesOnScreen { meters.out.tell(p.outNames) } } }
    /// 4 Hz: resync the mirrors from the document (a host session restore, a preset), the migrations, the transport / beat clock.
    @_optimize(speed)
    func slowPoll() {
        // POWER SAVER (2026-12-31): asked four times a second, which costs nothing; the instance's own copy, published, makes its page lay its animations out again when the answer changes (each instance of a host has its own).
        let saving = FourfoldPowerSaver.forced || FourfoldPowerSaver.wanted(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled, thermal: ProcessInfo.processInfo.thermalState)
        if saving != FourfoldPowerSaver.on { FourfoldPowerSaver.on = saving }
        if paceLevel != FourfoldPowerSaver.level { paceLevel = FourfoldPowerSaver.level; FourfoldBuildMeter.cause("pace") }
        if FourfoldUndoProbe.enabled, FourfoldUndoProbeHost.pageStopped { return }
        guard uiAppeared, let au else { return }
        if d.effectivePlaying, appActive, visibility.hostHasShown { FourfoldFramePace.plays() }   // FRAME PACE: its second counts
        if alone == nil {
            visibility.checkSizes()   // PAGE HEIGHT §2.9
            if let n = au.takeUnreadableNotice() { m.notice = FourfoldNotice(title: n.heading, message: n.message) }   // KEEP UNREADABLE STATE: a session that could not be opened — say so, once (in its own window, whichever looks for all; until then a Controller's side takes no touch)
        }
        guard m.windows.looks(place) else { return }
        applyLandedScene()   // before the resync below reads a document a landing has changed
        var euclideousResynced = false
        m.documentSeen = au.documentsReplaced
        adoptOffPageLockRevs()
        let elk = au.uiEuclideousLocks(); if elk != euclideousLocks { setEuclideousLocks(elk, persist: false); euclideousResynced = true }   // LANE LOCK: a preset load / session restore replaces the locks
        let elv = au.uiEuclideousLines(); if elv != euclideousLines { setEuclideousLines(elv); euclideousResynced = true }
        let erf = au.uiEuclideousRiff(); if erf != euclideousRiff { euclideousRiff = erf; euclideousResynced = true }
        // EUCLIDEOUS PAGE REWORK (Paul 2026-10-07): every new global field MUST be resynced here too — this
        // exact block has silently reset Euclideous on reload before when a field was missing from this
        // checklist (see the fresh-plugin-load history above), so each of the 6 new fields gets its own line.
        let ersb = au.uiEuclideousResetSpanBars(); if ersb != euclideousResetSpanBars { euclideousResetSpanBars = ersb; euclideousResynced = true }
        let ekr = au.uiEuclideousKeyRoot(); if ekr != euclideousKeyRoot { euclideousKeyRoot = ekr; euclideousResynced = true }
        let ekt = au.uiEuclideousKeyType(); if ekt != euclideousKeyType { euclideousKeyType = ekt; euclideousResynced = true }
        let esol = au.uiEuclideousSoloMask(); if esol != euclideousSoloMask { euclideousSoloMask = esol; au.setEuclideousSoloLive(soloWords.lane); euclideousResynced = true }   // LANE SOLO: a preset load / session restore replaces it
        let epsol = au.uiEuclideousPartSoloMask(); if epsol != euclideousPartSoloMask { euclideousPartSoloMask = epsol; au.setEuclideousPartSoloLive(soloWords.part); euclideousResynced = true }   // PER-PART SOLO: a preset load / restore
        let emicm = au.uiEuclideousMidiInChannelMask(); if emicm != euclideousMidiInChannelMask { euclideousMidiInChannelMask = emicm; euclideousResynced = true }
        let ehsb = au.uiEuclideousHostStopBehavior(); if ehsb != euclideousHostStopBehavior { euclideousHostStopBehavior = ehsb; euclideousResynced = true }
        let esng = au.uiEuclideousSameNoteGuard(); if esng != euclideousSameNoteGuard { euclideousSameNoteGuard = esng; euclideousResynced = true }
        let echd = au.uiEuclideousChordSets(); if echd != euclideousChordSets { euclideousChordSets = echd; euclideousResynced = true }
        let eacs = au.uiActiveChordSet(); if eacs != euclideousActiveChordSet { euclideousActiveChordSet = eacs; euclideousResynced = true }
        let ens = au.uiEuclideousNoteSource(); if ens != euclideousNoteSource { euclideousNoteSource = ens; euclideousResynced = true }
        let esp = au.uiEuclideousSourcePlan(); if esp != euclideousSourcePlan { euclideousSourcePlan = esp; euclideousResynced = true }
        let ehlm = au.uiEuclideousHoldLatchMode(); if ehlm != euclideousHoldLatchMode { euclideousHoldLatchMode = ehlm; euclideousResynced = true }
        let erm = au.uiRiffMaster(); if erm != riffMaster { riffMaster = erm; euclideousResynced = true }       // HEADER v2 §2.2: a host automation write to Play riff / Play stack moves the header here
        let esm = au.uiStackMaster(); if esm != stackMaster { stackMaster = esm; euclideousResynced = true }
        let edm = au.uiDrumMaster(); if edm != drumMaster { drumMaster = edm; euclideousResynced = true }       // DRUM MASTERS (2026-12-03): a preset load / restore changing the document's drum pair moves the header
        let eswm = au.uiSwapMaster(); if eswm != swapMaster { swapMaster = eswm; euclideousResynced = true }
        // SEQUENCER PANEL (2026-10-14 ferry) — same checklist discipline as the 6 lines just above.
        let erfs = au.uiEuclideousRiffs(); if erfs != euclideousRiffs { euclideousRiffs = erfs; euclideousResynced = true }
        let ear = au.uiEuclideousActiveRiff(); if ear != euclideousActiveRiff { euclideousActiveRiff = ear; euclideousResynced = true }
        let erp = au.uiRiffPoly(); if erp != euclideousRiffPoly { euclideousRiffPoly = erp; euclideousResynced = true }
        let epr = au.uiPolyRiff(); if epr != euclideousPolyRiff { euclideousPolyRiff = epr; euclideousResynced = true }
        let ecu = au.uiCanonUnit(); if ecu != euclideousCanonUnit { euclideousCanonUnit = ecu; euclideousResynced = true }   // CHORD CANON (2026-10-31)
        let eac = au.uiAllChain(); if eac != euclideousAllChain { euclideousAllChain = eac; euclideousResynced = true }   // RESETS V3
        let evg = au.uiVelocityGrid(); if evg != velocityGrid { velocityGrid = evg; euclideousResynced = true }   // VELOCITY GRID
        let egg = au.uiGateGrid(); if egg != gateGrid { gateGrid = egg; euclideousResynced = true }   // GATE TAB
        let emn = au.uiMinNoteMs(); if emn != minNoteMs { minNoteMs = emn; euclideousResynced = true }   // GATE TAB
        let erbs = au.uiRibbonSettings(); if erbs != euclideousRibbonSettings { euclideousRibbonSettings = erbs; euclideousResynced = true }   // RIBBON SETTINGS (2026-11-16)
        let els = au.uiEuclideousLanesSeq(); if els != euclideousLanesSeq { euclideousLanesSeq = els; euclideousResynced = true }
        let ers = au.uiEuclideousRiffsSeq(); if ers != euclideousRiffsSeq { euclideousRiffsSeq = ers; euclideousResynced = true }
        let efx = au.uiEuclideousFX(); if efx != euclideousFX { euclideousFX = efx; euclideousResynced = true }
        let eer = au.uiEmitterRatchets(); if eer != emitterRatchets { emitterRatchets = eer; euclideousResynced = true }   // EMITTER RATCHET (2026-10-28)
        let ecc = au.uiEmitterCCs(); if ecc != emitterCCs { emitterCCs = ecc; euclideousResynced = true }   // CC tab (Nov 2026)
        let eom = au.uiEuclideousOutputMutes(); if eom != euclideousOutputMutes { euclideousOutputMutes = eom; euclideousResynced = true }   // MUTE TAB (2026-11-02)
        let eos = au.uiEuclideousOutputSoloMask(); if eos != euclideousOutputSoloMask { euclideousOutputSoloMask = eos; euclideousResynced = true }   // OUTPUT SOLO (OUT GRID amendment 1): a preset load / session restore replaces it
        let egc = au.uiEuclideousGridChance(); if egc != euclideousGridChance { euclideousGridChance = egc; euclideousResynced = true }   // GRID CHANCE (2026-11-22)
        if meters.out.tookUp(document: au.documentsReplaced) { outKeysLetGo(another: true) }   // OUT GRID: another document blanks its labels; a host parameter, which also lands here, doesn't. Amendment 1 §4.5: and it ends every press
        tellOut()
        if euclideousResynced { m.probeResyncs &+= 1; historyMoved(clearStack: true); m.loadEpoch &+= 1; FourfoldDemoRandom.shared.reseed(); publish() }   // UNDO-3: every funnel writes the page AND the document, so a difference here means the document was replaced behind the page's back (host preset menu, project load): the history described a document that is gone   // (`probeResyncs`: UNDO AUDIT — how often the page found itself out of step with the document)
        let nd = au.kernelDiagnostics().withPageTempo()   // the engine reports no tempo until it has run
        if nd.panics != lastStuckPanics {   // a8 STUCK-NOTE: the render thread healed since the last poll — log it ONCE here, off the audio thread (was an os_log PER BLOCK on the render path = crackle; Paul 2026-09-12)
            lastStuckPanics = nd.panics
            let why = nd.stuckReason == 1 ? "silence invariant violated (stopped)"
                    : nd.stuckReason == 2 ? "playing silence leak (no source)" : "stuck note"
            os_log(.fault, log: FourfoldRootView.hangLog, "Fourfold STUCK-NOTE: %{public}s — voices=%d echoes=%d panics=%llu",
                   why, nd.stuckVoices, nd.stuckEchoes, nd.panics)
        }
        // BUG FIX (Paul 2026-09-29, "playhead jitters when stopped"): was `playing: nd.playing` (HOST-only) — during
        // PLUGIN free-run (a ferry/part driving its own clock while the host transport is genuinely stopped), the
        // host is never "playing" by definition, so `!playing` was permanently true → syncBeat's own dejitter guard
        // ("only hard re-anchor on a genuine discontinuity, else free-run") never took the free-run branch at all,
        // hard-re-anchoring on EVERY 4Hz poll instead — exactly the ~4Hz sawtooth this mechanism exists to kill,
        // just scoped to free-run playback specifically (steady host-driven playback was never affected, which is
        // why this went unnoticed until a low-motion-tolerant view — the new PART ROW ROLL — made it obvious).
        // `nd.beat` is ALREADY the effective (host-or-free-run) beat (Kernel.swift: "EFFECTIVE beat... UI beat-driven
        // playheads work while the host is stopped") — only this BOOLEAN was mismatched to the wrong field.
        let barChanged = meters.beatsPerBar != nd.beatsPerBar, anchoredAt = meters.beatAnchorAt
        meters.beatsPerBar = nd.beatsPerBar
        // RESTART CHAINS (2026-10-19 ferry §12.2, render-thread safety): `migrateRestartChains` allocates
        // and walks a bounded-but-real 128-bar window — NOT safe to call from `Router.runEuclidLine` (the
        // audio render thread, invariant 3: no allocation on the render path). Migrated here instead, on
        // this MAIN-THREAD 4Hz poll, where `meters.beatsPerBar`/`nd.beatsPerBar` are ALSO available (the
        // same context the render path would have needed) — and PINNED immediately on first sight of a
        // pre-feature lane, not deferred until the user happens to edit it: an un-pinned lane would
        // otherwise render as FREE (Router's own safe fallback for `!usesRestartChains`) until this tick
        // catches up, and pinning here closes that window to about one poll interval, matching this same
        // loop's own "4 Hz is good enough" tolerance everywhere else on this page. Not an undo step (an
        // invisible stabilisation of what the lane already sounded like, not a user-authored change) —
        // mirrors how `euclideousApplyLaneGridOp`'s own first-touch pin works, just triggered by TIME
        // rather than by a touch.
        if nd.beatsPerBar > 0 { au.setRestartBarBeats(nd.beatsPerBar); pinUnpinnedRestartChains(beatsPerBar: nd.beatsPerBar) }
        au.extendRestartScheduleIfNeeded(playheadBeat: nd.beat)   // RESTART UNITS §4.6: a non-periodic schedule is simulated ahead of the playhead (the effective beat: host or free-run)   // RESTART UNITS: the schedule is simulated with the host's bar
        // RANDOM MODE ferry §6.3/§6.7: the render thread already switched exactly on time (its own per-tick
        // sample-accurate check, Router.swift); this main-thread commit is pure bookkeeping — write the
        // landed roll into the document so it's the live truth going forward, and clear its slot so Router
        // stops overriding a lane the document now already agrees with. The ~1/4 s poll-tick lag this
        // tolerates is harmless (not an audio-timing guarantee).
        if euclideousPendingRolls.contains(where: { $0 != nil }) {
            var lines = euclideousLines
            var rolls = euclideousPendingRolls
            var landedAny = false
            for lane in lines.indices {
                for tab in EuclideousRandomTab.allCases {
                    let slot = euclideousRandomPendingSlot(lane: lane, tab: tab)
                    guard slot < rolls.count, let roll = rolls[slot], euclideousRandomShouldApply(hostBeat: nd.beat, landingBeat: roll.landingBeat) else { continue }
                    euclideousRandomCommitPendingRoll(roll, into: &lines[lane])
                    rolls[slot] = nil
                    landedAny = true
                }
            }
            if landedAny {
                euclideousPendingRolls = rolls
                au.setEuclideousPendingRolls(rolls)
                setEuclideousLines(lines)
                au.editDocument { $0.euclideousLines = lines }
                publish()
            }
        }
        meters.pulse.noteTransport(playing: nd.effectivePlaying, at: Date())   // PULSE: a start drops the last run's strikes, a stop starts the 1.5 s settle
        let moved = meters.syncBeat(nd.beat, tempo: nd.tempo, playing: nd.effectivePlaying, at: Date())   // BEAT clock (4 Hz) → the telemetry; playheads extrapolate at 30 fps. DEJITTER: re-anchors only on a discontinuity, else free-runs (see syncBeat) → no 4 Hz stutter
        // PAGE BUILDS (2026-12-31): the page is handed the beat's anchor and the bar's length as values. When the host jumps or loops while it plays, or changes its bar, they are others, and no hit builds the page any more: it is built for that.
        let jumped = nd.effectivePlaying && (meters.beatAnchorAt != anchoredAt || barChanged)
        if moved || jumped { FourfoldBuildMeter.cause(moved ? "moved" : "jumped"); m.objectWillChange.send() }   // a stopped song was moved: nothing else would draw the strips' numbers and the header's chord for its new place
        if nd.playing != d.playing || nd.effectivePlaying != d.effectivePlaying || nd.tempo != d.tempo || nd.pass != d.pass { FourfoldBuildMeter.cause(nd.pass != d.pass ? "d.pass" : "d"); d = nd }
        let nb = au.uiBusChannels();   if nb != busChannels { busChannels = nb }
        let ian = au.uiIgnoreAllNotesOff(); if ian != ignoreAllNotesOff { ignoreAllNotesOff = ian }
        let cp = au.uiClashPolicy(); if cp != clashPolicy { clashPolicy = cp }
        let ce = au.uiCanonEntry(); if ce != canonEntry { canonEntry = ce }   // CHORD CANON: a rig setting, in the SECOND block with CLASHES and FX COUNTS — it never wipes undo
        let fc = au.uiFxCounts(); if fc != fxCounts { fxCounts = fc }   // RATCH tab ferry: a rig setting, so (like CLASHES) in the SECOND block — it never wipes undo
        let rs = au.uiReelState();     if rs != reelState { reelState = rs }   // the header tape icon's state
        let si = au.uiStepRateIndex(); if si != stepIndex { stepIndex = si }
        let sw = au.uiSwing();         if sw != swing { swing = sw }
    }
}

/// One view of a page, for as long as SwiftUI keeps it, and what the leaf views of its lane tabs and of its lower-right panel look at by themselves, never through the page's body: a view that is away must not be drawn, unseen, by what moves for another
/// (FOURFOLD CONTROLLER, 2026-12-26).
final class FourfoldPagePlace: ObservableObject {
    /// ANSWER (2026-11-02): each lane's running cycle (the CYCLE row's phase bar) and the pool it is choosing from (the POOL tab's NOW row).
    let answer = AnswerLiveModel()
    let ticks = EuclideousPageTicks()                                                              // PAGE BUILDS (2026-12-31): what of the page is drawn again at a hit, and at a new pass
    let laneRatchets = LaneRatchetLive()                                                           // DRUM RATCH ON THE LANES §3.10: the lanes' own ratchets
    let emitters = EmitterRatchetLive()                                                            // RATCH tab §3.10: each output's pattern index at its latest hit
    let outNames = OutGridNames()                                                                  // OUT GRID: the names, and the buttons this view has seen go off
}

/// The Fourfold root view's mutable state (see the note in `FourfoldRootView`). Defaults are the ones the 8x8 host's @State declarations had.
final class FourfoldModel: ObservableObject {
    /// This instance's (without one: a state of its own). It is made by the first window that shows the page, and kept by the instance, which it doesn't know.
    static func of(_ au: FourfoldAudioUnit?) -> FourfoldModel {
        if let m = au?.page as? FourfoldModel { return m }
        let m = FourfoldModel(); au?.page = m; return m
    }
    /// No two pages have the same. (An instance's ID can come back with another instance, and its place in memory too.)
    let number: Int = { made += 1; return made }()
    private static var made = 0
    // UNDO fixes (2026-10-25): what makes an edit an undo step — see `EuclideousEditGestures` / `EuclideousCheckpoint` in Models.swift. `historyEpoch` moves on every ↶ ↷, preset and replaced document, so the page can drop
    // anything that belonged to the document that was just left (the random session's baselines).
    var gestures = EuclideousEditGestures()
    // SCENES (2026-12-17): only `sceneTab`, `sceneStartBeat` and `sceneChords` are drawn from, so only they publish.
    @Published var sceneTab = FourfoldSceneTabState()
    let scenesMoved = PassthroughSubject<Void, Never>()         // FOURFOLD CONTROLLER §4.5: another window on this instance's scenes has done something
    @Published var seqTab = FourfoldSeqTabState()
    @Published var seqEditor = FourfoldSeqEditorState()      // SEQ v2 §2: the editor's state — page level, so a second surface can share it
    var seqBarsRun = 0                                       // §2.6: each press on the bars group is its own undo run
    @Published var sceneStartBeat = 0.0
    @Published var sceneChords = FourfoldChordOrigins.zero
    var sceneSeenRev: UInt32 = .max, sceneRevAt = 0.0, sceneEdited = false, scenePaused = false, seqPaused = false, sceneCommitting = false, scenePageLoaded = false, sceneEpoch: UInt32 = 0
    var previewBefore: (past: [EuclideousUndoSnapshot], active: Int?)? = nil   // SEQ ferry 2 §3.9 / review 2026-12-19: the history and the active scene when the first preview began
    var sceneTouches = 0
    var holds = FourfoldHolds()                                 // what fingers hold, each window by itself
    var checkpoint = EuclideousCheckpoint()
    @Published var historyEpoch = 0
    var documentSeen: Int? = nil   // `documentsReplaced` as the page last took a document up (nil: it never has)
    var everShown = false          // FOURFOLD CONTROLLER (2026-12-26): its own window has shown the page
    var unseen = false             // …it is at work for one that doesn't, and none does (`FourfoldRootView.ask`): what the audio unit has landed it has sent too
    /// ↶ and ↷ wait while a preview shows or a take is recorded (SEQ v2: a row is selected most of the time in the editor, so nothing else holds them).
    var canUndo: Bool { euclideousUndo.canUndo && !seqTab.previewBusy && seqTab.rec == nil }
    var canRedo: Bool { euclideousUndo.canRedo && !seqTab.previewBusy && seqTab.rec == nil }
    @Published var loadEpoch = 0   // FILL TWO §1.8: moves only when the document is REPLACED (a preset, a session, a host restore) — the page's per-lane view state that reads "1 after a load" keys on it
    var probeResyncs = 0   // UNDO AUDIT: counted by the 4 Hz poll, read by `FourfoldUndoProbe`; not published
    @Published var d: KernelDiag = KernelDiag()      // polled for playing / tempo / pass
    @Published var lastStuckPanics: UInt64 = 0   // a8 STUCK-NOTE: last-seen heal count — the poll logs a heal ONCE (off the render thread) when this rises
    @Published var windows = FourfoldPageWindows()     // §4c INVISIBLE=FROZEN: where this page is on screen (`FourfoldRootView.uiAppeared`)
    @Published var appActive: Bool = true
    /// POWER SAVER, FRAME PACE (2026-12-31): what `FourfoldPowerSaver.level` was when this instance's page last asked. Published so that the page lays its animations out again when it changes.
    @Published var paceLevel = 0
    let meters = FourfoldTelemetry()
    @Published var swing: Int = 50
    @Published var stepIndex: Int = 2
    @Published var busChannels: [Int] = [1, 2, 3, 4]
    @Published var ignoreAllNotesOff: Bool = true
    @Published var clashPolicy: ClashPolicy = .allow
    @Published var fxCounts: FxCountsMode = .hits   // RATCH tab ferry (2026-10-28): dev-only FX COUNTS (HITS · STEPS)
    @Published var canonEntry: CanonEntry = .wrap   // CHORD CANON ferry (2026-10-31): dev-only ENTRY (WRAP · CHORD 1 · WAIT)
    @Published var notice: FourfoldNotice? = nil   // KEEP UNREADABLE STATE (2026-12-13): a message waiting to be shown (FourfoldNoticePresenter)
    @Published var showPresets: Bool = false
    @Published var presetList: [String] = []
    @Published var currentPreset: String = ""
    var presetSearch = 0                           // FOURFOLD MINIS §9.4: a Mini's latest reading of which presets are its own mode's
    @Published var reelShowPopup: Bool = false
    @Published var reelState: Int = 0    // 0 off · 1 armed · 2 replaying (polled)
    @Published var hostHalted: Bool = false
    @Published var registeredChain: [ProcessorSlot] = []
    @Published var euclideousLines: [EuclidLine] = Array(repeating: EuclidLine(noteSel: .all), count: 4)
    @Published var euclideousUndo: UndoStack<EuclideousUndoSnapshot> = UndoStack<EuclideousUndoSnapshot>()   // a SEPARATE stack from the AU's whole-document undo (usability ferry §7); in-memory, cleared per instance
    @Published var euclideousRiff: EuclideousRiff = EuclideousRiff()
    @Published var euclideousRiffs: [EuclideousRiff] = [EuclideousRiff(), EuclideousRiff.empty, EuclideousRiff.empty, EuclideousRiff.empty]
    @Published var euclideousActiveRiff: Int = 0
    @Published var euclideousRiffPoly: Bool = false           // POLY RIFF (2026-10-29)
    @Published var euclideousPolyRiff: EuclideousPolyRiff? = nil
    // DRUM GRID (2026-12-01): the page-level pad axes + LINK / LATCH + TONE CC (settings; per-lane puck values ride in euclideousLines).
    @Published var euclideousDrumPadLink: Bool = false
    @Published var euclideousDrumPadLatch: Bool = false
    @Published var euclideousDrumPadLock: Bool = false   // AMD 2 §1.3 (the page-level axes + TONE CC are gone — axes are per-lane now)
    @Published var euclideousCanonUnit: CanonUnit = .passes   // CHORD CANON (2026-10-31): the DELAY unit shared by the four lanes
    @Published var gateGrid: [Int] = euclideousGateGridDefault   // GATE TAB §1.1: the session gate grid (levels 1…4); undoable
    @Published var minNoteMs: Int = euclideousMinNoteMsDefault   // GATE TAB §1.5: MIN NOTE (ms); undoable
    @Published var velocityGrid: [Int] = euclideousVelocityGridDefault   // VELOCITY GRID (2026-12-08) §1.1: the session velocity grid (eight levels 1…8); undoable, saved with the document
    @Published var euclideousAllChain: [UInt8] = []   // RESETS V3 (2026-11-24): the document-level ALL reset chain (host-bar counts; empty = no ALL); undoable, saved with the document
    @Published var euclideousRibbonSettings: RibbonSettings = .defaults   // RIBBON SETTINGS (2026-11-16): the saved ribbon settings (TOUCH/RELEASE/LATCH/PARTS/marks)
    @Published var euclideousLanesSeq: EuclideousLanesSeq = EuclideousLanesSeq()
    @Published var euclideousFX: EuclideousFX = EuclideousFX()
    @Published var emitterRatchets = EmitterRatchetSet()   // EMITTER RATCHET (2026-10-28): the document's four output ratchets; all defaults when nothing is stored
    @Published var emitterCCs = EmitterCCSet()   // CC tab (Nov 2026): the document's four per-output CC emitters; all defaults when nothing is stored
    @Published var euclideousOutputMutes = EuclideousOutputMutes()   // MUTE TAB (2026-11-02): the document's four per-output mutes; all defaults when nothing is stored
    @Published var euclideousGridChance = EuclideousGridChance()   // GRID CHANCE (2026-11-22): the two grids' per-axis chance; all 100 when nothing is stored (the open/axis editor flags are EuclideousPage @State, §1.3)
    @Published var euclideousRiffsSeq: EuclideousRiffsSeq = EuclideousRiffsSeq()
    @Published var euclideousRiffLivePool: [UInt8] = []
    @Published var euclideousSourceStatus = Router.EuclideousSourceStatus()
    @Published var euclideousAnswerPhases = [Bool](repeating: false, count: 4)   // ANSWER (2026-11-02): lanes in phase B
    @Published var euclideousLanePools = [EuclideousLanePoolNotes](repeating: EuclideousLanePoolNotes(), count: 4)   // POOL (2026-11-02): each lane's pool for the NOTES keys — changes with a pool, not with every hit
    @Published var euclideousResetSpanBars: Int = 0
    @Published var euclideousKeyRoot: Int = 0
    @Published var euclideousKeyType: ScaleType = .naturalMinor
    @Published var euclideousNoteSource: EuclideousLaneSource = .key
    @Published var euclideousSourcePlan: SourcePlan? = nil
    @Published var euclideousHoldLatchMode: EuclideousHoldLatchMode? = nil
    @Published var riffMaster: Bool = true     // HEADER v2 §1.1: resolved global PLAY-part masters
    @Published var stackMaster: Bool = true
    @Published var drumMaster: Bool = true     // DRUM MASTERS (Paul 2026-12-03): resolved global drum masters (PLAY DRUM / PLAY SWAP)
    @Published var swapMaster: Bool = true
    @Published var euclideousSoloMask: UInt8 = 0
    @Published var euclideousSoloHeld: UInt8 = 0
    @Published var euclideousPartSoloMask: UInt8 = 0   // PER-PART SOLO (MIX v2): latched (saved) …
    @Published var euclideousPartSoloHeld: UInt8 = 0   // … and held (UI only)
    @Published var euclideousOutputSoloMask: UInt8 = 0  // OUTPUT SOLO (OUT GRID amendment 1 §3.4): latched (saved), bit 0 = A
    @Published var outKeysHeld = OutKeysHeld.none        // …and OUT's M and S keys under fingers, in every window of this page (§4.3: view state, never saved)
    @Published var emittersSeen = FourfoldEmittersSeen()  // EMITTER TOGGLES §5: the outputs a Controller has put out (never saved)
    @Published var outKeysEpoch = 0                      // §4.5: moves when every press must end and store nothing (another session or preset)
    @Published var euclideousTestLane: Int? = nil      // INPUTS TEST (2026-11-08): the lane auditioning its pool (UI only, never saved) → a live word to the kernel
    var euclideousCCPreviewSeq: Int = 0                 // CC PARTS §5: the stopped HIGH / LOW preview's seq (plain counter, as the kit audition's)
    var euclideousKitAudSeq: Int = 0                    // KIT SOURCE §4.8: the one-shot editor-audition seq (plain counter, not @Published — a tap bumps it and hands it to the kernel)
    @Published var euclideousLocks: [EuclideousLaneLock] = Array(repeating: EuclideousLaneLock(), count: 4)
    @Published var euclideousLockRevs: UInt32 = 0
    @Published var euclideousLockTouches: [Int] = [0, 0, 0, 0]
    @Published var euclideousLockAppliedSeq: UInt32 = 0
    @Published var euclideousLockRingStart: [Date?] = [nil, nil, nil, nil]
    @Published var euclideousPendingRolls: EuclideousPendingRollSlots = EuclideousPendingRollSlots()
    @Published var euclideousHoldOverrides: EuclideousPendingRollSlots = EuclideousPendingRollSlots()
    @Published var euclideousMidiInChannelMask: UInt16 = 0xFFFF
    @Published var euclideousHostStopBehavior: EuclideousHostStopBehavior = .keepPlaying
    @Published var euclideousSameNoteGuard: Bool = true   // SAME-NOTE GAP GUARD (2026-10-31): default ON
    @Published var euclideousChordSets: [MachineParams] = [MachineParams(), MachineParams()]
    @Published var euclideousActiveChordSet: Int = 0
}
