import SwiftUI

/// Fires exactly every `interval`, or once when paused. The `.animation(minimumInterval:)` schedule
/// throttles redraws but still wakes with the display, which a whole-second countdown does not need.
/// With an anchor, the entries after the first fall on whole intervals from it, so a countdown to a
/// date changes exactly when its reading does.
struct SteadySchedule: TimelineSchedule {
    let interval: TimeInterval
    let paused: Bool
    var anchor: Date?

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        if paused { return AnySequence([startDate]) }
        let interval = interval
        guard let anchor else {
            return AnySequence(sequence(first: startDate) { $0.addingTimeInterval(interval) })
        }
        let steps = (startDate.timeIntervalSince(anchor) / interval).rounded(.down) + 1
        let aligned = anchor.addingTimeInterval(steps * interval)
        return AnySequence(sequence(first: startDate) { $0 == startDate ? aligned : $0.addingTimeInterval(interval) })
    }
}

extension TimelineSchedule where Self == SteadySchedule {
    static func steady(every interval: TimeInterval, paused: Bool, anchor: Date? = nil) -> SteadySchedule {
        SteadySchedule(interval: interval, paused: paused, anchor: anchor)
    }
}

/// Redraws for a countdown badge that shows whole minutes: about once per degree of the slice,
/// on steps that divide a minute and count back from the end, so the minute changes on time;
/// every second in the last minute, when the badge shows seconds.
struct CountdownSchedule: TimelineSchedule {
    /// Nil while paused or hidden: the face then stays still.
    let end: Date?
    let step: TimeInterval

    /// The longest step, among those that divide a minute, that turns the slice at most a degree.
    static func step(for duration: TimeInterval) -> TimeInterval {
        let degree = duration / 360
        return [60, 30, 20, 15, 12, 10, 6, 5, 4, 3, 2].first { $0 <= degree } ?? 1
    }

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        guard let end else { return AnySequence([startDate]) }
        let step = step
        return AnySequence(sequence(first: startDate) { date in
            let left = end.timeIntervalSince(date)
            guard left > 0 else { return nil }
            let interval = left > 60 ? step : 1
            // The next whole step before the end, counted back from it.
            let next = end.addingTimeInterval(-((left / interval).rounded(.up) - 1) * interval)
            return next > date ? next : next.addingTimeInterval(interval)
        })
    }
}
