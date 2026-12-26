import SwiftUI

@main
struct KatlaApp: App {
    @State private var library = Library.forLaunch()
    @State private var saved = SavedStore.forLaunch()
    @State private var reader = ReaderState(blocks: .forLaunch())

    init() {
        Typeface.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(AppliesTextSettings())
                .environment(library)
                .environment(saved)
                .onAppear { library.saved = saved }
                .environment(reader)
        }
    }
}
