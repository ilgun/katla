import Testing
import WebKit
@testable import Katla

/// The hidden page must stay free of ads, but the site's check has to be able to run in it.
@MainActor
struct ContentRulesTests {
    /// Cloudflare's check builds workers, scripts and frames inside the page. They have no host, so
    /// a rule against other sites can hit them too.
    @Test func partsMadeInsideThePageStillLoad() async throws {
        let results = try await run(rules: WebSession.contentRules)
        #expect(results == ["blob worker": "ok", "blob script": "ok", "blob frame": "ok", "srcdoc frame": "ok", "blank frame": "ok"])
    }

    private func run(rules: String) async throws -> [String: String] {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let list = try #require(try await WKContentRuleListStore.default()
            .compileContentRuleList(forIdentifier: "parts", encodedContentRuleList: rules))
        configuration.userContentController.add(list)
        let webView = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 600), configuration: configuration)
        webView.loadHTMLString("<!doctype html><title>parts</title><body></body>", baseURL: SitePath.origin)
        // Ten seconds at most, so that a page that never loads fails the test and does not hang it.
        for _ in 0..<200 where webView.isLoading || webView.title != "parts" {
            try await Task.sleep(for: .milliseconds(50))
        }
        try #require(webView.title == "parts", "The page did not load")
        let value = try await webView.callAsyncJavaScript(Self.script, arguments: [:], in: nil, contentWorld: .page)
        return try #require(value as? [String: String])
    }

    private static let script = """
        const blob = (text, type) => URL.createObjectURL(new Blob([text], { type }));
        const attempt = (start) => Promise.race([
          new Promise((resolve) => start(() => resolve('ok'), () => resolve('blocked'))),
          new Promise((resolve) => setTimeout(() => resolve('no answer'), 8000))
        ]);
        const frame = (name, set) => attempt((ok, no) => {
          addEventListener('message', (event) => { if (event.data === name) ok(); });
          const element = document.createElement('iframe');
          element.onerror = no;
          set(element);
          document.body.append(element);
        });
        const page = (name) => `<script>parent.postMessage('${name}', '*')</script>`;
        return {
          'blob worker': await attempt((ok, no) => {
            const worker = new Worker(blob("postMessage('ok')", 'text/javascript'));
            worker.onmessage = ok;
            worker.onerror = no;
          }),
          'blob script': await attempt((ok, no) => {
            const element = document.createElement('script');
            element.onload = ok;
            element.onerror = no;
            element.src = blob('1', 'text/javascript');
            document.head.append(element);
          }),
          'blob frame': await frame('blob', (element) => { element.src = blob(page('blob'), 'text/html'); }),
          'srcdoc frame': await frame('srcdoc', (element) => { element.srcdoc = page('srcdoc'); }),
          'blank frame': await attempt((ok, no) => {
            const element = document.createElement('iframe');
            element.onload = ok;
            element.onerror = no;
            element.src = 'about:blank';
            document.body.append(element);
          })
        };
        """
}
