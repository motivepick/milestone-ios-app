import AuthenticationServices
import UIKit
import Foundation
import Observation

/// Keeps the token of the user. The token lives in the Keychain, so the user stays logged in between launches.
@Observable
final class AuthStore {
    private(set) var token: String?
    private(set) var isLoggingIn = false
    var error: String?

    @ObservationIgnored private let tokenBox: TokenBox
    @ObservationIgnored let api: APIClient
    @ObservationIgnored private let persist: Bool

    var isLoggedIn: Bool { token != nil }

    init(baseURL: URL = APIClient.configuredBaseURL, token: String? = nil, persist: Bool = true) {
        let initial = token ?? (persist ? Keychain.read("token") : nil)
        let box = TokenBox(initial)
        self.token = initial
        self.tokenBox = box
        self.persist = persist
        self.api = APIClient(baseURL: baseURL) { box.value }
    }

    func logInTemporarily() async {
        await logIn { try await self.api.logInTemporarily() }
    }

    func logInWithGitHub() async {
        let url = api.gitHubLoginURL
        await logIn {
            let callback = try await WebAuthentication.run(url: url, callbackScheme: "motive")
            guard let token = APIClient.token(from: callback) else { throw APIError.noToken }
            return token
        }
    }

    /// A temporary user is deleted on the back end, so logging out loses their tasks.
    func logOut() async {
        try? await api.logOut()
        set(nil)
    }

    /// Called when the back end no longer accepts the token.
    func forget() { set(nil) }

    private func logIn(_ obtain: () async throws -> String) async {
        isLoggingIn = true
        error = nil
        defer { isLoggingIn = false }
        do {
            set(try await obtain())
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            return
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func set(_ token: String?) {
        tokenBox.value = token
        self.token = token
        if persist { Keychain.write(token, for: "token") }
    }
}

/// Lets the API client read the current token from any thread.
nonisolated final class TokenBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: String?

    init(_ value: String?) { stored = value }

    var value: String? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

private enum WebAuthentication {
    static func run(url: URL, callbackScheme: String) async throws -> URL {
        let provider = PresentationAnchor()
        // The session must stay alive until the user finishes
        var running: ASWebAuthenticationSession?
        let url: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callback: .customScheme(callbackScheme)) { url, error in
                if let url { continuation.resume(returning: url) } else { continuation.resume(throwing: error ?? APIError.noToken) }
            }
            session.presentationContextProvider = provider
            running = session
            session.start()
        }
        withExtendedLifetime(running) {}
        return url
    }

    private final class PresentationAnchor: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
        }
    }
}
