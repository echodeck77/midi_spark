//
//  UnreadableState.swift
//  KEEP UNREADABLE STATE (Paul 2026-12-13): a saved session this build cannot decode — one a NEWER build wrote, or one whose data is damaged — is
//  never thrown away. Before this, a failed decode left the empty document on screen and said nothing, and the next save (the host's session save,
//  or the standalone app's 3 s autosave) wrote that empty document over the user's work.
//
//  Three parts, all Foundation-only so the macOS test target reaches them:
//    • `UnreadableStateHold`   — the bytes that failed, and the document that was showing when they did. While the document is still that one, a save
//                                writes the ORIGINAL bytes back, so a session opened and closed untouched comes through byte-for-byte.
//    • `UnreadableStateStore`  — a copy on disk, so the bytes survive the user starting something new over them.
//    • `UnreadableStateNotice` — the words the page shows, once.
//  The owner is `FourfoldAudioUnit` (`fullState`'s setter and getter); the standalone app's session file goes through the same calls.
//

import Foundation

/// The bytes a failed load left behind, and the document that was showing when it failed.
struct UnreadableStateHold: Equatable {
    let data: Data
    let against: PluginState
    /// FOURFOLD MINIS §8.3: the bytes are the session on screen, as it came, not one that could not be opened. A session that is refused after it must not take its place in a save.
    var shown = false
    /// What a save writes under the document key: the original bytes while the document is still the one the failed load left on screen; nil once
    /// the user has changed anything (the save is then theirs — the disk copy is what keeps the old session).
    func bytes(savingOver current: PluginState) -> Data? { current == against ? data : nil }
    /// After a write the page made on its own (`FourfoldAudioUnit.stabiliseDocument`): a document that was untouched before it still counts as untouched — the
    /// hold now stands against the settled document. One the user had already changed stays changed.
    func settled(from before: PluginState, to after: PluginState) -> UnreadableStateHold {
        before == against ? UnreadableStateHold(data: data, against: after, shown: shown) : self
    }
}

/// A copy of every unreadable session, kept on disk. In the standalone app this is `Documents/Unreadable sessions` — visible in the Files app beside
/// `Presets`. In the AU extension (its container is invisible whatever we do) it is Application Support, where a later build can find it.
enum UnreadableStateStore {
    /// What the bytes are: the document blob alone (the preset codec — `PresetStore.ext`), or the standalone app's whole archived session file.
    enum Kind: Equatable {
        case document, sessionFile
        var ext: String { self == .document ? PresetStore.ext : "state" }
    }
    static let folderName = "Unreadable sessions"
    /// The newest this many copies are kept; older ones are removed as new ones arrive.
    static let limit = 12
    private static let prefix = "session "

    /// Tests point this at a scratch folder; nil ⇒ beside the presets folder.
    static var directoryOverride: URL?
    static var directory: URL {
        directoryOverride ?? PresetStore.directory.deletingLastPathComponent().appendingPathComponent(folderName, isDirectory: true)
    }

    /// 64-bit FNV-1a of the bytes, as 16 hex digits — the file name's last word, so the same session opened twenty times is kept once.
    static func fingerprint(_ data: Data) -> String {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for b in data { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01b3 }
        let hex = String(h, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }

    /// `session 2026-12-13 14.05.09 <fingerprint>.<ext>` — the time first, so sorting by name is sorting by age (no file-timestamp API is read).
    static func fileName(kind: Kind, at date: Date, data: Data, timeZone: TimeZone = .current) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = timeZone; f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return prefix + f.string(from: date) + " " + fingerprint(data) + "." + kind.ext
    }

    /// Keep a copy of `data`. Returns where it is — the existing file when these exact bytes are already kept — or nil when there was nothing to
    /// keep or the write failed.
    @discardableResult
    static func keep(_ data: Data, kind: Kind, now: Date = Date()) -> URL? {
        guard !data.isEmpty else { return nil }
        let fm = FileManager.default, dir = directory
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let mark = fingerprint(data)
        if let same = kept(in: dir).first(where: { $0.deletingPathExtension().lastPathComponent.hasSuffix(" " + mark) }) { return same }
        let url = dir.appendingPathComponent(fileName(kind: kind, at: now, data: data))
        guard (try? data.write(to: url, options: .atomic)) != nil else { return nil }
        let all = kept(in: dir)
        for old in all.prefix(max(0, all.count - limit)) where old != url { try? fm.removeItem(at: old) }
        return url
    }

    /// The kept copies, oldest first.
    static func kept(in dir: URL? = nil) -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: dir ?? directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix(prefix) }.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }
}

/// What the page tells the user, once, after a load that could not be read.
struct UnreadableStateNotice: Equatable {
    /// The saved session is still in place and stays so until the user changes something (`UnreadableStateHold`).
    var heldInPlace: Bool
    /// A copy went to disk (`UnreadableStateStore`).
    var copied: Bool
    /// The copy is somewhere the user can open — the standalone app's Documents folder.
    var copyIsInFiles: Bool
    /// FOURFOLD MINI §2.6 — nothing is wrong with it: it is a session, or preset, of the mode this product hasn't got. nil for one that could not be read.
    enum Drum { case session, preset }
    var drum: Drum? = nil
    /// The product's name in these words, and the name the Files app shows its folder under.
    var product: String = FourfoldProduct.current.name
    var folder: String = FourfoldProduct.current.iconName
    /// The mode the product hasn't got: DRUM in Mini Melodic, MELODIC in Mini Drums (FOURFOLD MINIS §9.4).
    var otherMode: String = FourfoldFeatures.current.otherMode
    /// It has lanes of both modes, so no Mini opens it.
    var mixed = false

    static let title = "This session could not be opened"
    var heading: String { drum == .preset ? "This preset could not be opened" : Self.title }
    var message: String {
        if let drum {      // Paul's words, 2026-12-28; those for a mixed one are mine
            let what = drum == .preset ? "preset" : "session", mini = otherMode == "DRUM" ? FourfoldProduct.miniDrums : .miniMelodic
            return (mixed ? "This \(what) has DRUM and MELODIC lanes. Open it in Fourfold." : "This is a \(otherMode) \(what). Open it in Fourfold or \(mini.name).") + (heldInPlace ? " The original is kept until you change something." : "")
        }
        var s = "It was saved by a newer version of \(product), or its data is damaged."
        if heldInPlace { s += " Nothing has been lost: the saved session stays as it is until you change something here." }
        if copied, copyIsInFiles { s += " A copy is in the Files app, in \(folder)’s “\(UnreadableStateStore.folderName)” folder." }
        if !copyIsInFiles { s += " If a newer version saved it, update \(product) and open it again." }
        return s
    }
}
