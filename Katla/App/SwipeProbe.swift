#if DEBUG
import SwiftUI

/// Temporary: a bare navigation stack, as a control for the swipe measurements.
struct SwipeProbe: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink {
                    ScrollView {
                        Text(verbatim: String(repeating: "bunu ilk fark ettiğimde küçük bir ayrıntı. ", count: 7))
                            .padding(20)
                    }
                } label: {
                    Text(verbatim: "open").accessibilityIdentifier("topic:pazar sabahı kahvaltısı")
                }
                Text(verbatim: "formula 1").accessibilityIdentifier("topic:formula 1")
            }
        }
    }
}
#endif
