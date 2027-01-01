import Foundation

nonisolated enum APIError: LocalizedError, Equatable {
    case unauthorized
    case status(Int)
    case noToken

    var errorDescription: String? {
        switch self {
        case .unauthorized: String(localized: "Please log in again")
        case .status(let code): String(localized: "The server responded with \(code)")
        case .noToken: String(localized: "Could not log in")
        }
    }
}

/// The back end reads the token only from the `Authorization` cookie, so the client sends the cookie itself.
nonisolated final class APIClient: Sendable {
    static let defaultBaseURL = URL(string: "https://milestone.yaskovdev.com/api")!

    let baseURL: URL
    private let session: URLSession
    private let token: @Sendable () -> String?

    init(baseURL: URL = APIClient.configuredBaseURL, session: URLSession = APIClient.makeSession(), token: @escaping @Sendable () -> String?) {
        self.baseURL = baseURL
        self.session = session
        self.token = token
    }

    /// `MILESTONE_API_URL` points the app to a local back end, e.g. `http://localhost:3000/api`.
    static var configuredBaseURL: URL {
        ProcessInfo.processInfo.environment["MILESTONE_API_URL"].flatMap(URL.init(string:)) ?? defaultBaseURL
    }

    static func makeSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration)
    }

    static func cookie(for token: String) -> String {
        "Authorization=" + "Bearer \(token)".addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
    }

    /// The back end passes the token to the app as `motive://login?token=<token>`.
    static func token(from url: URL) -> String? {
        guard url.scheme == "motive" else { return nil }
        return URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "token" }?.value
            .flatMap { $0.isEmpty ? nil : $0 }
    }

    var gitHubLoginURL: URL { url("oauth2/authorization/github", query: [URLQueryItem(name: "mobile", value: nil)]) }

    // MARK: - Account

    /// Creates a user with sample tasks and returns their token.
    func logInTemporarily() async throws -> String {
        var request = URLRequest(url: url("temporary/login", query: [URLQueryItem(name: "mobile", value: nil)]))
        request.httpMethod = "GET"
        let (_, response) = try await session.data(for: request, delegate: NoRedirects())
        guard let location = (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Location"),
              let url = URL(string: location),
              let token = Self.token(from: url) else { throw APIError.noToken }
        return token
    }

    func user() async throws -> User { try await send("GET", "user") }

    /// Deletes a temporary user together with their tasks.
    func logOut() async throws {
        try await perform("POST", "logout", redirects: false)
    }

    // MARK: - Sync

    /// The changes since the number of the change the device knows, all the tasks if it is 0
    func changes(since seq: Int) async throws -> SyncChanges {
        try await send("GET", "sync", query: [URLQueryItem(name: "since", value: String(seq))])
    }

    /// Sends the changes made on the device. A command sent again is not applied twice.
    func push(_ commands: [SyncCommand]) async throws -> SyncResult {
        try await send("POST", "sync", body: SyncRequest(commands: commands))
    }

    /// The number of the last change now and after every change of the user's tasks, wherever it was made
    func events() -> AsyncThrowingStream<Int, Error> {
        var request = URLRequest(url: url("sync/events"))
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let token = token() { request.setValue(Self.cookie(for: token), forHTTPHeaderField: "Cookie") }
        // The back end sends a comment every 30 seconds, a longer silence means the connection is gone
        request.timeoutInterval = 90
        let session = session
        let events = request
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let (bytes, response) = try await session.bytes(for: events)
                    let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                    if status == 401 { throw APIError.unauthorized }
                    guard status == 200 else { throw APIError.status(status) }
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:"), let event = try? JSON.decoder.decode(SyncEvent.self, from: Data(line.dropFirst(5).utf8)) else { continue }
                        continuation.yield(event.seq)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    // MARK: - Plumbing

    private func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var components = URLComponents(url: baseURL.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { components.queryItems = query }
        return components.url!
    }

    private func send<Response: Decodable>(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        body: (any Encodable)? = nil
    ) async throws -> Response {
        try JSON.decoder.decode(Response.self, from: await perform(method, path, query: query, body: body))
    }

    @discardableResult
    private func perform(
        _ method: String,
        _ path: String,
        query: [URLQueryItem] = [],
        body: (any Encodable)? = nil,
        redirects: Bool = true
    ) async throws -> Data {
        var request = URLRequest(url: url(path, query: query))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = token() { request.setValue(Self.cookie(for: token), forHTTPHeaderField: "Cookie") }
        if let body {
            request.httpBody = try JSON.encoder.encode(body)
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await session.data(for: request, delegate: redirects ? nil : NoRedirects())
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw APIError.unauthorized }
        guard (200..<400).contains(status) else { throw APIError.status(status) }
        return data
    }
}

private nonisolated struct SyncEvent: Decodable {
    let seq: Int
}

private nonisolated final class NoRedirects: NSObject, URLSessionTaskDelegate {
    // The async variant of this method crashes the Swift 6.4 compiler
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}
