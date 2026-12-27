import XCTest

/// Going back is the reason the app exists. These run on the closed iPhone Duo:
/// the workflow folds the simulator before it starts them.
final class BackSwipeTests: XCTestCase {
    private let topic = "pencere önünde uyuyan kedi"
    private let entryStart = "bunu ilk fark ettiğimde"
    // A topic near the top of the list, for the swipes that need it in sight without scrolling.
    private let readTitle = "sabah vapurunda çay içmek"
    private let readStart = "vapur iskeleden"

    @MainActor
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample"]
        app.launch()
        waitUntilClosed(app)
        let window = app.windows.firstMatch.frame
        print("back swipe: window \(window.width) x \(window.height)")
        return app
    }

    @MainActor
    private func row(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(identifier: "topic:\(title)").firstMatch
    }

    @MainActor
    private func entry(_ start: String, in app: XCUIApplication) -> XCUIElement {
        // By label only: a query on `value` asks the app about every element, one at a time.
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    /// One swipe from the middle of the text, with the list scrolled: it once moved 58 pt on return.
    @MainActor
    func testTheListHasNotMovedAfterGoingBack() {
        let app = launch()
        let first = row("katlanan telefonla kitap okumak", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        let firstBefore = first.frame
        // A slow drag that is held at the end, so the list does not keep coasting.
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.8)).press(
            forDuration: 0.05,
            thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.25)),
            withVelocity: .slow,
            thenHoldForDuration: 0.5
        )
        let row = row(topic, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        wait(until: row, isHittable: true)
        let before = row.frame
        XCTAssertFalse(first.exists && first.frame == firstBefore, "The list was not scrolled")

        row.tap()
        let entry = entry(entryStart, in: app)
        swipeBack(on: entry)
        XCTAssertTrue(entry.waitForNonExistence(timeout: 10), "The swipe did not go back")
        wait(until: row, isHittable: true)
        XCTAssertTrue(row.isSelected, "The topic is not marked")
        XCTAssertEqual(row.frame, before, "The list moved")
    }

    /// A page pushed by a link, and a topic reached with the next button, go back the same way.
    @MainActor
    func testBackAfterALinkAndAfterNextTopic() {
        let app = launch()
        let first = row("katlanan telefonla kitap okumak", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        first.tap()

        let link = app.links["cep kitabı"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        link.tap()
        let pushed = app.staticTexts["cep kitabı"].firstMatch
        XCTAssertTrue(pushed.waitForExistence(timeout: 10), "The link did not push its page")
        swipeBack(on: entry(entryStart, in: app))
        XCTAssertTrue(pushed.waitForNonExistence(timeout: 10), "The swipe did not leave the pushed page")
        XCTAssertTrue(link.waitForExistence(timeout: 10), "The topic is not back")
        print("back swipe: left the page a link pushed")

        app.buttons["Sonraki başlık"].firstMatch.tap()
        let nextTitle = app.staticTexts["sabah vapurunda çay içmek"].firstMatch
        XCTAssertTrue(nextTitle.waitForExistence(timeout: 10), "The next topic did not open")
        swipeBack(on: entry("vapur iskeleden", in: app))
        let second = row("sabah vapurunda çay içmek", in: app)
        wait(until: second, isHittable: true)
        XCTAssertTrue(second.isSelected)
        XCTAssertFalse(first.isSelected)
        print("back swipe: went back after the next topic, and it is marked")
    }

    /// One swipe too many: the list once took a finger that moved sideways for a tap on the row.
    @MainActor
    func testASidewaysSwipeOnTheListOpensNothing() {
        let app = launch()
        let read = row(readTitle, in: app)
        XCTAssertTrue(read.waitForExistence(timeout: 30))
        read.tap()
        let entry = entry(readStart, in: app)
        swipeBack(on: entry)
        XCTAssertTrue(entry.waitForNonExistence(timeout: 10), "The swipe did not go back")
        wait(until: read, isHittable: true)

        let other = row("formula 1", in: app)
        wait(until: other, isHittable: true)
        // Each ends on the row: a finger that has left it selects nothing, with or without a fix.
        for dx: CGFloat in [270, -200] {
            let start = other.coordinate(withNormalizedOffset: CGVector(dx: dx > 0 ? 0.2 : 0.8, dy: 0.5))
            start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)),
                        withVelocity: .default, thenHoldForDuration: 0)
            assertStillOnTheList(app, read: read, other: other, "after a swipe of \(dx) pt")
        }

        // A tap is still a tap, also when the finger rolls a few points.
        let start = other.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 5, dy: 2)),
                    withVelocity: .default, thenHoldForDuration: 0)
        let opened = app.buttons["Sonraki başlık"].firstMatch
        XCTAssertTrue(opened.waitForExistence(timeout: 10), "The tap did not open the topic")
        let title = app.staticTexts["formula 1"].firstMatch
        swipeBack(on: title)
        XCTAssertTrue(opened.waitForNonExistence(timeout: 10), "One swipe did not go back")
        wait(until: other, isHittable: true)
        XCTAssertTrue(other.isSelected)
    }

    /// The second swipe follows the first at once, as early as XCTest sends it.
    @MainActor
    func testASecondSwipeRightAfterTheFirstOpensNothing() {
        let app = launch()
        let read = row(readTitle, in: app)
        XCTAssertTrue(read.waitForExistence(timeout: 30))
        let other = row("formula 1", in: app)
        wait(until: other, isHittable: true)
        // Taken while the list is in place, so that nothing is looked up between the two swipes.
        let second = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(
            CGVector(dx: other.frame.minX + other.frame.width * 0.2, dy: other.frame.midY))
        read.tap()
        swipeBack(on: entry(readStart, in: app))
        second.press(forDuration: 0, thenDragTo: second.withOffset(CGVector(dx: 270, dy: 0)),
                     withVelocity: .default, thenHoldForDuration: 0)
        assertStillOnTheList(app, read: read, other: other, "after the second swipe")
    }

    /// Scrolling must not ask for a straight finger.
    @MainActor
    func testASlowDiagonalDragScrollsTheList() {
        let app = launch()
        let first = row("katlanan telefonla kitap okumak", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        let before = first.frame
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.8)).press(
            forDuration: 0.05,
            thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.45)),
            withVelocity: .slow,
            thenHoldForDuration: 0.5
        )
        XCTAssertFalse(first.exists && first.frame.minY > before.minY - 100, "The list did not scroll")
        XCTAssertFalse(app.buttons["Sonraki başlık"].exists, "The drag opened a topic")
    }

    @MainActor
    private func assertStillOnTheList(_ app: XCUIApplication, read: XCUIElement, other: XCUIElement, _ when: String) {
        // A topic that was tapped by mistake takes a moment to come in.
        XCTAssertFalse(app.buttons["Sonraki başlık"].firstMatch.waitForExistence(timeout: 3), "A topic opened \(when)")
        XCTAssertTrue(other.isHittable, "The list is gone \(when)")
        XCTAssertTrue(read.isSelected, "The topic read last lost its mark \(when)")
        XCTAssertFalse(other.isSelected, "Another topic is marked \(when)")
    }

    /// The system's own gesture, from the middle of an entry. The drag does not rest before it
    /// moves: with 0.05 s of rest it went back 0 times in 5, in a bare NavigationStack too.
    /// `swipeRight()` would start near the left of the text. It ends near the right edge: 230 pt is
    /// half of the 466 pt screen, where the system decides between going back and staying.
    /// Returns where the swipe started.
    @MainActor
    @discardableResult
    private func swipeBack(on text: XCUIElement) -> CGFloat {
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        wait(until: text, isHittable: true)
        let start = text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let x = start.screenPoint.x
        XCTAssertGreaterThan(x, 100, "The swipe would start at the edge")
        start.press(
            forDuration: 0,
            thenDragTo: start.withOffset(CGVector(dx: 270, dy: 0)),
            withVelocity: .default,
            thenHoldForDuration: 0
        )
        return x
    }

    /// The tabs are toolbar items when closed, and say which one is chosen.
    @MainActor
    func testTabsInTheStripChangeTheList() {
        let app = launch()
        XCTAssertTrue(row("katlanan telefonla kitap okumak", in: app).waitForExistence(timeout: 30))
        print(app.debugDescription)

        let types = [XCUIElement.ElementType.button, .switch, .toggle].map(\.rawValue)
        func tab(_ name: String) -> XCUIElement {
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@ AND elementType IN %@", name, types))
                .firstMatch
        }
        XCTAssertTrue(tab("gündem").isSelected)
        tab("debe").tap()
        XCTAssertTrue(row("pazar sabahı kahvaltısı", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(tab("debe").isSelected)
        XCTAssertFalse(tab("gündem").isSelected)
        attach(app, "debe")
        tab("gündem").tap()
        XCTAssertTrue(row("katlanan telefonla kitap okumak", in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor
    private func wait(until element: XCUIElement, isHittable: Bool) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == %d", isHittable), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 10), .completed)
    }
}
