import Foundation
import ServiceManagement

/// Opening Boughmate at login, through the system's Login Items.
///
/// macOS registers only an app bundle, so a source build run from `.build/` cannot use it.
enum LoginItem {
    enum State: Equatable {
        /// Not running from an app bundle.
        case unavailable
        case off
        case on
        /// Registered, but switched off in System Settings → General → Login Items.
        case needsApproval
    }

    static var state: State {
        guard Bundle.main.isApp else { return .unavailable }
        return switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        case .notRegistered, .notFound: .off
        @unknown default: .off
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        guard Bundle.main.isApp else { return }
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try SMAppService.mainApp.unregister()
        }
    }

    static func openSystemSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }
}

extension Bundle {
    /// The packaged app runs from a `.app`; a source build runs bare from `.build/`.
    var isApp: Bool { bundleURL.pathExtension == "app" }
}
