import SwiftUI
import WidgetKit

/// The card of the guidance, on the lock screen and in the island.
///
/// Materials, colours and margins are those of the system. All the text is primary: a grey is hard to read at arm's length,
/// and more so on a display that is always on.
@main
struct Card: Widget {
    /// The app has no other address: whatever it gets opens the page of the guidance.
    private static let page = URL(string: "transitmesh:guidance")

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: GuidanceAttributes.self) { context in
            let content = context.current
            LockScreen(content: content)
                .isOneElement(content)
                .widgetURL(Self.page)
        } dynamicIsland: { context in
            let content = context.current
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Symbol(content: content).font(.title2).accessibilityHidden(true) }
                DynamicIslandExpandedRegion(.center) { Context(content: content).accessibilityHidden(true) }
                DynamicIslandExpandedRegion(.bottom) { Instruction(content: content).isOneElement(content) }
            } compactLeading: {
                Symbol(content: content).isOneElement(content)
            } compactTrailing: {
                if let count = content.count {
                    Text([count.number, count.unit].compactMap(\.self).joined(separator: " "))
                        .fontWeight(.semibold).monospacedDigit()
                        .accessibilityHidden(true)
                }
            } minimal: {
                Circle(content: content).isOneElement(content)
            }
            .widgetURL(Self.page)
        }
    }
}

extension ActivityViewContext<GuidanceAttributes> {
    fileprivate var current: GuidanceAttributes.ContentState { isStale ? attributes.stopped : state }
}

extension View {
    fileprivate func isOneElement(_ content: GuidanceAttributes.ContentState) -> some View {
        accessibilityElement(children: .ignore).accessibilityLabel(content.spoken)
    }
}

private struct LockScreen: View {
    let content: GuidanceAttributes.ContentState

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Symbol(content: content).font(.title2)
            VStack(alignment: .leading, spacing: 2) {
                Context(content: content)
                Instruction(content: content)
            }
            Spacer(minLength: 0)
        }
        // As a notification.
        .padding(14)
        // iOS cuts a card that is higher than 160 points: with a larger text there would be only half of the instruction.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

private struct Symbol: View {
    let content: GuidanceAttributes.ContentState

    var body: some View { Image(systemName: content.symbol).fontWeight(.semibold) }
}

private struct Context: View {
    let content: GuidanceAttributes.ContentState

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if let text = content.context, !textSize.isAccessibilitySize {
            Text(text).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}

/// What to do, and its number. The rest gives way when the text is large or a name long.
private struct Instruction: View {
    let content: GuidanceAttributes.ContentState

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(content.title).font(.title3.weight(.semibold)).lineLimit(2).layoutPriority(1)
            // One under the other when they do not fit.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    figure
                    Spacer()
                    clock
                }
                VStack(alignment: .leading, spacing: 2) {
                    figure
                    clock
                }
            }
            .layoutPriority(1)
            if let detail = content.detail, !textSize.isAccessibilitySize {
                Text(detail).font(.subheadline.weight(.medium)).lineLimit(2)
            }
        }
        .monospacedDigit()
        .minimumScaleFactor(0.7)
    }

    @ViewBuilder private var figure: some View {
        if let text = content.figure { Text(text).font(.title2.weight(.bold)).lineLimit(2) }
    }

    @ViewBuilder private var clock: some View {
        if let text = content.clock { Text(text).font(.headline).lineLimit(1) }
    }
}

/// The smallest form, next to the mark of iOS for the position: the number is what changes.
private struct Circle: View {
    let content: GuidanceAttributes.ContentState

    var body: some View {
        if let count = content.count {
            VStack(spacing: -5) {
                Text(count.number).font(.headline).layoutPriority(1)
                if let unit = count.unit { Text(unit).font(.caption2.weight(.medium)) }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .padding(.horizontal, 3)
        } else {
            Symbol(content: content)
        }
    }
}
