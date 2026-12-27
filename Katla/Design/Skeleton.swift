import SwiftUI

/// Grey bars where text is about to appear.
struct Skeleton: View {
    /// The width of each bar, as a share of the space there is, in groups like paragraphs.
    let groups: [[Double]]
    let spacing: CGFloat
    /// Between the groups.
    var gap: CGFloat = 68

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text("Yükleniyor")
                .font(Typeface.meta)
                .foregroundStyle(Palette.textSecondary)
            VStack(alignment: .leading, spacing: gap) {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, lines in
                    VStack(alignment: .leading, spacing: spacing) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, share in
                            // The bar's own space, not the whole column, which is wider than the text.
                            GeometryReader { space in
                                Capsule()
                                    .fill(Palette.control)
                                    .frame(width: space.size.width * share)
                            }
                            .frame(height: 12)
                        }
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }
}

/// The one large button of a screen that has nothing else to do.
struct CapsuleButton: View {
    let title: LocalizedStringKey
    var color = Palette.textPrimary
    let action: () -> Void

    init(_ title: LocalizedStringKey, color: Color = Palette.textPrimary, action: @escaping () -> Void) {
        self.title = title
        self.color = color
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Typeface.button)
                .foregroundStyle(color)
                .padding(.horizontal, 30)
                .frame(minWidth: 150, minHeight: 50)
                .background(Palette.control, in: Capsule())
        }
        .buttonStyle(.plain)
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
            CapsuleButton("Tekrar dene", action: retry)
        }
    }
}
