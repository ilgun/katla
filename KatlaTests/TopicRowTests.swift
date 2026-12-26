import SwiftUI
import Testing
@testable import Katla

@MainActor
struct TopicRowTests {
    private let title = "bir kitabı yarıda bırakmanın verdiği suçluluk duygusu"

    private func height(_ view: some View, width: Int) -> CGFloat {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: CGFloat(width), height: 10_000)).height
    }

    /// The current row is semibold, which is wider. Rows below must not move when a row is marked.
    @Test func markingARowNeverChangesItsHeight() {
        let topic = TopicSummary(title: title, count: "58", path: SitePath(href: "/konu--1")!)
        let changed = (200...440).filter { width in
            height(TopicRow(topic: topic, isCurrent: true), width: width)
                != height(TopicRow(topic: topic, isCurrent: false), width: width)
        }
        #expect(changed.isEmpty, "Heights differ at widths \(changed)")
    }

    /// Without this the test above could pass for a title that never wraps differently.
    @Test func theTitleWrapsSoonerWhenSemibold() {
        let regular = Text(title).font(Typeface.topicRow)
        let semibold = Text(title).font(Typeface.topicRow.weight(.semibold))
        #expect((200...440).contains { height(semibold, width: $0) > height(regular, width: $0) })
    }
}
