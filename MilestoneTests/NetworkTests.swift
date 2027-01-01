import Foundation
import Testing
@testable import Milestone

struct APIClientTests {
    @Test func theTokenIsTakenFromTheQueryOfTheCallback() {
        #expect(APIClient.token(from: URL(string: "motive://login?token=aB.c-D_e")!) == "aB.c-D_e")
        #expect(APIClient.token(from: URL(string: "motive://login?token=")!) == nil)
        #expect(APIClient.token(from: URL(string: "https://example.com/login?token=abc")!) == nil)
    }

    @Test func theTokenIsSentInTheCookieTheBackEndReads() async throws {
        let (api, requests) = StubProtocol.api { _ in (200, [:], #"{"accountId":"1","name":"","temporary":true}"#) }
        _ = try await api.user()
        #expect(requests().first?.value(forHTTPHeaderField: "Cookie") == "Authorization=Bearer%20token")
    }

    @Test func theTemporaryLoginReadsTheTokenFromTheRedirect() async throws {
        let (api, requests) = StubProtocol.api { _ in (302, ["Location": "motive://login?token=AbC"], "") }
        #expect(try await api.logInTemporarily() == "AbC")
        #expect(requests().first?.url?.query() == "mobile")
    }

    @Test func aRejectedTokenIsReported() async {
        let (api, _) = StubProtocol.api { _ in (401, [:], "") }
        await #expect(throws: APIError.unauthorized) { try await api.user() }
    }
}
