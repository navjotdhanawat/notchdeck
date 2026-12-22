import AppKit
import EventKit
import NotchCore

public nonisolated struct EventColor: Equatable, Sendable {
    public let red: Double, green: Double, blue: Double
    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }
}

public nonisolated struct CalendarInfo: Equatable, Sendable, Identifiable {
    public let id: String
    public let title: String
    public let color: EventColor
    public init(id: String, title: String, color: EventColor) {
        self.id = id
        self.title = title
        self.color = color
    }
}

public nonisolated struct CalendarEvent: Equatable, Sendable, Identifiable {
    /// Different for every repeat of a repeating event.
    public let id: String
    public let title: String
    public let start: Date
    public let end: Date
    public let isAllDay: Bool
    public let calendar: CalendarInfo
    public let link: JoinLink?

    public init(id: String, title: String, start: Date, end: Date, isAllDay: Bool = false, calendar: CalendarInfo, link: JoinLink? = nil) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.calendar = calendar
        self.link = link
    }
}

@MainActor public protocol CalendarAccess: AnyObject {
    /// Without the ones that were declined or cancelled.
    func events(from start: Date, to end: Date) async -> [CalendarEvent]
    func calendars() async -> [CalendarInfo]
    /// Adds to the calendar new events normally go to. Returns something to undo it with.
    func add(title: String, start: Date, end: Date) async throws -> String
    /// Takes back an event made with `add`.
    func undoAdd(_ token: String) async throws
    /// Events, the clock, the time zone or the day changed. Called on the main thread.
    func startWatching(_ changed: @escaping () -> Void)
    func stopWatching()
}

public final class CalendarPermission: Permission {
    public let name = "Calendar"
    public let reason = "Allow Full Access for NotchDeck under Calendars."
    public let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")
    public init() {}

    public func status() async -> PermissionStatus {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notDetermined
        // Being allowed to add events is not enough to show them.
        case .denied, .restricted, .writeOnly: .denied
        default: .denied
        }
    }

    public func request() async -> PermissionStatus {
        _ = try? await EKEventStore().requestFullAccessToEvents()
        return await status()
    }
}

public final class SystemCalendars: CalendarAccess {
    /// Made at the first use, which is after access was given.
    private lazy var reader = EventReader()
    private var observers: Observers?
    private var changed: (() -> Void)?

    public init() {}

    public func events(from start: Date, to end: Date) async -> [CalendarEvent] { await reader.events(from: start, to: end) }
    public func calendars() async -> [CalendarInfo] { await reader.calendars() }

    public func add(title: String, start: Date, end: Date) async throws -> String {
        try await reader.add(title: title, start: start, end: end)
    }
    public func undoAdd(_ token: String) async throws { try await reader.undoAdd(token) }

    public func startWatching(_ changed: @escaping () -> Void) {
        stopWatching()
        self.changed = changed
        let observers = Observers()
        let handle: @Sendable (Notification) -> Void = { [weak self] _ in MainActor.assumeIsolated { self?.changed?() } }
        for name in [Notification.Name.EKEventStoreChanged, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            observers.add(.default, name, handle)
        }
        observers.add(NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification, handle)
        self.observers = observers
    }

    public func stopWatching() {
        observers?.removeAll()
        observers = nil
        changed = nil
    }
}

/// Owns the event store. EventKit's calls block, so they stay off the main thread.
private actor EventReader {
    private let store = EKEventStore()
    /// Only events made here can be undone.
    private var added: Set<String> = []

    func add(title: String, start: Date, end: Date) throws -> String {
        let event = EKEvent(eventStore: store)
        guard let calendar = store.defaultCalendarForNewEvents else { throw CocoaError(.fileWriteNoPermission) }
        event.title = title
        event.startDate = start
        event.endDate = end
        event.calendar = calendar
        try store.save(event, span: .thisEvent, commit: true)
        guard let token = event.eventIdentifier else { throw CocoaError(.fileWriteUnknown) }
        added.insert(token)
        return token
    }

    func undoAdd(_ token: String) throws {
        guard added.remove(token) != nil, let event = store.event(withIdentifier: token) else { return }
        try store.remove(event, span: .thisEvent, commit: true)
    }

    func events(from start: Date, to end: Date) -> [CalendarEvent] {
        let found = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
        return found.compactMap { event in
            guard event.status != .canceled, event.attendees?.first(where: \.isCurrentUser)?.participantStatus != .declined,
                  let start = event.startDate, let end = event.endDate, let calendar = event.calendar else { return nil }
            return CalendarEvent(
                id: "\(event.calendarItemIdentifier)@\(start.timeIntervalSinceReferenceDate)", title: event.title ?? "Untitled",
                start: start, end: end, isAllDay: event.isAllDay, calendar: Self.info(calendar),
                link: JoinLink.find(in: [event.url?.absoluteString, event.location, event.notes]))
        }
    }

    func calendars() -> [CalendarInfo] {
        store.calendars(for: .event).map(Self.info).sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
    }

    private static func info(_ calendar: EKCalendar) -> CalendarInfo {
        let color = calendar.color.usingColorSpace(.sRGB) ?? .systemGray
        return CalendarInfo(id: calendar.calendarIdentifier, title: calendar.title,
                            color: EventColor(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent))
    }
}
