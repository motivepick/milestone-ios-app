import SwiftUI

@main
struct MilestoneApp: App {
    @State private var auth: AuthStore
    @State private var deepLink: DeepLink?

    init() {
        // Lets the UI tests start from the login screen
        if ProcessInfo.processInfo.arguments.contains("-resetLogin") { Keychain.write(nil, for: "token") }
        Keychain.share("token")
        SharedWithWidget.baseURL = APIClient.configuredBaseURL
        _auth = State(initialValue: AuthStore())
    }

    var body: some Scene {
        WindowGroup {
            RootView(auth: auth, deepLink: $deepLink)
                .hidesKeyboardOnTap()
                .onOpenURL { deepLink = DeepLink($0) }
        }
    }
}

struct RootView: View {
    let auth: AuthStore
    @Binding var deepLink: DeepLink?

    var body: some View {
        if let token = auth.token {
            InboxView(auth: auth, deepLink: $deepLink)
                // A new user gets new tasks
                .id(token)
        } else {
            LoginView(auth: auth)
        }
    }
}
