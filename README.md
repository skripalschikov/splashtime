<img src="docs/app-icon.png" width="96" height="96" alt="SplashTime app icon">

# SplashTime

**Never miss a meeting.**

SplashTime lives in your Mac’s menu bar. One minute before a meeting, it shows a full-screen reminder on every display. The reminder stays visible until you dismiss it or snooze it for a minute.

The reminder shows the meeting title, start time, and duration, along with participants and a link to join the call when available.

## Your day at a glance

Click the menu bar icon to see today’s meetings. If your day is clear, SplashTime shows your first meeting tomorrow.

SplashTime sends a macOS notification at each reminder time in your calendar. If a meeting has no reminders, you’ll get a heads-up 10 minutes before it starts. In **Settings → Reminders**, you can adjust the timing or keep just the full-screen reminder.

## Getting started

Requires macOS 14 or later.

1. [Download the latest release](https://github.com/skripalschikov/splashtime/releases/latest), open the DMG, and drag SplashTime to Applications.
2. Open SplashTime, click its menu bar icon, and choose **Connect Calendar…**.
3. Grant calendar access and select the calendars you want to use.

Choose **Launch at Login** from the menu bar to start SplashTime automatically.

## Calendars and privacy

SplashTime works with calendars already on your Mac, including Google and Outlook calendars synced with Apple Calendar. It reads events locally and stores your preferences on your Mac. No SplashTime account is needed.

## Build from source

Open `SplashTime.xcodeproj` in Xcode 16 or later. Select the **SplashTime** scheme and **My Mac**, then press **Run**.

- Run the unit tests with `swift test`.
- Build a universal DMG in `build/` with `./scripts/build-dmg.sh`. To package an existing Release app, pass its path to the script.

## License

SplashTime is available under the [MIT License](LICENSE).
