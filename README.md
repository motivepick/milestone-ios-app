# Milestone for iOS

A native SwiftUI client of [Milestone](https://milestone.yaskovdev.com), a simple TODO list. It is made to groom the tasks on the go: add, reorder, close, delete, set a due date.

The back end is [motive-back-end](https://github.com/motivepick/motive-back-end), the web app is [motive-web-app](https://github.com/motivepick/motive-web-app).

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
2. In Xcode choose Window → Devices and Simulators, select the iPhone and check Connect via network, so the cable is not needed any more.
3. On the iPhone enable Settings → Privacy & Security → Developer Mode (it shows up after Xcode prepares the device).
4. In the `Milestone` target, Signing & Capabilities, choose your Personal Team. If the bundle ID is taken, change it to something unique.
5. Select the iPhone as the run destination and run the app.
6. On the iPhone allow the developer in Settings → General → VPN & Device Management.

An app signed with a free Apple ID works for 7 days, then run it from Xcode again.

## How it works

- Logging in: "Try without logging in" creates a temporary user, GitHub login goes through `ASWebAuthenticationSession`. The back end passes the token as `motive://login?token=…`, the app keeps it in the Keychain and sends it in the `Authorization` cookie.
- Changes show at once and are rolled back if the back end does not accept them.
- The first page of the inbox is cached on disk, so the app shows the tasks right away when it starts.
