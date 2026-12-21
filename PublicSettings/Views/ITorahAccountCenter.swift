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
                    Text(SettingsUICatalog.Brand.appName)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(SettingsUICatalog.Brand.appName).font(.title3.bold())
                    Text(SettingsUICatalog.Copy.signInToAccount.localized)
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
        CustomList(title: SettingsUICatalog.Brand.appName, topPadding: true) {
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
                        SLabel(SettingsUICatalog.Copy.createAccount.localized, iconSpec: SettingsUICatalog.Icons.createAccount)
                    }
                    .accessibilityIdentifier("itorah.account.create")
                    Button {
                        nativeAuthMode = .signIn
                    } label: {
                        SLabel(SettingsUICatalog.Copy.signInToAccount.localized, iconSpec: SettingsUICatalog.Icons.signIn)
                    }
                    .accessibilityIdentifier("itorah.account.signin")
                }
            }

            Section("Account") {
                SLink(SettingsUICatalog.Copy.personalInformation.localized, iconSpec: SettingsUICatalog.Icons.personalInfo) {
                    ITorahPersonalInfoView()
                }
                .accessibilityIdentifier("itorah.account.personal")

                SLink(SettingsUICatalog.Copy.signInAndSecurity.localized, iconSpec: SettingsUICatalog.Icons.signInSecurity) {
                    ITorahAccountSecurityView()
                }
                .accessibilityIdentifier("itorah.account.security")

                SLink(SettingsUICatalog.Copy.connectedServices.localized, iconSpec: SettingsUICatalog.Icons.connectedServices) {
                    ITorahConnectedServicesView(store: accountStore) {
                        SettingsDestination(route: .permissions)
                    }
                }
                .accessibilityIdentifier("itorah.account.connectedServices")
            }

            Section {
                SLink(SettingsUICatalog.Copy.yourDevices.localized, iconSpec: SettingsUICatalog.Icons.yourDevices) {
                    ITorahDevicesView()
                }
                .accessibilityIdentifier("itorah.account.devices")

                SLink(SettingsUICatalog.Copy.serviceAccounts.localized, iconSpec: SettingsUICatalog.Icons.serviceAccounts) {
                    AccountsView()
                }
                .accessibilityIdentifier("itorah.account.providerAccounts")
            }

            if accountStore.isSignedIn {
                let otherSessions = accountStore.visibleOtherSessions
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
                        SLabel(SettingsUICatalog.Copy.addAnotherAccount.localized, iconSpec: SettingsUICatalog.Icons.addAnotherAccount)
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
        .sheet(item: $nativeAuthMode) { mode in
            ITorahAuthView(store: accountStore, initialMode: mode) { _ in
                Task {
                    await pushSMCP.syncPushToSignedInAccount()
                    ITorahConduitSyncEngine.shared.reconcileBackgroundLocation()
                }
            }
            .presentationSizing(.page)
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
                    HStack {
                        Image(systemName: "person.fill")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        TextField("Display Name", text: $draftName)
                            .textContentType(.name)
                            .accessibilityLabel(Text("Display Name"))
                            .disabled(isSaving)
                    }
                    Button {
                        Task { await save(subject: account.subject) }
                    } label: {
                        HStack {
                            Text("Save")
                            Spacer()
                            if isSaving {
                                ProgressView()
                            } else if saved {
                                ITorahInlineCheckmarkBadge(animateOnAppear: true, size: 18)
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
                    if !account.username.isEmpty {
                        LabeledContent {
                            Text(verbatim: account.username).privacySensitive()
                        } label: {
                            Label("Username", systemImage: account.username.contains("@") ? "envelope" : "person.crop.circle")
                        }
                    }
                    ForEach(accountStore.providers.filter { $0.connected && $0.supportsLogin }) { provider in
                        if let email = provider.connectedEmail?.trimmingCharacters(in: .whitespacesAndNewlines),
                           !email.isEmpty {
                            LabeledContent {
                                Text(verbatim: email).privacySensitive()
                            } label: {
                                Label {
                                    VStack(alignment: .leading) {
                                        Text("Email")
                                        Text(provider.localizedTitle)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                } icon: {
                                    Image(systemName: "envelope")
                                }
                            }
                        }
                    }
                }
            } else {
                Section {
                    Text("Not Connected").foregroundStyle(.secondary)
                }
            }
        }
        .onChange(of: accountStore.activeAccount?.subject, initial: true) { _, _ in
            draftName = accountStore.activeAccount?.displayName ?? ""
            errorMessage = nil
            saved = false
        }
        .task(id: accountStore.activeAccount?.subject) {
            if accountStore.isSignedIn { await accountStore.refreshProviders() }
        }
        .onChange(of: draftName) { _, _ in saved = false }
    }

    private func save(subject: String) async {
        guard accountStore.activeAccount?.subject == subject, !isSaving else { return }
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            try await accountStore.updateDisplayName(trimmed)
            guard accountStore.activeAccount?.subject == subject else { return }
            saved = true
        } catch {
            guard accountStore.activeAccount?.subject == subject else { return }
            errorMessage = error.localizedDescription
        }
    }
}

struct ITorahAccountSecurityView: View {
    @EnvironmentObject private var model: SettingsModel
    @ObservedObject private var accountStore = ITorahAccountStore.shared
    @State private var confirmRevoke = false
    @State private var revoking = false
    @State private var revokedDone = false
    @State private var revokeFailed = false

    private var connectedIdentities: [ITorahExternalProvider] {
        accountStore.providers.filter { $0.connected && $0.supportsLogin }
    }

    var body: some View {
        CustomList(title: "Sign-In & Security", topPadding: true) {
            Section {
                SLabel("Authentication", iconSpec: SettingsUICatalog.Icons.authentication, status: model.biometricName)
            }

            if !connectedIdentities.isEmpty {
                Section("Sign-In Methods") {
                    ForEach(connectedIdentities) { provider in
                        Label {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(provider.localizedTitle)
                                if let email = provider.connectedEmail, !email.isEmpty {
                                    Text(verbatim: email)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .privacySensitive()
                                }
                            }
                        } icon: {
                            ITorahExternalBrandIcon(provider.id, size: 28)
                        }
                        .accessibilityElement(children: .combine)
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
                    if revokeFailed {
                        Text("Could not sign out other devices. Try again.")
                            .foregroundStyle(.red)
                    }
                }
            }
        }
        .accessibilityIdentifier("screen.security")
        .task(id: accountStore.activeAccount?.subject) {
            await accountStore.refreshProviders()
        }
        .confirmationDialog("Sign Out Other Devices", isPresented: $confirmRevoke, titleVisibility: .visible) {
            Button("Sign Out Other Devices", role: .destructive) {
                Task {
                    revoking = true
                    defer { revoking = false }
                    revokedDone = false
                    revokeFailed = false
                    do {
                        try await accountStore.revokeOtherSessions()
                        revokedDone = true
                        await accountStore.refreshDevices()
                    } catch {
                        revokeFailed = true
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct ITorahDevicesView: View {
    @ObservedObject private var accountStore = ITorahAccountStore.shared

    var body: some View {
        CustomList(title: SettingsUICatalog.Copy.yourDevices.localized, topPadding: true) {
            if !accountStore.isSignedIn {
                Section {
                    Text("Not Connected").foregroundStyle(.secondary)
                }
            } else if accountStore.devices.isEmpty {
                Section {
                    HStack(spacing: 12) {
                        IconView(spec: SettingsUICatalog.Icons.currentDeviceIcon)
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
                            IconView(spec: SettingsUICatalog.Icons.deviceIcon(for: device.name))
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
        .task(id: accountStore.activeAccount?.subject) {
            await accountStore.refreshDevices()
        }
    }
}
