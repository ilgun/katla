import Testing
import WebKit
@testable import Katla

/// The request that met the site's check is made again once the check is passed. The site itself
/// is never asked: a stand-in shows the check and answers the requests.
@MainActor
struct CheckRetryTests {
    private final class Asked {
        var paths: [SitePath] = []
    }

    private let topic = SitePath(href: "/ornek-baslik--1")!

    /// A session whose first answer is the check again, and the second the page.
    private func session(_ asked: Asked) -> WebSession {
        let session = WebSession()
        session.standIn = WebSession.StandIn(show: { _ in }, fetch: { path in
            asked.paths.append(path)
            let challenged = asked.paths.count == 1
            return (PageResponse(status: challenged ? 403 : 200, mitigation: challenged ? "challenge" : nil,
                                 body: "<p>sayfa</p>"), path)
        })
        return session
    }

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<200 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }

    @Test func passingTheCheckRepeatsTheRequest() async throws {
        let asked = Asked()
        let session = session(asked)
        let request = Task { try await session.page(at: topic) }
        try await wait { session.needsReader }
        #expect(asked.paths.isEmpty)
        session.standInPassed()
        // The clearance had expired: the check once more, then the same request.
        try await wait { asked.paths.count == 1 && session.needsReader }
        session.standInPassed()
        let page = try await request.value
        #expect(page.html == "<p>sayfa</p>")
        #expect(asked.paths == [topic, topic])
        #expect(!session.needsReader)
    }

    @Test func givingUpFailsTheRequestAndTheNextTryAsksAgain() async throws {
        let asked = Asked()
        let session = session(asked)
        let request = Task { try await session.page(at: topic) }
        try await wait { session.needsReader }
        session.cancelVerification()
        await #expect(throws: PageError.verificationCancelled) { try await request.value }
        #expect(!session.needsReader)
        let again = Task { try await session.page(at: topic) }
        try await wait { session.needsReader }
        session.cancelVerification()
        _ = await again.result
    }
}
