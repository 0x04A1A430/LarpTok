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
        guard input != nil || identity.session != nil else { return false }
        let key = try input.map(Contract.key)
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
    private var checking = false
    private var pending: String?
    private weak var alert: UIAlertController?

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
        pending = nil
        Task {
            defer { checking = false }
            do {
                if try await LTLicenseTransport().authorize(input) {
                    NotificationCenter.default.removeObserver(self)
                    let start = launch
                    launch = nil
                    LTSettingsVault.shared.start { start?() }
                    return
                }
                pending = "Введите ключ лицензии для активации LarpTok."
            } catch let error as Contract.Failure {
                switch error {
                case .expired: pending = "Срок лицензии истёк."
                case .disabled: pending = "Лицензия отключена."
                case .bound: pending = "Ключ привязан к другому устройству."
                case .invalid: pending = "Неверный ключ. Введите 20 букв и цифр."
                case .configuration: pending = "Проверьте адрес сервера в сборке LarpTok."
                case .malformed: pending = "Сервер не подтвердил лицензию."
                case .unavailable: pending = "Сервер лицензий недоступен."
                }
            } catch let error as LTKeychain.Failure {
                pending = "Нет доступа к Связке ключей (\(error.status)). Проверьте подпись приложения."
            } catch {
                pending = "Не удалось проверить лицензию. Проверьте подключение и повторите попытку."
            }
            presentIfNeeded()
        }
    }

    @objc private func activationChanged(_ note: Notification) { presentIfNeeded() }

    private func presentIfNeeded() {
        guard pending != nil, alert == nil, UIApplication.shared.applicationState == .active else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in self?.show(tries: 5) }
    }

    private func show(tries: Int) {
        guard let message = pending, alert == nil, UIApplication.shared.applicationState == .active else { return }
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
        let prompt = UIAlertController(title: "LarpTok", message: message, preferredStyle: .alert)
        prompt.addTextField { field in
            field.placeholder = "Ключ лицензии"
            field.isSecureTextEntry = true
            field.keyboardType = .asciiCapable
            field.autocorrectionType = .no
            field.autocapitalizationType = .none
        }
        prompt.addAction(UIAlertAction(title: "Активировать", style: .default) { [weak self, weak prompt] _ in
            self?.alert = nil
            self?.check(prompt?.textFields?.first?.text ?? "")
        })
        prompt.addAction(UIAlertAction(title: "Повторить проверку", style: .default) { [weak self] _ in
            self?.alert = nil
            self?.check(nil)
        })
        prompt.addAction(UIAlertAction(title: "Без мода", style: .cancel) { [weak self] _ in
            self?.pending = nil
            self?.alert = nil
        })
        alert = prompt
        presenter.present(prompt, animated: true)
    }
}

@_cdecl("LTAuthorize")
public func authorizeLarpTok(_ launch: @escaping @convention(c) () -> Void) {
    Task { @MainActor in
        LTLicenseGate.shared.launch = launch
        LTLicenseGate.shared.start()
    }
}
