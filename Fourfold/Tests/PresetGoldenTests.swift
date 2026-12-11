//  PresetGoldenTests.swift (HocketGoldenTests until HOCKET was removed, 2026-12-11) — born as the HOCKET ferry's §12 test 1: golden renders captured BEFORE any engine change.
//  With no hocket rule lit, every output (ALL included) must stay byte-identical. RE-BASELINED 2026-10-28 (CARD BACKS: five outputs — each lane's two parts leave on its own output — instead of nine ports; the pins before were the nine-output stream). `RouterTests.testEveryFactoryPreset…32Bar` already pins the 20 presets' note stream over 32 bars at one window size
//  through the older cell-based scene; this suite renders the default document and every factory preset through the FOURFOLD chain (`FourfoldCompose`, the path the AU publishes) at three host window sizes
//  (480 = the harness's, 137 = an odd size that splits every tick, 4096 = a big one), hashing every message in emission order (sample, cable, status+channel, note, velocity).
//  CAPTURED on origin/main 9f1b08d (nine ports + adversarial review), immediately before the HOCKET engine work; re-captured on the CARD BACKS engine. A changed hash here with no rule lit is a bug, not a re-baseline.

import XCTest

private final class GoldenEmitter: MIDIEmitter {
    var h: UInt64 = 0xcbf29ce484222325
    var events = 0, ons = 0
    private func mix(_ v: UInt64) { h = (h ^ v) &* 0x100000001b3 }
    func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        mix(UInt64(bitPattern: sampleTime)); mix(UInt64(cable)); mix(UInt64(b0)); mix(UInt64(b1)); mix(UInt64(b2))
        events += 1
        if b0 & 0xF0 == 0x90 && b2 > 0 { ons += 1 }
    }
}

final class PresetGoldenTests: GateLegacyDefaultsTestCase {   // GATE FULL RANGE: pins captured at the old 1/16 gate

    /// The document as the app publishes it: the lines resolved, composed into the Euclideous cell's chain, built into a snapshot.
    private func box(for s0: PluginState) -> SnapshotBox {
        var st = s0
        st.euclideousSameNoteGuard = false   // these goldens pin the PRE-same-note-guard stream (2026-10-31); the guard (default ON) moves same-pitch offs earlier and has its own SameNoteGuardTests — exclude its orthogonal effect here
        var plan = st.sourcePlanResolved; plan.midiOctaves = .keep; st.euclideousSourcePlan = plan   // …and the pre-OCTAVES stream (2026-11-01): the held chord stays where it is played. Default IGNORE folds it (the harness golden lists that change); KEEP must be what these pins captured
        st.machines.append(Machine(machineID: FourfoldCompose.machineID, type: .euclid))
        let input = FourfoldCompose.Input(lines: st.euclideousLinesResolved, riff: st.euclideousRiffResolved, riffs: st.riffsResolved,
                                          activeRiff: st.activeRiffResolved, soloMask: st.euclideousSoloMaskResolved,
                                          locks: st.euclideousLocksResolved, lockRevs: 0)
        st.scenes = [FourfoldCompose.scene(input)]
        return SnapshotBuilder.build(from: st)
    }

    /// 32 bars at 120 BPM under a held C-major triad, then the stop edge, at `frames` frames a window.
    private func render(_ s: PluginState, frames: UInt32) -> (hash: UInt64, events: Int, ons: Int) {
        let b = box(for: s)
        let pool = NotePool()
        for n in [60, 64, 67] { pool.noteOn(UInt8(n), velocity: 100, channel: 0) }
        let router = Router(); var diag = KernelDiag(); let e = GoldenEmitter()
        let sr = 48_000.0, tempo = 120.0
        let totalFrames = Int(32 * 4 * 60.0 / tempo * sr)
        var done = 0, beat = 0.0, ts = 0.0
        while done < totalFrames {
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

    /// Document × window size → (hash, events, note-ons).
    private let golden: [String: (UInt64, Int, Int)] = [
        // DEFAULT DOC RE-BASELINED (Paul 2026-11-18): fresh default is now MIDI IN + CHORDS grid 1 (was KEY) and
        // an ascending-run default riff (was arch R1), so the "(default)" no-rule stream moves. The 20 presets pin
        // their own source (.key) + arch riff and stay bit-identical. Re-captured from this test's CAPTURE output:
        // RE-PINNED 2026-11-22 for the 22-preset roster (preset redesign b22ef71/c2788bf/943a7e3), engine unchanged:
        // rebuilt ARPEGGIO LADDER / KOTEKAN / PING-PONG LEAD / SCALE WALK re-captured, the new presets added, retired names dropped.
        "(default)|137": (3996176327788918821, 1024, 512),
        "(default)|4096": (58399508849964289, 1024, 512),
        "(default)|480": (3419603985989220389, 1024, 512),
        "ARPEGGIO LADDER|137": (5215836578248355301, 4224, 2112),
        "ARPEGGIO LADDER|4096": (16424698281290314109, 4224, 2112),
        "ARPEGGIO LADDER|480": (4714219455076442693, 4224, 2112),
        "CANON|137": (11840796726889781245, 4224, 2112),
        "CANON|4096": (5495699293835348629, 4224, 2112),
        "CANON|480": (14257383640778468749, 4224, 2112),
        "CHORD ARP|137": (7810969011623254309, 2192, 1096),
        "CHORD ARP|4096": (7195077305095370437, 2192, 1096),
        "CHORD ARP|480": (10481435462738584901, 2192, 1096),
        "COLOUR CHORDS|137": (17925919595851148829, 2192, 1096),
        "COLOUR CHORDS|4096": (1338738938988603541, 2192, 1096),
        "COLOUR CHORDS|480": (7281504733212844349, 2192, 1096),
        "FILL RUN|137": (11207337206699045693, 784, 392),
        "FILL RUN|4096": (8839723198417008043, 784, 392),
        "FILL RUN|480": (2421979270508608735, 784, 392),
        "FIVE ON EIGHT|137": (12906962503858658201, 1384, 692),
        "FIVE ON EIGHT|4096": (10970610409340528837, 1384, 692),
        "FIVE ON EIGHT|480": (1038622873875544629, 1384, 692),
        "HELD CHORDS|137": (1206087504268380601, 224, 112),
        "HELD CHORDS|4096": (14668490090265095761, 224, 112),
        "HELD CHORDS|480": (2339218750984268793, 224, 112),
        "HELD RIFF|137": (6739617536183431373, 272, 136),
        "HELD RIFF|4096": (5337711919469141941, 272, 136),
        "HELD RIFF|480": (4067073651060761453, 272, 136),
        "KOTEKAN|137": (14241123087447788893, 1152, 576),
        "KOTEKAN|4096": (11445765593216669629, 1152, 576),
        "KOTEKAN|480": (9673854387693261925, 1152, 576),
        "MIRROR LINE|137": (9707573871752343237, 1664, 832),
        "MIRROR LINE|4096": (5600589061595369181, 1664, 832),
        "MIRROR LINE|480": (9110556374095042517, 1664, 832),
        "PARALLEL FIFTH|137": (18428716033040297685, 1664, 832),
        "PARALLEL FIFTH|4096": (12740808752737003765, 1664, 832),
        "PARALLEL FIFTH|480": (13210737385992187501, 1664, 832),
        "PING-PONG LEAD|137": (16331922059619405701, 1936, 968),
        "PING-PONG LEAD|4096": (11029620273348234397, 1936, 968),
        "PING-PONG LEAD|480": (6645645371643488413, 1936, 968),
        "REHARMONIZE|137": (2684965182466560477, 2192, 1096),
        "REHARMONIZE|4096": (8851039268547842565, 2192, 1096),
        "REHARMONIZE|480": (11510998991832225629, 2192, 1096),
        "RESTART SHIFT|137": (12391735110544890917, 784, 392),
        "RESTART SHIFT|4096": (12742638738473178197, 784, 392),
        "RESTART SHIFT|480": (14409422693606853445, 784, 392),
        "REVERSE READ|137": (16970617561025937553, 1408, 704),
        "REVERSE READ|4096": (9049741263590354861, 1408, 704),
        "REVERSE READ|480": (17961333694151014649, 1408, 704),
        "RIFF LEAD|137": (13042079204896014493, 912, 456),
        "RIFF LEAD|4096": (1766114427986066741, 912, 456),
        "RIFF LEAD|480": (13667940126977866005, 912, 456),
        "ROOT FOLLOW|137": (4319609430466003745, 912, 456),
        "ROOT FOLLOW|4096": (5922184889357933617, 912, 456),
        "ROOT FOLLOW|480": (17975453542206650913, 912, 456),
        "SCALE WALK|137": (13952041510226647885, 1280, 640),
        "SCALE WALK|4096": (805323039695930541, 1280, 640),
        "SCALE WALK|480": (3413177309737548557, 1280, 640),
        "STACK ARP|137": (12043617247098460045, 2192, 1096),
        "STACK ARP|4096": (1206099028464304293, 2192, 1096),
        "STACK ARP|480": (8846411325416961901, 2192, 1096),
        "STRIDE HARMONY|137": (14299378034454707513, 1664, 832),
        "STRIDE HARMONY|4096": (8642185676019377809, 1664, 832),
        "STRIDE HARMONY|480": (7365236203944341665, 1664, 832),
        "STUTTER WALK|137": (14127361245672557269, 2960, 1480),
        "STUTTER WALK|4096": (6544846593704833889, 2960, 1480),
        "STUTTER WALK|480": (10701955134085299921, 2960, 1480),
        "TILT PHRASE|137": (2261628986347804661, 784, 392),
        "TILT PHRASE|4096": (5503556064474387989, 784, 392),
        "TILT PHRASE|480": (14463617257985851381, 784, 392),
    ]

    func testEveryDocumentRendersTheSameMessageStreamAtEveryWindowSize() {
        XCTAssertEqual(EuclideousPresets.all.count, 22)
        for (name, make) in documents {
            for frames in [UInt32(480), 137, 4096] {
                let key = "\(name)|\(frames)"
                let got = render(make(), frames: frames)
                guard let want = golden[key] else { XCTFail("CAPTURE \"\(key)\": (\(got.hash), \(got.events), \(got.ons)),"); continue }
                XCTAssertEqual(got.events, want.1, "\(key): message count")
                XCTAssertEqual(got.ons, want.2, "\(key): note-on count")
                XCTAssertEqual(got.hash, want.0, "\(key): the message stream (sample, cable, status+channel, note, velocity) must be bit-identical with no hocket rule lit")
            }
        }
    }
}
