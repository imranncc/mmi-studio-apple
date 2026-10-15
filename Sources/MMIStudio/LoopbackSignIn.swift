import Foundation
import Network
import AuthenticationServices
import MMICore
#if os(macOS)
import AppKit
#else
import UIKit
#endif

@MainActor final class LoopbackSignIn: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var listener: NWListener?
    private var authentication: ASWebAuthenticationSession?
    private var timer: Task<Void, Never>?
    private var callback: CheckedContinuation<URL, Error>?
    private var ready: CheckedContinuation<UInt16, Error>?
    private var received = false
    func authenticate(client: ChatGPTClient, account: ChatGPTAccount?) async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        let server = try NWListener(using: parameters, on: .any); listener = server; received = false
        // Network.framework requires a connection handler before start(), even
        // though the OAuth attempt can only be built once its port is assigned.
        server.newConnectionHandler = { $0.cancel() }
        defer { stop() }
        let port: UInt16 = try await withCheckedThrowingContinuation { continuation in
            ready = continuation
            server.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    guard let self, let pending = self.ready else { return }
                    switch state {
                    case .ready:
                        self.ready = nil
                        if let port = server.port { pending.resume(returning: port.rawValue) }
                        else { pending.resume(throwing: StudioError.message("A local sign-in port was unavailable.")) }
                    case .failed, .cancelled:
                        self.ready = nil; pending.resume(throwing: StudioError.message("The local sign-in listener could not start."))
                    default: break
                    }
                }
            }
            server.start(queue: .main)
        }
        let attempt = try OAuthAttempt(port: port, client: account?.client, subject: account?.subject)
        let url = attempt.authorizeURL(hostID: client.hostID, idToken: account?.idToken, email: account?.email)
        let returned: URL = try await withCheckedThrowingContinuation { continuation in
            callback = continuation
            server.newConnectionHandler = { [weak self] connection in
                connection.start(queue: .main)
                Task { @MainActor in self?.receive(connection, port: port, attempt: attempt) }
            }
            timer = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 300_000_000_000)
                if !Task.isCancelled { self?.finish(.failure(StudioError.message("Sign-in timed out. Start a fresh sign-in when ready."))) }
            }
            #if os(macOS)
            if !NSWorkspace.shared.open(url) { finish(.failure(StudioError.message("Your browser could not open ChatGPT sign-in."))) }
            #else
            // Keep the app/listener foregrounded behind the system authentication sheet.
            // OpenAI's documented callback is HTTP 127.0.0.1; no invented custom redirect.
            let auth = ASWebAuthenticationSession(url: url, callbackURLScheme: nil) { [weak self] _, _ in
                Task { @MainActor in
                    guard self?.received == false else { return }
                    self?.finish(.failure(StudioError.message("Sign-in was closed. Continue with ChatGPT to try again.")))
                }
            }
            auth.presentationContextProvider = self
            authentication = auth
            if !auth.start() { finish(.failure(StudioError.message("The system sign-in sheet could not open."))) }
            #endif
        }
        try await client.completeSignIn(returned, attempt: attempt)
    }
    private func receive(_ connection: NWConnection, port: UInt16, attempt: OAuthAttempt, buffer: Data = Data()) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, complete, error in
            Task { @MainActor in
                guard let self else { connection.cancel(); return }
                var all = buffer; if let data { all.append(data) }
                guard all.count <= 32_768 else { connection.cancel(); return }
                guard let request = String(data: all, encoding: .utf8), request.contains("\r\n\r\n") else {
                    if complete || error != nil { connection.cancel() } else { self.receive(connection, port: port, attempt: attempt, buffer: all) }
                    return
                }
                let line = request.components(separatedBy: "\r\n").first?.split(separator: " ") ?? []
                guard line.count == 3, line[0] == "GET", line[1].hasPrefix("/auth/callback?"),
                      let url = URL(string: "http://127.0.0.1:\(port)\(line[1])") else { self.reply(connection, ok: false); return }
                do {
                    try attempt.validateReturnState(url)
                } catch { self.reply(connection, ok: false); return }
                do {
                    _ = try attempt.callback(url)
                    guard !self.received else { self.reply(connection, ok: false); return }
                    self.received = true; self.reply(connection, ok: true)
                    self.finish(.success(url))
                } catch { self.received = true; self.reply(connection, ok: false); self.finish(.failure(error)) }
            }
        }
    }
    private func reply(_ connection: NWConnection, ok: Bool) {
        let body = "<!doctype html><meta name=viewport content='width=device-width'><title>MMI Studio</title><style>body{font:18px system-ui;background:#faf8f1;color:#173c30;max-width:36rem;margin:15vh auto;padding:24px}</style><h1>MMI Studio</h1><p>\(ok ? "Sign-in received. Return to MMI Studio while your account is verified." : "This sign-in callback was not accepted. Return to MMI Studio and try again.")</p>"
        let response = "HTTP/1.1 \(ok ? "200 OK" : "400 Bad Request")\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.utf8.count)\r\nCache-Control: no-store\r\nContent-Security-Policy: default-src 'none'; style-src 'unsafe-inline'\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: Data(response.utf8), completion: .contentProcessed {_ in connection.cancel()})
    }
    private func finish(_ result: Result<URL, Error>) {
        let pending = callback; callback = nil; timer?.cancel()
        if received { authentication?.cancel() }
        pending?.resume(with: result)
    }
    func cancel() { finish(.failure(StudioError.message("Sign-in was cancelled."))); stop() }
    private func stop() { timer?.cancel(); timer = nil; listener?.cancel(); listener = nil; authentication?.cancel(); authentication = nil }
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        #if os(macOS)
        return NSApp.keyWindow ?? ASPresentationAnchor()
        #else
        return UIApplication.shared.connectedScenes.compactMap {$0 as? UIWindowScene}.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        #endif
    }
}
