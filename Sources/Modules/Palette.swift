import SwiftUI

enum LTPalette {
    static func color(_ key: String) -> Color {
        switch key {
        case "violet": return .purple
        case "coral": return .pink
        default: return .blue
        }
    }

    static func section(_ text: LTLabels, accent: Binding<String>) -> LTSection {
        let title = text("Цвет акцента", "Accent color")
        return LTSection("palette", text("Эксперименты", "Experiments"), "paintpalette",
                         experimental: true, rows: [
            LTRow("accent", title) {
                Picker(title, selection: accent) {
                    Text(text("Синий", "Blue")).tag("blue")
                    Text(text("Фиолетовый", "Violet")).tag("violet")
                    Text(text("Розовый", "Pink")).tag("coral")
                }
            }
        ])
    }
}
