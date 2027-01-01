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

    // MARK: - Tasks

    func tasks(_ list: TaskListType, offset: Int, limit: Int) async throws -> TaskPage {
        try await send("GET", "task-lists/\(list.rawValue)", query: [
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "limit", value: String(limit)),
        ])
    }

    func create(_ task: CreateTaskRequest) async throws -> TaskItem { try await send("POST", "tasks", body: task) }

    func update(_ id: Int, _ changes: UpdateTaskRequest) async throws { try await perform("PUT", "tasks/\(id)", body: changes) }

    func close(_ id: Int) async throws { try await perform("PUT", "tasks/\(id)/closing") }

    func reopen(_ id: Int) async throws { try await perform("PUT", "tasks/\(id)/reopen") }

    func delete(_ id: Int) async throws {
        try await perform("DELETE", "tasks/\(id)")
    }

    func move(_ change: TaskPositionChange) async throws {
        try await perform("POST", "orders", body: change)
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
