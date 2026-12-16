import ActivityKit
import BarkPushEngine
import SwiftUI
import WidgetKit

@main
struct ITorahSettingsWidgetBundle: WidgetBundle {
    var body: some Widget {
        ITorahHubLiveActivityWidget()
    }
}

struct ITorahHubLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: HubActivityAttributes.self) { context in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "bell.badge.fill")
                        .foregroundStyle(.indigo)
                    Text(context.attributes.title)
                        .font(.headline)
                    Spacer()
                }
                if !context.state.shortcuts.isEmpty {
                    Text(context.state.shortcuts.joined(separator: " â€¢ "))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .padding()
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: "bell.badge.fill")
                        .foregroundStyle(.indigo)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.title)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if !context.state.shortcuts.isEmpty {
                        Text(context.state.shortcuts.joined(separator: " â€¢ "))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
            } compactLeading: {
                Image(systemName: "bell.badge.fill")
                    .foregroundStyle(.indigo)
            } compactTrailing: {
                Text("\(context.state.shortcuts.count)")
                    .font(.caption2.monospacedDigit())
            } minimal: {
                Image(systemName: "bell.badge.fill")
                    .foregroundStyle(.indigo)
            }
        }
    }
}
