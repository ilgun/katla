import SwiftUI
import WebKit

extension EnvironmentValues {
    /// Whether there is room for both columns. Decided once, by the window: a column inside a
    /// split view reports its own size class.
    @Entry var isOpenLayout = false
    /// Open and wider than high, where the list fades while the reader reads.
    @Entry var listCanFade = false
}

/// One split view for every pose: topics on the left and entries on the right when there is
/// room, one column with the system's back gesture when there isn't.
struct RootView: View {
    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var isLandscape = false
    @State private var startedClosed: Bool?
    @State private var hasOpened = false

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
                // A split view made collapsed never gets the topic's bottom bar back once it
                // opens (iOS 27.1: Sonraki başlık and Sayfaya git were gone). One made open keeps
                // it through every fold. So a phone that was closed at launch gets a new split view
                // the first time it opens, and only then. ReaderState holds where the reader is.
                .id(startedClosed == true && (hasOpened || sizeClass == .regular))
                .accessibilityHidden(library.session?.needsReader ?? false)
        }
        .sheet(item: Bindable(reader).sheet) { sheet in
            self.content(of: sheet)
        }
        .alert(
            "\(reader.blockAsked ?? "") engellensin mi?",
            isPresented: Binding(get: { reader.blockAsked != nil }, set: { if !$0 { reader.blockAsked = nil } }),
            presenting: reader.blockAsked
        ) { author in
            Button("Engelle", role: .destructive) { reader.blocks.block(author) }
            Button("Vazgeç", role: .cancel) {}
        } message: { _ in
            Text("Entry'lerini artık görmezsin. Ayarlar, Engellenen yazarlar'dan geri alabilirsin.")
        }
        .tint(Palette.textPrimary)
        .onGeometryChange(for: Bool.self) { $0.size.width > $0.size.height } action: { isLandscape = $0 }
        .environment(\.listCanFade, sizeClass == .regular && isLandscape)
        .environment(\.isOpenLayout, sizeClass == .regular)
        .onChange(of: sizeClass, initial: true) {
            if startedClosed == nil { startedClosed = sizeClass != .regular }
            if sizeClass == .regular {
                if startedClosed == true, !hasOpened { reader.keepListPlace() }
                hasOpened = true
                reader.widen()
            } else {
                reader.narrow()
            }
        }
    }

    @ViewBuilder
    private func content(of sheet: ReaderState.Sheet) -> some View {
        switch sheet {
        case .pages(let screen):
            let state = reader.state(of: screen)
            PagePicker(current: state.page?.number ?? 1, count: state.page?.count ?? 1) { number in
                reader.keepOpen()
                state.turn(to: number)
            }
        case .share(let url):
            ShareSheet(url: url) { reader.sheet = nil }
                .presentationDetents([.medium, .large])
        case .report(let entry, let author):
            ReportSheet(entry: entry, author: author)
                .presentationDetents([.large])
                // Open, on the side of the entries it is about.
                .presentationPlacement(sizeClass == .regular ? .trailing : .automatic)
        }
    }

    private var split: some View {
        @Bindable var reader = reader
        let isOpen = sizeClass == .regular

        // Closed and on a topic, the panels go over it; otherwise they are the list column's.
        let overTopic = !isOpen && reader.selection != nil && reader.panelsCoverTopic
        let listPanels = Binding(
            get: { overTopic ? [] : reader.panels },
            set: { if !overTopic { reader.panels = $0 } })
        let topicRoutes = Binding(
            get: { reader.detailPath.map(Route.screen) + (overTopic ? reader.panels.map(Route.panel) : []) },
            set: { (routes: [Route]) in
                reader.detailPath = routes.compactMap(\.screen)
                if overTopic { reader.panels = routes.compactMap(\.panel) }
            })

        return NavigationSplitView {
          NavigationStack(path: listPanels) {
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
                    if !isOpen {
                        searchItem
                        ToolbarSpacer(.fixed, placement: .bottomBar)
                        tabItems
                        settingsItem
                    }
                }
                .navigationDestination(for: ReaderState.Panel.self) { PanelScreen(panel: $0) }
          }
          // The system draws no line between the columns on this background. Over the whole stack,
          // so the settings, the search and the saved topics have it too.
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
            NavigationStack(path: topicRoutes) {
                Group {
                    if let topic = reader.currentTopic {
                        ReadingScreen(screen: .fromList(topic))
                            .id(reader.visit)
                    } else {
                        nothingChosen
                    }
                }
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .screen(let screen): ReadingScreen(screen: screen)
                    case .panel(let panel): PanelScreen(panel: panel)
                    }
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    private var tabPicker: some View {
        @Bindable var reader = reader
        return HStack(spacing: 8) {
            Picker("Liste", selection: $reader.tab) {
                ForEach(Feed.allCases) { feed in
                    Text(feed.title).tag(feed)
                }
            }
            .pickerStyle(.segmented)
            Button("Ara", systemImage: "magnifyingglass") { reader.show(.search) }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.text)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 4)
    }

    private var searchItem: some ToolbarContent {
        ToolbarItem(placement: .bottomBar) {
            Button("Ara", systemImage: "magnifyingglass") { reader.show(.search) }
        }
        .visibilityPriority(.high)
    }

    private var settingsItem: some ToolbarContent {
        ToolbarOverflowMenu {
            Button("Kaydedilenler", systemImage: "bookmark") { reader.show(.saved) }
            Button("Ayarlar", systemImage: "slider.horizontal.3") { reader.show(.settings) }
        }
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
        .toolbar { settingsItem }
    }
}

/// What the detail column's stack holds.
private enum Route: Hashable {
    case screen(ReaderState.Screen)
    case panel(ReaderState.Panel)

    var screen: ReaderState.Screen? {
        if case .screen(let screen) = self { screen } else { nil }
    }

    var panel: ReaderState.Panel? {
        if case .panel(let panel) = self { panel } else { nil }
    }
}

/// A topic, or an author's page: both are read in the same column.
private struct ReadingScreen: View {
    let screen: ReaderState.Screen

    var body: some View {
        if screen.path.authorName != nil {
            AuthorScreen(screen: screen)
        } else {
            TopicScreen(screen: screen)
        }
    }
}

private struct PanelScreen: View {
    let panel: ReaderState.Panel

    var body: some View {
        Group {
            switch panel {
            case .search: SearchScreen()
            case .saved: SavedScreen()
            case .settings: SettingsScreen()
            case .blocked: BlockedAuthors()
            }
        }
        // The list's column is not to be folded away from here either.
        .toolbar(removing: .sidebarToggle)
    }
}

/// The site's own check, shown only when it needs a tap.
private struct VerificationView: View {
    let session: WebSession
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            // At the largest sizes the words would squeeze the site's page out of sight.
            if typeSize.isAccessibilitySize {
                ScrollView { check(pageHeight: 420) }
            } else {
                check(pageHeight: nil)
            }
        }
        .background(Palette.background)
    }

    private func check(pageHeight: CGFloat?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Site kısa bir kontrol istiyor")
                .font(Typeface.topicTitle)
                .foregroundStyle(Palette.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Bazen isteğin bir insandan geldiğini doğrulamak istiyorlar. Tamamlayınca kaldığın yerden devam edersin.")
                .font(Typeface.topicRow)
                .foregroundStyle(Palette.text)
                .padding(.top, 12)
            BrowserHost(webView: session.webView)
                .frame(height: pageHeight)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .padding(.vertical, 20)
            CapsuleButton("Vazgeç") { session.cancelVerification() }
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
