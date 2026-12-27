import SwiftUI

@main
struct KeyboardTestApp: App {
    var body: some Scene { WindowGroup { TestScreen() } }
}

struct TestScreen: View {
    private let shelf = Shelf.find()
    @State private var code = ""
    @State private var problem: String?
    @State private var answer: String?
    @State private var text = ""
    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section("1. The app writes a number") {
                Text(code).font(.largeTitle.monospacedDigit()).accessibilityIdentifier("code")
                if let problem { Text(problem).foregroundStyle(.red) }
                Button("New number", action: send)
            }
            Section("2. Turn the keyboard on, under Keyboards") {
                Button("Open Settings") { openURL(URL(string: UIApplication.openSettingsURLString)!) }
            }
            Section("3. Tap here, switch to Keyboard Test with the globe") {
                TextField("Tap here", text: $text).accessibilityIdentifier("field")
            }
            Section("4. Did the keyboard answer?") {
                Text(verdict).bold().accessibilityIdentifier("verdict")
            }
            Section("What the signing left us") {
                ForEach(signingFacts(shelf), id: \.self) { Text($0).font(.footnote.monospaced()).textSelection(.enabled) }
            }
        }
        .onAppear(perform: send)
        .task {
            while !Task.isCancelled {
                answer = try? shelf?.read(fromKeyboard)
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var verdict: String {
        if shelf == nil { return "NO: this copy has no shared folder" }
        return answer == code ? "YES: the keyboard read \(code) and wrote it back" : "Not yet"
    }

    private func send() {
        code = String(Int.random(in: 1000 ... 9999))
        problem = nil
        guard let shelf else { problem = "No shared folder to write to"; return }
        do { try shelf.write(code, fromApp) } catch { problem = "Could not write: \(error.localizedDescription)" }
    }
}
