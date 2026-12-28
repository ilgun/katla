import Foundation
import Testing
@testable import Katla

/// olay, its dot and following, with invented pages. The site is never asked.
@MainActor
struct OlayTests {
    private nonisolated static let list = """
        <ul class="topic-list">
          <li class="new-update"><a href="/bir--1?a=tracked&snapshot=5">bir <small>3</small></a></li>
          <li><a class="empty-index-item" href="/iki--2?a=tracked&snapshot=5">iki</a></li>
          <li class="new-update"><a href="/uc--3?a=tracked&snapshot=5">formula 1 <small>2,1b</small></a></li>
        </ul>
        """
    private nonisolated static let signedOut = #"<a id="top-login-link" href="/giris">giriş</a>"#

    private final class FakeSite: AccountSite {
        var answer = OlayAnswer.unknown
        var marks = SignedInMarks.unknown
        var result = FollowResult.done
        var listed = 0
        var follows: [String] = []
        var holds = false
        private var held: [CheckedContinuation<Void, Never>] = []

        func release() {
            holds = false
            let waiting = held
            held = []
            waiting.forEach { $0.resume() }
        }

        func whoIsSignedIn() async -> SignedInMarks { marks }
        func endSession() async {}
        func finishLeaving() async {}
        func olay() async -> OlayAnswer {
            listed += 1
            return answer
        }

        func setFollowed(_ followed: Bool, topic: SitePath, link: FollowLink?) async -> FollowResult {
            follows.append("\(followed) \(topic.value)")
            let result = result
            if holds { await withCheckedContinuation { held.append($0) } }
            return result
        }

        func makeSignInPage() -> SignInPage {
            let page = SignInPage(address: SampleAccountSite.address)
            page.invented = ("<p>form</p>", "<p>sonra</p>", {})
            return page
        }
    }

    private let defaults = UserDefaults(suiteName: "olay-tests-\(UUID().uuidString)")!
    private let topic = SitePath(href: "/ornek-baslik--1")!

    private func wait(until condition: () -> Bool) async throws {
        for _ in 0..<500 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        try #require(condition())
    }

    private func signedIn(_ site: FakeSite) -> Account {
        defaults.set("ornek okur", forKey: "account.name")
        return Account(site: site, defaults: defaults)
    }

    private func rows(_ counts: [(Int, String)]) -> [TopicSummary] {
        counts.map { TopicSummary(title: "\($0.0)", count: $0.1, path: SitePath(href: "/b--\($0.0)?a=tracked&snapshot=\($0.0)")!) }
    }

    // MARK: - The list

    @Test func onlyTheTopicsWithSomethingNewAreRows() throws {
        let rows = try OlayPage.rows(in: Self.list)
        #expect(rows.map(\.title) == ["bir", "formula 1"])
        #expect(rows.map(\.count) == ["3", "2,1b"])
        #expect(rows.map(\.path.value) == ["/bir--1?a=tracked&snapshot=5", "/uc--3?a=tracked&snapshot=5"])
        #expect(rows.first?.path.isTracked == true)
        #expect(try OlayPage.rows(in: #"<ul class="topic-list"></ul>"#).isEmpty)
        #expect(throws: PageError.unexpectedPage) { try OlayPage.rows(in: "<p>sayfa</p>") }
        #expect(OlayAnswer.read(Self.signedOut + Self.list) == .signedOut)
        #expect(OlayAnswer.read("<p>sayfa</p>") == .unknown)
    }

    @Test func seenIsATopicWithItsNumber() {
        let seen = OlayPage.counts(of: rows([(1, "3"), (2, "2,1b")]))
        #expect(seen == ["/b--1": 3, "/b--2": 2100])
        #expect(!OlayPage.isNew(rows([(1, "3"), (2, "2,1b")]), after: seen))
        #expect(!OlayPage.isNew(rows([(1, "1")]), after: seen))
        #expect(!OlayPage.isNew([], after: seen))
        #expect(OlayPage.isNew(rows([(1, "4")]), after: seen))
        #expect(OlayPage.isNew(rows([(3, "1")]), after: seen))
    }

    @Test func theDotComesAndGoes() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        site.answer = .rows(rows([(1, "2")]))
        await account.checkOlay()
        #expect(account.hasNew)
        account.saw(rows([(1, "2")]))
        #expect(!account.hasNew)
        await account.checkOlay()
        #expect(!account.hasNew, "Seen")
        // Kept on the phone.
        let next = Account(site: site, defaults: defaults)
        await next.checkOlay()
        #expect(!next.hasNew)
        site.answer = .rows(rows([(1, "3")]))
        await next.checkOlay()
        #expect(next.hasNew)
        next.signOut()
        #expect(!next.hasNew)
        #expect(defaults.object(forKey: "olay.seen") == nil)
    }

    @Test func theListIsAskedForOnlyWithASessionAndItCanEndOne() async {
        let site = FakeSite()
        await Account(site: site, defaults: defaults).checkOlay()
        #expect(site.listed == 0)
        let account = signedIn(site)
        site.answer = .unknown
        await account.checkOlay()
        #expect(account.state == .signedIn("ornek okur"), "A failed connection ends nothing")
        site.answer = .signedOut
        await account.checkOlay()
        #expect(account.state == .ended("ornek okur"))
        await account.checkOlay()
        #expect(site.listed == 2)
        #expect(!account.hasNew)
    }

    /// At the change itself. When a view saw to it, it could come after the list of the new session
    /// had loaded, and olay stayed on "Yükleniyor" (run 52188162933).
    @Test func aChangeOfSessionForgetsOlayAtOnceAndNothingElseDoes() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        let reader = ReaderState()
        let olay = Listing.feed(.olay)
        account.onChange = reader.sessionChanged
        reader.list = olay
        reader.setTopics(rows([(1, "2")]), in: olay)

        // The same name again is no change.
        site.marks = .signedIn("ornek okur")
        account.siteOpened()
        try await wait { !account.isAsking }
        #expect(reader.lists[olay] != nil)

        account.sessionEnded()
        #expect(reader.lists[olay] == nil)
        #expect(reader.list == olay, "An ended session still has its list")

        reader.setTopics(rows([(1, "2")]), in: olay)
        account.signOut()
        #expect(reader.lists[olay] == nil)
        #expect(reader.list == .feed(.popular))
    }

    @Test func olayIsTheFourthListOnlyWithAnAccount() {
        let site = FakeSite()
        #expect(Account(site: site, defaults: defaults).feeds == [.today, .popular, .debe])
        #expect(signedIn(site).feeds == [.today, .popular, .debe, .olay])
        defaults.set(true, forKey: "account.ended")
        #expect(Account(site: site, defaults: defaults).feeds == [.today, .popular, .debe, .olay])
    }

    // MARK: - Following

    @Test func theFollowLinkOfATopicsPage() throws {
        let link = { (tracked: String, address: String) in
            "<h1 id=\"title\">bir</h1><a id=\"track-topic-link\" data-tracked=\"\(tracked)\" "
                + "data-trackurl=\"\(address)\" data-untrackurl=\"/baslik/takip-etme/7\">takip et</a>"
        }
        let read = { (html: String) in try PageParser.topicPage(in: SourcePage(path: self.topic, html: html)).follow }
        let followed = try #require(try read(link("1", "/baslik/takip-et/7")))
        #expect(followed.isFollowed)
        #expect(followed.follow.value == "/baslik/takip-et/7")
        #expect(followed.unfollow.value == "/baslik/takip-etme/7")
        #expect(try read(link("0", "/baslik/takip-et/7"))?.isFollowed == false)
        // Nowhere but the site's two addresses for this.
        #expect(try read(link("0", "https://baska.invalid/baslik/takip-et/7")) == nil)
        #expect(try read(link("0", "/terk")) == nil)
        #expect(try read("<h1 id=\"title\">bir</h1>") == nil)
    }

    private func session(_ answer: @escaping (SitePath) -> (String, SitePath?)) -> WebSession {
        let session = WebSession()
        session.standIn = WebSession.StandIn(show: { _ in }, fetch: { path in
            let (body, address) = answer(path)
            return (PageResponse(status: 200, mitigation: nil, body: body), address ?? path)
        })
        return session
    }

    private func follow(
        _ session: WebSession, _ followed: Bool, link: FollowLink?
    ) async throws -> FollowResult {
        let request = Task { await session.setFollowed(followed, topic: topic, link: link) }
        // The stand-in's front door, unless the page had to be read first, which never asks.
        if link != nil {
            try await wait { session.needsReader }
            session.standInPassed()
        }
        return await request.value
    }

    @Test func theSiteTakesAFollowOrDoesNot() async throws {
        let link = FollowLink(
            isFollowed: false, follow: SitePath(href: "/baslik/takip-et/7")!,
            unfollow: SitePath(href: "/baslik/takip-etme/7")!)
        var asked: [String] = []
        let done = session { path in
            asked.append(path.value)
            return ("", nil)
        }
        #expect(try await follow(done, true, link: link) == .done)
        #expect(await done.setFollowed(false, topic: topic, link: link) == .done)
        #expect(asked == ["/baslik/takip-et/7", "/baslik/takip-etme/7"])

        let elsewhere = session { _ in ("<p>giriş</p>", SitePath(href: "/giris")) }
        #expect(try await follow(elsewhere, true, link: link) == .refused)
        let out = session { _ in (Self.signedOut, SitePath(href: "/giris")) }
        #expect(try await follow(out, true, link: link) == .signedOut)
    }

    @Test func aRefusedFollowChangesBack() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        let state = TopicState(path: topic)
        site.holds = true
        site.result = .refused
        state.toggleFollowed(account)
        #expect(state.isFollowed(account), "At once")
        try await wait { site.follows.count == 1 }
        site.release()
        try await wait { !state.isFollowed(account) }
        #expect(account.followFailure == topic)
        #expect(account.state == .signedIn("ornek okur"))
    }

    @Test func tapsAreSentInTheirOrderAndTheLastOneCounts() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        let state = TopicState(path: topic)
        site.holds = true
        site.result = .refused
        state.toggleFollowed(account)
        try await wait { site.follows.count == 1 }
        site.result = .done
        state.toggleFollowed(account)
        state.toggleFollowed(account)
        try await Task.sleep(for: .milliseconds(100))
        #expect(site.follows.count == 1)
        site.release()
        await state.followSending?.value
        #expect(site.follows == ["true /ornek-baslik--1", "false /ornek-baslik--1", "true /ornek-baslik--1"])
        // The first was refused, but the reader has tapped since.
        #expect(state.isFollowed(account))
        #expect(account.followFailure == nil)
    }

    @Test func aFollowThatFindsNobodySignedInEndsTheSession() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        let state = TopicState(path: topic)
        site.result = .signedOut
        state.toggleFollowed(account)
        await state.followSending?.value
        #expect(account.state == .ended("ornek okur"))
        #expect(!state.isFollowed(account))
    }

    @Test func theTopicIsFollowedAfterSigningIn() async throws {
        let site = FakeSite()
        let account = Account(site: site, defaults: defaults)
        account.openSignInPage(following: topic)
        site.marks = .signedIn("ornek okur")
        account.page?.onPage?()
        try await wait { account.followedSinceSignIn.contains(topic) }
        #expect(site.follows == ["true /ornek-baslik--1"])
        #expect(TopicState(path: topic).isFollowed(account))
    }

    @Test func vazgecForgetsWhatWasToBeFollowed() async throws {
        let site = FakeSite()
        let account = Account(site: site, defaults: defaults)
        account.openSignInPage(following: topic)
        account.closeSignInPage()
        // Signing in later, from Ayarlar.
        account.openSignInPage()
        site.marks = .signedIn("ornek okur")
        account.page?.onPage?()
        try await wait { account.state.isSignedIn && !account.isAsking }
        try await Task.sleep(for: .milliseconds(100))
        #expect(site.follows.isEmpty)
    }

    @Test func theLibraryTellsAnEndedSessionFromAnEmptyList() async throws {
        let empty = Library(source: Pages(html: #"<ul class="topic-list"></ul>"#))
        #expect(try await empty.firstPage(of: .feed(.olay)).topics.isEmpty)
        let out = Library(source: Pages(html: Self.signedOut))
        await #expect(throws: SessionEnded.self) { try await out.firstPage(of: .feed(.olay)) }
    }

    private final class Pages: PageSource {
        let html: String

        init(html: String) {
            self.html = html
        }

        func page(at path: SitePath) async throws -> SourcePage {
            SourcePage(path: path, html: html)
        }
    }
}
