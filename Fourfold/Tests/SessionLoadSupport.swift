//  SessionLoadSupport.swift — LOADED LANES PLAY (ferry 2026-12-24). What the session-load tests share:
//  • `SessionHost`: an emulated host around the REAL `FourfoldAudioUnit` — its own `fullState`, publish and render path — with no view anywhere.
//  • `FreshEngine`: the reference. A new Kernel that has never held anything but document B.
//  • `SessionDocs`: seeded random documents over every feature a session can store. A seed alone reproduces a failure.
//  No test framework here: the simulator harness compiles this file too (`run.sh --pagechecks`, test 7).

import AudioToolbox
import AVFoundation

// MARK: - the clock both hosts keep

/// What a host says about time: one sample clock, one musical position, one transport.
final class SessionClock {
    let sr = 48_000.0
    var tempo = 120.0, bpb = 4.0
    var sample = 0.0, playing = false
    private var baseSample = 0.0, baseBeat = 0.0
    var beat: Double { baseBeat + (sample - baseSample) * tempo / 60 / sr }
    func locate(_ b: Double) { baseSample = sample; baseBeat = b }
    /// A stopped host stands still.
    func advance(_ frames: Int) { let b = beat; sample += Double(frames); if !playing { baseSample = sample; baseBeat = b } }
}

/// The part of a host the tests drive: windows out, notes in.
protocol SessionPlayer: AnyObject {
    var clock: SessionClock { get }
    var events: [WireEvent] { get set }
    func render(_ frames: Int)
    func midi(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8)
}
extension SessionPlayer {
    func hold(_ notes: [UInt8]) { for n in notes { midi(0x90, n, 100) } }
    func release(_ notes: [UInt8]) { for n in notes { midi(0x80, n, 0) } }
    func stop(_ frames: Int) { clock.playing = false; render(frames) }
    /// Play on from where the host stands until `to` beats, in windows of `frames` (the last one is cut to end there). `each` runs after every window.
    func play(to: Double, frames: Int, each: () -> Void = {}) {
        clock.playing = true
        while true {
            let left = Int(((to - clock.beat) * 60 / clock.tempo * clock.sr).rounded())
            guard left > 0 else { return }
            render(min(frames, left)); each()
        }
    }
    /// Start at `from`, play to `to`, and hand back what was sent, dated from the start.
    func run(from: Double = 0, to: Double, frames: Int) -> [WireEvent] {
        clock.playing = false; clock.locate(from)
        let mark = events.count, start = Int64(clock.sample)
        play(to: to, frames: frames)
        return SessionCompare.dated(events[mark...], from: start)
    }
}

// MARK: - the real audio unit

final class SessionHost: SessionPlayer {
    let au: FourfoldAudioUnit
    let clock = SessionClock()
    var events: [WireEvent] = []
    private let buf: AVAudioPCMBuffer
    private var block: AURenderBlock?

    /// `made`: an audio unit made elsewhere (by the view controller a host asks for it, with its page).
    init(_ made: FourfoldAudioUnit? = nil, allocate: Bool = true) {
        au = try! made ?? FourfoldAudioUnit(componentDescription: FourfoldAudioUnit.componentDescription, options: [])
        let fmt = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
        buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: 8192)!
        try! au.inputBusses[0].setFormat(fmt); try! au.outputBusses[0].setFormat(fmt)
        au.maximumFramesToRender = 8192
        au.joinsInstances = true      // as the plug-in's view controller makes it: on the list all instances of a process share (FOURFOLD CONTROLLER)
        if allocate { self.allocate() }
    }
    /// A host hands its blocks over before every allocation (the base class drops them when the resources go).
    func allocate() {
        let c = clock
        au.transportStateBlock = { flags, _, _, _ in flags?.pointee = c.playing ? .moving : []; return true }
        au.musicalContextBlock = { bpm, num, den, beat, off, measure in
            let b = c.beat
            bpm?.pointee = c.tempo; num?.pointee = c.bpb; den?.pointee = 4; beat?.pointee = b; off?.pointee = 0; measure?.pointee = (b / c.bpb).rounded(.down) * c.bpb
            return true
        }
        au.midiOutputEventBlock = { [unowned self] t, cable, len, bytes in
            if len >= 3 { self.events.append(WireEvent(sample: Int64(t), cable: cable, b0: bytes[0], b1: bytes[1], b2: bytes[2])) }
            return noErr
        }
        try! au.allocateRenderResources(); au.stopSceneClock(); block = au.renderBlock
    }
    func render(_ frames: Int) {
        var flags = AudioUnitRenderActionFlags(), ts = AudioTimeStamp()
        ts.mSampleTime = clock.sample; ts.mFlags = .sampleTimeValid
        buf.frameLength = AVAudioFrameCount(frames)
        let status = block!(&flags, &ts, AUAudioFrameCount(frames), 0, buf.mutableAudioBufferList, nil)
        precondition(status == noErr, "the render block refused a window (\(status))")
        clock.advance(frames)
    }
    func midi(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { var m = [b0, b1, b2]; au.scheduleMIDIEventBlock?(AUEventSampleTimeImmediate, 0, 3, &m) }
    /// Play on to `to` beats as a real host does: between two windows the main thread gets a turn, and the scene clock its tick.
    func playTicking(to: Double, frames: Int = 512) {
        clock.playing = true
        while true {
            let left = Int(((to - clock.beat) * 60 / clock.tempo * clock.sr).rounded())
            guard left > 0 else { return }
            render(min(frames, left)); now += Double(frames) / clock.sr
            au.sceneClockTick(now: now, enabled: true); SessionHost.turn(1)
        }
    }
    private var now = 0.0
    /// A host restoring a session: the document as saved bytes, through the audio unit's own `fullState`.
    func load(_ d: PluginState) { au.fullState = SessionHost.state(d) }
    static func state(_ d: PluginState) -> [String: Any] { ["com.paulbarrett.fourfold.document": try! JSONEncoder().encode(d)] }
    /// Everything waiting on the main queue runs, and whatever that queues in turn (a load composes, then publishes a turn later).
    static func turn(_ times: Int = 3) {
        for _ in 0..<times {
            var done = false
            DispatchQueue.main.async { done = true }
            while !done { _ = CFRunLoopRunInMode(.defaultMode, 0.01, true) }
        }
    }
    /// What this build would save after opening `d`: the document a session really holds.
    static func saved(_ d: PluginState) -> PluginState {
        let au = try! FourfoldAudioUnit(componentDescription: FourfoldAudioUnit.componentDescription, options: [])
        au.fullState = state(d)
        return au.uiSceneDocument()
    }
}

// MARK: - the reference: an engine that has never held anything but B

final class FreshEngine: SessionPlayer {
    let clock = SessionClock()
    var events: [WireEvent] = []
    let kernel = Kernel()
    /// The first window that left the engine's table of sounding notes (256) nearly full: from there on it can refuse a note.
    private(set) var fullAt: Int64? = nil
    private var waiting: [[UInt8]] = []

    init(_ d: PluginState, barBeats: Double = 4) {
        kernel.store = SnapshotStore(initial: FreshEngine.box(d, barBeats: barBeats))
        kernel.sampleRate = clock.sr
        let c = clock; c.bpb = barBeats
        kernel.midiOut = { [unowned self] t, cable, len, bytes in
            if len >= 3 { self.events.append(WireEvent(sample: Int64(t), cable: cable, b0: bytes[0], b1: bytes[1], b2: bytes[2])) }
            return noErr
        }
        kernel.transportState = { flags, _, _, _ in flags?.pointee = c.playing ? .moving : []; return true }
        kernel.musicalContext = { bpm, num, den, beat, off, measure in
            let b = c.beat
            bpm?.pointee = c.tempo; num?.pointee = c.bpb; den?.pointee = 4; beat?.pointee = b; off?.pointee = 0; measure?.pointee = (b / c.bpb).rounded(.down) * c.bpb
            return true
        }
    }
    /// The snapshot the audio unit owes this document, built from the document alone.
    static func box(_ d: PluginState, barBeats: Double = 4) -> SnapshotBox {
        var st = d
        let chain = FourfoldCompose.chain(FourfoldCompose.Input(lines: d.euclideousLinesResolved, riff: d.euclideousRiffResolved, riffs: d.riffsResolved, activeRiff: d.activeRiffResolved, soloMask: d.euclideousSoloMaskResolved,
                                                                locks: d.euclideousLocksResolved, lockRevs: 0, partSoloMask: d.euclideousPartSoloMaskResolved))
        var m = Machine(machineID: FourfoldCompose.machineID, type: .arp)
        m.defined = true; m.transpose = 0; m.templateChain = chain
        st.machines.append(m)
        let i = st.activeSceneResolved
        var scene = FourfoldCompose.scene(chain: chain)
        if st.scenes.indices.contains(i) {
            scene.stepRate = st.scenes[i].stepRate; scene.swing = st.scenes[i].swing; scene.row8On = st.scenes[i].row8On
            st.scenes[i] = scene
        }
        return SnapshotBuilder.build(from: st, restartBarBeats: barBeats)
    }
    func midi(_ b0: UInt8, _ b1: UInt8, _ b2: UInt8) { waiting.append([b0, b1, b2]) }
    func render(_ frames: Int) {
        var ts = AudioTimeStamp(); ts.mSampleTime = clock.sample; ts.mFlags = .sampleTimeValid
        let nodes: [UnsafeMutablePointer<AURenderEvent>] = waiting.map { _ in .allocate(capacity: 1) }
        defer { nodes.forEach { $0.deallocate() } }
        for (i, bytes) in waiting.enumerated() {
            var ev = AUMIDIEvent()
            ev.eventType = .MIDI; ev.eventSampleTime = Int64(clock.sample); ev.cable = 0; ev.length = UInt16(bytes.count)
            withUnsafeMutableBytes(of: &ev.data) { raw in for (j, b) in bytes.enumerated() where j < raw.count { raw[j] = b } }
            ev.next = i + 1 < nodes.count ? nodes[i + 1] : nil
            nodes[i].withMemoryRebound(to: AUMIDIEvent.self, capacity: 1) { $0.pointee = ev }
        }
        waiting = []
        kernel.render(timestamp: &ts, frameCount: AUAudioFrameCount(frames), events: nodes.first.map { UnsafePointer($0) })
        if fullAt == nil, kernel.diag.activeVoiceCount >= 224 { fullAt = Int64(clock.sample) }
        clock.advance(frames)
    }
}

// MARK: - comparing two runs

enum SessionCompare {
    static func text(_ e: WireEvent, _ sr: Double = 48_000, tempo: Double = 120) -> String {
        String(format: "beat %.3f (sample %lld) cable %d %02x %d %d", Double(e.sample) / sr * tempo / 60, e.sample, e.cable, e.b0, e.b1, e.b2)
    }
    private static func order(_ a: WireEvent, _ b: WireEvent) -> Bool {
        (a.sample, a.cable, a.b0, a.b1, a.b2) < (b.sample, b.cable, b.b0, b.b1, b.b2)
    }
    /// A controller message that repeats the value already on the wire changes nothing, and the engine leaves it out (`emitModCCWire`): a run that begins with the value in force sends one message fewer. So both runs are read without
    /// the messages that change nothing, starting from what each had on the wire before it (`before`), and a controller one run had never sent is unknown until it does.
    static func heard(_ events: [WireEvent], before: [Int: UInt8], other: [Int: UInt8]) -> [WireEvent] {
        var now = before, out: [WireEvent] = []
        for e in events {
            guard e.b0 & 0xF0 == 0xB0 else { out.append(e); continue }
            let k = Int(e.cable) << 11 | Int(e.channel) << 7 | Int(e.b1), had = now[k] ?? other[k]
            now[k] = e.b2
            if had != e.b2 { out.append(e) }
        }
        return out
    }
    /// What a run sent, dated from its start.
    static func dated(_ e: ArraySlice<WireEvent>, from start: Int64) -> [WireEvent] {
        e.filter { $0.sample >= start }.map { WireEvent(sample: $0.sample - start, cable: $0.cable, b0: $0.b0, b1: $0.b1, b2: $0.b2) }
    }
    static func controllers(_ events: ArraySlice<WireEvent>) -> [Int: UInt8] {
        var v: [Int: UInt8] = [:]
        for e in events where e.b0 & 0xF0 == 0xB0 { v[Int(e.cable) << 11 | Int(e.channel) << 7 | Int(e.b1)] = e.b2 }
        return v
    }
    /// nil when the two runs send the same messages at the same samples (messages on one sample may come in any order). `gotBefore` / `wantBefore`: the controller values each had already sent.
    static func diff(_ got0: [WireEvent], _ want0: [WireEvent], gotBefore: [Int: UInt8] = [:], wantBefore: [Int: UInt8] = [:]) -> String? {
        if got0 == want0 { return nil }
        let got = heard(got0, before: gotBefore, other: wantBefore), want = heard(want0, before: wantBefore, other: gotBefore)
        let g = got.sorted(by: order), w = want.sorted(by: order)
        if g == w { return nil }
        let i = zip(g, w).enumerated().first { $0.element.0 != $0.element.1 }?.offset ?? min(g.count, w.count)
        return "\(got.count) messages, not \(want.count); first difference: \(i < g.count ? text(g[i]) : "nothing") where \(i < w.count ? text(w[i]) : "nothing") was due"
    }
    /// The same music, for two runs that may have left different controller values standing before they began (test 7: an open window lets the plug-in play on its own clock while the host stands still, and that moves controllers). Every
    /// note as in `diff`; every controller has the same value at every moment from the first message either run sends for it.
    static func music(_ got: [WireEvent], _ want: [WireEvent], gotBefore: [Int: UInt8] = [:], wantBefore: [Int: UInt8] = [:]) -> String? {
        func isCC(_ e: WireEvent) -> Bool { e.b0 & 0xF0 == 0xB0 }
        if let d = diff(got.filter { !isCC($0) }, want.filter { !isCC($0) }) { return "notes: \(d)" }
        func changes(_ e: [WireEvent]) -> [Int: [Int64: UInt8]] { e.filter(isCC).reduce(into: [:]) { $0[Int($1.cable) << 11 | Int($1.channel) << 7 | Int($1.b1), default: [:]][$1.sample] = $1.b2 } }
        let g = changes(got), w = changes(want)
        for k in Set(g.keys).union(w.keys).sorted() {
            var a = gotBefore[k], b = wantBefore[k]
            for t in Set((g[k] ?? [:]).keys).union((w[k] ?? [:]).keys).sorted() {
                a = g[k]?[t] ?? a; b = w[k]?[t] ?? b
                if a != b { return "controller \(k & 127) on cable \(k >> 11), channel \((k >> 7) & 15), stands at \(a.map(String.init) ?? "nothing") at sample \(t), not \(b.map(String.init) ?? "nothing")" }
            }
        }
        return nil
    }
    /// Test 4's rule for a document loaded while the host runs (ferry §2.2: every lane plays from its NEXT hit). Against the run that had the document all along: no note-on it does not have, and none of its own missing —
    /// but for the later strikes of a hit made before the load (a roll, a strum), which can only fall within the longest lane's step (`grace` beats) of the join. Both slices are cut at `join`. nil = as it should be.
    /// `carried`: pitches, and until when. A riff's TIE carries its note over rests, and the stack leaves that pitch to it (`carriedPitches`); a note struck before the load isn't there, so the stack plays the pitch itself, as at a start
    /// (`EngineReviewTests.testAStopForgetsTheHeldRiffPitch…`), until the lane's riff has struck one of its own. Only on the output the riff holds it on, so where the stack plays on others too, ALL has the same note once more.
    static func joins(_ got: [WireEvent], _ want: [WireEvent], join: Int64, grace: Double, samplesPerBeat: Double, carried: [(pitch: Int, until: Int64)] = []) -> String? {
        func ons(_ e: [WireEvent]) -> [String: (n: Int, sample: Int64, pitch: Int)] {
            e.filter(\.isNoteOn).reduce(into: [:]) { let k = "\($1.sample) \($1.cable) \($1.b0) \($1.b1) \($1.b2)"; $0[k] = (($0[k]?.n ?? 0) + 1, $1.sample, Int($1.b1)) }
        }
        let g = ons(got), w = ons(want), last = join + Int64(grace * samplesPerBeat) + 2
        func name(_ k: String, _ t: Int64) -> String { "\(k) (\(String(format: "%+.3f", Double(t - join) / samplesPerBeat)) beats from the join)" }
        func own(_ v: (n: Int, sample: Int64, pitch: Int)) -> Bool { carried.contains { $0.pitch == v.pitch && v.sample <= $0.until } }
        if let e = g.filter({ $0.value.n > (w[$0.key]?.n ?? 0) && !own($0.value) }).min(by: { ($0.value.sample, $0.key) < ($1.value.sample, $1.key) }) { return "a note that was not due: \(name(e.key, e.value.sample))" }
        if let m = w.filter({ $0.value.n > (g[$0.key]?.n ?? 0) && $0.value.sample > last }).min(by: { ($0.value.sample, $0.key) < ($1.value.sample, $1.key) }) { return "a note missing: \(name(m.key, m.value.sample))" }
        return nil
    }
    /// The pitch each lane's riff carries over tied rests, as the engine itself counts it (−1: none): the stack leaves that one out.
    static func carriedPitches(_ k: Kernel) -> [Int] { Mirror(reflecting: k).descendant("router", "euclideousHeldRiffPitch") as? [Int] ?? [] }
    /// What `events` leaves sounding: (cable, channel, note) with more note-ons than note-offs.
    static func hanging(_ events: [WireEvent]) -> [String] {
        var bal: [Int: Int] = [:]
        for e in events where e.isNoteOn || e.isNoteOff { bal[Int(e.cable) << 11 | Int(e.channel) << 7 | Int(e.b1), default: 0] += e.isNoteOn ? 1 : -1 }
        return bal.filter { $0.value > 0 }.map { "cable \($0.key >> 11) channel \(($0.key >> 7) & 15) note \($0.key & 127)" }.sorted()
    }
    /// A slice of a run from `from` on, for a run that joins it there: every note-on, and every note-off whose note began in the slice (a note already sounding at the join is the other run's own to end).
    /// `joined`: the run that joined at `from`. A hit due exactly there is the first of its first window; the run that was there all along sent it as the last of the window before, up to a sample earlier. The gap kept before a repeated note is
    /// one and a half windows long, and that window may be a short one, so such a note may also end up to `gap` samples apart.
    static func slice(_ events: [WireEvent], from: Int64, joined: [WireEvent]? = nil, gap: Int64 = 512 * 3 / 2 + 1) -> [WireEvent] {
        func key(_ e: WireEvent) -> Int { Int(e.cable) << 11 | Int(e.channel) << 7 | Int(e.b1) }
        var events = events
        if let joined {
            for i in events.indices where (from - 1...from).contains(events[i].sample) && events[i].isNoteOn && joined.contains(where: { $0.isNoteOn && $0.sample == from && key($0) == key(events[i]) }) {
                events[i].sample = from
                if let a = events[i...].firstIndex(where: { $0.isNoteOff && key($0) == key(events[i]) }), let b = joined.first(where: { $0.isNoteOff && $0.sample > from && key($0) == key(events[i]) }), abs(events[a].sample - b.sample) <= gap { events[a].sample = b.sample }
            }
        }
        var open: [Int: Int] = [:], out: [WireEvent] = []
        for e in events where e.sample >= from {
            let k = key(e)
            if e.isNoteOn { open[k, default: 0] += 1; out.append(e) } else if e.isNoteOff { if open[k, default: 0] > 0 { open[k]! -= 1; out.append(e) } } else { out.append(e) }
        }
        return out
    }
}

// MARK: - random documents

struct SessionRNG: RandomNumberGenerator {
    var s: UInt64
    init(_ seed: UInt64) { s = seed &+ 0x9E37_79B9_7F4A_7C15 }
    mutating func next() -> UInt64 { s &+= 0x9E37_79B9_7F4A_7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9; z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB; return z ^ (z >> 31) }
    mutating func i(_ r: ClosedRange<Int>) -> Int { Int.random(in: r, using: &self) }
    mutating func b(_ p: Double = 0.5) -> Bool { Double.random(in: 0..<1, using: &self) < p }
    mutating func d(_ lo: Double, _ hi: Double) -> Double { Double.random(in: lo...hi, using: &self) }
    mutating func pick<T>(_ a: [T]) -> T { a[Int.random(in: 0..<a.count, using: &self)] }
}

enum SessionDocs {
    /// `SESSION_PAIRS` / `SESSION_FROM` (passed as TEST_RUNNER_… to xcodebuild) choose a deeper or a single run.
    static func seeds(_ normal: Int) -> Range<UInt64> {
        let e = ProcessInfo.processInfo.environment, n = Int(e["SESSION_PAIRS"] ?? "") ?? normal, from = UInt64(e["SESSION_FROM"] ?? "") ?? 1
        return from..<(from + UInt64(n))
    }
    /// One lane, over everything a lane stores that can reach the sound.
    private static func lane(_ i: Int, _ base: EuclidLine, _ g: inout SessionRNG, drum: Bool) -> EuclidLine {
        var l = base
        rhythm(&l, &g); riff(&l, &g); stack(&l, &g); sources(&l, i, &g)
        if g.b(0.6) { restarts(&l, &g) } else { euclideousPinRestartChains(&l, .from([]), .from([])) }
        if g.b(0.3) { l.muteCells16 = UInt16(g.i(0...0xFFFF)); l.muteUnit = UInt8(g.i(0...3)) }
        if g.b(0.35) { fills(&l, &g) }
        if g.b(0.35) { alt(&l, &g, drum: drum) }
        if g.b(0.4) { gates(&l, &g) }
        if g.b(0.4) { velocities(&l, &g) }
        if g.b(0.15) { answer(&l, i, &g) }
        return l
    }
    private static func rhythm(_ l: inout EuclidLine, _ g: inout SessionRNG) {
        l.steps = g.i(2...16); l.pulses = g.i(1...l.steps); l.rotate = g.i(-8...8)
        l.direction = g.pick(EuclidDir.allCases); l.patternMiss = g.b(0.15) ? true : nil
        l.rate = g.b(0.7) ? g.pick(ArpRate.allCases) : nil
        l.tilt = g.b(0.3) ? g.d(-1, 1) : nil; l.tiltFine = g.b(0.2) ? g.d(-1, 1) : nil; l.offsetFraction = g.b(0.2) ? g.d(0, 0.99) : nil
        if g.b(0.15) { let n = l.steps; l.customHits = (0..<n).map { _ in g.b() } }
        l.octave = g.i(-2...2); l.velocity = g.b(0.3) ? g.d(0.2, 1.5) : nil; l.velocityAbsolute = g.b(0.3) ? g.i(1...127) : nil
        l.gate = g.pick([nil, 0.99, 0.5, g.d(0.05, 1)])
    }
    private static func riff(_ l: inout EuclidLine, _ g: inout SessionRNG) {
        l.riffOn = g.b(0.75)
        l.riffRotate = g.i(0...7); l.riffOctave = g.i(-2...2); l.riffDir = g.pick(RiffDir.allCases); l.riffInvert = g.b(0.2)
        l.riffOnRest = g.pick(EuclidRiffOnRest.allCases); l.riffStride = g.i(1...7); l.riffLength = g.i(1...8)
        l.riffAdvanceStep = g.b(0.3); l.riffAdvanceEvery = g.i(1...8); l.melodyTranspose = g.i(-5...5)
        l.riffOutTranspose = g.b(0.2) ? g.i(-12...12) : nil
        l.riffOutMask = g.pick([nil, nil, UInt8(g.i(1...15))]); l.notesOutMask = g.pick([nil, nil, UInt8(g.i(1...15))])
    }
    private static func stack(_ l: inout EuclidLine, _ g: inout SessionRNG) {
        l.notesOn = g.b(0.65)
        var ranks = Array(UInt8(0)...7); ranks.shuffle(using: &g)
        l.notesLitOrder = Array(ranks.prefix(g.i(1...4)))
        l.notesWhen = g.pick([0b01, 0b10, 0b11]); l.notesChance = g.pick([100, 100, 50]); l.notesGaps = g.b(0.3); l.notesFirst = g.b(0.2); l.notesReceivedOnly = g.b(0.15)
        l.notesGate = g.pick([nil, 0.99, g.d(0.05, 1)]); l.notesVelocity = g.b() ? g.i(1...127) : nil
        l.notesOutTranspose = g.b(0.2) ? g.i(-12...12) : nil
        if g.b(0.6) {
            l.notesOrderChain = (0..<g.i(1...3)).map { _ in EuclideousOrderChip(value: g.pick(EuclideousOrderMode.allCases), hits: g.i(1...6)) }
            l.notesVoicesChain = (0..<g.i(1...3)).map { _ in EuclideousVoicesChip(value: g.pick(EuclideousVoicesMode.allCases), hits: g.i(1...6)) }
            l.notesSpreadChain = (0..<g.i(1...2)).map { _ in EuclideousSpreadChip(value: g.pick(EuclideousSpreadMode.allCases), hits: g.i(1...6)) }
            l.notesBassOn = g.b(0.3); l.notesBassMode = g.pick(EuclideousBassMode.allCases)
            l.notesShiftStart = g.i(0...7); l.notesDriftOn = g.b(0.3); l.notesDriftStep = g.i(1...3)
        }
    }
    private static func sources(_ l: inout EuclidLine, _ i: Int, _ g: inout SessionRNG) {
        l.poolSrcMask = g.pick([nil, 0b00001, 0b00010, 0b10000, 0b00100, 0b01000, 0b01100, UInt8(g.i(1...31))])
        l.midiMode = g.pick([nil, nil, .add, .replace, .root])
        l.poolHold = g.b(0.15) ? g.i(1...euclideousPoolHoldLock) : nil
        l.poolSustainOn = g.b(0.2) ? true : nil; l.poolSustainMode = g.pick(EuclideousSustainMode.allCases)
        l.riffSourceLane = g.b(0.1) ? g.i(0...3) : nil
        if g.b(0.1) { l.euclidFrom = g.i(0...3); l.euclidFromOffset = g.i(0...3) }
        l.riffNudge = g.b(0.1) ? g.i(-10...10) : nil; l.stackNudge = g.b(0.1) ? g.i(-10...10) : nil
    }
    private static func restarts(_ l: inout EuclidLine, _ g: inout SessionRNG) {
        let ru = g.pick(EuclideousRhythmRestartUnit.allCases), mu = g.pick(EuclideousMelodyRestartUnit.allCases)
        func chain(_ g: inout SessionRNG, hit: Bool) -> [UInt8] { (0..<g.i(1...4)).map { _ in g.pick(euclideousRestartLinkLadder(hit: hit)) } }
        euclideousPinRestartChains(&l, .from(chain(&g, hit: false)), .from(chain(&g, hit: mu == .hit)))
        l.restartRhythmUnit = ru; l.restartMelodyUnit = mu
        l.restartRhythmSource = g.b(0.4) ? g.i(0...3) : nil; l.restartMelodySource = g.b(0.4) ? g.i(0...3) : nil
        l.restartRhythmOn = g.b(0.8) ? nil : g.b(); l.restartMelodyOn = g.b(0.8) ? nil : g.b(); l.restartMelodyWithRhythm = g.b(0.3)
    }
    private static func fill(_ g: inout SessionRNG) -> EuclideousFill2 {
        var f = EuclideousFill2()
        f.fillBars = (0..<16).map { _ in g.b(0.5) }; f.fillSpeed = UInt8(g.i(0...4)); f.fillLength = UInt8(g.i(0...2)); f.fillCurve = g.pick(EuclideousFillCurve.allCases)
        f.fillOrder = g.pick(EuclideousFillOrder.allCases); f.fillHits = g.pick(EuclideousFillHits.allCases); f.fillNotes = g.pick(EuclideousFillNotes.allCases); f.fillRanks = Int8(g.i(-7...7))
        f.fillShape = g.pick(EuclideousFillShape.allCases); f.fillSwell = Int8(g.i(-3...3)); f.fillRoll = UInt8(g.i(0...4)); f.fillChance = g.pick([50, 100, 100]); f.fillBreak = g.b(0.2); f.fillLand = g.b()
        f.fillDrumOrder = g.pick(EuclideousFillDrumOrder.allCases); f.fillPoolLit = (0..<4).map { _ in g.b() }
        return f
    }
    private static func fills(_ l: inout EuclidLine, _ g: inout SessionRNG) {
        l.fill2 = fill(&g); l = l.fillProjected(2); l.fill2 = g.b() ? fill(&g) : nil
        l.fillOn = g.b(0.85); l.fillLoop = g.pick([4, 8, 16])
    }
    private static func alt(_ l: inout EuclidLine, _ g: inout SessionRNG, drum: Bool) {
        l.altUnit = g.pick(EuclideousAltUnit.allCases); l.altMainCount = UInt8(g.i(1...8)); l.altAltCount = UInt8(g.i(1...8))
        func part(_ g: inout SessionRNG) -> EuclideousAltPart {
            var p = EuclideousAltPart()
            p.outOn = g.b(); p.out = UInt8(g.i(1...15)); p.octOn = g.b(); p.oct = g.i(-2...2); p.velOn = g.b(); p.vel = g.i(1...127); p.gateOn = g.b(); p.gate = g.i(1...99)
            if drum { p.noteOn = g.b(0.3); p.note = UInt8(g.i(30...60)) }
            return p
        }
        l.altRiff = part(&g); l.altNotes = part(&g)
    }
    private static func gates(_ l: inout EuclidLine, _ g: inout SessionRNG) {
        let stops = EuclideousGateStop.allCases
        for p in EuclideousGatePart.allCases {
            let a = stops[g.i(0...17)], b = g.b(0.25) ? EuclideousGateStop.next : stops[g.i(0...18)]
            euclideousGateApply(&l, part: p, long: false, stop: min(a, b)); euclideousGateApply(&l, part: p, long: true, stop: max(a, b))
            euclideousGateWalkApply(&l, part: p, .direction(g.pick([RiffDir.forward, .reverse, .pingpong]))); euclideousGateWalkApply(&l, part: p, .every(g.pick(EuclideousDrumRiffEvery.allCases)))
            euclideousGateWalkApply(&l, part: p, .length(g.i(1...8))); euclideousGateWalkApply(&l, part: p, .shift(g.i(0...7))); euclideousGateWalkApply(&l, part: p, .stride(g.i(1...7)))
        }
        if g.b(0.4) {
            let m = EuclideousGateMode.allCases
            l.riffGateMode = g.pick(m); l.stackGateMode = g.pick(m); l.drumGateMode = g.pick(m); l.kitGateMode = g.pick(m)
            l.riffGateShortMs = g.i(20...200); l.riffGateLongMs = g.i(200...900); l.stackGateShortPct = g.i(5...50); l.stackGateLongPct = g.i(50...100)
        }
    }
    private static func velocities(_ l: inout EuclidLine, _ g: inout SessionRNG) {
        let e = EuclideousDrumRiffEvery.allCases, d = [RiffDir.forward, .reverse, .pingpong]
        l.riffVelLevel = g.i(30...110); l.riffVelAccent = g.i(0...40); l.riffVelDirection = g.pick(d); l.riffVelEvery = g.pick(e); l.riffVelLen = g.i(1...8); l.riffVelShift = g.i(0...7); l.riffVelStride = g.i(1...7); l.riffVelFlip = g.b()
        l.stackVelLevel = g.i(30...110); l.stackVelAccent = g.i(0...40); l.stackVelDirection = g.pick(d); l.stackVelEvery = g.pick(e); l.stackVelLen = g.i(1...8); l.stackVelShift = g.i(0...7)
        l.drumVelLevel = g.i(30...110); l.drumVelAccent = g.i(0...40); l.kitVelLevel = g.i(30...110); l.kitVelAccent = g.i(0...40); l.kitRiffDirection = g.pick(d); l.kitRiffEvery = g.pick(e); l.kitRiffLen = g.i(1...8)
        if g.b(0.15) { l.riffVelOff = g.b(); l.stackVelOff = g.b() }
    }
    private static func answer(_ l: inout EuclidLine, _ i: Int, _ g: inout SessionRNG) {
        l.listenSource = g.i(0...3); l.listenDelay = g.i(0...6); l.listenInterval = g.i(-6...6); l.listenOctave = g.i(-2...2)
        l.answerRhythmOn = g.b(); l.answerRhythmMode = g.pick(EuclideousAnswerRhythmMode.allCases); l.answerRhythmCycle = g.b()
        l.answerPitchOn = g.b(); l.answerPitchMode = g.pick(EuclideousAnswerPitchMode.allCases); l.answerPitchCycle = g.b()
        l.answerTradeOn = g.b(0.3); l.answerTradeMode = g.pick(EuclideousAnswerTradeMode.allCases); l.answerTradeWith = g.i(0...3); l.answerCycleEach = g.i(1...8); l.answerCycleUnit = g.pick(EuclideousAnswerCycleUnit.allCases)
    }
    private static func drumLane(_ l: inout EuclidLine, _ g: inout SessionRNG) {
        l.drumNote = UInt8(g.i(35...60))
        l.drumPoolLit = (0..<8).map { _ in g.b(0.5) }
        l.swapOn = g.b(0.8); l.swapMode = g.pick([.swap, .layer]); l.swapCount = g.pick([.hits, .misses, .passes]); l.swapDelay = UInt8(g.i(0...3))
        l.swapPassFirst = g.b(); l.swapPassMid = g.b(); l.swapPassLast = g.b(); l.swapMissInner = g.b(); l.swapMissOuter = g.b()
        let of = g.i(2...8); l.swapOf = UInt8(of); l.swapHits = UInt8(g.i(1...of)); l.swapOffset = UInt8(g.i(0...of - 1))
        l.drumChance = g.pick([nil, nil, 50]); l.secondChance = g.pick([nil, nil, 50])
    }
    private static func laneRatchet(_ g: inout SessionRNG) -> EmitterRatchet? {
        guard g.b(0.6) else { return nil }
        let n = g.i(2...16)
        var r = EmitterRatchet(on: g.b(0.85), steps: n, hits: g.i(1...n), offset: g.i(0...n - 1), chance: g.pick([100, 100, 50]), strikes: g.i(2...4))
        r.restartBars = g.pick([0, 0, 1, 2, 3]); r.perHit = g.b(0.2) ? true : nil; r.hitCountBits = UInt32(truncatingIfNeeded: g.next()); r.countsBits = g.pick([nil, UInt8(g.i(1...7))])
        r.length = g.pick([nil] + EmitterStrikeLength.allCases); r.bend = g.pick([nil, g.i(-10...10) * 10]); r.vel = g.pick([nil] + EmitterStrikeVel.allCases); r.depth = g.pick([nil, g.i(0...20) * 5])
        return r
    }
    private static func grid(_ g: inout SessionRNG) -> EuclideousRiff {
        var r = EuclideousRiff(); r.steps = 8; r.ranks = (0..<8).map { _ in g.b(0.2) ? 0 : g.i(1...8) }; return r
    }
    private static func chords(_ g: inout SessionRNG) -> MachineParams {
        var p = MachineParams(); let n = g.i(1...16)
        p.chordsSteps = n; p.chordsDegrees = (0..<n).map { _ in g.b(0.1) ? -1 : g.i(0...7) }; p.chordsRate = g.pick([.r1_1, .r1_2, .r1_4])
        return p
    }
    /// The whole document, decided by its seed alone. `mode`: DRUM (true) or MELODIC (false); nil lets the seed choose.
    static func random(_ seed: UInt64, drum mode: Bool? = nil) -> PluginState {
        var g = SessionRNG(seed), s = PluginState.makeInit()
        let drawn = g.b(0.35), drum = mode ?? drawn
        var ls = s.euclideousLinesResolved
        if drum { ls = euclideousSetSessionMode(ls, drum: true) }
        for i in 0..<4 { ls[i] = lane(i, ls[i], &g, drum: drum); if drum { drumLane(&ls[i], &g) } }
        var r = SessionRNG(seed ^ 0x4C41_4E45_5254_4348)      // DRUM RATCH ON THE LANES came after this generator: a row of numbers of its own, so everything else in a seed's document stays what it was
        for i in 0..<4 { ls[i].drumRatch = laneRatchet(&r); ls[i].kitRatch = laneRatchet(&r) }      // (a MELODIC lane keeps them and does nothing with them)
        s.euclideousLines = ls
        session(&s, &g)
        if g.b(0.35) { scenes(&s, &g) }
        if g.b(0.25) { let now = s.euclideousLinesResolved; s.euclideousLocks = now.map { g.b() ? EuclideousLaneLock.locking($0, grid: g.pick(EuclideousLockGrid.allCases)) : EuclideousLaneLock() } }
        return s
    }
    private static func session(_ s: inout PluginState, _ g: inout SessionRNG) {
        s.euclideousPartSoloMask = g.b(0.2) ? UInt8(g.i(1...255)) : nil
        s.busChannels = g.pick([nil, [1, 1, 1, 1], [16, 1, 9, 2]])
        s.riffs = [grid(&g)]; s.activeRiff = 0
        if g.b(0.3) {
            s.riffPoly = true
            s.polyRiff = EuclideousPolyRiff(notes: (0..<g.i(2...14)).map { _ in EuclideousPolyNote(col: g.i(0...15), rank: g.i(1...8), len: g.i(1...8)) })
        }
        if g.b(0.2) { var c = EuclideousGridChance(); c.riffRank = (0..<8).map { _ in g.pick([100, 50, 80]) }; c.stackLane = (0..<4).map { _ in g.pick([100, 60]) }; s.euclideousGridChance = c }
        s.euclideousKeyRoot = g.i(0...11); s.euclideousKeyType = g.pick(ScaleType.allCases)
        s.euclideousHoldLatchMode = g.pick([nil, nil, .hold, .latch])
        s.setEuclideousChordSet(0, chords(&g)); s.setEuclideousChordSet(1, chords(&g))
        var plan = s.sourcePlanResolved; plan.midiOctaves = g.pick([.ignore, .keep]); plan.midiMode = g.pick([.add, .replace]); plan.pickNotes = (0..<g.i(1...5)).map { _ in UInt8(g.i(48...76)) }.sorted(); s.euclideousSourcePlan = plan
        s.velocityGrid = g.b(0.5) ? (0..<8).map { _ in UInt8(g.i(1...4)) } : nil; s.gateGrid = g.b(0.5) ? (0..<8).map { _ in UInt8(g.i(1...4)) } : nil; s.minNoteMs = g.b(0.5) ? g.i(1...50) : nil
        s.euclideousAllChain = g.b(0.25) ? (0..<g.i(1...3)).map { _ in g.pick([1, 2, 3, 4]) } : nil
        s.euclideousSameNoteGuard = g.b(0.8) ? nil : false
        if g.b(0.2) { var m = EuclideousOutputMutes(); for o in 0..<4 { m[o] = EuclideousOutputMute(cells16: UInt16(g.i(0...0xFFFF)), passes: UInt8(g.i(1...8))) }; s.euclideousOutputMutes = m }
        if g.b(0.25) {
            var r = EmitterRatchetSet()
            for o in 0..<4 where g.b() { let n = g.i(2...16); r[o] = EmitterRatchet(on: true, steps: n, hits: g.i(1...n), offset: g.i(0...n - 1), chance: g.pick([100, 100, 50]), strikes: g.i(2...4)) }
            s.euclideousEmitterRatchets = r
        }
        if g.b(0.2) {
            var c = EmitterCCSet()
            for k in 0..<4 { var x = c[k * 4]; x.on = true; x.valueMode = g.pick(EmitterCCValueMode.allCases); x.to = g.pick(EmitterCCTo.allCases); x.curve = g.pick(EmitterCCCurve.allCases); x.passes = g.i(1...4); c[k * 4] = x }
            s.euclideousEmitterCCs = c
        }
        if g.b(0.1) { s.riffMaster = g.b(); s.stackMaster = g.b(); s.drumMaster = g.b(); s.swapMaster = g.b() }
        s.euclideousHostStopBehavior = g.pick([nil, .keepPlaying, .stop])
    }
    /// A scene bank with two captured scenes (one of them on), SWITCH, PLAYHEADS and REVERT.
    private static func scenes(_ s: inout PluginState, _ g: inout SessionRNG) {
        fourfoldCaptureScene(0, in: &s)
        var l = s.euclideousLinesResolved
        for i in 0..<4 where g.b() { l[i].riffOn = g.b(); l[i].notesOn = g.b(); rhythm(&l[i], &g) }
        s.euclideousLines = l
        fourfoldCaptureScene(1, in: &s)
        s.fourfoldSceneSwitch = g.pick(FourfoldSceneSwitch.allCases); s.fourfoldScenePlayheads = g.pick(FourfoldScenePlayheads.allCases)
        s.fourfoldSceneRevert = 0   // REVERT is a state of A's in the tests, not of B's: it needs the scene clock, which the reference has not got
    }
    /// What Paul's MELODIC instance showed: four lanes, PLAY RIFF and PLAY STACK on, one output each, HOLD and LATCH off.
    static func fourLanes(drum: Bool = false, rate: [ArpRate] = [.r1_8, .r1_16, .r1_8, .r1_4], pulses: [Int] = [5, 3, 7, 4]) -> PluginState {
        var d = PluginState.makeInit(), l = d.euclideousLinesResolved
        if drum { l = euclideousSetSessionMode(l, drum: true) }
        for i in 0..<4 {
            l[i].steps = 8; l[i].pulses = pulses[i]; l[i].rate = rate[i]; l[i].riffOn = true; l[i].notesOn = true; l[i].enabled = true; l[i].notesLitOrder = [0, 2]
            if drum { l[i].drumPoolLit = [true, true, false, false, false, false, false, false]; l[i].swapOn = true; l[i].swapHits = 1; l[i].swapOf = 2 }
            euclideousPinRestartChains(&l[i], .from(i == 1 ? [1] : []), .from([]))
        }
        d.euclideousLines = l
        return d
    }
    /// The same document with every lane and part switched on and nothing silencing it — what Paul's MELODIC instance showed.
    static func allOn(_ d: PluginState) -> PluginState {
        var s = d, l = d.euclideousLinesResolved
        for i in 0..<4 { l[i].riffOn = true; l[i].notesOn = true; l[i].enabled = true; l[i].muteCells16 = nil; l[i].poolSrcMask = nil }
        s.euclideousLines = l; s.euclideousPartSoloMask = nil; s.euclideousSoloMask = nil; s.euclideousOutputMutes = nil
        return s
    }
}
