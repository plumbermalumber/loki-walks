import SwiftUI

/// Flick lab recordings from the watch, kept on this iPhone (newest 20).
enum FlickLabStore {
    private static let key = "flickLab.sessions"
    private static let keep = 20

    static func all() -> [FlickLabSession] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let list = try? JSONCoding.decoder.decode([FlickLabSession].self, from: data) else { return [] }
        return list
    }

    static func add(_ data: Data) {
        guard let session = try? JSONCoding.decoder.decode(FlickLabSession.self, from: data) else { return }
        var list = all().filter { $0.id != session.id }
        list.insert(session, at: 0)
        if list.count > keep { list = Array(list.prefix(keep)) }
        save(list)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    private static func save(_ list: [FlickLabSession]) {
        if let data = try? JSONCoding.encoder.encode(list) { UserDefaults.standard.set(data, forKey: key) }
    }
}

/// Settings, Apple Watch, Flick lab recordings: each one with a Share button, to paste the
/// numbers into a message so the flick can be tuned.
struct FlickLabResultsView: View {
    @State private var sessions: [FlickLabSession] = []
    @State private var confirmClear = false

    var body: some View {
        List {
            Section {
                if sessions.isEmpty {
                    Text("No recordings yet. On your watch, tap the dog name at the top, then Flick lab.")
                        .foregroundStyle(.secondary)
                }
                ForEach(sessions) { s in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(s.mode == "flicks" ? "Flicking" : "Just walking").font(.headline)
                        Text("\(s.start.formatted(date: .abbreviated, time: .shortened)) · \(Int(s.seconds)) s\(s.jogging ? " · jog settings" : "")")
                            .font(.caption).foregroundStyle(.secondary)
                        Text("\(s.doubles.count) doubles logged · \(s.misses.count) missed · \(s.spins.count) spins (\(s.spins.filter(\.counted).count) counted)")
                            .font(.subheadline)
                        ShareLink(item: s.text) {
                            Label("Share numbers", systemImage: "square.and.arrow.up")
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .padding(.vertical, 4)
                }
            } footer: {
                Text("Tap Share numbers and paste them to whoever is tuning the flick. Only motion numbers, no location.")
            }
            if !sessions.isEmpty {
                Section {
                    Button("Delete all recordings", role: .destructive) { confirmClear = true }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(GlowBackground())
        .navigationTitle("Flick lab")
        .onAppear { sessions = FlickLabStore.all() }
        .refreshable { sessions = FlickLabStore.all() }
        .confirmationDialog("Delete all flick recordings?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                FlickLabStore.clear()
                sessions = []
            }
        }
    }
}
