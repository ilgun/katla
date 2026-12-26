import Foundation
import SwiftUI
import Testing
@testable import Katla

/// Size and typeface: what is kept, and the place through a change of them.
@MainActor
struct SettingsTests {
    private func store(_ name: String) throws -> UserDefaults {
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func theSystemsSizeAndTheBundledFaceUntilTheReaderChooses() throws {
        let settings = TextSettings(defaults: try store("settings-first"))
        #expect(settings.followsSystem)
        #expect(settings.family == .atkinson)
        #expect(settings.size == .large)
    }

    @Test func choicesAreKept() throws {
        let defaults = try store("settings-kept")
        let settings = TextSettings(defaults: defaults)
        settings.followsSystem = false
        settings.size = .accessibility2
        settings.family = .newYork
        let next = TextSettings(defaults: defaults)
        #expect(!next.followsSystem)
        #expect(next.size == .accessibility2)
        #expect(next.family == .newYork)
        #expect(next.style != TextSettings(defaults: try store("settings-other")).style)
    }

    @Test func theBlockedAuthorsAreUnderTheSettings() {
        let reader = ReaderState()
        reader.show(.blocked)
        #expect(reader.panels == [.settings, .blocked])
        reader.show(.settings)
        #expect(reader.panels == [.settings])
    }

    /// The same width, another size: the lines are other lines, and the place is put back.
    @Test func anotherSizeIsPutBackLikeAFold() async throws {
        let state = TopicState(path: SitePath(href: "/ornek-baslik--1")!)
        await state.load(from: Library(source: SampleSource()))
        let entry = try #require(state.page?.entries.first?.id)
        let keeper = PlaceKeeper()
        keeper.watch(state)
        keeper.see(.init(edge: 100, offset: 200, width: 400))
        keeper.move(entry, to: CGRect(x: 0, y: 210, width: 360, height: 300))
        func lines(_ style: String, pitch: CGFloat) -> [TextLine] {
            [0, 1].map {
                TextLine(entry: entry, paragraph: 0, characters: $0 * 40...$0 * 40 + 39,
                         top: CGFloat($0) * pitch, width: 360, style: style)
            }
        }
        keeper.report(lines("small", pitch: 30), of: entry)
        let before = try #require(state.place)
        keeper.report(lines("large", pitch: 60), of: entry)
        try await Task.sleep(for: .milliseconds(400))
        #expect(state.place == before)
        #expect(keeper.marked == before)
    }
}
