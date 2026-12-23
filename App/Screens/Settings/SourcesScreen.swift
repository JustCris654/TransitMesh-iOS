import Backend
import Domain
import SwiftUI

/// Who made the data, with their licences: part of the terms of nearly all of them.
struct SourcesScreen: View {
    let backend: BackendClient

    @State private var coverage: Coverage?
    @State private var failure: BackendError?
    @State private var attempt = 0

    var body: some View {
        List {
            if let coverage {
                let sources = Sources(coverage)
                Section {
                    ForEach(sources.others, id: \.self) { Text($0).font(.subheadline) }
                    Text("Mappa di sfondo e indirizzi: Apple Maps").font(.subheadline)
                } header: {
                    Text("Mappa e strade").foregroundStyle(.quiet)
                }
                Section {
                    ForEach(sources.groups, id: \.name) { LicenceGroup(group: $0) }
                } header: {
                    Text("Orari").foregroundStyle(.quiet)
                }
            } else if let failure {
                Notice(failure: failure) { attempt += 1 }
            } else {
                LoadingRows(text: "Carico le fonti")
            }
        }
        .navigationTitle("Fonti dei dati")
        .whileVisible(id: attempt, load)
    }

    private func load() async -> Duration? {
        do {
            coverage = try await backend.coverage()
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
            return Refresh.pause(after: failure)
        }
    }
}

/// Tens of feeds share a few licences: one closed group for each licence.
private struct LicenceGroup: View {
    let group: Sources.Group

    var body: some View {
        DisclosureGroup {
            if let url = group.url { Link("Testo della licenza", destination: url) }
            ForEach(group.feeds) { feed in
                VStack(alignment: .leading, spacing: 3) {
                    Text(feed.name).font(.body)
                    if let attribution = feed.licence?.attribution, !attribution.isEmpty {
                        Text(attribution).font(.footnote).foregroundStyle(.quiet)
                    }
                    Text("Orari: \(day(feed.validFrom)) - \(day(feed.validTo))").font(.footnote).foregroundStyle(.quiet)
                }
                .accessibilityElement(children: .combine)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.name)
                Text("\(group.feeds.count) fonti").font(.footnote).foregroundStyle(.quiet)
            }
        }
    }

    /// "31 gennaio 2027" from "2027-01-31".
    private func day(_ date: String) -> String {
        guard let day = try? Date(date, strategy: .iso8601.year().month().day()) else { return date }
        return day.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.wide).year())
    }
}

nonisolated struct Sources {
    struct Group {
        var name: String
        var url: URL?
        var feeds: [Coverage.Feed]
    }

    /// The largest group first.
    var groups: [Group]
    /// Texts that belong to no feed, such as the one of OpenStreetMap.
    var others: [String]

    init(_ coverage: Coverage) {
        groups = Dictionary(grouping: coverage.feeds) { $0.licence?.name ?? String(localized: "Senza licenza dichiarata") }
            .map { name, feeds in
                Group(name: name, url: feeds.first?.licence?.url, feeds: feeds.sorted { $0.name < $1.name })
            }
            .sorted { ($0.feeds.count, $1.name) > ($1.feeds.count, $0.name) }
        let ofFeeds = Set(coverage.feeds.compactMap(\.licence?.attribution))
        others = coverage.attributions.filter { !ofFeeds.contains($0) }
    }
}
