import SwiftUI

final class LTDiagnostics: ObservableObject {
    static let shared = LTDiagnostics()
    @Published private(set) var counts: [String: Int] = [:]
    private let lock = NSLock()
    private var totals: [String: Int] = [:]
    private var queued = false
    private var visible = false

    func setVisible(_ value: Bool) {
        lock.lock()
        visible = value
        let snapshot = totals
        lock.unlock()
        if value { counts = snapshot }
    }

    // Hooks may run on different queues. Preserve event order, but publish once per burst.
    func record(_ name: String, _ amount: Int) {
        lock.lock()
        totals[name] = amount < 0 ? -1 : max(0, totals[name] ?? 0) + amount
        let schedule = visible && !queued
        if schedule { queued = true }
        lock.unlock()
        guard schedule else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            self.lock.lock()
            let snapshot = self.totals
            let publish = self.visible
            self.queued = false
            self.lock.unlock()
            if publish { self.counts = snapshot }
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

    @State private var query = ""
    @State private var issuesOnly = false
    @State private var copied = false

    private func event(_ key: String) -> some View {
        let count = state.counts[key] ?? 0
        let label = key.split(separator: " ", maxSplits: 1).last.map(String.init) ?? key
        let caption: String
        if count < 0 { caption = text("Недоступно", "Unavailable") }
        else if key.hasPrefix("[ok]") { caption = text("Успешно", "Success") }
        else if key.hasPrefix("[error]") { caption = text("Ошибки", "Errors") }
        else if key.hasPrefix("[cancel]") { caption = text("Отменено", "Cancelled") }
        else { caption = text("Вызовы", "Calls") }
        return HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(label).font(.body).fixedSize(horizontal: false, vertical: true)
                Text(caption).font(.footnote).foregroundColor(.secondary)
            }
            Spacer()
            if count >= 0 {
                Text(count.formatted()).monospacedDigit()
                    .foregroundColor(key.hasPrefix("[error]") && count > 0 ? .red : .secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let keys = state.counts.keys.filter { key in
            let count = state.counts[key] ?? 0
            let issue = count < 0 || (key.hasPrefix("[error]") && count > 0)
            return (!issuesOnly || issue) && (term.isEmpty || key.localizedCaseInsensitiveContains(term))
        }.sorted()
        return Form {
            Section(header: LTSectionHeading(title: text("Отчёт за сеанс", "Session report"))) {
                Button(text("Отчёты через API", "API reports")) {
                    NotificationCenter.default.post(name: Notification.Name("LTReportOptions"), object: nil)
                }
                Button(copied ? text("Отчёт скопирован", "Report copied") : text("Скопировать отчёт", "Copy report")) {
                    UIPasteboard.general.string = report
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                }
            }
            Section(header: LTSectionHeading(title: text("События", "Events") + " · " + String(keys.count)),
                    footer: Text(text("Поиск и фильтр не меняют полный отчёт. Ноль означает, что событие ещё не происходило.",
                                      "Search and filters leave the full report intact. Zero means no events yet."))) {
                TextField(text("Найти событие", "Find an event"), text: $query)
                    .disableAutocorrection(true).textInputAutocapitalization(.never)
                Toggle(text("Только ошибки и недоступные функции", "Only errors and unavailable features"),
                       isOn: $issuesOnly)
                if keys.isEmpty {
                    Text(text("Нет подходящих событий", "No matching events")).foregroundColor(.secondary)
                }
                ForEach(keys, id: \.self) { key in event(key) }
            }
        }
        .navigationTitle(text("Диагностика", "Diagnostics"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { state.setVisible(true) }
        .onDisappear { state.setVisible(false) }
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
