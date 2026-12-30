import Foundation

@main
struct CheckBackup {
    typealias Archive = LTSettingsArchive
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
        let excluded = ["foreign", "larptok.api.origin", "larptok.privacy.appLock",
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
    }
}
