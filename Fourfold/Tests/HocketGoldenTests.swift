//  HocketGoldenTests.swift — HOCKET ferry (2026-10-27) §12 test 1: golden renders captured BEFORE any engine change.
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

final class HocketGoldenTests: XCTestCase {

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
        "(default)|137": (14129670392440844565, 1024, 512),
        "(default)|4096": (16779370945075167741, 1024, 512),
        "(default)|480": (3300289567022341145, 1024, 512),
        "ARPEGGIO LADDER|137": (17504086394109343277, 4224, 2112),
        "ARPEGGIO LADDER|4096": (13504557001492668865, 4224, 2112),
        "ARPEGGIO LADDER|480": (16219996455483486829, 4224, 2112),
        "CANON|137": (10743566061202201637, 4224, 2112),
        "CANON|4096": (6403177851965051753, 4224, 2112),
        "CANON|480": (6734704486057073045, 4224, 2112),
        "CHORD ARP|137": (13486438879902865853, 2192, 1096),
        "CHORD ARP|4096": (326195074009778041, 2192, 1096),
        "CHORD ARP|480": (9064810592758912641, 2192, 1096),
        "COLOUR CHORDS|137": (6935923402944867117, 2192, 1096),
        "COLOUR CHORDS|4096": (15200389870869770033, 2192, 1096),
        "COLOUR CHORDS|480": (850505336289909697, 2192, 1096),
        "FILL RUN|137": (18226150723065417553, 784, 392),
        "FILL RUN|4096": (4106045413722640919, 784, 392),
        "FILL RUN|480": (3979931452913269383, 784, 392),
        "FIVE ON EIGHT|137": (6681814527629865689, 1384, 692),
        "FIVE ON EIGHT|4096": (2575403327097904693, 1384, 692),
        "FIVE ON EIGHT|480": (1207922454019823677, 1384, 692),
        "HELD CHORDS|137": (186001706314332209, 224, 112),
        "HELD CHORDS|4096": (7085958618463241081, 224, 112),
        "HELD CHORDS|480": (12315963276677871681, 224, 112),
        "HELD RIFF|137": (5033613599804092693, 272, 136),
        "HELD RIFF|4096": (4541956294766861869, 272, 136),
        "HELD RIFF|480": (17044936948786936793, 272, 136),
        "KOTEKAN|137": (1132105778330419577, 1152, 576),
        "KOTEKAN|4096": (10899387854828914221, 1152, 576),
        "KOTEKAN|480": (15927759286449565921, 1152, 576),
        "MIRROR LINE|137": (1698183730997216413, 1664, 832),
        "MIRROR LINE|4096": (8002098326162288265, 1664, 832),
        "MIRROR LINE|480": (4636775531545251229, 1664, 832),
        "PARALLEL FIFTH|137": (17219275792915981405, 1664, 832),
        "PARALLEL FIFTH|4096": (17198332724567692081, 1664, 832),
        "PARALLEL FIFTH|480": (10598973636903490813, 1664, 832),
        "PING-PONG LEAD|137": (12444968570512600237, 1936, 968),
        "PING-PONG LEAD|4096": (7836208860862860825, 1936, 968),
        "PING-PONG LEAD|480": (14485341514019862041, 1936, 968),
        "REHARMONIZE|137": (13441900979755297533, 2192, 1096),
        "REHARMONIZE|4096": (12617515295263833777, 2192, 1096),
        "REHARMONIZE|480": (3755089074759660257, 2192, 1096),
        "RESTART SHIFT|137": (1024730446153175413, 784, 392),
        "RESTART SHIFT|4096": (10454684972933994957, 784, 392),
        "RESTART SHIFT|480": (13553882252744928153, 784, 392),
        "REVERSE READ|137": (13248157827354854533, 1408, 704),
        "REVERSE READ|4096": (3375087357412803397, 1408, 704),
        "REVERSE READ|480": (9697713669284156817, 1408, 704),
        "RIFF LEAD|137": (14301710619180249681, 912, 456),
        "RIFF LEAD|4096": (17549206381175566473, 912, 456),
        "RIFF LEAD|480": (7461330798594220977, 912, 456),
        "ROOT FOLLOW|137": (6942374587864310037, 912, 456),
        "ROOT FOLLOW|4096": (4965854533556871773, 912, 456),
        "ROOT FOLLOW|480": (6904253427586756173, 912, 456),
        "SCALE WALK|137": (6352342630269116421, 1280, 640),
        "SCALE WALK|4096": (3477875747770587881, 1280, 640),
        "SCALE WALK|480": (4410917892147105569, 1280, 640),
        "STACK ARP|137": (10040119876045641285, 2192, 1096),
        "STACK ARP|4096": (2879260850637698521, 2192, 1096),
        "STACK ARP|480": (883499070582556641, 2192, 1096),
        "STRIDE HARMONY|137": (13285571939804915537, 1664, 832),
        "STRIDE HARMONY|4096": (3818181070772247453, 1664, 832),
        "STRIDE HARMONY|480": (16053570677272463313, 1664, 832),
        "STUTTER WALK|137": (7399685789485738489, 2960, 1480),
        "STUTTER WALK|4096": (16765126107053015361, 2960, 1480),
        "STUTTER WALK|480": (8646259770485679117, 2960, 1480),
        "TILT PHRASE|137": (784271687545260025, 784, 392),
        "TILT PHRASE|4096": (10784733390602846821, 784, 392),
        "TILT PHRASE|480": (15954842590833787017, 784, 392),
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
