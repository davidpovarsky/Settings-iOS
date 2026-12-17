import AppIntents
import Foundation
import iTorahAccountKit
import iTorahShortcutsKit

enum ITorahSMCPError: LocalizedError {
    case notSignedIn
    case invalidEndpoint
    case invalidJobID
    case invalidManifest
    case skippedDefinition
    case rejected
    case httpError(Int)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return NSLocalizedString("Sign in to your iTorah Account first.", comment: "")
        case .invalidEndpoint:
            return NSLocalizedString("Invalid SMCP server endpoint.", comment: "")
        case .invalidJobID:
            return NSLocalizedString("A valid SMCP job ID is required.", comment: "")
        case .invalidManifest:
            return NSLocalizedString("A nonempty SMCP server list is required.", comment: "")
        case .skippedDefinition, .rejected:
            return NSLocalizedString("The SMCP server rejected the request.", comment: "")
        case .httpError(let code):
            return "SMCP server error (HTTP \(code))"
        case .invalidResponse:
            return NSLocalizedString("Unexpected response from the SMCP server.", comment: "")
        }
    }
}

struct SMCPBridgeClient: Sendable {
    let baseURL: URL
    let session: URLSession

    init(
        baseURL: URL = Self.defaultBaseURL,
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.session = session
    }

    static var defaultBaseURL: URL {
        if let raw = Bundle.main.infoDictionary?["iTorahSMCPBaseURL"] as? String,
           let url = URL(string: raw),
           url.scheme == "https" {
            return url
        }
        return URL(string: "https://mcp.itorah.pp.ua/smcp-api")!
    }

    @MainActor
    static func resolveSession() throws -> ITorahAccountSession {
        ITorahAccountStore.shared.reloadFromSharedKeychain()
        guard let session = ITorahAccountStore.shared.activeSession,
              !session.sessionToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ITorahSMCPError.notSignedIn
        }
        return session
    }

    @MainActor
    static func resolveBearerToken() throws -> String {
        try resolveSession().sessionToken
    }

    static func parseServerNames(from raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let names: [String]
        if let object = try? JSONSerialization.jsonObject(with: Data(trimmed.utf8), options: [.fragmentsAllowed]) {
            if let list = object as? [String] {
                names = list
            } else if let dictionary = object as? [String: Any] {
                names = dictionary.keys.sorted()
            } else {
                return []
            }
        } else {
            // Malformed structured input must not be reinterpreted as a server name.
            guard !trimmed.hasPrefix("{"), !trimmed.hasPrefix("[") else { return [] }
            names = trimmed.components(separatedBy: .newlines)
        }

        let normalized = names.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var seen = Set<String>()
        return normalized.filter { seen.insert($0).inserted }
    }

    static func enrichNextJobPayload(_ data: Data) throws -> String {
        guard let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let jobID = obj["id"] as? String, !jobID.isEmpty,
              let server = obj["server"] as? String, !server.isEmpty,
              let toolName = obj["name"] as? String, !toolName.isEmpty else {
            throw ITorahSMCPError.invalidResponse
        }
        let args = obj["args"] ?? [String: Any]()
        let action = (obj["action"] as? String) ?? "smcp"
        let enriched: [String: Any] = [
            "hasRequest": true,
            "id": jobID,
            "status": "pending",
            "action": action,
            "server": server,
            "name": toolName,
            "args": args,
            "functionCall": [
                "name": toolName,
                "args": args,
            ],
        ]
        let out = try JSONSerialization.data(withJSONObject: enriched, options: [.sortedKeys])
        guard let str = String(data: out, encoding: .utf8) else {
            throw ITorahSMCPError.invalidResponse
        }
        return str
    }

    func fetchNextJob(jobID: String? = nil, bearerToken: String) async throws -> String {
        var components = URLComponents(url: baseURL.appendingPathComponent("next"), resolvingAgainstBaseURL: false)
        let cleanedID = jobID?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanedID.isEmpty {
            components?.queryItems = [URLQueryItem(name: "id", value: cleanedID)]
        }
        guard let url = components?.url else { throw ITorahSMCPError.invalidEndpoint }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ITorahSMCPError.invalidResponse
        }
        if http.statusCode == 204 {
            return #"{"hasRequest":false}"#
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ITorahSMCPError.httpError(http.statusCode)
        }
        return try Self.enrichNextJobPayload(data)
    }

    func submitResult(
        jobID: String,
        responseText: String,
        success: Bool = true,
        errorCode: String? = nil,
        bearerToken: String
    ) async throws -> String {
        let cleanedID = jobID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanedID.isEmpty else { throw ITorahSMCPError.invalidJobID }

        let resultEnvelope: [String: Any]
        if success {
            resultEnvelope = [
                "success": true,
                "response": responseText,
            ]
        } else {
            let errVal = (errorCode?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
                ?? (responseText.isEmpty ? "shortcut_error" : responseText)
            resultEnvelope = [
                "success": false,
                "error": errVal,
            ]
        }
        let body: [String: Any] = [
            "id": cleanedID,
            "result": resultEnvelope,
        ]
        return try await postJSON(path: "result", body: body, bearerToken: bearerToken)
    }

    func syncServer(
        serverName: String,
        definitions: String,
        modified: String = "",
        bearerToken: String
    ) async throws -> String {
        let body: [String: Any] = [
            "server": serverName.trimmingCharacters(in: .whitespacesAndNewlines),
            "modified": modified.trimmingCharacters(in: .whitespacesAndNewlines),
            "definitions": definitions,
        ]
        let text = try await postJSON(path: "registry/server", body: body, bearerToken: bearerToken)
        guard let receipt = try? JSONDecoder().decode(ServerReceipt.self, from: Data(text.utf8)),
              receipt.ok, receipt.server == serverName.trimmingCharacters(in: .whitespacesAndNewlines),
              receipt.toolCount > 0 else { throw ITorahSMCPError.invalidResponse }
        return text
    }

    private struct ServerReceipt: Decodable {
        let ok: Bool
        let server: String
        let toolCount: Int
    }

    struct Catalog: Decodable {
        struct Entry: Decodable {
            let server: String
            let toolCount: Int
        }
        let servers: [Entry]
        let serverCount: Int
        let toolCount: Int

        func checkedNames() throws -> [String] {
            let names = servers.map { $0.server }
            guard names.count == serverCount, Set(names).count == serverCount,
                  servers.allSatisfy({ !$0.server.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.toolCount > 0 }),
                  serverCount == 0 ? toolCount == 0 : toolCount > 0 else {
                throw ITorahSMCPError.invalidResponse
            }
            return names
        }
    }

    private struct ManifestReceipt: Decodable {
        let servers: [String]
        let serverCount: Int
        let ok: Bool
    }

    private func catalog(bearerToken: String) async throws -> Catalog {
        var request = URLRequest(url: baseURL.appendingPathComponent("registry"),
                                 cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ITorahSMCPError.invalidResponse }
        guard http.statusCode == 200 else { throw ITorahSMCPError.httpError(http.statusCode) }
        return try JSONDecoder().decode(Catalog.self, from: data)
    }

    func syncManifest(serversRaw: String, bearerToken: String) async throws -> String {
        let servers = Self.parseServerNames(from: serversRaw)
        guard !servers.isEmpty else { throw ITorahSMCPError.invalidManifest }
        // A folder scan cannot authorize removing other servers. Preserve order,
        // since the gateway resolves duplicate tool names by the first server.
        let previous = try await catalog(bearerToken: bearerToken).checkedNames()
        let active = Set(previous)
        let merged = previous + servers.filter { !active.contains($0) }
        guard merged.count <= 64 else { throw ITorahSMCPError.invalidManifest }
        try Task.checkCancellation()
        if merged != previous {
            let reply = try await postJSON(path: "registry/manifest", body: ["servers": merged], bearerToken: bearerToken)
            let receipt = try JSONDecoder().decode(ManifestReceipt.self, from: Data(reply.utf8))
            guard receipt.ok, receipt.serverCount == merged.count, receipt.servers == merged else {
                throw ITorahSMCPError.invalidResponse
            }
        }
        let readback = try await catalog(bearerToken: bearerToken)
        guard try readback.checkedNames() == merged else { throw ITorahSMCPError.invalidResponse }
        // The legacy protocol has no authoritative inventory or per-run ID.
        let result: [String: Any] = ["ok": true, "servers": merged, "serverCount": merged.count,
                                    "toolCount": readback.toolCount, "full_inventory_verified": false]
        return String(decoding: try JSONSerialization.data(withJSONObject: result), as: UTF8.self)
    }

    func reportShortcutInstalled(
        shortcutName: String,
        shortcutVersion: String,
        bearerToken: String
    ) async throws -> String {
        let body: [String: Any] = [
            "shortcut_name": shortcutName,
            "shortcut_version": shortcutVersion,
        ]
        return try await postJSON(path: "shortcut-installed", body: body, bearerToken: bearerToken)
    }

    private func postJSON(
        path: String,
        body: [String: Any],
        bearerToken: String
    ) async throws -> String {
        let url = baseURL.appendingPathComponent(path)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("Bearer \(bearerToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ITorahSMCPError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw ITorahSMCPError.httpError(http.statusCode)
        }
        guard let text = String(data: data, encoding: .utf8) else {
            throw ITorahSMCPError.invalidResponse
        }
        let reply = try? JSONDecoder().decode(Acknowledgment.self, from: data)
        if path == "registry/server", reply?.ok == false, reply?.skipped == true,
           reply?.reason == "non_smcp_output" || reply?.reason == "no_valid_tools" {
            throw ITorahSMCPError.skippedDefinition
        }
        guard reply?.wasRejected != true else { throw ITorahSMCPError.rejected }
        return text
    }

    static func acknowledgesRegistration(_ text: String) -> Bool {
        guard let response = try? JSONDecoder().decode(Acknowledgment.self, from: Data(text.utf8)) else {
            return false
        }
        return !response.wasRejected && response.installed != false
            && (response.ok == true || response.installed == true)
    }

    private struct Acknowledgment: Decodable {
        let ok: Bool?
        let success: Bool?
        let skipped: Bool?
        let reason: String?
        let installed: Bool?
        let error: String?

        var wasRejected: Bool {
            ok == false || success == false || error?.isEmpty == false
        }
    }
}

public struct GetPendingSMCPRequestIntent: AppIntent {
    public static let title: LocalizedStringResource = "Get Pending SMCP Request"
    public static let description = IntentDescription("Fetches the next pending Shortcuts MCP request for your signed-in iTorah Account without tokens or URLs.")
    public static let supportedModes: IntentModes = [.background]

    @Parameter(title: "Job ID (optional)")
    public var jobID: String?

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let token = try await SMCPBridgeClient.resolveBearerToken()
        let json = try await SMCPBridgeClient().fetchNextJob(jobID: jobID, bearerToken: token)
        return .result(value: json)
    }
}

public struct SubmitSMCPResultIntent: AppIntent {
    public static let title: LocalizedStringResource = "Submit SMCP Result"
    public static let description = IntentDescription("Sends the executed Shortcut result back to your signed-in iTorah Account SMCP hub.")
    public static let supportedModes: IntentModes = [.background]

    @Parameter(title: "Job ID")
    public var jobID: String

    @Parameter(title: "Response", default: "")
    public var response: String

    @Parameter(title: "Success", default: true)
    public var success: Bool

    @Parameter(title: "Error Code")
    public var errorCode: String?

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let token = try await SMCPBridgeClient.resolveBearerToken()
        let reply = try await SMCPBridgeClient().submitResult(
            jobID: jobID,
            responseText: response,
            success: success,
            errorCode: errorCode,
            bearerToken: token
        )
        return .result(value: reply)
    }
}

public struct SyncSMCPServerIntent: AppIntent {
    public static let title: LocalizedStringResource = "Sync SMCP Server"
    public static let description = IntentDescription("Uploads a Shortcuts MCP server definition to your personal iTorah SMCP catalog.")
    public static let supportedModes: IntentModes = [.background]

    @Parameter(title: "Server Name")
    public var serverName: String

    @Parameter(title: "Definitions")
    public var definitions: String

    @Parameter(title: "Modified Date")
    public var modified: String?

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let token = try await SMCPBridgeClient.resolveBearerToken()
        do {
            let reply = try await SMCPBridgeClient().syncServer(
                serverName: serverName,
                definitions: definitions,
                modified: modified ?? "",
                bearerToken: token
            )
            return .result(value: reply)
        } catch ITorahSMCPError.skippedDefinition {
            // One non-SMCP result must not abort the remaining Shortcuts loop.
            return .result(value: #"{"ok":false,"skipped":true,"toolCount":0}"#)
        }
    }
}

public struct SyncSMCPManifestIntent: AppIntent {
    public static let title: LocalizedStringResource = "Sync SMCP Server List"
    public static let description = IntentDescription("Updates the list of active Shortcuts MCP servers in your personal iTorah catalog.")
    public static let supportedModes: IntentModes = [.background]

    @Parameter(title: "Servers")
    public var servers: String

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let token = try await SMCPBridgeClient.resolveBearerToken()
        let reply = try await SMCPBridgeClient().syncManifest(serversRaw: servers, bearerToken: token)
        return .result(value: reply)
    }
}


enum SMCPShortcutInstallTracker {
    static let appGroupID = "group.com.itorah.shared"

    static func consumePendingLocalTriggerNotification() async {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let pendingID = defaults.string(forKey: "itorah.smcp.pendingLocalTriggerID"),
              !pendingID.isEmpty else {
            return
        }
        defaults.removeObject(forKey: "itorah.smcp.pendingLocalTriggerID")
        _ = try? await iTorahBridge.shared.receive(id: pendingID, remove: true)
    }
}

public struct RegisterSMCPShortcutIntent: AppIntent {
    public static let title: LocalizedStringResource = "Register SMCP Shortcut"
    public static let description = IntentDescription("Confirms in iTorah Account that the unified iTorah SMCP shortcut is installed and active on this device.")
    public static let supportedModes: IntentModes = [.background]

    @Parameter(title: "Shortcut Name", default: "iTorah SMCP")
    public var shortcutName: String

    @Parameter(title: "Shortcut Version", default: "2.1")
    public var shortcutVersion: String

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let cleanName = shortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = cleanName.isEmpty ? "iTorah SMCP" : cleanName
        let cleanVer = shortcutVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalVer = cleanVer.isEmpty ? "2.1" : cleanVer

        await SMCPShortcutInstallTracker.consumePendingLocalTriggerNotification()
        let session = try await SMCPBridgeClient.resolveSession()
        let reply = try await SMCPBridgeClient().reportShortcutInstalled(
            shortcutName: finalName,
            shortcutVersion: finalVer,
            bearerToken: session.sessionToken
        )
        if SMCPBridgeClient.acknowledgesRegistration(reply) {
            try await Self.recordRegistration(for: session, name: finalName, version: finalVer)
        }
        return .result(value: reply)
    }

    @MainActor
    private static func recordRegistration(for session: ITorahAccountSession, name: String, version: String) throws {
        let current = try SMCPBridgeClient.resolveSession()
        guard current.sessionToken == session.sessionToken,
              let defaults = UserDefaults(suiteName: SMCPShortcutInstallTracker.appGroupID) else {
            return
        }
        try ITorahSMCPDeviceRegistration.record(subject: session.id, name: name, version: version, in: defaults)
    }
}
