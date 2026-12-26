//  FourfoldAppModel.swift
//  FOURFOLD Step 3 (2026-10-23): the standalone app's model — owns the engine (the AU + its host), the transport the UI shows, and the session file. There is no host to persist the AU's state, so the app does: `fullState`
//  (the same document AUM would save) goes to Application Support every few seconds while it changes and whenever the app leaves the foreground, and comes back at launch.

import Foundation
import SwiftUI

final class FourfoldAppModel: ObservableObject {
    let engine: FourfoldEngine?
    @Published var playing = false
    @Published var tempo: Double { didSet { fourfoldAppTempo = tempo } }
    let launchError: String?

    #if FOURFOLD_LINK   // ABLETON LINK is OFF until after release — see `Docs/standalone-plan.md` "Ableton Link" for the switch
    // Both mirror LinkKit's own state, through the main-thread callbacks registered in `startLink`. The on/off switch is Ableton's (in its settings pane) and LinkKit stores it; Fourfold has none of its own.
    @Published var linkEnabled = false
    @Published var linkPeerCount = 0
    #if DEBUG
    private let linkSelfTest: FourfoldLinkSelfTest?
    #endif
    #endif

    private var lastSaved: Data?
    private var lastSavedDoc: PluginState?   // BUG HUNT 2026-12-12: the document value behind `lastSaved` (the autosave's cheap "changed?" check)
    private let selfTest = FourfoldSelfTest()
    private let soak = FourfoldSoak()

    /// Crash-trap trace (2026-12-13): stop the engine's audio thread BEFORE the engine can start to deallocate (see `FourfoldEngine.shutdown`).
    deinit { engine?.shutdown() }

    init() {
        let d = UserDefaults.standard
        let saved = CommandLine.arguments.contains("--fresh") ? 120 : FourfoldTransportClock.clamped((d.object(forKey: "fourfold.tempo") as? Double) ?? 120)
        tempo = saved; fourfoldAppTempo = saved   // no didSet inside init
        #if FOURFOLD_LINK && DEBUG
        linkSelfTest = CommandLine.arguments.contains("--link-selftest") ? FourfoldLinkSelfTest() : nil   // before the engine: its peer must already be the running session
        #endif
        var built: FourfoldEngine?; var err: String?
        do { built = try FourfoldEngine(tempo: saved) } catch { err = "AUDIO ENGINE: \(error.localizedDescription)" }
        engine = built; launchError = err
        if !CommandLine.arguments.contains("--fresh") { restoreState() }   // `--fresh`: UI tests start from the factory document, never from the last session
        #if FOURFOLD_LINK
        startLink()
        #if DEBUG
        linkSelfTest?.run(model: self)
        #endif
        #endif
        // `--autoplay`: start the transport at launch (the simulator harness and UI tests have no way to tap PLAY).
        if CommandLine.arguments.contains("--autoplay") { setPlaying(true) }
        // `--midi-selftest`: check the CoreMIDI shell in-process and print the result to stderr (FourfoldSelfTest).
        if CommandLine.arguments.contains("--midi-selftest"), let engine { selfTest.run(engine: engine) }
        if let engine { selfTest.stateTest(engine: engine) }
        if let engine { selfTest.routeTest(engine: engine); selfTest.heldKeyTest(engine: engine); selfTest.returnTest(engine: engine) }
        // `--soak <seconds> [--soak-seed N]`: a long randomised stress run of the live app that checks for stuck notes (FourfoldSoak; Scripts/fourfold-harness/soak.sh).
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--soak"), let engine {
            let secs = (i + 1 < args.count ? Double(args[i + 1]) : nil) ?? 300
            let seed = args.firstIndex(of: "--soak-seed").flatMap { $0 + 1 < args.count ? UInt64(args[$0 + 1]) : nil }
            let fault = args.firstIndex(of: "--soak-fault").flatMap { $0 + 1 < args.count ? Int(args[$0 + 1]) : nil } ?? 0
            soak.run(engine: engine, seconds: secs, seed: seed, faultEvery: fault)
        }
    }

    #if FOURFOLD_LINK
    /// Register LinkKit's callbacks (all on the main thread) and read where it stands. Context-free closures, as in Ableton's LinkHut sample: `self` travels as the context pointer.
    private func startLink() {
        guard let link = engine?.link else { return }
        let me = Unmanaged.passUnretained(self).toOpaque()
        ABLLinkSetSessionTempoCallback(link, { _, c in Unmanaged<FourfoldAppModel>.fromOpaque(c!).takeUnretainedValue().linkTempoChanged() }, me)
        ABLLinkSetStartStopCallback(link, { on, c in Unmanaged<FourfoldAppModel>.fromOpaque(c!).takeUnretainedValue().linkTransportChanged(on) }, me)
        ABLLinkSetIsEnabledCallback(link, { _, c in Unmanaged<FourfoldAppModel>.fromOpaque(c!).takeUnretainedValue().linkSettingsChanged() }, me)
        ABLLinkSetIsStartStopSyncEnabledCallback(link, { _, c in Unmanaged<FourfoldAppModel>.fromOpaque(c!).takeUnretainedValue().linkSettingsChanged() }, me)
        ABLLinkSetNumPeersCallback(link, { n, c in Unmanaged<FourfoldAppModel>.fromOpaque(c!).takeUnretainedValue().linkPeerCount = Int(n) }, me)
        linkPeerCount = Int(ABLLinkNumPeers(link))
        linkSettingsChanged()
    }
    private func linkSettingsChanged() {
        guard let link = engine?.link else { return }
        linkEnabled = ABLLinkIsEnabled(link)
        engine?.setLinkEnabled(linkEnabled, startStopSync: ABLLinkIsStartStopSyncEnabled(link))
        linkTempoChanged()
    }
    /// The session's tempo is shown and kept exactly as it is (120.5 stays 120.5) and never sent back.
    private func linkTempoChanged() {
        guard linkEnabled, let t = engine?.linkSessionTempo(), t != tempo else { return }
        tempo = t; engine?.adoptLinkTempo(t)
        UserDefaults.standard.set(t, forKey: "fourfold.tempo")
    }
    private func linkTransportChanged(_ on: Bool) {
        guard linkEnabled else { return }
        playing = on; engine?.linkTransportChanged(on)
    }
    #endif
    func setPlaying(_ on: Bool) { playing = on; engine?.setPlaying(on) }
    func togglePlaying() { setPlaying(!playing) }
    /// HEADER v2 §6.2: ■ while STOPPED — return the transport to bar 1 beat 1 and silence every output. Playing is unchanged (stays stopped).
    func returnToStart() { engine?.returnToStart() }
    /// − and + (a Link tempo with a fraction steps to the next whole one).
    func stepTempo(up: Bool) { setTempo(fourfoldTempoStep(tempo, up: up)) }
    /// The user picked a tempo: whole numbers only.
    func setTempo(_ bpm: Double) {
        let t = FourfoldTransportClock.clamped(bpm.rounded())
        tempo = t; engine?.setTempo(t)
        UserDefaults.standard.set(t, forKey: "fourfold.tempo")
    }

    // MARK: session file

    private var stateURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Fourfold", isDirectory: true)
        return dir.appendingPathComponent("session.state")
    }

    /// Write the AU's full state if it changed since the last write.
    func saveState() {
        engine?.au.flushTape()                                   // REEL PHASE 1d: the tape's open chunk goes to disk with the document
        // BUG HUNT 2026-12-12: the 3 s autosave used to JSON-encode and archive the whole document every time, changed or not. Compare the
        // document value first (a struct compare, no encoding); only a real change pays for the encode. `lastSaved` still guards the write.
        guard let au = engine?.au else { return }
        let doc = au.savedDocumentValue
        if let last = lastSavedDoc, last == doc { return }
        guard let state = au.fullState,
              let data = try? NSKeyedArchiver.archivedData(withRootObject: state, requiringSecureCoding: false) else { return }
        if data == lastSaved { lastSavedDoc = doc; return }
        let url = stateURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if (try? data.write(to: url, options: .atomic)) != nil { lastSaved = data; lastSavedDoc = doc }
    }

    private func restoreState() {
        guard let au = engine?.au, let data = try? Data(contentsOf: stateURL) else { return }
        guard let state = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: [NSDictionary.self, NSArray.self, NSString.self, NSNumber.self, NSData.self, NSDate.self, NSNull.self], from: data) as? [String: Any] else {
            // KEEP UNREADABLE STATE (2026-12-13): a session file that will not unarchive is copied aside before the autosave writes over it, and the page says so.
            au.keepUnreadableState(data, kind: .sessionFile, holdInPlace: false)
            return
        }
        au.fullState = state   // a document inside it that will not decode is kept by the AU (held in place + copied) — the autosave then writes the same bytes back
        lastSaved = data; lastSavedDoc = nil   // the restored document is compared afresh on the next save
    }
}
