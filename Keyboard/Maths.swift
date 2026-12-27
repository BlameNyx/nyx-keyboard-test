import Foundation

/// Works out what's typed in the Nyxlight bar: "12*4", "240+18%", "15% of 240", "√2 × (3 - 1)".
enum Maths {
    enum Answer: Equatable { case number(String), divideByZero }

    /// Nothing for text that isn't a finished sum. A number by itself isn't one either.
    static func answer(_ text: String) -> Answer? {
        var reader = Reader(text)
        guard let value = reader.sum(), reader.isDone, reader.isSum else { return nil }
        if reader.dividedByZero { return .divideByZero }
        guard value.isFinite, abs(value) < 1e15 else { return nil }
        // Twelve digits hide what binary fractions get wrong: 0.1 + 0.2 is 0.3.
        let number = value.formatted(.number.precision(.significantDigits(1 ... 12)).grouping(.never).locale(Locale(identifier: "en_US_POSIX")))
        return .number(number == "-0" ? "0" : number)
    }

    private struct Reader {
        private let letters: [Character]
        private var at = 0
        private(set) var isSum = false
        private(set) var dividedByZero = false
        var isDone: Bool { at == letters.count }

        init(_ text: String) {
            let same: [Character: Character] = ["×": "*", "x": "*", "÷": "/", "−": "-", "–": "-"]
            letters = text.lowercased().replacingOccurrences(of: "of", with: "*")
                .filter { !$0.isWhitespace }.map { same[$0] ?? $0 }
        }

        private var next: Character? { at < letters.count ? letters[at] : nil }

        private mutating func take(_ letter: Character) -> Bool {
            guard next == letter else { return false }
            at += 1
            return true
        }

        mutating func sum() -> Double? {
            guard var total = product()?.value else { return nil }
            while let sign = next, sign == "+" || sign == "-" {
                at += 1
                isSum = true
                guard let part = product() else { return nil }
                // 240 + 18% adds 18% of the 240.
                let amount = part.isPercent ? total * part.value : part.value
                total += sign == "+" ? amount : -amount
            }
            return total
        }

        private mutating func product() -> (value: Double, isPercent: Bool)? {
            guard var result = signed() else { return nil }
            while let sign = next {
                if sign == "*" || sign == "/" { at += 1 } else if sign != "(" && sign != "√" && sign != "π" { break }
                isSum = true
                guard let part = signed() else { return nil }
                if sign == "/" {
                    if part.value == 0 { dividedByZero = true }
                    result = (result.value / part.value, false)
                } else {
                    result = (result.value * part.value, false)
                }
            }
            return result
        }

        private mutating func signed() -> (value: Double, isPercent: Bool)? {
            if take("-") { return signed().map { (-$0.value, $0.isPercent) } }
            if take("√") {
                isSum = true
                return signed().map { ($0.value.squareRoot(), false) }
            }
            guard var value = single() else { return nil }
            var isPercent = false
            while take("%") { value /= 100; isPercent = true; isSum = true }
            if take("^") {
                isSum = true
                guard let power = signed() else { return nil }
                return (pow(value, power.value), false)
            }
            return (value, isPercent)
        }

        private mutating func single() -> Double? {
            if take("π") { isSum = true; return .pi }
            if take("(") {
                guard let inside = sum(), take(")") else { return nil }
                return inside
            }
            let start = at
            while let letter = next, letter.isASCII, letter.isNumber || letter == "." || letter == "," { at += 1 }
            let parts = String(letters[start ..< at]).split(separator: ",", omittingEmptySubsequences: false)
            // Commas only between thousands: 1,250 is a number, 1,5 isn't.
            guard parts.count == 1 || (1 ... 3).contains(parts[0].count)
                && parts.dropFirst().enumerated().allSatisfy({ i, part in
                    i == parts.count - 2 ? part.prefix { $0 != "." }.count == 3 : part.count == 3 && !part.contains(".")
                }) else { return nil }
            return Double(parts.joined())
        }
    }
}
