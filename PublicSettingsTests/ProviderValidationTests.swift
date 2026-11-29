import XCTest
import SharedSettingsKit
@testable import iTorahSettings

final class ProviderValidationTests: XCTestCase {
    func testGeminiCredentialIsOnlyInHeaderAndRespectsApprovedHost() throws {
        let request = try ProviderValidationService.request(provider: .gemini, secret: "synthetic-test-key",
                            endpoint: URL(string: "https://gemini.example.test/v1beta")!)
        XCTAssertEqual(request.url?.absoluteString, "https://gemini.example.test/v1beta/models")
        XCTAssertNil(request.url?.query)
        XCTAssertEqual(request.value(forHTTPHeaderField: "x-goog-api-key"), "synthetic-test-key")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
    }

    func testCustomProviderUsesApprovedOpenAICompatibleEndpoint() throws {
        let request = try ProviderValidationService.request(provider: .customAI(named: "Example"), secret: "synthetic",
                            endpoint: URL(string: "https://example.test/proxy/v1")!)
        XCTAssertEqual(request.url?.absoluteString, "https://example.test/proxy/v1/models")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer synthetic")
    }

    func testRejectsPlaintextURLCredentialsAndHeaderInjection() throws {
        for endpoint in ["http://example.test/v1", "https://user:password@example.test/v1",
                         "https://example.test/v1?key=credential", "https://example.test/v1#token"] {
            XCTAssertThrowsError(try ProviderValidationService.request(provider: .openAI, secret: "synthetic",
                                   endpoint: URL(string: endpoint)!))
        }
        XCTAssertThrowsError(try ProviderValidationService.request(provider: .openAI, secret: "key\r\nX-Injected: secret",
                               endpoint: URL(string: "https://example.test/v1")!))
    }

    func testProviderWithoutSafeReadOnlyCheckFailsBeforeNetworking() {
        XCTAssertThrowsError(try ProviderValidationService.request(provider: .tavily, secret: "synthetic",
                               endpoint: URL(string: "https://example.test")!)) { error in
            XCTAssertEqual(error as? ProviderValidationService.ValidationError, .unsupported)
        }
    }

    func testRedirectDelegateNeverForwardsCredential() {
        let callback = expectation(description: "redirect refused")
        let url = URL(string: "https://approved.example.test/models")!
        let response = HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil,
                                        headerFields: ["Location": "https://unapproved.example.test/"])!
        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let task = session.dataTask(with: url)
        var request = URLRequest(url: URL(string: "https://unapproved.example.test/")!)
        request.setValue("Bearer synthetic", forHTTPHeaderField: "Authorization")
        ProviderValidationService.RejectRedirects().urlSession(session, task: task,
                willPerformHTTPRedirection: response, newRequest: request) { redirected in
            XCTAssertNil(redirected)
            callback.fulfill()
        }
        wait(for: [callback], timeout: 1)
    }
}
