import Testing
@testable import Katla

@MainActor
struct SearchTests {
    @Test(arguments: [
        ("IŞIK", "ışık"), ("İSTANBUL", "istanbul"), ("  Kitap   Kurdu ", "kitap kurdu"), ("Iğdır", "ığdır")
    ])
    func theWordsAreLoweredTheTurkishWay(_ typed: String, _ asked: String) {
        #expect(SearchResults.term(typed) == asked)
    }

    @Test func theAddressKeepsSpacesAndPlusSigns() {
        #expect(SearchResults.address(of: "a+b c").value == "/autocomplete/query?q=a%2Bb%20c")
        #expect(SearchResults.topic(titled: "c++ dersi")?.value == "/?q=c%2B%2B%20dersi")
        #expect(SearchResults.topic(titled: "kitap")?.isReadable == true)
    }

    @Test func theAnswerIsRead() throws {
        let results = try SearchResults.parse(#"{"Titles":["ışık"],"Nicks":["kitap kurdu"],"Query":"ış"}"#)
        #expect(results == SearchResults(titles: ["ışık"], authors: ["kitap kurdu"]))
    }

    @Test(arguments: ["<html>bir sayfa</html>", "{}", #"{"Titles":[]}"#, "", "[1]"])
    func anythingElseIsAFailureAndNotAnEmptyResult(_ body: String) {
        #expect(throws: PageError.unexpectedPage) { try SearchResults.parse(body) }
    }

    @Test func theSampleSourceAnswers() async throws {
        let results = try await Library(source: SampleSource()).search("kitap")
        #expect(results.titles.contains("katlanan telefonla kitap okumak"))
        #expect(try await Library(source: SampleSource()).search("kitapp").isEmpty)
    }

    @Test func aTopicOpenedFromTheSearchLiesOverIt() {
        let reader = ReaderState()
        reader.show(.search)
        #expect(!reader.panelsCoverTopic, "Opened on the list")
        let path = SearchResults.topic(titled: "kitap")!
        reader.open(path, titled: "kitap")
        #expect(reader.selection == path)
        #expect(reader.currentTitle == "kitap")
        #expect(reader.panels == [.search])
        #expect(!reader.panelsCoverTopic)
        reader.show(.settings)
        #expect(reader.panelsCoverTopic, "Opened over the topic")
    }
}
