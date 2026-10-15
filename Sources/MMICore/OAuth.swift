import Foundation
import CryptoKit
import Security

public struct OAuthAttempt: Sendable {
    public let state: String, nonce: String, verifier: String, redirectURI: String
    public let selectedClient: String?, expectedSubject: String?
    public init(port: UInt16, client: String? = nil, subject: String? = nil) throws {
        state = try Self.random(); nonce = try Self.random(); verifier = try Self.random()
        redirectURI = "http://127.0.0.1:\(port)/auth/callback"
        selectedClient = client; expectedSubject = subject
    }
    public static func random() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { throw StudioError.message("Secure sign-in could not start.") }
        return Data(bytes).base64URL
    }
    public func authorizeURL(hostID: String, idToken: String? = nil, email: String? = nil) -> URL {
        var values = ["client_id": selectedClient ?? "dynamic_agent_client", "ext_agent_host_id": hostID,
                      "response_type": "code", "redirect_uri": redirectURI, "scope": StudioConfiguration.scopes,
                      "resource": StudioConfiguration.resource, "state": state, "nonce": nonce,
                      "code_challenge_method": "S256", "code_challenge": Data(SHA256.hash(data: Data(verifier.utf8))).base64URL]
        if selectedClient == nil { values["agent_name_hint"] = "MMI Studio" }
        if selectedClient != nil, let idToken { values["id_token_hint"] = idToken }
        if selectedClient != nil, let email { values["login_hint"] = email }
        var c = URLComponents(url: StudioConfiguration.authorize, resolvingAgainstBaseURL: false)!
        c.queryItems = values.map { URLQueryItem(name: $0.key, value: $0.value) }
        return c.url!
    }
    public func validateReturnState(_ url: URL) throws {
        guard let c = URLComponents(url: url, resolvingAgainstBaseURL: false),
              url.scheme == "http", url.host == "127.0.0.1", url.port == URL(string: redirectURI)!.port,
              url.path == "/auth/callback", let items = c.queryItems else { throw StudioError.message("The sign-in callback did not match this device.") }
        // Reject duplicate security parameters, not just the first value.
        for name in ["state", "code", "client_id", "error"] where items.filter({$0.name == name}).count > 1 {
            throw StudioError.message("The sign-in callback contained duplicate parameters.")
        }
        guard items.first(where: {$0.name == "state"})?.value == state else { throw StudioError.message("The sign-in state did not match. Start again.") }
    }
    public func callback(_ url: URL) throws -> (code: String, client: String) {
        try validateReturnState(url)
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
        func value(_ key: String) -> String? { items.first(where: {$0.name == key})?.value }
        if value("error") != nil { throw StudioError.message("ChatGPT sign-in or plan permission was not completed.") }
        guard let code = value("code"), !code.isEmpty else { throw StudioError.message("No sign-in code was returned.") }
        let returned = value("client_id")
        if let selectedClient, let returned, returned != selectedClient { throw StudioError.message("The selected ChatGPT registration changed unexpectedly.") }
        guard let client = returned ?? selectedClient, !client.isEmpty, client != "dynamic_agent_client" else { throw StudioError.message("ChatGPT did not return a completed app registration.") }
        return (code, client)
    }
    public func exchangeBody(code: String, client: String) -> Data {
        Self.form(["grant_type": "authorization_code", "client_id": client, "code": code,
                   "code_verifier": verifier, "redirect_uri": redirectURI, "resource": StudioConfiguration.resource])
    }
    public static func form(_ values: [String: String]) -> Data {
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return Data(values.sorted(by: {$0.key < $1.key}).map { "\($0.key.addingPercentEncoding(withAllowedCharacters: allowed)!)=\($0.value.addingPercentEncoding(withAllowedCharacters: allowed)!)" }.joined(separator: "&").utf8)
    }
}
