# MTR Charge

A local-only native SwiftUI battery utility for iPhone (iOS 18+). It offers separate charge-target, low-battery and 100% alerts, three bundled alert sounds, a silent option, notification testing, a local history chart, and an ActivityKit charging card for the Lock Screen and Dynamic Island.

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

## TestFlight

- App record: `MTR Charge` (`work.mtrsoft.charge`). Embedded WidgetKit extension: `work.mtrsoft.charge.liveactivity`.
- On Codemagic, `ios-check` runs the rules tests and compiles the iOS targets without signing. `ios-testflight` uses the existing `TaskFlow Codemagic Admin` integration name from the MTR Pass reference. It requires App Store distribution profiles for **both** bundle identifiers.
- The signed workflow uploads to App Store Connect for TestFlight processing. It does not assign external testers or submit for App Review. Increase `CURRENT_PROJECT_VERSION` in `project.yml` for subsequent uploads.
- On iPhone, verify each test tone, the Shortcuts automation with the app closed and the screen locked, and Live Activity refresh/stale behavior before inviting testers.
