import Foundation

enum LTLicenseContract {
    enum Failure: Error {
        case malformed, expired, disabled, bound, invalid, unavailable, configuration
    }
    struct Session: Codable {
        let token: String
        let keyId: String
        let deviceHash: String
        let exp: Int64
    }
    struct Identity: Codable {
        let origin: String
        let device: String
        var session: Session?
    }
    private struct Reply: Decodable {
        let ok: Bool
        let nonce: String?
        let exp: Int64?
        let error: String?
        let code: String?
        let session: Session?
        let payload: String?
        struct License: Decodable { let a: String; let d: String; let e: Int64 }
        let lic: License?
    }
    private struct Payload: Decodable {
        let ok: Bool
        let verify: Bool?
        let nonce: String
        let expiresAt: Int64
        let code: String?
    }
    static func origin(_ input: String) throws -> URL {
        guard var parts = URLComponents(string: input), parts.scheme == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil, ["", "/"].contains(parts.path)
        else { throw Failure.configuration }
        parts.path = ""
        guard let url = parts.url else { throw Failure.configuration }
        return url
    }
    static func key(_ input: String) throws -> String {
        let value = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard value.utf8.count == 20, value.utf8.allSatisfy({ (48...57).contains($0) || (97...122).contains($0) })
        else { throw Failure.invalid }
        return value
    }
    private static func denied(_ code: String?) -> Failure {
        switch code {
        case "expired", "trial_ended": return .expired
        case "disabled": return .disabled
        case "device_limit": return .bound
        case "invalid_license", "invalid_key": return .invalid
        default: return .malformed
        }
    }
    static func challenge(_ data: Data, now: Int64) throws -> String {
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard reply.ok, let nonce = reply.nonce, nonce.count == 32, nonce.allSatisfy(\.isHexDigit),
              let expiry = reply.exp, expiry > now else { throw Failure.malformed }
        return nonce
    }
    static func activation(_ data: Data, device: String, now: Int64) throws -> Session {
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard reply.ok else { throw denied(reply.error ?? reply.code) }
        guard let session = reply.session, session.deviceHash == device, !device.isEmpty,
              session.keyId.count == 32, session.keyId.allSatisfy(\.isHexDigit),
              !session.token.isEmpty, session.token.utf8.count <= 1024 else { throw Failure.malformed }
        guard session.exp > now else { throw Failure.expired }
        return session
    }
    static func verify(_ data: Data, session: Session, nonce: String, now: Int64) throws {
        let reply = try JSONDecoder().decode(Reply.self, from: data)
        guard reply.ok, let inner = reply.payload, let lic = reply.lic,
              lic.d == session.deviceHash else { throw Failure.malformed }
        let payload = try JSONDecoder().decode(Payload.self, from: Data(inner.utf8))
        guard payload.nonce == nonce else { throw Failure.malformed }
        guard payload.ok else { throw denied(payload.code) }
        guard payload.verify == true, lic.a == session.keyId, lic.e == payload.expiresAt else { throw Failure.malformed }
        guard payload.expiresAt > now else { throw Failure.expired }
    }
}
