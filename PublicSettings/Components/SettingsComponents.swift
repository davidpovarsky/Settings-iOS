import SwiftUI

struct SettingsPage<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        List { content }
            .listStyle(.insetGrouped)
            .navigationTitle(LocalizedStringKey(title))
            .navigationBarTitleDisplayMode(.inline)
    }
}

struct SettingsNavigationRow<Destination: View>: View {
    let title: String
    let icon: String
    let status: String
    private let destination: () -> Destination

    init(
        _ title: String,
        icon: String,
        status: String = "",
        @ViewBuilder destination: @escaping () -> Destination
    ) {
        self.title = title
        self.icon = icon
        self.status = status
        self.destination = destination
    }

    var body: some View {
        NavigationLink {
            destination()
        } label: {
            SettingsRow(title, icon: icon, status: status)
        }
    }
}

struct SettingsRow: View {
    let title: String
    let icon: String
    let status: String

    init(_ title: String, icon: String = "", status: String = "") {
        self.title = title
        self.icon = icon
        self.status = status
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if !icon.isEmpty {
                Image(systemName: icon)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.indigo)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(LocalizedStringKey(title))
                    .foregroundStyle(.primary)
                if !status.isEmpty {
                    Text(LocalizedStringKey(status))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.vertical, 5)
    }
}

struct SettingsOverview: View {
    let symbol: String
    let summary: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: symbol)
                .font(.title.weight(.semibold))
                .foregroundStyle(.indigo)
                .accessibilityHidden(true)
            Text(LocalizedStringKey(summary))
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .listRowBackground(Color.indigo.opacity(0.10))
    }
}
