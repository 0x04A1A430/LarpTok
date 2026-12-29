import SwiftUI

enum LTPalette {
    static let brand = Color(red: 254.0 / 255, green: 44.0 / 255, blue: 85.0 / 255)

    static func color(_ key: String) -> Color {
        switch key {
        case "violet": return .purple
        case "coral": return .pink
        case "blue": return .blue
        default: return brand
        }
    }

    static func section(_ text: LTLabels, accent: Binding<String>) -> LTSection {
        let title = text("Цвет акцента", "Accent color")
        return LTSection("palette", text("Эксперименты", "Experiments"),
                         experimental: true, rows: [
            LTRow("accent", title) {
                Picker(title, selection: accent) {
                    Text(text("Как в TikTok", "TikTok default")).tag("default")
                    Text(text("Синий", "Blue")).tag("blue")
                    Text(text("Фиолетовый", "Violet")).tag("violet")
                    Text(text("Розовый", "Pink")).tag("coral")
                }
            },
            LTRow("flex", text("Инспектор FLEX для разработчиков", "FLEX developer inspector")) {
                Button(text("Показать или скрыть FLEX", "Show or hide FLEX")) {
                    NotificationCenter.default.post(name: Notification.Name("LTToggleExplorer"), object: nil)
                }
            }
        ])
    }
}
