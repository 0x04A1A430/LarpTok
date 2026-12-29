import SwiftUI

struct LTGlassAreas: View {
    let text: LTLabels
    @AppStorage("larptok.glass.overrideAreas") private var enabled = false

    private var groups: [LTOption] {
        [
            LTOption("glass.area.feed", text("Карточки ленты и рекомендации", "Feed cards and recommendations")),
            LTOption("glass.area.controls", text("Кнопки и меню", "Buttons and menus")),
            LTOption("glass.area.surfaces", text("Окна и диалоги", "Sheets and dialogs")),
            LTOption("glass.area.notifications", text("Уведомления в приложении", "In-app notifications")),
            LTOption("glass.area.stories", text("Истории и редактор", "Stories and editor")),
            LTOption("glass.area.extras", text("Магазин, опросы и превью эфиров", "Shop, polls and LIVE previews"))
        ]
    }

    private func selectAll(_ value: Bool) {
        for option in groups {
            UserDefaults.standard.set(value, forKey: "larptok." + option.id)
        }
        NotificationCenter.default.post(name: Notification.Name("LarpTokGlassChanged"), object: nil)
    }

    var body: some View {
        Form {
            Section(footer: Text(text("При выключении возвращаются настройки TikTok. Для некоторых изменений нужно заново открыть приложение.",
                                      "Turn off to restore TikTok defaults. Some changes require reopening the app."))) {
                Toggle(text("Настроить Liquid Glass", "Customize Liquid Glass"), isOn: $enabled)
            }
            Section(header: LTSectionHeading(title: text("Где применять эффект", "Where to use glass"))) {
                ForEach(groups) { option in LTOptionSwitch(option: option) }
            }.disabled(!enabled)
            Section(header: LTSectionHeading(title: text("Все разделы", "All sections"))) {
                Button(text("Включить всё", "Enable all")) { selectAll(true) }
                Button(text("Выключить всё", "Disable all")) { selectAll(false) }
            }.disabled(!enabled)
        }
        .navigationTitle("Liquid Glass")
        .onChange(of: enabled) { _ in
            NotificationCenter.default.post(name: Notification.Name("LarpTokGlassChanged"), object: nil)
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}
