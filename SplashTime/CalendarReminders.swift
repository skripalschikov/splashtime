import AppKit
import EventKit
import Observation

@MainActor
@Observable
final class CalendarReminders: NSObject {
    struct CalendarOption: Equatable, Identifiable {
        let id: String
        let title: String
        let account: String
        let color: NSColor
    }

    private static let stateKey = "calendarReminderState"
    private static let excludedCalendarsKey = "excludedCalendarIDs"
    private static let includeEventsWithoutAttendeesKey = "includeEventsWithoutAttendees"
    private static let reminderLeadMinutesKey = "reminderLeadMinutes"
    static let reminderLeadMinutesRange = 1...60
    private let eventStore = EKEventStore()
    private let present: ([Meeting]) -> Void
    private let defaults = UserDefaults.standard
    @ObservationIgnored private var schedule: ReminderSchedule
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var sleepStarted: Date?
    @ObservationIgnored private var eventCalendars: [EKCalendar] = []
    private var excludedCalendarIDs: Set<String>

    private(set) var authorization: EKAuthorizationStatus = .notDetermined
    private(set) var calendars: [CalendarOption] = []
    private(set) var requestingAccess = false
    private(set) var accessError: String?
    private(set) var reminderLeadMinutes: Int
    var includeEventsWithoutAttendees: Bool {
        didSet {
            guard includeEventsWithoutAttendees != oldValue else { return }
            defaults.set(includeEventsWithoutAttendees, forKey: Self.includeEventsWithoutAttendeesKey)
            refresh()
        }
    }

    init(present: @escaping ([Meeting]) -> Void) {
        self.present = present
        let defaults = UserDefaults.standard
        let saved = defaults.data(forKey: Self.stateKey).flatMap {
            try? PropertyListDecoder().decode(ReminderSchedule.SavedState.self, from: $0)
        }
        schedule = ReminderSchedule(saved: saved ?? .init())
        excludedCalendarIDs = Set(defaults.stringArray(forKey: Self.excludedCalendarsKey) ?? [])
        includeEventsWithoutAttendees = defaults.object(forKey: Self.includeEventsWithoutAttendeesKey) as? Bool ?? true
        let leadMinutes = defaults.integer(forKey: Self.reminderLeadMinutesKey)
        reminderLeadMinutes = Self.reminderLeadMinutesRange.contains(leadMinutes)
            ? leadMinutes : ReminderSchedule.defaultLeadMinutes
        super.init()

        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(refreshOnNotification(_:)),
            name: .EKEventStoreChanged, object: eventStore
        )
        center.addObserver(
            self, selector: #selector(refreshOnNotification(_:)),
            name: .NSSystemClockDidChange, object: nil
        )
        center.addObserver(
            self, selector: #selector(refreshOnNotification(_:)),
            name: .NSSystemTimeZoneDidChange, object: nil
        )
        let workspaceCenter = NSWorkspace.shared.notificationCenter
        workspaceCenter.addObserver(
            self, selector: #selector(willSleep(_:)),
            name: NSWorkspace.willSleepNotification, object: nil
        )
        workspaceCenter.addObserver(
            self, selector: #selector(didWake(_:)),
            name: NSWorkspace.didWakeNotification, object: nil
        )
    }

    var hasEnabledCalendars: Bool {
        calendars.contains { isCalendarEnabled($0.id) }
    }

    func isCalendarEnabled(_ id: String) -> Bool {
        !excludedCalendarIDs.contains(id)
    }

    func setCalendarEnabled(_ enabled: Bool, id: String) {
        guard enabled != isCalendarEnabled(id) else { return }
        if enabled {
            excludedCalendarIDs.remove(id)
        } else {
            excludedCalendarIDs.insert(id)
        }
        defaults.set(excludedCalendarIDs.sorted(), forKey: Self.excludedCalendarsKey)
        refresh()
    }

    func setReminderLeadMinutes(_ minutes: Int) {
        guard Self.reminderLeadMinutesRange.contains(minutes), minutes != reminderLeadMinutes else { return }
        reminderLeadMinutes = minutes
        defaults.set(minutes, forKey: Self.reminderLeadMinutesKey)
        refresh()
    }

    func agenda(now: Date = .now) -> CalendarAgenda? {
        guard authorization == .fullAccess, hasEnabledCalendars else { return nil }
        return CalendarAgenda(now: now, calendar: .autoupdatingCurrent, fetch: readMeetings(in:))
    }

    func requestAccess(completion: @escaping @MainActor () -> Void) {
        guard !requestingAccess else { return }
        refresh()
        guard authorization == .notDetermined || authorization == .writeOnly else { return }
        accessError = nil
        requestingAccess = true
        eventStore.requestFullAccessToEvents { [weak self] _, error in
            Task { @MainActor in
                guard let self else { return }
                self.requestingAccess = false
                self.refresh()
                if self.authorization == .notDetermined || self.authorization == .writeOnly {
                    self.accessError = error?.localizedDescription
                }
                completion()
            }
        }
    }

    func acknowledge(_ meetings: [Meeting]) {
        schedule.acknowledge(meetings)
        save()
        refresh()
    }

    func snooze(_ meetings: [Meeting]) {
        schedule.snooze(meetings, now: .now)
        save()
        refresh()
    }

    func refresh(missedSince: Date? = nil) {
        timer?.invalidate()
        timer = nil
        let previousDue = schedule.due
        updateCalendars()

        guard authorization == .fullAccess else {
            schedule = ReminderSchedule(saved: schedule.saved)
            if !previousDue.isEmpty { present([]) }
            return
        }

        let now = Date.now
        let start = min(now, schedule.earliestPendingStart ?? now, missedSince ?? now)
            .addingTimeInterval(-1)
        let end = now.addingTimeInterval(24 * 60 * 60)
        let meetings = readMeetings(in: start..<end)
        let previousSaved = schedule.saved
        let leadTime = TimeInterval(reminderLeadMinutes * 60)
        let deadline = schedule.update(meetings, now: .now, leadTime: leadTime, missedSince: missedSince)
        if schedule.saved != previousSaved { save() }
        if schedule.due != previousDue { present(schedule.due) }

        let refreshBy = end.addingTimeInterval(-leadTime)
        let timer = Timer(fire: min(deadline ?? refreshBy, refreshBy), interval: 0, repeats: false) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func updateCalendars() {
        let status = EKEventStore.authorizationStatus(for: .event)
        if status != authorization {
            authorization = status
            accessError = nil
        }

        eventCalendars = status == .fullAccess ? eventStore.calendars(for: .event) : []
        let options = eventCalendars.map { calendar in
            CalendarOption(
                id: calendar.calendarIdentifier,
                title: calendar.title,
                account: calendar.source?.title ?? "",
                color: calendar.cgColor.flatMap { NSColor(cgColor: $0) } ?? .controlAccentColor
            )
        }
        .sorted {
            let accountOrder = $0.account.localizedStandardCompare($1.account)
            if accountOrder != .orderedSame { return accountOrder == .orderedAscending }
            return $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        if options != calendars { calendars = options }
    }

    private func readMeetings(in range: Range<Date>) -> [Meeting] {
        let enabledCalendars = eventCalendars.filter { isCalendarEnabled($0.calendarIdentifier) }
        guard !enabledCalendars.isEmpty else { return [] }
        let predicate = eventStore.predicateForEvents(
            withStart: range.lowerBound, end: range.upperBound, calendars: enabledCalendars
        )
        return eventStore.events(matching: predicate).compactMap { event in
            Meeting(event: event, includeEventsWithoutAttendees: includeEventsWithoutAttendees)
        }
    }

    private func save() {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        if let data = try? encoder.encode(schedule.saved) {
            defaults.set(data, forKey: Self.stateKey)
        }
    }

    @objc private nonisolated func refreshOnNotification(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.refresh() }
    }

    @objc private nonisolated func willSleep(_ notification: Notification) {
        let now = Date.now
        DispatchQueue.main.async { [weak self] in self?.sleepStarted = now }
    }

    @objc private nonisolated func didWake(_ notification: Notification) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let missedSince = sleepStarted
            sleepStarted = nil
            refresh(missedSince: missedSince)
        }
    }
}

enum CalendarAgenda {
    case today([Meeting], dayStart: Date)
    case tomorrow(Meeting)
    case empty

    init(now: Date, calendar: Calendar, fetch: (Range<Date>) -> [Meeting]) {
        guard let today = calendar.dateInterval(of: .day, for: now),
              let tomorrow = calendar.dateInterval(of: .day, for: today.end) else {
            self = .empty
            return
        }

        let meetings = fetch(today.start..<tomorrow.end).sorted(by: Meeting.startsBefore)
        var seen: Set<Meeting.ID> = []
        let todaysMeetings = meetings.filter { meeting in
            meeting.start < today.end &&
                (meeting.start >= today.start || meeting.end > today.start) &&
                seen.insert(meeting.id).inserted
        }

        if !todaysMeetings.isEmpty {
            self = .today(todaysMeetings, dayStart: today.start)
        } else if let next = meetings.first(where: { $0.start >= tomorrow.start && $0.start < tomorrow.end }) {
            self = .tomorrow(next)
        } else {
            self = .empty
        }
    }
}
