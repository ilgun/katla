import Foundation
import SwiftUI
import Testing
@testable import Katla

@MainActor
struct PoseUnitTests {
    /// A top bar in one pose and none in another: the line stays as far under what covers the top.
    @Test func aPlaceIsKeptBelowTheTopOfWhatCanBeRead() {
        let line = TextLine(entry: "1", paragraph: 0, characters: 0...9, top: 46)
        let place = Place(first: [line], below: 24)
        #expect(place?.top == 46)
        #expect(place?.edge == 24)
    }
}
