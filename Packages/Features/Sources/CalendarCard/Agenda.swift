import Foundation
import NotchServices

/// What to show and when, worked out from a list of events and the time. No system calls.
nonisolated struct Agenda: Equatable, Sendable {
    /// Live info starts this long before an event…
    static let lead: TimeInterval = 15 * 60
    /// …and stays this long after its start, for people who join late.
    static let grace: TimeInterval = 5 * 60

    let events: [CalendarEvent]

    init(_ events: [CalendarEvent] = [], hiding hidden: Set<String> = []) {
        self.events = events.filter { !hidden.contains($0.calendar.id) }
            .sorted { ($0.start, $0.end, $0.title) < ($1.start, $1.end, $1.title) }
    }

    /// The rest of a day: events with a time first, all-day events after them.
    func day(_ day: Date, at now: Date, _ calendar: Calendar) -> [CalendarEvent] {
        guard let span = calendar.dateInterval(of: .day, for: day) else { return [] }
        let found = events.filter { event in
            let touches = event.start < span.end && (event.end > span.start || event.start == event.end && event.start >= span.start)
            return touches && (event.isAllDay || !Self.isOver(event, at: now))
        }
        return found.filter { !$0.isAllDay } + found.filter(\.isAllDay)
    }

    /// The event to prepare for. A meeting that is well under way makes room for the one after it.
    func next(at now: Date) -> CalendarEvent? {
        let open = events.filter { !$0.isAllDay && !Self.isOver($0, at: now) }
        return open.first { $0.start > now.addingTimeInterval(-Self.grace) } ?? open.last
    }

    /// The event that is close enough for the notch.
    func imminent(at now: Date) -> CalendarEvent? {
        guard let next = next(at: now), next.start.timeIntervalSince(now) <= Self.lead,
              now.timeIntervalSince(next.start) < Self.grace else { return nil }
        return next
    }

    /// When the notch has to change next. One timer waits for this, so nothing ticks in between.
    func nextUpdate(after now: Date) -> Date? {
        var dates: [Date] = []
        for event in events where !event.isAllDay && !Self.isOver(event, at: now) {
            dates += [event.start.addingTimeInterval(-Self.lead), event.start.addingTimeInterval(Self.grace), event.end]
            let left = event.start.timeIntervalSince(now)
            if left > 0, left <= Self.lead { dates.append(event.start.addingTimeInterval(-Double(Self.minutes(until: event.start, from: now) - 1) * 60)) }
        }
        return dates.filter { $0 > now }.min()
    }

    /// Rounded up, so "1" is still ahead and zero means now.
    static func minutes(until date: Date, from now: Date) -> Int { max(0, Int((date.timeIntervalSince(now) / 60).rounded(.up))) }

    private static func isOver(_ event: CalendarEvent, at now: Date) -> Bool {
        event.end <= now && !(event.start == event.end && event.start.addingTimeInterval(grace) > now)
    }
}

/// The days of a month in weeks, starting on the weekday the owner's Mac starts with.
nonisolated struct MonthGrid: Equatable, Sendable {
    let weekdays: [String]
    let weeks: [[Date?]]

    init(for date: Date, _ calendar: Calendar) {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols, first = calendar.firstWeekday - 1
        weekdays = Array(symbols[first...] + symbols[..<first])
        guard let month = calendar.dateInterval(of: .month, for: date), let count = calendar.range(of: .day, in: .month, for: date)?.count else {
            weeks = []
            return
        }
        let lead = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: lead)
        days += (0..<count).map { calendar.date(byAdding: .day, value: $0, to: month.start) }
        days += Array(repeating: nil, count: (7 - days.count % 7) % 7)
        weeks = stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<$0 + 7]) }
    }
}
