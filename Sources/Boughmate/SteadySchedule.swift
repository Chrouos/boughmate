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
