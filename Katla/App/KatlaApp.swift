import SwiftUI

@main
struct KatlaApp: App {
    @State private var library = Library.forLaunch()
    @State private var reader = ReaderState()

    init() {
        Typeface.register()
    }

    var body: some Scene {
        WindowGroup {
            if ProcessInfo.processInfo.arguments.contains("-plain") {
                SwipeProbe()
            } else {
                RootView()
                    .environment(library)
                    .environment(reader)
            }
        }
    }
}
