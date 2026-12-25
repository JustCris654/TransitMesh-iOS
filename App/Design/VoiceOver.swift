import SwiftUI

enum VoiceOver {
    /// Says `text` at once, also in the middle of something else: only for an answer that the traveller waits for, and for
    /// what changes an open journey. Never at a refresh.
    ///
    /// `afterOthers`: it waits for its turn, because the traveller can already be doing something else.
    static func say(_ text: String, afterOthers: Bool = false) {
        var text = AttributedString(text)
        text.accessibilitySpeechAnnouncementPriority = afterOthers ? .low : .high
        AccessibilityNotification.Announcement(text).post()
    }
}

extension View {
    /// VoiceOver goes back to this row when the page that it has opened is closed, as the eye does. By itself it goes to the
    /// start of the bar, where a double tap closes one page more. `hasOpened`: whether it was this row.
    func getsFocusBack(_ hasOpened: @escaping (Page) -> Bool) -> some View { modifier(GetsFocusBack(hasOpened: hasOpened)) }
}

private struct GetsFocusBack: ViewModifier {
    let hasOpened: (Page) -> Bool
    @Environment(Router.self) private var router
    @Environment(\.listTop) private var top
    @AccessibilityFocusState private var isFocused: Bool
    @State private var isDue = false

    func body(content: Content) -> some View {
        content.accessibilityFocused($isFocused)
            // Not `onChange`: another departure makes another row, which comes only after the page was closed.
            .task(id: router.closed) {
                guard let closed = router.closed, hasOpened(closed) else { return }
                // A sheet that gets another height with the page takes the focus to its handle once it is there.
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                router.closed = nil
                isDue.toggle()
            }
            .onChange(of: isDue) {
                // The system puts it into the bar or on the handle. Who has it on a row by now has gone on.
                let focused = UIAccessibility.focusedElement(using: .notificationVoiceOver) as? NSObject
                if let focused, focused.accessibilityFrame.minY >= top { return }
                isFocused = true
            }
    }
}
