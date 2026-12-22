import Foundation
import NotchCore
import NotchServices
import Testing
@testable import CalendarCard

nonisolated let home = CalendarInfo(id: "home", title: "Home", color: EventColor(red: 1, green: 0, blue: 0))
nonisolated let work = CalendarInfo(id: "work", title: "Work", color: EventColor(red: 0, green: 0, blue: 1))
nonisolated func zone(_ name: String, firstWeekday: Int = 2) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: name)!
    calendar.locale = Locale(identifier: "en_US")
    calendar.firstWeekday = firstWeekday
    return calendar
}
nonisolated let berlin = zone("Europe/Berlin")
/// 21 December 2026 in Berlin.
nonisolated func at(_ hour: Int, _ minute: Int = 0, day: Int = 21, in calendar: Calendar = berlin) -> Date {
    calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
}
nonisolated func event(_ title: String, _ start: Date, minutes: Double = 60, allDay: Bool = false, in calendar: CalendarInfo = home) -> CalendarEvent {
    CalendarEvent(id: title, title: title, start: start, end: start.addingTimeInterval(minutes * 60), isAllDay: allDay, calendar: calendar)
}

struct AgendaTests {
    @Test func todayDropsWhatIsOverAndPutsAllDayLast() {
        let agenda = Agenda([event("Late", at(15)), event("Over", at(8)), event("Holiday", at(0), minutes: 1440, allDay: true),
                             event("Running", at(9, 30)), event("Tomorrow", at(9, day: 22))])
        #expect(agenda.day(at(10), at: at(10), berlin).map(\.title) == ["Running", "Late", "Holiday"])
        #expect(agenda.day(at(0, day: 22), at: at(10), berlin).map(\.title) == ["Tomorrow"])
    }

    @Test func midnightBelongsToTheNewDay() {
        let agenda = Agenda([event("Party", at(22), minutes: 240), event("Midnight", at(0, day: 22))])
        #expect(agenda.day(at(12), at: at(12), berlin).map(\.title) == ["Party"])
        #expect(agenda.day(at(12, day: 22), at: at(23), berlin).map(\.title) == ["Party", "Midnight"])
    }

    @Test func theDayFollowsTheTimeZone() {
        // 23:30 in Berlin is the afternoon of the same day in New York, and the next morning in Tokyo.
        let agenda = Agenda([event("Call", at(23, 30))])
        #expect(agenda.day(at(12), at: at(12), zone("America/New_York")).count == 1)
        #expect(agenda.day(at(12), at: at(12), zone("Asia/Tokyo")).isEmpty)
        #expect(agenda.day(at(12, day: 22), at: at(12), zone("Asia/Tokyo")).count == 1)
    }

    @Test func aRunningMeetingMakesRoomForTheNext() {
        let agenda = Agenda([event("Long", at(10), minutes: 180), event("Next", at(11))])
        #expect(agenda.next(at: at(9))?.title == "Long")
        #expect(agenda.next(at: at(10, 4))?.title == "Long")
        #expect(agenda.next(at: at(10, 6))?.title == "Next")
        #expect(agenda.next(at: at(12, 10))?.title == "Long")
        #expect(agenda.next(at: at(13)) == nil)
    }

    @Test(arguments: [(-16.0, false), (-15, true), (-1, true), (0, true), (4.9, true), (5, false)])
    func theNotchShowsFrom15MinutesBefore(minutes: Double, shows: Bool) {
        #expect((Agenda([event("A", at(10))]).imminent(at: at(10).addingTimeInterval(minutes * 60)) != nil) == shows)
    }

    @Test func allDayEventsNeverCountDown() {
        #expect(Agenda([event("Holiday", at(0, day: 22), minutes: 1440, allDay: true)]).imminent(at: at(23, 50)) == nil)
    }

    @Test func updatesOnlyWhenSomethingChanges() {
        let agenda = Agenda([event("A", at(10))])
        #expect(agenda.nextUpdate(after: at(7)) == at(9, 45))
        #expect(agenda.nextUpdate(after: at(9, 45)) == at(9, 46))
        #expect(agenda.nextUpdate(after: at(9, 48).addingTimeInterval(20)) == at(9, 49))
        #expect(agenda.nextUpdate(after: at(9, 59)) == at(10))
        #expect(agenda.nextUpdate(after: at(10)) == at(10, 5))
        #expect(agenda.nextUpdate(after: at(10, 5)) == at(11))
        #expect(agenda.nextUpdate(after: at(11)) == nil)
    }

    @Test func minutesRoundUp() {
        #expect(Agenda.minutes(until: at(10), from: at(9, 48).addingTimeInterval(30)) == 12)
        #expect(Agenda.minutes(until: at(10), from: at(9, 59).addingTimeInterval(59)) == 1)
        #expect(Agenda.minutes(until: at(10), from: at(10, 3)) == 0)
    }

    @Test func monthsStartOnTheRightWeekday() {
        let monday = MonthGrid(for: at(12), berlin)
        #expect(monday.weekdays == ["M", "T", "W", "T", "F", "S", "S"])
        // 1 December 2026 is a Tuesday.
        #expect(monday.weeks[0].prefix { $0 == nil }.count == 1)
        #expect(monday.weeks.count == 5)
        #expect(monday.weeks.joined().compactMap(\.self).count == 31)
        let sunday = MonthGrid(for: at(12), zone("America/New_York", firstWeekday: 1))
        #expect(sunday.weekdays.first == "S")
        #expect(sunday.weeks[0].prefix { $0 == nil }.count == 2)
    }
}

final class FakeCalendars: CalendarAccess {
    var all: [CalendarEvent] = []
    var changed: (() -> Void)?
    var fails = false
    func events(from start: Date, to end: Date) async -> [CalendarEvent] { all.filter { $0.start < end && $0.end > start } }
    func calendars() async -> [CalendarInfo] { [home, work] }
    func add(title: String, start: Date, end: Date) async throws -> String {
        if fails { throw CocoaError(.fileWriteNoPermission) }
        all.append(event(title, start))
        return title
    }
    func undoAdd(_ token: String) async throws { all.removeAll { $0.id == token } }
    func startWatching(_ changed: @escaping () -> Void) { self.changed = changed }
    func stopWatching() { changed = nil }
}

final class CalendarCardTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "notchdeck-calendar-\(UUID().uuidString)")
    let access = FakeCalendars()
    var time = at(9, 48)
    deinit { try? FileManager.default.removeItem(at: folder) }

    func makeCard() async throws -> CalendarCard {
        let card = CalendarCard(storage: folder, access: access, permission: nil, calendar: berlin, now: { [unowned self] in time })
        try await card.start()
        return card
    }
    func until(_ condition: () -> Bool) async { for _ in 0..<300 where !condition() { try? await Task.sleep(for: .milliseconds(5)) } }

    @Test func countsDown() async throws {
        access.all = [event("Design chat", at(10))]
        let card = try await makeCard()
        #expect(card.live == LiveInfo(urgency: 50, label: "Design chat in 12 minutes"))
        time = at(10); card.tick()
        #expect(card.live?.label == "Design chat starts now")
        time = at(10, 5); card.tick()
        #expect(card.live == nil)
        card.stop()
        #expect(access.changed == nil)
    }

    @Test func hiddenCalendarsStayHidden() async throws {
        access.all = [event("Standup", at(10), in: work), event("Dentist", at(15))]
        let card = try await makeCard()
        card.setShown(false, work)
        #expect(card.live == nil)
        card.stop()
        let next = try await makeCard()
        #expect(next.agenda.events.map(\.title) == ["Dentist"])
        next.stop()
    }

    @Test func followsChangesAndOtherDays() async throws {
        let card = try await makeCard()
        access.all = [event("New", at(12)), event("Trip", at(8, day: 24))]
        access.changed?()
        await until { !card.agenda.events.isEmpty }
        #expect(card.agenda.events.map(\.title) == ["New"])
        card.pick(at(0, day: 24))
        await until { !card.pickedAgenda.events.isEmpty }
        #expect(card.pickedAgenda.events.map(\.title) == ["Trip"])
        #expect(card.suggestedStart == at(10, day: 24))
        card.deckClosed()
        #expect(card.pickedDay == nil && card.suggestedStart == at(10))
        card.stop()
    }

    @Test func addingCanBeUndone() async throws {
        access.all = [event("Mine", at(12))]
        let card = try await makeCard()
        card.isAdding = true
        card.add(title: "  ", start: at(11))
        #expect(card.isAdding && access.all.count == 1)
        card.add(title: " Call Sam ", start: at(11))
        await until { card.agenda.events.count == 2 }
        #expect(!card.isAdding && access.all.map(\.title) == ["Mine", "Call Sam"])
        card.undoAdd()
        await until { card.agenda.events.count == 1 }
        #expect(access.all.map(\.title) == ["Mine"])
        access.fails = true
        card.add(title: "No", start: at(11))
        await until { card.problem != nil }
        #expect(card.problem != nil)
        card.stop()
    }
}
