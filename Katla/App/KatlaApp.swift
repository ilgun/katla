import SwiftUI

@main
struct KatlaApp: App {
    @State private var library = Library.forLaunch()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
                .tint(.katla)
        }
    }
}

extension Color {
    /// Plum: dark enough for text on white, light enough on black.
    static let katla = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.89, green: 0.64, blue: 0.82, alpha: 1)
            : UIColor(red: 0.48, green: 0.17, blue: 0.41, alpha: 1)
    })
}
