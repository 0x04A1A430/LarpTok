"""Report development scope separately from on-device verification."""
import collections
import json
from pathlib import Path

BUILD = Path(__file__).resolve().parents[1] / "build"

# A listed feature has an implementation path, not a passed acceptance test.
IMPLEMENTATIONS = {
    "Privacy/Folders.m": "ADD_FOLDERS",
    "Post/SharePanel.m": "SHARE_PANEL_ITEMS",
    "Modules/Preferences.swift": "SHOW_ALL_TABS",
    "Privacy/AppLock.m": "APP_LOCK",
    "Privacy/SearchHistory.m": "AUTO_CLEAR",
    "Chat/Options.m": "PIN_CHATS DISABLE_TYPING SHOW_DELETED_BADGE",
    "Chat/Activity.h": "FULL_LAST_SEEN",
    "Privacy/ProfileLocks.m": "LOCKED_SAVED_ENABLE LOCKED_TAB_SAVED LOCKED_TAB_PRIVATE LOCKED_TAB_LIKED",
    "Comments/Expand.m": "AUTO_UNFOLD",
    "Player/SpeedPanel.m": "SPEED_3X",
    "Feed/Refresh.m": "CONFIRM_DOUBLE_TAP_HOME_REFRESH",
    "Post/SoundBlock.m": "ENABLE_SOUND_BLOCKING",
    "API/Updates.m": "CHECK_FOR_UPDATES",
    "Chat/Streak.m": "STREAK_INFO",
    "Post/Media.m": "SHOW_NATIVE_PLAYER SHOW_DL_VIDEO SHOW_DL_MUSIC SHOW_DL_PHOTOS",
    "Post/Export.m": "SHARE_SHEET",
    "Post/VideoSource.m": "SHOW_DL_HD_VIDEO",
    "Post/MenuEditor.m": "CONFIGURE_DOWNLOAD_MENU CONFIGURE_SHARE_PANEL",
    "Stories/StoryButton.m": "DOWNLOAD_BUTTON",
    "Post/PhotoSave.m": "SAVE_WITH_AUTHOR_NAME",
    "Glass/Layouts.m": "IPHONE_DUO_CROP_LAYOUT IPHONE_DUO_GLASS_TABS IPHONE_DUO_ADAPTIVE_FOLD",
    "Glass/Areas.m": "LIQUID_GLASS LIQUID_GLASS_CONTROLS LIQUID_GLASS_FEED LIQUID_GLASS_SURFACES LIQUID_GLASS_NOTIFICATIONS LIQUID_GLASS_STORIES_STUDIO LIQUID_GLASS_EXTRAS",
    "Stories/Ring.m": "STORY_RING",
    "Glass/Glass.m": """LIQUID_GLASS_TABBAR_DEFERRED_SWITCH LIQUID_GLASS_TABBAR_SCROLL_SCALE HIDE_TAB_HOME HIDE_TAB_FRIENDS HIDE_PLUS_BTN HIDE_TAB_INBOX HIDE_TAB_PROFILE
        HIDE_TAB_BAR_LABELS LIQUID_GLASS_TABBAR_HIDE_TEXT HIDE_FRIENDS_BADGE HIDE_INBOX_BADGE""",
    "Feed/Display.m": """LIKE_COUNT SHOW_USERNAMES SHOW_VIDEO_TIMESTAMP UPLOAD_DATE UPLOAD_REGION PROGRESS_BAR START_FYP_IN_FOLLOWING""",
    "Stories/Stories.m": "DISABLE_STORY_DOUBLE_TAP LOOP_STORY_VIDEOS STOP_STORY_PHOTO_ADVANCE",
    "Comments/Comments.m": "COPY_WITHOUT_USERNAME ENABLE_COMMENT_FLAGS MULTI_EMOJI TRANSPARENT_COMMENTS ENABLE_STICKER_DOWNLOAD DISABLE_COMMENT_TOOLTIP ADD_COMMENT_POST ADD_COMMENT_STORY",
    "Post/Quality.m": "UPLOAD_HD ENABLE_TEXT_TO_REPOSTS",
    "Player/Playback.swift": "PLAYBACK_SPEED_SCREEN",
    "Limits/Usage.m": "FEED_LIMIT_ENABLE FEED_LIMIT_SNOOZE_ENABLE",
    "Profile/Profile.m": "PROFILE_COPY PROFILE_SAVE USER_POST_COUNT",
    "Feed/Adapter.m": """AUTHOR_BLOCKLIST BLOCK_AI_GENERATED COUNTRY_FILTER DATE_FILTER DATE_UNTIL DISABLE_FILTERING_FRIEND_POSTS
        BLOCK_SHOP_ADS BLOCK_SHOP_VIDEOS FILTER_LOCATIONS
        SKIP_RECOMMENDED DISABLE_REWARDS_ADS BLOCK_POI
        DISABLE_LIVE DURATION_FILTER DURATION_MAX DURATION_MIN HIDE_ADS HIDE_PHOTO_POSTS
        MIN_LIKES MIN_VIEWS WORD_BLOCKLIST""",
    "Feed/Elements.m": """HIDE_ACTIVITY_STATUS HIDE_STREAK_PET DISABLE_VISUAL_SEARCH_TAG
        UI_BUTTON SHOW_HIDE_ELEMENTS FEED_LAYOUT HIDE_REPORT_BUTTON PULL_TO_CAMERA DISABLE_SURVEY REMOVE_TIKTOK_AI_BUTTON
        HIDE_FEED_AUDIO_TITLE HIDE_FEED_AVATAR HIDE_FEED_CAPTION HIDE_FEED_COMMENT
        HIDE_FEED_FAVORITE HIDE_FEED_LIKE HIDE_FEED_LIVE_BUTTON HIDE_FEED_MUSIC HIDE_FEED_SEARCH_BUTTON
        HIDE_FEED_SHARE HIDE_FEED_TAKO HIDE_FEED_TOP_TABS HIDE_FEED_USERNAME HIDE_PLAY_PAUSE REMOVE_PENDANT
        HIDE_CALL_BUTTON REMOVE_STAR_BUTTON DISABLE_TYPING_STICKER HIDE_EMOJI""",
    "Feed/Confirmations.m": """CONFIRM_LIKE CONFIRM_FOLLOW CONFIRM_FAVORITE CONFIRM_COMMENT_LIKE
        CONFIRM_COMMENT_DISLIKE CONFIRM_CALL CONFIRM_REPOST CONFIRM_QUICK_SHARE CONFIRM_SHARE_SEND STORY_LIKE_CONFIRMATION""",
    "Player/Playback.m": "AUTO_PLAY DISABLE_FEED_DOUBLE_TAP REMEMBER_SPEED DISABLE_SWIPE PAD_AUTO_SCROLL STOP_PLAYBACK",
    "Post/Actions.m": "POST_STATS SHOW_POST_INFO SHOW_COPY_DESC SHOW_COPY_MUSIC SHOW_COPY_VIDEO",
}
PARTIAL = {
    "BYPASS_MEDIA_LIMIT": "Chat/Batches.m подготовка фото и видео по частям из Файлов. Отправка вручную через iOS, лимит TikTok не изменён",
    "ANON_STORY_DOWNLOAD": "Profile/Profile.m загрузка и Quick Look для доступных публичных историй без открытия ленты историй. Анонимность не проверена",
    "VIEW_PROFILES_ANONYMOUS": "Profile/VisitSettings.m переход к штатным настройкам. Отключение истории вручную в TikTok",
    "DISABLE_WARNINGS": "Feed/Warnings.m только текстовые плашки под видео, без экранов подтверждения",
    "DISABLE_SENSITIVE": "Feed/Warnings.h распознавание русских и английских подписей о чувствительном контенте",
    "HIDE_DANGEROUS_ACTION": "Feed/Warnings.h распознавание русских и английских подписей об опасных действиях",
    "ANONYMOUS_SEEN": "Chat/Receipts.m отсрочка штатной отметки в чате. Другие пути прочтения и эффект на сервере не проверены",
    "MARK_SEEN_ON_REPLY": "Chat/Receipts.m запрос прочтения при подтверждённом исходящем сообщении в активном чате. Доставка события не проверена",
    "STREAK_KEEPER": "Chat/StreakHub.m локальные напоминания, фильтры и шаблоны за сеанс. Без автоотправки",
    "REMOVE_DRAFT_WATERMARK": "Post/Draft.m экспорт своего локального исходника MP4/MOV без рендера монтажа и добавления знака",
    "REMOVE_WATERMARK": "Post/VideoSource.m выбирает доступный оригинал видео и фото, если TikTok разрешил выгрузку без знака",
    "LOCAL_STORY_SEEN": "Stories/Seen.m отметка повторных просмотров и серые кольца при совпадении историй за сутки. Отправка событий TikTok не меняется",
    "BYPASS_FOLLOW_LIST_SEARCH": "Profile/FollowSearch.m поиск по загруженным подписчикам и подпискам без запроса к серверу",
    "SAVE_DM_MEDIA": "Chat/MediaShortcut.m кнопка в просмотре медиа, если доступно штатное сохранение",
    "ENABLE_PROFILE_BACKGROUND": "Profile/Background.m локальный флаг доступности. Значение группы и публикация не проверены",
    "ENABLE_VOICE_SWAP": "Voice/Editor.m выбор файла с панели чата, экспорт M4A через iOS без отправки голосового",
    "ENABLE_COMMENT_VOICE_SWAP": "Voice/Editor.m выбор файла с панели комментариев, экспорт M4A без публикации голосового",
    "EMBED_LINKS": "Post/Embed.h прямые и короткие ссылки в меню LarpTok. Встраивание зависит от получателя",
    **dict.fromkeys("FAKE_CHANGES FAKE_VERIFIED FOLLOWER_COUNT FOLLOWING_COUNT LIKES_COUNT".split(),
                    "Profile/HeaderPreview.m локальная подстановка в шапке своего профиля для внешних компонентов TikTok"),
    "LOCKED_CHATS_ENABLE": "Privacy/ChatLocks.m локальный экран блокировки, серверное прочтение не меняется",
    "LOCKED_CHATS_DISCREET_NOTIFS": "Privacy/ChatLocks.m только баннеры внутри TikTok, без системных уведомлений",
    "FORCE_COMMENT_VOICE_NOTES": "Comments/Comments.m видимость кнопки, доступность записи зависит от TikTok",
    "VOICE_EDITOR_SWITCH": "Voice/Editor.m отдельный редактор с экспортом M4A, без замены записи в TikTok",
    "VOICE_MESSAGES": "Chat/Options.m кнопка голосового сообщения. Отправка зависит от аккаунта и разрешений",
    "ENABLE_STREAKS": "Chat/Options.m штатное отображение серий без изменения серверного статуса",
    "OLED_KEYBOARD": "Appearance/Keyboard.m тёмный вид системной клавиатуры в поддерживаемых полях. Чистый чёрный цвет не гарантирован",
    "COMMENT_REDESIGN": "Comments/Comments.m интервалы, подложки, оформление ответов. Штатный рендерер фото и перевода",
    "EXTENDED_COMMENTS": "Comments/Input.h расширение ввода до 2200 символов. Серверный лимит не меняется",
    "DISABLE_AI_REPLIES": "Comments/Comments.m скрывает подсказки Tako и карточки идей в комментариях",
    "INBOX_READ_ALL": "Chat/ReadAll.m чаты и загруженные группы уведомлений, без подтверждения сервера по уведомлениям",
    "ALWAYS_OPEN_SAFARI": "Post/ExternalLinks.m внешние ссылки из профиля, поиска, музыки и мест, включая новые окна. Приложение выбирает iOS",
    "MASS_UNFOLD": "Comments/Expand.m загружает видимые ветки до ручного сворачивания, до 12 запросов в минуту с очередью",
    "SMALL_EMOJI": "Chat/Emoji.h снимает признак увеличения при назначении свойств сообщения, передача получателю не подтверждена",
    "CONFIRM_PULL_REFRESH_FEED": "Feed/Refresh.m три способа запуска во время жеста, полностью отложенные запросы не подтверждены",
    "CONFIRM_PULL_REFRESH_INBOX": "Feed/Refresh.m жест и отпускание в сообщениях, только для MJRefreshHeader",
    "ALWAYS_PIP": "Player/PictureInPicture.m сохраняет включённый режим для старого механизма сброса",
    "AUTO_PIP": "Player/PictureInPicture.m запускает штатный PiP на поддерживаемых страницах ленты",
    "BACKGROUND_PLAY": "Player/PictureInPicture.m запрашивает фоновое аудио только у поддерживающего его плеера",
    "BLOCK_MOVIE_TOK": "Feed/Adapter.m проверяет рекламную метку и известные ссылки на карточки фильмов",
    "RAISE_VIDEO": "Comments/VideoPosition.h отключает уменьшение ролика при прозрачных комментариях. Вертикальный сдвиг не проверен",
    "BLOCK_TCM": "Фильтруются положительные TCMOrderID, принадлежность к рекламе приложений не доказана",
    "CUSTOM_FONT": "Appearance/Font.m импорт и замена в восьми классах UILabel, включая форматированный текст. Остальные компоненты не охвачены",
    "IPHONE_DUO_LAYOUT_SCHEME_D": "Флаг раскладки ленты, без отдельной боковой панели",
    "DOWNLOAD_PROFILE_BACKGROUND": "Profile/Background.m поддерживает фото в просмотре открытого профиля другого пользователя",
    "ADD_TRANSLATION": "Comments/Translate.h текст и расшифровки голосовых комментариев, для которых доступен штатный перевод",
    "HIDE_REPOSTS": "Feed/Adapter.m подписки и друзья, только при наличии разных ID автора и источника репоста",
    "HIDE_COMMISSION_POSTS": "Feed/Adapter.m проверяет известные русские и английские пометки о комиссии",
    "LIQUID_GLASS_TABBAR": "Glass/Glass.m системное стекло или размытие, заполнение фона требует визуальной проверки",
    "AUDIO_ONLY": "Player/PictureInPicture.m для поддерживаемых роликов ленты при выключенной блокировке приложения",
    "PROFILE_INFO_BUTTON": "Profile/Profile.m кнопка при наличии места. Сохранение загруженных публичных историй с разрешённым экспортом",
}


def main():
    rows = json.loads((BUILD / "catalog.json").read_text(encoding="utf-8"))
    catalog = {k[5:]: v for k, v in rows.items() if v["action"]}
    by_key = {k: v for k, v in catalog.items() if not k.startswith("IPHONE_DUO_")}
    files = {}
    for detail in PARTIAL.values():
        path = detail.split()[0]
        if "/" in path and path.endswith((".m", ".h", ".swift", ".c")) and not (BUILD.parent / "Sources" / path).is_file():
            raise FileNotFoundError(path)
    for path, names in IMPLEMENTATIONS.items():
        if not (BUILD.parent / "Sources" / path).is_file():
            raise FileNotFoundError(path)
        for key in names.split():
            if key in files or key in PARTIAL:
                raise ValueError(f"Duplicate feature {key}")
            files[key] = path
    unknown = (files.keys() | PARTIAL.keys()) - catalog.keys()
    if unknown:
        raise ValueError(f"Unknown features {sorted(unknown)}")
    counts = collections.Counter()
    groups = collections.defaultdict(list)
    for key, row in by_key.items():
        status = "Указан файл" if key in files else "Частично" if key in PARTIAL else "Без привязки"
        counts[status] += 1
        detail = files.get(key, PARTIAL.get(key, ""))
        groups[row["group"]].append(
            f"| FEAT-{key} | {status} | {detail} | {row['feature_line']} | {row['test_line']} |"
        )
    summary = " · ".join(f"{key} — {value}" for key, value in counts.items())
    scope = f"В работе {len(by_key)} из {len(catalog)}. Исключено для iPhone Duo — {len(catalog) - len(by_key)}."
    print(scope)
    print(len(by_key), summary)
    report = ["# LarpTok · сверка функций", "", scope, "", summary, "",
              "Ручная карта исходников. Скрипт проверяет идентификаторы и наличие файлов. "
              "Поведение не проверяется. Приёмка на iPhone не проводилась. "
              "Номера строк относятся к исходным документам.", ""]
    for name, entries in groups.items():
        report.extend(["## " + name, "", "| Функция | Статус | Файл или ограничение | FEATURES.md | TESTS.md |",
                       "|---|---|---|---:|---:|", *entries, ""])
    (BUILD / "coverage.md").write_text("\n".join(report), encoding="utf-8")


if __name__ == "__main__":
    main()
