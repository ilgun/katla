import Observation
import SwiftUI

enum TypeFamily: String, CaseIterable, Identifiable {
    case atkinson, sanFrancisco, newYork

    var id: Self { self }

    var title: String {
        switch self {
        case .atkinson: "Atkinson Hyperlegible Next"
        case .sanFrancisco: "San Francisco"
        case .newYork: "New York"
        }
    }
}

/// The reader's choice of size and typeface. The type styles read it, so a view that uses one is
/// drawn again when it changes.
@Observable
final class TextSettings {
    static let shared = TextSettings(defaults: LaunchDefaults.current)

    var followsSystem: Bool {
        didSet {
            defaults.set(followsSystem, forKey: "textSizeFollowsSystem")
            // The slider showed the size on screen; it is chosen from there.
            if oldValue, !followsSystem { size = inEffect }
        }
    }

    /// Used while the system's size is not followed.
    var size: DynamicTypeSize {
        didSet { defaults.set(DynamicTypeSize.allCases.firstIndex(of: size) ?? 0, forKey: "textSize") }
    }

    var family: TypeFamily {
        didSet { defaults.set(family.rawValue, forKey: "typeface") }
    }

    /// The size on screen, whoever chose it. The root view keeps it.
    var inEffect: DynamicTypeSize = .large

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
        followsSystem = defaults.object(forKey: "textSizeFollowsSystem") as? Bool ?? true
        let index = defaults.object(forKey: "textSize") as? Int
        let sizes = DynamicTypeSize.allCases
        size = index.flatMap { sizes.indices.contains($0) ? sizes[$0] : nil } ?? .large
        family = defaults.string(forKey: "typeface").flatMap(TypeFamily.init) ?? .atkinson
    }

    /// What the text is set in. Lines laid out in another style are other lines.
    var style: String { "\(family.rawValue) \(inEffect)" }
}

/// Puts the chosen size in force over everything below, sheets included.
struct AppliesTextSettings: ViewModifier {
    @Environment(\.dynamicTypeSize) private var system
    private var settings: TextSettings { .shared }

    func body(content: Content) -> some View {
        let size = settings.followsSystem ? system : settings.size
        content
            .environment(\.dynamicTypeSize, size)
            .onChange(of: size, initial: true) { settings.inEffect = size }
    }
}
