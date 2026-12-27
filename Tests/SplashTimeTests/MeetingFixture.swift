import Foundation
@testable import SplashTime

func makeMeeting(
    _ title: String, start: Date, duration: TimeInterval = 30 * 60, alarmDates: Set<Date> = []
) -> Meeting {
    Meeting(
        id: .event(calendar: "test-calendar", identifier: title, occurrence: nil),
        title: title,
        start: start,
        end: start.addingTimeInterval(duration),
        isAllDay: false,
        participants: [],
        conferenceURL: nil,
        alarmDates: alarmDates
    )
}
