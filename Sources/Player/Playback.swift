import SwiftUI

struct LTPlayback: View {
    let t: LTLabels
    @AppStorage("larptok.player.enabled") private var enabled = false
    @AppStorage("larptok.player.rate") private var rate = 1.0
    @AppStorage("larptok.player.remember") private var remember = false
    @AppStorage("larptok.player.end") private var end = 0
    @AppStorage("larptok.player.nativeScroll") private var nativeScroll = false
    @AppStorage("larptok.player.doubleTap") private var doubleTap = false
    @AppStorage("larptok.player.swipe") private var swipe = false
    @AppStorage("larptok.player.speed3x") private var tripleSpeed = false
    @AppStorage("larptok.player.alwaysPip") private var alwaysPip = false
    @AppStorage("larptok.player.autoPip") private var autoPip = false
    @AppStorage("larptok.player.background") private var backgroundAudio = false
    @AppStorage("larptok.player.audioOnly") private var audioOnly = false

    static func section(_ text: LTLabels) -> LTSection {
        let title = text("Воспроизведение", "Playback")
        return LTSection("player", text("Плеер", "Player"), rows: [
            LTRow("speed", title + text(" скорость повтор прокрутка свайп лайк звук блокировка экрана фоновое аудио картинка в картинке PiP",
                                        " speed loop auto scroll swipe like sound lock screen background audio picture in picture PiP")) {
                LTPlayback(t: text)
            }
        ])
    }

    var body: some View {
        Form {
            Section(header: LTSectionHeading(title: t("Скорость", "Speed"))) {
                Toggle(t("Своя скорость", "Custom playback speed"), isOn: $enabled)
                Picker(t("Множитель", "Rate"), selection: $rate) {
                    ForEach([0.5, 0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3], id: \.self) { value in
                        Text(String(format: "%g×", value)).monospacedDigit().tag(value)
                    }
                }.disabled(!enabled)
                Toggle(t("Запоминать выбор в плеере", "Remember player changes"), isOn: $remember)
                    .disabled(!enabled)
                Toggle(t("3,0× в меню долгого нажатия", "3.0× in long-press menu"), isOn: $tripleSpeed)
            }
            Section(header: LTSectionHeading(title: t("Смена роликов", "Video transitions"))) {
                Picker(t("После окончания", "At the end"), selection: $end) {
                    Text(t("Как в TikTok", "Use app default")).tag(0)
                    Text(t("Пауза", "Pause")).tag(1)
                    Text(t("Следующий ролик", "Next video")).tag(2)
                }
                Toggle(t("Штатная автопрокрутка рекомендаций", "Native For You auto-scroll"), isOn: $nativeScroll)
            }
            Section(header: LTSectionHeading(title: t("Фоновое воспроизведение", "Background playback")),
                    footer: Text(t("Автозапуск доступен для поддерживаемых роликов ленты при выключенной блокировке TikTok.",
                                   "Automatic playback requires a supported feed video and TikTok lock turned off."))) {
                Toggle(t("Сохранять включённый PiP", "Keep picture in picture enabled"), isOn: $alwaysPip)
                Toggle(t("Авто-PiP при сворачивании", "Start PiP automatically"), isOn: $autoPip)
                Toggle(t("Звук при блокировке экрана", "Audio when screen locks"),
                       isOn: backgroundAudio ? .constant(true) : $audioOnly)
                    .disabled(backgroundAudio)
                Toggle(t("Звук в фоне и при блокировке", "Audio in background and on lock"), isOn: $backgroundAudio)
            }
            Section(header: LTSectionHeading(title: t("Жесты", "Gestures"))) {
                Toggle(t("Отключить лайк двойным тапом", "Disable double-tap likes"), isOn: $doubleTap)
                Toggle(t("Отключить горизонтальные свайпы в ленте", "Disable horizontal feed swipes"), isOn: $swipe)
            }
        }
        .navigationTitle(t("Воспроизведение", "Playback"))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: nativeScroll) { enabled in
            if enabled { end = 0 }
        }
        .onChange(of: end) { mode in
            if mode != 0 { nativeScroll = false }
            NotificationCenter.default.post(name: Notification.Name("LTPlayerEndChanged"), object: nil)
        }
        .onChange(of: enabled) { _ in notifyPlayer() }
        .onChange(of: rate) { _ in notifyPlayer() }
    }

    private func notifyPlayer() {
        NotificationCenter.default.post(name: Notification.Name("LTPlayerChanged"), object: nil)
    }
}
