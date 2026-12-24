import Foundation

/// PRESETS v1 (§3) — a preset is the WHOLE document (all scenes · wiring · per-scene Machines · key), saved as a
/// NAMED JSON file. It is distinct from the host's automatic fullState (that stays the AUM-session persistence);
/// a preset uses the SAME codec as the fullState document blob, so the two are byte-interchangeable.
///
/// v1 stores files in the EXTENSION's own container (Application Support/Presets). The App Group container — so a
/// future standalone app reads the same files natively — is a follow-up needing an entitlement: swap `directory`.
enum PresetStore {
    static let ext = "fourfold"                  // what a preset is SAVED as (PRESET EXTENSION, 2026-12-16; was `.8x8`, 8x8 State's)
    /// What builds up to 0.3.0 (11) saved. Never written any more, always read: such a file is listed, loaded, overwritten and deleted under its
    /// name like any other. Opening or listing presets never renames or removes one — only SAVE over that name or DELETE does.
    static let legacyExt = "8x8"
    static func isPresetFile(_ url: URL) -> Bool { url.pathExtension == ext || url.pathExtension == legacyExt }

    /// A filesystem-safe base name for a user-facing preset name: strips path/reserved/control chars, trims,
    /// collapses runs of whitespace, caps length. Empty → "Untitled". Pure (the unit-tested surface).
    static func sanitize(_ name: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:?%*|\"<>.").union(.controlCharacters)
        let cleaned = String(name.unicodeScalars.filter { !bad.contains($0) })
        let collapsed = cleaned.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\n" }).joined(separator: " ")
        let capped = String(collapsed.prefix(48))
        return capped.isEmpty ? "Untitled" : capped
    }

    /// Encode/decode the document exactly as the host fullState does (same codec → interchangeable). Load runs
    /// the mandatory legacy-schema migration, matching fullState's setter. Pure (unit-tested round-trip).
    static func encode(_ doc: PluginState) -> Data? { try? JSONEncoder().encode(doc) }
    static func decode(_ data: Data) -> PluginState? {
        guard var doc = try? JSONDecoder().decode(PluginState.self, from: data) else { return nil }
        doc.migrateLegacyRoutingIfNeeded()       // old-schema presets → v3 on load (same as fullState)
        doc.normalizeLocksAtLoad()               // LANE LOCK 3.5: a preset saved while a locked lane was deviated opens at its locked state
        doc.normalizeRiffsAtLoad()               // POLY RIFF: the four riff boxes are gone — the riff that was active is the one riff
        doc.normalizeTradesAtLoad()              // ANSWER 6.5: a SWAP whose partner does not SWAP back has its TRADE switched off
        doc.normalizeChordSetsAtLoad()           // TWO CHORD GRIDS: an old preset's four progressions become two (the playing one is grid 1)
        doc.normalizeSoloAtLoad()                // ONE SOLO: an old preset's lane solo becomes its two part bits
        doc.normalizeDrumLockAtLoad()            // DRUM GRID AMD 2 §1.5: LATCH + LOCK both on ⇒ keep LATCH, LOCK off
        doc.normalizeSourcesAtLoad()              // INPUTS + HARMONY §1.3: each lane's SOURCES chips take the old global switches (chip AND switch), the switches read true
        doc.normalizeKitFollowsAtLoad()          // KIT CARD V2 §1.3: a lane whose stored kit differs from GM stops following + shows custom
        doc.normalizeRiffSourcesAtLoad()         // RIFF SOURCE ferry (2026-11-22, §8.2): a self/loop riff-source becomes OWN
        doc.normalizeEuclidFromAtLoad()          // EUCLID FROM ferry (2026-11-22, §3.2): a self/loop FROM becomes none
        doc.normalizeGridChanceAtLoad()          // GRID CHANCE (2026-11-22, §1.2): a preset that breaks "one axis per grid" keeps the rank array, resets the other
        return doc
    }

    // MARK: - file I/O (extension sandbox — thin FileManager calls, device-verified)

    /// The standalone app turns this on at launch: its Documents folder is visible in the Files app (`UIFileSharingEnabled`), so saved presets live there and can be backed up, copied and shared. The AU extension (its container is
    /// invisible whatever we do) and the unit tests keep Application Support.
    static var useDocumentsFolder = false
    private static var movedToDocuments = false
    /// Tests point this at a scratch folder; nil ⇒ the container's own.
    static var directoryOverride: URL?
    static var directory: URL {
        if let directoryOverride { return directoryOverride }
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Presets", isDirectory: true)
        guard useDocumentsFolder else {
            try? fm.createDirectory(at: appSupport, withIntermediateDirectories: true)
            return appSupport
        }
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Presets", isDirectory: true)
        try? fm.createDirectory(at: docs, withIntermediateDirectories: true)
        if !movedToDocuments { movedToDocuments = true; moveAll(from: appSupport, to: docs) }   // presets saved before the app moved to Documents come along, once
        return docs
    }
    /// Moves every preset file in `old` into `new` unless a preset of that name (either extension) is already there; returns how many moved.
    @discardableResult
    static func moveAll(from old: URL, to new: URL) -> Int {
        let fm = FileManager.default
        var n = 0
        for f in (try? fm.contentsOfDirectory(at: old, includingPropertiesForKeys: nil)) ?? [] where isPresetFile(f) {
            let target = new.appendingPathComponent(f.lastPathComponent), base = target.deletingPathExtension()
            let taken = [ext, legacyExt].contains { fm.fileExists(atPath: base.appendingPathExtension($0).path) }
            if !taken, (try? fm.moveItem(at: f, to: target)) != nil { n += 1 }
        }
        return n
    }
    /// Where a preset of this name is SAVED.
    static func fileURL(for name: String) -> URL {
        directory.appendingPathComponent(sanitize(name)).appendingPathExtension(ext)
    }
    private static func legacyURL(for name: String) -> URL {
        directory.appendingPathComponent(sanitize(name)).appendingPathExtension(legacyExt)
    }
    /// The file a preset of this name is READ from: the current extension wins, else the old one; nil when there is neither.
    static func existingURL(for name: String) -> URL? {
        [fileURL(for: name), legacyURL(for: name)].first { FileManager.default.fileExists(atPath: $0.path) }
    }

    @discardableResult
    static func save(_ doc: PluginState, as name: String) -> Bool {
        var doc = doc
        doc.reelView = nil                       // REEL PAGE §1.2: how the reel page was left is the session's, never a preset's
        guard let data = encode(doc) else { return false }
        guard (try? data.write(to: fileURL(for: name), options: .atomic)) != nil else { return false }
        try? FileManager.default.removeItem(at: legacyURL(for: name))   // only once the new file is safely written: it replaces the old one
        return true
    }
    static func load(_ name: String) -> PluginState? {
        guard let data = rawData(for: name) else { return nil }
        return decode(data)
    }
    /// The raw encoded document bytes for a preset — the SAME bytes fullState puts under its state key, so the
    /// host's `presetState(for:)` can hand them straight back to the fullState setter. nil if the file is missing.
    static func rawData(for name: String) -> Data? { existingURL(for: name).flatMap { try? Data(contentsOf: $0) } }
    static func delete(_ name: String) {
        for url in [fileURL(for: name), legacyURL(for: name)] { try? FileManager.default.removeItem(at: url) }   // both, or the old one would reappear
    }
    /// Whether a preset already exists under `name` (its SANITIZED filename) — the browser arms an overwrite confirm
    /// on it, so a save never silently clobbers a same-named (or same-sanitized, e.g. "My/Rig"↔"MyRig") preset.
    static func exists(_ name: String) -> Bool { existingURL(for: name) != nil }

    /// User preset names (no extension), case-insensitively sorted; a name held under both extensions is listed once.
    static func list() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return Set(files.filter(isPresetFile).map { $0.deletingPathExtension().lastPathComponent })
            .sorted {   // "Rig" and "rig" tie without case: fall back to the exact order, so the list (and the host's preset numbers) never shuffles
                let c = $0.localizedCaseInsensitiveCompare($1)
                return c == .orderedSame ? $0 < $1 : c == .orderedAscending
            }
    }
}
