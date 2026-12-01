import Foundation
import Testing
@testable import SplashTime

struct ReminderScheduleTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    @Test(arguments: [1, 5])
    func showsReminderAtSelectedLeadTime(minutes: Int) {
        let meeting = makeMeeting("Planning", start: start)
        let leadTime = TimeInterval(minutes * 60)
        let reminderTime = start.addingTimeInterval(-leadTime)
        var schedule = ReminderSchedule()

        let deadline = schedule.update([meeting], now: reminderTime.addingTimeInterval(-1), leadTime: leadTime)
        #expect(deadline == reminderTime)
        #expect(schedule.due.isEmpty)

        let nextDeadline = schedule.update([meeting], now: reminderTime, leadTime: leadTime)
        #expect(nextDeadline == nil)
        #expect(schedule.due == [meeting])
    }

    @Test func groupsSimultaneousMeetingsAndDeduplicatesByID() {
        let planning = makeMeeting("Planning", start: start)
        let review = makeMeeting("Review", start: start)
        var schedule = ReminderSchedule()

        _ = schedule.update([review, planning, review], now: start)

        #expect(schedule.due == [planning, review])
    }

    @Test func keepsVisibleReminderAndAddsNextMeeting() {
        let planning = makeMeeting("Planning", start: start)
        let review = makeMeeting("Review", start: planning.end.addingTimeInterval(60))
        var schedule = ReminderSchedule()

        _ = schedule.update([planning, review], now: start)
        #expect(schedule.due == [planning])

        _ = schedule.update([planning, review], now: planning.end.addingTimeInterval(1))
        #expect(schedule.due == [planning, review])
    }

    @Test func lateTimerShowsScheduledMeetingWhileItIsInProgress() {
        let meeting = makeMeeting("Planning", start: start)
        var schedule = ReminderSchedule()

        let deadline = schedule.update([meeting], now: start.addingTimeInterval(-120))
        #expect(deadline == start.addingTimeInterval(-60))
        #expect(schedule.earliestPendingStart == meeting.start)

        _ = schedule.update([meeting], now: start.addingTimeInterval(1))
        #expect(schedule.due == [meeting])
    }

    @Test func lateTimerSkipsAMeetingThatHasEnded() {
        let meeting = makeMeeting("Planning", start: start)
        var schedule = ReminderSchedule()

        _ = schedule.update([meeting], now: start.addingTimeInterval(-120))
        _ = schedule.update([meeting], now: meeting.end)

        #expect(schedule.due.isEmpty)
        #expect(schedule.earliestPendingStart == nil)
    }

    @Test func openingAppDuringAMeetingSkipsAnUnscheduledReminder() {
        let meeting = makeMeeting("Planning", start: start)
        var schedule = ReminderSchedule()

        _ = schedule.update([meeting], now: start.addingTimeInterval(1))

        #expect(schedule.due.isEmpty)
    }

    @Test func wakeShowsOnlyMissedRemindersForMeetingsStillInProgress() {
        let sleepingSince = start.addingTimeInterval(-120)
        let earlier = makeMeeting("Earlier", start: sleepingSince)
        let ended = makeMeeting("Ended", start: start, duration: 60)
        let ongoing = makeMeeting("Ongoing", start: start)
        var schedule = ReminderSchedule()

        _ = schedule.update([earlier, ended, ongoing], now: ended.end, missedSince: sleepingSince)

        #expect(schedule.due == [ongoing])
    }

    @Test func reschedulingAndCancellationReplaceTheDeadline() {
        let meeting = makeMeeting("Planning", start: start)
        let rescheduled = makeMeeting("Planning", start: start.addingTimeInterval(1200))
        var schedule = ReminderSchedule()

        _ = schedule.update([meeting], now: start)
        #expect(schedule.due == [meeting])

        let deadline = schedule.update([rescheduled], now: start)
        #expect(deadline == rescheduled.start.addingTimeInterval(-60))
        #expect(schedule.due.isEmpty)

        let cancelled = schedule.update([], now: start)
        #expect(cancelled == nil)
    }

    @Test func lateTimerDiscardsTheOldTimeOfARescheduledMeeting() {
        let meeting = makeMeeting("Planning", start: start)
        let rescheduled = makeMeeting("Planning", start: start.addingTimeInterval(-300))
        var schedule = ReminderSchedule()

        _ = schedule.update([meeting], now: start.addingTimeInterval(-120))
        _ = schedule.update([rescheduled], now: start.addingTimeInterval(1))

        #expect(schedule.due.isEmpty)
    }

    @Test func snoozeSurvivesRestartAndRepeatsUntilAcknowledged() throws {
        let meeting = makeMeeting("Planning", start: start)
        var schedule = ReminderSchedule()
        _ = schedule.update([meeting], now: start)
        schedule.snooze([meeting], now: start)

        let stored = try PropertyListEncoder().encode(schedule.saved)
        let state = try PropertyListDecoder().decode(ReminderSchedule.SavedState.self, from: stored)
        var restored = ReminderSchedule(saved: state)

        let snoozedUntil = start.addingTimeInterval(60)
        let deadline = restored.update([meeting], now: start.addingTimeInterval(30))
        #expect(deadline == snoozedUntil)
        #expect(restored.due.isEmpty)

        _ = restored.update([meeting], now: snoozedUntil)
        #expect(restored.due == [meeting])

        restored.snooze([meeting], now: snoozedUntil)
        let secondDeadline = restored.update([meeting], now: snoozedUntil)
        #expect(secondDeadline == snoozedUntil.addingTimeInterval(60))
        #expect(restored.due.isEmpty)

        _ = restored.update([meeting], now: snoozedUntil.addingTimeInterval(60))
        #expect(restored.due == [meeting])

        restored.acknowledge([meeting])
        let nextDeadline = restored.update([meeting], now: snoozedUntil.addingTimeInterval(60))
        #expect(nextDeadline == nil)
        #expect(restored.due.isEmpty)
        #expect(restored.saved.snoozed.isEmpty)
    }

    @Test func acknowledgementStaysDismissedAfterRestart() throws {
        let meeting = makeMeeting("Planning", start: start)
        var schedule = ReminderSchedule()
        _ = schedule.update([meeting], now: start)
        schedule.acknowledge([meeting])
        _ = schedule.update([meeting], now: start)
        #expect(schedule.due.isEmpty)

        let stored = try PropertyListEncoder().encode(schedule.saved)
        let state = try PropertyListDecoder().decode(ReminderSchedule.SavedState.self, from: stored)
        var restored = ReminderSchedule(saved: state)
        let deadline = restored.update([meeting], now: start)

        #expect(deadline == nil)
        #expect(restored.due.isEmpty)
    }
}
