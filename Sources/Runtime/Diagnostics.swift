import SwiftUI

final class LTDiagnostics: ObservableObject {
    static let shared = LTDiagnostics()
    @Published var counts: [String: Int] = [:]
}

// Only internal feature identifiers and counters cross this boundary.
@_cdecl("LTLocalRecord")
public func recordFeature(_ key: NSString, _ amount: Int, _ kind: NSString) {
    let name = "[" + (kind as String) + "] " + (key as String)
    DispatchQueue.main.async {
        let state = LTDiagnostics.shared
        if amount < 0 { state.counts[name] = -1 }
        else { state.counts[name] = max(0, state.counts[name] ?? 0) + amount }
    }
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
