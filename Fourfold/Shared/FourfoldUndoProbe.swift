//  FourfoldUndoProbe.swift — UNDO AUDIT (2026-10-25, Docs/pending-tasks.md "UNDO AUDIT"): a TEST-ONLY seam.
//  With the launch argument `--undo-probe` the page carries one 3 × 3 pt, all-but-invisible accessibility element ("Undo probe") whose VALUE says, in one line, whether the page's undo state, the document and the render input agree:
//    snap=<hash of the page's undo snapshot> doc=<the same fields read back from the AU document> agree=<snap == doc> stage=<the chain the page last published == the document's lanes> parts=<one short hash per snapshot field> play=<lane PLAY flags>
//    box=<the snapshot the render thread holds == one freshly built from what the AU was given> undo=<steps back> redo=<steps forward> resyncs=<times the 4 Hz poll found the page ≠ the document> pend=<queued random rolls> owed=<a scene has landed that the document's snapshots do not contain: edits are not heard> lanes=<steps/hits/offset per lane>
//    held=<what a finger holds down in the engine, "0" = nothing (`Kernel.heldForProbe`)> left=<the same when `leaveApp` or `hidePage` came> hid=<…and 0.3 s after `hidePage` hid the page, the finger still down>
//  Without the argument it draws and publishes nothing. It reads only; it never writes the document, the stack or the engine.

import SwiftUI

struct FourfoldUndoProbe: View {
    @ObservedObject var m: FourfoldModel
    weak var au: FourfoldAudioUnit?
    let visibility: FourfoldViewVisibility
    static let enabled = ProcessInfo.processInfo.arguments.contains("--undo-probe")

    static func fnv(_ s: String) -> UInt64 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01b3 }
        return h
    }
    private func short(_ v: UInt64) -> String { String(v, radix: 16).suffix(8).description }

    var body: some View {
        if Self.enabled {
            // Re-read every 0.25 s as well as on a model change: the render snapshot is published one runloop turn AFTER an edit, so a reading taken the instant `m` changes saw the box one edit behind (`box=0`) and nothing re-ran the
            // body once it caught up. Only the `box=` term could be affected; the page / document / stage terms are synchronous.
            TimelineView(.periodic(from: Date(), by: 0.25)) { _ in
                Rectangle().fill(Color.white.opacity(0.01)).frame(width: 3, height: 3)
                    .accessibilityElement(children: .ignore)
                    .accessibilityIdentifier("undoProbe")
                    .accessibilityLabel("Undo probe")
                    .accessibilityValue(describe())
                    .allowsHitTesting(false)
                    .background(FourfoldUndoProbeWindow().allowsHitTesting(false))
                    .onAppear { FourfoldUndoProbeHost.visibility = visibility; FourfoldUndoProbeHost.install(au: au) }
            }
        }
    }

    private func describe() -> String {
        guard let au else { return "no au" }
        // The lanes' PLAY/STOP flags are reported separately (`play=`) and left out of the hashes: `euclideousApply` deliberately never restores them (§7.3), which would otherwise hide every OTHER difference behind that one.
        func noPlay(_ ls: [EuclidLine]) -> [EuclidLine] { ls.map { var x = $0; x.enabled = nil; if var mk = x.mask { mk.enabled = nil; x.mask = mk }; return x } }
        let snap = EuclideousUndoSnapshot(lines: noPlay(m.euclideousLines), riff: m.euclideousRiff, resetSpanBars: m.euclideousResetSpanBars, keyRoot: m.euclideousKeyRoot, keyType: m.euclideousKeyType,
                                          chordSets: m.euclideousChordSets, activeChordSet: m.euclideousActiveChordSet, noteSource: m.euclideousNoteSource, sourcePlan: m.euclideousSourcePlan, riffs: m.euclideousRiffs,
                                          activeRiff: m.euclideousActiveRiff, lanesSeq: m.euclideousLanesSeq, riffsSeq: m.euclideousRiffsSeq, fx: m.euclideousFX, holdLatchMode: m.euclideousHoldLatchMode, emitterRatchets: m.emitterRatchets, outputMutes: m.euclideousOutputMutes, riffPoly: m.euclideousRiffPoly, polyRiff: m.euclideousPolyRiff, canonUnit: m.euclideousCanonUnit, riffMaster: m.riffMaster, stackMaster: m.stackMaster, gridChance: m.euclideousGridChance, gateGrid: m.gateGrid, minNoteMs: m.minNoteMs, velocityGrid: m.velocityGrid)   // the same mirrors `euclideousSnapshot()` reads (GRID CHANCE 2026-11-22: page side must pass gridChance too, or `agree` is pinned false once any chance is set)
        let doc = EuclideousUndoSnapshot(lines: noPlay(au.uiEuclideousLines()), riff: au.uiEuclideousRiff(), resetSpanBars: au.uiEuclideousResetSpanBars(),
                                         keyRoot: au.uiEuclideousKeyRoot(), keyType: au.uiEuclideousKeyType(), chordSets: au.uiEuclideousChordSets(), activeChordSet: au.uiActiveChordSet(),
                                         noteSource: au.uiEuclideousNoteSource(), sourcePlan: au.uiEuclideousSourcePlan(), riffs: au.uiEuclideousRiffs(), activeRiff: au.uiEuclideousActiveRiff(),
                                         lanesSeq: au.uiEuclideousLanesSeq(), riffsSeq: au.uiEuclideousRiffsSeq(), fx: au.uiEuclideousFX(), holdLatchMode: au.uiEuclideousHoldLatchMode(), emitterRatchets: au.uiEmitterRatchets(), outputMutes: au.uiEuclideousOutputMutes(), riffPoly: au.uiRiffPoly(), polyRiff: au.uiPolyRiff(), canonUnit: au.uiCanonUnit(), riffMaster: au.uiRiffMaster(), stackMaster: au.uiStackMaster(), gridChance: au.uiEuclideousGridChance(), gateGrid: au.uiGateGrid(), minNoteMs: au.uiMinNoteMs(), velocityGrid: au.uiVelocityGrid())
        let staged = m.registeredChain.first.map { noPlay($0.params.euclidLines ?? []) == doc.lines } ?? false
        let box = au.probeBoxAgreement()
        let lanes = snap.lines.map { "\($0.steps)/\($0.pulses)r\($0.rotate)" }.joined(separator: ",")
        // MINI MELODIC 2: what each lane uses of FROM (f), FLIP HITS (m), TILT (t) and LET RING (r); "-" for none
        let uses = snap.lines.enumerated().map { i, l -> String in let u = (l.euclidFromResolved(ownLane: i) != nil ? "f" : "") + (l.patternMissResolved ? "m" : "") + (l.tiltResolved != 0 ? "t" : "") + (l.notesRingResolved ? "r" : ""); return u.isEmpty ? "-" : u }.joined(separator: ",")
        let pend = (0..<12).filter { $0 < m.euclideousPendingRolls.count && m.euclideousPendingRolls[$0] != nil }.count
        func h(_ x: Any) -> String { String(Self.fnv(String(describing: x)) & 0xFFFF, radix: 16) }
        let parts = [h(snap.lines), h(snap.riff), h(snap.resetSpanBars), h(snap.keyRoot), h(snap.keyType), h(snap.chordSets), h(snap.activeChordSet), h(snap.noteSource), h(snap.sourcePlan), h(snap.riffs), h(snap.activeRiff),
                     h(snap.lanesSeq), h(snap.riffsSeq), h(snap.fx), h(snap.holdLatchMode), h(snap.emitterRatchets), h(snap.riffPoly), h(snap.polyRiff as Any), h(snap.canonUnit), h(snap.riffMaster), h(snap.stackMaster), h(snap.gridChance)].joined(separator: ",")
        let play = m.euclideousLines.map { $0.enabledResolved ? "1" : "0" }.joined()
        return "snap=\(short(Self.fnv(String(describing: snap)))) doc=\(short(Self.fnv(String(describing: doc)))) agree=\(snap == doc ? 1 : 0) stage=\(staged ? 1 : 0) box=\(box ? 1 : 0) parts=\(parts) play=\(play) "
             + "undo=\(m.euclideousUndo.past.count) redo=\(m.euclideousUndo.future.count) resyncs=\(m.probeResyncs) pend=\(pend) owed=\(au.scenePending ? 1 : 0) voices=\(au.kernelDiagnostics().activeVoiceCount) lanes=\(lanes) uses=\(uses) held=\(au.probeHeld) left=\(FourfoldUndoProbeHost.heldAtLeave) hid=\(FourfoldUndoProbeHost.heldAfterHide)"
    }
}

/// What an AUv3 HOST does behind the page's back, triggered from a UI test by a Darwin notification (so no on-screen control is needed): the host's preset menu sets `currentPreset` (→ `applyFactoryDocument`; the probe below calls `loadFactoryPreset`, our browser's way in, which does the same and names the preset to the host), a project load sets
/// `fullState`. Neither goes through a page funnel. Only installed when the app was launched with `--undo-probe`.
enum FourfoldUndoProbeHost {
    static weak var au: FourfoldAudioUnit?
    static var launchState: [String: Any]?
    private static var installed = false
    static let loadPreset = "com.paulbarrett.fourfold.undoprobe.hostLoadPreset"
    static let restoreLaunch = "com.paulbarrett.fourfold.undoprobe.hostRestoreLaunch"
    /// …and one of the user's own from its preset menu: the first this product doesn't open (FOURFOLD MINI §2.6: a DRUM one, refused with a message), else the last.
    static let userPreset = "com.paulbarrett.fourfold.undoprobe.hostUserPreset"
    /// A host automation write (Key Root), and a host that stops the page's timers while its window is closed.
    static let writeParam = "com.paulbarrett.fourfold.undoprobe.hostWriteParam"
    static let stopPage = "com.paulbarrett.fourfold.undoprobe.hostStopPage", runPage = "com.paulbarrett.fourfold.undoprobe.hostRunPage"
    static var pageStopped = false
    /// The SYSTEM taking a touch away: as soon as a press holds something, and 0.7 s more, another app (Settings) comes forward. `heldAtLeave` = what was held at that moment ("never" = no press came within five seconds).
    static let leaveApp = "com.paulbarrett.fourfold.undoprobe.leaveApp"
    /// The same under a finger that sounds nothing but writes as it goes (a drag, a stepper that repeats): 0.7 s after the document next changes, however long the test took to put the finger down.
    static let leaveAtEdit = "com.paulbarrett.fourfold.undoprobe.leaveAtEdit"
    /// …and under one that writes nothing into the document (what it drags isn't saved with the session): 2.5 s from now, by when the test has long put it down.
    static let leaveSoon = "com.paulbarrett.fourfold.undoprobe.leaveSoon"
    static weak var window: UIWindow?
    static var heldAtLeave = "never"
    /// …and a host HIDING the page under a finger that stays down: `visibility` goes off, as the extension's view controller sets it, and on again 0.3 s later.
    static let hidePage = "com.paulbarrett.fourfold.undoprobe.hidePage"
    static weak var visibility: FourfoldViewVisibility?
    static var heldAfterHide = "never"
    /// The same whatever is held, 0.7 s from now; `swapHidden` also gives the audio unit another document while the page is away: the one `keepState` put by.
    static let hideSoon = "com.paulbarrett.fourfold.undoprobe.hideSoon", swapHidden = "com.paulbarrett.fourfold.undoprobe.swapHidden", keepState = "com.paulbarrett.fourfold.undoprobe.keepState"
    /// A host automation write that mutes output A, whatever is under a finger then: 0.7 s from now, or 0.7 s after the document next changes.
    static let muteSoon = "com.paulbarrett.fourfold.undoprobe.hostMuteSoon", muteAtEdit = "com.paulbarrett.fourfold.undoprobe.hostMuteAtEdit"
    static func mute() { au?.parameterTree?.allParameters.first(where: { $0.displayName == "Out a Mute" })?.value = 1 }
    static func hideSoon(swap: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            visibility?.onScreen = false
            if swap, let s = launchState { DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { au?.fullState = s } }      // the page has been told by then
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { visibility?.onScreen = true }
        }
    }
    static func onceHeld(tries: Int = 50, _ act: @escaping (FourfoldAudioUnit) -> Void) {
        guard let au, tries > 0 else { return }
        guard au.probeHeld != "0" else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { onceHeld(tries: tries - 1, act) }; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { heldAtLeave = au.probeHeld; act(au) }
    }
    static func onceEdited(from was: PluginState? = nil, tries: Int = 100, _ act: @escaping () -> Void) {
        guard let au, tries > 0 else { return }
        let doc = au.savedDocumentValue
        guard let was, was != doc else { DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { onceEdited(from: was ?? doc, tries: tries - 1, act) }; return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7, execute: act)
    }
    /// What VoiceOver steps through, in its order: the window's accessibility elements as UIKit hands them out. (A UI test's own tree isn't in that order, and has the hidden ones in it.) One line each in tmp/reading-order.txt:
    /// "[ name" and "]" round a named group; an element's label, then its traits (`UIAccessibilityTraits`' raw value).
    static let readingOrder = "com.paulbarrett.fourfold.undoprobe.readingOrder"
    static func writeReadingOrder() {
        var out: [String] = []
        func walk(_ o: NSObject) {
            if let v = o as? UIView, v.isHidden || v.alpha < 0.01 { return }
            if o.accessibilityElementsHidden { return }
            let name = o.accessibilityLabel ?? "", traits = "\t\(o.accessibilityTraits.rawValue)"
            if o.isAccessibilityElement { out.append(name + traits); return }
            let count = o.accessibilityElementCount()
            let inside = (o.accessibilityElements as? [NSObject]) ?? (count > 0 && count != NSNotFound ? (0..<count).compactMap { o.accessibilityElement(at: $0) as? NSObject } : (o as? UIView)?.subviews ?? [])
            guard !inside.isEmpty else { return }
            let group = !name.isEmpty || !o.accessibilityTraits.isEmpty
            if group { out.append("[ " + name + traits) }
            inside.forEach(walk)
            if group { out.append("]") }
        }
        if let window { walk(window) }
        try? out.joined(separator: "\n").write(to: FileManager.default.temporaryDirectory.appendingPathComponent("reading-order.txt"), atomically: true, encoding: .utf8)
    }
    static func openSettings() { if let url = URL(string: "app-settings:") { window?.windowScene?.open(url, options: nil) } }
    static func leave() {
        heldAtLeave = "never"
        onceHeld { _ in openSettings() }
    }
    static func hide() {
        heldAtLeave = "never"; heldAfterHide = "never"
        onceHeld { au in
            visibility?.onScreen = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { heldAfterHide = au.probeHeld; visibility?.onScreen = true }
        }
    }
    static func install(au: FourfoldAudioUnit?) {
        guard !installed, let au else { return }
        installed = true
        self.au = au
        launchState = au.fullState
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for name in [loadPreset, restoreLaunch, userPreset, writeParam, stopPage, runPage, leaveApp, leaveAtEdit, leaveSoon, hidePage, hideSoon, swapHidden, keepState, muteSoon, muteAtEdit, readingOrder] {
            CFNotificationCenterAddObserver(center, nil, { _, _, n, _, _ in
                DispatchQueue.main.async {
                    switch n?.rawValue as String? {
                    case FourfoldUndoProbeHost.loadPreset: FourfoldUndoProbeHost.au?.loadFactoryPreset(named: "FIVE ON EIGHT")
                    case FourfoldUndoProbeHost.restoreLaunch: if let s = FourfoldUndoProbeHost.launchState { FourfoldUndoProbeHost.au?.fullState = s }
                    case FourfoldUndoProbeHost.userPreset:
                        if let au = FourfoldUndoProbeHost.au, let p = au.userPresets.first(where: { !au.opensPreset($0.name) }) ?? au.userPresets.last { au.currentPreset = p }
                    case FourfoldUndoProbeHost.writeParam:
                        if let p = FourfoldUndoProbeHost.au?.parameterTree?.allParameters.first(where: { $0.displayName == "Key Root" }) { p.value = p.value == 5 ? 7 : 5 }
                    case FourfoldUndoProbeHost.stopPage: FourfoldUndoProbeHost.pageStopped = true
                    case FourfoldUndoProbeHost.runPage: FourfoldUndoProbeHost.pageStopped = false
                    case FourfoldUndoProbeHost.leaveApp: FourfoldUndoProbeHost.leave()
                    case FourfoldUndoProbeHost.leaveAtEdit: FourfoldUndoProbeHost.onceEdited { FourfoldUndoProbeHost.openSettings() }
                    case FourfoldUndoProbeHost.leaveSoon: DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { FourfoldUndoProbeHost.openSettings() }
                    case FourfoldUndoProbeHost.hidePage: FourfoldUndoProbeHost.hide()
                    case FourfoldUndoProbeHost.hideSoon: FourfoldUndoProbeHost.hideSoon(swap: false)
                    case FourfoldUndoProbeHost.swapHidden: FourfoldUndoProbeHost.hideSoon(swap: true)
                    case FourfoldUndoProbeHost.muteSoon: DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { FourfoldUndoProbeHost.mute() }
                    case FourfoldUndoProbeHost.muteAtEdit: FourfoldUndoProbeHost.onceEdited { FourfoldUndoProbeHost.mute() }
                    case FourfoldUndoProbeHost.readingOrder: FourfoldUndoProbeHost.writeReadingOrder()
                    case FourfoldUndoProbeHost.keepState: FourfoldUndoProbeHost.launchState = FourfoldUndoProbeHost.au?.fullState
                    default: break
                    }
                }
            }, name as CFString, nil, .deliverImmediately)
        }
    }
}

/// The window the page is in, for `leaveApp` (an extension has no `UIApplication.shared` to ask).
private struct FourfoldUndoProbeWindow: UIViewRepresentable {
    final class Anchor: UIView { override func didMoveToWindow() { super.didMoveToWindow(); if let window { FourfoldUndoProbeHost.window = window } } }
    func makeUIView(context: Context) -> Anchor { let v = Anchor(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: Anchor, context: Context) {}
}
