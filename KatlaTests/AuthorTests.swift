import Testing
@testable import Katla

@MainActor
struct AuthorTests {
    private let html = """
        <h1 id="title" data-title="bir başlık" data-slug="bir-baslik" data-id="5"></h1>
        <ul id="entry-item-list">
          <li data-id="1" data-author="Uzun Lafin" data-favorite-count="3">
            <div class="content">merhaba</div>
            <footer><a class="entry-date permalink" href="/entry/1">25.12.2026 10:00</a></footer>
          </li>
        </ul>
        <h1 id="title" data-title="ikinci başlık"></h1>
        <ul id="entry-item-list"><li data-id="2" data-author="Uzun Lafin"><div class="content">iki</div></li></ul>
        """

    @Test func entriesComeWithTheirOwnTitles() throws {
        let entries = try AuthorPage.entries(in: html)
        #expect(entries.map(\.topic) == ["bir başlık", "ikinci başlık"])
        #expect(entries.map(\.path?.value) == ["/bir-baslik--5", nil])
        #expect(entries.map(\.entry.id) == ["1", "2"])
    }

    @Test(arguments: [
        "", "<p>bir sayfa</p>",
        "<ul id=\"entry-item-list\"></ul>",
        // Entries without a title above them are not the page this expects.
        "<ul id=\"entry-item-list\"><li data-id=\"1\"><div class=\"content\">x</div></li></ul>"
    ])
    func anythingElseIsAFailureAndNotAnEmptyPage(_ body: String) {
        #expect(throws: PageError.unexpectedPage) { try AuthorPage.entries(in: body) }
    }

    @Test func aNameGoesIntoTheAddressAndComesOutAgain() {
        for name in ["ssg", "uzun lafin kisasi", "ışık+gölge", "a/b?c"] {
            #expect(SitePath.author(name).authorName == name)
        }
        #expect(SitePath(href: "/konu--1")?.authorName == nil)
        #expect(AuthorPage.address(of: "a b+c").value == "/son-entryleri?nick=a%20b%2Bc&p=1")
    }

    @Test func anAuthorIsPushedOverTheTopicAndKeepsTheirPage() async {
        let reader = ReaderState()
        reader.selection = SitePath(href: "/konu--1")!
        reader.showAuthor("ornek yazar")
        let screen = reader.detailPath[0]
        #expect(screen.path.authorName == "ornek yazar")
        let state = reader.author(of: screen)
        await state.load(from: Library(source: SampleSource()))
        #expect(state.entries?.count == 3)
        #expect(reader.author(of: screen) === state)
    }
}
