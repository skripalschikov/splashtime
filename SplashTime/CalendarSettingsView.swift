import AppKit
import EventKit
import SwiftUI

@Observable
final class SettingsNavigation {
    enum Tab { case calendars, reminders }
    var selectedTab = Tab.calendars
}

struct CalendarSettingsView: View {
    @Bindable var calendar: CalendarReminders
    @Bindable var navigation: SettingsNavigation
    let connectCalendar: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Picker("Settings", selection: $navigation.selectedTab) {
                Text("Calendars").tag(SettingsNavigation.Tab.calendars)
                Text("Reminders").tag(SettingsNavigation.Tab.reminders)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            .padding(.top, 16)

            switch navigation.selectedTab {
            case .calendars:
                Form {
                    if calendar.authorization == .fullAccess {
                        calendarOptions
                    } else {
                        accessPrompt
                    }

                    Section("Meeting Detection") {
                        Toggle("Include events without attendees", isOn: $calendar.includeEventsWithoutAttendees)
                    }
                }
            case .reminders:
                Form {
                    Section("Full-Screen Reminder") {
                        minutesRow("Show before meeting", value: Binding(
                            get: { calendar.reminderLeadMinutes },
                            set: calendar.setReminderLeadMinutes
                        ), range: CalendarReminders.reminderLeadMinutesRange)
                    }
                    advanceNotifications
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .toggleStyle(.switch)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var advanceNotifications: some View {
        Section {
            Toggle("Show advance notifications", isOn: $calendar.notifications.enabled)
            if calendar.notifications.enabled {
                Toggle("Use calendar reminder times", isOn: $calendar.notifications.useCalendarTimes)
                minutesRow(
                    calendar.notifications.useCalendarTimes ? "Default time before meeting" : "Show before meeting",
                    value: $calendar.notifications.leadMinutes,
                    range: AdvanceNotificationSettings.leadMinutesRange
                )
                if calendar.notificationAccess == .denied {
                    Text("Allow notifications from SplashTime in System Settings.")
                        .foregroundStyle(.secondary)
                    Button("Open Notification Settings…") {
                        openSystemSettings("com.apple.Notifications-Settings.extension")
                    }
                } else if let error = calendar.notificationError {
                    Text(error).foregroundStyle(.secondary)
                } else if calendar.notificationAccess == .notDetermined {
                    Button("Allow Notifications…") {
                        calendar.checkNotificationAccess(request: true)
                    }
                }
                #if DEBUG
                if calendar.canNotify {
                    Button("Send Test Notification", action: calendar.showTestNotification)
                }
                #endif
            }
        } header: {
            Text("System Notifications")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if calendar.notifications.enabled {
                    if calendar.notifications.useCalendarTimes {
                        Text("The default time applies only to meetings without calendar reminders.")
                    }
                    Text("When times match, only the full-screen reminder appears.")
                } else {
                    Text("Get a macOS notification in addition to the full-screen reminder.")
                }
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func minutesRow(_ title: LocalizedStringKey, value: Binding<Int>, range: ClosedRange<Int>) -> some View {
        LabeledContent(title) {
            HStack(spacing: 8) {
                Text("\(value.wrappedValue) min")
                    .monospacedDigit()
                Stepper(title, value: value, in: range)
                    .labelsHidden()
                    .accessibilityValue(Text("\(value.wrappedValue) min"))
            }
        }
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
                Button("Open Calendar Privacy Settings…") {
                    openSystemSettings("com.apple.preference.security?Privacy_Calendars")
                }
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

    private func openSystemSettings(_ pane: String) {
        let workspace = NSWorkspace.shared
        if let url = URL(string: "x-apple.systempreferences:\(pane)"),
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
    private let navigation = SettingsNavigation()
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

        let view = CalendarSettingsView(calendar: calendar, navigation: navigation) { [weak self] in
            self?.connectCalendar()
        }
        let content = NSHostingView(rootView: view)
        content.sizingOptions = []
        window.contentView = content
    }

    required init?(coder: NSCoder) {
        return nil
    }

    func showSettings() {
        isOpen = true
        calendar.refresh()
        if !calendar.hasEnabledCalendars { navigation.selectedTab = .calendars }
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
        calendar.checkNotificationAccess()
        calendar.refresh()
    }

    func windowWillClose(_ notification: Notification) {
        isOpen = false
    }
}
