import SwiftUI

enum LTPalette {
    static let brand = rgb(0xFE2C55)

    static func rgb(_ value: Int) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 255) / 255,
              green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    static func components(_ color: Color) -> Int? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        guard UIColor(color).getRed(&r, green: &g, blue: &b, alpha: nil) else { return nil }
        func channel(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        return (channel(r) << 16) | (channel(g) << 8) | channel(b)
    }

    static func color(_ key: String) -> Color {
        switch key {
        case "violet": return .purple
        case "coral": return .pink
        case "blue": return .blue
        case "jade": return rgb(0x008F86)
        case "orange": return rgb(0xEE6A24)
        default:
            guard key.hasPrefix("#"), key.utf8.count == 7,
                  let value = Int(key.dropFirst(), radix: 16), value >= 0 else { return brand }
            return rgb(value)
        }
    }

    static func section(_ text: LTLabels, accent: Binding<String>, showAll: Bool) -> LTSection {
        let title = text("Цвета и вид меню", "Colors and layout")
        return LTSection("palette", title, rows: [
            LTRow("accent", title + text(" акцент скругление плотность подсветка вкладки",
                                          " accent corners density tab highlight")) {
                NavigationLink(destination: LTPaletteEditor(text: text, accent: accent)) {
                    HStack {
                        Text(title)
                        Spacer()
                        Circle().fill(color(accent.wrappedValue)).frame(width: 20, height: 20)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.15)))
                            .accessibilityHidden(true)
                    }
                }
            }
        ] + (showAll ? [
            LTRow("flex", text("Инспектор FLEX для разработчиков", "FLEX developer inspector")) {
                Button(text("Показать или скрыть FLEX", "Show or hide FLEX")) {
                    NotificationCenter.default.post(name: Notification.Name("LTToggleExplorer"), object: nil)
                }
            }
        ] : []))
    }
}

private struct LTPaletteEditor: View {
    let text: LTLabels
    @Binding var accent: String
    @AppStorage("larptok.menu.radius") private var radius = 12.0
    @AppStorage("larptok.menu.compact") private var compact = false
    @AppStorage("larptok.glass.color") private var highlight = 0xFFFFFF

    private var custom: Binding<Color> {
        Binding(get: { LTPalette.color(accent) }, set: { color in
            if let value = LTPalette.components(color) { accent = String(format: "#%06X", value) }
        })
    }

    private var tabColor: Binding<Color> {
        Binding(get: { LTPalette.rgb(highlight) }, set: { color in
            if let value = LTPalette.components(color) { highlight = value }
        })
    }

    private var presets: some View {
        let names = ["default": "TikTok", "blue": text("Синий", "Blue"), "violet": text("Фиолетовый", "Violet"),
                     "coral": text("Розовый", "Pink"), "jade": text("Бирюзовый", "Teal"),
                     "orange": text("Оранжевый", "Orange")]
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 44, maximum: 60), spacing: 4)], spacing: 4) {
            ForEach(["default", "blue", "violet", "coral", "jade", "orange"], id: \.self) { key in
                Button { accent = key } label: {
                    Circle().fill(LTPalette.color(key)).frame(width: 30, height: 30)
                        .frame(width: 40, height: 40)
                        .overlay(Circle().strokeBorder(Color.primary, lineWidth: accent == key ? 2 : 0))
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(names[key] ?? key)
                .accessibilityAddTraits(accent == key ? .isSelected : [])
            }
        }
    }

    var body: some View {
        Form {
            Section(header: LTSectionHeading(title: text("Цвет акцента", "Accent color"))) {
                presets
                ColorPicker(selection: custom, supportsOpacity: false) {
                    VStack(alignment: .leading) {
                        Text(text("Свой цвет", "Custom color"))
                        if accent.hasPrefix("#") { Text(accent).font(.caption).foregroundColor(.secondary) }
                    }
                }
            }
            Section(header: LTSectionHeading(title: text("Меню", "Menu"))) {
                VStack(alignment: .leading) {
                    HStack {
                        Text(text("Скругление", "Corner radius"))
                        Spacer()
                        Text(String(format: "%.0f", radius)).monospacedDigit().foregroundColor(.secondary)
                    }
                    Slider(value: $radius, in: 0...24, step: 1)
                        .accessibilityLabel(text("Скругление", "Corner radius"))
                        .accessibilityValue(String(format: "%.0f", radius))
                }
                Toggle(text("Компактные строки", "Compact rows"), isOn: $compact)
            }
            Section(header: LTSectionHeading(title: text("Плавающая панель", "Floating tab bar"))) {
                ColorPicker(text("Подсветка вкладки", "Tab highlight"), selection: tabColor, supportsOpacity: false)
                if highlight != 0xFFFFFF {
                    Button(text("Вернуть белую подсветку", "Restore white highlight")) { highlight = 0xFFFFFF }
                }
            }
            Section {
                Button(text("Вернуть стандартное оформление", "Reset colors and layout")) {
                    accent = "default"
                    radius = 12
                    compact = false
                    highlight = 0xFFFFFF
                }
                .foregroundColor(.primary)
            }
        }
        .navigationTitle(text("Цвета и вид меню", "Colors and layout"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: highlight) { _ in
            NotificationCenter.default.post(name: Notification.Name("LarpTokGlassStyleChanged"), object: nil)
        }
    }
}
