import AppKit
import SwiftUI

struct NotchTimerView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject private var countdown: TimerModel

    init(controller: NotchController) {
        self.controller = controller
        countdown = controller.countdown
    }

    static let contentHeight: CGFloat = 128
    static let tint = Color(red: 0.76, green: 0.69, blue: 1)
    /// The darker end of the pie's gradient, so the slice has depth instead of one flat purple.
    static let deepTint = Color(red: 0.47, green: 0.42, blue: 0.86)
    /// Breaks in a focus session turn sky blue, so a glance tells rest from work, and the break
    /// is not mistaken for Codex's mint beside it.
    static let breakTint = Color(red: 0.55, green: 0.8, blue: 1)
    static let deepBreakTint = Color(red: 0.24, green: 0.48, blue: 0.82)

    static func tint(for timer: CountdownTimer) -> Color { timer.focus?.isBreak == true ? breakTint : tint }
    static func deepTint(for timer: CountdownTimer) -> Color { timer.focus?.isBreak == true ? deepBreakTint : deepTint }

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var timer: CountdownTimer { countdown.timer }
    private var tint: Color { Self.tint(for: timer) }

    var body: some View {
        TimelineView(.steady(every: 1, paused: !timer.isRunning)) { context in
            let now = timer.isRunning ? context.date : .now
            HStack(spacing: 18) {
                if timer.isActive {
                    ring(now: now)
                } else {
                    TimerDial(countdown: countdown, language: language)
                }
                VStack(alignment: .leading, spacing: 10) {
                    if timer.isActive {
                        if timer.focus != nil { FocusProgress(timer: timer, language: language) }
                        activeControls
                    } else {
                        TimerModePicker(countdown: countdown, language: language)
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
        let ended = Self.endedTitle(timer, language: language)
        return CodexUsageRing(fraction: timer.fractionLeft(at: now),
                              tint: tint.opacity(timer.isRunning ? 1 : 0.5), lineWidth: 5) {
            VStack(spacing: 1) {
                if finished {
                    Image(systemName: "bell.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(tint)
                    Text(ended)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                } else {
                    Text(verbatim: CountdownTimer.clock(remaining))
                        .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if timer.isPaused {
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
        .accessibilityLabel(timer.focus.map { Self.phaseTitle($0.kind, language: language) } ?? language.text("計時器"))
        .accessibilityValue(finished ? ended : CountdownTimer.clock(remaining))
    }

    /// The word for a stretch of a focus session.
    static func phaseTitle(_ kind: FocusRound.Kind, language: SettingsLanguage) -> String {
        switch kind {
        case .focus: language.text("專注")
        case .shortBreak: language.text("短休息")
        case .longBreak: language.text("長休息")
        }
    }

    /// What the ring says once time is up.
    static func endedTitle(_ timer: CountdownTimer, language: SettingsLanguage) -> String {
        switch timer.focus?.kind {
        case nil: language.text("時間到")
        case .focus: language.text("專注完成")
        case .shortBreak, .longBreak: language.text("休息結束")
        }
    }

    /// The button that moves a finished focus session on: rest after a focus, focus after a rest.
    static func nextTitle(_ focus: FocusRound, language: SettingsLanguage) -> String {
        language.text(focus.isBreak ? "開始專注" : "開始休息")
    }

    static func nextIcon(_ focus: FocusRound) -> String {
        focus.isBreak ? "brain.head.profile" : "cup.and.saucer.fill"
    }

    /// The time left in words, for the menu and VoiceOver.
    static func remainingTitle(_ timer: CountdownTimer, at now: Date, language: SettingsLanguage) -> String {
        let remaining = CountdownTimer.clock(timer.remaining(at: now))
        guard let focus = timer.focus else {
            return language.format(timer.isPaused ? "計時器已暫停，剩餘 %@" : "計時器剩餘 %@", remaining)
        }
        return language.format(timer.isPaused ? "%@已暫停，剩餘 %@" : "%@剩餘 %@",
                               phaseTitle(focus.kind, language: language), remaining)
    }

    private var presets: some View {
        TimerPresetChips(countdown: countdown, language: language)
    }

    private var idleControls: some View {
        HStack(spacing: 8) {
            primaryButton(language.text("開始"), icon: "play.fill", action: { countdown.start() })
        }
    }

    /// One more minute joins the row when it fits, and otherwise moves under it.
    private var activeControls: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                mainControls
                extraMinute
            }
            .fixedSize()
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) { mainControls }
                extraMinute
            }
        }
    }

    @ViewBuilder
    private var mainControls: some View {
        switch timer.state {
        case .running:
            primaryButton(language.text("暫停"), icon: "pause.fill", action: countdown.pause)
        case .paused:
            primaryButton(language.text("繼續"), icon: "play.fill", action: { countdown.start() })
        case .finished:
            if let focus = timer.focus {
                primaryButton(Self.nextTitle(focus, language: language),
                              icon: NotchTimerView.nextIcon(focus),
                              tint: focus.next.isBreak ? Self.breakTint : Self.tint) {
                    countdown.advance()
                }
            } else {
                primaryButton(language.text("再一次"), icon: "arrow.counterclockwise", action: { countdown.start() })
            }
        case .idle:
            EmptyView()
        }
        secondaryButton(language.text(timer.focus != nil ? "結束" : timer.state == .finished ? "完成" : "取消"),
                        action: countdown.reset)
    }

    @ViewBuilder
    private var extraMinute: some View {
        if timer.focus != nil, timer.state != .finished {
            secondaryButton(language.text("跳過"), icon: "forward.end.fill") { countdown.advance() }
        } else if timer.state != .finished {
            secondaryButton(language.text("增加 1 分鐘"), icon: "plus") { countdown.add(60) }
        }
    }

    private func primaryButton(_ title: String, icon: String, tint: Color? = nil,
                               action: @escaping () -> Void) -> some View {
        let tint = tint ?? self.tint
        return Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
                .padding(.horizontal, 14)
                .frame(height: 30)
                .hoverHighlight(Capsule(), tint: tint, resting: 0.2, hover: 0.12)
                .overlay { Capsule().strokeBorder(tint.opacity(0.35)) }
                .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }

    private func secondaryButton(_ title: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Group {
                if let icon {
                    Label(title, systemImage: icon)
                } else {
                    Text(title)
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(height: 30)
            .hoverHighlight(Capsule(), resting: 0.1)
        }
        .buttonStyle(.plain)
    }
}

/// Plain countdown or focus session, offered before a start.
struct TimerModePicker: View {
    @ObservedObject var countdown: TimerModel
    let language: SettingsLanguage

    var body: some View {
        HStack(spacing: 2) {
            option(.timer, title: language.text("計時器"), icon: "timer")
            option(.focus, title: language.text("專注"), icon: "brain.head.profile")
        }
        .padding(2)
        .background(.white.opacity(0.07), in: Capsule())
        .fixedSize()
    }

    private func option(_ mode: TimerModel.Mode, title: String, icon: String) -> some View {
        let selected = countdown.mode == mode
        return Button {
            countdown.setMode(mode)
        } label: {
            Label(title, systemImage: icon)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 9)
                .frame(height: 20)
                .hoverHighlight(Capsule(), tint: selected ? NotchTimerView.tint : .white,
                                resting: selected ? 0.22 : 0, hover: 0.1, isActive: !selected)
                .foregroundStyle(selected ? NotchTimerView.tint : .white.opacity(0.7))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Where a focus session stands: the stretch under way and one dot per focus of the cycle.
struct FocusProgress: View {
    let timer: CountdownTimer
    let language: SettingsLanguage

    var body: some View {
        if let focus = timer.focus {
            HStack(spacing: 8) {
                Text(NotchTimerView.phaseTitle(focus.kind, language: language))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(NotchTimerView.tint(for: timer))
                HStack(spacing: 4) {
                    ForEach(1...FocusRound.roundsPerCycle, id: \.self) { round in
                        Circle()
                            .fill(fill(round, focus: focus))
                            .frame(width: 6, height: 6)
                    }
                }
                .accessibilityHidden(true)
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue(language.format("第 %@/%@ 輪", "\(focus.round)", "\(FocusRound.roundsPerCycle)"))
        }
    }

    /// Done focuses are filled, the one under way is half bright, the rest are empty.
    private func fill(_ round: Int, focus: FocusRound) -> Color {
        let done = round < focus.round || round == focus.round && (focus.isBreak || timer.state == .finished)
        if done { return NotchTimerView.tint }
        return round == focus.round ? NotchTimerView.tint.opacity(0.45) : .white.opacity(0.15)
    }
}

/// The length before a start, set on the ring like a kitchen timer: a click on the ring sets the
/// length there, a drag along it turns the knob under the pointer, a full turn is an hour, and a
/// wheel or trackpad scroll steps a minute. Past an hour the first lap stays as a dim ring under
/// the second. The middle shows the length and does not react, so it cannot swing the dial.
struct TimerDial: View {
    @ObservedObject var countdown: TimerModel
    let language: SettingsLanguage
    var diameter: CGFloat = 96

    /// The unrounded length during a drag, so slow turns add up to whole minutes.
    private var turning = State<Double?>(wrappedValue: nil)
    private var lastAngle = State<Double?>(wrappedValue: nil)
    /// The pointer is over the ring, which then thickens to say it can be grabbed.
    private var isHovering = State(wrappedValue: false)

    private static let lineWidth: CGFloat = 5
    private static let hoverLineWidth: CGFloat = 9
    /// How far from the ring's line a press still lands on it.
    private static let reach: CGFloat = 12

    // Written out: the private drag state would otherwise make the memberwise initializer private.
    init(countdown: TimerModel, language: SettingsLanguage, diameter: CGFloat = 96) {
        self.countdown = countdown
        self.language = language
        self.diameter = diameter
    }

    private var radius: CGFloat { (diameter - Self.lineWidth) / 2 }
    private var center: CGPoint { CGPoint(x: diameter / 2, y: diameter / 2) }

    var body: some View {
        let duration = countdown.timer.duration
        let laps = duration / 60 / CountdownTimer.minutesPerTurn
        let lap = laps > 1 ? laps - 1 : laps
        let tint = NotchTimerView.tint
        let active = isHovering.wrappedValue || turning.wrappedValue != nil
        let width = active ? Self.hoverLineWidth : Self.lineWidth
        ZStack {
            Circle().stroke(.white.opacity(active ? 0.18 : 0.1), lineWidth: width)
            if laps > 1 { Circle().stroke(tint.opacity(0.35), lineWidth: width) }
            Circle()
                .trim(from: 0, to: min(lap, 1))
                .stroke(tint, style: StrokeStyle(lineWidth: width, lineCap: .round))
                .rotationEffect(.degrees(-90))
            ForEach(0..<12, id: \.self) { mark in
                Capsule()
                    .fill(.white.opacity(mark % 3 == 0 ? 0.45 : 0.2))
                    .frame(width: 1.5, height: mark % 3 == 0 ? 6 : 4)
                    .offset(y: -(radius - 11))
                    .rotationEffect(.degrees(Double(mark) * 30))
            }
            Circle()
                .fill(.white)
                .frame(width: active ? 15 : 12, height: active ? 15 : 12)
                .shadow(color: .black.opacity(0.5), radius: 1.5)
                .offset(y: -radius)
                .rotationEffect(.degrees(Self.knobAngle(duration)))
            VStack(spacing: 0) {
                Text(verbatim: CountdownTimer.clock(duration))
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if countdown.mode == .focus {
                    Text(language.text("專注"))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
            }
            .padding(16)
        }
        .padding(Self.lineWidth / 2)
        .frame(width: diameter, height: diameter)
        .animation(.easeOut(duration: 0.15), value: active)
        .contentShape(Circle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let point): isHovering.wrappedValue = onRing(point)
            case .ended: isHovering.wrappedValue = false
            }
        }
        .gesture(drag)
        .background(TimerDialWheel { countdown.adjust(by: $0) })
        .help(language.text("點圓環設定時間，或按住圓環轉動；也可以捲動調整。一圈是 60 分鐘"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(language.text("計時長度"))
        .accessibilityValue(CountdownTimer.clock(duration))
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: countdown.adjust(by: 1)
            case .decrement: countdown.adjust(by: -1)
            @unknown default: break
            }
        }
    }

    private func onRing(_ point: CGPoint) -> Bool {
        abs(hypot(point.x - center.x, point.y - center.y) - radius) <= Self.reach
    }

    /// A press on the ring sets the length where it landed; moving on turns the knob under the
    /// pointer. A press off the ring does nothing for the whole drag.
    private var drag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                var turning = turning.wrappedValue
                var lastAngle = lastAngle.wrappedValue
                defer {
                    self.turning.wrappedValue = turning
                    self.lastAngle.wrappedValue = lastAngle
                }
                let angle = Self.angle(of: value.location, around: center)
                let minutes: Double
                if let current = turning {
                    // Near the middle the angle swings wildly with each point, so it only steers there.
                    guard hypot(value.location.x - center.x, value.location.y - center.y) > 10 else {
                        lastAngle = nil
                        return
                    }
                    guard let last = lastAngle else {
                        lastAngle = angle
                        return
                    }
                    var delta = angle - last
                    if delta > 180 { delta -= 360 } else if delta < -180 { delta += 360 }
                    minutes = CountdownTimer.turned(current, by: delta)
                } else {
                    guard onRing(value.startLocation) else { return }
                    minutes = Self.minutes(at: Self.angle(of: value.startLocation, around: center),
                                           from: countdown.timer.duration)
                }
                lastAngle = angle
                turning = minutes
                let whole = minutes.rounded() * 60
                guard whole != countdown.timer.duration else { return }
                countdown.setDuration(whole)
                // A soft tick on every five minutes, felt on a Force Touch trackpad.
                if Int(minutes.rounded()) % 5 == 0 {
                    NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                }
            }
            .onEnded { _ in
                turning.wrappedValue = nil
                lastAngle.wrappedValue = nil
            }
    }

    /// The length a press at `angle` sets, on the lap the knob is on: past an hour, the second.
    static func minutes(at angle: Double, from duration: TimeInterval) -> Double {
        let lapStart = duration / 60 > CountdownTimer.minutesPerTurn ? CountdownTimer.minutesPerTurn : 0
        return CountdownTimer.turned(lapStart + angle / 360 * CountdownTimer.minutesPerTurn, by: 0)
    }

    /// Where the knob sits on its lap, in degrees clockwise from twelve o'clock.
    static func knobAngle(_ duration: TimeInterval) -> Double {
        let laps = duration / 60 / CountdownTimer.minutesPerTurn
        return (laps > 1 ? laps - 1 : laps).truncatingRemainder(dividingBy: 1) * 360
    }

    /// Degrees clockwise from twelve o'clock.
    static func angle(of point: CGPoint, around center: CGPoint) -> Double {
        let degrees = atan2(point.x - center.x, center.y - point.y) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }
}

/// Wheel and trackpad scrolls over the dial, a minute a step. It listens for the panel's scroll
/// events while on screen, like the Home gallery, so clicks and drags still reach the dial.
private struct TimerDialWheel: NSViewRepresentable {
    let onStep: (Int) -> Void

    func makeNSView(context: Context) -> WheelView { WheelView() }
    func updateNSView(_ view: WheelView, context: Context) { view.onStep = onStep }
    static func dismantleNSView(_ view: WheelView, coordinator: ()) { view.removeMonitor() }

    final class WheelView: NSView {
        var onStep: ((Int) -> Void)?
        private var monitor: Any?
        /// Trackpad points not yet worth a minute.
        private var pending: CGFloat = 0
        private static let pointsPerStep: CGFloat = 14

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                self?.handle(event) == true ? nil : event
            }
        }

        func removeMonitor() {
            guard let monitor else { return }
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }

        private func handle(_ event: NSEvent) -> Bool {
            guard let window, event.window === window,
                  bounds.contains(convert(event.locationInWindow, from: nil)) else { return false }
            // Up or away adds time whichever way the user has scrolling set.
            let delta = event.isDirectionInvertedFromDevice ? -event.scrollingDeltaY : event.scrollingDeltaY
            if event.hasPreciseScrollingDeltas {
                // The glide after the fingers lift would keep changing the length, so only the
                // fingers' own movement counts.
                guard event.momentumPhase.isEmpty else { return true }
                if event.phase == .began { pending = 0 }
                pending += delta
                while abs(pending) >= Self.pointsPerStep {
                    onStep?(pending > 0 ? 1 : -1)
                    pending -= pending > 0 ? Self.pointsPerStep : -Self.pointsPerStep
                }
            } else if delta != 0 {
                onStep?(delta > 0 ? 1 : -1)
            }
            return true
        }
    }
}

/// The badge beside the collapsed bar as a button. It observes the countdown itself, so the
/// panel redraws only when the badge appears or leaves. The face and its spoken label redraw
/// together, so the label never lags the face.
struct CompactTimerButton: View {
    @ObservedObject var countdown: TimerModel
    let language: SettingsLanguage
    let diameter: CGFloat
    /// False when Reduce Motion is on or motion is off in Boughmate.
    let allowsMotion: Bool
    /// False while the bar is tucked away or the screens sleep: the face then stops redrawing.
    let isVisible: Bool
    let action: () -> Void

    /// About once per degree of the slice and on each minute; a still face while paused or hidden.
    private var schedule: CountdownSchedule {
        let timer = countdown.timer
        guard case .running(let end) = timer.state, isVisible else { return CountdownSchedule(end: nil, step: 1) }
        return CountdownSchedule(end: end, step: CountdownSchedule.step(for: timer.duration))
    }

    var body: some View {
        // Redraws in steps with no easing in between: the badge stays on screen for the whole
        // countdown, so it must not animate frame by frame.
        TimelineView(schedule) { context in
            let timer = countdown.timer
            let now = timer.isRunning ? context.date : .now
            Button(action: action) {
                CompactTimerBadge(timer: timer, now: now, diameter: diameter,
                                  animates: countdown.isAlerting && allowsMotion)
                    .contentShape(Circle())
            }
            .accessibilityLabel(label(timer, at: now))
        }
    }

    private func label(_ timer: CountdownTimer, at now: Date) -> String {
        guard timer.state == .finished else { return NotchTimerView.remainingTitle(timer, at: now, language: language) }
        return timer.focus == nil ? language.text("計時器時間到，展開計時器")
            : language.format("%@，展開計時器", NotchTimerView.endedTitle(timer, language: language))
    }
}

/// The countdown beside the collapsed bar: a disc whose slice shrinks clockwise as time runs
/// out, like a kitchen timer, with the minutes left on top.
struct CompactTimerBadge: View {
    let timer: CountdownTimer
    let now: Date
    let diameter: CGFloat
    /// Pulses the finished bell.
    var animates = true

    var body: some View {
        let tint = NotchTimerView.tint(for: timer)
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
                number(timer.remaining(at: now), opacity: 0.9)
            } else {
                Circle().fill(.white.opacity(0.08))
                TimerSlice(fraction: timer.fractionLeft(at: now))
                    .fill(LinearGradient(colors: [tint.opacity(timer.isPaused ? 0.35 : 0.8),
                                                  NotchTimerView.deepTint(for: timer).opacity(timer.isPaused ? 0.2 : 0.55)],
                                         startPoint: .top, endPoint: .bottom))
                number(timer.remaining(at: now), opacity: timer.isPaused ? 0.65 : 1)
            }
        }
        .clipShape(Circle())
        .padding(rim)
        .frame(width: diameter, height: diameter)
        .background(.black, in: Circle())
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
/// length before a start. A click outside the buttons opens the Timer page.
struct HomeTimerCard: View {
    @ObservedObject var controller: NotchController
    @ObservedObject private var countdown: TimerModel
    let card: HomeLayout.Card
    var interactive = true

    init(controller: NotchController, card: HomeLayout.Card, interactive: Bool = true) {
        self.controller = controller
        countdown = controller.countdown
        self.card = card
        self.interactive = interactive
    }

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var timer: CountdownTimer { countdown.timer }
    private var tint: Color { NotchTimerView.tint(for: timer) }
    private var title: String {
        timer.focus.map { NotchTimerView.phaseTitle($0.kind, language: language) } ?? language.text("計時器")
    }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            TimelineView(.steady(every: 1, paused: !timer.isRunning)) { context in
                let now = timer.isRunning ? context.date : .now
                Group {
                    if card.width == 1 {
                        narrow(now: now, width: size.width)
                    } else if card.height >= 2, size.height >= 96 {
                        if card.width >= 3 { large(now: now, width: size.width) } else { tall(now: now, width: size.width) }
                    } else if card.width >= 3 {
                        HStack(spacing: 10) {
                            icon
                            reading(now: now, valueSize: card.width >= 5 ? 17 : 15)
                            Spacer(minLength: 4)
                            controls(size: 24, width: size.width - 130)
                        }
                    } else {
                        // Two columns: start or pause beside the reading when it fits.
                        HStack(spacing: 7) {
                            icon
                            reading(now: now, valueSize: 15)
                            Spacer(minLength: 2)
                            controls(size: 24, width: size.width - 80, extraMinute: false)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
        // In the gallery and while editing, clicks and drags belong to the grid, not the card.
        // Home opens the Timer page on a click outside the buttons.
        .allowsHitTesting(interactive)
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

    /// One column: the glyph over the time left, centred, and start or pause on taller cards. The
    /// time shrinks beside the edit buttons; the icon alone only when even that is too narrow.
    private func narrow(now: Date, width: CGFloat) -> some View {
        Group {
            if width >= HomeMetricCard.narrowReadingWidth {
            VStack(spacing: 4) {
                Image(systemName: timer.state == .finished ? "bell.fill" : "timer")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                value(now: now, size: 15).minimumScaleFactor(HomeMetricCard.narrowScale)
                if card.height >= 2 {
                    controls(size: 24, width: width, extraMinute: false)
                        .padding(.top, 4)
                }
            }
            } else {
                icon
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func large(now: Date, width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                icon
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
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
            Text(title)
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
            value(now: now, size: valueSize)
        }
        .lineLimit(1)
    }

    private func value(now: Date, size: CGFloat) -> some View {
        let finished = timer.state == .finished
        let text = finished ? NotchTimerView.endedTitle(timer, language: language) : CountdownTimer.clock(timer.remaining(at: now))
        return Text(verbatim: text)
            .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(finished ? tint : .white.opacity(timer.isPaused ? 0.6 : 1))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityLabel(title)
            .accessibilityValue(text)
    }

    private var stateLabel: String {
        if let focus = timer.focus, timer.isActive {
            return language.format("第 %@/%@ 輪", "\(focus.round)", "\(FocusRound.roundsPerCycle)")
        }
        return switch timer.state {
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
                    TimerAdjustButton(countdown: countdown, direction: -1, language: language, size: size)
                    TimerAdjustButton(countdown: countdown, direction: 1, language: language, size: size)
                }
                if fits(1) {
                    button("play.fill", label: language.text("開始"), size: size, primary: true) { countdown.start() }
                }
            case .running, .paused:
                if fits(1) {
                    let running = timer.isRunning
                    button(running ? "pause.fill" : "play.fill", label: language.text(running ? "暫停" : "繼續"),
                           size: size, primary: true) {
                        if running { countdown.pause() } else { countdown.start() }
                    }
                }
                if fits(2) {
                    button("xmark", label: language.text(timer.focus == nil ? "取消" : "結束"), size: size) { countdown.reset() }
                }
                if extraMinute && fits(3) {
                    if timer.focus != nil {
                        button("forward.end.fill", label: language.text("跳過"), size: size) { countdown.advance() }
                    } else {
                        button("goforward.plus", label: language.text("增加 1 分鐘"), size: size) { countdown.add(60) }
                    }
                }
            case .finished:
                if fits(1) {
                    if let focus = timer.focus {
                        button(NotchTimerView.nextIcon(focus),
                               label: NotchTimerView.nextTitle(focus, language: language), size: size, primary: true) {
                            countdown.advance()
                        }
                    } else {
                        button("arrow.counterclockwise", label: language.text("再一次"), size: size, primary: true) {
                            countdown.start()
                        }
                    }
                }
                if fits(2) {
                    button("checkmark", label: language.text(timer.focus == nil ? "完成" : "結束"), size: size) {
                        countdown.reset()
                    }
                }
            }
        }
    }

    private var presets: some View {
        TimerPresetChips(countdown: countdown, language: language, compact: true)
    }

    private func button(_ icon: String, label: String, size: CGFloat, primary: Bool = false,
                        action: @escaping () -> Void) -> some View {
        TimerIconButton(icon: icon, label: label, size: size, primary: primary, action: action)
    }
}

/// The preset lengths as chips, shared by the timer page and the Home card.
struct TimerPresetChips: View {
    @ObservedObject var countdown: TimerModel
    let language: SettingsLanguage
    /// Smaller chips for the Home card.
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 4 : 6) {
            ForEach(countdown.presets, id: \.self) { seconds in
                let selected = countdown.timer.duration == seconds
                Button {
                    countdown.setDuration(seconds)
                } label: {
                    Text(language.format("%@ 分", "\(Int(seconds / 60))"))
                        .font(.system(size: compact ? 10 : 11, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, compact ? 6 : 9)
                        .frame(height: compact ? 20 : 24)
                        .hoverHighlight(Capsule(), tint: selected ? NotchTimerView.tint : .white,
                                        resting: selected ? 0.24 : 0.08, hover: 0.1, isActive: !selected)
                        .foregroundStyle(selected ? NotchTimerView.tint : .white.opacity(0.8))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .fixedSize()
    }
}

/// A round icon button, shared by the timer page and the Home card. The primary one carries the tint.
struct TimerIconButton: View {
    let icon: String
    let label: String
    let size: CGFloat
    var primary = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Self.face(icon: icon, size: size, primary: primary)
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }

    static func face(icon: String, size: CGFloat, primary: Bool) -> some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.4, weight: .bold))
            .frame(width: size, height: size)
            .hoverHighlight(Circle(), tint: primary ? NotchTimerView.tint : .white, resting: primary ? 0.2 : 0.08)
            .foregroundStyle(primary ? NotchTimerView.tint : .white.opacity(0.8))
    }
}

/// −/+ for the length before a start. A click or VoiceOver changes one minute; held, it repeats.
struct TimerAdjustButton: View {
    @ObservedObject var countdown: TimerModel
    let direction: Int
    let language: SettingsLanguage
    let size: CGFloat

    var body: some View {
        let label = language.text(direction < 0 ? "減少 1 分鐘" : "增加 1 分鐘")
        let duration = countdown.timer.duration
        RepeatButton { heldFor in
            countdown.adjust(by: direction, heldFor: heldFor)
        } label: {
            TimerIconButton.face(icon: direction < 0 ? "minus" : "plus", size: size, primary: false)
        }
        .disabled(direction < 0 ? duration <= CountdownTimer.durationRange.lowerBound
                  : duration >= CountdownTimer.durationRange.upperBound)
        .help(language.format("%@，按住可連續調整", label))
        .accessibilityLabel(label)
    }
}

/// A button that acts once per click and keeps acting while held: after `holdDelay`, then at
/// `repeatInterval`, told how long it has been held. Keyboard and VoiceOver activation act once.
/// The repeat stops on release, when the button is disabled, and when it leaves the screen.
struct RepeatButton<Label: View>: View {
    let action: (_ heldFor: TimeInterval) -> Void
    let label: Label

    @Environment(\.isEnabled) private var isEnabled
    private var repeating = State<Task<Void, Never>?>(wrappedValue: nil)
    /// Set once a hold has acted, so its release does not count as one more click.
    private var didRepeat = State(wrappedValue: false)

    init(action: @escaping (_ heldFor: TimeInterval) -> Void, @ViewBuilder label: () -> Label) {
        self.action = action
        self.label = label()
    }

    var body: some View {
        Button {
            if didRepeat.wrappedValue {
                didRepeat.wrappedValue = false
            } else {
                action(0)
            }
        } label: {
            label
        }
        .buttonStyle(PressReportingStyle { pressed in pressed ? begin() : end() })
        .onChange(of: isEnabled) { _, enabled in if !enabled { end() } }
        .onDisappear(perform: end)
    }

    private func begin() {
        end()
        didRepeat.wrappedValue = false
        let started = ContinuousClock.now
        let action = action
        let didRepeat = didRepeat
        repeating.wrappedValue = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(CountdownTimer.holdDelay)) } catch { return }
            while !Task.isCancelled {
                didRepeat.wrappedValue = true
                let elapsed = started.duration(to: .now)
                let held = Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
                action(held)
                do { try await Task.sleep(for: .seconds(CountdownTimer.repeatInterval(heldFor: held))) } catch { return }
            }
        }
    }

    private func end() {
        repeating.wrappedValue?.cancel()
        repeating.wrappedValue = nil
        // A release inside the button runs its action within the same mouse-up event, whichever
        // order SwiftUI reports the two in; clearing on the next turn of the main queue lets that
        // action skip, while a release outside, which has no action, cannot leave the flag set.
        guard didRepeat.wrappedValue else { return }
        let didRepeat = didRepeat
        DispatchQueue.main.async { didRepeat.wrappedValue = false }
    }
}

/// Plain like `.plain`, and reports presses so a held button can repeat.
private struct PressReportingStyle: ButtonStyle {
    let onPress: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.7 : 1)
            .onChange(of: configuration.isPressed) { _, pressed in onPress(pressed) }
    }
}
