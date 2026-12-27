import Core
import FeedbackUI
import SharedSettingsKit
import SwiftUI

struct AppsView: View {
    @EnvironmentObject private var model: SettingsModel
    @State private var searchText = ""

    private var filteredApps: [AppDescriptor] {
        model.apps.filter {
            searchText.isEmpty || $0.displayName.localizedStandardContains(searchText)
        }.sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
    }

    private var groupedApps: [String: [AppDescriptor]] {
        Dictionary(grouping: filteredApps) { String($0.displayName.prefix(1)).uppercased() }
    }

    var body: some View {
        CustomList(title: "Apps", topPadding: true) {
            if filteredApps.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .listRowBackground(Color.clear)
            }
            ForEach(groupedApps.keys.sorted(), id: \.self) { letter in
                Section(letter) {
                    ForEach(groupedApps[letter] ?? []) { app in
                        NavigationLink {
                            AppDetailView(app: app)
                        } label: {
                            Label {
                                LabeledContent {
                                    Text(LocalizedStringKey(model.appStatus(app)))
                                        .foregroundStyle(.placeholder)
                                } label: {
                                    Text(app.displayName)
                                }
                            } icon: {
                                AppBrandIconView(app: app)
                            }
                        }
                        .accessibilityIdentifier("app.\(app.id)")
                    }
                }
                .sectionIndexLabel(letter)
            }
        }
        .searchable(text: $searchText, placement: UIDevice.current.userInterfaceIdiom == .phone ? .automatic : .toolbar, prompt: Text("Search Apps"))
        .scrollIndicators(.hidden)
        .accessibilityIdentifier("screen.apps")
    }
}

struct AppDetailView: View {
    @EnvironmentObject private var model: SettingsModel
    let app: AppDescriptor

    private var providers: [ProviderDescriptor] {
        model.providers.filter { app.expectedProviders.contains($0.id) }
    }

    var body: some View {
        CustomList(title: app.displayName, topPadding: true) {
            Section {
                SLabel("Connection", icon: "network", status: model.appStatus(app))
                if let lastSeen = model.appLastSeen(app) {
                    LabeledContent("Last Seen") {
                        Text(lastSeen, format: .dateTime.day().month().year().hour().minute())
                    }
                }
            }
            if !providers.isEmpty {
                Section("Available Services") {
                    ForEach(providers) { provider in
                        NavigationLink {
                            ProviderDetailView(provider: provider)
                        } label: {
                            Label {
                                LabeledContent {
                                    Text(LocalizedStringKey(model.providerStatus(provider.id)))
                                        .foregroundStyle(.placeholder)
                                } label: {
                                    Text(provider.displayName)
                                }
                            } icon: {
                                ProviderBrandIconView(provider: provider)
                            }
                        }
                    }
                }
            }
            Section {
                SLink("AI Models & Providers", icon: "sparkles") { HanlinAIProvidersView() }
            }
        }
        .accessibilityIdentifier("screen.app.\(app.id)")
    }
}

struct GeneralSettingsView: View {
    @State private var showingSupportReport = false
    @EnvironmentObject private var model: SettingsModel
    @EnvironmentObject private var push: ITorahPushSMCPCoordinator
    @Environment(\.openURL) private var openURL

    private var version: String {
        let info = Bundle.main.infoDictionary ?? [:]
        return "\(info["CFBundleShortVersionString"] as? String ?? "—") (\(info["CFBundleVersion"] as? String ?? "—"))"
    }

    var body: some View {
        CustomList(title: "General", topPadding: true) {
            Section {
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                } label: {
                    Label("Open App Settings", systemImage: "gearshape")
                }
                .accessibilityIdentifier("settings.openSystem")
            }
            // Without this row a failed registration is invisible, and agent calls simply never arrive.
            Section("Notifications") {
                LabeledContent("Status") { Text(LocalizedStringKey(push.statusBadge)) }
                    .accessibilityIdentifier("settings.push.status")
                if let failure = push.lastFailure, !push.isRegistering {
                    LabeledContent("Error Code") {
                        Text(verbatim: failure.displayCode)
                            .monospaced()
                            .textSelection(.enabled)
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    .accessibilityIdentifier("settings.push.error")
                }
                if push.statusBadge != "Connected" {
                    Button {
                        Task {
                            await push.enablePushAndRegister()
                            await push.syncPushToSignedInAccount()
                        }
                    } label: {
                        Label("Connect Notifications", systemImage: "bell.badge")
                    }
                    .disabled(push.isRegistering)
                    .accessibilityIdentifier("settings.push.connect")
                }
            }
            Section("About") {
                LabeledContent("App") { Text("iTorah Account") }
                LabeledContent("Version", value: version)
                    .accessibilityIdentifier("settings.version")
            }
            Section {
                Button {
                    showingSupportReport = true
                } label: {
                    Label("Share a support report", systemImage: "square.and.arrow.up")
                }
                .accessibilityIdentifier("settings.supportReport")
            }
        }
        .accessibilityIdentifier("screen.general")
        .sheet(isPresented: $showingSupportReport) {
            AccountSupportReport(model: model, push: push)
        }
    }
}

@MainActor
private struct AccountSupportReport: View {
    @State private var privacy = DiagnosticsPrivacy()
    @State private var adapter: AccountReportAdapter

    init(model: SettingsModel, push: ITorahPushSMCPCoordinator) {
        _adapter = State(initialValue: AccountReportAdapter(model: model, push: push))
    }

    var body: some View {
        HostReportView(privacy: privacy, hostAdapter: adapter)
    }
}

/// Only closed status values cross the manual export boundary.
@MainActor
final class AccountReportAdapter: HostDiagnosticsAdapter {
    typealias Snapshot = HostDiagnosticsSnapshot
    private let model: SettingsModel
    private let push: ITorahPushSMCPCoordinator

    init(model: SettingsModel, push: ITorahPushSMCPCoordinator) {
        self.model = model
        self.push = push
    }

    func snapshot() -> Snapshot {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        let info = Bundle.main.infoDictionary ?? [:]
        let accountPin = Snapshot.SDKPin(sdk: .accountKit, revision: info["AccountKitRevision"] as? String ?? "")
        let pin = Snapshot.SDKPin(sdk: .diagnosticsKit, revision: info["DiagnosticsRevision"] as? String ?? "")
        let keychain: Snapshot.Availability = model.sharedKeychainAvailable.map { $0 ? .available : .unavailable } ?? .unknown
        let group: Snapshot.Availability = model.appGroupAvailable ? .available : .unavailable
        var errors = [Snapshot.Failure]()
        if keychain == .unavailable { errors.append(.keychainUnavailable) }
        if group == .unavailable { errors.append(.appGroupUnavailable) }
        let status: Snapshot.PushStatus
        if push.authorizationStatus == .denied { status = .denied }
        else if push.isRegistering { status = .registering }
        else if push.registrationTimedOut {
            status = .timedOut
            errors.append(.pushTimeout)
        } else if push.lastError != nil {
            status = .failed
            errors.append(.pushRegistrationFailed)
        } else if push.pairingCode != nil { status = .pairingPending }
        else if push.deviceKey != nil { status = .registered }
        else if push.authorizationStatus == .notDetermined { status = .notDetermined }
        else if push.authorizationStatus == .provisional { status = .provisional }
        else if push.authorizationStatus == .authorized { status = .authorized }
        else { status = .unknown }
        return Snapshot(push: status, smcp: push.accountConnected ? .unverified : .disabled,
                        appGroup: group, keychain: keychain,
                        os: .init(major: UInt16(clamping: version.majorVersion),
                                  minor: UInt16(clamping: version.minorVersion),
                                  patch: UInt16(clamping: version.patchVersion)),
                        build: UInt32(info["CFBundleVersion"] as? String ?? "") ?? 0,
                        sdkPins: [accountPin, pin].compactMap { $0 }, errors: errors)
    }
}
