import Foundation

// THE 41 CONTROL-FAMILY PRESETS (Paul 2026-12-14, "Please do the 41 preset table") — 28 melodic + 13 drum, one per row of the table Paul
// approved (status log "41 PRESETS"). Each one demonstrates a FAMILY of controls (its name starts with the family), so the list doubles
// as a tour of the instrument. They are APPENDED after the 22 (`EuclideousPresets.all`), so every existing factory-preset number a host
// has stored still names the same preset; `EuclideousPresets.roster` is the list the AU offers.
//
// Unlike the 22 (bare `makeInit()` + legacy fields the load normalisers fold), each of these starts from the document a NEW session holds
// (`makeInit()`, four lanes spelled out, the load normalisers run) and is then edited with the page's own writers wherever one exists
// (`PresetRoundTripTests` is the map of control → stored field). So what a builder returns is already in loaded form: loading it changes
// nothing (proved by `ExtendedPresetsTests`).
//
// The values are mine and UNHEARD (device-owed): every recipe is "the named controls, set far enough from the default to be audible".
extension EuclideousPresets {

    /// Every factory preset the AU offers: the 22, then the 41. Order is the host's preset numbering — append only.
    static let roster: [(name: String, make: () -> PluginState)] = all + extended
    /// FOURFOLD MINIS §9.5 — the ones a product lists. A Mini's are those of its mode that use nothing it hides and sound the same in it as in Fourfold with no keys held (`run.sh --mini-presets` measures both).
    static func listed(_ features: FourfoldFeatures = .current) -> [(name: String, make: () -> PluginState)] {
        if features.melodicMode && features.drumMode { return roster }
        return (features.drumMode ? extendedDrum : all + extendedMelodic).filter { !notInAMini.contains($0.name) && (features.resets || !onResets.contains($0.name)) && (features.fill || !onFill.contains($0.name)) }
    }
    /// The number a host stores for a preset: its place in Fourfold's roster, in every product.
    static func number(of name: String) -> Int? { roster.firstIndex { $0.name == name } }
    /// Left out of the Minis' lists: these use something in the ferry's 2.4…
    static let notInAMini: Set<String> = [
        "EUCLID FOLLOW", "ALT OCTAVE BARS", "ALT ECHO OUTPUT", "RATCH ROLLS", "CC RIFF FILTER", "CC HIT RAMP", "DRUM RATCH HATS",
        // …and these sound different when every lane plays chord grid 1 alone (`--mini-presets`, 2026-12-27: "DIFFERS")
        "PARALLEL FIFTH", "SCALE WALK", "EUCLID OFFSETS", "CHORD 4 AGAINST 3", "MIDI SOLO LANE",
        // …and these are built on something no control in a Mini reaches (Paul 2026-12-28: "Remove presets with unreachable controls"): coloured, borrowed and ADD9 chords…
        "COLOUR CHORDS", "STACK STRUM", "CHORD BORROWED", "HELD CHORDS",
        // …MIDI IN…
        "REHARMONIZE", "ROOT FOLLOW", "MIDI ADD COLOUR",
        // …the canon's delay, a riff's rests that hold the note, an output's painted mutes
        "CANON", "HELD RIFF", "FILL BREAK STUTTER",
    ]

    /// …and these use RESETS, which neither Mini has a tab for, or FILL, which Mini Melodic has none for (Paul 2026-12-31; Mini Drums 2027-01-01). `FourfoldProductTests` holds every listed preset to it.
    static let onResets: Set<String> = ["RESTART SHIFT", "RESET MELODY 5", "RESET CHAIN 2 1 1", "RIFF BLOCK CHORDS", "RIFF STEP DRIFT", "RIFF WINDOWS", "DRUM PASS CRASH", "DRUM POLYMETER"]
    static let onFill: Set<String> = ["FILL RUN", "FILL CLIMB", "DRUM TOM FILL", "DRUM FILL GAPS"]

    static let extendedMelodic: [(name: String, make: () -> PluginState)] = [
        ("EUCLID OFFSETS", euclidOffsets), ("EUCLID POLYMETER", euclidPolymeter), ("EUCLID FOLLOW", euclidFollow),
        ("EUCLID RATES", euclidRates), ("EUCLID INTERLOCK", euclidInterlock),
        ("RIFF BLOCK CHORDS", riffBlockChords), ("RIFF STEP DRIFT", riffStepDrift), ("RIFF WINDOWS", riffWindows), ("RIFF CHANCE", riffChance),
        ("STACK ROLES", stackRoles), ("STACK ANSWERS", stackAnswers), ("STACK STRUM", stackStrum),
        ("CHORD 4 AGAINST 3", chordFourAgainstThree), ("CHORD BORROWED", chordBorrowed), ("CHORD BY RIFF", chordByRiff),
        ("MIDI ADD COLOUR", midiAddColour), ("MIDI SOLO LANE", midiSoloLane),
        ("VEL ACCENT CYCLE", velAccentCycle), ("GATE SHORT LONG", gateShortLong),
        ("FILL CLIMB", fillClimb), ("FILL BREAK STUTTER", fillBreakStutter),
        ("ALT OCTAVE BARS", altOctaveBars), ("ALT ECHO OUTPUT", altEchoOutput),
        ("RESET MELODY 5", resetMelodyFive), ("RESET CHAIN 2 1 1", resetChain),
        ("RATCH ROLLS", ratchRolls), ("CC RIFF FILTER", ccRiffFilter), ("CC HIT RAMP", ccHitRamp),
    ]
    static let extendedDrum: [(name: String, make: () -> PluginState)] = [
        ("DRUM LIMBS", drumLimbs), ("DRUM OFFBEAT HATS", drumOffbeatHats), ("DRUM SNARE SWAP", drumSnareSwap), ("DRUM GHOST GAPS", drumGhostGaps),
        ("DRUM PASS CRASH", drumPassCrash), ("DRUM KIT ROTATION", drumKitRotation), ("DRUM SHARED KIT", drumSharedKit),
        ("DRUM ACCENT WALK", drumAccentWalk), ("DRUM GATE CHOKE", drumGateChoke), ("DRUM TOM FILL", drumTomFill), ("DRUM FILL GAPS", drumFillGaps),
        ("DRUM POLYMETER", drumPolymeter), ("DRUM RATCH HATS", drumRatchHats),
    ]
    static let extended: [(name: String, make: () -> PluginState)] = extendedMelodic + extendedDrum

    // MARK: - the starting documents

    /// The document a NEW session holds (`FourfoldAudioUnit.init`'s normalisers on `makeInit()`), the four lanes spelled out.
    private static func freshDocument() -> PluginState {
        var d = PluginState.makeInit()
        d.euclideousEnabled = true
        d.euclideousLines = d.euclideousLinesResolved
        d.normalizeSourcesAtLoad()
        d.normalizeKitFollowsAtLoad()
        d.normalizeHocketAtLoad()
        d.normalizeRiffSourcesAtLoad()
        d.normalizeEuclidFromAtLoad()
        return d
    }
    /// A melodic preset: the fresh document, its four lanes handed to `configure` beside the document, then stored and normalised once more.
    private static func melodic(_ configure: (inout PluginState, inout [EuclidLine]) -> Void) -> PluginState {
        var d = freshDocument()
        var lines = d.euclideousLinesResolved
        configure(&d, &lines)
        return finished(d, lines)
    }
    /// A drum preset: the fresh document switched to DRUM by the header switch's own writer, the four main drums on output A and the four
    /// kits on output B (the table's "share one drum output"), every kit OFF until a recipe lights a rank.
    private static func drums(_ configure: (inout PluginState, inout [EuclidLine]) -> Void) -> PluginState {
        var d = freshDocument()
        var lines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: true)
        for i in 0..<4 { lines[i].riffOutMask = outA; lines[i].notesOutMask = outB }
        configure(&d, &lines)
        return finished(d, lines)
    }
    private static func finished(_ d0: PluginState, _ lines: [EuclidLine]) -> PluginState {
        var d = d0
        d.euclideousLines = lines
        d.normalizeSourcesAtLoad()
        d.normalizeRiffSourcesAtLoad()
        d.normalizeEuclidFromAtLoad()
        d.normalizeGridChanceAtLoad()
        return d
    }

    // MARK: - small writers (each is the page's own writer, or the plain field where the page has none)

    private static let outA: UInt8 = 0b0001, outB: UInt8 = 0b0010, outC: UInt8 = 0b0100, outD: UInt8 = 0b1000
    private static func out(_ lane: Int) -> UInt8 { UInt8(1) << UInt8(lane) }

    /// EUCLID tab: STEPS, HITS and OFFSET through the sliders' own commit.
    private static func pattern(_ l: inout EuclidLine, _ hits: Int, of steps: Int, offset: Double = 0) {
        var snap = l
        euclideousSliderCommit(.steps, &l, snapshot: snap, newValue: Double(steps))
        snap = l
        euclideousSliderCommit(.hits, &l, snapshot: snap, newValue: Double(hits))
        snap = l
        euclideousSliderCommit(.offset, &l, snapshot: snap, newValue: offset)
    }
    private enum Div: Int { case whole = 0, half, quarter, eighth, sixteenth, thirtySecond }
    private enum Feel: Int { case even = 0, dot, trip }
    private static func rate(_ l: inout EuclidLine, _ d: Div, _ f: Feel = .even) { l.rate = euclideousRateFromDivisionFeel(division: d.rawValue, feel: f.rawValue) }

    /// POOL tab SOURCES: MIDI IN, CHORDS (0 = off, 1 or 2 = that grid) and KEY.
    private static func sources(_ l: inout EuclidLine, midi: Bool, chords: Int, key: Bool) {
        l.setPoolSrc(0, midi)
        l.setPoolSrc(1, chords == 1)
        l.setPoolSrc(4, chords == 2)
        l.setPoolSrc(3, key)
    }
    /// STACK tab: light these ranks (1…8), in this order.
    private static func stack(_ l: inout EuclidLine, _ ranks: [Int]) {
        if let o = EuclideousLitOrder(valid: ranks.map { UInt8($0 - 1) }) { l.setLitOrder(o) }
        l.notesOn = true
    }
    /// VELOCITY tab: MIN / MAX of a part (`second` = STACK or KIT).
    private static func vel(_ l: inout EuclidLine, second: Bool = false, min lo: Int, max hi: Int) {
        euclideousDrumVelApply(&l, kit: second, accentRow: true, value: hi)
        euclideousDrumVelApply(&l, kit: second, accentRow: false, value: lo)
    }
    private static func velWalk(_ l: inout EuclidLine, second: Bool = false, every: EuclideousDrumRiffEvery, len: Int) {
        euclideousDrumWalkApply(&l, kit: second, .every(every))
        euclideousDrumWalkApply(&l, kit: second, .length(len))
    }
    /// GATE tab: SHORT / LONG of a part.
    private static func gate(_ l: inout EuclidLine, _ part: EuclideousGatePart, short: EuclideousGateStop, long: EuclideousGateStop) {
        euclideousGateApply(&l, part: part, long: true, stop: long)
        euclideousGateApply(&l, part: part, long: false, stop: short)
    }
    private static func gateWalk(_ l: inout EuclidLine, _ part: EuclideousGatePart, every: EuclideousDrumRiffEvery, len: Int) {
        euclideousGateWalkApply(&l, part: part, .every(every))
        euclideousGateWalkApply(&l, part: part, .length(len))
    }
    /// FILL tab: arm these bars (1-based) of a `loop`-bar cycle.
    private static func fillBars(_ l: inout EuclidLine, _ armed: [Int], loop: Int) {
        var bars = l.fillBarsResolved
        for b in bars.indices { bars[b] = armed.contains(b + 1) }
        l.fillBars = bars
        l.fillLoop = UInt8(loop)
        l.fillOn = true
    }
    /// Harmony page: one grid's progression. `degrees` 0…6 = I…vii · 7 = REST · 8…11 = the borrowed rows; `colours` 0 = none · 1…6.
    private static func progression(_ d: inout PluginState, grid: Int, _ degrees: [Int], colours: [Int]? = nil, voicing: ChordVoicing = .seventh,
                                    _ more: (inout MachineParams) -> Void = { _ in }) {
        var sets = d.euclideousChordSetsResolved
        var p = sets[grid]
        p.chordsMode = .pattern
        p.chordsDegrees = degrees
        p.chordsSteps = degrees.count
        p.chordsColours = colours
        p.chordsVoicing = voicing
        p.chordsRate = .r1_1
        more(&p)
        sets[grid] = p
        d.setEuclideousChordSet(grid, p)
    }
    private static func riff(_ d: inout PluginState, _ ranks: [Int]) { d.riffs = [EuclideousRiff(steps: 8, ranks: ranks)] }

    private static let run     = [1, 2, 3, 4, 5, 6, 7, 8]
    private static let arch    = [1, 4, 6, 8, 7, 5, 3, 2]
    private static let zigzag  = [1, 6, 2, 7, 3, 8, 4, 5]
    private static let gapped  = [1, 0, 3, 0, 5, 4, 0, 2]

    /// The usual bed under a one-lane demonstration: lane 3 a half-note bass two octaves down, lane 4 silent.
    private static func bassBed(_ l: inout [EuclidLine]) {
        pattern(&l[2], 2, of: 8); rate(&l[2], .quarter); euclideousSetRiffOctave(&l[2], -1); l[2].riffLength = 1
        steady(&l[2])
        pattern(&l[3], 0, of: 8)
    }
    /// The velocity and gate GRIDS are the session's, shared by every lane: a lane that is not the demonstration gets MIN = MAX and SHORT = LONG, so
    /// a grid drawn for another lane never reaches it (an untouched lane's MIN is 1 — a level-1 cell would play it at velocity 1).
    private static func steady(_ l: inout EuclidLine, velocity v: Int = 100) {
        let drum = l.laneModeResolved == .drum
        vel(&l, min: v, max: v); vel(&l, second: true, min: v, max: v)
        gate(&l, drum ? .drum : .riff, short: .s8, long: .s8); gate(&l, drum ? .kit : .stack, short: .s8, long: .s8)
    }

    // MARK: - MELODIC · EUCLID

    /// EUCLID OFFSETS — 5 of 16 on all four lanes at OFFSET 0 / 2 / 4 / 6, KEY only, one output and one octave per lane.
    static func euclidOffsets() -> PluginState { melodic { d, l in
        for i in 0..<4 {
            pattern(&l[i], 5, of: 16, offset: Double(2 * i)); rate(&l[i], .sixteenth)
            sources(&l[i], midi: false, chords: 0, key: true)
            l[i].riffOutMask = out(i)
            euclideousSetRiffOctave(&l[i], [-1, 0, 1, 2][i])
        }
        riff(&d, arch)
        d.euclideousKeyRoot = 2; d.euclideousKeyType = .dorian
    } }

    /// EUCLID POLYMETER — 3/8, 5/8, 7/16 and 5/12, pulled back together by the ALL reset every 4 bars; an accent walk of LEN 3.
    static func euclidPolymeter() -> PluginState { melodic { d, l in
        let shapes = [(3, 8), (5, 8), (7, 16), (5, 12)]
        for i in 0..<4 {
            pattern(&l[i], shapes[i].0, of: shapes[i].1); rate(&l[i], .sixteenth)
            euclideousSetRiffOctave(&l[i], [-1, 0, 1, 1][i])
            vel(&l[i], min: 50, max: 118); velWalk(&l[i], every: .hit, len: 3)
        }
        riff(&d, run)
        d.velocityLevels = euclideousVelocityGridStored([4, 1, 2, 4, 1, 2, 4, 1])
        d.euclideousAllChain = [4]
        progression(&d, grid: 0, [0, 3, 5, 4])
    } }

    /// EUCLID FOLLOW — lanes 2–4 follow lane 1's rhythm (FROM) and riff position (riff source) at TRANS +2 / +4 / +7; every other bar up an octave (ALT).
    static func euclidFollow() -> PluginState { melodic { d, l in
        pattern(&l[0], 5, of: 8); rate(&l[0], .eighth)
        for i in 1..<4 {
            rate(&l[i], .eighth)
            l[i].euclidFrom = 0; l[i].euclidFromOffset = 0
            l[i].riffSourceLane = 0
            l[i].melodyTranspose = [0, 2, 4, 7][i]
        }
        for i in 0..<4 {
            euclideousSetRiffOctave(&l[i], 0)
            l[i].altUnit = .bar; l[i].altMainCount = 1; l[i].altAltCount = 1
            l[i].altRiff = EuclideousAltPart(octOn: true, oct: 1)
        }
        riff(&d, arch)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// EUCLID RATES — one pattern at 1/4, 1/8, 1/16 and 1/8 TRIP; the slow lane's stack rings (LET RING).
    static func euclidRates() -> PluginState { melodic { d, l in
        let rates: [(Div, Feel)] = [(.quarter, .even), (.eighth, .even), (.sixteenth, .even), (.eighth, .trip)]
        for i in 0..<4 {
            pattern(&l[i], 3, of: 8); rate(&l[i], rates[i].0, rates[i].1)
            euclideousSetRiffOctave(&l[i], [-1, 0, 1, 1][i])
        }
        stack(&l[0], [1, 3, 5]); l[0].notesRing = true; l[0].riffOn = false
        riff(&d, run)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// EUCLID INTERLOCK — lane 2 is lane 1 with FLIP HITS, lane 4 is lane 3 flipped; lanes 3–4 read backward; the pairs leave on A and B.
    static func euclidInterlock() -> PluginState { melodic { d, l in
        pattern(&l[0], 5, of: 8); pattern(&l[2], 3, of: 8)
        for i in 0..<4 { rate(&l[i], .sixteenth) }
        for i in [1, 3] { l[i].euclidFrom = i - 1; l[i].euclidFromOffset = 0; l[i].patternMiss = true }
        l[2].direction = .bkw; l[3].direction = .bkw
        l[0].riffOutMask = outA; l[1].riffOutMask = outA; l[2].riffOutMask = outB; l[3].riffOutMask = outB
        euclideousSetRiffOctave(&l[0], 0); euclideousSetRiffOctave(&l[1], 1); euclideousSetRiffOctave(&l[2], -1); euclideousSetRiffOctave(&l[3], 0)
        riff(&d, zigzag)
        progression(&d, grid: 0, [0, 4])
    } }

    // MARK: - MELODIC · RIFF

    /// RIFF BLOCK CHORDS — four lanes on ONE riff position (riff source) a third apart (TRANS); the riff restarts every 5 hits; a one-bar crescendo.
    static func riffBlockChords() -> PluginState { melodic { d, l in
        for i in 0..<4 {
            pattern(&l[i], 5, of: 8); rate(&l[i], .eighth)
            euclideousSetRiffOctave(&l[i], 0)
            if i > 0 { l[i].riffSourceLane = 0 }
            l[i].melodyTranspose = 2 * i
            vel(&l[i], min: 40, max: 120); velWalk(&l[i], every: .s8, len: 8)
        }
        l[0].restartMelodyOn = true; l[0].restartMelodyUnit = .hit; l[0].restartMelodyPasses = [5]
        riff(&d, arch)
        d.velocityLevels = euclideousVelocityGridStored([1, 1, 2, 2, 3, 3, 4, 4])
        progression(&d, grid: 0, [0, 3, 4, 0])
    } }

    /// RIFF STEP DRIFT — twin lanes advancing on HIT and on STEP, a third lane at STRIDE 3 a third up; lane 1's passes restart the others' riffs.
    static func riffStepDrift() -> PluginState { melodic { d, l in
        for i in 0..<3 { pattern(&l[i], 5, of: 8); rate(&l[i], .eighth) }
        l[1].riffAdvanceStep = true; euclideousSetRiffOctave(&l[1], 1)
        l[2].riffStride = 3; l[2].melodyTranspose = 2; euclideousSetRiffOctave(&l[2], 0)
        for i in 1..<3 { l[i].restartMelodyOn = true; l[i].restartMelodyUnit = .pass; l[i].restartMelodySource = 0; l[i].restartMelodyPasses = [2] }
        pattern(&l[3], 0, of: 8)
        riff(&d, run)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// RIFF WINDOWS — each lane loops its own 2-column window (LEN 2 at SHIFT 0 / 2 / 4 / 6); columns 5–8 sound half the time (% BY POSITION);
    /// each lane resets on a 2, 1, 1 chain (RESET LANE).
    static func riffWindows() -> PluginState { melodic { d, l in
        for i in 0..<4 {
            pattern(&l[i], [3, 5, 3, 5][i], of: 8); rate(&l[i], i < 2 ? .eighth : .sixteenth)
            euclideousSetRiffOctave(&l[i], [-1, 0, 0, 1][i])
            euclideousSetRiffLength(&l[i], 2); euclideousSetRiffShift(&l[i], 2 * i)
            l[i].restartRhythmOn = true; l[i].restartRhythmUnit = .bar; l[i].restartRhythmBars = [2, 1, 1]
            l[i].restartMelodyWithRhythm = true; l[i].restartMelodyOn = false
        }
        riff(&d, zigzag)
        d.euclideousGridChance = EuclideousGridChance(riffColumn: [100, 100, 100, 100, 50, 50, 50, 50])
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// RIFF CHANCE — the riff's top three ranks at 40 % (% BY RANK); four stack lanes at 100 / 75 / 50 / 25 % (% BY LANE).
    static func riffChance() -> PluginState { melodic { d, l in
        for i in 0..<4 {
            pattern(&l[i], [5, 3, 7, 4][i], of: [8, 8, 16, 8][i]); rate(&l[i], i == 2 ? .sixteenth : .eighth)
            euclideousSetRiffOctave(&l[i], [0, 1, 1, 0][i]); l[i].octave = [-1, 0, 0, 1][i]
            stack(&l[i], [[1, 3], [2, 4], [3, 5], [5, 8]][i])
        }
        riff(&d, arch)
        d.euclideousGridChance = EuclideousGridChance(riffRank: [100, 100, 100, 100, 100, 40, 40, 40], stackLane: [100, 75, 50, 25])
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    // MARK: - MELODIC · STACK

    /// STACK ROLES — rank 1 PEDAL, rank 3 REPEAT ×3, rank 5 RETURN, rank 8 ONCE; ORDER up then down, drifting; a held BASS.
    static func stackRoles() -> PluginState { melodic { d, l in
        pattern(&l[0], 7, of: 8); rate(&l[0], .sixteenth); l[0].riffOn = false; l[0].octave = 0
        stack(&l[0], [1, 3, 5, 8])
        l[0].setNotesRankRole(1, .pedal)
        l[0].setNotesRankRole(3, .repeats); l[0].setNotesRankRepeat(3, 3)
        l[0].setNotesRankRole(5, .returns)
        l[0].notesOrderChain = [EuclideousOrderChip(value: .up, hits: 8), EuclideousOrderChip(value: .down, hits: 8)]
        l[0].notesDriftOn = true; l[0].notesDriftStep = 1
        l[0].notesBassOn = true; l[0].notesBassMode = .hold
        pattern(&l[1], 3, of: 8); rate(&l[1], .quarter); euclideousSetRiffOctave(&l[1], 1)
        bassBed(&l)
        riff(&d, arch)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// STACK ANSWERS — the riff plays staccato on A; the stack answers only in the riff's rests and gaps (WHEN RIFF REST · GAP · FIRST), legato on B.
    static func stackAnswers() -> PluginState { melodic { d, l in
        pattern(&l[0], 8, of: 8); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 1)
        l[0].riffOutMask = outA; l[0].notesOutMask = outB
        gate(&l[0], .riff, short: .s32, long: .s32)
        stack(&l[0], [1, 3, 5]); l[0].octave = 0
        l[0].notesWhen = 0b10; l[0].notesGaps = true; l[0].notesFirst = true
        gate(&l[0], .stack, short: .next, long: .next)
        bassBed(&l); pattern(&l[1], 0, of: 16)
        riff(&d, gapped)
        progression(&d, grid: 0, [5, 3, 0, 4])
    } }

    /// STACK STRUM — four voices strummed, then two (VOICES chain), SPREAD strum, ringing to the end of each pass (LET RING).
    static func stackStrum() -> PluginState { melodic { d, l in
        pattern(&l[0], 3, of: 8); rate(&l[0], .quarter); l[0].riffOn = false; l[0].octave = 0
        stack(&l[0], [1, 3, 5, 7])
        l[0].notesVoicesChain = [EuclideousVoicesChip(value: .all, hits: 2), EuclideousVoicesChip(value: .two, hits: 2)]
        l[0].notesSpreadChain = [EuclideousSpreadChip(value: .strum, hits: 4)]
        l[0].notesRing = true
        pattern(&l[1], 5, of: 16); rate(&l[1], .sixteenth); euclideousSetRiffOctave(&l[1], 1)
        bassBed(&l)
        riff(&d, arch)
        progression(&d, grid: 0, [0, 5, 3, 4], colours: [4, 0, 4, 0], voicing: .triad)
    } }

    // MARK: - MELODIC · CHORD

    /// CHORD 4 AGAINST 3 — lanes 1–2 read CHORDS 1 (a 4-step grid), lanes 3–4 read CHORDS 2 (a 3-step grid); lane 1's stack holds a BASS.
    static func chordFourAgainstThree() -> PluginState { melodic { d, l in
        for i in 0..<4 {
            pattern(&l[i], [3, 5, 5, 7][i], of: [8, 8, 8, 16][i]); rate(&l[i], [.quarter, .eighth, .eighth, .sixteenth][i])
            sources(&l[i], midi: true, chords: i < 2 ? 1 : 2, key: false)
            euclideousSetRiffOctave(&l[i], [-1, 0, 0, 1][i])
        }
        stack(&l[0], [1, 3, 5]); l[0].octave = 0; l[0].notesBassOn = true; l[0].notesBassMode = .hold
        riff(&d, run)
        progression(&d, grid: 0, [0, 5, 3, 4])
        progression(&d, grid: 1, [0, 3, 4])
    } }

    /// CHORD BORROWED — a progression with two borrowed chords and a REST step, in D major, played as strummed stacks.
    static func chordBorrowed() -> PluginState { melodic { d, l in
        pattern(&l[0], 2, of: 8); rate(&l[0], .quarter); l[0].riffOn = false; l[0].octave = 0
        stack(&l[0], [1, 2, 3, 4])
        l[0].notesVoicesChain = [EuclideousVoicesChip(value: .all, hits: 4)]
        l[0].notesSpreadChain = [EuclideousSpreadChip(value: .strum, hits: 4)]
        pattern(&l[1], 5, of: 8); rate(&l[1], .eighth); euclideousSetRiffOctave(&l[1], 1)
        bassBed(&l)
        riff(&d, arch)
        d.euclideousKeyRoot = 2; d.euclideousKeyType = .major
        progression(&d, grid: 0, [0, 8, 3, 7, 5, 10, 4, 0])
    } }

    /// CHORD BY RIFF — the chord moves on each loop of lane 1's riff (ADVANCE RIFF) and restarts every 4 bars with the ALL reset (RESTART · HONOUR).
    static func chordByRiff() -> PluginState { melodic { d, l in
        pattern(&l[0], 5, of: 8); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 1)
        pattern(&l[1], 3, of: 8); rate(&l[1], .quarter); euclideousSetRiffOctave(&l[1], 0)
        bassBed(&l)
        riff(&d, run)
        d.euclideousAllChain = [4]
        progression(&d, grid: 0, [0, 5, 3, 4]) { p in
            p.advanceUnit = .riff; p.advanceLane = 0; p.advanceEvery = 1
            p.restartOn = true; p.restartUnit = .bar; p.restartEvery = 4
            p.honourRestarts = true
        }
    } }

    // MARK: - MELODIC · MIDI

    /// MIDI ADD COLOUR — plays from the chords; held notes JOIN the pool (MIDI ADD) and show up in the thinned top ranks (% BY RANK).
    static func midiAddColour() -> PluginState { melodic { d, l in
        for i in 0..<3 {
            pattern(&l[i], [7, 5, 2][i], of: [16, 8, 8][i]); rate(&l[i], [.sixteenth, .eighth, .quarter][i])
            sources(&l[i], midi: true, chords: 1, key: false); l[i].midiMode = .add
            euclideousSetRiffOctave(&l[i], [1, 0, -1][i])
        }
        l[2].riffLength = 1
        pattern(&l[3], 0, of: 8)
        riff(&d, run)
        d.euclideousGridChance = EuclideousGridChance(riffRank: [100, 100, 100, 100, 60, 40, 30, 20])
        progression(&d, grid: 0, [0, 5, 3, 4], voicing: .triad)
    } }

    /// MIDI SOLO LANE — lanes 1–3 play from the chords alone; lane 4, on output D, plays only what you hold (REPLACE), where you voiced it (OCTAVES KEEP).
    static func midiSoloLane() -> PluginState { melodic { d, l in
        for i in 0..<3 {
            pattern(&l[i], [5, 3, 2][i], of: 8); rate(&l[i], [.eighth, .quarter, .quarter][i])
            sources(&l[i], midi: false, chords: 1, key: false)
            euclideousSetRiffOctave(&l[i], [1, 0, -1][i])
        }
        l[2].riffLength = 1
        pattern(&l[3], 7, of: 16); rate(&l[3], .sixteenth)
        sources(&l[3], midi: true, chords: 0, key: false); l[3].midiMode = .replace
        l[3].riffOutMask = outD; euclideousSetRiffOctave(&l[3], 0)
        riff(&d, arch)
        var plan = d.sourcePlanResolved
        plan.midiOctaves = .keep
        d.euclideousSourcePlan = plan
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    // MARK: - MELODIC · VEL / GATE

    /// VEL ACCENT CYCLE — MIN 45 / MAX 122, one loud cell in three, the walk at LEN 3 on every HIT against an 8-step rhythm.
    static func velAccentCycle() -> PluginState { melodic { d, l in
        pattern(&l[0], 7, of: 8); rate(&l[0], .sixteenth); euclideousSetRiffOctave(&l[0], 1)
        vel(&l[0], min: 45, max: 122); velWalk(&l[0], every: .hit, len: 3)
        pattern(&l[1], 5, of: 8); rate(&l[1], .eighth); euclideousSetRiffOctave(&l[1], 0)
        vel(&l[1], min: 45, max: 122); velWalk(&l[1], every: .hit, len: 3)
        bassBed(&l)
        riff(&d, run)
        d.velocityLevels = euclideousVelocityGridStored([4, 1, 1, 4, 1, 1, 4, 1])
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// GATE SHORT LONG — the gate walk (LEN 5, on every HIT) swings between SHORT 1/32 and LONG NEXT, phasing against the 8-column velocity walk.
    static func gateShortLong() -> PluginState { melodic { d, l in
        pattern(&l[0], 7, of: 8); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 1)
        gate(&l[0], .riff, short: .s32, long: .next); gateWalk(&l[0], .riff, every: .hit, len: 5)
        vel(&l[0], min: 60, max: 120); velWalk(&l[0], every: .hit, len: 8)
        bassBed(&l); pattern(&l[1], 0, of: 16)
        riff(&d, arch)
        d.gateGrid = euclideousGateGridStored([1, 1, 4, 1, 4, 1, 1, 4])
        d.velocityLevels = euclideousVelocityGridStored([4, 2, 3, 2, 4, 2, 3, 1])
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    // MARK: - MELODIC · FILL

    /// FILL CLIMB — bar 4 of 4: a half-bar fill at ×2, rushing (RUSH), building (HITS BUILD), swelling (SWELL) upward (RANKS CLIMB), landing on the downbeat (LAND).
    static func fillClimb() -> PluginState { melodic { d, l in
        pattern(&l[0], 4, of: 8); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 1)
        fillBars(&l[0], [4], loop: 4)
        euclideousFillV2SegSet(.speed, 3, &l[0])      // ×2
        euclideousFillV2SegSet(.length, 1, &l[0])     // ½ bar
        l[0].fillCurve = .rush
        euclideousFillV2SegSet(.hits, 3, &l[0])       // BUILD
        l[0].fillSwell = 3
        l[0].fillRanks = 5; l[0].fillShape = .climb
        l[0].fillLand = true
        pattern(&l[1], 1, of: 8); rate(&l[1], .eighth); l[1].riffOn = false; stack(&l[1], [1, 3, 5]); l[1].octave = 0; l[1].notesRing = true
        bassBed(&l)
        riff(&d, arch)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// FILL BREAK STUTTER — bar 8 of 8 drops out (BREAK) after a quarter-bar stutter (ORDER STUTTER, NOTES PEDAL, ROLL) at 75 %; output B is muted on beat 4.
    static func fillBreakStutter() -> PluginState { melodic { d, l in
        pattern(&l[0], 5, of: 8); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 1); l[0].riffOutMask = outA
        stack(&l[0], [1, 5]); l[0].octave = 0; l[0].notesOn = false     // rank 1 is the fill's PEDAL note; the stack itself stays off
        fillBars(&l[0], [8], loop: 8)
        euclideousFillV2SegSet(.speed, 4, &l[0])      // ×4
        euclideousFillV2SegSet(.length, 0, &l[0])     // ¼ bar
        euclideousFillV2SegSet(.order, 4, &l[0])      // STUTTER
        euclideousFillV2SegSet(.notes, 2, &l[0])      // PEDAL
        l[0].fillRoll = 2
        l[0].fillChance = 75
        l[0].fillBreak = true
        pattern(&l[1], 7, of: 16); rate(&l[1], .sixteenth); euclideousSetRiffOctave(&l[1], 0); l[1].riffOutMask = outB
        bassBed(&l)
        riff(&d, zigzag)
        var mutes = (d.euclideousOutputMutes ?? EuclideousOutputMutes()).asArray
        mutes[1] = EuclideousOutputMute(cells16: 0x7777, passes: 1, muteUnit: 2)    // quarter-note cells: beat 4 of every bar silent
        d.euclideousOutputMutes = EuclideousOutputMutes(mutes)
        progression(&d, grid: 0, [0, 3, 5, 4])
    } }

    // MARK: - MELODIC · ALT

    /// ALT OCTAVE BARS — UNIT BAR, one bar MAIN then one bar ALT an octave up (OCT); the rhythm is cut back to the bar line every 3 bars.
    static func altOctaveBars() -> PluginState { melodic { d, l in
        pattern(&l[0], 7, of: 12); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 0)
        l[0].altUnit = .bar; l[0].altMainCount = 1; l[0].altAltCount = 1
        l[0].altRiff = EuclideousAltPart(octOn: true, oct: 1)
        l[0].restartRhythmOn = true; l[0].restartRhythmUnit = .bar; l[0].restartRhythmBars = [3]
        pattern(&l[1], 3, of: 8); rate(&l[1], .quarter); euclideousSetRiffOctave(&l[1], 0)
        bassBed(&l)
        riff(&d, arch)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// ALT ECHO OUTPUT — UNIT HIT: every 4th hit leaves on B instead (OUT), louder (VEL) and longer (GATE); output B ratchets ×2.
    static func altEchoOutput() -> PluginState { melodic { d, l in
        pattern(&l[0], 5, of: 8); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 1); l[0].riffOutMask = outA
        vel(&l[0], min: 80, max: 80)
        l[0].altUnit = .hit; l[0].altMainCount = 3; l[0].altAltCount = 1
        l[0].altRiff = EuclideousAltPart(outOn: true, out: outB, velOn: true, vel: 122, gateOn: true, gate: 95)
        bassBed(&l); pattern(&l[1], 0, of: 16)
        riff(&d, run)
        var r = (d.euclideousEmitterRatchets ?? EmitterRatchetSet()).asArray
        r[1] = r[1].toggledOn()
        r[1].steps = 4; r[1].hits = 4; r[1].countsBits = 0b001      // every hit on B, ×2
        d.euclideousEmitterRatchets = EmitterRatchetSet(r)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    // MARK: - MELODIC · RESET

    /// RESET MELODY 5 — the riff restarts every 5 hits (RESET MELODY · HIT) while the rhythm restarts every 3 bars (RESET RHYTHM · BAR).
    static func resetMelodyFive() -> PluginState { melodic { d, l in
        pattern(&l[0], 7, of: 12); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 1)
        l[0].restartMelodyOn = true; l[0].restartMelodyUnit = .hit; l[0].restartMelodyPasses = [5]
        l[0].restartRhythmOn = true; l[0].restartRhythmUnit = .bar; l[0].restartRhythmBars = [3]
        pattern(&l[1], 3, of: 8); rate(&l[1], .quarter); euclideousSetRiffOctave(&l[1], 0)
        bassBed(&l)
        riff(&d, run)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// RESET CHAIN 2 1 1 — lane 1's rhythm resets on a 2, 1, 1 bar chain; lanes 2–4 restart (rhythm and riff) on lane 1's passes (source squares).
    static func resetChain() -> PluginState { melodic { d, l in
        pattern(&l[0], 5, of: 12); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 0)
        l[0].restartRhythmOn = true; l[0].restartRhythmUnit = .bar; l[0].restartRhythmBars = [2, 1, 1]
        for i in 1..<4 {
            pattern(&l[i], [0, 7, 5, 3][i], of: [0, 16, 10, 7][i]); rate(&l[i], [.eighth, .sixteenth, .sixteenth, .eighth][i])
            euclideousSetRiffOctave(&l[i], [0, 1, 1, -1][i])
            l[i].restartRhythmOn = true; l[i].restartRhythmUnit = .pass; l[i].restartRhythmSource = 0; l[i].restartRhythmBars = [1]
            l[i].restartMelodyOn = true; l[i].restartMelodyUnit = .pass; l[i].restartMelodySource = 0; l[i].restartMelodyPasses = [1]
        }
        riff(&d, arch)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    // MARK: - MELODIC · RATCH / CC

    /// RATCH ROLLS — a 3-of-8 ratchet pattern on B, ×2 and ×3 at 70 %, half-step strikes fading; output A is muted every other bar.
    static func ratchRolls() -> PluginState { melodic { d, l in
        pattern(&l[0], 3, of: 8); rate(&l[0], .quarter); euclideousSetRiffOctave(&l[0], 0); l[0].riffOutMask = outA
        pattern(&l[1], 5, of: 8); rate(&l[1], .eighth); euclideousSetRiffOctave(&l[1], 1); l[1].riffOutMask = outB
        bassBed(&l); l[2].riffOutMask = outC
        riff(&d, arch)
        var r = (d.euclideousEmitterRatchets ?? EmitterRatchetSet()).asArray
        r[1] = r[1].toggledOn()
        r[1].steps = 8; r[1].hits = 3; r[1].countsBits = 0b011; r[1].chance = 70
        r[1].length = .half; r[1].bend = 30; r[1].vel = .fade; r[1].depth = 60
        d.euclideousEmitterRatchets = EmitterRatchetSet(r)
        var mutes = (d.euclideousOutputMutes ?? EuclideousOutputMutes()).asArray
        mutes[0] = EuclideousOutputMute(cells16: 0x5555, passes: 1, muteUnit: 3)    // BAR cells: bars 2, 4, 6 … silent
        d.euclideousOutputMutes = EuclideousOutputMutes(mutes)
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// CC RIFF FILTER — CC 74 on output A follows the height of lane 1's riff (VALUE RIFF, HIGH 115 / LOW 25, FROM lane 1, CURVE EXP).
    static func ccRiffFilter() -> PluginState { melodic { d, l in
        pattern(&l[0], 7, of: 8); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 0); l[0].riffOutMask = outA
        bassBed(&l); pattern(&l[1], 0, of: 16)
        riff(&d, arch)
        var ccs = d.euclideousEmitterCCs ?? EmitterCCSet()
        ccs[output: 0, slot: 0] = EmitterCC(on: true, ccNumber: 74, valueMode: .riff, high: 115, low: 25, hold: 60, ramp: 30, to: .rest, curve: .exp, passes: 1, driverLane: 1)
        d.euclideousEmitterCCs = ccs
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    /// CC HIT RAMP — CC 1 jumps on each hit and ramps to the next (VALUE HITS, HOLD, RAMP, TO NEXT); a second slot (CC 11) climbs over two passes (CLIMB).
    static func ccHitRamp() -> PluginState { melodic { d, l in
        pattern(&l[0], 3, of: 8); rate(&l[0], .eighth); euclideousSetRiffOctave(&l[0], 0); l[0].riffOutMask = outA
        bassBed(&l); pattern(&l[1], 0, of: 16)
        riff(&d, run)
        var ccs = d.euclideousEmitterCCs ?? EmitterCCSet()
        ccs[output: 0, slot: 0] = EmitterCC(on: true, ccNumber: 1, valueMode: .hits, high: 127, low: 10, hold: 10, ramp: 90, to: .next, curve: .lin, passes: 1, driverLane: 1)
        ccs[output: 0, slot: 1] = EmitterCC(on: true, ccNumber: 11, valueMode: .climb, high: 127, low: 40, hold: 100, ramp: 0, to: .rest, curve: .lin, passes: 2, driverLane: 1)
        d.euclideousEmitterCCs = ccs
        progression(&d, grid: 0, [0, 5, 3, 4])
    } }

    // MARK: - DRUM
    // The General MIDI kit every drum lane starts with — ranks 1…8 = 36 kick · 37 rim · 38 snare · 39 clap · 42 closed hat · 44 pedal hat · 46 open hat · 49 crash.

    /// The four limbs most drum recipes share: kick four-on-the-floor, snare on 2 and 4, eighth-note closed hats, a sparse clap. Every kit is silent
    /// (no rank lit) until the recipe lights one.
    private static func limbs(_ l: inout [EuclidLine]) {
        pattern(&l[0], 4, of: 16); pattern(&l[1], 2, of: 16, offset: 4); pattern(&l[2], 8, of: 16); pattern(&l[3], 3, of: 16, offset: 2)
        for i in 0..<4 { rate(&l[i], .sixteenth) }
    }
    /// KIT tab: light these kit ranks (1…8) through the one lit writer, with MAX raised first so none is dropped.
    private static func kit(_ l: inout EuclidLine, lane: Int, _ ranks: [Int]) {
        euclideousKitSetMax(&l, lane: lane, template: nil, max: max(ranks.count, EuclidLine.kitMaxDefault))
        for r in ranks { euclideousDrumToggleLit(&l, lane: lane, template: nil, rank: r) }
    }
    /// KIT tab: SWAP | LAYER, what the kit counts, and PICK n of m at an OFFSET.
    private static func pick(_ l: inout EuclidLine, _ mode: EuclideousSwapMode, on count: EuclideousSwapCount = .hits, _ n: Int, of m: Int, offset: Int = 0) {
        l.swapMode = mode; l.swapCount = count
        l.swapOf = UInt8(m); l.swapHits = UInt8(n); l.swapOffset = UInt8(offset)
    }

    /// DRUM LIMBS — kick, snare, hat and clap as four limbs on A; each lane's kit LAYERS a second drum on 3 of every 7 hits, on B.
    static func drumLimbs() -> PluginState { drums { _, l in
        limbs(&l)
        l[0].drumNote = 36; l[1].drumNote = 38; l[2].drumNote = 42; l[3].drumNote = 39
        for i in 0..<4 { kit(&l[i], lane: i, [[2], [4], [7], [6]][i]); pick(&l[i], .layer, 3, of: 7) }
    } }

    /// DRUM OFFBEAT HATS — a four-on-the-floor kick whose kit hat is LAYERed on every hit and DELAYed two steps, landing on the offbeats.
    static func drumOffbeatHats() -> PluginState { drums { _, l in
        limbs(&l); pattern(&l[2], 0, of: 16)
        kit(&l[0], lane: 0, [5]); pick(&l[0], .layer, 1, of: 1); l[0].swapDelay = 2
    } }

    /// DRUM SNARE SWAP — the snare REPLACES every 4th kick (SWAP, PICK 1 of 4, OFFSET 3); the kit's drums are trimmed from −30 to +20.
    static func drumSnareSwap() -> PluginState { drums { _, l in
        limbs(&l); pattern(&l[1], 0, of: 16)
        pattern(&l[0], 7, of: 16)
        kit(&l[0], lane: 0, [3]); pick(&l[0], .swap, 1, of: 4, offset: 3)
        for slot in 0..<8 { l = euclideousDrumEditKitTrim(l, lane: 0, slot: slot, trim: [-30, -20, 20, -10, 0, 5, 10, 15][slot]) }
    } }

    /// DRUM GHOST GAPS — ghost snares in the snare lane's RESTS (ON MISSES, PICK 3 of 7), at velocity 20–50 on a 3-hit kit walk.
    static func drumGhostGaps() -> PluginState { drums { d, l in
        limbs(&l)
        for i in 0..<4 { steady(&l[i], velocity: 110) }
        kit(&l[1], lane: 1, [3]); pick(&l[1], .layer, on: .misses, 3, of: 7)
        vel(&l[1], second: true, min: 20, max: 50); velWalk(&l[1], second: true, every: .hit, len: 3)
        d.velocityLevels = euclideousVelocityGridStored([4, 2, 1, 4, 2, 1, 4, 2])
    } }

    /// DRUM PASS CRASH — a crash takes the LAST hit of every 4th pass of the kick (ON PASSES · LAST, PICK 1 of 4); RESET KIT restarts the count every 2 bars.
    static func drumPassCrash() -> PluginState { drums { _, l in
        limbs(&l)
        kit(&l[0], lane: 0, [8]); pick(&l[0], .layer, on: .passes, 1, of: 4, offset: 3)
        l[0].swapPassFirst = false; l[0].swapPassMid = false; l[0].swapPassLast = true
        l[0].restartMelodyOn = true; l[0].restartMelodyUnit = .bar; l[0].restartMelodyPasses = [2]
    } }

    /// DRUM KIT ROTATION — the hat lane's kit holds two toms on three ranks (45 · 47 · 45), so the low tom plays twice a round (ORDER up), swapped in on every other hit.
    static func drumKitRotation() -> PluginState { drums { _, l in
        limbs(&l)
        for (slot, note) in [(0, UInt8(45)), (1, 47), (2, 45)] { l = euclideousDrumEditKitNote(l, lane: 2, slot: slot, note: note) }
        kit(&l[2], lane: 2, [1, 2, 3]); pick(&l[2], .swap, 1, of: 2, offset: 1)
        l[2].notesOrderChain = [EuclideousOrderChip(value: .up, hits: 3)]
    } }

    /// DRUM SHARED KIT — lanes 2–4 use lane 1's kit (KIT follows LANE 1); each LAYERs a different kit drum on one hit in five, at its own OFFSET.
    static func drumSharedKit() -> PluginState { drums { _, l in
        limbs(&l)
        kit(&l[0], lane: 0, [2]); pick(&l[0], .layer, 1, of: 5)
        for i in 1..<4 { l = euclideousDrumChooseKitLink(l, lane: i, to: 0) }
        for i in 1..<4 { kit(&l[i], lane: i, [[2], [4], [7], [8]][i]); pick(&l[i], .layer, 1, of: 5, offset: i) }
    } }

    /// DRUM ACCENT WALK — the main drums accent on a 3-hit walk (DRUM MIN 55 / MAX 122); the kits swell over a bar-long walk.
    static func drumAccentWalk() -> PluginState { drums { d, l in
        limbs(&l)
        for i in 0..<4 {
            vel(&l[i], min: 55, max: 122); velWalk(&l[i], every: .hit, len: 3)
            vel(&l[i], second: true, min: 30, max: 110); velWalk(&l[i], second: true, every: .s8, len: 8)
        }
        kit(&l[2], lane: 2, [7]); pick(&l[2], .layer, 3, of: 8)
        kit(&l[1], lane: 1, [4]); pick(&l[1], .layer, 1, of: 2)
        d.velocityLevels = euclideousVelocityGridStored([4, 1, 2, 4, 1, 2, 3, 4])
    } }

    /// DRUM GATE CHOKE — closed hats at 1/64T, the kit's open hat held to NEXT — for samplers that follow note length.
    static func drumGateChoke() -> PluginState { drums { _, l in
        limbs(&l)
        gate(&l[2], .drum, short: .s64t, long: .s64t)
        kit(&l[2], lane: 2, [7]); pick(&l[2], .swap, 1, of: 4, offset: 3)
        gate(&l[2], .kit, short: .next, long: .next)
    } }

    /// DRUM TOM FILL — bar 4 of 4 on the snare lane: a RUN down four toms on the kit output at ×2, a crash on LAND.
    static func drumTomFill() -> PluginState { drums { _, l in
        limbs(&l)
        fillBars(&l[1], [4], loop: 4)
        euclideousFillV2SegSet(.speed, 3, &l[1])      // ×2
        euclideousFillV2SegSet(.length, 1, &l[1])     // ½ bar
        l[1].fillDrumOrder = .run
        l[1].fillPool = [50, 48, 45, 41]
        l[1].fillPoolSource = [.kit, .kit, .kit, .kit]
        l[1].fillLand = true; l[1].fillLandNote = 49; l[1].fillLandSource = .kit
    } }

    /// DRUM FILL GAPS — bar 4 of 4 on the hat lane: the hat stays on its own hits while two fill drums rush into the gaps (ORDER GAPS, RUSH, SWELL), 75 % of the time, ending in a BREAK.
    static func drumFillGaps() -> PluginState { drums { _, l in
        limbs(&l)
        fillBars(&l[2], [4], loop: 4)
        euclideousFillV2SegSet(.speed, 3, &l[2])      // ×2
        l[2].fillDrumOrder = .gaps
        l[2].fillCurve = .rush
        l[2].fillSwell = 2
        l[2].fillBreak = true
        l[2].fillChance = 75
        l[2].fillPool = [37, 39, 45, 47]
        l[2].fillPoolSource = [.drum, .drum, .kit, .kit]
        euclideousFillPoolToggle(&l[2], row: 1); euclideousFillPoolToggle(&l[2], row: 3)   // two of the four fill drums put out: one DRUM-side (37), one KIT-side (45) stay
    } }

    /// DRUM POLYMETER — the four limbs at 3/8, 5/8, 7/16 and 5/12, reset every 4 bars (ALL); each kit's count restarts with it (RESET KIT).
    static func drumPolymeter() -> PluginState { drums { d, l in
        let shapes = [(3, 8), (5, 8), (7, 16), (5, 12)]
        for i in 0..<4 {
            pattern(&l[i], shapes[i].0, of: shapes[i].1); rate(&l[i], .sixteenth)
            kit(&l[i], lane: i, [[2], [4], [7], [6]][i]); pick(&l[i], .layer, 1, of: 3)
            l[i].restartMelodyOn = true; l[i].restartMelodyUnit = .bar; l[i].restartMelodyPasses = [4]
        }
        d.euclideousAllChain = [4]
    } }

    /// DRUM RATCH HATS — the hat lane's kit hats leave on B and ratchet ×2 and ×3 there; B is muted on bar 4; the kit's drums are trimmed.
    static func drumRatchHats() -> PluginState { drums { d, l in
        limbs(&l); pattern(&l[2], 4, of: 16, offset: 2)
        kit(&l[2], lane: 2, [5, 7]); pick(&l[2], .layer, 1, of: 1)
        for slot in 0..<8 { l = euclideousDrumEditKitTrim(l, lane: 2, slot: slot, trim: [0, 0, 0, 0, -15, 0, 10, 0][slot]) }
        var r = (d.euclideousEmitterRatchets ?? EmitterRatchetSet()).asArray
        r[1] = r[1].toggledOn()
        r[1].steps = 8; r[1].hits = 3; r[1].countsBits = 0b011
        d.euclideousEmitterRatchets = EmitterRatchetSet(r)
        var mutes = (d.euclideousOutputMutes ?? EuclideousOutputMutes()).asArray
        mutes[1] = EuclideousOutputMute(cells16: 0x7777, passes: 1, muteUnit: 3)    // BAR cells: bar 4 of every 4 silent
        d.euclideousOutputMutes = EuclideousOutputMutes(mutes)
    } }
}
