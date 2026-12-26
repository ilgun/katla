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
    /// The top of the line, in the window.
    let top: CGFloat
    /// The width the text was laid out in.
    var width: CGFloat = 0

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
    /// The height of the line in the window.
    let top: CGFloat

    /// The first line that is wholly below `edge`, the top of what can be seen.
    init?(first lines: [TextLine], below edge: CGFloat) {
        let visible = lines.filter { $0.top >= edge - 0.5 }
        guard let line = visible.min(by: { $0.top < $1.top }) else { return nil }
        anchor = line.start
        words = line.characters
        top = line.top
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

/// Reports the lines of a text whenever they move or reflow.
struct LineReporter: ViewModifier {
    let entry: Entry.ID
    let report: ([TextLine]) -> Void

    func body(content: Content) -> some View {
        content.overlayPreferenceValue(Text.LayoutKey.self) { layouts in
            GeometryReader { geometry in
                Color.clear.onChange(of: lines(of: layouts, in: geometry), initial: true) { _, lines in
                    report(lines)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func lines(of layouts: [Text.LayoutKey.AnchoredLayout], in geometry: GeometryProxy) -> [TextLine] {
        let top = geometry.frame(in: .global).minY
        return layouts.flatMap { anchored in
            let origin = geometry[anchored.origin]
            return anchored.layout.numberedLines.map { numbered in
                TextLine(
                    entry: entry, paragraph: numbered.paragraph, characters: numbered.characters,
                    top: top + origin.y + numbered.line.typographicBounds.rect.minY, width: geometry.size.width)
            }
        }
    }
}
