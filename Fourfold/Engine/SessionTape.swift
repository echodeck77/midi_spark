//  SessionTape.swift — REEL PHASE 1 (2026-10-25, Docs/reel-redesign-plan.md): the whole-session recorder.
//
//  Today's reel keeps the newest 64 passes in a ring (`ReelDeck`). This keeps EVERYTHING played since the first play: an append-only stream of 8-byte records in chunks, on a session clock of 1/960 beat that
//  only runs while the transport plays. Two sides, kept strictly apart:
//   • the AUDIO THREAD side (`TapeWriter`) only appends into a chunk it already owns; when the chunk is full it hands it back and takes a fresh one from a pool. It never allocates and never locks: the pool is two
//     single-producer/single-consumer rings of pointers (swift-atomics). If the pool is ever empty (the main thread stalled) the event is counted and dropped — it does not wait and does not allocate.
//   • the MAIN THREAD side (`SessionTape`) allocates chunks, keeps the pool topped up, takes sealed chunks back, and answers every question about what was played (events in a time range, the pass index, the tempo map).
//  The two sides share ONE atomic word, `published`: (chunks the writer has finished) << 32 | (events in the chunk it is writing). The reader loads it once and gets a consistent picture — events are numbered by one running
//  index, event i living in chunk i / chunkEvents at offset i % chunkEvents.
//  Foundation + Atomics only, so the unit-test target compiles it.

import Foundation
import Atomics

/// One recorded record, 8 bytes — everything the output sent: channel-voice messages (note on/off, CC, pitch bend) exactly as the `ReelDeck` holds them, on cables 0–4 (0 = ALL, 1–4 = outputs A–D), plus
/// three markers (tempo, pass start, transport segment). `tick` is session time (`SessionTape.ppq` per beat).
/// meta: bits 0-2 type · bits 3-4 lane (0…3) · bit 5 lane known · bit 6 (note-ons) struck early for the bar that starts next.   aux: bits 0-3 MIDI channel · bits 4-7 cable (0…4) — for a segment marker bit 0 = starting,
/// bit 1 (stops) = what is sounding rings on (a jump, not a stop), bit 2 (starts) = the first run of a session.
struct TapeEvent: Equatable {
    var tick: UInt32
    var d1: UInt8
    var d2: UInt8
    var meta: UInt8
    var aux: UInt8

    enum Kind: UInt8 { case note, control, tempo, pass, segment }
    private enum T: UInt8 { case noteOff = 0, noteOn, controlChange, pitchBend, tempo, pass, segment }
    private var type: T { T(rawValue: meta & 0x07) ?? .noteOff }
    var kind: Kind {
        switch type {
        case .noteOff, .noteOn: return .note
        case .controlChange, .pitchBend: return .control
        case .tempo: return .tempo
        case .pass: return .pass
        case .segment: return .segment
        }
    }
    var isNote: Bool { kind == .note }
    var isOn: Bool { type == .noteOn }
    var isPitchBend: Bool { type == .pitchBend }
    /// A controller that stands where it was put until it is moved. (Those from 120 up are channel-mode messages, all notes off and the like: over when they have been sent.)
    var isStanding: Bool { type == .controlChange && d1 < 120 }
    /// 0 = the ALL cable, 1–4 = the outputs A … D (`FourfoldPorts`).
    var cable: Int { Int((aux >> 4) & 0x0F) }
    /// 0…3 for A–D; nil for the ALL cable.
    var output: Int? { cable >= 1 && cable <= FourfoldPorts.outputCount ? cable - 1 : nil }
    var lane: Int? { meta & 0x20 != 0 ? Int((meta >> 3) & 0x03) : nil }
    /// REEL LOOPS §3: FEEL or NUDGE moved this note-on to just before the bar line it is meant for. It belongs to the bar that starts there.
    var isEarly: Bool { meta & 0x40 != 0 }
    var channel: UInt8 { aux & 0x0F }
    var note: UInt8 { d1 }
    var vel: UInt8 { d2 }
    private var payload16: Int { Int(d1) << 8 | Int(d2) }
    /// The three wire bytes of a channel-voice record (a note-off always carries release velocity 0, as the Router sends it).
    var wire: (status: UInt8, d1: UInt8, d2: UInt8) {
        switch type {
        case .noteOff: return (0x80 | channel, d1, 0)
        case .noteOn: return (0x90 | channel, d1, d2)
        case .controlChange: return (0xB0 | channel, d1, d2)
        case .pitchBend: return (0xE0 | channel, d1, d2)
        default: return (0, 0, 0)
        }
    }

    private static func pack(_ t: T, lane: Int?, cable: Int, channel: UInt8) -> (meta: UInt8, aux: UInt8) {
        var m = t.rawValue
        if let l = lane { m |= UInt8(max(0, min(3, l))) << 3 | 0x20 }
        return (m, (channel & 0x0F) | UInt8(max(0, min(FourfoldPorts.outputCount, cable))) << 4)
    }
    /// A raw MIDI message as the Router emitted it. Note-on with velocity 0 is a note-off. Nil for a status the tape does not keep (nothing the engine sends today).
    static func message(tick: UInt32, status: UInt8, d1: UInt8, d2: UInt8, cable: Int, lane: Int?, early: Bool = false) -> TapeEvent? {
        let t: T
        switch status & 0xF0 {
        case 0x80: t = .noteOff
        case 0x90: t = d2 > 0 ? .noteOn : .noteOff
        case 0xB0: t = .controlChange
        case 0xE0: t = .pitchBend
        default: return nil
        }
        let p = pack(t, lane: lane, cable: cable, channel: status & 0x0F)
        return TapeEvent(tick: tick, d1: d1 & 0x7F, d2: t == .noteOff ? 0 : d2 & 0x7F, meta: p.meta | (early && t == .noteOn ? 0x40 : 0), aux: p.aux)
    }
    /// A note-on (`vel` > 0) or note-off. `lane` = the Euclid lane that played it, if known.
    static func note(tick: UInt32, on: Bool, note: UInt8, vel: UInt8, cable: Int, lane: Int?, channel: UInt8) -> TapeEvent {
        message(tick: tick, status: (on ? 0x90 : 0x80) | (channel & 0x0F), d1: note, d2: on ? max(1, vel & 0x7F) : 0, cable: cable, lane: lane)!
    }
    /// A tempo change to `bpm` (stored in hundredths, so 0.01 BPM resolution up to 655 BPM).
    static func tempo(tick: UInt32, bpm: Double) -> TapeEvent {
        let v = UInt16(max(1, min(65_535, (bpm * 100).rounded())))
        return TapeEvent(tick: tick, d1: UInt8(v >> 8), d2: UInt8(v & 0xFF), meta: T.tempo.rawValue, aux: 0)
    }
    var bpm: Double { Double(payload16) / 100 }
    /// A pass starts here (the Kernel's 8-step cycle; its length in ticks is carried so the tape knows what a complete pass is).
    static func pass(tick: UInt32, cycleTicks: Int) -> TapeEvent {
        let v = UInt16(max(1, min(65_535, cycleTicks)))
        return TapeEvent(tick: tick, d1: UInt8(v >> 8), d2: UInt8(v & 0xFF), meta: T.pass.rawValue, aux: 0)
    }
    var cycleTicks: Int { payload16 }
    /// The transport started (`starting` true) or stopped / jumped here. The tape clock does not run while stopped; a start sits on the first bar grid position at or after the stop (REEL LOOPS §2.1).
    /// `shiftBars` (starts only): how many bars later this run lies on the tape than on the host's timeline (§2.5) — a loop grid that starts where the song does needs it. Tapes from before 2026-12-23 read 0.
    /// `ringsOn` (stops only): the beat jumped or the time signature changed and the notes that are sounding go on; after a real stop nothing does, whether or not its note-offs were filed.
    /// `opensSession` (starts only): the first run since the app was opened or the plug-in loaded (§2.7). Tapes from before 2026-12-24 have none: they read as one session.
    static func segment(tick: UInt32, starting: Bool, shiftBars: Int = 0, ringsOn: Bool = false, opensSession: Bool = false) -> TapeEvent {
        let v = UInt16(bitPattern: Int16(clamping: shiftBars))
        return TapeEvent(tick: tick, d1: UInt8(v >> 8), d2: UInt8(v & 0xFF), meta: T.segment.rawValue, aux: (starting ? 1 : 0) | (ringsOn ? 2 : 0) | (opensSession ? 4 : 0))
    }
    var isSegmentStart: Bool { aux & 1 != 0 }
    var ringsOn: Bool { aux & 2 != 0 }
    var opensSession: Bool { aux & 5 == 5 }
    var shiftBars: Int { Int(Int16(bitPattern: UInt16(payload16))) }
}

/// A single-producer / single-consumer ring of chunk pointers. Fixed capacity (a power of two); no allocation after init; one side only ever pushes, the other only ever pops.
final class TapeChunkRing {
    private let capacity: Int, mask: Int
    private let slots: UnsafeMutablePointer<UnsafeMutablePointer<TapeEvent>?>
    private let head = ManagedAtomic<Int>(0)   // next slot to pop (written by the consumer)
    private let tail = ManagedAtomic<Int>(0)   // next slot to push (written by the producer)
    init(capacity: Int) {
        precondition(capacity > 1 && capacity & (capacity - 1) == 0, "a power of two")
        self.capacity = capacity; mask = capacity - 1
        slots = UnsafeMutablePointer<UnsafeMutablePointer<TapeEvent>?>.allocate(capacity: capacity)
        slots.initialize(repeating: nil, count: capacity)
    }
    deinit { slots.deallocate() }
    /// Producer side. False if the ring is full.
    @inline(__always) func push(_ p: UnsafeMutablePointer<TapeEvent>) -> Bool {
        let t = tail.load(ordering: .relaxed), h = head.load(ordering: .acquiring)
        if t - h >= capacity { return false }
        slots[t & mask] = p
        tail.store(t + 1, ordering: .releasing)
        return true
    }
    /// Consumer side. Nil if the ring is empty.
    @inline(__always) func pop() -> UnsafeMutablePointer<TapeEvent>? {
        let h = head.load(ordering: .relaxed), t = tail.load(ordering: .acquiring)
        if h == t { return nil }
        let p = slots[h & mask]
        head.store(h + 1, ordering: .releasing)
        return p
    }
    var count: Int { tail.load(ordering: .acquiring) - head.load(ordering: .acquiring) }
}

/// The audio-thread side of the tape. `append` is the only thing the render thread calls.
final class TapeWriter {
    fileprivate let free: TapeChunkRing      // main → audio: empty chunks
    fileprivate let full: TapeChunkRing      // audio → main: chunks that are full
    fileprivate let chunkEvents: Int
    private var cur: UnsafeMutablePointer<TapeEvent>?
    private var n = 0
    private var gen = 0                      // chunks this writer has finished
    fileprivate let published = ManagedAtomic<UInt64>(0)      // gen << 32 | events written into the current chunk (release/acquire with the reader)
    fileprivate let dropped = ManagedAtomic<Int>(0)

    fileprivate init(free: TapeChunkRing, full: TapeChunkRing, chunkEvents: Int) { self.free = free; self.full = full; self.chunkEvents = chunkEvents }
    fileprivate func adopt(_ first: UnsafeMutablePointer<TapeEvent>) { cur = first; n = 0; gen = 0; published.store(0, ordering: .releasing) }

    /// Append one record. Never allocates, never waits: with no chunk to write into the record is counted as dropped.
    @inline(__always) func append(_ e: TapeEvent) {
        if cur == nil {
            guard let c = free.pop() else { dropped.wrappingIncrement(ordering: .relaxed); return }
            cur = c; n = 0
        }
        cur![n] = e
        n += 1
        if n == chunkEvents {                          // full: hand it back (one atomic word says "gen+1 chunks done, none started"), and try for a fresh one right away
            _ = full.push(cur!)
            gen += 1; n = 0; cur = free.pop()
        }
        published.store(UInt64(gen) << 32 | UInt64(n), ordering: .releasing)
    }
    var droppedEvents: Int { dropped.load(ordering: .relaxed) }
}

/// One finished run of records the tape keeps: a chunk the writer filled, or a block restored from the file. `base` is nil once it has been evicted to the store and must be read back to be looked at.
struct TapeChunk {
    var first: Int            // index (in the tape's one running numbering) of its first record
    var count: Int
    var minTick: UInt32
    var maxTick: UInt32
    var base: UnsafeMutablePointer<TapeEvent>?
    var block: Int?           // its block in the store, once written
}

/// One pass the tape knows about: where it starts, how long a complete one is, and whether it ran its whole length uninterrupted.
struct TapePass: Equatable {
    var number: Int            // 0-based, in the order the passes started
    var startTick: Int
    var cycleTicks: Int
    var endTick: Int?          // where the next pass started (nil while this one is still being played)
    var complete: Bool         // it ran its whole length without the transport stopping or jumping
}

/// The main-thread side: owns the memory, keeps the writer supplied, and answers questions about what was played. Not thread-safe by itself — call it from the main thread (or one test thread).
///
/// Records are numbered by ONE running index: first any restored from the store (`writerBase` of them), then what the writer has produced since. A finished chunk is a `TapeChunk` in `segs`; the chunks the writer still holds
/// (`inFlight`) follow. With a store attached every finished chunk is also written to it, and only the newest `residentChunks` stay in memory — older ones are read back through a small cache when a query needs them.
final class SessionTape {
    static let ppq = 960
    // `var` only so the soak can shrink them (FourfoldApp.init, `--soak`) and force eviction and read-back within a few minutes; nothing else changes them.
    static var defaultChunkEvents = 8192          // 64 KiB
    static var defaultPoolSize = 8
    static var defaultResidentChunks = 128        // 8 MiB of finished chunks kept in memory once a store is attached
    static let tailFlushSeconds = 10.0

    let writer: TapeWriter
    let chunkEvents: Int
    /// REEL PAGE §1.3: which tape this is. A place on it means nothing on another. The app's lives in its file, so it is the same after a relaunch; a plug-in's goes with the plug-in.
    private(set) var id = UInt32.random(in: 1 ... .max)
    var residentChunks = SessionTape.defaultResidentChunks
    private let poolSize: Int
    private let free: TapeChunkRing, full: TapeChunkRing
    private var inFlight: [UnsafeMutablePointer<TapeEvent>] = []   // chunks the writer holds or will hold, oldest first: finished-but-not-drained, then the one being written, then the pool
    private var segs: [TapeChunk] = []                              // finished chunks and restored blocks, in order
    private var sealedTotal = 0                                     // records in `segs` = the index of the first record in `inFlight`
    private var writerBase = 0                                      // records restored from the store: the writer's own numbering starts after them
    private var restoredSegs = 0
    private var unsaved = 0                                         // with a store: the first of `segs` it may not have yet
    private var allocated: [UnsafeMutablePointer<TapeEvent>] = []   // every chunk buffer ever allocated, for deinit
    private var spare: [UnsafeMutablePointer<TapeEvent>] = []       // evicted buffers, reused for the next chunk
    private var store: TapeStore?
    private var cache: [(seg: Int, used: Int, ptr: UnsafeMutablePointer<TapeEvent>)] = []   // chunks read back from the store, least recently used replaced
    private var cacheClock = 0
    private static let cacheSlots = 8
    private var lastTailFlush = Date.distantPast
    private var lastTailCount = -1
    private var indexed = 0                                         // records [0, indexed) are in the marker index below
    private var passMarkers: [(tick: Int, cycle: Int)] = []
    private var segmentTicks: [Int] = []                            // ascending: the clock never runs backwards
    private var runIsOpen = false                                   // the newest segment marker is a start
    private(set) var runs: [(tick: Int, shiftBars: Int)] = []       // REEL LOOPS §2.5: every run of the transport, where it starts on the tape and how many bars later than on the host's timeline
    private var sittings: [(start: Int, note: Int?)] = []           // §2.7: where each sitting's first run starts, ascending, and the first note in it: the tick of the bar it is meant for, or later. (A tape without marks is one, from tick 0)
    /// REEL LOOPS §6: note-ons per beat for each output A…D and each lane that sent them (`activityLanes` lists an output: lanes 1…4, then those the tape names no lane for) — what the session strip draws. Counted as records arrive,
    /// so a poll never re-reads the session. A silent tail is not padded: a list ends at its last note.
    private(set) var activity = [[UInt16]](repeating: [], count: FourfoldPorts.outputCount * SessionTape.activityLanes)
    static let activityLanes = 5
    private static let maxActivityBeats = 1 << 21                   // ≈ 290 h at 120 BPM: a bound for a damaged tick, not a limit anyone meets
    /// REEL LOOPS §3: what every controller stood at when a stretch of `stretchTicks` ended, by cable, channel and number, for the stretches in which that changed. The engine sends one only when it changes, so a loop deep in the session
    /// may hold none of a filter that has stood at 100 since bar 1. Coarse, because it lies outside the 8 MiB the chunks are held to and a release build fills it too: the stretch a loop is read from is read again (`stood`). nil: this
    /// sitting has not said, whatever an earlier one sent.
    private(set) var controllers: [Int: [(stretch: Int32, value: UInt8?)]] = [:]
    static let stretchTicks = 128 * ppq
    private var finals: [TapePass] = []                             // passes whose end is known (the next pass has started), final the moment they are made
    var reelSignatureCache: [UInt64] = []                       // the browser's REMOVE DUPLICATES hash per filed pass (ReelTapeAdapter.swift); a whole pass never changes, so each is computed once
    private(set) var filed: [TapePass] = []                         // the whole ones among them, in order: what the reel browser lists as passes 1, 2, 3 …
    private(set) var tempoChanges: [(tick: Int, bpm: Double)] = []
    private var lastTick = 0

    init(chunkEvents: Int = SessionTape.defaultChunkEvents, poolSize: Int = SessionTape.defaultPoolSize) {
        precondition(chunkEvents >= 2 && poolSize >= 1)
        self.chunkEvents = chunkEvents; self.poolSize = poolSize
        var cap = 2; while cap < poolSize + 4 { cap *= 2 }
        free = TapeChunkRing(capacity: cap); full = TapeChunkRing(capacity: cap)
        writer = TapeWriter(free: free, full: full, chunkEvents: chunkEvents)
        let first = newChunk()
        inFlight.append(first); writer.adopt(first)
        topUp()
    }
    deinit {
        flushTail(force: true)
        allocated.forEach { $0.deallocate() }
        cache.forEach { $0.ptr.deallocate() }
    }

    private func newChunk() -> UnsafeMutablePointer<TapeEvent> {
        if let p = spare.popLast() { return p }
        let p = UnsafeMutablePointer<TapeEvent>.allocate(capacity: chunkEvents)
        p.initialize(repeating: TapeEvent(tick: 0, d1: 0, d2: 0, meta: 0, aux: 0), count: chunkEvents)
        allocated.append(p)
        return p
    }
    private func topUp() {
        while free.count < poolSize {
            let c = newChunk()
            guard free.push(c) else { spare.append(c); break }
            inFlight.append(c)
        }
    }

    // MARK: the store

    /// Attach the file. Call before anything is recorded (the standalone app does, before its engine starts): what the file holds is restored and the tape picks up after it — the caller then moves the recorder's clock to
    /// `endTick()` (`TapeRecorder.setOrigin`). If records have already been made, the file's old content is discarded (the live session wins) and what is already finished is written to it. Returns the number of records restored.
    @discardableResult
    func attach(store s: TapeStore) -> Int {
        guard store == nil, s.chunkEvents == chunkEvents else { return 0 }
        let pristine = published().total == 0 && segs.isEmpty
        var restored = 0
        if pristine {
            s.load { blockIndex, b, p in
                segs.append(TapeChunk(first: sealedTotal, count: b.count, minTick: b.minTick, maxTick: b.maxTick, base: nil, block: blockIndex))
                sealedTotal += b.count; restored += b.count
                for j in 0..<b.count { note(p[j]) }
            }
            restoredSegs = segs.count; writerBase = sealedTotal; indexed = sealedTotal
            if s.id != 0 { id = s.id }
        } else { s.reset(id: id) }
        store = s.isUsable ? s : nil
        saveChunks()
        evictIfNeeded()
        return restored
    }
    var hasStore: Bool { store != nil }
    var storeErrors: Int { store?.ioErrors ?? 0 }
    /// Write everything not yet on disk — the chunk still being filled included. Call when the app is about to go to the background.
    func flushNow() { store?.tryAgain(); drain(); flushTail(force: true) }

    /// Write the finished chunks the file has not got, oldest first: it holds them in the tape's order. One that cannot be written (a full disk) stays in memory, and so does all that comes after it, until the store takes it.
    private func saveChunks() {
        guard let store else { return }
        while unsaved < segs.count {
            if segs[unsaved].block == nil {
                guard let base = segs[unsaved].base, let block = store.appendBlock(from: base, count: segs[unsaved].count, minTick: segs[unsaved].minTick, maxTick: segs[unsaved].maxTick) else { return }
                segs[unsaved].block = block; lastTailCount = -1
            }
            unsaved += 1
        }
    }
    private func evictIfNeeded() {
        guard store != nil else { return }
        var resident = 0
        for s in segs where s.base != nil { resident += 1 }
        var i = 0
        while resident > residentChunks, i < segs.count {
            if let b = segs[i].base, segs[i].block != nil { segs[i].base = nil; spare.append(b); resident -= 1 }
            i += 1
        }
    }
    private func flushTail(force: Bool = false) {
        guard let store else { return }
        let now = Date()
        if !force, now.timeIntervalSince(lastTailFlush) < SessionTape.tailFlushSeconds { return }
        guard unsaved == segs.count else { return }                    // never past a chunk the file has not got: a tape read back from it would have a hole in it
        let (total, gen) = published()
        let n = total - writerBase - gen * chunkEvents
        let k = gen - (segs.count - restoredSegs)
        guard n > 0, k >= 0, k < inFlight.count else { lastTailFlush = now; return }
        if n == lastTailCount { lastTailFlush = now; return }
        let p = inFlight[k]
        var lo = UInt32.max, hi: UInt32 = 0
        for i in 0..<n { let t = p[i].tick; if t < lo { lo = t }; if t > hi { hi = t } }
        lastTailFlush = now
        if store.writeTail(from: p, count: n, minTick: lo, maxTick: hi) { lastTailCount = n }       // (else it is written again, though nothing has been added to it)
    }

    /// Main thread: take back the chunks the writer filled, refill the pool, and index what arrived. Call this from the UI's poll (a few times a second); every reading call also does it.
    func drain() {
        while let p = full.pop() {
            guard let first = inFlight.first, first == p else { assertionFailure("chunks come back in the order they were handed out"); continue }
            inFlight.removeFirst()
            var lo = UInt32.max, hi: UInt32 = 0
            for i in 0..<chunkEvents { let t = p[i].tick; if t < lo { lo = t }; if t > hi { hi = t } }
            segs.append(TapeChunk(first: sealedTotal, count: chunkEvents, minTick: lo, maxTick: hi, base: p, block: nil)); sealedTotal += chunkEvents
        }
        saveChunks()
        evictIfNeeded()
        topUp()
        index()
        flushTail()
    }

    /// One consistent snapshot of how much the writer has published: (total records in the tape's numbering, chunks the writer has finished).
    private func published() -> (total: Int, finished: Int) {
        let p = writer.published.load(ordering: .acquiring)
        let gen = Int(p >> 32), n = Int(p & 0xFFFF_FFFF)
        return (writerBase + gen * chunkEvents + n, gen)
    }

    /// The records of finished chunk `i`, reading them back from the store if they were evicted.
    private func records(of i: Int) -> UnsafePointer<TapeEvent>? {
        if let b = segs[i].base { return UnsafePointer(b) }
        guard let store, let blk = segs[i].block else { return nil }
        cacheClock += 1
        if let hit = cache.firstIndex(where: { $0.seg == i }) { cache[hit].used = cacheClock; return UnsafePointer(cache[hit].ptr) }
        let slot: Int
        if cache.count < SessionTape.cacheSlots {
            cache.append((i, cacheClock, UnsafeMutablePointer<TapeEvent>.allocate(capacity: chunkEvents))); slot = cache.count - 1
        } else { slot = cache.indices.min { cache[$0].used < cache[$1].used }! }
        guard store.read(block: blk, into: cache[slot].ptr) else { cache[slot].seg = -1; return nil }
        cache[slot].seg = i; cache[slot].used = cacheClock
        return UnsafePointer(cache[slot].ptr)
    }
    /// The finished chunk holding record `index` (binary search on `first`).
    private func segIndex(containing index: Int) -> Int {
        var lo = 0, hi = segs.count
        while lo < hi { let mid = (lo + hi) / 2; if segs[mid].first <= index { lo = mid + 1 } else { hi = mid } }
        return lo - 1
    }
    /// Visit records [start, end) in the order they were appended.
    private func forEachEvent(from start: Int, to end: Int, _ body: (TapeEvent) -> Void) {
        var i = start
        while i < end, i < sealedTotal {
            let s = segIndex(containing: i)
            guard s >= 0, let p = records(of: s) else { return }
            let o = i - segs[s].first, stop = min(end, segs[s].first + segs[s].count)
            for j in 0..<(stop - i) { body(p[o + j]) }
            i = stop
        }
        while i < end {
            let k = (i - sealedTotal) / chunkEvents, o = (i - sealedTotal) % chunkEvents
            guard k < inFlight.count else { return }
            let stop = min(end, sealedTotal + (k + 1) * chunkEvents)
            for j in 0..<(stop - i) { body(inFlight[k][o + j]) }
            i = stop
        }
    }

    private func note(_ e: TapeEvent) {
        switch e.kind {
        case .pass:
            if let m = passMarkers.last { finalize(m, end: Int(e.tick)) }
            passMarkers.append((Int(e.tick), e.cycleTicks))
        case .segment:
            if e.isSegmentStart, runIsOpen { segmentTicks.append(lastTick) }        // the last run has no stop: the app was killed while playing. It was cut off at its last record, not where this one begins
            segmentTicks.append(Int(e.tick)); runIsOpen = e.isSegmentStart
            if e.isSegmentStart { runs.append((Int(e.tick), e.shiftBars)) }
            if e.opensSession { sittings.append((Int(e.tick), nil)); for key in controllers.keys { stands(key, at: nil, tick: Int(e.tick)) } }
        case .tempo: tempoChanges.append((Int(e.tick), e.bpm))
        case .note:
            if e.isOn, let o = e.output {
                let beat = Int(e.tick) / SessionTape.ppq, i = o * SessionTape.activityLanes + (e.lane ?? SessionTape.activityLanes - 1)
                if beat >= activity[i].count, beat < SessionTape.maxActivityBeats { activity[i].append(contentsOf: repeatElement(0, count: beat + 1 - activity[i].count)) }
                if beat < activity[i].count, activity[i][beat] < .max { activity[i][beat] += 1 }
                if sittings.isEmpty { sittings.append((0, nil)) }
                if sittings[sittings.count - 1].note == nil { sittings[sittings.count - 1].note = Int(e.tick) + (e.isEarly ? ReelLoopRules.earlyTicks : 0) }
            }
        case .control:
            if e.isStanding { stands((e.cable << 4 | Int(e.channel)) << 7 | Int(e.d1), at: e.d2, tick: Int(e.tick)) }
        }
        lastTick = max(lastTick, Int(e.tick))
    }
    private func stands(_ key: Int, at value: UInt8?, tick: Int) {
        let stretch = Int32(clamping: tick / SessionTape.stretchTicks)
        guard let last = controllers[key]?.last else { controllers[key] = [(stretch, value)]; return }
        if last.stretch >= stretch { controllers[key]![controllers[key]!.count - 1].value = value } else if last.value != value { controllers[key]!.append((stretch, value)) }
    }
    /// What every controller this sitting has sent stood at when stretch `n` began.
    func stood(atStretch n: Int) -> [Int: UInt8] {
        var out: [Int: UInt8] = [:]
        for (key, changes) in controllers {
            var a = 0, b = changes.count
            while a < b { let mid = (a + b) / 2; if Int(changes[mid].stretch) < n { a = mid + 1 } else { b = mid } }
            if a > 0, let v = changes[a - 1].value { out[key] = v }
        }
        return out
    }
    private func index() {
        let total = published().total
        guard total > indexed else { return }
        forEachEvent(from: indexed, to: total) { note($0) }
        indexed = total
    }

    // MARK: reading

    var eventCount: Int { published().total }
    var droppedEvents: Int { writer.droppedEvents }
    /// Memory the tape holds: every chunk buffer (finished, being written, pooled, spare) and the read-back cache.
    var residentBytes: Int { (allocated.count + cache.count) * chunkEvents * MemoryLayout<TapeEvent>.stride }
    /// Finished chunks and restored blocks (not the ones the writer still holds).
    var sealedCount: Int { segs.count }
    /// How many of them are out of memory, on disk only.
    var evictedCount: Int { segs.reduce(0) { $0 + ($1.base == nil ? 1 : 0) } }
    /// Where the tape ends, in ticks (the latest record seen so far).
    func endTick() -> Int { drain(); return lastTick }

    /// §2.7: the session that `tick` lies in (`.max`: the newest with a note in it), in whole bars of `bar` ticks. No bars: nothing has been played.
    func session(holding tick: Int, bar: Int) -> ReelSession {
        drain()
        var lo = 0, hi = sittings.count                               // the first that starts after `tick`. A session is the whole of the bar its first run starts in
        while lo < hi { let mid = (lo + hi) / 2; if sittings[mid].start / bar * bar <= tick { lo = mid + 1 } else { hi = mid } }
        if tick == .max { while lo > 1, sittings[lo - 1].note == nil { lo -= 1 } }                  // (the transport has run since, and nothing sounded: the last one played is still the one to show)
        let first = (lo > 0 ? sittings[lo - 1].start : 0) / bar, over = lo < sittings.count, last = over ? sittings[lo].start / bar : (lastTick + bar - 1) / bar
        guard lo > 0, let note = sittings[lo - 1].note else { return ReelSession(firstBar: first, over: over) }
        let end = over ? last : max(last, note / bar + 1)             // (a bar is begun by a note on its line, though nothing has been filed after it yet)
        return ReelSession(firstBar: first, bars: max(0, end - first), lead: max(0, min(note / bar, end - 1) - first), over: over)
    }
    /// …and where that one is over because the next begins; `.max`: none has begun since. A loop that hangs over the end of its session has nothing there.
    func sessionEnd(holding tick: Int, bar: Int) -> Int { drain(); return sittings.first { $0.start / bar * bar > tick }?.start ?? .max }
    /// Has another session begun at `end` or after it?
    func isOver(at end: Int) -> Bool { sittings.last?.start ?? -1 >= end }

    /// The records with `lo <= tick < hi`, of the given kinds, in time order (records with the same tick keep the order they were appended in).
    func events(from lo: Int, to hi: Int, kinds: Set<TapeEvent.Kind> = [.note]) -> [TapeEvent] {
        drain()
        let total = published().total
        var out: [(e: TapeEvent, seq: Int)] = []
        for (si, s) in segs.enumerated() where Int(s.maxTick) >= lo && Int(s.minTick) < hi {     // a finished chunk whose ticks cannot reach the range is not even read
            guard let p = records(of: si) else { continue }
            for j in 0..<s.count { let e = p[j], t = Int(e.tick); if t >= lo && t < hi && kinds.contains(e.kind) { out.append((e, s.first + j)) } }
        }
        var g = sealedTotal
        while g < total {
            let k = (g - sealedTotal) / chunkEvents
            guard k < inFlight.count else { break }
            let stop = min(total, sealedTotal + (k + 1) * chunkEvents)
            for j in 0..<(stop - g) { let e = inFlight[k][(g - sealedTotal) % chunkEvents + j], t = Int(e.tick); if t >= lo && t < hi && kinds.contains(e.kind) { out.append((e, g + j)) } }
            g = stop
        }
        out.sort { $0.e.tick != $1.e.tick ? $0.e.tick < $1.e.tick : $0.seq < $1.seq }
        return out.map { $0.e }
    }

    /// A pass is WHOLE if it ran its full length and no stop or jump fell inside it (one at its very end, on the next pass's own tick, does not count).
    private func finalize(_ m: (tick: Int, cycle: Int), end: Int) {
        var complete = abs((end - m.tick) - m.cycle) <= 1
        if complete {
            var lo = 0, hi = segmentTicks.count                       // first segment marker after the pass start
            while lo < hi { let mid = (lo + hi) / 2; if segmentTicks[mid] > m.tick { hi = mid } else { lo = mid + 1 } }
            complete = !(lo < segmentTicks.count && segmentTicks[lo] < end)
        }
        let p = TapePass(number: finals.count, startTick: m.tick, cycleTicks: m.cycle, endTick: end, complete: complete)
        finals.append(p)
        if complete { filed.append(p) }
    }

    /// Where each minute between two ticks begins, in beats from the first (the reel's strip).
    func minutes(from: Int, to: Int) -> [Double] { drain(); return reelMinutes(tempos: tempoChanges, from: from, to: to) }

    /// The tempo in force at `tick`. Before the first one filed (a run that began part way through a bar leaves the head of that bar silent) it is that first one; an empty tape says 120.
    func bpm(at tick: Int) -> Double {
        drain()
        var lo = 0, hi = tempoChanges.count                           // the last change at or before `tick`
        while lo < hi { let mid = (lo + hi) / 2; if tempoChanges[mid].tick <= tick { lo = mid + 1 } else { hi = mid } }
        return lo == 0 ? tempoChanges.first?.bpm ?? 120.0 : tempoChanges[lo - 1].bpm
    }

    /// The passes in the order they started, each with its length and whether it ran uninterrupted. The newest (still being played) has no end yet and is never complete.
    func passes() -> [TapePass] {
        drain()
        var out = finals
        if passMarkers.count > finals.count, let m = passMarkers.last {
            out.append(TapePass(number: finals.count, startTick: m.tick, cycleTicks: m.cycle, endTick: nil, complete: false))
        }
        return out
    }
    /// The whole passes (see `filed`), after bringing the tape up to date.
    func filedPasses() -> [TapePass] { drain(); return filed }
}

/// How much of the live engine the host hears in a render window. ONE rule, set by the loop player: `ReelWire` sends by it and `TapeRecorder` records by it, so the tape holds what the live engine was heard to play and nothing else.
struct ReelHearing: Equatable {
    var before = Int64.max                       // `.max` — all of it; `.min` — none; a sample inside the window — up to the moment a loop takes over
    var untilBeat = Double.infinity              // that moment, in host beats: a strike MEANT for it or later belongs to what the loop replaces, even if rounding or a NUDGE sends it a little before
    var any: Bool { before != .min }
    @inline(__always) func hears(_ sample: Int64, onset: Double) -> Bool { sample < before && !(onset >= untilBeat - 1e-6) }      // (NaN, "not said", compares false)
}

/// The render-thread side of the session clock: turns what the Kernel knows each window (is the transport playing, where is the beat, what tempo, how long is a pass) into the tape's markers, and turns each emitted message
/// into a `TapeEvent` at the right session tick. Foundation-only and allocation-free after init, so the unit tests drive it exactly as the Kernel does: `follow`, then `beginWindow`, then the messages, then `endWindow`.
///
/// THE SESSION CLOCK. Ticks (960 per beat) run only while the host transport plays and the live engine is heard. A SEGMENT (a RUN) is one uninterrupted run of both: it opens when playing begins (or a loop hands back) and closes when
/// the transport stops, the beat jumps (a loop point, a locate), the time signature changes, or a loop takes the output. REEL LOOPS §2.1: a run lies on the tape at its host position plus a WHOLE NUMBER OF BARS — the fewest that do not
/// go back over what is recorded — so a bar line on the host is a bar line on the tape, always a multiple of the bar from tick 0. A stop in mid-bar leaves the rest of that bar silent; no segment overlaps another. Resuming where the
/// host stopped keeps the shift, so no gap. Within a run a beat maps to a tick by `shiftTicks + beat × 960`.
final class TapeRecorder {
    let writer: TapeWriter
    private(set) var isOpen = false              // a segment is running
    private var baseTick = 0                     // nothing in this run is filed before here: where the last one ended
    private var shiftTicks = 0                   // §2.1: tape tick − host tick, a whole number of bars
    private var barTicks = 0                     // the bar that shift is counted in (0: no run yet)
    private var startBeat = 0.0
    private var lastTick = 0                     // the tick the last window ended at (where a segment closes)
    private var lastPass = Int.min
    private var lastTempoCenti = -1
    private var lastTempoTick = 0
    private var winBase = 0.0, winBps = 0.0, winStart: Int64 = 0
    private var stopWindow = false               // the one window after a stop: the Router's flush note-offs land here
    private var stopTick = 0
    private(set) var recordedEvents = 0
    // The host's transport, followed whether or not anything is being recorded.
    private var wasPlaying = false
    private var endBeat = 0.0                    // where the beat should be at the start of the next window
    private var endBar = 0                       // the bar of the last window that played, in ticks
    // What is recorded of the live engine (§2.6), and whose session this is (§2.7).
    private var hearing = ReelHearing()
    private var paused = false                   // a loop has had the output since the last run
    private var opensSession = true              // the next run is the first one of this sitting
    /// This window opened the first run after a loop: file what the live engine has standing (`stand`), which nothing on the tape says any more.
    private(set) var resumed = false
    // The lane that played each sounding note, so its note-off (which the Router sends without a tag) carries the same lane: [cable 0…4][channel][note].
    private let laneOfNote: UnsafeMutablePointer<Int8>
    // …and where that note was struck: its stamp, and the tick it was filed at (`.max`: it was not). The Router can send an earlier strike of the same key, and the end of that, after it (`ReelWire.isLatest`).
    private let struckAt: UnsafeMutablePointer<Int64>, struckTick: UnsafeMutablePointer<Int>
    /// How far the tape is recorded, in ticks. Read by the page: a held chord files nothing while it rings, so the last record can be bars behind.
    let head = ManagedAtomic<Int>(0)
    static let jumpToleranceBeats = 0.05         // a beat further than this (plus one window) from where the last window ended is a jump, not a continuation
    static let minTempoGapTicks = 60             // a tempo ramp files at most one marker per 1/16 beat
    static let slackTicks = 120                  // §2.3: a host that resumes (or starts) up to 1/8 beat early is squeezed onto its place, not pushed on by a whole bar
    /// What the transport did since the last window. `resumed`: after a stop, where the host stopped. `started`: for the first time, or after a stop from somewhere else. `jumped`: the beat moved while playing.
    enum RunStart: Equatable { case none, resumed, started, jumped }

    init(writer: TapeWriter) {
        self.writer = writer
        laneOfNote = UnsafeMutablePointer<Int8>.allocate(capacity: FourfoldPorts.cableCount * 16 * 128)
        laneOfNote.initialize(repeating: -1, count: FourfoldPorts.cableCount * 16 * 128)
        struckAt = UnsafeMutablePointer<Int64>.allocate(capacity: FourfoldPorts.cableCount * 16 * 128); struckAt.initialize(repeating: .min, count: FourfoldPorts.cableCount * 16 * 128)
        struckTick = UnsafeMutablePointer<Int>.allocate(capacity: FourfoldPorts.cableCount * 16 * 128); struckTick.initialize(repeating: .max, count: FourfoldPorts.cableCount * 16 * 128)
    }
    deinit { laneOfNote.deallocate(); struckAt.deallocate(); struckTick.deallocate() }

    /// Start the session clock at `tick` instead of 0 — after a session was restored from disk, so the new run follows the old one. Only before the first window.
    func setOrigin(tick: Int) { if !isOpen { lastTick = max(0, tick) } }

    private func ticks(_ beats: Double) -> Int { Int((beats * Double(SessionTape.ppq)).rounded()) }
    private func tick(forBeat b: Double) -> Int { max(baseTick, shiftTicks + ticks(b)) }

    /// First thing in a window: what the host's transport did. The one answer for the recorder and the loop player.
    func follow(playing: Bool, beatPos: Double, windowBeats: Double, barBeats: Double) -> RunStart {
        guard playing else { wasPlaying = false; return .none }
        let bar = max(1, ticks(barBeats)), off = abs(beatPos - endBeat)
        let run: RunStart = wasPlaying ? (off > TapeRecorder.jumpToleranceBeats + windowBeats ? .jumped : .none) : endBar == bar && ticks(off) <= TapeRecorder.slackTicks ? .resumed : .started
        wasPlaying = true; endBar = bar; endBeat = beatPos + windowBeats
        return run
    }

    /// §2.1: where a run that begins at host `beat` lies on the tape. `overlap`: how many ticks it may go back over (they are filed where the last run ended): a host's own rounding, or the part of a window that ran past its loop point,
    /// must not push the next run on by a whole bar.
    private func placeRun(atBeat beat: Double, bar: Int, overlap: Int) {
        let host = ticks(beat)
        if barTicks == bar, abs(shiftTicks + host - lastTick) <= TapeRecorder.slackTicks { return }             // the host is where the tape is: the shift stands
        let intoBar = ((host % bar) + bar) % bar
        let from = bar - intoBar <= TapeRecorder.slackTicks ? host + bar - intoBar : host                       // begun a hair before a bar line: it begins ON it, not a bar later
        let need = lastTick - from - overlap
        shiftTicks = need > 0 ? (need + bar - 1) / bar * bar : need / bar * bar                                // the fewest whole bars that reach what is recorded (rounded up, for a negative one too)
        barTicks = bar
    }

    private func closeRun(at tick: Int, ringsOn: Bool = false) {
        writer.append(.segment(tick: UInt32(clamping: tick), starting: false, ringsOn: ringsOn))
        isOpen = false; lastPass = Int.min
    }

    /// Once per render window, after `follow` and before the Router runs. `windowBeats` is the window's length in beats; `cycleBeats` the pass length (8 steps); `barBeats` the host's bar; `hearing`: how much of the live engine is heard.
    func beginWindow(_ run: RunStart, playing: Bool, beatPos: Double, windowBeats: Double, tempo: Double, cycleBeats: Double, sampleStart: Int64, beatsPerSample: Double, barBeats: Double = 4, hearing: ReelHearing = ReelHearing()) {
        stopWindow = false; resumed = false; self.hearing = hearing
        guard playing, hearing.any else {                                                                      // stopped, or a loop has the output: the clock stands still
            if isOpen { stopTick = lastTick; stopWindow = !playing; closeRun(at: lastTick) }
            if playing { paused = true }
            return
        }
        let bar = max(1, ticks(barBeats))
        if isOpen, run == .jumped || bar != barTicks { closeRun(at: lastTick, ringsOn: true) }                  // a loop or a locate, or a new time signature, whose bars need their own shift (§2.4)
        if !isOpen {
            if opensSession { lastTick = (lastTick + bar - 1) / bar * bar }                                     // §2.7: a new sitting begins in a bar of its own
            isOpen = true; baseTick = lastTick; startBeat = beatPos
            placeRun(atBeat: beatPos, bar: bar, overlap: run == .jumped ? 4 + Int((windowBeats * Double(SessionTape.ppq)).rounded(.up)) : 4)
            writer.append(.segment(tick: UInt32(clamping: tick(forBeat: beatPos)), starting: true, shiftBars: shiftTicks / bar, opensSession: opensSession))
            opensSession = false; lastTempoCenti = -1
            struckTick.update(repeating: .max, count: FourfoldPorts.cableCount * 16 * 128)                    // (nothing in this run is earlier than what was struck in the last)
            resumed = paused; paused = false
        }
        let now = tick(forBeat: beatPos)
        let centi = Int((tempo * 100).rounded())
        if centi != lastTempoCenti, lastTempoCenti < 0 || now - lastTempoTick >= TapeRecorder.minTempoGapTicks {
            writer.append(.tempo(tick: UInt32(clamping: now), bpm: tempo)); lastTempoCenti = centi; lastTempoTick = now
        }
        if cycleBeats > 0 {
            let pass = Int((beatPos / max(0.0001, cycleBeats)).rounded(.down))
            if pass != lastPass {
                let boundary = max(Double(pass) * cycleBeats, startBeat)       // the first window of a run that starts mid-pass: the pass "starts" where the run does
                writer.append(.pass(tick: UInt32(clamping: tick(forBeat: boundary)), cycleTicks: ticks(cycleBeats)))
                lastPass = pass
            }
        }
        winBase = beatPos; winBps = beatsPerSample; winStart = sampleStart
        lastTick = tick(forBeat: beatPos + windowBeats)
        if hearing.before == .max { head.store(lastTick, ordering: .relaxed) }                                 // (a loop takes over in this window: `endWindow` says where. The page must never see the tape get shorter)
    }
    /// Last thing in a window: a loop took over part way through it, so the run ends there (§2.6) — on the bar line.
    func endWindow() {
        guard isOpen, hearing.before != .max, hearing.untilBeat.isFinite else { return }
        lastTick = tick(forBeat: hearing.untilBeat)
        closeRun(at: lastTick); paused = true
        head.store(lastTick, ordering: .relaxed)
    }

    /// The engine was reset while playing: it lost its notes without ending them on the tape. End the run here (which ends them) — the next window opens a new one in the same place.
    func endRun() {
        guard isOpen else { return }
        closeRun(at: lastTick); stopWindow = false
    }

    /// File one emitted message, if it is heard. `lane` is the tag the Router set before a note-on (−1 = none); a note-off takes the lane its note-on had. `onset`: the host beat a note-on is meant for, if the Router said.
    @inline(__always) func record(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8, lane: Int, onset: Double = .nan) {
        var laneTag = -1, key = -1, latest = true
        let status = b0 & 0xF0, strike = status == 0x90 && b2 > 0
        if status == 0x80 || status == 0x90 {                                                // (kept up while nothing is recorded: a note struck then may be ended, or stood, once something is)
            key = (Int(min(cable, UInt8(FourfoldPorts.outputCount))) * 16 + Int(b0 & 0x0F)) * 128 + Int(b1 & 0x7F)
            latest = sampleTime == renderSampleImmediate || !stampedBefore(sampleTime, struckAt[key])
            if strike { laneTag = lane; if latest { laneOfNote[key] = Int8(truncatingIfNeeded: lane); struckAt[key] = max(sampleTime, winStart); struckTick[key] = .max } } else { laneTag = Int(laneOfNote[key]) }
        }
        guard isOpen && hearing.hears(sampleTime, onset: onset) || stopWindow && !(status == 0x90 && b2 > 0) else { return }        // the window after a stop is for the note-offs: a note the free-running engine strikes there is not part of the run
        var t: Int
        if isOpen {
            let off = sampleTime > winStart ? sampleTime - winStart : 0               // an "immediate" flush (a hugely negative time) lands at the window's start
            t = tick(forBeat: winBase + Double(off) * winBps)
        } else { t = stopTick }
        if key >= 0, !latest, struckTick[key] != .max {                                      // an earlier strike of a key, or the end of one, sent after a later strike: before that on the tape too. On its very tick it would be taken for that one, or for its end
            if strike { if t >= struckTick[key] { return } } else { t = min(t, struckTick[key] - 1) }
            if t < baseTick { return }
        }
        if strike, latest { struckTick[key] = t }
        var early = false
        if onset > winBase, barTicks > 0 {                                                  // (NaN compares false)
            let meant = tick(forBeat: onset)
            early = meant > t && meant - t < SessionTape.ppq / 2 && meant / barTicks > t / barTicks
        }
        guard let e = TapeEvent.message(tick: UInt32(clamping: t), status: b0, d1: b1, d2: b2, cable: Int(cable), lane: laneTag >= 0 ? laneTag : nil, early: early) else { return }
        writer.append(e)
        recordedEvents &+= 1
    }
    /// File something the live engine has standing — a key it holds, a controller's value — at the start of this window (`resumed`).
    func stand(cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
        let idx = (Int(min(cable, UInt8(FourfoldPorts.outputCount))) * 16 + Int(b0 & 0x0F)) * 128 + Int(b1 & 0x7F)
        record(sampleTime: renderSampleImmediate, cable: cable, b0, b1, b2, lane: b0 & 0xF0 == 0x90 ? Int(laneOfNote[idx]) : -1)
    }
}
