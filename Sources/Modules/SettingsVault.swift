import Foundation
import Security
import UIKit
import Combine

final class LTSettingsVault: ObservableObject {
    static let shared = LTSettingsVault()
    @Published private(set) var status = ""
    @Published private(set) var ready = false
    private let keychain = LTKeychain(service: "LarpTok.Settings")
    private let queue = DispatchQueue(label: "LarpTok.Settings", qos: .utility)
    private var lastCopy: Data?
    private var scheduled = false
    private var restoring = false
    private var observing = false
    private let defaults = UserDefaults.standard
    private let marker = "larptok.backup.initialized"
    private var ru: Bool { defaults.string(forKey: "larptok.selected_language") != "en" }

    func current() -> LTSettingsArchive.Values {
        guard let id = Bundle.main.bundleIdentifier, let domain = defaults.persistentDomain(forName: id) else { return [:] }
        return LTSettingsArchive.snapshot(domain)
    }

    private func report(_ error: Error) {
        let code = (error as? LTKeychain.Failure)?.status
        status = code.map { "Keychain · OSStatus " + String($0) } ??
            (ru ? "Ошибка проверки копии настроек" : "Settings backup validation failed")
    }

    func start(completion: @escaping () -> Void = {}) {
        if !observing {
            observing = true
            let center = NotificationCenter.default
            center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
                self?.start()
            }
            center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
                self?.save()
            }
            for event in ["LTOptionChanged", "LTFeedRulesChanged", "LTAppAccentChanged", "LTRegionChanged",
                          "LTPlayerChanged", "LTLimitChanged", "LarpTokGlassChanged", "LarpTokGlassStyleChanged"] {
                center.addObserver(forName: Notification.Name(event), object: nil, queue: .main) { [weak self] _ in
                    self?.schedule()
                }
            }
        }
        guard !ready, !restoring else { completion(); return }
        if defaults.bool(forKey: marker) || !current().isEmpty {
            ready = true
            completion()
            schedule()
            return
        }
        restoring = true
        queue.async {
            let result = Result { try self.keychain.read().map(LTSettingsArchive.decode) }
            DispatchQueue.main.async {
                defer { completion() }
                self.restoring = false
                switch result {
                case .success(let copy):
                    self.ready = true
                    if let copy = copy {
                        // A change made while Keychain was opening wins.
                        let local = self.current()
                        _ = LTSettingsArchive.replace(local, with: copy.merging(local) { _, value in value }, in: self.defaults)
                        self.save()
                    } else { self.save() }
                case .failure(let error):
                    self.report(error)
                }
            }
        }
    }

    private func schedule() {
        guard ready, !scheduled else { return }
        scheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            self.scheduled = false
            self.save()
        }
    }

    func save(force: Bool = false) {
        guard ready || (force && !restoring) else { return }
        queue.async {
            do {
                let data = try LTSettingsArchive.encode(self.current())
                if !force && self.lastCopy == data { return }
                try self.keychain.store(data)
                self.lastCopy = data
                DispatchQueue.main.async {
                    if !self.defaults.bool(forKey: self.marker) { self.defaults.set(true, forKey: self.marker) }
                    self.ready = true
                    self.status = self.ru ? "Сохранено в Связке ключей" : "Saved to Keychain"
                }
            } catch {
                self.lastCopy = nil
                DispatchQueue.main.async { self.report(error) }
            }
        }
    }

    func apply(_ values: LTSettingsArchive.Values) {
        status = ru ? "Сохранение…" : "Saving…"
        let changed = LTSettingsArchive.replace(current(), with: values, in: defaults)
        let center = NotificationCenter.default
        for key in changed { center.post(name: Notification.Name("LTOptionChanged"), object: key) }
        if !changed.isEmpty {
            for event in ["LTFeedRulesChanged", "LTAppAccentChanged", "LarpTokGlassChanged", "LarpTokGlassStyleChanged",
                          "LTPlayerChanged", "LTPlayerEndChanged", "LTRegionChanged", "LTLimitChanged"] {
                center.post(name: Notification.Name(event), object: nil)
            }
        }
        save(force: true)
    }
}
