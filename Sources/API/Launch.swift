import Foundation

@_cdecl("LTStartVault")
public func startSettingsVault() {
    DispatchQueue.main.async {
        LTSettingsVault.shared.start()
    }
}
