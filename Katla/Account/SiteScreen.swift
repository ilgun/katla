import SwiftUI
import WebKit

/// A page of the site's own, over the whole screen: a title, a line about it, the page and Vazgeç.
/// The site's check and its sign-in page are shown this way.
struct SiteScreen<Caption: View>: View {
    let title: LocalizedStringKey
    let webView: WKWebView
    let cancel: () -> Void
    @ViewBuilder let caption: Caption

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            // At the largest sizes the words would squeeze the site's page out of sight.
            if typeSize.isAccessibilitySize {
                ScrollView { content(pageHeight: 420) }
            } else {
                content(pageHeight: nil)
            }
        }
        .background(Palette.background)
    }

    private func content(pageHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title)
                .font(Typeface.topicTitle)
                .foregroundStyle(Palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            caption
                .padding(.top, 12)
            BrowserHost(webView: webView)
                .frame(height: pageHeight)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .padding(.vertical, 20)
            CapsuleButton("Vazgeç", action: cancel)
        }
        .padding(28)
        .frame(maxWidth: 806, maxHeight: .infinity, alignment: .topLeading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct BrowserHost: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}

/// The site's sign-in page, with its real address above it.
struct SignInScreen: View {
    let page: SignInPage
    let cancel: () -> Void

    var body: some View {
        SiteScreen(title: "Siteye giriş", webView: page.webView, cancel: cancel) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if SignInPage.hasLock(page.address) {
                        Image(systemName: "lock")
                            .accessibilityLabel(Text("Güvenli bağlantı"))
                    }
                    Text(verbatim: SignInPage.shown(page.address))
                        .lineLimit(2)
                        .accessibilityIdentifier("sign-in-address")
                }
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
                if page.hasFailed {
                    Text(verbatim: PageError.offline.errorDescription ?? "")
                        .font(Typeface.topicRow)
                        .foregroundStyle(Palette.text)
                }
            }
        }
    }
}
