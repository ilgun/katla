import SwiftUI

@main
struct KatlaApp: App {
    @State private var library = Library.forLaunch()
    @State private var saved = SavedStore.forLaunch()
    @State private var reader = ReaderState(blocks: .forLaunch())
    @State private var pins = PinList.forLaunch()
    @State private var channels = ChannelList()

    init() {
        Typeface.register()
        #if DEBUG
        // For the UI tests that open the system's overflow menu: its animation is not reported as
        // finished on the check's Macs, and XCTest then waits 60 s before and after the next tap.
        if ProcessInfo.processInfo.arguments.contains("-still") { UIView.setAnimationsEnabled(false) }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modifier(AppliesTextSettings())
                .environment(library)
                .environment(saved)
                .onAppear { library.saved = saved }
                .environment(reader)
                .environment(pins)
                .environment(channels)
                // Opened again, the channel screen starts at the top.
                .onChange(of: reader.panels.contains(.channels)) { _, isShown in
                    if !isShown { channels.place = nil }
                }
                #if DEBUG
                // For the tests of the channel screen: it is open from the start.
                .onAppear {
                    if ProcessInfo.processInfo.arguments.contains("-channels") { reader.show(.channels) }
                }
                #endif
        }
    }
}
