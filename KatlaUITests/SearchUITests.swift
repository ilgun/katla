import XCTest

/// Search on the closed phone: results, none, a topic and back, and the list where it was.
final class SearchUITests: XCTestCase {
    @MainActor
    func testFindingATopicAndGoingBack() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample"]
        app.launch()
        let window = app.windows.firstMatch
        let first = app.staticTexts.matching(identifier: "topic:formula 1").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 30))
        let before = first.frame

        app.buttons["Ara"].firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("Kitap")
        let found = app.buttons["found:katlanan telefonla kitap okumak"]
        XCTAssertTrue(found.waitForExistence(timeout: 10))
        attach("search")
        field.typeText("p")
        XCTAssertTrue(app.staticTexts["Sonuç yok"].waitForExistence(timeout: 10))
        attach("search-none")
        field.typeText(XCUIKeyboardKey.delete.rawValue)
        XCTAssertTrue(found.waitForExistence(timeout: 10))

        found.tap()
        XCTAssertTrue(app.buttons["Entry menüsü"].firstMatch.waitForExistence(timeout: 10), "No topic")
        attach("search-topic")
        swipeBack(window)
        XCTAssertTrue(found.waitForExistence(timeout: 10), "Back did not reach the results")
        XCTAssertTrue(found.isHittable)
        swipeBack(window)
        XCTAssertTrue(first.waitForExistence(timeout: 10), "Back did not reach the list")
        XCTAssertEqual(first.frame, before, "The list moved")
    }

    @MainActor
    private func swipeBack(_ window: XCUIElement) {
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.45))
        // Not resting first: the system never goes back from a finger that does.
        from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                   withVelocity: .default, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private func attach(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let attachment = XCTAttachment(screenshot: screen.screenshot())
            attachment.name = "\(name)-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
