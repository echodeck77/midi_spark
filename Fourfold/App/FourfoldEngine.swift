//  FourfoldEngine.swift
//  FOURFOLD Step 3 (2026-10-23, Docs/standalone-plan.md): the standalone app as the AU's SECOND HOST — the same blocks AUM supplies today, supplied by the app. ONE integration path (the AU class, built directly in-process; no
//  registration, no extension loading), never the Kernel itself.
//
//   · A silent AVAudioEngine SOURCE NODE is the sample-accurate render thread: its callback pulls the AU's render block with the buffer's own timestamp (the standard MIDI-app trick; also what lets iOS keep the app alive in the background).
//   · `FourfoldTransportClock` is the internal transport behind the `transportStateBlock` / `musicalContextBlock` (beat DERIVED from the render timeline); the UI reaches it only through `FourfoldTransportMailbox` (desired state, atomics).
//   · The AU's `midiOutputEventBlock` → `FourfoldMIDI.send`, each message stamped with the host time of its sample.
//   · CoreMIDI input → `scheduleMIDIEventBlock` (cable 0).
//  Everything on the audio thread is allocation-free: a preallocated scratch AudioBufferList, one clock value, and the CoreMIDI packet buffer.

import AVFoundation
import UIKit
import AudioToolbox
import Atomics

/// The UI's side of the transport: DESIRED state, read by the audio thread each buffer (level-triggered — see `FourfoldTransportClock.sync`).
final class FourfoldTransportMailbox {
    private let playingFlag = ManagedAtomic<Bool>(false)
    private let tempoBits = ManagedAtomic<UInt64>(Double(120).bitPattern)
    #if FOURFOLD_LINK   // ABLETON LINK is OFF until after release — see `Docs/standalone-plan.md` "Ableton Link" for the switch
    // ABLETON LINK: the main thread's side. `linkFollows` = the user has Link enabled (Ableton's own switch); the clock then takes its beat from the session. The other three are ONE-SHOT requests the pump
    // consumes: Fourfold only ever writes to the session when the user did something, never because its own state differs (that would push its tempo onto everyone the moment it joined).
    private let linkFollowsFlag = ManagedAtomic<Bool>(false)
    private let linkPlayWord = ManagedAtomic<Int>(0)          // 0 nothing · 1 stop · 2 play
    private let linkTempoBits = ManagedAtomic<UInt64>(0)      // 0 nothing · else the tempo the user picked
    private let linkAdoptFlag = ManagedAtomic<Bool>(false)    // Link was just enabled while the audio runs: hand the running transport to it
    #endif
    // HEADER v2 §6.2: a one-shot "■ while stopped → return to bar 1" request. Set from the main thread (the ■ button),
    // consumed once by `pump` on the render thread (same atomic-flag pattern as `playing`).
    private let returnFlag = ManagedAtomic<Bool>(false)
    var returnRequested: Bool {
        get { returnFlag.load(ordering: .relaxed) }
        set { returnFlag.store(newValue, ordering: .relaxed) }
    }
    var playing: Bool {
        get { playingFlag.load(ordering: .relaxed) }
        set { playingFlag.store(newValue, ordering: .relaxed) }
    }
    var tempo: Double {
        get { Double(bitPattern: tempoBits.load(ordering: .relaxed)) }
        set { tempoBits.store(newValue.bitPattern, ordering: .relaxed) }
    }
    #if FOURFOLD_LINK
    var linkFollows: Bool {
        get { linkFollowsFlag.load(ordering: .relaxed) }
        set { linkFollowsFlag.store(newValue, ordering: .relaxed) }
    }
    func requestLinkPlaying(_ on: Bool) { linkPlayWord.store(on ? 2 : 1, ordering: .relaxed) }
    func takeLinkPlaying() -> Bool? { let w = linkPlayWord.exchange(0, ordering: .relaxed); return w == 0 ? nil : w == 2 }
    func requestLinkTempo(_ bpm: Double) { linkTempoBits.store(bpm.bitPattern, ordering: .relaxed) }
    func takeLinkTempo() -> Double? { let b = linkTempoBits.exchange(0, ordering: .relaxed); return b == 0 ? nil : Double(bitPattern: b) }
    var linkTempoPending: Bool { linkTempoBits.load(ordering: .relaxed) != 0 }
    func requestLinkAdopt() { linkAdoptFlag.store(true, ordering: .relaxed) }
    func takeLinkAdopt() -> Bool { linkAdoptFlag.exchange(false, ordering: .relaxed) }
    #endif
}

final class FourfoldEngine {
    let au: FourfoldAudioUnit
    let midi = FourfoldMIDI()
    let mailbox = FourfoldTransportMailbox()

    private static let maxFrames: AVAudioFrameCount = 4096
    private var inputGate = FourfoldInputGate()   // CoreMIDI's receive thread only
    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private var renderBlock: AURenderBlock?
    private var observers: [NSObjectProtocol] = []
    // IDLE RELEASE (2026-11-13): the engine + shared session are held ONLY while playing. A short grace keeps them warm across a rapid stop→start so we don't re-setup on every transport nudge.
    private var releaseWork: DispatchWorkItem?
    private static let stopGrace: TimeInterval = 2.0
    // A drum previewed while the song is stopped (`preview`): what ends its note, and when the last buffer was rendered for one.
    private var previewEnd: DispatchWorkItem?
    private var previewAt: TimeInterval = 0
    private static let previewSeconds = 0.12      // the Router's gate for it
    private static let stoppedFrames = 512

    // ── audio-thread state (written only inside `pump`; the host blocks read it from within the AU's render call on the same thread) ──
    private var clock: FourfoldTransportClock
    private var sampleRate: Double
    private var lastSampleTime = 0.0, lastFrames = 0.0      // the last buffer: where it began, how long it was
    private var bufferSample = 0.0
    private var bufferHost: UInt64 = 0
    private let timebase: (numer: UInt32, denom: UInt32)
    private let scratch: UnsafeMutableAudioBufferListPointer
    private let scratchData: [UnsafeMutablePointer<Float>]

    #if FOURFOLD_LINK
    // ABLETON LINK (2026-10-24 ferry): one ABLLinkRef for the app's lifetime, created alongside the
    // AVAudioEngine. `linkRef` is read/written from `pump` (the audio thread, via the audio-thread-safe
    // ABLLinkCapture/CommitAudioSessionState pair — "lockfree" per ABLLink.h, consistent with this
    // file's own no-locks/no-allocation render-path rule) AND exposed read-only to the app layer
    // (`link`) for the main-thread callback registration and the settings view controller, which use
    // the SEPARATE app-thread API (ABLLinkCapture/CommitAppSessionState) — never the audio-thread one.
    private var linkRef: ABLLinkRef?
    var link: ABLLinkRef? { linkRef }
    private var linkWasPlaying = false          // audio thread: the session's transport as of the last buffer (its rising edge asks for the next shared bar line)
    private var linkWasFollowing = false        // audio thread
    private var presence = FourfoldLinkPresence()   // main thread: who needs the audio / the network while stopped or in the background
    #endif

    private(set) var startError: String?

    init(tempo: Double = 120) throws {
        var tb = mach_timebase_info_data_t(); mach_timebase_info(&tb)
        timebase = (tb.numer, tb.denom)
        // IDLE RELEASE: launch builds the graph (so the kernel is live for the UI) but does NOT activate the session or start the engine — an open-but-stopped Fourfold must not anchor/degrade other apps' audio (the system-wide crackle). `ensureRunning()` claims the hardware on the first play; `scheduleRelease()` hands it back when stopped.
        let rate = Self.sessionSampleRate()
        sampleRate = rate
        clock = FourfoldTransportClock(sampleRate: rate, tempo: tempo)
        mailbox.tempo = clock.tempo
        #if FOURFOLD_LINK
        linkRef = ABLLinkNew(clock.tempo)   // the SAVED tempo from the start: Link may already be enabled, and setting it afterwards would change a running session (Ableton's TEMPO-2)
        #endif
        au = try FourfoldAudioUnit(componentDescription: FourfoldAudioUnit.componentDescription, options: [])
        let tapeURL = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Fourfold/Session/session.tape")
        if CommandLine.arguments.contains("--fresh") { try? FileManager.default.removeItem(at: tapeURL) }   // UI tests start from an empty reel, like the factory document
        au.useDurableTape(at: tapeURL)                                                                        // REEL PHASE 1d: the session survives a relaunch (before the engine starts)
        scratch = AudioBufferList.allocate(maximumBuffers: 2)
        scratchData = (0..<2).map { _ in
            let p = UnsafeMutablePointer<Float>.allocate(capacity: Int(Self.maxFrames)); p.initialize(repeating: 0, count: Int(Self.maxFrames)); return p
        }
        for i in 0..<2 { scratch[i] = AudioBuffer(mNumberChannels: 1, mDataByteSize: Self.maxFrames * 4, mData: scratchData[i]) }
        installHostBlocks()
        au.onKitPreview = { [weak self] in self?.preview() }
        // Incoming MIDI is processed only while PLAYING (the engine renders only then — idle release). Dropping it when stopped also stops stale events queueing up and firing as stuck notes on the next play. The exception, the release
        // of a key the engine holds, is `FourfoldInputGate`'s.
        midi.onInput = { [weak self] bytes, length in
            guard let self, self.inputGate.admits(bytes, length, playing: self.mailbox.playing) else { return }
            self.au.scheduleMIDIEventBlock?(AUEventSampleTimeImmediate, 0, length, bytes)
        }
        try buildGraph()   // allocate the AU's render resources + the source node, but DON'T start the engine — the hardware is claimed lazily on the first play
        observe()
    }

    deinit {
        for o in observers { NotificationCenter.default.removeObserver(o) }
        engine.stop()
        Self.deactivateSession()   // don't leave the shared session active after the engine is gone
        if au.renderResourcesAllocated { au.deallocateRenderResources() }
        scratchData.forEach { $0.deallocate() }
        free(scratch.unsafeMutablePointer)
        #if FOURFOLD_LINK
        if let linkRef { ABLLinkDelete(linkRef) }
        #endif
    }

    func setPlaying(_ on: Bool) {
        if on { endPreview() }
        mailbox.playing = on
        #if FOURFOLD_LINK
        if mailbox.linkFollows { mailbox.requestLinkPlaying(on) }
        presence.playing = on; applyPresence()
        flushLinkRequests()
        #else
        if on { ensureRunning() } else { scheduleRelease() }   // IDLE RELEASE: hold the hardware only while playing
        #endif
    }
    /// The USER picked a tempo (with Link compiled in it is also proposed to the session).
    func setTempo(_ bpm: Double) {
        mailbox.tempo = FourfoldTransportClock.clamped(bpm)
        #if FOURFOLD_LINK
        mailbox.requestLinkTempo(mailbox.tempo)
        flushLinkRequests()
        #endif
    }
    /// HEADER v2 §6.2: ■ while stopped — return the transport to bar 1 beat 1 and silence every output (note-off for each
    /// sounding note + CC123 on every output channel, via the existing `euclideousAllNotesOff` path). Only meaningful stopped.
    func returnToStart() {
        au.euclideousAllNotesOff()        // note-offs + CC123 per output channel (Router.process's euclideousAllNotesOff branch)
        mailbox.returnRequested = true    // the next buffer resets the beat to 0 (only while stopped)
        if !engine.isRunning, !mailbox.playing { au.setEuclideousKitAudition(lane: 0, note: 0, vel: 0, seq: 0) }      // (0 = none) one asked for while a phone call had the audio was not heard: it must not come out with ■
        renderStopped(after: Double(Self.maxFrames))
    }
    /// Is the audio held at this moment? (IDLE RELEASE; asked by the self-test.)
    var audioRuns: Bool { engine.isRunning }
    /// ■ takes effect in the audio thread's next buffer, and two seconds after a stop there is no next one (IDLE RELEASE): the song stayed where it had stopped, and the outputs heard nothing of it, until PLAY (Paul 2026-12-26). So that one buffer is
    /// rendered here, as the audio thread would. No session is made active and no hardware started: other apps' sound isn't touched. MAIN THREAD, where the engine is started and stopped too, so there is no audio thread beside it.
    /// `after`: how many samples after the start of the last buffer; 0 = right behind it.
    private func renderStopped(after samples: Double = 0) {
        guard !engine.isRunning, !mailbox.playing, let render = renderBlock else { return }
        lastSampleTime += max(lastFrames, samples); lastFrames = Double(Self.stoppedFrames)      // past every buffer there has been
        var ts = AudioTimeStamp(); ts.mFlags = [.sampleTimeValid, .hostTimeValid]
        _ = renderBuffer(render, &ts, frames: AVAudioFrameCount(Self.stoppedFrames), sample: lastSampleTime, host: mach_absolute_time())
    }
    /// A drum tapped on the KIT tab while the song is stopped (Paul 2026-12-27). Once the audio has been let go nothing rendered it, and the last one tapped came out with the next PLAY. As with ■ the buffer that starts its note is rendered here, and
    /// the rest when the note is due to end: no session is made active, so other apps' sound isn't touched. Inside the grace the audio thread plays it, and the grace starts again, so that the audio is not let go between a note and its end. MAIN THREAD.
    private func preview() {
        guard !mailbox.playing else { return }
        let now = ProcessInfo.processInfo.systemUptime, runs = engine.isRunning
        if runs { if !wantsHardware { scheduleRelease() } } else { renderStopped(after: previewEnd == nil ? Double(Self.maxFrames) : (now - previewAt) * sampleRate) }      // (another lane's note may still be sounding: it keeps its length)
        previewAt = now; previewEnd?.cancel()
        let end = DispatchWorkItem { [weak self] in self?.endPreview() }
        previewEnd = end
        DispatchQueue.main.asyncAfter(deadline: .now() + (runs ? 4 : 1) * Self.previewSeconds, execute: end)
    }
    /// Its note ends: when it is due; or before, as PLAY starts the audio thread or the app lets it go. (With the audio thread running that one ends it.)
    private func endPreview() {
        guard let end = previewEnd else { return }
        end.cancel(); previewEnd = nil
        // Buffer after buffer up to the note's end, with no gap: the engine's silence net takes a note that ended in a gap for a stuck one (a debug build stops there, `Kernel.healStuckNotes`).
        for _ in 0..<(Int(Self.previewSeconds * sampleRate) / Self.stoppedFrames + 2) { renderStopped() }
    }
    #if FOURFOLD_LINK
    /// Ableton's own switch changed (or was read at launch). MAIN THREAD, like everything in this block.
    func setLinkEnabled(_ on: Bool, startStopSync: Bool) {
        let was = mailbox.linkFollows
        if on, !was, let linkRef {
            if engine.isRunning { mailbox.requestLinkAdopt() } else {
                // Stopped: a "playing" left in the session state from before must not start us, or be sent to the others.
                let state = ABLLinkCaptureAppSessionState(linkRef)
                if ABLLinkIsPlaying(state) != mailbox.playing { ABLLinkSetIsPlaying(state, mailbox.playing, mach_absolute_time()); ABLLinkCommitAppSessionState(linkRef, state) }
            }
        }
        mailbox.linkFollows = on
        presence.linkEnabled = on; presence.startStopSync = startStopSync
        applyPresence(release: engine.isRunning)   // (at launch there is nothing to release)
    }
    /// Another app started or stopped the shared transport. The session already says so (the pump reads it there); this keeps the hardware and the MIDI-input gate in step, and asks Link for nothing.
    func linkTransportChanged(_ on: Bool) {
        guard mailbox.linkFollows else { return }
        if on { endPreview() }
        mailbox.playing = on; presence.playing = on; applyPresence()
    }
    /// The session's tempo in Fourfold's range, or nil while a tempo the user has just picked is still on its way there (the older value would make the readout step back).
    func linkSessionTempo() -> Double? {
        guard let linkRef, !mailbox.linkTempoPending else { return nil }
        return FourfoldLinkTempo.shown(session: ABLLinkGetTempo(ABLLinkCaptureAppSessionState(linkRef)))
    }
    /// The internal clock's tempo for when Link is switched off: the session's last one, NOT proposed back.
    func adoptLinkTempo(_ bpm: Double) { mailbox.tempo = FourfoldTransportClock.clamped(bpm) }

    private func applyPresence(release: Bool = true) {
        if let linkRef { ABLLinkSetActive(linkRef, presence.linkActive) }
        if presence.holdsAudio { ensureRunning() } else if release { scheduleRelease() }   // IDLE RELEASE: hold the hardware only while playing, or while another Link app may start us
    }
    /// With no audio thread running the requests go in from here instead (LinkKit: never from both threads at once).
    private func flushLinkRequests() {
        guard let linkRef, !engine.isRunning else { return }
        let tempo = mailbox.takeLinkTempo(), play = mailbox.takeLinkPlaying()
        guard tempo != nil || play != nil else { return }
        let state = ABLLinkCaptureAppSessionState(linkRef), now = mach_absolute_time()
        if let tempo { ABLLinkSetTempo(state, FourfoldLinkTempo.proposal(local: tempo, session: ABLLinkGetTempo(state)), now) }
        if let play { ABLLinkSetIsPlaying(state, play, now) }
        ABLLinkCommitAppSessionState(linkRef, state)
    }
    #endif

    // MARK: - the host blocks (what AUM supplies)

    private func installHostBlocks() {
        au.transportStateBlock = { [unowned self] flags, _, _, _ in
            flags?.pointee = self.clock.playing ? .moving : []
            return true
        }
        au.musicalContextBlock = { [unowned self] bpm, tsNum, tsDen, beat, offsetToNextBeat, measureDownbeat in
            let b = self.clock.beat(at: self.bufferSample)
            bpm?.pointee = self.clock.tempo
            tsNum?.pointee = 4; tsDen?.pointee = 4
            beat?.pointee = b
            offsetToNextBeat?.pointee = self.clock.samplesToNextBeat(at: self.bufferSample)
            measureDownbeat?.pointee = (b / 4).rounded(.down) * 4
            return true
        }
        au.midiOutputEventBlock = { [unowned self] sampleTime, cable, length, bytes in
            let host = fourfoldHostTime(eventSample: sampleTime, baseSample: self.bufferSample, baseHost: self.bufferHost, sampleRate: self.sampleRate,
                                        numer: self.timebase.numer, denom: self.timebase.denom)
            self.midi.send(cable: Int(cable), bytes: bytes, length: length, hostTime: host)
            return noErr
        }
    }

    // MARK: - the graph

    private static func configureSession() throws {
        let s = AVAudioSession.sharedInstance()
        try s.setCategory(.playback, mode: .default, options: [.mixWithOthers])   // silent output, never ducks or stops another app's audio
        // NO preferred IO buffer: Fourfold is MIDI-only and its output is silence, so it has no latency need of its own — and forcing the
        // SHARED hardware buffer (it was 0.005 s) reconfigured the device's audio route, degrading every other app's audio (YouTube etc.)
        // until a restart. MIDI stays sample-accurate regardless: events carry their own host time (see `installHostBlocks` / `pump`), so the
        // render-buffer granularity never affects MIDI timing. Accept whatever buffer the system / the foreground audio app already set.
        try s.setActive(true)
    }
    /// Release the shared session on the way out, so a backgrounded-then-terminated instance never leaves a silent `.playback` session
    /// holding the audio route. `.notifyOthersOnDeactivation` lets a paused app resume. (Background MIDI still works while the app lives —
    /// `UIBackgroundModes: audio` keeps the session active until the app actually goes away.)
    private static func deactivateSession() {
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    private static func sessionSampleRate() -> Double {
        let r = AVAudioSession.sharedInstance().sampleRate
        return r > 0 ? r : 48_000
    }

    /// (Re)build the AU's resources and the source node for the current session sample rate.
    private func buildGraph() throws {
        let fmt = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)!
        if au.renderResourcesAllocated { au.deallocateRenderResources() }
        try au.inputBusses[0].setFormat(fmt)
        try au.outputBusses[0].setFormat(fmt)
        au.maximumFramesToRender = Self.maxFrames
        try au.allocateRenderResources()
        renderBlock = au.renderBlock
        if let old = sourceNode { engine.detach(old) }
        let node = AVAudioSourceNode(format: fmt) { [unowned self] isSilence, timestamp, frameCount, output in
            self.pump(isSilence, timestamp, frameCount, output)
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: fmt)
        sourceNode = node
        engine.prepare()
    }

    /// AUDIO THREAD: advance the internal transport to this buffer's start, then render the AU for it. The node's own output stays silent.
    private func pump(_ isSilence: UnsafeMutablePointer<ObjCBool>, _ timestamp: UnsafePointer<AudioTimeStamp>, _ frameCount: AVAudioFrameCount,
                      _ output: UnsafeMutablePointer<AudioBufferList>) -> OSStatus {
        isSilence.pointee = true
        for b in UnsafeMutableAudioBufferListPointer(output) { if let d = b.mData { memset(d, 0, Int(b.mDataByteSize)) } }
        guard let render = renderBlock, frameCount <= Self.maxFrames else { return noErr }
        var ts = timestamp.pointee
        let t = ts.mSampleTime
        lastSampleTime = t; lastFrames = Double(frameCount)
        let host = ts.mFlags.contains(.hostTimeValid) ? ts.mHostTime : mach_absolute_time()
        #if FOURFOLD_LINK
        if let linkRef { return pumpLink(linkRef, render, &ts, frameCount, host) }
        #endif
        return renderBuffer(render, &ts, frames: frameCount, sample: t, host: host)
    }

    /// One whole buffer on the internal transport: the clock takes up what the UI asked for since the last one, then the AU renders. (The audio thread; or, when there is none, `renderStopped`.)
    private func renderBuffer(_ render: AURenderBlock, _ ts: inout AudioTimeStamp, frames: AVAudioFrameCount, sample: Double, host: UInt64) -> OSStatus {
        clock.sync(desiredPlaying: mailbox.playing, desiredTempo: mailbox.tempo, at: sample)
        returnIfAsked()
        return renderPart(render, &ts, frames: frames, sample: sample, host: host)
    }

    /// HEADER v2 §6.2: ■ while stopped → bar 1 beat 1 (the note-off/CC123 silence rode the main-thread euclideousAllNotesOff)
    private func returnIfAsked() {
        if mailbox.returnRequested { mailbox.returnRequested = false; if !clock.playing { clock.returnToStart() } }
    }

    /// AUDIO THREAD: one call of the AU's render block, for `frames` samples from `sample` (whole buffers, except the one a Link start falls inside).
    private func renderPart(_ render: AURenderBlock, _ ts: inout AudioTimeStamp, frames: AVAudioFrameCount, sample: Double, host: UInt64) -> OSStatus {
        ts.mSampleTime = sample; ts.mHostTime = host
        bufferSample = sample; bufferHost = host
        for i in 0..<2 { scratch[i].mDataByteSize = frames * 4 }
        var flags = AudioUnitRenderActionFlags()
        _ = render(&flags, &ts, frames, 0, scratch.unsafeMutablePointer, nil)
        return noErr
    }

    #if FOURFOLD_LINK
    /// AUDIO THREAD: the same, with Link compiled in. Capture → apply what the user asked for since the last buffer → commit only if something was asked → take this buffer's beat from the session. The capture/commit pair is lock-free (ABLLink.h).
    /// With Link not enabled the internal clock runs exactly as without it; the user's tempo is still written to our own (unshared) session state, so enabling Link later starts from it (TEMPO-5).
    /// No output latency is added: Ableton asks for it so that SOUND leaves in time, and Fourfold sends MIDI stamped with the host time each note is due.
    private func pumpLink(_ linkRef: ABLLinkRef, _ render: AURenderBlock, _ ts: inout AudioTimeStamp, _ frameCount: AVAudioFrameCount, _ host: UInt64) -> OSStatus {
        let t = ts.mSampleTime, frames = Int(frameCount), follows = mailbox.linkFollows
        let state = ABLLinkCaptureAudioSessionState(linkRef)
        var changed = false
        if let bpm = mailbox.takeLinkTempo() {
            ABLLinkSetTempo(state, FourfoldLinkTempo.proposal(local: bpm, session: ABLLinkGetTempo(state)), host); changed = true
        }
        guard follows else {
            if changed { ABLLinkCommitAudioSessionState(linkRef, state) }
            if linkWasFollowing { linkWasFollowing = false; linkWasPlaying = false; clock.leaveLink(at: t) }
            _ = mailbox.takeLinkPlaying()
            return renderBuffer(render, &ts, frames: frameCount, sample: t, host: host)
        }
        linkWasFollowing = true
        let session = ABLLinkGetTempo(state), ratio = FourfoldLinkTempo.ratio(session: session), quantum = FourfoldLinkTempo.quantum(session: session)
        if mailbox.takeLinkAdopt() {      // just enabled: our transport carries on at its own beat (BEATTIME-1); nothing we were not doing starts
            if ABLLinkIsPlaying(state) != clock.playing { ABLLinkSetIsPlaying(state, clock.playing, host) }
            if clock.playing { ABLLinkRequestBeatAtTime(state, clock.beat(at: t) / ratio, host, quantum) }
            linkWasPlaying = clock.playing; changed = true
        }
        if let play = mailbox.takeLinkPlaying(), ABLLinkIsPlaying(state) != play { ABLLinkSetIsPlaying(state, play, host); changed = true }
        let playing = ABLLinkIsPlaying(state)
        if playing, !linkWasPlaying { ABLLinkRequestBeatAtStartPlayingTime(state, 0, quantum); changed = true }   // alone: at once · with others: on their next bar line
        linkWasPlaying = playing
        if changed { ABLLinkCommitAudioSessionState(linkRef, state) }

        let end = hostTime(host, plus: frames), tempo = session * ratio
        let b0 = ABLLinkBeatAtTime(state, host, quantum) * ratio, b1 = ABLLinkBeatAtTime(state, end, quantum) * ratio
        let window = clock.follow(linkPlaying: playing, startBeat: b0, endBeat: b1, tempo: tempo, frames: frames, at: t)
        returnIfAsked()
        guard let start = window.start else { return renderPart(render, &ts, frames: frameCount, sample: t, host: host) }
        if start > 0 { _ = renderPart(render, &ts, frames: AVAudioFrameCount(start), sample: t, host: host) }
        let sample = t + Double(start)
        clock.beginLink(startBeat: b0 + (b1 - b0) * Double(start) / Double(frames), endBeat: b1, tempo: tempo, frames: frames - start, at: sample)
        return renderPart(render, &ts, frames: AVAudioFrameCount(frames - start), sample: sample, host: hostTime(host, plus: start))
    }
    private func hostTime(_ host: UInt64, plus frames: Int) -> UInt64 {
        host &+ UInt64(Double(frames) / sampleRate * 1_000_000_000 * Double(timebase.denom) / Double(timebase.numer))
    }
    #endif

    // MARK: - route changes, interruptions

    private func observe() {
        let nc = NotificationCenter.default
        // A config change (route/rate) matters only while we actually hold the hardware (playing). When released (idle) the engine isn't running, so there is nothing to rebuild — and we must NOT re-claim the route.
        observers.append(nc.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in
            guard let self, self.engine.isRunning else { return }
            self.rebuildAndRestart()
        })
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt, AVAudioSession.InterruptionType(rawValue: raw) == .ended else { return }
            if let self, self.wantsHardware { self.ensureRunning() }   // reclaim the session only if we're still meant to be playing
        })
        observers.append(nc.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { [weak self] _ in
            #if FOURFOLD_LINK
            if let self, let link = self.linkRef { self.presence.foreground = true; ABLLinkSetActive(link, self.presence.linkActive) }
            #endif
            if let self, self.wantsHardware, !self.engine.isRunning { self.ensureRunning() }   // playing-in-background then returning: make sure the engine is up; a stopped Fourfold stays released
        })
        // IDLE RELEASE: backgrounded while stopped → hand the shared route back AT ONCE (no grace), so another foreground app (YouTube etc.) gets the hardware cleanly. While playing we keep it (background MIDI keeps sequencing out).
        observers.append(nc.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            #if FOURFOLD_LINK
            self.presence.foreground = false
            if let link = self.linkRef { ABLLinkSetActive(link, self.presence.linkActive) }   // stopped and out of sight: leave the session, unless another app may start us
            #endif
            guard !self.wantsHardware else { return }
            self.releaseNow()
        })
        // On termination, release the shared session so a dying instance doesn't hold the route (deinit isn't guaranteed on an OS kill; this covers the graceful-exit path).
        observers.append(nc.addObserver(forName: UIApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in self?.releaseNow() })
    }

    // MARK: - IDLE RELEASE (2026-11-13): hold the shared audio hardware only while playing

    /// MAIN THREAD, on PLAY: claim the session + start the engine if they aren't already up. Rebuilds the graph only if the hardware rate changed (or it was never built) — so a normal play after a stop is just `start()`.
    private func ensureRunning() {
        releaseWork?.cancel(); releaseWork = nil
        guard !engine.isRunning else { return }
        do {
            try Self.configureSession()
            let rate = Self.sessionSampleRate()
            if rate != sampleRate || sourceNode == nil {
                clock.timelineWillRestart(lastSampleTime: lastSampleTime, newSampleRate: rate)
                sampleRate = rate
                try buildGraph()
            }
            try engine.start()
            startError = nil
        } catch { startError = "AUDIO ENGINE: \(error.localizedDescription)" }
    }

    /// A config change (route/rate) WHILE PLAYING: rebuild at the new rate and carry the beat over. The session stays active throughout (a route change doesn't deactivate it), so we don't re-`setActive` — which would churn the shared route.
    private func rebuildAndRestart() {
        engine.stop()
        do {
            let rate = Self.sessionSampleRate()
            clock.timelineWillRestart(lastSampleTime: lastSampleTime, newSampleRate: rate)
            sampleRate = rate
            try buildGraph()
            try engine.start()
            startError = nil
        } catch { startError = "AUDIO ENGINE: \(error.localizedDescription)" }
    }

    /// On STOP: release after a short grace, so a rapid stop→start stays warm. A play during the grace cancels it (`ensureRunning`).
    private func scheduleRelease() {
        releaseWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, !self.wantsHardware else { return }
            self.releaseNow()
        }
        releaseWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.stopGrace, execute: w)
    }

    /// MAIN THREAD: stop the audio thread while this object is still fully alive (crash-trap trace, 2026-12-13). The render closures
    /// capture `[unowned self]`; if the last reference went away while the engine ran, `deinit`'s own `engine.stop()` would race a
    /// render callback reading an object that is already being destroyed — and reading a dying unowned reference aborts in Release.
    /// The owner (`FourfoldAppModel.deinit`) calls this first, so by the time `deinit` runs no audio thread is left to read it.
    func shutdown() { releaseNow() }

    /// Release the hardware immediately (backgrounded-idle / termination).
    private func releaseNow() {
        releaseWork?.cancel(); releaseWork = nil
        engine.stop()
        endPreview()
        Self.deactivateSession()
        #if FOURFOLD_LINK
        flushLinkRequests()   // anything the pump had not picked up yet
        #endif
    }

    /// Is there a reason to hold the shared audio hardware? Playing; or, with Link and its Start Stop Sync both on, waiting for another app to start us.
    private var wantsHardware: Bool {
        #if FOURFOLD_LINK
        return presence.holdsAudio
        #else
        return mailbox.playing
        #endif
    }
}
