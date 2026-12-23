import SwiftUI

/// A row that opens something: it answers to the finger over its whole width.
struct RowButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: 10).fill(.primary.opacity(0.08)).padding(.horizontal, -8)
                }
            }
    }
}

extension ButtonStyle where Self == RowButtonStyle {
    static var row: RowButtonStyle { RowButtonStyle() }
}
