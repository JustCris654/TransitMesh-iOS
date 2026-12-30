import Backend
import Domain
import SwiftUI

/// Who made the data, with their licences: part of the terms of nearly all of them.
struct SourcesScreen: View {
    let backend: BackendClient

    @State private var coverage: Coverage?
    @State private var systems: [SharingSystem] = []
    @State private var failure: BackendError?
    @State private var attempt = 0

    var body: some View {
        PanelList {
            if let coverage {
                let sources = Sources(coverage)
                Section {
                    ForEach(sources.others, id: \.self) { Text($0).font(.detail) }
                    Text("Mappa di sfondo: Apple Maps").font(.detail)
                } header: {
                    Text("Mappa e strade")
                }
                Section {
                    ForEach(sources.groups, id: \.licence) { LicenceGroup(group: $0) }
                } header: {
                    Text("Orari")
                }
                if !systems.isEmpty || failure != nil {
                    Section {
                        ForEach(systems) { SystemRow(system: $0) }
                        if let failure { Notice(failure: failure) { attempt += 1 } }
                    } header: {
                        Text("Mezzi condivisi")
                    }
                }
            } else if let failure {
                Notice(failure: failure) { attempt += 1 }
            } else {
                LoadingRows(text: "Carico le fonti")
            }
            Section {
                ForEach(AddressSource.all, id: \.owner) { source in
                    Link(destination: source.url) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(source.owner).font(.row)
                            Text(verbatim: "\(source.data). \(source.licence)").font(.detail).foregroundStyle(.quiet)
                        }
                    }
                }
                Text("I numeri civici sono stati adattati: nomi scritti come in OpenStreetMap, senza ripetizioni.")
                    .font(.detail)
            } header: {
                Text("Indirizzi e luoghi")
            }
        }
        .navigationTitle("Fonti dei dati")
        .whileVisible(id: attempt, load)
    }

    private func load() async -> Duration? {
        do {
            if coverage == nil { coverage = try await backend.coverage() }
            systems = try await backend.sharingSystems()
            failure = nil
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            failure = error as? BackendError ?? .broken("\(error)")
            return Refresh.pause(after: failure)
        }
    }
}

/// The data of our server for the addresses, as its page "/attribution" lists it.
private struct AddressSource {
    let owner: String
    let data: String
    let licence: String
    let url: URL

    private static let streets = String(localized: "Vie, luoghi e numeri civici")
    private static let numbers = String(localized: "Numeri civici")

    static let all = [
        AddressSource(
            owner: "OpenStreetMap", data: streets, licence: "Open Database License",
            url: URL(string: "https://www.openstreetmap.org/copyright")!),
        AddressSource(
            owner: "ANNCSU, Istat e Agenzia delle Entrate", data: numbers, licence: "CC BY 4.0",
            url: URL(string: "https://www.anncsu.gov.it/")!),
        AddressSource(
            owner: "BDTRE, Regione Piemonte", data: numbers, licence: "CC BY 4.0",
            url: URL(string: "https://creativecommons.org/licenses/by/4.0/")!),
        AddressSource(
            owner: "Regione autonoma Friuli Venezia Giulia", data: numbers, licence: "IODL 2.0",
            url: URL(string: "https://www.dati.gov.it/iodl/2.0/")!),
        AddressSource(
            owner: "Regione Siciliana", data: numbers, licence: "CC BY 4.0",
            url: URL(string: "https://creativecommons.org/licenses/by/4.0/")!),
        AddressSource(
            owner: "Who's On First, GeoNames, Quattroshapes", data: String(localized: "Comuni e quartieri"), licence: "CC BY 4.0",
            url: URL(string: "https://whosonfirst.org/docs/licenses/")!),
    ]
}

private struct SystemRow: View {
    let system: SharingSystem

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(system.name)
            if let licence = system.licence {
                Text([licence.name, licence.attribution].filter { !$0.isEmpty }.joined(separator: ". "))
                    .font(.detail).foregroundStyle(.quiet)
            }
        }
        .accessibilityElement(children: .combine)
        if let url = system.licence?.url {
            Link("Testo della licenza", destination: url)
                .accessibilityLabel("Licenza di \(system.name)")
        }
    }
}

/// Tens of feeds share a few licences: one closed group for each licence.
private struct LicenceGroup: View {
    let group: Sources.Group

    var body: some View {
        DisclosureGroup {
            if let url = group.licence.url { Link("Testo della licenza", destination: url) }
            ForEach(group.feeds) { feed in
                if let url = feed.licence?.directSource {
                    Link(destination: url) { Text(verbatim: url.host ?? url.absoluteString) }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(feed.name).font(.row)
                    if let attribution = feed.licence?.attribution, !attribution.isEmpty {
                        Text(attribution).font(.detail).foregroundStyle(.quiet)
                    }
                    Text("Orari: \(day(feed.validFrom)) - \(day(feed.validTo))").font(.detail).foregroundStyle(.quiet)
                }
                .accessibilityElement(children: .combine)
            }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(group.licence.name).font(.direction)
                Text("\(group.feeds.count) fonti").font(.detail).foregroundStyle(.quiet)
            }
        }
        .disclosureGroupStyle(RowsDisclosureStyle())
    }

    /// "31 gennaio 2027" from "2027-01-31".
    private func day(_ date: String) -> String {
        guard let day = try? Date(date, strategy: .iso8601.year().month().day()) else { return date }
        return day.formatted(Date.FormatStyle(timeZone: .gmt).day().month(.wide).year())
    }
}

nonisolated struct Sources {
    struct Reference: Hashable {
        let name: String
        let url: URL?
    }

    struct Group {
        let licence: Reference
        let feeds: [Coverage.Feed]
    }

    /// The largest group first.
    var groups: [Group]
    /// Texts that belong to no feed, such as the one of OpenStreetMap.
    var others: [String]

    init(_ coverage: Coverage) {
        let grouped = Dictionary(grouping: coverage.feeds) { feed in
            Reference(name: feed.licence?.name ?? String(localized: "Senza licenza dichiarata"), url: feed.licence?.url)
        }
        groups = grouped.map { licence, feeds in
            Group(licence: licence, feeds: feeds.sorted { $0.name < $1.name })
        }.sorted {
            (-$0.feeds.count, $0.licence.name, $0.licence.url?.absoluteString ?? "")
                < (-$1.feeds.count, $1.licence.name, $1.licence.url?.absoluteString ?? "")
        }
        let ofFeeds = Set(coverage.feeds.compactMap(\.licence?.attribution))
        others = coverage.attributions.filter { !ofFeeds.contains($0) }
    }
}
