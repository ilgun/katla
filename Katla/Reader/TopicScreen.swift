import SwiftUI

struct TopicScreen: View {
    let path: SitePath
    let open: (SitePath) -> Void

    @Environment(Library.self) private var library
    @State private var request: Request
    @State private var page: TopicPage?
    @State private var shown: Request?
    @State private var failure: String?

    /// Changing this loads a page; `attempt` lets a failed page be asked for again.
    private struct Request: Hashable {
        var path: SitePath
        var attempt = 0
    }

    init(path: SitePath, open: @escaping (SitePath) -> Void) {
        self.path = path
        self.open = open
        _request = State(initialValue: Request(path: path))
    }

    var body: some View {
        Group {
            if let page {
                entries(of: page)
            } else if let failure {
                FailureView(message: failure) { request.attempt += 1 }
            } else {
                ProgressView("Entry'ler yükleniyor")
            }
        }
        .navigationTitle(page?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .task(id: request) { await load() }
        .environment(\.openURL, OpenURLAction { url in
            guard let path = SitePath(href: url.absoluteString), path.isReadable else { return .systemAction }
            open(path)
            return .handled
        })
    }

    private func entries(of page: TopicPage) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Text(page.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                    .padding(.vertical, 16)
                if page.path.isFiltered {
                    Button("Tüm entry'leri göster") { request = Request(path: page.path.unfiltered) }
                        .padding(.bottom, 12)
                }
                if page.entries.isEmpty {
                    Text("Bu sayfada entry yok.").foregroundStyle(.secondary)
                }
                ForEach(page.entries) { entry in
                    Divider()
                    EntryView(entry: entry)
                }
                if page.count > 1 { pager(for: page).padding(.vertical, 24) }
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity)
        }
        .id(page.number)
    }

    private func pager(for page: TopicPage) -> some View {
        HStack {
            Button("Önceki") { turn(to: page.number - 1) }
                .disabled(page.number <= 1)
            Spacer()
            Menu("\(page.number) / \(page.count)") {
                Button("İlk sayfa") { turn(to: 1) }
                Button("Son sayfa") { turn(to: page.count) }
            }
            .monospacedDigit()
            Spacer()
            Button("Sonraki") { turn(to: page.number + 1) }
                .disabled(page.number >= page.count)
        }
        .buttonStyle(.bordered)
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let page, page.count > 1 {
            ToolbarItemGroup(placement: .primaryAction) {
                Button("Önceki sayfa", systemImage: "chevron.up") { turn(to: page.number - 1) }
                    .disabled(page.number <= 1)
                Button("Sonraki sayfa", systemImage: "chevron.down") { turn(to: page.number + 1) }
                    .disabled(page.number >= page.count)
            }
        }
        ToolbarItem(placement: .secondaryAction) {
            ShareLink("Başlığı paylaş", item: (page?.path ?? request.path).url)
        }
    }

    private func turn(to number: Int) {
        request = Request(path: (page?.path ?? request.path).page(number))
    }

    private func load() async {
        // This also runs when the reader comes back to this screen; keep their place then.
        guard shown != request else { return }
        failure = nil
        page = nil
        shown = nil
        do {
            let loaded = try await library.topicPage(at: request.path)
            if !Task.isCancelled {
                page = loaded
                shown = request
            }
        } catch {
            if !Task.isCancelled { failure = error.localizedDescription }
        }
    }
}

private struct EntryView: View {
    let entry: Entry

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(entry.body)
                .lineSpacing(4)
                .textSelection(.enabled)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                if entry.favorites > 0 {
                    Label("\(entry.favorites)", systemImage: "heart")
                        .monospacedDigit()
                        .accessibilityLabel("\(entry.favorites) favori")
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(entry.author).fontWeight(.medium).foregroundStyle(.primary)
                    Text(entry.date)
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 16)
    }
}
