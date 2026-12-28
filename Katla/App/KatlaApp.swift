import SwiftUI

@main
struct KatlaApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @State private var library = Library.forLaunch()
    @State private var saved = SavedStore.forLaunch()
    @State private var reader = ReaderState(blocks: .forLaunch())
    @State private var account = Account.forLaunch()
    @State private var pins = PinList.forLaunch()
    @State private var channels = ChannelList()

    init() {
        Typeface.register()
        // As wide as their words, so that four of them fit above the list.
        UISegmentedControl.appearance().apportionsSegmentWidthsByContent = true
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
                .environment(account)
                .onAppear {
                    library.saved = saved
                    account.onChange = reader.sessionChanged
                    account.attach(library.session)
                }
                .environment(reader)
                .onChange(of: scenePhase) {
                    if scenePhase == .active { account.cameBack() }
                }
                .environment(pins)
                .environment(channels)
                .onChange(of: reader.panels.contains(.channels)) { _, isShown in
                    if !isShown { channels.leave() }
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
