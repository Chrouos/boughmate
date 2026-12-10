import SwiftUI

/// Fires exactly every `interval`, or once when paused. The `.animation(minimumInterval:)` schedule
/// throttles redraws but still wakes with the display, which a whole-second countdown does not need.
struct SteadySchedule: TimelineSchedule {
    let interval: TimeInterval
    let paused: Bool

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnySequence<Date> {
        if paused { return AnySequence([startDate]) }
        let interval = interval
        return AnySequence(sequence(first: startDate) { $0.addingTimeInterval(interval) })
    }
}

extension TimelineSchedule where Self == SteadySchedule {
    static func steady(every interval: TimeInterval, paused: Bool) -> SteadySchedule {
        SteadySchedule(interval: interval, paused: paused)
    }
}
