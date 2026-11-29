import SwiftUI

// Adapted from Preferences/Templates at upstream 053339b604d3c9581591ce22d6da1ff2e7d21224.
// The original native List/Label/LabeledContent/Toggle geometry is retained.
// See docs/ui-parity.md for the exact public-API and accessibility changes.

struct CustomList<Content: View>: View {
    var title = ""
    var topPadding = false
    @ViewBuilder let content: Content

    var body: some View {
        List { content }
            .navigationTitle(LocalizedStringKey(title))
            .navigationBarTitleDisplayMode(.inline)
            .padding(.top, topPadding ? 0 : -17.5)
            .padding(.horizontal, UIDevice.current.userInterfaceIdiom == .pad ? -4 : 0)
    }
}

struct SLink<Destination: View>: View {
    var title: String
    var icon: String
    var subtitle: String
    var status: String
    var badgeCount: Int
    private let destinationBuilder: () -> Destination

    init(
        _ title: String,
        icon: String = "",
        subtitle: String = "",
        status: String = "",
        badgeCount: Int = 0,
        @ViewBuilder destination: @escaping () -> Destination
    ) {
        self.title = title
        self.icon = icon
        self.subtitle = subtitle
        self.status = status
        self.badgeCount = badgeCount
        self.destinationBuilder = destination
    }

    var body: some View {
        NavigationLink(destination: destinationBuilder) {
            Label {
                LabeledContent {
                    if !status.isEmpty {
                        Text(LocalizedStringKey(status))
                            .foregroundStyle(.placeholder)
                    }
                } label: {
                    Text(LocalizedStringKey(title))
                    if !subtitle.isEmpty { Text(LocalizedStringKey(subtitle)) }
                }
            } icon: {
                if !icon.isEmpty { IconView(icon) }
            }
            .badge(badgeCount)
            .badgeProminence(.increased)
        }
    }
}

struct SLabel: View {
    var title: String
    var icon: String
    var status: String
    var badgeCount: Int
    var selected: Bool

    init(_ title: String, icon: String = "", status: String = "", badgeCount: Int = 0, selected: Bool = false) {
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
                    Text(LocalizedStringKey(status))
                        .foregroundStyle(.placeholder)
                        .fontWeight(selected ? .semibold : .none)
                }
            } label: {
                Text(LocalizedStringKey(title))
            }
        } icon: {
            if !icon.isEmpty { IconView(icon) }
        }
        .badge(badgeCount)
        .badgeProminence(.increased)
    }
}

/// The public SF Symbols branch of the original IconView, including its 29 × 29 tile.
/// App-owned assets can be added explicitly; this never loads another app's bundle.
struct IconView: View {
    let icon: String
    init(_ icon: String = "") { self.icon = icon }

    var body: some View {
        if !icon.isEmpty {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(iconColor)
                .clipShape(RoundedRectangle(cornerRadius: 6.5, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    private var iconColor: Color {
        if icon.contains("sparkles") || icon.contains("bubble") { return .blue }
        if icon.contains("note") || icon.contains("slider") { return .orange }
        if icon.contains("character") || icon.contains("book") { return .purple }
        if icon.contains("magnifyingglass") || icon.contains("network") { return .teal }
        if icon.contains("wrench") || icon.contains("hammer") { return .gray }
        if icon.contains("lock") || icon.contains("shield") { return .green }
        if icon.contains("person") || icon.contains("stethoscope") { return .indigo }
        return .blue
    }
}

struct IconToggle: View {
    var title: String
    @Binding var isOn: Bool
    var icon: String
    var subtitle: String

    init(_ title: String, isOn: Binding<Bool>, icon: String, subtitle: String = "") {
        self.title = title
        self._isOn = isOn
        self.icon = icon
        self.subtitle = subtitle
    }

    var body: some View {
        Toggle(isOn: $isOn) {
            Label {
                Text(LocalizedStringKey(title))
                if !subtitle.isEmpty { Text(LocalizedStringKey(subtitle)) }
            } icon: {
                if !icon.isEmpty { IconView(icon) }
            }
        }
    }
}

struct Placard: View {
    @State private var opacity = 0.0
    @State private var frameY = 0.0
    var title: String
    var icon = ""
    var description = ""
    @Binding var isVisible: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            IconView(icon)
                .scaleEffect(2)
                .padding([.top, .leading], 15)
                .accessibilityHidden(true)
            Text(LocalizedStringKey(title))
                .font(.title2.bold())
                .padding(.top, 19)
                .padding(.bottom, -5)
            Text(LocalizedStringKey(description))
                .font(.headline)
                .fontWeight(.regular)
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Text(LocalizedStringKey(title))
                    .fontWeight(.semibold)
                    .opacity(frameY < 50 ? opacity : 0)
            }
        }
        .overlay {
            GeometryReader { geometry in
                Color.clear
                    .onChange(of: geometry.frame(in: .scrollView).minY) { _, newValue in
                        frameY = newValue
                        opacity = (frameY - 50) / -30
                    }
            }
        }
        .onAppear { isVisible = false }
        .onDisappear { isVisible = true }
    }
}

/// The original SettingsGroup link rows, with product routes replacing device simulations.
struct SettingsGroup: View {
    let routes: [SettingsRoute]
    @Binding var selection: SettingsRoute?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Section {
            ForEach(routes) { route in
                NavigationLink(value: route) {
                    SLabel(route.title, icon: route.symbol, selected: selection == route)
                }
                .foregroundStyle(.primary)
                .padding(.vertical, sizeClass == .compact && !dynamicTypeSize.isAccessibilitySize ? -5 : 0)
                .accessibilityIdentifier("route.\(route.rawValue)")
            }
        }
    }
}
