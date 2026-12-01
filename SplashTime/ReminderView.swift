import SwiftUI

private let reminderAccent = Color(red: 0.73, green: 0.82, blue: 1)
private let reminderSecondaryText = Color(red: 0.68, green: 0.71, blue: 0.77)

struct ReminderView: View {
    let meetings: [Meeting]
    let acknowledge: () -> Void
    let snooze: () -> Void

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack {
            Color.black.opacity(reduceTransparency ? 1 : 0.80)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 28) {
                header

                ViewThatFits(in: .vertical) {
                    meetingList
                    ScrollView {
                        meetingList
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { actions }
                    VStack(alignment: .leading, spacing: 12) { actions }
                }
            }
            .padding(40)
            .frame(maxWidth: 720, alignment: .leading)
            .foregroundStyle(.primary)
            .background(.black, in: RoundedRectangle(cornerRadius: 28))
            .environment(\.colorScheme, .dark)
            .padding(24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(spacing: 14) {
            Image(nsImage: SplashTimeMark.makeImage(template: false))
                .renderingMode(.original)
                .resizable()
                .interpolation(.high)
                .frame(width: 46, height: 46)
                .accessibilityHidden(true)

            Text(meetings.count == 1 ? "Meeting Reminder" : "Meeting Reminders")
                .font(.headline)
                .foregroundStyle(reminderSecondaryText)
        }
    }

    private var meetingList: some View {
        VStack(alignment: .leading, spacing: 30) {
            ForEach(meetings) { meeting in
                MeetingDetails(meeting: meeting, prominent: meetings.count == 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var actions: some View {
        Button(action: acknowledge) {
            Text("OK")
                .frame(minWidth: 88)
        }
        .buttonStyle(ReminderButtonStyle())

        Button("Remind in 1 minute", action: snooze)
            .buttonStyle(ReminderButtonStyle(prominent: false))
    }
}

private struct MeetingDetails: View {
    let meeting: Meeting
    let prominent: Bool

    @ScaledMetric(relativeTo: .largeTitle) private var meetingTitleSize = 40.0
    @ScaledMetric(relativeTo: .title2) private var listTitleSize = 26.0

    var body: some View {
        VStack(alignment: .leading, spacing: prominent ? 20 : 12) {
            Text(meeting.title)
                .font(.system(size: prominent ? meetingTitleSize : listTitleSize, weight: .semibold))
                .tracking(prominent ? -0.8 : -0.35)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 20) { timingLabels }
                VStack(alignment: .leading, spacing: 8) { timingLabels }
            }
            .font(prominent ? .title2 : .title3)
            .foregroundStyle(reminderSecondaryText)

            if !meeting.participants.isEmpty || meeting.conferenceURL != nil {
                VStack(alignment: .leading, spacing: 10) {
                    if !meeting.participants.isEmpty {
                        let names = ListFormatter.localizedString(byJoining: meeting.participants)
                        Label(names, systemImage: "person.2")
                            .accessibilityLabel("Participants: \(names)")
                    }

                    if let conferenceURL = meeting.conferenceURL {
                        Label {
                            Text(conferenceURL.absoluteString)
                                .textSelection(.enabled)
                        } icon: {
                            Image(systemName: "video")
                        }
                        .accessibilityLabel("Video conference: \(conferenceURL.absoluteString)")
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(reminderSecondaryText)
            }
        }
        .font(.title3)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var timingLabels: some View {
        Label {
            Text(meeting.isAllDay ? "All day · \(start)" : "Starts at \(start)")
                .monospacedDigit()
        } icon: {
            Image(systemName: "clock")
        }
        if let duration {
            Label(duration, systemImage: "hourglass")
        }
    }

    private var start: String {
        if meeting.isAllDay {
            return meeting.start.formatted(date: .abbreviated, time: .omitted)
        }
        return meeting.start.formatted(date: .omitted, time: .shortened)
    }

    private var duration: String? {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = meeting.isAllDay ? [.day] : [.day, .hour, .minute]
        formatter.unitsStyle = .full
        return formatter.string(from: meeting.start, to: meeting.end)
    }
}

private struct ReminderButtonStyle: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.semibold))
            .foregroundStyle(prominent ? Color(red: 0.07, green: 0.12, blue: 0.22) : .primary)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(minHeight: 52)
            .background(prominent ? reminderAccent : .clear, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}
