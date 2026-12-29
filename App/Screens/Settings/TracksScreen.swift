import Domain
import SwiftUI

/// The guidances that were recorded, to share them or to delete them.
struct TracksScreen: View {
    private struct Track: Identifiable {
        let url: URL
        let head: TrackLine.Head
        let size: Int
        var id: URL { url }
    }

    /// `nil`: not read yet.
    @State private var tracks: [Track]?
    @State private var isDeleting = false

    var body: some View {
        PanelList {
            if let tracks {
                Section {
                    ForEach(tracks, content: row).onDelete { delete($0.map { tracks[$0] }) }
                }
                if tracks.isEmpty {
                    Notice(
                        title: String(localized: "Nessun viaggio registrato"),
                        detail: String(localized: "Attiva “Registra i viaggi guidati”, poi avvia la guida di un viaggio."),
                        symbol: "record.circle")
                } else {
                    Section {
                        DeleteButton(title: "Elimina tutti") { isDeleting = true }
                            .confirmationDialog(
                                "Eliminare tutti i viaggi registrati?", isPresented: $isDeleting, titleVisibility: .visible
                            ) {
                                Button("Elimina tutti", role: .destructive) { delete(tracks) }
                            }
                    }
                }
            }
        }
        .navigationTitle("Viaggi registrati")
        .task { tracks = await Self.read(AppServices.tracksFolder) }
    }

    private func row(_ track: Track) -> some View {
        ShareLink(item: track.url) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    if let destination = track.head.destination { Text(destination).font(.direction) }
                    // "25 dicembre alle 07:41 · 1,2 MB".
                    let (start, size) = (track.head.startedAt, track.size.formatted(.byteCount(style: .file)))
                    Text(verbatim: "\(start.date(from: .now)) \(start.moment(from: .now)) · \(size)").font(.detail)
                }
                .foregroundStyle(Color.primary)
                Spacer()
                Image(systemName: "square.and.arrow.up").accessibilityHidden(true)
            }
        }
        .accessibilityHint("Condividi")
    }

    private func delete(_ gone: [Track]) {
        for track in gone { try? FileManager.default.removeItem(at: track.url) }
        tracks?.removeAll { track in gone.contains { $0.id == track.id } }
    }

    /// The newest first. Of each file only the first line.
    @concurrent
    private nonisolated static func read(_ folder: URL) async -> [Track] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.compactMap { url in
            guard let file = try? FileHandle(forReadingFrom: url), let start = try? file.read(upToCount: 4096),
                let head = try? JSONDecoder().decode(TrackLine.Head.self, from: Data(start.prefix { $0 != UInt8(ascii: "\n") }))
            else { return nil }
            return Track(url: url, head: head, size: (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        .sorted { $0.head.startedAt > $1.head.startedAt }
    }
}
