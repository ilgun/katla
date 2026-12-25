import Testing
import WebKit
@testable import Katla

@MainActor
struct PageResponseTests {
    @Test func recognisesChallenges() {
        #expect(PageResponse(status: 403, mitigation: "challenge", body: "").isChallenge)
        #expect(PageResponse(status: 503, mitigation: "", body: "window._cf_chl_opt = {}").isChallenge)
        #expect(!PageResponse(status: 200, mitigation: "", body: "entry about _cf_chl_opt").isChallenge)
    }

    @Test func mapsStatuses() throws {
        #expect(try PageResponse(status: 200, mitigation: nil, body: "ok").html() == "ok")
        #expect(throws: PageError.notFound) { try PageResponse(status: 404, mitigation: nil, body: "").html() }
        #expect(throws: PageError.tooManyRequests) { try PageResponse(status: 429, mitigation: nil, body: "").html() }
        #expect(throws: PageError.server(500)) { try PageResponse(status: 500, mitigation: nil, body: "").html() }
    }

    @Test func contentRulesCompile() async throws {
        let list = try await WKContentRuleListStore.default()
            .compileContentRuleList(forIdentifier: "test", encodedContentRuleList: WebSession.contentRules)
        #expect(list != nil)
    }
}
