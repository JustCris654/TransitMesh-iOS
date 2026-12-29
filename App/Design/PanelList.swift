import SwiftUI

extension EnvironmentValues {
    /// Whether the map shines through the panel: always, but for a sheet at full height, which the system makes opaque.
    @Entry var isOnGlass = true
    /// Whether the panel is so low that only its bar can be seen.
    @Entry var isPanelLow = false
    /// Of the page: the list and its bar.
    @Entry var pageWidth: CGFloat = 0
}

/// The list of every page of the panel: the grouped one of the system, on the glass.
///
/// The system fills a row on glass with a thin grey: over a coloured map the times lose their contrast. The thick
/// material is the one that the guidelines give to content that must be read.
struct PanelList<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.isOnGlass) private var isOnGlass
    @Environment(\.isPanelLow) private var isPanelLow
    @State private var top: CGFloat = 0
    @State private var width: CGFloat = 0

    var body: some View {
        List {
            Group { content }.listRowBackground(isOnGlass ? Rectangle().fill(.thickMaterial) : nil)
        }
        .font(.row)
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
        .listSectionSpacing(.compact)
        // The usual grey of a title has 3:1 on the glass.
        .headerProminence(.increased)
        .contentMargins(.top, 8, for: .scrollContent)
        // A pushed page puts an opaque background over the glass, the first one does not.
        .containerBackground(.clear, for: .navigation)
        // It is under the edge of the screen, where VoiceOver would go on.
        .accessibilityHidden(isPanelLow)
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
