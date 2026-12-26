import Foundation

/// Where this launch keeps what the reader chose.
enum LaunchDefaults {
    /// The device's own, or with the invented pages of a debug build a store that starts empty.
    static let current: UserDefaults = {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-sample"), let defaults = UserDefaults(suiteName: "sample") {
            defaults.removePersistentDomain(forName: "sample")
            return defaults
        }
        #endif
        return .standard
    }()
}
