import SwiftUI

@objc(LTMenuColors)
final class LTMenuColors: NSObject {
    @objc static var menuTint: UIColor { LTPalette.menuTint(accent) }

    @objc static var accentForeground: UIColor {
        let value = LTPalette.components(Color(accent)) ?? 0xFE2C55
        return UIColor(LTPalette.foreground(value))
    }

    @objc static var accent: UIColor {
        UIColor(LTPalette.color(UserDefaults.standard.string(forKey: "larptok.accent") ?? "default"))
    }
}

enum LTPalette {
    static let brand = rgb(0xFE2C55)

    static func rgb(_ value: Int) -> Color {
        Color(.sRGB, red: Double(value >> 16 & 255) / 255,
              green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
    }

    static func components(_ color: Color) -> Int? { components(UIColor(color)) }

    private static func components(_ color: UIColor) -> Int? {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        guard color.getRed(&r, green: &g, blue: &b, alpha: nil) else { return nil }
        func channel(_ v: CGFloat) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        return (channel(r) << 16) | (channel(g) << 8) | channel(b)
    }

    private static func luminance(_ value: Int) -> Double {
        func linear(_ channel: Int) -> Double {
            let v = Double(channel & 255) / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(value >> 16) + 0.7152 * linear(value >> 8) + 0.0722 * linear(value)
    }

    static func foreground(_ value: Int) -> Color {
        let level = luminance(value) + 0.05
        return level / 0.05 >= 1.05 / level ? .black : .white
    }

    static func menuTint(_ accent: UIColor) -> UIColor {
        UIColor { traits in
            let tint = accent.resolvedColor(with: traits)
            let surface = traits.userInterfaceStyle == .dark
                ? UIColor.secondarySystemGroupedBackground : UIColor.systemGroupedBackground
            guard let ink = components(tint),
                  let fill = components(surface.resolvedColor(with: traits)) else { return tint }
            let a = luminance(ink) + 0.05, b = luminance(fill) + 0.05
            return max(a, b) / min(a, b) >= 3 ? tint : UIColor.label.resolvedColor(with: traits)
        }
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
        let title = text("Цвет TikTok и вид меню", "TikTok color and menu layout")
        return LTSection("palette", title, rows: [
            LTRow("accent", title + text(" палитра цвет акцента выбрать цвет скругление плотность подсветка вкладки",
                                          " palette accent color choose color corners density tab highlight")) {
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

    private func saveAccent(_ key: String) {
        guard key != accent else { return }
        accent = key
        NotificationCenter.default.post(name: Notification.Name("LTAppAccentChanged"), object: nil)
    }

    private var custom: Binding<Color> {
        Binding(get: { LTPalette.color(accent) }, set: { color in
            if let value = LTPalette.components(color) { saveAccent(String(format: "#%06X", value)) }
        })
    }

    private var tabColor: Binding<Color> {
        Binding(get: { LTPalette.rgb(highlight) }, set: { color in
            if let value = LTPalette.components(color) { highlight = value }
        })
    }

    private var preview: some View {
        let color = LTPalette.color(accent)
        let ink = LTPalette.foreground(LTPalette.components(color) ?? 0xFE2C55)
        return HStack(spacing: 16) {
            Text(text("Подписаться", "Follow"))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(color, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.primary.opacity(0.1)))
            Text("12")
                .font(.caption.bold()).monospacedDigit()
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(color, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1)))
        }
        .foregroundColor(ink)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(text("Предпросмотр кнопки и счётчика", "Button and badge preview"))
    }

    private var colors: some View {
        let value = LTPalette.components(LTPalette.color(accent)) ?? 0xFE2C55
        return Section(header: LTSectionHeading(title: text("Цвет акцента", "Accent color")),
                       footer: Text(text("Цвет применяется во всём TikTok и в меню LarpTok. Красные элементы внутри готовых изображений сохраняют исходный цвет.",
                                         "Applies across TikTok and the LarpTok menu. Red details in image assets keep their original color."))) {
            ColorPicker(selection: custom, supportsOpacity: false) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(text("Цвет интерфейса TikTok", "TikTok interface color"))
                    Text(String(format: "#%06X", value)).font(.caption.monospaced()).foregroundColor(.secondary)
                }
            }
            preview
            Button(text("Сбросить", "Reset")) { saveAccent("default") }
                .foregroundColor(.primary)
                .disabled(accent == "default")
        }
    }

    var body: some View {
        Form {
            colors
            Section(header: LTSectionHeading(title: text("Плавающая панель", "Floating tab bar"))) {
                ColorPicker(text("Подсветка вкладки", "Tab highlight"), selection: tabColor, supportsOpacity: false)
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
            Section {
                Button(text("Сбросить размеры меню", "Reset menu spacing and corners")) {
                    radius = 12
                    compact = false
                }
                .foregroundColor(.primary)
            }
        }
        .navigationTitle(text("Цвет TikTok и вид меню", "TikTok color and menu layout"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: highlight) { _ in
            NotificationCenter.default.post(name: Notification.Name("LarpTokGlassStyleChanged"), object: nil)
        }
    }
}
