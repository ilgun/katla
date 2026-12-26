import CoreText
import Testing
import UIKit
@testable import Katla

@MainActor
struct DesignTests {
    @Test func theTypefaceIsBundled() throws {
        let font = try #require(UIFont(name: Typeface.postScriptName, size: 17))
        #expect(font.familyName == "Atkinson Hyperlegible Next")
    }

    @Test func theTypefaceKeepsFAndIApart() throws {
        let font = try #require(UIFont(name: Typeface.postScriptName, size: 17))
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "fi", attributes: [.font: font]))
        #expect(CTLineGetGlyphCount(line) == 2)
    }

    @Test(arguments: [
        "flame", "clock", "star", "chevron.down", "chevron.up", "doc.text", "chevron.left.to.line",
        "chevron.left", "chevron.right", "chevron.right.to.line", "heart", "square.and.arrow.up",
        "safari", "xmark"
    ])
    func theSymbolExists(_ name: String) {
        #expect(UIImage(systemName: name) != nil)
    }

    @Test(arguments: [
        "background", "surface", "control", "selection", "separator", "entryLine", "textPrimary",
        "text", "textSecondary", "textReceded", "link", "accentFill", "placeMarker", "destructive"
    ])
    func theColourExists(_ name: String) {
        #expect(UIColor(named: name) != nil)
    }
}
