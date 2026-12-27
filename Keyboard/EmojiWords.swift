import Foundation

/// Finds emoji by their names and keywords, in English and Hebrew at the same time.
struct EmojiWords {
    /// `text` is "#name|keyword|keyword#name|keyword#", English first, in lower case.
    private struct Entry { let emoji: String, text: [UInt8] }
    private let entries: [Entry]
    /// What people send most goes first when the words fit about as well. The order is a rough one.
    static let common = """
        😂 ❤️ 🤣 👍 😭 🙏 😘 🥰 😍 😊 🎉 😁 💕 🥺 😅 🔥 ☺️ 🤦 🤷 🙄 😆 🤗 😉 🎂 🤔 👏 🙂 😳 🥳 😎 👌 💜 😔 💪 ✨ 💖 👀 😋 😏 😢 👉 💗 😩 💯 🌹 💞 🎈 💙 \
        😃 😡 💐 😜 🙈 🤞 😄 🤤 🙌 🤪 ❣️ 😀 💋 💀 👇 💔 😌 💓 🤩 🙃 😬 😱 😴 🤭 😐 😒 😇 🌸 😈 🎶 ✌️ 🎊 🥵 😞 💚 ☀️ 🖤 💰 👑 🎁 💩 ✅ 👋 🤮 😤 🤢 🌟 🌈 💛 🤯 💃 🤬
        """.split(separator: " ").map(String.init)
    private static let loved = Dictionary(uniqueKeysWithValues: common.enumerated().map { ($1, $0) })

    init(_ file: String) {
        entries = file.split(separator: "\n").compactMap { line in
            let parts = line.split(separator: "\t")
            return parts.count == 2 ? Entry(emoji: String(parts[0]), text: Array(parts[1].utf8)) : nil
        }
    }

    static func load() -> EmojiWords {
        let file = Bundle.main.url(forResource: "EmojiWords", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        return EmojiWords(file ?? "")
    }

    /// The best ones first.
    func find(_ question: String, most: Int = 40) -> [String] {
        let words = question.lowercased().split(separator: " ").map { Array($0.utf8) }
        guard !words.isEmpty else { return [] }
        let whole = Array(words.joined(separator: [32]))
        let found = entries.compactMap { entry -> (emoji: String, rank: Int)? in
            if let rank = Self.rank(whole, in: entry.text) { return (entry.emoji, rank) }
            guard words.count > 1 else { return nil }
            var sum = 5
            for word in words {
                guard let rank = Self.rank(word, in: entry.text) else { return nil }
                sum += rank
            }
            return (entry.emoji, sum)
        }
        return found.enumerated().map { place, item in
            // Equals stay in Unicode's order.
            let love = Self.loved[item.emoji]
            return (emoji: item.emoji, rank: item.rank * 2 - (love == nil ? 0 : 3), place: love ?? 1000 + place)
        }.sorted { ($0.rank, $0.place) < ($1.rank, $1.place) }.prefix(most).map(\.emoji)
    }

    /// 0 for the whole name, 1 for a whole keyword, 2 and 3 for how they start, 4 for how a word in them starts.
    private static func rank(_ word: [UInt8], in text: [UInt8]) -> Int? {
        let hash = UInt8(ascii: "#"), bar = UInt8(ascii: "|")
        var best: Int?
        var i = 1
        while i + word.count < text.count {
            defer { i += 1 }
            guard text[i] == word[0] else { continue }
            let last = text[i - 1]
            guard last == hash || last == bar || last == 32, text[i ..< i + word.count].elementsEqual(word) else { continue }
            let next = text[i + word.count], isWhole = next == hash || next == bar
            let rank = last == 32 ? 4 : (isWhole ? 0 : 2) + (last == hash ? 0 : 1)
            if rank == 0 { return 0 }
            best = min(best ?? rank, rank)
        }
        return best
    }
}

/// Skin tones, from 0 for the plain yellow to 5 for the darkest.
enum Tone {
    static let all = 0 ... 5
    private static let first: UInt32 = 0x1F3FB
    private static let look: Unicode.Scalar = "\u{FE0F}", joiner: Unicode.Scalar = "\u{200D}", hands: Unicode.Scalar = "🤝"

    /// The emoji without its tone, to compare with. Not for typing: a mark that some need is gone too.
    static func bare(_ emoji: String) -> String {
        String(String.UnicodeScalarView(emoji.unicodeScalars.filter { $0 != look && !(first ..< first + 5).contains($0.value) }))
    }

    /// Families have no tones in Unicode, although each person in them does.
    static func has(_ emoji: String) -> Bool {
        let parts = Array(emoji.unicodeScalars)
        guard parts.contains(where: { $0.properties.isEmojiModifierBase }) else { return false }
        return !(parts.contains("👪") || parts.contains(joiner) && parts.contains { "👦👧🧒".unicodeScalars.contains($0) })
    }

    /// Give it the plain emoji.
    static func wear(_ emoji: String, _ tone: Int) -> String {
        guard tone > 0, has(emoji), let color = Unicode.Scalar(first + UInt32(tone) - 1) else { return emoji }
        let parts = Array(emoji.unicodeScalars), isJoined = parts.contains(joiner)
        var new = String.UnicodeScalarView()
        var wasBase = false
        for part in parts {
            if wasBase, part == look { continue }
            new.append(part)
            // Between two people the hands stay plain.
            wasBase = part.properties.isEmojiModifierBase && !(isJoined && part == hands)
            if wasBase { new.append(color) }
        }
        return String(new)
    }
}
