---
id: "008"
name: access-the-app-during-work
status: accepted
created: 2026-10-29
updated: 2026-11-28
---

# Intent: Access the app during work

## Problem

The author uses a text calculator for quick calculations during work and wants control over how the app is opened and accessed.

## Proposed outcome

Users can access the app through the Dock or menu bar, open it from any app with a global hotkey, and have it open at login.

## Affected users and systems

The author and other Mac users with the same use cases; the macOS Dock, menu bar, global hotkeys, and login.

## Constraints

- The app appears either in the Dock or in the menu bar. Show in Menu Bar is off by default.
- Enabling Show in Menu Bar moves the app from the Dock to the menu bar; disabling it moves the app back.
- The menu bar icon menu opens the window, opens Settings, and quits the app.
- A global hotkey opens the app from any other app. Launch at Login opens the app when the user logs in to macOS.
- Users configure the global hotkey in Settings. No global hotkey is configured by default.
- The app keeps running when the last window closes, with Show in Menu Bar on or off.
- The global hotkey and Open Solvr bring an open window to the front, and create a window only when none is open.
- A global hotkey requires Command, Option, or Control. Shift alone is not enough. The app does not check whether another app or macOS already uses the combination, and Settings says so. When the hotkey fails to register, the app says so.
- Launch at Login is available only when the app runs from `/Applications`. Elsewhere, Settings disables the option and explains why. The app reports a failed registration.

## Open questions

None.
