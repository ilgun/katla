import XCTest

/// An author from an entry and from the search: back as everywhere, and a block with its undoing.
final class AuthorUITests: XCTestCase {
    private let entryStart = "açınca iki sayfa"

    @MainActor
    func testAnAuthorsPageBlockUndoAndBack() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-open-first"]
        app.launch()
        let window = app.windows.firstMatch
        let entry = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", entryStart)).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        app.buttons["ornek yazar"].firstMatch.tap()
        let block = app.buttons["Engelle"]
        XCTAssertTrue(block.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["pazar günü sesini kısıp açık bıraktığın tek yayın."].waitForExistence(timeout: 10))
        attach("author")

        block.tap()
        app.alerts.buttons["Engelle"].tap()
        XCTAssertTrue(app.staticTexts["ornek yazar engellendi."].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["pazar günü sesini kısıp açık bıraktığın tek yayın."].exists)
        attach("author-blocked")
        app.buttons["Engeli kaldır"].tap()
        XCTAssertTrue(app.staticTexts["pazar günü sesini kısıp açık bıraktığın tek yayın."].waitForExistence(timeout: 10))

        swipeBack(window)
        XCTAssertTrue(app.buttons["Sayfaya git"].waitForExistence(timeout: 10), "Back did not reach the topic")
        swipeBack(window)
        XCTAssertTrue(app.staticTexts.matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 10))

        app.buttons["Ara"].firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("kitap")
        let author = app.buttons["author:kitap kurdu"]
        XCTAssertTrue(author.waitForExistence(timeout: 10))
        attach("search-authors")
        author.tap()
        XCTAssertTrue(app.buttons["Engelle"].waitForExistence(timeout: 10))
        swipeBack(window)
        XCTAssertTrue(author.waitForExistence(timeout: 10), "Back did not reach the results")
    }

    @MainActor
    private func swipeBack(_ window: XCUIElement) {
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.45))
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
