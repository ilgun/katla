import XCTest

/// Asks `ci/run.sh folds` to open or close the phone, and waits for the app to have the new size.
extension XCTestCase {
    @MainActor
    func fold(_ pose: String, _ app: XCUIApplication, _ name: String, in folder: String) {
        let window = app.windows.firstMatch
        let width = window.frame.width
        FileManager.default.createFile(atPath: "\(folder)/ask-\(name)", contents: Data(pose.utf8))
        let done = "\(folder)/done-\(name)"
        let began = Date()
        while !FileManager.default.fileExists(atPath: done) {
            XCTAssertLessThan(Date().timeIntervalSince(began), 400, "The script did not answer")
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertEqual(try? String(contentsOfFile: done, encoding: .utf8), "ok\n", "The phone did not \(pose)")
        let end = Date(timeIntervalSinceNow: 30)
        while window.frame.width == width, Date() < end { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertNotEqual(window.frame.width, width, "The app did not get the new size")
    }
}

/// olay on the closed phone: nowhere without an account, and with one the fourth list.
final class OlayUITests: XCTestCase {
    private var app: XCUIApplication!

    @MainActor
    private var olay: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", "olay", "olay, ")).firstMatch
    }

    @MainActor
    private var lists: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Listeler")).firstMatch
    }

    @MainActor
    private func row(_ title: String) -> XCUIElement {
        app.staticTexts.matching(identifier: "topic:\(title)").firstMatch
    }

    @MainActor
    private func launch(_ arguments: [String]) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-sample", "-still"] + arguments
        app.launch()
        waitUntilClosed(app)
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
    }

    @MainActor
    private func back() {
        let window = app.windows.firstMatch
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
        from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                   withVelocity: .default, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private func topicMenu() {
        app.buttons["Daha Fazla"].firstMatch.tap()
    }

    /// Nothing of the account but Hesap in Ayarlar, and what a tap asks for.
    @MainActor
    func testSignedOutThereIsNoOlayAndNothingAsks() {
        launch([])
        func nothingAsks(_ where_: String) {
            XCTAssertFalse(olay.exists, "olay \(where_)")
            XCTAssertFalse(app.buttons["Siteye geç"].exists, "A sheet \(where_)")
            XCTAssertFalse(app.buttons["Giriş yap"].exists, "Giriş yap \(where_)")
        }
        for list in ["bugün", "debe", "gündem"] {
            app.buttons[list].firstMatch.tap()
            Thread.sleep(forTimeInterval: 1)
            nothingAsks(list)
        }
        row("formula 1").tap()
        XCTAssertTrue(app.buttons["ornek yazar"].firstMatch.waitForExistence(timeout: 10))
        nothingAsks("on a topic")
        topicMenu()
        XCTAssertTrue(app.buttons["Başlığı takip et"].waitForExistence(timeout: 10))
        attach("topic-menu-follow")
        nothingAsks("in the menu")
        // Each tap asks once, and Şimdi değil ends it.
        app.buttons["Başlığı takip et"].tap()
        XCTAssertTrue(app.staticTexts["Takip için giriş gerek"].waitForExistence(timeout: 10))
        attach("follow-signed-out")
        app.buttons["Şimdi değil"].tap()
        XCTAssertTrue(app.buttons["Siteye geç"].waitForNonExistence(timeout: 10))
        app.buttons["ornek yazar"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["son entry'leri"].waitForExistence(timeout: 10))
        nothingAsks("on an author")
        back()
        back()
        tapMenu("Kaydedilenler")
        nothingAsks("in the saved topics")
        back()
        tapMenu("Ayarlar")
        XCTAssertTrue(app.staticTexts["Hesap"].waitForExistence(timeout: 10))
        XCTAssertFalse(olay.exists)
    }

    @MainActor
    private func tapMenu(_ item: String) {
        lists.tap()
        app.buttons[item].tap()
    }

    /// Following from signed out to followed, then the list, its dot, a topic of it, and out again.
    @MainActor
    func testFollowingTheListAndSigningOut() {
        launch([])
        row("formula 1").tap()
        topicMenu()
        app.buttons["Başlığı takip et"].tap()
        app.buttons["Siteye geç"].tap()
        fill("ornek okur", "uydurma-sifre-7391", in: app)
        app.buttons["Bitti"].tap()
        app.webViews.buttons["Giriş yap"].tap()
        XCTAssertTrue(app.staticTexts["sign-in-address"].waitForNonExistence(timeout: 30), "Not signed in")
        topicMenu()
        XCTAssertTrue(app.buttons["Başlık takip ediliyor"].waitForExistence(timeout: 10), "Not followed")
        attach("topic-menu-following")
        // Stopping takes no question.
        app.buttons["Başlık takip ediliyor"].tap()
        topicMenu()
        XCTAssertTrue(app.buttons["Başlığı takip et"].waitForExistence(timeout: 10))
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3)).tap()

        back()
        XCTAssertTrue(olay.waitForExistence(timeout: 10))
        XCTAssertEqual(olay.label, "olay, yeni entry var")
        XCTAssertLessThan(app.buttons["debe"].frame.minY, olay.frame.minY)
        XCTAssertLessThan(olay.frame.minY, lists.frame.minY)
        attach("new")
        olay.tap()
        let followed = row("sabah vapurunda çay içmek")
        XCTAssertTrue(followed.waitForExistence(timeout: 10))
        XCTAssertFalse(row("formula 1").exists, "A topic with nothing new is a row")
        XCTAssertEqual(olay.label, "olay", "The dot stayed")
        attach("takip")
        followed.tap()
        XCTAssertTrue(app.staticTexts["2 yeni entry"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Tüm entry'leri göster"].exists)
        attach("takip-topic")
        back()
        XCTAssertTrue(followed.waitForExistence(timeout: 10))

        tapMenu("Ayarlar")
        app.buttons["Çıkış yap"].tap()
        app.alerts.buttons["Çıkış yap"].tap()
        XCTAssertTrue(app.buttons["Giriş yap"].waitForExistence(timeout: 10))
        back()
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 10), "gündem is not shown")
        XCTAssertFalse(olay.exists)
        // The topic read is still there to go back from.
        row("formula 1").tap()
        back()
        XCTAssertTrue(row("formula 1").isHittable)
    }

    @MainActor
    func testARefusedFollowChangesBackAndSaysSo() {
        launch(["-account", "signed-in", "-follow", "refused"])
        row("formula 1").tap()
        topicMenu()
        app.buttons["Başlığı takip et"].tap()
        XCTAssertTrue(app.staticTexts["Takip değiştirilemedi."].waitForExistence(timeout: 10))
        attach("follow-refused")
        topicMenu()
        XCTAssertTrue(app.buttons["Başlığı takip et"].waitForExistence(timeout: 10))
    }

    /// Not for main: how often the list stays empty after signing in again.
    @MainActor
    func testProbeOrder() {
        for round in 1...8 {
            launch(["-account", "ended"])
            row("formula 1").tap()
            XCTAssertTrue(app.buttons["ornek yazar"].firstMatch.waitForExistence(timeout: 10))
            back()
            olay.tap()
            XCTAssertTrue(app.staticTexts["Oturumun kapandı"].waitForExistence(timeout: 10))
            app.buttons["Giriş yap"].tap()
            XCTAssertTrue(app.staticTexts["sign-in-address"].waitForExistence(timeout: 10), "Not one tap away")
            fill("ornek okur", "uydurma-sifre-7391", in: app)
            app.buttons["Bitti"].tap()
            app.webViews.buttons["Giriş yap"].tap()
            let isThere = row("sabah vapurunda çay içmek").waitForExistence(timeout: 10)
            print("back swipe OLAYPROBE round \(round): \(isThere ? "loaded" : "STUCK")")
        }
    }

    @MainActor
    func testAnEndedSessionIsOnlyOlaysBusiness() {
        launch(["-account", "ended"])
        XCTAssertEqual(olay.label, "olay", "An ended session has no dot")
        XCTAssertFalse(app.staticTexts["Oturumun kapandı"].exists)
        row("formula 1").tap()
        XCTAssertTrue(app.buttons["ornek yazar"].firstMatch.waitForExistence(timeout: 10))
        back()
        olay.tap()
        XCTAssertTrue(app.staticTexts["Oturumun kapandı"].waitForExistence(timeout: 10))
        attach("session-ended")
        app.buttons["Giriş yap"].tap()
        XCTAssertTrue(app.staticTexts["sign-in-address"].waitForExistence(timeout: 10), "Not one tap away")
        // Signed in again, the list that was on screen loads.
        fill("ornek okur", "uydurma-sifre-7391", in: app)
        app.buttons["Bitti"].tap()
        app.webViews.buttons["Giriş yap"].tap()
        XCTAssertTrue(row("sabah vapurunda çay içmek").waitForExistence(timeout: 30), "olay did not load")
    }
}

/// Open, four lists make the list's column wider: the words stay where the reader left them. By
/// `ci/run.sh folds`; without it the test is skipped.
final class OlayFoldTests: XCTestCase {
    @MainActor
    func testSigningInOnTheOpenPhoneKeepsThePlace() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-still"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        fold("open", app, "olay-open", in: folder)
        let row = app.staticTexts.matching(identifier: "topic:kütüphanede uyuyakalmak").firstMatch
        XCTAssertTrue(app.staticTexts.matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 30))
        for _ in 0..<12 where !(row.exists && row.isHittable) {
            app.swipeUp()
        }
        row.tap()
        // The place kept is the line at the top, so the link's line is brought there. Before any
        // scrolling the heading is 8 pt below the top of what can be seen.
        let heading = app.staticTexts.matching(NSPredicate(
            format: "label == %@ AND identifier == %@", "kütüphanede uyuyakalmak", "")).firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 30))
        let target = heading.frame.minY - 8 + 12
        let link = app.links["okuma salonu"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 30))
        for _ in 0..<25 {
            let distance = link.frame.minY - target
            if abs(distance) <= 11 { break }
            let step = min(max(distance, -250), 250)
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: step > 0 ? 0.75 : 0.35))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -step)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        XCTAssertLessThan(abs(link.frame.minY - target), 12, "Could not bring the line to the top")
        let top = link.frame.minY
        let narrow = row.frame.width

        app.buttons["Daha Fazla"].firstMatch.tap()
        app.buttons["Başlığı takip et"].tap()
        XCTAssertTrue(app.buttons["Siteye geç"].waitForExistence(timeout: 10))
        attach("follow-signed-out-open")
        app.buttons["Siteye geç"].tap()
        fill("ornek okur", "uydurma-sifre-7391", in: app)
        app.buttons["Bitti"].tap()
        app.webViews.buttons["Giriş yap"].tap()

        let segments = app.segmentedControls.firstMatch.buttons
        XCTAssertTrue(app.staticTexts["sign-in-address"].waitForNonExistence(timeout: 30), "Not signed in")
        XCTAssertEqual(segments.count, 4)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertGreaterThan(row.frame.width, narrow + 20, "The column is not wider")
        XCTAssertEqual(link.frame.minY, top, accuracy: 3, "The place was lost")
        XCTAssertEqual(segments.element(boundBy: 3).label, "olay, yeni entry var")
        attach("new-open")
        app.buttons["Daha Fazla"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Başlık takip ediliyor"].waitForExistence(timeout: 10))
        attach("topic-menu-following-open")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.3)).tap()
        segments.element(boundBy: 3).tap()
        XCTAssertTrue(app.staticTexts.matching(identifier: "topic:trende cam kenarı").firstMatch.waitForExistence(timeout: 10))
        attach("takip-open")
        // The check wants the phone closed after the tests.
        fold("close", app, "olay-close", in: folder)
    }
}

extension XCTestCase {
    /// Every display, since the unfolded phone draws the app on the second one.
    @MainActor
    fileprivate func attach(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let attachment = XCTAttachment(screenshot: screen.screenshot())
            attachment.name = "\(name)-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
