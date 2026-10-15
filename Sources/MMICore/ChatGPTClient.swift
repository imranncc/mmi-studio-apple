import Foundation

private final class NoRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
}

public struct ChatGPTModel: Codable, Identifiable {
    public var slug: String, display_name: String
    public var id: String { slug }
}
public struct ChatGPTAccount: Codable, Identifiable {
    public var client: String, subject: String, email: String
    public var accessToken: String?, refreshToken: String?, idToken: String?
    public var expiresAt: Date, scopes: [String], models: [ChatGPTModel], model: String?
    public var id: String { client }
    public var connected: Bool { accessToken != nil && scopes.contains("chatgpt.tokens.use.direct") }
    public var label: String { "\(email) · \(client.suffix(6))" }
}
private struct Connections: Codable {
    var hostID: String, activeClient: String?, accounts: [ChatGPTAccount]
}

@MainActor public final class ChatGPTClient: ObservableObject {
    @Published public private(set) var accounts: [ChatGPTAccount] = []
    @Published public private(set) var activeClient: String?
    public var active: ChatGPTAccount? { accounts.first(where: {$0.client == activeClient}) }
    public private(set) var hostID: String
    private let session: URLSession
    private var refreshTask: Task<ChatGPTAccount, Error>?
    private var catalogChecked = Set<String>()
    public static func load(interactive: Bool = false) async throws -> ChatGPTClient {
        // Keychain may need an OS prompt. Never block the window's main thread.
        let data = try await Task.detached { try KeychainStore.read("connections-v1", interactive: interactive) }.value
        let client = try ChatGPTClient(saved: data)
        if data == nil {
            let bytes = try client.encoded()
            try await Task.detached { try KeychainStore.write(bytes, name: "connections-v1") }.value
        }
        return client
    }
    private init(saved: Data?) throws {
        let config = URLSessionConfiguration.ephemeral; config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 90; config.timeoutIntervalForResource = 180
        session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        if let bytes = saved {
            let saved = try JSONDecoder().decode(Connections.self, from: bytes)
            hostID = saved.hostID; accounts = saved.accounts; activeClient = saved.activeClient
        } else { hostID = "urn:uuid:" + UUID().uuidString.lowercased() }
    }
    private func encoded() throws -> Data { try JSONEncoder().encode(Connections(hostID: hostID, activeClient: activeClient, accounts: accounts)) }
    private func persist() throws {
        try KeychainStore.write(encoded(), name: "connections-v1")
    }
    private func replace(_ account: ChatGPTAccount, activate: Bool = false) throws {
        if let i = accounts.firstIndex(where: {$0.client == account.client}) { accounts[i] = account } else { accounts.append(account) }
        if activate { activeClient = account.client }
        try persist()
    }
    public func select(_ client: String) throws {
        guard accounts.contains(where: {$0.client == client}) else { return }
        activeClient = client; try persist()
    }
    public func chooseModel(_ model: String) throws {
        guard var a = active, a.models.contains(where: {$0.slug == model}) else { return }
        a.model = model; try replace(a)
    }
    public func completeSignIn(_ callback: URL, attempt: OAuthAttempt) async throws {
        let received = try attempt.callback(callback)
        let token = try await tokenRequest(attempt.exchangeBody(code: received.code, client: received.client))
        guard let idToken = token["id_token"] as? String else { throw StudioError.message("ChatGPT did not return an identity token.") }
        let jwks = try await fetch(URLRequest(url: URL(string: StudioConfiguration.issuer + "/.well-known/jwks.json")!))
        let claims = try IdentityToken.validate(idToken, client: received.client, nonce: attempt.nonce, expectedSubject: attempt.expectedSubject, jwks: jwks)
        var account = ChatGPTAccount(client: received.client, subject: claims["sub"] as! String,
            email: claims["email"] as? String ?? "ChatGPT account", accessToken: nil, refreshToken: nil, idToken: nil,
            expiresAt: .distantPast, scopes: [], models: [], model: nil)
        try apply(token, to: &account)
        guard account.connected else { throw StudioError.message("Sign-in succeeded without permission to use your ChatGPT plan. Authorize plan usage to connect the tutor.") }
        if let previous = accounts.first(where: {$0.client == account.client}), previous.subject != account.subject {
            throw StudioError.message("The account identity changed. Existing credentials were not replaced.")
        }
        try replace(account, activate: true)
        try await loadModels()
    }
    private func apply(_ token: [String: Any], to account: inout ChatGPTAccount) throws {
        guard let access = token["access_token"] as? String, !access.isEmpty,
              (token["token_type"] as? String)?.lowercased() == "bearer",
              let seconds = token["expires_in"] as? Double, seconds > 0 else { throw StudioError.message("The ChatGPT session response was incomplete.") }
        account.accessToken = access
        account.refreshToken = (token["refresh_token"] as? String) ?? account.refreshToken
        account.idToken = (token["id_token"] as? String) ?? account.idToken
        account.expiresAt = Date().addingTimeInterval(seconds)
        if let scope = token["scope"] as? String { account.scopes = scope.split(separator: " ").map(String.init) }
    }
    private func tokenRequest(_ data: Data) async throws -> [String: Any] {
        var request = URLRequest(url: StudioConfiguration.token); request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type"); request.httpBody = data
        let bytes = try await fetch(request)
        guard let result = try JSONSerialization.jsonObject(with: bytes) as? [String: Any] else { throw StudioError.message("The ChatGPT session response was unreadable.") }
        return result
    }
    private func authenticatedAccount() async throws -> ChatGPTAccount {
        guard let account = active, account.connected else { throw StudioError.message("Use Continue with ChatGPT in the app's connection settings first.") }
        if account.expiresAt > Date().addingTimeInterval(90) { return account }
        if let refreshTask { return try await refreshTask.value }
        let task = Task<ChatGPTAccount, Error> { [self] in
            guard let refresh = account.refreshToken else { throw StudioError.message("Sign in to ChatGPT again to renew this connection.") }
            let token = try await tokenRequest(OAuthAttempt.form(["grant_type": "refresh_token", "client_id": account.client, "refresh_token": refresh, "resource": StudioConfiguration.resource]))
            if let id = token["id_token"] as? String {
                let jwks = try await fetch(URLRequest(url: URL(string: StudioConfiguration.issuer + "/.well-known/jwks.json")!))
                _ = try IdentityToken.validate(id, client: account.client, nonce: nil, expectedSubject: account.subject, jwks: jwks)
            }
            var renewed = account; try apply(token, to: &renewed)
            guard renewed.connected else { throw StudioError.message("ChatGPT plan permission is no longer enabled.") }
            try replace(renewed); return renewed
        }
        refreshTask = task; defer { refreshTask = nil }
        return try await task.value
    }
    public func loadModels() async throws {
        let a = try await authenticatedAccount()
        var request = URLRequest(url: URL(string: StudioConfiguration.resource + "/models")!)
        request.setValue("Bearer \(a.accessToken!)", forHTTPHeaderField: "Authorization")
        let bytes = try await fetch(request)
        guard let d = try JSONSerialization.jsonObject(with: bytes) as? [String: Any], let all = d["models"] as? [[String: Any]] else {
            throw StudioError.message("ChatGPT did not return the models available to this account.")
        }
        var updated = a
        updated.models = all.filter {$0["visibility"] as? String == "list"}.compactMap {
            guard let slug = $0["slug"] as? String, let name = $0["display_name"] as? String else { return nil }
            return ChatGPTModel(slug: slug, display_name: name)
        }
        guard !updated.models.isEmpty else { throw StudioError.message("No eligible models are available to this ChatGPT account.") }
        if !updated.models.contains(where: {$0.slug == updated.model}) { updated.model = updated.models.first?.slug }
        try replace(updated); catalogChecked.insert(a.client)
    }
    public func respond(instructions: String, input: [[String: Any]]) async throws -> String {
        guard instructions.utf8.count <= 450_000, input.count <= 30,
              (try JSONSerialization.data(withJSONObject: input)).count <= 450_000 else { throw StudioError.message("The permitted lesson context is too large for this request.") }
        if let id = activeClient, !catalogChecked.contains(id) { try await loadModels() }
        let a = try await authenticatedAccount()
        guard let model = a.model else { throw StudioError.message("Select an available ChatGPT model in connection settings.") }
        var request = URLRequest(url: URL(string: StudioConfiguration.resource + "/responses")!)
        request.httpMethod = "POST"; request.setValue("Bearer \(a.accessToken!)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["model": model, "instructions": instructions,
            "input": input, "store": false, "stream": true])
        let (bytes, response) = try await session.bytes(for: request)
        try Self.validateStatus(response)
        var parser = ResponsesStream()
        // Preserve SSE's empty delimiter lines and UTF-8 boundaries explicitly.
        for try await byte in bytes { try Task.checkCancellation(); try parser.byte(byte) }
        return try parser.finish()
    }
    public func signOut() async throws {
        guard var a = active else { return }
        // Allow an in-flight refresh to settle before revoking its latest rotating token.
        if let refreshTask { a = (try? await refreshTask.value) ?? a }
        var revoked = a.refreshToken == nil
        if let token = a.refreshToken {
            let discovery = try? await fetch(URLRequest(url: URL(string: StudioConfiguration.issuer + "/.well-known/openid-configuration")!))
            let metadata = discovery.flatMap {try? JSONSerialization.jsonObject(with: $0) as? [String: Any]}
            if let raw = metadata?["revocation_endpoint"] as? String, let url = URL(string: raw), url.scheme == "https", url.host == "auth.openai.com" {
                var request = URLRequest(url: url); request.httpMethod = "POST"
                request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                request.httpBody = OAuthAttempt.form(["token": token, "token_type_hint": "refresh_token", "client_id": a.client])
                for delay in [0, 1, 2] {
                    if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay) * 1_000_000_000) }
                    do { _ = try await fetch(request); revoked = true; break } catch { }
                }
            }
        }
        a.accessToken = nil; a.refreshToken = nil; a.idToken = nil; a.expiresAt = .distantPast
        try replace(a)
        if !revoked { throw StudioError.message("Signed out on this device. Remote revocation could not be confirmed; disconnect MMI Studio in ChatGPT Settings → Apps.") }
    }
    private func fetch(_ request: URLRequest) async throws -> Data {
        let (bytes, response) = try await session.data(for: request); try Self.validateStatus(response)
        guard bytes.count <= 2_000_000 else { throw StudioError.message("The account response was unexpectedly large.") }
        return bytes
    }
    private static func validateStatus(_ response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { throw StudioError.message("The connection returned no HTTP status.") }
        switch http.statusCode {
        case 200...299: return
        case 401: throw StudioError.message("Your ChatGPT connection expired. Sign in again.")
        case 403: throw StudioError.message("This ChatGPT account has not enabled plan usage for MMI Studio.")
        case 429: throw StudioError.message("The ChatGPT plan limit was reached. Review Settings → Usage or try after its reset. No paid API fallback is used.")
        default: throw StudioError.message("The ChatGPT connection could not complete (HTTP \(http.statusCode)). Try again later.")
        }
    }
}
