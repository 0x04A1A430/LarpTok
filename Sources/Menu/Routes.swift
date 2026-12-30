import SwiftUI

struct LTMenuRoute: Identifiable {
    let title: String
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
                LTMenuRoute(title: t("Фильтры ленты", "Feed filters"), keys: ["feed.filters"]),
                LTMenuRoute(title: t("Плеер", "Player"), keys: ["player.speed"])
            ]),
            Self(title: t("Оформление", "Appearance"), routes: [
                LTMenuRoute(title: t("Цвет акцента и стиль", "Accent color and style"), keys: ["palette.accent"]),
                LTMenuRoute(title: t("Тема и шрифт", "Theme and font"),
                            keys: ["preferences.theme", "preferences.font"]),
                LTMenuRoute(title: t("Верхние вкладки и свайпы", "Top tabs and swipes"), keys: ["elements.topTabs"]),
                LTMenuRoute(title: t("Liquid Glass и нижние вкладки", "Liquid Glass and bottom tabs"),
                            keys: ["glass.tabbar", "glass.items", "glass.tabs", "glass.areas"])
            ]),
            Self(title: t("Чистая лента", "Clean feed"), routes: [
                LTMenuRoute(title: t("Реклама и товары", "Ads and shopping"),
                            keys: ["feed.ads", "feed.promos", "feed.scope", "feed.statistics"]),
                LTMenuRoute(title: t("Подсказки и баннеры", "Hints and banners"),
                            keys: ["elements.clutter", "elements.suggestions"]),
                LTMenuRoute(title: t("Скрыть элементы видео", "Hide video elements"),
                            keys: ["elements.hide", "elements.actions", "elements.chrome", "elements.notices"])
            ]),
            Self(title: t("Видео и лента", "Video and feed"), routes: [
                LTMenuRoute(title: t("Загрузки и публикации", "Downloads and posts"),
                            keys: ["elements.media", "elements.menuEditor", "elements.panelEditor", "elements.publishing"]),
                LTMenuRoute(title: t("Автор и время публикации", "Author and post time"),
                            keys: ["elements.display"]),
                LTMenuRoute(title: t("Регион", "Region"), keys: ["elements.region"]),
                LTMenuRoute(title: t("Истории", "Stories"), keys: ["elements.story", "elements.storyRing", "elements.resetStorySeen"]),
                LTMenuRoute(title: t("Лимит просмотра", "Viewing limit"), keys: ["feed.budget"])
            ]),
            Self(title: t("Общение", "Social"), routes: [
                LTMenuRoute(title: t("Огоньки и серии", "Streaks"), keys: ["elements.streaks", "elements.streakHub"]),
                LTMenuRoute(title: t("Сообщения", "Messages"),
                            keys: ["elements.chat", "elements.chatLocks", "elements.receipts",
                                   "elements.voiceEditor"]),
                LTMenuRoute(title: t("Комментарии", "Comments"),
                            keys: ["elements.comments", "elements.expandLoaded", "elements.commentMedia", "elements.commentStyle", "elements.transparency"]),
                LTMenuRoute(title: t("Подтверждения", "Confirmations"), keys: ["elements.confirm"]),
                LTMenuRoute(title: t("Пост и профиль", "Post and profile"),
                            keys: ["feed.post", "feed.profile", "elements.profile", "elements.profilePreview", "elements.visitSettings"]),
            ]),
            Self(title: t("Приложение", "App"), routes: [
                LTMenuRoute(title: t("Блокировка", "App and profile locks"),
                            keys: ["preferences.appLock", "preferences.tabLocks"]),
                LTMenuRoute(title: t("Язык и данные", "Language and data"),
                            keys: ["preferences.selected_language", "preferences.show_all_settings",
                                   "preferences.history", "preferences.updates", "palette.flex"]),
                LTMenuRoute(title: t("Настройки и копии", "Settings and backups"), keys: ["preferences.backup"]),
                LTMenuRoute(title: t("Для разработчика", "Developer"), keys: ["diagnostics.report"])
            ])
        ]
    }
}
