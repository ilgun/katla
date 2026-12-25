import SwiftUI

@main
struct KatlaApp: App {
    @State private var library = Library.forLaunch()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(library)
        }
    }
}
