# MTR Charge

A local-only native SwiftUI battery utility for iPhone (iOS 18+). It offers separate charge-target, low-battery and 100% alerts, three bundled alert sounds, a silent option, notification testing, a local history chart, and an ActivityKit charging card for the Lock Screen and Dynamic Island.

The Alerts tab includes Everyday, Travel, and Overnight presets, plus a check that shows when a Shortcuts action last ran and its result. History includes charging sessions and a separate manual battery-health journal. While charging, the dashboard and Live Activity can show an estimated range to the charge target. A forecast requires recent, consistent readings from the current session and may change as charging slows.

## Run

On a Mac with Xcode 26 or later and XcodeGen installed:

```sh
swift test
xcodegen generate
open MTRCharge.xcodeproj
```

Choose your team for both targets and run on a physical iPhone. The Simulator may report an unknown battery level and does not verify threshold behavior on real hardware.

## Alerts and background behavior

The app samples iOS battery events while running and requests discretionary Background App Refresh checks. iOS can delay or skip those checks, especially if Background App Refresh is off or the app has been force-quit. The Live Activity shows the last reading and its time; it cannot monitor the battery by itself. Charge target and full charge require external power; low battery requires the phone to be unplugged. Alerts rearm when a reading moves at least two points back across the threshold. The app cannot change the system charge limit or read Battery Health, cycle count, or charging wattage through public iOS APIs.

To use battery events from the system while the app is closed, create a personal Battery Level automation in Shortcuts. Set the trigger to **Equals** at the matching percentage, choose **Run Immediately**, and add **MTR Charge → Run Battery Alert** with the corresponding alert selected. Update both the automation and the app if you change a threshold. The app includes the same setup steps under Alerts.

Charging session durations cover only observed readings. Clearing battery history also clears sessions, but keeps manual capacity and cycle-count entries.

## GitHub Actions and TestFlight

- App record: `MTR Charge` (`work.mtrsoft.charge`). Embedded WidgetKit extension: `work.mtrsoft.charge.liveactivity`.
- The **iOS build and TestFlight** workflow runs the Swift package tests on Linux and uses Xcode on macOS to compile the app and extension. Run it manually from `main` with **publish** enabled to sign and upload a build. The workflow assigns a unique build number per run and attempt. If one macOS runner is slow to start, select the other architecture in **mac_runner** when dispatching.
- Signing uses the Actions variable `APPLE_TEAM_ID` and repository secrets `ASC_KEY_ID`, `ASC_ISSUER_ID`, and `ASC_PRIVATE_KEY` (the full `.p8` file). The App Store Connect team API key needs permission for automatic provisioning and cloud distribution signing. An App Manager key can upload but did not have cloud signing access for this team.
- The signed workflow uploads for TestFlight processing. It does not assign external testers or submit for App Review.
- On iPhone, verify each test tone, the Shortcuts automation with the app closed and the screen locked, and Live Activity refresh/stale behavior before inviting testers.
