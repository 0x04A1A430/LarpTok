import SwiftUI

enum LTPreferences {
    static func section(_ text: LTLabels, language: Binding<String>, showAll: Binding<Bool>,
                        theme: Binding<String>) -> LTSection {
        let lang = text("Язык меню", "Menu language")
        let mode = text("Тема меню", "Menu theme")
        let tabs = text("Показать все разделы", "Show all sections")
        return LTSection("preferences", text("Меню", "Menu"), "slider.horizontal.3", rows: [
            LTRow("font", text("Шрифт приложения", "App font")) {
                Button(text("Шрифт приложения", "App font")) {
                    NotificationCenter.default.post(name: Notification.Name("LTFont"), object: nil)
                }
            },
            LTRow("updates", text("API и обновления", "API and updates")) {
                Button(text("API и обновления", "API and updates")) {
                    NotificationCenter.default.post(name: Notification.Name("LTUpdates"), object: nil)
                }
            },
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
