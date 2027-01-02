//  Router.swift
//  MidiSpark — the routing/derivation engine (spec v2.8 §2/§7; docs/router-design.md).
//
//  Split out of Kernel at build-order step 3, commit 4. The Kernel owns the INPUT side
//  (transport derivation, incoming MIDI, the source pool) and the render entry point; the
//  Router owns the OUTPUT side — grid columns, per-cell ARP derivation, the note tracker, and
//  emission. Behaviour is identical to the in-Kernel version this replaced (verified: T1).
//
//  Fan-out (every cell emits on its own cable + All), graph routing (row-feed via resolvedParent),
//  and the (cable, channel, note) collision refcount are all SHIPPED (see emitArtic + the refcount
//  at `voices`). The audition and preview solo paths are decomposed below; process()'s per-row tick
//  loop is the last monolith.

import Foundation
// AudioToolbox is GONE (standalone-plan seam rule 1): the Router now emits through the Foundation-only
// `MIDIEmitter` protocol (Emission.swift) and names sample times as plain Int64 — the AU integer
// typedefs were only aliases (Int64=Int64, UInt32=UInt32, UInt64=
// UInt64). So this whole file — tick generation, the graph derivation, the 5-cable refcount — compiles
// into the macOS unit-test target. The live MIDIEmitter adapter lives in Kernel.swift.

// NotePool and the pure derivation functions (musicalOf/realOf, phaseIndex, arpPickSource,
// cellMode/CellMode, ratchetVelocity) now live in Derivations.swift — pure, Foundation-only, and
// unit-tested. The Router keeps only what depends on its state.

// MARK: - The router / arp engine

final class Router {

    // Render-side parameter overrides (§7 second route) — this is the Router's OWN compact slot numbering, NOT the AU
    // tree addresses. Slots: 0 stepRate · 1 swing · 2+i transpose(i) · 18+i morph(i) · 34 morphMaster.
    // NOTE: the morph slots (18+i, 34) are now DEAD — the morph AU params were removed 2026-09-16, so no host
    // .parameter event ever targets them; transpose (2+i) is the only live per-machine override. Array kept at 35.
    private var overrides = [Double](repeating: .nan, count: 35)
    private var overrideGen: UInt64 = .max
    // §7 RAMP SMOOTHING: a .parameterRamp event (host automation draws a line, not a step) arms a linear
    // interpolation instead of snapping `overrides[idx]` immediately. rampDurationSamples[i] == 0 is the
    // sentinel for "no ramp in flight at slot i" — tickRamps() skips those slots entirely (cheap, no branch
    // cost beyond the guard). Fixed-size, parallel to `overrides`; no allocation on the render path.
    private var rampFrom = [Double](repeating: 0, count: 35)
    private var rampTo = [Double](repeating: 0, count: 35)
    private var rampStartSample = [Int64](repeating: 0, count: 35)
    private var rampDurationSamples = [Int64](repeating: 0, count: 35)

    // Poly note tracker (§7). Each sounding note is a Voice carrying the channel + cable its on used
    // and an ABSOLUTE gate-off sample, drained every render so an off beyond its opening window is
    // never dropped (no stuck note). Fixed capacity; no allocation on the hot path.
    private struct Voice {
        var active = false
        var note: UInt8 = 0
        var chan: UInt8 = 0
        var cable: UInt8 = 0
        var rollRank: UInt8 = 0      // MIX ROWS: the pool rank the strike was chosen from — an END record repeats it
    var rollOnBeat: Double = 0   // CARD BACKS §5: the host beat the strike began on, as the roll record named it — an END record repeats it, whatever the transport has done since (a seek moves the beat↔sample map)
        var bus: UInt8 = 0           // delta §6a: originating emitter (0–3), so an emitter-disable can
        var offSample: Int64 = .max  // close exactly its notes (own cable + its All copy).
        var silent = false           // delta §6a CLAIM: a MUTED claimant's ghost voice — tracked for
                                     // exclusivity but never emitted (no wire, no refcount).
        // §2 CONTINUITY (LEGATO adoption): a legato chord-hold voice is IMMORTAL (offSample .max) and
        // carries the identity the adoption law keys on — same NOTE (wire) + same EMITTER (bus) + same
        // MACHINE-AND-FACE (machineIndex + alt). At a column boundary a re-held identical voice is ADOPTED
        // (kept, no off/on); a changed one closes and the new one strikes. Stamped for every voice
        // (harmless on non-hold voices — only audible immortal voices are ever adoption-matched).
        var machineIndex: Int16 = -1   // CR-13a: Int16 (was Int8) — matches SnapCell; a machine index can exceed 127
        var alt = false
        var vel: UInt8 = 0           // §strips-done: the emit velocity, for the per-emitter hold-while-sounding feed
        var onBeat: Double = 0       // PART ROW ROLL (Paul 2026-09-29): true onset beat (raw, un-swing-warped) — the
                                     // exact focusNoteBeat formula, stamped in openVoice. 0 on a fresh/inactive slot
                                     // (harmless — only ever read while active).
        var cellIndex: Int16 = -1    // SEAL comet: the emitting cell's grid index (col*Snap.rows+row). Int16 (was Int8, whose 127 ceiling = the exact 7*16+15 cell max) so a 16-COLUMN grid (index up to 15*16+15 = 255) doesn't overflow — the grid-8|16 groundwork (2026-08-31)
                                     // SOUNDING gate — the spark travels for exactly as long as the note is held.
        var bypassRecv: Int8 = -1    // BYPASS: ≥0 = a direct-injection voice for that receiver (IMMORTAL, managed by
                                     // reconcileBypass) — the grid's continuity + transport flushes leave it alone.
        var glideAnchor = false      // GLIDE: a direct-injection glide voice (IMMORTAL, managed by the glide subsystem —
                                     // emitColumnGlide/emitGlideDriven + flushGlide). Like bypassRecv, the hold-continuity
                                     // boundary-close must SKIP it, else a glide note sustained across a column boundary
                                     // is wrongly cut (marked a holdCandidate, no hold cell adopts it → closed). BUG fix
                                     // 2026-08-29. Set from `meter` in openVoice (the two flag the identical voice set).
        var rtcHold = false          // RATCHET PATTERN standalone (Paul 2026-09-08): an IMMORTAL pass-through sustain voice
                                     // owned entirely by emitColumnRatchetPattern (a stateless per-window diff-reconcile, like
                                     // reconcileBypass). Excluded from the grid hold-reconcile (emitColumnHolds candidate loop)
                                     // so the grid boundary never closes it; allNotesOff closes it on every transport/scene edge.
        var euclideousLane: Int8 = -1 // LANE SOLO (2026-10-21): the Euclideous lane that struck this voice (−1 = none) — see `Router.euclideousStrikeLane`
        var onSample: Int64 = 0      // when this voice's note-on sounds
        // When the roll expects this note to end, so that `closeVoice` can tell it otherwise (review 2026-12-24). A note can close on time by its own `offSample` and still end before its record says: that off was brought forward after the record.
        var rollPlan: Int64 = .min   // the end its START record gave it (.max: a NEXT hold or a legato, which has none)
        var rollCell: Int64 = .min   // …or the painted cell of its output that ends it, when that comes first (GATE TAB: a NEXT hold too). An ABS or REL note whose pitch comes back, and a NEXT hold an OFF step ends in a later window, end sooner still
        var gateOut: Int8 = -1       // EMITTER TOGGLES §2.3: the output (0–3) this note was sent on, on its ALL copy too (−1: none)
        var kitAudition = false      // DRUM HOLD AND KIT TRIM §2.5: a one-shot audition note — the lane's next audition ends it first
        var endsOnNext = false       // GATE TAB §2.4 (2026-12-09): a plain Euclideous note — its PART's next note-on ends it (`euclideousEndPartHolds`). POLY / TIE / RING / RUN notes are not.
        var euclideousLegato = false // GATE FOLLOWS THE RHYTHM (2026-10-13 ferry): an IMMORTAL legato-held voice owned
                                     // entirely by reconcileEuclidLegato (its own stateless-per-tick reconcile, mirroring
                                     // rtcHold/glideAnchor exactly). MUST be excluded from the grid hold-reconcile
                                     // (holdCandidate/emitColumnHolds) the SAME way rtcHold/glideAnchor already are — found
                                     // by tracing a real failing test: without this, every legato voice got swept into
                                     // holdCandidate (its offSample==.max alone made it look like a chord-hold drone) and
                                     // closed by the generic column-transition reconcile on the VERY NEXT column, since
                                     // Euclideous's own row never registers as a hold-adopting cell for that mechanism.
                                     // allNotesOff still closes it on every transport/scene edge (unconditional, as always).
    }
    /// GATE ABS | REL AND OFF §2.7: slots 0…255 are the built table (AS SAVED strikes, every other row); 256…511 hold only the notes of ABS and REL parts, so an old session meets the built limit and slot order.
    private static let voiceModeBase = 256
    private var voices = [Voice](repeating: Voice(), count: 512)   // (128 until the card backs: one strike on a part routed to all four outputs is 8 voices, and four busy lanes filled the table — ENGINE REVIEW 2026-10-28)

    // LANE SOLO (2026-10-21): which Euclideous lane struck a voice / an echo tail (−1 = none, every other row). `euclideousStrikeLane` is set for the duration of one lane's `runEuclidLine` and, per tail, while the
    // echo ring drains, and stamped by `openVoice` / `pushEchoTail` — so a solo that silences a lane can end exactly ITS sounding notes and pending repeats at once (`cutSoloSilencedLanes`).
    private var euclideousStrikeLane: Int8 = -1
    // INPUTS TEST (2026-11-08): the audition. `…Now` is this window's testing lane (−1 = none, decoded from the live word); `…Active` tracks it so a change restarts the walk; the cursor + next-sample are a free-running clock (absolute samples, independent of the transport, so it runs while STOPPED).
    private var euclideousTestLaneNow: Int = -1
    private var euclideousTestLaneActive: Int = -1
    private var euclideousKitAudLastSeq: Int = 0   // KIT SOURCE §4.8: the last-served one-shot-audition seq (resting word seq is 0, so init 0 ⇒ no spurious strike)
    private var euclideousTestNextSample: Int64 = 0
    private var euclideousTestCursor: Int = 0
    /// NOTES AUDITION (2026-11-11): the held STACK cell's lane (−1 = none) + its rank position, decoded per window; `…Order` is the single-position lit order the held lane's NOTES layer uses while held; `…WordPrev` edge-detects engage/move/release so the lane's sounding notes are cut cleanly.
    private var euclideousNotesAuditionLaneNow: Int = -1
    private var euclideousNotesAuditionPosNow: Int = 0
    private var euclideousNotesAuditionWordPrev: UInt16 = 0
    private var euclideousNotesAuditionOrder = EuclideousLitOrder()
    private var euclideousDrumAuditionLaneNow: Int = -1   // DRUM POOL HOLD (2026-12-08): the lane whose POOL cell is held (-1 = none) and the cell (0 = DRUM, 1-8 = kit rank)
    private var euclideousDrumAuditionCellNow: Int = 0
    private var euclideousDrumHoldNow: UInt64 = 0   // DRUM HOLD AND KIT TRIM §1.4: the held selector per lane (Kernel's word, read once per window)
    /// §1.4 the lane's hold: selector −1 = none, 0 = MAIN, 1–8 = kit rank; and its current note.
    @inline(__always) private func euclideousDrumHoldOf(_ lane: Int) -> (selector: Int, note: Int) {
        guard lane >= 0 && lane < 4 else { return (-1, 0) }
        let w = (euclideousDrumHoldNow >> UInt64(lane * 16)) & 0xFFFF
        return w & 0x8000 == 0 ? (-1, 0) : (Int((w >> 8) & 0x0F), Int(w & 0x7F))
    }
    /// KIT HOLD EVERY HIT (Paul 2026-12-11): this window's held parts (`euclideousDrumHoldPartMask`; non-zero ⇒ they stand in for both solo
    /// masks), the word last window (a lane whose hold went on or off is cut), and whether the strike in flight is a hold preview (output mutes,
    /// ANSWER AVOID / MEET and per-drum CHANCE let it through).
    private var euclideousDrumHoldParts: UInt8 = 0
    private var euclideousDrumHoldPrev: UInt64 = 0
    private var euclideousStrikeIsHoldPreview = false
    private var euclideousStrikeIsKitAudition = false   // DRUM HOLD AND KIT TRIM §2.5: set while the audition strikes, stamped on its voices
    private var euclideousDrumAuditionWordPrev: UInt16 = 0
    /// MIX ROWS (2026-11-03): the POOL rank (1…8, 0 = none) of the strike being emitted — set by `strikeChord` / the echo-tail drain, read by `emitOneBus` for the roll record and stamped on the voice for its END record.
    /// The pool rank, 1…8, in the low four bits. STACK LIGHTS (Paul 2027-01-01): the high four name the STACK's rank where the strike is a RIFF note the stack's own was merged into (0 = the riff alone). `hitPitchRank` and every copy of it
    /// (legato, ratchets, deferred strikes, TRADE, a repeat) are packed the same way, so the mark goes wherever the note goes; `rollNoteStruck` takes the two apart, and whoever reads the pool rank masks it.
    private var euclideousStrikeRank: UInt8 = 0
    /// DRUM GRID §3.2: when > 0, the strike being emitted is a VARIATION-GHOSTED drum hit — emitOneOutput scales by this role velocity (the GHOST velocity at the lane's DYN) instead of the chosen rank's own `kitVel`. Set per hit around `emitHit`, reset to 0 after.
    private var euclideousStrikeForceGhostVel: Int = 0
    /// DRUM GRID §3.5: FEEL — a signed beat offset added to every EMITTED onset/off of the drum hit being processed (the musical logic keeps the true beat). Earlier onsets clamp to the window start, later ones to its end.
    private var euclideousStrikeFeelBeats: Double = 0
    /// MIX DRUMS §2: NUDGE — a signed per-PART beat offset (riff = the DRUM, notes = the SECOND DRUM), set per drum hit around `emitHit`
    /// like FEEL. Which value a strike takes is keyed on its BUS (`euclideousStrikeNudgeNotesBus` = the lane's notes bus); a non-drum
    /// hit sets `euclideousStrikeNudgeNotesBus = 0`, so `euclideousNudgeForBus` returns the (also 0) riff value ⇒ byte-identical.
    private var euclideousStrikeNudgeRiffBeats: Double = 0
    private var euclideousStrikeNudgeNotesBeats: Double = 0
    private var euclideousStrikeNudgeNotesBus: UInt8 = 0
    /// The NUDGE shift for a strike leaving on `bus` — the notes (SECOND DRUM) value on the notes bus, the riff (DRUM) value otherwise.
    @inline(__always) private func euclideousNudgeForBus(_ bus: UInt8?) -> Double {
        guard euclideousStrikeNudgeNotesBus != 0 else { return euclideousStrikeNudgeRiffBeats }
        return bus == euclideousStrikeNudgeNotesBus ? euclideousStrikeNudgeNotesBeats : euclideousStrikeNudgeRiffBeats
    }
    /// DRUM GRID §3.4: REPEAT — each drum lane's LAST struck main hit (note / base velocity / pool rank; −1 note = none since the transport started). The REPEAT division stream replays it; it is captured on a normal (REPEAT-off) hit and never while REPEAT suppresses the pattern. Reset at the transport edge.
    private var euclideousDrumRepeatNote = [Int](repeating: -1, count: 4)
    private var euclideousDrumRepeatVel  = [UInt8](repeating: 100, count: 4)
    private var euclideousDrumRepeatRank = [UInt8](repeating: 4, count: 4)
    /// DRUM GRID §3.3: RATE "takes effect on the next beat" — the effective per-lane multiplier held here and only refreshed from the pad
    /// at a host-beat boundary (so a change lands on the beat, where the ×1 grids align, and the rate is constant within a window ⇒ no mid-step glitch). Reset at the transport edge.
    private var euclideousDrumRateApplied = [Double](repeating: 1, count: 4)
    private var euclideousDrumRatePrevBeat = Int.min
    /// The UI's LIVE solo word (`Kernel.euclideousSoloLive`: 0x100 | the effective mask once the page has spoken, else 0 = "use the snapshot's"). Written by the main thread the instant a SOLO button is touched,
    /// read here once per render window — so solo reaches the engine within a buffer, not a snapshot rebuild later.
    private var soloLiveWord: UInt16 = 0
    /// The snapshot's solo mask as of the last Euclideous sweep — the early cut (before the echo ring drains) uses it when there is no live word.
    private var lastSnapshotSoloMask: UInt8 = 0
    private func soloMaskNow(snapshot: UInt8) -> UInt8 { euclideousDrumHoldParts != 0 ? 0 : soloMaskLatched(snapshot: snapshot) }   // KIT HOLD EVERY HIT: a hold is the only solo
    private func soloMaskLatched(snapshot: UInt8) -> UInt8 { soloLiveWord & 0x100 != 0 ? UInt8(soloLiveWord & 0x0F) : (snapshot & 0x0F) }
    /// PER-PART SOLO (MIX v2, 2026-11-05): the same live word / snapshot fallback for the PART mask — 0x100 | the effective part mask (bit 2n riff, 2n + 1 notes) once the page has spoken, else 0 = "use the snapshot's".
    private var partSoloLiveWord: UInt16 = 0
    private var lastSnapshotPartSoloMask: UInt8 = 0
    private func partSoloMaskNow(snapshot: UInt8) -> UInt8 { euclideousDrumHoldParts != 0 ? euclideousDrumHoldParts : partSoloMaskLatched(snapshot: snapshot) }
    private func partSoloMaskLatched(snapshot: UInt8) -> UInt8 { partSoloLiveWord & 0x100 != 0 ? UInt8(partSoloLiveWord & 0xFF) : snapshot }

    // MARK: LANE LOCK (ferry 2026-10-21) — the snap back, decided HERE (the render thread), on the lane's own grid line
    // The lock itself (on / grid / the locked state L) rides the snapshot; what only the UI knows instantly — which lanes a finger is on and each lane's document revision — rides `lockLiveWord`
    // (`Kernel.euclideousLockLive`). At a grid line G the lane snaps to L exactly on G when it is deviated, not held and no edit to it is still on its way (`snapshot.lockRevs` ≠ the live revision =
    // "on its way"). The landing is TICK-exact: the window that holds G runs the lane twice — the old line for ticks before G, L applied for ticks from G — so the hit on the line plays L. After a landing
    // the lane keeps running on L (`lockOverrideActive`) until a snapshot built after the page applied the snap arrives (its revision changed), so the sound never waits for the main thread. The page polls
    // `lockSnapSeqPacked` (one byte per lane) to apply each landed snap to the document. Everything here is allocation-free: fixed arrays, in-place scratch lines.
    private var lockLiveWord: UInt64 = 0
    private var lockOverrideActive = [Bool](repeating: false, count: 4)
    private var lockOverrideRev = [UInt8](repeating: 0, count: 4)
    private(set) var lockSnapSeqPacked: UInt32 = 0
    private var lockSnapBeatsV = SIMD4<Double>(repeating: 0)
    var lockSnapBeats: [Double] { [lockSnapBeatsV[0], lockSnapBeatsV[1], lockSnapBeatsV[2], lockSnapBeatsV[3]] }
    private var lockPrevWindowEnd = 0.0
    /// A safety valve: "an edit is on its way" is believed for at most a second — if the page's publish never arrives (a bug, a stalled main thread) the lane must not be held off its grid forever.
    private var lockWindowSeconds = 0.0
    private var lockInFlightFor = [Double](repeating: 0, count: 4)
    private var lockPrevValid = false
    private var lockFromStart = [Bool](repeating: false, count: 4)
    private var lockAtSplit = [Bool](repeating: false, count: 4)
    private var lockSplitBeat = 0.0
    private var lockHasSplit = false
    private var lockAnyActive = false
    /// Bit i: lane i plays a lock-substituted line this window (a landed snap's override, or a snap landing inside it). The restart schedule was simulated from the DOCUMENT, so a lane whose component holds such a lane keeps the closed forms meanwhile.
    private var lockPerturbedMask: UInt8 = 0
    private var lockLinesBefore: [EuclidLine] = { var a = [EuclidLine](); a.reserveCapacity(8); for _ in 0..<4 { a.append(EuclidLine()) }; return a }()
    private var lockLinesAfter: [EuclidLine] = { var a = [EuclidLine](); a.reserveCapacity(8); for _ in 0..<4 { a.append(EuclidLine()) }; return a }()

    // MARK: SCENES (ferry 2026-12-17) — a prepared scene lands on its line; the stored start point
    // The page prepares a whole snapshot with the scene in it (`FourfoldStagedScene`) and the line it lands on. The window holding the line runs `process` TWICE: the old box for the steps before the line, the scene's box from it — nothing is built, copied
    // or allocated here. Two facts make the split exact: the tick scaffold also fires a tick sitting ON a window's end (so the first half must leave it), and a lane whose steps are counted afresh must not fire the step that began before the line.
    // Everything is held unretained: `SnapshotStore` keeps the prepared scenes alive, as it does the live boxes.
    private var sceneLanded: Unmanaged<FourfoldStagedScene>? = nil
    private(set) var sceneLandedToken: UInt64 = 0                  // the newest landing (the page polls it and writes the scene into the document)
    private(set) var sceneStartDeadToken: UInt64 = 0               // start points up to this landing are cleared (stop, loop, seek)
    private var sceneStartNow = 0.0                                // this window's start point in beats, 0 = none
    private var sceneChordsNow = FourfoldChordOrigins.zero         // …and where each chord grid counts from (amendment 2)
    private(set) var sceneRun: UInt32 = 0                          // moves with every stop, loop and seek
    private(set) var sceneLandedBeat = 0.0                         // the musical beat the newest landing really happened on (NOW can be late)
    private var scenePrevEnd = 0.0, scenePrevValid = false
    private var sceneTickBefore = Double.infinity                  // this call leaves ticks from here on to the next one
    private var sceneTickFrom = -Double.infinity                   // this call starts here for `sceneFreshLanes`
    private var sceneFreshLanes: UInt8 = 0
    private var sceneStepFrom = -Double.infinity                   // …and those lanes' count starts here (the line itself, or with RESTART mid-bar the bar line before it)
    private var sceneCarryFrom: Double? = nil                      // the line fell on the window's very end: the next window starts the scene there
    // LOADED LANES PLAY (ferry 2026-12-24): which whole document the newest snapshot belongs to, and — in the one window that first reads a new one while running — the musical beat it joined at (−∞ otherwise).
    private var documentLoadNow = 0
    private var loadJoinBeat = -Double.infinity

    /// A step that began before the landing: it plays only when it belongs to the scene's own count (RESTART mid-bar) and its hit falls at or after the landing.
    @inline(__always) private func sceneStepIsOver(_ beat: Double, delay: Double) -> Bool { beat + 1e-9 < sceneTickFrom && (beat + 1e-9 < sceneStepFrom || beat + delay + 1e-9 < sceneTickFrom) }
    /// The schedule this window's lanes read: the one with the start point while it lives, the plain one otherwise.
    @inline(__always) private func sceneSchedule(_ p: SnapParams) -> EuclideousRestartScheduleSet? { sceneStartNow > 0 ? p.restartSchedule : (p.restartScheduleNoStart ?? p.restartSchedule) }

    /// The schedule chord grid `g` (0 / 1) counts LOOP / RIFF events in this window.
    @inline(__always) private func sceneChordSchedule(_ p: SnapParams, _ g: Int) -> EuclideousRestartScheduleSet? {
        let s = g == 1 ? p.chordSchedule2 : p.chordSchedule1
        return sceneStartNow > 0 ? s : ((g == 1 ? p.chordSchedule2NoStart : p.chordSchedule1NoStart) ?? s)
    }
    /// `process` with a prepared scene beside the live box. `staged` nil and nothing landed ⇒ exactly one plain `process` call (§0.2).
    func processScenes(staged: Unmanaged<FourfoldStagedScene>?, sceneLive: UInt64, box liveBox: SnapshotBox, pool: NotePool, playing: Bool, beatPos: Double, tempo: Double, beatsPerBar: Double, sampleRate: Double,
                       timestampSample: Double, frameCount: UInt32, laneMask: UInt16 = 0, panic: Bool = false, euclideousAllNotesOff: Bool = false, euclideousSoloLive: UInt16 = 0, euclideousPartSoloLive: UInt16 = 0,
                       euclideousSoloHeld: UInt16 = 0, euclideousPendingRolls: EuclideousPendingRollSlots = EuclideousPendingRollSlots(), euclideousHoldOverrides: EuclideousPendingRollSlots = EuclideousPendingRollSlots(),
                       euclideousLockLive: UInt64 = 0, euclideousTestLive: UInt16 = 0, euclideousKitAudWord: UInt32 = 0, euclideousCCPreviewWord: UInt32 = 0, euclideousNotesAuditionLive: UInt16 = 0, euclideousDrumHoldLive: UInt64 = 0,
                       euclideousDrumAuditionLive: UInt16 = 0, euclideousRiffColumnHold: UInt8 = 0, euclideousRiffRankHold: UInt8 = 0, euclideousStackRankHold: UInt8 = 0, euclideousLoopLo: UInt8 = 0, euclideousLoopHi: UInt8 = 0,
                       sceneFlush: Bool = false, hostPlaying: Bool = true, emitterWord: UInt64 = 0, out: MIDIEmitter?, diag: inout KernelDiag) {
        func run(_ box: SnapshotBox, from frame: UInt32, frames: UInt32, first: Bool, solo: UInt16, part: UInt16, _ diag: inout KernelDiag) {
            process(box: box, pool: pool, playing: playing, beatPos: frame == 0 ? beatPos : beatPos + Double(frame) * (tempo / 60.0 / sampleRate), tempo: tempo, beatsPerBar: beatsPerBar, sampleRate: sampleRate,
                    timestampSample: timestampSample + Double(frame), frameCount: frames, laneMask: laneMask, panic: first && panic, euclideousAllNotesOff: first && euclideousAllNotesOff,
                    euclideousSoloLive: solo, euclideousPartSoloLive: part, euclideousPendingRolls: euclideousPendingRolls, euclideousHoldOverrides: euclideousHoldOverrides,
                    euclideousLockLive: euclideousLockLive, euclideousTestLive: euclideousTestLive, euclideousKitAudWord: euclideousKitAudWord, euclideousCCPreviewWord: euclideousCCPreviewWord, euclideousNotesAuditionLive: euclideousNotesAuditionLive,
                    euclideousDrumHoldLive: euclideousDrumHoldLive, euclideousDrumAuditionLive: euclideousDrumAuditionLive, euclideousRiffColumnHold: euclideousRiffColumnHold, euclideousRiffRankHold: euclideousRiffRankHold,
                    euclideousStackRankHold: euclideousStackRankHold, euclideousLoopLo: euclideousLoopLo, euclideousLoopHi: euclideousLoopHi, sceneFlush: first && sceneFlush, emitterWord: emitterWord, out: out, diag: &diag)
        }
        if let l = sceneLanded, liveBox.sceneToken >= l._withUnsafeGuaranteedRef({ $0.token }) { sceneLanded = nil }   // the page has written it down: the live box is the truth again
        let box = sceneLanded?._withUnsafeGuaranteedRef { $0.box } ?? liveBox
        // OUT GRID amendment 1 §3.10 (revised 2026-12-30; review of 2026-12-31): the solo words this window's box plays with. The kernel's two words are latched | held as the PAGE last worked them out, and
        // they outrank a snapshot's masks. A scene that has landed and is not yet in the live box brings its own latched solos (`FourfoldStagedScene.soloWord`), which the page has not followed: from its line on
        // those are played, with what fingers hold NOW laid over them (`euclideousSoloHeld`: a hold pressed or lifted just before the line is right at the line). Once the main thread has written the landing
        // down it sets the kernel's words to the same, and when the live box has it they are the truth again.
        var solo = euclideousSoloLive, part = euclideousPartSoloLive
        if let l = sceneLanded {
            let (s, p) = l._withUnsafeGuaranteedRef { ($0.soloWord, $0.partSoloWord) }
            if s != 0 { solo = s | (euclideousSoloHeld & 0x0F) }; if p != 0 { part = p | ((euclideousSoloHeld >> 4) & 0xFF) }
        }
        let bps = sampleRate > 0 ? tempo / 60.0 / sampleRate : 0
        if let g = sceneCarryFrom {                                  // last window ended exactly on the line
            sceneCarryFrom = nil
            if playing, scenePrevValid, abs(beatPos - scenePrevEnd) <= 1e-3 { sceneTickFrom = g } else { sceneFreshLanes = 0 }
            run(box, from: 0, frames: frameCount, first: true, solo: solo, part: part, &diag)
            sceneTickFrom = -.infinity; sceneFreshLanes = 0
            return
        }
        guard playing, bps > 0, frameCount > 0, let staged else { run(box, from: 0, frames: frameCount, first: true, solo: solo, part: part, &diag); return }
        let jumped = scenePrevValid && abs(beatPos - scenePrevEnd) > 1e-3
        let (token, line, lateOK, wait, fresh, stepFrom) = staged._withUnsafeGuaranteedRef { s in
            (s.token, s.landingBeat, s.lateOK, s.run.map { $0 != sceneRun || jumped } ?? false || s.hostOnly && !hostPlaying || s.conditional && (FourfoldSceneLive.held(sceneLive) || FourfoldSceneLive.rev(sceneLive) != s.rev), s.freshLanes, min(s.countsFrom, s.landingBeat)) }
        guard token > sceneLandedToken, token > liveBox.sceneToken, !wait else { run(box, from: 0, frames: frameCount, first: true, solo: solo, part: part, &diag); return }
        let S = box.stepBeats, a = min(75, max(50, box.swing)) / 50.0
        let real = realOf(line, stepBeats: S, a: a), end = beatPos + Double(frameCount) * bps
        let late = real < beatPos - 1e-9
        guard real <= end + 1e-9, !late || lateOK else { run(box, from: 0, frames: frameCount, first: true, solo: solo, part: part, &diag); return }
        let n = late ? 0 : UInt32(max(0, min(Double(frameCount), ((real - beatPos) / bps + 1e-6).rounded(.down))))
        if n > 0 {
            sceneTickBefore = line
            run(box, from: 0, frames: n, first: true, solo: solo, part: part, &diag)
            sceneTickBefore = .infinity
        }
        sceneLandedBeat = late ? musicalOf(beatPos, stepBeats: S, a: a) : line
        sceneLanded = staged; sceneLandedToken = token; sceneFreshLanes = fresh; sceneStepFrom = stepFrom
        for i in 0..<4 where fresh & (UInt8(1) << UInt8(i)) != 0 { lastTick[Snap.euclideousRow * Router.tickDedupSlotsPerRow + i] = Int64.min }
        guard n < frameCount else { sceneCarryFrom = line; return }
        sceneTickFrom = line
        staged._withUnsafeGuaranteedRef { run($0.box, from: n, frames: frameCount - n, first: n == 0, solo: $0.soloWord != 0 ? $0.soloWord | (euclideousSoloHeld & 0x0F) : euclideousSoloLive,
                                              part: $0.partSoloWord != 0 ? $0.partSoloWord | ((euclideousSoloHeld >> 4) & 0xFF) : euclideousPartSoloLive, &diag) }
        sceneTickFrom = -.infinity; sceneFreshLanes = 0
    }

    // MARK: - EMITTER TOGGLES ON THE CONTROLLER (Docs/ferry-controller-toggles.md §2): the outputs a Controller has put out, and the line they change on
    // `gateOn` false (no Controller, or every output in and nothing waiting) ⇒ nothing below is reached. A note, and a CC hit, belongs to the side of the line its own beat is on (FEEL and NUDGE not counted); an output going out also starts
    // nothing whose sample is not before the line. No buffer is split. Plain scalars: the render thread's own.
    private var gateOn = false
    private var gateOut: UInt8 = 0                      // the outputs that are out (bit 0 = A)
    private var gateTo: UInt8 = 0                       // …from the line on. The same as `gateOut` while nothing waits
    private var gateSerial: UInt8 = 0                   // the last cue that landed
    private var gateWaiting: UInt8 = 0                  // …and the one whose line is ahead
    private var gateLine = Double.infinity              // the line that waits, in beats (+∞: none)
    private var gateLineSample = Int64.max              // …the sample it is on
    private var gateEndSample = Int64.max               // …just before it: where what an output going out holds ends (§2.3)
    private var gateCutSample = Int64.max               // …or sooner, by the lead (§2.4)
    private var gateCutting: UInt8 = 0                  // the outputs going out whose notes end in this window
    private var gateSince = SIMD4<Double>(repeating: -.infinity)   // the line each output came in on: a strike of a beat before it, late through FEEL or a ratchet, is not its to play
    /// The transport's run as the line sees it: as `sceneRun`, but a slip of the host's beat of up to two buffers (a clock that is corrected, a buffer left out) is no jump, and a cue waits on for its line.
    private(set) var gateRun: UInt32 = 0
    private var gateCleared: UInt8 = 0                  // the cue whose outputs coming in have had their CCs forgotten already, in the window before their line
    private var gateSinceRun: UInt32 = 0                // …in this run of the transport; a loop back to before it plays everything
    private var gateFrames: Int64 = 0                   // the last window's length
    private var euclideousStrikeGateBeat = 0.0          // the beat of the strike in flight
    private var gateCCBeat = 0.0                        // …and of the CC hit
    /// For the main thread (`FourfoldEmitterSeen`).
    private(set) var gateSeen: UInt32 = 0
    private static let gateEps = 1e-6

    /// Does output `o` send what belongs to `beat` and would go out at `sample`? `before`: the sample an output going out stops at (its notes' end for a note, the line for a CC).
    @inline(__always) private func gateHears(_ o: Int, beat: Double, at sample: Int64, before: Int64) -> Bool {
        let bit = UInt8(1) << UInt8(o)
        if gateOut & bit != 0 { return gateTo & bit == 0 && beat >= gateLine - Self.gateEps }
        if gateTo & bit != 0 { return beat < gateLine - Self.gateEps && sample < before }
        return beat >= gateSince[o] - Self.gateEps
    }
    /// The top of a window: what has landed, what lands in it, and where.
    private func gateBegin(_ word: UInt64, playing: Bool, beatPos: Double, beatsPerSample: Double, windowStart: Int64, frames: Int64, sampleRate: Double, out: MIDIEmitter?) {
        if gateSinceRun != gateRun { gateSinceRun = gateRun; gateSince = SIMD4(repeating: -.infinity) }
        gateLine = .infinity; gateLineSample = .max; gateEndSample = .max; gateCutSample = .max; gateCutting = 0
        let w = FourfoldEmitterWord(word), widest = max(frames, gateFrames)
        gateFrames = frames
        gateOn = word != 0
        defer { gateSeen = FourfoldEmitterSeen(out: gateOut, serial: gateSerial).packed }
        guard let line = w.line, w.serial != gateSerial else {                     // nothing waits: what the word says holds now
            gateSerial = w.serial
            if gateOut != w.after || gateTo != w.after { gateLand(w.after, since: -.infinity, at: windowStart, out: out) }
            return
        }
        if gateOut != w.out { gateLand(w.out, since: -.infinity, at: windowStart, out: out) }
        let away = (line - beatPos) / beatsPerSample, sameRun = UInt8(truncatingIfNeeded: gateRun) == w.run
        guard gateIsAhead(w, line, playing: playing, run: gateRun, beatPos: beatPos, beatsPerSample: beatsPerSample) else {      // §3.3: a stop, a loop or a jump came first, or the line is here (or was missed)
            gateSerial = w.serial
            gateLand(w.after, since: playing && sameRun ? line : -.infinity, at: windowStart, out: out)
            return
        }
        gateTo = w.after; gateLine = line; gateWaiting = w.serial
        guard away < 1e12 else { return }
        gateLineSample = windowStart + Int64(away)
        gateEndSample = gateLineSample - max(1, Int64(sampleRate * EmitterGateTiming.beforeLine))
        gateCutSample = gateEndSample - min(Int64((w.lead / beatsPerSample).rounded(.up)), widest)
        let windowEnd = windowStart + frames
        if gateCutSample < windowEnd { gateCutting = gateTo & ~gateOut; gateCutSample = max(gateCutSample, windowStart); gateEndSample = max(gateEndSample, windowStart) }
        // (`<=`: with the line on this window's very end, rounding can put its hit in here already, and the next window must not forget what that hit has set going)
        if gateLineSample <= windowEnd, gateCleared != w.serial { gateCleared = w.serial; for o in 0..<4 where gateOut & ~gateTo & (UInt8(1) << UInt8(o)) != 0 { gateComesIn(o) } }
    }
    /// Is the cue's line still to come, in a window that starts at `beatPos`? If not it lands there.
    @inline(__always) private func gateIsAhead(_ w: FourfoldEmitterWord, _ line: Double, playing: Bool, run: UInt32, beatPos: Double, beatsPerSample: Double) -> Bool {
        playing && UInt8(truncatingIfNeeded: run) == w.run && (line - beatPos) / beatsPerSample > 1e-3
    }
    /// Does the run end before a window that starts at `beatPos`? (Asked once more by the reel, which goes first.)
    @inline(__always) private func gateRunEnds(playing: Bool, beatPos: Double, windowBeats: Double) -> Bool { scenePrevValid && (!playing || abs(beatPos - scenePrevEnd) > max(1e-3, 2 * windowBeats)) }
    /// The same word for a loop of the reel, which plays beside the Router: what is out in the window that starts at `beatPos`, and what from which beat on. Before the Router has this window.
    func gateForReel(_ word: UInt64, playing: Bool, beatPos: Double, beatsPerSample: Double, frames: Int64, sampleRate: Double) -> ReelShut {
        guard word != 0 else { return ReelShut() }
        let w = FourfoldEmitterWord(word), run = gateRunEnds(playing: playing, beatPos: beatPos, windowBeats: Double(frames) * beatsPerSample) ? gateRun &+ 1 : gateRun
        guard beatsPerSample > 0, let line = w.line, w.serial != gateSerial, gateIsAhead(w, line, playing: playing, run: run, beatPos: beatPos, beatsPerSample: beatsPerSample) else { return ReelShut(out: w.after, after: w.after) }
        return ReelShut(out: w.out, after: w.after, line: line, end: line - max(1, sampleRate * EmitterGateTiming.beforeLine) * beatsPerSample)
    }
    /// The outputs in `to` are out from now on, and no others.
    private func gateLand(_ to: UInt8, since: Double, at t: Int64, out: MIDIEmitter?) {
        for o in 0..<4 {
            let bit = UInt8(1) << UInt8(o)
            if gateOut & bit != 0, to & bit == 0 { gateSince[o] = since; if gateCleared == 0 { gateComesIn(o) } }
            if to & bit != 0, gateOut & bit == 0 { for i in voices.indices where voices[i].active && voices[i].gateOut == Int8(o) { closeVoice(i, atSample: max(t, voices[i].onSample), out: out) } }
        }
        gateOut = to; gateTo = to; gateCleared = 0
    }
    /// §2.5: an output that comes in has no CC standing that it knows of (another deck may have moved it): its next hit sets it, as after a mute.
    private func gateComesIn(_ o: Int) {
        let ch = (busChannels[o] &- 1) & 15
        for k in (o * Self.ccSlotsPer)..<((o + 1) * Self.ccSlotsPer) {
            let bit = UInt16(1) << UInt16(k)
            ccArmedMask &= ~bit; ccRecValid &= ~bit; ccLastSentVal[k] = -1
            let cc = emitterCCs[k].ccNumber
            if cc >= 0, cc < 128 { modLastVal[Int(ch) * 128 + cc] = -1; modLastVal[(o + 1) * 2048 + Int(ch) * 128 + cc] = -1 }
        }
    }
    /// The end `t` of a held note, or its cut if its output goes out in this window and that is sooner.
    @inline(__always) private func gateEndOf(_ i: Int, _ t: Int64) -> Int64 {
        guard voices[i].gateOut >= 0, gateCutting & (UInt8(1) << UInt8(voices[i].gateOut)) != 0 else { return t }
        return min(t, max(voices[i].onSample, voices[i].onSample < gateCutSample ? gateCutSample : gateEndSample))
    }
    /// Before the notes that are due end: what an output going out holds, and would hold past the cut, but not past this window, ends at the cut. (What is longer waits for `gateSweep`, so that the part's next hit can still end it.)
    private func gateEndDue(windowEnd: Int64, out: MIDIEmitter?) {
        for i in voices.indices where voices[i].active && voices[i].gateOut >= 0 && gateCutting & (UInt8(1) << UInt8(voices[i].gateOut)) != 0 && voices[i].offSample <= windowEnd {
            let end = voices[i].onSample < gateCutSample ? gateCutSample : gateEndSample
            guard voices[i].offSample > end else { continue }
            if i >= Router.voiceModeBase { voices[i].offSample = end } else { closeVoice(i, atSample: end, out: out) }   // (an ABS or REL note ends after the window's strikes: `drainModeVoices`)
        }
    }
    /// §2.3: a note about to sound at `t`, or the window's end: whatever an output going out still holds past a cut that is before `t` ends there, on its own cable and on ALL.
    private func gateSweep(upTo t: Int64, out: MIDIEmitter?) {
        guard t >= gateCutSample else { return }
        for i in voices.indices where voices[i].active && voices[i].gateOut >= 0 && gateCutting & (UInt8(1) << UInt8(voices[i].gateOut)) != 0 {
            let end = voices[i].onSample < gateCutSample ? gateCutSample : gateEndSample
            if end <= t, voices[i].offSample > end { closeVoice(i, atSample: max(end, voices[i].onSample), out: out) }
        }
    }
    /// The end of a window: the cuts that no note asked for, and the line that has passed.
    private func gateEnd(windowEnd: Int64, out: MIDIEmitter?) {
        if gateCutting != 0 { gateSweep(upTo: windowEnd - 1, out: out); gateCutting = 0 }
        guard gateLineSample < windowEnd else { return }
        for o in 0..<4 where gateOut & ~gateTo & (UInt8(1) << UInt8(o)) != 0 { gateSince[o] = gateLine }
        gateOut = gateTo; gateSerial = gateWaiting; gateCleared = 0
        gateLine = .infinity; gateLineSample = .max; gateEndSample = .max; gateCutSample = .max
        gateSeen = FourfoldEmitterSeen(out: gateOut, serial: gateSerial).packed
    }
    /// Does output `o` send any CC of its own in this window, from where (an output coming in: from the line), and up to where (one going out: the line)?
    @inline(__always) private func gateSendsCC(_ o: Int, windowEnd: Int64) -> Bool {
        guard gateOn, gateOut & (UInt8(1) << UInt8(o)) != 0 else { return true }
        return gateTo & (UInt8(1) << UInt8(o)) == 0 && gateLineSample < windowEnd
    }
    @inline(__always) private func gateCCFrom(_ o: Int, _ windowStart: Int64) -> Int64 { gateOn && gateOut & (UInt8(1) << UInt8(o)) != 0 && gateLineSample != .max ? max(windowStart, gateLineSample) : windowStart }
    @inline(__always) private func gateCCTo(_ o: Int, _ windowEnd: Int64) -> Int64 { gateOn && gateTo & ~gateOut & (UInt8(1) << UInt8(o)) != 0 ? min(windowEnd, gateLineSample) : windowEnd }
    /// Would a message at `t` come from an output going out, on the line or after it? (A scene that lands on the line splits the buffer at the sample before it, and then the line is a fraction of a sample ahead still.)
    @inline(__always) private func gateIsPast(_ o: Int, _ t: Int64) -> Bool { gateOn && gateTo & ~gateOut & (UInt8(1) << UInt8(o)) != 0 && t >= gateLineSample }

    // ANSWER ferry (2026-11-02): per-lane CYCLE phase and TRADE. ENGINE state (spec 9.5) — never saved, never an undo step; the latches reset at a transport edge (a run starts at unit 0, phase A). `answerEngaged` false (no lane
    // has a cycle or a TRADE — the whole of today's documents) means nothing below is read and the lane loop is the old one, byte for byte.
    private var answerLatch = [EuclideousCycleLatch](repeating: EuclideousCycleLatch(), count: 4)   // per PHASE lane (the lower lane of a SWAP pair owns the pair's)
    private var answerUnitIndex = [Int](repeating: 0, count: 4)       // units elapsed under the latched unit at the last window start — a change there is a boundary at or before it
    private var answerFreshRun = true                                  // the first window of a run is itself a boundary: unit 0 begins
    private var answerEngaged = false
    private var answerBoundary = [Double](repeating: .infinity, count: 4)   // per LANE: the musical beat inside this window where its phase changes (.infinity = none)
    private var answerBeforeBits: UInt8 = 0                            // bit n: lane n is in phase B before its boundary…
    private var answerAfterBits: UInt8 = 0                             // …and from it
    private var answerTradeBits: UInt8 = 0                             // bit n: lane n has TRADE on and is enabled
    private var answerFlipAtStart: UInt8 = 0                           // bit n: lane n's phase at this window's start differs from where the last window left it (a boundary landed between windows)
    private var answerPrevAfterBits: UInt8 = 0
    private var answerTraderOf = [UInt8](repeating: 0, count: 4)      // per lane Y: the lanes that trade WITH Y
    // TRADE: one hit's strike set as the lane resolved it, taken BEFORE its own emission rewrites the scratch (the hocket remap compacts and expands it), for the lanes that emit it on its behalf.
    private var tradeRecCount = 0
    private var tradeRecRaw = [Int](repeating: 0, count: 9)
    private var tradeRecRank = [UInt8](repeating: 0, count: 9)
    private var tradeRecGate = [Double](repeating: 0, count: 9)
    private var tradeRecPoly = [Double](repeating: 0, count: 9)
    private var tradeRecNotesMask: UInt16 = 0
    private var tradeRecSlotBits: UInt64 = ~0
    private var tradeRecHadRiff = false
    // ANSWER status for the UI poll: each lane's running cycle (the phase bar's playhead, the VoiceOver words) and its pool as it is choosing from it right now (the POOL tab's NOW row). Written on the render thread, read on the main
    // thread — display only, the same plain-property hand-off as the FREEZE status; fixed-size, never reallocated.
    private let laneStat = EuclideousLaneStatusStore()   // each lane's pool as it is choosing from it + the POOL status: plain fixed memory (cross-thread display feed)
    func euclideousAnswerStatus() -> [EuclideousAnswerLaneStatus] { laneStat.answerSnapshot() }
    func euclideousLanePoolStatus() -> [EuclideousLanePoolStatus] { laneStat.snapshot() }
    private func answerResetRun() {
        answerFreshRun = true
        for i in 0..<4 { answerLatch[i].reset(); answerUnitIndex[i] = 0; answerBoundary[i] = .infinity }
        answerEngaged = false; answerBeforeBits = 0; answerAfterBits = 0; answerTradeBits = 0; answerFlipAtStart = 0; answerPrevAfterBits = 0
        for i in 0..<4 { answerTraderOf[i] = 0; laneStat.answer[i] = EuclideousAnswerLaneStatus() }
    }
    /// Is lane `lane` in phase B at musical beat `m` this window? (Its boundary, if one falls inside the window, is `answerBoundary`; the bits are per LANE, resolved through its phase lane at plan time.)
    @inline(__always) private func answerPhaseIsB(lane: Int, atBeat m: Double) -> Bool {
        guard answerEngaged, lane >= 0, lane < 4 else { return false }
        return ((m + 1e-9 < answerBoundary[lane] ? answerBeforeBits : answerAfterBits) >> UInt8(lane)) & 1 != 0
    }

    /// The plan for one Euclideous window `(windowStartBeat, windowEndBeat]`: which lanes already run on L (a landed snap the document has not caught up with), which land at a grid line in this window, and the
    /// scratch line arrays the two segments read (`lockLinesBefore` for ticks before the line, `lockLinesAfter` from it).
    private func planLocks(locks: [EuclideousLockSnap], lines: [EuclidLine], revs: UInt32, windowStartBeat: Double, windowEndBeat: Double) {
        lockAnyActive = false; lockHasSplit = false; lockPerturbedMask = 0
        let discontinuity = !lockPrevValid || abs(windowStartBeat - lockPrevWindowEnd) > 1e-3   // a start / loop / seek: the first window's own start may sit on a line
        lockPrevValid = true; lockPrevWindowEnd = windowEndBeat
        let spoken = EuclideousLockLive.hasSpoken(lockLiveWord)
        let heldBits = spoken ? EuclideousLockLive.heldMask(lockLiveWord) : 0
        let liveRevs = EuclideousLockLive.revs(lockLiveWord)
        for lane in 0..<4 {
            lockFromStart[lane] = false; lockAtSplit[lane] = false
            guard lane < locks.count, lane < lines.count, locks[lane].on, let L = locks[lane].state else { lockOverrideActive[lane] = false; continue }
            let snapRev = EuclideousLockLive.rev(revs, lane: lane)
            let flightNow = spoken && EuclideousLockLive.rev(liveRevs, lane: lane) != snapRev
            lockInFlightFor[lane] = flightNow ? lockInFlightFor[lane] + lockWindowSeconds : 0
            if lockOverrideActive[lane] {
                if snapRev != lockOverrideRev[lane] { lockOverrideActive[lane] = false }   // a snapshot built after the page applied the snap (or after a user edit): it is authoritative again
                else { lockFromStart[lane] = true; lockAnyActive = true; lockPerturbedMask |= UInt8(1) << UInt8(lane); continue }
            }
            guard let g = euclideousLockLineIn(grid: locks[lane].grid, barBeats: beatsPerBar, after: windowStartBeat, through: windowEndBeat, inclusiveStart: discontinuity) else { continue }
            let held = (heldBits >> UInt8(lane)) & 1 != 0
            let inFlight = flightNow && lockInFlightFor[lane] < 1.0
            guard euclideousLockSnapsAtLine(deviated: locks[lane].deviated ?? euclideousLockDeviated(line: lines[lane], from: L), held: held, editInFlight: inFlight) else { continue }   // BUG HUNT 2026-12-12: the snapshot's baked answer (no lane copies / array builds on this thread)
            lockOverrideActive[lane] = true; lockOverrideRev[lane] = snapRev
            lockAtSplit[lane] = true
            if !lockHasSplit || g < lockSplitBeat { lockSplitBeat = g }   // lines sit on whole beats, a window is under a beat: one line per window
            lockHasSplit = true; lockAnyActive = true; lockPerturbedMask |= UInt8(1) << UInt8(lane)
            lockSnapSeqPacked = EuclideousLockLive.bumped(lockSnapSeqPacked, lane: lane)
            lockSnapBeatsV[lane] = g
        }
        guard lockAnyActive else { return }
        lockLinesBefore.removeAll(keepingCapacity: true); lockLinesAfter.removeAll(keepingCapacity: true)
        for j in 0..<lines.count {
            var before = lines[j], after = lines[j]
            if j < locks.count, locks[j].on, let L = locks[j].state {
                if lockFromStart[j] || lockAtSplit[j] { L.applied(to: &after) }
                if lockFromStart[j] { L.applied(to: &before) }
            }
            lockLinesBefore.append(before); lockLinesAfter.append(after)
        }
    }
    /// ANSWER ferry (2026-11-02), 5.2 / 5.3: this window's cycle phases and trades, in musical beats. A lane with a cycle alternates phase A and phase B, EACH units each (a unit is a host bar, or a PASS of the rhythm the lane
    /// plays in phase A — the borrowed pattern's lap under COPY / FILL), counted from the transport start. The phase is decided at unit boundaries ONLY: the settings a cycle runs on are LATCHED at a boundary of the unit then in
    /// force (`EuclideousCycleLatch`), so an edit to EACH / UNIT, or a cycle STARTING, waits for the next boundary. At most ONE boundary per phase lane is split out of a window (a pass shorter than a host buffer lags by a
    /// window: the next window's start catches up); under a lock split the boundary waits for the next window. Both lanes of a SWAP pair take their phase from the lower-numbered lane.
    private func planAnswer(lines: [EuclidLine], mStart ws: Double, mEnd we: Double, defaultRateBeats: Double, splitSuppressed: Bool) {
        answerEngaged = false; answerBeforeBits = 0; answerAfterBits = 0; answerTradeBits = 0
        for i in 0..<4 { answerBoundary[i] = .infinity; answerTraderOf[i] = 0; laneStat.answer[i] = EuclideousAnswerLaneStatus() }
        let n = min(4, lines.count)
        let fresh = answerFreshRun
        answerFreshRun = false
        var engaged = false
        for i in 0..<n {
            guard lines[i].answerTradeOnResolved, lines[i].enabledResolved else { continue }
            let w = lines[i].answerTradeWithResolved(ownLane: i)
            guard w < n else { continue }
            answerTradeBits |= UInt8(1) << UInt8(i); answerTraderOf[w] |= UInt8(1) << UInt8(i); engaged = true
        }
        let barBeats = max(1e-9, beatsPerBar)
        func barIndex(_ m: Double) -> Int { Int(((m + 1e-9) / barBeats).rounded(.down)) }
        let startBeat = euclideousListenTransportStartBeat
        for pl in 0..<n {
            guard euclideousAnswerPhaseLane(lane: pl, lines: lines) == pl else { continue }
            let live = euclideousAnswerHasCycle(lines[pl])
            var latch = answerLatch[pl]
            if !live && !latch.known { continue }
            let L = lines[pl]
            let liveEach = L.answerCycleEachResolved, liveUnit = L.answerCycleUnitResolved
            // PASSES count the restarts of the rhythm the lane plays in PHASE A: the borrowed pattern's lap and restart chain under COPY / FILL, else its own.
            var lap = 0.0
            var chain = EuclideousRestartChain.free
            if liveUnit == .passes || latch.unit == .passes {
                let src = L.answerRhythmOnResolved ? L.listenSourceResolved(ownLane: pl) : -1
                let borrowed = src >= 0 && src < lines.count && src != pl
                let rl = borrowed ? lines[src] : L
                let steps = max(2, min(16, rl.steps))
                lap = borrowed ? Double(euclideousListenBorrowedLap(n: steps, followerDirection: L.listenDirectionResolved, sourceDirection: rl.directionResolved)) * ((rl.rate?.beats ?? defaultRateBeats) / pow(2.0, Double(L.listenSpeedResolved)))
                               : Double(euclidCycleLen(L.directionResolved, n: steps)) * (L.rate?.beats ?? defaultRateBeats)
                chain = euclideousLaneRestartChains(line: rl, lane: borrowed ? src : pl, barBeats: barBeats, lapBeats: lap).rhythm   // RESTART UNITS: the active BAR chain, else FREE
            }
            func passIndex(_ m: Double) -> Int64 { lap > 0 ? euclideousPassIndex(beat: m, lapBeats: lap, barBeats: barBeats, rhythmChain: chain) : 0 }
            let startPass = passIndex(startBeat), startBar = barIndex(startBeat)
            func units(_ unit: EuclideousAnswerCycleUnit, _ m: Double) -> Int {
                unit == .bars ? max(0, barIndex(m) - startBar) : max(0, Int(passIndex(m) - startPass))
            }
            if fresh {
                latch.boundary(liveActive: live, liveEach: liveEach, liveUnit: liveUnit, barUnitsSinceStart: units(.bars, ws), passUnitsSinceStart: units(.passes, ws))
                answerUnitIndex[pl] = units(latch.unit, ws)
            } else if !latch.known {
                latch.standBy(liveUnit: liveUnit)
                answerUnitIndex[pl] = units(latch.unit, ws)
            } else if units(latch.unit, ws) != answerUnitIndex[pl] {   // a boundary of the unit in force lies at or before this window's start: take the live settings
                latch.boundary(liveActive: live, liveEach: liveEach, liveUnit: liveUnit, barUnitsSinceStart: units(.bars, ws), passUnitsSinceStart: units(.passes, ws))
                answerUnitIndex[pl] = units(latch.unit, ws)
            }
            if !latch.active && !live { latch.reset(); answerUnitIndex[pl] = 0; answerLatch[pl] = latch; continue }   // the cycle ended and its last boundary has passed
            answerLatch[pl] = latch
            engaged = true
            let phaseNow: EuclideousCyclePhase = latch.active ? latch.phase : .a
            var boundaryBeat = Double.infinity
            var phaseAfter = phaseNow
            if !splitSuppressed {
                let nb: Double = latch.unit == .bars
                    ? Double(barIndex(ws) + 1) * barBeats
                    : (lap > 0 ? euclideousPassStart(passIndex(ws) + 1, lapBeats: lap, barBeats: barBeats, rhythmChain: chain) : Double.infinity)
                if nb > ws + 1e-9, nb <= we + 1e-9 {   // a boundary AT the window's end belongs to this window: its end-tick (see `iterateTicks`) would otherwise run in the old phase and again, next window, in the new
                    var sim = latch
                    sim.boundary(liveActive: live, liveEach: liveEach, liveUnit: liveUnit, barUnitsSinceStart: units(.bars, nb), passUnitsSinceStart: units(.passes, nb))
                    boundaryBeat = nb
                    phaseAfter = sim.active ? sim.phase : .a
                }
            }
            func put(_ lane: Int) {
                answerBoundary[lane] = boundaryBeat
                if phaseNow == .b { answerBeforeBits |= UInt8(1) << UInt8(lane) }
                if phaseAfter == .b { answerAfterBits |= UInt8(1) << UInt8(lane) }
            }
            put(pl)
            let pairPartner = euclideousAnswerPairPartner(lane: pl, lines: lines)
            if let partner = pairPartner { put(partner) }
            if latch.active {   // the phase bar's playhead and the spoken "n of m": the unit now in force, and how far through it this window starts
                let u = units(latch.unit, ws)
                var frac = 0.0
                if latch.unit == .bars { frac = (ws - Double(barIndex(ws)) * barBeats) / barBeats }
                else if lap > 0 {
                    let q = passIndex(ws)
                    let a = euclideousPassStart(q, lapBeats: lap, barBeats: barBeats, rhythmChain: chain), b = euclideousPassStart(q + 1, lapBeats: lap, barBeats: barBeats, rhythmChain: chain)
                    frac = b > a ? (ws - a) / (b - a) : 0
                }
                let st = EuclideousAnswerLaneStatus(running: true, phaseB: phaseNow == .b, unitInHalf: (u % (2 * latch.each)) % latch.each, each: latch.each,
                                                   progress: euclideousAnswerPhaseProgress(unitsSinceStart: u, fractionOfUnit: frac, each: latch.each))
                laneStat.answer[pl] = st
                if let partner = pairPartner { laneStat.answer[partner] = st }
            }
        }
        answerEngaged = engaged
        answerFlipAtStart = answerBeforeBits ^ answerPrevAfterBits
        answerPrevAfterBits = answerAfterBits
    }

    /// §5.2 + "the mute kicks in immediately" (Paul 2026-10-21): the moment solo silences a lane its already-sounding notes END NOW (a note-off at this window's first sample) and its pending ratchet / roll repeats are
    /// dropped — a LANES mute lets them ring out, but a solo that left the other lanes sounding for a gate's length read as a delay. Only the solo-silenced lanes' own voices (tagged at the strike) are touched; every
    /// note-on still gets its note-off (`closeVoice` owns the refcount), so nothing is left sounding.
    private func cutSoloSilencedLanes(soloMask: UInt8, partMask: UInt8 = 0, atSample t: Int64, out: MIDIEmitter?) {
        guard soloMask & 0x0F != 0 || partMask != 0 else { return }
        if partMask == 0 {   // lane solo alone: exactly the old sweep
            for lane in 0..<4 where euclideousSoloSilences(lane: lane, soloMask: soloMask) { cutLaneVoices(lane, atSample: t, out: out) }
            return
        }
        // PER-PART SOLO (MIX v2 §7.3): a lane with neither part audible is cut whole; a silenced part of a lane that still sounds is cut by its part bus (a passed hocket note sounding on it included)
        let bits = euclideousSoloSilencedPartBits(soloMask: soloMask, partMask: partMask)
        for lane in 0..<4 where euclideousLaneSilencedBySolo(lane: lane, soloMask: soloMask, partMask: partMask) { cutLaneVoices(lane, atSample: t, out: out) }
        for bus in 0..<8 where bits & (UInt8(1) << UInt8(bus)) != 0 { cutPartVoices(bus, atSample: t, out: out) }
    }
    /// Every sounding voice of Euclideous part bus `bus` (0–7) and its share of every pending deferred strike, ended at `t` (each voice's note-off still goes through `closeVoice`'s refcount).
    private func cutPartVoices(_ bus: Int, atSample t: Int64, out: MIDIEmitter?) {
        let bit = UInt8(1) << UInt8(bus)
        for i in voices.indices where voices[i].active && voices[i].euclideousLane >= 0 && Int(voices[i].bus) == bus && !voices[i].kitAudition { closeVoice(i, atSample: t, out: out) }   // an audition note: see cutLaneVoices
        for i in echoTails.indices where echoTails[i].active && echoTails[i].lane >= 0 && echoTails[i].busMask & bit != 0 {
            echoTails[i].busMask &= ~bit
            if echoTails[i].busMask == 0 { echoTails[i].active = false }
        }
    }
    /// Every sounding voice and pending deferred strike of Euclideous lane `lane`, ended at `t` (each voice's note-off still goes through `closeVoice`'s refcount, so nothing is left sounding).
    private func cutLaneVoices(_ lane: Int, atSample t: Int64, out: MIDIEmitter?) {
        let tag = Int8(lane)
        // (2026-12-15) A one-shot audition note is never cut here — a selector touch also begins a hold, whose on / off cut and solo sweep would
        // end it the moment it started. It always ends at its own 120 ms off (or at the lane's next audition).
        // HANGING NOTES (2026-12-22): this cut is stamped at the window's START, and a deferred strike (RATCH, a FEEL / NUDGE push) may sound LATER in the same window: its off went out before its on, and the note hung.
        // Such a note ends where it begins.
        for i in voices.indices where voices[i].active && voices[i].euclideousLane == tag && !voices[i].kitAudition { closeVoice(i, atSample: t >= 0 ? max(t, voices[i].onSample) : t, out: out) }
        for i in echoTails.indices where echoTails[i].active && echoTails[i].lane == tag { echoTails[i].active = false }
    }

    // Collision refcount (§7, normative): per (bus, channel, note). Note-ONs always emit
    // (re-articulation is audible truth); the wire note-OFF is emitted only when the LAST instance
    // releases — so a sustained note never drops under a same-pitch arp. 4 buses × 16 ch × 128 notes.
    // 5 cables (CARD BACKS, 2026-10-28): 0 = ALL, then the outputs A–D (`FourfoldPorts`).
    private var refcount = [UInt8](repeating: 0, count: FourfoldPorts.cableCount * 16 * 128)
    private var distinctSounding = 0   // number of (cable,ch,note) with refcount > 0 (diag; kept incrementally)

    // EMITTER RATCHET (RATCH tab ferry, 2026-10-28): the four output ratchets of this window (the Euclideous row's; all OFF ⇒ the engine below is exactly the old one), the per-output hit counters (fixed-size value storage — no
    // allocation), a serial for the window (two lanes hitting one output at the SAME sample in the SAME window share one decision), and the per-output pattern index the UI polls (one byte per output, 0xFF = none yet).
    // The counters are a new, sanctioned exception to "derived, never accumulated": c_X counts what the whole silence pipeline let through, so it has no closed form (CLAUDE.md invariant 2).
    private var emitterRatchets = EmitterRatchetSnap()
    private var emitterSpillAny = false            // RATCH LENGTH ferry (2026-11-15): an ON emitter has LENGTH 2/3/4 or AUTO — the ONLY case `chokeEmitterTails` runs. False (every ½/1 / pre-ferry doc) ⇒ no choke ⇒ byte-identical.
    private var emitterCounter = EmitterRatchetCounter()
    private var emitterWindowSerial: Int64 = 0
    private(set) var emitterIndexLive: UInt32 = 0xFFFF_FFFF
    // DRUM RATCH ON THE LANES (Docs/ferry-drum-ratch-lanes.md) §3: the eight lane ratchets of the Euclideous row (all off ⇒ none of this is reached), their counts (a sanctioned accumulation, as the output counters: reset with them),
    // the index each part's last due step fell on (one byte per slot = lane·2 + part, 0xFF = none yet; polled by the UI), and what the tick in flight is for its lane's two parts (set where the tick's walks are set, read by its `emitHit`).
    private var laneRatchets = LaneRatchetSnap()
    private var laneRatchetCounter = LaneRatchetCounter()
    private(set) var laneRatchetIndexLive: UInt64 = ~0
    /// §3.10 / §4.9: each lane's counts and place (`LaneRatchetCounter.packed`), one word a lane, for the page's ticks.
    private(set) var laneRatchetStateLive = SIMD4<UInt64>(repeating: ~0)
    private var laneRatchValid = false, laneRatchDrumDue = false, laneRatchKitDue = false
    private var laneRatchDrumV: Int64 = 0, laneRatchKitV: Int64 = 0
    /// §3.10: per NOTE VIEW event, the lane's own ratchets on this hit — bits 0…2 the DRUM's strikes (0 = it did not ratchet), bit 3 CHANCE stopped the DRUM's; bits 4…6 and 7 the same for the KIT.
    private let nvLaneRatch = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 4 * Router.noteViewRing)
    /// §3.10: low nibble = the outputs that RATCHETED this hit, high nibble = the outputs where P(index) was a hit but CHANCE failed; one byte per NOTE VIEW event, parallel to the other `nv…` arrays.
    private let nvEmitMasks = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 4 * Router.noteViewRing)
    // KIT SOURCE (2026-11-23): the Euclideous row's render-ready drum kit — the one the render thread reads (the pool build in `runEuclidLine` and the per-rank velocity scale in `emitOneOutput`). Set per window from `p.kitSnap`; `anyOn` false (the default) ⇒ every KIT branch is skipped.
    private var euclideousKit = EuclideousKitSnap.none
    private var euclideousMelVel = EuclideousMelVelSnap()   // VELOCITY GRID §2.3: the MELODIC lanes' RIFF/STACK walks (inactive ⇒ untouched)
    private var euclideousGate = EuclideousGateSnap()       // GATE TAB §2.3: every part's gate walk + SHORT/LONG (set per window from `p.gateSnap`)
    /// GATE TAB §2.4: whether the strike in flight is a PLAIN note (its part's next note-on ends it). Set by the hit's `gateBeatsOf` and the strike sites that
    /// are exempt (POLY / TIE / RING / RUN); read by `emitOneOutput` (voice tag) and `pushEchoTail` (a deferred strike carries it). A plain value — no state between ticks.
    private var euclideousStrikeEndsOnNext = true
    /// GATE TAB (review 2026-12-09): false for an emitter ratchet's 2nd…nth strike — those are repeats on ONE output, so they must not end the part's note on the outputs that do not ratchet (`euclideousEndPartHolds`).
    private var euclideousStrikeEndsPart = true
    /// GATE TAB §2.6: each part's last SENT note length as its nearest stop — byte (lane·2 + part) = stop index + 1 (20 = NEXT), 0 = none yet. Lock-free like `drumLiveVel`.
    private(set) var drumLiveGate: UInt64 = 0
    /// GATE TAB §2.3: lane `x`'s DRUM/RIFF (second false) or KIT/STACK gate length in beats at musical `beat` — the gate walk's column (the velocity walks' own
    /// ordinal rules, on the gate fields), the session gate `grid`'s level there, SHORT→LONG. ∞ = NEXT.
    @inline(__always) private func euclideousGateLenBeats(lane x: Int, second: Bool, beat: Double, beatsPerBar bpb: Double, allChain: [UInt8], grid: SIMD8<UInt8>) -> Double {
        guard x >= 0, x < 4 else { return 0.25 }
        let i = x * 2 + (second ? 1 : 0), g = euclideousGate
        let level = euclideousGateLevel(lane: x, second: second, beat: beat, beatsPerBar: bpb, allChain: allChain, grid: grid)
        let S = g.shortBeats[i] < 0 ? bpb : g.shortBeats[i], L = g.longBeats[i] < 0 ? bpb : g.longBeats[i]
        return euclideousGateLengthBeatsRaw(level: level, flip: g.flip[i], shortBeats: S, longBeats: L, barBeats: bpb)
    }
    /// The session gate grid's level (1…4) under the part's gate walk at `beat` — AS SAVED, ABS and REL alike.
    @inline(__always) private func euclideousGateLevel(lane x: Int, second: Bool, beat: Double, beatsPerBar bpb: Double, allChain: [UInt8], grid: SIMD8<UInt8>) -> Int {
        guard x >= 0, x < 4 else { return 1 }
        let i = x * 2 + (second ? 1 : 0), g = euclideousGate
        let drum = euclideousKit.kitOn(x)   // D2: a DRUM lane's rows follow their own chain (DRUM → RHYTHM, KIT → KIT); a MELODIC lane anchors on ALL only
        var anchor = euclideousAllAnchor(beat: beat, barBeats: bpb, chain: allChain, start: sceneStartNow)
        if drum { anchor = max(anchor, second ? walkOriginKitBeat[x] : walkOriginRhythmBeat[x]) }
        let pos16 = max(0, beat - anchor) * 4
        let k = euclideousVelWalkOrdinal(every: g.every[i], positionSixteenths: pos16, beatsPerBar: bpb, stepSixteenths: velWalkStepBeats * 4,
                                         hitOrdinal: (drum && !second) ? velWalkHitOrdRhythm : velWalkHitOrd)
        let c = euclideousVelWalkColumn(ordinal: k, direction: g.dir[i], length: max(1, min(8, g.len[i])), shift: g.shift[i], stride: max(1, g.stride[i]))
        return (c >= 0 && c < 8) ? Int(grid[c]) : 1
    }
    // GATE ABS | REL AND OFF (2026-12-22). A strike whose part is in ABS or REL sets `euclideousStrikeMode` for the voices it opens; nothing below runs while no such note sounds.
    private var euclideousStrikeMode = false
    private var modeVoicesActive = 0
    private var openVoiceKeepOff: Int64 = -1
    /// Per key: when its last AS SAVED off goes out. Such an off is sent before the buffer's strikes are decided (R1), so one meant for the very instant an ABS or REL note starts can round a sample or two AFTER it and
    /// silence it. Then the new note starts at that off instead. What the AS SAVED part sends is untouched. (An off further inside the new note still cuts it: the accepted 2.5 limit.)
    private var savedOffAt = [Int64](repeating: .min, count: FourfoldPorts.cableCount * 16 * 128)
    private var openVoiceLater: Int64 = .max     // §2.5: the note just opened starts BEFORE one of the same key that is already on the wire (another lane, struck earlier in this buffer): it must end by then
    /// Addendum A.1: each part's (lane·2 + part) next SOUNDING note as last predicted: its pitches (128 bits), when it strikes, where a held copy must end (the guard's gap before it), its outputs. A value; cleared at every flush.
    private struct ModeRepeat { var lo: UInt64 = 0, hi: UInt64 = 0, at: Int64 = 0, end: Int64 = 0, outs: UInt8 = 0
        @inline(__always) func has(_ n: UInt8) -> Bool { n < 64 ? (lo >> UInt64(n)) & 1 != 0 : (hi >> UInt64(n - 64)) & 1 != 0 }
        mutating func add(_ n: UInt8) { if n < 64 { lo |= UInt64(1) << UInt64(n) } else { hi |= UInt64(1) << UInt64(n & 63) } } }
    private var modeRepeats = [ModeRepeat](repeating: ModeRepeat(), count: 8)
    private var modeMinSamples: Int64 = 0        // MIN NOTE at this window's tempo
    private var euclideousFillOriginNow = 0.0                         // the rhythm restart the slot in flight counts from
    private var euclideousFillRegionNow: EuclideousFillRegion? = nil   // the region of the slot in flight (nil on a ×1 step) — the due scan starts from it
    @inline(__always) private func partHasMode(_ i: Int) -> Bool { i >= 0 && i < 8 && (euclideousGate.modeParts >> UInt8(i)) & 1 != 0 }
    /// The off a note of part `bus` may have: its own, or the guard's gap before the same pitch strikes again from this part (never under MIN NOTE — then it ends at that strike, §2.5).
    @inline(__always) private func modeRepeatEnd(bus: Int, cable: UInt8, note: UInt8, on: Int64, off: Int64) -> Int64 {
        let r = modeRepeats[bus & 7]
        guard r.at > on, off > r.end, r.has(note), cable == 0 ? r.outs != 0 : (r.outs >> (cable - 1)) & 1 != 0, r.end - on >= modeMinSamples else { return off }
        return r.end
    }
    private func setModeRepeat(bus: Int, _ r: ModeRepeat) {
        modeRepeats[bus & 7] = r
        guard modeVoicesActive > 0, r.at > 0 else { return }
        for i in Router.voiceModeBase..<voices.count where voices[i].active && Int(voices[i].bus) == bus { voices[i].offSample = modeRepeatEnd(bus: bus, cable: voices[i].cable, note: voices[i].note, on: voices[i].onSample, off: voices[i].offSample) }
    }
    private func clearModeRepeats() { for i in modeRepeats.indices { modeRepeats[i] = ModeRepeat() } }
    /// §2.5 the pitch changes hands: every held note on this key ends at `t` and its own end is dropped, when it or the new note is an ABS or REL part's. Two AS SAVED notes never come here.
    /// Two parts striking one key at the same instant can round a sample apart, and which way depends on the buffer; within 2 samples they are ONE instant: the new note starts with the other, and the
    /// later part's length (lane, then stack / kit) holds, whichever came first. Returns the onset to use; `openVoiceKeepOff` ≥ 0 is the length to keep.
    private func takePitch(cable: UInt8, chan: UInt8, note: UInt8, bus: UInt8, at t0: Int64, out: MIDIEmitter?) -> Int64 {
        let from = euclideousStrikeMode ? 0 : Router.voiceModeBase
        var t = t0
        for i in from..<voices.count where voices[i].active && voices[i].note == note && voices[i].cable == cable && voices[i].chan == chan && !voices[i].silent && voices[i].onSample > t0 && voices[i].onSample <= t0 + 2 { t = max(t, voices[i].onSample) }
        for i in from..<voices.count where voices[i].active && voices[i].note == note && voices[i].cable == cable && voices[i].chan == chan && !voices[i].silent {
            guard voices[i].onSample <= t else { openVoiceLater = min(openVoiceLater, voices[i].onSample); continue }
            if t - voices[i].onSample <= 2, voices[i].bus > bus, voices[i].offSample != .max { openVoiceKeepOff = max(openVoiceKeepOff, voices[i].offSample) }
            closeVoice(i, atSample: min(voices[i].offSample, t), out: out)
        }
        return t
    }
    /// The ABS and REL notes due in this window end here, once every strike of the window is decided (`drainDue` leaves them), so a repeat struck in the same window still finds them open.
    private func drainModeVoices(windowStart: Int64, windowEnd: Int64, out: MIDIEmitter?) {
        guard modeVoicesActive > 0 else { return }
        for i in Router.voiceModeBase..<voices.count where voices[i].active && voices[i].offSample <= windowEnd { closeVoice(i, atSample: max(voices[i].offSample, windowStart), out: out) }
    }
    /// A slot for an ABS or REL note; when all are taken the oldest of them ends now (§2.7).
    private func modeVoiceSlot(at t: Int64, out: MIDIEmitter?) -> Int {
        var oldest = Router.voiceModeBase
        for i in Router.voiceModeBase..<voices.count { if !voices[i].active { return i }; if voices[i].onSample < voices[oldest].onSample { oldest = i } }
        closeVoice(oldest, atSample: min(voices[oldest].offSample, max(t, voices[oldest].onSample)), out: out)
        return oldest
    }
    /// §2.1 the part's row value this hit, in the mode's unit (ms or %).
    @inline(__always) private func euclideousGateModeValue(lane x: Int, second: Bool, beat: Double, beatsPerBar bpb: Double, allChain: [UInt8], grid: SIMD8<UInt8>) -> Double {
        let i = x * 2 + (second ? 1 : 0)
        guard partHasMode(i) else { return 0 }
        let v = euclideousGateModeLength(euclideousGate.modeRaw[i] == 1 ? .abs : .rel, level: euclideousGateLevel(lane: x, second: second, beat: beat, beatsPerBar: bpb, allChain: allChain, grid: grid),
                                         flip: euclideousGate.flip[i], short: euclideousGate.modeShort[i], long: euclideousGate.modeLong[i])
        return v > 0 ? v : euclideousGate.modeLong[i] / 3   // SHORT at OFF: row 1 is withheld (`partOff`); in a fill or under a held pad it plays as row 2 (§2.10)
    }
    /// GATE TAB §2.4: before part `bus` of lane `lane` sends a note-on at `t`, every PLAIN note it still holds ends at `t` (a chord sibling struck at `t` itself is not touched).
    private func euclideousEndPartHolds(bus: Int, lane: Int, at t: Int64, out: MIDIEmitter?) {
        let tag = Int8(lane), b = UInt8(bus)
        for i in voices.indices where voices[i].active && voices[i].endsOnNext && voices[i].euclideousLane == tag && voices[i].bus == b
            && voices[i].onSample < t && voices[i].offSample > t {
            closeVoice(i, atSample: t, out: out)
        }
    }
    /// GATE TAB (Paul 2026-12-09, review): a PART that can no longer strike (its row switched off — its own toggle or the header master — or, for the riff, a MONO riff of rests only)
    /// ends its NEXT holds at `t`: with no next note of that part coming, the hold would otherwise ring until the transport stops. Finite notes end on their own.
    private func euclideousEndPartNextHolds(bus: Int, lane: Int, at t: Int64, out: MIDIEmitter?) {
        let tag = Int8(lane), b = UInt8(bus)
        for i in voices.indices where voices[i].active && voices[i].endsOnNext && voices[i].euclideousLane == tag && voices[i].bus == b && voices[i].offSample == .max { closeVoice(i, atSample: t, out: out) }
    }
    /// GATE TAB: every NEXT hold (an endless plain note) of lane `lane` ends at `t` — for a lane that stops striking (lane mute, disabled, mode change), so nothing waits for a next note that never comes.
    private func euclideousEndNextHolds(lane: Int, at t: Int64, out: MIDIEmitter?) {
        let tag = Int8(lane)
        for i in voices.indices where voices[i].active && voices[i].endsOnNext && voices[i].euclideousLane == tag && voices[i].offSample == .max { closeVoice(i, atSample: t, out: out) }
    }
    /// VELOCITY TAB V2 §2.1/§2.2: the hit in flight's STEP length (the lane's own `sub`, beats) and HIT ordinal (pattern hits since the lane's walk origin,
    /// like the riff) — set per tick before any walk velocity is read (plain values, no state carried between ticks). `velHitLanes`: lanes with a HIT walk.
    private var velWalkStepBeats: Double = 0.25
    private var velWalkHitOrd: Int64 = 0
    /// RESETS IN DRUM MODE D2 (Paul 2026-12-11): a DRUM lane's walk rows follow their own chain — the DRUM row's HIT ordinal counts from the RHYTHM origin
    /// (`velWalkHitOrd` stays the KIT row's, from the KIT origin), and each lane's row origins (beats) are set on its tick before any walk is read. Fixed-size values.
    private var velWalkHitOrdRhythm: Int64 = 0
    private var drumRepeatHitOrdRhythm = [Int64](repeating: 0, count: 4)
    private var walkOriginRhythmBeat = SIMD4<Double>(repeating: 0)
    private var walkOriginKitBeat = SIMD4<Double>(repeating: 0)
    /// GATE TAB (review 2026-12-09): each lane's last struck hit's HIT ordinal — DRUM REPEAT replays that hit, so its strikes read the gate walk there (not the previous lane's values).
    private var drumRepeatHitOrd = [Int64](repeating: 0, count: 4)
    private var velHitLanes: UInt8 = 0
    /// Part `i`'s velocity at a walk level. MIN at OFF (GATE ABS | REL AND OFF §2.2): rows 2…4 are a third, two thirds and all of MAX; row 1 is withheld by `partOff`, and what still plays there (a fill, LAND, a
    /// held pad) plays as row 2 (§2.10). Also notes the row, so `partOff` asks the very column that was read.
    @inline(__always) private func partVelocity(_ i: Int, rank: Int, level: Int, accent: Int, flip: Bool) -> Int {
        guard (euclideousGate.velOffParts >> UInt8(i & 7)) & 1 != 0 else { return euclideousDrumVelocity(rank: rank, level: level, accent: accent, flip: flip) }
        let v = euclideousVelocityMinOff(rank: rank, accent: accent, flip: flip), bit = UInt8(1) << UInt8(i & 7)
        if v == 0 { velRowOneParts |= bit } else { velRowOneParts &= ~bit }
        return v > 0 ? v : euclideousVelocityMinOff(rank: 2, accent: accent, flip: false)
    }
    private var velRowOneParts: UInt8 = 0
    /// GATE ABS | REL AND OFF §2.8: is lane `x`'s part at OFF at `beat` — its gate row 1 with SHORT at OFF, or its velocity row 1 with MIN at OFF? (Fills, LAND and previews are the caller's: §2.10.)
    private func partOff(lane x: Int, second: Bool, beat: Double, beatsPerBar bpb: Double, allChain: [UInt8], gateGrid: SIMD8<UInt8>, velocityGrid: SIMD8<UInt8>) -> Bool {
        guard x >= 0, x < 4 else { return false }
        let i = x * 2 + (second ? 1 : 0)
        if partHasMode(i), euclideousGate.modeShort[i] <= 0 {
            let g = euclideousGateLevel(lane: x, second: second, beat: beat, beatsPerBar: bpb, allChain: allChain, grid: gateGrid)
            if euclideousGateModeLength(euclideousGate.modeRaw[i] == 1 ? .abs : .rel, level: g, flip: euclideousGate.flip[i], short: 0, long: 1) <= 0 { return true }
        }
        guard (euclideousGate.velOffParts >> UInt8(i)) & 1 != 0 else { return false }
        if euclideousKit.kitOn(x) { _ = euclideousDrumWalkVels(lane: x, beat: beat, beatsPerBar: bpb, allChain: allChain, grid: velocityGrid) }
        else { _ = euclideousMelWalkScaled(lane: x, notes: second, mix: 127, beat: beat, beatsPerBar: bpb, allChain: allChain, grid: velocityGrid) }
        return (velRowOneParts >> UInt8(i)) & 1 != 0
    }
    @inline(__always) private func partCanBeOff(_ i: Int) -> Bool { (euclideousGate.velOffParts >> UInt8(i & 7)) & 1 != 0 || partHasMode(i) && euclideousGate.modeShort[i & 7] <= 0 }
    /// §2.8: an OFF step of an AS SAVED part ends, when its note would have started, the part's notes that note would have ended (rule §2.4 of the GATE TAB). An ABS or REL part's own notes never carry that rule.
    private func endHoldsForOff(part i: Int, lane: Int, at t: Int64, windowEnd: Int64, out: MIDIEmitter?) {
        for v in voices.indices where voices[v].active && voices[v].endsOnNext && Int(voices[v].euclideousLane) == lane && Int(voices[v].bus) == i && voices[v].onSample < t && voices[v].offSample > t {
            if t <= windowEnd { closeVoice(v, atSample: t, out: out) } else { voices[v].offSample = t }   // (a FEEL / NUDGE can put the moment in a later window)
        }
    }
    /// §2.11, lock-free like `drumLiveGate`: each part's last note's length in its mode's unit — kind (1 ms, 2 %, 3 LET RING) << 24 | value; 0 on an AS SAVED part — and the parts whose last due note was withheld by OFF.
    private(set) var liveModeLength = SIMD8<UInt32>(repeating: 0)
    private(set) var liveOffParts: UInt8 = 0
    private func publishPart(_ i: Int, off: Bool, kind: UInt32 = 0, value: Double = 0) {
        let bit = UInt8(1) << UInt8(i & 7)
        if off { liveOffParts |= bit; return }
        liveOffParts &= ~bit; liveModeLength[i & 7] = kind == 0 ? 0 : kind << 24 | UInt32(max(0, min(16_000_000, value.rounded())))
    }
    /// VELOCITY GRID §2.1–§2.3 MELODIC: lane `x`'s RIFF (notes false) or STACK walk velocity at musical `beat` × the part's `mix` (MIX VEL, or an
    /// ALT VEL) ÷ 127 — DRUM VELOCITY TAB 2.4's chain. An inactive walk (DRUM lane, or flat 127) returns `mix` unchanged (byte-identical).
    @inline(__always) private func euclideousMelWalkScaled(lane x: Int, notes: Bool, mix: Int, beat: Double, beatsPerBar: Double, allChain: [UInt8], grid: SIMD8<UInt8>) -> Int {
        let i = x * 2 + (notes ? 1 : 0)
        guard x >= 0, x < 4, euclideousMelVel.active[i] else { return mix }
        let v = partVelocity(i, rank: euclideousMelWalkRank(i, beat: beat, beatsPerBar: beatsPerBar, allChain: allChain, grid: grid), level: euclideousMelVel.level[i], accent: euclideousMelVel.accent[i], flip: euclideousMelVel.flip[i])
        return euclideousDrumMixScaled(v, mix: mix)
    }
    /// The velocity grid's level (1…4; 0 = no such column) under MELODIC part `i`'s walk at `beat`: the read `euclideousMelWalkScaled` makes, lifted out so that a CC slot reads the very column the note does (CC PARTS §3.1).
    @inline(__always) private func euclideousMelWalkRank(_ i: Int, beat: Double, beatsPerBar: Double, allChain: [UInt8], grid: SIMD8<UInt8>) -> Int {
        let anchor = euclideousAllAnchor(beat: beat, barBeats: beatsPerBar, chain: allChain, start: sceneStartNow)
        let pos16 = max(0, beat - anchor) * 4
        let k = euclideousVelWalkOrdinal(every: euclideousMelVel.every[i], positionSixteenths: pos16, beatsPerBar: beatsPerBar, stepSixteenths: velWalkStepBeats * 4, hitOrdinal: velWalkHitOrd)   // VELOCITY TAB V2 §2
        let c = euclideousVelWalkColumn(ordinal: k, direction: euclideousMelVel.dir[i], length: max(1, min(8, euclideousMelVel.len[i])),
                                        shift: euclideousMelVel.shift[i], stride: max(1, euclideousMelVel.stride[i]))
        return (c >= 0 && c < 8) ? Int(grid[c]) : 0
    }
    /// DRUM VELOCITY TAB §2.6: each DRUM lane's last SENT note-on velocity, after the whole chain — byte (lane·2 + 0 DRUM / 1 KIT), 0 = none yet.
    /// A plain fixed-size live word (invariant 1's sanctioned side channel, the `emitterIndexLive` pattern): written on the render thread
    /// in `emitOneOutput`, read by the 30 Hz poll. `drumLiveKitNotes` = each lane's last KIT note (byte per lane, 0xFF = none yet).
    private(set) var drumLiveVel: UInt64 = 0
    private(set) var drumLiveKitNotes: UInt32 = 0xFFFF_FFFF
    /// VELOCITY GRID §3.2 (2026-12-08): every lane's last SENT note per part — byte (lane·2 + 0 RIFF/DRUM, 1 STACK/KIT), 0xFF = none yet. `drumLiveVel`
    /// now publishes MELODIC lanes too (the RIFF and STACK blocks of the MELODIC VELOCITY tab read both words).
    private(set) var liveNotes: UInt64 = ~0
    /// KIT HOLD EVERY HIT (Paul 2026-12-11): per part (byte lane·2 + part) a wrapping count of its strikes, read with `liveNotes` by the 30 Hz poll so the
    /// KIT card's selectors flash on every strike (a repeat of the same note included). Never reset: a reset could hide the next strike from the poll.
    private(set) var liveStrikeSeq: UInt64 = 0
    private var liveKitMask: UInt8 = 0   // which lanes were DRUM last window — a lane that changes mode starts its strips over
    /// DRUM VELOCITY TAB §2.6 (adversarial review 2026-12-08): a transport edge or a session/preset load starts the strips over ("–", kit drum 1).
    private func resetDrumLive() { liveModeLength = SIMD8(repeating: 0); liveOffParts = 0; drumLiveGate = 0; drumLiveVel = 0; drumLiveKitNotes = 0xFFFF_FFFF; liveNotes = ~0 }
    /// DRUM VELOCITY TAB §2.1/§2.2: lane `x`'s DRUM and KIT walk velocities (before MIX VEL) at musical `beat` — the ONE engine reader, used by the
    /// lane's own drum block and by an ANSWER TRADE landing on a DRUM lane, so both play the same column.
    /// VELOCITY GRID §1.2/§2.1: both walks are their own baked fields, and the rank at a column is the session velocity `grid`'s level (1…8) —
    /// a DRUM lane no longer reads the riff at all.
    @inline(__always) private func euclideousDrumWalkVels(lane x: Int, beat: Double, beatsPerBar: Double, allChain: [UInt8], grid: SIMD8<UInt8>) -> (drum: Int, kit: Int) {
        let xi = max(0, min(3, x)), r = euclideousDrumWalkRanks(lane: x, beat: beat, beatsPerBar: beatsPerBar, allChain: allChain, grid: grid)
        let d = partVelocity(xi * 2, rank: r.drum, level: euclideousKit.drumVelLevelOf(x), accent: euclideousKit.drumVelAccentOf(x), flip: euclideousKit.drumRiffFlipOf(x))
        let k = partVelocity(xi * 2 + 1, rank: r.kit, level: euclideousKit.kitVelLevelOf(x), accent: euclideousKit.kitVelAccentOf(x), flip: euclideousKit.kitFlipOf(x))
        return (d, k)
    }
    /// The velocity grid's levels (1…4; 0 = no such column) under lane `x`'s DRUM and KIT walks at `beat`: the read `euclideousDrumWalkVels` makes, lifted out so that a CC slot reads the very columns the notes do (CC PARTS §3.1).
    @inline(__always) private func euclideousDrumWalkRanks(lane x: Int, beat: Double, beatsPerBar: Double, allChain: [UInt8], grid: SIMD8<UInt8>) -> (drum: Int, kit: Int) {
        let all = euclideousAllAnchor(beat: beat, barBeats: beatsPerBar, chain: allChain, start: sceneStartNow)
        // RESETS IN DRUM MODE D2: each row anchors on the later of the ALL reset and its own chain's origin (DRUM → RHYTHM, KIT → KIT)
        let xi = max(0, min(3, x))
        let pos16 = max(0, beat - max(all, walkOriginRhythmBeat[xi])) * 4   // sixteenths since the DRUM row's anchor
        let pos16K = max(0, beat - max(all, walkOriginKitBeat[xi])) * 4      // … and the KIT row's
        let step16 = velWalkStepBeats * 4   // VELOCITY TAB V2 §2: STEP and HIT read the hit in flight's step and ordinal
        let dK = euclideousVelWalkOrdinal(every: euclideousKit.drumRiffEveryOf(x), positionSixteenths: pos16, beatsPerBar: beatsPerBar, stepSixteenths: step16, hitOrdinal: velWalkHitOrdRhythm)
        let dCol = euclideousVelWalkColumn(ordinal: dK, direction: euclideousKit.drumDirOf(x), length: euclideousKit.drumLenOf(x),
                                           shift: max(0, min(7, euclideousKit.drumRiffShiftOf(x))), stride: euclideousKit.drumRiffStrideOf(x))
        let dRank = (dCol >= 0 && dCol < 8) ? Int(grid[dCol]) : 0
        let kK = euclideousVelWalkOrdinal(every: euclideousKit.kitEveryOf(x), positionSixteenths: pos16K, beatsPerBar: beatsPerBar, stepSixteenths: step16, hitOrdinal: velWalkHitOrd)
        let kCol = euclideousVelWalkColumn(ordinal: kK, direction: euclideousKit.kitDirOf(x), length: euclideousKit.kitLenOf(x),
                                           shift: euclideousKit.kitShiftOf(x), stride: euclideousKit.kitStrideOf(x))
        let kRank = (kCol >= 0 && kCol < 8) ? Int(grid[kCol]) : 0
        return (dRank, kRank)
    }
    /// CC PARTS §3.1: the level (1…4, after FLIP) that lane `x`'s part gets from its velocity (`gate` false) or its gate walk at `beat`, read through the notes' own readers on the hit in flight's step and counts.
    private func ccWalkLevel(lane x: Int, second: Bool, gate: Bool, beat: Double, beatsPerBar bpb: Double, allChain: [UInt8], velocityGrid: SIMD8<UInt8>, gateGrid: SIMD8<UInt8>) -> Int {
        guard x >= 0, x < 4 else { return 1 }
        let i = x * 2 + (second ? 1 : 0)
        if gate { return euclideousCCLevel(gridLevel: euclideousGateLevel(lane: x, second: second, beat: beat, beatsPerBar: bpb, allChain: allChain, grid: gateGrid), flip: euclideousGate.flip[i]) }
        if euclideousKit.kitOn(x) {
            let r = euclideousDrumWalkRanks(lane: x, beat: beat, beatsPerBar: bpb, allChain: allChain, grid: velocityGrid)
            return euclideousCCLevel(gridLevel: second ? r.kit : r.drum, flip: second ? euclideousKit.kitFlipOf(x) : euclideousKit.drumRiffFlipOf(x))
        }
        return euclideousCCLevel(gridLevel: euclideousMelWalkRank(i, beat: beat, beatsPerBar: bpb, allChain: allChain, grid: velocityGrid), flip: euclideousMelVel.flip[i])
    }
    // EMITTER CC — CC SLOTS (2026-11-12): FOUR outputs × THREE slots = 12 CCs. Each SLOT follows its DRIVER lane's Euclid
    // hits + riff (§3), whatever the lane's routing / PLAY / mute. All OFF ⇒ `emitterCCAny` false ⇒ the whole CC path is skipped
    // (byte-identical). The ramp is a sanctioned accumulator (CLAUDE.md invariant 2): per-SLOT segment + last-sent state, FIXED-SIZE
    // (12-element arrays allocated ONCE, mutated in place — no render alloc), reset at a transport edge / scene flush / reset. The
    // state is indexed by SLOT k = output×ccSlotsPer + slot; the wire (cable / channel / `ccValueLive`) uses the output o = k / ccSlotsPer.
    private static let ccSlotsPer = EmitterCCSet.slotsPerEmitter   // 4 (CC SLOTS, widened 2026-11-13)
    private static let ccSlots = EmitterCCSet.count                // 16 — fits the UInt16 masks exactly
    private static let ccOutputs = ccSlots / ccSlotsPer            // 4 — outputs A…D (= busChannels.count)
    private var emitterCCs = EmitterCCSnap()
    private var emitterCCAny = false
    private var ccSegFrom = [Float](repeating: 0, count: ccSlots)        // the hold value before the ramp (and the value at/after a STEP hit)
    private var ccSegTo = [Float](repeating: 0, count: ccSlots)          // the value the ramp arrives at
    private var ccSegHold = [Float](repeating: 0, count: ccSlots)        // the value held after the ramp
    private var ccSegFromSample = [Int64](repeating: Int64.max, count: ccSlots)   // when the ramp begins
    private var ccSegToSample = [Int64](repeating: Int64.max, count: ccSlots)     // when it arrives
    private var ccLastSentVal = [Int32](repeating: -1, count: ccSlots)       // last integer value sent on the slot (−1 = none)
    private var ccLastSentSample = [Int64](repeating: Int64.min, count: ccSlots)  // the sample of the last CC considered (rate-limit clock + the ramp walk's start)
    private var ccLastHitSample = [Int64](repeating: Int64.min, count: ccSlots)   // the sample of the latest hit taken on the slot (its one driver's hits arrive in order)
    // The latest hit's INPUTS per slot, and the config the running segment was built under: a setting change re-plans the segment from these at once (the ring on the page and the synth follow a slider immediately), not at the next hit.
    private var ccSegCfg = EmitterCCSnap()
    private var ccSegCurve = [Int32](repeating: 1, count: ccSlots)           // the ramp's curve: 0 LIN, 1 EXP
    private var ccRecValid: UInt16 = 0
    /// What a hit's value is made of: the riff rank, the riff ordinal and hits per pass (PING-PONG / CLIMB). `count` / `routed` are retired (CC SLOTS: HITS is HIGH on every hit) — kept at 1/1 for the shared `value(…)`.
    private struct CCHitIn { var rank = 0, passHits = 1, count = 1, routed = 1; var ord: Int64 = 0
        var velLevel = 0, gateLevel = 0 }   // CC PARTS §3.1: the levels (1…4 after FLIP) the part's two walks give the hit; both kept, so a VALUE tap is followed at once. 0 on a slot of the old order.
    /// `part` (CC PARTS): the hit was taken as a new-order slot's part hit, on a DRUM lane (`drum`) or not; false = the built hit of a slot that stores neither field.
    private struct CCRec { var sample: Int64 = 0, gap: Int64 = 1; var spanLo = 1, spanHi = 8; var cur = CCHitIn(), next = CCHitIn(); var part = false, drum = false }
    private var ccRec = [CCRec](repeating: CCRec(), count: ccSlots)     // fixed 12 elements, mutated in place: no render-time allocation
    private var ccArmedMask: UInt16 = 0     // bit k = a hit has fired on slot k since it went on / unmuted (turning on sends nothing until the next hit)
    private var ccMuteSentMask: UInt16 = 0  // bit k = LOW already sent while the output is muted (sent once, amendment 1)
    private var ccPrevOnMask: UInt16 = 0    // bit k = slot k's CC was on last window (to spot the off→on edge)
    private var ccPendingReset: UInt16 = 0  // bit k = slot k's CC was just switched OFF with a value standing — park it at its LOW ONCE so the synth isn't left stuck at the last value (amendment 1)
    private var ccLaneRoutes = SIMD4<UInt8>(repeating: 0)            // per lane: the outputs (bits 0…3 = A…D) its riff and notes parts are routed to — the only per-lane fact the DRIVER (§2.1) reads
    private(set) var ccValueLive: UInt32 = 0xFFFF_FFFF   // one byte per OUTPUT = the current CC value last sent on it (0xFF = none yet), for the UI trace (polled at 30 Hz)
    // CC RESTORE (Paul 2026-11-25): the last value an INCOMING controller was forwarded at, per output × CC number (−1 = none seen). Fed by the Kernel's controller-forward (the pre-slot wire value), NOT the slot's own emission; read ONLY when a slot is disabled, to restore the controller to how it sounded before the slot drove it (else its LOW). Fixed-size, written on the render thread; persists for the life of the Router instance (a real downstream value) — deliberately NOT cleared by transport edges / scene flush / reset, so a controller set once still restores.
    private var ccWitnessed = [Int16](repeating: -1, count: ccOutputs * 128)
    // CC PARTS (Docs/ferry-cc-parts.md) §4. A slot that stores a part or a walk value is a NEW-ORDER slot: its hit is taken where its PART is due, at the time the part's note sounds (FEEL and NUDGE in, a deferred note's
    // CC deferred with it), and its CC is put ahead of the notes of that sample on its output by `ccStage`. `ccFirstAny` false (no such slot on: every session saved before the ferry) ⇒ none of it is reached.
    private var ccFirstAny = false
    private(set) var ccFirstLanes: UInt8 = 0     // the lanes that drive a new-order slot this window: only their ticks ask anything (readable: its test)
    private let ccStage = CCFirstStage()
    /// A new-order hit whose note FEEL / NUDGE put in a later window: taken when that window comes, as the note is (`drainEchoTails`). Fixed 64 (sixteen slots, and more than one hit of each can wait where the buffer is long), mutated in place.
    private struct CCPending { var active = false; var k = 0; var beat = 0.0; var gapBeats = 0.0; var spanLo = 1, spanHi = 8; var cur = CCHitIn(), next = CCHitIn(); var drum = false; var gateBeat = 0.0 }
    private var ccPending = [CCPending](repeating: CCPending(), count: 64)
    private var ccPendingAny = false
    /// §5: the page's last HIGH / LOW drag while stopped (`Kernel.setEuclideousCCPreview`), the word last seen, the value waiting for its 10 ms, and when the last one went out.
    private var ccPreviewSeen: UInt32 = 0
    private var ccPreviewWaiting: UInt32 = 0
    private var ccPreviewLastSample: Int64 = Int64.min
    private func resetEmitterCC() {
        for i in 0..<Self.ccSlots {
            ccSegFrom[i] = 0; ccSegTo[i] = 0; ccSegHold[i] = 0; ccSegFromSample[i] = Int64.max; ccSegToSample[i] = Int64.max
            ccLastSentVal[i] = -1; ccLastSentSample[i] = Int64.min; ccLastHitSample[i] = Int64.min; ccSegCurve[i] = 1
        }
        ccArmedMask = 0; ccMuteSentMask = 0; ccValueLive = 0xFFFF_FFFF; ccRecValid = 0; ccPendingReset = 0
        if ccPendingAny { for i in ccPending.indices { ccPending[i].active = false }; ccPendingAny = false }
    }
    private func resetEmitterRatchetOrigin() { emitterCounter.reset(); emitterIndexLive = emitterCounter.indexPacked; laneRatchetCounter.reset(); laneRatchetIndexLive = ~0; laneRatchetStateLive = SIMD4<UInt64>(repeating: ~0); laneRatchValid = false; resetEmitterCC() }
    /// DRUM RATCH ON THE LANES §3.9: the pending strikes of one lane ratchet (tagged 8 + slot, where an output's are tagged 0…3), dropped. Their sounding strikes end at their own offs.
    private func dropLaneRatchetTails(slot: Int) { let t = Int8(8 + slot); for i in echoTails.indices where echoTails[i].active && echoTails[i].emitterOut == t { echoTails[i].active = false } }

    // MARK: - EMITTER CC (CC SLOTS) — per-SLOT value, ramp and rate-limited emission. The state index is the SLOT k = output×ccSlotsPer + slot; the wire (cable / channel / `ccValueLive`) uses the output o = k / ccSlotsPer.
    /// One message per 1/96 note (a 96th note = 1/24 beat), in samples; ≥ 1. (An internal flood cap, not a user setting.)
    @inline(__always) private func ccRateLimitSamples(_ beatsPerSample: Double) -> Int64 { max(1, Int64(((1.0 / 24.0) / max(1e-12, beatsPerSample)).rounded())) }
    /// Slot k's segment value at `sample`: the hit's value held, the ramp (LIN or EXP) to the target, then the target held.
    @inline(__always) private func ccSegValue(_ k: Int, _ sample: Int64) -> Float {
        if sample < ccSegFromSample[k] { return ccSegFrom[k] }
        if sample >= ccSegToSample[k] { return ccSegHold[k] }
        let span = ccSegToSample[k] - ccSegFromSample[k]
        guard span > 0 else { return ccSegHold[k] }
        let f = Double(sample - ccSegFromSample[k]) / Double(span)
        return ccSegFrom[k] + (ccSegTo[k] - ccSegFrom[k]) * Float(emitterCCShape(f, curve: ccSegCurve[k] == 0 ? .lin : .exp))
    }
    /// Send slot k's CC `cc` value `v` on its OUTPUT `o`'s own cable (o+1) and the ALL cable (0), each on the output's channel.
    @inline(__always) private func ccSend(_ k: Int, output o: Int, cc: Int, value v: Int, atSample s: Int64, out: MIDIEmitter?) {
        let vv = max(0, min(127, v)), ch = (busChannels[o] &- 1) & 15
        ccLastSentVal[k] = Int32(vv); ccLastSentSample[k] = s
        ccValueLive = (ccValueLive & ~(UInt32(0xFF) << UInt32(8 * o))) | (UInt32(vv) << UInt32(8 * o))   // publish the output's live value for the UI trace
        guard let out = out else { return }
        emitModCCWire(cable: UInt8(o + 1), ch: ch, cc: cc, value: vv, atSample: s, out: out, force: false)
        emitModCCWire(cable: 0, ch: ch, cc: cc, value: vv, atSample: s, out: out, force: false)
    }
    /// CC PARTS §3: what a recorded hit sends under `cfg`. A slot of the old order (or a hit taken as one): the built `value`, untouched. A new-order slot's part hit: the kind its settings name now, on the hit's own inputs.
    @inline(__always) private func ccValue(_ cfg: EmitterCCCfg, _ h: CCHitIn, span: EmitterCCRiffSpan, part: Bool, drum: Bool) -> Int? {
        guard part, cfg.newOrder else { return cfg.value(rank: h.rank, ordinal: h.ord, span: span, passHits: h.passHits, count: h.count, routed: h.routed) }
        let kind = euclideousCCValueKind(mode: cfg.valueMode, walk: cfg.walkValue, second: cfg.second, drum: drum)
        return cfg.value(kind: kind, EmitterCCPartIn(rank: h.rank, level: kind == .vel ? h.velLevel : (kind == .gate ? h.gateLevel : 0), passHits: h.passHits, ordinal: h.ord), span: span)
    }
    @inline(__always) private func ccTo(_ cfg: EmitterCCCfg, part: Bool, drum: Bool) -> EmitterCCTo {
        guard part, cfg.newOrder else { return cfg.effectiveTo }
        return cfg.effectiveTo(kind: euclideousCCValueKind(mode: cfg.valueMode, walk: cfg.walkValue, second: cfg.second, drum: drum))
    }
    /// CC RESTORE (Paul 2026-11-25): record an incoming controller's value as it was forwarded to an output (called by the Kernel's controller-forward, render thread). Lets a disabled CC slot restore the controller to its pre-slot value. cc 0…119 only (120/123 are mode messages, not continuous values a slot drives); value clamped.
    @inline(__always) func euclideousWitnessCC(output o: Int, cc: Int, value v: Int) {
        guard o >= 0, o < Self.ccOutputs, cc >= 0, cc < 128 else { return }
        ccWitnessed[o * 128 + cc] = Int16(max(0, min(127, v)))
    }
    /// Walk slot k's segment from the last-considered sample up to `toSample` (exclusive) at the rate limit, emitting a CC each time the integer value changes.
    private func ccWalk(_ k: Int, output o: Int, cc: Int, toSample: Int64, windowStart: Int64, rateSamples: Int64, out: MIDIEmitter?) {
        var s = max(ccLastSentSample[k] &+ rateSamples, windowStart)
        var guardN = 0
        while s < toSample && guardN < 512 {
            guardN &+= 1
            let v = Int(ccSegValue(k, s).rounded())
            if Int32(v) != ccLastSentVal[k] { ccSend(k, output: o, cc: cc, value: v, atSample: s, out: out) } else { ccLastSentSample[k] = s }   // keep the rate-limit clock moving even when the value held
            s &+= rateSamples
        }
    }
    /// A hit of slot k's DRIVER lane (§3): emit the ramp up to the hit, jump to the hit value, plan the shape. A RIFF rest (no rank) sends nothing and plans nothing — the current shape continues. `cur`/`next` are the driver's own hit and its next hit.
    /// `part` (CC PARTS): a new-order slot's part hit — its value by `ccValue`, sent ahead of the notes of its sample (§4.1). Everything else is the built hit.
    private func ccOnHit(_ k: Int, output o: Int, cfg: EmitterCCCfg, hitSample s: Int64, cur: CCHitIn, next: CCHitIn, span: EmitterCCRiffSpan, nextGapBeats: Double, beatsPerSample: Double, windowStart: Int64, out: MIDIEmitter?,
                         part: Bool = false, drum: Bool = false) {
        let bit = UInt16(1) << UInt16(k)
        if gateOn, !gateHears(o, beat: gateCCBeat, at: s, before: gateLineSample) { return }   // EMITTER TOGGLES §2.5
        guard !ccOutputFullyMuted(o) else { return }   // §3.6 / amendment 1: a fully-muted output sends only its LOW, once (the ramp pass does it) — not the hits
        guard s >= ccLastHitSample[k] else { return }
        guard let v = ccValue(cfg, cur, span: span, part: part, drum: drum) else { return }   // a RIFF rest: no new value
        ccLastHitSample[k] = s
        let rate = ccRateLimitSamples(beatsPerSample)
        if part { ccStage.beginGroup() }   // CC PARTS §4.1: what this hit sends (the end of the shape before it, then its value) goes ahead of the notes of its sample, together
        if ccArmedMask & bit != 0 { ccWalk(k, output: o, cc: cfg.ccNumber, toSample: s, windowStart: windowStart, rateSamples: rate, out: out) }   // the shape since the last emission, up to this hit
        let jump = Int32(v) != ccLastSentVal[k]
        if jump { ccSend(k, output: o, cc: cfg.ccNumber, value: v, atSample: s, out: out) } else { ccLastSentSample[k] = s }   // the hit's jump (on a change)
        if part { ccStage.endGroup(sample: s, cable: UInt8(o + 1), channel: (busChannels[o] &- 1) & 15) }
        ccRec[k] = CCRec(sample: s, gap: max(Int64(1), Int64((nextGapBeats / max(1e-12, beatsPerSample)).rounded())), spanLo: span.lo, spanHi: span.hi, cur: cur, next: next, part: part, drum: drum)
        ccRecValid |= bit
        ccBuildSegment(k, cfg: cfg)
        ccArmedMask |= bit; ccMuteSentMask &= ~bit
    }
    /// Plan slot k's shape from the latest hit's recorded inputs under `cfg` (amendment 1): jump to the hit value (already sent), HOLD it for `hold` % of the gap, RAMP to the target over the effective ramp, then sit at the target until the next hit. The
    /// target is LOW (REST) or the next hit's predicted value (NEXT). Called at the hit, and again at the top of a window when a setting changed, so the running shape follows the new setting at once.
    private func ccBuildSegment(_ k: Int, cfg: EmitterCCCfg) {
        ccSegCfg[k] = cfg
        let r = ccRec[k]
        let span = EmitterCCRiffSpan(lo: r.spanLo, hi: r.spanHi)
        guard let v = ccValue(cfg, r.cur, span: span, part: r.part, drum: r.drum) else { return }
        let s = r.sample, gap = Double(r.gap)
        let holdEnd = s &+ Int64(gap * Double(cfg.hold) / 100.0)
        let rampEnd = holdEnd &+ Int64(gap * Double(cfg.effectiveRamp) / 100.0)
        let target: Float
        if cfg.hold >= 100 { target = Float(v) }   // HOLD 100 % = steps: the hit's value stays until a new value arrives (through a RIFF rest, whose hit brings none)
        else if ccTo(cfg, part: r.part, drum: r.drum) == .rest { target = Float(cfg.low) }   // §4.4: HITS reads TO as REST (the TO control is hidden there); every other mode reads the stored TO
        else { target = Float(ccValue(cfg, r.next, span: span, part: r.part, drum: r.drum) ?? v) }
        ccSegFromSample[k] = holdEnd; ccSegToSample[k] = rampEnd; ccSegFrom[k] = Float(v); ccSegTo[k] = target; ccSegHold[k] = target
        ccSegCurve[k] = cfg.curve == .lin ? 0 : 1
    }
    /// CC PARTS §4.2: a part hit whose note sounds at musical `beat` (FEEL and NUDGE in). In this window: taken now, at the note's own sample. Past its end (the note is deferred to the echo ring): kept, and taken by
    /// `ccDrainPending` in the window the note fires in.
    private func ccPartHit(_ k: Int, output o: Int, cfg: EmitterCCCfg, beat: Double, shifted: Bool, cur: CCHitIn, next: CCHitIn, span: EmitterCCRiffSpan, gapBeats: Double, drum: Bool,
                           beatPos: Double, beatsPerSample: Double, windowStart: Int64, windowEnd: Int64, S: Double, a: Double, out: MIDIEmitter?) {
        let s = sampleOf(musical: beat, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a)
        if shifted, s >= windowEnd {
            for i in ccPending.indices where !ccPending[i].active {
                ccPending[i] = CCPending(active: true, k: k, beat: beat, gapBeats: gapBeats, spanLo: span.lo, spanHi: span.hi, cur: cur, next: next, drum: drum, gateBeat: gateCCBeat); ccPendingAny = true; return
            }
            return                                                                   // (sixty-four waiting already: this one is let go, and the slot takes its next hit)
        }
        ccOnHit(k, output: o, cfg: cfg, hitSample: s, cur: cur, next: next, span: span, nextGapBeats: gapBeats, beatsPerSample: beatsPerSample, windowStart: windowStart, out: out, part: true, drum: drum)
    }
    /// The deferred part hits whose note fires in this window (`lo`…`mEnd`, the echo drain's own half-open span), earliest first.
    private func ccDrainPending(lo: Double, mEnd: Double, beatPos: Double, beatsPerSample: Double, windowStart: Int64, S: Double, a: Double, out: MIDIEmitter?) {
        var left = false
        while true {
            var pick = -1
            for i in ccPending.indices where ccPending[i].active && ccPending[i].beat < mEnd && (pick < 0 || ccPending[i].beat < ccPending[pick].beat) { pick = i }
            guard pick >= 0 else { break }
            let e = ccPending[pick]; ccPending[pick].active = false
            guard e.beat >= lo - 1e-6, e.k >= 0, e.k < Self.ccSlots, emitterCCs[e.k].on, emitterCCs[e.k].newOrder else { continue }   // (one a window never reached, or whose slot was switched off or put back since: dropped)
            gateCCBeat = e.gateBeat
            ccOnHit(e.k, output: e.k / Self.ccSlotsPer, cfg: emitterCCs[e.k], hitSample: sampleOf(musical: e.beat, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a), cur: e.cur, next: e.next,
                    span: EmitterCCRiffSpan(lo: e.spanLo, hi: e.spanHi), nextGapBeats: e.gapBeats, beatsPerSample: beatsPerSample, windowStart: windowStart, out: out, part: true, drum: e.drum)
        }
        for i in ccPending.indices where ccPending[i].active { left = true }
        ccPendingAny = left
    }
    /// §3.6: is output `o` FULLY muted (every cell cleared — the MIX emitter mute / token)? A PARTIAL MUTE-tab pattern does NOT gate CC.
    @inline(__always) private func ccOutputFullyMuted(_ o: Int) -> Bool { euclideousOutputMuteAny && euclideousOutputMuteCells[o] == 0 }
    /// Once per window, after the lane loop: for each ON slot, either send its LOW once (its output is fully muted — amendment 1) or walk the ramp from the last emission to the window end. The LOW goes out no earlier than the last message sent.
    private func ccRampPass(windowStart: Int64, windowEnd: Int64, endBeat: Double, beatsPerSample: Double, out: MIDIEmitter?) {
        if ccPendingReset != 0 {   // a slot was just switched OFF with a value standing on the wire: restore the controller once so the synth isn't left stuck at the slot's last value.
            var kept: UInt16 = 0
            for k in 0..<Self.ccSlots where ccPendingReset & (UInt16(1) << UInt16(k)) != 0 {
                let o = k / Self.ccSlotsPer, cc = emitterCCs[k].ccNumber
                guard gateSendsCC(o, windowEnd: windowEnd) else { kept |= UInt16(1) << UInt16(k); continue }   // EMITTER TOGGLES §2.5: an output that is out sends none; this one waits until it is in
                // CC RESTORE (Paul 2026-11-25): restore the LAST value we forwarded IN for this cc on this output — how it sounded before the slot drove it — else the slot's LOW (amendment 1: LOW is the CC's resting value) when no incoming value was ever seen.
                let w = (cc >= 0 && cc < 128) ? ccWitnessed[o * 128 + cc] : -1
                let restore = w >= 0 ? Int(w) : emitterCCs[k].low, at = max(gateCCFrom(o, windowStart), ccLastSentSample[k])
                if gateIsPast(o, at) { kept |= UInt16(1) << UInt16(k); continue }
                ccSend(k, output: o, cc: cc, value: restore, atSample: at, out: out)
                let bit = UInt16(1) << UInt16(k); ccArmedMask &= ~bit; ccRecValid &= ~bit; ccMuteSentMask &= ~bit
            }
            ccPendingReset = kept
        }
        guard emitterCCAny else { return }
        let rate = ccRateLimitSamples(beatsPerSample)
        for k in 0..<Self.ccSlots where emitterCCs[k].on {
            let cfg = emitterCCs[k], o = k / Self.ccSlotsPer, bit = UInt16(1) << UInt16(k)
            guard gateSendsCC(o, windowEnd: windowEnd) else { continue }   // EMITTER TOGGLES §2.5: nothing at all from an output that is out, LOW included
            if ccOutputFullyMuted(o) {   // amendment 1: a full output mute parks each ON slot at its LOW once (its resting value — inverted LOW>HIGH still sends LOW), then nothing
                let at = max(gateCCFrom(o, windowStart), ccLastSentSample[k])
                if ccMuteSentMask & bit == 0, !gateIsPast(o, at) { ccSend(k, output: o, cc: cfg.ccNumber, value: cfg.low, atSample: at, out: out); ccMuteSentMask |= bit }
                continue
            }
            if ccMuteSentMask & bit != 0 { ccMuteSentMask &= ~bit; ccArmedMask &= ~bit }   // just un-muted: wait for the next hit (§3.6 "on unmute, resume at its next hit")
            if ccArmedMask & bit == 0 { continue }   // on but no hit yet → nothing
            ccWalk(k, output: o, cc: cfg.ccNumber, toSample: gateCCTo(o, windowEnd), windowStart: windowStart, rateSamples: rate, out: out)   // (a ramp stops at the line of an output going out, where it is)
        }
    }
    /// The reference lanes' rhythms for this window, captured by the clock pre-pass — [lane × 2 + segment] (segment 1 = the part of a lock-split window after the snap line). Built at init so no render-time allocation.
    private var laneClocks: [EuclideousLaneClock] = (0..<8).map { _ in EuclideousLaneClock() }
    private var laneClockSplit = [Bool](repeating: false, count: 4)
    private var laneClockSplitBeat = [Double](repeating: 0, count: 4)   // where a lane's window was split (a lock line, or an ANSWER phase boundary): ticks from it read slot 1
    private var laneClockPass = false             // true while the pre-pass runs: `runEuclidLine` captures its clock and returns before playing anything
    // RIFF SOURCE ferry (2026-11-22): each lane's captured riff clock (buf + chains + walk values + its resolved riffSourceLane) for a
    // reader to borrow its source's column via `euclideousRiffSourceColumn`. Filled in the SAME pre-pass as `laneClocks` (for lanes in
    // `riffSourceMask`), allocation-free. `euclideousRiffSrc[li]` = lane li's resolved riffSourceLane (−1 = own), built once per window.
    private var euclideousRiffClocks: [EuclideousLaneClock] = (0..<4).map { _ in EuclideousLaneClock() }
    private var euclideousRiffSrc = [Int](repeating: -1, count: 4)

    private var busChannels: [UInt8] = [1, 2, 3, 4]   // per-OUTPUT stamp channels (A–D, `FourfoldPorts`), refreshed each process
    /// CARD BACKS: which outputs (bits 0–3 = A–D) each PART's notes leave on — part p = 2 × lane + (notes ? 1 : 0). Refreshed from the snapshot each window; the default is each lane's own output.
    private var partOut = SIMD8<UInt8>(1, 1, 2, 2, 4, 4, 8, 8)
    private var heldColumns: UInt16 = 0   // §5b COLUMN-SUBSET LAP: held column keys (bit i = column i),
                                         // ephemeral (PERFORM only), refreshed each process. 0 = no lap.
    private var busEnabledMask: UInt8 = 0xFF   // delta §6a: enabled ports, refreshed each process
    private var prevBusEnabledMask: UInt8 = 0xFF   // edge: a bus going enabled→disabled closes its notes
    private var renderStart: Int64 = 0   // this render window's first sample — POCKET can't push a note before it
    // emitter role family: ALT / TURNS — turn-taking IN TIME. `altSequence` is the expanded turn order (each group
    // member, position order, repeated its COUNT/dwell). The turn advances once per ARTICULATION MOMENT (a new
    // onset SAMPLE), and ALL notes at the same moment route to the SAME holder. So a single fan-out cell whose notes
    // land at distinct times still ping-pongs per note, while independent cells that fire at the SAME instant hand
    // off in time (A this moment, B the next) instead of splitting simultaneously (user 2026-08-04). `altMomentIndex`
    // % len picks the holder. previewMode bypasses (no role context).
    private var altMask: UInt8 = 0
    private var masterMute = false
    // FERRY (2026-10-14 §3, "sequencer step length") — the host's REAL bar length in beats, set once per
    // render from `process()`'s new `beatsPerBar` parameter. Default 4.0 (common time) matches every
    // existing caller/test that doesn't pass it, including the whole pre-existing Euclideous test suite
    // (every one of which sets `stepRate = .r1_8`, making the OLD grid-derived `cyc` — 8 columns × 0.5
    // beats — coincidentally equal 4.0 too; confirmed by reading before relying on it, not assumed, so this
    // fix is byte-identical for the entire existing suite and only changes behaviour for a real host whose
    // time signature or grid stepRate diverges from that one coincidental combination).
    private var beatsPerBar: Double = 4.0
    // delta §6a metering feed (EVENT-driven, not beat-derived): per-emitter peak velocity + event count
    // accumulated on the render thread, read-and-cleared by the UI poll. UI owns the decay envelope.
    private var meterPeakVel = [UInt8](repeating: 0, count: 4)
    private var meterEvents = [UInt32](repeating: 0, count: 4)
    // item 4 VELOCITY MARKS: per emitter, a bounded buffer of recent note-on (velocity, source machineIndex)
    // since the last drain — the UI holds+fades each as a floating mark tinted by the source Machine. Fixed
    // scratch (no render alloc); fills to 8 per poll cycle then drops (drained ~4 Hz, so 8 is ample).
    // FLAT 4×8 (index bus*8+i). These render→main feeds MUST NOT be nested `[[…]]`: the render thread's nested-array
    // element write churns the INNER arrays' refcounts while the 4 Hz main-thread drain reads them → an ARC data race
    // → libmalloc free-block corruption (device crash 2026-08-10 in drainEmitterSounding). A FLAT value array has no
    // inner-array ARC, so the only residual race is a torn value read (benign — a stale meter mark). (see memory)
    private var markCount = [Int](repeating: 0, count: 4)
    private var withheldCount = [Int](repeating: 0, count: 4)
    private var soundCount = [Int](repeating: 0, count: 4)
    private var currentMachineIndex: Int16 = -1        // the emitting cell's machineIndex (for the SEAL comet feed) — CR-13a Int16
    private var curBox: SnapshotBox?                  // this render's box — so openVoice can read the sounding machine's DISPLAY hue to tag the reel (Paul 2026-08-19)
    private var currentCellIndex: Int = -1
    private var fBeatPos: Double = 0, fBeatsPerSample: Double = 0, fWindowStart: Int64 = 0   // this render's beat conversion (set in process)
    // RIFF DIRECTION = DRUNK (Paul 2026-09-28): the walk position persists per grid cell — same class as DEAL/ALT
    // above (a genuinely accumulated value; the codebase's architecture review, Docs/codebase-review-2026-08-16.md
    // finding A1, already flags this class as a known, disclosed limitation — not replay-exact across a mid-phrase
    // seek/loop — rather than a blessed exception; this is a deliberate third instance, not a free pass). Keyed on
    // `tick` (never `raw`, which resets at every SPAN boundary) so the walk is SPAN-oblivious by construction. Reset
    // on a fresh play, same trigger as DEAL/ALT, never on panic. Fixed storage → no render-path allocation.
    // EUCLIDEOUS RIFF ADVANCE (Paul 2026-10-06): each of Euclideous's 4 lines gets its OWN independent cursor into
    // the page's one shared riff pattern, advancing by exactly one step on that line's OWN hit (not on elapsed
    // time) — "each hit will progress riff by 1 step." Every direction needs ZERO new memory: the line's own
    // hit-ordinal (`ord`, already computed stateless in `runEuclidLine`) drives `riffStepAt` directly. DRUNK
    // (and the accumulated per-lane state it alone needed — `euclideousRiffDrunkPos`/`LastOrd`/
    // `LastSpanStart`) was REMOVED entire (Paul 2026-10-13 ferry, "Remove": "The DRUNK option") — scoped to
    // Euclideous's own walk only; the UNRELATED generic chain RIFF processor keeps its own separate
    // `riffDrunkPos`/`riffDrunkStep`/`riffDrunkPeek` above, fully untouched.
    // EUCLID MASK (Paul 2026-10-10 ferry, "Euclid mask, modes and settings") — the mask's own advancing
    // position is GENUINELY history-dependent, unlike the lane's own riff walk: §2.4's "STOP: the mask's
    // position holds where it is. PLAY continues from there" means the ordinal must count "sounding ticks
    // while the mask was ENABLED," which freezes across a stopped span rather than continuing to advance
    // in absolute tick-time the way `ord`/`hitsUpTo` do for the lane's own pattern — so this joins the SAME
    // disclosed DRUNK/DEAL/ALT accumulated-state class, not a pure derivation. Reset (to 0/.min/-1 as
    // appropriate) in the SAME `if wasPlaying != playing` block as every sibling array above/below.
    private var euclideousMaskOrd = [Int64](repeating: 0, count: 4)
    // OCT mode's UP/DOWN/ALT pattern: ALT alternates across successive CHANCE-passed OCT applications
    // specifically (a shift that never materializes due to a failed CHANCE roll doesn't consume a slot).
    private var euclideousMaskOctUp = [Bool](repeating: true, count: 4)
    // CLIMB's running rank-space transpose offset (pool units, same space as `melodyTranspose`) and
    // SWELL's running velocity offset — both accumulate once per CHANCE-passed masked note while that
    // mode is the lane's own active mode, WRAP/BOUNCE against their own boundary (CLIMB's is pool-size-
    // derived, re-evaluated fresh each time per the ratified reading; SWELL's is a fixed ±64).
    private var euclideousMaskClimbOffset = [Int](repeating: 0, count: 4)
    private var euclideousMaskSwellOffset = [Int](repeating: 0, count: 4)
    // REPEAT's own state: the last REAL note/velocity this lane struck (sentinel -1/0 = nothing yet,
    // closest structural precedent is `glideDrivenNote` below, though that one is scoped to GLIDE's own
    // ramp and not reusable directly), and how many more sounding steps the current repeat-hold has left
    // (0 = not currently repeating — the walk runs normally).
    private var euclideousLastSoundedNote = [Int8](repeating: -1, count: 4)
    private var euclideousLastSoundedVel = [UInt8](repeating: 0, count: 4)
    private var euclideousMaskRepeatRemaining = [Int](repeating: 0, count: 4)
    // LIT NOTES PLUS THE RIFF (Paul 2026-10-13, second same-day ferry) — REPEAT's own cache widened from
    // ONE note to the WHOLE merged pitch set (flat, 4 lanes × 9 slots — Engine rule 2's own ceiling), so a
    // repeat-hold on Euclideous's new additive model correctly replays every pitch that sounded on the last
    // genuine strike, not just one. `euclideousLastSoundedVel` above is REUSED as-is (a single shared
    // velocity already covers the whole set, per "every note in a hit shares the hit's velocity") — only
    // the note cache itself needed widening. `euclideousLastSoundedNote` (singular) is UNTOUCHED, still
    // read/written by `maskTransform`'s own `.repeatNote` case, which now serves ONLY the regular, non-
    // Euclideous EUCLID processor's legacy single-note-pick paths (Euclideous's own row never calls
    // `maskTransform` for `.repeatNote` anymore — see `runEuclidLine`'s new `isEuclideousRow` branch).
    private var euclideousLastSoundedNotes = [Int8](repeating: -1, count: 4 * 9)
    // RIFF/NOTES SPLIT (2026-10-13 ferry): the per-pitch velocity sibling to `euclideousLastSoundedNotes`
    // — Euclideous-exclusive, NOT the singular `euclideousLastSoundedVel` below (that one stays shared
    // with the legacy/non-Euclideous `maskTransform`'s own `.repeatNote` case). Left unreset on a
    // transport edge, same as `euclideousLastSoundedNotes` itself — both are safely gated by
    // `euclideousLastSoundedCount[i] = 0`, so nothing ever reads a stale slot.
    private var euclideousLastSoundedVels = [UInt8](repeating: 0, count: 4 * 9)
    // THE NINE PORTS: the per-pitch BUS sibling — a replayed set goes back out on the port each pitch first struck on (a riff pitch on the riff port, a lit note on the notes port), gated by `euclideousLastSoundedCount` like its siblings.
    private var euclideousLastSoundedBus = [Int16](repeating: -1, count: 4 * 9)   // a bus MASK (one bit, up to 128) — wider than Int8 on purpose
    // MIX TAB (2026-10-18): the per-pitch GATE sibling to `euclideousLastSoundedVels` — each cached pitch replays at its OWN layer's
    // gate (riff pitch = GATE, lit notes/TOP/TOP2 = the notes gate), gated by `euclideousLastSoundedCount[i]` like its siblings.
    private var euclideousLastSoundedGates = [Double](repeating: 0, count: 4 * 9)
    // PLAY AS ROWS (2026-11-11): the per-pitch pool RANK sibling, gated by `euclideousLastSoundedCount` like the others — so a mask REPEAT replay carries the ORIGINAL rank to the roll instead of 0 (every strike must name a rank; the notes layer's arpeggio surfaced this latent gap). Not in MIDI, so the golden / fingerprints are unchanged.
    private var euclideousLastSoundedRanks = [UInt8](repeating: 0, count: 4 * 9)
    /// TEST-ONLY seam (default false, one Bool read at the `runEuclidLine` call site, no allocation): the Euclideous row force-
    /// disables its EUCLID MASK (LISTEN ferry §1), which makes the mask-driven paths — CHORD extras, RATCHET, REPEAT — unreachable end to
    /// end. Tests set this to drive them so their per-pitch gate rules can actually be asserted.
    var euclideousMaskEnabledForTests = false
    private var euclideousLastSoundedCount = [Int](repeating: 0, count: 4)
    /// NOTES TAB (2026-10-19, §7.2/§8.3): the pitch the riff note of the last riff-playing hit is sounding as, per lane (−1 = none) — kept across tied rests so the notes layer never re-strikes the held riff pitch ON AN OUTPUT THE RIFF HOLDS IT
    /// ON (CARD BACKS: on the outputs only the notes are routed to, the notes' copy of that pitch still strikes). Render-state of the same class as the REPEAT cache above; reset on a play/stop edge and on `performReset`.
    private var euclideousHeldRiffPitch = [Int](repeating: -1, count: 4)
    // Scrub ferry (2026-11-16): this window's three holds (0 = none, 1…8), read once per window. Global (all four lanes).
    private var scrubRiffColNow = 0, scrubRiffRankNow = 0, scrubStackRankNow = 0
    // RIBBON SETTINGS §9 — the loop span (0 = none), read once per window, and the per-lane k-origin: the advOrd at a lane's first hit after the loop was set (§9.2), reset on a fresh loop / a transport edge / a loop ending. Minimal accumulated state (a sanctioned live-interaction exception, like the hold tables); cleared whenever the loop is none.
    private var loopLoNow = 0, loopHiNow = 0, loopWasActive = false
    private var euclideousLoopOrigin = [Int64](repeating: 0, count: 4)
    private var euclideousLoopOriginSet = [Bool](repeating: false, count: 4)
    // RIBBON SETTINGS §7 (RELEASE CONTINUE) — per-lane riff walk offset so the riff CONTINUES from the last column a hold/loop read when it ends (instead of SLIPping back). `euclideousRiffContinueHeldCol` is the column the hold/loop made the riff read on the PREVIOUS hit (−1 = it was not held), used to compute the offset at the release edge. Reset at a melody restart / transport edge / SLIP; inert under SLIP (the default). Stack CONTINUE (§7.3) is a deferred follow-up.
    private var euclideousRiffWalkOffset = [Int](repeating: 0, count: 4)
    private var euclideousRiffContinueHeldCol = [Int](repeating: -1, count: 4)
    // RIBBON SETTINGS (2026-11-16) §6.5-6.9 — TUTTI FIRING. A rank-carrying pre-pass (built after the clock pre-pass, before any lane plays) that
    // groups this window's included hits by MUSICAL beat and, where a trigger reads a marked step / plays a marked rank, fires the winning rank to the
    // other included hits on that beat. All fixed-size (no allocation); the whole path is gated on `p.ribbon.tuttiActive`, so with no mark it is inert.
    private var tuttiWindowActive = false        // a fire table was built for THIS window (reset per window)
    private var tuttiFireN = 0
    private var tuttiFireBeat = [Double](repeating: 0, count: 64)
    private var tuttiFireRank = [Int](repeating: 0, count: 64)
    private var tuttiFireChanged = [UInt16](repeating: 0, count: 64)   // bit (lane·2+part) = substitute the fire rank on that part at this beat
    private var tuttiHitN = 0                     // flat capture buffer of this window's hits across lanes
    private var tuttiHitLane = [Int](repeating: 0, count: 128)
    private var tuttiHitBeat = [Double](repeating: 0, count: 128)
    private var tuttiHitCol = [Int](repeating: 0, count: 128)          // 1-based riff column
    private var tuttiHitRiffRank = [Int](repeating: 0, count: 128)     // riff written rank (0 = riff not an included hit here)
    private var tuttiHitStackRank = [Int](repeating: 0, count: 128)    // stack played rank (0 = stack not an included hit here)
    private var tuttiHitRiffInc = [Bool](repeating: false, count: 128)
    private var tuttiHitStackInc = [Bool](repeating: false, count: 128)
    private var tuttiSlotCol = [Int](repeating: 0, count: 8)           // per-beat slot scratch (slot = lane·2+part)
    private var tuttiSlotPlayed = [Int](repeating: 0, count: 8)
    private var tuttiSlotWritten = [Int](repeating: 0, count: 8)
    // GATE FOLLOWS THE RHYTHM (Paul 2026-10-13 ferry): per-lane LEGATO continuity for GATE=100%. Flat
    // 4 lanes × 9 slots (matches `euclideousLastSoundedNotes`'s own ceiling — `noteViewMaxNotes`, the real
    // ceiling `addPitch`/`pitchCount` ever reaches, NOT the ferry's rounder "ten pitches" prose). Each
    // tracked entry stores the PITCH it represents + the own-cable/ALL-cable `voices[]` SLOT INDEX that
    // pitch opened — modelled directly on `GlideVoice.slot`'s own proven "store an index, close later by
    // that index, event-driven" shape, the one piece of this file already solving the identical problem.
    // A stored slot's identity is re-confirmed at EVERY touch (`active && note == trackedPitch`, not
    // `.active` alone — STRONGER than GlideVoice's own guard, because a legato hold can span many real
    // hits/render calls, unlike glide's much shorter column-boundary lifetime, so the window for an
    // unrelated reuse of the same slot index is correspondingly larger). `euclideousLegatoCount[i]` is the
    // live length of lane i's own tracked set; entries past that count are stale/unused.
    private var euclideousLegatoPitch = [Int8](repeating: -1, count: 4 * 9)
    // CARD BACKS: a legato pitch opens one own + one ALL voice per OUTPUT its part is routed to, so each tracked pitch holds up to 8 voice slots (4 outputs × 2 cables).
    private var euclideousLegatoSlots = [Int16](repeating: -1, count: 4 * 9 * 8)
    private var euclideousLegatoSlotCount = [UInt8](repeating: 0, count: 4 * 9)
    // ALT ROUTING ferry §6.3: the group OUTPUT a tracked legato note was opened on, so a hit whose group changed
    // (an ALT switch) does NOT reuse the old voice — the match becomes output-aware and the old voice closes/the new
    // strikes fresh. -1 ⇒ inherit (matches the `pitchBus` convention). For every lane with ALT OFF a pitch's group is
    // constant hit-to-hit, so the extra predicate is always true and the match is byte-identical.
    private var euclideousLegatoBus = [Int16](repeating: -1, count: 4 * 9)   // a bus MASK (one bit, up to 128 = lane D's notes port) — Int8 would trap on it
    private var euclideousLegatoCount = [Int](repeating: 0, count: 4)
    // FILL ferry (2026-11-13) §2.4: the step-length scale at the hit the body is currently emitting — 1/m inside a fill region, 1 on a ×1 segment / non-fill lane. Set per slot by `iterateTicks`' fill loop (1 otherwise), read by the body's gate + ratchet spacing. A plain scalar hand-off, like the other render-thread scratch (no alloc).
    private var euclideousFillStepScaleNow: Double = 1
    // FILL ferry (2026-11-13) §2.5/§2.6: the RANKS climb offset and the SWELL velocity factor for the slot the body is emitting — set per slot by the fill loop (0 / 1 otherwise ⇒ byte-identical). The rank offset is added before rank→pitch (riff + stack); the factor multiplies the final velocity in `strikeChord`.
    private var euclideousFillRankOffsetNow: Int = 0
    private var euclideousFillVelFactorNow: Double = 1
    // FILL TAB ferry (2026-11-14) §2.5 ROLL: the slot's strike count (1 + round(ROLL·u)) the body is emitting — set per slot by the fill loop (1 otherwise ⇒ byte-identical). The body maxes it into the ratchet `nRep`, so a fill ROLL rides the shared RATCH mechanism.
    private var euclideousFillRollNow: Int = 1
    // FILL TAB ferry (2026-11-14) §2.6 LAND: the gate multiplier for the slot the body is emitting — 2 on a LAND rejoin step (the first ×1 step at/after a LAND region's end), 1 otherwise ⇒ byte-identical. Folded into gateBeatsWithTie so every non-poly strike's note rings 2×.
    private var euclideousFillGateScaleNow: Double = 1
    // FILL TAB ferry (2026-11-15) §2.3 HITS: 0 KEEP (the lane's own pattern, byte-identical) · 1 ALL (every region step strikes) · 2 FLIP (the region's rests strike). Set per slot by the fill loop (0 outside a region). In a region it forces the riff walk to advance per STEP (reusing ADV STEP's localT ordinal, so the walk runs through its columns) and overrides the step's hit-test.
    private var euclideousFillHitsNow: Int8 = 0
    // FILL TAB ferry (2026-11-15) §2.6 LAND part b: force a rest on the rejoin step to STRIKE (the walk's current note — a rest never advanced the ordinal, so this plays "the next note" without consuming it), guaranteeing a landing note. Set only on a LAND rejoin step; false ⇒ byte-identical.
    private var euclideousFillForceHitNow = false
    // FILL TAB ferry (2026-11-14) §2.2: a reused fixed scratch for ORDER=SHUFFLE's permutation (built once per region, never per slot, never per window) — no render-thread allocation. Sized to the 128 reverse cap.
    private var euclideousFillShufBuf = [Int](repeating: 0, count: euclideousFillReverseCap)
    // FILL TAB V2 §2.3 NOTES: the mode (0 RIFF · 1 FLAT · 2 PEDAL · 3 OCT · 4 CHORD) and the time-slot's parity for the
    // slot the body is emitting — set per slot by the fill loop (0 / false outside a region ⇒ byte-identical). FLAT's
    // "the region's first sounding slot's rank" is LATCHED per (lane, bar), riff and stack each taking their own first
    // strike (fixed 4-entry scratch, allocated once; a bar change resets both; a seek INTO a mid-played bar re-latches
    // at the first strike it hears — disclosed). The bar key is the region's barIndex at the current slot.
    private var euclideousFillNotesNow: UInt8 = 0
    private var euclideousFillSlotOddNow = false
    private var euclideousFillBarNow = Int.min
    private var euclideousFillFlatBar = [Int](repeating: Int.min, count: 4)
    private var euclideousFillFlatRiffRank = [Int](repeating: 0, count: 4)
    private var euclideousFillFlatStackRank = [Int](repeating: 0, count: 4)
    // FILL · DRUMS ferry (Paul 2026-12-04) §2: on a DRUM lane a fill region drives WHICH drum(s) sound (the pure `euclideousFillDrumPick`),
    // replacing the lane's own MAIN/SECOND production (§2.7). Set per slot by the fill loop; `euclideousFillDrumSetNow` EMPTY ⇒ not a drum
    // fill region ⇒ the normal (ALT-DRUMS) production runs ⇒ byte-identical (no golden/stress doc is a drum lane). Read only in DRUM PRODUCE (kitLane-gated).
    // FILL POOL ferry (Paul 2026-12-12) §2: the region's lit POOL slots for the slot in flight (bit s = slot s) — 0 ⇒ not a drum-fill region ⇒ the
    // normal production runs. Replaces `euclideousFillDrumSetNow` (FILL · DRUMS' MAIN/2ND/3RD set, no longer read). Plain values, set per slot.
    private var euclideousFillPoolLitNow: UInt8 = 0
    private var euclideousFillDrumOrderNow: EuclideousFillDrumOrder = .run
    private var euclideousFillSlotNow = 0          // the region slot index s = k − j0 for the current tick
    private var euclideousFillNNow = 0             // the region slot count N
    private var euclideousFillShuffleRNow: Double = 0   // §2.3 SHUFFLE: the per-slot draw ∈ [0,1)
    /// BUG HUNT 2026-12-12: the PLAY AS ROWS resolver's checkpoints, one per lane (see `EuclideousRowsMemo`) — render-thread only, fixed-size.
    private let rowsMemos: UnsafeMutablePointer<EuclideousRowsMemo> = { let p = UnsafeMutablePointer<EuclideousRowsMemo>.allocate(capacity: 4); p.initialize(repeating: EuclideousRowsMemo(), count: 4); return p }()
    /// …and the stack count's checkpoints (`euclideousNotesKeptOrdinal`), one per lane.
    private let keptMemos: UnsafeMutablePointer<EuclideousKeptMemo> = { let p = UnsafeMutablePointer<EuclideousKeptMemo>.allocate(capacity: 4); p.initialize(repeating: EuclideousKeptMemo(), count: 4); return p }()
    deinit { rowsMemos.deinitialize(count: 4); rowsMemos.deallocate(); keptMemos.deinitialize(count: 4); keptMemos.deallocate() }
    @inline(__always) private func rowsMemoFor(_ lane: Int) -> UnsafeMutablePointer<EuclideousRowsMemo>? { lane >= 0 && lane < 4 ? rowsMemos + lane : nil }
    private var euclideousFillLandNow = false      // FILL POOL §2.6 LAND: this ×1 rejoin step of a DRUM lane also strikes the lane's LAND note (was the fill-only third drum)
    private var euclideousFillDrumHitNow = false   // §2.5: this hit's emit bypasses the per-rank ladder role (forceGhostVel = 100), its vel already NORMAL(dyn); reset with forceGhostVel
    private var euclideousFillGapsCount = [Int](repeating: 0, count: 4)   // §2.3 GAPS: running count of sounding NON-hit slots, per lane, reset per region/bar
    private var euclideousFillGapsBar = [Int](repeating: Int.min, count: 4)
    // FILL TWO §2.7 (Paul 2026-12-20, decision A): which of a lane's two fills owns the bar now sounding, per lane — so a cell tapped in the OTHER row mid-region
    // never swaps the fill in flight, and unlighting the sounding fill's own cell rejoins instead of handing the bar over. Fixed 4-entry storage, allocated once,
    // mutated in place; reset at a transport edge. A lane with one fill decides exactly as the pure `region(bar:)` does (golden-identical).
    private var euclideousFillOwnerLatches = [EuclideousFillOwnerLatch](repeating: EuclideousFillOwnerLatch(), count: 4)
    // Edge-detect for "this lane just stopped" (ferry §2.5: "lane stopped... end everything
    // immediately") — checked in its OWN unconditional loop (NOT nested inside the per-line dispatch
    // loop's own `enabledResolved`-gated `where` clause, which structurally never executes once a lane is
    // disabled and so could never observe the true→false transition itself).
    private var euclideousLineWasEnabled = [Bool](repeating: true, count: 4)
    // LANES SEQUENCER MUTE EDGE-DETECT (2026-10-14 ferry, "sequencer panel, four riffs, per-lane reset"
    // §5: "when a lane switches off at a step boundary, send note-offs for its sounding notes at that
    // boundary, so nothing hangs") — a SECOND, PARALLEL edge-detect array mirroring `euclideousLineWasEnabled`
    // above exactly (same per-lane legato-tracker walk-and-close), but keyed on a DIFFERENT, independent
    // axis: "is this lane audible RIGHT NOW" (PLAY/STOP AND, when the LANES sequencer is ON, this step's own
    // lit/unlit cell) rather than just PLAY/STOP alone. Runs ALONGSIDE, not instead of, the existing sweep —
    // a lane can transition on either axis independently, and both need their own prompt note-off.
    private var euclideousLaneWasAudibleThisStep = [Bool](repeating: true, count: 4)
    /// Bookkeeping-only flush (mirrors `flushGlide`/`flushMod`'s own shape and call sites exactly) — the
    /// underlying voices are ALREADY closed by `allNotesOff` at every one of those same edges (it closes
    /// every active voice unconditionally, regardless of `offSample`, so an immortal `.max` legato voice
    /// is swept just like any other); this only clears the PARALLEL tracking so a stale slot index can't
    /// be mistaken for a still-held note the next time a lane reconciles.
    /// Close every voice a lane's tracked legato pitches hold (one own + one ALL voice per output) at `t`, and forget them.
    private func closeLegatoVoices(lane i: Int, atSample t: Int64, out: MIDIEmitter?) {
        euclideousEndNextHolds(lane: i, at: t, out: out)   // GATE TAB: a lane that stops striking (disabled, muted, solo-silenced) ends its NEXT holds where it ends its legato holds
        let base = i * 9
        for k in 0..<euclideousLegatoCount[i] {
            let n = Int(euclideousLegatoSlotCount[base + k])
            for s in 0..<n {
                let sl = Int(euclideousLegatoSlots[(base + k) * 8 + s])
                if sl >= 0 && sl < voices.count && voices[sl].active { closeVoice(sl, atSample: t, out: out) }
            }
        }
        euclideousLegatoCount[i] = 0
    }
    private func flushEuclideousLegato() {
        for i in 0..<4 { euclideousLegatoCount[i] = 0 }
    }
    // UI-POLLABLE MASK POSITION (Paul 2026-10-11 bug report: "Euclid mask was moving at the main rate, and
    // not progressing on hits from Euclid lane as I'd expect"). ROOT CAUSE, confirmed by reading — the
    // AUDIO/engine side was always correct: `euclideousMaskOrd` above only ever advances inside `if isHit`
    // (Router.swift's `runEuclidLine`), so the mask genuinely engages only on real sounding hits of the
    // lane's own Euclid pattern, never on raw sub-beat ticks. The bug is purely VISUAL — `maskCometRow`
    // (EuclideousPage.swift) drew the mask's step-bar with the SHARED, SELF-CLOCKED `EuclidCometBar` at a
    // hardcoded `rate: .r1_16` against the page's own live clock, exactly like an ordinary, continuously-
    // sweeping Euclid pattern — a position with NO relationship at all to `euclideousMaskOrd`'s real,
    // hit-driven advance. The EXACT "RATCHET PATTERN/DEST" class of bug this codebase's own history
    // repeatedly names: the lit cell and what's actually heard disagreeing because the UI reads an
    // unrelated clock instead of the engine's real state. FIX: mirror `euclideousRiffStep`'s own precedent
    // exactly — a plain UI-pollable array, written once per genuine lane hit (never time-driven), -1 when
    // the mask has never advanced (mirrors the riff cursor's own sentinel).
    private let euclideousMaskStep = EuclideousLiveBuffer<Int>(repeating: -1, count: 4)
    func euclideousMaskPositions() -> [Int] { euclideousMaskStep.copyAll() }   // RENDER→MAIN (2026-12-14): a fresh copy, never the render thread's own storage

    /// The EUCLID MASK's non-RATCHET per-note transforms (MUTE/OCT/ACCENT/SWELL/CHORD/REPEAT — MIRROR/
    /// CLIMB are riff-RANK concepts, already applied upstream to `rank` before this is ever called) — a
    /// pure extraction of the switch every masked strike runs, returning its result rather than mutating
    /// captured locals + an early `return`, so the SAME logic serves both the riff real-rank path (one
    /// call per hit) and plain NOTE mode (one call per resolved pool note).
    ///
    /// BUG FIX (2026-10-12, Paul: "ratchet doesn't work" — traced to a lane in plain NOTE mode, not
    /// RIFF): this logic used to live ONLY inline inside `runEuclidLine`'s `if useRiff {}` branch, so a
    /// lane's MASK — every mode, not just RATCHET — silently had NO EFFECT AT ALL on a lane in plain NOTE
    /// mode, directly contradicting this file's own design comment a few lines above this one's old
    /// location ("every other mode [besides MIRROR/LEAP/PAUSE]... applies in both modes alike"). The
    /// mask's own SETUP (ordinal advance, K/N hit test, CHANCE roll) was always correctly shared/
    /// unconditional; only the APPLICATION was riff-only. Confirmed by the existing test suite's own gap,
    /// not just reading: every pre-existing `testEuclidMask*` fixture (`maskFixture`, Tests/RouterTests.
    /// swift) hardcodes `useRiff: true` — not one test exercised the NOTE-mode path, which is exactly how
    /// this went unnoticed since the mask-modes ferry shipped.
    ///
    /// `resolveRank` lets CHORD's own interval offsets resolve against whichever pool the caller is
    /// actually reading (the riff-fed set, or NOTE mode's own `laneNotes`) — the one case that needs a
    /// "rank" concept beyond the already-resolved `note`/`vel` this function otherwise just transforms.
    private func maskTransform(rank: Int, note noteIn: Int, vel velIn: UInt8, lineIndex: Int, mm: EuclidLineMask,
                               maskedChancePassed: Bool, resolveRank: (Int) -> Int?) -> (note: Int, vel: UInt8, extra: [Int], muted: Bool) {
        guard maskedChancePassed else { return (noteIn, velIn, [], false) }
        var note = noteIn, vel = velIn
        var extraNotes: [Int] = []
        switch mm.modeResolved {
        case .mute:
            return (note, vel, [], true)
        case .oct:
            let up = mm.octPatternResolved == .up || (mm.octPatternResolved == .alt && euclideousMaskOctUp[lineIndex])
            if mm.octPatternResolved == .alt { euclideousMaskOctUp[lineIndex].toggle() }
            let shifted = note + (up ? 12 : -12) * mm.octAmountResolved
            if shifted >= 0 && shifted <= 127 { note = shifted }
        case .accent:
            vel = UInt8(max(1, min(127, Int(vel) + mm.accentAmountResolved)))
        case .swell:
            var off = euclideousMaskSwellOffset[lineIndex] + mm.swellStepResolved
            let bound = 64
            switch mm.swellRangeResolved {
            case .wrap: if off >= bound || off <= -bound { off = 0 }
            case .bounce:
                if off < -bound { off = -bound - (off + bound) }
                else if off > bound { off = bound - (off - bound) }
            }
            euclideousMaskSwellOffset[lineIndex] = off
            vel = UInt8(max(1, min(127, Int(vel) + off)))
        case .chord:
            let a = resolveRank(rank + mm.chordAResolved)
            let b = resolveRank(rank + mm.chordBResolved)
            for extra in [a, b] where extra != nil && extra != note && !extraNotes.contains(extra!) { extraNotes.append(extra!) }
        case .repeatNote:
            let cached = euclideousLastSoundedNote[lineIndex]
            if cached >= 0 {
                note = Int(cached); vel = euclideousLastSoundedVel[lineIndex]
                euclideousMaskRepeatRemaining[lineIndex] = mm.repeatCountResolved - 1
            }
        case .ratchet:
            break   // handled separately by `maskRatchetReps` below, after the base note/vel are finalized
        default: break
        }
        return (note, vel, extraNotes, false)
    }
    /// RATCHET's own repeat count, rolled from a SECOND seeded value (independent of the mask's CHANCE
    /// roll), capped so no subdivision is shorter than 1/128 of a bar — nil when not ratcheting (mode
    /// isn't RATCHET, or this hit's own CHANCE roll didn't pass). Shared by the riff and NOTE-mode
    /// callers for the same reason `maskTransform` is — see its own doc comment.
    private func maskRatchetReps(lineIndex: Int, rank: Int, mm: EuclidLineMask, maskedChancePassed: Bool, sub: Double, tempo: Double) -> Int? {
        guard maskedChancePassed, mm.modeResolved == .ratchet else { return nil }
        let lo = min(mm.ratchetMinResolved, mm.ratchetMaxResolved), hi = max(mm.ratchetMinResolved, mm.ratchetMaxResolved)
        let span = hi - lo + 1
        // INDEPENDENT PER RESOLVED NOTE (fix, 2026-10-13 adversarial review): the seed used to be just the
        // mask's own hit ordinal + lane — constant for every note resolved within ONE hit — so a multi-note
        // NOTE-mode pick (ALL/BOTTOM2/TOP2/a range) silently gave every note in the chord the IDENTICAL
        // repeat count, contradicting this feature's own shipped claim ("logically independent per resolved
        // note in a multi-note pick, not shared once across the whole chord"). `rank` (this one note's own
        // resolved pool rank, already in scope at both call sites) is folded into the hash so each note in
        // a pick rolls independently; RIFF mode (always exactly one resolved note per hit) is unaffected in
        // spirit — it's just reseeded with one more, fixed-per-hit term, not a behaviour change for it.
        let roll2 = splitmix64Mix(UInt64(bitPattern: euclideousMaskOrd[lineIndex]) &+ UInt64(lineIndex) &* 0xBF58476D1CE4E5B9 &+ UInt64(rank) &* 0x9E3779B97F4A7C15 &+ 0x2545F4914F6CDD1D)
        var nRep = lo + Int(roll2 % UInt64(span))
        let cap = euclideousRatchetCap(sub: sub, tempo: tempo)   // the shared formula (FX RATCH reads the same one)
        nRep = min(nRep, cap)
        return nRep
    }
    // LIVE RIFF POOL DISPLAY (Paul 2026-10-08): a stable, UI-pollable snapshot of the ascending notes
    // currently feeding the riff's own pool — mirrors the `cellSoundingNotes`/`riffDrunkPos` precedent
    // exactly (render-thread writes a plain array, a `pollXXX`-style accessor reads it from the UI timer, no
    // locking — a torn read of a value-type array is tolerable for a once-per-frame display readout). NOT
    // `riffSrcNoteBuf` itself — that's reused SCRATCH, overwritten by every `.euclid` cell this render window
    // touches, not safe to expose directly; this is a DEDICATED copy, written only for Euclideous's own row.
    private let euclideousRiffLiveNotes = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 16)
    private var euclideousRiffLiveCount = 0
    func euclideousRiffLivePool() -> [UInt8] { euclideousRiffLiveNotes.copy(euclideousRiffLiveCount) }
    // SOURCES STACK ferry (2026-10-26) §2.9/§3: lane-1's (the global pool's) source status, read-and-copied on the
    // MAIN thread (the only Array alloc here, never on the render path), published through the existing 30 Hz poll.
    // The UI derives the chord NAME and the REST/WAITING/OFF labels from the SourcePlan + the display clock; this
    // carries only the render-only facts (which layers are sounding, the held MIDI notes, KEY's added count).
    struct EuclideousSourceStatus: Equatable {
        var midiNotes: [UInt8] = []
        var midiPlaying = false
        var chordsLit = false
        var chordsRest = false
        var pickLit = false
        var keyLit = false
        // Sources panel v2 §5.9/§7: per-source added (the COUNT column), the pool's dropped total, and lane-1's merged
        // pool — ranks 1…8 with each note's source (0 MIDI · 1 CHORDS · 2 PICK · 3 KEY). The POOL block reads these.
        var midiAdded = 0
        var chordsAdded = 0
        var pickAdded = 0
        var keyAdded = 0
        var dropped = 0
        var poolNotes: [UInt8] = []
        var poolSources: [UInt8] = []
        // MIDI IN ROOT (2026-11-01): the latched transpose in semitones and the root note it came from (the lowest held note, or the latched one; -1 = none since load).
        var rootTranspose = 0
        var rootNote = -1
        // HEADER STATUS ferry (2026-11-15) §1.2b: a monotonic count of MIDI-IN note-ons (set by the Kernel, read-only). The UI stamps a time when it grows, so the header's MIDI lamp catches a generator's short notes. No effect on output.
        var midiNoteOnCount: UInt32 = 0
    }
    func euclideousSourceStatus() -> EuclideousSourceStatus {
        EuclideousSourceStatus(midiNotes: euclideousStatusMidiNotes.copy(euclideousStatusMidiCount),
                               midiPlaying: euclideousStatusMidiPlaying,
                               chordsLit: euclideousStatusChordsLit, chordsRest: euclideousStatusChordsRest,
                               pickLit: euclideousStatusPickLit, keyLit: euclideousStatusKeyLit,
                               midiAdded: euclideousStatusMidiAdded, chordsAdded: euclideousStatusChordsAdded,
                               pickAdded: euclideousStatusPickAdded, keyAdded: euclideousStatusKeyAdded, dropped: euclideousStatusDropped,
                               poolNotes: euclideousStatusPoolNotes.copy(euclideousStatusPoolCount),
                               poolSources: euclideousStatusPoolSources.copy(euclideousStatusPoolCount),
                               rootTranspose: euclideousRootT, rootNote: euclideousRootNote)
    }
    // Unified UI-poll surface: EVERY direction (not just DRUNK) writes its resolved step index here, so the poll
    // layer only ever reads one simple array regardless of which direction a lane is using.
    private let euclideousRiffStep = EuclideousLiveBuffer<Int>(repeating: -1, count: 4)
    // RIFF POSITION MARKERS + LANE FOOTERS (Paul 2026-10-12 ferry): the live hit-ordinal (`advOrd`) each
    // lane's walk last advanced on — the main-thread prediction (`euclideousRiffCyclePrediction`,
    // Derivations.swift) needs this as its own `startOrd` baseline (continuing an in-progress FREE walk
    // rather than restarting from 0 every poll). Written at the SAME site `euclideousRiffStep` already is,
    // reset alongside it on a fresh play — now UNCONDITIONALLY, in both note and riff mode (Paul 2026-10-13
    // ferry, "Behaviour" rule 3: the walk keeps advancing silently in note mode).
    private let euclideousRiffLastOrd = EuclideousLiveBuffer<Int64>(repeating: 0, count: 4)
    // NOTE VIEW (Paul 2026-10-10 ferry): a per-lane EVENT QUEUE — "the audio thread posts note and step
    // events... through a lock-free queue; the UI reads them." Mirrors `focusNotePitch`/`focusNoteHead`/
    // `focusNoteNew`'s exact ring-buffer shape (below, this file), just 4-wide (one ring PER LANE) instead
    // of one ring for a single focus cell — all 4 Euclideous lanes share ONE engine row (`Snap.
    // euclideousRow`), so no existing per-row/per-cell feed can tell them apart. One EVENT is one step's
    // whole OUTCOME, not one note — a chord/ALL pick strikes several notes in a single decision, stored
    // together so the UI's note box treats them as ONE update (ferry §4.6), not N separate ones.
    // kind: 0 = hit (a real note/chord struck) · 1 = miss-playing — DEAD since the 2026-10-10 ferry: `nvSent`
    // requires `isEuclideousRow`, and the one remaining push site for kind 1 (the `missNoteSel` branch) is now
    // gated `!isEuclideousRow` — the two can never both hold, so this kind can never actually reach NOTE VIEW
    // (confirmed, not assumed — the kept-but-unreachable case lives purely for `pushNoteViewEvent`'s own type
    // to stay stable; EuclideousPage.swift's note-box drawing no longer has a style for it) · 2 = rest-flash
    // (riff ON-REST=SKIP's momentary "—", ferry §4.5) · 3 = tied hit (a real/FILL hit whose own gate was
    // extended by `riffTieExtensionBeats` to cover a following rest, ferry §4.5's TIE case — a DISTINCT
    // kind from a plain hit, not just a longer `durationBeat`, because the ferry describes genuinely
    // different UI behaviour for it: full brightness for the WHOLE held/extended span, settling only once
    // it's truly over — see `noteViewNoteBoxContent`'s own handling of this kind). Fixed-size, preallocated,
    // zero allocation during
    // `process()` — the only allocation this feature ever does is inside `drainEuclideousNoteViewEvents`
    // (below), building fresh small arrays on the calling (main) thread, exactly like `drainFocusNotes`/
    // `drainCellNotes` already do.
    private static let noteViewRing = 8
    // LIT NOTES PLUS THE RIFF (Paul 2026-10-13, second same-day ferry), Engine rule 2: "a lane produces at
    // most NINE distinct pitches per hit: eight ranks plus the riff note" — was 8 (one riff note + up to 7
    // distinct simultaneous mask-chord extras, never a lit-note layer at the same time as riff before this
    // ferry).
    private static let noteViewMaxNotes = 9
    private let nvOnsetBeat    = EuclideousLiveBuffer<Double>(repeating: 0, count: 4 * Router.noteViewRing)
    private let nvDurationBeat = EuclideousLiveBuffer<Double>(repeating: 0, count: 4 * Router.noteViewRing)
    private let nvKind         = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 4 * Router.noteViewRing)
    private let nvNoteCount    = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 4 * Router.noteViewRing)
    private let nvNotes        = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 4 * Router.noteViewRing * Router.noteViewMaxNotes)
    // WIPE TELEMETRY (Paul 2026-10-10 ferry "riff-cell wipes") — -1 default, parallel to nvKind/
    // nvOnsetBeat above; only the 2 genuinely wipe-eligible push sites inside runEuclidLine ever set
    // these to a real 0...7 column / 1...8 rank.
    private let nvColumn = EuclideousLiveBuffer<Int8>(repeating: -1, count: 4 * Router.noteViewRing)
    private let nvRank   = EuclideousLiveBuffer<Int8>(repeating: -1, count: 4 * Router.noteViewRing)
    /// RESTART TILES ferry (2026-10-22): the riff column whose NOTE this hit struck — `nvColumn` except on a REPEAT hit (which keeps posting its own rest column there, RIFF WALK §6.5) where it is the repeated note's column.
    private let nvCellColumn = EuclideousLiveBuffer<Int8>(repeating: -1, count: 4 * Router.noteViewRing)
    // LIT NOTES PLUS THE RIFF (Paul 2026-10-13, second ferry) — true exactly when `notes[0]` is genuinely
    // the riff's own resolved pitch for this hit (a real, non-rest riff rank; never FILL, which contributes
    // no distinct riff pitch per this ferry's own ruling) — lets the display layer (note box/summary label)
    // show "the riff note + n" vs. "the lowest sounding note + n" without re-deriving lane-level state.
    private let nvHasRiffNote = EuclideousLiveBuffer<Bool>(repeating: false, count: 4 * Router.noteViewRing)
    private let nvRiffCount = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 4 * Router.noteViewRing)   // POLY RIFF (2026-10-29): how many of the event's LEADING pitches are the riff's (1 in MONO; up to 8 for a POLY chord)
    private let nvHostSeconds = EuclideousLiveBuffer<Double>(repeating: 0, count: 4 * Router.noteViewRing)   // DEBUG device log: the note-on's host-clock time (see the snapshot field)
    /// Set by the Kernel (DEBUG only) before each `process` — the host-clock seconds of this window's first sample; 0 = unknown.
    var debugWindowHostSeconds: Double = 0
    private var fSampleRate: Double = 48_000
    private let nvHead = EuclideousLiveBuffer<Int>(repeating: 0, count: 4)
    private let nvNew  = EuclideousLiveBuffer<Int>(repeating: 0, count: 4)
    // §5.1, literal: "nothing in this view may block or allocate on the audio thread." A caller-built
    // `[UInt8]` (an array literal, or a `.compactMap` result) is itself a render-thread heap allocation,
    // even for one element — found + fixed on a self-re-audit: the ORIGINAL 5 call sites each built one
    // of these before calling this function. `nvScratch` is the fix — ONE preallocated, reused buffer
    // every call site writes its (small, ≤8) note list into IN PLACE before calling this function with
    // just a count; nothing here or at any call site constructs a new array.
    private var nvScratch = [UInt8](repeating: 0, count: Router.noteViewMaxNotes)
    /// PULSE ferry (§1.3): the velocity each `nvScratch` pitch played with — parallel storage, fixed-size, written beside `nvScratch` at the Euclideous push sites only.
    private var nvVelScratch = [UInt8](repeating: 0, count: Router.noteViewMaxNotes)
    private let nvVels = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 4 * Router.noteViewRing * Router.noteViewMaxNotes)
    /// the OUTPUT (bus 0…7) each `nvScratch` pitch left on (its part's bus; HOCKET §9.3, the rule routing that could move it, was removed 2026-12-11) — parallel storage written beside `nvVelScratch` at the Euclideous push sites; −1 = not reported. It is how the strip's
    /// flash learns which lane's colour a layer's notes went out in, in time to draw.
    private var nvDestScratch = [Int8](repeating: -1, count: Router.noteViewMaxNotes)
    private let nvDests = EuclideousLiveBuffer<Int8>(repeating: -1, count: 4 * Router.noteViewRing * Router.noteViewMaxNotes)
    /// Records ONE step's outcome for `lane` (0...3) — called from inside `runEuclidLine` at its 3 real
    /// decision points (hit, miss-playing, rest-flash). Reads `noteCount` entries from `nvScratch`
    /// (written by the caller just before this call) — the FINAL, already-transposed/octave-shifted,
    /// 0...127-clamped MIDI values this tick is actually striking (ferry §5.3: "must match what is
    /// actually sent") — computed by the CALLER via the same arithmetic `strikeChord`'s own `strikeOne`
    /// uses, not re-derived here, so this can never silently disagree with the real emission. `noteCount`
    /// is pre-capped at `noteViewMaxNotes` by every caller (ample for any realistic chord). Write-side
    /// `nvNew` is capped at the ring size (never over-counted), matching `focusNoteNew`'s own idiom
    /// exactly — the ring naturally keeps-newest/drops-oldest with no extra branching needed.
    private func pushNoteViewEvent(lane: Int, onsetBeat: Double, durationBeat: Double, kind: UInt8, noteCount: Int, column: Int8 = -1, rank: Int8 = -1, hasRiffNote: Bool = false, riffCount: Int = -1, withVels: Bool = false, cellColumn: Int8 = -1, emitMasks: UInt8 = 0, laneRatch: UInt8 = 0) {
        guard lane >= 0, lane < 4 else { return }
        let slot = lane * Router.noteViewRing + nvHead[lane]
        nvOnsetBeat[slot] = onsetBeat; nvDurationBeat[slot] = durationBeat; nvKind[slot] = kind
        nvLaneRatch[slot] = laneRatch   // DRUM RATCH ON THE LANES §3.10
        nvEmitMasks[slot] = emitMasks   // EMITTER RATCHET §3.10: RATCHED (low nibble) / MISSED (high nibble) outputs of this hit; 0 at every site that is not an emitter hit
        nvColumn[slot] = column; nvRank[slot] = rank; nvHasRiffNote[slot] = hasRiffNote; nvCellColumn[slot] = cellColumn
        nvRiffCount[slot] = UInt8(max(0, min(9, riffCount >= 0 ? riffCount : (hasRiffNote ? 1 : 0))))
        nvHostSeconds[slot] = (debugWindowHostSeconds > 0 && fBeatsPerSample > 0) ? debugWindowHostSeconds + (onsetBeat - fBeatPos) / fBeatsPerSample / fSampleRate : 0
        let nc = max(0, min(Router.noteViewMaxNotes, noteCount))
        nvNoteCount[slot] = UInt8(nc)
        let nbase = slot * Router.noteViewMaxNotes
        for i in 0..<Router.noteViewMaxNotes { nvNotes[nbase + i] = i < nc ? nvScratch[i] : 0 }
        for i in 0..<Router.noteViewMaxNotes { nvVels[nbase + i] = (withVels && i < nc) ? nvVelScratch[i] : 0 }   // PULSE §1.3: 0 = this site reports no velocities
        for i in 0..<Router.noteViewMaxNotes { nvDests[nbase + i] = (withVels && i < nc) ? nvDestScratch[i] : -1 }   // −1 = this site reports no outputs
        nvHead[lane] = (nvHead[lane] + 1) % Router.noteViewRing
        if nvNew[lane] < Router.noteViewRing { nvNew[lane] &+= 1 }
    }
    private var recCaptured = [Bool](repeating: false, count: Snap.cells)     // this cell's loop is committed → play (ONCE = never re-record)
    private var recCapN  = [Int](repeating: 0, count: Snap.cells)             // in-progress capture count (this window)
    private var recBufN  = [Int](repeating: 0, count: Snap.cells)             // committed loop note count
    private var recWindowIdx = [Int](repeating: Int.min, count: Snap.cells)   // CANON: the last window index committed (rolling)
    private var recArmUnit  = [Int](repeating: Int.min, count: Snap.cells)    // the grain unit the current capture (re)started on (Int.min = unarmed)
    private var recCycleBase = [Int](repeating: 0, count: Snap.cells)         // REFRESH: the unit the current committed loop began (for the M-cycle re-arm)
    // Reset the RECORDER state. `full` (scene/panic) drops the committed loop too; else (transport/latch/freeze) keep
    // the loop but discard any partial capture, so a stop→start keeps looping and a mid-record stop re-records clean.
    private func resetRecorderCapture(full: Bool) {
        for i in recCapN.indices { recCapN[i] = 0; recWindowIdx[i] = Int.min; recArmUnit[i] = Int.min; recCycleBase[i] = 0 }
        if full { for i in recCaptured.indices { recCaptured[i] = false; recBufN[i] = 0 } }
    }
    // THE SEAL COMET (note-on/off gate): a bitmask of the cells CURRENTLY SOUNDING (≥1 active non-silent voice).
    // Snapshotted on the render thread each window (a live set, like snapshotEmitterSounding); the UI polls it so the
    // The per-cell SOUNDING gate is derived on the UI side from `cellSoundVel > 0` (256-wide, covers cols 8–15); the old
    // 128-bit lo/hi bitmask was retired (Paul 2026-09-08 housekeeping) — it couldn't represent indices ≥128 (a 16-wide
    // part's second half) and had no consumer left after the VC switched to the velocity feed.
    private var currentAlt = false                   // §2 the emitting cell's effective FACE (A/B), stamped onto opened voices
    // §2 CONTINUITY: transition scratch — a legato immortal voice is a candidate for ADOPTION until the
    // reconcile either keeps it (matched by the new column) or closes it (dropped). Sized to the pool, reused.
    private var wasPlaying = false
    // LISTEN REBUILT fix (§3.6): the beat a fresh transport start landed on — DELAY counts "its own
    // steps" from here, not from absolute beat 0, so a borrowing lane rests for its first DELAY steps of
    // EVERY run, not just the ones that happen to fall at beat 0.
    private var euclideousListenTransportStartBeat: Double = 0
    private var prevEffColumn = -1   // column-transition edge (§7): change ⇒ truncate voices
    private var prevUniformFast = true   // CR-11: was the last render on the uniform clock? A live uniform↔multi switch isn't a flush, so the per-row trackers must be re-seeded on the change (else a stale prevEffColumnRow[r] skips a row's transition reconcile → phantom drone)
    // PER-PART CLOCK (Paul 2026-08-19): the multi-clock render path. Each ROW runs its own step rate, so its
    // column-transition edge is tracked SEPARATELY (prevEffColumnRow) and its per-window clock is derived into the
    // scratch buffers below (fixed-size, no render-path alloc). Uniform scenes never touch any of this (fast path).
    @exclusivity(unchecked) private var prevEffColumnRow = [Int](repeating: -1, count: Snap.rows)
    @exclusivity(unchecked) private var rowEffColBuf = [Int](repeating: 0, count: Snap.rows)     // per-row effective column this window
    @exclusivity(unchecked) private var rowSBuf = [Double](repeating: 0, count: Snap.rows)       // per-row step beats
    @exclusivity(unchecked) private var rowCycBuf = [Double](repeating: 0, count: Snap.rows)     // per-row cycle beats (Lr · Sr)
    @exclusivity(unchecked) private var rowMNowBuf = [Double](repeating: 0, count: Snap.rows)    // per-row musical position
    @exclusivity(unchecked) private var rowPassBuf = [Int](repeating: 0, count: Snap.rows)       // per-row pass index
    @exclusivity(unchecked) private var rowLaunchArmed = [Bool](repeating: false, count: Snap.rows)   // PLAY-FERRY LAUNCH: this row is armed (quantized start not yet reached) → emit nothing this window
    @exclusivity(unchecked) private var rowHeld = [UInt16](repeating: 0, count: Snap.rows)        // PER-ROW LAP: each row's effective loop mask (box.rowLaneMask[r], or the global ephemeral lap when the scene set none)

    // AUDITION (§6.4 / delta §5): the held cell's target (col*rows+row, −1 = none), the sample the hold
    // began (its free phase clock's origin), and a dedicated tick-dedup slot. All ephemeral — audition
    // is a live gesture, never persisted, never in the snapshot.
    // PREVIEW / cell audition (Phase 2, design 2026-07-26): a VIRTUAL cell (the staged config) rendered
    // SOLO through the audition machinery. `previewMode` gates the CLAIM logic OFF (solo = no other-emitter
    // context); `prevPreviewActive` flushes on the activation edge. Reuses the audition clock/dedup slots
    // (preview and audition are mutually exclusive). Ephemeral, never in the snapshot.
    private var forceColumnHold = false        // PLAY: THIS CELL — the effColumn is force-held → tick emitters play UNGATED (continuous)
    // THE MOD PROCESSOR (CC generator): a beat-derived shaped CC on the active column's MOD cells. Emitted at a
    // control grid; deduped per (cable,channel,cc) so a held value doesn't re-send; RESET on column exit.
    // MOD leave-disposition + STRIKE trigger, PER-ROW (Paul 2026-08-19): the multi-clock path emits MOD per row at the
    // row's own column, so each row tracks its OWN last-emitted column + entry beat. Slot Snap.rows = the uniform/global
    // call (onlyRow == nil), byte-identical to the old single value.
    private var modLastColumn = [Int32](repeating: -1, count: Snap.rows + 1)  // the column whose MOD cells emitted last, per slot (reset when it exits)
    private var modColumnEntryBeat = [Double](repeating: 0, count: Snap.rows + 1)  // STRIKE: the beat the slot's active column became active (AR trigger)
    private var modPrevTarget = [Int16](repeating: -1, count: Snap.cells * 8)         // per (gridCell*8 + slot): the LAST CC# a MOD slot emitted — revert it when the target changes
    // GLIDE (notes→pitch-bend): one mono sliding voice per GLIDE cell. Beat-derived ramps + a sustained anchor note.
    private struct GlideVoice {
        var anchor: Int16 = -1     // the sounding note-on pitch (-1 = no voice)
        var bus: Int8 = -1         // the emitter it sounds on
        var slot: Int16 = -1       // the openVoice slot (to close on re-anchor / phrase-end)
        var bendFrom = 0.0         // semitones-from-anchor at the ramp start
        var bendTo = 0.0           // …at the ramp end
        var rampStart = 0.0        // beat the current ramp began
        var lastInput: Int16 = -1  // the last input note (to detect a new target)
        var lastBend14: Int16 = -1 // dedup the emitted bend
        // STEP mode (Paul 2026-08-22): a pending chromatic run source→target, emitted step-by-step across windows.
        var stepFrom: Int16 = -1   // the run's origin note
        var stepTarget: Int16 = -1 // the run's destination (held when reached)
        var stepTotal: Int16 = 0   // |Δ| semitones = number of steps in the run
        var stepsDone: Int16 = 0   // steps already emitted (idempotent across windows)
        var stepRunStart = 0.0     // beat the run began
        var stepVel: UInt8 = 100   // the run's velocity (captured when the run was set up — used by both glide paths)
        var mode: GlideMode = .bend   // the voice's glide mode (set at anchor) — phrase-end centres the bend ONLY for BEND
    }
    private var glideVoices = [GlideVoice](repeating: GlideVoice(), count: Snap.cells)
    private var glideLastColumn = [Int32](repeating: -1, count: Snap.rows + 1)   // PER-ROW phrase-end on column exit (slot Snap.rows = the uniform/global call)
    private var modLastVal = [Int16](repeating: -1, count: FourfoldPorts.cableCount * 16 * 128)      // [cable*2048 + ch*128 + cc] → last CC value (-1 = none sent)
    private var prevFreezeActive = false      // ROW 8 FREEZE: the freeze→unfreeze edge (release the sustained notes + resume clean)

    @inline(__always)
    private func rcIndex(_ cable: UInt8, _ chan: UInt8, _ note: UInt8) -> Int {
        (Int(cable % UInt8(FourfoldPorts.cableCount)) * 16 + Int(chan & 15)) * 128 + Int(note & 127)
    }

    // Per-row reference scratch (delta §1). Each row's TICK articulations this window, so a
    // referencing cell can mirror its parent's output. Fixed capacity, no hot-path allocation.
    // lastTick dedups each row's arp independently across (rare) overlapping windows.
    private struct Artic {
        var onSample: Int64 = 0
        var offSample: Int64 = 0
        var note: UInt8 = 0    // after this row's accumulated transpose
        var beat: Double = 0   // musical onset beat — the stable seed for CHANCE (loop-consistent)
    }
    private static let articCap = 24
    private var articBuf = [Artic](repeating: Artic(), count: Snap.rows * Router.articCap)
    private var articCount = [Int](repeating: 0, count: Snap.rows)
    // CELL MACHINE (feat/EditPageSpike) stage-2: the SERIAL CHAIN feed. For a covered 2-slot chain (tail = a
    // sequencer), the TAIL reads the HEAD's output SET at each of its ticks from this fixed scratch pool
    // (refilled in place per tick by `fillChainInput` — no alloc). The head's set is DERIVED (identity/gate/
    // chance/harmonize from the shaped source; arp head = its one note at m), so it is window-independent.
    // For N>2 slots, `composeChainSet` folds every stage before the tail into `chainScratch` via a ping-pong of
    // two working pools (chainA/chainB — no alloc). The tail sequencer reads the result each tick.
    // The driver emitters' SOURCE chord (note + inherited velocity), filled once per cell per window into a REUSED
    // fixed buffer (no render-path alloc — was a fresh `[(Int,UInt8)]` per generator/weave/tutti/length cell). The
    // emitters bind `srcNoteBuf[0..<srcNoteCount]` — a view whose 0-based indices match, so their reads are unchanged.
    private var srcNoteBuf = [(note: Int, vel: UInt8)](repeating: (0, 0), count: 128)
    private var srcNoteCount = 0
    // Render-hot-loop scratch for the pattern helpers (no per-window array alloc — invariant 3). euclid/burst are
    // weave-XOR-generator per cell (never nested) → one buffer each; tutti CAN nest ([TUTTI-pattern → TUTTI] folds the
    // emitter through applyStage) → the emitter (A) and applyStage (B) take SEPARATE rank buffers.
    private var euclidBuf = [Bool](repeating: false, count: 32)   // 32 = a PING-PONG lap (2 × 16 steps): a lane with hit timing is read in TICK space (RHYTHM POLISH, 2026-10-22)
    // RHYTHM POLISH (2026-10-22): the lane's in-step TILT positions (buffer space) and — for a lane with a fractional OFFSET and/or a fine TILT — its tick-space layout (cells + per-cell delay). Fixed-size, never
    // reallocated (invariant 3). A lane with neither never touches the tick-space pair.
    private var euclidMicro = [Double](repeating: 0, count: 32)   // 32: a COPY / FILL follower's FEEL marks every hit of its lap, which is 2 × 16 ticks when PING-PONG is involved
    private var euclidListenMicro = [Double](repeating: 0, count: 16)
    private var euclidTickCells = [Bool](repeating: false, count: 32)
    private var euclidTickDelay = [Double](repeating: 0, count: 32)
    // LISTEN (ferry 2026-10-14, adversarial-review fix): a SEPARATE reused buffer for building a
    // PARTNER lane's pattern — `euclidListenReaches`/euclideousBuildPatternInto must never write into
    // `euclidBuf` itself, since that's THIS lane's own pattern, still needed for the rest of this same
    // tick's evaluation. Shared across every FOLLOW/WITH/GAPS/SHADOW/AVOID/DUCK/ACCENT partner lookup
    // inside one `runEuclidLine` call — each use is synchronous (build, read, discard) before the next,
    // so one buffer safely serves all of them, even across several different partners in sequence (the
    // ANY-partner AVOID case loops over up to 3 lanes, each fully consumed before the next overwrites it).
    private var euclidListenScratch = [Bool](repeating: false, count: 16)
    // LISTEN REBUILT (ferry 2026-10-23): a SECOND reused buffer, for the BORROWED (COPY/FILL) pattern
    // before it's remapped into DIRECTION/DELAY order — `euclidListenScratch` above already holds the
    // SOURCE's own raw pattern at that point, so COPY/FILL's own hit/rest flip needs a buffer of its own.
    private var euclidListenBorrowed = [Bool](repeating: false, count: 16)
    // LISTEN REBUILT §4.2 (ECHO): per-lane, two cycles (current + the last COMPLETED one) of up to 16
    // strikes, each up to 9 pitches (matching the existing per-hit `pitches` struck-set's own cap) — pure
    // render-thread-owned state, mutated in place, never reassigned wholesale and never touched by any
    // other thread, so the cross-thread tuple-`Collection` precedent (`EuclideousPendingRollSlots`,
    // built for data WRITTEN from the main thread and READ from this one) doesn't apply here; a plain
    // pre-sized `Array`, mutated through `inout`/index access only, is the ALREADY-established pattern
    // for exactly this shape of single-thread-owned fixed buffer (`euclidBuf`/`tuttiRankBufA` above).
    private struct EuclideousEchoCycle {
        var pitchCount = [Int](repeating: 0, count: 16)    // strike j's own pitch count (0 = never struck)
        var pitches = [Int](repeating: 0, count: 16 * 9)   // strike j's pitches at [j*9 ..< j*9 + pitchCount[j]]
        var ranks = [UInt8](repeating: 0, count: 16 * 9)   // MIX ROWS: each pitch's pool rank in the SOURCE lane's pool (so a SHADOW / ECHO follower draws the note on the rank it came from, whatever its own pool holds)
        var count = 0                                       // how many of the 16 strike slots are filled so far
        // ANSWER v2 (2026-11-06): the SOURCE lane's own note POOL, ascending, captured once per cycle (the follower's own pool is a different buffer at its strike time), so PITCH MIRROR can read the source pool's note at rank N+1−r. Window-granular (captured at the cycle's first strike).
        var pool = [Int](repeating: 0, count: 128)
        var poolCount = 0
        mutating func capturePool(_ notes: ArraySlice<(note: Int, vel: UInt8)>) {
            let n = min(128, notes.count); let base = notes.startIndex
            for i in 0..<n { pool[i] = notes[base + i].note }
            poolCount = n
        }
        mutating func reset() { count = 0; for i in 0..<16 { pitchCount[i] = 0 } }
        mutating func append(count pc: Int, from src: [Int], ranks srcRanks: [UInt8]) {
            guard count < 16 else { return }
            let k = max(0, min(9, pc))
            for i in 0..<k { pitches[count * 9 + i] = src[i]; ranks[count * 9 + i] = i < srcRanks.count ? srcRanks[i] & 0x0F : 0 }
            pitchCount[count] = k
            count += 1
        }
        /// Allocation-free: calls `body` once per pitch of strike `j` (nothing if `j` is out of range or unstruck).
        func forEachPitch(_ j: Int, _ body: (Int, UInt8) -> Void) {
            guard j >= 0, j < 16, j < count else { return }
            for i in 0..<pitchCount[j] { body(pitches[j * 9 + i], ranks[j * 9 + i]) }
        }
    }
    // Four DISTINCT instances (`repeating:` would share one set of inner arrays across all four, and the first write to each would copy them on the render thread).
    private var euclideousEchoCurrent = (0..<4).map { _ in EuclideousEchoCycle() }
    private var euclideousEchoLast = (0..<4).map { _ in EuclideousEchoCycle() }
    private var euclideousEchoCycleNum = [Int64](repeating: Int64.min, count: 4)
    /// §4.2/§9.6: how many hits THIS lane (as a follower) has struck under ECHO so far this transport run —
    /// "j, 0 for the first hit." Reset on every transport edge alongside the cycle buffers above.
    private var euclideousEchoFollowerJ = [Int](repeating: 0, count: 4)
    private func fillSrcFromPool(_ cell: SnapCell, _ pool: NotePool) {
        srcNoteCount = 0
        let c = pool.srcCount(for: cell)
        for k in 0..<c where srcNoteCount < srcNoteBuf.count {
            let n = pool.srcAscending(k, for: cell)
            srcNoteBuf[srcNoteCount] = (Int(n), pool.velocity(n)); srcNoteCount += 1
        }
    }
    // EUCLIDEOUS PAGE REWORK (2026-10-07): the riff's own note-picking source is a SEPARATE pool from the
    // lanes' own (`srcNoteBuf` above) — read via an EXPLICIT chanMask (not `for: cell`, which reads the
    // cell's own resolved receiver fields — those belong to the lanes' source). Mirrors `fillSrcFromPool`
    // exactly, just keyed by a raw chanMask instead of a SnapCell. `chanMask == 0` (KEY mode, or no doc
    // receivers) naturally yields `c == 0` — an honest empty pool, no separate guard needed.
    // RIFF'S OWN POOL (Paul 2026-10-09, ferry §2.4 — supersedes the 2026-10-07/08 "follows lane 1" design):
    // the actual AUDIO resolution of a useRiff-on lane no longer reads this buffer at all — each lane now
    // resolves the shared riff SHAPE against its OWN per-lane pool directly (`laneNotes(lineIndex)`/
    // `laneCount(lineIndex)`, the SAME per-lane buffer its own MIDI IN/KEY/CHORDS I/O-tab choice already
    // fills — see the `if useRiff {` block in `case .euclid:`). This buffer is now DISPLAY-ONLY — still
    // filled, per render, by copying lane 0's own resolved pool (see the riff-fill block below), purely to
    // feed `euclideousRiffLiveNotes` (a kept-but-currently-unrendered "show the resolved note" readout) —
    // nothing in the audible path depends on it being lane 0's view specifically anymore.
    private var riffSrcNoteBuf = [(note: Int, vel: UInt8)](repeating: (0, 0), count: 128)
    private var riffSrcNoteCount = 0
    // PER-LANE I/O (Paul 2026-10-08): each Euclideous lane independently resolves MIDI IN / KEY / CHORDS — this
    // ONE GLOBAL RIFF/NOTE SOURCE (Paul 2026-10-12, second same-day ferry) — SUPERSEDES the old per-lane
    // (0...3) buffers entirely: every lane now reads the SAME pool, built once per cell-render from the
    // page's single resolved source (MIDI IN / CHORD / KEY), not 4 independently-sourced ones. Fills the
    // buffer from the LIVE pool by an explicit chanMask — mirrors the old `fillRiffSrcFromPool`/the retired
    // per-lane `fillLaneSrcFromPool` exactly, just one shared buffer instead of 4. Only ever consulted for
    // Euclideous's own reserved row (`laneCount`/`laneNotes` gate this) — every other `.euclid` cell in the
    // grid keeps reading the single shared `srcNoteBuf`/`srcNoteCount` exactly as before this feature.
    private var globalSrcBuf = [(note: Int, vel: UInt8)](repeating: (0, 0), count: 128)
    private var globalSrcCount = 0
    // SOURCES STACK ferry (2026-10-26): the MIDI and KEY source layers (CHORDS reuses `chordPoolScratch`), merged
    // into `globalSrcBuf` by `euclideousBuildSourceStack`. Preallocated — no render-thread allocation.
    private var midiLayerBuf = [(note: Int, vel: UInt8)](repeating: (0, 0), count: 128)
    private var keyLayerBuf = [Int](repeating: 0, count: 128)
    // MIDI IN OCTAVES (2026-11-01): the IGNORE fold's output — at most 12 notes (one per pitch class), 16 slots. Filled by `mergeStack` / `mergeCanonStack` right before the builder reads it (the history stays raw).
    private var midiFoldBuf = [(note: Int, vel: UInt8)](repeating: (0, 0), count: 16)
    // MIDI IN ROOT (2026-11-01): the latched root transpose `t` (semitones) and the root note it came from (-1 = none since load). ENGINE state, not document state: never saved, never an undo step. Held by the render thread; the 30 Hz status poll reads plain Ints (like the other status fields).
    private var euclideousRootT = 0
    private var euclideousRootNote = -1
    // Sources panel v2 §2.10: the PICK layer — the resolved plan's `pickNotes` (≤16) copied into this fixed buffer
    // once per window (no render-thread allocation; the snapshot's `pickNotes` array is bounded ≤16, like busChannels).
    private var pickLayerBuf = [Int](repeating: 0, count: 16)
    private var keyLayerCount = 0
    private var euclideousMidiLastNonEmptySample: Int64 = .min / 2   // §0.2 grace clock; "long ago" at start
    private var euclideousStackMidiPlaying = false                   // this window's MIDI-PLAYING (with release grace)
    /// §a8b: the Euclideous row had a legitimate SOURCE this window (live MIDI held, OR a generative KEY/CHORDS/PICK
    /// source, OR a held/latched pool, OR a canon-delayed lane still due output) — i.e. the per-window guard below
    /// let the row produce. The Kernel's PLAYING silence-leak net reads this: Euclideous is a GENERATOR, not only a
    /// live-input processor, so a KEY/CHORDS pattern legitimately sustains voices with an EMPTY live pool — treating
    /// that as a stuck note (the net's original processor-only premise) force-closed real notes every debounce
    /// (Paul's reel "long notes", every 2 bars, 2026-10-31). Read-only by the Kernel right after `process` returns.
    private(set) var euclideousSourcePresent = false
    // §2.9 status, published to the UI by `euclideousSourceStatus()` (read-and-copied on the main thread).
    private let euclideousStatusMidiNotes = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 8)
    private var liveMidiStatusScratch = [UInt8](repeating: 0, count: 8)   // RENDER→MAIN (2026-12-14): render-only — the source stack writes the held MIDI notes here (an `inout [UInt8]`), then they are copied into the buffer above
    private var canonMidiStatusScratch = [UInt8](repeating: 0, count: 8)   // CHORD CANON: a delayed lane's merge writes its MIDI-status bytes here, so it never clobbers the live merge's status
    // CHORD CANON, all sources (2026-10-31): the history of the pool's live layers (MIDI IN, PICK, KEY) a delayed lane reads `d` beats back, on the ELAPSED clock (beats since the transport started — it keeps counting through a host loop
    // or seek). The one piece of canon state; reset at a transport edge, a reset and a scene flush. See CanonHistory.swift.
    private var canonHistory = EuclideousCanonHistory()
    private var canonElapsedAccum = 0.0          // elapsed beats at the START of the next window (advanced once a playing window)
    private var canonWinElapsed = 0.0            // …at the start of THIS window
    private var canonMidiBuf = [(note: Int, vel: UInt8)](repeating: (0, 0), count: EuclideousCanonHistory.midiCap)
    private var canonPickBuf = [Int](repeating: 0, count: EuclideousCanonHistory.pickCap)
    private var canonKeyBuf = [Int](repeating: 0, count: 12)
    private var canonBufChord = Int.min          // what the shared pool buffer holds when `chordPoolStep` is the dirty key: a delayed lane's chord step …
    private var canonBufEntry = Int64.min        // … and its history entry (-1 = none: waiting)
    // POOL ferry status (per lane, written where POOL NOW samples the pool, read by the UI's 30 Hz poll): the two highest notes (TOP 2 / TOP stay right past 16 notes), the lane's effective sources (bit n = source n on), the pedal and KEEP, and the
    // ranks the lane's last hit struck.
    /// How many times the stacked pool function has run, ever (POOL ferry 3.4: the builds a session costs; tests read the difference across a window).
    private(set) var poolBuildCount = 0
    private func resetCanonClock() {
        for i in 0..<4 { laneStat.played[i] = 0 }
        canonElapsedAccum = 0; canonWinElapsed = 0; canonHistory.reset(); canonBufChord = .min; canonBufEntry = .min
        for i in 0..<4 { euclideousLoopOriginSet[i] = false }   // RIBBON SETTINGS §9.2: the loop's k-origin is an advOrd, which restarts with the walk at a transport edge / reset / scene flush
        for i in 0..<4 { euclideousRiffWalkOffset[i] = 0; euclideousRiffContinueHeldCol[i] = -1 }   // RIBBON SETTINGS §7.4: the CONTINUE walk offset resets on a transport stop / reset / scene flush
    }
    // INPUTS + HARMONY §2.9: the source of each of the first 16 notes in the shared pool buffer (0 MIDI · 1 CHORDS · 2 PICK · 3 KEY) and which sources the build had lit (bit 0 MIDI playing · 1 CHORDS · 2 PICK · 3 KEY) — written by EVERY build (live, lane, canon),
    // read where the lane's status is written. Fixed-size, no allocation.
    private var bufSources = [UInt8](repeating: 0, count: 16)
    private var bufLitBits: UInt8 = 0
    private var euclideousStatusMidiCount = 0
    private var euclideousStatusMidiPlaying = false
    private var euclideousStatusChordsLit = false
    private var euclideousStatusChordsRest = false
    private var euclideousStatusKeyLit = false
    private var euclideousStatusKeyAdded = 0
    // Sources panel v2 §5.9/§7: the per-source added counts, the pool dropped total, PICK's status, and lane-1's
    // first ≤8 pool notes with each note's source (fixed buffers; the getter slices them on the main thread).
    private var euclideousStatusPickLit = false
    private var euclideousStatusMidiAdded = 0
    private var euclideousStatusChordsAdded = 0
    private var euclideousStatusPickAdded = 0
    private var euclideousStatusDropped = 0
    private let euclideousStatusPoolNotes = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 8)
    private let euclideousStatusPoolSources = EuclideousLiveBuffer<UInt8>(repeating: 0, count: 8)
    private var euclideousStatusPoolCount = 0
    private var euclideousListenOrderScratch = [Int](repeating: 0, count: 32)   // the LISTEN processing order for the row being emitted (see `euclideousListenProcessingOrderInto`)
    // Per-hit working arrays, allocated ONCE here. They used to be `[T](repeating:count:)` locals — a heap allocation each, per hit, on the render thread (invariant 3). `takeScratch` moves one out (so it is uniquely owned and
    // writes never copy) and re-zeroes it; the caller's `defer` puts it back. Never nested: a hit takes each at most once, and no hit runs inside another.
    private var chordPoolScratch = [Int](repeating: 0, count: 8)   // the CHORDS note source's chord, built once per window (`chordSeqNotesInto`)
    private var hitRanks = [Int](repeating: 0, count: 16)   // 16 = the POLY grid's width; MONO fills and reads the first 8 only
    private var polyHitTimes = [Double](repeating: 0, count: 130)   // POLY RIFF: the scan's times of the next hits (one scan per hit; up to 16 steps × EVERY 8 + 1)
    private var hitPitchPolyBeats = [Double](repeating: 0, count: 9)   // POLY RIFF: a poly note's own ring length in beats (0 = the ordinary gate rule)
    private var hitPitches = [Int](repeating: 0, count: 9)
    private var hitPitchVel = [UInt8](repeating: 0, count: 9)
    private var hitPitchGate = [Double](repeating: 0, count: 9)
    // THE NINE PORTS (2026-10-26): each merged pitch's own bus (the bit index of its port — a riff pitch the lane's RIFF port, a notes pitch its NOTES port); -1 only before a slot is filled.
    private var hitPitchBus = [Int](repeating: -1, count: 9)
    private var hitCachedPitches = [Int](repeating: 0, count: 9)
    private var hitCachedVels = [UInt8](repeating: 0, count: 9)
    private var hitCachedBus = [Int](repeating: -1, count: 9)
    private var hitCachedGates = [Double](repeating: 0, count: 9)
    private var hitMaskBuf = [Bool](repeating: false, count: 16)
    private var legatoMatched = [Int](repeating: -1, count: 9)
    private var legatoNewPitch = [Int8](repeating: -1, count: 9)
    private var legatoNewBus = [Int16](repeating: -1, count: 9)   // ALT §6.3: the group each newly-tracked legato pitch opened on
    private var legatoNewSlots = [Int16](repeating: -1, count: 9 * 8)
    private var legatoNewSlotCount = [UInt8](repeating: 0, count: 9)
    private var hitPitchRank = [UInt8](repeating: 0, count: 9)   // MIX ROWS: each pitch's POOL rank (1…8, 0 = none) — rides with its pitch through the hocket remap, TRADE and every deferred strike
    private var hitPitchRaw = [Int](repeating: 0, count: 9)   // ANSWER TRADE: each pitch BEFORE the lane's own card-back octave and out-transpose — what another lane re-voices through its own
    private var hitPitchOuts = [UInt8](repeating: 0xFF, count: 9)   // CARD BACKS: a pitch's own output set when it differs from its part's (a note-collision slot); 0xFF = the part's mask
    @inline(__always) private func takeScratch<T>(_ store: inout [T], count: Int, filledWith value: T) -> [T] {
        var a: [T] = []
        swap(&a, &store)
        if a.count != count { a = [T](repeating: value, count: count); return a }   // only if a scratch was ever not handed back; allocates, never crashes
        for i in 0..<count { a[i] = value }
        return a
    }
    // SOURCES STACK ferry (2026-10-26): the Router's own `sortGlobalSrc` / `fillGlobalSrcFromPool` were replaced by
    // the shared free functions `euclideousStackSort` / `euclideousFillPoolLayer` (Derivations.swift) — the stacked
    // pool's single sort + layer-fill, so the merge and the layer buffers share ONE implementation.
    // TICK DEDUP, keyed per (row, slot) not just per row (Paul 2026-10-05, fixing the timing smear investigated
    // and left open on 2026-10-03: "`lastTick[row]` is a SINGLE scalar SHARED across every line on this row —
    // safe for one real line; a known limitation for 2+ real lines sharing a row across a window boundary").
    // EUCLID's up-to-4-lines-per-row design (the ONLY `iterateTicks` caller that invokes it more than once per
    // row in a single render — ARP/RIFF/RATCHET-ALL/HOCKET each call it exactly once per row) meant two real
    // lines on the same row shared ONE dedup scalar: when one line's tick advanced it past a tick the OTHER
    // line hadn't reached yet, the other line's catch-up fire computed its `sampleOf` conversion in a LATER
    // window's frame, landing roughly one render-window late — never a stuck note (every strike still gets a
    // valid on/off pair), just smeared timing. `tickDedupSlotsPerRow` matches EUCLID's fixed 4-line count;
    // every OTHER caller passes the default `lineIndex: 0`, landing on slot 0 of its row — the SAME single
    // scalar-per-row behaviour as before, byte-identical.
    private static let tickDedupSlotsPerRow = 4
    private var lastTick = [Int64](repeating: -1, count: Snap.rows * Router.tickDedupSlotsPerRow)
    /// Reset every tick-dedup slot for ONE row (all `tickDedupSlotsPerRow` lines) — the per-row flush/transition
    /// edges that used to do a single `lastTick[row] = -1`.
    private func resetTickDedup(row: Int) {
        guard row >= 0 else { return }
        let base = row * Router.tickDedupSlotsPerRow
        for s in 0..<Router.tickDedupSlotsPerRow where base + s < lastTick.count { lastTick[base + s] = -1 }
    }
    /// Reset every tick-dedup slot for EVERY row — the whole-grid flush edges that used to do
    /// `for r in lastTick.indices { lastTick[r] = -1 }` (still correct post-widening on its own, since
    /// `.indices` adapts to the new size, but factored here so callers that paired it with a row-SIZED loop
    /// over `strumProgress`/`lastGenStep` in the SAME `for` don't silently go out of bounds now that `lastTick`
    /// is 4× longer than those two arrays).
    private func resetAllTickDedup() {
        for i in lastTick.indices { lastTick[i] = -1 }
    }
    // Per-row: the absolute column-step a window-scan GENERATOR (burst/cascade/drone/shift/humanize) last emitted in.
    // On a column's FIRST window it differs from the current step → scan from colStart so the DOWNBEAT (and any pulse
    // in [colStart, mWinStart)) fires once instead of being dropped at the boundary. (Paul 2026-08-18)
    private var lastGenStep = [Int64](repeating: Int64.min, count: Snap.rows)
    private var soloEmitterMask: UInt8 = 0
    private var currentInputRecv: Int8 = -1
    // receiver strip LATCH: while a receiver is armed (bit set), its subscribers read a FROZEN pool (the
    // captured chord) instead of the live one — the Kernel maintains the frozen pools + hands them in.
    private var latchMask: UInt8 = 0
    private var latchedPools: [NotePool] = []
    private var receiverDisabledMask: UInt8 = 0            // INPUT ENABLE: bit i = receiver i not listening (door closed)
    private let emptyPool: NotePool = { let p = NotePool(); p.rebuildSorted(); return p }()   // a disabled door's cells read this
    // HOLD/LATCH (Paul 2026-10-20): Euclideous's OWN page-level pool, derived each render from `livePool` —
    // genuinely analogous to a door's `latchedPools` entry (reuses the SAME `NotePool.captureFiltered`/
    // `latchAddStep` primitives, Derivations.swift), but owned directly by Router (like the note tracker
    // above), not Kernel: there's no arm gesture here, just a pure function of (this render's resolved
    // `euclideousHoldLatchMode`, this render's `livePool` — for HOLD that includes when its keys came up). ONE instance (Euclideous has one global pool, not
    // 4 per-door ones). `euclideousHoldLatchPrevHeld` is `latchAddStep`'s own caller-owned rising-edge state
    // (fixed 128-entry array, allocated once — render-thread safe, no per-tick allocation).
    private let euclideousHoldLatchPool = NotePool()
    var euclideousHoldKept: Int { euclideousHoldLatchPool.count }      // the notes HOLD or LATCH keeps, for the kernel's free-run clock
    private var euclideousHoldLatchPrevHeld = [Bool](repeating: false, count: 128)
    private var euclideousHoldLatchPrevMode: EuclideousHoldLatchMode? = nil
    /// The pool a cell reads: its receiver's frozen LATCH pool when armed (which STILL feeds while the door is
    /// disabled — the point of "close the door, keep the room"); else, if the door is DISABLED (not listening),
    /// nothing; else the live pool. A row-fed cell (recv −1) always reads live (its root's latch reaches it via
    /// parentSoundingNote). Mute is handled upstream (the cell's match-nothing filter kills even the frozen read).
    private func effectivePool(for cell: SnapCell, live: NotePool) -> NotePool {
        let r = cell.resolvedReceiver
        if r >= 0 {
            if latchMask & (1 << UInt8(r)) != 0, Int(r) < latchedPools.count { return latchedPools[Int(r)] }
            if receiverDisabledMask & (1 << UInt8(r)) != 0 { return emptyPool }   // not armed + not listening → silent
        }
        return live
    }

    private var strumProgress = [Int](repeating: 0, count: Snap.rows)   // strum notes emitted this column, per row
    private var prevForcedStep = Int.min   // last musical STEP seen while a column is HELD → re-arm strum each step (Paul 2026-08-15)

    // THE TAIL (AcceptanceCriteria-tail-era-delay-echo §0): ECHO repeats fire at FUTURE beats, so — unlike the pure
    // derived engine — they can't be re-derived from the current column (the cell isn't visited once the playhead
    // leaves, and a released chord leaves no pool). Each DRY strike REGISTERS an activation here; `drainEchoTails`
    // emits its due repeats every window, column-independent (tails ring out past the column AND past release). A
    // NEW sanctioned mutable-state exception: cleared on EVERY transport/scene/panic/latch edge + reset + a beat
    // discontinuity, so tails die on stop (v1) and never leak (the fuzz `quiescent` check guards it).
    private struct EchoTail {
        var active = false
        var onset: Double = 0        // musical beat of the dry strike (echo k at onset + (k + offset)·timeBeats)
        var note: UInt8 = 0
        var rank: UInt8 = 0          // MIX ROWS: the dry strike's pool rank, so a deferred repeat is drawn on the row it came from
        var vel: UInt8 = 0           // the DRY velocity; echo k = vel · feedDelay · decay^(k-1)
        var busMask: UInt8 = 0
        var outsOverride: UInt8 = 0xFF   // CARD BACKS: a collision slot's own output set (0xFF = none: resolve from the part's mask)
        var outsExclude: UInt8 = 0       // EMITTER RATCHET: outputs this hit's emitter ratchets took over — a tail with no explicit set follows the part's routing WHEN IT FALLS DUE, less these (0 = none)
        var outsOnly: UInt8 = 0x0F       // EMITTER RATCHET: …and only these (an output's own ratchet strikes: that output, if the part is still routed to it when they fall due)
        var timeBeats: Double = 0.5
        var repeats: Int = 0         // 1…16
        var feedDelay: Double = 0.7  // input send — first echo level
        var decay: Double = 0.5   // regeneration — decay ratio between echoes
        var offset: Double = 0       // ±0.33 nudge off the grid
        var pitch: Int = 0           // semitones per successive echo
        var gateBeats: Double = 0.25
        var lane: Int8 = -1          // LANE SOLO (2026-10-21): the Euclideous lane that pushed this tail (−1 = none) — so a solo can drop ITS pending repeats
        // RATCH LENGTH ferry (2026-11-15): an emitter-ratchet strike tail is tagged with its OUTPUT and its HIT beat, so a later emitter hit on that output can CHOKE this tail's still-pending strikes (the LENGTH 2/3/4 spill) — per output, without touching any other output's tails. −1 = not an emitter-ratchet tail (an ordinary ROLL/RUN deferred strike): never choked.
        var emitterOut: Int8 = -1
        var emitterHitBeat: Double = 0   // the beat of the HIT that pushed it — the choke cancels only tails from an EARLIER hit, so two lanes hitting one output at the same beat never cancel each other's strikes
        var endsOnNext = true            // GATE TAB §2.4: the strike in flight's `euclideousStrikeEndsOnNext` when the tail was pushed
        var shift: Double = 0            // EMITTER TOGGLES §2.2: how much of `onset` is FEEL and NUDGE — a strike belongs to the side of the line its own beat is on
        var hitBeat: Double = 0          // STRIP OUTPUT: the beat of the hit that pushed this tail — its strikes' roll records carry their lag from it
        var kitRank: UInt8 = 0           // KIT GRID PLAY §5.1: the second drum's kit rank for this tail's strikes (0 = none)
        var secondDrum = false           // DRUM SWAP VISUAL §1: this tail's strikes are the second drum's (a swap/layer note's deferred flam-main / roll / ratchet strikes) — the drain marks the roll record
    }
    private static let echoTailCap = 256
    private var echoTails = [EchoTail](repeating: EchoTail(), count: Router.echoTailCap)
    private var echoLoNow: Double = 0          // DRUM RATCH ON THE LANES: this window's drain start, for the lane ratchets' own pass at its end
    private var echoPrevMEnd: Double = .nan   // last window's musical end — a large gap ⇒ a seek/loop discontinuity

    // THE FLOOD GOVERNOR (incident 2026-08-08: a runaway ECHO×HARM patch fed thousands of ev/s and wedged the
    // downstream synths). A hard per-EMITTER note-on cap per BEAT — overflow DROPS (counted), so we stay a good
    // citizen at our wire beneath every synth's allocator floor. Offs are NEVER capped (no stuck notes). Bounded,
    // visible (the cog HEALTH counter), never silent-failing. Reset each beat + on transport reset.
    static let floodCapPerBeat = 48           // dev-tunable; ~48/beat/emitter ≈ 384 ev/s total @ 120bpm
    // REVIEW FIX 2026-10-23: a Euclideous lane's strikes (its notes, and the echo-ring tails of its RATCH) count against their OWN, larger budget. Four lanes on one output at 1/16 with RATCH 4 is 64 note-ons a beat
    // — legitimate, and 48 silently dropped a quarter of them (132 of 516 in a probe). The 8×8 engine keeps the original runaway protection: a separate counter, so neither starves the other.
    static let euclideousFloodCapPerBeat = 160
    private var noteOnsThisBeat = [Int](repeating: 0, count: FourfoldPorts.outputCount)          // per OUTPUT (A–D)
    private var euclideousOnsThisBeat = [Int](repeating: 0, count: FourfoldPorts.outputCount)
    private var lastGovBeat = Int.min
    // MUTE TAB (output mute, 2026-11-02): per-OUTPUT 16-cell mute (bit set = cell SOUNDS) and the cell length in beats (passes × the output's HOME lane's pass), read once per window from the Euclideous row's snapshot.
    // Allocated once and element-mutated per window (no realloc, no render-path allocation). `…Any` false (no muted cell anywhere, the default) ⇒ the gate in `emitOneOutput` is skipped entirely, bit for bit.
    private var euclideousOutputMuteCells = [UInt16](repeating: 0xFFFF, count: FourfoldPorts.outputCount)
    private var euclideousOutputMuteUnitBeats = [Double](repeating: 0, count: FourfoldPorts.outputCount)
    private var euclideousOutputMuteAny = false
    private var gateSceneCells = SIMD4<UInt16>(repeating: 0xFFFF), gateSceneUnits = SIMD4<Double>(repeating: 1)   // EMITTER TOGGLES: the outputs' own cells, while a Controller has one out
    // MUTE TAB: the MUSICAL onset beat of the strike currently being emitted (adversarial review 2026-11-02) — the output-mute gate judges the cell on THIS, not the swing-warped sample beat, so it agrees with the drawn grid and the per-lane mute (both use the musical beat). Set per strike (`strikeChord` / the echo-tail drain, where `tau` is the absolute musical onset); only read when `euclideousOutputMuteAny`.
    private var euclideousStrikeMuteBeat: Double = 0
    // DRUM SWAP VISUAL (2026-11-30, §1): the current drum HIT's second-drum state (set once per swap-active hit around its emit, cleared after) + a per-DEFERRED-strike flag (set by the echo drain from `EchoTail.secondDrum`). `rollNoteStruck` marks the roll record from these.
    private var euclideousHitSwapActive = false    // a swap/layer-active drum hit is being emitted
    private var euclideousHitSwapWhole = false     // SWAP ⇒ every note of the hit is the second drum (the pool is all swapNote); LAYER ⇒ only the swapNote pitch
    private var euclideousHitSwapNote = -1          // the lane's swap note (LAYER: the pitch to mark)
    /// STRIP OUTPUT (Paul 2026-12-09): the musical beat of the hit whose strikes are being emitted — set before each tick's body (`iterateTicks`), per
    /// pad-repeat strike, and from an echo tail when it drains; `rollNoteStruck` records each strike's lag from it. A plain scalar (render-safe).
    private var euclideousStrikeHitBeat: Double = 0
    /// STRIP OUTPUT review (2026-12-10): the FEEL / NUDGE shift of the strike in flight — `strikeChord` sets it (its `tau` is unshifted); the drain sets 0
    /// (a tail's onset already carries the shift). The lag includes it, so a shifted hit's every strike — immediate or deferred — points back to ONE hit beat.
    private var euclideousStrikeShiftBeats: Double = 0
    private var euclideousStrikeSecondDrum = false // a deferred strike (flam main / roll) that is the second drum's
    // KIT GRID PLAY §5.1 (Paul 2026-12-12): the KIT rank (1…8) of the second-drum pass entry the current hit plays (0 = none — FILL, a hold preview, no second
    // drum, an ALT NOTE override), and the same for a deferred strike (from `EchoTail.kitRank`). `rollNoteStruck` stamps it on a second-drum record. Plain scalars.
    private var euclideousHitKitRank: UInt8 = 0
    private var euclideousStrikeKitRank: UInt8 = 0
    private(set) var floodDropped = 0          // session total surfaced to HEALTH ("dropped N this session")

    private var echoTailsActive: Bool { echoTails.contains { $0.active } }
    private func clearEchoTails() { for i in echoTails.indices { echoTails[i].active = false }; echoPrevMEnd = .nan
        if ccPendingAny { for i in ccPending.indices { ccPending[i].active = false }; ccPendingAny = false } }   // CC PARTS: a deferred hit goes with the deferred note it belongs to
    private func pushEchoTail(onset: Double, note: UInt8, vel: UInt8, rank: UInt8 = 0, busMask: UInt8, outsOverride: UInt8? = nil, outsExclude: UInt8 = 0, outsOnly: UInt8 = 0x0F, timeBeats: Double, repeats: Int,
                              feedDelay: Double, decay: Double, offset: Double, pitch: Int, gateBeats: Double, emitterOut: Int8 = -1, emitterHitBeat: Double = 0, shifted: Double = 0) {
        guard repeats > 0, timeBeats > 0, busMask != 0 else { return }
        var slot = -1
        for i in echoTails.indices where !echoTails[i].active { slot = i; break }
        if slot < 0 {                                    // budget: ring full → evict the OLDEST (smallest onset)
            var oldest = 0
            for i in echoTails.indices where echoTails[i].onset < echoTails[oldest].onset { oldest = i }
            slot = oldest
        }
        // DRUM SWAP VISUAL §1: a tail pushed during a swap-active drum hit is the second drum's when its note matches (SWAP ⇒ the whole hit; LAYER ⇒ the swapNote) — so a flam-main / roll / ratchet deferred strike draws hollow in the roll too.
        let secondDrum = euclideousHitSwapActive && (euclideousHitSwapWhole || Int(note) == euclideousHitSwapNote)
        echoTails[slot] = EchoTail(active: true, onset: onset + euclideousStrikeFeelBeats + euclideousNudgeForBus(busMask), note: note, rank: rank, vel: vel, busMask: busMask, outsOverride: outsOverride ?? 0xFF, outsExclude: outsOverride == nil ? outsExclude : 0, outsOnly: outsOverride == nil ? outsOnly : 0x0F,   // DRUM GRID §3.5 + MIX DRUMS §2: a tail pushed during a FEEL/NUDGE-shifted drum hit carries the same per-bus shift (0 outside a drum hit ⇒ byte-identical)
                                   timeBeats: timeBeats, repeats: min(16, repeats), feedDelay: feedDelay,
                                   decay: decay, offset: offset, pitch: pitch, gateBeats: gateBeats,
                                   lane: euclideousStrikeLane,
                                   emitterOut: emitterOut, emitterHitBeat: emitterHitBeat, hitBeat: euclideousStrikeHitBeat, secondDrum: secondDrum)   // RATCH LENGTH: tag an emitter-ratchet strike tail with its output + hit beat (for the per-output choke)
        echoTails[slot].endsOnNext = euclideousStrikeEndsOnNext   // GATE TAB §2.4
        echoTails[slot].shift = shifted + euclideousStrikeFeelBeats + euclideousNudgeForBus(busMask)   // EMITTER TOGGLES §2.2 (`shifted`: what the caller had put into `onset` already)
        echoTails[slot].kitRank = secondDrum ? euclideousHitKitRank : 0   // KIT GRID PLAY §5.1: a deferred strike of the second drum keeps its pass entry's rank
        // GATE TAB (review 2026-12-09): a deferred NEXT strike keeps its ∞ — `drainEchoTails` opens it with `offSample .max`, so the part's next note, a lane mute / disable sweep
        // (`euclideousEndNextHolds`, which looks for `.max`) and the edges end it. (A finite stand-in once slipped past those sweeps and rang until the transport stopped.)
    }
    /// RATCH LENGTH ferry (2026-11-15) §3.3 — the per-output CHOKE: a new emitter hit on output `x` (at musical beat `b`) cancels the still-pending ratchet strikes that an EARLIER hit left on `x` (the LENGTH 2/3/4 spill), on that output ONLY.
    /// A tail is truncated to the strikes that fall strictly before `b`; if none do, it is retired. Tails from the SAME hit beat (two lanes on one output at one beat) are left alone, and every other output's tails are untouched.
    /// Only ever called when `emitterSpillAny` (a ½/1 document never reaches here, so the engine stays byte-identical); the drain has already fired this window's due strikes, so this truncates FUTURE-window strikes (sub-window spill is accepted, like the rest of this engine).
    private func chokeEmitterTails(output x: Int, hitBeat b: Double) {
        let xs = Int8(x)
        for i in echoTails.indices where echoTails[i].active && echoTails[i].emitterOut == xs && echoTails[i].emitterHitBeat < b - 1e-6 {
            let e = echoTails[i]
            var keep = 0
            for k in 1...e.repeats {
                if e.onset + (Double(k) + e.offset) * e.timeBeats < b - 1e-9 { keep = k } else { break }   // strike k fires at onset + (k+offset)·timeBeats
            }
            if keep == 0 { echoTails[i].active = false } else { echoTails[i].repeats = keep }
        }
    }

    // reset() arrives on the CONTROL thread (the AU's @objc reset:, e.g. AUM disabling the plugin) — which can race
    // the render thread already inside process()/flushMod, so mutating the render-state arrays here corrupted the
    // Swift-Array refcounts → a malloc double-free crash (device 2026-08-10). So reset() only RAISES A FLAG; the
    // actual clear runs at the top of process() on the render thread, where it can't race. If no render follows
    // (teardown), nothing is left to clear anyway.
    private var pendingReset = false
    func reset() { pendingReset = true }
    /// MIDI IN ROOT (§2.5): the latched transpose is maintained in STOPPED windows too — it is a property of what the player holds, not of the transport (a key pressed and released before PLAY still sets it; INPUTS + HARMONY: tracked whatever any lane's mode, never cleared here; only a load clears it).
    /// The playing path (`process()`'s window-top clear and the per-window update after `fillMidiLayer`) does the same job with the HOLD / LATCH pool; here those modes keep what they hold (they capture only in playing windows).
    private func updateRootWhileStopped(box: SnapshotBox, pool: NotePool) {
        guard let proc = box.euclideousParams, proc.value.euclideousHoldLatchMode == nil else { return }
        let mask = proc.value.globalSrcChanMask
        let c = pool.srcCount(chanMask: mask, cableMask: 0b1111)
        guard c > 0 else { return }
        var lowest = Int.max
        for k in 0..<c { lowest = min(lowest, Int(pool.srcAscending(k, chanMask: mask, cableMask: 0b1111))) }
        euclideousRootNote = lowest
        euclideousRootT = euclideousRootTranspose(lowestHeld: lowest, baseC: euclideousKeyBaseC)
    }
    /// FIRST-HIT-AT-START (Paul 2026-11-30): the Kernel calls this the moment the HOST transport starts after the plugin was
    /// FREE-RUNNING (KEEP PLAYING kept `playing` true the whole time the host was stopped, so the Router never saw a stop edge).
    /// Clearing `wasPlaying` makes the very next `process(playing: true)` detect the play-edge and run its full restart (the
    /// tick dedup, the riff walk, the mask, the canon clock, …) — so the first hit on the first step is NOT deduped against the
    /// free-run's last fired tick (the bug: the free-run's beat-0 hit left `lastTick = 0`, and the host-start window at beat 0
    /// then skipped its own tick 0).
    func forceTransportStartEdge() { wasPlaying = false }

    /// LOADED LANES PLAY (ferry 2026-12-24, §2.3): everything the engine remembers of a run — what has struck, where the walks and holds stand — put back to how a run begins, with every sounding note ended. THE one function for a transport
    /// edge and for a session or preset load: what a stop and start would clear, a load clears too, so a loaded document never plays on what an older one left behind. New per-run state is reset HERE
    /// (`SessionLoadStateTests.testALoadLeavesNothingOfTheOldRunInTheEngine` finds what is not). What the player holds is not the old document's: the keys, and the chord HOLD or LATCH keeps, are not touched here.
    private func forgetRun(out: MIDIEmitter?) {
        allNotesOff(atSample: renderSampleImmediate, out: out)
        resetAllTickDedup(); for r in strumProgress.indices { strumProgress[r] = 0; lastGenStep[r] = Int64.min }
        prevEffColumn = -1
        for i in euclideousRiffStep.indices { euclideousRiffStep[i] = -1; euclideousRiffLastOrd[i] = 0 }   // EUCLIDEOUS RIFF: a fresh play restarts every lane's walk/cursor (Paul 2026-10-06) + the markers/footers ordinal poll (2026-10-12)
        for i in euclideousMaskOrd.indices {   // EUCLID MASK (Paul 2026-10-10): §2.5, "the global reset sets the mask to step 1, clears CLIMB/SWELL, and reseeds CHANCE" — step 1 = ordinal 0; CHANCE's seed is derived from this ordinal, so resetting it IS reseeding CHANCE, no separate mechanism needed.
            euclideousMaskOrd[i] = 0; euclideousMaskOctUp[i] = true
            euclideousMaskClimbOffset[i] = 0; euclideousMaskSwellOffset[i] = 0
            euclideousLastSoundedNote[i] = -1; euclideousLastSoundedVel[i] = 0; euclideousMaskRepeatRemaining[i] = 0
            euclideousLastSoundedCount[i] = 0   // LIT NOTES PLUS THE RIFF (Paul 2026-10-13): the widened REPEAT cache resets alongside its singular predecessor
            euclideousHeldRiffPitch[i] = -1     // NOTES TAB: nothing is held across a fresh play/stop
            euclideousMaskStep[i] = -1   // the UI-pollable position resets alongside the ordinal it mirrors
        }
        for i in 0..<4 { nvHead[i] = 0; nvNew[i] = 0 }   // NOTE VIEW: a fresh play/stop clears any stale queued events, not just future ones (Paul 2026-10-10)
        resetCanonClock()             // CHORD CANON: a run starts at elapsed 0 with an empty history (a held chord is the first entry of the first window)
        resetDrumLive()   // DRUM VELOCITY TAB §2.6: a fresh play/stop starts the live strips over
        walkOriginRhythmBeat = .zero; walkOriginKitBeat = .zero   // LOADED LANES PLAY: where a DRUM lane's velocity and gate rows count from. Set at each step of the lane's own, but a TRADE partner's hit can ask before its first one, and read the old run's
        resetEmitterRatchetOrigin()   // EMITTER RATCHET §2.5: every lane's rhythm origin restarts together at a transport edge — the four counters go back to 0 (a lane's OWN restart, an edit to STEPS / HITS / OFFSET: no)
        lockPrevValid = false; for i in 0..<4 { lockOverrideActive[i] = false }   // LANE LOCK: a fresh play starts at L (the page has applied it) — no override, and the first window may sit on a line
        answerResetRun()   // ANSWER: a run starts at unit 0, phase A, with no lane trading yet
        for i in 0..<4 { euclideousFillOwnerLatches[i].reset() }   // FILL TWO §2.7: a fresh play decides every bar's fill from the host position alone (§2.2)
        euclideousFillRegionNow = nil; euclideousFillDrumHitNow = false; for i in 0..<4 { euclideousFillFlatBar[i] = Int.min; euclideousFillGapsBar[i] = Int.min }   // LOADED LANES PLAY (2026-12-24): stopped inside a fill, the next run took every step for a filled one (OFF let through), and went on with that bar's FLAT rank and GAPS count; a filled drum hit that nobody heard left its flag up, and the next drum to sound lost its rank's velocity
        // LISTEN REBUILT (ECHO, §4.2): a fresh play/stop drops every lane's captured strikes — no
        // stale cycle from a previous run bleeds into the next one. Mirrors every sibling reset above
        // (mutated in place, no re-allocation on the render thread).
        for i in 0..<4 { euclideousEchoCurrent[i].reset(); euclideousEchoLast[i].reset(); euclideousEchoCycleNum[i] = Int64.min; euclideousEchoFollowerJ[i] = 0 }
        for i in 0..<4 { euclideousDrumRepeatNote[i] = -1 }   // DRUM GRID §3.4: no previous hit since the transport start ⇒ REPEAT sounds nothing
        for i in 0..<4 { euclideousDrumRateApplied[i] = 1 }; euclideousDrumRatePrevBeat = Int.min   // DRUM GRID §3.3: a run re-adopts the pad's RATE on its first window
        clearEchoTails()                             // ECHO: transport start/stop kills tails (spec v1)
        flushEuclideousLegato()   // MOD: reset the CC on transport edges
        euclideousStrikeGateBeat = 0; gateCCBeat = 0      // EMITTER TOGGLES: each strike and each CC hit sets its own; nothing of a run is kept
    }

    private func performReset() {
        for i in voices.indices { voices[i].active = false; voices[i].offSample = .max; voices[i].silent = false }
        modeVoicesActive = 0; clearModeRepeats()
        for i in refcount.indices { refcount[i] = 0 }
        for i in euclideousHeldRiffPitch.indices { euclideousHeldRiffPitch[i] = -1 }
        distinctSounding = 0
        wasPlaying = false
        resetEmitterRatchetOrigin()   // EMITTER RATCHET §2.5: a reset is a count origin
        resetCanonClock()             // CHORD CANON: the elapsed clock and the history start over
        euclideousTestLaneActive = -1; euclideousTestCursor = 0; euclideousTestNextSample = 0   // INPUTS TEST: the audition walk restarts cleanly (the next window re-seats it at the window start)
        resetAllTickDedup(); for r in strumProgress.indices { strumProgress[r] = 0 }
        prevEffColumn = -1
        prevBusEnabledMask = 0xFF
        prevFreezeActive = false   // ROW 8 FREEZE: a reset clears the sustain edge
        for i in 0..<4 { meterPeakVel[i] = 0; meterEvents[i] = 0; markCount[i] = 0; withheldCount[i] = 0; soundCount[i] = 0 }
        for i in 0..<FourfoldPorts.outputCount { noteOnsThisBeat[i] = 0; euclideousOnsThisBeat[i] = 0 }; lastGovBeat = Int.min   // FLOOD GOVERNOR: fresh budget on transport reset (floodDropped is a session total)
        for i in overrides.indices { overrides[i] = .nan }
        for i in rampDurationSamples.indices { rampDurationSamples[i] = 0 }   // a reset drops any in-flight ramp too
        overrideGen = .max
        clearEchoTails()
        resetRecorderCapture(full: true)             // RECORDER: a full reset clears the loops
        for i in modLastColumn.indices { modLastColumn[i] = -1; modColumnEntryBeat[i] = 0 }   // MOD: forget the last CC + column, every slot (no reset emit — reset() has no `out`)
        for i in modLastVal.indices { modLastVal[i] = -1 }
        for i in modPrevTarget.indices { modPrevTarget[i] = -1 }
        for i in glideVoices.indices { glideVoices[i] = GlideVoice() }; for i in glideLastColumn.indices { glideLastColumn[i] = -1 }
    }

    // MARK: parameter overrides

    @inline(__always)
    private func slot(for address: UInt64) -> Int? {
        switch address {
        case 0: return 0
        case 1: return 1
        case 100..<116: return 2 + Int(address - 100)
        case 200..<216: return 18 + Int(address - 200)
        case 300: return 34
        default: return nil
        }
    }

    @inline(__always)
    private func over(_ slotIndex: Int, _ fallback: Double) -> Double {
        // The override table is sized for the 16 host-automatable machines (transpose 2+i, i<16; the morph slots 18+i
        // are dead since the morph AU params were removed 2026-09-16).
        // An EPHEMERAL machine (index ≥16, Paul's unlimited-machines model) has no param address → no override,
        // so it uses its own value. Guard the read so a high machine index never traps the render thread.
        guard slotIndex >= 0, slotIndex < overrides.count else { return fallback }
        let v = overrides[slotIndex]
        return v.isNaN ? fallback : v
    }

    /// The per-cell base transpose: the TRANSPOSE param (override slot 2+ci), rounded to a semitone.
    /// Callers ADD the receiver/hold octave addends themselves — those differ per site (the preview/
    /// audition sites deliberately omit the receiver octave), so they must NOT be folded in here.
    private func machineTranspose(_ ci: Int, _ own: Int8) -> Int {
        // Only machines 0..15 have a TRANSPOSE param address (slot 2+ci ∈ 2..17). For an EPHEMERAL machine (ci ≥ 16)
        // slot 2+ci ∈ 18..33 = the MORPH override slots — host automation of a (render-dead) morph param would then
        // silently rewrite this machine's transpose EVERY render. An ephemeral machine has no param address, so it uses
        // its own value (as the `over` comment above already intends but did not enforce). (Paul 2026-08-27)
        guard ci < 16 else { return Int(own) }
        return Int(over(2 + ci, Double(own)).rounded())
    }

    /// A real document edit publishes a fresh snapshot generation → it is the new truth, so drop
    /// the render-side overrides and let the two param routes agree again (§7). Call once per render,
    /// BEFORE applying this render's parameter events.
    func refreshOverrides(forGeneration generation: UInt64) {
        if generation != overrideGen {
            for i in overrides.indices { overrides[i] = .nan }
            for i in rampDurationSamples.indices { rampDurationSamples[i] = 0 }   // a real doc edit is the new truth — drop any in-flight ramp too
            overrideGen = generation
        }
    }

    /// Apply one render-side .parameter/.parameterRamp event. A plain .parameter (rampDurationSampleFrames
    /// ≤1) snaps `overrides[idx]` immediately, same as before. A genuine .parameterRamp arms a linear
    /// interpolation from the CURRENT override to `value`, advanced each render by tickRamps(atSample:) —
    /// so a host-automated sweep draws a ramp instead of a staircase of per-block jumps (§7 second route).
    /// If nothing has overridden this slot yet (no known starting value to ramp FROM), snaps instead of
    /// guessing a baseline.
    func applyParamEvent(_ address: UInt64, _ value: Double, atSample: Int64, rampDurationSampleFrames: UInt32, diag: inout KernelDiag) {
        guard let idx = slot(for: address) else { return }
        if rampDurationSampleFrames > 1, !overrides[idx].isNaN {
            rampFrom[idx] = overrides[idx]
            rampTo[idx] = value
            rampStartSample[idx] = atSample
            rampDurationSamples[idx] = Int64(rampDurationSampleFrames)
        } else {
            overrides[idx] = value
            rampDurationSamples[idx] = 0   // an instant .parameter event supersedes any ramp already in flight at this slot
        }
        diag.paramEventCount &+= 1
        diag.lastParamAddr = Int64(address)
        diag.lastParamValue = value
    }

    /// Advance every in-flight render-side ramp to its value at this render window's start sample.
    /// Called once per render (top of process()), before anything reads `overrides` via `over(_:_:)`.
    private func tickRamps(atSample: Int64) {
        for i in rampDurationSamples.indices where rampDurationSamples[i] > 0 {
            let elapsed = atSample - rampStartSample[i]
            if elapsed >= rampDurationSamples[i] {
                overrides[i] = rampTo[i]
                rampDurationSamples[i] = 0
            } else if elapsed > 0 {
                let frac = Double(elapsed) / Double(rampDurationSamples[i])
                overrides[i] = rampFrom[i] + (rampTo[i] - rampFrom[i]) * frac
            }
            // elapsed <= 0: the ramp's start sample hasn't arrived yet this window (armed mid-block, this
            // IS that block) — leave `overrides[i]` at rampFrom[i], its value since the instant it was armed.
        }
    }

    // Topmost occupied, non-muted cell in a grid column — the single active cell (grid-chaining across
    // cells is retired; a cell's OWN processor chain runs in emitColumnHolds / the tick loop). cells
    // index = column*Snap.rows + row (256 cells = maxCols·rows; Snapshot.swift). Muted cells produce nothing (§6.2).
    @inline(__always)
    private func topCell(in column: Int, _ box: SnapshotBox) -> (row: Int, cell: SnapCell)? {
        let c = ((column % Snap.maxCols) + Snap.maxCols) % Snap.maxCols   // §E: wrap over the full 16-col storage so a 16-wide column reads its OWN cell (not col%8)
        for row in 0..<Snap.rows {
            let cell = box.cells[c * Snap.rows + row]
            if cell.machineIndex >= 0 && !cell.muted { return (row, cell) }
        }
        return nil
    }

    // MARK: voice table

    /// Emit a note-on and register a voice with its scheduled gate-off. Returns the slot, or -1 if
    /// the table is full (the on still sounded; we just can't track its off — capacity is 128).
    @discardableResult
    private func openVoice(note: UInt8, chan: UInt8, cable: UInt8, bus: UInt8,
                           onSample: Int64, offSample: Int64,
                           velocity: UInt8 = 96, out: MIDIEmitter?, silent: Bool = false,
                           bypassRecv: Int8 = -1, meter: Bool = false, rtcHold: Bool = false,
                           euclideousLegato: Bool = false) -> Int {
        guard let out else { return -1 }
        // Claim a slot BEFORE emitting: at capacity we DROP the note (return −1 without emitting) rather
        // than emit an on we can't schedule an off for — an untrackable note would hang. The drop is CLEAN
        // (no off owed → no stuck note). 128 slots covers the normal topologies (incl. finite-lived claim
        // ghosts), but ROW-8 BROADCAST-ALL-16 CAN exceed it (a chord × up to 20 voices/note) → some notes
        // drop silently — the note-hungry all-16 fan is the one path that trips this cap. (corrected 2026-08-27)
        var slot = -1
        openVoiceLater = .max; openVoiceKeepOff = -1
        var onSample = onSample, offSample = offSample
        if !silent, euclideousStrikeMode { let o = savedOffAt[rcIndex(cable, chan, note)]; if o > onSample, o <= onSample + 2 { onSample = o; offSample = max(offSample, o) } }
        if !silent, euclideousStrikeMode || modeVoicesActive > 0 { onSample = takePitch(cable: cable, chan: chan, note: note, bus: bus, at: onSample, out: out); if openVoiceKeepOff >= 0 { offSample = max(onSample, openVoiceKeepOff) } }   // GATE ABS | REL AND OFF §2.5
        if euclideousStrikeMode { slot = modeVoiceSlot(at: onSample, out: out) }
        else { for i in 0..<Router.voiceModeBase where !voices[i].active { slot = i; break } }
        guard slot >= 0 else { floodDropped &+= 1; return -1 }   // a refused strike is COUNTED (HEALTH shows it) — it used to vanish silently

        // §6a CLAIM: a SILENT voice (a muted claimant's reservation) is tracked for exclusivity only —
        // no wire note-on and no refcount, so it can never emit an off or hold a shared channel alive.
        if !silent {
            let idx = rcIndex(cable, chan, note)
            // WIRE ARTICULATION = RESTRIKE (user 2026-08-09, spec `-wire-articulation`): a strike on an ALREADY-
            // sounding (cable,ch,note) emits a clean note-OFF then note-ON at the same timestamp (off first) — a
            // proper re-attack that retriggers mono synths and pairs offs correctly. The refcount is UNCHANGED by
            // the re-articulation off (it governs the true release only), so the note still ends solely at
            // refcount→0 and nothing is left stuck. (MERGE — the old on-only overlap — is the deferred option chip.)
            if refcount[idx] > 0 { out.emit(sampleTime: onSample, cable: cable, 0x80 | chan, note, 0) }
            // MACHINE TAG: hand the reel the sounding cell's DISPLAY hue just before the note-ON, so its piano roll
            // paints each note its machine (no-op on every emitter but the ReelTap). (Paul 2026-08-19)
            if let b = curBox, currentMachineIndex >= 0, Int(currentMachineIndex) < b.machines.count {
                out.markHue(b.machines[Int(currentMachineIndex)].hue)
            }
            out.markLane(Int(euclideousStrikeLane))   // LANE TAG (reel phase 1b): which Euclid lane is striking, for the session tape
            out.markOnset(euclideousStrikeMuteBeat)   // ONSET TAG (reel loops): the beat it is meant for, before FEEL / NUDGE
            out.markCell(currentCellIndex)   // CELL TAG: the PART roll filters to the selected rung per column (Paul 2026-09-03)
            out.emit(sampleTime: onSample, cable: cable, 0x90 | chan, note, max(1, velocity))   // §7 clause 1: note-ons ALWAYS emit
            if refcount[idx] == 0 { distinctSounding += 1 }; refcount[idx] += 1
            // METER-TRUTH (Paul 2026-08-25): a direct-injection note-on (GLIDE) bypasses emitArtic/emitOneBus, so it
            // must light the emitter strip HERE or it sounds invisibly. Opt-in (`meter`) so the normal path — which
            // already meters in emitOneBus — never double-counts. Bus-keyed, same accumulators as §6a metering.
            if meter {
                let bi = Int(bus)
                if bi >= 0 && bi < 4 {
                    let vv = max(1, velocity)
                    if vv > meterPeakVel[bi] { meterPeakVel[bi] = vv }
                    meterEvents[bi] &+= 1
                }
            }
        }

        voices[slot].active = true
        if slot >= Router.voiceModeBase { modeVoicesActive += 1 }
        voices[slot].note = note
        voices[slot].chan = chan
        voices[slot].cable = cable
        voices[slot].bus = bus
        voices[slot].offSample = offSample
        voices[slot].onSample = onSample
        voices[slot].kitAudition = euclideousStrikeIsKitAudition
        voices[slot].silent = silent
        voices[slot].machineIndex = currentMachineIndex   // §2 adoption identity (MACHINE-AND-FACE)
        voices[slot].alt = currentAlt
        voices[slot].vel = velocity                     // §strips-done: for the hold-while-sounding feed
        voices[slot].onBeat = fBeatPos + Double(onSample - fWindowStart) * fBeatsPerSample   // PART ROW ROLL: focusNoteBeat's exact formula
        voices[slot].cellIndex = (currentCellIndex >= 0 && currentCellIndex < Snap.cells) ? Int16(currentCellIndex) : -1   // SEAL sounding gate (Int16 now — was the grid's hard ceiling at Int8's 127)
        voices[slot].bypassRecv = bypassRecv   // BYPASS: tag direct-injection voices so grid/transport flushes skip them
        voices[slot].rtcHold = rtcHold         // RATCHET PATTERN standalone: tag the immortal pass-through sustain (owned by emitColumnRatchetPattern)
        voices[slot].euclideousLane = euclideousStrikeLane   // LANE SOLO: who struck it (stamped unconditionally, so a reused slot's stale tag is always overwritten)
        voices[slot].rollPlan = .min; voices[slot].rollCell = .min
        voices[slot].endsOnNext = false   // GATE TAB §2.4: set by `emitOneOutput` for a plain Euclideous strike (a reused slot's stale tag is always cleared)
        voices[slot].euclideousLegato = euclideousLegato   // GATE FOLLOWS THE RHYTHM: tag the immortal legato hold (owned by reconcileEuclidLegato) — unconditional, so a reused slot's stale tag is always cleared
        voices[slot].glideAnchor = meter && !rtcHold  // GLIDE: `meter` marks glide direct-injection voices (its sole users — see
                                               // the comment above + the Voice.glideAnchor note); tag them so the
                                               // hold-continuity boundary-close skips them. A reused slot always resets
                                               // this (openVoice rewrites every field), so a later non-glide voice is clean.
        return slot
    }










    /// UI-poll read: each of Euclideous's 4 lines' own current riff-advance step index (−1 = not started / useRiff
    /// off). Plain array read, same shape as `riffDrunkPosAt` above — unlike that one, this reports ALL 6
    /// directions through one surface (`euclideousRiffStep` is written on every useRiff hit, not just DRUNK).
    func euclideousRiffPositions() -> [Int] { euclideousRiffStep.copyAll() }   // RENDER→MAIN (2026-12-14): a fresh copy, never the render thread's own storage

    // SEQUENCER PANEL (2026-10-14 ferry §4) — "the step clock always runs," independent of either sequencer's
    // own ON state (ON only gates whether it actually mutes/switches) — so unlike the hit-driven riff/mask
    // polls above, these three are WRITTEN EVERY RENDER WINDOW regardless of whether anything audible is
    // happening, mirroring `currentLanesStep`/`currentRiffsStep`'s own per-window (not per-tick) granularity
    // inside `runEuclidLine`'s call site — a UI poll has no need for tick-level precision, and reusing that
    // same coarseness means the lit UI cell can never show a DIFFERENT step than the one the engine actually
    // used for this window's mute/switch decision. -1 = never rendered yet (no transport activity at all).
    private var euclideousLanesSeqStepLive = -1
    private var euclideousRiffsSeqStepLive = -1
    func euclideousLanesSeqStep() -> Int { euclideousLanesSeqStepLive }
    func euclideousRiffsSeqStep() -> Int { euclideousRiffsSeqStepLive }
    // `euclideousPlayingRiffIndexLive`/`euclideousPlayingRiffIndex()` (the old "editing vs. playing can
    // disagree" indicator, tracking what the RIFFS sequencer would switch to) are DELETED here (2026-10-18
    // adversarial review, following the ferry that dropped the looper and that whole distinction) —
    // confirmed zero remaining callers at every layer (`Kernel`/`MidiSparkAudioUnit`'s own forwarders
    // removed alongside this one).

    /// UI-poll read (Paul 2026-10-12 ferry): each lane's live walk-advance ordinal, for the main-thread
    /// cycle prediction (`euclideousRiffCyclePrediction`, Derivations.swift) — the ordinal this lane's walk
    /// last advanced on (its own `startOrd` baseline for continuing an in-progress FREE walk). Was a 3-field
    /// tuple incl. `drunkPos`/`drunkLastOrd` (DRUNK's own live walk state) — simplified to just the ordinal
    /// once DRUNK was removed from Euclideous's own walk (Paul 2026-10-13 ferry, "Remove").
    func euclideousRiffWalkState() -> [Int64] {
        (0..<4).map { i in i < euclideousRiffLastOrd.count && euclideousRiffLastOrd[i] != .min ? euclideousRiffLastOrd[i] : 0 }   // .min: joined mid-run, no hit yet
    }

    /// NOTE VIEW drain (Paul 2026-10-10 ferry): read-and-clear, FRESH per-lane arrays (never share the
    /// render-written buffers with the poll — same COW/refcount-race avoidance every `drain*` in this
    /// file already follows), oldest→newest, mirroring `drainFocusNotes` exactly. 4 inner arrays (one
    /// per lane), each 0...`noteViewRing` events deep depending on how many that lane posted since the
    /// last drain.
    struct EuclideousNoteViewEventSnapshot: Equatable {
        let onsetBeat: Double
        let durationBeat: Double
        let kind: UInt8
        let notes: [UInt8]
        // WIPE/MARKER TELEMETRY (Paul 2026-10-10 "riff-cell wipes" ferry + the 2026-10-12 riff-grid-markers
        // ferry) — -1 = not a wipe/marker-eligible event. SKIP (ON REST), MUTE, PAUSE, the REPEAT hold, and
        // CHORD's own extra notes all either return before reaching a strike site that sets these or are
        // struck in a separate loop after it, so none of them ever set these. The real-rank strike site and
        // FILL (ON REST, since 2026-10-12 — needed so the riff-grid marker has a row to draw FILL-on-rest at)
        // both DO set them. `column` is the riff STEP actually read (post-LEAP); `rank` is the pool-rank at
        // that step AFTER INVERT and the EUCLID MASK's own MIRROR mode but BEFORE TRANSPOSE/OCT (the
        // real-rank site) or FILL's own first struck pool index, 1-based + TRANSPOSE (the FILL site) — in
        // both cases a value computed purely for picking which shared-grid cell/row to mark, deliberately
        // independent of whatever the actually-struck audio pitch ends up being once OCT is applied on top.
        var column: Int8 = -1
        var rank: Int8 = -1
        // LIT NOTES PLUS THE RIFF (Paul 2026-10-13, second ferry): see `nvHasRiffNote`'s own doc comment.
        var hasRiffNote: Bool = false
        /// POLY RIFF (2026-10-29): how many of `notes` (the leading ones) are the riff's — -1 = not reported (read as 1 when `hasRiffNote`, 0 otherwise: MONO). A POLY chord strikes several riff pitches on one hit.
        var riffNoteCount: Int = -1
        var riffNotes: Int { riffNoteCount >= 0 ? riffNoteCount : (hasRiffNote ? 1 : 0) }
        /// DEBUG DEVICE LOG (walk-tags ferry 2026-10-15): the note-on's moment on the host clock (`CACurrentMediaTime`
        /// timeline) — the window's host time + the onset's sample offset. 0 = unknown (the Kernel only stamps it in
        /// DEBUG builds, and only when the host supplied a valid host time).
        var hostSeconds: Double = 0
        /// PULSE ferry (2026-10-20, §1.3): the velocity each pitch in `notes` actually played with, parallel to `notes` (the value handed to `strikeChord`, after MIX VEL / FX VEL / ACCENT / SWELL / LISTEN
        /// DUCK and ACCENT, 1…127). `vels[0]` is the riff note's when `hasRiffNote`; the rest are the notes layer's (and mask CHORD extras'). Empty on the retired non-Euclideous sites.
        var vels: [UInt8] = []
        /// RESTART TILES ferry (2026-10-22): the riff column whose note this hit struck — `column`, except on a REPEAT hit where it is the repeated note's column (`column` stays the hit's own rest seat). -1 = none.
        var cellColumn: Int8 = -1
        /// the output (bus 0…7) each pitch in `notes` left on, parallel to `notes` — the pitch's own part bus. −1 = this site does not report it (an empty array on the older sites).
        var dests: [Int8] = []
        /// EMITTER RATCHET §3.10: low nibble = the outputs (bit 0…3 = A…D) whose own ratchet ratcheted this hit; high nibble = the outputs where P(index) was a hit but CHANCE failed. 0 = neither (and every site that is not an emitter hit).
        var emitMasks: UInt8 = 0
        /// DRUM RATCH ON THE LANES §3.10: the lane's own ratchets on this hit — bits 0…2 the DRUM's strikes (0 = it did not ratchet), bit 3 CHANCE stopped the DRUM's; bits 4…6 and 7 the same for the KIT.
        var laneRatch: UInt8 = 0
    }
    func drainEuclideousNoteViewEvents() -> [[EuclideousNoteViewEventSnapshot]] {
        var out: [[EuclideousNoteViewEventSnapshot]] = []
        out.reserveCapacity(4)
        for lane in 0..<4 {
            let n = min(Router.noteViewRing, max(0, nvNew[lane])); nvNew[lane] = 0
            var events: [EuclideousNoteViewEventSnapshot] = []
            events.reserveCapacity(n)
            for k in 0..<n {
                let idx = ((nvHead[lane] - n + k) % Router.noteViewRing + Router.noteViewRing) % Router.noteViewRing
                let slot = lane * Router.noteViewRing + idx
                let nbase = slot * Router.noteViewMaxNotes
                let cnt = Int(nvNoteCount[slot])
                let notes = (0..<min(Router.noteViewMaxNotes, cnt)).map { nvNotes[nbase + $0] }
                let vels = (0..<min(Router.noteViewMaxNotes, cnt)).map { nvVels[nbase + $0] }
                let dests = (0..<min(Router.noteViewMaxNotes, cnt)).map { nvDests[nbase + $0] }
                events.append(EuclideousNoteViewEventSnapshot(onsetBeat: nvOnsetBeat[slot], durationBeat: nvDurationBeat[slot], kind: nvKind[slot], notes: notes, column: nvColumn[slot], rank: nvRank[slot], hasRiffNote: nvHasRiffNote[slot], riffNoteCount: Int(nvRiffCount[slot]), hostSeconds: nvHostSeconds[slot], vels: vels, cellColumn: nvCellColumn[slot], dests: dests, emitMasks: nvEmitMasks[slot], laneRatch: nvLaneRatch[slot]))
            }
            out.append(events)
        }
        return out
    }



    /// delta §6a: close every sounding voice that ORIGINATED from emitter `bus` — its own cable AND its
    /// copy on All. The refcount keeps a shared-channel note alive on All if another (enabled) emitter
    /// still owns it (its All voice, from a different bus, is untouched).
    private func closeBus(_ bus: UInt8, atSample time: Int64, out: MIDIEmitter?) {
        for i in voices.indices where voices[i].active && voices[i].bus == bus { closeVoice(i, atSample: time, out: out) }
    }

    /// `cut` (GATE ABS | REL AND OFF §2.5): the note ends before a later one of the same key that is already on the wire — its off goes out though that one still counts.
    private func closeVoice(_ i: Int, atSample asked: Int64, out: MIDIEmitter?, cut: Bool = false) {
        guard voices[i].active else { return }
        let timeIn = gateCutting == 0 || asked < 0 ? asked : gateEndOf(i, asked)   // EMITTER TOGGLES §2.3: whatever ends it, a note of an output going out never ends later than just before the line
        if i >= Router.voiceModeBase { modeVoicesActive -= 1 }
        // An ABS or REL note never ends before it began: a sweep that ends the lane's notes at the window's start can meet one struck later in the window (R8 — AS SAVED notes keep the built stamp). An immediate flush stays immediate.
        let time = i >= Router.voiceModeBase && timeIn >= 0 ? max(timeIn, voices[i].onSample) : timeIn
        let cable = voices[i].cable, chan = voices[i].chan, note = voices[i].note
        let wasSilent = voices[i].silent, rollPlan = voices[i].rollPlan, rollCell = voices[i].rollCell
        let plannedOff = voices[i].offSample, startedAt = voices[i].onSample, ofPart = voices[i].bus, wasLegato = voices[i].euclideousLegato, startBeat = voices[i].rollOnBeat, startRank = voices[i].rollRank
        voices[i].active = false
        voices[i].offSample = .max
        voices[i].silent = false
        // §6a CLAIM: a silent reservation never touched the wire or the refcount — just free the slot.
        if wasSilent { return }
        // CARD BACKS §5: a note cut before its planned end (a mute, a solo, a stop, a panic) — or a legato hold that finally closes — tells the roll where it really ended: once per strike, from the output's own cable.
        // One that only its output's painted cell ended early says so (`isCellCut`): the OUT tab alone reads that.
        let output = cable <= 4 ? UInt8(1) << (cable &- 1) : 0
        let early = plannedOff == .max || wasLegato || rollPlan == .max || timeIn < max(plannedOff, rollCell)   // a legato hold is closed by the reconcile, which has already rewritten its `offSample` — it always ends with a record
        if cable != 0 && (early || timeIn < rollPlan) {
            pushRollEnd(NoteRollRecord(onBeat: startBeat, length: Float(max(0, Double(max(time, fWindowStart) - startedAt) * fBeatsPerSample)), pitch: note, velocity: 0, part: ofPart & 7, flags: NoteRollRecord.endFlag | output, rank: startRank, mutedOuts: early ? 0 : output))   // RATCH tab: …naming the OUTPUT whose voice closed, so the roll can tell apart several strikes of one pitch that share a start beat   // (a stop / panic / reset cuts at `renderSampleImmediate`, far before any window: clamp to the window's start so the roll shows where it ended)
        }

        let idx = rcIndex(cable, chan, note)
        if refcount[idx] > 0 { refcount[idx] -= 1 }
        if refcount[idx] == 0 {
            distinctSounding = max(0, distinctSounding - 1)
            // §7 clause 2: the wire note-off fires ONLY when the last instance releases. Clause 3:
            // no restoration strike — a surviving instance is simply never re-struck.
            out?.emit(sampleTime: time, cable: cable, 0x80 | chan, note, 0)
            if i < Router.voiceModeBase, euclideousGate.modeParts != 0 { savedOffAt[idx] = time }
        } else if cut { out?.emit(sampleTime: time, cable: cable, 0x80 | chan, note, 0) }
    }

    /// Emit any scheduled gate-off that has come due this window (drained every render → no stuck
    /// note when a voice's off falls beyond the window it was opened in).
    private func drainDue(windowStart: Int64, windowEnd: Int64,
                          out: MIDIEmitter?) {
        for i in 0..<Router.voiceModeBase where voices[i].active && voices[i].offSample <= windowEnd {   // ABS and REL notes wait for `drainModeVoices`
            closeVoice(i, atSample: max(voices[i].offSample, windowStart), out: out)
        }
    }

    /// Close every sounding voice at one sample time (transport edge, column transition, reset). BYPASS voices
    /// PERSIST by default (a live monitor survives transport/latch/scene edges — reconcileBypass owns their
    /// lifecycle); only a hard PANIC passes `includeBypass: true` to flush them too.
    func allNotesOff(atSample time: Int64, out: MIDIEmitter?, includeBypass: Bool = false) {
        clearModeRepeats()
        for i in voices.indices where voices[i].active && (includeBypass || voices[i].bypassRecv < 0) {
            closeVoice(i, atSample: time, out: out)
        }
    }
    /// EXTERNAL hard flush — for the Kernel's reel/free-run edges, which close voices OUTSIDE Router.process() and so get
    /// no transport edge. allNotesOff alone closes a glide's immortal ANCHOR voice but leaves its `glideVoices[]` slot
    /// dangling; on resume (host still playing → no process() edge → no flushGlide) a reused slot gets wrong-closed by
    /// glide's phrase-end → a spurious note-off. This mirrors what process() does at its own flush edges, so those Kernel
    /// edges can't strand the glide/mod subsystems. (Paul 2026-09-07, housekeeping — engine Finding 1.)
    func externalFlush(box: SnapshotBox, atSample time: Int64, out: MIDIEmitter?, includeBypass: Bool = false) {
        allNotesOff(atSample: time, out: out, includeBypass: includeBypass)
        flushGlide(atSample: time, out: out)
        
        flushEuclideousLegato()   // 2026-10-13 GATE/legato ferry: same reason as flushGlide/flushMod — allNotesOff just closed every immortal legato voice, forget the stale bookkeeping
    }
    /// PANIC belt-and-braces (incident 2026-08-08 §3): beyond our own tracked note-offs, blast CC120 (all-sound-off)
    /// + CC123 (all-notes-off) on every channel and every cable, so a wedged synth we can't fully account for gets a
    /// blameless reset. Only on the hard flush (master-MUTE long-press / panic) — never on ordinary edges.
    func panicControllers(atSample time: Int64, out: MIDIEmitter?) {
        guard let out else { return }
        for cable: UInt8 in 0...UInt8(FourfoldPorts.outputCount) {   // ALL + the four outputs
            for ch: UInt8 in 0...15 {
                out.emit(sampleTime: time, cable: cable, 0xB0 | ch, 120, 0)   // All Sound Off
                out.emit(sampleTime: time, cable: cable, 0xB0 | ch, 123, 0)   // All Notes Off
            }
        }
    }

    /// CC 123 on each of the four outputs' own channels.
    func outputNotesOff(atSample time: Int64, out: MIDIEmitter?) {
        guard let out else { return }
        for o in 0..<FourfoldPorts.outputCount { out.emit(sampleTime: time, cable: UInt8(o + 1), 0xB0 | ((busChannels[o] &- 1) & 15), 123, 0) }
    }

    /// §2 CONTINUITY: the column-transition close, minus the legato drones. Truncates every voice at the
    /// boundary (arp tails, retrig/chance/harmonize holds, claim ghosts) EXCEPT audible IMMORTAL voices —
    /// the legato chord-holds. Those survive into `emitColumnHolds`, which then ADOPTS the ones the new
    /// column re-holds identically and closes the rest (the reconcile). Everything else re-strikes as before.
    private func closeExceptLegatoHolds(atSample time: Int64, out: MIDIEmitter?, onlyRow: Int? = nil) {
        // Keep every IMMORTAL voice (offSample .max) — the audible legato drones AND, if a drone landed on a
        // CLAIM emitter, its silent ownership ghost. Both share note+bus+machine+face, so the reconcile adopts
        // or closes them in lockstep (no orphaned ghost leaking a slot). During play these are the ONLY
        // immortal voices (arp/retrig ghosts carry a finite offSample; audition is stopped-only).
        // PER-PART CLOCK: `onlyRow` scopes the truncation to ONE row (a fast part's boundary never cuts a slow part's note).
        for i in voices.indices where voices[i].active && voices[i].offSample != .max
            && (onlyRow == nil || (voices[i].cellIndex >= 0 && Int(voices[i].cellIndex) % Snap.rows == onlyRow!)) {
            closeVoice(i, atSample: time, out: out)
        }
    }


    private func anyVoiceActive() -> Bool {
        for v in voices where v.active { return true }
        return false
    }
    /// PER-PART CLOCK: any active voice belonging to ROW `r` (cellIndex row = index % Snap.rows) — the per-row transition gate.
    private func anyVoiceActiveInRow(_ r: Int) -> Bool {
        for v in voices where v.active && v.cellIndex >= 0 && Int(v.cellIndex) % Snap.rows == r { return true }
        return false
    }


    private func activeVoiceCount() -> Int {
        var n = 0
        for v in voices where v.active { n += 1 }
        return n
    }

    /// FUZZ/CHAOS self-consistency (invariants I8/I10): the engine is fully QUIESCENT — no active voice, no distinct
    /// sounding note, every collision refcount back to zero. The fuzz harness asserts this after a flush + settle;
    /// a non-quiescent engine after `allNotesOff` is a leaked voice or a dangling refcount (a hung note in waiting).
    var quiescent: Bool {
        distinctSounding == 0 && voices.allSatisfy { !$0.active } && refcount.allSatisfy { $0 == 0 } && !echoTailsActive
    }
    // hasDuplicateVoices (an I3 adoption-miss diagnostic) RETIRED (Paul 2026-09-12 dead-code sweep — no caller, not even in Tests).
    /// a8 DUMP: a compact one-line fingerprint of every still-open voice — the readable "corpse" for the
    /// assert-on-silence dump. Off the render hot path (called only when the silence invariant is violated).
    func stuckVoiceFingerprint() -> String {
        var parts: [String] = []
        for v in voices where v.active {
            parts.append("n\(v.note)/ch\(v.chan)/cbl\(v.cable)/bus\(v.bus)\(v.silent ? "·ghost" : "")")
        }
        return parts.isEmpty ? "none" : parts.joined(separator: " ")
    }

    // MARK: - graph routing (delta §1)

    // (grid-chaining retired: `parentRow`/`resolvedParent` are gone — every cell reads its receiver source.)

    @inline(__always)
    private func sampleOf(musical: Double, beatPos: Double, beatsPerSample: Double,
                          windowStart: Int64, S: Double, a: Double) -> Int64 {
        let real = realOf(musical, stepBeats: S, a: a)
        return windowStart + Int64(max(0, (real - beatPos) / beatsPerSample))
    }

    private func storeArtic(row: Int, on: Int64, off: Int64,
                            note: UInt8, beat: Double) {
        let c = articCount[row]
        guard c < Router.articCap else { return }
        let i = row * Router.articCap + c
        articBuf[i].onSample = on; articBuf[i].offSample = off
        articBuf[i].note = note; articBuf[i].beat = beat
        articCount[row] = c + 1
    }

    /// Is bit `bus` (0–3) set in a per-emitter mask?
    @inline(__always) private func bit(_ mask: UInt8, _ bus: Int) -> Bool { mask & (1 << UInt8(bus)) != 0 }

    /// CARD BACKS §5: the feed behind each part's live piano roll — one record per note a part strikes (a part routed nowhere included, marked silent), one END record per note cut before its planned end. Drained on the main thread.
    let rollRing = NoteRollRing()
    /// GRID CHANCE amendment 2 §1: one event per real chance roll (value < 100), flashing the % toggle's cell. Single-producer / single-consumer, lock-free, pre-allocated — like `rollRing`. Drained on the main thread.
    let gridChanceEventRing = GridChanceEventRing()
    private var rollStruckOuts: UInt8 = 0       // the outputs whose own voice took the strike being emitted (set by `emitOneOutput`, read by `emitOneBus`)
    private var rollMutedOuts: UInt8 = 0        // OUT GRID §4.6: …and the outputs whose MUTE held it back
    // GATE FULL RANGE (2026-12-11): a strike's END records must follow its START. An output mute that cuts a NEXT hold inside the window it starts in closes the voice
    // DURING `emitOneOutput` — before `emitOneBus` pushes the strike's START — so the roll met the END first and then a held note nothing ever closed. While a strike's
    // outputs are being emitted, END records wait here (fixed, pre-allocated — no render-path allocation) and are pushed right after the START.
    private static let rollEndDeferCap = 16
    private var rollEndDeferring = false
    private var rollEndDeferred = [NoteRollRecord](repeating: NoteRollRecord(onBeat: 0, length: 0, pitch: 0, velocity: 0, part: 0, flags: 0, rank: 0), count: Router.rollEndDeferCap)
    private var rollEndDeferredN = 0
    @inline(__always) private func pushRollEnd(_ r: NoteRollRecord) {
        if rollEndDeferring && rollEndDeferredN < Router.rollEndDeferCap { rollEndDeferred[rollEndDeferredN] = r; rollEndDeferredN += 1 } else { rollRing.push(r) }
    }
    @inline(__always) private func flushRollEnds() {
        rollEndDeferring = false
        var i = 0; while i < rollEndDeferredN { rollRing.push(rollEndDeferred[i]); i += 1 }
        rollEndDeferredN = 0
    }
    @inline(__always) private func rollBeat(_ sample: Int64) -> Double { fBeatPos + Double(sample - fWindowStart) * fBeatsPerSample }
    @inline(__always) private func rollNoteStruck(part: Int, note: UInt8, velocity: UInt8, onSample: Int64, offSample: Int64, outs: UInt8, mutedOuts: UInt8, rank: UInt8) {
        let held = offSample == .max && (outs | mutedOuts) & NoteRollRecord.outsMask != 0     // a silent note has no voice to close, so it is never left open (a legato strike of one is drawn as a tick)
        let length: Float = held ? .infinity : offSample == .max ? 0 : Float(max(0, Double(offSample - onSample) * fBeatsPerSample))
        // DRUM SWAP VISUAL §1: mark a second-drum note — a deferred flam/roll strike (euclideousStrikeSecondDrum), or (for an immediate strike) a SWAP hit's whole note / a LAYER hit's swapNote pitch.
        let secondDrum = euclideousStrikeSecondDrum || (euclideousHitSwapActive && (euclideousHitSwapWhole || Int(note) == euclideousHitSwapNote))
        // KIT GRID PLAY §5.1: a second-drum record names the kit rank of its pass entry (a deferred strike's own, else the hit's); every other record 0.
        let kitRank: UInt8 = !secondDrum ? 0 : (euclideousStrikeSecondDrum ? euclideousStrikeKitRank : euclideousHitKitRank)
        // STRIP OUTPUT: the lag from this strike's hit — the musical onset the mute gate uses minus the hit's beat; a stale scratch (a strike outside
        // any tick, e.g. an audition) can't produce a sane lag, so anything outside −1 … 64 beats is recorded as the hit itself.
        let rawLag = euclideousStrikeMuteBeat + euclideousStrikeShiftBeats - euclideousStrikeHitBeat
        let lag: Float = rawLag > -1 && rawLag < 64 ? Float(rawLag) : 0
        rollRing.push(NoteRollRecord(onBeat: rollBeat(onSample), length: length, pitch: note, velocity: velocity, part: UInt8(part & 7), flags: (outs & NoteRollRecord.outsMask) | (held ? NoteRollRecord.heldFlag : 0) | (secondDrum ? NoteRollRecord.secondDrumFlag : 0), rank: rank & 0x0F, kitRank: kitRank, mutedOuts: mutedOuts, stackRank: rank >> 4, hitLag: lag))
    }
    /// One articulation (note, on/off samples) fanned across the PARTS in `busMask` (usually one: a lane's riff or its notes). Fourfold has no rack (claim / flatten / curve / fence / mono / pocket / conversation), no ALT / TURNS / DEAL
    /// routing and no receiver strip, so a part is just: enabled? → the outputs it is routed to (`outsOverride`, else `partOut`) → for each output the flood budget and the two cables (the output's own and ALL), stamped with the output's channel.
    private func emitArtic(note: UInt8, busMask: UInt8, outsOverride: UInt8? = nil,
                           onSample: Int64, offSample: Int64,
                           windowEnd: Int64, velocity: UInt8 = 96,
                           out: MIDIEmitter?, diag: inout KernelDiag,
                           onVoiceOpened: (Int) -> Void = { _ in }, euclideousLegato: Bool = false) {
        var lastCh: UInt8 = 0
        if outsOverride == nil && busMask & (busMask &- 1) != 0 {
            // SEVERAL parts at once (a strike that is not layered — the lane's whole part set): each OUTPUT any of them is routed to is struck ONCE, under the lowest part. Emitting per part would sound a note twice on an output both parts share.
            var union: UInt8 = 0, m = busMask
            while m != 0 { let part = Int(m.trailingZeroBitCount); m &= m &- 1; union |= part < 8 ? partOut[part] : 0x0F }
            let c = emitOneBus(Int(busMask.trailingZeroBitCount), note: note, velocity: velocity, onSample: onSample, outsOverride: union & 0x0F,
                               offSample: offSample, windowEnd: windowEnd, out: out, onVoiceOpened: onVoiceOpened, euclideousLegato: euclideousLegato)
            if c >= 0 { lastCh = UInt8(c) }
        } else {
            var mask = busMask
            while mask != 0 {
                let bus = Int(mask.trailingZeroBitCount)          // 0…7 = a PART: Riff 1, Notes 1 … Notes 4 (`FourfoldPorts`)
                mask &= mask - 1
                let c = emitOneBus(bus, note: note, velocity: velocity, onSample: onSample, outsOverride: outsOverride,
                                   offSample: offSample, windowEnd: windowEnd, out: out, onVoiceOpened: onVoiceOpened, euclideousLegato: euclideousLegato)
                if c >= 0 { lastCh = UInt8(c) }
            }
        }
        diag.emitCount &+= 1
        diag.lastEmitNote = note
        diag.lastEmitChan = lastCh
    }

    /// Emit ONE part of an articulation on every output it is routed to (`outsOverride` — a note-collision slot's own set — else the part's mask in `partOut`; 0 = nowhere, nothing on the wire). Returns the wire channel of the last output
    /// stamped, or −1 if nothing audible was emitted. A regular method (not a captured closure) — no render-path allocation.
    @discardableResult
    private func emitOneBus(_ bus: Int, note: UInt8, velocity: UInt8,
                            onSample: Int64, outsOverride: UInt8? = nil, offSample: Int64, windowEnd: Int64, out: MIDIEmitter?,
                            onVoiceOpened: (Int) -> Void = { _ in }, euclideousLegato: Bool = false) -> Int {
        guard bit(busEnabledMask, bus) else { return -1 }
        if gateCutting != 0 { gateSweep(upTo: onSample, out: out) }   // EMITTER TOGGLES §2.3: what an emitter going out holds has ended before this note is sent
        if euclideousStrikeEndsPart, euclideousStrikeLane >= 0, euclideousStrikeLane < 4 { euclideousEndPartHolds(bus: bus, lane: Int(euclideousStrikeLane), at: onSample, out: out) }   // GATE TAB §2.4: the part's next note ends its last
        var outs = (outsOverride ?? (bus < 8 ? partOut[bus] : 0x0F)) & 0x0F
        let routed = outs
        rollStruckOuts = 0; rollMutedOuts = 0
        var lastCh = -1
        rollEndDeferring = true   // GATE FULL RANGE: an END made while this strike's outputs are emitted waits for its START (below)
        while outs != 0 {
            let o = Int(outs.trailingZeroBitCount); outs &= outs - 1
            let c = emitOneOutput(o, part: bus, note: note, velocity: velocity, onSample: onSample, offSample: offSample, windowEnd: windowEnd, out: out, onVoiceOpened: onVoiceOpened, euclideousLegato: euclideousLegato)
            if c >= 0 { lastCh = c }
        }
        // the roll draws what the part struck: the outputs that took the note (a strike the flood governor or a full voice table refused is not drawn), or — a part routed nowhere — the note marked silent
        // OUT GRID §4.6: …and a strike an output's mute held back is named too, for the OUT tab alone (`NoteRollModel` skips one that left nowhere)
        if routed == 0 || rollStruckOuts | rollMutedOuts != 0 { rollNoteStruck(part: bus, note: note, velocity: velocity, onSample: onSample, offSample: offSample, outs: rollStruckOuts, mutedOuts: rollMutedOuts, rank: euclideousStrikeRank) }
        flushRollEnds()
        return lastCh
    }

    /// ONE output `o` (0–3 = A–D) for a note of `part`: flood budget → the two cables (the output's own, o + 1, and ALL), both channel-stamped identically with the OUTPUT's channel and tagged with the origin part (§6a/§7b).
    @discardableResult
    private func emitOneOutput(_ o: Int, part bus: Int, note: UInt8, velocity: UInt8,
                               onSample: Int64, offSample: Int64, windowEnd: Int64, out: MIDIEmitter?,
                               onVoiceOpened: (Int) -> Void, euclideousLegato: Bool) -> Int {
        let euclideous = euclideousStrikeLane >= 0
        // EMITTER TOGGLES §2.2, §2.6: an output a Controller has put out starts nothing, a held pad's note and an audition included. The roll is told it was held back, as of one a mute held back.
        if gateOn, !gateHears(o, beat: euclideousStrikeGateBeat, at: onSample, before: gateEndSample) {
            // (§4.5: …and, in the upper half, whether the scene would have let it out, for the Controller's lights)
            let own = gateSceneCells[o]; rollMutedOuts |= UInt8(1) << UInt8(o)
            if own == 0xFFFF || euclideousLaneAudible(beat: euclideousStrikeMuteBeat, cells16: own, unitBeats: gateSceneUnits[o]) { rollMutedOuts |= UInt8(16) << UInt8(o) }
            return -1
        }
        // MUTE TAB (output mute, 2026-11-02): a note never STARTS on an output whose own 16-cell mute grid is CLEAR at this strike's MUSICAL onset beat (`euclideousStrikeMuteBeat`, set per strike in `strikeChord` / the echo-tail
        // drain — NOT the swing-warped sample beat, so it agrees with the drawn grid and the per-lane mute; adversarial review 2026-11-02). A deferred ratchet / echo-tail / hocket-passed strike is judged at ITS own musical onset
        // (they all funnel through here). Offs are never gated ⇒ no stuck note. `euclideousOutputMuteAny` false (the default) makes this a no-op, bit for bit.
        if euclideous, euclideousOutputMuteAny, !euclideousStrikeIsHoldPreview, euclideousOutputMuteCells[o] != 0xFFFF,   // KIT HOLD EVERY HIT: a hold's preview ignores the MUTE tab
           !euclideousLaneAudible(beat: euclideousStrikeMuteBeat, cells16: euclideousOutputMuteCells[o], unitBeats: euclideousOutputMuteUnitBeats[o]) {
            rollMutedOuts |= UInt8(1) << UInt8(o)
            return -1
        }
        // THE FLOOD GOVERNOR: a hard per-OUTPUT budget per beat; overflow DROPS (counted, not silent-failing). Offs are never governed, so a dropped on never opens a voice.
        if euclideous ? euclideousOnsThisBeat[o] >= Router.euclideousFloodCapPerBeat : noteOnsThisBeat[o] >= Router.floodCapPerBeat { floodDropped &+= 1; return -1 }
        if euclideous { euclideousOnsThisBeat[o] &+= 1 } else { noteOnsThisBeat[o] &+= 1 }
        let ch = (busChannels[o] &- 1) & 15   // the OUTPUT's stamp (1–16 → 0–15 wire)
        var velOn = velocity
        // KIT SOURCE (2026-11-23, §3): on a KIT lane, scale the now-FINAL velocity by the struck rank's kitVel ÷ 100 — the LAST stage. kitVel 0 ⇒ send NO note (the flood counter above already counted it, and the
        // roll/walk/hit counters are upstream, so it still "counts as played", §3.2). euclideousStrikeRank is 1…8 for a pool hit (0 for the free-run audition, which carries its own scaled velocity, §4.8/§5.5). anyOn false ⇒ untouched.
        if euclideous, euclideousKit.anyOn, euclideousStrikeRank & 0x0F >= 1, euclideousStrikeLane < 4, euclideousKit.kitOn(Int(euclideousStrikeLane)) {
            let kv = euclideousStrikeForceGhostVel > 0 ? euclideousStrikeForceGhostVel : Int(euclideousKit.vel(lane: Int(euclideousStrikeLane), rank: Int(euclideousStrikeRank & 0x0F) - 1))   // DRUM GRID §3.2: a VARIATION-ghosted hit scales by the GHOST velocity
            guard let scaled = euclideousKitScaledVelocity(base: Int(velOn), kitVel: kv) else { return -1 }
            velOn = scaled
        }
        // DRUM VELOCITY TAB §2.6: publish the velocity actually sent (after MIX VEL, SWELL, the per-output accent and any kit stage) for a DRUM lane's
        // DRUM part (bus even: main, FILL MAIN/3RD) or KIT part (bus odd: swap, layer, FILL 2ND). The last output to take the strike wins.
        // VELOCITY GRID §3.2: a MELODIC lane publishes too (RIFF part bus even, STACK part odd), with each part's last note in `liveNotes`.
        if euclideous, euclideousStrikeLane >= 0, euclideousStrikeLane < 4, (bus >> 1) == Int(euclideousStrikeLane) {
            let li = Int(euclideousStrikeLane), sh = UInt64(8 * (li * 2 + (bus & 1)))
            drumLiveVel = (drumLiveVel & ~(UInt64(0xFF) << sh)) | (UInt64(velOn) << sh)
            liveNotes = (liveNotes & ~(UInt64(0xFF) << sh)) | (UInt64(note & 0x7F) << sh)
            liveStrikeSeq = (liveStrikeSeq & ~(UInt64(0xFF) << sh)) | (UInt64(UInt8(truncatingIfNeeded: liveStrikeSeq >> sh) &+ 1) << sh)
            // GATE TAB §2.6: the length this note was sent with, as its nearest stop (NEXT for an endless hold)
            let gIdx = offSample == .max ? 19 : euclideousGateNearestStopIndex(beats: Double(max(0, offSample - onSample)) * fBeatsPerSample, beatsPerBar: beatsPerBar)
            drumLiveGate = (drumLiveGate & ~(UInt64(0xFF) << sh)) | (UInt64(gIdx + 1) << sh)
            if euclideousKit.kitOn(li), bus & 1 == 1 { let ns = UInt32(8 * li); drumLiveKitNotes = (drumLiveKitNotes & ~(UInt32(0xFF) << ns)) | (UInt32(note & 0x7F) << ns) }
        }
        // MUTE TAB §2.3 (EMITTER ROLL ferry 2026-11-09): a struck note that starts in an AUDIBLE cell but sustains into a MUTED cell on THIS output ends exactly at that cell boundary. Clamp the off to the first SET→CLEAR boundary
        // after the strike's musical onset (`euclideousLaneMuteStart`, the same pure fn the per-lane mute uses), converted to a sample off the window anchor like the per-lane sweep (§2.2). The clamp lands whether the boundary is in
        // this window (closed below) or a later one (`drainDue` closes the voice at its clamped off). Immortal legato holds (offSample .max — none in production, gate ≤ 99 %) are left alone. No-op when no output is muted (byte-identical).
        var effOff = offSample
        if euclideous, euclideousOutputMuteAny, !euclideousStrikeIsHoldPreview, euclideousOutputMuteCells[o] != 0xFFFF, offSample != .max || (euclideousStrikeEndsOnNext && !euclideousLegato), fBeatsPerSample > 0 {
            // GATE TAB: a NEXT hold (offSample .max) is clamped too — searched over one whole 16-cell strip cycle, which holds every boundary there is
            let lenBeats = offSample == .max ? 16 * max(1e-6, euclideousOutputMuteUnitBeats[o]) : Double(offSample - onSample) * fBeatsPerSample
            if lenBeats > 0, let b = euclideousLaneMuteStart(fromBeat: euclideousStrikeMuteBeat, toBeat: euclideousStrikeMuteBeat + lenBeats, cells16: euclideousOutputMuteCells[o], unitBeats: euclideousOutputMuteUnitBeats[o]) {
                let bSample = fWindowStart + Int64(max(0, (b - fBeatPos) / fBeatsPerSample))
                if bSample > onSample, bSample < effOff { effOff = bSample }
            }
        }
        let mode = euclideous && partHasMode(bus)   // GATE ABS | REL AND OFF: this part's notes live in the upper half of the table and end after the window's strikes
        let rollCell = effOff
        if gateCutting & (UInt8(1) << UInt8(o)) != 0, effOff != .max { effOff = min(effOff, onSample < gateCutSample ? gateCutSample : gateEndSample) }   // EMITTER TOGGLES §2.3: it ends just before the line, however long it was meant to be (an endless one: `gateSweep`)
        if mode { effOff = modeRepeatEnd(bus: bus, cable: UInt8(o + 1), note: note, on: onSample, off: effOff) }
        euclideousStrikeMode = mode; defer { euclideousStrikeMode = false }
        let own = openVoice(note: note, chan: ch, cable: UInt8(o + 1), bus: UInt8(bus),
                            onSample: onSample, offSample: effOff, velocity: velOn, out: out, euclideousLegato: euclideousLegato)
        if own >= 0 { voices[own].gateOut = Int8(o) }
        if own >= 0 { onVoiceOpened(own); rollStruckOuts |= UInt8(1) << UInt8(o); voices[own].rollOnBeat = rollBeat(onSample); voices[own].rollPlan = offSample; voices[own].rollCell = rollCell; voices[own].rollRank = euclideousStrikeRank & 0x0F; voices[own].endsOnNext = euclideous && euclideousStrikeEndsOnNext && !euclideousLegato }
        if own >= 0, openVoiceLater != .max { closeVoice(own, atSample: max(voices[own].onSample, min(voices[own].offSample, openVoiceLater - 1)), out: out, cut: true) }
        else if own >= 0 && voices[own].offSample <= windowEnd && !mode { closeVoice(own, atSample: voices[own].offSample, out: out) }
        let all = openVoice(note: note, chan: ch, cable: 0, bus: UInt8(bus),
                            onSample: onSample, offSample: effOff, velocity: velOn, out: out, euclideousLegato: euclideousLegato)
        if all >= 0 { voices[all].gateOut = Int8(o) }
        if all >= 0 { onVoiceOpened(all); voices[all].endsOnNext = euclideous && euclideousStrikeEndsOnNext && !euclideousLegato }
        if all >= 0, openVoiceLater != .max { closeVoice(all, atSample: max(voices[all].onSample, min(voices[all].offSample, openVoiceLater - 1)), out: out, cut: true) }
        else if all >= 0 && voices[all].offSample <= windowEnd && !mode { closeVoice(all, atSample: voices[all].offSample, out: out) }
        return Int(ch)
    }


    // THE STACK'S PLACE IN ITS SEQUENCE (Paul 2026-12-23) — one rule, one set of columns and one count (`euclideousNotesKeptOrdinal`) for the hit, the GAP step, the two look-aheads and TUTTI.
    @inline(__always) private func stackRule(_ p: SnapParams, when: UInt8, gapOn: Bool, firstOn: Bool) -> EuclideousNotesRule {
        var r = EuclideousNotesRule(when: when, gapOn: gapOn, firstOn: firstOn)
        if !r.takesEveryHit {      // only a one-sided WHEN asks what the riff holds
            let grid = p.euclideousLiveGrid.ranksResolved
            r.rests = p.polyRiff.on ? EuclideousRestColumns(poly: p.polyRiff) : EuclideousRestColumns(mono: { $0 < grid.count ? grid[$0] : 0 })
        }
        return r
    }
    /// Whose riff the lane's hits read, exactly as the strike picks `playedStep`: a ribbon LOOP's span, the lane it borrows from, or its own walk (shifted after a CONTINUE).
    private func stackColumns(_ lane: Int, _ p: SnapParams) -> EuclideousNotesColumns {
        var c = EuclideousNotesColumns()
        guard lane >= 0, lane < 4 else { return c }
        if euclideousRiffSrc[lane] >= 0 { c.source = euclideousRiffSrc[lane]; c.clocks = euclideousRiffClocks }
        if loopLoNow != 0, p.ribbon.riffLaneIncluded(lane) {
            if euclideousLoopOriginSet[lane] { c.loopLow = loopLoNow; c.loopHigh = loopHiNow; c.loopStart = euclideousLoopOrigin[lane] }
        } else if p.ribbon.release == .carryOn, euclideousRiffContinueHeldCol[lane] < 0 { c.shift = Int64(euclideousRiffWalkOffset[lane]) }
        return c
    }
    @inline(__always) private func stackOrdinal(_ tick: Int64, buf: [Bool], w: EuclideousNotesWalk, rule: EuclideousNotesRule, columns: EuclideousNotesColumns, memo: inout EuclideousKeptMemo) -> Int64 {
        euclideousNotesKeptOrdinal(buf: buf, w: w, tick: tick, advOrd: euclideousNotesHitOrdinal(buf: buf, w: w, tick: tick), rule: rule, columns: columns, memo: &memo)
    }

    // RIBBON SETTINGS §6.5-6.9 — build this window's TUTTI fire table from the captured clock pre-pass (allocation-free). Called ONCE, after the
    // clock pre-pass (`laneClockPass`) and before any lane plays, for the Euclideous row only. Each included lane's window hits are enumerated
    // closed-form from its captured `EuclideousLaneClock` + its own resolved riff / PLAY AS params (the same functions the fuzzed walk mirror uses →
    // no new derivation to drift); hits are grouped by MUSICAL beat (`tick · sub`, exactly the play pass's `mTickBeat`) and the winning trigger's
    // rank is fired to the other included hits. Known limits (device-owed / follow-ups): random-mode roll overrides, POLY (read as 8 columns),
    // the per-lane LANES mute (only SOLO silences here), and a chord stack's lowest played rank as its representative.
    private func buildTuttiFireTable(p: SnapParams, mWinStart: Double, windowBeats: Double) {
        tuttiWindowActive = false; tuttiFireN = 0; tuttiHitN = 0
        let settings = p.ribbon
        guard settings.tuttiActive else { return }                              // no mark ⇒ inert
        guard scrubRiffRankNow == 0, scrubStackRankNow == 0 else { return }      // §6.9 a rank hold beats TUTTI entirely
        tuttiWindowActive = true
        let gridRanks = p.euclideousRiff.ranks ?? []
        let soloM = soloMaskNow(snapshot: p.soloMask), partSoloM = partSoloMaskNow(snapshot: p.partSoloMask)
        for lane in 0..<min(4, p.euclidLines.count) {
            let clk = laneClocks[lane * 2]
            guard clk.valid, clk.sub > 0 else { continue }
            if euclideousLaneSilencedBySolo(lane: lane, soloMask: soloM, partMask: partSoloM) { continue }   // §11.3 a solo-silenced lane is never a trigger (and plays nothing)
            let L = p.euclidLines[lane]
            let riffInc = settings.riffLaneIncluded(lane) && laneSounds(L.riffOnResolved, euclideousKit.kitOn(lane) ? p.drumMaster : p.riffMaster)         // HEADER v2 §1.2: a master-silenced part is no TUTTI trigger either. DRUM MASTERS: a drum lane follows PLAY DRUM (drum-ness = `euclideousKit.kitOn`, the snapshot's kitSnap, not `L.laneMode`).
            let stackInc = settings.stackLaneIncluded(lane) && laneSounds(euclideousNotesLayerIsOn(L), euclideousKit.kitOn(lane) ? p.swapMaster : p.stackMaster)   // (drum ⇒ euclideousNotesLayerIsOn false ⇒ moot, but kept consistent)
            guard riffInc || stackInc else { continue }
            let riffDir = L.euclideousRiffDirResolved, stride = L.riffStrideResolved, riffLen = max(1, L.riffLengthResolved)
            let rotate = L.riffRotateResolved, every = L.riffAdvanceEveryResolved
            let seed = UInt64(bitPattern: Int64(L.riffDirSeedResolved)), advStep = L.riffAdvanceStepResolved
            let t0 = Int64((mWinStart / clk.sub).rounded(.down)) - 1
            let t1 = Int64(((mWinStart + windowBeats) / clk.sub).rounded(.up)) + 1
            var tick = t0
            while tick <= t1 && tuttiHitN < 128 {
                let beat = Double(tick) * clk.sub
                if beat >= mWinStart - 1e-9, beat < mWinStart + windowBeats - 1e-9 {
                    let info = euclideousLaneChainTick(buf: clk.buf, n: clk.n, dir: clk.dir, cycleLen: clk.cycleLen, sub: clk.sub, tick: tick, chains: clk.chains, legacySpanBeats: clk.legacySpanBeats, advanceStep: advStep)
                    if info.rawIsHit {
                        let col0 = euclideousRiffColumn(ordinal: info.advOrd, every: every, direction: riffDir, length: riffLen, stride: stride, shift: rotate, seed: seed, columns: 8)
                        let written = (riffInc && col0 >= 0 && col0 < gridRanks.count) ? Int(gridRanks[col0]) : 0
                        var stackRank = 0, stackPlays = stackInc
                        if stackInc {
                            let nw = EuclideousNotesWalk(n: clk.n, dir: clk.dir, cycleLen: clk.cycleLen, sub: clk.sub, chains: clk.chains, legacySpanBeats: clk.legacySpanBeats, advanceStep: advStep,
                                                         riffDir: riffDir, stride: stride, length: riffLen, rotate: rotate, seed: seed, every: every, columns: p.polyRiff.on ? EuclideousPolyMetrics.columns : 8)
                            let rule = stackRule(p, when: L.notesWhenResolved, gapOn: L.notesGapsResolved, firstOn: L.notesFirstResolved)
                            let columns = rule.takesEveryHit ? EuclideousNotesColumns() : stackColumns(lane, p)
                            // a hit the stack leaves out (WHEN, FIRST) is no trigger
                            stackPlays = (rule.takesEveryHit || rule.takesHit(nw, column: columns.column(nw, tick: tick, ordinal: info.advOrd), ordinal: info.advOrd))
                                && !(rule.firstOn && euclideousNotesPassIsUsed(buf: clk.buf, w: nw, tick: tick, rule: rule, columns: columns))
                            var ahead = keptMemos[lane]
                            let notesK = stackOrdinal(tick, buf: clk.buf, w: nw, rule: rule, columns: columns, memo: &ahead)
                            let rh = euclideousRowsResolve(orderChain: L.notesOrderChain, voicesChain: L.notesVoicesChain, spreadChain: L.notesSpreadChain,
                                                           litOrder: L.litOrderResolved, roles: L.notesRankRolesResolved, repeats: L.notesRankRepeats ?? 0,
                                                           bassOn: L.notesBassOnResolved, bassMode: L.notesBassModeResolved, shiftStart: L.notesShiftStartResolved,
                                                           driftOn: L.notesDriftOnResolved, driftStep: L.notesDriftStepResolved, lane: lane, hitOrdinal: notesK, memo: rowsMemoFor(lane))
                            stackRank = rh.bassRank > 0 ? rh.bassRank : (rh.count > 0 ? rh[0] : 0)
                        }
                        tuttiHitLane[tuttiHitN] = lane; tuttiHitBeat[tuttiHitN] = beat; tuttiHitCol[tuttiHitN] = col0 + 1
                        tuttiHitRiffRank[tuttiHitN] = written; tuttiHitStackRank[tuttiHitN] = stackRank
                        tuttiHitRiffInc[tuttiHitN] = riffInc; tuttiHitStackInc[tuttiHitN] = stackPlays
                        tuttiHitN += 1
                    }
                }
                tick += 1
            }
        }
        guard tuttiHitN > 0 else { return }
        for i in 0..<tuttiHitN {
            let beat = tuttiHitBeat[i]
            var seen = false
            for j in 0..<i where abs(tuttiHitBeat[j] - beat) < 1e-6 { seen = true; break }
            if seen { continue }
            for s in 0..<8 { tuttiSlotCol[s] = 0; tuttiSlotPlayed[s] = 0; tuttiSlotWritten[s] = 0 }
            var present: UInt16 = 0, included: UInt16 = 0
            for k in i..<tuttiHitN where abs(tuttiHitBeat[k] - beat) < 1e-6 {
                let lane = tuttiHitLane[k], rs = lane * 2, ss = lane * 2 + 1
                present |= (UInt16(1) << UInt16(rs)) | (UInt16(1) << UInt16(ss))
                tuttiSlotCol[rs] = tuttiHitCol[k]; tuttiSlotPlayed[rs] = tuttiHitRiffRank[k]; tuttiSlotWritten[rs] = tuttiHitRiffRank[k]
                tuttiSlotCol[ss] = tuttiHitCol[k]; tuttiSlotPlayed[ss] = tuttiHitStackRank[k]; tuttiSlotWritten[ss] = tuttiHitRiffRank[k]
                if tuttiHitRiffInc[k] { included |= UInt16(1) << UInt16(rs) }
                if tuttiHitStackInc[k] { included |= UInt16(1) << UInt16(ss) }
            }
            let fire = euclideousRibbonTuttiFireSlots(present: present, included: included, column: tuttiSlotCol, played: tuttiSlotPlayed, written: tuttiSlotWritten, settings: settings, rankHold: nil)
            if fire.fireRank > 0, fire.changedMask != 0, tuttiFireN < 64 {
                tuttiFireBeat[tuttiFireN] = beat; tuttiFireRank[tuttiFireN] = fire.fireRank; tuttiFireChanged[tuttiFireN] = fire.changedMask; tuttiFireN += 1
            }
        }
    }
    /// §6.7 — the fire rank to substitute on (lane, part) at a hit's musical `beat`, or 0 if this part does not fire there.
    private func tuttiFireRankAt(beat: Double, slot: Int) -> Int {
        guard tuttiWindowActive, tuttiFireN > 0 else { return 0 }
        for i in 0..<tuttiFireN where (tuttiFireChanged[i] >> UInt16(slot)) & 1 != 0 && abs(tuttiFireBeat[i] - beat) < 1e-6 { return tuttiFireRank[i] }
        return 0
    }

    /// INPUTS TEST (2026-11-08): the lane's pool auditioned — one note every ~150 ms, cut after ~120 ms, across the lane's emitters (riff mask | notes mask), tagged as the lane, on a free-running SAMPLE clock so it works while the transport is STOPPED. Rides `emitOneOutput` (the tested emission path: own + ALL cable, the output's channel, the flood governor, the refcounted off → no stuck note). The pool comes from the per-lane status store, refreshed in `runSegment` by `idleLanePoolSample`. No allocation (fixed loop, preallocated buffers).
    private func euclideousRunAudition(lane: Int, lines: [EuclidLine], windowStart: Int64, windowEnd: Int64, out: MIDIEmitter?) {
        guard lane >= 0, lane < 4, lane < lines.count else { return }
        let mask = (lines[lane].riffOutMaskResolved(lane: lane) | lines[lane].notesOutMaskResolved(lane: lane)) & 0x0F
        let count = laneStat.count[lane]
        guard mask != 0, count > 0 else { return }   // no emitter (UI also disables TEST) or an empty pool ⇒ nothing
        let step = max(Int64(1), Int64(fSampleRate * 0.15)), gate = max(Int64(1), Int64(fSampleRate * 0.12))
        if euclideousTestNextSample < windowStart { euclideousTestNextSample = windowStart }   // never strike in the past (first window / after a gap)
        // The flood budget resets only when the musical beat advances; a STOPPED host freezes it, so give the auditioned outputs a fresh budget here. The audition runs LAST in the window (nothing emits after it), so this never steals budget from a normal lane.
        var mReset = mask
        while mReset != 0 { let o = Int(mReset.trailingZeroBitCount); mReset &= mReset &- 1; euclideousOnsThisBeat[o] = 0 }
        let saveLane = euclideousStrikeLane
        euclideousStrikeLane = Int8(lane)
        euclideousStrikeGateBeat = fBeatPos
        euclideousStrikeMuteBeat = fBeatPos   // the output-mute gate reads a musical beat; use the (frozen) beat — a muted output simply does not audition
        euclideousStrikeRank = 0
        let kitLane = euclideousKit.kitOn(lane)   // KIT SOURCE §5.5: a KIT lane's audition rides the per-rank velocity — the pool's cursor index IS the rank (the kit pool is kitNotes in stored order, count 8), so set the strike rank and emitOneOutput scales by kitVel
        var guardN = 0
        while euclideousTestNextSample < windowEnd && guardN < 64 {
            guardN &+= 1
            let slot = euclideousTestCursor % count
            euclideousStrikeRank = kitLane ? UInt8(slot + 1) : 0
            let note = Int(laneStat.notes[lane * 16 + slot])
            let onS = euclideousTestNextSample, offS = onS &+ gate
            var m = mask
            while m != 0 { let o = Int(m.trailingZeroBitCount); m &= m &- 1
                _ = emitOneOutput(o, part: 2 * lane, note: UInt8(max(0, min(127, note))), velocity: 100, onSample: onS, offSample: offS, windowEnd: windowEnd, out: out, onVoiceOpened: { _ in }, euclideousLegato: false)
            }
            euclideousTestCursor &+= 1
            euclideousTestNextSample &+= step
        }
        euclideousStrikeRank = 0
        euclideousStrikeLane = saveLane
    }

    /// KIT SOURCE §4.8: play ONE note once, at the given (already-scaled) velocity, across the lane's own outputs — the editor's key/rank tap feedback. Free-running onset at the window start (sounds while stopped); 120 ms gate; refcounted off (no stuck note). `euclideousStrikeRank = 0` so emitOneOutput does NOT re-scale the velocity (the UI passed the final value). Fixed loop, no allocation.
    private func euclideousPlayKitAudition(lane: Int, note: Int, vel: Int, lines: [EuclidLine], windowStart: Int64, windowEnd: Int64, out: MIDIEmitter?) {
        guard lane >= 0, lane < 4, lane < lines.count, vel > 0 else { return }
        let mask = (lines[lane].riffOutMaskResolved(lane: lane) | lines[lane].notesOutMaskResolved(lane: lane)) & 0x0F
        guard mask != 0 else { return }
        let gate = max(Int64(1), Int64(fSampleRate * 0.12))
        var mReset = mask
        while mReset != 0 { let o = Int(mReset.trailingZeroBitCount); mReset &= mReset &- 1; euclideousOnsThisBeat[o] = 0 }   // fresh budget (stopped host freezes it)
        // DRUM HOLD AND KIT TRIM §2.5: first end any audition note still sounding from this lane (fixed scan, no allocation).
        for i in 0..<voices.count where voices[i].active && voices[i].kitAudition && Int(voices[i].euclideousLane) == lane { closeVoice(i, atSample: windowStart, out: out) }
        let saveLane = euclideousStrikeLane, saveRank = euclideousStrikeRank, saveEnds = euclideousStrikeEndsOnNext
        euclideousStrikeLane = Int8(lane)
        euclideousStrikeIsKitAudition = true
        euclideousStrikeEndsOnNext = false   // an audition is never ended by the part's next note (was the stale value of the last strike)
        euclideousStrikeRank = 0           // the UI passes the final velocity — do not re-scale by kitVel
        euclideousStrikeMuteBeat = fBeatPos; euclideousStrikeGateBeat = fBeatPos
        let onS = windowStart, offS = onS &+ gate
        euclideousKitAuditionOffSample = offS   // KIT SOURCE §4.8: until this sample a preview voice is legitimately ringing — the Kernel's stopped silence-invariant net must NOT treat it as a stuck note
        var m = mask
        while m != 0 { let o = Int(m.trailingZeroBitCount); m &= m &- 1
            _ = emitOneOutput(o, part: 2 * lane, note: UInt8(max(0, min(127, note))), velocity: UInt8(max(1, min(127, vel))), onSample: onS, offSample: offS, windowEnd: windowEnd, out: out, onVoiceOpened: { _ in }, euclideousLegato: false)
        }
        euclideousStrikeLane = saveLane; euclideousStrikeRank = saveRank; euclideousStrikeEndsOnNext = saveEnds
        euclideousStrikeIsKitAudition = false
    }
    /// KIT SOURCE §4.8: the sample up to which a one-shot editor-preview voice is still ringing (Int64.min = none). The Kernel's stopped silence-invariant net reads this to exempt the preview.
    private(set) var euclideousKitAuditionOffSample: Int64 = Int64.min

    private func emitTickRow(r: Int, effColumn: Int, S: Double, cycleBeats: Double, windowBeats: Double,
                             box: SnapshotBox, pool: NotePool, beatPos: Double, windowStart: Int64, windowEnd: Int64,
                             beatsPerSample: Double, a: Double, tempo: Double,
                             euclideousPendingRolls: EuclideousPendingRollSlots = EuclideousPendingRollSlots(), euclideousHoldOverrides: EuclideousPendingRollSlots = EuclideousPendingRollSlots(),
                             out: MIDIEmitter?, diag: inout KernelDiag) {
        // FOURFOLD (Step 4c): the Fourfold scene holds exactly one cell — a one-slot EUCLID chain on the reserved row (`FourfoldCompose`; `FourfoldComposeTests`). Everything the 8x8 grid did here for other processors (internal MOD / AUTO /
        // LFO modulation, input SOLO, UTILITY channel / nudge, DEAL, ON HOLD, the covered-chain drivers arp / ratchet / strum / weave / riff, LENGTH, TUTTI, the hold-tail chains) is a no-op or unreachable for that cell and is gone.
        let cell = box.cells[effColumn * Snap.rows + r]
        if cell.machineIndex < 0 || cell.muted || cell.dormant { return }   // LADDER dormant
        currentInputRecv = cell.resolvedReceiver      // this cell's receiver, for the input-vel override
        currentMachineIndex = cell.machineIndex       // item 4 marks: this cell's Machine, for the source tint
        currentCellIndex = effColumn * Snap.rows + r  // SEAL comet: this cell's grid index (the sounding column)
        let ci = Int(cell.machineIndex)
        let on = box.machines[ci].on
        if !onSceneAudible(on, pass: diag.pass) { return }   // §9 item 1 ON SCENE: not entered / exited
        let transpose = machineTranspose(ci, box.machines[ci].transpose)
        guard let head = box.heads[effColumn * Snap.rows + r] else { return }      // CHEAP READS: the cell's own treatment, shared (there is one: the machine index above is not negative)
        let mode = cellMode(type: head.value.type, bypassed: cell.bypassed)
        guard mode == .euclid else { return }
        let emits = cell.busMask != 0   // fan-out across every lit bus happens inside emitArtic
        emitGeneratorRow(mode: mode, cell: cell, row: r, on: on, params: head.value, transpose: transpose, emits: emits,
                                 pool: pool, effColumn: effColumn, beatPos: beatPos, windowBeats: windowBeats,
                                 windowStart: windowStart, windowEnd: windowEnd, beatsPerSample: beatsPerSample,
                                 S: S, a: a, cycleBeats: cycleBeats, tempo: tempo, euclideousPendingRolls: euclideousPendingRolls, euclideousHoldOverrides: euclideousHoldOverrides, out: out, diag: &diag)
    }



    /// Emit every registered echo REPEAT whose musical time lands in this window [mStart, mEnd) — column-independent,
    /// so tails ring out after the playhead leaves the cell's column AND after the source chord releases. Each repeat
    /// opens a voice with a scheduled off (drainDue guarantees the off → no stuck note). Decay-floor + all-past retire
    /// the entry. A beat DISCONTINUITY (seek/loop/tempo jump) clears the ring — v1 drops tails on the jump (look-back
    /// preservation is v2). Runs BEFORE the empty-pool guard so a released chord's tail still sounds.
    private func drainEchoTails(mStart: Double, mEnd: Double, beatPos: Double, beatsPerSample: Double,
                               windowStart: Int64, windowEnd: Int64, S: Double, a: Double,
                               out: MIDIEmitter?, diag: inout KernelDiag, lanePass: Bool = false) {
        // DRUM RATCH ON THE LANES §3.2: a lane ratchet's pending strikes (tagged 8 + slot) are sent in a pass of their own at the END of the window (`lanePass`), after its hits were judged, so a part's next note
        // drops exactly the strikes that had not started at any buffer size. Every other tail is sent here, at the top of the window, as it always was.
        defer { euclideousStrikeEndsPart = true }
        if !lanePass, !echoPrevMEnd.isNaN && abs(mStart - echoPrevMEnd) > S {   // seek/loop/tempo jump → drop tails
            clearEchoTails(); clearModeRepeats()
            resetEmitterRatchetOrigin()   // EMITTER RATCHET §2.5: a jump while the transport runs (a host loop, free-run handing the clock back) puts every lane back on a new beat with no transport edge — the count restarts with them, so a loop repeats
        }
        // WINDOW CONTIGUITY (FX TAB ferry, 2026-10-18): the previous window's `mEnd` and this window's `mStart` are the same instant, but a host's `beatPos` for the
        // next window is NOT bit-identical to `beatPos + frames × beatsPerSample`, so the half-open `[mStart, mEnd)` below could leave a one-ulp GAP between two windows —
        // and a deferred strike landing exactly on that boundary (a ratchet's thirds on a 64-multiple sample) would fire in neither. Within a microbeat of the previous
        // `mEnd`, start from it instead: windows tile exactly, so every strike fires once. Anything further apart (a real jump) is untouched.
        let lo = lanePass ? echoLoNow : ((!echoPrevMEnd.isNaN && abs(mStart - echoPrevMEnd) < 1e-6) ? echoPrevMEnd : mStart)
        if !lanePass { echoPrevMEnd = mEnd; echoLoNow = lo }
        for i in echoTails.indices where echoTails[i].active && (echoTails[i].emitterOut >= 8) == lanePass {
            let e = echoTails[i]
            euclideousStrikeLane = e.lane   // LANE SOLO: the repeat's voice is tagged with the lane that pushed it
            euclideousStrikeRank = e.rank   // MIX ROWS: …and drawn on the pool rank it was struck from
            euclideousStrikeEndsOnNext = e.endsOnNext   // GATE TAB §2.4: a deferred strike keeps the ending rule it was born with
            euclideousStrikeEndsPart = e.emitterOut < 0   // …and an emitter ratchet's deferred strike (always a 2nd…nth) ends nothing on the other outputs
            euclideousStrikeHitBeat = e.hitBeat   // STRIP OUTPUT: a deferred repeat keeps its hit
            euclideousStrikeShiftBeats = 0        // …and its onset already carries any FEEL / NUDGE shift
            euclideousStrikeSecondDrum = e.secondDrum   // DRUM SWAP VISUAL §1: a deferred second-drum strike (flam main / roll / ratchet) marks its roll record
            euclideousStrikeKitRank = e.kitRank         // KIT GRID PLAY §5.1
            if e.onset + (Double(e.repeats) + 1) * e.timeBeats < mStart { echoTails[i].active = false; continue }   // all past → retire
            for k in 1...e.repeats {
                let tau = e.onset + (Double(k) + e.offset) * e.timeBeats     // OFFSET nudges each echo off the grid
                if tau < lo || tau >= mEnd { continue }                     // half-open: fires in exactly one window (`lo`: windows tile exactly, see above)
                // FEED DELAY = the first echo's send level · FEEDBACK = the per-echo decay ratio (tail length)
                let v = Int((Double(e.vel) * e.feedDelay * pow(e.decay, Double(k - 1))).rounded())
                if v < 1 { continue }                                       // level floor kills the tail
                let n = Int(e.note) + k * e.pitch                           // PITCH: climb/descend each echo (flat semitones)
                guard n >= 0 && n <= 127 else { continue }
                let onT = sampleOf(musical: tau, beatPos: beatPos, beatsPerSample: beatsPerSample,
                                   windowStart: windowStart, S: S, a: a)
                euclideousStrikeGateBeat = tau - e.shift   // EMITTER TOGGLES §2.2
                euclideousStrikeMuteBeat = tau   // MUTE TAB: a deferred strike is judged at ITS own musical onset (adversarial review 2026-11-02)
                let offT = e.gateBeats.isInfinite ? Int64.max : sampleOf(musical: tau + e.gateBeats, beatPos: beatPos, beatsPerSample: beatsPerSample,
                                    windowStart: windowStart, S: S, a: a)
                var tailBus = e.busMask
                var tailOuts: UInt8? = e.outsOverride == 0xFF ? nil : e.outsOverride
                if (e.outsExclude != 0 || e.outsOnly != 0x0F) && tailOuts == nil {
                    // EMITTER RATCHET: the part's routing as it stands NOW — less the outputs the hit's emitter ratchets took over (the ordinary strike), or only the ratcheting output (its own strikes) — never a frozen copy of the set made at the hit,
                    // which would ignore a jack tapped since. Several parts are struck once, under the lowest.
                    var union: UInt8 = 0, m = tailBus
                    while m != 0 { let part = Int(m.trailingZeroBitCount); m &= m &- 1; union |= part < 8 ? partOut[part] : 0x0F }
                    union &= 0x0F
                    let rest = union & ~e.outsExclude & e.outsOnly
                    if union != 0 && rest == 0 { continue }          // nothing it is routed to is this strike's output any more
                    tailOuts = rest; tailBus = UInt8(1) << UInt8(tailBus.trailingZeroBitCount)
                }
                emitArtic(note: UInt8(n), busMask: tailBus, outsOverride: tailOuts, onSample: onT, offSample: offT,
                          windowEnd: windowEnd, velocity: UInt8(min(127, v)), out: out, diag: &diag)
            }
        }
        euclideousStrikeLane = -1
        euclideousStrikeRank = 0
        euclideousStrikeSecondDrum = false   // DRUM SWAP VISUAL §1
        euclideousStrikeKitRank = 0          // KIT GRID PLAY §5.1
        euclideousStrikeEndsOnNext = true   // GATE TAB §2.4
    }

    /// The shared subdivision-tick scaffold for ARP and RATCHET. Walks every tick of length `sub`
    /// in this window that belongs to `effColumn`, dedups per row, and hands the body the tick's
    /// index, musical beat, and unwarped on/off sample times. `gateFraction` sets the note length
    /// as a fraction of `sub` (truncated at the column boundary). The body decides WHAT to emit;
    /// this owns the timing — so the boundary/dedup logic lives in exactly one place.
    /// Return from the body to skip a tick (the equivalent of `continue`).
    ///
    /// CLOCK driver retiming (Paul 2026-09-26, final spec — DRAWN mode's grid: "a variable number of steps, each
    /// step a mutually exclusive speed, and another row on the same grid for glide"): `clockCell`/`clockFrom`/
    /// `clockTo`/`cycleBeats` are defaulted — every caller that omits them, and every call where `clockTo <=
    /// clockFrom` (no driver, or no CLOCK stage upstream of it), takes the exact code path this function always
    /// has; byte-identical. When present, the tick SEARCH runs in the CLOCK-transformed LOCAL beat space (so the
    /// driver's rhythm genuinely speeds up/slows down/glides per the authored lane), but the column-membership
    /// gate and all sample scheduling still key off the REAL beat each local tick maps back to — columns are
    /// upstream of CLOCK, untouched (the sovereign law) — so a candidate is inverted back to real time immediately
    /// on discovery, before anything else reads it. Only the LOCAL `mTickBeat` handed to `body()` stays local,
    /// since note-SELECTION (`phaseIndex`→`arpPick`) is correctly a function of the driver's own local rhythm,
    /// never of real time.
    private func iterateTicks(row: Int, effColumn: Int, sub: Double, gateFraction: Double,
                              beatPos: Double, windowBeats: Double, windowStart: Int64,
                              beatsPerSample: Double, S: Double, a: Double, columns: Int = Snap.cols,
                              lineIndex: Int = 0,   // which of this row's up-to-tickDedupSlotsPerRow lines this call is (EUCLID only; every other caller keeps the default, landing on slot 0 — byte-identical to the old single-scalar-per-row dedup)
                              tickFrom: Double = -Double.infinity, tickBefore: Double = Double.infinity,   // LANE LOCK: a window split at a lock line runs the lane twice — ticks before the line, then ticks from it (the default is every tick: byte-identical)
                              // RHYTHM POLISH (2026-10-22): how many STEPS into its tick cell this tick's hit sounds (0 for no hit / no timing ⇒ byte-identical). A delay is always < 1 step, so a hit stays inside its own cell; the
                              // tick is DUE when its strike beat — not its cell start — has reached the window's end, and the body is handed the strike beat.
                              strikeDelaySteps: (Int64) -> Double = { _ in 0 },
                              // LOADED LANES PLAY (2026-12-24), read by the fill walk only: some hit of this lane sounds after its step has begun (`strikeDelaySteps` is not always 0); and the rhythm restart a beat counts from, with the one after it.
                              lateHits: Bool = false, rhythmAt: (Double) -> (origin: Double, next: Double) = { _ in (0, .infinity) },
                              fill: EuclideousFillPlan? = nil,   // FILL ferry (2026-11-13): a per-lane fill; nil / inactive ⇒ the loop below is byte-identical to today
                              _ body: (_ tick: Int64, _ mTickBeat: Double,
                                       _ onTime: Int64, _ offTime: Int64) -> Void) {
        euclideousFillStepScaleNow = 1; euclideousFillRankOffsetNow = 0; euclideousFillVelFactorNow = 1; euclideousFillRollNow = 1; euclideousFillGateScaleNow = 1; euclideousFillHitsNow = 0; euclideousFillForceHitNow = false   // FILL: neutral for the ×1 / non-fill path; the fill loop sets them per slot (§2.3 hits, §2.4 step scale, §2.5 rank climb + roll, §2.6 swell + LAND gate/force)
        euclideousFillNotesNow = 0; euclideousFillSlotOddNow = false; euclideousFillBarNow = Int.min   // FILL TAB V2 §2.3 NOTES: neutral off a region
        euclideousFillPoolLitNow = 0; euclideousFillLandNow = false   // FILL POOL: neutral off a region (the DRUM PRODUCE branch keys on a non-zero lit set)
        // The region and the fill's drum hit are this lane's own too (2026-12-29, Paul's yes): they stood from the slot in flight, so a lane with no fill of its own read the filling lane's until that lane's next plain step. Its steps at OFF sounded
        // meanwhile (velocity or gate; in 1.1.0 too), and a drum lane's own ratchet was quiet (DRUM RATCH §3.5 means the lane's own fill).
        euclideousFillRegionNow = nil; euclideousFillDrumHitNow = false
        euclideousFillOriginNow = fill?.originBeat ?? 0
        let dedupSlot = row * Router.tickDedupSlotsPerRow + min(max(0, lineIndex), Router.tickDedupSlotsPerRow - 1)
        let mStartReal = musicalOf(beatPos, stepBeats: S, a: a)
        let mEndReal = musicalOf(beatPos + windowBeats, stepBeats: S, a: a)
        // `originRef: mStartReal` throughout this call — a single stable span-anchor reference for the whole
        // window, so every tick discovered below agrees on the same origin regardless of how many are found.
        let mStart = mStartReal, mEnd = mEndReal

        guard let fill = fill, fill.active else {
            // ---- NON-OVERRIDE: the existing loop, byte-identical ----
            // floor, not ceil: a tick AT a column boundary sits between render windows — the previous
            // column's window rejects it (wrong column) and ceil would round past it, dropping the
            // column's first note. floor + the == dedup catches it once (fired slightly late, clamped).
            let firstTick = Int64((mStart / sub).rounded(.down))
            let lastT = Int64((mEnd / sub).rounded(.down))
            guard firstTick <= lastT else { return }
            for tick in firstTick...lastT {
                let mTickBeat = Double(tick) * sub   // LOCAL beat — feeds body() for note-selection only, never scheduling
                let mTickBeatReal = mTickBeat
                if mTickBeatReal + 1e-9 >= sceneTickBefore { continue }   // SCENES: the line's own tick belongs to the scene
                if sceneFreshLanes & (UInt8(1) << UInt8(lineIndex & 7)) != 0, sceneStepIsOver(mTickBeatReal, delay: strikeDelaySteps(tick) * sub) { lastTick[dedupSlot] = tick; continue }   // …and a step that began before it is not the scene's
                if mTickBeatReal + 1e-9 < loadJoinBeat, mTickBeatReal + strikeDelaySteps(tick) * sub + 1e-9 < loadJoinBeat { lastTick[dedupSlot] = tick; continue }   // LOADED LANES PLAY §2.2: a document loaded mid-run — this hit was over before it joined
                if mTickBeatReal + 1e-9 < tickFrom || mTickBeatReal + 1e-9 >= tickBefore { continue }   // LANE LOCK: before the dedup, so the other segment still gets this tick
                let delayBeats = strikeDelaySteps(tick) * sub
                if delayBeats > 0 && mTickBeatReal + delayBeats > mEnd + 1e-9 { continue }   // RHYTHM POLISH: its strike falls in a later window — leave `lastTick` alone so that window fires it
                let tickStep = Int((mTickBeatReal / S).rounded(.down))
                let tickTrueCol = ((tickStep % columns) + columns) % columns   // wrap over the ROW's loop length (Lr < 8 → the short loop re-fires each pass)
                if !forceColumnHold && lapColumn(laneMask: rowHeld[row], absoluteStep: tickStep, trueColumn: tickTrueCol) != effColumn { continue }   // PER-ROW LAP
                // Struck already. A step ON the line between two windows goes out at the first one's end; the second can start a rounding short of that line, and `floor` then looks back a whole step: the one before was struck again, and this one with it (review
                // 2026-12-24). A last step no more than 1e-3 beats ahead is that rounding; further ahead the host has gone back, and its steps play again.
                if tick == lastTick[dedupSlot] || tick < lastTick[dedupSlot] && Double(lastTick[dedupSlot]) * sub - mStart < 1e-3 { continue }
                lastTick[dedupSlot] = tick
                let onTime = sampleOf(musical: mTickBeatReal + delayBeats, beatPos: beatPos, beatsPerSample: beatsPerSample,
                                      windowStart: windowStart, S: S, a: a)
                let colEnd = columnStart(mTickBeatReal, S) + S
                let mOff = min(mTickBeat + sub * gateFraction, colEnd)
                let offTime = sampleOf(musical: mOff, beatPos: beatPos, beatsPerSample: beatsPerSample,
                                       windowStart: windowStart, S: S, a: a)
                euclideousStrikeHitBeat = mTickBeat + delayBeats   // STRIP OUTPUT: the hit every strike of this body belongs to
                body(tick, mTickBeat + delayBeats, onTime, offTime)
            }
            return
        }

        // ---- FILL OVERRIDE: walk the window's segments; within an armed bar's region [F,E) the lane runs at sub/m, else ×1 ----
        // §2.2/§2.3 (Paul 2026-11-13: CONTINUE THE WALK FORWARD, not a loop): a region is a run at speed m from F to E; outside it
        // the lane is ×1 and the step at E rejoins. A boundary fires on crossing (`==` fires); the step at E belongs to ×1.
        // FORWARD: the lane step whose host time is t_s plays step (j0+s). REVERSE: it plays the mirror (j0+N−1−s) — the host TIME is
        // unchanged, only the CONTENT tick remaps (§2.3). §2.7 BREAK skips a slot's body (the slot still counts, k advances).
        // `body` gets the synthetic tick `contentK + originHostTick` (so the chain phase's localT = contentK) and the REAL host beat.
        let L = max(1e-6, fill.beatsPerBar)
        // LOADED LANES PLAY (2026-12-24): a late hit (OFFSET between two steps, a fine TILT) sounds up to one step after its step begins, mostly in a LATER window than the one the step began in. The plain loop above meets that
        // step again (`floor`). This walk starts at the first step that BEGINS in the window, so it did not: the hit was left for a later window and never struck, and a whole lane could be silent from one start and play from
        // the next, by where its steps fell in the host's buffer. A lane with late hits is walked from one step before the window (its longest: a fill at ×½ doubles it); of those steps only a hit still to come is struck, and nothing they read is remembered.
        // The same for a rhythm RESTART inside the window: the walk counted the whole window from the restart it began in, so the first step after the new one was struck only when a window happened to start there. Each stretch
        // counts from its own restart now, and ends at the next.
        // Nothing that begins before beat 0 sounds after it, so from beat 0 on the look-back stops there; a host that counts in starts below it, and the lane plays there too.
        let longest = sub / min(1, fill.one.m, fill.two.m)
        var segStart = !lateHits ? mStart : mStart < 0 ? mStart - longest : max(0, mStart - longest)
        let fresh = lastTick[dedupSlot] == -1 || lastTick[dedupSlot] == Int64.min   // nothing struck yet in this run
        let lateSlack = fresh ? 1e-9 : 2 * beatsPerSample   // a window need not begin exactly where the last one ended; what that one struck, the dedup holds back
        var segGuard = 0
        while segStart < mEnd - 1e-9, segGuard < 512 {
            segGuard += 1
            let lookingBack = segStart < mStart - 1e-9
            var (o, nextRestart) = rhythmAt(segStart)
            if segStart < -1e-9, o > segStart { o = -4096 * sub }   // below beat 0 the restart it counts from is still to come, and a fill's slots, counted from it, fell in the wrong places, many at one instant: any earlier step of the lane's grid gives the same steps, in order
            let originHostTick = Int64((o / sub).rounded(.down))   // the rhythm origin in host-tick units
            let barN = Int((segStart / L + 1e-9).rounded(.down))
            let barLineNext = Double(barN + 1) * L
            let latchLane = min(max(0, lineIndex), 3)
            var latchCopy = euclideousFillOwnerLatches[latchLane]
            let region = lookingBack ? fill.region(bar: barN, at: segStart, latch: &latchCopy) : fill.region(bar: barN, at: segStart, latch: &euclideousFillOwnerLatches[latchLane])   // FILL TWO §2.2 whose bar it is, §2.7 held for the bar once its region begins
            let inFill = region.map { segStart >= $0.F - 1e-9 && segStart < $0.E - 1e-9 } ?? false
            var run = EuclideousRateRun()
            var j0: Int64 = 0, N = 0
            if inFill, let rg = region {
                run.active = true; run.startBeat = rg.F; run.endBeat = rg.E; run.multiplier = rg.m; run.runBarIndex = Int64(rg.barIndex)
                j0 = euclideousFillFirstStep(rg, origin: o, sub: sub)
                N = euclideousFillCount(rg, origin: o, sub: sub)
                if rg.order == .shuffle, euclideousFillOrderBuffered(rg, count: N) { euclideousFillShuffle(lane: rg.lane, bar: rg.barIndex, count: N, into: &euclideousFillShufBuf) }   // §2.2: build this region's permutation ONCE into the reused scratch
            }
            var segEnd = min(mEnd, run.active ? run.endBeat : barLineNext)
            if !inFill, let rg = region, rg.F > segStart + 1e-9, rg.F < segEnd { segEnd = rg.F }   // a ×1 segment stops at the fill's start
            segEnd = min(segEnd, nextRestart)   // split at a restart: the restart schedule reads the real beat there
            if lookingBack { segEnd = min(segEnd, mStart) }
            let subEff = run.active ? sub / run.multiplier : sub
            let rush = run.active && region?.curve == .rush   // §2.1: RUSH's rate rises F→E; the slot↔host mapping is the curve, not the linear ×m
            let runId = run.active ? run.runBarIndex : Int64(barN)
            // §2.1/§2.3: seed the first lane step at/after segStart. RUSH seeds through its own elapsed (the exact inverse of
            // euclideousFillSlotHostBeat) so a window starting mid-region resumes at the right slot; STEADY/×1 use the linear elapsed (byte-identical).
            let elapsedSeed = rush ? euclideousFillRushElapsed(region!, origin: o, hostBeat: segStart) : euclideousLaneElapsed(hostBeat: segStart, origin: o, run: run)
            var k = Int64((elapsedSeed / sub - 1e-9).rounded(.up))   // '==' fires
            var stepGuard = 0
            while stepGuard < 100_000 {
                stepGuard += 1
                let hostBeat = rush ? euclideousFillSlotHostBeat(region!, origin: o, sub: sub, slot: Int(k - j0))
                                    : euclideousLaneHostBeat(elapsedSinceOrigin: Double(k) * sub, origin: o, run: run)
                if hostBeat >= segEnd - 1e-9 { break }
                defer { k += 1 }
                // §2.1: the slot's own host length — RUSH shortens it as the rate rises; STEADY/×1 = subEff (byte-identical).
                let slotLen = rush ? euclideousFillStepHostLength(region!, origin: o, sub: sub, slot: Int(k - j0)) : subEff
                // §2.7 BREAK: a slot whose host start is in the region's last quarter strikes nothing, but still counts (k advances).
                if run.active, let rg = region, euclideousFillBreakDrops(rg, hostBeat: hostBeat) { continue }
                // §2.2 ORDER: the CONTENT step the time-slot plays — FWD k, else the REV/BOUNCE/SHUFFLE remap (euclideousFillSourceStep returns the absolute lane step j0+index; FWD / >cap ⇒ k, byte-identical).
                let contentK = run.active ? euclideousFillSourceStep(region!, origin: o, sub: sub, count: N, slot: Int(k - j0), shuffle: region!.order == .shuffle ? euclideousFillShufBuf : nil) : k
                let tick = contentK + originHostTick
                if hostBeat + 1e-9 >= sceneTickBefore || (sceneFreshLanes & (UInt8(1) << UInt8(lineIndex & 7)) != 0 && sceneStepIsOver(hostBeat, delay: strikeDelaySteps(tick) * slotLen)) { continue }   // SCENES
                if hostBeat + 1e-9 < tickFrom || hostBeat + 1e-9 >= tickBefore { continue }   // LANE LOCK split segment
                let delayBeats = strikeDelaySteps(tick) * slotLen
                if delayBeats > 0 && hostBeat + delayBeats > mEnd + 1e-9 { continue }   // its hit falls in a later window, which looks back for it
                if lookingBack && (delayBeats <= 0 || hostBeat + delayBeats < mStart - lateSlack) { continue }   // it has sounded (or was over before this start)
                if lookingBack && fresh && hostBeat < -1e-9 && hostBeat + slotLen > -1e-9 && hostBeat + 1e-9 < musicalOf(euclideousListenTransportStartBeat, stepBeats: S, a: a) { continue }   // a run that began just before beat 0 begins AT beat 0: the step it fell in is passed over (the loop above does so too, its `lastTick` starts at −1)
                let tickStep = Int((hostBeat / S).rounded(.down))
                let tickTrueCol = ((tickStep % columns) + columns) % columns
                if !forceColumnHold && lapColumn(laneMask: rowHeld[row], absoluteStep: tickStep, trueColumn: tickTrueCol) != effColumn { continue }
                // per SLOT (k since this restart), so each slot fires once; reverse never double-fires. The restart is part of it: a rhythm that restarts on every step has the same k each time, and was silent for the rest of the bar
                let key = euclideousRateDedupKey(laneStep: k &+ (Int64((o * 960).rounded()) &<< 20), runId: runId)
                if key == lastTick[dedupSlot] { continue }
                lastTick[dedupSlot] = key
                euclideousFillOriginNow = o
                euclideousFillStepScaleNow = slotLen / sub   // §2.4: 1/m in a STEADY region, RUSH's per-slot ratio, 1 on a ×1 segment — the body's gate + ratchet spacing read it
                euclideousFillRegionNow = run.active ? region : nil   // GATE ABS | REL AND OFF: the due scan starts from this slot
                if run.active {   // §2.4/§2.5/§2.6: the RANKS climb + ROLL count + SWELL factor for this time-slot (s = k − j0); the body reads them at rank→pitch, at the ratchet nRep and in strikeChord
                    let s = Int(k - j0)
                    euclideousFillRankOffsetNow = euclideousFillRankOffset(ranks: region?.ranks ?? 0, slot: s, count: N, shape: region?.shape ?? .climb)   // §2.4 SHAPE (CLIMB = the old formula ⇒ byte-identical)
                    euclideousFillRollNow = euclideousFillRollCount(roll: region?.roll ?? 0, slot: s, count: N)   // §2.5 ROLL (0 ⇒ 1 ⇒ byte-identical)
                    euclideousFillVelFactorNow = euclideousFillSwellFactor(swell: region?.swell ?? 0, slot: s, count: N)
                    euclideousFillGateScaleNow = 1   // LAND is a ×1-rejoin thing, never inside the region
                    // §2.3 HITS (KEEP ⇒ 0 ⇒ byte-identical). FILL TAB V2 BUILD: k < ⌈N/2⌉ follows the pattern but still
                    // forces the per-step walk advance (code 3 — the body's hit-test reads it as KEEP, the walk reads ≠ 0,
                    // the as-built ALL/FLIP mechanism); k ≥ ⌈N/2⌉ sounds like ALL.
                    switch region?.hits ?? .keep {
                    case .keep:  euclideousFillHitsNow = 0
                    case .all:   euclideousFillHitsNow = 1
                    case .flip:  euclideousFillHitsNow = 2
                    case .build: euclideousFillHitsNow = s >= (N + 1) / 2 ? 1 : 3
                    }
                    euclideousFillNotesNow = {   // FILL TAB V2 §2.3 NOTES (RIFF ⇒ 0 ⇒ byte-identical)
                        switch region?.notes ?? .riff { case .riff: return 0; case .flat: return 1; case .pedal: return 2; case .oct: return 3; case .chord: return 4 }
                    }()
                    euclideousFillSlotOddNow = s % 2 == 1
                    euclideousFillBarNow = region?.barIndex ?? Int.min
                    euclideousFillForceHitNow = false
                    // FILL · DRUMS §2.3: the lit drums + order + slot the DRUM PRODUCE branch picks from (inert on a MELODIC lane — DRUM PRODUCE is kitLane-gated). SHUFFLE's per-slot draw is seeded from (lane, bar, slot).
                    euclideousFillPoolLitNow = euclideousFillPoolLitSet(region?.poolLit ?? 0x0F)   // FILL POOL §2.1: the lit slots (never 0 inside a region)
                    euclideousFillDrumOrderNow = region?.fillDrumOrder ?? .run
                    euclideousFillSlotNow = s; euclideousFillNNow = N
                    euclideousFillShuffleRNow = euclideousFillDrumOrderNow == .shuffle ? euclideousFillDrumShuffleDraw(lane: lineIndex, bar: region?.barIndex ?? barN, slot: s) : 0
                    euclideousFillLandNow = false
                } else {
                    euclideousFillRankOffsetNow = 0; euclideousFillRollNow = 1; euclideousFillHitsNow = 0
                    euclideousFillNotesNow = 0; euclideousFillSlotOddNow = false; euclideousFillBarNow = Int.min   // FILL TAB V2: neutral on the ×1 rejoin segments
                    // §2.6 LAND: the first ×1 step at/after a LAND region's end E (= the bar start b·L of the bar after it) lands with vel ×1.3 + gate ×2, and (part b) STRIKES even on a rest — a definite landing note. A per-slot test (no carried state) so it fires on the right slot whatever window it lands in; off ⇒ byte-identical.
                    let b = Int((hostBeat / L + 1e-9).rounded(.down))
                    let landHere = (fill.regionPlayed(bar: b - 1, latch: euclideousFillOwnerLatches[latchLane])?.land ?? false) && hostBeat - Double(b) * L >= -1e-9 && hostBeat - Double(b) * L < sub - 1e-9
                    // FILL POOL §2.6 (Paul 2026-12-12, "pattern only"): on a DRUM lane LAND adds the lane's LAND note on this step and leaves the lane's own
                    // drum alone — no forced strike on a rest, no ×1.3, no gate ×2 (DRUM PRODUCE strikes the LAND note; the per-hit block opens for it
                    // on a rest step). A MELODIC lane's LAND is as built (`fill.isDrum` false ⇒ byte-identical).
                    let landMelodic = landHere && !fill.isDrum
                    euclideousFillVelFactorNow = landMelodic ? 1.3 : 1
                    euclideousFillGateScaleNow = landMelodic ? 2 : 1
                    euclideousFillForceHitNow = landMelodic
                    euclideousFillPoolLitNow = 0; euclideousFillLandNow = landHere && fill.isDrum
                }
                let onTime = sampleOf(musical: hostBeat + delayBeats, beatPos: beatPos, beatsPerSample: beatsPerSample,
                                      windowStart: windowStart, S: S, a: a)
                let colEnd = columnStart(hostBeat, S) + S
                let mOff = min(hostBeat + slotLen * gateFraction, colEnd)
                let offTime = sampleOf(musical: mOff, beatPos: beatPos, beatsPerSample: beatsPerSample,
                                       windowStart: windowStart, S: S, a: a)
                euclideousStrikeHitBeat = hostBeat + delayBeats   // STRIP OUTPUT
                body(tick, hostBeat + delayBeats, onTime, offTime)
            }
            segStart = segEnd
        }
    }

    // MARK: - the render-side pass

    // COLUMN TRANSITION (§7) — extracted so the uniform fast-path AND the per-row multi-clock path share it VERBATIM
    // (Paul 2026-08-21 housekeeping; byte-identical to the two inline blocks it replaced). `onlyRow` nil = the whole
    // grid on the global clock (uniform); r = just that row on its own clock (multi). `prevEdge` is the caller's edge
    // tracker (`prevEffColumn` / `prevEffColumnRow[r]`); the NEW edge is returned. On a transition: truncate the row's
    // voices at the boundary (legato drones survive), reset its tick state, then emit the new column's HELD + ECHO
    // content once. `forceColumnHold` re-runs the holds every window (SUSTAIN); a single-column lap with an empty pool
    // reconciles orphaned drones. The edge trackers are read ONLY here, so assigning `prevEdge` after the emits (vs the
    // old before) is behaviour-identical.
    @inline(__always)
    private func emitColumnTransition(box: SnapshotBox, effCol: Int, prevEdge: Int, onlyRow: Int?,
                                      S: Double, a: Double, mNow: Double, pass: Int, tempo: Double,
                                      beatPos: Double, beatsPerSample: Double, windowStart: Int64, windowEnd: Int64,
                                      cycleBeats: Double,   // the row's real pass length — see emitColumnHolds's own doc comment
                                      heldActive: Bool, pinned: Bool = false, pool: NotePool, out: MIDIEmitter?, diag: inout KernelDiag) -> Int {
        let savedPass = diag.pass
        diag.pass = pass
        defer { diag.pass = savedPass }
        if effCol != prevEdge {
            if (onlyRow == nil ? anyVoiceActive() : anyVoiceActiveInRow(onlyRow!)) {
                let boundaryMusical = columnStart(mNow, S)                  // start of effCol
                let realB = realOf(boundaryMusical, stepBeats: S, a: a)
                let off = max(0, (realB - beatPos) / beatsPerSample)
                closeExceptLegatoHolds(atSample: windowStart + Int64(off), out: out, onlyRow: onlyRow)
            }
            if let rr = onlyRow { resetTickDedup(row: rr); strumProgress[rr] = 0; lastGenStep[rr] = Int64.min }
            else { resetAllTickDedup(); for r in strumProgress.indices { strumProgress[r] = 0; lastGenStep[r] = Int64.min } }
            return effCol
        }
        return prevEdge
    }

    func process(box: SnapshotBox,
                 pool: NotePool,
                 playing: Bool,
                 beatPos: Double,
                 tempo: Double,
                 beatsPerBar: Double = 4.0,   // FERRY §3: the host's real beats-per-bar — read from the musical context block, NEVER derived from the grid's own stepRate/column count
                 sampleRate: Double,
                 timestampSample: Double,
                 frameCount: UInt32,
                 forceColumn: Int = -1,   // PLAY: THIS CELL — freeze the effective column here (isolated ungated play), −1 = normal
                 laneMask: UInt16 = 0,
                 panic: Bool = false,
                 euclideousAllNotesOff: Bool = false,
                 euclideousSoloLive: UInt16 = 0,
                 euclideousPartSoloLive: UInt16 = 0,   // PER-PART SOLO (MIX v2): the part mask's live word, same hand-off
                 euclideousPendingRolls: EuclideousPendingRollSlots = EuclideousPendingRollSlots(),
                 euclideousHoldOverrides: EuclideousPendingRollSlots = EuclideousPendingRollSlots(),
                 euclideousLockLive: UInt64 = 0,
                 euclideousTestLive: UInt16 = 0,   // INPUTS TEST (2026-11-08): 0 = none; 0x100 | lane auditioning its pool
                 euclideousKitAudWord: UInt32 = 0,   // KIT SOURCE §4.8: one-shot editor audition — seq(16)|lane(2)|vel(7)|note(7), played once per seq change
                 euclideousCCPreviewWord: UInt32 = 0,   // CC PARTS §5: a HIGH / LOW drag while stopped — 0x8000_0000 | seq(8) << 16 | slot(4) << 8 | value(7); 0 = none
                 euclideousNotesAuditionLive: UInt16 = 0,   // NOTES AUDITION (2026-11-11): 0 = none; 0x100 | (lane<<4) | position — the held STACK cell, the lane's only lit note while held
                 euclideousDrumHoldLive: UInt64 = 0,   // DRUM HOLD AND KIT TRIM §1.4: per lane 16 bits, 0x8000 | selector<<8 | note (selector 0 = MAIN, 1–8 = kit rank)
                 euclideousDrumAuditionLive: UInt16 = 0,   // DRUM POOL HOLD (2026-12-08): 0 = none; 0x100 | (lane<<4) | cell (0 = DRUM, 1-8 = kit rank) — every hit of the lane plays only the held pitch
                 euclideousRiffColumnHold: UInt8 = 0,   // Scrub ferry (2026-11-16): the three GLOBAL live holds — 0 = none, 1…8 (read once per window; substitute the note at every lane's hit)
                 euclideousRiffRankHold: UInt8 = 0,
                 euclideousStackRankHold: UInt8 = 0,
                 euclideousLoopLo: UInt8 = 0, euclideousLoopHi: UInt8 = 0,   // RIBBON SETTINGS §9: the GLOBAL loop span (columns lo…hi, 1…8; 0 = no loop) — an included lane's riff reads a loop walk over it
                 sceneFlush: Bool = false,
                 emitterWord: UInt64 = 0,   // EMITTER TOGGLES §2.1 (`FourfoldEmitterWord`): 0 = no Controller has put an output out
                 out hostOut: MIDIEmitter?,
                 diag: inout KernelDiag) {
        // CC PARTS §4.1: while a new-order slot is on (or one of its hits waits for a later window), this window's messages pass through the stage, which puts such a slot's hit value ahead of the notes of its sample.
        // Declared first, so that it is handed on last: after every other `defer` of this function has sent what it sends. No such slot ⇒ `out` is the host's own emitter, as it always was.
        let ccStaged = hostOut != nil && (ccPendingAny || (box.euclideousParams?.value.emitterCCs.anyNewOrder ?? false))
        if ccStaged { ccStage.target = hostOut }
        let out: MIDIEmitter? = ccStaged ? ccStage : hostOut
        defer { if ccStaged { ccStage.flush(); ccStage.target = nil } }
        // RESTART UNITS: the lane-clock pre-pass keeps a lane's chains between windows, and with them a reference to its restart schedule — which the snapshot box owns. Drop it before this window ends (the box is still alive then), so the render thread can
        // never be the one to release the last reference (and free the tables) when a republish retires the box.
        defer { for i in 0..<8 where laneClocks[i].chains.schedule != nil { laneClocks[i].chains.schedule = nil } }
        // SCENES §2.6: the start point dies the moment the transport stops, loops or seeks (the box may still carry it until the page has heard).
        let sceneWindowBeats = sampleRate > 0 ? Double(frameCount) * tempo / 60.0 / sampleRate : 0
        if gateRunEnds(playing: playing, beatPos: beatPos, windowBeats: sceneWindowBeats) { gateRun &+= 1 }
        if !playing || (scenePrevValid && abs(beatPos - scenePrevEnd) > 1e-3) {
            sceneStartDeadToken = max(sceneStartDeadToken, box.sceneStartToken)
            if scenePrevValid { sceneRun &+= 1 }
        }
        scenePrevValid = playing; scenePrevEnd = beatPos + sceneWindowBeats
        let sceneAlive = box.sceneStartToken > sceneStartDeadToken
        sceneStartNow = sceneAlive && box.sceneStartBeat > 0 ? box.sceneStartBeat : 0
        sceneChordsNow = sceneAlive ? box.sceneChords : .zero         // a landing in the first bar has no start point, but the chords' place all the same
        if pendingReset { pendingReset = false; performReset() }   // deferred reset — runs on the render thread (no race with the control-thread reset())
        tickRamps(atSample: Int64(timestampSample))   // §7: advance any in-flight .parameterRamp before this window's over() reads
        self.beatsPerBar = beatsPerBar              // FERRY §3: this render's real bar length, in this engine's own beat unit (quarter notes)

        busChannels = box.busChannels               // delta §7: per-bus stamp channels, this render
        emitterWindowSerial &+= 1                     // EMITTER RATCHET: a new window — a same-sample cache entry from the last one is never shared
        // CARD BACKS: part → outputs, this window — read from the very lines the row renders (`euclideousLines` carries `riffOutMask` / `notesOutMask`; a lane without them routes both parts to its own output). Fixed-size, no allocation.
        do {
            var pm = SIMD8<UInt8>(1, 1, 2, 2, 4, 4, 8, 8)
            if let lines = box.euclideousParams?.value.euclidLines {
                for lane in 0..<min(4, lines.count) { pm[2 * lane] = lines[lane].riffOutMaskResolved(lane: lane); pm[2 * lane + 1] = lines[lane].notesOutMaskResolved(lane: lane) }
            }
            partOut = pm
        }
        // MUTE TAB (output mute; cell size reworked to a host-relative UNIT, MUTE TAB EMITTER ROLL ferry 2026-11-09): the 16-cell grid spans 16 × `muteUnit` (1/16 · 1/8 · 1/4 · BAR = ¼ · ½ · 1 beat · one bar),
        // so every output at a given unit sweeps at the SAME speed — unlike the old `passes × homePass / 16`, which was each output's HOME lane's pass and made faster lanes' rows race. Read once per window;
        // `anyMuted` false (the default) ⇒ `euclideousOutputMuteAny` stays false and `emitOneOutput` never runs the gate or the §2.3 off-clamp (byte-identical). Element-mutated, so no render-path allocation.
        do {
            // EMITTER TOGGLES §2.1: what a Controller has put out is laid over the mutes HERE, the one place they are read (an output on its way out or in this window keeps its own cells: `gateHears` has the line)
            if emitterWord != 0 || gateOn { gateBegin(emitterWord, playing: playing, beatPos: beatPos, beatsPerSample: tempo / 60.0 / sampleRate, windowStart: Int64(timestampSample), frames: Int64(frameCount), sampleRate: sampleRate, out: out) }
            let shut = gateOn ? gateOut & gateTo : 0
            if gateOn { let m = box.euclideousParams?.value.outputMutes ?? EuclideousOutputMutes(); for o in 0..<4 { gateSceneCells[o] = m[o].cells16; gateSceneUnits[o] = euclideousMuteUnitBeats(m[o].muteUnit, beatsPerBar: beatsPerBar) } }
            if let own = box.euclideousParams?.value.outputMutes, own.anyMuted || shut != 0 {
                let om = outOutputsIn(own, out: shut)
                euclideousOutputMuteAny = true
                for o in 0..<FourfoldPorts.outputCount {
                    euclideousOutputMuteCells[o] = om[o].cells16
                    euclideousOutputMuteUnitBeats[o] = euclideousMuteUnitBeats(om[o].muteUnit, beatsPerBar: beatsPerBar)
                }
            } else {
                euclideousOutputMuteAny = false
            }
        }
        curBox = box                                // for the reel's machine-by-cell note tag (openVoice reads the sounding machine's hue)
        heldColumns = laneMask                      // §5b lap: held column keys, this render
        // PER-ROW LAP (Paul 2026-08-19): the scene may set a per-row loop mask (BUILD's two grids loop independently);
        // else every row shares the global ephemeral lap (GRID tab = today). When set, the render goes down the per-row
        // path (rows may lap different columns), and each row reads rowHeld[r].
        let perRowLap = box.rowLaneMask.count == Snap.rows
        for r in 0..<Snap.rows { rowHeld[r] = perRowLap ? box.rowLaneMask[r] : laneMask }
        busEnabledMask = box.busEnabledMask         // delta §6a: enabled emitters, this render
        // ---- window in samples; global (non-cell) timing ----
        let windowStart = Int64(timestampSample)
        renderStart = windowStart                   // POCKET: the earliest sample a pushed note may land on
        let windowEnd = windowStart + Int64(frameCount)

        // delta §6a: an emitter that just went enabled→disabled closes its sounding notes IMMEDIATELY
        // (own cable + its All copy; a shared-channel note survives on All via another enabled owner).
        if busEnabledMask != prevBusEnabledMask {
            let turnedOff = prevBusEnabledMask & ~busEnabledMask
            for bus: UInt8 in 0..<UInt8(FourfoldPorts.busCount) where turnedOff & (1 << bus) != 0 { closeBus(bus, atSample: windowStart, out: out) }
            prevBusEnabledMask = busEnabledMask
        }
        let beatsPerSample = tempo / 60.0 / sampleRate
        fBeatPos = beatPos; fBeatsPerSample = beatsPerSample; fWindowStart = windowStart; fSampleRate = sampleRate   // this render's beat conversion (the LANES mute sweep, the RIFFS sequencer step, NOTE VIEW's host time)
        // KIT SOURCE §4.8: the one-shot kit-editor audition — fire once per seq change (a key/rank tap). Placed BEFORE the `!playing` early-out and the source early-out, and independent of the transport, so a tap ALWAYS previews — even while the host is stopped and with no source / nothing held.
        if let euLines = box.euclideousParams?.value.euclidLines, euclideousKitAudWord != 0 {
            let seq = Int((euclideousKitAudWord >> 16) & 0xFFFF)
            if seq != euclideousKitAudLastSeq {
                euclideousKitAudLastSeq = seq
                euclideousPlayKitAudition(lane: Int((euclideousKitAudWord >> 14) & 3), note: Int(euclideousKitAudWord & 0x7F), vel: Int((euclideousKitAudWord >> 7) & 0x7F), lines: euLines, windowStart: windowStart, windowEnd: windowEnd, out: out)
            }
        }
        // CC PARTS §5: with the transport stopped, a drag of HIGH or LOW sends that value on the slot's output, channel and number. At most one message every 10 ms, and always the last value: one that comes too soon waits here.
        if euclideousCCPreviewWord != ccPreviewSeen { ccPreviewSeen = euclideousCCPreviewWord; ccPreviewWaiting = euclideousCCPreviewWord }
        if ccPreviewWaiting != 0 {
            if playing { ccPreviewWaiting = 0 }                                       // §5.2: nothing changes while the transport runs
            else if ccPreviewLastSample == Int64.min || windowStart < ccPreviewLastSample || windowStart - ccPreviewLastSample >= Int64(0.010 * sampleRate) {
                let k = Int((ccPreviewWaiting >> 8) & 0x0F), v = Int(ccPreviewWaiting & 0x7F), o = k / Self.ccSlotsPer
                if let cfg = box.euclideousParams?.value.emitterCCs[k], cfg.on, !ccOutputFullyMuted(o), !gateOn || gateOut & (UInt8(1) << UInt8(o)) == 0, let out {
                    let ch = (busChannels[o] &- 1) & 15
                    emitModCCWire(cable: UInt8(o + 1), ch: ch, cc: cfg.ccNumber, value: v, atSample: windowStart, out: out, force: true)
                    emitModCCWire(cable: 0, ch: ch, cc: cfg.ccNumber, value: v, atSample: windowStart, out: out, force: true)
                    ccPreviewLastSample = windowStart
                }
                ccPreviewWaiting = 0
            }
        }
        let swing = min(75, max(50, over(1, box.swing)))
        let a = swing / 50.0
        var S = box.stepBeats
        let srIdx = Int(over(0, -1).rounded())
        if srIdx >= 0 && srIdx < Snap.stepRateBeats.count { S = Snap.stepRateBeats[srIdx] }
        diag.effSwing = swing

        // ---- drain scheduled gate-offs that have come due (survive across renders → no stuck note
        //      when a voice's off falls beyond its opening window). Runs regardless of transport. ----
        if gateCutting != 0 { gateEndDue(windowEnd: windowEnd, out: out) }   // EMITTER TOGGLES §2.3
        drainDue(windowStart: windowStart, windowEnd: windowEnd, out: out)
        defer { drainModeVoices(windowStart: windowStart, windowEnd: windowEnd, out: out) }   // GATE ABS | REL AND OFF §2.5: on every way out of this window
        defer { if gateOn { gateEnd(windowEnd: windowEnd, out: out) } }   // EMITTER TOGGLES: …and a line in this window has landed
        // LANE SOLO (2026-10-21): the UI's live solo word, and — BEFORE the echo ring drains and any lane strikes — the solo-silenced lanes' sounding notes end now (the live word if the page has spoken, else the snapshot's mask
        // as the last Euclideous sweep saw it). The sweep inside the Euclideous row repeats this with the authoritative mask, so the snapshot-only path (no UI) is covered too.
        soloLiveWord = euclideousSoloLive
        partSoloLiveWord = euclideousPartSoloLive
        // Scrub ferry: this window's three holds (0 = none, 1…8), read once — like `soloLiveWord`.
        scrubRiffColNow = Int(euclideousRiffColumnHold)
        scrubRiffRankNow = Int(euclideousRiffRankHold)
        scrubStackRankNow = Int(euclideousStackRankHold)
        tuttiWindowActive = false   // RIBBON SETTINGS §6.5: cleared each window; `buildTuttiFireTable` sets it only when it builds a table (so a window without the pre-pass carries no stale table)
        // RIBBON SETTINGS §9: this window's loop span (0 = none). On a fresh loop (none → set) the per-lane k-origins reset, so each lane's first hit after the loop is set reads column `lo` (§9.2); a span CHANGE during a drag keeps them (k carries on).
        loopLoNow = Int(euclideousLoopLo); loopHiNow = Int(euclideousLoopHi)
        let loopActiveNow = loopLoNow != 0
        if loopActiveNow && !loopWasActive { for i in 0..<4 { euclideousLoopOriginSet[i] = false } }
        loopWasActive = loopActiveNow
        // INPUTS TEST (2026-11-08): which lane auditions this window (−1 = none). A change in the testing lane restarts the walk at the window's first sample; it is otherwise free-running (the cursor + next-sample persist across windows).
        euclideousTestLaneNow = (euclideousTestLive & 0x100 != 0) ? Int(euclideousTestLive & 3) : -1
        if euclideousTestLaneNow != euclideousTestLaneActive {
            euclideousTestLaneActive = euclideousTestLaneNow
            euclideousTestCursor = 0
            euclideousTestNextSample = windowStart
        }
        // NOTES AUDITION (2026-11-11): a held STACK cell makes its rank the lane's ONLY lit note while held (the litOrder override below, in `runSegment`). On any change — engage, move to another cell/lane, or release — end the affected lane's
        // sounding notes now (before the echo ring drains / any lane strikes) so the audition is clean and the held note is released on lift (no stuck note). Byte-identical when the word is 0 (no cut, litOrder unchanged).
        euclideousNotesAuditionLaneNow = (euclideousNotesAuditionLive & 0x100 != 0) ? Int((euclideousNotesAuditionLive >> 4) & 3) : -1
        euclideousNotesAuditionPosNow = Int(euclideousNotesAuditionLive & 0x0F)
        if euclideousNotesAuditionLaneNow >= 0 { euclideousNotesAuditionOrder = EuclideousLitOrder(); euclideousNotesAuditionOrder.append(euclideousNotesAuditionPosNow) }
        if euclideousNotesAuditionLive != euclideousNotesAuditionWordPrev {
            if euclideousNotesAuditionWordPrev & 0x100 != 0 { cutLaneVoices(Int((euclideousNotesAuditionWordPrev >> 4) & 3), atSample: windowStart, out: out) }
            if euclideousNotesAuditionLaneNow >= 0 { cutLaneVoices(euclideousNotesAuditionLaneNow, atSample: windowStart, out: out) }
            euclideousNotesAuditionWordPrev = euclideousNotesAuditionLive
        }
        // DRUM POOL HOLD (Paul 2026-12-08): the held DRUM-mode POOL cell (read in the drum block below). On any change — engage, move, release — end the affected lane's sounding notes now, so the held
        // pitch never sticks past the lift and the lane's own drums don't ring under it. Byte-identical when the word is 0 (no cut; the drum block takes its normal path).
        euclideousDrumHoldNow = euclideousDrumHoldLive   // DRUM HOLD AND KIT TRIM §1.7
        // KIT HOLD EVERY HIT (Paul 2026-12-11): the held parts silence everything else (through the solo masks, cut by the sweep below); a lane
        // whose hold goes ON is cut so its own drums stop at once, and one whose hold goes OFF so the preview never rings past the lift.
        // A note change inside a hold cuts nothing (§2.6: each preview note ends at its own off).
        euclideousDrumHoldParts = euclideousDrumHoldPartMask(euclideousDrumHoldNow)
        if euclideousDrumHoldNow != euclideousDrumHoldPrev {
            for lane in 0..<4 {
                let sh = UInt64(lane * 16)
                if (euclideousDrumHoldNow >> sh) & 0x8000 != (euclideousDrumHoldPrev >> sh) & 0x8000 { cutLaneVoices(lane, atSample: windowStart, out: out) }
            }
            euclideousDrumHoldPrev = euclideousDrumHoldNow
        }
        euclideousDrumAuditionLaneNow = (euclideousDrumAuditionLive & 0x100 != 0) ? Int((euclideousDrumAuditionLive >> 4) & 3) : -1
        euclideousDrumAuditionCellNow = Int(euclideousDrumAuditionLive & 0x0F)
        if euclideousDrumAuditionLive != euclideousDrumAuditionWordPrev {
            if euclideousDrumAuditionWordPrev & 0x100 != 0 { cutLaneVoices(Int((euclideousDrumAuditionWordPrev >> 4) & 3), atSample: windowStart, out: out) }
            if euclideousDrumAuditionLaneNow >= 0 { cutLaneVoices(euclideousDrumAuditionLaneNow, atSample: windowStart, out: out) }
            euclideousDrumAuditionWordPrev = euclideousDrumAuditionLive
        }
        lockLiveWord = euclideousLockLive    // LANE LOCK: the page's held lanes + revisions, read per window (planLocks)
        lockWindowSeconds = sampleRate > 0 ? Double(frameCount) / sampleRate : 0
        cutSoloSilencedLanes(soloMask: soloMaskNow(snapshot: lastSnapshotSoloMask), partMask: partSoloMaskNow(snapshot: lastSnapshotPartSoloMask), atSample: windowStart, out: out)
        diag.activeVoiceCount = activeVoiceCount()
        diag.distinctSounding = distinctSounding
        diag.floodDropped = floodDropped              // FLOOD GOVERNOR: surface the session drop total to HEALTH

        // ---- transport edges: all-notes-off (§7) — and a new document, which is one too ----
        // LOADED LANES PLAY (ferry 2026-12-24): a load is met in the first window that reads the new document's snapshot, not when the main thread asked (the flush below can be spent on a window that still reads the old one).
        let edge = wasPlaying != playing, loaded = box.documentLoad != documentLoadNow
        diag.lanePlay = box.lanePlay; diag.documentLoad = box.documentLoad
        if edge || loaded {
            // LISTEN REBUILT fix (§3.6): stamp the START-only edge (not the stop edge too) before
            // `wasPlaying` below is overwritten — a borrowing lane's DELAY grace period reads this.
            if playing && !wasPlaying { euclideousListenTransportStartBeat = beatPos }
            forgetRun(out: out)
            wasPlaying = playing
        }
        if edge {   // HOLD/LATCH: a fresh play/stop drops any stale frozen/latched notes (Paul 2026-10-20), and a chord let go before it. A load while running does not: the chord is the player's, and sounds on if the new document has the same switch on
            euclideousHoldLatchPool.reset(); pool.forgetRelease()
            for i in euclideousHoldLatchPrevHeld.indices { euclideousHoldLatchPrevHeld[i] = false }   // no re-allocation on the render thread
        }
        if loaded {
            documentLoadNow = box.documentLoad
            euclideousRootT = 0; euclideousRootNote = -1   // MIDI IN ROOT §1.4: as in the flush below
            lastGovBeat = Int.min                          // FLOOD GOVERNOR: the old document's notes are not counted against the new one
            if playing && !edge {   // §2.2: joined mid-run, each lane plays from its next hit — a hit already past is not struck late, and its number is worked out where it is asked for (`euclideousLastHitOrd`)
                loadJoinBeat = musicalOf(beatPos, stepBeats: box.stepBeats, a: min(75, max(50, box.swing)) / 50.0)
                for i in euclideousRiffLastOrd.indices { euclideousRiffLastOrd[i] = .min }
            }
        }
        defer { loadJoinBeat = -Double.infinity }
        // master panel PANIC: the one hard flush — close every voice + reset the column state, hang-kit-logged.
        if panic {
            allNotesOff(atSample: renderSampleImmediate, out: out, includeBypass: true)   // the one hard flush — bypass included
            panicControllers(atSample: renderSampleImmediate, out: out)   // §3: CC120 + CC123 on every channel/cable
            prevEffColumn = -1
            diag.panics &+= 1
            clearEchoTails()                             // ECHO: panic drops every pending tail
            flushEuclideousLegato()   // MOD: reset the CC on panic
        }
        // FOURFOLD SETTINGS, MAIN OUT tab (2026-10-15 ferry §4.6): a NARROWER flush than panic — only
        // Euclideous's own row's sounding voices (the same `cellIndex % Snap.rows` row filter
        // `closeExceptLegatoHolds`'s own `onlyRow` parameter already uses), each closed via the existing
        // `closeVoice` (which always emits on the voice's OWN stored channel from note-on time, never a
        // fresh `busChannels` re-lookup — satisfies §4.4's "a channel change must not strand notes" for
        // free). Then CC 123 on each of the 8 ports' CURRENT channels (cables 1–8 — "Emit Riff A" … "Emit Notes D";
        // cable 0, "All", is not one of the eight). "The lanes play on from their next hit. No transport,
        // pattern position, undo or document change" — unlike panic/sceneFlush below, nothing else here
        // resets column/echo/recorder/mod state.
        if euclideousAllNotesOff {
            for i in voices.indices where voices[i].active && Int(voices[i].cellIndex) % Snap.rows == Snap.euclideousRow {
                closeVoice(i, atSample: renderSampleImmediate, out: out)
            }
            outputNotesOff(atSample: renderSampleImmediate, out: out)
            for i in echoTails.indices where echoTails[i].active && echoTails[i].emitterOut >= 8 { echoTails[i].active = false }   // DRUM RATCH ON THE LANES §3.9: ALL NOTES OFF drops the lane ratchets' pending strikes
        }
        // MULTI-SCENE scene SWITCH flush: close the OLD scene's sounding notes so the new scene (this render's
        // new snapshot generation) starts clean — a generation change alone doesn't flush. NOT hang-logged.
        if sceneFlush {
            allNotesOff(atSample: renderSampleImmediate, out: out)
            prevEffColumn = -1
            resetDrumLive()                              // DRUM VELOCITY TAB §2.6: …and the live strips start over
            resetEmitterRatchetOrigin()                  // EMITTER RATCHET §2.5: a session / preset load is a count origin
            resetCanonClock()                            // CHORD CANON: …and a history origin (a loaded preset's lanes do not replay the old document's pool)
            euclideousRootT = 0; euclideousRootNote = -1  // MIDI IN ROOT: a session / preset load starts at 0 (§1.4)
            clearEchoTails()                             // ECHO: scene-mortal — the old scene's tails die
            flushEuclideousLegato()   // MOD: the old scene's CC state resets on the switch
        }
        pool.rebuildSorted()
        diag.poolCount = pool.count

        // ---- transport stopped: nothing derives (the live passthrough and the bypass monitor above already ran) ----
        if !playing {
            updateRootWhileStopped(box: box, pool: pool)
            diag.activeVoiceCount = activeVoiceCount(); diag.distinctSounding = distinctSounding
            return
        }

        // ---- derived column (§7). Musical space, so swing warps the beat→column map consistently
        //      with the arp ticks below. The COLUMN-SUBSET LAP (§5b) warps WHICH column is effective
        //      (held keys); the TRUE timeline — pass, swing — is unwarped (all off mNow). ----
        // FIRST-HIT-AT-START (Paul 2026-12-02): some hosts (AUM among them) report a slightly NEGATIVE beat
        // position on the first buffer after the transport starts — the host's beat clock is anchored a hair
        // AHEAD of the buffer boundary, so beat 0 lands a few samples in. A negative musical position floors to
        // pass −1 and the LAST column (a tiny −ε wraps posInCycle to the end of the cycle → column 7), so the
        // beat-0 hit (column 0) is rejected by the per-row column-membership gate in `iterateTicks` and the very
        // first note is LOST. For a bar-1-start sequencer a pre-beat-0 position IS the start: clamp the derived
        // musical position to 0. Positive beats are untouched (byte-identical golden); the strike's own SAMPLE is
        // still computed from the true (possibly negative) `beatPos` by `sampleOf`, so the note fires at its
        // correct in-buffer offset, not early. (Repro: step 0 lit, CHORDS source, host start → first note silent.)
        let mNow = max(0, musicalOf(beatPos, stepBeats: S, a: a))
        let govBeat = Int(beatPos.rounded(.down))                  // FLOOD GOVERNOR: reset the per-emitter budget each beat
        if govBeat != lastGovBeat { lastGovBeat = govBeat; for i in 0..<FourfoldPorts.outputCount { noteOnsThisBeat[i] = 0; euclideousOnsThisBeat[i] = 0 } }
        let cycleBeats = Double(Snap.cols) * S
        let posInCycle = mNow - (mNow / cycleBeats).rounded(.down) * cycleBeats
        let trueColumn = min(Snap.cols - 1, max(0, Int(posInCycle / S)))
        let absoluteStep = Int((mNow / S).rounded(.down))          // global step counter (derived)
        var effColumn = lapColumn(laneMask: heldColumns, absoluteStep: absoluteStep, trueColumn: trueColumn)
        forceColumnHold = forceColumn >= 0 && forceColumn < Snap.maxCols
        if forceColumnHold { effColumn = forceColumn }   // PLAY: THIS CELL — hold the soloed cell's column so its machine plays every window, ungated (user 2026-08-09)
        diag.effColumn = effColumn
        diag.absoluteStep = absoluteStep                           // LADDER commit signal: increments EACH step even during a column LAP (effColumn stays put)
        // STRUM re-fires only on a column transition (strumProgress). Under a HELD column (PLAY THIS MIDI CHAIN /
        // PLAY THIS CELL) the column never transitions, so a strum would sound ONCE then fall silent while arp/ratchet
        // loop. Re-arm strum each musical STEP so a held strum keeps sounding. (Paul 2026-08-15)
        if forceColumnHold { if absoluteStep != prevForcedStep { prevForcedStep = absoluteStep; for r in strumProgress.indices { strumProgress[r] = 0 } } }
        else { prevForcedStep = Int.min }
        diag.pass = Int((mNow / cycleBeats).rounded(.down))        // TRUE pass — never remapped (§5b)

        let active = topCell(in: effColumn, box)
        diag.activeCellRow = active?.row ?? -1
        diag.activeCellParent = active.map { box.cells[effColumn * Snap.rows + $0.row].resolvedParent } ?? -1
        // (the stopped case already returned via the audition branch above, so playing is true here)

        // PER-PART CLOCK (Paul 2026-08-19): uniform ⇒ every row runs the scene-default step and a full 8-wide loop
        // (today's sound, byte-identical FAST PATH). Non-uniform ⇒ each row has its own step rate/loop length, so its
        // column edge + hold reconcile + ticks all derive on that row's OWN clock (the multi-clock path below).
        let uniformClock = box.rowStep.allSatisfy { $0 == S } && box.rowLength.allSatisfy { $0 == Snap.cols }
        let anyLaunchAnchor = box.rowLaunchAnchor.contains { $0 != 0 }   // PLAY-FERRY LAUNCH: an anchored ferry needs the per-row clock (its own phase offset), so it can't ride the uniform fast path
        let uniformFast = uniformClock && !perRowLap && !anyLaunchAnchor   // a per-row lap (BUILD's two grids) or a launch anchor forces the per-row path too

        // ---- column transition (§7): active column changed → truncate all voices at the boundary
        //      (truncate-at-boundary tails), then emit the new column's HELD content once. A
        //      relocation/loop is the same edge, no special case. ----
        if uniformFast {
            prevEffColumn = emitColumnTransition(box: box, effCol: effColumn, prevEdge: prevEffColumn, onlyRow: nil,
                                                 S: S, a: a, mNow: mNow, pass: diag.pass, tempo: tempo,
                                                 beatPos: beatPos, beatsPerSample: beatsPerSample,
                                                 windowStart: windowStart, windowEnd: windowEnd, cycleBeats: cycleBeats,
                                                 heldActive: heldColumns != 0, pool: pool, out: out, diag: &diag)
        } else {
            // ===== MULTI-CLOCK PATH — each row on its own step rate; each transition on that row's OWN clock =====
            let globalPass = diag.pass
            if prevEffColumn == -1 || prevUniformFast { for i in prevEffColumnRow.indices { prevEffColumnRow[i] = -1 } }   // a flush edge, OR a live uniform→multi switch (CR-11), re-seeds the per-row trackers so each row reconciles this window
            for r in 0..<Snap.rows {
                // PLAY-FERRY LAUNCH (Paul 2026-09-09): a non-zero anchor phase-shifts the row so it plays FROM COLUMN 0 at
                // the launch beat. Anchor 0 ⇒ SYNC/non-ferry (byte-identical, transport-locked). If the (quantized) start
                // hasn't been reached yet (anchor > beat), the row is ARMED but silent this window (rowEffColBuf = -1 → the
                // downstream ratchet subsystem skips via col==effCol; the mod/glide + tick loops skip via rowLaunchArmed).
                let anchor = box.rowLaunchAnchor[r]
                if anchor != 0 && anchor > beatPos {
                    rowLaunchArmed[r] = true; prevEffColumnRow[r] = -1
                    rowSBuf[r] = box.rowStep[r]; rowCycBuf[r] = 1; rowMNowBuf[r] = 0; rowEffColBuf[r] = -1; rowPassBuf[r] = 0
                    continue
                }
                rowLaunchArmed[r] = false
                let Sr = box.rowStep[r]
                let Lr = box.rowLength[r]
                let mNr = musicalOf(beatPos - anchor, stepBeats: Sr, a: a)   // PLAY-FERRY LAUNCH: (beat − anchor) → the row's own phase-0 is the launch beat
                let cycR = Double(Lr) * Sr
                let posR = mNr - (mNr / cycR).rounded(.down) * cycR
                let trueColR = min(Lr - 1, max(0, Int(posR / Sr)))
                let absStepR = Int((mNr / Sr).rounded(.down))
                var effColR = lapColumn(laneMask: rowHeld[r], absoluteStep: absStepR, trueColumn: trueColR)   // PER-ROW LAP
                if forceColumnHold { effColR = forceColumn }
                let passR = Int((mNr / cycR).rounded(.down))
                rowSBuf[r] = Sr; rowCycBuf[r] = cycR; rowMNowBuf[r] = mNr; rowEffColBuf[r] = effColR; rowPassBuf[r] = passR
                let pinnedRow = rowHeld[r] != 0 && (rowHeld[r] & (rowHeld[r] &- 1)) == 0   // exactly one held column = a PINNED continuous row (audition / single play-cell) → sustain-reconcile its legato holds every window
                prevEffColumnRow[r] = emitColumnTransition(box: box, effCol: effColR, prevEdge: prevEffColumnRow[r], onlyRow: r,
                                                           S: Sr, a: a, mNow: mNr, pass: passR, tempo: tempo,
                                                           beatPos: beatPos - anchor, beatsPerSample: beatsPerSample,   // PLAY-FERRY LAUNCH: the ANCHORED beat, so the transition's strike/close sample offsets stay in the raw window (anchor cancels in the difference) while the phase shifts
                                                           windowStart: windowStart, windowEnd: windowEnd, cycleBeats: cycR,
                                                           heldActive: rowHeld[r] != 0, pinned: pinnedRow, pool: pool, out: out, diag: &diag)
            }
            diag.pass = globalPass
            prevEffColumn = effColumn   // keep the GLOBAL edge current (echo dry now fires per-row above, on each row's own clock)
        }
        prevUniformFast = uniformFast   // CR-11: remember the clock mode so the next render detects a live uniform↔multi switch

        // ECHO tails ring out independent of the column and even after the source releases — BEFORE the empty-pool guard.
        drainEchoTails(mStart: mNow, mEnd: musicalOf(beatPos + Double(frameCount) * beatsPerSample, stepBeats: S, a: a),
                       beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, windowEnd: windowEnd,
                       S: S, a: a, out: out, diag: &diag)
        if ccPendingAny { ccDrainPending(lo: echoLoNow, mEnd: musicalOf(beatPos + Double(frameCount) * beatsPerSample, stepBeats: S, a: a), beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a, out: out) }
        defer {   // DRUM RATCH ON THE LANES §3.2: the lane ratchets' pending strikes due in this window, after its hits (every way out of this function passes here)
            if laneRatchets.anyOn {
                drainEchoTails(mStart: mNow, mEnd: musicalOf(beatPos + Double(frameCount) * beatsPerSample, stepBeats: S, a: a), beatPos: beatPos, beatsPerSample: beatsPerSample,
                               windowStart: windowStart, windowEnd: windowEnd, S: S, a: a, out: out, diag: &diag, lanePass: true)
            }
        }

        // CHORDS BUTTON (Paul 2026-10-08): a real gap found while testing, not by inspection — this guard
        // predates CHORDS mode and was always safe before it: EVERY processor type in this engine has always
        // needed SOME held/latched input to produce sound, so "nothing held anywhere ⇒ nothing can play" was a
        // completely sound assumption. A CHORDS- or KEY-mode Euclideous row breaks it — both generate their
        // own content algorithmically (CHORDS from the chord generator, KEY from `euclideousChordKeyTones`
        // alone — neither reads `pool`/`livePool` at all) and must keep playing even when nothing else in the
        // whole session has anything held. Cheap, allocation-free check (one optional field read) mirrors the
        // SAME "run me regardless of the pool" exception `emitFreeMod`/`emitColumnRatchetPattern` already get,
        // just folded into this guard's own condition instead of a separate pre-guard call, since CHORDS/KEY
        // ride the NORMAL emitTickRow→emitGeneratorRow dispatch once past this point (no separate subsystem
        // needed). FIXED 2026-10-21 (found while shipping HOLD/LATCH, reported separately, now fixed): this
        // used to read each LANE's legacy per-lane `sourceModeResolved` — a field the ONE-GLOBAL-SOURCE ferry
        // (2026-10-12) made decode-only/dead for behavior — instead of the page-level
        // `euclideousNoteSourceResolved` that actually governs the source today, so a CHORDS/KEY session with
        // nothing else held anywhere (and no lane's stale legacy field happening to still say `.chords`)
        // incorrectly fell through and went silent. No existing test caught it: every CHORDS/KEY RouterTest
        // passes a non-empty pool incidentally, masking the gap.
        // SOURCES STACK ferry (2026-10-26): MIDI IN always listens; CHORDS and KEY stack per the plan. Compute
        // MIDI PLAYING once per window — held notes now (filtered by LISTEN ON), OR within RELEASE GRACE of the
        // last non-empty window (§0.1/§0.2, so a legato chord change never lets a NO-MIDI layer blip in) — then
        // the plan's conditions, which GENERALISE the old `source == .chords || .key` gate. Byte-identical for
        // every pre-ferry document: the harness feeds no MIDI, and a KEY/CHORDS doc derives a plan whose condition
        // is met exactly when the old exclusive source made this true. `euclideousStackMidiPlaying` is read again
        // by the stacked-pool build in `emitGeneratorRow`.
        let euProc = box.euclideousParams      // (read its fields through `value`, in place)
        // HOLD/LATCH (Paul 2026-10-20): a HOLD-sustained or LATCH-accumulated pool keeps driving the row once every
        // physical key is released — a non-empty MIDI contribution even with nothing held.
        // A chord let go while HOLD is off is not HOLD's to keep; one pressed and let go inside ONE buffer has never been captured, and HOLD takes it from its release (`fillMidiLayer`), so the row must run for that too.
        if euProc?.value.euclideousHoldLatchMode != .hold { pool.forgetRelease() }
        let euclideousHoldLatchActive = euProc?.value.euclideousHoldLatchMode != nil && (euclideousHoldLatchPool.count > 0 || (euProc?.value.euclideousHoldLatchMode == .hold && pool.lastUp >= 0))
        let euMidiNonEmpty = (euProc.map { pool.srcCount(chanMask: $0.value.globalSrcChanMask, cableMask: 0b1111) > 0 } ?? false) || euclideousHoldLatchActive
        if euMidiNonEmpty { euclideousMidiLastNonEmptySample = windowStart }
        else if windowStart < euclideousMidiLastNonEmptySample { euclideousMidiLastNonEmptySample = .min / 2 }   // LOADED LANES PLAY (2026-12-24): a time still to come is from before the host's sample clock started over; kept, the player would count as playing, and every REPLACE lane be silent, until the new clock got there
        euclideousStackMidiPlaying = euclideousMidiPlaying(nonEmpty: euMidiNonEmpty, windowStart: windowStart, lastNonEmptySample: euclideousMidiLastNonEmptySample, sampleRate: sampleRate)
        let euPlan = euProc?.value.euclideousSourcePlan ?? SourcePlan()
        // Sources panel v2 §2.2/§2.3: a lower layer could contribute when its switch is on AND it is "allowed" (ADD,
        // or MIDI not playing). This generalises SOURCES STACK's with/no-MIDI gate; the early-out guard below
        // processes the row whenever anything could sound (incl. a PICK-only document with nothing held).
        // INPUTS + HARMONY (2026-11-06) §2.1/§2.3: every lane builds its pool from ITS OWN chips and ITS OWN mode (`euclideousLaneSourcePlan`), so "could a generated layer contribute" is asked per lane: its CHORDS / KEY / PICK chip is on and the lane is not
        // in REPLACE with its MIDI IN on while the player plays (REPLACE steps those layers aside, RELEASE GRACE included). The row stays processed whenever any lane could contribute; for a migrated document this is exactly what the page-level flags said
        // when the page plan carried the same sources. The latched ROOT transpose is NOT cleared here any more (§2.5: there is no global MIDI IN switch; leaving ROOT is per lane) — only a load clears it (`sceneFlush`).
        var euclideousGeneratedSourceActive = false
        if let ls = euProc?.value.euclidLines {
            let hasPick = !(euPlan.pickNotes?.isEmpty ?? true)
            for i in ls.indices {
                let lp = euclideousLaneSourcePlan(euPlan, mask: ls[i].poolSrcMaskResolved, mode: euclideousLaneMidiMode(ls[i].midiMode, planMode: euPlan.midiModeR))
                let allowed = lp.midiModeR != .replace || !(euclideousStackMidiPlaying && lp.midiOnR)
                if allowed && (lp.chordsOnR || lp.keyOnR || (lp.pickOnR && hasPick)) { euclideousGeneratedSourceActive = true; break }
            }
        }
        // CHORD CANON, all sources: the elapsed clock advances once per playing window (before the early-out below, which must not stall it), and a row with a delayed lane keeps running with nothing held — a delayed lane
        // still hears what was played `d` beats ago after the player lets go.
        canonWinElapsed = canonElapsedAccum
        if playing { canonElapsedAccum += Double(frameCount) * beatsPerSample }
        var canonAnyLane = false
        if let ls = euProc?.value.euclidLines { for i in ls.indices where ls[i].chordDelayResolved > 0 { canonAnyLane = true; break } }   // INPUTS + HARMONY: SLIP is gone — only a DELAY keeps the row running with nothing held
        // KIT SOURCE §2.1: a KIT lane IS a source (its 8 fixed notes) — the row must run even with no source chips on and nothing held, else a kit-only lane is silent.
        // Read `kitSnap` (built from `euclidLinesForEditing()`), NOT `euProc.euclidLines` — the latter is the memberwise-rebuilt snapshot copy that deliberately drops the kit fields (SnapshotBuilder §1.6).
        let euclideousKitLaneActive = euProc?.value.kitSnap.anyOn ?? false
        let euclideousAnySource = pool.count > 0 || euclideousGeneratedSourceActive || euclideousHoldLatchActive || canonAnyLane || euclideousKitLaneActive
        euclideousSourcePresent = euclideousAnySource   // §a8b: tell the Kernel's silence-leak net the row is a live source (generative sources drive voices with an empty live pool)
        guard euclideousAnySource else {   // latch: a frozen pool drives the TICK (arp) cells with no keys down
            euclideousRiffLiveCount = 0   // same reasoning — the riff's own live-pool display feed goes empty too
            // SOURCES STACK §2.9: nothing contributes this window (mergeStack won't run) — quiet the status so the UI
            // doesn't hold a stale light. MIDI may still read "playing" via the release grace even with nothing held.
            euclideousStatusMidiCount = 0; euclideousStatusMidiPlaying = euclideousStackMidiPlaying
            euclideousStatusChordsLit = false; euclideousStatusChordsRest = false
            euclideousStatusKeyLit = false; euclideousStatusKeyAdded = 0
            euclideousStatusPickLit = false; euclideousStatusDropped = 0; euclideousStatusPoolCount = 0
            for i in 0..<4 { laneStat.count[i] = 0; laneStat.contrib[i] = 0 }   // INPUTS NOW: nothing contributes, so no lane is choosing from anything and no source reads "playing" in the header pips
            euclideousStatusMidiAdded = 0; euclideousStatusChordsAdded = 0; euclideousStatusPickAdded = 0
            diag.activeVoiceCount = activeVoiceCount(); diag.distinctSounding = distinctSounding; return
        }

        // ---- per-window TICK content: evaluate rows top-down so a fed cell reads its feeder's
        //      output (mirror model). ARP cells produce ticks; identity-fed cells mirror the feeder;
        //      identity-unfed cells have no tick content (their hold was emitted at the transition). ----
        for r in 0..<Snap.rows { articCount[r] = 0 }
        let windowBeats = Double(frameCount) * beatsPerSample

        if uniformFast {
            for r in 0..<Snap.rows {
                emitTickRow(r: r, effColumn: effColumn, S: S, cycleBeats: cycleBeats, windowBeats: windowBeats,
                            box: box, pool: pool, beatPos: beatPos, windowStart: windowStart, windowEnd: windowEnd,
                            beatsPerSample: beatsPerSample, a: a, tempo: tempo, euclideousPendingRolls: euclideousPendingRolls, euclideousHoldOverrides: euclideousHoldOverrides, out: out, diag: &diag)
            }
        } else {
            let globalPass = diag.pass   // per-row ticks run on each row's OWN clock (buffers filled in the transition loop)
            for r in 0..<Snap.rows {
                if rowLaunchArmed[r] { continue }   // PLAY-FERRY LAUNCH: armed-not-started rows emit no ticks (rowEffColBuf = -1)
                diag.pass = rowPassBuf[r]
                let rowBeat = beatPos - box.rowLaunchAnchor[r]   // PLAY-FERRY LAUNCH: anchored beat so the arp/tick PHASE shifts with the launch (offset math cancels the anchor); 0 ⇒ raw
                emitTickRow(r: r, effColumn: rowEffColBuf[r], S: rowSBuf[r], cycleBeats: rowCycBuf[r], windowBeats: windowBeats,
                            box: box, pool: pool, beatPos: rowBeat, windowStart: windowStart, windowEnd: windowEnd,
                            beatsPerSample: beatsPerSample, a: a, tempo: tempo, euclideousPendingRolls: euclideousPendingRolls, euclideousHoldOverrides: euclideousHoldOverrides, out: out, diag: &diag)
            }
            diag.pass = globalPass
        }
        diag.activeVoiceCount = activeVoiceCount()
        diag.distinctSounding = distinctSounding
    }


    // MARK: - THE MOD PROCESSOR (CC generator, delta) — a beat-derived shaped CC on the active column's MOD cells.




    /// Emit a CC on every OUTPUT the parts in `busMask` (a PART mask) leave on — the output's cable (output + 1) + All(0), on the output's stamp channel. A part routed nowhere sends no CC.
    /// Deduped per (cable,ch,cc): a repeat of the same value is dropped so a held shape doesn't flood the wire.
    /// `force` (FX TAB, 2026-10-18): send even when the value equals the last one sent on that (cable, channel, controller) — MOD's dedup is right for a
    /// continuously modulated controller, wrong for an FX CC that must arrive ONCE PER HIT. A forced send still records the value, so a MOD cell on the same
    /// controller keeps deduping against what is really on the wire. The output set, the cable pair (own + ALL) and the channel stamp are the notes' own.
    private func emitModCC(cc: Int, value: Int, busMask: UInt8, atSample: Int64, out: MIDIEmitter?, force: Bool = false) {
        guard let out, cc >= 0 && cc <= 127, value >= 0 && value <= 127 else { return }
        var outs: UInt8 = 0
        for part in 0..<FourfoldPorts.busCount where bit(busMask, part) && bit(busEnabledMask, part) { outs |= partOut[part] }
        var allChannels: UInt16 = 0   // channels already sent on ALL by this call: two outputs on one channel must not double the CC there
        for o in 0..<FourfoldPorts.outputCount where outs & (UInt8(1) << UInt8(o)) != 0 {
            let ch = (busChannels[o] &- 1) & 15
            emitModCCWire(cable: UInt8(o + 1), ch: ch, cc: cc, value: value, atSample: atSample, out: out, force: force)
            if allChannels & (1 << UInt16(ch)) == 0 {
                allChannels |= 1 << UInt16(ch)
                emitModCCWire(cable: 0,           ch: ch, cc: cc, value: value, atSample: atSample, out: out, force: force)   // §7b ALL cable
            }
        }
    }
    @inline(__always)
    private func emitModCCWire(cable: UInt8, ch: UInt8, cc: Int, value: Int, atSample: Int64, out: MIDIEmitter, force: Bool = false) {
        let key = Int(cable) * 2048 + Int(ch) * 128 + cc
        if key >= 0 && key < modLastVal.count { if !force && modLastVal[key] == Int16(value) { return }; modLastVal[key] = Int16(value) }
        out.emit(sampleTime: atSample, cable: cable, 0xB0 | ch, UInt8(cc), UInt8(value))
    }

    // MARK: - GLIDE (notes→pitch-bend translator) — one mono sliding voice per single-slot GLIDE cell (v1).

    private func emitBend(cable: UInt8, ch: UInt8, value: Int, atSample: Int64, out: MIDIEmitter?) {
        guard let out else { return }
        let v = max(0, min(16383, value))
        out.emit(sampleTime: atSample, cable: cable, 0xE0 | ch, UInt8(v & 0x7F), UInt8((v >> 7) & 0x7F))
    }
    /// Reset the CONTROLLERS a glide voice armed on its bus channel — the pitch wheel (BEND) back to centre, and the
    /// portamento CC65 (SYNTH) OFF. The immortal glide NOTE is closed separately (closeVoice / allNotesOff), but its
    /// controllers are NOT, so any edge that abandons a glide voice MUST call this or later notes on that channel play
    /// detuned (bend left off-centre) or glued (CC65 left armed). One source of truth for glidePhraseEnd + every flush
    /// edge (transport/scene/panic/latch via flushGlide, and the emitter enable→disable edge). (Paul 2026-08-27 E1/E5)
    private func resetGlideControllers(_ gv: GlideVoice, atSample: Int64, out: MIDIEmitter?) {
        guard gv.anchor >= 0, gv.bus >= 0 else { return }
        let ch = (busChannels[min(3, Int(gv.bus))] &- 1) & 15
        if gv.mode == .bend  { emitBend(cable: UInt8(gv.bus + 1), ch: ch, value: 8192, atSample: atSample, out: out) }   // SYNTH/STEP emit no bend (Paul 2026-08-26)
        if gv.mode == .synth { out?.emit(sampleTime: atSample, cable: UInt8(gv.bus + 1), 0xB0 | ch, 65, 0) }
    }
    /// Transport/scene/panic flush: the immortal glide notes are closed by allNotesOff — just forget the state.
    private func flushGlide(atSample: Int64 = renderSampleImmediate, out: MIDIEmitter? = nil) {
        for i in glideVoices.indices {
            resetGlideControllers(glideVoices[i], atSample: atSample, out: out)   // BEND re-centre + SYNTH CC65 off (E1 fix 2026-08-27: bend was left off-centre → later notes detuned)
            glideVoices[i] = GlideVoice()
        }
        for i in glideLastColumn.indices { glideLastColumn[i] = -1 }
    }




    private func emitGeneratorRow(mode: CellMode, cell: SnapCell, row r: Int, on: OnConfig, params p: SnapParams, transpose: Int,
                                  emits: Bool, pool livePool: NotePool, effColumn: Int, beatPos: Double, windowBeats: Double,
                                  windowStart: Int64, windowEnd: Int64, beatsPerSample: Double, S: Double, a: Double,
                                  cycleBeats: Double = 0, tempo: Double = 120,
                                  euclideousPendingRolls: EuclideousPendingRollSlots = EuclideousPendingRollSlots(), euclideousHoldOverrides: EuclideousPendingRollSlots = EuclideousPendingRollSlots(),
                                  out: MIDIEmitter?, diag: inout KernelDiag) {
        let pool = effectivePool(for: cell, live: livePool)   // receiver LATCH: the frozen chord if armed
        let bm = arriveBusMask(base: cell.busMask, on: on, arrivals: diag.pass)
        let cyc = cycleBeats > 0 ? cycleBeats : Double(Snap.cols) * S
        let mWinStart = musicalOf(beatPos, stepBeats: S, a: a)
        let mWinEnd = musicalOf(beatPos + windowBeats, stepBeats: S, a: a)
        let colStart = columnStart(mWinStart, S)

        // The cell's filtered pool, each note carrying its VELOCITY, into the reused buffer. `srcNotes` = the raw source notes (transpose added per-strike).
        fillSrcFromPool(cell, pool)
        let srcNotes = srcNoteBuf[0..<srcNoteCount]   // view, no alloc — 0-based indices match the old array

        // ONE chord strike at musical beat `tau` (source notes, chop-routed / downstream-folded), gated `gateBeats`.
        // `velScale` is the generator's per-strike envelope level (0…1) RELATIVE to each note's inherited source
        // velocity — so a soft chord bursts soft, a hard one bursts hard (user 2026-08-09).
        // OCTAVE (Paul 2026-10-01, EUCLID's per-lane shift): additive, defaulted 0 — every OTHER call site below
        // (hocket/echo/tutti/etc, none of which author a per-lane octave) simply omits it, byte-identical. Mirrors
        // UTILITY's `utilOctave`/ARP's `arpPick` convention exactly: ×12, add, clamp 0...127 right at emission —
        // not a new convention invented for EUCLID.
        // EUCLIDEOUS (Paul 2026-10-05): `busOverride` lets a PER-LANE-AND-LAYER port (`FourfoldPorts.busMask`) replace the cell's
        // own `bm` for this one strike — nil (every existing caller) is byte-identical. Only reaches `chopMask`'s
        // `base:` (not `emitDriverNote`'s separate `bm:` a few lines down) — EUCLID is structurally always the
        // chain tail for Euclideous's one-slot cell (`hasDownstream` is permanently false there), so this is
        // sufficient for that use. Since EuclidLine is shared with the existing, chainable BUILD-page EUCLID
        // processor too, a line with a port SET there would also route independently of the cell's own
        // buses the moment a downstream processor exists — a disclosed, nil-default-safe consequence, not a bug.
        // PER-LANE I/O (Paul 2026-10-08): `srcOverride`, nil for every call site outside Euclideous's own
        // per-lane loop — byte-identical for every other caller (ARP/RIFF/BURST/the lone-driver `.euclid` path
        // elsewhere in the grid). Only the Euclideous per-line HIT/MISS pick calls below pass a real value
        // (that lane's own resolved pool), so a chord can no longer be picked from the wrong lane's notes.
        func strikeChord(tau: Double, velScale: Double, gateBeats: Double, onlyIndex: Int? = nil, octave: Int = 0, explicitNote: Int? = nil, rank: UInt8 = 0, explicitVel: UInt8? = nil, busOverride: UInt8? = nil, outsOverride: UInt8? = nil, srcOverride: ArraySlice<(note: Int, vel: UInt8)>? = nil, onVoiceOpened: (Int) -> Void = { _ in }, euclideousLegato: Bool = false) {
            // DRUM GRID §3.5: FEEL shifts the EMITTED onset/off by a signed beat offset; `tau` (the musical logic — mute gate, chopMask, storeArtic) is unchanged. sampleOf's own max(0,…) clamps the EARLIER side to the window start
            // ("clamp to what it can"). FEEL DEFERRAL (follow-up): a LATER shift whose onset lands PAST this window is deferred to the echo ring (fires in the right future window, with its own note-off) rather than clamped to the window end —
            // so ±3 reaches a full 1/32 at any buffer. feel 0 ⇒ byte-identical.
            // MIX DRUMS §2: NUDGE rides the FEEL path exactly — a signed beat shift added to the onset (and the off follows, gate preserved).
            // Picked per-strike by the bus so a LAYER hit's main (riff) and second (notes) drums move independently (§2.2). 0 ⇒ unchanged.
            let shift = euclideousStrikeFeelBeats + euclideousNudgeForBus(busOverride ?? bm)
            euclideousStrikeShiftBeats = shift   // STRIP OUTPUT review: the lag counts it (the record's onBeat is shifted)
            let onMusical = tau + shift
            let onT = sampleOf(musical: onMusical, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a)
            let deferFeel = shift != 0 && !(gateBeats.isInfinite && euclideousLegato) && onT >= windowEnd   // GATE TAB (review): a NEXT hold defers like any note (the drain keeps its ∞); only a legato hold — closed by its own reconcile — never defers
            euclideousStrikeGateBeat = tau   // EMITTER TOGGLES §2.2: the strike's own beat, FEEL and NUDGE not in it
            euclideousStrikeMuteBeat = tau   // MUTE TAB: the output-mute gate reads the MUSICAL onset, not the warped sample beat (adversarial review 2026-11-02)
            euclideousStrikeRank = rank      // MIX ROWS: the roll record and the voice's END record name the pool rank this strike came from (0 outside the Euclideous hit paths)
            defer { euclideousStrikeRank = 0 }
            // GATE FOLLOWS THE RHYTHM (2026-10-13 ferry): `gateBeats == .infinity` is Euclideous legato's own
            // "open-ended, I'll close it myself later" sentinel — `tau + .infinity` would otherwise feed a
            // non-finite musical offset into `sampleOf`, producing garbage. Every OTHER caller passes a
            // finite `gateBeats`, so `.isInfinite` is never true for them — zero behaviour change elsewhere.
            let offT: Int64 = gateBeats.isInfinite ? Int64.max
                : sampleOf(musical: onMusical + gateBeats, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a)   // DRUM GRID §3.5: the off shifts with the onset (gate preserved)
            // THE NINE PORTS (2026-10-26): `busOverride` is the port this strike leaves on (one bit — a lane's riff or its notes). There is no MAIN OUT gate any more.
            let tbm = chopMask(cell, m: tau, S: S, base: busOverride ?? bm)
            func strikeOne(_ rawNote: Int, _ rawVel: UInt8) {
                let n = rawNote + transpose + 12 * octave
                guard n >= 0 && n <= 127 else { return }
                let vel = clampVel(Int((Double(max(1, rawVel)) * velScale * euclideousFillVelFactorNow).rounded()))   // inherited velocity × envelope × FILL swell (§2.6; factor 1 off a fill ⇒ byte-identical; round + clamp 1…127)
                if deferFeel {   // FEEL/NUDGE DEFERRAL: the shifted onset belongs to a future window — push ONE strike at `onMusical` (feel + nudge already baked in ⇒ zero the scratches so pushEchoTail doesn't add them again); the drain fires it there with its own note-off.
                    if emits {
                        let sf = euclideousStrikeFeelBeats, sr = euclideousStrikeNudgeRiffBeats, sn = euclideousStrikeNudgeNotesBeats, sb = euclideousStrikeNudgeNotesBus
                        euclideousStrikeFeelBeats = 0; euclideousStrikeNudgeRiffBeats = 0; euclideousStrikeNudgeNotesBeats = 0; euclideousStrikeNudgeNotesBus = 0
                        pushEchoTail(onset: onMusical, note: UInt8(n), vel: UInt8(clamping: vel), rank: rank, busMask: busOverride ?? bm, outsOverride: outsOverride,
                                     timeBeats: 1, repeats: 1, feedDelay: 1, decay: 1, offset: -1, pitch: 0, gateBeats: gateBeats, shifted: shift)   // offset −1 ⇒ fires exactly at `onMusical` (onset + (1−1)·timeBeats)
                        euclideousStrikeFeelBeats = sf; euclideousStrikeNudgeRiffBeats = sr; euclideousStrikeNudgeNotesBeats = sn; euclideousStrikeNudgeNotesBus = sb
                    }
                    return
                }
                storeArtic(row: r, on: onT, off: offT, note: UInt8(n), beat: tau)
                if !emits { return }
                if tbm != 0 {
                    emitArtic(note: UInt8(n), busMask: tbm, outsOverride: outsOverride, onSample: onT, offSample: offT, windowEnd: windowEnd, velocity: vel, out: out, diag: &diag, onVoiceOpened: onVoiceOpened, euclideousLegato: euclideousLegato)
                }
            }
            // SEQUENTIAL SOURCES (Paul 2026-10-02): a RIFF/ARP-sourced pick resolves to an EXPLICIT note value that
            // frequently isn't present in srcNotes at all (RIFF's FOLD wrap and per-step octave lane, ARP's own
            // octave laps, both routinely land outside the composed pool's own pitches) — so it can't flow through
            // the onlyIndex/srcNotes-index path below. `strikeOne` factors the shared store+emit tail so both paths
            // (an explicit note, or a srcNotes-indexed pick) run through identical transpose/octave/range/velocity/
            // downstream-fold-or-direct-emit logic — not a second, divergent copy of it.
            if let en = explicitNote { strikeOne(en, explicitVel ?? 100); return }
            let notes = srcOverride ?? srcNotes
            for (k, sn) in notes.enumerated() {
                if let only = onlyIndex, k != only { continue }
                strikeOne(sn.note, sn.vel)
            }
        }
        // GATE FOLLOWS THE RHYTHM (2026-10-13 ferry) — the shared legato reconcile, made PER PITCH by the MIX ferry (2026-10-18). Called
        // once per REAL processed Euclideous hit (including a silent/MUTE'd/empty one) with that hit's FINAL merged pitch set
        // (`pitches[0..<pitchCount]`) and each pitch's OWN gate (`gates`) — the riff pitch carries the lane's GATE, lit notes / TOP /
        // TOP2 the notes layer's gate, so legato is per LAYER (§7.3). A sibling nested function to `strikeChord` (not defined inside
        // the per-tick closure below), so it takes `tau`/`busOverride` explicitly, same convention.
        //
        // A pitch is LEGATO iff its own gate is exactly 100% (`euclideousGateIsLegato`) and this isn't a ratchet hit. A legato pitch
        // already tracked AND whose voice is still genuinely valid (`.active` AND still the same note — the MONO-steal `forgetEuclideous-
        // LegatoSlotAt` hook nils a stolen slot, so a stolen-then-reused held pitch correctly falls through to a fresh re-strike here, not
        // a silent no-op forever) is HELD — carried forward untouched, no note-off/note-on, immortal already. Anything tracked but NOT
        // matched (old-only, or matched by pitch but no longer genuinely valid, or the new pitch isn't legato — its layer's gate moved
        // below 100%, or a collision handed it the other layer's gate — or this is a ratchet/silent hit) gets a real, finite close "this
        // hit's time + overlap" — decided ONLY now, event-driven, never pre-scheduled (ferry §2.5.5). Every LEGATO pitch in the new set not
        // matched to a held entry is genuinely NEW — struck with `gateBeats: .infinity` (immortal, `strikeChord`'s own sentinel), its
        // own/all-cable `voices[]` slot captured via `onVoiceOpened` and tracked — mirrors `GlideVoice.slot`'s own proven "store an
        // index, close later by that index" shape. Only legato pitches are tracked.
        //
        // RETURNS a bitmask (bit j = `pitches[j]` was handled here as legato). The caller strikes every OTHER pitch normally, each at
        // its own finite gate-based length — a non-legato pitch just has its tracking absent and any previously-open legato voice's own
        // already-scheduled finite close fires on its own schedule.
        @discardableResult
        // THE NINE PORTS: `busOf(j)` gives pitch j its own bus — a riff pitch's riffBus, a notes pitch's notesBus (a pitch both layers play is two slots). A non-escaping closure (no allocation); a legato note is
        // tracked with the bus it opened on, so it only carries on while it keeps leaving on the same port.
        func reconcileEuclidLegato(lineIndex: Int, pitches: [Int], pitchCount: Int, vels: [UInt8], gates: [Double], tau: Double,
                                    isRatchetThisHit: Bool, overlapBeats: Double, busOf: (Int) -> UInt8?, outsOf: (Int) -> UInt8? = { _ in nil }, neverLegatoBits: UInt16 = 0, ranks: [UInt8] = []) -> UInt16 {
            // EMITTER RATCHET §3.6: a pitch whose every output ratchets is never carried on legato nor tracked — but it stays in `pitches`, so a note held legato on that output sees itself struck again and closes at the hit's own sample.
            func isLegatoPitch(_ j: Int) -> Bool { !isRatchetThisHit && (neverLegatoBits >> UInt16(j)) & 1 == 0 && j < gates.count && euclideousGateIsLegato(gates[j]) }
            func legatoOutsKey(_ j: Int) -> Int {
                if let o = outsOf(j) { return Int(o & 0x0F) }
                guard let b = busOf(j) else { return -1 }
                return Int(b != 0 ? partOut[b.trailingZeroBitCount] & 0x0F : 0x0F)   // `b` is the part's one-hot bus mask
            }
            let base = lineIndex * 9
            let oldCount = euclideousLegatoCount[lineIndex]
            var matchedOldIndexForNew = takeScratch(&legatoMatched, count: 9, filledWith: -1)   // new-set index j → which OLD tracked index i (or -1)
            defer { legatoMatched = matchedOldIndexForNew }

            for i in 0..<oldCount {
                let trackedPitch = Int(euclideousLegatoPitch[base + i])
                let slotBase = (base + i) * 8, slotN = Int(euclideousLegatoSlotCount[base + i])
                func slotIsLive(_ s: Int) -> Bool { let sl = Int(euclideousLegatoSlots[slotBase + s]); return sl >= 0 && sl < voices.count && voices[sl].active && Int(voices[sl].note) == trackedPitch }
                var anyValid = false
                for s in 0..<slotN where slotIsLive(s) { anyValid = true; break }
                let trackedBus = Int(euclideousLegatoBus[base + i])
                var heldAsJ = -1
                if anyValid {
                    // CARD BACKS: an output-aware match — the same pitch leaving on a DIFFERENT set of outputs is NOT a carry-on (`i` closes below, `j` strikes fresh), but the same pitch on the same outputs IS, whichever part
                    // plays it this hit (a notes pitch the riff held last hit carries on, as it did when both were one merged entry).
                    for j in 0..<pitchCount where matchedOldIndexForNew[j] < 0 && isLegatoPitch(j) && pitches[j] == trackedPitch
                        && legatoOutsKey(j) == trackedBus { heldAsJ = j; matchedOldIndexForNew[j] = i; break }
                }
                if heldAsJ < 0 && anyValid {
                    // FX TAB §4.2: a pitch this hit STRIKES AGAIN (it isn't carried on — its new gate is below 100%, or the hit ratchets) closes at the hit's OWN sample,
                    // just before its new note-on, so a pitch never overlaps itself and the new note is never cut by the old one's late off (which used to land 10 ms
                    // AFTER the new on, in stream order OFF@+10ms then ON@hit). Pitches the hit does not strike still end `overlapBeats` after it.
                    var restruck = false
                    for j in 0..<pitchCount where pitches[j] == trackedPitch { restruck = true; break }
                    let closeOff = sampleOf(musical: restruck ? tau : tau + overlapBeats, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a)
                    for s in 0..<slotN where slotIsLive(s) {
                        let sl = Int(euclideousLegatoSlots[slotBase + s])
                        voices[sl].offSample = closeOff; if closeOff <= windowEnd { closeVoice(sl, atSample: closeOff, out: out) }
                    }
                }
            }

            var legatoMask: UInt16 = 0
            var newPitch = takeScratch(&legatoNewPitch, count: 9, filledWith: -1), newSlots = takeScratch(&legatoNewSlots, count: 9 * 8, filledWith: -1), newSlotN = takeScratch(&legatoNewSlotCount, count: 9, filledWith: 0)
            var newBus = takeScratch(&legatoNewBus, count: 9, filledWith: -1)
            defer { legatoNewPitch = newPitch; legatoNewSlots = newSlots; legatoNewSlotCount = newSlotN; legatoNewBus = newBus }
            var tracked = 0
            for j in 0..<pitchCount where isLegatoPitch(j) {
                legatoMask |= UInt16(1) << UInt16(j)
                newPitch[tracked] = Int8(clamping: pitches[j])
                newBus[tracked] = Int16(legatoOutsKey(j))   // remember the outputs this voice opened on
                newSlotN[tracked] = 0
                if matchedOldIndexForNew[j] >= 0 {
                    let i = matchedOldIndexForNew[j]
                    let n = Int(euclideousLegatoSlotCount[base + i])
                    for s in 0..<n { newSlots[tracked * 8 + s] = euclideousLegatoSlots[(base + i) * 8 + s] }
                    newSlotN[tracked] = UInt8(n)
                } else {
                    let trackedNow = tracked
                    strikeChord(tau: tau, velScale: 1.0, gateBeats: .infinity, octave: 0, explicitNote: pitches[j], rank: j < ranks.count ? ranks[j] : 0, explicitVel: vels[j], busOverride: busOf(j), outsOverride: outsOf(j),
                                onVoiceOpened: { slot in let n = Int(newSlotN[trackedNow]); if n < 8 { newSlots[trackedNow * 8 + n] = Int16(slot); newSlotN[trackedNow] = UInt8(n + 1) } }, euclideousLegato: true)
                }
                tracked += 1
            }
            for k in 0..<tracked {
                euclideousLegatoPitch[base + k] = newPitch[k]; euclideousLegatoBus[base + k] = newBus[k]
                for s in 0..<8 { euclideousLegatoSlots[(base + k) * 8 + s] = newSlots[k * 8 + s] }
                euclideousLegatoSlotCount[base + k] = newSlotN[k]
            }
            euclideousLegatoCount[lineIndex] = tracked
            return legatoMask
        }
        // A window-scan generator's FIRST window in each column scans from colStart (not mWinStart) so the DOWNBEAT
        // strike — and any pulse in [colStart, mWinStart), emit-late/clamped to the block start — fires once, instead
        // of being dropped because the boundary-crossing block still rendered the previous column. lastGenStep dedups
        // per row so later windows in the same column don't re-emit. (EUCLID takes the iterateTicks path and ignores
        // this.) The absolute column-step is monotonic, so each column occurrence (incl. every lap) catches its own
        // downbeat. (Paul 2026-08-18)
        let curGenStep = Int64((columnStart(mWinStart, S) / S).rounded())
        let scanFrom = (curGenStep != lastGenStep[r]) ? colStart : mWinStart
        lastGenStep[r] = curGenStep
        func inWindow(_ tau: Double) -> Bool { tau >= scanFrom && tau < mWinEnd }

        switch mode {
        case .euclid:
            // EUCLID LINES (2026-09-29 fixed-4-row redesign): ALWAYS exactly 4 lines — SnapshotBuilder's
            // `euclidLinesForEditing()` guarantees this (an untouched machine's row 0 derives from the flat
            // single-euclid fields, rows 1-3 silent, so a pre-redesign doc plays byte-identical). TARGET+PICK
            // merged into `noteSelResolved` (a specific rank N1…N8, or an aggregate ALL/LOW/HIGH/BOT2/TOP2/CYCLE/
            // RANDOM). DIRECTION (`reverseResolved`) mirrors the pattern by flipping the READ INDEX into the
            // already-rotated buffer, not rebuilding it — rotate-then-reverse ≠ reverse-then-rotate in general
            // (they differ by a shift of 2×rotate mod n), so this is a deliberate, tested composition order, not
            // an arbitrary one (see `testEuclidReverseFlipsReadIndexNotRebuiltBuffer`).
            let srcCount = srcNotes.count
            // ONE GLOBAL RIFF/NOTE SOURCE (Paul 2026-10-12, second same-day ferry) — SUPERSEDES the per-lane
            // (0...3) sourceMode dispatch entirely: ALL 4 lanes now read ONE shared pool, built once per
            // cell-render from `p.euclideousNoteSourceResolved` (MIDI IN / CHORD / KEY) — Euclideous's own
            // reserved row only; every other `.euclid` cell in the grid keeps reading the single shared
            // `srcNotes`/`srcCount` this file always has, via `laneCount`/`laneNotes`'s own fallback branch,
            // byte-identical to before this feature (`isEuclideousRow` is false there). `globalSrcUsesLegacy`
            // mirrors the OLD per-lane fallback's own reasoning (a pre-existing "no receivers configured at
            // all" doc shape) — `globalSrcChanMaskSet` (SnapshotBuilder.swift) is unconditionally true for a
            // Euclideous row, so this flag never actually fires today; kept as a defensive fallback matching
            // the field's own `Bool` default (false), not a live concern.
            let isEuclideousRow = r == Snap.euclideousRow
            var globalSrcUsesLegacy = false
            // CHORDS pool, resolved at the beat it is FOR. The pool used to be built once per render window at the window's START beat, so a hit that lands exactly on a chord
            // change (a lane on the bar line under a chord that changes on the bar line — the usual case) read the PREVIOUS chord: on a legato lane that made it the pitch
            // already held, so it merged silently, and otherwise it played the old chord's note on the new chord's downbeat. `refreshChordPool(atBeat:)` is called by each tick
            // with that tick's own beat and rebuilds only when the beat falls in a different chord step than the pool was built for (a chord change — not per window).
            var chordPoolStep = Int.min
            var canonBufMask: UInt8 = euclideousPoolSrcAll   // POOL ferry: the SOURCES mask of the lane whose pool the shared buffer holds (per window, like `chordPoolStep`)
            let chordPoolRateBeats = p.chordsRateBeats > 0 ? p.chordsRateBeats : 4
            // TWO CHORD GRIDS (2026-11-03): grid 2's progression clock. A lane on CHORDS 2 steps by THIS rate (and reads `p.chords2`); every other lane — the live pool included — is grid 1 and the line above.
            let chordPoolRateBeats2 = p.chords2.rateBeats > 0 ? p.chords2.rateBeats : 4
            func chordRateBeats(_ grid: Int) -> Double { grid == 1 ? chordPoolRateBeats2 : chordPoolRateBeats }
            // SOURCES STACK ferry (2026-10-26): MIDI always listens, CHORDS and KEY stack under it. The three layers
            // are built into their own buffers, then `euclideousBuildSourceStack` merges them into globalSrcBuf. The
            // per-window MIDI-PLAYING flag (`euclideousStackMidiPlaying`) was computed in `process()`; recompute the
            // CHORDS condition here from the plan to gate the per-tick chord refresh.
            var chordLayerCount = 0, chordLayerIsRest = false
            var midiLayerCount = 0
            var pickLayerCount = 0
            let euPlan = p.euclideousSourcePlan
            // Sources panel v2: re-merge on a chord-step change whenever CHORDS is ON (a redundant merge under
            // REPLACE-while-MIDI is harmless — `euclideousBuildSourceStack` re-evaluates "allowed").
            let euChordsActive = euPlan.chordsOnR
            // CHORDS PAGE ferry (2026-11-04) §3: a grid's resolved playing column, or −1 for a PLAIN-TIME grid (no
            // advance, no restart) so the chord resolve takes its EXACT pre-ferry path (byte-identical by
            // construction — `chordColumn` is engaged only when a grid actually uses LOOP / RIFF or a restart).
            func chordAdvanceColumn(_ grid: Int, beat: Double) -> Int {
                let cfg = grid == 1 ? p.chords2.advanceConfig : p.chordsAdvanceConfig
                // RESETS V3 §1.6 / C-toggle: by default the grid reads the NO-ALL schedule so ALL never advances it (byte-identical when ALL is empty); a grid that HONOURS restarts reads the full schedule, so ALL's restarts count as LOOP / RIFF events.
                let sched = sceneChordSchedule(p, grid)
                let o = sceneChordsNow[grid]
                return chordsAdvanceIsPlainTime(cfg) && o.from <= 0 ? -1 : chordColumn(cfg, beat: beat, schedule: sched, barBeats: beatsPerBar, origin: o)
            }
            func fillChordLayer(atBeat m: Double, grid: Int = 0) {
                let col = chordAdvanceColumn(grid, beat: m)
                chordPoolStep = col >= 0 ? col : Int((m / chordRateBeats(grid)).rounded(.down))   // the cache key tracks the ADVANCE column for an advance grid, the TIME step otherwise
                chordLayerCount = chordSeqNotesInto(&chordPoolScratch, beat: m, p, keyRoot: p.euclideousChordKeyRoot, keyTones: p.euclideousChordKeyTones, followNote: nil, grid: grid, column: col)
                chordLayerIsRest = chordLayerCount == 0   // §2.6: chordSeqNotesInto returns 0 ONLY for a REST column (PATTERN mode — a real degree always yields ≥1)
            }
            // MIDI IN OCTAVES (2026-11-01) §2.2: under IGNORE (and not ROOT, which admits no played notes) the held notes are FOLDED into `midiFoldBuf` before the builder admits them — before its one-layer short cut — so everything after
            // (admission, dedupe, KEY's mean, CLASHES, the cap, the readers' octave copies) sees only the folded notes. KEEP passes the layer through untouched (byte-identical). The returned slice is a temporary of the one call, so the next write to `midiFoldBuf` never copies.
            let euPlanIsRoot = euPlan.midiModeR == .root
            // INPUTS + HARMONY: `root` is the BUILDING plan's — the page plan's for the default lanes, a lane's own for the others (a ROOT lane admits no played notes, so there is nothing to fold).
            func midiForPool(_ src: ArraySlice<(note: Int, vel: UInt8)>, root: Bool) -> ArraySlice<(note: Int, vel: UInt8)> {
                guard !root, euPlan.midiOctavesR == .ignore else { return src }
                let n = euclideousFoldToBase(src, into: &midiFoldBuf, baseC: euclideousKeyBaseC)
                return midiFoldBuf[0..<n]
            }
            // §2.9 / INPUTS 3.2: tag the shared buffer's first ≤16 notes with the source that supplied each — the merge's OWN priority (MIDI → CHORDS → PICK, else KEY) over the SAME layer slices the build used, each recognised by its moved value (a
            // ROOT build admits no played note; t = 0 compares exactly) — and remember which sources the build had lit. A layer whose chip / switch is off for the BUILDING plan is never matched (a lane with only KEY must not tag a KEY tone CHORDS because a chord happens to share the pitch). Exact; no second pool is built.
            func tagSources(midi: ArraySlice<(note: Int, vel: UInt8)>, chords: ArraySlice<Int>, pick: ArraySlice<Int>, t: Int, rootMode: Bool, st: EuclideousStackResult, midiOn: Bool, chordsOn: Bool, pickOn: Bool) {
                let shown = min(16, globalSrcCount)
                for i in 0..<shown {
                    let n = globalSrcBuf[i].note
                    var src: UInt8 = 3, hit = false
                    if !rootMode && midiOn { for k in midi.indices where (t == 0 ? midi[k].note : euclideousRootMoved(midi[k].note, by: t)) == n { src = 0; hit = true; break } }
                    if !hit && chordsOn { for k in chords.indices where (t == 0 ? chords[k] : euclideousRootMoved(chords[k], by: t)) == n { src = 1; hit = true; break } }
                    if !hit && pickOn { for k in pick.indices where (t == 0 ? pick[k] : euclideousRootMoved(pick[k], by: t)) == n { src = 2; break } }
                    bufSources[i] = src
                }
                bufLitBits = (st.midiPlaying ? 1 : 0) | (st.chordsLit ? 2 : 0) | (st.pickLit ? 4 : 0) | (st.keyLit ? 8 : 0)
            }
            func mergeStack(atBeat m: Double) {
                fillChordLayer(atBeat: m)
                let t = (euPlanIsRoot && euPlan.midiOnR) ? euclideousRootT : 0   // the document's latched t moves only a ROOT build with MIDI IN on (INPUTS + HARMONY §2.4)
                let midi = midiForPool(midiLayerBuf[0..<midiLayerCount], root: euPlanIsRoot)
                poolBuildCount &+= 1
                let st = euclideousBuildSourceStack(
                    into: &globalSrcBuf, cap: globalSrcBuf.count,
                    midi: midi, midiPlaying: euclideousStackMidiPlaying,
                    chords: chordPoolScratch[0..<chordLayerCount], chordsIsRest: chordLayerIsRest,
                    pick: pickLayerBuf[0..<pickLayerCount],
                    key: keyLayerBuf[0..<keyLayerCount],
                    plan: euPlan, clash: p.euclideousClashPolicy, midiStatusOut: &liveMidiStatusScratch, rootTranspose: t)
                for i in 0..<euclideousStatusMidiNotes.count { euclideousStatusMidiNotes[i] = liveMidiStatusScratch[i] }   // RENDER→MAIN: published element by element into the fixed buffer
                globalSrcCount = st.count
                euclideousStatusMidiCount = min(euclideousStatusMidiNotes.count, st.midiAdmitted)
                euclideousStatusMidiPlaying = st.midiPlaying
                euclideousStatusChordsLit = st.chordsLit; euclideousStatusChordsRest = st.chordsRest
                euclideousStatusKeyLit = st.keyLit; euclideousStatusKeyAdded = st.keyAdded
                // Sources panel v2 §5.9/§7: the per-source added counts + the pool dropped total.
                euclideousStatusPickLit = st.pickLit; euclideousStatusDropped = st.dropped
                euclideousStatusMidiAdded = st.midiAdded; euclideousStatusChordsAdded = st.chordsAdded; euclideousStatusPickAdded = st.pickAdded
                // §7.3 (the panel's POOL block, until it goes): lane-1's first ≤8 notes with the source that supplied each — now the shared tagger's output.
                tagSources(midi: midi, chords: chordPoolScratch[0..<chordLayerCount], pick: pickLayerBuf[0..<pickLayerCount], t: t, rootMode: euPlanIsRoot, st: st, midiOn: euPlan.midiOnR, chordsOn: euPlan.chordsOnR, pickOn: euPlan.pickOnR)
                if euPlanIsRoot {   // a ROOT build admits no played note, but HARMONY's MIDI IN strip still shows what is held (an old document whose PLAN mode is ROOT has every lane following it)
                    let held = min(euclideousStatusMidiNotes.count, midiLayerCount)
                    for i in 0..<held { euclideousStatusMidiNotes[i] = UInt8(max(0, min(127, midiLayerBuf[i].note))) }
                    euclideousStatusMidiCount = held
                }
                let poolShown = min(8, globalSrcCount)
                euclideousStatusPoolCount = poolShown
                for i in 0..<poolShown {
                    euclideousStatusPoolNotes[i] = UInt8(max(0, min(127, globalSrcBuf[i].note)))
                    euclideousStatusPoolSources[i] = bufSources[i]
                }
            }
            // §2: re-merge at a tick only when the CHORDS column changed AND chords are contributing — otherwise the
            // window-start merge stands (byte-identical to a KEY/MIDI doc, which never changed within a window either).
            func refreshStack(atBeat m: Double) {
                guard isEuclideousRow, euChordsActive else { return }
                let mm = m + 1e-9                                    // a tick a hair under a chord boundary belongs to the new chord
                let col = chordAdvanceColumn(0, beat: mm)            // live pool = grid 0 (CHORD 1)
                let key = col >= 0 ? col : Int((mm / chordPoolRateBeats).rounded(.down))
                guard key != chordPoolStep else { return }
                mergeStack(atBeat: mm)
            }
            // CHORD CANON (2026-10-31, all sources): a delayed lane's pool — the SAME merge as `mergeStack`, but of the layers as they were `d` beats ago: MIDI IN / PICK / KEY from the history (`canonHistory`, the entry in force at elapsed
            // beat e − d; the player's note-offs and a key change reach the lane `d` late), CHORDS from its closed form at host beat m − d (a rest while the lane is still waiting for its first chord, in which case every layer is
            // empty and the lane is silent). Written into the same `globalSrcBuf` the lane's reads already use; the buffer is re-keyed (chord step, history entry) whenever the lane needs a different pool, and `chordPoolStep` is
            // parked on the dirty key so the live refresh restores the live pool for the next undelayed lane. It never touches the status the live merge publishes to the UI (the SOURCES panel shows the live pool).
            func mergeCanonStack(_ read: EuclideousCanonRead, entry: Int64, plan lp: SourcePlan, grid: Int, column: Int = -1) {   // `lp`: the page plan, or (POOL ferry) with this lane's SOURCES written in; `column` ≥ 0 = the delayed ADVANCE column (CHORDS PAGE)
                var midiN = 0, pickN = 0, keyN = 0
                var playing = false
                var rootT = 0   // the t in force at the lane's own moment (recorded with the entry), not the live one
                if !read.waiting && entry >= 0 {
                    midiN = canonHistory.fillMidi(entry, into: &canonMidiBuf)
                    playing = canonHistory.midiPlaying(entry)
                    rootT = canonHistory.rootTranspose(entry)
                    pickN = canonHistory.fillPick(entry, into: &canonPickBuf)
                    let k = canonHistory.key(entry)
                    keyN = euclideousCanonKeyNotes(root: k.root, mask: k.mask, into: &canonKeyBuf)
                }
                if read.waiting {
                    chordLayerCount = 0; chordLayerIsRest = true
                } else if lp.chordsOnR {
                    // CHORDS PAGE §3.7: an ADVANCE grid delayed by this lane reads its column at the delayed beat (`column` ≥ 0, beat unused by PATTERN); a plain-TIME grid takes the pre-ferry step-middle path, byte-identical.
                    chordLayerCount = chordSeqNotesInto(&chordPoolScratch, beat: column >= 0 ? 0 : euclideousCanonStepBeat(step: read.step, rateBeats: chordRateBeats(grid)), p, keyRoot: p.euclideousChordKeyRoot, keyTones: p.euclideousChordKeyTones, followNote: nil, grid: grid, column: column)
                    chordLayerIsRest = chordLayerCount == 0
                } else {
                    chordLayerCount = 0; chordLayerIsRest = false
                }
                poolBuildCount &+= 1
                let canonRoot = lp.midiModeR == .root
                let canonT = (canonRoot && lp.midiOnR) ? rootT : 0
                let canonMidi = midiForPool(canonMidiBuf[0..<midiN], root: canonRoot)
                let st = euclideousBuildSourceStack(
                    into: &globalSrcBuf, cap: globalSrcBuf.count,
                    midi: canonMidi, midiPlaying: playing,   // the history is RAW: a delayed lane folds at read time
                    chords: chordPoolScratch[0..<chordLayerCount], chordsIsRest: chordLayerIsRest,
                    pick: canonPickBuf[0..<pickN],
                    key: canonKeyBuf[0..<keyN],
                    plan: lp, clash: p.euclideousClashPolicy, midiStatusOut: &canonMidiStatusScratch, rootTranspose: canonT)   // …and moves by the t of THAT moment (a ROOT lane with MIDI IN on only)
                globalSrcCount = st.count
                tagSources(midi: canonMidi, chords: chordPoolScratch[0..<chordLayerCount], pick: canonPickBuf[0..<pickN], t: canonT, rootMode: canonRoot, st: st, midiOn: lp.midiOnR, chordsOn: lp.chordsOnR, pickOn: lp.pickOnR)
            }
            func refreshCanonStack(beat m: Double, delayBeats: Double, lane: Int, plan lp: SourcePlan, mask: UInt8) {   // `mask`: the lane KEY (chips | mode << 5); INPUTS + HARMONY: SLIP is gone
                let e = canonWinElapsed + (m - mWinStart)                       // elapsed beats at this tick
                let grid = euclideousLaneChordGrid(mask & euclideousPoolSrcAll5)   // TWO CHORD GRIDS: this lane's progression (its clock too)
                let read = euclideousCanonChordRead(beat: m, elapsed: e, rateBeats: chordRateBeats(grid), delayBeats: delayBeats, slipPercent: 0, entry: p.canonEntry, lane: lane)
                var entry: Int64 = -1
                if !read.waiting, let sq = canonHistory.seq(atOrBefore: e - delayBeats) {
                    entry = sq
                }
                // CHORDS PAGE §3.7: an advance grid's delayed column is `chordColumn` at (m − delay); plain-TIME keeps read.step (SLIP, a TIME-step roll, applies to plain-TIME only — a documented limit for advance grids).
                let cfg = grid == 1 ? p.chords2.advanceConfig : p.chordsAdvanceConfig
                let schedDel = sceneChordSchedule(p, grid)
                let delayedCol = (!read.waiting && (!chordsAdvanceIsPlainTime(cfg) || sceneChordsNow[grid].from > 0)) ? chordColumn(cfg, beat: m - delayBeats, schedule: schedDel, barBeats: beatsPerBar, origin: sceneChordsNow[grid]) : -1
                let chordKey = read.waiting ? euclideousCanonWaitingKey : (delayedCol >= 0 ? delayedCol : read.step)
                if chordPoolStep == euclideousCanonDirtyKey && canonBufChord == chordKey && canonBufEntry == entry && canonBufMask == mask { return }   // the buffer already holds exactly this pool
                mergeCanonStack(read, entry: entry, plan: lp, grid: grid, column: delayedCol)
                chordPoolStep = euclideousCanonDirtyKey; canonBufChord = chordKey; canonBufEntry = entry; canonBufMask = mask
            }
            // POOL ferry SOURCES (2026-11-02) §3: a lane that switched some of the four sources off builds its pool with the SAME stacked pool function over the LIVE layers (`lp`: the page plan with the lane's switches ANDed in), without
            // touching the status the sources panel shows. Like a delayed lane it re-keys the shared buffer — here by (chord step, mask), which is enough because the live layers cannot change inside a window — and parks the dirty key, so
            // the lanes with the SAME mask share one build and the next default lane restores the live pool. ROOT's transpose and the OCTAVES fold apply inside the build as they do in `mergeStack`.
            func mergeLaneStack(plan lp: SourcePlan, atBeat m: Double, grid: Int) {
                fillChordLayer(atBeat: m, grid: grid)
                let laneRoot = lp.midiModeR == .root
                let t = (laneRoot && lp.midiOnR) ? euclideousRootT : 0   // INPUTS + HARMONY §2.4: t moves the lane's pool only while the LANE is in ROOT with its MIDI IN chip on
                let midi = midiForPool(midiLayerBuf[0..<midiLayerCount], root: laneRoot)
                poolBuildCount &+= 1
                let st = euclideousBuildSourceStack(
                    into: &globalSrcBuf, cap: globalSrcBuf.count,
                    midi: midi, midiPlaying: euclideousStackMidiPlaying,
                    chords: chordPoolScratch[0..<chordLayerCount], chordsIsRest: chordLayerIsRest,
                    pick: pickLayerBuf[0..<pickLayerCount],
                    key: keyLayerBuf[0..<keyLayerCount],
                    plan: lp, clash: p.euclideousClashPolicy, midiStatusOut: &canonMidiStatusScratch, rootTranspose: t)
                globalSrcCount = st.count
                tagSources(midi: midi, chords: chordPoolScratch[0..<chordLayerCount], pick: pickLayerBuf[0..<pickLayerCount], t: t, rootMode: laneRoot, st: st, midiOn: lp.midiOnR, chordsOn: lp.chordsOnR, pickOn: lp.pickOnR)
            }
            func refreshLaneStack(plan lp: SourcePlan, mask: UInt8, atBeat m: Double) {   // `mask`: the lane KEY (chips | mode << 5)
                let mm = m + 1e-9                                        // a tick a hair under a chord boundary belongs to the new chord
                let grid = euclideousLaneChordGrid(mask & euclideousPoolSrcAll5)                 // TWO CHORD GRIDS: CHORDS 2 steps by grid 2's clock and reads grid 2's progression (bit 4 is in `mask`, so the cache key already tells the grids apart)
                let col = chordAdvanceColumn(grid, beat: mm)
                let step = col >= 0 ? col : Int((mm / chordRateBeats(grid)).rounded(.down))   // CHORDS PAGE: key on the advance column for an advance grid
                if chordPoolStep == euclideousCanonDirtyKey && canonBufChord == step && canonBufEntry == Int64.max && canonBufMask == mask { return }   // the buffer already holds exactly this lane-source pool
                mergeLaneStack(plan: lp, atBeat: mm, grid: grid)
                chordPoolStep = euclideousCanonDirtyKey; canonBufChord = step; canonBufEntry = Int64.max; canonBufMask = mask
            }
            // HOLD/LATCH (Paul 2026-10-20, fixed 2026-10-21): checked HERE, once per Euclideous-row tick, so leaving
            // and returning to a MIDI contribution both reset correctly. Must run BEFORE fillMidiLayer (which reads
            // the pool). MIDI always listens now, so this no longer needs a source-mode guard.
            if isEuclideousRow, p.euclideousHoldLatchMode != euclideousHoldLatchPrevMode {
                euclideousHoldLatchPool.reset()
                for i in euclideousHoldLatchPrevHeld.indices { euclideousHoldLatchPrevHeld[i] = false }
                euclideousHoldLatchPrevMode = p.euclideousHoldLatchMode
            }
            // The MIDI layer: `livePool` (not the shadowed `pool`) avoids a self-arming door's content leaking in;
            // filtered by LISTEN ON. HOLD mirrors/freezes it, LATCH accumulates — both read back OMNI (filtered at
            // capture). Always built now (MIDI always listens); an empty live pool yields an empty layer.
            // HOLD (Paul 2026-12-23): while any key is down it follows the keys, so one chord replaces another; when the last one lifts it freezes the chord the hand let go of (`captureReleased`, within RELEASE GRACE),
            // not what was left of it as the fingers came up.
            func fillMidiLayer() {
                switch p.euclideousHoldLatchMode {
                case .hold:
                    if livePool.srcCount(chanMask: p.globalSrcChanMask, cableMask: 0b1111) > 0 {
                        euclideousHoldLatchPool.captureFiltered(from: livePool, chanMask: p.globalSrcChanMask, cableMask: 0b1111)
                    } else {
                        euclideousHoldLatchPool.captureReleased(from: livePool, grace: EuclideousSourceStack.releaseGraceSeconds * fSampleRate)
                    }
                    midiLayerCount = euclideousFillPoolLayer(into: &midiLayerBuf, from: euclideousHoldLatchPool, chanMask: 0xFFFF)
                case .latch:
                    euclideousHoldLatchPool.latchAddStep(from: livePool, chanMask: p.globalSrcChanMask, cableMask: 0b1111, prevHeld: &euclideousHoldLatchPrevHeld)
                    midiLayerCount = euclideousFillPoolLayer(into: &midiLayerBuf, from: euclideousHoldLatchPool, chanMask: 0xFFFF)
                case nil:
                    midiLayerCount = euclideousFillPoolLayer(into: &midiLayerBuf, from: livePool, chanMask: p.globalSrcChanMask)
                }
            }
            // The KEY layer: the scale tones in ONE base octave (baseOct 3 = MIDI 48/C3); the rank-fold rule extends
            // higher octaves, so pre-baking a second octave would double-extend. Exactly today's `.key` formula.
            func fillKeyLayer() {
                let root = ((p.euclideousChordKeyRoot % 12) + 12) % 12
                let base = euclideousKeyBaseC   // MIDI 48 (baseOct 3 = C3); the OCTAVES fold voices played notes from this same C
                var n = 0
                for iv in p.euclideousChordKeyTones where n < keyLayerBuf.count {
                    let note = base + root + iv
                    if note >= 0 && note <= 127 { keyLayerBuf[n] = note; n += 1 }
                }
                keyLayerCount = n
            }
            // The PICK layer (Sources panel v2 §2.5c): the resolved plan's tapped-in notes, ascending, ≤16, copied
            // into the fixed `pickLayerBuf` (no allocation — the snapshot's pickNotes array is bounded ≤16).
            func fillPickLayer() {
                pickLayerCount = 0
                if let pn = euPlan.pickNotes {
                    for v in pn where pickLayerCount < pickLayerBuf.count { pickLayerBuf[pickLayerCount] = Int(v); pickLayerCount += 1 }
                }
            }
            if isEuclideousRow {
                fillMidiLayer()
                // MIDI IN ROOT (§2.5a/b): the lowest note held NOW (after LISTEN ON, HOLD / LATCH — the layer is ascending) sets the transpose; with nothing held the last value stays latched (RELEASE GRACE plays no part). The window-top clear in
                // `process()` already zeroed it when MIDI IN is off or the mode isn't ROOT.
                if midiLayerCount > 0 {   // INPUTS + HARMONY §2.5: ONE value for the document — tracked whenever notes are held, applied only by a ROOT lane with its MIDI IN chip on; cleared only by a load (`sceneFlush`)
                    euclideousRootNote = midiLayerBuf[0].note
                    euclideousRootT = euclideousRootTranspose(lowestHeld: euclideousRootNote, baseC: euclideousKeyBaseC)
                }
                fillPickLayer()
                fillKeyLayer()
                mergeStack(atBeat: mWinStart)
                // CHORD CANON, all sources: while any lane is delayed, remember the live layers (an unchanged window records nothing) so a delayed lane can read them back.
                if p.euclidLines.indices.contains(where: { p.euclidLines[$0].chordDelayResolved > 0 }) {
                    canonHistory.record(at: canonWinElapsed, midi: midiLayerBuf[0..<midiLayerCount], midiPlaying: euclideousStackMidiPlaying, pick: pickLayerBuf[0..<pickLayerCount],
                                        keyRoot: p.euclideousChordKeyRoot, keyMask: euclideousCanonKeyMask(tones: p.euclideousChordKeyTones), rootT: euclideousRootT)   // ROOT: a change of t is a change of the pool, like a chord change (spec 2.9)
                }
            }
            func laneCount(_ li: Int) -> Int { (isEuclideousRow && !globalSrcUsesLegacy) ? globalSrcCount : srcCount }
            func laneNotes(_ li: Int) -> ArraySlice<(note: Int, vel: UInt8)> { (isEuclideousRow && !globalSrcUsesLegacy) ? globalSrcBuf[0..<globalSrcCount] : srcNotes }
            // KIT SOURCE (2026-11-23, §2.1): the lane's pool IS its 8 kit notes, rank 1→8 in stored order, vel 100 (the kit velocity scales at emission, §3.1, not the pool entry). No stacked build, no sort, no pitch change.
            func fillKitPool(_ lane: Int) {
                let k = euclideousKit
                for r in 0..<8 { globalSrcBuf[r] = (Int(k.note(lane: lane, rank: r)), 100) }
                globalSrcCount = 8
            }
            // INPUTS + HARMONY §2.1: one lane's build inputs — its plan (chips AND switches, its own mode), the shared buffer's cache key and whether the lane is a DEFAULT lane (every chip, the page's mode: it reads the window-top live merge).
            func laneBuildInfo(_ line: EuclidLine) -> (plan: SourcePlan, key: UInt8, isDefault: Bool, mode: MidiMode) {
                let mask = line.poolSrcMaskResolved
                let mode = euclideousLaneMidiMode(line.midiMode, planMode: euPlan.midiModeR)
                return (euclideousLaneSourcePlan(euPlan, mask: mask, mode: mode), euclideousLaneKey(mask: mask, mode: mode), mask == euclideousPoolSrcAll && mode == euPlan.midiModeR, mode)
            }
            // POOL status (INPUTS NOW, the NOTES keys, the grid's labels): the pool in the shared buffer RIGHT NOW is lane `lane`'s — ≤ 16 ascending notes + the true count, the two highest, the lane's effective sources, each received note's SOURCE (INPUTS 3.2),
            // the lane's MIDI mode and applied root transpose (3.4) and which sources its last build had lit (the header pips, 6.2). An empty pool clears the lane's lit ranks (nothing is playing out of it).
            func writeLanePoolStatus(lane: Int, line: EuclidLine) {
                let c = laneCount(lane)
                laneStat.count[lane] = c
                let ns = laneNotes(lane)
                for i in 0..<min(16, c) { laneStat.notes[lane * 16 + i] = UInt8(clamping: ns[ns.startIndex + i].note); laneStat.sources[lane * 16 + i] = bufSources[i] }
                laneStat.top[lane * 2] = c >= 2 ? UInt8(clamping: ns[ns.startIndex + c - 2].note) : 0
                laneStat.top[lane * 2 + 1] = c >= 1 ? UInt8(clamping: ns[ns.startIndex + c - 1].note) : 0
                let eff = euclideousLaneSources(panel: euclideousPanelSwitches(euPlan), mask: line.poolSrcMaskResolved)
                laneStat.srcBits[lane] = (eff.midi ? 1 : 0) | (eff.chords ? 2 : 0) | (eff.pick ? 4 : 0) | (eff.key ? 8 : 0)
                let info = laneBuildInfo(line)
                laneStat.midiMode[lane] = info.mode == .add ? 0 : (info.mode == .replace ? 1 : 2)
                laneStat.rootT[lane] = (info.mode == .root && info.plan.midiOnR) ? euclideousRootT : 0
                laneStat.contrib[lane] = bufLitBits
                if c == 0 { laneStat.played[lane] = 0 }
            }
            // A lane with no hits (or switched off) still has a pool its NOW row and NOTES keys name: its pool through its own chips and mode at the window start (CANON needs hits to act, so it is not applied).
            func idleLanePoolSample(lane: Int, line: EuclidLine) {
                if isEuclideousRow, lane >= 0, lane < 4, euclideousKit.kitOn(lane) {   // KIT SOURCE §2.1/§5.4: an idle KIT lane's pool (for the NOW/POOL display) is its kit
                    fillKitPool(lane)
                } else {
                    let info = laneBuildInfo(line)
                    if !info.isDefault { refreshLaneStack(plan: info.plan, mask: info.key, atBeat: mWinStart) }
                    else if chordPoolStep == euclideousCanonDirtyKey { mergeStack(atBeat: mWinStart + 1e-9) }
                }
                writeLanePoolStatus(lane: lane, line: line)
                laneStat.played[lane] = 0
            }
            // one line = one euclid pass; reuses `euclidBuf` (filled + consumed synchronously before the next line).
            // DIRECTION (Paul 2026-10-01, 3-way redesign): `dir` replaces the old binary `reverse` — FWD/BKW read the
            // n-length buffer directly/mirrored (unchanged math, renamed); PING-PONG reuses RIFF's own `.pingpong`
            // shape (period 2n, each endpoint sounding on two consecutive ticks) via `euclidCycleLen`/`euclidReadIndex`.
            // GATE/OCTAVE are new per-lane fields threaded straight to `strikeChord`.
            // Resolves an aggregate/rank note-select against a walk ordinal into (pickIndex, pickRange) — shared
            // by the HIT and MISS paths below (Paul 2026-10-02 hit/miss split) so the ALL/LOW/HIGH/BOT2/TOP2/
            // CYCLE/RANDOM switch exists exactly once; RIFF/ARP are intentionally NOT handled here (they resolve
            // an explicit note via a separate mechanism entirely, and MISS never offers them — see the guard at
            // the MISS call site). A pure extraction of the pre-existing inline logic, not a behaviour change.
            // PER-LANE I/O (Paul 2026-10-08): `count` is now an explicit parameter (was the outer, cell-shared
            // `srcCount`) — each call site passes `laneCount(lineIndex)`, so this resolves against whichever
            // pool THAT lane actually reads (its own MIDI/KEY/CHORDS choice), not the cell's shared one.
            func resolveEuclidPick(_ sel: EuclidNoteSel, ord: Int64, count: Int) -> (index: Int?, range: (lo: Int, hi: Int)?) {
                if let rank = sel.specificRank { return (rank - 1, nil) }
                switch sel {
                case .all: return (nil, nil)
                case .low: return (0, nil)
                case .high: return (count - 1, nil)
                case .bottom2: return count > 0 ? (nil, (0, min(1, count - 1))) : (nil, nil)
                case .top2: return count > 0 ? (nil, (max(0, count - 2), count - 1)) : (nil, nil)
                case .cycle, .random:
                    guard count > 0 else { return (nil, nil) }
                    let idx = sel == .cycle
                        ? Int(((ord % Int64(count)) + Int64(count)) % Int64(count))
                        : Int(splitmix64Mix(UInt64(bitPattern: ord) &+ 0x9E3779B97F4A7C15) % UInt64(count))
                    return (idx, nil)
                default: return (nil, nil)   // N1…N8 already resolved via specificRank above; .riff/.arp never reach here
                }
            }
            // ABSOLUTE VELOCITY (Paul 2026-10-09, XY pad redesign): `resolveEuclidPick` answers either a single
            // index, a closed range (BOT2/TOP2), or neither (ALL) — the `onlyIndex:`/`strikeChord` path reads an
            // INHERITED velocity per note, which is exactly right for a SCALE multiplier but wrong once a lane's
            // own VELOCITY pad is a genuine absolute override: there's no single inherited value for `.all` (no
            // index at all) to apply an absolute override "instead of." Normalizing to a concrete, always-
            // populated index list lets every pick shape strike via `explicitNote:` uniformly (one `strikeChord`
            // call per note, each carrying the SAME absolute velocity) instead of forking on which pick shape it is.
            // BUG HUNT 2026-12-12: a Range, not an Array — the same indices in the same order, with no allocation on the hit path (and no trap on hi < lo).
            func resolvedPickIndices(_ pickIndex: Int?, _ pickRange: (lo: Int, hi: Int)?, count: Int) -> Range<Int> {
                if let range = pickRange { return range.lo..<max(range.lo, range.hi + 1) }
                if let idx = pickIndex { return idx..<(idx + 1) }
                return 0..<max(0, count)
            }
            // LANE LOCK: every read of a lane's (or its partner's) line inside `runEuclidLine` goes through this — the snapshot's lines, or, for the window segment a lock snap has changed, the same lines with L applied.
            var linesView = p.euclidLines
            // ANSWER ferry: is lane `dl` silent at `beat` — PLAY off, LANES-muted or solo-silenced? (The same test HOCKET's destination-swallow makes; here it is the RECEIVING lane's mute / solo for a hit it emits on behalf of its TRADE partner.)
            func tradeLaneIsSilenced(_ dl: Int, atBeat beat: Double) -> Bool {
                guard dl >= 0, dl < linesView.count else { return true }
                let dline = linesView[dl]
                if !dline.enabledResolved { return true }
                let geo = euclideousLaneStepGeometry(lines: linesView, lane: dl, defaultRateBeats: p.euclidRateBeats)
                let g = euclideousLaneGridResolved(line: dline, lane: dl, legacyOn: p.euclideousLanesSeqOn, legacyRate: p.euclideousLanesSeqRate, legacyLen: p.euclideousLanesSeqLen,
                                                   legacyCells: p.euclideousLanesSeqCells, stepBeats: geo.sub, passBeats: Double(geo.cycleLen) * geo.sub, beatsPerBar: beatsPerBar)
                let unit = g.muteUnit.beats(stepBeats: geo.sub, passBeats: Double(geo.cycleLen) * geo.sub)
                return !euclideousLaneMayStrike(lane: dl, soloMask: soloMaskNow(snapshot: p.soloMask), muteAudible: euclideousLaneAudible(beat: beat, cells16: g.muteCells, unitBeats: unit), enabled: true, partMask: partSoloMaskNow(snapshot: p.partSoloMask))
            }
            func runEuclidLine(lineIndex: Int, pulses kIn: Int, steps nIn: Int, rotate: Int, dir: EuclidDir, noteSel: EuclidNoteSel, gate: Double, octave: Int, velocity: Double, velocityAbsolute: Int, rate: Double, busOverride: UInt8?,
                                // THE NINE PORTS (2026-10-26): the bus (one bit) the lane's RIFF layer leaves on, and the one its NOTES layer leaves on —
                                // `FourfoldPorts.busMask(lane:part:)`. Fixed by the lane; read ONLY inside the `isEuclideousRow` branch.
                                riffBus: UInt8 = 0, notesBus: UInt8 = 0,
                                missNoteSel: EuclidNoteSel? = nil, missGate: Double = 0.9, missOctave: Int = 0, missVelocity: Double = 1.0,
                                patternMiss: Bool = false,
                                useRiff: Bool = false, riffRotate: Int = 0, riffOctave: Int = 0,
                                riffDir: RiffDir = .forward, riffDirSeed: Int = 0, riffDirBias: Double = 0, tilt: Double = 0,
                                riffLock: Bool = false, riffInvert: Bool = false, riffOnRest: EuclidRiffOnRest = .skip,
                                riffStride: Int = 1, riffLength: Int = 8, riffAdvanceStep: Bool = false, riffAdvanceEvery: Int = 1, melodyTranspose: Int = 0,
                                mask: EuclidLineMask = EuclidLineMask(), customHits: [Bool]? = nil,
                                // LIT NOTES PLUS THE RIFF (Paul 2026-10-13, second same-day ferry) — read ONLY
                                // inside the new `isEuclideousRow` branch below; every other (non-Euclideous)
                                // row keeps the existing `useRiff`-driven fork completely unchanged, so these
                                // four new params are harmless no-ops for it regardless of what's passed.
                                riffOn: Bool = false,
                                // NOTES TAB ferry (2026-10-19): what is lit is ONE fixed-size ordered list (`litOrder`: positions 0-7 = ranks 1-8, 8 = TOP 2, 9 = TOP), and the lit notes play
                                // on the hits `notesWhen` / `notesChance` choose, as `notesPlayAs` says. (The per-note octave shifts no longer sound — the parameter is gone.)
                                litOrder: EuclideousLitOrder = EuclideousLitOrder(), notesWhen: UInt8 = 0b11, notesChance: Int = 100,
                                // STACK WHEN ferry (2026-11-22): GAP (the stack also fires on steps the rhythm doesn't hit) and FIRST (keep only the first chosen step per pass). Default off ⇒ byte-identical. `notesChance` is now IGNORED (§4).
                                notesGaps: Bool = false, notesFirst: Bool = false,
                                // PLAY AS SEQUENCE (2026-11-08): `notesPlaySeq` is the lane's RAW stored optional (COW — reading/passing it never allocates, unlike `notesPlaySeqResolved`, which the render thread must not call); the active mode per hit
                                // is derived from it, with `notesPlayAs` the fallback single mode (nil sequence = the migrated single value, or a random roll's one mode). An empty sequence plays CHORD; a single chip is that mode always.
                                notesPlaySeq: [EuclideousPlayStep]? = nil, notesPlayAs: EuclidNotesPlayAs = .chord, notesReceivedOnly: Bool = false,
                                notesOn: Bool = true, notesVelocity: Int = 100, notesGate: Double = 0.9, notesRing: Bool = false,
                                // PLAY AS ROWS (2026-11-11): the three NOTES chains (RAW optionals — COW, never the *Resolved array accessors on the render thread) + per-rank counts + bass + shift/drift. The lit notes play through these now
                                // (`euclideousRowsResolve`), not `notesPlayAs`/`notesPlaySeq` (kept for the random roll's fallback mode and compiled-but-dead PLAY AS playback — §0.2). Defaulted to the §1.9 defaults so the one call site is the only change.
                                notesOrderChain: [EuclideousOrderChip]? = nil, notesVoicesChain: [EuclideousVoicesChip]? = nil, notesSpreadChain: [EuclideousSpreadChip]? = nil,
                                notesRankRoles: UInt16 = 0, notesRankRepeats: UInt16 = 0,   // KIT CARD AND RANK ROLES §1.1: REPEAT counts (nil field ⇒ 0 ⇒ ×2)
                                notesBassOn: Bool = false, notesBassMode: EuclideousBassMode = .hold,
                                notesShiftStart: Int = 0, notesDriftOn: Bool = false, notesDriftStep: Int = 1,
                                // LANES GRID (2026-10-18): the per-lane restart / mute grid is resolved INSIDE this function (it needs the
                                // lane's own step length and lap, known only after the pattern is built) from `linesView[lineIndex]` —
                                // so nothing grid-related is passed in any more.
                                // LISTEN TAB (ferry 2026-10-14) — all additive, defaulted to "off," so this
                                // function's one existing call site is the only one that needs to change.
                                // Partner indices are plain Ints (-1 = none/not applicable) rather than a
                                // bundled struct: `linesView`/`laneNotes`/`laneCount` are ALREADY in
                                // this closure's own captured scope (this is a nested func inside
                                // `process()`), so looking a partner's EuclidLine/pool up here directly is
                                // simpler and cheaper than having the call site pre-build and pass it.
                                // LISTEN REBUILT (ferry 2026-10-23): REPLACES every old listen* parameter above —
                                // one shared SOURCE lane (-1 = none) for the whole tab instead of a partner per row.
                                listenRhythm: EuclideousListenRhythmMode = .own, listenSource: Int = -1,
                                listenDelay: Int = 0, listenFeel: Double = 0, listenSpeed: Int = 0, listenDirection: EuclidDir = .fwd,
                                listenPitch: EuclideousListenPitchMode = .own, listenInterval: Int = 0, listenOctave: Int = 0,
                                // RHYTHM POLISH (2026-10-22): OFFSET's fractional part and whether this lane's TILT plays unrounded (`tiltFine`).
                                offsetFraction: Double = 0, tiltFine: Bool = false,
                                tickFrom: Double = -Double.infinity, tickBefore: Double = Double.infinity) {   // LANE LOCK: the segment of the window this call plays (the default is all of it)
                // LANE SOLO: every voice and echo tail this lane's hits open is stamped with the lane (Euclideous's own row only), so a solo can end exactly its notes.
                euclideousStrikeLane = isEuclideousRow ? Int8(lineIndex) : -1
                defer { euclideousStrikeLane = -1 }
                // LISTEN REBUILT §3 (COPY/FILL): REPLACES this lane's own generation entirely with the
                // SOURCE's own finished pattern (its own OFFSET/TILT/INV already baked in, via the SAME
                // `euclideousBuildHitPatternInto` FOLLOW used to read), remapped into DIRECTION's own
                // order (§3.4/`euclideousListenBorrowedIndex` — FWD mirrors the source's own LIVE playback
                // order, BKW reverses it, PING-PONG ping-pongs its STORED order) and shifted by DELAY (a
                // buffer rotation: "position p shows what the borrowed pattern had at p−DELAY," §3.6).
                // UNLIKE the old FOLLOW, this lane's own OFFSET/INV do NOT apply on top (§7: "a tab is
                // either fully the lane's own or fully paused" — the old "still applies on top" was
                // exactly the confusing half-overridden state this rebuild fixes).
                let n: Int
                var offsetFractionTotal = offsetFraction
                for i in 0..<32 { euclidMicro[i] = 0 }
                let copyOrFillValid = (listenRhythm == .copy || listenRhythm == .fill) && listenSource >= 0 && listenSource < linesView.count && listenSource != lineIndex
                var listenRhythmSourceRateBeats = rate
                if copyOrFillValid {
                    let sourceLine = linesView[listenSource]
                    let sourceN = euclideousBuildHitPatternInto(sourceLine, cells: &euclidListenScratch, micro: &euclidListenMicro)
                    euclideousListenBorrowedHits(sourcePattern: euclidListenScratch, n: sourceN, mode: listenRhythm, into: &euclidListenBorrowed)
                    // the follower's whole LAP in tick order: 2 × sourceN when it or its source is PING-PONG (the order goes out and back), else sourceN — walking only the first sourceN ticks played the forward half for ever
                    let lap = euclideousListenBorrowedLap(n: sourceN, followerDirection: listenDirection, sourceDirection: sourceLine.directionResolved)
                    for k in 0..<lap {
                        let srcIdx = euclideousListenBorrowedIndex(followerRaw: k, n: sourceN, followerDirection: listenDirection, sourceDirection: sourceLine.directionResolved)
                        euclidBuf[k] = euclidListenBorrowed[srcIdx]
                    }
                    n = lap
                    euclidRotateBuffer(&euclidBuf, steps: n, rotation: -listenDelay)
                    // FEEL (§3.7): a uniform micro-delay across every borrowed hit — a disclosed
                    // simplification of "applied exactly as TILT is today": TILT's own algorithm
                    // redistributes hits generated fresh from (pulses, steps) and has no defined meaning
                    // applied to an arbitrary externally-given (borrowed) pattern.
                    if listenFeel != 0 { for i in 0..<n where euclidBuf[i] { euclidMicro[i] = max(-0.5, min(0.5, listenFeel * 0.5)) } }
                    listenRhythmSourceRateBeats = sourceLine.rate?.beats ?? p.euclidRateBeats
                } else {
                    n = max(2, min(16, nIn))
                    let k = p.euclidPulsesFromPool ? srcCount : max(0, min(n, kIn))   // POOL: K = held-note count
                    // HAND-EDITED PATTERN (6-sliders ferry, Paul 2026-10-12): a non-nil `customHits` REPLACES
                    // pure generation entirely — it's the already-resolved hit pattern a HITS-slider rebuild
                    // produced (`euclidRebuildPattern`, Derivations.swift), so TILT has nothing left to bias
                    // (the UI disables it, and this is the engine-side half of that: tilt is simply never
                    // consulted once a custom pattern is in play). OFFSET (rotation) still applies — it's a
                    // position-shift on top of WHATEVER the base shape is, pure or edited, same as always.
                    if let custom = customHits, !custom.isEmpty {
                        for i in 0..<n { euclidBuf[i] = i < custom.count ? custom[i] : false }
                    } else {
                        // TILT BEFORE ROTATION (Paul 2026-10-11: "the offset makes tilt look indecipherable...
                        // maybe this could adjust to offset" — see `euclidTiltPattern`'s own doc comment for the
                        // full reasoning). Build the pattern unrotated, bias it early/middle/late while its own
                        // step 0 still means "the start of this pattern," THEN rotate the already-tilted result —
                        // so OFFSET slides the shape around the column without silently redefining what TILT's
                        // bias was relative to. Every downstream read of `euclidBuf` (the hit/rest test, the
                        // CYCLE/RANDOM ordinal walk, MISS's complement) still just picks up the final shape, zero
                        // other changes needed anywhere in this function.
                        euclidPatternInto(&euclidBuf, pulses: k, steps: n, rotation: 0)
                        if tilt != 0 {
                            if tiltFine { euclidTiltPatternFine(&euclidBuf, pulses: k, steps: n, tilt: tilt, micro: { i, f in self.euclidMicro[i] = f }) }   // RHYTHM POLISH: unrounded — the cell + the fraction of the step
                            else { euclidTiltPattern(&euclidBuf, pulses: k, steps: n, tilt: tilt) }
                        }
                    }
                    euclidRotateBuffer(&euclidBuf, steps: n, rotation: rotate)
                    euclidRotateMicro(&euclidMicro, steps: n, rotation: rotate)
                    // MISS = PATTERN INVERT (Paul 2026-10-10 ferry §2.2: "after HITS, TILT and OFFSET have produced
                    // the pattern") — SUPERSEDES the old dual-voice hit/miss split entire. Flipping `euclidBuf` here,
                    // once, before `cycleHits`/`isHitAt` below are ever read, makes every downstream hit-counting
                    // consumer in this function — cycleHits/effHits/hitsUpTo/ord/the riff walk/the TIE lookahead —
                    // automatically treat the inverted (now-sounding) steps as "hits," with no separate MISS branch
                    // needed anywhere else. `euclidCycleLen` (LOCK's own pattern-cycle length) is a function of `n`/
                    // `dir` alone, untouched by inverting the buffer's contents, matching ferry §2.3's "LOCK's
                    // 'pattern cycle' is unchanged."
                    if patternMiss { for i in 0..<n { euclidBuf[i].toggle(); euclidMicro[i] = 0 } }   // FLIP: the flipped hits sit on step starts
                }
                // LISTEN REBUILT §3.4: `euclidBuf` for a COPY/FILL lane is ALREADY in its own final tick
                // order (DIRECTION/listenDirection baked in by `euclideousListenBorrowedIndex` above) — the
                // lane's own `direction` (a RHYTHM-tab control, paused while borrowing, §7) must NOT be
                // applied a SECOND time by `cycleLen`/`isHitAt` below, or a lane that happened to have a
                // non-FWD `direction` stored from before it started borrowing would silently double-mirror.
                let dir = copyOrFillValid ? EuclidDir.fwd : dir
                // RATE×ladder (Paul 2026-08-27): GRID = the fixed step grain (density lives here + K/N); SPAN re-syncs the
                // pattern every N columns (FREE = 0 = free-run). Rate and loop decoupled — an odd N against an aligning
                // span drifts then snaps back. (Was the WIDTH model `sub = spanWidth/n`, where SPAN just scaled the speed.)
                // EUCLIDEOUS (Paul 2026-10-05): `rate` is now a PASSED-IN parameter (the caller resolves
                // L.rate?.beats ?? p.euclidRateBeats) instead of this closure directly capturing the machine-wide
                // field — lets each of Euclideous's 4 lines run its own rate; every existing non-Euclideous call
                // resolves to the exact same machine-wide value as before, byte-identical.
                // LISTEN REBUILT §3.3 (SPEED): the follower's own step length is the SOURCE's own ÷ 2^SPEED,
                // directly (`listenSpeed` IS the exponent — no sign inversion to remember, unlike the old
                // FOLLOW's `listenFollowRatio`).
                // DRUM GRID §3.3: RATE (X) scales a DRUM lane's step length by 1/mult (×¼…×4) — the lane's whole step clock, so the walk / gate / TIE / the hit schedule all follow and it multiplies with FILL (which divides `sub` again by its own multiplier). Step index stays the pure `floor(beat·mult/sub)`, so returning to ×1 rejoins the ×1 grid with no drift. mult 1 (neutral / non-drum) ⇒ byte-identical.
                let drumRateMult = euclideousKit.kitOn(lineIndex) ? euclideousDrumRateApplied[lineIndex] : 1   // §3.3: the BEAT-QUANTIZED applied multiplier (adopted at a host beat above), not the raw pad value
                let sub = (copyOrFillValid ? listenRhythmSourceRateBeats / pow(2.0, Double(listenSpeed)) : rate) / max(0.0001, drumRateMult)
                // RESET SPAN (Paul 2026-10-08, §2.2): Euclideous's own GLOBAL reset-span control — resolved
                // directly from `doc.euclideousResetSpanBarsResolved` into `p.euclideousResetSpanBars` (gated
                // to Euclideous's own row in SnapshotBuilder, 0 for every other `.euclid` cell) — OVERRIDES the
                // regular machine-wide `euclidSpanN` ladder when set, rather than composing with it: Euclideous
                // never exposes `euclidSpanN` on its own page, so the two can never both be meaningfully set at
                // once for the same line. `cyc` (this render's own "one bar" beat-length, already computed
                // above) is multiplied directly by the literal bar count — not routed through `spanLadderBeats`'s
                // own ladder, which tops out at 8 bars (its n=64 case) and has no slot for 16.
                // RESTARTS (history: the 2026-10-14 per-lane RESET in sequencer steps, its 2026-10-15 8-bit mask, and the 2026-10-14 "sequencer
                // step length" fix — a restart interval measured in the host's REAL bars (`beatsPerBar`), never the grid's `cyc`). All of that is now
                // the lane's two 16-cell restart masks below; a pre-feature document's old reset migrates into them at use, against the same real
                // bar (`euclideousLaneGridResolved`), so the bars-vs-grid-cycle bug cannot return through the migration.
                // LANES GRID (2026-10-18 ferry): the lane's mute grid and its two restart masks, resolved from the lane's own fields (or, for a
                // pre-feature document, migrated from the old sequencer + reset — `euclideousLaneGridResolved`) against THIS lane's own step
                // length and lap. `cycleLen` is the Router's lap in ticks; the units are integer multiples of the lane's tick.
                let cycleLen = euclidCycleLen(dir, n: n)
                // CHORD CANON (2026-10-31): a lane with a DELAY and/or a SLIP reads the CHORDS layer through `refreshCanonStack` (below); every other lane — and every lane when CHORDS is off, where there is nothing to
                // shift — keeps the shared pool and the live refresh, byte-identical to before. A unit is THIS lane's own: its step (`sub`), its lap (`cycleLen × sub`, the same lap the restart chains count), the host bar.
                var canonLane = false, canonDelayBeats = 0.0
                var laneMask = euclideousPoolSrcAll   // POOL ferry SOURCES: which of the four sources feed THIS lane (all four ⇒ the default path, untouched)
                var laneMode = euPlan.midiModeR       // INPUTS + HARMONY §1.1: this lane's MIDI IN mode (its own field, else the plan's)
                if isEuclideousRow, lineIndex < linesView.count {
                    laneMask = linesView[lineIndex].poolSrcMaskResolved      // (CHEAP READS: a lane's fields are read in place; a `let` of the lane would copy all of it, every window)
                    laneMode = euclideousLaneMidiMode(linesView[lineIndex].midiMode, planMode: euPlan.midiModeR)
                    let dl = linesView[lineIndex].chordDelayResolved
                    if dl > 0 {
                        canonLane = true
                        canonDelayBeats = euclideousCanonDelayBeats(delay: dl, unit: p.canonUnit, stepBeats: sub, lapBeats: Double(cycleLen) * sub, barBeats: beatsPerBar)
                    }
                }
                let lanePlan = euclideousLaneSourcePlan(euPlan, mask: laneMask, mode: laneMode)   // the page plan with this lane's chips ANDed in and this lane's mode written in (the page plan itself when the lane is default)
                let laneKey = euclideousLaneKey(mask: laneMask, mode: laneMode)                    // the shared buffer's cache key
                let laneIsDefault = laneMask == euclideousPoolSrcAll && laneMode == euPlan.midiModeR
                // KIT SOURCE (2026-11-23, §2.1): a KIT lane's pool is EXACTLY its 8 kit notes (stored order) — the stacked build / CANON / sources are skipped for it.
                let kitLane = isEuclideousRow && lineIndex >= 0 && lineIndex < 4 && euclideousKit.kitOn(lineIndex)
                // KIT SOURCE §2.2: NO pitch change reaches a kit note — force every octave to 0 (riff / notes / ALT, below) and ANSWER PITCH to OWN. TRANS/INVERT/FILL-RANKS stay (they choose a rank, §2.2). These shadow the params for the rest of the lane (neither is used above here).
                let riffOctave = kitLane ? 0 : riffOctave
                let octave = kitLane ? 0 : octave
                let listenPitch = kitLane ? .own : listenPitch
                // RHYTHM POLISH (2026-10-22): a lane with a fractional OFFSET and/or a fine TILT is read in TICK space — `euclideousHitLayoutInto` turns the buffer-space cells + in-step positions into the cell each hit
                // STARTS in (direction mirrored, wrapped round the lap) and its delay in that cell; every reader below then sees `eN` / `eDir` = (the lap's tick count, FWD) over those cells. A lane with neither keeps
                // (`n`, `dir`) over the buffer — the exact path it always ran.
                var timingActive = offsetFractionTotal > 0
                if !timingActive { for i in 0..<n where euclidMicro[i] != 0 { timingActive = true; break } }
                var eN = n, eDir = dir
                var hitTiming = EuclideousHitTiming.none
                if timingActive {
                    euclideousHitLayoutInto(cells: euclidBuf, micro: euclidMicro, fraction: offsetFractionTotal, n: n, dir: dir, outCells: &euclidTickCells, outDelay: &euclidTickDelay)
                    for i in 0..<cycleLen { euclidBuf[i] = euclidTickCells[i] }
                    eN = cycleLen; eDir = .fwd
                    hitTiming = EuclideousHitTiming(delay: euclidTickDelay)
                }
                var chains = EuclideousLaneRestartChains.off
                var muteCells: UInt16 = 0xFFFF
                var muteUnitBeats = 0.0
                // RESTART CHAINS: row-AGNOSTIC, like the `riffLock` field it replaces ("the mechanism itself...
                // is row-agnostic in the model") — resolved for ANY row with a real `EuclidLine`, not gated
                // behind `isEuclideousRow` the way the LANES-GRID-specific mute/grid block below still is.
                // RENDER-THREAD SAFETY (invariant 3: no allocation on the render path): `migrateRestartChains`
                // itself allocates (it walks and fits an arbitrary-length mark list) and is NOT safe to call
                // here. Migration instead happens on the MAIN thread (`AudioUnitViewController`'s resync
                // loop, where host beat-position context is ALSO available) and is pinned into the real
                // fields immediately on load — not deferred until an edit — specifically so the render
                // thread never needs to migrate anything itself: by the time real audio renders, a
                // pre-feature lane has normally already been pinned. `line.usesRestartChains == false`
                // here is therefore only the brief window before that first resync tick lands (or a
                // document built directly in a test, bypassing the AVC entirely) — FREE is a safe,
                // allocation-free default for that window, not a silent, permanent behaviour change.
                // LISTEN REBUILT fix (§3.5): "The follower's own RHYTHM RESTART and MELODY RESTART are not
                // read while COPY or FILL is on" (a leftover/independently-set chain must not shift its
                // phase) — AND "the follower restarts with every source restart" (×1/×2/×4) / "every 2nd or
                // 4th source restart" (×½/×¼). Both land from the SAME substitution: a borrowing lane reads
                // the SOURCE's own chain fields instead of its own, with `lapBeats` built from the
                // FOLLOWER's own (already SPEED-scaled) `cycleLen`/`sub` — so the chain's bar-based restart
                // schedule is unchanged (still the source's real restart moments) while how many of the
                // follower's own laps fit between them scales with SPEED exactly as §3.5 describes.
                // (Confirmed necessary, not just "safe to skip": `testShadowFollowsARhythmChainThatCutsThePassShort`
                // regressed when this first tried plain `.off` — a COPY+SHADOW lane needs the source's real,
                // chain-cut-short timing to sample the source's strikes at the right moments.)
                if lineIndex < linesView.count {
                    chains = euclideousLaneRestartChains(line: linesView[copyOrFillValid ? listenSource : lineIndex], lane: copyOrFillValid ? listenSource : lineIndex, barBeats: beatsPerBar, lapBeats: Double(cycleLen) * sub)   // RESTART UNITS: the one resolver (`.off` until pinned)
                    // RESTART UNITS: the lane's simulated schedule — only for a lane the closed forms cannot express (see `euclideousAttachedSchedule`: also not an ANSWER-engaged lane, whose effective line flips at runtime, and only when the schedule was
                    // simulated with the host's bar), and not for a lane whose component holds a lane a lock snap has substituted the line of (`lockPerturbedMask`). Otherwise the closed forms (above) answer, as they always did.
                    if isEuclideousRow {
                        let set = sceneSchedule(p)
                        chains.schedule = euclideousAttachedSchedule(set, lane: lineIndex, barBeats: beatsPerBar, perturbed: lockPerturbedMask)
                        if sceneStartNow > 0, let o = set?.sceneOrigin(lane: lineIndex) { chains.barBeats = beatsPerBar; chains.lapBeats = Double(cycleLen) * sub; chains.startBeat = o.beat; chains.startTick = o.tick }   // SCENES §2.6: the closed forms count from it too
                    }
                }
                // FILL ferry (2026-11-13): the lane's fill plan — its fill fields + the rhythm origin at this window's musical start + the step length + the host bar length. Not a fill lane ⇒ nil ⇒ `iterateTicks` and the phase calls below are byte-identical.
                var fillPlan: EuclideousFillPlan? = nil
                if isEuclideousRow, sub > 0, lineIndex < linesView.count, linesView[lineIndex].fillRuns(isDrum: kitLane) {   // FILL · DRUMS §1.4: a DRUM lane arms on `fillRuns(isDrum:true)` — HITS/≥2 drums/non-RUN order count even when melodically neutral; MELODIC `fillRuns(false) == usesFill` ⇒ byte-identical.
                    let originBeat = chains.hasRhythmRestarts ? chains.rhythmOriginBeat(musicalOf(beatPos, stepBeats: S, a: a)) : 0
                    fillPlan = EuclideousFillPlan(line: linesView[lineIndex], lane: lineIndex, originBeat: originBeat, beatsPerBar: beatsPerBar, sub: sub, isDrum: kitLane)
                }
                // ALT ferry (2026-11-14): the lane's alt config, read once. Not an alt lane (no pill on) ⇒ `altUses` false ⇒ the hit body skips the whole alt branch ⇒ byte-identical (§3.7). The per-hit alt STATE is derived in the body from the counts.
                let altUses = isEuclideousRow && lineIndex >= 0 && lineIndex < 4 && lineIndex < linesView.count && linesView[lineIndex].usesAlt
                let altUnitRes: EuclideousAltUnit, altMainRes: Int, altAltRes: Int
                let altRiffPart: EuclideousAltPart, altNotesPart: EuclideousAltPart
                if altUses {
                    let al = linesView[lineIndex]
                    altUnitRes = al.altUnitResolved; altMainRes = al.altMainCountResolved; altAltRes = al.altAltCountResolved
                    altRiffPart = al.altPart(notes: false); altNotesPart = al.altPart(notes: true)
                } else { altUnitRes = .hit; altMainRes = 3; altAltRes = 1; altRiffPart = EuclideousAltPart(); altNotesPart = EuclideousAltPart() }
                if isEuclideousRow, lineIndex < linesView.count {
                    let passBeats = Double(cycleLen) * sub
                    let g = euclideousLaneGridResolved(line: linesView[lineIndex], lane: lineIndex, legacyOn: p.euclideousLanesSeqOn,
                                                       legacyRate: p.euclideousLanesSeqRate, legacyLen: p.euclideousLanesSeqLen,
                                                       legacyCells: p.euclideousLanesSeqCells, stepBeats: sub, passBeats: passBeats,
                                                       beatsPerBar: beatsPerBar)
                    muteCells = g.muteCells
                    muteUnitBeats = g.muteUnit.beats(stepBeats: sub, passBeats: passBeats)
                }
                // The pre-grid re-anchor (machine-wide bars span / bar ladder) applies only while a chain carries no restart mark.
                let ladderSpanBeats = p.euclideousResetSpanBars > 0 ? Double(p.euclideousResetSpanBars) * cyc
                    : (p.euclidSpanN > 0 ? spanLadderBeats(p.euclidSpanN, S: S, row: cyc) : 0)
                // `spanBeats` is also the LISTEN coincidence lookups' coarse re-anchor: one full restart cycle while a chain is in
                // force (the rhythm chain's own cycle, or the melody chain's when rhythm is FREE), else the ladder span — matching
                // the old grid's own "one full restart window" role, now sized from the chain instead of the 16-cell window.
                let spanBeats = chains.isActive
                    ? (!chains.rhythm.isFree ? Double(chains.rhythm.total) * chains.barBeats : Double(chains.melody.total) * chains.lapBeats)
                    : ladderSpanBeats
                // cycleLen (2n under PING-PONG, else n): looping the hit-count over the FULL cycle naturally
                // double-counts a ping-pong's repeated endpoints the same way the real read-sequence does — no
                // ×2 special-case needed (every buffer position 0..<n is visited exactly twice per 2n-tick lap).
                // factored once (Paul 2026-10-02, hit/miss split) — the SAME "is step s a hit" test the original
                // cycleHits/hitsUpTo loops already repeated inline; the new MISS path below needs a third copy,
                // so this is a pure de-duplication, not a behaviour change.
                func isHitAt(_ s: Int) -> Bool { euclidBuf[euclidReadIndex(s, n: eN, dir: eDir)] }
                var cycleHits = 0; for s in 0..<cycleLen where isHitAt(s) { cycleHits += 1 }
                let effHits = Int64(max(1, cycleHits))
                // the clock pre-pass stops here — it only wanted this lane's rhythm for the window (slot 0, or the before/after segments of a lock-split window), never to play it.
                if laneClockPass {
                    let split = tickFrom != -Double.infinity || tickBefore != Double.infinity
                    if split { laneClockSplit[lineIndex] = true; laneClockSplitBeat[lineIndex] = tickFrom != -Double.infinity ? tickFrom : tickBefore }
                    laneClocks[lineIndex * 2 + (tickFrom == -Double.infinity ? 0 : 1)].capture(cells: euclidBuf, delays: euclidTickDelay, timing: timingActive, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub,
                                                                                                    chains: chains, legacySpanBeats: ladderSpanBeats)
                    // RIFF SOURCE ferry (2026-11-22): capture this lane's riff clock too (one per lane, no split) so a reader can borrow its column. The riff walk values are runEuclidLine's own params, in scope here.
                    if lineIndex >= 0, lineIndex < 4 {
                        euclideousRiffClocks[lineIndex].capture(cells: euclidBuf, delays: euclidTickDelay, timing: timingActive, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, chains: chains, legacySpanBeats: ladderSpanBeats)
                        euclideousRiffClocks[lineIndex].captureRiff(dir: riffDir, length: riffLength, stride: riffStride, rotate: riffRotate, every: riffAdvanceEvery, columns: (isEuclideousRow && p.polyRiff.on) ? EuclideousPolyMetrics.columns : 8, seed: UInt64(bitPattern: Int64(riffDirSeed)), source: euclideousRiffSrc[lineIndex])
                    }
                    return
                }
                // DRUM GRID §3.4: REPEAT — while ON, a DRUM lane replays its LAST struck hit at the host-grid division (1/8·1/16·1/32), locked to the host grid, INDEPENDENT of the lane's own pattern (iterateTicks still runs below, its DRUM PRODUCE suppressed, so the walk/timeline advances and OFF resumes in place). Nothing struck since the transport start ⇒ silent; a solo-silenced or PLAY-DRUM-off lane repeats nothing. The division strike reuses `strikeChord` (output mute + flood + legato + the note-off refcount all apply); the velocity is the latched base scaled by the rank's role velocity at emit.
                if euclideousKit.kitOn(lineIndex), lineIndex < 4, euclideousKit.padRepeat(lineIndex) > 0, euclideousDrumRepeatNote[lineIndex] >= 0, riffOn,
                   euclideousLaneMayStrike(lane: lineIndex, soloMask: soloMaskNow(snapshot: p.soloMask), muteAudible: true, enabled: true, partMask: partSoloMaskNow(snapshot: p.partSoloMask)) {
                    let div = euclideousKit.padRepeat(lineIndex)
                    let rbus = FourfoldPorts.busMask(lane: lineIndex, part: .riff)
                    let saveLane = euclideousStrikeLane; euclideousStrikeLane = Int8(lineIndex); defer { euclideousStrikeLane = saveLane }
                    velWalkStepBeats = sub; velWalkHitOrd = drumRepeatHitOrd[lineIndex]; velWalkHitOrdRhythm = drumRepeatHitOrdRhythm[lineIndex]   // review: this lane's own step and last hit, not the previous lane's
                    var d = (mWinStart / div - 1e-9).rounded(.up) * div, guardN = 0
                    while d < mWinEnd - 1e-9, guardN < 4096 {
                        guardN += 1
                        // GATE TAB §2.5 (decision 6): a REPEAT strike lasts the shorter of the DRUM gate length and the time to the next strike, never under MIN NOTE (built: 90 % of the division)
                        let mode = partHasMode(lineIndex * 2)
                        let repLen = mode ? max(euclideousMinNoteBeats(ms: p.euclideousMinNoteMs, tempo: tempo), euclideousGateModeStrikeBeats(abs: euclideousGate.modeRaw[lineIndex * 2] == 1,   // GATE ABS | REL AND OFF: one strike of a run
                                                                                    value: euclideousGateModeValue(lane: lineIndex, second: false, beat: d, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid), tempo: tempo, whole: 0, start: 0, slot: div, last: false))
                            : max(euclideousMinNoteBeats(ms: p.euclideousMinNoteMs, tempo: tempo), min(div, euclideousGateLenBeats(lane: lineIndex, second: false, beat: d, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid)))
                        if partCanBeOff(lineIndex * 2), !(fillPlan.map { f in f.region(bar: Int((d / max(1e-6, beatsPerBar) + 1e-9).rounded(.down))).map { d >= $0.F - 1e-9 && d < $0.E - 1e-9 } ?? false } ?? false),
                           partOff(lane: lineIndex, second: false, beat: d, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, gateGrid: p.euclideousGateGrid, velocityGrid: p.euclideousVelocityGrid) {   // GATE ABS | REL AND OFF §2.8
                            endHoldsForOff(part: lineIndex * 2, lane: lineIndex, at: sampleOf(musical: d, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a), windowEnd: windowEnd, out: out)
                            publishPart(lineIndex * 2, off: true); d += div; continue
                        }
                        euclideousStrikeEndsOnNext = !mode
                        euclideousStrikeHitBeat = d   // STRIP OUTPUT: each pad-repeat strike is its own hit
                        strikeChord(tau: d, velScale: 1.0, gateBeats: repLen, octave: 0, explicitNote: euclideousDrumRepeatNote[lineIndex],
                                    rank: euclideousDrumRepeatRank[lineIndex], explicitVel: euclideousDrumRepeatVel[lineIndex], busOverride: rbus)
                        d += div
                    }
                }
                iterateTicks(row: r, effColumn: effColumn, sub: sub, gateFraction: 0.9,
                             beatPos: beatPos, windowBeats: windowBeats, windowStart: windowStart,
                             beatsPerSample: beatsPerSample, S: S, a: a, columns: max(1, Int((cyc / S).rounded())),
                             lineIndex: lineIndex, tickFrom: tickFrom, tickBefore: tickBefore,
                             strikeDelaySteps: { t in
                                 // RHYTHM POLISH: the hit read at tick `t` sounds this many steps into its cell (0 for a lane with no timing, or a tick that isn't a hit)
                                 guard timingActive else { return 0 }
                                 let ph = euclideousLaneChainPhase(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: t, chains: chains, legacySpanBeats: ladderSpanBeats)
                                 return ph.rawIsHit ? euclidTickDelay[ph.raw] : 0
                             }, lateHits: timingActive,
                             rhythmAt: { b in chains.hasRhythmRestarts ? (chains.rhythmOriginBeat(b), chains.nextRhythmRestart(after: b) ?? .infinity) : (0, .infinity) },
                             fill: fillPlan) { tick, mTickBeat, _, _ in
                    // DRUM SWAP AMENDMENT 1 (§2.1) / DRUM COUNT (§2.4): the second drum sounds at THIS tick (the TARGET) — `layerSwapNote` = LAYER (add alongside), `hitSwapWholeNote` = SWAP (the whole hit is the second drum). Set in the DRUM COUNT block below from the BACKWARD lookup (was the source-tick swap test).
                    var layerSwapNote: Int? = nil
                    var hitSwapWholeNote: Int? = nil   // DRUM SWAP VISUAL §1: a SWAP target — marks every note of the hit as the second drum's
                    // DRUM COUNT (ferry 2026-12-02) per-tick scratch (locals — reset each tick, no cross-tick leak): the source-side SWAP main-suppression (d>0), whether the target's source was a REST (MISSES ⇒ GHOST), the second-drum pitch slot, and the SOURCE's next-hit gap for the amd-2 demote.
                    var swapSuppressMainSrc = false, secondDrumIsRest = false
                    var secondDrumPitchIdx = -1
                    var secondDrumSlot = -1   // DRUM HOLD AND KIT TRIM §2.1: the kit slot (0…7) the second drum's note was read from — its trim
                    var secondDrumKitRank: UInt8 = 0   // KIT GRID PLAY §5.1: set only where the pass entry's note is struck (the normal second drum, no ALT NOTE)
                    var secondDrumSourceGap = 0.0
                    var pitchChanceSilent: UInt16 = 0   // DRUM GRID AMD 2 §7: bit j set ⇒ pitch j failed its drum/second CHANCE roll — its wire note-on/off is skipped (the counters + ECHO still saw it). Per-tick scratch; 0 ⇒ byte-identical.
                    if kitLane {
                        fillKitPool(lineIndex)   // KIT SOURCE §2.1: the pool is the 8 kit notes; no CANON / sources / stacked build
                        // DRUM COUNT (ferry 2026-12-02): the second-drum decision moved BELOW the per-tick phase (it needs `ph`/`isHit`/`cy`), to the DRUM COUNT block after `isHit`.
                    }
                    else if canonLane { refreshCanonStack(beat: mTickBeat, delayBeats: canonDelayBeats, lane: lineIndex, plan: lanePlan, mask: laneKey) }   // CHORD CANON: this lane's own pool, `d` beats back
                    else if !laneIsDefault { refreshLaneStack(plan: lanePlan, mask: laneKey, atBeat: mTickBeat) }   // INPUTS: this lane's own chips and mode
                    else {
                        if chordPoolStep == euclideousCanonDirtyKey { mergeStack(atBeat: mTickBeat + 1e-9) }   // a delayed lane left its own pool in the shared buffer: put the live one back before this lane reads it
                        refreshStack(atBeat: mTickBeat)   // SOURCES STACK: re-merge if the CHORDS column changed at THIS tick's beat (chord-contributing docs only)
                    }
                    // POOL NOW (ANSWER ferry §10.3): the pool THIS lane is choosing from at this hit — after CANON and FREEZE, the per-lane pool every part of the lane reads. Fixed-size copy (≤ 16 ascending notes + the true count).
                    if isEuclideousRow, lineIndex >= 0, lineIndex < 4, lineIndex < linesView.count { writeLanePoolStatus(lane: lineIndex, line: linesView[lineIndex]) }
                    // SPAN RE-ANCHOR: FREE (spanBeats 0) = the global grid; else re-sync to step 0 every N cols. Pure/
                    // replay-exact. Kept as exact Int64 arithmetic, not routed through the continuous `euclidPhase`
                    // used by the GridUI comet-bar — a discrete hit/rest decision needs exact integer ticks, a
                    // comet's visual position tolerates float imprecision invisibly; the two shouldn't share a code
                    // path just because they share a CONCEPT (the same rate/span/anchor reading).
                    // PER-LANE RESET is LEN-RELATIVE (2026-10-14 ferry §5, fixed by a self-audit against the
                    // ferry's own text; generalised to an arbitrary mask by the 2026-10-15 ferry): re-anchors
                    // against the LANES sequencer's own lap boundary (`euclideousMaskedResetOrigin`), not a
                    // plain `columnStart` from absolute beat 0 — the two formulas only coincidentally agreed
                    // at the default LEN=8 every-N presets (every one of 1/2/4/8 divides it evenly); any other
                    // LEN, or any hand-placed mask, would silently diverge from the on-screen restart marks.
                    // RESTART CHAINS (2026-10-19): where this tick sits in the pattern — the tick count since the RHYTHM origin — comes from the
                    // one chain-era per-tick core (`euclideousLaneChainPhase`), the same call the next-hit gap, the TIE lookahead, the roll and
                    // the walk-tag mirror make. A tick is `tick × sub` beats; `mTickBeat` below is that same value.
                    let ph = euclideousLaneChainPhase(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick,
                                                      chains: chains, legacySpanBeats: ladderSpanBeats, hostBeat: fillPlan != nil ? mTickBeat : nil)
                    if kitLane {   // RESETS IN DRUM MODE D2: this DRUM lane's walk-row origins, set before any walk of this tick is read (the schedule counts in host beats, as `ph` does)
                        let ob = fillPlan != nil ? mTickBeat : Double(tick) * sub
                        walkOriginRhythmBeat[lineIndex] = euclideousDrumWalkRowOrigin(chains: chains, beat: ob, kitRow: false)
                        walkOriginKitBeat[lineIndex] = euclideousDrumWalkRowOrigin(chains: chains, beat: ob, kitRow: true)
                    }
                    let localT = ph.localT
                    let raw = ph.raw
                    // FILL §2.3 HITS: in a region, ALL makes every step a hit, FLIP strikes the rests; KEEP (0, and every non-fill tick) is the lane's own pattern ⇒ byte-identical. §2.6 LAND part b: a LAND rejoin step strikes even on a rest (the walk's current note — no ordinal advance).
                    let rawIsHit = euclideousFillHitsNow == 1 ? true : (euclideousFillHitsNow == 2 ? !ph.rawIsHit : (euclideousFillForceHitNow ? true : ph.rawIsHit))
                    let cy = (localT - Int64(raw)) / Int64(cycleLen)   // floored cycle since the rhythm origin (localT = cy·cycleLen + raw) — the MISS ordinal below reads it, and LISTEN REBUILT's ECHO cycle-roll (§4.2)
                    // LISTEN REBUILT (§3): COPY/FILL already REPLACED `euclidBuf` itself with the borrowed
                    // pattern above — there is no separate per-tick filter any more (unlike the old WITH/
                    // GAPS, which filtered THIS lane's own rhythm against a coincidence test).
                    // §3.6 fix: "before the first DELAY steps of a transport run have passed, it plays
                    // nothing" — a TRUE rest (not a muted-but-still-counted hit, confirmed by §11.8's own
                    // worked example: ECHO's hit rank j must start at 0 on the first tick that actually
                    // sounds, not on the grace-period ticks), so this folds into `isHit` itself, upstream
                    // of the riff walk / ECHO's `euclideousEchoFollowerJ` counter / everything else that
                    // reads "was this tick a hit."
                    let withinDelayGrace = copyOrFillValid && listenDelay > 0
                        && (mTickBeat - euclideousListenTransportStartBeat) < Double(listenDelay) * sub - 1e-9
                    let isHit = rawIsHit && !withinDelayGrace
                    // DRUM COUNT (ferry 2026-12-02, §2.2–2.4): the second drum is decided BACKWARD at the TARGET tick — the source step is `tick − swapDelay`. If that source was picked (a HIT with its hit-count lit / a REST with its miss-count lit / a pass's FIRST/LAST hit of a lit pass), the second drum sounds HERE, delayed `swapDelay` of the lane's steps. The `srcTick >= ph.originTickO` guard is §2.8 (no RESETS rhythm restart between the source and now) + the pre-start grace, both free. Default (HITS / FIRST / DELAY 0): `srcTick == tick`, the source test == today's `euclideousSwapActive(hitsBefore)`, `swapSuppressMainSrc` false ⇒ byte-identical. Transport stopped ⇒ this tick never runs (§2.9).
                    if kitLane, euclideousKit.swapActiveLane(lineIndex), euclideousKit.drumPoolLitOf(lineIndex).contains(true) {   // DRUM POOL (2026-12-06): an EMPTY pool (every STACK rank cleared) ⇒ the pool-driven second drum does not exist — skip the whole swap/layer decision so the main is never suppressed for a drum that won't sound
                        let d = euclideousKit.swapDelay(lineIndex)
                        let cnt = euclideousKit.swapCountOf(lineIndex), pk = euclideousKit.swapPasses(lineIndex)   // DRUM COUNT AMENDMENT 1: the combinable FIRST/MID/LAST picks
                        let mr = euclideousKit.swapMisses(lineIndex)   // DRUM COUNT AMENDMENT 2: the combinable MISSES region picks — INNER · OUTER
                        let sMask = euclideousKit.swapMask[lineIndex], sOf = euclideousKit.swapOf[lineIndex]
                        let layer = euclideousKit.swapLayer[lineIndex]
                        let srcTick = tick - Int64(d)
                        let src = euclideousSwapSourcePicked(sourceTick: srcTick, count: cnt, first: pk.first, mid: pk.mid, last: pk.last, missInner: mr.inner, missOuter: mr.outer, mask: sMask, of: sOf, buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
                        if src.picked, srcTick >= ph.originTickO {
                            // DRUM POOL (ferry 2026-12-05 §2.2/§2.3): the note is ORDER's pick over the lit ranks at the closed-form stack step s
                            // (the count of fired second-drum targets since the rhythm origin), NOT swapNote. One lit rank ⇒ that rank's note every time.
                            // RESETS IN DRUM MODE §A (rev 2, Paul 2026-12-11): s counts from the KIT origin (the second chain; 0 when it never restarts) ACROSS
                            // rhythm restarts — RHYTHM restarts the pattern and the pick rule, not the phrase (WITH RHYTHM welds them). The MUTE roll reads the same function.
                            let s = euclideousDrumKitStep(srcTick: srcTick, kitOrigin: ph.originTickM,
                                                          shape: EuclideousDrumPickShape(count: cnt, first: pk.first, mid: pk.mid, last: pk.last, missInner: mr.inner, missOuter: mr.outer, mask: sMask, of: sOf),
                                                          buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
                            let picked = euclideousDrumStackNoteRanked(lit: euclideousKit.drumPoolLitOf(lineIndex), pool: euclideousKit.drumPoolOf(lineIndex),
                                                                 orderChain: notesOrderChain, shiftStart: notesShiftStart, driftOn: notesDriftOn, driftStep: notesDriftStep,
                                                                 lane: lineIndex, step: s, memo: rowsMemoFor(lineIndex))   // KIT GRID PLAY §1.1: no roles on a DRUM lane — every lit kit rank is ONE entry per pass (a drum lit twice plays twice)
                            let sn = Int(picked.note); secondDrumSlot = picked.slot
                            if layer { layerSwapNote = sn } else { hitSwapWholeNote = sn }   // the second drum sounds at THIS target tick
                            secondDrumIsRest = src.isRest
                            secondDrumSourceGap = euclideousNextChainHitGapBeats(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: srcTick, cap: cycleLen * 4, chains: chains, legacySpanBeats: ladderSpanBeats)   // §2.6: the amd-2 demote reads the SOURCE's next-hit (= nextHitGapBeats when d == 0)
                        }
                        // §2.4 source-side SWAP suppression (d > 0): this HIT is itself a picked SWAP source whose second drum moved away, so the main drops out here.
                        if !layer, d > 0, isHit {
                            let selfSrc = euclideousSwapSourcePicked(sourceTick: tick, count: cnt, first: pk.first, mid: pk.mid, last: pk.last, missInner: mr.inner, missOuter: mr.outer, mask: sMask, of: sOf, buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
                            swapSuppressMainSrc = selfSrc.picked && !selfSrc.isRest
                        }
                    }
                    // NOTE VIEW (Paul 2026-10-10 ferry) — two small helpers shared by all 4 push sites below.
                    // `finalPitch` replicates (not reuses — `strikeChord`'s `strikeOne` is a widely-shared
                    // closure, not Euclideous-specific, so threading a side-channel through it would be the
                    // wrong place for this) the exact `rawNote + transpose + 12*octave` arithmetic + the
                    // 0...127 guard `strikeOne` applies — so a note that would be silently DROPPED there is
                    // never pushed for display either (§5.3: "must match what is actually sent"). `nvTiming`
                    // converts a tick's MUSICAL beat + a real-beat-domain gate length into the REAL onset the
                    // UI's continuous `EuclidLiveClock`-style extrapolation runs on — via `realOf` on both the
                    // onset AND the (onset+gate) endpoint separately, since swing warp is piecewise-linear,
                    // not affine, across a swing-pair boundary (so the duration can't just be passed through
                    // unconverted).
                    func finalPitch(_ raw: Int, oct: Int) -> UInt8? {
                        let v = raw + transpose + 12 * oct
                        return (v >= 0 && v <= 127) ? UInt8(v) : nil
                    }
                    // `tbm` (the SAME formula `strikeChord` computes internally, Router.swift ~3896) is the
                    // actually-resolved bus mask after MUTE MATRIX/DEST/CHOP/MAIN OUT — `strikeChord` still
                    // runs `storeArtic` when this is 0, but SKIPS `emitArtic` entirely, i.e. nothing is
                    // actually sent. Computed ONCE per tick (not per push site) and reused to gate every
                    // push below — without this, a muted/un-routed lane would still show a note in the box
                    // that was never really heard, a direct violation of §5.3. Safe to call a second time:
                    // `strikeChord` already calls this identically once per note it strikes within the SAME
                    // tick (same `m: mTickBeat`), so this isn't a new category of cost.
                    //
                    // `isEuclideousRow` (already in scope, computed once per cell above) is EQUALLY load-
                    // bearing here, caught before any test was written, not after: `runEuclidLine` is the
                    // SAME shared function every ordinary, non-Euclideous `.euclid` cell anywhere else in
                    // the 8×8 grid calls too (confirmed — `linesView` is always populated, even for a
                    // plain single-EUCLID cell, so `lineIndex` 0...3 is NOT unique to Euclideous's own 4
                    // lanes). Without this guard, an ordinary EUCLID processor on any other row would also
                    // write into this SAME 4-slot queue, corrupting Euclideous's own NOTE VIEW with
                    // whichever unrelated cell happened to strike most recently.
                    // ferry: a hit produces a NOTE VIEW event (UI flare telemetry) if EITHER layer would leave anywhere — the union of the lane's two ports.
                    let nvSent = isEuclideousRow && chopMask(cell, m: mTickBeat, S: S, base: riffBus | notesBus) != 0
                    func nvTiming(_ gateBeatsReal: Double) -> (onset: Double, duration: Double) {
                        let onsetReal = realOf(mTickBeat, stepBeats: S, a: a)
                        let offReal = realOf(mTickBeat + gateBeatsReal, stepBeats: S, a: a)
                        return (onsetReal, offReal - onsetReal)
                    }
                    // GATE FOLLOWS THE RHYTHM (2026-10-13 ferry) — computed once per tick, Euclideous-only
                    // (§3: the legacy non-Euclideous `useRiff`/plain-NOTE-mode forks below keep the OLD
                    // `min(sub * gate, S * 0.95)` formula untouched). `nextHitGapBeats` is the gap to the
                    // lane's own NEXT REAL pattern hit (§1.2: "after RHYTHM INV and hand edits, at the
                    // lane's rate... wrapping across the end of the cycle... include a reset if one falls
                    // before it") — mask-oblivious by construction (§1.3), bounded at the SAME cap
                    // `riffTieExtensionBeats` already uses so the two forward-scans this combines with
                    // (`nextHitGapBeats + tieExt`) share one consistent bound. `overlapBeats10ms`/
                    // `minGateBeats5ms` convert the ferry's literal 10ms/5ms into beats via the live tempo
                    // (closure-captured from `emitGeneratorRow`'s own new `tempo` parameter).
                    let nextHitGapBeats = isEuclideousRow
                        ? euclideousNextChainHitGapBeats(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick, cap: cycleLen * 4,
                                                          chains: chains, legacySpanBeats: ladderSpanBeats, timing: hitTiming)
                        : sub
                    let overlapBeats10ms = 0.010 * (tempo / 60.0)
                    // GATE TAB §2.5: on the Euclideous row the floor is MIN NOTE (ms, settings page; default 10) — every site below that read the 5 ms floor now reads it.
                    let minGateBeats5ms = isEuclideousRow ? euclideousMinNoteBeats(ms: p.euclideousMinNoteMs, tempo: tempo) : 0.005 * (tempo / 60.0)
                    // §3.1, literal: "length = the gap UP TO the tied hit, plus GATE × the FOLLOWING gap."
                    // Only the TIE's own extension scales with GATE — the gap up to the tied hit itself
                    // (already counted once in `nextHitGapBeats`) is always full/unscaled, since the note
                    // hasn't reached a real gate decision yet at that point. Caught by writing the
                    // acceptance test for this exact case, not assumed: the naive `gate * nextHitGapBeats +
                    // tieExt` (scaling BOTH segments together) would wrongly shrink the first segment too.
                    // MIX TAB (2026-10-18): per PITCH — each sounding pitch's length reads ITS OWN gate `g` (the riff pitch the lane's GATE, lit
                    // notes/TOP/TOP2 the notes gate), through the one pure `euclideousPitchGateBeats`; the 5 ms floor is unchanged.
                    // FILL ferry (2026-11-13): inside a region the step length is sub/m, so the gap (lane beats) and the TIE extension become HOST beats by ×(subAtHit/sub) = ×1/m — the gate + ratchet spacing then halve under ×2 (§2.4). 1.0 off a fill ⇒ byte-identical. `euclideousFillStepScaleNow` is set per slot by iterateTicks (1 on the non-fill path).
                    let rateStepScale = euclideousFillStepScaleNow
                    let subAtHit = sub * rateStepScale   // FILL: the step length AT this hit in host beats (= sub/m in a region) — the ratchet spacing + cap read it (§2.4)
                    func gateBeatsWithTie(_ g: Double, _ tieExt: Double) -> Double {
                        euclideousPitchGateBeats(gate: g, nextHitGapBeats: nextHitGapBeats * rateStepScale, tieExt: tieExt * rateStepScale, minGateBeats: minGateBeats5ms) * euclideousFillGateScaleNow   // FILL §2.6 LAND: ×2 on a rejoin step (1 otherwise ⇒ byte-identical)
                    }
                    // LANES GRID §2.1/§2.2: the lane's MUTE is resolved PER HIT, at the hit's own beat — a hit on the first tick of a new cell takes
                    // the NEW cell's state (the old once-per-render-window decision took the previous step's). A muted hit still advances the walk
                    // (the existing "mute but keep walking" rule below), so muting never shifts the melody or the rhythm.
                    // LANE SOLO (ferry 2026-10-21, §5.2): a lane the solo mask silences goes through this SAME early return — it keeps walking (pattern, riff position, restarts, passes, DYNAMICS), nothing emits, the
                    // pulse feed sees no strike. `euclideousLaneMayStrike` is the one decision (the lane is already known to be enabled here); mask 0 — and every non-Euclideous row — is exactly the old test.
                    let lanesSeqMuted = !euclideousLaneMayStrike(lane: lineIndex, soloMask: isEuclideousRow ? soloMaskNow(snapshot: p.soloMask) : 0,
                                                                 muteAudible: euclideousLaneAudible(beat: mTickBeat, cells16: muteCells, unitBeats: muteUnitBeats), enabled: true,
                                                                 partMask: isEuclideousRow ? partSoloMaskNow(snapshot: p.partSoloMask) : 0)   // PER-PART SOLO: the lane is silent only when NEITHER part may sound
                    // DRUM COUNT (ferry 2026-12-02, §2.3): a second drum targeted at THIS tick sounds even when the tick is a REST (a MISSES source, or a delayed hit landing on a rest), so the per-hit block must run for it too. `secondActive` is drum-only (set in the DRUM COUNT block above) ⇒ a melodic lane's gate is `isHit` exactly ⇒ byte-identical. The MAIN drum inside stays `isHit`-only (the DRUM PRODUCE block); the riff/notes gathers are `!kitLane`-skipped, and the closed-form counters have no per-tick side effect.
                    // ---- GATE ABS | REL AND OFF §2.3 and Addendum A.1 — an ABS or REL part's own gap, and the pitches its next sounding note will strike. Never called for an AS SAVED part.
                    let riffMode = isEuclideousRow && lineIndex < 4 && partHasMode(lineIndex * 2), stackMode = isEuclideousRow && lineIndex < 4 && partHasMode(lineIndex * 2 + 1)
                    let modeRanks = riffMode || stackMode ? p.euclideousLiveGrid.ranksResolved : []
                    let modePoly = isEuclideousRow && p.polyRiff.on
                    // Where a part's steps can't be known ahead — the riff is another lane's (RIFF SOURCE, SHADOW, ECHO, MIRROR), or a ribbon hold / LOOP / CONTINUE moves it — its gap is the lane's next hit.
                    func modeSteered() -> Bool {
                        if kitLane { return false }
                        if euclideousRiffSrc[lineIndex] >= 0 || euclideousRiffWalkOffset[lineIndex] != 0 { return true }
                        if listenPitch == .shadow || listenPitch == .echo || listenPitch == .mirror, listenSource >= 0, listenSource < 4, listenSource != lineIndex { return true }
                        return loopLoNow != 0 || scrubRiffColNow != 0 || scrubRiffRankNow != 0 || scrubStackRankNow != 0
                    }
                    func modeWalk() -> EuclideousNotesWalk {
                        EuclideousNotesWalk(n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, chains: chains, legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep, riffDir: riffDir, stride: riffStride, length: riffLength, rotate: riffRotate,
                                            seed: UInt64(bitPattern: Int64(riffDirSeed)), every: riffAdvanceEvery, columns: modePoly ? EuclideousPolyMetrics.columns : 8)
                    }
                    func modeScan() -> EuclideousDueScan {
                        var fillPlan = fillPlan; fillPlan?.originBeat = euclideousFillOriginNow   // the restart THIS hit counts from, which can be later than the one the window began in
                        return EuclideousDueScan(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, chains: chains, legacySpanBeats: ladderSpanBeats, timing: hitTiming, tick: tick,
                                          fill: fillPlan, region: euclideousFillRegionNow, slot: euclideousFillSlotNow, shuffle: euclideousFillRegionNow?.order == .shuffle ? euclideousFillShufBuf : nil)
                    }
                    func modeTrigger(_ ord: Int64) -> EuclideousPolyTrigger { euclideousPolyTrigger(riffDir: riffDir, length: riffLength, stride: riffStride, every: riffAdvanceEvery, ordinal: ord) }
                    func modeRankAt(_ column: Int, _ ord: Int64, _ beat: Double) -> Int {
                        if modePoly { return p.polyRiff.topTriggerRank(column, modeTrigger(ord)) }
                        return euclideousLooperEffectiveRank(column: column, beat: beat, liveGrid: modeRanks, active: p.euclideousLooperActive, startBeat: p.euclideousLooperStartBeat,
                                                             passes: p.euclideousLooperPasses, startRanks: p.euclideousLooperStartRanks, events: p.euclideousLooperEvents, beatsPerBar: beatsPerBar)
                    }
                    func modeRule(second: Bool) -> EuclideousDueRule {
                        var r = EuclideousDueRule()
                        if kitLane {
                            r.part = second ? .kit : .drum
                            r.landIsKit = euclideousKit.fillLandIsKit(lineIndex)
                            if euclideousKit.swapActiveLane(lineIndex), euclideousKit.drumPoolLitOf(lineIndex).contains(true) {
                                let pk = euclideousKit.swapPasses(lineIndex), mr = euclideousKit.swapMisses(lineIndex)
                                r.swapOn = true; r.swapLayer = euclideousKit.swapLayer[lineIndex]; r.swapDelay = euclideousKit.swapDelay(lineIndex)
                                r.swap = EuclideousDrumPickShape(count: euclideousKit.swapCountOf(lineIndex), first: pk.first, mid: pk.mid, last: pk.last, missInner: mr.inner, missOuter: mr.outer, mask: euclideousKit.swapMask[lineIndex], of: euclideousKit.swapOf[lineIndex])
                            }
                        } else if !modeSteered() {
                            r.part = second ? .stack : .riff
                            r.tie = riffOn && !modePoly && riffOnRest == .tie
                            r.when = notesWhen; r.gapOn = notesGaps; r.firstOn = notesFirst
                        }
                        return r
                    }
                    func modeGap(second: Bool, holdHits: Int = 0, holdSteps: Int = 0) -> (tied: Double, gap: Double) {
                        if kitLane, euclideousDrumHoldOf(lineIndex).selector >= 0 { return (0, sub * euclideousFillStepScaleNow) }   // a held pad plays every step
                        var r = modeRule(second: second); r.holdHits = holdHits; r.holdSteps = holdSteps
                        let g = euclideousPartGap(modeScan(), walk: modeWalk(), rule: r, onset: mTickBeat, tick: tick, hitBeat: fillPlan != nil ? mTickBeat : nil, hits: Int(euclideousFillHitsNow), rankAt: modeRankAt)
                        return (g.tied, g.gap)
                    }
                    /// Addendum A.1: finds the part's next note that will SOUND (rests, WHEN / FIRST, CHANCE, the lane's mute and solo passed over) and ends every held copy of its pitches the guard's gap before it. Whatever can't be
                    /// known here (a chord change on the way, a fill that moves ranks, a mask, ANSWER, a spread, live holds) leaves no prediction: such a repeat ends at the same sample (§2.5).
                    func predictRepeat(second: Bool) {
                        let part = lineIndex * 2 + (second ? 1 : 0)
                        var out = ModeRepeat()
                        defer { setModeRepeat(bus: part, out) }
                        guard p.euclideousSameNoteGuard, !modeSteered(), !canonLane, !mask.enabledResolved, listenPitch == .own, listenRhythm != .avoid, listenRhythm != .meet, !answerEngaged else { return }
                        if kitLane, euclideousKit.padRepeat(lineIndex) > 0 || euclideousDrumHoldOf(lineIndex).selector >= 0 || lineIndex == euclideousDrumAuditionLaneNow { return }
                        let w = modeWalk(), n = laneCount(lineIndex)
                        guard kitLane || n > 0 else { return }
                        func chordStep(_ m: Double) -> Int {
                            let g = euclideousLaneChordGrid(laneKey & euclideousPoolSrcAll5), c = chordAdvanceColumn(g, beat: m + 1e-9)
                            return c >= 0 ? c : Int(((m + 1e-9) / chordRateBeats(g)).rounded(.down))
                        }
                        let watchChords = euChordsActive && !kitLane, chordNow = watchChords ? chordStep(mTickBeat) : 0
                        func info(_ t: Int64, _ hb: Double?, step: Bool) -> EuclideousLaneTickInfo {
                            euclideousLaneChainTick(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: t, chains: chains, legacySpanBeats: ladderSpanBeats, advanceStep: step, hostBeat: hb)
                        }
                        let rule = modeRule(second: second), inStack = second ? stackRule(p, when: notesWhen, gapOn: notesGaps, firstOn: notesFirst) : EuclideousNotesRule()
                        var ahead = keptMemos[lineIndex & 3]                     // a copy: looking ahead must not move the lane's own checkpoint on
                        var scan = modeScan(), i = 0
                        func pick(_ t: Int64) -> EuclideousSwapSource {
                            let q = rule.swap
                            return euclideousSwapSourcePicked(sourceTick: t, count: q.count, first: q.first, mid: q.mid, last: q.last, missInner: q.missInner, missOuter: q.missOuter, mask: q.mask, of: q.of, buf: euclidBuf, n: eN, dir: eDir,
                                                              cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains)
                        }
                        while i < cycleLen * 4 {
                            i += 1
                            let st = scan.next()
                            if st.landStep || st.inFill && (kitLane || !st.exact) { return }
                            if st.inFill, let r = scan.region, r.ranks != 0 || r.notes != .riff { return }
                            if watchChords, chordStep(st.onset) != chordNow { return }
                            let tk = info(st.tick, st.hitBeat, step: riffAdvanceStep || st.hits != 0)
                            let col = euclideousRiffColumn(ordinal: tk.advOrd, every: riffAdvanceEvery, direction: riffDir, length: riffLength, stride: riffStride, shift: riffRotate, seed: w.seed, columns: w.columns)
                            let rank0 = kitLane || !st.isHit ? 0 : modeRankAt(col, tk.advOrd, st.onset)
                            // is the part due here?
                            var due = false, stepK = tk.ord, kitStep: Int64 = -1
                            if kitLane {
                                var target = false
                                if rule.swapOn {
                                    let src = st.tick - Int64(rule.swapDelay)
                                    let phY = euclideousLaneChainPhase(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: st.tick, chains: chains, legacySpanBeats: ladderSpanBeats, hostBeat: st.hitBeat)
                                    target = src >= phY.originTickO && pick(src).picked
                                    if second, target { kitStep = euclideousDrumKitStep(srcTick: src, kitOrigin: phY.originTickM, shape: rule.swap, buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains) }
                                    if !second, st.isHit, !rule.swapLayer { let own = pick(st.tick); if target || rule.swapDelay > 0 && own.picked && !own.isRest { continue } }
                                }
                                due = second ? target : st.isHit
                            } else if second {
                                // the stack's own rules at that step, as the strike will ask them (the riff is the lane's own here: `modeSteered`)
                                due = euclideousNotesStepChosen(kind: euclideousNotesStepKind(rawIsHitPostFill: st.isHit, isRestColumn: rank0 < 1), when: notesWhen, gapOn: notesGaps)
                                    && !(notesFirst && euclideousNotesPassIsUsed(buf: euclidBuf, w: w, tick: st.tick, rule: inStack))
                                if due { stepK = stackOrdinal(st.tick, buf: euclidBuf, w: w, rule: inStack, columns: EuclideousNotesColumns(), memo: &ahead) }
                            } else { due = st.isHit }
                            guard due, euclideousLaneMayStrike(lane: lineIndex, soloMask: soloMaskNow(snapshot: p.soloMask), muteAudible: euclideousLaneAudible(beat: st.onset, cells16: muteCells, unitBeats: muteUnitBeats), enabled: true,
                                                               partMask: partSoloMaskNow(snapshot: p.partSoloMask)) else { continue }
                            if !st.inFill, partCanBeOff(part) {     // a repeat withheld by OFF ends nothing
                                let keep = (velWalkHitOrd, velWalkHitOrdRhythm, walkOriginRhythmBeat[lineIndex], walkOriginKitBeat[lineIndex])
                                velWalkHitOrd = info(st.tick, st.hitBeat, step: false).advOrd; velWalkHitOrdRhythm = max(0, tk.ord)
                                if kitLane { walkOriginRhythmBeat[lineIndex] = euclideousDrumWalkRowOrigin(chains: chains, beat: st.onset, kitRow: false); walkOriginKitBeat[lineIndex] = euclideousDrumWalkRowOrigin(chains: chains, beat: st.onset, kitRow: true) }
                                let off = partOff(lane: lineIndex, second: second, beat: st.onset, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, gateGrid: p.euclideousGateGrid, velocityGrid: p.euclideousVelocityGrid)
                                velWalkHitOrd = keep.0; velWalkHitOrdRhythm = keep.1; walkOriginRhythmBeat[lineIndex] = keep.2; walkOriginKitBeat[lineIndex] = keep.3
                                if off { continue }
                            }
                            // ALT at that hit
                            var octR = riffOctave, octS = octave, outs = partOut[part] & 0x0F, noteR = -1, noteS = -1
                            if altUses {
                                let bar = Int(((st.onset / max(1e-6, beatsPerBar)) + 1e-9).rounded(.down))
                                if euclideousAltState(main: altMainRes, alt: altAltRes, x: euclideousAltX(unit: altUnitRes, hit: Int(tk.ord), step: Int(tk.localT), pass: Int(tk.cy), bar: bar)).isAlt {
                                    if !kitLane, altRiffPart.octActive, let v = altRiffPart.octValue { octR = v }
                                    if !kitLane, altNotesPart.octActive, let v = altNotesPart.octValue { octS = v }
                                    if kitLane, altRiffPart.noteActive, let v = altRiffPart.noteValue { noteR = v }
                                    if kitLane, altNotesPart.noteActive, let v = altNotesPart.noteValue { noteS = v }
                                    let own = second ? altNotesPart : altRiffPart
                                    if own.outActive, let v = own.outValue { outs = v }
                                }
                            }
                            for o in 0..<4 where (outs >> UInt8(o)) & 1 != 0 && euclideousOutputMuteAny && euclideousOutputMuteCells[o] != 0xFFFF
                                && !euclideousLaneAudible(beat: st.onset, cells16: euclideousOutputMuteCells[o], unitBeats: euclideousOutputMuteUnitBeats[o]) { outs &= ~(UInt8(1) << UInt8(o)) }
                            guard outs != 0 else { continue }
                            func add(_ pitch: Int?) { if let pitch, let f = finalPitch(pitch, oct: 0) { out.add(f) } }
                            func addRank(_ r: Int, _ oct: Int) { add(riffResolve(rank: r, oct: oct, n: n, wrap: .fold, asc: { laneNotes(lineIndex)[$0].note })) }
                            func addRiff() {
                                func voice(_ written: Int, _ column: Int) {
                                    let r = (riffInvert ? 9 - written : written) + melodyTranspose
                                    if r >= 1, euclideousRiffGridChancePasses(lane: lineIndex, step: tk.advOrd, rank: written, column: column, model: p.gridChance) { addRank(r, octR) }
                                }
                                if modePoly {
                                    let m = p.polyRiff.triggerMask(col, modeTrigger(tk.advOrd))
                                    for r in 1...EuclideousPolyMetrics.ranks where m & (UInt8(1) << UInt8(r - 1)) != 0 { voice(r, col) }
                                } else if rank0 >= 1 { voice(rank0, col) }
                                else if riffOnRest == .repeatLast,
                                        let f = euclideousRiffRepeatLookback(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: st.tick, chains: chains, legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep, riffDir: riffDir,
                                                                             stride: riffStride, length: riffLength, rotate: riffRotate, seed: w.seed, every: riffAdvanceEvery, thisBeat: st.onset, rankAt: { c, b in modeRankAt(c, 0, b) }) { voice(f.rank, f.column) }
                            }
                            if kitLane {
                                let stepNo = Int64(chains.hitsBefore(st.tick, sub: sub, buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, cycleHits: cycleHits))
                                guard euclideousDrumNotePasses(lane: lineIndex, step: stepNo, role: second ? 1 : 0, chance: second ? euclideousKit.secondChanceOf(lineIndex) : euclideousKit.drumChanceOf(lineIndex)) else { continue }
                                if !second { add(noteR >= 0 ? noteR : Int(euclideousKit.note(lane: lineIndex, rank: 0))) }
                                else if noteS >= 0 { add(noteS) }
                                else { add(Int(euclideousDrumStackNoteRanked(lit: euclideousKit.drumPoolLitOf(lineIndex), pool: euclideousKit.drumPoolOf(lineIndex), orderChain: notesOrderChain, shiftStart: notesShiftStart, driftOn: notesDriftOn,
                                                                             driftStep: notesDriftStep, lane: lineIndex, step: kitStep, memo: rowsMemoFor(lineIndex)).note)) }
                            } else if !second { addRiff() }
                            else {
                                let rows = euclideousRowsResolve(orderChain: notesOrderChain, voicesChain: notesVoicesChain, spreadChain: notesSpreadChain, litOrder: litOrder, roles: notesRankRoles, repeats: notesRankRepeats, bassOn: notesBassOn,
                                                                 bassMode: notesBassMode, shiftStart: notesShiftStart, driftOn: notesDriftOn, driftStep: notesDriftStep, lane: lineIndex, hitOrdinal: stepK, memo: rowsMemoFor(lineIndex))
                                if rows.spread != .together, st.isHit { return }        // STRUM / RUN: each note has its own time
                                guard euclideousStackLaneChancePasses(lane: lineIndex, step: stepK, model: p.gridChance) else { continue }
                                func voice(_ r: Int) { if r >= 1, euclideousStackRankChancePasses(lane: lineIndex, step: stepK, rank: r, model: p.gridChance) { addRank(r, octS) } }
                                voice(rows.bassRank); for j in 0..<rows.count { voice(rows[j]) }
                                if st.isHit, riffOn, partOut[lineIndex * 2] & outs != 0 {   // a pitch the riff takes on that hit is the riff's note, not this part's (it ends at the same sample)
                                    let mine = out; out = ModeRepeat(); addRiff()
                                    let lo = out.lo, hi = out.hi; out = mine; out.lo &= ~lo; out.hi &= ~hi
                                }
                            }
                            if out.lo | out.hi == 0 { continue }                        // nothing of the part sounds there: look on
                            let shift = kitLane ? euclideousKit.padFeel(lineIndex) + euclideousNudgeBeats(ms: second ? euclideousKit.stackNudge(lineIndex) : euclideousKit.riffNudge(lineIndex), tempo: tempo) : 0
                            let g = euclideousSameNoteGuardGapBeats(windowBeats: windowBeats, nextHitGapBeats: st.onset - mTickBeat, tempo: tempo)
                            guard g > 0 else { out = ModeRepeat(); return }
                            out.at = sampleOf(musical: st.onset + shift, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a)
                            out.end = sampleOf(musical: st.onset + shift - g, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a)
                            out.outs = outs
                            return
                        }
                    }
                    // ---- CC PARTS (Docs/ferry-cc-parts.md) §2 to §4: the NEW-ORDER slots this lane drives (a slot that stores a part or a walk value), on this tick. A slot that stores neither is not touched here: it is
                    // taken at the built site, by the built code. The part's due test is the built one (the lane's hit; `euclideousCCStackDue`; `euclideousCCKitDue`), its time to the next is `euclideousPartGap`, its levels
                    // are the notes' own walk reads (`ccWalkLevel`), and its time is the note's (FEEL and NUDGE in). `isLaneHit` false: a step the lane doesn't hit (a GAP stack's, or a kit note that lands on a rest).
                    func ccNewOrderHits(isLaneHit: Bool, riffRank: Int, nextRiffRank: Int, span: EmitterCCRiffSpan, advOrd: Int64) {
                        guard lineIndex >= 0, lineIndex < 4, ccFirstLanes & (UInt8(1) << UInt8(lineIndex)) != 0 else { return }   // this lane drives no new-order slot
                        let lane1 = lineIndex + 1, passBeats = Double(max(1, cycleLen)) * sub, hostBeat: Double? = fillPlan != nil ? mTickBeat : nil
                        let ccRanks = p.euclideousLiveGrid.ranksResolved
                        func rankAt(_ column: Int, _ ord: Int64, _ beat: Double) -> Int {
                            if modePoly { return p.polyRiff.topTriggerRank(column, modeTrigger(ord)) }
                            return euclideousLooperEffectiveRank(column: column, beat: beat, liveGrid: ccRanks, active: p.euclideousLooperActive, startBeat: p.euclideousLooperStartBeat,
                                                                 passes: p.euclideousLooperPasses, startRanks: p.euclideousLooperStartRanks, events: p.euclideousLooperEvents, beatsPerBar: beatsPerBar)
                        }
                        func hitCount(_ t: Int64, _ hb: Double?) -> Int64 {     // the walks' HIT count at a step, as the notes read it
                            max(0, euclideousLaneChainTick(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: t, chains: chains, legacySpanBeats: ladderSpanBeats, advanceStep: false, hostBeat: hb).advOrd)
                        }
                        func levels(_ second: Bool, _ beat: Double) -> (vel: Int, gate: Int) {
                            (ccWalkLevel(lane: lineIndex, second: second, gate: false, beat: beat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, velocityGrid: p.euclideousVelocityGrid, gateGrid: p.euclideousGateGrid),
                             ccWalkLevel(lane: lineIndex, second: second, gate: true, beat: beat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, velocityGrid: p.euclideousVelocityGrid, gateGrid: p.euclideousGateGrid))
                        }
                        /// The levels at a step still to come: the walks read with that step's counts and row origins, then put back (as `predictRepeat` asks `partOff` ahead).
                        func levelsAhead(_ second: Bool, beat: Double, hitOrd: Int64, hitOrdRhythm: Int64) -> (vel: Int, gate: Int) {
                            let keep = (velWalkHitOrd, velWalkHitOrdRhythm, walkOriginRhythmBeat[lineIndex], walkOriginKitBeat[lineIndex])
                            velWalkHitOrd = hitOrd; velWalkHitOrdRhythm = hitOrdRhythm
                            if kitLane { walkOriginRhythmBeat[lineIndex] = euclideousDrumWalkRowOrigin(chains: chains, beat: beat, kitRow: false); walkOriginKitBeat[lineIndex] = euclideousDrumWalkRowOrigin(chains: chains, beat: beat, kitRow: true) }
                            let l = levels(second, beat)
                            velWalkHitOrd = keep.0; velWalkHitOrdRhythm = keep.1; walkOriginRhythmBeat[lineIndex] = keep.2; walkOriginKitBeat[lineIndex] = keep.3
                            return l
                        }
                        func stackTop(_ k: Int64) -> Int {
                            euclideousCCRowsTopRank(euclideousRowsResolve(orderChain: notesOrderChain, voicesChain: notesVoicesChain, spreadChain: notesSpreadChain, litOrder: litOrder, roles: notesRankRoles, repeats: notesRankRepeats, bassOn: notesBassOn,
                                                                          bassMode: notesBassMode, shiftStart: notesShiftStart, driftOn: notesDriftOn, driftStep: notesDriftStep, lane: lineIndex, hitOrdinal: k, memo: rowsMemoFor(lineIndex)))
                        }
                        // the second part of this lane, worked out once for all its slots (0 = not asked yet, 1 = no, 2 = yes)
                        var secondDue = 0, secondReady = false
                        var sCur = CCHitIn(), sNext = CCHitIn(), sGap = 0.0, sPassHits = -1, sNextPassHits = 1, sNextTick = Int64.min
                        let rule2 = modeRule(second: true)
                        let stackIn = kitLane ? EuclideousNotesRule() : stackRule(p, when: notesWhen, gapOn: notesGaps, firstOn: notesFirst)
                        let stackCols = kitLane || stackIn.takesEveryHit ? EuclideousNotesColumns() : stackColumns(lineIndex, p)
                        let walk = modeWalk()
                        let dueLane = EuclideousDrumDueLane(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, chains: chains, legacySpanBeats: ladderSpanBeats,
                                                            swapOn: rule2.swapOn, swapLayer: rule2.swapLayer, swapDelay: rule2.swapDelay, swap: rule2.swap, cycleHits: cycleHits)
                        func secondIsDue(_ t: Int64, isHit hit: Bool, rest: Bool, hb: Double?) -> Bool {
                            if kitLane { return euclideousCCKitDue(dueLane, tick: t, isHit: hit, hostBeat: hb) }
                            return euclideousCCStackDue(isHit: hit, restColumn: rest, when: notesWhen, gapOn: notesGaps, firstOn: notesFirst,
                                                        passUsed: { euclideousNotesPassIsUsed(buf: euclidBuf, w: walk, tick: t, rule: stackIn, columns: stackCols) })
                        }
                        /// The second part's due steps in the pass of the lane that begins on tick `start` (at least 1). Inside a fill region: the lane's own hits a pass.
                        func passCount(_ start: Int64, from t0: Int64) -> Int {
                            if euclideousFillRegionNow != nil { return max(1, cycleHits) }
                            var n = 0, u = start; let end = start + Int64(max(1, cycleLen))
                            while u < end {
                                let hb: Double? = fillPlan != nil ? mTickBeat + Double(u - t0) * sub : nil
                                let pu = euclideousLaneChainTick(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: u, chains: chains, legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep, hostBeat: hb)
                                var rest = false
                                if !kitLane, pu.rawIsHit, !stackIn.takesEveryHit {
                                    rest = rankAt(euclideousRiffColumn(ordinal: pu.advOrd, every: riffAdvanceEvery, direction: riffDir, length: riffLength, stride: riffStride, shift: riffRotate, seed: walk.seed, columns: walk.columns), pu.advOrd, Double(u) * sub) < 1
                                }
                                if secondIsDue(u, isHit: pu.rawIsHit, rest: rest, hb: hb) { n += 1 }
                                u += 1
                            }
                            return max(1, n)
                        }
                        for o in 0..<4 { for sl in 0..<Self.ccSlotsPer {
                            let k = o * Self.ccSlotsPer + sl, cfg = emitterCCs[k]
                            guard cfg.on, cfg.newOrder, euclideousCCDriver(emitter: o, slot: sl, driverLane: cfg.driverLane, laneRoutes: ccLaneRoutes) == lane1 else { continue }
                            let second = cfg.second
                            let shift = kitLane ? euclideousKit.padFeel(lineIndex) + euclideousNudgeBeats(ms: second ? euclideousKit.stackNudge(lineIndex) : euclideousKit.riffNudge(lineIndex), tempo: tempo) : 0
                            if !second {
                                // §2.1 RIFF / DRUM: the lane's own hits, as every slot follows them; the time to the next is the lane's next hit, as built (§2.5)
                                guard isLaneHit else { continue }
                                let l = levels(false, mTickBeat)
                                let n = levelsAhead(false, beat: mTickBeat + nextHitGapBeats, hitOrd: velWalkHitOrd &+ 1, hitOrdRhythm: velWalkHitOrdRhythm &+ 1)
                                let cur = CCHitIn(rank: riffRank, passHits: cycleHits, count: 1, routed: 1, ord: advOrd, velLevel: l.vel, gateLevel: l.gate)
                                let next = CCHitIn(rank: nextRiffRank, passHits: cycleHits, count: 1, routed: 1, ord: advOrd &+ 1, velLevel: n.vel, gateLevel: n.gate)
                                gateCCBeat = mTickBeat
                                ccPartHit(k, output: o, cfg: cfg, beat: mTickBeat + shift, shifted: shift != 0, cur: cur, next: next, span: span, gapBeats: nextHitGapBeats, drum: kitLane,
                                          beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, windowEnd: windowEnd, S: S, a: a, out: out)
                                continue
                            }
                            // §2.2 STACK / KIT: each moment the part is due by its own rules
                            if secondDue == 0 {
                                var due = false
                                if kitLane {
                                    // AMENDMENT 1 §2.1: inside a drum fill the kit's slot fires only on the fill's notes that go out as the kit (a slot whose pool drum is on the KIT side: the strike's own pick,
                                    // with GAPS's count as the strike will find it), and on a LAND whose side is KIT. Both sound without a lit kit drum, so they ask only that SWAP | LAYER is on.
                                    if !euclideousKit.swapActiveLane(lineIndex) { due = false }                             // SWAP | LAYER off: the kit has no hits
                                    else if let rg = euclideousFillRegionNow {
                                        let g = euclideousFillGapsBar[lineIndex] != euclideousFillBarNow ? 0 : euclideousFillGapsCount[lineIndex]
                                        due = isLaneHit && euclideousCCFillSlotIsKit(lane: lineIndex, region: rg, slot: euclideousFillSlotNow, count: euclideousFillNNow, isRhythmHit: ph.rawIsHit, nonHitIndex: g, kitBits: euclideousKit.fillPoolKitBits[lineIndex])
                                    }
                                    else if euclideousFillLandNow, rule2.landIsKit { due = true }
                                    else if !rule2.swapOn { due = false }                                                   // no lit drum: no second drum outside a fill
                                    else { due = secondIsDue(tick, isHit: isLaneHit, rest: false, hb: hostBeat) }
                                } else { due = secondIsDue(tick, isHit: isLaneHit, rest: isLaneHit && riffRank < 1, hb: hostBeat) }
                                secondDue = due ? 2 : 1
                            }
                            guard secondDue == 2 else { continue }
                            if !secondReady {
                                secondReady = true
                                if !isLaneHit, !kitLane {      // a GAP step: the walks read its step, and the last hit's count (as the gap strike itself sets them)
                                    velWalkStepBeats = sub
                                    if velHitLanes & (UInt8(1) << UInt8(lineIndex & 7)) != 0 { velWalkHitOrd = hitCount(tick, hostBeat) }
                                }
                                let l = levels(true, mTickBeat)
                                var ahead = keptMemos[lineIndex & 3]                      // a copy: asking must not move the lane's own checkpoint on
                                var ord: Int64 = 0
                                if kitLane { ord = euclideousDrumKitStep(srcTick: tick - Int64(rule2.swapDelay), kitOrigin: ph.originTickM, shape: rule2.swap, buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, cycleHits: cycleHits, sub: sub, chains: chains) }
                                else { ord = stackOrdinal(tick, buf: euclidBuf, w: walk, rule: stackIn, columns: stackCols, memo: &ahead) }
                                sCur = CCHitIn(rank: kitLane ? 0 : stackTop(ord), passHits: 1, count: 1, routed: 1, ord: ord, velLevel: l.vel, gateLevel: l.gate)
                                // its own next hit (§2.5, §3.5)
                                var g = (tied: 0.0, gap: 0.0, tick: Int64.min)
                                if kitLane, fillPlan != nil {      // amendment 1 §2.1: on a lane with fills the kit's next hit is its own (a fill's KIT-side slots, not every hit of the fill)
                                    var gBar = euclideousFillGapsBar[lineIndex], gCount = euclideousFillGapsCount[lineIndex]
                                    if euclideousFillRegionNow != nil {     // GAPS's count as it stands after this step
                                        if gBar != euclideousFillBarNow { gBar = euclideousFillBarNow; gCount = 0 }
                                        if isLaneHit, !ph.rawIsHit { gCount += 1 }
                                    }
                                    let kg = euclideousCCKitGap(modeScan(), rule: rule2, onset: mTickBeat, lane: lineIndex, kitBits: euclideousKit.fillPoolKitBits[lineIndex], gapsBar: gBar, gapsCount: gCount)
                                    g = (0, kg.gap, kg.tick)
                                } else {
                                    let pg = euclideousPartGap(modeScan(), walk: walk, rule: rule2, onset: mTickBeat, tick: tick, hitBeat: hostBeat, hits: Int(euclideousFillHitsNow), rankAt: rankAt)
                                    g = (pg.tied, pg.gap, pg.tick)
                                }
                                sGap = euclideousCCPartGap(second: true, gap: g.tied + g.gap, passBeats: passBeats)
                                sNext = CCHitIn(rank: 0, passHits: 1, count: 1, routed: 1, ord: ord &+ 1, velLevel: 0, gateLevel: 0)
                                sNextTick = g.tick
                                if g.tick != Int64.min {
                                    let nb = mTickBeat + g.tied + g.gap, nhb: Double? = fillPlan != nil ? nb : nil
                                    let n = levelsAhead(true, beat: nb, hitOrd: hitCount(g.tick, nhb), hitOrdRhythm: velWalkHitOrdRhythm)
                                    sNext.velLevel = n.vel; sNext.gateLevel = n.gate
                                    if !kitLane { sNext.ord = stackOrdinal(g.tick, buf: euclidBuf, w: walk, rule: stackIn, columns: stackCols, memo: &ahead); sNext.rank = stackTop(sNext.ord) }
                                }
                            }
                            var cur = sCur, next = sNext
                            if cfg.valueMode == .climb, cfg.walkValue == nil {            // CLIMB's span: the part's own hits in the pass of the lane the hit is in (this hit's, and its next's)
                                if sPassHits < 0 {
                                    sPassHits = passCount(tick - Int64(ph.raw), from: tick)
                                    sNextPassHits = sPassHits
                                    if sNextTick != Int64.min, euclideousFillRegionNow == nil {
                                        let np = euclideousLaneChainPhase(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: sNextTick, chains: chains, legacySpanBeats: ladderSpanBeats, hostBeat: fillPlan != nil ? mTickBeat + Double(sNextTick - tick) * sub : nil)
                                        let start = sNextTick - Int64(np.raw)
                                        if start != tick - Int64(ph.raw) { sNextPassHits = passCount(start, from: tick) }
                                    }
                                }
                                cur.passHits = sPassHits; next.passHits = sNextPassHits
                            }
                            gateCCBeat = mTickBeat
                            ccPartHit(k, output: o, cfg: cfg, beat: mTickBeat + shift, shifted: shift != 0, cur: cur, next: next, span: .full, gapBeats: sGap, drum: kitLane,
                                      beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, windowEnd: windowEnd, S: S, a: a, out: out)
                        } }
                    }
                    // A GAP step (the lane doesn't hit, the stack may): no part of the hit block below runs for it, so the stack's slots are asked here. What stops a slot on a hit stops it here too (a lane at velocity 0).
                    if isEuclideousRow, ccFirstAny, !isHit, !kitLane, notesGaps, velocity > 0 { ccNewOrderHits(isLaneHit: false, riffRank: 0, nextRiffRank: 0, span: .full, advOrd: 0) }
                    let secondActive = hitSwapWholeNote != nil || layerSwapNote != nil
                    // KIT HOLD EVERY STEP (Paul 2026-12-11: "I meant every step"): while a selector of this DRUM lane is held, EVERY step of the lane —
                    // rests included — runs the hit block, where the hold branch plays the held note. Drum-only, and false with no hold ⇒ byte-identical.
                    let laneHeld = isEuclideousRow && kitLane && euclideousDrumHoldOf(lineIndex).selector >= 0
                    // FILL POOL §2.6: a DRUM lane's LAND note sounds on the rejoin step whether or not the lane's pattern has a hit there, so the block
                    // runs for it too (drum-only; false off a LAND step ⇒ byte-identical).
                    let fillLandStep = isEuclideousRow && kitLane && euclideousFillLandNow
                    if isHit || secondActive || laneHeld || fillLandStep {
                        // VELOCITY 0 = EFFECTIVELY OFF (Paul 2026-10-03: "investigate if the lane is effectively
                        // off with zero velocity") — confirmed by testing, not assumed: strikeChord's own
                        // clampVel floors EVERY note to MIDI 1...127 (the inherited-velocity-safety floor, not
                        // meant for this), so a line scaled to 0 was still striking audibly at velocity 1, never
                        // actually silent. Skip the strike entirely instead — this is what "zero velocity" means
                        // to a user reading the control. Checked BEFORE any of the (possibly expensive) RIFF/ARP/
                        // pool resolution below, not just at the final strikeChord call.
                        guard velocity > 0 else { return }
                        // EUCLID MASK — REPEAT HOLD CONTINUATION (Paul 2026-10-10 ferry §3): while a repeat
                        // is in progress, it takes ABSOLUTE priority — re-strike the cached note and decrement,
                        // with no re-evaluation of the mask test at all for the duration of the hold ("holding
                        // the riff walk" is read as holding the WHOLE per-tick decision process, not just the
                        // riff cursor specifically, avoiding any ambiguity about a second masked step occurring
                        // mid-hold). The walk/SHIFT/rank pipeline below never runs during a hold.
                        if euclideousMaskRepeatRemaining[lineIndex] > 0 {
                            euclideousMaskRepeatRemaining[lineIndex] -= 1
                            // LIT NOTES PLUS THE RIFF (Paul 2026-10-13, second same-day ferry): Euclideous's
                            // own row replays the WHOLE widened cache (`euclideousLastSoundedNotes`/`Count`,
                            // written by the new `isEuclideousRow` pipeline's own REPEAT-trigger branch
                            // below) — every OTHER row keeps replaying the original singular
                            // `euclideousLastSoundedNote` exactly as before, byte-identical.
                            if isEuclideousRow {
                                let n = euclideousLastSoundedCount[lineIndex]
                                if n > 0 {
                                    var cachedPitches = takeScratch(&hitCachedPitches, count: 9, filledWith: 0)
                                    var cachedVels = takeScratch(&hitCachedVels, count: 9, filledWith: 0)
                                    var cachedGates = takeScratch(&hitCachedGates, count: 9, filledWith: 0)
                                    var cachedBus = takeScratch(&hitCachedBus, count: 9, filledWith: -1)
                                    defer { hitCachedPitches = cachedPitches; hitCachedVels = cachedVels; hitCachedGates = cachedGates; hitCachedBus = cachedBus }
                                    for i in 0..<n {
                                        cachedPitches[i] = Int(euclideousLastSoundedNotes[lineIndex * 9 + i])
                                        cachedVels[i] = euclideousLastSoundedVels[lineIndex * 9 + i]
                                        cachedGates[i] = euclideousLastSoundedGates[lineIndex * 9 + i]
                                        let cb = Int(euclideousLastSoundedBus[lineIndex * 9 + i]); cachedBus[i] = cb >= 0 ? cb : Int(riffBus)
                                    }
                                    let gb = max(minGateBeats5ms, cachedGates[0] * nextHitGapBeats)   // NOTE VIEW's one duration: pitch 0's (the riff note when the hit has one)
                                    // GATE/legato: a REPEAT-hold's cached set IS, by definition, exactly what's
                                    // already tracked — reconcile naturally resolves every one of them as HELD
                                    // (no re-strike) at 100%, correctly continuing to extend rather than
                                    // restriking each tick; below 100% it clears tracking and this falls
                                    // through to the OLD per-tick restrike loop, now on the new gap-based gate.
                                    // THE NINE PORTS: each replayed pitch goes back out on the port it first struck on (`cachedBus`; pitchBus isn't built on this early path).
                                    let handled = reconcileEuclidLegato(lineIndex: lineIndex, pitches: cachedPitches, pitchCount: n, vels: cachedVels, gates: cachedGates,
                                                                         tau: mTickBeat, isRatchetThisHit: false, overlapBeats: overlapBeats10ms, busOf: { i in UInt8(truncatingIfNeeded: cachedBus[i]) })
                                    for i in 0..<n where handled & (UInt16(1) << UInt16(i)) == 0 {
                                        strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: max(minGateBeats5ms, cachedGates[i] * nextHitGapBeats), octave: 0,
                                                    explicitNote: cachedPitches[i], explicitVel: cachedVels[i], busOverride: UInt8(truncatingIfNeeded: cachedBus[i]))
                                    }
                                    if nvSent {
                                        var nc = 0
                                        for i in 0..<n where nc < Router.noteViewMaxNotes { if let p = finalPitch(Int(euclideousLastSoundedNotes[lineIndex * 9 + i]), oct: 0) { nvScratch[nc] = p; nvVelScratch[nc] = euclideousLastSoundedVels[lineIndex * 9 + i]; nvDestScratch[nc] = Int8(truncatingIfNeeded: max(0, Int(euclideousLastSoundedBus[lineIndex * 9 + i])).trailingZeroBitCount); nc += 1 } }
                                        if nc > 0 {
                                            let (onset, duration) = nvTiming(gb)
                                            pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 0, noteCount: nc, withVels: true)
                                        }
                                    }
                                }
                                return
                            }
                            let cached = euclideousLastSoundedNote[lineIndex]
                            if cached >= 0 {
                                let gb = min(sub * gate, S * 0.95)
                                strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: gb, octave: 0, explicitNote: Int(cached), explicitVel: euclideousLastSoundedVel[lineIndex], busOverride: riffBus)   // ferry §4.1: REPEAT-HOLD replay = riff layer
                                if nvSent, let p = finalPitch(Int(cached), oct: 0) {
                                    nvScratch[0] = p
                                    let (onset, duration) = nvTiming(gb)
                                    pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 0, noteCount: 1)
                                }
                            }
                            return
                        }
                        // ord (Paul 2026-09-29 v1b, widened 2026-10-02 for the RIFF/ARP sources below; DIE REMOVED
                        // 2026-10-02 "drop it, please" — a plain, unsalted ordinal): a monotonic, STATELESS "which
                        // hit number is this" — cycle count × this line's own hit density + the within-cycle hit
                        // rank. Hoisted above the pick switch (was computed only inside .cycle/.random) since
                        // .riff/.arp consume it too.
                        // RESTART CHAINS: the chain-era per-tick core gives `hitsUpTo` / `ord` (counted from the RHYTHM origin — a plain NOTE-mode
                        // pick keeps following the rhythm) AND `advOrd`, the riff walk's ordinal, counted from the MELODY origin. No `locked:`
                        // parameter — a melody chain of exactly [1] reproduces old LOCK's own re-anchoring with no special-casing (§4.7).
                        let tickInfo = euclideousLaneChainTick(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick, chains: chains,
                                                               legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep || euclideousFillHitsNow != 0, hostBeat: fillPlan != nil ? mTickBeat : nil)   // FILL §2.3: a HITS region advances the riff walk per STEP so it runs through its columns (KEEP ⇒ unchanged)
                        let hitsUpTo = tickInfo.hitsUpTo
                        let ord = tickInfo.ord
                        // VELOCITY TAB V2 §2.1/§2.2: this hit's STEP length (the lane's own step — a FILL region doesn't change it) and, for a lane with a HIT walk,
                        // its HIT ordinal: hits since the walk origin, like the riff (Paul 2026-12-09) — `advOrd` itself unless the riff counts steps (or a FILL HITS region).
                        velWalkStepBeats = sub
                        euclideousStrikeEndsOnNext = true   // GATE TAB §2.4: every strike of this hit is plain unless its length rule says otherwise
                        if velHitLanes & (UInt8(1) << UInt8(lineIndex & 7)) != 0 {
                            velWalkHitOrd = (riffAdvanceStep || euclideousFillHitsNow != 0)
                                ? euclideousLaneChainTick(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick, chains: chains, legacySpanBeats: ladderSpanBeats,
                                                          advanceStep: false, hostBeat: fillPlan != nil ? mTickBeat : nil).advOrd
                                : tickInfo.advOrd
                            velWalkHitOrdRhythm = max(0, ord)   // D2: the DRUM row's HIT ordinal — hits since the RHYTHM origin
                            if lineIndex >= 0, lineIndex < 4 { drumRepeatHitOrd[lineIndex] = velWalkHitOrd; drumRepeatHitOrdRhythm[lineIndex] = velWalkHitOrdRhythm }
                        }
                        // DRUM RATCH ON THE LANES §2: what this plain step is for the lane's two ratchets — due or not, and each part's count — judged here, before CHANCE, OFF, mutes, solo and PLAY are asked (§2.2), by the rule the
                        // part's gap is read by. A FILL region's slots are not judged (§3.5): the plain steps the region covered are, at the first plain step after it. No lane ratchet on ⇒ skipped, bit for bit.
                        laneRatchValid = false
                        if isEuclideousRow, kitLane, lineIndex >= 0, lineIndex < 4, laneRatchets.laneOn(lineIndex), euclideousFillRegionNow == nil {   // (its OWN fill's: `iterateTicks` clears the region before each lane's turn)
                            let r0 = modeRule(second: false)
                            let dl = EuclideousDrumDueLane(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, chains: chains, legacySpanBeats: ladderSpanBeats,
                                                           swapOn: r0.swapOn, swapLayer: r0.swapLayer, swapDelay: r0.swapDelay, swap: r0.swap, cycleHits: cycleHits)
                            let dc = laneRatchets[lineIndex * 2], kc = laneRatchets[lineIndex * 2 + 1]
                            let r = laneRatchetCounter.advance(lane: lineIndex, dl, to: tick, restartBars: (dc.restartBars, kc.restartBars), steps: (dc.steps, kc.steps), beatsPerBar: beatsPerBar,
                                                               fillOriginBeat: fillPlan == nil ? nil : euclideousFillOriginNow, fillOriginTick: fillPlan == nil ? 0 : Int64((euclideousFillOriginNow / sub).rounded(.down)))   // LOADED LANES PLAY: the restart THIS step counts from, which can be another than the one the window began in
                            laneRatchValid = true; laneRatchDrumDue = r.drumDue; laneRatchKitDue = r.kitDue; laneRatchDrumV = r.drumCount; laneRatchKitV = r.kitCount
                            laneRatchetIndexLive = laneRatchetCounter.indexPacked; laneRatchetStateLive[lineIndex] = laneRatchetCounter.packed(lane: lineIndex)
                        }
                        // ALT ferry (§2/§3): this hit's per-part effective OCT / VEL / GATE / OUT. Decided ONCE here (§2.4 — every note of the hit and every ratchet strike share the state), from the unit's count (all 0-based from the rhythm origin:
                        // HIT `ord`, STEP `localT`, PASS `cy`, BAR the absolute host bar). Defaults = the main values, so a lane with no pill on (altUses false) leaves every value untouched ⇒ byte-identical.
                        var altRiffOct = riffOctave, altNotesOct = octave, altRiffVel = velocityAbsolute, altNotesVel = notesVelocity
                        var altRiffGate: Double? = nil, altNotesGate: Double? = nil   // nil ⇒ the strike site's own gate
                        var altRiffOut: UInt8? = nil, altNotesOut: UInt8? = nil       // nil ⇒ 0xFF (the part's own mask); a 0 mask is a rest (no note-on / no ALL)
                        var altRiffNote: Int? = nil, altNotesNote: Int? = nil         // ALT-DRUMS ferry (§3): the NOTE override — DRUM lane only; nil ⇒ the drum's own note (drumNote / swapNote)
                        if altUses {
                            let altBar = Int(((mTickBeat / max(1e-6, beatsPerBar)) + 1e-9).rounded(.down))   // §2.2 BAR: the absolute host bar (FILL 1.4's source), reset by no restart
                            let altX = euclideousAltX(unit: altUnitRes, hit: Int(ord), step: Int(localT), pass: Int(cy), bar: altBar)
                            if euclideousAltState(main: altMainRes, alt: altAltRes, x: altX).isAlt {
                                if !kitLane, altRiffPart.octActive, let v = altRiffPart.octValue { altRiffOct = v }   // KIT SOURCE §2.2: ALT octave does not move a kit note
                                if altRiffPart.velActive, let v = altRiffPart.velValue { altRiffVel = v }
                                if altRiffPart.gateActive, let v = altRiffPart.gateValue { altRiffGate = Double(v) / 100 }   // KIT EDITOR V2 §1: gate stays live on every lane (the INPUTS MODE fixed-gate / dim is removed)
                                if altRiffPart.outActive { altRiffOut = altRiffPart.outValue }   // §3.1: 0 allowed (a rest); the walk still advances
                                if !kitLane, altNotesPart.octActive, let v = altNotesPart.octValue { altNotesOct = v }   // KIT SOURCE §2.2
                                if altNotesPart.velActive, let v = altNotesPart.velValue { altNotesVel = v }
                                if altNotesPart.gateActive, let v = altNotesPart.gateValue { altNotesGate = Double(v) / 100 }   // KIT EDITOR V2 §1: gate stays live
                                if altNotesPart.outActive { altNotesOut = altNotesPart.outValue }
                                // ALT-DRUMS ferry (§3): the NOTE override replaces the drum note — DRUM lanes ONLY (mirrors OCT's `!kitLane`; a melodic lane shows OCT, never NOTE, so this is never set there).
                                if kitLane, altRiffPart.noteActive, let v = altRiffPart.noteValue { altRiffNote = v }
                                if kitLane, altNotesPart.noteActive, let v = altNotesPart.noteValue { altNotesNote = v }
                            }
                        }
                        // VELOCITY GRID §2.3 MELODIC (Paul 2026-12-08, decision A): riff notes take the RIFF walk, stack notes the STACK walk, × the part's
                        // MIX VEL (or its ALT VEL) ÷ 127 — the value every melodic riff/stack/FILL/SHADOW gather below reads, so FILL (SWELL/LAND after, in
                        // strikeChord) and RATCH (copies of the struck velocity) follow the part they play. Flat 127 (the default) ⇒ untouched.
                        if !kitLane, euclideousMelVel.anyActive {
                            altRiffVel = euclideousMelWalkScaled(lane: lineIndex, notes: false, mix: altRiffVel, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousVelocityGrid)
                            altNotesVel = euclideousMelWalkScaled(lane: lineIndex, notes: true, mix: altNotesVel, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousVelocityGrid)
                        }
                        // GATE TAB §2.3: this hit's note length per part (DRUM/RIFF, KIT/STACK) — the gate walk's level spread SHORT→LONG, in beats at the host tempo
                        // (∞ = NEXT). Fixed musical lengths: the lane's rate, spacing and FILL don't touch them.
                        let gateLenRiff = isEuclideousRow ? euclideousGateLenBeats(lane: lineIndex, second: false, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid) : 0.25
                        let gateLenNotes = isEuclideousRow ? euclideousGateLenBeats(lane: lineIndex, second: true, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid) : 0.25
                        // GATE ABS | REL AND OFF §2.1: the ABS / REL parts' row values this hit (ms or %); 0 on an AS SAVED part.
                        let modeRiffV = riffMode ? euclideousGateModeValue(lane: lineIndex, second: false, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid) : 0
                        let modeStackV = stackMode ? euclideousGateModeValue(lane: lineIndex, second: true, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid) : 0
                        // §2.8 / §2.10: OFF, decided once per hit and part. Inside a fill region and on a melodic LAND step row 1 plays as row 2; a held pad, the pool audition and a held STACK cell are the user's own notes.
                        func offNow(_ second: Bool) -> Bool {
                            guard isEuclideousRow, lineIndex < 4, partCanBeOff(lineIndex * 2 + (second ? 1 : 0)), euclideousFillRegionNow == nil, !euclideousFillForceHitNow else { return false }
                            if kitLane ? (euclideousDrumHoldOf(lineIndex).selector >= 0 || lineIndex == euclideousDrumAuditionLaneNow) : (second && lineIndex == euclideousNotesAuditionLaneNow) { return false }
                            return partOff(lane: lineIndex, second: second, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, gateGrid: p.euclideousGateGrid, velocityGrid: p.euclideousVelocityGrid)
                        }
                        let riffOff = offNow(false), stackOff = offNow(true)
                        let modeRiffAbs = riffMode && euclideousGate.modeRaw[lineIndex * 2] == 1, modeStackAbs = stackMode && euclideousGate.modeRaw[lineIndex * 2 + 1] == 1
                        // EUCLID MASK (Paul 2026-10-10 ferry) — §2.1: "advances one step per SOUNDING step of
                        // its lane, i.e. after the lane's HIT/MISS invert is applied." `isHit` above is already
                        // POST-invert (ferry C's own `patternMiss` toggle happens before `cycleHits`/`isHitAt`
                        // are ever read), so every genuinely-sounding tick that reaches this point (we're
                        // already inside `if isHit`, past the velocity>0 guard) is exactly the right place to
                        // advance the mask. SCOPE, a disclosed judgment call: the mask's PITCH-affecting modes
                        // (MIRROR/LEAP) are riff-position concepts with no meaning in plain NOTE mode and are
                        // gated `useRiff` below at their own application sites; every other mode (MUTE/PAUSE/
                        // RATCHET/REPEAT/CHORD/OCT/ACCENT/CLIMB/SWELL) applies in both modes alike, since each
                        // only needs "a final resolved note/velocity/gate," which exists either way.
                        let mm = mask
                        var maskedChancePassed = false
                        if mm.enabledResolved {
                            // No separate dedup needed here: `iterateTicks` itself already dedups per
                            // (row, lineIndex) — this closure body runs at most once per real tick for this
                            // lane, the SAME guarantee the walk-advance state above relies on.
                            // RESTART CHAINS (ferry §5.5): a rhythm restart re-anchors the mask's own hit
                            // position too, derived fresh every tick from `ph` (not a stored "last restart"
                            // flag) — `ph.localT == 0` is exactly "this tick IS the rhythm origin." Checked
                            // only `if ph.gridOn` so the existing pause/resume-while-disabled nuance (the
                            // ordinal doesn't advance, and now doesn't reset, while `mm.enabledResolved` is
                            // false) is unchanged from today.
                            if ph.gridOn, ph.localT == 0 { euclideousMaskOrd[lineIndex] = 0 }
                            euclideousMaskOrd[lineIndex] += 1
                            let maskN = max(2, min(16, mm.stepsResolved))
                            let maskK = max(0, min(maskN, mm.pulsesResolved))
                            var maskBuf = takeScratch(&hitMaskBuf, count: 16, filledWith: false)   // maskN ≤ 16; `euclidPatternInto` writes only [0, maskN) and `maskBuf[maskPos]` reads inside it
                            defer { hitMaskBuf = maskBuf }
                            euclidPatternInto(&maskBuf, pulses: maskK, steps: maskN, rotation: mm.rotate ?? 0)
                            let maskOrdNow = euclideousMaskOrd[lineIndex]
                            let maskPos = Int((maskOrdNow - 1) % Int64(maskN))
                            // UI-POLLABLE POSITION (see the array's own doc comment above): updates on
                            // EVERY sounding hit the mask evaluates, whether or not that particular step
                            // turns out engaged by the mask's own K/N pattern — "progressing on hits from
                            // the Euclid lane" is the hit itself, not just the subset the mask happens to
                            // mask.
                            euclideousMaskStep[lineIndex] = maskPos
                            if maskPos >= 0 && maskBuf[maskPos] {
                                // CHANCE (§2.3, Seed Law): seeded purely on the mask's own ordinal — the SAME
                                // "derived from a stateless count, reseeds for free the instant the count resets"
                                // technique the existing (unrelated) chain-processor EUCLID MASK's own CHANCE
                                // already uses (`splitmix64Mix` on an ordinal `g`) — §2.5's "reseeds on the global
                                // reset" falls out automatically here, since `euclideousMaskOrd` itself resets to
                                // 0 there; no separate persisted seed needed.
                                let roll = Double(splitmix64Mix(UInt64(bitPattern: maskOrdNow) &+ UInt64(lineIndex) &* 0x9E3779B97F4A7C15 &+ 0xA24BAED4963EE407) & 0xFFFF) / 65535.0
                                if roll < mm.chanceResolved { maskedChancePassed = true }
                            }
                        }
                        // PAUSE (§3): silent AND the walk does not advance — must pre-empt EVERYTHING below,
                        // including entering `if useRiff {}` at all, since that's where the walk cursor moves.
                        if maskedChancePassed && mm.modeResolved == .pause { return }
                        // EUCLIDEOUS RIFF ADVANCE (Paul 2026-10-06): "each hit will progress riff by 1 step" —
                        // REPLACES noteSel/octave entirely when in RIFF mode (checked BEFORE the .riff/.arp
                        // sequential-source branch further below, not layered after it, so this wins regardless
                        // of whatever noteSel happens to be stored underneath — Paul's own ruling, not a guess).
                        // For every remaining direction this needs zero new memory: `ord` (just computed above)
                        // IS "which hit number is this," stateless — feeding it straight into `riffStepAt` gives
                        // "which step plays on this hit" with no accumulated state at all. `riffRotate`/
                        // `riffOctave` are this LANE's own independent offset into the one shared pattern (Paul:
                        // "independent cursor per lane") — rotate matches `euclidPatternInto`'s own `(i + rot) %
                        // n` read-index convention exactly (see `riffRotateStep`). OCTAVE REPLACES this line's
                        // own `octave` rather than stacking with it (passed 0 below) — the gesture pad that used
                        // to drive `octave` now drives `riffOctave` exclusively, so consulting the old frozen
                        // value too would silently reintroduce an offset the user can no longer see or edit.
                        //
                        // WALK ADVANCE NOW RUNS UNCONDITIONALLY ON MODE (Paul 2026-10-13 ferry, "Behaviour" rule
                        // 3: "in note mode, the riff walk keeps advancing silently, so it comes back in phase" —
                        // the user's own disclosed interpretation). Previously this whole computation lived
                        // INSIDE `if useRiff {}`, so switching a lane to NOTE mode froze its walk position dead
                        // — found by tracing, not assumed, before restructuring. Hoisted ABOVE the `if useRiff`
                        // fork because it needs NONE of the pool/rank machinery below (`thisLaneCount`/`notes`/
                        // `ranks`) — only the direction/stride/length/rotate/lock/advance-step params and the
                        // ord-family locals already computed above this point, all available regardless of
                        // mode or row. COMPUTED FOR EVERY ROW, not just Euclideous's own — a real bug caught
                        // and reverted: an earlier draft gated the WHOLE computation on `isEuclideousRow`
                        // (reasoning "only Euclideous has a riff walk to advance"), which silently froze
                        // `playedStep` at its harmless 0 default for every one of the many pre-existing
                        // RouterTests that build a riff-enabled `EuclidLine` at a plain row (0, not
                        // `Snap.euclideousRow`) — `isEuclideousRow` is specific to the ONE reserved row
                        // Euclideous's own UI happens to render at, not to "is this a riff-mode EuclidLine,"
                        // and the generic `[useRiff: true]` mechanism itself long predates Euclideous's own
                        // page/row (used standalone, by any chain cell, anywhere). ONLY the two STATE-ARRAY
                        // WRITES below are still gated — `euclideousRiffStep`/`euclideousRiffLastOrd` are fixed
                        // 4-slot arrays dedicated to Euclideous's own 4 lanes specifically (its UI's own
                        // markers/footers poll reads them by lineIndex 0...3), but `runEuclidLine` is called
                        // for EVERY `.euclid` cell's lines, Euclideous or not — writing them unconditionally
                        // would let an unrelated, non-Euclideous grid cell's own EUCLID line overwrite these
                        // same 4 slots underneath Euclideous's real lanes. DRUNK is gone from this path
                        // entirely (ferry "Remove": "The DRUNK option" — removed from Euclideous's own walk
                        // only; the UNRELATED generic chain RIFF processor keeps its own separate DRUNK state/
                        // control untouched, see `riffDrunkPos`/`riffDrunkStep` elsewhere in this file). A
                        // non-Euclideous riff-enabled line still walks via DRUNK's removal too, since
                        // `riffDir`/`riffDirSeed`/`riffDirBias` are per-`EuclidLine` fields, not gated by row
                        // either — any PRE-EXISTING test/doc that set `riffDir: .drunk` on a plain-row line
                        // now falls through `riffStepAt`'s own exhaustive switch to its `.drunk` arm, which
                        // returns the plain forward position (documented there as "never actually reached" by
                        // the ORIGINAL Euclideous-only caller — now genuinely reachable for a non-Euclideous
                        // line, a disclosed consequence of DRUNK's removal being scoped to Euclideous's own
                        // UI/engine path, not to the shared `RiffDir` enum's own exhaustiveness).
                        //
                        // FREE / LOCK (Paul 2026-10-09 ferry, "three new per-lane riff options"): LOCK
                        // re-anchors the riff's own position to its start at the FIRST hit of every lap of
                        // THIS LANE's own Euclid pattern. `hitsUpTo` (computed just above, for `ord`
                        // itself) is ALREADY "how many hits from position 0 up to this one, scanned fresh
                        // within ONE lap's pattern" by construction (the scan is always `0...raw`, and
                        // `raw` is always < cycleLen) — so `hitsUpTo - 1` IS exactly "position within the
                        // CURRENT lap," genuinely stateless, needing no new bookkeeping for any remaining
                        // direction — this is the WHOLE mechanism for FWD/REV/PEND/PING.
                        // ADVANCE (Paul 2026-10-10 ferry §3.5): HIT keeps today's hit-ordinal (`ord`/
                        // `hitsUpTo`); STEP advances on EVERY tick of this lane's own pattern, hit or
                        // miss — `localT` (the true monotonic per-tick count, already computed above)
                        // and `raw` (its lap-local form) are exactly the counters this needs, zero new
                        // state required. Both still only ever get EVALUATED at an actual hit (nothing
                        // strikes on a miss unless the separate MISS-side settings fire) — STEP changes
                        // WHICH ordinal value is fed in, not WHEN the walk position gets computed.
                        let advOrd: Int64 = tickInfo.advOrd
                        // RESET SPAN (Paul 2026-10-08): "the global reset span still applies on top of
                        // both modes" — the Euclid PATTERN's own phase is still re-anchored upstream
                        // (unchanged, computed earlier for `ord`/`hitsUpTo` themselves); the riff WALK's own
                        // extra `spanStart` re-anchor was DRUNK-only (a random walk needed an explicit nudge
                        // to hard-reset at a span boundary — every other direction already resets for free
                        // via `ord` alone) and is removed along with DRUNK — nothing computes or reads a
                        // separate `spanStart` in this function any more.
                        // STRIDE (§3.4): multiplies the ordinal fed into `riffStepAt` — FWD/REV/
                        // PENDULUM/PINGPONG all generalize this way (hand-verified against Paul's own
                        // worked example: stride 3 / length 5 → (ord*3) mod 5 for ord=0..4 gives
                        // 0,3,1,4,2 → 1-indexed 1,4,2,5,3, exactly matching §3.4's literal sequence).
                        // LENGTH (§3.2): every direction's own modulus is now `riffLength`, not the
                        // shared riff pattern's full step count — the lane walks only steps 1...LENGTH
                        // of the shared pattern, wrapping/reflecting within that window alone. `seed`
                        // still threads through for a legacy `.random` document (RANDOM was already
                        // retired from this page's own UI before this ferry, per an earlier ruling — not
                        // re-removed here, just never freshly reachable) so it keeps resolving exactly as
                        // it always has rather than silently changing behaviour for an old saved lane.
                        let seed = UInt64(bitPattern: Int64(riffDirSeed))
                        // RIFF WALK ferry §5.2: the column a hit reads is now ONE call —
                        // `euclideousRiffColumn` — built on the walk step w = floor(advOrd ÷ EVERY), not the
                        // raw ordinal directly. EVERY 1 (riffAdvanceEvery's default) makes w == advOrd, so
                        // this is byte-identical to the old two-line riffStepAt/riffRotateStep pipeline at
                        // EVERY 1 (test 1/test 3).
                        // POLY RIFF (2026-10-29): the Euclideous row in POLY mode walks a 16-column grid (MONO: 8, unchanged — the default `columns`); only this row ever has it on.
                        let polyOn = isEuclideousRow && p.polyRiff.on
                        let riffColumns = polyOn ? EuclideousPolyMetrics.columns : 8
                        // REVERSE (2026-10-30): a walk heading toward lower columns (REV; the backward legs of PENDULUM / PING-PONG) meets a held note at its LAST column — that is where the note strikes (its end is treated as its start; same ring, in steps);
                        // a PENDULUM's turn meets both ends. `euclideousPolyTrigger` decides it per hit for the strike, the rest test and (per earlier hit) the notes layer's count.
                        let polyTrig: EuclideousPolyTrigger = polyOn ? euclideousPolyTrigger(riffDir: riffDir, length: riffLength, stride: riffStride, every: riffAdvanceEvery, ordinal: advOrd) : .starts
                        // RIBBON SETTINGS §9.2/§3.3: an included lane's riff reads a LOOP WALK over the span instead of its natural walk (the stack reads the loop column's written rank, handled at the stack hook). `k` counts the lane's advances from 0 at its first hit after the loop was set — the origin is captured on that first hit and reset on a fresh loop / transport edge. `loopColNow` (0-based, −1 = no loop) is shared with the stack hook below.
                        var loopColNow = -1
                        var loopRiffInc = false
                        if isEuclideousRow, loopLoNow != 0 {
                            let riffInc = p.ribbon.riffLaneIncluded(lineIndex), stackInc = p.ribbon.stackLaneIncluded(lineIndex)
                            loopRiffInc = riffInc
                            if riffInc || stackInc {
                                if !euclideousLoopOriginSet[lineIndex] { euclideousLoopOrigin[lineIndex] = advOrd; euclideousLoopOriginSet[lineIndex] = true }
                                loopColNow = euclideousRibbonLoopColumn(k: advOrd - euclideousLoopOrigin[lineIndex], spanA: loopLoNow, spanB: loopHiNow, direction: riffDir, stride: riffStride, every: riffAdvanceEvery, seed: seed) - 1
                            }
                        }
                        // RIBBON SETTINGS §7.2/§7.4 (RELEASE CONTINUE, riff): continue the natural walk from the last column a hold/loop read when it ends under CONTINUE. The offset applies to the natural walk only (a hold/loop column overrides it while active). Reset at a melody restart (advOrd zeroed). Inert under SLIP / no hold ⇒ byte-identical.
                        var riffWalkOff = 0
                        if isEuclideousRow {
                            let riffIncl = p.ribbon.riffLaneIncluded(lineIndex)
                            let heldCol = !riffIncl ? -1 : (loopColNow >= 0 ? loopColNow : (scrubRiffColNow != 0 ? scrubRiffColNow - 1 : -1))
                            let prevHeld = euclideousRiffContinueHeldCol[lineIndex]
                            if advOrd < euclideousRiffLastOrd[lineIndex] || p.ribbon.release != .carryOn { euclideousRiffWalkOffset[lineIndex] = 0 }   // §7.4: a melody restart, or RELEASE = SLIP, clears the offset
                            if heldCol < 0, prevHeld >= 0, p.ribbon.release == .carryOn {   // §7.2: the hold/loop just ENDED under CONTINUE — continue from `prevHeld`
                                let period = euclideousFXWalkPeriod(dir: riffDir, length: riffLength, stride: riffStride) * max(1, riffAdvanceEvery)
                                euclideousRiffWalkOffset[lineIndex] = euclideousRibbonContinueOffset(nextOrdinal: advOrd, last: prevHeld, currentOffset: euclideousRiffWalkOffset[lineIndex], period: period,
                                    valueAt: { euclideousRiffColumn(ordinal: $0, every: riffAdvanceEvery, direction: riffDir, length: riffLength, stride: riffStride, shift: riffRotate, seed: seed, columns: riffColumns) })
                            }
                            euclideousRiffContinueHeldCol[lineIndex] = heldCol
                            if heldCol < 0, p.ribbon.release == .carryOn { riffWalkOff = euclideousRiffWalkOffset[lineIndex] }
                        }
                        // RIFF SOURCE ferry (2026-11-22, §7.1/§7.5/§13): a READER borrows its SOURCE's column at THIS hit's musical beat
                        // (`mTickBeat`), then plays it through its OWN pool/OCT/TRANS/FLIP below. The LOOP hold still wins (§13); the reader's
                        // own scrub/TUTTI rank holds apply later on the borrowed column (they read `playedStep` as the natural column). A nil
                        // borrow (no source hit yet, §7.3) is a REST for the riff part with no on-rest treatment — the MONO/POLY strike is
                        // skipped below (`riffSourceRest`), the notes layer still runs (§7.5). All-own ⇒ `euclideousRiffSrc` all −1 ⇒ the exact
                        // old expression ⇒ bit-identical (golden). A SHADOW/ECHO reader (ANSWER PITCH) takes that branch instead — §15.3.
                        var riffSourceRest = false
                        let riffSrcLane = isEuclideousRow ? euclideousRiffSrc[lineIndex] : -1
                        let borrowedColumn: Int? = riffSrcLane >= 0 ? euclideousRiffSourceColumn(clocks: euclideousRiffClocks, lane: riffSrcLane, beat: mTickBeat) : nil
                        let playedStep: Int
                        if loopColNow >= 0 && loopRiffInc { playedStep = loopColNow }
                        else if riffSrcLane >= 0 {
                            if let b = borrowedColumn { playedStep = b } else { riffSourceRest = true; playedStep = 0 }
                        } else {
                            playedStep = euclideousRiffColumn(ordinal: advOrd + Int64(riffWalkOff), every: riffAdvanceEvery, direction: riffDir, length: riffLength, stride: riffStride, shift: riffRotate, seed: seed, columns: riffColumns)
                        }
                        if isEuclideousRow {
                            euclideousRiffStep[lineIndex] = playedStep   // the cursor updates even on a rest, so the UI tracks real motion through the whole pattern — now true in BOTH modes
                            euclideousRiffLastOrd[lineIndex] = advOrd    // RIFF MARKERS/FOOTERS poll (2026-10-12): the ordinal this cursor just advanced on
                        }

                        // LIT NOTES PLUS THE RIFF (Paul 2026-10-13, second same-day ferry — "This amends
                        // [the MELODY tab] instructions... replaces: the one-choice-at-a-time behaviour").
                        // Supersedes the mutually-exclusive NOTE-mode-vs-RIFF-mode fork below (`if useRiff
                        // {} else {<plain pick>}`) for EUCLIDEOUS's OWN row only — every other `.euclid`
                        // cell anywhere else in the grid (the regular, non-Euclideous BUILD-page processor,
                        // which has no UI for lit notes/riffOn and never sets them — `riffOnResolved`'s own
                        // migration safely falls back to FALSE for a genuinely untouched line, confirmed by
                        // construction in Models.swift) falls through to that UNCHANGED code exactly as
                        // before. Two independent, ADDITIVE layers: any of the 8 ranks/TOP/TOP2 can be lit
                        // at the same time the riff is on; both sound together on a hit where the riff
                        // resolves a real note.
                        if isEuclideousRow {
                            let thisLaneCount = laneCount(lineIndex)
                            let notes = laneNotes(lineIndex)
                            // WHICH RIFF IS PLAYING (2026-10-14 ferry §6/§7): four independently-stored
                            // riffs, picked either by the RIFFS sequencer (per-step, when its own PLAY is
                            // on) or by whichever tab is currently active in the editor (RIFFS off — "the
                            // selected tab plays," so editing and playback share one control, per the
                            // ferry's own disclosed dual-role reading of `activeRiff`). Resolved freshly
                            // PER HIT (`mTickBeat`, not the render-window-level `fBeatPos` the LANES mute
                            // check above uses) — a riff SWITCH directly changes which pitch sounds, not
                            // just whether one does, so the finer grain is worth it here.
                            // DISCLOSED JUDGMENT CALL (not addressed by the ferry's own text, raise back to
                            // design): `riffTieExtensionBeats` below is a closure capturing THIS `ranks`
                            // local — a riff switch landing inside its own forward TIE-lookahead scan is
                            // NOT re-resolved; the riff selected at the CURRENT hit is used for the whole
                            // lookahead, simplest-correct in the common case (a RATE-1-bar-or-slower RIFFS
                            // sequencer vs. a short TIE window), wrong only in a narrow edge case.
                            // LOOPER TABS (FERRY "looper tabs replace the riff tabs", ratified 2026-10-16) —
                            // SUPERSEDES the old per-riff lookup above (`playingRiffIdx`/`p.euclideousRiffs`
                            // decode-only now). §6.1/§6.2: the ONE pure `euclideousLooperEffectiveRank`
                            // decides a column's rank — called here once per column to rebuild the SAME
                            // `ranks`-shaped local every other line in this hit already reads by that name
                            // (the LISTEN/SHADOW partner-note lookup below, and `riffTieExtensionBeats`'s own
                            // forward scan). The looper's own fields are plain `SnapParams` — no render-
                            // thread bookkeeping of any kind (§6.4: the render thread never records; the
                            // main thread owns the loop and publishes it the ordinary way).
                            let euclideousLiveGridRanksForHit = p.euclideousLiveGrid.ranksResolved
                            var ranks = takeScratch(&hitRanks, count: 16, filledWith: 0)
                            defer { hitRanks = ranks }
                            // POLY RIFF: a column's representative rank is the highest rank that STARTS there (0 = no note starts: a rest hit) — the notes layer's rest test and `writtenRankAt` read it.
                            if polyOn { for col in 0..<EuclideousPolyMetrics.columns { ranks[col] = p.polyRiff.topTriggerRank(col, polyTrig) } }
                            else { for col in 0..<8 {
                                ranks[col] = euclideousLooperEffectiveRank(column: col, beat: mTickBeat, liveGrid: euclideousLiveGridRanksForHit,
                                                                            active: p.euclideousLooperActive, startBeat: p.euclideousLooperStartBeat,
                                                                            passes: p.euclideousLooperPasses, startRanks: p.euclideousLooperStartRanks,
                                                                            events: p.euclideousLooperEvents, beatsPerBar: beatsPerBar)
                            } }
                            // SAME-NOTE GAP GUARD (2026-10-31): when the NEXT riff hit reads the SAME written rank as this one (⇒ the same pitch — INVERT / TRANSPOSE / octave / out-transpose all apply equally to both, so
                            // equal written ranks resolve to equal pitches), cap this riff note's gate so the off and the identical next on can never land in ONE host delivery buffer (AUM at a large buffer merges them → a
                            // clipped or stuck note downstream). `euclideousRiffColumn` is the SAME walk function the strike uses, so the one-hit lookahead can't drift from the real walk. MONO riff only (v1); SHORTEN-only, so
                            // it can never strand a note (invariant 4). A rest next (rank 0) never matches, so TIE/SKIP rests don't trigger it; under EVERY > 1 two consecutive hits read the same column — which IS the collision.
                            var sameNoteRiffGateCap = 1.0        // the riff gate, scaled so the off clears the identical next on (MONO only — see the POLY note at the ring site)
                            if isEuclideousRow, p.euclideousSameNoteGuard, !polyOn, nextHitGapBeats > 1e-9 {
                                let curRank = (playedStep >= 0 && playedStep < ranks.count) ? ranks[playedStep] : 0
                                if curRank >= 1 {
                                    let nextStep = euclideousRiffColumn(ordinal: advOrd &+ 1, every: riffAdvanceEvery, direction: riffDir, length: riffLength, stride: riffStride, shift: riffRotate, seed: seed, columns: riffColumns)
                                    let nextRank = (nextStep >= 0 && nextStep < ranks.count) ? ranks[nextStep] : 0
                                    if nextRank == curRank {
                                        let gapBeats = euclideousSameNoteGuardGapBeats(windowBeats: windowBeats, nextHitGapBeats: nextHitGapBeats, tempo: tempo)
                                        if gapBeats > 0 { sameNoteRiffGateCap = max(0, 1 - gapBeats / nextHitGapBeats) }
                                    }
                                }
                            }
                            // EMITTER CC — CC SLOTS (2026-11-12): fire every SLOT whose DRIVER lane is THIS one (§2.1), on this lane's Euclid hit,
                            // regardless of the lane's routing / PLAY RIFF / PLAY STACK / LANES-mute / solo (§3.1). The value reads THIS lane's riff
                            // (RIFF) / ordinal (PING-PONG / CLIMB); HITS is HIGH on every hit (count = routed = 1). The shape's gap + TO NEXT come from
                            // this lane's OWN next hit (§3.2/§3.3) — the walk's rank at advOrd+1, the SAME lookahead the same-note guard uses — not a
                            // merged stream. A full output mute sends LOW once (the ramp pass, §3.6 / amendment 1). Gated on `emitterCCAny` ⇒ byte-identical when off.
                            if isEuclideousRow, emitterCCAny, isHit {
                                let ccCur = (playedStep >= 0 && playedStep < ranks.count) ? ranks[playedStep] : 0
                                let ccSpan = emitterCCRiffSpan(ranks: ranks, count: riffColumns)   // the riff's own lowest…highest note is LOW…HIGH
                                gateCCBeat = mTickBeat
                                let ccHitSample = Int64(sampleOf(musical: mTickBeat, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a))
                                let ccNextStep = euclideousRiffColumn(ordinal: advOrd &+ 1, every: riffAdvanceEvery, direction: riffDir, length: riffLength, stride: riffStride, shift: riffRotate, seed: seed, columns: riffColumns)
                                let ccNextRank = (ccNextStep >= 0 && ccNextStep < ranks.count) ? ranks[ccNextStep] : 0
                                for o in 0..<4 { for s in 0..<Self.ccSlotsPer {
                                    let k = o * Self.ccSlotsPer + s, cfg = emitterCCs[k]
                                    guard cfg.on, !cfg.newOrder, euclideousCCDriver(emitter: o, slot: s, driverLane: cfg.driverLane, laneRoutes: ccLaneRoutes) == lineIndex + 1 else { continue }   // (CC PARTS §4.3: a new-order slot is taken just below)
                                    let cur = CCHitIn(rank: ccCur, passHits: cycleHits, count: 1, routed: 1, ord: advOrd)
                                    let next = CCHitIn(rank: ccNextRank, passHits: cycleHits, count: 1, routed: 1, ord: advOrd &+ 1)
                                    ccOnHit(k, output: o, cfg: cfg, hitSample: ccHitSample, cur: cur, next: next, span: ccSpan, nextGapBeats: nextHitGapBeats, beatsPerSample: beatsPerSample, windowStart: windowStart, out: out)
                                } }
                                if ccFirstAny { ccNewOrderHits(isLaneHit: true, riffRank: ccCur, nextRiffRank: ccNextRank, span: ccSpan, advOrd: advOrd) }
                            } else if isEuclideousRow, ccFirstAny, kitLane {
                                ccNewOrderHits(isLaneHit: false, riffRank: 0, nextRiffRank: 0, span: .full, advOrd: advOrd)   // a kit note that lands where the lane doesn't hit (MISSES, a DELAY onto a rest)
                            }
                            // NOTES TAB (2026-10-19, §6.7): a lit note's per-rank octave shift no longer sounds — the closure that read it is gone. `notesVel` below is the notes layer's own
                            // base velocity; the riff note keeps the lane's plain `velocityAbsolute` untouched.
                            let notesVel = UInt8(max(1, min(127, notesVelocity)))   // MIX TAB: the notes layer's OWN velocity (resolved — nil ⇒ VEL + the legacy offset — at the call site)
                            // MERGED, DEDUPED STRIKE SET (Engine rule 2: "at most nine distinct pitches per
                            // hit... fixed-size buffers, no allocation or locking on the audio thread") — a
                            // plain stack local, not a stored ivar: its lifetime is exactly one hit, the same
                            // class of "transient per-tick scratch" as `hitsUpTo`/`ord` themselves just above.
                            // `pitchVel` is the per-pitch velocity sibling (RIFF/NOTES SPLIT): first-insertion-
                            // wins, same as pitch dedup itself, which is what gives "riff wins on a pitch
                            // collision" for free — the riff layer's own `addPitch` call always runs first.
                            var pitches = takeScratch(&hitPitches, count: 9, filledWith: 0)
                            var pitchVel = takeScratch(&hitPitchVel, count: 9, filledWith: 0)
                            defer { hitPitches = pitches; hitPitchVel = pitchVel }
                            var pitchRaw = takeScratch(&hitPitchRaw, count: 9, filledWith: 0)   // ANSWER TRADE: each pitch before this lane's own card-back octave and out-transpose
                            defer { hitPitchRaw = pitchRaw }
                            var pitchRank = takeScratch(&hitPitchRank, count: 9, filledWith: 0)  // MIX ROWS: each pitch's pool rank (see `euclideousPoolRankOf`)
                            defer { hitPitchRank = pitchRank }
                            // MIX TAB (2026-10-18): `pitchGate` is the per-pitch GATE sibling to `pitchVel` — same fixed 9-slot storage, same
                            // first-insertion-wins (so on a collision the RIFF pitch's gate wins, exactly as its velocity already does).
                            var pitchGate = takeScratch(&hitPitchGate, count: 9, filledWith: 0)
                            defer { hitPitchGate = pitchGate }
                            // POLY RIFF: per-pitch ring length in beats for a stretched poly note (0 ⇒ the ordinary gate rule); it travels with its pitch through the AVOID / HOCKET rewrites below.
                            var polyBeats = takeScratch(&hitPitchPolyBeats, count: 9, filledWith: 0.0)
                            defer { hitPitchPolyBeats = polyBeats }
                            // THE NINE PORTS (2026-10-26): each merged pitch leaves on its OWN port — a riff pitch on the lane's RIFF port (`riffBus`), a notes pitch on its NOTES port (`notesBus`). `busOf(j)` is what every
                            // strike/defer below reads in place of the lane-wide `busOverride`. The two layers are independent streams: a notes pitch equal to the riff pitch is NOT dropped — it takes its own slot (the same
                            // pitch on the other port). The scratch holds 9 slots: a riff pitch + up to 8 lit notes; a hit with more distinct pitches (TOP/TOP2 beyond rank 8 on a big held chord) drops the extras, as it always did.
                            var pitchBus = takeScratch(&hitPitchBus, count: 9, filledWith: -1)
                            defer { hitPitchBus = pitchBus }
                            func busOf(_ j: Int) -> UInt8? { j < 9 && pitchBus[j] >= 0 ? UInt8(pitchBus[j]) : nil }
                            // CARD BACKS: a pitch normally leaves on every output its PART is routed to (`partOut`); a notes pitch the riff ALSO strikes on the same hit leaves only on the outputs the riff does not (§2.5) — `pitchOuts[j]`
                            // holds that set (0xFF = the part's own). Nothing here allocates.
                            var pitchOuts = takeScratch(&hitPitchOuts, count: 9, filledWith: 0xFF)
                            defer { hitPitchOuts = pitchOuts }
                            func outsOf(_ j: Int) -> UInt8? { j < 9 && pitchOuts[j] != 0xFF ? pitchOuts[j] : nil }
                            // ANSWER 6.2 / 6.3 — TRADE. `tradeAwayNow`: this lane trades in this phase, so its OWN strikes (computed as usual, captured for its followers) are discarded. `tradePushNow`: the lanes that trade WITH this one and are in
                            // phase B at this hit — each emits this hit's strikes instead, through ITS own MIX stage. A silent hit of this lane (a rest, an AVOID hole) closes those lanes' held notes the way it closes its own.
                            // KIT HOLD EVERY STEP: a held lane's preview is never traded away, nor handed to a partner (it sounds on its own part, every step).
                            let tradeAwayNow = !laneHeld && answerEngaged && lineIndex >= 0 && lineIndex < 4 && (answerTradeBits >> UInt8(lineIndex)) & 1 != 0 && answerPhaseIsB(lane: lineIndex, atBeat: mTickBeat)
                            var tradePushNow: UInt8 = 0
                            if !laneHeld, answerEngaged, lineIndex >= 0, lineIndex < 4 {
                                var cands = answerTraderOf[lineIndex]
                                while cands != 0 {
                                    let x = Int(cands.trailingZeroBitCount); cands &= cands &- 1
                                    if answerPhaseIsB(lane: x, atBeat: mTickBeat) { tradePushNow |= UInt8(1) << UInt8(x) }
                                }
                            }
                            func tradeCloseLegato() {
                                guard tradePushNow != 0 else { return }
                                for x in 0..<4 where tradePushNow & (UInt8(1) << UInt8(x)) != 0 {
                                    reconcileEuclidLegato(lineIndex: x, pitches: [], pitchCount: 0, vels: [], gates: [], tau: mTickBeat, isRatchetThisHit: false, overlapBeats: overlapBeats10ms, busOf: busOf, outsOf: outsOf)
                                }
                            }
                            // NOTES TAB (2026-10-19, §8.3-§8.4): the per-pitch TIE extension — the riff note carries on through every tied rest (`tieExt`), the notes layer's notes only up to
                            // the first tied rest the notes layer strikes on (`tieNotesExt`). `notesPitchMask` bit j marks a pitch the notes layer added (no allocation); `tieOf(j)` is what
                            // every strike below reads.
                            var notesPitchMask: UInt16 = 0
                            var pitchCount = 0
                            // OUT-TRANSPOSE RETIRED (Paul, 2026-11-07): a part's pitch is what `riffResolve` / the notes layer / LISTEN chose — nothing moves it afterwards.
                            // ANSWER TRADE: the parts `addPitch` files a pitch under — this lane's own, except while a TRADE partner's set is being rebuilt from this hit's record (`tradeRebuild`), when they are the partner's.
                            // PER-PART SOLO (MIX v2, 2026-11-05): the part buses (one bit each: 2·lane + part) this window's solo masks silence. 0 with no solo — every `soloPartBits` test below is then false and the hit is built exactly as before.
                            let soloPartBits: Int = isEuclideousRow ? Int(euclideousSoloSilencedPartBits(soloMask: soloMaskNow(snapshot: p.soloMask), partMask: partSoloMaskNow(snapshot: p.partSoloMask))) : 0
                            var addRiffBus = riffBus, addNotesBus = notesBus
                            // ANSWER v2 §6.3 DODGE: the source's latest note (its primary pitch), for stepping an own pitch off that pitch class. nil when PITCH isn't DODGE, no source, or the source has never struck (then DODGE leaves the own note alone). Plain (no closure) — the render path stays allocation-free, and non-DODGE lanes skip it entirely.
                            var dodgeSourceNote: Int? = nil
                            if listenPitch == .dodge, listenSource >= 0, listenSource < 4, listenSource != lineIndex {
                                let c = euclideousEchoCurrent[listenSource].count, lc = euclideousEchoLast[listenSource].count
                                if c > 0, euclideousEchoCurrent[listenSource].pitchCount[c - 1] > 0 { dodgeSourceNote = euclideousEchoCurrent[listenSource].pitches[(c - 1) * 9] }
                                else if lc > 0, euclideousEchoLast[listenSource].pitchCount[lc - 1] > 0 { dodgeSourceNote = euclideousEchoLast[listenSource].pitches[(lc - 1) * 9] }
                            }
                            var riffWithheld = false, stackWithheld = false, landPitchIdx = -1, offBits: UInt16 = 0   // GATE ABS | REL AND OFF: the part had a note here and OFF kept it back; `offBits` = the withheld pitches of a DRUM lane's hit
                            func addPitch(_ v0: Int, vel: UInt8, gate g: Double, notesLayer: Bool = false, heldByRiff: Bool = false, raw: Int? = nil, rank: UInt8? = nil, applyDodge: Bool = true, altOuts: UInt8? = nil) {
                                if !kitLane, notesLayer ? stackOff : riffOff { if notesLayer { stackWithheld = true } else { riffWithheld = true }; return }   // GATE ABS | REL AND OFF §2.8: as a note that fails its CHANCE — everything upstream has moved on
                                guard pitchCount < 9 else { return }
                                var v = v0
                                if applyDodge, listenPitch == .dodge, let src = dodgeSourceNote {   // §6.3: an own pitch sharing the source's pitch class steps to a nearby pool rank of a different class; none in the pool ⇒ the pitch mutes
                                    guard let d = euclideousAnswerDodgeNote(ownNote: v0, sourceNote: src, ownPool: laneNotes(lineIndex)) else { return }
                                    v = d
                                }
                                let bus = Int(notesLayer ? addNotesBus : addRiffBus)
                                for j in 0..<pitchCount where pitches[j] == v && pitchBus[j] == bus {
                                    // HIGHEST VELOCITY WINS (Paul 2026-11-27, generalising KIT SOURCE §3.4): a duplicate pitch on the same part sounds ONCE, at the LOUDER velocity (and carries the louder rank's label). For a DRUM/KIT lane the SOUNDING velocity is base × kitVel(rank) — scaled later at `emitOneOutput` — so compare the EFFECTIVE velocity, not the (equal) base, or the loudest ramp rank would lose. A tie keeps the first (byte-identical); a non-kit lane compares base, as before (DRUM SWAP ferry 2026-11-29 fix — the pre-ferry base-only compare broke DRUM's loudest-rank).
                                    let kitLaneHere = euclideousKit.kitOn(lineIndex)
                                    func effVel(_ baseVel: UInt8, _ r: UInt8) -> Int {
                                        let r = r & 0x0F
                                        guard kitLaneHere, r >= 1 else { return Int(baseVel) }
                                        return Int(euclideousKitScaledVelocity(base: Int(baseVel), kitVel: Int(euclideousKit.vel(lane: lineIndex, rank: Int(r) - 1))) ?? 0)
                                    }
                                    if effVel(vel, rank ?? pitchRank[j]) > effVel(pitchVel[j], pitchRank[j]) {
                                        pitchVel[j] = vel
                                        if let nr = rank, nr & 0x0F >= 1 { pitchRank[j] = nr | (nr >> 4 == 0 ? pitchRank[j] & 0xF0 : 0) }
                                    }
                                    return
                                }
                                var outs: UInt8 = 0xFF
                                if let ao = altOuts {   // ALT §3.1: the alt emitter mask REPLACES the part's mask for this hit (0 = a rest: no note-on on any output or ALL; the pitch is still added, so the walk advances §3.1). The narrowing/dedup below is a main-routing nicety the explicit alt set supersedes.
                                    outs = ao & 0x0F
                                } else if notesLayer {   // §2.5: a notes pitch the riff strikes on this hit too (or is HOLDING through a tied rest) leaves only on the outputs the riff does not use; none left ⇒ the duplicate is dropped, as it always was
                                    // PER-PART SOLO: a riff part the solo silences strikes nothing, so a notes pitch is never deduped against its copy (the silenced copy leaves the set below)
                                    let riffSoloSilenced = soloPartBits & Int(addRiffBus) != 0
                                    var riffHas = heldByRiff && !riffSoloSilenced, riffIdx = -1
                                    if !riffHas && !riffSoloSilenced { for j in 0..<pitchCount where pitches[j] == v && pitchBus[j] == Int(addRiffBus) { riffHas = true; riffIdx = j; break } }
                                    if riffHas {
                                        let notesOuts = partOut[addNotesBus.trailingZeroBitCount] & 0x0F, riffOuts = partOut[addRiffBus.trailingZeroBitCount] & 0x0F
                                        // HIGHEST VELOCITY WINS (Paul 2026-11-27): a notes pitch the riff already plays on the SAME outputs is absorbed into the riff note, which takes the louder of the two velocities (a riff HELD from an earlier hit — riffIdx < 0 — keeps its velocity).
                                        if notesOuts & riffOuts != 0 { if notesOuts & ~riffOuts == 0 {
                                            if riffIdx >= 0, vel > pitchVel[riffIdx] { pitchVel[riffIdx] = vel }
                                            if riffIdx >= 0, !kitLane, pitchRank[riffIdx] >> 4 == 0, let r = rank, (1...8).contains(r) { pitchRank[riffIdx] |= r << 4 }   // STACK LIGHTS: one note goes out, and it is the stack's as well: its cell lights
                                            return
                                        }; outs = notesOuts & ~riffOuts }
                                    }
                                }
                                pitches[pitchCount] = v; pitchVel[pitchCount] = vel; pitchGate[pitchCount] = g; pitchRaw[pitchCount] = raw ?? v
                                let autoRank = rank ?? euclideousPoolRankOf(laneNotes(lineIndex), note: raw ?? v)   // MIX ROWS: the pool rank this pitch was chosen from (a TRADE rebuild passes the sender's)
                                pitchRank[pitchCount] = autoRank > 0 ? autoRank : UInt8(max(1, min(8, thisLaneCount)))   // every strike names a rank (1…8); a note struck from a now-released pool (empty) would otherwise name none — fall back to the pool size. Roll-only, so MIDI / golden / fingerprints are unchanged.
                                if notesLayer { notesPitchMask |= UInt16(1) << UInt16(pitchCount) }
                                pitchBus[pitchCount] = bus
                                pitchOuts[pitchCount] = outs
                                pitchCount += 1
                            }
                            // RIFF LAYER — unchanged mechanics (walk→rank→LEAP→INVERT→TRANSPOSE→MIRROR/CLIMB→
                            // riffResolve, identical to the retired fork below), but now contributes a SINGLE
                            // pitch into the shared merge instead of striking on its own. `hadRiffNote`/
                            // `riffRank`/`riffNote` feed the hit-wide mask representative + NOTE VIEW's
                            // primary/+n convention below. `tieExt` (TIE's forward gate-length extension) is
                            // computed from WHEREVER the riff lands (rest or real rank) and shared by every
                            // pitch in the final merged strike, per "every note in a hit shares the hit's
                            // velocity and gate."
                            var hadRiffNote = false
                            var riffRank = 0, riffNote = 0
                            var tieExt = 0.0
                            var tieNotesExt = 0.0   // NOTES TAB: how far the notes layer's notes carry on through tied rests (≤ tieExt); see `notesPitchMask`
                            /// What kind of rest ended the riff layer's work this hit: 0 = none, 1 = a SKIP-like rest (SKIP, or REPEAT with no note to repeat), 2 = a tied rest. NOTES TAB (§8.1-§8.3):
                            /// a rest no longer ends the hit by itself — the notes layer may still strike on it; only when it plays nothing does the hit end exactly as it used to.
                            var restEnd = 0
                            var scrubNaturalRawRank = -1   // Scrub §3.5: ≥0 ⇒ a riff hold is active this hit; the NATURAL column's written rank (the held riff pitch tracks the natural note so a post-release TIE carries what it would have)
                            func tieOf(_ j: Int) -> Double { (notesPitchMask >> UInt16(j)) & 1 != 0 ? tieNotesExt : tieExt }
                            func nvRiffLead() -> Int { var n = 0; while hadRiffNote && n < pitchCount && (notesPitchMask >> UInt16(n)) & 1 == 0 { n += 1 }; return n }   // the leading riff pitches of the hit (NOTE VIEW's convention: the riff's first)
                            // RING (2026-11-13): the stack layer's note length = the beat gap to the first hit of the NEXT walk cycle, so every stack note struck in this pass clears together there (a sustain pedal held for the pass). A FULL override of the notes GATE / TIE (Paul). Computed once per hit; 0 ⇒ off ⇒ byte-identical. The walk cycle is `walkPeriod × EVERY` riff hits; `advOrd` advances every hit, so the boundary always exists.
                            var ringLenBeats: Double = 0
                            if notesRing && isEuclideousRow {
                                let cyclePeriod = max(1, euclideousFXWalkPeriod(dir: riffDir, length: riffLength, stride: riffStride) * max(1, riffAdvanceEvery))
                                let hitsToGo = cyclePeriod - Int(advOrd % Int64(cyclePeriod))   // 1…cyclePeriod riff hits to the next cycle start
                                ringLenBeats = euclideousNextChainHitGapBeats(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick,
                                                                              cap: min(4096, cycleLen * (cyclePeriod + 2)), chains: chains, legacySpanBeats: ladderSpanBeats, timing: hitTiming, hitsAhead: hitsToGo)
                            }
                            /// GATE TAB §2.3: pitch j's part's gate length this hit (beats; ∞ = NEXT); `gateAltOf` — its part's ALT GATE is on this hit (Paul 2026-12-09: kept, as built).
                            var modeRiffLen = 0.0, modeStackLen = 0.0   // GATE ABS | REL AND OFF: each such part's whole length this hit (beats), set once the hit's notes are known
                            func modeOf(_ j: Int) -> Bool { ((notesPitchMask >> UInt16(j)) & 1 != 0 ? stackMode : riffMode) && !gateAltOf(j) }   // ALT GATE keeps its own length (Addendum A.2)
                            func modeLenOf(_ j: Int) -> Double { polyBeats[j] > 0 ? polyBeats[j] : ((notesPitchMask >> UInt16(j)) & 1 != 0 ? modeStackLen : modeRiffLen) }
                            /// §2.7 RATCH: strike `start` beats into the hit, `slot` to the next.
                            func modeStrike(_ j: Int, start: Double, slot: Double, last: Bool) -> Double {
                                let st = (notesPitchMask >> UInt16(j)) & 1 != 0
                                return max(minGateBeats5ms, euclideousGateModeStrikeBeats(abs: st ? modeStackAbs : modeRiffAbs, value: st ? modeStackV : modeRiffV, tempo: tempo, whole: modeLenOf(j), start: start, slot: slot, last: last))
                            }
                            func gateLenOf(_ j: Int) -> Double { modeOf(j) ? modeLenOf(j) : ((notesPitchMask >> UInt16(j)) & 1 != 0 ? gateLenNotes : gateLenRiff) }
                            func gateAltOf(_ j: Int) -> Bool { ((notesPitchMask >> UInt16(j)) & 1 != 0 ? altNotesGate : altRiffGate) != nil }
                            func altGateOf(_ j: Int) -> Double { ((notesPitchMask >> UInt16(j)) & 1 != 0 ? altNotesGate : altRiffGate) ?? 0 }   // GATE TAB (review): the ALT GATE share itself (the hidden MIX GATE is never read)
                            /// A pitch's length. GATE TAB (Paul 2026-12-09): RING, POLY and TIE keep their built lengths (a gate share × a segment becomes min(gate length, segment))
                            /// and are exempt from the ending rule; an ALT GATE hit keeps the built share × gap; every other note is the gate length, floored at MIN NOTE, and its
                            /// part's next note ends it (§2.4). Sets `euclideousStrikeEndsOnNext` for the strike it is computed for.
                            /// SAME-NOTE GAP under the GATE TAB (Paul 2026-12-09, review): a plain note that would run up to the next hit — where the same key strikes again and "the next note ends
                            /// the last" would put its off and the new on in ONE host buffer — ends the guard's gap early instead. The RIFF layer knows its next pitch (the one-hit walk lookahead,
                            /// `sameNoteRiffGateCap`); the STACK layer replays its lit notes and a DRUM lane's ranks share drum notes, so any such note reaching the next hit is treated as a repeat.
                            /// Shorten-only; guard off ⇒ untouched.
                            func sameNoteCapped(_ j: Int, _ len: Double) -> Double {
                                guard isEuclideousRow, p.euclideousSameNoteGuard, nextHitGapBeats > 1e-9 else { return len }
                                let span = nextHitGapBeats * rateStepScale
                                if (notesPitchMask >> UInt16(j)) & 1 == 0 && !kitLane { return sameNoteRiffGateCap < 1 ? min(len, span * sameNoteRiffGateCap) : len }   // a DRUM lane's ranks share drum notes, so its main part is treated like the stack below
                                let g = euclideousSameNoteGuardGapBeats(windowBeats: windowBeats, nextHitGapBeats: span, tempo: tempo)
                                return g > 0 && len > span - g ? max(0, span - g) : len
                            }
                            func gateBeatsOf(_ j: Int) -> Double {
                                if ringLenBeats > 0, (notesPitchMask >> UInt16(j)) & 1 != 0 { euclideousStrikeEndsOnNext = false; return ringLenBeats }   // RING: the stack note rings to the next walk-cycle boundary
                                if polyBeats[j] > 0 { euclideousStrikeEndsOnNext = false; return polyBeats[j] }   // a poly note's own length
                                if modeOf(j) { euclideousStrikeEndsOnNext = false; return max(minGateBeats5ms, modeLenOf(j)) }   // GATE ABS | REL AND OFF §2.4: its own length; the part's later notes don't end it
                                let t = tieOf(j)
                                if gateAltOf(j) { euclideousStrikeEndsOnNext = t <= 0; return gateBeatsWithTie(pitchGate[j], t) }   // ALT GATE: as built
                                let len = gateLenOf(j)
                                if t > 0 { euclideousStrikeEndsOnNext = false; return max(minGateBeats5ms, nextHitGapBeats * rateStepScale + min(len, t * rateStepScale)) }   // (review: FILL scales the tied span, never the fixed gate length)   // TIE: the gap up to the tied hit + min(gate length, the tied span)
                                euclideousStrikeEndsOnNext = true
                                return max(minGateBeats5ms, sameNoteCapped(j, len))
                            }
                            var wipeColumn: Int8 = -1, wipeRankOut: Int8 = -1
                            var wipeCellColumn: Int8 = -1, repeatedColumn: Int8 = -1   // RESTART TILES: the column whose NOTE struck (the REPEAT lookback's column on a REPEAT hit, else the hit's own)
                            // FX RETIRED (Paul, 2026-11-07): none of the FX tab's rows reaches a hit — VEL / GATE / NOTE / TIE / RATCH / CC are gone from the render path.
                            /// A column's WRITTEN rank at a beat (the grid, or the looper's effective rank) — what 6.1's "rest hit" and 6.4's count read.
                            func writtenRankAt(_ column: Int, _ beat: Double) -> Int {
                                if polyOn { return p.polyRiff.topTriggerRank(column, polyTrig) }
                                return euclideousLooperEffectiveRank(column: column, beat: beat, liveGrid: euclideousLiveGridRanksForHit,
                                                               active: p.euclideousLooperActive, startBeat: p.euclideousLooperStartBeat,
                                                               passes: p.euclideousLooperPasses, startRanks: p.euclideousLooperStartRanks,
                                                               events: p.euclideousLooperEvents, beatsPerBar: beatsPerBar)
                            }
                            // TIE (ON REST): the held length comes from the shared core's lookahead (`euclideousChainTieExtensions`) — each future hit is evaluated with its own rhythm /
                            // melody origins, so the answer agrees with what the walk will really read there, across a restart or a window boundary. The rank at a future hit is read at
                            // THAT hit's beat (the looper's snapshot). FX TAB: a TIE-row hit is a tied hit whatever the lane's own ON REST is, so the lookahead also runs for a lane with TIE
                            // cells; a REST ties only while ON REST is TIE (`restTies`), an FX-tied real-rank hit is decided by the shared `euclideousFXApply` at that hit's beat.
                            // NOTES TAB (§8.4): it answers twice — the riff note's extension, and how far the notes layer's notes carry on (`notesStrikes` is the notes layer's own decision at
                            // each tied rest it scans).
                            func tieLookaheads(hasNotesStrikes: Bool, notesStrikes: (_ isRest: Bool, _ tick: Int64) -> Bool) -> (riff: Double, notes: Double) {   // non-escaping: no heap context for what the caller's closure captures
                                guard riffOnRest == .tie else { return (0, 0) }
                                return euclideousChainTieExtensionsCore(
                                    buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick, chains: chains,
                                    legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep,
                                    riffDir: riffDir, stride: riffStride, length: riffLength, rotate: riffRotate, seed: seed, every: riffAdvanceEvery,
                                    bound: min(64, euclideousFXWalkPeriod(dir: riffDir, length: riffLength, stride: riffStride) * max(1, riffAdvanceEvery)),
                                    restTies: riffOnRest == .tie,
                                    fxTie: { _, _, _ in false },
                                    timing: hitTiming,
                                    rankAt: { column, beat in
                                        euclideousLooperEffectiveRank(column: column, beat: beat, liveGrid: euclideousLiveGridRanksForHit,
                                                                       active: p.euclideousLooperActive, startBeat: p.euclideousLooperStartBeat,
                                                                       passes: p.euclideousLooperPasses, startRanks: p.euclideousLooperStartRanks,
                                                                       events: p.euclideousLooperEvents, beatsPerBar: beatsPerBar)
                                    },
                                    hasNotesStrikes: hasNotesStrikes, notesStrikes: notesStrikes)
                            }
                            // LISTEN/SHADOW (§6): REPLACES the riff+lit-notes layers below entirely — "the
                            // lane's own riff and lit notes are ignored." Resolves the partner's own most
                            // recent real hit (sticky, matching the UI's own marker — "(My interpretation)"
                            // of "the note under the partner's walk arrow at that moment," since the arrow
                            // itself is sticky, not instantaneous), then shifts by INTERVAL (a pool-rank
                            // shift, BEFORE the fold) and OCT (combined with the partner's OWN riffOctave in
                            // one `riffResolve` call, so a rank pushed out of the pool by INTERVAL folds by
                            // octave exactly once, not twice). "If the partner's riff is off, the shadow is
                            // silent" / "if the partner's arrow is on a rest, the shadow rests too" both
                            // fall out of `euclideousListenPartnerNoteAt` returning nil (riff off is checked
                            // explicitly; a genuinely silent partner — never yet struck a real note within
                            // the bounded backward scan — is indistinguishable from "resting" and both
                            // correctly produce silence here).
                            // LISTEN REBUILT §4 (SHADOW/ECHO): REPLACE the riff+lit-notes layers below
                            // entirely — both read the SOURCE's own captured STRIKE (§1.3), not a fresh
                            // partner-note lookup: SHADOW takes its MOST RECENT strike (sticky — nothing
                            // yet this run leaves the hit silent, §4.1); ECHO takes the strike ranked `j`
                            // (this FOLLOWER's own hit count so far, §4.2/§9.6) against the source's
                            // current cycle if it's reached that rank yet, else its last completed one.
                            // Every resulting pitch moves by INTERVAL/OCTAVE (§6). The source's strike was
                            // captured for EVERY lane, every hit, at the identical point in its OWN
                            // pipeline (below) — so a chain (this lane's source following a THIRD lane)
                            // just works, and a muted/solo-silenced source still drives this (§5.2).
                            // ANSWER v2 (2026-11-06): MIRROR joins the SHADOW branch — it takes the SAME source strike SHADOW would, then flips each note's rank in the source pool (N+1−r, §6.2) BEFORE INTERVAL/OCTAVE; an empty source pool mutes that pitch.
                            let shadowOrEchoValid = (listenPitch == .shadow || listenPitch == .echo || listenPitch == .mirror) && listenSource >= 0 && listenSource < 4 && listenSource != lineIndex
                            if shadowOrEchoValid, !kitLane {   // DRUM LANE STRIP (ferry 2026-12-01 fix): a DRUM lane IGNORES a PITCH follow (SHADOW/ECHO/MIRROR) — it plays its own drum (DRUM PRODUCE, on its own rhythm), never the source's melodic pitch. Without `!kitLane`, the follower's melodic note was struck onto the kit lane's riff bus AND the drum note was added (double, and a melodic pitch on a drum).
                                let notesBefore = pitchCount
                                func strikeFrom(_ cycle: EuclideousEchoCycle, _ idx: Int) {
                                    cycle.forEachPitch(idx) { note, srcRank in
                                        var src = note, rank: UInt8? = srcRank == 0 ? nil : srcRank   // MIX ROWS: the SOURCE lane's rank (an empty own pool names none)
                                        if listenPitch == .mirror {
                                            guard let m = euclideousAnswerMirrorNote(sourceNote: note, pool: cycle.pool, count: cycle.poolCount) else { return }   // §6.2: empty source pool mutes this pitch
                                            src = m; rank = nil   // the mirrored note is a source-pool note at a different rank; no chip highlight (device-owed)
                                        }
                                        let moved = euclideousListenMoveByInterval(note: src, interval: listenInterval, octave: listenOctave,
                                                                                    keyRoot: p.euclideousChordKeyRoot, scaleIntervals: p.euclideousChordKeyTones)
                                        addPitch(moved, vel: UInt8(altRiffVel), gate: altRiffGate ?? gate, raw: moved, rank: rank, altOuts: altRiffOut)   // ALT: a SHADOW/ECHO follower is the riff part — VEL/GATE/OUT apply; OCT does not (its pitch is already moved by listenOctave, not the part octave)
                                    }
                                }
                                if listenPitch == .shadow || listenPitch == .mirror {
                                    if euclideousEchoCurrent[listenSource].count > 0 { strikeFrom(euclideousEchoCurrent[listenSource], euclideousEchoCurrent[listenSource].count - 1) }
                                    else if euclideousEchoLast[listenSource].count > 0 { strikeFrom(euclideousEchoLast[listenSource], euclideousEchoLast[listenSource].count - 1) }
                                } else {
                                    let j = euclideousEchoFollowerJ[lineIndex]
                                    switch euclideousListenEchoIndex(j: j, currentCount: euclideousEchoCurrent[listenSource].count, lastCount: euclideousEchoLast[listenSource].count) {
                                    case .current(let idx): strikeFrom(euclideousEchoCurrent[listenSource], idx)
                                    case .last(let idx): strikeFrom(euclideousEchoLast[listenSource], idx)
                                    case .rest: break
                                    }
                                    euclideousEchoFollowerJ[lineIndex] += 1
                                }
                                if pitchCount > notesBefore { hadRiffNote = true; riffRank = thisLaneCount; riffNote = pitches[notesBefore] }
                            } else if riffOn, !kitLane, thisLaneCount > 0, polyOn, !riffSourceRest {   // RIFF SOURCE §7.3: a reader with no source hit rests (no riff note, no on-rest). DRUM LANE STRIP (2026-12-01): a drum lane does NOT gather the riff — the DRUM PRODUCE block synthesises its note (§1.3).
                                // POLY RIFF (2026-10-29): the walk lands on one column of the 16-column grid and EVERY note that starts there strikes — each through the same INVERT → TRANSPOSE → `riffResolve` → out-transpose →
                                // `addPitch` steps as a MONO note (lowest rank first, so pitch 0 is "the riff note" for NOTE VIEW's primary / +n convention). A note rings for its LENGTH in walk steps from this hit
                                // (`euclideousPolyRingBeats`; length 1 is exactly MONO's `gate × gap to the next hit`); the FX tab is off and ON REST is SKIP — no start ⇒ a SKIP-like rest hit. A note moved below rank 1 by
                                // TRANSPOSE is dropped (as MONO's would be a rest). The mask's rank modes are dead on this row, so there is no MIRROR / LEAP / CLIMB here.
                                let polyMask = p.polyRiff.triggerMask(playedStep, polyTrig)
                                // ONE scan of the lane's next hits serves every note of the hit (`euclideousPolyHitTimes`); under ADV STEP the ring is plain time (`euclideousPolyRingBeatsStep`, which looks for a melody restart tick itself).
                                var scanFound = 0, scanRestart = 0
                                if !riffAdvanceStep {
                                    var maxAhead = 0
                                    var mk = 1
                                    while mk <= EuclideousPolyMetrics.ranks {
                                        if polyMask & (UInt8(1) << UInt8(mk - 1)) != 0 { maxAhead = max(maxAhead, euclideousPolyHitsAhead(len: p.polyRiff.triggerLength(col: playedStep, rank: mk, polyTrig), every: riffAdvanceEvery)) }
                                        mk += 1
                                    }
                                    if maxAhead > 0 {
                                        var times = takeScratch(&polyHitTimes, count: 130, filledWith: 0.0)
                                        let r = euclideousPolyHitTimes(maxHits: min(129, maxAhead + 1), times: &times, buf: euclidBuf, eN: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick, chains: chains,
                                                                       legacySpanBeats: ladderSpanBeats, timing: hitTiming)
                                        scanFound = r.found; scanRestart = r.restartIndex
                                        polyHitTimes = times
                                    }
                                }
                                var rk = 1
                                while rk <= EuclideousPolyMetrics.ranks {
                                    if polyMask & (UInt8(1) << UInt8(rk - 1)) != 0 {
                                        let invRank = riffInvert ? 9 - rk : rk
                                        let rank = invRank + melodyTranspose
                                        // GRID CHANCE (2026-11-22): POLY riff is thinned too — each started note rolls on its rank (`rk`) and column (`playedStep`). Column chance covers positions 0…7 (riffColumn is 8-wide; 8…15 pass — grid chance's position axis is a MONO 8-column concept); rank chance is full. All 100 ⇒ byte-identical.
                                        // GRID CHANCE amd 2 §1: roll + flash event (rank `rk`, column `playedStep`), pushed when the set axis is < 100; `.pass` is `euclideousRiffGridChancePasses` verbatim, so the gate is byte-identical.
                                        let gcRoll: (pass: Bool, event: GridChanceEvent?) = rank >= 1 ? euclideousGridChanceRiffRoll(lane: lineIndex, step: advOrd, rank: rk, column: playedStep, onBeat: mTickBeat, model: p.gridChance) : (false, nil)
                                        if let ev = gcRoll.event { gridChanceEventRing.push(ev) }
                                        if rank >= 1, gcRoll.pass, riffOff { riffWithheld = true }   // GATE ABS | REL AND OFF §2.8
                                        else if rank >= 1, gcRoll.pass, let note0Raw = riffResolve(rank: rank + euclideousFillRankOffsetNow, oct: altRiffOct, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) {   // FILL §2.5: the rank climb (0 off a fill) · ALT §3.1: altRiffOct = riffOctave unless the OCT pill overrides this hit
                                            let note0 = note0Raw
                                            let len = p.polyRiff.triggerLength(col: playedStep, rank: rk, polyTrig)
                                            var ringBeats = riffAdvanceStep
                                                ? euclideousPolyRingBeatsStep(len: len, every: riffAdvanceEvery, gate: altRiffGate ?? gate, nextHitGapBeats: nextHitGapBeats, sub: sub, minGateBeats: minGateBeats5ms, lenBeats: altRiffGate == nil ? gateLenRiff : .nan,
                                                                              scan: len > 1 && chains.hasMelodyRestarts
                                                                                  ? EuclideousPolyStepRestartScan(buf: euclidBuf, eN: eN, dir: eDir, cycleLen: cycleLen, tick: tick, chains: chains, legacySpanBeats: ladderSpanBeats) : nil)
                                                : euclideousPolyRingFromTimes(hitsAhead: euclideousPolyHitsAhead(len: len, every: riffAdvanceEvery), gate: altRiffGate ?? gate, nextHitGapBeats: nextHitGapBeats, minGateBeats: minGateBeats5ms, lenBeats: altRiffGate == nil ? gateLenRiff : .nan,
                                                                              times: polyHitTimes, found: scanFound, restartIndex: scanRestart)
                                                if riffMode, altRiffGate == nil {   // GATE ABS | REL AND OFF: the note's own LENGTH, then the row's share of its last gap (a tie's rule, §2.3)
                                                    let ahead = euclideousPolyHitsAhead(len: len, every: riffAdvanceEvery)
                                                    let g = modeGap(second: false, holdHits: riffAdvanceStep ? 0 : ahead, holdSteps: riffAdvanceStep ? ahead : 0)
                                                    ringBeats = max(minGateBeats5ms, euclideousGateModeBeats(abs: modeRiffAbs, value: modeRiffV, tempo: tempo, tied: g.tied, gap: g.gap))
                                                }
                                            // SAME-NOTE GAP GUARD is MONO-only (v1): POLY's own length model (`polyBeats` / the roll's prediction) is a separate derivation, so shortening a poly ring here would diverge from the LANES roll. POLY same-pitch repeats are left to the host-buffer fix; the seeded-POLY ≡ MONO invariant is tested with the guard OFF.
                                            let at = pitchCount
                                            addPitch(note0, vel: UInt8(altRiffVel), gate: altRiffGate ?? gate, raw: note0Raw - 12 * altRiffOct, rank: kitLane ? UInt8(clamping: max(1, min(8, rk))) : nil, altOuts: altRiffOut)   // ALT §3.1: alt VEL/GATE/OCT/OUT (defaults = main); `raw` subtracts the SAME octave the pitch was resolved with. KIT/DRUM: name the pool rank `rk` (a DRUM lane's identical pool notes would otherwise collapse to rank 1 — see the MONO call)
                                            if pitchCount == at {   // folded onto a pitch this hit already strikes (a pool smaller than the ranks): the LONGER of the two rings stands
                                                for j in 0..<pitchCount where pitches[j] == note0 && pitchBus[j] == Int(riffBus) { polyBeats[j] = max(polyBeats[j], ringBeats) }
                                            }
                                            if pitchCount > at {
                                                polyBeats[at] = ringBeats
                                                if !hadRiffNote {
                                                    hadRiffNote = true; riffRank = rank; riffNote = note0
                                                    if invRank >= 1 && invRank <= 8 { wipeColumn = Int8(playedStep); wipeRankOut = Int8(invRank); wipeCellColumn = Int8(playedStep) }
                                                }
                                            }
                                        }
                                    }
                                    rk += 1
                                }
                                if !hadRiffNote { restEnd = 1 }
                            } else if riffOn, !kitLane, thisLaneCount > 0, !riffSourceRest {   // RIFF SOURCE §7.3: a reader with no source hit rests (no riff note, no on-rest). DRUM LANE STRIP (2026-12-01): a drum lane does NOT gather the riff (§1.3).
                                let naturalLeapStep = (maskedChancePassed && mm.modeResolved == .leap)
                                    ? (((playedStep + mm.leapStepsResolved) % riffLength) + riffLength) % riffLength
                                    : playedStep
                                // Scrub §3 + RIBBON PARTS §3.1/§3.2: substitute the column / rank under a riff hold — but ONLY for a lane whose RIFF part is INCLUDED (riffOn AND riffLanes[n]). Defaults ⇒ every lane included ⇒ the hold applies as the scrub ferry did (byte-identical). An excluded part reads its natural column + its cell's rank.
                                let riffPartIncluded = p.ribbon.riffLaneIncluded(lineIndex)
                                let scrubRiffColGated = (riffPartIncluded && scrubRiffColNow != 0) ? scrubRiffColNow : 0
                                let scrubRiffRankGated = (riffPartIncluded && scrubRiffRankNow != 0) ? scrubRiffRankNow : 0
                                // RIBBON SETTINGS §6.7: a TUTTI fire substitutes the fire rank the same way a rank hold does — at the hit's NATURAL column, on rest columns too — but a scrub rank hold beats it (§6.9). mTickBeat is the hit's musical beat, the fire table's key.
                                let tuttiRiffRank = (riffPartIncluded && scrubRiffRankGated == 0) ? tuttiFireRankAt(beat: mTickBeat, slot: lineIndex * 2) : 0
                                let effRiffRankHold = scrubRiffRankGated != 0 ? scrubRiffRankGated : tuttiRiffRank
                                let scrubHit = euclideousRiffHitSource(naturalColumn: naturalLeapStep + 1,
                                                                       rawRankAtColumn: { c in (c - 1) >= 0 && (c - 1) < ranks.count ? ranks[c - 1] : 0 },
                                                                       columnHold: scrubRiffColGated == 0 ? nil : scrubRiffColGated,
                                                                       rankHold: effRiffRankHold == 0 ? nil : effRiffRankHold)
                                let riffHoldActive = scrubRiffColGated != 0 || effRiffRankHold != 0
                                if riffHoldActive { scrubNaturalRawRank = naturalLeapStep < ranks.count ? ranks[naturalLeapStep] : 0 }   // §3.5: for the post-release TIE carry, below
                                let leapStep = scrubHit.column - 1   // the DISPLAY/strike column (the held column, or the natural one)
                                let rawRank = scrubHit.rank          // the effective written rank (0 = rest)
                                // RIFF WALK ferry §5-6: factored into a re-enterable function so REPEAT (§6) can feed a DIFFERENT
                                // (borrowed) raw rank through the exact same invert/offset/transpose/mask-mode/riffResolve pipeline a
                                // normal hit uses, "exactly as if it had read that column" (§6.3) — `leapStep` (the hit's OWN column,
                                // for wipeColumn/mask LEAP) is never substituted, only the rank is. Bounded recursion: REPEAT's lookback
                                // only ever returns a column whose own rank is >= 1, so the recursive call can itself recurse at most
                                // zero further times (it never re-enters `.repeatLast`'s own rest branch).
                                // Returns true when the WHOLE hit must abort here (SKIP/TIE/REPEAT-not-found) —
                                // the lit-notes layer below must NOT run either (a `return` inside this nested
                                // func only exits the func itself, so the caller must re-propagate the signal).
                                @discardableResult
                                func strikeRiffRawRank(_ rr: Int, repeating: Bool = false) -> Bool {
                                    // GRID CHANCE (2026-11-22, §2.1): decided HERE, on the PLAYED rank (`rr`, before octave/transpose) and the column READ (the repeated column under REPEAT, §6.3; else the hit's own `leapStep`), so the
                                    // mask-CLIMB offset and the FILL-FLAT latch below still advance "as if played" (§2.5) when the note is silenced, and a REPEAT-on-rest re-strike is gated on its repeated rank/column (not skipped). A rest (`rr < 1`) has
                                    // no note to thin. A fail silences only the note-on (no `addPitch`, no light) and sets `restEnd = 1` so a held/legato note closes. All 100 (the default) ⇒ `chancePass` is always true ⇒ byte-identical.
                                    // GRID CHANCE amd 2 §1: roll + flash event on the PLAYED rank `rr` and the column read (REPEAT's repeated column, else `leapStep`); `.pass` is `euclideousRiffGridChancePasses` verbatim. A rest (rr < 1) rolls nothing.
                                    let gcRoll: (pass: Bool, event: GridChanceEvent?) = rr < 1 ? (true, nil) : euclideousGridChanceRiffRoll(lane: lineIndex, step: advOrd, rank: rr, column: repeating ? Int(repeatedColumn) : leapStep, onBeat: mTickBeat, model: p.gridChance)
                                    if let ev = gcRoll.event { gridChanceEventRing.push(ev) }
                                    let chancePass = gcRoll.pass && !riffOff   // OFF: as a failed roll (§2.8)
                                    let invRank = (riffInvert && rr >= 1) ? (9 - rr) : rr
                                    let transposedRank = invRank >= 1 ? invRank + melodyTranspose : invRank
                                    var rank = transposedRank
                                    if maskedChancePassed && rank >= 1 {
                                        switch mm.modeResolved {
                                        case .mirror:
                                            rank = 9 - rank
                                        case .climb:
                                            let bound = max(1, thisLaneCount) * (mm.climbRangeResolved == .wrap2 || mm.climbRangeResolved == .bounce2 ? 2 : 1)
                                            var off = euclideousMaskClimbOffset[lineIndex] + mm.climbStepResolved
                                            switch mm.climbRangeResolved {
                                            case .wrap1, .wrap2: if off >= bound || off <= -bound { off = 0 }
                                            case .bounce1, .bounce2:
                                                if off < -bound { off = -bound - (off + bound) }
                                                else if off > bound { off = bound - (off - bound) }
                                            }
                                            euclideousMaskClimbOffset[lineIndex] = off
                                            rank += off
                                        default: break
                                        }
                                    }
                                    if rank < 1 {
                                        // Scrub §3.2/§3.3: a rest under a riff hold is just a rest — no SKIP/FILL/TIE/REPEAT treatment.
                                        if riffHoldActive { restEnd = 1; return false }
                                        // REST. NOTES TAB (2026-10-19, §8): a rest hit no longer ends the hit by itself — the NOTES layer may still strike on it (WHEN RESTS, §8.1-§8.3),
                                        // so each outcome now just says what KIND of rest this is (`restEnd`) and the hit goes on to the notes layer below; only when that plays nothing does
                                        // the hit end exactly as it used to (the old SKIP / tied-rest exits live right after the notes layer):
                                        //   SKIP (and FILL, which decodes as SKIP) — the riff stays silent (restEnd 1);
                                        //   TIE — no new riff note, the riff note from before carries on (restEnd 2);
                                        //   REPEAT — the nearest earlier non-rest column's note again, fed through this SAME function "exactly as if it had read that column" (§6.3);
                                        //   none found — as SKIP (§6.2).
                                        switch riffOnRest {
                                        case .skip, .fill:
                                            restEnd = 1
                                        case .tie:
                                            restEnd = 2
                                        case .repeatLast:
                                            // `repeating`: the repeated rank came back through the transforms below 1 again (a negative TRANSPOSE can do that) — treat it as SKIP rather than
                                            // looking the same column up again forever.
                                            let bpb = beatsPerBar   // capture locally so the hoisted closure needs no explicit self
                                            let repeatRankAt: (Int, Double) -> Int = { column, beat in
                                                euclideousLooperEffectiveRank(column: column, beat: beat, liveGrid: euclideousLiveGridRanksForHit,
                                                                               active: p.euclideousLooperActive, startBeat: p.euclideousLooperStartBeat,
                                                                               passes: p.euclideousLooperPasses, startRanks: p.euclideousLooperStartRanks,
                                                                               events: p.euclideousLooperEvents, beatsPerBar: bpb)
                                            }
                                            // RIFF SOURCE §7.6: a READER repeats the nearest earlier BORROWED column with a note (its own walk is inert); an own lane uses the normal ordinal lookback.
                                            let found = riffSrcLane >= 0
                                                ? euclideousReaderRepeatLookback(clocks: euclideousRiffClocks, readerLane: lineIndex, source: riffSrcLane, thisBeat: mTickBeat, rankAt: repeatRankAt)
                                                : euclideousRiffRepeatLookback(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick, chains: chains,
                                                                               legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep,
                                                                               riffDir: riffDir, stride: riffStride, length: riffLength, rotate: riffRotate, seed: seed, every: riffAdvanceEvery,
                                                                               thisBeat: mTickBeat, rankAt: repeatRankAt)
                                            guard !repeating, let found else {
                                                restEnd = 1
                                                return false
                                            }
                                            repeatedColumn = Int8(found.column)
                                            return strikeRiffRawRank(found.rank, repeating: true)
                                        }
                                    } else if euclideousFillNotesNow == 0, let note0Raw = riffResolve(rank: rank + euclideousFillRankOffsetNow, oct: altRiffOct, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) {   // FILL §2.5: the rank climb (0 off a fill) · ALT §3.1: altRiffOct = riffOctave unless the OCT pill overrides this hit
                                        if !chancePass { restEnd = 1; if gcRoll.pass { riffWithheld = true } }   // GRID CHANCE: silenced — no note, no light; the walk / CLIMB already advanced; restEnd 1 closes any held legato (§2.7)
                                        else {
                                        let note0 = note0Raw
                                        hadRiffNote = true
                                        riffRank = rank; riffNote = note0
                                        // SAME-NOTE GAP GUARD: cap the gate so the off clears the identical next on — but ONLY for a real re-strike. At gate 1.0 the same pitch is held as one immortal legato voice (no off between repeats, so nothing for a host to merge); capping it below 1.0 would wrongly turn the hold into a re-strike.
                                        let rg0 = altRiffGate ?? gate   // ALT §3.1: alt GATE replaces MIX GATE (the same-note cap still applies on top)
                                        addPitch(note0, vel: UInt8(altRiffVel), gate: rg0 < 1.0 ? min(rg0, sameNoteRiffGateCap) : rg0, raw: note0Raw - 12 * altRiffOct, rank: kitLane ? UInt8(clamping: max(1, min(8, rank))) : nil, altOuts: altRiffOut)   // FIRST, so index 0 is reliably "the riff note" for NOTE VIEW's primary/+n convention. KIT/DRUM: name the WALK rank (not the pool-nearest rank — a DRUM lane's pool notes are identical, so euclideousPoolRankOf would collapse every hit to rank 1 and the velocity ramp would never vary); for a distinct-note kit this equals the pool rank, so it is a no-op there.
                                        // WIPE TELEMETRY (ferry "riff-cell wipes" §2.2): mirrors the retired fork's
                                        // own wipeRank computation exactly — MIRROR re-applied to `invRank` (the
                                        // pre-TRANSPOSE value), "after INVERT, MIRROR and LEAP but before
                                        // TRANSPOSE and OCT." RIFF WALK ferry §6.5: on a REPEAT hit this still
                                        // posts the hit's OWN (rest) column, `leapStep` — never the repeated one.
                                        let wr = (maskedChancePassed && mm.modeResolved == .mirror && invRank >= 1) ? (9 - invRank) : invRank
                                        if wr >= 1 && wr <= 8 { wipeColumn = Int8(leapStep); wipeRankOut = Int8(wr); wipeCellColumn = repeating && repeatedColumn >= 0 ? repeatedColumn : Int8(leapStep) }
                                        }
                                    } else if euclideousFillNotesNow != 0 {
                                        // FILL TAB V2 §2.3 NOTES — the riff voice through the mode transform (rank space; the resolver's
                                        // fold + nil-below-1 rule stand). FLAT latches the region's first sounding riff rank per (lane, bar).
                                        // GRID CHANCE §2.5: the FILL-FLAT latch + bar reset run REGARDLESS of the chance roll (a silenced hit still "counts as played", so FLAT latches on it — the surviving notes don't shift).
                                        if euclideousFillFlatBar[lineIndex] != euclideousFillBarNow { euclideousFillFlatBar[lineIndex] = euclideousFillBarNow; euclideousFillFlatRiffRank[lineIndex] = 0; euclideousFillFlatStackRank[lineIndex] = 0 }
                                        if euclideousFillNotesNow == 1, euclideousFillFlatRiffRank[lineIndex] == 0, rank >= 1 { euclideousFillFlatRiffRank[lineIndex] = rank }
                                        if !chancePass { restEnd = 1; if gcRoll.pass { riffWithheld = true } }   // GRID CHANCE: silenced — the FLAT state above already advanced; close any held legato
                                        else {
                                        let fv = euclideousFillNotesVoice(mode: EuclideousFillNotes.fromScalar(euclideousFillNotesNow), q0: rank,
                                                                          offset: euclideousFillRankOffsetNow, flatRank: euclideousFillFlatRiffRank[lineIndex], oddSlot: euclideousFillSlotOddNow)
                                        let rg0 = altRiffGate ?? gate
                                        var vi = 0
                                        while vi < fv.count {
                                            let fr = vi == 0 ? fv.r0 : (vi == 1 ? fv.r1 : fv.r2)
                                            if let raw0 = riffResolve(rank: fr, oct: altRiffOct, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) {
                                                let pch = raw0 + (fv.octUp ? 12 : 0)   // OCT's odd-slot jump (post-resolve; out of MIDI range ⇒ silent, the preview's rule)
                                                if (0...127).contains(pch) {
                                                    if !hadRiffNote {
                                                        hadRiffNote = true; riffRank = fr; riffNote = pch
                                                        addPitch(pch, vel: UInt8(altRiffVel), gate: rg0 < 1.0 ? min(rg0, sameNoteRiffGateCap) : rg0, raw: pch - 12 * altRiffOct, altOuts: altRiffOut)
                                                        let wr = (maskedChancePassed && mm.modeResolved == .mirror && invRank >= 1) ? (9 - invRank) : invRank
                                                        if wr >= 1 && wr <= 8 { wipeColumn = Int8(leapStep); wipeRankOut = Int8(wr); wipeCellColumn = repeating && repeatedColumn >= 0 ? repeatedColumn : Int8(leapStep) }
                                                    } else {
                                                        addPitch(pch, vel: UInt8(altRiffVel), gate: rg0 < 1.0 ? min(rg0, sameNoteRiffGateCap) : rg0, raw: pch - 12 * altRiffOct, altOuts: altRiffOut)   // CHORD's +2/+4 (addPitch itself collapses duplicates)
                                                    }
                                                }
                                            }
                                            vi += 1
                                        }
                                        }   // GRID CHANCE: close the `else` that gated the FILL strike loop
                                    }
                                    return false
                                }
                                // GRID CHANCE (2026-11-22): the riff grid-chance gate now lives INSIDE `strikeRiffRawRank` (at the add-pitch points) so a REPEAT-on-rest re-strike is thinned and the mask-CLIMB / FILL-FLAT sequence state still advances on a silenced hit (§2.5).
                                strikeRiffRawRank(rawRank)
                            }

                            // NOTES TAB LAYER (ferry 2026-10-19, §6-§8) — independent of riffOn. WHICH hits the lit notes play (WHEN, CHANCE: 6.1-6.3), WHAT they play (the play list in the
                            // lit order: 6.5) and HOW (the way: 7.1) all come from the pure functions in Derivations.swift — the same ones every display calls. "Lit note n: pool rank n at the
                            // notes layer's octave. INV and TRANS do not apply" (no `riffInvert`/`melodyTranspose` here, unlike the riff layer); TOP / TOP 2 resolve at every hit so they
                            // follow chord changes. NOTES ON/OFF: off silences the lit notes from the next hit but keeps them lit. The rhythm, the LANES mute, the mask and FX TIE still decide
                            // first (they all act below, exactly as before).
                            let nw = EuclideousNotesWalk(n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, chains: chains, legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep,
                                                         riffDir: riffDir, stride: riffStride, length: riffLength, rotate: riffRotate, seed: seed, every: riffAdvanceEvery, columns: riffColumns)
                            var notesStruck = 0                    // pitches the notes layer actually added this hit (m, after 7.2)
                            // 7.2 / 8.3: the riff pitch a tied rest carries on is never struck again (on an output the riff holds it on).
                            let heldRiffPitch = restEnd == 2 ? euclideousHeldRiffPitch[lineIndex] : -1
                            var notesSpreadActive: EuclideousSpreadMode = .together   // PLAY AS ROWS: the SPREAD chip active this hit (TOGETHER / STRUM / RUN); the spread block below keys on it
                            var notesSlotBits: UInt64 = ~0         // nibble j = strike slot of pitch j (0xF = not a spread pitch); AVOID moves it with the pitch
                            // LISTEN REBUILT §9.9 (confirmed by this ferry's own §0 research): NOTES pauses
                            // alongside RIFF whenever RIFF is borrowed — i.e. under SHADOW OR ECHO, not
                            // just SHADOW — since the NOTES layer reads riff-grid data (the walk ordinal,
                            // written ranks up to 1024 earlier hits, future columns for TIE) far beyond
                            // "the hit's single struck riff pitch."
                            // STACK WHEN ferry (2026-11-22): a HIT step — its kind is NOTE/REST by the riff column (§2.1). CHOSEN by WHEN (§2.2); CHANCE is gone (§4). Under FIRST only the first chosen step of its pass is KEPT (§2.3). The STACK's
                            // sequence advances on the steps it keeps (§3), hits and GAP steps alike: `stackOrdinal`. GAP off / WHEN both / FIRST off ⇒ the hit's own number ⇒ byte-identical.
                            let stackIn = stackRule(p, when: notesWhen, gapOn: notesGaps, firstOn: notesFirst), stackCols = stackIn.takesEveryHit ? EuclideousNotesColumns() : stackColumns(lineIndex, p)
                            let stackKept = euclideousNotesStepChosen(kind: ranks[playedStep] < 1 ? .rest : .note, when: notesWhen, gapOn: false)
                                && !(notesFirst && euclideousNotesPassIsUsed(buf: euclidBuf, w: nw, tick: tick, rule: stackIn, columns: stackCols))
                            if !shadowOrEchoValid, notesOn, !kitLane, thisLaneCount > 0, litOrder.count > 0, stackKept {   // DRUM LANE STRIP (2026-12-01, §1.3/§4.2): a drum lane's stack layer contributes NO pitches — notesOn is now PLAY SWAP (gated in the DRUM PRODUCE block), not the stack.
                                let notesK = stackOrdinal(tick, buf: euclidBuf, w: nw, rule: stackIn, columns: stackCols, memo: &keptMemos[lineIndex & 3])
                                do {
                                    // PLAY AS ROWS (2026-11-11): the chord for this hit — RANKS from the three chains + per-rank counts + BASS (`euclideousRowsResolve`), resolved to pitches at note-on (pool changes heard at once). The bass
                                    // strikes AT the hit (not spread); the chord notes spread per SPREAD (STRUM = ROLL's spacing, RUN = RUN's; §4.4) — the spread block below reads the slots exactly as it did for PLAY AS ROLL / RUN.
                                    let rowsHit = euclideousRowsResolve(orderChain: notesOrderChain, voicesChain: notesVoicesChain, spreadChain: notesSpreadChain,
                                                                        litOrder: litOrder, roles: notesRankRoles, repeats: notesRankRepeats,
                                                                        bassOn: notesBassOn, bassMode: notesBassMode, shiftStart: notesShiftStart, driftOn: notesDriftOn, driftStep: notesDriftStep,
                                                                        lane: lineIndex, hitOrdinal: notesK, memo: rowsMemoFor(lineIndex))
                                    notesSpreadActive = rowsHit.spread
                                    let doSpread = rowsHit.spread != .together
                                    var fillPedalStruck = false   // FILL TAB V2 §2.3 PEDAL: one note per slot whatever the voice count
                                    func strikeRowsRank(_ r: Int, spread: Bool) {
                                        // GRID CHANCE (2026-11-22, §2.2/§2.3/§2.6): the stack grid's LAST gate before emitters. By RANK each voice rolls on its own rank; by LANE the whole hit
                                        // rolls once (the same (lane, notesK) answer for every voice ⇒ all-or-nothing). notesK = the kept-step ordinal (the step since the melody origin). Only one
                                        // axis is ever set (§1.2), so one of these is a no-op. A silenced voice is simply not struck; the STACK sequence (notesK) already advanced. All 100 ⇒ byte-identical.
                                        // GRID CHANCE amd 2 §1: roll (rank AND lane — the two gates) + flash event for the set axis; `.pass` = both gates, byte-identical to the two `if`s.
                                        let gcRoll = euclideousGridChanceStackRoll(lane: lineIndex, step: notesK, rank: r, onBeat: mTickBeat, model: p.gridChance)
                                        if let ev = gcRoll.event { gridChanceEventRing.push(ev) }
                                        if !gcRoll.pass { return }
                                        var fillRank = r + euclideousFillRankOffsetNow   // FILL §2.5: the rank climb applies to stack notes too (0 off a fill)
                                        var fillOctUp = false
                                        var fillExtra1 = 0, fillExtra2 = 0               // FILL TAB V2 CHORD's +2/+4 (0 = none)
                                        if euclideousFillNotesNow != 0 {                 // FILL TAB V2 §2.3 NOTES — the stack voice through the mode transform
                                            if euclideousFillFlatBar[lineIndex] != euclideousFillBarNow { euclideousFillFlatBar[lineIndex] = euclideousFillBarNow; euclideousFillFlatRiffRank[lineIndex] = 0; euclideousFillFlatStackRank[lineIndex] = 0 }
                                            if euclideousFillNotesNow == 1, euclideousFillFlatStackRank[lineIndex] == 0, r >= 1 { euclideousFillFlatStackRank[lineIndex] = r }
                                            let fv = euclideousFillNotesVoice(mode: EuclideousFillNotes.fromScalar(euclideousFillNotesNow), q0: r,
                                                                              offset: euclideousFillRankOffsetNow, flatRank: euclideousFillFlatStackRank[lineIndex], oddSlot: euclideousFillSlotOddNow)
                                            if fv.isPedal { if fillPedalStruck { return }; fillPedalStruck = true }
                                            fillRank = fv.r0; fillOctUp = fv.octUp
                                            if fv.count > 1 { fillExtra1 = fv.r1; fillExtra2 = fv.r2 }
                                        }
                                        guard let pch0 = riffResolve(rank: fillRank, oct: altNotesOct, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) else { return }   // ALT §3.1: altNotesOct = octave unless the stack OCT pill overrides this hit
                                        let pch = pch0 + (fillOctUp ? 12 : 0)            // FILL TAB V2 OCT's odd-slot jump (out of MIDI range ⇒ silent below, the engine's range rule)
                                        if fillExtra1 > 0 {                              // FILL TAB V2 CHORD: the +2/+4 voices (addPitch collapses duplicates) — unrolled, no array literal on the render thread
                                            func fillAddExtra(_ er: Int) {
                                                guard er > 0, let ep = riffResolve(rank: er, oct: altNotesOct, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }), (0...127).contains(ep) else { return }
                                                addPitch(ep, vel: UInt8(max(1, min(127, altNotesVel))), gate: altNotesGate ?? notesGate, notesLayer: true, heldByRiff: ep == heldRiffPitch, raw: ep - 12 * altNotesOct, rank: UInt8(clamping: max(1, er)), altOuts: altNotesOut)
                                            }
                                            fillAddExtra(fillExtra1); fillAddExtra(fillExtra2)
                                        }
                                        guard (0...127).contains(pch) else { return }
                                        let at = pitchCount
                                        // Pass the LIT rank (1…8) so the roll / STACK-grid-live feed names it exactly (a folded note no longer falls back to nearest-by-pitch, which could leave an octave copy unranked).
                                        addPitch(pch, vel: UInt8(max(1, min(127, altNotesVel))), gate: altNotesGate ?? notesGate, notesLayer: true, heldByRiff: pch == heldRiffPitch, raw: pch - 12 * altNotesOct, rank: UInt8(r), altOuts: altNotesOut)   // ALT §3.1: alt VEL/GATE/OCT/OUT (defaults = main); byte-identical when no pill is on
                                        if pitchCount > at {
                                            let slot: UInt64 = spread ? UInt64(notesStruck) : 0xF
                                            notesSlotBits = (notesSlotBits & ~(UInt64(0xF) << UInt64(4 * at))) | (slot << UInt64(4 * at))
                                            if spread { notesStruck += 1 }
                                        }
                                    }
                                    // Scrub §4 + RIBBON PARTS §3 + TUTTI §6.7/§6.9 + LOOP §3.3/§9.5: collapse to ONE rank r for an INCLUDED stack part under a scrub stack hold, a LOOP (the loop column's written rank, a rest column ⇒ a stack rest) or a TUTTI fire. Order: scrub rank hold > loop > TUTTI. Defaults / no mark / no loop ⇒ effStackHold 0 ⇒ the normal path ⇒ byte-identical.
                                    let stackInc = p.ribbon.stackLaneIncluded(lineIndex)
                                    let loopStackGoverns = loopColNow >= 0 && stackInc && scrubStackRankNow == 0
                                    let loopStackRank = loopStackGoverns ? (loopColNow < ranks.count ? Int(ranks[loopColNow]) : 0) : 0
                                    let effStackHold = (scrubStackRankNow != 0 && stackInc) ? scrubStackRankNow
                                        : loopStackGoverns ? loopStackRank
                                        : (stackInc ? tuttiFireRankAt(beat: mTickBeat, slot: lineIndex * 2 + 1) : 0)
                                    if effStackHold != 0 {
                                        // a rest when the pool has no note there (§4.2); no bass, no spread. The pure `euclideousStackHitRanks` decides.
                                        let scrubRanks = euclideousStackHitRanks(natural: (0..<rowsHit.count).map { rowsHit[$0] },
                                                                                 poolHasRank: { r in riffResolve(rank: r, oct: 0, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) != nil },
                                                                                 stackHold: effStackHold)
                                        for r in scrubRanks { strikeRowsRank(r, spread: false) }
                                    } else if loopStackGoverns {
                                        // §3.3: a loop rest column ⇒ the stack plays nothing this hit (it does NOT fall through to the lit-notes path).
                                    } else {
                                        if rowsHit.bassRank > 0 { strikeRowsRank(rowsHit.bassRank, spread: false) }   // §4.5: the bass is struck at the hit
                                        for i in 0..<rowsHit.count { strikeRowsRank(rowsHit[i], spread: doSpread) }
                                    }
                                }
                            }
                            // A rest hit whose notes layer played nothing ends exactly as it used to (§8.1, §8.3): a SKIP-like rest closes any legato note and posts the silent-rest NOTE VIEW
                            // event; a tied rest strikes nothing at all — whatever is sounding (the riff note, the notes from the hit before) carries on.
                            // ANSWER v2 (2026-11-06): AVOID and MEET are RHYTHM modes that FILTER the lane's own hit against the source's step (the same raw-source-clock test AVOID always used, §5.4). AVOID silences this lane's hit where the source
                            // PLAYS at the hit's strike time; MEET silences it where the source does NOT play (it keeps only the shared hits). The legacy PITCH `.avoid` is kept firing the AVOID branch until the UI phase removes that button.
                            func answerSilences() -> Bool {
                            let answerRhythmAvoid = (listenRhythm == .avoid) || (listenPitch == .avoid)
                            let answerRhythmMeet = (listenRhythm == .meet)
                            guard (answerRhythmAvoid || answerRhythmMeet), !euclideousStrikeIsHoldPreview, listenSource >= 0, listenSource < 4, listenSource != lineIndex, listenSource < linesView.count else { return false }
                                let srcClock = laneClocks[listenSource * 2 + ((laneClockSplit[listenSource] && mTickBeat >= laneClockSplitBeat[listenSource]) ? 1 : 0)]
                                var sourcePlaying = false   // the source has an AUDIBLE rhythm hit in this hit's step; a missing/invalid clock or a muted source counts as not playing (AVOID then plays, MEET then silences — "plays only where the source hits")
                                if srcClock.valid, euclideousLaneClockStepIsHit(srcClock, atBeat: mTickBeat) {
                                    let sLine = linesView[listenSource]
                                    let sGeo = euclideousLaneStepGeometry(lines: linesView, lane: listenSource, defaultRateBeats: p.euclidRateBeats)
                                    let sGrid = euclideousLaneGridResolved(line: sLine, lane: listenSource, legacyOn: p.euclideousLanesSeqOn, legacyRate: p.euclideousLanesSeqRate, legacyLen: p.euclideousLanesSeqLen,
                                                                           legacyCells: p.euclideousLanesSeqCells, stepBeats: sGeo.sub, passBeats: Double(sGeo.cycleLen) * sGeo.sub, beatsPerBar: beatsPerBar)
                                    let sUnit = sGrid.muteUnit.beats(stepBeats: sGeo.sub, passBeats: Double(sGeo.cycleLen) * sGeo.sub)
                                    sourcePlaying = euclideousLaneMayStrike(lane: listenSource, soloMask: soloMaskNow(snapshot: p.soloMask),
                                                                            muteAudible: euclideousLaneAudible(beat: mTickBeat, cells16: sGrid.muteCells, unitBeats: sUnit), enabled: true,
                                                                            partMask: partSoloMaskNow(snapshot: p.partSoloMask))
                                }
                                return answerRhythmMeet ? !sourcePlaying : sourcePlaying
                            }
                            // GATE ABS | REL AND OFF §2.8: what a withheld note does to the notes ringing — on an AS SAVED part it ends, where it would have started, what its note would have ended; on an ABS or REL part nothing.
                            // Only where the note would really have gone out: not on a muted lane, a traded hit or one AVOID / MEET silences.
                            func offStep() {
                                guard riffWithheld || stackWithheld, !lanesSeqMuted, !tradeAwayNow, !answerSilences() else { return }
                                for n in 0..<2 where n == 1 ? stackWithheld : riffWithheld {
                                    let second = n == 1
                                    let i = lineIndex * 2 + (second ? 1 : 0)
                                    if !partHasMode(i) {
                                        let shift = kitLane ? euclideousKit.padFeel(lineIndex) + euclideousNudgeBeats(ms: second ? euclideousKit.stackNudge(lineIndex) : euclideousKit.riffNudge(lineIndex), tempo: tempo) : 0
                                        endHoldsForOff(part: i, lane: lineIndex, at: sampleOf(musical: mTickBeat + shift, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a), windowEnd: windowEnd, out: out)
                                    }
                                    publishPart(i, off: true)
                                }
                            }
                            if restEnd != 0 && pitchCount == 0 {
                                offStep()
                                if restEnd == 1 {
                                    reconcileEuclidLegato(lineIndex: lineIndex, pitches: [], pitchCount: 0, vels: [], gates: [],
                                                           tau: mTickBeat, isRatchetThisHit: false, overlapBeats: overlapBeats10ms, busOf: busOf, outsOf: outsOf)
                                    tradeCloseLegato()
                                    if nvSent {
                                        let (onset, duration) = nvTiming(sub)
                                        pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 2, noteCount: 0)
                                    }
                                }
                                return
                            }
                            // TIE (§8.3-§8.4): how far each layer's notes carry on. Only a hit that strikes something asks (the riff note through every tied rest; the notes layer's notes up to
                            // the first tied rest the notes layer itself strikes on, working k forward from this hit's).
                            if !polyOn, riffOn, !kitLane, pitchCount > 0, riffOnRest == .tie {   // POLY: length replaces TIE. DRUM LANE STRIP (2026-12-01): a drum lane never ties off the riff walk (it doesn't gather the riff).
                                let heldForTie = hadRiffNote ? riffNote : heldRiffPitch
                                let notesOnlyOuts = (partOut[notesBus.trailingZeroBitCount] & ~partOut[riffBus.trailingZeroBitCount]) & 0x0F   // outputs the notes reach that the riff does not
                                var ahead = keptMemos[lineIndex & 3]      // a copy: looking ahead must not move the lane's own checkpoint on
                                let ext: (riff: Double, notes: Double)
                                if notesStruck > 0 {
                                    ext = tieLookaheads(hasNotesStrikes: true, notesStrikes: { isRest, t in
                                        var strikes = false
                                        // STACK WHEN ferry (§4): CHANCE is gone; a tied rest is a hit (NOTE/REST), never a GAP, so the WHEN test still decides — and FIRST
                                        if isRest, euclideousNotesWhenChooses(when: notesWhen, isRestHit: true), !(notesFirst && euclideousNotesPassIsUsed(buf: euclidBuf, w: nw, tick: t, rule: stackIn, columns: stackCols)) {
                                            // PLAY AS ROWS: what the notes layer would strike on this future hit (the same pure resolver); a pitch the riff holds still strikes on the outputs only the notes use.
                                            let futK = stackOrdinal(t, buf: euclidBuf, w: nw, rule: stackIn, columns: stackCols, memo: &ahead)
                                            let fut = euclideousRowsResolve(orderChain: notesOrderChain, voicesChain: notesVoicesChain, spreadChain: notesSpreadChain,
                                                                            litOrder: litOrder, roles: notesRankRoles, repeats: notesRankRepeats,
                                                                            bassOn: notesBassOn, bassMode: notesBassMode, shiftStart: notesShiftStart, driftOn: notesDriftOn, driftStep: notesDriftStep,
                                                                            lane: lineIndex, hitOrdinal: futK, memo: rowsMemoFor(lineIndex))
                                            func pitchOf(_ r: Int) -> Int? { riffResolve(rank: r + euclideousFillRankOffsetNow, oct: octave, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) }   // FILL §2.5 (deferred stack notes of the same slot share its climb; 0 off a fill)
                                            if fut.bassRank > 0, let p = pitchOf(fut.bassRank), p != heldForTie || notesOnlyOuts != 0 { strikes = true }
                                            if !strikes { for i in 0..<fut.count { if let p = pitchOf(fut[i]), p != heldForTie || notesOnlyOuts != 0 { strikes = true; break } } }
                                        }
                                        return strikes
                                    })
                                } else {
                                    ext = tieLookaheads(hasNotesStrikes: false, notesStrikes: { _, _ in false })
                                }
                                tieExt = ext.riff; tieNotesExt = ext.notes
                            }
                            // DRUM LANE STRIP (ferry 2026-12-01, §1.2/§1.3): a DRUM lane synthesises its note(s) HERE — the riff/notes gathers are disabled above (§5), so the MAIN drum
                            // (gated by `riffOn` = PLAY DRUM) and the SECOND drum (swapNote, gated by `notesOn` = PLAY SWAP) are produced INDEPENDENTLY, both on the RIFF bus (⇒ `riffOutMask`, §1.4).
                            // The rank is the middle rung (4) + the Y-axis INTENSITY shift, clamped (above 8 ⇒ 8, below 1 ⇒ the hit drops — then `pitchCount` stays 0 and the SILENCE guard below closes
                            // legato). SWAP replaces the main (`hitSwapWholeNote`); LAYER adds alongside (`layerSwapNote`). Both go through `addPitch` → `emitHit`, so the collapse/LAYER-inject that used
                            // to live below (now deleted), flam/roll, ratchet, legato and the note-off refcount all cover them. The base velocity is the lane's VEL (`velocityAbsolute`), scaled at emit by
                            // the role velocity (`euclideousKit.vel`, §DRUM LADDER). Gated on `kitLane` ⇒ a melodic lane never enters ⇒ byte-identical (no golden/stress doc is a drum lane).
                            // DRUM COUNT (ferry 2026-12-02, §2.4): the guard fires on a rest TARGET tick too (`isHit || secondActive`, the widened outer gate above), so a MISSES / delayed second drum sounds where no main hit is. The MAIN is still `isHit`-only; the SECOND sounds at THIS target. `mainReplaced` (§2.4 SWAP) covers both suppressions — the source-side (d>0, decided at the source) and the target-side (a SWAP target that lands on a main hit).
                            // DRUM RIFF (ferry 2026-12-05) §2.5: a DRUM lane whose riff is IN reads the shared riff on the HOST CLOCK (one column per EVERY) and
                            // scales the column's rank into a rung range — MAIN by the DRUM range, the SECOND drum (SWAP/LAYER) by the SWAP range — replacing the
                            // INTENSITY rank (§2.5) and turning VARIATION off (§2.5, gated below). OUT ⇒ the INTENSITY path EXACTLY as before (`euclideousDrumPlayedRank`).
                            // DRUM VELOCITY TAB (ferry 2026-12-08) §2.5: `drumRiffIn` is no longer read — EVERY DRUM lane plays §2 (the IN path), so INTENSITY
                            // (drumRankOut), VARIATION and the ladder's flam/roll/role scale are bypassed on DRUM lanes. The OUT branches below are now unreachable.
                            let drumRiffIn = kitLane
                            let drumRankOut: Int? = drumRiffIn ? 1 : euclideousDrumPlayedRank(intensityShift: euclideousKit.intensityShift(lineIndex))   // OUT: nil ⇒ the hit drops (as before); IN: never drops (the rung is always 1…8)
                            euclideousStrikeIsHoldPreview = false   // KIT HOLD EVERY HIT: set below only by a hold's preview hit
                            var fillKitNote = -1   // FILL POOL: the KIT-side pool note this fill slot struck (−1 = none) — tags the hit's second-drum note below
                            if kitLane, (isHit || secondActive || laneHeld || fillLandStep), drumRankOut != nil {
                                // §2.2 the host-clock riff column (re-anchored at the latest ALL reset, §2.3); §2.4 the rung from the column's rank, scaled into each drum's range.
                                let rkMain: UInt8, rkSecond: UInt8
                                var dVel = 0, kVel = 0   // DRUM VELOCITY TAB §2.2: the DRUM walk's and the KIT walk's velocities at this hit (before MIX VEL)
                                if drumRiffIn {
                                    // VELOCITY GRID §2.1/§2.3 (2026-12-08): each drum's own walk (DRUM = drumVel*, KIT = kitRiff*) to its column, the session
                                    // velocity grid's level there to a velocity between that drum's LEVEL and ACCENT (DRUM VELOCITY TAB §2.2). The riff is NOT read
                                    // on a DRUM lane any more (the old riff-column/rung lines here were dead since DRUM VELOCITY TAB §2.4 and are removed).
                                    // Emitted at rank 0 ⇒ the ladder is never applied.
                                    let wv = euclideousDrumWalkVels(lane: lineIndex, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousVelocityGrid)
                                    dVel = wv.drum; kVel = wv.kit
                                    rkMain = 0; rkSecond = 0
                                } else {
                                    let dr = UInt8(drumRankOut!); rkMain = dr; rkSecond = dr   // OUT: the INTENSITY rung drives both drums, exactly as before
                                }
                                let rk = rkMain   // MAIN/THIRD/ALT-main; the SECOND uses rkSecond (§2.5/§2.7)
                                let drumRank = Int(rkMain)   // the feed / NOTE VIEW / strip role-glyph rank (the MAIN drum)
                                let drumBase = UInt8(clamping: velocityAbsolute)
                                let drumNote = Int(euclideousKit.note(lane: lineIndex, rank: 0))   // the one drum note (all 8 ranks identical)
                                // DRUM HOLD AND KIT TRIM §2.2/§2.3: a held selector changes only WHICH note the main drum sends (and, for a kit rank k, its
                                // velocity: the KIT walk's value at this hit + kitTrim[k], then the main drum's MIX VEL). Everything above — walks, s, SWAP /
                                // COUNT, FILL, RESETS — already ran untouched (§2.4). KIT HOLD EVERY HIT (2026-12-11): the hold now takes the whole hit (below).
                                let hold = euclideousDrumHoldOf(lineIndex)
                                let secondNote = hitSwapWholeNote ?? layerSwapNote               // SWAP ⇒ the whole hit; LAYER ⇒ alongside; nil ⇒ no second drum this tick
                                let mainReplaced = swapSuppressMainSrc || (hitSwapWholeNote != nil && isHit)   // §2.4: SWAP removes the main at the source (d>0) AND at a target holding a hit
                                // DRUM GRID §3.4: while REPEAT is ON this lane stops producing its own hits — the division stream (above, before iterateTicks) replays the last struck hit instead. The walk/timeline still advanced (iterateTicks runs), so OFF resumes in place; the latch is NOT updated by a suppressed hit (it keeps the pre-REPEAT hit).
                                let repeatOn = euclideousKit.padRepeat(lineIndex) > 0
                                if hold.selector >= 0 {
                                    // KIT HOLD EVERY HIT (Paul 2026-12-11, replaces DRUM HOLD AND KIT TRIM §2.2/§2.3/§2.7: "play the held drum in the kit for every
                                    // step"): while a selector is held, EVERY rhythm hit of this lane plays ONLY the held note — the main drum on the DRUM part (its
                                    // outputs, gate, the DRUM walk's velocity × MIX VEL), a kit drum on the KIT part (its outputs, gate, the KIT walk's velocity +
                                    // the rank's trim × MIX VEL). Swaps, layers, FILL, ALT, REPEAT, PLAY DRUM / PLAY KIT, AVOID / MEET, CHANCE and output mutes don't
                                    // touch it; everything else is silenced through the solo masks (`euclideousDrumHoldParts`). Walks, counters, FILL and RESETS still
                                    // advance underneath (§2.4). Rank 0 ⇒ no ladder. KIT HOLD EVERY STEP: on every STEP, rests included (`laneHeld` opened the block).
                                    // (FIRST TOUCH SOUNDS 2026-12-15 — a note at touch-down and a guard on the step after it — removed 2026-12-17, Paul: the
                                    // touch itself is silent again; the hold sounds on its steps only.)
                                    do {
                                        if !euclideousDrumHoldSelectorIsKitPart(hold.selector) {   // MAIN, or a DRUM-side FILL POOL row (FILL POOL HOLD 2026-12-12)
                                            addPitch(hold.note, vel: UInt8(clamping: euclideousDrumMixScaled(dVel, mix: Int(altRiffVel))), gate: gate, rank: 0)
                                        } else if hold.selector == euclideousDrumHoldFillKit {     // a KIT-side FILL POOL row: the KIT part, no kit trim (pool notes take none)
                                            addPitch(hold.note, vel: UInt8(clamping: euclideousDrumMixScaled(kVel, mix: Int(altNotesVel))), gate: notesGate, notesLayer: true, rank: 0)
                                        } else {
                                            addPitch(hold.note, vel: UInt8(clamping: euclideousDrumMixScaled(euclideousKitTrimmedVelocity(kVel, trim: euclideousKit.kitTrimOf(lineIndex, slot: hold.selector - 1)), mix: Int(altNotesVel))), gate: notesGate, notesLayer: true, rank: 0)
                                        }
                                        euclideousStrikeIsHoldPreview = true
                                        if pitchCount > 0 { hadRiffNote = true; riffNote = pitches[0]; riffRank = drumRank }
                                    }
                                } else if lineIndex == euclideousDrumAuditionLaneNow {
                                    // DRUM POOL HOLD (Paul 2026-12-08): a held POOL cell replaces this lane's whole drum production — every rhythm hit plays ONLY the held pitch: DRUM (cell 0) on the
                                    // DRUM part (its outputs, the DRUM walk's velocity × MIX VEL), a kit rank on the KIT part (its outputs, the KIT walk's velocity × MIX VEL). PLAY DRUM / PLAY KIT,
                                    // FILL, the second drum and REPEAT's latch are not engaged while held; mute/solo/ratchet still apply downstream. Rank 0 ⇒ no ladder.
                                    if isHit {
                                        let c = euclideousDrumAuditionCellNow
                                        if c == 0 {
                                            addPitch(drumNote, vel: UInt8(clamping: euclideousDrumMixScaled(dVel, mix: Int(altRiffVel))), gate: gate, rank: 0)
                                        } else {
                                            let pool = euclideousKit.drumPoolOf(lineIndex)
                                            if c - 1 < pool.count { addPitch(Int(pool[c - 1]), vel: UInt8(clamping: euclideousDrumMixScaled(euclideousKitTrimmedVelocity(kVel, trim: euclideousKit.kitTrimOf(lineIndex, slot: c - 1)), mix: Int(altNotesVel))), gate: notesGate, notesLayer: true, rank: 0) }
                                        }
                                        if pitchCount > 0 { hadRiffNote = true; riffNote = pitches[0]; riffRank = drumRank }
                                    }
                                } else if !repeatOn {
                                    if kitLane, euclideousFillPoolLitNow != 0 {
                                        // FILL POOL ferry (Paul 2026-12-12) §2.2–§2.5, replacing FILL · DRUMS' MAIN/2ND/3RD branch: inside a drum-fill region the FILL plays from
                                        // the lane's POOL (the pure `euclideousFillPoolPick`) and the lane's own second drum / MISSES are NOT engaged (§2.7) — this REPLACES the
                                        // normal MAIN/SECOND production below. `isHit` already carries the fill HITS override; a slot that doesn't sound strikes nothing.
                                        //   a DRUM-side slot, and GAPS's own-drum notes → the DRUM part (PLAY DRUM, DRUM OUTPUT): the DRUM walk × MIX VEL, the DRUM gate — as FILL MAIN / 3RD were built;
                                        //   a KIT-side slot → the KIT part (KIT OUTPUT): the KIT walk × MIX VEL, the KIT gate — as FILL 2ND was built, but with NO kit trim (a pool
                                        //   note is not a kit rank) and no need of a lit kit rank. It sounds only while PLAY KIT reads on — `notesOn` AND the second drum
                                        //   switched on (`swapActiveLane`), Paul 2026-12-12 "follow the lamp" (FILL 2ND read `notesOn` alone). KIT OFF (Paul 2026-12-12, later):
                                        //   while PLAY KIT reads off (or the KIT master is off) a KIT-side slot plays the lane's OWN drum instead — DRUM part, DRUM walk × MIX
                                        //   VEL, DRUM gate, gated by PLAY DRUM — so the fill keeps its rhythm on the drum alone. A KIT-side LAND stays silent.
                                        // Rank 0 ⇒ no ladder; SWELL rides strikeChord's euclideousFillVelFactorNow; ROLL the shared ratchet path.
                                        if isHit {
                                            if euclideousFillGapsBar[lineIndex] != euclideousFillBarNow { euclideousFillGapsBar[lineIndex] = euclideousFillBarNow; euclideousFillGapsCount[lineIndex] = 0 }   // §2.2 GAPS: g restarts per region/bar
                                            let pick = euclideousFillPoolPick(k: euclideousFillSlotNow, N: euclideousFillNNow, lit: euclideousFillPoolLitNow, order: euclideousFillDrumOrderNow, isRhythmHit: ph.rawIsHit, nonHitIndex: euclideousFillGapsCount[lineIndex], shuffleR: euclideousFillShuffleRNow)
                                            let nrm = UInt8(clamping: euclideousDrumRoleVelocity(.normal, dyn: euclideousKit.dynOf(lineIndex)))
                                            euclideousFillDrumHitNow = true   // FILL · DRUMS §2.5: bypass the per-rank ladder role at emit (forceGhostVel = 100 below; reset with it)
                                            let fMain = drumRiffIn ? UInt8(clamping: euclideousDrumMixScaled(dVel, mix: Int(altRiffVel))) : nrm
                                            if pick == euclideousFillPoolLaneDrum {
                                                if riffOn { addPitch(drumNote, vel: fMain, gate: gate, rank: rk) }                                                    // GAPS on a rhythm hit: the lane's own drum → DRUM part
                                            } else {
                                                let pn = Int(euclideousKit.fillPoolNote(lineIndex, slot: pick))
                                                if euclideousKit.fillPoolSlotIsKit(lineIndex, slot: pick) {
                                                    if notesOn, euclideousKit.swapActiveLane(lineIndex) {                                                               // a KIT-side slot → KIT part, while PLAY KIT reads on
                                                        let fKit = drumRiffIn ? UInt8(clamping: euclideousDrumMixScaled(kVel, mix: Int(altNotesVel))) : nrm   // §2.5: the KIT walk, no kit trim
                                                        addPitch(pn, vel: fKit, gate: notesGate, notesLayer: true, rank: rkSecond); fillKitNote = pn
                                                    } else if riffOn { addPitch(drumNote, vel: fMain, gate: gate, rank: rk) }                                           // KIT OFF (Paul 2026-12-12): PLAY KIT reads off ⇒ the slot plays the lane's own drum on the DRUM part, so the fill stays whole
                                                } else if riffOn { addPitch(pn, vel: fMain, gate: gate, rank: rk) }                                                     // a DRUM-side slot → DRUM part
                                            }
                                            if !ph.rawIsHit { euclideousFillGapsCount[lineIndex] += 1 }   // §2.2 GAPS: g counts the region's sounding non-hit slots
                                        }
                                        if pitchCount > 0 { hadRiffNote = true; riffNote = pitches[0]; riffRank = drumRank }
                                    } else {
                                        // ALT-DRUMS ferry (§2/§3/§4): the ALT tab's DRUM band overrides the MAIN drum, the SWAP band the SECOND — NOTE / VEL / GATE / OUT, each `?? the drum's own value` (so inert off ⇒ byte-identical, and alt only in the cycle's ALT portion). riff part ↔ main, notes part ↔ second (1:1).
                                        // VELOCITY-ONLY riff (Paul 2026-12-05): with the riff IN the MAIN drum's rung scales its base VEL and NOTHING else — emit at rank 0 so the role-velocity re-scale (strikeChord) and the flam/roll block below (which reads the pitch's rank → role) both skip the main. OUT ⇒ the ladder rung `rk` + its role, exactly as before. The SECOND drum (SWAP/LAYER/MISSES) keeps its own SWAP-range ladder path (its MISSES GHOST etc. are deliberate), so it is UNCHANGED here.
                                        // DRUM VELOCITY TAB §2.4 + decision 2: the DRUM walk's velocity × the RIFF part's MIX VEL (or its ALT VEL) ÷ 127.
                                        let mainVel:  UInt8 = drumRiffIn ? UInt8(clamping: euclideousDrumMixScaled(dVel, mix: Int(altRiffVel))) : UInt8(clamping: altRiffVel)
                                        let mainRank: UInt8 = drumRiffIn ? 0 : rk
                                        let heldVel = mainVel
                                        if riffOn, isHit, !mainReplaced { addPitch(altRiffNote ?? drumNote, vel: heldVel, gate: altRiffGate ?? gate, rank: mainRank, altOuts: altRiffOut) }        // MAIN — PLAY DRUM (only on a real hit), on the RIFF part (riff VEL/GATE/emitters + NOTE)
                                        // MIX DRUMS §1.2/§1.3: the SECOND drum routes to the STACK part (`notesLayer` → notesBus/notesOutMask) and takes the STACK part's VEL (`notesVelocity`) + GATE (`notesGate`).
                                        // A fresh lane routes both parts to its own emitter with equal VEL/GATE ⇒ sounds as before; the solo/feed §1.4/§4.3 then separate the two drums by part for free. (No golden/stress doc is a drum lane ⇒ byte-identical.)
                                        if let sn = secondNote, notesOn, sn >= 0, altNotesNote == nil, secondDrumSlot >= 0 { secondDrumKitRank = UInt8(secondDrumSlot + 1) }   // KIT GRID PLAY §5.1 (FILL / hold / ALT NOTE stay 0)
                                        if let sn = secondNote, notesOn, sn >= 0 { secondDrumPitchIdx = pitchCount; addPitch(altNotesNote ?? Int(sn), vel: drumRiffIn ? UInt8(clamping: euclideousDrumMixScaled(altNotesNote == nil && secondDrumSlot >= 0 ? euclideousKitTrimmedVelocity(kVel, trim: euclideousKit.kitTrimOf(lineIndex, slot: secondDrumSlot)) : kVel, mix: Int(altNotesVel))) : UInt8(clamping: altNotesVel), gate: altNotesGate ?? notesGate, notesLayer: true, rank: rkSecond, altOuts: altNotesOut) }   // SECOND — PLAY SWAP (DRUM RIFF §2.5/§2.7: the SWAP range's rung); same-pitch dedup/absorb collapses swapNote == drumNote on a fresh lane (§2.2); slot tracked for the flam/roll SOURCE gap + MISSES ghost
                                        // FILL POOL §2.6 LAND (replaces FILL · DRUMS' third drum): on the LAND rejoin step a DRUM lane strikes its LAND note once, through its
                                        // side's part — DRUM (PLAY DRUM, DRUM OUTPUT) or KIT (KIT OUTPUT, while PLAY KIT reads on) — at that side's ACCENT (the VELOCITY tab's
                                        // MAX) × the part's MIX VEL ÷ 127, with that side's gate (§2.5). No kit trim, no ×1.3. The lane's own drum above is untouched: it
                                        // sounds only where the pattern has a hit, as it would with LAND off (Paul 2026-12-12). The same-pitch rule merges an equal note per part.
                                        if kitLane, euclideousFillLandNow {
                                            let ln = Int(euclideousKit.fillLandNote(lineIndex)), at = pitchCount
                                            defer { if pitchCount > at { landPitchIdx = at } }
                                            if euclideousKit.fillLandIsKit(lineIndex) {
                                                if notesOn, euclideousKit.swapActiveLane(lineIndex) { addPitch(ln, vel: UInt8(clamping: euclideousDrumMixScaled(max(1, min(127, euclideousKit.kitVelAccentOf(lineIndex))), mix: Int(altNotesVel))), gate: altNotesGate ?? notesGate, notesLayer: true, rank: 0, altOuts: altNotesOut) }
                                            } else if riffOn { addPitch(ln, vel: UInt8(clamping: euclideousDrumMixScaled(max(1, min(127, euclideousKit.drumVelAccentOf(lineIndex))), mix: Int(altRiffVel))), gate: altRiffGate ?? gate, rank: 0, altOuts: altRiffOut) }
                                        }
                                        if pitchCount > 0 { hadRiffNote = true; riffNote = pitches[0]; riffRank = drumRank }   // NOTE VIEW primary + the strip's role-glyph / strike feed
                                        if riffOn, isHit, !mainReplaced, lineIndex < 4 { euclideousDrumRepeatNote[lineIndex] = altRiffNote ?? drumNote; euclideousDrumRepeatVel[lineIndex] = heldVel; euclideousDrumRepeatRank[lineIndex] = mainRank }   // §3.4: remember this hit for REPEAT (the MAIN only; carries the ALT override if active, and the velocity-only rung when riff IN)
                                    }
                                }
                            }
                            // DRUM GRID §3.2: VARIATION (Y) — a per-hit chance to DROP (silence; the SILENCE guard below closes legato, the walk already advanced) or GHOST (force the ghost role velocity below; single strike) this drum hit.
                            // splitmix64 keyed on (lane, hit ordinal since the RHYTHM origin — the closed form SWAP uses), replay-exact; independent of the SWAP count. Level 0 (neutral) ⇒ keep ⇒ byte-identical.
                            var hitForcedGhost = false
                            // DRUM GRID AMD 2 §7.6: the hit ordinal since the RHYTHM origin — the SAME step VARIATION uses — fed to BOTH VARIATION and the per-drum CHANCE roll so they are coherent (distinct salts ⇒ independent values). Drum lane only (a closed form, no alloc; off the golden/stress/alloc path, which has no drum lane).
                            let viStep: Int64 = kitLane ? Int64(chains.hitsBefore(tick, sub: sub, buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, cycleHits: cycleHits)) : 0
                            if kitLane, !drumRiffIn, pitchCount > 0, isHit, euclideousKit.padVariation(lineIndex) > 0 {   // DRUM COUNT: VARIATION is the MAIN hit's (isHit); a rest-target second drum is not re-rolled (§2.5 limit). DRUM RIFF §2.5: VARIATION does not apply while the riff is IN.
                                switch euclideousDrumVariationDecision(level: euclideousKit.padVariation(lineIndex), lane: lineIndex, step: viStep) {
                                case .keep:  break
                                case .drop:  pitchCount = 0; notesPitchMask = 0
                                case .ghost: hitForcedGhost = true
                                }
                            }
                            // DRUM COUNT (§2.5): a MISSES (rest) source on a REST target (no main hit here) plays ONE GHOST note at the ghost role velocity. Hit-wide ghost is safe because only the second drum sounds this tick; a MISSES second landing on a main hit keeps the rank role (declared limit).
                            if kitLane, !drumRiffIn, secondDrumIsRest, !isHit, pitchCount > 0 { hitForcedGhost = true }   // DRUM VELOCITY TAB §2.4: no ladder (GHOST) on DRUM lanes — the KIT walk's velocity stands
                            // SILENCE: "if none are lit, the hit is silent" (riff off) / the riff genuinely
                            // produced nothing AND nothing is lit (riff on, SKIP-degraded or empty pool).
                            guard pitchCount > 0 else {
                                offStep()
                                // HANGING NOTES (2026-12-22): a lane that reads MIDI IN alone, its keys up, while another lane keeps the row running — nothing can bring the next note that would end a NEXT hold, so it ends here, where that
                                // note would have been. A pool that is only empty for now (CHORDS, KEY, PICK or a delay may fill it; a key is still down) keeps its holds, as built.
                                if !kitLane, thisLaneCount == 0, pool.count == 0, !canonLane, !lanePlan.chordsOnR, !lanePlan.keyOnR, !lanePlan.pickOnR {
                                    euclideousEndNextHolds(lane: lineIndex, at: Int64(sampleOf(musical: mTickBeat, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a)), out: out)
                                }
                                // GATE/legato §2.4: a genuinely silent hit still closes any held legato note here.
                                reconcileEuclidLegato(lineIndex: lineIndex, pitches: [], pitchCount: 0, vels: [], gates: [],
                                                       tau: mTickBeat, isRatchetThisHit: false, overlapBeats: overlapBeats10ms, busOf: busOf, outsOf: outsOf)
                                tradeCloseLegato()
                                return
                            }
                            // LISTEN AVOID (rebuilt 2026-11-01, STEP-based since 2026-11-06): a TIME-based hole punch, not a pitch filter. This lane's WHOLE hit is silenced whenever the SOURCE lane is PLAYING at this hit's strike time — the
                            // source's STEP that the time falls in holds a rhythm hit (Paul: "if blue plays 16 of 16, red should be silent"; the first rule, "the source strikes at the SAME INSTANT within 1e-6 beat", let a red hit that fell between
                            // blue's steps through, and one beside blue's ratchet repeat). Pitch and octave never matter. The source's pattern is asked directly (`euclideousLaneClockStepIsHit`, the same per-tick core the source lane runs), through its
                            // window clock captured BEFORE any lane played (the clock pre-pass → `laneClocks`, keyed `source*2 [+1 for the after-segment of a lock-split window]`), so this is immune to lane PROCESSING ORDER and to a source step that
                            // began in an earlier window. A source step that is LANES-muted or solo-silenced here is not "sounding", so it punches NO hole (the same audibility check HOCKET's destination-swallow uses). For two lanes at the same rate
                            // this is exactly the first rule. Known v1 limit: "the source plays" = it has a RHYTHM hit in the step; a source hit that lands on a riff REST (SKIP → silent) still punches a hole, because the clock carries the rhythm
                            // schedule, not the source's riff resolution. The old pitch-class drop is gone.
                            if (listenRhythm == .avoid) || (listenPitch == .avoid) || (listenRhythm == .meet) {
                                if answerSilences() {
                                    reconcileEuclidLegato(lineIndex: lineIndex, pitches: [], pitchCount: 0, vels: [], gates: [],
                                                           tau: mTickBeat, isRatchetThisHit: false, overlapBeats: overlapBeats10ms, busOf: busOf, outsOf: outsOf)
                                    tradeCloseLegato()
                                    return
                                }
                            }
                            // LISTEN REBUILT §1.3/§5.2: capture THIS hit's finished strike — every pitch
                            // just resolved (riff + notes + this lane's own AVOID, if any), before HIT-WIDE
                            // MASK's CHORD/OCT/RATCHET-count/ACCENT-SWELL and before mute/solo — into this
                            // lane's own ECHO buffer, for any OTHER lane that reads it as a SHADOW/ECHO/
                            // AVOID source. EVERY lane captures, unconditionally: a muted/solo-silenced
                            // lane still fully computes and captures (§5.2 — exactly how its walk/riff
                            // position already keeps advancing underneath a silenced lane today). `cy`
                            // (the floored cycle since the rhythm origin, computed above) is the cycle
                            // boundary ECHO rolls on — "one pass of the source's pattern" (§1.5).
                            if lineIndex >= 0, lineIndex < 4 {
                                if cy != euclideousEchoCycleNum[lineIndex] {
                                    // A swap, not `last = current`: the copy shared both inner arrays, so the reset right after had to duplicate them (two heap allocations on the render thread at every cycle boundary). What `last` ends up
                                    // holding is the same; `current`'s stale pitch slots are never read past its `count`.
                                    swap(&euclideousEchoLast[lineIndex], &euclideousEchoCurrent[lineIndex])
                                    euclideousEchoCurrent[lineIndex].reset()
                                    euclideousEchoCurrent[lineIndex].capturePool(laneNotes(lineIndex))   // ANSWER v2: this lane's own pool, for a MIRROR follower (window-granular — captured at the cycle's first strike)
                                    euclideousEchoCycleNum[lineIndex] = cy
                                }
                                euclideousEchoCurrent[lineIndex].append(count: pitchCount, from: pitches, ranks: pitchRank)
                            }

                            // DRUM GRID AMD 2 §7: per-drum CHANCE — the LAST gate before emitters. Each surviving pitch rolls ONCE (role 0 MAIN vs drumChance / role 1 SECOND vs secondChance, independent) keyed on (lane, the rhythm-origin
                            // ordinal, role). A fail marks the pitch SILENT (`pitchChanceSilent`) — its wire note-on/off is skipped in the strike loops — but the note still counted for every emitter counter (RATCH/VEL run off the full
                            // pitchCount below) and the ECHO capture (above) + the REPEAT latch (set in DRUM PRODUCE). mute/solo/mask/VARIATION already ran (a dropped/silenced hit returned at the SILENCE/AVOID guards, so it never rolls or
                            // flashes a cell). Each roll < 100 flashes the % toggle's cell (§7.5). 100 ⇒ no RNG, no silence, no event ⇒ byte-identical.
                            if kitLane, !euclideousStrikeIsHoldPreview {   // KIT HOLD EVERY HIT: a hold's preview never rolls
                                for j in 0..<pitchCount {
                                    let role = (j == secondDrumPitchIdx) ? 1 : 0
                                    let chance = role == 1 ? euclideousKit.secondChanceOf(lineIndex) : euclideousKit.drumChanceOf(lineIndex)
                                    let r = euclideousDrumChanceRoll(lane: lineIndex, step: viStep, role: role, onBeat: mTickBeat, chance: chance)
                                    if !r.pass { pitchChanceSilent |= UInt16(1) << UInt16(j) }
                                    if let ev = r.event { gridChanceEventRing.push(ev) }
                                }
                            }

                            if kitLane, riffOff || stackOff {   // §2.8 on a DRUM lane: silenced as a failed drum CHANCE is (the counters, the ECHO capture and REPEAT's latch have seen it); LAND's own note plays (§2.10)
                                for j in 0..<pitchCount where j != landPitchIdx && (pitchChanceSilent >> UInt16(j)) & 1 == 0 {
                                    let second = (notesPitchMask >> UInt16(j)) & 1 != 0
                                    guard second ? stackOff : riffOff else { continue }
                                    pitchChanceSilent |= UInt16(1) << UInt16(j); offBits |= UInt16(1) << UInt16(j)
                                    if second { stackWithheld = true } else { riffWithheld = true }
                                }
                            }
                            offStep()
                            if isEuclideousRow, lineIndex < 4, !lanesSeqMuted, !tradeAwayNow {   // §2.11: the parts that do play here
                                var soundsRiff = false, soundsStack = false
                                for j in 0..<pitchCount where (pitchChanceSilent >> UInt16(j)) & 1 == 0 { if (notesPitchMask >> UInt16(j)) & 1 != 0 { soundsStack = true } else { soundsRiff = true } }
                                func unit(_ isAbs: Bool, _ v: Double, _ alt: Double?) -> Double { alt.map { isAbs ? $0 * nextHitGapBeats * rateStepScale * 60_000 / max(1, tempo) : $0 * 100 } ?? v }
                                if soundsRiff { publishPart(lineIndex * 2, off: false, kind: riffMode ? (modeRiffAbs ? 1 : 2) : 0, value: unit(modeRiffAbs, modeRiffV, altRiffGate)) }
                                if soundsStack { publishPart(lineIndex * 2 + 1, off: false, kind: stackMode ? (ringLenBeats > 0 ? 3 : (modeStackAbs ? 1 : 2)) : 0, value: unit(modeStackAbs, modeStackV, altNotesGate)) }
                            }
                            // GATE ABS | REL AND OFF §2.3: each ABS / REL part that plays on this hit measures its own gap, and names the pitches it strikes next (Addendum A.1).
                            if riffMode || stackMode {
                                var hasFirst = false, hasSecond = false
                                for j in 0..<pitchCount { if (notesPitchMask >> UInt16(j)) & 1 != 0 { hasSecond = true } else { hasFirst = true } }
                                if riffMode, hasFirst {
                                    let g = modeGap(second: false)
                                    modeRiffLen = euclideousGateModeBeats(abs: modeRiffAbs, value: modeRiffV, tempo: tempo, tied: g.tied, gap: g.gap)
                                    predictRepeat(second: false)
                                }
                                if stackMode, hasSecond {
                                    let g = modeGap(second: true)
                                    modeStackLen = euclideousGateModeBeats(abs: modeStackAbs, value: modeStackV, tempo: tempo, tied: g.tied, gap: g.gap)
                                    predictRepeat(second: true)
                                }
                            }

                            // DRUM LANE STRIP (ferry 2026-12-01, §1.3): the old DRUM LADDER riff+stack collapse and the AMENDMENT 1 LAYER inject that lived here are REMOVED — a drum lane's note(s) are now
                            // synthesised by the DRUM PRODUCE block above (before the SILENCE guard), independent of the riff/stack gather, with the rank set to the middle rung + INTENSITY. `euclideousDrumRiffShift`
                            // is no longer read on a drum lane (§1.3; it stays compiled for the pure mirror test). The LAYER second drum is produced there too, gated by PLAY SWAP (§1.2).
                            // DRUM SWAP VISUAL §1: tag this swap-active hit so `rollNoteStruck` + `pushEchoTail` mark its second-drum notes (SWAP = the whole hit; LAYER = the swapNote pitch) — set BEFORE the flam/roll + emitHit so their deferred tails auto-mark by note; reset after the own emit.
                            // DRUM GRID §3.5: FEEL — this drum hit's emitted onsets/offs shift by the lane's pad value (set before the flam/roll + emitHit so every strike path reads it; reset after the own emit).
                            euclideousStrikeFeelBeats = kitLane ? euclideousKit.padFeel(lineIndex) : 0
                            // MIX DRUMS §2: the per-part NUDGE for this drum hit — DRUM (riff bus) and SECOND DRUM (notes bus) each by their own ms, keyed on the bus. Non-drum ⇒ notesBus 0 ⇒ no shift ⇒ byte-identical.
                            euclideousStrikeNudgeRiffBeats = kitLane ? euclideousNudgeBeats(ms: euclideousKit.riffNudge(lineIndex), tempo: tempo) : 0
                            euclideousStrikeNudgeNotesBeats = kitLane ? euclideousNudgeBeats(ms: euclideousKit.stackNudge(lineIndex), tempo: tempo) : 0
                            euclideousStrikeNudgeNotesBus = kitLane ? notesBus : 0
                            euclideousHitSwapActive = !euclideousStrikeIsHoldPreview && (hitSwapWholeNote != nil || layerSwapNote != nil)   // KIT HOLD EVERY HIT: a preview hit is never a swap (its note stays on its own part)
                            euclideousHitSwapWhole = hitSwapWholeNote != nil
                            euclideousHitSwapNote = hitSwapWholeNote ?? layerSwapNote ?? -1
                            // FILL POOL §2.4/§2.7: inside a drum-fill region the lane's own swap decision sounds nothing, so it must not tag the fill's notes either
                            // (the tag picks the part for a held part solo and the roll's second-drum mark). The KIT-side pool note is the hit's KIT note; a
                            // DRUM-side one and GAPS's own drum stay the DRUM part's.
                            if kitLane, euclideousFillPoolLitNow != 0, !euclideousStrikeIsHoldPreview {
                                euclideousHitSwapActive = fillKitNote >= 0; euclideousHitSwapWhole = false; euclideousHitSwapNote = fillKitNote
                            }
                            // …and on a LAND step the hit also carries the LAND note, which belongs to its own side: a SWAP target there marks its swap note by
                            // pitch, not the whole hit (else a DRUM-side LAND note would be filed under the KIT part).
                            if kitLane, euclideousFillLandNow { euclideousHitSwapWhole = false }
                            // KIT GRID PLAY §5.1: only the normal second drum's pass entry names a kit rank — a drum-fill region's KIT note (tagged above) stays 0
                            euclideousHitKitRank = (euclideousHitSwapActive && !(kitLane && euclideousFillPoolLitNow != 0)) ? secondDrumKitRank : 0

                            // DRUM LADDER (ferry 2026-11-29, §2.6/§2.7; AMENDMENT 2, 2026-11-30): FLAM + ROLL on the chosen rank's role, for every drum pitch (the main + any LAYER copy — §2.8). The engine schedules FORWARD only, so both
                            // use the same shape: the ONSET strike is the FIRST, quiet strike (60 % of the role velocity, §2.1 rise, a short gate) and the loud 100 % SECOND strike is deferred via the echo ring (feedDelay/decay 1 =
                            // a clean single strike, its own note-off). FLAM's second strike is a fixed 20 ms late (§4, unchanged); ROLL's is a fixed 1/32 NOTE late, LOCKED TO TEMPO (amd 2 §1.1 — was gap-derived, which hung on sparse
                            // lanes), each strike ≤ 80 % of a 1/32 (§1.2), and the ROLL REPLACES any mask ratchet on this hit (§1.3). A FLAM or ROLL on a LONELY hit (its next hit > 2 lane-steps away) demotes to a plain ACCENT —
                            // one strike at full role velocity (amd 2 §3). GHOST/NORMAL/ACCENT (and a demoted flam/roll) just strike once at the role velocity.
                            var rollSuppressRatchet = false   // amd 2 §1.3: set when a ROLL fires on this hit ⇒ `emitHit` drops the mask ratchet below
                            if euclideousKit.kitOn(lineIndex), pitchCount > 0, !hitForcedGhost {   // DRUM GRID §3.2: a VARIATION-ghosted hit is a single quiet strike — no flam/roll
                                let flam20 = 0.020 * (tempo / 60.0)
                                let rollSpace = euclideousDrumRollSpacingBeats   // amd 2 §1.1: a fixed 1/32 note, tempo-locked (independent of rate / step / note-length / gate / gap)
                                let rollGateCap = 0.8 * rollSpace                // amd 2 §1.2: a roll strike is no longer than 80 % of a 1/32 (= 0.1 beat)
                                let saveLane = euclideousStrikeLane; euclideousStrikeLane = Int8(lineIndex); defer { euclideousStrikeLane = saveLane }
                                for j in 0..<pitchCount where (pitchChanceSilent >> UInt16(j)) & 1 == 0 {   // §7: a CHANCE-silenced pitch gets no flam/roll (onset demote + deferred loud strike skipped); its onset is suppressed in emitHit too
                                    if drumRiffIn { continue }   // DRUM VELOCITY TAB §2.4: no ladder role on a DRUM lane — neither drum flams or rolls   // VELOCITY-ONLY (Paul 2026-12-05): a riff-IN lane's MAIN drum never flams/rolls — the riff is pure dynamics. The SECOND drum keeps its SWAP-range ladder role (MISSES GHOST etc.), so it is not skipped
                                    let ri = Int(euclideousKit.role(lane: lineIndex, rank: max(0, Int(pitchRank[j] & 0x0F) - 1)))
                                    guard ri >= 0, ri < EuclideousDrumRole.allCases.count, finalPitch(pitches[j], oct: 0) != nil else { continue }
                                    // amd 2 §3: the role this hit SOUNDS — a lonely flam/roll demotes to ACCENT (one full-velocity strike). `nextHitGapBeats` is the base chain pattern's gap (mask-oblivious); FILL/ALT not counted (device-owed).
                                    // DRUM COUNT (§2.6): the SECOND drum's demote reads its SOURCE's next-hit gap (`secondDrumSourceGap`), not the target's — "counted on the lane's rhythm as if the second drum were off". Equal to `nextHitGapBeats` when DELAY 0 ⇒ byte-identical.
                                    let gapForDemote = (j == secondDrumPitchIdx) ? secondDrumSourceGap : nextHitGapBeats
                                    let role = euclideousDrumRoleSounds(EuclideousDrumRole.allCases[ri], nextHitSteps: sub > 0 ? gapForDemote / sub : 0)
                                    guard role == .flam || role == .roll else { continue }   // demoted / GHOST / NORMAL / ACCENT: the onset strike stands as the single full-velocity hit
                                    let base = Int(pitchVel[j])   // the pad base; FLAM/ROLL role velocity is 100, so the absolute emitted velocity == base
                                    let bus = UInt8(truncatingIfNeeded: pitchBus[j])
                                    let v0 = euclideousDrumRollStrikeVel(roleVel: base, i: 0, n: 2)   // the onset / first strike — 60 %
                                    let v1 = euclideousDrumRollStrikeVel(roleVel: base, i: 1, n: 2)   // the deferred / second strike — 100 %
                                    let spacing = role == .flam ? flam20 : rollSpace
                                    let deferredGate = role == .roll ? min(gateBeatsOf(j), rollGateCap) : gateBeatsOf(j)
                                    pushEchoTail(onset: mTickBeat, note: UInt8(clamping: pitches[j]), vel: UInt8(clamping: v1), rank: pitchRank[j], busMask: bus,
                                                 timeBeats: spacing, repeats: 1, feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0, gateBeats: deferredGate)   // the loud 2nd strike
                                    pitchVel[j] = UInt8(max(1, v0))   // the onset strike is now the quiet first strike
                                    if role == .roll {
                                        // amd 2 §1.2: cap the onset's emitted gate at the same 80 %-of-a-1/32 (gateBeats ≈ gate · nextHitGapBeats in the no-tie case, so divide the cap by the gap). Device-owed under RING / an odd tie.
                                        pitchGate[j] = min(pitchGate[j], rollGateCap / max(nextHitGapBeats, 1e-6))
                                        rollSuppressRatchet = true
                                    } else {
                                        pitchGate[j] = min(pitchGate[j], 0.08)   // FLAM grace stays short (§2.6; device-owed exact 15 ms, floored by the 5 ms minimum)
                                    }
                                }
                            }

                            // ANSWER ferry (2026-11-02), 4a: everything from here to the end of the hit — the mask, the lane's MIX stage (LANES mute / solo, HOCKET, the legato reconcile, the strikes, the ratchets, the ROLL / RUN spread, the
                            // emitter ratchets, the CC, the REPEAT cache, NOTE VIEW) — is `emitHit(asLane:)`, so TRADE (4d) can run the SAME code for another lane. Called with this lane (`ownLineIndex`) it is the old code, line for line:
                            // the inner `lineIndex` / `riffBus` / `notesBus` / `maskedChancePassed` / `lanesSeqMuted` / `nvSent` shadow the lane's own, and are the lane's own values again when the emit lane is this lane.
                            let ownLineIndex = lineIndex
                            let ownRiffBus = riffBus, ownNotesBus = notesBus
                            let ownMaskedChancePassed = maskedChancePassed
                            let ownLanesSeqMuted = lanesSeqMuted
                            let ownNvSent = nvSent
                            func emitHit(asLane emitLane: Int) {
                                let lineIndex = emitLane
                                let riffBus = emitLane == ownLineIndex ? ownRiffBus : FourfoldPorts.busMask(lane: emitLane, part: .riff)
                                let notesBus = emitLane == ownLineIndex ? ownNotesBus : FourfoldPorts.busMask(lane: emitLane, part: .notes)
                                let maskedChancePassed = emitLane == ownLineIndex && ownMaskedChancePassed   // the mask is a lane's own generation: a traded-in hit is never masked
                                let lanesSeqMuted = emitLane == ownLineIndex ? ownLanesSeqMuted : tradeLaneIsSilenced(emitLane, atBeat: mTickBeat)
                                let nvSent = emitLane == ownLineIndex ? ownNvSent : (isEuclideousRow && chopMask(cell, m: mTickBeat, S: S, base: riffBus | notesBus) != 0)
                                // DRUM GRID AMD 2 §7: pitch j is CHANCE-silenced on the OWN emit only (a TRADE re-voices a different set — the bits don't apply). Silenced ⇒ its strikes + deferred tails + display are skipped; the counters above ran off the full pitchCount.
                                func pitchSilenced(_ j: Int) -> Bool { emitLane == ownLineIndex && (pitchChanceSilent >> UInt16(j)) & 1 != 0 }
                                let savedStrikeLane = euclideousStrikeLane
                                euclideousStrikeLane = Int8(emitLane)
                                defer { euclideousStrikeLane = savedStrikeLane }
                                // EUCLID MASK — REPEAT (Paul 2026-10-10 ferry §3, widened for this ferry): "holding
                                // the riff walk" is read as holding the WHOLE per-tick decision, same as the
                                // existing top-of-function REPEAT-HOLD-CONTINUATION block for this lane — a
                                // triggering tick here REPLACES the just-resolved merged set with the WHOLE cached
                                // set from the last genuine strike (not just one note), via the widened
                                // `euclideousLastSoundedNotes`/`Count` (NOT the singular `euclideousLastSoundedNote`,
                                // which stays exclusively owned by the OLD/non-Euclideous paths below). Special-
                                // cased BEFORE the generic `maskTransform` call — that function's own `.repeatNote`
                                // case only knows how to substitute ONE note, and must stay that way for its other
                                // (non-Euclideous) callers.
                                if maskedChancePassed && mm.modeResolved == .repeatNote {
                                    let cachedN = euclideousLastSoundedCount[lineIndex]
                                    if cachedN > 0 {
                                        pitchCount = min(9, cachedN)
                                        notesPitchMask = 0; notesSlotBits = ~0   // a replayed set strikes together (no spread)
                                        for i in 0..<pitchCount {
                                            pitches[i] = Int(euclideousLastSoundedNotes[lineIndex * 9 + i])
                                            pitchVel[i] = euclideousLastSoundedVels[lineIndex * 9 + i]
                                            pitchGate[i] = euclideousLastSoundedGates[lineIndex * 9 + i]; polyBeats[i] = 0; pitchRank[i] = euclideousLastSoundedRanks[lineIndex * 9 + i]   // PLAY AS ROWS: the replayed strike carries its original pool rank
                                            let cb = Int(euclideousLastSoundedBus[lineIndex * 9 + i])
                                            pitchOuts[i] = 0xFF; pitchBus[i] = cb >= 0 ? cb : Int(riffBus)   // THE NINE PORTS: back out on the port each pitch first struck on (a notes-layer pitch stays on the notes port)
                                            if pitchBus[i] == Int(notesBus) { notesPitchMask |= UInt16(1) << UInt16(i) }   // …and keeps the notes layer's TIE extension
                                        }
                                    }
                                    euclideousMaskRepeatRemaining[lineIndex] = mm.repeatCountResolved - 1
                                    let repGb = gateBeatsOf(0)   // NOTE VIEW's one duration: pitch 0's (the riff note when the hit has one)
                                    let repHandled = reconcileEuclidLegato(lineIndex: lineIndex, pitches: pitches, pitchCount: pitchCount, vels: pitchVel, gates: pitchGate,
                                                                            tau: mTickBeat, isRatchetThisHit: false, overlapBeats: overlapBeats10ms, busOf: busOf, outsOf: outsOf, ranks: pitchRank)
                                    for j in 0..<pitchCount where repHandled & (UInt16(1) << UInt16(j)) == 0 {
                                        strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: gateBeatsOf(j), octave: 0, explicitNote: pitches[j], rank: pitchRank[j], explicitVel: pitchVel[j], busOverride: busOf(j), outsOverride: outsOf(j))
                                    }
                                    euclideousLastSoundedCount[lineIndex] = pitchCount
                                    // The trigger caches the WHOLE set — notes, velocities AND (MIX ferry) gates. It used to write only the notes, so a REPEAT
                                    // that triggered on the lane's very first hit (nothing cached yet) replayed stale/zero velocities; with per-pitch gates
                                    // a zero cached gate would floor every replay to the 5 ms minimum. When the set came FROM the cache these writes are
                                    // idempotent.
                                    for i in 0..<pitchCount {
                                        euclideousLastSoundedNotes[lineIndex * 9 + i] = Int8(clamping: pitches[i])
                                        euclideousLastSoundedVels[lineIndex * 9 + i] = pitchVel[i]
                                        euclideousLastSoundedGates[lineIndex * 9 + i] = pitchGate[i]
                                        euclideousLastSoundedBus[lineIndex * 9 + i] = Int16(truncatingIfNeeded: pitchBus[i])
                                        euclideousLastSoundedRanks[lineIndex * 9 + i] = pitchRank[i]
                                    }
                                    if nvSent {
                                        var nc = 0
                                        for j in 0..<pitchCount where nc < Router.noteViewMaxNotes && !pitchSilenced(j) { if let p = finalPitch(pitches[j], oct: 0) { nvScratch[nc] = p; nvVelScratch[nc] = pitchVel[j]; nvDestScratch[nc] = Int8(truncatingIfNeeded: pitchBus[j].trailingZeroBitCount); nc += 1 } }   // §7.5: a CHANCE-silenced pitch lights no role glyph / sounding mark
                                        if nc > 0 {
                                            let (onset, duration) = nvTiming(repGb)
                                            // WIPE TELEMETRY: a REPEAT TRIGGER (this branch) still reports the
                                            // riff position actually READ this tick (`wipeColumn`/`wipeRankOut`,
                                            // already computed above from the CURRENT hit's own riff resolution,
                                            // before REPEAT's own cached-set substitution replaced the SOUNDING
                                            // pitches) — mirrors the OLD single-note code's identical behaviour
                                            // exactly (its own wipeRank/wipeEligible were computed from the
                                            // current tick's rank, independent of whatever REPEAT went on to
                                            // substitute). Only -1/-1 when riff is off/FILL/SKIP-degraded this
                                            // tick, same as every other push site.
                                            pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: tieOf(0) > 0 ? 3 : 0, noteCount: nc,
                                                               column: wipeColumn, rank: wipeRankOut, hasRiffNote: hadRiffNote, riffCount: nvRiffLead(), withVels: true, cellColumn: wipeCellColumn)
                                        }
                                    }
                                    return
                                }

                                // HIT-WIDE MASK (ferry "Mask" §5): "the three-note [CHORD] mode applies to one
                                // note per hit: the riff note when the riff is on, otherwise the highest lit
                                // note" — generalized (Q2) to every mode needing a single representative
                                // (rank,note): MUTE/RATCHET/CHORD/OCT/ACCENT/SWELL all read ONE shared decision
                                // here, applied to the WHOLE merged set below. MIRROR/LEAP/CLIMB already ran,
                                // riff-rank-only, inside the `if riffOn` block above — not re-run here.
                                var repRank = riffRank, repNote = riffNote
                                if !hadRiffNote {
                                    repNote = pitches[0..<pitchCount].max() ?? pitches[0]
                                    repRank = thisLaneCount   // best-effort fallback: CHORD's own resolveRank below only needs A pool rank for its interval offsets, not which specific toggle produced this exact pitch
                                    // PLAY AS ROWS: the representative's pool rank, nearest by pitch (the play list the old lookup read is gone). Never 0 — fall back to the pool size (the old code's own fallback) so a mask strike always names a rank, even when the note came from a now-released pool; the mask is inert in production anyway.
                                    let repRankNearest = euclideousPoolRankOf(laneNotes(lineIndex), note: repNote)
                                    repRank = repRankNearest > 0 ? Int(repRankNearest) : max(1, thisLaneCount)
                                }
                                let maskOct = hadRiffNote ? riffOctave : octave
                                // RIFF/NOTES SPLIT: the representative's own base velocity, layer-aware — mirrors
                                // `maskOct` exactly, one line up.
                                let repVelBase: UInt8 = hadRiffNote ? UInt8(velocityAbsolute) : notesVel
                                // MIX TAB: …and its gate (§7.4) — mask-added notes (CHORD intervals; ratchet repeats inherit per pitch) take the gate of the
                                // pitch they come from: the riff pitch when the hit has one, otherwise the notes layer (the `maskOct` rule again).
                                let repGateBase = euclideousExtraPitchGate(hadRiffNote: hadRiffNote, gate: gate, notesGate: notesGate)
                                let resolveRank: (Int) -> Int? = { r in riffResolve(rank: r, oct: maskOct, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) }
                                let xf = maskTransform(rank: repRank, note: repNote, vel: repVelBase, lineIndex: lineIndex,
                                                       mm: mm, maskedChancePassed: maskedChancePassed, resolveRank: resolveRank)
                                // LANES SEQUENCER MUTE (2026-10-14 ferry §5): "the walk/cursor keeps advancing
                                // as normal — only the final emission is suppressed," exactly MASK's own MUTE
                                // mode's existing contract one line below, so it's folded into the SAME check
                                // rather than a parallel branch — everything above this point (the riff walk,
                                // the lit-notes merge, the mask-ordinal roll) has already run unconditionally.
                                if xf.muted || lanesSeqMuted {
                                    // GATE/legato §2.4: MUTE is a mask-level silence of the whole hit — the notes
                                    // still end here, at this hit's time + overlap, not later.
                                    reconcileEuclidLegato(lineIndex: lineIndex, pitches: [], pitchCount: 0, vels: [], gates: [],
                                                           tau: mTickBeat, isRatchetThisHit: false, overlapBeats: overlapBeats10ms, busOf: busOf, outsOf: outsOf, ranks: pitchRank)
                                    // GATE TAB (review 2026-12-09): a per-lane-muted hit also ends the lane's NEXT holds — one struck earlier in the window the mute boundary fell in
                                    // opened after the window's mute sweep, and nothing else would end it before the lane's first hit after the unmute.
                                    if lanesSeqMuted, isEuclideousRow, lineIndex >= 0, lineIndex < 4, laneRatchets.laneOn(lineIndex) { dropLaneRatchetTails(slot: lineIndex * 2); dropLaneRatchetTails(slot: lineIndex * 2 + 1) }   // DRUM RATCH §3.9: a muted lane's pending strikes go
                                    if lanesSeqMuted { euclideousEndNextHolds(lane: lineIndex, at: Int64(sampleOf(musical: mTickBeat, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a)), out: out) }
                                    return
                                }   // MUTE: "applies to the whole hit" — silent; the walk already advanced normally above
                                // OCT/ACCENT/SWELL (Q2: "on the whole hit") — the DELTA `maskTransform` applied to
                                // the one representative is applied identically to every OTHER pitch in the merged
                                // set, each independently clamped (a different starting pitch can clip differently
                                // at the extremes — an accepted edge case, same as every other per-note octave/
                                // velocity clamp in this file).
                                let noteDelta = xf.note - repNote
                                let vel = xf.vel
                                // RIFF/NOTES SPLIT: ACCENT/SWELL's delta now applies to each pitch's OWN already-
                                // differentiated velocity, not a single shared scalar. CHORD's extras are seeded at
                                // `repVelBase` (pre-delta — matching how they're ALSO seeded at the pre-`noteDelta`
                                // resolved note, never `xf.note` directly) so the uniform loop below lands them at
                                // exactly `xf.vel`, not double-counted.
                                let velDelta = Int(xf.vel) - Int(repVelBase)
                                for extra in xf.extra {   // CHORD's own stab notes, deduped against everything already in the set
                                    let before = pitchCount
                                    addPitch(extra, vel: repVelBase, gate: repGateBase)
                                    // GATE TAB §2.3 (MIX TAB §7.4's rule): with no riff pitch on the hit the extras come from the stack — they take its gate length (and TIE / RING), not the riff's
                                    if !hadRiffNote, pitchCount > before { notesPitchMask |= UInt16(1) << UInt16(before) }
                                }
                                for i in 0..<pitchCount {
                                    let shifted = pitches[i] + noteDelta
                                    if shifted >= 0 && shifted <= 127 { pitches[i] = shifted }
                                    pitchVel[i] = UInt8(max(1, min(127, Int(pitchVel[i]) + velDelta)))
                                }
                                // PER-PART SOLO (MIX v2 ferry 2026-11-05, §7.3): a part the solo masks silence keeps walking (everything above has run) and emits nothing — its pitches leave the set here, ahead of the HOCKET remap (a silenced
                                // SOURCE part passes nothing) and again after it (a silenced DESTINATION part swallows a passed line). A lane with NEITHER part audible took the whole-hit early return above; with both masks 0 `soloPartBits` is 0 and
                                // nothing here runs. Returns true when the hit has no pitch left (it then ends what the lane held, exactly as a muted hit does).
                                func dropSoloSilencedPitches() -> Bool {
                                    guard soloPartBits != 0 else { return false }
                                    var w = 0, dropped = false
                                    var newPitchMask: UInt16 = 0
                                    var newSlotBits: UInt64 = ~0
                                    for j in 0..<pitchCount {
                                        // MOMENTARY PART SOLO on a DRUM lane (Paul 2026-12-03): both drums share the riff BUS
                                        // (§1.4), but their PART identity differs — the MAIN drum is PLAY DRUM (riff, gated by
                                        // riffOn) and the SECOND drum is PLAY SWAP (notes, gated by notesOn). So for the SOLO test
                                        // the second drum reads as the NOTES part (bit 2n+1), letting a held PLAY SWAP solo it alone
                                        // and a held PLAY DRUM the main alone. Identified by VALUE (the test rollNoteStruck /
                                        // pushEchoTail use), robust to any pitch compaction. Non-drum pitches keep `pitchBus[j]`, so
                                        // every melodic lane — and the whole golden / stress corpus, which has no drum lane — is
                                        // byte-identical. (The mid-note cut sweep still keys on the shared bus; a drum ring is short,
                                        // so engaging the solo re-strikes rather than leaving it — device-owed.)
                                        let soloBit = (kitLane && euclideousHitSwapActive && (euclideousHitSwapWhole || Int(pitches[j]) == euclideousHitSwapNote))
                                                      ? (1 << (2 * lineIndex + 1)) : pitchBus[j]
                                        if soloBit > 0 && soloPartBits & soloBit != 0 { dropped = true; continue }
                                        let nib = (notesSlotBits >> UInt64(4 * j)) & 0xF
                                        pitches[w] = pitches[j]; pitchGate[w] = pitchGate[j]; polyBeats[w] = polyBeats[j]; pitchRank[w] = pitchRank[j]; pitchVel[w] = pitchVel[j]; pitchRaw[w] = pitchRaw[j]; pitchBus[w] = pitchBus[j]; pitchOuts[w] = pitchOuts[j]
                                        if (notesPitchMask >> UInt16(j)) & 1 != 0 { newPitchMask |= UInt16(1) << UInt16(w) }
                                        newSlotBits = (newSlotBits & ~(UInt64(0xF) << UInt64(4 * w))) | (nib << UInt64(4 * w))
                                        w += 1
                                    }
                                    guard dropped else { return false }
                                    for j in w..<pitchCount { pitchBus[j] = -1; pitchOuts[j] = 0xFF }
                                    pitchCount = w
                                    notesPitchMask = newPitchMask; notesSlotBits = newSlotBits
                                    hadRiffNote = hadRiffNote && (0..<w).contains { (newPitchMask >> UInt16($0)) & 1 == 0 }   // the riff note survives only while a riff-layer pitch does
                                    if pitchCount == 0 {
                                        reconcileEuclidLegato(lineIndex: lineIndex, pitches: [], pitchCount: 0, vels: [], gates: [],
                                                               tau: mTickBeat, isRatchetThisHit: false, overlapBeats: overlapBeats10ms, busOf: busOf, outsOf: outsOf, ranks: pitchRank)
                                        return true
                                    }
                                    return false
                                }
                                if dropSoloSilencedPitches() { return }
                                // GATE FOLLOWS THE RHYTHM (2026-10-13 ferry): the below-100%/REPEAT-cache gate is
                                // now `gate * nextHitGapBeats` (the gap to the lane's OWN next real pattern hit),
                                // floored at 5ms, plus TIE's own forward extension — replaces the old fixed
                                // `min(sub * gate, S * 0.95)`, which measured against the lane's constant rate
                                // rather than the pattern's own real spacing. The old `S * 0.95` column-overflow
                                // clamp is obsolete: `gate * nextHitGapBeats` can at most equal `nextHitGapBeats`
                                // exactly at gate=1.0 (the legato case, handled by reconcile below, never reaches
                                // this formula at all), so a below-100% note can never overlap into the next hit
                                // by construction (§1.4's "no overlaps" falls out for free).
                                // (MIX TAB: no single per-hit length any more — every pitch below takes `gateBeatsWithTie(pitchGate[j], tieExt)`.)
                                func cacheWholeSet() {
                                    // REPEAT's own widened cache target (this ferry) — the WHOLE merged set, so a
                                    // FUTURE hold correctly replays every pitch from THIS genuine strike. Written
                                    // after the OCT/ACCENT/SWELL delta + CHORD extras, matching what actually
                                    // struck. Harmless/idempotent on a REPEAT-triggered tick too (matches the OLD
                                    // per-note code's own "always re-cache, even a substituted note" behaviour).
                                    let n = min(9, pitchCount)
                                    euclideousLastSoundedCount[lineIndex] = n
                                    for i in 0..<n {
                                        euclideousLastSoundedNotes[lineIndex * 9 + i] = Int8(clamping: pitches[i])
                                        euclideousLastSoundedVels[lineIndex * 9 + i] = pitchVel[i]
                                        euclideousLastSoundedGates[lineIndex * 9 + i] = pitchGate[i]
                                        euclideousLastSoundedBus[lineIndex * 9 + i] = Int16(truncatingIfNeeded: pitchBus[i])
                                        euclideousLastSoundedRanks[lineIndex * 9 + i] = pitchRank[i]
                                    }
                                    // NOTES TAB (§7.2): remember the pitch the riff note sounded as, so a tied rest after this hit never re-strikes it from the notes layer. A hit without a riff note clears it — except a tied rest, which carries the riff note from before.
                                    if scrubNaturalRawRank >= 0 {
                                        // Scrub §3.5: a riff hold is active — keep the held pitch at the NATURAL note (what the riff would have held), not the substituted one, so after release a TIE rest carries exactly what it would have. (Only ON REST = TIE ever reads this; a natural rest under TIE keeps the prior natural value, else it clears.)
                                        let nr = scrubNaturalRawRank
                                        let invN = (riffInvert && nr >= 1) ? (9 - nr) : nr
                                        let transN = invN >= 1 ? invN + melodyTranspose : invN
                                        if transN >= 1, let nn = riffResolve(rank: transN + euclideousFillRankOffsetNow, oct: altRiffOct, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) {
                                            euclideousHeldRiffPitch[lineIndex] = nn + noteDelta
                                        } else if riffOnRest != .tie {
                                            euclideousHeldRiffPitch[lineIndex] = -1
                                        }
                                    } else if hadRiffNote { euclideousHeldRiffPitch[lineIndex] = riffNote + noteDelta } else if restEnd != 2 { euclideousHeldRiffPitch[lineIndex] = -1 }
                                    euclideousLastSoundedVel[lineIndex] = vel   // UNCHANGED — stays shared with the legacy non-Euclideous `.repeatNote` path; never widened/removed
                                }
                                // RATCHET (ferry "Mask" §5: "repeats the whole hit, all notes") — ONE shared roll
                                // for the hit (`maskRatchetReps` called ONCE, against the representative rank —
                                // the Phase A per-rank-independent seed fix stays fully intact for the OLD, non-
                                // Euclideous NOTE-mode-pick path below, which still needs it for its own multi-
                                // note picks; calling it ONCE per hit here is what makes it shared, not a change
                                // to the function itself). Resolved BEFORE reconcile so `isRatchetThisHit` can be
                                // passed accurately — ferry §3.2: "repeats are deliberate strikes, so they never
                                // merge, even at 100%" — a ratchet hit always reconciles (closing out whatever was
                                // previously legato-held) but is never itself tracked as held.
                                // FX CC (§8): ONE message per hit, at the hit's own sample, BEFORE any note-on at it (it goes out ahead of the reconcile and every strike below) and
                                // before the first strike of a ratcheted hit — also on a hit whose pitches all carry on legato. It reaches the notes' own buses, own cable + the ALL
                                // cable, on each bus's stamped channel (`emitModCC`, forced past MOD's dedup). Only hits that sound get here: tied, muted, rest and silent hits returned.
                                // §8.4: only a hit that SOUNDS sends a CC — a pitch pushed outside MIDI 0…127 (a far NOTE move plus TRANSPOSE) is dropped by `strikeChord`, so a hit whose
                                // every pitch is dropped is silent and sends nothing.
                                // EMITTER RATCHET (RATCH tab ferry, 2026-10-28) §2: an EMITTER HIT on output X is a processed lane hit that sends at least one note on X. By here every production silencer has returned (rhythm miss, LANES mute / solo, mask
                                // MUTE / PAUSE, FX TIE and a tied or skipped rest, AVOID, a hocket swallow), and the part routing and the hocket remap are done, so `emitOutsOf` is exactly the set of outputs each pitch leaves on. Each output the hit
                                // leaves on counts it (ON or not — the count never depends on the switch) and decides, with its own pattern + CHANCE, whether the hit ratchets there. Two lanes hitting one output at the SAME sample (same window) count once
                                // and share the decision. A rest hit on which only the notes layer plays reaches here with its notes, so it counts; a hit whose every pitch falls outside MIDI 0…127 sends nothing and does not.
                                var emitRatchetOuts: UInt8 = 0, emitMissedOuts: UInt8 = 0
                                var emitN = SIMD4<UInt8>(repeating: 0)
                                func emitOutsOf(_ j: Int) -> UInt8 {
                                    if let o = outsOf(j) { return o & 0x0F }
                                    return pitchBus[j] > 0 ? partOut[pitchBus[j].trailingZeroBitCount] & 0x0F : 0
                                }
                                if isEuclideousRow && emits {
                                    var hitOuts: UInt8 = 0
                                    for j in 0..<pitchCount where finalPitch(pitches[j], oct: 0) != nil { hitOuts |= emitOutsOf(j) }
                                    if hitOuts != 0 {
                                        let hitSample = Int64(sampleOf(musical: mTickBeat, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a))
                                        // RESTART (2026-11-03): the host bar the hit falls on (same `.rounded(.down)` as `barIndex` elsewhere), so each output can restart its count every N bars. FREE (0) passes Int64.min — the counter then never restarts, so the whole path is byte-identical.
                                        let hitBarBeats = max(1e-9, beatsPerBar)
                                        for x in 0..<4 where (hitOuts >> UInt8(x)) & 1 != 0 {
                                            // RATCH LENGTH §3.3: this hit takes over output x — choke the LENGTH 2/3/4 spill an EARLIER hit left pending on x (that output only), before this hit lays its own strikes. Skipped entirely unless some emitter can spill (byte-identical for every ½/1 document).
                                            if emitterSpillAny { chokeEmitterTails(output: x, hitBeat: mTickBeat) }
                                            let rb = emitterRatchets[x].restartBars
                                            let rk: Int64 = rb > 0 ? Int64(((mTickBeat + 1e-9) / (Double(rb) * hitBarBeats)).rounded(.down)) : Int64.min
                                            let d = emitterCounter.hit(cfg: emitterRatchets[x], output: x, countsSteps: emitterRatchets.countsSteps, laneStep: localT, window: emitterWindowSerial, sample: hitSample, restartKey: rk)
                                            if d.missed { emitMissedOuts |= UInt8(1) << UInt8(x) }
                                            if d.ratchets {
                                                // RATCH v2 §3.5: the beat-width cap on the hit's SHORTEST strike slot (BEND makes them uneven); FILL-scaled step `subAtHit`. LENGTH 1 / BEND 0 == today's FIT cap exactly. If it lowers n below 2 the hit plays once (the `n >= 2` gate).
                                                // RATCH LENGTH §2.3: resolve AUTO → a concrete length for THIS lane rate (maxCount = the worst-case strike count, so AUTO's length is stable across hits); the strike layout re-resolves the same way.
                                                let effLen = emitterStrikeResolveLength(emitterRatchets[x].length, stepBeats: subAtHit, tempo: tempo, maxCount: emitterRatchets[x].maxCount)
                                                let n = emitterStrikeCappedCount(n: d.strikes, length: effLen, bend: emitterRatchets[x].bend, stepBeats: subAtHit, tempo: tempo)
                                                if n >= 2 { emitRatchetOuts |= UInt8(1) << UInt8(x); emitN[x] = UInt8(n) }
                                            }
                                        }
                                        emitterIndexLive = emitterCounter.indexPacked
                                    }
                                }
                                // DRUM RATCH ON THE LANES §3: the lane's own two ratchets. A part whose step is due (judged with the tick's walks) decides with its own count; where it strikes n times, every note that part sends on
                                // this hit is struck n times on every output it leaves on (§3.1) — less the outputs whose OWN ratchet strikes this hit, which keep their strikes (§3.8). LAND's note is never struck (§3.5), and a
                                // FILL region's slot never gets here with a judged step. Before deciding, a part that sends a note drops its own pending strikes from earlier hits (§3.2: the choke, by lane and part).
                                var laneN = SIMD2<UInt8>(repeating: 0), laneBits: UInt16 = 0, laneFeed: UInt8 = 0
                                func lanePartOf(_ j: Int) -> Int { pitchBus[j] > 0 ? Int(pitchBus[j].trailingZeroBitCount) & 1 : 0 }
                                if laneRatchValid, isEuclideousRow, emits, emitLane == ownLineIndex, lineIndex >= 0, lineIndex < 4 {
                                    for part in 0..<2 {
                                        let slot = lineIndex * 2 + part, cfg = laneRatchets[slot]
                                        guard cfg.on else { continue }
                                        var sends = false
                                        for j in 0..<pitchCount where lanePartOf(j) == part && !pitchSilenced(j) && finalPitch(pitches[j], oct: 0) != nil { sends = true; break }
                                        if sends, cfg.length.spills { chokeEmitterTails(output: 8 + slot, hitBeat: mTickBeat) }
                                        guard part == 0 ? laneRatchDrumDue : laneRatchKitDue else { continue }
                                        let d = laneRatchetDecide(cfg, slot: slot, v: part == 0 ? laneRatchDrumV : laneRatchKitV)
                                        if d.missed && sends { laneFeed |= UInt8(0x08) << UInt8(4 * part) }
                                        let n = laneRatchetStrikeCount(cfg, d, stepBeats: subAtHit, tempo: tempo)
                                        if n >= 2 { laneN[part] = UInt8(n) }
                                    }
                                    if laneN[0] >= 2 || laneN[1] >= 2 {
                                        for j in 0..<pitchCount where j != landPitchIdx && laneN[lanePartOf(j)] >= 2 && emitOutsOf(j) & ~emitRatchetOuts != 0 {
                                            laneBits |= UInt16(1) << UInt16(j)
                                            if !pitchSilenced(j) && finalPitch(pitches[j], oct: 0) != nil { let part = lanePartOf(j); laneFeed |= (laneN[part] & 0x07) << UInt8(4 * part) }
                                        }
                                    }
                                }
                                // The outputs a pitch still strikes on the ordinary way: its outputs less those the emitter ratchet takes over (§3.3: copies on every other output strike as they would without this feature). With no output ratcheting this is
                                // `outsOf` itself, so the whole engine below is the old one, bit for bit. A pitch left with no ordinary output (`emitOnlyBits`) strikes nothing there but keeps its place in the ROLL / RUN order.
                                var emitOnlyBits: UInt16 = 0
                                if emitRatchetOuts != 0 {
                                    for j in 0..<pitchCount { let all = emitOutsOf(j); if all & emitRatchetOuts != 0 && all & ~emitRatchetOuts == 0 { emitOnlyBits |= UInt16(1) << UInt16(j) } }
                                }
                                func outsStrike(_ j: Int) -> UInt8? {
                                    if (laneBits >> UInt16(j)) & 1 != 0 { return 0 }   // DRUM RATCH: every output of this pitch is struck by a ratchet (its lane's, or an output's own)
                                    guard emitRatchetOuts != 0 else { return outsOf(j) }
                                    let all = emitOutsOf(j)
                                    return all & emitRatchetOuts == 0 ? outsOf(j) : all & ~emitRatchetOuts
                                }
                                // A DEFERRED strike of a pitch with no explicit output set still follows the part's routing when it falls due, as it always has: the tail names only the outputs the emitter ratchets took over (`outsExclude`).
                                func tailExclude(_ j: Int) -> UInt8 { emitRatchetOuts != 0 && outsOf(j) == nil && emitOutsOf(j) & emitRatchetOuts != 0 ? emitRatchetOuts : 0 }
                                func tailOuts(_ j: Int) -> UInt8? { tailExclude(j) != 0 ? nil : outsStrike(j) }
                                func strikesPlain(_ j: Int) -> Bool { ((emitOnlyBits | laneBits) >> UInt16(j)) & 1 == 0 }
                                // RATCH v2 §2.3/§2.5 (2026-11-15): every note the hit sends on a ratcheting output sounds n times there — strike k at hitBeat + f(k/n)·spanBeats (SPREAD: spanBeats = LENGTH × the FILL-scaled step `subAtHit`;
                                // f the BEND curve), lasting its effective gate as a share of its own slot, at the hit's velocity × the VEL ramp's share (§2.5). Strike 0 fires now; an in-window strike where it belongs; the rest deferred on the echo
                                // ring. §0.2: LENGTH is ½ or 1 only, so every strike starts inside the step — nothing spills, no choke. The DEFAULT (LENGTH 1, BEND 0, VEL FLAT) is the even FIT path below, byte-identical to today. §3.7: a tie extends the last strike.
                                // DRUM RATCH ON THE LANES §2.5: the same layout serves a lane's part (`lanePart` 0 the drum, 1 the kit): its pitches, on the outputs the lane strikes (`unitBit` is then unused), its tails tagged 8 + slot.
                                func ratchetStrikes(_ rc: EmitterRatchetCfg, n: Int, unitBit: UInt8, tag: Int8, lanePart: Int) {
                                    do {
                                        let effLen = emitterStrikeResolveLength(rc.length, stepBeats: subAtHit, tempo: tempo, maxCount: rc.maxCount)   // RATCH LENGTH §2.3: the same AUTO resolution the decision/cap used (maxCount ⇒ stable per emitter)
                                        let evenFlat = rc.bend == 0 && rc.vel == .flat     // BEND 0 + FLAT ⇒ even spacing + one velocity ⇒ today's single-tail path (byte-identical)
                                        let span = emitterStrikeSpanBeats(length: effLen, stepBeats: subAtHit)
                                        for j in 0..<pitchCount where !pitchSilenced(j) {   // §7: a CHANCE-silenced pitch sends nothing on any output (the emitter counters already ticked above)
                                            let xBit: UInt8 = lanePart < 0 ? unitBit : ((laneBits >> UInt16(j)) & 1 != 0 && lanePartOf(j) == lanePart ? emitOutsOf(j) & ~emitRatchetOuts : 0)
                                            guard emitOutsOf(j) & xBit != 0 else { continue }
                                            let nextGap = lanePart >= 0 && tieOf(j) > 0 ? modeGap(second: lanePart == 1).gap : nextHitGapBeats   // a lane ratchet's TIE runs to its own part's next due step
                                            guard let fp = finalPitch(pitches[j], oct: 0) else { continue }
                                            let mode = modeOf(j)
                                            let tieLast = tieOf(j) > 0 || mode   // an ABS / REL hit's last strike has its own length too (§2.7)
                                            let repBusMask = chopMask(cell, m: mTickBeat, S: S, base: busOf(j) ?? bm)
                                            if evenFlat {
                                                let spacing = span / Double(max(1, n))   // = subAtHit/n for LENGTH 1 (today's FIT spacing)
                                                // GATE TAB §2.5: each strike lasts the shorter of the gate length and the time to the next strike, never under MIN NOTE (built: spacing × the part's gate share)
                                                let gate = mode ? modeStrike(j, start: 0, slot: spacing, last: false) : gateAltOf(j) ? max(minGateBeats5ms, spacing * pitchGate[j]) : max(minGateBeats5ms, min(gateLenOf(j), spacing))
                                                let lastGate = mode ? modeStrike(j, start: Double(n - 1) * spacing, slot: spacing, last: true) : tieLast ? max(gate, (nextGap - Double(n - 1) * spacing) + (gateAltOf(j) ? pitchGate[j] * tieOf(j) : min(gateLenOf(j), tieOf(j)))) : gate
                                                euclideousStrikeEndsOnNext = !mode
                                                strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: gate, octave: 0, explicitNote: pitches[j], rank: pitchRank[j], explicitVel: pitchVel[j], busOverride: busOf(j), outsOverride: xBit)
                                                var k = 1
                                                euclideousStrikeEndsPart = false   // review: the 2nd…nth strikes end nothing on the outputs that do not ratchet
                                                while k < n && mTickBeat + Double(k) * spacing < mWinEnd {
                                                    strikeChord(tau: mTickBeat + Double(k) * spacing, velScale: 1.0, gateBeats: tieLast && k == n - 1 ? lastGate : gate, octave: 0, explicitNote: pitches[j], rank: pitchRank[j], explicitVel: pitchVel[j], busOverride: busOf(j), outsOverride: xBit)
                                                    k += 1
                                                }
                                                euclideousStrikeEndsPart = true
                                                guard k < n else { continue }
                                                let lastRegular = tieLast ? n - 2 : n - 1
                                                if k <= lastRegular {
                                                    pushEchoTail(onset: mTickBeat + Double(k - 1) * spacing, note: fp, vel: pitchVel[j], rank: pitchRank[j], busMask: repBusMask, outsOverride: outsOf(j) == nil ? nil : xBit, outsOnly: xBit,
                                                                 timeBeats: spacing, repeats: lastRegular - k + 1, feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0, gateBeats: gate, emitterOut: tag, emitterHitBeat: mTickBeat)
                                                }
                                                if tieLast && k <= n - 1 {
                                                    pushEchoTail(onset: mTickBeat + Double(n - 2) * spacing, note: fp, vel: pitchVel[j], rank: pitchRank[j], busMask: repBusMask, outsOverride: outsOf(j) == nil ? nil : xBit, outsOnly: xBit,
                                                                 timeBeats: spacing, repeats: 1, feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0, gateBeats: lastGate, emitterOut: tag, emitterHitBeat: mTickBeat)
                                                }
                                            } else {
                                                // §2.3 bent spacing / §2.5 per-strike velocity ⇒ ONE deferred tail per strike (a bent run can't share a fixed timeBeats).
                                                for k in 0..<n {
                                                    let start = emitterStrikeStartOffset(k: k, n: n, length: effLen, bend: rc.bend, stepBeats: subAtHit)
                                                    let slot = emitterStrikeSlotBeats(k: k, n: n, length: effLen, bend: rc.bend, stepBeats: subAtHit)
                                                    var gate = gateAltOf(j) ? max(minGateBeats5ms, slot * pitchGate[j]) : max(minGateBeats5ms, min(gateLenOf(j), slot))   // GATE TAB §2.5
                                                    if mode { gate = modeStrike(j, start: start, slot: slot, last: k == n - 1) }
                                                    else if tieLast && k == n - 1 { gate = max(gate, (nextGap - start) + (gateAltOf(j) ? pitchGate[j] * tieOf(j) : min(gateLenOf(j), tieOf(j)))) }   // §3.7
                                                    euclideousStrikeEndsOnNext = !mode
                                                    let vel = UInt8(max(1, min(127, Int((Double(pitchVel[j]) * emitterStrikeVelShare(vel: rc.vel, depth: rc.depth, k: k, n: n)).rounded()))))   // §2.5 ramp, ≥1
                                                    let tau = mTickBeat + start
                                                    if k == 0 || tau < mWinEnd {
                                                        euclideousStrikeEndsPart = k == 0; defer { euclideousStrikeEndsPart = true }
                                                        strikeChord(tau: tau, velScale: 1.0, gateBeats: gate, octave: 0, explicitNote: pitches[j], rank: pitchRank[j], explicitVel: vel, busOverride: busOf(j), outsOverride: xBit)
                                                    } else {
                                                        let tb = max(1e-6, slot)   // the drain fires at onset + timeBeats ⇒ onset = tau − tb
                                                        pushEchoTail(onset: tau - tb, note: fp, vel: vel, rank: pitchRank[j], busMask: repBusMask, outsOverride: outsOf(j) == nil ? nil : xBit, outsOnly: xBit,
                                                                     timeBeats: tb, repeats: 1, feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0, gateBeats: gate, emitterOut: tag, emitterHitBeat: mTickBeat)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                func emitterRatchetStrikes() {
                                    for x in 0..<4 where (emitRatchetOuts >> UInt8(x)) & 1 != 0 { ratchetStrikes(emitterRatchets[x], n: Int(emitN[x]), unitBit: UInt8(1) << UInt8(x), tag: Int8(x), lanePart: -1) }   // n already SPREAD-capped at the decision site (§3.5)
                                    guard laneBits != 0 else { return }
                                    for part in 0..<2 where laneN[part] >= 2 { ratchetStrikes(laneRatchets[lineIndex * 2 + part], n: Int(laneN[part]), unitBit: 0, tag: Int8(8 + lineIndex * 2 + part), lanePart: part) }
                                }
                                let emitMasks: UInt8 = (emitMissedOuts << 4) | emitRatchetOuts
                                var nRep = maskRatchetReps(lineIndex: lineIndex, rank: repRank, mm: mm, maskedChancePassed: maskedChancePassed, sub: sub, tempo: tempo)
                                if rollSuppressRatchet { nRep = nil }   // DRUM LADDER amd 2 §1.3: a ROLL hit's two tempo-locked strikes REPLACE the mask ratchet (a demoted roll does not set the flag ⇒ its ratchet stands)
                                // FILL §2.5 ROLL: a fired hit inside a region strikes 1+round(ROLL·u) times — max with any mask ratchet, riding the shared RATCH path below (repSpacing = subAtHit/nRep, so a RUSH slot's roll rides its own shrinking step). 1 off a fill ⇒ nRep unchanged ⇒ byte-identical.
                                if euclideousFillRollNow > 1 { nRep = max(nRep ?? 1, euclideousFillRollNow) }
                                if nRep != nil { laneBits = 0; laneFeed &= 0x88 }   // DRUM RATCH: a hit the mask's own ratchet or a fill's ROLL already repeats is not struck again by its lane
                                // RUN (§7.4): its notes are never carried on legato and never stay open into the next hit — they take part in the reconcile as ordinary (below-100%) notes, so what the
                                // notes layer was holding legato ends here exactly as at a hit that doesn't continue it.
                                if notesSpreadActive == .run, notesStruck > 0 {
                                    for j in 0..<pitchCount where (notesSlotBits >> UInt64(4 * j)) & 0xF != 0xF { pitchGate[j] = min(pitchGate[j], 0.99) }
                                }
                                let handled = reconcileEuclidLegato(lineIndex: lineIndex, pitches: pitches, pitchCount: pitchCount, vels: pitchVel, gates: pitchGate,
                                                                     tau: mTickBeat, isRatchetThisHit: nRep != nil, overlapBeats: overlapBeats10ms, busOf: busOf, outsOf: outsStrike, neverLegatoBits: emitOnlyBits | laneBits, ranks: pitchRank)
                                if let nRep {
                                    // AUDIBLE RATCHET, take 3 — THE REAL ROOT CAUSE (2026-10-13, Paul: first
                                    // "still not working in any perceptible way," then, after take 2 (every
                                    // repeat given the hit's own FULL gate) — "it does affect the output... but
                                    // feels more like a sustain than a ratchet"). Root-caused by dumping the raw
                                    // on/off sample stream, not guessed a third time: firing all nRep
                                    // `strikeChord` calls SYNCHRONOUSLY, in one sweep, means every earlier
                                    // repeat's voice is STILL "active" in this SAME call when the next one
                                    // opens — no real render window ever advances in between — so the engine's
                                    // own (correct) same-pitch restrike rule ALWAYS force-closes each repeat
                                    // exactly at the NEXT ONSET, regardless of whatever `gateBeats` was
                                    // requested for it. Take 2's shorter gate was never actually consulted for
                                    // any but the true last repeat — this was never a gate-length question at
                                    // all. THE FIX: strike 0 fires immediately as before; repeats 1..<nRep are
                                    // registered as ECHO-RING TAILS (`pushEchoTail`) instead of synchronous
                                    // strikeChord calls — the SAME mechanism, for the SAME reason, the sibling
                                    // RATCHET PATTERN/COIN folds already use (2026-09-06: "a per-tick fold can't
                                    // spread strikes across audio blocks... via the ECHO ring so they spread
                                    // across render blocks"). Drained one real window at a time as time actually
                                    // advances, each repeat's own earlier voice gets a genuine chance to close
                                    // naturally before the next one opens — restrike no longer overrides it.
                                    // GATE LENGTH (2026-10-13 GATE/legato ferry §3.2, supersedes the earlier
                                    // fixed-50%-duty-cycle version): "each repeat uses its own subdivision as its
                                    // gap... at 100%, each repeat ends just before the next repeat starts" — GATE
                                    // now applies PER-REPEAT too, replacing the hardcoded `*0.5` with `*gate`, so
                                    // at 100% a repeat fills its own full subdivision width (ending right where
                                    // the next one begins) instead of always sitting at a fixed half-width snap.
                                    // MIX TAB: each pitch's repeats use ITS OWN gate — `(sub / nRep) × pitchGate[j]`. RATE: the spacing is in host beats at this hit (sub/m inside a run), so a ×2 run halves it too (§2.6/§7.10).
                                    let repSpacing = subAtHit / Double(nRep)
                                    for j in 0..<pitchCount {
                                        guard strikesPlain(j), !pitchSilenced(j) else { continue }   // EMITTER RATCHET: every output of this pitch ratchets on its own — it strikes nothing the ordinary way. §7: a CHANCE-silenced pitch strikes nothing here either
                                        // ferry §4.1: a ratchet's repeats follow the note they repeat — pitch j's own layer mask (the already-resolved busMask the deferred echo tail carries).
                                        let repBusMask = chopMask(cell, m: mTickBeat, S: S, base: busOf(j) ?? bm)
                                        // each repeat lasts its pitch's gate × its slot, never under the 5 ms floor (the slot itself is ≥ 10 ms: `euclideousRatchetCap`)
                                        let mode = modeOf(j), repLast = mode ? modeStrike(j, start: Double(nRep - 1) * repSpacing, slot: repSpacing, last: true) : 0   // GATE ABS | REL AND OFF §2.7
                                        let repGate = mode ? modeStrike(j, start: 0, slot: repSpacing, last: nRep == 1) : gateAltOf(j) ? max(minGateBeats5ms, repSpacing * pitchGate[j]) : max(minGateBeats5ms, min(gateLenOf(j), repSpacing))   // GATE TAB §2.5
                                        euclideousStrikeEndsOnNext = !mode
                                        strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: repGate, octave: 0, explicitNote: pitches[j], rank: pitchRank[j],
                                                    explicitVel: pitchVel[j], busOverride: busOf(j), outsOverride: outsStrike(j))
                                        // A pitch outside MIDI 0…127 is dropped by `strikeChord` (strike 0); its deferred strikes must be dropped too — `UInt8(clamping:)` would turn a
                                        // very low pitch into note 0 and sound it (FX NOTE moves ranks far enough to reach this).
                                        guard nRep > 1, finalPitch(pitches[j], oct: 0) != nil else { continue }
                                        // REPEATS INSIDE THIS WINDOW strike where they belong, now. The echo ring is drained at the top of a window, BEFORE the ticks run, so a deferred strike whose time is
                                        // still inside this window would never be looked at again ("tau < lo": skipped) — a ratchet whose slot is shorter than the host buffer lost strikes (1/16 n4 at 4096 frames
                                        // lost 28 %). ROLL / RUN already strike in-window repeats directly, for the same reason.
                                        var k = 1
                                        while k < nRep && mTickBeat + Double(k) * repSpacing < mWinEnd {
                                            strikeChord(tau: mTickBeat + Double(k) * repSpacing, velScale: 1.0, gateBeats: mode && k == nRep - 1 ? repLast : repGate, octave: 0, explicitNote: pitches[j], rank: pitchRank[j], explicitVel: pitchVel[j], busOverride: busOf(j), outsOverride: outsStrike(j))
                                            k += 1
                                        }
                                        guard k < nRep else { continue }
                                        if mode {   // the last strike has its own length, so it is a tail of its own
                                            pushEchoTail(onset: mTickBeat + Double(nRep - 2) * repSpacing, note: UInt8(clamping: pitches[j]), vel: pitchVel[j], rank: pitchRank[j], busMask: repBusMask, outsOverride: tailOuts(j), outsExclude: tailExclude(j),
                                                         timeBeats: repSpacing, repeats: 1, feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0, gateBeats: repLast)
                                            guard k < nRep - 1 else { continue }
                                        }
                                        // …the rest are DEFERRED strikes on the echo ring (the first one due is strike `k`: a tail's first repeat sits one `timeBeats` after its onset)
                                        pushEchoTail(onset: mTickBeat + Double(k - 1) * repSpacing, note: UInt8(clamping: pitches[j]), vel: pitchVel[j], rank: pitchRank[j], busMask: repBusMask, outsOverride: tailOuts(j), outsExclude: tailExclude(j),
                                                     timeBeats: repSpacing, repeats: nRep - k - (mode ? 1 : 0), feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0,
                                                     gateBeats: repGate)
                                    }
                                    emitterRatchetStrikes()   // EMITTER RATCHET §3.4: where an output's own ratchet replaced this hit's n, the output's pitches strike here, n × its own count; every other output kept the hit's
                                    // NOTE VIEW covers strike 0 only — the deferred echo repeats don't push their
                                    // own events, matching the existing, disclosed precedent for the sibling fold
                                    // ("a downstream ECHO echoes only strike 0, not the ratchet copies").
                                    if nvSent {
                                        var nc = 0
                                        for j in 0..<pitchCount where nc < Router.noteViewMaxNotes && !pitchSilenced(j) { if let p = finalPitch(pitches[j], oct: 0) { nvScratch[nc] = p; nvVelScratch[nc] = pitchVel[j]; nvDestScratch[nc] = Int8(truncatingIfNeeded: pitchBus[j].trailingZeroBitCount); nc += 1 } }   // §7.5: a CHANCE-silenced pitch lights no role glyph / sounding mark
                                        if nc > 0 {
                                            let (onset, duration) = nvTiming(repSpacing * pitchGate[0])   // NOTE VIEW's one duration: pitch 0's
                                            pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 0, noteCount: nc,
                                                               column: wipeColumn, rank: wipeRankOut, hasRiffNote: hadRiffNote, riffCount: nvRiffLead(), withVels: true, cellColumn: wipeCellColumn, emitMasks: emitMasks, laneRatch: laneFeed)
                                        }
                                    }
                                    cacheWholeSet()
                                    return
                                }
                                // ROLL / RUN (NOTES TAB §7.3-§7.4): only the notes layer's OWN notes are spread — the riff note and the mask's CHORD notes always strike at the hit. The first note (slot 0)
                                // strikes now; each later note is a DEFERRED strike on the shared echo ring (the mechanism FX RATCH and the mask's RATCHET use), so it lands on its own sample
                                // whatever the buffer size. A ratcheted hit never reaches here (§7.6): its strikes carry all the chosen notes together.
                                var spreadM = 0
                                for j in 0..<pitchCount where (notesSlotBits >> UInt64(4 * j)) & 0xF != 0xF { spreadM += 1 }
                                let isRun = spreadM >= 1 && notesSpreadActive == .run
                                let isRoll = spreadM >= 2 && notesSpreadActive == .strum   // PLAY AS ROWS: STRUM uses the old ROLL spacing (§4.4)
                                func slotNibble(_ j: Int) -> UInt64 { (notesSlotBits >> UInt64(4 * j)) & 0xF }
                                func strikePosition(_ j: Int) -> Int { var c = 0; let sj = slotNibble(j); for i in 0..<pitchCount where slotNibble(i) != 0xF && slotNibble(i) < sj { c += 1 }; return c }
                                var rollSpacing = 0.0, runSlot = 0.0
                                // GATE TAB (review 2026-12-09): a STRUM note ends where the plain note would — but a NEXT hold (∞) is exempt from the ending rule here, so it would never end:
                                // it ends at the lane's next hit instead (finite, the same moment the plain note's part would end it on an ordinary pattern).
                                func strumEnd(_ j: Int) -> Double { let g = gateBeatsOf(j); return g.isFinite ? g : max(minGateBeats5ms, nextHitGapBeats * rateStepScale) }
                                if isRun { runSlot = euclideousNotesRunSlotBeats(stepBeats: sub, m: spreadM) }
                                if isRoll {
                                    var firstNotes = 0
                                    for j in 0..<pitchCount where slotNibble(j) != 0xF { firstNotes = j; break }
                                    rollSpacing = euclideousNotesRollSpacingBeats(m: spreadM, gapBeats: nextHitGapBeats, lenBeats: gateBeatsOf(firstNotes),
                                                                                  legato: pitchGate[firstNotes] >= 1.0, tempo: tempo)
                                }
                                // ferry §4.1: ROLL/RUN spread the NOTES layer's own notes — each deferred strike routes to pitch j's own mask (notesBus, or a §4.2 collision slot's notesOnly).
                                for j in 0..<pitchCount where handled & (UInt16(1) << UInt16(j)) == 0 && strikesPlain(j) && !pitchSilenced(j) {   // §7: skip a CHANCE-silenced pitch's ordinary / ROLL / RUN strike
                                    if (isRun || isRoll) && slotNibble(j) != 0xF {
                                        let pos = strikePosition(j)
                                        let start = Double(pos) * (isRun ? runSlot : rollSpacing)
                                        let length = isRun ? max(minGateBeats5ms, gateAltOf(j) ? altGateOf(j) * runSlot : min(gateLenOf(j), runSlot))   // ALT GATE: its own share of the slot (review: was the hidden MIX notes gate)   // GATE TAB (Paul 2026-12-09): RUN keeps its slot — min(gate length, slot)
                                                           : max(minGateBeats5ms, strumEnd(j) - start)   // every note ends where it would without the roll
                                        euclideousStrikeEndsOnNext = false   // GATE TAB: RUN / STRUM notes are exempt from the ending rule (a later note of the same spread must not end an earlier one)
                                        if pos == 0 || start <= 0 {
                                            strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: length, octave: 0, explicitNote: pitches[j], rank: pitchRank[j], explicitVel: pitchVel[j], busOverride: busOf(j), outsOverride: outsStrike(j))
                                        } else if mTickBeat + start < mWinEnd {
                                            // Its own sample is still inside THIS render window. The echo ring is drained at the top of a window, before the ticks run, so a deferred
                                            // strike registered here would only be looked at next window — after its time — and be lost at a large buffer. Strike it where it belongs.
                                            strikeChord(tau: mTickBeat + start, velScale: 1.0, gateBeats: length, octave: 0, explicitNote: pitches[j], rank: pitchRank[j], explicitVel: pitchVel[j], busOverride: busOf(j), outsOverride: outsStrike(j))
                                        } else if let fp = finalPitch(pitches[j], oct: 0) {   // a pitch outside MIDI 0…127 is dropped, as `strikeChord` drops it
                                            pushEchoTail(onset: mTickBeat, note: fp, vel: pitchVel[j], rank: pitchRank[j], busMask: chopMask(cell, m: mTickBeat, S: S, base: busOf(j) ?? bm), outsOverride: tailOuts(j), outsExclude: tailExclude(j),
                                                         timeBeats: start, repeats: 1, feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0,
                                                         gateBeats: length)
                                        }
                                    } else {
                                        strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: gateBeatsOf(j), octave: 0, explicitNote: pitches[j], rank: pitchRank[j], explicitVel: pitchVel[j], busOverride: busOf(j), outsOverride: outsStrike(j))
                                    }
                                }
                                emitterRatchetStrikes()   // EMITTER RATCHET: the ratcheting outputs' copies of this hit (§3.2) — the ordinary strikes above skipped exactly those outputs
                                cacheWholeSet()
                                if nvSent {
                                    var nc = 0
                                    for j in 0..<pitchCount where nc < Router.noteViewMaxNotes { if let p = finalPitch(pitches[j], oct: 0) { nvScratch[nc] = p; nvVelScratch[nc] = pitchVel[j]; nvDestScratch[nc] = Int8(truncatingIfNeeded: pitchBus[j].trailingZeroBitCount); nc += 1 } }
                                    if nc > 0 {
                                        let (onset, duration) = nvTiming(gateBeatsOf(0))   // NOTE VIEW's one duration: pitch 0's (the riff note when the hit has one)
                                        pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: tieOf(0) > 0 ? 3 : 0, noteCount: nc,
                                                           column: wipeColumn, rank: wipeRankOut, hasRiffNote: hadRiffNote, riffCount: nvRiffLead(), withVels: true, cellColumn: wipeCellColumn, emitMasks: emitMasks, laneRatch: laneFeed)
                                    }
                                }
                            }
                            // ANSWER 6.1: THIS is the point a lane's own strikes are final — every pitch resolved (riff + notes + SHADOW + AVOID), before the MIX stage `emitHit` is. Record the set first (the lane's own emission rewrites the
                            // scratch), emit this lane's own hit unless it trades away, then each lane trading WITH it emits the recorded set re-voiced through that lane's own part buses, octave, out-transpose, VEL pad, outputs, hocket,
                            // LANES mute and solo. TRADE reads OWN strikes only (a pusher is never a pushee), so chains and mutual swaps cannot loop.
                            // POOL ferry (2.2 / 6.2): the ranks this hit struck — raw pitches matched to the lane's pool ranks (octave copies included) — for NOW's and the riff grid's lit bar. Kept until the next hit; cleared at a transport edge.
                            if isEuclideousRow, lineIndex >= 0, lineIndex < 4 { laneStat.played[lineIndex] = euclideousPlayedRankMask(pitches: pitchRaw, count: pitchCount, pool: laneNotes(lineIndex)) }
                            if tradePushNow != 0 {
                                tradeRecCount = pitchCount
                                for j in 0..<pitchCount { tradeRecRaw[j] = pitchRaw[j]; tradeRecRank[j] = pitchRank[j]; tradeRecGate[j] = pitchGate[j]; tradeRecPoly[j] = polyBeats[j] }
                                tradeRecNotesMask = notesPitchMask; tradeRecSlotBits = notesSlotBits; tradeRecHadRiff = hadRiffNote
                            }
                            // FILL · DRUMS §2.5: a fill-region drum hit carries NORMAL(dyn) already and must skip the per-rank ladder role ⇒ force kv = 100 (a byte bypass) rather than the VARIATION ghost. VARIATION never co-occurs (a region replaces the lane's own hit).
                            euclideousStrikeForceGhostVel = euclideousFillDrumHitNow ? 100 : (hitForcedGhost ? euclideousDrumRoleVelocity(.ghost, dyn: euclideousKit.dynOf(lineIndex)) : 0)   // DRUM GRID §3.2: ghost this hit's own emit (main + mask ratchet); reset below so a traded emit is unaffected
                            if !tradeAwayNow { emitHit(asLane: lineIndex) }
                            euclideousHitSwapActive = false   // DRUM SWAP VISUAL §1: cleared after the lane's own emit, so a traded emit below is never mis-marked
                            euclideousHitKitRank = 0           // KIT GRID PLAY §5.1
                            euclideousStrikeForceGhostVel = 0
                            euclideousFillDrumHitNow = false   // FILL · DRUMS §2.5: reset with forceGhostVel so a traded emit / the next tick is unaffected
                            euclideousStrikeIsHoldPreview = false
                            euclideousStrikeFeelBeats = 0   // DRUM GRID §3.5: reset so the echo-tail DRAIN (window top) and a traded emit are never shifted
                            euclideousStrikeNudgeRiffBeats = 0; euclideousStrikeNudgeNotesBeats = 0; euclideousStrikeNudgeNotesBus = 0   // MIX DRUMS §2: same — the drain reads baked onsets, a traded emit is the other lane's
                            if tradePushNow != 0 {
                                for x in 0..<4 where tradePushNow & (UInt8(1) << UInt8(x)) != 0 {
                                    guard linesView[x].enabledResolved else { continue }   // a PLAY-off lane is silent, as a hocket destination is
                                    // Re-voice the recorded set for lane x: its own octave on the raw pitch, its VEL pad under this hit's accent (`euclideousTradeVelocity`), this hit's gate; filed under x's parts.
                                    let xl = linesView[x]
                                    let xDrum = euclideousKit.kitOn(x)
                                    let xVels = xDrum ? euclideousDrumWalkVels(lane: x, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousVelocityGrid) : (drum: 0, kit: 0)
                                    addRiffBus = FourfoldPorts.busMask(lane: x, part: .riff); addNotesBus = FourfoldPorts.busMask(lane: x, part: .notes)
                                    pitchCount = 0; notesPitchMask = 0; notesSlotBits = ~0
                                    for j in 0..<9 { pitchBus[j] = -1; pitchOuts[j] = 0xFF; polyBeats[j] = 0 }
                                    func destOff(_ second: Bool) -> Bool {   // GATE ABS | REL AND OFF §2.8: the part that would send it is the destination's
                                        partCanBeOff(x * 2 + (second ? 1 : 0)) && euclideousFillRegionNow == nil && !euclideousFillForceHitNow
                                            && partOff(lane: x, second: second, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, gateGrid: p.euclideousGateGrid, velocityGrid: p.euclideousVelocityGrid)
                                    }
                                    let destRiffOff = destOff(false), destStackOff = destOff(true)
                                    for j in 0..<tradeRecCount {
                                        let isNotes = (tradeRecNotesMask >> UInt16(j)) & 1 != 0
                                        if (isNotes ? destStackOff : destRiffOff) || (offBits >> UInt16(j)) & 1 != 0 { continue }
                                        let v = tradeRecRaw[j] + 12 * (isNotes ? max(-2, min(2, xl.octaveResolved)) : xl.riffOctaveResolved)
                                        // DRUM VELOCITY TAB §2.4 (adversarial review 2026-12-08): a hit traded ONTO a DRUM lane plays that lane's walks — the DRUM walk on its RIFF part,
                                        // the KIT walk on its STACK part — × the part's MIX VEL ÷ 127, at rank 0 (no ladder), exactly as the lane's own hit would. A melodic destination: as before.
                                        // VELOCITY GRID §2.3: a MELODIC destination plays its own RIFF/STACK walk × its MIX VEL ÷ 127 (flat 127 ⇒ the MIX VEL, as before).
                                        let vel = xDrum ? UInt8(clamping: euclideousDrumMixScaled(isNotes ? xVels.kit : xVels.drum, mix: isNotes ? xl.drumNotesVelResolved : xl.drumVelResolved))
                                                        : UInt8(clamping: euclideousMelWalkScaled(lane: x, notes: isNotes, mix: Int(euclideousTradeVelocity(fxVel: nil, destNotes: isNotes, destVelocityAbsolute: xl.velocityAbsoluteResolved, destNotesVelocity: xl.notesVelocityResolved)),
                                                                                                   beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousVelocityGrid))
                                        let at = pitchCount
                                        addPitch(v, vel: vel, gate: tradeRecGate[j], notesLayer: isNotes, rank: xDrum ? 0 : tradeRecRank[j], applyDodge: false)   // the traded set keeps the SENDER's pool rank and its already-resolved pitch (no re-DODGE)
                                        if pitchCount > at {
                                            polyBeats[at] = tradeRecPoly[j]
                                            notesSlotBits = (notesSlotBits & ~(UInt64(0xF) << UInt64(4 * at))) | (((tradeRecSlotBits >> UInt64(4 * j)) & 0xF) << UInt64(4 * at))
                                        }
                                    }
                                    addRiffBus = riffBus; addNotesBus = notesBus
                                    hadRiffNote = tradeRecHadRiff
                                    if pitchCount > 0 { emitHit(asLane: x) }
                                }
                            }
                            return
                        }
                        if useRiff {
                            // DIRECTION IS PER-LANE (Paul 2026-10-07): riffDir/riffDirSeed/riffDirBias now come from
                            // THIS line (the fn params above), not the shared `p.euclideousRiff` — only the pattern
                            // CONTENT (steps/ranks) is shared; each lane walks it its own way.
                            let rp = p.euclideousRiff
                            // PER-LANE SOURCE (Paul 2026-10-09, ferry §2.4 — supersedes "follows lane 1"):
                            // each lane resolves the shared riff SHAPE against ITS OWN per-lane pool
                            // (`laneNotes(lineIndex)`/`laneCount(lineIndex)` — the exact same per-lane buffer
                            // that lane's own MIDI IN/KEY/CHORDS I/O-tab choice already fills, "whatever
                            // source THIS lane is on," not lane 0's) — so two lanes walking the identical
                            // riff shape with different inputs now genuinely play different notes.
                            let thisLaneCount = laneCount(lineIndex)
                            guard thisLaneCount > 0 else { return }   // the walk itself already advanced above regardless — only the STRIKE needs a non-empty pool
                            let notes = laneNotes(lineIndex)
                            let ranks = rp.ranks ?? []   // SnapshotBuilder always resolves this to a full, padded array (main thread) before Router ever sees it — `?? []` is a type-safety unwrap here, not a real fallback allocation

                            // LEAP (EUCLID MASK, Paul 2026-10-10 ferry §3): "play the riff position STEPS
                            // ahead or behind (wrapping within LENGTH) for this note only. The lane's walk
                            // position does not change." Sits UPSTREAM of INVERT/TRANSPOSE by substituting a
                            // DIFFERENT read position into the rank lookup below, ONLY for this one note —
                            // `euclideousRiffStep[lineIndex]` above was already written from the TRUE
                            // `playedStep`, never touched by this, so the persisted cursor is unaffected.
                            let leapStep = (maskedChancePassed && mm.modeResolved == .leap)
                                ? (((playedStep + mm.leapStepsResolved) % riffLength) + riffLength) % riffLength
                                : playedStep

                            // INVERT (Paul 2026-10-09 ferry): mirrors the rank BEFORE it's resolved against
                            // this lane's own source — "rank r plays as rank (9-r)... rests stay rests" — so
                            // it works identically regardless of source (MIDI/KEY/CHORDS all just feed
                            // `thisLaneCount`/`notes` the same way either side of this transform).
                            let rawRank = leapStep < ranks.count ? ranks[leapStep] : 0
                            let invRank = (riffInvert && rawRank >= 1) ? (9 - rawRank) : rawRank
                            // TRANSPOSE (§3.1/§3.7, Paul 2026-10-10 ferry): a rank-space shift applied AFTER
                            // INVERT, BEFORE resolving against the lane's source — a rest (rank<1) is left
                            // untouched, matching INVERT's own "rests stay rests." Out-of-pool wrap rides
                            // the SAME `riffResolve(wrap: .fold)` call below for free, not a separate rule —
                            // exactly §3.7's own "using the engine's existing rank-to-note wrap rule." OCT
                            // (`riffOctave`) is applied AFTER THAT, inside `riffResolve`'s own `oct:` param —
                            // already the natural ordering, matching §3.1's literal "...resolve against
                            // SOURCE → OCT."
                            let transposedRank = invRank >= 1 ? invRank + melodyTranspose : invRank
                            // EUCLID MASK — MIRROR/CLIMB (Paul 2026-10-10 ferry §3), applied after TRANSPOSE,
                            // mutually exclusive by construction (MODE is one setting per lane): MIRROR reuses
                            // the EXACT (9-rank) formula riffInvert already uses above, applied a SECOND,
                            // independent time — "restores the uninverted rank" is a free algebraic identity
                            // (9-(9-r)=r), no special-casing needed. CLIMB adds its own running rank-space
                            // offset (pool units, same space as TRANSPOSE) — accumulated/wrapped/bounced below,
                            // right before this is read, so the strike site always sees the CURRENT offset.
                            var rank = transposedRank
                            if maskedChancePassed && rank >= 1 {
                                switch mm.modeResolved {
                                case .mirror:
                                    rank = 9 - rank
                                case .climb:
                                    let bound = max(1, thisLaneCount) * (mm.climbRangeResolved == .wrap2 || mm.climbRangeResolved == .bounce2 ? 2 : 1)
                                    var off = euclideousMaskClimbOffset[lineIndex] + mm.climbStepResolved
                                    switch mm.climbRangeResolved {
                                    case .wrap1, .wrap2:
                                        if off >= bound || off <= -bound { off = 0 }
                                    case .bounce1, .bounce2:
                                        if off < -bound { off = -bound - (off + bound) }
                                        else if off > bound { off = bound - (off - bound) }
                                    }
                                    euclideousMaskClimbOffset[lineIndex] = off
                                    rank += off
                                default: break
                                }
                            }

                            // TIE LOOKAHEAD (Paul 2026-10-09 ferry, ON REST = TIE): mirrors the regular chain
                            // RIFF processor's own `tieRun` loop (`emitRiffRow`) exactly in spirit, walking
                            // HITS instead of fixed-rate ticks, since Euclideous's riff only advances on a hit
                            // of THIS lane's own pattern — hits land at irregular beat spacing (a genuine K/N
                            // Euclidean rhythm), so the extension is measured in real pattern-step distance to
                            // the hit that finally breaks the chain, not a fixed per-step duration.
                            //
                            // A LOCK cycle boundary is ALWAYS a hard stop for the chain, for every direction.
                            // LOCK's whole promise is "the same notes fall on the same beats every cycle" —
                            // letting a tie bleed across that boundary would make the FIRST hit of SOME cycles
                            // silently inherit a held note instead of genuinely landing on its own reproducible
                            // strike, breaking that promise for whichever cycles happened to end on a tied
                            // rest. Reasoned through, not asked (ferry §6 only raised a LOCK-cycle question for
                            // PING specifically) — stopping at the boundary is the one reading consistent with
                            // LOCK's own stated guarantee, for every direction alike.
                            //
                            // Bounded, allocation-free: at most `riffN` consecutive hits folded in, and at
                            // most 4 full laps of pattern-steps scanned looking for them (a sparse K=1 pattern
                            // can space hits far apart in step terms) — a safety cap, not expected to bind in
                            // practice.
                            func riffTieExtensionBeats() -> Double {
                                guard riffOnRest == .tie else { return 0 }
                                return euclideousChainTieExtensionBeats(
                                    buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick, chains: chains,
                                    legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep,
                                    riffDir: riffDir, stride: riffStride, length: riffLength, rotate: riffRotate, seed: seed,
                                    timing: hitTiming,
                                    rankAt: { column, _ in column < ranks.count ? ranks[column] : 0 })
                            }

                            // ON REST (Paul 2026-10-09 ferry): a rank of 0 is a rest, in both the shared
                            // pattern's own terms and (per the spec) after inversion. SKIP = today's
                            // behaviour, unchanged. FILL = strike this lane's own NOTE/OCT pick as if riff
                            // were off — §6 OPEN, answered per the ferry's own instruction ("use the last-set
                            // NOTE choice for now"): `noteSel`/`octave` are this function's own un-riff-
                            // overridden parameters, already holding whatever was last set (frozen, not
                            // editable, while the pad shows RIFF SHIFT/OCT instead — exactly the ferry's own
                            // description of the situation). TIE = no strike here; the PRECEDING real/FILL
                            // hit's own lookahead above already extended ITS gate to cover this step, if one
                            // exists — if this is genuinely the first hit ever (nothing preceding), that's
                            // indistinguishable from SKIP, which is exactly the spec's own stated fallback
                            // ("if no note from this lane is sounding, behave as SKIP") — achieved for free,
                            // no separate "is a note sounding" tracking needed, mirroring how the regular
                            // chain RIFF processor's own TIE steps already work (a tie step is ALWAYS a no-op
                            // at its own position, including the very first one).
                            if rank < 1 {
                                switch riffOnRest {
                                case .skip:
                                    // NOTE VIEW (ferry §4.5): "show a grey '—' for one step's duration, then
                                    // return to the previous note at 40%" — a rest-flash event, duration =
                                    // ONE STEP (`sub`, this lane's own rate), not the full gate — nothing is
                                    // actually struck here, so there's no gate length to borrow. Gated on
                                    // `nvSent` too — a muted/un-routed lane shows nothing at all, not even
                                    // a rest flash, since §5.3 scopes this to what's actually sent.
                                    if nvSent {
                                        let (onset, duration) = nvTiming(sub)
                                        pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 2, noteCount: 0)
                                    }
                                    return
                                case .tie:
                                    // NOTE VIEW: deliberately NO push here — the PRECEDING real/FILL hit's own
                                    // `riffTieExtensionBeats` lookahead already extended ITS queued event's
                                    // `durationBeat` to cover this rest step, so the note box's fade already
                                    // runs the full tied span for free. Posting a second event here would
                                    // wrongly restart the fade partway through.
                                    return
                                case .fill:
                                    let (pickIndex, pickRange) = resolveEuclidPick(noteSel, ord: ord, count: thisLaneCount)
                                    let tieExt = riffTieExtensionBeats()
                                    let gb = min(sub * gate, S * 0.95) + tieExt
                                    let fillVel = UInt8(clamping: velocityAbsolute)   // BUG HUNT 2026-12-12: never trap on an out-of-range value
                                    let fillIdx = resolvedPickIndices(pickIndex, pickRange, count: notes.count)
                                    // TRANSPOSE (Paul 2026-10-10 ferry §3.7) applies here too — FILL strikes
                                    // "this lane's own NOTE/OCT pick as if riff were off," and PLACEMENT's
                                    // TRANSPOSE is mode-independent — via the SAME `riffResolve(wrap: .fold)`
                                    // lookup the real-rank branch below already uses, so an out-of-pool
                                    // transpose wraps identically either way; `octave: 0` to strikeChord since
                                    // the octave shift is already folded into the resolved note, matching that
                                    // branch's own established precedent exactly.
                                    for idx in fillIdx where idx >= 0 && idx < notes.count {
                                        guard let fillNote = riffResolve(rank: idx + 1 + melodyTranspose, oct: octave, n: notes.count, wrap: .fold, asc: { notes[$0].note }) else { continue }
                                        strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: gb, octave: 0, explicitNote: fillNote, explicitVel: fillVel, busOverride: busOverride)
                                    }
                                    // NOTE VIEW (ferry §4.5): "ON REST = FILL: show the filled note as a
                                    // normal hit" — kind 0, same as any other hit, from the SAME indices the
                                    // strike loop above just used (read-only, the strike itself is untouched) —
                                    // UNLESS this FILL itself went on to tie through a further rest (`tieExt >
                                    // 0`), in which case it gets kind 3 (tied hit) for the SAME reason the real-
                                    // rank branch below does: §4.5's TIE wording ("full brightness... fading
                                    // from the END of the extended note") describes behaviour genuinely
                                    // different from the general §4.4 continuous-fade rule, not just "a longer
                                    // input to the same formula."
                                    if nvSent {
                                        var fillNC = 0
                                        for idx in fillIdx where idx >= 0 && idx < notes.count && fillNC < Router.noteViewMaxNotes {
                                            guard let fillNote = riffResolve(rank: idx + 1 + melodyTranspose, oct: octave, n: notes.count, wrap: .fold, asc: { notes[$0].note }) else { continue }
                                            if let p = finalPitch(fillNote, oct: 0) { nvScratch[fillNC] = p; fillNC += 1 }
                                        }
                                        if fillNC > 0 {
                                            let (onset, duration) = nvTiming(gb)
                                            // MARKER TELEMETRY (Paul 2026-10-12 ferry, Part 1 rule 7): the ONLY
                                            // strike site that previously left column/rank at their -1 default —
                                            // without this, the riff-grid marker has no way to know which row to
                                            // draw a FILL-on-rest marker at. `column` is `leapStep` (the real rest
                                            // column the walk landed on, matching the real-rank branch's own
                                            // `leapStep` convention below — "mask effects are ignored by the
                                            // prediction," so a LEAP mask active on the SAME lane at the SAME tick
                                            // is a narrow, disclosed edge case where this column could read
                                            // differently from `riffPositions()`'s own true cursor, not fixed here).
                                            // `rank` is FILL's own first struck pool index, 1-based + TRANSPOSE —
                                            // the same rank-space the riff grid's own 1...8 rows use; the FIRST
                                            // struck index stands in for "the note actually sounding" on a
                                            // multi-note FILL pick (ALL/BOT2/TOP2), a disclosed simplification.
                                            let fillRank = (fillIdx.first.map { $0 + 1 + melodyTranspose }) ?? 0
                                            let fillWipeEligible = fillRank >= 1 && fillRank <= 8
                                            pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: tieExt > 0 ? 3 : 0, noteCount: fillNC,
                                                               column: fillWipeEligible ? Int8(leapStep) : -1, rank: fillWipeEligible ? Int8(fillRank) : -1)
                                        }
                                    }
                                    return
                                case .repeatLast:
                                    // RIFF WALK ferry (2026-10-19): REPEAT is Euclideous-row only (§6) — this
                                    // retired, non-Euclideous fork has no UI path that can ever set it. Alias
                                    // to SKIP's own silence rather than build real lookback logic for dead code.
                                    if nvSent {
                                        let (onset, duration) = nvTiming(sub)
                                        pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 2, noteCount: 0)
                                    }
                                    return
                                }
                            }
                            // ABSOLUTE VELOCITY (Paul 2026-10-09): the riff-sourced note's own inherited velocity
                            // is no longer read at all — VELOCITY is a genuine override now, same as every other
                            // strike this lane makes (see EuclidLine.velocityAbsolute's own doc comment).
                            guard let note0 = riffResolve(rank: rank, oct: riffOctave, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) else { return }
                            let tieExt = riffTieExtensionBeats()
                            let gb = min(sub * gate, S * 0.95) + tieExt
                            // EUCLID MASK — MUTE/RATCHET/CHORD/OCT/ACCENT/SWELL/REPEAT-trigger (Paul 2026-10-10
                            // ferry §3), applied to the already-fully-resolved primary note/velocity, mutually
                            // exclusive by construction (one MODE per lane). MIRROR/CLIMB already happened
                            // upstream (they adjust `rank` BEFORE `riffResolve`, not the resolved note) — only
                            // the modes that need the FINAL pitch/velocity value need `maskTransform` below.
                            // Shared with plain NOTE mode (`maskTransform`/`maskRatchetReps`'s own doc comments
                            // explain why this is a shared function now, not inline here — 2026-10-12 bug fix).
                            let resolveRank: (Int) -> Int? = { r in riffResolve(rank: r, oct: riffOctave, n: thisLaneCount, wrap: .fold, asc: { notes[$0].note }) }
                            let xf = maskTransform(rank: rank, note: note0, vel: UInt8(velocityAbsolute), lineIndex: lineIndex,
                                                   mm: mm, maskedChancePassed: maskedChancePassed, resolveRank: resolveRank)
                            if xf.muted { return }   // silent; the walk already advanced normally above
                            let note = xf.note, vel = xf.vel, extraNotes = xf.extra
                            let wipeRank = (maskedChancePassed && mm.modeResolved == .mirror && invRank >= 1) ? (9 - invRank) : invRank
                            let wipeEligible = wipeRank >= 1 && wipeRank <= 8
                            // RATCHET (§3): n repeats evenly spaced across `sub` (this lane's own rate-beats-
                            // per-step). AUDIBLE FIX, take 3 (2026-10-13, mirrors the Euclideous pipeline's
                            // identical fix above — takes 1/2 both proved wrong by direct testing: firing all
                            // nRep strikes SYNCHRONOUSLY left every earlier repeat's voice still "active" in
                            // the SAME call when the next one opened, so the engine's own same-pitch restrike
                            // rule force-closed each one at the NEXT ONSET regardless of whatever gate length
                            // was requested — a gate-length tweak alone could never fix this). Strike 0 fires
                            // immediately; repeats 1..<nRep are registered as ECHO-RING TAILS (`pushEchoTail`),
                            // the SAME mechanism the sibling RATCHET PATTERN/COIN folds already use, so each
                            // repeat's own voice gets a genuine chance to close naturally (drained one real
                            // window at a time) before the next one opens. Each repeat's own length is a
                            // short, fixed 50% duty cycle of its own slot, independent of the lane's GATE
                            // value — a real silent gap regardless of how long/short GATE is set.
                            if let nRep = maskRatchetReps(lineIndex: lineIndex, rank: rank, mm: mm, maskedChancePassed: maskedChancePassed, sub: sub, tempo: tempo) {
                                let repGate = (sub / Double(nRep)) * 0.5
                                let repSpacing = sub / Double(nRep)
                                let repBusMask = chopMask(cell, m: mTickBeat, S: S, base: busOverride ?? bm)
                                strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: repGate, octave: 0, explicitNote: note, explicitVel: vel, busOverride: busOverride)
                                if nRep > 1 {
                                    pushEchoTail(onset: mTickBeat, note: UInt8(clamping: note), vel: vel, busMask: repBusMask,
                                                 timeBeats: repSpacing, repeats: nRep - 1, feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0,
                                                 gateBeats: repGate)
                                }
                                // NOTE VIEW covers strike 0 only — the deferred echo repeats don't push their
                                // own events, matching the existing, disclosed precedent for the sibling fold
                                // ("a downstream ECHO echoes only strike 0, not the ratchet copies").
                                if nvSent, let p0 = finalPitch(note, oct: 0) {
                                    nvScratch[0] = p0
                                    let (onset, duration) = nvTiming(repGate)
                                    pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 0, noteCount: 1,
                                                       column: wipeEligible ? Int8(leapStep) : -1, rank: wipeEligible ? Int8(wipeRank) : -1)
                                }
                                euclideousLastSoundedNote[lineIndex] = Int8(clamping: note); euclideousLastSoundedVel[lineIndex] = vel
                                return
                            }
                            strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: gb, octave: 0, explicitNote: note, explicitVel: vel, busOverride: busOverride)
                            for extra in extraNotes { strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: gb, octave: 0, explicitNote: extra, explicitVel: vel, busOverride: busOverride) }
                            // REPEAT's own cache: only update "last sounded" from a GENUINE, non-repeated strike
                            // (a repeat-hold's own re-strikes, handled far above this block entirely, never reach
                            // here, so this is always a real new note).
                            euclideousLastSoundedNote[lineIndex] = Int8(clamping: note); euclideousLastSoundedVel[lineIndex] = vel
                            // NOTE VIEW: `riffOctave` is already folded into `note` by `riffResolve` itself
                            // (its own `+ 12*oct`), which is why `octave: 0` is passed to strikeChord above —
                            // so the display pitch only adds `transpose`, never re-applying riffOctave.
                            // kind 3 (tied hit) when this strike itself ties through a FOLLOWING rest
                            // (`tieExt > 0`) — see the §4.5 comment on the FILL branch above for why this
                            // needs its own kind, not just a longer `durationBeat` fed into kind 0's formula.
                            if nvSent {
                                var nc = 0
                                if let p = finalPitch(note, oct: 0) { nvScratch[nc] = p; nc += 1 }
                                for extra in extraNotes where nc < Router.noteViewMaxNotes { if let p = finalPitch(extra, oct: 0) { nvScratch[nc] = p; nc += 1 } }
                                if nc > 0 {
                                    let (onset, duration) = nvTiming(gb)
                                    // WIPE TELEMETRY (ferry "riff-cell wipes" §2.2): "after INVERT, MIRROR and LEAP
                                    // but before TRANSPOSE and OCT" — `wipeRank` re-derives MIRROR on `invRank`
                                    // (the pre-TRANSPOSE value), a SEPARATE computation from the real audio
                                    // pipeline's own `rank`/`transposedRank` (untouched), purely to pick which
                                    // shared-grid cell to highlight; `leapStep` is already the post-LEAP column.
                                    // "If that rank is outside 1–8, don't wipe" — guarded below.
                                    pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: (extraNotes.isEmpty && tieExt > 0) ? 3 : 0, noteCount: nc,
                                                       column: wipeEligible ? Int8(leapStep) : -1, rank: wipeEligible ? Int8(wipeRank) : -1)
                                }
                            }
                            return
                        }
                        // SEQUENTIAL SOURCES (Paul 2026-10-02): .riff/.arp step through the immediately-preceding,
                        // non-bypassed slot's OWN authored sequence by `ord` — an explicit resolved MIDI note, not an
                        // index into the held chord, so this is a separate branch, not two more cases folded into the
                        // pool-index switch below. A stored .riff/.arp whose predecessor no longer matches (chain
                        // edited, now bypassed) emits nothing — same honest-non-guess contract as every other noteSel
                        // case that can't resolve (e.g. an aggregate pick against an empty pool).
                        // A RIFF/ARP "sequential source" needs a predecessor slot; Fourfold has none, so such a pick is silent.
                        if noteSel == .riff || noteSel == .arp { return }
                        // GATE loosens the column-boundary safety clamp 0.9→0.95 so an aggressive per-lane GATE still
                        // can't bleed past its own column; OCTAVE threads straight to strikeChord (clamped there, like
                        // UTILITY/ARP). VELOCITY (Paul 2026-10-09) is a genuine absolute MIDI override — the
                        // inherited note's own velocity is never read; every pick shape (a single rank, BOT2/TOP2's
                        // pair, or ALL) resolves to a concrete index list first (`resolvedPickIndices`) so it can
                        // strike via `explicitNote:` uniformly, mirroring ARP's own `arpVelocity` convention.
                        let (pickIndex, pickRange) = resolveEuclidPick(noteSel, ord: ord, count: laneCount(lineIndex))
                        let hitNotes = laneNotes(lineIndex)
                        let hitVel = UInt8(clamping: kitLane ? velocityAbsolute : euclideousMelWalkScaled(lane: lineIndex, notes: false, mix: velocityAbsolute, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousVelocityGrid))   // VELOCITY GRID §2.3: NOTE mode is the riff part — the RIFF walk (flat 127 ⇒ unchanged)
                        let hitGate = min(sub * gate, S * 0.95)
                        let hitIdx = resolvedPickIndices(pickIndex, pickRange, count: hitNotes.count)
                        // TRANSPOSE IGNORED IN NOTE MODE (Paul 2026-10-13 ferry, "Engine" rule 1: "Note mode
                        // plays exactly what the button shows... TRANS, INV and the walk settings are ignored
                        // in note mode") — SUPERSEDES the 2026-10-10 ferry's "applies in NOTE mode too" ruling,
                        // a deliberate reversal, not an oversight: a genuine bug was found tracing this before
                        // making the change (this branch WAS still adding `melodyTranspose` below, confirmed by
                        // reading, not assumed) — a note button showing "N3" would have silently played a
                        // transposed pitch if TRANSPOSE had ever been touched on a lane later switched to NOTE
                        // mode, directly contradicting the new ferry's "the button shows exactly what plays."
                        //
                        // EUCLID MASK (BUG FIX 2026-10-12, Paul: "ratchet doesn't work" — see `maskTransform`'s
                        // own doc comment): applies here now too, per resolved note, exactly as it already did
                        // in RIFF mode — previously this whole NOTE-mode branch never consulted the mask at
                        // all, so a lane's MASK (any mode) silently had zero effect unless that lane's SOURCE
                        // was RIFF. `struckNotes` batches a NON-ratcheted hit's notes into ONE combined NOTE
                        // VIEW push (matching the pre-fix behaviour for the common unmasked/multi-note case —
                        // e.g. an ALL pick against a 3-note chord showing all 3 together); a note RATCHET
                        // affects has genuinely diverged from its siblings (its own per-repeat timing), so it
                        // gets its own independent pushes instead, mirroring the riff path's identical split.
                        let resolveHitRank: (Int) -> Int? = { r in riffResolve(rank: r, oct: octave, n: hitNotes.count, wrap: .fold, asc: { hitNotes[$0].note }) }
                        // RENDER-THREAD ALLOCATION FIX (2026-10-13 adversarial review): this used to collect
                        // into a dynamically-growing `var struckNotes: [Int] = []`, allocating heap storage on
                        // the FIRST `.append` of every ordinary NOTE-mode hit — a direct violation of this
                        // file's own invariant 3 ("no allocation on the render path, fixed-size storage only").
                        // `hitNC` now writes DIRECTLY into the shared, preallocated `nvScratch` buffer as each
                        // note strikes, mirroring the exact idiom this same function already uses a few lines
                        // below for RATCHET's own per-repeat push and for the CHORD-effect `extraNotes` loop.
                        var hitNC = 0
                        for idx in hitIdx where idx >= 0 && idx < hitNotes.count {
                            let rank = idx + 1
                            guard let hitNote0 = resolveHitRank(rank) else { continue }
                            let xf = maskTransform(rank: rank, note: hitNote0, vel: hitVel, lineIndex: lineIndex,
                                                   mm: mm, maskedChancePassed: maskedChancePassed, resolveRank: resolveHitRank)
                            if xf.muted { continue }
                            // AUDIBLE RATCHET FIX, take 3 (2026-10-13) — see the riff-mode site's own comment
                            // above: strike 0 fires immediately; repeats 1..<nRep register as ECHO-RING
                            // TAILS (not synchronous strikeChord calls, which left every earlier repeat's
                            // voice "active" when the next one opened, so the engine's own same-pitch
                            // restrike rule force-closed each one at the NEXT ONSET regardless of the
                            // requested gate length — a gate-length tweak alone could never fix this). Each
                            // repeat's own length is a short, fixed 50% duty cycle of its own slot,
                            // independent of `hitGate` entirely.
                            if let nRep = maskRatchetReps(lineIndex: lineIndex, rank: rank, mm: mm, maskedChancePassed: maskedChancePassed, sub: sub, tempo: tempo) {
                                let repGate = (sub / Double(nRep)) * 0.5
                                let repSpacing = sub / Double(nRep)
                                let repBusMask = chopMask(cell, m: mTickBeat, S: S, base: busOverride ?? bm)
                                strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: repGate, octave: 0, explicitNote: xf.note, explicitVel: xf.vel, busOverride: busOverride)
                                if nRep > 1 {
                                    pushEchoTail(onset: mTickBeat, note: UInt8(clamping: xf.note), vel: xf.vel, busMask: repBusMask,
                                                 timeBeats: repSpacing, repeats: nRep - 1, feedDelay: 1.0, decay: 1.0, offset: 0, pitch: 0,
                                                 gateBeats: repGate)
                                }
                                if nvSent, let p0 = finalPitch(xf.note, oct: 0) {
                                    nvScratch[0] = p0
                                    let (onset, duration) = nvTiming(repGate)
                                    pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 0, noteCount: 1)
                                }
                                euclideousLastSoundedNote[lineIndex] = Int8(clamping: xf.note); euclideousLastSoundedVel[lineIndex] = xf.vel
                                continue
                            }
                            strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: hitGate, octave: 0, explicitNote: xf.note, explicitVel: xf.vel, busOverride: busOverride)
                            for extra in xf.extra { strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: hitGate, octave: 0, explicitNote: extra, explicitVel: xf.vel, busOverride: busOverride) }
                            if nvSent {
                                if hitNC < Router.noteViewMaxNotes, let p = finalPitch(xf.note, oct: 0) { nvScratch[hitNC] = p; hitNC += 1 }
                                for extra in xf.extra where hitNC < Router.noteViewMaxNotes { if let p = finalPitch(extra, oct: 0) { nvScratch[hitNC] = p; hitNC += 1 } }
                            }
                            euclideousLastSoundedNote[lineIndex] = Int8(clamping: xf.note); euclideousLastSoundedVel[lineIndex] = xf.vel
                        }
                        // NOTE VIEW: the combined push for every note this hit struck NORMALLY (not via a
                        // per-repeat RATCHET push, already handled above, each with noteCount:1 of its own).
                        if nvSent, hitNC > 0 {
                            let (onset, duration) = nvTiming(hitGate)
                            pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 0, noteCount: hitNC)
                        }
                    } else if isEuclideousRow, notesGaps, notesOn, !kitLane, litOrder.count > 0, !lanesSeqMuted,
                              !((listenPitch == .shadow || listenPitch == .echo || listenPitch == .mirror) && listenSource >= 0 && listenSource < 4 && listenSource != lineIndex) {
                        // DRUM LANE STRIP (ferry 2026-12-01 fix): a DRUM lane does NOT fill the GAP with stack notes either — `!kitLane` (the hit-path gathers already carry it). Without this, a drum lane whose WHEN is GAP (a stale field a mode switch can't clear, since the stack UI is hidden) struck phantom kit-pool notes on rest ticks, bypassing the rank-4 + INTENSITY model.
                        // STACK WHEN ferry (2026-11-22, §2.4/§5) — a GAP step: the rhythm does NOT hit here, but GAP is on, so the stack fills the space (one lane answering itself). A gap stack is NOT a hit — the riff walk, the hit ordinal,
                        // CC, ratchet, the mask and RESETS all live inside `if isHit` above and never run on this non-hit tick. It plays ONE strike per pitch (no ratchet, §5.2), at the lane's notes gate from the step's start (§5.3),
                        // sharing the STACK sequence with hit stacks through the kept-step ordinal `k` (§3.3), with the ALT state at the gap step for STEP/BAR/PASS and the LAST hit's for the HIT unit (§5.4/§5.5).
                        let nw = EuclideousNotesWalk(n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, chains: chains, legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep,
                                                     riffDir: riffDir, stride: riffStride, length: riffLength, rotate: riffRotate, seed: UInt64(bitPattern: Int64(riffDirSeed)), every: riffAdvanceEvery, columns: p.polyRiff.on ? EuclideousPolyMetrics.columns : 8)
                        let stackIn = stackRule(p, when: notesWhen, gapOn: true, firstOn: notesFirst), stackCols = stackIn.takesEveryHit ? EuclideousNotesColumns() : stackColumns(lineIndex, p)
                        let thisLaneCount = laneCount(lineIndex)
                        // §2.3 FIRST: a gap plays only if it is the first chosen step of its pass; and it needs a non-empty pool to resolve a pitch.
                        if thisLaneCount > 0, !(notesFirst && euclideousNotesPassIsUsed(buf: euclidBuf, w: nw, tick: tick, rule: stackIn, columns: stackCols)) {
                            var altNotesOct = octave, altNotesVel = notesVelocity; var altNotesGate: Double? = nil; var altNotesOut: UInt8? = nil
                            if altUses {   // ALT §5.5: STEP/BAR/PASS read the gap step's own count, the HIT unit the last hit before it (`euclideousRiffLastOrd`)
                                let altBar = Int(((mTickBeat / max(1e-6, beatsPerBar)) + 1e-9).rounded(.down))
                                let lastHit = euclideousRiffLastOrd[lineIndex] != .min ? euclideousRiffLastOrd[lineIndex]
                                    : euclideousLastHitOrd(before: tick, buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, chains: chains, legacySpanBeats: ladderSpanBeats, advanceStep: riffAdvanceStep)
                                let altX = euclideousAltX(unit: altUnitRes, hit: Int(lastHit), step: Int(localT), pass: Int(cy), bar: altBar)
                                if euclideousAltState(main: altMainRes, alt: altAltRes, x: altX).isAlt {
                                    if !kitLane, altNotesPart.octActive, let v = altNotesPart.octValue { altNotesOct = v }   // KIT SOURCE §2.2: ALT octave does not move a kit note
                                    if altNotesPart.velActive, let v = altNotesPart.velValue { altNotesVel = v }
                                    if altNotesPart.gateActive, let v = altNotesPart.gateValue { altNotesGate = Double(v) / 100 }   // KIT EDITOR V2 §1: gate stays live
                                    if altNotesPart.outActive { altNotesOut = altNotesPart.outValue }
                                }
                            }
                            // VELOCITY GRID §2.3: a GAP stack strike takes the lane's STACK walk at the gap step, like a hit's stack notes.
                            // VELOCITY TAB V2: STEP reads the gap step; HIT the last hit before it (a rest tick's hit ordinal is the previous hit's).
                            velWalkStepBeats = sub
                        euclideousStrikeEndsOnNext = true   // GATE TAB §2.4: every strike of this hit is plain unless its length rule says otherwise
                            if velHitLanes & (UInt8(1) << UInt8(lineIndex & 7)) != 0 {
                                velWalkHitOrd = max(0, euclideousLaneChainTick(buf: euclidBuf, n: eN, dir: eDir, cycleLen: cycleLen, sub: sub, tick: tick, chains: chains, legacySpanBeats: ladderSpanBeats,
                                                                               advanceStep: false, hostBeat: fillPlan != nil ? mTickBeat : nil).advOrd)
                            }
                            if !kitLane, euclideousMelVel.anyActive {
                                altNotesVel = euclideousMelWalkScaled(lane: lineIndex, notes: true, mix: altNotesVel, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousVelocityGrid)
                            }
                            let k = stackOrdinal(tick, buf: euclidBuf, w: nw, rule: stackIn, columns: stackCols, memo: &keptMemos[lineIndex & 3])
                            let rowsHit = euclideousRowsResolve(orderChain: notesOrderChain, voicesChain: notesVoicesChain, spreadChain: notesSpreadChain,
                                                                litOrder: litOrder, roles: notesRankRoles, repeats: notesRankRepeats, bassOn: notesBassOn, bassMode: notesBassMode,
                                                                shiftStart: notesShiftStart, driftOn: notesDriftOn, driftStep: notesDriftStep, lane: lineIndex, hitOrdinal: k, memo: rowsMemoFor(lineIndex))
                            let gapNotes = laneNotes(lineIndex)
                            // GATE TAB §2.3: a gap stack plays the STACK gate walk's length at this step (ALT GATE on: the built share × gap, Paul 2026-12-09); plain ⇒ its part's next note ends it
                            var gapGate = altNotesGate != nil ? gateBeatsWithTie(altNotesGate!, 0)
                                : max(minGateBeats5ms, euclideousGateLenBeats(lane: lineIndex, second: true, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid))
                            euclideousStrikeEndsOnNext = true
                            if stackMode, altNotesGate == nil {   // GATE ABS | REL AND OFF
                                    let g = modeGap(second: true)
                                    gapGate = max(minGateBeats5ms, euclideousGateModeBeats(abs: euclideousGate.modeRaw[lineIndex * 2 + 1] == 1, value: euclideousGateModeValue(lane: lineIndex, second: true, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid),
                                                                                          tempo: tempo, tied: g.tied, gap: g.gap))
                                    euclideousStrikeEndsOnNext = false
                                }
                                if stackMode { predictRepeat(second: true) }
                                let gapOuts: UInt8? = altNotesOut.map { $0 & 0x0F }            // nil ⇒ the notes part's own routing (strikeChord's default), as a hit notes pitch uses
                            var gapNvCount = 0   // STACK WHEN follow-up (2026-11-22): a gap stack also posts a NOTE VIEW event, so it flashes (PULSE) and feeds the lane-strip live strike feed like a hit stack
                            let gapOff = partCanBeOff(lineIndex * 2 + 1) && euclideousFillRegionNow == nil && !euclideousFillForceHitNow && lineIndex != euclideousNotesAuditionLaneNow   // §2.8
                                && partOff(lane: lineIndex, second: true, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, gateGrid: p.euclideousGateGrid, velocityGrid: p.euclideousVelocityGrid)
                            var gapWithheld = false
                            func strikeGap(_ r: Int) {
                                // GRID CHANCE (2026-11-22, §2.2/§2.3): a gap stack is thinned exactly like a hit stack — by RANK per voice, by LANE the whole gap (k = the kept-step ordinal, shared with hit stacks). All 100 ⇒ byte-identical.
                                // GRID CHANCE amd 2 §1: roll (rank AND lane) + flash event for the set axis; `.pass` = both gates, byte-identical to the two `if`s.
                                let gcRoll = euclideousGridChanceStackRoll(lane: lineIndex, step: k, rank: r, onBeat: mTickBeat, model: p.gridChance)
                                if let ev = gcRoll.event { gridChanceEventRing.push(ev) }
                                if !gcRoll.pass { return }
                                guard r >= 1, let pch = riffResolve(rank: r, oct: altNotesOct, n: thisLaneCount, wrap: .fold, asc: { gapNotes[$0].note }), (0...127).contains(pch) else { return }
                                if gapOff { gapWithheld = true; return }
                                strikeChord(tau: mTickBeat, velScale: 1.0, gateBeats: gapGate, octave: 0, explicitNote: pch, rank: UInt8(max(1, min(8, r))),
                                            explicitVel: UInt8(max(1, min(127, altNotesVel))), busOverride: notesBus, outsOverride: gapOuts)   // one finite-gate strike ⇒ self-closing, never legato (notes gate ≤ 99 %); the roll/footer/grid read NoteRollRing which emitArtic fills
                                if gapNvCount < Router.noteViewMaxNotes {
                                    nvScratch[gapNvCount] = UInt8(pch); nvVelScratch[gapNvCount] = UInt8(max(1, min(127, altNotesVel))); nvDestScratch[gapNvCount] = Int8(truncatingIfNeeded: notesBus.trailingZeroBitCount); gapNvCount += 1
                                }
                            }
                            if rowsHit.bassRank > 0 { strikeGap(rowsHit.bassRank) }
                            for i in 0..<rowsHit.count { strikeGap(rowsHit[i]) }
                            if gapWithheld {
                                if !stackMode { endHoldsForOff(part: lineIndex * 2 + 1, lane: lineIndex, at: sampleOf(musical: mTickBeat, beatPos: beatPos, beatsPerSample: beatsPerSample, windowStart: windowStart, S: S, a: a), windowEnd: windowEnd, out: out) }
                                publishPart(lineIndex * 2 + 1, off: true)
                            } else if gapNvCount > 0 { publishPart(lineIndex * 2 + 1, off: false, kind: stackMode ? (euclideousGate.modeRaw[lineIndex * 2 + 1] == 1 ? 1 : 2) : 0,
                                                               value: altNotesGate.map { euclideousGate.modeRaw[lineIndex * 2 + 1] == 1 ? gapGate * 60_000 / max(1, tempo) : $0 * 100 } ?? euclideousGateModeValue(lane: lineIndex, second: true, beat: mTickBeat, beatsPerBar: beatsPerBar, allChain: p.euclideousAllChain, grid: p.euclideousGateGrid)) }
                            if gapNvCount > 0 { let (onset, duration) = nvTiming(gapGate); pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 0, noteCount: gapNvCount, withVels: true) }
                        }
                    } else if !isEuclideousRow, let missSel = missNoteSel {
                        // HIT/MISS SPLIT (Paul 2026-10-02: "plays the off notes") — STILL LIVE for the regular,
                        // non-Euclideous BUILD-page EUCLID processor's own dual-voice feature (GridUI.swift's
                        // `euclidHitMissBox`). The `!isEuclideousRow` guard (Paul 2026-10-10 ferry §2.4: "load
                        // it as HIT, ignore the old miss-side settings") is the explicit fix for a real
                        // conflict found during implementation: `missNoteSel`/`missGate`/`missOctave`/
                        // `missVelocity` are SHARED fields the ferry's own "remove from the engine" wording
                        // can't actually mean literally, since the regular processor still needs them — so
                        // instead, Euclideous's own row is unconditionally excluded from this branch,
                        // regardless of whatever stale `missNoteSel` an old Euclideous doc might still carry.
                        // `missNoteSel == nil` is the whole feature's on/off switch (nil ⇒ today's silent-rest
                        // behaviour, byte-identical for every doc that's never touched this) — there's no
                        // separate enable flag. No DIE salt on either side anymore (DIE was removed entire the
                        // same day — "drop it, please"). RIFF/ARP are NOT offered on the miss side (the UI never
                        // shows those two chips there); guarded explicitly so a stray `.riff`/`.arp` miss pick
                        // (a hand-edited doc, or a future UI slip) stays silent rather than falling through to
                        // `resolveEuclidPick`'s `default: (nil, nil)`, which reads as ALL (strike everything) —
                        // an honest no-op, not an accidental loud one.
                        guard missSel != .riff && missSel != .arp else { return }
                        // VELOCITY 0 = EFFECTIVELY OFF — same guard as the HIT side above, same reasoning (a
                        // MISS line scaled to 0 should be silent, not audible at clampVel's 1...127 floor).
                        guard missVelocity > 0 else { return }
                        let effMisses = Int64(max(1, cycleLen - cycleHits))   // every cycle is hits+misses, so this is just the complement of effHits
                        var missesUpTo = 0; for s in 0...raw where !isHitAt(s) { missesUpTo += 1 }
                        let missOrd = cy * effMisses + Int64(missesUpTo - 1)
                        let (pickIndex, pickRange) = resolveEuclidPick(missSel, ord: missOrd, count: laneCount(lineIndex))
                        let missGateReal = min(sub * missGate, S * 0.95)
                        if let range = pickRange {
                            for idx in range.lo...range.hi { strikeChord(tau: mTickBeat, velScale: missVelocity, gateBeats: missGateReal, onlyIndex: idx, octave: missOctave, busOverride: busOverride, srcOverride: laneNotes(lineIndex)) }
                        } else {
                            strikeChord(tau: mTickBeat, velScale: missVelocity, gateBeats: missGateReal, onlyIndex: pickIndex, octave: missOctave, busOverride: busOverride, srcOverride: laneNotes(lineIndex))
                        }
                        // NOTE VIEW (ferry §4.3, "miss-playing"): mirrors the SAME 3 pick shapes the real
                        // strike calls above resolve (a single index / a range / both-nil-meaning-ALL),
                        // writing straight into `nvScratch` — no `resolvedPickIndices([Int])` detour and
                        // no `.compactMap` (§5.1: neither call site above this needs to allocate either,
                        // so this read-only mirror shouldn't be the one place that does).
                        if nvSent {
                            let missNotesPool = laneNotes(lineIndex)
                            var missNC = 0
                            func addMiss(_ idx: Int) {
                                guard idx >= 0, idx < missNotesPool.count, missNC < Router.noteViewMaxNotes else { return }
                                if let p = finalPitch(Int(missNotesPool[idx].note), oct: missOctave) { nvScratch[missNC] = p; missNC += 1 }
                            }
                            if let range = pickRange { for idx in range.lo...range.hi { addMiss(idx) } }
                            else if let idx = pickIndex { addMiss(idx) }
                            else { for idx in 0..<missNotesPool.count { addMiss(idx) } }
                            if missNC > 0 {
                                let (onset, duration) = nvTiming(missGateReal)
                                pushNoteViewEvent(lane: lineIndex, onsetBeat: onset, durationBeat: duration, kind: 1, noteCount: missNC)
                            }
                        }
                    }
                }
            }
            // A pulses<=0 row is an UNUSED fixed slot — skipped entirely, not run-and-silenced — UNLESS
            // `patternMiss` is engaged (Paul 2026-10-10 ferry §2.2's own literal example: "0 hits in MISS
            // mode plays every step"). Without this exception a 0-pulse line is discarded here BEFORE
            // `runEuclidLine` ever gets a chance to invert it, silently contradicting that exact example — a
            // real bug caught by this ferry's own test, not assumed safe just because the guard predates it.
            // `iterateTicks`
            // used to dedup via a scalar `lastTick[row]` SHARED across every line on this row (safe for one real
            // line; a known timing-smear limitation for 2+ real lines sharing a row across a window boundary —
            // FIXED 2026-10-05, `iterateTicks` now dedups per (row, lineIndex), one scalar per line). Before that
            // fix, running all 4 lines unconditionally under POOL (which overrides EVERY line's K to the
            // held-note count, ignoring its own authored `pulses`) turned the 3 always-present silent padding
            // rows into 3 more real, identical lines competing for that shared dedup state — caught by
            // `testEuclidPulsesFromPoolTracksHeldCount` going 9→54 note-ons, traced with a throwaway debug trace,
            // not guessed. Skipping a pulses<=0 row still keeps it out of the dedup contention entirely (now
            // moot for correctness, since lines no longer share a slot, but still cheap and matches the idle-row
            // mockup — "0 hits, no comet" — an unused row stays silent regardless of POOL).
            // PLAY/STOP (Paul 2026-10-01): `enabledResolved` gates emission ONLY — pulses/steps/rotate are never
            // touched by the toggle, so re-enabling a lane resumes exactly the pattern it had before (not the
            // pulses=0 "unused slot" case just above, which is a different, permanent-until-edited state).
            // `lineIndex` (the array position, 0...3 — fixed per-lane identity, NOT a re-packed "nth active
            // line" count) is each line's OWN tick-dedup slot, so a lane keeps the SAME slot across windows
            // where a sibling lane happens to be silent — using `.enumerated()`'s offset directly, not a
            // separately-tracked "active line count", is what makes that stable.
            // ONE GLOBAL RIFF/NOTE SOURCE (Paul 2026-10-12, second same-day ferry) — `laneNotes(0)`/
            // `laneCount(0)` now resolve to the ONE shared global pool regardless of the `0` argument
            // (every lane reads the same buffer post-restructure, so this is no longer "lane 0's own pool
            // as a representative sample" — it's definitionally the SAME pool every lane's own walk uses).
            // `euclideousRiffLiveNotes`/`euclideousRiffLivePool()` — the riff panel's existing "show the
            // resolved note" readout — is exactly the new label column's own data source too, unchanged.
            if r == Snap.euclideousRow {
                let notes = laneNotes(0)
                riffSrcNoteCount = min(riffSrcNoteBuf.count, laneCount(0))
                for (i, sn) in notes.enumerated() where i < riffSrcNoteCount { riffSrcNoteBuf[i] = sn }
                euclideousRiffLiveCount = min(euclideousRiffLiveNotes.count, riffSrcNoteCount)
                for i in 0..<euclideousRiffLiveCount { euclideousRiffLiveNotes[i] = UInt8(max(0, min(127, riffSrcNoteBuf[i].note))) }
            } else {
                riffSrcNoteCount = srcNoteCount
                for i in 0..<srcNoteCount { riffSrcNoteBuf[i] = srcNoteBuf[i] }
            }
            // GATE FOLLOWS THE RHYTHM (2026-10-13 ferry §2.5/§4.4: "lane stopped... end everything
            // immediately") — a SEPARATE, UNCONDITIONAL loop over all 4 lines, deliberately NOT nested
            // inside the `where`-filtered dispatch loop below: that loop's own `where ... && L.
            // enabledResolved` guard means its body never executes once a lane is disabled — including on
            // the very render where it flips — so a check placed inside it could never observe the
            // true→false transition at all. Gated on `isEuclideousRow` (the 4-slot `euclideousLegato*`/
            // `euclideousLineWasEnabled` arrays are Euclideous-specific; an ordinary non-Euclideous EUCLID
            // row elsewhere in the grid also populates `p.euclidLines`, confirmed elsewhere in this
            // function — without this guard it would corrupt Euclideous's own tracking).
            if isEuclideousRow {
                for i in 0..<4 {
                    let isEnabled = i < p.euclidLines.count ? p.euclidLines[i].enabledResolved : true
                    if euclideousLineWasEnabled[i] && !isEnabled {
                        closeLegatoVoices(lane: i, atSample: windowStart, out: out)
                        if p.polyRiff.on { cutLaneVoices(i, atSample: windowStart, out: out) }   // POLY RIFF: a long note is not left ringing for up to 120 hits after its lane is stopped (MONO's ring-out is one gap, unchanged)
                    }
                    euclideousLineWasEnabled[i] = isEnabled
                }
            }
            // UI POLL (§4/§6) — written here, once per render window, regardless of `isEuclideousRow`-gating elsewhere: harmless for a
            // non-Euclideous cell (these same defaulted SnapParams fields just resolve to riff 0 there, never read by any UI). The LANES
            // sequencer's single step index is gone with the sequencer (2026-10-18): `euclideousLanesSeqStepLive` stays -1.
            if isEuclideousRow {
                let riffsSeqStepBeats = p.euclideousRiffsSeqRate.barsFraction * beatsPerBar
                let currentRiffsStep = euclideousSeqStepIndex(beat: fBeatPos, stepBeats: riffsSeqStepBeats, len: p.euclideousRiffsSeqLen)
                euclideousRiffsSeqStepLive = currentRiffsStep
            }
            // LANES GRID MUTE EDGE-DETECT (ferry §2.2: "held notes close at the boundary, but the boundaries are now each lane's OWN cell
            // boundaries, not one global step boundary") — the same per-lane legato walk-and-close as the PLAY/STOP sweep above, keyed on
            // "is this lane audible": enabled AND its own mute cell at that beat is set. A lane that went quiet exactly at (or before) this
            // window closes at the window start; one whose next cell boundary falls INSIDE the window closes at that boundary's sample.
            // Runs AFTER the PLAY/STOP sweep (if that already closed this lane's tracked voices this render, `euclideousLegatoCount[i]` is 0
            // and this is a no-op — no double-close).
            if isEuclideousRow {
                let windowEndBeat = fBeatPos + windowBeats
                for i in 0..<4 {
                    let enabled = i < p.euclidLines.count ? p.euclidLines[i].enabledResolved : true
                    var closeAt: Int64? = nil
                    var audibleAtEnd = false
                    if enabled {
                        var cells: UInt16 = 0xFFFF
                        var unit = 0.0
                        if i < p.euclidLines.count {
                            let geo = euclideousLaneStepGeometry(lines: p.euclidLines, lane: i, defaultRateBeats: p.euclidRateBeats)
                            let g = euclideousLaneGridResolved(line: p.euclidLines[i], lane: i, legacyOn: p.euclideousLanesSeqOn,
                                                               legacyRate: p.euclideousLanesSeqRate, legacyLen: p.euclideousLanesSeqLen,
                                                               legacyCells: p.euclideousLanesSeqCells, stepBeats: geo.sub,
                                                               passBeats: Double(geo.cycleLen) * geo.sub, beatsPerBar: beatsPerBar)
                            cells = g.muteCells
                            unit = g.muteUnit.beats(stepBeats: geo.sub, passBeats: Double(geo.cycleLen) * geo.sub)
                        }
                        // LANE SOLO (2026-10-21): a lane the solo mask silences is "not audible" here exactly as a muted cell is — its tracked legato voices close at the window start when solo first silences it, and it is
                        // audible again (for the next edge) when solo lets it back. `euclideousLaneMayStrike` is the one decision, shared with the per-hit test.
                        let soloMaskSweep = soloMaskNow(snapshot: p.soloMask)
                        let partSoloSweep = partSoloMaskNow(snapshot: p.partSoloMask)   // PER-PART SOLO (MIX v2)
                        lastSnapshotSoloMask = p.soloMask & 0x0F
                        lastSnapshotPartSoloMask = p.partSoloMask
                        cutSoloSilencedLanes(soloMask: soloMaskSweep, partMask: partSoloSweep, atSample: windowStart, out: out)
                        let audibleAtStart = euclideousLaneMayStrike(lane: i, soloMask: soloMaskSweep, muteAudible: euclideousLaneAudible(beat: fBeatPos, cells16: cells, unitBeats: unit), enabled: true, partMask: partSoloSweep)
                        if euclideousLaneWasAudibleThisStep[i] && !audibleAtStart {
                            closeAt = windowStart
                        } else if audibleAtStart,
                                  let b = euclideousLaneMuteStart(fromBeat: fBeatPos, toBeat: windowEndBeat, cells16: cells, unitBeats: unit) {
                            closeAt = windowStart + Int64(max(0, (b - fBeatPos) / beatsPerSample))
                        }
                        audibleAtEnd = euclideousLaneMayStrike(lane: i, soloMask: soloMaskSweep, muteAudible: euclideousLaneAudible(beat: windowEndBeat - 1e-9, cells16: cells, unitBeats: unit), enabled: true, partMask: partSoloSweep)
                    } else if euclideousLaneWasAudibleThisStep[i] {
                        closeAt = windowStart
                    }
                    if let closeSample = closeAt {
                        closeLegatoVoices(lane: i, atSample: closeSample, out: out)
                    }
                    euclideousLaneWasAudibleThisStep[i] = enabled && audibleAtEnd
                    // GATE TAB (Paul 2026-12-09): a part that can no longer strike ends its NEXT holds (`euclideousEndPartNextHolds`)
                    if i < p.euclidLines.count {
                        let L = p.euclidLines[i], kit = euclideousKit.kitOn(i)
                        let riffSounds = laneSounds(L.riffOnResolved, kit ? p.drumMaster : p.riffMaster)
                        let notesSounds = laneSounds(L.notesOnResolved, kit ? p.swapMaster : p.stackMaster)
                        var allRests = false
                        if riffSounds, !kit, !p.polyRiff.on, let rk = p.euclideousRiff.ranks, !rk.isEmpty {
                            allRests = true
                            for v in rk where v != 0 { allRests = false; break }
                        }
                        if !riffSounds || allRests { euclideousEndPartNextHolds(bus: 2 * i, lane: i, at: windowStart, out: out) }
                        if !notesSounds { euclideousEndPartNextHolds(bus: 2 * i + 1, lane: i, at: windowStart, out: out) }
                    }
                }
            }
            // LISTEN (ferry 2026-10-14 §9): "a partner is processed before any lane that listens to it" —
            // Euclideous's own row walks its 4 lanes in that dependency order instead of raw array order;
            // every OTHER `.euclid` cell (LISTEN fields always nil there) gets the byte-identical plain
            // index order back, since `euclideousListenProcessingOrder` reduces to it when no lane has any
            // LISTEN mode lit (confirmed by construction: with every `deps[i]` empty, Kahn's algorithm
            // places lane 0, then 1, then 2, then 3, in that exact order).
            // LANE LOCK (D3): decide, once per window, which locked lanes land on a grid line in it (tick-exact below) and which already run on L.
            if isEuclideousRow && !p.euclideousLocks.isEmpty {
                planLocks(locks: p.euclideousLocks, lines: p.euclidLines, revs: p.lockRevs, windowStartBeat: beatPos, windowEndBeat: beatPos + windowBeats)
            } else {
                lockAnyActive = false; lockHasSplit = false; lockPerturbedMask = 0
                if isEuclideousRow { for i in 0..<4 { lockOverrideActive[i] = false } }
            }
            // ANSWER 5.7: end whatever lane `lane` was holding open (a legato note) at `tau` — the lane's phase changes there.
            func answerCloseLegato(_ lane: Int, atBeat tau: Double) {
                reconcileEuclidLegato(lineIndex: lane, pitches: [], pitchCount: 0, vels: [], gates: [], tau: tau, isRatchetThisHit: false, overlapBeats: 0.010 * (tempo / 60.0), busOf: { _ in nil })
            }
            // ANSWER (2026-11-02): this window's cycle phases and trades (the Euclideous row's only). A boundary waits for the next window under a lock split, so a lane never has more than two segments.
            if isEuclideousRow { planAnswer(lines: p.euclidLines, mStart: mWinStart, mEnd: mWinEnd, defaultRateBeats: p.euclidRateBeats, splitSuppressed: lockHasSplit) }
            else { answerEngaged = false; answerBeforeBits = 0; answerAfterBits = 0; answerTradeBits = 0; answerFlipAtStart = 0; for i in 0..<4 { answerBoundary[i] = .infinity; answerTraderOf[i] = 0 } }
            // LISTEN REBUILT: the new single-source processing order (§9.3) — a source is still always
            // processed before any lane that depends on it, now also load-bearing for ECHO (§5.1), which
            // (unlike every OLD mode) reads the source's actual per-hit CAPTURED strike, not a fresh
            // re-derivation from its stored config.
            // Allocation-free: the order is built into a Router-owned scratch (the arrays-and-Set form allocated about eight times per window).
            let euclideousListenCount: Int
            if isEuclideousRow { euclideousListenCount = euclideousListenProcessingOrderInto(&euclideousListenOrderScratch, lines: p.euclidLines) }
            else { euclideousListenCount = min(p.euclidLines.count, euclideousListenOrderScratch.count); for i in 0..<euclideousListenCount { euclideousListenOrderScratch[i] = i } }
            emitterRatchets = isEuclideousRow ? p.emitterRatchets : EmitterRatchetSnap()   // EMITTER RATCHET: the Euclideous row's four output ratchets (inert default for every other cell)
            emitterSpillAny = emitterRatchets.spillAny   // RATCH LENGTH: gate the per-output choke (false ⇒ never runs ⇒ byte-identical)
            if isEuclideousRow, p.laneRatchets != laneRatchets {   // DRUM RATCH ON THE LANES §3.9: a ratchet turned off (or a lane no longer DRUM) drops its pending strikes
                for slot in 0..<8 where laneRatchets[slot].on && !p.laneRatchets[slot].on { dropLaneRatchetTails(slot: slot) }
                laneRatchets = p.laneRatchets
            }
            euclideousKit = isEuclideousRow ? p.kitSnap : .none   // KIT SOURCE: the render-ready kit for this row (empty elsewhere)
            euclideousMelVel = isEuclideousRow ? p.melVelSnap : EuclideousMelVelSnap()   // VELOCITY GRID §2.3 MELODIC
            euclideousGate = isEuclideousRow ? p.gateSnap : EuclideousGateSnap()   // GATE TAB §2.3
            if isEuclideousRow, fBeatsPerSample > 0 { modeMinSamples = Int64(euclideousMinNoteBeats(ms: p.euclideousMinNoteMs, tempo: tempo) / fBeatsPerSample) }   // GATE ABS | REL AND OFF: MIN NOTE for a repeat's gap
            var hitLanes: UInt8 = 0   // VELOCITY TAB V2 §2.2: which lanes have a HIT walk (only those pay for the hit ordinal)
            for li in 0..<4 {
                let drumHit = euclideousKit.kitOn(li) && (euclideousKit.drumRiffEveryOf(li) == .hit || euclideousKit.kitEveryOf(li) == .hit)
                let melHit = (euclideousMelVel.active[li * 2] && euclideousMelVel.every[li * 2] == .hit) || (euclideousMelVel.active[li * 2 + 1] && euclideousMelVel.every[li * 2 + 1] == .hit)
                if drumHit || melHit { hitLanes |= UInt8(1) << UInt8(li) }
            }
            velHitLanes = hitLanes | euclideousGate.hitLanes   // GATE TAB: a lane with a HIT gate walk pays for the hit ordinal too
            // DRUM VELOCITY TAB §2.6 / VELOCITY GRID §3.2: a lane that changes mode (MELODIC ↔ DRUM) starts its strips over — nothing stale from the other mode.
            var kitMaskNow: UInt8 = 0
            for li in 0..<4 where euclideousKit.kitOn(li) { kitMaskNow |= UInt8(1) << UInt8(li) }
            if kitMaskNow != liveKitMask {
                for li in 0..<4 where (kitMaskNow ^ liveKitMask) & (UInt8(1) << UInt8(li)) != 0 {
                    cutLaneVoices(li, atSample: windowStart, out: out)   // GATE TAB §2.4 / test 11: a mode change ends whatever the lane holds (NEXT included) — the other mode's parts never end it
                    drumLiveGate &= ~(UInt64(0xFFFF) << UInt64(16 * li))
                    drumLiveVel &= ~(UInt64(0xFFFF) << UInt64(16 * li)); liveNotes |= UInt64(0xFFFF) << UInt64(16 * li); drumLiveKitNotes |= UInt32(0xFF) << UInt32(8 * li)
                }
                liveKitMask = kitMaskNow
            }
            // DRUM GRID §3.3: adopt each lane's RATE multiplier only when the window enters a new HOST beat (so a mid-step change lands on the next beat, not instantly). Between beats the applied rate holds ⇒ the rate is constant within a window.
            if isEuclideousRow {
                let beatFloor = Int(floor(beatPos + 1e-9))
                if beatFloor != euclideousDrumRatePrevBeat {
                    for l in 0..<4 { euclideousDrumRateApplied[l] = euclideousKit.padRate(l) }
                    euclideousDrumRatePrevBeat = beatFloor
                }
            }
            emitterCCs = isEuclideousRow ? p.emitterCCs : EmitterCCSnap()   // EMITTER CC — CC SLOTS: the Euclideous row's 4×3 CC slots (inert default elsewhere)
            emitterCCAny = emitterCCs.anyOn
            do {   // CC SLOTS: the off→on edge per SLOT — a freshly-on slot waits for the next hit and starts from a clean "no value sent"
                var onMask: UInt16 = 0
                for k in 0..<Self.ccSlots where emitterCCs[k].on { onMask |= UInt16(1) << UInt16(k) }
                let turnedOn = onMask & ~ccPrevOnMask
                if turnedOn != 0 { if gateOn { ccPendingReset &= ~turnedOn }      // (one that waits for its output to come in, EMITTER TOGGLES: on again, the slot sets its CC itself)
                    ccArmedMask &= ~turnedOn; ccRecValid &= ~turnedOn; for k in 0..<Self.ccSlots where turnedOn & (UInt16(1) << UInt16(k)) != 0 { ccLastSentVal[k] = -1 } }
                // A slot switched OFF with a value standing on the wire would leave the synth stuck at the last CC. Park it at its LOW once (ccRampPass sends it, even with no slot left on — amendment 1).
                let turnedOff = ccPrevOnMask & ~onMask
                for k in 0..<Self.ccSlots where turnedOff & (UInt16(1) << UInt16(k)) != 0 && ccLastSentVal[k] >= 0 { ccPendingReset |= UInt16(1) << UInt16(k) }
                ccPrevOnMask = onMask
                // A setting changed under a running segment (a slider dragged while it plays): re-plan it from the latest hit's inputs NOW, so the CC — and the page's ring — follow the setting at once instead of finishing the old ramp until the next
                // hit.
                for k in 0..<Self.ccSlots where emitterCCs[k].on && ccRecValid & (UInt16(1) << UInt16(k)) != 0 && emitterCCs[k] != ccSegCfg[k] { ccBuildSegment(k, cfg: emitterCCs[k]) }
                // CC SLOTS: the only per-lane fact the DRIVER (§2.1) reads is each lane's output routing (its riff|notes parts' outputs). Built once a window while any slot is on.
                if emitterCCAny {
                    for li in 0..<4 { ccLaneRoutes[li] = li < p.euclidLines.count ? (partOut[li * 2] | partOut[li * 2 + 1]) & 0x0F : 0 }
                }
                // CC PARTS §4.3: is a new-order slot on? And a lane whose walks such a slot reads pays for its hit count, as a lane with a HIT walk does (a MELODIC velocity walk at 127 / 127 is read by no note, so nobody counted for it).
                ccFirstAny = false; ccFirstLanes = 0
                if emitterCCAny {
                    for k in 0..<Self.ccSlots where emitterCCs[k].on && emitterCCs[k].newOrder {
                        ccFirstAny = true
                        let d = euclideousCCDriver(emitter: k / Self.ccSlotsPer, slot: k % Self.ccSlotsPer, driverLane: emitterCCs[k].driverLane, laneRoutes: ccLaneRoutes)
                        ccFirstLanes |= UInt8(1) << UInt8((d - 1) & 3)
                    }
                    velHitLanes |= ccFirstLanes
                }
            }
            // LISTEN AVOID (rebuilt 2026-11-01): a lane whose PITCH is AVOID punches a hole in its OWN hit whenever its SOURCE lane is PLAYING (the source's step holds a hit — step-based since 2026-11-06). That needs the source's window hit-schedule known BEFORE any lane plays
            // (the old echo read saw a later-indexed source's PREVIOUS window), so AVOID source lanes JOIN the lane-clock pre-pass. `listenSource`/`listenPitch` are not lane-lock fields, so the snapshot doc is the true set.
            // ANSWER v2 (2026-11-06): the RHYTHM modes MEET / AVOID filter the own hit against the source's step too, so they need the source clock in the pre-pass — exactly as the legacy PITCH AVOID does.
            var avoidSourceMask: UInt8 = 0
            if isEuclideousRow {
                for li in 0..<min(4, p.euclidLines.count) {
                    let L = p.euclidLines[li]
                    guard L.listenPitchResolved == .avoid || L.listenRhythmResolved == .meet || L.listenRhythmResolved == .avoid else { continue }
                    let src = L.listenSourceResolved(ownLane: li)
                    if src >= 0, src < 4, src != li { avoidSourceMask |= UInt8(1) << UInt8(src) }
                }
            }
            // CC SLOTS: a slot's shape reads its DRIVER lane's OWN next hit, computed inline from the walk at advOrd+1 as the hit fires — so CC no longer needs any lane in the clock pre-pass (the merged-stream pre-pass is retired).
            // RIBBON SETTINGS §6.5: with a TUTTI mark set, EVERY lane needs its clock captured in the pre-pass so the fire table knows all lanes' hits together (byte-identical when no mark — `tuttiActive` is false, so nothing is added).
            let tuttiPrePass = isEuclideousRow && p.ribbon.tuttiActive && scrubRiffRankNow == 0 && scrubStackRankNow == 0
            // RIFF SOURCE ferry (2026-11-22): every lane in any reader's root chain needs its clock captured (the source + up the chain).
            var riffSourceMask: UInt8 = 0
            for i in 0..<4 { euclideousRiffSrc[i] = -1 }
            if isEuclideousRow {
                for li in 0..<min(4, p.euclidLines.count) { euclideousRiffSrc[li] = p.euclidLines[li].riffSourceLaneResolved(ownLane: li) ?? -1 }
                // Mark every lane in any reader's root chain (source + up, ≤ 3 links). Inlined — NO allocation (no `.map`, no chain array) on the render path, so a reader document stays invariant-3 clean.
                for li in 0..<min(4, p.euclidLines.count) where euclideousRiffSrc[li] >= 0 {
                    riffSourceMask |= UInt8(1) << UInt8(li & 3)
                    var cur = li, seen: UInt8 = UInt8(1) << UInt8(li & 3)
                    for _ in 0..<3 {
                        let s = euclideousRiffSrc[cur]
                        if s < 0 || s >= 4 || s == cur || (seen & (UInt8(1) << UInt8(s & 3))) != 0 { break }
                        riffSourceMask |= UInt8(1) << UInt8(s & 3); seen |= UInt8(1) << UInt8(s & 3); cur = s
                    }
                }
            }
            let clockMask = avoidSourceMask | riffSourceMask | (tuttiPrePass ? 0x0F : 0)   // lanes needing a pre-pass clock: AVOID source ∪ RIFF-SOURCE chain ∪ (TUTTI → all four)
            if clockMask != 0 {
                for i in 0..<8 { laneClocks[i].valid = false }
                for i in 0..<4 { laneClockSplit[i] = false; euclideousRiffClocks[i].valid = false }
            }
            // ANSWER 5.7: a phase boundary ends what a lane was holding the way a mode change does — at the boundary instant (a legato note the old phase left open; finite gates end by themselves). Done for EVERY lane before any lane
            // plays: a lane processed earlier can push a TRADE hit onto a later lane's legato state, and that first phase-B note must not be closed with the old phase's.
            if answerEngaged {
                for lane in 0..<min(4, p.euclidLines.count) {
                    if (answerFlipAtStart >> UInt8(lane)) & 1 != 0 { answerCloseLegato(lane, atBeat: mWinStart) }
                    let b = answerBoundary[lane]
                    if b.isFinite && ((answerBeforeBits ^ answerAfterBits) >> UInt8(lane)) & 1 != 0 { answerCloseLegato(lane, atBeat: b) }
                }
            }
            for clockPassIndex in 0..<(clockMask != 0 ? 2 : 1) {
            laneClockPass = clockMask != 0 && clockPassIndex == 0
            for listenSlot in 0..<euclideousListenCount {
                let lineIndex = euclideousListenOrderScratch[listenSlot]
                guard lineIndex < p.euclidLines.count else { continue }
                if laneClockPass && clockMask & (UInt8(1) << UInt8(lineIndex)) == 0 { continue }   // the pre-pass visits only the clock lanes (AVOID source, RIFF SOURCE chain, TUTTI)
                // RANDOM MODE ferry (§6.1): "one slot per card tab" — a lane may have THREE independent
                // pending THROW/TWEAK/BACK/hold overrides in flight at once, each at its own `landingBeat`,
                // compared against `beatPos` — the SAME absolute beat every other per-tick decision in this
                // function already uses, never a second clock. A per-tick comparison, not a one-shot consumed
                // flag (invariant 2: derived, never accumulated) — every render re-checks it, so it's stable
                // regardless of how many renders straddle the landing beat. §10's "never touched" fields are
                // enforced structurally: only the three groups of arguments below ever read `*Roll`.
                // §5.6: the hold's own override takes priority — "the original keeps playing until the hold
                // ends" even while an unrelated THROW/TWEAK keeps landing underneath it on schedule.
                func euclideousLandedRoll(_ tab: EuclideousRandomTab) -> EuclideousPendingRoll? {
                    guard isEuclideousRow else { return nil }
                    let slot = euclideousRandomPendingSlot(lane: lineIndex, tab: tab)
                    if slot < euclideousHoldOverrides.count, let hold = euclideousHoldOverrides[slot],
                       euclideousRandomShouldApply(hostBeat: beatPos, landingBeat: hold.landingBeat) { return hold }
                    guard slot < euclideousPendingRolls.count, let roll = euclideousPendingRolls[slot] else { return nil }
                    return euclideousRandomShouldApply(hostBeat: beatPos, landingBeat: roll.landingBeat) ? roll : nil
                }
                let rhythmRoll = euclideousLandedRoll(.rhythm)
                let riffRoll = euclideousLandedRoll(.riff)
                let notesRoll = euclideousLandedRoll(.notes)
                // LANE LOCK: the lane plays its window in one segment, or — when a lock snap lands inside it — in two: the old line for the ticks before the line, L applied from it.
                func runSegment(tickFrom: Double, tickBefore: Double) {
                let L = linesView[lineIndex]
                // INPUTS TEST (2026-11-08): the testing lane produces NO normal output (the audition below walks its pool instead); keep its pool fresh for the audition + the NOW display.
                if isEuclideousRow && lineIndex == euclideousTestLaneNow { if !laneClockPass { idleLanePoolSample(lane: lineIndex, line: L) }; return }
                // EUCLID FROM (ferry 2026-11-22, §4.1): a FOLLOWING Euclideous lane inherits its ROOT's STEPS/HITS/OFFSET/customHits
                // (the relative offsets summed in, `euclideousEffectiveEuclid`), read live; its own TILT/FLIP/direction/rate/gate/RESETS
                // apply downstream in the existing order (base → TILT → OFFSET → FLIP; a hand-edited root leaves follower TILT inert by
                // the existing customHits rule; FLIP toggles the follower's own patternMiss over the inherited shape ⇒ the complement, §4.4).
                // A non-following lane resolves root == itself ⇒ eff == own ⇒ byte-identical. A follower IGNORES a pending random RHYTHM
                // roll (§7.3) — eff overrides it. Allocation-free (reads the lines view in place; customHits is the root's own array, no copy).
                let euclidEff = isEuclideousRow ? euclideousEffectiveEuclid(linesView, lineIndex) : nil
                let euclidFollowing = (euclidEff?.root ?? lineIndex) != lineIndex
                let euclidPulsesIn  = euclidFollowing ? euclidEff!.pulses : (rhythmRoll?.pulses ?? L.pulses)
                let euclidStepsIn   = euclidFollowing ? euclidEff!.steps  : (rhythmRoll?.steps ?? L.steps)
                let euclidRotateIn  = euclidFollowing ? euclidEff!.rotate : (rhythmRoll?.rotate ?? L.rotate)
                let euclidCustomIn: [Bool]? = euclidFollowing ? linesView[euclidEff!.root].customHits : (rhythmRoll == nil ? L.customHits : nil)
                let euclidOffsetFracIn = euclidFollowing ? euclidEff!.offsetFraction : (rhythmRoll == nil ? L.offsetFractionResolved : 0)
                guard ((euclidFollowing ? euclidPulsesIn : L.pulses) > 0 || L.patternMissResolved) && L.enabledResolved else { if isEuclideousRow, lineIndex < 4 { idleLanePoolSample(lane: lineIndex, line: L); euclideousEndNextHolds(lane: lineIndex, at: fWindowStart, out: out) }; return }   // GATE TAB (Paul 2026-12-09): a lane with no hits ends its NEXT holds
                // ANSWER: which phase this segment plays in, and so which of the lane's rows act (a cycling row acts as if switched off in phase B, 5.5). With no cycle anywhere this is `L.listenRhythmResolved` / `listenPitchResolved`.
                let segPhaseB = answerEngaged && lineIndex < 4 && ((tickFrom + 1e-9 >= answerBoundary[lineIndex] ? answerAfterBits : answerBeforeBits) >> UInt8(lineIndex)) & 1 != 0
                // ANSWER v2 §4.1: a TRADING lane's RHYTHM/PITCH act as off (the engaged branch excludes them via the overload; the non-engaged branch does too, belt-and-suspenders for a trading lane that isn't cycle-engaged).
                let answerRows = answerEngaged ? euclideousAnswerEffectiveRows(L, phase: segPhaseB ? .b : .a) : EuclideousAnswerRows(rhythm: L.answerRhythmOnResolved && !L.answerTradeOnResolved, pitch: L.answerPitchOnResolved && !L.answerTradeOnResolved)
                // ANSWER v2 (2026-11-06): RHYTHM is COPY · FILL · MEET · AVOID (MEET/AVOID filter the OWN rhythm, below); PITCH is SHADOW · MIRROR · DODGE (`.avoid` can't reach PITCH once the UI drops it, mapped to SHADOW defensively).
                let segRhythmMode: EuclideousListenRhythmMode
                if answerRows.rhythm { switch L.answerRhythmModeResolved { case .copy: segRhythmMode = .copy; case .fill: segRhythmMode = .fill; case .meet: segRhythmMode = .meet; case .avoid: segRhythmMode = .avoid } } else { segRhythmMode = .own }
                let segPitchMode: EuclideousListenPitchMode
                if answerRows.pitch { switch L.answerPitchModeResolved { case .shadow: segPitchMode = .shadow; case .mirror: segPitchMode = .mirror; case .dodge: segPitchMode = .dodge; case .avoid: segPitchMode = .shadow } } else { segPitchMode = .own }
                // EUCLIDEOUS (Paul 2026-10-05): per-line RATE (nil ⇒ the machine-wide euclidRateBeats, byte-
                // identical for every line that's never set its own) and per-line EMITTER override (nil ⇒ the
                // cell's own bm, via strikeChord's busOverride).
                // OCT RANGE −2…+2 FOR EUCLIDEOUS ONLY (Paul 2026-10-13 ferry, "Engine" rule 4): `L.octaveResolved`
                // itself stays ±3 (shared with the regular, non-Euclideous BUILD-page EUCLID processor's own
                // OCTAVE stepper — narrowing it there would silently clip an unrelated feature, confirmed by
                // reading `GridUI.swift`'s `-3...3` control before deciding this) — the tighter range is applied
                // right here instead, gated on the SAME `isEuclideousRow` this per-row loop already computed.
                let euclideousOct = isEuclideousRow ? max(-2, min(2, L.octaveResolved)) : L.octaveResolved
                // KIT EDITOR V2 §1: the INPUTS MODE §2.4 fixed half-step gate on DRUM / KIT lanes is REMOVED — every lane takes its length from its own gate controls, as today.
                runEuclidLine(lineIndex: lineIndex, pulses: euclidPulsesIn, steps: euclidStepsIn, rotate: euclidRotateIn, dir: L.directionResolved,
                              noteSel: L.noteSelResolved, gate: L.gateResolved, octave: euclideousOct, velocity: L.velocityResolved,
                              velocityAbsolute: euclideousKit.kitOn(lineIndex) ? L.drumVelResolved : L.velocityAbsoluteResolved,   /* DRUM VELOCITY TAB decision 2: the DRUM part's MIX VEL (default 127), applied ÷127 after §2.2 */   // DRUM + riff IN: max-default base (Paul 2026-12-05) so the riff drives quiet→loud from the top. Riff OUT (the ladder) keeps the lane's own VEL — the ladder is the dynamics there, not the riff
                              rate: L.rate?.beats ?? p.euclidRateBeats,
                              busOverride: FourfoldPorts.laneBusMask(lineIndex),
                              riffBus: FourfoldPorts.busMask(lane: lineIndex, part: .riff), notesBus: FourfoldPorts.busMask(lane: lineIndex, part: .notes),
                              missNoteSel: L.missNoteSel, missGate: L.missGateResolved, missOctave: L.missOctaveResolved, missVelocity: L.missVelocityResolved,
                              patternMiss: L.patternMissResolved,
                              useRiff: L.useRiffResolved, riffRotate: riffRoll?.riffRotate ?? (isEuclideousRow && p.polyRiff.on ? L.riffRotateResolved(columns: EuclideousPolyMetrics.columns) : L.riffRotateResolved), riffOctave: L.riffOctaveResolved,
                              // EUCLIDEOUS-SCOPED DRUNK/RANDOM→FWD (Paul 2026-10-13 ferry, Presets rule 1):
                              // `riffStepAt`'s own `.drunk`/`.random` arms already degrade to the plain
                              // forward position regardless (confirmed by reading — this call was already
                              // audibly byte-identical to FWD for either stored value), but the Euclideous-
                              // scoped `euclideousRiffDirResolved` makes that explicit by construction rather
                              // than relying on an incidental engine fallback, and keeps this one call site
                              // consistent with the new WALK row's own "which direction is lit" UI check.
                              riffDir: riffRoll?.riffDir ?? (isEuclideousRow ? L.euclideousRiffDirResolved : L.riffDirResolved), riffDirSeed: L.riffDirSeedResolved, riffDirBias: L.riffDirBiasResolved,
                              tilt: L.tiltResolved,
                              riffLock: L.riffLockResolved, riffInvert: riffRoll?.riffInvert ?? L.riffInvertResolved, riffOnRest: riffRoll?.riffOnRest ?? L.riffOnRestResolved,
                              riffStride: riffRoll?.riffStride ?? L.riffStrideResolved, riffLength: isEuclideousRow && p.polyRiff.on ? L.riffLengthResolved(columns: EuclideousPolyMetrics.columns) : L.riffLengthResolved, riffAdvanceStep: riffRoll?.riffAdvanceStep ?? L.riffAdvanceStepResolved,
                              riffAdvanceEvery: riffRoll?.riffAdvanceEvery ?? L.riffAdvanceEveryResolved,   // RIFF WALK ferry §5: EVERY 1 (today's behaviour) by default
                              // LISTEN (ferry 2026-10-14 §1): "stop the Euclid mask affecting output" —
                              // Euclideous's own row now ALWAYS passes a disabled (default) mask, ignoring
                              // whatever `L.mask` holds, so every MASK-driven branch inside `runEuclidLine`
                              // (MUTE/PAUSE/RATCHET/REPEAT/CHORD/OCT/MIRROR/LEAP/CLIMB/ACCENT/SWELL) goes
                              // inert for Euclideous specifically — the FIELD/UI's underlying data and the
                              // engine code that reads it are both kept exactly as they were ("keep the
                              // mask's code and saved data for now"), just never fed a genuinely-enabled
                              // mask here. The non-Euclideous call path (none exists today, but kept
                              // symmetric for any future caller) still passes the real resolved mask.
                              melodyTranspose: L.melodyTransposeResolved, mask: (isEuclideousRow && !euclideousMaskEnabledForTests) ? EuclidLineMask() : L.maskResolved,
                              // RENDER-THREAD ALLOCATION FIX (2026-10-13 adversarial review): `customHitsResolved`
                              // can allocate (padding/truncating to a target length) whenever the stored array's
                              // own length disagrees with the target — a latent, currently-unreachable risk since
                              // every live write path keeps the two in sync, but a real hazard for a future
                              // migration/preset path that doesn't. The consumer (`runEuclidLine`'s own `if let
                              // custom = customHits {...}` branch, just above) already reads `custom[i]` with its
                              // own per-element bounds check (`i < custom.count ? custom[i] : false`, confirmed by
                              // reading before relying on it) — it already pads a shorter array and truncates a
                              // longer one for free, with no separate resized copy needed. Passing the RAW
                              // `L.customHits` directly removes the allocation possibility structurally, not just
                              // leaves it dormant.
                              customHits: euclidCustomIn,   // a landed random rhythm is a fresh Euclid pattern (see `euclideousRandomCommitPendingRoll`); a FOLLOWER (§4.1) reads its ROOT's customHits
                              // LIT NOTES PLUS THE RIFF (Paul 2026-10-13, second same-day ferry): harmless
                              // no-ops for every non-Euclideous row (the new `isEuclideousRow`-gated branch
                              // inside `runEuclidLine` never reads these otherwise) — `riffOnResolved`/
                              // `litNotesResolved`/etc. already migrate safely to byte-identical legacy
                              // behaviour for any line that's never touched the new fields, confirmed in
                              // Models.swift.
                              riffOn: isEuclideousRow ? laneSounds(L.riffOnResolved, euclideousKit.kitOn(lineIndex) ? p.drumMaster : p.riffMaster) : L.riffOnResolved,   // HEADER v2 §1.2: the PLAY RIFF master gates every lane's riff here, where the lane's own PLAY state is applied (so CC/ratchet/ALT/FILL/mute/emitters need not know). DRUM MASTERS (Paul 2026-12-03): a DRUM lane's main drum uses PLAY DRUM (`drumMaster`). Drum-ness is `euclideousKit.kitOn` — the snapshot carries it in `kitSnap`, NOT in the lane literal (`L.laneMode` is not threaded there). All masters default ON ⇒ byte-identical.
                              // NOTES TAB (2026-10-19): the lit order is fixed-size data (ten bytes and a count), built from the lane's stored order without allocating; WHEN / CHANCE / PLAY AS /
                              // RECEIVED are plain scalars. `noteOctShifts` is no longer passed at all — the per-note octave shifts stopped sounding (§6.7).
                              // NOTES AUDITION (2026-11-11): while a STACK cell is held, this lane's NOTES layer plays ONLY the held rank — override the lit order with the single-position order decoded above (every other input, incl. WHEN/CHANCE, is unchanged, so the audition rides the lane's own rhythm/play-as).
                              litOrder: (isEuclideousRow && lineIndex == euclideousNotesAuditionLaneNow) ? euclideousNotesAuditionOrder : (notesRoll?.notesLitOrder ?? L.litOrderResolved), notesWhen: notesRoll?.notesWhen ?? L.notesWhenResolved, notesChance: notesRoll?.notesChance ?? L.notesChanceResolved,
                              notesGaps: L.notesGapsResolved, notesFirst: L.notesFirstResolved,   // STACK WHEN ferry (2026-11-22)
                              notesPlaySeq: notesRoll != nil ? nil : L.notesPlaySeq, notesPlayAs: notesRoll?.notesPlayAs ?? L.notesPlayAsResolved, notesReceivedOnly: L.notesReceivedOnlyResolved,   // PLAY AS SEQUENCE: a random roll forces its one mode (nil seq ⇒ the fallback); else the lane's RAW chip sequence (no allocation, unlike …Resolved)
                              notesOn: isEuclideousRow ? laneSounds(L.notesOnResolved, euclideousKit.kitOn(lineIndex) ? p.swapMaster : p.stackMaster) : L.notesOnResolved,   // HEADER v2 §1.2: the PLAY STACK master gates every lane's stack here. DRUM MASTERS (Paul 2026-12-03): a DRUM lane's second drum uses PLAY SWAP (`swapMaster`); drum-ness is `euclideousKit.kitOn` (the snapshot's kitSnap, not `L.laneMode`). Master defaults ON ⇒ byte-identical.
                              notesVelocity: euclideousKit.kitOn(lineIndex) ? L.drumNotesVelResolved : L.notesVelocityResolved, /* DRUM VELOCITY TAB decision 2: the KIT part's MIX VEL defaults 127 on DRUM lanes */ notesGate: L.notesGateResolved, notesRing: L.notesRingResolved,
                              // PLAY AS ROWS (2026-11-11): the three chains (RAW optionals, no allocation) + per-rank counts + bass + shift/drift. A random roll does not touch them (it sets only the lit notes / WHEN / CHANCE).
                              notesOrderChain: L.notesOrderChain, notesVoicesChain: L.notesVoicesChain, notesSpreadChain: L.notesSpreadChain,
                              notesRankRoles: L.notesRankRolesResolved, notesRankRepeats: L.notesRankRepeats ?? 0,
                              notesBassOn: L.notesBassOnResolved, notesBassMode: L.notesBassModeResolved,
                              notesShiftStart: L.notesShiftStartResolved, notesDriftOn: L.notesDriftOnResolved, notesDriftStep: L.notesDriftStepResolved,
                              // LISTEN REBUILT (ferry 2026-10-23) — only Euclideous's own row ever has a
                              // non-OWN mode here (every other `.euclid` cell's `EuclidLine` never sets
                              // these fields, so they resolve to the byte-identical "off" defaults below).
                              listenRhythm: segRhythmMode, listenSource: L.listenSourceResolved(ownLane: lineIndex),
                              listenDelay: L.listenDelayResolved, listenFeel: L.listenFeelResolved, listenSpeed: L.listenSpeedResolved, listenDirection: L.listenDirectionResolved,
                              listenPitch: segPitchMode, listenInterval: L.listenIntervalResolved, listenOctave: L.listenOctaveResolved,
                              // RHYTHM POLISH (2026-10-22): a landed rhythm roll replaces the lane's pattern (a randomise clears the fraction), TILT's unrounded marker rides the lane itself.
                              offsetFraction: euclidOffsetFracIn, tiltFine: L.tiltIsFine,
                              // RATE ferry (2026-11-12): the lane's 8-bar speed strip (inactive ⇒ byte-identical). A landed random rhythm roll leaves it alone — RATE is not a randomised field.
                              tickFrom: tickFrom, tickBefore: tickBefore)
                }
                let aSplit = answerEngaged && lineIndex < 4 && !lockHasSplit ? answerBoundary[lineIndex] : Double.infinity
                if lockHasSplit {
                    linesView = lockLinesBefore; runSegment(tickFrom: -Double.infinity, tickBefore: lockSplitBeat)
                    linesView = lockLinesAfter; runSegment(tickFrom: lockSplitBeat, tickBefore: Double.infinity)
                } else if aSplit.isFinite {
                    linesView = lockAnyActive ? lockLinesAfter : p.euclidLines
                    runSegment(tickFrom: -Double.infinity, tickBefore: aSplit)
                    runSegment(tickFrom: aSplit, tickBefore: Double.infinity)
                } else {
                    linesView = lockAnyActive ? lockLinesAfter : p.euclidLines
                    runSegment(tickFrom: -Double.infinity, tickBefore: Double.infinity)
                }
            }
            if laneClockPass { buildTuttiFireTable(p: p, mWinStart: mWinStart, windowBeats: windowBeats) }   // RIBBON SETTINGS §6.5-6.9: after the clock pre-pass captures every lane, before the play pass
            }   // the clock pre-pass / play pass loop
            laneClockPass = false
            // INPUTS TEST (2026-11-08): the testing lane walks its pool across its emitters, once per window, on the free-running audition clock (its normal output was suppressed in runSegment).
            if isEuclideousRow, euclideousTestLaneNow >= 0 {
                euclideousRunAudition(lane: euclideousTestLaneNow, lines: p.euclidLines, windowStart: windowStart, windowEnd: windowEnd, out: out)
            }
            if isEuclideousRow {
                // EMITTER CC (CC tab, Nov 2026): the per-output CC ramp pass — the ramp from the last emission to the window end, plus the mute gate (LOW once, amendment 1). Inert (no ON emitter) ⇒ byte-identical, no messages.
                ccRampPass(windowStart: windowStart, windowEnd: windowEnd, endBeat: fBeatPos + windowBeats - 1e-9, beatsPerSample: beatsPerSample, out: out)
                // DRUM GRID AMD 2 (ferry 2026-12-02): TONE (the drum grid's CC send) was removed — the CC tab is the only drum-grid CC path now.
            }
            linesView = p.euclidLines   // release the scratch lines (so the next window rewrites them in place)
        default:
            break
        }
    }

    // MARK: - CELL MACHINE (feat/EditPageSpike) stage-2 — the serial chain feed

    /// CLOCK (AcceptanceCriteria-clock-processor, Paul 2026-09-26) — THE SOVEREIGN LAW, mechanically: the beat a
    /// downstream fold consumer at `target` should use for its OWN internal step/rate math, after composing every
    /// non-bypassed CLOCK stage strictly between `from` and `target` IN CHAIN ORDER (multiple CLOCKs compose — the
    /// composition test). No CLOCK in range ⇒ returns `atBeat` unchanged, so this is a no-op (byte-identical)
    /// whenever the feature is unused. This is the ONLY thing CLOCK touches: `S`/`cycleBeats` (needed only to size
    /// the lane's own SPAN) are read, never transformed — the caller's own window/column/span math is untouched,
    /// and the RETURNED value is substituted ONLY into that one consumer's own rate/slice formula, never
    /// propagated anywhere else (note pitch/velocity, gate timing, echo scheduling — all keep reading the real
    /// beat). CLOCK is now always the DRAWN lane below — FIXED/WAVE were removed entire (Paul 2026-09-26, same day —
    /// Paul's own spec describes one mechanism, not a choice of three).
    private func clockTransformedBeat(_ cell: SnapCell, from: Int, to target: Int, atBeat: Double, S: Double, cycleBeats: Double) -> Double {
        guard target > from else { return atBeat }
        var beat = atBeat
        var j = from
        while j < target {
            if !cell.slotBypass[j] {
                let p = cell.procs[j]
                if p.type == .clock {
                    // FREE (clockSpanN 0) is a real, tested mode here — the lane just laps forever from absolute
                    // beat 0 (clockDrawnPhase's own fullLaps factoring keeps that O(steps), never a per-lap walk
                    // since t=0). spanLadderBeats itself has no "0 = free" sentinel (n≤1 means ONE COLUMN, not
                    // free) — this mirrors the same explicit `> 0` guard RATCHET PATTERN/DEST use for their own
                    // free-run spans.
                    let period = p.clockSpanN > 0 ? spanLadderBeats(p.clockSpanN, S: S, row: cycleBeats) : 0
                    // rateBeats = S (Paul 2026-09-26): a clock column IS one grid column — no separate RATE dial.
                    // This is also what makes the matrix's live-column highlight (GridUI) trivially correct: it's
                    // the SAME clock the rest of the grid already extrapolates from, just widened to this lane's
                    // own STEPS/SPAN.
                    beat = clockDrawnPhase(beat, ratios: p.clockDrawnRatios, glide: p.clockDrawnGlide,
                                           steps: p.clockDrawnSteps, rateBeats: S, periodBeats: period)
                } else if p.type == .killStep {
                    // KILL STEP (Paul 2026-09-26, sibling to CLOCK) carries its OWN rate — unlike a clock column,
                    // its "column" isn't the cell's grid step, so `S` here is ITS resolved rate, not the caller's.
                    let rate = p.killStepRateBeats
                    let period = p.killStepSpanN > 0 ? spanLadderBeats(p.killStepSpanN, S: rate, row: cycleBeats) : 0
                    beat = killStepPhase(beat, columnMap: p.killStepColumnMap, columnsPerLap: p.killStepColumnsPerLap, steps: p.killStepCount, rateBeats: rate, periodBeats: period)
                }
            }
            j += 1
        }
        return beat
    }






    /// The emit bus-mask for a cell at musical beat `m` after its per-slice CHOP routing (independent main/alt/mute).
    /// CLOCK (Paul 2026-09-26, Stage 3): `clockFrom` — when ≥0 (the driver-fold call sites pass `driver + 1`) — is the
    /// slot a CLOCK stage between it and DEST's own slot would retime; DEST is the ONLY reader (CHOP's `chopSlice` and
    /// MUTE MATRIX's `columnStart` below are unaffected — this doesn't touch note timing, only DEST's own routing read).
    /// Default −1 ⇒ byte-identical to every pre-existing call site (no driver context, or CLOCK not yet reached there).
    private func chopMask(_ cell: SnapCell, m: Double, S: Double, base: UInt8, clockFrom: Int = -1, cycleBeats: Double = 0) -> UInt8 {
        // ONE bounded scan (≤8 procs) for the last DEST + the last MUTE — a proc is never both, so the else-if keeps each
        // "last wins" independently. DEST is the router (overrides CHOP); MUTE (§5) composes on top, removing emitters.
        var destProc = -1, muteProc = -1
        for j in 0..<cell.procs.count where !cell.slotBypass[j] {
            let t = cell.procs[j].type
            if t == .dest { destProc = j } else if t == .muteMatrix { muteProc = j }
        }
        var result: UInt8
        if destProc >= 0 {
            // DEST MATRIX (Paul 2026-08-22 §5, reworked 2026-09-26 — RATCHET-PATTERN-shaped): a routing-class processor that
            // OVERRIDES the emitter per step — the hocket painted (CHOP's dest row generalised); wins over CHOP (DEST is the
            // router). Its step is now driven by DEST's OWN FREE-RUNNING CLOCK (destRateBeats), not `chopSlice` (an 8-way
            // subdivision of the CELL'S OWN column) — that tied the matrix to whatever was driving notes through it, so the
            // lit cell in the editor had nothing to do with the emitter actually heard (the same class of bug RATCHET
            // PATTERN had before it got its own clock — see Router.swift's RATCHET fold comment above). A note passing
            // through reads whichever column DEST's own playhead is on AT THE NOTE'S TIME: col = floor(m ÷ destRateBeats)
            // mod 8. The UI matrix (GridUI's `.dest` case) extrapolates the SAME formula per animation frame, so the lit
            // cell and the audible route are always the same clock. −1 = NONE (no emitter — silence this step).
            let dp = cell.procs[destProc]
            let mClock = clockFrom >= 0 ? clockTransformedBeat(cell, from: clockFrom, to: destProc, atBeat: m, S: S, cycleBeats: cycleBeats) : m
            let rate = max(0.03125, dp.destRateBeats)
            let sl = (((Int((mClock / rate).rounded(.down))) % 8) + 8) % 8
            let d = dp.destSlices
            let e = sl < d.count ? max(-1, min(3, d[sl])) : 0
            result = e < 0 ? 0 : (UInt8(1) << UInt8(e))   // route to exactly this emitter, or none
        } else if cell.chopActive {
            let sl = Int(chopSlice(m, columnBeats: S))
            result = chopBusMask(base, main: (cell.chopMain >> UInt8(sl)) & 1 == 1, alt: (cell.chopAlt >> UInt8(sl)) & 1 == 1,
                                 mute: (cell.chopMute >> UInt8(sl)) & 1 == 1, altMask: cell.chopAltMask)
        } else { result = base }
        // MUTE MATRIX (Paul 2026-08-25 §5): remove the muted emitters for this step, indexed by the GRID COLUMN (0…7) —
        // NOT the chop sub-slice — so it matches CHANCE PATTERN / TIMING LANE: a MUTE machine across a ROW mutes the drawn
        // columns (a hold or a normal-rate driver only ever touches sub-slice 0, so sub-slice muting looked inert). If it
        // empties the mask the note is dropped (emitChop / emitColumnHolds skip a 0 mask → no voice opens → no stuck note).
        if muteProc >= 0 {
            let mm = cell.procs[muteProc].muteSlices
            let col = ((Int((columnStart(m, S) / S).rounded()) % 8) + 8) % 8   // the grid column, like CHANCE PATTERN's step
            result &= ~UInt8(col < mm.count ? max(0, min(15, mm[col])) : 0)
        }
        return result
    }

    // MARK: - per-row tick emitters (the process() per-window content, one method per processor)








    // (grid-chaining retired: `emitMirrorRow` — the referenced-parent mirror — is gone.)

    // MARK: - PREVIEW / cell audition (Phase 2, design 2026-07-26)




    // MARK: - audition (§6.4 / delta §5)





}
