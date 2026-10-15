import Foundation

public enum StudioConfiguration {
    public static let origin = URL(string: "https://studio.example.com")!
    public static let issuer = "https://auth.openai.com"
    public static let authorize = URL(string: issuer + "/api/accounts/authorize")!
    public static let token = URL(string: issuer + "/api/accounts/oauth/token")!
    public static let resource = "https://api.openai.com/v1"
    public static let scopes = "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct"
    public static func trustedPage(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == origin.scheme && url.host == origin.host && (url.port ?? 443) == 443
    }
    public static func recordingURL(_ path: String) throws -> URL {
        guard path.hasPrefix("/api/studio?"), let url = URL(string: path, relativeTo: origin)?.absoluteURL,
              trustedPage(url), let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              c.queryItems?.first(where: {$0.name == "action"})?.value == "audio",
              let id = c.queryItems?.first(where: {$0.name == "attempt"})?.value,
              UUID(uuidString: id) != nil else { throw StudioError.message("This is not a permitted recording URL.") }
        return url
    }
}

public enum StudioError: Error, LocalizedError {
    case message(String)
    public var errorDescription: String? { if case .message(let message) = self { return message }; return nil }
}

public extension Data {
    var base64URL: String { base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
    init?(base64URL: String) {
        let s = base64URL.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        self.init(base64Encoded: s + String(repeating: "=", count: (4 - s.count % 4) % 4))
    }
}
