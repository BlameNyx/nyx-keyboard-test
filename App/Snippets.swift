import SwiftUI

/// Where the texts behind the keyboard's snippets button are written.
struct SnippetsScreen: View {
    let shelf: Shelf
    @State private var snippets: [Snippet] = []
    @State private var problem: String?

    var body: some View {
        List {
            if let problem { Text(problem).foregroundStyle(.red) }
            ForEach($snippets) { $snippet in
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    TextField("name", text: $snippet.name)
                        .bold().frame(width: 72)
                        .textInputAutocapitalization(.never)
                    TextField("Text to put in", text: $snippet.text, axis: .vertical)
                }
            }
            .onDelete { snippets.remove(atOffsets: $0) }
            .onMove { snippets.move(fromOffsets: $0, toOffset: $1) }
            Button("New snippet", systemImage: "plus") { snippets.append(Snippet(name: "", text: "")) }
        }
        .navigationTitle("Snippets")
        .toolbar { EditButton() }
        .onAppear { snippets = shelf.loadSnippets() }
        .onChange(of: snippets) { old, new in
            guard !old.isEmpty || new != shelf.loadSnippets() else { return } // the first load is no change
            do { try shelf.save(new); problem = nil } catch { problem = "Could not save: \(error.localizedDescription)" }
        }
    }
}
