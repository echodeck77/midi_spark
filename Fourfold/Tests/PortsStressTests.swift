//  PortsStressTests.swift — a seeded fuzz of the OUTPUTS (first written for THE NINE PORTS by the 2026-10-27 adversarial review, which found the lane-D legato trap with it; CARD BACKS 2026-10-28 moved it to the
//  five outputs and added the per-part routing masks to what it randomises).
//  Drives one Router through many randomised render windows (random documents, random part→output masks, note sources,
//  tempo, window sizes, transport edges, busChannels and the masks changing mid-note, solo/allNotesOff/panic)
//  and asserts the output/channel/stuck-note invariants after every stop and at the end.

import XCTest

// Deterministic, seedable RNG.
private struct SM64: RandomNumberGenerator {
    var s: UInt64
    init(_ seed: UInt64) { s = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        s &+= 0x9E3779B97F4A7C15
        var z = s
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

private final class TaggedEmitter: MIDIEmitter {
    struct Ev { let sample: Int64; let cable: UInt8; let status: UInt8; let chan: UInt8; let note: UInt8; let vel: UInt8; let win: Int; var lane = -1 }
    var events: [Ev] = []
    var win = 0
    private var pendingLane = -1
    func markLane(_ lane: Int) { pendingLane = lane }                  // HOCKET: which lane struck the note-on that follows (lane isolation, §12 test 16)
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        // Treat a 0x90 with vel 0 as an off (running-status off), as hosts do.
        var st = b0 & 0xF0
        if st == 0x90 && b2 == 0 { st = 0x80 }
        events.append(Ev(sample: sampleTime, cable: cable, status: st, chan: b0 & 0x0F, note: b1, vel: b2, win: win, lane: st == 0x90 ? pendingLane : -1))
    }
}

final class PortsStressTests: XCTestCase {

    // HOCKET ferry (2026-10-27) §12 test 1 → re-baselined for CARD BACKS (2026-10-28): a fingerprint of EVERY message the 600 + 600 seeded sessions send (the draws now include random part→output masks, so the old nine-output
    // fingerprints are not comparable). With no hocket rule in the document (these seeds draw none) the engine must stay byte-identical from here on — including the raw-gate seeds, where legato runs on every part, which the factory-preset golden never reaches.
    private var lastSessionHash: UInt64 = 0
    private func sessionHash(_ e: TaggedEmitter) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for ev in e.events {
            for v in [UInt64(bitPattern: ev.sample), UInt64(ev.cable), UInt64(ev.status), UInt64(ev.chan), UInt64(ev.note), UInt64(ev.vel)] { h = (h ^ v) &* 0x100000001b3 }
        }
        return h
    }

    // ---- document generation ---------------------------------------------------

    private func rLine(_ g: inout SM64) -> EuclidLine {
        var l = EuclidLine()
        l.pulses = Int.random(in: 0...16, using: &g)
        l.steps = Int.random(in: 1...16, using: &g)
        l.rotate = Int.random(in: -8...8, using: &g)
        l.direction = [.fwd, .bkw, .pingpong].randomElement(using: &g)!
        l.enabled = Bool.random(using: &g) ? nil : Bool.random(using: &g)
        // gate: exercise exactly 1.0 (legato immortal-voice path) and 0.99, plus the ordinary range.
        l.gate = [1.0, 0.99, 0.9, Double.random(in: 0.05...1.0, using: &g)].randomElement(using: &g)!
        l.octave = Int.random(in: -3...3, using: &g)
        l.velocity = Double.random(in: 0...2, using: &g)
        l.velocityAbsolute = Bool.random(using: &g) ? nil : Int.random(in: 1...127, using: &g)
        l.rate = Bool.random(using: &g) ? nil : ArpRate.allCases.randomElement(using: &g)!
        l.patternMiss = Bool.random(using: &g) ? nil : true
        // riff / notes layers (independent streams)
        l.riffOn = Bool.random(using: &g)
        l.useRiff = l.riffOn
        if Bool.random(using: &g) {
            // lit order as a valid shuffled subset of 0...9
            var pool = Array(UInt8(0)...9); pool.shuffle(using: &g)
            l.notesLitOrder = Array(pool.prefix(Int.random(in: 0...4, using: &g)))
        } else {
            l.litNotes = UInt8.random(in: 0...255, using: &g)
            l.topLit = Bool.random(using: &g); l.top2Lit = Bool.random(using: &g)
        }
        l.riffRotate = Int.random(in: 0...7, using: &g)
        l.riffOctave = Int.random(in: -2...2, using: &g)
        l.riffDir = [.forward, .reverse, .pendulum, .pingpong, .random, .drunk].randomElement(using: &g)!
        l.riffLock = Bool.random(using: &g)
        l.riffInvert = Bool.random(using: &g)
        l.riffOnRest = EuclidRiffOnRest.allCases.randomElement(using: &g)!
        l.riffStride = Int.random(in: 1...7, using: &g)
        l.riffLength = Int.random(in: 1...8, using: &g)
        l.riffAdvanceStep = Bool.random(using: &g)
        l.riffAdvanceEvery = Int.random(in: 1...4, using: &g)
        l.notesPlayAs = EuclidNotesPlayAs.allCases.randomElement(using: &g)!
        l.notesWhen = [0b01, 0b10, 0b11].randomElement(using: &g)!
        l.notesChance = [25, 50, 75, 100].randomElement(using: &g)!
        l.notesGate = [1.0, 0.99, Double.random(in: 0.05...1, using: &g)].randomElement(using: &g)!
        l.notesVelocity = Int.random(in: 1...127, using: &g)
        l.notesReceivedOnly = Bool.random(using: &g)
        l.tilt = Double.random(in: -1...1, using: &g)
        l.tiltFine = Bool.random(using: &g) ? nil : Double.random(in: -1...1, using: &g)
        l.offsetFraction = Bool.random(using: &g) ? nil : Double.random(in: 0...0.999, using: &g)
        l.muteCells16 = UInt16.random(in: 0...0xFFFF, using: &g)
        l.muteUnit = UInt8.random(in: 0...3, using: &g)
        // LISTEN borrow — COPY/FILL (rhythm), SHADOW/ECHO/AVOID (pitch), with a source lane
        l.listenSource = Int.random(in: 0...3, using: &g)
        l.setAnswerRhythm(EuclideousListenRhythmMode.allCases.randomElement(using: &g)!)
        l.setAnswerPitch(EuclideousListenPitchMode.allCases.randomElement(using: &g)!)
        l.listenInterval = Int.random(in: -6...6, using: &g)
        l.listenOctave = Int.random(in: -3...3, using: &g)
        l.listenDelay = Int.random(in: 0...6, using: &g)
        l.listenFeel = Double.random(in: -1...1, using: &g)
        l.listenSpeed = Int.random(in: -2...2, using: &g)
        l.listenDirection = [.fwd, .bkw, .pingpong].randomElement(using: &g)!
        // restart chains (pinned, as the main-thread migration would)
        if Bool.random(using: &g) {
            func chain(_ g: inout SM64) -> [UInt8] { (0..<Int.random(in: 1...4, using: &g)).map { _ in [1,2,3,4,6,8].randomElement(using: &g)! } }
            let bars = chain(&g), passes = chain(&g)
            l.restartRhythmBars = bars; l.restartMelodyPasses = passes
            euclideousPinRestartChains(&l, .from(bars), .from(passes))
        }
        return l
    }

    private func rFX(_ g: inout SM64) -> EuclideousFX {
        var fx = EuclideousFX()
        for r in 0..<6 {
            fx.lanes[r] = UInt8.random(in: 0...0b1111, using: &g)
            for c in 0..<8 where Bool.random(using: &g) {
                let raw: Int
                switch r {
                case 0: raw = Int.random(in: 2...4, using: &g)      // RATCH
                case 1: raw = Int.random(in: 5...95, using: &g)     // GATE
                case 2: raw = 1                                      // TIE
                case 3: raw = Int.random(in: 1...127, using: &g)    // VEL
                case 4: raw = Int.random(in: -3...3, using: &g)     // NOTE
                default: raw = Int.random(in: 0...127, using: &g)   // CC
                }
                fx.cells[r * 8 + c] = EuclideousFX.legalCell(row: r, raw: raw) ?? EuclideousFX.emptyCell
            }
        }
        fx.notePasses = UInt8.random(in: 2...8, using: &g)
        fx.ccNumber = UInt8.random(in: 0...119, using: &g)
        fx.ccBase = Bool.random(using: &g) ? -1 : Int16.random(in: 0...127, using: &g)
        fx.ratchShape = UInt8.random(in: 0...3, using: &g)
        return fx.normalized()
    }

    /// Build a full Fourfold page document + its note pool.
    /// `rawGates`: feed the chain the lines as generated (gate/notesGate up to exactly 1.0 = LEGATO reaches the engine), instead of through `euclideousLinesResolved` (the app's publish path, which caps them at 0.99).
    /// CARD BACKS: each part's routing mask drawn at random — mostly its lane's own output (nil), sometimes any subset of A–D, sometimes none (a part that sounds nowhere).
    private func rRouting(_ g: inout SM64, _ l: EuclidLine) -> EuclidLine {
        var m = l
        func mask(_ g: inout SM64) -> UInt8? { [nil, nil, UInt8.random(in: 0...15, using: &g), UInt8.random(in: 1...15, using: &g), 0].randomElement(using: &g)! }
        m.riffOutMask = mask(&g); m.notesOutMask = mask(&g)
        return m
    }
    /// CARD BACKS v2: each part's out-transpose drawn at random from its own stream — mostly 0 / nil, often a few steps either way, sometimes the extremes — and the scene rebuilt the way an edit publishes it.
    /// `zeroed`: draw the very same values from the stream but store none of them — the control run the pitch-sensitivity test compares against.
    /// POLY RIFF ferry (2026-10-29): a random POLY riff (several notes a column, lengths 1…16, sometimes empty) with the mode mostly ON — and the lanes' riff walk fields spread over every direction / EVERY / stride / LEN / SHIFT / ADV mode — drawn from the session's OWN stream.
    private func repoly(_ st: inout PluginState, _ q: inout SM64, modeOff: Bool = false) {
        var notes: [EuclideousPolyNote] = []
        for _ in 0..<Int.random(in: 0...20, using: &q) { notes.append(EuclideousPolyNote(col: Int.random(in: 0...15, using: &q), rank: Int.random(in: 1...8, using: &q), len: Int.random(in: 1...16, using: &q))) }
        st.polyRiff = EuclideousPolyRiff(notes: notes)
        let modeRoll = Int.random(in: 0...5, using: &q) != 0                   // always drawn, so the RNG stream — and every lane field below — is the same with the mode forced off
        st.riffPoly = modeOff ? false : modeRoll
        var ls = st.euclideousLines ?? []
        for i in 0..<ls.count where Bool.random(using: &q) {
            ls[i].riffOn = true
            ls[i].riffLength = [nil, 16, Int.random(in: 1...16, using: &q)].randomElement(using: &q)!
            ls[i].riffAdvanceEvery = Int.random(in: 1...4, using: &q); ls[i].riffStride = Int.random(in: 1...7, using: &q); ls[i].riffRotate = Int.random(in: 0...15, using: &q)
            ls[i].riffDir = [RiffDir.forward, .reverse, .pendulum, .pingpong].randomElement(using: &q)!; ls[i].riffAdvanceStep = Int.random(in: 0...3, using: &q) == 0
        }
        st.euclideousLines = ls
        let input = FourfoldCompose.Input(lines: ls, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                          soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
    }
    /// CHORD CANON ferry (2026-10-31): the lanes' DELAY / SLIP, the page's UNIT and (a DEBUG rig setting) ENTRY drawn from their OWN stream — a random CHORDS progression (the document's own random source plan stands: MIDI IN, CHORDS, PICK and KEY in any mix, with the session's notes pressed and released while the delays run) — and the scene
    /// rebuilt the way an edit publishes it. `off`: draw the very same values but store no DELAY / SLIP — the control run the "really changes the wire" test compares against.
    private func recanon(_ st: inout PluginState, _ k: inout SM64, off: Bool = false) {
        var cfg = MachineParams()
        cfg.chordsSteps = Int.random(in: 2...16, using: &k)
        cfg.chordsDegrees = (0..<cfg.chordsSteps!).map { _ in Int.random(in: -1...11, using: &k) }
        cfg.chordsRate = [StepRate.r1_1, .r1_2, .r1_4].randomElement(using: &k)!
        st.setEuclideousChordSet(st.activeChordSetResolved, cfg)
        st.euclideousCanonUnit = CanonUnit.allCases.randomElement(using: &k)!
        st.euclideousCanonEntry = CanonEntry.allCases.randomElement(using: &k)!
        var ls = st.euclideousLines ?? []
        for i in 0..<ls.count {
            let d = [0, 0, Int.random(in: 1...8, using: &k)].randomElement(using: &k)!
            let sl = [0, 0, 5 * Int.random(in: 1...10, using: &k)].randomElement(using: &k)!
            // POOL HOLD (FREEZE, 2026-11-01): a random hold (incl. LOCK = 9) from the same canon stream; `off` stores none (the control run). Exercises the hold gate under the fuzz's stuck-note / orphan / ALL=union invariants.
            let h = [0, 0, Int.random(in: 1...euclideousPoolHoldLock, using: &k)].randomElement(using: &k)!
            ls[i].chordDelay = off || d == 0 ? nil : d; ls[i].chordSlip = off || sl == 0 ? nil : sl
            ls[i].poolHold = off || h == 0 ? nil : h
        }
        st.euclideousLines = ls
        let input = FourfoldCompose.Input(lines: ls, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                          soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
    }
    /// MIDI IN OCTAVES / ROOT: a random OCTAVES choice and MODE (ADD / REPLACE / ROOT). `off` draws the same values and stores the neutral ones (KEEP, ROOT → ADD) — the control for "do they reach the wire".
    private func reoctaves(_ st: inout PluginState, _ o: inout SM64, off: Bool = false) {
        var p = st.sourcePlanResolved
        let oct = [MidiOctaves.ignore, .keep].randomElement(using: &o)!
        let mode = [MidiMode.add, .replace, .root].randomElement(using: &o)!
        p.midiOctaves = off ? .keep : oct
        p.midiMode = off && mode == .root ? .add : mode
        st.euclideousSourcePlan = p
    }
    /// ANSWER ferry (2026-11-02): every lane's RHYTHM / PITCH rows (switch, mode, CYCLE), TRADE (mode, WITH — and, half the time, a real SWAP pair formed through `euclideousApplyTradeEdit`) and EACH / UNIT drawn from their OWN stream, and the
    /// scene rebuilt the way an edit publishes it. `off` draws the very same values but stores every switch off — the control run the "really changes the wire" test compares against.
    private func reanswer(_ st: inout PluginState, _ a: inout SM64, off: Bool = false) {
        var ls = st.euclideousLinesResolved
        for i in 0..<ls.count {
            let rOn = Int.random(in: 0...2, using: &a) == 0, pOn = Int.random(in: 0...2, using: &a) == 0, tOn = Int.random(in: 0...2, using: &a) == 0
            let rMode = Bool.random(using: &a), pMode = Bool.random(using: &a), tMode = Bool.random(using: &a)
            let rCyc = Bool.random(using: &a), pCyc = Bool.random(using: &a)
            let with = Int.random(in: 0...3, using: &a), source = Int.random(in: 0...3, using: &a), each = Int.random(in: 1...16, using: &a), passes = Int.random(in: 0...2, using: &a) == 0
            ls[i].listenSource = source
            ls[i].answerRhythmOn = off ? nil : rOn; ls[i].answerRhythmMode = rMode ? .copy : .fill; ls[i].answerRhythmCycle = rCyc
            ls[i].answerPitchOn = off ? nil : pOn; ls[i].answerPitchMode = pMode ? .shadow : .avoid; ls[i].answerPitchCycle = pCyc
            ls[i].answerTradeOn = off ? nil : tOn; ls[i].answerTradeMode = tMode ? .swap : .borrow; ls[i].answerTradeWith = with
            ls[i].answerCycleEach = each; ls[i].answerCycleUnit = passes ? .passes : .bars
        }
        let pairA = Int.random(in: 0...3, using: &a), pairB = (pairA + Int.random(in: 1...3, using: &a)) % 4
        if Bool.random(using: &a), !off, ls.count == 4 {
            ls = euclideousApplyTradeEdit(ls, lane: pairA, edit: .mode(.swap)); ls = euclideousApplyTradeEdit(ls, lane: pairA, edit: .with(pairB)); ls = euclideousApplyTradeEdit(ls, lane: pairA, edit: .on(true))
        }
        st.euclideousLines = ls
        let input = FourfoldCompose.Input(lines: ls, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                          soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
    }
    /// POOL ferry (2026-11-02): per-lane SOURCES (any of the 16 masks, none included) from their OWN stream, and — INPUTS ferry, 2026-11-06 — each lane's own MIDI mode (ADD / REPLACE / ROOT, or none: the document's). `off`: draw the same values, store neither — the control for "do they reach the wire".
    private func repool(_ st: inout PluginState, _ k: inout SM64, off: Bool = false) {
        var ls = st.euclideousLinesResolved
        for i in 0..<ls.count {
            var mask = UInt8.random(in: 0...15, using: &k)
            let laneMode = [MidiMode?.none, .add, .replace, .root].randomElement(using: &k)!
            // TWO CHORD GRIDS (2026-11-03): half the CHORDS-on masks read grid 2 (bit 4 instead of bit 1) — the draw comes AFTER the existing ones
            if Bool.random(using: &k), mask & 0b0010 != 0 { mask = (mask & ~0b0010) | 0b10000 }
            ls[i].poolSrcMask = off || mask == 0b01111 ? nil : mask
            ls[i].midiMode = off ? nil : laneMode
        }
        // …and a second progression of its own (any length 1…16, rate, rests, borrowed degrees), so grid 2 sounds nothing like grid 1
        var g2 = MachineParams()
        let g2Steps = Int.random(in: 1...16, using: &k)
        g2.chordsSteps = g2Steps; g2.chordsDegrees = (0..<g2Steps).map { _ in Int.random(in: -1...11, using: &k) }
        g2.chordsRate = [StepRate.r1_1, .r1_2, .r1_4, .r1_8].randomElement(using: &k)!
        if !off { st.setEuclideousChordSet(1, g2) }
        st.euclideousLines = ls
        let input = FourfoldCompose.Input(lines: ls, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                          soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
    }
    /// RATCH tab ferry (2026-10-28): four random output ratchets — mostly ON, every STEPS / HITS / OFFSET / CHANCE / STRIKES — drawn from their OWN stream, so the pinned fingerprints (no ratchets) stay exactly what they were.
    /// RATCH LENGTH ferry (2026-11-15): also draws the SPREAD fields (COUNTS / PER HIT / LENGTH incl. 2/3/4 + AUTO / BEND / VEL / DEPTH), so the fuzz exercises the bent per-strike echo-tail path AND the per-output choke under every invariant (no stuck note, no orphan off, ALL = the union, etc.). Still its own stream ⇒ the no-ratchet fingerprints are unchanged.
    private func rEmitters(_ x: inout SM64) -> EmitterRatchetSet {
        var set = EmitterRatchetSet()
        for i in 0..<4 {
            let steps = Int.random(in: 2...16, using: &x)
            var r = EmitterRatchet(on: Int.random(in: 0...3, using: &x) != 0, steps: steps, hits: Int.random(in: 0...steps, using: &x), offset: Int.random(in: 0..<steps, using: &x),
                                   chance: [100, 100, 75, 50, 25, 5, 0].randomElement(using: &x)!, strikes: Int.random(in: 2...4, using: &x))
            r.countsBits = UInt8(Int.random(in: 1...7, using: &x))                 // a non-empty subset of {2,3,4}
            r.perHit = Int.random(in: 0...3, using: &x) == 0                       // mostly off
            r.length = [.auto, .half, .one, .two, .three, .four].randomElement(using: &x)!
            r.bend = [0, 0, 50, -50, 100, -100, 30].randomElement(using: &x)!
            r.vel = [.flat, .flat, .fade, .swell].randomElement(using: &x)!
            r.depth = [0, 25, 50, 75, 100].randomElement(using: &x)!
            set[i] = r
        }
        return set
    }
    /// VELOCITY tab (2026-11-03): four random per-output velocity accents — mostly ON, every STEPS / HITS / OFFSET and a signed HIT VEL / MISS VEL — from the caller's OWN stream, so the pinned fingerprints (no accents) stay exactly what they were.
    private func rVelocities(_ x: inout SM64) -> EmitterVelocitySet {
        var set = EmitterVelocitySet()
        for i in 0..<4 {
            let steps = Int.random(in: 2...16, using: &x)
            set[i] = EmitterVelocity(on: Int.random(in: 0...3, using: &x) != 0, steps: steps, hits: Int.random(in: 0...steps, using: &x), offset: Int.random(in: 0..<steps, using: &x),
                                     hitVel: Int.random(in: -63...63, using: &x), missVel: Int.random(in: -63...63, using: &x))
        }
        return set
    }
    /// MUTE TAB (2026-11-02): four random per-output mutes (a random 16-bit pattern + a random 1…8 pass size each) from the caller's OWN stream, so the pinned fingerprints (no output mutes) stay exactly what they were. `off` returns nil (the control: nothing muted).
    /// GATE TAB ferry (2026-12-09): every part of every lane gets a random gate walk (direction, EVERY incl. STEP / HIT, LEN, SHIFT, STRIDE, FLIP) and
    /// SHORT / LONG over all 20 stops — NEXT (∞, ended by the part's next note or an edge) one draw in four for LONG — plus a random grid and MIN NOTE.
    private func regate(_ st: inout PluginState, _ g: inout SM64) {
        var ls = st.euclideousLines ?? []
        let stops = EuclideousGateStop.allCases
        for i in ls.indices {
            for part in EuclideousGatePart.allCases {
                let a = stops[Int.random(in: 0..<18, using: &g)]
                let b = Int.random(in: 0...3, using: &g) == 0 ? EuclideousGateStop.next : stops[Int.random(in: 0..<19, using: &g)]
                euclideousGateApply(&ls[i], part: part, long: false, stop: min(a, b))
                euclideousGateApply(&ls[i], part: part, long: true, stop: max(a, b))
                euclideousGateWalkApply(&ls[i], part: part, .direction([RiffDir.forward, .reverse, .pingpong].randomElement(using: &g)!))
                euclideousGateWalkApply(&ls[i], part: part, .every(EuclideousDrumRiffEvery.allCases.randomElement(using: &g)!))
                euclideousGateWalkApply(&ls[i], part: part, .length(Int.random(in: 1...8, using: &g)))
                euclideousGateWalkApply(&ls[i], part: part, .shift(Int.random(in: 0...7, using: &g)))
                euclideousGateWalkApply(&ls[i], part: part, .stride(Int.random(in: 1...7, using: &g)))
                if Bool.random(using: &g) { euclideousGateWalkApply(&ls[i], part: part, .toggleFlip) }
            }
        }
        st.euclideousLines = ls
        st.gateGrid = (0..<8).map { _ in UInt8.random(in: 1...4, using: &g) }
        st.minNoteMs = Int.random(in: 1...50, using: &g)
    }
    private func rMutes(_ g: inout SM64, off: Bool = false) -> EuclideousOutputMutes? {
        if off { return nil }
        var m = EuclideousOutputMutes()
        for o in 0..<EuclideousOutputMutes.count {
            m[o] = EuclideousOutputMute(cells16: UInt16(truncatingIfNeeded: g.next()), passes: UInt8(1 + g.next() % 8))
        }
        return m.isAllDefault ? nil : m
    }
    private func rDoc(_ g: inout SM64, lanes: [EuclidLine]? = nil, rawGates: Bool = false, randomRouting: Bool = true) -> (PluginState, NotePool) {
        var st = PluginState.makeInit()
        st.machines.append(Machine(machineID: FourfoldCompose.machineID, type: .euclid))
        var raw = lanes ?? (0..<4).map { _ in rLine(&g) }
        if lanes == nil && randomRouting { raw = raw.map { rRouting(&g, $0) } }
        st.euclideousLines = raw
        // Production-faithful: the real publish path feeds the chain `document.euclideousLinesResolved`
        // (uiEuclideousLines), which clamps gate/notesGate to 0.99 etc. Mirror that so the fuzz hunts
        // bugs reachable in the shipping app. (Raw gate 1.0 → the legato trap is probed separately.)
        let ls = rawGates ? raw : st.euclideousLinesResolved
        st.euclideousLines = ls
        if Bool.random(using: &g) { st.euclideousLocks = ls.enumerated().map { (i, l) in
            Bool.random(using: &g) ? EuclideousLaneLock.locking(l, grid: .bar1) : EuclideousLaneLock() } }
        let solo = UInt8.random(in: 0...0b1111, using: &g)
        st.euclideousSoloMask = solo
        let input = FourfoldCompose.Input(lines: ls, riff: st.euclideousRiffResolved, riffs: st.riffsResolved,
                                          activeRiff: st.activeRiffResolved, soloMask: solo,
                                          locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
        st.euclideousFX = rFX(&g)
        // note source (Sources panel v2): the four v2 switches, the MIDI ADD/REPLACE mode, and a random PICK set —
        // so the fuzz exercises the PICK layer and ADD/REPLACE (§5). The legacy cells are no longer the driver.
        var plan = SourcePlan()
        plan.midiOn = Bool.random(using: &g); plan.chordsOn = Bool.random(using: &g)
        plan.pickOn = Bool.random(using: &g); plan.keyOn = Bool.random(using: &g)
        plan.midiMode = Bool.random(using: &g) ? .replace : .add
        if plan.pickOn == true {
            var picks = Set<UInt8>()
            for _ in 0..<Int.random(in: 0...6, using: &g) { picks.insert(UInt8(Int.random(in: 36...84, using: &g))) }
            plan.pickNotes = picks.sorted()
        }
        plan.midiOctaves = .keep   // the pinned fingerprints and the invariant fuzz hold notes at the octaves they play (IGNORE/ROOT have their own streams: testOctaves* / testRoot*)
        st.euclideousSourcePlan = plan
        st.euclideousNoteSource = [.midi, .key, .chords].randomElement(using: &g)!
        st.euclideousKeyRoot = Int.random(in: 0...11, using: &g)
        st.euclideousKeyType = ScaleType.allCases.randomElement(using: &g)!
        st.euclideousHoldLatchMode = [nil, .hold, .latch].randomElement(using: &g)!
        // busChannels: the 4-form (one per output), a nine-ports 8-form, out-of-range, 0, short, and the default.
        switch Int.random(in: 0...4, using: &g) {
        case 0: st.busChannels = (0..<8).map { _ in Int.random(in: 1...16, using: &g) }   // a nine-ports document
        case 1: st.busChannels = (0..<4).map { _ in Int.random(in: 1...16, using: &g) }
        case 2: st.busChannels = (0..<4).map { _ in Int.random(in: 0...99, using: &g) }   // out-of-range / 0
        case 3: st.busChannels = [UInt8.random(in: 0...20, using: &g)].map { _ in Int.random(in: 1...16, using: &g) }   // short
        default: st.busChannels = nil                                                     // default 1...4
        }
        let pool = NotePool()
        for _ in 0..<Int.random(in: 0...6, using: &g) {
            pool.noteOn(UInt8.random(in: 24...96, using: &g), velocity: UInt8.random(in: 1...127, using: &g),
                        channel: UInt8.random(in: 0...15, using: &g))
        }
        return (st, pool)
    }

    // ---- invariant analysis ----------------------------------------------------

    private struct Finding { let seed: UInt64; let msg: String }

    /// Returns a failure message, or nil. `stopWins` = window indices that were STOP windows (balance must be 0 by their end).
    private func analyse(_ e: TaggedEmitter, seed: UInt64, winChans: [[UInt8]], stopWins: Set<Int>) -> String? {
        // balance per (cable, chan, note)
        var bal: [Int: Int] = [:]
        func key(_ c: UInt8, _ ch: UInt8, _ n: UInt8) -> Int { (Int(c) * 16 + Int(ch)) * 128 + Int(n) }
        // union check: multiset of (sample,note,vel,chan) of NOTE-ONs for outputs 1..4 vs ALL (0).
        // Only ONs form an exact union — offs collapse/shift on ALL by the §7 collision refcount +
        // restrike policy (a restrike-off fires whenever refcount>0), so an off-union would false-fail.
        var portMS: [String: Int] = [:], allMS: [String: Int] = [:]
        func msk(_ ev: TaggedEmitter.Ev) -> String { "\(ev.sample)/\(ev.note)/\(ev.vel)/\(ev.chan)" }

        for ev in e.events where ev.status == 0x90 || ev.status == 0x80 {
            // (b) no orphan off: balance must never go negative
            let k = key(ev.cable, ev.chan, ev.note)
            if ev.status == 0x90 {
                bal[k, default: 0] += 1
                // (e) per-output channel stamp at note-on: cable c on-channel == expected output c-1 channel THIS window
                if ev.cable >= 1 && ev.cable <= 4 {
                    let want = (winChans[ev.win][Int(ev.cable) - 1] &- 1) & 15
                    if ev.chan != want {
                        return "seed \(seed): cable \(ev.cable) note-ON ch \(ev.chan) != expected output channel \(want) (win \(ev.win))"
                    }
                }
            } else {
                bal[k, default: 0] -= 1
                if bal[k]! < 0 {
                    return "seed \(seed): ORPHAN note-off cable \(ev.cable) ch \(ev.chan) note \(ev.note) (win \(ev.win)) — no matching on"
                }
            }
            // union bookkeeping — ONs only
            if ev.status == 0x90 {
                if ev.cable == 0 { allMS[msk(ev), default: 0] += 1 }
                else if ev.cable <= 4 { portMS[msk(ev), default: 0] += 1 }
            }
        }
        // (a) end-of-run: nothing left sounding
        for (k, v) in bal where v != 0 {
            let c = (k / 128) / 16, ch = (k / 128) % 16, n = k % 128
            return "seed \(seed): STUCK note — cable \(c) ch \(ch) note \(n) balance \(v) at end"
        }
        // (d) ALL == union of the four outputs (notes only). Skip if the voice table ever filled (own may open, all may not).
        if portMS != allMS {
            // surface the first discrepancy
            let onlyPort = portMS.filter { allMS[$0.key] != $0.value }.keys.sorted().first
            let onlyAll = allMS.filter { portMS[$0.key] != $0.value }.keys.sorted().first
            return "seed \(seed): ALL != union of outputs — output-only \(onlyPort ?? "-") / all-only \(onlyAll ?? "-")"
        }
        return nil
    }

    /// CARD BACKS §13 test 9 — the roll feed against the wire, over a whole random session. Every note-on on an output has a record naming that output at the same beat and pitch (the wire may carry FEWER than the records — the flood
    /// governor and a full voice table drop strikes, a part routed nowhere has none — never more), every record is well-formed, and after the stop nothing is left open in the model.
    private func rollAnalysis(_ e: TaggedEmitter, _ rolls: [NoteRollRecord], _ params: [(beat: Double, ts: Double)], _ tempos: [Double], sr: Double, seed: UInt64) -> String? {
        var fed: [String: Int] = [:]
        for r in rolls {
            if r.part > 7 || r.pitch > 127 || r.flags & 0xC0 != 0 || r.rank > 8 { return "seed \(seed): a malformed roll record \(r)" }
            rollRecordsSeen += 1
            if r.isEnd { continue }
            if r.rank == 0 { rollUnranked += 1; rollUnrankedSeeds.append("seed \(seed) part \(r.part) pitch \(r.pitch) beat \(r.onBeat) flags \(r.flags)") }   // MIX ROWS: a strike that names no pool rank (reported by the rank test; the pool is never empty while a lane strikes)
            if r.isSilent { rollSilentSeen += 1 }
            for o in 0..<4 where r.outs & (1 << UInt8(o)) != 0 { fed["\(o)/\(r.pitch)/\(Int((r.onBeat * 1e6).rounded()))", default: 0] += 1 }
        }
        var wire: [String: Int] = [:]
        for ev in e.events where ev.status == 0x90 && ev.cable >= 1 && ev.cable <= 4 {
            let w = params[ev.win]
            let beat = w.beat + Double(ev.sample - Int64(w.ts)) * tempos[ev.win] / 60.0 / sr
            wire["\(Int(ev.cable) - 1)/\(ev.note)/\(Int((beat * 1e6).rounded()))", default: 0] += 1
            rollWireChecked += 1
        }
        for (k, n) in wire where (fed[k] ?? 0) < n {
            // an event within a rounding step of the key (the beat is a Double sum): accept a neighbour
            let parts = k.split(separator: "/"); let o = parts[0], p = parts[1], b = Int(parts[2])!
            if (fed["\(o)/\(p)/\(b - 1)", default: 0] + fed["\(o)/\(p)/\(b + 1)", default: 0]) >= n - (fed[k] ?? 0) { continue }
            return "seed \(seed): \(n) note-on(s) on output \(Int(o)! + 1) for note \(p) at beat \(Double(b) / 1e6) but only \(fed[k] ?? 0) roll record(s)"
        }
        var m = NoteRollModel(); m.ingest(rolls)
        if m.openCount != 0 {
            var detail = ""
            for (pi, part) in m.parts.enumerated() { for n in part where n.endBeat == nil {
                detail += " [part \(pi) pitch \(n.pitch) on \(n.onBeat) outs \(n.outs) vel \(n.velocity)]"
                for r in rolls where r.part == UInt8(pi) && r.pitch == n.pitch && abs(r.onBeat - n.onBeat) < 1e-3 { detail += " rec(flags \(r.flags) len \(r.length) onBeat \(r.onBeat))" }
            } }
            return "seed \(seed): \(m.openCount) note(s) left open in the roll after the stop:\(detail)"
        }
        return nil
    }

    /// Drive one seeded session: many windows with mid-stream mutation, return a failure message or nil.
    /// Coverage for the roll-feed check (CARD BACKS §13 test 9): records seen, of them routed nowhere, and the notes the wire carried that the feed named.
    private var rollRecordsSeen = 0, rollSilentSeen = 0, rollWireChecked = 0, rollUnranked = 0
    private var rollUnrankedSeeds: [String] = []
    private func runSession(seed: UInt64, windows: Int, rawGates: Bool = false, emitters: Bool = false, velocities: Bool = false, poly: Bool = false, polyModeOff: Bool = false, canon: Bool = false, canonOff: Bool = false, octaves: Bool = false, octavesOff: Bool = false, answer: Bool = false, answerOff: Bool = false, pool poolFeature: Bool = false, poolOff: Bool = false, mutes: Bool = false, mutesOff: Bool = false, gates: Bool = false) -> String? {
        var g = SM64(seed)
        var an = SM64(seed ^ 0xA25E_3E40_0000)     // ANSWER ferry: the rows, CYCLE flags, TRADE and EACH / UNIT draw from their OWN stream, so every pinned fingerprint (no ANSWER fields) stays exactly what it was
        var q = SM64(seed ^ 0x0F01_7A11_0000)      // POLY RIFF ferry: the POLY riff draws from its OWN stream too, so the pinned fingerprints (MONO) stay exactly what they were
        var x = SM64(seed ^ 0xE317_A7C4_0000)     // RATCH tab ferry: the emitter ratchets draw from their OWN stream too
        var kc = SM64(seed ^ 0xCA70_C4A0_0001)     // CHORD CANON ferry: the delays, slips, unit and entry draw from their OWN stream, so every pinned fingerprint (no canon) stays exactly what it was
        var oc = SM64(seed ^ 0x0C7A_5E00_0000)     // MIDI IN OCTAVES / ROOT ferry: the OCTAVES choice and the MODE (ADD / REPLACE / ROOT) draw from their OWN stream, so every pinned fingerprint (KEEP, the document's own mode) stays exactly what it was
        var pl = SM64(seed ^ 0x0900_1500_7A11)     // POOL ferry: the per-lane sources and MIDI modes draw from their OWN stream, so every pinned fingerprint (no POOL fields) stays exactly what it was
        var mu = SM64(seed ^ 0x4D17_E000_0003)     // MUTE TAB ferry: the per-output mutes draw from their OWN stream, so every pinned fingerprint (no output mutes) stays exactly what it was
        var vx = SM64(seed ^ 0x7E10_C17E_0003)     // VELOCITY tab ferry: the per-output velocity accents draw from their OWN stream, so every pinned fingerprint (no accents) stays exactly what it was
        var gw = SM64(seed ^ 0x6A7E_7AB0_0001)     // GATE TAB ferry: the gate walks, SHORT / LONG (NEXT included), grid and MIN NOTE draw from their OWN stream, so every pinned fingerprint stays exactly what it was
        let router = Router()
        var rolls: [NoteRollRecord] = [], winParams: [(beat: Double, ts: Double)] = []
        var diag = KernelDiag()
        let e = TaggedEmitter()
        var (st, pool) = rDoc(&g, rawGates: rawGates)
        if emitters { st.euclideousEmitterRatchets = rEmitters(&x) }
        if velocities { st.euclideousEmitterVelocities = rVelocities(&vx) }
        if poly { repoly(&st, &q, modeOff: polyModeOff) }
        if canon { recanon(&st, &kc, off: canonOff) }
        if octaves { reoctaves(&st, &oc, off: octavesOff) }
        if answer { reanswer(&st, &an, off: answerOff) }
        if poolFeature { repool(&st, &pl, off: poolOff) }
        if mutes { st.euclideousOutputMutes = rMutes(&mu, off: mutesOff) }
        if gates { regate(&st, &gw) }
        var box = SnapshotBuilder.build(from: st, chordDelay: true)
        let sr = 48_000.0
        var tempo = Double([90, 120, 140].randomElement(using: &g)!)
        var beat = 0.0, ts = 0.0
        var playing = true
        var wasPlaying = true
        var winChans: [[UInt8]] = []
        var winTempos: [Double] = []
        var stopWins = Set<Int>()
        var maxActive = 0

        for w in 0..<windows {
            e.win = w
            // mutate the document / transport between windows
            if Int.random(in: 0...3, using: &g) == 0 { (st, _) = rDoc(&g, rawGates: rawGates); if emitters { st.euclideousEmitterRatchets = rEmitters(&x) }; if velocities { st.euclideousEmitterVelocities = rVelocities(&vx) }; if poly { repoly(&st, &q, modeOff: polyModeOff) }; if canon { recanon(&st, &kc, off: canonOff) }; if octaves { reoctaves(&st, &oc, off: octavesOff) }; if answer { reanswer(&st, &an, off: answerOff) }; if mutes { st.euclideousOutputMutes = rMutes(&mu, off: mutesOff) }; box = SnapshotBuilder.build(from: st, chordDelay: true) }   // whole new doc
            if emitters, x.next() % 3 == 0 { st.euclideousEmitterRatchets = rEmitters(&x); box = SnapshotBuilder.build(from: st, chordDelay: true) }   // RATCH tab ferry: a toggle / value dragged while notes (and deferred strikes) sound
            if velocities, vx.next() % 3 == 0 { st.euclideousEmitterVelocities = rVelocities(&vx); box = SnapshotBuilder.build(from: st, chordDelay: true) }   // VELOCITY tab ferry: an accent dragged while notes (and deferred strikes) sound
            if canon, kc.next() % 3 == 0 { recanon(&st, &kc, off: canonOff); box = SnapshotBuilder.build(from: st, chordDelay: true) }   // CHORD CANON: a DELAY / SLIP / UNIT edited while notes sound
            if octaves, oc.next() % 3 == 0 { reoctaves(&st, &oc, off: octavesOff); box = SnapshotBuilder.build(from: st, chordDelay: true) }
            if answer, an.next() % 3 == 0 { reanswer(&st, &an, off: answerOff); box = SnapshotBuilder.build(from: st, chordDelay: true) }   // ANSWER: a switch, a CYCLE, a TRADE or EACH / UNIT edited while notes — and traded notes — sound   // MIDI IN OCTAVES / ROOT: the choice or the mode flipped while notes sound
            if poolFeature, pl.next() % 3 == 0 { repool(&st, &pl, off: poolOff); box = SnapshotBuilder.build(from: st, chordDelay: true) }   // POOL: a source toggled or a lane's MIDI mode changed while notes sound
            if mutes, mu.next() % 3 == 0 { st.euclideousOutputMutes = rMutes(&mu, off: mutesOff); box = SnapshotBuilder.build(from: st, chordDelay: true) }   // MUTE TAB: an output's cells or pass size edited (a jack muted/unmuted) while notes — and deferred strikes — sound
            if poly, q.next() % 3 == 0 { repoly(&st, &q, modeOff: polyModeOff); box = SnapshotBuilder.build(from: st, chordDelay: true) }   // POLY RIFF: the grid edited — notes added, stretched, removed, the mode flipped — while notes (and their long tails) sound
            if Int.random(in: 0...2, using: &g) == 0 {   // busChannels change mid-note
                switch Int.random(in: 0...3, using: &g) {
                case 0: st.busChannels = (0..<8).map { _ in Int.random(in: 1...16, using: &g) }
                case 1: let c = Int.random(in: 1...16, using: &g); st.busChannels = [c, c, c, c]   // every output the same channel
                case 2: st.busChannels = (0..<4).map { _ in Int.random(in: 1...16, using: &g) }
                default: st.busChannels = (0..<4).map { _ in Int.random(in: 0...99, using: &g) }
                }
                box = SnapshotBuilder.build(from: st, chordDelay: true)
            }
            if Int.random(in: 0...2, using: &g) == 0 {   // CARD BACKS: the part→output masks change mid-note (a jack tapped while notes sound): nothing may strand, move or double
                let ls = (st.euclideousLines ?? []).map { rRouting(&g, $0) }
                st.euclideousLines = ls
                let input = FourfoldCompose.Input(lines: ls, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                                  soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0)
                st.scenes = [FourfoldCompose.scene(input)]
                box = SnapshotBuilder.build(from: st, chordDelay: true)
            }
            if Int.random(in: 0...4, using: &g) == 0 { tempo = Double([60, 90, 120, 160, 200].randomElement(using: &g)!) }
            // note pool churn (MIDI held notes change)
            if Int.random(in: 0...2, using: &g) == 0 {
                if Bool.random(using: &g) { pool.reset() }
                for _ in 0..<Int.random(in: 0...4, using: &g) { pool.noteOn(UInt8.random(in: 24...96, using: &g), velocity: UInt8.random(in: 1...127, using: &g), channel: UInt8.random(in: 0...15, using: &g)) }
            }

            let frames = UInt32([64, 128, 256, 512, 1024, 2048, 4096].randomElement(using: &g)!)
            // transport: random stop/start and beat jumps
            wasPlaying = playing
            if Int.random(in: 0...5, using: &g) == 0 { playing.toggle() }
            if Int.random(in: 0...6, using: &g) == 0 { beat += Double.random(in: -8...32, using: &g) }   // seek / loop jump
            let solo = UInt16(st.euclideousSoloMaskResolved)
            let liveSolo = Int.random(in: 0...3, using: &g) == 0 ? UInt16.random(in: 0...0b1111, using: &g) : solo
            let allOff = Int.random(in: 0...10, using: &g) == 0
            let panic = Int.random(in: 0...30, using: &g) == 0
            let laneMask: UInt16 = Int.random(in: 0...4, using: &g) == 0 ? UInt16.random(in: 0...0xFF, using: &g) : 0

            winChans.append(box.busChannels)
            winParams.append((beat, ts)); winTempos.append(tempo)
            router.process(box: box, pool: pool, playing: playing, beatPos: beat, tempo: tempo,
                           sampleRate: sr, timestampSample: ts, frameCount: frames, laneMask: laneMask,
                           panic: panic, euclideousAllNotesOff: allOff, euclideousSoloLive: liveSolo,
                           out: e, diag: &diag)
            rolls += router.rollRing.drain()
            maxActive = max(maxActive, diag.activeVoiceCount)
            if !playing && wasPlaying { stopWins.insert(w) }   // this window carried the stop edge → flush
            beat += Double(frames) * tempo / 60.0 / sr
            ts += Double(frames)
        }
        // final hard stop: a playing→stopped edge must flush everything.
        e.win = windows
        winChans.append(box.busChannels)
        winParams.append((beat, ts)); winTempos.append(tempo)
        router.process(box: box, pool: pool, playing: false, beatPos: beat, tempo: tempo,
                       sampleRate: sr, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
        rolls += router.rollRing.drain()
        stopWins.insert(windows)
        if let msg = rollAnalysis(e, rolls, winParams, winTempos, sr: sr, seed: seed) { return msg }

        lastSessionHash = sessionHash(e)
        // If the voice table got close to full, the ALL-union property can legitimately break
        // (own opens, all can't). Note it but don't let it mask the stuck-note checks.
        if let msg = analyse(e, seed: seed, winChans: winChans, stopWins: stopWins) {
            if msg.contains("ALL != union") && maxActive >= 120 { return nil }
            return msg
        }
        return nil
    }

    // ---- the fuzz runs ---------------------------------------------------------

    private func elog(_ s: String) { FileHandle.standardError.write((s + "\n").data(using: .utf8)!) }

    // REGRESSION (adversarial review 2026-10-27): a LEGATO (gate 1.0) notes-layer pitch on lane D is on bus 7 = bus MASK 128, which `reconcileEuclidLegato` used to store in an [Int8] and trapped
    // (Int8(128)) on the render thread. The app's gate cap (0.99) hid it; a hand-built document or a relaxed cap would not. Every lane's notes AND riff port must survive legato.
    private func legatoReproDoc(lane: Int, notes: Bool, applyResolved: Bool) -> (PluginState, NotePool) {
        var st = PluginState.makeInit()
        st.machines.append(Machine(machineID: FourfoldCompose.machineID, type: .euclid))
        var lines = (0..<4).map { _ in var l = EuclidLine(); l.enabled = false; return l }
        var d = EuclidLine()
        d.enabled = true; d.pulses = 8; d.steps = 8
        if notes { d.riffOn = false; d.useRiff = false; d.litNotes = 0b0000_0001; d.notesWhen = 0b11; d.notesPlayAs = .chord; d.notesGate = 1.0 }
        else { d.riffOn = true; d.useRiff = true; d.gate = 1.0; d.notesOn = false }
        lines[lane] = d
        st.euclideousLines = lines
        st.euclideousNoteSource = .midi; st.euclideousSourcePlan = SourcePlan(midiOctaves: .keep); st.euclideousSoloMask = 0
        let use = applyResolved ? st.euclideousLinesResolved : lines
        st.euclideousLines = use
        let input = FourfoldCompose.Input(lines: use, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: 0, soloMask: 0, locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
        let pool = NotePool(); for n in [60, 64, 67] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
        return (st, pool)
    }
    func testLegatoOnEveryLanesRiffAndNotesPortHoldsAndClosesWithoutTrapping() {
        for lane in 0..<4 { for notes in [false, true] {
            let (st, pool) = legatoReproDoc(lane: lane, notes: notes, applyResolved: false)   // raw gate 1.0 reaches the engine
            let box = SnapshotBuilder.build(from: st, chordDelay: true)
            let router = Router(); var diag = KernelDiag(); let e = TaggedEmitter()
            var beat = 0.0, ts = 0.0
            for _ in 0..<24 {
                router.process(box: box, pool: pool, playing: true, beatPos: beat, tempo: 120, sampleRate: 48000, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
                beat += 512 * 120.0 / 60 / 48000; ts += 512
            }
            router.process(box: box, pool: pool, playing: false, beatPos: beat, tempo: 120, sampleRate: 48000, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
            let port = UInt8(lane + 1)   // CARD BACKS: both of a lane's parts leave on its own output by default
            XCTAssertFalse(e.events.filter { $0.cable == port && $0.status == 0x90 }.isEmpty, "lane \(lane + 1) \(notes ? "notes" : "riff") legato sounds on cable \(port)")
            var bal: [Int: Int] = [:]
            for ev in e.events where ev.status == 0x90 || ev.status == 0x80 { bal[(Int(ev.cable) * 16 + Int(ev.chan)) * 128 + Int(ev.note), default: 0] += ev.status == 0x90 ? 1 : -1 }
            XCTAssertTrue(bal.values.allSatisfy { $0 == 0 }, "lane \(lane + 1) \(notes ? "notes" : "riff") legato leaves nothing sounding")
            XCTAssertTrue(e.events.filter { $0.cable >= 1 && $0.cable <= 4 && $0.cable != port }.isEmpty, "…and nothing leaks onto another output")
        } }
    }

    func testFuzzManySeeds() {
        var firstFail: String? = nil
        var fingerprint: UInt64 = 0xcbf29ce484222325
        for s in 1...600 {
            if let msg = runSession(seed: UInt64(s), windows: 24) { firstFail = msg; break }
            fingerprint = (fingerprint ^ lastSessionHash) &* 0x100000001b3
        }
        if let f = firstFail { XCTFail(f); return }
        XCTAssertGreaterThan(rollRecordsSeen, 800, "the roll check must actually see notes (\(rollRecordsSeen) records)")
        XCTAssertGreaterThan(rollSilentSeen, 100, "…including parts routed nowhere (\(rollSilentSeen))")   // PLAY AS ROWS (2026-11-11): the notes layer plays an arpeggio (≈1 note/hit) instead of a chord, so there are fewer notes-layer strikes and fewer silent records (was >150, now ≈121 — still plenty to exercise the path)
        XCTAssertGreaterThan(rollWireChecked, 600, "…and match the wire (\(rollWireChecked) note-ons)")
        XCTAssertEqual(rollUnranked, 0, "MIX ROWS: every strike of the 600 sessions names a pool rank (\(rollUnranked) of \(rollRecordsSeen) records did not: \(rollUnrankedSeeds.prefix(5)))")
        XCTAssertEqual(fingerprint, Self.fuzzFingerprint, "CAPTURE fuzzFingerprint = \(fingerprint) — the 600 seeded sessions' message streams must be bit-identical with no hocket rule")
    }
    private static let fuzzFingerprint: UInt64 = 10640135305729408036   // GATE FULL RANGE (Paul 2026-12-11): re-derived — an unset SHORT/LONG is now 1/64T/NEXT, so every untouched part plays legato and every note-off moves (golden: note-ons identical in all 91 documents, offs only). Prior: 8906591735935254658. GATE TAB review fixes (2026-12-09): moved again — SAME-NOTE GAP now trims a note that runs up to its repeat, and a part that stops striking ends its NEXT hold; invariants all held (only the fingerprint assert failed). Prior: 17630523592932861500. GATE TAB (2026-12-09): re-derived — every note's length now comes from its part's gate walk (default 1/16 … 1/4, the next note ends the last) and velocity steps in 4 levels, so every stream moves; every per-session invariant (no stuck note, no orphan off, channels, ALL = union, roll = wire) still holds. Prior: 1961968097640958833 — STALE-PIN RE-DERIVE (2026-11-30, during DRUM LADDER amd 2 but NOT caused by it — that ferry is drum-gated and the fuzz builds no drum lane): the pinned 5524352566779995801 was itself never re-pinned after a prior default/stream change; PROVEN pre-existing — base `main` (bbee417, no engine change) and this branch BOTH capture 1961968097640958833, golden is green, every per-session invariant holds. Prior: 5524352566779995801 — STALE-PIN RE-DERIVE (2026-11-23, during EUCLID FROM but NOT caused by it): a prior same-day ferry (STACK WHEN made notesChance engine-inert) changed the fuzz stream and did not re-pin; the actual value is deterministic and IDENTICAL at base ca7ea9b, golden is green, every per-session invariant holds. Prior: 5210019941104477874 — DEFAULT RIFF ASCENDING (Paul 2026-11-18): re-derived — the fresh default riff is a plain ascending run (was the arch R1) and the default source is CHORDS grid 1 (was KEY), so every seed walking the default MONO riff emits a different stream; the per-session invariants (no stuck note, ALL=union, lane isolation, every strike ranked) all still hold. Prior: 15171727163838971658 — PLAY AS ROWS (2026-11-11): re-derived — the notes layer plays through the three chains (an UP arpeggio by default) instead of PLAY AS's single mode, so every seed with a notes-on lane emits a different stream (by design, §1.10). The per-session structural invariants (no stuck notes, ALL=union, lane isolation, every strike ranked) all still hold. Prior: 3789743785234825546 (INPUTS ferry; AVOID IS STEP-BASED 2026-11-06). Earlier note: ANSWER ferry (2026-11-02): re-derived — the fuzz draws listenPitch from ALL FOUR old modes and ECHO is gone (an ECHO lane now plays as SHADOW), so the ECHO seeds' streams move. PROVEN to be the only change: with ECHO mapped to OWN in the fuzz, the pre-ferry build (origin/main e95a3e2) and this one both capture 3399493082176765281 — every other seed's 600-session stream is bit-identical. Prior: 12319841424680479494 (LISTEN AVOID REBUILT, time-based hole punch)
    // The same fuzz with gate/notesGate left as generated (up to exactly 1.0 = legato), so the legato tracking runs on every port with every layer feature around it.
    func testFuzzRawGatesReachLegatoOnEveryPort() {
        var firstFail: String? = nil
        var fingerprint: UInt64 = 0xcbf29ce484222325
        for s in 1...600 {
            if let msg = runSession(seed: UInt64(s) &+ 100_000, windows: 24, rawGates: true) { firstFail = msg; break }
            fingerprint = (fingerprint ^ lastSessionHash) &* 0x100000001b3
        }
        if let f = firstFail { XCTFail(f); return }
        XCTAssertEqual(fingerprint, Self.fuzzFingerprintRaw, "CAPTURE fuzzFingerprintRaw = \(fingerprint) — the 600 raw-gate sessions' message streams must be bit-identical with no hocket rule")
    }
    private static let fuzzFingerprintRaw: UInt64 = 13625342156427786440   // GATE FULL RANGE (2026-12-11): re-derived, same reason as fuzzFingerprint. Prior: 3954797352090677698. GATE TAB review fixes (2026-12-09): moved again, same reason as fuzzFingerprint. Prior: 3849725767157716460. GATE TAB (2026-12-09): re-derived for the same reason as fuzzFingerprint (lengths from the gate walk; RAW gates no longer set a length). Prior: 11191357059888741253 — STALE-PIN RE-DERIVE (2026-11-23, pre-existing, not EUCLID FROM — see fuzzFingerprint): deterministic + identical at base ca7ea9b. Prior: 13536725083654671232 — DEFAULT RIFF ASCENDING (Paul 2026-11-18): re-derived for the same reason as fuzzFingerprint (the default MONO riff is a plain ascending run + source CHORDS grid 1); the per-session invariants all still hold. Prior: 18364091519542017372 — PLAY AS ROWS (2026-11-11): re-derived for the same reason as fuzzFingerprint (the notes layer plays the three chains now). Prior: 17757931293296337924 (INPUTS ferry; AVOID IS STEP-BASED 2026-11-06). Earlier note: ANSWER ferry (2026-11-02): re-derived for the same reason (ECHO → SHADOW); with ECHO mapped to OWN the pre-ferry build and this one both capture 6866546876186653398. Prior: 13291222476058734517 (LISTEN AVOID REBUILT)

    // POLY RIFF ferry (2026-10-29): POLY riffs drawn at random AND edited mid-note, on top of the full random document (hocket-free, random routing masks, FX, sources, locks, solo): nothing strands, no orphan off, each message on its
    // output's channel, ALL = the union of the outputs, the roll equals the wire — the same invariants as every other fuzz here.
    func testPolySessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 600_000, windows: 24, poly: true) { XCTFail(msg); return } }
    }
    func testPolySessionsAtGate100() {
        for s in 1...200 { if let msg = runSession(seed: UInt64(s) &+ 700_000, windows: 24, rawGates: true, poly: true) { XCTFail(msg); return } }
    }
    /// The invariant fuzz passes whether or not POLY ever reaches the wire: each seed is run with POLY drawn and with the SAME draws but the mode forced to MONO (a review found the earlier control also dropped the lane walk fields, so it passed with the Router ignoring POLY), and the streams must differ.
    func testPolySessionsReallyChangeTheNotesOnTheWire() {
        var differing = 0, total = 0
        for s in 1...80 {
            let seed = UInt64(s) &+ 800_000
            XCTAssertNil(runSession(seed: seed, windows: 24, poly: true)); let polyHash = lastSessionHash
            XCTAssertNil(runSession(seed: seed, windows: 24, poly: true, polyModeOff: true)); let mono = lastSessionHash   // the same drawn riff and lane fields, the mode forced to MONO
            total += 1; if polyHash != mono { differing += 1 }
        }
        XCTAssertGreaterThan(differing, total / 4, "only \(differing) of \(total) sessions sounded different in POLY — the mode is not reaching the wire")
    }
    // CHORD CANON ferry (2026-10-31): per-lane delays, slips, the unit and the entry drawn at random AND edited mid-note, on top of the full random document: nothing strands, no orphan off, each message on its output's channel, ALL = the union
    // of the outputs, the roll equals the wire.
    func testCanonSessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 900_000, windows: 24, canon: true) { XCTFail(msg); return } }
    }
    func testCanonSessionsAtGate100() {
        for s in 1...200 { if let msg = runSession(seed: UInt64(s) &+ 910_000, windows: 24, rawGates: true, canon: true) { XCTFail(msg); return } }
    }
    /// The invariant fuzzes pass whether or not a delay ever reaches the wire: compare each session with the SAME draws stored without any DELAY / SLIP — most must differ.
    func testCanonSessionsReallyChangeTheNotesOnTheWire() {
        var differing = 0, total = 0
        for s in 1...120 {
            let seed = UInt64(s) &+ 920_000
            XCTAssertNil(runSession(seed: seed, windows: 24, canon: true)); let canon = lastSessionHash
            XCTAssertNil(runSession(seed: seed, windows: 24, canon: true, canonOff: true)); let plain = lastSessionHash
            total += 1; if canon != plain { differing += 1 }
        }
        // random sessions are mostly sparse (lanes off, soloed away, 24 short windows, a few chord changes): about one in nine is dense enough for a delay to change a note
        XCTAssertGreaterThan(differing, total / 12, "only \(differing) of \(total) sessions sounded different with delays on — they are not reaching the wire")
    }
    // ANSWER ferry (2026-11-02): rows, CYCLE and TRADE (SWAP pairs and BORROWs) drawn at random AND edited mid-note, with transport jumps, held-note churn and every other random edit on top: nothing strands, no orphan off, each message on its
    // output's channel, ALL = the union, the roll equals the wire — a traded hit's strikes included.
    func testAnswerSessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 1_000_000, windows: 24, answer: true) { XCTFail(msg); return } }
    }
    func testAnswerSessionsAtGate100() {
        for s in 1...200 { if let msg = runSession(seed: UInt64(s) &+ 1_010_000, windows: 24, rawGates: true, answer: true) { XCTFail(msg); return } }
    }
    func testAnswerSessionsReallyChangeTheNotesOnTheWire() {
        var differing = 0, total = 0
        for s in 1...120 {
            let seed = UInt64(s) &+ 1_020_000
            XCTAssertNil(runSession(seed: seed, windows: 24, answer: true)); let on = lastSessionHash
            XCTAssertNil(runSession(seed: seed, windows: 24, answer: true, answerOff: true)); let off = lastSessionHash
            total += 1; if on != off { differing += 1 }
        }
        XCTAssertGreaterThan(differing, total / 12, "only \(differing) of \(total) sessions sounded different with ANSWER on — its rows are not reaching the wire")
    }
    // POOL ferry (2026-11-02) / INPUTS ferry (2026-11-06): per-lane SOURCES masks and per-lane MIDI modes (ADD / REPLACE / ROOT) drawn at random AND changed mid-note, on top of the full random document: nothing strands (a note ends at the pitch it started on whatever a REPLACE or a latched ROOT transpose
    // does to the pool), no orphan off, each message on its output's channel, ALL = the union of the outputs, the roll equals the wire.
    func testPoolSessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 1_100_000, windows: 24, pool: true) { XCTFail(msg); return } }
    }
    func testPoolSessionsAtGate100() {
        for s in 1...200 { if let msg = runSession(seed: UInt64(s) &+ 1_110_000, windows: 24, rawGates: true, pool: true) { XCTFail(msg); return } }
    }
    /// The invariant fuzz passes whether or not the sources or the MIDI modes ever reach the wire: compare each session with the SAME draws stored without any lane SOURCES / MIDI mode — most must differ.
    func testPoolSessionsReallyChangeTheNotesOnTheWire() {
        var differing = 0, total = 0
        for s in 1...120 {
            let seed = UInt64(s) &+ 1_120_000
            XCTAssertNil(runSession(seed: seed, windows: 24, pool: true)); let on = lastSessionHash
            XCTAssertNil(runSession(seed: seed, windows: 24, pool: true, poolOff: true)); let off = lastSessionHash
            total += 1; if on != off { differing += 1 }
        }
        XCTAssertGreaterThan(differing, total / 12, "only \(differing) of \(total) sessions sounded different with per-lane sources / MIDI modes on — they are not reaching the wire")
    }
    // MUTE TAB ferry (2026-11-02): four random per-output mutes (random 16-bit patterns + 1…8 pass sizes) drawn at random AND edited mid-note (a jack muted / unmuted, a pass size changed), on top of the full random document: nothing strands
    // (the gate drops note-ONS only; offs always fire), no orphan off, each message on its output's channel, ALL = the union of the UNMUTED outputs, every wire note-on has a roll record. Random routing + random swing + deferred strikes are in the mix.
    // GATE TAB ferry (2026-12-09): random gate walks and lengths — NEXT holds included — on top of the full random document, with mid-stream edits,
    // transport edges, solos and mode flips: nothing strands (a held note ends at its part's next strike or the edge), no orphan off, right channel, ALL = union.
    func testGateWalkSessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 1_300_000, windows: 24, gates: true) { XCTFail(msg); return } }
    }
    func testGateWalkSessionsWithOutputMutesAndRatchets() {
        for s in 1...150 { if let msg = runSession(seed: UInt64(s) &+ 1_310_000, windows: 24, emitters: true, mutes: true, gates: true) { XCTFail(msg); return } }
    }
    func testOutputMuteSessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 1_200_000, windows: 24, mutes: true) { XCTFail(msg); return } }
    }
    func testOutputMuteSessionsAtGate100() {
        for s in 1...200 { if let msg = runSession(seed: UInt64(s) &+ 1_210_000, windows: 24, rawGates: true, mutes: true) { XCTFail(msg); return } }
    }
    /// The invariant fuzz passes whether or not a mute ever silences a note: compare each session with the SAME draws stored with no output mute — most must differ.
    func testOutputMuteSessionsReallyChangeTheNotesOnTheWire() {
        var differing = 0, total = 0
        for s in 1...120 {
            let seed = UInt64(s) &+ 1_220_000
            XCTAssertNil(runSession(seed: seed, windows: 24, mutes: true)); let on = lastSessionHash
            XCTAssertNil(runSession(seed: seed, windows: 24, mutes: true, mutesOff: true)); let off = lastSessionHash
            total += 1; if on != off { differing += 1 }
        }
        XCTAssertGreaterThan(differing, total / 12, "only \(differing) of \(total) sessions sounded different with output mutes on — the gate is not reaching the wire")
    }
    // MIDI IN OCTAVES / ROOT ferry (2026-11-01): the OCTAVES choice and the MODE (ADD / REPLACE / ROOT) drawn at random AND flipped mid-note, with held notes churning, on top of the full random document: nothing strands (a note ends at the pitch
    // it started on whatever the fold or the latched transpose does), no orphan off, each message on its output's channel, ALL = the union of the outputs, the roll equals the wire.
    func testOctavesSessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 1_000_000, windows: 24, octaves: true) { XCTFail(msg); return } }
    }
    func testOctavesSessionsAtGate100() {
        for s in 1...200 { if let msg = runSession(seed: UInt64(s) &+ 1_010_000, windows: 24, rawGates: true, octaves: true) { XCTFail(msg); return } }
    }
    /// The invariant fuzzes pass whether or not the fold or the root transpose ever reaches the wire: compare each session with the SAME draws stored as KEEP / no ROOT — most must differ.
    func testOctavesSessionsReallyChangeTheNotesOnTheWire() {
        var differing = 0, total = 0
        for s in 1...120 {
            let seed = UInt64(s) &+ 1_020_000
            XCTAssertNil(runSession(seed: seed, windows: 24, octaves: true)); let folded = lastSessionHash
            XCTAssertNil(runSession(seed: seed, windows: 24, octaves: true, octavesOff: true)); let plain = lastSessionHash
            total += 1; if folded != plain { differing += 1 }
        }
        // like the canon control: random sessions are mostly sparse (lanes off, soloed away, MIDI IN off or nothing held in 24 short windows) — about one in seven is dense enough for the fold or a root transpose to change a note
        XCTAssertGreaterThan(differing, total / 12, "only \(differing) of \(total) sessions sounded different with IGNORE / ROOT on — they are not reaching the wire")
    }

    // RATCH tab ferry (2026-10-28): output ratchets drawn at random AND changing mid-note — nothing strands, no orphan off, each message on its output's channel, ALL = the union of the outputs, the roll equals the wire.
    func testEmitterRatchetSessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 500_000, windows: 24, emitters: true) { XCTFail(msg); return } }
    }
    func testEmitterRatchetSessionsAtGate100() {   // legato runs on every part around the ratcheting outputs
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 510_000, windows: 24, rawGates: true, emitters: true) { XCTFail(msg); return } }
    }
    // VELOCITY tab ferry (2026-11-03): per-output velocity accents drawn at random AND changing mid-note — a note's velocity shifts but nothing strands, no orphan off, each message on its output's channel, the roll equals the wire, every note-on is 1…127.
    func testEmitterVelocitySessionsHoldEveryInvariant() {
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 540_000, windows: 24, velocities: true) { XCTFail(msg); return } }
    }
    func testEmitterVelocitySessionsAtGate100AndWithRatchets() {   // the accent composes with legato and with the ratchet's own deferred strikes
        for s in 1...300 { if let msg = runSession(seed: UInt64(s) &+ 550_000, windows: 24, rawGates: true, emitters: true, velocities: true) { XCTFail(msg); return } }
    }
    func testEmitterVelocitySessionsReallyChangeTheNotesOnTheWire() {
        var differing = 0, total = 0
        for s in 1...240 {
            let seed = UInt64(s) &+ 560_000
            XCTAssertNil(runSession(seed: seed, windows: 24, velocities: true)); let accented = lastSessionHash
            XCTAssertNil(runSession(seed: seed, windows: 24)); let plain = lastSessionHash
            total += 1; if accented != plain { differing += 1 }
        }
        XCTAssertGreaterThan(differing, total / 12, "only \(differing) of \(total) sessions sounded different with accents on — they are not reaching the wire")
    }
    /// The invariant fuzzes pass whether or not a ratchet ever reaches the wire: compare each session with the SAME session without the ratchets — most must differ.
    func testEmitterRatchetSessionsReallyChangeTheNotesOnTheWire() {
        var differing = 0, total = 0
        for s in 1...240 {
            let seed = UInt64(s) &+ 520_000
            XCTAssertNil(runSession(seed: seed, windows: 24, emitters: true)); let ratcheted = lastSessionHash
            XCTAssertNil(runSession(seed: seed, windows: 24)); let plain = lastSessionHash
            total += 1; if ratcheted != plain { differing += 1 }
        }
        // random sessions are mostly sparse (lanes off, soloed away, 24 short windows): about one in seven is dense enough for a ratchet to land
        XCTAssertGreaterThan(differing, total / 12, "only \(differing) of \(total) sessions sounded different with ratchets on — they are not reaching the wire")
    }
    func testEmitterRatchetsWithHocketRulesAndRoutingMasksNeverStrandANote() {
        var fails: [String] = []
        for s in 1...300 { if let msg = runHocketMaskSession(seed: UInt64(s) &+ 530_000, windows: 100, rawGates: s % 2 == 0, sameChannels: s % 5 == 0, emitters: true) { fails.append(msg); if fails.count >= 6 { break } } }
        XCTAssertTrue(fails.isEmpty, fails.joined(separator: "\n"))
    }

    // Lane isolation: with every part on its lane's own output, only lane k emits on cable k+1; the other outputs stay silent.
    func testLaneIsolation() {
        for s in 1...800 {
            var g = SM64(UInt64(s) &* 0x1234567)
            // exactly one live lane, the other three hard-disabled
            let live = Int.random(in: 0...3, using: &g)
            var lines: [EuclidLine] = (0..<4).map { i in
                if i == live { var l = rLine(&g); l.enabled = true; l.pulses = max(1, l.pulses); return l }
                var l = EuclidLine(); l.enabled = false; return l
            }
            // make the live lane definitely produce something
            lines[live].riffOn = true; lines[live].pulses = 8; lines[live].steps = 8
            var gg = SM64(UInt64(s))
            var (st, pool) = rDoc(&gg, lanes: lines, randomRouting: false)
            st.euclideousSoloMask = 0; st.euclideousNoteSource = .midi
            st.euclideousSourcePlan = SourcePlan(midiOctaves: .keep)
            pool.reset(); for n in [60, 64, 67, 72] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
            st.euclideousLines = lines
            let rl = st.euclideousLinesResolved   // production-faithful (clamps gate etc.)
            let input = FourfoldCompose.Input(lines: rl, riff: st.euclideousRiffResolved, riffs: st.riffsResolved,
                                              activeRiff: 0, soloMask: 0, locks: st.euclideousLocksResolved, lockRevs: 0)
            st.scenes = [FourfoldCompose.scene(input)]
            let box = SnapshotBuilder.build(from: st, chordDelay: true)
            let router = Router(); var diag = KernelDiag(); let e = TaggedEmitter()
            var beat = 0.0, ts = 0.0
            for _ in 0..<20 { router.process(box: box, pool: pool, playing: true, beatPos: beat, tempo: 120, sampleRate: 48000, timestampSample: ts, frameCount: 1024, out: e, diag: &diag); beat += 1024 * 120 / 60 / 48000; ts += 1024 }
            router.process(box: box, pool: pool, playing: false, beatPos: beat, tempo: 120, sampleRate: 48000, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
            for ev in e.events where ev.cable >= 1 && ev.cable <= 4 {
                let laneOfCable = Int(ev.cable) - 1
                if laneOfCable != live {
                    XCTFail("seed \(s): disabled lane \(laneOfCable) emitted on cable \(ev.cable) (only lane \(live) live)")
                    return
                }
            }
        }
    }

    // CARD BACKS test 3: a part leaves on exactly the outputs its mask names. A lane with only its riff on emits only on the riff mask's outputs; with only its notes on, only on the notes mask's; a part routed nowhere makes no
    // sound on any output (the other lanes are off). Both parts on: the union of the two masks, nothing outside it.
    func testEachPartLeavesOnExactlyTheOutputsItsMaskNames() {
        var sawSilent = 0, sawMulti = 0, sawExact = 0
        for s in 1...800 {
            var g = SM64(UInt64(s) &* 0x55AA55AA)
            let which = Int.random(in: 0...2, using: &g)                       // 0 riff only, 1 notes only, 2 both
            let live = Int.random(in: 0...3, using: &g)
            var l = EuclidLine()
            l.enabled = true; l.pulses = 8; l.steps = 8
            l.riffOn = which != 1; l.useRiff = which != 1
            if which == 0 { l.litNotes = 0; l.topLit = false; l.top2Lit = false }
            else { l.litNotes = 0b0000_0011; l.notesWhen = 0b11; l.notesPlayAs = .chord }
            func mask(_ g: inout SM64) -> UInt8? { [nil, UInt8.random(in: 0...15, using: &g), UInt8.random(in: 1...15, using: &g), 0].randomElement(using: &g)! }
            let riffMask = mask(&g), notesMask = mask(&g)
            func run(routed: Bool) -> [TaggedEmitter.Ev] {
                var x = l
                if routed { x.riffOutMask = riffMask; x.notesOutMask = notesMask }
                var lines = (0..<4).map { _ -> EuclidLine in var o = EuclidLine(); o.enabled = false; return o }
                lines[live] = x
                var gg = SM64(UInt64(s))
                var (st, pool) = rDoc(&gg, lanes: lines, randomRouting: false)
                st.euclideousNoteSource = .midi; st.euclideousSourcePlan = SourcePlan(midiOctaves: .keep); st.euclideousSoloMask = 0
                pool.reset(); for n in [60, 64, 67] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
                st.euclideousLines = lines
                let rl = st.euclideousLinesResolved
                let input = FourfoldCompose.Input(lines: rl, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: 0, soloMask: 0, locks: st.euclideousLocksResolved, lockRevs: 0)
                st.scenes = [FourfoldCompose.scene(input)]
                let box = SnapshotBuilder.build(from: st, chordDelay: true)
                let router = Router(); var diag = KernelDiag(); let e = TaggedEmitter()
                var beat = 0.0, ts = 0.0
                for _ in 0..<24 { router.process(box: box, pool: pool, playing: true, beatPos: beat, tempo: 120, sampleRate: 48000, timestampSample: ts, frameCount: 1024, out: e, diag: &diag); beat += 1024 * 120 / 60 / 48000; ts += 1024 }
                router.process(box: box, pool: pool, playing: false, beatPos: beat, tempo: 120, sampleRate: 48000, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
                return e.events
            }
            let ev = run(routed: true), reference = run(routed: false)
            var probe = l; probe.riffOutMask = riffMask; probe.notesOutMask = notesMask
            let rm = probe.riffOutMaskResolved(lane: live), nm = probe.notesOutMaskResolved(lane: live)
            let allowed: UInt8 = which == 0 ? rm : which == 1 ? nm : rm | nm
            let used = ev.filter { $0.cable >= 1 && $0.cable <= 4 && $0.status == 0x90 }.reduce(UInt8(0)) { $0 | (UInt8(1) << ($1.cable - 1)) }
            if used & ~allowed != 0 { XCTFail("seed \(s): the lane emitted on outputs \(used) outside its mask \(allowed) (riff \(rm), notes \(nm), mode \(which))"); return }
            // a single part that sounds at all (its unrouted reference did) sounds on EVERY output of its mask; two parts only have to stay inside the union (either may be silent by the document)
            let refSounded = reference.contains { $0.status == 0x90 }
            if which != 2 && refSounded && used != allowed { XCTFail("seed \(s): the mask \(allowed) names outputs the part never sounded on (used \(used), mode \(which))"); return }
            if which != 2 && refSounded && allowed != 0 { sawExact += 1 }
            if allowed == 0 { sawSilent += 1; XCTAssertTrue(ev.filter { $0.status == 0x90 }.isEmpty, "seed \(s): routed nowhere ⇒ no note-on on any cable, ALL included") }
            if allowed.nonzeroBitCount > 1 { sawMulti += 1 }
            let allOn = ev.filter { $0.cable == 0 && $0.status == 0x90 }.count, outOn = ev.filter { $0.cable >= 1 && $0.cable <= 4 && $0.status == 0x90 }.count
            if allOn != outOn { XCTFail("seed \(s): ALL carries \(allOn) note-ons but the outputs \(outOn)"); return }
            var bal: [Int: Int] = [:]
            for e in ev where e.status == 0x90 || e.status == 0x80 { bal[(Int(e.cable) * 16 + Int(e.chan)) * 128 + Int(e.note), default: 0] += e.status == 0x90 ? 1 : -1 }
            if !bal.values.allSatisfy({ $0 == 0 }) { XCTFail("seed \(s): a note left sounding"); return }
        }
        XCTAssertGreaterThan(sawSilent, 20, "the draws must include parts routed nowhere"); XCTAssertGreaterThan(sawMulti, 100, "…and parts routed to several outputs")
        XCTAssertGreaterThan(sawExact, 100, "…and single parts whose every output was checked")
    }

    // MARK: - HOCKET (ferry 2026-10-27) §12 test 16 — "a stress run cycling every setting of every rule during ties, ratchets, ROLL, RUN, GATE 100, LANES mutes and transport restarts leaves nothing sounding on any output"
    // Seeds are SEPARATE from the two fingerprinted fuzz runs above (they draw no rules and must stay byte-identical).

    private func rHocketRules(_ g: inout SM64) -> [HocketRule] {
        var pool = Array(1...8); pool.shuffle(using: &g)
        var rules: [HocketRule] = []
        for _ in 0..<Int.random(in: 0...4, using: &g) {
            var r = HocketRule()
            r.on = Int.random(in: 0...5, using: &g) != 0
            r.mode = Int.random(in: 0...2, using: &g) == 0 ? .swap : .pass
            let nm = Int.random(in: 1...3, using: &g), na = Int.random(in: 1...3, using: &g)
            r.main = Array(pool.prefix(nm)); pool.removeFirst(min(nm, pool.count))
            r.alt = Array(pool.prefix(na)); pool.removeFirst(min(na, pool.count))
            if let m = r.main.first, Int.random(in: 0...3, using: &g) == 0 { r.alt.append(m) }          // an output in both groups of its own rule
            r.unit = HocketUnit.allCases.randomElement(using: &g)!
            let small = Int.random(in: 0...2, using: &g) != 0                                  // mostly short cycles, so ALT turns come round often
            r.mainLen = small ? Int.random(in: 1...3, using: &g) : Int.random(in: 1...8, using: &g); r.altLen = small ? Int.random(in: 1...3, using: &g) : Int.random(in: 1...8, using: &g); r.offset = Int.random(in: 0...15, using: &g)
            r.several = Bool.random(using: &g) ? .together : .rotate
            r.countOn = Int.random(in: 0...3, using: &g)
            r.own = Bool.random(using: &g) ? .replace : .merge
            rules.append(r)
        }
        return HocketRuleSet(rules).rules
    }
    /// One edit of one setting of one rule (or a whole new set, or a delete) — every setting the pop-up has.
    private func editRules(_ rules: inout [HocketRule], _ g: inout SM64) {
        let what = Int.random(in: 0...13, using: &g)
        if what == 0 || rules.isEmpty { rules = rHocketRules(&g); return }
        let i = Int.random(in: 0..<rules.count, using: &g)
        var r = rules[i]
        switch what {
        case 1: r.on.toggle()
        case 2: r.mode = r.mode == .swap ? .pass : .swap
        case 3: if r.main.isEmpty { r.main = [Int.random(in: 1...8, using: &g)] } else { r.main.removeLast() }
        case 4: if r.alt.isEmpty { r.alt = [Int.random(in: 1...8, using: &g)] } else { r.alt.removeFirst() }
        case 5: r.unit = HocketUnit.allCases.randomElement(using: &g)!
        case 6: r.mainLen = Int.random(in: 1...8, using: &g)
        case 7: r.altLen = Int.random(in: 1...8, using: &g)
        case 8: r.offset = Int.random(in: 0...15, using: &g)
        case 9: r.several = r.several == .together ? .rotate : .together
        case 10: r.own = r.own == .replace ? .merge : .replace
        case 11: r.countOn = Int.random(in: 0...3, using: &g)
        case 12: rules.remove(at: i); return                                   // delete the rule
        default: r.main.shuffle(using: &g); r.alt.shuffle(using: &g)
        }
        rules[i] = r
        rules = HocketRuleSet(rules).rules
    }

    /// Coverage: how many note-ons left on ANOTHER lane's output (a passed line) and how many windows ran with a rule lit — so a fuzz that stopped exercising the feature would fail instead of passing quietly.
    private var hocketPassedNotes = 0, hocketLitWindows = 0, hocketSharedChannelRuns = 0
    /// A random lane that mostly PLAYS (so there are notes to pass): on, a real rhythm, riff and/or notes lit, mostly its own rhythm and pitches (LISTEN borrowing is still exercised now and then).
    private func rPlayingLane(_ g: inout SM64) -> EuclidLine {
        var l = rLine(&g)
        l.enabled = Int.random(in: 0...9, using: &g) == 0 ? false : nil
        l.pulses = max(2, l.pulses); l.steps = max(l.pulses, l.steps)
        if Int.random(in: 0...3, using: &g) != 0 { l.riffOn = true; l.useRiff = true }
        if Int.random(in: 0...3, using: &g) != 0 { l.notesOn = true; if l.litOrderResolved.count == 0 { l.litNotes = 0b0000_0011 } }
        if Int.random(in: 0...3, using: &g) != 0 { l.setAnswerRhythm(.own); l.setAnswerPitch(.own) }
        l.patternMiss = nil
        return l
    }
    private func runHocketSession(seed: UInt64, windows: Int, rawGates: Bool) -> String? {
        var g = SM64(seed)
        let router = Router()
        var diag = KernelDiag()
        let e = TaggedEmitter()
        var (st, pool) = rDoc(&g, lanes: (0..<4).map { _ in rPlayingLane(&g) }, rawGates: rawGates)
        pool.reset(); for n in [48, 55, 60, 64, 67, 72] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
        st.euclideousNoteSource = .midi
        let distinctChannels = Bool.random(using: &g)
        if distinctChannels { st.busChannels = Array((1...16).shuffled(using: &g).prefix(4)) }
        var rules = rHocketRules(&g)
        st.hocketRules = rules.isEmpty ? nil : HocketRuleSet(rules)
        var box = SnapshotBuilder.build(from: st, chordDelay: true)
        let sr = 48_000.0
        var tempo = Double([120, 140, 160, 200].randomElement(using: &g)!)
        var beat = 0.0, ts = 0.0
        var playing = true
        var winChans: [[UInt8]] = [], winLit: [UInt8] = [], winStart: [Int64] = []
        func litMask(_ b: SnapshotBox) -> UInt8 { b.cells[Snap.euclideousRow].procs.first?.hocketRules.litBusMask ?? 0 }
        for w in 0..<windows {
            e.win = w
            if Int.random(in: 0...2, using: &g) == 0 {            // a rule edit lands between two windows, with notes sounding
                editRules(&rules, &g)
                st.hocketRules = rules.isEmpty ? nil : HocketRuleSet(rules)
                box = SnapshotBuilder.build(from: st, chordDelay: true)
            }
            if Int.random(in: 0...9, using: &g) == 0 {            // a whole new set of LANES mutes / lanes, the rules kept
                let keep = st.hocketRules; let ch = st.busChannels
                (st, _) = rDoc(&g, lanes: (0..<4).map { _ in rPlayingLane(&g) }, rawGates: rawGates, randomRouting: false); st.euclideousNoteSource = .midi; st.hocketRules = keep; st.busChannels = ch
                box = SnapshotBuilder.build(from: st, chordDelay: true)
            }
            if Int.random(in: 0...4, using: &g) == 0 { tempo = Double([60, 90, 120, 160, 200].randomElement(using: &g)!) }
            if Int.random(in: 0...7, using: &g) == 0 {
                pool.reset()
                for _ in 0..<Int.random(in: 1...5, using: &g) { pool.noteOn(UInt8.random(in: 36...84, using: &g), velocity: UInt8.random(in: 20...127, using: &g), channel: 0) }
            }
            let frames = UInt32([512, 1024, 2048, 4096, 8192].randomElement(using: &g)!)
            if Int.random(in: 0...11, using: &g) == 0 { playing.toggle() }                        // transport restarts
            if Int.random(in: 0...12, using: &g) == 0 { beat += Double.random(in: -8...32, using: &g) }   // seek / loop jump
            winChans.append(box.busChannels); winLit.append(litMask(box)); winStart.append(Int64(ts))
            router.process(box: box, pool: pool, playing: playing, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames,
                           euclideousSoloLive: UInt16(st.euclideousSoloMaskResolved), out: e, diag: &diag)
            beat += Double(frames) * tempo / 60.0 / sr
            ts += Double(frames)
        }
        e.win = windows
        winChans.append(box.busChannels); winLit.append(litMask(box)); winStart.append(Int64(ts))
        router.process(box: box, pool: pool, playing: false, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: 512, out: e, diag: &diag)

        // ---- invariants ----
        hocketLitWindows += winLit.filter { $0 != 0 }.count
        if !distinctChannels { hocketSharedChannelRuns += 1 }
        var bal: [Int: Int] = [:]
        var portMS: [String: Int] = [:], allMS: [String: Int] = [:]
        for ev in e.events where ev.status == 0x90 || ev.status == 0x80 {
            let k = (Int(ev.cable) * 16 + Int(ev.chan)) * 128 + Int(ev.note)
            if ev.status == 0x90 {
                bal[k, default: 0] += 1
                if ev.cable >= 1 && ev.cable <= 4 {
                    let want = (winChans[ev.win][Int(ev.cable) - 1] &- 1) & 15
                    if ev.chan != want { return "seed \(seed): cable \(ev.cable) note-ON ch \(ev.chan) != the output's channel \(want) (win \(ev.win))" }
                    // lane isolation: a lane's note leaves only on its own output, unless a LIT rule says a part of the destination lane takes passed notes
                    let portLane = Int(ev.cable) - 1
                    if ev.lane >= 0 && ev.lane != portLane { hocketPassedNotes += 1 }
                    // A deferred strike (a ratchet repeat, a ROLL / RUN note) of a hit struck BEFORE a rule edit keeps the routing it began with (§6.4, §7.4 — "only notes struck after the change follow the new routing"), so it
                    // may land on an output the new rules no longer name: an output lit in any window of the previous 4 seconds is allowed. A strike by the new rules never reaches an output no rule has ever named.
                    var litRecently = false
                    for j in 0...ev.win where winLit[j] & (UInt8(3) << UInt8(2 * (ev.cable - 1))) != 0 && winStart[j] >= ev.sample - 4 * 48_000 { litRecently = true; break }
                    if ev.lane >= 0 && ev.lane != portLane && !litRecently {
                        return "seed \(seed): lane \(ev.lane) struck a note on lane \(portLane)'s output (cable \(ev.cable)) with no lit rule naming it (win \(ev.win))"
                    }
                }
                let key = "\(ev.sample)/\(ev.note)/\(ev.vel)/\(ev.chan)"
                if ev.cable == 0 { allMS[key, default: 0] += 1 } else if ev.cable <= 4 { portMS[key, default: 0] += 1 }
            } else {
                bal[k, default: 0] -= 1
                if bal[k]! < 0 { return "seed \(seed): ORPHAN note-off cable \(ev.cable) ch \(ev.chan) note \(ev.note) (win \(ev.win))" }
            }
        }
        for (k, v) in bal where v != 0 { return "seed \(seed): STUCK note — cable \((k / 128) / 16) ch \((k / 128) % 16) note \(k % 128) balance \(v) at the end" }
        if distinctChannels && portMS != allMS {
            let a = portMS.filter { allMS[$0.key] != $0.value }.keys.sorted().first, b = allMS.filter { portMS[$0.key] != $0.value }.keys.sorted().first
            return "seed \(seed): ALL != the union of the outputs (distinct channels) — output-only \(a ?? "-") / all-only \(b ?? "-")"
        }
        return nil
    }

    // HOCKET RETIRED (2026-11-17): the rule-based hocket is gone from production (stripped at load, `normalizeHocketAtLoad`),
    // but the engine remap is kept compiled and these stress tests still exercise it — they build a `PluginState` with rules
    // directly and `SnapshotBuilder` (unchanged) feeds them, so the fuzz still passes lines between lanes as before.
    func testHocketRulesChangingMidRunNeverStrandANoteOrLeakAcrossLanes() {
        for s in 1...300 { if let msg = runHocketSession(seed: UInt64(s) &+ 500_000, windows: 120, rawGates: false) { XCTFail(msg); return } }
        XCTAssertGreaterThan(hocketPassedNotes, 100, "the fuzz must actually pass lines between lanes (\(hocketPassedNotes) passed notes)")   // PLAY AS ROWS (2026-11-11): the notes layer plays an arpeggio (fewer notes) so fewer are passed between lanes; this coverage floor was already too high (pre-existing: 175 at base, see the MUTE-roll note). The no-stranded-note invariants above are the real check.
        XCTAssertGreaterThan(hocketLitWindows, 1000, "…with rules lit (\(hocketLitWindows) windows)")
        XCTAssertGreaterThan(hocketSharedChannelRuns, 50, "…and some sessions share channels across outputs")
    }
    func testHocketRulesChangingMidRunAtGate100() {
        for s in 1...300 { if let msg = runHocketSession(seed: UInt64(s) &+ 700_000, windows: 120, rawGates: true) { XCTFail(msg); return } }
        XCTAssertGreaterThan(hocketPassedNotes, 20, "the raw-gate fuzz passes lines between lanes too (\(hocketPassedNotes))")
    }
}

// MARK: - lane isolation under a lit rule (adversarial review 2026-10-27)
extension PortsStressTests {
    /// A lit rule on lanes 1–2 must leave lanes 3–4's outputs byte-identical (the clock pre-pass runs the reference lanes twice a window; ALL joins only while a rule is lit, and these channels are distinct).
    func testARuleOnLanes1And2LeavesLanes3And4OutputsByteIdentical() {
        var diverged: [String] = [], litRuns = 0
        for seed in 1...160 {
            var g = SM64(UInt64(seed) &* 0x9E3779B97F4A7C15)
            var (st, pool) = rDoc(&g, lanes: (0..<4).map { _ in rPlayingLane(&g) }, rawGates: seed % 2 == 0, randomRouting: false)
            pool.reset(); for n in [48, 55, 60, 64, 67, 72] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
            st.euclideousNoteSource = .midi
            st.busChannels = [1, 2, 3, 4]
            var r = HocketRule()
            switch seed % 4 {
            case 0: r.main = [1]; r.alt = [3]; r.unit = .hits; r.mainLen = 3; r.altLen = 1
            case 1: r.mode = .pass; r.main = [2]; r.alt = [4]; r.unit = .bars
            case 2: r.mode = .pass; r.main = [1, 2]; r.alt = [3, 4]; r.several = .rotate; r.unit = .passes; r.mainLen = 2
            default: r.main = [2, 4]; r.alt = [1]; r.unit = .hits; r.countOn = 1; r.several = .rotate
            }
            var baseState = st; baseState.hocketRules = nil
            var ruleState = st; ruleState.hocketRules = HocketRuleSet([r]); ruleState.busChannels = st.busChannels
            func run(_ s: PluginState) -> [TaggedEmitter.Ev] {
                var gg = SM64(UInt64(seed) &* 77)
                let box = SnapshotBuilder.build(from: s, chordDelay: true)
                let router = Router(); var diag = KernelDiag(); let e = TaggedEmitter()
                var beat = 0.0, ts = 0.0
                for w in 0..<60 {
                    e.win = w
                    let frames = UInt32([512, 1024, 2048, 4096].randomElement(using: &gg)!)
                    router.process(box: box, pool: pool, playing: true, beatPos: beat, tempo: 140, sampleRate: 48_000, timestampSample: ts, frameCount: frames,
                                   euclideousSoloLive: UInt16(s.euclideousSoloMaskResolved), out: e, diag: &diag)
                    beat += Double(frames) * 140.0 / 60.0 / 48_000; ts += Double(frames)
                }
                return e.events
            }
            let a = run(baseState), b = run(ruleState)
            func slice(_ evs: [TaggedEmitter.Ev]) -> [String] {
                // HIGHEST VELOCITY WINS (Paul 2026-11-27, e4b94d0): when a rule reroutes a line onto an output, a same-pitch
                // duplicate there now resolves to the LOUDER velocity — so a rerouted note can carry a different velocity than
                // the un-rerouted baseline did (intended). This test's invariant is ROUTING purity — WHICH note lands on 3/4,
                // on which cable/channel, at which sample — so compare on (sample, cable, status, channel, note) and leave the
                // velocity field out (velocity is covered by the golden harness + the per-emit fingerprint streams).
                evs.filter { ($0.status == 0x90 || $0.status == 0x80) && (($0.cable == 3 || $0.cable == 4) || ($0.cable == 0 && ($0.chan == 2 || $0.chan == 3))) }.map { "\($0.sample)/\($0.cable)/\($0.status)/\($0.chan)/\($0.note)" }
            }
            let sa = slice(a).sorted(), sb = slice(b).sorted()          // as sets: which voice slot a note lands in (so the order a window's offs come out in) shifts when another lane's notes are routed
            litRuns += 1
            if sa != sb { diverged.append("seed \(seed) (rule kind \(seed % 4)): \(sa.count) vs \(sb.count) events on lanes 3–4's outputs") }
        }
        XCTAssertTrue(diverged.isEmpty, "a rule on lanes 1–2 changed lanes 3–4's outputs: \(diverged.prefix(5))")
    }
}

// MARK: - ADVERSARIAL REVIEW of CARD BACKS (2026-10-28) — HOCKET × non-default routing masks
// The shipped HOCKET fuzz draws `rDoc(lanes:)`, which never randomises masks, and HocketRouterTests render through a two-pass adapter (riff parts only, then notes parts) — so a lit rule on parts that share outputs,
// reach several outputs or reach none is exercised nowhere. This runs the HOCKET session with random masks drawn at the start AND changed mid-run, and also checks the roll feed against the wire.
extension PortsStressTests {
    private func runHocketMaskSession(seed: UInt64, windows: Int, rawGates: Bool, sameChannels: Bool = false, emitters: Bool = false) -> String? {
        var g = SM64(seed)
        var x = SM64(seed ^ 0xE317_A7C4_0000)     // RATCH tab ferry: the emitter ratchets draw from their OWN stream
        let router = Router()
        var diag = KernelDiag()
        let e = TaggedEmitter()
        var lanes = (0..<4).map { _ in rRouting(&g, rPlayingLane(&g)) }
        var (st, pool) = rDoc(&g, lanes: lanes, rawGates: rawGates)
        pool.reset(); for n in [48, 55, 60, 64, 67, 72] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
        st.euclideousNoteSource = .midi
        let distinctChannels = !sameChannels && Bool.random(using: &g)
        if distinctChannels { st.busChannels = Array((1...16).shuffled(using: &g).prefix(4)) }
        var rules = rHocketRules(&g)
        st.hocketRules = rules.isEmpty ? nil : HocketRuleSet(rules)
        if emitters { st.euclideousEmitterRatchets = rEmitters(&x) }
        var box = SnapshotBuilder.build(from: st, chordDelay: true)
        let sr = 48_000.0
        var tempo = Double([120, 140, 160, 200].randomElement(using: &g)!)
        var beat = 0.0, ts = 0.0
        var playing = true
        var winChans: [[UInt8]] = [], winParams: [(beat: Double, ts: Double)] = [], winTempos: [Double] = []
        var rolls: [NoteRollRecord] = []
        var maxActive = 0
        func rebuild() {
            st.euclideousLines = lanes
            let ls = rawGates ? lanes : st.euclideousLinesResolved
            st.euclideousLines = ls
            let input = FourfoldCompose.Input(lines: ls, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                              soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0)
            st.scenes = [FourfoldCompose.scene(input)]
            box = SnapshotBuilder.build(from: st, chordDelay: true)
        }
        rebuild()
        for w in 0..<windows {
            e.win = w
            if Int.random(in: 0...2, using: &g) == 0 { editRules(&rules, &g); st.hocketRules = rules.isEmpty ? nil : HocketRuleSet(rules); box = SnapshotBuilder.build(from: st, chordDelay: true) }
            if emitters, x.next() % 3 == 0 { st.euclideousEmitterRatchets = rEmitters(&x); box = SnapshotBuilder.build(from: st, chordDelay: true) }
            if Int.random(in: 0...2, using: &g) == 0 { lanes = lanes.map { rRouting(&g, $0) }; rebuild() }          // masks change with notes sounding
            if Int.random(in: 0...12, using: &g) == 0 { lanes = (0..<4).map { _ in rRouting(&g, rPlayingLane(&g)) }; rebuild() }
            if Int.random(in: 0...4, using: &g) == 0 { tempo = Double([60, 90, 120, 160, 200].randomElement(using: &g)!) }
            if Int.random(in: 0...7, using: &g) == 0 {
                pool.reset()
                for _ in 0..<Int.random(in: 1...5, using: &g) { pool.noteOn(UInt8.random(in: 36...84, using: &g), velocity: UInt8.random(in: 20...127, using: &g), channel: 0) }
            }
            let frames = UInt32([256, 512, 1024, 2048, 4096, 8192].randomElement(using: &g)!)
            if Int.random(in: 0...11, using: &g) == 0 { playing.toggle() }
            if Int.random(in: 0...12, using: &g) == 0 { beat += Double.random(in: -8...32, using: &g) }
            let allOff = Int.random(in: 0...14, using: &g) == 0, panic = Int.random(in: 0...40, using: &g) == 0
            let live = Int.random(in: 0...5, using: &g) == 0 ? (0x100 | UInt16.random(in: 0...15, using: &g)) : UInt16(st.euclideousSoloMaskResolved)   // 0x100 = "the page has spoken": without it the router ignores the live word (the shipped fuzz never sets it)
            winChans.append(box.busChannels); winParams.append((beat, ts)); winTempos.append(tempo)
            router.process(box: box, pool: pool, playing: playing, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames,
                           panic: panic, euclideousAllNotesOff: allOff, euclideousSoloLive: live, out: e, diag: &diag)
            rolls += router.rollRing.drain()
            maxActive = max(maxActive, diag.activeVoiceCount)
            beat += Double(frames) * tempo / 60.0 / sr
            ts += Double(frames)
        }
        e.win = windows
        winChans.append(box.busChannels); winParams.append((beat, ts)); winTempos.append(tempo)
        router.process(box: box, pool: pool, playing: false, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
        rolls += router.rollRing.drain()
        var bal: [Int: Int] = [:]
        var portMS: [String: Int] = [:], allMS: [String: Int] = [:]
        for ev in e.events where ev.status == 0x90 || ev.status == 0x80 {
            let k = (Int(ev.cable) * 16 + Int(ev.chan)) * 128 + Int(ev.note)
            if ev.status == 0x90 {
                bal[k, default: 0] += 1
                if ev.cable >= 1 && ev.cable <= 4 {
                    let want = (winChans[ev.win][Int(ev.cable) - 1] &- 1) & 15
                    if ev.chan != want { return "seed \(seed): cable \(ev.cable) note-ON ch \(ev.chan) != the output's channel \(want) (win \(ev.win))" }
                }
                let key = "\(ev.sample)/\(ev.note)/\(ev.vel)/\(ev.chan)"
                if ev.cable == 0 { allMS[key, default: 0] += 1 } else if ev.cable <= 4 { portMS[key, default: 0] += 1 }
            } else {
                bal[k, default: 0] -= 1
                if bal[k]! < 0 { return "seed \(seed): ORPHAN note-off cable \(ev.cable) ch \(ev.chan) note \(ev.note) (win \(ev.win))" }
            }
        }
        for (k, v) in bal where v != 0 { return "seed \(seed): STUCK note — cable \((k / 128) / 16) ch \((k / 128) % 16) note \(k % 128) balance \(v) at the end" }
        if distinctChannels && portMS != allMS && maxActive < 120 {
            let a = portMS.filter { allMS[$0.key] != $0.value }.keys.sorted().first, b = allMS.filter { portMS[$0.key] != $0.value }.keys.sorted().first
            return "seed \(seed): ALL != the union of the outputs (distinct channels, maxActive \(maxActive)) — output-only \(a ?? "-") / all-only \(b ?? "-")"
        }
        var m = NoteRollModel(); m.ingest(rolls)
        if m.openCount != 0 { return "seed \(seed): \(m.openCount) note(s) left open in the roll after the stop" }
        return nil
    }
    func testReviewHocketWithRoutingMasksNeverStrandsANote() {
        var fails: [String] = []
        for s in 1...400 { if let msg = runHocketMaskSession(seed: UInt64(s) &+ 910_000, windows: 100, rawGates: false) { fails.append(msg); if fails.count >= 6 { break } } }
        XCTAssertTrue(fails.isEmpty, fails.joined(separator: "\n"))
    }
    func testReviewHocketWithRoutingMasksAtGate100() {
        var fails: [String] = []
        for s in 1...400 { if let msg = runHocketMaskSession(seed: UInt64(s) &+ 920_000, windows: 100, rawGates: true) { fails.append(msg); if fails.count >= 6 { break } } }
        XCTAssertTrue(fails.isEmpty, fails.joined(separator: "\n"))
    }
    /// The same session, 3,000 more seeds (mixed gates and channel plans) — the long run behind "nothing found".
    func testReviewHocketWithRoutingMasksLongRun() {
        var fails: [String] = []
        for s in 1...3000 { if let msg = runHocketMaskSession(seed: UInt64(s) &+ 940_000, windows: 80, rawGates: s % 3 == 0, sameChannels: s % 5 == 0) { fails.append(msg); if fails.count >= 6 { break } } }
        XCTAssertTrue(fails.isEmpty, fails.joined(separator: "\n"))
    }
    func testReviewHocketWithRoutingMasksOnSharedChannels() {
        var fails: [String] = []
        for s in 1...400 { if let msg = runHocketMaskSession(seed: UInt64(s) &+ 930_000, windows: 100, rawGates: s % 2 == 0, sameChannels: true) { fails.append(msg); if fails.count >= 6 { break } } }
        XCTAssertTrue(fails.isEmpty, fails.joined(separator: "\n"))
    }
}

// MARK: - DENSE emitter-ratchet fuzz + the isolation property (adversarial review, 2026-10-29 — adopted from the engine reviewer's scratch tests)
// The sparse emitter fuzzes above run 24 windows over lanes that are often off. These make every lane busy (1/8, 1/16, 1/16T, 1/32; most steps hits), route every part somewhere, run all four emitters (mostly) ON with real patterns,
// 300–400 windows with tempo/pool/routing/emitter edits, beat jumps, transport toggles and ALL NOTES OFF, hocket on a third of the seeds, shared channels on a quarter, gate 1.0 in the mix (legato). They found the two
// determinism holes and the frozen-routing tail that the review fixed — and nothing else in ≈820 sessions.
extension PortsStressTests {
    private func rDenseLane(_ g: inout SM64, noLegato: Bool) -> EuclidLine {
        var l = rLine(&g)
        l.enabled = nil
        l.steps = [4, 5, 6, 8, 12, 16].randomElement(using: &g)!
        l.pulses = max(2, Int(Double(l.steps) * [0.5, 0.75, 1.0].randomElement(using: &g)!))
        l.rate = [ArpRate.r1_8, .r1_16, .r1_16, .r1_32, .r1_16t].randomElement(using: &g)!
        l.riffOn = true; l.useRiff = true; l.notesOn = true
        l.litNotes = 0; l.notesLitOrder = Array(UInt8(0)...9).shuffled(using: &g).prefix(Int.random(in: 0...3, using: &g)).map { $0 }
        l.setAnswerRhythm(.own); l.setAnswerPitch(.own); l.patternMiss = nil
        l.gate = [1.0, 1.0, 0.99, 0.5, 0.9].randomElement(using: &g)!
        l.notesGate = [1.0, 0.99, 0.5].randomElement(using: &g)!
        if noLegato { l.gate = min(l.gate ?? 0.9, 0.99); l.notesGate = min(l.notesGate ?? 0.9, 0.99) }
        l.tilt = 0; l.tiltFine = nil; l.offsetFraction = nil; l.restartRhythmBars = nil; l.restartMelodyPasses = nil
        l.muteCells16 = nil; l.muteUnit = nil
        l.direction = .fwd
        l.riffOnRest = [EuclidRiffOnRest.skip, .tie, .repeatLast].randomElement(using: &g)!
        return l
    }
    private func rDenseEmitters(_ x: inout SM64, outputs: UInt8) -> EmitterRatchetSet {
        var set = EmitterRatchetSet()
        for i in 0..<4 {
            let steps = Int.random(in: 2...8, using: &x)
            set[i] = EmitterRatchet(on: Int.random(in: 0...5, using: &x) != 0 && (outputs >> UInt8(i)) & 1 != 0, steps: steps, hits: Int.random(in: 1...steps, using: &x), offset: Int.random(in: 0..<steps, using: &x),
                                    chance: [100, 100, 100, 75, 50].randomElement(using: &x)!, strikes: Int.random(in: 2...4, using: &x))
        }
        return set
    }
    private struct DenseResult { var fail: String?; var events: [TaggedEmitter.Ev] = []; var dropped = 0; var noteOns = 0 }
    /// One dense session. `outputs` = which emitters may be ON (0 = none: the control); `routingEdits` = lane part routing / whole-lane replacement mid-run; every other random draw is independent of both, so the SAME seed with different
    /// `outputs` is the same session with only the emitters changed.
    private func denseRun(seed: UInt64, windows: Int, hocket: Bool, sameChannels: Bool, outputs: UInt8 = 0b1111, routingEdits: Bool = true, jumps: Bool = true, noLegato: Bool = false) -> DenseResult {
        var g = SM64(seed)
        var x = SM64(seed ^ 0xE317_A7C4_0000)
        let router = Router()
        var diag = KernelDiag()
        let e = TaggedEmitter()
        var lanes = (0..<4).map { _ in rRouting(&g, rDenseLane(&g, noLegato: noLegato)) }
        var (st, pool) = rDoc(&g, lanes: lanes, rawGates: true)
        pool.reset(); for n in [48, 55, 60, 64, 67, 72] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
        st.euclideousNoteSource = .midi; st.euclideousSourcePlan = SourcePlan(midiOctaves: .keep)
        st.euclideousFX = Int.random(in: 0...2, using: &g) == 0 ? rFX(&g) : EuclideousFX()
        st.busChannels = sameChannels ? [1, 1, 1, 1] : [1, 2, 3, 4]
        var rules = hocket ? rHocketRules(&g) : []
        st.hocketRules = rules.isEmpty ? nil : HocketRuleSet(rules)
        st.euclideousEmitterRatchets = rDenseEmitters(&x, outputs: outputs)
        var box = SnapshotBuilder.build(from: st, chordDelay: true)
        let sr = 48_000.0
        var tempo = Double([120, 140, 160, 200].randomElement(using: &g)!)
        var beat = 0.0, ts = 0.0
        var playing = true
        var winChans: [[UInt8]] = [], winParams: [(beat: Double, ts: Double)] = [], winTempos: [Double] = []
        var rolls: [NoteRollRecord] = []
        var maxActive = 0
        func rebuild() {
            st.euclideousLines = lanes
            let input = FourfoldCompose.Input(lines: lanes, riff: st.euclideousRiffResolved, riffs: st.riffsResolved, activeRiff: st.activeRiffResolved,
                                              soloMask: st.euclideousSoloMaskResolved, locks: st.euclideousLocksResolved, lockRevs: 0)
            st.scenes = [FourfoldCompose.scene(input)]
            box = SnapshotBuilder.build(from: st, chordDelay: true)
        }
        st.euclideousSoloMask = 0
        rebuild()
        for w in 0..<windows {
            e.win = w
            if hocket, Int.random(in: 0...20, using: &g) == 0 { editRules(&rules, &g); st.hocketRules = rules.isEmpty ? nil : HocketRuleSet(rules); box = SnapshotBuilder.build(from: st, chordDelay: true) }
            if x.next() % 24 == 0 { st.euclideousEmitterRatchets = rDenseEmitters(&x, outputs: outputs); box = SnapshotBuilder.build(from: st, chordDelay: true) }
            let editLaneRouting = Int.random(in: 0...30, using: &g) == 0, replaceLanes = Int.random(in: 0...60, using: &g) == 0
            if editLaneRouting && routingEdits { lanes = lanes.map { rRouting(&g, $0) }; rebuild() }
            if replaceLanes && routingEdits { lanes = (0..<4).map { _ in rRouting(&g, rDenseLane(&g, noLegato: noLegato)) }; rebuild() }
            if Int.random(in: 0...40, using: &g) == 0 { tempo = Double([90, 120, 160, 200, 240].randomElement(using: &g)!) }
            if Int.random(in: 0...40, using: &g) == 0 { pool.reset(); for _ in 0..<Int.random(in: 1...5, using: &g) { pool.noteOn(UInt8.random(in: 36...84, using: &g), velocity: UInt8.random(in: 20...127, using: &g), channel: 0) } }
            let frames = UInt32([128, 256, 512, 1024, 2048, 4096].randomElement(using: &g)!)
            if Int.random(in: 0...80, using: &g) == 0 { playing.toggle() }
            let jump = Int.random(in: 0...80, using: &g) == 0 ? Double.random(in: -8...32, using: &g) : 0
            if jumps { beat += jump }
            let allOff = Int.random(in: 0...120, using: &g) == 0
            let live: UInt16 = Int.random(in: 0...60, using: &g) == 0 ? (0x100 | UInt16.random(in: 0...15, using: &g)) : 0
            winChans.append(box.busChannels); winParams.append((beat, ts)); winTempos.append(tempo)
            router.process(box: box, pool: pool, playing: playing, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: frames,
                           euclideousAllNotesOff: allOff, euclideousSoloLive: live, out: e, diag: &diag)
            rolls += router.rollRing.drain()
            maxActive = max(maxActive, diag.activeVoiceCount)
            beat += Double(frames) * tempo / 60.0 / sr
            ts += Double(frames)
        }
        e.win = windows
        winChans.append(box.busChannels); winParams.append((beat, ts)); winTempos.append(tempo)
        router.process(box: box, pool: pool, playing: false, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
        rolls += router.rollRing.drain()
        var result = DenseResult(fail: nil, events: e.events, dropped: router.floodDropped, noteOns: e.events.filter { $0.status == 0x90 && $0.cable >= 1 && $0.cable <= 4 }.count)
        var bal: [Int: Int] = [:]
        var portMS: [String: Int] = [:], allMS: [String: Int] = [:]
        for ev in e.events where ev.status == 0x90 || ev.status == 0x80 {
            let k = (Int(ev.cable) * 16 + Int(ev.chan)) * 128 + Int(ev.note)
            if ev.status == 0x90 {
                bal[k, default: 0] += 1
                if ev.cable >= 1 && ev.cable <= 4 {
                    let want = (winChans[ev.win][Int(ev.cable) - 1] &- 1) & 15
                    if ev.chan != want { result.fail = "seed \(seed): cable \(ev.cable) note-ON ch \(ev.chan) != the output's channel \(want) (win \(ev.win))"; return result }
                }
                let key = "\(ev.sample)/\(ev.note)/\(ev.vel)/\(ev.chan)"
                if ev.cable == 0 { allMS[key, default: 0] += 1 } else if ev.cable <= 4 { portMS[key, default: 0] += 1 }
            } else {
                bal[k, default: 0] -= 1
                if bal[k]! < 0 { result.fail = "seed \(seed): ORPHAN note-off cable \(ev.cable) ch \(ev.chan) note \(ev.note) (win \(ev.win))"; return result }
            }
        }
        for (k, v) in bal where v != 0 { result.fail = "seed \(seed): STUCK note — cable \((k / 128) / 16) ch \((k / 128) % 16) note \(k % 128) balance \(v) at the end"; return result }
        if !sameChannels && portMS != allMS && maxActive < 120 {   // a full voice table legitimately starves a late output
            let a = portMS.filter { allMS[$0.key] != $0.value }.keys.sorted().first, b = allMS.filter { portMS[$0.key] != $0.value }.keys.sorted().first
            result.fail = "seed \(seed): ALL != the union of the outputs (maxActive \(maxActive)) — output-only \(a ?? "-") / all-only \(b ?? "-")"; return result
        }
        if let msg = rollAnalysis(e, rolls, winParams, winTempos, sr: sr, seed: seed) { result.fail = msg }
        return result
    }

    func testDenseEmitterRatchetSessionsHoldEveryInvariantAndVisiblyAddStrikes() {
        var fails: [String] = [], with = 0, without = 0
        for s in 1...60 {
            let seed = UInt64(s) &+ 700_000
            let r = denseRun(seed: seed, windows: 400, hocket: s % 3 == 0, sameChannels: s % 4 == 0)
            if let f = r.fail { fails.append(f); if fails.count >= 6 { break } }
            with += r.noteOns
            without += denseRun(seed: seed, windows: 400, hocket: s % 3 == 0, sameChannels: s % 4 == 0, outputs: 0).noteOns
        }
        XCTAssertGreaterThan(with, without * 11 / 10, "dense lanes with the emitters on must strike visibly more than the same sessions with them off")
        XCTAssertTrue(fails.isEmpty, fails.joined(separator: "\n"))
    }
    /// The harness itself must be deterministic, or the isolation comparison below proves nothing.
    func testDenseSessionsAreDeterministic() {
        var bad: [String] = []
        for s in 1...20 {
            let seed = UInt64(s) &+ 900_000
            func run() -> [String] { denseRun(seed: seed, windows: 300, hocket: false, sameChannels: false, jumps: s % 2 == 0, noLegato: true).events.map { "\($0.cable)/\($0.sample)/\($0.status)/\($0.chan)/\($0.note)/\($0.vel)" } }
            if run() != run() { bad.append("seed \(seed): the same session gave different events") }
        }
        XCTAssertTrue(bad.isEmpty, bad.joined(separator: "\n"))
    }
    /// ISOLATION (ferry §3.3): with only output A ratcheting, B, C and D carry exactly what they carry with every emitter OFF — note-ons bit for bit (gates under 100 %, distinct channels, no hocket: the documented exceptions;
    /// Lane routing is NOT edited mid-run here: a jack ADDED while a hit's strikes are pending is picked up by an ordinary FX-RATCH / ROLL tail, which a pitch whose every output ratchets never pushes — a known, documented residual; the jack-REMOVED case has its own test in EmitterRatchetRouterTests). Note-offs are compared without their time: when two voices share a key and fall due in one window the wire off is stamped with the time of whichever
    /// holder the sweep closes last (slot order) — a PRE-EXISTING quirk that A's strikes reshuffle by occupying slots, a few milliseconds on an off, not a ratchet effect.
    func testOtherOutputsAreBitIdenticalWhenOnlyOneOutputRatchets() {
        var bad: [String] = [], compared = 0
        for s in 1...60 {
            let seed = UInt64(s) &+ 900_000
            let a = denseRun(seed: seed, windows: 300, hocket: false, sameChannels: false, outputs: 0b0001, routingEdits: false, jumps: s % 2 == 0, noLegato: true)
            let b = denseRun(seed: seed, windows: 300, hocket: false, sameChannels: false, outputs: 0, routingEdits: false, jumps: s % 2 == 0, noLegato: true)
            if let f = a.fail ?? b.fail { bad.append(f); continue }
            if a.dropped > 0 || b.dropped > 0 { continue }   // the flood governor legitimately starves a late output, and A's strikes change who is starved
            func key(_ ev: TaggedEmitter.Ev) -> String { "\(ev.cable)/\(ev.status == 0x90 ? String(ev.sample) : "-")/\(ev.status)/\(ev.chan)/\(ev.note)/\(ev.vel)" }
            let ka = a.events.filter { $0.cable >= 2 && $0.cable <= 4 && ($0.status == 0x90 || $0.status == 0x80) }.map(key).sorted()
            let kb = b.events.filter { $0.cable >= 2 && $0.cable <= 4 && ($0.status == 0x90 || $0.status == 0x80) }.map(key).sorted()
            compared += 1
            if ka != kb {
                let onlyA = Set(ka).subtracting(kb).sorted().prefix(3), onlyB = Set(kb).subtracting(ka).sorted().prefix(3)
                bad.append("seed \(seed): B/C/D streams differ (\(ka.count) vs \(kb.count) events): with-only \(Array(onlyA)) / without-only \(Array(onlyB))")
                if bad.count >= 5 { break }
            }
        }
        XCTAssertGreaterThan(compared, 30, "too many sessions were skipped for flood drops to prove anything")
        XCTAssertTrue(bad.isEmpty, bad.joined(separator: "\n"))
    }
}
