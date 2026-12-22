import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

/// The next events, a countdown beside the notch, and Join for calls.
@Observable
public final class CalendarCard: NotchCard {
    public let id: CardID = "calendar"
    public let title = "Calendar"
    public let summary = "Shows your next events and counts down to them."
    public let icon = "calendar"
    public let accent = Accent.blue.color
    public let widgetWidth: WidgetWidth? = .fixed(208)
    public let requiredPermissions: [any Permission]
    public var pageSize: CGSize { CGSize(width: 640, height: 216) }
    public var live: LiveInfo? {
        guard let imminent else { return nil }
        return LiveInfo(urgency: 50, label: minutes == 0 ? "\(imminent.title) starts now" : "\(imminent.title) in \(minutes) minutes")
    }

    private(set) var agenda = Agenda()
    /// The event in the notch and the minutes until it starts.
    private(set) var imminent: CalendarEvent?
    private(set) var minutes = 0
    /// A day picked in the month, and what is on it.
    private(set) var pickedDay: Date?
    private(set) var pickedAgenda = Agenda()
    private(set) var calendars: [CalendarInfo] = []
    private(set) var hidden: Set<String> = []
    private(set) var problem: String?
    /// Lets the last added event be taken back until the deck closes.
    private(set) var addedToken: String?
    var isAdding = false

    let calendar: Calendar

    private nonisolated struct Saved: Codable, Sendable { var hidden: Set<String> }
    private let store: VersionedStore<Saved>
    private let access: any CalendarAccess
    private let now: () -> Date
    @ObservationIgnored private var loaded: [CalendarEvent] = []
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var picking: Task<Void, Never>?
    @ObservationIgnored private var isRunning = false

    public init(storage: URL, access: any CalendarAccess, permission: (any Permission)?, calendar: Calendar = .autoupdatingCurrent,
                now: @escaping () -> Date = { .now }) {
        store = VersionedStore(name: "calendar", in: storage, version: 1)
        self.access = access
        self.calendar = calendar
        self.now = now
        requiredPermissions = permission.map { [$0] } ?? []
    }

    // MARK: Lifecycle

    public func start() async throws {
        let store = store
        let saved = try await Task.detached { try store.load() }.value
        try Task.checkCancellation()
        hidden = saved.value?.hidden ?? []
        isRunning = true
        access.startWatching { [weak self] in self?.reload(after: .milliseconds(300)) }
        await load()
    }

    public func stop() {
        isRunning = false
        access.stopWatching()
        timer?.invalidate()
        timer = nil
        loading?.cancel()
        picking?.cancel()
        loaded = []
        agenda = Agenda()
        imminent = nil
        calendars = []
        problem = nil
        deckClosed()
    }

    public func deckClosed() {
        picking?.cancel()
        pickedDay = nil
        pickedAgenda = Agenda()
        isAdding = false
        addedToken = nil
        problem = nil
    }

    // MARK: Loading

    /// Calendar syncs announce many changes in a row. They become one reload.
    private func reload(after wait: Duration) {
        loading?.cancel()
        loading = Task { [weak self] in
            try? await Task.sleep(for: wait)
            if !Task.isCancelled { await self?.load() }
        }
    }

    private func load() async {
        let today = calendar.startOfDay(for: now())
        guard let end = calendar.date(byAdding: .day, value: 2, to: today) else { return }
        let events = await access.events(from: today, to: end), calendars = await access.calendars()
        guard !Task.isCancelled, isRunning else { return }
        loaded = events
        self.calendars = calendars
        arrange()
        if let pickedDay { pick(pickedDay) }
    }

    private func arrange() {
        agenda = Agenda(loaded, hiding: hidden)
        tick()
    }

    /// Updates the notch and waits for the next moment it has to change.
    func tick() {
        let time = now()
        imminent = agenda.imminent(at: time)
        minutes = imminent.map { Agenda.minutes(until: $0.start, from: time) } ?? 0
        timer?.invalidate()
        timer = nil
        guard isRunning, let date = agenda.nextUpdate(after: time) else { return }
        let timer = Timer(fire: date.addingTimeInterval(0.05), interval: 0, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    // MARK: Actions

    /// Shows another day in the list. The same day again goes back to what is next.
    func pick(_ day: Date) {
        guard !calendar.isDate(day, inSameDayAs: now()), let end = calendar.date(byAdding: .day, value: 1, to: day) else { return unpick() }
        pickedDay = day
        picking?.cancel()
        picking = Task { [weak self, access] in
            let events = await access.events(from: day, to: end)
            guard let self, !Task.isCancelled else { return }
            pickedAgenda = Agenda(events, hiding: hidden)
        }
    }

    func unpick() {
        picking?.cancel()
        pickedDay = nil
        pickedAgenda = Agenda()
    }

    /// The next full hour, on the picked day if there is one.
    var suggestedStart: Date {
        let time = now(), hour = calendar.dateInterval(of: .hour, for: time)?.end ?? time
        guard let pickedDay else { return hour }
        return calendar.date(bySettingHour: calendar.component(.hour, from: hour), minute: 0, second: 0, of: pickedDay) ?? hour
    }

    func add(title: String, start: Date) {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        // Closed first, so a second Return cannot add it twice.
        isAdding = false
        problem = nil
        Task { [weak self, access] in
            do {
                let token = try await access.add(title: title, start: start, end: start.addingTimeInterval(3600))
                self?.addedToken = token
                self?.reload(after: .zero)
            } catch { self?.problem = "Unable to add the event" }
        }
    }

    func undoAdd() {
        guard let addedToken else { return }
        self.addedToken = nil
        Task { [weak self, access] in
            do { try await access.undoAdd(addedToken) } catch { self?.problem = "Unable to remove the event" }
            self?.reload(after: .zero)
        }
    }

    func setShown(_ shown: Bool, _ info: CalendarInfo) {
        if shown { hidden.remove(info.id) } else { hidden.insert(info.id) }
        do { try store.save(Saved(hidden: hidden)) } catch { problem = "Unable to save the calendars" }
        arrange()
    }

    /// Joins the call, or shows the day in Calendar.
    func open(_ event: CalendarEvent) {
        if let link = event.link { NSWorkspace.shared.open(link.url) } else { openCalendar() }
    }

    private func openCalendar() {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.iCal") else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: Views

    @ViewBuilder public func expanded(_ placement: CardPlacement) -> some View {
        switch placement {
        case .page: CalendarPage(card: self)
        case .widget: CalendarWidget(card: self)
        }
    }
    @ViewBuilder public func compact(_ slot: CompactSlot) -> some View {
        switch slot {
        case .leading: Image(systemName: icon).font(.system(size: 13, weight: .medium)).foregroundStyle(accent)
        case .trailing: Text(minutes == 0 ? "now" : "\(minutes)m").font(.deckMono).foregroundStyle(accent)
        case .below: EmptyView()
        }
    }
    public func settings() -> some View { CalendarSettings(card: self) }
}
