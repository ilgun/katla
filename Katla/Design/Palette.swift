import SwiftUI

/// The colours of design/tokens.json by role, from the asset catalogue.
/// Spelled out because `Color(.link)` could also mean UIKit's blue.
enum Palette {
    static let background = Color(ColorResource.background)
    static let surface = Color(ColorResource.surface)
    static let control = Color(ColorResource.control)
    static let selection = Color(ColorResource.selection)
    static let separator = Color(ColorResource.separator)
    static let entryLine = Color(ColorResource.entryLine)
    static let placeMarker = Color(ColorResource.placeMarker)
    static let textPrimary = Color(ColorResource.textPrimary)
    static let text = Color(ColorResource.text)
    static let textSecondary = Color(ColorResource.textSecondary)
    static let textReceded = Color(ColorResource.textReceded)
    static let accentFill = Color(ColorResource.accentFill)
    static let link = Color(ColorResource.link)
    /// On accentFill. textPrimary there has only 3.43 to 1; the design's images have white.
    static let onAccent = Color.white
}
