import Foundation

/// Lightweight thread-safe in-memory response cache with TTL for offline resilience and fast tab switching.
public actor ResponseCache {
    private struct Entry {
        let data: Data
        let storedAt: Date
    }

    private var storage: [String: Entry] = [:]

    public init() {}

    public func get(key: String, maxAge: TimeInterval) -> Data? {
        guard let entry = storage[key] else { return nil }
        if Date().timeIntervalSince(entry.storedAt) > maxAge {
            storage.removeValue(forKey: key)
            return nil
        }
        return entry.data
    }

    public func set(_ data: Data, forKey key: String) {
        storage[key] = Entry(data: data, storedAt: Date())
    }

    public func clearAll() {
        storage.removeAll()
    }
}
