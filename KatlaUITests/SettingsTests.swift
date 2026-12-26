import XCTest

/// Ayarlar over a topic on the closed phone: the slider, the typefaces, the blocked authors, and
/// the same words at the same height after the text has changed.
final class SettingsUITests: XCTestCase {
    @MainActor
    func testTheTextChangesAndThePlaceStays() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample"]
        app.launch()
        let window = app.windows.firstMatch
        XCTAssertLessThan(window.frame.width, 600, "The phone is not closed")
        let topic = app.staticTexts.matching(identifier: "topic:kütüphanede uyuyakalmak").firstMatch
        XCTAssertTrue(app.staticTexts.matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 30))
        for _ in 0..<12 where !(topic.exists && topic.isHittable) {
            app.swipeUp()
        }
        topic.tap()

        // The line that starts with a link says where the app keeps the place.
        let link = app.links["okuma salonu"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        let edge: CGFloat = 24
        for _ in 0..<25 {
            let distance = link.frame.minY - (edge + 12)
            if abs(distance) <= 8 { break }
            let step = min(max(distance, -250), 250)
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: step > 0 ? 0.75 : 0.35))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -step)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        let top = link.frame.minY

        settings(app)
        attach("settings")
        let follow = app.switches["Sistem boyutunu kullan"]
        let slider = app.sliders.firstMatch
        XCTAssertTrue(follow.waitForExistence(timeout: 10))
        XCTAssertFalse(slider.isEnabled, "The system's size is followed")
        follow.switches.firstMatch.exists ? follow.switches.firstMatch.tap() : follow.tap()
        XCTAssertTrue(slider.isEnabled)
        slider.adjust(toNormalizedSliderPosition: 0.55)
        app.buttons["New York"].tap()
        XCTAssertTrue(app.buttons["New York"].isSelected)
        attach("settings-changed")

        app.buttons["Engellenen yazarlar"].tap()
        XCTAssertTrue(app.staticTexts["Engellediğin yazar yok"].waitForExistence(timeout: 10))
        // Back as everywhere: a swipe from the middle of the screen.
        for _ in 0..<2 {
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
            // Not resting first: the system never goes back from a finger that does (milestone 1).
            from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                       withVelocity: .default, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 1)
            attach("back-swipe")
        }

        XCTAssertTrue(link.waitForExistence(timeout: 10), "Not back on the topic")
        let began = Date()
        while abs(link.frame.minY - top) > 3, Date().timeIntervalSince(began) < 10 {
            Thread.sleep(forTimeInterval: 0.3)
        }
        print("back swipe SETTINGS line at \(link.frame.minY), was \(top)")
        attach("settings-after")
        XCTAssertEqual(link.frame.minY, top, accuracy: 3, "The place was lost")
    }

    @MainActor
    private func settings(_ app: XCUIApplication) {
        app.buttons["Daha Fazla"].firstMatch.tap()
        app.buttons["Ayarlar"].tap()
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
