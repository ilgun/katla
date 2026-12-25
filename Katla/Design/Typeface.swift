import CoreText
import SwiftUI

/// The text styles in design/tokens.json.
///
/// Atkinson Hyperlegible Next has no ligature features, so "fi" cannot swallow the dot
/// that tells i from ı; there is nothing to switch off. A test keeps it that way.
enum Typeface {
    static let postScriptName = "AtkinsonHyperlegibleNext-Regular"

    /// Registered at launch: a generated Info.plist has no way to list fonts.
    static func register() {
        guard let url = Bundle.main.url(forResource: "AtkinsonHyperlegibleNext", withExtension: "ttf") else {
            assertionFailure("The typeface is missing from the app")
            return
        }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    private static func font(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        .custom(postScriptName, size: size, relativeTo: style)
    }

    static let topicTitle = font(24, .title2).weight(.semibold)
    static let topicTitleOpen = font(25, .title2).weight(.semibold)
    static let entry = font(18, .body)
    static let topicRow = font(17, .body)
    static let count = font(15, .subheadline).monospacedDigit()
    static let meta = font(14, .footnote)
    static let button = font(17, .body).weight(.semibold)
}
