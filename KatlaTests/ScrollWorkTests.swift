import SwiftUI
import Testing
@testable import Katla

/// What a scroll costs, by count: time says nothing on a busy Mac.
@MainActor
struct ScrollWorkTests {
    /// Ten entries of about 5,000 characters each, with identifiers no other test uses.
    private final class LongPage: PageSource {
        static let entries = (90001...90010).map(String.init)

        func page(at path: SitePath) async throws -> SourcePage {
            let paragraph = String(repeating: "uzun bir entry'nin upuzun bir cümlesi daha, şöyle böyle. ", count: 11)
            let body = Array(repeating: paragraph, count: 8).joined(separator: "<br><br>")
            let items = Self.entries.map { id in
                """
                <li data-id="\(id)" data-author="ornek yazar" data-favorite-count="1">
                  <div class="content">\(body)</div>
                  <footer><a class="entry-date permalink" href="/entry/\(id)">25.12.2026 10:00</a></footer>
                </li>
                """
            }
            let html = """
                <h1 id="title" data-title="upuzun bir başlık" data-id="9" data-slug="upuzun"></h1>
                <div class="pager" data-currentpage="1" data-pagecount="1"></div>
                <ul id="entry-item-list">\(items.joined())</ul>
                """
            return SourcePage(path: path, html: html)
        }
    }

    private func counts(_ all: [Entry.ID: Int]) -> [Int] {
        LongPage.entries.map { all[$0, default: 0] }
    }

    @Test func aScrollNumbersNoLineAndDrawsNoEntryAgain() async throws {
        let path = SitePath(href: "/upuzun--9")!
        let screen = ReaderState.Screen.fromList(path)
        let reader = ReaderState()
        reader.selection = path
        let view = TopicScreen(screen: screen)
            .environment(Library(source: LongPage()))
            .environment(reader)
        // In a scene, or the scroll view is never put into the window.
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 420, height: 800)
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        defer { window.isHidden = true }

        // Until the page is in and the layout has been quiet for a second.
        var seen: [Int] = []
        var quiet = 0
        for _ in 0..<600 where quiet < 10 {
            try await Task.sleep(for: .milliseconds(100))
            let now = counts(Work.numberings) + counts(Work.entryBodies)
            quiet = now == seen && counts(Work.numberings).allSatisfy { $0 > 0 } ? quiet + 1 : 0
            seen = now
        }
        try #require(quiet >= 10, "The page did not settle: \(seen)")
        let numberings = counts(Work.numberings)
        let bodies = counts(Work.entryBodies)

        let scroll = try #require(tallest(in: window))
        let start = scroll.contentOffset.y
        try #require(scroll.contentSize.height > 100 * 40 + scroll.bounds.height)
        for step in 1...100 {
            scroll.contentOffset.y = start + CGFloat(step) * 40
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(500))

        #expect(scroll.contentOffset.y == start + 4000)
        // The keeper was told: it notes the first place it can.
        #expect(reader.state(of: screen).place != nil)
        #expect(counts(Work.numberings) == numberings)
        #expect(counts(Work.entryBodies) == bodies)
    }

    private func tallest(in view: UIView) -> UIScrollView? {
        let below = view.subviews.compactMap { tallest(in: $0) }
        return (below + [view as? UIScrollView].compactMap { $0 })
            .max { $0.contentSize.height < $1.contentSize.height }
    }
}
