import SwiftUI

/// The topics of the chosen tab.
struct TopicList: View {
    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @State private var failures: [Feed: String] = [:]
    @State private var refreshFailed = false

    var body: some View {
        @Bindable var reader = reader
        let feed = reader.tab
        let topics = reader.lists[feed] ?? []

        List(topics, selection: $reader.selection) { topic in
            TopicRow(topic: topic, isCurrent: topic.path == reader.currentTopic)
                .tag(topic.path)
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 44)
        .scrollContentBackground(.hidden)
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
                Skeleton(lines: [0.68, 0.5, 0.37, 0.62, 0.85, 0.44, 0.56], spacing: 32)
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

struct TopicRow: View {
    let topic: TopicSummary
    let isCurrent: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            // Semibold is wider and can take another line. Every row makes room for it, so that
            // marking a row cannot move the rows below.
            ZStack(alignment: .topLeading) {
                Text(topic.title)
                    .font(Typeface.topicRow.weight(.semibold))
                    .hidden()
                Text(topic.title)
                    .font(isCurrent ? Typeface.topicRow.weight(.semibold) : Typeface.topicRow)
                    .foregroundStyle(isCurrent ? Palette.textPrimary : Palette.text)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !topic.count.isEmpty {
                Text(topic.count)
                    .font(Typeface.count)
                    .foregroundStyle(Palette.textSecondary)
                    .accessibilityLabel("\(topic.count) entry")
            }
        }
        .padding(.vertical, 11)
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
