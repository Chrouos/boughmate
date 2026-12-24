import AppKit
import EventKit
import SwiftUI

/// One event, copied out of EventKit so the views and checks never hold an `EKEvent`.
struct CalendarEvent: Equatable, Identifiable {
    /// Repeating events share an EventKit identifier, so the start keeps each occurrence apart.
    let id: String
    let title: String
    let start: Date
    let end: Date
    var color: Color = .white
    var meeting: MeetingLink?
    /// EventKit's identifier, which Calendar uses to show the event.
    var eventIdentifier: String?
    /// EventKit's calendar item identifier, which Calendar pairs with a date to show one occurrence.
    var itemIdentifier: String?
    /// One of a series, including an occurrence edited on its own.
    var repeats = false
    /// All-day events have no start time, so they never count down or remind, and lead only on a
    /// day without a timed event.
    var isAllDay = false

    func isInProgress(at now: Date) -> Bool { start <= now && now < end }

    /// A timed event over 24 hours long, whose times alone would read as a single day. One that
    /// only runs past midnight is clear without its days.
    var spansDays: Bool {
        !isAllDay && end.timeIntervalSince(start) > 24 * 60 * 60 && !Calendar.current.isDate(start, inSameDayAs: end)
    }
}

/// The events still ahead, and the one the page and the Home card lead with.
struct CalendarAgenda: Equatable {
    /// Timed and all-day events in start order.
    let events: [CalendarEvent]
    /// The timed events only: the ones that can count down and be reminded of.
    let timed: [CalendarEvent]

    /// An event this close to its start leads even over the one in progress, so a meeting is not
    /// hidden behind a long block of focus time.
    static let soon: TimeInterval = 5 * 60

    init(events: [CalendarEvent] = []) {
        // Of two events that start together, the one to join comes first, so it is the one reminded of.
        self.events = events.sorted {
            ($0.start, $0.meeting == nil ? 1 : 0, $0.end, $0.id) < ($1.start, $1.meeting == nil ? 1 : 0, $1.end, $1.id)
        }
        timed = self.events.filter { !$0.isAllDay }
    }

    func remaining(at now: Date) -> [CalendarEvent] { events.filter { $0.end > now } }

    /// The event on the nearest day. A timed event leads over an all-day one on the same day, and
    /// always once it is under way or about to start, even just past midnight.
    func focus(at now: Date, calendar: Calendar = .current) -> CalendarEvent? {
        let timed = timedFocus(at: now)
        guard let allDay = remaining(at: now).first(where: \.isAllDay) else { return timed }
        guard let timed else { return allDay }
        if timed.start.timeIntervalSince(now) <= Self.soon { return timed }
        let day = calendar.startOfDay(for: max(allDay.start, now))
        return calendar.startOfDay(for: timed.start) <= day ? timed : allDay
    }

    /// An event starting within five minutes, else the one in progress that began last, else the
    /// next to start.
    private func timedFocus(at now: Date) -> CalendarEvent? {
        let ahead = timed.filter { $0.end > now }
        let upcoming = ahead.filter { $0.start > now }
        if let next = upcoming.first, next.start.timeIntervalSince(now) <= Self.soon { return next }
        if let current = ahead.filter({ $0.start <= now }).max(by: { $0.start < $1.start }) { return current }
        return upcoming.first
    }

    /// The events after the focus, for the list beside it; one in progress stays listed while an
    /// upcoming meeting leads.
    func later(at now: Date, limit: Int) -> [CalendarEvent] {
        let focus = focus(at: now)
        return Array(remaining(at: now).filter { $0.id != focus?.id }.prefix(limit))
    }

    /// One line of the list beside the focus: a day's heading, or an event under it.
    enum Line: Equatable {
        /// `isFree` marks today with nothing left on it, so the heading says so.
        case day(Date, isFree: Bool)
        case event(CalendarEvent)
    }

    /// The events after the focus grouped by day, at most `limit` lines in all. Today comes first
    /// even when free, so the list answers whether anything is left today; a heading is never
    /// left at the bottom without an event under it.
    func lines(at now: Date, limit: Int, calendar: Calendar = .current) -> [Line] {
        guard limit > 0 else { return [] }
        let today = calendar.startOfDay(for: now)
        let ahead = remaining(at: now)
        let focus = focus(at: now)
        var lines: [Line] = []
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: today),
           !ahead.contains(where: { $0.start < tomorrow }) {
            lines.append(.day(today, isFree: true))
        }
        var current: Date?
        // Events under way since an earlier day are listed under today.
        for event in ahead where event.id != focus?.id {
            let day = max(calendar.startOfDay(for: event.start), today)
            if day != current {
                lines.append(.day(day, isFree: false))
                current = day
            }
            lines.append(.event(event))
        }
        var shown = Array(lines.prefix(limit))
        if case .day(_, false) = shown.last { shown.removeLast() }
        return shown
    }
}

/// The reminder beside the collapsed bar: from the chosen lead before an event starts until five
/// minutes after, or until it ends if that comes first. Kept apart from EventKit so the timing can
/// be checked on its own.
enum MeetingReminder {
    /// The leads offered in Settings, in minutes; 0 reminds as the event starts.
    static let leadChoices = [0, 1, 5, 10, 15, 30]
    static let defaultLeadMinutes = 5
    static let linger: TimeInterval = 5 * 60
    /// The banner and chime still come this long after the start, so a reminder at the start is
    /// not lost to a wake-up a moment late; an event further under way stays quiet.
    static let lateAlert: TimeInterval = 60

    static func window(_ event: CalendarEvent, lead: TimeInterval) -> DateInterval {
        let start = event.start - lead
        return DateInterval(start: start, end: max(start, min(event.start + linger, event.end)))
    }

    /// The event to remind of: the next to start, else the one that began last.
    static func event(in agenda: CalendarAgenda, at now: Date, lead: TimeInterval) -> CalendarEvent? {
        let shown = agenda.timed.filter { window($0, lead: lead).start <= now && now < window($0, lead: lead).end }
        return shown.filter { $0.start > now }.min { $0.start < $1.start }
            ?? shown.max { $0.start < $1.start }
    }

    /// Whole minutes until the start, rounded up so the last minute reads 1; nil once it has begun.
    static func minutesLeft(until start: Date, at now: Date) -> Int? {
        guard start > now else { return nil }
        return Int((start.timeIntervalSince(now) / 60).rounded(.up))
    }

    /// The next moment the reminder can change: an event coming within the lead of its start,
    /// starting, which lets the next one take over, or leaving. Nothing is checked in between.
    static func nextChange(in agenda: CalendarAgenda, after now: Date, lead: TimeInterval) -> Date? {
        agenda.timed.flatMap { [window($0, lead: lead).start, $0.start, window($0, lead: lead).end] }.filter { $0 > now }.min()
    }

    /// Whether a reminder appearing now is new enough to chime and show the banner.
    static func alerts(_ event: CalendarEvent, at now: Date) -> Bool {
        now < event.start + lateAlert
    }
}

/// A link to join an online meeting, found in an event's URL, location or notes.
struct MeetingLink: Equatable {
    let url: URL
    /// The service name, shown on the join button's tooltip and read by VoiceOver.
    let provider: String

    private static let providers: [(host: String, name: String)] = [
        ("zoom.us", "Zoom"), ("zoomgov.com", "Zoom"), ("meet.google.com", "Google Meet"),
        ("teams.microsoft.com", "Microsoft Teams"), ("teams.live.com", "Microsoft Teams"),
        ("webex.com", "Webex"), ("facetime.apple.com", "FaceTime"), ("whereby.com", "Whereby"),
        ("meet.jit.si", "Jitsi Meet"), ("chime.aws", "Amazon Chime"), ("gotomeeting.com", "GoTo Meeting")
    ]

    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    /// The first link to a known meeting service, checking each text in order. Other links, such
    /// as an agenda document, are not treated as a way to join.
    static func find(in texts: [String?]) -> MeetingLink? {
        guard let detector else { return nil }
        for text in texts.compactMap({ $0 }) where !text.isEmpty {
            let range = NSRange(text.startIndex..., in: text)
            for match in detector.matches(in: text, range: range) {
                guard let url = match.url, url.scheme == "https" || url.scheme == "http",
                      let host = url.host()?.lowercased() else { continue }
                if let provider = providers.first(where: { host == $0.host || host.hasSuffix("." + $0.host) }) {
                    return MeetingLink(url: url, provider: provider.name)
                }
            }
        }
        return nil
    }
}

enum CalendarAccess: Equatable {
    case notDetermined
    /// Denied, restricted, or write-only: reading events needs full access.
    case denied
    case granted
}

/// A calendar to show or hide in Settings, copied out of EventKit like `CalendarEvent`.
struct CalendarSource: Equatable, Identifiable {
    /// EventKit's calendar identifier.
    let id: String
    let title: String
    /// The account it belongs to, such as iCloud, since two accounts may each have a "Work".
    let accountID: String
    let account: String
    var color: Color = .white

    struct Account: Equatable, Identifiable {
        let id: String
        let title: String
        let calendars: [CalendarSource]
    }

    /// The calendars by account, both in the order of their names.
    static func grouped(_ calendars: [CalendarSource]) -> [Account] {
        func inOrder(_ a: (String, String), _ b: (String, String)) -> Bool {
            let order = a.0.localizedStandardCompare(b.0)
            return order == .orderedSame ? a.1 < b.1 : order == .orderedAscending
        }
        return Dictionary(grouping: calendars, by: \.accountID).map { id, calendars in
            Account(id: id, title: calendars[0].account,
                    calendars: calendars.sorted { inOrder(($0.title, $0.id), ($1.title, $1.id)) })
        }
        .sorted { inOrder(($0.title, $0.id), ($1.title, $1.id)) }
    }
}

/// The coming two weeks of events from the Calendar app's accounts, or further out until a timed
/// event turns up. Nothing is read until a view showing the calendar appears; from then
/// on the events reload when EventKit reports a change, the Mac wakes, the day turns, the time zone
/// changes or the last event read has ended.
@MainActor
final class CalendarModel: ObservableObject {
    @Published private(set) var access: CalendarAccess {
        didSet { if access != oldValue { onChange?() } }
    }
    @Published private(set) var agenda = CalendarAgenda() {
        didSet { if agenda != oldValue { onChange?() } }
    }
    /// Called after the access or the events change, so the reminder can reschedule.
    var onChange: (() -> Void)?
    @Published private(set) var isRequesting = false
    /// Every calendar that can be read, hidden or not, for the list in Settings.
    @Published private(set) var calendars: [CalendarSource] = []
    /// The calendars turned off in Settings. The hidden ones are kept rather than the shown ones,
    /// so a calendar added later appears without a visit to Settings.
    @Published private(set) var hiddenCalendars: Set<String>

    /// Nothing is listed because of the choice in Settings, not because the year is free.
    var hidesEveryCalendar: Bool {
        !calendars.isEmpty && calendars.allSatisfy { hiddenCalendars.contains($0.id) }
    }

    private static let hiddenCalendarsKey = "calendar.hidden"
    private let defaults: UserDefaults
    private var store: EKEventStore?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var reloadTask: Task<Void, Never>?
    /// Set by `showSample(_:)`, so screenshots keep their events instead of reading EventKit.
    private var isSample = false

    init(defaults: UserDefaults) {
        self.defaults = defaults
        hiddenCalendars = Set(defaults.stringArray(forKey: Self.hiddenCalendarsKey) ?? [])
        access = Self.currentAccess()
    }

    static func currentAccess() -> CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    private var eventStore: EKEventStore {
        if let store { return store }
        let created = EKEventStore()
        store = created
        return created
    }

    /// Called whenever a view showing the calendar appears. Access is checked again each time,
    /// since it can be withdrawn in System Settings while Boughmate runs.
    func activate() {
        startObserving()
        refresh()
    }

    func requestAccess() {
        guard access == .notDetermined, !isRequesting else { return }
        isRequesting = true
        let store = eventStore
        Task {
            _ = try? await store.requestFullAccessToEvents()
            isRequesting = false
            refresh()
        }
    }

    /// Hides or shows a calendar's events everywhere: the page, the Home card and the reminder.
    func setCalendar(_ id: String, shown: Bool) {
        var hidden = hiddenCalendars
        if shown { hidden.remove(id) } else { hidden.insert(id) }
        guard hidden != hiddenCalendars else { return }
        hiddenCalendars = hidden
        defaults.set(hidden.sorted(), forKey: Self.hiddenCalendarsKey)
        refresh()
    }

    func openPrivacySettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else { return }
        NSWorkspace.shared.open(url)
    }

    func join(_ meeting: MeetingLink) {
        NSWorkspace.shared.open(meeting.url)
    }

    /// Shows the event in Calendar. Calendar registers only `ical` and `webcal`, so the event is
    /// named by its EventKit identifier; without one, Calendar opens as it was left.
    func show(_ event: CalendarEvent) {
        if let url = Self.showURL(for: event), NSWorkspace.shared.open(url) { return }
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
    }

    static func showURL(for event: CalendarEvent, timeZone: TimeZone = .current) -> URL? {
        // Identifiers read "calendar:event"; Calendar expects the colon as it is.
        let allowed = CharacterSet.urlPathAllowed.union(CharacterSet(charactersIn: ":"))
        // An identifier alone names the series and opens its first occurrence, so the start names
        // this one. The form is undocumented and follows Calendr's: UTC for a timed event, and the
        // local date for an all-day one, which has no time zone, still written with a Z.
        if event.repeats, let item = event.itemIdentifier?.addingPercentEncoding(withAllowedCharacters: allowed) {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.calendar = Calendar(identifier: .gregorian)
            formatter.timeZone = event.isAllDay ? timeZone : .gmt
            formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
            return URL(string: "ical://ekevent/\(formatter.string(from: event.start))/\(item)?method=show&options=more")
        }
        guard let identifier = event.eventIdentifier?.addingPercentEncoding(withAllowedCharacters: allowed)
        else { return nil }
        return URL(string: "ical://ekevent/\(identifier)?method=show&options=more")
    }

    /// Shows fixed events without asking EventKit, for screenshots and size previews.
    func showSample(_ sample: CalendarAgenda, access: CalendarAccess = .granted) {
        isSample = true
        self.access = access
        agenda = sample
    }

    func refresh() {
        guard !isSample else { return }
        let current = Self.currentAccess()
        if access != current { access = current }
        guard current == .granted else {
            if !agenda.events.isEmpty { agenda = CalendarAgenda() }
            if !calendars.isEmpty { calendars = [] }
            return
        }
        let store = eventStore
        let all = store.calendars(for: .event)
        let sources = all.map(Self.source)
        if sources != calendars { calendars = sources }
        let shown = all.filter { !hiddenCalendars.contains($0.calendarIdentifier) }
        let now = Date.now
        var events: [CalendarEvent] = []
        var seen: Set<String> = []
        // Stop at the first stretch with a timed event still ahead, so a quiet fortnight still
        // shows when the next one is without reading a whole year every time. All-day events read
        // on the way are kept; one spanning two stretches is read twice and kept once.
        // With every calendar hidden there is nothing to search for.
        for window in shown.isEmpty ? [] : Self.searchWindows(from: now) {
            let predicate = store.predicateForEvents(withStart: window.start, end: window.end,
                                                     calendars: shown.count == all.count ? nil : shown)
            for event in store.events(matching: predicate).compactMap(Self.event) where seen.insert(event.id).inserted {
                events.append(event)
            }
            if events.contains(where: { !$0.isAllDay && $0.end > now }) { break }
        }
        let next = CalendarAgenda(events: events)
        if next != agenda { agenda = next }
        scheduleReload(at: Self.reloadDate(for: events, now: now))
    }

    /// How far ahead to look: the next two weeks, then a month at a time up to a year from today.
    static func searchWindows(from now: Date, calendar: Calendar = .current) -> [DateInterval] {
        let today = calendar.startOfDay(for: now)
        let ends = [14] + stride(from: 44, through: 365, by: 30).map { $0 } + [366]
        var start = today
        return ends.compactMap { days in
            guard let end = calendar.date(byAdding: .day, value: days, to: today), end > start else { return nil }
            defer { start = end }
            return DateInterval(start: start, end: end)
        }
    }

    /// When to look further ahead: once the last timed event read has ended, since the search
    /// stopped at it, or without one, once every all-day event has.
    static func reloadDate(for events: [CalendarEvent], now: Date) -> Date? {
        let ahead = events.filter { $0.end > now }
        return ahead.filter { !$0.isAllDay }.map(\.end).max() ?? ahead.map(\.end).max()
    }

    private func scheduleReload(at date: Date?) {
        reloadTask?.cancel()
        reloadTask = nil
        guard let date else { return }
        reloadTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(date.timeIntervalSinceNow + 1), clock: .continuous) } catch { return }
            self?.refresh()
        }
    }

    private static func source(_ calendar: EKCalendar) -> CalendarSource {
        CalendarSource(id: calendar.calendarIdentifier, title: calendar.title,
                       accountID: calendar.source?.sourceIdentifier ?? "", account: calendar.source?.title ?? "",
                       color: Color(cgColor: calendar.cgColor))
    }

    private static func event(_ event: EKEvent) -> CalendarEvent? {
        guard event.status != .canceled,
              event.endDate > event.startDate,
              event.attendees?.first(where: \.isCurrentUser)?.participantStatus != .declined
        else { return nil }
        let title = event.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return CalendarEvent(
            id: "\(event.eventIdentifier ?? event.calendarItemIdentifier)@\(event.startDate.timeIntervalSinceReferenceDate)",
            title: title,
            start: event.startDate,
            end: event.endDate,
            color: event.calendar.map { Color(cgColor: $0.cgColor) } ?? .white,
            meeting: MeetingLink.find(in: [event.url?.absoluteString, event.location, event.notes]),
            eventIdentifier: event.eventIdentifier,
            itemIdentifier: event.calendarItemIdentifier,
            repeats: event.hasRecurrenceRules || event.isDetached,
            isAllDay: event.isAllDay
        )
    }

    private func startObserving() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        let workspace = NSWorkspace.shared.notificationCenter
        let names: [(NotificationCenter, Notification.Name, AnyObject?)] = [
            (center, .EKEventStoreChanged, eventStore),
            (center, .NSCalendarDayChanged, nil),
            (center, .NSSystemTimeZoneDidChange, nil),
            (workspace, NSWorkspace.didWakeNotification, nil)
        ]
        for (target, name, object) in names {
            let token = target.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
            observers.append((target, token))
        }
    }

    deinit {
        for (center, token) in observers { center.removeObserver(token) }
    }
}
