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
