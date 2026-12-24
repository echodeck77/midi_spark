//  TapeStoreTests.swift — REEL PHASE 1d: the tape's file (Fourfold/Engine/TapeStore.swift), spilling old chunks to it, and a session surviving a relaunch.

import XCTest

final class TapeStoreTests: XCTestCase {
    private var dir: URL!
    override func setUp() {
        dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("TapeStoreTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }
    private func url(_ n: String = "session.tape") -> URL { dir.appendingPathComponent(n) }

    private func block(_ salt: Int, count: Int) -> [TapeEvent] {
        (0..<count).map { TapeEvent.note(tick: UInt32(salt * 1000 + $0), on: $0 % 2 == 0, note: UInt8((salt + $0) % 100 + 10), vel: UInt8($0 % 100 + 20), cable: $0 % 5, lane: $0 % 3 == 0 ? nil : $0 % 4, channel: UInt8($0 % 16)) }
    }
    private func put(_ s: TapeStore, _ evs: [TapeEvent]) -> Int? {
        evs.withUnsafeBufferPointer { s.appendBlock(from: $0.baseAddress!, count: evs.count, minTick: evs.map { $0.tick }.min()!, maxTick: evs.map { $0.tick }.max()!) }
    }
    private func loadAll(_ s: TapeStore) -> [[TapeEvent]] {
        var out: [[TapeEvent]] = []
        s.load { _, b, p in out.append((0..<b.count).map { p[$0] }) }
        return out
    }

    // MARK: the file

    func testBlocksRoundTripThroughTheFile() {
        let a = block(1, count: 16), b = block(2, count: 16), c = block(3, count: 5)
        do {
            let s = TapeStore(url: url(), chunkEvents: 16)!
            _ = loadAll(s)
            XCTAssertEqual(put(s, a), 0); XCTAssertEqual(put(s, b), 1); XCTAssertEqual(put(s, c), 2)
        }
        let s = TapeStore(url: url(), chunkEvents: 16)!
        XCTAssertEqual(loadAll(s), [a, b, c])
        XCTAssertEqual(s.blocks.map { $0.count }, [16, 16, 5])
        XCTAssertEqual(s.blocks[1].minTick, 2000)
        var out = [TapeEvent](repeating: a[0], count: 16)
        XCTAssertTrue(out.withUnsafeMutableBufferPointer { s.read(block: 1, into: $0.baseAddress!) })
        XCTAssertEqual(out, b)
    }
    // Review 2026-10-27 → CARD BACKS: a session.tape written before the nine ports has cables 1-4 meaning "outputs A–D" and one written by the nine ports has cables 1-8 meaning ports; read with another meaning every pass would land on the wrong output. An older magic makes it start over.
    func testATapeWrittenBeforeTheCardBacksIsResetNotMisread() {
        for oldVersion: UInt8 in [0x01, 0x02] {   // 1 = the four outputs before the nine ports, 2 = the nine ports
            let a = block(1, count: 16)
            try? FileManager.default.removeItem(at: url())
            do { let s = TapeStore(url: url(), chunkEvents: 16)!; _ = loadAll(s); _ = put(s, a) }
            let h = try! FileHandle(forUpdating: url()); try! h.seek(toOffset: 7); try! h.write(contentsOf: Data([oldVersion])); try! h.close()
            let s = TapeStore(url: url(), chunkEvents: 16)!
            XCTAssertEqual(loadAll(s), [], "an old-meaning tape (version \(oldVersion)) is discarded")
            XCTAssertEqual(s.blocks.count, 0)
            XCTAssertEqual(put(s, a), 0, "and the store is usable from a clean start")
        }
    }
    func testATornTailIsCutAndTheGoodPartKept() {
        let a = block(1, count: 16), b = block(2, count: 16), c = block(3, count: 16)
        do { let s = TapeStore(url: url(), chunkEvents: 16)!; _ = loadAll(s); _ = put(s, a); _ = put(s, b); _ = put(s, c) }
        let h = try! FileHandle(forUpdating: url()); let len = try! h.seekToEnd(); try! h.truncate(atOffset: len - 10); try! h.close()     // power cut in the middle of writing the third block
        let s = TapeStore(url: url(), chunkEvents: 16)!
        XCTAssertEqual(loadAll(s), [a, b])
        XCTAssertEqual(s.lengthBytes(), s.tailOffset, "the torn bytes are gone")
        XCTAssertEqual(put(s, c), 2, "and writing carries on from the good part")
        let t = TapeStore(url: url(), chunkEvents: 16)!
        XCTAssertEqual(loadAll(t), [a, b, c])
    }
    func testACorruptedBlockEndsTheList() {
        let a = block(1, count: 16), b = block(2, count: 16), c = block(3, count: 16)
        do { let s = TapeStore(url: url(), chunkEvents: 16)!; _ = loadAll(s); _ = put(s, a); _ = put(s, b); _ = put(s, c) }
        let h = try! FileHandle(forUpdating: url())
        try! h.seek(toOffset: TapeStore.fileHeaderBytes + (TapeStore.blockHeaderBytes + 16 * 8) + TapeStore.blockHeaderBytes + 20)        // one byte inside the second block's records
        let was = try! h.read(upToCount: 1)!; try! h.seek(toOffset: TapeStore.fileHeaderBytes + (TapeStore.blockHeaderBytes + 16 * 8) + TapeStore.blockHeaderBytes + 20)
        try! h.write(contentsOf: Data([was[0] ^ 0xFF])); try! h.close()
        let s = TapeStore(url: url(), chunkEvents: 16)!
        XCTAssertEqual(loadAll(s), [a], "everything from the damaged block on is dropped")
    }
    func testAFileThatIsNotATapeOrWasMadeWithAnotherChunkSizeStartsFresh() {
        try! Data("this is not a tape file at all".utf8).write(to: url())
        let s = TapeStore(url: url(), chunkEvents: 16)!
        XCTAssertEqual(loadAll(s), [])
        XCTAssertNotNil(put(s, block(1, count: 16)))
        XCTAssertEqual(loadAll(TapeStore(url: url(), chunkEvents: 16)!).count, 1)
        XCTAssertEqual(loadAll(TapeStore(url: url(), chunkEvents: 32)!), [], "a different chunk size cannot be read, so it starts over")
    }
    func testTheTailIsRewrittenInPlaceAndReplacedByTheFullBlock() {
        let full = block(9, count: 16)
        let s = TapeStore(url: url(), chunkEvents: 16)!; _ = loadAll(s)
        _ = put(s, block(1, count: 16))
        XCTAssertTrue(full.withUnsafeBufferPointer { s.writeTail(from: $0.baseAddress!, count: 3, minTick: 9000, maxTick: 9002) })
        XCTAssertTrue(full.withUnsafeBufferPointer { s.writeTail(from: $0.baseAddress!, count: 11, minTick: 9000, maxTick: 9010) })
        XCTAssertEqual(loadAll(TapeStore(url: url(), chunkEvents: 16)!).map { $0.count }, [16, 11], "a crash now keeps the tail as far as it was written")
        XCTAssertNotNil(put(s, full))
        XCTAssertEqual(loadAll(TapeStore(url: url(), chunkEvents: 16)!).map { $0.count }, [16, 16], "and the full block takes its place exactly")
    }
    // SUSPEND LOCK FIX (2026-12-13): a store holds NO file lock — iPadOS kills a process suspended while holding one (0xdead10cc), which is what
    // every AUv3 crash report from TestFlight build 7 showed. A second store on the same file opens, and nothing has the file locked.
    func testAStoreHoldsNoFileLock() {
        let first = TapeStore(url: url(), chunkEvents: 16)
        XCTAssertNotNil(first)
        let h = try! FileHandle(forUpdating: url())
        XCTAssertEqual(flock(h.fileDescriptor, LOCK_EX | LOCK_NB), 0, "nobody holds a lock on the file while the store is open")
        flock(h.fileDescriptor, LOCK_UN); try! h.close()
        XCTAssertNotNil(TapeStore(url: url(), chunkEvents: 16), "a second store opens the same file")
        withExtendedLifetime(first) {}
    }
    // The sweep tells leftovers from live files by the owner's process id in the name: this process's and a live process's stay; a gone
    // process's and a name with no id (written before the fix) go; other names are not touched.
    func testOnlyFilesOfGoneProcessesAreSweptAway() {
        let live = TapeStore(url: TapeStore.spillURL(in: dir, prefix: "spill-"), chunkEvents: 16)!
        let mine = live.url.lastPathComponent
        XCTAssertEqual(TapeStore.ownerPID(of: mine, prefix: "spill-"), getpid())
        let other = "spill-1-\(UUID().uuidString).tape"                       // launchd: alive (EPERM)
        let gone = "spill-99999999-\(UUID().uuidString).tape"                 // no such process (ESRCH)
        for n in [other, gone, "spill-dead1.tape", "spill-dead2.tape", "keep.me"] { try! Data("x".utf8).write(to: url(n)) }
        TapeStore.removeStale(in: dir, prefix: "spill-")
        let left = Set(try! FileManager.default.contentsOfDirectory(atPath: dir.path))
        XCTAssertEqual(left, [mine, other, "keep.me"])
        withExtendedLifetime(live) {}
    }
    func testADeleteOnCloseStoreLeavesNothingBehind() {
        var s: TapeStore? = TapeStore(url: url("temp.tape"), chunkEvents: 16, deleteOnClose: true)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url("temp.tape").path))
        s = nil
        XCTAssertFalse(FileManager.default.fileExists(atPath: url("temp.tape").path))
    }
    func testAStoreThatCannotBeOpenedIsNil() {
        XCTAssertNil(TapeStore(url: URL(fileURLWithPath: "/dev/null/nowhere/session.tape"), chunkEvents: 16))
    }

    // MARK: the tape with a file

    /// The same notes into a tape with no file and a tape with a file that keeps only 3 chunks in memory.
    private func fill(_ tape: SessionTape, notes: Int) {
        var tick: UInt32 = 0
        tape.writer.append(.segment(tick: 0, starting: true)); tape.writer.append(.tempo(tick: 0, bpm: 120)); tape.writer.append(.pass(tick: 0, cycleTicks: 3840))
        for i in 0..<notes {
            tick += 37
            tape.writer.append(.note(tick: tick, on: i % 2 == 0, note: UInt8(i % 100 + 10), vel: 90, cable: i % 5, lane: i % 4, channel: 0))
            if tick / 3840 > (tick - 37) / 3840 { tape.writer.append(.pass(tick: (tick / 3840) * 3840, cycleTicks: 3840)) }
            if i % 211 == 0 { tape.drain() }
        }
        tape.drain()
    }
    func testASpilledTapeAnswersExactlyLikeAMemoryTape() {
        let mem = SessionTape(chunkEvents: 32, poolSize: 8), spilled = SessionTape(chunkEvents: 32, poolSize: 8)
        spilled.residentChunks = 3
        spilled.attach(store: TapeStore(url: url(), chunkEvents: 32)!)
        fill(mem, notes: 6000); fill(spilled, notes: 6000)
        XCTAssertEqual(spilled.eventCount, mem.eventCount)
        XCTAssertEqual(spilled.events(from: 0, to: Int.max, kinds: [.note, .control, .tempo, .pass, .segment]), mem.events(from: 0, to: Int.max, kinds: [.note, .control, .tempo, .pass, .segment]))
        XCTAssertEqual(spilled.events(from: 50_000, to: 52_000), mem.events(from: 50_000, to: 52_000), "a range inside the evicted part")
        XCTAssertEqual(spilled.passes(), mem.passes())
        XCTAssertEqual(spilled.filedPasses(), mem.filedPasses())
        XCTAssertEqual(spilled.bpm(at: 10_000), mem.bpm(at: 10_000))
        XCTAssertGreaterThan(mem.sealedCount, 100)
        let chunkBytes = 32 * MemoryLayout<TapeEvent>.stride
        XCTAssertLessThanOrEqual(spilled.residentBytes, (3 + 8 + 2 + 8 + 2) * chunkBytes, "3 kept, the pool, the open one, the read-back cache, a little slack")
        XCTAssertLessThan(spilled.residentBytes, mem.residentBytes / 4)
    }
    func testFullChunksReachTheDiskWithoutAnyFlush() {
        let tape = SessionTape(chunkEvents: 32, poolSize: 8)
        tape.attach(store: TapeStore(url: url(), chunkEvents: 32)!)
        fill(tape, notes: 500)
        let retained = Unmanaged.passRetained(tape)                       // a crash: the tape is never torn down, so nothing gets a last flush
        let onDisk = TapeStore(url: url(), chunkEvents: 32)!
        let n = loadAll(onDisk).reduce(0) { $0 + $1.count }
        XCTAssertEqual(n, (tape.eventCount / 32) * 32, "every finished chunk is already on disk; only the one still open is not")
        retained.release()
    }
    func testASessionSurvivesARelaunch() {
        let bps = 120.0 / 60.0 / 48_000.0, wb = 512 * bps
        func play(_ rec: TapeRecorder, _ tape: SessionTape, from b0: Double, beats: Double) {
            var beat = b0, windows = 0
            while beat < b0 + beats {
                windows += 1; if windows % 20 == 0 { tape.drain() }                    // the UI's timer
                rec.window(playing: true, beatPos: beat, windowBeats: wb, tempo: 120, cycleBeats: 4, sampleStart: Int64((beat / bps).rounded()), beatsPerSample: bps)
                for k in 0..<4 { let b = beat + Double(k) * wb / 4; rec.record(sampleTime: Int64((b / bps).rounded()), cable: UInt8(1 + k % 2), k % 2 == 0 ? 0x90 : 0x80, UInt8(50 + k), k % 2 == 0 ? 100 : 0, lane: k % 4) }
                beat += wb
            }
        }
        var before: (events: [TapeEvent], filed: [TapePass], end: Int, count: Int) = ([], [], 0, 0)
        do {
            let tape = SessionTape(chunkEvents: 64, poolSize: 8)
            tape.attach(store: TapeStore(url: url(), chunkEvents: 64)!)
            let rec = TapeRecorder(writer: tape.writer)
            play(rec, tape, from: 0, beats: 22)                                  // five whole passes and part of a sixth
            tape.flushNow()
            before = (tape.events(from: 0, to: Int.max, kinds: [.note, .control, .tempo, .pass, .segment]), tape.filedPasses(), tape.endTick(), tape.eventCount)
            XCTAssertEqual(before.filed.count, 5)
        }                                                                  // the app quits
        let tape = SessionTape(chunkEvents: 64, poolSize: 8)
        XCTAssertEqual(tape.attach(store: TapeStore(url: url(), chunkEvents: 64)!), before.count)
        XCTAssertEqual(tape.eventCount, before.count)
        XCTAssertEqual(tape.events(from: 0, to: Int.max, kinds: [.note, .control, .tempo, .pass, .segment]), before.events, "every record, the unfinished chunk too")
        XCTAssertEqual(tape.filedPasses(), before.filed)
        XCTAssertEqual(tape.endTick(), before.end)
        XCTAssertEqual(tape.bpm(at: before.end), 120)
        // the new run picks up on the next bar line after the old one (REEL LOOPS §2.1)
        let rec = TapeRecorder(writer: tape.writer)
        rec.setOrigin(tick: tape.endTick())
        play(rec, tape, from: 0, beats: 12)                                      // the host starts again at beat 0
        let segs = tape.events(from: 0, to: Int.max, kinds: [.segment])
        XCTAssertEqual(Int(segs.last!.tick), (before.end + 3839) / 3840 * 3840, "the new run starts on the first bar line after the old one stopped")
        XCTAssertTrue(segs.last!.isSegmentStart)
        XCTAssertEqual(tape.session(holding: .max, bar: 3840).firstBar, (before.end + 3839) / 3840, "and it is a session of its own (REEL LOOPS §2.7)"); XCTAssertEqual(tape.session(holding: 0, bar: 3840), ReelSession(firstBar: 0, bars: (before.end + 3839) / 3840, over: true))
        XCTAssertEqual(tape.filedPasses().count, before.filed.count + 2, "the old run's unfinished sixth pass is not whole; the new run adds its own whole passes")
        XCTAssertTrue(tape.events(from: before.end, to: Int.max).count > 0)
        XCTAssertEqual(tape.events(from: 0, to: before.end, kinds: [.note, .control, .tempo, .pass, .segment]), before.events.filter { Int($0.tick) < before.end }, "what was recorded stays exactly where it was")
    }
    func testATapeIsKnownByItsIdForAsLongAsItsFileLives() {                  // REEL PAGE §1.3: a place on one tape means nothing on another
        func open() -> SessionTape { let t = SessionTape(chunkEvents: 16, poolSize: 4); t.attach(store: TapeStore(url: url(), chunkEvents: 16)!); return t }
        func header() -> [UInt8] { Array(try! Data(contentsOf: url()).prefix(16)) }
        let a = open(), id = a.id; for e in block(1, count: 40) { a.writer.append(e) }; a.flushNow()
        XCTAssertNotEqual(id, 0); XCTAssertEqual(open().id, id, "a relaunch"); XCTAssertEqual(open().eventCount, 40)
        XCTAssertNotEqual(SessionTape().id, SessionTape().id); XCTAssertEqual(header()[0..<12], ArraySlice(TapeStore.fileMagic + [16, 0, 0, 0]), "the rest of the header is as older builds read it")
        let h = try! FileHandle(forUpdating: url()); try! h.seek(toOffset: 12); try! h.write(contentsOf: Data([0, 0, 0, 0])); try! h.close()
        let old = open(); XCTAssertNotEqual(old.id, 0, "a file from before tapes had one is given one"); XCTAssertEqual(old.eventCount, 40, "and keeps its music"); XCTAssertEqual(open().id, old.id)
        try! FileManager.default.removeItem(at: url()); XCTAssertNotEqual(open().id, old.id, "a new file is a new tape")
        let live = SessionTape(chunkEvents: 16, poolSize: 4), was = live.id; for e in block(2, count: 20) { live.writer.append(e) }; live.drain(); live.attach(store: TapeStore(url: url("late.tape"), chunkEvents: 16)!); XCTAssertEqual(live.id, was, "one that is already recording stays what it is")
    }
    func testAnAttachedStoreIsIgnoredOnceRecordingHasStarted() {
        do { let s = TapeStore(url: url(), chunkEvents: 32)!; _ = loadAll(s); _ = put(s, block(1, count: 32)); _ = put(s, block(2, count: 32)) }
        let tape = SessionTape(chunkEvents: 32, poolSize: 8)
        fill(tape, notes: 200)                                              // the live session wins: the old file is not merged in under it
        let live = tape.eventCount
        XCTAssertEqual(tape.attach(store: TapeStore(url: url(), chunkEvents: 32)!), 0)
        XCTAssertEqual(tape.eventCount, live)
        tape.flushNow()
        let onDisk = loadAll(TapeStore(url: url(), chunkEvents: 32)!).reduce(0) { $0 + $1.count }
        XCTAssertEqual(onDisk, live, "the file now holds this session, finished chunks and the open one")
    }
    func testATapeKeepsGoingInMemoryIfItsFileDies() {
        let s = TapeStore(url: url(), chunkEvents: 32)!
        let tape = SessionTape(chunkEvents: 32, poolSize: 8)
        tape.residentChunks = 2
        tape.attach(store: s)
        s.close()                                                          // the disk goes away
        fill(tape, notes: 3000)
        XCTAssertEqual(tape.events(from: 0, to: Int.max).count, 3000, "every note is still there: with no file to fall back on, nothing is evicted")
        XCTAssertEqual(tape.droppedEvents, 0)
    }
    func testAFullDiskLosesNothingAlreadyOnIt() {                          // review 2026-12-23: a failed write closed the file, and with it every chunk the tape had dropped from memory because it was there
        let s = TapeStore(url: url(), chunkEvents: 32)!, tape = SessionTape(chunkEvents: 32, poolSize: 8)
        tape.residentChunks = 2; tape.attach(store: s)
        fill(tape, notes: 1000)
        XCTAssertGreaterThan(tape.evictedCount, 10, "most of it is only on disk")
        var was = rlimit(); getrlimit(RLIMIT_FSIZE, &was)
        let old = signal(SIGXFSZ, SIG_IGN); var full = was; full.rlim_cur = 64
        setrlimit(RLIMIT_FSIZE, &full)                                     // no file of this process may grow: every write fails from here on
        fill(tape, notes: 1000)
        setrlimit(RLIMIT_FSIZE, &was); signal(SIGXFSZ, old)
        XCTAssertGreaterThan(tape.storeErrors, 0)
        XCTAssertEqual(tape.events(from: 0, to: Int.max).count, 2000, "what was on disk is still read from there; what came after stays in memory")
    }
    func testADiskThatWasFullForAWhileGetsEverythingItMissed() {               // review 2026-12-24, 3: one failed write ended the file for good, and from there on the tape only grew in memory
        let s = TapeStore(url: url(), chunkEvents: 32)!, tape = SessionTape(chunkEvents: 32, poolSize: 8); s.retrySeconds = 0
        tape.residentChunks = 2; tape.attach(store: s)
        fill(tape, notes: 1000); let small = tape.residentBytes
        var was = rlimit(); getrlimit(RLIMIT_FSIZE, &was)
        let old = signal(SIGXFSZ, SIG_IGN); var full = was; full.rlim_cur = 64
        setrlimit(RLIMIT_FSIZE, &full)
        fill(tape, notes: 1000); tape.flushNow(); XCTAssertGreaterThan(tape.residentBytes, small * 2, "nowhere to put it")
        setrlimit(RLIMIT_FSIZE, &was); signal(SIGXFSZ, old)                // room again
        fill(tape, notes: 1000); tape.flushNow()
        XCTAssertEqual(tape.sealedCount - tape.evictedCount, 2, "back inside its budget"); XCTAssertEqual(tape.events(from: 0, to: Int.max).count, 3000)
        let all: Set<TapeEvent.Kind> = [.note, .control, .tempo, .pass, .segment], again = SessionTape(chunkEvents: 32, poolSize: 8)
        XCTAssertEqual(again.attach(store: TapeStore(url: url(), chunkEvents: 32)!), tape.eventCount, "and a relaunch brings back all of it…"); XCTAssertEqual(again.events(from: 0, to: Int.max, kinds: all), tape.events(from: 0, to: Int.max, kinds: all), "…in its order")
    }
    func testATailIsNotWrittenPastAChunkTheFileDoesNotHave() {                 // …and killed before there was room: what comes back has no hole in it
        let s = TapeStore(url: url(), chunkEvents: 32)!, tape = SessionTape(chunkEvents: 32, poolSize: 8), music = block(1, count: 1000); s.retrySeconds = 0; tape.attach(store: s)
        func add(_ r: Range<Int>) { for e in music[r] { tape.writer.append(e) }; tape.flushNow() }
        add(0..<100); var was = rlimit(); getrlimit(RLIMIT_FSIZE, &was); let old = signal(SIGXFSZ, SIG_IGN); var full = was; full.rlim_cur = rlim_t(s.tailOffset + 100)
        setrlimit(RLIMIT_FSIZE, &full); add(100..<133); add(133..<166); setrlimit(RLIMIT_FSIZE, &was); signal(SIGXFSZ, old)       // room for a tail of a few records, not for a whole chunk
        let back = loadAll(TapeStore(url: url(), chunkEvents: 32)!).flatMap { $0 }; XCTAssertEqual(back, Array(music.prefix(96))); XCTAssertEqual(tape.eventCount, 166)
    }
    func testATailThatCouldNotBeWrittenIsWrittenOnceThereIsRoom() {            // …and nothing was played in between: the app going to the background is the last chance it gets
        let s = TapeStore(url: url(), chunkEvents: 32)!, tape = SessionTape(chunkEvents: 32, poolSize: 8), music = block(1, count: 40); s.retrySeconds = 0; tape.attach(store: s)
        music.prefix(32).forEach { tape.writer.append($0) }; tape.flushNow()
        var was = rlimit(); getrlimit(RLIMIT_FSIZE, &was); let old = signal(SIGXFSZ, SIG_IGN); var full = was; full.rlim_cur = rlim_t(s.tailOffset + 4)
        setrlimit(RLIMIT_FSIZE, &full); music.suffix(8).forEach { tape.writer.append($0) }; tape.flushNow(); setrlimit(RLIMIT_FSIZE, &was); signal(SIGXFSZ, old)
        XCTAssertGreaterThan(tape.storeErrors, 0); tape.flushNow()
        XCTAssertEqual(loadAll(TapeStore(url: url(), chunkEvents: 32)!).flatMap { $0 }, music)
    }
    func testEveryRelaunchKeepsWhatTheLastOneAdded() {                         // review 2026-12-24, 10: a second relaunch was never tried
        let kinds: Set<TapeEvent.Kind> = [.note, .control, .tempo, .pass, .segment], bps = 120.0 / 60 / 48_000; var all: [TapeEvent] = []
        for run in 0..<5 {
            let t = SessionTape(chunkEvents: 64, poolSize: 8); t.attach(store: TapeStore(url: url(), chunkEvents: 64)!)
            XCTAssertEqual(t.events(from: 0, to: Int.max, kinds: kinds), all, "launch \(run + 1)"); XCTAssertEqual(t.eventCount, all.count)
            let rec = TapeRecorder(writer: t.writer); rec.setOrigin(tick: t.endTick())
            for w in 0..<(150 + 37 * run) { let b = Double(w) * 512 * bps; rec.window(playing: true, beatPos: b, windowBeats: 512 * bps, tempo: 120, cycleBeats: 4, sampleStart: Int64((b / bps).rounded()), beatsPerSample: bps); rec.record(sampleTime: Int64((b / bps).rounded()), cable: 1, w % 2 == 0 ? 0x90 : 0x80, 60, w % 2 == 0 ? 90 : 0, lane: 0); if w % 20 == 0 { t.drain() } }
            t.flushNow(); all = t.events(from: 0, to: Int.max, kinds: kinds)
        }
        XCTAssertGreaterThan(all.count, 1000)
    }
    func testEightHoursOfMovingControllersStaySmall() {                        // review 2026-12-24, 4: every CC slot moving on every beat. The index is outside the 8 MiB the chunks are held to
        let t = SessionTape(); t.attach(store: TapeStore(url: url(), chunkEvents: t.chunkEvents)!)
        for beat in 0..<57_600 {
            for slot in 0..<16 { for cable in [1 + slot / 4, 0] { t.writer.append(TapeEvent.message(tick: UInt32(beat * 960), status: 0xB0 | UInt8(slot / 4), d1: UInt8(20 + slot), d2: UInt8((beat * 7 + slot) % 128), cable: cable, lane: nil)!) } }
            if beat % 200 == 0 { t.drain() }
        }
        t.drain(); XCTAssertEqual(t.droppedEvents, 0)
        XCTAssertLessThan(t.controllers.values.reduce(0) { $0 + $1.count * 8 }, 256 * 1024, "bytes"); XCTAssertEqual(t.controllers.count, 32)
    }
    func testFourSimulatedHoursStayInsideTheMemoryCeiling() {
        // 4 h at 120 BPM = 28 800 beats, ~150 records a beat (the audit's mean), a whole pass every 16 beats. The 8 MiB budget plus the pool is what may be resident; the rest lives in the file.
        let tape = SessionTape()
        tape.attach(store: TapeStore(url: url(), chunkEvents: tape.chunkEvents)!)
        let w = tape.writer
        w.append(.segment(tick: 0, starting: true)); w.append(.tempo(tick: 0, bpm: 120))
        var peak = 0, notes = 0
        for beat in 0..<28_800 {
            let t0 = beat * 960
            if beat % 16 == 0 { w.append(.pass(tick: UInt32(t0), cycleTicks: 15_360)) }
            for k in 0..<75 {
                let t = UInt32(t0 + k * 12)
                w.append(.note(tick: t, on: true, note: UInt8(40 + k % 48), vel: 90, cable: 1 + k % 4, lane: k % 4, channel: 0))
                w.append(.note(tick: t + 6, on: false, note: UInt8(40 + k % 48), vel: 0, cable: 1 + k % 4, lane: k % 4, channel: 0))
                notes += 2
            }
            if beat % 40 == 0 { tape.drain(); peak = max(peak, tape.residentBytes) }     // the UI's timer: about every 20 000 records, well inside the pool
        }
        tape.drain(); peak = max(peak, tape.residentBytes)
        print("TAPE4H records=\(tape.eventCount) (\(tape.eventCount * 8 / 1024) KiB of tape) peak resident=\(peak / 1024) KiB")
        XCTAssertEqual(tape.droppedEvents, 0)
        XCTAssertEqual(tape.eventCount, notes + 2 + 28_800 / 16)
        XCTAssertLessThan(peak, 11 * 1024 * 1024, "peak resident \(peak / 1024) KiB — the budget is 8 MiB of finished chunks plus the pool, the open chunk and the read-back cache")
        XCTAssertGreaterThan(tape.eventCount * 8, 30 * 1024 * 1024, "and the tape really is bigger than that")
        XCTAssertEqual(tape.filedPasses().count, 28_800 / 16 - 1)
        let first = tape.events(from: 0, to: 15_360)                       // the very first pass, long since evicted
        XCTAssertEqual(first.count, 16 * 150)
        XCTAssertEqual(first.first?.tick, 0)
    }
}
