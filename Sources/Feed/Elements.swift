import SwiftUI

enum LTElements {
    private static func voiceFileHint(_ t: LTLabels) -> String {
        t("Нажмите «Аудио» или коснитесь поля двумя пальцами. Если поле принимает M4A, доступна вставка. Иначе сохраните файл или поделитесь им через iOS.",
          "Tap Audio or tap the field with two fingers. Insert M4A into compatible fields, or save and share the file via iOS.")
    }

    static func section(_ t: LTLabels) -> LTSection {
        LTSection("elements", t("Действия", "Actions"), rows: [
            LTRow("menuEditor", t("Настроить меню загрузок", "Customize download menu")) {
                Button(t("Настроить меню загрузок", "Customize download menu")) {
                    NotificationCenter.default.post(name: Notification.Name("LTMenuEditor"), object: nil)
                }
            },
            LTRow("panelEditor", t("Настроить панель «Поделиться»", "Customize share panel")) {
                Button(t("Настроить панель «Поделиться»", "Customize share panel")) {
                    NotificationCenter.default.post(name: Notification.Name("LTMenuEditor"), object: "panel")
                }
            },
            .options("publishing", t("Публикации и ссылки", "Publishing and links"), [
                LTOption("media.embedLinks", t("Встраивать плеер при копировании", "Embed player when copying"),
                         note: t("Плеер отображается там, где поддерживается HTML. В остальных приложениях вставится ссылка.",
                                 "The player requires HTML support. Other apps can paste the link.")),
                LTOption("media.clipboard", t("Сокращать ссылки из буфера обмена", "Shorten clipboard links"),
                         note: t("Ссылки TikTok из буфера отправляются сервису сокращения без параметров запроса. Выключите, чтобы не отправлять.",
                                 "TikTok links from the clipboard are sent to the shortening service without query parameters. Turn off to stop sending.")),
                LTOption("media.externalBrowser", t("Открывать веб-ссылки вне TikTok", "Open web links outside TikTok")),
                LTOption("media.panel", t("Действия LarpTok в «Поделиться»", "LarpTok actions in share panel")),
                LTOption("media.hdPublish", t("Запрашивать HD для публикаций и историй", "Request HD for posts and stories")),
                LTOption("media.repostText", t("Текст к репосту", "Add text to reposts")),
                LTOption("media.draftSource", t("Экспорт моих черновиков", "Export my drafts"),
                         note: t("Готовая копия, если она есть, либо сборка исходных клипов без эффектов и добавленной музыки.",
                                 "Use a rendered copy when available or combine the source clips without effects or added music."))
            ]),
            .options("media", t("Загрузки", "Downloads"), [
                LTOption("display.post", t("Кнопка загрузки в ленте и историях", "Feed and story download button")),
                LTOption("media.original", t("Без водяного знака, если доступно", "Prefer watermark-free downloads"),
                         note: t("Для обычной загрузки видео и фото. При отсутствии оригинала сохраняется доступная версия.",
                                 "For standard video and photo downloads. Falls back to the available version.")),
                LTOption("media.share", t("Открывать «Поделиться» после загрузки", "Share after download")),
                LTOption("media.author", t("Автор и подпись в имени файла в «Фото»", "Author and caption in Photos filenames"))
            ]),
            .options("display", t("Оформление ленты", "Feed display"), [
                LTOption("display.eye", t("Кнопка «Скрыть интерфейс»", "Hide interface button")),
                LTOption("display.pullCamera", t("Открывать камеру свайпом", "Pull to open camera")),
                LTOption("display.photoPosition", t("Запоминать фото в карусели", "Remember photo position")),
                LTOption("display.following", t("Открывать «Подписки» при запуске", "Start in Following")),
                LTOption("display.likes", t("Лайки на миниатюрах", "Likes on thumbnails")),
                LTOption("display.handle", t("Показывать @имя", "Show @username")),
                LTOption("display.region", t("Флаг региона публикации рядом с именем", "Upload region flag next to username")),
                LTOption("display.spinDisc", t("Вращение музыкального диска", "Spin the music disc")),
                LTOption("display.timestamp", t("Время публикации рядом с именем", "Post time next to the name"))
            ]),
            LTRow("voiceEditor", t("Редактор голоса", "Voice editor")) {
                Button(t("Редактор голоса", "Voice editor")) {
                    NotificationCenter.default.post(name: Notification.Name("LTVoiceEditor"), object: nil)
                }
            },
            LTRow("receipts", t("Отметки о прочтении", "Read receipts")) {
                Button(t("Отметки о прочтении", "Read receipts")) {
                    NotificationCenter.default.post(name: Notification.Name("LTReadSettings"), object: nil)
                }
            },
            .options("streaks", t("Огоньки", "Streaks"), [
                LTOption("chat.showStreak", t("Показывать серии с друзьями", "Show streaks with friends")),
                LTOption("chat.pet", t("Скрыть питомца серии", "Hide streak pet")),
                LTOption("chat.streakAuto", t("Автопродление огонька", "Auto-renew streaks"),
                         note: t("В разделе «Мои серии» выберите личный чат и задайте текст. Отправка только в открытом чате в период напоминания. Одна попытка за 24 часа на чат.",
                                 "Choose a direct chat and message in My streaks. Sends only in the open chat during its reminder window. One attempt per chat every 24 hours.")),
                LTOption("chat.streakReminder", t("Напоминать об истекающей серии в чате", "Remind me when a streak is ending"),
                         note: t("Из открытых за этот запуск чатов. При возврате — без имён.",
                                 "From chats opened this session. No names on return.")),
                LTOption("chat.streak", t("Статистика по нажатию на огонёк", "Streak details on tap"))
            ]),
            LTRow("streakHub", t("Мои серии", "My streaks")) {
                Button(t("Мои серии", "My streaks")) {
                    NotificationCenter.default.post(name: Notification.Name("LTStreakHub"), object: nil)
                }
            },
            LTRow("chatLocks", t("Защита чатов", "Chat locks")) {
                Button(t("Защита чатов", "Chat locks")) {
                    NotificationCenter.default.post(name: Notification.Name("LTChangeChatLocks"), object: nil)
                }
            },
            .options("chat", t("Чаты", "Chats"), [
                LTOption("chat.pin", t("Закрепление личных чатов", "Pin direct chats")),
                LTOption("chat.noTyping", t("Не показывать, что я печатаю", "Hide my typing indicator")),
                LTOption("chat.recalled", t("Отмечать отозванные сообщения", "Mark recalled messages")),
                LTOption("chat.folders", t("Папки во входящих", "Inbox folders")),
                LTOption("chat.saveMedia", t("Сохранить медиа в просмотре чата", "Save media in chat viewer"),
                         note: t("Вторая кнопка снизу, когда доступна штатная загрузка.", "Bottom shortcut when native download is available.")),
                LTOption("chat.voice", t("Кнопка голосовых сообщений", "Voice message button")),
                LTOption("chat.voiceFile", t("Редактор голоса в чате", "Voice editor in chat"),
                         note: voiceFileHint(t)),
                LTOption("chat.readAll", t("Кнопка «Прочитать всё» во входящих", "Mark all as read button in inbox")),
                LTOption("chat.smallEmoji", t("Маленькие эмодзи", "Small emoji"),
                         note: t("Размер у получателя зависит от его версии приложения.", "The recipient’s app controls how emoji appear.")),
                LTOption("chat.calls", t("Скрыть кнопки звонков", "Hide call buttons")),
                LTOption("chat.report", t("Скрыть флажок в шапке личного чата", "Hide flag in direct chat header")),
                LTOption("chat.star", t("Скрыть звезду", "Hide star button")),
                LTOption("chat.stickers", t("Скрыть подсказки стикеров", "Hide sticker suggestions")),
                LTOption("chat.fullLastSeen", t("Дата и время последней активности", "Last active date and time"),
                         note: t("Только для видимых статусов. Скрытие имеет приоритет.", "Visible statuses only. Hiding takes priority.")),
                LTOption("chat.status", t("Скрыть время активности и онлайн", "Hide online status and last active"))
            ]),
            LTRow("region", t("Регион TikTok страна Россия РФ", "TikTok region country Russia")) {
                LTRegionEditor(text: t)
            },
            LTRow("expandLoaded", t("Развернуть все ответы", "Expand all replies")) {
                Button(t("Развернуть все ответы", "Expand all replies")) {
                    NotificationCenter.default.post(name: Notification.Name("LTExpandLoadedReplies"), object: nil)
                }
            },
            .options("comments", t("Текст и ответы", "Text and replies"), [
                LTOption("comments.expand", t("Разворачивать длинные комментарии", "Expand long comments")),
                LTOption("comments.expandAll", t("Разворачивать ответы", "Expand replies"),
                         note: t("Ответы загружаются по мере прокрутки. Чтобы остановить загрузку ветки, сверните её.",
                                 "Replies load as you scroll. Collapse a thread to stop loading it.")),
                LTOption("comments.replyPost", t("Публиковать ответ как пост", "Reply as a post")),
                LTOption("comments.replyStory", t("Публиковать ответ как историю", "Reply as a story")),
                LTOption("comments.longInput", t("Ввод до 2200 символов в редакторе", "Allow 2,200 characters in the editor"),
                         note: t("TikTok может отклонить длинный комментарий.", "TikTok may reject longer comments.")),
                LTOption("comments.translate", t("Кнопка перевода", "Translation button"),
                         note: t("Рядом с «Ответить». Если места мало, коснитесь комментария двумя пальцами. Резервный перевод Apple доступен с iOS 17.4.",
                                 "Next to Reply. If space is tight, tap the comment with two fingers. Apple translation fallback requires iOS 17.4.")),
                LTOption("comments.copy", t("Копировать без имени", "Copy without username")),
                LTOption("comments.tooltip", t("Скрыть подсказки в комментариях", "Hide comment tips"))
            ]),
            .options("commentMedia", t("Фото и стикеры", "Photos and stickers"), [
                LTOption("comments.photoInput", t("Кнопка добавления фото", "Show photo button")),
                LTOption("comments.voice", t("Кнопка голосового комментария", "Voice comment button")),
                LTOption("comments.voiceFile", t("Редактор голоса в комментариях", "Voice editor in comments"),
                         note: voiceFileHint(t)),
                LTOption("comments.stickerInput", t("Панель стикеров", "Show sticker panel")),
                LTOption("comments.photo", t("Сохранять фото из комментариев", "Save comment photos")),
                LTOption("comments.sticker", t("Кнопка сохранения стикеров", "Save sticker button"))
            ]),
            .options("commentStyle", t("Оформление", "Appearance"), [
                LTOption("comments.typography", t("Новый дизайн комментариев", "Redesigned comments")),
                LTOption("comments.hideEmoji", t("Скрыть панель эмодзи", "Hide emoji bar")),
                LTOption("comments.multi", t("Расширенные эмодзи", "Multiple emoji")),
                LTOption("comments.transparent", t("Полупрозрачный фон", "Translucent background")),
                LTOption("comments.keepVideo", t("Оставлять видео на месте за прозрачными комментариями", "Keep video in place behind translucent comments")),
                LTOption("comments.flags", t("Флаги стран", "Country flags"))
            ]),
            LTRow("transparency", t("Прозрачность комментариев", "Comment transparency")) {
                LTCommentTransparency(t: t)
            },
            LTRow("storyRing", t("Цвет непросмотренных историй", "Unseen story color")) {
                LTStoryRingPicker(t: t)
            },
            LTRow("resetStorySeen", t("Сбросить локальные отметки историй", "Clear local story views")) {
                Button(t("Сбросить локальные отметки историй", "Clear local story views")) {
                    NotificationCenter.default.post(name: Notification.Name("LTResetStorySeen"), object: nil)
                }
            },
            .options("story", t("Истории", "Stories"), [
                LTOption("story.localSeen", t("Отмечать просмотры только на устройстве", "Mark views only on this device"),
                         note: UserDefaults.standard.bool(forKey: "larptok.story.reportAvailable")
                            ? t("Метки до 24 часов. Блокирует известные отчёты даже при выключенной настройке ниже. Анонимность не гарантирована.", "Marks last up to 24 hours. Known reports are suppressed even if the option below is off. Anonymity is not guaranteed.")
                            : t("Только локальные отметки. Блокировка отчётов недоступна.", "Local marks only. Reports cannot be blocked.")),
                LTOption("story.customRing", t("Своё кольцо историй", "Custom story ring")),
                LTOption("story.doubleTap", t("Отключить двойное касание", "Disable double-tap")),
                LTOption("story.confirm", t("Подтверждать лайк", "Confirm like")),
                LTOption("story.freeze", t("Остановить автосмену фото", "Stop auto-advancing photos")),
                LTOption("story.loop", t("Повторять видео", "Loop videos")),
                LTOption("story.noReport", t("Не отправлять отчёт о просмотре", "Suppress story view reports"),
                         note: UserDefaults.standard.bool(forKey: "larptok.story.reportAvailable")
                            ? t("Блокирует известные отчёты TikTok. Анонимность не гарантирована.",
                                "Blocks known TikTok reports. Anonymity is not guaranteed.")
                            : t("Недоступно в этой версии TikTok.", "Unavailable on this TikTok version."))
            ]),
            LTRow("visitSettings", t("История просмотров профиля", "Profile view history")) {
                Button(t("История просмотров профиля", "Profile view history")) {
                    NotificationCenter.default.post(name: Notification.Name("LTVisitSettings"), object: nil)
                }
            },
            LTRow("profilePreview", t("Предпросмотр профиля", "Profile preview")) {
                Button(t("Предпросмотр профиля", "Profile preview")) {
                    NotificationCenter.default.post(name: Notification.Name("LTProfilePreview"), object: nil)
                }
            },
            .options("profile", t("Действия в профиле", "Profile actions"), [
                LTOption("profile.info", t("Кнопка «Инфо» в профиле", "Profile info button"),
                         note: t("Рядом с аватаром или на верхней панели. Открывает сведения и доступные истории.",
                                 "See profile details and available stories beside the avatar or in the top bar.")),
                LTOption("profile.copy", t("Копировать био", "Copy bio")),
                LTOption("profile.save", t("Сохранить аватар", "Save avatar")),
                LTOption("profile.followSearch", t("Поиск по подписчикам и подпискам", "Search followers and following"),
                         note: t("По имени или нику. В результатах можно загрузить следующую страницу.", "Search by name or username and load more results.")),
                LTOption("profile.enableBackground", t("Редактор фона профиля", "Profile background editor"),
                         note: t("В своём профиле откройте «Изменить профиль» → «Фон профиля». Сохранение зависит от TikTok.",
                                 "Open Edit profile → Profile background on your own profile. Saving depends on TikTok.")),
                LTOption("profile.background", t("Сохранять фото и видео фона профиля", "Save profile background photos and videos"))
            ]),
            .options("clutter", t("Скрыть подсказки", "Hide hints"), [
                LTOption("hide.gestureHints", t("Подсказки жестов", "Gesture hints")),
                LTOption("hide.homeGuide", t("Предложение добавить значок на экран «Домой»", "Add to Home Screen prompts")),
                LTOption("hide.visual", t("Визуальный поиск на паузе", "Visual search when paused")),
                LTOption("hide.survey", t("Опросы в ленте", "Feed surveys"))
            ]),
            .options("suggestions", t("Скрыть предложения", "Hide suggestions"), [
                LTOption("hide.pendant", t("Баннер в углу", "Corner banner")),
                LTOption("hide.productTiles", t("Карточки товаров", "Product cards")),
                LTOption("hide.userSuggestions", t("«Возможно, вы знакомы» и карточки людей", "People you may know and suggested accounts")),
                LTOption("hide.interestFeedback", t("Кнопки «Интересно» и «Не интересно»", "Interested and Not interested buttons")),
                LTOption("hide.giftBanners", t("Баннеры подарков", "Gift banners")),
                LTOption("hide.searchSuggestions", t("Похожие поисковые запросы", "Related searches")),
                LTOption("hide.referral", t("Приглашения друзей за награды", "Referral banners"))
            ]),
            .options("hide", t("Автор и описание", "Creator and caption"), [
                LTOption("hide.avatar", t("Аватар и подписку", "Avatar and follow")),
                LTOption("hide.name", t("Имя автора", "Author name")),
                LTOption("hide.caption", t("Описание", "Caption")),
                LTOption("hide.track", t("Название звука", "Sound title")),
                LTOption("hide.disc", t("Диск", "Music disc"))
            ]),
            .options("actions", t("Кнопки справа", "Side buttons"), [
                LTOption("hide.like", t("Лайки", "Likes")),
                LTOption("hide.comment", t("Комментарии", "Comments")),
                LTOption("hide.favorite", t("Избранное", "Favorites")),
                LTOption("hide.share", t("Поделиться", "Share"))
            ]),
            .options("topTabs", t("Верхние вкладки", "Top tabs"), [
                LTOption("hide.tabs", t("Скрыть всю строку", "Hide the entire row")),
                LTOption("hide.communityTab", t("Скрыть «Сообщество»", "Hide Community")),
                LTOption("hide.followingTab", t("Скрыть «Подписки»", "Hide Following")),
                LTOption("hide.forYouTab", t("Скрыть «Рекомендации»", "Hide For You"))
            ]),
            .options("chrome", t("Навигация и плеер", "Navigation and player"), [
                LTOption("hide.live", t("Кнопка LIVE", "Live button")),
                LTOption("hide.search", t("Поиск", "Search")),
                LTOption("hide.pause", t("Значок паузы", "Pause icon"))
            ]),
            .options("notices", t("Подписи под видео", "Video notices"), [
                LTOption("hide.feedWarnings", t("Все текстовые предупреждения под видео", "All warning labels under videos")),
                LTOption("hide.sensitiveNotice", t("Подпись о чувствительном контенте", "Sensitive content label")),
                LTOption("hide.stuntNotice", t("Подпись об опасных трюках", "Dangerous stunts label"))
            ]),
            .options("confirm", t("Запросить подтверждение", "Ask before"), [
                LTOption("confirm.refreshFeed", t("Обновление ленты свайпом", "Pull to refresh feed")),
                LTOption("confirm.refreshInbox", t("Обновление входящих свайпом", "Pull to refresh inbox")),
                LTOption("confirm.refreshHome", t("Повторное нажатие «Главная»", "Tap Home again")),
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

private struct LTCommentTransparency: View {
    let t: LTLabels
    @AppStorage("larptok.comments.transparent") private var enabled = false
    @AppStorage("larptok.comments.transparency") private var percent = 38.0

    var body: some View {
        VStack {
            HStack {
                Text(t("Прозрачность", "Transparency"))
                Spacer()
                Text("\(Int(percent))%").monospacedDigit().foregroundColor(.secondary)
            }
            Slider(value: $percent, in: 0...100, step: 1)
                .accessibilityLabel(t("Прозрачность", "Transparency"))
                .onChange(of: percent) { _ in
                    NotificationCenter.default.post(name: Notification.Name("LTOptionChanged"), object: "comments.transparency")
                }
        }.disabled(!enabled)
    }
}

private struct LTStoryRingPicker: View {
    let t: LTLabels
    @AppStorage("larptok.story.ringRGB") private var value = 0xAD0001
    @AppStorage("larptok.story.customRing") private var enabled = false

    private var color: Binding<Color> {
        Binding(get: {
            Color(.sRGB, red: Double(value >> 16 & 255) / 255,
                  green: Double(value >> 8 & 255) / 255, blue: Double(value & 255) / 255)
        }, set: { newColor in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
            guard UIColor(newColor).getRed(&r, green: &g, blue: &b, alpha: nil) else { return }
            func byte(_ part: CGFloat) -> Int { Int((min(1, max(0, part)) * 255).rounded()) }
            value = (byte(r) << 16) | (byte(g) << 8) | byte(b)
        })
    }

    var body: some View {
        ColorPicker(selection: color, supportsOpacity: false) {
            VStack(alignment: .leading) {
                Text(t("Цвет кольца историй", "Story ring color"))
                Text(String(format: "#%06X", value) + (enabled ? "" : t(" · Выключено", " · Off")))
                    .font(.caption).foregroundColor(.secondary)
            }
        }.onChange(of: value) { _ in
            NotificationCenter.default.post(name: Notification.Name("LTOptionChanged"), object: "story.ringRGB")
        }
    }
}
