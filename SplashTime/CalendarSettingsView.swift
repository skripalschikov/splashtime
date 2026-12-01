import AppKit
import EventKit
import SwiftUI

struct CalendarSettingsView: View {
    @Bindable var calendar: CalendarReminders
    let connectCalendar: () -> Void

    var body: some View {
        Form {
            if calendar.authorization == .fullAccess {
                calendarOptions
            } else {
                accessPrompt
            }

            Section("Meeting Detection") {
                Toggle("Include events without attendees", isOn: $calendar.includeEventsWithoutAttendees)
                    .toggleStyle(.switch)
            }

            Section("Reminders") {
                LabeledContent("Show before meeting") {
                    HStack(spacing: 8) {
                        Text("\(calendar.reminderLeadMinutes) min")
                            .monospacedDigit()

                        Stepper(
                            "Minutes before meeting",
                            value: Binding(
                                get: { calendar.reminderLeadMinutes },
                                set: calendar.setReminderLeadMinutes
                            ),
                            in: CalendarReminders.reminderLeadMinutesRange
                        )
                        .labelsHidden()
                        .accessibilityValue(Text("\(calendar.reminderLeadMinutes) min"))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var calendarOptions: some View {
        Section {
            if calendar.calendars.isEmpty {
                Text("Add a calendar in Calendar or Internet Accounts to see it here.")
                    .foregroundStyle(.secondary)
            }

            ForEach(calendar.calendars) { option in
                Toggle(
                    isOn: Binding(
                        get: { calendar.isCalendarEnabled(option.id) },
                        set: { calendar.setCalendarEnabled($0, id: option.id) }
                    )
                ) {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(Color(nsColor: option.color))
                            .frame(width: 9, height: 9)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.title)
                            if !option.account.isEmpty && option.account != option.title {
                                Text(option.account)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .toggleStyle(.switch)
            }
        } header: {
            Text("Calendars")
        } footer: {
            if !calendar.calendars.isEmpty {
                Text("Selected calendars appear in the menu and trigger reminders.")
            }
        }
    }

    private var accessPrompt: some View {
        ContentUnavailableView {
            if calendar.authorization == .restricted {
                Label("Calendar Access Restricted", systemImage: "calendar.badge.exclamationmark")
            } else {
                Label("Calendar Access Required", systemImage: "calendar")
            }
        } description: {
            switch calendar.authorization {
            case .denied:
                Text("Allow SplashTime in System Settings → Privacy & Security → Calendars to use your calendar.")
            case .restricted:
                Text("macOS restricts calendar access for this account.")
            default:
                Text("Connect your calendars to see your meetings and get reminders.")
            }
        } actions: {
            switch calendar.authorization {
            case .notDetermined, .writeOnly:
                if calendar.requestingAccess {
                    ProgressView("Requesting calendar access…")
                } else {
                    Button("Connect Calendar…", action: connectCalendar)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            case .denied:
                Button("Open Calendar Privacy Settings…", action: openCalendarPrivacySettings)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            default:
                EmptyView()
            }

            if let error = calendar.accessError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(24)
    }

    private func openCalendarPrivacySettings() {
        let workspace = NSWorkspace.shared
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"),
           workspace.open(url) {
            return
        }
        if let app = workspace.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            workspace.openApplication(at: app, configuration: .init(), completionHandler: nil)
        }
    }
}

@MainActor
final class SettingsWindowController: NSWindowController, NSWindowDelegate {
    private let calendar: CalendarReminders
    private var isOpen = false

    init(calendar: CalendarReminders) {
        self.calendar = calendar

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 540),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "SplashTime Settings")
        window.contentMinSize = NSSize(width: 420, height: 320)
        window.collectionBehavior = [.moveToActiveSpace]
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self

        let content = NSHostingView(rootView: CalendarSettingsView(calendar: calendar) { [weak self] in
            self?.connectCalendar()
        })
        content.sizingOptions = []
        window.contentView = content
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func showSettings() {
        isOpen = true
        calendar.refresh()
        bringToFront()
    }

    private func connectCalendar() {
        calendar.requestAccess { [weak self] in
            guard let self, isOpen else { return }
            bringToFront()
        }
    }

    private func bringToFront() {
        guard let window else { return }

        window.makeKeyAndOrderFront(nil)
        let app = NSApplication.shared
        if !app.isActive {
            window.orderFrontRegardless()
            app.activate()
        }
    }

    func windowDidBecomeKey(_ notification: Notification) {
        calendar.refresh()
    }

    func windowWillClose(_ notification: Notification) {
        isOpen = false
    }
}
