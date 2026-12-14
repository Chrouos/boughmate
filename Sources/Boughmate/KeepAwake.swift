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
        return end.map { language.format("保持喚醒到%@", CalendarText.time($0, language: language)) }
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

/// The Home card. A click anywhere on it switches keeping awake: on for an hour, or off. Space
/// adds what it says: the cup alone, then a short reading, then the title and the time it lasts
/// until, and on large cards the lengths to pick from.
struct HomeKeepAwakeCard: View {
    @ObservedObject var keepAwake: KeepAwake
    let card: HomeLayout.Card
    let language: SettingsLanguage

    /// What a click on the card turns on.
    static let tapDuration: TimeInterval = 60 * 60
    private var tint: Color { CompactKeepAwakeButton.tint }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            Group {
                if card.width == 1 {
                    narrow(width: size.width)
                } else if card.height >= 2, size.height >= 96, size.width >= 200 {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) { icon; reading(valueSize: card.height >= 3 ? 22 : 17) }
                        Spacer(minLength: 0)
                        choices
                    }
                    .padding(.vertical, 9)
                } else {
                    HStack(spacing: 10) { icon; reading(valueSize: card.width >= 3 ? 17 : 14) }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(language.text("保持喚醒"))
        .accessibilityValue(keepAwake.status(language: language) ?? language.text("關閉"))
    }

    static func toggle(_ keepAwake: KeepAwake) {
        if keepAwake.isOn { keepAwake.turnOff() } else { keepAwake.turnOn(for: tapDuration) }
    }

    /// "12:55", "一直開" or "關閉": what is left once the title no longer fits.
    private var shortReading: String {
        switch keepAwake.state {
        case .off: language.text("關閉")
        case .on(let end?): CalendarText.time(end, language: language)
        case .on(nil): language.text("一直開")
        }
    }

    /// Under the title, which already says what this is: "到 13:30", "一直開" or "關閉".
    private var reading: String {
        switch keepAwake.state {
        case .off: language.text("關閉")
        case .on(let end?): language.format("到%@", CalendarText.time(end, language: language))
        case .on(nil): language.text("一直開")
        }
    }

    private func narrow(width: CGFloat) -> some View {
        Group {
            if width >= HomeMetricCard.narrowReadingWidth {
                VStack(spacing: 4) {
                    glyph.font(.system(size: 13, weight: .semibold))
                    Text(verbatim: shortReading)
                        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(keepAwake.isOn ? .white : .white.opacity(0.6))
                        .lineLimit(1)
                        .minimumScaleFactor(HomeMetricCard.narrowScale)
                }
            } else {
                icon
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var glyph: some View {
        Image(systemName: keepAwake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer")
            .foregroundStyle(keepAwake.isOn ? tint : .white.opacity(0.55))
            .accessibilityHidden(true)
    }

    private var icon: some View {
        glyph
            .font(.system(size: 14, weight: .semibold))
            .frame(width: 27, height: 27)
            .background((keepAwake.isOn ? tint : .white).opacity(keepAwake.isOn ? 0.16 : 0.06),
                        in: RoundedRectangle(cornerRadius: 9))
    }

    private func reading(valueSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(language.text("保持喚醒"))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
            Text(verbatim: reading)
                .font(.system(size: valueSize, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(keepAwake.isOn ? .white : .white.opacity(0.6))
                .minimumScaleFactor(0.65)
        }
        .lineLimit(1)
    }

    /// The lengths as chips, as many as fit; the one that matches the current end is not marked,
    /// since the end is a time, not a length.
    private var choices: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 5) { ForEach(KeepAwake.choices.indices, id: \.self) { KeepAwakeChip(keepAwake: keepAwake, duration: KeepAwake.choices[$0], language: language) } }
            HStack(spacing: 5) { ForEach(KeepAwake.choices.prefix(3).indices, id: \.self) { KeepAwakeChip(keepAwake: keepAwake, duration: KeepAwake.choices[$0], language: language) } }
        }
    }
}

/// One length to keep awake for, shared by the Home card and the page. Only 一直開 can be marked:
/// the other lengths end at a time, which the reading already says.
struct KeepAwakeChip: View {
    @ObservedObject var keepAwake: KeepAwake
    let duration: TimeInterval?
    let language: SettingsLanguage
    /// The page's chips, the timer's size; the card's are smaller.
    var large = false

    var body: some View {
        let selected = duration == nil && keepAwake.state == .on(until: nil)
        let tint = CompactKeepAwakeButton.tint
        Button {
            keepAwake.turnOn(for: duration)
        } label: {
            Text(KeepAwake.title(duration, language: language))
                .font(.system(size: large ? 11 : 10, weight: .semibold).monospacedDigit())
                .padding(.horizontal, large ? 9 : 7)
                .frame(height: large ? 24 : 22)
                .hoverHighlight(Capsule(), tint: selected ? tint : .white, resting: selected ? 0.24 : 0.08,
                                hover: 0.1, isActive: !selected)
                .foregroundStyle(selected ? tint : .white.opacity(0.85))
                .fixedSize()
        }
        .buttonStyle(.plain)
    }
}

/// The page in App Manager: the cup, how long the Mac stays awake, every length, and a way to
/// turn it off. It reads the state and nothing else, so it adds no timer of its own.
struct NotchKeepAwakeView: View {
    @ObservedObject var keepAwake: KeepAwake
    let language: SettingsLanguage

    static let contentHeight: CGFloat = 128
    private var tint: Color { CompactKeepAwakeButton.tint }

    var body: some View {
        HStack(spacing: 18) {
            cup
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: reading)
                    .font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(keepAwake.isOn ? .white : .white.opacity(0.6))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { chips(KeepAwake.choices) }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) { chips(Array(KeepAwake.choices.prefix(3))) }
                        HStack(spacing: 6) { chips(Array(KeepAwake.choices.dropFirst(3))) }
                    }
                }
                if keepAwake.isOn {
                    Button(action: keepAwake.turnOff) {
                        Label(language.text("關閉"), systemImage: "power")
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                            .padding(.horizontal, 14)
                            .frame(height: 30)
                            .hoverHighlight(Capsule(), tint: tint, resting: 0.2, hover: 0.12)
                            .overlay { Capsule().strokeBorder(tint.opacity(0.35)) }
                            .foregroundStyle(tint)
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(language.text("選一個長度，期間螢幕不會因為閒置而睡眠。"))
                        .font(.system(size: 11))
                        .foregroundStyle(.white.opacity(0.55))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
        .foregroundStyle(.white)
    }

    private var cup: some View {
        ZStack {
            Circle().fill((keepAwake.isOn ? tint : .white).opacity(keepAwake.isOn ? 0.16 : 0.06))
            Circle().strokeBorder((keepAwake.isOn ? tint : .white).opacity(keepAwake.isOn ? 0.45 : 0.12), lineWidth: 2)
            Image(systemName: keepAwake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer")
                .font(.system(size: 32, weight: .semibold))
                .foregroundStyle(keepAwake.isOn ? tint : .white.opacity(0.55))
        }
        .frame(width: 96, height: 96)
        .accessibilityHidden(true)
    }

    /// "保持喚醒到下午3:11", "保持喚醒中" or "關閉".
    private var reading: String {
        keepAwake.status(language: language) ?? language.text("關閉")
    }

    private func chips(_ durations: [TimeInterval?]) -> some View {
        ForEach(durations.indices, id: \.self) {
            KeepAwakeChip(keepAwake: keepAwake, duration: durations[$0], language: language, large: true)
        }
    }
}
