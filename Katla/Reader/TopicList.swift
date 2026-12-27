import SwiftUI

/// The topics of the chosen tab.
struct TopicList: View {
    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @State private var failures: [Feed: String] = [:]
    @State private var refreshFailed = false
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.listCanFade) private var canFade
    @State private var onScreen = OnScreen()

    /// The rows in sight. Not view state: nothing is drawn differently as they come and go.
    private final class OnScreen {
        var rows: Set<SitePath> = []
    }

    var body: some View {
        @Bindable var reader = reader
        let feed = reader.tab
        let topics = reader.lists[feed] ?? []

        let isFaded = reader.isListFaded && canFade && contrast != .increased

        ScrollViewReader { proxy in
            List(topics, selection: $reader.selection) { topic in
                TopicRow(topic: topic, isCurrent: topic.path == reader.currentTopic, isFaded: isFaded) { isVisible in
                    if isVisible { onScreen.rows.insert(topic.path) } else { onScreen.rows.remove(topic.path) }
                }
                .tag(topic.path)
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
                    reader.listTops[feed] = top.path
                }
            }
            .onChange(of: reader.listPlace, initial: true) {
                guard let path = reader.listPlace else { return }
                proxy.scrollTo(path, anchor: .top)
                reader.placedList()
            }
            .onChange(of: reader.reveal, initial: true) {
                guard let path = reader.reveal else { return }
                // No anchor: the list moves only as far as it must.
                proxy.scrollTo(path)
                reader.revealed()
            }
        }
        // Each tab has its own list, so one does not inherit another's scroll position.
        .id(feed)
        .background(Palette.background)
        .refreshable {
            await load(feed)
            // The list as it is now: `topics` is the one from before the refresh.
            refreshFailed = failures[feed] != nil && !(reader.lists[feed] ?? []).isEmpty
        }
        .alert("Liste yenilenemedi", isPresented: $refreshFailed) {} message: { Text(failures[feed] ?? "") }
        .overlay(alignment: .top) {
            if topics.isEmpty, failures[feed] == nil {
                Skeleton(groups: [[0.68, 0.5, 0.37, 0.62, 0.85, 0.44, 0.56, 0.64, 0.39, 0.52]], spacing: 32)
                    .padding(20)
            }
        }
        .overlay {
            if topics.isEmpty, let failure = failures[feed] {
                FailureView(title: "Liste açılamadı", message: failure) { Task { await load(feed) } }
            }
        }
        .task(id: feed) {
            if reader.lists[feed] == nil { await load(feed) }
        }
    }

    private func load(_ feed: Feed) async {
        failures[feed] = nil
        do {
            let topics = try await library.topics(in: feed)
            reader.setTopics(topics, in: feed)
            if topics.isEmpty { failures[feed] = String(localized: "Burada henüz başlık yok.") }
            if library.opensFirstTopic, reader.currentTopic == nil { reader.selection = topics.first?.path }
        } catch {
            // A cancelled load is not a failure: the reader moved on to another tab.
            if !Task.isCancelled { failures[feed] = error.localizedDescription }
        }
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
