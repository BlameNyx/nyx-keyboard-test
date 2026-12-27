import Foundation

/// The words of one language, as tools/words.py packed them. The file stays on disk and is only looked into, so it takes little memory.
final class Lexicon {
    struct Flags: OptionSet {
        let rawValue: UInt8
        static let capital = Flags(rawValue: 1), capitals = Flags(rawValue: 2)
        /// A real word for certain, and not just something people type.
        static let sure = Flags(rawValue: 4)
        /// Never offered.
        static let never = Flags(rawValue: 8)
    }

    /// A word while it is passed by. `codes` only holds during that moment.
    struct Entry {
        let codes: UnsafeBufferPointer<UInt8>
        /// How many letters are the same as in the word before it. Work on those can be used again.
        let shared: Int
        /// Zipf scale x 25: 100 is rare, 150 is common, 190 is "the".
        let common: Int
        let flags: Flags
    }

    static let longest = 24
    let letters: [Character]
    private let codes: [Character: UInt8]
    private let data: Data

    init?(_ language: String, in bundle: Bundle = .main) {
        guard let url = bundle.url(forResource: language, withExtension: "words") else { return nil }
        guard let made = Lexicon(language, file: url) else { return nil }
        (letters, codes, data) = (made.letters, made.codes, made.data)
    }

    init?(_ language: String, file: URL) {
        guard let data = try? Data(contentsOf: file, options: .alwaysMapped) else { return nil }
        self.data = data
        letters = Array(language == "he" ? "אבגדהוזחטיךכלםמןנסעףפץצקרשת'\"" : "abcdefghijklmnopqrstuvwxyz'")
        codes = Dictionary(uniqueKeysWithValues: letters.enumerated().map { ($1, UInt8($0 + 1)) })
    }

    /// Nil if a letter isn't of this language.
    func encode(_ word: String) -> [UInt8]? {
        var result: [UInt8] = []
        for letter in word.lowercased() {
            let plain: Character = switch letter { case "’", "‘", "׳": "'"; case "״", "”", "“": "\""; default: letter }
            guard let code = codes[plain] else { return nil }
            result.append(code)
        }
        return result
    }

    func decode(_ codes: some Sequence<UInt8>) -> String { String(codes.map { letters[Int($0) - 1] }) }

    /// Goes past every word, in the order of their codes.
    func each(_ look: (Entry) -> Void) {
        withUnsafeTemporaryAllocation(of: UInt8.self, capacity: Lexicon.longest + 1) { word in
            data.withUnsafeBytes { bytes in
                var at = 0
                while at + 4 <= bytes.count {
                    let shared = Int(bytes[at]), more = Int(bytes[at + 1])
                    guard shared + more <= Lexicon.longest, at + 4 + more <= bytes.count else { return }
                    for i in 0 ..< more { word[shared + i] = bytes[at + 4 + i] }
                    look(Entry(codes: UnsafeBufferPointer(start: word.baseAddress, count: shared + more), shared: shared,
                               common: Int(bytes[at + 2]), flags: Flags(rawValue: bytes[at + 3])))
                    at += 4 + more
                }
            }
        }
    }
}
