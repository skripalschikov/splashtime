import AppKit
import EventKit
import ServiceManagement
import UserNotifications

@main
@MainActor
struct SplashTime {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        withExtendedLifetime(delegate) {
            app.run()
        }
    }
}

@MainActor
private final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, UNUserNotificationCenterDelegate {
    private let overlay = ReminderOverlay()
    private lazy var calendar = CalendarReminders { [weak self] in self?.present($0) }
    private lazy var settings = SettingsWindowController(calendar: calendar)
    private let loginService = SMAppService.mainApp
    private var statusItem: NSStatusItem?
    private var agendaItems: [NSMenuItem] = []
    private var calendarItem: NSMenuItem?
    private var loginItem: NSMenuItem?
    #if DEBUG
    private var testTimer: Timer?
    #endif

    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = SplashTimeMark.makeImage(template: true)
        item.button?.toolTip = "SplashTime"

        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false

        let calendarItem = menuItem("Connect Calendar…", action: #selector(openSettings(_:)))
        menu.addItem(calendarItem)
        self.calendarItem = calendarItem

        let loginItem = menuItem("Launch at Login", action: #selector(toggleLaunchAtLogin(_:)))
        menu.addItem(loginItem)
        self.loginItem = loginItem
        menu.addItem(.separator())

        #if DEBUG
        menu.addItem(menuItem("Show Test Reminder", action: #selector(showTestReminder(_:))))
        menu.addItem(menuItem("Show Test Reminder in 5 Seconds", action: #selector(scheduleTestReminder(_:))))
        menu.addItem(.separator())
        #endif

        menu.addItem(menuItem("About SplashTime", action: #selector(showAbout(_:))))

        let settingsItem = menuItem("Settings…", action: #selector(openSettings(_:)))
        settingsItem.keyEquivalent = ","
        menu.addItem(settingsItem)

        let quit = NSMenuItem(
            title: "Quit SplashTime",
            action: #selector(NSApplication.terminate(_:)),
            keyEquivalent: "q"
        )
        quit.target = NSApplication.shared
        menu.addItem(quit)

        item.menu = menu
        statusItem = item
        calendar.refresh()
        calendar.checkNotificationAccess()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .list])
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        calendar.checkNotificationAccess()
        calendar.refresh()
        calendarItem?.isHidden = calendar.hasEnabledCalendars
        switch calendar.authorization {
        case .fullAccess:
            calendarItem?.title = calendar.calendars.isEmpty ? "No Calendars Available…" : "Choose Calendars…"
        case .restricted:
            calendarItem?.title = "Calendar Access Restricted…"
        case .denied:
            calendarItem?.title = "Calendar Access Required…"
        default:
            calendarItem?.title = "Connect Calendar…"
        }
        loginItem?.state = switch loginService.status {
        case .enabled: .on
        case .requiresApproval: .mixed
        default: .off
        }
        updateAgenda(in: menu)
    }

    private func updateAgenda(in menu: NSMenu) {
        for item in agendaItems {
            menu.removeItem(item)
        }
        agendaItems.removeAll()

        guard let agenda = calendar.agenda() else { return }
        switch agenda {
        case let .today(meetings, dayStart):
            agendaItems = [.sectionHeader(title: String(localized: "Today"))]
            agendaItems += meetings.map { agendaItem(for: $0, dayStart: dayStart) }
        case let .tomorrow(meeting):
            let date = meeting.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
            agendaItems = [
                .sectionHeader(title: String(localized: "Tomorrow · \(date)")),
                agendaItem(for: meeting),
            ]
        case .empty:
            agendaItems = [.sectionHeader(title: String(localized: "No meetings today or tomorrow"))]
        }

        agendaItems.append(.separator())
        for (index, item) in agendaItems.enumerated() {
            menu.insertItem(item, at: index)
        }
    }

    private func agendaItem(for meeting: Meeting, dayStart: Date? = nil) -> NSMenuItem {
        let time: String
        if meeting.isAllDay {
            time = String(localized: "All day")
        } else if let dayStart, meeting.start < dayStart {
            time = meeting.start.formatted(date: .abbreviated, time: .shortened)
        } else {
            time = meeting.start.formatted(date: .omitted, time: .shortened)
        }

        let title = meeting.title.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let shortenedTitle = title.count > 72 ? String(title.prefix(72)) + "…" : title
        let item = NSMenuItem(title: "\(time)   \(shortenedTitle)", action: nil, keyEquivalent: "")
        item.isEnabled = false
        item.toolTip = "\(time)   \(title)"
        return item
    }

    private func menuItem(_ title: String, action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    private func present(_ meetings: [Meeting]) {
        guard !meetings.isEmpty else {
            overlay.hide()
            return
        }
        #if DEBUG
        testTimer?.invalidate()
        testTimer = nil
        #endif
        overlay.show(meetings, acknowledge: { [weak self] in
            self?.calendar.acknowledge(meetings)
        }, snooze: { [weak self] in
            self?.calendar.snooze(meetings)
        })
    }

    @objc private func openSettings(_ sender: NSMenuItem) {
        settings.showSettings()
    }

    @objc private func showAbout(_ sender: NSMenuItem) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let credits = NSAttributedString(
            string: String(localized: "View on GitHub"),
            attributes: [
                .font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize),
                .link: "https://github.com/skripalschikov/splashtime",
                .paragraphStyle: paragraph,
            ]
        )

        var options: [NSApplication.AboutPanelOptionKey: Any] = [.credits: credits]
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let icon = NSImage(contentsOf: url) {
            options[.applicationIcon] = icon
        }

        let app = NSApplication.shared
        app.orderFrontStandardAboutPanel(options: options)
        app.activate()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        do {
            if loginService.status == .enabled || loginService.status == .requiresApproval {
                try loginService.unregister()
            } else {
                try loginService.register()
                if loginService.status == .requiresApproval {
                    SMAppService.openSystemSettingsLoginItems()
                }
            }
        } catch {
            if loginService.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else {
                showError("Couldn’t Change Launch at Login", detail: error.localizedDescription)
            }
        }
    }

    private func showError(_ title: String, detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        NSApplication.shared.activate()
        alert.runModal()
    }

    #if DEBUG
    @objc private func showTestReminder(_ sender: Any?) {
        let previousMeeting = (sender as? Timer)?.userInfo as? Meeting
        testTimer?.invalidate()
        testTimer = nil
        guard !overlay.isPresenting else { return }

        let meeting = previousMeeting ?? .preview(minutesUntilStart: calendar.reminderLeadMinutes)
        overlay.show([meeting], acknowledge: { [weak self] in
            self?.overlay.hide()
        }, snooze: { [weak self] in
            guard let self else { return }
            self.overlay.hide()
            self.scheduleTestReminder(after: ReminderSchedule.snoozeDuration, meeting: meeting)
        })
    }

    @objc private func scheduleTestReminder(_ sender: NSMenuItem) {
        scheduleTestReminder(after: 5)
    }

    private func scheduleTestReminder(after delay: TimeInterval, meeting: Meeting? = nil) {
        testTimer?.invalidate()
        let timer = Timer(
            timeInterval: delay,
            target: self,
            selector: #selector(showTestReminder(_:)),
            userInfo: meeting,
            repeats: false
        )
        testTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }
    #endif
}
