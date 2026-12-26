import Foundation
import SwiftUI
import Testing
@testable import Katla

/// Blocking: whose entries go, what is stored, what the reader is told and where they are left.
@MainActor
struct BlockingTests {
    private func store(_ name: String) throws -> UserDefaults {
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test(arguments: [
        ("IŞIK", "ışık"), ("İrem", "irem"), ("  uzun   lafin ", "uzun lafin"), ("I\u{307}nce", "ince")
    ])
    func twoSpellingsOfOneName(_ written: String, _ same: String) {
        #expect(BlockList.key(written) == BlockList.key(same))
    }

    @Test(arguments: [("ışık", "işik"), ("Irmak", "irmak"), ("ilk", "ılk"), ("uzun lafin", "uzunlafin")])
    func twoDifferentAuthors(_ one: String, _ other: String) {
        #expect(BlockList.key(one) != BlockList.key(other))
    }

    @Test func aBlockIsStoredAndCanBeUndone() throws {
        let defaults = try store("blocking-store")
        let list = BlockList(defaults: defaults)
        list.block("Uzun Lafin Kisasi")
        list.block("uzun  lafin kisasi ")
        #expect(list.names == ["Uzun Lafin Kisasi"])
        #expect(list.contains("uzun lafin kisasi"))
        #expect(!list.contains("uzun lafin"))
        #expect(BlockList(defaults: defaults).contains("uzun lafin kisasi"), "Kept for the next launch")
        list.unblock("UZUN lafin kisasi")
        #expect(list.names.isEmpty)
        #expect(!BlockList(defaults: defaults).contains("uzun lafin kisasi"))
        list.block("   ")
        #expect(list.names.isEmpty)
    }

    private func loaded(_ suite: String) async throws -> (ReaderState, TopicState) {
        let reader = ReaderState(blocks: BlockList(defaults: try store(suite)))
        let state = reader.state(of: .fromList(SitePath(href: "/ornek-baslik--1")!))
        await state.load(from: Library(source: SampleSource()))
        return (reader, state)
    }

    @Test func aBlockedAuthorsEntriesGoEverywhereAtOnce() async throws {
        let (reader, state) = try await loaded("blocking-entries")
        let all = try #require(state.page?.entries)
        let first = try #require(all.first)
        reader.blocks.block(first.author.uppercased(with: Locale(identifier: "tr_TR")))
        #expect(!state.entries.contains { $0.author == first.author })
        #expect(state.entries.count == all.count - all.filter { $0.author == first.author }.count)
        for entry in all { reader.blocks.block(entry.author) }
        #expect(state.entries.isEmpty, "All hidden")
        #expect(state.page?.entries.count == all.count, "The page itself is as it arrived")
        #expect(state.page?.count == 13, "Paging is as before")
    }

    private func line(_ entry: Entry.ID) -> [TextLine] {
        [TextLine(entry: entry, paragraph: 0, characters: 0...39, top: 0, width: 360)]
    }

    @Test func theNextEntryTakesTheLineOfTheOneThatGoes() async throws {
        let (reader, state) = try await loaded("blocking-place")
        let entries = try #require(state.page?.entries)
        try #require(entries.count >= 2 && entries[0].author != entries[1].author)
        let keeper = PlaceKeeper()
        keeper.watch(state)
        keeper.see(.init(edge: 100, offset: 200, width: 400))
        for (index, entry) in entries.prefix(2).enumerated() {
            keeper.move(entry.id, to: CGRect(x: 0, y: 210 + CGFloat(index) * 300, width: 360, height: 280))
            keeper.report(line(entry.id), of: entry.id)
        }
        let before = try #require(state.place)
        #expect(before.anchor.entry == entries[0].id)

        reader.blocks.block(entries[0].author)
        keeper.entriesChanged()
        #expect(state.place?.anchor.entry == entries[1].id)
        #expect(state.place?.top == before.top)
        #expect(keeper.marked == nil)

        // And back again: the line being read is the one that stays.
        reader.blocks.unblock(entries[0].author)
        keeper.entriesChanged()
        #expect(state.place?.anchor.entry == entries[1].id)
        #expect(state.place?.top == before.top)
    }

    @Test func withNothingAfterItTheEntryBeforeTakesTheLine() async throws {
        let (reader, state) = try await loaded("blocking-last")
        let entries = try #require(state.page?.entries)
        let keeper = PlaceKeeper()
        keeper.watch(state)
        keeper.see(.init(edge: 100, offset: 500, width: 400))
        let last = entries[entries.count - 1], before = entries[entries.count - 2]
        keeper.move(before.id, to: CGRect(x: 0, y: 200, width: 360, height: 280))
        keeper.report(line(before.id), of: before.id)
        keeper.move(last.id, to: CGRect(x: 0, y: 510, width: 360, height: 280))
        keeper.report(line(last.id), of: last.id)
        state.place = Place(first: [TextLine(entry: last.id, paragraph: 0, characters: 0...39, top: 110)], below: 0)

        reader.blocks.block(last.author)
        keeper.entriesChanged()
        #expect(state.place?.anchor.entry == before.id)
        #expect(state.place?.top == 110)

        // Everything hidden: the place waits.
        for entry in entries { reader.blocks.block(entry.author) }
        keeper.entriesChanged()
        #expect(state.place?.anchor.entry == before.id)
    }

    @Test func aReportIsNeverSaidToHaveBeenSent() async {
        for reason in ReportReason.allCases {
            let outcome = await UndecidedReportSender().send(Report(entry: "1", author: "a", reason: reason))
            #expect(outcome == .notSent)
        }
    }
}
