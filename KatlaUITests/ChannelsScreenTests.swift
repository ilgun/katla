import XCTest

/// The screen Kanallar with its pins and Sırala, on the closed phone; one test opens it.
/// `-channels` opens it at launch.
final class ChannelsScreenTests: XCTestCase {
    private let hint = "Sık okuduklarını sabitle, listeler menüsünde hep yanında olsun."
    private var rounds: Int { ProcessInfo.processInfo.environment["ROUNDS"].flatMap(Int.init) ?? 1 }

    @MainActor
    private func launch(_ arguments: [String]) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-sample", "-channels"] + arguments
        app.launch()
        waitUntilClosed(app)
        return app
    }

    @MainActor
    private func row(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "channel:\(name)").firstMatch
    }

    @MainActor
    private func pin(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(identifier: "pin:\(name)").firstMatch
    }

    @MainActor
    func testPinningKeepsTheRowsBelowStill() {
        // The eight of the design, which all but fit on the screen.
        var app = launch([])
        XCTAssertTrue(row("#yemek-içmek", in: app).waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts[hint].exists)
        XCTAssertFalse(app.buttons["Sırala"].exists)
        XCTAssertFalse(app.staticTexts["diğer kanallar"].exists)
        attach(app, "channels-none")
        tapPin("#spor", keeping: nil, in: app)
        XCTAssertTrue(app.staticTexts["sabitlenenler"].exists)
        XCTAssertTrue(app.staticTexts["diğer kanallar"].exists)
        XCTAssertFalse(app.staticTexts[hint].exists)
        XCTAssertFalse(app.buttons["Sırala"].exists, "There is one pin")
        XCTAssertEqual(pin("#spor", in: app).label, "Sabitlemeyi kaldır, #spor")
        tapPin("#teknoloji", keeping: nil, in: app)
        XCTAssertTrue(app.buttons["Sırala"].waitForExistence(timeout: 10))
        tapPin("#bilim", keeping: nil, in: app)
        assertOrder(["#spor", "#teknoloji", "#bilim", "#edebiyat"], in: app)
        attach(app, "channels")

        // As many as the site has: the first pin at the very top, a further one, one let go
        // further down, and the last one.
        app.terminate()
        app = launch(["-state", "channels-long"])
        XCTAssertTrue(row("#spor", in: app).waitForExistence(timeout: 30))
        tapPin("#edebiyat", keeping: "#ilişkiler", in: app)
        tapPin("#seyahat", keeping: "#siyaset", in: app)
        tapPin("#siyaset", keeping: "#spor", in: app)
        let top = row("#seyahat", in: app).frame.minY
        drag(app, by: -60)
        XCTAssertLessThan(row("#seyahat", in: app).frame.minY, top - 30, "The list did not scroll")
        tapPin("#seyahat", keeping: "#siyaset", in: app)
        XCTAssertEqual(pin("#seyahat", in: app).label, "Sabitle, #seyahat")
        attach(app, "channels-unpinned-scrolled")
        // The lowest row there is, with the one below it off the screen.
        let window = app.windows.firstMatch.frame
        let names = ["#teknoloji", "#yemek-içmek"] + (1...9).map { "#zz-deneme-0\($0)" }
        guard let lowest = names.lastIndex(where: { row($0, in: app).frame.midY < window.maxY - 60 }),
              lowest + 1 < names.count
        else { return XCTFail("No row near the bottom") }
        tapPin(names[lowest], keeping: names[lowest + 1], in: app)
        // With the last pin gone, the labels go and the sentence comes back.
        app.terminate()
        app = launch(["-state", "channels-long"])
        XCTAssertTrue(row("#spor", in: app).waitForExistence(timeout: 30))
        tapPin("#edebiyat", keeping: "#ilişkiler", in: app)
        // Here the content above is not enough to make up for two labels, so the rows close up.
        tapPin("#edebiyat", keeping: nil, in: app)
        XCTAssertFalse(app.staticTexts["sabitlenenler"].exists)
        XCTAssertTrue(app.staticTexts[hint].exists)
    }

    /// Taps a pin and holds the row below against where it was.
    @MainActor
    private func tapPin(_ name: String, keeping below: String?, in app: XCUIApplication) {
        let next = below.map { row($0, in: app) }
        let before = next?.frame
        pin(name, in: app).tap()
        // Past the animation, and the time in which a second tap is ignored.
        Thread.sleep(forTimeInterval: 1.5)
        if let next, let before {
            print("back swipe CHANNELS \(name): \(below ?? "") was \(before.minY), is \(next.frame.minY)")
            XCTAssertEqual(next.frame.minY, before.minY, accuracy: 1, "\(below ?? "") moved when \(name) was tapped")
        }
    }

    @MainActor
    func testThePinsAreSortedAndKept() {
        var app = launch(["-pinned"])
        let sort = app.buttons["Sırala"]
        XCTAssertTrue(sort.waitForExistence(timeout: 30))
        let before = [row("#spor", in: app).frame, sort.frame]
        sort.tap()
        XCTAssertTrue(app.buttons["Bitti"].waitForExistence(timeout: 10))
        let sorting = [row("#spor", in: app).frame, app.buttons["Bitti"].frame]
        print("back swipe CHANNELS before Sırala \(before), after \(sorting)")
        for (old, new) in zip(before, sorting) {
            XCTAssertEqual(new.minY, old.minY, accuracy: 1, "Sırala moved the rows or its own word")
        }
        XCTAssertEqual(sorting[1].maxX, before[1].maxX, accuracy: 1, "Bitti does not end where Sırala did")
        XCTAssertFalse(row("#siyaset", in: app).exists, "Only the pinned ones are put in order")
        XCTAssertFalse(pin("#spor", in: app).exists)
        attach(app, "channels-order")

        let last = row("#yemek-içmek", in: app).frame
        let first = row("#spor", in: app).frame
        let window = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
        // The handle is where the pin was, at the right end of the row.
        let handle = window.withOffset(CGVector(dx: last.maxX - 16, dy: last.midY))
        // Let go over the title, far above the list. The system's drag and drop does not take that and
        // lets the channel jump back; the list itself does take it.
        let title = window.withOffset(CGVector(dx: last.maxX - 16, dy: first.minY - 90))
        for attempt in 1...3 {
            handle.press(forDuration: 0.5, thenDragTo: title, withVelocity: .slow, thenHoldForDuration: 1)
            Thread.sleep(forTimeInterval: 1)
            if row("#yemek-içmek", in: app).frame.minY < row("#spor", in: app).frame.minY { break }
            // UI tests switch accessibility on, and its loader replaces the handles of rows that are new
            // on the screen, also the one the finger holds. Without accessibility it does not run.
            print("back swipe CHANNELS drag \(attempt) was given up")
        }
        attach(app, "channels-order-dragged")
        let order = ["#yemek-içmek", "#spor", "#teknoloji", "#bilim", "#edebiyat"]
        assertOrder(order, in: app)
        app.buttons["Bitti"].tap()
        XCTAssertTrue(sort.waitForExistence(timeout: 10))
        assertOrder(order, in: app)

        app.terminate()
        app = launch(["-keep"])
        XCTAssertTrue(row("#siyaset", in: app).waitForExistence(timeout: 30))
        assertOrder(order, in: app)

        app.terminate()
        app = launch(["-keep", "-state", "channels-failed"])
        XCTAssertTrue(app.staticTexts["Kanallar açılamadı"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label ENDSWITH %@", "Sabitlediklerin çalışır.")).firstMatch.exists)
        XCTAssertTrue(app.buttons["Tekrar dene"].exists)
        XCTAssertFalse(sort.exists)
        assertOrder(order, in: app)
        attach(app, "channels-failed")
        row("#teknoloji", in: app).tap()
        XCTAssertTrue(app.staticTexts["Kanallar açılamadı"].waitForNonExistence(timeout: 10), "The pin did not open")
    }

    @MainActor
    func testSwipingBackFromARowOpensNothing() {
        for round in 1...rounds {
            for isSorting in [false, true] {
                let app = launch(["-pinned"])
                let channel = row("#teknoloji", in: app)
                XCTAssertTrue(channel.waitForExistence(timeout: 30))
                if isSorting {
                    app.buttons["Sırala"].tap()
                    XCTAssertTrue(app.buttons["Bitti"].waitForExistence(timeout: 10))
                } else {
                    // One swipe too many, the other way: still here, and nothing opened.
                    swipe(channel, from: 0.8, by: -200)
                    Thread.sleep(forTimeInterval: 2)
                    XCTAssertTrue(channel.exists && channel.isHittable, "A swipe to the left opened the channel")
                }
                Thread.sleep(forTimeInterval: 1)
                swipe(channel, from: 0.3, by: 270)
                XCTAssertTrue(channel.waitForNonExistence(timeout: 10), "The swipe did not go back")
                // The list the reader came from, and not the channel's.
                XCTAssertTrue(app.staticTexts.matching(identifier: "topic:formula 1").firstMatch
                    .waitForExistence(timeout: 10), "Another list is on screen")
                XCTAssertFalse(app.buttons["Sonraki başlık"].exists)
                print("back swipe CHANNELS \(round), sorting \(isSorting): went back")
                app.terminate()
            }
        }
    }

    @MainActor
    func testLoadingFailedAndAccessibilitySize() {
        var app = launch(["-state", "channels-loading"])
        XCTAssertTrue(app.staticTexts["Yükleniyor"].waitForExistence(timeout: 30))
        attach(app, "channels-loading")

        app.terminate()
        app = launch(["-state", "channels-failed"])
        XCTAssertTrue(app.staticTexts["Kanallar açılamadı"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "Sabitlediklerin")).firstMatch.exists)
        attach(app, "channels-failed-without-pins")

        app.terminate()
        app = launch(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        let channel = row("#bilim", in: app)
        XCTAssertTrue(channel.waitForExistence(timeout: 30))
        XCTAssertGreaterThanOrEqual(pin("#bilim", in: app).frame.minY, channel.frame.maxY - 1, "The pin is not below")
        attach(app, "ax-channels")
    }

    /// Open, the screen takes the list's column; a fold keeps it, what it holds and its place.
    @MainActor
    func testOpenAndFolded() throws {
        guard let folder = ProcessInfo.processInfo.environment["FOLD_DIR"] else {
            throw XCTSkip("Run by ci/run.sh folds, which can fold the phone")
        }
        let app = launch(["-pinned", "-open-first", "-UIPreferredContentSizeCategoryName",
                          "UICTContentSizeCategoryXXXL"])
        // The topic the app opens first lies over the screen until the reader goes back from it.
        XCTAssertTrue(app.buttons["Sonraki başlık"].firstMatch.waitForExistence(timeout: 30))
        swipe(app.scrollViews.firstMatch, from: 0.3, by: 270)
        let channel = row("#spor", in: app)
        XCTAssertTrue(channel.waitForExistence(timeout: 30))
        drag(app, by: -150)
        let scrolled = row("#teknoloji", in: app).frame.minY
        let width = app.windows.firstMatch.frame.width
        ask("open", in: folder)
        XCTAssertTrue(wait { app.windows.firstMatch.frame.width != width })
        XCTAssertTrue(channel.waitForExistence(timeout: 10), "The fold closed the screen")
        Thread.sleep(forTimeInterval: 2)
        attachAll("channels-open-scrolled")
        app.buttons["Sırala"].firstMatch.exists ? () : drag(app, by: 300, x: 0.15)
        app.buttons["Sırala"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Bitti"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)
        attachAll("channels-order-open")
        ask("close", in: folder)
        XCTAssertTrue(wait { app.windows.firstMatch.frame.width == width })
        XCTAssertTrue(app.buttons["Bitti"].waitForExistence(timeout: 10), "The fold ended the sorting")
        app.buttons["Bitti"].tap()
        XCTAssertTrue(channel.waitForExistence(timeout: 10))

        // The place, through a fold each way.
        drag(app, by: -150)
        let place = row("#teknoloji", in: app).frame.minY
        print("back swipe CHANNELS scrolled to \(scrolled), then \(place)")
        for _ in 0..<(ProcessInfo.processInfo.environment["ROUNDS"].flatMap(Int.init) ?? 3) {
            ask("open", in: folder)
            XCTAssertTrue(wait { app.windows.firstMatch.frame.width != width })
            ask("close", in: folder)
            XCTAssertTrue(wait { app.windows.firstMatch.frame.width == width })
            XCTAssertTrue(wait { abs(self.row("#teknoloji", in: app).frame.minY - place) <= 8 },
                          "Lost the place: \(row("#teknoloji", in: app).frame.minY), was \(place)")
        }
    }

    @MainActor
    private func ask(_ pose: String, in folder: String) {
        let name = "\(pose)-\(UUID().uuidString)"
        FileManager.default.createFile(atPath: "\(folder)/ask-\(name)", contents: Data(pose.utf8))
        let done = "\(folder)/done-\(name)"
        XCTAssertTrue(wait(400) { FileManager.default.fileExists(atPath: done) }, "The script did not answer")
        XCTAssertEqual(try? String(contentsOfFile: done, encoding: .utf8), "ok\n", "The phone did not \(pose)")
    }

    @MainActor
    private func wait(_ seconds: TimeInterval = 20, until condition: () -> Bool) -> Bool {
        let end = Date(timeIntervalSinceNow: seconds)
        while !condition() {
            if Date() > end { return false }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return true
    }

    /// From a point of the element, without resting first, as a back swipe must.
    @MainActor
    private func swipe(_ element: XCUIElement, from x: CGFloat, by distance: CGFloat) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5))
        start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: distance, dy: 0)),
                    withVelocity: .default, thenHoldForDuration: 0)
    }

    /// Held at the end, so that nothing keeps coasting.
    @MainActor
    private func drag(_ app: XCUIApplication, by distance: CGFloat, x: CGFloat = 0.3) {
        let from = app.windows.firstMatch.coordinate(
            withNormalizedOffset: CGVector(dx: x, dy: distance < 0 ? 0.75 : 0.35))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: distance)),
                   withVelocity: .slow, thenHoldForDuration: 0.5)
        Thread.sleep(forTimeInterval: 1)
    }

    @MainActor
    private func assertOrder(_ names: [String], in app: XCUIApplication) {
        let tops = names.map { row($0, in: app).frame.minY }
        XCTAssertEqual(tops, tops.sorted(), "Not in this order: \(names)")
    }

    @MainActor
    private func attach(_ app: XCUIApplication, _ name: String) {
        Thread.sleep(forTimeInterval: 1)
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// Every display, since the unfolded phone draws the app on the second one.
    @MainActor
    private func attachAll(_ name: String) {
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let attachment = XCTAttachment(screenshot: screen.screenshot())
            attachment.name = "\(name)-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }
}
