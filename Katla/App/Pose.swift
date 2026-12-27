import SwiftUI

/// What the window says about its shape: whether it is wider than high, and where an active fold
/// crosses it, in the window's coordinates. Nothing here asks what the device is or how it is held.
// Read in layout callbacks, which are not on the main actor.
nonisolated struct WindowShape: Equatable {
    var isLandscape = true
    var fold: CGRect?
    /// Where the window's content ends, above the home indicator.
    var bottom: CGFloat = 0
    var width: CGFloat = 0

    init(isLandscape: Bool = true, fold: CGRect? = nil) {
        self.isLandscape = isLandscape
        self.fold = fold
    }

    init(_ geometry: GeometryProxy) {
        let origin = geometry.frame(in: .global).origin
        isLandscape = geometry.size.width > geometry.size.height
        bottom = origin.y + geometry.size.height
        width = geometry.size.width
        // Only a fold that is in use: flat, the region is there but inactive, and is not returned.
        fold = geometry.reservedRegions(kind: .division).first(where: \.isActive)?.frame.offsetBy(dx: origin.x, dy: origin.y)
    }

    /// Higher than wide and as wide as an open phone. A closed one is as tall, and for a moment
    /// after it opens this may still be its shape.
    var isUpright: Bool { !isLandscape && width > 500 }
    /// Standing on a table: the fold lies across.
    var tableFold: CGRect? { fold.flatMap { $0.width > $0.height ? $0 : nil } }
    /// Held like a book: the fold runs from top to bottom.
    var bookFold: CGRect? { fold.flatMap { $0.height >= $0.width ? $0 : nil } }
}

extension EnvironmentValues {
    /// The fold across the window while it stands on a table.
    @Entry var tableFold: CGRect?
    /// How far the list's column stays from the middle while held like a book.
    @Entry var bookClearance: CGFloat = 0
}

/// Keeps a screen of the one-column layout above the fold of a table: what scrolls stays up
/// there, and `below` is what lies under the fold. Without a table it changes nothing.
struct AboveFold<Below: View>: ViewModifier {
    @Environment(\.tableFold) private var fold
    @State private var height: CGFloat = 0
    @ViewBuilder let below: Below

    func body(content: Content) -> some View {
        // Stacked and not laid over: what scrolls ends at the fold, so nothing of it lies on the
        // fold or under it, to be pressed or read. The content keeps its identity either way.
        VStack(spacing: 0) {
            content
            if let fold {
                ScrollView {
                    below.frame(maxWidth: .infinity)
                }
                    .scrollBounceBehavior(.basedOnSize)
                    // Nothing on the fold itself.
                    .padding(.top, fold.height)
                    .frame(height: height, alignment: .top)
                    .background(Palette.background)
            }
        }
        .onGeometryChange(for: CGFloat.self) { [fold] geometry in
            fold.map { max(geometry.frame(in: .global).maxY - $0.minY, 0) } ?? 0
        } action: { height = $0 }
    }
}

extension View {
    func aboveFold() -> some View {
        modifier(AboveFold { Color.clear })
    }
}
