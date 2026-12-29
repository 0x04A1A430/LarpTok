import SwiftUI

enum LTPreferences {
    static func section(_ text: LTLabels, language: Binding<String>, showAll: Binding<Bool>,
                        theme: Binding<String>) -> LTSection {
        let lang = text("Язык меню", "Menu language")
        let mode = text("Тема меню", "Menu theme")
        let tabs = text("Показать все разделы", "Show all sections")
        return LTSection("preferences", text("Меню", "Menu"), rows: [
            LTRow("appLock", text("Блокировка приложения Face ID код-пароль", "App lock Face ID passcode")) {
                LTLockOption(text: text)
            },
            LTRow("tabLocks", text("Защита вкладок избранное понравившиеся только я", "Profile locks saved liked private")) {
                NavigationLink(destination: LTTabLocks(text: text)) {
                    Text(text("Защита вкладок профиля", "Profile tab locks"))
                }
            },
            LTRow("font", text("Свои шрифты", "Custom fonts")) {
                Button(text("Свои шрифты", "Custom fonts")) {
                    NotificationCenter.default.post(name: Notification.Name("LTFont"), object: nil)
                }
            },
            LTRow("updates", text("API и обновления", "API and updates")) {
                Button(text("API и обновления", "API and updates")) {
                    NotificationCenter.default.post(name: Notification.Name("LTUpdates"), object: nil)
                }
            },
            LTRow("history", text("Автоочистка истории поиска", "Clear search history automatically")) {
                Button(text("Автоочистка истории поиска", "Clear search history automatically")) {
                    NotificationCenter.default.post(name: Notification.Name("LTChangeSearchHistory"), object: nil)
                }
            },
            .options("keyboard", text("Клавиатура", "Keyboard"), [
                LTOption("appearance.keyboard", text("Тёмная клавиатура в тёмной теме", "Dark keyboard in dark mode"))
            ]),
            LTRow("selected_language", lang) {
                Picker(lang, selection: language) {
                    Text("Русский").tag("ru")
                    Text("English").tag("en")
                }
            },
            LTRow("theme", mode) {
                Picker(mode, selection: theme) {
                    Text(text("Как в системе", "System")).tag("system")
                    Text(text("Светлая", "Light")).tag("light")
                    Text(text("Тёмная", "Dark")).tag("dark")
                }
            },
            LTRow("show_all_settings", tabs) {
                Toggle(isOn: showAll) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tabs)
                        Text(text("Включая экспериментальные настройки",
                                  "Includes experimental settings"))
                            .font(.footnote).foregroundColor(.secondary)
                    }
                }
            }
        ])
    }
}

private struct LTLockOption: View {
    let text: LTLabels
    @AppStorage("larptok.privacy.appLock") private var enabled = false

    var body: some View {
        Toggle(isOn: Binding(get: { enabled }, set: { _ in
            NotificationCenter.default.post(name: Notification.Name("LTChangeLock"), object: nil)
        })) {
            VStack(alignment: .leading, spacing: 4) {
                Text(text("Блокировка TikTok", "Lock TikTok"))
                Text(text("При запуске и возврате в приложение подтверждайте вход биометрией или кодом iPhone.",
                          "Use biometrics or your iPhone passcode at launch and when returning to the app."))
                    .font(.footnote).foregroundColor(.secondary)
            }
        }
    }
}
