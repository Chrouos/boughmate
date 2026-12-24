import Foundation

/// The agenda rules behind the Calendar page and Home card, and the meeting links found in an
/// event. EventKit itself is not touched, so the check needs no calendar access.
@main
enum CalendarCheck {
    @MainActor
    static func main() {
        let calendar = Calendar.current
        let today = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: .now)!
        func event(_ id: String, _ startMinutes: Double, _ endMinutes: Double) -> CalendarEvent {
            CalendarEvent(id: id, title: id, start: today + startMinutes * 60, end: today + endMinutes * 60)
        }

        precondition(CalendarAgenda().focus(at: today) == nil, "no events, no focus")

        // Back to back: standup 9:00–9:30, review 9:30–10:30, lunch at 12:00.
        let standup = event("standup", 0, 30)
        let review = event("review", 30, 90)
        let lunch = event("lunch", 180, 240)
        let day = CalendarAgenda(events: [lunch, review, standup])
        precondition(day.events.map(\.id) == ["standup", "review", "lunch"], "events are kept in start order")
        precondition(day.focus(at: today - 600)?.id == "standup", "before the day starts, the first event leads")
        precondition(day.focus(at: today + 10 * 60)?.id == "standup", "an event in progress leads")
        precondition(day.focus(at: today + 26 * 60)?.id == "review",
                     "the next meeting leads in the five minutes before it starts")
        precondition(day.later(at: today + 26 * 60, limit: 3).map(\.id) == ["standup", "lunch"],
                     "the event still under way stays in the list")
        precondition(day.focus(at: today + 30 * 60)?.id == "review", "an event that ended is dropped")
        precondition(day.focus(at: today + 100 * 60)?.id == "lunch", "a gap leads to the next event")
        precondition(day.focus(at: today + 240 * 60) == nil, "after the last event there is nothing to show")
        precondition(day.later(at: today - 600, limit: 1).map(\.id) == ["review"], "the list keeps to its limit")

        // Overlapping: a long focus block, with a call that starts inside it.
        let block = event("block", 0, 180)
        let call = event("call", 60, 90)
        let overlap = CalendarAgenda(events: [block, call])
        precondition(overlap.focus(at: today + 70 * 60)?.id == "call", "the event that began last leads")
        precondition(overlap.focus(at: today + 100 * 60)?.id == "block", "the long block leads again once the call ends")

        // Across midnight.
        let late = event("late", 14 * 60, 16 * 60)
        let tomorrow = event("tomorrow", 24 * 60, 25 * 60)
        precondition(CalendarAgenda(events: [late]).focus(at: today + 15.5 * 60 * 60)?.id == "late",
                     "an event past midnight still counts as in progress")
        let english = SettingsLanguage.english
        precondition(CalendarText.start(tomorrow, now: today, language: english).hasPrefix("Tomorrow "),
                     "an event tomorrow says so")
        precondition(!CalendarText.start(late, now: today + 15.5 * 60 * 60, language: english).hasPrefix("Tomorrow"),
                     "an event under way shows its start time without the day")

        // Further out: the weekday within a week, then the date.
        let inThreeDays = event("soon", 3 * 24 * 60, 3 * 24 * 60 + 30)
        let weekday = inThreeDays.start.formatted(Date.FormatStyle(locale: english.locale).weekday(.abbreviated))
        precondition(CalendarText.start(inThreeDays, now: today, language: english).hasPrefix(weekday + " "),
                     "an event later this week shows its weekday")
        let inTwentyDays = event("later", 20 * 24 * 60, 20 * 24 * 60 + 30)
        let date = inTwentyDays.start.formatted(Date.FormatStyle(locale: english.locale).month(.abbreviated).day())
        precondition(CalendarText.start(inTwentyDays, now: today, language: english).hasPrefix(date + " "),
                     "an event weeks away shows its date")
        precondition(CalendarText.headline(inTwentyDays, now: today, language: english) == "in 20 days",
                     "the reading counts the days to an event further out")
        precondition(CalendarText.headline(tomorrow, now: today, language: english) == "Tomorrow")

        // All-day events: listed under their day, leading only on a day without a timed event, never reminded of.
        let midnightToday = calendar.startOfDay(for: today)
        func allDay(_ id: String, _ day: Int, length: Int = 1) -> CalendarEvent {
            let start = calendar.date(byAdding: .day, value: day, to: midnightToday)!
            return CalendarEvent(id: id, title: id, start: start,
                                 end: calendar.date(byAdding: .day, value: length, to: start)! - 1, isAllDay: true)
        }
        let tomorrowMidnight = calendar.date(byAdding: .day, value: 1, to: midnightToday)!
        let trip = allDay("trip", -1, length: 3)
        let birthday = allDay("birthday", 1)
        let mixed = CalendarAgenda(events: [birthday, trip, lunch, tomorrow])
        precondition(mixed.timed.map(\.id) == ["lunch", "tomorrow"], "only timed events count down")
        precondition(mixed.focus(at: today)?.id == "lunch", "a timed event leads over an all-day one on the same day")
        precondition(mixed.focus(at: today + 241 * 60)?.id == "trip", "today's all-day event leads over a meeting tomorrow")
        let bill = allDay("bill", 0), singing = allDay("singing", 2), solstice = allDay("solstice", 6)
        let opening = event("opening", 6 * 24 * 60 + 540, 6 * 24 * 60 + 600)
        let quiet = CalendarAgenda(events: [opening, solstice, singing, bill])
        precondition(quiet.focus(at: today)?.id == "bill" &&
                     quiet.later(at: today, limit: 3).map(\.id) == ["singing", "solstice", "opening"],
                     "the nearest day leads, and the rest follow in date order")
        precondition(quiet.focus(at: today + 24 * 60 * 60)?.id == "singing", "the next all-day event leads before a later meeting")
        let pastMidnight = event("pastMidnight", 15 * 60 + 2, 16 * 60)
        precondition(CalendarAgenda(events: [bill, pastMidnight]).focus(at: pastMidnight.start - 240)?.id == "pastMidnight",
                     "a meeting about to start leads even on the next day")
        precondition(CalendarText.headline(bill, now: today, language: english) == "Today" &&
                     CalendarText.range(bill, now: today, language: english) == "All Day" &&
                     CalendarText.shortHeadline(bill, now: today, language: english) == "Today" &&
                     CalendarText.headline(singing, now: today, language: english) == "in 2 days",
                     "an all-day event reads by its day, not by hours")
        precondition(CalendarText.headline(birthday, now: tomorrowMidnight - 30, language: english) == "Tomorrow" &&
                     CalendarText.range(birthday, now: today, language: english) == "All Day",
                     "an all-day event does not count down to midnight")
        precondition(MeetingReminder.event(in: CalendarAgenda(events: [allDay("holiday", 0)]), at: midnightToday + 60, lead: 0) == nil,
                     "an all-day event is not reminded of")
        precondition(mixed.lines(at: today, limit: 10) == [
            .day(midnightToday, isFree: false), .event(trip),
            .day(tomorrowMidnight, isFree: false), .event(birthday), .event(tomorrow)
        ], "events after the focus are grouped by day, a trip under way under today")
        precondition(mixed.lines(at: today, limit: 3) == [.day(midnightToday, isFree: false), .event(trip)],
                     "a heading is not left at the bottom alone")
        precondition(CalendarAgenda(events: [tomorrow]).lines(at: today, limit: 10).first == .day(midnightToday, isFree: true),
                     "a free today says so")
        precondition(CalendarAgenda(events: [lunch]).lines(at: today, limit: 10).isEmpty,
                     "today is not called free while the focus is on it")
        precondition(CalendarText.start(birthday, now: today, language: english) == "Tomorrow" &&
                     CalendarText.start(trip, now: today, language: english) == "All Day",
                     "an all-day event gives its day, or All Day today")

        // The search looks two weeks ahead first, then a month at a time, up to a year, without gaps.
        let windows = CalendarModel.searchWindows(from: today)
        let midnight = calendar.startOfDay(for: today)
        precondition(windows.first?.start == midnight &&
                     windows.first?.end == calendar.date(byAdding: .day, value: 14, to: midnight),
                     "the first window is the coming two weeks")
        precondition(zip(windows, windows.dropFirst()).allSatisfy { $0.end == $1.start }, "the windows meet end to start")
        precondition(windows.last?.end == calendar.date(byAdding: .day, value: 366, to: midnight),
                     "the search stops a year out")

        // Readings.
        precondition(CalendarText.headline(standup, now: today + 10 * 60, language: english) == "20m left")
        precondition(CalendarText.headline(standup, now: today + 29.5 * 60, language: english) == "1m left",
                     "the last seconds read as a minute")
        precondition(CalendarText.headline(review, now: today + 10 * 60, language: english) == "in 20m")
        precondition(CalendarText.headline(review, now: today + 29.5 * 60, language: english) == "Starting")
        precondition(CalendarText.headline(lunch, now: today, language: english) == "in 3h",
                     "an event later today counts down in hours")
        precondition(CalendarText.duration(80 * 60, language: english) == "1h 20m")
        precondition(CalendarText.duration(80 * 60, language: .traditionalChinese) == "1小時 20分鐘" ||
                     CalendarText.duration(80 * 60, language: .traditionalChinese) == "1小時20分鐘")
        precondition(CalendarText.title(CalendarEvent(id: "x", title: "", start: today, end: today + 60),
                                        language: .traditionalChinese) == "未命名活動")

        // Meeting links.
        let zoom = MeetingLink.find(in: [nil, "Room 4", "Join: https://us02web.zoom.us/j/123?pwd=abc\nAgenda: https://docs.example.com/a"])
        precondition(zoom?.provider == "Zoom" && zoom?.url.host() == "us02web.zoom.us", "a Zoom link in the notes is found")
        let meet = MeetingLink.find(in: ["https://meet.google.com/abc-defg-hij", "https://zoom.us/j/1"])
        precondition(meet?.provider == "Google Meet", "the event URL comes before the notes")
        precondition(MeetingLink.find(in: ["https://teams.microsoft.com/l/meetup-join/19%3a"])?.provider == "Microsoft Teams")
        precondition(MeetingLink.find(in: ["See https://docs.example.com/agenda", "Conference room B"]) == nil,
                     "other links are not a way to join")
        precondition(MeetingLink.find(in: ["https://notzoom.us.example.com/j/1"]) == nil,
                     "a host only matches the service's own domain")

        // The reminder beside the collapsed bar, with the standup at 9:00, review at 9:30, lunch at 12:00.
        let five: TimeInterval = 5 * 60
        precondition(MeetingReminder.event(in: day, at: today - 6 * 60, lead: five) == nil, "nothing shows six minutes before")
        precondition(MeetingReminder.event(in: day, at: today - 5 * 60, lead: five)?.id == "standup", "the badge appears five minutes before")
        precondition(MeetingReminder.minutesLeft(until: standup.start, at: today - 5 * 60) == 5 &&
                     MeetingReminder.minutesLeft(until: standup.start, at: today - 30) == 1 &&
                     MeetingReminder.minutesLeft(until: standup.start, at: today) == nil,
                     "the badge counts whole minutes, rounded up, then shows the glyph once under way")
        precondition(MeetingReminder.event(in: day, at: today + 4 * 60, lead: five)?.id == "standup", "it stays while the event is new")
        precondition(MeetingReminder.event(in: day, at: today + 5 * 60, lead: five) == nil, "it leaves five minutes after the start")
        precondition(MeetingReminder.event(in: day, at: today + 26 * 60, lead: five)?.id == "review",
                     "the next meeting takes the badge over the one under way")
        let short = event("short", 0, 2)
        precondition(MeetingReminder.event(in: CalendarAgenda(events: [short]), at: today + 3 * 60, lead: five) == nil,
                     "an event that has ended leaves early")
        precondition(MeetingReminder.nextChange(in: day, after: today - 60 * 60, lead: five) == today - 5 * 60,
                     "the first wake is five minutes before the next start")
        precondition(MeetingReminder.nextChange(in: day, after: today - 5 * 60, lead: five) == today,
                     "while counting down, the next wake is the start, when another event can take over")
        precondition(MeetingReminder.nextChange(in: day, after: today, lead: five) == today + 5 * 60,
                     "once under way, the next wake is when the badge leaves")
        precondition(MeetingReminder.nextChange(in: day, after: today + 5 * 60, lead: five) == today + 25 * 60)
        precondition(MeetingReminder.nextChange(in: day, after: today + 185 * 60, lead: five) == nil, "after the last event nothing is scheduled")

        // Two events at the same time: the one to join leads, though the other ends first.
        var call10 = event("client call", 0, 60)
        call10.meeting = MeetingLink.find(in: ["https://zoom.us/j/123456789"])
        precondition(call10.meeting != nil)
        let clash = CalendarAgenda(events: [event("focus block", 0, 30), call10])
        precondition(MeetingReminder.event(in: clash, at: today - 60, lead: five)?.id == "client call" &&
                     MeetingReminder.event(in: clash, at: today + 60, lead: five)?.id == "client call" &&
                     clash.focus(at: today - 60)?.id == "client call",
                     "an event with a meeting link is not hidden by one that starts with it")

        // A meeting three minutes after another is still announced before it starts.
        let close = CalendarAgenda(events: [event("first", 0, 60), event("second", 3, 60)])
        var moment = today - 10 * 60
        var announced: [String] = []
        while let next = MeetingReminder.nextChange(in: close, after: moment, lead: five) {
            moment = next
            if let due = MeetingReminder.event(in: close, at: moment, lead: five), !announced.contains(due.id),
               MeetingReminder.alerts(due, at: moment) { announced.append(due.id) }
        }
        precondition(announced == ["first", "second"], "waking only when told to, both meetings are announced")

        // The next read waits for the last timed event, not for an all-day one that outlasts it.
        precondition(CalendarModel.reloadDate(for: [standup, allDay("trip", 3)], now: today) == standup.end)
        precondition(CalendarModel.reloadDate(for: [allDay("trip", 3)], now: today) == allDay("trip", 3).end)
        precondition(CalendarModel.reloadDate(for: [standup], now: standup.end) == nil)

        // Other leads from Settings.
        precondition(MeetingReminder.event(in: day, at: today - 15 * 60, lead: 15 * 60)?.id == "standup",
                     "a longer lead shows the badge earlier")
        precondition(MeetingReminder.nextChange(in: day, after: today - 60 * 60, lead: 15 * 60) == today - 15 * 60)
        precondition(MeetingReminder.event(in: day, at: today - 1, lead: 0) == nil &&
                     MeetingReminder.event(in: day, at: today, lead: 0)?.id == "standup",
                     "a reminder at the start shows as the event begins")
        precondition(MeetingReminder.alerts(standup, at: today) && MeetingReminder.alerts(standup, at: today + 59) &&
                     !MeetingReminder.alerts(standup, at: today + 60),
                     "the banner still comes just after the start, not once the event is under way")
        precondition(MeetingReminder.leadChoices.contains(MeetingReminder.defaultLeadMinutes))
        precondition(CalendarModel.showURL(for: CalendarEvent(id: "x", title: "", start: today, end: today + 60,
                                                              eventIdentifier: "ABC:123"))?.absoluteString
                     == "ical://ekevent/ABC:123?method=show&options=more", "an event opens in Calendar by its identifier")

        // One occurrence of a series is named by its start too: in UTC, or for an all-day event by
        // its local date, whatever the Mac's own calendar and time zone.
        let taipei = TimeZone(identifier: "Asia/Taipei")!
        var weekly = CalendarEvent(id: "x", title: "", start: Date(timeIntervalSince1970: 1_798_131_600),
                                   end: Date(timeIntervalSince1970: 1_798_135_200),
                                   eventIdentifier: "ABC:123", itemIdentifier: "ITEM-1", repeats: true)
        precondition(CalendarModel.showURL(for: weekly, timeZone: taipei)?.absoluteString
                     == "ical://ekevent/20261224T170000Z/ITEM-1?method=show&options=more",
                     "a repeating event opens on the occurrence clicked")
        weekly = CalendarEvent(id: "x", title: "", start: Date(timeIntervalSince1970: 1_798_128_000),
                               end: Date(timeIntervalSince1970: 1_798_214_399),
                               eventIdentifier: "ABC:123", itemIdentifier: "ITEM-1", repeats: true, isAllDay: true)
        precondition(CalendarModel.showURL(for: weekly, timeZone: taipei)?.absoluteString
                     == "ical://ekevent/20261225T000000Z/ITEM-1?method=show&options=more",
                     "a repeating all-day event keeps its local date")

        // A timed event over several days names the days its times are on.
        func clock(_ date: Date) -> String { CalendarText.time(date, language: english) }
        func monthDay(_ date: Date) -> String {
            date.formatted(Date.FormatStyle(locale: english.locale).month(.abbreviated).day())
        }
        func range(_ event: CalendarEvent, daysLater: Int = 0) -> String {
            CalendarText.range(event, now: calendar.date(byAdding: .day, value: daysLater, to: today)! + 60, language: english)
        }
        let retreatEnd = calendar.date(byAdding: .day, value: 3, to: today)! + 2 * 60 * 60
        let retreat = CalendarEvent(id: "retreat", title: "retreat", start: today, end: retreatEnd)
        let endWeekday = retreatEnd.formatted(Date.FormatStyle(locale: english.locale).weekday(.abbreviated))
        precondition(range(retreat) == "\(clock(today)) – \(endWeekday) \(clock(retreatEnd))", "the end names its day")
        precondition(range(retreat, daysLater: 2) == "\(monthDay(today)) \(clock(today)) – Tomorrow \(clock(retreatEnd))",
                     "once under way, the start names an earlier day")
        precondition(range(retreat, daysLater: 3) == "\(monthDay(today)) \(clock(today)) – Today \(clock(retreatEnd))",
                     "on the last day, the end says today")
        precondition(range(retreat, daysLater: -20) ==
                     "\(monthDay(today)) \(clock(today)) – \(monthDay(retreatEnd)) \(clock(retreatEnd))",
                     "further out, both ends give their dates")
        precondition(CalendarText.briefStart(retreat, now: retreatEnd - 60, language: english) == monthDay(today) &&
                     CalendarText.briefStart(late, now: late.end - 60, language: english) == clock(late.start),
                     "in a tight space, an event that began days ago gives its day rather than its time")
        precondition(range(late) == "\(clock(late.start)) – \(clock(late.end))" &&
                     CalendarText.range(late, now: late.end - 60, language: english) == "\(clock(late.start)) – \(clock(late.end))",
                     "an event that only runs past midnight keeps its times alone")

        checkReminderAnnouncesOnce()

        // Settings lists calendars by account, and keeps two accounts of one name apart.
        let accounts = CalendarSource.grouped([
            CalendarSource(id: "3", title: "Work", accountID: "b", account: "iCloud"),
            CalendarSource(id: "2", title: "Work", accountID: "a", account: "Exchange"),
            CalendarSource(id: "1", title: "Home", accountID: "b", account: "iCloud"),
            CalendarSource(id: "4", title: "Home", accountID: "c", account: "iCloud")
        ])
        precondition(accounts.map(\.id) == ["a", "b", "c"] && accounts[1].calendars.map(\.id) == ["1", "3"])

        print("Calendar checks passed")
    }

    /// An event is announced once, even when another takes the badge from it for a while.
    @MainActor
    private static func checkReminderAnnouncesOnce() {
        let suite = "Boughmate.check." + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for event in AlertEvent.allCases { defaults.set(AlertSound.none.rawValue, forKey: event.defaultsKey) }
        let key = "calendar.remindedEvent"
        func event(_ id: String, in minutes: Double) -> CalendarEvent {
            CalendarEvent(id: id, title: id, start: .now + minutes * 60, end: .now + (minutes + 30) * 60)
        }
        let a = event("a", in: 4), b = event("b", in: 3)
        let controller = NotchController(defaults: defaults)
        /// Whether showing these events brings up a new banner, which is then put away.
        func announces(_ events: [CalendarEvent], on controller: NotchController) -> Bool {
            controller.calendarModel.showSample(CalendarAgenda(events: events))
            defer { controller.dismissMeetingBanner() }
            return controller.meetingBanner != nil
        }
        precondition(announces([a], on: controller) && announces([a, b], on: controller), "each event is announced")
        precondition(!announces([a], on: controller) && controller.meetingReminder?.id == "a",
                     "an event that leads again is not announced again")
        precondition(!announces([b], on: NotchController(defaults: defaults)), "nor after a relaunch")

        for index in 0..<25 { _ = announces([event("\(index)", in: 2)], on: controller) }
        precondition(defaults.stringArray(forKey: key) == (5..<25).map(String.init), "only the last twenty are kept")

        // Earlier versions kept a single ID as a string.
        defaults.set("a", forKey: key)
        let updated = NotchController(defaults: defaults)
        precondition(!announces([a], on: updated) && announces([b], on: updated) && defaults.stringArray(forKey: key) == ["a", "b"],
                     "the ID kept by an earlier version still counts")
    }
}
