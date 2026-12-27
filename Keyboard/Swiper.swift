import Foundation

/// Finds the words that a finger may have drawn across the letters. No UIKit in here, so tools/swipe-test.sh can try it without a phone.
///
/// Every word is a line from letter to letter. The finger's line is cut into even steps, and each step has to lie near the piece between
/// two letters of the word, in their order, with a step near each letter. What that costs, against how common the word is, makes the score.
final class Swiper {
    /// In widths of a key, sideways and down.
    typealias Place = SIMD2<Float>

    struct Tuning {
        /// How much a step costs that's one key away from the word's line, a letter that's one key away from the finger's, and the same for
        /// the first and the last letter. Those two are hit best.
        var line: Float = 1.6, letter: Float = 3, end: Float = 4
        /// What one point of `Lexicon.Entry.common` is worth.
        var common: Float = 0.07
        /// For what's only something people type, and maybe not a word.
        var unsure: Float = 1.8
    }

    private static let step: Float = 0.35, most = 100
    /// Rarer than this only makes trouble.
    private static let rarest = 62
    private let lexicon: Lexicon
    /// Where each letter's key is, by code. An apostrophe has no key: it comes by itself.
    private let places: [Place?]
    var tuning = Tuning()

    init(_ lexicon: Lexicon, keys: [Character: Place]) {
        self.lexicon = lexicon
        places = [nil] + lexicon.letters.map { keys[$0] }
    }

    /// The best words first, in small letters unless they're written otherwise. `own` are the person's own words, in small letters.
    func words(along path: [Place], own: Set<String> = [], count: Int = 4) -> [(codes: [UInt8], flags: Lexicon.Flags)] {
        let steps = Swiper.even(path), n = steps.count
        guard n > 1 else { return [] }
        let kinds = places.count, tuning = tuning
        // How far each step is from each letter, and from each line between two letters.
        var hits = [Float](repeating: .infinity, count: kinds * n)
        var lines = [Float](repeating: .infinity, count: kinds * kinds * n)
        for a in 1 ..< kinds {
            guard let from = places[a] else { continue }
            for i in 0 ..< n { hits[a * n + i] = Swiper.square(steps[i] - from) }
            for b in 1 ..< kinds {
                guard let to = places[b] else { continue }
                let way = to - from, long = max(Swiper.square(way), 1e-6)
                for i in 0 ..< n {
                    let along = min(max(((steps[i] - from) * way).sum() / long, 0), 1)
                    lines[(a * kinds + b) * n + i] = Swiper.square(steps[i] - from - along * way) * tuning.line
                }
            }
        }

        var best: [(codes: [UInt8], flags: Lexicon.Flags, score: Float)] = []
        /// For each number of letters: the least cost with the last of them at step i, and everything before it explained.
        var rows = [Float](repeating: .infinity, count: (Lexicon.longest + 2) * n)
        /// The last letter with a key among the first so many, and the least of its row.
        var lasts = [Int](repeating: 0, count: Lexicon.longest + 2)
        var leasts = [Float](repeating: 0, count: Lexicon.longest + 2)
        /// From this many letters on, the word can't get into the best anymore.
        var dead = Int.max

        rows.withUnsafeMutableBufferPointer { rows in hits.withUnsafeBufferPointer { hits in lines.withUnsafeBufferPointer { lines in
            func look(_ word: Lexicon.Entry) {
                let length = word.codes.count
                let bar = best.count == count ? best[count - 1].score : -Float.infinity
                if dead <= word.shared { return }
                dead = .max
                var depth = word.shared
                while depth < length {
                    let letter = Int(word.codes[depth]), last = lasts[depth]
                    let up = depth * n, row = up + n
                    depth += 1
                    if places[letter] == nil || letter == last { // an apostrophe, or the same one twice
                        for i in 0 ..< n { rows[row + i] = rows[up + i] }
                        lasts[depth] = last
                        leasts[depth] = leasts[depth - 1]
                        continue
                    }
                    lasts[depth] = letter
                    var least = Float.infinity
                    if last == 0 {
                        for i in 0 ..< n { rows[row + i] = .infinity }
                        least = hits[letter * n] * tuning.end
                        rows[row] = least
                    } else {
                        var run = Float.infinity
                        let line = (last * kinds + letter) * n, hit = letter * n
                        for i in 0 ..< n {
                            let cost = min(run, rows[up + i]) + hits[hit + i] * tuning.letter
                            rows[row + i] = cost
                            least = min(least, cost)
                            if i + 1 < n { run = min(run, rows[up + i]) + lines[line + i + 1] }
                        }
                    }
                    leasts[depth] = least
                    // Not even the most common word of all could still make it.
                    if 190 * tuning.common - least < bar { dead = depth; return }
                }
                guard word.common >= Swiper.rarest, !word.flags.contains(.never), length > 1 else { return }
                let last = lasts[length]
                var score = Float(word.common) * tuning.common - rows[length * n + n - 1] - hits[last * n + n - 1] * (tuning.end - tuning.letter)
                if !word.flags.contains(.sure) { score -= tuning.unsure }
                guard score > bar, score > -1000 else { return }
                let codes = Array(word.codes)
                if let same = best.firstIndex(where: { $0.codes == codes }) {
                    if best[same].score >= score { return }
                    best.remove(at: same)
                }
                best.insert((codes, word.flags, score), at: best.firstIndex { $0.score < score } ?? best.count)
                if best.count > count { best.removeLast() }
            }
            for word in own {
                guard let codes = lexicon.encode(word), codes.count <= Lexicon.longest else { continue }
                dead = .max
                codes.withUnsafeBufferPointer { look(.init(codes: $0, shared: 0, common: 110, flags: .sure)) }
            }
            dead = .max
            lexicon.each(look)
        } } }
        // Too far off to be meant.
        guard let first = best.first, first.score > -Float(n) * 0.35 - 6 else { return [] }
        return best.map { ($0.codes, $0.flags) }
    }

    private static func square(_ way: Place) -> Float { (way * way).sum() }

    /// The same line in steps of the same length, so that a slow finger counts no more than a fast one.
    static func even(_ path: [Place]) -> [Place] {
        guard let first = path.first else { return [] }
        let long = zip(path, path.dropFirst()).reduce(Float(0)) { $0 + square($1.1 - $1.0).squareRoot() }
        let count = min(max(Int((long / step).rounded()), 1), most), size = long / Float(count)
        var result = [first], left = size
        for (a, b) in zip(path, path.dropFirst()) {
            let part = square(b - a).squareRoot()
            var at: Float = 0
            while part - at >= left, result.count < count {
                at += left
                result.append(a + (b - a) * (at / part))
                left = size
            }
            left -= part - at
        }
        result.append(path.last!)
        return result
    }
}
