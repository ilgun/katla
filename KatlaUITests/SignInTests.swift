import XCTest

/// The password typed into the invented page. `ci/run.sh` looks for it in what the app stored and
/// logged after these tests, and must not find it.
private let password = "uydurma-sifre-7391"

/// Signing in on the invented page and out again, on the closed phone.
///
/// The name of this class sorts after the other UI tests', so that no later launch wipes what it
/// left before `ci/run.sh` has searched it.
final class SignInUITests: XCTestCase {
    /// A reader whose session has ended has read the promises already: no sheet.
    @MainActor
    func testAnEndedSessionGoesStraightToThePage() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-still", "-account", "ended"]
        app.launch()
        waitUntilClosed(app)
        openSettings(app)
        let signIn = app.buttons["Giriş yap"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        signIn.tap()
        XCTAssertTrue(app.staticTexts["sign-in-address"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Siteye geç"].exists)
    }

    @MainActor
    func testSigningInAndOut() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-still"]
        app.launch()
        waitUntilClosed(app)
        openSettings(app)

        let signIn = app.buttons["Giriş yap"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        XCTAssertLessThan(app.staticTexts["Hesap"].frame.minY, app.staticTexts["Yazı boyutu"].frame.minY)
        XCTAssertTrue(app.staticTexts["İsteğe bağlı. Katla hesapsız da çalışır."].exists)
        attach("account")

        // The sheet, and its cross.
        signIn.tap()
        let goOn = app.buttons["Siteye geç"]
        XCTAssertTrue(goOn.waitForExistence(timeout: 10))
        attach("sign-in")
        app.buttons["Kapat"].tap()
        XCTAssertTrue(goOn.waitForNonExistence(timeout: 10))

        // The page, and Vazgeç: nothing has changed.
        signIn.tap()
        goOn.tap()
        let address = app.staticTexts["sign-in-address"]
        XCTAssertTrue(address.waitForExistence(timeout: 10))
        XCTAssertEqual(address.label, "ornek.invalid/giris")
        XCTAssertTrue(app.webViews.secureTextFields.firstMatch.waitForExistence(timeout: 30))
        app.buttons["Vazgeç"].tap()
        XCTAssertTrue(address.waitForNonExistence(timeout: 10))
        XCTAssertTrue(signIn.isHittable)

        signIn.tap()
        goOn.tap()
        XCTAssertTrue(app.webViews.textFields.firstMatch.waitForExistence(timeout: 30))
        let still = app.buttons["Vazgeç"].frame
        fill("ornek okur", password, in: app)
        attach("sign-in-page")
        // Under the keyboard nothing has moved, and everything on the page can be scrolled to.
        XCTAssertEqual(app.buttons["Vazgeç"].frame, still, "The screen made room for the keyboard")
        reachEverything(in: app)
        // The check mark over the keyboard brings Vazgeç back.
        app.buttons["Bitti"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Vazgeç"].isHittable)
        app.webViews.buttons["Giriş yap"].tap()

        let name = app.staticTexts["ornek okur"]
        XCTAssertTrue(name.waitForExistence(timeout: 30), "Not signed in")
        XCTAssertFalse(address.exists)
        XCTAssertTrue(app.staticTexts["Oturum yalnızca bu telefonda."].exists)
        attach("account-signed-in")

        app.buttons["Çıkış yap"].tap()
        let alert = app.alerts["Çıkış yapılsın mı?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        attach("sign-out")
        alert.buttons["Vazgeç"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 10))
        XCTAssertTrue(name.exists)
        app.buttons["Çıkış yap"].tap()
        alert.buttons["Çıkış yap"].tap()
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        XCTAssertFalse(name.exists)

        // Back from Ayarlar as everywhere: a swipe from the middle of the screen.
        let window = app.windows.firstMatch
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
        from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                   withVelocity: .default, thenHoldForDuration: 0)
        let row = app.staticTexts.matching(identifier: "topic:formula 1").firstMatch
        XCTAssertTrue(signIn.waitForNonExistence(timeout: 10), "Still in Ayarlar")
        XCTAssertTrue(row.isHittable)
    }
}

/// The sheet, the site's page and the alert through folds: what was typed stays, and so does the
/// place in the topic behind them. Done by `ci/run.sh folds`; without it the test is skipped.
final class SignInFoldTests: XCTestCase {
    private let topic = "kütüphanede uyuyakalmak"
    private let mark = "okuma salonu"

    @MainActor
    func testWhatWasTypedAndThePlaceSurviveFolding() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-still"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)

        let row = app.staticTexts.matching(identifier: "topic:\(topic)").firstMatch
        XCTAssertTrue(app.staticTexts.matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 30))
        for _ in 0..<12 where !(row.exists && row.isHittable) {
            app.swipeUp()
        }
        row.tap()
        // Some way into the long entry, at a line whose place the system's link frame tells.
        let link = app.links[mark].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 30))
        for _ in 0..<25 {
            let distance = link.frame.minY - 100
            if abs(distance) <= 11 { break }
            let step = min(max(distance, -250), 250)
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: step > 0 ? 0.75 : 0.35))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -step)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        let top = link.frame.minY

        var folds = 0
        func pose(_ pose: String) {
            folds += 1
            let width = window.frame.width
            let name = "sign-in-\(folds)-\(pose)"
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

        openSettings(app)
        let signIn = app.buttons["Giriş yap"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 10))
        pose("open")
        attach("account-open")
        signIn.tap()
        let goOn = app.buttons["Siteye geç"]
        XCTAssertTrue(goOn.waitForExistence(timeout: 10))
        attach("sign-in-open")
        pose("close")
        XCTAssertTrue(goOn.waitForExistence(timeout: 10), "The sheet closed with the phone")
        goOn.tap()

        fill("ornek okur", password, in: app)
        let fields = app.webViews
        let typed = fields.secureTextFields.firstMatch.value as? String
        XCTAssertEqual(typed?.count, password.count)
        for next in ["open", "close"] {
            pose(next)
            XCTAssertTrue(fields.textFields.firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(fields.textFields.firstMatch.value as? String, "ornek okur", "Gone after \(next)")
            XCTAssertEqual(fields.secureTextFields.firstMatch.value as? String, typed, "Gone after \(next)")
            attach("sign-in-page-\(next)")
        }
        pose("open")
        fields.secureTextFields.firstMatch.tap()
        reachEverything(in: app)
        attach("sign-in-page-keyboard")
        fields.buttons["Giriş yap"].tap()
        let name = app.staticTexts["ornek okur"]
        XCTAssertTrue(name.waitForExistence(timeout: 30), "Not signed in")
        attach("account-signed-in-open")
        app.buttons["Çıkış yap"].tap()
        let alert = app.alerts["Çıkış yapılsın mı?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        attach("sign-out-open")
        pose("close")
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "The alert closed with the phone")
        alert.buttons["Vazgeç"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 10))

        // Back to the topic, at the same words.
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.6))
        from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                   withVelocity: .default, thenHoldForDuration: 0)
        XCTAssertTrue(link.waitForExistence(timeout: 10), "Not back on the topic")
        let began = Date()
        while abs(link.frame.minY - top) > 3, Date().timeIntervalSince(began) < 10 {
            Thread.sleep(forTimeInterval: 0.3)
        }
        XCTAssertEqual(link.frame.minY, top, accuracy: 3, "The place was lost")
    }
}

extension XCTestCase {
    @MainActor
    fileprivate func openSettings(_ app: XCUIApplication) {
        // A topic has an overflow menu; over a list, Ayarlar is under Listeler.
        let more = app.buttons["Daha Fazla"].firstMatch
        let lists = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Listeler")).firstMatch
        XCTAssertTrue(lists.waitForExistence(timeout: 30) || more.exists)
        if more.exists { more.tap() } else { lists.tap() }
        app.buttons["Ayarlar"].tap()
    }

    @MainActor
    fileprivate func fill(_ name: String, _ secret: String, in app: XCUIApplication) {
        let field = app.webViews.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 30))
        field.tap()
        field.typeText(name)
        let secure = app.webViews.secureTextFields.firstMatch
        secure.tap()
        secure.typeText(secret)
    }

    /// Both fields and the button of the invented page, each scrolled to between the address and
    /// the keyboard, from the end of the page.
    @MainActor
    fileprivate func reachEverything(in app: XCUIApplication) {
        let page = app.webViews.firstMatch
        for element in [
            page.staticTexts["uydurma sayfanın devamı"], page.textFields.firstMatch,
            page.secureTextFields.firstMatch, page.buttons["Giriş yap"]
        ] {
            reach(element, in: app)
        }
    }

    @MainActor
    private func reach(_ element: XCUIElement, in app: XCUIApplication) {
        let done = app.buttons["Bitti"]
        XCTAssertTrue(done.waitForExistence(timeout: 10), "No keyboard")
        let page = app.webViews.firstMatch
        let top = page.frame.minY
        let bottom = done.frame.minY - 5
        for _ in 0..<10 {
            let frame = element.frame
            if frame.minY >= top, frame.maxY <= bottom { return }
            let step = min(max(frame.midY - (top + bottom) / 2, -100), 100)
            // In the page's margin, where no field is.
            let from = page.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: 6, dy: (bottom - top) / 2))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -step)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        XCTFail("Not reachable between \(top) and \(bottom): \(element) at \(element.frame)")
    }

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
