import Foundation
import Testing
@testable import SplashTime

struct CalendarAgendaTests {
    private let utc = TimeZone(secondsFromGMT: 0)!

    @Test func showsTodaysMeetingsInOrderIncludingOvernightEvents() throws {
        let midnight = try date("2026-03-08T00:00:00Z")
        let overnight = makeMeeting("Overnight", start: midnight.addingTimeInterval(-900))
        let morning = makeMeeting("Morning", start: midnight.addingTimeInterval(9 * 3600))
        let afternoon = makeMeeting("Afternoon", start: midnight.addingTimeInterval(14 * 3600))
        let endedAtMidnight = makeMeeting("Yesterday", start: midnight.addingTimeInterval(-1800))
        let tomorrow = makeMeeting("Tomorrow", start: midnight.addingTimeInterval(24 * 3600))

        let agenda = CalendarAgenda(now: morning.start, calendar: calendar(in: utc)) { _ in
            [afternoon, tomorrow, overnight, endedAtMidnight, morning, morning]
        }

        guard case let .today(meetings, dayStart) = agenda else {
            Issue.record("Expected today's meetings")
            return
        }
        #expect(meetings == [overnight, morning, afternoon])
        #expect(dayStart == midnight)
    }

    @Test func showsFirstMeetingTomorrowWhenTodayIsEmpty() throws {
        let today = try date("2026-03-08T10:00:00Z")
        let first = makeMeeting("Morning", start: try date("2026-03-09T08:00:00Z"))
        let later = makeMeeting("Afternoon", start: try date("2026-03-09T14:00:00Z"))

        let agenda = CalendarAgenda(now: today, calendar: calendar(in: utc)) { _ in [later, first] }

        guard case let .tomorrow(meeting) = agenda else {
            Issue.record("Expected tomorrow's first meeting")
            return
        }
        #expect(meeting == first)
    }

    @Test func emptyAgendaOmitsEventsBeyondTomorrow() throws {
        let today = try date("2026-03-08T10:00:00Z")
        let later = makeMeeting("Later", start: try date("2026-03-10T00:00:00Z"))

        let agenda = CalendarAgenda(now: today, calendar: calendar(in: utc)) { _ in [later] }

        guard case .empty = agenda else {
            Issue.record("Expected an empty agenda")
            return
        }
    }

    @Test func usesLocalDayBoundariesAcrossDaylightSavingTime() throws {
        let today = try date("2026-03-08T12:00:00Z")
        let zone = try #require(TimeZone(identifier: "America/New_York"))
        let dayStart = try date("2026-03-08T05:00:00Z")
        let endOfTomorrow = try date("2026-03-10T04:00:00Z")

        _ = CalendarAgenda(now: today, calendar: calendar(in: zone)) { range in
            #expect(range == dayStart..<endOfTomorrow)
            return []
        }
    }

    private func calendar(in zone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar
    }

    private func date(_ iso8601: String) throws -> Date {
        try #require(ISO8601DateFormatter().date(from: iso8601))
    }
}
