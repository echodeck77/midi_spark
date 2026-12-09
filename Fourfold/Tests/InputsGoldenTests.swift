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

final class InputsGoldenTests: XCTestCase {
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
        "(default)|held 8 bars then released|ADD": (15463415715960198233, 1024, 512),
        "(default)|held 8 bars then released|REPLACE": (11517277885455117925, 1024, 512),
        "(default)|held 8 bars then released|ROOT": (12000376785859270017, 1024, 512),
        "(default)|held, IGNORE|ADD": (755494866895371521, 1024, 512),
        "(default)|held, IGNORE|REPLACE": (13756461734344281985, 1024, 512),
        "(default)|held, IGNORE|ROOT": (12000376785859270017, 1024, 512),
        "(default)|held, KEEP|ADD": (3300289567022341145, 1024, 512),
        "(default)|held, KEEP|REPLACE": (15066964074813984673, 1024, 512),
        "(default)|held, KEEP|ROOT": (12000376785859270017, 1024, 512),
        "(default)|nothing held|ADD": (11689846763927962793, 1024, 512),
        "(default)|nothing held|REPLACE": (11689846763927962793, 1024, 512),
        "(default)|nothing held|ROOT": (11689846763927962793, 1024, 512),
        "ARPEGGIO LADDER|held 8 bars then released|ADD": (18382866293092362665, 4224, 2112),
        "ARPEGGIO LADDER|held 8 bars then released|REPLACE": (3932807628948754605, 4224, 2112),
        "ARPEGGIO LADDER|held 8 bars then released|ROOT": (16887677619799981589, 4224, 2112),
        "ARPEGGIO LADDER|held, IGNORE|ADD": (11731938791752211101, 4224, 2112),
        "ARPEGGIO LADDER|held, IGNORE|REPLACE": (10811425368159300773, 4224, 2112),
        "ARPEGGIO LADDER|held, IGNORE|ROOT": (16887677619799981589, 4224, 2112),
        "ARPEGGIO LADDER|held, KEEP|ADD": (16219996455483486829, 4224, 2112),
        "ARPEGGIO LADDER|held, KEEP|REPLACE": (8816888642139252213, 4224, 2112),
        "ARPEGGIO LADDER|held, KEEP|ROOT": (16887677619799981589, 4224, 2112),
        "ARPEGGIO LADDER|nothing held|ADD": (15146523114866482165, 4224, 2112),
        "ARPEGGIO LADDER|nothing held|REPLACE": (15146523114866482165, 4224, 2112),
        "ARPEGGIO LADDER|nothing held|ROOT": (15146523114866482165, 4224, 2112),
        "CANON|held 8 bars then released|ADD": (4322836528843784865, 4224, 2112),
        "CANON|held 8 bars then released|REPLACE": (10232349969992771813, 4224, 2112),
        "CANON|held 8 bars then released|ROOT": (11947609810929496741, 4224, 2112),
        "CANON|held, IGNORE|ADD": (1710646913336018933, 4224, 2112),
        "CANON|held, IGNORE|REPLACE": (14749081837763619189, 4224, 2112),
        "CANON|held, IGNORE|ROOT": (11947609810929496741, 4224, 2112),
        "CANON|held, KEEP|ADD": (6734704486057073045, 4224, 2112),
        "CANON|held, KEEP|REPLACE": (12542831511450578869, 4224, 2112),
        "CANON|held, KEEP|ROOT": (11947609810929496741, 4224, 2112),
        "CANON|nothing held|ADD": (7997755416824881621, 4224, 2112),
        "CANON|nothing held|REPLACE": (7997755416824881621, 4224, 2112),
        "CANON|nothing held|ROOT": (7997755416824881621, 4224, 2112),
        "CHORD ARP|held 8 bars then released|ADD": (12603127874882040313, 2192, 1096),
        "CHORD ARP|held 8 bars then released|REPLACE": (6698071858783618913, 2192, 1096),
        "CHORD ARP|held 8 bars then released|ROOT": (15470181746399771881, 2192, 1096),
        "CHORD ARP|held, IGNORE|ADD": (18114486022687484017, 2192, 1096),
        "CHORD ARP|held, IGNORE|REPLACE": (2105427340499461281, 2192, 1096),
        "CHORD ARP|held, IGNORE|ROOT": (15470181746399771881, 2192, 1096),
        "CHORD ARP|held, KEEP|ADD": (9064810592758912641, 2192, 1096),
        "CHORD ARP|held, KEEP|REPLACE": (3755089074759660257, 2192, 1096),
        "CHORD ARP|held, KEEP|ROOT": (15470181746399771881, 2192, 1096),
        "CHORD ARP|nothing held|ADD": (8444214531217534737, 2192, 1096),
        "CHORD ARP|nothing held|REPLACE": (8444214531217534737, 2192, 1096),
        "CHORD ARP|nothing held|ROOT": (8444214531217534737, 2192, 1096),
        "COLOUR CHORDS|held 8 bars then released|ADD": (1930884111667192769, 2192, 1096),
        "COLOUR CHORDS|held 8 bars then released|REPLACE": (5783766486447726265, 2192, 1096),
        "COLOUR CHORDS|held 8 bars then released|ROOT": (7218820126502151689, 2192, 1096),
        "COLOUR CHORDS|held, IGNORE|ADD": (17800886661207739593, 2192, 1096),
        "COLOUR CHORDS|held, IGNORE|REPLACE": (2105427340499461281, 2192, 1096),
        "COLOUR CHORDS|held, IGNORE|ROOT": (7218820126502151689, 2192, 1096),
        "COLOUR CHORDS|held, KEEP|ADD": (850505336289909697, 2192, 1096),
        "COLOUR CHORDS|held, KEEP|REPLACE": (3755089074759660257, 2192, 1096),
        "COLOUR CHORDS|held, KEEP|ROOT": (7218820126502151689, 2192, 1096),
        "COLOUR CHORDS|nothing held|ADD": (14071799536816335953, 2192, 1096),
        "COLOUR CHORDS|nothing held|REPLACE": (14071799536816335953, 2192, 1096),
        "COLOUR CHORDS|nothing held|ROOT": (14071799536816335953, 2192, 1096),
        "FILL RUN|held 8 bars then released|ADD": (5300807916349697511, 784, 392),
        "FILL RUN|held 8 bars then released|REPLACE": (13710396791993566223, 784, 392),
        "FILL RUN|held 8 bars then released|ROOT": (2385333986844168287, 784, 392),
        "FILL RUN|held, IGNORE|ADD": (13818202470007048095, 784, 392),
        "FILL RUN|held, IGNORE|REPLACE": (4785932270060645543, 784, 392),
        "FILL RUN|held, IGNORE|ROOT": (2385333986844168287, 784, 392),
        "FILL RUN|held, KEEP|ADD": (3979931452913269383, 784, 392),
        "FILL RUN|held, KEEP|REPLACE": (13180647121765710751, 784, 392),
        "FILL RUN|held, KEEP|ROOT": (2385333986844168287, 784, 392),
        "FILL RUN|nothing held|ADD": (10382069303977242247, 784, 392),
        "FILL RUN|nothing held|REPLACE": (10382069303977242247, 784, 392),
        "FILL RUN|nothing held|ROOT": (10382069303977242247, 784, 392),
        "FIVE ON EIGHT|held 8 bars then released|ADD": (11202522374081671753, 1384, 692),
        "FIVE ON EIGHT|held 8 bars then released|REPLACE": (9171599253822593593, 1384, 692),
        "FIVE ON EIGHT|held 8 bars then released|ROOT": (1682919782565200385, 1384, 692),
        "FIVE ON EIGHT|held, IGNORE|ADD": (6358573215160996745, 1384, 692),
        "FIVE ON EIGHT|held, IGNORE|REPLACE": (12616649099769818693, 1384, 692),
        "FIVE ON EIGHT|held, IGNORE|ROOT": (1682919782565200385, 1384, 692),
        "FIVE ON EIGHT|held, KEEP|ADD": (1207922454019823677, 1384, 692),
        "FIVE ON EIGHT|held, KEEP|REPLACE": (14053533256024876381, 1384, 692),
        "FIVE ON EIGHT|held, KEEP|ROOT": (1682919782565200385, 1384, 692),
        "FIVE ON EIGHT|nothing held|ADD": (5582551631717612641, 1384, 692),
        "FIVE ON EIGHT|nothing held|REPLACE": (5582551631717612641, 1384, 692),
        "FIVE ON EIGHT|nothing held|ROOT": (5582551631717612641, 1384, 692),
        "HELD CHORDS|held 8 bars then released|ADD": (15826684225685945085, 224, 112),
        "HELD CHORDS|held 8 bars then released|REPLACE": (14335427490569276093, 224, 112),
        "HELD CHORDS|held 8 bars then released|ROOT": (15919933785353161929, 224, 112),
        "HELD CHORDS|held, IGNORE|ADD": (141535868143349569, 224, 112),
        "HELD CHORDS|held, IGNORE|REPLACE": (2129221385763797585, 224, 112),
        "HELD CHORDS|held, IGNORE|ROOT": (15919933785353161929, 224, 112),
        "HELD CHORDS|held, KEEP|ADD": (12315963276677871681, 224, 112),
        "HELD CHORDS|held, KEEP|REPLACE": (362846633516537641, 224, 112),
        "HELD CHORDS|held, KEEP|ROOT": (15919933785353161929, 224, 112),
        "HELD CHORDS|nothing held|ADD": (13206300865713203425, 224, 112),
        "HELD CHORDS|nothing held|REPLACE": (13206300865713203425, 224, 112),
        "HELD CHORDS|nothing held|ROOT": (13206300865713203425, 224, 112),
        "HELD RIFF|held 8 bars then released|ADD": (2682006747296968029, 272, 136),
        "HELD RIFF|held 8 bars then released|REPLACE": (5061345638709558413, 272, 136),
        "HELD RIFF|held 8 bars then released|ROOT": (8057216909481437913, 272, 136),
        "HELD RIFF|held, IGNORE|ADD": (3350626032192218505, 272, 136),
        "HELD RIFF|held, IGNORE|REPLACE": (11964144210716702617, 272, 136),
        "HELD RIFF|held, IGNORE|ROOT": (8057216909481437913, 272, 136),
        "HELD RIFF|held, KEEP|ADD": (17044936948786936793, 272, 136),
        "HELD RIFF|held, KEEP|REPLACE": (15843527004106918953, 272, 136),
        "HELD RIFF|held, KEEP|ROOT": (8057216909481437913, 272, 136),
        "HELD RIFF|nothing held|ADD": (2749633701361832601, 272, 136),
        "HELD RIFF|nothing held|REPLACE": (2749633701361832601, 272, 136),
        "HELD RIFF|nothing held|ROOT": (2749633701361832601, 272, 136),
        "KOTEKAN|held 8 bars then released|ADD": (1409732028670133401, 1152, 576),
        "KOTEKAN|held 8 bars then released|REPLACE": (12761145567838743529, 1152, 576),
        "KOTEKAN|held 8 bars then released|ROOT": (14924742359414312089, 1152, 576),
        "KOTEKAN|held, IGNORE|ADD": (16955289579237277153, 1152, 576),
        "KOTEKAN|held, IGNORE|REPLACE": (16955289579237277153, 1152, 576),
        "KOTEKAN|held, IGNORE|ROOT": (14924742359414312089, 1152, 576),
        "KOTEKAN|held, KEEP|ADD": (15927759286449565921, 1152, 576),
        "KOTEKAN|held, KEEP|REPLACE": (10929832434452725113, 1152, 576),
        "KOTEKAN|held, KEEP|ROOT": (14924742359414312089, 1152, 576),
        "KOTEKAN|nothing held|ADD": (13979378854450439249, 1152, 576),
        "KOTEKAN|nothing held|REPLACE": (13979378854450439249, 1152, 576),
        "KOTEKAN|nothing held|ROOT": (13979378854450439249, 1152, 576),
        "MIRROR LINE|held 8 bars then released|ADD": (10072524943298092373, 1664, 832),
        "MIRROR LINE|held 8 bars then released|REPLACE": (10503760358809651377, 1664, 832),
        "MIRROR LINE|held 8 bars then released|ROOT": (371006010021737197, 1664, 832),
        "MIRROR LINE|held, IGNORE|ADD": (15420924756552583725, 1664, 832),
        "MIRROR LINE|held, IGNORE|REPLACE": (4136743392081040845, 1664, 832),
        "MIRROR LINE|held, IGNORE|ROOT": (371006010021737197, 1664, 832),
        "MIRROR LINE|held, KEEP|ADD": (4636775531545251229, 1664, 832),
        "MIRROR LINE|held, KEEP|REPLACE": (15253416946993686861, 1664, 832),
        "MIRROR LINE|held, KEEP|ROOT": (371006010021737197, 1664, 832),
        "MIRROR LINE|nothing held|ADD": (7417999486892510981, 1664, 832),
        "MIRROR LINE|nothing held|REPLACE": (7417999486892510981, 1664, 832),
        "MIRROR LINE|nothing held|ROOT": (7417999486892510981, 1664, 832),
        "PARALLEL FIFTH|held 8 bars then released|ADD": (1447678333071525817, 1664, 832),
        "PARALLEL FIFTH|held 8 bars then released|REPLACE": (17618522898343704769, 1664, 832),
        "PARALLEL FIFTH|held 8 bars then released|ROOT": (8631487194965890349, 1664, 832),
        "PARALLEL FIFTH|held, IGNORE|ADD": (6030173321937716173, 1664, 832),
        "PARALLEL FIFTH|held, IGNORE|REPLACE": (17421376946138803245, 1664, 832),
        "PARALLEL FIFTH|held, IGNORE|ROOT": (8631487194965890349, 1664, 832),
        "PARALLEL FIFTH|held, KEEP|ADD": (10598973636903490813, 1664, 832),
        "PARALLEL FIFTH|held, KEEP|REPLACE": (4266863327646483757, 1664, 832),
        "PARALLEL FIFTH|held, KEEP|ROOT": (8631487194965890349, 1664, 832),
        "PARALLEL FIFTH|nothing held|ADD": (7357119403984304581, 1664, 832),
        "PARALLEL FIFTH|nothing held|REPLACE": (7357119403984304581, 1664, 832),
        "PARALLEL FIFTH|nothing held|ROOT": (7357119403984304581, 1664, 832),
        "PING-PONG LEAD|held 8 bars then released|ADD": (9968331509746259937, 1936, 968),
        "PING-PONG LEAD|held 8 bars then released|REPLACE": (993317407186441197, 1936, 968),
        "PING-PONG LEAD|held 8 bars then released|ROOT": (16768584233865276761, 1936, 968),
        "PING-PONG LEAD|held, IGNORE|ADD": (7034967944141834049, 1936, 968),
        "PING-PONG LEAD|held, IGNORE|REPLACE": (8444690214592914257, 1936, 968),
        "PING-PONG LEAD|held, IGNORE|ROOT": (16768584233865276761, 1936, 968),
        "PING-PONG LEAD|held, KEEP|ADD": (14485341514019862041, 1936, 968),
        "PING-PONG LEAD|held, KEEP|REPLACE": (6754411939422511289, 1936, 968),
        "PING-PONG LEAD|held, KEEP|ROOT": (16768584233865276761, 1936, 968),
        "PING-PONG LEAD|nothing held|ADD": (3378802144981978937, 1936, 968),
        "PING-PONG LEAD|nothing held|REPLACE": (3378802144981978937, 1936, 968),
        "PING-PONG LEAD|nothing held|ROOT": (3378802144981978937, 1936, 968),
        "REHARMONIZE|held 8 bars then released|ADD": (6698071858783618913, 2192, 1096),
        "REHARMONIZE|held 8 bars then released|REPLACE": (6698071858783618913, 2192, 1096),
        "REHARMONIZE|held 8 bars then released|ROOT": (6698071858783618913, 2192, 1096),
        "REHARMONIZE|held, IGNORE|ADD": (2105427340499461281, 2192, 1096),
        "REHARMONIZE|held, IGNORE|REPLACE": (2105427340499461281, 2192, 1096),
        "REHARMONIZE|held, IGNORE|ROOT": (2105427340499461281, 2192, 1096),
        "REHARMONIZE|held, KEEP|ADD": (3755089074759660257, 2192, 1096),
        "REHARMONIZE|held, KEEP|REPLACE": (3755089074759660257, 2192, 1096),
        "REHARMONIZE|held, KEEP|ROOT": (3755089074759660257, 2192, 1096),
        "REHARMONIZE|nothing held|ADD": (8444214531217534737, 2192, 1096),
        "REHARMONIZE|nothing held|REPLACE": (8444214531217534737, 2192, 1096),
        "REHARMONIZE|nothing held|ROOT": (8444214531217534737, 2192, 1096),
        "RESTART SHIFT|held 8 bars then released|ADD": (11834612337592439349, 784, 392),
        "RESTART SHIFT|held 8 bars then released|REPLACE": (8252473994060690813, 784, 392),
        "RESTART SHIFT|held 8 bars then released|ROOT": (5870875769918537177, 784, 392),
        "RESTART SHIFT|held, IGNORE|ADD": (3119343870496380053, 784, 392),
        "RESTART SHIFT|held, IGNORE|REPLACE": (14366585756330600757, 784, 392),
        "RESTART SHIFT|held, IGNORE|ROOT": (5870875769918537177, 784, 392),
        "RESTART SHIFT|held, KEEP|ADD": (13553882252744928153, 784, 392),
        "RESTART SHIFT|held, KEEP|REPLACE": (9018217060463889701, 784, 392),
        "RESTART SHIFT|held, KEEP|ROOT": (5870875769918537177, 784, 392),
        "RESTART SHIFT|nothing held|ADD": (5310833529473033049, 784, 392),
        "RESTART SHIFT|nothing held|REPLACE": (5310833529473033049, 784, 392),
        "RESTART SHIFT|nothing held|ROOT": (5310833529473033049, 784, 392),
        "REVERSE READ|held 8 bars then released|ADD": (6673269418379715017, 1408, 704),
        "REVERSE READ|held 8 bars then released|REPLACE": (12768665027800367177, 1408, 704),
        "REVERSE READ|held 8 bars then released|ROOT": (5688374428317995361, 1408, 704),
        "REVERSE READ|held, IGNORE|ADD": (8383935646199206361, 1408, 704),
        "REVERSE READ|held, IGNORE|REPLACE": (6339277075706233577, 1408, 704),
        "REVERSE READ|held, IGNORE|ROOT": (5688374428317995361, 1408, 704),
        "REVERSE READ|held, KEEP|ADD": (9697713669284156817, 1408, 704),
        "REVERSE READ|held, KEEP|REPLACE": (4838673121385786257, 1408, 704),
        "REVERSE READ|held, KEEP|ROOT": (5688374428317995361, 1408, 704),
        "REVERSE READ|nothing held|ADD": (18281959870597972665, 1408, 704),
        "REVERSE READ|nothing held|REPLACE": (18281959870597972665, 1408, 704),
        "REVERSE READ|nothing held|ROOT": (18281959870597972665, 1408, 704),
        "RIFF LEAD|held 8 bars then released|ADD": (5987513369452062289, 912, 456),
        "RIFF LEAD|held 8 bars then released|REPLACE": (13212713592075080625, 912, 456),
        "RIFF LEAD|held 8 bars then released|ROOT": (8913791602240555433, 912, 456),
        "RIFF LEAD|held, IGNORE|ADD": (4031927968141028025, 912, 456),
        "RIFF LEAD|held, IGNORE|REPLACE": (6225432495710780441, 912, 456),
        "RIFF LEAD|held, IGNORE|ROOT": (8913791602240555433, 912, 456),
        "RIFF LEAD|held, KEEP|ADD": (7461330798594220977, 912, 456),
        "RIFF LEAD|held, KEEP|REPLACE": (12786480476283056977, 912, 456),
        "RIFF LEAD|held, KEEP|ROOT": (8913791602240555433, 912, 456),
        "RIFF LEAD|nothing held|ADD": (7214302045606403953, 912, 456),
        "RIFF LEAD|nothing held|REPLACE": (7214302045606403953, 912, 456),
        "RIFF LEAD|nothing held|ROOT": (7214302045606403953, 912, 456),
        "ROOT FOLLOW|held 8 bars then released|ADD": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|held 8 bars then released|REPLACE": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|held 8 bars then released|ROOT": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|held, IGNORE|ADD": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|held, IGNORE|REPLACE": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|held, IGNORE|ROOT": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|held, KEEP|ADD": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|held, KEEP|REPLACE": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|held, KEEP|ROOT": (6904253427586756173, 912, 456),
        "ROOT FOLLOW|nothing held|ADD": (6481479548709153093, 912, 456),
        "ROOT FOLLOW|nothing held|REPLACE": (6481479548709153093, 912, 456),
        "ROOT FOLLOW|nothing held|ROOT": (6481479548709153093, 912, 456),
        "SCALE WALK|held 8 bars then released|ADD": (3080934545750436993, 1280, 640),
        "SCALE WALK|held 8 bars then released|REPLACE": (17333070014508317729, 1280, 640),
        "SCALE WALK|held 8 bars then released|ROOT": (2444692011594937273, 1280, 640),
        "SCALE WALK|held, IGNORE|ADD": (6725863830851151249, 1280, 640),
        "SCALE WALK|held, IGNORE|REPLACE": (10361934562717875921, 1280, 640),
        "SCALE WALK|held, IGNORE|ROOT": (2444692011594937273, 1280, 640),
        "SCALE WALK|held, KEEP|ADD": (4410917892147105569, 1280, 640),
        "SCALE WALK|held, KEEP|REPLACE": (8056361875282658249, 1280, 640),
        "SCALE WALK|held, KEEP|ROOT": (2444692011594937273, 1280, 640),
        "SCALE WALK|nothing held|ADD": (14051157759339478305, 1280, 640),
        "SCALE WALK|nothing held|REPLACE": (14051157759339478305, 1280, 640),
        "SCALE WALK|nothing held|ROOT": (14051157759339478305, 1280, 640),
        "STACK ARP|held 8 bars then released|ADD": (15294109237511521025, 2192, 1096),
        "STACK ARP|held 8 bars then released|REPLACE": (8986292938795962921, 2192, 1096),
        "STACK ARP|held 8 bars then released|ROOT": (18272950293266499177, 2192, 1096),
        "STACK ARP|held, IGNORE|ADD": (15852046023212263305, 2192, 1096),
        "STACK ARP|held, IGNORE|REPLACE": (4639819736029085065, 2192, 1096),
        "STACK ARP|held, IGNORE|ROOT": (18272950293266499177, 2192, 1096),
        "STACK ARP|held, KEEP|ADD": (883499070582556641, 2192, 1096),
        "STACK ARP|held, KEEP|REPLACE": (14476888921020630977, 2192, 1096),
        "STACK ARP|held, KEEP|ROOT": (18272950293266499177, 2192, 1096),
        "STACK ARP|nothing held|ADD": (9634442539290342753, 2192, 1096),
        "STACK ARP|nothing held|REPLACE": (9634442539290342753, 2192, 1096),
        "STACK ARP|nothing held|ROOT": (9634442539290342753, 2192, 1096),
        "STRIDE HARMONY|held 8 bars then released|ADD": (15506878213930959029, 1664, 832),
        "STRIDE HARMONY|held 8 bars then released|REPLACE": (2270325575164404017, 1664, 832),
        "STRIDE HARMONY|held 8 bars then released|ROOT": (15070707538295599213, 1664, 832),
        "STRIDE HARMONY|held, IGNORE|ADD": (17142561850271510677, 1664, 832),
        "STRIDE HARMONY|held, IGNORE|REPLACE": (4139325168575059601, 1664, 832),
        "STRIDE HARMONY|held, IGNORE|ROOT": (15070707538295599213, 1664, 832),
        "STRIDE HARMONY|held, KEEP|ADD": (16053570677272463313, 1664, 832),
        "STRIDE HARMONY|held, KEEP|REPLACE": (4908985846474985449, 1664, 832),
        "STRIDE HARMONY|held, KEEP|ROOT": (15070707538295599213, 1664, 832),
        "STRIDE HARMONY|nothing held|ADD": (1602778241360224733, 1664, 832),
        "STRIDE HARMONY|nothing held|REPLACE": (1602778241360224733, 1664, 832),
        "STRIDE HARMONY|nothing held|ROOT": (1602778241360224733, 1664, 832),
        "STUTTER WALK|held 8 bars then released|ADD": (1459442731714780245, 2960, 1480),
        "STUTTER WALK|held 8 bars then released|REPLACE": (374210432650499277, 2960, 1480),
        "STUTTER WALK|held 8 bars then released|ROOT": (17796636034939006653, 2960, 1480),
        "STUTTER WALK|held, IGNORE|ADD": (16820710163893412141, 2960, 1480),
        "STUTTER WALK|held, IGNORE|REPLACE": (6806747358663260709, 2960, 1480),
        "STUTTER WALK|held, IGNORE|ROOT": (17796636034939006653, 2960, 1480),
        "STUTTER WALK|held, KEEP|ADD": (8646259770485679117, 2960, 1480),
        "STUTTER WALK|held, KEEP|REPLACE": (11037159591824828157, 2960, 1480),
        "STUTTER WALK|held, KEEP|ROOT": (17796636034939006653, 2960, 1480),
        "STUTTER WALK|nothing held|ADD": (1975055507385809373, 2960, 1480),
        "STUTTER WALK|nothing held|REPLACE": (1975055507385809373, 2960, 1480),
        "STUTTER WALK|nothing held|ROOT": (1975055507385809373, 2960, 1480),
        "TILT PHRASE|held 8 bars then released|ADD": (1183043179975751441, 784, 392),
        "TILT PHRASE|held 8 bars then released|REPLACE": (4757730738719507689, 784, 392),
        "TILT PHRASE|held 8 bars then released|ROOT": (11270128170821463905, 784, 392),
        "TILT PHRASE|held, IGNORE|ADD": (2619573292502881161, 784, 392),
        "TILT PHRASE|held, IGNORE|REPLACE": (13102072326293610641, 784, 392),
        "TILT PHRASE|held, IGNORE|ROOT": (11270128170821463905, 784, 392),
        "TILT PHRASE|held, KEEP|ADD": (15954842590833787017, 784, 392),
        "TILT PHRASE|held, KEEP|REPLACE": (4057572501067718529, 784, 392),
        "TILT PHRASE|held, KEEP|ROOT": (11270128170821463905, 784, 392),
        "TILT PHRASE|nothing held|ADD": (1526667377736565401, 784, 392),
        "TILT PHRASE|nothing held|REPLACE": (1526667377736565401, 784, 392),
        "TILT PHRASE|nothing held|ROOT": (1526667377736565401, 784, 392),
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
