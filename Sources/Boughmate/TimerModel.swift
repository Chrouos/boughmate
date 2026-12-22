import Foundation

/// One stretch of a focus session: focus, then a short break, and a long break after every
/// `roundsPerCycle` focuses.
struct FocusRound: Equatable, Codable {
    enum Kind: String, Codable { case focus, shortBreak, longBreak }

    static let roundsPerCycle = 4

    var kind: Kind
    /// The focus this is, or the one this break follows, counted 1 through `roundsPerCycle`.
    var round: Int

    static let first = FocusRound(kind: .focus, round: 1)

    var isBreak: Bool { kind != .focus }

    /// What comes after: a break after a focus, long once the cycle is done, and the next focus
    /// after a break, back at the first after a long one.
    var next: FocusRound {
        switch kind {
        case .focus: FocusRound(kind: round >= Self.roundsPerCycle ? .longBreak : .shortBreak, round: round)
        case .shortBreak, .longBreak: FocusRound(kind: .focus, round: round % Self.roundsPerCycle + 1)
        }
    }
}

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
    /// Holding −/+ repeats after this long, a minute at a time, and past `fastHold` moves in whole
    /// five minutes, so 25 to 45 takes a moment's hold instead of twenty clicks.
    static let holdDelay: TimeInterval = 0.4
    static let fastHold: TimeInterval = 1.5

    /// The length the countdown started from; adding time lengthens it so the ring stays in range.
    var duration: TimeInterval
    var state: State = .idle
    /// The stretch of a focus session this counts down; nil for a plain timer.
    var focus: FocusRound?

    var isActive: Bool { state != .idle }
    var isRunning: Bool { if case .running = state { true } else { false } }
    var isPaused: Bool { if case .paused = state { true } else { false } }

    func remaining(at date: Date) -> TimeInterval {
        switch state {
        case .idle: duration
        // A view redrawn between ticks passes the last tick's time, which can come before the start.
        case .running(let end): min(duration, max(0, end.timeIntervalSince(date)))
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

    /// The pause before the next repeat: quick for single minutes, slower for five-minute jumps,
    /// so a hold can be released on the length it is meant to stop at.
    static func repeatInterval(heldFor: TimeInterval) -> TimeInterval {
        heldFor >= fastHold ? 0.3 : 0.1
    }

    /// The length after one step of −/+: a minute per click or repeat, and once held past
    /// `fastHold`, on to the next whole five minutes in that direction.
    static func adjusted(_ duration: TimeInterval, by direction: Int, heldFor: TimeInterval) -> TimeInterval {
        let sign: Double = direction < 0 ? -1 : 1
        guard heldFor >= fastHold else { return clamped(duration + sign * 60) }
        let five: TimeInterval = 5 * 60
        let steps = sign > 0 ? (duration / five).rounded(.down) + 1 : (duration / five).rounded(.up) - 1
        return clamped(steps * five)
    }

    static func clamped(_ seconds: TimeInterval) -> TimeInterval {
        seconds.clamped(to: durationRange)
    }

    /// "4:05" under an hour, "1:02:03" past it.
    static func clock(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        let hours = total / 3600, minutes = total / 60 % 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%d:%02d", minutes, secs)
    }

    /// The minutes a turn of the dial sets: one full turn is an hour, like a kitchen timer.
    static let minutesPerTurn: Double = 60

    /// The length after turning the dial `degrees` clockwise from `minutes`, kept unrounded so
    /// slow turns add up; the caller rounds to whole minutes for the length it sets.
    static func turned(_ minutes: Double, by degrees: Double) -> Double {
        let range = durationRange.lowerBound / 60...durationRange.upperBound / 60
        return (minutes + degrees / 360 * minutesPerTurn).clamped(to: range)
    }

    /// The badge beside the notch fits two digits: minutes left, then seconds in the last minute.
    static func badge(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        return total >= 60 ? "\(Int((Double(total) / 60).rounded(.up)))" : "\(total)"
    }
}

/// The countdown in progress and the one task that waits for its end. The panel hears only when
/// the countdown appears beside the bar, leaves it, or finishes; the views that show the time
/// observe this directly, so starting or pausing redraws them and not the whole panel.
@MainActor
final class TimerModel: ObservableObject {
    enum Mode: String { case timer, focus }

    private static let durationKey = "timer.duration"
    private static let stateKey = "timer.state"
    private static let modeKey = "timer.mode"
    private static let focusLengthKey = "timer.focusLength"
    static let defaultFocusLength: TimeInterval = 25 * 60
    static let shortBreakLength: TimeInterval = 5 * 60
    static let longBreakLength: TimeInterval = 15 * 60
    /// The finished bell pulses for a short while, then rests so it costs nothing until dismissed.
    static let alertDuration: TimeInterval = 10

    private let defaults: UserDefaults
    /// The length chosen while idle; resetting returns to it even after minutes were added.
    private var length: TimeInterval
    /// The focus length chosen while idle, kept apart from the plain timer's.
    private(set) var focusLength: TimeInterval
    /// Plain countdown or focus session; switching is offered only while idle.
    @Published private(set) var mode: Mode
    @Published private(set) var timer: CountdownTimer {
        didSet {
            guard timer != oldValue else { return }
            if timer.state == .idle {
                switch timer.focus {
                case nil where timer.duration != length:
                    length = timer.duration
                    defaults.set(length, forKey: Self.durationKey)
                case let focus? where focus.kind == .focus && timer.duration != focusLength:
                    focusLength = timer.duration
                    defaults.set(focusLength, forKey: Self.focusLengthKey)
                default: break
                }
            }
            // A countdown in progress survives a quit; an idle one only keeps its length.
            if timer.isActive, let data = try? JSONEncoder().encode(timer) {
                defaults.set(data, forKey: Self.stateKey)
            } else {
                defaults.removeObject(forKey: Self.stateKey)
            }
            if timer.state != oldValue.state {
                scheduleEnd()
                updateAlert()
            }
            if oldValue.state == .finished, timer.state != .finished { onAcknowledge?() }
            if timer.isActive != oldValue.isActive { onActiveChange?() }
        }
    }
    @Published private(set) var isAlerting = false
    /// Called once the countdown has appeared beside the bar or left it.
    var onActiveChange: (() -> Void)?
    /// Called when time is up, after the countdown has turned finished.
    var onFinish: (() -> Void)?
    /// Called when a finished countdown is cleared, restarted or moved on.
    var onAcknowledge: (() -> Void)?
    private var endTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let length = (defaults.object(forKey: Self.durationKey) as? Double).map(CountdownTimer.clamped) ?? 5 * 60
        let focusLength = (defaults.object(forKey: Self.focusLengthKey) as? Double).map(CountdownTimer.clamped)
            ?? Self.defaultFocusLength
        let mode = defaults.string(forKey: Self.modeKey).flatMap(Mode.init(rawValue:)) ?? .timer
        self.length = length
        self.focusLength = focusLength
        self.mode = mode
        let saved = defaults.data(forKey: Self.stateKey)
            .flatMap { try? JSONDecoder().decode(CountdownTimer.self, from: $0) }?
            .restored(at: .now)
        timer = saved ?? Self.idle(mode, length: length, focusLength: focusLength)
        // A countdown in progress decides the mode, so a focus session survives a relaunch as one.
        if let saved { self.mode = saved.focus == nil ? .timer : .focus }
        // A countdown restored from the last launch keeps counting toward its end date.
        scheduleEnd()
    }

    private static func idle(_ mode: Mode, length: TimeInterval, focusLength: TimeInterval) -> CountdownTimer {
        switch mode {
        case .timer: CountdownTimer(duration: length)
        case .focus: CountdownTimer(duration: focusLength, focus: .first)
        }
    }

    /// The length for the plain timer, or for a focus in focus mode.
    func setDuration(_ seconds: TimeInterval) {
        timer = CountdownTimer(duration: CountdownTimer.clamped(seconds), focus: mode == .focus ? .first : nil)
    }

    /// Switches between the plain timer and focus sessions, ending any countdown in progress.
    func setMode(_ mode: Mode) {
        guard mode != self.mode || timer.isActive else { return }
        self.mode = mode
        defaults.set(mode.rawValue, forKey: Self.modeKey)
        reset()
    }

    /// A start date in the past lets checks reach the end without waiting.
    func start(at date: Date = .now) { timer.start(at: date) }
    func pause() { timer.pause(at: .now) }
    func reset() { timer = Self.idle(mode, length: length, focusLength: focusLength) }

    /// Starts the stretch after this one: a break after a focus, the next focus after a break.
    /// Called while one is still running, it skips the rest of it.
    func advance(at date: Date = .now) {
        guard let focus = timer.focus else { return }
        let next = focus.next
        var upcoming = CountdownTimer(duration: Self.length(of: next.kind, focusLength: focusLength), focus: next)
        upcoming.start(at: date)
        timer = upcoming
    }

    /// The preset chips: short countdowns for the timer, common focus lengths for focus.
    var presets: [TimeInterval] { mode == .focus ? Self.focusPresets : CountdownTimer.presets }
    static let focusPresets: [TimeInterval] = [15 * 60, 25 * 60, 45 * 60, 50 * 60]

    static func length(of kind: FocusRound.Kind, focusLength: TimeInterval) -> TimeInterval {
        switch kind {
        case .focus: focusLength
        case .shortBreak: shortBreakLength
        case .longBreak: longBreakLength
        }
    }
    func add(_ seconds: TimeInterval) { timer.add(seconds) }
    /// One step of the length buttons before a start; `heldFor` is how long the button has been held.
    func adjust(by direction: Int, heldFor: TimeInterval = 0) {
        add(CountdownTimer.adjusted(timer.duration, by: direction, heldFor: heldFor) - timer.duration)
    }

    /// One task sleeps until the end date; nothing ticks while the countdown runs.
    private func scheduleEnd() {
        endTask?.cancel()
        endTask = nil
        guard case .running(let end) = timer.state else { return }
        endTask = Task { [weak self] in
            let delay = max(0, end.timeIntervalSinceNow)
            do { try await Task.sleep(for: .seconds(delay), clock: .continuous) } catch { return }
            guard let self, !Task.isCancelled, self.timer.state == .running(end: end) else { return }
            self.timer.state = .finished
            self.onFinish?()
        }
    }

    /// Its own task: finishing replaces the end task, which would otherwise cut the pulse short.
    private func updateAlert() {
        alertTask?.cancel()
        alertTask = nil
        guard timer.state == .finished else {
            isAlerting = false
            return
        }
        isAlerting = true
        alertTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(Self.alertDuration)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.isAlerting = false
        }
    }
}
