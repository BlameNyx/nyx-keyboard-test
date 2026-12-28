import Foundation

/// What the Mac and the iPhone say to each other. Nyxlight on the Mac has the same file, so change both or neither.
enum LinkTalk {
    /// The shelves of the mailbox. The Mac fills the first two, the iPhone the last.
    static let copies = "copies", state = "state", toMac = "tomac"
    /// On the state shelf there's always the same few boxes.
    static let timers = "00000000-0000-4000-8000-000000000001", commands = "00000000-0000-4000-8000-000000000002", answer = "00000000-0000-4000-8000-000000000003"

    /// Locked in with the box, so nobody can pass one off as another.
    static func seal(_ shelf: String, _ id: String) -> Data { Data("nyx-link/\(shelf)/\(id.lowercased())".utf8) }

    /// Everything the iPhone needs, in the QR code. It has the key in it, so it's never saved, copied or logged.
    struct Pairing: Codable, Equatable, Sendable {
        var v = 1
        let url: String, door: String, doorKey: String, pass: String, key: Data

        init(url: String, door: String, doorKey: String, pass: String, key: Data) {
            (self.url, self.door, self.doorKey, self.pass, self.key) = (url, door, doorKey, pass, key)
        }
    }

    struct Copy: Codable, Equatable, Identifiable, Sendable {
        let id: String, text: String, kind: String, app: String?, at: Date

        init(id: String, text: String, kind: String, app: String?, at: Date) {
            (self.id, self.text, self.kind, self.app, self.at) = (id, text, kind, app, at)
        }
    }

    struct Clock: Codable, Equatable, Identifiable, Sendable {
        let id: String, label: String, seconds: Int, ends: Date

        init(id: String, label: String, seconds: Int, ends: Date) {
            (self.id, self.label, self.seconds, self.ends) = (id, label, seconds, ends)
        }
    }

    struct Command: Codable, Equatable, Identifiable, Sendable {
        /// `icon` is a name from SF Symbols.
        let id: String, name: String, icon: String

        init(id: String, name: String, icon: String) { (self.id, self.name, self.icon) = (id, name, icon) }
    }

    /// How the last command went. `to` is the box that asked for it.
    struct Answer: Codable, Equatable, Sendable {
        let to: String, isFine: Bool, text: String

        init(to: String, isFine: Bool, text: String) { (self.to, self.isFine, self.text) = (to, isFine, text) }
    }

    struct Ask: Codable, Equatable, Sendable {
        enum Kind: String, Codable, Sendable { case text, photo, timer, minute, stop, press }
        let kind: Kind, at: Date
        var text: String?, photo: Data?, seconds: Int?, id: String?

        init(_ kind: Kind, at: Date = Date(), text: String? = nil, photo: Data? = nil, seconds: Int? = nil, id: String? = nil) {
            (self.kind, self.at, self.text, self.photo, self.seconds, self.id) = (kind, at, text, photo, seconds, id)
        }

        /// A command is only for right now. Everything else can wait for a Mac that sleeps, for a day.
        func isFresh(_ now: Date = Date()) -> Bool {
            let age = now.timeIntervalSince(at)
            return kind == .press ? abs(age) <= 30 : age > -120 && age < 90_000
        }
    }
}
