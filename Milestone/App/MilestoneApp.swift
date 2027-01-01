import SwiftUI

@main
struct MilestoneApp: App {
    @State private var auth: AuthStore

    init() {
        // Lets the UI tests start from the login screen
        if ProcessInfo.processInfo.arguments.contains("-resetLogin") { Keychain.write(nil, for: "token") }
        _auth = State(initialValue: AuthStore())
    }

    var body: some Scene {
        WindowGroup {
            RootView(auth: auth)
                .hidesKeyboardOnTap()
        }
    }
}

struct RootView: View {
    let auth: AuthStore

    var body: some View {
        if let token = auth.token {
            InboxView(auth: auth)
                // A new user gets new tasks
                .id(token)
        } else {
            LoginView(auth: auth)
        }
    }
}
