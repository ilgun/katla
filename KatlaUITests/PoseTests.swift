import XCTest

/// Portrait: the open phone turned upright. The phone is posed by `ci/run.sh folds`, asked through files.
@MainActor
final class PoseTests: XCTestCase {
    private var folder = ""
    private var app: XCUIApplication!
    private var round = 0
    private var window: XCUIElement { app.windows.firstMatch }

    @MainActor
    private func launch(_ arguments: [String]) throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can pose the phone")
        }
        self.folder = folder
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = arguments
        // A test that failed may have left the phone turned, and closed it would be a wide window.
        ask("upright")
        app.launch()
        waitUntilClosed(app)
    }

    /// Asks for a pose and waits until the app's window shows it.
    private func pose(_ name: String, until shows: () -> Bool) {
        ask(name)
        wait("the app to show \(name)", until: shows)
        Thread.sleep(forTimeInterval: 1)
    }

    /// Asks `ci/run.sh folds` for a pose and waits for its answer.
    private func ask(_ name: String) {
        round += 1
        let file = "pose-\(Int(Date().timeIntervalSince1970))-\(round)"
        FileManager.default.createFile(atPath: "\(folder)/ask-\(file)", contents: Data(name.utf8))
        let done = "\(folder)/done-\(file)"
        let began = Date()
        while !FileManager.default.fileExists(atPath: done) {
            XCTAssertLessThan(Date().timeIntervalSince(began), 400, "The script did not answer")
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertEqual(try? String(contentsOfFile: done, encoding: .utf8), "ok\n", "The phone did not \(name)")
    }

    private var isTall: Bool { window.frame.height > window.frame.width && window.frame.width > 600 }
    private var isWide: Bool { window.frame.width > window.frame.height }

    @MainActor private func open() { pose("open") { window.frame.width > 600 } }
    @MainActor private func turn() { pose("turn") { isTall } }
    @MainActor private func upright() { pose("upright") { isWide } }
    @MainActor private func close() { pose("close") { window.frame.width < 600 } }

    /// The way the phone opens, and closed, as the other tests expect to find it.
    private func putBack() {
        upright()
        close()
    }

    /// Half folds the phone and flattens it again. Katla shows nothing of its own for this; a
    /// reader may well pass through it.
    private func halfAndFlat() {
        ask("half")
        Thread.sleep(forTimeInterval: 3)
        ask("flat")
        Thread.sleep(forTimeInterval: 3)
    }

    /// The top of what can be read: under the bar where there is one, else the safe area's.
    private var readableTop: CGFloat {
        isTall ? app.navigationBars.firstMatch.frame.maxY : 24
    }

    @MainActor
    func testTheSameWordsStayPutThroughEveryPose() throws {
        try launch(["-sample"])
        openLongTopic()
        // A line near the start of the entry: every pose, the tallest too, can bring it to the top.
        let link = app.links["rafların arası"].firstMatch
        scroll(until: link, at: 36)
        let below = link.frame.minY - readableTop
        for (name, step) in [("open", open), ("turn", turn), ("half and flat, upright", halfAndFlat),
                             ("upright", upright), ("half and flat, wide", halfAndFlat), ("close", close)] {
            step()
            wait("the line to come back after \(name)") { abs(link.frame.minY - readableTop - below) <= 4 }
            print("back swipe POSE \(name): \(link.frame.minY - readableTop) below the top, was \(below)")
        }
    }

    @MainActor
    func testOneColumnInPortrait() throws {
        try launch(["-sample"])
        open()
        turn()
        let other = app.staticTexts.matching(identifier: "topic:formula 1").firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 20))
        attach("portrait-list")
        openLongTopic()
        let link = app.links["okuma salonu"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        XCTAssertFalse(other.isHittable, "The list is beside the topic in portrait")
        attach("portrait-topic")
        swipeBack()
        XCTAssertTrue(other.waitForExistence(timeout: 10), "Back did not reach the list")
        XCTAssertTrue(other.isHittable)
        putBack()
    }

    /// In one column another topic takes the place of the one on screen: one swipe still ends on
    /// the list.
    @MainActor
    func testAnotherTopicLeavesNoScreenBehind() throws {
        try launch(["-sample"])
        open()
        turn()
        let first = app.staticTexts.matching(identifier: "topic:katlanan telefonla kitap okumak").firstMatch
        let other = app.staticTexts.matching(identifier: "topic:formula 1").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 30))

        first.tap()
        XCTAssertTrue(app.buttons["Sonraki başlık"].firstMatch.waitForExistence(timeout: 10))
        app.buttons["Sonraki başlık"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["sabah vapurunda çay içmek"].firstMatch.waitForExistence(timeout: 10),
                      "The next topic is not shown")
        Thread.sleep(forTimeInterval: 1)
        swipeBack()
        XCTAssertTrue(other.waitForExistence(timeout: 10) && other.isHittable, "One swipe did not reach the list")

        putBack()
    }

    @MainActor
    private func openLongTopic() {
        let topic = app.staticTexts.matching(identifier: "topic:kütüphanede uyuyakalmak").firstMatch
        XCTAssertTrue(app.staticTexts.matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 30))
        for _ in 0..<12 where !(topic.exists && topic.isHittable) {
            app.swipeUp()
        }
        topic.tap()
    }

    @MainActor
    private func scroll(until link: XCUIElement, at target: CGFloat) {
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        for _ in 0..<25 {
            let distance = link.frame.minY - target
            // The system ignores a drag of about 10 pt or less, so closer than that cannot be reached.
            if abs(distance) <= 11 { break }
            let step = min(max(distance, -250), 250)
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: step > 0 ? 0.75 : 0.35))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -step)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
    }

    /// In one column, from the left of the screen.
    @MainActor
    private func swipeBack() {
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.3))
        // Not resting first: the system never goes back from a finger that does.
        from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                   withVelocity: .default, thenHoldForDuration: 0)
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private func wait(_ what: String, until condition: () -> Bool) {
        let began = Date()
        while !condition() {
            XCTAssertLessThan(Date().timeIntervalSince(began), 30, "Waited 30 s for \(what)")
            Thread.sleep(forTimeInterval: 0.3)
        }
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
