import Foundation

/// The request format of a provider a person defined. An open set, not an enum: a format
/// added by a newer app must not make the whole provider list unreadable in an older one.
public struct ProviderAPI: RawRepresentable, Hashable, Codable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let openAIChat = ProviderAPI(rawValue: "openai-chat")
    public static let openAIResponses = ProviderAPI(rawValue: "openai-responses")
    public static let gemini = ProviderAPI(rawValue: "gemini")
    public static let anthropic = ProviderAPI(rawValue: "anthropic")
}

/// Rich metadata describing a service provider in the registry.
public struct ProviderDescriptor: Identifiable, Hashable, Codable, Sendable {
    public var id: ProviderIdentifier
    public var category: ProviderCategory
    public var displayName: String
    public var description: String
    public var symbolName: String
    public var defaultBaseURL: URL?
    public var isCustomBaseURLAllowed: Bool
    public var helpURL: URL?
    public var consumingAppIds: [String]
    /// Nil for a provider saved before this field existed; those are OpenAI-compatible.
    public var api: ProviderAPI?

    public init(
        id: ProviderIdentifier,
        category: ProviderCategory,
        displayName: String,
        description: String,
        symbolName: String,
        defaultBaseURL: URL? = nil,
        isCustomBaseURLAllowed: Bool = false,
        helpURL: URL? = nil,
        consumingAppIds: [String] = [],
        api: ProviderAPI? = nil
    ) {
        self.id = id
        self.category = category
        self.displayName = displayName
        self.description = description
        self.symbolName = symbolName
        self.defaultBaseURL = defaultBaseURL
        self.isCustomBaseURLAllowed = isCustomBaseURLAllowed
        self.helpURL = helpURL
        self.consumingAppIds = consumingAppIds
        self.api = api
    }
}
