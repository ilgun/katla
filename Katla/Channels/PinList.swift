import Foundation
import Observation
import SwiftUI

/// The channels the reader has pinned, in the reader's order. Stored on this device and nowhere
/// else, with enough of each to show it without a connection.
@Observable
final class PinList {
    private(set) var channels: [Channel]
    @ObservationIgnored private let defaults: UserDefaults
    private static let stored = "pinnedChannels"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // One dictionary of texts for each, read one by one: keys a later version adds are passed
        // over, and a pin that cannot be read does not take the others with it.
        var seen = Set<SitePath>()
        channels = (defaults.array(forKey: Self.stored) ?? []).compactMap { item in
            guard let pin = item as? [String: Any],
                  let name = pin["name"] as? String, !name.isEmpty,
                  let path = (pin["address"] as? String).flatMap(SitePath.init(href:)), path.isChannel,
                  seen.insert(path).inserted
            else { return nil }
            return Channel(name: name, description: pin["description"] as? String ?? "", path: path)
        }
    }

    /// The pins on this device. With the invented pages of a debug build it is a list of its own
    /// that starts empty, or with "-pinned" holding the five of design/screens/list-menu-pinned.png.
    static func forLaunch() -> PinList {
        let list = PinList(defaults: LaunchDefaults.current)
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-sample"), arguments.contains("-pinned") {
            ["#spor", "#teknoloji", "#bilim", "#edebiyat", "#yemek-içmek"]
                .compactMap { name in SampleSource.channels.first { $0.name == name } }
                .forEach(list.pin)
        }
        #endif
        return list
    }

    func contains(_ channel: Channel) -> Bool {
        channels.contains { $0.path == channel.path }
    }

    /// At the end. A channel that is pinned already stays where it is.
    func pin(_ channel: Channel) {
        guard !contains(channel) else { return }
        channels.append(channel)
        store()
    }

    func unpin(_ channel: Channel) {
        guard contains(channel) else { return }
        channels.removeAll { $0.path == channel.path }
        store()
    }

    /// As a list's own reordering reports it.
    func move(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        channels.move(fromOffsets: offsets, toOffset: destination)
        store()
    }

    /// "Yukarı taşı". The first one stays.
    func moveUp(_ channel: Channel) {
        swap(channel, with: -1)
    }

    /// "Aşağı taşı". The last one stays.
    func moveDown(_ channel: Channel) {
        swap(channel, with: 1)
    }

    /// Takes over what the site now calls the pinned channels. Their places are kept, and so is a
    /// pin the site no longer lists.
    func update(from listed: [Channel]) {
        let updated = Channel.ordered(pinned: channels, listed: listed).pinned
        guard updated != channels else { return }
        channels = updated
        store()
    }

    private func swap(_ channel: Channel, with step: Int) {
        guard let index = channels.firstIndex(where: { $0.path == channel.path }),
              channels.indices.contains(index + step)
        else { return }
        channels.swapAt(index, index + step)
        store()
    }

    private func store() {
        let pins = channels.map { ["name": $0.name, "address": $0.path.value, "description": $0.description] }
        defaults.set(pins, forKey: Self.stored)
    }
}
