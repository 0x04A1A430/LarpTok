import SwiftUI

enum LTGlass {
    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Плавающая панель", "Floating tab bar")
        return LTSection("glass", "Liquid Glass", "rectangle.roundedbottom", rows: [
            LTRow("tabbar", title) { LTGlassToggle(title: title) }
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
