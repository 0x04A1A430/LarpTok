import SwiftUI

final class LTDiagnostics: ObservableObject {
    static let shared = LTDiagnostics()
    @Published var counts: [String: Int] = [:]
}

// Only internal feature identifiers and counters cross this boundary.
@_cdecl("LTRecord")
public func recordFeature(_ key: NSString, _ amount: Int) {
    let name = key as String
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
            Section(footer: Text(text("0 — метод найден, вызовов пока нет. Счётчики сбрасываются при запуске. media.downloaded считает временные файлы. Успешный экспорт отмечается отдельно в media.photos, media.files или media.shared.",
                                      "0 means available but not called. Counters reset on launch. media.downloaded counts temporary files. Completed exports appear under media.photos, media.files or media.shared."))) {
                Text(report).font(.system(.footnote, design: .monospaced))
            }
            Button(text("Скопировать отчёт", "Copy report")) { UIPasteboard.general.string = report }
        }.navigationTitle(text("Диагностика", "Diagnostics"))
    }

    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Диагностика", "Diagnostics")
        return LTSection("diagnostics", "LarpTok", "gear", rows: [
            LTRow("report", title) {
                NavigationLink(destination: LTDiagnosticView(text: text)) {
                    Label(title, systemImage: "waveform.path.ecg")
                }
            }
        ])
    }
}
