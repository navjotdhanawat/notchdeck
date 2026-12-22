import NotchCore
import NotchDesign
import NotchServices
import SwiftUI

private extension EventColor { var color: Color { Color(red: red, green: green, blue: blue) } }

struct CalendarPage: View {
    let card: CalendarCard

    var body: some View {
        // Once a minute, and only while the page can be seen.
        TimelineView(.everyMinute) { context in
            // The context's date is cut down to the minute, which would disagree with the notch.
            let now = max(context.date, .now)
            HStack(alignment: .top, spacing: Space.lg) {
                NextEvent(card: card, now: now).frame(width: 160)
                VStack(spacing: Space.sm) {
                    if card.isAdding { AddEvent(card: card) } else { list(now) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                MonthView(card: card, now: now).frame(width: 172)
            }
        }
    }

    @ViewBuilder private func list(_ now: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xs) {
                if let day = card.pickedDay {
                    section(day.formatted(.dateTime.weekday(.wide).day().month()), card.pickedAgenda.day(day, at: .distantPast, card.calendar), empty: "No events")
                } else {
                    let today = card.agenda.day(now, at: now, card.calendar)
                    let tomorrow = card.calendar.date(byAdding: .day, value: 1, to: now).map { card.agenda.day($0, at: now, card.calendar) } ?? []
                    section(nil, today, empty: "Nothing else today")
                    if !tomorrow.isEmpty { section("Tomorrow", tomorrow, empty: "") }
                }
            }
        }
        .scrollIndicators(.never)
        HStack(spacing: Space.sm) {
            if let problem = card.problem { Text(problem).font(.deckCaption).foregroundStyle(Palette.highlight.color) }
            if card.addedToken != nil { Button("Undo") { card.undoAdd() }.buttonStyle(PillButtonStyle(prominent: false)).help("Remove the event you just added") }
            Button { card.isAdding = true } label: { Label("Add Event", systemImage: "plus") }.buttonStyle(PillButtonStyle(prominent: false))
        }
    }

    @ViewBuilder private func section(_ title: String?, _ events: [CalendarEvent], empty: String) -> some View {
        if let title { Text(title).font(.deckCaptionStrong).foregroundStyle(Palette.inkSoft.color).padding(.leading, Space.xs).accessibilityAddTraits(.isHeader) }
        if events.isEmpty { Text(empty).font(.deckBody).foregroundStyle(Palette.inkSoft.color).frame(height: 32).padding(.leading, Space.xs) }
        ForEach(events) { EventRow(card: card, event: $0) }
    }
}

struct EventRow: View {
    let card: CalendarCard
    let event: CalendarEvent
    @State private var hovering = false
    @Environment(\.closeDeck) private var closeDeck

    var body: some View {
        let time = event.isAllDay ? "all day" : event.start.formatted(date: .omitted, time: .shortened)
        Button { card.open(event); closeDeck() } label: {
            HStack(spacing: Space.sm) {
                Circle().strokeBorder(event.calendar.color.color, lineWidth: 2).frame(width: 12, height: 12)
                Text(event.title).font(.deckBody).foregroundStyle(Palette.ink.color).lineLimit(1)
                Spacer(minLength: Space.xs)
                if event.link != nil { Image(systemName: "video.fill").font(.deckCaption).foregroundStyle(Palette.inkSoft.color) }
                Text(time).font(.deckMono).foregroundStyle(Palette.inkSoft.color).lineLimit(1).fixedSize()
            }
            .padding(.horizontal, Space.sm)
            .frame(height: 32)
            .background(hovering ? Palette.wellStrong : Palette.well, in: .rect(cornerRadius: Radius.row, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(event.link.map { "Join \(event.title) in \($0.service.rawValue)" } ?? "\(event.title), \(event.calendar.title). Open Calendar")
        .accessibilityLabel("\(event.title), \(time), \(event.calendar.title)")
        .accessibilityHint(event.link == nil ? "Opens Calendar" : "Joins the call")
    }
}

private struct NextEvent: View {
    let card: CalendarCard
    let now: Date
    @Environment(\.closeDeck) private var closeDeck

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let event = card.agenda.next(at: now) {
                countdown(event)
                Text(event.title).font(.deckHeadline).foregroundStyle(Palette.ink.color).lineLimit(2).help(event.title)
                Text(detail(event)).font(.deckMono).foregroundStyle(Palette.inkSoft.color).lineLimit(2)
                Spacer(minLength: 0)
                if let link = event.link {
                    Button { card.open(event); closeDeck() } label: { Label("Join", systemImage: "video.fill") }
                        .buttonStyle(PillButtonStyle(prominent: true))
                        .help("Join in \(link.service.rawValue)")
                }
            } else {
                Image(systemName: "sun.horizon.fill").font(.system(size: 24)).foregroundStyle(card.accent).accessibilityHidden(true)
                Spacer(minLength: 0)
                Text("All clear").font(.deckHeadline).foregroundStyle(Palette.ink.color)
                Text("Nothing planned until the day after tomorrow.").font(.deckCaption).foregroundStyle(Palette.inkSoft.color)
            }
        }
        .padding(Space.lg)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .well()
    }

    @ViewBuilder private func countdown(_ event: CalendarEvent) -> some View {
        let minutes = Agenda.minutes(until: event.start, from: now)
        let (big, small): (String, String) = switch minutes {
        case 0: ("Now", "")
        case ..<60: ("\(minutes)", "min")
        case _ where !card.calendar.isDate(event.start, inSameDayAs: now): ("Tomorrow", "")
        default: ("\(minutes / 60)", minutes % 60 == 0 ? "h" : "h \(minutes % 60) min")
        }
        HStack(alignment: .firstTextBaseline, spacing: Space.xs) {
            Text(big).font(big.count > 3 ? .deckHeadline : .deckMonoLarge).foregroundStyle(Palette.ink.color)
            if !small.isEmpty { Text(small).font(.deckBody).foregroundStyle(Palette.inkSoft.color) }
        }
        .accessibilityElement(children: .combine)
    }

    private func detail(_ event: CalendarEvent) -> String {
        let times = event.start == event.end ? event.start.formatted(date: .omitted, time: .shortened)
            : (event.start..<event.end).formatted(.interval.hour().minute())
        return event.link.map { "\(times), \($0.service.rawValue)" } ?? times
    }
}

private struct AddEvent: View {
    let card: CalendarCard
    @State private var title = ""
    @State private var start = Date.now
    @FocusState private var typing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: Space.md) {
            TextField("Event title", text: $title, prompt: Text("Event title").foregroundStyle(Palette.inkSoft.color))
                .textFieldStyle(.plain)
                .font(.deckBody)
                .foregroundStyle(Palette.ink.color)
                .focused($typing)
                .onSubmit(add)
                .padding(.horizontal, Space.sm)
                .frame(height: 32)
                .background(Palette.well, in: .rect(cornerRadius: Radius.row, style: .continuous))
            DatePicker("Starts", selection: $start)
                .datePickerStyle(.field)
                .font(.deckBody)
                .foregroundStyle(Palette.ink.color)
            Text("Lasts an hour. Change it later in Calendar.").font(.deckCaption).foregroundStyle(Palette.inkSoft.color)
            Spacer(minLength: 0)
            HStack(spacing: Space.sm) {
                Spacer()
                Button("Cancel") { card.isAdding = false }.buttonStyle(PillButtonStyle(prominent: false))
                Button("Add", action: add).buttonStyle(PillButtonStyle(prominent: true))
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear { start = card.suggestedStart; typing = true }
    }

    private func add() { card.add(title: title, start: start) }
}

private struct MonthView: View {
    let card: CalendarCard
    let now: Date

    var body: some View {
        let grid = MonthGrid(for: now, card.calendar)
        let height: CGFloat = grid.weeks.count > 5 ? 22 : 24
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(Array(grid.weekdays.enumerated()), id: \.offset) { Text($0.element).frame(maxWidth: .infinity) }
            }
            .foregroundStyle(Palette.inkSoft.color)
            .frame(height: height)
            .accessibilityHidden(true)
            ForEach(Array(grid.weeks.enumerated()), id: \.offset) { week in
                HStack(spacing: 0) {
                    ForEach(Array(week.element.enumerated()), id: \.offset) { day in
                        if let date = day.element { dayButton(date) } else { Color.clear.frame(maxWidth: .infinity) }
                    }
                }
                .frame(height: height)
            }
        }
        .font(.deckMono)
    }

    private func dayButton(_ date: Date) -> some View {
        let isToday = card.calendar.isDate(date, inSameDayAs: now)
        let isPicked = card.pickedDay.map { card.calendar.isDate(date, inSameDayAs: $0) } ?? false
        let isPast = date < card.calendar.startOfDay(for: now)
        return Button { isPicked || isToday ? card.unpick() : card.pick(date) } label: {
            Text("\(card.calendar.component(.day, from: date))")
                .fontWeight(isToday ? .semibold : .regular)
                .foregroundStyle((isToday ? Palette.inkOnAccent : isPast && !isPicked ? Palette.inkSoft : Palette.ink).color)
                .frame(width: 22, height: 22)
                .background(isToday ? Palette.highlight.color : isPicked ? Palette.wellStrong : .clear, in: Circle())
                .frame(maxWidth: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(date.formatted(date: .complete, time: .omitted) + (isToday ? ", today" : ""))
        .accessibilityAddTraits(isPicked ? .isSelected : [])
    }
}

/// Up to three rows on Home: the rest of today, or else tomorrow.
struct CalendarWidget: View {
    let card: CalendarCard

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = max(context.date, .now)
            let today = card.agenda.day(now, at: now, card.calendar)
            let tomorrow = card.calendar.date(byAdding: .day, value: 1, to: now).map { card.agenda.day($0, at: now, card.calendar) } ?? []
            VStack(alignment: .leading, spacing: Space.xs) {
                if today.isEmpty, tomorrow.isEmpty {
                    VStack(spacing: Space.sm) {
                        Image(systemName: "sun.horizon.fill").font(.system(size: 20)).foregroundStyle(card.accent).accessibilityHidden(true)
                        Text("All clear").font(.deckTitle).foregroundStyle(Palette.ink.color)
                        Text("Nothing today or tomorrow").font(.deckCaption).foregroundStyle(Palette.inkSoft.color)
                    }
                    .frame(maxWidth: .infinity)
                } else if today.isEmpty {
                    Text("Tomorrow").font(.deckCaptionStrong).foregroundStyle(Palette.inkSoft.color).padding(.leading, Space.xs)
                    ForEach(tomorrow.prefix(2)) { EventRow(card: card, event: $0) }
                } else {
                    ForEach(today.prefix(3)) { EventRow(card: card, event: $0) }
                }
            }
            .frame(maxHeight: .infinity)
        }
    }
}

struct CalendarSettings: View {
    let card: CalendarCard

    var body: some View {
        ForEach(card.calendars) { info in
            Toggle(isOn: Binding { !card.hidden.contains(info.id) } set: { card.setShown($0, info) }) {
                Label { Text(info.title) } icon: { Image(systemName: "circle.fill").foregroundStyle(info.color.color) }
            }
        }
    }
}
