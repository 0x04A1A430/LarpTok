import SwiftUI

final class LTDiagnostics: ObservableObject {
    static let shared = LTDiagnostics()
    @Published private(set) var counts: [String: Int] = [:]

    @discardableResult
    @MainActor func reload() -> NSMutableDictionary {
        let stats = NSMutableDictionary()
        NotificationCenter.default.post(name: Notification.Name("LTDiagnosticSnapshot"), object: stats)
        counts = stats["counts"] as? [String: Int] ?? [:]
        return stats
    }

    @MainActor func snapshot(options: [String]) -> LTDeviceReport {
        let native = NSMutableDictionary()
        NotificationCenter.default.post(name: Notification.Name("LTDeveloperRun"), object: native)
        let stats = reload()
        let checks = native["tests"] as? [String: NSNumber] ?? [:]
        let hooks = native["hooks"] as? [String: NSNumber] ?? [:]
        let prefs = UserDefaults.standard
        let process = ProcessInfo.processInfo
        let app = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        func rangeOK(_ lower: String, _ upper: String) -> Int {
            let a = prefs.double(forKey: "larptok.feed." + lower)
            let b = prefs.double(forKey: "larptok.feed." + upper)
            return a.isFinite && b.isFinite && a >= 0 && (b == 0 || a <= b) ? 1 : 0
        }
        let screen = UIScreen.main
        let supported = (app ?? "").split(separator: ".").compactMap { Int($0) }
        let supportedOK = supported.count == 3 &&
            (supported[0] > 48 || (supported[0] == 48 && supported[1] > 3) ||
             (supported[0] == 48 && supported[1] == 3 && supported[2] >= 0))
        var metrics: [String: Int] = ["supported": supportedOK ? 1 : 0, "thermal": process.thermalState.rawValue,
                       "lowPower": process.isLowPowerModeEnabled ? 1 : 0, "seconds": (stats["seconds"] as? NSNumber)?.intValue ?? 0,
                       "width": Int(screen.bounds.width), "height": Int(screen.bounds.height),
                       "scale": Int(screen.scale), "reduceMotion": UIAccessibility.isReduceMotionEnabled ? 1 : 0,
                       "durationValid": rangeOK("minSeconds", "maxSeconds"), "datesValid": rangeOK("from", "until")]
        for key in ["regionMode", "available", "reads", "changes", "apiConfigured"] {
            if let value = native[key] as? NSNumber { metrics[key] = value.intValue }
        }
        let defaults: Set<String> = ["glass.enabled", "feed.forYou", "feed.following", "feed.friends", "tabs.labels"]
        let names = defaults.union(options).union(["feed.enabled", "feed.ads", "feed.photos", "feed.ai",
            "feed.live", "feed.reposts", "feed.profiles", "feed.chat", "player.enabled"])
        let enabled = names.filter { key in
            (prefs.object(forKey: "larptok." + key) as? Bool) ?? defaults.contains(key)
        }
        metrics["switches"] = names.count
        metrics["droppedEvents"] = (stats["droppedEvents"] as? NSNumber)?.intValue ?? 0
        return LTDeviceReport(tests: checks.mapValues { $0.boolValue }, hooks: hooks.mapValues { $0.intValue },
            events: counts, unavailable: stats["missing"] as? [String] ?? [], recent: stats["recent"] as? [String] ?? [],
            flags: Array(enabled), metrics: metrics)
    }
}

struct LTDiagnosticView: View {
    let text: LTLabels
    var options: [String] = []
    @ObservedObject private var state = LTDiagnostics.shared

    @State private var result: LTDeviceReport?
    @State private var report = ""
    @State private var running = false
    @State private var file: LTLogFile?
    @State private var shareError = false
    @State private var reapplied = -1

    private func enabledOptions() -> [String] {
        let prefs = UserDefaults.standard
        let defaults: Set<String> = ["glass.enabled", "feed.forYou", "feed.following", "feed.friends", "tabs.labels"]
        let extra: Set<String> = ["feed.enabled", "feed.ads", "feed.photos", "feed.ai",
            "feed.live", "feed.reposts", "feed.profiles", "feed.chat", "player.enabled"]
        let keys = Set(options).union(defaults).union(extra)
        return keys.filter { key in
            (prefs.object(forKey: "larptok." + key) as? Bool) ?? defaults.contains(key)
        }.sorted()
    }

    private func reapplyEnabled() {
        let prefs = UserDefaults.standard
        let defaults: Set<String> = ["glass.enabled", "feed.forYou", "feed.following", "feed.friends", "tabs.labels"]
        let extra: Set<String> = ["feed.enabled", "feed.ads", "feed.photos", "feed.ai",
            "feed.live", "feed.reposts", "feed.profiles", "feed.chat", "player.enabled"]
        let keys = Set(options).union(defaults).union(extra).sorted()
        let center = NotificationCenter.default
        for key in keys {
            center.post(name: Notification.Name("LTOptionChanged"), object: key)
        }
        for event in ["LTFeedRulesChanged", "LTAppAccentChanged", "LarpTokGlassChanged",
                      "LarpTokGlassStyleChanged", "LTPlayerChanged", "LTPlayerEndChanged",
                      "LTRegionChanged", "LTLimitChanged"] {
            center.post(name: Notification.Name(event), object: nil)
        }
        reapplied = keys.count
    }

    private func run() {
        guard !running else { return }
        running = true
        copied = false
        shareError = false
        DispatchQueue.main.async {
            let snapshot = state.snapshot(options: options)
            let app = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
            #if LT_CI
            let build = ltRunNumber + " " + ltRevision
            #else
            let build = "local"
            #endif
            report = snapshot.render(app: app, ios: UIDevice.current.systemVersion, build: build)
            result = snapshot
            running = false
        }
    }

    private func share() {
        do {
            file = try LTLogFile(report)
        } catch { shareError = true }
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

    @ViewBuilder private var checks: some View {
        Section(footer: Text(text("Сначала воспроизведите проблему. Проверка не отправляет сообщения, не публикует видео и не загружает отчёт на сервер.",
                                  "Reproduce the issue first. Checks do not send messages, post videos or upload the report."))) {
            Button(action: run) {
                Text(running ? text("Проверяю…", "Checking…") : text("Проверить всё", "Run all checks"))
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 36)
            }.buttonStyle(.borderedProminent).disabled(running)
            Divider()
            Button(text("Переприменить включённые настройки", "Reapply enabled settings"), action: reapplyEnabled)
            if reapplied >= 0 {
                Text(text("Применено настроек: ", "Settings reapplied: ") + "\(reapplied)")
                    .font(.footnote).foregroundColor(.secondary)
            }
        }
        if let result = result {
            Section(header: LTSectionHeading(title: text("Результат", "Results")),
                    footer: Text(text("Совпадение сигнатур не подтверждает работу функции. Альтернативные компоненты TikTok могут не загрузиться.",
                                      "Matching signatures do not confirm behavior. Optional TikTok components may not be loaded."))) {
                Text(result.date, style: .time).foregroundColor(.secondary)
                Text(text("Тесты алгоритмов", "Algorithm tests") + "   \(result.tests.values.filter { $0 }.count)/\(result.tests.count)")
                Text(text("Совместимые методы", "Matching methods") + "   \(result.hooks.count - result.incompatible.count)/\(result.hooks.count)")
                if !result.failures.isEmpty {
                    Text(result.failures.joined(separator: "\n")).foregroundColor(.red).font(.footnote)
                }
                if !result.errors.isEmpty {
                    DisclosureGroup(text("Ошибки за сеанс", "Session errors") + " · \(result.errors.count)") {
                        Text(result.errors.joined(separator: "\n")).font(.footnote.monospaced())
                    }
                }
                if !result.incompatible.isEmpty {
                    DisclosureGroup(text("Расхождения", "Mismatches") + " · \(result.incompatible.count)") {
                        Text(result.incompatible.joined(separator: "\n")).font(.footnote.monospaced())
                    }
                }
                if let level = result.metrics["thermal"] {
                    let levels = [text("Норма", "Nominal"), text("Умеренный", "Fair"),
                                  text("Сильный", "Serious"), text("Критический", "Critical")]
                    Text(text("Нагрев", "Thermal state") + " · " + (levels.indices.contains(level) ? levels[level] : "—"))
                }
            }
            Section(footer: Text(text("В отчёте версии, активные переключатели, тесты и события сеанса. Без содержимого чатов, ссылок и данных аккаунта.",
                                      "Includes versions, enabled switches, tests and session events. No chat text, links or account data."))) {
                Button(text("Поделиться логом (.txt)", "Share log (.txt)"), action: share)
                Button(copied ? text("Лог скопирован", "Log copied") : text("Скопировать лог", "Copy log")) {
                    UIPasteboard.general.setItems([["public.utf8-plain-text": report]],
                        options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copied = false }
                }
                NavigationLink(text("Посмотреть лог", "Preview log")) {
                    ScrollView {
                        Text(verbatim: report).font(.caption.monospaced()).textSelection(.enabled).padding()
                    }.navigationTitle(text("Лог", "Log"))
                }
                if shareError {
                    Text(text("Не удалось создать файл. Скопируйте лог.", "Could not create file. Copy the log.")).foregroundColor(.red)
                }
            }.disabled(running)
        }
    }

    var body: some View {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let keys = state.counts.keys.filter { key in
            let count = state.counts[key] ?? 0
            let issue = count < 0 || (key.hasPrefix("[error]") && count > 0)
            return (!issuesOnly || issue) && (term.isEmpty || key.localizedCaseInsensitiveContains(term))
        }.sorted()
        return Form {
            checks
            Section {
                Button(text("Отчёты через API", "API reports")) {
                    NotificationCenter.default.post(name: Notification.Name("LTReportOptions"), object: nil)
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
        .sheet(item: $file) { item in LTLogShare(file: item) }
        .navigationTitle(text("Для разработчика", "Developer"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { state.reload() }
    }

    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Диагностика, тесты и лог", "Diagnostics, tests and logs")
        return LTSection("diagnostics", "LarpTok", rows: [
            LTRow("report", title) {
                NavigationLink(destination: LTDiagnosticView(text: text)) {
                    Text(title)
                }
            }
        ])
    }
}

private final class LTLogFile: Identifiable {
    let url: URL
    init(_ report: String) throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("LarpTok-\(UUID().uuidString).txt")
        try Data(report.utf8).write(to: url, options: [.atomic, .completeFileProtection])
    }
    deinit {
        do { try FileManager.default.removeItem(at: url) }
        catch { NotificationCenter.default.post(name: Notification.Name("LTDiagnosticCleanupError"), object: nil) }
    }
}

private struct LTLogShare: UIViewControllerRepresentable {
    let file: LTLogFile
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [file.url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
