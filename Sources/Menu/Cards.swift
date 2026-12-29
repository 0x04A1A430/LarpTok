import SwiftUI

extension View {
    func ltSurface() -> some View {
        background(Color(uiColor: .secondarySystemGroupedBackground),
                   in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct LTMenuLabel: View {
    let route: LTMenuRoute
    let text: LTLabels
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
        default: return nil
        }
    }

    var body: some View {
        let title = Text(route.title).font(.body.weight(.medium)).foregroundColor(.primary)
        let value = detail.map { Text($0).font(.subheadline).foregroundColor(.secondary) }
        Group {
            if size.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    title
                    value
                }
            } else {
                HStack(spacing: 8) {
                    title
                    Spacer(minLength: 0)
                    value
                }
            }
        }
        .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 16).padding(.vertical, 13)
        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        .contentShape(Rectangle())
    }
}
