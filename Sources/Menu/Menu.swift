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

    private var sections: [LTSection] {
        let modules = [
            LTGlass.section(text),
            LTFeed.section(text),
            LTElements.section(text),
            LTPlayback.section(text),
            LTPreferences.section(text, language: $language, showAll: $showAll, theme: $theme),
            LTPalette.section(text, accent: $accent),
            LTDiagnosticView.section(text)
        ]
        return LTSection.filtered(modules, query: query, showAll: showAll)
    }

    var body: some View {
        NavigationView {
            List {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundColor(.secondary)
                    TextField(text("Найти настройку", "Find a setting"), text: $query)
                    if !query.isEmpty {
                        Button(action: { query = "" }) {
                            Image(systemName: "xmark.circle.fill")
                        }.accessibilityLabel(Text(text("Очистить", "Clear")))
                    }
                }
                if sections.isEmpty {
                    Text(text("Ничего не найдено", "No settings found")).foregroundColor(.secondary)
                }
                ForEach(sections) { section in
                    Section(header: Label(section.title, systemImage: section.icon)) {
                        ForEach(section.rows) { row in row.control }
                    }
                }
            }
            .listStyle(InsetGroupedListStyle())
            .navigationTitle("LarpTok")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(text("Готово", "Done")) { presentation.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .accentColor(showAll ? LTPalette.color(accent) : .blue)
        .preferredColorScheme(theme == "system" ? nil : (theme == "dark" ? .dark : .light))
        .onChange(of: language) { _ in query = "" }
    }
}
