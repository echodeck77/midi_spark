//  SessionLoadPairTests.swift — LOADED LANES PLAY (ferry 2026-12-24) §3 test 9: tests 1 to 4 over random pairs of documents, through the real audio unit's load path with no view. A failure prints the seed that reproduces it.
//  In the suite a few dozen pairs; the ferry's 10,000 (and any one seed) by hand:
//      TEST_RUNNER_SESSION_FROM=<first seed> TEST_RUNNER_SESSION_PAIRS=<how many> sh Scripts/run-fourfold-tests.sh -only-testing:FourfoldTests/SessionLoadPairTests

import XCTest

/// One pair, decided by its seed alone: two documents, a host (window, tempo, meter), the chords played into it, and when it stops and loads. One seed in 16 plays the full 32 bars of the ferry's reference, the others 8 bars.
struct SessionPair {
    let seed: UInt64, a: PluginState, b: PluginState
    let frames: Int, tempo: Double, bar: Double, to: Double
    let chords: [(at: Double, notes: [UInt8])]                 // the first is held before the start
    let order: Int, stopAt: Double, playA: Double, joinAt: Double
    static let orders = ["before the resources were allocated", "after they were", "twice", "twice, the first not yet published", "from another thread"]

    init(_ seed: UInt64) {
        self.seed = seed
        a = SessionHost.saved(SessionDocs.random(seed &* 2)); b = SessionHost.saved(SessionDocs.random(seed &* 2 &+ 1))
        var g = SessionRNG(seed ^ 0xABCD)
        frames = g.pick([256, 512, 512, 1024, 1024, 2048, 4096]); tempo = g.pick([120, 120, 125, 93.75, 100, 60, 174.3, g.d(40, 240)]); bar = g.pick([4, 4, 4, 4, 3, 5, 3.5])
        to = seed % 16 == 0 ? 32 * bar : 8 * bar
        joinAt = g.d(0.1, 6 * bar); stopAt = g.d(4 * bar, to); playA = g.d(1, 20); order = g.i(0...4)
        var c: [(Double, [UInt8])] = [(0, g.b(0.85) ? [62, 65, 69] : [])]
        for _ in 0..<g.i(0...2) { c.append((g.d(joinAt + 0.1, to), g.pick([[60, 64, 67], [57, 60, 64, 67], [50], []]))) }   // (after the join: a HOLD or LATCH that was not there yet cannot know a chord that came and went before it)
        chords = c.sorted { $0.0 < $1.0 }.map { (at: $0.0, notes: $0.1) }
    }

    // MARK: the playing
    private func ready(_ p: SessionPlayer) { p.clock.tempo = tempo; p.clock.bpb = bar }
    private func change(_ p: SessionPlayer, from: [UInt8], to: [UInt8]) { p.release(from.filter { !to.contains($0) }); p.hold(to.filter { !from.contains($0) }) }
    /// The host stands still with the first chord held, long enough for every note that was let go to be forgotten.
    private func rest(_ p: SessionPlayer, holding: [UInt8]) { change(p, from: holding, to: chords[0].notes); for _ in 0..<max(1, 4096 / frames) { p.stop(frames) } }
    /// From the top to `end`, the chords changing on the way, and `event` at its time. Hands back what was sent, dated from the start, and the chord held at the end.
    private func perform(_ p: SessionPlayer, to end: Double, event: (at: Double, run: () -> Void)? = nil, each: () -> Void = {}) -> (events: [WireEvent], holding: [UInt8]) {
        p.clock.playing = false; p.clock.locate(0)
        let mark = p.events.count, start = Int64(p.clock.sample); var holding = chords[0].notes
        var todo: [(at: Double, run: () -> Void)] = chords.dropFirst().map { c in (c.at, { self.change(p, from: holding, to: c.notes); holding = c.notes }) }
        if let event { todo.append(event) }
        for t in todo.sorted(by: { $0.at < $1.at }) where t.at < end { p.play(to: t.at, frames: frames, each: each); t.run() }
        p.play(to: end, frames: frames, each: each)
        return (SessionCompare.dated(p.events[mark...], from: start), holding)
    }
    /// `d` alone from the start: a new engine that never held anything else, in the same windows (`cut`: where the other run's window was cut to load a document). `heard`: the chords the player played before it.
    /// `dropped`: how many notes the flood limit held back. `before`: the controller values it had sent before the run. `full`: when so many notes were sounding that the engine could refuse one (.max: never). `carried`: at `cut`.
    private func reference(_ d: PluginState, cut: Double? = nil, heard: [[UInt8]] = []) -> (events: [WireEvent], dropped: Int, before: [Int: UInt8], full: Int64, carried: [Int]) {
        let r = FreshEngine(d, barBeats: bar); ready(r)
        if !heard.isEmpty { r.stop(frames) }
        for (i, c) in heard.enumerated() where i > 0 { change(r, from: heard[i - 1], to: c); r.clock.playing = true; for _ in 0..<max(1, 4096 / frames) { r.render(frames) } }      // in windows that run: with HOLD or LATCH on, a chord played to a host that stands still is not taken up
        rest(r, holding: heard.last ?? []); let before = SessionCompare.controllers(r.events[...]), start = Int64(r.clock.sample)
        var carried: [Int] = []
        return (perform(r, to: to, event: cut.map { ($0, { carried = SessionCompare.carriedPitches(r.kernel) }) }).events, r.kernel.diag.floodDropped, before, r.fullAt.map { $0 - start } ?? .max, carried)
    }
    /// The chords played before the second start, when none is held at it. MIDI IN ROOT keeps the last root until a load, as built (its ferry §1.4), so the run a second start is compared with must have heard the same keys, in the same order (each
    /// key pressed under LATCH joins the chord or leaves it).
    private var played: [[UInt8]] { let c = chords.filter { $0.at < stopAt }.map(\.notes); return c[0].isEmpty && c.contains { !$0.isEmpty } ? c : [] }
    /// B as test 4 loads it: without the nine things that count or remember their own past, and so begin at a load instead of joining. Tests 1 to 3 have all nine.
    ///   · RATCH: an output's pattern counts its hits from the load (the RATCHET ferry makes a load a count origin), and so do a DRUM lane's own two (§2.3 of theirs) · CC: a controller glides from the last hit's value · ANSWER's PITCH (in no build's tabs): the answering lane has heard
    ///     nothing yet; the exceptions table of `RenderInvariantTests` excuses it from seeks too
    ///   · FILL's FLAT keeps the first rank it hears in a fill and a drum fill's GAPS counts its empty steps: joined in the middle, that one fill can differ (`testAFillJoinedHalfwayIsRightFromTheNextBar` has them)
    ///   · ALT counting HITs on a stack that plays in the gaps too, on a lane with FILL lit: a gap follows the last hit struck, and a fill strikes others than the rhythm does. Right from the lane's next hit on
    ///     (`testAGapStackInAFillIsOnTheRightSideOfAltFromTheNextHit`)
    ///   · under TIE a stack leaves out the pitch the riff carries (`carriedPitches` measures that), and two things hang on it: STRUM and RUN close up round that pitch, so when their other notes come depends on a riff note from before the
    ///     load; and a lane that borrows the stack (ANSWER's TRADE, in no build's tabs) doesn't get the note, which it would play at its own octave
    ///   · TRADE onto a DRUM lane: a note handed to it before its own first step after the load counts its velocity row from beat 0, not from the lane's last restart
    ///   · a gate or velocity row at OFF beside a FILL: while one lane is in its fill, the others sound their steps at OFF too, until the filling lane's next step outside it. That is so in every run, load or no load; it is reported and
    ///     not changed here (the ferry's §2.6), and whether a step at OFF sounds hangs on a filled step from before the load
    private var joining: PluginState {
        var d = b, l = d.euclideousLinesResolved; d.euclideousEmitterRatchets = nil; d.euclideousEmitterCCs = nil
        let tied = l.contains { $0.riffOnRest == .tie && $0.notesOnResolved }, fills = l.contains(where: \.fillOnResolved)
        for i in 0..<4 {
            l[i].drumRatch = nil; l[i].kitRatch = nil
            l[i].answerPitchOn = false; if tied || l[i].laneModeResolved == .drum { l[i].answerTradeOn = false }
            if fills { for part in EuclideousGatePart.allCases {
                let k = EuclideousGateModeKeys.of(part); l[i][keyPath: k.velOff] = nil
                for m in EuclideousGateMode.allCases where l[i].gatePair(part, m).short == 0 { l[i][keyPath: k.pair(m).short] = m.lowest }
            } }
            if l[i].riffOnRest == .tie { l[i].notesSpreadChain = [EuclideousSpreadChip(value: .together, hits: 1)] }
            if l[i].fillOnResolved, l[i].notesGapsResolved, l[i].altUnitResolved == .hit { l[i].altUnit = .step }
            if l[i].fillNotes == .flat { l[i].fillNotes = .riff }; if l[i].fillDrumOrder == .gaps { l[i].fillDrumOrder = .run }
            if var f = l[i].fill2 { if f.fillNotes == .flat { f.fillNotes = .riff }; if f.fillDrumOrder == .gaps { f.fillDrumOrder = .run }; l[i].fill2 = f }
        }
        d.euclideousLines = l
        if var k = d.euclideousLocks { for i in k.indices where i < 4 && k[i].on == true { k[i] = .locking(l[i], grid: k[i].grid ?? .bar1) }; d.euclideousLocks = k }   // a locked lane loads as its locked state
        return SessionHost.saved(d)
    }
    /// Outputs that play in `want` and never once in `got` — the bug as Paul heard it.
    static func silent(_ got: [WireEvent], _ want: [WireEvent]) -> [UInt8] {
        (1...4).map { UInt8($0) }.filter { c in want.contains { $0.isNoteOn && $0.cable == c } && !got.contains { $0.isNoteOn && $0.cable == c } }
    }

    /// The ferry's tests 1 to 4, one after the other on one audio unit.
    func failures() -> [String] {
        var out: [String] = []
        func bad(_ test: String, _ got: [WireEvent], _ want: [WireEvent], _ d: String?) { if let d { out.append("seed \(seed), \(test)\(Self.silent(got, want).isEmpty ? "" : " SILENT outputs \(Self.silent(got, want))"): \(d)") } }
        let fresh = reference(b), want = fresh.events, h = SessionHost(allocate: order != 0)
        // 1: B loaded before the resources are allocated, after, twice, or from a thread of the host's; started
        ready(h)
        switch order {
        case 0: h.load(b); SessionHost.turn(); h.allocate()
        case 2: h.load(b); SessionHost.turn(); h.load(b)
        case 3: h.load(b); h.load(b)
        case 4: let done = DispatchSemaphore(value: 0); DispatchQueue.global().async { h.load(b); done.signal() }; while done.wait(timeout: .now()) == .timedOut { SessionHost.turn(1) }
        default: h.load(b)
        }
        SessionHost.turn(); h.au.setRestartBarBeats(bar); SessionHost.turn()          // (the audio unit's timer hands the meter over within half a second)
        h.hold(chords[0].notes); h.stop(frames)
        let first = perform(h, to: stopAt), whole = Int64(stopAt * 60 / tempo * h.clock.sr) - Int64(2 * frames)
        // …to a random stop: compared up to the last window the reference has too
        func upTo(_ e: [WireEvent]) -> [WireEvent] { e.filter { $0.sample < whole } }
        bad("test 1 (loaded \(Self.orders[order]))", upTo(first.events), upTo(want), SessionCompare.diff(upTo(first.events), upTo(want)))
        // 2: stopped there, and started again
        rest(h, holding: first.holding)
        var sent = SessionCompare.controllers(h.events[...])
        let second = perform(h, to: to)
        let again = played.isEmpty ? fresh : reference(b, heard: played)
        bad("test 2 (the second start)", second.events, again.events, played.isEmpty ? SessionCompare.diff(second.events, again.events, gotBefore: sent, wantBefore: again.before)
            : SessionCompare.music(second.events, again.events, gotBefore: sent, wantBefore: again.before))          // (the two may begin with a controller at different values)
        // 3: A loaded, played and stopped; B loaded over it, and started
        rest(h, holding: second.holding); h.load(a); SessionHost.turn(); h.stop(frames)
        let old = perform(h, to: playA)
        h.stop(frames); h.load(b); SessionHost.turn(); rest(h, holding: old.holding)
        sent = SessionCompare.controllers(h.events[...])
        let third = perform(h, to: to)
        bad("test 3 (over a document that had played)", third.events, want, SessionCompare.diff(third.events, want, gotBefore: sent))
        // 4: B loaded over A while the host runs (`joining`)
        let plain = joining
        rest(h, holding: third.holding); h.load(a); SessionHost.turn(); h.stop(frames)
        var join: Int64 = 0, mark = 0; let start = Int64(h.clock.sample), beat = h.clock.sr * 60 / tempo, kernel = SessionLoadStateTests.kernel(of: h)
        var own: [Int64?] = plain.euclideousLinesResolved.map { $0.riffOnRest == .tie && $0.notesOnResolved ? .max : nil }      // when each lane's riff first struck a note in the loaded session (only a stack under TIE asks)
        let fourth = perform(h, to: to, event: (joinAt, { join = Int64(h.clock.sample) - start; h.load(plain); SessionHost.turn(); mark = h.events.count }), each: {
            guard join > 0, own.contains(.max) else { return }
            for (i, p) in SessionCompare.carriedPitches(kernel).enumerated() where p >= 0 && own[i] == .max { own[i] = Int64(h.clock.sample) - start }
        }), lastWindow = Int64(frames * 3 / 2 + 1)
        let after = SessionCompare.dated(h.events[mark...], from: start), alone = reference(plain, cut: joinAt)
        // the flood limit lets an output start so many notes a beat, and a document that joins inside a beat has the whole allowance for the rest of it: where the limit was met, the two are the same from the first window of the next beat
        if alone.dropped > 0 { join += Int64((((joinAt + 1e-6).rounded(.up) - joinAt) * beat / Double(frames)).rounded(.up)) * Int64(frames) }
        // (…and where it has a table full of long notes from before the load, it refuses some the other has room for: compared up to there)
        let got = SessionCompare.slice(after.filter { $0.sample < alone.full }, from: join), due = SessionCompare.slice(alone.events.filter { $0.sample < alone.full }, from: join, joined: got, gap: lastWindow)
        let lanes = plain.euclideousLinesResolved, steps = lanes.map { $0.rate?.beats ?? 0.5 }      // how long a hit from before the load can still roll on: its lane's step, twice that in a fill at ×½; ANSWER's RHYTHM takes another lane's steps
        // (a plain loop: Xcode 27.3's compiler, Swift 6.4.4, crashes optimising the same thing written as one closure)
        var graces: [Double] = []
        for (l, step) in zip(lanes, steps) {
            let rolls = l.answerRhythmOnResolved ? steps.max()! : step
            let halved = l.fillOn == true && (l.fillSpeed == 0 || l.fill2?.fillSpeed == 0)
            graces.append(rolls * (halved ? 2 : 1))
        }
        let grace = graces.max() ?? 1
        bad("test 4 (loaded at beat \(String(format: "%.3f", joinAt)) of a run)", got, due, SessionCompare.joins(got, due, join: join, grace: grace, samplesPerBeat: beat,
            carried: zip(alone.carried, own).compactMap { p, t in t.map { (p, $0) } }))
        rest(h, holding: fourth.holding); h.release(chords[0].notes); for _ in 0..<max(1, 8192 / frames) { h.stop(frames) }
        let left = SessionCompare.hanging(h.events)
        if !left.isEmpty { out.append("seed \(seed): left sounding \(left.prefix(4))") }
        return out
    }
}

/// What a real host does around a load that the tidy pairs above do not: it renders while the main thread is still busy, resets, allocates again, starts anywhere, hands the chord over late.
struct SessionRough {
    let seed: UInt64, a: PluginState, b: PluginState
    let frames: Int, chordAt: Double, from: Double, event: Int, eventAt: Double, lag: Int, running: Bool
    init(_ seed: UInt64) {
        self.seed = seed
        func own(_ d: PluginState) -> PluginState {      // every lane on, on its own output; without ANSWER (in no build's tabs), which counts its phases from the transport start: a host that resets or allocates in a run is a new start for it
            var s = SessionDocs.allOn(d), l = s.euclideousLinesResolved
            for i in 0..<4 { l[i].riffOutMask = nil; l[i].notesOutMask = nil; l[i].answerRhythmOn = false; l[i].answerPitchOn = false; l[i].answerTradeOn = false }
            s.euclideousLines = l; return SessionHost.saved(s)
        }
        a = own(SessionDocs.random(seed &* 2)); b = own(SessionDocs.random(seed &* 2 &+ 1))
        var g = SessionRNG(seed ^ 0x5EED)
        frames = g.pick([512, 1024, 2048]); chordAt = g.b(0.5) ? 0 : g.d(0.1, 9); from = g.pick([0, 0, -0.01, 4, 33.5]); event = g.i(0...4); eventAt = g.d(0.5, 10); lag = g.i(0...3); running = g.b()
    }
    var what: String { "seed \(seed) \(running ? "RUNNING" : "STOPPED") from \(from), chord at +\(String(format: "%.2f", chordAt)), \(["nothing", "reset()", "allocated again", "loaded again", "chord again"][event]) at +\(String(format: "%.2f", eventAt)), \(lag) windows before main" }
    /// First start against second start of the SAME instance, the same thing done to it both times except the load: which outputs play only after a stop and a start?
    func run() -> String? {
        let h = SessionHost(), chord: [UInt8] = [62, 65, 69], len = 40.0
        if running { SessionHost.turn(); h.stop(frames); h.clock.locate(from); h.clock.playing = true; for _ in 0..<lag { h.render(frames) }; h.load(b); for _ in 0..<lag { h.render(frames) }; SessionHost.turn() }
        else { h.load(b); for _ in 0..<lag { h.stop(frames) }; SessionHost.turn(); h.stop(frames); h.clock.locate(from) }
        /// The note-ons of one run, dated from its start.
        func pass(first: Bool) -> [WireEvent] {
            let mark = h.events.count, start = Int64((Double(h.clock.sample) - (h.clock.beat - from) * 24_000).rounded())
            var todo: [(Double, () -> Void)] = []
            if first { todo.append((from + chordAt, { h.hold(chord) })) }
            if first { todo.append((from + eventAt, { switch self.event {
                case 1: h.au.reset(); h.render(self.frames); h.release(chord); h.hold(chord)
                case 2: h.au.deallocateRenderResources(); h.allocate(); h.render(self.frames); h.release(chord); h.hold(chord)
                case 3: h.load(self.b); SessionHost.turn()
                case 4: h.release(chord); h.hold(chord)
                default: break } })) }
            for (at, f) in todo.sorted(by: { $0.0 < $1.0 }) { h.play(to: max(at, h.clock.beat), frames: frames); f() }
            h.play(to: from + len, frames: frames)
            return SessionCompare.dated(h.events[mark...], from: start).filter(\.isNoteOn)
        }
        let first = pass(first: true)
        h.stop(frames); h.clock.locate(from)
        let second = pass(first: false); h.stop(frames)
        let settled = Int64((max(chordAt, eventAt) + 4) * 24_000)                 // the first run is judged from the moment everything had arrived
        let quiet = SessionPair.silent(first.filter { $0.sample > settled }, second.filter { $0.sample > settled })
        return quiet.isEmpty ? nil : "\(what): SILENT outputs \(quiet) until the next start"
    }
}

final class SessionLoadPairTests: XCTestCase {
    private func sweep(_ normal: Int, _ what: String, _ run: (UInt64) -> [String]) {
        var bad: [String] = []; let t = Date(), seeds = SessionDocs.seeds(normal)
        for s in seeds { autoreleasepool { bad += run(s) } }
        print("INFO \(what): seeds \(seeds.lowerBound)–\(seeds.upperBound - 1), \(bad.count) failures, \(String(format: "%.1f", Date().timeIntervalSince(t))) s")
        for b in bad.prefix(40) { print("INFO bad \(b)") }
        XCTAssertTrue(bad.isEmpty, "\(bad.count) in \(seeds.count):\n" + bad.prefix(12).joined(separator: "\n"))
    }
    func testRandomPairs() { sweep(48, "pairs") { SessionPair($0).failures() } }
    func testRoughHosts() { sweep(24, "rough hosts") { [SessionRough($0).run()].compactMap { $0 } } }
    /// The bug as Paul heard it: the eight of 4,000 rough hosts in which 1.1.0 (18) kept an output silent until the transport was stopped and started. All eight are a lane with FILL lit, and 1.1.0's code
    /// with nothing but the FILL walk changed plays them all (`FillLateHitTests` has the causes one by one).
    func testTheSessionsThatWaitedForASecondStart() {
        for seed: UInt64 in [7160, 10319, 11089, 11541, 11910, 12259, 12397, 12976] { XCTAssertNil(SessionRough(seed).run()) }
    }
}
