import XCTest

/// Going back is the reason the app exists. These run on the closed iPhone Duo:
/// the workflow folds the simulator before it starts them.
final class BackSwipeTests: XCTestCase {
    private let topic = "pencere önünde uyuyan kedi"
    private let entryStart = "bunu ilk fark ettiğimde"

    @MainActor
    private func launch() -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample"]
        app.launch()
        let window = app.windows.firstMatch.frame
        print("back swipe: window \(window.width) x \(window.height)")
        XCTAssertLessThan(window.width, 600, "The phone is not closed")
        return app
    }

    @MainActor
    private func row(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "topic:\(title)").firstMatch
    }

    @MainActor
    private func entry(_ start: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", start, start))
            .firstMatch
    }

    @MainActor
    func testSwipeFromTheMiddleOfAnEntryGoesBackTwentyTimes() {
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
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        XCTAssertTrue(row.isHittable)
        let before = row.frame
        XCTAssertFalse(first.exists && first.frame == firstBefore, "The list was not scrolled")
        XCTAssertFalse(row.isSelected)

        for round in 1...20 {
            row.tap()
            let entry = entry(entryStart, in: app)
            XCTAssertTrue(entry.waitForExistence(timeout: 30), "Round \(round): the topic did not open")
            wait(until: entry, isHittable: true)

            let text = entry.frame
            let x = swipeBack(on: entry)

            XCTAssertTrue(entry.waitForNonExistence(timeout: 30), "Round \(round): the swipe did not go back")
            wait(until: row, isHittable: true)
            XCTAssertTrue(row.isSelected, "Round \(round): the topic is not marked")
            XCTAssertEqual(row.frame, before, "Round \(round): the list moved")
            print("back swipe \(round)/20: from x=\(Int(x)) on text \(text), list back, row selected=\(row.isSelected), row \(row.frame)")
            if round == 1 { attach(app, "after-back") }
        }
    }

    /// A page pushed by a link, and a topic reached with the next button, go back the same way.
    @MainActor
    func testBackAfterALinkAndAfterNextTopic() {
        let app = launch()
        let first = row("katlanan telefonla kitap okumak", in: app)
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        first.tap()

        let link = app.links["cep kitabı"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 30))
        link.tap()
        let pushed = app.staticTexts["cep kitabı"].firstMatch
        XCTAssertTrue(pushed.waitForExistence(timeout: 30), "The link did not push its page")
        swipeBack(on: entry(entryStart, in: app))
        XCTAssertTrue(pushed.waitForNonExistence(timeout: 30), "The swipe did not leave the pushed page")
        XCTAssertTrue(link.waitForExistence(timeout: 30), "The topic is not back")
        print("back swipe: left the page a link pushed")

        app.buttons["Sonraki başlık"].firstMatch.tap()
        let nextTitle = app.staticTexts["sabah vapurunda çay içmek"].firstMatch
        XCTAssertTrue(nextTitle.waitForExistence(timeout: 30), "The next topic did not open")
        swipeBack(on: entry("vapur iskeleden", in: app))
        let second = row("sabah vapurunda çay içmek", in: app)
        wait(until: second, isHittable: true)
        XCTAssertTrue(second.isSelected)
        XCTAssertFalse(first.isSelected)
        print("back swipe: went back after the next topic, and it is marked")
    }

    /// The system's own gesture, from the middle of an entry. The drag does not rest before it
    /// moves: with 0.05 s of rest it went back 0 times in 5, in a bare NavigationStack too.
    /// `swipeRight()` would start near the left of the text. It ends near the right edge: 230 pt is
    /// half of the 466 pt screen, where the system decides between going back and staying.
    /// Returns where the swipe started.
    @MainActor
    @discardableResult
    private func swipeBack(on text: XCUIElement) -> CGFloat {
        XCTAssertTrue(text.waitForExistence(timeout: 30))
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
        XCTAssertTrue(row("pazar sabahı kahvaltısı", in: app).waitForExistence(timeout: 30))
        XCTAssertTrue(tab("debe").isSelected)
        XCTAssertFalse(tab("gündem").isSelected)
        attach(app, "debe")
        tab("gündem").tap()
        XCTAssertTrue(row("katlanan telefonla kitap okumak", in: app).waitForExistence(timeout: 30))
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // The waits are long because one query alone can take 9 s on a busy simulator.
    @MainActor
    private func wait(until element: XCUIElement, isHittable: Bool) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "hittable == %d", isHittable), object: element
        )
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 30), .completed)
    }
}
