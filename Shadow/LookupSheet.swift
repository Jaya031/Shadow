import SwiftUI
import UIKit

struct LookupSheet: View {
    let word: String
    let glossary: [String: Gloss]
    @Environment(\.openURL) private var openURL
    @State private var showDictionary = false

    var body: some View {
        let shown = WordLookup.display(word)
        let gloss = WordLookup.find(word, in: glossary)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(shown).font(.largeTitle.bold())
                    if let gloss, !gloss.pos.isEmpty { Text(gloss.pos).font(.subheadline).italic().foregroundStyle(.secondary) }
                }
                if let sounds = gloss?.sounds {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Sounds like").font(.subheadline).foregroundStyle(.secondary)
                        Text(soundsText(sounds)).font(.system(.title, design: .rounded))
                    }
                }
                if let gloss {
                    Text(gloss.meaning).font(.title3)
                    if !gloss.synonyms.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Synonyms").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                            FlowLayout(spacing: 8, rowSpacing: 8) {
                                ForEach(gloss.synonyms, id: \.self) {
                                    Text($0).padding(.horizontal, 13).padding(.vertical, 7).background(.white.opacity(0.12), in: .capsule)
                                }
                            }
                        }
                    }
                } else {
                    Text("This clip has no saved meaning for this word.").foregroundStyle(.secondary)
                }
                Divider()
                if let url = WordLookup.googleURL(word) {
                    Button { openURL(url) } label: {
                        Label { Text("Search Google for “\(shown)”").underline() } icon: { Image(systemName: "magnifyingglass") }
                    }
                    .accessibilityAddTraits(.isLink)
                }
                Button { showDictionary = true } label: { Label("Open iPhone dictionary", systemImage: "character.book.closed") }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(24)
            .padding(.top, 8)
        }
        .tint(.cyan)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showDictionary) { SystemDictionary(term: shown).ignoresSafeArea() }
    }
}

struct SystemDictionary: UIViewControllerRepresentable {
    let term: String
    func makeUIViewController(context: Context) -> UIReferenceLibraryViewController { UIReferenceLibraryViewController(term: term) }
    func updateUIViewController(_ controller: UIReferenceLibraryViewController, context: Context) {}
}
