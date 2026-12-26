import Foundation
import Testing
@testable import Katla

/// Saving a topic: what is kept when it goes well, stops short or is cancelled.
@MainActor
struct SavedTests {
    /// A topic of four pages; from `failsAt` on it answers with `error`.
    private final class Pages: PageSource {
        var failsAt: Int?
        var error = PageError.tooManyRequests
        var asked: [Int] = []

        func page(at path: SitePath) async throws -> SourcePage {
            let number = path.pageNumber ?? 1
            asked.append(number)
            if let failsAt, number >= failsAt { throw error }
            return SourcePage(path: path, html: """
                <h1 id="title" data-title="bir başlık"></h1>
                <div class="pager" data-currentpage="\(number)" data-pagecount="4"></div>
                <ul id="entry-item-list">
                  <li data-id="\(number)0" data-author="yazar \(number)"><div class="content">sayfa \(number)
                  <a class="b" href="/?q=uyku">uyku</a></div></li>
                </ul>
                """)
        }
    }

    private let topic = SitePath(href: "/bir-baslik--1?a=popular")!
    private let address = "/bir-baslik--1"

    private func folder(_ name: String) -> URL {
        let folder = URL.temporaryDirectory.appending(path: "saved-tests-\(name)")
        try? FileManager.default.removeItem(at: folder)
        return folder
    }

    private func save(_ source: Pages, into store: SavedStore) async {
        store.save(topic, from: Library(source: source))
        await store.finished()
    }

    @Test func everyPageIsKeptAndOpensWithoutTheSite() async throws {
        let at = folder("whole")
        let store = SavedStore(folder: at, pause: .zero)
        let source = Pages()
        await save(source, into: store)
        #expect(source.asked == [1, 2, 3, 4])
        #expect(store.progress == nil)
        #expect(store.failure == nil)

        let again = SavedStore(folder: at, pause: .zero)
        let kept = try #require(again.topic(at: address))
        #expect(kept.isComplete)
        #expect(kept.kept == 4)
        let offline = Library(source: Pages())
        offline.saved = again
        let page = try await offline.topicPage(at: SitePath.saved(address).page(3))
        #expect(page.number == 3 && page.count == 4)
        #expect(page.entries.first?.author == "yazar 3")
        #expect(page.entries.first?.body.runs.contains { $0.link != nil } == true, "Links are kept")
        #expect(page.copy?.hasPrefix("çevrimdışı kopya") == true)
    }

    @Test(arguments: [PageError.tooManyRequests, .verificationCancelled, .offline, .unexpectedPage])
    func aSaveStopsAtTheFirstFailureAndKeepsAnIncompleteCopy(_ error: PageError) async throws {
        let store = SavedStore(folder: folder("broken-\(error)"), pause: .zero)
        let source = Pages()
        source.failsAt = 3
        source.error = error
        await save(source, into: store)
        #expect(source.asked == [1, 2, 3], "Not asked again")
        #expect(store.progress == nil)
        #expect(store.failure?.address == address)
        let kept = try #require(store.topic(at: address))
        #expect(kept.kept == 2)
        #expect(!kept.isComplete)
        #expect(kept.summary.hasSuffix("2 / 4 sayfa (eksik)"))
        let offline = Library(source: Pages())
        offline.saved = store
        let page = try await offline.topicPage(at: SitePath.saved(address))
        #expect(page.copy?.hasPrefix("eksik") == true)
        #expect(page.count == 2)
    }

    @Test func aBrokenResaveLeavesTheWholeCopy() async throws {
        let store = SavedStore(folder: folder("resave"), pause: .zero)
        await save(Pages(), into: store)
        let source = Pages()
        source.failsAt = 2
        await save(source, into: store)
        #expect(store.topic(at: address)?.isComplete == true)
        #expect(store.failure != nil)
    }

    @Test func aBrokenResaveLeavesMostOfAPartialCopy() async throws {
        let at = folder("partial-resave")
        let store = SavedStore(folder: at, pause: .zero)
        let first = Pages()
        first.failsAt = 4
        await save(first, into: store)
        let second = Pages()
        second.failsAt = 2
        await save(second, into: store)
        #expect(store.topic(at: address)?.kept == 3)
        #expect(store.page(3, of: address)?.first?.author == "yazar 3")
        #expect(SavedStore(folder: at, pause: .zero).topics.count == 1, "No half-made copy left")

        await save(Pages(), into: store)
        #expect(store.topic(at: address)?.isComplete == true)
        store.remove(address)
        #expect(store.failure == nil)
        #expect(SavedStore(folder: at, pause: .zero).topics.isEmpty)
    }

    @Test func aCancelledSaveStopsAskingAndSaysNothingWentWrong() async throws {
        let store = SavedStore(folder: folder("cancel"), pause: .seconds(30))
        let source = Pages()
        store.save(topic, from: Library(source: source))
        for _ in 0..<200 where store.progress?.done != 1 {
            try await Task.sleep(for: .milliseconds(10))
        }
        store.cancel()
        try await Task.sleep(for: .milliseconds(100))
        #expect(source.asked == [1])
        #expect(store.progress == nil)
        #expect(store.failure == nil)
        #expect(store.topic(at: address)?.isComplete == false)
        store.remove(address)
        #expect(store.topics.isEmpty)
    }

    @Test func aBlockedAuthorStaysHiddenInACopy() async throws {
        let store = SavedStore(folder: folder("blocked"), pause: .zero)
        await save(Pages(), into: store)
        let library = Library(source: Pages())
        library.saved = store
        let suite = try #require(UserDefaults(suiteName: "saved-blocked"))
        suite.removePersistentDomain(forName: "saved-blocked")
        let blocks = BlockList(defaults: suite)
        blocks.block("yazar 1")
        let state = TopicState(path: .saved(address), blocks: blocks)
        await state.load(from: library)
        #expect(state.page?.entries.count == 1)
        #expect(state.entries.isEmpty)
    }

    @Test func aSavedAddressGoesBackToTheSitesForSharing() {
        let saved = SitePath.saved("/ışık+gölge--5").page(2)
        #expect(saved.web == SitePath(href: "/ışık+gölge--5"))
        #expect(saved.pageNumber == 2)
        #expect(!saved.isReadable, "No link can lead here")
    }
}
