import Foundation

@main
struct CheckReport {
    static func main() {
        let report = LTDeviceReport(tests: ["feed.ads": true, "voice.clip": false],
            hooks: ["feed.get": 1, "chat.set": -3, "story.get": -2, "player.show": -1],
            events: ["[call] player.display": 2, "[error] voice.playbackError": 1], unavailable: ["[call] feed.get"],
            recent: ["+1s [call] player.display"], flags: ["feed.ads"],
            metrics: ["supported": 1, "durationValid": 1, "datesValid": 1])
        precondition(report.failures == ["voice.clip"])
        precondition(report.errors == ["voice.playbackError ×1"])
        precondition(report.incompatible == ["chat.set · signature", "player.show · class", "story.get · method"])
        let log = report.render(app: "48.3.0", ios: "26.1\nprivate", build: "1")
        precondition(log.contains("OK feed.ads") && log.contains("FAIL voice.clip"))
        precondition(log.contains("TikTok 48.3.0 / iOS ?") && !log.contains("private"))
        precondition(log.contains("+1s [call] player.display"))
        let absent = LTDeviceReport(tests: [:], hooks: [:], events: [:], unavailable: [],
            recent: [], flags: [], metrics: [:])
        precondition(absent.failures.contains("diagnostics.noChecks"))
        precondition(absent.failures.contains("diagnostics.noTests"))
    }
}
