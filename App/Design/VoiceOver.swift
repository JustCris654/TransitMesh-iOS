import SwiftUI

enum VoiceOver {
    /// Says `text` at once, also in the middle of something else: only for an answer that the traveller waits for, and for
    /// what changes an open journey. Never at a refresh.
    static func say(_ text: String) {
        var text = AttributedString(text)
        text.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(text).post()
    }
}
