//  ExtendedPresetsTests.swift — THE 41 CONTROL-FAMILY PRESETS (Paul 2026-12-14): `EuclideousPresets.extended`, appended after the 22.
//  What is proved here, per preset: it is already in loaded form (a factory load and a save + load change nothing), it plays (every output its recipe
//  names carries notes), it leaves no stuck note, and its message stream is pinned at three window sizes. What it SOUNDS like is device-owed.

import XCTest

final class ExtendedPresetsTests: XCTestCase {

    private struct Ev { let sample: Int64; let cable: UInt8; let status: UInt8; let d1: UInt8; let d2: UInt8 }
    private final class Rec: MIDIEmitter {
        var ev: [Ev] = []
        var h: UInt64 = 0xcbf29ce484222325
        private func mix(_ v: UInt64) { h = (h ^ v) &* 0x100000001b3 }
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
            mix(UInt64(bitPattern: sampleTime)); mix(UInt64(cable)); mix(UInt64(b0)); mix(UInt64(b1)); mix(UInt64(b2))
            ev.append(Ev(sample: sampleTime, cable: cable, status: b0 & 0xF0, d1: b1, d2: b2))
        }
    }
    struct Stats {
        var hash: UInt64 = 0
        var ons = [Int](repeating: 0, count: 5)          // by cable: ALL, A, B, C, D
        var offs = [Int](repeating: 0, count: 5)
        var notes = [Set<UInt8>](repeating: [], count: 5)
        var velLo = 127, velHi = 0
        var ccs = 0
        var stuck = 0
    }

    /// The document as the app publishes it (the lines resolved, composed into the Euclideous cell's chain, built into a snapshot).
    private func box(for s0: PluginState) -> SnapshotBox {
        var st = s0
        st.machines.append(Machine(machineID: FourfoldCompose.machineID, type: .euclid))
        let input = FourfoldCompose.Input(lines: st.euclideousLinesResolved, riff: st.euclideousRiffResolved, riffs: st.riffsResolved,
                                          activeRiff: st.activeRiffResolved, soloMask: st.euclideousSoloMaskResolved,
                                          locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
        return SnapshotBuilder.build(from: st)
    }
    /// 32 bars at 120 BPM under a held C-major triad, then the stop edge, at `frames` frames a window.
    private func render(_ s: PluginState, frames: UInt32) -> Stats {
        let b = box(for: s)
        let pool = NotePool()
        for n in [60, 64, 67] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
        let router = Router(); var diag = KernelDiag(); let e = Rec()
        let sr = 48_000.0, tempo = 120.0
        let totalFrames = Int(32 * 4 * 60.0 / tempo * sr)
        var done = 0, beat = 0.0, ts = 0.0
        while done < totalFrames {
            let n = UInt32(min(Int(frames), totalFrames - done))
            router.process(box: b, pool: pool, playing: true, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: n, out: e, diag: &diag)
            done += Int(n); beat += Double(n) * tempo / 60.0 / sr; ts += Double(n)
        }
        router.process(box: b, pool: pool, playing: false, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
        var st = Stats(); st.hash = e.h
        var sounding: [UInt32: Int] = [:]
        for v in e.ev {
            let c = Int(min(v.cable, 4))
            let key = UInt32(v.cable) << 8 | UInt32(v.d1)
            if v.status == 0x90 && v.d2 > 0 {
                st.ons[c] += 1; st.notes[c].insert(v.d1); st.velLo = min(st.velLo, Int(v.d2)); st.velHi = max(st.velHi, Int(v.d2))
                sounding[key, default: 0] += 1
            } else if v.status == 0x80 || v.status == 0x90 {
                st.offs[c] += 1; sounding[key, default: 0] -= 1
            } else if v.status == 0xB0 { st.ccs += 1 }
        }
        st.stuck = sounding.values.filter { $0 != 0 }.count
        return st
    }

    /// What a factory load does to a builder's document (`FourfoldAudioUnit.replaceDocumentKeepingRig`'s normalisers).
    private func factoryLoaded(_ d0: PluginState) -> PluginState {
        var d = d0
        d.migrateLegacyRoutingIfNeeded()
        d.normalizeSourcesAtLoad(); d.normalizeHocketAtLoad(); d.normalizeRiffSourcesAtLoad(); d.normalizeEuclidFromAtLoad(); d.normalizeGridChanceAtLoad()
        return d
    }

    private func savedAndLoaded(_ d: PluginState) throws -> PluginState {
        try XCTUnwrap(PresetStore.decode(try XCTUnwrap(PresetStore.encode(d))))
    }

    // MARK: - the roster

    func testTheRosterIsTheTwentyTwoThenTheFortyOne() {
        XCTAssertEqual(EuclideousPresets.extendedMelodic.count, 28)
        XCTAssertEqual(EuclideousPresets.extendedDrum.count, 13)
        XCTAssertEqual(EuclideousPresets.extended.count, 41)
        let names = EuclideousPresets.roster.map { $0.name }
        XCTAssertEqual(Array(names.prefix(EuclideousPresets.all.count)), EuclideousPresets.all.map { $0.name }, "the 22 keep their places: a host stores a factory preset by NUMBER")
        XCTAssertEqual(Array(names.suffix(41)), EuclideousPresets.extended.map { $0.name })
        XCTAssertEqual(Set(names).count, names.count, "two factory presets share a name (the AU finds a preset by name)")
    }

    func testEachSessionIsAllMelodicOrAllDrum() {
        for (name, make) in EuclideousPresets.extendedMelodic { XCTAssertEqual(make().euclideousLinesResolved.map { $0.laneModeResolved }, [.melodic, .melodic, .melodic, .melodic], name) }
        for (name, make) in EuclideousPresets.extendedDrum { XCTAssertEqual(make().euclideousLinesResolved.map { $0.laneModeResolved }, [.drum, .drum, .drum, .drum], name) }
    }

    // MARK: - already in loaded form

    /// A factory load changes nothing but the schema number, and neither does a save + load — so the session a user gets is the one the builder wrote.
    func testAFactoryLoadAndASaveAndLoadChangeNothing() throws {
        for (name, make) in EuclideousPresets.extended {
            let d = make()
            XCTAssertEqual(d.euclideousLines?.count, 4, "\(name): the four lanes are spelled out")
            var loaded = factoryLoaded(d); loaded.formatVersion = d.formatVersion
            XCTAssertEqual(loaded, d, "\(name): a factory load changed the document")
            var back = try savedAndLoaded(d); back.formatVersion = d.formatVersion
            XCTAssertEqual(back, d, "\(name): save + load changed the document")
            XCTAssertEqual(make(), d, "\(name): the builder is not deterministic")
        }
    }

    // MARK: - it plays

    /// Which of outputs A–D carry notes, per preset — the recipe's routing (a drum session: main drums on A, kits on B).
    private static let outputs: [String: String] = [
        "EUCLID OFFSETS": "ABCD", "EUCLID POLYMETER": "ABCD", "EUCLID FOLLOW": "ABCD", "EUCLID RATES": "ABCD", "EUCLID INTERLOCK": "AB",
        "RIFF BLOCK CHORDS": "ABCD", "RIFF STEP DRIFT": "ABC", "RIFF WINDOWS": "ABCD", "RIFF CHANCE": "ABCD",
        "STACK ROLES": "ABC", "STACK ANSWERS": "ABC", "STACK STRUM": "ABC",
        "CHORD 4 AGAINST 3": "ABCD", "CHORD BORROWED": "ABC", "CHORD BY RIFF": "ABC",
        "MIDI ADD COLOUR": "ABC", "MIDI SOLO LANE": "ABCD",
        "VEL ACCENT CYCLE": "ABC", "GATE SHORT LONG": "AC",
        "FILL CLIMB": "ABC", "FILL BREAK STUTTER": "ABC",
        "ALT OCTAVE BARS": "ABC", "ALT ECHO OUTPUT": "ABC",
        "RESET MELODY 5": "ABC", "RESET CHAIN 2 1 1": "ABCD",
        "RATCH ROLLS": "ABC", "CC RIFF FILTER": "AC", "CC HIT RAMP": "AC",
    ]

    func testEveryPresetPlaysOnItsOutputsAndLeavesNoStuckNote() {
        for (name, make) in EuclideousPresets.extended {
            let s = render(make(), frames: 480)
            let want = Self.outputs[name] ?? "AB"
            let got = (1...4).filter { s.ons[$0] > 0 }.map { ["A", "B", "C", "D"][$0 - 1] }.joined()
            XCTAssertEqual(got, want, "\(name): the outputs that carry notes")
            XCTAssertGreaterThan(s.ons[0], 100, "\(name): 32 bars should hold more than a hundred notes")
            if !name.hasPrefix("CC ") { XCTAssertEqual(s.ccs, 0, "\(name): no CC slot is on") }
            XCTAssertEqual(s.stuck, 0, "\(name): a note was left sounding after the stop")
            XCTAssertEqual(s.ons, s.offs, "\(name): every note-on has its note-off, output by output")
        }
    }

    /// The recipe's named effect is audible in the stream, where the stream can show it.
    func testTheNamedControlsReachTheStream() {
        func stats(_ name: String) -> Stats { render(EuclideousPresets.extended.first { $0.name == name }!.make(), frames: 480) }
        for name in ["CC RIFF FILTER", "CC HIT RAMP"] { XCTAssertGreaterThan(stats(name).ccs, 500, "\(name): controller messages") }
        for (name, lo, hi) in [("EUCLID POLYMETER", 50, 118), ("RIFF BLOCK CHORDS", 40, 120), ("VEL ACCENT CYCLE", 45, 122), ("DRUM ACCENT WALK", 55, 122), ("DRUM GHOST GAPS", 20, 110)] {
            let s = stats(name)
            XCTAssertEqual(s.velLo, lo, "\(name): the quietest note is the walk's MIN"); XCTAssertEqual(s.velHi, hi, "\(name): the loudest note is the walk's MAX")
        }
        let solo = stats("MIDI SOLO LANE").notes[4]
        XCTAssertTrue(solo.allSatisfy { [0, 4, 7].contains(Int($0) % 12) }, "MIDI SOLO LANE: output D plays only the held chord's notes (C E G)")
        XCTAssertEqual(solo.min(), 60, "MIDI SOLO LANE: OCTAVES KEEP — the lowest note is the lowest one held")
        XCTAssertEqual(stats("DRUM TOM FILL").notes[2], [41, 45, 48, 49, 50], "DRUM TOM FILL: the four toms and the LAND crash leave on the kit output")
        XCTAssertEqual(stats("DRUM KIT ROTATION").notes[2], [45, 47], "DRUM KIT ROTATION: the two toms")
        XCTAssertEqual(stats("DRUM PASS CRASH").notes[2], [49], "DRUM PASS CRASH: the crash")
    }

    // MARK: - the stream is pinned

    /// Preset × window size → (hash, note-ons on ALL). CAPTURED 2026-12-14 on the engine at origin/main e55a521b. A changed hash with no engine change meant is a bug.
    private let golden: [String: (UInt64, Int)] = [
        "ALT ECHO OUTPUT|137": (14951921012126542859, 232),
        "ALT ECHO OUTPUT|4096": (2342761898172800807, 232),
        "ALT ECHO OUTPUT|480": (8065335464310375999, 232),
        "ALT OCTAVE BARS|137": (1614461667694089855, 229),
        "ALT OCTAVE BARS|4096": (1649471166268378807, 229),
        "ALT OCTAVE BARS|480": (6123212496579715543, 229),
        "CC HIT RAMP|137": (2899006761990802418, 128),
        "CC HIT RAMP|4096": (1952783496062741172, 128),
        "CC HIT RAMP|480": (17209278174675716039, 128),
        "CC RIFF FILTER|137": (13164906613122992256, 256),
        "CC RIFF FILTER|4096": (3387388260247083516, 256),
        "CC RIFF FILTER|480": (268475809009190550, 256),
        "CHORD 4 AGAINST 3|137": (11447583511688311543, 684),
        "CHORD 4 AGAINST 3|4096": (10165889194731895673, 684),
        "CHORD 4 AGAINST 3|480": (6991374621263177345, 684),
        "CHORD BORROWED|137": (2888990039795733607, 320),
        "CHORD BORROWED|4096": (16765256640781141537, 320),
        "CHORD BORROWED|480": (12262359428462823981, 320),
        "CHORD BY RIFF|137": (15815932644747622397, 240),
        "CHORD BY RIFF|4096": (6626885405793336565, 240),
        "CHORD BY RIFF|480": (1467618289236021325, 240),
        "DRUM ACCENT WALK|137": (7416148068665274259, 672),
        "DRUM ACCENT WALK|4096": (4151498903681748175, 672),
        "DRUM ACCENT WALK|480": (4695008495321372847, 672),
        "DRUM FILL GAPS|137": (15989201247474506795, 598),
        "DRUM FILL GAPS|4096": (6555321593184335477, 598),
        "DRUM FILL GAPS|480": (13144597931745348911, 598),
        "DRUM GATE CHOKE|137": (8810754226302448381, 544),
        "DRUM GATE CHOKE|4096": (12410428139339473997, 544),
        "DRUM GATE CHOKE|480": (11536956726846797813, 544),
        "DRUM GHOST GAPS|137": (14036541736209091099, 736),
        "DRUM GHOST GAPS|4096": (14608178146506573829, 736),
        "DRUM GHOST GAPS|480": (1780785214230368993, 736),
        "DRUM KIT ROTATION|137": (16536711546725883403, 544),
        "DRUM KIT ROTATION|4096": (11563865709561596685, 544),
        "DRUM KIT ROTATION|480": (1418524153416068541, 544),
        "DRUM LIMBS|137": (5371923249355949149, 778),
        "DRUM LIMBS|4096": (12701559981731557689, 778),
        "DRUM LIMBS|480": (5554275737572368637, 778),
        "DRUM OFFBEAT HATS|137": (973613201008942207, 416),
        "DRUM OFFBEAT HATS|4096": (13672735703753918905, 416),
        "DRUM OFFBEAT HATS|480": (13748616806770702269, 416),
        "DRUM PASS CRASH|137": (14125701589982941357, 552),
        "DRUM PASS CRASH|4096": (3779347631488885221, 552),
        "DRUM PASS CRASH|480": (13871829317702023265, 552),
        "DRUM POLYMETER|137": (2103890932419545311, 1270),
        "DRUM POLYMETER|4096": (10106352125435787067, 1270),
        "DRUM POLYMETER|480": (16895981146189723921, 1270),
        "DRUM RATCH HATS|137": (18221560112205987187, 574),
        "DRUM RATCH HATS|4096": (8936021106732272721, 574),
        "DRUM RATCH HATS|480": (10586965289664691993, 574),
        "DRUM SHARED KIT|137": (5333475743151824773, 653),
        "DRUM SHARED KIT|4096": (6807711850939850799, 653),
        "DRUM SHARED KIT|480": (14034844180978612695, 653),
        "DRUM SNARE SWAP|137": (16547221355084480437, 576),
        "DRUM SNARE SWAP|4096": (15092361809051513149, 576),
        "DRUM SNARE SWAP|480": (4769126220743912753, 576),
        "DRUM TOM FILL|137": (15632140253013880127, 672),
        "DRUM TOM FILL|4096": (14044655692238173791, 672),
        "DRUM TOM FILL|480": (16194519806374977367, 672),
        "EUCLID FOLLOW|137": (14289350169230438685, 640),
        "EUCLID FOLLOW|4096": (11523826776835261693, 640),
        "EUCLID FOLLOW|480": (7861183765353348005, 640),
        "EUCLID INTERLOCK|137": (12547307264981266437, 1024),
        "EUCLID INTERLOCK|4096": (17464242070155780173, 1024),
        "EUCLID INTERLOCK|480": (7104426913549838971, 1024),
        "EUCLID OFFSETS|137": (7219573179873142303, 640),
        "EUCLID OFFSETS|4096": (6260067707616643969, 640),
        "EUCLID OFFSETS|480": (14498490957282920563, 640),
        "EUCLID POLYMETER|137": (6608985847026360201, 952),
        "EUCLID POLYMETER|4096": (1417001233897014377, 952),
        "EUCLID POLYMETER|480": (5523574994658028777, 952),
        "EUCLID RATES|137": (9985094161264988637, 480),
        "EUCLID RATES|4096": (14195873364873926945, 480),
        "EUCLID RATES|480": (7395840291139348445, 480),
        "FILL BREAK STUTTER|137": (10479077341955047511, 388),
        "FILL BREAK STUTTER|4096": (8682138162439407199, 388),
        "FILL BREAK STUTTER|480": (8130464479048231355, 388),
        "FILL CLIMB|137": (7898928985704977697, 216),
        "FILL CLIMB|4096": (17130277459607066875, 216),
        "FILL CLIMB|480": (1652690140803544153, 216),
        "GATE SHORT LONG|137": (6920008033806602281, 256),
        "GATE SHORT LONG|4096": (4988148562919297269, 256),
        "GATE SHORT LONG|480": (1466242787680974093, 256),
        "MIDI ADD COLOUR|137": (13079311050543111313, 296),
        "MIDI ADD COLOUR|4096": (13225423533822014137, 296),
        "MIDI ADD COLOUR|480": (12788904651815915277, 296),
        "MIDI SOLO LANE|137": (6517389824314649805, 464),
        "MIDI SOLO LANE|4096": (4929315404260343061, 464),
        "MIDI SOLO LANE|480": (18231804903891779737, 464),
        "RATCH ROLLS|137": (1071861958869027211, 298),
        "RATCH ROLLS|4096": (10279778965812769877, 298),
        "RATCH ROLLS|480": (6651408434649011729, 298),
        "RESET CHAIN 2 1 1|137": (457397108813765585, 712),
        "RESET CHAIN 2 1 1|4096": (12581080269024918581, 712),
        "RESET CHAIN 2 1 1|480": (8482149841858724589, 712),
        "RESET MELODY 5|137": (160109151212305959, 229),
        "RESET MELODY 5|4096": (4161772173878047807, 229),
        "RESET MELODY 5|480": (883157270643135599, 229),
        "RIFF BLOCK CHORDS|137": (228694443039133973, 640),
        "RIFF BLOCK CHORDS|4096": (8765393612882798867, 640),
        "RIFF BLOCK CHORDS|480": (2986838431887477525, 640),
        "RIFF CHANCE|137": (11162481994998604073, 840),
        "RIFF CHANCE|4096": (878602941900987277, 840),
        "RIFF CHANCE|480": (867110923259778381, 840),
        "RIFF STEP DRIFT|137": (4559260927556241449, 480),
        "RIFF STEP DRIFT|4096": (8301879679982627097, 480),
        "RIFF STEP DRIFT|480": (15083417940208190009, 480),
        "RIFF WINDOWS|137": (13351135195524683749, 616),
        "RIFF WINDOWS|4096": (7320828540019519741, 616),
        "RIFF WINDOWS|480": (15992066987994274301, 616),
        "STACK ANSWERS|137": (8049796716540509561, 224),   // RE-PINNED 2026-12-23: WHEN = REST, GAP and FIRST — its order moves on per note it plays (Paul: "at least two cells lit but only one is sounding"); the same steps play, other cells on them
        "STACK ANSWERS|4096": (16323276291692103437, 224),
        "STACK ANSWERS|480": (7450194301444572997, 224),
        "STACK ROLES|137": (15881124151959668093, 976),
        "STACK ROLES|4096": (10813440335160016333, 976),
        "STACK ROLES|480": (15517452634006970857, 976),
        "STACK STRUM|137": (11786995244880506585, 336),
        "STACK STRUM|4096": (953505680339523599, 336),
        "STACK STRUM|480": (1842078697746949267, 336),
        "VEL ACCENT CYCLE|137": (304935667852180117, 640),
        "VEL ACCENT CYCLE|4096": (9829000525061543001, 640),
        "VEL ACCENT CYCLE|480": (7669223897055877853, 640),
    ]

    func testEveryPresetRendersTheSameStreamAtEveryWindowSize() {
        for (name, make) in EuclideousPresets.extended {
            for frames in [UInt32(480), 137, 4096] {
                let key = "\(name)|\(frames)"
                let got = render(make(), frames: frames)
                guard let want = golden[key] else { XCTFail("CAPTURE \"\(key)\": (\(got.hash), \(got.ons[0])),"); continue }
                XCTAssertEqual(got.ons[0], want.1, "\(key): note-on count")
                XCTAssertEqual(got.hash, want.0, "\(key): the message stream (sample, cable, status+channel, data) must be bit-identical")
            }
        }
    }
}
