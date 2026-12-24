import AppKit
import ApplicationServices

/// What Settings → General and About show about the app itself: the first-launch checklist, the
/// Accessibility permission, opening at login and updates. None of it affects the notch.
@MainActor
final class AppSetup: ObservableObject {
    private let defaults: UserDefaults
    let buildRevision: String?
    @Published private(set) var updateCheck: UpdateChecker.State = .idle
    /// A result older than this is checked again the next time Settings shows it.
    static let updateResultLifetime: TimeInterval = 60 * 60
    private var updateCheckedAt: Date?
    private var isFetchingUpdate = false
    private let fetch: (URL) async throws -> Data
    private let now: () -> Date

    /// The first launch opens Settings with a short checklist; it stays until the person finishes it.
    @Published private(set) var showsOnboarding: Bool
    private static let onboardingKey = "onboarding.completed"
    @Published private(set) var isAccessibilityTrusted = AXIsProcessTrusted()

    /// Whether Boughmate opens at login. Read again whenever Settings shows it, because the
    /// person can also change it in System Settings.
    @Published private(set) var loginItemState = LoginItem.State.unavailable
    @Published private(set) var loginItemFailed = false

    init(defaults: UserDefaults, buildRevision: String?,
         fetch: @escaping (URL) async throws -> Data = UpdateChecker.download, now: @escaping () -> Date = { .now }) {
        self.defaults = defaults
        self.buildRevision = buildRevision
        self.fetch = fetch
        self.now = now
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

    /// Settings passes `onlyIfNeeded` when it appears. That recheck keeps the last answer on screen
    /// until the new one arrives, so the section does not flicker; the button shows progress at once.
    func checkForUpdates(onlyIfNeeded: Bool = false) async {
        if onlyIfNeeded && !needsUpdateCheck { return }
        if case .idle = updateCheck { updateCheck = .checking } else if !onlyIfNeeded { updateCheck = .checking }
        guard !isFetchingUpdate else { return }
        isFetchingUpdate = true
        defer { isFetchingUpdate = false }
        do {
            updateCheck = .finished(try await UpdateChecker.check(currentRevision: buildRevision, channel: .current, fetch: fetch))
            updateCheckedAt = now()
        } catch is CancellationError {
            if updateCheck.isChecking { updateCheck = .idle }
        } catch {
            // An old answer says more than a failed recheck, which is tried again next time.
            if case .finished = updateCheck { return }
            updateCheck = .failed
        }
    }

    private var needsUpdateCheck: Bool {
        switch updateCheck {
        case .idle, .failed: true
        case .checking: false
        case .finished: updateCheckedAt.map { now().timeIntervalSince($0) > Self.updateResultLifetime } ?? true
        }
    }
}
