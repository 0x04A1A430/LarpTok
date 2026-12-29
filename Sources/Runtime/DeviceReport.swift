import Foundation

// A snapshot is immutable once displayed. Only internal counters and fixed
// fields belong here, never preference dictionaries or exception descriptions.
struct LTDeviceReport {
    let tests: [String: Bool]
    let hooks: [String: Int]
    let events: [String: Int]
    let unavailable: [String]
    let recent: [String]
    let flags: [String]
    let metrics: [String: Int]
    let date = Date()

    var failures: [String] {
        var list = tests.compactMap { $0.value ? nil : $0.key }
        if tests.isEmpty { list.append("diagnostics.noTests") }
        if hooks.isEmpty { list.append("diagnostics.noChecks") }
        if metrics["supported"] != 1 { list.append("app.unsupportedVersion") }
        if metrics["regionMode"] == -1 { list.append("region.invalid") }
        if metrics["durationValid"] != 1 { list.append("feed.durationRange") }
        if metrics["datesValid"] != 1 { list.append("feed.dateRange") }
        return list.sorted()
    }

    var errors: [String] {
        events.compactMap { key, count in
            count > 0 && key.hasPrefix("[error] ") ? String(key.dropFirst(8)) + " ×\(count)" : nil
        }.sorted()
    }

    var incompatible: [String] {
        hooks.compactMap { name, status in
            guard status != 1 else { return nil }
            let reason = status == -1 ? "class" : status == -2 ? "method" : "signature"
            return name + " · " + reason
        }.sorted()
    }

    static func version(_ value: String) -> String {
        guard value.range(of: #"^[0-9]{1,8}(\.[0-9]{1,8}){0,3}\z"#, options: .regularExpression) != nil else { return "?" }
        return value
    }

    func render(app: String, ios: String, build: String) -> String {
        var lines = ["LarpTok 0.1.0 / diagnostics v1 / " + build,
                     ISO8601DateFormatter().string(from: date),
                     "TikTok " + Self.version(app) + " / iOS " + Self.version(ios),
                     "Synthetic tests and runtime presence only. No server or visual verification.",
                     "tests=\(tests.count) failedChecks=\(failures.count) runtime=\(hooks.count) mismatches=\(incompatible.count)",
                     "thermal 0=nominal 1=fair 2=serious 3=critical | regionMode 0=off 1=ru 2=basic 3=full"]
        func group(_ title: String, _ rows: [String]) {
            lines.append("\n[" + title + "]")
            lines.append(contentsOf: rows.isEmpty ? ["-"] : rows)
        }
        group("failed", failures)
        group("session errors", errors)
        group("runtime mismatches", incompatible)
        group("hook misses during setup, including optional variants", unavailable)
        group("environment", metrics.keys.sorted().map { "\($0)=\(metrics[$0]!)" })
        group("enabled switches", flags.sorted())
        group("algorithm tests", tests.keys.sorted().map { (tests[$0] == true ? "OK " : "FAIL ") + $0 })
        group("matched signatures", hooks.keys.filter { hooks[$0] == 1 }.sorted())
        group("session events, -1=missing 0=not observed", events.keys.sorted().map { "\($0) \(events[$0]!)" })
        group("recent activity, seconds from launch", recent)
        return lines.joined(separator: "\n")
    }
}
