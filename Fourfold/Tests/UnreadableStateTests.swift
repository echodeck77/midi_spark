//  UnreadableStateTests.swift
//  KEEP UNREADABLE STATE (Paul 2026-12-13): a saved session that cannot be decoded is kept — held in place while the document is untouched, copied to
//  disk either way — and the user is told. The pure layer (Engine/UnreadableState.swift); the AU and app wiring is checked end to end in the simulator
//  by Scripts/fourfold-harness/unreadable-test.sh.

import XCTest

final class UnreadableStateTests: XCTestCase {

    private var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("unreadable-\(UUID().uuidString)", isDirectory: true)
        UnreadableStateStore.directoryOverride = dir
    }
    override func tearDownWithError() throws {
        UnreadableStateStore.directoryOverride = nil
        try? FileManager.default.removeItem(at: dir)
    }
    private func date(_ s: String) -> Date {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.date(from: s)!
    }

    // MARK: what counts as unreadable

    func testDamagedBytesDoNotDecode() throws {
        let good = try XCTUnwrap(PresetStore.encode(PluginState.makeInit()))
        XCTAssertNotNil(PresetStore.decode(good))
        XCTAssertNil(PresetStore.decode(Data("not a session".utf8)), "garbage")
        XCTAssertNil(PresetStore.decode(good.prefix(good.count / 2)), "a file cut short")
        XCTAssertNil(PresetStore.decode(Data()), "nothing at all")
    }

    /// A newer build that only ADDS fields must not trip the notice: unknown keys are ignored.
    func testKeysThisBuildDoesNotKnowAreIgnored() throws {
        let good = try XCTUnwrap(PresetStore.encode(PluginState.makeInit()))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: good) as? [String: Any])
        json["aFieldFromTheFuture"] = ["x": 1]
        let newer = try JSONSerialization.data(withJSONObject: json)
        XCTAssertNotNil(PresetStore.decode(newer))
    }

    // MARK: the hold

    func testAnUntouchedDocumentSavesTheOriginalBytesBack() {
        let bytes = Data("a session from a newer build".utf8)
        let onScreen = PluginState.makeInit()
        let hold = UnreadableStateHold(data: bytes, against: onScreen)
        XCTAssertEqual(hold.bytes(savingOver: onScreen), bytes, "nothing changed ⇒ the save is the session as it was")

        var edited = onScreen
        edited.euclideousKeyRoot = onScreen.euclideousKeyRoot == 7 ? 8 : 7
        XCTAssertNil(hold.bytes(savingOver: edited), "the user has started something — the save is theirs")

        edited.euclideousKeyRoot = onScreen.euclideousKeyRoot
        XCTAssertEqual(hold.bytes(savingOver: edited), bytes, "changed back ⇒ held again (the compare is by value)")
    }

    /// The page fills a fresh document's lanes in by itself a moment after it opens. That is not the user changing something.
    func testAWriteThePageMakesOnItsOwnDoesNotEndTheHold() {
        let bytes = Data("a session from a newer build".utf8)
        let opened = PluginState.makeInit()
        var settledDoc = opened
        settledDoc.euclideousLines = opened.euclideousLinesResolved          // what the restart-chain pin writes: the lanes, spelled out
        XCTAssertNotEqual(settledDoc, opened, "the pin really does change the stored document")

        let hold = UnreadableStateHold(data: bytes, against: opened).settled(from: opened, to: settledDoc)
        XCTAssertEqual(hold.bytes(savingOver: settledDoc), bytes, "still untouched ⇒ still the original bytes")

        var edited = settledDoc
        edited.euclideousKeyRoot = settledDoc.euclideousKeyRoot == 7 ? 8 : 7
        XCTAssertNil(hold.bytes(savingOver: edited))
        var later = edited
        later.euclideousLines = nil
        XCTAssertNil(hold.settled(from: edited, to: later).bytes(savingOver: later), "a document the user had already changed stays changed, whatever the page then settles")
    }

    // MARK: the copy on disk

    func testACopyIsKeptUnderItsTimeAndContent() throws {
        let bytes = Data("a session from a newer build".utf8)
        let name = UnreadableStateStore.fileName(kind: .document, at: date("2026-12-13 14:05:09"), data: bytes)
        XCTAssertEqual(name, "session 2026-12-13 14.05.09 \(UnreadableStateStore.fingerprint(bytes)).\(PresetStore.ext)")
        XCTAssertEqual(UnreadableStateStore.fingerprint(bytes).count, 16)
        XCTAssertEqual(UnreadableStateStore.fingerprint(Data("a".utf8)), "af63dc4c8601ec8c", "FNV-1a 64 — the published test vector")
        XCTAssertNotEqual(UnreadableStateStore.fingerprint(bytes), UnreadableStateStore.fingerprint(bytes + [0]))

        let url = try XCTUnwrap(UnreadableStateStore.keep(bytes, kind: .document, now: date("2026-12-13 14:05:09")))
        XCTAssertEqual(url.lastPathComponent, name)
        XCTAssertEqual(try Data(contentsOf: url), bytes, "byte for byte")
        XCTAssertEqual(url.deletingLastPathComponent().lastPathComponent, dir.lastPathComponent)
    }

    func testTheSameSessionIsKeptOnce() throws {
        let bytes = Data("opened twenty times".utf8)
        let first = try XCTUnwrap(UnreadableStateStore.keep(bytes, kind: .document, now: date("2026-12-13 14:05:09")))
        let again = try XCTUnwrap(UnreadableStateStore.keep(bytes, kind: .document, now: date("2026-12-14 09:00:00")))
        XCTAssertEqual(first.lastPathComponent, again.lastPathComponent)
        XCTAssertEqual(UnreadableStateStore.kept().count, 1)
    }

    func testASessionFileKeepsItsOwnExtension() throws {
        let url = try XCTUnwrap(UnreadableStateStore.keep(Data("an archive that will not open".utf8), kind: .sessionFile))
        XCTAssertEqual(url.pathExtension, "state")
    }

    func testNothingIsKeptForNoBytes() {
        XCTAssertNil(UnreadableStateStore.keep(Data(), kind: .document))
        XCTAssertTrue(UnreadableStateStore.kept().isEmpty)
    }

    func testOnlyTheNewestCopiesStay() throws {
        let start = date("2026-12-13 10:00:00")
        var urls: [URL] = []
        for i in 0..<(UnreadableStateStore.limit + 3) {
            urls.append(try XCTUnwrap(UnreadableStateStore.keep(Data("session \(i)".utf8), kind: .document, now: start.addingTimeInterval(Double(i) * 60))))
        }
        let kept = UnreadableStateStore.kept().map(\.lastPathComponent)
        XCTAssertEqual(kept.count, UnreadableStateStore.limit)
        XCTAssertEqual(kept, urls.suffix(UnreadableStateStore.limit).map(\.lastPathComponent), "the three oldest went; the rest are in age order")
    }

    func testOtherFilesInTheFolderAreLeftAlone() throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let mine = dir.appendingPathComponent("notes.txt")
        try Data("mine".utf8).write(to: mine)
        for i in 0..<(UnreadableStateStore.limit + 2) { UnreadableStateStore.keep(Data("s\(i)".utf8), kind: .document, now: date("2026-12-13 10:00:00").addingTimeInterval(Double(i))) }
        XCTAssertTrue(FileManager.default.fileExists(atPath: mine.path))
    }

    // MARK: the words

    func testTheNoticeSaysWhatWasKeptAndWhere() {
        let plugIn = UnreadableStateNotice(heldInPlace: true, copied: true, copyIsInFiles: false).message
        XCTAssertTrue(plugIn.contains("Nothing has been lost"))
        XCTAssertTrue(plugIn.contains("update Fourfold"))
        XCTAssertFalse(plugIn.contains("Files app"), "the plug-in's copy is not somewhere the user can open")

        let app = UnreadableStateNotice(heldInPlace: true, copied: true, copyIsInFiles: true).message
        XCTAssertTrue(app.contains("Nothing has been lost") && app.contains("Files app") && app.contains(UnreadableStateStore.folderName))

        let damagedFile = UnreadableStateNotice(heldInPlace: false, copied: true, copyIsInFiles: true).message
        XCTAssertFalse(damagedFile.contains("Nothing has been lost"), "the session file itself is about to be rewritten — only the copy remains")
        XCTAssertTrue(damagedFile.contains("Files app"))

        let noCopy = UnreadableStateNotice(heldInPlace: false, copied: false, copyIsInFiles: true).message
        XCTAssertFalse(noCopy.contains("Files app") || noCopy.contains("Nothing has been lost"), "promise nothing that did not happen")
    }
}
