import SwiftUI

struct LTMenuRoute: Identifiable {
    let title: String
    let icon: String
    let keys: [String]
    var id: String { keys[0] }
}

struct LTMenuGroup: Identifiable {
    let title: String
    let routes: [LTMenuRoute]
    var id: String { routes.first?.id ?? title }

    static func sections(_ t: LTLabels) -> [Self] {
        [
            Self(title: t("Быстрый доступ", "Quick access"), routes: [
                LTMenuRoute(title: t("Фильтры ленты", "Feed filters"), icon: "slider.horizontal.3", keys: ["feed.filters"]),
                LTMenuRoute(title: t("Плеер", "Player"), icon: "play.fill", keys: ["player.speed"])
            ]),
            Self(title: t("Видео и лента", "Video and feed"), routes: [
                LTMenuRoute(title: t("Загрузки и публикации", "Downloads and posts"), icon: "arrow.down.to.line",
                            keys: ["elements.media", "elements.menuEditor", "elements.panelEditor"]),
                LTMenuRoute(title: t("Интерфейс видео", "Video controls"), icon: "rectangle.on.rectangle",
                            keys: ["elements.display", "elements.hide"]),
                LTMenuRoute(title: t("Истории", "Stories"), icon: "circle.dashed", keys: ["elements.story", "elements.storyRing"]),
                LTMenuRoute(title: t("Лимит просмотра", "Viewing limit"), icon: "hourglass", keys: ["feed.budget"])
            ]),
            Self(title: t("Общение", "Social"), routes: [
                LTMenuRoute(title: t("Сообщения", "Messages"), icon: "paperplane.fill", keys: ["elements.chat"]),
                LTMenuRoute(title: t("Комментарии", "Comments"), icon: "text.bubble.fill",
                            keys: ["elements.comments", "elements.commentMedia", "elements.commentStyle", "elements.transparency"]),
                LTMenuRoute(title: t("Подтверждения", "Confirmations"), icon: "checkmark.shield.fill", keys: ["elements.confirm"]),
                LTMenuRoute(title: t("Пост и профиль", "Post and profile"), icon: "person.crop.circle",
                            keys: ["feed.post", "feed.profile", "elements.profile"]),
            ]),
            Self(title: t("Приложение", "App"), routes: [
                LTMenuRoute(title: t("Оформление", "Appearance"), icon: "paintpalette.fill",
                            keys: ["preferences.theme", "preferences.font", "palette.accent"]),
                LTMenuRoute(title: t("Liquid Glass и вкладки", "Liquid Glass and tabs"), icon: "square.stack.3d.up.fill",
                            keys: ["glass.tabbar", "glass.areas", "glass.tabs"]),
                LTMenuRoute(title: t("Блокировка", "App and profile locks"), icon: "lock.fill",
                            keys: ["preferences.appLock", "preferences.tabLocks"]),
                LTMenuRoute(title: t("Язык и данные", "Language and data"), icon: "gearshape.fill",
                            keys: ["preferences.selected_language", "preferences.show_all_settings",
                                   "preferences.updates", "diagnostics.report"])
            ])
        ]
    }
}
