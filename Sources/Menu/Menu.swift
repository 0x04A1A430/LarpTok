import SwiftUI
import UIKit

@MainActor
@_cdecl("LTPresentMenu")
public func presentLarpTokMenu(_ window: UIWindow) {
    guard window.isKeyWindow, var presenter = window.rootViewController else { return }
    while let next = presenter.presentedViewController {
        if presenter is LarpTokMenuHost { return }
        presenter = next
    }
    guard !(presenter is LarpTokMenuHost), !(presenter is UIAlertController),
          !presenter.isBeingDismissed, !presenter.isBeingPresented else { return }
    let menu = LarpTokMenuHost(rootView: LarpTokMenu())
    menu.modalPresentationStyle = .overFullScreen
    presenter.present(menu, animated: true)
}

private final class LarpTokMenuHost: UIHostingController<LarpTokMenu> {}

private struct LarpTokMenu: View {
    @Environment(\.presentationMode) private var presentation
    @State private var query = ""
    @AppStorage("larptok.selected_language") private var language = "ru"
    @AppStorage("larptok.show_all_settings") private var showAll = false
    @AppStorage("larptok.accent") private var accent = "blue"
    @AppStorage("larptok.theme") private var theme = "system"

    private var text: LTLabels { LTLabels(russian: language == "ru") }

    private var rows: [String: LTRow] {
        let modules = [
            LTGlass.section(text),
            LTFeed.section(text),
            LTElements.section(text),
            LTPlayback.section(text),
            LTPreferences.section(text, language: $language, showAll: $showAll, theme: $theme),
            LTPalette.section(text, accent: $accent),
            LTDiagnosticView.section(text)
        ]
        var result: [String: LTRow] = [:]
        for module in modules where showAll || !module.experimental {
            for row in module.rows { result[module.id + "." + row.id] = row }
        }
        return result
    }

    private var footer: String {
        #if LT_CI
        return "LarpTok 0.1.0  ·  " + text("Сборка ", "Build ") + ltRunNumber
        #else
        return "LarpTok 0.1.0"
        #endif
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                header
                directory
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("LarpTok")
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .accentColor(showAll ? LTPalette.color(accent) : .blue)
        .preferredColorScheme(theme == "system" ? nil : (theme == "dark" ? .dark : .light))
        .onChange(of: language) { _ in query = "" }
    }

    private var header: some View {
        ZStack {
            Text("LarpTok").font(.headline)
            HStack {
                Button(action: { presentation.wrappedValue.dismiss() }) {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 21, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(Color(uiColor: .systemBackground))
                            .shadow(color: .black.opacity(0.08), radius: 12, y: 3))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(text("Назад", "Back")))
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 64)
        .background(Color(uiColor: .systemBackground).ignoresSafeArea(edges: .top))
    }

    private var search: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField(text("Найти настройку", "Find a setting"), text: $query)
                .submitLabel(.search)
                .disableAutocorrection(true)
            if !query.isEmpty {
                Button(action: { query = "" }) {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                }.accessibilityLabel(Text(text("Очистить", "Clear")))
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 13))
    }

    private var directory: some View {
        let lookup = rows
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let groups = LTMenuGroup.sections(text).compactMap { group -> LTMenuGroup? in
            let matches = group.routes.filter { route in
                term.isEmpty || group.title.localizedCaseInsensitiveContains(term)
                    || route.title.localizedCaseInsensitiveContains(term)
                    || route.keys.contains { lookup[$0]?.title.localizedCaseInsensitiveContains(term) == true }
            }
            return matches.isEmpty ? nil : LTMenuGroup(title: group.title, routes: matches)
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                search
                if groups.isEmpty {
                    Text(text("Ничего не найдено", "No settings found")).foregroundColor(.secondary)
                }
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: 9) {
                        Text(group.title)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.secondary)
                            .padding(.leading, 4)
                            .accessibilityAddTraits(.isHeader)
                        VStack(spacing: 0) {
                            ForEach(group.routes) { route in
                                NavigationLink(destination: LTDetail(route: route, rows: lookup)) {
                                    LTMenuLabel(route: route, language: language)
                                }
                                .buttonStyle(LTCardButton())
                            }
                        }
                        .background(Color(uiColor: .secondarySystemGroupedBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                }
                Text(footer)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 30)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct LTMenuLabel: View {
    let route: LTMenuRoute
    let language: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: route.icon)
                .font(.system(size: 20, weight: .regular))
                .frame(width: 26)
                .accessibilityHidden(true)
            Text(route.title).font(.body).multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if route.id == "preferences.selected_language" {
                Text(language == "ru" ? "Русский" : "English")
                    .font(.callout).foregroundColor(.secondary)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(Color(uiColor: .tertiaryLabel))
                .accessibilityHidden(true)
        }
        .foregroundColor(.primary)
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .frame(minHeight: 52)
        .contentShape(Rectangle())
    }
}

private struct LTCardButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(configuration.isPressed ? Color.primary.opacity(0.06) : Color.clear)
    }
}

private struct LTDetail: View {
    let route: LTMenuRoute
    let rows: [String: LTRow]

    @ViewBuilder private var content: some View {
        if route.id == "player.speed" || route.id == "feed.filters" {
            rows[route.id]?.control
        } else {
            Form {
                ForEach(route.keys, id: \.self) { key in
                    if let row = rows[key] {
                        if let heading = row.heading {
                            Section(header: Text(heading)) {
                                ForEach(row.options) { option in LTOptionSwitch(option: option) }
                            }
                        } else {
                            row.control
                        }
                    }
                }
            }
        }
    }

    var body: some View {
        content
            .navigationBarHidden(false)
            .navigationTitle(route.title)
            .navigationBarTitleDisplayMode(.inline)
    }
}
