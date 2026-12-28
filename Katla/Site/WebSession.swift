import Observation
import WebKit

/// Loads pages through a real WebKit browser session, so the site's own checks run as they
/// would in Safari. The web view stays out of sight unless a check needs the reader to act.
///
/// The approach (one bootstrapped web view, then same-origin fetches inside it) comes from
/// ek$ilik by Emre Isik, MIT. See THIRD_PARTY_NOTICES.md.
@Observable
final class WebSession: NSObject, PageSource {
    /// True while a check is waiting for the reader; the UI then shows the web view.
    private(set) var needsReader = false

    @ObservationIgnored let webView: WKWebView
    /// Called each time the site has been opened.
    @ObservationIgnored var onOpen: (() -> Void)?
    @ObservationIgnored private var state = State.idle
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, any Error>] = []
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var openings = 0
    /// Whether anyone waiting for the site to open may be shown its check.
    @ObservationIgnored private var mayAsk = false
    @ObservationIgnored private var mainFrameStatus = 0
    @ObservationIgnored private var mainFrameIsChallenge = false
    @ObservationIgnored private var hasContentRules = false
    /// Removes what a sign-out of an earlier launch could not, before the site is opened.
    @ObservationIgnored private var leftover: Task<Void, Never>?
    /// How long signing out waits for the site, opening it included.
    @ObservationIgnored var leaveLimit = Duration.seconds(5)

    private enum State { case idle, opening, ready }

    #if DEBUG
    /// Stands in for the site in tests and pictures, so that the live site is never asked: what
    /// to show while a check waits, and what a request then returns.
    struct StandIn {
        var show: (WKWebView) -> Void
        var fetch: (SitePath) async throws -> (PageResponse, SitePath)
    }
    @ObservationIgnored var standIn: StandIn?

    func standInPassed() {
        finish(.success(()))
    }
    #endif

    override convenience init() {
        self.init(defaults: LaunchDefaults.current)
    }

    init(defaults: UserDefaults) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        if defaults.bool(forKey: Account.leavingKey) {
            leftover = Task { [store = configuration.websiteDataStore] in
                await Self.removeSiteData(from: store)
                defaults.removeObject(forKey: Account.leavingKey)
            }
        }
    }

    func finishLeaving() async {
        await leftover?.value
    }

    func page(at path: SitePath) async throws -> SourcePage {
        for isRetry in [false, true] {
            try await open()
            let session = openings
            do {
                let (response, address) = try await fetch(path)
                if !response.isChallenge {
                    return SourcePage(path: address, html: try response.html())
                }
                // The clearance expired: go through the front door again, unless another
                // request has already done so.
                if state == .ready, openings == session { state = .idle }
            } catch PageError.offline where !isRetry && (state != .ready || openings != session) {
                // The hidden page was replaced while this request was running.
            }
        }
        throw PageError.verificationCancelled
    }

    /// For saving: with no session open, or once the site asks for its check, this stops rather
    /// than showing the check or going through the front door again.
    func quietPage(at path: SitePath) async throws -> SourcePage {
        try await quiet(path, asWholePage: false)
    }

    /// The same for a page as a browser gets it, with the site's bars: only those say who is
    /// signed in.
    func quietWholePage(at path: SitePath) async throws -> SourcePage {
        try await quiet(path, asWholePage: true)
    }

    private func quiet(_ path: SitePath, asWholePage: Bool) async throws -> SourcePage {
        try await open(asking: false)
        // Nobody waits any more for a sign-out that took too long, and it must not reach a later
        // session.
        if asWholePage { try Task.checkCancellation() }
        let session = openings
        let (response, address) = try await fetch(path, asWholePage: asWholePage)
        guard !response.isChallenge else {
            // Unless another request has already gone through the front door again.
            if state == .ready, openings == session { state = .idle }
            throw PageError.verificationCancelled
        }
        return SourcePage(path: address, html: try response.html())
    }

    /// The request the site's own script makes, without a body. Returns the answer's text. An
    /// answer from another address, such as the sign-in page, is not the site taking it.
    func post(_ path: SitePath) async throws -> String {
        for isRetry in [false, true] {
            try await open()
            let session = openings
            let (response, address) = try await fetch(path, method: "POST")
            if !response.isChallenge {
                let body = try response.html()
                guard address == path || SignedInMarks.read(body) == .signedOut else { throw PageError.unexpectedPage }
                return body
            }
            // A request stopped by the check was not taken, so it can be made again.
            if state == .ready, openings == session { state = .idle }
            if isRetry { break }
        }
        throw PageError.verificationCancelled
    }

    /// The next request goes through the front door again, with what the store holds then.
    func forgetOpening() {
        if state == .ready { state = .idle }
    }

    func cancelVerification() {
        finish(.failure(PageError.verificationCancelled))
    }

    // MARK: - Opening the site

    private func open(asking: Bool = true) async throws {
        if state == .ready { return }
        if asking { mayAsk = true }
        try await withCheckedThrowingContinuation { continuation in
            waiters.append(continuation)
            guard state == .idle else { return }
            state = .opening
            Task { await load() }
        }
    }

    private func load() async {
        await leftover?.value
        guard state == .opening else { return }
        #if DEBUG
        if let standIn {
            standIn.show(webView)
            showCheck()
            return
        }
        #endif
        await installContentRules()
        guard state == .opening else { return }
        mainFrameStatus = 0
        mainFrameIsChallenge = false
        webView.load(URLRequest(url: SitePath.origin, timeoutInterval: 30))
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            // Most checks pass by themselves within a few seconds.
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self, self.state == .opening else { return }
            if await self.isShowingChallenge() {
                guard self.state == .opening else { return }
                self.showCheck()
                return
            }
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled, self.state == .opening else { return }
            if await self.isShowingChallenge() {
                guard self.state == .opening else { return }
                self.showCheck()
            } else {
                self.finish(.failure(PageError.offline))
            }
        }
    }

    private func showCheck() {
        if mayAsk { needsReader = true } else { finish(.failure(PageError.verificationCancelled)) }
    }

    private func finish(_ result: Result<Void, any Error>) {
        guard state == .opening else { return }
        watchdog?.cancel()
        needsReader = false
        mayAsk = false
        if case .success = result {
            state = .ready
            openings += 1
        } else {
            state = .idle
            webView.stopLoading()
        }
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume(with: result) }
        if case .success = result { onOpen?() }
    }

    private func isShowingChallenge() async -> Bool {
        if mainFrameIsChallenge { return true }
        let script = "typeof window._cf_chl_opt !== 'undefined'"
        return (try? await webView.evaluateJavaScript(script) as? Bool) ?? false
    }

    /// Keeps ads and trackers from loading in the hidden page. Only the site itself,
    /// its static files and Cloudflare's check are allowed. "blob:" is what a page makes for itself:
    /// it has no host, so it counts as another site, and the check builds workers and frames that way.
    private func installContentRules() async {
        guard !hasContentRules else { return }
        let list = try? await WKContentRuleListStore.default()
            .compileContentRuleList(forIdentifier: "first-party-only", encodedContentRuleList: Self.contentRules)
        guard let list else { return }
        webView.configuration.userContentController.add(list)
        hasContentRules = true
    }

    static let contentRules = #"""
    [
      {"trigger": {"url-filter": ".*", "load-type": ["third-party"]}, "action": {"type": "block"}},
      {"trigger": {"url-filter": "^https://challenges\\.cloudflare\\.com/"}, "action": {"type": "ignore-previous-rules"}},
      {"trigger": {"url-filter": "^https://([a-z0-9-]+\\.)*ekstat\\.com/"}, "action": {"type": "ignore-previous-rules"}},
      {"trigger": {"url-filter": "^blob:"}, "action": {"type": "ignore-previous-rules"}}
    ]
    """#

    // MARK: - Requests

    /// With this header the site answers with parts of pages, which the lists and topics are read from.
    static func headers(wholePage: Bool) -> [String: String] {
        wholePage ? [:] : ["X-Requested-With": "XMLHttpRequest"]
    }

    private func fetch(
        _ path: SitePath, asWholePage: Bool = false, method: String = "GET"
    ) async throws -> (PageResponse, SitePath) {
        #if DEBUG
        if let standIn { return try await standIn.fetch(path) }
        #endif
        let script = """
        const response = await fetch(url, {
          method: method,
          credentials: 'include',
          headers: headers,
          signal: AbortSignal.timeout(20000)
        });
        return {
          status: response.status,
          address: response.url,
          mitigation: response.headers.get('cf-mitigated') ?? '',
          body: await response.text()
        };
        """
        let result: Any?
        do {
            result = try await webView.callAsyncJavaScript(
                script,
                arguments: [
                    "url": path.url.absoluteString, "method": method,
                    "headers": Self.headers(wholePage: asWholePage),
                ],
                in: nil, contentWorld: .page
            )
        } catch {
            throw PageError.offline
        }
        guard let result = result as? [String: Any],
              let status = result["status"] as? Int,
              let body = result["body"] as? String,
              let address = (result["address"] as? String).flatMap(SitePath.init(href:))
        else { throw PageError.unexpectedPage }
        return (PageResponse(status: status, mitigation: result["mitigation"] as? String, body: body), address)
    }
}

extension WebSession: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.targetFrame?.isMainFrame == true, let url = action.request.url else { return .allow }
        #if DEBUG
        if standIn != nil { return url.scheme == "about" ? .allow : .cancel }
        #endif
        return SitePath(href: url.absoluteString) == nil ? .cancel : .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, let http = response.response as? HTTPURLResponse {
            mainFrameStatus = http.statusCode
            mainFrameIsChallenge = http.value(forHTTPHeaderField: "cf-mitigated")?.lowercased() == "challenge"
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        #if DEBUG
        if standIn != nil { return }
        #endif
        Task {
            if await isShowingChallenge() { return }
            guard (200...299).contains(mainFrameStatus) else {
                finish(.failure(PageError.server(mainFrameStatus)))
                return
            }
            finish(.success(()))
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        // A newer load replaced this one; that load reports its own result.
        if (error as NSError).code == NSURLErrorCancelled { return }
        finish(.failure(PageError.offline))
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        if state == .opening {
            finish(.failure(PageError.offline))
        } else {
            state = .idle
        }
    }
}
