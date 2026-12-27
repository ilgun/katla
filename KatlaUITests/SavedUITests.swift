import XCTest

/// Saving a topic, watching it, cancelling, reading it and removing it with a left swipe.
final class SavedUITests: XCTestCase {
    private let topic = "katlanan telefonla kitap okumak"

    @MainActor
    private func launch(_ extra: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-still"] + extra
        app.launch()
        return app
    }

    @MainActor
    private func menu(_ item: String, in app: XCUIApplication) {
        app.buttons["Daha Fazla"].firstMatch.tap()
        let button = app.buttons[item]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(item) is missing")
        button.tap()
    }

    @MainActor
    func testSavingCancellingReadingAndRemoving() {
        let app = launch(["-open-first", "-slow-save"])
        XCTAssertTrue(app.buttons["Entry menüsü"].firstMatch.waitForExistence(timeout: 30))
        menu("Kaydedilenler", in: app)
        XCTAssertTrue(app.staticTexts["Kaydedilen başlık yok"].waitForExistence(timeout: 10))
        attach("saved-empty")
        swipeBack(app)

        menu("Çevrimdışı kaydet", in: app)
        let cancel = app.buttons["İptal"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10), "No progress shown")
        attach("saving")
        cancel.tap()
        XCTAssertTrue(cancel.waitForNonExistence(timeout: 10))

        menu("Kaydedilenler", in: app)
        let row = app.buttons["saved:\(topic)"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "What arrived was not kept")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", "(eksik)")).firstMatch.exists
            || row.label.hasSuffix("(eksik)"), "A partial copy is not called partial")
        attach("saved-partial")
        row.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "eksik çevrimdışı kopya"))
            .firstMatch.waitForExistence(timeout: 10))
        attach("saved-topic")
        swipeBack(app)
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Back did not reach the saved list")

        row.swipeLeft()
        let remove = app.buttons["Sil"]
        XCTAssertTrue(remove.waitForExistence(timeout: 10))
        remove.tap()
        XCTAssertTrue(app.staticTexts["Kaydedilen başlık yok"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testTheSavedList() {
        let app = launch(["-saved"])
        // On the list the menu is Listeler's.
        app.buttons["Listeler"].firstMatch.tap()
        app.buttons["Kaydedilenler"].tap()
        XCTAssertTrue(app.buttons["saved:komşudan gelen piyano sesi"].waitForExistence(timeout: 10))
        attach("saved")
        app.buttons["saved:\(topic)"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "çevrimdışı kopya"))
            .firstMatch.waitForExistence(timeout: 10))
        attach("saved-whole")
    }

    @MainActor
    private func swipeBack(_ app: XCUIApplication) {
        let from = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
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
