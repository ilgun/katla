import SwiftUI
import WebKit

extension EnvironmentValues {
    /// Whether there is room for both columns. Decided once, by the window: a column inside a
    /// split view reports its own size class.
    @Entry var isOpenLayout = false
}

/// One split view for every pose: topics on the left and entries on the right when there is
/// room, one column with the system's back gesture when there isn't.
struct RootView: View {
    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        ZStack {
            if let session = library.session {
                // Always in the window, so the page keeps running; only its place changes.
                VerificationView(session: session)
                    .zIndex(session.needsReader ? 1 : -1)
                    .accessibilityHidden(!session.needsReader)
            }
            // Sidebars are translucent; without this the hidden page would show through them.
            Palette.background.ignoresSafeArea()
            split
                .accessibilityHidden(library.session?.needsReader ?? false)
        }
        .tint(Palette.textPrimary)
        .environment(\.isOpenLayout, sizeClass == .regular)
        .onChange(of: sizeClass, initial: true) {
            if sizeClass == .regular { reader.widen() } else { reader.narrow() }
        }
    }

    private var split: some View {
        @Bindable var reader = reader
        let isOpen = sizeClass == .regular

        return NavigationSplitView {
            TopicList()
                .safeAreaInset(edge: .top) {
                    // Opaque, or the rows would show through it as they scroll past.
                    if isOpen { tabPicker.background(Palette.background) }
                }
                .navigationTitle(reader.tab.title)
                .navigationBarTitleDisplayMode(.inline)
                // Open, the picker names the list and takes the place of the bar.
                .toolbarVisibility(isOpen ? .hidden : .automatic, for: .navigationBar)
                // By default the bar leaves as the list scrolls down and is back on return from a
                // topic, which pushed every row down. The list must not move.
                .toolbarMinimizationBehavior(.never, for: .navigationBar)
                .toolbar(removing: .sidebarToggle)
                .toolbar {
                    if !isOpen { tabItems }
                }
                // The system draws no line between the columns on this background.
                .overlay(alignment: .trailing) {
                    if isOpen {
                        Palette.separator
                            .frame(width: 1)
                            .ignoresSafeArea(edges: .vertical)
                            .allowsHitTesting(false)
                    }
                }
                .navigationSplitViewColumnWidth(min: 260, ideal: 312, max: 380)
        } detail: {
            NavigationStack(path: $reader.detailPath) {
                Group {
                    if let topic = reader.currentTopic {
                        TopicScreen(screen: .fromList(topic))
                            .id(reader.visit)
                    } else {
                        nothingChosen
                    }
                }
                .navigationDestination(for: ReaderState.Screen.self) { TopicScreen(screen: $0) }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var tabPicker: some View {
        @Bindable var reader = reader
        return Picker("Liste", selection: $reader.tab) {
            ForEach(Feed.allCases) { feed in
                Text(feed.title).tag(feed)
            }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    /// Closed, the tabs are ordinary toolbar items; the system stacks them in its strip.
    private var tabItems: some ToolbarContent {
        ToolbarItemGroup(placement: .bottomBar) {
            ForEach(Feed.allCases) { feed in
                // A toggle, so that the system draws the chosen tab as chosen.
                Toggle(isOn: Binding(get: { reader.tab == feed }, set: { _ in reader.tab = feed })) {
                    Label(feed.title, systemImage: feed.symbol)
                }
                .tint(Palette.textSecondary)
                .accessibilityAddTraits(reader.tab == feed ? .isSelected : [])
            }
        }
        .visibilityPriority(.high)
    }

    private var nothingChosen: some View {
        ContentUnavailableView {
            Text("Bir başlık seç")
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
        } description: {
            Text("Soldaki listeden seçtiğin başlık burada açılır.")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
        }
        .background(Palette.background)
    }
}

/// The site's own check, shown only when it needs a tap.
private struct VerificationView: View {
    let session: WebSession

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Site senden kısa bir doğrulama istiyor")
                        .font(Typeface.button)
                        .foregroundStyle(Palette.textPrimary)
                    Text("Tamamlayınca kaldığın yere döneceksin.")
                        .font(Typeface.meta)
                        .foregroundStyle(Palette.textSecondary)
                }
                Spacer()
                Button("Vazgeç") { session.cancelVerification() }
                    .font(Typeface.button)
                    .foregroundStyle(Palette.link)
            }
            .padding()
            BrowserHost(webView: session.webView)
        }
        .background(Palette.background)
    }
}

private struct BrowserHost: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ view: WKWebView, context: Context) {}
}
