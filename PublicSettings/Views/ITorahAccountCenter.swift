import iTorahAccountKit
import iTorahAccountUI
import iTorahConduitKit
import SwiftUI

struct ITorahAccountSectionLabel: View {
    @ObservedObject private var accountStore = ITorahAccountStore.shared

    var body: some View {
        HStack(spacing: 12) {
            ITorahAccountAvatar(
                account: accountStore.activeAccount,
                size: 58,
                showStatusRing: false
            )
            VStack(alignment: .leading, spacing: 3) {
                if let account = accountStore.activeAccount {
                    Text(account.displayName).font(.title3.bold())
                    Text("iTorah Account")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("iTorah Account").font(.title3.bold())
                    Text("Sign In to iTorah")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 3)
    }
}

struct ITorahAccountCenter: View {
    @EnvironmentObject private var pushSMCP: ITorahPushSMCPCoordinator
    @ObservedObject private var accountStore = ITorahAccountStore.shared
    @State private var nativeAuthMode: ITorahAuthMode?

    var body: some View {
        CustomList(title: "iTorah Account", topPadding: true) {
            Section {
                VStack(spacing: 10) {
                    ITorahAccountAvatar(
                        account: accountStore.activeAccount,
                        size: 84,
                        showStatusRing: false
                    )
                    if let account = accountStore.activeAccount {
                        Text(account.displayName)
                            .font(.title2.bold())
                            .accessibilityIdentifier("itorah.account.name")
                        if account.username != account.displayName && !account.username.isEmpty {
                            Text(account.username)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Text("iTorah Account").font(.title2.bold())
                    }
                }
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
                .padding(.vertical, 12)
                .listRowBackground(Color.clear)
            }

            if !accountStore.isSignedIn {
                Section {
                    Button {
                        nativeAuthMode = .signUp
                    } label: {
                        SLabel("Create iTorah Account", icon: "person.badge.plus")
                    }
                    .accessibilityIdentifier("itorah.account.create")
                    Button {
                        nativeAuthMode = .signIn
                    } label: {
                        SLabel("Sign In to iTorah", icon: "person.crop.circle")
                    }
                    .accessibilityIdentifier("itorah.account.signin")
                }
            }

            Section("Account") {
                SLink("Personal Information", icon: "person.text.rectangle") {
                    ITorahPersonalInfoView()
                }
                .accessibilityIdentifier("itorah.account.personal")

                SLink("Sign-In & Security", icon: "lock.shield") {
                    ITorahAccountSecurityView()
                }
                .accessibilityIdentifier("itorah.account.security")

                SLink("Connected Accounts & Services", icon: "person.badge.key.fill") {
                    ITorahConnectedServicesView(store: accountStore)
                }
                .accessibilityIdentifier("itorah.account.connectedServices")
            }

            Section {
                SLink("AI Agents & MCP", icon: "sparkles") {
                    ITorahMCPHubView(store: accountStore)
                }
                .accessibilityIdentifier("itorah.account.mcpHub")

                SLink("Your Devices", icon: "laptopcomputer.and.iphone") {
                    ITorahDevicesView()
                }
                .accessibilityIdentifier("itorah.account.devices")

                SLink("Connected iTorah Apps", icon: "square.grid.2x2.fill") {
                    AppsView()
                }
                .accessibilityIdentifier("itorah.account.apps")
            }

            if accountStore.isSignedIn {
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
        }
        .accessibilityIdentifier("screen.itorahAccount")
        .task {
            await accountStore.refreshActiveProfile()
        }
        .sheet(item: $nativeAuthMode) { mode in
            ITorahAuthView(store: accountStore, initialMode: mode) { _ in
                Task {
                    await pushSMCP.syncPushToSignedInAccount()
                    ITorahConduitSyncEngine.shared.reconcileBackgroundLocation()
                }
            }
        }
    }
}

private struct ITorahPersonalInfoView: View {
    @ObservedObject private var accountStore = ITorahAccountStore.shared
    @State private var draftName = ""
    @State private var isSaving = false
    @State private var saved = false
    @State private var errorMessage: String?

    var body: some View {
        CustomList(title: "Personal Information", topPadding: true) {
            if let account = accountStore.activeAccount {
                Section("Display Name") {
                    TextField("Display Name", text: $draftName)
                        .textContentType(.name)
                    Button {
                        Task { await save() }
                    } label: {
                        HStack {
                            Text("Save")
                            Spacer()
                            if isSaving {
                                ProgressView()
                            } else if saved {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    .disabled(isSaving || draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || draftName.trimmingCharacters(in: .whitespacesAndNewlines) == account.displayName)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    LabeledContent("Email", value: account.username)
                    LabeledContent("Account ID") {
                        Text(String(account.subject.prefix(24)) + "…")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                Section {
                    Text("Not Connected").foregroundStyle(.secondary)
                }
            }
        }
        .onAppear {
            draftName = accountStore.activeAccount?.displayName ?? ""
        }
        .onChange(of: draftName) { _, _ in saved = false }
    }

    private func save() async {
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await accountStore.updateDisplayName(trimmed)
            saved = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ITorahAccountSecurityView: View {
    @EnvironmentObject private var model: SettingsModel
    @ObservedObject private var accountStore = ITorahAccountStore.shared
    @State private var confirmRevoke = false
    @State private var revoking = false
    @State private var revokedDone = false

    private var connectedIdentities: [ITorahExternalProvider] {
        accountStore.providers.filter { $0.connected && $0.supportsLogin }
    }

    var body: some View {
        CustomList(title: "Sign-In & Security", topPadding: true) {
            Section {
                SLabel("Authentication", icon: "lock.fill", status: model.biometricName)
            }

            if !connectedIdentities.isEmpty {
                Section("Sign-In Methods") {
                    ForEach(connectedIdentities) { provider in
                        LabeledContent(provider.localizedTitle) {
                            Text(provider.connectedEmail ?? "")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if accountStore.isSignedIn {
                Section {
                    Button(role: .destructive) {
                        confirmRevoke = true
                    } label: {
                        HStack {
                            Text("Sign Out Other Devices")
                            Spacer()
                            if revoking {
                                ProgressView()
                            } else if revokedDone {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                    .disabled(revoking)
                }
            }
        }
        .task {
            await accountStore.refreshProviders()
        }
        .confirmationDialog("Sign Out Other Devices", isPresented: $confirmRevoke, titleVisibility: .visible) {
            Button("Sign Out Other Devices", role: .destructive) {
                Task {
                    revoking = true
                    defer { revoking = false }
                    try? await accountStore.revokeOtherSessions()
                    revokedDone = true
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct ITorahDevicesView: View {
    @ObservedObject private var accountStore = ITorahAccountStore.shared

    var body: some View {
        CustomList(title: "Your Devices", topPadding: true) {
            if !accountStore.isSignedIn {
                Section {
                    Text("Not Connected").foregroundStyle(.secondary)
                }
            } else if accountStore.devices.isEmpty {
                Section {
                    HStack(spacing: 12) {
                        IconView(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(UIDevice.current.name)
                                .font(.body)
                            Text("This Device")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            } else {
                Section {
                    ForEach(accountStore.devices) { device in
                        HStack(spacing: 12) {
                            IconView(iconName(for: device.name))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(device.name)
                                    .font(.body)
                                if device.toolCount > 0 {
                                    Text("\(device.toolCount) MCP")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if device.pushEnabled {
                                Image(systemName: "bell.badge.fill")
                                    .font(.caption)
                                    .foregroundStyle(.green)
                            }
                        }
                    }
                }
            }
        }
        .refreshable {
            await accountStore.refreshDevices()
        }
        .task {
            await accountStore.refreshDevices()
        }
    }

    private func iconName(for name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("ipad") { return "ipad" }
        if lower.contains("mac") { return "laptopcomputer" }
        return "iphone"
    }
}
