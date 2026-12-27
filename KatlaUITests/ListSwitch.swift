import XCTest

/// The list switch and a channel's list, looked at the same way on the closed and the open phone.
/// Every tap on the switch goes through `tap`, so that the tests can count them.
@MainActor
class ListSwitchCase: XCTestCase {
    var app: XCUIApplication!
    var taps = 0
    let tabs = ["bugün", "gündem", "debe"]
    let pinned = ["#spor", "#teknoloji", "#bilim", "#edebiyat", "#yemek-içmek"]

    func launch(_ arguments: [String]) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-sample"] + arguments
        app.launch()
    }

    /// Listeler, which says the channel it shows in the bars.
    var lists: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Listeler")).firstMatch
    }

    func row(_ title: String) -> XCUIElement {
        app.staticTexts.matching(identifier: "topic:\(title)").firstMatch
    }

    func tap(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 30), "Nothing to tap")
        element.tap()
        taps += 1
    }

    /// From the list on screen to a pinned channel.
    func choose(_ channel: String) {
        tap(lists)
        tap(app.buttons[channel])
    }

    /// The names in the open menu, from the top.
    func menuOrder(_ names: [String]) -> [String] {
        XCTAssertTrue(app.buttons["Tüm kanallar"].waitForExistence(timeout: 30))
        return names.filter { app.buttons[$0].exists }.sorted { app.buttons[$0].frame.minY < app.buttons[$1].frame.minY }
    }

    /// Closes the open menu without choosing: a tap on the empty part of the right of the screen.
    func closeMenu() {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.35)).tap()
        XCTAssertTrue(app.buttons["Tüm kanallar"].waitForNonExistence(timeout: 10), "The menu did not close")
    }

    func attach(_ name: String) {
        Thread.sleep(forTimeInterval: 1)
        for (index, screen) in XCUIScreen.screens.enumerated() {
            let attachment = XCTAttachment(screenshot: screen.screenshot())
            attachment.name = "\(name)-\(index)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    /// How often a test repeats what it repeats: the environment's ROUNDS, or else `usual`.
    func rounds(_ usual: Int) -> Int {
        Int(ProcessInfo.processInfo.environment["ROUNDS"] ?? "") ?? usual
    }

    /// The first row that can be read under what ends at `top`.
    func firstRow(under top: CGFloat) -> String {
        let rows = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@", "topic:"))
            .allElementsBoundByIndex
            // By frame alone: asking a row that has left the screen whether it can be hit fails the test.
            .filter { $0.frame.minY >= top - 4 }
        return rows.min { $0.frame.minY < $1.frame.minY }?.identifier ?? "none"
    }
}
