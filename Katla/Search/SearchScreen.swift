import SwiftUI

/// One field, and the topics it finds. Open, it takes the list's column and the topic stays
/// beside it.
struct SearchScreen: View {
    @Environment(Library.self) private var library
    @Environment(ReaderState.self) private var reader
    @Environment(\.isOpenLayout) private var isOpen
    @FocusState private var isTyping: Bool
    /// The answer and what it answers.
    @State private var found: (term: String, results: Result<SearchResults, any Error>)?
    @State private var attempt = 0

    private var term: String { SearchResults.term(reader.searchText) }

    private struct Question: Hashable {
        let term: String
        let attempt: Int
    }

    var body: some View {
        VStack(spacing: 0) {
            field
            answer
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Palette.background)
        // Closed, the strip holds the way back; open, the field is where the tabs were.
        .navigationTitle("Ara")
        .toolbar(removing: .title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(isOpen ? .hidden : .automatic, for: .navigationBar)
        .onAppear { isTyping = reader.searchText.isEmpty }
        .task(id: Question(term: term, attempt: attempt)) { await ask() }
    }

    private var field: some View {
        @Bindable var reader = reader
        return HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.textSecondary)
                .accessibilityHidden(true)
            TextField("Başlık veya yazar", text: $reader.searchText)
                .font(Typeface.topicRow)
                .foregroundStyle(Palette.textPrimary)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .focused($isTyping)
            if isOpen || !reader.searchText.isEmpty {
                // Empties the field; with nothing in it, open, it leaves the search.
                Button {
                    if reader.searchText.isEmpty { reader.panels = [] } else { reader.searchText = "" }
                } label: {
                    Label(reader.searchText.isEmpty ? "Aramayı kapat" : "Aramayı temizle", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Palette.textSecondary)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .frame(minHeight: 48)
        .background(Palette.control, in: Capsule())
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var answer: some View {
        if term.count < SearchResults.shortest {
            Color.clear
        } else if let found, found.term == term {
            switch found.results {
            case .success(let results) where results.isEmpty:
                ContentUnavailableView {
                    Text("Sonuç yok")
                        .font(Typeface.button)
                        .foregroundStyle(Palette.textPrimary)
                } description: {
                    Text("Başka bir yazım dene.")
                        .font(Typeface.meta)
                        .foregroundStyle(Palette.textSecondary)
                }
            case .success(let results):
                list(results)
            case .failure(let error):
                FailureView(title: "Arama yapılamadı", message: error.localizedDescription) { attempt += 1 }
            }
        } else {
            VStack {
                Skeleton(groups: [[0.6, 0.45, 0.7, 0.5]], spacing: 32)
                    .padding(20)
                Spacer()
            }
        }
    }

    private func list(_ results: SearchResults) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !results.titles.isEmpty {
                    label("başlıklar")
                    ForEach(results.titles, id: \.self) { title in
                        topic(title)
                    }
                }
                if !results.authors.isEmpty {
                    label("yazarlar")
                    ForEach(results.authors, id: \.self) { name in
                        author(name)
                    }
                }
            }
            .padding(.horizontal, 8)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    private func label(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(Typeface.meta)
            .foregroundStyle(Palette.textSecondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .accessibilityAddTraits(.isHeader)
    }

    /// No count: autocomplete gives none, and none is made up.
    private func topic(_ title: String) -> some View {
        let path = SearchResults.topic(titled: title)
        let isCurrent = path != nil && path == reader.currentTopic
        return Button {
            guard let path else { return }
            isTyping = false
            reader.open(path, titled: title)
        } label: {
            Text(title)
                .font(isCurrent ? Typeface.topicRow.weight(.semibold) : Typeface.topicRow)
                .foregroundStyle(isCurrent ? Palette.textPrimary : Palette.text)
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(isCurrent ? Palette.selection : .clear, in: RoundedRectangle(cornerRadius: 12))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("found:\(title)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }

    private func author(_ name: String) -> some View {
        Button {
            isTyping = false
            reader.open(.author(name), titled: name)
        } label: {
            Text(name)
                .font(Typeface.topicRow)
                .foregroundStyle(Palette.link)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("author:\(name)")
    }

    private func ask() async {
        let term = term
        guard term.count >= SearchResults.shortest, found?.term != term || attempt > 0 else { return }
        do {
            // Not at every letter.
            try await Task.sleep(for: .milliseconds(350))
            let results = try await library.search(term)
            guard !Task.isCancelled else { return }
            found = (term, .success(results))
        } catch {
            if !Task.isCancelled { found = (term, .failure(error)) }
        }
        attempt = 0
    }
}
