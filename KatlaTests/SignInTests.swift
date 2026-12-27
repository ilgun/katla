import Foundation
import Testing
import WebKit
@testable import Katla

/// The account and the sign-in page, with invented pages and the name "ornek okur". The site is
/// never asked.
@MainActor
struct SignInTests {
    private final class FakeSite: AccountSite {
        var answer = SignedInMarks.unknown
        var asked = 0
        var ended = 0
        /// Holds the next answers back until `release()`.
        var holds = false
        var holdsEnding = false
        private var held: [CheckedContinuation<Void, Never>] = []

        func release() {
            holds = false
            holdsEnding = false
            let waiting = held
            held = []
            waiting.forEach { $0.resume() }
        }

        func whoIsSignedIn() async -> SignedInMarks {
            asked += 1
            // As it was when asked.
            let answer = answer
            if holds { await withCheckedContinuation { held.append($0) } }
            return answer
        }

        func endSession() async {
            if holdsEnding { await withCheckedContinuation { held.append($0) } }
            ended += 1
        }

        func finishLeaving() async {}

        var list = OlayAnswer.unknown
        var listed = 0

        func olay() async -> OlayAnswer {
            listed += 1
            return list
        }

        var follows: [Bool] = []
        var followResult = FollowResult.done

        func setFollowed(_ followed: Bool, topic: SitePath, link: FollowLink?) async -> FollowResult {
            follows.append(followed)
            if holds { await withCheckedContinuation { held.append($0) } }
            return followResult
        }

        func makeSignInPage() -> SignInPage {
            let page = SignInPage(address: SampleAccountSite.address)
            page.invented = ("<p>form</p>", "<p>sonra</p>", {})
            return page
        }
    }

    private let defaults: UserDefaults

    init() {
        let suite = "sign-in-tests-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
    }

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

    /// The answer the site gives once the app has opened it.
    private func answer(_ marks: SignedInMarks, to account: Account, _ site: FakeSite) async throws {
        site.answer = marks
        account.siteOpened()
        try await wait { site.asked == 1 && !account.isAsking }
    }

    // MARK: - The marks

    /// The site's bar of an invented page, signed in.
    private nonisolated static let bar = """
        <div id="top-navigation"><ul>
          <li class="buddy"><a href="/basliklar/m/takip">olay</a></li>
          <li class="not-mobile"><a href="/biri/ornek-okur" title="ornek okur">ben</a></li>
        </ul></div>
        """

    @Test(arguments: [
        bar,
        // Without a title, the name is the end of the address, where a space is a "-".
        #"<nav id="top-navigation"><a href="/biri/ornek-okur">ben</a></nav>"#,
        #"<div id="top-navigation"><a href="/biri/%6Frnek-okur?x=1" title=" ">ben</a></div>"#,
    ])
    func signedInByTheNameInTheSitesBar(_ html: String) {
        #expect(SignedInMarks.read(html) == .signedIn("ornek okur"))
    }

    @Test func signedOutByTheLoginLink() {
        #expect(SignedInMarks.read(#"<a id="top-login-link" href="/giris">giriş</a>"#) == .signedOut)
        // Both: not signed in.
        #expect(SignedInMarks.read(#"<a id="top-login-link">giriş</a>"# + Self.bar) == .signedOut)
    }

    @Test(arguments: [
        "", "<ul class=\"topic-list\"><li><a href=\"/a--1\">a</a></li></ul>",
        #"<div id="top-navigation"><ul><li class="buddy"><a href="/basliklar/m/takip">olay</a></li></ul></div>"#,
        #"<div id="top-navigation"><a href="/biri/">ben</a></div>"#,
    ])
    func neitherMarkProvesNothing(_ html: String) {
        #expect(SignedInMarks.read(html) == .unknown)
    }

    @Test func authorsOfEntriesAreNotTheReader() {
        let topic = """
            <ul id="entry-item-list">
              <li data-id="1" data-author="ornek yazar">
                <div class="content">bir entry</div>
                <footer><a class="entry-author" href="/biri/ornek-yazar" title="ornek yazar">ornek yazar</a></footer>
              </li>
              <li class="buddy not-mobile"><a href="/biri/baska-yazar" title="baska yazar">baska yazar</a></li>
            </ul>
            """
        #expect(SignedInMarks.read(topic) == .unknown)
    }

    // MARK: - The state

    @Test func onlyAPageThatSaysSoEndsASession() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        try await answer(.unknown, to: account, site)
        #expect(account.state == .signedIn("ornek okur"))

        let other = FakeSite()
        let next = Account(site: other, defaults: defaults)
        try await answer(.signedOut, to: next, other)
        #expect(next.state == .ended("ornek okur"))
        // And it is kept.
        #expect(Account(site: other, defaults: defaults).state == .ended("ornek okur"))
    }

    @Test func theSiteIsAskedOnceALaunchAndOnlyWithAName() async throws {
        let site = FakeSite()
        let signedOut = Account(site: site, defaults: defaults)
        signedOut.siteOpened()
        #expect(!signedOut.isAsking)

        let account = signedIn(site)
        try await answer(.unknown, to: account, site)
        account.siteOpened()
        #expect(!account.isAsking)
        #expect(site.asked == 1)
    }

    @Test func aPageAfterTheSignInPageAsksAndANameClosesIt() async throws {
        let site = FakeSite()
        let account = Account(site: site, defaults: defaults)
        account.openSignInPage()
        let page = try #require(account.page)
        account.openSignInPage()
        #expect(account.page === page, "Never a second page")

        page.onPage?()
        try await wait { !account.isAsking }
        #expect(account.page === page, "No name: the page stays")
        #expect(account.state == .signedOut)

        site.answer = .signedIn("ornek okur")
        page.onPage?()
        try await wait { account.page == nil }
        #expect(account.state == .signedIn("ornek okur"))
        #expect(Account(site: site, defaults: defaults).state == .signedIn("ornek okur"))
    }

    @Test func oneQuestionAtATimeAndALaterPageIsStillAskedAbout() async throws {
        let site = FakeSite()
        let account = Account(site: site, defaults: defaults)
        account.openSignInPage()
        site.holds = true
        account.page?.onPage?()
        try await wait { site.asked == 1 }
        // Signed in while the first question, asked before that, is still on its way.
        site.answer = .signedIn("ornek okur")
        account.page?.onPage?()
        account.page?.onPage?()
        try await Task.sleep(for: .milliseconds(100))
        #expect(site.asked == 1)
        site.release()
        try await wait { account.page == nil }
        #expect(site.asked == 2)
    }

    @Test func vazgecOnTheSignInPageChangesNothing() async throws {
        let site = FakeSite()
        let account = Account(site: site, defaults: defaults)
        account.openSignInPage()
        site.answer = .signedIn("ornek okur")
        account.closeSignInPage()
        account.cameBack()
        try await Task.sleep(for: .milliseconds(100))
        #expect(site.asked == 0)
        #expect(account.state == .signedOut)
        #expect(account.page == nil)
    }

    @Test func pastTheSignInPageVazgecAsksOnceMore() async throws {
        let site = FakeSite()
        let account = Account(site: site, defaults: defaults)
        account.openSignInPage()
        site.holds = true
        account.page?.onPage?()
        try await wait { site.asked == 1 }
        // With another question waiting to follow, which the one after Vazgeç replaces.
        account.page?.onPage?()
        site.answer = .signedIn("ornek okur")
        account.closeSignInPage()
        site.release()
        try await wait { !account.isAsking }
        #expect(site.asked == 2)
        #expect(account.state == .signedIn("ornek okur"))
    }

    @Test func aFailedQuestionIsAskedAgainUntilTheSiteAnswers() async throws {
        let site = FakeSite()
        let account = Account(site: site, defaults: defaults)
        account.openSignInPage()
        account.page?.onPage?()
        try await wait { site.asked == 1 && !account.isAsking }
        // Back in the app, with the page still up and after it is closed.
        account.cameBack()
        try await wait { site.asked == 2 && !account.isAsking }
        account.closeSignInPage()
        try await wait { site.asked == 3 && !account.isAsking }
        site.answer = .signedIn("ornek okur")
        account.cameBack()
        try await wait { account.state == .signedIn("ornek okur") && !account.isAsking }
        account.cameBack()
        #expect(!account.isAsking)
        #expect(site.asked == 4)
    }

    // MARK: - Signing out

    @Test func signingOutForgetsTheAccountAndNothingElse() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        let blocks = BlockList(defaults: defaults)
        blocks.block("ornek yazar")
        defaults.set("kalır", forKey: "another")

        // An answer from before the sign-out must not sign the reader in again.
        site.answer = .signedIn("ornek okur")
        site.holds = true
        account.siteOpened()
        try await wait { site.asked == 1 }
        account.signOut()
        #expect(account.state == .signedOut)
        site.release()
        await account.leaving?.value
        try await wait { !account.isAsking }

        #expect(account.state == .signedOut)
        #expect(site.ended == 1)
        #expect(defaults.object(forKey: "account.name") == nil)
        #expect(defaults.object(forKey: "account.ended") == nil)
        #expect(BlockList(defaults: defaults).contains("ornek yazar"))
        #expect(defaults.string(forKey: "another") == "kalır")
    }

    @Test func theSignOutIsMarkedUntilTheSitesDataIsGone() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        site.holdsEnding = true
        account.signOut()
        #expect(defaults.bool(forKey: Account.leavingKey))
        try await Task.sleep(for: .milliseconds(100))
        #expect(defaults.bool(forKey: Account.leavingKey))
        site.release()
        await account.leaving?.value
        #expect(defaults.object(forKey: Account.leavingKey) == nil)
    }

    private func cookie(_ name: String, in store: WKWebsiteDataStore) async throws {
        let cookie = try #require(HTTPCookie(properties: [
            .name: name, .value: "1", .domain: "ornek.invalid", .path: "/",
        ]))
        await store.httpCookieStore.setCookie(cookie)
    }

    private func hasCookie(_ name: String, in store: WKWebsiteDataStore) async -> Bool {
        let names = await store.httpCookieStore.allCookies().map(\.name)
        return names.contains(name)
    }

    @Test func aSignOutCutShortIsFinishedBeforeTheSiteIsOpened() async throws {
        let store = WKWebsiteDataStore.default()
        try await cookie("kalan", in: store)
        defaults.set(true, forKey: Account.leavingKey)
        var wasMarked: Bool?
        let session = WebSession(defaults: defaults)
        session.standIn = WebSession.StandIn(
            show: { _ in wasMarked = defaults.bool(forKey: Account.leavingKey) },
            fetch: { path in (PageResponse(status: 200, mitigation: nil, body: ""), path) })
        let request = Task { try await session.page(at: SitePath(href: "/debe")!) }
        try await wait { session.needsReader }
        #expect(wasMarked == false)
        #expect(await !hasCookie("kalan", in: store))
        session.cancelVerification()
        _ = await request.result
    }

    @Test func signingOutDoesNotWaitForASiteThatDoesNotOpen() async throws {
        let asked = Asked()
        let session = session(asked, body: "")
        #expect(session.leaveLimit == .seconds(5))
        session.leaveLimit = .milliseconds(200)
        let store = session.webView.configuration.websiteDataStore
        try await cookie("oturum", in: store)
        // A reading request waits for the check, so /terk has to wait for the site to open.
        let reading = Task { try await session.page(at: SitePath(href: "/debe")!) }
        try await wait { session.needsReader }
        await session.endSession()
        #expect(await !hasCookie("oturum", in: store))
        #expect(session.needsReader, "Still not open")
        session.standInPassed()
        _ = try await reading.value
        try await Task.sleep(for: .milliseconds(100))
        #expect(asked.paths == ["/debe"], "A sign-out given up on was sent later")
    }

    @Test func theSignInPageWaitsForASignOutStillOnItsWay() async throws {
        let site = FakeSite()
        let account = signedIn(site)
        site.holdsEnding = true
        account.signOut()
        account.openSignInPage()
        let page = try #require(account.page)
        try await Task.sleep(for: .milliseconds(300))
        #expect(page.webView.url == nil, "Loaded before the old session was gone")
        site.release()
        try await wait { page.webView.url != nil }
    }

    /// Screen Time's record of visits, which only a registered browser may delete.
    @Test func aSignOutLeavesOnlyWhatItMayNotDelete() {
        let left = WKWebsiteDataStore.allWebsiteDataTypes().subtracting(WebSession.siteDataTypes)
        #expect(left == [WKWebsiteDataTypeScreenTime])
    }

    @Test func removingTheSitesDataTakesItsCookies() async throws {
        let store = WKWebsiteDataStore.nonPersistent()
        let cookie = try #require(HTTPCookie(properties: [
            .name: "uydurma", .value: "1", .domain: "ornek.invalid", .path: "/",
        ]))
        await store.httpCookieStore.setCookie(cookie)
        let before = await store.httpCookieStore.allCookies().map(\.name)
        #expect(before.contains("uydurma"))
        await WebSession.removeSiteData(from: store)
        let after = await store.httpCookieStore.allCookies().map(\.name)
        #expect(!after.contains("uydurma"))
    }

    // MARK: - Asking the live site, through a stand-in

    private final class Asked {
        var paths: [String] = []
        var checks = 0
    }

    private func session(_ asked: Asked, body: String) -> WebSession {
        let session = WebSession()
        session.standIn = WebSession.StandIn(show: { _ in asked.checks += 1 }, fetch: { path in
            asked.paths.append(path.value)
            return (PageResponse(status: 200, mitigation: nil, body: body), path)
        })
        return session
    }

    @Test func theFrontPageSaysWhoIsSignedIn() async throws {
        let asked = Asked()
        let session = session(asked, body: Self.bar)
        let request = Task { try await session.page(at: SitePath(href: "/debe")!) }
        try await wait { session.needsReader }
        session.standInPassed()
        _ = try await request.value
        #expect(await session.whoIsSignedIn() == .signedIn("ornek okur"))
        #expect(asked.paths == ["/debe", "/"])
        #expect(WebSession.headers(wholePage: true).isEmpty)
        #expect(WebSession.headers(wholePage: false) == ["X-Requested-With": "XMLHttpRequest"])

        await session.endSession()
        #expect(asked.paths == ["/debe", "/", "/terk"])
        // The next request opens the site anew.
        let again = Task { try await session.page(at: SitePath(href: "/debe")!) }
        try await wait { session.needsReader }
        #expect(asked.checks == 2)
        session.cancelVerification()
        _ = await again.result
    }

    @Test func askingWhoIsSignedInNeverShowsTheCheck() async {
        let asked = Asked()
        let session = session(asked, body: "")
        #expect(await session.whoIsSignedIn() == .unknown)
        #expect(!session.needsReader)
        #expect(asked.paths.isEmpty)
    }

    // MARK: - The sign-in page

    @Test func theAddressShownIsTheRealOne() throws {
        func shown(_ address: String) throws -> String {
            SignInPage.shown(try #require(URL(string: address)))
        }
        #expect(try shown("https://eksisozluk.com/giris?ReturnUrl=%2F") == "eksisozluk.com/giris")
        #expect(try shown("https://eksisozluk.com/") == "eksisozluk.com")
        #expect(try shown("https://eksisozluk.com@baska.invalid/giris") == "baska.invalid/giris")
        #expect(try shown("http://ornek.invalid:8080/a") == "ornek.invalid:8080/a")
        #expect(SignInPage.hasLock(try #require(URL(string: "https://eksisozluk.com/"))))
        #expect(!SignInPage.hasLock(try #require(URL(string: "http://eksisozluk.com/"))))
        #expect(SignInPage.siteAddress.absoluteString == "https://eksisozluk.com/giris")
    }

    @Test func onlyTheSignInPageItselfIsNotAskedAbout() throws {
        func isSignIn(_ address: String) throws -> Bool {
            SignInPage.isSignIn(try #require(URL(string: address)), of: SignInPage.siteAddress)
        }
        #expect(try isSignIn("https://eksisozluk.com/giris"))
        #expect(try isSignIn("https://eksisozluk.com/giris/?ReturnUrl=%2F"))
        #expect(try !isSignIn("https://eksisozluk.com/"))
        #expect(try !isSignIn("https://baska.invalid/giris"))
    }

    @Test func anAddressChangesWithoutALoadOnlyWithinItsSite() throws {
        func same(_ address: String) throws -> Bool {
            SignInPage.isSameSite(try #require(URL(string: address)), SignInPage.siteAddress)
        }
        #expect(try same("https://eksisozluk.com/giris#x"))
        #expect(try !same("https://baska.invalid/giris"))
        #expect(try !same("http://eksisozluk.com/giris"))
        #expect(try !same("https://eksisozluk.com:8443/giris"))
    }

    @Test func aPageElsewhereIsReportedWhenItArrivesAndWhenItHasLoaded() async throws {
        let page = SignInPage(address: SampleAccountSite.address)
        page.invented = ("<p>form</p>", "<p>sonra</p>", {})
        var reports = 0
        page.onPage = { reports += 1 }
        page.start()
        try await wait { page.webView.url != nil && !page.webView.isLoading }
        try await Task.sleep(for: .milliseconds(200))
        #expect(reports == 0, "The sign-in page itself")
        page.webView.loadHTMLString("<p>sonra</p>", baseURL: URL(string: "https://ornek.invalid/"))
        try await wait { reports == 2 }
    }

    @Test func theWebViewIsLeftAlone() {
        let page = SignInPage(address: SignInPage.siteAddress)
        let configuration = page.webView.configuration
        #expect(configuration.websiteDataStore === WKWebsiteDataStore.default())
        #expect(configuration.userContentController.userScripts.isEmpty)
        #expect(!page.webView.isInspectable)
    }
}
