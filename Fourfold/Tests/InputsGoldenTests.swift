//  InputsGoldenTests.swift — INPUTS + HARMONY ferry (2026-11-06) §10 test 1: golden renders captured BEFORE any change. The default document and every factory preset, through the FOURFOLD chain (`FourfoldCompose`, the path the AU publishes),
//  32 bars at 120 BPM in 480-frame windows, under the page's MIDI mode ADD, REPLACE and ROOT (which become each lane's fallback mode, ferry 1.1) and four hold scenarios — nothing held; a held C-major triad with OCTAVES KEEP; the same with
//  OCTAVES IGNORE; the triad held for 8 bars then released (ROOT latches its transpose) — hashing every message in emission order (sample, cable, status+channel, note, velocity). With FREEZE 0, SUSTAIN off and SLIP 0 (every
//  factory document: none sets any) the stream must stay bit-identical after the ferry: a changed hash here is a bug, not a re-baseline. CAPTURED on origin/main 4cb3c12, before the ferry.

import XCTest

private final class InputsGoldenEmitter: MIDIEmitter {
    var h: UInt64 = 0xcbf29ce484222325
    var events = 0, ons = 0
    private func mix(_ v: UInt64) { h = (h ^ v) &* 0x100000001b3 }
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        mix(UInt64(bitPattern: sampleTime)); mix(UInt64(cable)); mix(UInt64(b0)); mix(UInt64(b1)); mix(UInt64(b2))
        events += 1
        if b0 & 0xF0 == 0x90 && b2 > 0 { ons += 1 }
    }
}

final class InputsGoldenTests: GateLegacyDefaultsTestCase {   // GATE FULL RANGE: pins captured at the old 1/16 gate
    enum Hold: String, CaseIterable { case none = "nothing held", keep = "held, KEEP", ignore = "held, IGNORE", released = "held 8 bars then released" }

    private func box(for s0: PluginState, mode: MidiMode, octaves: MidiOctaves) -> SnapshotBox {
        var st = s0
        st.euclideousSameNoteGuard = false   // the pre-guard stream, as the other goldens pin
        var plan = st.sourcePlanResolved; plan.midiMode = mode; plan.midiOctaves = octaves; st.euclideousSourcePlan = plan
        st.machines.append(Machine(machineID: FourfoldCompose.machineID, type: .euclid))
        let input = FourfoldCompose.Input(lines: st.euclideousLinesResolved, riff: st.euclideousRiffResolved, riffs: st.riffsResolved,
                                          activeRiff: st.activeRiffResolved, soloMask: st.euclideousSoloMaskResolved,
                                          locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
        return SnapshotBuilder.build(from: st)
    }

    private func render(_ s: PluginState, mode: MidiMode, hold: Hold) -> (hash: UInt64, events: Int, ons: Int) {
        let b = box(for: s, mode: mode, octaves: hold == .ignore ? .ignore : .keep)
        let pool = NotePool()
        let notes: [UInt8] = [60, 64, 67]
        if hold != .none { for n in notes { pool.noteOn(n, velocity: 100, channel: 0) } }
        let router = Router(); var diag = KernelDiag(); let e = InputsGoldenEmitter()
        let sr = 48_000.0, tempo = 120.0, frames: UInt32 = 480
        let totalFrames = Int(32 * 4 * 60.0 / tempo * sr)
        var done = 0, beat = 0.0, ts = 0.0, released = false
        while done < totalFrames {
            if hold == .released, !released, beat >= 32 { for n in notes { pool.noteOff(n) }; released = true }
            let n = UInt32(min(Int(frames), totalFrames - done))
            router.process(box: b, pool: pool, playing: true, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: n, out: e, diag: &diag)
            done += Int(n); beat += Double(n) * tempo / 60.0 / sr; ts += Double(n)
        }
        router.process(box: b, pool: pool, playing: false, beatPos: beat, tempo: tempo, sampleRate: sr, timestampSample: ts, frameCount: 512, out: e, diag: &diag)
        return (e.h, e.events, e.ons)
    }

    private var documents: [(name: String, make: () -> PluginState)] {
        [("(default)", { PluginState.makeInit() })] + EuclideousPresets.all.map { ($0.name, $0.make) }
    }

    /// "document|scenario|mode" → (hash, events, note-ons).
    /// GATE TAB (2026-12-09): 276 hashes re-pinned — lengths now come from each part's gate walk and velocity steps in 4 levels; every message count and note-on count is unchanged.
    private let golden: [String: (UInt64, Int, Int)] = [
        // DEFAULT DOC RE-BASELINED (Paul 2026-11-18): the fresh default is now MIDI IN + CHORDS grid 1 (was KEY)
        // and the default riff is a plain ascending run (was the arch R1) — so the "(default)" stream legitimately
        // moves. The 20 factory presets set `sourceMode = .key` + pin the arch riff, so THEY stay bit-identical
        // (unchanged below). These 12 entries are re-captured from the CAPTURE output of this very test:
        // RE-PINNED 2026-11-22 for the 22-preset roster (preset redesign b22ef71/c2788bf/943a7e3), engine unchanged:
        // rebuilt ARPEGGIO LADDER / KOTEKAN / PING-PONG LEAD / SCALE WALK re-captured, the new presets added, retired names dropped.
        "(default)|held 8 bars then released|ADD": (14002407489413501181, 1024, 512),
        "(default)|held 8 bars then released|REPLACE": (17649048412014348929, 1024, 512),
        "(default)|held 8 bars then released|ROOT": (2579919208685742101, 1024, 512),
        "(default)|held, IGNORE|ADD": (2815953327654695269, 1024, 512),
        "(default)|held, IGNORE|REPLACE": (2377876122499171741, 1024, 512),
        "(default)|held, IGNORE|ROOT": (2579919208685742101, 1024, 512),
        "(default)|held, KEEP|ADD": (3419603985989220389, 1024, 512),
        "(default)|held, KEEP|REPLACE": (7521693760184008773, 1024, 512),
        "(default)|held, KEEP|ROOT": (2579919208685742101, 1024, 512),
        "(default)|nothing held|ADD": (6696811531888950933, 1024, 512),
        "(default)|nothing held|REPLACE": (6696811531888950933, 1024, 512),
        "(default)|nothing held|ROOT": (6696811531888950933, 1024, 512),
        "ARPEGGIO LADDER|held 8 bars then released|ADD": (7662733849237682561, 4224, 2112),
        "ARPEGGIO LADDER|held 8 bars then released|REPLACE": (4506344811274981261, 4224, 2112),
        "ARPEGGIO LADDER|held 8 bars then released|ROOT": (7028661087115511165, 4224, 2112),
        "ARPEGGIO LADDER|held, IGNORE|ADD": (8909186723646137917, 4224, 2112),
        "ARPEGGIO LADDER|held, IGNORE|REPLACE": (12687587158695352133, 4224, 2112),
        "ARPEGGIO LADDER|held, IGNORE|ROOT": (7028661087115511165, 4224, 2112),
        "ARPEGGIO LADDER|held, KEEP|ADD": (4714219455076442693, 4224, 2112),
        "ARPEGGIO LADDER|held, KEEP|REPLACE": (12492665501949761077, 4224, 2112),
        "ARPEGGIO LADDER|held, KEEP|ROOT": (7028661087115511165, 4224, 2112),
        "ARPEGGIO LADDER|nothing held|ADD": (7726986835251504157, 4224, 2112),
        "ARPEGGIO LADDER|nothing held|REPLACE": (7726986835251504157, 4224, 2112),
        "ARPEGGIO LADDER|nothing held|ROOT": (7726986835251504157, 4224, 2112),
        "CANON|held 8 bars then released|ADD": (4970437172945510345, 4224, 2112),
        "CANON|held 8 bars then released|REPLACE": (17556668245529660685, 4224, 2112),
        "CANON|held 8 bars then released|ROOT": (13595063904104193597, 4224, 2112),
        "CANON|held, IGNORE|ADD": (11879651434796335077, 4224, 2112),
        "CANON|held, IGNORE|REPLACE": (7544112445436541453, 4224, 2112),
        "CANON|held, IGNORE|ROOT": (13595063904104193597, 4224, 2112),
        "CANON|held, KEEP|ADD": (14257383640778468749, 4224, 2112),
        "CANON|held, KEEP|REPLACE": (11578555028361663533, 4224, 2112),
        "CANON|held, KEEP|ROOT": (13595063904104193597, 4224, 2112),
        "CANON|nothing held|ADD": (13149906402947647037, 4224, 2112),
        "CANON|nothing held|REPLACE": (13149906402947647037, 4224, 2112),
        "CANON|nothing held|ROOT": (13149906402947647037, 4224, 2112),
        "CHORD ARP|held 8 bars then released|ADD": (15490899741998656357, 2192, 1096),
        "CHORD ARP|held 8 bars then released|REPLACE": (4340330188427542261, 2192, 1096),
        "CHORD ARP|held 8 bars then released|ROOT": (14901976755316190757, 2192, 1096),
        "CHORD ARP|held, IGNORE|ADD": (4506492637400721389, 2192, 1096),
        "CHORD ARP|held, IGNORE|REPLACE": (3776577700906286181, 2192, 1096),
        "CHORD ARP|held, IGNORE|ROOT": (14901976755316190757, 2192, 1096),
        "CHORD ARP|held, KEEP|ADD": (10481435462738584901, 2192, 1096),
        "CHORD ARP|held, KEEP|REPLACE": (11510998991832225629, 2192, 1096),
        "CHORD ARP|held, KEEP|ROOT": (14901976755316190757, 2192, 1096),
        "CHORD ARP|nothing held|ADD": (8349913748930658517, 2192, 1096),
        "CHORD ARP|nothing held|REPLACE": (8349913748930658517, 2192, 1096),
        "CHORD ARP|nothing held|ROOT": (8349913748930658517, 2192, 1096),
        "COLOUR CHORDS|held 8 bars then released|ADD": (7093943298121629581, 2192, 1096),
        "COLOUR CHORDS|held 8 bars then released|REPLACE": (16642630538816276837, 2192, 1096),
        "COLOUR CHORDS|held 8 bars then released|ROOT": (15527289214483895877, 2192, 1096),
        "COLOUR CHORDS|held, IGNORE|ADD": (16799968739345960853, 2192, 1096),
        "COLOUR CHORDS|held, IGNORE|REPLACE": (3776577700906286181, 2192, 1096),
        "COLOUR CHORDS|held, IGNORE|ROOT": (15527289214483895877, 2192, 1096),
        "COLOUR CHORDS|held, KEEP|ADD": (7281504733212844349, 2192, 1096),
        "COLOUR CHORDS|held, KEEP|REPLACE": (11510998991832225629, 2192, 1096),
        "COLOUR CHORDS|held, KEEP|ROOT": (15527289214483895877, 2192, 1096),
        "COLOUR CHORDS|nothing held|ADD": (7345148999935171349, 2192, 1096),
        "COLOUR CHORDS|nothing held|REPLACE": (7345148999935171349, 2192, 1096),
        "COLOUR CHORDS|nothing held|ROOT": (7345148999935171349, 2192, 1096),
        "FILL RUN|held 8 bars then released|ADD": (9263205630967512207, 784, 392),
        "FILL RUN|held 8 bars then released|REPLACE": (12293188291959921639, 784, 392),
        "FILL RUN|held 8 bars then released|ROOT": (5926535965913285367, 784, 392),
        "FILL RUN|held, IGNORE|ADD": (7949278991361471103, 784, 392),
        "FILL RUN|held, IGNORE|REPLACE": (2151110577741828679, 784, 392),
        "FILL RUN|held, IGNORE|ROOT": (5926535965913285367, 784, 392),
        "FILL RUN|held, KEEP|ADD": (2421979270508608735, 784, 392),
        "FILL RUN|held, KEEP|REPLACE": (6672588922912631711, 784, 392),
        "FILL RUN|held, KEEP|ROOT": (5926535965913285367, 784, 392),
        "FILL RUN|nothing held|ADD": (5938139159359432999, 784, 392),
        "FILL RUN|nothing held|REPLACE": (5938139159359432999, 784, 392),
        "FILL RUN|nothing held|ROOT": (5938139159359432999, 784, 392),
        "FIVE ON EIGHT|held 8 bars then released|ADD": (886609418136158561, 1384, 692),
        "FIVE ON EIGHT|held 8 bars then released|REPLACE": (603016525453442289, 1384, 692),
        "FIVE ON EIGHT|held 8 bars then released|ROOT": (4566060037665552689, 1384, 692),
        "FIVE ON EIGHT|held, IGNORE|ADD": (6609899145179377961, 1384, 692),
        "FIVE ON EIGHT|held, IGNORE|REPLACE": (17290288972155124309, 1384, 692),
        "FIVE ON EIGHT|held, IGNORE|ROOT": (4566060037665552689, 1384, 692),
        "FIVE ON EIGHT|held, KEEP|ADD": (1038622873875544629, 1384, 692),
        "FIVE ON EIGHT|held, KEEP|REPLACE": (2424206097983946789, 1384, 692),
        "FIVE ON EIGHT|held, KEEP|ROOT": (4566060037665552689, 1384, 692),
        "FIVE ON EIGHT|nothing held|ADD": (15909200537108206905, 1384, 692),
        "FIVE ON EIGHT|nothing held|REPLACE": (15909200537108206905, 1384, 692),
        "FIVE ON EIGHT|nothing held|ROOT": (15909200537108206905, 1384, 692),
        "HELD CHORDS|held 8 bars then released|ADD": (11804909167579110173, 224, 112),
        "HELD CHORDS|held 8 bars then released|REPLACE": (14641912111233631125, 224, 112),
        "HELD CHORDS|held 8 bars then released|ROOT": (12852179229725585673, 224, 112),
        "HELD CHORDS|held, IGNORE|ADD": (3245581421548357593, 224, 112),
        "HELD CHORDS|held, IGNORE|REPLACE": (14919861105908276385, 224, 112),
        "HELD CHORDS|held, IGNORE|ROOT": (12852179229725585673, 224, 112),
        "HELD CHORDS|held, KEEP|ADD": (2339218750984268793, 224, 112),
        "HELD CHORDS|held, KEEP|REPLACE": (9659906073975056137, 224, 112),
        "HELD CHORDS|held, KEEP|ROOT": (12852179229725585673, 224, 112),
        "HELD CHORDS|nothing held|ADD": (11121748024529958737, 224, 112),
        "HELD CHORDS|nothing held|REPLACE": (11121748024529958737, 224, 112),
        "HELD CHORDS|nothing held|ROOT": (11121748024529958737, 224, 112),
        "HELD RIFF|held 8 bars then released|ADD": (15621200843208373529, 272, 136),
        "HELD RIFF|held 8 bars then released|REPLACE": (12671637740807153809, 272, 136),
        "HELD RIFF|held 8 bars then released|ROOT": (6746174738611115885, 272, 136),
        "HELD RIFF|held, IGNORE|ADD": (10285366720504410805, 272, 136),
        "HELD RIFF|held, IGNORE|REPLACE": (16881361576618482197, 272, 136),
        "HELD RIFF|held, IGNORE|ROOT": (6746174738611115885, 272, 136),
        "HELD RIFF|held, KEEP|ADD": (4067073651060761453, 272, 136),
        "HELD RIFF|held, KEEP|REPLACE": (4052460626275096125, 272, 136),
        "HELD RIFF|held, KEEP|ROOT": (6746174738611115885, 272, 136),
        "HELD RIFF|nothing held|ADD": (12664081305197055477, 272, 136),
        "HELD RIFF|nothing held|REPLACE": (12664081305197055477, 272, 136),
        "HELD RIFF|nothing held|ROOT": (12664081305197055477, 272, 136),
        "KOTEKAN|held 8 bars then released|ADD": (2362839781752935093, 1152, 576),
        "KOTEKAN|held 8 bars then released|REPLACE": (993250041641360533, 1152, 576),
        "KOTEKAN|held 8 bars then released|ROOT": (4181335918813644085, 1152, 576),
        "KOTEKAN|held, IGNORE|ADD": (2885139345320303109, 1152, 576),
        "KOTEKAN|held, IGNORE|REPLACE": (2885139345320303109, 1152, 576),
        "KOTEKAN|held, IGNORE|ROOT": (4181335918813644085, 1152, 576),
        "KOTEKAN|held, KEEP|ADD": (9673854387693261925, 1152, 576),
        "KOTEKAN|held, KEEP|REPLACE": (2224279978034777365, 1152, 576),
        "KOTEKAN|held, KEEP|ROOT": (4181335918813644085, 1152, 576),
        "KOTEKAN|nothing held|ADD": (8298458236800495509, 1152, 576),
        "KOTEKAN|nothing held|REPLACE": (8298458236800495509, 1152, 576),
        "KOTEKAN|nothing held|ROOT": (8298458236800495509, 1152, 576),
        "MIRROR LINE|held 8 bars then released|ADD": (13201207886168101021, 1664, 832),
        "MIRROR LINE|held 8 bars then released|REPLACE": (9074945645049214361, 1664, 832),
        "MIRROR LINE|held 8 bars then released|ROOT": (5619444733825069925, 1664, 832),
        "MIRROR LINE|held, IGNORE|ADD": (11759840484316010773, 1664, 832),
        "MIRROR LINE|held, IGNORE|REPLACE": (4019737787389458813, 1664, 832),
        "MIRROR LINE|held, IGNORE|ROOT": (5619444733825069925, 1664, 832),
        "MIRROR LINE|held, KEEP|ADD": (9110556374095042517, 1664, 832),
        "MIRROR LINE|held, KEEP|REPLACE": (9523952578846401229, 1664, 832),
        "MIRROR LINE|held, KEEP|ROOT": (5619444733825069925, 1664, 832),
        "MIRROR LINE|nothing held|ADD": (17381111758243605357, 1664, 832),
        "MIRROR LINE|nothing held|REPLACE": (17381111758243605357, 1664, 832),
        "MIRROR LINE|nothing held|ROOT": (17381111758243605357, 1664, 832),
        "PARALLEL FIFTH|held 8 bars then released|ADD": (13409910770022777073, 1664, 832),
        "PARALLEL FIFTH|held 8 bars then released|REPLACE": (2812323459888530561, 1664, 832),
        "PARALLEL FIFTH|held 8 bars then released|ROOT": (10507174506090711677, 1664, 832),
        "PARALLEL FIFTH|held, IGNORE|ADD": (13594572797974953853, 1664, 832),
        "PARALLEL FIFTH|held, IGNORE|REPLACE": (6005145406850689349, 1664, 832),
        "PARALLEL FIFTH|held, IGNORE|ROOT": (10507174506090711677, 1664, 832),
        "PARALLEL FIFTH|held, KEEP|ADD": (13210737385992187501, 1664, 832),
        "PARALLEL FIFTH|held, KEEP|REPLACE": (2231911787840536485, 1664, 832),
        "PARALLEL FIFTH|held, KEEP|ROOT": (10507174506090711677, 1664, 832),
        "PARALLEL FIFTH|nothing held|ADD": (3245544164292726901, 1664, 832),
        "PARALLEL FIFTH|nothing held|REPLACE": (3245544164292726901, 1664, 832),
        "PARALLEL FIFTH|nothing held|ROOT": (3245544164292726901, 1664, 832),
        "PING-PONG LEAD|held 8 bars then released|ADD": (681502497752084653, 1936, 968),
        "PING-PONG LEAD|held 8 bars then released|REPLACE": (11927070623399695433, 1936, 968),
        "PING-PONG LEAD|held 8 bars then released|ROOT": (12708385117312968797, 1936, 968),
        "PING-PONG LEAD|held, IGNORE|ADD": (14555515826425490837, 1936, 968),
        "PING-PONG LEAD|held, IGNORE|REPLACE": (12552110018892274813, 1936, 968),
        "PING-PONG LEAD|held, IGNORE|ROOT": (12708385117312968797, 1936, 968),
        "PING-PONG LEAD|held, KEEP|ADD": (6645645371643488413, 1936, 968),
        "PING-PONG LEAD|held, KEEP|REPLACE": (4669953180118746621, 1936, 968),
        "PING-PONG LEAD|held, KEEP|ROOT": (12708385117312968797, 1936, 968),
        "PING-PONG LEAD|nothing held|ADD": (571310873635020677, 1936, 968),
        "PING-PONG LEAD|nothing held|REPLACE": (571310873635020677, 1936, 968),
        "PING-PONG LEAD|nothing held|ROOT": (571310873635020677, 1936, 968),
        "REHARMONIZE|held 8 bars then released|ADD": (4340330188427542261, 2192, 1096),
        "REHARMONIZE|held 8 bars then released|REPLACE": (4340330188427542261, 2192, 1096),
        "REHARMONIZE|held 8 bars then released|ROOT": (4340330188427542261, 2192, 1096),
        "REHARMONIZE|held, IGNORE|ADD": (3776577700906286181, 2192, 1096),
        "REHARMONIZE|held, IGNORE|REPLACE": (3776577700906286181, 2192, 1096),
        "REHARMONIZE|held, IGNORE|ROOT": (3776577700906286181, 2192, 1096),
        "REHARMONIZE|held, KEEP|ADD": (11510998991832225629, 2192, 1096),
        "REHARMONIZE|held, KEEP|REPLACE": (11510998991832225629, 2192, 1096),
        "REHARMONIZE|held, KEEP|ROOT": (11510998991832225629, 2192, 1096),
        "REHARMONIZE|nothing held|ADD": (8349913748930658517, 2192, 1096),
        "REHARMONIZE|nothing held|REPLACE": (8349913748930658517, 2192, 1096),
        "REHARMONIZE|nothing held|ROOT": (8349913748930658517, 2192, 1096),
        "RESTART SHIFT|held 8 bars then released|ADD": (8113858644968835097, 784, 392),
        "RESTART SHIFT|held 8 bars then released|REPLACE": (9364761082366191561, 784, 392),
        "RESTART SHIFT|held 8 bars then released|ROOT": (4119238866693268181, 784, 392),
        "RESTART SHIFT|held, IGNORE|ADD": (11003258976812572449, 784, 392),
        "RESTART SHIFT|held, IGNORE|REPLACE": (6030105902775300081, 784, 392),
        "RESTART SHIFT|held, IGNORE|ROOT": (4119238866693268181, 784, 392),
        "RESTART SHIFT|held, KEEP|ADD": (14409422693606853445, 784, 392),
        "RESTART SHIFT|held, KEEP|REPLACE": (16365930520052591601, 784, 392),
        "RESTART SHIFT|held, KEEP|ROOT": (4119238866693268181, 784, 392),
        "RESTART SHIFT|nothing held|ADD": (8186868347489568109, 784, 392),
        "RESTART SHIFT|nothing held|REPLACE": (8186868347489568109, 784, 392),
        "RESTART SHIFT|nothing held|ROOT": (8186868347489568109, 784, 392),
        "REVERSE READ|held 8 bars then released|ADD": (13803137186277485689, 1408, 704),
        "REVERSE READ|held 8 bars then released|REPLACE": (7581646555030611409, 1408, 704),
        "REVERSE READ|held 8 bars then released|ROOT": (2094449625634229217, 1408, 704),
        "REVERSE READ|held, IGNORE|ADD": (10908584452978432017, 1408, 704),
        "REVERSE READ|held, IGNORE|REPLACE": (4454280704650386761, 1408, 704),
        "REVERSE READ|held, IGNORE|ROOT": (2094449625634229217, 1408, 704),
        "REVERSE READ|held, KEEP|ADD": (17961333694151014649, 1408, 704),
        "REVERSE READ|held, KEEP|REPLACE": (17873374080896665025, 1408, 704),
        "REVERSE READ|held, KEEP|ROOT": (2094449625634229217, 1408, 704),
        "REVERSE READ|nothing held|ADD": (8757043336339853529, 1408, 704),
        "REVERSE READ|nothing held|REPLACE": (8757043336339853529, 1408, 704),
        "REVERSE READ|nothing held|ROOT": (8757043336339853529, 1408, 704),
        "RIFF LEAD|held 8 bars then released|ADD": (13983298104867640069, 912, 456),
        "RIFF LEAD|held 8 bars then released|REPLACE": (13689651721878611157, 912, 456),
        "RIFF LEAD|held 8 bars then released|ROOT": (3698132267556366317, 912, 456),
        "RIFF LEAD|held, IGNORE|ADD": (2106196712248801117, 912, 456),
        "RIFF LEAD|held, IGNORE|REPLACE": (12934875686560222797, 912, 456),
        "RIFF LEAD|held, IGNORE|ROOT": (3698132267556366317, 912, 456),
        "RIFF LEAD|held, KEEP|ADD": (13667940126977866005, 912, 456),
        "RIFF LEAD|held, KEEP|REPLACE": (12702046058181880349, 912, 456),
        "RIFF LEAD|held, KEEP|ROOT": (3698132267556366317, 912, 456),
        "RIFF LEAD|nothing held|ADD": (3386992114583580781, 912, 456),
        "RIFF LEAD|nothing held|REPLACE": (3386992114583580781, 912, 456),
        "RIFF LEAD|nothing held|ROOT": (3386992114583580781, 912, 456),
        "ROOT FOLLOW|held 8 bars then released|ADD": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|held 8 bars then released|REPLACE": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|held 8 bars then released|ROOT": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|held, IGNORE|ADD": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|held, IGNORE|REPLACE": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|held, IGNORE|ROOT": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|held, KEEP|ADD": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|held, KEEP|REPLACE": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|held, KEEP|ROOT": (17975453542206650913, 912, 456),
        "ROOT FOLLOW|nothing held|ADD": (13131359864570234849, 912, 456),
        "ROOT FOLLOW|nothing held|REPLACE": (13131359864570234849, 912, 456),
        "ROOT FOLLOW|nothing held|ROOT": (13131359864570234849, 912, 456),
        "SCALE WALK|held 8 bars then released|ADD": (14646733308185246493, 1280, 640),
        "SCALE WALK|held 8 bars then released|REPLACE": (11918757674703799909, 1280, 640),
        "SCALE WALK|held 8 bars then released|ROOT": (16300245278207054749, 1280, 640),
        "SCALE WALK|held, IGNORE|ADD": (4786360787330903413, 1280, 640),
        "SCALE WALK|held, IGNORE|REPLACE": (10073897093406993157, 1280, 640),
        "SCALE WALK|held, IGNORE|ROOT": (16300245278207054749, 1280, 640),
        "SCALE WALK|held, KEEP|ADD": (3413177309737548557, 1280, 640),
        "SCALE WALK|held, KEEP|REPLACE": (11796566568176246805, 1280, 640),
        "SCALE WALK|held, KEEP|ROOT": (16300245278207054749, 1280, 640),
        "SCALE WALK|nothing held|ADD": (11435289478333743325, 1280, 640),
        "SCALE WALK|nothing held|REPLACE": (11435289478333743325, 1280, 640),
        "SCALE WALK|nothing held|ROOT": (11435289478333743325, 1280, 640),
        "STACK ARP|held 8 bars then released|ADD": (7064572189947765965, 2192, 1096),
        "STACK ARP|held 8 bars then released|REPLACE": (7391566545531428845, 2192, 1096),
        "STACK ARP|held 8 bars then released|ROOT": (534627811353360685, 2192, 1096),
        "STACK ARP|held, IGNORE|ADD": (1692071496112371181, 2192, 1096),
        "STACK ARP|held, IGNORE|REPLACE": (3150648717745387197, 2192, 1096),
        "STACK ARP|held, IGNORE|ROOT": (534627811353360685, 2192, 1096),
        "STACK ARP|held, KEEP|ADD": (8846411325416961901, 2192, 1096),
        "STACK ARP|held, KEEP|REPLACE": (15159396526197801021, 2192, 1096),
        "STACK ARP|held, KEEP|ROOT": (534627811353360685, 2192, 1096),
        "STACK ARP|nothing held|ADD": (5534398631192759053, 2192, 1096),
        "STACK ARP|nothing held|REPLACE": (5534398631192759053, 2192, 1096),
        "STACK ARP|nothing held|ROOT": (5534398631192759053, 2192, 1096),
        "STRIDE HARMONY|held 8 bars then released|ADD": (11335241700349490109, 1664, 832),
        "STRIDE HARMONY|held 8 bars then released|REPLACE": (13652400493489459153, 1664, 832),
        "STRIDE HARMONY|held 8 bars then released|ROOT": (17445034185988019325, 1664, 832),
        "STRIDE HARMONY|held, IGNORE|ADD": (14084246913266222989, 1664, 832),
        "STRIDE HARMONY|held, IGNORE|REPLACE": (12938327419138054721, 1664, 832),
        "STRIDE HARMONY|held, IGNORE|ROOT": (17445034185988019325, 1664, 832),
        "STRIDE HARMONY|held, KEEP|ADD": (7365236203944341665, 1664, 832),
        "STRIDE HARMONY|held, KEEP|REPLACE": (1063287970881078585, 1664, 832),
        "STRIDE HARMONY|held, KEEP|ROOT": (17445034185988019325, 1664, 832),
        "STRIDE HARMONY|nothing held|ADD": (17858167840614222693, 1664, 832),
        "STRIDE HARMONY|nothing held|REPLACE": (17858167840614222693, 1664, 832),
        "STRIDE HARMONY|nothing held|ROOT": (17858167840614222693, 1664, 832),
        "STUTTER WALK|held 8 bars then released|ADD": (16232538587230408409, 2960, 1480),
        "STUTTER WALK|held 8 bars then released|REPLACE": (8304825030038172161, 2960, 1480),
        "STUTTER WALK|held 8 bars then released|ROOT": (8251487888261017145, 2960, 1480),
        "STUTTER WALK|held, IGNORE|ADD": (3817145276241893313, 2960, 1480),
        "STUTTER WALK|held, IGNORE|REPLACE": (8429700086995652441, 2960, 1480),
        "STUTTER WALK|held, IGNORE|ROOT": (8251487888261017145, 2960, 1480),
        "STUTTER WALK|held, KEEP|ADD": (10701955134085299921, 2960, 1480),
        "STUTTER WALK|held, KEEP|REPLACE": (15190673634593881273, 2960, 1480),
        "STUTTER WALK|held, KEEP|ROOT": (8251487888261017145, 2960, 1480),
        "STUTTER WALK|nothing held|ADD": (17473467556385477201, 2960, 1480),
        "STUTTER WALK|nothing held|REPLACE": (17473467556385477201, 2960, 1480),
        "STUTTER WALK|nothing held|ROOT": (17473467556385477201, 2960, 1480),
        "TILT PHRASE|held 8 bars then released|ADD": (17737032612982088629, 784, 392),
        "TILT PHRASE|held 8 bars then released|REPLACE": (18003550566287234541, 784, 392),
        "TILT PHRASE|held 8 bars then released|ROOT": (14635736474302556397, 784, 392),
        "TILT PHRASE|held, IGNORE|ADD": (4499102288607308197, 784, 392),
        "TILT PHRASE|held, IGNORE|REPLACE": (4718571944808947629, 784, 392),
        "TILT PHRASE|held, IGNORE|ROOT": (14635736474302556397, 784, 392),
        "TILT PHRASE|held, KEEP|ADD": (14463617257985851381, 784, 392),
        "TILT PHRASE|held, KEEP|REPLACE": (17907118504193277173, 784, 392),
        "TILT PHRASE|held, KEEP|ROOT": (14635736474302556397, 784, 392),
        "TILT PHRASE|nothing held|ADD": (11906394636508517661, 784, 392),
        "TILT PHRASE|nothing held|REPLACE": (11906394636508517661, 784, 392),
        "TILT PHRASE|nothing held|ROOT": (11906394636508517661, 784, 392),
    ]

    func testEveryDocumentRendersTheSameStreamUnderEveryModeAndHold() {
        XCTAssertEqual(EuclideousPresets.all.count, 22)
        for (name, make) in documents {
            for hold in Hold.allCases {
                for mode in MidiMode.allCases {
                    let key = "\(name)|\(hold.rawValue)|\(mode.rawValue)"
                    // the document as the app now opens it (lanes carry their own sources, the four switches read true)…
                    var migrated = make(); migrated.migrateLegacyRoutingIfNeeded(); migrated.normalizeSourcesAtLoad()
                    let got = render(migrated, mode: mode, hold: hold)
                    guard let want = golden[key] else { XCTFail("CAPTURE \"\(key)\": (\(got.hash), \(got.events), \(got.ons)),"); continue }
                    XCTAssertEqual(got.events, want.1, "\(key): message count")
                    XCTAssertEqual(got.ons, want.2, "\(key): note-on count")
                    XCTAssertEqual(got.hash, want.0, "\(key): the message stream must be bit-identical (FREEZE 0, SUSTAIN off, SLIP 0)")
                    // …and the un-migrated one (a path that never normalised: the engine still ANDs the switches), on the held KEEP scenario
                    if hold == .keep {
                        let raw = render(make(), mode: mode, hold: hold)
                        XCTAssertEqual(raw.hash, want.0, "\(key): the un-migrated document plays the same")
                    }
                }
            }
        }
    }
}
