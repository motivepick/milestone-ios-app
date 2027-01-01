# Milestone for iOS

A native SwiftUI client of [Milestone](https://milestone.yaskovdev.com), a simple TODO list. It is made to groom the tasks on the go: add, reorder, close, delete, set a due date.

The back end is [milestone-back-end](https://github.com/motivepick/milestone-back-end), the web app is [milestone-web-app](https://github.com/motivepick/milestone-web-app).

## Requirements

- Xcode 27 or newer (it must support the iOS version of your iPhone)
- iOS 18 or newer

## Run in the simulator

Open `Milestone.xcodeproj` and run the `Milestone` scheme, or:

```sh
xcodebuild -project Milestone.xcodeproj -scheme Milestone -destination 'platform=iOS Simulator,name=iPhone 13 mini' test
```

The app talks to the production back end. To use a local one, set `MILESTONE_API_URL` in the scheme (Product → Scheme → Edit Scheme → Run → Environment Variables), e.g. `http://localhost:3000/api`. The UI tests read it from `TEST_RUNNER_MILESTONE_API_URL`.

## Install on your iPhone with a free Apple ID

1. Connect the iPhone with a cable once, unlock it and tap Trust.
2. Open Device Hub (Window → Device Hub in Xcode 27, it replaced Devices and Simulators), select the iPhone and enable connecting via network, so the cable is not needed any more.
3. On the iPhone enable Settings → Privacy & Security → Developer Mode (it shows up after Xcode prepares the device). The iOS version must be supported by the installed Xcode.
4. Add your Apple ID in Xcode → Settings → Apple Accounts. In the `Milestone` target, Signing & Capabilities, choose your Personal Team, do the same for the `MilestoneWidget` target. If the bundle ID is taken, change it to something unique (the widget's ID must start with the app's one, and the App Group and the Keychain group in `*.entitlements` must be changed too).
5. Select the iPhone as the run destination and run the app.
6. On the iPhone allow the developer in Settings → General → VPN & Device Management.

From the command line (find the device ID with `xcrun devicectl list devices`):

```sh
xcodebuild -project Milestone.xcodeproj -scheme Milestone -destination 'platform=iOS,name=<iPhone name>' \
  -derivedDataPath build -allowProvisioningUpdates build
xcrun devicectl device install app --device <device ID> build/Build/Products/Debug-iphoneos/Milestone.app
```

An app signed with a free Apple ID works for 7 days, then install it again.

## How it works

- Logging in: "Try without logging in" creates a temporary user, GitHub login goes through `ASWebAuthenticationSession`. The back end passes the token as `motive://login?token=…`, the app keeps it in the Keychain and sends it in the `Authorization` cookie.
- Changes show at once and are rolled back if the back end does not accept them.
- The first page of the inbox is cached on disk, so the app shows the tasks right away when it starts.
- The widget (`MilestoneWidget`) shows the first tasks and closes them with an App Intent. It reads the cached tasks from the App Group `group.com.yaskovdev.milestone` and the token from the shared Keychain group, the code both targets need is in `Shared`. The app reloads the widget after every change, and opens on `milestone://new-task` (the "+" in the widget) and `milestone://task/<id>`.
