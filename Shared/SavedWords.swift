import Foundation

/// The words that autocorrect leaves alone, each with when it was saved, in seconds since 1970.
/// The keyboard owns the list and copies it here when it has Full Access. The app only says what to remove,
/// and the keyboard can read that without Full Access.
extension Shelf {
    private static let saved = "saved-words.json", removed = "removed-words.json"

    private func load(_ name: String) -> [String: Double] {
        guard let text = try? read(name) else { return [:] }
        return (try? JSONDecoder().decode([String: Double].self, from: Data(text.utf8))) ?? [:]
    }

    private func save(_ words: [String: Double], _ name: String) throws {
        try write(String(decoding: JSONEncoder().encode(words), as: UTF8.self), name)
    }

    func publish(_ words: [String: Double]) throws { try save(words, Self.saved) }

    /// Without the ones that were removed after they were saved. Saving one again later brings it back.
    func withoutRemoved(_ words: [String: Double]) -> [String: Double] {
        let gone = load(Self.removed)
        return words.filter { word, time in gone[word].map { $0 < time } ?? true }
    }

    /// For the app, the newest first.
    var savedWords: [String] {
        withoutRemoved(load(Self.saved)).sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    func remove(_ words: [String]) throws {
        var gone = load(Self.removed)
        for word in words { gone[word] = Date().timeIntervalSince1970 }
        try save(gone, Self.removed)
    }
}
