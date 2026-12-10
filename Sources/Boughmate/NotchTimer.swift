import SwiftUI

/// A countdown kept as an end date rather than a ticking counter, so nothing runs between
/// redraws and a sleeping Mac still finishes on time.
struct CountdownTimer: Equatable, Codable {
    enum State: Equatable, Codable {
        case idle
        case running(end: Date)
        case paused(remaining: TimeInterval)
        case finished
    }

    static let durationRange: ClosedRange<TimeInterval> = 60...(99 * 60)
    static let presets: [TimeInterval] = [60, 3 * 60, 5 * 60, 10 * 60, 25 * 60]

    /// The length the countdown started from; adding time lengthens it so the ring stays in range.
    var duration: TimeInterval
    var state: State = .idle

    var isActive: Bool { state != .idle }
    var isRunning: Bool { if case .running = state { true } else { false } }

    func remaining(at date: Date) -> TimeInterval {
        switch state {
        case .idle: duration
        case .running(let end): max(0, end.timeIntervalSince(date))
        case .paused(let remaining): remaining
        case .finished: 0
        }
    }

    func fractionLeft(at date: Date) -> Double {
        duration > 0 ? min(1, max(0, remaining(at: date) / duration)) : 0
    }

    mutating func start(at date: Date) {
        switch state {
        case .idle, .finished: state = .running(end: date.addingTimeInterval(duration))
        case .paused(let remaining): state = .running(end: date.addingTimeInterval(remaining))
        case .running: break
        }
    }

    mutating func pause(at date: Date) {
        guard case .running = state else { return }
        state = .paused(remaining: remaining(at: date))
    }

    mutating func add(_ seconds: TimeInterval) {
        switch state {
        case .idle, .finished:
            duration = Self.clamped(duration + seconds)
            state = .idle
        case .running(let end):
            duration += seconds
            state = .running(end: end.addingTimeInterval(seconds))
        case .paused(let remaining):
            duration += seconds
            state = .paused(remaining: remaining + seconds)
        }
    }

    /// A countdown read back after a relaunch: one whose end passed while the app was closed
    /// shows as finished, without a sound out of nowhere.
    func restored(at date: Date) -> Self {
        guard case .running(let end) = state, end <= date else { return self }
        var copy = self
        copy.state = .finished
        return copy
    }

    static func clamped(_ seconds: TimeInterval) -> TimeInterval {
        min(durationRange.upperBound, max(durationRange.lowerBound, seconds))
    }

    /// "4:05" under an hour, "1:02:03" past it.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        let hours = total / 3600, minutes = total / 60 % 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }

    /// The badge beside the notch fits two digits: minutes left, then seconds in the last minute.
    static func badge(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return total >= 60 ? "\(Int((Double(total) / 60).rounded(.up)))" : "\(total)"
    }
}

struct NotchTimerView: View {
    @ObservedObject var controller: NotchController
    static let contentHeight: CGFloat = 128
    static let tint = Color(red: 0.76, green: 0.69, blue: 1)
    /// The darker end of the pie's gradient, so the slice has depth instead of one flat purple.
    static let deepTint = Color(red: 0.47, green: 0.42, blue: 0.86)

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var timer: CountdownTimer { controller.timer }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1, paused: !timer.isRunning)) { context in
            let now = timer.isRunning ? context.date : .now
            HStack(spacing: 18) {
                ring(now: now)
                VStack(alignment: .leading, spacing: 10) {
                    if timer.isActive {
                        activeControls
                    } else {
                        presets
                        idleControls
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
        }
        .foregroundStyle(.white)
    }

    private func ring(now: Date) -> some View {
        let remaining = timer.remaining(at: now)
        let finished = timer.state == .finished
        return CodexUsageRing(fraction: timer.isActive ? timer.fractionLeft(at: now) : 1,
                              tint: Self.tint.opacity(timer.isRunning || !timer.isActive ? 1 : 0.5), lineWidth: 5) {
            VStack(spacing: 1) {
                if finished {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Self.tint)
                    Text(language.text("時間到"))
                        .font(.system(size: 11, weight: .semibold))
                } else {
                    Text(verbatim: CountdownTimer.clock(remaining))
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if case .paused = timer.state {
                        Text(language.text("已暫停"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
            }
            .padding(10)
        }
        .frame(width: 96, height: 96)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("計時器"))
        .accessibilityValue(finished ? language.text("時間到") : CountdownTimer.clock(remaining))
    }

    private var presets: some View {
        HStack(spacing: 6) {
            ForEach(CountdownTimer.presets, id: \.self) { seconds in
                let selected = timer.duration == seconds
                Button {
                    controller.setTimerDuration(seconds)
                } label: {
                    Text(language.format("%@ 分", "\(Int(seconds / 60))"))
                        .font(.system(size: 11, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 9)
                        .frame(height: 24)
                        .background(selected ? Self.tint.opacity(0.28) : .white.opacity(0.08), in: Capsule())
                        .foregroundStyle(selected ? Self.tint : .white.opacity(0.85))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var idleControls: some View {
        HStack(spacing: 8) {
            adjustButton("minus", label: language.text("減少 1 分鐘"), seconds: -60)
                .disabled(timer.duration <= CountdownTimer.durationRange.lowerBound)
            adjustButton("plus", label: language.text("增加 1 分鐘"), seconds: 60)
                .disabled(timer.duration >= CountdownTimer.durationRange.upperBound)
            Spacer(minLength: 4)
            primaryButton(language.text("開始"), icon: "play.fill", action: { controller.startTimer() })
        }
    }

    private var activeControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                switch timer.state {
                case .running:
                    primaryButton(language.text("暫停"), icon: "pause.fill", action: controller.pauseTimer)
                case .paused:
                    primaryButton(language.text("繼續"), icon: "play.fill", action: { controller.startTimer() })
                case .finished:
                    primaryButton(language.text("再一次"), icon: "arrow.counterclockwise", action: { controller.startTimer() })
                case .idle:
                    EmptyView()
                }
                secondaryButton(timer.state == .finished ? language.text("完成") : language.text("取消"),
                                action: controller.resetTimer)
            }
            if timer.state != .finished {
                Button {
                    controller.addTimerTime(60)
                } label: {
                    Label(language.text("增加 1 分鐘"), systemImage: "plus")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func adjustButton(_ icon: String, label: String, seconds: TimeInterval) -> some View {
        Button {
            controller.addTimerTime(seconds)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 30, height: 30)
                .background(.white.opacity(0.08), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    private func primaryButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(Self.tint.opacity(0.2), in: Capsule())
                .overlay { Capsule().strokeBorder(Self.tint.opacity(0.35)) }
                .foregroundStyle(Self.tint)
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 14)
                .frame(height: 30)
                .background(.white.opacity(0.1), in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// The countdown beside the collapsed bar: a disc whose slice shrinks clockwise as time runs
/// out, like a kitchen timer, with the minutes left on top.
struct CompactTimerBadge: View {
    let timer: CountdownTimer
    let diameter: CGFloat
    /// Pulses the finished bell.
    var animates = true
    /// False while the bar is tucked away or the screens sleep: the face then stops redrawing.
    var isVisible = true
    /// The Home card prints the time beside the pie, so its pie can go without the number.
    var showsNumber = true

    private var isPaused: Bool { if case .paused = timer.state { true } else { false } }

    var body: some View {
        // One redraw a second, with no easing in between: the badge stays on screen for the whole
        // countdown, so it must not animate frame by frame.
        TimelineView(.animation(minimumInterval: 1, paused: !timer.isRunning || !isVisible)) { context in
            let now = timer.isRunning ? context.date : .now
            let tint = NotchTimerView.tint
            // Like the record, the face sits inside a black rim so it reads against any wallpaper.
            let rim = min(6, max(2, diameter * 0.1))
            ZStack {
                if timer.state == .finished {
                    Circle().fill(tint.opacity(0.22))
                    Image(systemName: "bell.fill")
                        .font(.system(size: diameter * 0.42, weight: .semibold))
                        .foregroundStyle(tint)
                        .symbolEffect(.pulse, isActive: animates)
                } else if timer.state == .idle {
                    // Before a start there is nothing to count down: an empty dial, not a full slice.
                    Circle().fill(.white.opacity(0.05))
                    Circle().strokeBorder(tint.opacity(0.45), lineWidth: max(1.5, diameter * 0.04))
                    if showsNumber {
                        number(timer.remaining(at: now), opacity: 0.9)
                    } else {
                        Image(systemName: "timer")
                            .font(.system(size: diameter * 0.3, weight: .semibold))
                            .foregroundStyle(tint.opacity(0.8))
                    }
                } else {
                    Circle().fill(.white.opacity(0.08))
                    TimerSlice(fraction: timer.fractionLeft(at: now))
                        .fill(LinearGradient(colors: [tint.opacity(isPaused ? 0.35 : 0.8),
                                                      NotchTimerView.deepTint.opacity(isPaused ? 0.2 : 0.55)],
                                             startPoint: .top, endPoint: .bottom))
                    if showsNumber {
                        number(timer.remaining(at: now), opacity: isPaused ? 0.65 : 1)
                    }
                }
            }
            .clipShape(Circle())
            .padding(rim)
            .frame(width: diameter, height: diameter)
            .background(.black, in: Circle())
        }
    }

    private func number(_ remaining: TimeInterval, opacity: Double) -> some View {
        Text(verbatim: CountdownTimer.badge(remaining))
            .font(.system(size: diameter * 0.4, weight: .heavy, design: .rounded).monospacedDigit())
            .foregroundStyle(.white.opacity(opacity))
            .shadow(color: .black.opacity(0.7), radius: 1.5)
            .minimumScaleFactor(0.5)
    }
}

/// The part of a disc still left, starting at twelve o'clock and running clockwise.
struct TimerSlice: Shape {
    var fraction: Double

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        var path = Path()
        guard fraction > 0 else { return path }
        guard fraction < 1 else { return Path(ellipseIn: rect) }
        // The slice that remains ends at twelve o'clock, so the gap grows clockwise from there.
        let end = Angle.degrees(-90)
        let start = Angle.degrees(-90 - 360 * fraction)
        path.move(to: center)
        path.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// The Home card, drawn like the metric cards beside it: an icon tile, a small title and a large
/// reading, with a thin gauge or bar for the time left. Every size but the smallest can set the
/// length before a start; the smallest opens the Timer page when clicked.
struct HomeTimerCard: View {
    @ObservedObject var controller: NotchController
    let card: HomeLayout.Card
    var interactive = true

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var timer: CountdownTimer { controller.timer }
    private var tint: Color { NotchTimerView.tint }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            TimelineView(.animation(minimumInterval: 1, paused: !timer.isRunning)) { context in
                let now = timer.isRunning ? context.date : .now
                Group {
                    if card.height >= 2, size.height >= 96 {
                        if card.width >= 3 { large(now: now, width: size.width) } else { tall(now: now, width: size.width) }
                    } else if card.width >= 3 {
                        HStack(spacing: 10) {
                            icon
                            reading(now: now, valueSize: card.width >= 5 ? 17 : 15)
                            Spacer(minLength: 4)
                            controls(size: 24, width: size.width - 130)
                        }
                    } else {
                        HStack(spacing: 7) {
                            icon
                            reading(now: now, valueSize: 15)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
        .onTapGesture { controller.open(.timer) }
        // In the gallery and while editing, clicks and drags belong to the grid, not the card.
        .allowsHitTesting(interactive)
        .accessibilityAction(named: Text(language.text("計時器"))) { controller.open(.timer) }
    }

    // MARK: Layouts

    private func tall(now: Date, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                icon
                Spacer(minLength: 0)
                gauge(now: now).frame(width: 26, height: 26)
            }
            Spacer(minLength: 0)
            reading(now: now, valueSize: card.height >= 3 ? 28 : 24)
            // A narrow card keeps the two buttons that matter; one more minute waits for a wider one.
            controls(size: 24, width: width, extraMinute: false)
        }
        .padding(.vertical, 9)
    }

    private func large(now: Date, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                icon
                VStack(alignment: .leading, spacing: 1) {
                    Text(language.text("計時器"))
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                    if !stateLabel.isEmpty {
                        Text(stateLabel)
                            .font(.system(size: 9))
                            .foregroundStyle(.secondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 6)
                value(now: now, size: card.height >= 3 ? 26 : 22)
            }
            meter(now: now)
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                controls(size: 26, width: width)
                if !timer.isActive && width >= 300 && card.height >= 3 || !timer.isActive && width >= 380 {
                    Spacer(minLength: 4)
                    presets
                }
            }
        }
        .padding(.vertical, 9)
    }

    // MARK: Pieces

    private var icon: some View {
        Image(systemName: timer.state == .finished ? "bell.fill" : "timer")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 27, height: 27)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityHidden(true)
    }

    private func reading(now: Date, valueSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(language.text("計時器"))
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
            value(now: now, size: valueSize)
        }
        .lineLimit(1)
    }

    private func value(now: Date, size: CGFloat) -> some View {
        let finished = timer.state == .finished
        let text = finished ? language.text("時間到") : CountdownTimer.clock(timer.remaining(at: now))
        return Text(verbatim: text)
            .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(finished ? tint : .white.opacity(isPaused ? 0.6 : 1))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityLabel(language.text("計時器"))
            .accessibilityValue(text)
    }

    private var isPaused: Bool { if case .paused = timer.state { true } else { false } }

    private var stateLabel: String {
        switch timer.state {
        case .idle: ""
        case .running: language.text("計時中")
        case .paused: language.text("已暫停")
        case .finished: language.text("已結束")
        }
    }

    private func fraction(now: Date) -> Double { timer.isActive ? timer.fractionLeft(at: now) : 1 }

    /// The thin ring of the tall metric cards, showing the time left.
    private func gauge(now: Date) -> some View {
        ZStack {
            // Quiet like the memory card's ring, so the reading stays the first thing seen.
            Circle().stroke(.white.opacity(0.08), lineWidth: 2.5)
            Circle()
                .trim(from: 0, to: fraction(now: now))
                .stroke(tint.opacity(timer.isRunning ? 0.7 : 0.35), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(2)
        .accessibilityHidden(true)
    }

    private func meter(now: Date) -> some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(tint.opacity(timer.isRunning ? 1 : 0.5).gradient)
                    .frame(width: max(6, geometry.size.width * fraction(now: now)))
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }

    /// The buttons that fit in `width`, most important first: start or pause, then the length
    /// before a start, or cancel and one more minute while running.
    @ViewBuilder
    private func controls(size: CGFloat, width: CGFloat, extraMinute: Bool = true) -> some View {
        let spacing: CGFloat = 5
        let fits = { (count: Int) in CGFloat(count) * size + CGFloat(count - 1) * spacing <= width }
        HStack(spacing: spacing) {
            switch timer.state {
            case .idle:
                if fits(3) {
                    button("minus", label: language.text("減少 1 分鐘"), size: size) { controller.addTimerTime(-60) }
                        .disabled(timer.duration <= CountdownTimer.durationRange.lowerBound)
                    button("plus", label: language.text("增加 1 分鐘"), size: size) { controller.addTimerTime(60) }
                        .disabled(timer.duration >= CountdownTimer.durationRange.upperBound)
                }
                if fits(1) {
                    button("play.fill", label: language.text("開始"), size: size, primary: true) { controller.startTimer() }
                }
            case .running, .paused:
                if fits(1) {
                    let running = timer.isRunning
                    button(running ? "pause.fill" : "play.fill", label: language.text(running ? "暫停" : "繼續"),
                           size: size, primary: true) {
                        if running { controller.pauseTimer() } else { controller.startTimer() }
                    }
                }
                if fits(2) {
                    button("xmark", label: language.text("取消"), size: size) { controller.resetTimer() }
                }
                if extraMinute && fits(3) {
                    button("goforward.plus", label: language.text("增加 1 分鐘"), size: size) { controller.addTimerTime(60) }
                }
            case .finished:
                if fits(1) {
                    button("arrow.counterclockwise", label: language.text("再一次"), size: size, primary: true) {
                        controller.startTimer()
                    }
                }
                if fits(2) {
                    button("checkmark", label: language.text("完成"), size: size) { controller.resetTimer() }
                }
            }
        }
    }

    private var presets: some View {
        HStack(spacing: 4) {
            ForEach(CountdownTimer.presets, id: \.self) { seconds in
                let selected = timer.duration == seconds
                Button {
                    controller.setTimerDuration(seconds)
                } label: {
                    Text(language.format("%@ 分", "\(Int(seconds / 60))"))
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 6)
                        .frame(height: 20)
                        .background(selected ? tint.opacity(0.2) : .white.opacity(0.07), in: Capsule())
                        .foregroundStyle(selected ? tint : .white.opacity(0.75))
                }
                .buttonStyle(.plain)
            }
        }
        .fixedSize()
    }

    private func button(_ icon: String, label: String, size: CGFloat, primary: Bool = false,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.4, weight: .bold))
                .frame(width: size, height: size)
                .background(primary ? tint.opacity(0.2) : .white.opacity(0.08), in: Circle())
                .foregroundStyle(primary ? tint : .white.opacity(0.8))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}
