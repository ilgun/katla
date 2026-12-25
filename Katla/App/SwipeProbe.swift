#if DEBUG
import SwiftUI

/// Temporary: bare navigation set-ups, to find what stops the back swipe.
struct SwipeProbe: View {
    let kind: String
    @State private var selection: Int?

    static var kind: String? {
        ProcessInfo.processInfo.arguments.first { $0.hasPrefix("-probe-") }.map { String($0.dropFirst(7)) }
    }

    var body: some View {
        if kind.hasPrefix("plain") {
            NavigationStack {
                List { NavigationLink("open") { page } }
            }
        } else {
            NavigationSplitView {
                List([1], id: \.self, selection: $selection) { _ in Text(verbatim: "open") }
            } detail: {
                if kind.hasPrefix("splitstack") {
                    NavigationStack { page }
                } else {
                    page
                }
            }
        }
    }

    private var page: some View {
        ScrollView {
            if kind.hasSuffix("select") {
                text.textSelection(.enabled)
            } else {
                text
            }
        }
    }

    private var text: some View {
        Text(verbatim: String(repeating: "probe metni burada duruyor ve devam ediyor. ", count: 30))
            .padding(20)
    }
}
#endif
