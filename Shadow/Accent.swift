import SwiftUI

struct Accent: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var name: String
    var region: String
    var country: String
    var flag: String
    var about: String
    var listenFor: [String]

    static let all: [Accent] = {
        guard let url = Bundle.main.url(forResource: "accents", withExtension: "json"), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Accent].self, from: data)) ?? []
    }()

    /// Accepts an ID ("glasgow") or a name ("Glaswegian"). An unknown accent keeps its text and gets a globe.
    static func find(_ raw: String) -> Accent? {
        let key = raw.trimmingCharacters(in: .whitespaces).lowercased()
        guard !key.isEmpty else { return nil }
        return all.first { $0.id == key || $0.name.lowercased() == key }
            ?? Accent(id: key, name: raw, region: "", country: "", flag: "🌐", about: "", listenFor: [])
    }

    /// "Scotland · Glasgow". Leaves out a region that only repeats the name or the country.
    var place: String {
        ([country] + (region == country || region == name ? [] : [region])).filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

extension Clip {
    var accentInfo: Accent? { Accent.find(accent) }
}

struct AccentSheet: View {
    let accent: Accent
    var body: some View {
        ScrollView { AccentDetails(accent: accent).padding(24).padding(.top, 8) }
            .presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
    }
}

struct AccentDetails: View {
    let accent: Accent
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 16) {
                Text(accent.flag).font(.system(size: 58)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(accent.name).font(.title.bold())
                    if !accent.place.isEmpty { Text(accent.place).foregroundStyle(.secondary) }
                }
            }
            if !accent.about.isEmpty { Text(accent.about).font(.title3) }
            if !accent.listenFor.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Listen for").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(accent.listenFor, id: \.self) { Label($0, systemImage: "ear").font(.body) }
                }
            }
            Text("Every speaker is different. These are common features, not rules.").font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The player has no settings button of its own, so its information sheet has one.
struct SettingsButton: View {
    var scene = false
    @State private var showSettings = false
    var body: some View {
        Button { showSettings = true } label: {
            Label("Settings", systemImage: "gearshape").font(.body.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.glass)
        .sheet(isPresented: $showSettings) { SettingsView(scene: scene) }
    }
}
