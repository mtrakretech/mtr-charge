# MTR Charge

A local-only native SwiftUI battery utility for iPhone (iOS 18+). It offers a simple Home screen with one-tap alert setup, charge-target and low-battery controls, quick presets, a test alarm, a local history chart, charging sessions, a manual battery-health journal, and an ActivityKit charging card for the Lock Screen and Dynamic Island.

## Easy setup

1. Open **Home** and tap **Turn On Alerts**.
2. Allow **iPhone Alarms** and **Notifications** when iPhone asks.
3. Adjust the charge target with the large minus/plus buttons, slider, or a quick preset.
4. Tap **Test Alarm** to hear your chosen alarm.

**Settings** includes **Auto**, **Light**, and **Dark** appearance, per-alert customization, Shortcuts setup, and background status. **History** keeps battery readings, charging sessions, and the manual health journal.

## Alarm sounds and AlarmKit

The app ships three long alarm tones (Classic, Beacon, Gentle), each 28.8 seconds and under Apple's 30-second notification sound limit. **Play Long Preview** loops the selected tone until you tap **Stop Sound**.

On **iOS 26 and later**, after you allow iPhone Alarms, battery alerts use Apple's AlarmKit system alarm. The alarm plays your chosen tone through the system alarm UI, overrides Silent and Focus, and keeps ringing until you stop it. **iPhone Alarm** uses Apple's default alarm tone. There is no separate entitlement to request; the app includes `NSAlarmKitUsageDescription` and asks for alarm authorization.

On **iOS 18–25**, or if AlarmKit is unavailable or denied, alerts fall back to local notifications with the long alarm sound played once (up to 29 seconds). The Silent option never schedules an AlarmKit alarm.

## Run

On a Mac with Xcode 26 or later and XcodeGen installed:

```sh
swift test
python Tools/generate_alarm_sounds.py
xcodegen generate
open MTRCharge.xcodeproj
```

Choose your team for both targets and run on a physical iPhone. The Simulator may report an unknown battery level and does not verify threshold behavior, AlarmKit ringing, or custom alarm sounds on real hardware.

## Alerts and background behavior

The app samples iOS battery events while running and requests discretionary Background App Refresh checks. iOS can delay or skip those checks, especially if Background App Refresh is off or the app has been force-quit. AlarmKit does not add continuous battery monitoring; an alarm is scheduled when a check or Shortcuts action runs and detects the threshold. The Live Activity shows the last reading and its time; it cannot monitor the battery by itself. Charge target and full charge require external power; low battery requires the phone to be unplugged. Alerts rearm when a reading moves at least two points back across the threshold. The app cannot change the system charge limit or read Battery Health, cycle count, or charging wattage through public iOS APIs.

To use battery events from the system while the app is closed, create a personal Battery Level automation in Shortcuts. Set the trigger to **Equals** at the matching percentage, choose **Run Immediately**, and add **MTR Charge → Run Battery Alert** with the corresponding alert selected. Update both the automation and the app if you change a threshold. The app includes the same setup steps under Settings.

Charging session durations cover only observed readings. Clearing battery history also clears sessions, but keeps manual capacity and cycle-count entries.

## GitHub Actions and TestFlight

- App record: `MTR Charge` (`work.mtrsoft.charge`). Embedded WidgetKit extension: `work.mtrsoft.charge.liveactivity`.
- The **iOS build and TestFlight** workflow runs the Swift package tests on Linux and uses Xcode on macOS to compile the app and extension. Run it manually from `main` with **publish** enabled to sign and upload a build. The workflow assigns a unique build number per run and attempt. If one macOS runner is slow to start, select the other architecture in **mac_runner** when dispatching.
- Signing uses the Actions variable `APPLE_TEAM_ID` and repository secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, and `ASC_PRIVATE_KEY` (the full `.p8` file). The App Store Connect team API key needs permission for automatic provisioning and cloud distribution signing. An App Manager key can upload but did not have cloud signing access for this team.
- The signed workflow uploads for TestFlight processing. It does not assign external testers or submit for App Review.
- On iPhone, verify each alarm tone, AlarmKit authorization and ringing, the Shortcuts automation with the app closed and the screen locked, and Live Activity refresh/stale behavior before inviting testers.
