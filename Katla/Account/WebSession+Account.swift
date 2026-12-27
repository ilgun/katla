import WebKit

extension WebSession: AccountSite {
    private static let front = SitePath(href: "/")!
    private static let leave = SitePath(href: "/terk")!

    func whoIsSignedIn() async -> SignedInMarks {
        guard let page = try? await quietWholePage(at: Self.front) else { return .unknown }
        return SignedInMarks.read(page.html)
    }

    func endSession() async {
        _ = try? await quietWholePage(at: Self.leave)
        await Self.removeSiteData(from: webView.configuration.websiteDataStore)
        forgetOpening()
    }

    func makeSignInPage() -> SignInPage {
        SignInPage(address: SignInPage.siteAddress)
    }

    /// The store is this app's own and holds only what the site's pages left, so all of it goes,
    /// without reading any of it.
    static func removeSiteData(from store: WKWebsiteDataStore) async {
        await store.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
    }
}
