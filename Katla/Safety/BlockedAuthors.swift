import SwiftUI

/// Who is blocked, and the way back. It belongs in Ayarlar; until there is one it is a sheet of its
/// own, and this view can be pushed from there as it is.
struct BlockedAuthors: View {
    @Environment(ReaderState.self) private var reader

    var body: some View {
        Group {
            if reader.blocks.names.isEmpty {
                ContentUnavailableView {
                    Text("Engellediğin yazar yok")
                        .font(Typeface.button)
                        .foregroundStyle(Palette.textPrimary)
                }
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(reader.blocks.names, id: \.self) { name in
                            row(name)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.background)
        .navigationTitle("Engellenen yazarlar")
        .toolbarTitleDisplayMode(.inlineLarge)
    }

    private func row(_ name: String) -> some View {
        HStack(spacing: 14) {
            Text(name)
                .font(Typeface.topicRow)
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                reader.blocks.unblock(name)
            } label: {
                Text("Kaldır")
                    .font(Typeface.meta)
                    .foregroundStyle(Palette.textPrimary)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(Palette.control, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(name) engelini kaldır")
        }
    }
}
