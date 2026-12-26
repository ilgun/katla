#if DEBUG
import WebKit

extension WebSession {
    /// A session with an invented page where the site's check would be, for pictures.
    static func standingIn() -> WebSession {
        let session = WebSession()
        session.standIn = StandIn(
            show: { webView in
                webView.loadHTMLString(
                    """
                    <meta name="viewport" content="width=device-width, initial-scale=1">
                    <body style="margin:0;height:100vh;display:flex;align-items:center;justify-content:center;
                    background:#222;color:#929292;font:16px -apple-system;text-align:center">
                    sitenin kontrol sayfası<br>burada açılır</body>
                    """, baseURL: nil)
            },
            fetch: { _ in throw PageError.verificationCancelled })
        return session
    }
}
#endif
