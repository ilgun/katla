import SwiftUI

/// Name, a way to block, and recent entries under their titles.
struct AuthorScreen: View {
    let screen: ReaderState.Screen

    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @Environment(\.isOpenLayout) private var isOpen
    @Environment(\.tableFold) private var tableFold

    private var state: AuthorState { reader.author(of: screen) }

    var body: some View {
        let state = state
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                heading(state.name)
                if reader.blocks.contains(state.name) {
                    hidden(state.name)
                } else if let entries = state.entries {
                    ForEach(entries) { item in
                        title(item)
                        EntryView(entry: item.entry, reader: reader, showsAuthor: false, isOnTable: tableFold != nil)
                    }
                } else if let failure = state.failure {
                    FailureView(title: "Yazar sayfası açılamadı", message: failure) { state.retry() }
                        .padding(.top, 40)
                } else {
                    Skeleton(groups: [[0.6, 1, 0.9, 0.5], [0.45, 1, 0.7]], spacing: 16)
                        .padding(.top, 24)
                }
            }
            .frame(maxWidth: 514)
            .padding(.horizontal, isOpen ? 28 : 20)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.background)
        // Scrolling is reading: the page stays open if the phone closes now.
        .onScrollPhaseChange { _, phase in
            if phase == .interacting || phase == .animating { reader.keepOpen() }
        }
        .navigationTitle(state.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        .toolbar {
            ToolbarOverflowMenu {
                Button("Kaydedilenler", systemImage: "bookmark") { reader.show(.saved) }
                Button("Ayarlar", systemImage: "slider.horizontal.3") { reader.show(.settings) }
            }
        }
        .task(id: state.attempt) { await state.load(from: library) }
        .environment(\.openURL, OpenURLAction { url in
            reader.keepOpen()
            guard let path = SitePath(href: url.absoluteString), path.isReadable else { return .systemAction }
            reader.follow(path, from: screen.path)
            return .handled
        })
    }

    private func heading(_ name: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center) {
                Text(name)
                    .font(Typeface.topicTitle)
                    .foregroundStyle(Palette.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.isHeader)
                if !reader.blocks.contains(name) {
                    Button {
                        reader.keepOpen()
                        reader.blockAsked = name
                    } label: {
                        Text("Engelle")
                            .font(Typeface.meta)
                            .foregroundStyle(Palette.textPrimary)
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(Palette.control, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("son entry'leri")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
        }
        .padding(.top, 8)
    }

    private func hidden(_ name: String) -> some View {
        ContentUnavailableView {
            Text("Entry'ler gizli")
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
        } description: {
            Text("\(name) engellendi.")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
        } actions: {
            CapsuleButton("Engeli kaldır") { reader.blocks.unblock(name) }
        }
        .padding(.top, 40)
    }

    @ViewBuilder
    private func title(_ item: AuthorEntry) -> some View {
        let text = Text(item.topic)
            .font(Typeface.button)
            .foregroundStyle(Palette.textPrimary)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        Group {
            if let path = item.path {
                Button {
                    reader.push(path)
                } label: {
                    text.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                text
            }
        }
        .padding(.top, 8)
        .padding(.bottom, -14)
    }
}
