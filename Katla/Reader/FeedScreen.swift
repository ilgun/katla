import SwiftUI

/// Topics on the left and entries on the right when there is room, one column when there isn't.
struct FeedScreen: View {
    let feed: Feed

    @Environment(Library.self) private var library
    @State private var topics: [TopicSummary] = []
    @State private var failure: String?
    @State private var refreshFailed = false
    @State private var selection: SitePath?
    @State private var trail: [SitePath] = []

    var body: some View {
        NavigationSplitView {
            list
                .navigationTitle(feed.title)
                .navigationBarTitleDisplayMode(.inline)
                .navigationSplitViewColumnWidth(min: 260, ideal: 320, max: 380)
        } detail: {
            NavigationStack(path: $trail) {
                if let selection {
                    TopicScreen(path: selection, open: open)
                        .id(selection)
                        .navigationDestination(for: SitePath.self) { TopicScreen(path: $0, open: open) }
                } else {
                    ContentUnavailableView("Okumak için bir başlık seç", systemImage: "text.alignleft")
                }
            }
        }
        .navigationSplitViewStyle(.balanced)
        .task { if topics.isEmpty { await load() } }
        .onChange(of: selection) { trail = [] }
    }

    private var list: some View {
        List(topics, selection: $selection) { topic in
            TopicRow(topic: topic).tag(topic.path)
        }
        .listStyle(.plain)
        .refreshable {
            await load()
            refreshFailed = failure != nil && !topics.isEmpty
        }
        .alert("Liste yenilenemedi", isPresented: $refreshFailed) {} message: { Text(failure ?? "") }
        .overlay {
            if topics.isEmpty {
                if let failure {
                    FailureView(message: failure) { Task { await load() } }
                } else {
                    ProgressView("Başlıklar yükleniyor")
                }
            }
        }
    }

    private func load() async {
        failure = nil
        do {
            topics = try await library.topics(in: feed)
            if topics.isEmpty { failure = "Burada henüz başlık yok." }
            if library.opensFirstTopic, selection == nil { selection = topics.first?.path }
        } catch {
            failure = error.localizedDescription
        }
    }

    private func open(_ path: SitePath) { trail.append(path) }
}

private struct TopicRow: View {
    let topic: TopicSummary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(topic.title)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !topic.count.isEmpty {
                Text(topic.count)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("\(topic.count) entry")
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct FailureView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Yüklenemedi", systemImage: "exclamationmark.triangle")
        } description: {
            Text(message)
        } actions: {
            Button("Tekrar dene", action: retry).buttonStyle(.bordered)
        }
    }
}
