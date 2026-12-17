import HanlinLocalization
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

/// Authentic iOS 18/26 vertical-gradient squircle icon tile for Settings navigation rows.
struct IconView: View {
    let icon: String
    init(_ icon: String = "") { self.icon = icon }

    var body: some View {
        if !icon.isEmpty {
            Image(systemName: icon)
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 29, height: 29)
                .background(
                    LinearGradient(
                        colors: gradientColors,
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .clipShape(RoundedRectangle(cornerRadius: 6.8, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    private var gradientColors: [Color] {
        if icon.contains("gearshape") || icon.contains("wrench") || icon.contains("hammer") {
            return [Color(red: 0.62, green: 0.64, blue: 0.68), Color(red: 0.48, green: 0.50, blue: 0.54)]
        }
        if icon.contains("sparkles") || icon.contains("point.3.connected") {
            return [Color(red: 0.52, green: 0.36, blue: 0.98), Color(red: 0.30, green: 0.24, blue: 0.86)]
        }
        if icon.contains("magnifyingglass") || icon.contains("network") {
            return [Color(red: 0.16, green: 0.78, blue: 0.84), Color(red: 0.05, green: 0.56, blue: 0.76)]
        }
        if icon.contains("hand.raised.app") {
            return [Color(red: 0.10, green: 0.60, blue: 1.00), Color(red: 0.00, green: 0.44, blue: 0.94)]
        }
        if icon.contains("hand.raised") {
            return [Color(red: 0.08, green: 0.48, blue: 0.98), Color(red: 0.02, green: 0.32, blue: 0.82)]
        }
        if icon.contains("square.grid") {
            return [Color(red: 0.28, green: 0.54, blue: 1.00), Color(red: 0.38, green: 0.30, blue: 0.94)]
        }
        if icon.contains("lock") || icon.contains("shield") {
            return [Color(red: 0.22, green: 0.82, blue: 0.44), Color(red: 0.12, green: 0.66, blue: 0.32)]
        }
        if icon.contains("key") || icon.contains("person.badge.key") {
            return [Color(red: 0.42, green: 0.46, blue: 0.96), Color(red: 0.28, green: 0.32, blue: 0.84)]
        }
        if icon.contains("note") || icon.contains("slider") || icon.contains("sun") {
            return [Color(red: 1.00, green: 0.64, blue: 0.14), Color(red: 0.96, green: 0.44, blue: 0.08)]
        }
        if icon.contains("bell") {
            return [Color(red: 1.00, green: 0.31, blue: 0.26), Color(red: 0.92, green: 0.16, blue: 0.14)]
        }
        if icon.contains("person") || icon.contains("stethoscope") {
            return [Color(red: 0.38, green: 0.42, blue: 0.96), Color(red: 0.26, green: 0.28, blue: 0.84)]
        }
        if icon.contains("ipad") || icon.contains("iphone") || icon.contains("laptop") || icon.contains("externaldrive") {
            return [Color(red: 0.26, green: 0.62, blue: 1.00), Color(red: 0.10, green: 0.44, blue: 0.92)]
        }
        return [Color(red: 0.12, green: 0.58, blue: 1.00), Color(red: 0.00, green: 0.44, blue: 0.92)]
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
            IconView(provider.symbolName)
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
                IconView(app.iconSymbol)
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
