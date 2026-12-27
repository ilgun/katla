import Foundation
import Testing
@testable import Katla

/// Pinned channels: their order, and what is kept of them.
@MainActor
struct PinTests {
    private func store(_ name: String) throws -> UserDefaults {
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func channel(_ name: String, _ address: String? = nil, _ description: String = "") throws -> Channel {
        let path = try #require(SitePath(href: "/basliklar/kanal/" + (address ?? name)))
        return Channel(name: "#" + name, description: description, path: path)
    }

    private func names(_ list: PinList) -> [String] {
        list.channels.map(\.name)
    }

    @Test func aPinIsStoredAndCanBeUndone() throws {
        let defaults = try store("pins-store")
        let list = PinList(defaults: defaults)
        let food = try channel("yeme-içme", "yeme%20icme", "çay saati")
        let sport = try channel("spor")
        list.pin(food)
        list.pin(sport)
        list.pin(food)
        list.pin(try channel("başka ad", "spor"))
        #expect(names(list) == ["#yeme-içme", "#spor"], "At the end, and no channel twice")
        #expect(PinList(defaults: defaults).channels == [food, sport], "Kept for the next launch, whole")
        #expect(list.contains(food))
        list.unpin(food)
        #expect(!list.contains(food))
        #expect(PinList(defaults: defaults).channels == [sport])
    }

    @Test func pinsMoveToTheFirstAndLastPlace() throws {
        let defaults = try store("pins-move")
        let list = PinList(defaults: defaults)
        let channels = try ["a", "b", "c", "d", "e"].map { try channel($0) }
        channels.forEach(list.pin)

        list.move(fromOffsets: [4], toOffset: 0)
        #expect(names(list) == ["#e", "#a", "#b", "#c", "#d"])
        list.move(fromOffsets: [0], toOffset: 5)
        #expect(names(list) == ["#a", "#b", "#c", "#d", "#e"])
        #expect(PinList(defaults: defaults).channels == channels)

        list.moveUp(channels[2])
        list.moveUp(channels[2])
        #expect(names(list) == ["#c", "#a", "#b", "#d", "#e"])
        list.moveUp(channels[2])
        #expect(names(list) == ["#c", "#a", "#b", "#d", "#e"], "The first one stays")
        #expect(names(PinList(defaults: defaults)) == names(list))

        for _ in 1...4 { list.moveDown(channels[2]) }
        #expect(names(list) == ["#a", "#b", "#d", "#e", "#c"])
        list.moveDown(channels[2])
        #expect(names(list) == ["#a", "#b", "#d", "#e", "#c"], "The last one stays")
        #expect(names(PinList(defaults: defaults)) == names(list))

        let unpinned = try channel("yok")
        list.moveUp(unpinned)
        list.moveDown(unpinned)
        #expect(list.channels.count == 5)
    }

    @Test func aRenamedChannelKeepsItsPlace() throws {
        let defaults = try store("pins-rename")
        let list = PinList(defaults: defaults)
        let first = try channel("a"), second = try channel("b"), gone = try channel("gitti")
        [first, second, gone].forEach(list.pin)
        let renamed = try channel("yeni", "b", "yeni açıklama")
        list.update(from: [try channel("z"), renamed, first])
        #expect(list.channels == [first, renamed, gone])
        #expect(PinList(defaults: defaults).channels == [first, renamed, gone])
        list.update(from: [])
        #expect(list.channels == [first, renamed, gone])
    }

    @Test func aPinHoldsForBothFormsOfItsAddress() throws {
        let defaults = try store("pins-forms")
        let list = PinList(defaults: defaults)
        let sport = try channel("spor"), science = try channel("bilim")
        list.pin(sport)
        list.pin(science)
        let other = Channel(name: "#spor", description: "", path: try #require(SitePath(href: "/basliklar/m/kanal/spor")))

        let again = PinList(defaults: defaults)
        #expect(again.contains(other))
        again.pin(other)
        #expect(again.channels == [sport, science])
        again.moveDown(other)
        #expect(names(again) == ["#bilim", "#spor"])
        again.moveUp(other)
        #expect(names(again) == ["#spor", "#bilim"])

        again.update(from: [other])
        #expect(again.channels == [other, science], "The address listed now, in the same place")
        let restarted = PinList(defaults: defaults)
        #expect(restarted.channels == [other, science])
        #expect(restarted.contains(sport))
        restarted.unpin(sport)
        #expect(PinList(defaults: defaults).channels == [science])
    }

    @Test func bothFormsStoredAreOnePin() throws {
        let defaults = try store("pins-forms-stored")
        defaults.set([
            ["name": "#spor", "address": "/basliklar/m/kanal/spor"],
            ["name": "#spor", "address": "/basliklar/kanal/spor"]
        ], forKey: "pinnedChannels")
        #expect(PinList(defaults: defaults).channels.map(\.path.value) == ["/basliklar/m/kanal/spor"])
    }

    @Test func oneUnreadablePinDoesNotTakeTheOthers() throws {
        let defaults = try store("pins-damaged")
        let good = ["name": "#spor", "address": "/basliklar/kanal/spor", "description": "maçlar"]
        let damaged: [Any] = [
            "yazı", 7, Data([1, 2]), [String: String](),
            ["name": "#adressiz"],
            ["address": "/basliklar/kanal/adsiz"],
            ["name": "", "address": "/basliklar/kanal/bos"],
            ["name": "#sayı", "address": 3],
            ["name": "#dışarı", "address": "https://example.com/basliklar/kanal/x"],
            ["name": "#kök", "address": ""],
            good,
            ["name": "#spor yine", "address": "/basliklar/kanal/spor"],
            // What a later version might write: more keys, of any kind, and no description.
            ["name": "#bilim", "address": "/basliklar/kanal/bilim", "since": 2027, "muted": true] as [String: Any]
        ]
        defaults.set(damaged, forKey: "pinnedChannels")
        let list = PinList(defaults: defaults)
        #expect(names(list) == ["#spor", "#bilim"])
        #expect(list.channels.map(\.description) == ["maçlar", ""])
    }

    @Test func somethingElseInTheirPlaceIsNoPins() throws {
        let defaults = try store("pins-wrong-kind")
        defaults.set("bozuk", forKey: "pinnedChannels")
        let list = PinList(defaults: defaults)
        #expect(list.channels.isEmpty)
        list.pin(try channel("spor"))
        #expect(names(PinList(defaults: defaults)) == ["#spor"])
    }

    @Test func theSampleHasFiveToStartWith() throws {
        let list = PinList(defaults: try store("pins-sample"))
        SampleSource.pinned.forEach(list.pin)
        #expect(names(list) == ["#spor", "#teknoloji", "#bilim", "#edebiyat", "#yemek-içmek"])
    }

    /// The names of the keys are what later versions have to go on reading.
    @Test func theStoredFormDoesNotChange() throws {
        let defaults = try store("pins-form")
        PinList(defaults: defaults).pin(try channel("yeme-içme", "yeme%20icme", "çay"))
        #expect(defaults.array(forKey: "pinnedChannels") as? [[String: String]]
            == [["name": "#yeme-içme", "address": "/basliklar/kanal/yeme%20icme", "description": "çay"]])
    }
}
