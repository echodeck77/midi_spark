//  PresetRoundTripTests.swift
//  "Does every control a user can set survive a preset save and load?"
//
//  Three documents are built the way the page builds them (the model's own setters wherever one exists), each with every STORED control of the
//  user guide's "Control reference" moved to a legal, NON-default value:
//    · MELODIC          — a melodic session;
//    · MELODIC, VARIANT — the same session with the mutually exclusive alternatives (LATCH instead of HOLD, RESET LANE instead of RESET RHYTHM +
//                         RESET MELODY, grid chance on the OTHER axis of each grid);
//    · DRUM             — a drum session (the DRUM / KIT controls; the controls both modes share are proved once, in MELODIC).
//  Each is saved and loaded exactly as a user preset is — `PresetStore.encode` then `PresetStore.decode`, load-time normalisers included — and then
//  checked CONTROL BY CONTROL from a table of (the control's name in the guide, the model field(s) behind it):
//    1. the value before the save differs from the fresh document's (the test really moved the control), and
//    2. the value after the load equals the value before the save.
//  A failure names the control. One whole-document assertion per document (`decoded == original`) is a separate test, so anything OUTSIDE the table
//  that fails to round-trip shows up on its own line, with the differing fields listed.
//
//  The starting point is the document a fresh instance really holds: `PluginState.makeInit()` with the lanes spelled out and the five normalisers
//  `FourfoldAudioUnit.init` runs on it (FourfoldAudioUnit.swift:465-469). A bare `makeInit()` is NOT a document a user can save: its source plan is
//  still the legacy one, and `normalizeSourcesAtLoad` would fold every lane's chips on the first load.
//
//  Not preset controls, left out on purpose: the MIX panel / NUDGE, the settings sheet (MIDI IN channels, all-notes-off, output channels, host stop,
//  same-note gap, min note), tempo, and everything view-only.

import XCTest

final class PresetRoundTripTests: XCTestCase {

    // MARK: - the table's row

    /// One document, flattened once: every stored field of the document and of each lane, by name (`Mirror`), beside the document itself for the
    /// rows that read inside a nested value.
    private struct View {
        let doc: PluginState
        let docFields: [String: String]
        let laneFields: [[String: String]]
        init(_ d: PluginState) {
            doc = d
            docFields = PresetRoundTripTests.storedFields(d)
            laneFields = (d.euclideousLines ?? []).map { PresetRoundTripTests.storedFields($0) }
        }
    }
    /// A control as the user guide names it, the stored field(s) behind it, and how to read them off a document (one string per lane / output / grid).
    private struct Control {
        let name: String
        let fields: String
        let read: (View) -> [String]
    }
    private struct Scenario {
        let name: String
        let document: PluginState
        let baseline: PluginState
        let controls: [Control]
    }
    private static let noSuchField = "<<NO STORED FIELD OF THIS NAME>>"

    private static func storedFields(_ subject: Any) -> [String: String] {
        var out: [String: String] = [:]
        for c in Mirror(reflecting: subject).children { if let l = c.label { out[l] = String(describing: c.value) } }
        return out
    }
    /// A per-lane control: the named stored `EuclidLine` fields, read on all four lanes.
    private static func lane(_ name: String, _ fields: String...) -> Control {
        Control(name: name, fields: "EuclidLine." + fields.joined(separator: ", ")) { v in
            v.laneFields.enumerated().map { i, m in "lane \(i + 1): " + fields.map { "\($0)=\(m[$0] ?? noSuchField)" }.joined(separator: " ") }
        }
    }
    /// A per-lane control read INSIDE a stored field (one bit of a mask, one member of a nested value).
    private static func laneValue(_ name: String, _ fields: String, _ read: @escaping (EuclidLine) -> String) -> Control {
        Control(name: name, fields: "EuclidLine." + fields) { v in (v.doc.euclideousLines ?? []).enumerated().map { i, l in "lane \(i + 1): " + read(l) } }
    }
    /// A document-level control: the named stored `PluginState` fields.
    private static func doc(_ name: String, _ fields: String...) -> Control {
        Control(name: name, fields: "PluginState." + fields.joined(separator: ", ")) { v in fields.map { "\($0)=\(v.docFields[$0] ?? noSuchField)" } }
    }
    /// A document-level control read inside a nested value.
    private static func docValue(_ name: String, _ fields: String, _ read: @escaping (PluginState) -> [String]) -> Control {
        Control(name: name, fields: "PluginState." + fields) { v in read(v.doc) }
    }
    private static func s<T>(_ v: T) -> String { String(describing: v) }

    // MARK: - the documents

    /// The document a fresh instance holds (see the header): `makeInit()`, the four lanes spelled out, and `FourfoldAudioUnit.init`'s normalisers.
    private static func freshDocument() -> PluginState {
        var d = PluginState.makeInit()
        d.euclideousLines = d.euclideousLinesResolved
        d.normalizeSourcesAtLoad()
        d.normalizeKitFollowsAtLoad()
        d.normalizeHocketAtLoad()
        d.normalizeRiffSourcesAtLoad()
        d.normalizeEuclidFromAtLoad()
        return d
    }
    /// The fresh document switched to a DRUM session by the header switch's own writer — the drum controls' "default" to differ from.
    private static func freshDrumDocument() -> PluginState {
        var d = freshDocument()
        d.euclideousLines = euclideousSetSessionMode(d.euclideousLinesResolved, drum: true)
        return d
    }

    /// The controls both modes share and every melodic-only control, each at a legal non-default value.
    private static func melodicDocument() -> PluginState {
        var d = freshDocument()
        var lines = d.euclideousLinesResolved
        for i in 0..<4 {
            var l = lines[i]
            let own = UInt8(1) << UInt8(i)

            // Lane card, top row: PLAY RIFF / PLAY STACK.
            if i % 2 == 1 { l.riffOn = false }
            if i % 2 == 0 { l.notesOn = false }

            // POOL tab (melodic). A fresh lane listens to MIDI IN + CHORDS 1.
            switch i {
            case 0: l.setPoolSrc(0, false); l.setPoolSrc(3, true)                            // CHORDS 1 + KEY
            case 1: l.setPoolSrc(4, true)                                                    // MIDI IN + CHORDS 2
            case 2: l.setPoolSrc(1, false); l.setPoolSrc(3, true)                            // MIDI IN + KEY
            default: l.setPoolSrc(0, false); l.setPoolSrc(4, true); l.setPoolSrc(3, true)    // CHORDS 2 + KEY
            }
            l.midiMode = [.replace, .root, .replace, .root][i]
            l.riffOutMask = 0b1111 & ~own
            euclideousSetRiffOctave(&l, [2, -1, -2, 1][i])
            l.notesOutMask = 0b1111
            l.octave = [-1, 1, 2, -2][i]

            // EUCLID tab — through the sliders' own commit.
            var snap = l
            euclideousSliderCommit(.steps, &l, snapshot: snap, newValue: [12, 7, 16, 5][i])
            snap = l
            euclideousSliderCommit(.hits, &l, snapshot: snap, newValue: [5, 3, 9, 2][i])
            snap = l
            euclideousSliderCommit(.offset, &l, snapshot: snap, newValue: [3.25, 2.5, 1.0, 4.75][i])
            if i != 2 {                                   // TILT is disabled on a hand-edited pattern, which FLIP HITS makes of lane 3
                snap = l
                euclideousSliderCommit(.tilt, &l, snapshot: snap, newValue: [0.375, -0.5, 0, 0.25][i])
            }
            l.rate = euclideousRateFromDivisionFeel(division: [1, 3, 5, 2][i], feel: [1, 2, 0, 1][i])   // 1/2 DOT · 1/8 TRIP · 1/32 EVEN · 1/4 DOT
            l.direction = [.bkw, .pingpong, .bkw, .pingpong][i]
            l.notesRing = true                            // LET RING
            if i == 2 {                                   // FLIP HITS on a lane with its own rhythm: the flipped pattern is baked in (EuclideousPage.flipHits)
                let flipped = euclideousFlipHitsPattern(l)
                l.customHits = flipped; l.patternMiss = false; l.pulses = flipped.filter { $0 }.count
            }
            if i == 3 {                                   // FROM lane 1, and FLIP HITS on a following lane (its own `patternMiss`)
                l.euclidFrom = 0; l.euclidFromOffset = 0
                l.patternMiss = true
            }

            // RIFF tab.
            l.riffSourceLane = [nil, 0, 1, nil][i]        // lane 2 reads lane 1's position, lane 3 reads lane 2's — no loop
            l.riffDir = [.reverse, .pingpong, .reverse, .pingpong][i]
            if i % 2 == 0 { l.riffAdvanceStep = true }    // ADVANCE EVERY · STEP
            l.riffAdvanceEvery = [3, 2, 5, 8][i]
            l.riffStride = [3, 2, 5, 7][i]
            euclideousSetRiffLength(&l, [5, 3, 6, 2][i])
            euclideousSetRiffShift(&l, [2, 5, 7, 1][i])
            l.melodyTranspose = [3, -2, 7, -7][i]
            l.riffInvert = true                           // FLIP NOTES

            // STACK tab.
            let order: [UInt8] = [[1, 4, 0], [6, 0], [2, 3, 5, 7], [0, 7, 3]][i]
            if let o = EuclideousLitOrder(valid: order) { l.setLitOrder(o) }
            let ranks = order.map { Int($0) + 1 }
            l.setNotesRankRole(ranks[0], .repeats); l.setNotesRankRepeat(ranks[0], 3 + i % 2)
            l.setNotesRankRole(ranks[1], .returns)
            if ranks.count > 2 { l.setNotesRankRole(ranks[2], .pedal) }
            l.notesWhen = i % 2 == 0 ? 0b01 : 0b10        // WHEN RIFF: NOTE only · REST only
            l.notesGaps = true
            l.notesFirst = true
            l.notesOrderChain = [EuclideousOrderChip(value: [.down, .bounce, .shuffle, .outsideIn][i], hits: 3), EuclideousOrderChip(value: .asAdded, hits: 5 + i)]
            l.notesShiftStart = 3 + i
            l.notesDriftOn = true
            l.notesDriftStep = [-3, 2, 5, -8][i]
            l.notesVoicesChain = [EuclideousVoicesChip(value: [.two, .three, .all, .grow][i], hits: 2), EuclideousVoicesChip(value: .one, hits: 6 + i)]
            l.notesSpreadChain = [EuclideousSpreadChip(value: [.strum, .run, .strum, .run][i], hits: 7), EuclideousSpreadChip(value: .together, hits: 2 + i)]
            l.notesBassOn = true
            l.notesBassMode = .first

            // VELOCITY tab: RIFF then STACK — MAX, MIN, then the walk.
            for stack in [false, true] {
                euclideousDrumVelApply(&l, kit: stack, accentRow: true, value: (stack ? 96 : 110) - i)
                euclideousDrumVelApply(&l, kit: stack, accentRow: false, value: (stack ? 33 : 20) + i)
                euclideousDrumWalkApply(&l, kit: stack, .direction(stack ? .pingpong : .reverse))
                euclideousDrumWalkApply(&l, kit: stack, .every(stack ? .s8 : .hit))
                euclideousDrumWalkApply(&l, kit: stack, .length(stack ? 3 : 5))
                euclideousDrumWalkApply(&l, kit: stack, .shift(stack ? 6 : 3))
                euclideousDrumWalkApply(&l, kit: stack, .stride(stack ? 4 : 2))
                euclideousDrumWalkApply(&l, kit: stack, .toggleFlip)
            }

            // GATE tab: RIFF then STACK — LONG, SHORT, then the walk.
            for part in [EuclideousGatePart.riff, .stack] {
                let stack = part == .stack
                euclideousGateApply(&l, part: part, long: true, stop: stack ? .bar : .s4d)
                euclideousGateApply(&l, part: part, long: false, stop: stack ? .s16t : .s32)
                euclideousGateWalkApply(&l, part: part, .direction(stack ? .reverse : .pingpong))
                euclideousGateWalkApply(&l, part: part, .every(stack ? .hit : .s4))
                euclideousGateWalkApply(&l, part: part, .length(stack ? 4 : 6))
                euclideousGateWalkApply(&l, part: part, .shift(stack ? 5 : 2))
                euclideousGateWalkApply(&l, part: part, .stride(stack ? 2 : 3))
                euclideousGateWalkApply(&l, part: part, .toggleFlip)
            }

            // RESETS tab: RESET RHYTHM and RESET MELODY both on (RESET LANE is in the variant — it can't be on with these).
            l.restartRhythmOn = true
            l.restartRhythmUnit = [.pass, .bar, .riff, .pass][i]
            l.restartRhythmSource = [1, 2, 3, 0][i]
            l.restartRhythmBars = [[2, 1, 1], [4], [3, 6], [8, 1, 2, 3]][i]
            l.restartMelodyOn = true
            l.restartMelodyUnit = [.hit, .bar, .pass, .hit][i]
            l.restartMelodySource = [2, 3, 0, 1][i]
            l.restartMelodyPasses = [[5, 7], [2], [1, 3], [8]][i]   // a HIT chain takes 1…8, the others 1·2·3·4·6·8

            // FILL tab (shared controls, then the melodic ones).
            if i % 2 == 1 { l.fillOn = false }
            var bars = l.fillBarsResolved
            for b in [1, 6, 11 + i] { bars[b].toggle() }
            l.fillBars = bars
            l.fillLoop = [16, 4, 16, 4][i]
            euclideousFillV2SegSet(.speed, [3, 0, 4, 2][i], &l)
            euclideousFillV2SegSet(.length, [0, 1, 0, 1][i], &l)
            l.fillCurve = .rush
            euclideousFillV2SegSet(.hits, [0, 2, 3, 0][i], &l)
            l.fillSwell = [2, -3, 1, -1][i]
            l.fillRoll = [2, 4, 1, 3][i]
            l.fillChance = [50, 25, 75, 50][i]
            l.fillBreak = true
            euclideousFillV2SegSet(.order, [1, 2, 3, 4][i], &l)
            euclideousFillV2SegSet(.notes, [1, 2, 3, 4][i], &l)
            l.fillRanks = [3, -7, 5, -2][i]
            l.fillShape = .arch
            l.fillLand = true

            // ALT tab.
            l.altUnit = [.bar, .step, .pass, .bar][i]
            l.altMainCount = [5, 2, 16, 7][i]
            l.altAltCount = [2, 4, 3, 16][i]
            l.altRiff = EuclideousAltPart(outOn: true, out: 0b0101, octOn: true, oct: 2, velOn: true, vel: 64 + i, gateOn: true, gate: 35 + i)
            l.altNotes = EuclideousAltPart(outOn: true, out: 0b1010, octOn: true, oct: -1, velOn: true, vel: 99 - i, gateOn: true, gate: 70 + i)

            lines[i] = l
        }
        d.euclideousLines = lines

        // Header.
        d.riffMaster = false
        d.stackMaster = false
        d.euclideousHoldLatchMode = .hold

        // Harmony page.
        d.euclideousKeyRoot = 7
        d.euclideousKeyType = .dorian
        var sets = d.euclideousChordSetsResolved
        sets[0].chordsDegrees = [0, 5, 8, 7, 3, 11, 4, 9, 2, 6, 10, 7, 1, 0, 4, 3]     // 0…6 diatonic · 8…11 borrowed · 7 REST
        sets[0].chordsColours = [0, 1, 0, 0, 2, 0, 3, 0, 4, 0, 5, 0, 6, 0, 0, 1]
        sets[0].chordsSteps = 12
        sets[0].advanceUnit = .loop; sets[0].advanceLane = 2; sets[0].advanceEvery = 3
        sets[0].restartOn = true; sets[0].restartUnit = .riff; sets[0].restartLane = 1; sets[0].restartEvery = 6
        sets[0].honourRestarts = true
        sets[1].chordsDegrees = [7, 9, 2, 2, 10, 6, 7, 8, 0, 11, 5, 1, 3, 7, 4, 4]
        sets[1].chordsColours = [2, 0, 0, 6, 0, 0, 1, 0, 0, 5, 0, 0, 3, 0, 0, 4]
        sets[1].chordsSteps = 5
        sets[1].advanceUnit = .riff; sets[1].advanceLane = 3; sets[1].advanceEvery = 8
        sets[1].restartOn = true; sets[1].restartUnit = .loop; sets[1].restartLane = 2; sets[1].restartEvery = 12
        sets[1].honourRestarts = true
        d.setEuclideousChordSet(0, sets[0])
        d.setEuclideousChordSet(1, sets[1])
        var plan = d.sourcePlanResolved
        plan.midiOctaves = .keep
        d.euclideousSourcePlan = plan

        // Grid panel. `riffs` is the key the riff grid writes; a loaded document holds the one riff (see `testRiffGridAsThePageWritesIt`).
        d.riffs = [EuclideousRiff(steps: 8, ranks: [3, 0, 5, 1, 8, 0, 2, 6])]
        d.velocityLevels = euclideousVelocityGridStored([1, 2, 3, 4, 4, 3, 2, 1])
        d.gateGrid = euclideousGateGridStored([4, 3, 2, 1, 1, 2, 3, 4])
        d.euclideousGridChance = EuclideousGridChance(riffRank: [100, 80, 60, 40, 20, 0, 50, 90], stackRank: [10, 100, 30, 100, 55, 100, 75, 100])   // BY RANK on both grids

        // RESETS tab: the ALL row.
        d.euclideousAllChain = [2, 1, 1]

        // Output panel: MUTE, RATCH, CC.
        d.euclideousOutputMutes = EuclideousOutputMutes((0..<4).map { o in
            EuclideousOutputMute(cells16: [0xF0F0, 0x00FF, 0xAAAA, 0x8001][o], passes: 1, muteUnit: [1, 2, 3, 1][o])
        })
        d.euclideousEmitterRatchets = EmitterRatchetSet((0..<4).map { o in
            var r = EmitterRatchet().toggledOn()
            r.steps = 7 + o; r.hits = 2 + o; r.offset = 1 + o
            r.countsBits = [0b101, 0b011, 0b110, 0b111][o]
            r.chance = 50 + 5 * o
            r.restartBars = 2 + o
            r.perHit = true
            r = r.settingHitCount(0, 1 + o).settingHitCount(1, 4 - o)
            r.length = [.two, .half, .four, .three][o]
            r.bend = [30, -20, 100, -70][o]
            r.vel = [.swell, .fade, .swell, .flat][o]
            r.depth = 65 + 5 * o
            return r
        })
        var ccs = EmitterCCSet()
        for o in 0..<4 {
            for slot in 0..<4 {
                let n = o * 4 + slot
                ccs[output: o, slot: slot] = EmitterCC(on: true, ccNumber: 20 + n, valueMode: [.riff, .pingPong, .climb, .riff][slot], high: 100 - n, low: 5 + n,
                                                       hold: 40 + n, ramp: 30 - n, to: .next, curve: .lin, passes: 1, driverLane: 1 + (n + 1) % 4)
            }
        }
        d.euclideousEmitterCCs = ccs
        return d
    }

    /// The melodic document with each mutually exclusive alternative taken the OTHER way.
    private static func melodicVariantDocument() -> PluginState {
        var d = melodicDocument()
        d.euclideousHoldLatchMode = .latch
        var lines = d.euclideousLinesResolved
        for i in 0..<4 {                      // RESET LANE as the button leaves a lane whose rhythm restart is on: WITH RHYTHM on, the melody restart off
            lines[i].restartMelodyWithRhythm = true
            lines[i].restartMelodyOn = false
        }
        d.euclideousLines = lines
        d.euclideousGridChance = EuclideousGridChance(riffColumn: [90, 100, 70, 100, 50, 100, 30, 0], stackLane: [100, 40, 70, 0])   // BY POSITION · BY LANE
        return d
    }

    /// A drum session: every DRUM / KIT control at a legal non-default value. The melodic resets are set BEFORE the header switch, so the switch
    /// stashes them (each mode keeps its own resets) and the stash is proved to survive too.
    private static func drumDocument() -> PluginState {
        var d = freshDocument()
        var lines = d.euclideousLinesResolved
        for i in 0..<4 {
            lines[i].restartRhythmOn = true; lines[i].restartRhythmUnit = .riff; lines[i].restartRhythmSource = (i + 1) % 4; lines[i].restartRhythmBars = [2, 3]
            lines[i].restartMelodyOn = true; lines[i].restartMelodyUnit = .hit; lines[i].restartMelodyPasses = [7, 5]
        }
        lines = euclideousSetSessionMode(lines, drum: true)      // MELODIC | DRUM

        // POOL tab (drum) — the tab's own writers; the kit link last, so lane 4 follows lane 1's finished kit.
        for i in 0..<4 { lines = euclideousDrumChooseTemplate(lines, lane: i, id: ["gm", "boom808", "boom909", "digistix"][i]) }
        for i in 0..<3 { lines = euclideousDrumChooseKitTemplate(lines, lane: i, id: ["boom909", "gm", "beathawk"][i]) }
        for i in 1..<3 { for slot in 0..<8 { lines = euclideousDrumEditKitNote(lines, lane: i, slot: slot, note: UInt8(40 + 3 * slot + i)) } }
        for i in 0..<3 { for slot in 0..<8 { lines = euclideousDrumEditKitTrim(lines, lane: i, slot: slot, trim: [-40, -25, -10, 5, 15, 25, 35, 40][(slot + i) % 8]) } }
        lines = euclideousDrumChooseKitLink(lines, lane: 3, to: 0)

        for i in 0..<4 {
            var l = lines[i]
            let own = UInt8(1) << UInt8(i)
            l.drumNote = [41, 45, 50, 37][i]                     // DRUM selector
            l.riffOutMask = 0b1111 & ~own                        // DRUM OUT
            l.notesOutMask = 0b1111                              // KIT OUT

            // KIT tab. MAX first (lighting obeys it), then the lit drums through the one lit writer.
            euclideousKitSetMax(&l, lane: i, template: nil, max: [5, 2, 8, 1][i])
            for rank in [[3, 1, 6], [8, 2], [1, 2, 3, 4], [5]][i] { euclideousDrumToggleLit(&l, lane: i, template: nil, rank: rank) }
            l.swapMode = .swap
            if i == 2 { l.swapOn = false }                       // the kit switched off on its own tab
            l.swapCount = [.misses, .passes, .passes, .misses][i]
            l.swapPassFirst = false; l.swapPassMid = true; l.swapPassLast = true
            l.swapOf = [5, 9, 4, 12][i]
            l.swapHits = 2
            l.swapOffset = [3, 1, 2, 7][i]
            l.swapDelay = [4, 1, 15, 7][i]
            if i == 0 { l.swapCustom = [true, false, false, true, false] }   // hand-drawn pattern cells: as long as PICK's "of"
            l.notesOrderChain = [EuclideousOrderChip(value: [.down, .shuffle, .bounce, .insideOut][i], hits: 2), EuclideousOrderChip(value: .up, hits: 6 + i)]

            // Lane card, top row: PLAY DRUM / PLAY KIT (the session switch turned both on).
            if i % 2 == 1 { l.riffOn = false }
            if i == 0 { l.notesOn = false }

            // VELOCITY tab: DRUM then KIT.
            for kit in [false, true] {
                euclideousDrumVelApply(&l, kit: kit, accentRow: true, value: (kit ? 101 : 118) - i)
                euclideousDrumVelApply(&l, kit: kit, accentRow: false, value: (kit ? 44 : 12) + i)
                euclideousDrumWalkApply(&l, kit: kit, .direction(kit ? .reverse : .pingpong))
                euclideousDrumWalkApply(&l, kit: kit, .every(kit ? .s4 : .bar))
                euclideousDrumWalkApply(&l, kit: kit, .length(kit ? 6 : 2))
                euclideousDrumWalkApply(&l, kit: kit, .shift(kit ? 1 : 7))
                euclideousDrumWalkApply(&l, kit: kit, .stride(kit ? 5 : 3))
                euclideousDrumWalkApply(&l, kit: kit, .toggleFlip)
            }

            // GATE tab: DRUM then KIT.
            for part in [EuclideousGatePart.drum, .kit] {
                let kit = part == .kit
                euclideousGateApply(&l, part: part, long: true, stop: kit ? .s2 : .s8d)
                euclideousGateApply(&l, part: part, long: false, stop: kit ? .s32t : .s64d)
                euclideousGateWalkApply(&l, part: part, .direction(kit ? .pingpong : .reverse))
                euclideousGateWalkApply(&l, part: part, .every(kit ? .s2 : .hit))
                euclideousGateWalkApply(&l, part: part, .length(kit ? 7 : 4))
                euclideousGateWalkApply(&l, part: part, .shift(kit ? 4 : 6))
                euclideousGateWalkApply(&l, part: part, .stride(kit ? 6 : 2))
                euclideousGateWalkApply(&l, part: part, .toggleFlip)
            }

            // RESETS tab in a drum session: RESET RHYTHM (PASS or BAR only) and RESET KIT.
            l.restartRhythmOn = true
            l.restartRhythmUnit = [.pass, .bar, .pass, .bar][i]
            l.restartRhythmSource = [3, 0, 1, 2][i]
            l.restartRhythmBars = [[4, 2], [6], [1, 1, 3], [8]][i]
            l.restartMelodyOn = true
            l.restartMelodyUnit = [.hit, .pass, .bar, .hit][i]
            l.restartMelodySource = [1, 2, 3, 0][i]
            l.restartMelodyPasses = [[7], [2, 4], [3], [6, 1]][i]

            // FILL tab (drum).
            l.fillDrumOrder = [.alt, .gaps, .shuffle, .stutter][i]
            euclideousFillPoolToggle(&l, row: i)                 // one of the four fill drums put out
            l.fillLand = true
            l.fillPool = [UInt8(36 + i), 40, 43, 47]
            l.fillPoolSource = (0..<4).map { ($0 + i) % 2 == 0 ? .drum : .kit }
            l.fillLandNote = UInt8(57 - i)
            l.fillLandSource = .drum

            lines[i] = l
        }
        d.euclideousLines = lines
        d.drumMaster = false
        d.swapMaster = false
        return d
    }

    // MARK: - the tables

    private static func chordGrids(_ d: PluginState, _ read: (MachineParams) -> String) -> [String] {
        d.euclideousChordSetsResolved.enumerated().map { i, g in "grid \(i + 1): " + read(g) }
    }
    private static func ratchets(_ d: PluginState, _ read: (EmitterRatchet) -> String) -> [String] {
        (d.euclideousEmitterRatchets ?? EmitterRatchetSet()).asArray.enumerated().map { o, r in "output \(["A", "B", "C", "D"][o]): " + read(r) }
    }
    private static func ccSlots(_ d: PluginState, _ read: (EmitterCC) -> String) -> [String] {
        (d.euclideousEmitterCCs ?? EmitterCCSet()).asArray.enumerated().map { n, c in "output \(["A", "B", "C", "D"][n / 4]) slot \(n % 4 + 1): " + read(c) }
    }
    private static func mutes(_ d: PluginState, _ read: (EuclideousOutputMute) -> String) -> [String] {
        (d.euclideousOutputMutes ?? EuclideousOutputMutes()).asArray.enumerated().map { o, m in "output \(["A", "B", "C", "D"][o]): " + read(m) }
    }
    private static func walk(_ part: String, _ tab: String, _ p: String, every: String) -> [Control] {
        [lane("\(tab) tab · \(part) walk · direction", "\(p)Direction"),
         lane("\(tab) tab · \(part) walk · moves on every (STEP / HIT / 1/16…BAR)", every),
         lane("\(tab) tab · \(part) walk · LEN", "\(p)Len"),
         lane("\(tab) tab · \(part) walk · SHIFT", "\(p)Shift"),
         lane("\(tab) tab · \(part) walk · STRIDE", "\(p)Stride"),
         lane("\(tab) tab · \(part) walk · FLIP", "\(p)Flip")]
    }

    private static func melodicControls() -> [Control] {
        var t: [Control] = []
        // Header bar / lane card top row.
        t.append(doc("Header · \u{25B6} RIFF master", "riffMaster"))
        t.append(doc("Header · \u{25B6} STACK master", "stackMaster"))
        t.append(doc("Header · HOLD", "euclideousHoldLatchMode"))
        t.append(lane("Lane card · PLAY RIFF", "riffOn"))
        t.append(lane("Lane card · PLAY STACK", "notesOn"))
        // Harmony page.
        t.append(doc("Harmony · root key", "euclideousKeyRoot"))
        t.append(doc("Harmony · scale", "euclideousKeyType"))
        t.append(docValue("Harmony · chord rows of both grids (diatonic, borrowed, REST)", "euclideousChordSets[].chordsDegrees") { chordGrids($0) { s($0.chordsDegrees) } })
        t.append(docValue("Harmony · colour rows of both grids", "euclideousChordSets[].chordsColours") { chordGrids($0) { s($0.chordsColours) } })
        t.append(docValue("Harmony · STEPS \u{2212} / + of both grids", "euclideousChordSets[].chordsSteps") { chordGrids($0) { s($0.chordsSteps) } })
        t.append(docValue("Harmony · summary pill · ADVANCE", "euclideousChordSets[].advanceUnit, advanceLane, advanceEvery") { chordGrids($0) { "\(s($0.advanceUnit)) \(s($0.advanceLane)) \(s($0.advanceEvery))" } })
        t.append(docValue("Harmony · summary pill · RESTART", "euclideousChordSets[].restartOn, restartUnit, restartLane, restartEvery") { chordGrids($0) { "\(s($0.restartOn)) \(s($0.restartUnit)) \(s($0.restartLane)) \(s($0.restartEvery))" } })
        t.append(docValue("Harmony · summary pill · HONOUR", "euclideousChordSets[].honourRestarts") { chordGrids($0) { s($0.honourRestarts) } })
        t.append(docValue("Harmony · MIDI IN · OCTAVES IGNORE / KEEP", "euclideousSourcePlan.midiOctaves") { [s($0.euclideousSourcePlan?.midiOctaves)] })
        // POOL tab (melodic).
        t.append(laneValue("POOL tab · SOURCES · MIDI IN", "poolSrcMask bit 0") { s($0.poolSrcMask.map { $0 & 0b00001 != 0 }) })
        t.append(laneValue("POOL tab · SOURCES · CHORDS", "poolSrcMask bits 1 / 4") { s($0.poolSrcMask.map { $0 & 0b10010 != 0 }) })
        t.append(laneValue("POOL tab · SOURCES · CHORDS 1 | 2 chooser", "poolSrcMask bit 4") { s($0.poolSrcMask.map { $0 & 0b10000 != 0 }) })
        t.append(laneValue("POOL tab · SOURCES · KEY", "poolSrcMask bit 3") { s($0.poolSrcMask.map { $0 & 0b01000 != 0 }) })
        t.append(lane("POOL tab · MIDI · ADD / REPLACE / ROOT", "midiMode"))
        t.append(lane("POOL tab · RIFF · A\u{2013}D outputs", "riffOutMask"))
        t.append(lane("POOL tab · RIFF · OCT", "riffOctave"))
        t.append(lane("POOL tab · STACK · A\u{2013}D outputs", "notesOutMask"))
        t.append(lane("POOL tab · STACK · OCT", "octave"))
        // EUCLID tab.
        t.append(lane("EUCLID tab · HITS", "hitsRequested", "pulses"))
        t.append(lane("EUCLID tab · STEPS", "steps"))
        t.append(lane("EUCLID tab · OFFSET", "offsetRequested", "rotate", "offsetFraction"))
        t.append(lane("EUCLID tab · TILT", "tilt", "tiltFine"))
        t.append(lane("EUCLID tab · FROM (follow another lane)", "euclidFrom", "euclidFromOffset"))
        t.append(lane("EUCLID tab · 1/1 \u{2026} 1/32 and EVEN \u{00B7} DOT \u{00B7} TRIP", "rate"))
        t.append(lane("EUCLID tab · direction", "direction"))
        t.append(lane("EUCLID tab · FLIP HITS", "customHits", "patternMiss"))
        t.append(lane("EUCLID tab · LET RING", "notesRing"))
        // RIFF tab.
        t.append(lane("RIFF tab · riff source tile", "riffSourceLane"))
        t.append(lane("RIFF tab · direction", "riffDir"))
        t.append(lane("RIFF tab · ADVANCE EVERY · HIT / STEP", "riffAdvanceStep"))
        t.append(lane("RIFF tab · ADVANCE EVERY · count", "riffAdvanceEvery"))
        t.append(lane("RIFF tab · STRIDE", "riffStride"))
        t.append(lane("RIFF tab · LEN", "riffLength"))
        t.append(lane("RIFF tab · SHIFT", "riffRotate"))
        t.append(lane("RIFF tab · TRANS", "melodyTranspose"))
        t.append(lane("RIFF tab · FLIP NOTES", "riffInvert"))
        // STACK tab.
        t.append(lane("STACK tab · RANKS lit  (= STACK grid cells)", "notesLitOrder"))
        t.append(lane("STACK tab · RANKS roles ONCE / REPEAT / RETURN / PEDAL", "notesRankRoles"))
        t.append(lane("STACK tab · RANKS REPEAT \u{00D7}n", "notesRankRepeats"))
        t.append(lane("STACK tab · WHEN RIFF · NOTE / REST", "notesWhen"))
        t.append(lane("STACK tab · WHEN RIFF · GAP", "notesGaps"))
        t.append(lane("STACK tab · WHEN RIFF · FIRST", "notesFirst"))
        t.append(lane("STACK tab · ORDER chain", "notesOrderChain"))
        t.append(lane("STACK tab · ORDER · SHIFT", "notesShiftStart"))
        t.append(lane("STACK tab · ORDER · DRIFT", "notesDriftOn", "notesDriftStep"))
        t.append(lane("STACK tab · VOICES chain", "notesVoicesChain"))
        t.append(lane("STACK tab · SPREAD chain", "notesSpreadChain"))
        t.append(lane("STACK tab · BASS on", "notesBassOn"))
        t.append(lane("STACK tab · BASS · HOLD / FIRST", "notesBassMode"))
        // VELOCITY tab.
        t.append(lane("VELOCITY tab · RIFF · MIN", "riffVelLevel"))
        t.append(lane("VELOCITY tab · RIFF · MAX", "riffVelAccent"))
        t += walk("RIFF", "VELOCITY", "riffVel", every: "riffVelEvery")
        t.append(lane("VELOCITY tab · STACK · MIN", "stackVelLevel"))
        t.append(lane("VELOCITY tab · STACK · MAX", "stackVelAccent"))
        t += walk("STACK", "VELOCITY", "stackVel", every: "stackVelEvery")
        // GATE tab.
        t.append(lane("GATE tab · RIFF · SHORT", "riffGateShort"))
        t.append(lane("GATE tab · RIFF · LONG", "riffGateLong"))
        t += walk("RIFF", "GATE", "riffGate", every: "riffGateEvery")
        t.append(lane("GATE tab · STACK · SHORT", "stackGateShort"))
        t.append(lane("GATE tab · STACK · LONG", "stackGateLong"))
        t += walk("STACK", "GATE", "stackGate", every: "stackGateEvery")
        // RESETS tab.
        t.append(lane("RESETS tab · RESET RHYTHM", "restartRhythmOn"))
        t.append(lane("RESETS tab · RESET RHYTHM · unit", "restartRhythmUnit"))
        t.append(lane("RESETS tab · RESET RHYTHM · source squares", "restartRhythmSource"))
        t.append(lane("RESETS tab · RESET RHYTHM · count chips", "restartRhythmBars"))
        t.append(lane("RESETS tab · RESET MELODY", "restartMelodyOn"))
        t.append(lane("RESETS tab · RESET MELODY · unit", "restartMelodyUnit"))
        t.append(lane("RESETS tab · RESET MELODY · source squares", "restartMelodySource"))
        t.append(lane("RESETS tab · RESET MELODY · count chips", "restartMelodyPasses"))
        t.append(doc("RESETS tab · ALL row · count chips", "euclideousAllChain"))
        // FILL tab.
        t.append(lane("FILL tab · FILL on / off", "fillOn"))
        t.append(lane("FILL tab · bar cells", "fillBars"))
        t.append(lane("FILL tab · LOOP", "fillLoop"))
        t.append(lane("FILL tab · SPEED", "fillSpeed"))
        t.append(lane("FILL tab · LENGTH", "fillLength"))
        t.append(lane("FILL tab · RUSH", "fillCurve"))
        t.append(lane("FILL tab · HITS", "fillHits"))
        t.append(lane("FILL tab · SWELL", "fillSwell"))
        t.append(lane("FILL tab · ROLL", "fillRoll"))
        t.append(lane("FILL tab · CHANCE", "fillChance"))
        t.append(lane("FILL tab · BREAK", "fillBreak"))
        t.append(lane("FILL tab · ORDER (melodic)", "fillOrder"))
        t.append(lane("FILL tab · NOTES", "fillNotes"))
        t.append(lane("FILL tab · RANKS", "fillRanks"))
        t.append(lane("FILL tab · RANKS · CLIMB / ARCH", "fillShape"))
        t.append(lane("FILL tab · LAND (melodic)", "fillLand"))
        // ALT tab.
        t.append(lane("ALT tab · UNIT", "altUnit"))
        t.append(lane("ALT tab · MAIN count", "altMainCount"))
        t.append(lane("ALT tab · ALT count", "altAltCount"))
        t.append(laneValue("ALT tab · OUT override (riff and stack)", "altRiff / altNotes .outOn, .out") { "\(s($0.altRiff?.outOn)) \(s($0.altRiff?.out)) | \(s($0.altNotes?.outOn)) \(s($0.altNotes?.out))" })
        t.append(laneValue("ALT tab · OCT override (riff and stack)", "altRiff / altNotes .octOn, .oct") { "\(s($0.altRiff?.octOn)) \(s($0.altRiff?.oct)) | \(s($0.altNotes?.octOn)) \(s($0.altNotes?.oct))" })
        t.append(laneValue("ALT tab · VEL override (riff and stack)", "altRiff / altNotes .velOn, .vel") { "\(s($0.altRiff?.velOn)) \(s($0.altRiff?.vel)) | \(s($0.altNotes?.velOn)) \(s($0.altNotes?.vel))" })
        t.append(laneValue("ALT tab · GATE override (riff and stack)", "altRiff / altNotes .gateOn, .gate") { "\(s($0.altRiff?.gateOn)) \(s($0.altRiff?.gate)) | \(s($0.altNotes?.gateOn)) \(s($0.altNotes?.gate))" })
        // Grid panel.
        t.append(doc("Grid panel · RIFF grid cells (ranks and rests)", "riffs"))
        t.append(doc("Grid panel · VEL cells", "velocityLevels"))
        t.append(doc("Grid panel · GATE cells", "gateGrid"))
        t.append(docValue("Grid panel · RIFF grid % BY RANK", "euclideousGridChance.riffRank") { [s($0.euclideousGridChance?.riffRank)] })
        t.append(docValue("Grid panel · STACK grid % BY RANK", "euclideousGridChance.stackRank") { [s($0.euclideousGridChance?.stackRank)] })
        // Output panel.
        t.append(docValue("Output panel · MUTE strip cells", "euclideousOutputMutes[].cells16") { mutes($0) { s($0.cells16) } })
        t.append(docValue("Output panel · MUTE · output token (cell size)", "euclideousOutputMutes[].muteUnit") { mutes($0) { s($0.muteUnit) } })
        t.append(docValue("Output panel · RATCH · ratchet toggle", "euclideousEmitterRatchets[].on") { ratchets($0) { s($0.on) } })
        t.append(docValue("Output panel · RATCH · pattern STEPS / HITS / OFFSET", "euclideousEmitterRatchets[].steps, hits, offset") { ratchets($0) { "\($0.steps) \($0.hits) \($0.offset)" } })
        t.append(docValue("Output panel · RATCH · \u{00D7}2 \u{00D7}3 \u{00D7}4", "euclideousEmitterRatchets[].countsBits") { ratchets($0) { s($0.countsBits) } })
        t.append(docValue("Output panel · RATCH · CHANCE", "euclideousEmitterRatchets[].chance") { ratchets($0) { s($0.chance) } })
        t.append(docValue("Output panel · RATCH · RESTART", "euclideousEmitterRatchets[].restartBars") { ratchets($0) { s($0.restartBars) } })
        t.append(docValue("Output panel · RATCH · per-hit strikes", "euclideousEmitterRatchets[].perHit, hitCountBits") { ratchets($0) { "\(s($0.perHit)) \($0.hitCountBits)" } })
        t.append(docValue("Output panel · RATCH · SPREAD (length and bend)", "euclideousEmitterRatchets[].length, bend") { ratchets($0) { "\(s($0.length)) \(s($0.bend))" } })
        t.append(docValue("Output panel · RATCH · VEL (flat / fade / swell)", "euclideousEmitterRatchets[].vel, depth") { ratchets($0) { "\(s($0.vel)) \(s($0.depth))" } })
        t.append(docValue("Output panel · CC slot · on / off", "euclideousEmitterCCs[].on") { ccSlots($0) { s($0.on) } })
        t.append(docValue("Output panel · CC slot · CC number", "euclideousEmitterCCs[].ccNumber") { ccSlots($0) { s($0.ccNumber) } })
        t.append(docValue("Output panel · CC slot · FROM lane", "euclideousEmitterCCs[].driverLane") { ccSlots($0) { s($0.driverLane) } })
        t.append(docValue("Output panel · CC slot · VALUE", "euclideousEmitterCCs[].valueMode") { ccSlots($0) { s($0.valueMode) } })
        t.append(docValue("Output panel · CC slot · HIGH", "euclideousEmitterCCs[].high") { ccSlots($0) { s($0.high) } })
        t.append(docValue("Output panel · CC slot · LOW", "euclideousEmitterCCs[].low") { ccSlots($0) { s($0.low) } })
        t.append(docValue("Output panel · CC slot · HOLD", "euclideousEmitterCCs[].hold") { ccSlots($0) { s($0.hold) } })
        t.append(docValue("Output panel · CC slot · RAMP", "euclideousEmitterCCs[].ramp") { ccSlots($0) { s($0.ramp) } })
        t.append(docValue("Output panel · CC slot · TO (REST / NEXT)", "euclideousEmitterCCs[].to") { ccSlots($0) { s($0.to) } })
        t.append(docValue("Output panel · CC slot · CURVE (LIN / EXP)", "euclideousEmitterCCs[].curve") { ccSlots($0) { s($0.curve) } })
        return t
    }

    private static func melodicVariantControls() -> [Control] {
        [doc("Header · LATCH", "euclideousHoldLatchMode"),
         lane("RESETS tab · RESET LANE", "restartMelodyWithRhythm", "restartRhythmOn", "restartMelodyOn"),
         docValue("Grid panel · RIFF grid % BY POSITION", "euclideousGridChance.riffColumn") { [s($0.euclideousGridChance?.riffColumn)] },
         docValue("Grid panel · STACK grid % BY LANE", "euclideousGridChance.stackLane") { [s($0.euclideousGridChance?.stackLane)] }]
    }

    private static func drumControls() -> [Control] {
        var t: [Control] = []
        // Header bar / lane card top row.
        t.append(doc("Header · \u{25B6} DRUM master", "drumMaster"))
        t.append(doc("Header · \u{25B6} KIT master", "swapMaster"))
        t.append(lane("Lane card · PLAY DRUM", "riffOn"))
        t.append(lane("Lane card · PLAY KIT", "notesOn"))
        // POOL tab (drum).
        t.append(lane("POOL tab · DRUM drop-down (note map)", "drumTemplate"))
        t.append(lane("POOL tab · DRUM selector (main drum note)", "drumNote"))
        t.append(lane("POOL tab · KIT drop-down (note map)", "drumKitTemplate", "drumKitID"))
        t.append(lane("POOL tab · KIT drop-down · LANE row (follow another lane's kit)", "drumKitLink"))
        t.append(lane("POOL tab · kit selectors 1\u{2013}8 (the eight kit notes)", "drumPool"))
        t.append(lane("POOL tab · NOTE | VEL · velocity trims", "kitTrim"))
        t.append(lane("POOL tab · DRUM OUT", "riffOutMask"))
        t.append(lane("POOL tab · KIT OUT", "notesOutMask"))
        // KIT tab.
        t.append(lane("KIT tab · SWAP | LAYER", "swapMode"))
        t.append(lane("KIT tab · kit on / off", "swapOn"))
        t.append(lane("KIT tab · ON · HITS / MISSES / PASSES", "swapCount"))
        t.append(lane("KIT tab · ON PASSES · FIRST \u{00B7} MID \u{00B7} LAST", "swapPassFirst", "swapPassMid", "swapPassLast"))
        t.append(lane("KIT tab · PICK (n of m)", "swapHits", "swapOf"))
        t.append(lane("KIT tab · OFFSET", "swapOffset"))
        t.append(lane("KIT tab · DELAY", "swapDelay"))
        t.append(lane("KIT tab · pattern cells", "swapCustom"))
        t.append(lane("KIT tab · RANKS lit  (= KIT grid cells)", "drumPoolLit", "kitLitOrder"))
        t.append(lane("KIT tab · ORDER chain", "notesOrderChain"))
        t.append(lane("KIT tab · MAX", "kitMax"))
        // VELOCITY tab.
        t.append(lane("VELOCITY tab · DRUM · MIN", "drumVelLevel"))
        t.append(lane("VELOCITY tab · DRUM · MAX", "drumVelAccent"))
        t += walk("DRUM", "VELOCITY", "drumVel", every: "drumRiffEvery")
        t.append(lane("VELOCITY tab · KIT · MIN", "kitVelLevel"))
        t.append(lane("VELOCITY tab · KIT · MAX", "kitVelAccent"))
        t += walk("KIT", "VELOCITY", "kitRiff", every: "kitRiffEvery")
        // GATE tab.
        t.append(lane("GATE tab · DRUM · SHORT", "drumGateShort"))
        t.append(lane("GATE tab · DRUM · LONG", "drumGateLong"))
        t += walk("DRUM", "GATE", "drumGate", every: "drumGateEvery")
        t.append(lane("GATE tab · KIT · SHORT", "kitGateShort"))
        t.append(lane("GATE tab · KIT · LONG", "kitGateLong"))
        t += walk("KIT", "GATE", "kitGate", every: "kitGateEvery")
        // RESETS tab.
        t.append(lane("RESETS tab (drum) · RESET RHYTHM", "restartRhythmOn"))
        t.append(lane("RESETS tab (drum) · RESET RHYTHM · unit", "restartRhythmUnit"))
        t.append(lane("RESETS tab (drum) · RESET RHYTHM · source squares", "restartRhythmSource"))
        t.append(lane("RESETS tab (drum) · RESET RHYTHM · count chips", "restartRhythmBars"))
        t.append(lane("RESETS tab (drum) · RESET KIT", "restartMelodyOn"))
        t.append(lane("RESETS tab (drum) · RESET KIT · unit", "restartMelodyUnit"))
        t.append(lane("RESETS tab (drum) · RESET KIT · source squares", "restartMelodySource"))
        t.append(lane("RESETS tab (drum) · RESET KIT · count chips", "restartMelodyPasses"))
        t.append(lane("RESETS tab · the melodic resets a drum session keeps for the switch back", "restartStash"))
        // FILL tab (drum).
        t.append(lane("FILL tab · ORDER (drum)", "fillDrumOrder"))
        t.append(lane("FILL tab · fill drums lit", "fillPoolLit"))
        t.append(lane("FILL tab · LAND (drum)", "fillLand"))
        t.append(lane("FILL tab · POOL · the four notes", "fillPool"))
        t.append(lane("FILL tab · POOL · the four sides (DRUM / KIT)", "fillPoolSource"))
        t.append(lane("FILL tab · POOL · LAND note", "fillLandNote"))
        t.append(lane("FILL tab · POOL · LAND side", "fillLandSource"))
        return t
    }

    private static let melodic = Scenario(name: "MELODIC", document: melodicDocument(), baseline: freshDocument(), controls: melodicControls())
    private static let melodicVariant = Scenario(name: "MELODIC, VARIANT", document: melodicVariantDocument(), baseline: freshDocument(), controls: melodicVariantControls())
    private static let drum = Scenario(name: "DRUM", document: drumDocument(), baseline: freshDrumDocument(), controls: drumControls())

    // MARK: - the checks

    private func saveAndLoad(_ d: PluginState, file: StaticString = #filePath, line: UInt = #line) throws -> PluginState {
        let data = try XCTUnwrap(PresetStore.encode(d), "the document did not encode", file: file, line: line)
        return try XCTUnwrap(PresetStore.decode(data), "the saved preset did not decode", file: file, line: line)
    }

    /// Control by control: moved off the default before the save, and the same after the load.
    private func checkControls(_ sc: Scenario, file: StaticString = #filePath, line: UInt = #line) throws {
        let loaded = try saveAndLoad(sc.document, file: file, line: line)
        let before = View(sc.document), after = View(loaded), fresh = View(sc.baseline)
        XCTAssertEqual(before.laneFields.count, 4, "[\(sc.name)] the document must spell out its four lanes", file: file, line: line)
        XCTAssertEqual(after.laneFields.count, 4, "[\(sc.name)] the loaded document must hold four lanes", file: file, line: line)
        XCTAssertEqual(Set(sc.controls.map { $0.name }).count, sc.controls.count, "[\(sc.name)] two rows of the table share a name", file: file, line: line)
        for c in sc.controls {
            let b = c.read(before), a = c.read(after), f = c.read(fresh)
            if (b + f).contains(where: { $0.contains(Self.noSuchField) }) {
                XCTFail("[\(sc.name)] \(c.name): the table names a field that is not stored (\(c.fields))", file: file, line: line)
                continue
            }
            XCTAssertNotEqual(b, f, "[\(sc.name)] \(c.name) — NOT EXERCISED: the test left it at the fresh document's value (\(c.fields))", file: file, line: line)
            XCTAssertEqual(a, b, "[\(sc.name)] \(c.name) — DID NOT SURVIVE save + load (\(c.fields)); first value is after the load, second is before the save", file: file, line: line)
        }
        print("PresetRoundTripTests: \(sc.name) — \(sc.controls.count) controls checked")
    }

    /// What differs between two documents, by stored field (document level, then lane by lane) — the whole-document assertion's failure text.
    private static func differences(_ a: PluginState, _ b: PluginState) -> [String] {
        let va = View(a), vb = View(b)
        var out: [String] = []
        for k in Set(va.docFields.keys).union(vb.docFields.keys).sorted() where k != "euclideousLines" && va.docFields[k] != vb.docFields[k] {
            out.append("PluginState.\(k): \(va.docFields[k] ?? "-") \u{2192} \(vb.docFields[k] ?? "-")")
        }
        if va.laneFields.count != vb.laneFields.count { out.append("lane count: \(va.laneFields.count) \u{2192} \(vb.laneFields.count)") }
        for i in 0..<min(va.laneFields.count, vb.laneFields.count) {
            for k in Set(va.laneFields[i].keys).union(vb.laneFields[i].keys).sorted() where va.laneFields[i][k] != vb.laneFields[i][k] {
                out.append("lane \(i + 1) EuclidLine.\(k): \(va.laneFields[i][k] ?? "-") \u{2192} \(vb.laneFields[i][k] ?? "-")")
            }
        }
        return out
    }
    /// The ONE thing a load changes in every document, and it is not a control: the schema number. `makeInit()` builds a version-4 document and
    /// the first load stamps it 5 (`migrateMachinePairsIfNeeded`, Models.swift:5372 — it folds 8x8 State's machine pairs, of which a Fourfold
    /// document has none, so only the number moves). The whole-document comparison is made against the saved document with that stamp applied;
    /// `testLoadStampsTheSchemaNumberAndNothingElse` pins that the stamp is the only difference.
    private static let loadedFormatVersion = 5
    private static func stampedAsLoaded(_ d: PluginState) -> PluginState { var x = d; x.formatVersion = loadedFormatVersion; return x }

    private func checkWholeDocument(_ d: PluginState, _ name: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let loaded = try saveAndLoad(d, file: file, line: line)
        let saved = Self.stampedAsLoaded(d)
        XCTAssertEqual(loaded.formatVersion, Self.loadedFormatVersion, "[\(name)] a loaded document carries the current schema number", file: file, line: line)
        if loaded != saved {
            let diff = Self.differences(saved, loaded)
            XCTFail("[\(name)] the loaded document differs from the saved one (before \u{2192} after):\n" + (diff.isEmpty ? "(no stored field differs by description — an Equatable-only difference)" : diff.joined(separator: "\n")), file: file, line: line)
        }
        let again = try saveAndLoad(loaded, file: file, line: line)
        XCTAssertEqual(again, loaded, "[\(name)] a second save + load changed the document again (load is not idempotent)", file: file, line: line)
    }

    // MARK: - the tests

    func testMelodicControlsSurviveSaveAndLoad() throws { try checkControls(Self.melodic) }
    func testMelodicVariantControlsSurviveSaveAndLoad() throws { try checkControls(Self.melodicVariant) }
    func testDrumControlsSurviveSaveAndLoad() throws { try checkControls(Self.drum) }

    func testMelodicWholeDocumentSurvivesSaveAndLoad() throws { try checkWholeDocument(Self.melodic.document, "MELODIC") }
    func testMelodicVariantWholeDocumentSurvivesSaveAndLoad() throws { try checkWholeDocument(Self.melodicVariant.document, "MELODIC, VARIANT") }
    func testDrumWholeDocumentSurvivesSaveAndLoad() throws { try checkWholeDocument(Self.drum.document, "DRUM") }

    /// The starting points themselves: the fresh document, and the fresh document switched to DRUM, each come back whole — so a failure above is
    /// about a control, never about the base.
    func testFreshDocumentsSurviveSaveAndLoad() throws {
        try checkWholeDocument(Self.freshDocument(), "FRESH")
        try checkWholeDocument(Self.freshDrumDocument(), "FRESH, DRUM")
    }

    /// Unstamped, the fresh document differs from its loaded self in the schema number alone.
    func testLoadStampsTheSchemaNumberAndNothingElse() throws {
        let fresh = Self.freshDocument()
        XCTAssertEqual(fresh.formatVersion, 4, "makeInit() builds a version-4 document")
        XCTAssertEqual(Self.differences(fresh, try saveAndLoad(fresh)), ["PluginState.formatVersion: 4 \u{2192} 5"])
    }

    /// The drum document really is a drum session on all four lanes, and the melodic ones melodic (the header switch is per-lane `laneMode`).
    func testSessionModeSurvivesSaveAndLoad() throws {
        let drum = try saveAndLoad(Self.drum.document), melodic = try saveAndLoad(Self.melodic.document)
        XCTAssertEqual(Self.drum.document.euclideousLinesResolved.map { $0.laneMode }, [.drum, .drum, .drum, .drum], "MELODIC | DRUM: the drum document is built as a drum session")
        XCTAssertEqual(drum.euclideousLinesResolved.map { $0.laneMode }, [.drum, .drum, .drum, .drum], "MELODIC | DRUM did not survive save + load (EuclidLine.laneMode)")
        XCTAssertEqual(melodic.euclideousLinesResolved.map { $0.laneModeResolved }, [.melodic, .melodic, .melodic, .melodic], "a melodic session must load melodic (EuclidLine.laneMode)")
    }

    /// The riff grid as the PAGE writes it: `FourfoldRootView.onEditRiffs` stores all four legacy riff slots (`riffs`, four entries — slots 2-4
    /// are the retired riff boxes, always empty). Load keeps the one riff (`normalizeRiffsAtLoad`, PolyRiff.swift:197), so the grid's cells
    /// survive while the stored array goes from four entries to one. A legitimate rule, pinned here because it is why the documents above
    /// store the one-riff form: with the page's four-entry form the whole-document comparison would differ in `riffs` alone.
    func testRiffGridAsThePageWritesIt() throws {
        var d = Self.freshDocument()
        var riffs = d.riffsResolved
        riffs[0] = EuclideousRiff(steps: 8, ranks: [3, 0, 5, 1, 8, 0, 2, 6])
        d.riffs = riffs
        XCTAssertEqual(d.riffs?.count, 4, "the page writes the four legacy slots")
        let loaded = try saveAndLoad(d)
        XCTAssertEqual(loaded.riffsResolved[0], riffs[0], "RIFF grid cells did not survive save + load (PluginState.riffs[0])")
        XCTAssertEqual(loaded.euclideousLiveGridResolved, d.euclideousLiveGridResolved, "the riff that plays changed across save + load")
        XCTAssertEqual(loaded.riffs?.count, 1, "load keeps the one riff (normalizeRiffsAtLoad)")
        XCTAssertEqual(Self.differences(Self.stampedAsLoaded(d), loaded).map { String($0.prefix(18)) }, ["PluginState.riffs:"], "nothing but `riffs` may differ")
    }
}
