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
    @ObservationIgnored private var state = State.idle
    @ObservationIgnored private var waiters: [CheckedContinuation<Void, any Error>] = []
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var mainFrameStatus = 0
    @ObservationIgnored private var hasContentRules = false

    private enum State { case idle, opening, ready }

    override init() {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
    }

    func html(for path: SitePath) async throws -> String {
        try await open()
        var response = try await fetch(path)
        if response.isChallenge {
            // The clearance expired: go through the site's front door again, once.
            state = state == .ready ? .idle : state
            try await open()
            response = try await fetch(path)
        }
        if response.isChallenge { throw PageError.verificationCancelled }
        return try response.html()
    }

    func cancelVerification() {
        finish(.failure(PageError.verificationCancelled))
    }

    // MARK: - Opening the site

    private func open() async throws {
        if state == .ready { return }
        try await withCheckedThrowingContinuation { continuation in
            waiters.append(continuation)
            guard state == .idle else { return }
            state = .opening
            Task { await load() }
        }
    }

    private func load() async {
        await installContentRules()
        guard state == .opening else { return }
        mainFrameStatus = 0
        webView.load(URLRequest(url: SitePath.origin, timeoutInterval: 30))
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            // Most checks pass by themselves within a few seconds.
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self, self.state == .opening else { return }
            if await self.isShowingChallenge() {
                guard self.state == .opening else { return }
                self.needsReader = true
                return
            }
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled, self.state == .opening else { return }
            if await self.isShowingChallenge() {
                guard self.state == .opening else { return }
                self.needsReader = true
            } else {
                self.finish(.failure(PageError.offline))
            }
        }
    }

    private func finish(_ result: Result<Void, any Error>) {
        guard state == .opening else { return }
        watchdog?.cancel()
        needsReader = false
        if case .success = result {
            state = .ready
        } else {
            state = .idle
            webView.stopLoading()
        }
        let pending = waiters
        waiters = []
        pending.forEach { $0.resume(with: result) }
    }

    private func isShowingChallenge() async -> Bool {
        let script = "typeof window._cf_chl_opt !== 'undefined'"
        return (try? await webView.evaluateJavaScript(script) as? Bool) ?? false
    }

    /// Keeps ads and trackers from loading in the hidden page. Only the site itself,
    /// its static files and Cloudflare's check are allowed.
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
      {"trigger": {"url-filter": "^https://([a-z0-9-]+\\.)*ekstat\\.com/"}, "action": {"type": "ignore-previous-rules"}}
    ]
    """#

    // MARK: - Requests

    private func fetch(_ path: SitePath) async throws -> PageResponse {
        let script = """
        const response = await fetch(url, {
          credentials: 'include',
          headers: { 'X-Requested-With': 'XMLHttpRequest' },
          signal: AbortSignal.timeout(20000)
        });
        return {
          status: response.status,
          mitigation: response.headers.get('cf-mitigated') ?? '',
          body: await response.text()
        };
        """
        let result: Any?
        do {
            result = try await webView.callAsyncJavaScript(
                script, arguments: ["url": path.url.absoluteString], in: nil, contentWorld: .page
            )
        } catch {
            throw PageError.offline
        }
        guard let result = result as? [String: Any],
              let status = result["status"] as? Int,
              let body = result["body"] as? String
        else { throw PageError.unexpectedPage }
        return PageResponse(status: status, mitigation: result["mitigation"] as? String, body: body)
    }
}

extension WebSession: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.targetFrame?.isMainFrame == true, let url = action.request.url else { return .allow }
        return SitePath(href: url.absoluteString) == nil ? .cancel : .allow
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse) async -> WKNavigationResponsePolicy {
        if response.isForMainFrame, let http = response.response as? HTTPURLResponse {
            mainFrameStatus = http.statusCode
        }
        return .allow
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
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
