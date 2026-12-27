<img src="docs/app-icon.png" width="96" height="96" alt="SplashTime app icon">

# SplashTime

**Never miss a meeting.**

SplashTime is a lightweight menu bar app for macOS. By default, it shows a full-screen reminder on every connected display one minute before a meeting. The reminder stays visible until you dismiss it or snooze it for a minute.

## Features

- See the meeting title, start time, and duration, plus participants and a video call link when available.
- Check today's meetings from the menu bar, or see tomorrow's first meeting when there are none today.
- Choose which calendars to use and how early reminders appear.
- Get optional macOS notifications at the reminder times set in your calendar.
- Start SplashTime automatically when you log in.

## Getting started

SplashTime runs on macOS 14 or later. Click its menu bar icon, choose **Connect Calendar…**, and grant access from the Settings window.

SplashTime works with the calendars you already use on your Mac, including synced Google and Outlook calendars. Your calendar data and preferences stay on your Mac.

## Advance notifications

Advance notifications are on by default. Once SplashTime has calendar access, macOS asks for permission to send notifications.

While SplashTime is running, it uses each reminder time available in Calendar. Meetings without reminders get a notification 10 minutes before they start. In **Settings → Reminders**, you can change this interval, use it for every meeting, or turn off advance notifications.

If a notification and the full-screen reminder coincide, only the full-screen reminder appears. SplashTime leaves notifications from other calendar apps unchanged.

## Build from source

Open `SplashTime.xcodeproj` in Xcode 16 or later. Select the **SplashTime** scheme and **My Mac**, then press **Run**.

Run the unit tests from the project directory with `swift test`.

Run `./scripts/build-dmg.sh` to build a universal Release DMG in `build/`. To package an existing Release app, pass its path as the argument.

## License

SplashTime is available under the [MIT License](LICENSE).
