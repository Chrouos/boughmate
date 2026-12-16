import AppKit
import ApplicationServices

/// What Settings → General and About show about the app itself: the first-launch checklist, the
/// Accessibility permission, opening at login and updates. None of it affects the notch.
@MainActor
final class AppSetup: ObservableObject {
    private let defaults: UserDefaults
    let buildRevision: String?
    @Published private(set) var updateCheck: UpdateChecker.State = .idle

    /// The first launch opens Settings with a short checklist; it stays until the person finishes it.
    @Published private(set) var showsOnboarding: Bool
    private static let onboardingKey = "onboarding.completed"
    @Published private(set) var isAccessibilityTrusted = AXIsProcessTrusted()

    /// Whether Boughmate opens at login. Read again whenever Settings shows it, because the
    /// person can also change it in System Settings.
    @Published private(set) var loginItemState = LoginItem.State.unavailable
    @Published private(set) var loginItemFailed = false

    init(defaults: UserDefaults, buildRevision: String?) {
        self.defaults = defaults
        self.buildRevision = buildRevision
        showsOnboarding = !defaults.bool(forKey: Self.onboardingKey)
    }

    func finishOnboarding() {
        showsOnboarding = false
        defaults.set(true, forKey: Self.onboardingKey)
    }

    func refreshAccessibilityTrust() {
        let trusted = AXIsProcessTrusted()
        if isAccessibilityTrusted != trusted { isAccessibilityTrusted = trusted }
    }

    func openAccessibilitySettings() {
        // Asking once adds Boughmate to the list, so the person only has to switch it on.
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary),
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func refreshLoginItemState() {
        let state = LoginItem.state
        if loginItemState != state { loginItemState = state }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginItemFailed = false
        } catch {
            loginItemFailed = true
        }
        refreshLoginItemState()
    }

    func checkForUpdates(onlyIfNeeded: Bool = false) async {
        if onlyIfNeeded {
            guard case .idle = updateCheck else { return }
        }
        guard !updateCheck.isChecking else { return }
        updateCheck = .checking
        do {
            updateCheck = .finished(try await UpdateChecker.check(currentRevision: buildRevision, channel: .current))
        } catch is CancellationError {
            updateCheck = .idle
        } catch {
            updateCheck = .failed
        }
    }
}
