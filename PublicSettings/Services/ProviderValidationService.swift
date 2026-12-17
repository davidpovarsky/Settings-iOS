import Foundation
import SharedSettingsKit

/// Validation never follows a redirect with a credential, stores a response, or
/// includes server response bodies/URLs in user-visible errors.
enum ProviderValidationService {
    enum ValidationError: LocalizedError, Equatable {
        case emptyCredential, unsafeCredential, unsupported, unexpectedResponse
        case rejected(Int), connectionFailed

        var errorDescription: String? {
            switch self {
            case .emptyCredential: return String(localized: "Enter a credential first.")
            case .unsafeCredential: return String(localized: "The credential contains invalid characters.")
            case .unsupported: return String(localized: "This provider does not offer a supported connection test. Use its own account page to verify access.")
            case .unexpectedResponse: return String(localized: "The service returned an unexpected response.")
            case .rejected(let status): return String(format: String(localized: "The service returned HTTP %lld. Check the account and endpoint."), Int64(status))
            case .connectionFailed: return String(localized: "Could not connect securely. Check the endpoint and your internet connection.")
            }
        }
    }

    static func request(provider: ProviderIdentifier, secret: String, endpoint: URL) throws -> URLRequest {
        guard !secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError.emptyCredential
        }
        guard !secret.contains(where: { $0.isNewline || $0 == "\0" }) else {
            throw ValidationError.unsafeCredential
        }
        let base = try EndpointSecurity.validate(endpoint)
        var url = base
        var header = "Authorization"
        var headerValue = "Bearer \(secret)"
        switch provider {
        case .gemini:
            // Gemini accepts x-goog-api-key. Keys never enter URLs or query logs.
            url = base.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).isEmpty
                ? base.appendingPathComponent("v1beta/models") : base.appendingPathComponent("models")
            header = "x-goog-api-key"
            headerValue = secret
        case .anthropic:
            url = base.appendingPathComponent("models")
            header = "x-api-key"
            headerValue = secret
        case .gitHub:
            url = base.appendingPathComponent("user")
        case .openAI, .deepSeek, .groq, .qwen, .siliconCloud, .zhipuAI, .ollama:
            url = base.appendingPathComponent("models")
        default:
            guard provider.rawValue.hasPrefix("ai.custom.") else {
                throw ValidationError.unsupported
            }
            url = base.appendingPathComponent("models")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 20)
        request.httpMethod = "GET"
        request.setValue(headerValue, forHTTPHeaderField: header)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if provider == .anthropic {
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        }
        if provider == .gitHub {
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        }
        return request
    }

    static func validate(provider: ProviderIdentifier, secret: String, endpoint: URL) async throws -> String {
        let request = try request(provider: provider, secret: secret, endpoint: endpoint)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalAndRemoteCacheData
        let session = URLSession(configuration: configuration, delegate: RejectRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw ValidationError.unexpectedResponse }
            guard (200...299).contains(http.statusCode) else { throw ValidationError.rejected(http.statusCode) }
            return String(localized: "Connection verified. The service accepted this credential.")
        } catch let error as ValidationError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // URLSession errors can contain the URL or server-controlled messages.
            throw ValidationError.connectionFailed
        }
    }

    final class RejectRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
}
