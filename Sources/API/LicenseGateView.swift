import SwiftUI

struct LTLicenseNotice: Equatable {
    let ru: String
    let en: String

    func text(_ labels: LTLabels) -> String {
        labels(ru, en)
    }
}

final class LTLicenseHost: UIHostingController<LTLicenseView> {}

final class LTLicenseModel: ObservableObject {
    @Published var key = ""
    @Published var checking = false
    @Published var notice: LTLicenseNotice?
    @Published var showHelp = false
    var submit: ((String) -> Void)?

    func signIn() {
        guard !checking else { return }
        submit?(key)
    }
}

private struct LTLicenseButtonStyle: ButtonStyle {
    let filled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .semibold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .foregroundColor(filled ? .white : .primary)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(filled ? Color.accentColor : Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(filled ? Color.clear : Color(uiColor: .separator), lineWidth: 0.5)
            )
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}

struct LTLicenseView: View {
    @ObservedObject var model: LTLicenseModel
    @AppStorage("larptok.selected_language") private var language = "ru"
    @FocusState private var keyFocused: Bool

    private var text: LTLabels { LTLabels(russian: language == "ru") }

    private var message: String? {
        model.notice?.text(text)
    }

    var body: some View {
        ZStack {
            Color(uiColor: .systemGroupedBackground).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("LarpTok")
                            .font(.system(size: 34, weight: .bold))
                        Text(text("Вход по ключу лицензии", "Sign in with a license key"))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 18)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(text("Ключ лицензии", "License key"))
                            .font(.footnote.weight(.semibold))
                            .foregroundColor(.secondary)
                        TextField(text("20 букв и цифр", "20 letters and digits"), text: $model.key)
                            .font(.system(size: 18, weight: .medium, design: .monospaced))
                            .textInputAutocapitalization(.never)
                            .disableAutocorrection(true)
                            .keyboardType(.asciiCapable)
                            .submitLabel(.go)
                            .focused($keyFocused)
                            .onSubmit { model.signIn() }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 15)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(Color(uiColor: .secondarySystemGroupedBackground))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(Color(uiColor: .separator), lineWidth: 0.5)
                            )
                    }

                    if let message = message {
                        Text(message)
                            .font(.footnote)
                            .foregroundColor(.red)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    HStack(spacing: 12) {
                        Button(action: { model.showHelp = true }) {
                            Text(text("Нет ключа?", "No key?"))
                        }
                        .buttonStyle(LTLicenseButtonStyle(filled: false))

                        Button(action: model.signIn) {
                            HStack(spacing: 8) {
                                if model.checking {
                                    ProgressView().tint(.white)
                                }
                                Text(model.checking ? text("Проверка…", "Checking…") : text("Войти", "Sign in"))
                            }
                        }
                        .buttonStyle(LTLicenseButtonStyle(filled: true))
                        .disabled(model.checking)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 32)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .onTapGesture { keyFocused = false }
        }
        .sheet(isPresented: $model.showHelp) {
            LTLicenseHelpView()
        }
    }
}

private struct LTLicenseHelpView: View {
    @Environment(\.openURL) private var openURL
    @Environment(\.presentationMode) private var presentation
    @AppStorage("larptok.selected_language") private var language = "ru"

    private var text: LTLabels { LTLabels(russian: language == "ru") }
    private let botURL = URL(string: "https://t.me/TikToxRxBot")!

    private func openBot() {
        openURL(botURL)
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(text("Ключ выдаёт бот", "The key is issued by the bot"))
                            .font(.title2.weight(.bold))
                        Text("@TikToxRxBot")
                            .font(.system(size: 20, weight: .semibold, design: .monospaced))
                            .foregroundColor(.accentColor)
                            .textSelection(.enabled)
                        Text(text("Оплатите ключ в боте и получите его там же. Обе кнопки ниже открывают бота — выберите удобный способ оплаты.",
                                    "Pay for the key in the bot and receive it there. Both buttons below open the bot — choose the payment method you prefer."))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        Text(text("Способы оплаты", "Payment methods"))
                            .font(.headline)
                        LTLicensePriceRow(title: text("Telegram Stars", "Telegram Stars"),
                                          detail: text("100 Stars", "100 Stars"))
                        Divider()
                        LTLicensePriceRow(title: text("CryptoBot", "CryptoBot"),
                                          detail: text("2 USDT", "2 USDT"))
                    }
                    .padding(16)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    )

                    VStack(alignment: .leading, spacing: 10) {
                        Text(text("Как получить ключ", "How to get a key"))
                            .font(.headline)
                        Text(text("1. Откройте @TikToxRxBot.\n2. Нажмите «Купить» и выберите Stars или CryptoBot.\n3. Оплатите счёт — бот пришлёт ключ.\n4. Вернитесь сюда, введите ключ и нажмите «Войти».",
                                    "1. Open @TikToxRxBot.\n2. Tap Buy and choose Stars or CryptoBot.\n3. Pay the invoice — the bot sends the key.\n4. Come back, enter the key and tap Sign in."))
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(spacing: 12) {
                        Button(action: openBot) {
                            Text(text("Купить за 100 Stars в боте", "Buy for 100 Stars in the bot"))
                        }
                        .buttonStyle(LTLicenseButtonStyle(filled: true))

                        Button(action: openBot) {
                            Text(text("Купить за 2 USDT в боте", "Buy for 2 USDT in the bot"))
                        }
                        .buttonStyle(LTLicenseButtonStyle(filled: false))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 28)
                .frame(maxWidth: 520)
                .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(text("Закрыть", "Close")) { presentation.wrappedValue.dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

private struct LTLicensePriceRow: View {
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.subheadline.weight(.semibold))
            Spacer()
            Text(detail).font(.subheadline).foregroundColor(.secondary)
        }
    }
}
