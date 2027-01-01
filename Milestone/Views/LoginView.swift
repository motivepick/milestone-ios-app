import SwiftUI

struct LoginView: View {
    let auth: AuthStore

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
            VStack(spacing: 8) {
                Text(verbatim: "Milestone")
                    .font(.largeTitle.bold())
                Text("A simple TODO list to organize your tasks")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            Spacer()
            VStack(spacing: 12) {
                Button {
                    Task { await auth.logInWithGitHub() }
                } label: {
                    Text("Log in with GitHub").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    Task { await auth.logInTemporarily() }
                } label: {
                    Text("Try without logging in").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("tryWithoutLogin")
            }
            .controlSize(.large)
            .disabled(auth.isLoggingIn)
            .overlay {
                if auth.isLoggingIn { ProgressView() }
            }

            if let error = auth.error {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(24)
    }
}

#Preview {
    LoginView(auth: AuthStore(persist: false))
}
