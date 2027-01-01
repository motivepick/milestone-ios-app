import Foundation
@testable import Milestone

/// Answers the requests of a test. Each test gets its own host, so the tests may run in parallel.
nonisolated final class StubProtocol: URLProtocol, @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest) -> (Int, [String: String], String)

    private static let lock = NSLock()
    nonisolated(unsafe) private static var handlers: [String: Handler] = [:]
    nonisolated(unsafe) private static var requests: [String: [URLRequest]] = [:]

    static func api(_ handler: @escaping Handler) -> (APIClient, () -> [URLRequest]) {
        let host = "test-\(UUID().uuidString.lowercased())"
        lock.withLock { handlers[host] = handler }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        configuration.httpShouldSetCookies = false
        let api = APIClient(baseURL: URL(string: "https://\(host)/api")!, session: URLSession(configuration: configuration)) { "token" }
        return (api, { lock.withLock { requests[host] ?? [] } })
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url!.host()!
        var recorded = request
        // URLSession moves the body into a stream
        if let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let read = stream.read(&buffer, maxLength: buffer.count)
                if read <= 0 { break }
                data.append(buffer, count: read)
            }
            stream.close()
            recorded.httpBody = data
        }
        let handler = Self.lock.withLock {
            Self.requests[host, default: []].append(recorded)
            return Self.handlers[host]!
        }
        let (status, headers, body) = handler(recorded)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

extension URLRequest {
    var bodyString: String { httpBody.map { String(decoding: $0, as: UTF8.self) } ?? "" }
}
