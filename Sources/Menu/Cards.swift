import SwiftUI

private struct LTCard: ViewModifier {
    @AppStorage("larptok.menu.radius") private var radius = 12.0

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: CGFloat(min(24, max(0, radius))), style: .continuous)
        return content.background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
            .clipShape(shape)
    }
}

extension View {
    func ltSurface() -> some View { modifier(LTCard()) }
}

struct LTSectionHeading: View {
    let title: String

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundColor(.secondary)
            .textCase(nil)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

struct LTMenuLabel: View {
    let route: LTMenuRoute
    let text: LTLabels
    @AppStorage("larptok.menu.compact") private var compact = false
    var shortcut = false
    var match = ""
    @AppStorage("larptok.glass.enabled") private var glass = true
    @AppStorage("larptok.accent") private var accent = "default"
    @AppStorage("larptok.chat.streakAuto") private var streakAuto = false
    @AppStorage("larptok.theme") private var theme = "system"
    @AppStorage("larptok.privacy.appLock") private var locked = false
    @AppStorage("larptok.feed.enabled") private var filtering = false
    @AppStorage("larptok.feed.ads") private var blockAds = true
    @AppStorage("larptok.player.enabled") private var customRate = false
    @AppStorage("larptok.player.rate") private var rate = 1.0
    @Environment(\.dynamicTypeSize) private var size

    private var highlighted: Bool {
        switch route.id {
        case "feed.filters": return filtering
        case "feed.ads": return blockAds
        case "player.speed": return customRate
        case "glass.tabbar": return glass
        case "preferences.appLock": return locked
        default: return false
        }
    }

    private var detail: String? {
        switch route.id {
        case "feed.ads": return blockAds ? text("Фильтр вкл.", "Filter on") : (shortcut ? text("Выкл.", "Off") : nil)
        case "feed.filters": return filtering ? text("Вкл.", "On") : text("Выкл.", "Off")
        case "player.speed": return customRate ? String(format: "%g×", rate) : text("Авто", "Auto")
        case "preferences.selected_language": return text("Русский", "English")
        case "elements.streaks": return streakAuto ? text("Авто", "Auto") : nil
        case "palette.accent": return accent.hasPrefix("#") ? accent : text("Палитра", "Palette")
        case "preferences.theme":
            if theme == "light" { return text("Светлая", "Light") }
            if theme == "dark" { return text("Тёмная", "Dark") }
            return text("Системная", "System")
        case "preferences.appLock": return locked ? text("Вкл.", "On") : text("Выкл.", "Off")
        case "glass.tabbar": return glass ? text("Вкл.", "On") : text("Выкл.", "Off")
        default: return nil
        }
    }

    var body: some View {
        let title = Text(ltLabel: route.title, match: match).font(.body.weight(shortcut ? .semibold : .regular)).foregroundColor(.primary)
        let value = detail.map { Text($0).font(.subheadline).foregroundColor(.secondary) }
        Group {
            if shortcut {
                VStack(alignment: .leading, spacing: 7) {
                    title
                    Text(detail ?? text("Открыть", "Open"))
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(highlighted ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .background {
                            if highlighted { Capsule().fill(.tint).opacity(0.10) }
                            else { Capsule().fill(Color.primary.opacity(0.055)) }
                        }
                }
            } else if size >= .xxLarge {
                VStack(alignment: .leading, spacing: 4) {
                    title
                    value
                }
            } else {
                HStack(spacing: 8) {
                    title.layoutPriority(1)
                    Spacer(minLength: 4)
                    if route.id == "palette.accent" {
                        Circle().fill(LTPalette.color(accent)).frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.15)))
                            .accessibilityHidden(true)
                    }
                    value.fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16).padding(.vertical, compact ? 8 : 14)
        .frame(maxWidth: .infinity, minHeight: shortcut ? (compact ? 72 : 84) : (compact ? 44 : 52), alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
