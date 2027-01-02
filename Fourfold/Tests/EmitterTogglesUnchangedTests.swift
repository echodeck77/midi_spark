//  EmitterTogglesUnchangedTests.swift — EMITTER TOGGLES ON THE CONTROLLER (Docs/ferry-controller-toggles.md) §7 test 1: with no Controller nothing changes.
//  Every document of the corpus (the default, every factory preset, the authored ones) and every session kept in Scripts/fourfold-harness/as-saved*: played for four bars, and again with the next document landing as a scene on bar 3, at
//  buffers of 64, 256 and 1024, then stopped. The pins (Scripts/fourfold-harness/as-saved-toggles/pins.txt: name, frames, messages, hash of every message in the order sent) were captured at the branch point, 19eadd5e, before any engine edit.
//  NO PIN MAY EVER BE EDITED TO MAKE THIS PASS. Capture refuses to overwrite: it writes only when there is no file, and only under TEST_RUNNER_FF_PIN_TOGGLES=1.

import XCTest

enum EmitterToggleDocs {
    static let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Scripts/fourfold-harness")
    static let all: [(name: String, doc: PluginState)] = {
        var out = HardeningCorpus.all.map { (name: $0.name, doc: $0.make()) }
        for d in ["as-saved", "as-saved-cc", "as-saved-out", "as-saved-ratch", "as-saved-scenes", "as-saved-strip"] {
            let dir = root.appendingPathComponent(d)
            for f in ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).sorted() where f.hasSuffix(".json") {
                guard let data = try? Data(contentsOf: dir.appendingPathComponent(f)), let doc = try? JSONDecoder().decode(PluginState.self, from: data) else { continue }
                out.append((name: "\(d)/\(f.dropLast(5))", doc: doc))
            }
        }
        return out
    }()
}

final class EmitterTogglesUnchangedTests: XCTestCase {
    private final class Rec: MIDIEmitter {
        var h: UInt64 = 0xcbf29ce484222325, n = 0
        func emit(sampleTime: Int64, cable: UInt8, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8) {
            for v in [UInt64(bitPattern: sampleTime), UInt64(cable) << 24 | UInt64(b0) << 16 | UInt64(b1) << 8 | UInt64(b2)] { h = (h ^ v) &* 0x100000001b3 }
            n += 1
        }
    }
    private static let sr = 48_000.0, tempo = 120.0, beats = 16.0
    private func line(_ name: String, _ doc: PluginState, scene: PluginState?, frames: UInt32) -> String {
        let router = Router(), pool = NotePool(), rec = Rec(); var diag = KernelDiag(), ts = 0.0
        for k: UInt8 in [48, 52, 55, 60, 64, 67] { pool.noteOn(k, velocity: 100, channel: 0) }
        let box = HardeningCorpus.box(for: doc), staged = scene.map { FourfoldStagedScene(token: 1, box: HardeningCorpus.box(for: $0, sceneToken: 1, sceneStartBeat: 8, sceneStartToken: 1), landingBeat: 8, lateOK: true, conditional: false, rev: 0, freshLanes: 0x0F) }
        func window(_ playing: Bool) {
            router.processScenes(staged: staged.map { Unmanaged.passUnretained($0) }, sceneLive: 0, box: box, pool: pool, playing: playing, beatPos: ts * Self.tempo / 60 / Self.sr, tempo: Self.tempo, beatsPerBar: 4, sampleRate: Self.sr,
                                 timestampSample: ts, frameCount: frames, out: rec, diag: &diag)
            if playing { ts += Double(frames) }
        }
        let end = Self.beats * 60 / Self.tempo * Self.sr
        while ts < end { window(true) }
        window(false)
        return "\(name)|\(scene == nil ? "plain" : "scene")|\(frames)|\(rec.n)|\(String(rec.h, radix: 16))"
    }
    func testWithNoControllerEveryDocumentSendsWhatItSent() throws {
        let docs = EmitterToggleDocs.all, file = EmitterToggleDocs.root.appendingPathComponent("as-saved-toggles/pins.txt")
        XCTAssertGreaterThan(docs.count, 300)
        var jobs: [(Int, Bool, UInt32)] = []
        for i in docs.indices { for s in [false, true] { for f: UInt32 in [64, 256, 1024] { jobs.append((i, s, f)) } } }
        var lines = [String](repeating: "", count: jobs.count)
        lines.withUnsafeMutableBufferPointer { b in
            let p = UncheckedBox(b.baseAddress!)
            DispatchQueue.concurrentPerform(iterations: jobs.count) { j in
                let (i, s, f) = jobs[j]
                p.v[j] = self.line(docs[i].name, docs[i].doc, scene: s ? docs[(i + 1) % docs.count].doc : nil, frames: f)
            }
        }
        guard let pins = try? String(contentsOf: file, encoding: .utf8) else {
            guard ProcessInfo.processInfo.environment["FF_PIN_TOGGLES"] == "1" else { return XCTFail("no pins") }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            return try (lines.joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        }
        let want = pins.split(separator: "\n").map(String.init)
        XCTAssertEqual(want.count, lines.count)
        let wrong = zip(want, lines).filter { $0 != $1 }
        XCTAssertTrue(wrong.isEmpty, "\(wrong.count) of \(lines.count) differ, the first: \(wrong.first.map { "\($0.0) → \($0.1)" } ?? "")")
        XCTAssertGreaterThan(lines.filter { !$0.contains("|0|") }.count, lines.count / 2)
    }
}
private struct UncheckedBox<T>: @unchecked Sendable { let v: T; init(_ v: T) { self.v = v } }
