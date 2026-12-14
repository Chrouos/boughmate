import IOKit.pwr_mgt
import SwiftUI

/// Keeps the display, and so the Mac, from sleeping while idle, like `caffeinate -d`, until a time
/// or until turned off. It holds one power assertion while on and one task that waits for the end,
/// so nothing runs in between. It is not saved: the assertion ends with the app, and a relaunch
/// that quietly kept the Mac awake again would surprise.
@MainActor
final class KeepAwake: ObservableObject {
    enum State: Equatable {
        case off
        /// Until the date, or with none until turned off.
        case on(until: Date?)
    }

    /// The lengths offered; nil keeps the Mac awake until turned off.
    static let choices: [TimeInterval?] = [30 * 60, 60 * 60, 2 * 60 * 60, nil]

    @Published private(set) var state: State = .off {
        didSet { if state != oldValue { onChange?() } }
    }
    /// Called once the state has changed, so the bar can make room for the circle or give it back.
    var onChange: (() -> Void)?
    private var assertion: IOPMAssertionID?
    private var endTask: Task<Void, Never>?

    var isOn: Bool { state != .off }

    /// Turns on for `duration`, or until turned off when it is nil. Called while on, it replaces
    /// the end and keeps the same assertion.
    func turnOn(for duration: TimeInterval?, at date: Date = .now) {
        if assertion == nil {
            var id = IOPMAssertionID(0)
            let created = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString,
                                                      IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                      "Boughmate keeps the Mac awake" as CFString, &id)
            guard created == kIOReturnSuccess else { return }
            assertion = id
        }
        let end = duration.map { date.addingTimeInterval($0) }
        state = .on(until: end)
        endTask?.cancel()
        endTask = end.map { end in
            Task { [weak self] in
                do { try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow)), clock: .continuous) } catch { return }
                self?.turnOff()
            }
        }
    }

    func turnOff() {
        endTask?.cancel()
        endTask = nil
        if let assertion { IOPMAssertionRelease(assertion) }
        assertion = nil
        state = .off
    }

    /// "30 分鐘", "1 小時" or "一直開" for a choice in the menu.
    static func title(_ duration: TimeInterval?, language: SettingsLanguage) -> String {
        guard let duration else { return language.text("一直開") }
        let minutes = Int(duration / 60)
        return minutes < 60 ? language.format("%d 分鐘", minutes) : language.format("%d 小時", minutes / 60)
    }

    /// What the menu and the circle say while on.
    func status(language: SettingsLanguage) -> String? {
        guard case .on(let end) = state else { return nil }
        return end.map { language.format("保持喚醒到 %@", CalendarText.time($0, language: language)) }
            ?? language.text("保持喚醒中")
    }
}

/// A cup left of the collapsed bar while the Mac is kept awake. A click turns it off, so the bar
/// says how to undo what it shows. It changes only when keeping awake starts or ends.
struct CompactKeepAwakeButton: View {
    @ObservedObject var keepAwake: KeepAwake
    let language: SettingsLanguage
    let diameter: CGFloat

    static let tint = Color(red: 0.98, green: 0.78, blue: 0.4)

    var body: some View {
        let status = keepAwake.status(language: language) ?? ""
        Button(action: keepAwake.turnOff) {
            // The same black rim as the other circles, so they read as one row.
            let rim = min(6, max(2, diameter * 0.1))
            ZStack {
                Circle().fill(Self.tint.opacity(0.22))
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: diameter * 0.34, weight: .semibold))
                    .foregroundStyle(Self.tint)
            }
            .clipShape(Circle())
            .padding(rim)
            .frame(width: diameter, height: diameter)
            .background(.black, in: Circle())
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(language.format("%@，按一下關閉", status))
        .accessibilityLabel(language.format("%@，按一下關閉", status))
    }
}
