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
    var iconSpec: SettingsIconSpec?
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
        self.iconSpec = nil
        self.subtitle = subtitle
        self.status = status
        self.badgeCount = badgeCount
        self.destinationBuilder = destination
    }

    init(
        _ title: String,
        iconSpec: SettingsIconSpec,
        subtitle: String = "",
        status: String = "",
        badgeCount: Int = 0,
        @ViewBuilder destination: @escaping () -> Destination
    ) {
        self.title = title
        self.icon = iconSpec.symbol
        self.iconSpec = iconSpec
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
                if let iconSpec {
                    IconView(spec: iconSpec)
                } else if !icon.isEmpty {
                    IconView(icon)
                }
            }
            .badge(badgeCount)
            .badgeProminence(.increased)
        }
    }
}

struct SLabel: View {
    var title: String
    var icon: String
    var iconSpec: SettingsIconSpec?
    var status: String
    var badgeCount: Int
    var selected: Bool

    init(_ title: String, icon: String = "", status: String = "", badgeCount: Int = 0, selected: Bool = false) {
        self.title = title
        self.icon = icon
        self.iconSpec = nil
        self.status = status
        self.badgeCount = badgeCount
        self.selected = selected
    }

    init(_ title: String, iconSpec: SettingsIconSpec, status: String = "", badgeCount: Int = 0, selected: Bool = false) {
        self.title = title
        self.icon = iconSpec.symbol
        self.iconSpec = iconSpec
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
            if let iconSpec {
                IconView(spec: iconSpec)
            } else if !icon.isEmpty {
                IconView(icon)
            }
        }
        .badge(badgeCount)
        .badgeProminence(.increased)
    }
}

/// Clean, flat Apple iOS Settings / Scripting-style squircle icon badge for generic
/// Settings navigation rows (delegates to `ITorahSystemIconBadge` and `SettingsUICatalog`).
struct IconView: View {
    let icon: String
    let explicitColor: ITorahSystemBadgeColor?
    var size: CGFloat = 28

    init(_ icon: String = "", size: CGFloat = 28) {
        self.icon = icon
        self.explicitColor = nil
        self.size = size
    }

    init(spec: SettingsIconSpec, size: CGFloat = 28) {
        self.icon = spec.symbol
        self.explicitColor = spec.color
        self.size = size
    }

    var body: some View {
        if !icon.isEmpty {
            let resolved = explicitColor ?? SettingsUICatalog.badgeColor(forSymbol: icon)
            ITorahSystemIconBadge(icon, color: resolved.swiftUIColor, size: size)
        }
    }
}

/// Real official brand icon for any AI, Search, or Developer/Tool provider resolved via `SettingsUICatalog`.
struct ProviderBrandIconView: View {
    let provider: ProviderDescriptor
    var size: CGFloat = 29
    @Environment(\.colorScheme) private var colorScheme

    private var assetName: String? {
        SettingsUICatalog.Assets.providerAssetName(for: provider.id, darkMode: colorScheme == .dark)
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
        } else if let entry = ITorahBrandCatalog.provider(id: provider.id) {
            IconView(spec: SettingsIconSpec(entry.fallbackSymbol, color: entry.fallbackColor), size: size)
        } else {
            IconView(provider.symbolName, size: size)
        }
    }
}

/// Real AppIcon artwork or flat system badge for any iTorah family app resolved via `ITorahBrandCatalog`.
struct AppBrandIconView: View {
    let app: AppDescriptor
    var size: CGFloat = 30
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        switch SettingsUICatalog.Assets.appIcon(for: app) {
        case .hanlinAsset(let light, let dark):
            let name = colorScheme == .dark ? (dark ?? light) : light
            Image(hanlinAsset: name)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 0.5)
                )
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
        case .appAsset(let assetName):
            Image(assetName)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                        .stroke(Color.primary.opacity(0.10), lineWidth: 0.5)
                )
                .environment(\.layoutDirection, .leftToRight)
                .accessibilityHidden(true)
        case .systemBadge(let symbol, let color):
            IconView(spec: SettingsIconSpec(symbol, color: color), size: size)
        }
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
                    SLabel(route.title, iconSpec: route.iconSpec, selected: selection == route)
                }
                .foregroundStyle(.primary)
                .padding(.vertical, sizeClass == .compact && !dynamicTypeSize.isAccessibilitySize ? -5 : 0)
                .accessibilityIdentifier("route.\(route.rawValue)")
            }
        }
    }
}
