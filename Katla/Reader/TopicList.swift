import SwiftUI

/// The topics of the chosen list.
struct TopicList: View {
    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @Environment(Account.self) private var account
    @State private var failures: [Listing: String] = [:]
    @State private var refreshFailed = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.listCanFade) private var canFade
    @State private var onScreen = OnScreen()

    /// The rows in sight. Not view state: nothing is drawn differently as they come and go.
    private final class OnScreen {
        var rows: Set<SitePath> = []
        var isShown = false
    }

    var body: some View {
        @Bindable var reader = reader
        let list = reader.list
        let page = reader.lists[list]
        let topics = page?.topics ?? []

        let isFaded = reader.isListFaded && canFade && contrast != .increased

        ScrollViewReader { proxy in
            List(selection: $reader.selection) {
                ForEach(topics) { topic in
                    TopicRow(topic: topic, isCurrent: reader.isCurrent(topic.path), isFaded: isFaded) { isVisible in
                        if isVisible { onScreen.rows.insert(topic.path) } else { onScreen.rows.remove(topic.path) }
                    }
                    .tag(topic.path)
                    .onAppear {
                        // The next page, when one of the last ten rows comes.
                        if page?.next != nil, topics.suffix(10).contains(topic) {
                            Task { await reader.loadMore(list, from: library) }
                        }
                    }
                }
                more(of: list)
            }
            .listStyle(.plain)
            // A finger that moved sideways is not a tap, though the rows would take it for one.
            .gesture(SidewaysTouch())
            .environment(\.defaultMinListRowHeight, 44)
            .scrollContentBackground(.hidden)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: isFaded)
            // A finger on the list, resting or moving, means the reader is looking at it.
            .onScrollPhaseChange { _, phase in
                reader.isListBusy = phase != .idle
                if phase == .tracking || phase == .interacting { reader.restoreList() }
                if phase == .idle, let top = topics.first(where: { onScreen.rows.contains($0.path) }) {
                    reader.listTops[list] = top.path
                }
            }
            .onChange(of: reader.listPlace, initial: true) { place(proxy) }
            // Under a topic the list does not move when told to, so it is told again when it shows.
            .onAppear {
                onScreen.isShown = true
                place(proxy)
            }
            .onDisappear { onScreen.isShown = false }
            .onChange(of: reader.reveal, initial: true) {
                guard let path = reader.reveal else { return }
                // No anchor: the list moves only as far as it must.
                proxy.scrollTo(path)
                reader.revealed()
            }
        }
        // Each list is a view of its own, so one does not inherit another's scroll position.
        .id(list)
        .background(Palette.background)
        .refreshable {
            await load(list)
            // olay's own refresh has just shown what there is.
            if list != .feed(.olay) { await account.checkOlay() }
            // The list as it is now: `topics` is the one from before the refresh.
            refreshFailed = failures[list] != nil && !(reader.lists[list]?.topics ?? []).isEmpty
        }
        .alert("Liste yenilenemedi", isPresented: $refreshFailed) {} message: { Text(failures[list] ?? "") }
        .overlay(alignment: .top) {
            if page == nil, failures[list] == nil, !isEnded(list) {
                Skeleton(groups: [[0.68, 0.5, 0.37, 0.62, 0.85, 0.44, 0.56, 0.64, 0.39, 0.52]], spacing: 32)
                    .padding(20)
            }
        }
        .overlay {
            if isEnded(list) {
                ended
            } else if page != nil, topics.isEmpty, list == .feed(.olay) {
                nothingNew
            } else if topics.isEmpty, let failure = failures[list] {
                FailureView(title: "Liste açılamadı", message: failure) { Task { await load(list) } }
            } else if page != nil, topics.isEmpty, list.channel != nil {
                emptyChannel
            }
        }
        // Also when a session is back: olay is then to be loaded while it is on screen.
        .task(id: Wanted(list: list, isEnded: isEnded(list))) {
            // With the dot on, what is kept of olay is not what the dot speaks of.
            if reader.lists[list] == nil || (list == .feed(.olay) && account.hasNew) {
                await load(list)
            } else if list == .feed(.olay) {
                account.saw(topics)
            }
        }
    }

    private struct Wanted: Hashable {
        let list: Listing
        let isEnded: Bool
    }

    private func place(_ proxy: ScrollViewProxy) {
        guard let path = reader.listPlace else { return }
        proxy.scrollTo(path, anchor: .top)
        if onScreen.isShown { reader.placedList() }
    }

    /// Under the last topic of a channel while its next page is on the way, or did not come.
    @ViewBuilder
    private func more(of list: Listing) -> some View {
        if reader.loadingMore.contains(list) {
            Text("Yükleniyor")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .modifier(PlainRow())
        } else if let failure = reader.moreFailures[list] {
            VStack(spacing: 0) {
                Text(failure)
                    .font(Typeface.meta)
                    .foregroundStyle(Palette.textSecondary)
                    .multilineTextAlignment(.center)
                Button { Task { await reader.retryMore(list, from: library) } } label: {
                    Text("Tekrar dene")
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .font(Typeface.button)
                .foregroundStyle(Palette.link)
                .buttonStyle(.borderless)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .modifier(PlainRow())
        }
    }

    private var emptyChannel: some View {
        ContentUnavailableView {
            Text("Bugün başlık yok")
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
        } description: {
            Text("Bu kanala bugün yazılmamış.")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
        }
        // The list stays under it, to be pulled.
        .allowsHitTesting(false)
    }

    private func isEnded(_ list: Listing) -> Bool {
        if case .ended = account.state { list == .feed(.olay) } else { false }
    }

    private var nothingNew: some View {
        ContentUnavailableView {
            Text("Yeni bir şey yok")
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
        } description: {
            Text("Takip ettiğin başlıklar yeni entry alınca burada görünür.")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
        }
        // The list stays under it, to be pulled.
        .allowsHitTesting(false)
    }

    private var ended: some View {
        ContentUnavailableView {
            Text("Oturumun kapandı")
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
        } description: {
            Text("Site oturumunu sonlandırmış. Okumaya devam edebilirsin; olay için yeniden giriş yap.")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
        } actions: {
            // A reader whose session has ended has read the promises already.
            CapsuleButton("Giriş yap") { account.openSignInPage() }
        }
        .background(Palette.background)
    }

    private func load(_ list: Listing) async {
        if isEnded(list) { return }
        failures[list] = nil
        do {
            let page = try await library.firstPage(of: list)
            reader.setList(page, in: list)
            if list == .feed(.olay) { NSLog("OLAYPROBE loaded") }
            if list == .feed(.olay) { account.saw(page.topics) }
            if page.topics.isEmpty, list.feed != nil, list != .feed(.olay) { failures[list] = String(localized: "Burada henüz başlık yok.") }
            if library.opensFirstTopic, reader.currentTopic == nil { reader.selection = page.topics.first?.path }
        } catch is SessionEnded {
            account.sessionEnded()
        } catch {
            // A cancelled load is not a failure: the reader moved on to another list.
            if !Task.isCancelled { failures[list] = error.localizedDescription }
        }
    }
}

/// A row of the list that is not a topic.
private struct PlainRow: ViewModifier {
    func body(content: Content) -> some View {
        content
            .selectionDisabled()
            .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
            .listRowSeparator(.hidden)
            .listRowBackground(Palette.background)
    }
}

/// Takes a touch that moves sideways away from the rows, so that a swipe back too many opens
/// nothing. It does nothing else: it shares the touch with every other recogniser, so scrolling,
/// pulling to refresh and the system's gestures carry on as they were.
private struct SidewaysTouch: UIGestureRecognizerRepresentable {
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let movement = pan.velocity(in: pan.view)
            return abs(movement.x) > abs(movement.y)
        }

        func gestureRecognizer(
            _ recognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        // That the touch is taken from the row once this begins is the whole of the fix.
        pan.cancelsTouchesInView = true
        pan.delegate = context.coordinator
        return pan
    }
}

struct TopicRow: View {
    let topic: TopicSummary
    let isCurrent: Bool
    var isFaded = false
    var visibility: (Bool) -> Void = { _ in }

    /// The current row never recedes.
    private var recedes: Bool { isFaded && !isCurrent }

    var body: some View {
        #if DEBUG
        let _ = Work.rowBodies[topic.title, default: 0] += 1
        #endif
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            // Semibold is wider and can take another line. Every row makes room for it, so that
            // marking a row cannot move the rows below.
            ZStack(alignment: .topLeading) {
                Text(topic.title)
                    .font(Typeface.topicRow.weight(.semibold))
                    .hidden()
                Text(topic.title)
                    .font(isCurrent ? Typeface.topicRow.weight(.semibold) : Typeface.topicRow)
                    .foregroundStyle(isCurrent ? Palette.textPrimary : recedes ? Palette.textReceded : Palette.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !topic.count.isEmpty {
                Text(topic.count)
                    .font(Typeface.count)
                    // Clear, not gone: it keeps its space, so no title wraps anew and no row moves.
                    .foregroundStyle(recedes ? Color.clear : Palette.textSecondary)
                    .accessibilityLabel("\(topic.count) entry")
            }
        }
        .padding(.vertical, 11)
        // Before the list row settings: a modifier around them would drop them.
        .onScrollVisibilityChange(threshold: 0.9) { visibility($0) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("topic:\(topic.title)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
        .listRowSeparator(.hidden)
        .listRowBackground(
            RoundedRectangle(cornerRadius: 12)
                .fill(isCurrent ? Palette.selection : Palette.background)
                .padding(.horizontal, 8)
        )
    }
}
