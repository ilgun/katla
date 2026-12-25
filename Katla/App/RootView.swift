import SwiftUI
import WebKit

struct RootView: View {
    @Environment(Library.self) private var library

    var body: some View {
        ZStack {
            if let session = library.session {
                // Always in the window, so the page keeps running; only its place changes.
                VerificationView(session: session)
                    .zIndex(session.needsReader ? 1 : -1)
                    .accessibilityHidden(!session.needsReader)
            }
            // Sidebars are translucent; without this the hidden page would show through them.
            Color(uiColor: .systemBackground).ignoresSafeArea()
            TabView {
                ForEach(Feed.allCases) { feed in
                    Tab(feed.title, systemImage: feed.symbol) {
                        FeedScreen(feed: feed)
                    }
                }
            }
            .accessibilityHidden(library.session?.needsReader ?? false)
        }
    }
}

/// The site's own check, shown only when it needs a tap.
private struct VerificationView: View {
    let session: WebSession

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Site senden kısa bir doğrulama istiyor").font(.headline)
                    Text("Tamamlayınca kaldığın yere döneceksin.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Vazgeç") { session.cancelVerification() }
            }
            .padding()
            BrowserHost(webView: session.webView)
        }
        .background(Color(uiColor: .systemBackground))
    }
}

private struct BrowserHost: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
