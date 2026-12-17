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
