import Foundation

struct ReminderSchedule {
    struct Snooze: Codable, Equatable {
        let meetingStart: Date
        let until: Date
    }

    struct SavedState: Codable, Equatable {
        var acknowledged: Set<Meeting.ID> = []
        var snoozed: [Meeting.ID: Snooze] = [:]
    }

    static let defaultLeadMinutes = 1
    static let snoozeDuration: TimeInterval = 60

    private(set) var saved: SavedState
    private(set) var due: [Meeting] = []
    private var scheduledStarts: [Meeting.ID: Date] = [:]

    init(saved: SavedState = SavedState()) {
        self.saved = saved
    }

    var earliestPendingStart: Date? {
        (due.map(\.start) + saved.snoozed.values.map(\.meetingStart) + scheduledStarts.values).min()
    }

    mutating func update(
        _ meetings: [Meeting],
        now: Date,
        leadTime: TimeInterval = TimeInterval(defaultLeadMinutes * 60),
        missedSince: Date? = nil
    ) -> Date? {
        let visibleStarts = Dictionary(uniqueKeysWithValues: due.map { ($0.id, $0.start) })
        var nextDue: [Meeting] = []
        var nextFire: Date?
        var nextScheduledStarts: [Meeting.ID: Date] = [:]
        var activeSnoozes: [Meeting.ID: Snooze] = [:]
        var encountered: Set<Meeting.ID> = []

        for meeting in meetings where !saved.acknowledged.contains(meeting.id) {
            guard encountered.insert(meeting.id).inserted else { continue }

            if let snooze = saved.snoozed[meeting.id], snooze.meetingStart == meeting.start {
                activeSnoozes[meeting.id] = snooze
                if snooze.until <= now {
                    nextDue.append(meeting)
                } else {
                    nextFire = min(nextFire ?? snooze.until, snooze.until)
                }
            } else if visibleStarts[meeting.id] == meeting.start {
                nextDue.append(meeting)
            } else {
                let fire = meeting.start.addingTimeInterval(-leadTime)
                if fire > now {
                    nextScheduledStarts[meeting.id] = meeting.start
                    nextFire = min(nextFire ?? fire, fire)
                } else if meeting.start >= now {
                    nextDue.append(meeting)
                } else if meeting.end > now {
                    let wasScheduled = scheduledStarts[meeting.id] == meeting.start
                    let missedDuringSleep = missedSince.map { fire >= $0 } ?? false
                    if wasScheduled || missedDuringSleep {
                        nextDue.append(meeting)
                    }
                }
            }
        }

        saved.snoozed = activeSnoozes
        scheduledStarts = nextScheduledStarts
        due = nextDue.sorted(by: Meeting.startsBefore)
        return nextFire
    }

    mutating func acknowledge(_ meetings: [Meeting]) {
        for meeting in meetings {
            saved.acknowledged.insert(meeting.id)
            saved.snoozed.removeValue(forKey: meeting.id)
        }
    }

    mutating func snooze(_ meetings: [Meeting], now: Date) {
        let until = now.addingTimeInterval(Self.snoozeDuration)
        for meeting in meetings where !saved.acknowledged.contains(meeting.id) {
            saved.snoozed[meeting.id] = Snooze(meetingStart: meeting.start, until: until)
        }
    }
}
