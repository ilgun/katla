import SwiftUI

struct TopicScreen: View {
    let screen: ReaderState.Screen

    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @Environment(SavedStore.self) private var saved
    @Environment(\.isOpenLayout) private var isOpen
    @Environment(\.tableFold) private var tableFold
    @State private var reach = Reach()
    @Environment(\.listCanFade) private var listCanFade
    /// The system's own, which leaves the app; the one set below reads links here.
    @Environment(\.openURL) private var openURL
    @State private var keeper = PlaceKeeper()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sidePadding: CGFloat { isOpen ? 28 : 20 }

    /// How far the page can be scrolled from where it is. It changes at the ends, not on the way.
    private struct Reach: Equatable {
        var isAtTop = true
        var isAtEnd = false
        var visible: CGFloat = 0
        var end: CGFloat = 0
    }

    private var showsSaveStatus: Bool {
        let address = state.address.web.unfiltered.value
        return saved.progress?.address == address || saved.failure?.address == address
    }

    private var state: TopicState { reader.state(of: screen) }

    /// Known from the list before the page has arrived.
    private var title: String {
        state.title ?? (screen.isFromList ? reader.currentTitle : nil) ?? ""
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.background)
            // For the back button and VoiceOver; the page shows the title itself.
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            // On a table the bar over the entries names the topic.
            .toolbar(removing: tableFold == nil ? .title : nil)
            .toolbar { toolbar }
            .overlay(alignment: .bottom) {
                SaveStatus(address: state.address.web.unfiltered.value)
                    .padding(.horizontal, 16)
                    .background(Palette.surface, in: Capsule())
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                    .opacity(showsSaveStatus ? 1 : 0)
            }
            .modifier(AboveFold {
                TableControls(canGoBack: !reach.isAtTop, canGoOn: !reach.isAtEnd) { direction in
                    reader.keepOpen()
                    keeper.step(direction, visible: reach.visible, end: reach.end)
                }
            })
            .task(id: state.request) { await state.load(from: library) }
            // The title going from over the entries, or coming back, moves them without a new width.
            .onChange(of: tableFold == nil) {
                keeper.watch(state)
                keeper.entriesChanged()
            }
            // Out here: the column of entries goes while all of them are hidden.
            .onChange(of: reader.blocks.names) {
                keeper.watch(state)
                keeper.entriesChanged()
            }
            .environment(\.openURL, OpenURLAction { url in
                // Following any link is using the topic, wherever it leads.
                reader.keepOpen()
                guard let path = SitePath(href: url.absoluteString), path.isReadable else { return .systemAction }
                reader.follow(path, from: state.address)
                return .handled
            })
    }

    @ViewBuilder
    private var content: some View {
        if let page = state.page, state.entries.isEmpty {
            standing {
                VStack(spacing: 0) {
                    emptyPage(page)
                        .frame(maxHeight: .infinity)
                    if page.count > 1 { pager(for: page).padding(.horizontal, sidePadding) }
                }
            }
        } else if let page = state.page {
            column {
                heading
                if page.path.isFiltered { filterLine }
                if let copy = page.copy {
                    Text(copy)
                        .font(Typeface.meta)
                        .foregroundStyle(Palette.textSecondary)
                        .frame(minHeight: 32)
                }
                ForEach(state.entries) { entry in
                    EntryView(
                        entry: entry, reader: reader, marked: keeper.marked, keeper: keeper,
                        isOnTable: tableFold != nil)
                }
                if page.count > 1 { pager(for: page) }
            }
            // The scroll goes straight to the keeper, not through view state: nothing is drawn again
            // because the page moved.
            // Scrolling is reading: the topic stays open if the phone closes now. A scroll that no
            // finger drags, as VoiceOver's may be, is reported as animating.
            .onScrollPhaseChange { _, phase in
                if phase == .interacting || (phase == .animating && !keeper.isRestoring) { reader.keepOpen() }
                keeper.scrolling(phase)
            }
            .scrollPosition($keeper.position)
            .onScrollGeometryChange(for: CGPoint.self) { geometry in
                // The offset, and as x the width it was measured at: one must not arrive without the other.
                CGPoint(x: geometry.containerSize.width, y: geometry.contentOffset.y + geometry.contentInsets.top)
            } action: { _, scroll in
                keeper.watch(state)
                let moved = keeper.see(offset: scroll.y, width: scroll.x)
                if listCanFade { reader.read(moved) }
            }
            // The frame is already inside the safe area, so its top is the top of what can be read.
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
                keeper.watch(state)
                keeper.see(edge: frame.minY, width: frame.width)
            }
            .onScrollGeometryChange(for: Reach.self) { geometry in
                let offset = geometry.contentOffset.y + geometry.contentInsets.top
                let end = max(geometry.contentSize.height - geometry.containerSize.height, 0)
                return Reach(isAtTop: offset <= 0.5, isAtEnd: offset >= end - 0.5,
                             visible: geometry.containerSize.height, end: end)
            } action: { _, reach in
                self.reach = reach
            }
            .task(id: keeper.marked) {
                guard keeper.marked != nil else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.4)) { keeper.fade() }
            }
            .onAppear { keeper.watch(state) }
            // A new page starts at its top.
            .id(page.number)
        } else if let failure = state.failure {
            standing {
                FailureView(title: "Başlık açılamadı", message: failure) {
                    reader.keepOpen()
                    state.retry()
                }
            }
        } else {
            column {
                heading.padding(.bottom, 16)
                Skeleton(groups: [[0.96, 1, 0.58], [1, 0.94, 0.98, 0.4], [0.92, 0.7]], spacing: 16)
            }
        }
    }

    /// The title, with something that does not scroll in the space under it.
    private func standing(@ViewBuilder _ content: () -> some View) -> some View {
        VStack(spacing: 0) {
            // The same column as the entries, so the title does not jump sideways.
            heading
                .frame(maxWidth: 514)
                .padding(.horizontal, sidePadding)
                .frame(maxWidth: .infinity)
            content()
                .frame(maxHeight: .infinity)
        }
    }

    private func showAll() {
        reader.keepOpen()
        state.showAll()
    }

    private var filterLine: some View {
        HStack(alignment: .firstTextBaseline) {
            if let count = reader.todayCount(for: screen) {
                Text("bugün \(count) entry")
                    .foregroundStyle(Palette.textSecondary)
            }
            Spacer(minLength: 12)
            Button { showAll() } label: {
                Text("Tüm entry'leri göster")
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .foregroundStyle(Palette.link)
            .buttonStyle(.borderless)
        }
        .font(Typeface.meta)
    }

    @ViewBuilder
    private func emptyPage(_ page: TopicPage) -> some View {
        if page.entries.isEmpty {
            noEntries(page)
        } else {
            ContentUnavailableView {
                Text("Entry'ler gizli")
                    .font(Typeface.button)
                    .foregroundStyle(Palette.textPrimary)
            } description: {
                Text("Bu sayfadaki entry'lerin hepsini engellediğin yazarlar yazmış.")
                    .font(Typeface.meta)
                    .foregroundStyle(Palette.textSecondary)
            } actions: {
                // The unfiltered topic may hold entries by others.
                if page.path.isFiltered {
                    CapsuleButton("Tüm entry'leri göster", color: Palette.link) { showAll() }
                }
                CapsuleButton("Engellenen yazarlar") { reader.show(.blocked) }
            }
        }
    }

    private func noEntries(_ page: TopicPage) -> some View {
        let isFiltered = page.path.isFiltered
        return ContentUnavailableView {
            Text(isFiltered ? "Bugün entry yok" : "Entry yok")
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
        } description: {
            Text(isFiltered ? "Bu başlığa bugün yazılmamış. Eskilerini okuyabilirsin." : "Bu sayfada entry yok.")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
        } actions: {
            if isFiltered {
                CapsuleButton("Tüm entry'leri göster", color: Palette.link) { showAll() }
            }
        }
    }

    private func column(@ViewBuilder _ content: () -> some View) -> some View {
        let views = content()
        return ScrollView {
            // Not lazy: keeping the place needs every line, and a page has few entries.
            VStack(alignment: .leading, spacing: 0) { views }
                .frame(maxWidth: 514)
                .padding(.horizontal, sidePadding)
                .frame(maxWidth: .infinity)
                .coordinateSpace(.named(PlaceKeeper.column))
        }
    }

    @ViewBuilder
    private var heading: some View {
        // On a table the bar over the entries names the topic.
        if tableFold == nil { titleText }
    }

    private var titleText: some View {
        Text(title)
            .font(isOpen ? Typeface.topicTitleOpen : Typeface.topicTitle)
            .foregroundStyle(Palette.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .padding(.top, 8)
    }

    private func pager(for page: TopicPage) -> some View {
        HStack(spacing: 4) {
            pagerButton("İlk sayfa", "chevron.left.to.line", page.number > 1) { turn(to: 1) }
            pagerButton("Önceki sayfa", "chevron.left", page.number > 1) { turn(to: page.number - 1) }
            Text("\(page.number) / \(page.count)")
                .font(Typeface.count)
                .foregroundStyle(Palette.text)
                .padding(.horizontal, 8)
            pagerButton("Sonraki sayfa", "chevron.right", page.number < page.count) { turn(to: page.number + 1) }
            pagerButton("Son sayfa", "chevron.right.to.line", page.number < page.count) { turn(to: page.count) }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.vertical, 24)
    }

    private func turn(to number: Int) {
        reader.keepOpen()
        state.turn(to: number)
    }

    private func pagerButton(
        _ title: LocalizedStringKey, _ symbol: String, _ isEnabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .frame(width: 48, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(Palette.text)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if tableFold != nil, let page = state.page, page.count > 1 {
            ToolbarItem(placement: .topBarTrailing) {
                Text("\(page.number) / \(page.count)")
                    .font(Typeface.count)
                    .foregroundStyle(Palette.textSecondary)
            }
        }
        ToolbarItemGroup(placement: .bottomBar) {
            if screen.isFromList {
                Button("Sonraki başlık", systemImage: "chevron.down") { reader.step(1) }
                    .disabled(reader.neighbor(1) == nil)
            }
            Button("Sayfaya git", systemImage: "doc.text") {
                reader.keepOpen()
                reader.sheet = .pages(screen)
            }
                .disabled((state.page?.count ?? 1) <= 1)
        }
        .visibilityPriority(.high)
        ToolbarOverflowMenu {
            if screen.isFromList {
                Button("Önceki başlık", systemImage: "chevron.up") { reader.step(-1) }
                    .disabled(reader.neighbor(-1) == nil)
            }
            // A single entry's page is not the topic.
            if state.address.isTopic {
                Button("Çevrimdışı kaydet", systemImage: "arrow.down.to.line") {
                    reader.keepOpen()
                    saved.save(state.address, from: library)
                }
                // One save at a time.
                .disabled(saved.progress != nil || state.page == nil)
            }
            // A button and not ShareLink, which cannot say that the reader is using the topic.
            Button("Başlığı paylaş", systemImage: "square.and.arrow.up") {
                reader.keepOpen()
                reader.sheet = .share(state.address.web.url)
            }
            Button("Safari'de aç", systemImage: "safari") {
                reader.keepOpen()
                openURL(state.address.web.url)
            }
            Button("Kaydedilenler", systemImage: "bookmark") { reader.show(.saved) }
            Button("Ayarlar", systemImage: "slider.horizontal.3") { reader.show(.settings) }
        }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let url: URL
    let close: () -> Void

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        // Inside a sheet the controller cannot close the sheet itself, after "Copy" for one.
        // Not when an action was cancelled: a discarded mail draft comes back to the choices.
        controller.completionWithItemsHandler = { activity, completed, _, _ in
            if completed || activity == nil { close() }
        }
        return controller
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct EntryView: View {
    let entry: Entry
    /// Only told things from here: reading it in the body would draw the entry again as it changes.
    let reader: ReaderState
    var marked: Place?
    /// None where no place is kept.
    var keeper: PlaceKeeper?
    var showsAuthor = true
    /// Handed in: read here from the environment it would draw every entry again as the screen is.
    var isOnTable = false

    var body: some View {
        #if DEBUG
        let _ = Work.entryBodies[entry.id, default: 0] += 1
        #endif
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.body)
                .font(isOnTable ? Typeface.entryTable : Typeface.entry)
                .foregroundStyle(Palette.text)
                .tint(Palette.link)
                // Tokens ask for 28-point lines at size 18 and 35 at 22; the typeface gives about 23.5
                // and 28.7 by itself.
                .lineSpacing(isOnTable ? 6.3 : 4.5)
                .textSelection(.enabled)
                .backgroundPreferenceValue(Text.LayoutKey.self) { layouts in
                    if let marked, marked.anchor.entry == entry.id {
                        marker(marked, on: layouts)
                    }
                }
                // As wide as the column, so a short text is seen to change with it like a long one.
                .frame(maxWidth: .infinity, alignment: .leading)
                // Larger on a table, so other lines at the same width.
                .modifier(LineReporter(entry: entry.id, style: TextSettings.shared.style + (isOnTable ? " table" : "")) {
                    keeper?.report($0, of: entry.id)
                } moved: {
                    keeper?.move(entry.id, to: $0)
                })
            // No spacing before the button: its own 44 points hold the room, and an edited
            // entry's two times need the width.
            HStack(spacing: 0) {
                HStack(spacing: 12) {
                    if showsAuthor {
                        Button {
                            reader.keepOpen()
                            reader.showAuthor(entry.author)
                        } label: {
                            Text(entry.author)
                                .foregroundStyle(Palette.link)
                                // Wider than a short name, to be tapped; taken back below.
                                .padding(.horizontal, 18)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, -18)
                    }
                    Text(entry.date)
                    if entry.favorites > 0 {
                        HStack(spacing: 4) {
                            Image(systemName: "heart")
                            Text("\(entry.favorites)").monospacedDigit()
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(entry.favorites) favori")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                menu
                    // The dots end where the text does.
                    .padding(.trailing, -12)
            }
            .font(Typeface.meta)
            .foregroundStyle(Palette.textSecondary)
            .frame(minHeight: 44)
            // Runs past the text on both sides, into the reader's side padding.
            Palette.entryLine
                .frame(height: 1)
                .padding(.horizontal, -12)
                .padding(.top, 4)
                .accessibilityHidden(true)
        }
        .padding(.top, 18)
    }

    /// A menu on its button only: a press or a gesture on the text would compete with selecting
    /// it and with the back swipe.
    private var menu: some View {
        Menu {
            Button("Paylaş", systemImage: "square.and.arrow.up") {
                reader.keepOpen()
                if let path = SitePath(href: "/entry/\(entry.id)") { reader.sheet = .share(path.url) }
            }
            Button("Metni kopyala", systemImage: "doc.on.doc") {
                reader.keepOpen()
                UIPasteboard.general.string = String(entry.body.characters)
            }
            Button("Şikâyet et", systemImage: "flag") {
                reader.keepOpen()
                reader.sheet = .report(entry.id, author: entry.author)
            }
            Button("Yazarı engelle", systemImage: "nosign", role: .destructive) {
                reader.keepOpen()
                reader.blockAsked = entry.author
            }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Entry menüsü")
    }

    private func marker(_ place: Place, on layouts: [Text.LayoutKey.AnchoredLayout]) -> some View {
        GeometryReader { geometry in
            ForEach(Array(layouts.enumerated()), id: \.offset) { _, anchored in
                let origin = geometry[anchored.origin]
                let boxes = anchored.layout.boxes(paragraph: place.anchor.paragraph, characters: place.words)
                ForEach(Array(boxes.enumerated()), id: \.offset) { _, box in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Palette.placeMarker)
                        .frame(width: box.width + 4, height: box.height)
                        .offset(x: origin.x + box.minX - 2, y: origin.y + box.minY)
                }
            }
        }
        .transition(.opacity)
        .accessibilityHidden(true)
    }
}

struct PagePicker: View {
    let current: Int
    let count: Int
    let choose: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private func page(_ number: Int) -> some View {
        Button {
            choose(number)
            dismiss()
        } label: {
            Text(verbatim: "\(number)")
                .font(number == current ? Typeface.button : Typeface.topicRow)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .foregroundStyle(number == current ? Palette.onAccent : Palette.text)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(number == current ? Palette.accentFill : Palette.control, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(number == current ? .isSelected : [])
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: typeSize.isAccessibilitySize ? 3 : 5), spacing: 8) {
                        ForEach(1...max(count, 1), id: \.self) { number in
                            page(number).id(number)
                        }
                    }
                    .padding(20)
                }
                .onAppear { proxy.scrollTo(current, anchor: .center) }
            }
            .background(Palette.surface)
            .navigationTitle("Sayfaya git")
            // Leading, with the close button across from it.
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Kapat", systemImage: "xmark") { dismiss() }
                }
            }
        }
    }
}
