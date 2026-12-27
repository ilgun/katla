import Foundation
import SwiftUI
import Testing
@testable import Katla

@MainActor
struct PoseUnitTests {
    @Test func theFoldsDirectionSaysWhetherItIsABookOrATable() {
        let across = CGRect(x: 0, y: 455, width: 669, height: 40)
        let down = CGRect(x: 455, y: 0, width: 40, height: 669)
        #expect(WindowShape(isLandscape: false, fold: across).tableFold == across)
        #expect(WindowShape(isLandscape: false, fold: across).bookFold == nil)
        #expect(WindowShape(isLandscape: true, fold: down).bookFold == down)
        #expect(WindowShape(isLandscape: true, fold: down).tableFold == nil)
        #expect(WindowShape(isLandscape: true).tableFold == nil)
    }

    @Test func aScreenOnKeepsOneLineAndStopsAtTheEnds() {
        #expect(PlaceKeeper.offset(after: 0, 1, visible: 400, line: 28, end: 1000) == 372)
        #expect(PlaceKeeper.offset(after: 372, -1, visible: 400, line: 28, end: 1000) == 0)
        #expect(PlaceKeeper.offset(after: 900, 1, visible: 400, line: 28, end: 1000) == 1000)
        #expect(PlaceKeeper.offset(after: 100, -1, visible: 400, line: 28, end: 1000) == 0)
        #expect(PlaceKeeper.offset(after: 0, 1, visible: 400, line: 28, end: 0) == 0)
    }

    @Test func theNextTopicsAreThoseAfterThisOne() {
        let topics = (1...5).map { TopicSummary(title: "konu \($0)", count: "", path: SitePath(href: "/konu--\($0)")!) }
        let reader = ReaderState()
        reader.setTopics(topics, in: .feed(.popular))
        #expect(reader.upcoming(3).isEmpty)
        reader.selection = topics[1].path
        #expect(reader.upcoming(3).map(\.title) == ["konu 3", "konu 4", "konu 5"])
        reader.selection = topics[4].path
        #expect(reader.upcoming(3).isEmpty)
    }

    /// A top bar in one pose and none in another: the line stays as far under what covers the top.
    @Test func aPlaceIsKeptBelowTheTopOfWhatCanBeRead() {
        let line = TextLine(entry: "1", paragraph: 0, characters: 0...9, top: 46)
        let place = Place(first: [line], below: 24)
        #expect(place?.top == 46)
        #expect(place?.edge == 24)
    }
}
