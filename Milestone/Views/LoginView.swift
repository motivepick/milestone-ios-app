import SwiftUI

struct LoginView: View {
    let auth: AuthStore

    var body: some View {
        VStack(spacing: 24) {
            ScrollView {
                VStack(spacing: 32) {
                    VStack(spacing: 12) {
                        Image("Logo")
                            .clipShape(.rect(cornerRadius: 20, style: .continuous))
                            // The black icon would melt into the dark background
                            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.separator))
                            .accessibilityHidden(true)
                        Text(verbatim: "Milestone")
                            .font(.largeTitle.bold())
                        Text("A simple TODO list to organize your tasks")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    VStack(alignment: .leading, spacing: 20) {
                        feature("plus", "Write it down right away", "The keyboard stays for the next task")
                        feature("calendar", "Set a due date", "Today, tomorrow, next week or any day")
                        feature("macbook.and.iphone", "On the web too", "The same tasks after logging in with GitHub")
                    }
                }
                .padding(.top, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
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

                Text("Without logging in the tasks are deleted when you log out")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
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

    private func feature(_ symbol: String, _ title: LocalizedStringKey, _ details: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(.tint)
                .frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(details).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    LoginView(auth: AuthStore(persist: false))
}
