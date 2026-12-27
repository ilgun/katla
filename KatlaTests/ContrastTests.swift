import SwiftUI
import Testing
import UIKit
@testable import Katla

/// Every text colour has at least 4.5 to 1 against what it lies on (WCAG's contrast ratio).
///
/// Only pairs that occur are listed. Not here: what the system draws (bars, menus, alerts, the
/// segmented control, a text field's placeholder), symbols without words, and disabled controls,
/// which the rule leaves out.
@MainActor
struct ContrastTests {
    nonisolated struct Pair: CustomTestStringConvertible, Sendable {
        let text: String
        let background: String
        let occurs: String
        var testDescription: String { "\(text) on \(background): \(occurs)" }
    }

    nonisolated static let pairs: [Pair] = [
        Pair(text: "textPrimary", background: "background", occurs: "topic titles, headings of empty and failed screens"),
        Pair(text: "textPrimary", background: "surface", occurs: "report sheet: the chosen reason and what happened"),
        Pair(text: "textPrimary", background: "control", occurs: "capsule buttons, Engelle, Kaldır, the words searched for"),
        Pair(text: "textPrimary", background: "selection", occurs: "the current topic in the list, search and saved topics"),
        Pair(text: "text", background: "background", occurs: "entries, topic rows, settings, channel names"),
        Pair(text: "text", background: "surface", occurs: "report sheet, the preview in the settings"),
        Pair(text: "text", background: "control", occurs: "page numbers in the page sheet"),
        Pair(text: "text", background: "placeMarker", occurs: "the line that marks the place after a fold"),
        Pair(text: "textSecondary", background: "background", occurs: "counts, dates, section labels, descriptions"),
        Pair(text: "textSecondary", background: "surface", occurs: "the save's progress over a topic"),
        Pair(text: "textSecondary", background: "selection", occurs: "count of the current row, its saved summary"),
        Pair(text: "textReceded", background: "background", occurs: "rows of the list while reading"),
        Pair(text: "link", background: "background", occurs: "links, author names, Sırala, Bitti, text buttons"),
        Pair(text: "link", background: "surface", occurs: "İptal of a save over a topic"),
        Pair(text: "link", background: "control", occurs: "the capsule Tüm entry'leri göster"),
        Pair(text: "onAccent", background: "accentFill", occurs: "Gönder, Tamam, the current page in the page sheet")
    ]

    @Test(arguments: pairs)
    func theTextCanBeRead(_ pair: Pair) throws {
        #expect(try ratio(pair.text, pair.background) >= 4.5)
    }

    /// A link or author's link on the marked line has 3.33 to 1, for the second or so that the line is
    /// marked. Both colours are the design's and its pictures show no such line, so neither is changed.
    @Test func aLinkOnTheMarkedLineIsStillTooFaint() throws {
        let link = try ratio("link", "placeMarker")
        withKnownIssue("Waits for the owner of the design") {
            #expect(link >= 4.5)
        }
    }

    private func ratio(_ text: String, _ background: String) throws -> Double {
        // onAccent is white and not in the catalogue, so it is taken by the name the views use.
        let front = text == "onAccent" ? UIColor(Palette.onAccent) : try #require(UIColor(named: text))
        let values = [try luminance(front), try luminance(#require(UIColor(named: background)))].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }

    private func luminance(_ color: UIColor) throws -> Double {
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        try #require(color.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        try #require(alpha == 1)
        let linear = [red, green, blue].map { value in
            value <= 0.04045 ? Double(value) / 12.92 : pow((Double(value) + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
    }
}
