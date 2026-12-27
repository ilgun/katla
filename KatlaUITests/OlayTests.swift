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

/// The fourth list and its dot in the bars, closed and open.
final class OlayFoldTests: XCTestCase {
    @MainActor
    func testTheFourthListAndItsDot() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-account", "signed-in"]
        app.launch()
        waitUntilClosed(app)
        XCTAssertTrue(app.staticTexts.matching(identifier: "topic:formula 1").firstMatch.waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 2)
        attach("closed-dot")
        print("PROBE closed \(app.buttons.allElementsBoundByIndex.map { "\($0.label) \($0.frame)" })")
        fold("open", app, "olay-open", in: folder)
        Thread.sleep(forTimeInterval: 2)
        attach("open-dot")
        print("PROBE open \(app.segmentedControls.firstMatch.frame) \(app.segmentedControls.buttons.allElementsBoundByIndex.map { "\($0.label) \($0.frame)" })")
        app.segmentedControls.buttons.element(boundBy: 3).tap()
        Thread.sleep(forTimeInterval: 2)
        attach("open-olay")
        fold("close", app, "olay-close", in: folder)
        Thread.sleep(forTimeInterval: 2)
        attach("closed-olay")
        print("PROBE closed-olay \(app.buttons.allElementsBoundByIndex.map { "\($0.label) \($0.frame)" })")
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
