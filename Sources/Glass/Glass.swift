import SwiftUI

enum LTGlass {
    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Плавающая панель", "Floating tab bar")
        return LTSection("glass", "Liquid Glass", rows: [
            LTRow("tabbar", title + text(" ширина высота затемнение контур предпросмотр", " width height dimming outline preview")) { LTGlassToggle(title: title, text: text) },
            LTRow("areas", text("Liquid Glass кнопки карточки диалоги уведомления истории",
                                "Liquid Glass buttons cards dialogs notifications stories")) {
                if #available(iOS 26.0, *) {
                    NavigationLink(destination: LTGlassAreas(text: text)) {
                        Text("Liquid Glass")
                    }
                } else {
                    Text(text("Liquid Glass требует iOS 26", "Liquid Glass requires iOS 26")).foregroundColor(.secondary)
                }
            },
            .options("items", text("Вкладки и порядок", "Tabs and order"), [
                LTOption("tabs.home", text("Скрыть главную", "Hide Home")),
                LTOption("tabs.friends", text("Скрыть друзей", "Hide Friends")),
                LTOption("tabs.create", text("Скрыть плюс", "Hide Create")),
                LTOption("tabs.inbox", text("Скрыть входящие", "Hide Inbox")),
                LTOption("tabs.profile", text("Скрыть профиль", "Hide Profile"))
            ]),
            .options("tabs", text("Поведение панели", "Bar behavior"), [
                LTOption("glass.light", text("Экономный режим", "Low power bar"),
                         note: text("Без размытия и анимаций панели. Включается автоматически при сильном нагреве или энергосбережении.",
                                    "Disables bar blur and animations. Automatic under high thermal load or Low Power Mode.")),
                LTOption("tabs.defer", text("Сдвиг подсветки перед переключением", "Slide highlight before switching")),
                LTOption("tabs.scale", text("Уменьшать при прокрутке", "Shrink on scroll")),
                LTOption("tabs.labels", text("Скрыть подписи", "Hide labels")),
                LTOption("tabs.friendsBadge", text("Скрыть счётчик друзей", "Hide Friends badge")),
                LTOption("tabs.inboxDot", text("Скрыть точку на «Входящих»", "Hide Inbox dot")),
                LTOption("tabs.inboxBadge", text("Скрыть счётчик входящих", "Hide Inbox badge"))
            ])
        ])
    }
}

private struct LTGlassToggle: View {
    let title: String
    let text: LTLabels
    @AppStorage("larptok.glass.enabled") private var enabled = true
    var body: some View {
        Toggle(title, isOn: $enabled)
            .onChange(of: enabled) { _ in
                NotificationCenter.default.post(name: Notification.Name("LarpTokGlassChanged"), object: nil)
            }
        NavigationLink(destination: LTTabEditor(text: text)) {
            Text(text("Вид панели и предпросмотр", "Appearance and preview"))
        }
        Button(text("Показать все вкладки без подписей", "Show all tabs without labels")) {
            let defaults = UserDefaults.standard
            for key in ["home", "friends", "create", "inbox", "profile"] {
                defaults.set(false, forKey: "larptok.tabs." + key)
            }
            defaults.set(true, forKey: "larptok.tabs.labels")
            if enabled {
                NotificationCenter.default.post(name: Notification.Name("LarpTokGlassChanged"), object: nil)
            } else {
                enabled = true
            }
        }
        .buttonStyle(.borderless)
    }
}
