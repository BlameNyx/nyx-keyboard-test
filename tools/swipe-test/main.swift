import Foundation

// tools/swipe-test.sh runs this. It draws words like a finger would, more or less neatly, and counts how many come back.
let folder = CommandLine.arguments[1]
struct Dice: RandomNumberGenerator { var seed: UInt64; mutating func next() -> UInt64 { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return seed ^ (seed >> 31) } }
typealias Place = Swiper.Place

/// As in Layout.swift, in widths of a key.
let rows: [String: [(String, Float)]] = [
    "en": [("qwertyuiop", 0), ("asdfghjkl", 0.5), ("zxcvbnm", 1.5)],
    "he": [("קראטוןםפ", 0.5), ("שדגכעיחלךף", 0), ("זסבהנמצתץ", 0.5)]]
func keys(_ language: String) -> [Character: Place] {
    var all: [Character: Place] = [:]
    for (y, row) in rows[language]!.enumerated() { for (x, letter) in row.0.enumerated() { all[letter] = Place(row.1 + Float(x), Float(y) * 56 / 42.32) } }
    return all
}

func draw(_ word: String, _ keys: [Character: Place], sloppy: Float, _ dice: inout Dice) -> [Place] {
    func noise(_ size: Float) -> Place {
        func one() -> Float { (-2 * log(Float.random(in: 0.0001 ... 1, using: &dice))).squareRoot() * cos(2 * .pi * Float.random(in: 0 ... 1, using: &dice)) }
        return Place(one(), one()) * size
    }
    let shift = noise(sloppy * 0.4) // the whole hand
    var stops: [Place] = []
    for letter in word { if let place = keys[letter] { stops.append(place + shift + noise(sloppy)) } }
    var line: [Place] = []
    for (a, b) in zip(stops, stops.dropFirst()) {
        let bend = noise(sloppy * 0.5), long = ((b - a) * (b - a)).sum().squareRoot(), parts = max(Int(long / 0.05), 1)
        for i in 0 ..< parts { let t = Float(i) / Float(parts); line.append(a + (b - a) * t + bend * (4 * t * (1 - t)) * min(long / 3, 1)) }
    }
    line.append(stops.last!)
    // A finger cuts the corners.
    let reach = Int(sloppy * 40)
    return line.indices.map { i in
        let r = min(reach, i, line.count - 1 - i)
        return line[(i - r) ... (i + r)].reduce(Place(), +) / Float(2 * r + 1)
    }
}

var passed = true
for language in ["en", "he"] {
    let lexicon = Lexicon(language, file: URL(fileURLWithPath: "\(folder)/Keyboard/Words/\(language).words"))!
    let keys = keys(language), swiper = Swiper(lexicon, keys: keys)
    if CommandLine.arguments.count > 2 {
        let v = CommandLine.arguments[2].split(separator: ",").map { Float($0)! }
        swiper.tuning = .init(line: v[0], letter: v[1], end: v[2], common: v[3], unsure: v[4])
    }
    var all: [(word: String, common: Int)] = []
    lexicon.each { if $0.common >= 85, $0.flags.contains(.sure), !$0.flags.contains(.never) { all.append((lexicon.decode($0.codes), $0.common)) } }
    // Too short to be a swipe: those are tapped.
    all = all.filter { entry in
        let places = entry.word.compactMap { keys[$0] }
        guard let first = places.first else { return false }
        return places.contains { (($0 - first) * ($0 - first)).sum() > 2.25 }
    }
    var sums: [Double] = [], sum = 0.0
    for entry in all { sum += pow(10, Double(entry.common) / 25); sums.append(sum) }
    var dice = Dice(seed: 11)
    for (name, sloppy) in [("neat", Float(0.15)), ("normal", 0.27), ("sloppy", 0.4)] {
        for isEveryday in [true, false] {
            var first = 0, among = 0, missed: [String] = [], times: [Double] = []
            let count = 300
            for _ in 0 ..< count {
                let word: String
                if isEveryday {
                    let at = Double.random(in: 0 ..< sum, using: &dice)
                    var low = 0, high = sums.count - 1
                    while low < high { let mid = (low + high) / 2; if sums[mid] > at { high = mid } else { low = mid + 1 } }
                    word = all[low].word
                } else { word = all.randomElement(using: &dice)!.word }
                let path = draw(word, keys, sloppy: sloppy, &dice), start = Date()
                let found = swiper.words(along: path).map { lexicon.decode($0.codes) }
                times.append(Date().timeIntervalSince(start) * 1000)
                if found.first == word { first += 1 } else if found.prefix(3).contains(word) { among += 1 }
                if found.first != word { missed.append("\(word)→\(found.first ?? "-")") }
            }
            times.sort()
            let right = first * 100 / count
            print(language, name, isEveryday ? "everyday" : "any word", "right \(right)%, offered \(among * 100 / count)%",
                  String(format: "%.1f ms, slowest %.1f", times[count / 2], times[count - 1]), sloppy < 0.3 && sloppy > 0.2 ? missed.prefix(18).joined(separator: " ") : "")
            if name == "neat", isEveryday, right < 85 { passed = false }
        }
    }
}
exit(passed ? 0 : 1)
