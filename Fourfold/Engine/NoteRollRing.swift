//  NoteRollRing.swift — CARD BACKS (2026-10-28) §5: the feed behind each part's live piano roll.
//
//  The render thread pushes ONE record for every note a part strikes — including a note whose part is routed to no output (it is drawn, marked silent) — and, when a sounding note is cut before its planned end
//  (a mute, a solo, a stop, a legato hold that finally closes), one END record carrying the actual end. The main thread drains the ring from the AU's 30 Hz poll and keeps `NoteRollModel`, which the card back reads.
//
//  Why a new ring: the NOTE VIEW ring holds 8 events × 9 notes per lane with no note-off, no layer per pitch and no silent mark, and `SessionTape` records only what went out on the wire. This one is a single-producer ring
//  of 16-byte records modelled on the tape's chunk ring: the producer writes a record and then publishes the new count with a release store (no lock, no allocation); the consumer reads the count with an acquire load, copies,
//  and re-reads it — anything the producer could have overwritten meanwhile is discarded, and a consumer that falls more than a ring behind SKIPS TO THE NEWEST (the oldest are dropped, never the newest).

import Foundation
import Atomics

/// One struck note, as a part's roll draws it. 16 bytes.
struct NoteRollRecord: Equatable {
    var onBeat: Double          // the host beat the note starts on
    var length: Float           // planned length in beats; for an END record the actual length; `.infinity` while a legato hold has no end yet
    var pitch: UInt8
    var velocity: UInt8
    var part: UInt8             // 0…7: 2·lane + (notes ? 1 : 0) — the part the note LEFT from (after a HOCKET pass, the receiving part)
    var flags: UInt8            // bits 0–3: the outputs A–D it left on (0 = routed nowhere: silent) · bit 4: END record (bits 0–3 then name the ONE output whose voice closed; 0 = not said) · bit 5: held (a legato note with no planned end)
    /// MIX ROWS (2026-11-03): the POOL rank (1…8) the note was chosen from — before the part's out-transpose and octave; 0 = none (the pool was empty). An END record repeats its START's. A 17th byte, so the record's stride is 24.
    var rank: UInt8 = 0
    /// KIT GRID PLAY §5.1 (Paul 2026-12-12): a SECOND-DRUM note's KIT rank (1…8) — the rank of the pass entry that produced it (its flam / roll / ratchet
    /// strikes carry it too); 0 for every other note (the main drum, FILL, a hold preview, melodic). Sits in the record's padding (offset 17): stride stays 24.
    var kitRank: UInt8 = 0
    /// OUT GRID §4.6 (2026-12-24): bits 0–3 — the outputs A–D this strike was routed to and an output's MUTE held it back from (all its cells, or the cell it started in). 0 on every other record. A record with no `outs` and this set
    /// left nowhere: only the OUT tab reads it. On an END record: the output whose painted cell ended the note before its plan, and only the OUT tab reads that one too. Sits in the padding (offset 18): stride stays 24.
    var mutedOuts: UInt8 = 0
    /// EMITTER TOGGLES ON THE CONTROLLER (2027-01-02) §4.5: bits 4–7 of `mutedOuts` — of those outputs, the ones a CONTROLLER alone held it back from: the scene would have let it out. Only the Controller's row reads them.
    var emitterOuts: UInt8 { isEnd ? 0 : mutedOuts >> 4 }
    /// STACK LIGHTS (Paul 2027-01-01): a RIFF note that is the STACK's note of this hit as well (the same pitch on the same outputs, so one note goes out, filed under the riff): the STACK's rank, 1…8; 0 = the riff alone. Not always
    /// `rank`: with RIFF and STACK at different octaves one pitch is two ranks. Sits in the padding (offset 19): stride stays 24.
    var stackRank: UInt8 = 0
    /// STRIP OUTPUT (Paul 2026-12-09): musical beats from the HIT this strike belongs to (the tick's strike beat) to this strike — 0 for the hit's own
    /// strike, > 0 for its ratchet / ROLL / RUN / emitter-ratchet repeats (which may spill into later steps), slightly < 0 for a flam grace. The lane strip
    /// files every strike under its hit's step with it. Fills the record's padding (size 17 → 24, stride unchanged).
    var hitLag: Float = 0

    static let outsMask: UInt8 = 0x0F, endFlag: UInt8 = 0x10, heldFlag: UInt8 = 0x20
    /// DRUM SWAP VISUAL (2026-11-30, §1): bit 6 — this note is the second drum's (the swapped note, or a LAYER second note, incl. its flam grace / roll strikes). The MUTE roll draws it hollow.
    static let secondDrumFlag: UInt8 = 0x40
    var outs: UInt8 { flags & NoteRollRecord.outsMask }
    var isEnd: Bool { flags & NoteRollRecord.endFlag != 0 }
    var isHeld: Bool { flags & NoteRollRecord.heldFlag != 0 }
    var isSecondDrum: Bool { flags & NoteRollRecord.secondDrumFlag != 0 }
    var isSilent: Bool { outs == 0 }
    /// OUT GRID §4.6: every output this strike was routed to is muted at its beat.
    var isMutedOnly: Bool { !isEnd && outs == 0 && mutedOuts != 0 }
    /// …and an END that a painted cell of its output brought (review 2026-12-24). The note may sound on at another output, so a reader that draws one length for all of them keeps the plan.
    var isCellCut: Bool { isEnd && mutedOuts != 0 }
}

/// Single-producer (the render thread) / single-consumer (the main thread) ring of `NoteRollRecord`s that drops the OLDEST when the consumer falls behind.
final class NoteRollRing {
    static let capacity = 4096                                       // a power of two; 2 bars of a very busy page is a few hundred
    private let mask: UInt64 = UInt64(NoteRollRing.capacity - 1)
    private let buffer: UnsafeMutablePointer<NoteRollRecord>
    private let written = ManagedAtomic<UInt64>(0)                   // records ever pushed
    private var cursor: UInt64 = 0                                   // main thread only: records already drained
    private(set) var dropped: UInt64 = 0                             // main thread only: records the consumer fell too far behind to read

    init() {
        buffer = UnsafeMutablePointer<NoteRollRecord>.allocate(capacity: NoteRollRing.capacity)
        buffer.initialize(repeating: NoteRollRecord(onBeat: 0, length: 0, pitch: 0, velocity: 0, part: 0, flags: 0, rank: 0), count: NoteRollRing.capacity)
    }
    deinit { buffer.deallocate() }

    /// Render thread. Never allocates, never locks.
    @inline(__always) func push(_ r: NoteRollRecord) {
        let w = written.load(ordering: .relaxed)
        buffer[Int(w & mask)] = r
        written.store(w &+ 1, ordering: .releasing)
    }

    /// Main thread. Everything pushed since the last drain, oldest first — except what the producer overwrote, which is dropped and counted.
    func drain() -> [NoteRollRecord] { var c = cursor; let r = read(from: &c); cursor = c; dropped &+= r.lost; return r.records }
    /// EMITTER TOGGLES ON THE CONTROLLER (2027-01-02): a second reader on the main thread, with a place of its own, takes nothing from the page. It begins where the ring is now.
    var now: UInt64 { written.load(ordering: .acquiring) }
    func read(from cursor: inout UInt64) -> (records: [NoteRollRecord], lost: UInt64) {
        let cap = UInt64(NoteRollRing.capacity)
        let tail = written.load(ordering: .acquiring)
        if tail <= cursor { return ([], 0) }
        // The producer starts writing record n into the slot of record n − cap BEFORE it publishes n + 1, so while `written == tail` the slot of record tail − cap may already be half-written: the consumer never trusts more than
        // cap − 1 records. A consumer that has fallen further behind than that skips to the newest cap − 1 (the oldest are dropped, never the newest).
        let safe = cap - 1
        var start = cursor, gone: UInt64 = 0
        if tail - start > safe { gone = (tail - safe) - start; start = tail - safe }
        var out: [NoteRollRecord] = []
        out.reserveCapacity(Int(tail - start))
        var i = start
        while i < tail { out.append(buffer[Int(i & mask)]); i &+= 1 }
        // the producer may have lapped the slots read first while they were being copied: re-read the count and drop whatever it could have started overwriting — record i is at risk once written ≥ i + cap (those copies may be torn)
        atomicMemoryFence(ordering: .acquiring)   // the plain copies above must complete before the count is read again (the seqlock reader's fence)
        let tail2 = written.load(ordering: .acquiring)
        if tail2 >= cap, tail2 - cap + 1 > start {
            let lost = Int(min(tail, tail2 - cap + 1) - start)
            gone &+= UInt64(lost)
            out.removeFirst(min(lost, out.count))
        }
        cursor = tail
        return (out, gone)
    }
}

/// One note as the roll draws it.
struct NoteRollNote: Equatable {
    var onBeat: Double
    var endBeat: Double?        // nil while it is still held
    var pitch: UInt8
    var velocity: UInt8
    var outs: UInt8             // 0 = silent (the part is routed nowhere)
    var rank: UInt8 = 0         // MIX ROWS: the pool rank 1…8 it was chosen from (0 = none)
    var secondDrum: Bool = false   // DRUM SWAP VISUAL (2026-11-30, §1): the note is the second drum's (NoteRollRecord bit 6, from the START record)
    var kitRank: UInt8 = 0         // KIT GRID PLAY §5.1: the second drum's kit rank 1…8 (NoteRollRecord.kitRank, from the START record); 0 = none
    var stackRank: UInt8 = 0       // STACK LIGHTS: the STACK's rank, where this RIFF note is the stack's too (`NoteRollRecord.stackRank`)
    var hitLag: Double = 0         // STRIP OUTPUT: beats from its hit to this strike (`NoteRollRecord.hitLag`)
    /// The beat of the hit this strike belongs to (host clock).
    var hitBeat: Double { onBeat - hitLag }
}

/// Main-thread state behind the card backs: each part's recent notes. Pure — fed with drained records, read with a beat window.
struct NoteRollModel: Equatable {
    static let perPartCap = 768
    private(set) var parts: [[NoteRollNote]] = Array(repeating: [], count: 8)
    /// The newest strike per part, as a host beat.
    private(set) var lastOnBeat: [Double] = Array(repeating: -.infinity, count: 8)
    /// The newest strike per part and OUTPUT (A–D = 0…3), as a host beat — the jacks' activity lights read it (a part routed nowhere never lights one).
    private(set) var lastOnBeatByOutput: [[Double]] = Array(repeating: Array(repeating: -.infinity, count: 4), count: 8)

    mutating func ingest(_ records: [NoteRollRecord]) {
        for r in records where !r.isMutedOnly && !r.isCellCut {   // OUT GRID §4.6: a strike an output's mute held back left nowhere, and it isn't an unrouted part's silent note either: no reader of this model has ever seen one
            let p = Int(r.part & 7)
            if r.isEnd {
                // close the note this record names: same part, same pitch, same start (an END record repeats the start it closes) — and, when the record names the output whose voice closed, a note that left on that output. Several strikes of one
                // pitch can share a start beat (an output's ratchet beside another output's held note, a clamped pile of overdue strikes), so a note still open is closed before one already finished.
                func names(_ n: NoteRollNote) -> Bool { n.pitch == r.pitch && abs(n.onBeat - r.onBeat) < 1e-6 && (r.outs == 0 || n.outs & r.outs != 0) }
                if let i = parts[p].lastIndex(where: { names($0) && $0.endBeat == nil }) ?? parts[p].lastIndex(where: names) { parts[p][i].endBeat = r.onBeat + Double(r.length) }
                continue
            }
            parts[p].append(NoteRollNote(onBeat: r.onBeat, endBeat: r.isHeld || !r.length.isFinite ? nil : r.onBeat + Double(r.length), pitch: r.pitch, velocity: r.velocity, outs: r.outs, rank: r.rank, secondDrum: r.isSecondDrum, kitRank: r.kitRank, stackRank: r.stackRank, hitLag: Double(r.hitLag)))
            if parts[p].count > NoteRollModel.perPartCap { parts[p].removeFirst(parts[p].count - NoteRollModel.perPartCap) }
            lastOnBeat[p] = max(lastOnBeat[p], r.onBeat)
            for o in 0..<4 where r.outs & (1 << UInt8(o)) != 0 { lastOnBeatByOutput[p][o] = max(lastOnBeatByOutput[p][o], r.onBeat) }
        }
    }
    /// Notes of a part that touch the beat window [from, to) — a held note counts until `now`.
    func notes(part: Int, from: Double, to: Double, now: Double) -> [NoteRollNote] {
        guard part >= 0, part < 8 else { return [] }
        return parts[part].filter { $0.onBeat < to && ($0.endBeat ?? max(now, $0.onBeat)) > from }
    }
    /// Forget everything (the transport started again, or jumped back).
    mutating func clear() {
        for i in parts.indices { parts[i].removeAll(keepingCapacity: true) }
        lastOnBeat = Array(repeating: -.infinity, count: 8); lastOnBeatByOutput = Array(repeating: Array(repeating: -.infinity, count: 4), count: 8)
    }
    /// Drop notes that ended before `beat` (the window moved on).
    mutating func prune(before beat: Double) {
        for i in parts.indices { parts[i].removeAll { ($0.endBeat ?? .infinity) < beat } }
    }
    /// Notes still held (no end yet) — a stop must leave none.
    var openCount: Int { parts.reduce(0) { $0 + $1.filter { $0.endBeat == nil }.count } }
}
