import Foundation

/// Finds what a typed word was meant to be. No UIKit in here, so tools/words-test.sh can try it without a phone.
final class Speller {
    struct Answer: Equatable {
        /// What space should put in its place.
        var fix: String?
        /// Words to offer, the best one first. The fix isn't among them.
        var others: [String] = []
        /// In the word list for certain, so not just somebody's name.
        var isListed = false
    }

    private let lexicon: Lexicon
    private let isHebrew: Bool
    /// What it costs to have hit one letter instead of another.
    private var swap: [[Int]]
    private let hyphen: UInt8, quote: UInt8
    private static let none = 10_000

    init(_ lexicon: Lexicon, isHebrew: Bool) {
        // The letters as they lie on the keys in Layout.swift, with where each row starts, in keys.
        let rows = isHebrew ? [("קראטוןםפ", 0.5), ("שדגכעיחלךף", 0), ("זסבהנמצתץ", 0.5)] : [("qwertyuiop", 0), ("asdfghjkl", 0.5), ("zxcvbnm", 1.5)]
        self.lexicon = lexicon
        self.isHebrew = isHebrew
        hyphen = lexicon.encode("'")![0]
        quote = isHebrew ? lexicon.encode("\"")![0] : 0 // no letter has 0
        var place: [UInt8: (x: Double, y: Double)] = [:]
        for (y, row) in rows.enumerated() {
            for (x, letter) in row.0.enumerated() { place[lexicon.encode(String(letter))![0]] = (row.1 + Double(x), Double(y) * 1.32) }
        }
        let count = lexicon.letters.count + 1
        swap = Array(repeating: Array(repeating: 85, count: count), count: count)
        for (a, p) in place {
            for (b, q) in place { swap[Int(a)][Int(b)] = a == b ? 0 : hypot(p.x - q.x, p.y - q.y) < 1.55 ? 42 : 72 }
        }
        // Letters that sound the same get mixed up, and a final letter gets forgotten.
        let alike = isHebrew ? ["אע", "אה", "טת", "כק", "חכ", "בו", "שס", "כך", "מם", "נן", "פף", "צץ"] : ["ae", "ei", "ao", "sc", "ck", "sz", "iy"]
        for pair in alike {
            let codes = lexicon.encode(pair)!.map(Int.init), isFinal = isHebrew && "ךםןףץ".contains(pair.last!)
            for (a, b) in [(codes[0], codes[1]), (codes[1], codes[0])] { swap[a][b] = min(swap[a][b], isFinal ? 25 : 48) }
        }
    }

    // MARK: Words that are fine as they are

    /// These are words too, but nobody means them.
    private static let contractions: [String: String] = {
        var all = ["im": "I'm", "ive": "I've", "ill": "", "thats": "that's", "whats": "what's", "theres": "there's", "heres": "here's",
                   "youre": "you're", "theyre": "they're", "youve": "you've", "theyve": "they've", "weve": "we've", "youll": "you'll",
                   "theyll": "they'll", "itll": "it'll", "youd": "you'd", "theyd": "they'd", "hes": "he's", "shes": "she's", "wheres": "where's",
                   "whos": "who's", "howd": "how'd", "yall": "y'all"]
        all["ill"] = nil // a word of its own, like well, were, its, id and lets
        for verb in ["do", "ca", "wo", "is", "are", "did", "does", "could", "would", "should", "have", "has", "had", "was", "were"] {
            all[verb + "nt"] = verb + "n't"
        }
        return all
    }()

    private static let slang: Set<String> = ["היוש", "מהה", "ביוש", "סטלן", "חרפן", "וואי", "אשכרה", "nyx", "nyxlight", "bruh", "tysm", "lmfao", "tbh", "ngl", "imo", "rn", "smh"]

    /// Hebrew glues small words to the front: ושהבית is ו, ש, ה and בית.
    private lazy var glue = Set(isHebrew ? lexicon.encode("משהוכלב")! : [])

    /// The word without one, two or three glued letters.
    private func bare(_ codes: [UInt8]) -> [[UInt8]] {
        guard isHebrew else { return [] }
        var result: [[UInt8]] = []
        for i in 0 ..< max(0, min(3, codes.count - 2)) {
            guard glue.contains(codes[i]), i == 0 || codes[i] != codes[i - 1] else { break }
            result.append(Array(codes[(i + 1)...]))
        }
        return result
    }

    // MARK: The search

    /// `own` are the person's own words, in small letters: names, and what they took back before.
    func answer(_ typed: String, own: Set<String> = []) -> Answer {
        let lower = typed.lowercased()
        guard typed.count <= Lexicon.longest - 2, let codes = lexicon.encode(typed), codes.contains(where: { $0 != hyphen }) else { return Answer() }
        let n = codes.count
        if !isHebrew, let full = Speller.contractions[lower], !own.contains(lower) {
            return Answer(fix: Speller.shape(full, like: typed))
        }

        // The usual table for how far two words are apart, with a row for each letter of the word that's passed by.
        let limit = n <= 3 ? 60 : n <= 5 ? 95 : 125
        let width = n + 1, first = 15 // a wrong first letter is rare
        var rows = [Int](repeating: 0, count: (Lexicon.longest + 2) * width)
        for i in 0 ... n { rows[i] = i * 45 }
        /// The least it costs to have typed only the start of the word, for each number of its letters.
        var start = [Int](repeating: Speller.none, count: Lexicon.longest + 2)
        /// From this many letters on, the word is too far off.
        var dead = Int.max
        var current = [UInt8](repeating: 0, count: Lexicon.longest + 2)
        var exact: (common: Int, flags: Lexicon.Flags)?
        /// How common the word without its glued letters is. More of them make it less likely.
        var glued = 0
        let bares = bare(codes)
        var near = Best(6), longer = Best(8)
        /// The best of the much longer words that start exactly like this.
        var ahead = 0

        lexicon.each { word in
            let length = word.codes.count
            if dead <= word.shared, start[dead] > limit { return }
            var depth = word.shared
            if dead > word.shared { dead = .max }
            while depth < length {
                let letter = word.codes[depth]
                current[depth] = letter
                depth += 1
                start[depth] = start[depth - 1]
                if dead < depth { continue }
                let row = depth * width, up = row - width
                let isTwin = depth > 1 && current[depth - 2] == letter
                // Not typed at all. An apostrophe is easily left out, and so is one of two the same.
                let missing = letter == hyphen ? 12 : isTwin ? 18 : 48
                rows[row] = rows[up] + missing + (depth == 1 ? first : 0)
                var least = rows[row]
                for i in 1 ... n {
                    let hit = codes[i - 1]
                    var cost = rows[up + i - 1] + (hit == letter ? 0 : swap[Int(letter)][Int(hit)] + (depth == 1 ? first : 0))
                    cost = min(cost, rows[up + i] + missing + (depth == 1 && i == 1 ? first : 0))
                    // One too many: the same one twice, a neighbor that came along, or any other.
                    let isSame = i > 1 && codes[i - 2] == hit
                    cost = min(cost, rows[row + i - 1] + (isSame ? 30 : swap[Int(letter)][Int(hit)] <= 48 ? 40 : 55))
                    if depth > 1, i > 1, hit == current[depth - 2], codes[i - 2] == letter, hit != letter { cost = min(cost, rows[up - width + i - 2] + 40) }
                    rows[row + i] = cost
                    least = min(least, cost)
                }
                start[depth] = min(start[depth], rows[row + n])
                if least > limit { dead = depth }
            }
            let cost = dead <= length ? Speller.none : rows[length * width + n]
            if cost == 0 { exact = (word.common, word.flags) }
            if word.common >= 75, let i = bares.firstIndex(where: { $0.count == length && $0.elementsEqual(word.codes) }) { glued = max(glued, word.common - 10 * i) }
            if word.flags.contains(.never) || word.common < 50 { return }
            if cost > 0, cost <= limit { near.add(word, word.common - cost - (word.flags.contains(.sure) ? 0 : 25)) }
            if length > n, start[length] <= min(limit, 50) {
                let score = word.common - start[length] - 8 - 2 * min(length - n, 6) - (word.flags.contains(.sure) ? 0 : 25)
                longer.add(word, score)
                if start[length] == 0, length >= n + 3 { ahead = max(ahead, score) }
            }
        }

        // How likely is it that this was meant just as it is?
        let isOwn = own.contains(lower)
        // A Hebrew word can't end like that.
        let isShort = isHebrew && codes.dropLast().contains(quote) // אח״כ
        let isUnfinished = isHebrew && n >= 3 && !isShort && "כמנצ".contains(lower.last!)
        let isKnown = isOwn || Speller.slang.contains(lower) || !isUnfinished && (isShort || exact.map { $0.flags.contains(.sure) || $0.common >= 90 } == true || glued >= 110)
        let isDrawnOut = n >= 3 && codes.suffix(3).allSatisfy { $0 == codes[n - 1] } // heyyy
        // The lists come from what people really type, so they hold the usual typos too. In English a dictionary tells those apart,
        // in Hebrew a rare word may well be right, so there it takes a much better one to replace it.
        let stays = isUnfinished ? 0 : exact.map { $0.common + (isHebrew ? 10 : $0.common >= 95 ? -12 : -50) } ?? max(8, glued - 35)

        var result = Answer(isListed: exact?.flags.contains(.sure) == true)
        if isKnown {
            if !isOwn, let flags = exact?.flags, !flags.isDisjoint(with: [.capital, .capitals]) {
                let shaped = Speller.shape(show(codes, flags), like: typed)
                if shaped != typed { result.fix = shaped }
            }
        } else if n >= 3, !isDrawnOut, let best = near.words.first, best.score > stays + 12,
                  best.score >= ahead { // or else it's more likely not finished yet, like tomo
            result.fix = Speller.shape(show(best.codes, best.flags), like: typed)
        }
        var seen: Set<String> = [lower, result.fix?.lowercased() ?? ""]
        // While the word is right so far, how it can go on matters more than what it looks like.
        let offers = (isKnown ? longer.words.filter { $0.common >= 80 } + near.words.filter { n >= 3 && $0.score > 75 } : (near.words + longer.words).sorted { $0.score > $1.score })
        for offer in offers where result.others.count < 3 {
            let text = Speller.shape(show(offer.codes, offer.flags), like: typed)
            if seen.insert(text.lowercased()).inserted { result.others.append(text) }
        }
        return result
    }

    private func show(_ codes: [UInt8], _ flags: Lexicon.Flags) -> String {
        let text = lexicon.decode(codes)
        if flags.contains(.capitals) { return text.uppercased() }
        return flags.contains(.capital) ? text.prefix(1).uppercased() + text.dropFirst() : text
    }

    /// With the capitals of what was typed.
    static func shape(_ text: String, like typed: String) -> String {
        if typed.count > 1, typed == typed.uppercased(), typed != typed.lowercased() { return text.uppercased() }
        guard typed.first?.isUppercase == true else { return text }
        return text.prefix(1).uppercased() + text.dropFirst()
    }
}

/// The few best words of a search.
private struct Best {
    var words: [(codes: [UInt8], flags: Lexicon.Flags, common: Int, score: Int)] = []
    let count: Int

    init(_ count: Int) { self.count = count }

    mutating func add(_ word: Lexicon.Entry, _ score: Int) {
        if words.count == count, score <= words[count - 1].score { return }
        let at = words.firstIndex { $0.score < score } ?? words.count
        words.insert((Array(word.codes), word.flags, word.common, score), at: at)
        if words.count > count { words.removeLast() }
    }
}
