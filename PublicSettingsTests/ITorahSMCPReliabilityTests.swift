import Foundation
import XCTest
@testable import iTorahSettings

final class ITorahSMCPReliabilityTests: XCTestCase {
    func testLegacyInventoryFormatsPreserveNamesAndRejectMalformedInput() {
        XCTAssertEqual(
            SMCPBridgeClient.parseServerNames(from: #"{"Notes Server":"true","Calendar Server":"true"}"#),
            ["Calendar Server", "Notes Server"]
        )
        XCTAssertEqual(
            SMCPBridgeClient.parseServerNames(from: "Calendar Server\nNotes Server\n Calendar Server "),
            ["Calendar Server", "Notes Server"]
        )
        XCTAssertEqual(SMCPBridgeClient.parseServerNames(from: #"["Calendar Server", " Notes Server "]"#),
                       ["Calendar Server", "Notes Server"])
        XCTAssertEqual(SMCPBridgeClient.parseServerNames(from: #"{"Calendar Server":"true""#), [])
        XCTAssertEqual(SMCPBridgeClient.parseServerNames(from: #"["Calendar Server", 4]"#), [])
        XCTAssertEqual(SMCPBridgeClient.parseServerNames(from: "[]"), [])
        XCTAssertEqual(SMCPBridgeClient.parseServerNames(from: "{}"), [])
    }

    func testLegacyMergeRequiresReadbackAndKeepsPreviouslyActiveServers() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CatalogProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        for host in ["merged", "stale", "badReceipt"] {
            let client = SMCPBridgeClient(baseURL: URL(string: "https://\(host.lowercased()).example.invalid")!, session: session)
            do {
                let reply = try await client.syncManifest(serversRaw: "New Server", bearerToken: "test-token")
                XCTAssertEqual(host, "merged")
                let json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any])
                XCTAssertEqual(json["servers"] as? [String], ["Older Server", "New Server"])
                XCTAssertEqual(json["full_inventory_verified"] as? Bool, false)
            } catch ITorahSMCPError.invalidResponse {
                XCTAssertNotEqual(host, "merged")
            }
        }
    }

    func testOnlyExplicitDefinitionSkipsAreRecoverable() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [CatalogProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        for host in ["skip", "other", "valid"] {
            let client = SMCPBridgeClient(baseURL: URL(string: "https://\(host).example.invalid")!, session: session)
            do {
                _ = try await client.syncServer(serverName: "New Server", definitions: "sample", bearerToken: "test-token")
                XCTAssertEqual(host, "valid")
            } catch ITorahSMCPError.skippedDefinition { XCTAssertEqual(host, "skip") }
              catch ITorahSMCPError.rejected { XCTAssertEqual(host, "other") }
        }
    }

    func testEmptyManifestIsRejectedBeforeNetworkRequest() async {
        let client = SMCPBridgeClient(baseURL: URL(string: "https://example.invalid")!)
        do {
            _ = try await client.syncManifest(serversRaw: "{}", bearerToken: "test-token")
            XCTFail("An empty manifest should fail.")
        } catch ITorahSMCPError.invalidManifest {
            // The network endpoint must never receive an empty legacy inventory.
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testRegistrationRequiresExplicitAcknowledgmentWithoutBreakingLegacyHTTPResponses() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SMCPSampleURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        for (host, expected) in [
            ("accepted", #"{"ok":true,"installed":true}"#),
            ("missing", ""),
            ("declined", nil),
            ("unavailable", nil)
        ] {
            let url = try XCTUnwrap(URL(string: "https://\(host).example.invalid"))
            let client = SMCPBridgeClient(baseURL: url, session: session)
            do {
                let reply = try await client.reportShortcutInstalled(
                    shortcutName: "iTorah SMCP",
                    shortcutVersion: "2.3",
                    bearerToken: "test-token"
                )
                XCTAssertEqual(reply, expected, "Unexpected response for \(host)")
                XCTAssertEqual(SMCPBridgeClient.acknowledgesRegistration(reply), host == "accepted")
            } catch ITorahSMCPError.rejected {
                XCTAssertEqual(host, "declined")
            } catch ITorahSMCPError.httpError(let status) {
                XCTAssertEqual(host, "unavailable")
                XCTAssertEqual(status, 503)
                XCTAssertFalse(ITorahSMCPError.httpError(status).localizedDescription.contains("private sample"))
            }
        }
    }
}


private final class SMCPSampleURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.path == "/shortcut-installed",
              request.httpMethod == "POST",
              request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token" else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let response: (Int, String)
        switch url.host {
        case "accepted.example.invalid":
            response = (200, #"{"ok":true,"installed":true}"#)
        case "missing.example.invalid":
            response = (204, "")
        case "declined.example.invalid":
            response = (200, #"{"ok":false}"#)
        default:
            response = (503, "private sample")
        }
        let http = HTTPURLResponse(url: url, statusCode: response.0, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(response.1.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}


private final class CatalogProtocol: URLProtocol {
    private static let reads = NSLock()
    nonisolated(unsafe) private static var pendingReadback = Set<String>()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, let host = url.host,
              request.value(forHTTPHeaderField: "Authorization") == "Bearer test-token" else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let payload: String
        switch (url.path, request.httpMethod) {
        case ("/registry", "GET"):
            Self.reads.lock()
            let after = Self.pendingReadback.remove(host) != nil
            Self.reads.unlock()
            payload = after && host == "merged.example.invalid"
                ? #"{"servers":[{"server":"Older Server","toolCount":1},{"server":"New Server","toolCount":2}],"serverCount":2,"toolCount":3}"#
                : #"{"servers":[{"server":"Older Server","toolCount":1}],"serverCount":1,"toolCount":1}"#
        case ("/registry/manifest", "POST"):
            if host == "badreceipt.example.invalid" {
                payload = #"{"ok":true,"servers":["New Server"],"serverCount":1}"#
            } else {
                Self.reads.lock()
                Self.pendingReadback.insert(host)
                Self.reads.unlock()
                payload = #"{"ok":true,"servers":["Older Server","New Server"],"serverCount":2}"#
            }
        case ("/registry/server", "POST"):
            switch host {
            case "skip.example.invalid": payload = #"{"ok":false,"skipped":true,"reason":"no_valid_tools"}"#
            case "valid.example.invalid": payload = #"{"ok":true,"server":"New Server","toolCount":2}"#
            default: payload = #"{"ok":false,"error":"unauthorized"}"#
            }
        default:
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let http = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(payload.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
