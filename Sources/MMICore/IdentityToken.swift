import Foundation
import Security

public enum IdentityToken {
    public static func validate(_ token: String, client: String, nonce: String?, expectedSubject: String? = nil,
                                jwks: Data, now: Date = Date()) throws -> [String: Any] {
        let parts = token.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let headerData = Data(base64URL: String(parts[0])), let payloadData = Data(base64URL: String(parts[1])),
              let signature = Data(base64URL: String(parts[2])),
              let header = try JSONSerialization.jsonObject(with: headerData) as? [String: Any],
              let claims = try JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
              header["alg"] as? String == "RS256", let kid = header["kid"] as? String,
              let set = try JSONSerialization.jsonObject(with: jwks) as? [String: Any],
              let keys = set["keys"] as? [[String: Any]],
              let jwk = keys.first(where: {$0["kid"] as? String == kid && $0["kty"] as? String == "RSA"}),
              let nString = jwk["n"] as? String, let eString = jwk["e"] as? String,
              let n = Data(base64URL: nString), let e = Data(base64URL: eString), n.count >= 256 else {
            throw StudioError.message("ChatGPT identity could not be cryptographically verified.")
        }
        let der = element(0x30, integer(n) + integer(e))
        let attributes: [String: Any] = [kSecAttrKeyType as String: kSecAttrKeyTypeRSA, kSecAttrKeyClass as String: kSecAttrKeyClassPublic]
        guard let key = SecKeyCreateWithData(der as CFData, attributes as CFDictionary, nil),
              SecKeyVerifySignature(key, .rsaSignatureMessagePKCS1v15SHA256, Data("\(parts[0]).\(parts[1])".utf8) as CFData, signature as CFData, nil) else {
            throw StudioError.message("ChatGPT's identity signature was not valid.")
        }
        try validateClaims(claims, client: client, nonce: nonce, expectedSubject: expectedSubject, now: now)
        return claims
    }
    public static func validateClaims(_ c: [String: Any], client: String, nonce: String?, expectedSubject: String?, now: Date) throws {
        let audiences = (c["aud"] as? [String]) ?? (c["aud"] as? String).map {[$0]} ?? []
        guard c["iss"] as? String == StudioConfiguration.issuer, audiences.contains(client),
              let exp = c["exp"] as? Double, exp > now.timeIntervalSince1970,
              let subject = c["sub"] as? String, !subject.isEmpty else { throw StudioError.message("The ChatGPT identity was expired or intended for a different app.") }
        if audiences.count > 1 && c["azp"] as? String != client { throw StudioError.message("The identity's authorized party did not match this app.") }
        if let nbf = c["nbf"] as? Double, nbf > now.timeIntervalSince1970 + 30 { throw StudioError.message("The ChatGPT identity is not valid yet.") }
        if let nonce, c["nonce"] as? String != nonce { throw StudioError.message("The sign-in nonce did not match.") }
        if let expectedSubject, subject != expectedSubject { throw StudioError.message("A different ChatGPT account was returned. The saved account was not replaced.") }
    }
    private static func integer(_ data: Data) -> Data {
        var bytes = data
        while bytes.count > 1 && bytes.first == 0 { bytes.removeFirst() }
        if let first = bytes.first, first & 0x80 != 0 { bytes.insert(0, at: bytes.startIndex) }
        return element(0x02, bytes)
    }
    private static func element(_ tag: UInt8, _ data: Data) -> Data {
        var length = data.count, bytes: [UInt8] = []
        if length < 128 { bytes = [UInt8(length)] }
        else { while length > 0 { bytes.insert(UInt8(length & 255), at: 0); length >>= 8 }; bytes.insert(0x80 | UInt8(bytes.count), at: 0) }
        return Data([tag] + bytes) + data
    }
}
