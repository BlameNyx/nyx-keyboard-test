import Foundation

// tools/words-test.sh runs this. Each line of cases.txt: what gets typed, and what it should become if that's something else.
let folder = CommandLine.arguments[1]
func speller(_ language: String) -> Speller {
    Speller(Lexicon(language, file: URL(fileURLWithPath: "\(folder)/Keyboard/Words/\(language).words"))!, isHebrew: language == "he")
}
let english = speller("en"), hebrew = speller("he")
func answer(_ typed: String) -> Speller.Answer { (typed.unicodeScalars.contains { $0.value > 0x590 } ? hebrew : english).answer(typed, own: ["yehonatan"]) }

var wrong = 0
struct Dice: RandomNumberGenerator { var seed: UInt64 = 7; mutating func next() -> UInt64 { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return seed ^ (seed >> 31) } }
var dice = Dice()
for line in try String(contentsOfFile: "\(folder)/tools/words-test/cases.txt", encoding: .utf8).split(separator: "\n") {
    let parts = line.split(separator: " ").map(String.init), result = answer(parts[0]), got = result.fix ?? parts[0]
    if got != parts.last! { wrong += 1; print("WRONG \(parts[0]) became \(got), not \(parts.last!)") }
}

// Whatever gets typed, it may not crash: every length, with doubles, quotes and glued letters.
let start = Date()
for (speller, letters) in [(english, "etaoinshrq'"), (hebrew, "והבלמשכאיםץ'\"")] {
    for letter in letters { _ = speller.answer(String(letter)); _ = speller.answer(String(letter), own: [String(letter)]) }
    for length in 1 ... 30 { for _ in 0 ..< 12 { _ = speller.answer(String((0 ..< length).map { _ in letters.randomElement(using: &dice)! })) } }
}
if english.answer("tomo") != Speller.Answer(fix: nil, others: english.answer("tomo").others) || english.answer("tomo").others.first != "tomorrow" { wrong += 1; print("WRONG tomo:", english.answer("tomo")) }
// Every single common word stays as it is, but for capitals and a left out apostrophe.
for (language, speller) in [("en", english), ("he", hebrew)] {
    let lexicon = Lexicon(language, file: URL(fileURLWithPath: "\(folder)/Keyboard/Words/\(language).words"))!
    var common: [String] = [], seen = 0
    lexicon.each { if $0.common >= 95 { common.append(lexicon.decode($0.codes)) } }
    for word in common {
        guard let fix = speller.answer(word).fix, fix.lowercased().filter({ $0 != "'" }) != word.filter({ $0 != "'" }) else { continue }
        if language == "he", "כמנצ".contains(word.last!) { continue } // forgot the final letter
        seen += 1; wrong += 1; print("WRONG \(word) became \(fix)")
    }
    print("\(language): \(common.count) common words, \(seen) changed")
}
print("Odd words done in \(Int(Date().timeIntervalSince(start))) s")

// Common words must stay, and the same words with one slip of the finger should come back.
let slips: [String: [String]] = ["en": ["qwertyuiop", "asdfghjkl", "zxcvbnm"], "he": ["קראטוןםפ", "שדגכעיחלךף", "זסבהנמצתץ"]]
for (language, speller) in [("en", english), ("he", hebrew)] {
    var words: [String] = []
    let lexicon = Lexicon(language, file: URL(fileURLWithPath: "\(folder)/Keyboard/Words/\(language).words"))!
    lexicon.each { if $0.common >= 112, $0.codes.count >= 4, $0.flags.contains(.sure), $0.flags.isDisjoint(with: [.capital, .capitals]) { words.append(lexicon.decode($0.codes)) } }
    words.shuffle(using: &dice)
    var changed: [String] = [], back = 0, offered = 0, missed: [String] = []
    let some = words.prefix(1000), start = Date()
    for word in some {
        if let fix = speller.answer(word).fix { changed.append("\(word)→\(fix)") }
        var letters = Array(word)
        let at = Int.random(in: 1 ..< letters.count, using: &dice)
        switch Int.random(in: 0 ..< 4, using: &dice) {
        case 0: letters.remove(at: at)
        case 1: letters.insert(letters[at], at: at)
        case 2: letters.swapAt(at, at - 1)
        default:
            guard let row = slips[language]!.first(where: { $0.contains(letters[at]) }).map(Array.init), let i = row.firstIndex(of: letters[at]) else { continue }
            letters[at] = row[i == 0 ? 1 : i - 1]
        }
        let typo = String(letters), result = speller.answer(typo)
        if (result.fix ?? typo) == word { back += 1 } else if result.others.prefix(2).contains(word) { offered += 1 } else { missed.append("\(typo)→\(result.fix ?? "-") (\(word))") }
    }
    print("\(language): \(words.count) words, \(changed.count) of \(some.count) right words changed: \(changed.prefix(12)), slips fixed \(back), offered \(offered)")
    print("  missed:", missed.prefix(25), String(format: "%.1f ms a word", Date().timeIntervalSince(start) / Double(some.count) * 500))
}

// Rarer Hebrew that people do write, prefixes and all. The list can't say what is a typo here, so this is for reading.
var rare: [String] = []
let words = Lexicon("he", file: URL(fileURLWithPath: "\(folder)/Keyboard/Words/he.words"))!
words.each { if (50 ..< 75).contains($0.common) { rare.append(words.decode($0.codes)) } }
rare.shuffle(using: &dice)
let fixed = rare.prefix(1000).compactMap { word in hebrew.answer(word).fix.map { "\(word)→\($0)" } }
print("he, rare: \(fixed.count) of 1000 changed:", fixed.prefix(40))
exit(wrong == 0 ? 0 : 1)
