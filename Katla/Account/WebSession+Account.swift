import WebKit

extension WebSession: AccountSite {
    private static let front = SitePath(href: "/")!
    private static let leave = SitePath(href: "/terk")!

    func whoIsSignedIn() async -> SignedInMarks {
        guard let page = try? await quietWholePage(at: Self.front) else { return .unknown }
        return SignedInMarks.read(page.html)
    }

    func olay() async -> OlayAnswer {
        guard let page = try? await quietWholePage(at: OlayPage.path) else { return .unknown }
        return OlayAnswer.read(page.html)
    }

    func setFollowed(_ followed: Bool, topic: SitePath, link: FollowLink?) async -> FollowResult {
        do {
            var link = link
            if link == nil {
                let source = try await quietPage(at: topic)
                if SignedInMarks.read(source.html) == .signedOut { return .signedOut }
                link = try PageParser.topicPage(in: source).follow
            }
            guard let link else { return .refused }
            let answer = try await post(followed ? link.follow : link.unfollow)
            return SignedInMarks.read(answer) == .signedOut ? .signedOut : .done
        } catch {
            return .refused
        }
    }

    func endSession() async {
        await Self.wait(atMost: leaveLimit) { [weak self] in
            _ = try? await self?.quietWholePage(at: Self.leave)
        }
        await Self.removeSiteData(from: webView.configuration.websiteDataStore)
        forgetOpening()
    }

    func makeSignInPage() -> SignInPage {
        SignInPage(address: SignInPage.siteAddress)
    }

    /// Returns when `work` is done, or after `limit` with `work` cancelled. A task group would
    /// wait for work that cannot be cancelled, such as opening the site.
    private static func wait(atMost limit: Duration, for work: @escaping @MainActor () async -> Void) async {
        let once = Once()
        await withCheckedContinuation { continuation in
            once.continuation = continuation
            let task = Task {
                await work()
                once.resume()
            }
            Task {
                try? await Task.sleep(for: limit)
                task.cancel()
                once.resume()
            }
        }
    }

    private final class Once {
        var continuation: CheckedContinuation<Void, Never>?

        func resume() {
            continuation?.resume()
            continuation = nil
        }
    }

    /// Everything a site can leave, without Screen Time's record of visits. The system lets only
    /// registered browsers delete that one, and each request holds a thread of Swift's pool until
    /// that service has started.
    static let siteDataTypes = WKWebsiteDataStore.allWebsiteDataTypes().subtracting([WKWebsiteDataTypeScreenTime])

    /// The store is this app's own and holds only what the site's pages left, so all of it goes,
    /// without reading any of it.
    static func removeSiteData(from store: WKWebsiteDataStore) async {
        await store.removeData(ofTypes: siteDataTypes, modifiedSince: .distantPast)
    }
}
