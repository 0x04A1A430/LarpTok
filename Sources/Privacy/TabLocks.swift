import SwiftUI

struct LTTabLocks: View {
    let text: LTLabels
    @AppStorage("larptok.privacy.tabs") private var enabled = false
    @AppStorage("larptok.privacy.saved") private var saved = false
    @AppStorage("larptok.privacy.liked") private var liked = false
    @AppStorage("larptok.privacy.private") private var personal = false
    @AppStorage("larptok.privacy.delay") private var delay = 0

    // Only the authentication callback writes the preference.
    private func secured<T>(_ name: String, _ current: Binding<T>) -> Binding<T> {
        Binding(get: { current.wrappedValue }, set: { value in
            NotificationCenter.default.post(name: Notification.Name("LTChangeLock"), object: nil,
                userInfo: ["key": "larptok.privacy." + name, "value": value])
        })
    }

    var body: some View {
        Form {
            Section(footer: Text(text("Защита действует в вашем профиле. Выберите вкладки ниже.",
                                      "Only your own profile is affected. Select tabs below."))) {
                Toggle(text("Защита вкладок", "Protect tabs"), isOn: secured("tabs", $enabled))
            }
            Section(header: LTSectionHeading(title: text("Вкладки", "Tabs"))) {
                Toggle(text("Избранное", "Saved"), isOn: secured("saved", $saved))
                Toggle(text("Понравившиеся", "Liked"), isOn: secured("liked", $liked))
                Toggle(text("Только я", "Private"), isOn: secured("private", $personal))
            }.disabled(!enabled)
            Section(header: LTSectionHeading(title: text("Повторная блокировка", "Lock again"))) {
                Picker(text("После выхода", "After leaving"), selection: secured("delay", $delay)) {
                    Text(text("Сразу", "Immediately")).tag(0)
                    Text(text("Через минуту", "After 1 minute")).tag(60)
                    Text(text("Через 5 минут", "After 5 minutes")).tag(300)
                }.pickerStyle(.inline)
            }.disabled(!enabled)
        }
        .navigationTitle(text("Защита вкладок", "Profile locks"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
