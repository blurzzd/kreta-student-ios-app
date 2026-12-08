import Foundation

/// Wrapper storing a persisted domain snapshot and the timestamp when it was synced from KRÉTA.
public struct CachedSnapshot<Value: Codable & Sendable>: Codable, Sendable {
    public let value: Value
    public let savedAt: Date

    public init(value: Value, savedAt: Date = Date()) {
        self.value = value
        self.savedAt = savedAt
    }
}

/// Thread-safe disk cache storing authenticated student data across app launches, scoped by institute code.
/// Pairs an in-memory snapshot layer with protected on-disk JSON files so tab switches and
/// ViewModel hydrations never block on repeated disk reads or JSON decoding.
/// Files are protected using iOS Data Protection and excluded from iCloud backups.
/// All cached data is wiped immediately when the user explicitly signs out or switches schools.
public actor PersistentDataCache {
    private struct SyncMetadata: Codable {
        let lastSyncedAt: Date
    }

    private static let metadataFilename = "_sync_meta.json"

    private let rootDirectory: URL
    private let fileManager: FileManager
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    // In-memory hot cache to avoid redundant disk I/O and JSON decoding on repeated hydrations.
    private var memorySnapshots: [String: Any] = [:]
    private var cachedSyncDates: [String: Date] = [:]
    private var lastPersistedSyncDates: [String: Date] = [:]
    private var verifiedDirectories: Set<String> = []

    public init(rootDirectory: URL? = nil, fileManager: FileManager = .default) {
        self.fileManager = fileManager

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        if let rootDirectory {
            self.rootDirectory = rootDirectory
        } else {
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.urls(for: .cachesDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            self.rootDirectory = base.appendingPathComponent("KretaStudentCache", isDirectory: true)
        }
    }

    public func save<Value: Codable & Sendable>(
        _ value: Value,
        forKey key: String,
        instituteCode: String,
        now: Date = Date()
    ) {
        let snapshot = CachedSnapshot(value: value, savedAt: now)
        let memKey = memoryKey(instituteCode: instituteCode, key: key)
        memorySnapshots[memKey] = snapshot

        guard let dir = ensureInstituteDirectory(for: instituteCode) else { return }
        let fileURL = dir.appendingPathComponent("\(sanitizeFilename(key)).json", isDirectory: false)

        guard let data = try? encoder.encode(snapshot) else { return }
        try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])

        recordSyncTimestamp(now, for: instituteCode, in: dir)
    }

    public func loadSnapshot<Value: Codable & Sendable>(
        _ type: Value.Type,
        forKey key: String,
        instituteCode: String
    ) -> CachedSnapshot<Value>? {
        let memKey = memoryKey(instituteCode: instituteCode, key: key)
        if let inMemory = memorySnapshots[memKey] as? CachedSnapshot<Value> {
            return inMemory
        }

        let fileURL = instituteDirectoryURL(for: instituteCode)
            .appendingPathComponent("\(sanitizeFilename(key)).json", isDirectory: false)
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? decoder.decode(CachedSnapshot<Value>.self, from: data) else {
            return nil
        }
        memorySnapshots[memKey] = decoded
        return decoded
    }

    public func load<Value: Codable & Sendable>(
        _ type: Value.Type,
        forKey key: String,
        instituteCode: String
    ) -> Value? {
        loadSnapshot(type, forKey: key, instituteCode: instituteCode)?.value
    }

    public func lastSyncedAt(for instituteCode: String) -> Date? {
        let safeCode = sanitizeFilename(instituteCode)
        if let cached = cachedSyncDates[safeCode] {
            return cached
        }
        let metaURL = instituteDirectoryURL(for: instituteCode)
            .appendingPathComponent(Self.metadataFilename, isDirectory: false)
        guard let data = try? Data(contentsOf: metaURL),
              let meta = try? decoder.decode(SyncMetadata.self, from: data) else {
            return nil
        }
        cachedSyncDates[safeCode] = meta.lastSyncedAt
        lastPersistedSyncDates[safeCode] = meta.lastSyncedAt
        return meta.lastSyncedAt
    }

    public func hasAnyCachedData(for instituteCode: String) -> Bool {
        let prefix = "\(sanitizeFilename(instituteCode))::"
        if memorySnapshots.keys.contains(where: { $0.hasPrefix(prefix) }) {
            return true
        }
        let dir = instituteDirectoryURL(for: instituteCode)
        guard let contents = try? fileManager.contentsOfDirectory(atPath: dir.path) else {
            return false
        }
        return contents.contains { $0.hasSuffix(".json") && $0 != Self.metadataFilename }
    }

    /// Removes cached `subject_evaluations_<id>.json` files for subjects no longer returned by KRÉTA.
    public func pruneOrphanedSubjectEvaluations(keepingSubjectIDs validIDs: Set<Int>, for instituteCode: String) {
        let safeCode = sanitizeFilename(instituteCode)
        let validKeys = Set(validIDs.map { memoryKey(instituteCode: instituteCode, key: KretaCacheKey.subjectEvaluations(subjectId: $0)) })
        let prefix = "\(safeCode)::subject_evaluations_"
        for existingKey in memorySnapshots.keys where existingKey.hasPrefix(prefix) && !validKeys.contains(existingKey) {
            memorySnapshots.removeValue(forKey: existingKey)
        }

        let dir = instituteDirectoryURL(for: instituteCode)
        guard let urls = try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else {
            return
        }
        let validFilenames = Set(validIDs.map { "\(sanitizeFilename(KretaCacheKey.subjectEvaluations(subjectId: $0))).json" })
        for url in urls {
            let name = url.lastPathComponent
            if name.hasPrefix("subject_evaluations_") && name.hasSuffix(".json") && !validFilenames.contains(name) {
                try? fileManager.removeItem(at: url)
            }
        }
    }

    public func clear(for instituteCode: String) {
        let safeCode = sanitizeFilename(instituteCode)
        let prefix = "\(safeCode)::"
        memorySnapshots = memorySnapshots.filter { !$0.key.hasPrefix(prefix) }
        cachedSyncDates.removeValue(forKey: safeCode)
        lastPersistedSyncDates.removeValue(forKey: safeCode)
        verifiedDirectories.remove(safeCode)

        let dir = instituteDirectoryURL(for: instituteCode)
        try? fileManager.removeItem(at: dir)
    }

    public func clearAll() {
        memorySnapshots.removeAll()
        cachedSyncDates.removeAll()
        lastPersistedSyncDates.removeAll()
        verifiedDirectories.removeAll()
        try? fileManager.removeItem(at: rootDirectory)
    }

    // MARK: - Helpers

    private func memoryKey(instituteCode: String, key: String) -> String {
        "\(sanitizeFilename(instituteCode))::\(sanitizeFilename(key))"
    }

    private func instituteDirectoryURL(for instituteCode: String) -> URL {
        rootDirectory.appendingPathComponent(sanitizeFilename(instituteCode), isDirectory: true)
    }

    private func ensureInstituteDirectory(for instituteCode: String) -> URL? {
        let safeCode = sanitizeFilename(instituteCode)
        let dir = instituteDirectoryURL(for: instituteCode)
        if verifiedDirectories.contains(safeCode) {
            return dir
        }

        var root = rootDirectory
        if !fileManager.fileExists(atPath: root.path) {
            do {
                try fileManager.createDirectory(at: root, withIntermediateDirectories: true)
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try? root.setResourceValues(values)
            } catch {
                return nil
            }
        }

        if !fileManager.fileExists(atPath: dir.path) {
            do {
                try fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
            } catch {
                return nil
            }
        }
        verifiedDirectories.insert(safeCode)
        return dir
    }

    private func recordSyncTimestamp(_ date: Date, for instituteCode: String, in dir: URL) {
        let safeCode = sanitizeFilename(instituteCode)
        if let existing = cachedSyncDates[safeCode], existing > date {
            return
        }
        cachedSyncDates[safeCode] = date

        // Avoid hammering _sync_meta.json on disk during parallel burst saves (write at most once per 2s)
        if let lastDisk = lastPersistedSyncDates[safeCode],
           date.timeIntervalSince(lastDisk) < 2.0 {
            return
        }

        let metaURL = dir.appendingPathComponent(Self.metadataFilename, isDirectory: false)
        guard let data = try? encoder.encode(SyncMetadata(lastSyncedAt: date)) else { return }
        try? data.write(to: metaURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        lastPersistedSyncDates[safeCode] = date
    }

    private func sanitizeFilename(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "_" }
        let result = String(cleaned)
        return result.isEmpty ? "default" : result
    }
}
