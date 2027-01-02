//  Kernel.swift
//  MidiSpark — render entry point (spec v2.8 §4/§7).
//  The Kernel owns the INPUT side: transport & musical-context derivation, incoming MIDI
//  (the source pool + passthrough-when-stopped + CC forwarding), and the render-side parameter
//  event route. It then hands off to the Router (Router.swift), which owns grid columns, the
//  per-cell ARP derivation, the note tracker, and emission.
//
//  Invariants (unchanged): render reads ONLY the SnapshotBox; no allocation/locks/ObjC dispatch
//  on the hot path; the playhead is DERIVED, never accumulated.

import Foundation
import AudioToolbox
import AVFoundation
import CoreMIDI
import os

#if DEBUG
private let debugMachTimebase: mach_timebase_info_data_t = { var t = mach_timebase_info_data_t(); mach_timebase_info(&t); return t }()
/// A host time (mach absolute time ticks) as seconds on the `CACurrentMediaTime` timeline — DEBUG device log only.
private func debugHostSeconds(_ host: UInt64) -> Double {
    Double(host) * Double(debugMachTimebase.numer) / Double(max(1, debugMachTimebase.denom)) / 1_000_000_000
}
#endif

// KernelDiag moved to Diag.swift (Foundation-only) so Router can compile into the unit-test target.

/// The LIVE emission seam: adapts the render engine's Foundation-only `MIDIEmitter` protocol onto the
/// host's `AUMIDIOutputEventBlock`. This is the one place a note becomes AudioToolbox — and it lives
/// with the Kernel, the render boundary that already owns AudioToolbox legitimately. Called only from
/// the render thread (synchronously, inside Router.process), so `scratch` is reused without locking and
/// no per-note array is allocated on the hot path (the previous inline code allocated one per emit).
final class LiveMIDIEmitter: MIDIEmitter {
    var out: AUMIDIOutputEventBlock?
    private var scratch: [UInt8] = [0, 0, 0]
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        guard let out else { return }
        scratch[0] = b0; scratch[1] = b1; scratch[2] = b2
        _ = out(sampleTime, cable, 3, &scratch)   // AUEventSampleTime == Int64: passes through unchanged
    }
}

final class Kernel {
    var midiOut: AUMIDIOutputEventBlock?
    var musicalContext: AUHostMusicalContextBlock?
    var transportState: AUHostTransportStateBlock?
    var sampleRate: Double = 44_100
    var store: SnapshotStore?
    private(set) var diag = KernelDiag()
    #if DEBUG
    let renderTimes = FourfoldRenderTimes()
    #endif


    // §5b COLUMN-SUBSET LAP: the held column keys (bit i = column i), set from the UI (PERFORM only),
    // read on the render thread. Ephemeral like auditionTarget; the UI clears it on stop / EDIT switch.
    private var laneMask: UInt16 = 0
    func setLaneMask(_ mask: UInt16) { laneMask = mask }
    private var panicRequested = false
    func panic() { panicRequested = true }
    // FOURFOLD SETTINGS, MAIN OUT tab (2026-10-15 ferry §4.6): a one-shot request the render thread consumes,
    // same shape as panic above — set from the main thread, read+cleared by this render's own process() call.
    // Narrower than panic: only Euclideous's own row's sounding voices (see Router.process's own consumption).
    private var euclideousAllNotesOffRequested = false
    /// LANE SOLO (2026-10-21): the UI's LIVE solo word — 0x100 | the effective mask (latched | held) once the page has spoken, 0 before. The main thread writes it the instant a SOLO button is touched or lifted;
    /// the render thread reads it once per window (the same plain-var hand-off as `soloEmitterMask` / `velKillMask`), so solo does not wait for a snapshot to be rebuilt and published. The snapshot's own
    /// `soloMask` stays the fallback for a session where no page has spoken.
    private var euclideousSoloLive: UInt16 = 0
    func setEuclideousSoloLive(_ mask: UInt8) { euclideousSoloLive = 0x100 | UInt16(mask & 0x0F) }
    /// PER-PART SOLO (MIX v2, 2026-11-05): the same hand-off for the part mask — 0x100 | the effective part mask (8 bits) once the page has spoken, 0 before (the snapshot's `partSoloMask` is the fallback).
    private var euclideousPartSoloLive: UInt16 = 0
    func setEuclideousPartSoloLive(_ mask: UInt8) { euclideousPartSoloLive = 0x100 | UInt16(mask) }
    /// OUT GRID amendment 1, review of 2026-12-31: the solos a finger HOLDS elsewhere on the page (the lane's SOLO tile, a header's PLAY, MIX's S), apart from what is latched: the lane mask in bits 0…3, the part
    /// mask in bits 4…11. The two words above are latched | held as the page last worked it out; a scene that has just landed brings its own latched solos, which the page has not followed yet, and the render
    /// thread lays THIS over them (`Router.processScenes`), so that a hold pressed or lifted just before the line is right from the line on. 0 = nothing held. The same plain hand-off.
    private var euclideousSoloHeldLive: UInt16 = 0
    func setEuclideousSoloHeldLive(lane: UInt8, part: UInt8) { euclideousSoloHeldLive = UInt16(lane & 0x0F) | UInt16(part) << 4 }
    /// INPUTS TEST (2026-11-08): which lane is auditioning its pool (0 = none; 0x100 | lane, 0-3), the same plain main-writes/render-reads hand-off. While set, the Router suppresses that lane's normal output and walks its pool across its emitters on a free-running SAMPLE clock. It sounds while the host is stopped in the default KEEP PLAYING mode (the free-run clock keeps `playing` true); with "STOP when host stops" set it waits for the transport, like every other voice. The PLAYING heal-net below is exempted for it (an audition over an empty live pool is legitimate); the stopped net is not (see there).
    private var euclideousTestLive: UInt16 = 0
    func setEuclideousTestLive(_ lane: Int?) { euclideousTestLive = lane.map { 0x100 | UInt16($0 & 3) } ?? 0 }
    /// KIT SOURCE §4.8: a ONE-SHOT kit-editor audition — the main thread bumps `seq` on each key/rank tap, the Router plays `note` once at `vel` on the lane's outputs (free-running, so it sounds while stopped). Packed seq(16) | lane(2) | vel(7) | note(7). Not in the snapshot/undo; the plain main-writes/render-reads hand-off.
    private var euclideousKitAudWord: UInt32 = 0
    func setEuclideousKitAudition(lane: Int, note: Int, vel: Int, seq: Int) {
        euclideousKitAudWord = (UInt32(seq & 0xFFFF) << 16) | (UInt32(lane & 3) << 14) | (UInt32(vel & 0x7F) << 7) | UInt32(note & 0x7F)
    }
    /// CC PARTS (Docs/ferry-cc-parts.md) §5: a HIGH or LOW slider dragged while the transport is stopped — the same plain main-writes/render-reads hand-off as the kit audition. The page bumps `seq` on every change; the Router
    /// sends `value` once on the slot's output, channel and CC number (at most one message every 10 ms, the last value always). 0x8000_0000 | seq(8) << 16 | slot(4) << 8 | value(7). Not in the snapshot or undo.
    private var euclideousCCPreviewWord: UInt32 = 0
    func setEuclideousCCPreview(slot: Int, value: Int, seq: Int) {
        euclideousCCPreviewWord = 0x8000_0000 | (UInt32(seq & 0xFF) << 16) | (UInt32(slot & 0x0F) << 8) | UInt32(max(0, min(127, value)))
    }
    /// Scrub ferry (2026-11-16): three GLOBAL live holds — 0 = none, 1…8. The main thread writes them the instant a ribbon is touched; the render reads each once per window and substitutes the note choice at every lane's hit (riff column / riff rank / stack rank). Not in the snapshot/document/undo; the same plain main-writes/render-reads hand-off.
    private var euclideousRiffColumnHold: UInt8 = 0
    private var euclideousRiffRankHold: UInt8 = 0
    private var euclideousStackRankHold: UInt8 = 0
    func setEuclideousScrubHolds(riffColumn: Int, riffRank: Int, stackRank: Int) {
        euclideousRiffColumnHold = UInt8(max(0, min(8, riffColumn)))
        euclideousRiffRankHold = UInt8(max(0, min(8, riffRank)))
        euclideousStackRankHold = UInt8(max(0, min(8, stackRank)))
    }
    /// RIBBON SETTINGS §9 — the GLOBAL loop span (columns lo…hi, 1…8; 0 = no loop). Same plain main-writes/render-reads hand-off as the scrub holds; not in the snapshot/document/undo.
    private var euclideousLoopLo: UInt8 = 0, euclideousLoopHi: UInt8 = 0
    func setEuclideousLoopSpan(lo: Int, hi: Int) {
        let l = max(0, min(8, lo)), h = max(0, min(8, hi))
        euclideousLoopLo = UInt8(min(l, h)); euclideousLoopHi = UInt8(max(l, h))   // a ≤ b
    }
    /// NOTES AUDITION (2026-11-11): while a STACK-grid cell is HELD, that lane's NOTES layer plays ONLY that one rank — the same plain main-writes/render-reads hand-off. 0 = none; 0x100 | (lane << 4) | position (position 0-9 = the `EuclideousLitOrder` index: 0-7 ranks 1-8, 8 TOP 2, 9 TOP). Released the instant the finger lifts; the Router cuts the lane's sounding notes on every change so the audition is clean.
    private var euclideousNotesAuditionLive: UInt16 = 0
    func setEuclideousNotesAuditionLive(_ v: (lane: Int, position: Int)?) { euclideousNotesAuditionLive = v.map { 0x100 | UInt16(($0.lane & 3) << 4) | UInt16($0.position & 0x0F) } ?? 0 }
    /// DRUM POOL HOLD (Paul 2026-12-08): while a DRUM-mode POOL cell is HELD, that lane's every rhythm hit plays ONLY the held pitch — the main drum on the DRUM part's outputs, a kit drum on the KIT part's.
    /// 0 = none; 0x100 | (lane << 4) | cell (0 = DRUM, 1-8 = kit rank). Same plain main-writes/render-reads hand-off; the Router cuts the lane's sounding notes on every change.
    private var euclideousDrumAuditionLive: UInt16 = 0
    /// DRUM HOLD AND KIT TRIM (2026-12-10) §1.4/§1.7: the held drum selector per lane — 16 bits per lane (lane·16): 0 = none, else
    /// 0x8000 | (selector << 8) | note (selector 0 = MAIN, 1–8 = kit rank). Transient (never saved / undone); same plain main-writes /
    /// render-reads hand-off as the other holds; the Router never cuts voices on a change (§2.6: a held note ends at its own off).
    private var euclideousDrumHoldLive: UInt64 = 0
    func setEuclideousDrumHold(lane: Int, selector: Int?, note: Int) {
        guard lane >= 0 && lane < 4 else { return }
        let sh = UInt64(lane * 16)
        let v: UInt64 = selector.map { 0x8000 | (UInt64(max(0, min(euclideousDrumHoldFillKit, $0))) << 8) | UInt64(max(0, min(127, note))) } ?? 0
        euclideousDrumHoldLive = (euclideousDrumHoldLive & ~(0xFFFF << sh)) | (v << sh)
    }
    func clearEuclideousDrumHolds() { euclideousDrumHoldLive = 0 }
    func setEuclideousDrumAuditionLive(_ v: (lane: Int, cell: Int)?) { euclideousDrumAuditionLive = v.map { 0x100 | UInt16(($0.lane & 3) << 4) | UInt16(max(0, min(8, $0.cell))) } ?? 0 }
    /// What a finger holds down right now, for the UI tests' probe (main thread): "0" = nothing, else the words above that are set, in hex.
    var heldForProbe: String {
        let words: [(String, UInt64)] = [("stack", UInt64(euclideousNotesAuditionLive)), ("pool", UInt64(euclideousDrumAuditionLive)), ("kit", euclideousDrumHoldLive), ("test", UInt64(euclideousTestLive)),
                                         ("ribbon", UInt64(euclideousRiffColumnHold) << 16 | UInt64(euclideousRiffRankHold) << 8 | UInt64(euclideousStackRankHold)), ("loop", UInt64(euclideousLoopLo) << 8 | UInt64(euclideousLoopHi))]
        let held = words.filter { $0.1 != 0 }.map { "\($0.0):\(String($0.1, radix: 16))" }
        return held.isEmpty ? "0" : held.joined(separator: "+")
    }
    /// RANDOM MODE ferry (§6.1/§6.3): one pending THROW/TWEAK/BACK/hold override per (lane, tab) — §6.1's
    /// "one slot per card tab," so a lane may have up to 3 in flight at once — carrying the beat each takes
    /// effect at. Flat, 12 slots (`euclideousRandomPendingSlot(lane:tab:)` is the one index every reader/
    /// writer uses). The SAME plain-var hand-off `euclideousSoloLive` above already uses (set from the main
    /// thread the instant a roll is queued or a hold starts/ends; read once per window). Never part of the
    /// document/SnapshotBox — the ferry's landing beat already carries a safety margin (the ferry text's own
    /// §6.1) comfortably wider than one render block, so this hand-off's staleness tolerance is harmless.
    private var euclideousPendingRolls = EuclideousPendingRollSlots()
    func setEuclideousPendingRolls(_ rolls: EuclideousPendingRollSlots) { euclideousPendingRolls = rolls }
    /// §5.6 the hold — a SEPARATE, higher-priority override per (lane, tab): "a throw or tweak landing
    /// during a hold changes the current state; the original keeps playing until the hold ends" requires
    /// the normal pending roll above to keep landing on schedule, undisturbed, while this one additionally
    /// overrides what's actually heard. Same plain hand-off; the UI clears a slot itself (a one-shot main-
    /// thread timer at the release beat — §6's landing beats are never used past the point of application,
    /// so there is nothing for Router itself to clear).
    private var euclideousHoldOverrides = EuclideousPendingRollSlots()
    func setEuclideousHoldOverrides(_ rolls: EuclideousPendingRollSlots) { euclideousHoldOverrides = rolls }
    /// LANE LOCK ferry (§6.2/§6.4): the UI's LIVE lock word — which lanes a finger is on (HELD) and each lane's document revision — stored by the main thread at the instant a touch starts / ends or a lock-relevant document
    /// write is made, read once per window by the Router (same plain hand-off as `euclideousSoloLive`). 0 = the page has not spoken: nothing is held and no edit is ever "on its way".
    private var euclideousLockLive: UInt64 = 0
    func setEuclideousLockLive(held: UInt8, revs: UInt32) { euclideousLockLive = EuclideousLockLive.word(held: held, revs: revs) }
    /// The snap seq the Router bumps each time a lock snap lands (one byte per lane) and the beats they landed at — the page polls these and applies the snap to the document (D3/D4).
    func euclideousLockSnapSeq() -> UInt32 { router.lockSnapSeqPacked }
    /// EMITTER RATCHET §3.10: each output's pattern index at its most recent emitter hit, one byte per output A…D (0xFF = none yet) — a plain word the render thread rewrites and the page's 30 Hz poll reads, like the lock snap seq.
    func emitterIndexPacked() -> UInt32 { router.emitterIndexLive }
    func laneRatchetIndexPacked() -> UInt64 { router.laneRatchetIndexLive }
    func laneRatchetState() -> SIMD4<UInt64> { router.laneRatchetStateLive }   // §4.9: each lane's counts and place, a word a lane   // DRUM RATCH ON THE LANES §3.10: each lane part's pattern index, as the outputs' above
    func drumLiveVelPacked() -> (vel: UInt64, kitNotes: UInt32, notes: UInt64, strikes: UInt64) { (router.drumLiveVel, router.drumLiveKitNotes, router.liveNotes, router.liveStrikeSeq) }   // VELOCITY GRID §3.2: + every part's last note   // DRUM VELOCITY TAB §2.6
    func liveGateModes() -> (length: SIMD8<UInt32>, off: UInt8) { (router.liveModeLength, router.liveOffParts) }   // GATE ABS | REL AND OFF §2.11
    func drumLiveGatePacked() -> UInt64 { router.drumLiveGate }   // GATE TAB §2.6: each part's last sent length (stop index + 1, 20 = NEXT)
    func emitterCCValuePacked() -> UInt32 { router.ccValueLive }   // CC tab (Nov 2026): each output's current CC value for the trace (0xFF = none)
    /// SCENES §3.4: the page's live word for REVERT — a finger holding it off, and the document revision (`FourfoldSceneLive`).
    private var sceneLive: UInt64 = 0
    func setSceneLive(held: Bool, rev: UInt32) { sceneLive = FourfoldSceneLive.word(held: held, rev: rev) }
    func sceneLandedToken() -> UInt64 { router.sceneLandedToken }
    /// EMITTER TOGGLES (Docs/ferry-controller-toggles.md §2.1): the outputs a Controller has put out, and the line they change on (`FourfoldEmitterWord`). 0 = none, nothing waiting: what there is with no Controller. And what the render
    /// thread says back (`FourfoldEmitterSeen`).
    private var emitterWord: UInt64 = 0
    func setEmitterWord(_ w: FourfoldEmitterWord) { emitterWord = w.packed }
    private(set) var lastFrames = 0      // the last buffer's length: how far ahead a line must be to be cued for (§3.1)
    func emitterSeen() -> FourfoldEmitterSeen { FourfoldEmitterSeen(router.gateSeen) }
    func emitterRun() -> UInt32 { router.gateRun }
    func sceneLandedBeat() -> Double { router.sceneLandedBeat }
    func sceneRun() -> UInt32 { router.sceneRun }
    func sceneStartDeadToken() -> UInt64 { router.sceneStartDeadToken }
    func euclideousAllNotesOffRequest() { euclideousAllNotesOffRequested = true }
    // MULTI-SCENE: a clean one-shot voice flush on a scene SWITCH — closes the old scene's sounding notes so
    // the new scene starts clean (a generation change alone doesn't flush). Distinct from panic (not hang-logged).
    private var flushRequested = false
    func flushVoices() { flushRequested = true }
    // PIANO LATCH is SELF-ARMING: a door in PIANO mode with picked notes latches WITHOUT the separate LATCH lock —
    // the on-screen notes ARE the pool (there's no live chord to capture, so nothing to "arm"). `effectiveLatchMask`
    // = the lock's `latchArmMask` OR'd with every PIANO door that has notes; it is what the Router + metering + the
    // latched-pool fill all read, so the frozen chord feeds the grid (and BYPASS) the moment notes are chosen.
    // REPLAY (config-sheets stage 3, Paul 2026-08-20): each door has an input RING that records its live notes always
    // (retro-capture); in REPLAY mode the last N passes loop back as the door's LIVING INPUT (it self-arms like PIANO,
    // its cells read the looped pool, live input flows only into the ring). Empty replayMask ⇒ zero effect (byte-
    // identical for every existing doc). ⚠ DEVICE EAR OWED — the audible loop can't be verified off-device.
    private let doorRings = [DoorRing(), DoorRing(), DoorRing(), DoorRing()]
    // MANUAL CATCH (Paul 2026-08-20): a REPLAY door records continuously but only LOOPS after the user presses "LAST N"
    // — that captures the last N passes as a fixed loop and ENGAGES it (press again = release, back to live input).
    private var replayEngagedMask: UInt8 = 0        // which REPLAY doors are actively looping (ephemeral)
    // FILE (config-sheets stage 4): doors playing a loaded .mid clip. The clip arrives in the box (race-safe); on a
    // generation change it's loaded into the door's ring, then plays like an always-engaged loop (phase = beat mod len).
    private var fileMask: UInt8 = 0
    private var fileClipGen: UInt64 = .max          // the box generation whose FILE clips are loaded into the rings
    private var replayCatchToggle: UInt8 = 0        // UI request: toggle door i's catch this render (bit i)
    /// HOST VALUE GUARD (crash-trap trace, 2026-12-13): where the last render window ended, in samples — what a window is dated with
    /// when the host's own sample time is not a usable number (see `render`). Render thread only.
    private var sampleTimeFallback: Float64 = 0
    /// The largest sample time taken at face value: 2^53 (every integer below it is exact in a Float64; 48 kHz reaches it after ~5,900
    /// years), far inside Int64, so `Int64(sampleTime) + frames` cannot overflow either.
    static let maxSaneSampleTime: Float64 = 9_007_199_254_740_992
    private var renderWindowBeats = 0.0             // this render block's beat span — the REPLAY look-ahead (block-latency compensation)
    // FREE-RUN CLOCK (Paul 2026-08-25): when the HOST transport is STOPPED and an effective note is held, the plugin runs
    // its OWN beat so the published scene plays (note-triggered play). Enabled by the UI; a persistent accumulator like the
    // note tracker (a transport is inherently accumulated — the host's beatPos is too). Never advances while the host plays.
    private var freeRunEnabled = false
    private var freeRunActive = false
    private var freeRunBeat = 0.0
    private var hostHasPlayed = false          // the host has started since this plug-in was made: from then on a chord HOLD or LATCH keeps no longer holds the clock below up (see `effHeld`)
    private var freeRunEmptyStreak: Int64 = 0   // samples the effective-held set has read empty while free-run is active — the debounce so a momentary blink doesn't stop the clock + restart the pass at column 0 (Paul 2026-09-07)
    func setFreeRunEnabled(_ b: Bool) { freeRunEnabled = b }   // main-thread bool write; a torn read is benign (one late block)




    // Reused 3-byte scratch for passthrough forwarding — avoids a heap allocation per incoming MIDI event
    // on the render thread (invariant 3), mirroring LiveMIDIEmitter's scratch. Single render thread,
    // handleIncoming is not reentrant, so one shared buffer is safe.
    private var passthroughScratch = [UInt8](repeating: 0, count: 3)
    // §item 11 INPUT CABLES (eventList/UMP path): scratch the UMP→legacy parse writes into before
    // handoff to handleIncoming. Same single-render-thread, non-reentrant safety as passthroughScratch.
    private var umpScratch = [UInt8](repeating: 0, count: 3)
    // a8 hang fix (2026-07-25): the passthrough echo is note-balanced through this gate so a note-OFF is
    // forwarded whenever its ON was — even if playing/audition flipped in between (else = a stuck note).
    private var passthroughGate = PassthroughGate()
    // a8 assert-on-silence: the render thread self-HEALS (all-notes-off) and records the episode as plain numbers in
    // KernelDiag; the human os_log now happens OFF the render thread (the VC poll, edge-triggered on `panics`) so a
    // persistent violation can't crackle the audio thread. DEBUG additionally traps into the freshly-built corpse
    // (flip `hardTrapOnStuckNote` to keep testing THROUGH one). RELEASE never traps — never crash a gig.
    #if DEBUG
    private static let hardTrapOnStuckNote = true
    #endif
    // §a8b PLAYING hung-note net: samples the LIVE input has been continuously empty while playing (no armed
    // latch, no audition). The debounce clock for `playingSilenceLeak`; reset to 0 the moment input returns.
    private var emptyInputSamples: Int64 = 0
    // §4b THE FADER-KILL — a velocity fader dragged to its BOTTOM silences that emitter entirely (momentary,
    // ephemeral). Race-safe: single main-thread writer, render reads an aligned byte/bool.

    func euclideousRiffPositions() -> [Int] { router.euclideousRiffPositions() }   // each of Euclideous's 4 lanes' own riff-advance step, polled (Paul 2026-10-06)
    func euclideousRiffWalkState() -> [Int64] { router.euclideousRiffWalkState() }   // the live hit-ordinal each lane's walk last advanced on, for the main-thread cycle prediction (Paul 2026-10-12; simplified from a 3-field tuple once DRUNK was removed, 2026-10-13)
    func euclideousMaskPositions() -> [Int] { router.euclideousMaskPositions() }   // each lane's own mask position, polled — hit-driven, not a self-clock (Paul 2026-10-11 bugfix)
    func euclideousRiffLivePool() -> [UInt8] { router.euclideousRiffLivePool() }   // the ascending notes currently feeding the riff's own pool, polled (Paul 2026-10-08)
    var noteRollNow: UInt64 { router.rollRing.now }                                    // EMITTER TOGGLES §4.7: the Controller's row reads them too, from a place of its own
    func readNoteRoll(from place: inout UInt64) -> [NoteRollRecord] { router.rollRing.read(from: &place).records }
    func drainNoteRoll() -> [NoteRollRecord] { router.rollRing.drain() }              // CARD BACKS §5: the notes struck since the last poll (main thread; the ring is single-consumer)
    func drainGridChanceEvents() -> [GridChanceEvent] { router.gridChanceEventRing.drain() }   // GRID CHANCE amd 2 §1: the chance rolls since the last poll (main thread; single-consumer)
    func euclideousSourceStatus() -> Router.EuclideousSourceStatus {   // SOURCES STACK ferry (2026-10-26): lane-1's source status, polled
        var s = router.euclideousSourceStatus()
        s.midiNoteOnCount = euclideousMidiNoteOnCount   // HEADER STATUS §1.2b: the MIDI-IN note-on counter (edge-captured here, where incoming MIDI is parsed)
        return s
    }
    func euclideousAnswerStatus() -> [EuclideousAnswerLaneStatus] { router.euclideousAnswerStatus() }   // ANSWER (2026-11-02): each lane's running cycle (the phase bar), on the same 30 Hz poll
    func euclideousLanePoolStatus() -> [EuclideousLanePoolStatus] { router.euclideousLanePoolStatus() }   // ANSWER (2026-11-02): each lane's pool as it is choosing from it (the POOL tab's NOW row), same poll
    func euclideousNoteViewEvents() -> [[Router.EuclideousNoteViewEventSnapshot]] { router.drainEuclideousNoteViewEvents() }   // NOTE VIEW's per-lane event queue, drained (Paul 2026-10-10)
    func euclideousLanesSeqStep() -> Int { router.euclideousLanesSeqStep() }   // the LANES sequencer's current step, polled (2026-10-14 sequencer panel ferry)
    func euclideousRiffsSeqStep() -> Int { router.euclideousRiffsSeqStep() }   // the RIFFS sequencer's current step, polled (2026-10-14)
    // `euclideousPlayingRiffIndex()` forwarder deleted 2026-10-18 (adversarial review) — zero callers
    // left once the ferry dropping the looper also dropped the editing-vs-playing distinction it served.

    private var busChannels: [UInt8] = [1, 2, 3, 4]                           // CONTROLLER ROUTING (v1): per-output stamp channels (for the re-stamp forward)
    private var ignoreAllNotesOff = true     // INPUT (Paul 2026-09-06): mirror of box.ignoreAllNotesOff — suppress a source's CC120/123 wiping the live pool
    // NOTE MONITOR (Paul 2026-08-29): raw held notes are NOT echoed to the output — a CELL is the sole note source, so a
    // fresh instance (nothing selected) is SILENT. Default OFF; kept as a flag so a soundcheck toggle can re-enable it.
    private let noteMonitorPassthrough = false
    // SOUNDING SNAPSHOT (duration): per receiver, the velocities of the notes CURRENTLY HELD in the pool that
    // pass its filter. Refreshed each render into a fixed buffer (display-only, best-effort like the meters);
    // the UI reads it so a held-chord line/mark shows WHILE the chord is down and vanishes on release. A muted
    // receiver (filter ≥ 17) matches nothing → empty, as it should.
    // FLATTENED to 4×12 VALUE arrays (index i*12+k) — NOT nested [[UInt8]] (Paul 2026-08-24, code-review CR-1). A nested
    // array's per-element render write (`recvHeldVel[i][k] = v`) churns the INNER buffer's refcount while the ~4Hz poll
    // reads that same inner slot → the documented SIGTRAP freelist-corruption race. A flat value array has no inner-array
    // ARC, so the only residual race is a benign torn value (a stale meter byte). Mirrors the Router's flat feeds.

    private let pool = NotePool()       // the source (§2.5), fed by incoming MIDI
    private var windowFirstSample: Int64 = 0, windowLastSample: Int64 = 0   // this render window, for dating its notes
    private var framesHeard: Int64 = 0, windowFirstFrame: Int64 = 0         // …on a count of our own, which never jumps or goes back as a host's sample clock may
    private(set) var euclideousMidiNoteOnCount: UInt32 = 0   // HEADER STATUS §1.2b: monotonic MIDI-IN note-on edges (render thread writes, main thread reads — a stale/torn read only delays the lamp by a poll, harmless)
    private let router = Router()       // grid → emission (§2/§7)

    #if DEBUG
    // CHAOS ORACLE — the render side builds a full MIDI-CHAIN DUMP when silence looks SUSPICIOUS (playing + held +
    // routed path, yet nothing sounding), stashed for the main-thread driver to read + log. Built ONCE at the streak
    // threshold (rare) so the string alloc never hits the steady hot path. `chaosActive` gates it to a live session.
    #endif
    private let liveEmitter = LiveMIDIEmitter()   // the AUMIDIOutputEventBlock adapter (emission seam)
    // THE REEL-TO-REEL (Paul 2026-08-18): the deck (record/replay), the recording tap wrapping liveEmitter, and the
    // one-shot toggle from the UI (consumed on the render thread — same cross-thread pattern as panicRequested).
    let reel = ReelDeck(keepsHistory: false)      // (no ring of old passes: nobody reads it; 8 MB an instance)
    private let reelTap = ReelTap()
    // THE SESSION TAPE (reel phase 1b, 2026-10-25): everything the output sends since the first play, alongside the deck's 64-pass ring. The render thread writes through `tapeRecorder`; the main thread drains and reads `tape`.
    let tape = SessionTape()
    private let tapeRecorder: TapeRecorder
    // REEL PHASE 1c (REEL-2): while a pass replays, the live engine keeps RUNNING — its output goes to `reelSilentTap` (the tape hears it, the host does not) so the session tape has no hole and the engine is exactly where it
    // would have been when the user hands back to live. `reelFlushTap` is for the flush at the moment replay starts: the host DOES get those note-offs (the live notes must end), and so does the tape. Neither touches the deck.
    func tapeSetOrigin(_ tick: Int) { tapeRecorder.setOrigin(tick: tick) }   // main thread, before the first window: continue a restored session's clock
    func tapeHeadTick() -> Int { tapeRecorder.head.load(ordering: .relaxed) }     // any thread: how far the tape is recorded
    private let reelSilentTap = ReelTap()
    private let reelFlushTap = ReelTap()
    // REEL LOOPS (2026-12-23, `Docs/reel-loops.md` §4): the loop player, and `wire` — the last stop before the host for the live engine and the loop alike. It knows which keys the host is holding, so a change-over ends exactly those.
    let looper = ReelLooper()
    private let wire: ReelWire
    init() {
        tapeRecorder = TapeRecorder(writer: tape.writer)
        wire = ReelWire(liveEmitter)
        reelTap.recorder = tapeRecorder
        reelSilentTap.recorder = tapeRecorder
        reelFlushTap.recorder = tapeRecorder
        reelTap.out = wire
        reelFlushTap.out = wire
    }
    private var reelToggle = false
    private var reelExitFlush = false
    private var reelLastPass = Int.min
    private var reelTempoStored = 120.0
    private var reelStopRequest = false                             // control thread: stop replay → resume live
    private var reelBrowsing = false                                // the PASS BROWSER pop-up is open → freeze the history tape
    private var reelRecordFromStart = false                         // was the in-progress pass recorded from its start? (only such passes file)
    private var reelStoppedFlush = false                            // host transport stopped WHILE replaying → the loop's ringing notes have been closed once (see the transport-stop handler below). Reset when the host plays again.
    func reelSetBrowsing(_ on: Bool) { reelBrowsing = on }          // control thread: pop-up opened/closed
    func reelTouch() { reelToggle = true }                          // control thread: request a state toggle
    /// 0 live · 1 counting in to a loop · 2 a loop (or a legacy pass) has the output. Any thread.
    func reelStateValue() -> Int {
        let r = looper.report()
        return r.looping || reel.state == .replaying ? 2 : r.counting || reel.state == .armed ? 1 : 0
    }
    // THE PASS BROWSER (Paul 2026-08-19): the pop-up reads the ring + selected roll; taps select+replay / stop (deferred to render).
    func reelPassNumbers() -> [Int] { reel.passNumbers() }
    func reelPassSignatures() -> [UInt64] { reel.passSignatures() }   // per-pass content hash (aligned with passNumbers) → REMOVE DUPLICATES
    func reelPassCounter() -> Int { reel.passCounter }                // monotone completed-pass count → per-pass STATE capture (Paul #5)
    func reelSelectedRoll() -> [ReelDeck.Note] { reel.selectedRoll() }   // read-only value copy — safe off the render thread (see BUILD reel note)
    func reelSelectedPassNo() -> Int { reel.selectedPassNo }
    func reelStageLoop(_ events: [ReelDeck.Ev], cycle: Double, pass: Int) -> Bool { reel.stageLoop(events, cycle: cycle, pass: pass) }   // main thread: pin + replay this pass (adopted by the next render window)
    func reelStopReplay() { reelStopRequest = true }
    func reelCycleValue() -> Double { reel.loopCycle }              // the SELECTED pass's length in beats (piano-roll x-axis + export) — not the live rate
    /// EXPORT (step 2): the recorded pass as SMF files — the A–D "sum" plus a per-emitter stem for each that has events.
    // (reelExport() — the whole-pass SMF export — was removed 2026-08-27; superseded by reelExportRange, its only path.)
    /// EXPORT a pass RANGE × an output SELECTION (Paul 2026-08-26). emitterMask == 0 ⇒ the MASTER (the A–D sum) as one file;
    /// else one stem per selected output (A = bit0 … D = bit3). Each file is the passes [lo,hi] concatenated into one phrase.
    func reelExportRange(fromPass lo: Int, toPass hi: Int, emitterMask: UInt8) -> [(name: String, data: Data)] {
        let ppq = 480
        var files: [(name: String, data: Data)] = []
        if emitterMask == 0 {   // MASTER — the A–D sum
            let (evs, total) = reel.exportRangeEvents(fromPass: lo, toPass: hi, cables: Set((1...FourfoldPorts.outputCount).map { UInt8($0) }))
            if !evs.isEmpty { files.append((name: "Fourfold-All.mid", data: MidiFile.encode(events: evs, bpm: reelTempoStored, ppq: ppq, loopBeats: total))) }
        } else {                // the SELECTED output stems
            for i in 0..<FourfoldPorts.outputCount where (emitterMask & (1 << UInt8(i))) != 0 {
                let (evs, total) = reel.exportRangeEvents(fromPass: lo, toPass: hi, cables: [UInt8(i + 1)])
                if !evs.isEmpty { files.append((name: "Fourfold-\(FourfoldPorts.shortName(cable: i + 1).capitalized).mid", data: MidiFile.encode(events: evs, bpm: reelTempoStored, ppq: ppq, loopBeats: total))) }
            }
        }
        return files
    }
    func reelRangeRoll(fromPass lo: Int, toPass hi: Int) -> (notes: [ReelDeck.Note], cycle: Double) {
        let r = reel.rangeRoll(fromPass: lo, toPass: hi); return (r.notes, r.totalBeats)   // read-only value copy — safe off the render thread while browsing freezes the tape
    }
    private func reelBlanketOff(out: MIDIEmitter?) {                // CC120 + CC123 on every channel × cable — kills the loop's ringing notes on stop
        for cable in UInt8(0)...UInt8(FourfoldPorts.outputCount) { for ch in UInt8(0)..<16 {
            out?.emit(sampleTime: renderSampleImmediate, cable: cable, 0xB0 | ch, 120, 0)
            out?.emit(sampleTime: renderSampleImmediate, cable: cable, 0xB0 | ch, 123, 0)
        } }
    }

    // reset() arrives on the CONTROL thread (the AU's reset:, e.g. AUM disabling the plugin) and must NOT mutate the
    // render-shared state (pool / voices / router arrays) there — it races the render thread → a malloc crash (device
    // 2026-08-10). So it only FLAGS; the flush runs at the top of render() on the render thread (performReset below).
    private var pendingReset = false
    func reset() { pendingReset = true }
    private func performReset() {
        pool.reset()
        liveEmitter.out = midiOut       // pick up the current host block before flushing
        router.allNotesOff(atSample: renderSampleImmediate, out: wire)           // flush any hung notes
        looper.reset(wire: wire); tapeRecorder.endRun()                          // REEL LOOPS: …the loop's too (it plays on, or counts on); on the tape the run ends here, and with it every note
        reel.clear(); reelLastPass = Int.min; reelStoppedFlush = false           // THE REEL-TO-REEL: drop the tape on reset
        for r in doorRings { r.clearLoop() }; replayEngagedMask = 0; replayCatchToggle = 0   // REPLAY: drop each door's loop + disengage on reset
        fileMask = 0; fileClipGen = .max                                         // FILE: force a reload of clips from the box on the next render
        router.reset()                  // deferred inside the Router too — applied by the process() call this render makes
    }

    // MARK: - render

    func render(timestamp: UnsafePointer<AudioTimeStamp>,
                frameCount: AUAudioFrameCount,
                events: UnsafePointer<AURenderEvent>?) {

        guard let box = store?.acquire() else { return }
        #if DEBUG
        renderTimes.begins(with: box.generation)
        defer { renderTimes.has(landed: router.sceneLandedToken) }
        #endif
        // HOST VALUE GUARD (crash-trap trace, 2026-12-13): the window's sample time is the host's Float64 and reaches three `Int64(…)`
        // conversions on this thread (the reel window, the silence check and the Router's window start) — each a Release TRAP on NaN,
        // ±∞ or a magnitude past Int64, and a trap here is the extension dying. A usable value passes through unchanged (so nothing a
        // real host sends is altered); anything else is dated from where the last window ended, so time keeps moving forward.
        let hostSampleTime = timestamp.pointee.mSampleTime
        let sampleTimeNow: Float64 = (hostSampleTime.isFinite && abs(hostSampleTime) < Kernel.maxSaneSampleTime) ? hostSampleTime : sampleTimeFallback
        sampleTimeFallback = sampleTimeNow + Float64(frameCount)
        if pendingReset { pendingReset = false; performReset() }   // deferred reset — runs on the render thread (no race with the control-thread reset())
        busChannels = box.busChannels                   // CONTROLLER ROUTING: per-emitter stamp channels
        ignoreAllNotesOff = box.ignoreAllNotesOff        // INPUT: don't let a source's CC120/123 flood wipe the live pool (Paul 2026-09-06)
        diag.renderCount &+= 1
        diag.snapshotGen = box.generation
        liveEmitter.out = midiOut       // sync the emission seam to the current host block, this render

        // A real document edit published a fresh snapshot → drop render-side overrides. Must run
        // BEFORE this render's parameter events are applied (§7).
        router.refreshOverrides(forGeneration: box.generation)

        // ---- transport & musical context (derived every render) ----
        var playing = false
        var beatPos = 0.0
        var tempo = 120.0
        if let ts = transportState {
            var flags = AUHostTransportStateFlags()
            _ = ts(&flags, nil, nil, nil)
            playing = flags.contains(.moving)
        }
        // FERRY (2026-10-14 §3, "sequencer step length"): `tsNum`/`tsDen` (the host's real time signature)
        // were ALREADY being read from the musical context block every render — then discarded. Nothing
        // downstream had any way to learn the host's real bar length, so Euclideous's own LANES/RIFFS
        // sequencer silently fell back to the GRID's own geometry (8 columns × the scene's stepRate) as a
        // stand-in for "one bar" — correct only by coincidence at one specific stepRate. `beatsPerBar` is
        // this engine's own beat unit (quarter notes, matching `tempo`'s BPM convention throughout this
        // file) — `tsNum` beats of `1/tsDen` each converts to `tsNum × 4/tsDen` quarter notes (e.g. 4/4 → 4,
        // 3/4 → 3, 6/8 → 3). Defaults to 4.0 (common time) when the host doesn't report a usable signature,
        // matching every other "unexpected ⇒ benign" default in this file.
        var beatsPerBar = 4.0
        // `sampleOffsetToNextBeat` was previously read and DISCARDED here — the same read-then-throw-away
        // shape as the tsNum/tsDen bug the 2026-10-14 ferry fixed. It is now used (below) purely as a
        // read-only cross-check on `beatPos`'s own precision; it does not alter any timing decision.
        var beatRefOffsetToNextBeat = -1
        if let mc = musicalContext {
            var bpm = 0.0, beat = 0.0
            var tsNum = 0.0; var tsDen: Int = 0; var sampleOffset: Int = 0; var measureBeat = 0.0
            if mc(&bpm, &tsNum, &tsDen, &beat, &sampleOffset, &measureBeat) {
                // BUG HUNT 2026-12-12: a host that hands back NaN / ∞ / an absurd value must never reach an `Int(…)` on this thread (a trap = the
                // extension dies). Non-finite or out-of-range ⇒ the same benign defaults as "not reported"; every sane value passes through unchanged.
                tempo = (bpm > 0 && bpm <= 4000) ? bpm : 120            // NaN and +∞ fail the comparisons
                if beat.isFinite, abs(beat) < 1e12 { beatPos = beat }    // else keep this render's default position
                beatRefOffsetToNextBeat = sampleOffset
                if tsNum > 0, tsNum <= 256, tsDen > 0, tsDen <= 256 { beatsPerBar = tsNum * 4.0 / Double(tsDen) }
            }
        }
        if playing, !diag.playing { diag.transportStarts &+= 1 }
        diag.playing = playing; diag.beat = beatPos; diag.tempo = tempo; diag.beatsPerBar = beatsPerBar
        // See KernelDiag.beatRefErrorSamples: does the host's own "samples to the next beat" agree with the
        // fractional part of the beat position it handed us in the same call?
        diag.beatRefFrames = Int(frameCount)
        if beatRefOffsetToNextBeat >= 0, tempo > 0, sampleRate > 0 {
            let samplesPerBeat = sampleRate * 60.0 / tempo
            let fracIntoBeat = beatPos - beatPos.rounded(.down)
            let expectedToNextBeat = (1.0 - fracIntoBeat) * samplesPerBeat
            diag.beatRefErrorSamples = Double(beatRefOffsetToNextBeat) - expectedToNextBeat
            diag.beatRefValid = true
        } else {
            diag.beatRefErrorSamples = 0
            diag.beatRefValid = false
        }

        // ---- event list: MIDI + parameter events ----
        // HOLD AT THE RELEASE (2026-12-23): each note is dated by its own event, inside this window — an event sent "immediately" carries a sentinel far in the past and counts as the window's first sample.
        // The date is this kernel's own count of frames (review 2026-12-24): two releases are compared with each other, and a host's clock may go back with the song between them.
        windowFirstSample = Int64(sampleTimeNow); windowLastSample = windowFirstSample + Int64(max(1, frameCount)) - 1
        windowFirstFrame = framesHeard; framesHeard &+= Int64(frameCount)
        let euProcs = box.cells[Snap.euclideousRow].procs
        pool.listen = euProcs.isEmpty ? 0xFFFF : euProcs[0].globalSrcChanMask
        var ev = events
        while let e = ev {
            // Read each event as the one struct it is, NOT through `e.pointee.<member>`: AURenderEvent is a union, and Swift copies the WHOLE union (296 bytes) to read any member — more than the host allocated for a 24-byte MIDI event, so
            // the copy ran off the end of the event (AddressSanitizer: heap-buffer-overflow READ of 296, found 2026-10-25 by the soak). Every event begins with the same header.
            let raw = UnsafeRawPointer(e)
            let head = raw.assumingMemoryBound(to: AURenderEventHeader.self).pointee
            switch head.eventType {
            case .MIDI:
                let midi = raw.assumingMemoryBound(to: AUMIDIEvent.self).pointee
                withUnsafeBytes(of: midi.data) { raw in
                    let bytes = raw.bindMemory(to: UInt8.self)
                    let length = Int(midi.length)
                    if length >= 1 {
                        // §item 11 INPUT CABLES: map the host cable (0-based) to 1-based (cables 1–4);
                        // a single-input host delivers cable 0 → 1, which ANY receivers hear unchanged.
                        let eventCable = Int(midi.cable) + 1
                        handleIncoming(bytes: bytes, length: length,
                                       sampleTime: midi.eventSampleTime,
                                       playing: playing, cable: eventCable)
                    }
                }
            case .midiEventList:
                // §item 11 INPUT CABLES — the UMP / MIDI-2.0 path. Hosts that negotiate the eventList
                // protocol deliver events here instead of .MIDI; the UMP GROUP is the cable equivalent.
                // Walk the list IN PLACE (never copy — MIDIEventList is variable-length; a value copy
                // would drop trailing packets), decode each Channel-Voice message to legacy bytes.
                let ts = head.eventSampleTime
                if let listPtr = e.pointer(to: \.MIDIEventsList.eventList) {
                    var pkt = listPtr.pointer(to: \.packet)!
                    for _ in 0..<Int(listPtr.pointee.numPackets) {
                        processUMPPacket(pkt, sampleTime: ts, playing: playing)
                        pkt = UnsafePointer(MIDIEventPacketNext(UnsafeMutablePointer(mutating: pkt)))
                    }
                }
            case .parameter, .parameterRamp:
                // NO RENDER-SIDE PARAMETER ROUTE (crash-trap trace, 2026-12-13). Fourfold's host parameters reach the document on the
                // MAIN thread only (FourfoldParam.swift, ratified 2026-11-16: "NO render-side route"). This case still forwarded the
                // event to the Router's legacy 8x8 override slots, whose addresses 0 and 1 (step rate, swing) are Fourfold's Key Root
                // and Key Scale: a host that SCHEDULES automation for either one wrote the value into those slots, and an infinite or
                // huge value then reached `Int(over(0, -1).rounded())` on this thread (a Release trap). (An ordinary value made no
                // difference to the output of the default session when measured, 2026-12-13.) Dropped — a scheduled parameter event
                // does nothing here, as the design says. (`Router.applyParamEvent` itself stays, for the Router tests.)
                break
            default:
                break
            }
            ev = UnsafePointer(head.next)
        }

        // ---- THE REEL-TO-REEL: record/replay the emitter output (Paul 2026-08-18) ----
        // The pass length = 8 columns at the EFFECTIVE clock. ROW 8 HALFTIME scales the column clock (box.clockScale:
        // ÷2 ⇒ 2.0, so a bar is twice as long), so the reel must scale too — else it chops passes (+ exports the loop)
        // at the WRONG length under half/double speed and the MIDI comes out garbled (Paul 2026-08-24).
        let reelCycleBeats = Double(Snap.cols) * box.stepBeats
        let reelBps = sampleRate > 0 ? tempo / 60.0 / sampleRate : 0
        renderWindowBeats = Double(frameCount) * reelBps   // this block's beat span — the FREE-RUN clock's per-window advance (Kernel.swift ~438). The Step-4 fork (2026-10-24) dropped this assignment with the reel-capture code it sat beside (8x8 keeps it at AUExtension/Kernel.swift:920), leaving `renderWindowBeats` stuck at 0, which FROZE free-run (KEEP PLAYING while the host is stopped) at beat 0. Restored 2026-10-31.
        let reelWinStart = Int64(sampleTimeNow)
        if reelToggle {                                            // a touch: off→armed · armed→off · replaying→off(+flush)
            reelToggle = false
            switch reel.state {
            case .off: reel.state = .armed
            case .armed: reel.state = .off
            case .replaying: reel.state = .off; reelExitFlush = true
            }
        }
        // TRANSPORT STOP. A replaying pass STAYS pinned across a stop so the next PLAY resumes IT (not the live Euclid): the
        // host beat freezes while stopped, so the replay simply pauses (`reel.replay` is gated on `playing` below) and the loop's
        // ringing notes are closed ONCE here. Only the never-started `.armed` auto-loop resumes live on stop. The explicit exits
        // (the reel toggle, reelStopRequest, closing the browser) still return to live. (Paul 2026-11-01: stop+restart replayed live.)
        if !playing {
            switch reel.state {
            case .armed: reel.state = .off; reelExitFlush = true                       // armed but never reached a boundary → resume live
            case .replaying: if !reelStoppedFlush { reelExitFlush = true; reelStoppedFlush = true }   // close the loop's ringing notes once; STAY replaying so restart resumes the pinned pass
            case .off: break
            }
        } else {
            reelStoppedFlush = false
        }
        if reel.adoptStagedLoop() {                                // a PASS was picked (REEL PHASE 1c: built from the session tape on the main thread and staged): it is pinned now — REPLAY NOW (replace live output)
            if reel.state == .replaying { reelBlanketOff(out: liveEmitter) }   // PASS→PASS switch: the OLD loop's notes sound on liveEmitter and are NOT router-tracked, so externalFlush can't close them → blanket them off here (else they hang, Paul 2026-11-01)
            reel.state = .replaying; router.externalFlush(box: box, atSample: renderSampleImmediate, out: reelFlushTap)   // reel REPLACES live output (externalFlush also clears glide/mod — Finding 1: no process() edge here) → flush the live WIRE/bypass monitor too (reconcileBypass is skipped during replay, so it can't close them → hung notes, Paul 2026-08-24)
        }
        if reelStopRequest {                                       // the replay was stopped: resume live, drop the pin
            reelStopRequest = false
            if reel.state == .replaying { reel.state = .off; reelExitFlush = true }
            reel.clearSelection()
        }
        reelTempoStored = tempo                                     // remembered for EXPORT (the loop length is now per-pass: reel.loopCycle)
        reel.cycleBeats = reelCycleBeats                            // the pass browser closes open notes in the roll at this length
        // THE HISTORY FREEZES while you're IN reel-to-reel (Paul 2026-08-19): the browser open OR a pass replaying → the
        // tape stops writing, so the pass list stays a stable snapshot. Recording resumes on the NEXT full pass on exit.
        let reelFrozen = reelBrowsing || reel.state == .replaying || looper.isLooping
        let reelPass = playing ? Int((beatPos / max(0.0001, reelCycleBeats)).rounded(.down)) : Int.min
        if playing, reelPass != reelLastPass {                     // pass boundary
            if reelRecordFromStart && !reelFrozen { reel.promote() }   // file ONLY a pass recorded start→finish, uninterrupted by reel mode
            if reel.state == .armed { reel.state = .replaying; router.externalFlush(box: box, atSample: renderSampleImmediate, out: reelFlushTap) }   // armed→replaying (externalFlush also clears glide/mod — Finding 1: no process() edge here): flush the live WIRE/bypass monitor too (see above)
            reel.startPass(pass: reelPass); reelLastPass = reelPass
            reelRecordFromStart = playing && !reelFrozen           // will the NEW pass record from its start? (partial/frozen passes never file)
        }
        if reelExitFlush { reelExitFlush = false; reelBlanketOff(out: liveEmitter) }
        reelTap.deck = reel
        reelTap.recording = playing && !reelFrozen
        reelTap.base = beatPos; reelTap.beatsPerSample = reelBps; reelTap.cycleBeats = reelCycleBeats; reelTap.windowStart = reelWinStart
        // REEL LOOPS §4: the looper decides how much of the live engine is heard this window — all of it, none, or up to the sample a loop starts on. The wire sends by that and the tape records by it (§2.6). The loop's own notes go
        // out after the Router's (below).
        let reelWinBeats = Double(frameCount) * reelBps
        let run = tapeRecorder.follow(playing: playing, beatPos: beatPos, windowBeats: reelWinBeats, barBeats: beatsPerBar)
        let loopWindow = ReelLooper.Window(playing: playing, beat: beatPos, beats: reelWinBeats, barBeats: beatsPerBar, sample: reelWinStart, frames: Int64(frameCount), beatsPerSample: reelBps, run: run, running: playing || freeRunActive)
        looper.begin(loopWindow, wire: wire, shut: router.gateForReel(emitterWord, playing: playing, beatPos: beatPos, beatsPerSample: reelBps, frames: Int64(frameCount), sampleRate: sampleRate))
        tapeRecorder.beginWindow(run, playing: playing, beatPos: beatPos, windowBeats: reelWinBeats, tempo: tempo, cycleBeats: reelCycleBeats, sampleStart: reelWinStart, beatsPerSample: reelBps, barBeats: beatsPerBar, hearing: wire.hearing)
        if tapeRecorder.resumed { wire.eachStanding { tapeRecorder.stand(cable: $0, $1, $2, $3) } }      // the tape picks up after a loop: what the live engine holds, and where it has its controllers
        if looper.isLooping, panicRequested || euclideousAllNotesOffRequested {      // the Router's own PANIC and ALL NOTES OFF are not heard while a loop has the output: the host must get them all the same
            wire.releaseAll(atSample: renderSampleImmediate)
            if panicRequested { router.panicControllers(atSample: renderSampleImmediate, out: liveEmitter) } else { router.outputNotesOff(atSample: renderSampleImmediate, out: liveEmitter) }
        }

        // FREE-RUN CLOCK: host stopped + an effective note held (live OR latched — latch/hold/keys honoured) ⇒ advance the
        // plugin's own beat and drive the scene as if playing; stop + FLUSH when the pool empties (no stuck notes). The
        // router sees a start-edge (scene reset) on begin. Byte-identical while the host plays (the guard is `!playing`).
        // GATED (Paul 2026-08-27, FERRY-strike-anchor ①): `freeRunEnabled` is now driven by BuildPage.buildPublishScene()
        // from the active play mode (PLAY THIS MIDI CHAIN / PLAY THIS PART / START THE PLAY GRID) — all off ⇒ this whole
        // block is inert ⇒ stopped is silent. It was a blanket-true-on-BUILD (the reverted held-note internal transport).
        var rPlaying = playing, rBeat = beatPos
        if playing { hostHasPlayed = true }
        if freeRunEnabled && !playing {
            // …and a chord HOLD or LATCH keeps is held too, for as long as the switch is on: it used to go silent when the grace below ran out, though the page still showed it (review 2026-12-24). It only carries on: with nothing under the fingers it starts nothing.
            // Only until the host has started once, as was meant. With the window closed nobody halts this clock at a host stop (the page does it), and keys still down as the host stopped set it going: without end, once HOLD or LATCH had their chord (2026-12-28).
            let effHeld = pool.count > 0 || freeRunActive && !hostHasPlayed && euProcs.first?.euclideousHoldLatchMode != nil && router.euclideousHoldKept > 0
            // DEBOUNCE + CONTINUOUS BEAT (Paul 2026-09-07 — the "drops passes" amplifier): free-run must NOT stop the instant
            // the effective-held set reads empty for a single render. With a STACCATO source the live pool is empty between
            // chords, so effHeld leans entirely on the frozen HOLD pool; a one-render blink there would otherwise stop+flush
            // AND reset freeRunBeat to 0, restarting the grid at column 0 and dropping the rest of the pass. So: keep the beat
            // ADVANCING (never reset mid-run) and only truly stop after the held set has been empty for a GRACE window. A held
            // HOLD chord keeps effHeld true throughout, so this only ever absorbs a transient.
            freeRunEmptyStreak = effHeld ? 0 : (freeRunEmptyStreak &+ Int64(frameCount))
            let graceSamples = Int64(sampleRate * 0.5)   // ~0.5 s — far longer than a staccato gap / a capture blink, far shorter than "input stopped"
            if effHeld || (freeRunActive && freeRunEmptyStreak <= graceSamples) {
                if !freeRunActive { freeRunActive = true; freeRunBeat = 0; freeRunEmptyStreak = 0 }   // COLD start only → beat 0; a within-grace blink carries the beat (no column-0 restart)
                freeRunBeat += renderWindowBeats
                rPlaying = true; rBeat = freeRunBeat
            } else if freeRunActive {                    // grace elapsed with no input → genuinely stop + flush
                freeRunActive = false; freeRunBeat = 0; freeRunEmptyStreak = 0
                router.externalFlush(box: box, atSample: renderSampleImmediate, out: wire)   // Finding 1: flush glide/mod too (no process() edge here → stale glide slot otherwise)
            }
        } else if freeRunActive {   // host started, or free-run disabled mid-run → stop + flush the free-run notes (immediate — NOT debounced; hand the clock back at once)
            freeRunEmptyStreak = 0
            freeRunActive = false; freeRunBeat = 0
            router.externalFlush(box: box, atSample: renderSampleImmediate, out: wire)   // Finding 1: flush glide/mod too (no process() edge here → stale glide slot otherwise)
            // FIRST-HIT-AT-START (Paul 2026-11-30): if the HOST transport is what just started, `playing` stayed true across the
            // whole free-run, so the Router would see no play-edge and the host's first hit (step 0 at beat 0) would be DEDUPED
            // against the free-run's last fired tick. Force the Router to restart cleanly for this window. (If instead free-run
            // was merely disabled while the host stays stopped, `playing` is false and the Router sees its own stop edge below.)
            if playing { router.forceTransportStartEdge() }
        }
        diag.beat = rBeat            // EFFECTIVE beat (host OR free-run) → UI beat-driven playheads work while the host is stopped (Paul 2026-08-29)
        diag.effectivePlaying = rPlaying   // host OR free-run actually running → the UI shows "playing" only when sound is really happening (Paul 2026-09-04)
        // REPLACE the live output with the recorded loop — but keep the live engine running underneath, silently (REEL PHASE 1c): the session tape goes on recording what it plays.
        let replayingLoop = reel.state == .replaying && reel.hasLoop
        if replayingLoop && playing {   // EMIT the loop only while the transport runs — the host beat is frozen when stopped, so a paused replay stays SILENT (and ready to resume on restart); the live Euclid underneath keeps going to the SILENT tap below
            reel.replay(beatPos: beatPos, windowBeats: Double(frameCount) * reelBps, cycleBeats: reel.loopCycle,   // loop at the SELECTED pass's own length, not the live rate
                        beatsPerSample: reelBps, windowStart: reelWinStart, out: liveEmitter)
        }
        do {
        // ---- hand off to the router (columns, arp, emission, note tracker) — output through the recording tap ----
        #if DEBUG
        // DEVICE LOG (walk-tags ferry 2026-10-15): stamp the window's first sample on the CACurrentMediaTime timeline so
        // the Router can date each note-on for the page's "HIT lane step t" line. Debug builds only; two scalar writes.
        router.debugWindowHostSeconds = timestamp.pointee.mFlags.contains(.hostTimeValid) ? debugHostSeconds(timestamp.pointee.mHostTime) : 0
        #endif
        lastFrames = Int(frameCount)
        router.processScenes(staged: store?.acquireStaged(), sceneLive: sceneLive, box: box, pool: pool,
                        playing: rPlaying, beatPos: rBeat, tempo: tempo, beatsPerBar: beatsPerBar,
                        sampleRate: sampleRate,
                        timestampSample: sampleTimeNow,
                        frameCount: frameCount, laneMask: laneMask,
                        panic: panicRequested,
                        euclideousAllNotesOff: euclideousAllNotesOffRequested,
                        euclideousSoloLive: euclideousSoloLive,
                        euclideousPartSoloLive: euclideousPartSoloLive, euclideousSoloHeld: euclideousSoloHeldLive,
                        euclideousPendingRolls: euclideousPendingRolls,
                        euclideousHoldOverrides: euclideousHoldOverrides,
                        euclideousLockLive: euclideousLockLive,
                        euclideousTestLive: euclideousTestLive,
                        euclideousKitAudWord: euclideousKitAudWord,
                        euclideousCCPreviewWord: euclideousCCPreviewWord,
                        euclideousNotesAuditionLive: euclideousNotesAuditionLive,
                        euclideousDrumHoldLive: euclideousDrumHoldLive,
                        euclideousDrumAuditionLive: euclideousDrumAuditionLive,
                        euclideousRiffColumnHold: euclideousRiffColumnHold,
                        euclideousRiffRankHold: euclideousRiffRankHold,
                        euclideousStackRankHold: euclideousStackRankHold,
                        euclideousLoopLo: euclideousLoopLo, euclideousLoopHi: euclideousLoopHi,
                        sceneFlush: flushRequested, hostPlaying: playing, emitterWord: emitterWord,
                        out: replayingLoop ? reelSilentTap : reelTap, diag: &diag)   // → reelTap (reel + session tape) → wire → liveEmitter; or, while a PASS replays, the silent tap (session tape only)
        }
        looper.play(loopWindow, wire: wire)      // REEL LOOPS §4: after the Router, so the window the loop starts in goes out in time order
        tapeRecorder.endWindow()
        diag.reelState = reelStateValue()
        panicRequested = false          // master panel PANIC is a one-shot — consumed by this render's flush
        euclideousAllNotesOffRequested = false   // one-shot — consumed by this render's flush
        flushRequested = false          // MULTI-SCENE scene-switch flush is a one-shot too

        // ---- a8 ASSERT-ON-SILENCE net: when nothing legitimately sounds (stopped, no held input, no
        //      audition), any lingering router voice or passthrough echo is a STUCK NOTE. Force silence —
        //      safe by construction here (nothing real is playing) — and count the self-heal for the poll.
        //      EFFECTIVE-PLAYING (Paul 2026-08-26): use `rPlaying`, not the host `playing` — during the FREE-RUN
        //      clock the engine drives voices while the host is STOPPED (from a latched/held chord, so the LIVE
        //      pool can be empty). Checking the host flag falsely fired this hard invariant on free-run (crash).
        diag.passthroughHeld = passthroughGate.activeCount
        let now = Int64(sampleTimeNow)
        // `producing` = the engine is legitimately driving output: the host plays, the free-run clock runs, OR the reel
        // is replaying (which REPLACES the output and SKIPS router.process → activeVoiceCount goes stale; the soft net
        // already exempts it, so the hard net must too).
        let producing = rPlaying || reel.state == .replaying || looper.isLooping
        // INPUTS TEST: the stopped-net is NOT exempted for the pool audition (it only runs while `playing`). But the KIT editor PREVIEW (§4.8) is deliberately emitted even while STOPPED — a one-shot voice that rings ~120 ms — so while it rings
        // (`now < router.euclideousKitAuditionOffSample`) it is a LEGITIMATE sounding voice, not a stuck note, and must exempt this hard net (else the preview crashes the stopped silence invariant). In free-run `producing` is true and this net is a no-op anyway.
        if silenceInvariantViolated(playing: producing, heldInput: pool.count, auditioning: now < router.euclideousKitAuditionOffSample,
                                    activeVoices: diag.activeVoiceCount, passthroughHeld: diag.passthroughHeld) {
            healStuckNotes(now: now, hardTrap: true, reasonCode: 1, diag: &diag)   // 1 = silence invariant (stopped); DEBUG traps into the corpse
            emptyInputSamples = 0
        } else {
            diag.silenceViolated = false
            // §a8b PLAYING hung-note net — the sibling the stopped-net can't see. While the transport RUNS with
            // no LIVE input, no armed latch (which legitimately sustains a frozen chord), and no audition, the
            // grid has no source: after a debounce (kept ≥ a few columns so a note released mid-column still
            // rings to its boundary) any voice left sounding is stuck (e.g. a harmonizer off that went missing).
            // Soft-heal only (log + all-notes-off) — heuristic, so it never hard-traps.
            // CR-18[extra]: reel REPLAY replaces the live output and SKIPS router.process, so diag.activeVoiceCount goes
            // stale — exempt the replay state from the leak net (else it false-fires "playing silence leak", bumping diag.panics).
            // ROW 8 FREEZE (Paul 2026-08-22): frozen = voices deliberately SUSTAIN with no emission → exempt it too.
            // §a8b: Euclideous is a GENERATOR, not only a live-input processor — a KEY/CHORDS/PICK (or held/latched, or
            // canon-delayed) pattern legitimately sustains voices with an EMPTY live `pool`. Count that as input present,
            // else the empty-input clock runs out and the leak net force-closes real notes every debounce (Paul's reel
            // "long notes", every 2 bars, 2026-10-31). `euclideousSourcePresent` = the row's own per-window source guard.
            let liveEmpty = playing && pool.count == 0 && !router.euclideousSourcePresent && reel.state != .replaying && !looper.isLooping
            emptyInputSamples = liveEmpty ? emptyInputSamples &+ Int64(frameCount) : 0
            let columnSamples = Int64(max(1.0, box.stepBeats * 60.0 / max(1.0, tempo) * sampleRate))
            let debounce = max(Int64(sampleRate), 4 &* columnSamples)   // ≥ 1 s AND ≥ 4 columns — never cuts a legit tail
            if playingSilenceLeak(playing: playing, liveInput: pool.count, latchArmed: false,
                                  auditioning: euclideousTestLive != 0, emptyInputSamples: emptyInputSamples,
                                  debounceSamples: debounce, activeVoices: diag.activeVoiceCount,
                                  passthroughHeld: diag.passthroughHeld) {
                healStuckNotes(now: now, hardTrap: false, reasonCode: 2, diag: &diag)   // 2 = playing silence leak (soft — no trap)
                emptyInputSamples = 0
            }
        }
    }

    /// Force-silence the whole engine (the STUCK-NOTE heal shared by both a8 nets): dump the corpse for the
    /// log FIRST (always legible), all-notes-off every router voice, flush any stranded passthrough echo as a
    /// note-off on All + Emit Riff A, and count the self-heal. `hardTrap` = a HARD invariant (DEBUG crashes into the
    /// logged corpse); false = a heuristic net (soft-heal only, no trap).
    private func healStuckNotes(now: Int64, hardTrap: Bool, reasonCode: Int32, diag: inout KernelDiag) {
        // RENDER-THREAD DISCIPLINE (Paul 2026-09-12): the CURE runs here (alloc-free); the REPORT does NOT. We record
        // the reason + pre-flush counts as plain numbers and the main-thread poll (edge-triggered on `panics`, at 4 Hz,
        // ONCE per episode) builds the human line + os_logs it. The old version built a `[String]` voice fingerprint +
        // a `dump` String + `os_log(.fault)` on the audio thread EVERY block the violation persisted — a per-block heap
        // alloc + hang-subsystem log = audible crackle / a DSP MAX overload. No String / no os_log on this path now.
        diag.stuckReason = reasonCode
        diag.stuckVoices = diag.activeVoiceCount        // capture BEFORE the flush zeroes them (for the off-thread log)
        diag.stuckEchoes = diag.passthroughHeld
        diag.silenceViolated = true
        diag.panics &+= 1
        router.allNotesOff(atSample: now, out: reelTap)                  // close any leaked sequenced voices (alloc-free). Through the reel tap, so the offs that really went out are on the tape too (reel phase 1b)
        if let out = midiOut {                                           // flush stranded echoes as offs on All + Emit Riff A
            let drained = passthroughGate.drainActive()                  // fills a fixed-size scratch + returns a count — no allocation even when echoes are genuinely stranded (code-review finding 2026-10-04)
            for i in 0..<drained {
                let (chan, note) = passthroughGate.drained(i)
                passthroughScratch[0] = 0x80 | chan; passthroughScratch[1] = note; passthroughScratch[2] = 0
                _ = out(now, 0, 3, &passthroughScratch)
                _ = out(now, 1, 3, &passthroughScratch)
            }
        }
        diag.activeVoiceCount = 0; diag.passthroughHeld = 0
        #if DEBUG
        if hardTrap && Self.hardTrapOnStuckNote {                        // DEBUG ONLY (never the crackle build): build the corpse + crash into it
            let dump = "Fourfold STUCK-NOTE (reason \(reasonCode)): voices=[\(router.stuckVoiceFingerprint())] "
                     + "echoes=[\(passthroughGate.heldFingerprint())]"
            // fatalError, NOT assertionFailure (2026-12-12): assertionFailure is a no-op at -O, and every DEBUG build that
            // reaches here is -O now (device Debug since the 2026-12-07 render-stack fix, FourfoldTests since FASTER TESTS) —
            // the trap was silently off and KernelHostTests' stuck oracle with it.
            fatalError(dump)
        }
        #endif
    }


    // MARK: - incoming MIDI (source pool + passthrough)

    private func handleIncoming(bytes: UnsafeBufferPointer<UInt8>, length: Int,
                                sampleTime: AUEventSampleTime, playing: Bool, cable: Int = 0) {
        let status = bytes[0] & 0xF0
        let isNote = (status == 0x90 || status == 0x80)
        let channel = bytes[0] & 0x0F
        let at = windowFirstFrame + min(max(sampleTime, windowFirstSample), windowLastSample) - windowFirstSample
        if status == 0x90, length >= 3 {
            if bytes[2] > 0 { euclideousMidiNoteOnCount &+= 1 }   // HEADER STATUS §1.2b: a real note-on (vel 0 = note-off); output unchanged
            pool.noteOn(bytes[1], velocity: bytes[2], channel: channel, cable: UInt8(clamping: cable), at: at)
        } else if status == 0x80, length >= 3 {
            pool.noteOff(bytes[1], at: at)
        }
        if !isNote {
            diag.ccCount &+= 1
            diag.ccStatus = bytes[0]
            diag.ccData1 = length > 1 ? bytes[1] : 0
            diag.ccData2 = length > 2 ? bytes[2] : 0
            if status == 0xB0, length >= 3 {
                // (INPUTS + HARMONY 2026-11-06: the SUSTAIN pedal tracking that read CC64 here is gone — nothing in the pool reads it; CC64 is forwarded below like every other controller, as before.)
                // CC120/123 = ALL-SOUND / ALL-NOTES-OFF → flush our LIVE input pool, then forward. But do NOT touch the armed
                // LATCH/HOLD pools (Paul 2026-08-31 ROOT CAUSE): many sources send CC123 routinely (on chord release, between
                // phrases, on transport events), and wiping the frozen chord broke HOLD — the held chord died + the input
                // indicator dropped to zero on every new chord (app-independent). A user's HOLD is a deliberate freeze that must
                // survive a source's all-notes-off; a real host panic/transport-stop flushes stuck notes via the edge allNotesOff.
                // IGNORE ALL-NOTES-OFF (Paul 2026-09-06): a source that floods CC120/123 on every channel around each chord
                // (confirmed via MIDI monitor) would wipe the whole live pool here — silencing a sustained chord even though
                // the notes are still held (the "empty pass" report; channel-agnostic, so it hit even a channel-filtered door).
                // Default ON (ignore); real note-offs still release notes, host/transport panic still flushes stuck notes.
                // (The HOLD door no longer needs a "boundary" signal from this flood — it MIRRORS the live chord; see
                // updateLatchedPools' HOLD branch.)
                if (bytes[1] == 120 || bytes[1] == 123) && !ignoreAllNotesOff { pool.releaseAll(at: at) }
            }
        }
        // CONTROLLER ROUTING (v1): CC · PB · AT · PC forward to each door's CONTROLLERS emitters (union), RE-STAMPED to
        // the emitter's stamp channel + cable. SUPERSEDES the old CC/PB/AT passthrough (All + Emit Riff A). Notes (soundcheck)
        // + system keep the passthrough below. (Ownership suppression — a BEND/MOD stage owning an address — is the
        // reserved rule, not v1: for now forward + generate both, last-writer.)
        if isForwardableController(bytes[0]), let out = midiOut {
            let fwd: UInt8 = 0x0F   // CC · PC · AT · PB from any input go to the four outputs (A … D), re-stamped with each output's own channel
            // CC120/123 (all-sound/all-notes-off): do NOT relay it to the synth when either a HOLD/LATCH is armed (it would
            // kill the deliberately-held chord DOWNSTREAM even though we keep it internally) OR ignoreAllNotesOff is on (the
            // source floods it as noise — Finding 2, 2026-09-07: forwarding it when NO latch was armed silenced the grid's OWN
            // sustained/legato output at the synth while our refcount still held those notes, an inconsistency vs the pool
            // suppression). Other CCs forward normally. Device-owed (Kernel isn't unit-tested).
            let suppressAllOff = (bytes[0] & 0xF0) == 0xB0 && length >= 2 && (bytes[1] == 120 || bytes[1] == 123) && ignoreAllNotesOff
            if fwd != 0 && !suppressAllOff {
                let n = min(length, 3)
                for i in 0..<n { passthroughScratch[i] = bytes[i] }
                // CC RESTORE (Paul 2026-11-25): a continuous controller (0xB0, cc 0…119) is forwarded here from an external source; remember its value per output so disabling a CC slot can restore the controller to how it sounded before the slot drove it.
                let witnessCC = (bytes[0] & 0xF0) == 0xB0 && length >= 3 && bytes[1] < 120
                var m = fwd
                while m != 0 {
                    let bus = Int(m.trailingZeroBitCount); m &= m - 1
                    passthroughScratch[0] = (bytes[0] & 0xF0) | ((busChannels[bus] &- 1) & 15)   // RE-STAMP the channel
                    _ = out(sampleTime, UInt8(bus + 1), n, &passthroughScratch)                  // the output's cable (A = 1 … D = 4)
                    if witnessCC { router.euclideousWitnessCC(output: bus, cc: Int(bytes[1]), value: Int(bytes[2])) }
                }
            }
            return   // controller handled by the routing forward — skip the legacy passthrough
        }
        // §2.6 (reconciled to §7b): stopped-note passthrough (soundcheck) go out on All (0) + Emit Riff A (1).
        // a8: routed through the gate so a note-OFF follows its forwarded ON regardless of state now.
        let pNote = length >= 2 ? bytes[1] : 0
        let pVel  = length >= 3 ? bytes[2] : 0
        // NOTE MONITOR OFF by policy (Paul 2026-08-29: "silence as no cell is selected"). Folding !noteMonitorPassthrough
        // into auditionSuppressing makes the gate treat every raw note as suppressed → mask 0 AND tracked want=false, so
        // its OFF also drops (no spurious note-off, no stuck note). System messages (isNote=false in the gate) still forward.
        let mask = passthroughGate.mask(statusByte: bytes[0], note: pNote, velocity: pVel,
                                        playing: playing, auditionSuppressing: !noteMonitorPassthrough)
        if mask != 0, let out = midiOut {
            let n = min(length, 3)
            for i in 0..<n { passthroughScratch[i] = bytes[i] }
            var m = mask
            while m != 0 {                                  // forward on each cable in the mask (0 = All, 1 = Emit Riff A)
                let cable = UInt8(m.trailingZeroBitCount); m &= m - 1
                _ = out(sampleTime, cable, n, &passthroughScratch)
            }
        }
    }

    // §item 11 INPUT CABLES — decode one UMP packet (its Channel-Voice messages) into the legacy path.
    // Each packet holds `wordCount` 32-bit UMP words; a message is 1–4 words (umpWordCount by type). We
    // stride word-by-word, converting MIDI-1.0-CV (MT 0x2) and MIDI-2.0-CV (MT 0x4) to legacy bytes with
    // the GROUP mapped to a 1-based cable — identical downstream to a .MIDI event. Other MTs are skipped.
    private func processUMPPacket(_ pkt: UnsafePointer<MIDIEventPacket>, sampleTime: AUEventSampleTime, playing: Bool) {
        let count = Int(pkt.pointee.wordCount)
        guard count > 0 else { return }
        withUnsafeBytes(of: pkt.pointee.words) { raw in
            let words = raw.bindMemory(to: UInt32.self)   // 64-word fixed tuple; count bounds the valid ones
            var i = 0
            while i < count && i < words.count {
                let w0 = words[i]
                let size = umpWordCount(mt: Int((w0 >> 28) & 0xF))
                let w1: UInt32 = (i + 1 < count && i + 1 < words.count) ? words[i + 1] : 0
                if let m = umpToLegacy(w0, w1) {
                    umpScratch[0] = m.b0; umpScratch[1] = m.b1; umpScratch[2] = m.b2
                    umpScratch.withUnsafeBufferPointer {
                        handleIncoming(bytes: $0, length: m.len, sampleTime: sampleTime,
                                       playing: playing, cable: m.group + 1)
                    }
                }
                i += size
            }
        }
    }
}

#if DEBUG
/// FOURFOLD CONTROLLER (ferry 2026-12-24) §5.2, dev builds only: when the render thread began the first render with each snapshot, and the one that landed the newest scene. Fixed memory, written by the render thread alone, read by TIME.
/// (`made`, when the main thread had each snapshot ready, is the main thread's own.)
final class FourfoldRenderTimes {
    private static let slots: UInt64 = 256
    private let generation = UnsafeMutablePointer<UInt64>.allocate(capacity: Int(slots)), time = UnsafeMutablePointer<UInt64>.allocate(capacity: Int(slots))
    private(set) var made: (snapshot: UInt64, time: UInt64) = (0, 0)
    func ready(_ g: UInt64) { made = (g, mach_absolute_time()) }
    private var last: UInt64 = 0, now: UInt64 = 0
    private(set) var landedToken: UInt64 = 0, landedTime: UInt64 = 0
    init() { generation.initialize(repeating: 0, count: Int(Self.slots)); time.initialize(repeating: 0, count: Int(Self.slots)) }
    deinit { generation.deallocate(); time.deallocate() }
    func begins(with g: UInt64) { now = mach_absolute_time(); if g != last { last = g; let i = Int(g % 256); time[i] = now; generation[i] = g } }
    func has(landed token: UInt64) { if token != landedToken { landedTime = now; landedToken = token } }
    /// When snapshot `g` was first used, or the first after it if that one never was. nil: not yet.
    func firstUse(of g: UInt64) -> UInt64? {
        for k in g..<(g + Self.slots - 8) where generation[Int(k % Self.slots)] == k { return time[Int(k % Self.slots)] }
        return nil
    }
}
#endif
