import CoreGraphics

/// The sizes of Apple's keyboard on an iPhone 15 Pro Max, measured from screenshots, in points.
/// Another width scales the sideways sizes.
enum Apple {
    static let width = 430.0
    static let side = 6.7, key = 36.0, step = 42.32
    static let row = 45.0, rowStep = 56.0
    /// Above the first row, where Apple shows its suggestions. Apple has 52 there, and iOS puts 17 of them above our view by itself.
    static let strip = 35.0
    /// Under the last row. The globe and the microphone below that belong to iOS.
    static let foot = 7.0
    static let height = strip + rowStep * 3 + row + foot
    /// The emoji panel is taller than the keys.
    static let emojiHeight = height + 41.3
    static let corner = 8.5
}

/// `symbols` is the page behind #+=. `math` is the numbers page while the Nyxlight bar is open.
enum Page { case english, hebrew, numbers, symbols, math }

struct Key {
    enum Job: Equatable { case type(String), shift, delete, numbers, symbols, letters, language, space, enter }
    let job: Job
    /// In the points of `Apple`.
    let frame: CGRect
}

extension Page {
    /// The signs, instead of letters.
    var isSigns: Bool { self == .numbers || self == .symbols }

    /// `language` is the one that the numbers go back to. It decides about the money signs.
    func keys(in language: Page) -> [Key] {
        func y(_ row: Int) -> Double { Apple.strip + Double(row) * Apple.rowStep }
        func key(_ job: Key.Job, _ row: Int, _ left: Double, _ right: Double) -> Key {
            Key(job: job, frame: CGRect(x: left, y: y(row), width: right - left, height: Apple.row))
        }
        /// A row of normal keys that starts some keys in from the side.
        func letters(_ text: String, _ row: Int, in start: Double) -> [Key] {
            text.enumerated().map { i, letter in
                let left = Apple.side + (start + Double(i)) * Apple.step
                return key(.type(String(letter)), row, left, left + Apple.key)
            }
        }
        /// Measured: five wide signs, between #+= (or 123) and delete.
        func marks(_ left: Key.Job) -> [Key] {
            ".,?!'".enumerated().map { i, sign in key(.type(String(sign)), 2, 70 + Double(i) * 59.17, 123.33 + Double(i) * 59.17) }
                + [key(left, 2, 6.7, 55.3), key(.delete, 2, 374.7, 423.4)]
        }
        let isHebrew = language == .hebrew
        var all: [Key]
        switch self {
        case .english:
            all = letters("qwertyuiop", 0, in: 0) + letters("asdfghjkl", 1, in: 0.5) + letters("zxcvbnm", 2, in: 1.5)
            all += [key(.shift, 2, 6.7, 55.2), key(.delete, 2, 374.8, 423.4)]
        case .hebrew:
            all = letters("קראטוןםפ", 0, in: 0.5) + letters("שדגכעיחלךף", 1, in: 0) + letters("זסבהנמצתץ", 2, in: 0.5)
            all += [key(.delete, 0, 376.8, 423.4)]
        case .numbers: // From a screenshot in English. The ₪ in Hebrew is a guess.
            all = letters("1234567890", 0, in: 0) + letters("-/:;()\(isHebrew ? "₪" : "$")&@\"", 1, in: 0) + marks(.symbols)
        case .symbols: // No screenshot of this one yet: its signs are from memory.
            all = letters("[]{}#%^*+=", 0, in: 0) + letters(isHebrew ? "_\\|~<>$€£•" : "_\\|~<>€£¥•", 1, in: 0) + marks(.numbers)
        case .math:
            all = letters("1234567890", 0, in: 0) + letters("+-×÷()%^", 1, in: 1) + letters(".,√π", 2, in: 3)
            all += [key(.delete, 2, 374.8, 423.4)]
        }
        all += [
            key(isSigns || self == .math ? .letters : .numbers, 3, 6.7, 53.2),
            key(.language, 3, 59.5, 106.2), // Apple has emoji here
            key(.space, 3, 112.5, 317.5),
            key(.enter, 3, 323.8, 423.4),
        ]
        return all
    }
}
