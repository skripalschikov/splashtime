import EventKit
import Foundation
import Testing
import UserNotifications
@testable import SplashTime

struct AdvanceNotificationTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func before(_ minutes: Int) -> Date {
        start.addingTimeInterval(-TimeInterval(minutes * 60))
    }

    private struct Delivery {
        var schedule = AdvanceNotificationSchedule()
        var settings = AdvanceNotificationSettings()
        var saved = ReminderSchedule.SavedState()
        var delivered: [Meeting] = []

        @discardableResult
        mutating func check(
            _ meetings: [Meeting], at now: Date, scanStarted: Date? = nil, lead: TimeInterval = 60
        ) -> Date? {
            schedule.update(
                meetings, now: now, scanStarted: scanStarted ?? now, settings: settings,
                fullScreenLead: lead, saved: saved
            ) {
                delivered.append($0)
            }
        }
    }

    @Test func resolvesRelativeAndAbsoluteCalendarAlarmsAndIgnoresLocationTriggers() {
        let location = EKAlarm(relativeOffset: 0)
        location.proximity = .enter
        let alarms = [
            EKAlarm(relativeOffset: -1800), EKAlarm(absoluteDate: before(5)),
            EKAlarm(relativeOffset: -300), location,
        ]
        #expect(Meeting.alarmDates(alarms, start: start) == [before(30), before(5)])
    }

    @Test func dailySearchKeepsDistantMeetingsWithEarlyAlarmsInRange() {
        let dayEnd = start.addingTimeInterval(86400)
        let meeting = makeMeeting("Travel", start: dayEnd.addingTimeInterval(86400), alarmDates: [start])
        let window = CalendarAlarmWindow(dayEnd: dayEnd, meetings: [meeting])
        #expect(window.searchEnd(dayEnd: dayEnd) > meeting.start)
        #expect(window.refreshBy < dayEnd)
        let empty = CalendarAlarmWindow(dayEnd: dayEnd, meetings: [])
        #expect(empty.searchEnd(dayEnd: dayEnd) == dayEnd)

        var delivery = Delivery()
        let next = delivery.check([meeting], at: before(1))
        #expect(next == start)
        delivery.check([meeting], at: start.addingTimeInterval(2))
        #expect(delivery.delivered == [meeting])
    }

    @Test func respectsChangedAlarmTimesAndKeepsAnAtStartAlarm() {
        let original = makeMeeting("Planning", start: start, alarmDates: [before(15)])
        let changed = makeMeeting("Planning", start: start, alarmDates: [start])
        var delivery = Delivery()
        delivery.check([original], at: before(30))
        let next = delivery.check([changed], at: before(15))
        #expect(next == start)
        delivery.check([changed], at: start)
        #expect(delivery.delivered == [changed])
    }

    @Test func sendsEachCalendarReminderOnceAndLeavesFullScreenIndependent() {
        let meeting = makeMeeting("Review", start: start, alarmDates: [before(30), before(5), before(1)])
        var delivery = Delivery()
        var overlay = ReminderSchedule()
        let first = delivery.check([meeting], at: before(60))
        #expect(first == before(30))
        let second = delivery.check([meeting, meeting], at: before(30).addingTimeInterval(0.25))
        #expect(second == before(5))
        delivery.check([meeting], at: before(10))
        #expect(delivery.delivered == [meeting])
        let last = delivery.check([meeting], at: before(5))
        #expect(last == nil)
        delivery.check([meeting], at: before(1))
        _ = overlay.update([meeting], now: before(1))
        #expect(delivery.delivered == [meeting, meeting])
        #expect(overlay.due == [meeting])
    }

    @Test func defaultsToTenMinutesOnlyWhenThereAreNoCalendarAlarms() {
        let plain = makeMeeting("Review", start: start)
        let past = makeMeeting("Planning", start: start, alarmDates: [before(30)])
        let collision = makeMeeting("Standup", start: start, alarmDates: [before(1)])
        var delivery = Delivery()
        let meetings = [plain, past, collision]
        delivery.check(meetings, at: before(15))
        delivery.check(meetings, at: before(10))
        delivery.check(meetings, at: before(1))
        #expect(delivery.delivered == [plain])
    }

    @Test func changingSettingsReplacesCalendarTimesAndDisablingCancelsPendingBanners() {
        let meeting = makeMeeting("Review", start: start, alarmDates: [before(30), before(5)])
        var delivery = Delivery()
        delivery.check([meeting], at: before(60))
        delivery.settings.useCalendarTimes = false
        delivery.settings.leadMinutes = 15
        let next = delivery.check([meeting], at: before(30))
        #expect(next == before(15))
        delivery.check([meeting], at: before(15))
        delivery.settings.useCalendarTimes = true
        delivery.check([meeting], at: before(10))
        delivery.settings.enabled = false
        delivery.check([meeting], at: before(5))
        #expect(delivery.delivered == [meeting])
    }

    @Test func skipsCoincidentFixedReminderAndSnooze() {
        let meeting = makeMeeting("Review", start: start)
        var delivery = Delivery()
        let next = delivery.check([meeting], at: before(15), lead: 600)
        #expect(next == nil)

        let other = makeMeeting("Planning", start: start, alarmDates: [start])
        delivery.check([other], at: before(2))
        delivery.saved.snoozed[other.id] = .init(meetingStart: start, until: start)
        delivery.check([other], at: start)
        #expect(delivery.delivered.isEmpty)
    }

    @Test func preservesSeparateMeetingsAndTimesAfterTheOverlayUnlessAcknowledged() {
        let first = makeMeeting("Planning", start: start, alarmDates: [before(10), before(2)])
        let second = makeMeeting("Review", start: start, alarmDates: [before(10), start])
        var delivery = Delivery()
        let meetings = [first, second]
        delivery.check(meetings, at: before(15), lead: 300)
        delivery.check(meetings, at: before(10), lead: 300)
        delivery.saved.acknowledged.insert(second.id)
        delivery.check(meetings, at: before(2), lead: 300)
        delivery.check(meetings, at: start, lead: 300)
        #expect(delivery.delivered == [first, second, first])
    }

    @Test func rechecksMovedAndCancelledMeetingsAtDelivery() {
        let original = makeMeeting("Planning", start: start)
        let moved = makeMeeting("Planning", start: start.addingTimeInterval(300))
        let cancelled = makeMeeting("Review", start: start)
        var delivery = Delivery()
        delivery.check([original, cancelled], at: before(15))
        let next = delivery.check([moved], at: before(10))
        #expect(next == before(5))
        delivery.check([moved], at: before(5))
        #expect(delivery.delivered == [moved])
    }

    @Test func deliversAnAlarmFirstSeenAtItsDeadlineOnlyOnce() {
        let meeting = makeMeeting("Planning", start: start)
        var delivery = Delivery()
        delivery.check([meeting, meeting], at: before(10))
        delivery.check([meeting], at: before(10))
        #expect(delivery.delivered == [meeting])
    }

    @Test func deliversAlarmsThatFallDuringTheFirstCalendarReadWithoutReplayingEarlierOnes() {
        let meeting = makeMeeting("Planning", start: start, alarmDates: [before(10), before(10).addingTimeInterval(-5)])
        var delivery = Delivery()
        delivery.check([meeting], at: before(10).addingTimeInterval(1), scanStarted: before(10).addingTimeInterval(-1))
        #expect(delivery.delivered == [meeting])
    }

    @Test func movingTheClockBackDoesNotReplayAnAlarmOrSkipTheNextOne() {
        let meeting = makeMeeting("Planning", start: start, alarmDates: [before(10), before(5)])
        var delivery = Delivery()
        delivery.check([meeting], at: before(15))
        delivery.check([meeting], at: before(10))
        let next = delivery.check([meeting], at: before(12))
        #expect(next == before(5))
        delivery.check([meeting], at: before(10))
        delivery.check([meeting], at: before(5))
        #expect(delivery.delivered == [meeting, meeting])
    }

    @Test func wakeSkipsStaleBannersAndKeepsFutureAlarms() {
        let meeting = makeMeeting("Planning", start: start, alarmDates: [before(30), before(10), before(5)])
        var delivery = Delivery()
        delivery.check([meeting], at: before(60))
        delivery.check([meeting], at: before(8))
        #expect(delivery.delivered.isEmpty)
        delivery.check([meeting], at: before(5))
        #expect(delivery.delivered == [meeting])
    }

    @Test func notificationsDefaultToCalendarTimesWithATenMinuteFallback() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let initial = AdvanceNotificationSettings.load(from: defaults)
        #expect(initial.enabled)
        #expect(initial.useCalendarTimes)
        #expect(initial.leadMinutes == 10)
    }

    @Test func disablingNotificationsPersistsAcrossLaunches() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let changed = AdvanceNotificationSettings(enabled: false, useCalendarTimes: false, leadMinutes: 25)
        changed.save(to: defaults)
        let restored = AdvanceNotificationSettings.load(from: defaults)
        #expect(restored == changed)
        #expect(restored.dates(for: makeMeeting("Planning", start: start)).isEmpty)
    }

    @Test func usesANormalLocalNotificationWithOnlyTitleAndTime() {
        let meeting = makeMeeting("Planning", start: start)
        let request = MeetingNotification.request(for: meeting)
        #expect(request.content.title == meeting.title)
        #expect(request.content.body == start.formatted(date: .abbreviated, time: .shortened))
        #expect(request.content.interruptionLevel == .active)
        #expect(request.content.userInfo.isEmpty)
        #expect(request.trigger == nil)
    }
}
