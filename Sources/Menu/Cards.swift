import SwiftUI

extension View {
    func ltSurface() -> some View {
        let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
        return background(Color(uiColor: .secondarySystemGroupedBackground))
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.045)))
    }
}

struct LTMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.39, green: 0.35, blue: 1),
                                             Color(red: 0.24, green: 0.18, blue: 0.78)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            Path { p in
                p.move(to: CGPoint(x: 13, y: 9))
                p.addLine(to: CGPoint(x: 10, y: 26))
                p.addLine(to: CGPoint(x: 23, y: 26))
            }.stroke(.white, style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
            Image(systemName: "play.fill").font(.system(size: 12, weight: .bold))
                .foregroundColor(Color(red: 0.45, green: 1, blue: 0.88)).offset(x: 5, y: -4)
        }.accessibilityHidden(true)
    }
}

struct LTQuickCard: View {
    let route: LTMenuRoute
    let text: LTLabels
    @AppStorage("larptok.feed.enabled") private var filtering = false
    @AppStorage("larptok.player.enabled") private var customRate = false
    @AppStorage("larptok.player.rate") private var rate = 1.0

    private var feed: Bool { route.id == "feed.filters" }
    private var status: String {
        if feed { return filtering ? text("Включены", "Enabled") : text("Выключены", "Disabled") }
        return customRate ? String(format: "%g×", rate) : text("Авто", "Auto")
    }

    var body: some View {
        let start = feed ? Color(red: 0.31, green: 0.25, blue: 0.81) : Color(red: 0.02, green: 0.39, blue: 0.43)
        let end = feed ? Color(red: 0.46, green: 0.32, blue: 0.9) : Color(red: 0.02, green: 0.51, blue: 0.52)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: route.icon).font(.system(size: 17, weight: .semibold))
                    .frame(width: 34, height: 34).background(Color.white.opacity(0.18), in: Circle())
                Spacer()
                Image(systemName: "arrow.up.right").font(.footnote.bold()).opacity(0.85)
            }.accessibilityHidden(true).padding(.bottom, 11)
            Text(route.title).font(.system(.headline, design: .rounded)).fixedSize(horizontal: false, vertical: true)
            Text(status).font(.subheadline.weight(.medium)).opacity(0.92)
        }
        .multilineTextAlignment(.leading).foregroundColor(.white).padding(15)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
        .background(
            ZStack(alignment: .trailing) {
                LinearGradient(colors: [start, end], startPoint: .bottomLeading, endPoint: .topTrailing)
                if feed {
                    ForEach(0..<6, id: \.self) { i in
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(Color.white.opacity(0.13), lineWidth: 1.5)
                            .frame(width: 66, height: 65).rotationEffect(.degrees(-27))
                            .offset(x: 16, y: CGFloat(i * 8) - 31)
                    }
                } else {
                    HStack(spacing: 4) {
                        ForEach(0..<11, id: \.self) { i in
                            Capsule().fill(Color.white.opacity(0.16))
                                .frame(width: 4, height: CGFloat([9, 20, 33, 18, 42, 67, 48, 24, 45, 28, 12][i]))
                        }
                    }.rotationEffect(.degrees(-18)).offset(x: 15, y: 4)
                }
            }.accessibilityHidden(true)
        )
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct LTMenuLabel: View {
    let route: LTMenuRoute
    let text: LTLabels
    @AppStorage("larptok.theme") private var theme = "system"
    @AppStorage("larptok.privacy.appLock") private var locked = false

    private var tint: Color {
        switch route.id {
        case "elements.story", "preferences.theme": return .pink
        case "elements.media", "elements.confirm", "feed.filters": return .indigo
        case "elements.display", "elements.comments", "player.speed": return .teal
        case "feed.budget", "feed.post": return .orange
        case "glass.tabbar", "elements.chat": return .blue
        case "preferences.appLock": return .purple
        default: return .secondary
        }
    }

    private var detail: String? {
        switch route.id {
        case "preferences.selected_language": return text("Русский", "English")
        case "preferences.theme":
            if theme == "light" { return text("Светлая", "Light") }
            if theme == "dark" { return text("Тёмная", "Dark") }
            return text("Системная", "System")
        case "preferences.appLock": return locked ? text("Вкл.", "On") : nil
        default: return nil
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: route.icon)
                .font(.system(size: 16, weight: .semibold)).foregroundColor(tint)
                .frame(width: 35, height: 35)
                .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            Text(route.title).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
            Spacer(minLength: 0)
            if let detail = detail {
                Text(detail).font(.subheadline).foregroundColor(.secondary).lineLimit(1)
            }
            Image(systemName: "chevron.right").font(.caption.weight(.bold))
                .foregroundColor(Color(uiColor: .tertiaryLabel)).accessibilityHidden(true)
        }
        .foregroundColor(.primary).padding(.horizontal, 15).padding(.vertical, 11)
        .contentShape(Rectangle())
    }
}
