import XCTest

/// Opening and closing the phone in the middle of a long entry keeps the reader's place.
///
/// The line at the top of the screen starts with a link, so the system's own frame for the link
/// says where that line is, whatever the app believes. The folding is done by `ci/run.sh folds`,
/// which these tests ask through files; without it they are skipped.
final class FoldTests: XCTestCase {
    private let topic = "kütüphanede uyuyakalmak"
    private let mark = "okuma salonu"
    /// Line tops land on whole pixels and scroll offsets too, so two roundings of 1/3 pt and
    /// the half point the app accepts.
    private let tolerance: CGFloat = 2

    @MainActor
    func testTheSameWordsStayPut() throws {
        try fold(["-sample"])
    }

    @MainActor
    func testTheSameWordsStayPutAtAccessibilitySize() throws {
        try fold(["-sample", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
    }

    @MainActor
    private func fold(_ arguments: [String]) throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        let window = app.windows.firstMatch
        waitUntilClosed(app)
        open(topic, in: app)
        // Before any scrolling the heading is 8 pt below the top of what can be seen.
        let heading = app.staticTexts[topic].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 30))
        let edge = heading.frame.minY - 8
        print("back swipe FOLD heading \(heading.frame), scroll view \(app.scrollViews.firstMatch.frame)")
        let link = app.links[mark].firstMatch
        let top = scroll(app, until: link, edge: edge)

        for round in 1...3 {
            for pose in ["open", "close"] {
                let width = window.frame.width
                ask(pose, "\(arguments.count)-\(round)-\(pose)", in: folder)
                // The new size has reached the app, not only the display.
                wait("the new width") { window.frame.width != width }
                wait("the line to come back") { abs(link.frame.minY - top) <= tolerance }
                print("back swipe FOLD \(round) \(pose): line at \(link.frame.minY), was \(top)")
                XCTAssertTrue(link.isHittable)
                if round == 1 { attach("after-\(pose)") }
            }
        }
    }

    @MainActor
    private func open(_ title: String, in app: XCUIApplication) {
        let row = app.staticTexts.matching(identifier: "topic:\(title)").firstMatch
        XCTAssertTrue(app.staticTexts.matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 30))
        for _ in 0..<12 where !(row.exists && row.isHittable) {
            app.swipeUp()
        }
        row.tap()
    }

    /// Drags until the line of `link` is the first that can be seen, and returns its height. The
    /// empty line above it is far taller than the distance from the edge aimed for.
    @MainActor
    private func scroll(_ app: XCUIApplication, until link: XCUIElement, edge: CGFloat) -> CGFloat {
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        let window = app.windows.firstMatch
        let target = edge + 12
        for _ in 0..<25 {
            let distance = link.frame.minY - target
            // The system ignores a drag of about 10 pt or less, so closer than that cannot be reached.
            if abs(distance) <= 11 { break }
            let step = min(max(distance, -250), 250)
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: step > 0 ? 0.75 : 0.35))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -step)),
                       withVelocity: .slow, thenHoldForDuration: 0.5)
        }
        print("back swipe FOLD edge \(edge), line at \(link.frame.minY)")
        XCTAssertLessThan(abs(link.frame.minY - target), 12, "Could not bring the line to the top")
        attach("before")
        return link.frame.minY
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
            if Date().timeIntervalSince(began) > 15 { return XCTFail("Waited 15 s for \(what)") }
            Thread.sleep(forTimeInterval: 0.3)
        }
    }

    /// Every display, since the unfolded phone draws the app on the second one.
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
