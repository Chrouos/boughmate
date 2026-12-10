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

    static var isAvailable: Bool { Bundle.main.bundleURL.pathExtension == "app" }

    static var state: State {
        guard isAvailable else { return .unavailable }
        return switch SMAppService.mainApp.status {
        case .enabled: .on
        case .requiresApproval: .needsApproval
        case .notRegistered, .notFound: .off
        @unknown default: .off
        }
    }

    static func setEnabled(_ enabled: Bool) throws {
        guard isAvailable else { return }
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
