#if DEBUG
import SwiftUI

// Frozen original rendering bodies. Do not refactor these to use the production components.
// See docs/ui-parity.md. Generated from the pinned upstream source, not from PublicSettings.


/// A `List` container that includes commonly used properties and adjustments.
///
/// ```swift
/// var body: some View {
///     OriginalCustomList(title: "My Title") {
///         Text("Hello, World!")
///     }
/// }
/// ```
///
/// - Parameter title: The String to use as the navigation title.
/// - Parameter topPadding: The optional Bool on whether to use default or reduced top padding.
/// - Parameter content: The Content to display in the container.
struct OriginalCustomList<Content: View>: View {
    var title = ""
    var topPadding = false
    @ViewBuilder let content: Content

    var body: some View {
        List {
            content
        }
        .navigationTitle(LocalizedStringKey(title))
        .navigationBarTitleDisplayMode(.inline)
        .padding(.top, topPadding ? 0 : -17.5)
        .padding(.horizontal, UIDevice.current.userInterfaceIdiom == .pad ? -4 : 0)
        .navigationDestination(for: String.self) { key in
            OriginalRouteRegistry.shared.view(for: key)
        }
    }
}


/// A NavigationLink container with icon, title, subtitle, and status options.
///
/// - Parameters:
///   - title: The label of the link.
///   - routeKey: Optional string destination key for OriginalRouteRegistry (defaults to the value of `title`).
///   - icon: The icon bundle ID or UTI.
///   - subtitle: Optional text under the title.
///   - status: Optional status text to display on the opposite side of the title.
///   - badgeCount: Optional badge count integer number.
///   - destination: The destination view to push.
struct OriginalSLink<Destination: View>: View {
    var title: String
    var routeKey: String?
    var icon: String
    var subtitle: String
    var status: String
    var badgeCount: Int
    private let destinationBuilder: () -> Destination

    init(
        _ title: String,
        routeKey: String? = nil,
        icon: String = "",
        subtitle: String = "",
        status: String = "",
        badgeCount: Int = 0,
        @ViewBuilder destination: @escaping () -> Destination
    ) {
        self.title = title
        self.routeKey = routeKey
        self.icon = icon
        self.subtitle = subtitle
        self.status = status
        self.badgeCount = badgeCount
        self.destinationBuilder = destination
    }

    init(
        _ title: String,
        routeKey: String? = nil,
        icon: String = "",
        subtitle: String = "",
        status: String = "",
        badgeCount: Int = 0,
        destination: Destination
    ) {
        self.init(
            title,
            routeKey: routeKey,
            icon: icon,
            subtitle: subtitle,
            status: status,
            badgeCount: badgeCount
        ) {
            destination
        }
    }

    var body: some View {
        NavigationLink(value: routeKey ?? title) {
            Label {
                LabeledContent {
                    if status == "location.fill" {
                        Image(systemName: status)
                    } else if !status.isEmpty {
                        Text(status)
                            .foregroundStyle(.placeholder)
                    }
                } label: {
                    Text(title)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                    }
                }
            } icon: {
                if !icon.isEmpty {
                    OriginalIconView(icon)
                }
            }
            .badge(badgeCount)
            .badgeProminence(.increased)
        }
        .onAppear {
            OriginalRouteRegistry.shared.register(routeKey ?? title) { destinationBuilder() }
        }
    }
}


/// A Label plus LabeledContent container for displaying a title, icon, status, and badge count.
///
/// ```swift
/// var body: some View {
///     List {
///         OriginalSLabel("Settings", icon: "com.apple.graphic-icon.gear")
///     }
/// }
/// ```
///
/// - Parameter title: The `String` name of the label to display.
/// - Parameter icon: The `String` name of the image asset or symbol.
/// - Parameter status: The `String` text of the status to display.
/// - Parameter badgeCount: The `Int` count to display as a badge.
struct OriginalSLabel: View {
    var title: String
    var icon: String
    var status: String
    var badgeCount: Int
    var selected: Bool

    init(
        _ title: String,
        icon: String = "",
        status: String = "",
        badgeCount: Int = 0,
        selected: Bool = false
    ) {
        self.title = title
        self.icon = icon
        self.status = status
        self.badgeCount = badgeCount
        self.selected = selected
    }

    var body: some View {
        Label {
            LabeledContent {
                if !status.isEmpty {
                    Text(.init(status))
                        .foregroundStyle(.placeholder)
                        .fontWeight(selected ? .semibold : .none)
                }
            } label: {
                Text(.init(title))
            }
        } icon: {
            if !icon.isEmpty {
                OriginalIconView(icon)
            }
        }
        .badge(badgeCount)
        .badgeProminence(.increased)
    }
}


/// A Toggle and Label container with an icon, title, and optional subtitle text.
///
/// ```swift
/// var body: some View {
///     List {
///         OriginalIconToggle(
///             "Software Updates",
///             isOn: $enabled,
///             icon: "com.apple.graphic-icon.software-update",
///             subtitle: "Keeps your device up to date and secure."
///         )
///     }
/// }
/// ```
///
/// - Parameter title: The label to display.
/// - Parameter isOn: Binding for the toggle.
/// - Parameter icon: The identifier of the icon to display.
/// - Parameter subtitle: The text to display under the title.
struct OriginalIconToggle: View {
    var title: String
    @Binding var isOn: Bool
    var icon: String
    var subtitle: String

    init(
        _ title: String,
        isOn: Binding<Bool>,
        icon: String,
        subtitle: String = ""
    ) {
        self.title = title
        self._isOn = isOn
        self.icon = icon
        self.subtitle = subtitle
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            Label {
                Text(.init(title))
                if !subtitle.isEmpty {
                    Text(.init(subtitle))
                }
            } icon: {
                if !icon.isEmpty {
                    OriginalIconView(icon)
                }
            }
        }
    }
}


/// A `VStack` container that is displayed at the top of lists to summarize common controls to be expected below.
///
/// ```swift
/// OriginalPlacard(
///     title: "General",
///     icon: "com.apple.graphic-icon.gear",
///     description: "Manage common options.",
///     isVisible: $isVisible
/// )
/// ```
///
/// - Parameter title: The `String` to display as the navigation title.
/// - Parameter icon: The `String` identifier of an icon.
/// - Parameter description: The `String` to display as the description below the placard title.
/// - Parameter isVisible: The `Binding` `Bool` value to use for displaying or hiding the navigationTitle.
struct OriginalPlacard: View {
    @State private var opacity = 0.0
    @State private var frameY = 0.0
    var title: String
    var icon = ""
    var description = ""
    var beta = false
    @Binding var isVisible: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .topLeading) {
                OriginalIconView(icon)
                    .scaleEffect(2)
                    .padding([.top, .leading], 15)

                if beta {
                    ZStack {
                        RoundedRectangle(cornerRadius: 25.0)
                            .frame(width: 40, height: 15)
                            .foregroundStyle(.black)
                        Text("BETA")
                            .font(.caption)
                            .foregroundStyle(.white)
                    }
                    .offset(x: 20, y: 50)
                }
            }
            .accessibilityHidden(true)

            Text(title)
                .font(.title2.bold())
                .padding(.top, 19)
                .padding(.bottom, -5)
            Text(.init(description))
                .font(.headline)
                .fontWeight(.regular)
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(title)
                    .fontWeight(.semibold)
                    .opacity(frameY < 50.0 ? opacity : 0)
            }
        }
        .overlay {
            GeometryReader { geo in
                Color.clear
                    .onChange(of: geo.frame(in: .scrollView).minY) {
                        frameY = geo.frame(in: .scrollView).minY
                        opacity = (frameY - 50) / -30
                    }
            }
        }
        .onAppear { isVisible = false }
        .onDisappear { isVisible = true }
    }
}


private struct OriginalIconView: View {
    let icon: String
    init(_ icon: String = "") { self.icon = icon }
    var body: some View {
        if !icon.isEmpty {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(iconColor(for: icon))
                .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
        }
    }
    private func iconColor(for symbol: String) -> Color {
        if symbol.contains("sparkles") || symbol.contains("bubble") { return .blue }
        else if symbol.contains("note") || symbol.contains("slider") { return .orange }
        else if symbol.contains("character") || symbol.contains("book") { return .purple }
        else if symbol.contains("magnifyingglass") || symbol.contains("network") { return .teal }
        else if symbol.contains("wrench") || symbol.contains("hammer") { return .gray }
        else if symbol.contains("lock") || symbol.contains("shield") { return .green }
        else if symbol.contains("person") || symbol.contains("stethoscope") { return .indigo }
        return .blue
    }
}

@MainActor private final class OriginalRouteRegistry {
    static let shared = OriginalRouteRegistry()
    private var registry: [String: () -> AnyView] = [:]
    func register<V: View>(_ path: String, builder: @escaping () -> V) {
        registry[path] = { AnyView(builder()) }
    }
    func view(for path: String) -> AnyView? { registry[path]?() }
}

struct OriginalComponentReferenceView: View {
    @State private var visibleTitle = true
    @State private var enabled = true
    var body: some View {
        NavigationStack {
            OriginalCustomList(title: visibleTitle ? localized("General") : "") {
                Section {
                    OriginalPlacard(title: localized("General"), icon: "gearshape.fill",
                                    description: localized("Manage shared preferences for your iTorah apps."), isVisible: $visibleTitle)
                }
                Section {
                    OriginalSLink(localized("AI Providers"), icon: "sparkles", status: localized("Not Configured")) {
                        Text("Navigation verified").accessibilityIdentifier("parity.destination")
                    }
                    .accessibilityIdentifier("parity.link")
                    OriginalSLink(localized("Apps"), icon: "square.grid.2x2.fill") { Text("Apps") }
                }
                Section {
                    OriginalIconToggle(localized("Share Model Choice"), isOn: $enabled, icon: "slider.horizontal.3")
                    OriginalSLabel(localized("Authentication"), icon: "lock.fill", status: localized("Device Passcode"))
                }
            }
        }
    }
    private func localized(_ key: String) -> String { NSLocalizedString(key, comment: "Parity fixture") }
}

struct CurrentComponentReferenceView: View {
    @State private var visibleTitle = true
    @State private var enabled = true
    var body: some View {
        NavigationStack {
            CustomList(title: visibleTitle ? localized("General") : "") {
                Section {
                    Placard(title: localized("General"), icon: "gearshape.fill",
                            description: localized("Manage shared preferences for your iTorah apps."), isVisible: $visibleTitle)
                }
                Section {
                    SLink(localized("AI Providers"), icon: "sparkles", status: localized("Not Configured")) {
                        Text("Navigation verified").accessibilityIdentifier("parity.destination")
                    }
                    .accessibilityIdentifier("parity.link")
                    SLink(localized("Apps"), icon: "square.grid.2x2.fill") { Text("Apps") }
                }
                Section {
                    IconToggle(localized("Share Model Choice"), isOn: $enabled, icon: "slider.horizontal.3")
                    SLabel(localized("Authentication"), icon: "lock.fill", status: localized("Device Passcode"))
                }
            }
        }
    }
    private func localized(_ key: String) -> String { NSLocalizedString(key, comment: "Parity fixture") }
}
#endif
