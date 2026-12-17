import Foundation

/// A stored key is authorized for one HTTPS origin. Redirects must be checked separately
/// by the network client; validating only the initial URL does not authorize a redirect.
public enum EndpointSecurity {
    public static func validate(_ url: URL) throws -> URL {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme?.lowercased() == "https",
              let host = components.host, !host.isEmpty,
              components.user == nil, components.password == nil,
              components.query == nil, components.fragment == nil,
              components.port.map({ (1...65535).contains($0) }) ?? true,
              !host.contains(where: { $0.isWhitespace || $0.isNewline }),
              !host.hasSuffix(".") else {
            throw SharedSettingsError.invalidEndpoint
        }
        return url
    }

    public static func origin(for url: URL) throws -> String {
        _ = try validate(url)
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let host = components.host?.lowercased() else {
            throw SharedSettingsError.invalidEndpoint
        }
        let port = components.port ?? 443
        return "https://\(host):\(port)"
    }

    public static func requireSameOrigin(_ destination: URL, approvedEndpoint: URL) throws {
        guard try origin(for: destination) == origin(for: approvedEndpoint) else {
            throw SharedSettingsError.unapprovedOrigin
        }
    }
}
