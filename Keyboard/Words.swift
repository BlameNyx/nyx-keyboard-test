import UIKit

/// Watches the word at the cursor: finds what it should be while it's being typed, away from the keys, so they never wait for it.
final class Words {
    /// A word that was fixed. A tap on the strip puts it back as it was.
    struct Fix: Equatable { let typed: String, now: String }

    /// The answer for the word at the cursor, or nil when there's no word there.
    var changed: (_ typed: String, _ answer: Speller.Answer)? = nil { didSet { show() } }
    var show: () -> Void = {}
    var isOn = true

    private let queue = DispatchQueue(label: "words", qos: .userInteractive)
    /// Only touched on the queue. Hebrew is only loaded once a Hebrew word is typed, and English the same.
    private var spellers: [Bool: Speller] = [:]
    private var last: (word: String, work: DispatchWorkItem)?
    /// The person's own words, in small letters, with how they're written. From the contacts, and what was put back.
    private var names: [String: String] = [:]
    /// Text replacements from the iPhone's settings, like omw.
    private var shortcuts: [String: String] = [:]
    private var kept = Set(UserDefaults.standard.stringArray(forKey: "keptWords") ?? [])

    func learn(_ lexicon: UILexicon) {
        for entry in lexicon.entries {
            let typed = entry.userInput.lowercased()
            if typed == entry.documentText.lowercased() { names[typed] = entry.documentText } else { shortcuts[typed] = entry.documentText }
        }
    }

    /// Never fixed again.
    func keep(_ word: String) {
        kept.insert(word.lowercased())
        UserDefaults.standard.set(Array(kept), forKey: "keptWords")
        last = nil
    }

    // MARK: Finding

    /// The word right before the cursor, or nothing if it's a part of an address, a number, a tag and so on.
    static func word(in text: String) -> String {
        let marks: Set<Character> = ["'", "’", "\"", "״", "׳"]
        var word = text.reversed().prefix { $0.isLetter || marks.contains($0) }
        while let first = word.last, marks.contains(first) { word = word.dropLast() } // an opening quote
        if let before = text.dropLast(word.count).last, before.isNumber || "@#/._-&=\\".contains(before) { return "" }
        guard word.contains(where: \.isLetter) else { return "" }
        return String(word.reversed())
    }

    func look(at word: String) {
        guard word != last?.word else { return }
        last?.work.cancel()
        last = nil
        guard isOn, !word.isEmpty else { if changed != nil { changed = nil }; return }
        let own = kept.union(names.keys)
        var found = Speller.Answer()
        let work = DispatchWorkItem { [weak self] in found = self?.speller(for: word)?.answer(word, own: own) ?? found }
        work.notify(queue: .main) { [weak self] in
            guard let self, last?.work === work else { return }
            changed = (word, finish(found, word))
        }
        last = (word, work)
        queue.async(execute: work)
    }

    /// What to put in place of the word, right now. Waits the few milliseconds if it's still being looked up.
    func fix(for word: String) -> String? {
        look(at: word)
        guard let work = last?.work, last?.word == word else { return nil }
        if changed?.typed != word {
            let found = queue.sync { speller(for: word)?.answer(word, own: kept.union(names.keys)) }
            work.cancel()
            if let found { changed = (word, finish(found, word)) }
        }
        return changed?.answer.fix
    }

    private func finish(_ answer: Speller.Answer, _ word: String) -> Speller.Answer {
        var answer = answer
        let lower = word.lowercased()
        guard !kept.contains(lower) else { return answer }
        if let long = shortcuts[lower] { answer.fix = long } else if let name = names[lower], word == lower, name != word, !answer.isListed { answer.fix = name }
        return answer
    }

    private func speller(for word: String) -> Speller? {
        let isHebrew = word.unicodeScalars.contains { ("א" ... "ת").contains($0) }
        if let ready = spellers[isHebrew] { return ready }
        spellers[isHebrew] = Lexicon(isHebrew ? "he" : "en").map { Speller($0, isHebrew: isHebrew) }
        return spellers[isHebrew]
    }
}
