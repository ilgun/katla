import XCTest

extension XCTestCase {
    /// Every test starts on the closed phone. On a busy Mac the simulator can still be closing, or be
    /// left open by the test before, so ask for it where `ci/run.sh folds` can fold, and wait. An app
    /// that began on the open phone is started again: what it shows after a fold depends on that.
    @MainActor
    func waitUntilClosed(_ app: XCUIApplication) {
        let window = app.windows.firstMatch
        guard window.frame.width >= 600 else { return }
        if let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] {
            let name = "start-\(UUID().uuidString)"
            FileManager.default.createFile(atPath: "\(folder)/ask-\(name)", contents: Data("close".utf8))
            // As long as the script itself is patient with a fold.
            let end = Date(timeIntervalSinceNow: 400)
            while !FileManager.default.fileExists(atPath: "\(folder)/done-\(name)"), Date() < end {
                Thread.sleep(forTimeInterval: 0.5)
            }
        }
        let end = Date(timeIntervalSinceNow: 60)
        while window.frame.width >= 600, Date() < end { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertLessThan(window.frame.width, 600, "The phone is not closed")
        app.terminate()
        app.launch()
        XCTAssertLessThan(window.frame.width, 600, "The phone is not closed")
    }
}
