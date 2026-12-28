import SwiftUI

/// The words that autocorrect leaves as they are.
struct SavedWordsScreen: View {
    let shelf: Shelf
    @State private var words: [String] = []
    @State private var problem: String?

    var body: some View {
        List {
            if let problem { Text(problem).foregroundStyle(.red) }
            Section {
                ForEach(words, id: \.self) { Text($0) }
                    .onDelete { places in
                        do { try shelf.remove(places.map { words[$0] }); words.remove(atOffsets: places); problem = nil }
                        catch { problem = "Could not remove it: \(error.localizedDescription)" }
                    }
                if words.isEmpty { Text("No saved words yet").foregroundStyle(.secondary) }
            } footer: {
                Text("Tap your own word above the keys, or erase a correction and type the word again, and it's never corrected again. Swipe a word to the left to remove it. The keyboard needs Full Access to show new words here.")
            }
        }
        .navigationTitle("Saved words")
        .toolbar { EditButton() }
        .onAppear { words = shelf.savedWords }
    }
}
