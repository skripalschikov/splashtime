import AppKit
import SwiftUI

@MainActor
final class ReminderOverlay: NSObject {
    private var reminder: ReminderView?
    private var panels: [CGDirectDisplayID: OverlayPanel] = [:]

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(updateDisplays(_:)),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    #if DEBUG
    var isPresenting: Bool { reminder != nil }
    #endif

    func show(
        _ meetings: [Meeting],
        acknowledge: @escaping () -> Void,
        snooze: @escaping () -> Void
    ) {
        let view = ReminderView(meetings: meetings, acknowledge: acknowledge, snooze: snooze)
        reminder = view
        for panel in panels.values {
            panel.update(view)
        }
        updateDisplays()
    }

    func hide() {
        reminder = nil
        for panel in panels.values {
            panel.close()
        }
        panels.removeAll()
    }

    @objc private func updateDisplays(_ notification: Notification? = nil) {
        guard let reminder else { return }

        let showingNewReminder = panels.isEmpty
        let screenNumber = NSDeviceDescriptionKey("NSScreenNumber")
        var currentPanels: [CGDirectDisplayID: OverlayPanel] = [:]
        for screen in NSScreen.screens {
            guard let displayID = screen.deviceDescription[screenNumber] as? CGDirectDisplayID else {
                continue
            }

            if let panel = panels.removeValue(forKey: displayID) {
                panel.setFrame(screen.frame, display: true)
                currentPanels[displayID] = panel
            } else {
                let panel = OverlayPanel(screen: screen, reminder: reminder)
                panel.orderFrontRegardless()
                currentPanels[displayID] = panel
            }
        }

        let removedKeyPanel = panels.values.contains(where: \.isKeyWindow)
        for panel in panels.values {
            panel.close()
        }
        panels = currentPanels

        if showingNewReminder || removedKeyPanel {
            let pointer = NSEvent.mouseLocation
            let panel = panels.values.first { $0.frame.contains(pointer) } ?? panels.values.first
            panel?.makeKey()
        }
    }
}

@MainActor
private final class OverlayPanel: NSPanel {
    // Escape, Return, and keypad Enter as reported by AppKit.
    private static let acknowledgmentKeys: Set<String> = ["\u{1b}", "\r", "\u{03}"]
    private let hostingView: OverlayHostingView

    override var canBecomeKey: Bool { true }

    init(screen: NSScreen, reminder: ReminderView) {
        hostingView = OverlayHostingView(rootView: reminder)
        super.init(
            contentRect: screen.frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        title = "Meeting Reminder"
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        level = .modalPanel
        animationBehavior = .none
        appearance = NSAppearance(named: .darkAqua)

        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .transient, .ignoresCycle]

        contentView = hostingView
        setFrame(screen.frame, display: false)
    }

    func update(_ reminder: ReminderView) {
        hostingView.rootView = reminder
    }

    override func sendEvent(_ event: NSEvent) {
        guard event.type == .keyDown,
              event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty,
              let key = event.charactersIgnoringModifiers,
              Self.acknowledgmentKeys.contains(key) else {
            super.sendEvent(event)
            return
        }

        if !event.isARepeat {
            hostingView.rootView.acknowledge()
        }
    }
}

private final class OverlayHostingView: NSHostingView<ReminderView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
