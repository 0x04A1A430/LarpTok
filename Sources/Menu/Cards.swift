import SwiftUI

extension View {
    func ltSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
            .clipShape(shape)
    }
}

struct LTMenuLabel: View {
    let route: LTMenuRoute
    let text: LTLabels
    var shortcut = false
    @AppStorage("larptok.glass.enabled") private var glass = true
    @AppStorage("larptok.theme") private var theme = "system"
    @AppStorage("larptok.privacy.appLock") private var locked = false
    @AppStorage("larptok.feed.enabled") private var filtering = false
    @AppStorage("larptok.player.enabled") private var customRate = false
    @AppStorage("larptok.player.rate") private var rate = 1.0
    @Environment(\.dynamicTypeSize) private var size

    private var detail: String? {
        switch route.id {
        case "feed.filters": return filtering ? text("Вкл.", "On") : text("Выкл.", "Off")
        case "player.speed": return customRate ? String(format: "%g×", rate) : text("Авто", "Auto")
        case "preferences.selected_language": return text("Русский", "English")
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
        let title = Text(route.title).font(.body.weight(.medium)).foregroundColor(.primary)
        let value = detail.map { Text($0).font(.subheadline).foregroundColor(.secondary) }
        Group {
            if shortcut {
                VStack(alignment: .leading, spacing: 8) {
                    title
                    if let detail = detail {
                        let active = route.id == "feed.filters" ? filtering : customRate
                        Text(detail).font(.subheadline.weight(.semibold)).monospacedDigit()
                            .foregroundStyle(active ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    }
                }
            } else if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    title
                    value
                }
            } else {
                HStack(spacing: 8) {
                    title.layoutPriority(1)
                    Spacer(minLength: 4)
                    value.fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .frame(maxWidth: .infinity, minHeight: shortcut ? 84 : 52, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
