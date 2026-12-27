import SwiftUI

/// The saved topics. A left swipe on a row removes it; only here is there such a swipe.
struct SavedScreen: View {
    @Environment(SavedStore.self) private var saved
    @Environment(ReaderState.self) private var reader
    @Environment(\.isOpenLayout) private var isOpen

    var body: some View {
        VStack(spacing: 0) {
            SaveStatus()
                .padding(.horizontal, 20)
            if saved.topics.isEmpty {
                ContentUnavailableView {
                    Text("Kaydedilen başlık yok")
                        .font(Typeface.button)
                        .foregroundStyle(Palette.textPrimary)
                } description: {
                    Text("Bir başlığı açıp menüden kaydet. İnternet olmadan da okursun.")
                        .font(Typeface.meta)
                        .foregroundStyle(Palette.textSecondary)
                }
                .frame(maxHeight: .infinity)
            } else {
                List(saved.topics) { topic in
                    row(topic)
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(Palette.background)
        .navigationTitle("kaydedilenler")
        .toolbarTitleDisplayMode(isOpen ? .inline : .inlineLarge)
    }

    private func row(_ topic: SavedTopic) -> some View {
        let path = SitePath.saved(topic.address)
        let isCurrent = reader.currentTopic?.savedAddress == topic.address
        return Button {
            reader.open(path, titled: topic.title)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(topic.title)
                    .font(isCurrent ? Typeface.topicRow.weight(.semibold) : Typeface.topicRow)
                    .foregroundStyle(isCurrent ? Palette.textPrimary : Palette.text)
                    .multilineTextAlignment(.leading)
                Text(topic.summary)
                    .font(Typeface.meta)
                    .foregroundStyle(Palette.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("saved:\(topic.title)")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .swipeActions(edge: .trailing) {
            Button("Sil", systemImage: "trash", role: .destructive) { saved.remove(topic.address) }
        }
        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
        .listRowSeparator(.hidden)
        .listRowBackground(
            RoundedRectangle(cornerRadius: 12)
                .fill(isCurrent ? Palette.selection : Palette.background)
                .padding(.horizontal, 8)
        )
    }
}

/// How far the save has got, with a way to stop it; or why the last one stopped. Nothing otherwise.
struct SaveStatus: View {
    @Environment(SavedStore.self) private var saved
    /// Only the save of this address, or of any.
    var address: String?

    var body: some View {
        if let progress = saved.progress, address == nil || progress.address == address {
            HStack(spacing: 12) {
                ProgressView()
                Text(progress.total > 0 ? "Kaydediliyor: \(progress.done) / \(progress.total) sayfa" : "Kaydediliyor")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button { saved.cancel() } label: {
                    Text("İptal")
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(Palette.link)
                .padding(.horizontal, -8)
            }
            .font(Typeface.meta)
            .foregroundStyle(Palette.textSecondary)
        } else if let failure = saved.failure, address == nil || failure.address == address {
            Text(failure.message)
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        }
    }
}
