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
    menu.modalPresentationStyle = .pageSheet
    menu.sheetPresentationController?.prefersGrabberVisible = true
    menu.sheetPresentationController?.preferredCornerRadius = 30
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

    @FocusState private var searching: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                header
                search.padding(.horizontal, 18).padding(.bottom, 10)
                directory
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("LarpTok")
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .accentColor(showAll ? LTPalette.color(accent) : .indigo)
        .preferredColorScheme(theme == "system" ? nil : (theme == "dark" ? .dark : .light))
        .onChange(of: language) { _ in query = "" }
    }

    private var header: some View {
        HStack(spacing: 11) {
            LTMark().frame(width: 36, height: 36)
            Text("LarpTok").font(.system(.title, design: .rounded).bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(action: { presentation.wrappedValue.dismiss() }) {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.secondary)
                    .frame(width: 32, height: 32)
                    .background(Color.primary.opacity(0.07), in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(text("Закрыть", "Close")))
        }
        .padding(.leading, 18).padding(.trailing, 12).padding(.vertical, 12)
    }

    private var search: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField(text("Найти настройку", "Find a setting"), text: $query)
                .focused($searching).submitLabel(.search)
                .disableAutocorrection(true).textInputAutocapitalization(.never)
                .onSubmit { searching = false }
            if searching || !query.isEmpty {
                Button(action: { query = ""; searching = false }) {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.secondary)
                        .frame(width: 44, height: 44)
                }.accessibilityLabel(Text(text("Очистить", "Clear")))
            }
        }
        .padding(.leading, 14)
        .frame(minHeight: 46)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.accentColor.opacity(searching ? 0.6 : 0), lineWidth: 1.5))
    }

    private var directory: some View {
        let lookup = rows
        let groups = LTMenuGroup.sections(text)
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if term.isEmpty, let quick = groups.first {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12),
                                             count: typeSize >= .xxLarge ? 1 : 2), spacing: 12) {
                        ForEach(quick.routes) { route in
                            NavigationLink(destination: LTDetail(route: route, rows: lookup)) {
                                LTQuickCard(route: route, text: text)
                            }.buttonStyle(LTCardButton())
                        }
                    }
                    ForEach(Array(groups.dropFirst())) { group in
                        section(group, lookup: lookup)
                    }
                    Text(footer).font(.footnote).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                } else {
                    results(groups, lookup: lookup)
                }
            }
            .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 32)
            .frame(maxWidth: 620).frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func results(_ groups: [LTMenuGroup], lookup: [String: LTRow]) -> some View {
        let matches = groups.flatMap { group in
            group.routes.filter { route in
                group.title.localizedCaseInsensitiveContains(term) ||
                route.title.localizedCaseInsensitiveContains(term) ||
                route.keys.contains { lookup[$0]?.title.localizedCaseInsensitiveContains(term) == true }
            }
        }
        if matches.isEmpty {
            VStack(spacing: 10) {
                Image(systemName: "magnifyingglass").font(.largeTitle).foregroundColor(.secondary)
                Text(text("Ничего не найдено", "No settings found")).font(.headline)
                Button(text("Очистить поиск", "Clear search")) { query = ""; searching = false }
            }.frame(maxWidth: .infinity).padding(.top, 42)
        } else {
            ForEach(matches) { route in
                let options = route.keys.compactMap { lookup[$0] }.flatMap(\.options)
                    .filter { $0.title.localizedCaseInsensitiveContains(term) }
                VStack(spacing: 0) {
                    link(route, lookup: lookup)
                    ForEach(options) { option in
                        Divider().padding(.leading, 16)
                        LTOptionSwitch(option: option).padding(.horizontal, 16).padding(.vertical, 10)
                    }
                }.ltSurface()
            }
        }
    }

    private func section(_ group: LTMenuGroup, lookup: [String: LTRow]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(group.title).font(.system(.headline, design: .rounded))
                .padding(.leading, 4).accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(group.routes) { route in
                    if route.id != group.routes.first?.id { Divider().padding(.leading, 62) }
                    link(route, lookup: lookup)
                }
            }.ltSurface()
        }
    }

    @ViewBuilder private func link(_ route: LTMenuRoute, lookup: [String: LTRow]) -> some View {
        if route.id == "feed.budget" {
            Button {
                searching = false
                NotificationCenter.default.post(name: Notification.Name("LTLimitSettings"), object: nil)
            } label: { LTMenuLabel(route: route, text: text) }.buttonStyle(LTCardButton())
        } else {
            NavigationLink(destination: LTDetail(route: route, rows: lookup)) {
                LTMenuLabel(route: route, text: text)
            }.buttonStyle(LTCardButton())
        }
    }
}

private struct LTCardButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.65 : 1)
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
