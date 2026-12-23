import SwiftUI

extension View {
    /// The title of a page of the panel. A long name takes two lines instead of losing its end, which is
    /// what tells two stops of the same street apart.
    func panelTitle(_ title: String, subtitle: String? = nil) -> some View {
        navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    ViewThatFits(in: .horizontal) {
                        VStack(spacing: 0) {
                            Text(title).font(.headline).lineLimit(1)
                            if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.quiet).lineLimit(1) }
                        }
                        Text(title).font(.subheadline.weight(.semibold)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                    .multilineTextAlignment(.center)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel([title, subtitle].compactMap(\.self).joined(separator: ", "))
                    .accessibilityAddTraits(.isHeader)
                }
            }
    }
}
