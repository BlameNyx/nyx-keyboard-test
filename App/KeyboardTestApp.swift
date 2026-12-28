import SwiftUI

@main
struct KeyboardTestApp: App {
    var body: some Scene { WindowGroup { NavigationStack { TestScreen() } } }
}

struct TestScreen: View {
    private let shelf = Shelf.find()
    @State private var code = ""
    @State private var problem: String?
    @State private var answer: String?
    @State private var text = ""
    @State private var sounds = true
    @State private var haptics = true
    @State private var motion = true
    @State private var fixes = true
    @State private var swipes = true
    @State private var kind = vibrations[0]
    @State private var memory = "not measured yet"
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
            if let shelf {
                Section("Your Mac") {
                    NavigationLink("Pair it, and throw things there") { MacScreen(shelf: shelf) }
                }
            }
            if let settings {
                Section("5. How the keys feel") {
                    Toggle("Sounds", isOn: isOn(noSounds, in: settings, $sounds))
                    Toggle("Haptics", isOn: isOn(noHaptics, in: settings, $haptics))
                    Picker("Vibration", selection: Binding { kind } set: { kind = $0; settings.set($0, forKey: vibration) }) {
                        ForEach(vibrations, id: \.self) { Text($0) }
                    }
                    .disabled(!haptics)
                    Toggle("Autocorrect and suggestions", isOn: isOn(noFixes, in: settings, $fixes))
                    Toggle("Swipe typing", isOn: isOn(noSwipes, in: settings, $swipes))
                    Toggle("Theme animations", isOn: isOn(noMotion, in: settings, $motion))
                }
            }
            if let shelf {
                Section("6. What the keyboard's snippets button puts in") {
                    NavigationLink("Snippets") { SnippetsScreen(shelf: shelf) }
                }
                Section("Autocorrect") {
                    NavigationLink("Saved words") { SavedWordsScreen(shelf: shelf) }
                }
            }
            Section("Word lists") {
                Text("Common words from [wordfreq](https://github.com/rspeer/wordfreq) by Robyn Speer, changed for this keyboard and shared under [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/), with data from OpenSubtitles, SUBTLEX, Wikipedia, Google Books and others. English spelling from SCOWL by Kevin Atkinson.")
                    .font(.footnote)
            }
            Section("What the signing left us") {
                Text("Keyboard memory: \(memory)").font(.footnote.monospaced()).accessibilityIdentifier("memory")
                ForEach(signingFacts(shelf), id: \.self) { Text($0).font(.footnote.monospaced()).textSelection(.enabled) }
            }
        }
        .onAppear {
            send()
            #if DEBUG
            if let shelf, CommandLine.arguments.contains("-madeUpMac") { try? shelf.write("yes", MacLink.madeUp) }
            #endif
            sounds = settings?.bool(forKey: noSounds) != true
            haptics = settings?.bool(forKey: noHaptics) != true
            kind = settings?.string(forKey: vibration) ?? vibrations[0]
            fixes = settings?.bool(forKey: noFixes) != true
            swipes = settings?.bool(forKey: noSwipes) != true
            motion = settings?.bool(forKey: noMotion) != true
        }
        .task {
            while !Task.isCancelled {
                answer = try? shelf?.read(fromKeyboard)
                if let text = try? shelf?.read(memoryUse) { memory = text }
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var settings: UserDefaults? { shelf.flatMap { UserDefaults(suiteName: $0.group) } }

    /// The keyboard reads these the next time it opens.
    private func isOn(_ no: String, in settings: UserDefaults, _ state: Binding<Bool>) -> Binding<Bool> {
        Binding { state.wrappedValue } set: { state.wrappedValue = $0; settings.set(!$0, forKey: no) }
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
