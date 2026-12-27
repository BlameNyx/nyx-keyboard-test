import Foundation

/// A ready text. The app writes the list, the keyboard only reads it, so it also works without Full Access.
struct Snippet: Codable, Identifiable, Equatable {
    var id = UUID()
    /// The short name in front.
    var name: String
    var text: String

    static let first = [
        Snippet(name: "omw", text: "On my way, 10 minutes"),
        Snippet(name: "ty", text: "תודה רבה!"),
        Snippet(name: "brb", text: "Give me five, be right back"),
        Snippet(name: "ok", text: "סגור, מתאים לי"),
    ]
}

extension Shelf {
    private static let snippets = "snippets.json"

    /// The first ones until the app has saved a list, even an empty one.
    func loadSnippets() -> [Snippet] {
        guard let text = try? read(Self.snippets), let list = try? JSONDecoder().decode([Snippet].self, from: Data(text.utf8)) else { return Snippet.first }
        return list
    }

    func save(_ snippets: [Snippet]) throws {
        try write(String(decoding: JSONEncoder().encode(snippets), as: UTF8.self), Self.snippets)
    }
}
