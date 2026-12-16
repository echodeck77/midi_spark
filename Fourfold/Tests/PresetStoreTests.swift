//  PresetStoreTests.swift
//  PRESETS v1 — the pure surface: name sanitization + the document round-trip (encode ∘ decode == identity).
//  File I/O (save/load/delete/list) is thin FileManager and device-verified, not exercised here.

import XCTest

final class PresetStoreTests: XCTestCase {

    func testSanitizeStripsPathAndReservedChars() {
        XCTAssertEqual(PresetStore.sanitize("My/Rig:1"), "MyRig1", "path + reserved chars removed")
        XCTAssertEqual(PresetStore.sanitize("  spaced   out  "), "spaced out", "trim + collapse whitespace")
        XCTAssertEqual(PresetStore.sanitize("../../etc/passwd"), "etcpasswd", "no directory traversal survives")
    }

    // sanitize() is many-to-one, so distinct names can map to the SAME filename → a save would silently clobber.
    // The browser now arms an OVERWRITE? confirm on PresetStore.exists (which keys on the sanitized name), so this
    // collision is surfaced, not silent. (Paul 2026-08-16, M3)
    func testSanitizeCollisionMapsDistinctNamesToOneFilename() {
        XCTAssertEqual(PresetStore.sanitize("My/Rig"), PresetStore.sanitize("MyRig"), "the slash is stripped → same filename")
        XCTAssertEqual(PresetStore.sanitize("A:B"), PresetStore.sanitize("AB"))
    }

    func testSanitizeNeverEmpty() {
        XCTAssertEqual(PresetStore.sanitize(""), "Untitled")
        XCTAssertEqual(PresetStore.sanitize("///"), "Untitled", "a name that sanitizes to nothing falls back")
        XCTAssertEqual(PresetStore.sanitize("   "), "Untitled")
    }

    func testSanitizeCapsLength() {
        XCTAssertLessThanOrEqual(PresetStore.sanitize(String(repeating: "x", count: 200)).count, 48)
    }

    func testDocumentRoundTripsThroughTheCodec() {
        var doc = PluginState.factory()
        doc.scenes[0].cells[2][3] = Cell(machineID: "gold", buses: [.a])
        doc.padScenes()
        doc.activeScene = 0
        guard let data = PresetStore.encode(doc), let back = PresetStore.decode(data) else {
            return XCTFail("encode/decode produced nil")
        }
        XCTAssertEqual(back.scenes[0].cells[2][3]?.machineID, "gold", "the saved cell survives the round-trip")
        XCTAssertEqual(back.scenes.count, doc.scenes.count, "all scene slots preserved")
    }

    func testDecodeMigratesLegacyDocuments() {
        // A v2-shaped document (formatVersion < 3) must come back migrated, exactly as fullState does on load.
        var legacy = PluginState.factory()
        legacy.formatVersion = 1
        legacy.scenes[0].cells[0][0] = Cell(machineID: "gold")
        guard let data = PresetStore.encode(legacy), let back = PresetStore.decode(data) else {
            return XCTFail("nil")
        }
        XCTAssertGreaterThanOrEqual(back.formatVersion, 3, "decode migrates old presets to the v3 schema")
    }



    /// Presets saved before the app kept them in Documents come along, once, and never overwrite one already there.
    func testMoveAllMovesPresetFilesAndNeverOverwrites() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("PresetMove-\(UUID().uuidString)", isDirectory: true)
        let old = root.appendingPathComponent("old"), new = root.appendingPathComponent("new")
        try fm.createDirectory(at: old, withIntermediateDirectories: true); try fm.createDirectory(at: new, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        for n in ["a", "b", "c"] { try Data(n.utf8).write(to: old.appendingPathComponent("\(n).\(PresetStore.ext)")) }
        try Data("keep".utf8).write(to: old.appendingPathComponent("notes.txt"))                          // not a preset: stays
        try Data("mine".utf8).write(to: new.appendingPathComponent("b.\(PresetStore.ext)"))               // already there: wins
        XCTAssertEqual(PresetStore.moveAll(from: old, to: new), 2)
        XCTAssertEqual(try Data(contentsOf: new.appendingPathComponent("b.\(PresetStore.ext)")), Data("mine".utf8))
        XCTAssertTrue(fm.fileExists(atPath: new.appendingPathComponent("a.\(PresetStore.ext)").path))
        XCTAssertTrue(fm.fileExists(atPath: old.appendingPathComponent("b.\(PresetStore.ext)").path), "the one that was not moved is left where it was")
        XCTAssertTrue(fm.fileExists(atPath: old.appendingPathComponent("notes.txt").path))
        XCTAssertEqual(PresetStore.moveAll(from: old, to: new), 0, "nothing left to move")
    }

    // MARK: PRESET EXTENSION (2026-12-16) — presets are saved as `.fourfold`; the `.8x8` files of earlier builds keep working

    private func inScratchFolder(_ body: (URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("PresetExt-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        PresetStore.directoryOverride = dir
        defer { PresetStore.directoryOverride = nil; try? FileManager.default.removeItem(at: dir) }
        try body(dir)
    }
    private func files(_ dir: URL) throws -> [String] { try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() }
    private func document(mark: Int) -> PluginState { var d = PluginState.factory(); d.activeScene = mark; return d }   // any stored number tells two documents apart

    func testPresetsAreSavedAsFourfoldFiles() throws {
        try inScratchFolder { dir in
            XCTAssertTrue(PresetStore.save(document(mark: 5), as: "Mine"))
            XCTAssertEqual(try files(dir), ["Mine.fourfold"])
            XCTAssertEqual(PresetStore.load("Mine")?.activeScene, 5)
        }
    }

    func testAnOldPresetIsListedAndLoadedAndTheFileIsLeftAlone() throws {
        try inScratchFolder { dir in
            let bytes = try XCTUnwrap(PresetStore.encode(document(mark: 7)))
            try bytes.write(to: dir.appendingPathComponent("Old.8x8"))
            try Data("x".utf8).write(to: dir.appendingPathComponent("notes.txt"))
            XCTAssertEqual(PresetStore.list(), ["Old"])
            XCTAssertTrue(PresetStore.exists("Old"), "SAVE over it must still ask first")
            XCTAssertEqual(PresetStore.load("Old")?.activeScene, 7)
            XCTAssertEqual(PresetStore.rawData(for: "Old"), bytes)
            XCTAssertEqual(try files(dir), ["Old.8x8", "notes.txt"], "reading changes nothing on disk")
        }
    }

    func testSavingOverAnOldPresetReplacesItsFile() throws {
        try inScratchFolder { dir in
            try XCTUnwrap(PresetStore.encode(document(mark: 7))).write(to: dir.appendingPathComponent("Old.8x8"))
            XCTAssertTrue(PresetStore.save(document(mark: 2), as: "Old"))
            XCTAssertEqual(try files(dir), ["Old.fourfold"])
            XCTAssertEqual(PresetStore.load("Old")?.activeScene, 2)
        }
    }

    func testAFailedSaveKeepsTheOldPreset() throws {
        try inScratchFolder { dir in
            try XCTUnwrap(PresetStore.encode(document(mark: 7))).write(to: dir.appendingPathComponent("Old.8x8"))
            try FileManager.default.createDirectory(at: dir.appendingPathComponent("Old.fourfold/in the way"), withIntermediateDirectories: true)   // the write cannot replace a full folder
            XCTAssertFalse(PresetStore.save(document(mark: 2), as: "Old"))
            XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("Old.8x8").path))
        }
    }

    func testANameUnderBothExtensionsIsOnePreset() throws {
        try inScratchFolder { dir in
            try XCTUnwrap(PresetStore.encode(document(mark: 7))).write(to: dir.appendingPathComponent("Both.8x8"))
            try XCTUnwrap(PresetStore.encode(document(mark: 2))).write(to: dir.appendingPathComponent("Both.fourfold"))
            XCTAssertEqual(PresetStore.list(), ["Both"])
            XCTAssertEqual(PresetStore.load("Both")?.activeScene, 2, "the current extension wins")
            PresetStore.delete("Both")
            XCTAssertEqual(try files(dir), [], "both go, or the old one would reappear")
        }
    }

    func testNamesThatDifferOnlyInCaseKeepOneOrder() throws {
        try inScratchFolder { dir in
            for n in ["rig", "Rig", "bass"] { try Data().write(to: dir.appendingPathComponent(n + (n == "rig" ? ".8x8" : ".fourfold"))) }
            let first = PresetStore.list()
            XCTAssertEqual(first.first, "bass")
            for _ in 0..<20 { XCTAssertEqual(PresetStore.list(), first) }
        }
    }

    func testMoveAllTakesOldFilesAndSkipsANameTakenUnderEitherExtension() throws {
        try inScratchFolder { dir in
            let old = dir.appendingPathComponent("old"), new = dir.appendingPathComponent("new")
            for d in [old, new] { try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true) }
            for n in ["a.8x8", "b.8x8", "c.fourfold"] { try Data(n.utf8).write(to: old.appendingPathComponent(n)) }
            try Data("mine".utf8).write(to: new.appendingPathComponent("b.fourfold"))
            XCTAssertEqual(PresetStore.moveAll(from: old, to: new), 2)
            XCTAssertEqual(try files(new), ["a.8x8", "b.fourfold", "c.fourfold"])
            XCTAssertEqual(try files(old), ["b.8x8"])
        }
    }
}
