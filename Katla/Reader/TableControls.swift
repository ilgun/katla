import SwiftUI

/// Under the fold of a table: a screen back, a screen on, and the topics that come next.
struct TableControls: View {
    let canGoBack: Bool
    let canGoOn: Bool
    let step: (_ direction: CGFloat) -> Void

    @Environment(ReaderState.self) private var reader

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 16) {
                button("önceki ekran", "arrow.up", canGoBack) { step(-1) }
                button("sonraki ekran", "arrow.down", canGoOn) { step(1) }
            }
            .padding(.top, 8)
            let next = reader.upcoming(3)
            if !next.isEmpty {
                Text("sıradaki başlıklar")
                    .font(Typeface.meta)
                    .foregroundStyle(Palette.textSecondary)
                    .padding(.top, 14)
                    .padding(.horizontal, 12)
                ForEach(next) { topic in
                    Button {
                        reader.selection = topic.path
                    } label: {
                        HStack {
                            Text(topic.title)
                                .foregroundStyle(Palette.text)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(topic.count)
                                .font(Typeface.count)
                                .foregroundStyle(Palette.textSecondary)
                        }
                        .font(Typeface.topicRow)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("next:\(topic.title)")
                }
            }
        }
        .frame(maxWidth: 560)
        .padding(.horizontal, 20)
    }

    private func button(
        _ title: LocalizedStringKey, _ symbol: String, _ isEnabled: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 10) {
                Image(systemName: symbol)
                    .font(.title2)
                Text(title)
                    .font(Typeface.topicRow)
            }
            .foregroundStyle(Palette.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 100)
            .background(Palette.control, in: RoundedRectangle(cornerRadius: 24))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.4)
    }
}
