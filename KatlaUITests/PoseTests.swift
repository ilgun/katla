import XCTest

/// Portrait, book and table. The phone is posed by `ci/run.sh folds`, asked through files.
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
        app.launchArguments = arguments + ["-fold-live"]
        // A test that failed may have left the phone turned, and closed it would be a wide window.
        ask("upright")
        app.launch()
        waitUntilClosed(app)
    }

    /// Asks for a pose and waits until the app's window, or its fold, shows it.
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
    private var fold: CGRect? {
        let element = app.otherElements["fold"].firstMatch
        return element.exists ? element.frame : nil
    }

    @MainActor private func open() { pose("open") { window.frame.width > 600 } }
    @MainActor private func turn() { pose("turn") { isTall } }
    @MainActor private func upright() { pose("upright") { isWide } }
    @MainActor private func half() { bend("half", folded: true) }
    @MainActor private func flat() { bend("flat", folded: false) }

    /// Half folds or flattens the phone and waits for Katla to show it. hinge says of itself, in
    /// `set_angle` (v0.4.1): "On a busy machine CoreMotion can leave a process without updates
    /// although the hinge moved, however long it waits. A second process sees the angle, so it gets
    /// one try more." Katla reads the same source and can be the process left out. So when the
    /// system tells the app nothing, the phone is moved back and asked again; when the system tells
    /// it and Katla shows nothing, that is a fault in Katla.
    private func bend(_ name: String, folded: Bool) {
        for attempt in 1...3 {
            ask(name)
            let end = Date(timeIntervalSinceNow: 15)
            while (fold != nil) != folded, Date() < end { Thread.sleep(forTimeInterval: 0.5) }
            if (fold != nil) == folded {
                Thread.sleep(forTimeInterval: 1)
                return
            }
            let told = app.descendants(matching: .any)["fold-live"].firstMatch.label
            // The system may have told the app just now, and on a busy Mac one look takes a second or
            // more: Katla gets 5 s from here before it is said to ignore the fold.
            if (told != "none") == folded {
                let last = Date(timeIntervalSinceNow: 5)
                while (fold != nil) != folded, Date() < last { Thread.sleep(forTimeInterval: 0.5) }
                if (fold != nil) == folded { return }
            }
            ask("angle")
            let angle = (try? String(contentsOfFile: "\(folder)/angle", encoding: .utf8)) ?? "?"
            print("back swipe POSE \(name), try \(attempt): not shown; hinge reads \(angle.trimmingCharacters(in: .newlines)), fold-live \(told), fold \(fold.map { "\($0)" } ?? "none")")
            if (told != "none") == folded {
                XCTFail("Katla ignores a fold the system reports: fold-live \(told) after \(name)")
                return
            }
            if attempt < 3 { ask(folded ? "flat" : "half") }
        }
        XCTFail("The system told the app nothing of \(name) in 3 tries")
    }
    @MainActor private func close() { pose("close") { window.frame.width < 600 } }

    /// Flat, the way the phone opens, and closed, as the other tests expect to find it.
    private func putBack() {
        flat()
        upright()
        close()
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
        for (name, step) in [("open", open), ("turn", turn), ("half", half), ("flat", flat),
                             ("upright", upright), ("half", half), ("flat", flat), ("close", close)] {
            step()
            wait("the line to come back after \(name)") { abs(link.frame.minY - readableTop - below) <= 4 }
            print("back swipe POSE \(name): \(link.frame.minY - readableTop) below the top, was \(below)")
        }
    }

    @MainActor
    func testOneColumnInPortraitAndTheTableButtons() throws {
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
        openLongTopic()

        half()
        let onward = app.buttons["sonraki ekran"]
        let back = app.buttons["önceki ekran"]
        XCTAssertTrue(onward.waitForExistence(timeout: 10))
        XCTAssertFalse(back.isEnabled, "At the top already")
        attach("table")
        // A link in the larger text still opens. One near the top: larger lines put others under the fold.
        let near = app.links["rafların arası"].firstMatch
        XCTAssertTrue(near.isHittable)
        near.tap()
        wait("the link to open") { !near.isHittable }
        Thread.sleep(forTimeInterval: 1)
        swipeBack()
        wait("the topic to come back") { near.exists && near.isHittable }
        let line = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "kütüphanede")).firstMatch
        let before = link.frame.minY
        let visible = fold!.minY - app.navigationBars.firstMatch.frame.maxY
        onward.tap()
        Thread.sleep(forTimeInterval: 1)
        let moved = before - link.frame.minY
        print("back swipe POSE a screen on: moved \(moved) of \(visible) visible \(line.exists)")
        // A line of the table's entries is 35 points.
        XCTAssertEqual(moved, visible - 35, accuracy: 2, "A screen less one line")
        back.tap()
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(link.frame.minY, before, accuracy: 2, "Back where it was")
        XCTAssertFalse(back.isEnabled)
        var presses = 0
        while onward.isEnabled, presses < 30 {
            onward.tap()
            Thread.sleep(forTimeInterval: 0.3)
            presses += 1
        }
        XCTAssertFalse(onward.isEnabled, "No end")
        XCTAssertTrue(back.isEnabled)
        // And an entry's menu.
        let menu = app.buttons.matching(identifier: "Entry menüsü").allElementsBoundByIndex.first(where: \.isHittable)
        XCTAssertNotNil(menu)
        menu?.tap()
        XCTAssertTrue(app.buttons["Şikâyet et"].waitForExistence(timeout: 10), "The entry menu did not open")
        app.buttons["Şikâyet et"].tap()
        XCTAssertTrue(app.buttons["Kapat"].waitForExistence(timeout: 10))
        app.buttons["Kapat"].tap()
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

        first.tap()
        half()
        let next = app.buttons["next:sabah vapurunda çay içmek"]
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        next.tap()
        XCTAssertTrue(app.navigationBars.staticTexts["sabah vapurunda çay içmek"].waitForExistence(timeout: 10),
                      "The topic picked under the fold is not shown")
        Thread.sleep(forTimeInterval: 1)
        swipeBack()
        XCTAssertTrue(other.waitForExistence(timeout: 10) && other.isHittable, "One swipe did not reach the list")
        putBack()
    }

    @MainActor
    func testNothingTappableSitsOnTheFold() throws {
        try launch(["-sample", "-saved", "-pinned"])
        open()
        // Table first, while one column; then the book.
        turn()
        half()
        for name in ["table", "book"] {
            if name == "book" {
                flat()
                upright()
                half()
            }
            tour(name)
        }
        putBack()
    }

    /// Every screen in turn, holding each control against the fold.
    @MainActor
    private func tour(_ pose: String) {
        let row = app.staticTexts.matching(identifier: "topic:katlanan telefonla kitap okumak").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        check(pose, "list")
        row.tap()
        XCTAssertTrue(app.buttons["Entry menüsü"].firstMatch.waitForExistence(timeout: 10))
        check(pose, "topic")
        if pose == "book" { attach("book") }

        app.buttons["Sayfaya git"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Kapat"].waitForExistence(timeout: 10))
        check(pose, "page sheet")
        app.buttons["Kapat"].tap()
        app.buttons["Entry menüsü"].firstMatch.tap()
        app.buttons["Şikâyet et"].tap()
        XCTAssertTrue(app.buttons["Gönder"].waitForExistence(timeout: 10))
        check(pose, "report")
        app.buttons["Kapat"].tap()
        app.buttons["Entry menüsü"].firstMatch.tap()
        app.buttons["Yazarı engelle"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10))
        check(pose, "alert")
        app.alerts.buttons["Vazgeç"].tap()

        app.buttons["ornek yazar"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Engelle"].waitForExistence(timeout: 10))
        check(pose, "author")
        swipeBack()

        menu("Ayarlar")
        XCTAssertTrue(app.switches["Sistem boyutunu kullan"].waitForExistence(timeout: 10))
        check(pose, "settings")
        app.buttons["Engellenen yazarlar"].tap()
        check(pose, "blocked")
        swipeBack(times: 2, inList: true)
        menu("Kaydedilenler")
        XCTAssertTrue(app.buttons["saved:komşudan gelen piyano sesi"].waitForExistence(timeout: 10))
        check(pose, "saved")
        swipeBack(inList: true)
        // In one column the topic is still over the list.
        if !isWide { swipeBack() }
        let search = app.buttons["Ara"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "Not back on the list")
        search.tap()
        let field = app.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        // Sent, so the keyboard goes: it is the system's, and what lies behind it cannot be pressed.
        field.typeText("kitap\n")
        XCTAssertTrue(app.buttons["author:kitap kurdu"].waitForExistence(timeout: 10))
        check(pose, "search")
        // Beside the topic the search has no bar; its own button leaves it.
        if isWide {
            app.buttons["Aramayı temizle"].tap()
            app.buttons["Aramayı kapat"].tap()
        } else {
            swipeBack()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Not back on the list")

        // A channel's list, picked from Listeler.
        let lists = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Listeler")).firstMatch
        lists.tap()
        XCTAssertTrue(app.buttons["#edebiyat"].waitForExistence(timeout: 10), "No pinned channel in the menu")
        check(pose, "list menu")
        app.buttons["#edebiyat"].tap()
        XCTAssertTrue(app.staticTexts["#edebiyat"].firstMatch.waitForExistence(timeout: 10))
        check(pose, "channel")
        attach("channel-\(pose)")
        // And back, for the next pose. The tab is a segment or a toolbar item.
        let segment = app.segmentedControls.buttons["gündem"]
        let item = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN %@", "gündem",
            [XCUIElement.ElementType.button, .switch, .toggle].map(\.rawValue))).firstMatch
        (segment.exists ? segment : item).tap()
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Not back on gündem")
    }

    /// Bars, buttons and fields may not touch the fold at all. A row or a link in what scrolls
    /// may pass under it, but not where it would be pressed.
    @MainActor
    private func check(_ pose: String, _ screen: String) {
        Thread.sleep(forTimeInterval: 1)
        guard let fold else { return XCTFail("No fold in the \(pose) pose") }
        let isTable = fold.width > fold.height
        // On a table nothing that scrolls may reach the fold at all.
        if isTable {
            for query in [app.scrollViews, app.collectionViews] {
                for area in query.allElementsBoundByIndex where area.exists && area.frame.minY < fold.minY {
                    XCTAssertLessThanOrEqual(area.frame.maxY, fold.minY + 1,
                                             "\(pose), \(screen): what scrolls reaches the fold: \(area.debugDescription.prefix(900))")
                }
            }
        }
        var checked = 0
        for query in [app.buttons, app.switches, app.sliders, app.textFields, app.links, app.cells] {
            for element in query.allElementsBoundByIndex where element.isHittable {
                var frame = element.frame
                // A row cut off by the end of what scrolls is only there as far as that end.
                if isTable, frame.minY < fold.minY { frame.size.height = min(frame.height, fold.minY - frame.minY) }
                XCTAssertTrue(frame.intersection(fold).isEmpty,
                              "\(pose), \(screen): \(element.label) at \(element.frame) sits on the fold \(fold)")
                checked += 1
            }
        }
        XCTAssertGreaterThan(checked, 0, "\(pose), \(screen): nothing was checked")
        print("back swipe POSE \(pose) \(screen): \(checked) controls clear of \(fold)")
    }

    @MainActor
    private func menu(_ item: String) {
        // The system names its own overflow button, not always the same way.
        let more = app.buttons.matching(NSPredicate(format: "label IN %@", ["Daha Fazla", "Fazlası"])).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 10), "No overflow menu")
        more.tap()
        let button = app.buttons[item]
        XCTAssertTrue(button.waitForExistence(timeout: 10), "\(item) is missing")
        button.tap()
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

    @MainActor
    /// Open and wide, the panels are in the list's column and pushed pages in the other.
    private func swipeBack(times: Int = 1, inList: Bool = false) {
        for _ in 0..<times {
            let from = window.coordinate(withNormalizedOffset: CGVector(dx: !isWide ? 0.2 : inList ? 0.1 : 0.6, dy: 0.3))
            // Not resting first: the system never goes back from a finger that does.
            from.press(forDuration: 0, thenDragTo: from.withOffset(CGVector(dx: 270, dy: 0)),
                       withVelocity: .default, thenHoldForDuration: 0)
            Thread.sleep(forTimeInterval: 1)
        }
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
