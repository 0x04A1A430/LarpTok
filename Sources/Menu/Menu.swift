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
    menu.sheetPresentationController?.preferredCornerRadius = 22
    presenter.present(menu, animated: true) {
        if menu.viewIfLoaded?.window != nil {
            NotificationCenter.default.post(name: Notification.Name("LTMenuShown"), object: nil)
        }
    }
}

private final class LarpTokMenuHost: UIHostingController<LarpTokMenu> {
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        if isBeingDismissed || presentingViewController == nil {
            LTSettingsVault.shared.save()
            NotificationCenter.default.post(name: Notification.Name("LTStreakHubClosed"), object: nil)
        }
    }
}

private struct LTMenuBar: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16, *) {
            content
                .toolbarBackground(Color(uiColor: .systemGroupedBackground), for: .navigationBar)
                .toolbarBackground(.visible, for: .navigationBar)
                .toolbarColorScheme(scheme, for: .navigationBar)
        } else {
            content
        }
    }
}

private struct LarpTokMenu: View {
    @Environment(\.presentationMode) private var presentation
    @State private var query = ""
    @AppStorage("larptok.menu.shortcuts") private var shortcuts = "feed.filters,player.speed"
    @AppStorage("larptok.selected_language") private var language = "ru"
    @AppStorage("larptok.show_all_settings") private var showAll = false
    @AppStorage("larptok.accent") private var accent = "default"
    @AppStorage("larptok.menu.compact") private var compact = false
    @AppStorage("larptok.theme") private var theme = "system"

    private var text: LTLabels { LTLabels(russian: language == "ru") }

    private var rows: [String: LTRow] {
        let modules = [
            LTGlass.section(text),
            LTFeed.section(text),
            LTElements.section(text),
            LTPlayback.section(text),
            LTPreferences.section(text, language: $language, showAll: $showAll, theme: $theme),
            LTPalette.section(text, accent: $accent, showAll: showAll),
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
    @ScaledMetric(relativeTo: .body) private var shortcutWidth: CGFloat = 162

    private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                header
                search.padding(.horizontal, 16).padding(.bottom, 4)
                GeometryReader { bounds in
                    directory(width: bounds.size.width)
                }
            }
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("LarpTok")
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .listStyle(.insetGrouped)
        .textCase(nil)
        .font(.body)
        .environment(\.defaultMinListRowHeight, compact ? 44 : 52)
        .tint(Color(uiColor: LTPalette.menuTint(UIColor(LTPalette.color(accent)))))
        .preferredColorScheme(theme == "system" ? nil : (theme == "dark" ? .dark : .light))
        .onChange(of: language) { _ in query = "" }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("LarpTok").font(.title.weight(.bold)).tracking(-0.5).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(text("Готово", "Done")) { presentation.wrappedValue.dismiss() }
                .font(.body.weight(.semibold)).frame(minHeight: 44).contentShape(Rectangle())
        }
        .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 12)
    }

    private var search: some View {
        HStack(spacing: 8) {
            TextField(text("Найти настройку", "Find a setting"), text: $query)
                .focused($searching).submitLabel(.search)
                .disableAutocorrection(true).textInputAutocapitalization(.never)
                .onSubmit { searching = false }
                .padding(.horizontal, 14).frame(minHeight: 44)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
                .overlay {
                    if searching {
                        RoundedRectangle(cornerRadius: 10).strokeBorder(.tint, lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                }
                .accessibilityLabel(text("Поиск по настройкам", "Search settings"))
            if searching || !query.isEmpty {
                Button(text("Отмена", "Cancel")) { query = ""; searching = false }
                    .font(.subheadline.weight(.medium)).frame(minHeight: 44).layoutPriority(1)
            }
        }
    }

    private func selectedRoutes(_ groups: [LTMenuGroup]) -> [LTMenuRoute] {
        let routes = groups.flatMap(\.routes)
        let selected = shortcuts.split(separator: ",").compactMap { key in
            routes.first { $0.id == String(key) }
        }
        guard selected.count == 2, selected[0].id != selected[1].id else {
            return groups.first?.routes ?? []
        }
        return selected
    }

    private func choose(_ route: LTMenuRoute, slot: Int, in selected: [LTMenuRoute]) {
        var ids = selected.map(\.id)
        if let old = ids.firstIndex(of: route.id) {
            ids.swapAt(old, slot)
        } else {
            ids[slot] = route.id
        }
        shortcuts = ids.joined(separator: ",")
    }

    private func quickAccess(_ groups: [LTMenuGroup], selected: [LTMenuRoute],
                             lookup: [String: LTRow], width: CGFloat) -> some View {
        let wide = width - 32 >= shortcutWidth * 2 + 10
        return VStack(spacing: 4) {
            HStack {
                LTSectionHeading(title: text("Быстрый доступ", "Quick access"))
                Spacer()
                Menu {
                    ForEach(selected.indices, id: \.self) { slot in
                        Menu(String(slot + 1) + " · " + selected[slot].title) {
                            ForEach(groups) { group in
                                Section(header: Text(group.title)) {
                                    ForEach(group.routes) { route in
                                        Button(route.title) { choose(route, slot: slot, in: selected) }
                                            .disabled(route.id == selected[slot].id)
                                    }
                                }
                            }
                        }
                    }
                    Button(text("Поменять местами", "Swap shortcuts")) {
                        shortcuts = selected.reversed().map(\.id).joined(separator: ",")
                    }
                    Button(text("Вернуть стандартные", "Restore defaults")) {
                        shortcuts = "feed.filters,player.speed"
                    }
                } label: {
                    Text(text("Изменить", "Edit")).font(.subheadline.weight(.semibold))
                        .frame(minHeight: 44)
                }
            }.padding(.horizontal, 4)
            if wide {
                HStack(spacing: 10) {
                    ForEach(selected) { route in
                        link(route, lookup: lookup, shortcut: true).ltSurface()
                    }
                }
            } else {
                ForEach(selected) { route in
                    link(route, lookup: lookup).ltSurface()
                }
            }
        }
    }

    private func directory(width: CGFloat) -> some View {
        let lookup = rows
        let groups = LTMenuGroup.sections(text)
        let selected = selectedRoutes(groups)
        let pinned = Set(selected.map(\.id))
        let sections = groups.dropFirst().compactMap { group -> LTMenuGroup? in
            // The original shortcuts have no second entry in the route table.
            let extras = group.id == "elements.media" ? groups.first?.routes ?? [] : []
            let routes = (extras + group.routes).filter { !pinned.contains($0.id) }
            return routes.isEmpty ? nil : LTMenuGroup(title: group.title, routes: routes)
        }
        return ScrollView {
            VStack(alignment: .leading, spacing: compact ? 12 : 20) {
                if term.isEmpty {
                    quickAccess(groups, selected: selected, lookup: lookup, width: width)
                    ForEach(sections) { group in
                        section(group, lookup: lookup)
                    }
                    Text(footer).font(.footnote).foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                } else {
                    results(groups, lookup: lookup)
                }
            }
            .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 32)
        }
        .id(term)
    }

    private func matchesOption(_ option: LTOption) -> Bool {
        option.title.localizedCaseInsensitiveContains(term) ||
        option.note?.localizedCaseInsensitiveContains(term) == true
    }

    @ViewBuilder private func results(_ groups: [LTMenuGroup], lookup: [String: LTRow]) -> some View {
        let matches = groups.compactMap { group -> LTMenuGroup? in
            let routes = group.routes.filter { route in
                group.title.localizedCaseInsensitiveContains(term) ||
                route.title.localizedCaseInsensitiveContains(term) ||
                route.keys.contains { key in
                    guard let row = lookup[key] else { return false }
                    return row.title.localizedCaseInsensitiveContains(term) ||
                        row.options.contains(where: matchesOption)
                }
            }
            return routes.isEmpty ? nil : LTMenuGroup(title: group.title, routes: routes)
        }
        if matches.isEmpty {
            VStack(spacing: 8) {
                Text(text("Ничего не найдено", "No settings found")).font(.headline)
                Text(text("Попробуйте другое название или часть слова.", "Try another name or part of a word."))
                    .font(.subheadline).foregroundColor(.secondary).multilineTextAlignment(.center)
                Button(text("Очистить поиск", "Clear search")) { query = ""; searching = false }
                    .font(.body.weight(.semibold)).frame(minHeight: 44)
            }.padding(20).frame(maxWidth: .infinity).ltSurface()
        } else {
            ForEach(matches) { group in
                section(group, lookup: lookup)
            }
        }
    }

    private func section(_ group: LTMenuGroup, lookup: [String: LTRow]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            LTSectionHeading(title: group.title).padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(group.routes) { route in
                    if route.id != group.routes.first?.id { Divider().opacity(0.55).padding(.horizontal, 16) }
                    link(route, lookup: lookup)
                    if !term.isEmpty {
                        ForEach(route.keys, id: \.self) { key in
                            if let row = lookup[key] {
                                matchedSwitches(row, routeTitle: route.title)
                            }
                        }
                    }
                }
            }.ltSurface()
        }
    }

    @ViewBuilder private func matchedSwitches(_ row: LTRow, routeTitle: String) -> some View {
        let options = row.options.filter(matchesOption)
        if !options.isEmpty {
            if let heading = row.heading, heading != routeTitle {
                LTSectionHeading(title: heading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Color.primary.opacity(0.035))
            }
            ForEach(options) { option in
                Divider().opacity(0.55).padding(.horizontal, 16)
                LTOptionSwitch(option: option, match: term)
                    .padding(.horizontal, 16).padding(.vertical, 6)
                    .frame(minHeight: 52)
            }
        }
    }

    @ViewBuilder private func link(_ route: LTMenuRoute, lookup: [String: LTRow], shortcut: Bool = false) -> some View {
        if route.id == "diagnostics.report" {
            NavigationLink(destination: LTDiagnosticView(text: text, options: lookup.values.flatMap(\.options).map(\.id)).modifier(LTMenuBar())) {
                LTMenuLabel(route: route, text: text, shortcut: shortcut, match: term)
            }.buttonStyle(LTMenuButton())
        } else if route.id == "palette.accent" {
            NavigationLink(destination: LTPaletteEditor(text: text, accent: $accent).modifier(LTMenuBar())) {
                LTMenuLabel(route: route, text: text, shortcut: shortcut, match: term)
            }.buttonStyle(LTMenuButton())
        } else if route.id == "feed.budget" {
            Button {
                searching = false
                NotificationCenter.default.post(name: Notification.Name("LTLimitSettings"), object: nil)
            } label: { LTMenuLabel(route: route, text: text, match: term) }.buttonStyle(LTMenuButton())
        } else {
            NavigationLink(destination: LTDetail(route: route, rows: lookup, text: text).modifier(LTMenuBar())) {
                LTMenuLabel(route: route, text: text, shortcut: shortcut, match: term)
            }.buttonStyle(LTMenuButton())
        }
    }
}

private struct LTMenuButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.background(Color.primary.opacity(configuration.isPressed ? 0.065 : 0))
    }
}

private struct LTDetail: View {
    let route: LTMenuRoute
    let rows: [String: LTRow]
    let text: LTLabels

    @State private var previous: [String: Bool] = [:]

    private var visibilityOptions: [LTOption] {
        let keys = route.id == "elements.clutter"
            ? ["elements.clutter", "elements.suggestions"]
            : ["elements.hide", "elements.actions", "elements.chrome"]
        return keys.compactMap { rows[$0] }.flatMap(\.options)
    }

    private func setVisibility(_ values: [String: Bool]) {
        let prefs = UserDefaults.standard
        var changed: [String] = []
        for (id, value) in values where prefs.bool(forKey: "larptok." + id) != value {
            prefs.set(value, forKey: "larptok." + id)
            changed.append(id)
        }
        for id in changed {
            NotificationCenter.default.post(name: Notification.Name("LTOptionChanged"), object: id)
        }
    }

    private func changeVisibility(_ hidden: Bool) {
        let prefs = UserDefaults.standard
        var changes: [String: Bool] = [:]
        for option in visibilityOptions where prefs.bool(forKey: "larptok." + option.id) != hidden {
            changes[option.id] = hidden
        }
        guard !changes.isEmpty else { return }
        previous = changes.mapValues { !$0 }
        setVisibility(changes)
    }

    @ViewBuilder private var content: some View {
        if route.id == "player.speed" || route.id == "feed.filters" {
            rows[route.id]?.control
        } else {
            Form {
                if route.id == "elements.clutter" || route.id == "elements.hide" {
                    Section {
                        Button(route.id == "elements.clutter"
                               ? text("Скрыть подсказки и предложения", "Hide hints and suggestions")
                               : text("Скрыть описание, кнопки и навигацию", "Hide captions, buttons and navigation")) {
                            changeVisibility(true)
                        }
                        Button(text("Вернуть как в TikTok", "Restore TikTok defaults")) { changeVisibility(false) }
                        if !previous.isEmpty {
                            Button(text("Отменить последнее групповое изменение", "Undo last group change")) {
                                setVisibility(previous)
                                previous = [:]
                            }.foregroundColor(.primary)
                        }
                    }
                }
                ForEach(route.keys, id: \.self) { key in
                    if let row = rows[key] {
                        if key == "glass.items" {
                            LTTabItems(options: row.options, text: text)
                        } else if let heading = row.heading {
                            Section(header: LTSectionHeading(title: heading)) {
                                ForEach(row.options) { option in
                                    LTOptionSwitch(option: option)
                                }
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
            .textCase(nil)
            .navigationBarHidden(false)
            .onAppear {
                NotificationCenter.default.post(name: Notification.Name("LTPrepareRoute"), object: route.keys)
            }
            .navigationTitle(route.title)
            .navigationBarTitleDisplayMode(.inline)
    }
}
