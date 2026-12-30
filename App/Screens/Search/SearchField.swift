import SwiftUI

/// The search field of the system in the place of the title, as in the panel of Apple's own maps: it is all that a low
/// panel shows. `searchable` has no such place on a phone: it puts the field under the title, or at the bottom.
struct SearchField: ToolbarContent {
    @Binding var text: String
    let prompt: LocalizedStringResource
    /// Whether the traveller searches, also when the keyboard is closed to read the results.
    @Binding var isActive: Bool
    /// A new one opens the keyboard again.
    let number: Int
    /// Whether the keyboard opens with the field.
    var opensKeyboard = false

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            SystemField(
                text: $text, prompt: String(localized: prompt), isActive: $isActive, number: number, opensKeyboard: opensKeyboard)
        }
    }
}

private struct SystemField: UIViewRepresentable {
    @Binding var text: String
    let prompt: String
    @Binding var isActive: Bool
    let number: Int
    let opensKeyboard: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISearchTextField {
        let field = Field()
        // The grey of the system has 1.8:1, and a low panel has no other text.
        field.attributedPlaceholder = NSAttributedString(string: prompt, attributes: [.foregroundColor: UIColor(.quiet)])
        field.accessibilityLabel = prompt
        field.accessibilityTraits.insert(.searchField)
        field.text = text
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.returnKeyType = .search
        field.font = Self.font
        field.adjustsFontForContentSizeCategory = true
        field.maximumContentSizeCategory = .accessibilityMedium
        field.opensKeyboard = opensKeyboard
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .editingChanged)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return field
    }

    private static var font: UIFont { UIFontMetrics(forTextStyle: .body).scaledFont(for: Typeface.uiFont(.row)) }

    func updateUIView(_ field: UISearchTextField, context: Context) {
        // "Bold Text" can change while the field is there. Read from the environment, so that the change comes here.
        if context.environment.legibilityWeight != context.coordinator.weight {
            context.coordinator.weight = context.environment.legibilityWeight
            field.font = Self.font
        }
        let isNew = number != context.coordinator.field.number
        context.coordinator.field = self
        if field.text != text { field.text = text }
        guard isActive != context.coordinator.isActive || isNew else { return }
        context.coordinator.isActive = isActive
        // Not while SwiftUI updates: the keyboard changes the layout. A field under an open page has no window, and must not
        // open it when the traveller comes back.
        Task { if !isActive { field.resignFirstResponder() } else if field.window != nil { field.becomeFirstResponder() } }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView field: UISearchTextField, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? 1000, height: 44)
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var field: SystemField
        /// What the keyboard knows: a change of the traveller comes from it, any other one opens or closes it.
        var isActive: Bool
        /// Of the font.
        var weight: LegibilityWeight?

        init(_ field: SystemField) {
            self.field = field
            isActive = field.isActive
        }

        @objc func changed(_ sender: UISearchTextField) {
            field.text = sender.text ?? ""
        }

        func textFieldDidBeginEditing(_ textField: UITextField) {
            isActive = true
            if !field.isActive { field.isActive = true }
        }

        /// The results are already there: the key only closes the keyboard.
        func textFieldShouldReturn(_ textField: UITextField) -> Bool {
            textField.resignFirstResponder()
        }
    }

    private final class Field: UISearchTextField {
        var opensKeyboard = false

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, opensKeyboard else { return }
            opensKeyboard = false
            becomeFirstResponder()
        }
    }
}
