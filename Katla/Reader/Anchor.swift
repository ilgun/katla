import SwiftUI

/// A place in a topic's text that a change of width cannot lose: the first character of a line.
struct Anchor: Equatable {
    let entry: Entry.ID
    /// SwiftUI counts characters from the start of each paragraph.
    let paragraph: Int
    let character: Int
}

/// One line of an entry as it is laid out now.
struct TextLine: Equatable {
    let entry: Entry.ID
    let paragraph: Int
    let characters: ClosedRange<Int>
    /// The top of the line: inside its text as reported, in the window once the keeper has placed it.
    var top: CGFloat
    /// The width the text was laid out in.
    var width: CGFloat = 0
    /// The size and typeface it was laid out in.
    var style = ""

    var start: Anchor { Anchor(entry: entry, paragraph: paragraph, character: characters.lowerBound) }

    func holds(_ anchor: Anchor) -> Bool {
        anchor.entry == entry && anchor.paragraph == paragraph && characters.contains(anchor.character)
    }
}

/// What to put back after the width changes.
struct Place: Equatable {
    let anchor: Anchor
    /// The characters of the line as it was, which are marked afterwards.
    let words: ClosedRange<Int>
    /// The height of the line in the window, and of the top of what could be read, when noted.
    let top: CGFloat
    var edge: CGFloat

    /// The first line that is wholly below `edge`, the top of what can be seen.
    init?(first lines: [TextLine], below edge: CGFloat) {
        let visible = lines.filter { $0.top >= edge - 0.5 }
        guard let line = visible.min(by: { $0.top < $1.top }) else { return nil }
        anchor = line.start
        words = line.characters
        top = line.top
        self.edge = edge
    }
}

extension Text.Layout {
    /// A character's distance from the start of the first paragraph, which is where each begins.
    private var origin: CharacterIndex? {
        flatMap { $0.flatMap(\.characterIndices) }.min()
    }

    /// Each line with its paragraph and characters. Empty lines have none and are left out.
    var numberedLines: [(line: Line, paragraph: Int, characters: ClosedRange<Int>)] {
        guard let origin else { return [] }
        var paragraph = 0
        var last = -1
        return compactMap { line in
            let own = line.flatMap(\.characterIndices).map { origin.distance(to: $0) }
            guard let lower = own.min(), let upper = own.max() else { return nil }
            // The count starts again, so a new paragraph has.
            if lower <= last { paragraph += 1 }
            last = upper
            return (line, paragraph, lower...upper)
        }
    }

    /// The boxes around the marked characters, one for each line they are on.
    func boxes(paragraph: Int, characters: ClosedRange<Int>) -> [CGRect] {
        guard let origin else { return [] }
        return numberedLines.filter { $0.paragraph == paragraph && $0.characters.overlaps(characters) }.map { numbered in
            var box = CGRect.null
            for run in numbered.line {
                for slice in run where slice.characterIndices.contains(where: {
                    characters.contains(origin.distance(to: $0))
                }) {
                    box = box.union(slice.typographicBounds.rect)
                }
            }
            return box
        }
    }
}

/// The lines of one text, numbered again only when its layout is another one. Numbering walks every
/// character, which is too much to do while the text is only moving.
@MainActor
final class LineCache {
    private var shape: [CGRect] = []
    private var style = ""
    private(set) var lines: [TextLine] = []
    /// Goes up with every new numbering.
    private(set) var number = 0

    func measure(entry: Entry.ID, style: String, _ layouts: [Text.LayoutKey.AnchoredLayout], in geometry: GeometryProxy) -> Int {
        guard !layouts.isEmpty else { return number }
        // Where the lines are inside the text says which layout this is, without reading a character.
        var found = [CGRect(x: 0, y: 0, width: geometry.size.width, height: 0)]
        for anchored in layouts {
            let origin = geometry[anchored.origin]
            found += anchored.layout.map { $0.typographicBounds.rect.offsetBy(dx: origin.x, dy: origin.y).integral }
        }
        guard found != shape || style != self.style else { return number }
        shape = found
        self.style = style
        lines = layouts.flatMap { anchored in
            let origin = geometry[anchored.origin]
            return anchored.layout.numberedLines.map { numbered in
                TextLine(
                    entry: entry, paragraph: numbered.paragraph, characters: numbered.characters,
                    top: origin.y + numbered.line.typographicBounds.rect.minY, width: geometry.size.width,
                    style: style)
            }
        }
        #if DEBUG
        Work.numberings[entry, default: 0] += 1
        #endif
        number += 1
        return number
    }
}

#if DEBUG
/// What a scroll must not do, counted for the test that says so.
@MainActor
enum Work {
    static var numberings: [Entry.ID: Int] = [:]
    static var entryBodies: [Entry.ID: Int] = [:]
    static var rowBodies: [String: Int] = [:]
}
#endif

/// Reports the lines of a text when it reflows, with their tops inside it, and apart from them
/// where the text is in the column. Scrolling changes neither.
struct LineReporter: ViewModifier {
    let entry: Entry.ID
    var style = ""
    let report: ([TextLine]) -> Void
    var moved: (CGRect) -> Void = { _ in }

    @State private var cache = LineCache()

    func body(content: Content) -> some View {
        content
            .overlayPreferenceValue(Text.LayoutKey.self) { layouts in
                GeometryReader { geometry in
                    let number = cache.measure(entry: entry, style: style, layouts, in: geometry)
                    Color.clear.onChange(of: number, initial: true) {
                        if number > 0 { report(cache.lines) }
                    }
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(PlaceKeeper.column)) } action: { moved($0) }
    }
}
