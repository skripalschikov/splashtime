import Foundation
import UserNotifications

struct AdvanceNotificationSettings: Equatable {
    var enabled = true
    var useCalendarTimes = true
    var leadMinutes = 10

    static let leadMinutesRange = 1...60

    static func load(from defaults: UserDefaults) -> Self {
        var settings = Self()
        settings.enabled = defaults.object(forKey: "advanceNotificationsEnabled") as? Bool ?? settings.enabled
        settings.useCalendarTimes = defaults.object(forKey: "useCalendarReminderTimes") as? Bool ?? settings.useCalendarTimes
        let minutes = defaults.integer(forKey: "advanceNotificationLeadMinutes")
        if leadMinutesRange.contains(minutes) { settings.leadMinutes = minutes }
        return settings
    }

    func save(to defaults: UserDefaults) {
        defaults.set(enabled, forKey: "advanceNotificationsEnabled")
        defaults.set(useCalendarTimes, forKey: "useCalendarReminderTimes")
        defaults.set(leadMinutes, forKey: "advanceNotificationLeadMinutes")
    }

    func dates(for meeting: Meeting) -> Set<Date> {
        guard enabled else { return [] }
        if useCalendarTimes && !meeting.alarmDates.isEmpty { return meeting.alarmDates }
        return [meeting.start.addingTimeInterval(-TimeInterval(leadMinutes * 60))]
    }
}

// Remember only the bounds of the search. Re-read the events themselves on every refresh.
struct CalendarAlarmWindow {
    let refreshBy: Date
    private let lastStart: Date?

    init(dayEnd: Date, meetings: [Meeting]) {
        refreshBy = dayEnd.addingTimeInterval(-3600)
        lastStart = meetings.lazy.map(\.start).max()
    }

    func searchEnd(dayEnd: Date) -> Date {
        guard let lastStart, lastStart >= dayEnd else { return dayEnd }
        return lastStart.addingTimeInterval(1)
    }
}

struct AdvanceNotificationSchedule {
    static let deliveryGrace: TimeInterval = 60

    private struct Alarm: Hashable {
        let id: Meeting.ID
        let start: Date
        let fire: Date
    }

    private enum Status { case pending, delivered }
    private var alarms: [Alarm: Status] = [:]

    // Share the overlay timer. Recheck the calendar before delivery so a cancelled
    // or moved meeting never leaves a stale request in Notification Center.
    mutating func update(
        _ meetings: [Meeting],
        now: Date,
        scanStarted: Date,
        settings: AdvanceNotificationSettings,
        fullScreenLead: TimeInterval,
        saved: ReminderSchedule.SavedState,
        notify: (Meeting) -> Void
    ) -> Date? {
        var next: [Alarm: Status] = [:]
        var nextFire: Date?
        for meeting in meetings where !saved.acknowledged.contains(meeting.id) && meeting.end > now {
            let fullScreen = meeting.start.addingTimeInterval(-fullScreenLead)
            let snooze = saved.snoozed[meeting.id]
            for fire in settings.dates(for: meeting) {
                let alarm = Alarm(id: meeting.id, start: meeting.start, fire: fire)
                guard next[alarm] == nil else { continue }
                // Keep delivered alarms while the meeting is tracked, even if the clock moves back.
                if alarms[alarm] == .delivered {
                    next[alarm] = .delivered
                    continue
                }
                guard fire != fullScreen else { continue }
                if let snooze, snooze.meetingStart == meeting.start,
                   abs(snooze.until.timeIntervalSince(fire)) < 1 { continue }
                if fire > now {
                    next[alarm] = .pending
                    nextFire = min(nextFire ?? fire, fire)
                } else if (alarms[alarm] == .pending || fire >= scanStarted)
                            && now.timeIntervalSince(fire) < Self.deliveryGrace {
                    next[alarm] = .delivered
                    notify(meeting)
                }
            }
        }
        alarms = next
        return nextFire
    }
}

enum MeetingNotification {
    static func request(for meeting: Meeting) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = meeting.title
        content.body = meeting.start.formatted(date: .abbreviated, time: meeting.isAllDay ? .omitted : .shortened)
        content.interruptionLevel = .active
        return UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
    }
}
