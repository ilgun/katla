import XCTest

/// Reading on the open phone, which `ci/run.sh folds` opens on request: the two buttons of a topic
/// after folding, and a list that recedes without moving.
final class ReadingTests: XCTestCase {
    private let topic = "katlanan telefonla kitap okumak"

    @MainActor
    func testTheTopicsButtonsAndTheStillList() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        let row = row(topic, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 30))
        row.tap()
        buttons(in: app, "closed at first")

        for (round, pose) in ["open", "close", "open"].enumerated() {
            let width = window.frame.width
            ask(pose, "reading-\(round)", in: folder)
            wait("the new width") { window.frame.width != width }
            buttons(in: app, "after \(pose)")
            attach("topic-\(round)-\(pose)")
        }

        let titles = ["sabah vapurunda çay içmek", "formula 1", "evde ekmek yapmanın püf noktaları"]
        let before = titles.map { self.row($0, in: app).frame }
        // Twice, so that the finger has moved well past 24 pt on any page.
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.75))
        for _ in 0..<2 {
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -200)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        sleep(1)
        attach("reading")
        XCTAssertEqual(titles.map { self.row($0, in: app).frame }, before, "A row moved as the list receded")

        app.buttons["Sayfaya git"].tap()
        XCTAssertTrue(app.buttons["Kapat"].waitForExistence(timeout: 10))
        attach("page-sheet-open")
        app.buttons["Kapat"].tap()
        ask("close", "reading-end", in: folder)
        wait("the closed width") { window.frame.width < 600 }
        app.buttons["Sayfaya git"].tap()
        XCTAssertTrue(app.buttons["Kapat"].waitForExistence(timeout: 10))
        attach("page-sheet-closed")
    }

    /// The phone was closed at launch, so the first opening makes the split view anew.
    @MainActor
    func testTheListKeepsItsPlaceAtTheFirstOpening() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        XCTAssertTrue(row(topic, in: app).waitForExistence(timeout: 30))
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.75))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -260)),
                   withVelocity: .slow, thenHoldForDuration: 0.5)
        let lower = row("trende cam kenarı", in: app)
        XCTAssertTrue(lower.isHittable)
        XCTAssertFalse(row(topic, in: app).isHittable, "The list was not scrolled")
        lower.tap()
        ask("open", "list-open", in: folder)
        wait("the open width") { window.frame.width > 600 }
        attach("list-after-first-opening")
        XCTAssertTrue(row("trende cam kenarı", in: app).waitForExistence(timeout: 15))
        XCTAssertTrue(row("trende cam kenarı", in: app).isHittable, "The topic left the screen")
        XCTAssertFalse(row(topic, in: app).isHittable, "The list is back at its top")
        ask("close", "list-close", in: folder)
    }

    /// Open, a finger that moves sideways over the list leaves the topic beside it as it is.
    @MainActor
    func testASidewaysSwipeBesideTheTopicOpensNothing() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-open-first"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        ask("open", "sideways-open", in: folder)
        wait("the open width") { window.frame.width > 600 }
        let read = row(topic, in: app)
        let other = row("formula 1", in: app)
        XCTAssertTrue(other.waitForExistence(timeout: 30))
        XCTAssertTrue(read.isSelected)
        // Each ends on the row: a finger that has left it selects nothing, with or without a fix.
        for dx: CGFloat in [150, -100] {
            let start = other.coordinate(withNormalizedOffset: CGVector(dx: dx > 0 ? 0.1 : 0.9, dy: 0.5))
            start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: dx, dy: 0)),
                        withVelocity: .default, thenHoldForDuration: 0)
            sleep(2)
            attach("sideways-\(Int(dx))")
            XCTAssertFalse(other.isSelected, "A swipe of \(dx) pt opened the row")
            XCTAssertTrue(read.isSelected, "The topic on the right changed")
        }
        other.tap()
        wait("the tapped topic to be marked") { other.isSelected }
        ask("close", "sideways-close", in: folder)
    }

    /// The report sheet beside the entries, and a block while the phone is open.
    @MainActor
    func testReportAndBlockWhileOpen() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-open-first"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        ask("open", "safety-open", in: folder)
        wait("the open width") { window.frame.width > 600 }
        let menu = app.buttons["Entry menüsü"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 30))
        menu.tap()
        app.buttons["Şikâyet et"].tap()
        XCTAssertTrue(app.buttons["Gönder"].waitForExistence(timeout: 10))
        sleep(1)
        attach("report-open")
        app.buttons["Kapat"].tap()
        menu.tap()
        app.buttons["Yazarı engelle"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        attach("block-open")
        app.alerts.buttons["Engelle"].tap()
        let gone = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "açınca iki sayfa")).firstMatch
        XCTAssertTrue(gone.waitForNonExistence(timeout: 10))
        ask("close", "safety-close", in: folder)
        wait("the closed width") { window.frame.width < 600 }
        XCTAssertFalse(gone.exists, "Hidden in every pose")
    }

    /// Open, the settings take the list's column and the topic beside them shows each change.
    @MainActor
    func testTheSettingsBesideTheTopic() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-open-first", "-still"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        ask("open", "settings-open", in: folder)
        wait("the open width") { window.frame.width > 600 }
        let entry = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "açınca iki sayfa")).firstMatch
        XCTAssertTrue(entry.waitForExistence(timeout: 30))
        app.buttons["Daha Fazla"].firstMatch.tap()
        app.buttons["Ayarlar"].tap()
        let follow = app.switches["Sistem boyutunu kullan"]
        XCTAssertTrue(follow.waitForExistence(timeout: 10))
        XCTAssertLessThan(follow.frame.midX, window.frame.width / 2, "The settings are not in the list's column")
        XCTAssertTrue(entry.isHittable, "The topic left the screen")
        sleep(1)
        attach("settings-open")
        let small = entry.frame.height
        follow.switches.firstMatch.exists ? follow.switches.firstMatch.tap() : follow.tap()
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 0.6)
        app.buttons["San Francisco"].tap()
        wait("the preview to grow") { entry.frame.height > small }
        sleep(1)
        attach("settings-open-changed")
        ask("close", "settings-close", in: folder)
        wait("the closed width") { window.frame.width < 600 }
        XCTAssertTrue(app.switches["Sistem boyutunu kullan"].waitForExistence(timeout: 10), "Closing lost the settings")
    }

    /// Open, the results take the list's column, and leaving brings the list back where it was.
    @MainActor
    func testTheSearchBesideTheTopic() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-open-first"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        ask("open", "search-open", in: folder)
        wait("the open width") { window.frame.width > 600 }
        let other = row("formula 1", in: app)
        XCTAssertTrue(other.waitForExistence(timeout: 30))
        let before = other.frame
        app.buttons["Ara"].firstMatch.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("sabah")
        let found = app.buttons["found:sabah vapurunda çay içmek"]
        XCTAssertTrue(found.waitForExistence(timeout: 10))
        XCTAssertLessThan(found.frame.midX, window.frame.width / 2, "The results are not in the list's column")
        found.tap()
        XCTAssertTrue(app.staticTexts["sabah vapurunda çay içmek"].waitForExistence(timeout: 10))
        XCTAssertTrue(found.isSelected, "The topic beside the results is not marked")
        sleep(1)
        attach("search-open")
        app.buttons["Aramayı temizle"].tap()
        app.buttons["Aramayı kapat"].tap()
        XCTAssertTrue(other.waitForExistence(timeout: 10))
        XCTAssertEqual(other.frame, before, "The list moved")
        ask("close", "search-close", in: folder)
    }

    /// Open: an author replaces the right column only; a saved topic opens beside the saved list.
    @MainActor
    func testAuthorsAndSavedTopicsWhileOpen() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-open-first", "-saved", "-still"]
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        ask("open", "author-open", in: folder)
        wait("the open width") { window.frame.width > 600 }
        let other = row("formula 1", in: app)
        XCTAssertTrue(other.waitForExistence(timeout: 30))
        let before = other.frame
        app.buttons["ornek yazar"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Engelle"].waitForExistence(timeout: 10))
        XCTAssertEqual(other.frame, before, "The list column changed")
        sleep(1)
        attach("author-open")

        app.buttons["Daha Fazla"].firstMatch.tap()
        app.buttons["Kaydedilenler"].tap()
        let saved = app.buttons["saved:komşudan gelen piyano sesi"]
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        XCTAssertLessThan(saved.frame.midX, window.frame.width / 2, "The saved list is not beside the page")
        saved.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "çevrimdışı kopya"))
            .firstMatch.waitForExistence(timeout: 10))
        sleep(1)
        attach("saved-open")
        ask("close", "saved-close", in: folder)
    }

    @MainActor
    private func row(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(identifier: "topic:\(title)").firstMatch
    }

    @MainActor
    private func buttons(in app: XCUIApplication, _ when: String) {
        for name in ["Sonraki başlık", "Sayfaya git"] {
            XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 15), "\(name) is missing \(when)")
        }
    }

    @MainActor
    private func ask(_ pose: String, _ name: String, in folder: String) {
        FileManager.default.createFile(atPath: "\(folder)/ask-\(name)", contents: Data(pose.utf8))
        let done = "\(folder)/done-\(name)"
        let began = Date()
        while !FileManager.default.fileExists(atPath: done) {
            XCTAssertLessThan(Date().timeIntervalSince(began), 400, "The script did not answer")
            Thread.sleep(forTimeInterval: 0.5)
        }
        let answer = try? String(contentsOfFile: done, encoding: .utf8)
        XCTAssertEqual(answer, "ok\n", "The phone did not \(pose)")
    }

    @MainActor
    private func wait(_ what: String, until condition: () -> Bool) {
        let began = Date()
        while !condition() {
            XCTAssertLessThan(Date().timeIntervalSince(began), 15, "Waited 15 s for \(what)")
            Thread.sleep(forTimeInterval: 0.2)
        }
    }

    @MainActor
    private func attach(_ name: String) {
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let attachment = XCTAttachment(screenshot: screen.screenshot())
            attachment.name = "\(name)-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
