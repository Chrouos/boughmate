import Foundation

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

/// The countdown in progress and the one task that waits for its end. The panel hears only when
/// the countdown appears beside the bar, leaves it, or finishes; the views that show the time
/// observe this directly, so starting or pausing redraws them and not the whole panel.
@MainActor
final class TimerModel: ObservableObject {
    private static let durationKey = "timer.duration"
    private static let stateKey = "timer.state"
    /// The finished bell pulses for a short while, then rests so it costs nothing until dismissed.
    static let alertDuration: TimeInterval = 10

    private let defaults: UserDefaults
    /// The length chosen while idle; resetting returns to it even after minutes were added.
    private var length: TimeInterval
    @Published private(set) var timer: CountdownTimer {
        didSet {
            guard timer != oldValue else { return }
            if timer.state == .idle, timer.duration != length {
                length = timer.duration
                defaults.set(length, forKey: Self.durationKey)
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
            if timer.isActive != oldValue.isActive { onActiveChange?() }
        }
    }
    @Published private(set) var isAlerting = false
    /// Called once the countdown has appeared beside the bar or left it.
    var onActiveChange: (() -> Void)?
    /// Called when time is up, after the countdown has turned finished.
    var onFinish: (() -> Void)?
    private var endTask: Task<Void, Never>?
    private var alertTask: Task<Void, Never>?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let length = (defaults.object(forKey: Self.durationKey) as? Double).map(CountdownTimer.clamped) ?? 5 * 60
        self.length = length
        timer = defaults.data(forKey: Self.stateKey)
            .flatMap { try? JSONDecoder().decode(CountdownTimer.self, from: $0) }?
            .restored(at: .now) ?? CountdownTimer(duration: length)
        // A countdown restored from the last launch keeps counting toward its end date.
        scheduleEnd()
    }

    func setDuration(_ seconds: TimeInterval) {
        timer = CountdownTimer(duration: CountdownTimer.clamped(seconds))
    }

    /// A start date in the past lets checks reach the end without waiting.
    func start(at date: Date = .now) { timer.start(at: date) }
    func pause() { timer.pause(at: .now) }
    func reset() { timer = CountdownTimer(duration: length) }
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
