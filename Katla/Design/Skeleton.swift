import SwiftUI

/// Grey bars where text is about to appear.
struct Skeleton: View {
    /// The width of each bar, as a share of the space there is.
    let lines: [Double]
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text("Yükleniyor")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
            ForEach(Array(lines.enumerated()), id: \.offset) { _, share in
                // The bar's own space, not the whole column, which is wider than the text.
                GeometryReader { space in
                    Capsule()
                        .fill(Palette.control)
                        .frame(width: space.size.width * share)
                }
                .frame(height: 12)
                .accessibilityHidden(true)
            }
        }
    }
}

/// A heading, what went wrong, and another try.
struct FailureView: View {
    let title: LocalizedStringKey
    let message: String
    let retry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Text(title)
                .font(Typeface.button)
                .foregroundStyle(Palette.textPrimary)
        } description: {
            Text(message)
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
        } actions: {
            Button("Tekrar dene", action: retry)
                .font(Typeface.button)
                .buttonStyle(.bordered)
        }
    }
}
