import SwiftUI
import Testing
@testable import Katla

@MainActor
struct AnchorTests {
    private func line(_ entry: String, _ paragraph: Int, _ characters: ClosedRange<Int>, top: CGFloat) -> TextLine {
        TextLine(entry: entry, paragraph: paragraph, characters: characters, top: top)
    }

    private var lines: [TextLine] {
        [line("1", 0, 0...40, top: 20), line("1", 0, 41...80, top: 48), line("1", 1, 0...15, top: 104),
         line("2", 0, 0...30, top: 200)]
    }

    @Test func theFirstLineWhollyVisibleIsKept() {
        let place = Place(first: lines, below: 30)
        #expect(place?.anchor == Anchor(entry: "1", paragraph: 0, character: 41))
        #expect(place?.words == 41...80)
        #expect(place?.top == 48)
    }

    @Test func theFirstAndTheLastLineCanBeKept() {
        #expect(Place(first: lines, below: 0)?.anchor == Anchor(entry: "1", paragraph: 0, character: 0))
        #expect(Place(first: lines, below: 180)?.anchor == Anchor(entry: "2", paragraph: 0, character: 0))
        #expect(Place(first: lines, below: 201) == nil)
    }

    @Test func aLineHoldsItsCharactersOnly() {
        let anchor = Anchor(entry: "1", paragraph: 0, character: 41)
        #expect(lines.filter { $0.holds(anchor) } == [lines[1]])
        #expect(!lines.contains { $0.holds(Anchor(entry: "gone", paragraph: 0, character: 41)) })
        #expect(!lines.contains { $0.holds(Anchor(entry: "1", paragraph: 2, character: 0)) })
    }

    @Test func aPushedPageKeepsItsOwnPlace() {
        let reader = ReaderState()
        let topic = SitePath(href: "/konu--1")!
        reader.selection = topic
        reader.push(SitePath(href: "/konu--2")!)
        let below = reader.state(of: .fromList(topic))
        let above = reader.state(of: reader.detailPath[0])
        below.place = Place(first: lines, below: 0)
        #expect(above.place == nil)
    }

    @Test func anotherPageForgetsThePlace() {
        let state = TopicState(path: SitePath(href: "/konu--1")!)
        state.place = Place(first: lines, below: 0)
        state.retry()
        #expect(state.place != nil)
        state.turn(to: 2)
        #expect(state.place == nil)
    }

    /// Real layouts: the same text at two widths, with Turkish letters, emoji, a link and paragraphs.
    @Test func aPlaceIsFoundAgainAtAnotherWidth() async throws {
        var text = AttributedString(
            "ışığı söndürünce İstanbul'da çiğ köfte yiyen şoför 👨‍👩‍👧 ve ağır ağır yürüyen öğrenci, "
                + "hepsi aynı vapurda buluşup çay içti.\n\n")
        var link = AttributedString("(bkz: uzun bir başlığa giden bağlantı)")
        link.link = URL(string: "https://example.com")
        text += link
        text += AttributedString("\nson satır: üç beş kelime daha, sonra biter.")

        let narrow = try await lines(of: text, width: 180)
        let wide = try await lines(of: text, width: 420)

        #expect(narrow.count > wide.count)
        #expect(Set(narrow.map(\.paragraph)) == [0, 1, 2])
        #expect(Set(wide.map(\.paragraph)) == [0, 1, 2])
        for line in narrow {
            let holders = wide.filter { $0.holds(line.start) }
            #expect(holders.count == 1, "\(line.paragraph) \(line.characters)")
        }
        for paragraph in 0...2 {
            let narrowEnd = narrow.filter { $0.paragraph == paragraph }.map(\.characters.upperBound).max()
            let wideEnd = wide.filter { $0.paragraph == paragraph }.map(\.characters.upperBound).max()
            #expect(narrowEnd == wideEnd)
        }
    }

    private func lines(of text: AttributedString, width: CGFloat) async throws -> [TextLine] {
        var found: [TextLine] = []
        let view = Text(text)
            .font(Typeface.entry)
            .textSelection(.enabled)
            .modifier(LineReporter(entry: "1") { found = $0 })
            .frame(width: width)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 1200))
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        for _ in 0..<50 where found.isEmpty {
            try await Task.sleep(for: .milliseconds(100))
        }
        window.isHidden = true
        return found
    }
}
