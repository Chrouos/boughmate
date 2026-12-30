import SwiftUI

/// The wording shared by the Calendar page and the Home card, so both read an event the same way.
enum CalendarText {
    /// Within this long of its start an event counts down; further out it shows its start time.
    static let countdownWindow: TimeInterval = 60 * 60

    static func title(_ event: CalendarEvent, language: SettingsLanguage) -> String {
        event.title.isEmpty ? language.text("未命名活動") : event.title
    }

    static func time(_ date: Date, language: SettingsLanguage) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: language.locale))
    }

    /// Calendar days from today to the day of `date`.
    static func days(until date: Date, now: Date) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: now),
                                       to: calendar.startOfDay(for: date)).day ?? 0
    }

    /// The start time, or 整天 for an all-day event, without the day.
    static func clock(_ event: CalendarEvent, language: SettingsLanguage) -> String {
        event.isAllDay ? language.text("整天") : time(event.start, language: language)
    }

    /// The start time, with the day when it is not today: tomorrow, the weekday within a week,
    /// or the date further out. An all-day event gives its day alone. One under way leaves the day
    /// out, unless it spans days and began before today.
    static func start(_ event: CalendarEvent, now: Date, language: SettingsLanguage) -> String {
        let clock = clock(event, language: language)
        let days = days(until: event.start, now: now)
        if days == 0 || (event.isInProgress(at: now) && !event.spansDays) { return clock }
        if days == 1 { return event.isAllDay ? language.text("明天") : language.format("明天 %@", clock) }
        let day = shortDay(event.start, now: now, language: language)
        return event.isAllDay ? day : "\(day) \(clock)"
    }

    /// The start for a tight space: the day alone for an event that began on an earlier day, since
    /// its time would read as today's.
    static func briefStart(_ event: CalendarEvent, now: Date, language: SettingsLanguage) -> String {
        event.spansDays && days(until: event.start, now: now) < 0
            ? shortDay(event.start, now: now, language: language) : start(event, now: now, language: language)
    }

    /// The weekday within the coming week, else the date, so a past day is not taken for a coming one.
    private static func shortDay(_ date: Date, now: Date, language: SettingsLanguage) -> String {
        let style = Date.FormatStyle(locale: language.locale)
        return (0..<7).contains(days(until: date, now: now))
            ? date.formatted(style.weekday(.abbreviated))
            : date.formatted(style.month(.abbreviated).day())
    }

    /// The end time, with its day when the event spans days; today is named too, since the start
    /// before it is on another day.
    private static func end(_ event: CalendarEvent, now: Date, language: SettingsLanguage) -> String {
        let clock = time(event.end, language: language)
        guard event.spansDays else { return clock }
        switch days(until: event.end, now: now) {
        case 0: return language.format("今天 %@", clock)
        case 1: return language.format("明天 %@", clock)
        default: return "\(shortDay(event.end, now: now, language: language)) \(clock)"
        }
    }

    /// A day's heading in the list: today, tomorrow, or the date with its weekday.
    static func day(_ date: Date, now: Date, language: SettingsLanguage) -> String {
        switch days(until: date, now: now) {
        case 0: language.text("今天")
        case 1: language.text("明天")
        default: date.formatted(Date.FormatStyle(locale: language.locale).month(.abbreviated).day().weekday(.abbreviated))
        }
    }

    /// The day and times. An all-day event has no times, and says 整天 when the reading beside it
    /// already says tomorrow.
    static func range(_ event: CalendarEvent, now: Date, language: SettingsLanguage) -> String {
        if event.isAllDay {
            return days(until: event.start, now: now) == 1 ? clock(event, language: language)
                : start(event, now: now, language: language)
        }
        return "\(start(event, now: now, language: language)) – \(end(event, now: now, language: language))"
    }

    /// Whole minutes, rounded up so the last minute reads as one minute rather than none.
    static func duration(_ seconds: TimeInterval, language: SettingsLanguage) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds >= 3600 ? [.hour, .minute] : [.minute]
        // Abbreviated Chinese reads as clock time (1時20分), so it spells the units out instead.
        formatter.unitsStyle = language == .traditionalChinese ? .short : .abbreviated
        var calendar = Calendar.current
        calendar.locale = language.locale
        formatter.calendar = calendar
        let minutes = max(1, (seconds / 60).rounded(.up))
        return formatter.string(from: minutes * 60) ?? ""
    }

    /// The reading the card and page lead with: the time left in an event under way, how long
    /// until one later today, or how many days until one further out. The time itself is on the
    /// line above, so it is not repeated here.
    /// An all-day event gives its day alone.
    static func headline(_ event: CalendarEvent, now: Date, language: SettingsLanguage) -> String {
        let days = days(until: event.start, now: now)
        if event.isAllDay {
            if days <= 0 { return language.text("今天") }
        } else {
            if event.isInProgress(at: now) {
                return language.format("剩 %@", duration(event.end.timeIntervalSince(now), language: language))
            }
            let wait = event.start.timeIntervalSince(now)
            if wait < 60 { return language.text("即將開始") }
            if wait <= countdownWindow || days == 0 { return language.format("%@後", duration(wait, language: language)) }
        }
        if days == 1 { return language.text("明天") }
        return language.format("%@ 天後", "\(days)")
    }

    /// The reading for a one-column card: 進行中 for an event under way, whole minutes within the
    /// hour, the start time later today, and the day further out.
    static func shortHeadline(_ event: CalendarEvent, now: Date, language: SettingsLanguage) -> String {
        if event.isAllDay { return headline(event, now: now, language: language) }
        if event.isInProgress(at: now) { return language.text("進行中") }
        let wait = event.start.timeIntervalSince(now)
        if wait < 60 { return language.text("即將開始") }
        if wait <= countdownWindow {
            return language.format("%@ 分", "\(Int((wait / 60).rounded(.up)))")
        }
        if days(until: event.start, now: now) == 0 { return time(event.start, language: language) }
        return headline(event, now: now, language: language)
    }

    static func status(_ event: CalendarEvent, now: Date, language: SettingsLanguage) -> String {
        language.text(event.isInProgress(at: now) ? "進行中" : "下一場")
    }
}

struct NotchCalendarView: View {
    @ObservedObject var controller: NotchController
    @ObservedObject private var calendar: CalendarModel

    init(controller: NotchController) {
        self.controller = controller
        calendar = controller.calendarModel
    }

    static let contentHeight: CGFloat = 128
    static let tint = Color(red: 1, green: 0.6, blue: 0.52)

    private var language: SettingsLanguage { controller.settingsLanguage }

    var body: some View {
        Group {
            if calendar.access == .granted {
                // Redraws on the minute, which is as fine as the readings go.
                TimelineView(.everyMinute) { _ in
                    agenda(now: .now)
                }
            } else {
                CalendarAccessPrompt(calendar: calendar, language: language)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .onAppear(perform: calendar.activate)
    }

    @ViewBuilder
    private func agenda(now: Date) -> some View {
        let focus = calendar.agenda.focus(at: now)
        let hasLater = !calendar.agenda.lines(at: now, limit: 2).isEmpty
        if let focus {
            HStack(alignment: .top, spacing: 16) {
                // The join button inside keeps its own click; the rest of the block opens Calendar.
                focusView(focus, now: now)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                    .accessibilityElement(children: .contain)
                    .modifier(OpensInCalendar(language: language) { calendar.show(focus) })
                if hasLater {
                    Rectangle()
                        .fill(.white.opacity(0.1))
                        .frame(width: 1)
                        .padding(.vertical, 4)
                    laterList(now: now)
                        .frame(width: 196)
                }
            }
        } else {
            CalendarMessage(icon: "calendar",
                            text: language.text(calendar.hidesEveryCalendar ? "行事曆都已在設定中關閉" : "一年內沒有行程"))
        }
    }

    private func focusView(_ event: CalendarEvent, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Circle().fill(event.color).frame(width: 7, height: 7)
                Text(CalendarText.status(event, now: now, language: language))
                    .font(.system(size: 10, weight: .semibold, design: .rounded))
                    .foregroundStyle(Self.tint)
            }
            .accessibilityElement(children: .combine)
            Text(CalendarText.title(event, language: language))
                .font(.system(size: 15, weight: .semibold))
                .lineLimit(2)
            Text(CalendarText.range(event, now: now, language: language))
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Text(CalendarText.headline(event, now: now, language: language))
                    .font(.system(size: 25, weight: .light).monospacedDigit())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                if let meeting = event.meeting {
                    CalendarJoinButton(meeting: meeting, language: language, calendar: calendar)
                }
            }
        }
    }

    /// Each line's height and the gap between lines, which decide how many fit.
    private static let lineHeight: CGFloat = 15
    private static let lineSpacing: CGFloat = 4

    /// The events after the focus under their days, as many lines as the height holds.
    private func laterList(now: Date) -> some View {
        GeometryReader { geometry in
            let limit = Int((geometry.size.height + Self.lineSpacing) / (Self.lineHeight + Self.lineSpacing))
            let lines = calendar.agenda.lines(at: now, limit: limit)
            VStack(alignment: .leading, spacing: Self.lineSpacing) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    switch line {
                    case let .day(date, isFree):
                        dayHeading(date, isFree: isFree, now: now)
                            .frame(height: Self.lineHeight)
                    case let .event(event):
                        Button { calendar.show(event) } label: {
                            CalendarRow(event: event, now: now, language: language, showsDay: false)
                                .frame(maxWidth: .infinity, minHeight: Self.lineHeight, alignment: .leading)
                                .modifier(OpensInCalendar(language: language, inset: 2, tint: event.color, hover: 0.45))
                        }
                        .buttonStyle(.press)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private func dayHeading(_ date: Date, isFree: Bool, now: Date) -> some View {
        let day = CalendarText.day(date, now: now, language: language)
        return Text(isFree ? "\(day) · \(language.text("沒有行程"))" : day)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(.white.opacity(0.55))
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A light highlight a little outside the content, so the text keeps its place, with the
/// tooltip and hint saying where a click goes. Given an action, it also handles the click.
private struct OpensInCalendar: ViewModifier {
    let language: SettingsLanguage
    var inset: CGFloat = 6
    /// A row in a list fills with its calendar's colour, so the one under the pointer stands out.
    var tint = Color.white
    var hover = 0.07
    var action: (() -> Void)?

    func body(content: Content) -> some View {
        let label = language.text("在行事曆中打開")
        content
            .padding(inset)
            .hoverHighlight(RoundedRectangle(cornerRadius: tint == .white ? 8 : 5), tint: tint, hover: hover)
            .padding(-inset)
            .gesture(TapGesture().onEnded { action?() }, including: action == nil ? .subviews : .all)
            .help(label)
            .accessibilityHint(label)
            .accessibilityActions {
                if let action { Button(label, action: action) }
            }
    }
}

/// One later event: a strip of its calendar's colour, its start, and its title. Under a day's
/// heading the start leaves out the day.
struct CalendarRow: View {
    let event: CalendarEvent
    let now: Date
    let language: SettingsLanguage
    var fontSize: CGFloat = 11
    var showsDay = true

    var body: some View {
        HStack(spacing: 7) {
            Capsule().fill(event.color).frame(width: 3, height: fontSize + 3)
            Text(showsDay ? CalendarText.start(event, now: now, language: language)
                          : CalendarText.clock(event, language: language))
                .font(.system(size: fontSize - 1, weight: .medium).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize()
            Text(CalendarText.title(event, language: language))
                .font(.system(size: fontSize, weight: .medium))
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Opens the meeting link in the browser or the meeting app.
struct CalendarJoinButton: View {
    let meeting: MeetingLink
    let language: SettingsLanguage
    let calendar: CalendarModel
    /// The Home card has room for the icon only.
    var iconOnly = false
    var size: CGFloat = 28

    var body: some View {
        let label = language.format("用 %@ 加入會議", meeting.provider)
        Button { calendar.join(meeting) } label: {
            Group {
                if iconOnly {
                    Image(systemName: "video.fill")
                        .font(.system(size: size * 0.4, weight: .bold))
                        .frame(width: size, height: size)
                        .hoverHighlight(Circle(), tint: NotchCalendarView.tint, resting: 0.2, hover: 0.12)
                } else {
                    Label(language.text("加入會議"), systemImage: "video.fill")
                        .font(.system(size: 12, weight: .semibold))
                        // The reading beside it shrinks first, so the label is never cut short.
                        .fixedSize()
                        .padding(.horizontal, 12)
                        .frame(height: size)
                        .hoverHighlight(Capsule(), tint: NotchCalendarView.tint, resting: 0.2, hover: 0.12)
                        .overlay { Capsule().strokeBorder(NotchCalendarView.tint.opacity(0.35)) }
                }
            }
            .foregroundStyle(NotchCalendarView.tint)
        }
        .buttonStyle(.press)
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Asks for calendar access, or points to System Settings once it has been refused.
struct CalendarAccessPrompt: View {
    @ObservedObject var calendar: CalendarModel
    let language: SettingsLanguage

    var body: some View {
        let denied = calendar.access == .denied
        HStack(spacing: 14) {
            Image(systemName: denied ? "calendar.badge.exclamationmark" : "calendar.badge.plus")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(NotchCalendarView.tint)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(denied
                     ? language.text("Boughmate 沒有讀取行事曆的權限。請在系統設定的「隱私權與安全性 → 行事曆」允許完整取用。")
                     : language.text("連接行事曆後，這裡會顯示下一場活動、剩餘時間和會議連結。行程只在這台 Mac 上讀取。"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    if denied { calendar.openPrivacySettings() } else { calendar.requestAccess() }
                } label: {
                    Text(denied ? language.text("打開系統設定") : language.text("連接行事曆"))
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 14)
                        .frame(height: 28)
                        .hoverHighlight(Capsule(), tint: NotchCalendarView.tint, resting: 0.2, hover: 0.12)
                        .overlay { Capsule().strokeBorder(NotchCalendarView.tint.opacity(0.35)) }
                        .foregroundStyle(NotchCalendarView.tint)
                }
                .buttonStyle(.plain)
                .disabled(calendar.isRequesting)
            }
        }
        .frame(maxHeight: .infinity)
    }
}

private struct CalendarMessage: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(NotchCalendarView.tint.opacity(0.8))
                .accessibilityHidden(true)
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// The Home card, drawn like the metric cards beside it: an icon tile, a small title and a large
/// reading. Wider cards add the time range and a join button; taller ones list what comes next.
/// Clicking it opens the Calendar page, where access is granted.
struct HomeCalendarCard: View {
    @ObservedObject var controller: NotchController
    @ObservedObject private var calendar: CalendarModel
    let card: HomeLayout.Card
    var interactive = true

    init(controller: NotchController, card: HomeLayout.Card, interactive: Bool = true) {
        self.controller = controller
        calendar = controller.calendarModel
        self.card = card
        self.interactive = interactive
    }

    private var language: SettingsLanguage { controller.settingsLanguage }
    private var tint: Color { NotchCalendarView.tint }

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            TimelineView(.everyMinute) { _ in
                let now = Date.now
                let focus = calendar.access == .granted ? calendar.agenda.focus(at: now) : nil
                Group {
                    if card.width == 1 {
                        narrow(focus, now: now, width: size.width)
                    } else if card.height >= 2, size.height >= 96 {
                        if card.width >= 3 {
                            large(focus, now: now, size: size)
                        } else {
                            tall(focus, now: now)
                        }
                    } else if card.width >= 4, let focus {
                        wide(focus, now: now)
                    } else {
                        HStack(spacing: card.width >= 3 ? 10 : 7) {
                            icon(focus)
                            reading(focus, now: now, valueSize: card.width >= 5 ? 17 : 15)
                            if card.width >= 3, let meeting = focus?.meeting {
                                Spacer(minLength: 4)
                                join(meeting, size: 24)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .foregroundStyle(.white)
        .contentShape(Rectangle())
        // In the gallery and while editing, clicks and drags belong to the grid, not the card.
        // Home opens the Calendar page on a click outside the join button.
        .allowsHitTesting(interactive)
        // Home is also laid out once out of sight after launch, which must not read the calendar.
        .onAppear { if controller.isExpanded { calendar.activate() } }
    }

    // MARK: Layouts

    private func tall(_ focus: CalendarEvent?, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top) {
                icon(focus)
                Spacer(minLength: 0)
                if let meeting = focus?.meeting { join(meeting, size: 24) }
            }
            Spacer(minLength: 0)
            Text(label(focus))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))
                .lineLimit(card.height >= 3 ? 3 : 2)
            value(focus, now: now, size: card.height >= 3 ? 22 : 18)
        }
        .padding(.vertical, 9)
    }

    /// One column: the glyph over a short reading, centred, with the join button on taller cards.
    /// The reading shrinks beside the edit buttons; the icon alone only when even that is too narrow.
    private func narrow(_ focus: CalendarEvent?, now: Date, width: CGFloat) -> some View {
        let text: String = switch calendar.access {
        case .granted: focus.map { CalendarText.shortHeadline($0, now: now, language: language) } ?? "—"
        default: "—"
        }
        return NarrowCard(width: width) {
            Image(systemName: calendar.access == .granted ? "calendar" : "calendar.badge.plus")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .overlay(alignment: .topTrailing) {
                    if let focus { Circle().fill(focus.color).frame(width: 5, height: 5).offset(x: 3, y: -2) }
                }
                .accessibilityHidden(true)
            Text(verbatim: text)
                .narrowReading()
                .foregroundStyle(focus == nil ? .white.opacity(0.6) : .white)
                .accessibilityLabel(label(focus))
                .accessibilityValue(focus.map { CalendarText.headline($0, now: now, language: language) } ?? text)
            // A taller card says what and when: "明天" alone names neither.
            if card.height >= 2, let focus {
                let clock = CalendarText.clock(focus, language: language)
                if clock != text {
                    Text(verbatim: clock)
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.7))
                        .lineLimit(1)
                        .minimumScaleFactor(narrowCardScale)
                }
                Text(CalendarText.title(focus, language: language))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .multilineTextAlignment(.center)
                    .lineLimit(focus.meeting == nil ? 3 : 1)
                    .accessibilityHidden(true)
                if let meeting = focus.meeting {
                    join(meeting, size: 24).padding(.top, 2)
                }
            }
        } icon: {
            icon(focus)
        }
    }

    /// One row, four columns or more: the event's title and time beside the reading, and on the
    /// widest cards what comes after it.
    private func wide(_ focus: CalendarEvent, now: Date) -> some View {
        HStack(spacing: 10) {
            icon(focus)
            summary(focus, now: now, titleSize: 12)
                .layoutPriority(1)
            if card.width >= 6, let next = calendar.agenda.later(at: now, limit: 1).first {
                Capsule().fill(.white.opacity(0.12)).frame(width: 1, height: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.text("接著"))
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.5))
                    CalendarRow(event: next, now: now, language: language, fontSize: 10)
                }
                .frame(maxWidth: 150, alignment: .leading)
            }
            Spacer(minLength: 4)
            value(focus, now: now, size: 17)
                .fixedSize()
            if let meeting = focus.meeting { join(meeting, size: 24) }
        }
    }

    /// The event's title over its time range, or as much of its start as fits.
    private func summary(_ focus: CalendarEvent, now: Date, titleSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(CalendarText.title(focus, language: language))
                .font(.system(size: titleSize, weight: .semibold))
            ViewThatFits(in: .horizontal) {
                Text(CalendarText.range(focus, now: now, language: language))
                Text(CalendarText.start(focus, now: now, language: language))
                Text(CalendarText.briefStart(focus, now: now, language: language))
            }
            .font(.system(size: 10).monospacedDigit())
            .foregroundStyle(.white.opacity(0.6))
        }
        .lineLimit(1)
    }

    private static let laterRowHeight: CGFloat = 13
    private static let laterRowSpacing: CGFloat = 4

    /// Three columns or more, two rows or more: the event's title over its time and reading, then
    /// as many of the events after it as the height holds.
    private func large(_ focus: CalendarEvent?, now: Date, size: CGSize) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                icon(focus)
                if let focus {
                    let valueSize: CGFloat = card.height >= 3 ? 18 : 15
                    VStack(alignment: .leading, spacing: 1) {
                        Text(CalendarText.title(focus, language: language))
                            .font(.system(size: 13, weight: .semibold))
                            .lineLimit(1)
                        ViewThatFits(in: .horizontal) {
                            timeAndReading(CalendarText.range(focus, now: now, language: language),
                                           focus, now: now, valueSize: valueSize, readingAtFullSize: true)
                            timeAndReading(CalendarText.start(focus, now: now, language: language),
                                           focus, now: now, valueSize: valueSize, readingAtFullSize: true)
                            timeAndReading(CalendarText.briefStart(focus, now: now, language: language),
                                           focus, now: now, valueSize: valueSize, readingAtFullSize: false)
                        }
                    }
                    if let meeting = focus.meeting {
                        join(meeting, size: 22, iconOnly: size.width < 300)
                    }
                } else {
                    Text(language.text("行事曆"))
                        .cardTitle()
                    Spacer(minLength: 6)
                    value(focus, now: now, size: card.height >= 3 ? 22 : 18)
                        .fixedSize()
                }
            }
            if focus != nil {
                Rectangle().fill(.white.opacity(0.08)).frame(height: 1)
                // Counted from the height: trying every number of rows would build dozens to show a few.
                GeometryReader { geometry in
                    let rows = Int((geometry.size.height + Self.laterRowSpacing) / (Self.laterRowHeight + Self.laterRowSpacing))
                    VStack(alignment: .leading, spacing: Self.laterRowSpacing) {
                        ForEach(calendar.agenda.later(at: now, limit: min(8, max(0, rows)))) { event in
                            CalendarRow(event: event, now: now, language: language, fontSize: 10)
                                .frame(height: Self.laterRowHeight)
                        }
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .padding(.vertical, 9)
    }

    // MARK: Pieces

    private func icon(_ focus: CalendarEvent?) -> some View {
        CardIcon(name: calendar.access == .granted ? "calendar" : "calendar.badge.plus", tint: tint)
            .overlay(alignment: .topTrailing) {
                if let focus {
                    Circle().fill(focus.color).frame(width: 6, height: 6).offset(x: 1, y: -1)
                }
            }
    }

    /// The event's title, or the card's name when there is nothing to show.
    private func label(_ focus: CalendarEvent?) -> String {
        focus.map { CalendarText.title($0, language: language) } ?? language.text("行事曆")
    }

    private func reading(_ focus: CalendarEvent?, now: Date, valueSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label(focus))
                .cardTitle()
            value(focus, now: now, size: valueSize)
        }
        .lineLimit(1)
    }

    private func timeAndReading(_ time: String, _ focus: CalendarEvent, now: Date, valueSize: CGFloat,
                                readingAtFullSize: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(verbatim: time)
                .font(.system(size: 10).monospacedDigit())
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 0)
            if readingAtFullSize {
                value(focus, now: now, size: valueSize).fixedSize()
            } else {
                value(focus, now: now, size: valueSize)
            }
        }
    }

    private func value(_ focus: CalendarEvent?, now: Date, size: CGFloat) -> some View {
        let text: String = switch calendar.access {
        case .notDetermined: language.text("連接行事曆")
        case .denied: language.text("沒有存取權限")
        case .granted: focus.map { CalendarText.headline($0, now: now, language: language) } ?? language.text("沒有行程")
        }
        let isReading = focus != nil
        return Text(verbatim: text)
            .font(.system(size: isReading ? size : min(size, 13), weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(isReading ? .white : .white.opacity(0.6))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .accessibilityLabel(label(focus))
            .accessibilityValue(text)
    }

    private func join(_ meeting: MeetingLink, size: CGFloat, iconOnly: Bool = true) -> some View {
        CalendarJoinButton(meeting: meeting, language: language, calendar: calendar, iconOnly: iconOnly, size: size)
    }
}

/// A meeting about to start, beside the collapsed bar like the countdown: the whole minutes left,
/// then the meeting's glyph once it has begun. It redraws on the minute, counted from the start,
/// and not at all while the bar is tucked away or the screens sleep.
struct CompactMeetingButton: View {
    let event: CalendarEvent
    let language: SettingsLanguage
    let diameter: CGFloat
    let isVisible: Bool
    let action: () -> Void

    var body: some View {
        TimelineView(.steady(every: 60, paused: !isVisible || event.start <= .now, anchor: event.start)) { context in
            let minutes = MeetingReminder.minutesLeft(until: event.start, at: max(context.date, .now))
            Button(action: action) {
                badge(minutes: minutes)
                    .contentShape(Circle())
            }
            .buttonStyle(.press)
            .help("\(CalendarText.title(event, language: language)) · \(CalendarText.time(event.start, language: language))")
            .accessibilityLabel(minutes.map {
                language.format("%@ %@ 分鐘後開始，展開行事曆", CalendarText.title(event, language: language), "\($0)")
            } ?? language.format("%@ 已開始，展開行事曆", CalendarText.title(event, language: language)))
        }
    }

    private func badge(minutes: Int?) -> some View {
        let tint = NotchCalendarView.tint
        return ZStack {
            Circle().fill(tint.opacity(0.22))
            if let minutes {
                Text(verbatim: "\(minutes)")
                    .font(.system(size: diameter * 0.4, weight: .heavy, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.5)
            } else {
                Image(systemName: event.meeting == nil ? "calendar" : "video.fill")
                    .font(.system(size: diameter * 0.36, weight: .semibold))
                    .foregroundStyle(tint)
            }
        }
        .compactCircle(diameter)
    }
}
