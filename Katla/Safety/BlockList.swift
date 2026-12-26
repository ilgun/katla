import Foundation
import Observation

/// The authors the reader has blocked. Stored on this device and nowhere else.
@Observable
final class BlockList {
    /// As the site writes them, the latest last.
    private(set) var names: [String]
    @ObservationIgnored private var keys: Set<String>
    @ObservationIgnored private let defaults: UserDefaults
    private static let stored = "blockedAuthors"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let names = defaults.stringArray(forKey: Self.stored) ?? []
        self.names = names
        keys = Set(names.map(Self.key))
    }

    /// The list on this device. With the invented pages of a debug build it is one of its own that
    /// starts empty, or with "-blocked" holding the invented names of design/fixtures.json.
    static func forLaunch() -> BlockList {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-sample"), let defaults = UserDefaults(suiteName: "sample") {
            defaults.removePersistentDomain(forName: "sample")
            let list = BlockList(defaults: defaults)
            if arguments.contains("-blocked") {
                ["gurultucu komsu", "capslock acik", "bes para etmez"].forEach(list.block)
            }
            return list
        }
        #endif
        return BlockList()
    }

    /// What two spellings of one name have in common. Case is folded the Turkish way, where I is
    /// the capital of ı and İ of i, so neither lets an author through or catches another; and
    /// spaces around and between the words do not count twice.
    static func key(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            .lowercased(with: Locale(identifier: "tr_TR"))
            .precomposedStringWithCanonicalMapping
    }

    func contains(_ name: String) -> Bool {
        // Read so that whoever asks hears of a change, also while nobody is blocked.
        !names.isEmpty && keys.contains(Self.key(name))
    }

    func block(_ name: String) {
        let key = Self.key(name)
        guard !key.isEmpty, !keys.contains(key) else { return }
        keys.insert(key)
        names.append(name)
        defaults.set(names, forKey: Self.stored)
    }

    func unblock(_ name: String) {
        let key = Self.key(name)
        guard keys.remove(key) != nil else { return }
        names.removeAll { Self.key($0) == key }
        defaults.set(names, forKey: Self.stored)
    }
}
