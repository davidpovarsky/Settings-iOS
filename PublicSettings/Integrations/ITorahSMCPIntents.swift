import AppIntents
import Foundation
import iTorahAccountKit
import iTorahShortcutsKit

enum ITorahSMCPError: LocalizedError {
    case notSignedIn
    case invalidEndpoint
    case invalidJobID
    case httpError(Int, String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .notSignedIn:
            return NSLocalizedString("Sign in to your iTorah Account first.", comment: "")
        case .invalidEndpoint:
            return NSLocalizedString("Invalid SMCP server endpoint.", comment: "")
        case .invalidJobID:
            return NSLocalizedString("A valid SMCP job ID is required.", comment: "")
        case .httpError(let code, let detail):
            return detail.isEmpty ? "SMCP server error (HTTP \(code))" : "SMCP server error (HTTP \(code)): \(detail)"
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
    static func resolveBearerToken() throws -> String {
        ITorahAccountStore.shared.reloadFromSharedKeychain()
        guard let token = ITorahAccountStore.shared.activeSession?.sessionToken,
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ITorahSMCPError.notSignedIn
        }
        return token
    }

    static func parseServerNames(from raw: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        if let data = trimmed.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) {
            if let list = obj as? [String] {
                return list.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            }
            if let dict = obj as? [String: Any] {
                return dict.keys.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.sorted()
            }
        }
        return trimmed
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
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
            let detail = String(data: data, encoding: .utf8) ?? ""
            throw ITorahSMCPError.httpError(http.statusCode, detail)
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
        return try await postJSON(path: "registry/server", body: body, bearerToken: bearerToken)
    }

    func syncManifest(serversRaw: String, bearerToken: String) async throws -> String {
        let servers = Self.parseServerNames(from: serversRaw)
        let body: [String: Any] = ["servers": servers]
        return try await postJSON(path: "registry/manifest", body: body, bearerToken: bearerToken)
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

    private func postJSON(path: String, body: [String: Any], bearerToken: String) async throws -> String {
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
        let text = String(data: data, encoding: .utf8) ?? ""
        guard (200..<300).contains(http.statusCode) else {
            throw ITorahSMCPError.httpError(http.statusCode, text)
        }
        return text.isEmpty ? #"{"ok":true}"# : text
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
        SMCPShortcutInstallTracker.recordRun()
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
        let reply = try await SMCPBridgeClient().syncServer(
            serverName: serverName,
            definitions: definitions,
            modified: modified ?? "",
            bearerToken: token
        )
        return .result(value: reply)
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
        SMCPShortcutInstallTracker.recordRun()
        let token = try await SMCPBridgeClient.resolveBearerToken()
        let reply = try await SMCPBridgeClient().syncManifest(serversRaw: servers, bearerToken: token)
        return .result(value: reply)
    }
}


enum SMCPShortcutInstallTracker {
    static let appGroupID = "group.com.itorah.shared"

    static func recordRun(name: String = "iTorah SMCP", version: String = "2.1") {
        let now = Date().timeIntervalSince1970
        guard let defaults = UserDefaults(suiteName: appGroupID) else { return }
        defaults.set(true, forKey: "itorah.smcp.shortcut.installed")
        defaults.set(name, forKey: "itorah.smcp.shortcut.name")
        defaults.set(version, forKey: "itorah.smcp.shortcut.version")
        if defaults.double(forKey: "itorah.smcp.shortcut.installedAt") <= 0 {
            defaults.set(now, forKey: "itorah.smcp.shortcut.installedAt")
        }
        defaults.set(now, forKey: "itorah.smcp.shortcut.lastRunAt")
        let nextCount = defaults.integer(forKey: "itorah.smcp.shortcut.runCount") + 1
        defaults.set(nextCount, forKey: "itorah.smcp.shortcut.runCount")
    }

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

        SMCPShortcutInstallTracker.recordRun(name: finalName, version: finalVer)
        await SMCPShortcutInstallTracker.consumePendingLocalTriggerNotification()

        if let token = try? await SMCPBridgeClient.resolveBearerToken(),
           let reply = try? await SMCPBridgeClient().reportShortcutInstalled(
               shortcutName: finalName,
               shortcutVersion: finalVer,
               bearerToken: token
           ) {
            return .result(value: reply)
        }
        return .result(value: #"{"ok":true,"installed":true}"#)
    }
}
