import Foundation

@main
struct CheckBackupAndLicense {
    typealias Archive = LTSettingsArchive
    typealias Contract = LTLicenseContract
    static func rejects(_ work: () throws -> Void) {
        do { try work(); preconditionFailure("Accepted invalid input") } catch { }
    }
    static func json(_ fields: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: fields)
    }
    static func main() throws {
        let suite = "LTTest." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.register(defaults: ["larptok.tabs.labels": true])
        defaults.set(true, forKey: "larptok.feed.ads")
        defaults.set("#AA1709", forKey: "larptok.accent")
        defaults.set(0.75, forKey: "larptok.glass.width")
        defaults.set(["copy", "download"], forKey: "larptok.media.order.groups")
        let excluded = ["foreign", "larptok.api.origin", "larptok.license", "larptok.privacy.appLock",
                        "larptok.chat.streakAuto", "larptok.limit.days", "larptok.chat.folders.test"]
        for key in excluded { defaults.set(true, forKey: key) }
        func snapshot() -> Archive.Values { Archive.snapshot(defaults.persistentDomain(forName: suite) ?? [:]) }
        let values = snapshot()
        precondition(values.count == 4)
        let copy = try Archive.decode(Archive.encode(values))
        _ = Archive.replace(values, with: [:], in: defaults)
        precondition(snapshot().isEmpty && defaults.bool(forKey: "larptok.tabs.labels"))
        precondition(excluded.allSatisfy { defaults.bool(forKey: $0) })
        _ = Archive.replace([:], with: copy, in: defaults)
        let restored = snapshot()
        precondition(restored["feed.ads"] as? Bool == true)
        precondition(restored["glass.width"] as? Double == 0.75)
        precondition(restored["accent"] as? String == "#AA1709")
        precondition(restored["media.order.groups"] as? [String] == ["copy", "download"])
        let bytes = try Archive.encode(restored)
        let original = try Archive.encode(values)
        precondition(bytes == original)
        for bad: [String: Any] in [["api.origin": "url"], ["glass.width": 99], ["feed.ads": 1],
                                   ["chat.streakAuto": true], ["media.order.groups": [1]], ["accent": "bad"]] {
            rejects { _ = try Archive.decode(json(["format": "LarpTok", "version": 1, "settings": bad])) }
        }
        rejects { _ = try Archive.decode(Data(count: Archive.maxBytes + 1)) }
        rejects { _ = try Archive.decode(json(["format": "LarpTok", "version": 2, "settings": [:] as [String: Any]])) }

        let nonce = String(repeating: "a", count: 32)
        let keyId = String(repeating: "b", count: 32)
        let key = try Contract.key("  " + String(repeating: "A", count: 20))
        precondition(key == String(repeating: "a", count: 20))
        rejects { _ = try Contract.key("short") }
        rejects { _ = try Contract.origin("http://invalid") }
        let challenge = try Contract.challenge(json(["ok": true, "nonce": nonce, "exp": 120]), now: 100)
        precondition(challenge == nonce)
        let fields: [String: Any] = ["token": key, "keyId": keyId, "deviceHash": "device", "exp": 500]
        let reply = try json(["ok": true, "session": fields])
        let session = try Contract.activation(reply, device: "device", now: 100)
        rejects { _ = try Contract.activation(reply, device: "other", now: 100) }
        for code in ["disabled", "device_limit", "expired", "invalid_license"] {
            rejects { _ = try Contract.activation(json(["ok": false, "error": code]), device: "device", now: 100) }
        }
        rejects { _ = try Contract.activation(json(["ok": false, "code": "device_limit"]), device: "device", now: 100) }
        rejects { _ = try Contract.activation(json(["ok": false, "code": "invalid_key"]), device: "device", now: 100) }
        func verify(_ ok: Bool, _ nonceValue: String, _ id: String, _ now: Int64) throws {
            let payload = try json(["ok": ok, "verify": true, "expiresAt": 500, "nonce": nonceValue, "code": "expired"])
            let lic: [String: Any] = ["a": id, "d": "device", "e": 500]
            let data = try json(["ok": true, "lic": lic, "payload": String(decoding: payload, as: UTF8.self)])
            try Contract.verify(data, session: session, nonce: nonce, now: now)
        }
        try verify(true, nonce, keyId, 100)
        rejects { try verify(false, nonce, keyId, 100) }
        rejects { try verify(true, "wrong", keyId, 100) }
        rejects { try verify(true, nonce, "other", 100) }
        rejects { try verify(true, nonce, keyId, 500) }
    }
}
