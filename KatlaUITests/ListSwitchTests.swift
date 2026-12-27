import XCTest

/// The list switch and a channel's list on the closed phone.
final class ListSwitchTests: ListSwitchCase {
    private func start(_ arguments: [String]) {
        launch(arguments)
        waitUntilClosed(app)
    }

    /// The tabs are toolbar items, and say which one is chosen.
    private func tab(_ name: String) -> XCUIElement {
        let types = [XCUIElement.ElementType.button, .switch, .toggle].map(\.rawValue)
        return app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ AND elementType IN %@", name, types))
            .firstMatch
    }

    private func assertChosen(_ name: String, channel: String? = nil, _ when: String) {
        for other in tabs {
            XCTAssertEqual(tab(other).isSelected, other == name && channel == nil, "\(other), \(when)")
        }
        // A menu in a bar passes on neither a trait nor a value: its name says the channel.
        XCTAssertEqual(lists.label, channel.map { "Listeler, \($0)" } ?? "Listeler", when)
    }

    func testAPinnedChannelIsTwoTapsAndGundemOne() {
        start(["-pinned"])
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
        assertChosen("gündem", "at the start")
        let frame = lists.frame

        for name in tabs {
            tap(tab(name))
            taps = 0
            choose("#bilim")
            XCTAssertEqual(taps, 2, "A channel from \(name)")
            XCTAssertTrue(row("trende cam kenarı").waitForExistence(timeout: 30))
            XCTAssertTrue(app.staticTexts["#bilim"].exists, "No name as the title")
            assertChosen(name, channel: "#bilim", "in a channel after \(name)")
            XCTAssertEqual(lists.frame, frame, "Listeler moved or changed its size")
            taps = 0
            tap(tab("gündem"))
            XCTAssertEqual(taps, 1)
            XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
            assertChosen("gündem", "back on gündem")
        }

        tap(lists)
        // Upwards from the button: the first pinned channel is at the bottom, beside it.
        let items = pinned + ["Tüm kanallar", "Kaydedilenler", "Ayarlar"]
        XCTAssertEqual(menuOrder(items + ["Sabitle", "Sabitlemeyi kaldır"]), items.reversed())
        attach("list-menu-pinned")
        tap(app.buttons["#spor"])
        // Its second page comes by itself, since the last of the first is in sight.
        XCTAssertTrue(row("spor salonuna yazılıp gitmemek").waitForExistence(timeout: 30), "No second page")

        // From a channel to another one.
        taps = 0
        choose("#teknoloji")
        XCTAssertEqual(taps, 2)
        XCTAssertTrue(row("klavyenin arasına giren kırıntı").waitForExistence(timeout: 30))
        assertChosen("gündem", channel: "#teknoloji", "in the second channel")
        attach("channel")
        tap(lists)
        XCTAssertEqual(menuOrder(items + ["Sabitlemeyi kaldır"]),
                       (pinned + ["Tüm kanallar", "Sabitlemeyi kaldır", "Kaydedilenler", "Ayarlar"]).reversed())
        attach("channel-menu")
        tap(app.buttons["Tüm kanallar"])
        XCTAssertTrue(app.navigationBars["Kanallar"].waitForExistence(timeout: 10), "No channel screen")
    }

    /// Without pins, in a channel that is empty today: pinned and unpinned from the menu.
    func testAnEmptyChannelIsPinnedAndUnpinnedFromTheMenu() {
        start(["-channel", "seyahat"])
        XCTAssertTrue(app.staticTexts["Bugün başlık yok"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["Bu kanala bugün yazılmamış."].exists)
        attach("channel-empty")
        tap(lists)
        XCTAssertEqual(menuOrder(["#seyahat", "Tüm kanallar", "Sabitle", "Kaydedilenler", "Ayarlar"]),
                       ["Ayarlar", "Kaydedilenler", "Sabitle", "Tüm kanallar"])
        tap(app.buttons["Sabitle"])
        tap(lists)
        XCTAssertEqual(menuOrder(["#seyahat", "Tüm kanallar", "Sabitlemeyi kaldır"]),
                       ["Sabitlemeyi kaldır", "Tüm kanallar", "#seyahat"])
        tap(app.buttons["Sabitlemeyi kaldır"])
        tap(lists)
        XCTAssertEqual(menuOrder(["#seyahat", "Tüm kanallar", "Sabitle"]), ["Sabitle", "Tüm kanallar"])
        closeMenu()
        taps = 0
        tap(tab("gündem"))
        XCTAssertEqual(taps, 1)
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
        assertChosen("gündem", "without pins")
    }

    /// From a list to the screen Kanallar, a pin there, the channel, and the pin undone again.
    func testTheWholeWayFromTheListToAPinAndBack() {
        start([])
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
        tap(lists)
        tap(app.buttons["Tüm kanallar"])
        tap(app.buttons["pin:#spor"])
        // Past the pinned row's way up, during which a tap opens nothing.
        Thread.sleep(forTimeInterval: 1)
        tap(app.descendants(matching: .any).matching(identifier: "channel:#spor").firstMatch)
        XCTAssertTrue(row("halı sahada kaleye geçmek").waitForExistence(timeout: 30) || row("maç bitmeden stattan çıkmak").exists)
        XCTAssertTrue(app.staticTexts["#spor"].exists, "No name as the title")
        assertChosen("gündem", channel: "#spor", "opened from the channel screen")
        tap(lists)
        XCTAssertTrue(app.buttons["#spor"].waitForExistence(timeout: 30), "Not pinned in the menu")
        XCTAssertTrue(app.buttons["#spor"].isSelected, "No check mark")
        attach("walk-menu")
        tap(app.buttons["Sabitlemeyi kaldır"])
        tap(lists)
        XCTAssertEqual(menuOrder(["#spor", "Tüm kanallar", "Sabitle"]), ["Sabitle", "Tüm kanallar"])
    }

    /// The system's swipe from a topic that was opened from a channel, the list not moved.
    func testGoingBackToAChannelLeavesItsListWhereItWas() {
        start(["-channel", "edebiyat"])
        XCTAssertTrue(row("formula 1").waitForExistence(timeout: 30))
        let window = app.windows.firstMatch
        window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7)).press(
            forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)),
            withVelocity: .slow, thenHoldForDuration: 0.5)
        let title = "satrançta vezir feda etmenin verdiği o tarifsiz ve kısa süren mutluluk"
        let topic = row("bozuk şemsiyeyi atamamak")
        XCTAssertTrue(topic.waitForExistence(timeout: 10) && topic.isHittable)
        let before = topic.frame
        for round in 1...rounds(1) {
            topic.tap()
            let text = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "üç teli kırık")).firstMatch
            XCTAssertTrue(text.waitForExistence(timeout: 10))
            let start = text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            // Not resting first: the system never goes back from a finger that does.
            start.press(forDuration: 0, thenDragTo: start.withOffset(CGVector(dx: 270, dy: 0)),
                        withVelocity: .default, thenHoldForDuration: 0)
            XCTAssertTrue(text.waitForNonExistence(timeout: 10), "Swipe \(round) did not go back")
            XCTAssertTrue(topic.waitForExistence(timeout: 10))
            // A list that is sent somewhere after the swipe does it a moment later.
            Thread.sleep(forTimeInterval: 1)
            XCTAssertTrue(topic.isSelected, "The topic is not marked")
            XCTAssertEqual(topic.frame, before, "The list moved at swipe \(round)")
            print("back swipe CHANNEL \(round): \(topic.frame), was \(before)")
        }
        // It is marked in every list it is in.
        tap(tab("gündem"))
        XCTAssertTrue(row(title).waitForExistence(timeout: 30))
        XCTAssertTrue(row("bozuk şemsiyeyi atamamak").isSelected, "Not marked in gündem")
    }
}
