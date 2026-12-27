import SwiftUI

/// What the window says about its shape: whether it is wider than high. Nothing here asks what
/// the device is or how it is held.
// Read in layout callbacks, which are not on the main actor.
nonisolated struct WindowShape: Equatable {
    var isLandscape = true
    var width: CGFloat = 0

    init() {}

    init(_ geometry: GeometryProxy) {
        isLandscape = geometry.size.width > geometry.size.height
        width = geometry.size.width
    }

    /// Higher than wide and as wide as an open phone. A closed one is as tall, and for a moment
    /// after it opens this may still be its shape.
    var isUpright: Bool { !isLandscape && width > 500 }
}
