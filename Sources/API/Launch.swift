import Foundation

@_cdecl("LTStartVault")
public func startSettingsVault() {
    DispatchQueue.main.async {
        LTSettingsVault.shared.start()
    }
}

@_cdecl("LTLaunchMod")
public func launchMod(_ launch: @escaping @convention(c) () -> Void) {
    launch()
}
