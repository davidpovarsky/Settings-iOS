import BarkPushEngine
import iTorahAccountKit
import iTorahAccountUI
import iTorahConduitKit
import SwiftUI

/// This is the first-party iTorah account, not an Apple or provider credential.
/// The service is not accepting real registrations until the identity backend is ready.
struct ITorahAccountSectionLabel: View {
    @ObservedObject private var accountStore = ITorahAccountStore.shared

    var body: some View {
        HStack(spacing: 12) {
            ITorahAccountAvatar(
                account: accountStore.activeAccount,
                size: 58,
                showStatusRing: accountStore.isSignedIn
            )
            VStack(alignment: .leading, spacing: 3) {
                if let account = accountStore.activeAccount {
                    Text(account.displayName).font(.title3.bold())
                    Text("iTorah Account, Push & MCP")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("iTorah Account").font(.title3.bold())
                    Text("One account for your iTorah apps and services.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 3)
    }
}

private enum ITorahAccountURLs {
    static let preview = URL(string: "https://mcp.itorah.pp.ua/")!
}

private enum ITorahAccountPage: String {
    case personal, security, subscriptions, devices, filtering, ai, support, privacy
    var title: String {
        switch self {
        case .personal: "Personal Information"
        case .security: "Sign-In & Security"
        case .subscriptions: "Subscriptions"
        case .devices: "Your Devices"
        case .filtering: "Pureline"
        case .ai: "iTorah AI"
        case .support: "Customer Support"
        case .privacy: "Account Privacy"
        }
    }
    var symbol: String {
        switch self {
        case .personal: "person.text.rectangle"
        case .security: "lock.shield"
        case .subscriptions: "creditcard"
        case .devices: "laptopcomputer.and.iphone"
        case .filtering: "shield.lefthalf.filled"
        case .ai: "sparkles"
        case .support: "bubble.left.and.bubble.right"
        case .privacy: "hand.raised.fill"
        }
    }
    var description: String {
        switch self {
        case .personal: "Manage the name and contact details of your iTorah account."
        case .security: "Manage account authentication and trusted sessions."
        case .subscriptions: "Manage iTorah service subscriptions and entitlements."
        case .devices: "Review the devices linked to your iTorah account."
        case .filtering: "Manage your Pureline filtering service."
        case .ai: "View your iTorah AI service and usage."
        case .support: "View and manage your iTorah support requests."
        case .privacy: "Manage account data and privacy requests."
        }
    }
}

private enum ITorahAccountSetupMode: String, Identifiable {
    case create, signIn
    var id: String { rawValue }
}

struct ITorahAccountCenter: View {
    @EnvironmentObject private var pushSMCP: ITorahPushSMCPCoordinator
    @ObservedObject private var accountStore = ITorahAccountStore.shared
    @State private var setupMode: ITorahAccountSetupMode?
    @State private var nativeAuthMode: ITorahAuthMode?
    @State private var pendingFixtureName: String?
    @State private var showingSignOut = false
    // Debug fixtures are never persisted, sent to a provider, or built as live credentials.
    @State private var fixtureName: String?
    private var isFixtureEnabled: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("--itorah-account-fixture")
        #else
        false
        #endif
    }

    var body: some View {
        CustomList(title: "iTorah Account", topPadding: true) {
            Section {
                VStack(spacing: 12) {
                    ITorahAccountAvatar(
                        account: accountStore.activeAccount,
                        size: 84,
                        showStatusRing: false
                    )
                    if let fixtureName {
                        Text(fixtureName).font(.title2.bold()).accessibilityIdentifier("itorah.account.name")
                        Text("Test account — local preview").font(.footnote).foregroundStyle(.secondary)
                    } else if let account = accountStore.activeAccount {
                        Text(account.displayName).font(.title2.bold()).accessibilityIdentifier("itorah.account.name")
                        if account.username != account.displayName && !account.username.isEmpty {
                            Text(account.username).font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text("Connected to iTorah Account").font(.subheadline).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("iTorah Account").font(.title2.bold())
                        Text("One account for your iTorah apps and services.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.vertical, 14)
                .listRowBackground(Color.clear)
            }
            if fixtureName == nil && !accountStore.isSignedIn {
                Section {
                    Button {
                        if isFixtureEnabled {
                            setupMode = .create
                        } else {
                            nativeAuthMode = .signUp
                        }
                    } label: {
                        SLabel("Create iTorah Account", icon: "person.badge.plus",
                               status: isFixtureEnabled ? "Preview" : "")
                    }
                    .accessibilityIdentifier("itorah.account.create")
                    Button {
                        if isFixtureEnabled {
                            setupMode = .signIn
                        } else {
                            nativeAuthMode = .signIn
                        }
                    } label: {
                        SLabel("Sign In to iTorah", icon: "person.crop.circle",
                               status: isFixtureEnabled ? "Preview" : "")
                    }
                    .accessibilityIdentifier("itorah.account.signin")
                } footer: {
                    Text(LocalizedStringKey(isFixtureEnabled ? "Local test accounts are not real iTorah accounts." :
                        "Sign in or create your iTorah account to sync push notifications, Shortcuts MCP, and connected services."))
                }
            }
            Section("Account") {
                accountLink(.personal)
                accountLink(.security)
                accountLink(.privacy)
                SLink("Connected Accounts & Services", icon: "person.badge.key.fill") {
                    ITorahConnectedServicesView(store: accountStore)
                }
                .accessibilityIdentifier("itorah.account.connectedServices")
            }
            Section("Permissions & AI Agents") {
                SLink("Device Permissions", icon: "hand.raised.app.fill") {
                    ITorahDevicePermissionsView {
                        await pushSMCP.enablePushAndRegister()
                        await pushSMCP.syncPushToSignedInAccount()
                    }
                }
                .accessibilityIdentifier("itorah.account.devicePermissions")
                SLink("AI Agents & MCP", icon: "sparkles") {
                    ITorahMCPHubView(store: accountStore)
                }
                .accessibilityIdentifier("itorah.account.mcpHub")
            }
            Section("iTorah Services") {
                accountLink(.subscriptions)
                accountLink(.filtering)
                accountLink(.ai)
                accountLink(.devices)
                SLink("Service Accounts & API Keys", icon: "key.fill") { AccountsView() }
                    .accessibilityIdentifier("itorah.account.providerAccounts")
            }
            Section {
                SLink("Connected iTorah Apps", icon: "square.grid.2x2.fill") { AppsView() }
                    .accessibilityIdentifier("itorah.account.apps")
                accountLink(.support)
                Link(destination: ITorahAccountURLs.preview) {
                    Label("Open Account Website Preview", systemImage: "arrow.up.right.square")
                }
                .accessibilityIdentifier("itorah.account.website")
            } footer: {
                Text("The website is a read-only preview. Your existing provider accounts are managed under Service Accounts & API Keys.")
            }
            if fixtureName == nil && accountStore.isSignedIn {
                let otherSessions = accountStore.savedSessions.filter { $0.account.subject != accountStore.activeAccount?.subject }
                if !otherSessions.isEmpty {
                    Section("Other Accounts") {
                        ForEach(otherSessions) { session in
                            Button {
                                accountStore.switchAccount(to: session.account.subject)
                            } label: {
                                HStack(spacing: 12) {
                                    ITorahAccountAvatar(account: session.account, size: 32, showStatusRing: false)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(session.account.displayName)
                                            .font(.body)
                                            .foregroundStyle(.primary)
                                        if session.account.username != session.account.displayName {
                                            Text(session.account.username)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Section {
                    Button {
                        nativeAuthMode = .signIn
                    } label: {
                        SLabel("Add Another Account", icon: "person.badge.plus")
                    }
                    .accessibilityIdentifier("itorah.account.addAnother")
                    Button(role: .destructive) {
                        Task { await accountStore.signOut() }
                    } label: {
                        Text("Sign Out of iTorah Account").frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("itorah.account.signout")
                }
            }
            #if DEBUG
            if isFixtureEnabled && fixtureName != nil {
                Section {
                    Button(role: .destructive) { showingSignOut = true } label: {
                        Text("Sign Out of Test Account").frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("itorah.account.fixture.signout")
                }
            }
            #endif
        }
        .accessibilityIdentifier("screen.itorahAccount")
        .sheet(item: $nativeAuthMode) { mode in
            ITorahAuthView(store: accountStore, initialMode: mode) { _ in
                Task {
                    await pushSMCP.syncPushToSignedInAccount()
                    ITorahConduitSyncEngine.shared.reconcileBackgroundLocation()
                }
            }
        }
        .sheet(item: $setupMode, onDismiss: {
            if let name = pendingFixtureName {
                fixtureName = name
                pendingFixtureName = nil
            }
        }) { mode in
            NavigationStack {
                ITorahAccountSetupSheet(isCreation: mode == .create, fixtureAllowed: isFixtureEnabled) { name in
                    pendingFixtureName = name
                    setupMode = nil
                }
            }
        }
        .confirmationDialog("Sign Out of Test Account", isPresented: $showingSignOut, titleVisibility: .visible) {
            Button("Sign Out of Test Account", role: .destructive) { fixtureName = nil }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only the local test account will be cleared.")
        }
    }

    private func accountLink(_ page: ITorahAccountPage) -> some View {
        SLink(page.title, icon: page.symbol,
              status: fixtureName != nil ? "Preview" : (accountStore.isSignedIn ? "" : "Not Connected")) {
            ITorahAccountDetail(page: page, fixtureName: $fixtureName)
        }
        .accessibilityIdentifier("itorah.account." + page.rawValue)
    }
}

private struct ITorahAccountSetupSheet: View {
    @Environment(\.dismiss) private var dismiss
    let isCreation: Bool
    let fixtureAllowed: Bool
    let onFixture: (String) -> Void
    @State private var name = ""
    @FocusState private var nameFocused: Bool
    private var normalizedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var validName: Bool { !normalizedName.isEmpty && normalizedName.count <= 100 }

    #if DEBUG
    private func completeFixture() {
        guard fixtureAllowed && validName else { return }
        nameFocused = false
        onFixture(normalizedName)
    }
    #endif

    var body: some View {
        Form {
            Section {
                VStack(spacing: 14) {
                    Image(systemName: "person.crop.circle.badge.plus")
                        .font(.system(size: 56))
                        .foregroundStyle(Color.indigo)
                        .accessibilityHidden(true)
                    Text(LocalizedStringKey(isCreation ? "Create iTorah Account" : "Sign In to iTorah"))
                        .font(.title2.bold())
                    Text("One account for your iTorah apps and services.")
                        .font(.body).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.vertical, 16)
                .listRowBackground(Color.clear)
            }
            #if DEBUG
            if fixtureAllowed {
                Section {
                    TextField("Display Name", text: $name)
                        .textContentType(.name)
                        .focused($nameFocused)
                        .submitLabel(.continue)
                        .onSubmit { completeFixture() }
                        .accessibilityIdentifier("itorah.account.fixture.name")
                } header: {
                    Text("Test Account")
                } footer: {
                    Text("Local test accounts are not real iTorah accounts.")
                }
            } else {
                unavailable
            }
            #else
            unavailable
            #endif
        }
        .navigationTitle("iTorah Account")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
                    .accessibilityIdentifier("itorah.account.setup.close")
            }
            #if DEBUG
            if fixtureAllowed {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Continue", action: completeFixture)
                        .disabled(!validName)
                        .accessibilityIdentifier("itorah.account.fixture.continue")
                }
            }
            #endif
        }
        .accessibilityIdentifier("screen.itorahAccount.setup")
    }

    private var unavailable: some View {
        Section {
            Label("Registration Is Not Open Yet", systemImage: "info.circle")
                .accessibilityIdentifier("itorah.account.registrationUnavailable")
            Text("Live identity verification must be enabled before you can create or sign in to an account.")
                .font(.subheadline).foregroundStyle(.secondary)
            Link(destination: ITorahAccountURLs.preview) {
                Label("Open Account Website Preview", systemImage: "arrow.up.right.square")
            }
        } footer: {
            Text("No passwords or payment information are collected by this preview.")
        }
    }
}

private struct ITorahAccountDetail: View {
    let page: ITorahAccountPage
    @Binding var fixtureName: String?
    @State private var showingTitle = true
    @State private var draftName = ""
    @State private var editingName = false

    var body: some View {
        CustomList(title: showingTitle ? page.title : "") {
            Section {
                Placard(title: page.title, icon: page.symbol, description: page.description,
                        isVisible: $showingTitle)
            }
            if fixtureName == nil {
                Section {
                    SLabel("Account Status", icon: "person.crop.circle", status: "Not Connected")
                    Text("Sign in to your iTorah account when account registration becomes available.")
                        .foregroundStyle(.secondary)
                }
            } else {
                #if DEBUG
                fixtureContent
                #endif
            }
            Section {
                Link(destination: ITorahAccountURLs.preview) {
                    Label("Open Account Website Preview", systemImage: "arrow.up.right.square")
                }
            }
        }
        .accessibilityIdentifier("screen.itorahAccount." + page.rawValue)
    }

    #if DEBUG
    @ViewBuilder private var fixtureContent: some View {
        switch page {
        case .personal:
            Section("Test Account") {
                LabeledContent("Display Name", value: fixtureName ?? "")
                Button("Edit Display Name") {
                    draftName = fixtureName ?? ""
                    editingName = true
                }
                .accessibilityIdentifier("itorah.account.fixture.editName")
                .alert("Edit Display Name", isPresented: $editingName) {
                    TextField("Display Name", text: $draftName)
                    Button("Save") {
                        let value = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !value.isEmpty && value.count <= 100 { fixtureName = value }
                    }
                    Button("Cancel", role: .cancel) {}
                }
            }
        case .subscriptions:
            Section("Sample Subscription") {
                SLabel("iTorah Plus", icon: "checkmark.seal", status: "Preview")
                Text("No real subscription or payment is active.").foregroundStyle(.secondary)
            }
        case .ai:
            Section("Sample Usage") {
                LabeledContent("AI Usage", value: "240 / 1000")
                ProgressView(value: 240, total: 1000)
                    .accessibilityLabel("AI Usage")
            }
        case .filtering:
            Section("Sample Usage") {
                LabeledContent("Filtering Usage", value: "32 / 100")
                ProgressView(value: 32, total: 100)
                    .accessibilityLabel("Filtering Usage")
            }
        case .devices:
            Section("Sample Devices") {
                SLabel("iPad", icon: "ipad")
                SLabel("iPhone", icon: "iphone")
                LabeledContent("Device Allowance", value: "2 / 3")
            }
        case .security, .privacy, .support:
            Section {
                Text("This test account does not have a live identity, connected devices, or support records.")
                    .foregroundStyle(.secondary)
            }
        }
        Section {} footer: {
            Text("Local test account — sample information only.")
        }
    }
    #endif
}


private struct ITorahPushSMCPStatusView: View {
    @ObservedObject var coordinator: ITorahPushSMCPCoordinator
    @ObservedObject private var accountStore = ITorahAccountStore.shared
    @State private var showingTitle = true
    @State private var showingAuth = false

    var body: some View {
        CustomList(title: showingTitle ? "Push & Shortcuts Engine" : "") {
            Section {
                Placard(
                    title: "Push & Shortcuts Engine",
                    icon: "bell.badge.fill",
                    description: "Native iTorah APNs push delivery, Shortcuts bridge execution, and Live Activities.",
                    isVisible: $showingTitle
                )
            }
            Section("Device Push Status") {
                SLabel("Push Engine", icon: "bell.badge", status: coordinator.statusBadge)
                if let account = accountStore.activeAccount {
                    LabeledContent("Connected Account", value: account.displayName)
                }
                LabeledContent("Bundle ID", value: ITorahPairingClient.bundleIdentifier)
                LabeledContent("Push Endpoint", value: ITorahPairingClient.endpoint)
                if let key = coordinator.deviceKey {
                    LabeledContent("Device Key", value: String(key.prefix(12)) + "…")
                } else if let code = coordinator.pairingCode {
                    LabeledContent("Pairing Code", value: code)
                }
                Button {
                    Task { await coordinator.enablePushAndRegister() }
                } label: {
                    Label(
                        LocalizedStringKey(coordinator.isRegistering ? "Registering Device…" : "Enable Push & Register Device"),
                        systemImage: "dot.radiowaves.left.and.right"
                    )
                }
                .disabled(coordinator.isRegistering)
                .accessibilityIdentifier("itorah.push.register")
            }
            Section("Account & MCP Connection") {
                if accountStore.isSignedIn {
                    Button {
                        Task { await coordinator.syncPushToSignedInAccount() }
                    } label: {
                        Label("Sync Device Push & MCP Now", systemImage: "arrow.triangle.2.circlepath.circle.fill")
                    }
                    .accessibilityIdentifier("itorah.push.syncNow")
                } else {
                    Button {
                        showingAuth = true
                    } label: {
                        Label("Connect iTorah Account & MCP", systemImage: "link.badge.plus")
                    }
                    .accessibilityIdentifier("itorah.push.connectAccount")
                }
                if let webURL = ITorahPushSMCPCoordinator.buildConnectURL(pushKey: coordinator.deviceKey) {
                    Link(destination: webURL) {
                        Label("Open MCP Web Portal", systemImage: "arrow.up.right.square")
                    }
                }
                Text("Signs in natively and automatically registers this device's push key and personal Shortcuts MCP catalog — no manual copying required.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if let error = coordinator.lastError {
                Section("Status Note") {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if !coordinator.diagnostics.isEmpty {
                Section("Recent Bridge Events") {
                    ForEach(Array(coordinator.diagnostics.enumerated()), id: \.offset) { _, entry in
                        Text(entry)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .accessibilityIdentifier("screen.itorahAccount.pushSmcpEngine")
        .sheet(isPresented: $showingAuth) {
            ITorahAuthView(store: accountStore, initialMode: .signIn) { _ in
                Task { await coordinator.syncPushToSignedInAccount() }
            }
        }
        .onAppear {
            Task { await coordinator.refreshState() }
        }
    }
}
