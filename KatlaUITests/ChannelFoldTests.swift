import XCTest

/// The list switch on the open phone, and folding in a channel. The folding is done by
/// `ci/run.sh folds`, which these tests ask through files; without it they are skipped.
final class ChannelFoldTests: ListSwitchCase {
    private var folder = ""
    private var asked = 0

    private func start(_ arguments: [String]) throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        self.folder = folder
        launch(arguments)
        // The test before may have left the phone open.
        waitUntilClosed(app)
    }

    private var window: XCUIElement { app.windows.firstMatch }
    private var picker: XCUIElement { app.segmentedControls.firstMatch }
    private func segment(_ name: String) -> XCUIElement { picker.buttons[name] }

    /// Listeler and search stand beside the picker.
    private func assertOneLine() {
        for button in [lists, app.buttons["Ara"].firstMatch] {
            XCTAssertEqual(button.frame.midY, picker.frame.midY, accuracy: 4, "A second line at the usual size")
            XCTAssertGreaterThan(button.frame.minX, picker.frame.maxX - 1)
        }
    }

    private func assertChosen(_ name: String?, channel: String? = nil) {
        for other in tabs {
            XCTAssertEqual(segment(other).isSelected, other == name, other)
        }
        XCTAssertEqual(lists.isSelected, channel != nil)
        XCTAssertEqual(lists.value as? String ?? "", channel ?? "")
    }

    func testAPinnedChannelIsTwoTapsAndGundemOneWhenOpen() throws {
        try start(["-pinned"])
        ask("open")
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
        assertOneLine()
        assertChosen("gündem")
        for name in tabs {
            tap(segment(name))
            taps = 0
            choose("#bilim")
            XCTAssertEqual(taps, 2, "A channel from \(name)")
            XCTAssertTrue(row("trende cam kenarı").waitForExistence(timeout: 30))
            assertChosen(nil, channel: "#bilim")
            taps = 0
            tap(segment("gündem"))
            XCTAssertEqual(taps, 1)
            XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
            assertChosen("gündem")
        }
        choose("#spor")
        taps = 0
        choose("#teknoloji")
        XCTAssertEqual(taps, 2)
        attach("channel-open")
        tap(lists)
        // Downwards from the button, so the first pinned channel is at the top.
        let items = pinned + ["Tüm kanallar", "Sabitlemeyi kaldır", "Kaydedilenler", "Ayarlar"]
        XCTAssertEqual(menuOrder(items), items)
        attach("channel-menu-open")
        closeMenu()

        // Without pins.
        app.terminate()
        app.launchArguments = ["-sample"]
        app.launch()
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 60))
        tap(lists)
        let few = ["Tüm kanallar", "Kaydedilenler", "Ayarlar"]
        XCTAssertEqual(menuOrder(few + ["#spor", "Sabitle"]), few)
        attach("list-menu-open")
        closeMenu()
        tap(segment("debe"))
        taps = 0
        tap(segment("gündem"))
        XCTAssertEqual(taps, 1)

        // Upright, one column: a channel's name is the title again, over the bar at the bottom.
        app.terminate()
        app.launchArguments = ["-sample", "-pinned", "-channel", "teknoloji"]
        app.launch()
        XCTAssertTrue(row("klavyenin arasına giren kırıntı").waitForExistence(timeout: 60))
        ask("turn")
        XCTAssertTrue(app.navigationBars.staticTexts["#teknoloji"].waitForExistence(timeout: 10), "No name as the title")
        XCTAssertGreaterThan(lists.frame.minY, window.frame.height / 2, "Listeler is not in the bottom bar")
        XCTAssertLessThan(app.buttons["Ara"].firstMatch.frame.maxY, window.frame.height / 4, "Search is not at the top")
        XCTAssertEqual(lists.label, "Listeler, #teknoloji")
        attach("channel-portrait")
        // The screen of all channels, upright and then open.
        tap(lists)
        tap(app.buttons["Tüm kanallar"])
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "channel:#spor").firstMatch
            .waitForExistence(timeout: 30), "No channel screen")
        attach("channels-portrait")
        ask("upright")
        attach("channels-open")
        ask("close")
    }

    func testFoldingInAChannelKeepsTheListAndThePlace() throws {
        try start(["-pinned", "-channel", "edebiyat"])
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
        let bar = app.navigationBars.staticTexts["#edebiyat"]
        XCTAssertTrue(bar.exists, "Closed, the name is the title")
        // Open it is a line under the picker.
        let line = app.staticTexts["#edebiyat"].firstMatch
        ask("open")
        XCTAssertTrue(line.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(line.frame.minY, picker.frame.maxY - 1)
        XCTAssertLessThan(line.frame.maxY, row("satrançta vezir feda etmenin verdiği o tarifsiz ve kısa süren mutluluk").frame.minY + 1)
        ask("close")
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "Closed again, the name is the title")

        Thread.sleep(forTimeInterval: 1)
        drag(from: 0.7, by: -0.16)
        let first = firstRow(under: app.navigationBars.firstMatch.frame.maxY)
        XCTAssertNotEqual(first, "topic:satrançta vezir feda etmenin verdiği o tarifsiz ve kısa süren mutluluk")
        row("kütüphanede uyuyakalmak").tap()
        // The line that starts with a link says where the app keeps the place.
        let link = app.links["okuma salonu"].firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        for _ in 0..<25 {
            let distance = link.frame.minY - 36
            // The system ignores a drag of about 10 pt or less, so closer than that cannot be reached.
            if abs(distance) <= 11 { break }
            let step = min(max(distance, -250), 250)
            drag(from: step > 0 ? 0.75 : 0.35, by: -step / window.frame.height)
        }
        let top = link.frame.minY

        for round in 1...rounds(3) {
            ask("open")
            wait("the line to come back, open") { abs(link.frame.minY - top) <= 2 }
            XCTAssertTrue(line.exists, "The channel is gone")
            wait("the first row to be \(first)") { firstRow(under: line.frame.maxY) == first }
            if round == 1 { attach("channel-fold-open") }
            ask("close")
            wait("the line to come back, closed") { abs(link.frame.minY - top) <= 2 }
            print("back swipe CHANNEL FOLD \(round): line at \(link.frame.minY), was \(top), first row \(first)")
        }
        let from = window.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                   withVelocity: .default, thenHoldForDuration: 0)
        XCTAssertTrue(bar.waitForExistence(timeout: 10), "Not back on the channel")
        sleep(3)
        print("DUMP end: bar \(app.navigationBars.firstMatch.frame)")
        for r in app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "topic:")).allElementsBoundByIndex.prefix(6) { print("DUMP   \(r.identifier) \(r.frame)") }
        wait("the first row to be \(first)") { firstRow(under: app.navigationBars.firstMatch.frame.maxY) == first }
    }

    private func drag(from height: CGFloat, by part: CGFloat) {
        let start = window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height))
        start.press(forDuration: 0.05,
                    thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height + part)),
                    withVelocity: .slow, thenHoldForDuration: 0.5)
    }

    /// Asks `ci/run.sh folds` for a pose, waits for its answer and for the window to have it.
    private func ask(_ pose: String) {
        asked += 1
        let file = "channel-\(Int(Date().timeIntervalSince1970))-\(asked)"
        let width = window.frame.width
        FileManager.default.createFile(atPath: "\(folder)/ask-\(file)", contents: Data(pose.utf8))
        let done = "\(folder)/done-\(file)"
        let began = Date()
        while !FileManager.default.fileExists(atPath: done) {
            XCTAssertLessThan(Date().timeIntervalSince(began), 400, "The script did not answer")
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertEqual(try? String(contentsOfFile: done, encoding: .utf8), "ok\n", "The phone did not \(pose)")
        wait("the new width") { window.frame.width != width }
        Thread.sleep(forTimeInterval: 1)
    }

    private func wait(_ what: String, until condition: () -> Bool) {
        let began = Date()
        while !condition() {
            if Date().timeIntervalSince(began) > 15 { return XCTFail("Waited 15 s for \(what)") }
            Thread.sleep(forTimeInterval: 0.3)
        }
    }
}
