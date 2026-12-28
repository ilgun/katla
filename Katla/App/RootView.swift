import SwiftUI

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
    @Environment(Account.self) private var account
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var window = WindowShape()
    /// Counts the split views made; a new number makes a new one.
    @State private var splits = 0
    /// Whether the split view on screen was made collapsed.
    @State private var isBornCollapsed = false

    private var isRegular: Bool { sizeClass == .regular }
    /// Higher than wide: one column, as the design has it. A split view cannot be collapsed by
    /// asking, so it is a stack of its own.
    private var isOneColumn: Bool { isRegular && window.isUpright }
    private var hasTwoColumns: Bool { isRegular && !isOneColumn }

    var body: some View {
        ZStack {
            if let session = library.session {
                // Always in the window, so the page keeps running; only its place changes.
                VerificationView(session: session)
                    // Also over the sign-in page: the question after it may be waiting for this check.
                    .zIndex(session.needsReader ? 3 : -1)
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
            .accessibilityHidden(library.session?.needsReader ?? false || account.page != nil)
            if let page = account.page {
                // Over everything, and here for every pose, so that folding leaves it alone.
                SignInScreen(page: page) { account.closeSignInPage() }
                    .zIndex(2)
                    .accessibilityHidden(library.session?.needsReader ?? false)
            }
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
        .alert("Çıkış yapılsın mı?", isPresented: Bindable(reader).signOutAsked) {
            Button("Çıkış yap") { account.signOut() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Bu telefondaki oturum kapanır ve olay listesi kalkar. Sabitlediğin kanallar, kaydettiklerin, engellediklerin ve ayarların kalır.")
        }
        // What is kept of olay belongs to the session it came with.
        .onChange(of: account.state) {
            NSLog("OLAYPROBE forgot, there was \(reader.lists[.feed(.olay)] == nil ? "nothing" : "A LOADED LIST")")
            reader.forget(.feed(.olay))
            if account.state == .signedOut, reader.list == .feed(.olay) { reader.list = .feed(.popular) }
        }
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
        // A window of another shape changes the layout at once.
        .animation(nil, value: window)
        .environment(\.listCanFade, hasTwoColumns)
        .environment(\.isOpenLayout, hasTwoColumns)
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

    @ViewBuilder
    private func content(of sheet: ReaderState.Sheet) -> some View {
        switch sheet {
        case .pages(let screen):
            let state = reader.state(of: screen)
            PagePicker(current: state.page?.number ?? 1, count: state.page?.count ?? 1) { number in
                reader.keepOpen()
                state.turn(to: number)
            }
            .presentationDetents([.medium, .large])
        case .share(let url):
            ShareSheet(url: url) { reader.sheet = nil }
                .presentationDetents([.medium, .large])
        case .report(let entry, let author):
            ReportSheet(entry: entry, author: author)
                .presentationDetents([.large])
                // Open, on the side of the entries it is about.
                .presentationPlacement(hasTwoColumns ? .trailing : .automatic)
        case .signIn, .follow:
            SignInSheet(following: sheet.topicToFollow)
                .presentationDetents([.height(360), .large])
                .presentationPlacement(hasTwoColumns ? .trailing : .automatic)
        }
    }

    private var split: some View {
        @Bindable var reader = reader
        let isOpen = isRegular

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
                .navigationDestination(for: ReaderState.Panel.self) { panel in
                    PanelScreen(panel: panel)
                        // A line of its own: what is pushed lies over the one of the stack.
                        .overlay(alignment: .trailing) { if isOpen { ColumnLine() } }
                }
          }
          .overlay(alignment: .trailing) { if isOpen { ColumnLine() } }
          // Wider with four lists, so that no word is cut.
          .navigationSplitViewColumnWidth(min: 260, ideal: account.feeds.count > 3 ? 348 : 312, max: 380)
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

    /// Open, above the list: the lists, Listeler and search.
    private var tabPicker: some View {
        HStack(spacing: 6) {
            feedPicker
            HStack(spacing: 0) {
                ListsMenu(isInBar: false)
                Button("Ara", systemImage: "magnifyingglass") { reader.show(.search) }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.plain)
                    .foregroundStyle(Palette.text)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private var feedPicker: some View {
        @Bindable var reader = reader
        // No segment is chosen while a channel is on screen.
        let feed = Binding<Feed?>(
            get: { reader.list.feed },
            set: { if let feed = $0 { reader.list = .feed(feed) } })
        return Picker("Liste", selection: feed) {
            ForEach(account.feeds) { feed in
                Text(feed.title)
                    .accessibilityLabel(name(of: feed))
                    .tag(Feed?.some(feed))
            }
        }
        .pickerStyle(.segmented)
        // Beside the last word, which is olay: the system's segments hold a word or a picture.
        .overlay(alignment: .trailing) {
            if account.hasNew {
                Circle()
                    .fill(Palette.link)
                    .frame(width: 8, height: 8)
                    .padding(.trailing, 7)
                    .offset(y: -6)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        // A control made anew, so that the segments are laid out for their number, and so that
        // VoiceOver hears of the dot: a segment keeps the name it was made with.
        .id("\(account.feeds.count) \(account.hasNew)")
    }

    private func name(of feed: Feed) -> String {
        feed == .olay && account.hasNew ? String(localized: "olay, yeni entry var") : feed.title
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
            ForEach(account.feeds) { feed in
                // A toggle, so that the system draws the chosen tab as chosen.
                let isChosen = reader.list == .feed(feed)
                Toggle(isOn: Binding(get: { isChosen }, set: { _ in reader.list = .feed(feed) })) {
                    if feed == .olay, account.hasNew {
                        Label { Text(name(of: feed)) } icon: { Image(uiImage: Self.bellWithDot) }
                    } else {
                        Label(feed.title, systemImage: feed.symbol)
                    }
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

    /// The strip shows only a symbol, so the dot is drawn into it. In its own colours: a tinted
    /// picture would be one colour.
    private static let bellWithDot: UIImage = {
        let symbol = UIImage(systemName: "bell", withConfiguration: UIImage.SymbolConfiguration(pointSize: 17, weight: .medium))?
            .withTintColor(UIColor(Palette.textSecondary), renderingMode: .alwaysOriginal) ?? UIImage()
        let size = CGSize(width: symbol.size.width + 8, height: symbol.size.height + 4)
        return UIGraphicsImageRenderer(size: size).image { context in
            symbol.draw(at: CGPoint(x: 4, y: 4))
            UIColor(Palette.link).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: size.width - 8, y: 0, width: 8, height: 8))
        }.withRenderingMode(.alwaysOriginal)
    }()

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

/// Between the columns, where the system draws no line on this background.
private struct ColumnLine: View {
    var body: some View {
        Palette.separator
            .frame(width: 1)
            .ignoresSafeArea(edges: .vertical)
            .allowsHitTesting(false)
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
            case .channels: ChannelsScreen()
            }
        }
        // The list's column is not to be folded away from here either.
        .toolbar(removing: .sidebarToggle)
    }
}

/// The site's own check, shown only when it needs a tap.
private struct VerificationView: View {
    let session: WebSession

    var body: some View {
        SiteScreen(title: "Site kısa bir kontrol istiyor", webView: session.webView) {
            session.cancelVerification()
        } caption: {
            Text("Bazen isteğin bir insandan geldiğini doğrulamak istiyorlar. Tamamlayınca kaldığın yerden devam edersin.")
                .font(Typeface.topicRow)
                .foregroundStyle(Palette.text)
        }
    }
}
