#if DEBUG
import Foundation

/// An invented sign-in for tests and pictures, so that the live site is never asked. Its form
/// leads to a page after which the site says that "ornek okur" is signed in.
final class SampleAccountSite: AccountSite {
    static let name = "ornek okur"
    static let address = URL(string: "https://ornek.invalid/giris")!

    private var isSignedIn = false

    func whoIsSignedIn() async -> SignedInMarks {
        isSignedIn ? .signedIn(Self.name) : .unknown
    }

    func endSession() async {
        isSignedIn = false
    }

    func finishLeaving() async {}

    func olay() async -> OlayAnswer {
        OlayAnswer.read(SampleSource.olay)
    }

    /// "-follow refused" is a site that does not take it.
    func setFollowed(_ followed: Bool, topic: SitePath, link: FollowLink?) async -> FollowResult {
        let arguments = ProcessInfo.processInfo.arguments
        // Long enough to see the label before it changes back.
        try? await Task.sleep(for: .seconds(1))
        return arguments.contains("-follow") && arguments.contains("refused") ? .refused : .done
    }

    func makeSignInPage() -> SignInPage {
        let page = SignInPage(address: Self.address)
        page.invented = (Self.form, Self.after, { [weak self] in self?.isSignedIn = true })
        return page
    }

    private static func document(_ body: String) -> String {
        """
        <meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
        <body style="margin:0;padding:16px;background:#888;color:#111;font:17px -apple-system">\(body)</body>
        """
    }

    private static let field = #"style="display:block;width:100%;box-sizing:border-box;margin:8px 0;padding:10px;font:17px -apple-system""#

    private static let form = document("""
        <p style="height:220px">uydurma giriş sayfası</p>
        <form method="post" action="/">
        <input name="ad" aria-label="ad" autocomplete="off" autocorrect="off" autocapitalize="none" \(field)>
        <input type="password" name="sifre" aria-label="sifre" autocomplete="off" \(field)>
        <button \(field)>Giriş yap</button>
        </form>
        <p style="height:300px">uydurma sayfanın devamı</p>
        """)

    private static let after = document("<p>uydurma ana sayfa</p>")
}
#endif
