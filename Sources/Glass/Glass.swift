import SwiftUI

enum LTGlass {
    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Плавающая панель", "Floating tab bar")
        return LTSection("glass", "Liquid Glass", "rectangle.roundedbottom", rows: [
            LTRow("tabbar", title) { LTGlassToggle(title: title) },
            .options("tabs", text("Вкладки", "Tabs"), "rectangle.split.3x1", [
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
