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
            Self(title: t("Общение", "Social"), routes: [
                LTMenuRoute(title: t("Истории", "Stories"), icon: "circle.dashed", keys: ["elements.story", "elements.storyRing"]),
                LTMenuRoute(title: t("Сообщения", "Messages"), icon: "paperplane", keys: ["elements.chat"]),
                LTMenuRoute(title: t("Подтверждения", "Confirmations"), icon: "checkmark.shield", keys: ["elements.confirm"])
            ]),
            Self(title: t("Контент", "Content"), routes: [
                LTMenuRoute(title: t("Фильтры ленты", "Feed filters"), icon: "rectangle.stack", keys: ["feed.filters"]),
                LTMenuRoute(title: t("Комментарии", "Comments"), icon: "text.bubble", keys: ["elements.comments", "elements.transparency"]),
                LTMenuRoute(title: t("Воспроизведение", "Playback"), icon: "play.rectangle", keys: ["player.speed"]),
                LTMenuRoute(title: t("Загрузки", "Downloads"), icon: "arrow.down.circle",
                            keys: ["elements.media", "elements.menuEditor", "elements.panelEditor"])
            ]),
            Self(title: t("Интерфейс и приложение", "Interface and app"), routes: [
                LTMenuRoute(title: t("Оформление", "Appearance"), icon: "paintbrush",
                            keys: ["preferences.theme", "preferences.font", "palette.accent", "glass.tabbar", "glass.areas", "glass.tabs"]),
                LTMenuRoute(title: t("Элементы на видео", "Video controls"), icon: "square.on.square",
                            keys: ["elements.display", "elements.hide"]),
                LTMenuRoute(title: t("Публикации и ссылки", "Posts and links"), icon: "link",
                            keys: ["feed.post", "feed.profile", "elements.profile"]),
                LTMenuRoute(title: t("Язык и данные", "Language and data"), icon: "gearshape",
                            keys: ["preferences.selected_language", "preferences.appLock", "preferences.tabLocks",
                                   "feed.budget", "preferences.show_all_settings",
                                   "preferences.updates", "diagnostics.report"])
            ])
        ]
    }
}
