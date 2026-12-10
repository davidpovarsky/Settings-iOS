import SwiftUI

/// This is the first-party iTorah account, not an Apple or provider credential.
/// The service is not accepting real registrations until the identity backend is ready.
struct ITorahAccountSectionLabel: View {
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color.indigo)
                .frame(width: 60, height: 60)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("iTorah Account").font(.title3.bold())
                Text("One account for your iTorah apps and services.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 3)
    }
}

private enum ITorahAccountURLs {
    static let preview = URL(string: "https://api.itorah.pp.ua/services-demo/")!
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

struct ITorahAccountCenter: View {
    @State private var showingCreate = false
    @State private var showingSignIn = false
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
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 76))
                        .foregroundStyle(Color.indigo)
                        .accessibilityHidden(true)
                    if let fixtureName {
                        Text(fixtureName).font(.title2.bold()).accessibilityIdentifier("itorah.account.name")
                        Text("Test account — local preview").font(.footnote).foregroundStyle(.secondary)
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
            if fixtureName == nil {
                Section {
                    Button {
                        showingCreate = true
                    } label: {
                        SLabel("Create iTorah Account", icon: "person.badge.plus",
                               status: isFixtureEnabled ? "Preview" : "Not Yet Available")
                    }
                    .accessibilityIdentifier("itorah.account.create")
                    Button {
                        showingSignIn = true
                    } label: {
                        SLabel("Sign In to iTorah", icon: "person.crop.circle",
                               status: isFixtureEnabled ? "Preview" : "Not Yet Available")
                    }
                    .accessibilityIdentifier("itorah.account.signin")
                } footer: {
                    Text(LocalizedStringKey(isFixtureEnabled ? "Local test accounts are not real iTorah accounts." :
                        "Live account registration is not available yet. You can explore the services below."))
                }
            }
            Section("Account") {
                accountLink(.personal)
                accountLink(.security)
                accountLink(.privacy)
            }
            Section("iTorah Services") {
                accountLink(.subscriptions)
                accountLink(.filtering)
                accountLink(.ai)
                accountLink(.devices)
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
                Text("The website is a read-only preview. Your existing shared provider accounts are managed separately.")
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
        .sheet(isPresented: $showingCreate) {
            NavigationStack {
                ITorahAccountSetupSheet(isCreation: true, fixtureAllowed: isFixtureEnabled) { name in
                    fixtureName = name
                }
            }
        }
        .sheet(isPresented: $showingSignIn) {
            NavigationStack {
                ITorahAccountSetupSheet(isCreation: false, fixtureAllowed: isFixtureEnabled) { name in
                    fixtureName = name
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
              status: fixtureName == nil ? "Not Connected" : "Preview") {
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
    private var normalizedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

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
                        .accessibilityIdentifier("itorah.account.fixture.name")
                    Button("Continue with Test Account") {
                        guard !normalizedName.isEmpty && normalizedName.count <= 100 else { return }
                        onFixture(normalizedName)
                        dismiss()
                    }
                    .disabled(normalizedName.isEmpty || normalizedName.count > 100)
                    .accessibilityIdentifier("itorah.account.fixture.continue")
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
