import HanlinLocalization
import iTorahAccountUI
import SharedSettingsKit
import SwiftUI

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

/// Clean, flat Apple iOS Settings / Scripting-style squircle icon badge for generic
/// Settings navigation rows (delegates to `ITorahSystemIconBadge` for a single unified
/// badge style across Settings-iOS and iTorahAccountUI).
struct IconView: View {
    let icon: String
    var size: CGFloat = 28

    init(_ icon: String = "", size: CGFloat = 28) {
        self.icon = icon
        self.size = size
    }

    var body: some View {
        if !icon.isEmpty {
            ITorahSystemIconBadge(icon, color: badgeColor, size: size)
        }
    }

    private var badgeColor: Color {
        if icon.contains("gearshape") || icon.contains("wrench") || icon.contains("hammer") {
            return Color(uiColor: .systemGray)
        }
        if icon.contains("sparkles") || icon.contains("point.3.connected") {
            return Color(uiColor: .systemIndigo)
        }
        if icon.contains("magnifyingglass") || icon.contains("network") {
            return Color(uiColor: .systemCyan)
        }
        if icon.contains("hand.raised") {
            return Color(uiColor: .systemBlue)
        }
        if icon.contains("square.grid") {
            return Color(uiColor: .systemPurple)
        }
        if icon.contains("lock") || icon.contains("shield") || icon.contains("checkmark.circle") {
            return Color(uiColor: .systemGreen)
        }
        if icon.contains("key") || icon.contains("person.badge.key") {
            return Color(uiColor: .systemIndigo)
        }
        if icon.contains("note") || icon.contains("slider") || icon.contains("sun") {
            return Color(uiColor: .systemOrange)
        }
        if icon.contains("bell") {
            return Color(uiColor: .systemRed)
        }
        if icon.contains("person") || icon.contains("stethoscope") {
            return Color(uiColor: .systemBlue)
        }
        if icon.contains("ipad") || icon.contains("iphone") || icon.contains("laptop") || icon.contains("externaldrive") {
            return Color(uiColor: .systemTeal)
        }
        return Color(uiColor: .systemBlue)
    }
}

/// Real official brand icon for any AI, Search, or Developer/Tool provider using bundled HanlinAssets (Light + Dark).
struct ProviderBrandIconView: View {
    let provider: ProviderDescriptor
    var size: CGFloat = 29
    @Environment(\.colorScheme) private var colorScheme

    private var assetName: String? {
        HanlinAIProvidersView.iconAsset(for: provider.id, darkMode: colorScheme == .dark)
    }

    var body: some View {
        if let assetName {
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                    .fill(colorScheme == .dark ? Color(white: 0.16) : Color.white)
                Image(hanlinAsset: assetName)
                    .resizable()
                    .scaledToFit()
                    .padding(size * 0.12)
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                    .stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
            )
            .environment(\.layoutDirection, .leftToRight)
            .accessibilityHidden(true)
        } else {
            IconView(provider.symbolName, size: size)
        }
    }
}

/// Real AppIcon artwork for iTorah family apps (Hanlin, Pinkha, Maktabah).
struct AppBrandIconView: View {
    let app: AppDescriptor
    var size: CGFloat = 30

    var body: some View {
        Group {
            switch app.id {
            case "hanlin":
                Image(hanlinAsset: "hanlin")
                    .resizable()
                    .scaledToFill()
            case "pinkha":
                Image("AppIconPinkha")
                    .resizable()
                    .scaledToFill()
            case "maktabah", "chavrusatext":
                Image("AppIconMaktabah")
                    .resizable()
                    .scaledToFill()
            default:
                IconView(app.iconSymbol, size: size)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .stroke(Color.primary.opacity(0.10), lineWidth: 0.5)
        )
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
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
            IconView(icon, size: 56)
                .padding(.top, 4)
                .accessibilityHidden(true)
            Text(LocalizedStringKey(title))
                .font(.title2.bold())
                .padding(.top, 4)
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
