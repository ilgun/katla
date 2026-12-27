import XCTest

/// The menu on an entry, a report that says it was not sent, a block and its undoing.
final class SafetyTests: XCTestCase {
    private let author = "ornek yazar"
    private let start = "açınca iki sayfa"

    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-open-first"] + extra
        app.launch()
        XCTAssertTrue(entry(in: app).waitForExistence(timeout: 30))
        return app
    }

    @MainActor
    private func entry(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", start)).firstMatch
    }

    @MainActor
    private func openMenu(_ app: XCUIApplication) {
        let menu = app.buttons["Entry menüsü"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(menu.frame.width, 44)
        XCTAssertGreaterThanOrEqual(menu.frame.height, 44)
        menu.tap()
        for item in ["Paylaş", "Metni kopyala", "Şikâyet et", "Yazarı engelle"] {
            XCTAssertTrue(app.buttons[item].waitForExistence(timeout: 10), "\(item) is missing")
        }
    }

    @MainActor
    func testAReportSaysItWasNotSent() {
        let app = launch()
        openMenu(app)
        attach("entry-menu")
        app.buttons["Şikâyet et"].tap()
        let send = app.buttons["Gönder"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        XCTAssertFalse(send.isEnabled, "No reason chosen yet")
        attach("report")
        app.buttons["Spam"].tap()
        XCTAssertTrue(send.isEnabled)
        send.tap()
        XCTAssertTrue(app.staticTexts["Şikâyet gönderilmedi"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["\(author) engellenmedi."].exists)
        attach("report-not-sent")
        app.buttons["Tamam"].tap()
        XCTAssertTrue(entry(in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    func testBlockingHidesAndUndoingBringsBack() {
        let app = launch()
        openMenu(app)
        app.buttons["Yazarı engelle"].tap()
        XCTAssertTrue(app.alerts["\(author) engellensin mi?"].waitForExistence(timeout: 10))
        attach("block")
        app.alerts.buttons["Engelle"].tap()
        XCTAssertTrue(entry(in: app).waitForNonExistence(timeout: 10))
        app.buttons["Daha Fazla"].firstMatch.tap()
        app.buttons["Ayarlar"].tap()
        app.buttons["Engellenen yazarlar"].tap()
        let undo = app.buttons["\(author) engelini kaldır"]
        XCTAssertTrue(undo.waitForExistence(timeout: 10))
        undo.tap()
        // Back twice, by the system's swipe: the back button is in the strip, not in a bar.
        for _ in 0..<2 {
            let from = app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
            from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                       withVelocity: .default, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(entry(in: app).waitForExistence(timeout: 10))
    }

    @MainActor
    func testTheBlockedAuthorsAreListed() {
        let app = launch(["-blocked", "-still"])
        app.buttons["Daha Fazla"].firstMatch.tap()
        app.buttons["Ayarlar"].tap()
        app.buttons["Engellenen yazarlar"].tap()
        XCTAssertTrue(app.buttons["capslock acik engelini kaldır"].waitForExistence(timeout: 10))
        attach("blocked")
    }

    @MainActor
    private func attach(_ name: String) {
        // The pictures of the sheet need a moment to finish sliding in.
        Thread.sleep(forTimeInterval: 1)
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let attachment = XCTAttachment(screenshot: screen.screenshot())
            attachment.name = "\(name)-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
