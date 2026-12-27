import EventKit
import Foundation

struct Meeting: Equatable, Identifiable {
    enum ID: Codable, Hashable {
        #if DEBUG
        case preview
        #endif
        case event(calendar: String, identifier: String, occurrence: Date?)
    }

    let id: ID
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let participants: [String]
    let conferenceURL: URL?
    let alarmDates: Set<Date>

    static func startsBefore(_ first: Meeting, _ second: Meeting) -> Bool {
        if first.start != second.start { return first.start < second.start }
        return first.title.localizedStandardCompare(second.title) == .orderedAscending
    }

    #if DEBUG
    static func preview(now: Date = .now, minutesUntilStart: Int = 1) -> Meeting {
        let start = now.addingTimeInterval(TimeInterval(minutesUntilStart * 60))
        return Meeting(
            id: .preview,
            title: "Design Review",
            start: start,
            end: start.addingTimeInterval(30 * 60),
            isAllDay: false,
            participants: [],
            conferenceURL: nil,
            alarmDates: []
        )
    }
    #endif
}

extension Meeting {
    static func alarmDates(_ alarms: [EKAlarm], start: Date) -> Set<Date> {
        Set(alarms.compactMap { alarm in
            guard alarm.proximity == .none else { return nil }
            return alarm.absoluteDate ?? start.addingTimeInterval(alarm.relativeOffset)
        })
    }

    init?(event: EKEvent, includeEventsWithoutAttendees: Bool = true, alarmDates: Set<Date> = []) {
        guard event.status != .canceled,
              let calendar = event.calendar,
              let start = event.startDate,
              let end = event.endDate else {
            return nil
        }

        let attendees = event.attendees ?? []
        guard attendees.count > 1 || (attendees.isEmpty && includeEventsWithoutAttendees) else {
            return nil
        }

        let identifier = event.calendarItemExternalIdentifier ?? event.calendarItemIdentifier
        let title = event.title?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.init(
            id: .event(
                calendar: calendar.calendarIdentifier,
                identifier: identifier,
                occurrence: event.occurrenceDate
            ),
            title: title.flatMap { $0.isEmpty ? nil : $0 } ?? String(localized: "Untitled Event"),
            start: start,
            end: end,
            isAllDay: event.isAllDay,
            participants: attendees.compactMap { attendee in
                if let name = attendee.name, !name.isEmpty { return name }
                return attendee.url.scheme == "mailto" ? attendee.url.path(percentEncoded: false) : nil
            },
            conferenceURL: Self.conferenceURL(for: event),
            alarmDates: alarmDates
        )
    }

    private static let linkDetector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    private static let conferenceHosts = [
        "facetime.apple.com", "meet.google.com", "meet.jit.si", "teams.cloud.microsoft",
        "teams.live.com", "teams.microsoft.com", "webex.com", "whereby.com", "zoom.us", "zoomgov.com",
    ]

    private static func conferenceURL(for event: EKEvent) -> URL? {
        func isConferenceURL(_ url: URL) -> Bool {
            guard let host = url.host()?.lowercased(),
                  let scheme = url.scheme?.lowercased(),
                  ["https", "http"].contains(scheme) else {
                return false
            }
            return conferenceHosts.contains { host == $0 || host.hasSuffix("." + $0) }
        }

        if let url = event.url, isConferenceURL(url) {
            return url
        }

        guard let linkDetector else { return nil }
        for text in [event.location, event.notes].compactMap({ $0 }) {
            let matches = linkDetector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            if let url = matches.compactMap(\.url).first(where: isConferenceURL) {
                return url
            }
        }
        return nil
    }
}
