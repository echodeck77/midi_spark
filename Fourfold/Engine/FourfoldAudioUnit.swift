//  FourfoldAudioUnit.swift  — FOURFOLD's copy of the AU class (Step 4, 2026-10-23: copied from AUExtension/MidiSparkAudioUnit.swift and renamed; the 8x8 original is frozen). The standalone app builds it directly; the extension
//  returns it from its factory.
//  AUv3 MIDI processor (aumi). Spec v2.8.
//  Declares the MIDI outputs (All + Out_A…Out_D, `FourfoldPorts`) and an EMPTY host parameter tree (the 8x8 State parameters — Step Rate, Swing, 16 transposes, 8 macros — were removed 2026-11-09; see `parameterTree` below),
//  fullState as the host-level Preset (§1/§9), and wires the render kernel.

import Foundation
import AudioToolbox
import AVFoundation
import CoreAudioKit
import QuartzCore
import os.log

public class FourfoldAudioUnit: AUAudioUnit {

    private let kernel = Kernel()
    private var _inputBusses: AUAudioUnitBusArray!
    private var _outputBusses: AUAudioUnitBusArray!
    private var _parameterTree: AUParameterTree!
    // HOST PARAMETERS (RATIFIED 2026-11-16, slice 2): the 70-param set, driven by the ONE pure table `fourfoldParams()`. The value PROVIDER reads a lock-protected cache (never waits on main — the 2026-10-11 deadlock); a host WRITE marshals
    // onto main before it touches the document (invariant 1); `pushingToTree` suppresses the observer while we push the document → tree so a load can't loop.
    private let paramCache = FourfoldParamCache()
    // Crash-trap trace (2026-12-13): the address index was a `lazy var`, first touched from the host's thread (the string callback) or
    // from main (a parameter write) — an unsynchronised lazy init. Both are process-wide statics now (a `static let` is initialised
    // once, thread-safely); the table is pure, so every instance can share it. `uniquingKeysWith` (not `uniqueKeysWithValues`) so a
    // duplicate address could never trap here either — `FourfoldParamTests` pins the addresses unique.
    private static let sharedParamDefs = fourfoldParams()
    private static let sharedParamByAddress: [UInt64: FourfoldParamDef] = Dictionary(sharedParamDefs.map { ($0.address, $0) }, uniquingKeysWith: { a, _ in a })
    private let paramDefs = FourfoldAudioUnit.sharedParamDefs
    private let paramByAddress = FourfoldAudioUnit.sharedParamByAddress
    private var pushingToTree = false   // main thread only: set while syncParameterTreeToDocument writes param.value
    private var document: PluginState { didSet { hostSaveChanged(); instanceModeMayHaveChanged() } }   // HOST SAVE RACE: every change refreshes the host's locked copy. A fresh instance loads the EMPTY "INIT" (the ARC is a named preset); built ONCE in init (Paul 2026-09-11 startup perf — was makeInit'd twice)
    private let store: SnapshotStore
    private var rebuildPending = false
    /// RESTART UNITS (2026-11-04): the host's bar length the restart schedule is simulated with (the page's slow poll hands it over; a change republishes). 4 until the host's meter is known.
    private(set) var restartBarBeats = 4.0
    /// §4.6: the main thread keeps a windowed (non-periodic) restart schedule at least 16 bars ahead of the playhead — it simulates the next block of 1024 bars and republishes. Called from the page's slow poll while the transport runs.
    func extendRestartScheduleIfNeeded(playheadBeat: Double) {
        guard Snap.euclideousRow < store.acquire().cells.count, let p = store.acquire().cells[Snap.euclideousRow].procs.first else { return }
        var grew = false
        for case let set? in [p.restartSchedule, p.chordSchedule1, p.chordSchedule2] where set.windowed {
            guard playheadBeat + 64 * set.barBeats > set.coveredUntil else { continue }   // start well before the 16-bar floor: a block takes tens of milliseconds
            let bars = Int((max(0, playheadBeat) / set.barBeats).rounded(.up)) + 1024
            if EuclideousRestartScheduleMemo.shared.extend(set, untilBars: bars) { grew = true }
        }
        if grew { scheduleRebuild() }
    }
    func setRestartBarBeats(_ v: Double) {
        guard v > 0, abs(v - restartBarBeats) > 1e-9 else { return }
        restartBarBeats = v; scheduleRebuild()
    }
    private var snapshotGeneration: UInt64 = 1

    /// Currently loaded test session id ("—" until one is loaded). Diagnostics only.

    /// Live kernel diagnostics for the debug UI (polled; torn reads are fine for display).
    func kernelDiagnostics() -> KernelDiag { kernel.diag }
    // FREE-RUN CLOCK (Paul 2026-08-25): let the plugin run its own beat when the host transport is stopped + a note is held.
    func setFreeRunEnabled(_ b: Bool) { kernel.setFreeRunEnabled(b) }
    #if DEBUG
    #endif



    /// Document-level edit path (busChannels, receivers, …) — same publish semantics as editScene.
    /// (The page's own undo lives in `FourfoldRootView` — `UndoStack<EuclideousUndoSnapshot>`. This path used to push every edit onto a second, 50-deep stack of whole `PluginState` copies that nothing ever undid from: ≈ 1.9 µs per edit and
    /// ≈ 330 KB of old documents kept alive in the extension, measured 2026-10-25. Removed as UNDO-9.)
    func editDocument(_ mutate: (inout PluginState) -> Void) {
        mutate(&document)
        scheduleRebuild()
        refreshParamCache()   // HOST PARAMETERS (slice 2): keep the host's read cache current for a PAGE edit too (cache-only — no param.value write, so the observer never re-fires)
    }


    // MARK: - CELL MACHINE (feat/EditPageSpike) — per-cell processor CHAIN edits (cell-scoped, undoable via editScene)


    private func passthroughTemplateSlot() -> ProcessorSlot { var s = ProcessorSlot(type: .empty); s.bypassed = true; return s }   // all-bypassed ≡ empty ≡ passthrough
    /// The pointed cell's twin positions (incl. itself) for the grid highlight.

    /// The live document — for the EDIT page's SELECTION undo (which snapshots (selection, document) per select/
    /// deselect and restores both). Separate from the transactional undo stack above (which it never touches).

    /// §5b COLUMN-SUBSET LAP: the held column keys as a bitmask (bit i = column i). Ephemeral, never
    /// persisted; the PERFORM UI sets it while column keys are held and clears it (0) on release /
    /// transport stop / EDIT switch. `laneMask == 0` = no lap (playback follows the true column).
    func setLaneMask(_ mask: UInt16) { kernel.setLaneMask(mask) }
    func reelTouch() { kernel.reelTouch() }                 // THE REEL-TO-REEL: toggle record→replay / resume (Paul 2026-08-18)
    func uiReelState() -> Int { kernel.reelStateValue() }   // 0 off · 1 armed · 2 replaying
    // THE PASS BROWSER (Paul 2026-08-19) reads the SESSION TAPE since REEL PHASE 1c (2026-10-25, Fourfold/Engine/ReelTapeAdapter.swift): every pass played whole since the first play, not the newest 64. All of these are MAIN THREAD.
    var sessionTape: SessionTape { kernel.tape }                // the session tape (main thread only)
    /// REEL PHASE 1d — THE STANDALONE APP keeps its session on disk: one file, restored here before the engine starts, so a relaunch carries on where the last run left off (the tape's clock continues after it). Returns how many
    /// records came back. A file past `tapeFileCapBytes` (about 11 hours of dense music) is set aside as `….previous` and a fresh one started: a stopgap until the reel has a "New session" button.
    @discardableResult
    func useDurableTape(at url: URL) -> Int {
        let tape = kernel.tape
        guard !tape.hasStore else { return 0 }
        var store = TapeStore(url: url, chunkEvents: tape.chunkEvents)
        if let s = store, s.lengthBytes() > FourfoldAudioUnit.tapeFileCapBytes {
            let previous = url.appendingPathExtension("previous")
            s.close()
            try? FileManager.default.removeItem(at: previous); try? FileManager.default.moveItem(at: url, to: previous)
            store = TapeStore(url: url, chunkEvents: tape.chunkEvents)
        }
        guard let store else { return 0 }
        let restored = tape.attach(store: store)
        reelTapeLasts = tape.hasStore
        if restored > 0 { kernel.tapeSetOrigin(tape.endTick()) }
        return restored
    }
    static let tapeFileCapBytes: UInt64 = 96 * 1024 * 1024
    private(set) var reelTapeLasts = false       // the tape is in a file of its own and comes back after a relaunch: the standalone app's
    /// Write every record not yet on disk (the app calls this as it leaves the foreground).
    func flushTape() { kernel.tape.flushNow() }
    /// THE EXTENSION (AUM) has no durable session yet — which instance's tape a relaunched host session should bring back needs an id carried in the host's saved state, and how hosts treat that is not something to guess at (REEL
    /// phase 1d, open item). It still needs the file: older chunks spill to a temporary one so the tape stays inside its 8 MiB, and the file goes when the unit does.
    private func attachSpillTapeIfNeeded() {
        let tape = kernel.tape
        guard !tape.hasStore else { return }
        let dir = FileManager.default.temporaryDirectory
        if !FourfoldAudioUnit.sweptSpills { FourfoldAudioUnit.sweptSpills = true; TapeStore.removeStale(in: dir, prefix: "fourfold-tape-") }
        if let s = TapeStore(url: TapeStore.spillURL(in: dir, prefix: "fourfold-tape-"), chunkEvents: tape.chunkEvents, deleteOnClose: true) { tape.attach(store: s) }   // the name carries this process's id (no file lock — SUSPEND LOCK FIX)
    }
    private static var sweptSpills = false
    func reelExportRangeFiles(fromPass lo: Int, toPass hi: Int, emitterMask: UInt8) -> [(name: String, data: Data)] { kernel.tape.reelExportFiles(from: lo, to: hi, emitterMask: emitterMask) }   // pass RANGE × emitter selection
    func reelRangeRoll(fromPass lo: Int, toPass hi: Int) -> (notes: [ReelDeck.Note], cycle: Double) { let r = kernel.tape.reelRangeRoll(from: lo, to: hi); return (r.notes, r.totalBeats) }   // the concatenated roll for a multi-pass selection
    func reelPassNumbers() -> [Int] { Array(0..<kernel.tape.filedPasses().count) }   // the passes played whole, oldest→newest (shown 1-based)
    func reelPassSignatures() -> [UInt64] { kernel.tape.reelSignatures() }   // per-pass content hash (aligned with passNumbers) → REMOVE DUPLICATES toggle
    func reelPassCounter() -> Int { kernel.tape.filedPasses().count }        // monotone count of passes played whole
    /// The pass the browser is "on": the pinned one, else the newest.
    private func reelFocusPass() -> Int { let n = kernel.tape.filedPasses().count; let sel = kernel.reelSelectedPassNo(); return sel >= 0 && sel < n ? sel : n - 1 }
    private var reelRollCache: (pass: Int, notes: [ReelDeck.Note])?
    func reelSelectedRoll() -> [ReelDeck.Note] {                        // the focus pass's notes (A–D lanes); a whole pass never changes, so it is computed once
        let p = reelFocusPass()
        guard p >= 0 else { return [] }
        if let c = reelRollCache, c.pass == p { return c.notes }
        let notes = kernel.tape.reelRangeRoll(from: p, to: p).notes
        reelRollCache = (p, notes)
        return notes
    }
    func reelSelectedPassNo() -> Int { kernel.reelSelectedPassNo() }     // the currently pinned/selected pass (−1 = auto latest)
    func reelSelectPass(_ p: Int) {                                      // tap a pass → pin it and replay it now (the render thread adopts the staged loop at its next window)
        let t = kernel.tape
        guard let cycle = t.reelPassCycleBeats(p) else { return }
        let events = t.reelPassEvents(p)
        for _ in 0..<8 { if kernel.reelStageLoop(events, cycle: cycle, pass: p) { break }; usleep(500) }   // the render thread holds the buffer for microseconds; give up after a few tries
    }
    // REEL LOOPS (2026-12-23, `Docs/reel-loops.md`): what the reel page reads and asks for. All MAIN THREAD. Beats are the tape's.
    private func reelTicks(_ beat: Double) -> Int { Int((beat * Double(SessionTape.ppq)).rounded()) }
    /// The host's bar as it last played in it. One that has stopped may no longer say (the Kernel then takes 4/4), and that is not a new time signature.
    private func reelBar(_ d: KernelDiag) -> Double { if d.beatsPerBar > 0, d.playing || reelBarPlayed == 0 { reelBarPlayed = d.beatsPerBar }; return reelBarPlayed > 0 ? reelBarPlayed : 4 }
    private var reelBarPlayed = 0.0
    /// What the engine is doing with the tape (`ReelPageModel.poll`), after bringing the tape up to date.
    func reelEngineState() -> ReelEngineState {
        let nd = kernelDiagnostics(), bar = reelBar(nd), r = kernel.looper.report(), end = max(kernel.tape.endTick(), kernel.tapeHeadTick())
        return ReelEngineState(playing: nd.playing, looping: r.looping, counting: r.counting, startsIn: r.startsIn, rangeStart: r.start, rangeEnd: r.end, at: r.at, page: r.page, waiting: r.waiting, endBeat: Double(end) / Double(SessionTape.ppq), barBeats: bar,
                               session: reelSession(holding: nil, barBeats: bar))
    }
    /// §2.7: the session a beat of the tape lies in; nil: the newest.
    func reelSession(holding beat: Double?, barBeats: Double) -> ReelSession { kernel.tape.session(holding: beat.map(reelTicks) ?? .max, bar: max(1, reelTicks(barBeats))) }
    /// §1.2: the length the reel opens with — once round the chord grid(s) the lanes are playing.
    func reelDefaultBars() -> Int {
        let lanes = document.euclideousLinesResolved.prefix(4)
        let inUse = (0..<2).map { g in lanes.contains { !$0.euclideousFixedLane && $0.poolChordsOn && $0.poolChordGrid == g } }
        return reelDefaultLoopBars(grids: document.euclideousChordSetsResolved.map { $0.chordsAdvanceConfig }, inUse: inUse, barBeats: reelBar(kernelDiagnostics()))
    }
    /// Hand the player a request and what it is to play, and return what is in the window [`start`, `start + span`) for the rolls. LOOP plays the window, so they are the same; FOLLOW plays on past it.
    func reelAsk(_ c: ReelCommand, _ r: ReelRange, start: Double, span: Double) -> ReelLoopContent {
        let content = reelContent(start: start, span: span)
        reelAsks += 1
        if r.page > 0 {
            let first = reelTicks(r.start)
            reelHand(c, kernel.tape.followContent(first: first, last: reelTicks(r.start + r.span), page: first + reelTicks(r.top), reach: reelTicks(r.page) + ReelLoopRules.followTicks), r)
        } else { reelHand(c, ReelFollowContent(stream: content.events), r) }
        return content
    }
    /// What is in a window, for the rolls alone.
    func reelContent(start: Double, span: Double) -> ReelLoopContent { kernel.tape.loopContent(from: reelTicks(start), to: reelTicks(start + span), until: reelSessionEnd(start, barBeats: reelBar(kernelDiagnostics()))) }
    /// §2.7: where the session that beat `start` lies in gives way to the next. A window of an earlier one can hang over it.
    private func reelSessionEnd(_ start: Double, barBeats: Double) -> Int { kernel.tape.sessionEnd(holding: reelTicks(start), bar: max(1, reelTicks(barBeats))) }
    /// §6: the notes just before and just after the loop, up to `reach` beats off, inside its session.
    func reelAround(start: Double, span: Double, reach: Double, session s: ReelSession, barBeats: Double) -> [ReelNote] {
        kernel.tape.notesAround(from: reelTicks(start), to: reelTicks(start + span), reach: reelTicks(reach), first: reelTicks(Double(s.firstBar) * barBeats), last: reelTicks(Double(s.firstBar + s.bars) * barBeats))
    }
    /// The page closed: back to the live engine, which has been running underneath. An open page asks again for what was not taken; there is none now, so this must not be lost.
    func reelLeave() { reelAsks += 1; leave(reelAsks) }
    private func leave(_ ask: Int) {
        guard ask == reelAsks else { return }                                                            // (a page opened since wants something else)
        if reelHand(.leave, ReelFollowContent(), ReelRange(start: 0, span: 4)) { tidyReel(ask, after: 1); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { [weak self] in self?.leave(ask) }
    }
    /// What a long loop took is given back, once the player has let go of it: not before the engine has run again, if the host was stopped.
    private func tidyReel(_ ask: Int, after: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + after) { [weak self] in
            guard let self, ask == self.reelAsks else { return }
            if self.kernel.looper.report().waiting { self.tidyReel(ask, after: min(60, after * 2)) } else { self.kernel.looper.tidy() }
        }
    }
    private var reelAsks = 0
    @inline(never) @discardableResult
    private func reelHand(_ c: ReelCommand, _ f: ReelFollowContent, _ r: ReelRange) -> Bool {
        for _ in 0..<8 { if kernel.looper.ask(c, f.stream, entry: f.entry, start: r.start, span: r.span, top: r.top, page: r.page) { return true }; usleep(200) }   // the render thread holds the hand-over for well under a microsecond, or for one buffer when a move in FOLLOW lands
        return false
    }
    /// The outputs the reel is heard on (bit 0 = A).
    func reelSetHeard(_ outputs: UInt8) { kernel.looper.setHeard(outputs) }
    /// §6: note-ons per beat for outputs A…D and their lanes over a session, for the strip (`SessionTape.activity`; a list with nothing in it is empty).
    func reelActivity(_ s: ReelSession, barBeats: Double) -> [[UInt16]] {
        let from = Int((Double(s.firstBar) * barBeats).rounded(.down)), n = Int((Double(s.bars) * barBeats).rounded(.up))
        return kernel.tape.activity.map { let a = Array($0.dropFirst(from).prefix(n)); return a.contains { $0 > 0 } ? a : [] }
    }
    /// Where each minute of a session begins, in beats from its first bar: the times under a split strip.
    func reelMinutes(_ s: ReelSession, barBeats: Double) -> [Double] { let from = Double(s.firstBar) * barBeats; return kernel.tape.minutes(from: reelTicks(from), to: reelTicks(from + Double(s.bars) * barBeats)) }
    /// §5: the MIDI files for a loop.
    func reelLoopFiles(start: Double, span: Double, barBeats: Double, choice: ReelExportChoice) -> [(label: String, data: Data)] {
        kernel.tape.loopFiles(from: reelTicks(start), to: reelTicks(start + span), until: reelSessionEnd(start, barBeats: barBeats), barBeats: barBeats, choice: choice)
    }
    func reelKeeps() -> [ReelKeep] { document.reelKeepsResolved }                                       // REEL PHASE 4: the session's keeps (read)
    func reelSetKeeps(_ keeps: [ReelKeep]) { editDocument { $0.reelKeeps = keeps.isEmpty ? nil : keeps } }   // write + persist with the session (keeps are not render data, so no republish of sound is needed)
    // REEL PAGE §1: how the page was left. The write goes straight to the document: no rebuild (nothing that sounds reads it), no undo step, and a session that could not be opened stays held (`stabiliseDocument`).
    var reelTape: UInt32 { kernel.tape.id }
    func reelRemembered() -> ReelRemembered? { document.reelView }
    func reelRemember(_ r: ReelRemembered) { if document.reelView != r { stabiliseDocument { document.reelView = r } } }
    /// UNDO AUDIT probe (main thread, read-only): is the snapshot the render thread holds the one the AU would build from what it was given right now? Compares the Euclideous lanes of the published box with a fresh build.
    func probeBoxAgreement() -> Bool {
        func lanesHash(_ box: SnapshotBox?) -> UInt64 {
            guard let d = box?.euclideousProbeDescription else { return 0 }
            return FourfoldUndoProbe.fnv(d)   // the lanes and the output ratchets of the box (see `euclideousProbeDescription`)
        }
        return lanesHash(store.acquire()) == lanesHash(SnapshotBuilder.build(from: renderDoc(), generation: 0))
    }
    func tapeStats() -> (events: Int, dropped: Int, passes: Int, completePasses: Int, endTick: Int, residentBytes: Int, evictedChunks: Int, storeErrors: Int) {   // main thread: the session tape's size and shape (diagnostics, the harness)
        let t = kernel.tape; t.drain(); let ps = t.passes()
        return (t.eventCount, t.droppedEvents, ps.count, t.filed.count, t.endTick(), t.residentBytes, t.evictedCount, t.storeErrors)
    }
    func reelStopReplay() { kernel.reelStopReplay() }                    // stop replay → resume live
    func reelCycleBeats() -> Double { kernel.tape.reelPassCycleBeats(reelFocusPass()) ?? 4 }   // the focus pass's length (piano-roll x-axis)
    func reelSetBrowsing(_ on: Bool) { kernel.reelSetBrowsing(on) }      // pop-up open → freeze the history tape

    /// BUILD: when the STAGING voice is playing, the engine renders THIS scene (the staging grid) in place of the
    /// document's active scene — ephemeral, the document is NEVER touched (encode/persist read `document`). nil = off.
    private var stagingRenderScene: SceneState? = nil
    func setBuildStagingScene(_ scene: SceneState?) { stagingRenderScene = scene; scheduleRebuild() }
    // PHASE 2 render-time AUTO (Paul 2026-09-04): the LIVE per-machine AUTO lanes, folded into the rendered doc so
    // SnapshotBuilder can build the render-time descriptors (×N passes / SMOOTH). nil ⇒ use the document's own.
    private var stagingAuto: [String: PartAutoMachine]? = nil

    /// The document the snapshot renders from — the real `document`, plus the BUILD staging grid override. Never
    /// used by encode/persist (those read `document`).
    /// BUILD's EPHEMERAL machines (beyond the 16 document slots) — id → its machine. renderDoc appends them so cells /
    /// auditions referencing them resolve. Never persisted (encode/persist read `document`). (Paul 2026-08-15)
    private var buildEphemeralMachines: [(id: String, machine: [ProcessorSlot], transpose: Int)] = []
    func setBuildEphemeralMachines(_ cs: [(id: String, machine: [ProcessorSlot], transpose: Int)]) { buildEphemeralMachines = cs; scheduleRebuild() }

    private func renderDoc() -> PluginState { composeRenderDoc(outKeysHeld.isEmpty ? document : outKeysRenderDoc(document, held: outKeysHeld), machines: buildEphemeralMachines, staging: stagingRenderScene) }   // OUT GRID amendment 1 §4: as the keys under fingers show it
    /// The document the snapshot builder reads: `base` with the ephemeral machines and the staging scene laid over it. A prepared SCENES landing goes through here too, with its own document, chain and scene.
    private func composeRenderDoc(_ base: PluginState, machines buildEphemeralMachines: [(id: String, machine: [ProcessorSlot], transpose: Int)], staging stagingRenderScene: SceneState?) -> PluginState {
        if stagingRenderScene == nil, buildEphemeralMachines.isEmpty, stagingAuto == nil { return base }
        var temp = base
        if let sa = stagingAuto { temp.partAuto = sa }   // PHASE 2: the LIVE AUTO lanes reach the box for render-time (×N / SMOOTH)
        for e in buildEphemeralMachines where !temp.machines.contains(where: { $0.machineID == e.id }) {   // append BUILD ephemeral machines
            var col = Machine(machineID: e.id, type: .arp)
            col.defined = true
            col.transpose = max(-24, min(24, e.transpose))              // REGISTER HOME (ensemble roll 2026-08-19): the row's octave offset
            // An EMPTY machine is a born-audible PASSTHROUGH, not "no chain": store the bypassed-EMPTY placeholder,
            // else the builder collapses [] → nil and falls to the legacy A-face (an ARP) — a seeded empty tab-1 machine
            // played as an arp despite showing an empty chain. (Paul 2026-08-17)
            col.templateChain = e.machine.isEmpty ? [passthroughTemplateSlot()] : e.machine
            temp.machines.append(col)
        }
        let si = temp.activeSceneResolved
        if temp.scenes.indices.contains(si) {
            if let sc = stagingRenderScene {                                   // STAGING grid overrides the played scene …
                var scene = sc                                                 // … but the staging scene is composed at defaults, so honour the LIVE
                scene.stepRate = temp.scenes[si].stepRate                      // rate + swing (the header clock) — else the audition ignores the rate control
                scene.swing = temp.scenes[si].swing
                scene.row8On = temp.scenes[si].row8On                          // ROW 8 (Paul 2026-08-24): preserve the lit action toggles (FREEZE/HALFTIME/REDIRECT/SWAP) — else the composed scene drops them + the engine never freezes/halftimes/redirects
                temp.scenes[si] = scene
            }
        }
        return temp
    }





    // pollEmitterMarks/pollWithheldMarks/pollEmitterSounding (UI mark-feed forwarders) RETIRED 2026-09-12 — no caller.
    // (The kernel drains they wrapped stay: drainEmitterSounding et al. are exercised directly by RouterTests.)

    /// Read-only snapshot of the per-bus stamp channels for the OUTPUTS panel (delta §7).
    func uiBusChannels() -> [Int] { document.busChannelsResolved }




    // EUCLIDEOUS (Paul 2026-10-05): the standalone 4-lane instrument page's persisted config.
    func uiEuclideousLines() -> [EuclidLine] { document.euclideousLinesResolved }
    func uiEuclideousRiff() -> EuclideousRiff { document.euclideousRiffResolved }   // EUCLIDEOUS's shared riff pattern (Paul 2026-10-06)
    // SEQUENCER PANEL (2026-10-14 ferry): four independently-stored riffs + per-lane reset's own LANES/RIFFS
    // step clocks. `uiEuclideousRiff()` above stays in place, decode-only — `riffsResolved` migrates it into
    // slot 0 the instant it's read, so nothing downstream of THIS forwarder ever needs the old field again.
    func uiEuclideousRiffs() -> [EuclideousRiff] { document.riffsResolved }
    func uiEuclideousActiveRiff() -> Int { document.activeRiffResolved }
    func uiRiffPoly() -> Bool { document.riffPolyResolved }                  // POLY RIFF (2026-10-29)
    func uiPolyRiff() -> EuclideousPolyRiff? { document.polyRiff }
    // DRUM GRID (2026-12-01): the page-level pad axes + LINK / LATCH + the TONE CC (saved, undoable settings; the per-lane puck values ride in euclideousLines).
    func uiDrumPadLink() -> Bool { document.drumPadLinkResolved }
    func uiDrumPadLatch() -> Bool { document.drumPadLatchResolved }
    func uiDrumPadLock() -> Bool { document.drumPadLockResolved }   // AMD 2 §1.3 (axes are per-lane; TONE removed)
    func uiCanonUnit() -> CanonUnit { document.canonUnitResolved }           // CHORD CANON (2026-10-31): the page's DELAY unit (part of the music — saved with a preset, undoable)
    func uiGateGrid() -> [Int] { document.gateGridResolved }   // GATE TAB §1.1
    func uiMinNoteMs() -> Int { document.minNoteMsResolved }   // GATE TAB §1.5
    func uiVelocityGrid() -> [Int] { document.velocityGridResolved }   // VELOCITY GRID §1.1: the session velocity grid
    func uiAllChain() -> [UInt8] { document.allChainResolved }               // RESETS V3 (2026-11-24): the document-level ALL reset chain
    func uiRibbonSettings() -> RibbonSettings { .defaults }   // RIBBON SETTINGS REMOVED (Paul 2026-11-17): the UI always sees the defaults — the settings tab and its button are unmounted, TUTTI / LOOP / LATCH / PARTS are unreachable, and a stored document's settings are inert (the field still decodes and round-trips)
    // `uiEuclideousLiveGrid()` (a forwarder for the looper's decode-only `euclideousLiveGridResolved`)
    // is DELETED here (2026-10-18 adversarial review found it orphaned — its one caller, `refreshFrom
    // Document`'s resync block, was removed by the same ferry that dropped the looper, and this one
    // slipped past that ferry's own "confirmed zero remaining callers" sweep). `PluginState.
    // euclideousLiveGrid`/`euclideousLiveGridResolved` themselves stay on the document — pure decode-
    // safety for an old saved session now (confirmed: nothing on the production side reads
    // `euclideousLiveGridResolved` any more — `SnapshotBuilder.swift`'s own `p.euclideousLiveGrid` is the
    // unrelated `MachineParams` field, not this one; only `EffectiveParamsTests.swift` still exercises
    // this resolver directly, to prove the migration itself still works).
    func uiEuclideousFX() -> EuclideousFX { document.euclideousFXResolved }   // FX TAB (2026-10-18)
    func uiEmitterRatchets() -> EmitterRatchetSet { document.euclideousEmitterRatchetsResolved }   // EMITTER RATCHET (2026-10-28): the four output ratchets; nil in the document = all defaults
    func uiEmitterCCs() -> EmitterCCSet { document.euclideousEmitterCCsResolved }   // EMITTER CC (CC tab, Nov 2026): the four per-output CC emitters; nil = all defaults
    func uiEuclideousOutputMutes() -> EuclideousOutputMutes { document.euclideousOutputMutesResolved }   // MUTE TAB (2026-11-02): the four per-output mutes; nil in the document = all defaults
    func uiEuclideousGridChance() -> EuclideousGridChance { document.euclideousGridChanceResolved }   // GRID CHANCE (2026-11-22): the two grids' per-axis chance; nil in the document = all 100
    func uiEuclideousLanesSeq() -> EuclideousLanesSeq {
        EuclideousLanesSeq(on: document.euclideousLanesSeqOnResolved, rate: document.euclideousLanesSeqRateResolved,
                            len: document.euclideousLanesSeqLenResolved, cells: document.euclideousLanesSeqCellsResolved)
    }
    func uiEuclideousRiffsSeq() -> EuclideousRiffsSeq {
        EuclideousRiffsSeq(on: document.euclideousRiffsSeqOnResolved, rate: document.euclideousRiffsSeqRateResolved,
                            len: document.euclideousRiffsSeqLenResolved, cells: document.euclideousRiffsSeqCellsResolved)
    }
    // EUCLIDEOUS PAGE REWORK (Paul 2026-10-07): the new global reset-span/key/source-mode/main-out config.
    func uiEuclideousResetSpanBars() -> Int { document.euclideousResetSpanBarsResolved }
    func uiEuclideousKeyRoot() -> Int { document.euclideousKeyRootResolved }
    func uiEuclideousKeyType() -> ScaleType { document.euclideousKeyTypeResolved }
    func uiEuclideousNoteSource() -> EuclideousLaneSource { document.euclideousNoteSourceResolved }
    func uiEuclideousSourcePlan() -> SourcePlan? { document.euclideousSourcePlan }   // SOURCES STACK: the raw optional (nil ⇒ UI shows the derived plan)
    func uiEuclideousHoldLatchMode() -> EuclideousHoldLatchMode? { document.euclideousHoldLatchMode }   // HOLD/LATCH (2026-10-20): nil = off, no Resolved coercion needed
    func uiRiffMaster() -> Bool { document.riffMasterResolved }     // HEADER v2 §1.1: the two global PLAY-part masters (resolved default ON). The page edits them through `editDocument` like any field; the AU params (addr 2/3) read the same document.
    func uiStackMaster() -> Bool { document.stackMasterResolved }
    func uiDrumMaster() -> Bool { document.drumMasterResolved }     // DRUM MASTERS (Paul 2026-12-03): the drum pair (PLAY DRUM / PLAY SWAP), resolved default ON. No host param (unlike riff/stack addr 2/3) — the page edits them through `editDocument`.
    func uiSwapMaster() -> Bool { document.swapMasterResolved }
    func uiEuclideousSoloMask() -> UInt8 { document.euclideousSoloMaskResolved }
    func uiEuclideousPartSoloMask() -> UInt8 { document.euclideousPartSoloMaskResolved }   // PER-PART SOLO (MIX v2, 2026-11-05)
    func uiEuclideousOutputSoloMask() -> UInt8 { document.euclideousOutputSoloMaskResolved }   // OUTPUT SOLO (OUT GRID amendment 1 §3.4)
    /// LANE SOLO: the effective mask (latched | held) straight to the render thread — no snapshot in the way. Main thread.
    // (Review of 2026-12-31: while a pair of words waits for its snapshot, `setSoloLiveWithNextSnapshot`, a word set here joins the pair and waits with it. Dropping the pair lost its other word, and writing both at
    // once would bring back the buffer with nothing soloed that the wait is there to prevent.)
    func setEuclideousSoloLive(_ mask: UInt8) { if soloWordsWithSnapshot != nil { soloWordsWithSnapshot?.lane = mask } else { kernel.setEuclideousSoloLive(mask) } }
    func setEuclideousPartSoloLive(_ mask: UInt8) { if soloWordsWithSnapshot != nil { soloWordsWithSnapshot?.part = mask } else { kernel.setEuclideousPartSoloLive(mask) } }   // PER-PART SOLO (MIX v2): the LATCHED | held part mask   // LANE SOLO (2026-10-21): the LATCHED mask
    func setEuclideousTestLive(_ lane: Int?) { kernel.setEuclideousTestLive(lane) }   // INPUTS TEST (2026-11-08): the lane auditioning its pool (nil = off)
    /// The app's: a preview has been asked for (main thread). A plug-in's host renders on while it is stopped, the app does not (`FourfoldEngine.preview`).
    var onKitPreview: (() -> Void)? = nil
    func setEuclideousKitAudition(lane: Int, note: Int, vel: Int, seq: Int) { kernel.setEuclideousKitAudition(lane: lane, note: note, vel: vel, seq: seq); if vel > 0 { onKitPreview?() } }   // KIT SOURCE §4.8: one-shot editor audition
    /// CC PARTS §5: HIGH or LOW dragged with the transport stopped — the value goes out once on the slot's output (the kit preview's road, so the app's idle engine is woken the same way).
    /// Main thread. At most one message every 10 ms by the clock as well, and always the last value: the Router spaces them by samples, which is the same thing in a host, but the app's idle engine renders one buffer a
    /// call, so a value that comes sooner waits here for the rest of its 10 ms.
    func setEuclideousCCPreview(slot: Int, value: Int, seq: Int) {
        switch ccPreviewPacer.offer(slot: slot, value: value, seq: seq, now: CFAbsoluteTimeGetCurrent()) {
        case .send: sendCCPreview()
        case .wait(let t): DispatchQueue.main.asyncAfter(deadline: .now() + t) { [weak self] in self?.sendCCPreview() }
        case .queued: break
        }
    }
    private func sendCCPreview() {
        guard let w = ccPreviewPacer.take(now: CFAbsoluteTimeGetCurrent()) else { return }
        kernel.setEuclideousCCPreview(slot: w.slot, value: w.value, seq: w.seq); onKitPreview?()
    }
    private var ccPreviewPacer = EuclideousCCPreviewPacer()
    /// NOTES AUDITION (2026-11-11): the held STACK cell (nil = off). A release made while an edit waits to be published (a tap that turned the cell off) follows that publish: let go first, a hit landing in between still struck the cell
    /// just turned off, and an ABS or REL length let it ring for seconds (Paul 2026-12-22). `publishNow` runs from the main queue, so a block queued after it is enough; a newer press or release wins.
    func setEuclideousNotesAuditionLive(_ v: (lane: Int, position: Int)?) {
        notesAuditionSeq &+= 1
        guard v == nil, rebuildPending else { kernel.setEuclideousNotesAuditionLive(v); return }
        let seq = notesAuditionSeq
        DispatchQueue.main.async { [weak self] in guard let self, self.notesAuditionSeq == seq else { return }; self.kernel.setEuclideousNotesAuditionLive(nil) }
    }
    private var notesAuditionSeq: UInt32 = 0
    var probeHeld: String { kernel.heldForProbe }   // FourfoldUndoProbe's `held=`
    func setEuclideousDrumHold(lane: Int, selector: Int?, note: Int) { kernel.setEuclideousDrumHold(lane: lane, selector: selector, note: note) }   // DRUM HOLD AND KIT TRIM §1.4: the held drum selector (nil = none)
    func clearEuclideousDrumHolds() { kernel.clearEuclideousDrumHolds() }
    func setEuclideousDrumAuditionLive(_ v: (lane: Int, cell: Int)?) { kernel.setEuclideousDrumAuditionLive(v) }   // DRUM POOL HOLD (2026-12-08): the held DRUM-mode POOL cell (0 = DRUM, 1-8 = kit rank; nil = off)
    func setEuclideousScrubHolds(riffColumn: Int, riffRank: Int, stackRank: Int) { kernel.setEuclideousScrubHolds(riffColumn: riffColumn, riffRank: riffRank, stackRank: stackRank) }   // Scrub ferry (2026-11-16): the three GLOBAL ribbon holds (0 = none, 1-8); ephemeral live words, same hand-off as the live words above
    func setEuclideousLoopSpan(lo: Int, hi: Int) { kernel.setEuclideousLoopSpan(lo: lo, hi: hi) }   // RIBBON SETTINGS §9: the GLOBAL loop span (columns 1-8; 0 = none); ephemeral live word
    /// What a finger holds on the page ends with the page, removed or only hidden: TEST, the STACK and POOL auditions, the drum holds and the ribbons (always a finger's: LATCH went with the ribbon settings, 2026-11-17). `h`: what fingers in other windows still hold
    /// (nothing, unless a Controller shows a part of the page). Main thread. **A new live word that a finger holds goes in here, and in `FourfoldHolds`.**
    func setHeldFingers(_ h: FourfoldHolds.Held) {
        setEuclideousTestLive(h.test); setEuclideousNotesAuditionLive(h.cell.map { ($0.lane, $0.at) }); setEuclideousDrumAuditionLive(h.pool.map { ($0.lane, $0.at) })
        if h.drums.isEmpty { clearEuclideousDrumHolds() } else { for lane in 0..<4 { setEuclideousDrumHold(lane: lane, selector: h.drums[lane]?.selector, note: h.drums[lane]?.note ?? 0) } }
        setEuclideousScrubHolds(riffColumn: h.ribbons[0], riffRank: h.ribbons[1], stackRank: h.ribbons[2])
        setOutKeysHeld(OutKeysHeld(keys: h.outKeys))
    }
    /// OUT GRID amendment 1 §4: the M and S keys under fingers, in every window. Nothing of them is stored (§4.2): every snapshot is built from the document as they show it (`outKeysRenderDoc`): the page's own chain, the one composed
    /// here with no page, and a scene's prepared landing, so a key held across a scene load or a REVERT stays as it shows (§4.5). The page publishes after telling this; with no page left to do it, `compose` does. Main thread.
    private(set) var outKeysHeld = OutKeysHeld.none
    func setOutKeysHeld(_ h: OutKeysHeld, compose: Bool = false) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard h != outKeysHeld else { return }
        outKeysHeld = h
        if compose { composeOwnChain() }
    }
    /// LOADED LANES PLAY (2026-12-24): a load lets go of everything a finger held in any window, and of the loop span: they were the old document's cell, pad or column. Main thread.
    func letGoOfHeldFingers() {
        setHeldFingers(FourfoldHolds.Held()); setEuclideousLoopSpan(lo: 0, hi: 0)
    }
    /// RANDOM MODE ferry: a per-lane pending THROW/TWEAK/BACK/hold override straight to the render thread — same hand-off as setEuclideousSoloLive above. Main thread.
    func setEuclideousPendingRolls(_ rolls: EuclideousPendingRollSlots) { kernel.setEuclideousPendingRolls(rolls) }
    /// §5.6: the hold's own higher-priority override — same hand-off, separate channel.
    func setEuclideousHoldOverrides(_ rolls: EuclideousPendingRollSlots) { kernel.setEuclideousHoldOverrides(rolls) }
    /// LANE LOCK ferry: the held lanes + per-lane revisions straight to the render thread — same hand-off as setEuclideousSoloLive above. Main thread.
    func setEuclideousLockLive(held: UInt8, revs: UInt32) { kernel.setEuclideousLockLive(held: held, revs: revs) }
    /// LANE LOCK: the Router's landed-snap counters (one byte per lane) and the beats they landed at — the page applies each landed snap to the document.
    func pollEuclideousLockSnapSeq() -> UInt32 { kernel.euclideousLockSnapSeq() }
    func pollLaneRatchetIndexPacked() -> UInt64 { kernel.laneRatchetIndexPacked() }
    func pollLaneRatchetState() -> SIMD4<UInt64> { kernel.laneRatchetState() }   // DRUM RATCH ON THE LANES §3.10
    func pollEmitterIndexPacked() -> UInt32 { kernel.emitterIndexPacked() }   // EMITTER RATCHET §3.10: rides the existing 30 Hz fast poll (no array copy — nothing for the render thread to copy-on-write)
    func pollDrumLiveVel() -> (vel: UInt64, kitNotes: UInt32, notes: UInt64, strikes: UInt64) { kernel.drumLiveVelPacked() }   // DRUM VELOCITY TAB §2.6: same 30 Hz poll
    func pollLiveGateModes() -> (length: SIMD8<UInt32>, off: UInt8) { kernel.liveGateModes() }   // GATE ABS | REL AND OFF §2.11: same 30 Hz poll
    func pollDrumLiveGate() -> UInt64 { kernel.drumLiveGatePacked() }   // GATE TAB §2.6: same 30 Hz poll
    func pollEmitterCCValuePacked() -> UInt32 { kernel.emitterCCValuePacked() }   // CC tab (Nov 2026): same 30 Hz poll
    func uiEuclideousLocks() -> [EuclideousLaneLock] { document.euclideousLocksResolved }
    // FOURFOLD SETTINGS (2026-10-15 ferry): MIDI IN tab's channel mask + CLOCK tab's host-stop behaviour.
    func uiEuclideousMidiInChannelMask() -> UInt16 { document.euclideousMidiInChannelMaskResolved }
    func uiEuclideousHostStopBehavior() -> EuclideousHostStopBehavior { document.euclideousHostStopBehaviorResolved }
    func uiEuclideousSameNoteGuard() -> Bool { document.euclideousSameNoteGuardResolved }   // SAME-NOTE GAP GUARD (2026-10-31)
    // CHORDS GRID ferry (2026-10-24): 4 independently-stored progressions + which one plays/is edited.
    func uiEuclideousChordSets() -> [MachineParams] { document.euclideousChordSetsResolved }
    func uiActiveChordSet() -> Int { document.activeChordSetResolved }
    /// Each of Euclideous's 4 lanes' own live riff-advance step index, polled on the SAME fast ~30fps cadence as
    /// `pollEuclideousLineReady` below (not the slow ~4Hz config-resync timer) — this is a per-hit, responsive
    /// indicator, not config.
    func pollEuclideousRiffPositions() -> [Int] { kernel.euclideousRiffPositions() }
    func pollEuclideousRiffWalkState() -> [Int64] { kernel.euclideousRiffWalkState() }
    /// Each lane's own mask position — hit-driven (advances only on a real sounding hit of the lane's
    /// Euclid pattern), never a self-clocked sweep; same fast ~30fps cadence as the riff positions above
    /// (Paul 2026-10-11: "Euclid mask was moving at the main rate... not progressing on hits" — the fix).
    func pollEuclideousMaskPositions() -> [Int] { kernel.euclideousMaskPositions() }
    /// The ascending notes currently feeding the riff's own pool — same fast cadence as the riff positions
    /// above, so the riff panel's resolved-note display can never lag its own cursor dots.
    func pollEuclideousRiffLivePool() -> [UInt8] { kernel.euclideousRiffLivePool() }
    var noteRollNow: UInt64 { kernel.noteRollNow }
    func readNoteRoll(from place: inout UInt64) -> [NoteRollRecord] { kernel.readNoteRoll(from: &place) }      // EMITTER TOGGLES §4.7: for a Controller, beside the page's own
    func pollNoteRoll() -> [NoteRollRecord] { kernel.drainNoteRoll() }                   // CARD BACKS §5: each part's piano-roll feed, on the same 30 Hz poll
    func pollGridChanceEvents() -> [GridChanceEvent] { kernel.drainGridChanceEvents() }  // GRID CHANCE amd 2 §1: the % toggle's flash feed, on the same 30 Hz poll
    func pollEuclideousSourceStatus() -> Router.EuclideousSourceStatus { kernel.euclideousSourceStatus() }   // SOURCES STACK: rides the existing 30 Hz fastPoll
    func pollEuclideousAnswerStatus() -> [EuclideousAnswerLaneStatus] { kernel.euclideousAnswerStatus() }   // ANSWER: each lane's running cycle, on the same 30 Hz fastPoll
    func pollEuclideousLanePoolStatus() -> [EuclideousLanePoolStatus] { kernel.euclideousLanePoolStatus() }   // ANSWER: each lane's pool (POOL tab NOW), same poll
    /// Euclideous's own beacon readiness, polled independent of the BUILD-page editor's own editorOpen-gated
    /// poll — Euclideous's page can be open (and its beacon needs updating) whether or not BuildPage's own
    /// processor editor happens to be open at the same time. Its cell always sits at column 0 of its own
    /// reserved row, so the cell index IS the row index (col 0 × Snap.rows contributes nothing).
    /// NOTE VIEW (Paul 2026-10-10 ferry): each lane's queued hit/miss/rest-flash events since the last poll —
    /// same fast ~30fps cadence as the riff positions/beacon above (a per-tick feed, not config). A true
    /// drain (read-and-clear): each call only ever returns events posted SINCE the previous call.
    func pollEuclideousNoteViewEvents() -> [[Router.EuclideousNoteViewEventSnapshot]] { kernel.euclideousNoteViewEvents() }
    /// SEQUENCER PANEL (2026-10-14 ferry): same fast ~30fps cadence as the riff positions above — the
    /// step-clock "always runs" (§4), so the lit cell must track it live, not on the slower config-resync poll.
    func pollEuclideousLanesSeqStep() -> Int { kernel.euclideousLanesSeqStep() }
    func pollEuclideousRiffsSeqStep() -> Int { kernel.euclideousRiffsSeqStep() }








    func uiIgnoreAllNotesOff() -> Bool { document.ignoreAllNotesOffResolved }   // INPUT (Paul 2026-09-06): ignore a source's CC120/123 flood
    func setIgnoreAllNotesOff(_ on: Bool) { editDocument { $0.ignoreAllNotesOff = on } }
    func uiClashPolicy() -> ClashPolicy { document.euclideousClashPolicy ?? .allow }   // SOURCES STACK ferry (2026-10-26): the stored dev-only clash policy (the DEBUG settings control reflects it)
    func setClashPolicy(_ p: ClashPolicy) { editDocument { $0.euclideousClashPolicy = p } }   // rig setting — no undo
    func uiFxCounts() -> FxCountsMode { document.euclideousFxCounts ?? .hits }   // RATCH tab ferry (2026-10-28) §7: the stored dev-only FX COUNTS (the DEBUG settings control reflects it)
    func setFxCounts(_ m: FxCountsMode) { editDocument { $0.euclideousFxCounts = m } }   // rig setting — no undo
    func uiCanonEntry() -> CanonEntry { document.euclideousCanonEntry ?? .wrap }   // CHORD CANON (2026-10-31): the stored dev-only ENTRY (the DEBUG settings control reflects it)
    func setCanonEntry(_ e: CanonEntry) { editDocument { $0.euclideousCanonEntry = e } }   // rig setting — no undo
    // FOURFOLD SETTINGS, MAIN OUT tab (2026-10-15 ferry §4.6): same request/consume shape as masterPanic,
    // narrower scope (Euclideous's own row only — see Router.process's own consumption of the flag).
    func euclideousAllNotesOff() { kernel.euclideousAllNotesOffRequest() }





    /// The scene-level timing the page reads back: the STEP rate (the grid SWING delays — it has no control of its own on the page) and SWING (50…75 %). Document values; neither is a host parameter any more.
    func uiStepRateIndex() -> Int { StepRate.allCases.firstIndex(of: document.activeSceneState.stepRate) ?? 2 }
    func uiSwing() -> Int { document.activeSceneState.swing }
    func setSwing(_ v: Int) {
        editDocument { doc in
            guard !doc.scenes.isEmpty else { return }   // K3: never subscript an empty scenes array
            doc.scenes[doc.activeSceneResolved].swing = max(50, min(75, v))
        }
    }

    /// Document mutated → build a fresh snapshot and publish (main thread; coalesced).
    // COALESCED (Paul 2026-08-21, anti-crackle): a burst of edits (a drag, or several AU setters in one gesture) now
    // triggers ONE SnapshotBuilder.build per runloop instead of N synchronous builds — the heavy build is the biggest
    // main-thread spike, and repeated spikes can momentarily starve the audio thread on a loaded device. The snapshot
    // updates one runloop tick later (≈ a few audio blocks — imperceptible; only the render thread reads it). Was:
    // a synchronous build on every main-thread edit.
    // MARK: SCENES (ferry 2026-12-17) — the audio unit's half: prepared landings, the start point, the revision
    /// What each prepared landing was, until it is committed or superseded (main thread).
    private struct PreparedScene {
        var fields: FourfoldSceneFields, slot: Int, kind: FourfoldSceneDirector.Kind, landing: Double
        var active: Int? = nil                // what the active scene becomes: the slot — or, for the picker's copy landing back (ferry 2 §3.6), what it was
        var from: PluginState, to: PluginState, fromStart: FourfoldSceneStart      // what plays up to it, and after it
        var startBeat: Double
        var chordsTop = false                 // SEQ §4.6: a box start under RESTART — both chord grids count from `startBeat`
    }
    private var scenePrepared: [UInt64: PreparedScene] = [:]
    private(set) var sceneLastToken: UInt64 = 0          // the newest token handed out
    private var sceneCommitted: UInt64 = 0               // every snapshot from here on contains landings up to this one
    /// Where the lanes and each chord grid count from, and the landing that set it.
    private struct FourfoldSceneStart { var beat = 0.0, token: UInt64 = 0, chords = FourfoldChordOrigins.zero }
    private var sceneStart = FourfoldSceneStart()
    private(set) var sceneRev: UInt32 = 0                // moves with every change that reaches the snapshot
    private var sceneHeld = false
    /// SCENES §3.4: a finger holds a revert off. The page says so of its own; FOURFOLD CONTROLLER §4.7: a finger in another window that works on this instance counts too, for as long as that window (`by`) lives.
    private var scenePageHeld = false
    private struct SceneFinger { weak var window: AnyObject? }
    private var sceneFingers: [SceneFinger] = []
    func setSceneHeld(_ h: Bool) { scenePageHeld = h; sceneHeldNow() }
    func setSceneHeld(_ h: Bool, by window: AnyObject) {
        sceneFingers.removeAll { $0.window == nil || $0.window === window }
        if h { sceneFingers.append(SceneFinger(window: window)) }
        sceneHeldNow()
    }
    /// A finger is holding a revert off, wherever it is.
    var scenesHeld: Bool { sceneHeld }
    private func sceneHeldNow() {
        if !sceneFingers.isEmpty { sceneFingers.removeAll { $0.window == nil } }
        let h = scenePageHeld || !sceneFingers.isEmpty
        if h != sceneHeld { sceneHeld = h; kernel.setSceneLive(held: h, rev: sceneRev) }
    }

    // MARK: FOURFOLD CONTROLLER (ferry 2026-12-24) §4 — two windows on one instance's scenes: its own page, and a Controller's side. Both read `uiSceneTab()`, `sceneQueued`, `uiSceneClock` and `scenesPaused`, and both act through `sceneTap` and
    // the three settings below.
    /// The state of this instance's page (`FourfoldModel`, which knows no audio unit): ONE, in however many windows the page or a part of it is shown, its undo history in it. The first window makes it, the instance keeps it. Main thread only.
    var page: AnyObject?
    /// Random mode, lock mode and Compact hold the scenes still: a tap does nothing, and a revert waits.
    var scenesPaused: Bool { scenePaused }
    /// Random mode and lock mode take the page's grids and its lanes over too: no part of it takes a touch elsewhere either (§4.10; review 2026-12-26).
    var pageModeOn: Bool { seqPaused }
    /// The clock the scenes run on (the countdown's bar length and beat, and whether anything runs).
    var uiSceneClock: FourfoldSceneDirector.Clock { sceneClock(kernelDiagnostics()) }
    /// SCENES §4.4: none of the three settings is an undo step.
    func sceneSetSwitch(_ v: FourfoldSceneSwitch) { editDocument { $0.fourfoldSceneSwitch = v == .bar ? nil : v }; tellScenes() }
    func sceneSetPlayheads(_ v: FourfoldScenePlayheads) { editDocument { $0.fourfoldScenePlayheads = v == .restart ? nil : v }; tellScenes() }
    func sceneSetRevert(_ v: Int) { editDocument { $0.fourfoldSceneRevert = v == 0 ? nil : v }; tellScenes() }

    private struct SceneWatcher { weak var owner: AnyObject?; let everyEdit: Bool, tell: () -> Void }
    private struct SceneNews: Equatable { var queued: Int? = nil, committed: UInt64 = 0, running = false, barBeats = 4.0 }
    private var sceneWatchers: [SceneWatcher] = []
    private var sceneTold = SceneNews()
    /// §4.5: `tell` runs in the very turn in which something the scenes show may have changed, for as long as `owner` lives. It carries nothing: whoever is told looks again. A Controller asks for `everyEdit` (an edit can light "edited"); the page
    /// looks for itself 30 times a second and only wants what another window or the clock does. **While no Controller watches, nobody is told anything, and the page works as it always has.**
    func watchScenes(_ owner: AnyObject, everyEdit: Bool, _ tell: @escaping () -> Void) {
        unwatchScenes(owner)
        sceneWatchers.append(SceneWatcher(owner: owner, everyEdit: everyEdit, tell: tell))
    }
    func unwatchScenes(_ owner: AnyObject) {
        dispatchPrecondition(condition: .onQueue(.main))
        sceneWatchers.removeAll { $0.owner == nil || $0.owner === owner }
    }
    private func tellScenes(edit: Bool = false) {
        guard sceneWatchers.contains(where: { $0.everyEdit && $0.owner != nil }) else { return }
        for w in sceneWatchers where w.owner != nil && (w.everyEdit || !edit) { w.tell() }
    }
    /// What no call announces: a landing written down, a queued scene gone, the transport started or stopped.
    private func tellScenesOfTheClock() {
        let c = uiSceneClock, now = SceneNews(queued: sceneDirector.queued, committed: sceneCommitted, running: c.running, barBeats: c.barBeats)
        if now != sceneTold { sceneTold = now; tellScenes() }
    }
    #if DEBUG
    // §5.2 TIME (`Fourfold/Controller/ControllerTimes.swift`), dev builds only
    var renderTimes: FourfoldRenderTimes { kernel.renderTimes }
    /// The snapshot an edit made now goes out in; and TIME's ear for the moment each is ready.
    var nextSnapshot: UInt64 { snapshotGeneration + 1 }
    var timeHeard: (() -> Void)?
    /// This instance's page's own ways with an edit, while there is a page; and whether its window is on screen.
    var pageRoads: FourfoldPageRoads?
    var pageShown = false
    /// An edit of the lanes or the riffs with no page in between, down the road a host's parameter takes: the Controller's, until it has controls for them.
    func editFromOutside(_ change: (inout PluginState) -> Void) { editDocument(change); composeOffPage(replaced: false) }
    #endif
    func sceneLandedToken() -> UInt64 { kernel.sceneLandedToken() }
    var sceneRun: UInt32 { kernel.sceneRun() }
    /// The stored start point the lanes count from now (0 = none) — for the page's own schedule and playheads.
    func uiSceneStartBeat() -> Double {
        if sceneStart.token > 0, kernel.sceneStartDeadToken() >= sceneStart.token { sceneStart = FourfoldSceneStart(); scheduleRebuild() }   // stopped, looped or sought: the render thread has already dropped it
        return sceneStart.beat
    }
    /// …and where each chord grid counts from (read after `uiSceneStartBeat`, which drops a dead one).
    func uiSceneChords() -> FourfoldChordOrigins { sceneStart.chords }
    func uiSceneTab() -> FourfoldSceneTabState { FourfoldSceneTabState(document: document, memo: &scenePictureMemo) }
    /// SCENE PICTURES (2026-12-26): each slot's four lanes as its picture draws them, kept while its scene stands (main thread, with `uiSceneTab`).
    private var scenePictureMemo = FourfoldScenePictureMemo()
    func uiSceneDocument() -> PluginState { document }
    func uiSceneEdited() -> Bool { fourfoldSceneEdited(document: document) }
    func uiScene(_ i: Int) -> FourfoldSceneFields? { document.fourfoldScenesResolved[i] }
    /// The undo marker of a capture, load or preset step. nil in a release build that holds no scenes, so nothing there changes.
    func sceneStep(preset: Bool) -> FourfoldSceneStep? { fourfoldScenesEnabled || document.fourfoldScenes != nil ? FourfoldSceneStep(document: document, preset: preset) : nil }
    /// OUT GRID amendment 1 (revised 2026-12-30) §3.12 — the marker of a scene LOAD made from `d` (nil: the document as it is): undoing it puts the solos back as they were before it, with everything else.
    private func sceneLoadStep(from d: PluginState? = nil) -> FourfoldSceneStep? { fourfoldScenesEnabled || document.fourfoldScenes != nil ? FourfoldSceneStep.forLoad(document: d ?? document) : nil }
    /// §3.10 — `d`'s LATCHED solos of the halves as OUT's keys under fingers show them (§4.4); what fingers hold elsewhere on the page is not in them. (No lane is read for this: `OutKeysDoc.masks`.)
    private func soloLatched(of d: PluginState) -> (lane: UInt8, part: UInt8) {
        guard outKeysHeld.holdsSolo else { return (d.euclideousSoloMaskResolved, d.euclideousPartSoloMaskResolved) }
        let k = OutKeysDoc(masks: d).showing(outKeysHeld)
        return (k.laneSolo, k.partSolo)
    }
    /// …and the two masks `d` plays with: those, with what fingers hold elsewhere on top.
    private func soloMasks(of d: PluginState) -> (lane: UInt8, part: UInt8) {
        let l = soloLatched(of: d)
        return (euclideousSoloEffective(latched: l.lane, held: soloHeldLive.lane), euclideousPartSoloEffective(latched: l.part, held: soloHeldLive.part))
    }
    /// §3.10 — a landing has been written into the document, and its solos with it: the chain's masks and the two live words are the document's from now on, page or no page (the page says the same when it follows). The
    /// PART word first, as in `publishSoloLive`.
    private func soloFollowsDocument() {
        let m = soloMasks(of: document)
        sceneChainLive.solo = m.lane; sceneChainLive.partSolo = m.part
        soloWordsWithSnapshot = nil; kernel.setEuclideousPartSoloLive(m.part); kernel.setEuclideousSoloLive(m.lane)
    }

    /// Prepare a landing (nil = withdraw the one standing). Everything the render thread needs is built here, off its thread; it only swaps to it.
    func stageScene(_ s: FourfoldSceneDirector.Stage?, lockRevs: UInt32 = 0, enabled: Bool = fourfoldScenesEnabled) {   // `enabled`: §0.1 — the allocation audit lands scenes in a Release build
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled, let s, let slotFields = s.slot == FourfoldSceneDirector.restoreSlot ? scenePreview?.fields : document.fourfoldScenesResolved[s.slot] else { store.stage(nil, keep: sceneLandedToken()); return }   // ferry 2 (c): a landing from the kept copy, not from a slot
        let restart = document.fourfoldScenePlayheadsResolved == .restart, landed = sceneLandedToken()
        _ = uiSceneStartBeat()                                                                        // a start point already dead is not carried on
        var was = document, start = sceneStart                                                        // what is playing now: the document, or a landing not written into it yet
        if landed > sceneCommitted, let p = scenePrepared[landed] { p.fields.apply(to: &was); start = landedStart(p, landed) }
        // SEQ MODE §5.3 / §5.4: a row start loads its scene with the row's own PLAY states and outputs laid over it, in this one load; a REVERT returns to what the last row start loaded.
        var fields = slotFields
        var active: Int? = s.slot == FourfoldSceneDirector.restoreSlot ? scenePreview?.active : s.slot   // what the active scene becomes: the slot — or, for the picker's copy landing back (ferry 2 §3.6), what it was
        let bank = document.fourfoldScenesResolved
        if s.kind == .seq, let b = s.seqBox.flatMap({ document.fourfoldSeqBoxesResolved[$0] }), b.scene == s.slot { fields = fourfoldSeqRowFields(b, bank: bank) ?? slotFields }
        else if s.kind == .revert { fields = slotFields.baseline(was.fourfoldSeqBaseResolved, from: was.fourfoldSeqBaseFromResolved, bank: bank) }
        else if s.kind == .load, let c = previewComposed(s.slot) { fields = c.fields; active = c.active }   // §6.2: a FROM being chosen — the row's scene with that lane laid over, previewed as a scene is
        var doc = was; fields.apply(to: &doc)
        let shown = outKeysRenderDoc(doc, held: outKeysHeld)                                           // OUT GRID amendment 1 §4.5: a key under a finger stays as it shows through the landing; `doc`, what the landing writes, never has it
        let solo = soloMasks(of: doc), latched = soloLatched(of: doc)                                  // §3.10 (revised 2026-12-30): the scene's own solos land with it, in the chain and as the two words the render thread plays from the line on (the words are the LATCHED ones: what is held is laid over them at the line)
        let chain = FourfoldCompose.chain(FourfoldCompose.Input(lines: shown.euclideousLinesResolved, riff: doc.euclideousRiffResolved, riffs: doc.riffsResolved, activeRiff: doc.activeRiffResolved, soloMask: solo.lane,
                                                                locks: doc.euclideousLocksResolved, lockRevs: lockRevs, partSoloMask: solo.part))
        let render = composeRenderDoc(shown, machines: [(id: FourfoldCompose.machineID, machine: chain, transpose: 0)], staging: FourfoldCompose.scene(chain: chain))
        let bar = s.startBeat ?? fourfoldSceneStartBeat(landing: s.landingBeat, barBeats: restartBarBeats)          // amendments 1 §1.1 and 3: RESTART counts from the host's 4-bar phrase line, wherever it lands
        let prepared = PreparedScene(fields: fields, slot: s.slot, kind: s.kind, landing: s.landingBeat, active: active, from: was, to: doc, fromStart: start, startBeat: restart ? bar : start.beat, chordsTop: (s.kind == .seq || s.rowStart) && restart && fourfoldSeqChordsRestartAtBox)   // v2 D3: a landing made while REC is armed starts as a row does
        let next = landingStart(prepared, token: s.token, at: s.landingBeat)
        let box = SnapshotBuilder.build(from: render, generation: snapshotGeneration, hues: snapHues(render), restartBarBeats: restartBarBeats, sceneToken: s.token, sceneStartBeat: next.beat, sceneStartToken: next.token, sceneChords: next.chords, documentLoad: documentsReplaced)
        let fresh: UInt8 = restart ? 0x0F : fourfoldSceneFreshLanes(from: was.euclideousLinesResolved, to: doc.euclideousLinesResolved)
        sceneLastToken = max(sceneLastToken, s.token)
        scenePrepared = scenePrepared.filter { $0.key >= landed }
        scenePrepared[s.token] = prepared
        store.stage(FourfoldStagedScene(token: s.token, box: box, landingBeat: s.landingBeat, lateOK: s.lateOK, conditional: s.kind == .revert, rev: s.rev, freshLanes: fresh, countsFrom: restart ? bar : nil, run: s.run, hostOnly: s.kind == .seq,
                                        soloWord: 0x100 | UInt16(latched.lane), partSoloWord: 0x100 | UInt16(latched.part)), keep: landed)
    }
    /// Amendment 2: the lanes count from `startBeat` (RESTART: the landing's bar line; CARRY: as before), and both chord grids go on from where they are — never from the top.
    private func landingStart(_ p: PreparedScene, token: UInt64, at beat: Double) -> FourfoldSceneStart {
        if p.chordsTop {                                                                             // SEQ §4.6: from the top, at the box's first bar line (bar 0: counting from the start is that already)
            let o = FourfoldChordOrigin(from: p.startBeat, column: 0, part: 0, restarts: 0, anchor: p.startBeat)
            return FourfoldSceneStart(beat: p.startBeat, token: token, chords: p.startBeat > 0 ? FourfoldChordOrigins(one: o, two: o) : .zero)
        }
        return FourfoldSceneStart(beat: p.startBeat, token: token, chords: fourfoldSceneChordsCarried(from: p.from, to: p.to, landing: beat, barBeats: restartBarBeats, startBeat: p.fromStart.beat, chords: p.fromStart.chords))
    }
    /// The same for a landing that has happened: a NOW reached late counts the chords from the beat it really landed on.
    private func landedStart(_ p: PreparedScene, _ token: UInt64) -> FourfoldSceneStart {
        let at = kernel.sceneLandedToken() == token ? kernel.sceneLandedBeat() : p.landing
        return landingStart(p, token: token, at: at > p.landing + 1e-3 ? at : p.landing)
    }
    /// The render thread has landed `token`: write it into the document. From the next snapshot on, the live box holds it. (The page publishes right after.)
    func commitScene(_ token: UInt64) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard token > sceneCommitted else { return }
        if let p = scenePrepared[token] {
            sceneStart = landedStart(p, token)
            editDocument { p.fields.apply(to: &$0); $0.fourfoldActiveScene = p.active }
            soloFollowsDocument()
        }
        sceneCommitted = token
        scenePrepared = scenePrepared.filter { $0.key > token }
        scheduleRebuild()
    }
    /// The document was replaced whole (a preset, a host session): no prepared or playing landing belongs to it. `sceneEpoch` tells the page to drop its queue; a host PARAMETER write is no such thing and leaves it.
    private(set) var sceneEpoch: UInt32 = 0
    private func resetSceneRuntime() {
        sceneCommitted = max(sceneCommitted, sceneLastToken); sceneStart = FourfoldSceneStart(); scenePrepared = [:]; sceneLog = []; _ = sceneDirector.reset(); seqRec = nil; seqWalk = nil; seqLiveBox = nil; seqStoppedBox = nil; scenePreviewFrom = nil; seqDone = .none; seqJump = nil; seqJumpEnd = false; seqHold = false; seqHoldJump = nil; seqHandStart = false; seqHistoryStart = false; seqOffSeen = false; scenePreview = nil; previewForSeq = false; scenePicker = false; sceneEpoch &+= 1   // ferry 2 §3.7: the copy is discarded and the picker closes
        store.stage(nil)
    }
    // MARK: SEQ ferry 1 §4.1 — the audio unit schedules its own landings (loads, reverts): nothing here waits for the page
    private var sceneDirector = FourfoldSceneDirector()
    private var scenePaused = false                       // random mode, lock mode, Compact: the page says; a page that never opened has none of them
    private var seqPaused = false                         // SEQ §4.12: random mode and lock mode only — the sequence keeps running in Compact
    func setScenePaused(_ p: Bool, seq: Bool) {
        if p, !scenePaused { seqHold = false; seqHoldJump = nil; if seqRec != nil { seqRecEnd() } }   // v2 D10: random mode, lock mode and Compact release HOLD and end a take
        if p != scenePaused { scenePaused = p; tellScenes() }
        if seq != seqPaused { defer { tellScenes() }; seqPaused = seq; seqJump = nil; seqJumpEnd = false; seqHoldJump = nil; if !seq { seqDone = .stale } }
    }
    // SEQ ferry 1 §3, §4: the walk and what it has landed (runtime only, never saved)
    private var seqWalk: FourfoldSeqWalk?
    private var seqBoxesSeen = FourfoldSeqBoxes(), seqFilledSeen: [Bool] = [], seqRunSeen: UInt32 = 0, seqWasRunning = false
    private var seqDone = FourfoldSeqDone.none
    /// SEQ ferry 2 §2.2: the walk a waiting jump will start on its bar line (nil = none). Runtime only; a stop, loop or seek drops it.
    private var seqJump: FourfoldSeqWalk?
    /// SEQ v2 §1.4: the waiting jump is for the END of the playing row — its line follows that row — not for the next bar line.
    private var seqJumpEnd = false
    /// SEQ v2 §1.3: HOLD, and the standing jump back to the playing row that it keeps for the end of each pass. Runtime only.
    private var seqHold = false, seqHoldJump: FourfoldSeqWalk?
    /// SEQ v2 §1.6 (D15): the sequence was started by hand — its first load is one undo step.
    private var seqHandStart = false
    /// Review 2026-12-20: the switch came on by an undo or a redo. The first load after it is one undo step only if it would take uncaptured edits with it (nothing else is lost by it).
    private var seqHistoryStart = false
    /// The page applied an undo or a redo that carries the sequence's switch (a take, BUILD, a first load): the "started by hand" latch belonged to what was undone — it must not mark the next row start.
    func seqHistoryApplied() { dispatchPrecondition(condition: .onQueue(.main)); seqHandStart = false; seqHistoryStart = false }
    /// BUILD (the page writes the rows itself): a hand start even when the switch was already on with nothing to play (review 2026-12-20; §1.6 lists BUILD).
    func seqHandStarted() { dispatchPrecondition(condition: .onQueue(.main)); guard seqRec == nil, document.fourfoldSeqOnResolved else { return }; seqHandStart = true }
    /// The switch was seen off: when it comes on without `seqSetOn` (an undo, a redo), row 1 starts on the next bar line as it does from the switch — never mid-bar.
    private var seqOffSeen = false
    /// v2 §1.4 — a pad: a waiting jump to that row, on the next bar line or at the end of the playing row (BAR | END). With SEQ off the sequence starts from that row on the next bar line. Host playing only (D9).
    /// `toggle` false (skip, play from here): always set, never cancel. `when`: play from here is always BAR.
    func seqJumpTap(_ box: Int, toggle: Bool = true, when: FourfoldSeqJumpWhen? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        let nd = kernelDiagnostics(), c = sceneClock(nd)
        guard nd.playing, !seqPaused, seqRec == nil else { return }                                // §1.8: nothing jumps while REC is armed
        let boxes = document.fourfoldSeqBoxesResolved, filled = document.fourfoldSeqFilled
        guard document.fourfoldSeqOnResolved else {
            if fourfoldSeqPlayable(boxes: boxes, filled: filled, from: box) == box { seqSetOn(true, from: box) }
            return
        }
        let end = (when ?? document.fourfoldSeqJumpWhenResolved) == .end ? seqWalk.flatMap { fourfoldSeqEndLine(walk: $0, hold: seqHold, beat: c.beat, barBeats: c.barBeats, marginBeats: c.marginBeats) }?.line : nil
        let was = seqJump
        seqJump = fourfoldSeqJumpTap(waiting: seqJump, box: box, boxes: boxes, filled: filled, beat: c.beat, barBeats: c.barBeats, marginBeats: c.marginBeats, endLine: end, toggle: toggle)
        if seqJump != was { seqJumpEnd = seqJump != nil && end != nil }
    }
    /// v2 §1.3 — HOLD: the standing jump follows at the next tick.
    func seqSetHold(_ on: Bool) { dispatchPrecondition(condition: .onQueue(.main)); guard seqRec == nil else { return }; seqHold = on }
    func uiSeqHold() -> Bool { seqHold }
    /// v2 §1.4 — skip: a jump to the row that follows the playing one, by BAR | END; HOLD goes off.
    func seqSkip() {
        dispatchPrecondition(condition: .onQueue(.main))
        let nd = kernelDiagnostics(), c = sceneClock(nd)
        guard document.fourfoldSeqOnResolved, nd.playing, !seqPaused, seqRec == nil, let p = seqWalk?.at(bar: fourfoldSeqBar(beat: c.beat, barBeats: c.barBeats)),
              let to = fourfoldSeqSkipTarget(boxes: document.fourfoldSeqBoxesResolved, filled: document.fourfoldSeqFilled, playing: p.box) else { return }
        seqHold = false
        if let h = seqHoldJump, Double(h.origin.bar) * c.barBeats - c.beat > c.marginBeats { seqHoldJump = nil }      // inside the margin it lands anyway: the row plays once more
        seqJumpTap(to, toggle: false)
    }
    /// v2 §1.4 — play from here (the editor): that row on the next bar line, turning SEQ on if it is off. A preview ends without being set.
    func seqPlayFrom(_ box: Int, enabled: Bool = fourfoldScenesEnabled) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled, seqRec == nil, kernelDiagnostics().playing, !seqPaused, fourfoldSeqPlayable(boxes: document.fourfoldSeqBoxesResolved, filled: document.fourfoldSeqFilled, from: box) == box else { return }
        if document.fourfoldSeqOnResolved { seqJumpTap(box, toggle: false, when: .bar) } else { seqSetOn(true, from: box) }
        if scenePreview?.slot != nil { previewLeave(enabled: enabled, keepPicker: true) }
    }
    /// v2 §1.4 — BAR | END. Saved; not an undo step.
    func seqSetJumpWhen(_ w: FourfoldSeqJumpWhen) { dispatchPrecondition(condition: .onQueue(.main)); editDocument { $0.fourfoldSeqJumpWhen = w == .bar ? nil : w } }
    /// v2 §1.7 — an insert or a remove (and the undo of either): the rows are written and the playing row, a waiting jump and HOLD move with them in the same turn. Never through the plain edit rule,
    /// which keeps the playing row by its NUMBER — after a move that number holds another row.
    func seqMove(_ m: FourfoldSeqMove, to boxes: FourfoldSeqBoxes, enabled: Bool = fourfoldScenesEnabled) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled else { return }
        sceneSettle(enabled: enabled)                                                              // a row start that has landed is written down under its old number first
        let c = sceneClock(kernelDiagnostics()), bar = fourfoldSeqBar(beat: c.beat, barBeats: c.barBeats)
        editDocument { $0.fourfoldSeqBoxes = boxes.isEmpty ? nil : boxes }
        // Review 2026-12-21: the row numbers kept beside the walk move with their rows whether or not the walk does (KEEP PLAYING's free run has no walk, and its playing row is still the live one).
        seqLiveBox = seqLiveBox.flatMap { m.map($0) }; seqStoppedBox = seqStoppedBox.flatMap { m.map($0) }; seqFollowSeen = boxes   // a move is not a change OF the loaded row
        scenePreviewFrom = scenePreviewFrom.flatMap { pf in m.map(pf.box).map { (box: $0, lane: pf.lane) } }
        guard document.fourfoldSeqOnResolved, c.running, sceneRun == seqRunSeen, let w = seqWalk else {                 // not running: the walk is made afresh from the rows at the next tick
            if case .box(let b, let started) = seqDone { seqDone = m.map(b).map { .box($0, startBar: started) } ?? .stale }
            return
        }
        let filled = document.fourfoldSeqFilled
        seqWalk = w.moved(by: m, boxes: boxes, filled: filled, bar: bar)
        sceneDo(sceneDirector.seqStageMoved { m.map($0) }, enabled: enabled)                        // review 2026-12-20: a row start standing ready lands under its new number
        if case .box(let b, let started) = seqDone { seqDone = m.map(b).map { .box($0, startBar: started) } ?? .stale }
        seqJump = seqJump.flatMap { j in m.map(j.origin.box).map { FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: $0, bar: j.origin.bar)) } }.flatMap { $0.startsOnItsOrigin ? $0 : nil }
        if seqJump == nil { seqJumpEnd = false }
        seqHoldJump = seqHoldJump.flatMap { h in m.map(h.origin.box).map { FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: $0, bar: h.origin.bar)) } }.flatMap { $0.startsOnItsOrigin ? $0 : nil }   // HOLD's goes with its row too
        seqBoxesSeen = boxes; seqFilledSeen = filled
    }
    private var seqStoppedTap = false          // Paul 2026-12-18: a scene tapped while stopped stands until play, when the sequence takes over at the right box
    /// §4.7 — the switch. On while playing: box 1 on the next bar line. Off: nothing loads, and the scene playing stays.
    func seqSetOn(_ on: Bool, from box: Int = 0, seqEnabled: Bool = fourfoldSeqEnabled) {        // v2 §1.4: a pad or play from here with SEQ off starts from its own row
        dispatchPrecondition(condition: .onQueue(.main))
        guard seqEnabled, on != document.fourfoldSeqOnResolved, seqRec == nil else { return }       // a build without SEQ never writes the switch                  // §1.8: the switch waits for the take
        let nd = kernelDiagnostics()
        document.fourfoldSeqOn = on ? true : nil
        seqHandStart = on; seqHistoryStart = false; seqOffSeen = false; seqJumpEnd = false; seqHoldJump = nil               // v2 §1.6: started by hand — the first load is one undo step
        seqWalk = on && nd.effectivePlaying ? FourfoldSeqWalk.turnedOn(boxes: document.fourfoldSeqBoxesResolved, filled: document.fourfoldSeqFilled, beat: nd.beat, barBeats: sceneClock(nd).barBeats, box: box) : nil
        seqBoxesSeen = document.fourfoldSeqBoxesResolved; seqFilledSeen = document.fourfoldSeqFilled; seqRunSeen = sceneRun; seqWasRunning = nd.effectivePlaying
        seqDone = nd.effectivePlaying ? .stale : .none; seqStoppedTap = false; seqJump = nil
    }
    func uiSeqOn() -> Bool { document.fourfoldSeqOnResolved }
    func uiSeqBoxes() -> FourfoldSeqBoxes { document.fourfoldSeqBoxesResolved }
    /// SEQ ferry 2: everything the SEQ tab draws, in one value.
    func uiSeqTab() -> FourfoldSeqTabState {
        var t = FourfoldSeqTabState(document: document)
        let nd = kernelDiagnostics(), live = t.on && nd.playing && !seqPaused
        t.playing = live ? uiSeqPosition() : nil
        t.canJump = live
        t.jump = live ? seqJump?.origin.box : nil
        t.hold = seqHold; t.jumpWhen = document.fourfoldSeqJumpWhenResolved
        // v2 §4: what the playing tab's tiles show when the walk has nothing to say
        let hostBar = fourfoldSeqBar(beat: nd.beat, barBeats: sceneClock(nd).barBeats)
        let plain = FourfoldSeqWalk(boxes: document.fourfoldSeqBoxesResolved, filled: document.fourfoldSeqFilled)
        t.hostPlaying = nd.playing; t.first = plain.spans.first?.box
        if live, let w = seqWalk {
            t.nextRow = w.next(after: hostBar)?.box
            if t.jump == nil, w.origin.bar > hostBar { t.jump = w.spans.first?.box }               // the sequence is about to start (run, a pad or play from here with SEQ off): its first row waits as a jump does
        } else if t.on, let p = plain.at(bar: hostBar) {                                           // SEQ on, the host stopped: the row at the host's position (§4.4 loads its scene)
            t.standing = p.box; t.nextRow = plain.next(after: hostBar)?.box
        } else {
            t.standing = t.first; t.nextRow = plain.next(after: 0)?.box
        }
        if let r = seqRec {                                                                        // v2 §2.11, §4.8: while armed the tab and the editor show the take, and the sequence reads off
            let c = sceneClock(nd), bar = fourfoldSeqBar(beat: c.beat, barBeats: c.barBeats)
            var rec = FourfoldSeqRecState(started: r.take.started, full: r.take.full)
            t.on = false; t.playing = nil; t.canJump = false; t.jump = nil
            if r.take.started {
                rec.rows = r.take.shown(bar: bar); rec.writing = r.take.writing; rec.startBar = r.take.writing.map { r.take.rows[$0].startBar }
                t.boxes = FourfoldSeqTabState.looks(rec.rows, document: document)
                if let w = rec.writing, let s = rec.startBar { t.playing = FourfoldSeqWalk.Position(box: w, scene: r.take.rows[w].scene, startBar: s, endBar: nil) }
            }
            t.rec = rec
        }
        t.picker = scenePicker; t.preview = scenePreview?.slot; t.previewBusy = scenePreview != nil
        t.previewLanded = scenePreview?.slot != nil && sceneDirector.queued == nil && sceneLandedToken() <= sceneCommitted   // the preview is in (not waiting for its bar line): its tile pulses
        return t
    }
    /// The box playing now (nil: SEQ off, nothing playable, or before its first line).
    func uiSeqPosition() -> FourfoldSeqWalk.Position? { let nd = kernelDiagnostics(); return document.fourfoldSeqOnResolved ? seqWalk?.at(bar: fourfoldSeqBar(beat: nd.beat, barBeats: sceneClock(nd).barBeats)) : nil }
    /// The landing the sequence needs now, with the walk kept in step: the plain origin after every stop, loop and seek (§3.3); an edit to the boxes or the slots keeps the box that is playing (§3.4).
    private func seqNeed(_ nd: KernelDiag, clock c: FourfoldSceneDirector.Clock, enabled: Bool) -> FourfoldSceneDirector.Seq? {
        guard document.fourfoldSeqOnResolved, !(nd.effectivePlaying && !nd.playing) else {                                              // off — or KEEP PLAYING's free run, which has no host bars
            seqWalk = nil; seqJump = nil; seqJumpEnd = false; seqHoldJump = nil; seqStoppedBox = nil
            if !document.fourfoldSeqOnResolved { seqOffSeen = true; seqHandStart = false; seqHistoryStart = false }
            return nil
        }
        if c.running { seqStoppedBox = nil }
        if document.fourfoldSeqBoxesResolved != seqFollowSeen { seqRowFollow(was: seqFollowSeen, running: c.running); seqFollowSeen = document.fourfoldSeqBoxesResolved }   // review 2026-12-21: an undo or a redo changed the loaded row — heard at once
        let boxes = document.fourfoldSeqBoxesResolved, filled = document.fourfoldSeqFilled, run = sceneRun, bar = fourfoldSeqBar(beat: c.beat, barBeats: c.barBeats)
        if seqOffSeen {                                                                            // the switch came on by an undo or a redo, not by `seqSetOn`: row 1 on the next bar line, as from the switch
            seqOffSeen = false; seqHistoryStart = true
            if c.running, seqWalk == nil {
                seqWalk = FourfoldSeqWalk.turnedOn(boxes: boxes, filled: filled, beat: c.beat, barBeats: c.barBeats)
                seqDone = .stale; seqBoxesSeen = boxes; seqFilledSeen = filled; seqRunSeen = run
            }
        }
        if seqWalk == nil || run != seqRunSeen || !c.running {
            if seqWalk == nil || run != seqRunSeen || seqWalk?.origin != FourfoldSeqOrigin() || boxes != seqBoxesSeen || filled != seqFilledSeen { seqWalk = FourfoldSeqWalk(boxes: boxes, filled: filled) }
            if run != seqRunSeen || !c.running { seqDone = .none; seqJump = nil; seqJumpEnd = false; seqHoldJump = nil }                 // ferry 2 §2.2: stop, loop and seek cancel a waiting jump
        } else if boxes != seqBoxesSeen || filled != seqFilledSeen, let w = seqWalk {
            let was = w.at(bar: bar), e = w.edited(boxes: boxes, filled: filled, bar: bar)
            seqWalk = e
            if let j = seqJump { let w = FourfoldSeqWalk(boxes: boxes, filled: filled, origin: j.origin); seqJump = w.startsOnItsOrigin ? w : nil }   // review 2026-12-19: its box was cleared (or its slot emptied) — no jump
            if seqJump == nil { seqJumpEnd = false }
            if let h = seqHoldJump { let w = FourfoldSeqWalk(boxes: boxes, filled: filled, origin: h.origin); seqHoldJump = w.startsOnItsOrigin ? w : nil }   // HOLD's too: one already on its way keeps its line (it is made again below otherwise)
            // Review 2026-12-20: the edit ENDED the playing row (shorter than the bars played, or gone) — the walk moves on at the next bar line, and so do an END jump (§1.4: its line moves with the row's
            // end) and HOLD (§1.3: the playing row does not go to its next, while it can still play). Inside that line's margin it is too late: they follow the row that then begins.
            if c.running, let was, e.at(bar: bar) == nil, e.origin.bar == bar + 1, Double(bar + 1) * c.barBeats - c.beat > c.marginBeats {
                if let j = seqJump, seqJumpEnd, j.origin.bar > bar + 1 { seqJump = FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: j.origin.box, bar: bar + 1)) }
                if seqHold, fourfoldSeqPlayable(boxes: boxes, filled: filled, from: was.box) == was.box { seqHoldJump = FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: was.box, bar: bar + 1)) }
            }
        }
        if let j = seqJump, bar >= j.origin.bar { seqWalk = j; seqJump = nil; seqJumpEnd = false; seqHoldJump = nil }      // its line has come: the walk goes on from that box
        else if let h = seqHoldJump, bar >= h.origin.bar { seqWalk = h; seqHoldJump = nil }        // v2 §1.3: HOLD's — the same row, from the line it started again on
        if c.running, let w = seqWalk {                                                            // v2 §1.3 / §1.4: an END jump follows its row's end, and HOLD keeps a jump back to the playing row. One inside the margin of its line is on its way: it is left alone
            func locked(_ j: FourfoldSeqWalk?) -> Bool { j.map { Double($0.origin.bar) * c.barBeats - c.beat <= c.marginBeats } ?? false }
            if let j = seqJump, seqJumpEnd, !locked(j), let e = fourfoldSeqEndLine(walk: w, hold: seqHold, beat: c.beat, barBeats: c.barBeats, marginBeats: c.marginBeats), e.line != j.origin.bar {
                seqJump = FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: j.origin.box, bar: e.line))
            }
            if !locked(seqHoldJump) {
                let e = seqHold ? fourfoldSeqEndLine(walk: w, hold: false, beat: c.beat, barBeats: c.barBeats, marginBeats: c.marginBeats) : nil
                let h = e.map { FourfoldSeqWalk(boxes: boxes, filled: filled, origin: FourfoldSeqOrigin(box: $0.box, bar: $0.line)) }
                if seqHold, e == nil, w.at(bar: bar) == nil, seqHoldJump != nil { }                 // no row is playing yet (the walk moved on a moment ago): HOLD's jump for that line stands
                else if h != seqHoldJump { seqHoldJump = h }
            }
        } else { seqHoldJump = nil }
        seqBoxesSeen = boxes; seqFilledSeen = filled; seqRunSeen = run; seqWasRunning = c.running
        guard !seqPaused, seqRec == nil, scenePreview == nil || previewForSeq, let walk = seqWalk else { return nil }                // ferry 2 §3.5: while a preview shows (and until its copy is back), SEQ loads are held
        let due = [seqJump, seqHoldJump].compactMap { $0 }.first { $0.origin.bar == bar + 1 }      // the hand's jump wins a line it shares with HOLD's
        let need = fourfoldSeqNeed(walk: walk, done: seqDone, beat: c.beat, barBeats: c.barBeats, running: c.running, jump: due)
        if c.running { seqStoppedTap = false } else { seqStoppedBox = need?.box }
        if !c.running, let q = need, !sceneEditedNow, !seqStoppedTap, let scene = document.fourfoldScenesResolved[q.slot],
           case let fields = boxes[q.box].flatMap({ $0.scene == q.slot ? fourfoldSeqRowFields($0, bank: document.fourfoldScenesResolved) : nil }) ?? scene,       // SEQ MODE §5.3, §6: the row's own switches, and a lane it takes from another scene, come with it
           document.fourfoldActiveSceneResolved != q.slot || document.fourfoldSeqBaseResolved != fields.seqBase || document.fourfoldSeqBaseFromResolved != fields.seqBaseFrom {   // §4.4 (Paul: an EDITED scene is left alone while stopped)
            stageScene(nil, enabled: enabled)
            fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: seqHandStart ? .load : .seq, before: seqHandStart ? seqHandStep() : nil, fields: fields))   // v2 §1.6
            seqHandStart = false; seqHistoryStart = false
            editDocument { fields.apply(to: &$0); $0.fourfoldActiveScene = q.slot }
            soloFollowsDocument()                                                                  // (review of 2026-12-31: this write of a scene's fields had no such call, and with no page alive the old solos played on)
            seqLiveBox = nil                                                                       // stopped: no row is playing
            composeOwnChain()
            return nil                                                                             // the document moved: prepared for play at the next tick
        }
        return need
    }
    /// v2 §1.6 (D15): the marker of the first load after the sequence is started by hand — undo puts the scene back as it was, with the switch off (or the next row change would replace it again).
    private func seqHandStep() -> FourfoldSceneStep? { var s = sceneLoadStep(); s?.seqSwitch = false; return s }
    // MARK: SEQ MODE §5 — a row's PLAY states and outputs
    /// The row whose start wrote the document's lanes last (nil: a hand load, a preview or nothing since). Runtime only.
    private var seqLiveBox: Int?
    /// §5.6: is this row the one playing, with its own load still the baseline? Only then does an inspector tap also write the lane's live field.
    func seqRowLive(_ box: Int) -> Bool {
        guard seqLiveBox == box, document.fourfoldSeqOnResolved, seqRec == nil, scenePreview == nil, case .box(let b, _) = seqDone, b == box else { return false }
        return kernelDiagnostics().effectivePlaying
    }
    func uiSeqBase() -> FourfoldSeqPlay? { document.fourfoldSeqBaseResolved }
    /// §5.6: what an inspector tap on a row's part makes of its overrides (`fourfoldSeqPartTapped`: against the row as it will play). nil: nothing.
    func uiSeqPartTapped(_ box: Int, part: Int, output: Int? = nil) -> FourfoldSeqPlay? {
        document.fourfoldSeqBoxesResolved[box].flatMap { fourfoldSeqPartTapped($0, bank: document.fourfoldScenesResolved, part: part, output: output) }
    }
    /// §5.6 — the row's overrides are set (one undo step, recorded by the page). If the row is the one playing, the parts that changed are written to the lanes' own fields at once, and the baseline
    /// follows: the same act as pressing the lane's own button. A part turned ON also starts its lane, as the card's button does (amendment 1 A2); nothing else of the lane is touched.
    @discardableResult
    func seqSetPlay(_ box: Int, _ play: FourfoldSeqPlay, enabled: Bool = fourfoldScenesEnabled) -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled, seqRec == nil else { return false }
        sceneSettle(enabled: enabled)
        var boxes = document.fourfoldSeqBoxesResolved
        guard var b = boxes[box], b.play != play else { return false }
        let was = b.play, live = seqRowLive(box), loaded = live || seqRowStanding(box)
        b.play = play; boxes[box] = b
        let from = fourfoldSeqFromNow(b, bank: document.fourfoldScenesResolved)
        var wrote = false
        editDocument { d in                                                                        // one edit: the host's saved copy never sees the row without its lanes
            d.fourfoldSeqBoxes = boxes
            if loaded { wrote = fourfoldSeqRowFollowed(&d, box: b, wasPlay: was, wasFrom: from, starts: live) }   // A2: only a tap on the PLAYING row starts a lane
        }
        if wrote { composeOwnChain() }
        return wrote
    }
    /// Review 2026-12-21 — the row standing at the host's place while it is stopped (the stopped load's row). A tap in the inspector writes its lanes at once, as on the playing row: left to the
    /// stopped load of the next tick, the change came as a second undo step whenever the sequence had just been started by hand.
    private var seqStoppedBox: Int?
    /// The rows as the follow last saw them (its own record: the walk's `seqBoxesSeen` is not written when the walk is not kept, and a move of the rows is not a change of the loaded row).
    private var seqFollowSeen = FourfoldSeqBoxes()
    private func seqRowStanding(_ box: Int) -> Bool {
        seqStoppedBox == box && document.fourfoldSeqOnResolved && seqRec == nil && scenePreview == nil && !kernelDiagnostics().effectivePlaying
    }
    /// The loaded row's changes written onto the lanes (`fourfoldSeqRowFollowed`, the one write), and the page told. False: nothing differed.
    @discardableResult
    private func seqRowWrite(_ b: FourfoldSeqBox, wasPlay: FourfoldSeqPlay, wasFrom: FourfoldSeqFrom?) -> Bool {
        var d = document
        guard fourfoldSeqRowFollowed(&d, box: b, wasPlay: wasPlay, wasFrom: wasFrom, starts: false) else { return false }
        editDocument { $0.euclideousLines = d.euclideousLines; $0.fourfoldSeqBase = d.fourfoldSeqBase; $0.fourfoldSeqBaseFrom = d.fourfoldSeqBaseFrom }
        fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .seq, before: nil, fields: FourfoldSceneFields(document: document)))
        return true
    }
    /// A row's overrides or its FROM were changed inside the last margin before its line: the start that landed still held the old ones. What differs is written now, just after the line (the reply,
    /// 6.3). Review 2026-12-21: a changed FROM marked the row to load again, and the mark was overwritten four lines on — the lane is now written here, whole, with the overrides.
    private func seqRowCaughtUp(_ box: Int?, landed: FourfoldSceneFields) {
        guard let b = box.flatMap({ document.fourfoldSeqBoxesResolved[$0] }) else { return }
        seqRowWrite(b, wasPlay: landed.seqBase ?? FourfoldSeqPlay(), wasFrom: landed.seqBaseFrom)
    }
    /// Review 2026-12-21 — the rows changed under the row that is loaded, by something other than the inspector (an undo, a redo): what its start would now load differently is written at once, so
    /// the change is heard and "edited" and REVERT go on reading the row. A changed SCENE is a new row start: on the next bar line (stopped, the stopped load takes it).
    private func seqRowFollow(was: FourfoldSeqBoxes, running: Bool) {
        guard seqRec == nil, scenePreview == nil, let i = running ? seqLiveBox.flatMap({ seqRowLive($0) ? $0 : nil }) : seqStoppedBox,
              let old = was[i], let b = document.fourfoldSeqBoxesResolved[i] else { return }
        if old.scene != b.scene { if running, seqDone != .none { seqDone = .stale }; return }
        if seqRowWrite(b, wasPlay: old.play, wasFrom: fourfoldSeqFromNow(old, bank: document.fourfoldScenesResolved)) { composeOwnChain() }
    }
    private var sceneChainLive: (solo: UInt8, partSolo: UInt8, lockRevs: UInt32) = (0, 0, 0)   // what the page last composed its chain with — a landing is prepared and written with the same lock revisions
    /// What fingers hold of the solos elsewhere on the page (the lane's SOLO tile, a header master, MIX's S): a landing's own solos are its scene's latched ones with these on top (§3.10).
    private var soloHeldLive: (lane: UInt8, part: UInt8) = (0, 0)
    func setSceneChainLive(soloMask: UInt8, partSoloMask: UInt8, lockRevs: UInt32, soloHeld: UInt8 = 0, partSoloHeld: UInt8 = 0) {
        sceneChainLive = (soloMask, partSoloMask, lockRevs); lockRevsMovedOffPage = false
        if soloHeldLive != (soloHeld, partSoloHeld) { soloHeldLive = (soloHeld, partSoloHeld); kernel.setEuclideousSoloHeldLive(lane: soloHeld, part: partSoloHeld) }
    }
    /// LANE LOCK 6.4 off the page (review 2026-12-19): the audio unit moved a lane's revision since the page last composed (`composeOffPage`, a host parameter on a locked lane). The page takes it up before its own
    /// resync bumps, so the two never count to the same number from different starts — a landed snap is released by a revision that DIFFERS, and two equal ones would leave L playing under a page that shows the edit.
    private var lockRevsMovedOffPage = false
    func takeOffPageLockRevs() -> UInt32? {
        guard lockRevsMovedOffPage else { return nil }
        lockRevsMovedOffPage = false; return sceneChainLive.lockRevs
    }
    private var sceneSeenRev: UInt32 = .max, sceneRevAt = 0.0, sceneEditedNow = false
    var sceneQueued: Int? { sceneDirector.queued }
    /// The landings written into the document that the page has not put in its history yet (§4.1: it catches up when it runs again).
    private var sceneLog: [FourfoldSceneLanding] = []
    var scenePending: Bool { !sceneLog.isEmpty || sceneLandedToken() > sceneCommitted }
    func takeSceneLog() -> [FourfoldSceneLanding] { defer { sceneLog = [] }; return sceneLog }
    private func sceneClock(_ nd: KernelDiag) -> FourfoldSceneDirector.Clock { .init(beat: nd.beat, barBeats: nd.beatsPerBar > 0 ? nd.beatsPerBar : 4, tempo: nd.tempo, running: nd.effectivePlaying) }
    /// ~30 Hz, from the audio unit's own timer: the director's clock. Everything exact happens on the render thread; this only has to be early.
    func sceneClockTick(now: Double = CACurrentMediaTime(), enabled: Bool = fourfoldScenesEnabled) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled else { return }
        defer { tellScenesOfTheClock() }
        if !sceneFingers.isEmpty { sceneHeldNow() }                                                    // a window that went with a finger down holds nothing any more
        _ = uiSceneStartBeat()
        if sceneRev != sceneSeenRev { sceneSeenRev = sceneRev; sceneRevAt = now; sceneEditedNow = fourfoldSceneEdited(document: document) }
        sceneDirector.tokensAfter(sceneLastToken)
        let nd = kernelDiagnostics(), clock = sceneClock(nd)
        if previewForSeq, !seqCanTakeOver(nd) { previewForSeq = false }                              // SEQ went off, the host stopped, the boxes emptied: the picker's copy comes back after all (below)
        let seq = seqNeed(nd, clock: clock, enabled: enabled)
        if sceneRev != sceneSeenRev { sceneSeenRev = sceneRev; sceneRevAt = now; sceneEditedNow = fourfoldSceneEdited(document: document) }   // a box loaded while stopped
        let page = FourfoldSceneDirector.Page(active: fourfoldRevertSlot(active: document.fourfoldActiveSceneResolved, scenes: document.fourfoldScenesResolved), edited: sceneEditedNow, held: sceneHeld, settled: now - sceneRevAt >= 0.05, rev: sceneRev, revertBars: document.fourfoldSceneRevertResolved,
                                              paused: scenePaused, landedToken: sceneLandedToken(), run: sceneRun, seq: seq)
        sceneDo(sceneDirector.tick(clock: clock, page: page), enabled: enabled)
        recTick(nd, clock: clock, enabled: enabled)
        if scenePicker, now - scenePickerSeen > 1 { previewLeave(enabled: enabled) }                 // ferry 2 §3.6: the page went without a word
        settleWithdrawn(enabled: enabled)
        if let pv = scenePreview, pv.slot == nil, sceneLandedToken() <= sceneCommitted {            // the copy is on its way back, or waiting for the sequence's box
            if !previewForSeq, sceneDirector.queued == nil {                                         // review 2026-12-19: nothing is bringing it back (a tap that replaced it was called off) — it is sent again, never dropped
                sceneDirector.tokensAfter(sceneLastToken)
                if pv.isRestored(document) { previewEnded() } else { sceneDo(sceneDirector.restore(clock: sceneClock(kernelDiagnostics()), rev: sceneRev, run: sceneRun), enabled: enabled) }
            }
        }
    }
    /// Review 2026-12-19: a stage the director withdrew in the same instant the render thread landed it. Nobody holds its token any more, so it is written down here — a landing left unwritten goes on
    /// sounding while the document, and every later edit, shows something else.
    private func settleWithdrawn(enabled: Bool) {
        let landed = sceneLandedToken()
        guard landed > sceneCommitted, sceneDirector.staged?.token != landed else { return }
        if let p = scenePrepared[landed] {
            let preview = p.kind == .load && scenePreview != nil                                  // with a copy kept, it comes back over whatever this was: no undo step
            fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: preview ? .preview : p.kind, before: p.kind == .load && !preview ? sceneLoadStep() : nil, fields: p.fields))
        }
        let kind = scenePrepared[landed]?.kind
        if let p = scenePrepared[landed] { recLanded(kind: p.kind, slot: p.slot, landing: p.landing) }
        commitScene(landed)
        composeOwnChain()
        if kind == .restore { previewEnded() }
        if kind == .seq, seqDone != .none { seqDone = .stale }                                      // which box it was is not known here: the walk's own box comes back on the next bar line
    }
    /// Write down a landing the render thread has made and the clock has not seen yet (it is at most one tick behind). Before anything that would replace the director's stage or change the document:
    /// a landing left unwritten would go on sounding while the document — and every later edit — showed something else.
    func sceneSettle(enabled: Bool = fourfoldScenesEnabled) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled else { return }
        sceneDo(sceneDirector.settle(landedToken: sceneLandedToken()), enabled: enabled)
        settleWithdrawn(enabled: enabled)
    }
    // MARK: SEQ ferry 2 §3 — the scene picker: previews, and the copy that comes back
    private var scenePicker = false, scenePickerSeen = 0.0
    private var scenePreview: FourfoldScenePreview? { didSet { hostSaveChanged() } }                 // §3.8: a save during a preview holds the copy
    var previewActive: Bool { scenePreview != nil }
    func pickerSetOpen(now: Double = CACurrentMediaTime()) { dispatchPrecondition(condition: .onQueue(.main)); scenePicker = true; scenePickerSeen = now }
    /// The page says it is still there (each tick while the picker is open). A page that goes without a word leaves the picker a second later (`sceneClockTick`).
    func pickerKeepAlive(now: Double = CACurrentMediaTime()) { scenePickerSeen = now }
    /// §3.2: a tap on a filled slot in the picker loads it as a tap on SCENES does. The first one keeps the copy.
    func previewTap(_ slot: Int, from: (box: Int, lane: Int)? = nil, enabled: Bool = fourfoldScenesEnabled) {   // SEQ MODE §6.2: `from` — the tap chooses a lane's source for a row; the preview is the row's scene with that lane laid over
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled, scenePicker, !scenePaused, seqRec == nil, (0..<fourfoldSceneCount).contains(slot), document.fourfoldScenesResolved[slot] != nil else { return }
        sceneSettle(enabled: enabled)
        if scenePreview == nil { scenePreview = FourfoldScenePreview(document: document, slot: slot) } else { scenePreview?.slot = slot }
        scenePreviewFrom = from
        previewForSeq = false
        sceneDirector.tokensAfter(sceneLastToken)
        let c = sceneClock(kernelDiagnostics())
        sceneDo(sceneDirector.dropSeqStage(), enabled: enabled)
        if sceneDirector.queued == slot { return }                                                   // already waiting for its line (the page reads a second tap as "set")
        sceneDo(sceneDirector.tap(slot: slot, sw: document.fourfoldSceneSwitchResolved, clock: c, rev: sceneRev, run: sceneRun), enabled: enabled)
    }
    /// §3.6: leaving the picker, by any route. SEQ on and the host playing: the copy is discarded and the walk's box loads on the next bar line. Otherwise the copy lands back (next bar line; at once when stopped).
    func previewLeave(enabled: Bool = fourfoldScenesEnabled, keepPicker: Bool = false) {         // v2 §3.2: the picker stays open on the row (a set moves on to the next; play from here ends the preview only)
        dispatchPrecondition(condition: .onQueue(.main))
        if !keepPicker { scenePicker = false }
        guard enabled, let pv = scenePreview, pv.slot != nil else { return }                         // nothing was previewed, or the copy is already on its way back
        sceneSettle(enabled: enabled)
        let nd = kernelDiagnostics()
        if seqCanTakeOver(nd) {                                                                      // the copy is kept until the sequence's box is in (a save, or a stop, before then still has it)
            sceneDo(sceneDirector.dropQueue(), enabled: enabled)
            scenePreview?.slot = nil; previewForSeq = true; seqDone = .stale
        } else if pv.isRestored(document) {
            sceneDo(sceneDirector.dropQueue(), enabled: enabled)
            previewEnded()
        } else {
            scenePreview?.slot = nil
            sceneDirector.tokensAfter(sceneLastToken)
            sceneDo(sceneDirector.restore(clock: sceneClock(nd), rev: sceneRev, run: sceneRun), enabled: enabled)
        }
    }
    private func previewEnded() { scenePreview = nil; scenePreviewFrom = nil; previewForSeq = false; seqDone = seqDone == .none ? .none : .stale }
    /// SEQ MODE §6.2 — a FROM is being chosen for a row (nil: an ordinary scene preview), and what its preview of `slot` loads: that row as it would play with the lane taken from `slot`
    /// (its own scene: with no FROM). The active scene stays the row's own, so "edited" and REVERT go on reading the row's baseline while it shows.
    private var scenePreviewFrom: (box: Int, lane: Int)?
    private func previewComposed(_ slot: Int) -> (fields: FourfoldSceneFields, active: Int)? {
        guard let pf = scenePreviewFrom, scenePreview?.slot == slot, var b = document.fourfoldSeqBoxesResolved[pf.box] else { return nil }
        if slot == b.scene { if b.from?.lane == pf.lane { b.from = nil } } else { b.from = FourfoldSeqFrom(lane: pf.lane, slot: slot) }   // review 2026-12-21: the edit's own rule (`FourfoldSeqEdit.from`) — the row's own scene clears only a FROM of the lane being chosen
        return fourfoldSeqRowFields(b, bank: document.fourfoldScenesResolved).map { ($0, b.scene) }
    }
    /// The copy is waiting only for the sequence's next box (§3.6, first case).
    private var previewForSeq = false
    /// SEQ is on, the host plays, and the walk has a box for the next bar line. Review 2026-12-19: with nothing playable no box would ever load, and a discarded copy left the PREVIEW as the scene for good.
    private func seqCanTakeOver(_ nd: KernelDiag) -> Bool {
        guard document.fourfoldSeqOnResolved, nd.playing, !seqPaused else { return false }
        let c = sceneClock(nd), bar = fourfoldSeqBar(beat: c.beat, barBeats: c.barBeats)
        let walk = seqWalk ?? FourfoldSeqWalk(boxes: document.fourfoldSeqBoxesResolved, filled: document.fourfoldSeqFilled)
        if let j = seqJump, j.origin.bar == bar + 1, j.at(bar: bar + 1) != nil { return true }
        return walk.at(bar: bar + 1) != nil
    }
    /// A whole-document load is coming: the copy goes BEFORE the document does (a host save between the two would hold the new session with the old copy's scene laid over it).
    private func previewDiscardForLoad() { scenePreview = nil; scenePreviewFrom = nil; previewForSeq = false; scenePicker = false }
    /// The page is about to replace the document itself (a preset load): the copy comes back NOW, wherever the host is, so the load's undo step is what was there before the preview.
    func previewAbort(enabled: Bool = fourfoldScenesEnabled) {
        dispatchPrecondition(condition: .onQueue(.main))
        scenePicker = false
        guard enabled, let pv = scenePreview else { return }
        sceneSettle(enabled: enabled)
        sceneDo(sceneDirector.dropQueue(), enabled: enabled)
        if !pv.isRestored(document) {
            stageScene(nil, enabled: enabled)
            fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .restore, before: nil, fields: pv.fields))
            editDocument { $0 = pv.restored($0) }
            soloFollowsDocument()
            composeOwnChain()
        }
        previewEnded()
    }
    /// §2.2 / §2.4 — a tap on a slot (the page's, or anyone's).
    func sceneTap(_ slot: Int, enabled: Bool = fourfoldScenesEnabled) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled, !scenePaused, (0..<fourfoldSceneCount).contains(slot), document.fourfoldScenesResolved[slot] != nil else { return }   // §2.2: an empty slot does nothing
        sceneSettle(enabled: enabled)
        sceneDirector.tokensAfter(sceneLastToken)
        sceneDo(sceneDirector.tap(slot: slot, sw: seqRec != nil ? .bar : document.fourfoldSceneSwitchResolved, clock: sceneClock(kernelDiagnostics()), rev: sceneRev, run: sceneRun), enabled: enabled)   // v2 §1.8: armed, a tap lands on a bar line whatever NOW | BAR says
        tellScenes()                                               // FOURFOLD CONTROLLER §4.5: the instance's other window, if it has one
    }
    // MARK: SEQ v2 §1.8 — recording a take
    /// REC is armed: the take so far, the transport's run it is in (nil until the host is seen playing), and the last beat seen playing. Runtime only (D2): the sequence in the document is
    /// replaced ONCE, when the take ends — so it is replaced only by a finished take, and every scene load made during it stays an ordinary undo step.
    private struct SeqRec { var take = FourfoldSeqTake(); var run: UInt32? = nil; var lastBeat = 0.0; var changed = false }   // `changed`: a scene landed while armed, recorded or not
    private var seqRec: SeqRec?
    var seqRecArmed: Bool { seqRec != nil }
    /// REC: arm, or end the take.
    func seqRecToggle(enabled: Bool = fourfoldScenesEnabled) { if seqRec == nil { seqRecArm(enabled: enabled) } else { seqRecEnd(enabled: enabled) } }
    /// Arming alone changes nothing: the sequence stops running (its switch is not written), and the take starts on its first line (`recTick`) or with the first tapped scene.
    func seqRecArm(enabled: Bool = fourfoldScenesEnabled, seqEnabled: Bool = fourfoldSeqEnabled) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled, seqEnabled, seqRec == nil, !scenePaused, !scenePicker, scenePreview == nil else { return }   // D10: not in random mode, lock mode or Compact; never while a row is being given a scene
        sceneSettle(enabled: enabled)
        sceneDo(sceneDirector.dropSeqStage(), enabled: enabled)                                    // a row start standing ready is withdrawn: the sequence does not run while armed
        seqJump = nil; seqJumpEnd = false; seqHoldJump = nil
        seqHold = false                                                                            // review 2026-12-20: HOLD is released — it cannot be while armed, and it would pin the take's playback to row 1
        seqRec = SeqRec()
    }
    /// The take ends: REC again, the transport stopping, a loop or a seek (D11), random mode, lock mode or Compact (D10). With no tapped scene in it nothing changes (D14). Otherwise the sixteen rows
    /// are replaced by the take in one write — one undo step, which the page records when it next looks — and SEQ comes on, from row 1 on the next bar line if the host is playing.
    func seqRecEnd(enabled: Bool = fourfoldScenesEnabled, endBeat: Double? = nil) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard enabled, seqRec != nil else { seqRec = nil; return }
        sceneSettle(enabled: enabled)                                                              // a scene that has landed is in the take
        guard let r = seqRec else { return }
        seqRec = nil
        if sceneDirector.queuedIsRec { sceneDo(sceneDirector.dropQueue(), enabled: enabled) }      // armed and disarmed before the take's first line: nothing changes
        let nd = kernelDiagnostics(), c = sceneClock(nd)
        guard let boxes = r.take.written(bar: fourfoldSeqBar(beat: endBeat ?? c.beat, barBeats: c.barBeats)) else {
            // Nothing changes (D14, D11), and the sequence carries on. If no scene landed while armed and the walk is still in the row it had loaded, nothing loads either; otherwise, as after a pause,
            // the walk's row for the next bar line loads on it.
            let p = seqWalk?.at(bar: fourfoldSeqBar(beat: c.beat, barBeats: c.barBeats))
            let asItWas = !r.changed && p.map { seqDone == .box($0.box, startBar: $0.startBar) } ?? false
            if document.fourfoldSeqOnResolved, !asItWas, seqDone != .none { seqDone = .stale }
            return
        }
        var before = sceneStep(preset: false); before?.boxesOnly = true; before?.seqSwitch = document.fourfoldSeqOnResolved
        fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .take, before: before, fields: FourfoldSceneFields(document: document)))
        editDocument { $0.fourfoldSeqBoxes = boxes; $0.fourfoldSeqOn = true }
        let filled = document.fourfoldSeqFilled
        seqHandStart = true; seqHistoryStart = false; seqOffSeen = false; seqJump = nil; seqJumpEnd = false; seqHoldJump = nil; seqStoppedTap = !nd.effectivePlaying   // §1.6 applies: the take is heard back, and that first load is one undo step. Review 2026-12-20: ended by a stop, the scene sounding stands until play (no row's scene loads under a stopped host)
        seqWalk = nd.effectivePlaying ? FourfoldSeqWalk.turnedOn(boxes: boxes, filled: filled, beat: nd.beat, barBeats: c.barBeats) : nil
        seqBoxesSeen = boxes; seqFilledSeen = filled; seqRunSeen = sceneRun; seqWasRunning = nd.effectivePlaying
        seqDone = nd.effectivePlaying ? .stale : .none
    }
    /// Each tick while armed. A stop, a loop or a seek ends the take. Until it has started, the scene that is playing is asked to start again on the next bar line, as a row does (D12) — unless it
    /// has uncaptured edits or no scene is active: the take then waits for the first tapped scene, and REC never removes what is sounding (D13).
    private func recTick(_ nd: KernelDiag, clock c: FourfoldSceneDirector.Clock, enabled: Bool) {
        guard var r = seqRec else { return }
        guard nd.playing else {
            if r.run != nil { seqRecEnd(enabled: enabled, endBeat: r.lastBeat) }                    // it had been playing: the transport stopped. (Armed while stopped, it waits for play.)
            return
        }
        if let run = r.run, run != sceneRun { seqRecEnd(enabled: enabled, endBeat: r.lastBeat); return }
        r.run = sceneRun; r.lastBeat = c.beat; seqRec = r
        guard !r.take.started else { return }
        if sceneDirector.queuedIsRec {
            if sceneEditedNow { sceneDo(sceneDirector.dropQueue(), enabled: enabled) }              // edited before the line
            return
        }
        guard sceneDirector.queued == nil, !sceneEditedNow, let a = document.fourfoldActiveSceneResolved, document.fourfoldScenesResolved[a] != nil else { return }
        sceneDirector.tokensAfter(sceneLastToken)
        sceneDo(sceneDirector.recStart(slot: a, clock: c, rev: sceneRev, run: sceneRun), enabled: enabled)
    }
    /// A landing is being written down: while armed with the host playing, a tapped scene — and the take's own first line — goes into the take, on the bar its line is.
    private func recLanded(kind: FourfoldSceneDirector.Kind, slot: Int, landing: Double) {
        guard var r = seqRec, kind == .load || kind == .rec, slot >= 0, scenePreview == nil else { return }
        r.changed = true; seqRec = r
        let nd = kernelDiagnostics(), bb = sceneClock(nd).barBeats
        guard nd.playing, bb > 0 else { return }                                                   // §1.8: with the transport stopped (or in KEEP PLAYING's free run, which has no host bars) nothing records
        let bar = Int((landing / bb).rounded())
        if kind == .rec { r.take.begin(scene: slot, bar: bar) } else { r.take.landed(scene: slot, bar: bar) }
        seqRec = r
    }
    private func sceneDo(_ a: FourfoldSceneDirector.Action, enabled: Bool) {
        switch a {
        case .none: break
        case .clear: stageScene(nil, enabled: enabled)
        case .stage(var st):
            if st.startBeat == nil, document.fourfoldSeqOnResolved, !seqPaused, restartBarBeats > 0, let p = seqWalk?.at(bar: fourfoldSeqBar(beat: st.landingBeat, barBeats: restartBarBeats)) {
                st.startBeat = Double(p.startBar) * restartBarBeats                                    // Paul 2026-12-18: inside a box, a hand tap and a REVERT count from the box's first bar, not the host's 4-bar line
            }
            if seqRec != nil, st.kind == .load || st.kind == .rec, scenePreview == nil { st.startBeat = st.landingBeat; st.rowStart = true }   // v2 D3 / D12: armed, a scene starts as a row does — so the take plays back as it was heard
            stageScene(st, lockRevs: sceneChainLive.lockRevs, enabled: enabled)
        case .commit(let st):
            guard st.token > sceneCommitted, let p = scenePrepared[st.token] else { return }
            if st.kind == .load, let pv = scenePreview, pv.slot == nil {                         // review 2026-12-19: a real load made while the copy was on its way back — the copy comes back first, so the load's undo step is what was there before the preview
                fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .restore, before: nil, fields: pv.fields))
                fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .load, before: sceneLoadStep(from: pv.restored(document)), fields: p.fields))
                scenePreview = nil; previewForSeq = false
            } else if st.kind == .seq, seqHandStart || seqHistoryStart {                         // v2 §1.6 (D15): the first load after the sequence is started by hand is one undo step, as a hand tap is
                // Review 2026-12-20: with the picker's copy waiting for this row, "as it was" is the COPY — the preview is never in an undo step (§3.2), and the copy's uncaptured edits are what the step keeps.
                let was = scenePreview.map { $0.restored(document) }
                let edited = was.map { fourfoldSceneEdited(document: $0) } ?? sceneEditedNow, active = (was ?? document).fourfoldActiveSceneResolved
                let base = was ?? document
                let moves = active != p.slot || base.fourfoldSeqBaseResolved != p.fields.seqBase || base.fourfoldSeqBaseFromResolved != p.fields.seqBaseFrom   // review 2026-12-21: the same scene with the row's switches or its FROM lane is a change too
                if edited || (seqHandStart && moves) {                                 // started by an undo or a redo: a step only when edits would go with it
                    if let pv = scenePreview { fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .restore, before: nil, fields: pv.fields)) }
                    var before: FourfoldSceneStep? = sceneLoadStep(from: was); before?.seqSwitch = false
                    fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .load, before: before, fields: p.fields))
                } else { fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .seq, before: nil, fields: p.fields)) }
            } else if st.kind == .rec, sceneEditedNow {                                           // v2 D13's net: an edit made in the last instant before a take's first line went with it — that is one undo step, never a loss
                fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .load, before: sceneLoadStep(), fields: p.fields))
            } else {
                let preview = st.kind == .load && scenePreview?.slot != nil                      // ferry 2 §3.9: a load made in the picker is no undo step
                fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: preview ? .preview : st.kind, before: st.kind == .load && !preview ? sceneLoadStep() : nil, fields: p.fields))
            }
            if st.kind == .seq { seqHandStart = false; seqHistoryStart = false }
            recLanded(kind: st.kind, slot: st.slot, landing: st.landingBeat)
            commitScene(st.token)
            if st.kind == .seq { seqLiveBox = st.seqBox; seqRowCaughtUp(st.seqBox, landed: p.fields) } else if st.kind != .revert { seqLiveBox = nil }   // SEQ MODE §5.6: a REVERT returns to the row's own load; anything else is no row
            composeOwnChain()
            if st.kind == .restore { previewEnded() }
            if st.kind == .seq, let b = st.seqBox, let bar = st.seqStartBar {
                seqDone = .box(b, startBar: bar)
                if let j = seqJump, j.origin.box == b, j.origin.bar == bar { seqWalk = j; seqJump = nil; seqJumpEnd = false; seqHoldJump = nil }   // review 2026-12-19: the jump has landed — the walk is its from now, whatever the clock still reads
                else if let h = seqHoldJump, h.origin.box == b, h.origin.bar == bar { seqWalk = h; seqHoldJump = nil }   // v2 §1.3: HOLD's
                if previewForSeq { scenePreview = nil; previewForSeq = false }                   // the sequence's box is in: the picker's copy is not needed any more
            }
        case .applyNow(let slot):                                                              // stopped: a tap, or a queue the transport stopped under, loads at once
            if slot == FourfoldSceneDirector.restoreSlot {                                        // ferry 2 §3.6: the kept copy, back at once
                guard let pv = scenePreview else { return }
                stageScene(nil, enabled: enabled)
                fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: .restore, before: nil, fields: pv.fields))
                editDocument { $0 = pv.restored($0) }
                soloFollowsDocument()
                composeOwnChain()
                previewEnded()
                return
            }
            guard let slotFields = document.fourfoldScenesResolved[slot] else { return }
            let preview = scenePreview?.slot != nil
            if !preview { seqStoppedTap = true }
            seqLiveBox = nil
            stageScene(nil, enabled: enabled)
            let composed = preview ? previewComposed(slot) : nil, fields = composed?.fields ?? slotFields, active = composed?.active ?? slot   // §6.2: a FROM's preview, stopped
            fourfoldSceneLog(&sceneLog, add: FourfoldSceneLanding(kind: preview ? .preview : .load, before: preview ? nil : sceneLoadStep(), fields: fields))
            editDocument { fields.apply(to: &$0); $0.fourfoldActiveScene = active }
            soloFollowsDocument()
            composeOwnChain()
        }
    }
    /// The chain the page composes in `publish()`, from the document as it now is — so a landing sounds right from the next snapshot on, page or no page (it publishes the same one when it catches up).
    private func chainInput() -> FourfoldCompose.Input {
        FourfoldCompose.Input(lines: outKeysHeld.isEmpty ? document.euclideousLinesResolved : outKeysRenderDoc(document, held: outKeysHeld).euclideousLinesResolved, riff: document.euclideousRiffResolved, riffs: document.riffsResolved, activeRiff: document.activeRiffResolved,
                              soloMask: sceneChainLive.solo, locks: document.euclideousLocksResolved, lockRevs: sceneChainLive.lockRevs, partSoloMask: sceneChainLive.partSolo)
    }
    private func composeOwnChain() {
        let chain = FourfoldCompose.chain(chainInput())
        buildEphemeralMachines = [(id: FourfoldCompose.machineID, machine: chain, transpose: 0)]
        stagingRenderScene = FourfoldCompose.scene(chain: chain)
        scheduleRebuild()
    }
    /// SOUND FOLLOWS THE DOCUMENT (2026-12-19, Paul: a restored AUM session played the new instance's default lanes until the window was opened). The lanes reach the render thread in the chain, and only the page
    /// composed it — so a document that arrived by any other road (a host session, a preset from the host's menu, a host parameter) was not heard until the page next ran: with the window closed, never.
    /// Every such road now ends here. `replaced`: the whole document is new, so the latched solo is the new document's (nothing is under a finger in a document the page has not shown yet) — in the chain
    /// and in the two live words, the PART word first as in `publishSoloLive`. The page composes the same chain when it catches up.
    /// Review 2026-12-19: a replaced document also (a) moves all four lock revisions, so a snap the render thread landed in the OLD document is not kept over the new one (`Router.planLocks` releases it on a
    /// revision that differs), and (b) drops the pending rolls and hold overrides, which name lanes of the old document. NOT carried here, still the page's alone: free-run (WHEN THE HOST STOPS) and its halt
    /// at a host stop — see `Docs/pending-tasks.md`.
    private func composeOffPage(replaced: Bool) {
        if replaced {
            documentsReplaced &+= 1
            let solo = euclideousSoloEffective(latched: document.euclideousSoloMaskResolved, held: 0), part = euclideousPartSoloEffective(latched: document.euclideousPartSoloMaskResolved, held: 0)
            sceneChainLive.solo = solo; sceneChainLive.partSolo = part
            soloWordsWithSnapshot = nil; soloHeldLive = (0, 0); kernel.setEuclideousSoloHeldLive(lane: 0, part: 0)   // (review of 2026-12-31: a pair of words still waiting for the OLD document's snapshot must not be written over these; and no finger holds a solo in a document the page has not shown)
            kernel.setEuclideousPartSoloLive(part); kernel.setEuclideousSoloLive(solo)
            for lane in 0..<4 { sceneChainLive.lockRevs = EuclideousLockLive.bumped(sceneChainLive.lockRevs, lane: lane) }
            lockRevsMovedOffPage = true
            kernel.setEuclideousPendingRolls(EuclideousPendingRollSlots()); kernel.setEuclideousHoldOverrides(EuclideousPendingRollSlots())
            letGoOfHeldFingers()   // LOADED LANES PLAY (2026-12-24): what a finger held was the old document's cell, pad or column — kept, it could leave most of the new one's lanes silent, through any stop and start
        }
        composeOwnChain()
    }
    /// OUT GRID (2026-12-24): how many whole documents have arrived this way (`OutGridLive.tookUp`). The page's resync sees only that the document differs from what it shows, and a host parameter does that too. Main thread.
    private(set) var documentsReplaced = 0
    private var sceneTimer: DispatchSourceTimer?
    /// For a host that ticks `sceneClockTick` itself (the harness's `--seq` checks): the audio unit's own clock stops.
    func stopSceneClock() { sceneTimer?.cancel(); sceneTimer = nil; sceneClockManual = true }
    private var sceneClockManual = false
    var sceneLandedBeatNow: Double { kernel.sceneLandedBeat() }
    private func startSceneClock() {
        guard fourfoldScenesEnabled, sceneTimer == nil, !sceneClockManual else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + 0.1, repeating: 1.0 / 30, leeway: .milliseconds(4))
        t.setEventHandler { [weak self] in if let self { self.sceneClockTick(); FourfoldEmitterDesk.shared.tick(self) } }      // (…and EMITTER TOGGLES §3.7: a cue lands, window open or not)
        t.resume()
        sceneTimer = t
    }

    private func scheduleRebuild() {
        sceneRev &+= 1; kernel.setSceneLive(held: sceneHeld, rev: sceneRev)
        tellScenes(edit: true)
        if rebuildPending { return }
        rebuildPending = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.rebuildPending = false
            self.publishNow()
        }
    }
    /// OUT GRID amendment 1 (revised 2026-12-30) §3.5, "in the same write and the same buffer". A solo of the OUTPUTS reaches the engine in a snapshot; a solo of the HALVES in a live word, which is heard a buffer or two
    /// sooner. When an output's S lights and puts the halves' out, the word that lets the halves go must not get there before the snapshot that solos the output, or for those buffers nothing is soloed and everything sounds.
    /// So that word waits here and is set as the snapshot is published: in between, both solos hold (only where they cross is heard), never neither. The other way round (a half's S lights, the outputs' go out) the word
    /// is first by itself, which is the right order. A word set directly in the meantime is newer and drops this one. Main thread.
    private var soloWordsWithSnapshot: (lane: UInt8, part: UInt8)? = nil
    func setSoloLiveWithNextSnapshot(lane: UInt8, part: UInt8) {
        dispatchPrecondition(condition: .onQueue(.main))
        soloWordsWithSnapshot = (lane, part); scheduleRebuild()
    }
    private func publishNow() {
        snapshotGeneration &+= 1
        let doc = renderDoc()
        store.publish(SnapshotBuilder.build(from: doc, generation: snapshotGeneration, hues: snapHues(doc), restartBarBeats: restartBarBeats,
                                            sceneToken: sceneCommitted, sceneStartBeat: sceneStart.beat, sceneStartToken: sceneStart.token, sceneChords: sceneStart.chords, documentLoad: documentsReplaced))
        if let w = soloWordsWithSnapshot { soloWordsWithSnapshot = nil; kernel.setEuclideousPartSoloLive(w.part); kernel.setEuclideousSoloLive(w.lane) }
        #if DEBUG
        kernel.renderTimes.ready(snapshotGeneration); timeHeard?()
        #endif
    }
    /// FOR THE NO-PAGE TEST HOST ONLY: its checks run inside ONE main-queue block, where the rebuild queued above never gets its turn — so an edit made there is never heard (only a scene
    /// landing is, which reaches the render thread as a prepared stage). A check that must HEAR a document edit publishes it itself.
    /// (Review 2026-12-21: the lanes reach the render thread in the composed chain, which the page composes after a hand edit — so the chain is composed here first, or a plain document edit of a lane is published unheard.)
    func publishNowForTests() { dispatchPrecondition(condition: .onQueue(.main)); composeOwnChain(); publishNow() }
    // The display hue (packed RGB) per machineID — so the render can tag emitted notes with their cell's machine (the
    // reel piano roll paints each note its machine). Same resolution the UI uses: an ephemeral override, else the
    // canonical palette hex, else a neutral grey. (Paul 2026-08-19)
    private func snapHues(_ doc: PluginState) -> [String: UInt32] {
        var m: [String: UInt32] = [:]
        for c in doc.machines {
            m[c.machineID] = machineHueOverride[c.machineID] ?? machineIDs.firstIndex(of: c.machineID).map { machineHexes[$0] } ?? 0x808080
        }
        return m
    }

    // MARK: - Nine MIDI outputs — the load-bearing line (§7b/§8). AUM shows these as nine sources.
    // THE NINE PORTS (Paul 2026-10-26): All (cable 0) carries every stream, told apart by channel; then one port per lane per LAYER —
    // Riff A, Notes A, Riff B, Notes B … Notes D (cables 1–8). A note's port is fixed by its lane and layer; there is nothing to route.
    // Static; serves single-cable and multi-out hosts simultaneously. Labels as Paul named them (AUM prepends the plugin name).
    public override var midiOutputNames: [String] { FourfoldPorts.names }

    /// IDENTITY — keep in step with `Fourfold/AU/Info.plist` (type / subtype / manufacturer) and `project.yml` (bundle ids); the Mini's are in `Fourfold/MiniAU/Info.plist` (FOURFOLD MINI §1.3: its own subtype). The standalone app never registers this description (it builds the AU directly); it only needs to be well-formed.
    /// `Frfd` / `PBrt` ("Paul Barrett") is a one-way door once anyone has saved an AUM session (plan: "Decisions").
    /// The manufacturer code was `OutM` (Outlier MIDI) until 2026-11-19 and `MSPK` before that; Paul changed it to `PBrt` and reinstalled fresh while no real session existed.
    static let componentDescription = AudioComponentDescription(componentType: kAudioUnitType_MIDIProcessor,
                                                                componentSubType: fourCC(FourfoldProduct.current.audioUnitSubtype), componentManufacturer: fourCC("PBrt"),
                                                                componentFlags: 0, componentFlagsMask: 0)
    private static func fourCC(_ s: String) -> FourCharCode { s.utf8.prefix(4).reduce(0) { ($0 << 8) | FourCharCode($1) } }

    public override init(componentDescription: AudioComponentDescription,
                         options: AudioComponentInstantiationOptions = []) throws {
        var initDoc = PluginState.makeInit()   // ONE build (Paul 2026-09-11): reuse it for both the document and the initial snapshot (was two makeInit calls at instantiation)
        initDoc.normalizeSourcesAtLoad()        // INPUTS + HARMONY §1.3: (not inside `makeInit` — the factory presets build on it and replace the lanes)
        initDoc.normalizeKitFollowsAtLoad()    // KIT CARD V2 §1.3: default-follow vs custom per lane
        initDoc.normalizeHocketAtLoad()        // HOCKET RETIRED (2026-11-17): no production document hockets
        initDoc.normalizeRiffSourcesAtLoad()   // RIFF SOURCE ferry (2026-11-22, §8.2): clean any self/loop riff-source to OWN
        initDoc.normalizeEuclidFromAtLoad()    // EUCLID FROM ferry (2026-11-22, §3.2): clean any self/loop FROM to none
        initDoc.normalizeGridChanceAtLoad()    // GRID CHANCE (2026-11-22, §1.2): keep one axis per grid
        initDoc.stampNewSessionGates()         // GATE ABS | REL AND OFF §1.4: a fresh instance is a NEW session (a restored one replaces this document whole)
        fourfoldFitNewSession(&initDoc)        // FOURFOLD MINIS §9.4: Mini Drums starts in DRUM
        document = initDoc
        hostSave = FourfoldLocked((doc: initDoc, hold: nil))   // HOST SAVE RACE: the seed (no pending BUILD fields yet, so this IS `encodeDocument`)
        store = SnapshotStore(initial: SnapshotBuilder.build(from: initDoc, generation: 1))
        try super.init(componentDescription: componentDescription, options: options)

        // aumi units still require audio busses; a silent stereo pair is conventional.
        let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)!
        let inBus = try AUAudioUnitBus(format: format)
        let outBus = try AUAudioUnitBus(format: format)
        _inputBusses = AUAudioUnitBusArray(audioUnit: self, busType: .input, busses: [inBus])
        _outputBusses = AUAudioUnitBusArray(audioUnit: self, busType: .output, busses: [outBus])

        if FourfoldProduct.current.isMini { untouchedDocument = encodeDocument }   // FOURFOLD MINI §2.6

        _parameterTree = Self.buildParameterTree(paramDefs)   // HOST PARAMETERS (slice 2): the 70-param tree from the pure table
        wireParameterTree()
        refreshParamCache()                                   // seed the off-main-safe read cache from the fresh document
        // SOUND FOLLOWS THE DOCUMENT (2026-12-19): a new instance whose window is never opened sounds its document too. On main (this initialiser may run on any thread); skipped when a restore or the page has composed by then.
        DispatchQueue.main.async { [weak self] in
            guard let self, self.buildEphemeralMachines.isEmpty else { return }
            self.composeOffPage(replaced: true)
        }
    }

    public override var inputBusses: AUAudioUnitBusArray { _inputBusses }
    public override var outputBusses: AUAudioUnitBusArray { _outputBusses }
    /// Fourfold exposes host parameters again (RATIFIED 2026-11-16; the 8x8-born set — Step Rate, Swing, transposes, macros — was removed 2026-11-09 and this is the replacement). The live tree is built above from the pure
    /// `fourfoldParams()` table (Key Root/Scale · per-lane · per-output · the HEADER v2 masters at addresses 2/3). Invariants that keep it safe: `implementorValueProvider` must never wait on the main thread (the 2026-10-11
    /// deadlock between an off-main provider and a main-thread `AUParameter.setValue` SIGKILLed the extension — it reads a lock-protected cache, kept current from main), and a host write marshals onto main before it touches the document (invariant 1).
    public override var parameterTree: AUParameterTree? {
        get { _parameterTree }
        set { /* immutable in this unit */ }
    }

    // MARK: - HOST PARAMETERS (slice 2): the tree build + the deadlock-safe observer/provider + the document↔tree sync (driven by the pure `fourfoldParams()` table)

    /// The lock-protected address→value cache the parameter PROVIDER reads — safe from ANY thread, never blocks (the fix for the 2026-10-11 off-main-provider-waiting-on-main deadlock). Kept current from main (`refreshParamCache` / `syncParameterTreeToDocument`).
    /// HOST SAVE RACE (2026-12-13): one value behind a lock, readable and writable from any thread, never blocking for longer than a copy.
    private final class FourfoldLocked<T> {
        private let lock = NSLock()
        private var value: T
        init(_ v: T) { value = v }
        func get() -> T { lock.lock(); defer { lock.unlock() }; return value }
        func set(_ v: T) { lock.lock(); value = v; lock.unlock() }
    }
    private final class FourfoldParamCache {
        private let lock = NSLock()
        private var values: [AUParameterAddress: AUValue] = [:]
        func set(_ a: AUParameterAddress, _ v: AUValue) { lock.lock(); values[a] = v; lock.unlock() }
        func get(_ a: AUParameterAddress) -> AUValue { lock.lock(); defer { lock.unlock() }; return values[a] ?? 0 }
    }

    /// Build the flat tree from the pure table (the host sorts alphabetically by name — the names already block cleanly). Every param is discrete (stepped / boolean / indexed); none ramps (they set document fields, not a smooth audio value).
    private static func buildParameterTree(_ defs: [FourfoldParamDef]) -> AUParameterTree {
        let children: [AUParameterNode] = defs.map { d in
            let strings: [String]? = { if case .indexed(let s) = d.kind { return s }; return nil }()
            let unit: AudioUnitParameterUnit = strings != nil ? .indexed : (d.kind == .boolean ? .boolean : .generic)
            let p = AUParameterTree.createParameter(withIdentifier: "p\(d.address)", name: d.name, address: AUParameterAddress(d.address),
                                                    min: AUValue(d.min), max: AUValue(d.max), unit: unit, unitName: nil,
                                                    flags: [.flag_IsReadable, .flag_IsWritable], valueStrings: strings, dependentParameters: nil)
            p.value = AUValue(d.def)
            return p
        }
        return AUParameterTree.createTree(withChildren: children)
    }

    private func wireParameterTree() {
        _parameterTree.implementorValueObserver = { [weak self] param, value in
            guard let self, value.isFinite else { return }   // HOST VALUE GUARD (2026-12-13): a NaN / ∞ write is dropped whole — never cached, never applied
            self.paramCache.set(param.address, value)   // update the read cache first, from whatever thread the host called on — lock-protected, no document touch, never blocks
            // this write came from OUR OWN document→tree push — don't re-apply it (loop guard). Our push sets `param.value` on main, so its callbacks run on main; an
            // off-main write is always the host's, and the main-only flag is never read off main (HOST SAVE RACE, 2026-12-13: it used to be — a data race).
            if Thread.isMainThread, self.pushingToTree { return }
            if Thread.isMainThread { self.applyParamValue(param.address, value) }
            else { DispatchQueue.main.async { self.applyParamValue(param.address, value) } }   // invariant 1: a host write marshals onto main before it touches the document
        }
        _parameterTree.implementorValueProvider = { [weak self] param in self?.paramCache.get(param.address) ?? 0 }
        _parameterTree.implementorStringFromValueCallback = { [weak self] param, valuePtr in
            guard let self, let def = self.paramByAddress[UInt64(param.address)], case .indexed(let s) = def.kind else { return "" }
            let raw = valuePtr?.pointee ?? param.value
            guard raw.isFinite else { return "" }   // HOST VALUE GUARD (2026-12-13): `Int(NaN)` / `Int(∞)` trap in Release
            let i = Int(max(0, min(Float(s.count - 1), raw.rounded())))   // clamp BEFORE the conversion
            return s.indices.contains(i) ? s[i] : ""
        }
    }
    /// Run `work` on the main thread — inline if already there, else async. HOST ENTRY POINTS (fullState / currentPreset
    /// setters, and future preset writers) are invoked on a BACKGROUND XPC queue, but the document and the parameter tree are
    /// main-thread-only — applying off-main fires a `dispatchPrecondition` SIGTRAP (the 2026-11-20 instantiation crash). Async,
    /// never sync: a host writer/value-provider must not block on main (the 2026-10-11 deadlock).
    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread { work() } else { DispatchQueue.main.async(execute: work) }
    }
    /// SYNCHRONOUS main-thread marshal for a throwing host call that needs its result back (saveUserPreset). Unlike `onMain` it
    /// blocks until the work runs on main and rethrows its error. Safe here: these are host preset-menu actions, never the render
    /// thread or the parameter value provider (the "never wait on main" rule, the 2026-10-11 deadlock, applies only to those).
    private func onMainSync<T>(_ work: () throws -> T) rethrows -> T {
        Thread.isMainThread ? try work() : try DispatchQueue.main.sync(execute: work)
    }
    /// MAIN THREAD: a host (or in-app) wrote a parameter — apply it to the document through the pure table's setter (Hits/Steps/Offset route through `euclideousSliderCommit`). `editDocument` republishes + refreshes the cache.
    private func applyParamValue(_ address: AUParameterAddress, _ value: AUValue) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let def = paramByAddress[UInt64(address)] else { return }
        guard AUValue(def.get(document)) != value else { return }   // LOADED LANES PLAY (2026-12-24): the value it already has is no edit — a host writing its saved values back after `fullState` rounded gates, redrew hand-drawn patterns and pinned defaults
        let was = chainInput()
        editDocument { def.set(&$0, Float(value)) }
        let now = chainInput()
        guard now != was else { return }   // not a chain field (Key, a mute, a CC …) or no change: the snapshot `editDocument` scheduled carries it — nothing to compose (review 2026-12-19)
        // LANE LOCK 6.4 (review 2026-12-19): a LOCKED lane whose line the host changed gets its revision moved, as the page's `setEuclideousLines` does — without it the first write was heard until the next
        // lock line and every later one was not (the landed snap is released only by a revision that differs).
        for lane in 0..<min(4, was.lines.count, now.lines.count, now.locks.count) where was.lines[lane] != now.lines[lane] && now.locks[lane].isLocked {
            sceneChainLive.lockRevs = EuclideousLockLive.bumped(sceneChainLive.lockRevs, lane: lane); lockRevsMovedOffPage = true
        }
        composeOffPage(replaced: false)   // SOUND FOLLOWS THE DOCUMENT: a lane parameter the host automates (Play, Hits, Steps …) is heard with the window closed
    }
    /// MAIN THREAD: refresh the off-main-safe read cache from the current document (cache ONLY — no `param.value` write, so the observer never fires). Called from `editDocument`, so a page edit, a param edit and the init all keep the host's reads current.
    private func refreshParamCache() {
        for d in paramDefs { paramCache.set(AUParameterAddress(d.address), AUValue(d.get(document))) }
    }
    /// MAIN THREAD: push the whole document into the parameter tree (the host sees a wholesale change — a preset / session load). `pushingToTree` makes the resulting observer callbacks update only the cache, never re-apply.
    func syncParameterTreeToDocument() {
        dispatchPrecondition(condition: .onQueue(.main))
        pushingToTree = true
        for d in paramDefs {
            let v = AUValue(d.get(document))
            paramCache.set(AUParameterAddress(d.address), v)
            _parameterTree.parameter(withAddress: AUParameterAddress(d.address))?.value = v
        }
        pushingToTree = false
    }

    /// Load a factory scene (Docs/factory-scenes.md) — same replace-and-resync path as a test session.


    // MARK: - PRESETS v1 (§3): whole-document named files (PresetStore), surfaced through BOTH our in-plugin
    // browser AND the standard AUv3 user-preset API (so AUM et al. list them in their own preset menu). One
    // store (PresetStore), two front doors. Distinct from `fullState` (that stays the host's session autosave).
    private var currentPresetName = ""
    /// The host's current preset. HOST SAVE RACE (2026-12-13): the host reads `currentPreset` on its own thread while main replaces it — a strong reference read
    /// during another thread's swap-and-release can be a use-after-free — so it lives behind a lock.
    private let currentPresetBox = FourfoldLocked<AUAudioUnitPreset?>(nil)
    private var _currentPreset: AUAudioUnitPreset? {
        get { currentPresetBox.get() }
        set { currentPresetBox.set(newValue) }
    }
    func uiCurrentPreset() -> String { currentPresetName }
    func listPresets() -> [String] { PresetStore.list() }

    // §3 FACTORY presets (READ-ONLY): the 20 EUCLIDEOUS presets (Paul 2026-10-11 — see EuclideousPresets.swift's
    // own header comment). SUPERSEDES the prior DEFAULT/curriculum list (INIT/ARC/THE LADDER/TIDE/FORGE/CHIME/
    // SPARK/DELAYS + SceneFactory's 16 scenes) entirely, per Paul's explicit "remove any existing presets" —
    // confirmed via AskUserQuestion as the whole-plugin factory list, not just a Euclideous-scoped addition.
    // Code-defined builders, not files — so no save/overwrite/delete. Numbered non-negative for the host API.
    static let factoryPresetBuilders: [(name: String, make: () -> PluginState)] = EuclideousPresets.listed()   // the 22, then THE 41 CONTROL-FAMILY PRESETS (2026-12-14) — append only: the index is the host's preset number. FOURFOLD MINI §2.5: without DRUM, the 50 MELODIC ones, under the same numbers
    func factoryPresetNames() -> [String] { Self.factoryPresetBuilders.map { $0.name } }
    /// Apply a factory preset's document — one undoable step + voice flush (from a builder, not a file). No KVO.
    private func applyFactoryDocument(named name: String) {
        guard let fp = Self.factoryPresetBuilders.first(where: { $0.name == name }) else { return }
        replaceDocumentKeepingRig(with: fp.make())
        currentPresetName = name
    }
    /// The wholesale replace a preset load makes (factory / NEW), keeping the user's RIG settings (§6.2 below) — one undoable step + voice flush.
    private func replaceDocumentKeepingRig(with fresh: PluginState, kitFollows: Bool = false) {
        kernel.flushVoices()
        // FOURFOLD SETTINGS (2026-10-15 ferry §6.2): "loading a factory preset keeps the current LISTEN ON,
        // ALL-NOTES-OFF, CHANNELS and WHEN THE HOST STOPS: they describe the user's rig, not the music."
        // Captured from the OUTGOING document before the wholesale replace, reapplied after — inside the SAME
        // editDocument call, so this stays "one undoable step" exactly like the replace already was (§6.3:
        // no undo steps for these 4 either way). DISCLOSED SCOPE CALL: §6.2's literal text names only "a
        // factory preset" — `applyPresetDocument` below (user presets) gets the identical treatment too,
        // since the stated reason ("they describe the user's rig, not the music") applies equally to either
        // source, and nothing in the ferry suggests the asymmetry is deliberate.
        let keepMidiInMask = document.euclideousMidiInChannelMask
        let keepIgnoreAllNotesOff = document.ignoreAllNotesOff
        let keepBusChannels = document.busChannels
        let keepHostStop = document.euclideousHostStopBehavior
        let keepClashPolicy = document.euclideousClashPolicy   // SOURCES STACK ferry (2026-10-26): a rig setting, kept across a preset load (§1.6)
        let keepFxCounts = document.euclideousFxCounts   // RATCH tab ferry (2026-10-28): rig setting, kept across a preset load (§7.3)
        let keepCanonEntry = document.euclideousCanonEntry   // CHORD CANON ferry (2026-10-31): rig setting, kept across a preset load
        let keepSameNoteGuard = document.euclideousSameNoteGuard   // SAME-NOTE GAP GUARD (2026-10-31): rig setting, kept across a preset load
        let keepMinNote = document.minNoteMs   // GATE TAB §5.3 (decision 7): MIN NOTE is a settings-page value, kept across a preset load
        let keepReelView = document.reelView   // REEL PAGE §1.2: how the reel page was left; the tape it is about goes on
        previewDiscardForLoad()
        editDocument {
            $0 = fresh; $0.migrateLegacyRoutingIfNeeded()   // migrate is a no-op for v4 builders
            $0.normalizeSourcesAtLoad()                           // INPUTS + HARMONY §1.3: a factory preset opens with its lanes' own sources, the switches true
            if kitFollows { $0.normalizeKitFollowsAtLoad() }      // NEW: exactly the fresh instance's document (init runs this too)
            $0.normalizeHocketAtLoad()                           // HOCKET RETIRED (2026-11-17)
            $0.normalizeRiffSourcesAtLoad()                      // RIFF SOURCE ferry (2026-11-22, §8.2)
            $0.normalizeEuclidFromAtLoad()                       // EUCLID FROM ferry (2026-11-22, §3.2)
            $0.normalizeGridChanceAtLoad()                       // GRID CHANCE (2026-11-22, §1.2)
            if kitFollows { $0.stampNewSessionGates() }           // GATE ABS | REL AND OFF §1.4: NEW only — a factory preset stays AS SAVED
            if kitFollows { fourfoldFitNewSession(&$0) }          // FOURFOLD MINIS §9.4: a NEW in Mini Drums starts in DRUM (nothing in Fourfold)
            fourfoldTakeIn(&$0)                                  // FOURFOLD MINIS §8.3, §9.3 (nothing in Fourfold)
            $0.euclideousMidiInChannelMask = keepMidiInMask
            $0.ignoreAllNotesOff = keepIgnoreAllNotesOff
            $0.busChannels = keepBusChannels
            $0.euclideousHostStopBehavior = keepHostStop
            $0.euclideousClashPolicy = keepClashPolicy
            $0.euclideousFxCounts = keepFxCounts
            $0.euclideousCanonEntry = keepCanonEntry
            $0.euclideousSameNoteGuard = keepSameNoteGuard
            $0.minNoteMs = keepMinNote
            $0.reelView = keepReelView
        }
        clearPendingBuild()   // K2: the new doc carries its own BUILD state — drop the outgoing session's stale pending
        composeOffPage(replaced: true)   // SOUND FOLLOWS THE DOCUMENT: a preset from the host's own menu sounds with the window closed (this republishes)
        syncParameterTreeToDocument()   // HOST PARAMETERS (slice 2): a wholesale load → the host sees the new values
    }
    /// PRESET NEW (Paul 2026-12-13): the browser's NEW row — the empty starting session a fresh instance opens with (`PluginState.makeInit()`,
    /// normalised as `init` does), loaded like a factory preset: one undoable step, the rig settings kept. Not a host factory preset (the
    /// host's numbered list is unchanged); the host's current-preset selection is cleared.
    func loadNewSession() {
        dispatchPrecondition(condition: .onQueue(.main))
        replaceDocumentKeepingRig(with: PluginState.makeInit(), kitFollows: true)
        currentPresetName = ""
        willChangeValue(forKey: "currentPreset"); _currentPreset = nil; didChangeValue(forKey: "currentPreset")
    }
    /// FOR THE NO-PAGE TEST HOST ONLY (FOURFOLD MINI §9 test 1): any roster preset, listed in this product or not, loaded exactly as a listed one is — the golden run plays all 63 through the Mini's build too.
    func loadRosterPresetForTests(named name: String) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard let fp = EuclideousPresets.roster.first(where: { $0.name == name }) else { return }
        replaceDocumentKeepingRig(with: fp.make())
        currentPresetName = name
    }
    /// The fresh-instance default document (`PluginState.makeInit()`); the harness's "(default)" golden entry loads it.
    func resetToFreshInit() {
        dispatchPrecondition(condition: .onQueue(.main))
        kernel.flushVoices()
        previewDiscardForLoad()
        editDocument { $0 = PluginState.makeInit() }
        clearPendingBuild()
        currentPresetName = ""
        composeOffPage(replaced: true)   // SOUND FOLLOWS THE DOCUMENT (this republishes)
        syncParameterTreeToDocument()   // HOST PARAMETERS (slice 2)
    }
    /// LOAD a factory preset (our browser). Applies it AND updates the host's current-preset selection.
    func loadFactoryPreset(named name: String) {
        dispatchPrecondition(condition: .onQueue(.main))
        applyFactoryDocument(named: name)
        let p = AUAudioUnitPreset(); p.name = name
        p.number = EuclideousPresets.number(of: name) ?? 0   // factory ⇒ non-negative
        willChangeValue(forKey: "currentPreset"); _currentPreset = p; didChangeValue(forKey: "currentPreset")
    }

    /// The document the host would persist right now — == what `fullState` encodes. BOTH the host session (`fullState`)
    /// AND user presets (`savePreset` → `documentToSave`) go through `encodeDocument`, so a preset carries the BUILD
    /// workspace too (K1, 2026-08-30: was `{ document }`, the RAW doc, so a "Save as preset" dropped the unassigned
    /// part / deployed scenes / rooms PLAY GRID — the exact fields the session path was engineered to preserve).
    private var documentToSave: PluginState { encodeDocument }
    /// `document` with BUILD's session-side pending fields folded in — the single source of what gets persisted.
    /// Falls back to the DECODED document's own fields when a `pending*` is nil (a load→save with the BUILD editor
    /// never opened leaves pending nil; consume* nils document.* once BUILD is visited, so the fallback engages only
    /// in the correct pre-consume window).
    private var encodeDocument: PluginState {
        var d = scenePreview?.restored(document) ?? document                                         // SEQ ferry 2 §3.8: during a preview a save holds the kept copy, never the previewed scene
        d.buildUnassigned = pendingBuildUnassigned ?? document.buildUnassigned
        d.buildScenes = pendingBuildScenes ?? document.buildScenes
        d.buildScenesActive = pendingBuildScenesActive ?? document.buildScenesActive
        d.buildPlayGrid = pendingBuildPlayGrid ?? document.buildPlayGrid
        d.partAuto = pendingPartAuto ?? document.partAuto
        return d
    }
    /// BUG HUNT 2026-12-12: exactly the document `fullState` would encode, as a value — so a saver can ask "did anything change?" with a struct
    /// compare instead of JSON-encoding the whole document every few seconds.
    var savedDocumentValue: PluginState { encodeDocument }
    /// Apply a preset's document — ONE undoable step (§3), voices closed via the transition machinery. No host
    /// notification (the caller owns that): used by both our LOAD and the host's `currentPreset` setter.
    private func applyPresetDocument(named name: String) {
        guard let doc = PresetStore.load(name) else { return }
        kernel.flushVoices()                 // a session act — no arm ceremony
        // FOURFOLD SETTINGS (2026-10-15 ferry §6.2) — same 4-field preservation as applyFactoryDocument above
        // (its own comment explains the disclosed scope call extending this to user presets too).
        let keepMidiInMask = document.euclideousMidiInChannelMask
        let keepIgnoreAllNotesOff = document.ignoreAllNotesOff
        let keepBusChannels = document.busChannels
        let keepHostStop = document.euclideousHostStopBehavior
        let keepClashPolicy = document.euclideousClashPolicy   // SOURCES STACK ferry (2026-10-26): rig setting (§1.6)
        let keepFxCounts = document.euclideousFxCounts   // RATCH tab ferry (2026-10-28): rig setting (§7.3)
        let keepCanonEntry = document.euclideousCanonEntry   // CHORD CANON ferry (2026-10-31): rig setting
        let keepSameNoteGuard = document.euclideousSameNoteGuard   // SAME-NOTE GAP GUARD (2026-10-31): rig setting
        let keepMinNote = document.minNoteMs   // GATE TAB §5.3
        let keepReelView = document.reelView   // REEL PAGE §1.2
        previewDiscardForLoad()
        editDocument {                       // one undoable step
            $0 = doc
            $0.euclideousMidiInChannelMask = keepMidiInMask
            $0.ignoreAllNotesOff = keepIgnoreAllNotesOff
            $0.busChannels = keepBusChannels
            $0.euclideousHostStopBehavior = keepHostStop
            $0.euclideousClashPolicy = keepClashPolicy
            $0.euclideousFxCounts = keepFxCounts
            $0.euclideousCanonEntry = keepCanonEntry
            $0.euclideousSameNoteGuard = keepSameNoteGuard
            $0.minNoteMs = keepMinNote
            $0.reelView = keepReelView
            fourfoldTakeIn(&$0)              // FOURFOLD MINIS §8.3, §9.3 (nothing in Fourfold)
        }
        clearPendingBuild()                  // K2: drop the outgoing session's stale BUILD pending (the preset carries its own)
        currentPresetName = PresetStore.sanitize(name)
        composeOffPage(replaced: true)       // SOUND FOLLOWS THE DOCUMENT (this republishes)
        syncParameterTreeToDocument()        // HOST PARAMETERS (slice 2): a wholesale load → push the new values into the tree so the host sees them
    }
    private func presetNumber(for name: String) -> Int {
        (PresetStore.list().firstIndex(of: name).map { -($0 + 1) }) ?? -1   // user presets use negative numbers
    }
    private func makeCurrent(named name: String) {                 // update the host-visible current preset + KVO
        let s = PresetStore.sanitize(name)
        let p = AUAudioUnitPreset(); p.name = s; p.number = presetNumber(for: s)
        willChangeValue(forKey: "currentPreset"); _currentPreset = p; didChangeValue(forKey: "currentPreset")
    }
    private func userPresetsChanged() { willChangeValue(forKey: "userPresets"); didChangeValue(forKey: "userPresets") }

    /// SAVE AS (our browser + the host's saveUserPreset both land here). Returns false on a write failure.
    @discardableResult func savePreset(named name: String) -> Bool {
        dispatchPrecondition(condition: .onQueue(.main))
        let ok = PresetStore.save(documentToSave, as: name)
        if ok { currentPresetName = PresetStore.sanitize(name); userPresetsChanged(); makeCurrent(named: name) }
        return ok
    }
    /// LOAD (our browser). Applies the document AND updates the host's current-preset selection.
    func loadPreset(named name: String) {
        dispatchPrecondition(condition: .onQueue(.main))
        guard opensPreset(name) else { return }   // FOURFOLD MINI §2.6: LOAD greys it, and a tap changes nothing
        applyPresetDocument(named: name)
        makeCurrent(named: name)
    }
    /// FOURFOLD MINI §2.6 — is this user preset one the running product opens? A file that is missing or can't be read is answered yes: what the loader does with it is unchanged.
    func opensPreset(_ name: String) -> Bool { !FourfoldProduct.current.isMini || PresetStore.load(name).map { fourfoldOpens($0) } ?? true }
    func deletePreset(named name: String) {
        dispatchPrecondition(condition: .onQueue(.main))
        PresetStore.delete(name)
        if currentPresetName == PresetStore.sanitize(name) {
            currentPresetName = ""
            willChangeValue(forKey: "currentPreset"); _currentPreset = nil; didChangeValue(forKey: "currentPreset")
        }
        userPresetsChanged()
    }

    // MARK: standard AUv3 user-preset API (§ host compliance) — the host's own preset menu drives these
    /// FOURFOLD MINIS §1.5: a Mini's page draws itself at any size, so it takes every one a host offers. Fourfold leaves the answer to the system, as it always has.
    public override func supportedViewConfigurations(_ availableViewConfigurations: [AUAudioUnitViewConfiguration]) -> IndexSet {
        FourfoldProduct.current.isMini ? IndexSet(availableViewConfigurations.indices) : super.supportedViewConfigurations(availableViewConfigurations)
    }
    public override var supportsUserPresets: Bool { true }
    public override var userPresets: [AUAudioUnitPreset] {
        PresetStore.list().enumerated().map { i, name in
            let p = AUAudioUnitPreset(); p.name = name; p.number = -(i + 1); return p
        }
    }
    public override var factoryPresets: [AUAudioUnitPreset]? {                          // §3 read-only, non-negative numbers
        Self.factoryPresetBuilders.map { fp in let p = AUAudioUnitPreset(); p.name = fp.name; p.number = EuclideousPresets.number(of: fp.name) ?? 0; return p }
    }
    public override var currentPreset: AUAudioUnitPreset? {
        get { _currentPreset }
        set {
            // MAIN-THREAD MARSHALLING (2026-11-20): the host sets this from its preset menu on a background XPC queue, but the
            // apply mutates the document + parameter tree (main-thread-only) — same crash class as the fullState setter.
            onMain { [weak self] in
                guard let self else { return }
                if let p = newValue, p.number < 0, !self.opensPreset(p.name) {   // FOURFOLD MINI §2.6: a DRUM preset from the host's menu — the session and the host's choice stay as they were, and the page says why
                    self.unreadableNotice = UnreadableStateNotice(heldInPlace: false, copied: false, copyIsInFiles: false, drum: .preset, mixed: PresetStore.load(p.name).map(fourfoldDocumentIsMixed) ?? false)
                    self.willChangeValue(forKey: "currentPreset"); self.didChangeValue(forKey: "currentPreset")
                    return
                }
                self._currentPreset = newValue
                guard let p = newValue else { return }
                if p.number < 0 { self.applyPresetDocument(named: p.name) }      // a user preset → load its file
                else { self.applyFactoryDocument(named: p.name) }               // a factory preset → build it
            }
        }
    }
    // MAIN-THREAD MARSHALLING (2026-11-21): a host (Logic/AUM) drives these from its preset menu on a BACKGROUND XPC queue, but
    // savePreset/deletePreset mutate the document + fire KVO (main-thread-only, `dispatchPrecondition(.onQueue(.main))`) — the SAME
    // crash class as the fullState / currentPreset setters. These throw a result the host needs, so marshal SYNCHRONOUSLY (`onMainSync`).
    public override func saveUserPreset(_ userPreset: AUAudioUnitPreset) throws {
        try onMainSync {
            guard self.savePreset(named: userPreset.name) else {
                throw NSError(domain: NSOSStatusErrorDomain, code: -1, userInfo: [NSLocalizedDescriptionKey: "Could not write preset."])
            }
        }
    }
    public override func deleteUserPreset(_ userPreset: AUAudioUnitPreset) throws {
        onMainSync { self.deletePreset(named: userPreset.name) }
    }
    /// The state blob for a user preset — the SAME shape `fullState` returns, so the host round-trips it through
    /// the fullState setter. We hand back the raw stored bytes under our state key.
    public override func presetState(for userPreset: AUAudioUnitPreset) throws -> [String: Any] {
        guard let data = PresetStore.rawData(for: userPreset.name) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: -1, userInfo: [NSLocalizedDescriptionKey: "Preset not found."])
        }
        var state = super.fullState ?? [:]
        state[Self.stateKey] = data
        return state
    }

    // MARK: - fullState = the host-level Preset (§1: the only thing called a preset)
    private static let stateKey = "com.paulbarrett.fourfold.document"   // a NEW product: its sessions are its own (the 8x8 key stays in the frozen original)

    // Staging live-preview overlay (main thread): while a staged cell is transiently placed on the grid
    // for the in-context preview, this records where + the cell it displaced, so fullState encodes the
    // RESTORED cell — a host autosave mid-hover must never persist the transient preview into a preset.

    // BUILD pushes its single UNASSIGNED workshop part here (via setBuildUnassigned) so `fullState` saves it with the
    // document. Session-only side-field — the stored `document` is never mutated by it (the encode copy carries it).
    private var pendingBuildUnassigned: BuildUnassignedData? = nil { didSet { hostSaveChanged() } }
    // SCENES V2 (Paul 2026-08-24): the DEPLOYED play-grid arrangements travel with the save, like the unassigned part.
    private var pendingBuildScenes: [BuildSceneSnapshot]? = nil { didSet { hostSaveChanged() } }
    private var pendingBuildScenesActive: Int? = nil { didSet { hostSaveChanged() } }
    // THE ROOMS PLAY GRID (Paul 2026-08-30): the play columns + their multi-step passes travel with the save.
    private var pendingBuildPlayGrid: BuildPlayGridData? = nil { didSet { hostSaveChanged() } }
    /// Drop the OUTGOING session's stale BUILD pending fields on every load — the loaded doc carries its OWN (restored
    /// via consume*), so the next save doesn't re-encode the previous session's part/scenes/play grid over the new one
    /// (K2/CR-10, 2026-08-30: was applied only in `fullState.set`; the factory/preset/test load paths leaked pending).
    private func clearPendingBuild() { pendingBuildUnassigned = nil; pendingBuildScenes = nil; pendingBuildScenesActive = nil; pendingBuildPlayGrid = nil; pendingPartAuto = nil; resetSceneRuntime() }   // SCENES: called wherever the whole document is replaced, so no landing outlives the document it was made from
    // PART AUTOMATION (Paul 2026-09-02): the per-machine AUTO lanes travel with the save. Baked at BUILD time (composeScene),
    // so it's not render-relevant — a plain pending/consume transport like the play grid (no rebuild).
    private var pendingPartAuto: [String: PartAutoMachine]? = nil { didSet { hostSaveChanged() } }

    // MARK: KEEP UNREADABLE STATE (2026-12-13) — a saved session that cannot be decoded is kept (UnreadableState.swift)
    /// The bytes the last failed load left, and the document that was showing. Written on main; `fullState`'s getter reads it wherever the host calls from, as it reads `document`.
    private var unreadableHold: UnreadableStateHold? = nil { didSet { hostSaveChanged() } }
    private var unreadableNotice: UnreadableStateNotice? = nil
    /// Keep `data` (a copy on disk; with `holdInPlace`, also the bytes a save writes back while the document is untouched) and queue the page's notice.
    /// `fullState`'s setter calls this for a document blob; the standalone app calls it for a session file it could not unarchive (nothing to hold — the file is not ours to re-save).
    func keepUnreadableState(_ data: Data, kind: UnreadableStateStore.Kind, holdInPlace: Bool) {
        dispatchPrecondition(condition: .onQueue(.main))
        let copied = UnreadableStateStore.keep(data, kind: kind) != nil
        if holdInPlace { unreadableHold = UnreadableStateHold(data: data, against: encodeDocument) }
        unreadableNotice = UnreadableStateNotice(heldInPlace: holdInPlace, copied: copied, copyIsInFiles: PresetStore.useDocumentsFolder)
        tellScenes()                            // FOURFOLD CONTROLLER (review 2026-12-26): a side that shows this instance takes no touch from now on (`hasSomethingToSay`), or the first one would end the hold
    }
    /// FOURFOLD MINI §2.6 — a DRUM session arrived in a product without DRUM. Nothing on screen changes. On an instance nobody has touched (a host opening its saved session: a new instance, then its state) the
    /// session's bytes are held as an unreadable one's are, so a save writes them back until something is changed. On one in use they are not held — the next save would write them over the work on screen.
    private func refuseDrumSession(_ data: Data, mixed: Bool) {
        dispatchPrecondition(condition: .onQueue(.main))
        let now = encodeDocument
        keepUnreadableState(data, kind: .document, holdInPlace: unreadableHold.map { !$0.shown && $0.bytes(savingOver: now) != nil } ?? (untouchedDocument == now))
        unreadableNotice?.drum = .session; unreadableNotice?.mixed = mixed
    }
    /// The new session this instance opened with, for as long as it is on screen unchanged; kept only by a product that refuses sessions (nil in Fourfold).
    private var untouchedDocument: PluginState? = nil
    /// A write the page makes ON ITS OWN to settle what it just read — the restart-chain pin (`pinUnpinnedRestartChains`), which fills a fresh document's lanes in within a
    /// quarter-second of the page opening. That is not the user changing something, so it must not end a hold: a document that was untouched before `work` is untouched after it.
    /// Any NEW write the page makes without the user must go through here too, or opening the page alone releases the hold (Scripts/fourfold-harness/unreadable-test.sh catches it).
    func stabiliseDocument(_ work: () -> Void) {
        guard let hold = unreadableHold else {
            let untouched = untouchedDocument.map { $0 == encodeDocument } ?? false
            work()
            if untouched { untouchedDocument = encodeDocument }
            return
        }
        let before = encodeDocument, held = hostSaveHeld
        hostSaveHeld = true                     // the host gets the document and the hold that goes with it at once: a save between the two would find a changed document and write it over the session that is being kept
        work()
        unreadableHold = hold.settled(from: before, to: encodeDocument)
        hostSaveHeld = held; hostSaveChanged()
    }
    private var hostSaveHeld = false
    /// The page's 4 Hz poll takes the notice once and shows it.
    func takeUnreadableNotice() -> UnreadableStateNotice? {
        guard let n = unreadableNotice else { return nil }
        unreadableNotice = nil; tellScenes()
        return n
    }
    /// A session that could not be opened, and nobody has been told: the original is kept until something is changed, so nothing is to be changed from elsewhere first.
    var hasSomethingToSay: Bool { unreadableNotice != nil }

    // MARK: HOST SAVE RACE (2026-12-13) — what `fullState`'s getter saves, as a locked copy
    /// A host asks for `fullState` on ITS thread (AUM / Logic save from a background XPC queue) while the page edits `document` on main: reading the
    /// document there was a data race on its arrays — a crash when a save lands mid-edit. The getter now reads only this copy: the main thread refreshes
    /// it after every change of anything the getter encodes (`document`, the five pending BUILD fields, the unreadable hold — each one's `didSet`), and
    /// the getter never waits on main (the 2026-10-11 deadlock rule). Seeded in `init` (property observers do not run there).
    private let hostSave: FourfoldLocked<(doc: PluginState, hold: UnreadableStateHold?)>
    private func hostSaveChanged() { if !hostSaveHeld { hostSave.set((encodeDocument, unreadableHold)) } }

    public override var fullState: [String: Any]? {
        get {
            var state = super.fullState ?? [:]
            let saved = hostSave.get()   // never `document` itself: this may be any thread (see HOST SAVE RACE above)
            let doc = saved.doc          // BUILD's piece + scenes + play grid already folded in (encodeDocument, shared with the preset path)
            // KEEP UNREADABLE STATE: after a load that could not be read, an untouched document saves the ORIGINAL bytes back — the session is not replaced by the empty one.
            if let kept = saved.hold?.bytes(savingOver: doc) { state[Self.stateKey] = kept }
            else if let data = try? JSONEncoder().encode(doc) { state[Self.stateKey] = data }
            if let id = instanceIDNow.get() { state[Self.instanceKey] = id }      // FOURFOLD CONTROLLER §2.3: beside the session, never in it
            return state
        }
        set {
            // SESSION RESTORE ROBUSTNESS (2026-11-13, kept for HOST PARAMETERS 2026-11-16): a session SAVED by an older build
            // carries THAT build's parameter payload (the removed 8x8 set, addresses 0/1/100+/200+/300/400+). Apple's
            // -[AUAudioUnit setFullState:] deserialises it into the current tree and raises in -[AUParameterGroup _deserialize…]
            // — an uncatchable ObjC NSException ⇒ abort ⇒ a crash LOOP (the standalone app re-saves a clean session only AFTER a
            // clean launch, device-seen 2026-11-13). Real parameters have now RETURNED (70 of them), but their addresses do NOT
            // match the legacy payload, so calling `super.fullState` would STILL crash on an old session. Our parameters are
            // DOCUMENT-DERIVED — their values ride `stateKey` and are pushed into the tree by `syncParameterTreeToDocument()`
            // below — so we never need the base to restore the param state at all. Keep skipping `super.fullState` entirely.
            // MAIN-THREAD MARSHALLING (2026-11-20, crash fix): the host calls this setter on a BACKGROUND XPC queue
            // (com.apple.NSXPCConnection.user.endpoint — seen in AUM AND Logic Pro), but the document and the parameter tree
            // are main-thread-only (`syncParameterTreeToDocument` asserts `.onQueue(.main)`; `editDocument` has no check of its own). Applying here
            // off-main fired a `dispatchPrecondition` SIGTRAP the instant the host restored state — DURING instantiation — so
            // the AU "appeared" in the host but crashed on create (Logic's "won't instantiate"; the AUM crash report). Decode
            // off-main (cheap, no shared state), then apply on main. Async (not sync) — a value provider/ writer must never
            // block on main (the 2026-10-11 deadlock). On an in-process host already on main, run inline.
            takeInstanceID(from: newValue)      // FOURFOLD CONTROLLER §2.3: before the session is looked at, so that one this build cannot read still brings it
            guard let data = newValue?[Self.stateKey] as? Data else { return }
            guard var doc = try? JSONDecoder().decode(PluginState.self, from: data) else {
                // KEEP UNREADABLE STATE (2026-12-13): a session this build cannot read (a newer build's, or damaged) is kept, not dropped — see UnreadableState.swift.
                onMain { [weak self] in self?.keepUnreadableState(data, kind: .document, holdInPlace: true) }
                return
            }
            guard fourfoldOpens(doc) else { let mixed = fourfoldDocumentIsMixed(doc); onMain { [weak self] in self?.refuseDrumSession(data, mixed: mixed) }; return }   // FOURFOLD MINI §2.6
            doc.migrateLegacyRoutingIfNeeded()   // old saved AUM sessions → v3 schema on load (mandatory)
            doc.normalizeLocksAtLoad()           // LANE LOCK 3.5: a session always opens at its locked states
            doc.normalizeRiffsAtLoad()           // POLY RIFF: the four riff boxes are gone — the riff that was active is the one riff
            doc.normalizeTradesAtLoad()          // ANSWER 6.5: a SWAP whose partner does not SWAP back has its TRADE switched off
            doc.normalizeChordSetsAtLoad()       // TWO CHORD GRIDS: an old document's four progressions become two (the playing one is grid 1)
            doc.normalizeSoloAtLoad()            // ONE SOLO: an old document's lane solo becomes its two part bits
            doc.normalizeDrumLockAtLoad()        // DRUM GRID AMD 2 §1.5: LATCH + LOCK both on ⇒ keep LATCH, LOCK off
            doc.normalizeSourcesAtLoad()          // INPUTS + HARMONY §1.3: lane chips take the old global switches; the switches read true
            doc.normalizeHocketAtLoad()          // HOCKET RETIRED (2026-11-17): an old session's stored rules are dropped — no document hockets
            doc.normalizeRiffSourcesAtLoad()     // RIFF SOURCE ferry (2026-11-22, §8.2): a self/loop riff-source becomes OWN
            doc.normalizeEuclidFromAtLoad()      // EUCLID FROM ferry (2026-11-22, §3.2): a self/loop FROM becomes none
            doc.normalizeGridChanceAtLoad()      // GRID CHANCE (2026-11-22, §1.2): a session that breaks "one axis per grid" keeps the rank array, resets the other
            let takenIn = fourfoldTakeIn(&doc)   // FOURFOLD MINIS §8.3, §9.3 (nothing in Fourfold)
            let applyRestoredDocument = { [weak self] in
                guard let self else { return }
                self.previewDiscardForLoad()
                self.document = doc
                self.unreadableHold = nil  // KEEP UNREADABLE STATE: a session that did load ends any earlier hold
                defer { if takenIn { self.unreadableHold = UnreadableStateHold(data: data, against: self.encodeDocument, shown: true) } }   // FOURFOLD MINIS §8.3: a host saves its session by itself, so until the user changes something it gets the session as it came
                self.clearPendingBuild()   // CR-10/K2: the loaded doc carries its OWN BUILD state (via consume*) — drop the outgoing session's stale pending so the next save doesn't re-encode it over the restored doc
                self.kernel.flushVoices()  // audit B3: flush like every other load path — a mid-play host session restore must not strand the outgoing document's voices
                self.composeOffPage(replaced: true)   // SOUND FOLLOWS THE DOCUMENT: the restored lanes sound with the window closed (this republishes)
                self.syncParameterTreeToDocument()   // HOST PARAMETERS (slice 2): push the restored document's values into the tree (the base's own param restore is skipped above)
            }
            onMain(applyRestoredDocument)
        }
    }

    // MARK: - FOURFOLD CONTROLLER (ferry 2026-12-24) §2: this instance on the list a Controller reads (`FourfoldInstances.swift`)
    /// Switched on by the extension as it makes the unit (`AudioUnitViewController`), never by the standalone app. An instance that does not join has no ID, and what is saved of it is what it always was.
    var joinsInstances = false
    private static let instanceKey = "com.paulbarrett.fourfold.instance"
    private let instanceIDNow = FourfoldLocked<String?>(nil)      // the host reads it on its own thread, as it saves
    // Main thread from here on.
    private var instanceDrum = false
    /// Whether its host has it prepared for playing: one that is only looked at never gets that far. A thing apart from the unit, because Apple's `-[AUAudioUnit dealloc]` calls `deallocateRenderResources`, and a unit on its way out cannot be
    /// referred to weakly any more: that stops the process, and with it every instance the host has (found by `run.sh --instances`).
    private final class Membership {
        weak var unit: FourfoldAudioUnit?
        var prepared = false
        /// A host stops and starts a unit for a new sample rate too: gone is one that stays stopped.
        func stopped() {
            prepared = false; let at = FourfoldInstanceList.now
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in if !prepared, let u = unit { FourfoldInstanceList.shared.leave(u, stopped: at) } }
        }
    }
    private let membership = Membership()

    private func takeInstanceID(from state: [String: Any]?) {
        let saved = FourfoldInstanceID.valid(state?[Self.instanceKey])
        guard joinsInstances, saved != nil || state?[Self.stateKey] != nil else { return }
        if let saved { broughtID.set(saved); idOnItsWay.set(true); lookUpEmitters() }
        onMain { [weak self] in if let self { FourfoldInstanceList.shared.given(self, saved); self.idOnItsWay.set(false); self.emittersClaimed() } }
    }

    // MARK: EMITTER TOGGLES ON THE CONTROLLER (Docs/ferry-controller-toggles.md): this instance's four toggles. Nothing of them is in the document or in what this instance saves (§1.3)
    let emitters = FourfoldEmitters()
    private let broughtID = FourfoldLocked<String?>(nil), emittersLookedUp = FourfoldLocked(false), idOnItsWay = FourfoldLocked(false)
    /// §3.5: on the thread its host is on, before it can make a sound: a Controller's session says that these are out.
    private func lookUpEmitters() {
        guard let id = broughtID.get() else { return }
        let out = FourfoldEmitterStore.shared.get(id)
        if out != 0 { emittersLookedUp.set(true); kernel.setEmitterWord(.init(out: out, after: out, serial: 255)) }
    }
    /// …and a moment later, on the main thread: the Controller has found it on the list and said so itself (`FourfoldEmitterDesk.hold`), or nobody has it, and every emitter is in: a copy its host has made, say, with an ID of its own.
    private func emittersClaimed() {
        guard emittersLookedUp.get(), membership.prepared, !idOnItsWay.get() else { return }      // (not before the list knows whose ID it is)
        emittersLookedUp.set(false); FourfoldEmitterDesk.shared.say(self)
    }
    private func instancePrepared() {
        let list = FourfoldInstanceList.shared, was = instanceDrum, there = list.live.contains { $0 === self }
        membership.unit = self; membership.prepared = true; instanceDrum = isDrumSession
        list.join(self)
        emittersClaimed()
        if there, was != instanceDrum { list.changed(self) }                                          // its host stopped it, gave it a session of the other mode and started it again, all within the second
    }
    private func instanceModeMayHaveChanged() {
        guard joinsInstances, membership.prepared, isDrumSession != instanceDrum else { return }
        instanceDrum.toggle(); FourfoldInstanceList.shared.changed(self)
    }
    /// What its host calls it. Hosts set it on threads of their own, and Apple declares it `nonatomic`: whoever reads it on the main thread reads this copy, or a name could be freed while it is read (review 2026-12-26).
    private let hostNameNow = FourfoldLocked<String?>(nil)
    public override var contextName: String? {
        didSet { let name = contextName; hostNameNow.set(name); if joinsInstances, name != oldValue { onMain { [weak self] in if let self { FourfoldInstanceList.shared.changed(self) } } } }
    }
    deinit { if joinsInstances { DispatchQueue.main.async { FourfoldInstanceList.shared.sweep() } } }
    #if DEBUG && os(iOS)      // (the unit tests compile this file for macOS, without the channel's own file)
    @available(iOS 16.0, *)
    public override func messageChannel(for channelName: String) -> AUMessageChannel { channelName == Self.fourfoldReadoutChannel ? FourfoldReadoutChannel() : super.messageChannel(for: channelName) }
    #endif

    // MARK: - Render plumbing
    public override func allocateRenderResources() throws {
        try super.allocateRenderResources()
        kernel.sampleRate = _outputBusses[0].format.sampleRate
        kernel.store = store
        kernel.midiOut = midiOutputEventBlock
        kernel.musicalContext = musicalContextBlock
        kernel.transportState = transportStateBlock
        kernel.reset()
        attachSpillTapeIfNeeded()
        startTapeDrain()
        if joinsInstances { lookUpEmitters(); onMain { [weak self] in self?.instancePrepared() } }
    }

    /// LOADED LANES PLAY (ferry 2026-12-24) §2.5: a line for every session load and every transport start — each lane's PLAY in the document and in the snapshot the engine is using.
    private(set) var laneLog = FourfoldLaneLog()
    private static let lanesLog = OSLog(subsystem: "com.paulbarrett.Fourfold", category: "lanes")
    func logLanes() {
        for line in laneLog.look(kernelDiagnostics(), strikes: pollDrumLiveVel().strikes, loads: documentsReplaced, lines: document.euclideousLinesResolved) { os_log(.default, log: Self.lanesLog, "%{public}s", line) }
    }

    /// REEL PHASE 1b: the session tape's main-thread half — take back the chunks the render thread filled and top the pool up. Twice a second is far inside the pool's headroom (8 chunks ≈ 65 k records ≈ 100 s of the densest music measured).
    private var tapeDrainTimer: DispatchSourceTimer?
    private func startTapeDrain() {
        guard tapeDrainTimer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + 0.5, repeating: 0.5, leeway: .milliseconds(100))
        t.setEventHandler { [weak self] in
            guard let self else { return }
            self.kernel.tape.drain()
            // RESTART UNITS: the host's bar length and the playhead reach the restart schedule from HERE as well as from the page's poll — a plugin whose UI is closed (the usual state in AUM) must still simulate with the host's meter
            // and keep a non-periodic schedule ahead of the playhead (adversarial review 2026-11-04).
            let nd = self.kernelDiagnostics()
            if nd.beatsPerBar > 0 { self.setRestartBarBeats(nd.beatsPerBar) }
            _ = self.reelBar(nd)
            self.extendRestartScheduleIfNeeded(playheadBeat: nd.beat)
            self.logLanes()
        }
        t.resume()
        tapeDrainTimer = t
        startSceneClock()   // SEQ ferry 1 §4.1: scene landings are scheduled here, window open or not
    }

    public override func deallocateRenderResources() {
        tapeDrainTimer?.cancel(); tapeDrainTimer = nil
        sceneTimer?.cancel(); sceneTimer = nil
        kernel.midiOut = nil
        kernel.musicalContext = nil
        kernel.transportState = nil
        super.deallocateRenderResources()
        if joinsInstances { let m = membership; onMain { m.stopped() } }      // (never `self` in here: see `Membership`)
    }

    public override func reset() {
        kernel.reset()
    }

    public override var internalRenderBlock: AUInternalRenderBlock {
        let kernel = self.kernel, takesInput = FourfoldFeatures.current.input
        return { _, timestamp, frameCount, _, outputData, realtimeEventListHead, _ in
            kernel.render(timestamp: timestamp, frameCount: frameCount, events: takesInput ? realtimeEventListHead : nil)   // FOURFOLD MINIS §8.4: in a Mini nothing that arrives reaches the engine (the list has nothing else the kernel reads: the host's parameters come through the tree)
            // Silent audio output (aumi convention).
            let abl = UnsafeMutableAudioBufferListPointer(outputData)
            for buffer in abl {
                if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
            }
            return noErr
        }
    }
}

extension FourfoldAudioUnit: FourfoldEmitterUnit {
    var emitterClock: FourfoldEmitterClock {
        let nd = kernelDiagnostics()
        return .init(running: nd.playing, beat: nd.beat, tempo: nd.tempo, barBeats: nd.beatsPerBar > 0 ? nd.beatsPerBar : 4, buffer: emitterBuffer, run: kernel.emitterRun())
    }
    var emitterSeen: FourfoldEmitterSeen { kernel.emitterSeen() }
    func sendEmitters(_ w: FourfoldEmitterWord) { kernel.setEmitterWord(w) }
    private var emitterBuffer: Double { let sr = outputBusses[0].format.sampleRate; return sr > 0 ? Double(kernel.lastFrames) / sr : 0 }
    /// §2.4. FEEL and NUDGE are a drum lane's; while a scene is queued, which may land on the same line, as early as they go.
    var emitterEarly: Double {
        guard isDrumSession else { return 0 }
        let tempo = max(1, emitterClock.tempo), ms = tempo / 60_000
        if sceneQueued != nil { return 3 * euclideousDrumFeelBeats(step: 4) + 20 * ms }
        return document.euclideousLinesResolved.map { l in
            let feel = l.drumPadXParamResolved.param == .feel ? euclideousDrumFeelBeats(step: l.drumPadXStepResolved) : 0
            return max(0, -(feel + Double(min(l.riffNudgeResolved, l.stackNudgeResolved)) * ms))
        }.max() ?? 0
    }
}

extension FourfoldAudioUnit: FourfoldInstance {
    var instanceID: String? { get { instanceIDNow.get() } set { instanceIDNow.set(newValue) } }
    var hostName: String? { hostNameNow.get() }
    var isDrumSession: Bool { euclideousSessionIsDrum(document.euclideousLinesResolved) }      // main thread, like everything that reads the document
}

/// CC PARTS §5 (a value of its own since amendment 1 §3.2, so that it has a test): HIGH or LOW dragged while stopped goes out at most once every 10 ms by the clock, and the last value always goes. `offer` takes a
/// new value at time `now`: `.send` = send it now (`take`), `.wait(t)` = `take` it after `t` seconds, `.queued` = a send is already waiting for its time, and this value took the waiting one's place.
struct EuclideousCCPreviewPacer {
    static let spacing = 0.010
    enum Step: Equatable { case send, wait(Double), queued }
    private(set) var sentAt = -Double.infinity
    private(set) var waiting: (slot: Int, value: Int, seq: Int)? = nil
    private(set) var scheduled = false
    mutating func offer(slot: Int, value: Int, seq: Int, now: Double) -> Step {
        waiting = (slot, value, seq)
        guard !scheduled else { return .queued }
        let wait = Self.spacing - (now - sentAt)
        if wait <= 0 { return .send }
        scheduled = true
        return .wait(wait)
    }
    /// The value to send now (nil: none is waiting); the next one is spaced from `now`.
    mutating func take(now: Double) -> (slot: Int, value: Int, seq: Int)? {
        scheduled = false
        guard let w = waiting else { return nil }
        waiting = nil; sentAt = now
        return w
    }
}
