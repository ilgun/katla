import Observation
import WebKit

/// The site's own sign-in page in a web view of its own, with the hidden page's data store, so that
/// reading goes on undisturbed.
///
/// The web view is left alone: no script, no message handler, no content rules, no snapshot, no
/// reading of the page. Katla knows its address and that a page has finished loading.
@Observable
final class SignInPage: NSObject {
    static let siteAddress = URL(string: "giris", relativeTo: SitePath.origin)!.absoluteURL

    @ObservationIgnored let webView: WKWebView
    /// The address of the page on screen.
    private(set) var address: URL
    /// Nothing could be shown at all.
    private(set) var hasFailed = false
    /// A page that is not the sign-in page has arrived, and again when it has finished loading.
    @ObservationIgnored var onPage: (() -> Void)?
    @ObservationIgnored private let signIn: URL
    @ObservationIgnored private var watch: NSKeyValueObservation?
    @ObservationIgnored private var hasShown = false
    #if DEBUG
    /// The invented page of the tests, in place of the site's: nothing is fetched.
    @ObservationIgnored var invented: (form: String, after: String, submitted: () -> Void)?
    #endif

    init(address: URL) {
        signIn = address
        self.address = address
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        configuration.defaultWebpagePreferences.preferredContentMode = .mobile
        webView = WKWebView(frame: .zero, configuration: configuration)
        super.init()
        webView.navigationDelegate = self
        webView.uiDelegate = self
        // An address can change without a load, but never to another site. A load for another
        // site changes the web view's address while the old page is still on screen, so that one
        // is shown only when the new page has arrived.
        watch = webView.observe(\.url) { [weak self] _, _ in
            MainActor.assumeIsolated {
                guard let self, let url = self.webView.url, Self.isSameSite(url, self.address) else { return }
                self.address = url
            }
        }
    }

    func start() {
        hasFailed = false
        #if DEBUG
        if let invented {
            webView.loadHTMLString(invented.form, baseURL: signIn)
            return
        }
        #endif
        webView.load(URLRequest(url: signIn, timeoutInterval: 30))
    }

    func stop() {
        onPage = nil
        webView.stopLoading()
    }

    /// The address as it is shown: the host first, then the path. No scheme, query or user name.
    static func shown(_ url: URL) -> String {
        guard var host = url.host(percentEncoded: true) else { return url.absoluteString }
        if let port = url.port { host += ":\(port)" }
        let path = url.path(percentEncoded: true)
        return path == "/" ? host : host + path
    }

    static func hasLock(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https"
    }

    static func isWeb(_ url: URL) -> Bool {
        ["http", "https"].contains(url.scheme?.lowercased())
    }

    static func isSameSite(_ url: URL, _ other: URL) -> Bool {
        url.scheme == other.scheme && url.host() == other.host() && url.port == other.port
    }

    /// Whether `url` is the sign-in page itself, whatever its query.
    static func isSignIn(_ url: URL, of signIn: URL) -> Bool {
        url.host()?.lowercased() == signIn.host()?.lowercased()
            && url.path().lowercased().trimmingSuffix("/") == signIn.path().lowercased()
    }

    private func showAddress() {
        if let url = webView.url { address = url }
    }
}

private extension String {
    func trimmingSuffix(_ suffix: Character) -> String {
        last == suffix ? String(dropLast()) : self
    }
}

extension SignInPage: WKNavigationDelegate, WKUIDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        // Frames are the page's own business; where the reader is taken is not.
        if action.targetFrame?.isMainFrame == false { return .allow }
        guard let url = action.request.url, Self.isWeb(url) else { return .cancel }
        #if DEBUG
        if let invented, action.navigationType == .formSubmitted {
            invented.submitted()
            webView.loadHTMLString(invented.after, baseURL: URL(string: "/", relativeTo: signIn)?.absoluteURL)
            return .cancel
        }
        #endif
        return .allow
    }

    /// A page that wants a new window opens in this one.
    func webView(
        _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
        for action: WKNavigationAction, windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if let url = action.request.url, Self.isWeb(url) { webView.load(action.request) }
        return nil
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        hasShown = true
        hasFailed = false
        showAddress()
        // Not only when loaded: a page with advertisements can take long to finish.
        reportPage()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        showAddress()
        reportPage()
    }

    private func reportPage() {
        if let url = webView.url, !Self.isSignIn(url, of: signIn) { onPage?() }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
        if !hasShown, (error as NSError).code != NSURLErrorCancelled { hasFailed = true }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        start()
    }
}
