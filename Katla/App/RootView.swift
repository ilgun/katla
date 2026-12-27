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
    @State private var window = WindowShape()
    /// Counts the split views made; a new number makes a new one.
    @State private var splits = 0
    /// Whether the split view on screen was made collapsed.
    @State private var isBornCollapsed = false

    private var isRegular: Bool { sizeClass == .regular }
    /// Higher than wide, or standing on a table: one column, as the design has it. A split view
    /// cannot be collapsed by asking, so it is a stack of its own.
    private var isOneColumn: Bool { isRegular && (window.tableFold != nil || window.isUpright) }
    private var hasTwoColumns: Bool { isRegular && !isOneColumn }

    var body: some View {
        ZStack {
            if let session = library.session {
                // Always in the window, so the page keeps running; only its place changes.
                VerificationView(session: session)
                    // Its buttons and the site's own stay off the fold: above it on a table, and on
                    // the left of a book.
                    .aboveFold()
                    .padding(.trailing, hasTwoColumns ? window.bookFold.map { max(window.width - $0.minX, 0) } ?? 0 : 0)
                    .background(Palette.background)
                    .zIndex(session.needsReader ? 1 : -1)
                    .accessibilityHidden(!session.needsReader)
            }
            // Sidebars are translucent; without this the hidden page would show through them.
            Palette.background.ignoresSafeArea()
            Group {
                if isOneColumn {
                    stack
                } else {
                    split
                        // A split view made collapsed never gets the topic's bottom bar back once it
                        // opens (iOS 27.1: Sonraki başlık and Sayfaya git were gone). One made open
                        // keeps it through every fold. So one that was made collapsed is made anew
                        // when it opens, once. ReaderState holds where the reader is.
                        .id(splits)
                        .onAppear { isBornCollapsed = !isRegular }
                }
            }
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
        #if DEBUG
        // For the pose tests only: an element over the fold, to hold the controls' frames against.
        .overlay(alignment: .topLeading) {
            if ProcessInfo.processInfo.arguments.contains("-fold-live") { LiveFold() }
        }
        .overlay {
            if let fold = window.fold {
                GeometryReader { geometry in
                    let origin = geometry.frame(in: .global).origin
                    Color.clear
                        .accessibilityElement()
                        .accessibilityIdentifier("fold")
                        .frame(width: fold.width, height: fold.height)
                        .position(x: fold.midX - origin.x, y: fold.midY - origin.y)
                        .allowsHitTesting(false)
                }
            }
        }
        #endif
        .tint(Palette.textPrimary)
        // Measured behind everything and past the keyboard, which would otherwise make a tall window
        // wide while the reader types.
        .background {
            Color.clear
                .onGeometryChange(for: WindowShape.self) { WindowShape($0) } action: { window = $0 }
                .ignoresSafeArea(.keyboard)
        }
        // Here and not in the list, which may be out of sight while a topic is read.
        .onChange(of: reader.visit) { Task { await reader.loadMoreAhead(from: library) } }
        // The fold's angle moves nothing: only whether there is a fold, and where.
        .animation(nil, value: window)
        .environment(\.listCanFade, hasTwoColumns)
        .environment(\.isOpenLayout, hasTwoColumns)
        .environment(\.tableFold, isOneColumn ? window.tableFold : nil)
        .environment(\.bookClearance, hasTwoColumns ? (window.bookFold?.width ?? 0) / 2 : 0)
        .onChange(of: isRegular) {
            if isRegular, isBornCollapsed {
                reader.keepListPlace()
                isBornCollapsed = false
                splits += 1
            }
        }
        // Either way the list is made anew, and goes where it was.
        .onChange(of: isOneColumn) { reader.keepListPlace() }
        .onChange(of: hasTwoColumns, initial: true) {
            // The list goes where it was: it is made anew, or its rows wrap anew at another
            // width, and the same distance from the top would be another row.
            reader.keepListPlace()
            if hasTwoColumns {
                reader.widen()
            } else {
                reader.narrow()
            }
        }
    }

    /// On a table a sheet lies wholly under the fold, its handle too.
    private func detents(_ usual: Set<PresentationDetent>) -> Set<PresentationDetent> {
        guard isOneColumn, let fold = window.tableFold else { return usual }
        return [.height(max(window.bottom - fold.maxY - 12, 200))]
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
            .presentationDetents(detents([.medium, .large]))
        case .share(let url):
            ShareSheet(url: url) { reader.sheet = nil }
                .presentationDetents(detents([.medium, .large]))
        case .report(let entry, let author):
            ReportSheet(entry: entry, author: author)
                .presentationDetents(detents([.large]))
                // Open, on the side of the entries it is about.
                .presentationPlacement(hasTwoColumns ? .trailing : .automatic)
        }
    }

    private var split: some View {
        @Bindable var reader = reader
        let isOpen = isRegular
        // Held like a book the columns are equal, and nothing comes near the fold.
        let book = window.bookFold
        let clear = (book?.width ?? 0) / 2
        let half = book?.midX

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
                    if isOpen {
                        VStack(spacing: 0) {
                            tabPicker
                            if let channel = reader.list.channel { channelName(channel) }
                        }
                        .background(Palette.background)
                    }
                }
                .navigationTitle(reader.list.title)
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
                    }
                }
                .navigationDestination(for: ReaderState.Panel.self) { PanelScreen(panel: $0) }
          }
          // The system draws no line between the columns on this background. Over the whole stack,
          // so the settings, the search and the saved topics have it too.
          .overlay(alignment: .trailing) {
              // Held like a book the fold is the line between them.
              if isOpen, book == nil {
                  Palette.separator
                      .frame(width: 1)
                      .ignoresSafeArea(edges: .vertical)
                      .allowsHitTesting(false)
              }
          }
          // Padding and not a safe area: a list's rows run on into a safe area, and can be pressed there.
          .padding(.trailing, clear)
          // Else the column's own material shows in what the padding leaves.
          .background(Palette.background.ignoresSafeArea())
          .navigationSplitViewColumnWidth(min: half ?? 260, ideal: half ?? 312, max: half ?? 380)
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
                    // A pushed screen does not get the column's padding.
                    case .screen(let screen):
                        ReadingScreen(screen: screen).padding(.leading, clear).background(Palette.background)
                    case .panel(let panel): PanelScreen(panel: panel)
                    }
                }
            }
            .padding(.leading, clear)
            .background(Palette.background.ignoresSafeArea())
        }
        .navigationSplitViewStyle(.balanced)
    }

    /// One column with room: the same state in a plain stack. The list is its root; the topic, what
    /// links lead to, and the panels lie over it in the order they were opened.
    private var stack: some View {
        let routes = Binding(
            get: {
                let panels = reader.panels.map(Route.panel)
                var screens: [Route] = []
                if reader.selection != nil, let topic = reader.currentTopic {
                    screens = [.screen(.fromList(topic))] + reader.detailPath.map(Route.screen)
                }
                return reader.panelsCoverTopic ? screens + panels : panels + screens
            },
            set: { (routes: [Route]) in
                let screens = routes.compactMap(\.screen)
                reader.panels = routes.compactMap(\.panel)
                reader.detailPath = screens.filter { !$0.isFromList }
                if !screens.contains(where: \.isFromList), reader.selection != nil { reader.selection = nil }
            })

        return NavigationStack(path: routes) {
            TopicList()
                .aboveFold()
                .navigationTitle(reader.list.title)
                .toolbarTitleDisplayMode(.inlineLarge)
                .toolbarMinimizationBehavior(.never, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Ara", systemImage: "magnifyingglass") { reader.show(.search) }
                    }
                    tabItems
                }
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .screen(let screen):
                        ReadingScreen(screen: screen)
                            .id(screen.isFromList ? reader.visit : -screen.id)
                    case .panel(let panel): PanelScreen(panel: panel)
                    }
                }
        }
    }

    /// Open, above the list: the three lists, Listeler and search. When the words do not fit in one
    /// line, the two buttons go under them.
    private var tabPicker: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                // The picker's own ideal width has air to spare and never fits, so the words say
                // how much it needs, and it takes what room there is.
                feedWords
                    .hidden()
                    .frame(maxWidth: .infinity)
                    .overlay { feedPicker }
                buttons
            }
            VStack(alignment: .trailing, spacing: 4) {
                feedPicker
                buttons
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    /// Room for the three segments, which are all as wide as the longest word.
    private var feedWords: some View {
        HStack(spacing: 0) {
            ForEach(Feed.allCases) { _ in
                Text(Feed.popular.title).padding(.horizontal, 4)
            }
        }
        // The segmented control's words do not grow with the text size.
        .font(.system(size: 13, weight: .semibold))
        .fixedSize()
        .accessibilityHidden(true)
    }

    private var feedPicker: some View {
        @Bindable var reader = reader
        // No segment is chosen while a channel is on screen.
        let feed = Binding<Feed?>(
            get: { reader.list.feed },
            set: { if let feed = $0 { reader.list = .feed(feed) } })
        return Picker("Liste", selection: feed) {
            ForEach(Feed.allCases) { feed in
                Text(feed.title).tag(Feed?.some(feed))
            }
        }
        .pickerStyle(.segmented)
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            ListsMenu(isInBar: false)
            Button("Ara", systemImage: "magnifyingglass") { reader.show(.search) }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(Palette.text)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        // As in a system bar: larger symbols would not fit their 44 points.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    /// The bar has no room for a channel's name, so it has a line of its own that stays.
    private func channelName(_ channel: Channel) -> some View {
        Text(channel.name)
            .font(Typeface.topicRow.weight(.semibold))
            .foregroundStyle(Palette.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)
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
                let isChosen = reader.list == .feed(feed)
                Toggle(isOn: Binding(get: { isChosen }, set: { _ in reader.list = .feed(feed) })) {
                    Label(feed.title, systemImage: feed.symbol)
                }
                .tint(Palette.textSecondary)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
            // The disc of the chosen state takes the colour of the chosen tabs'.
            ListsMenu(isInBar: true)
                .tint(Palette.textSecondary)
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
                .aboveFold()
        } else {
            TopicScreen(screen: screen)
        }
    }
}

private struct PanelScreen: View {
    let panel: ReaderState.Panel
    @Environment(\.bookClearance) private var clearance

    var body: some View {
        Group {
            switch panel {
            case .search: SearchScreen()
            case .saved: SavedScreen()
            case .settings: SettingsScreen()
            case .blocked: BlockedAuthors()
            case .channels: ChannelsScreen()
            }
        }
        // A pushed screen does not get the column's padding.
        .padding(.trailing, clearance)
        .background(Palette.background)
        // The list's column is not to be folded away from here either.
        .toolbar(removing: .sidebarToggle)
        .aboveFold()
    }
}

#if DEBUG
/// For the pose tests only: what the system reports about the fold now, asked every second and not
/// taken from `window`, so a test can tell an app that ignores a fold from one that was not told.
private struct LiveFold: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            GeometryReader { geometry in
                // Reading the date makes each tick ask again.
                let _ = context.date
                let fold = geometry.reservedRegions(kind: .division).first(where: \.isActive)
                Color.clear
                    .frame(width: 1, height: 1)
                    .accessibilityElement()
                    .accessibilityIdentifier("fold-live")
                    .accessibilityLabel(fold.map { "\($0.frame)" } ?? "none")
            }
        }
        .allowsHitTesting(false)
    }
}
#endif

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
