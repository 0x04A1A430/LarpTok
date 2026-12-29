import SwiftUI

final class LTDiagnostics: ObservableObject {
    static let shared = LTDiagnostics()
    @Published private(set) var counts: [String: Int] = [:]
    private let lock = NSLock()
    private var totals: [String: Int] = [:]
    private var queued = false

    // Hooks may run on different queues. Preserve event order, but publish once per burst.
    func record(_ name: String, _ amount: Int) {
        lock.lock()
        totals[name] = amount < 0 ? -1 : max(0, totals[name] ?? 0) + amount
        let schedule = !queued
        queued = true
        lock.unlock()
        guard schedule else { return }
        DispatchQueue.main.async {
            self.lock.lock()
            let snapshot = self.totals
            self.queued = false
            self.lock.unlock()
            self.counts = snapshot
        }
    }
}

// Only internal feature identifiers and counters cross this boundary.
@_cdecl("LTLocalRecord")
public func recordFeature(_ key: NSString, _ amount: Int, _ kind: NSString) {
    let name = "[" + (kind as String) + "] " + (key as String)
    LTDiagnostics.shared.record(name, amount)
}

struct LTDiagnosticView: View {
    let text: LTLabels
    @ObservedObject private var state = LTDiagnostics.shared

    private var report: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let header = "LarpTok · iOS " + UIDevice.current.systemVersion + " · TikTok " + version
        return ([header] + state.counts.keys.sorted().map {
            let count = state.counts[$0] ?? 0
            return $0 + "   " + (count < 0 ? text("недоступно", "unavailable") : String(count))
        }).joined(separator: "\n")
    }

    var body: some View {
        Form {
            Button(text("Отчёты через API", "API reports")) {
                NotificationCenter.default.post(name: Notification.Name("LTReportOptions"), object: nil)
            }
            Button(text("Скопировать отчёт", "Copy report")) { UIPasteboard.general.string = report }
            Section(header: Text(text("call — вызов · ok — результат · error — ошибка · cancel — отмена",
                                      "call · ok · error · cancel")),
                    footer: Text(text("0 — вызовов ещё не было. media.downloaded считает временные файлы, media.photos — сохранённые в Фото.",
                                      "0 means no calls yet. media.downloaded counts temporary files. media.photos counts saves to Photos."))) {
                Text(report).font(.system(.footnote, design: .monospaced))
            }
        }.navigationTitle(text("Диагностика", "Diagnostics"))
    }

    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Диагностика", "Diagnostics")
        return LTSection("diagnostics", "LarpTok", rows: [
            LTRow("report", title) {
                NavigationLink(destination: LTDiagnosticView(text: text)) {
                    Text(title)
                }
            }
        ])
    }
}
