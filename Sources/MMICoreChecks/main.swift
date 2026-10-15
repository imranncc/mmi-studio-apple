import Foundation

func XCTAssertTrue(_ value: Bool) { precondition(value) }
func XCTAssertFalse(_ value: Bool) { precondition(!value) }
func XCTAssertEqual<T: Equatable>(_ value: T, _ expected: T) { precondition(value == expected) }
func XCTAssertThrowsError<T>(_ value: @autoclosure () throws -> T) { do { _ = try value() } catch { return }; preconditionFailure("Expected rejection") }
func XCTAssertNoThrow<T>(_ value: @autoclosure () throws -> T) { do { _ = try value() } catch { preconditionFailure("Unexpected failure: \(error)") } }

import CryptoKit
import Security
import MMICore

final class SecurityTests {
    func testOnlyStudioOriginCanUseBridge() throws {
        XCTAssertTrue(StudioConfiguration.trustedPage(StudioConfiguration.origin))
        for url in ["https://studio.example.com.evil.test", "http://studio.example.com", "https://studio.example.com:444", "file:///tmp/test.html"] {
            XCTAssertFalse(StudioConfiguration.trustedPage(URL(string: url)))
        }
    }
    func testRecordingDownloadCannotChooseArbitraryURL() throws {
        let path = "/api/studio?action=audio&attempt=" + UUID().uuidString
        XCTAssertEqual(try StudioConfiguration.recordingURL(path).host, StudioConfiguration.origin.host)
        for path in ["https://example.com/audio", "//example.com/audio", "/api/studio?action=export", "/api/studio?action=audio&attempt=../secret"] {
            XCTAssertThrowsError(try StudioConfiguration.recordingURL(path))
        }
    }
    func testPKCEAndStableCallback() throws {
        let a = try OAuthAttempt(port: 1455)
        let c = URLComponents(url: a.authorizeURL(hostID: "urn:uuid:" + UUID().uuidString), resolvingAgainstBaseURL: false)!
        let values = Dictionary(uniqueKeysWithValues: c.queryItems!.map {($0.name, $0.value!)})
        XCTAssertEqual(values["client_id"], "dynamic_agent_client")
        XCTAssertEqual(values["code_challenge"], Data(SHA256.hash(data: Data(a.verifier.utf8))).base64URL)
        XCTAssertEqual(values["redirect_uri"], "http://127.0.0.1:1455/auth/callback")
        XCTAssertTrue(values["scope"]!.contains("chatgpt.tokens.use.direct"))
        let good = URL(string: a.redirectURI + "?state=\(a.state)&code=code&client_id=oaiapp_test")!
        XCTAssertEqual(try a.callback(good).client, "oaiapp_test")
        XCTAssertThrowsError(try a.callback(URL(string: good.absoluteString + "&state=another")!))
        XCTAssertThrowsError(try a.callback(URL(string: good.absoluteString.replacingOccurrences(of: "127.0.0.1", with: "localhost"))!))
        XCTAssertThrowsError(try a.callback(URL(string: good.absoluteString.replacingOccurrences(of: a.state, with: "wrong"))!))
        XCTAssertThrowsError(try a.callback(URL(string: good.absoluteString.replacingOccurrences(of: "oaiapp_test", with: "dynamic_agent_client"))!))
    }
    func testReturningAccountCannotBeReplacedByAnotherRegistration() throws {
        let a = try OAuthAttempt(port: 50001, client: "oaiapp_saved", subject: "user1")
        XCTAssertThrowsError(try a.callback(URL(string: a.redirectURI + "?state=\(a.state)&code=x&client_id=oaiapp_other")!))
        XCTAssertEqual(try a.callback(URL(string: a.redirectURI + "?state=\(a.state)&code=x")!).client, "oaiapp_saved")
    }
    func testDeclinedConsentValidatedButNeverExchanged() throws {
        let a = try OAuthAttempt(port: 1455)
        let url = URL(string: a.redirectURI + "?state=\(a.state)&error=access_denied")!
        XCTAssertNoThrow(try a.validateReturnState(url))
        XCTAssertThrowsError(try a.callback(url))
    }
    func testClaimsRejectWrongIdentityAndExpiry() throws {
        let now = Date(timeIntervalSince1970: 1000)
        let good: [String: Any] = ["iss": "https://auth.openai.com", "aud": "client", "sub": "user1", "exp": 2000.0, "nonce": "nonce"]
        XCTAssertNoThrow(try IdentityToken.validateClaims(good, client: "client", nonce: "nonce", expectedSubject: "user1", now: now))
        for (key, value) in [("iss", "https://evil.test" as Any), ("aud", "other"), ("sub", "user2"), ("exp", 999.0), ("nonce", "wrong")] {
            var bad = good; bad[key] = value
            XCTAssertThrowsError(try IdentityToken.validateClaims(bad, client: "client", nonce: "nonce", expectedSubject: "user1", now: now))
        }
    }
    func testUnsignedIdentityNeverAccepted() throws {
        let h = try JSONSerialization.data(withJSONObject: ["alg": "none", "kid": "test"]).base64URL
        let p = try JSONSerialization.data(withJSONObject: ["sub": "user1", "iss": "https://auth.openai.com", "aud": "client", "exp": 9999999999]).base64URL
        XCTAssertThrowsError(try IdentityToken.validate(h + "." + p + ".AA", client: "client", nonce: nil, jwks: Data("{\"keys\":[]}".utf8)))
    }
    func testSignedIdentityAndTamperedSignature() throws {
        let key = SecKeyCreateRandomKey([kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeySizeInBits: 2048] as CFDictionary, nil)!
        let publicBytes = SecKeyCopyExternalRepresentation(SecKeyCopyPublicKey(key)!, nil)! as Data
        var cursor = 0
        func element() -> Data {
            cursor += 1
            var length = Int(publicBytes[cursor]); cursor += 1
            if length & 128 != 0 {
                let count = length & 127; length = 0
                for _ in 0..<count { length = (length << 8) | Int(publicBytes[cursor]); cursor += 1 }
            }
            let value = publicBytes.subdata(in: cursor..<cursor+length); cursor += length
            return value
        }
        _ = element(); cursor = publicBytes.count > 256 ? 4 : 2 // RSA public key SEQUENCE header
        var n = element(); if n.first == 0 { n.removeFirst() }; let e = element()
        let jwks = try JSONSerialization.data(withJSONObject: ["keys": [["kid": "fixture", "kty": "RSA", "n": n.base64URL, "e": e.base64URL]]])
        let header = try JSONSerialization.data(withJSONObject: ["alg": "RS256", "kid": "fixture"]).base64URL
        let claims = try JSONSerialization.data(withJSONObject: ["iss": "https://auth.openai.com", "aud": "client", "sub": "fixture-user", "exp": 2000, "nonce": "nonce"]).base64URL
        let message = header + "." + claims
        var signature = SecKeyCreateSignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data(message.utf8) as CFData, nil)! as Data
        XCTAssertNoThrow(try IdentityToken.validate(message + "." + signature.base64URL, client: "client", nonce: "nonce", jwks: jwks, now: Date(timeIntervalSince1970: 1000)))
        signature[0] ^= 1
        XCTAssertThrowsError(try IdentityToken.validate(message + "." + signature.base64URL, client: "client", nonce: "nonce", jwks: jwks, now: Date(timeIntervalSince1970: 1000)))
    }
    func testWireStreamPreservesUTF8AndDelimiters() throws {
        var stream = ResponsesStream()
        let wire = ": keepalive\r\nevent: response.output_text.delta\r\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"Let’s practise 🌱\"}\r\n\r\ndata: {\"type\":\"response.completed\",\"response\":{\"status\":\"completed\"}}\n\n"
        for byte in wire.utf8 { try stream.byte(byte) }
        XCTAssertEqual(try stream.finish(), "Let’s practise 🌱")
    }
    func testStreamRequiresCompletedEventNotPartialText() throws {
        var stream = ResponsesStream()
        try stream.line("data: {\"type\":\"response.output_text.delta\",\"delta\":\"Partial\"}"); try stream.line("")
        XCTAssertThrowsError(try stream.finish())
    }
    func testLimitAfterPartialOutputDoesNotSavePartialAnswer() throws {
        var stream = ResponsesStream()
        try stream.line("data: {\"type\":\"response.output_text.delta\",\"delta\":\"Partial\"}"); try stream.line("")
        try stream.line("data: {\"type\":\"response.failed\",\"response\":{\"error\":{\"code\":\"subscription_sharing_usage_limit_exceeded\"}}}")
        XCTAssertThrowsError(try stream.line(""))
    }
    func testCompletedStreamReturnsAnswer() throws {
        var stream = ResponsesStream()
        try stream.line("data: {\"type\":\"response.output_text.delta\",\"delta\":\"One useful step.\"}"); try stream.line("")
        try stream.line("data: {\"type\":\"response.completed\",\"response\":{\"status\":\"completed\"}}")
        XCTAssertEqual(try stream.finish(), "One useful step.")
    }
}

let checks = SecurityTests()
try checks.testOnlyStudioOriginCanUseBridge()
try checks.testRecordingDownloadCannotChooseArbitraryURL()
try checks.testPKCEAndStableCallback()
try checks.testReturningAccountCannotBeReplacedByAnotherRegistration()
try checks.testDeclinedConsentValidatedButNeverExchanged()
try checks.testClaimsRejectWrongIdentityAndExpiry()
try checks.testUnsignedIdentityNeverAccepted()
try checks.testSignedIdentityAndTamperedSignature()
try checks.testWireStreamPreservesUTF8AndDelimiters()
try checks.testStreamRequiresCompletedEventNotPartialText()
try checks.testLimitAfterPartialOutputDoesNotSavePartialAnswer()
try checks.testCompletedStreamReturnsAnswer()
print("PASS: 12 native security/streaming checks")
