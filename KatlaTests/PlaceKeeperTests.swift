import SwiftUI
import Testing
@testable import Katla

/// The order things happen in around a fold, without a phone.
@MainActor
struct PlaceKeeperTests {
    /// A keeper on a loaded page, closed, with two lines of the first entry and the reader at the first.
    private func reading() async throws -> (PlaceKeeper, TopicState, String) {
        let state = TopicState(path: SitePath(href: "/ornek-baslik--1")!)
        await state.load(from: Library(source: SampleSource()))
        let entry = try #require(state.page?.entries.first?.id)
        let keeper = PlaceKeeper()
        keeper.watch(state)
        keeper.see(.init(edge: 100, offset: 200, width: 400))
        keeper.see(offset: 200, width: 400)
        keeper.move(entry, to: CGRect(x: 0, y: 0, width: 360, height: 100))
        keeper.report(lines(entry, width: 360, tops: [110, 160]), of: entry)
        return (keeper, state, entry)
    }

    /// Lines at these heights on screen while the offset is 200.
    private func lines(_ entry: String, width: CGFloat, tops: [CGFloat]) -> [TextLine] {
        tops.enumerated().map { index, top in
            TextLine(entry: entry, paragraph: 0, characters: index * 40...index * 40 + 39, top: top + 100, width: width)
        }
    }

    private func settle() async throws {
        try await Task.sleep(for: .milliseconds(400))
    }

    @Test func aFoldWhileCoastingKeepsThePlaceFromBeforeIt() async throws {
        let (keeper, state, entry) = try await reading()
        keeper.scrolling(.interacting)
        keeper.scrolling(.decelerating)
        keeper.see(offset: 250, width: 400)
        let before = try #require(state.place)
        #expect(before.anchor.character == 40)

        keeper.report(lines(entry, width: 600, tops: [30, 58]), of: entry)
        keeper.see(.init(edge: 100, offset: 50, width: 900))
        keeper.scrolling(.idle)
        #expect(state.place == before)
    }

    @Test(arguments: [0, 120])
    func aFoldWhileCoastingThatShowsFirstAsAnOffsetKeepsThePlace(offset: CGFloat) async throws {
        let (keeper, state, _) = try await reading()
        let before = try #require(state.place)
        keeper.scrolling(.decelerating)
        keeper.see(offset: offset, width: 900)
        #expect(state.place == before)
    }

    @Test func aFoldWhileCoastingThatShowsFirstAsAMovedTextKeepsThePlace() async throws {
        let (keeper, state, entry) = try await reading()
        let before = try #require(state.place)
        keeper.scrolling(.decelerating)
        keeper.move(entry, to: CGRect(x: 0, y: -30, width: 600, height: 100))
        keeper.see(offset: 120, width: 400)
        #expect(state.place == before)
    }

    /// On a table the entries are set larger: other lines at the same width, and the top line may
    /// be in the middle of a paragraph.
    @Test func otherLinesAtTheSameWidthBringBackTheLineWithTheSameWords() async throws {
        let (keeper, state, entry) = try await reading()
        func set(_ style: String, _ tops: [CGFloat], characters length: Int) -> [TextLine] {
            tops.enumerated().map { index, top in
                TextLine(entry: entry, paragraph: 0, characters: index * length...(index + 1) * length - 1,
                         top: top, width: 360, style: style)
            }
        }
        keeper.report(set("phone", [160, 210], characters: 40), of: entry)
        keeper.scrolling(.interacting)
        keeper.see(.init(edge: 250, offset: 200, width: 400))
        keeper.scrolling(.idle)
        let before = try #require(state.place)
        #expect(before.anchor.character == 40)

        keeper.report(set("phone table", [160, 195, 230], characters: 30), of: entry)
        try await settle()
        // The line with character 40 is the second, at 195 in the text and 245 on screen; it goes
        // back to 260, where the old line was.
        #expect(keeper.position.y == 185)
        #expect(state.place == before)
    }

    @Test func twoQuickFoldsKeepTheSamePlace() async throws {
        let (keeper, state, entry) = try await reading()
        let before = try #require(state.place)
        keeper.see(.init(edge: 100, offset: 200, width: 900))
        keeper.report(lines(entry, width: 600, tops: [180, 208]), of: entry)
        keeper.see(.init(edge: 100, offset: 200, width: 400))
        keeper.report(lines(entry, width: 360, tops: [110, 160]), of: entry)
        try await settle()
        #expect(state.place == before)
        #expect(keeper.marked == before)
    }

    @Test func theReadersScrollRightAfterAFoldWins() async throws {
        let (keeper, state, entry) = try await reading()
        let before = try #require(state.place)
        keeper.see(.init(edge: 100, offset: 200, width: 900))
        keeper.report(lines(entry, width: 600, tops: [180, 208]), of: entry)
        keeper.scrolling(.interacting)
        keeper.report(lines(entry, width: 600, tops: [70, 105]), of: entry)
        try await settle()
        #expect(keeper.marked == nil)
        #expect(state.place != before)
        #expect(state.place?.top == 105)
    }

    @Test func aFoldWhileThePageLoadsHasNothingToPutBack() async throws {
        let state = TopicState(path: SitePath(href: "/ornek-baslik--1")!)
        let keeper = PlaceKeeper()
        keeper.watch(state)
        keeper.see(.init(edge: 100, offset: 200, width: 400))
        keeper.see(.init(edge: 100, offset: 200, width: 900))
        try await settle()
        #expect(state.place == nil)
        #expect(keeper.marked == nil)

        await state.load(from: Library(source: SampleSource()))
        let entry = try #require(state.page?.entries.first?.id)
        keeper.move(entry, to: CGRect(x: 0, y: 0, width: 600, height: 100))
        keeper.report(lines(entry, width: 600, tops: [120, 148]), of: entry)
        #expect(state.place?.top == 120)
    }

    @Test func aPageThatCannotScrollFarEnoughStillEndsTheRestoring() async throws {
        let (keeper, state, entry) = try await reading()
        let before = try #require(state.place)
        keeper.see(.init(edge: 100, offset: 200, width: 900))
        // The scroll asked for never happens, as at the end of a page.
        keeper.report(lines(entry, width: 600, tops: [180, 208]), of: entry)
        try await settle()
        #expect(!keeper.isRestoring)
        #expect(keeper.marked == before)
    }

    @Test func aPageTurnCarriesNothingOver() async throws {
        let (keeper, state, entry) = try await reading()
        state.turn(to: 2)
        await state.load(from: Library(source: SampleSource()))
        let next = try #require(state.page?.entries.first?.id)
        keeper.move(next, to: CGRect(x: 0, y: 0, width: 360, height: 100))
        keeper.report(lines(next, width: 360, tops: [110, 140]), of: next)
        #expect(state.place == nil, "\(entry) was on the page before")
    }

    @Test func atTheTopThereIsNoPlace() async throws {
        let (keeper, state, entry) = try await reading()
        keeper.scrolling(.interacting)
        keeper.see(.init(edge: 100, offset: 0, width: 400))
        keeper.scrolling(.idle)
        #expect(state.place == nil)

        keeper.see(.init(edge: 100, offset: 0, width: 900))
        keeper.report(lines(entry, width: 600, tops: [180, 208]), of: entry)
        try await settle()
        #expect(keeper.marked == nil)
    }
}
