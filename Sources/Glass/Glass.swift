import SwiftUI

enum LTGlass {
    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Плавающая панель", "Floating tab bar")
        return LTSection("glass", "Liquid Glass", "rectangle.roundedbottom", rows: [
            LTRow("tabbar", title) { LTGlassToggle(title: title) },
            LTRow("areas", text("Liquid Glass кнопки карточки диалоги уведомления истории",
                                "Liquid Glass buttons cards dialogs notifications stories")) {
                if #available(iOS 26.0, *) {
                    NavigationLink(destination: LTGlassAreas(text: text)) {
                        Label("Liquid Glass", systemImage: "square.on.square")
                    }
                } else {
                    Label(text("Liquid Glass требует iOS 26", "Liquid Glass requires iOS 26"),
                          systemImage: "square.on.square").foregroundColor(.secondary)
                }
            },
            .options("tabs", text("Вкладки", "Tabs"), "rectangle.split.3x1", [
                LTOption("tabs.defer", text("Анимация перед переключением", "Animate before switching")),
                LTOption("tabs.scale", text("Уменьшать при прокрутке", "Shrink on scroll")),
                LTOption("tabs.duoGlass", text("Стеклянная панель на складном экране", "Glass on foldable displays")),
                LTOption("tabs.adaptive", text("Адаптивная лента на узком экране", "Adaptive feed on narrow screens")),
                LTOption("tabs.crop", text("Кадрировать видео под складной экран", "Crop for foldable display")),
                LTOption("tabs.schemeD", text("Раскладка D для ленты", "Layout D for feed")),
                LTOption("tabs.labels", text("Скрыть подписи", "Hide labels")),
                LTOption("tabs.home", text("Скрыть главную", "Hide Home")),
                LTOption("tabs.friends", text("Скрыть друзей", "Hide Friends")),
                LTOption("tabs.create", text("Скрыть плюс", "Hide Create")),
                LTOption("tabs.inbox", text("Скрыть входящие", "Hide Inbox")),
                LTOption("tabs.profile", text("Скрыть профиль", "Hide Profile")),
                LTOption("tabs.friendsBadge", text("Скрыть счётчик друзей", "Hide Friends badge")),
                LTOption("tabs.inboxBadge", text("Скрыть счётчик входящих", "Hide Inbox badge"))
            ])
        ])
    }
}

private struct LTGlassToggle: View {
    let title: String
    @AppStorage("larptok.glass.enabled") private var enabled = true
    var body: some View {
        Toggle(title, isOn: $enabled)
            .onChange(of: enabled) { _ in
                NotificationCenter.default.post(name: Notification.Name("LarpTokGlassChanged"), object: nil)
            }
    }
}
