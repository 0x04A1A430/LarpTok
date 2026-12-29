import SwiftUI

enum LTElements {
    static func section(_ t: LTLabels) -> LTSection {
        LTSection("elements", t("Действия", "Actions"), "hand.tap", rows: [
            .options("profile", t("Долгое нажатие в профиле", "Long press in profile"), "person.crop.circle", [
                LTOption("profile.copy", t("Копировать био", "Copy bio")),
                LTOption("profile.save", t("Сохранить аватар", "Save avatar"))
            ]),
            .options("hide", t("Скрыть в ленте", "Hide in feed"), "eye.slash", [
                LTOption("hide.avatar", t("Аватар и подписку", "Avatar and follow")),
                LTOption("hide.name", t("Имя автора", "Author name")),
                LTOption("hide.caption", t("Описание", "Caption")),
                LTOption("hide.track", t("Название звука", "Sound title")),
                LTOption("hide.disc", t("Диск", "Music disc")),
                LTOption("hide.like", t("Лайки", "Likes")),
                LTOption("hide.comment", t("Комментарии", "Comments")),
                LTOption("hide.favorite", t("Избранное", "Favorites")),
                LTOption("hide.share", t("Поделиться", "Share")),
                LTOption("hide.live", t("Кнопка LIVE", "Live button")),
                LTOption("hide.search", t("Поиск", "Search")),
                LTOption("hide.tabs", t("Верхние вкладки", "Top tabs")),
                LTOption("hide.pause", t("Значок паузы", "Pause icon")),
                LTOption("hide.tako", t("Кнопка Tako", "Tako button")),
                LTOption("hide.pendant", t("Баннер в углу", "Corner banner"))
            ]),
            .options("confirm", t("Запросить подтверждение", "Ask before"), "checkmark.shield", [
                LTOption("confirm.like", t("Лайк поста", "Like post")),
                LTOption("confirm.favorite", t("В избранное", "Add to favorites")),
                LTOption("confirm.follow", t("Подписка", "Follow")),
                LTOption("confirm.commentLike", t("Лайк комментария", "Like comment")),
                LTOption("confirm.commentDislike", t("Дизлайк комментария", "Dislike comment")),
                LTOption("confirm.repost", t("Репост", "Repost")),
                LTOption("confirm.quick", t("Быстрая отправка", "Quick share")),
                LTOption("confirm.send", t("Отправка получателям", "Send to recipients")),
                LTOption("confirm.call", t("Голосовой и видеозвонок", "Voice and video calls"))
            ])
        ])
    }
}
