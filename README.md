# Milestone for iOS

A native SwiftUI client of [Milestone](https://milestone.yaskovdev.com), a simple TODO list. It is made to groom the tasks on the go: add, reorder, close, delete, set a due date, find.

The back end is [milestone-back-end](https://github.com/motivepick/milestone-back-end), the web app is [milestone-web-app](https://github.com/motivepick/milestone-web-app).

## Requirements

- Xcode 27 or newer (it must support the iOS version of your iPhone)
- iOS 18 or newer

## Run in the simulator

Open `Milestone.xcodeproj` and run the `Milestone` scheme, or:

```sh
xcodebuild -project Milestone.xcodeproj -scheme Milestone -destination 'platform=iOS Simulator,name=iPhone 13 mini' test
```

The unit tests run on every push in GitHub Actions (`.github/workflows/tests.yml`), the UI tests only locally.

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
- Offline first: all the tasks of the user live in a SQLite database on the device (`LocalTasks`). A task gets its UUID on the device, so it exists before the back end knows it. A change is saved together with its command in the `outbox` table in one transaction and shows at once, with or without the network.
- Syncing (`SyncEngine`): the app sends the queued commands with `POST /sync`, then takes what changed since the last known change with `GET /sync?since=N`, the pulled tasks are overlaid with the commands not sent yet. A command sent twice is applied once, so a lost answer is harmless. The app syncs when it starts or comes back, after every change, on pull to refresh and when the network is back.
- Live updates: while the app is open, it listens to `GET /sync/events` (server-sent events) and syncs when the back end has a newer change, e.g. made on the web or through the MCP server.
- The order of the tasks is given by fractional order keys (`OrderKeys`, the same algorithm as on the back end), so moving a task changes only that task.
- If the back end rejects the token, the queued changes are kept for the next login of the same user. Another user's login or logging out forgets the tasks on the device.
- The widget (`MilestoneWidget`) shows the inbox and closes tasks with an App Intent. It reads the same database in the App Group `group.com.yaskovdev.milestone` and the token from the shared Keychain group, the code both targets need is in `Shared`. The widget syncs only if the tasks are older than 5 minutes, since the app syncs while it is open. The app reloads the widget after every change, and opens on `milestone://new-task` (the "+" in the widget) and `milestone://task/<uuid>`.
