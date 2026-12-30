import UIKit
import CryptoKit

private typealias Contract = LTLicenseContract

private final class LTLicenseTransport: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func authorize(_ input: String?) async throws -> Bool {
        #if LT_CI
        let base = try Contract.origin(ltLicenseOrigin)
        #else
        let base = try Contract.origin(Bundle.main.object(forInfoDictionaryKey: "LarpTokLicenseOrigin") as? String ?? "")
        #endif
        let vault = LTKeychain(service: "LarpTok.License")
        var identity: Contract.Identity
        if let stored = try vault.read() {
            identity = try JSONDecoder().decode(Contract.Identity.self, from: stored)
            guard identity.origin == base.absoluteString, !identity.device.isEmpty else { throw Contract.Failure.configuration }
        } else {
            // Persist before activation so an interrupted request cannot consume a second device slot.
            let device = SHA256.hash(data: Data(UUID().uuidString.utf8)).map { String(format: "%02x", $0) }.joined()
            identity = Contract.Identity(origin: base.absoluteString, device: device, session: nil)
            try vault.store(JSONEncoder().encode(identity))
        }
        var key = try input.map(Contract.key)
        if key == nil, identity.session == nil {
            // Import the key stored by the previous RXTikTok mod so existing users do not have to retype it.
            key = LTKeychain.legacyLicenseKey()
        }
        guard key != nil || identity.session != nil else { return false }
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        let client = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { client.finishTasksAndInvalidate() }

        func post(_ action: String, _ body: [String: String]) async throws -> Data {
            let url = base.appendingPathComponent("api/v1/license/" + action)
            var request = URLRequest(url: url)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONEncoder().encode(body)
            let (data, response) = try await client.data(for: request)
            guard response.url == url, (response as? HTTPURLResponse)?.statusCode == 200,
                  !data.isEmpty, data.count <= 16384 else { throw Contract.Failure.unavailable }
            return data
        }
        func now() -> Int64 { Int64(Date().timeIntervalSince1970) }
        func challenge() async throws -> String {
            let data = try await post("challenge", [:])
            return try Contract.challenge(data, now: now())
        }
        if let key = key {
            let nonce = try await challenge()
            let data = try await post("activate", ["key": key, "deviceHash": identity.device, "nonce": nonce])
            identity.session = try Contract.activation(data, device: identity.device, now: now())
            try vault.store(JSONEncoder().encode(identity))
        }
        guard let session = identity.session, session.deviceHash == identity.device else { throw Contract.Failure.malformed }
        let nonce = try await challenge()
        let data = try await post("verify", ["token": session.token, "deviceHash": identity.device, "nonce": nonce])
        try Contract.verify(data, session: session, nonce: nonce, now: now())
        return true
    }
}

@MainActor
private final class LTLicenseGate {
    static let shared = LTLicenseGate()
    var launch: (@convention(c) () -> Void)?
    private let model = LTLicenseModel()
    private var checking = false
    private var pending = false
    private weak var presented: UIViewController?

    func start() {
        let center = NotificationCenter.default
        for event in [UIApplication.didBecomeActiveNotification, UIWindow.didBecomeKeyNotification] {
            center.addObserver(self, selector: #selector(activationChanged(_:)), name: event, object: nil)
        }
        check(nil)
    }

    private func check(_ input: String?) {
        guard !checking, launch != nil else { return }
        checking = true
        pending = false
        model.checking = true
        model.notice = nil
        Task { [weak self] in
            guard let self = self else { return }
            defer {
                self.checking = false
                self.model.checking = false
            }
            do {
                if try await LTLicenseTransport().authorize(input) {
                    NotificationCenter.default.removeObserver(self)
                    let start = self.launch
                    self.launch = nil
                    self.model.submit = nil
                    let host = self.presented
                    self.presented = nil
                    let proceed = { LTSettingsVault.shared.start { start?() } }
                    if let host = host {
                        host.dismiss(animated: false) { proceed() }
                    } else {
                        proceed()
                    }
                    return
                }
                self.model.notice = LTLicenseNotice(
                    ru: "Введите ключ лицензии, чтобы активировать LarpTok.",
                    en: "Enter your license key to activate LarpTok.")
            } catch let error as Contract.Failure {
                switch error {
                case .expired:
                    self.model.notice = LTLicenseNotice(
                        ru: "Срок лицензии истёк.",
                        en: "Your license has expired.")
                case .disabled:
                    self.model.notice = LTLicenseNotice(
                        ru: "Лицензия отключена.",
                        en: "This license is disabled.")
                case .bound:
                    self.model.notice = LTLicenseNotice(
                        ru: "Ключ уже привязан к другому устройству. Сбросьте устройство в боте @TikToxRxBot и войдите снова.",
                        en: "This key is already bound to another device. Reset the device in @TikToxRxBot and sign in again.")
                case .invalid:
                    self.model.notice = LTLicenseNotice(
                        ru: "Неверный ключ. Введите 20 букв и цифр.",
                        en: "Invalid key. Enter 20 letters and digits.")
                case .configuration:
                    self.model.notice = LTLicenseNotice(
                        ru: "Проверьте адрес сервера в сборке LarpTok.",
                        en: "Check the server address in this LarpTok build.")
                case .malformed:
                    self.model.notice = LTLicenseNotice(
                        ru: "Сервер не подтвердил лицензию.",
                        en: "The server did not confirm the license.")
                case .unavailable:
                    self.model.notice = LTLicenseNotice(
                        ru: "Сервер лицензий недоступен.",
                        en: "The license server is unavailable.")
                }
            } catch let error as LTKeychain.Failure {
                self.model.notice = LTLicenseNotice(
                    ru: "Нет доступа к Связке ключей (\(error.status)). Проверьте подпись приложения.",
                    en: "Keychain access failed (\(error.status)). Check the app signature.")
            } catch {
                self.model.notice = LTLicenseNotice(
                    ru: "Не удалось проверить лицензию. Проверьте подключение и войдите снова.",
                    en: "Could not verify the license. Check your connection and sign in again.")
            }
            self.pending = true
            self.presentIfNeeded()
        }
    }

    @objc private func activationChanged(_ note: Notification) { presentIfNeeded() }

    private func presentIfNeeded() {
        guard pending, presented == nil, UIApplication.shared.applicationState == .active else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.show(tries: 5) }
    }

    private func show(tries: Int) {
        guard pending, presented == nil, UIApplication.shared.applicationState == .active else { return }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.filter { $0.activationState == .foregroundActive }.flatMap { $0.windows }
            .first { $0.isKeyWindow && $0.windowLevel == .normal }?.rootViewController
        while let next = top?.presentedViewController { top = next }
        guard let presenter = top, !(presenter is UIAlertController), presenter.viewIfLoaded?.window != nil,
              !presenter.isBeingDismissed, !presenter.isBeingPresented else {
            if tries > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.show(tries: tries - 1) }
            }
            return
        }
        let host = LTLicenseHost(rootView: LTLicenseView(model: model))
        host.modalPresentationStyle = .fullScreen
        model.submit = { [weak self] input in self?.check(input) }
        presented = host
        presenter.present(host, animated: true)
    }
}

@_cdecl("LTAuthorize")
public func authorizeLarpTok(_ launch: @escaping @convention(c) () -> Void) {
    Task { @MainActor in
        LTLicenseGate.shared.launch = launch
        LTLicenseGate.shared.start()
    }
}
