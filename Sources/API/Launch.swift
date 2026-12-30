import Foundation

@_cdecl("LTLaunchMod")
public func launchMod(_ launch: @escaping @convention(c) () -> Void) {
    Task { @MainActor in
        LTSettingsVault.shared.start { launch() }
    }
}
