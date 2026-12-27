import CoreText
import SwiftUI
import UIKit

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

    private static func font(_ size: CGFloat, _ style: Font.TextStyle, _ family: TypeFamily) -> Font {
        switch family {
        case .atkinson: .custom(postScriptName, size: size, relativeTo: style)
        case .sanFrancisco: .system(size: scaled(size, style))
        case .newYork: .system(size: scaled(size, style), design: .serif)
        }
    }

    private static func font(_ size: CGFloat, _ style: Font.TextStyle) -> Font {
        font(size, style, TextSettings.shared.family)
    }

    /// The system's faces take a size and do not scale it, so it is scaled here, as the bundled
    /// face is scaled for it.
    private static func scaled(_ size: CGFloat, _ style: Font.TextStyle) -> CGFloat {
        let styles: [Font.TextStyle: UIFont.TextStyle] = [
            .title2: .title2, .body: .body, .subheadline: .subheadline, .footnote: .footnote
        ]
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(TextSettings.shared.inEffect))
        return UIFontMetrics(forTextStyle: styles[style] ?? .body).scaledValue(for: size, compatibleWith: traits)
    }

    static var topicTitle: Font { font(24, .title2).weight(.semibold) }
    static var topicTitleOpen: Font { font(25, .title2).weight(.semibold) }
    static var entry: Font { font(18, .body) }
    /// The entries of a phone standing on a table, which is read from further away.
    static var entryTable: Font { font(22, .body) }
    static var topicRow: Font { font(17, .body) }
    static var count: Font { font(15, .subheadline).monospacedDigit() }
    static var meta: Font { font(14, .footnote) }
    static var button: Font { font(17, .body).weight(.semibold) }

    /// A typeface's own name, set in it.
    static func sample(_ family: TypeFamily) -> Font { font(17, .body, family) }
}
