import SwiftUI

extension EnvironmentValues {
    /// Whether some of the map can be seen next to the panel: always, but for a sheet at full height.
    @Entry var isMapInSight = true
    @Entry var directSourceURLs: [URL] = []
    /// Whether the panel is so low that only its bar can be seen.
    @Entry var isPanelLow = false
    /// Of the page: the list and its bar.
    @Entry var pageWidth: CGFloat = 0
}

/// The list of every page of the panel: sections of blocks on an opaque ground, which covers the panel up to its edges.
///
/// The ground belongs to the page, so it comes and goes with it, also under a finger that swipes back.
struct PanelList<Content: View>: View {
    private let tint: Tint?
    private let content: Content
    @Environment(\.isPanelLow) private var isPanelLow
    @Environment(\.isMapInSight) private var isMapInSight
    @Environment(\.directSourceURLs) private var directSourceURLs
    @State private var top: CGFloat = 0
    @State private var width: CGFloat = 0

    /// `tint`: of the line that the page is about.
    init(tint: Tint? = nil, @ViewBuilder content: () -> Content) {
        self.tint = tint
        self.content = content()
    }

    var body: some View {
        List {
            ForEach(sections: content) { section in
                Section {
                    Blocks { section.content }
                } header: {
                    section.header.modifier(PanelText(role: .sectionTitle))
                } footer: {
                    section.footer.modifier(PanelText(role: .detail))
                }
            }
            if !isMapInSight && !directSourceURLs.isEmpty {
                DirectSources(urls: directSourceURLs)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .font(.row)
        // Also of a switch, which is green by itself.
        .tint(.accentColor)
        .environment(\.isPageTinted, tint != nil)
        .environment(\.listTop, top)
        .onGeometryChange(for: CGFloat.self) {
            $0.frame(in: .global).minY
        } action: {
            top = $0
        }
        .environment(\.pageWidth, width)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
        // The inset one cuts the corners of a section by itself, and in the plain one the headers stay at the top.
        .listStyle(.grouped)
        .listSectionSpacing(0)
        .disclosureGroupStyle(BlockDisclosureStyle())
        .contentMargins(.horizontal, PanelMargin.list, for: .scrollContent)
        .contentMargins(.top, 4, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .scrollEdgeEffectStyle(.hard, for: .bottom)
        .containerBackground(tint?.page ?? .panel, for: .navigation)
        // It is under the edge of the screen, where VoiceOver would go on.
        .accessibilityHidden(isPanelLow)
    }
}

/// Directly on the panel. The grey of the system has 3:1.
private struct PanelText: ViewModifier {
    let role: TextRole

    func body(content: Content) -> some View {
        content.font(role).foregroundStyle(Color.primary).textCase(nil)
    }
}

/// The two sides of a row: one under the other at the accessibility sizes of the text.
struct PairLayout<Leading: View, Trailing: View>: View {
    var alignment = VerticalAlignment.center
    /// Smaller for a row whose text can be long, and is never cut.
    var stacksFrom = DynamicTypeSize.accessibility1
    @ViewBuilder let leading: Leading
    @ViewBuilder let trailing: Trailing

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize >= stacksFrom {
            VStack(alignment: .leading, spacing: 4) {
                leading
                trailing
            }
        } else {
            HStack(alignment: alignment, spacing: 10) {
                leading
                Spacer(minLength: 4)
                trailing
            }
        }
    }
}
